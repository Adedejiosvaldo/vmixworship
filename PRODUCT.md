# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos (native — SwiftUI/AppKit, Swift 6, macOS 14+; the Windows Tauri app and Astro site are companions, not the design surface of record)

## Stack

Existing codebase answers it: Swift 6 + SwiftUI, SwiftPM (HaishinKit for RTMP), Core AVFoundation / Core Image / VideoToolbox; distributed as a direct download.

## Users

Two operators share one desk:
- **The Sunday volunteer** — non-technical, under time pressure, one Sunday a week. Runs the entire service alone. Mis-clicks must be recoverable and on-air mistakes must be guarded.
- **The tech director** — sets up once (cameras, stream keys, service order), expects keyboard accelerators and stable muscle memory, may operate the phone remote (`AetherLink`) as a second surface.

Confirmed commercial intent: a **product for volunteer teams at many churches**, distribution-grade from day one — not a single-church dogfood project.

## Product Purpose

Unify vMix-grade broadcast switching and EasyWorship-grade church presentation into one native Mac app so a single volunteer can run an entire Sunday service from one desk — replacing the two-computer, two-operator, NDI-in-the-middle setup churches use today.

Staged proof milestones (all three confirmed, in order):
1. One full real service runs end-to-end without the developer intervening.
2. A stranger can download the DMG, set up, and run their service.
3. It fully replaces the church's current EasyWorship + vMix pair every week.

## Positioning

One app, one operator, one machine: songs and scriptures are first-class inputs inside the same switcher that cuts cameras — not two products bridged over a network. No neighboring product (vMix, OBS, ProPresenter paired with anything) offers the unified single-desk workflow at this price point (free/libre, consumer Mac).

## Operating Context

- Sunday-morning services: cued previews, panic controls (FTB, blackout, clear), stage confidence monitor, nursery alerts to stage.
- Setups persist per church (`.aethercast` setup files + autosave); song library syncs across computers via shared folder (OneDrive/Dropbox) with tombstoned last-write-wins merge.
- Phone remote and BitFocus Companion control over LAN (HTTP+SSE, PIN-paired).
- Worship metadata: CCLI number tracking; only public-domain Bible translations (KJV/ASV/WEB and 8 others) are bundled.

## Capabilities and Constraints

Confirmed functionality: real camera/ScreenCaptureKit/NDI capture, RTMP(S) streaming (HaishinKit), AVAssetWriter master recording, real 59 MB SQLite Bible engine with natural-language reference parsing, song library, slide import (PDF/Keynote/PowerPoint), multi-window FOH/stage/multiview outputs, JSON service files shared with the Windows app.

Binding constraints:
- **No copyrighted song lyrics in the product.** The current five hardcoded CCLI songs must not survive to distribution; ship an empty library with import tooling. (Decided 2026-11-28.)
- **Every displayed number must be real.** Fabricated telemetry (fake `1080p59.94` bezel tags, `MetalCompositor`'s synthetic gpuTime) is banned; remove or bind to real state. (Decided 2026-11-28.)
- LAN remote security must survive a hostile shared Wi-Fi (church guest networks) — pairing-grade auth, not a 4-digit plaintext PIN.
- Distribution: **direct download**, Developer ID signed + notarized DMG, auto-update infrastructure. No Mac App Store sandbox. (Confirmed 2026-11-28.)

Explicitly undecided: localization beyond English; VoiceOver accessibility floor; pricing/licensing terms.

## Brand Commitments

- Name: AetherCast (AetherCast Studio for the suite).
- Voice: plain, operator-respecting, never marketing-speak inside the UI ("Camera access is off. Allow it in System Settings…").
- Binding visual constraint from the owner (2026-11-28, replaces the same day's earlier "flat pro Mac tool" direction): the **Switcher returns to its original ATEM-style matte look** ("TOO GLOSSY. WE NEED ARTEM LOOK. THE OLD LOOK"; reference: commit 5ffbc88): keycaps and a machined T-bar, without gloss, glow or invented readouts. Since 2026-11-29 it uses the **app theme's own surfaces** like every other page ("make the switcher use the dark black we have on other pages or the theme overall"), not slate. Inputs follow the product's own earlier vMix-style format, with a red or green line under the picture and an X to remove. Presentation keeps its own layout.
- The README's performance claims exceed the implementation (zero-copy Metal, glyph atlas, SRT); marketing must be corrected to match reality before distribution.

## Evidence on Hand

- Working app: 27 passing tests (scripture parsing, compositor pixel checks, switcher bus, removal fallback/undo), off-screen snapshot harness (`Tests/AetherCastTests/SnapshotHarness.swift`).
- Real 59 MB public-domain Bible database bundled (`Sources/AetherCast/Resources/bible.sqlite`).
- Documented cross-platform file formats (`docs/FORMAT.md`) and remote protocol (`docs/AETHERLINK.md`).
- Astro landing site (`website/`) with current marketing copy.
- Absences future work must not fabricate: no customer testimonials, no deployment counts, no performance benchmarks.

## Product Principles

1. **The show must go on.** Every failure path is designed (camera drops → hold + alert; stream drops → reconnect); no state is silent.
2. **Every displayed number is real.** Trust in the readouts is the product.
3. **One volunteer can run the whole service alone** — guards, undo, and a never-moving emergency zone beat visual novelty.
4. **Destructive actions are confirmed and reversible**, especially near Program.
5. **Native Mac conventions win** where they don't fight broadcast muscle memory (⌘Z, ⌘,, menus that teach shortcuts).

## Accessibility & Inclusion

Open decision, flagged by the 2026-11-28 critique: current 11px caps-heavy type, color-only tally states, and custom-gesture T-bar need an accessibility pass (VoiceOver labels, keyboard-operable transitions, contrast) before milestone 2 ("a stranger can run it") is honest.
