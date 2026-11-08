import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  labelToSection, libraryFromInterchange, libraryToInterchange, mergeLibraries, sectionLabel,
  serviceFromInterchange, serviceToInterchange, songFromInterchange, songToInterchange,
} from '../src/js/interchange.js';

const song = { id: 's1', title: 'Amazing Grace', author: 'John Newton', key: 'G', tempo: 72, ccli: '22025',
  lyrics: 'Verse 1\nAmazing grace\nhow sweet\n\nChorus\nMy chains are gone\n\nPre-Chorus\nup\n\nBridge 2\nb', updatedAt: '2026-01-01T00:00:00Z' };

test('section labels round-trip', () => {
  assert.deepEqual(labelToSection('Verse 2'), { type: 'Verse', number: 2 });
  assert.deepEqual(labelToSection('Chorus'), { type: 'Chorus', number: 0 });
  assert.deepEqual(labelToSection('Pre-Chorus'), { type: 'Pre-Chorus', number: 0 });
  assert.equal(sectionLabel({ type: 'Bridge', number: 2 }), 'Bridge 2');
  assert.equal(sectionLabel({ type: 'Chorus', number: 0 }), 'Chorus');
});

test('song converts to the shared format and back', () => {
  const shared = songToInterchange(song);
  assert.deepEqual(shared.sections.map((s) => [s.type, s.number]), [['Verse', 1], ['Chorus', 0], ['Pre-Chorus', 0], ['Bridge', 2]]);
  assert.equal(shared.sections[0].lyrics, 'Amazing grace\nhow sweet');
  const back = songFromInterchange(shared);
  assert.equal(back.lyrics, song.lyrics);
  assert.equal(back.ccli, '22025');
});

test('reads a song written by the Mac app', () => {
  const mac = { id: 'A1B2', title: 'Way Maker', author: 'Sinach', key: 'E', tempo: 68, ccli: '7115744',
    sections: [{ type: 'Verse', number: 1, lyrics: 'You are here' }, { type: 'Chorus', number: 0, lyrics: 'Way Maker' }] };
  const s = songFromInterchange(mac);
  assert.equal(s.lyrics, 'Verse 1\nYou are here\n\nChorus\nWay Maker');
});

test('library merge keeps newer edits and honours deletions', () => {
  const a = { songs: [{ ...song, lyrics: 'old', updatedAt: '2026-01-01T00:00:00Z' }, { id: 'gone', title: 'Gone', updatedAt: '2026-01-01T00:00:00Z' }], deleted: [] };
  const b = { songs: [{ ...song, lyrics: 'new', updatedAt: '2026-02-01T00:00:00Z' }, { id: 'kept', title: 'Kept', updatedAt: '2026-03-01T00:00:00Z' }],
    deleted: [{ id: 'gone', at: new Date().toISOString() }, { id: 'kept', at: '2026-02-15T00:00:00Z' }] };
  const m = mergeLibraries(a, b);
  assert.deepEqual(m.songs.map((s) => s.title), ['Amazing Grace', 'Kept']);
  assert.equal(m.songs[0].lyrics, 'new');
  assert.ok(m.deleted.some((d) => d.id === 'gone'));
  const file = libraryToInterchange(m.songs, m.deleted);
  assert.equal(file.format, 'aethercast.library');
  assert.equal(libraryFromInterchange(JSON.parse(JSON.stringify(file))).songs.length, 2);
});

test('service round-trips with songs, scripture, text and image slides', async () => {
  const schedule = [
    { id: 'e1', type: 'song', songId: 's1' },
    { id: 'e2', type: 'scripture', ref: 'John 3:16', translation: 'KJV', verses: [{ book: 'John', chapter: 3, verse: 16, text: 'For God so loved' }] },
    { id: 'e3', type: 'text', title: 'Welcome', slides: ['Hello', 'Coffee after'] },
    { id: 'e4', type: 'deck', title: 'Sermon', slides: [{ label: 'Slide 1', media: 'deck/1.jpg' }] },
  ];
  const doc = await serviceToInterchange(schedule, [song], { title: 'Sunday', mediaToDataUrl: async () => 'data:image/jpeg;base64,AAAA' });
  assert.deepEqual(doc.items.map((i) => i.type), ['song', 'scripture', 'slides', 'slides']);
  assert.equal(doc.items[3].slides[0].image, 'data:image/jpeg;base64,AAAA');

  // Opening on a computer that doesn't have the song adds it.
  const opened = await serviceFromInterchange(JSON.parse(JSON.stringify(doc)), [], { saveImage: async () => 'media/x.jpg' });
  assert.equal(opened.added, 1);
  assert.equal(opened.songs[0].title, 'Amazing Grace');
  assert.deepEqual(opened.schedule.map((e) => e.type), ['song', 'scripture', 'text', 'deck']);
  assert.equal(opened.schedule[3].slides[0].media, 'media/x.jpg');

  // Opening where a song with the same title/author exists reuses it.
  const local = { ...song, id: 'local-id', updatedAt: '2025-01-01T00:00:00Z' };
  const again = await serviceFromInterchange(doc, [local]);
  assert.equal(again.added, 0);
  assert.equal(again.schedule[0].songId, 'local-id');
  assert.throws(() => libraryFromInterchange({}), /not an AetherCast library/);
  await assert.rejects(serviceFromInterchange({ format: 'x' }, []), /not an AetherCast service/);
});

test('stable ids match the Mac app', async () => {
  const { stableUuid } = await import('../src/js/songs.js');
  assert.equal(stableUuid('pco-song-12345'), '3F3CB0AB-DC86-5D73-A93E-C8D19E4F4485');
  assert.equal(stableUuid('hello'), 'A430D846-80AA-5D0B-BB28-7355D8BEFDFD');
  const s = songFromInterchange({ id: 'pco-song-12345', title: 'X', sections: [] });
  assert.equal(s.id, '3F3CB0AB-DC86-5D73-A93E-C8D19E4F4485');
});
