# AetherCast Studio for Windows

A lightweight Windows version of AetherCast: live switcher + church
presentation in one app. Built with **Tauri 2** (Rust) on the Edge WebView2
that ships with Windows 10/11 — no bundled browser, ~5 MB executable.

## What it does

| Workspace | |
| --- | --- |
| **Live** | Preview / Program monitors with tally, CUT, AUTO, T-bar, Fade · Dip · Wipe · Slide · Zoom, Fade-to-black. Inputs: cameras & capture cards, screen/window share, video files (with audio), images, full-screen slides, motion backgrounds, countdown, colour bars, solid colour. Overlays: lyrics lower third (follows the live slide), logo bug, ticker, QR code, picture-in-picture. Network PTZ cameras move from Input Settings (VISCA). Audio mixer with meters, mute, audio-follow-video and headphone monitor. |
| **Present** | Service order, song library (paste lyrics; blank lines = slides), Bible lookup in 11 offline translations, plus ones the church adds (Zefania, OSIS or API.Bible) (`jn 3:16`, `1 cor 13 4-7`, or words to search), slide grid, clear text, black, background and text style, projector and stage window placement. |
| **Stage** | Confidence monitor with current/next slide, clock, sermon timer (amber in the last minute, red when over) and messages to the stage. |
| **Settings** | Stream platform/server/key/bitrate, ffmpeg location, resolution and frame rate, lines per lyric slide, shortcut list. |

Recording writes MP4 (or WebM on older WebView2) to `Videos\AetherCast`.
Streaming pipes the program feed through **ffmpeg** to YouTube, Facebook,
Twitch or any RTMP/RTMPS/SRT server. Install ffmpeg once with
`winget install ffmpeg`, or point Settings at an `ffmpeg.exe`.

## Get the installer

Push a tag like `v1.2.0` and the **Release** workflow publishes the Windows
`.exe` (per-user, no admin) and `.msi` next to the Mac `.dmg` on a GitHub
Release. Every push that touches `windows/` also runs the **Windows app**
workflow, whose run page has the installer under *Artifacts*.

## Develop

Requirements: Node 20+, Rust (stable), and on Windows the
[Tauri prerequisites](https://tauri.app/start/prerequisites/) (MSVC build tools; WebView2 is already installed on Windows 10/11).

```bash
cd windows
npm install
npm run dev        # run the app with live reload of src/
npm test           # JS unit tests (scripture parser, songs, stream URLs)
cd src-tauri && cargo test   # Rust tests against the real Bible database
npm run build      # installer in src-tauri/target/release/bundle/
```

UI-only work without Rust: `npm run preview` serves `src/` at
http://localhost:1420 (sample verses only; streaming disabled).

## Layout

```
windows/
  src/                 front end (plain HTML/CSS/ES modules, no bundler)
    index.html         control window
    output.html        projector window
    stage.html         stage display window
    js/switcher.js     inputs, transitions, overlays (Canvas 2D)
    js/mixer.js        Web Audio mixer
    js/outputs.js      recording / streaming (MediaRecorder → Rust)
    js/present.js      service order, songs, Bible, slides
    js/render.js       shared slide / background / lower-third drawing
  src-tauri/src/lib.rs Bible DB, file storage, recording, ffmpeg, output windows
```

The Bible database is shared with the macOS app
(`Sources/AetherCast/Resources/bible.sqlite`) and bundled at build time.

## Keyboard

Space cut (next slide in Present) · Enter auto · 1–9 preview · Ctrl+1–9 cut ·
→/PgDn next slide · ←/PgUp previous · C clear text · B black · F9 fade to black ·
Esc clear overlays · Shift+1–4 toggle overlay · Ctrl+R record ·
Ctrl+Shift+S stream · Alt+1–4 workspaces.
