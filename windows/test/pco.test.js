import { test } from 'node:test';
import assert from 'node:assert/strict';
import { parsePcoLyrics, planLabel, planToService } from '../src/js/pco.js';

test('parses Planning Center lyrics', () => {
  const text = 'VERSE 1\r\n[G]Amazing grace how [C]sweet the sound\r\nThat saved a wretch like me\r\n\r\nCHORUS:\r\nMy chains are gone\r\n\r\nInterlude\r\n(instrumental)\r\n\r\nBridge\r\nline a\r\n\r\nline b';
  const s = parsePcoLyrics(text);
  assert.deepEqual(s.map((x) => [x.type, x.number]), [['Verse', 1], ['Chorus', 0], ['Bridge', 0], ['Bridge', 0]]);
  assert.equal(s[0].lyrics, 'Amazing grace how sweet the sound\nThat saved a wretch like me');
  assert.deepEqual(parsePcoLyrics('one\n\ntwo').map((x) => x.number), [1, 2]);
});

test('maps a plan to a service file', () => {
  const plan = { id: '9', attributes: { title: 'Easter', dates: 'April 5, 2026', sort_date: '2026-04-05T10:00:00Z' } };
  const items = {
    data: [
      { id: '3', attributes: { item_type: 'item', title: 'Announcements', sequence: 3, description: '<p>Coffee after</p>' } },
      { id: '1', attributes: { item_type: 'header', title: 'Worship', sequence: 1 } },
      { id: '2', attributes: { item_type: 'song', title: 'Amazing Grace', sequence: 2, key_name: 'G' },
        relationships: { song: { data: { type: 'Song', id: '555' } }, arrangement: { data: { type: 'Arrangement', id: '777' } } } },
    ],
    included: [
      { type: 'Song', id: '555', attributes: { title: 'Amazing Grace', author: 'John Newton', ccli_number: 22025 } },
      { type: 'Arrangement', id: '777', attributes: { lyrics: 'Verse 1\nAmazing grace', bpm: 72.4 } },
    ],
  };
  const doc = planToService(plan, items, { serviceTypeName: 'Sunday AM' });
  assert.equal(doc.title, 'Easter (Sunday AM)');
  assert.equal(doc.date, '2026-04-05');
  assert.deepEqual(doc.items.map((i) => i.type), ['song', 'slides']);
  assert.equal(doc.items[0].song.id, 'pco-song-555');
  assert.equal(doc.items[0].song.ccli, '22025');
  assert.equal(doc.items[0].song.tempo, 72);
  assert.equal(doc.items[1].slides[0].text, 'Announcements\nCoffee after');
  assert.equal(planLabel(plan), 'April 5, 2026 · Easter');
});
