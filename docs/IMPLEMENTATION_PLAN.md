# Sunday-ready: implementation plan

Branch: `feature/sunday-ready`, from `main` at `c51f522` (v1.2.0). Mac app first;
Windows follows where noted. Each phase lands as its own commits, with tests, and
the full suite must pass before the next phase starts.

Rules that apply to every phase:

- Nothing reaches the projector or stream without the operator choosing it.
  Suggestions go to Preview.
- Every number shown is real. No invented readouts.
- Anything running on air asks before stopping, and recovers by itself when it can.
- Settings that need an account or key (Planning Center, online Bibles, update
  signing) work without one and say plainly what is missing.

## Phase 1: Reliability

| Item | What changes | Tests |
| --- | --- | --- |
| Stream reconnects by itself | A dropped connection retries with growing waits (2, 4, 8, 15, then every 30 seconds) until it works or the operator stops it. The top bar shows Reconnecting and the count. Recording carries on throughout. | Fake connection that drops and fails: retries, waits, gives up only on Stop, and never starts twice. |
| Several destinations | YouTube and Facebook (or any RTMP/RTMPS/SRT server) at once. Each has its own state; one failing doesn't stop the others. Old single-destination settings move over. | Settings migration; one destination failing while another stays live. |
| SRT on Mac | `srt://` addresses use HaishinKit's SRT support. | Address parsing picks the right transport. |
| Phone remote security | Pairing gives each phone its own long random token; the PIN is only used to pair, with a lockout after repeated wrong PINs. Browsers on other sites can't call it. | Wrong PIN lockout, token check, cross-site request refused. |
| Known bugs | Song lower third shows all lines; Page Up/Down move slides; the stage window shows only the stage picture; remove the unused file with the invented GPU figure. | One test per bug. |

## Phase 2: Scripture you hear

| Item | What changes | Tests |
| --- | --- | --- |
| Verse finder | Listens to a chosen microphone on the Mac itself (Apple's on-device speech recognition; nothing is sent anywhere). Spoken references such as "John chapter three verse sixteen", "First Corinthians thirteen four to seven" or "turn with me to Romans eight" appear as a suggestion. One click cues it in Preview. Never goes live by itself. | A parser test suite of spoken forms, numbers as words, ranges, false alarms ("in the first place"). |
| Quoted verses | When the speaker quotes a verse without the reference, the finder matches the words against the open translation and suggests it, with a confidence threshold. | Quotes with small differences still match; ordinary speech doesn't. |
| Live captions | The same speech, as a lower-third caption on the stream only, switched on and off from the Switcher. | Caption text is trimmed to two lines and clears after a pause. |

Parakeet (NVIDIA's speech model) can replace Apple's recognizer later through the
same interface; it needs a bundled model and isn't part of this phase.

## Phase 3: Bring your church's data in

| Item | What changes | Tests |
| --- | --- | --- |
| Song import | OpenLyrics (`.xml`), CCLI SongSelect text and `.usr` files, and plain text. Duplicates are matched by title and author. | Real-format samples for each. |
| EasyWorship songs | Reads an EasyWorship 6/7 `Songs.db` library. | Sample database built in the test. |
| Planning Center | Paste a personal access token; choose a service type and plan; its songs (from the library or as placeholders), readings and headers become the order of service. | Responses from Planning Center's documented format, parsed into items. |
| CCLI report | Records which songs went live on which date; Export Song Use writes a CSV with CCLI numbers for a date range. | Counting once per song per service; CSV contents. |

## Phase 4: Services

| Item | What changes | Tests |
| --- | --- | --- |
| Two-language lyrics | A song can hold a second language per section, shown under the first, smaller, on the projector and stream. | Rendering and file round trip. |
| Announcement loop | A slides item can advance by itself every N seconds and loop until stopped. | Timer advances and loops; stops when another item goes live. |
| Countdown to a time | Countdown slides can count to a clock time (10:00) as well as a length. | Time maths across midnight. |
| Real stinger | Stinger plays your own video with transparency, cutting at its midpoint. Without a file it stays a wipe. | Cut point and fallback. |

## Phase 5: Sound

| Item | What changes | Tests |
| --- | --- | --- |
| Per-channel tone and level | Low cut, three-band EQ, compressor and noise gate per input, with simple presets (Speech, Music, Off). | Settings round trip; processing chain built in order. |
| Real meters | Meters in dBFS with peak hold. | Level maths. |

## Phase 6: Bibles

| Item | What changes | Tests |
| --- | --- | --- |
| Online translations | API.Bible with the church's own key: list the Bibles its key allows and fetch passages on demand, keeping only what the licence allows. Copyrighted versions such as NIV, MSG or TPT appear only if that key is licensed for them. | Response parsing; the cache limit. |
| Import a Bible | Zefania XML and OSIS files the church owns or is licensed to use. | Sample files. |

## Phase 7: Cameras and graphics

| Item | What changes | Tests |
| --- | --- | --- |
| PTZ cameras | VISCA over IP: pan, tilt, zoom and nine presets per camera, from Input Settings and number keys. | Exact VISCA byte sequences. |
| Graphics window | Name and title lower thirds and a QR code graphic (giving, connect card) from the Graphics manager. | Rendering. |

## Phase 8: Updates and signing

| Item | What changes | Needs from you |
| --- | --- | --- |
| Automatic updates | Sparkle checks the release feed, verifies the signature and offers the update; never installs while anything is live. | A Sparkle signing key (secret) and its public key. |
| Developer ID signing | Already in the release workflow. | Apple Developer account and the five secrets listed in `release.yml`. |

## Not in this branch

- Remote guests (video calls into the switcher): a large WebRTC project of its own.
- Per-input recording and instant replay.
- ProPresenter import: its file format is not documented.
- Windows: these features need building and testing on a Windows PC.

## Status

### Phase 1: done

- Stream: several destinations, SRT, automatic reconnecting (2, 4, 8, 15, then
  every 30 s), amber Reconnecting in the top bar, old settings moved over.
- Remote: pairing tokens, lockouts, other websites refused, 6-digit PINs,
  Forget Paired Phones. (Windows: see Both platforms, below.)
- Fixed: four-line lyrics on the stream, Page Up/Down clickers, the stage
  screen showing operator controls, videos never released, and the unused file
  with an invented GPU figure.
- Not tested against real servers: the reconnect logic is tested with a fake
  connection; YouTube, Facebook and SRT need a real test stream.

### Phase 2: done

- Listen for Verses (Presentation → Bible): Apple's on-device speech recognition
  on the chosen microphone. Spoken references and quoted KJV verses appear as
  Heard/Quoted buttons; clicking one cues it in Preview. Repeats are ignored for
  90 seconds; a partial reference ("John 3") is replaced when it's finished.
- Captions (Switcher → Overlays): the last two lines spoken, on Program, the
  stream and recordings; above the lower third when one is showing.
- Tested: spoken forms, number words, ranges, one-chapter books, false alarms,
  quotes, suggestion handling, captions. Not tested: a real microphone, because
  macOS asks for permission first. Quotes are matched against KJV only.

### Phase 3: done

- Import Songs (Settings → Songs & Files): OpenLyrics, SongSelect .usr and
  lyrics .txt, plain text, EasyWorship 6/7 Songs.db + SongWords.db. Songs
  already in the library aren't doubled.
- Planning Center: personal access token, service type, upcoming plans; songs
  use the library copy, then the plan's lyrics, then a placeholder; readings
  become scripture items; headers are skipped.
- Song use for CCLI: each song once per day as it goes live; CSV export for a
  date range.
- Not tested with real files from EasyWorship or SongSelect, or a real Planning
  Center account: the formats follow their documentation (and OpenLP's
  EasyWorship reader), with samples built in the tests.

### Phase 4: done

- Two languages: a line holding only // starts the second language. It shows
  smaller, in italics, under the first on the projector; both appear on the
  stream lower third and the stage. OpenLyrics files with two languages import
  this way. The Windows app shows the // line as text until it's updated.
- Announcement loop: "Play slides by themselves, then start again" in the item
  editor; uses the existing flyer loop, so it stops when anything else goes live.
- Countdowns to a clock time (Add → Countdown → To the Next Half Hour, or
  change it in the editor). More than an hour past means tomorrow's.
- Stinger: STINGER key in the Switcher; right-click to choose the video. It
  plays over the change and the picture switches halfway; Auto takes the clip's
  length. Without a clip it stays a wipe. The clip's own sound isn't played.

### Phase 5: done

- TONE on each channel strip: Off, Speech and Music presets, low cut, low/mid/
  high EQ, compressor and noise gate. Saved per microphone or video. Apple's
  built-in EQ and dynamics processor, between the channel and the mix (after
  the fader).
- Meters in dBFS (-60 to 0) with a 1.5-second peak hold.
- Tested by playing tones through the processing offline: the low cut removes
  40 Hz rumble and keeps 1 kHz; the gate and compressor work. Not yet tried
  with a real microphone in a room.
- Fader positions still aren't saved between launches (they weren't before).

### Phase 6: done

- Settings → Songs & Files → More Bibles: import Zefania XML or OSIS files the
  church owns (kept in bibles.sqlite in the app's folder), or add API.Bible
  translations with the church's own key (chapters fetched when opened, kept in
  memory only). Added translations appear in every Bible menu; their slides
  show the copyright line API.Bible sends.
- The translation type is now open-ended; the 11 bundled ones keep their saved
  names, so older setup files open.
- Open question: API.Bible requires usage reporting (FUMS) for web apps and
  exempts app-store mobile apps; a downloaded Mac app isn't covered either way.
  AetherCast doesn't report usage. Ask support@api.bible before relying on
  copyrighted versions through it.

### Phase 7: done

- Camera Control in a camera or NDI input's settings: IP address, VISCA over
  UDP (PTZOptics, BirdDog, Marshall and most others), VISCA over TCP, or Sony
  VISCA over IP. Hold an arrow or zoom key to move, release to stop; Home;
  presets 1 to 6 (right-click to save, which asks first). Moving the camera
  that's on Program shows a red warning, and recalling a preset on it asks.
  Addresses are saved per input on this Mac.
- Graphics → QR: a link and the words under it, drawn on a white card, sharp
  at any size. A test reads the code back with Apple's QR detector.
  Name/title straps already existed.
- Tested: exact VISCA bytes, delivery to a local UDP listener (plain and with
  Sony's header). Not tried with a real camera. Camera controls live in the
  input's settings sheet only, not yet on the switcher.

### Phase 8: partly done

- Settings → General → Updates: AetherCast asks GitHub's latest release once a
  day (and on Check Now), compares version numbers, and offers the Mac
  download. It never installs anything. If a service is live (streaming,
  recording or slides on screen) the notice waits until it's over. Can be
  switched off. Development builds never nag.
- Not done: installing updates inside the app (Sparkle). Sparkle must verify
  each update with a signing key, and macOS will only open the result smoothly
  if the app is signed with an Apple Developer ID and notarized. This Mac has
  no signing identity. Next steps once there's an Apple Developer account:
  sign and notarize in build_app.sh, generate Sparkle's key (kept off GitHub),
  publish an appcast with each release, then swap the download button for
  "Install when the service is over".

## Both platforms

AetherCast is Mac first, not Mac only. A feature isn't finished, or advertised,
until it works on both. The Windows app also runs on a Mac for development
(`cd windows && npx tauri dev`, needs Rust), but on Safari's engine, so GitHub's
Windows build and a real PC still have the last word.

### Phone pairing on Windows: done

- Pairing tokens, lockouts, the Origin check, no CORS and 6-digit PINs now match
  the Mac (`windows/src-tauri/src/guard.rs`). The shared phone page asks to pair,
  so without this the remote couldn't connect to the Windows app.
- Fixed on both: a linked desk with a wrong PIN kept retrying and would lock
  itself out; Forget Paired Phones left open phones connected.
- Tested in the running app on a Mac and by unit tests. Not yet on a Windows PC.

### Crash recovery: done on both

- While anything is live, a note of it is kept on disk (`live-session.json`):
  slide, loop, text/black/logo, Program and Preview, overlays, graphics,
  projector and stage screens, sermon timer, stream and recording. A normal quit
  deletes it. After a crash, force quit or power cut, the next launch (within
  4 hours) lists what was live and asks "Put back what was live?". Nothing goes
  on air before the answer. A camera or projector that's gone is named, never
  swapped for another, and a projector never opens on the operator's screen.
- Mac recordings are now playable up to the last 2 seconds if the app dies.
  Before, a recording that wasn't stopped normally couldn't be opened at all.
- Doesn't do: reopen the app by itself; resume a video part-way (it starts
  again); reload the Windows app's page if only WebView2 crashes; bring back
  video-file inputs on Windows, which aren't saved between launches.
- Tested: unit tests on both; killing and quitting the packaged Windows app on a
  Mac; the question and Put It Back in a browser. Not yet tried: the question in
  the real Mac app, a restored stream, two screens, a Windows PC.

### Colour rule, on both apps and the phone remote

One meaning each, so the eye knows where to go:

- **Paper with dark text** (`--primary`, `primaryActionBg`): the main action on
  a screen. CUT, AUTO, Go Live, Done, Next on the phone.
- **Quiet brass** (soft fill, brass text and edge): what's selected.
- **Solid red, green, amber**: on air, Preview, overlays and transitions.

The phone remote uses the Sanctuary colours. Windows messages sit over the
status bar, never over an input. Service Check's Sound row goes green only after
it hears something louder than -45 dBFS, and back after 10 quiet seconds.

### QR graphics, PTZ cameras and added Bibles on Windows: done

- Switcher → Graphics → QR Code: link, words, position and size. Sits above the
  ticker and shrinks to fit the frame. Apple's QR reader read the link from a
  screenshot of Program.
- Input Settings on a camera or NDI input: the same VISCA control as the Mac
  (`src-tauri/src/ptz.rs`), beside the live picture. A preset on the live
  camera needs a second press. Commands go in order, so Stop can't overtake a
  move, and closing the window stops the camera. The address is saved with the
  input.
- Settings → Songs & Files → More Bibles: Zefania, OSIS and API.Bible
  (`src-tauri/src/bibles.rs`). Word search works on imported Bibles, not online
  ones. Same open question about API.Bible's usage reporting as Phase 6.
- Fixed on Windows: Return on a verse that couldn't be loaded took whatever was
  cued before live. Now nothing changes and it says why.
- Fixed on the Mac: a service file now carries an added translation's code and
  copyright separately (`copyright` in FORMAT.md). It wrote both as the name, and
  a translation that wasn't installed was labelled KJV when opened.
- Tested: Rust tests with a pretend camera and API.Bible server, and every new
  command called from the page in the real app on a Mac. Not yet tried: a real
  PTZ camera, a real API.Bible key, a full-size Bible file, a Windows PC.

### Search on Windows: fixed

- Find words in the Bible searched only on Return, with nothing saying so. It
  now searches as you type, like the Mac, and says when a search failed instead
  of "No verses found". Typing a reference leaves the results.
- Both apps: "LORD's" finds verses whichever apostrophe the translation prints,
  and songs match on any of their words in any order.
- Tested in the real app on a Mac with the bundled Bible. Not yet on a Windows PC.

### Everything else Windows was missing: done

- Streaming to several places that reconnect by themselves, HEVC, ProRes and 4K.
- Online lyrics, song files from other software, PDF and PowerPoint decks,
  Planning Center, CCLI report, two-language lyrics, loops, clock countdowns.
- Name straps and pictures over the video, zoom, position, fill and colour per
  input. The GPU and Canvas renderers agree to within 3 levels in 255.
- Tone per channel (low cut, EQ, compressor, gate), sound delay to 500 ms. Input
  sound settings and video files are kept between launches.
- Stingers with transparency (`src-tauri/src/clips.rs`), at most 4 seconds.
- Web pages as inputs, captured from their own window. This reaches the stream and
  recording, which web videos on the Mac still don't.
- Listening for verses, quoted verses and live captions, on the PC
  (`src-tauri/src/listen.rs`, whisper.cpp with the base English model).
- Sunday template, every installed font, notices about new versions.
- Tested: unit tests; the engine on computer-spoken sentences; files, stingers, web
  windows and listening in the real app on a Mac; layouts in a browser.
- Not yet tried: a Windows PC with real cameras, a real preacher and accents, a
  noisy room, choosing a web window and its sound, a slow PC while streaming.

### Verse following (Mac and Windows)

- Beside Listen for Verses: Suggest lists verses, Preview (the default) goes to
  them, Live also puts named verses on screen. Quotes and whole chapters stop at
  Preview.
- Live waits for the verse to settle, pauses while the operator types, never lifts
  Blackout, Hide Text or the logo, and gives way to anything the operator does.
- Follow-ups ("verse 10", "chapter 4 verse 10") and installed translations asked
  for by name ("read that in the ASV").
- Settings on both apps use the same short labels.
- Tested with unit tests and simulated speech. Not yet tried in a real service.
