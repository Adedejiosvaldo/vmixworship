//! Processor use, for the status bar (the Mac shows "CPU n%", 100% = one core).
//!
//! On Windows most of the work happens in the WebView2 processes the app starts
//! (drawing, video, the GPU process), so they are counted with the app itself.

use std::sync::Mutex;

use sysinfo::{Pid, ProcessRefreshKind, ProcessesToUpdate, System};
use tauri::State;

pub struct Cpu(Mutex<System>);

impl Cpu {
    pub fn new() -> Self {
        Cpu(Mutex::new(System::new()))
    }
}

/// True when `pid` is `root` or started (directly or not) by it.
fn descends_from(sys: &System, mut pid: Pid, root: Pid) -> bool {
    for _ in 0..8 {
        if pid == root {
            return true;
        }
        match sys.process(pid).and_then(|p| p.parent()) {
            Some(parent) if parent != pid => pid = parent,
            _ => return false,
        }
    }
    false
}

/// The app's processor use since the last call, in percent of one core.
#[tauri::command]
pub fn cpu_usage(cpu: State<Cpu>) -> Result<f32, String> {
    let root = sysinfo::get_current_pid().map_err(|e| e.to_string())?;
    let mut sys = cpu.0.lock().map_err(|e| e.to_string())?;
    sys.refresh_processes_specifics(ProcessesToUpdate::All, true, ProcessRefreshKind::nothing().with_cpu());
    let total = sys
        .processes()
        .iter()
        .filter(|(pid, _)| descends_from(&sys, **pid, root))
        .map(|(_, p)| p.cpu_usage())
        .sum();
    Ok(total)
}

// ---------------------------------------------------------------- fonts

/// The names of every font family on this PC, for slide text.
#[tauri::command(async)]
pub fn font_families() -> Vec<String> {
    let mut db = fontdb::Database::new();
    db.load_system_fonts();
    let mut names: Vec<String> = db
        .faces()
        .filter_map(|f| {
            // The English name where there is one; it works on every PC the slide is shown on.
            let english = f.families.iter().find(|(_, l)| l.primary_language() == "English");
            english.or(f.families.first()).map(|(n, _)| n.clone())
        })
        .filter(|n| !n.is_empty() && !n.starts_with(['.', '@']))
        .collect();
    names.sort_by_key(|n| n.to_lowercase());
    names.dedup();
    names
}

// ---------------------------------------------------------------- new versions

const PROJECT: &str = "https://github.com/Adedejiosvaldo/vmixworship/";

/// What GitHub says the newest release is, as it sends it (updates.js reads it).
#[tauri::command]
pub async fn update_latest() -> Result<serde_json::Value, String> {
    const OFFLINE: &str = "Couldn’t reach GitHub. Check the internet connection.";
    let client = reqwest::Client::builder().timeout(std::time::Duration::from_secs(15)).user_agent("AetherCast").build().map_err(|e| e.to_string())?;
    let answer = client.get("https://api.github.com/repos/Adedejiosvaldo/vmixworship/releases/latest").header("Accept", "application/vnd.github+json").send().await.map_err(|_| OFFLINE)?;
    let odd = "GitHub didn’t answer as expected. Try again later.";
    if !answer.status().is_success() {
        return Err(odd.into());
    }
    answer.json().await.map_err(|_| odd.into())
}

/// Opens a download from this project's own releases in the browser.
#[tauri::command]
pub fn update_open(url: String) -> Result<(), String> {
    if !is_ours(&url) {
        return Err("That isn’t an AetherCast download.".into());
    }
    #[cfg(target_os = "windows")]
    let opener = "explorer";
    #[cfg(target_os = "macos")]
    let opener = "open";
    #[cfg(all(not(target_os = "windows"), not(target_os = "macos")))]
    let opener = "xdg-open";
    std::process::Command::new(opener).arg(url).spawn().map(|_| ()).map_err(|e| e.to_string())
}

fn is_ours(url: &str) -> bool {
    url.starts_with(PROJECT) && !url.contains("..") && url.chars().all(|c| c.is_ascii_alphanumeric() || "/:._-+".contains(c))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_opens_our_downloads() {
        assert!(is_ours("https://github.com/Adedejiosvaldo/vmixworship/releases/download/v1.3.0/AetherCast-Windows.exe"));
        for bad in ["https://github.com/someone/else/a.exe", "https://github.com/Adedejiosvaldo/vmixworship/../../x", "file:///c:/x.exe", "https://github.com/Adedejiosvaldo/vmixworship/a\" & calc"] {
            assert!(!is_ours(bad), "{bad}");
        }
    }

    #[test]
    fn lists_fonts() {
        let fonts = font_families();
        assert!(fonts.iter().any(|f| f == "Arial"), "{} fonts", fonts.len());
        assert!(fonts.windows(2).all(|w| w[0] != w[1]));
    }
}
