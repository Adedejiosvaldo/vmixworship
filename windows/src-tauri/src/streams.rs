//! Live streaming to one or more places at once.
//!
//! One ffmpeg encodes Program (WebM from the page's MediaRecorder) into MPEG-TS.
//! Each destination has its own small ffmpeg that copies that stream to its
//! server. A destination that drops is started again by itself, with growing
//! waits, while the others and the encoder carry on.
//! The Mac's equivalent is `StreamSession` in Streaming.swift.

use std::{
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

/// Waits between tries, in seconds; the last repeats (the Mac's retryDelays).
const RETRY: [u64; 5] = [2, 4, 8, 15, 30];
/// How far behind a destination may fall before it's treated as dropped:
/// about 15 seconds at 4500 kbps.
const QUEUE: usize = 512;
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

type Report = Arc<dyn Fn(Status) + Send + Sync>;
type Chunk = Arc<Vec<u8>>;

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
}

struct Live {
    encoder: Child,
    stdin: ChildStdin,
    stop: Arc<AtomicBool>,
    threads: Vec<thread::JoinHandle<()>>,
}

#[derive(Default)]
pub struct Streams(Mutex<Option<Live>>);

impl Streams {
    pub fn stop(&self) {
        let live = self.0.lock().unwrap().take();
        if let Some(mut live) = live {
            live.stop.store(true, Ordering::SeqCst);
            drop(live.stdin); // the encoder finishes what it has
            wait_or_kill(&mut live.encoder, Duration::from_secs(3));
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

fn encoder_args(codec: &str, bitrate: u32, fps: u32) -> Vec<String> {
    let s = |v: &[&str]| v.iter().map(|x| x.to_string()).collect::<Vec<_>>();
    let mut a = s(&["-hide_banner", "-loglevel", "error", "-fflags", "+genpts", "-i", "pipe:0", "-map", "0:v:0", "-map", "0:a:0?", "-c:v", codec]);
    if codec == "libx264" {
        a.extend(s(&["-preset", "veryfast", "-tune", "zerolatency"]));
    }
    a.extend(s(&["-pix_fmt", "yuv420p", "-r"]));
    a.push(fps.to_string());
    a.push("-g".into());
    a.push((fps * 2).to_string());
    for (flag, value) in [("-b:v", bitrate), ("-maxrate", bitrate), ("-bufsize", bitrate * 2)] {
        a.push(flag.into());
        a.push(format!("{value}k"));
    }
    a.extend(s(&["-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-ac", "2", "-flush_packets", "1", "-f", "mpegts", "pipe:1"]));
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
fn connect(ffmpeg: &PathBuf, relay: &Relay, stop: &AtomicBool, timing: Timing, on_live: &dyn Fn()) -> Ended {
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
    let writer = thread::spawn(move || write_all(rx, &mut stdin));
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
        if relay.behind.load(Ordering::SeqCst) {
            break dropped(live, "The internet connection is too slow to keep up.".into());
        }
        let n = sent.load(Ordering::SeqCst);
        if n != last {
            last = n;
            moved = Instant::now();
            // More than a header: the server is taking pictures.
            if !live && n > 2_000 {
                live = true;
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
    *relay.feed.lock().unwrap() = None; // the writer finishes and closes ffmpeg's input
    let grace = if matches!(ended, Ended::Stopped) { Duration::from_secs(3) } else { Duration::ZERO };
    wait_or_kill(&mut child, grace);
    let _ = writer.join();
    let _ = errors.join();
    let _ = progress.join();
    ended
}

fn write_all(rx: Receiver<Chunk>, out: &mut impl Write) {
    loop {
        match rx.recv_timeout(Duration::from_secs(1)) {
            Ok(chunk) => {
                if out.write_all(&chunk).is_err() {
                    return;
                }
            }
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => return,
        }
    }
}

/// Keeps one destination live until told to stop. A first try that fails is usually a
/// wrong address or key, so it isn't repeated (unless the stream was live before).
fn supervise(ffmpeg: PathBuf, relay: Arc<Relay>, stop: Arc<AtomicBool>, was_live: bool, timing: Timing, report: Report) {
    let (mut been_live, mut attempt, drops) = (was_live, 0u32, AtomicU64::new(0));
    let say = |state, attempt, reason: String| {
        report(Status { id: relay.to.id.clone(), state, attempt, drops: drops.load(Ordering::SeqCst) as u32, reason });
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
    timing: Timing,
}

fn begin(plan: Plan, report: Report, encoder_ended: impl FnOnce(String) + Send + 'static) -> Result<Live, String> {
    if plan.destinations.is_empty() {
        return Err("Add somewhere to stream to in Settings › Streaming.".into());
    }
    for d in &plan.destinations {
        let u = d.url.to_lowercase();
        if !["rtmp://", "rtmps://", "srt://"].iter().any(|p| u.starts_with(p)) {
            return Err("The server address should start with rtmp://, rtmps:// or srt://.".into());
        }
    }
    let codec = encoder(&plan.ffmpeg)?;
    let mut cmd = Command::new(&plan.ffmpeg);
    cmd.args(encoder_args(codec, plan.bitrate.clamp(500, 40_000), plan.fps.clamp(10, 60)))
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    let mut child = crate::hidden(&mut cmd).spawn().map_err(|_| NO_FFMPEG.to_string())?;
    let stdin = child.stdin.take().unwrap();
    let mut out = child.stdout.take().unwrap();
    let err = child.stderr.take().unwrap();
    let stop = Arc::new(AtomicBool::new(false));
    let relays: Vec<Arc<Relay>> = plan
        .destinations
        .into_iter()
        .map(|to| Arc::new(Relay { to, feed: Mutex::new(None), behind: AtomicBool::new(false) }))
        .collect();

    let mut threads: Vec<_> = relays
        .iter()
        .map(|r| {
            let (f, r, s, rep) = (plan.ffmpeg.clone(), r.clone(), stop.clone(), report.clone());
            thread::spawn(move || supervise(f, r, s, plan.was_live, plan.timing, rep))
        })
        .collect();

    let log = Arc::new(Mutex::new(String::new()));
    let log_in = log.clone();
    threads.push(thread::spawn(move || {
        for line in BufReader::new(err).lines().map_while(Result::ok) {
            *log_in.lock().unwrap() = line;
        }
    }));
    let stopping = stop.clone();
    threads.push(thread::spawn(move || {
        let mut buf = vec![0u8; CHUNK];
        let mut filled = 0;
        // Whole 188-byte packets only, so a destination can join at any chunk.
        while let Ok(n) = out.read(&mut buf[filled..]) {
            if n == 0 {
                break;
            }
            filled += n;
            let whole = filled / 188 * 188;
            if whole == 0 {
                continue;
            }
            let chunk = Arc::new(buf[..whole].to_vec());
            buf.copy_within(whole..filled, 0);
            filled -= whole;
            for r in &relays {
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
        if !stopping.load(Ordering::SeqCst) {
            encoder_ended(log.lock().unwrap().clone());
        }
    }));
    Ok(Live { encoder: child, stdin, stop, threads })
}

// ---------------------------------------------------------------- commands

#[tauri::command]
pub async fn stream_start(
    app: AppHandle,
    streams: State<'_, Streams>,
    destinations: Vec<Destination>,
    bitrate_kbps: u32,
    fps: u32,
    was_live: bool,
    ffmpeg: Option<String>,
) -> Result<(), String> {
    let mut slot = streams.0.lock().unwrap();
    if slot.is_some() {
        return Err("Already streaming".into());
    }
    let (a, b) = (app.clone(), app.clone());
    let live = begin(
        Plan { ffmpeg: crate::ffmpeg_path(&app, ffmpeg), destinations, bitrate: bitrate_kbps, fps, was_live, timing: Timing::default() },
        Arc::new(move |s| {
            let _ = a.emit("stream-state", s);
        }),
        move |why| {
            let _ = b.emit("stream-encoder-ended", why);
        },
    )?;
    *slot = Some(live);
    Ok(())
}

#[tauri::command]
pub async fn stream_chunk(request: Request<'_>, streams: State<'_, Streams>) -> Result<(), String> {
    let bytes = crate::raw_bytes(&request)?;
    match streams.0.lock().unwrap().as_mut() {
        Some(live) => live.stdin.write_all(bytes).map_err(|_| "The stream's encoder stopped.".into()),
        None => Ok(()),
    }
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
        let plan = |url: &str| Plan { ffmpeg: "nope".into(), destinations: vec![to(url)], bitrate: 1000, fps: 30, was_live: false, timing: Timing::default() };
        for bad in ["http://x", "file:///etc/passwd", "-y /tmp/x"] {
            assert!(begin(plan(bad), Arc::new(|_| {}), |_| {}).err().unwrap().contains("should start with"), "{bad}");
        }
        assert_eq!(begin(plan("rtmp://x"), Arc::new(|_| {}), |_| {}).err().unwrap(), NO_FFMPEG);
    }

    /// Real ffmpeg against two real RTMP servers (also ffmpeg). One goes away and comes back.
    /// Needs AETHERCAST_FFMPEG=/path/to/ffmpeg; skipped without it.
    #[test]
    fn one_place_drops_and_comes_back_while_the_other_stays_live() {
        let Ok(ffmpeg) = std::env::var("AETHERCAST_FFMPEG") else { return };
        let ffmpeg = PathBuf::from(ffmpeg);
        let port = |_| std::net::TcpListener::bind("127.0.0.1:0").unwrap().local_addr().unwrap().port();
        let (pa, pb) = (port(0), port(1));
        let dir = std::env::temp_dir().join(format!("aethercast-streams-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let serve = |port: u16, name: &str| {
            Command::new(&ffmpeg)
                .args(["-loglevel", "error", "-y", "-listen", "1", "-i", &format!("rtmp://127.0.0.1:{port}/live/k"), "-c", "copy", "-f", "mpegts"])
                .arg(dir.join(name))
                .stdin(Stdio::null())
                .spawn()
                .unwrap()
        };
        let mut a = serve(pa, "a.ts");
        let mut b = serve(pb, "b1.ts");
        thread::sleep(Duration::from_secs(1));

        let seen: Arc<Mutex<Vec<Status>>> = Default::default();
        let log = seen.clone();
        let dest = |id: &str, port: u16| Destination { id: id.into(), url: format!("rtmp://127.0.0.1:{port}/live/k"), key: "k".into() };
        let mut live = begin(
            Plan {
                ffmpeg: ffmpeg.clone(),
                destinations: vec![dest("a", pa), dest("b", pb), dest("bad", port(2))],
                bitrate: 1500,
                fps: 30,
                was_live: false,
                timing: Timing { retry_unit: Duration::from_millis(500), ..Default::default() },
            },
            Arc::new(move |s| log.lock().unwrap().push(s)),
            |_| {},
        )
        .unwrap();
        // Program: a test picture and tone as the page would send it.
        let mut source = Command::new(&ffmpeg)
            .args(["-loglevel", "error", "-re", "-f", "lavfi", "-i", "testsrc2=size=640x360:rate=30", "-f", "lavfi", "-i", "sine=440:sample_rate=48000",
                "-c:v", "libvpx", "-deadline", "realtime", "-cpu-used", "8", "-b:v", "2M", "-c:a", "libopus", "-f", "webm", "pipe:1"])
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        let mut from = source.stdout.take().unwrap();
        let mut stdin = std::mem::replace(&mut live.stdin, {
            // A stand-in so `live` keeps a stdin; the real one feeds from the thread below.
            Command::new(&ffmpeg).arg("-version").stdin(Stdio::piped()).stdout(Stdio::null()).spawn().unwrap().stdin.take().unwrap()
        });
        let pump = thread::spawn(move || std::io::copy(&mut from, &mut stdin));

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
        let mut b2 = serve(pb, "b2.ts");
        until("b live again", &|s| count(s, "b", "live") == 2);
        thread::sleep(Duration::from_secs(3));

        source.kill().unwrap();
        source.wait().unwrap();
        let _ = pump.join();
        let t = Instant::now();
        let streams = Streams(Mutex::new(Some(live)));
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
}
