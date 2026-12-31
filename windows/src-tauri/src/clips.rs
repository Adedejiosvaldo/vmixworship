//! Video files: stingers as still frames, and inputs played from where they are on disk.

use std::{
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

use tauri::{webview::PageLoadEvent, AppHandle, Emitter, Manager, PhysicalPosition, WebviewWindow};

const NO_PICTURE: &str = "That file has no video AetherCast can use as a stinger.";

/// Writes up to 4 seconds as numbered PNGs, 30 a second and at most 1280 wide, keeping
/// transparency. Returns how many.
fn frames(ffmpeg: &Path, clip: &Path, dir: &Path) -> Result<usize, String> {
    std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    let run = |decoder: Option<&str>| -> Result<usize, String> {
        let mut cmd = Command::new(ffmpeg);
        cmd.args(["-hide_banner", "-loglevel", "error", "-nostdin", "-y"]);
        if let Some(d) = decoder {
            cmd.args(["-c:v", d]);
        }
        cmd.arg("-i").arg(clip);
        cmd.args(["-map", "0:v:0", "-t", "4", "-vf", "fps=30,scale='min(1280,iw)':-2,format=rgba", "-frames:v", "120"]);
        cmd.arg(dir.join("%03d.png"));
        let out = crate::hidden(&mut cmd).stdin(Stdio::null()).output().map_err(|_| "Stingers need FFmpeg. See Settings, Streaming.".to_string())?;
        let count = std::fs::read_dir(dir).map_err(|e| e.to_string())?.count();
        if out.status.success() && count > 0 { Ok(count) } else { Err(NO_PICTURE.into()) }
    };
    // FFmpeg's own WebM decoders drop transparency; libvpx keeps it.
    let webm = clip.extension().is_some_and(|e| e.eq_ignore_ascii_case("webm"));
    let result = if webm { run(Some("libvpx-vp9")).or_else(|_| run(Some("libvpx"))).or_else(|_| run(None)) } else { run(None) };
    if result.is_err() {
        let _ = std::fs::remove_dir_all(dir);
    }
    result
}

/// Imports a clip into the media store's `folder`, replacing the stinger before it.
#[tauri::command(async)]
pub fn stinger_import(app: AppHandle, path: PathBuf, folder: String, ffmpeg: Option<String>) -> Result<usize, String> {
    if !folder.starts_with("stinger-") || !folder.chars().all(|c| c.is_ascii_alphanumeric() || c == '-') {
        return Err("invalid name".into());
    }
    let media = app.path().app_data_dir().map_err(|e| e.to_string())?.join("media");
    let count = frames(&crate::ffmpeg_path(&app, ffmpeg), &path, &media.join(&folder))?;
    for old in std::fs::read_dir(&media).into_iter().flatten().flatten() {
        let name = old.file_name().to_string_lossy().into_owned();
        if name.starts_with("stinger-") && name != folder {
            let _ = std::fs::remove_dir_all(old.path());
        }
    }
    Ok(count)
}

fn is_video(path: &Path) -> bool {
    const KINDS: [&str; 6] = ["mp4", "m4v", "mov", "webm", "mkv", "avi"];
    path.extension().is_some_and(|e| KINDS.iter().any(|k| e.eq_ignore_ascii_case(k)))
}

/// Lets the page play this one video from where it is, so big files aren't copied.
#[tauri::command]
pub fn video_allow(app: AppHandle, path: PathBuf) -> Result<(), String> {
    if !is_video(&path) {
        return Err("That isn't a video file.".into());
    }
    if !path.is_file() {
        return Err("File not found".into());
    }
    app.asset_protocol_scope().allow_file(&path).map_err(|e| e.to_string())
}

/// Opens a web page in its own window, which the switcher then captures. The page gets no
/// access to AetherCast (capabilities/default.json names the windows that do).
#[tauri::command]
pub async fn web_open(app: AppHandle, id: String, url: String, title: String) -> Result<(), String> {
    let url: tauri::Url = url.parse().map_err(|_| "That isn't a web address.".to_string())?;
    if !matches!(url.scheme(), "http" | "https") {
        return Err("Use a link that starts with https://".into());
    }
    let label = web_label(&id)?;
    if let Some(w) = app.get_webview_window(&label) {
        let _ = w.unminimize();
        let _ = w.set_focus();
        return w.navigate(url).map_err(|e| e.to_string());
    }
    web_window(&app, &label, url, title).map(|_| ())
}

/// The page's window. web-page.js fills it with the page's video while it's on the projector.
/// It has no way to call AetherCast; asking for this address is how it says "take me off".
fn web_window(app: &AppHandle, label: &str, url: tauri::Url, title: String) -> Result<WebviewWindow, String> {
    let handle = app.clone();
    tauri::WebviewWindowBuilder::new(app, label, tauri::WebviewUrl::External(url))
        .title(title)
        .inner_size(1280.0, 720.0)
        .background_color(tauri::window::Color(0, 0, 0, 255))
        .initialization_script(include_str!("web-page.js"))
        .on_navigation(move |url| {
            let off = url.host_str() == Some("aethercast.invalid");
            if off {
                let _ = handle.emit_to("main", "web-screen-off", ());
            }
            !off
        })
        .on_page_load(|w, load| {
            // The page moved on (the next video) while it was on the projector.
            if load.event() == PageLoadEvent::Finished && w.is_fullscreen().unwrap_or(false) {
                let _ = w.eval("window.__aethercast?.full(true)");
            }
        })
        .build()
        .map_err(|e| e.to_string())
}

/// Puts a page full screen on `monitor` (or on the only screen), or takes it off again.
#[tauri::command]
#[allow(clippy::too_many_arguments)]
pub async fn web_screen(app: AppHandle, id: String, url: String, title: String, monitor: Option<usize>, on: bool, play: bool) -> Result<(), String> {
    let label = web_label(&id)?;
    let main = app.get_webview_window("main");
    if !on {
        let Some(w) = app.get_webview_window(&label) else { return Ok(()) };
        let _ = w.eval(format!("window.__aethercast?.full(false); window.__aethercast?.mute(false, true); window.__aethercast?.play({play})"));
        let _ = w.set_always_on_top(false);
        let _ = w.set_fullscreen(false);
        let _ = w.set_decorations(true);
        let _ = w.set_size(tauri::LogicalSize::new(1280.0, 720.0));
        // Back beside the controls, and behind them. Not minimised: the switcher may be using its picture.
        if let Some(main) = main {
            if let Ok(at) = main.outer_position() {
                let _ = w.set_position(PhysicalPosition::new(at.x + 60, at.y + 60));
            }
            let _ = main.set_focus();
        }
        return Ok(());
    }
    let w = match app.get_webview_window(&label) {
        Some(w) => w,
        None => {
            let url: tauri::Url = url.parse().map_err(|_| "That isn't a web address.".to_string())?;
            if !matches!(url.scheme(), "http" | "https") {
                return Err("Use a link that starts with https://".into());
            }
            web_window(&app, &label, url, title)?
        }
    };
    let screens = app.available_monitors().map_err(|e| e.to_string())?;
    let _ = w.unminimize();
    let _ = w.set_fullscreen(false);
    if let Some(m) = monitor.and_then(|i| screens.get(i)) {
        let _ = w.set_position(PhysicalPosition::new(m.position().x, m.position().y));
    }
    let _ = w.set_decorations(false);
    w.set_fullscreen(true).map_err(|e| e.to_string())?;
    let _ = w.set_always_on_top(true); // over the slides
    let _ = w.show();
    let _ = w.eval(format!("window.__aethercast?.full(true); window.__aethercast?.play({play})"));
    // With its own screen, the keyboard stays with the controls. Without, Esc has to reach the page.
    match (monitor, main) {
        (Some(_), Some(main)) => drop(main.set_focus()),
        _ => drop(w.set_focus()),
    }
    Ok(())
}

/// Play, pause and sound for a page on the projector.
#[tauri::command]
pub fn web_media(app: AppHandle, id: String, action: String) -> Result<(), String> {
    let call = match action.as_str() {
        "play" => "play(true)",
        "pause" => "play(false)",
        "mute" => "mute(true)",
        "unmute" => "mute(false)",
        _ => return Err("unknown action".into()),
    };
    let w = app.get_webview_window(&web_label(&id)?).ok_or("That page is closed.")?;
    w.eval(format!("window.__aethercast?.{call}")).map_err(|e| e.to_string())
}

#[tauri::command]
pub fn web_close(app: AppHandle, id: String) {
    if let Some(w) = web_label(&id).ok().and_then(|l| app.get_webview_window(&l)) {
        let _ = w.close();
    }
}

fn web_label(id: &str) -> Result<String, String> {
    let ok = !id.is_empty() && id.chars().all(|c| c.is_ascii_alphanumeric());
    ok.then(|| format!("web-{id}")).ok_or_else(|| "invalid name".into())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names() {
        assert_eq!(web_label("ab12").unwrap(), "web-ab12");
        assert!(web_label("../main").is_err() && web_label("").is_err());
        assert!(is_video(Path::new("a.MP4")) && !is_video(Path::new("a.exe")) && !is_video(Path::new("mp4")));
    }

    /// Real clips with transparency, through FFmpeg (AETHERCAST_FFMPEG).
    #[test]
    fn stinger_keeps_transparency() {
        let Some(ffmpeg) = std::env::var_os("AETHERCAST_FFMPEG").map(PathBuf::from) else { return };
        let dir = std::env::temp_dir().join(format!("aethercast-stinger-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        for (name, codec) in [("a.mov", vec!["-c:v", "prores_ks", "-profile:v", "4444", "-pix_fmt", "yuva444p10le"]), ("b.webm", vec!["-c:v", "libvpx-vp9", "-pix_fmt", "yuva420p", "-b:v", "1M"])] {
            let clip = dir.join(name);
            // Half-transparent red, 5 seconds at 25 frames a second.
            let made = Command::new(&ffmpeg)
                .args(["-loglevel", "error", "-y", "-f", "lavfi", "-i", "color=red@0.5:s=320x180:r=25:d=5,format=rgba"])
                .args(codec)
                .arg(&clip)
                .status()
                .unwrap();
            assert!(made.success());
            let out = dir.join(format!("frames-{name}"));
            assert_eq!(frames(&ffmpeg, &clip, &out).unwrap(), 120, "{name}: 4 seconds at 30");
            let raw = Command::new(&ffmpeg).args(["-loglevel", "error", "-i"]).arg(out.join("060.png")).args(["-f", "rawvideo", "-pix_fmt", "rgba", "-"]).output().unwrap().stdout;
            assert_eq!(raw.len(), 320 * 180 * 4);
            assert!((110..=145).contains(&raw[3]), "{name}: alpha {}", raw[3]);
        }
        std::fs::write(dir.join("c.mov"), "not a video").unwrap();
        assert_eq!(frames(&ffmpeg, &dir.join("c.mov"), &dir.join("none")).unwrap_err(), NO_PICTURE);
        assert!(!dir.join("none").exists());
        let _ = std::fs::remove_dir_all(dir);
    }
}
