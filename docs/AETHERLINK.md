# AetherLink: the AetherCast network API (v1)

Both the Mac and Windows apps run the same small web server on the local
network. It powers the phone remote, linked desks (two computers running one
show), Bitfocus Companion / Stream Deck buttons, and any tool that can make an
HTTP request.

- Default port **7420** (change it in Settings › Remote & link).
- Off until you turn it on. When on, it listens on every network interface of
  the computer, so phones on the church Wi-Fi can reach it.
- Every `/api/*` call except `/api/info` needs either the **PIN** shown in
  Settings (`?pin=482913` or an `X-AetherCast-Pin` header) or a **paired
  token** (`?token=…` or `X-AetherCast-Token`). Wrong or missing → `401`.
- Phones pair once: `POST /api/pair?pin=…` with `{"name": "iPhone"}` returns
  `{ "ok": true, "token": "…" }`. The remote page does this by itself and keeps
  the token. Settings → Remote Control → Forget Paired Phones cancels them all.
- After 5 wrong PINs in 10 minutes, that address gets `429` for 10 minutes.
  After 20 wrong PINs from anywhere, PINs are refused for 5 minutes; paired
  tokens keep working.
- Requests from a web page on another site (an `Origin` header that isn't this
  server) get `403`. There are no CORS headers. Companion, curl and other
  desks send no `Origin`, so they work as before.
- New PINs have 6 digits. Existing PINs are kept.
- **Windows, for now:** pairing, tokens, lockouts, the `Origin` check and 6-digit
  PINs are on the Mac only. The Windows app still accepts the PIN alone, with
  no lockout, so keep its remote off when you aren't using it.

## Endpoints

| Method | Path | |
| --- | --- | --- |
| GET | `/` | The phone remote (one HTML page). |
| GET | `/api/info` | `{ app, platform, version, name, api: 1 }`. No PIN. |
| GET | `/api/state` | Current state (below). |
| GET | `/api/events` | Server-Sent Events: an `event: state` message with the full state on every change, and a comment ping every 15 s. |
| POST | `/api/command` | Body `{ "cmd": "slide.next", "args": { … } }` → `{ "ok": true }` or `{ "ok": false, "error": "…" }`. |
| GET / POST | `/api/command/<cmd>?arg=value` | Same, with arguments as query parameters (numbers and `true`/`false` are converted). Handy for Stream Deck "open URL" buttons. |
| GET | `/api/service` | The current service as a service file (docs/FORMAT.md). Add `images=0` to leave slide images out. |
| GET | `/api/library` | The song library as a library file. |
| GET | `/api/slide-image` | The live slide's image (JPEG/PNG) when the live slide is an imported page; `404` otherwise. |

## State

```json
{
  "api": 1,
  "platform": "windows",
  "name": "Booth PC",
  "presentation": {
    "item": { "index": 2, "title": "Amazing Grace", "kind": "song" },
    "slide": { "index": 1, "count": 4, "label": "Chorus", "text": "It is well with my soul…", "ref": "", "image": false, "imageId": "" },
    "next": { "label": "Verse 2", "text": "…" },
    "clear": false,
    "black": false,
    "mode": "both"
  },
  "service": [ { "title": "Amazing Grace", "type": "song" } ],
  "switcher": {
    "inputs": [ { "number": 1, "name": "Camera 1", "type": "camera" } ],
    "preview": 2,
    "program": 1,
    "ftb": false,
    "overlays": [ { "number": 1, "name": "Lyrics", "on": true } ]
  },
  "stage": {
    "message": "",
    "timer": { "title": "Sermon", "running": true, "countDown": true, "seconds": 1312, "durationSeconds": 1800 }
  },
  "output": { "recording": false, "streaming": false }
}
```

`item`, `slide` and `next` are `null` when nothing is live. `slide.index` and
`item.index` are 0-based. `timer.seconds` is the time left (count down,
negative when over) or the time elapsed (count up). `slide.imageId` changes
whenever the live slide image changes.

## Commands

| `cmd` | `args` | |
| --- | --- | --- |
| `slide.next`, `slide.prev` | | Moves through the service, crossing into the next / previous item. |
| `slide.goto` | `index` | Slide in the live item (0-based). |
| `item.goto` | `index`, `slide`? | Takes a service item live (0-based). |
| `text.clear` | `on`? | Hide slide text, keep the background. Toggles when `on` is left out. |
| `screen.black` | `on`? | Black out the projector. |
| `switcher.cut` | `input`? | Cut Preview to Program, or cut straight to input number `input` (1-based). |
| `switcher.auto` | | Auto transition. |
| `switcher.preview` | `input` | Put input number `input` on Preview. |
| `switcher.ftb` | `on`? | Fade to black. |
| `overlay.toggle` | `number`, `on`? | Overlay / downstream key by number (1-based). |
| `overlay.clear` | | Take all overlays off air. |
| `stage.message` | `text` | Message on the stage display; `""` clears it. |
| `timer.start`, `timer.pause`, `timer.reset` | | Stage timer. |
| `timer.set` | `minutes`, `countDown`?, `title`? | Sets (and resets) the stage timer. |
| `record.start`, `record.stop` | | Recording. |
| `stream.start`, `stream.stop` | | Live stream (uses the destination saved in Settings). |

Unknown commands return `400` with `{ "ok": false, "error": "Unknown command …" }`.

## Linked desks

One computer is the **lead**; others **follow** it:

1. The follower subscribes to the lead's `/api/events`.
2. On every state message it shows the lead's live slide (`presentation`) on its
   own projector, stream lower third and stage display. Image slides are
   fetched from `/api/slide-image` when `imageId` changes.
3. The follower's slide keys and clicker send `slide.next` / `slide.prev` to the lead.
4. "Copy service from lead" fetches `/api/service` and opens it locally.

Video switching, audio and streaming stay independent on each computer.

## Examples

```bash
curl "http://192.168.1.20:7420/api/state?pin=1234"
curl -X POST "http://192.168.1.20:7420/api/command?pin=1234" \
     -H 'content-type: application/json' -d '{"cmd":"slide.next"}'
curl "http://192.168.1.20:7420/api/command/overlay.toggle?number=1&pin=1234"
```
