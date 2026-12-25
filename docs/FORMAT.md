# AetherCast file formats (v1)

The Mac and Windows apps read and write the same JSON files, so a song or a
whole service made on one computer opens on the other. All files are UTF-8
JSON. Readers ignore fields they don't know, so later versions can add fields
without breaking older apps.

## Song

```json
{
  "id": "6F1C2A4E-9C1B-4B7A-8E2E-2F7D3C1B0A11",
  "title": "Amazing Grace",
  "author": "John Newton",
  "key": "G",
  "tempo": 72,
  "ccli": "22025",
  "sections": [
    { "type": "Verse", "number": 1, "lyrics": "Amazing grace, how sweet the sound\nThat saved a wretch like me" },
    { "type": "Chorus", "number": 0, "lyrics": "..." }
  ],
  "updatedAt": "2026-11-08T10:00:00Z"
}
```

| Field | Notes |
| --- | --- |
| `id` | Any unique string. Both apps write UUIDs. Used to match the same song across computers. |
| `sections[].type` | `Verse`, `Chorus`, `Pre-Chorus`, `Bridge`, `Tag`, `Intro`, `Outro`. Unknown types are read as `Verse`. |
| `sections[].number` | `0` means unnumbered ("Chorus"). |
| `updatedAt` | ISO 8601 UTC. The newer copy wins when libraries are merged. Optional. |

## Library — `AetherCast Library.json`

Used by the shared library folder (OneDrive, iCloud Drive, Dropbox, a network share).

```json
{
  "format": "aethercast.library",
  "version": 1,
  "updatedAt": "2026-11-08T10:00:00Z",
  "songs": [ /* Song */ ],
  "deleted": [ { "id": "…", "at": "2026-11-07T18:30:00Z" } ]
}
```

`deleted` records songs removed on any computer, so a deletion isn't undone
by another computer that still has the song. A song is kept only if it was
updated after its deletion.

Merging two libraries: for each song id keep the copy with the newer
`updatedAt`; take the newest deletion time per id; drop songs whose deletion
is newer than their `updatedAt`.

## Service — `*.aetherservice`

A complete order of service. Everything needed to run it is inside the file,
including songs and slide images, so it can be emailed or put on a USB stick.

```json
{
  "format": "aethercast.service",
  "version": 1,
  "title": "Sunday 10am",
  "date": "2026-11-08",
  "createdBy": "AetherCast Studio 1.2.0 (Windows)",
  "items": [
    { "type": "song", "title": "Amazing Grace", "song": { /* Song */ } },
    { "type": "scripture", "title": "John 3:16-17", "translation": "KJV",
      "verses": [ { "book": "John", "chapter": 3, "verse": 16, "text": "For God so loved…" } ] },
    { "type": "slides", "title": "Welcome",
      "slides": [ { "label": "Slide 1", "text": "Welcome!" } ] },
    { "type": "slides", "title": "Sermon deck",
      "slides": [ { "label": "Slide 1", "text": "", "image": "data:image/jpeg;base64,…" } ] }
  ]
}
```

| Item type | Fields |
| --- | --- |
| `song` | `song` (a full Song). Opening the service adds the song to the library if it isn't there. |
| `scripture` | `translation` (its short code) and the `verses` text, so the service shows the same words on any computer, even one without that translation. Optional `copyright` is the line its licence asks for, shown under the verses. |
| `slides` | Text slides, image slides (imported PDF / PowerPoint / Keynote pages) or both. `image` is a `data:` URL (JPEG or PNG). Optional `countdownSeconds` makes a countdown slide; `countdownToMinute` instead counts down to a time of day (minutes after midnight, so 600 is 10:00). Optional `autoAdvanceSeconds` on the item plays its slides by themselves, that many seconds each, starting again after the last. |

In song lyrics and slide text, a line holding only `//` starts the second language, shown smaller under the first.


Readers skip item types they don't understand.
