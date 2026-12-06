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
