# AetherCast Studio — Unified macOS Live Production & Church Presentation Suite

> **Now on Windows too:** a lightweight Tauri build lives in [`windows/`](windows/README.md). Landing page (Astro): [`website/`](website/README.md). Design research: [`docs/DESIGN_RESEARCH.md`](docs/DESIGN_RESEARCH.md).

A native macOS application designed from the ground up for Apple Silicon to intertwine **vMix-grade broadcast switching** with **EasyWorship-grade church presentation** into a single, high-performance, unified workflow.

---

## 🌟 The Core Innovation: Intertwined Architecture

In traditional live streaming setups, churches are forced to purchase and operate two separate systems:
1. **EasyWorship / ProPresenter** on one computer (or window) for song lyrics, scriptures, and stage displays.
2. **vMix / OBS / Ecamm Live** on another computer (or window) for video switching, audio mixing, camera feeds, and streaming.

Connecting them requires messy NDI networks, HDMI capture cards, two volunteer operators, and introduces latency and synchronization headaches.

**AetherCast Studio unifies both into a single GPU compositor:**
- Worship songs and scriptures are **first-class zero-latency GPU texture inputs and overlay layers** inside the video switcher.
- When an operator selects a lyric or scripture slide:
  - It instantly projects full-screen to the **Front of House (FOH) Sanctuary Projector** (`Display 1`).
  - It simultaneously generates an automated, transparent, broadcast-grade **Lower-Third Overlay** on **DSK 1** over the live camera feed on the live stream.
  - It renders the current slide, next slide preview, clock, countdown timer, and nursery alerts to the **Stage Display (Foldback Confidence Monitor)** (`Display 2`).
- A single volunteer or tech director can run the entire Sunday service seamlessly from one unified desk.

---

## 🚀 Extreme Optimization: Why Swift 6 + Metal on Apple Silicon Outperforms Legacy Switchers

1. **True Zero-Copy Unified Memory Architecture (UMA)**:
   - In legacy PC switchers (vMix / OBS on Windows), frames from capture cards must be copied across PCIe buses into GPU VRAM, composited, and copied back across PCIe to system RAM for the encoder. Multiple 4K feeds bottleneck the bus and add 1–3 frames of latency.
   - On Apple Silicon (M1/M2/M3/M4), CPU, GPU, and Media Engines share a single unified physical memory pool with up to 800 GB/s bandwidth. Capture buffers (`CVPixelBuffer` backed by `IOSurface`) are directly mapped to Metal textures using `CVMetalTextureCacheCreateTextureFromImage`. **Zero memory copies. Zero PCIe transfer. Zero latency.**

2. **Dedicated Hardware Media Engines (VideoToolbox)**:
   - Composited frames in unified memory feed directly into Apple Silicon hardware video encoders (`VTCompressionSession`).
   - The live stream and local master recording run at **~0% CPU usage and 0% GPU 3D core load**, leaving 100% of the GPU free for 60fps/120fps transitions and animations.

3. **Swift 6 Strict Concurrency & Actor Isolation**:
   - Modern Swift 6 compile-time data race safety prevents deadlocks, lock contention, and thread stalls that plague complex C++ broadcast apps.
   - High-frequency video and audio frame passing runs via lock-free atomic circular ring buffers.

4. **Mach Real-Time Audio Priority Scheduling (`THREAD_TIME_CONSTRAINT_POLICY`)**:
   - CoreAudio DSP runs on macOS kernel real-time priority threads with deadline scheduling, guaranteeing microsecond jitter and zero audio pops or desync.

5. **Metal Glyph Atlas for Instant Typography**:
   - Slide text glyphs are uploaded once into a GPU texture atlas. Complex scripture passages and long hymns transition at native ProMotion (120Hz) refresh rates without re-rasterizing text on the CPU.

---

## 🎛 Feature Breakdown

### 1. vMix Live Broadcast Production Engine
- **Dual-Bus Preview / Program Monitors**:
  - Live Preview monitor (Green Standby Tally).
  - Live Program monitor (Red On-Air Tally) with real-time multi-layer compositing.
- **Broadcast Transitions**:
  - Instant **CUT**.
  - **AUTO** Transition with configurable duration (250ms, 500ms, 750ms, 1000ms).
  - Transition modes: **Fade (Cross-Dissolve)**, **Wipe Left**, **Wipe Right**, **Slide**, **Zoom**, and **Stinger**.
  - Interactive **T-Bar Fader** with manual position drag and auto-take on completion.
  - **FTB (Fade to Black)** panic button.
- **8-Channel Input Matrix**:
  - Camera 1 (Pulpit - Main Cam) & Camera 2 (Worship Band - Wide Cam).
  - ScreenCaptureKit Screen / Window sharing (PowerPoint / Keynote / Browser).
  - EasyWorship Live Slide Texture.
  - Celestial Nebula & Deep Ocean ambient worship motion background generators.
  - Dynamic Service Countdown loop.
  - SMPTE Broadcast Color Bars & Test Pattern.
- **4-Channel Downstream Keyers (DSK 1 - 4)**:
  - **DSK 1**: Automated Song Lyric & Scripture Lower-Third.
  - **DSK 2**: Picture-in-Picture (PiP) for Sign Language / ASL or secondary camera.
  - **DSK 3**: Top News / Welcome Ticker.
  - **DSK 4**: Church Logo Bug / Watermark.
  - **CLEAR ALL DSK**: One-click panic clear.
- **Multi-Track Audio Mixer**:
  - High-precision animated stereo LED VU meters (-60 dB to +6 dB with peak hold & clip detection).
  - Volume faders, pan sliders, 3-Band Parametric EQ (Low, Mid, High).
  - **Mute**, **Solo**, and **Audio Follow Video (AFV)** toggles.
  - Master Limiter with active engagement indicator.

### 2. EasyWorship Church Presentation Engine
- **Order of Service (Schedule Builder)**:
  - Drag-and-drop playlist items: Songs, Scripture readings, Countdowns, Announcements, Sermon slides, and Switcher cues.
  - Instant slide deck previews (Verse 1, Verse 2, Chorus, Bridge, Tag).
  - Next / Previous slide buttons (and arrow key shortcuts).
- **Bible & Scripture Engine**:
  - Embedded translations: **King James Version (KJV)**, **American Standard Version (ASV)**, and **World English Bible (WEB)**.
  - **Natural Language Parser**: Type `"John 3:16"`, `"Rom 8:28-31"`, `"Psalm 23"`, `"Prov 3:5-6"` to instantly look up verses.
  - Quick-pick chips for instant 1-click popular church passages.
  - One-click **GO LIVE** to stream lower-third and FOH projector.
- **Worship Song Database**:
  - Pre-loaded with public-domain hymns: *Amazing Grace*, *It Is Well with My Soul*, *Holy, Holy, Holy*, *Come, Thou Fount of Every Blessing*, *Be Thou My Vision*.
  - Full-text search by title, author, or lyrics snippet.
  - Key, BPM, and CCLI license metadata tracking.
- **Display & Projection Controls**:
  - **Projection Mode**: Toggle between *Both (FOH + Stream)*, *FOH Only*, or *Stream Only*.
  - **CLEAR TEXT**: Drops the text instantly while keeping background motion video running.
  - **BLACKOUT**: Complete blackout of sanctuary projector.
- **Stage Display / Foldback (Confidence Monitor)**:
  - Huge high-contrast Current Slide typography.
  - Next Slide preview (helps vocalists and pastors prepare for the next stanza).
  - Real-time digital service clock.
  - Big countdown timer with overtime alerts.
  - **Stage Alert Announcer**: Dispatch urgent nursery alerts (e.g. *"Baby #104 needed in nursery"*) or pastor timing notes directly to the stage screen.

### 3. Broadcast, Recording & Multi-Window Center
- **VideoToolbox Hardware Encoder**:
  - Configurable 1080p, 720p, or 4K Ultra HD.
  - 60 FPS / 30 FPS / 59.94 NTSC.
  - Hardware H.264, Hardware HEVC (H.265), or ProRes 422.
  - Variable bitrate from 2,000 to 15,000 kbps.
- **Multi-Destination Streaming**:
  - YouTube Live, Facebook Live, Twitch, Custom RTMP/RTMPS, or SRT.
  - Live telemetry: stream uptime, active bitrate, dropped frame counter.
- **Master Disk Recording**:
  - Hardware-encoded local master recording (MP4 / MOV / ProRes).
- **Multi-Window Support**:
  - **FOH Projector Display**: Borderless full-screen output for sanctuary screens.
  - **Stage Display**: Dedicated confidence monitor window for singers and speakers.
  - **Broadcast Multiviewer**: 9-screen broadcast monitoring matrix with live tally borders.

---

---

## 📦 Releases (macOS + Windows)

Push a version tag and GitHub Actions builds both apps and publishes a release:

```bash
git tag v1.2.0
git push origin v1.2.0
```

The **Release** workflow (`.github/workflows/release.yml`) then:
1. Builds and tests the macOS app on Apple silicon → `AetherCast-Studio-1.2.0-macOS-AppleSilicon.dmg`
2. Builds and tests the Windows app → `…-Windows-x64-setup.exe` and `…-Windows-x64.msi`
3. Publishes a GitHub Release with both, SHA-256 checksums and generated release notes.

You can also run it from **Actions → Release → Run workflow** with a version number (creates a draft release by default). Tags with a suffix such as `v1.2.0-beta.1` become pre-releases.

**Optional Mac signing.** Add these repository secrets to have the Mac build signed with your Developer ID and notarized, so it opens with a normal double-click: `MACOS_CERT_P12` (base64 of a *Developer ID Application* .p12), `MACOS_CERT_PASSWORD`, `APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_APP_PASSWORD` (an app-specific password). Without them the build is ad-hoc signed and users right-click → **Open** the first time.

Every push also runs build checks: **macOS app**, **Windows app** and **Website**.

---

## ⌨️ Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| **Spacebar** | CUT (Instant transition between Preview and Program) |
| **Cmd + F** | AUTO (Fade transition with configured duration) |
| **Right Arrow** | Next Presentation Slide |
| **Left Arrow** | Previous Presentation Slide |
| **Cmd + C** | Toggle Clear Text (Presentation) |
| **Cmd + K** | Toggle Blackout (Presentation) |
| **Cmd + Shift + B** | Toggle Fade to Black (FTB) |
| **Escape** | Clear All DSK Overlays (Panic Button) |
| **Cmd + Shift + S** | Start / Stop Live Streaming |
| **Cmd + Shift + R** | Start / Stop Master Recording |

---

## 🛠 Building & Running

### Prerequisites
- macOS 14.0 (Sonoma) or macOS 15.0+ (Sequoia)
- Apple Silicon Mac (M1, M2, M3, M4 or Pro/Max/Ultra)
- Xcode 15+ / 16+ or Xcode Command Line Tools (`xcode-select --install`)

### One-Click Build & Launch
Run the automated packaging script:
```bash
./build_app.sh
open AetherCast.app
```

### Running from Terminal
```bash
swift run AetherCast
```

### Running Unit Tests
```bash
swift test
```
All unit tests verify Scripture parsing, Fusion Engine state updates, Switcher bus cuts, and Audio Follow Video muting.

## Licence

AetherCast is open source under the [MIT licence](LICENSE). The bundled songs are
public-domain hymns and the bundled Bibles are public-domain translations.
NDI® is a registered trademark of Vizrt NDI AB; AetherCast uses NDI's own runtime
when you install it and doesn't include any of it.
