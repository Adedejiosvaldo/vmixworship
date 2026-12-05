---
version: 1
slug: "sources-aethercast-views-mainstudioview-swift"
primary_target: "Sources/AetherCast/Views/MainStudioView.swift"
related_targets: ["Sources/AetherCast/Views/Switcher/DualBusView.swift","Sources/AetherCast/Views/Switcher/BusPanel.swift","Sources/AetherCast/Views/Switcher/ConsoleControls.swift","Sources/AetherCast/Views/Common/TBarSlider.swift"]
---

# Surface Brief — Switcher (and shell)

Mode: Operate. Audience: Sunday volunteer + tech director (PRODUCT.md). Job: run the whole service from one desk without a visible mistake. Action: cut, cue, run a transition, guard emergencies. Constraints: real readouts only, live actions stay safe, readable from arm's length, works from 1024×680 up.

## Direction contract

THESIS: AetherCast's own original desk, the ATEM-style matte switcher it shipped with in October (commit 5ffbc88), restored and finished properly. Refuses the later looks the owner rejected: glossy or glass surfaces, rounded Mac-style pills, plain flat blocks, thick coloured frames, oversized tiles and dead space.

OWN-WORLD: the app theme's own surfaces, shared with every other page (owner: "make the switcher use the dark black we have on other pages or the theme overall"). In Black: #060606 ground, neutral near-black plates and keys, no slate and no blue. Keycaps with 4pt corners and one fine edge, SF Pro legends with short capitals only on hardware keys. Red is Program, green is Preview, amber is overlays and a running transition. A selected key uses the theme's highlight (pale in Black, brass in Sanctuary, near-black in Light), never blue. No gradients, glow, blur or shadow.

STORY: the operator sees what is live, what is next and what is over Program, then acts without hunting. Every lit key and readout is true.

FIRST VIEWPORT: Preview and Program equal and as large as fit, with PRV/PGM badges and thin tally frames. Between them, one narrow desk the full height of the pictures: transition keys at the top, CUT beside AUTO and a short T-bar in the middle, FTB alone at the bottom. Beneath the pictures: one slim strip, Overlays on the left and Slides on the right (where slides go, Hide Text, Slides Black). No Program or Preview key rows — the owner removed them: "REMOVE the pv pgm buttons". Beneath that: the product's own earlier vMix-style inputs (commit a2f7fab): category tabs, 4 per row (3–8), each with a neutral name bar (PGM/PRV label and an X to remove), its picture, a red or green line under the picture (owner: "rather than a full red, use a bottom line"), then Cut / PiP / mute / settings keys. Only real inputs, left aligned, never stretched or cut off. No empty numbered boxes. One Add Input. Upright audio strips on the right. Signature: the machined T-bar with its grip, true 0–100 scale and a light ladder that follows the real transition.

FORM: restoration of the product's own earlier world, pinned whole by the owner. seed: none (pinned) — "TOO GLOSSY. WE NEED ARTEM LOOK. THE OLD LOOK"

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

## Corrections kept from the old build's faults

- No invented format tags. ON AIR and REC appear only while streaming or recording.
- No meter without a real signal behind it.
- T-bar scale runs 0 at the top (where the handle rests) to 100 at the bottom; nothing overlaps it.
- X removes an off-air input in one click, with ⌘Z to undo (owner asked for it). Anything the audience can see, including PiP, always asks first.
- Style keys select. Program changes through CUT, AUTO, the T-bar, a tile's Cut or play, or a double-click. There is no Program key row.

## Unresolved decisions

- Audio meters still lack a dBFS scale and peak hold.

## Settings (2026-11-29)

- Grouped sidebar; Service Check comes first and shows only real, current state.
- Uses theme tokens and Text Size throughout: no fixed white text, uppercase headings or accent-filled selection.
- A problem with sound appears in amber on the Switcher's Audio panel, the Settings sidebar and the Audio page.
