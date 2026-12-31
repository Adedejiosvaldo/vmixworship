# AetherCast Studio for Windows

AetherCast for Windows 10 and 11: church presentation and live switcher in one app.
Built with Rust and Tauri 2 on the WebView2 that comes with Windows. About the app
itself: [the main README](../README.md).

## What it does

| Workspace | |
| --- | --- |
| **Switcher** | Preview and Program with tally, CUT, AUTO, T-bar, Mix · Slide · Wipe · Zoom · Stinger, fade to black. Inputs: cameras and capture cards, NDI, screens and windows, web pages, video files (kept between launches), pictures, slides, motion backgrounds, countdown, colour. Each has zoom, position, fill and colour. Overlays: lyrics lower third, name straps, pictures, logo, ticker, QR code, picture-in-picture, live captions. PTZ cameras (VISCA). Mixer with meters, tone (low cut, EQ, compressor, gate), follow video and sound delay. |
| **Presentation** | Service order, song library, online lyrics, song import (OpenLyrics, SongSelect, text, EasyWorship), Planning Center, PDF and PowerPoint decks, two-language lyrics, self-playing announcements, 11 offline Bibles plus ones the church adds, word search, and listening for the verses a preacher mentions or quotes. |
| **Stage** | Current and next slide, clock, sermon timer and messages to the stage. |
| **Settings** | Service Check, audio, video quality up to 4K, NDI, screens, streaming to several places, recording (MP4, HEVC, ProRes), themes, songs and files, remote control, updates. |

Recordings go to `Videos\AetherCast`. Streaming, HEVC, ProRes and stingers use
**FFmpeg**, which the installer includes (`scripts/fetch-ffmpeg.mjs`; GPL v3, as a
separate program). Settings can point at another copy.

Listening runs on the PC with whisper.cpp (`src-tauri/src/listen.rs`). The
installer includes its 60 MB English model (`scripts/fetch-speech.mjs`); a build
without it offers to download it. It needs a processor with
AVX2, which nearly every PC since 2013 has. PowerPoint decks need PowerPoint or LibreOffice.

## Get the installer

Real releases and test versions are on the
[Releases page](https://github.com/Adedejiosvaldo/vmixworship/releases). For any other
branch, run the **Windows app** workflow and look under *Artifacts*. See [docs/RELEASING.md](../docs/RELEASING.md).

## Develop

On Windows, once, in PowerShell:

```powershell
winget install Git.Git
winget install OpenJS.NodeJS.LTS
winget install Rustlang.Rustup
winget install Kitware.CMake
winget install LLVM.LLVM
winget install Microsoft.VisualStudio.2022.BuildTools --override "--passive --wait --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
```

Then, in a new PowerShell window:

```powershell
cd windows
npm.cmd ci
npm.cmd run dev    # the app, reloading as you change src/
npm.cmd test       # JS unit tests
```

The first run downloads FFmpeg and the speech model and compiles everything; later
runs are much quicker. `npm run dev` finds Visual Studio's C++ tools and Clang's headers,
and sets the speech engine's compiler flags. If you run `cargo` or `npm run build` yourself,
use the "x64 Native Tools Command Prompt for VS 2022" and first set `CMAKE_C_FLAGS_RELEASE`
and `CMAKE_CXX_FLAGS_RELEASE` as in `.github/workflows/windows.yml`, `LIBCLANG_PATH` to
LLVM's `bin` folder, and `BINDGEN_EXTRA_CLANG_ARGS` as in `scripts/dev.mjs`.

An installer with everything inside:
`npx.cmd tauri build --config src-tauri/tauri.release.conf.json`

UI-only work without Rust: `npm run preview` serves `src/` at
http://localhost:1420 (sample verses only; streaming disabled).

## Layout

```
windows/
  src/                    the interface: HTML, CSS and ES modules, no bundler
    index.html            control window (output.html: projector, stage.html: stage display)
    js/present.js         service order, songs, Bible, slides (templates.js, watch.js)
    js/switcher.js        inputs, transitions and overlays (gpu.js mixes them)
    js/mixer.js           sound (audio-ui.js: the Audio page, tone.js: EQ and compressor)
    js/outputs.js         recording and streaming
    js/listen.js          Listen for Verses (spoken.js, verse-finder.js)
    js/settings-ui.js     Settings
  src-tauri/src/          the engine, in Rust
    lib.rs                Bible, files, recording, windows
    streams.rs            streaming through FFmpeg
    listen.rs             speech recognition (whisper.cpp)
    ndi.rs, ptz.rs        NDI and camera control
    link.rs               phone remote and linked computers
  scripts/                running from source, downloads, checking an installed copy
  test/                   unit tests
```

The Bible database is shared with the macOS app
(`Sources/AetherCast/Resources/bible.sqlite`) and bundled at build time.

## Keyboard

The list is in Settings › General.
