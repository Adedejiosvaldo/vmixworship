# AetherCast Studio — Bitfocus Companion module

Lets a Stream Deck (through [Bitfocus Companion](https://bitfocus.io/companion)) run AetherCast Studio on Mac or Windows:

- **Slides:** next / previous, go to slide, take a service item live, clear text, black screen
- **Switcher:** preview / program any input with red and green tally, CUT, AUTO, fade to black
- **Overlays:** each overlay on / off, clear all
- **Stage:** timer start / pause / reset / set, stage messages
- **Output:** start / stop recording and streaming
- **Variables** for button labels: live slide text, next slide, timer, input names
- **Presets** for all of the above

It uses the AetherLink API (`docs/AETHERLINK.md`), so it works the same with both apps.
Requires Companion 3.4 or later.

## Install (until it is in the Companion module store)

1. Copy this folder to your computer and run `npm install --omit=dev` in it.
2. In Companion: **Settings › Advanced › Developer modules path** → choose the folder that *contains* this folder.
3. Add a connection, search for **AetherCast**, and enter the address, port and PIN from AetherCast's settings.

## No Companion?

Any button box that can open a URL works. For example a Stream Deck "Website" action, set to open in the background:

```
http://192.168.1.20:7420/api/command/slide.next?pin=1234
http://192.168.1.20:7420/api/command/switcher.cut?input=2&pin=1234
http://192.168.1.20:7420/api/command/overlay.toggle?number=1&pin=1234
```

## Develop

```bash
npm install
npm test
```
