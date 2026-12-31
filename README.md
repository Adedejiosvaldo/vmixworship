# AetherCast Studio

**Lyrics, scripture, cameras and your livestream, run by one person from one app.**
For Mac and Windows. Free and open source.

[Download](https://github.com/Adedejiosvaldo/vmixworship/releases/latest) · [Website](https://website-eight-alpha-52.vercel.app) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md)

![The Presentation page: order of service, Bible, what's on the projector and what's next](website/src/assets/app-presentation.jpg)

Many churches run one program for slides and another for cameras and streaming, often
on two computers with two people. AetherCast does both. Choose a verse and it can be full
screen on the projector, a lower third on the stream, and large text on the stage
display.

## What it does

**Presentation**
- Order of service with songs, scripture, slides, countdowns and announcements
- 11 Bible translations that work offline, with word search. Add your own from a file or API.Bible
- Song library with two-language lyrics and CCLI reporting
- Imports from EasyWorship, SongSelect, OpenLyrics, Planning Center, PDF and PowerPoint
- Eight built-in slide themes, each with its own artwork, and 15 slide templates (Windows; Mac next)

**Listen for Verses**
- Hears the verse the preacher names and gets it ready
- You decide how far it goes: **Suggest** lists it, **Preview** cues it, **Live** puts it on screen
- Live captions for the stream
- Runs on your computer. Audio isn't sent anywhere

![Listen for Verses: John 3:16 was heard and is ready in Preview](docs/images/listening.jpg)

**Switcher**
- Preview and Program, with cut, mix, slide, wipe, zoom and stinger transitions
- Cameras, capture cards, NDI®, screens, windows, web pages, videos and pictures
- Lower thirds, name straps, logo, ticker, QR codes and picture-in-picture
- Audio mixer with EQ, compressor, noise gate and delay
- PTZ camera control (VISCA)

![The Switcher: Preview, Program, inputs and audio](website/src/assets/app-switcher.jpg)

**Outputs**
- Projector and stage display on their own screens
- A live stream or web page full screen on the projector (Windows; Mac next)
- Streams to several places at once: YouTube, Facebook, Twitch, or any RTMP or SRT server. Reconnects if one drops
- Records while you stream, in H.264, HEVC or ProRes
- Sends Program over NDI

**Control**
- Phone remote, [Bitfocus Companion and Stream Deck](integrations/companion-module-aethercast/)
- A second computer can follow the first
- Songs sync between Mac and Windows through a shared folder

## Install

| | Needs | Download |
| --- | --- | --- |
| **Mac** | macOS 14 or later, Apple silicon | [AetherCast-Mac.dmg](https://github.com/Adedejiosvaldo/vmixworship/releases/latest/download/AetherCast-Mac.dmg) |
| **Windows** | Windows 10 or 11, 64-bit | [AetherCast-Windows.exe](https://github.com/Adedejiosvaldo/vmixworship/releases/latest/download/AetherCast-Windows.exe) |

The installers aren't signed yet, so your computer asks the first time:

- **Mac:** open System Settings → Privacy & Security and choose **Open Anyway**.
- **Windows:** choose **More info**, then **Run anyway**.

NDI needs NDI's own free runtime. PowerPoint files need PowerPoint, or LibreOffice on
Windows. Some features here arrive in 1.3.0, which is being tested now: see the
[changelog](CHANGELOG.md).

## Keyboard shortcuts

| Mac | Windows | |
| --- | --- | --- |
| Space | Space | Cut Preview to Program |
| 1 – 9 | 1 – 9 | Input to Preview |
| Return | Enter | Go live with the cued slide |
| ← → | ← → | Previous or next slide |
| Esc | Esc | Clear overlays |
| ⇧⌘C | Ctrl+Shift+C | Hide slide text |
| ⇧⌘L | Ctrl+Shift+L | Start or stop streaming |
| ⇧⌘R | Ctrl+Shift+R | Start or stop recording |

The full list is in Settings → General.

## Build it

**Mac:** Xcode with Swift 6.3 or later.

```bash
swift test
./build_app.sh && open AetherCast.app
```

**Windows:** see [windows/README.md](windows/README.md) for the one-time setup.

```powershell
cd windows
npm.cmd ci
npm.cmd run dev
```

| Folder | |
| --- | --- |
| `Sources/`, `Tests/` | The Mac app: Swift, SwiftUI, Core Image and VideoToolbox |
| `windows/` | The Windows app: Rust and Tauri 2 |
| `website/` | The website: Astro |
| `integrations/` | The Bitfocus Companion module |
| `docs/` | [Releasing](docs/RELEASING.md), [file formats](docs/FORMAT.md), [remote control protocol](docs/AETHERLINK.md), [plan](docs/IMPLEMENTATION_PLAN.md) |

## Licence

[MIT](LICENSE). The bundled songs and Bibles are in the public domain or free to share.
The Windows installer from 1.3.0 includes FFmpeg, a separate program under the GPL v3;
its notices are installed with it. NDI® is a registered trademark of Vizrt NDI AB, and
none of NDI's software is included.

Your church still needs its own licences, such as CCLI, to show and stream songs.
