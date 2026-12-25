//! PowerPoint files as PDFs, which the page can draw (deck-import.js). Uses PowerPoint
//! or LibreOffice, whichever this PC has. The Mac's SlideImporter does the same with
//! Keynote or PowerPoint.

use std::{
    path::{Path, PathBuf},
    process::{Command, Stdio},
    time::{Duration, Instant},
};

const NEEDS: &str = "Opening PowerPoint files needs PowerPoint or LibreOffice on this PC. Or save the deck as a PDF and choose that.";

fn run(cmd: &mut Command, limit: Duration) -> bool {
    let Ok(mut child) = crate::hidden(cmd).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn() else { return false };
    let until = Instant::now() + limit;
    loop {
        match child.try_wait() {
            Ok(Some(status)) => return status.success(),
            Ok(None) if Instant::now() < until => std::thread::sleep(Duration::from_millis(100)),
            _ => {
                let _ = child.kill();
                let _ = child.wait();
                return false;
            }
        }
    }
}

/// PowerPoint, driven the way its own macros are. The paths go in as environment
/// variables, so nothing in a file's name can be read as a command.
#[cfg(windows)]
fn with_powerpoint(from: &Path, to: &Path) -> bool {
    const SCRIPT: &str = "$ErrorActionPreference = 'Stop'; \
        $app = New-Object -ComObject PowerPoint.Application; \
        $deck = $app.Presentations.Open($env:AETHERCAST_IN, -1, 0, 0); \
        try { $deck.SaveAs($env:AETHERCAST_OUT, 32) } finally { $deck.Close(); if ($app.Presentations.Count -eq 0) { $app.Quit() } }";
    run(
        Command::new("powershell")
            .args(["-NoProfile", "-NonInteractive", "-Command", SCRIPT])
            .env("AETHERCAST_IN", from)
            .env("AETHERCAST_OUT", to),
        Duration::from_secs(120),
    ) && to.exists()
}

#[cfg(not(windows))]
fn with_powerpoint(_: &Path, _: &Path) -> bool {
    false
}

fn libreoffice() -> PathBuf {
    let installed = ["ProgramFiles", "ProgramFiles(x86)"]
        .iter()
        .filter_map(std::env::var_os)
        .map(|p| PathBuf::from(p).join("LibreOffice/program/soffice.exe"));
    installed
        .chain([PathBuf::from("/Applications/LibreOffice.app/Contents/MacOS/soffice")])
        .find(|p| p.exists())
        .unwrap_or_else(|| "soffice".into())
}

/// Returns a PDF: the file itself, or one made from it in the temporary folder.
#[tauri::command(async)]
pub fn deck_pdf(path: PathBuf) -> Result<PathBuf, String> {
    let ext = path.extension().unwrap_or_default().to_string_lossy().to_lowercase();
    match ext.as_str() {
        "pdf" => return Ok(path),
        "key" => return Err("Keynote decks need a Mac. In Keynote choose File › Export To › PDF, then import the PDF here.".into()),
        "ppt" | "pptx" | "pps" | "ppsx" => {}
        _ => return Err("Choose a PDF or PowerPoint file.".into()),
    }
    let dir = std::env::temp_dir().join(format!("aethercast-deck-{}", std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap_or_default().as_millis()));
    std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let out = dir.join(path.file_stem().unwrap_or_default()).with_extension("pdf");
    if with_powerpoint(&path, &out) {
        return Ok(out);
    }
    run(Command::new(libreoffice()).args(["--headless", "--convert-to", "pdf", "--outdir"]).arg(&dir).arg(&path), Duration::from_secs(120));
    if out.exists() {
        Ok(out)
    } else {
        let _ = std::fs::remove_dir_all(dir);
        Err(NEEDS.into())
    }
}

/// Deletes a PDF that `deck_pdf` made.
#[tauri::command(async)]
pub fn deck_done(path: PathBuf) {
    if let Some(dir) = path.parent().filter(|d| d.starts_with(std::env::temp_dir()) && d.file_name().is_some_and(|n| n.to_string_lossy().starts_with("aethercast-deck-"))) {
        let _ = std::fs::remove_dir_all(dir);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn says_what_to_do_instead() {
        assert_eq!(deck_pdf("/x/a.PDF".into()).unwrap(), PathBuf::from("/x/a.PDF"));
        assert!(deck_pdf("/x/a.key".into()).unwrap_err().contains("Export To"));
        assert!(deck_pdf("/x/a.docx".into()).unwrap_err().contains("PowerPoint"));
        // Never deletes anything but its own folder.
        let d = std::env::temp_dir().join(format!("keep-{}", std::process::id()));
        std::fs::create_dir_all(&d).unwrap();
        deck_done(d.join("a.pdf"));
        assert!(d.exists());
        std::fs::remove_dir_all(d).unwrap();
    }
}
