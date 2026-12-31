//! AetherCast Studio (Windows) — native side.
//!
//! The UI (switcher, presentation, mixer) runs in the system WebView2. This
//! side does the things a web page can't: read the bundled Bible database,
//! save the library to disk, write recordings, push the program feed to an
//! RTMP/SRT server through ffmpeg, and place output windows on monitors.

mod bibles;
mod clips;
mod decks;
mod files;
mod guard;
mod link;
mod listen;
mod ndi;
mod ptz;
mod quality;
mod songs;
mod streams;
mod system;

use std::{
    fs::{self, File},
    io::Write,
    path::{Path, PathBuf},
    process::{Child, ChildStdin, Command, Stdio},
    sync::Mutex,
};

use rusqlite::{params, Connection, OpenFlags};
use serde::Serialize;
use tauri::{
    ipc::{InvokeBody, Request},
    webview::NewWindowResponse,
    AppHandle, Emitter, Manager, PhysicalPosition, RunEvent, State, WebviewUrl,
    WebviewWindowBuilder, WindowEvent,
};

// ---------------------------------------------------------------- state

struct Bible(Mutex<Option<Connection>>);

/// Where a recording goes: straight to disk, or through ffmpeg for HEVC and ProRes.
enum Recording {
    File(File, PathBuf),
    Encoder(Child, ChildStdin, PathBuf),
}

#[derive(Default)]
struct Sinks {
    recording: Mutex<Option<Recording>>,
}

// ---------------------------------------------------------------- bible

#[derive(Serialize)]
struct Book {
    id: i64,
    name: String,
    testament: String,
    chapters: i64,
}

#[derive(Serialize)]
struct Verse {
    book: String,
    chapter: i64,
    verse: i64,
    text: String,
}

fn with_bible<T>(
    bible: &State<Bible>,
    f: impl FnOnce(&Connection) -> rusqlite::Result<T>,
) -> Result<T, String> {
    let guard = bible.0.lock().map_err(|e| e.to_string())?;
    let conn = guard.as_ref().ok_or("Bible database not found")?;
    f(conn).map_err(|e| e.to_string())
}

#[tauri::command]
fn bible_books(bible: State<Bible>) -> Result<Vec<Book>, String> {
    with_bible(&bible, |c| {
        let mut stmt =
            c.prepare("SELECT id, name, testament, total_chapters FROM books ORDER BY id")?;
        let rows = stmt.query_map([], |r| {
            Ok(Book {
                id: r.get(0)?,
                name: r.get(1)?,
                testament: r.get(2)?,
                chapters: r.get(3)?,
            })
        })?;
        rows.collect()
    })
}

/// How many verses each chapter has: (book, chapter, count).
#[tauri::command]
fn bible_verse_counts(bible: State<Bible>) -> Result<Vec<(String, i64, i64)>, String> {
    with_bible(&bible, |c| {
        let mut stmt = c.prepare(
            "SELECT b.name, v.chapter, MAX(v.verse) FROM verses v JOIN books b ON b.id = v.book_id WHERE v.translation = 'KJV' GROUP BY b.id, v.chapter",
        )?;
        let rows = stmt.query_map([], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)))?;
        rows.collect()
    })
}

/// Every verse, for recognising quotes in speech.
#[tauri::command(async)]
fn bible_all(bible: State<Bible>, translation: String) -> Result<Vec<Verse>, String> {
    with_bible(&bible, |c| {
        let mut stmt = c.prepare("SELECT b.name, v.chapter, v.verse, v.text FROM verses v JOIN books b ON b.id = v.book_id WHERE v.translation = ?1 ORDER BY v.id")?;
        let rows = stmt.query_map([translation], |r| Ok(Verse { book: r.get(0)?, chapter: r.get(1)?, verse: r.get(2)?, text: r.get(3)? }))?;
        rows.collect()
    })
}

#[tauri::command]
fn bible_translations(bible: State<Bible>) -> Result<Vec<String>, String> {
    with_bible(&bible, |c| {
        let mut stmt = c.prepare("SELECT DISTINCT translation FROM verses ORDER BY translation")?;
        let rows = stmt.query_map([], |r| r.get(0))?;
        rows.collect()
    })
}

fn query_passage(
    c: &Connection,
    translation: &str,
    book: &str,
    chapter: i64,
    start: i64,
    end: i64,
) -> rusqlite::Result<Vec<Verse>> {
    let mut stmt = c.prepare_cached(
        "SELECT b.name, v.chapter, v.verse, v.text FROM all_verses v
         JOIN books b ON v.book_id = b.id
         WHERE v.translation = ?1 AND LOWER(b.name) = LOWER(?2)
           AND v.chapter = ?3 AND v.verse BETWEEN ?4 AND ?5
         ORDER BY v.verse",
    )?;
    let rows = stmt.query_map(params![translation, book, chapter, start, end], verse_row)?;
    rows.collect()
}

fn verse_row(r: &rusqlite::Row) -> rusqlite::Result<Verse> {
    Ok(Verse {
        book: r.get(0)?,
        chapter: r.get(1)?,
        verse: r.get(2)?,
        text: r.get(3)?,
    })
}

/// Verses containing every word of `text` (case-insensitive), in Bible order.
fn query_search(
    c: &Connection,
    translation: &str,
    text: &str,
    limit: i64,
) -> rusqlite::Result<Vec<Verse>> {
    let words: Vec<String> = text
        .split_whitespace()
        .take(6)
        .map(|w| w.replace(['%', '_'], ""))
        .map(|w| w.trim_matches([',', '.', ';', ':', '?', '!', '"', '“', '”']).to_string())
        .filter(|w| !w.is_empty())
        // Some translations print ’ and some ', so either finds both.
        .map(|w| format!("%{}%", w.replace(['’', '‘'], "'")))
        .collect();
    if words.is_empty() {
        return Ok(vec![]);
    }
    let mut sql = String::from(
        "SELECT b.name, v.chapter, v.verse, v.text FROM all_verses v
         JOIN books b ON v.book_id = b.id WHERE v.translation = ?1",
    );
    for i in 0..words.len() {
        sql.push_str(&format!(" AND REPLACE(REPLACE(v.text, '’', ''''), '‘', '''') LIKE ?{}", i + 2));
    }
    sql.push_str(&format!(" ORDER BY v.id LIMIT {}", limit.clamp(1, 200)));
    let mut stmt = c.prepare(&sql)?;
    let mut args: Vec<&dyn rusqlite::ToSql> = vec![&translation];
    for w in &words {
        args.push(w);
    }
    let rows = stmt.query_map(args.as_slice(), verse_row)?;
    rows.collect()
}

#[tauri::command]
fn bible_passage(
    bible: State<Bible>,
    translation: String,
    book: String,
    chapter: i64,
    start: i64,
    end: i64,
) -> Result<Vec<Verse>, String> {
    with_bible(&bible, |c| {
        query_passage(c, &translation, &book, chapter, start, end)
    })
}

#[tauri::command(async)]
fn bible_search(
    bible: State<Bible>,
    translation: String,
    text: String,
    limit: Option<i64>,
) -> Result<Vec<Verse>, String> {
    with_bible(&bible, |c| {
        query_search(c, &translation, &text, limit.unwrap_or(40))
    })
}

fn open_bible(app: &AppHandle) -> Option<Connection> {
    let mut candidates = vec![];
    if let Ok(dir) = app.path().resource_dir() {
        candidates.push(dir.join("bible.sqlite"));
    }
    // Running from source (`npm run dev`): use the database shared with the macOS app.
    candidates.push(
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../Sources/AetherCast/Resources/bible.sqlite"),
    );
    candidates
        .into_iter()
        .find(|p| p.exists())
        .and_then(|p| Connection::open_with_flags(p, OpenFlags::SQLITE_OPEN_READ_ONLY).ok())
}

// ---------------------------------------------------------------- library storage

fn data_file(app: &AppHandle, name: &str) -> Result<PathBuf, String> {
    if name.is_empty()
        || !name
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    {
        return Err("invalid name".into());
    }
    let dir = app.path().app_data_dir().map_err(|e| e.to_string())?;
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    Ok(dir.join(format!("{name}.json")))
}

#[tauri::command]
fn data_load(app: AppHandle, name: String) -> Result<Option<String>, String> {
    let path = data_file(&app, &name)?;
    Ok(fs::read_to_string(path).ok())
}

#[tauri::command]
async fn data_save(app: AppHandle, name: String, json: String) -> Result<(), String> {
    let path = data_file(&app, &name)?;
    // Write then rename so a crash mid-save can't corrupt the library.
    let tmp = path.with_extension("json.tmp");
    fs::write(&tmp, json).map_err(|e| e.to_string())?;
    fs::rename(&tmp, &path).map_err(|e| e.to_string())
}

// ---------------------------------------------------------------- recording

fn raw_bytes<'a>(request: &'a Request<'_>) -> Result<&'a [u8], String> {
    match request.body() {
        InvokeBody::Raw(bytes) => Ok(bytes),
        _ => Err("expected raw bytes".into()),
    }
}

fn recordings_dir(app: &AppHandle, folder: Option<String>) -> Result<PathBuf, String> {
    let dir = match folder.filter(|f| !f.trim().is_empty()) {
        Some(f) => PathBuf::from(f),
        None => app
            .path()
            .video_dir()
            .or_else(|_| app.path().home_dir())
            .map_err(|e| e.to_string())?
            .join("AetherCast"),
    };
    fs::create_dir_all(&dir).map_err(|e| format!("Couldn't use the recordings folder: {e}"))?;
    Ok(dir)
}

/// True when this ffmpeg can really use the encoder on this computer: a listed hardware
/// encoder may have no hardware behind it.
fn encoder_works(ffmpeg: &PathBuf, codec: &str) -> bool {
    hidden(Command::new(ffmpeg).args([
        "-hide_banner", "-loglevel", "error", "-f", "lavfi", "-i", "color=s=640x360:r=30:d=0.2", "-c:v", codec, "-f", "null", "-",
    ]))
    .stdin(Stdio::null())
    .stdout(Stdio::null())
    .stderr(Stdio::null())
    .status()
    .is_ok_and(|s| s.success())
}

/// `format`: "hevc" or "prores". Both stay playable if the app dies part-way.
fn recording_encoder(ffmpeg: &PathBuf, format: &str, kbps: u32, fps: u32, path: &Path) -> Result<(Child, ChildStdin), String> {
    if hidden(Command::new(ffmpeg).arg("-version")).stdin(Stdio::null()).stdout(Stdio::null()).status().is_err() {
        return Err(streams::NO_FFMPEG.into());
    }
    let mut args: Vec<String> = ["-hide_banner", "-loglevel", "error", "-n", "-fflags", "+genpts", "-i", "pipe:0", "-map", "0:v:0", "-map", "0:a:0?", "-r"]
        .map(String::from)
        .to_vec();
    args.push(fps.clamp(10, 60).to_string());
    if format == "prores" {
        args.extend(["-c:v", "prores_ks", "-profile:v", "2", "-vendor", "apl0", "-pix_fmt", "yuv422p10le", "-c:a", "pcm_s16le", "-ar", "48000"].map(String::from));
    } else {
        let codec = ["hevc_nvenc", "hevc_qsv", "hevc_amf", "hevc_mf", "hevc_videotoolbox", "libx265"]
            .into_iter()
            .find(|c| encoder_works(ffmpeg, c))
            .ok_or("This computer can't record HEVC. Choose another format in Settings › Recording.")?;
        args.extend(["-c:v", codec].map(String::from));
        if codec == "libx265" {
            args.extend(["-preset", "ultrafast", "-x265-params", "log-level=error"].map(String::from));
        }
        args.push("-b:v".into());
        args.push(format!("{}k", kbps.clamp(2_000, 100_000)));
        args.extend(["-g", &(fps * 2).to_string(), "-pix_fmt", "yuv420p", "-tag:v", "hvc1", "-c:a", "aac", "-b:a", "192k", "-ar", "48000"].map(String::from));
    }
    args.extend(["-movflags", "+frag_keyframe+empty_moov+default_base_moof"].map(String::from));
    args.push(path.to_string_lossy().into_owned());
    let mut child = hidden(Command::new(ffmpeg).args(args))
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|e| e.to_string())?;
    let stdin = child.stdin.take().ok_or("could not open the encoder")?;
    Ok((child, stdin))
}

#[derive(serde::Deserialize)]
#[serde(rename_all = "camelCase")]
struct Encoded {
    format: String,
    kbps: u32,
    fps: u32,
    ffmpeg: Option<String>,
}

#[tauri::command]
async fn rec_start(
    app: AppHandle,
    sinks: State<'_, Sinks>,
    file_name: String,
    folder: Option<String>,
    encoded: Option<Encoded>,
) -> Result<String, String> {
    let safe: String = file_name
        .chars()
        .filter(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.'))
        .collect();
    let path = recordings_dir(&app, folder)?.join(safe);
    let recording = match encoded {
        Some(e) => {
            let (child, stdin) = recording_encoder(&ffmpeg_path(&app, e.ffmpeg), &e.format, e.kbps, e.fps, &path)?;
            Recording::Encoder(child, stdin, path.clone())
        }
        None => Recording::File(File::create(&path).map_err(|e| e.to_string())?, path.clone()),
    };
    *sinks.recording.lock().unwrap() = Some(recording);
    Ok(path.to_string_lossy().into_owned())
}

#[tauri::command]
async fn rec_chunk(request: Request<'_>, sinks: State<'_, Sinks>) -> Result<(), String> {
    let bytes = raw_bytes(&request)?;
    match sinks.recording.lock().unwrap().as_mut() {
        Some(Recording::File(file, _)) => file.write_all(bytes).map_err(|e| e.to_string()),
        Some(Recording::Encoder(_, stdin, _)) => stdin.write_all(bytes).map_err(|_| "the encoder stopped. Is the disk full?".into()),
        None => Ok(()),
    }
}

fn finish_recording(sinks: &Sinks) -> Option<String> {
    let recording = sinks.recording.lock().unwrap().take()?;
    let path = match recording {
        Recording::File(mut f, p) => {
            let _ = f.flush();
            p
        }
        Recording::Encoder(mut child, stdin, p) => {
            drop(stdin); // it finishes the file
            let _ = child.wait();
            p
        }
    };
    Some(path.to_string_lossy().into_owned())
}

#[tauri::command]
async fn rec_stop(app: AppHandle) -> Result<Option<String>, String> {
    tauri::async_runtime::spawn_blocking(move || finish_recording(&app.state::<Sinks>())).await.map_err(|e| e.to_string())
}

#[tauri::command]
fn open_recordings_folder(app: AppHandle, folder: Option<String>) -> Result<(), String> {
    let dir = recordings_dir(&app, folder)?;
    #[cfg(target_os = "windows")]
    let opener = "explorer";
    #[cfg(target_os = "macos")]
    let opener = "open";
    #[cfg(all(not(target_os = "windows"), not(target_os = "macos")))]
    let opener = "xdg-open";
    Command::new(opener)
        .arg(dir)
        .spawn()
        .map(|_| ())
        .map_err(|e| e.to_string())
}

// ---------------------------------------------------------------- ffmpeg (streaming, HEVC and ProRes)

fn hidden(cmd: &mut Command) -> &mut Command {
    #[cfg(target_os = "windows")]
    {
        use std::os::windows::process::CommandExt;
        const CREATE_NO_WINDOW: u32 = 0x0800_0000;
        cmd.creation_flags(CREATE_NO_WINDOW);
    }
    cmd
}

/// The installers carry a copy (scripts/fetch-ffmpeg.mjs). Builds without it fall back to
/// whatever is on PATH.
fn ffmpeg_path(app: &AppHandle, custom: Option<String>) -> PathBuf {
    if let Some(p) = custom.filter(|p| !p.trim().is_empty()) {
        return PathBuf::from(p);
    }
    let exe = if cfg!(windows) {
        "ffmpeg.exe"
    } else {
        "ffmpeg"
    };
    if let Ok(dir) = app.path().resource_dir() {
        let local = dir.join(exe);
        if local.exists() {
            return local;
        }
    }
    PathBuf::from(exe)
}

#[tauri::command]
async fn ffmpeg_check(app: AppHandle, path: Option<String>) -> Result<String, String> {
    let out = hidden(Command::new(ffmpeg_path(&app, path)).arg("-version"))
        .stdin(Stdio::null())
        .output()
        .map_err(|_| streams::NO_FFMPEG.to_string())?;
    let text = String::from_utf8_lossy(&out.stdout);
    Ok(text.lines().next().unwrap_or("ffmpeg").to_string())
}

// ---------------------------------------------------------------- output windows

#[derive(Serialize)]
struct MonitorInfo {
    index: usize,
    name: String,
    width: u32,
    height: u32,
    primary: bool,
}

#[tauri::command]
fn list_monitors(app: AppHandle) -> Result<Vec<MonitorInfo>, String> {
    let primary = app.primary_monitor().ok().flatten().map(|m| *m.position());
    let monitors = app.available_monitors().map_err(|e| e.to_string())?;
    Ok(monitors
        .iter()
        .enumerate()
        .map(|(i, m)| MonitorInfo {
            index: i,
            name: m
                .name()
                .cloned()
                .unwrap_or_else(|| format!("Display {}", i + 1)),
            width: m.size().width,
            height: m.size().height,
            primary: Some(*m.position()) == primary,
        })
        .collect())
}

/// Opens (or moves) the projector ("foh") or stage-display ("stage") window.
/// `monitor` = None opens a normal resizable window for testing on one screen.
#[tauri::command]
async fn open_output(app: AppHandle, kind: String, monitor: Option<usize>) -> Result<(), String> {
    let (page, title) = match kind.as_str() {
        "foh" => ("output.html", "AetherCast — Projector"),
        "stage" => ("stage.html", "AetherCast — Stage Display"),
        _ => return Err("unknown output".into()),
    };
    let window = match app.get_webview_window(&kind) {
        Some(w) => w,
        None => WebviewWindowBuilder::new(&app, &kind, WebviewUrl::App(page.into()))
            .title(title)
            .inner_size(960.0, 540.0)
            .background_color(tauri::window::Color(0, 0, 0, 255))
            .build()
            .map_err(|e| e.to_string())?,
    };
    match monitor.and_then(|i| app.available_monitors().ok()?.into_iter().nth(i)) {
        Some(m) => {
            let _ = window.set_fullscreen(false);
            let _ = window.set_position(PhysicalPosition::new(m.position().x, m.position().y));
            let _ = window.set_decorations(false);
            let _ = window.set_fullscreen(true);
        }
        None => {
            let _ = window.set_fullscreen(false);
            let _ = window.set_decorations(true);
        }
    }
    let _ = window.show();
    Ok(())
}

#[tauri::command]
fn close_output(app: AppHandle, kind: String) {
    if let Some(w) = app.get_webview_window(&kind) {
        let _ = w.close();
    }
}

// ---------------------------------------------------------------- app

#[cfg_attr(mobile, tauri::mobile_entry_point)]
/// The control window. It may open one other window itself: Multiview, which it draws
/// into directly (window.open keeps the two pages linked, and the camera pictures are
/// only in this window).
fn main_window(app: &AppHandle) -> tauri::Result<()> {
    let config = app
        .config()
        .app
        .windows
        .iter()
        .find(|w| w.label == "main")
        .cloned()
        .expect("main window in tauri.conf.json");
    let handle = app.clone();
    #[allow(unused_mut)] // only changed on Windows
    let mut builder = WebviewWindowBuilder::from_config(app, &config)?;
    // Lets the release check (scripts/check-installed.mjs) look inside the installed app. The
    // first part is what Tauri passes by itself, which setting our own replaces.
    #[cfg(windows)]
    if let Some(port) = std::env::var("AETHERCAST_CHECK_PORT").ok().and_then(|p| p.parse::<u16>().ok()) {
        builder = builder.additional_browser_args(&format!(
            "--disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection --remote-debugging-port={port}"
        ));
    }
    builder
        .on_new_window(move |url, features| {
            if !url.path().ends_with("/multiview.html") {
                return NewWindowResponse::Deny;
            }
            if let Some(existing) = handle.get_webview_window("multiview") {
                let _ = existing.set_focus();
                return NewWindowResponse::Deny;
            }
            let built = WebviewWindowBuilder::new(&handle, "multiview", WebviewUrl::External("about:blank".parse().unwrap()))
                .window_features(features)
                .title("AetherCast - Broadcast Multiviewer")
                .min_inner_size(640.0, 400.0)
                .background_color(tauri::window::Color(10, 13, 15, 255))
                .build();
            match built {
                Ok(window) => NewWindowResponse::Create { window },
                Err(_) => NewWindowResponse::Deny,
            }
        })
        .build()?;
    Ok(())
}

pub fn run() {
    let app = tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .manage(Sinks::default())
        .manage(streams::Streams::default())
        .manage(system::Cpu::new())
        .manage(ndi::Ndi::default())
        .manage(ptz::Ptz::default())
        .manage(listen::Listening::default())
        .setup(|app| {
            let store = bibles::Store::new(app.path().app_data_dir()?.join("bibles.sqlite"));
            let conn = open_bible(app.handle());
            if let Some(c) = &conn {
                store.attach(c)?;
            }
            app.manage(store);
            app.manage(Bible(Mutex::new(conn)));
            app.manage(link::Link::new(app.handle().clone()));
            main_window(app.handle())?;
            Ok(())
        })
        .on_window_event(|window, event| {
            // Closing the control window closes the projector and stage windows too.
            if window.label() == "main" {
                if let WindowEvent::CloseRequested { .. } = event {
                    for (label, w) in window.app_handle().webview_windows() {
                        if label != "main" {
                            let _ = w.close();
                        }
                    }
                }
            }
            if let WindowEvent::Destroyed = event {
                let _ = window
                    .app_handle()
                    .emit("output-closed", window.label().to_string());
            }
        })
        .invoke_handler(tauri::generate_handler![
            bible_books,
            bible_translations,
            bible_verse_counts,
            bible_all,
            bible_passage,
            bible_search,
            bibles::bible_added,
            bibles::bible_import,
            bibles::bible_remove,
            bibles::bible_online_list,
            bibles::bible_online_add,
            bibles::bible_online_chapter,
            ptz::ptz_send,
            songs::lyrics_search,
            songs::lyrics_tidy,
            songs::songs_import,
            songs::easyworship_folder,
            songs::planning_get,
            clips::stinger_import,
            clips::video_allow,
            clips::web_open,
            clips::web_close,
            clips::web_screen,
            clips::web_media,
            system::font_families,
            system::update_latest,
            system::update_open,
            listen::listen_ready,
            listen::listen_download,
            listen::listen_start,
            listen::listen_push,
            listen::listen_stop,
            decks::deck_pdf,
            decks::deck_done,
            data_load,
            data_save,
            rec_start,
            rec_chunk,
            rec_stop,
            open_recordings_folder,
            ffmpeg_check,
            streams::stream_start,
            streams::stream_chunk,
            streams::stream_prepare,
            quality::upload_speed,
            streams::stream_stop,
            list_monitors,
            open_output,
            close_output,
            system::cpu_usage,
            ndi::ndi_info,
            ndi::ndi_sources,
            ndi::ndi_set_addresses,
            ndi::ndi_receive_start,
            ndi::ndi_receive_stop,
            ndi::ndi_receive_status,
            ndi::ndi_send_start,
            ndi::ndi_send_stop,
            ndi::ndi_send_video,
            ndi::ndi_send_audio,
            ndi::ndi_open_link,
            files::pick_open,
            files::pick_files,
            files::pick_save,
            files::pick_folder,
            files::file_read_text,
            files::file_write_text,
            files::file_read_bytes,
            files::file_mtime,
            files::media_save,
            files::media_load,
            files::media_import,
            files::media_file,
            link::link_configure,
            link::link_set_tokens,
            link::link_publish_state,
            link::link_publish_image,
            link::link_reply,
            link::link_discover,
            link::link_qr,
            link::qr_matrix,
            link::link_follow,
            link::link_unfollow,
            link::link_lead_command,
            link::link_lead_fetch,
            link::link_lead_image,
        ])
        .build(tauri::generate_context!())
        .expect("error while building AetherCast");

    app.run(|handle, event| {
        if let RunEvent::Exit = event {
            // A normal quit: there is nothing to put back next time (src/js/recovery.js).
            if let Ok(note) = data_file(handle, "live-session") {
                let _ = fs::remove_file(note);
            }
            handle.state::<link::Link>().shutdown();
            handle.state::<ndi::Ndi>().shutdown();
            handle.state::<streams::Streams>().stop();
            finish_recording(&handle.state::<Sinks>());
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    fn db() -> Connection {
        let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../Sources/AetherCast/Resources/bible.sqlite");
        let c = Connection::open_with_flags(path, OpenFlags::SQLITE_OPEN_READ_ONLY).expect("bible.sqlite");
        c.execute_batch("CREATE TEMP VIEW all_verses AS SELECT * FROM main.verses").unwrap();
        c
    }

    #[test]
    fn passage_lookup() {
        let v = query_passage(&db(), "KJV", "john", 3, 16, 17).unwrap();
        assert_eq!(v.len(), 2);
        assert_eq!(v[0].book, "John");
        assert!(v[0].text.starts_with("For God so loved the world"));
        let whole = query_passage(&db(), "WEB", "Psalms", 23, 1, 999).unwrap();
        assert_eq!(whole.len(), 6);
    }

    /// Needs AETHERCAST_FFMPEG=/path/to/ffmpeg; skipped without it.
    #[test]
    fn records_hevc_and_prores_that_survive_a_crash() {
        let Ok(ffmpeg) = std::env::var("AETHERCAST_FFMPEG") else { return };
        let ffmpeg = PathBuf::from(ffmpeg);
        let source = Command::new(&ffmpeg)
            .args(["-loglevel", "error", "-f", "lavfi", "-i", "testsrc2=size=640x360:rate=30:d=6", "-f", "lavfi", "-i", "sine=440:d=6", "-c:v", "libvpx",
                "-b:v", "4M", "-c:a", "libopus", "-f", "webm", "pipe:1"])
            .output()
            .unwrap()
            .stdout;
        for (format, ext, words) in [("hevc", "mp4", "hevc"), ("prores", "mov", "prores")] {
            for crash in [false, true] {
                let path = std::env::temp_dir().join(format!("aethercast-rec-{}-{crash}.{ext}", std::process::id()));
                let _ = fs::remove_file(&path);
                let (mut child, mut stdin) = recording_encoder(&ffmpeg, format, 8000, 30, &path).unwrap();
                stdin.write_all(&source).unwrap();
                if crash {
                    std::thread::sleep(std::time::Duration::from_secs(3));
                    child.kill().unwrap();
                }
                drop(stdin);
                child.wait().unwrap();
                let out = Command::new(&ffmpeg).args(["-hide_banner", "-i"]).arg(&path).args(["-f", "null", "-"]).output().unwrap();
                let info = String::from_utf8_lossy(&out.stderr).to_string();
                assert!(out.status.success() && info.contains(words) && info.contains("Audio:"), "{format} {crash}: {info}");
                fs::remove_file(path).unwrap();
            }
        }
    }

    #[test]
    fn word_search() {
        let v = query_search(&db(), "KJV", "shepherd want", 10).unwrap();
        assert!(v
            .iter()
            .any(|x| x.book == "Psalms" && x.chapter == 23 && x.verse == 1));
        assert!(query_search(&db(), "KJV", "   ", 10).unwrap().is_empty());
        // LIKE wildcards typed by the user are ignored, not interpreted.
        assert!(query_search(&db(), "KJV", "%", 10).unwrap().is_empty());
        // Either apostrophe works in every translation, and commas don't matter.
        for (code, words) in [("KJV", "LORD's"), ("KJV", "LORD’s"), ("YLT", "God's"), ("YLT", "God’s"), ("KJV", "faith, hope,")] {
            let found = query_search(&db(), code, words, 10).unwrap();
            let first = words.split(',').next().unwrap().replace('’', "'").to_lowercase();
            assert!(!found.is_empty(), "{code} {words}");
            assert!(found.iter().all(|v| v.text.replace('’', "'").to_lowercase().contains(&first)), "{code} {words}");
        }
    }
}
