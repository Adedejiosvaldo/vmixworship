//! Turns a microphone into text on this PC, with whisper.cpp and a small English model
//! that comes with the installer (the Mac uses Apple's on-device recognition). The page sends
//! sound; "heard" events come back. What was said never leaves the computer.

use std::{
    path::{Path, PathBuf},
    sync::{mpsc, Mutex},
    time::{Duration, Instant},
};

use serde::Serialize;
use sha2::{Digest, Sha256};
use tauri::{
    ipc::{InvokeBody, Request},
    AppHandle, Emitter, Manager, State,
};
use whisper_rs::{FullParams, SamplingStrategy, WhisperContext, WhisperContextParameters, WhisperState};

/// whisper.cpp's own copy of OpenAI's base English model, compressed (MIT licence).
const MODEL_URL: &str = "https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-base.en-q5_1.bin";
const MODEL_SHA256: &str = "4baf70dd0d7c4247ba2b81fafd9c01005ac77c2f9ef064e00dcf195d0e2fdd2f";
const MODEL_BYTES: u64 = 59_721_011;

/// Samples a second, one channel.
const RATE: usize = 16_000;
const FRAME: usize = RATE / 50;
/// Book names that are easily misheard. No numbers: with little to go on, the engine can
/// repeat this back, and it must never look like a verse.
const HINT: &str = "A sermon from the Bible, with chapter and verse: Corinthians, Thessalonians, Philippians, Ephesians, Colossians, Deuteronomy, Ecclesiastes, Habakkuk, Zephaniah.";

// ---------------------------------------------------------------- when to listen

/// What to do with the sound so far.
#[derive(Debug, PartialEq)]
enum Next {
    Wait,
    /// Someone is still talking: read it now, and again later.
    Partial,
    /// They paused: read it for the last time, and start afresh.
    Final,
}

/// Collects one phrase at a time, and skips the quiet between them.
#[derive(Default)]
struct Phrase {
    sound: Vec<f32>,
    /// Loudness of each 20 ms.
    levels: Vec<f32>,
    /// The room's own noise.
    floor: f32,
    /// Trailing quiet, and how much has been said, in 20 ms frames.
    quiet: usize,
    spoken: usize,
    read_at: usize,
}

impl Phrase {
    /// Phrases are cut at this length even without a pause.
    const LONGEST: usize = 14 * RATE;

    fn push(&mut self, samples: &[f32]) {
        self.sound.extend_from_slice(samples);
        while (self.levels.len() + 1) * FRAME <= self.sound.len() {
            let at = self.levels.len() * FRAME;
            let level = (self.sound[at..at + FRAME].iter().map(|s| s * s).sum::<f32>() / FRAME as f32).sqrt();
            // Falls to the quietest moment at once, and creeps up when the room gets louder.
            self.floor = if level < self.floor || self.floor == 0.0 { level.max(0.0005) } else { (self.floor * 1.003).min(0.02) };
            if level > (self.floor * 3.0).max(0.003) {
                self.spoken += 1;
                self.quiet = 0;
            } else {
                self.quiet += 1;
            }
            self.levels.push(level);
        }
    }

    fn next(&self, every: usize) -> Next {
        // A cough or a knock is shorter than a word worth reading.
        let enough = self.spoken >= 10;
        if enough && self.quiet >= 30 || self.sound.len() >= Self::LONGEST {
            Next::Final
        } else if enough && self.sound.len() - self.read_at >= every {
            Next::Partial
        } else {
            Next::Wait
        }
    }

    /// Nothing said yet: keep only the last moment, so a first word isn't clipped.
    fn trim_quiet(&mut self) {
        if self.spoken < 10 && self.quiet >= 30 {
            self.keep_last(15);
        }
    }

    fn keep_last(&mut self, frames: usize) {
        let from = self.levels.len().saturating_sub(frames);
        self.sound.drain(..from * FRAME);
        self.levels.drain(..from);
        self.spoken = 0;
        self.quiet = 0;
        self.read_at = 0;
    }

    /// Takes the finished phrase out. One that ran on is cut where it was quietest in its last 3 seconds.
    fn take(&mut self) -> Vec<f32> {
        let mut end = self.levels.len();
        if self.quiet < 30 {
            let from = end.saturating_sub(150);
            if let Some((i, _)) = self.levels[from..].iter().enumerate().min_by(|a, b| a.1.total_cmp(b.1)) {
                end = from + i + 1;
            }
        }
        let said = self.sound[..end * FRAME].to_vec();
        let rest = self.sound.split_off(end * FRAME);
        let floor = self.floor;
        *self = Self { floor, ..Self::default() };
        self.push(&rest);
        said
    }
}

// ---------------------------------------------------------------- the engine

struct Engine {
    state: WhisperState,
    threads: i32,
}

impl Engine {
    fn load(model: &Path) -> Result<Self, String> {
        #[cfg(target_arch = "x86_64")]
        if !(is_x86_feature_detected!("avx2") && is_x86_feature_detected!("fma") && is_x86_feature_detected!("f16c") && is_x86_feature_detected!("bmi2")) {
            return Err("This PC’s processor is too old to recognise speech. Everything else works.".into());
        }
        whisper_rs::install_logging_hooks(); // keeps its chatter out of the console
        let problem = |_| "The speech model couldn’t be opened. Turn listening on again to download a fresh copy.".to_string();
        let context = WhisperContext::new_with_params(model, WhisperContextParameters::default()).map_err(problem)?;
        let state = context.create_state().map_err(problem)?;
        // Half the processor at most: the video matters more.
        let cores = std::thread::available_parallelism().map_or(4, |n| n.get());
        Ok(Self { state, threads: (cores / 2).clamp(1, 4) as i32 })
    }

    fn read(&mut self, sound: &[f32]) -> String {
        let mut p = FullParams::new(SamplingStrategy::Greedy { best_of: 1 });
        p.set_n_threads(self.threads);
        p.set_language(Some("en"));
        p.set_initial_prompt(HINT);
        p.set_no_context(true);
        p.set_no_timestamps(true);
        p.set_single_segment(true);
        p.set_suppress_nst(true);
        p.set_temperature_inc(0.0); // one try, so it always keeps up
        p.set_print_progress(false);
        p.set_print_realtime(false);
        p.set_print_special(false);
        // It normally works on 30 seconds at a time; phrases are shorter, and this is much faster.
        p.set_audio_ctx(((sound.len() * 50 / RATE) as i32 + 128).clamp(512, 1500));
        // It needs at least a second.
        let mut padded;
        let sound = if sound.len() < RATE * 5 / 4 {
            padded = sound.to_vec();
            padded.resize(RATE * 5 / 4, 0.0);
            &padded
        } else {
            sound
        };
        if self.state.full(p, sound).is_err() {
            return String::new();
        }
        let text: String = self.state.as_iter().filter(|s| s.no_speech_probability() < 0.6).filter_map(|s| s.to_str_lossy().ok().map(|t| t.into_owned())).collect();
        clean(&text)
    }
}

/// Drops notes such as "[Music]" and "(applause)", and one word said over and over.
fn clean(text: &str) -> String {
    let mut out = String::new();
    let mut depth = 0;
    for c in text.chars() {
        match c {
            '[' | '(' => depth += 1,
            ']' | ')' => depth = (depth - 1).max(0),
            '♪' | '*' => {}
            _ if depth == 0 => out.push(c),
            _ => {}
        }
    }
    let words: Vec<&str> = out.split_whitespace().collect();
    if words.len() >= 8 && words.iter().collect::<std::collections::HashSet<_>>().len() * 4 <= words.len() {
        return String::new();
    }
    words.join(" ")
}

#[derive(Serialize, Clone, Debug)]
struct Heard {
    text: String,
    /// The phrase is over; the next text is a new one.
    done: bool,
}

/// Reads sound until the sender goes. `say` gets what was heard, `slow` is told once if it can't keep up.
fn run(engine: &mut Engine, sound: &mpsc::Receiver<Vec<f32>>, mut say: impl FnMut(Heard), slow: impl Fn()) {
    let mut phrase = Phrase::default();
    let mut every = RATE;
    let mut told = false;
    while let Ok(first) = sound.recv() {
        phrase.push(&first);
        while let Ok(more) = sound.try_recv() {
            phrase.push(&more);
        }
        if phrase.sound.len() > Phrase::LONGEST * 2 {
            phrase.keep_last(Phrase::LONGEST / FRAME);
            if !told {
                told = true;
                slow();
            }
        }
        let started = Instant::now();
        match phrase.next(every) {
            Next::Wait => {
                phrase.trim_quiet();
                continue;
            }
            Next::Partial => {
                phrase.read_at = phrase.sound.len();
                let text = engine.read(&phrase.sound);
                if !text.is_empty() {
                    say(Heard { text, done: false });
                }
            }
            Next::Final => {
                let text = engine.read(&phrase.take());
                say(Heard { text, done: true });
            }
        }
        // Rest twice as long as that took, so a slow PC isn't kept busy.
        every = RATE.max((started.elapsed().as_secs_f32() * 3.0 * RATE as f32) as usize);
    }
}

// ---------------------------------------------------------------- commands

#[derive(Default)]
pub struct Listening(Mutex<Option<mpsc::Sender<Vec<f32>>>>);

fn model_path(app: &AppHandle) -> Result<PathBuf, String> {
    Ok(app.path().app_data_dir().map_err(|e| e.to_string())?.join("speech").join("base.en-q5_1.bin"))
}

/// The model that came with the installer, or one downloaded by a build without it.
fn model(app: &AppHandle) -> Result<PathBuf, String> {
    let bundled = app.path().resource_dir().map(|d| d.join("speech").join("base.en-q5_1.bin"));
    match bundled {
        Ok(p) if is_whole(&p) => Ok(p),
        _ => model_path(app),
    }
}

fn is_whole(path: &Path) -> bool {
    std::fs::metadata(path).is_ok_and(|m| m.len() == MODEL_BYTES)
}

/// True when the speech model is on this PC.
#[tauri::command]
pub fn listen_ready(app: AppHandle) -> Result<bool, String> {
    Ok(is_whole(&model(&app)?))
}

async fn download(url: &str, sum: &str, to: &Path, mut progress: impl FnMut(u64)) -> Result<(), String> {
    const OFFLINE: &str = "The speech model couldn’t be downloaded. Check the internet and try again.";
    let client = reqwest::Client::builder().connect_timeout(Duration::from_secs(15)).read_timeout(Duration::from_secs(30)).build().map_err(|e| e.to_string())?;
    let mut response = client.get(url).send().await.and_then(|r| r.error_for_status()).map_err(|_| OFFLINE)?;
    let mut hash = Sha256::new();
    let mut bytes = Vec::new();
    while let Some(chunk) = response.chunk().await.map_err(|_| OFFLINE)? {
        hash.update(&chunk);
        bytes.extend_from_slice(&chunk);
        progress(bytes.len() as u64);
    }
    let got: String = hash.finalize().iter().map(|b| format!("{b:02x}")).collect();
    if got != sum {
        return Err("The speech model didn’t arrive whole. Try again.".into());
    }
    let full = |_| "There’s no room to save the speech model. It needs 60 MB.".to_string();
    std::fs::create_dir_all(to.parent().unwrap_or(to)).map_err(full)?;
    let part = to.with_extension("part");
    std::fs::write(&part, bytes).and_then(|()| std::fs::rename(&part, to)).map_err(full)
}

/// Downloads the speech model, telling the page how far it is ("listen-download", 0 to 1).
#[tauri::command]
pub async fn listen_download(app: AppHandle) -> Result<(), String> {
    let path = model_path(&app)?;
    let mut last = 0;
    download(MODEL_URL, MODEL_SHA256, &path, |n| {
        let percent = n * 100 / MODEL_BYTES;
        if percent != last {
            last = percent;
            let _ = app.emit("listen-download", percent as f64 / 100.0);
        }
    })
    .await
}

#[tauri::command(async)]
pub fn listen_start(app: AppHandle, listening: State<Listening>) -> Result<(), String> {
    let path = model(&app)?;
    let mut engine = Engine::load(&path).inspect_err(|e| {
        if e.contains("fresh copy") {
            let _ = std::fs::remove_file(&path);
        }
    })?;
    let (tx, rx) = mpsc::channel();
    *listening.0.lock().unwrap() = Some(tx); // the one before stops by itself
    std::thread::spawn(move || {
        run(
            &mut engine,
            &rx,
            |heard| {
                let _ = app.emit("heard", heard);
            },
            || {
                let _ = app.emit("listen-slow", ());
            },
        );
    });
    Ok(())
}

/// Sound from the page: 16,000 samples a second, one channel, as 32-bit floats.
#[tauri::command]
pub fn listen_push(listening: State<Listening>, request: Request<'_>) -> Result<(), String> {
    let InvokeBody::Raw(bytes) = request.body() else {
        return Err("expected raw bytes".into());
    };
    let samples = bytes.chunks_exact(4).map(|b| f32::from_le_bytes([b[0], b[1], b[2], b[3]])).map(|s| if s.is_finite() { s } else { 0.0 }).collect();
    if let Some(tx) = listening.0.lock().unwrap().as_ref() {
        let _ = tx.send(samples);
    }
    Ok(())
}

#[tauri::command]
pub fn listen_stop(listening: State<Listening>) {
    listening.0.lock().unwrap().take();
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tone(seconds: f32, level: f32) -> Vec<f32> {
        (0..(seconds * RATE as f32) as usize).map(|i| level * (i as f32 * 0.2).sin()).collect()
    }

    #[test]
    fn phrases_end_at_a_pause() {
        let mut p = Phrase::default();
        p.push(&tone(3.0, 0.001));
        assert_eq!(p.next(RATE), Next::Wait, "a quiet room is not speech");
        p.trim_quiet();
        assert_eq!(p.sound.len(), 15 * FRAME);
        p.push(&tone(1.5, 0.1));
        assert_eq!(p.next(RATE), Next::Partial);
        p.read_at = p.sound.len();
        assert_eq!(p.next(RATE), Next::Wait, "not again until there is more");
        p.push(&tone(0.7, 0.001));
        assert_eq!(p.next(RATE), Next::Final);
        let said = p.take();
        assert!((2.4..2.6).contains(&(said.len() as f32 / RATE as f32)));
        assert_eq!((p.spoken, p.sound.len()), (0, 0));

        // A knock isn't read.
        p.push(&tone(0.1, 0.5));
        p.push(&tone(2.0, 0.001));
        assert_eq!(p.next(RATE), Next::Wait);
    }

    #[test]
    fn a_long_phrase_is_cut_at_its_quietest_moment() {
        let mut p = Phrase::default();
        p.push(&tone(0.5, 0.001));
        p.push(&tone(12.0, 0.1));
        p.push(&tone(0.1, 0.002));
        p.push(&tone(1.6, 0.1));
        assert_eq!(p.next(RATE), Next::Final);
        let said = p.take().len() as f32 / RATE as f32;
        assert!((12.4..12.7).contains(&said), "{said}");
        assert!((1.5..1.8).contains(&(p.sound.len() as f32 / RATE as f32)), "the rest starts the next phrase");
        assert!(p.spoken > 50);
    }

    #[test]
    fn notes_and_loops_are_dropped() {
        assert_eq!(clean(" [Music] Turn with me (coughs) to Romans 8. ♪"), "Turn with me to Romans 8.");
        assert_eq!(clean("[BLANK_AUDIO]"), "");
        assert_eq!(clean("you you you you you you you you you"), "");
        assert_eq!(clean("holy, holy, holy is the Lord God Almighty"), "holy, holy, holy is the Lord God Almighty");
    }

    #[tokio::test]
    async fn a_damaged_download_is_refused() {
        use std::io::{Read, Write};
        let server = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let url = format!("http://{}/m", server.local_addr().unwrap());
        std::thread::spawn(move || {
            for _ in 0..2 {
                let (mut s, _) = server.accept().unwrap();
                let _ = s.read(&mut [0; 2048]);
                let _ = s.write_all(b"HTTP/1.1 200 OK\r\ncontent-length: 5\r\nconnection: close\r\n\r\nhello");
            }
        });
        let to = std::env::temp_dir().join(format!("aethercast-model-{}", std::process::id())).join("m.bin");
        assert!(download(&url, "00", &to, |_| ()).await.unwrap_err().contains("whole"));
        assert!(!to.exists());
        download(&url, "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824", &to, |_| ()).await.unwrap();
        assert_eq!(std::fs::read(&to).unwrap(), b"hello");
        let _ = std::fs::remove_dir_all(to.parent().unwrap());
        assert!(!is_whole(&to));
    }

    #[test]
    fn made_for_every_pc() {
        let info = whisper_rs::print_system_info();
        assert!(!info.contains("AVX512 = 1"), "{info}");
        #[cfg(target_arch = "x86_64")]
        assert!(info.contains("AVX2 = 1") && info.contains("FMA = 1"), "slow without these: {info}");
    }

    /// Real speech, spoken by the computer: AETHERCAST_SPEECH_MODEL is a model file and
    /// AETHERCAST_SPEECH_WAV a 16 kHz mono recording of the words in CI's "Speech" step.
    #[test]
    fn hears_a_sermon() {
        let (Some(model), Some(wav)) = (std::env::var_os("AETHERCAST_SPEECH_MODEL"), std::env::var_os("AETHERCAST_SPEECH_WAV")) else { return };
        let bytes = std::fs::read(wav).unwrap();
        let at = bytes.windows(4).position(|w| w == b"data").unwrap() + 8;
        let sound: Vec<f32> = bytes[at..].chunks_exact(2).map(|b| f32::from(i16::from_le_bytes([b[0], b[1]])) / 32768.0).collect();
        let mut engine = Engine::load(Path::new(&model)).unwrap();
        let (tx, rx) = mpsc::channel();
        // As the page sends it, but without waiting: a quarter of a second at a time.
        let seconds = sound.len() as f32 / RATE as f32;
        std::thread::spawn(move || {
            for chunk in sound.chunks(RATE / 4) {
                tx.send(chunk.to_vec()).unwrap();
                std::thread::sleep(Duration::from_millis(60));
            }
            tx.send(vec![0.0; RATE]).unwrap();
        });
        let started = Instant::now();
        let mut said = Vec::new();
        run(&mut engine, &rx, |h| { println!("{:5.1}s {h:?}", started.elapsed().as_secs_f32()); if h.done { said.push(h.text) } }, || println!("too slow"));
        println!("{seconds} seconds of speech in {:?}", started.elapsed());
        // A build without optimisation still gets the words right, but far too late.
        let again = Instant::now();
        engine.read(&vec![0.01; RATE * 5]);
        let one = again.elapsed();
        println!("5 seconds of sound read in {one:?}");
        assert!(one < Duration::from_secs(5), "too slow to listen live: {one:?}");
        let all = said.join(" ").to_lowercase();
        for word in ["romans", "corinthians", "begotten", "john"] {
            assert!(all.contains(word), "{word} is missing from: {all}");
        }
    }
}
