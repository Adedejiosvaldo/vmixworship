//! Live streaming to one or more places at once.
//!
//! One ffmpeg encodes Program (WebM from the page's MediaRecorder) into MPEG-TS.
//! Each destination has its own small ffmpeg that copies that stream to its
//! server. A destination that drops is started again by itself, with growing
//! waits, while the others and the encoder carry on.
//!
//! When sending falls behind, the quality comes down (quality.rs). ffmpeg can't change that
//! while it runs, so a second encoder is started on a second recording of Program. From then
//! the first one's pictures are held back, and as soon as the second has its first picture,
//! the held ones from before it go out and the second takes over: no gap and no repeat.
//! The Mac's equivalent is `StreamSession` in Streaming.swift.

use std::{
    collections::{HashMap, HashSet},
    io::{BufRead, BufReader, Read, Write},
    path::PathBuf,
    process::{Child, ChildStdin, Command, Stdio},
    sync::{
        atomic::{AtomicBool, AtomicU64, Ordering},
        mpsc::{sync_channel, Receiver, RecvTimeoutError, SyncSender, TrySendError},
        Arc, Mutex,
    },
    thread,
    time::{Duration, Instant},
};

use serde::{Deserialize, Serialize};
use tauri::{ipc::Request, AppHandle, Emitter, Manager, State};

use crate::quality::{Rules, TOO_FAR_BEHIND};

/// Waits between tries, in seconds; the last repeats (the Mac's retryDelays).
const RETRY: [u64; 5] = [2, 4, 8, 15, 30];
/// Pieces that may wait for a destination. It's treated as dropped well before this fills (TOO_FAR_BEHIND).
const QUEUE: usize = 8192;
/// How long a new encoder gets to make its first picture.
const TAKE_OVER: Duration = Duration::from_secs(12);
const CHUNK: usize = 188 * 88;

pub const NO_FFMPEG: &str = "FFmpeg was not found. Reinstall AetherCast, or choose your own copy in Settings › Streaming.";

#[derive(Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Destination {
    pub id: String,
    pub url: String,
    /// Only so it can be hidden from messages.
    #[serde(default)]
    pub key: String,
}

#[derive(Clone, Serialize, PartialEq, Debug)]
#[serde(rename_all = "camelCase")]
pub struct Status {
    pub id: String,
    /// connecting | live | reconnecting | failed
    pub state: &'static str,
    pub attempt: u32,
    pub drops: u32,
    pub reason: String,
}

/// How the connection is doing, for the operator.
#[derive(Clone, Serialize, PartialEq, Debug)]
pub struct Quality {
    /// good | weak | struggling
    pub health: &'static str,
    pub kbps: u32,
    pub max: u32,
}

/// A second recording of Program is wanted, for an encoder at this bitrate.
#[derive(Clone, Copy, Serialize, PartialEq, Debug)]
pub struct Next {
    pub gen: u32,
    pub kbps: u32,
}

#[derive(Clone, PartialEq, Debug)]
pub enum Event {
    State(Status),
    Quality(Quality),
    Next(Next),
    /// This encoder has taken over; the recording before it can stop.
    Swapped(u32),
    /// This one never started; the one before carries on.
    Abandoned(u32),
    EncoderEnded(String),
}

type Report = Arc<dyn Fn(Event) + Send + Sync>;
/// A piece of the stream and when it was made.
type Chunk = (Instant, Arc<Vec<u8>>);

#[derive(Clone, Copy)]
pub struct Timing {
    connect: Duration,
    stall: Duration,
    /// Multiplies RETRY; tests make it small.
    retry_unit: Duration,
}

impl Default for Timing {
    fn default() -> Self {
        Timing { connect: Duration::from_secs(25), stall: Duration::from_secs(15), retry_unit: Duration::from_secs(1) }
    }
}

struct Relay {
    to: Destination,
    /// Where the encoder's output goes while connected.
    feed: Mutex<Option<SyncSender<Chunk>>>,
    behind: AtomicBool,
    live: AtomicBool,
    /// Bytes handed on so far.
    sent: AtomicU64,
    /// When the piece now going out was made.
    sending: Mutex<Option<Instant>>,
}

impl Relay {
    fn new(to: Destination) -> Self {
        Relay { to, feed: Mutex::new(None), behind: AtomicBool::new(false), live: AtomicBool::new(false), sent: AtomicU64::new(0), sending: Mutex::new(None) }
    }

    fn seconds_behind(&self) -> f64 {
        self.sending.lock().unwrap().map_or(0.0, |t| t.elapsed().as_secs_f64())
    }
}

/// Which encoder is on air, and the change from one to the next.
#[derive(Default)]
struct Hub {
    gen: u32,
    next: Option<(Next, Instant)>,
    /// The next one's recording has begun: hold back this one's pictures.
    holding: bool,
    /// Streams inside the MPEG-TS being held, each from the start of a picture or sound.
    held_pids: HashSet<u16>,
    held: Vec<(Option<u64>, [u8; 188])>,
    held_at: HashMap<u16, Option<u64>>,
    /// Packet counters, so two encoders read as one stream.
    counters: HashMap<u16, u8>,
}

const PACKET: usize = 188;

/// The stream a packet belongs to, and the time on it if a picture or sound starts there.
fn look(p: &[u8]) -> (u16, Option<Option<u64>>) {
    let pid = u16::from(p[1] & 0x1F) << 8 | u16::from(p[2]);
    if p[1] & 0x40 == 0 || p[3] & 0x10 == 0 {
        return (pid, None);
    }
    let at = if p[3] & 0x20 != 0 { 5 + p[4] as usize } else { 4 };
    // A PES header: 00 00 01, then (at +7) whether there's a time, then (at +9) the time.
    if at + 14 > PACKET || p[at..at + 3] != [0, 0, 1] {
        return (pid, None);
    }
    let b = |i: usize| u64::from(p[at + i]);
    let pts = (p[at + 7] & 0x80 != 0).then(|| (b(9) >> 1 & 7) << 30 | b(10) << 22 | (b(11) >> 1) << 15 | b(12) << 7 | b(13) >> 1);
    (pid, Some(pts))
}

impl Hub {
    fn count(&mut self, packet: &mut [u8]) {
        let pid = u16::from(packet[1] & 0x1F) << 8 | u16::from(packet[2]);
        let has_payload = packet[3] & 0x10 != 0;
        let n = match self.counters.get(&pid) {
            Some(last) => (last + u8::from(has_payload)) & 0x0F,
            None => packet[3] & 0x0F,
        };
        self.counters.insert(pid, n);
        packet[3] = packet[3] & 0xF0 | n;
    }

    /// Takes whole packets from encoder `gen` and gives what should go out now.
    fn pass(&mut self, gen: u32, data: &[u8]) -> (Vec<u8>, bool) {
        let mut out = Vec::with_capacity(data.len());
        let mut swapped = false;
        if gen != self.gen {
            // The next encoder's first picture: everything held from before it, then it's on air.
            if self.next.is_none_or(|(n, _)| n.gen != gen) {
                return (out, false);
            }
            let first = data.chunks_exact(PACKET).find_map(|p| look(p).1.flatten());
            let Some(first) = first else { return (out, false) };
            out = self.release(Some(first));
            self.gen = gen;
            self.next = None;
            swapped = true;
        }
        for p in data.chunks_exact(PACKET) {
            if self.holding {
                let (pid, start) = look(p);
                if let Some(pts) = start {
                    self.held_pids.insert(pid);
                    self.held_at.insert(pid, pts);
                }
                if self.held_pids.contains(&pid) {
                    let at = self.held_at.get(&pid).copied().flatten();
                    self.held.push((at, p.try_into().unwrap()));
                    continue;
                }
            }
            let start = out.len();
            out.extend_from_slice(p);
            self.count(&mut out[start..]);
        }
        (out, swapped)
    }

    /// Lets go of what was held: all of it, or only what comes before a time.
    fn release(&mut self, before: Option<u64>) -> Vec<u8> {
        self.holding = false;
        self.held_pids.clear();
        self.held_at.clear();
        let mut out = Vec::new();
        for (at, p) in std::mem::take(&mut self.held) {
            if before.is_none_or(|b| at.is_none_or(|a| a < b)) {
                let start = out.len();
                out.extend_from_slice(&p);
                self.count(&mut out[start..]);
            }
        }
        out
    }
}

/// What the threads share.
struct Shared {
    relays: Vec<Arc<Relay>>,
    hub: Mutex<Hub>,
    stop: Arc<AtomicBool>,
    report: Report,
}

impl Shared {
    /// To every destination that's connected. Call with the hub locked, so pieces stay in order.
    fn send(&self, data: Vec<u8>) {
        if data.is_empty() {
            return;
        }
        let chunk = (Instant::now(), Arc::new(data));
        for r in &self.relays {
            let mut feed = r.feed.lock().unwrap();
            if let Some(tx) = feed.as_ref() {
                match tx.try_send(chunk.clone()) {
                    Ok(()) => {}
                    Err(TrySendError::Full(_)) => {
                        r.behind.store(true, Ordering::SeqCst);
                        *feed = None;
                    }
                    Err(TrySendError::Disconnected(_)) => *feed = None,
                }
            }
        }
    }

    /// Gives up on the next encoder; the one on air carries on.
    fn abandon(&self) {
        let mut hub = self.hub.lock().unwrap();
        if let Some((next, _)) = hub.next.take() {
            let held = hub.release(None);
            self.send(held);
            drop(hub);
            (self.report)(Event::Abandoned(next.gen));
        }
    }
}

struct Encoder {
    gen: u32,
    child: Child,
    stdin: Option<ChildStdin>,
}

struct Live {
    encoder: Encoder,
    /// Making its first pictures; not on air yet.
    next: Option<Encoder>,
    make: Make,
    shared: Arc<Shared>,
    /// When the first piece of the recording came: the stream's time 0.
    began: Option<Instant>,
    threads: Vec<thread::JoinHandle<()>>,
}

/// How to start an encoder.
struct Make {
    ffmpeg: PathBuf,
    codec: &'static str,
    max: u32,
    fps: u32,
}

impl Live {
    /// The page has started a second recording for the next encoder.
    fn prepare(&mut self, gen: u32) {
        let mut hub = self.shared.hub.lock().unwrap();
        if hub.next.is_some_and(|(n, _)| n.gen == gen) {
            hub.holding = true;
        }
    }

    /// A piece of recording `gen`.
    fn chunk(&mut self, gen: u32, bytes: &[u8]) -> Result<(), String> {
        let began = *self.began.get_or_insert_with(Instant::now);
        let (on_air, wanted) = {
            let hub = self.shared.hub.lock().unwrap();
            (hub.gen, hub.next.map(|(n, _)| n))
        };
        // The next encoder has taken over, or was given up on.
        if self.next.as_ref().is_some_and(|n| n.gen == on_air) {
            let old = std::mem::replace(&mut self.encoder, self.next.take().unwrap());
            self.threads.push(thread::spawn(move || finish(old, Duration::from_secs(1))));
        } else if let Some(next) = self.next.take_if(|n| wanted.is_none_or(|w| w.gen != n.gen)) {
            self.threads.push(thread::spawn(move || finish(next, Duration::ZERO)));
        }
        if gen == self.encoder.gen {
            let stdin = self.encoder.stdin.as_mut().ok_or("The stream's encoder stopped.")?;
            return stdin.write_all(bytes).map_err(|_| "The stream's encoder stopped.".into());
        }
        if self.next.is_none() {
            let Some(want) = wanted.filter(|w| w.gen == gen) else { return Ok(()) };
            match self.make.start(want, began.elapsed(), &self.shared) {
                Ok((encoder, threads)) => {
                    self.next = Some(encoder);
                    self.threads.extend(threads);
                }
                Err(_) => {
                    self.shared.abandon();
                    return Ok(());
                }
            }
        }
        // If this one fails, the encoder on air carries on.
        if let Some(stdin) = self.next.as_mut().filter(|n| n.gen == gen).and_then(|n| n.stdin.as_mut()) {
            let _ = stdin.write_all(bytes);
        }
        Ok(())
    }
}

/// Lets an encoder finish, then makes sure it's gone.
fn finish(mut encoder: Encoder, limit: Duration) {
    encoder.stdin = None;
    wait_or_kill(&mut encoder.child, limit);
}

impl Make {
    fn start(&self, want: Next, offset: Duration, shared: &Arc<Shared>) -> Result<(Encoder, Vec<thread::JoinHandle<()>>), String> {
        let mut cmd = Command::new(&self.ffmpeg);
        cmd.args(encoder_args(self.codec, want.kbps, self.max, self.fps, offset)).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::piped());
        let mut child = crate::hidden(&mut cmd).spawn().map_err(|_| NO_FFMPEG.to_string())?;
        let stdin = child.stdin.take();
        let mut out = child.stdout.take().unwrap();
        let err = child.stderr.take().unwrap();
        let log = Arc::new(Mutex::new(String::new()));
        let log_in = log.clone();
        let errors = thread::spawn(move || {
            for line in BufReader::new(err).lines().map_while(Result::ok) {
                *log_in.lock().unwrap() = line;
            }
        });
        let shared = shared.clone();
        let reader = thread::spawn(move || {
            let mut buf = vec![0u8; CHUNK];
            let mut filled = 0;
            // Whole 188-byte packets only, so a destination can join at any chunk.
            while let Ok(n) = out.read(&mut buf[filled..]) {
                if n == 0 {
                    break;
                }
                filled += n;
                let whole = filled / PACKET * PACKET;
                if whole == 0 {
                    continue;
                }
                let swapped = {
                    let mut hub = shared.hub.lock().unwrap();
                    let (data, swapped) = hub.pass(want.gen, &buf[..whole]);
                    shared.send(data);
                    swapped
                };
                if swapped {
                    (shared.report)(Event::Swapped(want.gen));
                }
                buf.copy_within(whole..filled, 0);
                filled -= whole;
            }
            if shared.stop.load(Ordering::SeqCst) {
                return;
            }
            let (on_air, next) = {
                let hub = shared.hub.lock().unwrap();
                (hub.gen, hub.next.map(|(n, _)| n.gen))
            };
            if on_air == want.gen {
                (shared.report)(Event::EncoderEnded(log.lock().unwrap().clone()));
            } else if next == Some(want.gen) {
                shared.abandon();
            }
        });
        Ok((Encoder { gen: want.gen, child, stdin }, vec![errors, reader]))
    }
}

/// Once a second: how the slowest destination is doing, and what to do about it. There's one
/// encoder for all of them, so the slowest decides.
fn watch(shared: Arc<Shared>, mut rules: Rules) {
    let mut before: HashMap<usize, u64> = HashMap::new();
    let mut said = Quality { health: "good", kbps: rules.max, max: rules.max };
    let mut on_air = (0, rules.max); // encoder and its bitrate
    let mut asked = on_air;
    let mut next_second = Instant::now() + Duration::from_secs(1);
    while !shared.stop.load(Ordering::SeqCst) {
        thread::sleep(Duration::from_millis(50));
        if Instant::now() < next_second {
            continue;
        }
        next_second += Duration::from_secs(1);
        let mut slowest: Option<(f64, f64)> = None;
        for (i, r) in shared.relays.iter().enumerate() {
            let sent = r.sent.load(Ordering::SeqCst);
            let kbps = sent.saturating_sub(before.insert(i, sent).unwrap_or(sent)) as f64 * 8.0 / 1000.0;
            let behind = r.seconds_behind();
            if r.live.load(Ordering::SeqCst) && slowest.is_none_or(|(_, b)| behind > b) {
                slowest = Some((kbps, behind));
            }
        }
        let (gen, waiting) = {
            let hub = shared.hub.lock().unwrap();
            (hub.gen, hub.next)
        };
        if let Some((_, since)) = waiting {
            // One change at a time.
            if since.elapsed() > TAKE_OVER {
                shared.abandon();
            }
            continue;
        }
        if gen == asked.0 {
            on_air = asked;
        } else {
            rules.set(on_air.1.into()); // it was given up on: the old bitrate still holds
            asked = on_air;
        }
        let Some((kbps, behind)) = slowest else { continue };
        let change = rules.tick(kbps, behind);
        let now = Quality { health: rules.health, kbps: rules.kbps, max: rules.max };
        if now != said {
            said = now.clone();
            (shared.report)(Event::Quality(now));
        }
        if let Some(kbps) = change {
            let next = Next { gen: next_gen(), kbps };
            asked = (next.gen, kbps);
            shared.hub.lock().unwrap().next = Some((next, Instant::now()));
            (shared.report)(Event::Next(next));
        }
    }
}

/// Numbers are never used twice, so a late piece of an abandoned recording can't be mistaken.
fn next_gen() -> u32 {
    static NEXT: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(1);
    NEXT.fetch_add(1, Ordering::SeqCst)
}

#[derive(Default)]
pub struct Streams(Mutex<Option<Live>>);

impl Streams {
    pub fn stop(&self) {
        let live = self.0.lock().unwrap().take();
        if let Some(mut live) = live {
            live.shared.stop.store(true, Ordering::SeqCst);
            if let Some(next) = live.next.take() {
                finish(next, Duration::ZERO);
            }
            finish(live.encoder, Duration::from_secs(3)); // it finishes what it has
            for t in live.threads {
                let _ = t.join();
            }
        }
    }
}

fn wait_or_kill(child: &mut Child, limit: Duration) {
    let until = Instant::now() + limit;
    while Instant::now() < until {
        if matches!(child.try_wait(), Ok(Some(_)) | Err(_)) {
            return;
        }
        thread::sleep(Duration::from_millis(50));
    }
    let _ = child.kill();
    let _ = child.wait();
}

/// The H.264 encoder this copy of ffmpeg has, best first.
fn encoder(ffmpeg: &PathBuf) -> Result<&'static str, String> {
    let out = crate::hidden(Command::new(ffmpeg).args(["-hide_banner", "-encoders"]))
        .stdin(Stdio::null())
        .output()
        .map_err(|_| NO_FFMPEG.to_string())?;
    let list = String::from_utf8_lossy(&out.stdout);
    ["libx264", "h264_mf", "h264_videotoolbox", "libopenh264"]
        .into_iter()
        .find(|e| list.contains(&format!(" {e} ")))
        .ok_or_else(|| "This copy of FFmpeg can't make H.264 video. Choose another in Settings › Streaming.".into())
}

fn encoder_args(codec: &str, bitrate: u32, max: u32, fps: u32, offset: Duration) -> Vec<String> {
    let s = |v: &[&str]| v.iter().map(|x| x.to_string()).collect::<Vec<_>>();
    let mut a = s(&["-hide_banner", "-loglevel", "error", "-fflags", "+genpts", "-i", "pipe:0", "-map", "0:v:0", "-map", "0:a:0?", "-c:v", codec]);
    if codec == "libx264" {
        // The same level at every bitrate: servers are told the format once, at the start.
        a.extend(s(&["-preset", "veryfast", "-tune", "zerolatency", "-level:v", if max > 8000 { "5.1" } else { "4.2" }]));
    }
    a.extend(s(&["-pix_fmt", "yuv420p", "-r"]));
    a.push(fps.to_string());
    a.push("-g".into());
    a.push((fps * 2).to_string());
    for (flag, value) in [("-b:v", bitrate), ("-maxrate", bitrate), ("-bufsize", bitrate * 2)] {
        a.push(flag.into());
        a.push(format!("{value}k"));
    }
    a.extend(s(&["-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-ac", "2", "-output_ts_offset"]));
    a.push(format!("{:.3}", offset.as_secs_f64()));
    a.extend(s(&["-flush_packets", "1", "-f", "mpegts", "pipe:1"]));
    a
}

fn relay_args(url: &str) -> Vec<String> {
    let mut a: Vec<String> = [
        "-hide_banner", "-loglevel", "error", "-nostats", "-progress", "pipe:1", "-stats_period", "1",
        "-fflags", "+genpts+discardcorrupt", "-analyzeduration", "2000000", "-probesize", "2000000",
        "-f", "mpegts", "-i", "pipe:0", "-map", "0:v:0", "-map", "0:a:0?", "-c", "copy",
    ]
    .iter()
    .map(|x| x.to_string())
    .collect();
    if url.to_lowercase().starts_with("srt://") {
        a.extend(["-f", "mpegts"].map(String::from));
    } else {
        a.extend(["-flvflags", "no_duration_filesize", "-rw_timeout", "10000000", "-f", "flv"].map(String::from));
    }
    a.push(url.into());
    a
}

/// What went wrong in words for the operator, with the address and key taken out.
fn explain(log: &str, to: &Destination) -> String {
    let l = log.to_lowercase();
    let known = [
        ("failed to resolve", "Couldn't find that server. Check the address and the internet connection."),
        ("no such host", "Couldn't find that server. Check the address and the internet connection."),
        ("refused", "The server refused the connection."),
        ("timed out", "The server didn't answer."),
        ("unreachable", "No internet connection."),
        ("403", "The server didn't accept the stream key."),
        ("denied", "The server didn't accept the stream key."),
        ("unauthorized", "The server didn't accept the stream key."),
        ("protocol not found", "This copy of FFmpeg can't send to that kind of address."),
        ("broken pipe", "The server closed the connection."),
        ("connection reset", "The server closed the connection."),
        ("end of file", "The server closed the connection. Check the stream key."),
        ("input/output error", "The server closed the connection. Check the stream key."),
        ("i/o error", "The server closed the connection. Check the stream key."),
    ];
    if let Some((_, words)) = known.iter().find(|(k, _)| l.contains(k)) {
        return words.to_string();
    }
    let mut line = log.lines().rev().find(|x| !x.trim().is_empty()).unwrap_or("The connection dropped.").to_string();
    for secret in [&to.url, &to.key] {
        if !secret.is_empty() {
            line = line.replace(secret.as_str(), "…");
        }
    }
    line.chars().take(160).collect()
}

enum Ended {
    Stopped,
    Dropped { was_live: bool, reason: String },
}

/// One connection, from start to loss.
fn connect(ffmpeg: &PathBuf, relay: &Arc<Relay>, stop: &AtomicBool, timing: Timing, on_live: &dyn Fn()) -> Ended {
    let dropped = |was_live, reason: String| Ended::Dropped { was_live, reason };
    let mut cmd = Command::new(ffmpeg);
    cmd.args(relay_args(&relay.to.url)).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::piped());
    let mut child = match crate::hidden(&mut cmd).spawn() {
        Ok(c) => c,
        Err(_) => return dropped(false, NO_FFMPEG.into()),
    };
    let (tx, rx) = sync_channel::<Chunk>(QUEUE);
    relay.behind.store(false, Ordering::SeqCst);
    *relay.feed.lock().unwrap() = Some(tx);

    let mut stdin = child.stdin.take().unwrap();
    let writer = {
        let relay = relay.clone();
        thread::spawn(move || write_all(rx, &mut stdin, &relay))
    };
    let log = Arc::new(Mutex::new(String::new()));
    let errors = {
        let (log, err) = (log.clone(), child.stderr.take().unwrap());
        thread::spawn(move || {
            for line in BufReader::new(err).lines().map_while(Result::ok) {
                let mut l = log.lock().unwrap();
                if l.len() > 4000 {
                    l.clear();
                }
                l.push_str(&line);
                l.push('\n');
            }
        })
    };
    // ffmpeg says how much it has sent once a second.
    let sent = Arc::new(AtomicU64::new(0));
    let progress = {
        let (sent, out) = (sent.clone(), child.stdout.take().unwrap());
        thread::spawn(move || {
            for line in BufReader::new(out).lines().map_while(Result::ok) {
                if let Some(n) = line.strip_prefix("total_size=").and_then(|n| n.trim().parse().ok()) {
                    sent.store(n, Ordering::SeqCst);
                }
            }
        })
    };

    let started = Instant::now();
    let (mut live, mut last, mut moved) = (false, 0, Instant::now());
    let ended = loop {
        if stop.load(Ordering::SeqCst) {
            break Ended::Stopped;
        }
        if matches!(child.try_wait(), Ok(Some(_)) | Err(_)) {
            thread::sleep(Duration::from_millis(50)); // the last words of the log
            break dropped(live, explain(&log.lock().unwrap(), &relay.to));
        }
        if relay.behind.load(Ordering::SeqCst) || (live && relay.seconds_behind() > TOO_FAR_BEHIND) {
            break dropped(live, "The internet connection is too slow to keep up.".into());
        }
        let n = sent.load(Ordering::SeqCst);
        if n != last {
            last = n;
            moved = Instant::now();
            // More than a header: the server is taking pictures.
            if !live && n > 2_000 {
                live = true;
                relay.live.store(true, Ordering::SeqCst);
                on_live();
            }
        }
        if !live && started.elapsed() > timing.connect {
            break dropped(false, "The server didn't answer.".into());
        }
        if live && moved.elapsed() > timing.stall {
            break dropped(true, "The internet connection stopped.".into());
        }
        thread::sleep(Duration::from_millis(100));
    };
    relay.live.store(false, Ordering::SeqCst);
    *relay.feed.lock().unwrap() = None; // the writer finishes and closes ffmpeg's input
    let grace = if matches!(ended, Ended::Stopped) { Duration::from_secs(3) } else { Duration::ZERO };
    wait_or_kill(&mut child, grace);
    let _ = writer.join();
    let _ = errors.join();
    let _ = progress.join();
    ended
}

fn write_all(rx: Receiver<Chunk>, out: &mut impl Write, relay: &Relay) {
    loop {
        let next = match rx.try_recv() {
            Ok(c) => Ok(c),
            Err(_) => {
                *relay.sending.lock().unwrap() = None; // nothing is waiting
                rx.recv_timeout(Duration::from_secs(1))
            }
        };
        match next {
            Ok((made, data)) => {
                *relay.sending.lock().unwrap() = Some(made);
                if out.write_all(&data).is_err() {
                    break;
                }
                relay.sent.fetch_add(data.len() as u64, Ordering::SeqCst);
            }
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => break,
        }
    }
    *relay.sending.lock().unwrap() = None;
}

/// Keeps one destination live until told to stop. A first try that fails is usually a
/// wrong address or key, so it isn't repeated (unless the stream was live before).
fn supervise(ffmpeg: PathBuf, relay: Arc<Relay>, stop: Arc<AtomicBool>, was_live: bool, timing: Timing, report: Report) {
    let (mut been_live, mut attempt, drops) = (was_live, 0u32, AtomicU64::new(0));
    let say = |state, attempt, reason: String| {
        report(Event::State(Status { id: relay.to.id.clone(), state, attempt, drops: drops.load(Ordering::SeqCst) as u32, reason }));
    };
    say("connecting", 0, String::new());
    loop {
        match connect(&ffmpeg, &relay, &stop, timing, &|| say("live", 0, String::new())) {
            Ended::Stopped => return,
            Ended::Dropped { was_live, reason } => {
                if !was_live && !been_live {
                    say("failed", 0, reason);
                    return;
                }
                been_live = true;
                attempt = if was_live { 1 } else { attempt + 1 };
                if was_live {
                    drops.fetch_add(1, Ordering::SeqCst);
                }
                say("reconnecting", attempt, reason);
            }
        }
        let wait = timing.retry_unit * RETRY[(attempt.max(1) as usize - 1).min(RETRY.len() - 1)] as u32;
        let until = Instant::now() + wait;
        while Instant::now() < until {
            if stop.load(Ordering::SeqCst) {
                return;
            }
            thread::sleep(Duration::from_millis(50));
        }
    }
}

struct Plan {
    ffmpeg: PathBuf,
    destinations: Vec<Destination>,
    bitrate: u32,
    fps: u32,
    was_live: bool,
    automatic: bool,
    timing: Timing,
}

fn begin(plan: Plan, report: Report) -> Result<Live, String> {
    if plan.destinations.is_empty() {
        return Err("Add somewhere to stream to in Settings › Streaming.".into());
    }
    for d in &plan.destinations {
        let u = d.url.to_lowercase();
        if !["rtmp://", "rtmps://", "srt://"].iter().any(|p| u.starts_with(p)) {
            return Err("The server address should start with rtmp://, rtmps:// or srt://.".into());
        }
    }
    let max = plan.bitrate.clamp(500, 40_000);
    let make = Make { codec: encoder(&plan.ffmpeg)?, ffmpeg: plan.ffmpeg, max, fps: plan.fps.clamp(10, 60) };
    let relays: Vec<Arc<Relay>> = plan.destinations.into_iter().map(|to| Arc::new(Relay::new(to))).collect();
    let shared = Arc::new(Shared { relays, hub: Mutex::default(), stop: Arc::default(), report: report.clone() });
    let (encoder, mut threads) = make.start(Next { gen: 0, kbps: max }, Duration::ZERO, &shared)?;
    for r in &shared.relays {
        let (f, r, s, rep) = (make.ffmpeg.clone(), r.clone(), shared.stop.clone(), report.clone());
        threads.push(thread::spawn(move || supervise(f, r, s, plan.was_live, plan.timing, rep)));
    }
    let (watched, rules) = (shared.clone(), Rules::new(max, plan.automatic));
    threads.push(thread::spawn(move || watch(watched, rules)));
    Ok(Live { encoder, next: None, make, shared, began: None, threads })
}

// ---------------------------------------------------------------- commands

#[tauri::command]
#[allow(clippy::too_many_arguments)] // one per setting, by name from the page
pub async fn stream_start(
    app: AppHandle,
    streams: State<'_, Streams>,
    destinations: Vec<Destination>,
    bitrate_kbps: u32,
    fps: u32,
    was_live: bool,
    automatic: bool,
    ffmpeg: Option<String>,
) -> Result<(), String> {
    let mut slot = streams.0.lock().unwrap();
    if slot.is_some() {
        return Err("Already streaming".into());
    }
    let to = app.clone();
    let live = begin(
        Plan { ffmpeg: crate::ffmpeg_path(&app, ffmpeg), destinations, bitrate: bitrate_kbps, fps, was_live, automatic, timing: Timing::default() },
        Arc::new(move |event| {
            let _ = match event {
                Event::State(s) => to.emit("stream-state", s),
                Event::Quality(q) => to.emit("stream-quality", q),
                Event::Next(n) => to.emit("stream-next", n),
                Event::Swapped(gen) => to.emit("stream-swapped", gen),
                Event::Abandoned(gen) => to.emit("stream-abandoned", gen),
                Event::EncoderEnded(why) => to.emit("stream-encoder-ended", why),
            };
        }),
    )?;
    *slot = Some(live);
    Ok(())
}

#[tauri::command]
pub async fn stream_chunk(request: Request<'_>, streams: State<'_, Streams>) -> Result<(), String> {
    let bytes = crate::raw_bytes(&request)?;
    let gen = request.headers().get("gen").and_then(|g| g.to_str().ok()).and_then(|g| g.parse().ok()).unwrap_or(0);
    streams.0.lock().unwrap().as_mut().map_or(Ok(()), |live| live.chunk(gen, bytes))
}

/// The page is about to record Program a second time, for the encoder in `stream-next`.
#[tauri::command]
pub async fn stream_prepare(streams: State<'_, Streams>, gen: u32) -> Result<(), String> {
    if let Some(live) = streams.0.lock().unwrap().as_mut() {
        live.prepare(gen);
    }
    Ok(())
}

#[tauri::command]
pub async fn stream_stop(app: AppHandle) -> Result<(), String> {
    // Waits for the servers to be told; not on the async runtime.
    tauri::async_runtime::spawn_blocking(move || app.state::<Streams>().stop()).await.map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn to(url: &str) -> Destination {
        Destination { id: "a".into(), url: url.into(), key: "SECRET".into() }
    }

    #[test]
    fn explains_without_giving_away_the_key() {
        let d = to("rtmp://x/live/SECRET");
        assert!(explain("[tcp] Connection to tcp://x:1935 failed: Connection refused", &d).contains("refused"));
        assert!(explain("rtmp://x/live/SECRET: Input/output error", &d).contains("stream key"));
        let odd = explain("Something odd with rtmp://x/live/SECRET and SECRET", &d);
        assert!(!odd.contains("SECRET"), "{odd}");
        assert_eq!(explain("", &d), "The connection dropped.");
    }

    #[test]
    fn refuses_addresses_that_arent_streams() {
        let plan = |url: &str| Plan { ffmpeg: "nope".into(), destinations: vec![to(url)], bitrate: 1000, fps: 30, was_live: false, automatic: true, timing: Timing::default() };
        for bad in ["http://x", "file:///etc/passwd", "-y /tmp/x"] {
            assert!(begin(plan(bad), Arc::new(|_| {})).err().unwrap().contains("should start with"), "{bad}");
        }
        assert_eq!(begin(plan("rtmp://x"), Arc::new(|_| {})).err().unwrap(), NO_FFMPEG);
    }

    /// A packet starting a picture at `pts`, or carrying on.
    fn packet(pid: u16, counter: u8, pts: Option<u64>) -> Vec<u8> {
        let mut p = vec![0xFF; PACKET];
        p[..4].copy_from_slice(&[0x47, (pid >> 8) as u8 | if pts.is_some() { 0x40 } else { 0 }, pid as u8, 0x10 | counter]);
        if let Some(t) = pts {
            p[4..18].copy_from_slice(&[0, 0, 1, 0xE0, 0, 0, 0x80, 0x80, 5, 0x21 | (t >> 29) as u8 & 0x0E, (t >> 22) as u8, (t >> 14) as u8 | 1, (t >> 7) as u8, (t << 1) as u8 | 1]);
        }
        p
    }

    #[test]
    fn hands_over_without_a_gap_or_a_repeat() {
        let next = |hub: &mut Hub, gen| {
            hub.next = Some((Next { gen, kbps: 1000 }, Instant::now()));
            hub.holding = true;
        };
        let read = |out: &[u8]| out.chunks_exact(PACKET).map(|p| (look(p).1.flatten(), p[3] & 0x0F)).collect::<Vec<_>>();
        let mut hub = Hub::default();
        let big = 8_589_000_000; // needs all 33 bits
        assert_eq!(read(&hub.pass(0, &packet(256, 7, Some(big))).0), [(Some(big), 7)]);

        next(&mut hub, 1);
        // The rest of a picture that had started still goes; the next pictures wait.
        assert_eq!(read(&hub.pass(0, &packet(256, 8, None)).0), [(None, 8)]);
        for (i, t) in [100, 200, 300].into_iter().enumerate() {
            assert!(hub.pass(0, &packet(256, 9 + i as u8, Some(t))).0.is_empty());
        }
        // The new encoder starts at 250: 100 and 200 go out, 300 is its own to send.
        let (out, swapped) = hub.pass(1, &packet(256, 0, Some(250)));
        assert!(swapped);
        assert_eq!(read(&out), [(Some(100), 9), (Some(200), 10), (Some(250), 11)]);
        // The old one is ignored from here on.
        assert!(hub.pass(0, &packet(256, 12, Some(400))).0.is_empty());
        assert_eq!(read(&hub.pass(1, &packet(256, 1, Some(350))).0), [(Some(350), 12)]);

        // Given up on: everything held goes out.
        next(&mut hub, 2);
        assert!(hub.pass(1, &packet(256, 2, Some(450))).0.is_empty());
        assert_eq!(read(&hub.release(None)), [(Some(450), 13)]);
    }

    // The rest needs AETHERCAST_FFMPEG=/path/to/ffmpeg; skipped without it.

    fn free_port() -> u16 {
        std::net::TcpListener::bind("127.0.0.1:0").unwrap().local_addr().unwrap().port()
    }

    /// Program as the page records it: starts at time 0 whenever it's started.
    fn record(ffmpeg: &PathBuf, streams: &Arc<Streams>, gen: u32) -> Child {
        let mut source = Command::new(ffmpeg)
            .args(["-loglevel", "error", "-re", "-f", "lavfi", "-i", "testsrc2=size=640x360:rate=30,noise=alls=24:allf=t", "-f", "lavfi", "-i", "sine=440:sample_rate=48000",
                "-c:v", "libvpx", "-deadline", "realtime", "-cpu-used", "8", "-b:v", "6M", "-c:a", "libopus", "-f", "webm", "pipe:1"])
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        let (mut from, streams) = (source.stdout.take().unwrap(), streams.clone());
        thread::spawn(move || {
            let mut buf = [0u8; 32768];
            while let Ok(n) = from.read(&mut buf) {
                let mut slot = streams.0.lock().unwrap();
                let Some(live) = slot.as_mut().filter(|_| n > 0) else { return };
                let _ = live.chunk(gen, &buf[..n]);
            }
        });
        source
    }

    fn serve(ffmpeg: &PathBuf, port: u16, file: &std::path::Path) -> Child {
        Command::new(ffmpeg)
            .args(["-loglevel", "error", "-y", "-listen", "1", "-i", &format!("rtmp://127.0.0.1:{port}/live/k"), "-c", "copy", "-f", "mpegts"])
            .arg(file)
            .stdin(Stdio::null())
            .spawn()
            .unwrap()
    }

    fn plan(ffmpeg: &PathBuf, places: &[(&str, u16)], bitrate: u32) -> Plan {
        let dest = |&(id, port): &(&str, u16)| Destination { id: id.into(), url: format!("rtmp://127.0.0.1:{port}/live/k"), key: "k".into() };
        Plan {
            ffmpeg: ffmpeg.clone(),
            destinations: places.iter().map(dest).collect(),
            bitrate,
            fps: 30,
            was_live: false,
            automatic: true,
            timing: Timing { retry_unit: Duration::from_millis(500), ..Default::default() },
        }
    }

    /// Two real RTMP servers (also ffmpeg). One goes away and comes back.
    #[test]
    fn one_place_drops_and_comes_back_while_the_other_stays_live() {
        let Ok(ffmpeg) = std::env::var("AETHERCAST_FFMPEG").map(PathBuf::from) else { return };
        let (pa, pb) = (free_port(), free_port());
        let dir = std::env::temp_dir().join(format!("aethercast-streams-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let mut a = serve(&ffmpeg, pa, &dir.join("a.ts"));
        let mut b = serve(&ffmpeg, pb, &dir.join("b1.ts"));
        thread::sleep(Duration::from_secs(1));

        let seen: Arc<Mutex<Vec<Status>>> = Default::default();
        let log = seen.clone();
        let live = begin(
            plan(&ffmpeg, &[("a", pa), ("b", pb), ("bad", free_port())], 1500),
            Arc::new(move |e| if let Event::State(s) = e { log.lock().unwrap().push(s) }),
        )
        .unwrap();
        let streams = Arc::new(Streams(Mutex::new(Some(live))));
        let mut source = record(&ffmpeg, &streams, 0);

        let until = |what: &str, ok: &dyn Fn(&[Status]) -> bool| {
            let t = Instant::now();
            while !ok(&seen.lock().unwrap()) {
                assert!(t.elapsed() < Duration::from_secs(40), "never saw: {what}; {:?}", seen.lock().unwrap());
                thread::sleep(Duration::from_millis(100));
            }
        };
        let count = |s: &[Status], id: &str, state: &str| s.iter().filter(|x| x.id == id && x.state == state).count();
        until("both live", &|s| count(s, "a", "live") == 1 && count(s, "b", "live") == 1);
        until("the wrong address failing, once", &|s| count(s, "bad", "failed") == 1);
        b.kill().unwrap();
        b.wait().unwrap();
        until("b reconnecting", &|s| count(s, "b", "reconnecting") >= 1);
        let mut b2 = serve(&ffmpeg, pb, &dir.join("b2.ts"));
        until("b live again", &|s| count(s, "b", "live") == 2);
        thread::sleep(Duration::from_secs(3));

        source.kill().unwrap();
        source.wait().unwrap();
        let t = Instant::now();
        streams.stop();
        assert!(t.elapsed() < Duration::from_secs(8), "stopping took {:?}", t.elapsed());
        wait_or_kill(&mut a, Duration::from_secs(5));
        wait_or_kill(&mut b2, Duration::from_secs(5));
        let s = seen.lock().unwrap();
        assert_eq!(count(&s, "a", "reconnecting") + count(&s, "a", "failed"), 0, "{s:?}");
        assert_eq!(count(&s, "bad", "reconnecting"), 0);
        assert_eq!(s.iter().rfind(|x| x.id == "b").unwrap().drops, 1);
        for f in ["a.ts", "b2.ts"] {
            let out = Command::new(&ffmpeg).args(["-hide_banner", "-i"]).arg(dir.join(f)).output().unwrap();
            let info = String::from_utf8_lossy(&out.stderr).to_string();
            assert!(info.contains("h264") && info.contains("aac"), "{f}: {info}");
        }
        let _ = std::fs::remove_dir_all(dir);
    }

    /// Passes a connection on, slowly from `after` on.
    fn slow_link(to: u16, after: Duration, kbps: f64) -> u16 {
        let server = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let port = server.local_addr().unwrap().port();
        thread::spawn(move || {
            let (mut a, _) = server.accept().unwrap();
            let mut b = std::net::TcpStream::connect(("127.0.0.1", to)).unwrap();
            let (mut back_from, mut back_to) = (b.try_clone().unwrap(), a.try_clone().unwrap());
            thread::spawn(move || std::io::copy(&mut back_from, &mut back_to));
            let (start, mut buf) = (Instant::now(), [0u8; 4096]);
            while let Ok(n) = a.read(&mut buf) {
                if n == 0 || b.write_all(&buf[..n]).is_err() {
                    break;
                }
                if start.elapsed() > after {
                    thread::sleep(Duration::from_secs_f64(n as f64 * 8.0 / 1000.0 / kbps));
                }
            }
            let _ = b.shutdown(std::net::Shutdown::Both);
        });
        port
    }

    /// The connection slows down: the quality comes down with it, on air, with no picture
    /// missing and no drop.
    #[test]
    fn a_slow_connection_lowers_the_quality_without_a_gap() {
        let Ok(ffmpeg) = std::env::var("AETHERCAST_FFMPEG").map(PathBuf::from) else { return };
        let port = free_port();
        let dir = std::env::temp_dir().join(format!("aethercast-slow-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let file = dir.join("out.ts");
        let mut server = serve(&ffmpeg, port, &file);
        thread::sleep(Duration::from_secs(1));

        let seen: Arc<Mutex<Vec<Event>>> = Default::default();
        let log = seen.clone();
        let link = slow_link(port, Duration::from_secs(10), 1500.0);
        let live = begin(plan(&ffmpeg, &[("a", link)], 3000), Arc::new(move |e| log.lock().unwrap().push(e))).unwrap();
        let streams = Arc::new(Streams(Mutex::new(Some(live))));
        let mut sources = HashMap::from([(0, record(&ffmpeg, &streams, 0))]);

        // The page's part: a second recording when asked, and stopping the one before.
        let (start, mut at) = (Instant::now(), 0);
        while start.elapsed() < Duration::from_secs(70) {
            thread::sleep(Duration::from_millis(20));
            let new: Vec<Event> = seen.lock().unwrap()[at..].to_vec();
            at += new.len();
            for e in new {
                println!("{:>5.1} {e:?}", start.elapsed().as_secs_f64());
                match e {
                    Event::Next(n) => {
                        streams.0.lock().unwrap().as_mut().unwrap().prepare(n.gen);
                        sources.insert(n.gen, record(&ffmpeg, &streams, n.gen));
                    }
                    Event::Swapped(gen) => sources.retain(|g, s| *g == gen || { let _ = s.kill(); let _ = s.wait(); false }),
                    _ => {}
                }
            }
        }
        for s in sources.values_mut() {
            let _ = s.kill();
            let _ = s.wait();
        }
        streams.stop();
        wait_or_kill(&mut server, Duration::from_secs(20));

        let seen = seen.lock().unwrap();
        let swaps = seen.iter().filter(|e| matches!(e, Event::Swapped(_))).count();
        assert!(swaps >= 1, "{seen:?}");
        assert!(!seen.iter().any(|e| matches!(e, Event::Abandoned(_) | Event::EncoderEnded(_))), "{seen:?}");
        assert!(!seen.iter().any(|e| matches!(e, Event::State(s) if s.state == "reconnecting")), "{seen:?}");
        let Some(Event::Quality(last)) = seen.iter().rfind(|e| matches!(e, Event::Quality(_))) else { panic!("{seen:?}") };
        assert!(last.kbps < 1500 && last.health == "weak", "{last:?}");

        // What the server got: every picture decodes, and none is missing or out of order.
        let out = Command::new(&ffmpeg).args(["-hide_banner", "-loglevel", "error", "-i"]).arg(&file).args(["-map", "0:v", "-fps_mode", "passthrough", "-copyts", "-f", "framemd5", "-"]).output().unwrap();
        assert!(out.stderr.is_empty(), "{}", String::from_utf8_lossy(&out.stderr));
        let text = String::from_utf8_lossy(&out.stdout).to_string();
        let base: Vec<f64> = text.lines().find_map(|l| l.strip_prefix("#tb 0: ")).unwrap().trim().split('/').map(|x| x.parse().unwrap()).collect();
        let times: Vec<f64> = text.lines().filter(|l| !l.starts_with('#')).map(|l| l.split(',').nth(2).unwrap().trim().parse::<f64>().unwrap() * base[0] / base[1]).collect();
        assert!(times.len() > 900, "{}", times.len());
        let gaps: Vec<f64> = times.windows(2).map(|w| w[1] - w[0]).collect();
        let (longest, shortest) = gaps.iter().fold((0.0f64, 1.0f64), |(a, b), g| (a.max(*g), b.min(*g)));
        println!("{} pictures, {swaps} changes, gaps {shortest:.3} to {longest:.3} s", times.len());
        assert!(shortest > 0.0 && longest < 0.25, "gaps {shortest} to {longest}");
        let _ = std::fs::remove_dir_all(dir);
    }
}
