# AetherCast: notes for whoever works on it next

Two apps that should feel like one: **Mac** (`Sources/`, SwiftUI) and **Windows** (`windows/`, Tauri: Rust and plain JavaScript). `website/` is the landing page. Read `PRODUCT.md` first; it holds the rules (matte, no gloss or glow, every number real, one volunteer runs it alone).

**Keep this file current.** When you add something to one app, add it to the table below in the same commit. When the other app catches up, change its cell.

## Rules both apps follow

- Same layout, names, order and keys. Colours and button style may suit each system.
- Red = really going out. Amber = needs attention or covers the slides. The Switcher's green = Preview. On Presentation, Preview is plain, not green.
- The pictures are the loud thing. Controls stay quiet. Bold is for headings, the main action and what is live.
- One button style and one page frame everywhere. On Windows both live in `app.css` under "one kind of button" and "one frame for every page"; change them there, not per page.
- Files are shared: change `docs/FORMAT.md` and both apps together.
- Cloud of Worship is AGPL. Take ideas from it, never code, templates or artwork.
- No copyrighted lyrics or Bible translations.

## On Windows, for the Mac to catch up

| What | Windows | Mac | Where to look (Windows) |
| --- | --- | --- | --- |
| Enter previews, Enter again goes live (Bible box and lists) | Yes | To do | `src/js/present.js`: `entered`, `refReady` |
| "Blackout" everywhere, not "Slides Black" | Yes | To do: `BusPanel.swift` | `src/js/switcher-ui.js` |
| Logo and Hide Text beside Blackout on the Presentation bar | Yes | To do | `src/js/present.js` |
| Amber "Projector off" that opens the projector; "Selected" instead of "Live" while it is off | Yes | To do | `projectorState`, `slideIsOut` in `present.js` |
| Audio page (Ctrl+5): big faders, dB, peak hold, balance, listen to one channel, headphones output | Yes | To do. `AudioMixerPanel.swift` is the small one | `src/js/audio-ui.js`, `mixer.js`, `fader.js` |
| Live stream or web page full screen on the projector, over the slides | Yes | To do. As an input it works: `WebPageSource.swift` | `src/js/watch.js`, `src-tauri/src/web-page.js`, `web_screen` in `clips.rs` |
| Slide templates, and "Template Look" in the slide editor | Yes | To do | `src/js/templates.js` |
| Big First Line (`style.lead`): first line large, the rest small | Yes | To do. Templates need it | `drawSlideText` in `src/js/render.js` |
| Small slide pictures in the order of service | Yes | To do | `itemPicture` in `present.js` |

### How the live stream works

The page keeps its own window. Putting it on the projector moves that window there and makes it full screen, so the room gets the full picture and sound. **The last thing sent to the projector wins:** a new slide, the logo or Blackout takes the stream off. While one is showing, heard verses don't go live and announcements don't move on by themselves.

Keys: Ctrl+Shift+P on or off, Ctrl+Shift+Space pause, Esc when it covers the only screen.

The page can't call AetherCast. It asks to come off by going to `https://aethercast.invalid/off`, which is never loaded.

## On the Mac, for Windows to catch up

| What | Mac | Windows | Where to look (Mac) |
| --- | --- | --- | --- |
| A live stream joins the Switcher by itself: one hidden page, no window to pick | Yes | To do: it asks for the window | `WebPageSource.swift` |
| The tile says when a page needs an answer, or YouTube is showing an ad, with "Open Page" | Yes | To do | `LostSource` in `InputMatrixView.swift` |
| A lost camera keeps its last picture on Program | Yes | To do: Program shows "Signal lost" | `LiveSourceHub.swift` |
| A web page's sound in the stream and recording | To do: plays from the Mac only | Yes, when Windows shares it | |

## Stream quality (both apps)

Once a second each app compares what was made with what was really sent, and lowers or raises the bitrate. The rules are written twice, in `StreamQuality.swift` and `quality.rs`, and **both must pass `Support/stream-quality-cases.json`**: change all three together.

- Mac: each destination has its own encoder, changed while it runs.
- Windows: one encoder for all, so the slowest destination decides. ffmpeg can't change bitrate while running, so a second recording and encoder start, and take over at their first picture (`Hub` in `streams.rs`, `nextRecording` in `outputs.js`).
- Real tests over a slow link need `AETHERCAST_FFMPEG=/path/to/ffmpeg`, on either app. Without it they are skipped. `Support/slow_link.py` makes any local connection slow.

## Sound Room (agreed plan, not started)

Separate engines for each app, with one written sound spec and the same test recordings. For the stream and recording only; the sound desk runs the room. Order: several devices at once with a strip per channel, limiter, loudness and unplug recovery (and the Mac's fader moved after the compressor and gate, as on Windows); then the full page; then Sound Check, Auto Level, Auto Mix and music dipping; then noise removal, reverb, groups and a recording per microphone.

## Not shared between the apps yet

`.aetherservice` files don't carry an item's background, font or `lead`, so a template opens on the other app as plain slides. Adding this means changing `docs/FORMAT.md`, `interchange.js` and the Mac's reader together.

## Still to test on real equipment (Windows)

A second screen or projector, microphones and headphones on the Audio page, YouTube and Facebook streams (including automatic quality on slow internet), cameras, NDI, and a full-length service.

## Working on it

- **Windows:** `cd windows`, `npm install`, `npm run dev`. Tests: `npm test`. Setup for a new PC is in `windows/README.md`. Plain `npm run dev` uses the same data as the installed app; add `-- --config <file>` with another `identifier` to keep test data apart.
- **Mac:** `swift test`, `./build_app.sh`. It can't be built on Windows; pushing runs the macOS workflow.
- **Branches:** `dev` runs the tests (an installer: Actions → Run workflow), `staging` publishes test versions, `main` publishes the real one once approved (`docs/RELEASING.md`). `VERSION` holds the coming version.
- Drawing on Windows happens on one thread. Anything heavy must be split up, or the live picture stutters.
