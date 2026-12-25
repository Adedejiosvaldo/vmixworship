//! File dialogs, reading/writing user files (service files, decks, the shared
//! library) and the media store that holds imported slide images.

use std::{fs, path::PathBuf, time::UNIX_EPOCH};

use serde::Deserialize;
use tauri::{
    ipc::{InvokeBody, Request, Response},
    AppHandle, Manager,
};
use tauri_plugin_dialog::DialogExt;

#[derive(Deserialize)]
pub struct Filter {
    name: String,
    extensions: Vec<String>,
}

fn with_filters<R: tauri::Runtime>(
    mut d: tauri_plugin_dialog::FileDialogBuilder<R>,
    filters: &[Filter],
) -> tauri_plugin_dialog::FileDialogBuilder<R> {
    for f in filters {
        let exts: Vec<&str> = f.extensions.iter().map(String::as_str).collect();
        d = d.add_filter(&f.name, &exts);
    }
    d
}

fn path_string(p: Option<tauri_plugin_dialog::FilePath>) -> Option<String> {
    p.and_then(|p| p.into_path().ok()).map(|p| p.to_string_lossy().into_owned())
}

/// Starts the dialog in `directory` (created if needed), e.g. the shared library's Services folder.
fn in_directory<R: tauri::Runtime>(
    d: tauri_plugin_dialog::FileDialogBuilder<R>,
    directory: Option<String>,
) -> tauri_plugin_dialog::FileDialogBuilder<R> {
    match directory.filter(|d| !d.is_empty()) {
        Some(dir) => {
            let _ = fs::create_dir_all(&dir);
            d.set_directory(dir)
        }
        None => d,
    }
}

#[tauri::command]
pub async fn pick_open(app: AppHandle, title: Option<String>, filters: Vec<Filter>, directory: Option<String>) -> Option<String> {
    let mut d = in_directory(with_filters(app.dialog().file(), &filters), directory);
    if let Some(t) = title {
        d = d.set_title(t);
    }
    path_string(d.blocking_pick_file())
}

/// Like `pick_open`, for several files.
#[tauri::command]
pub async fn pick_files(app: AppHandle, title: Option<String>, filters: Vec<Filter>, directory: Option<String>) -> Vec<String> {
    let mut d = in_directory(with_filters(app.dialog().file(), &filters), directory);
    if let Some(t) = title {
        d = d.set_title(t);
    }
    d.blocking_pick_files().unwrap_or_default().into_iter().filter_map(|p| path_string(Some(p))).collect()
}

#[tauri::command]
pub async fn pick_save(
    app: AppHandle,
    title: Option<String>,
    file_name: String,
    filters: Vec<Filter>,
    directory: Option<String>,
) -> Option<String> {
    let mut d = in_directory(with_filters(app.dialog().file(), &filters), directory).set_file_name(file_name);
    if let Some(t) = title {
        d = d.set_title(t);
    }
    path_string(d.blocking_save_file())
}

#[tauri::command]
pub async fn pick_folder(app: AppHandle, title: Option<String>) -> Option<String> {
    let mut d = app.dialog().file();
    if let Some(t) = title {
        d = d.set_title(t);
    }
    path_string(d.blocking_pick_folder())
}

#[tauri::command]
pub async fn file_read_text(path: String) -> Result<String, String> {
    fs::read_to_string(&path).map_err(|e| format!("Couldn't read {path}: {e}"))
}

#[tauri::command]
pub async fn file_write_text(path: String, text: String) -> Result<(), String> {
    let path = PathBuf::from(path);
    if let Some(dir) = path.parent() {
        fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    }
    // Write next to the target, then rename, so a synced folder never sees half a file.
    let tmp = path.with_extension("tmp-aethercast");
    fs::write(&tmp, text).map_err(|e| e.to_string())?;
    fs::rename(&tmp, &path).map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn file_read_bytes(path: String) -> Result<Response, String> {
    fs::read(&path).map(Response::new).map_err(|e| format!("Couldn't read {path}: {e}"))
}

/// Modification time in milliseconds, or None if the file doesn't exist.
#[tauri::command]
pub async fn file_mtime(path: String) -> Option<u64> {
    let modified = fs::metadata(path).ok()?.modified().ok()?;
    Some(modified.duration_since(UNIX_EPOCH).ok()?.as_millis() as u64)
}

// ---------------------------------------------------------------- media store

/// Media names look like "deck-<id>/001.jpg": letters, digits, - _ . and one level of folders.
fn media_path(app: &AppHandle, name: &str) -> Result<PathBuf, String> {
    let ok = !name.is_empty()
        && !name.contains("..")
        && !name.starts_with('/')
        && name.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.' | '/'));
    if !ok {
        return Err("invalid media name".into());
    }
    let dir = app.path().app_data_dir().map_err(|e| e.to_string())?.join("media");
    Ok(dir.join(name))
}

#[tauri::command]
pub async fn media_save(app: AppHandle, request: Request<'_>) -> Result<(), String> {
    let name = request
        .headers()
        .get("x-name")
        .and_then(|v| v.to_str().ok())
        .ok_or("missing media name")?
        .to_string();
    let InvokeBody::Raw(bytes) = request.body() else {
        return Err("expected raw bytes".into());
    };
    let path = media_path(&app, &name)?;
    if let Some(dir) = path.parent() {
        fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    }
    fs::write(path, bytes).map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn media_load(app: AppHandle, name: String) -> Result<Response, String> {
    let path = media_path(&app, &name)?;
    fs::read(path).map(Response::new).map_err(|_| format!("Missing slide image {name}"))
}

/// Copies a file the operator chose (a video) into the media store, without
/// passing its bytes through the page.
#[tauri::command]
pub async fn media_import(app: AppHandle, path: String, name: String) -> Result<(), String> {
    let dest = media_path(&app, &name)?;
    if let Some(dir) = dest.parent() {
        fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    }
    fs::copy(&path, &dest).map(|_| ()).map_err(|e| format!("Couldn't copy {path}: {e}"))
}

/// Where a stored media file is on disk, for the asset protocol (videos stream from it).
#[tauri::command]
pub fn media_file(app: AppHandle, name: String) -> Result<String, String> {
    let path = media_path(&app, &name)?;
    if !path.exists() {
        return Err(format!("Missing media {name}"));
    }
    Ok(path.to_string_lossy().into_owned())
}
