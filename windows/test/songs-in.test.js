import { test } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { fileURLToPath } from 'node:url';
import { onlineResults, planItems, songFromOnline } from '../src/js/song-sources.js';
import { useCsv, useReport, withUse } from '../src/js/song-use.js';
import { QuoteIndex, citationOf, numberAt, shapeFrom, speechWords, spokenReferences } from '../src/js/spoken.js';
import { plainText, songToSlides, splitLanguages } from '../src/js/songs.js';
import { countdownLeft } from '../src/js/render.js';
import { serviceFromInterchange, serviceToInterchange } from '../src/js/interchange.js';

const db = new DatabaseSync(fileURLToPath(new URL('../../Sources/AetherCast/Resources/bible.sqlite', import.meta.url)), { readOnly: true });
const kjv = db.prepare("SELECT b.name AS book, v.chapter, v.verse, v.text FROM verses v JOIN books b ON b.id = v.book_id WHERE v.translation = 'KJV' ORDER BY v.id").all();
const counts = new Map();
for (const v of kjv) counts.set(`${v.book}|${v.chapter}`, Math.max(counts.get(`${v.book}|${v.chapter}`) || 0, v.verse));
const bible = shapeFrom([...counts].map(([k, n]) => [k.split('|')[0], Number(k.split('|')[1]), n]));
const heard = (t) => spokenReferences(t, bible).map(citationOf);

test('references as preachers say them (same cases as the Mac)', () => {
  for (const [said, expected] of [
    ['John chapter three verse sixteen', 'John 3:16'], ['john 3 16', 'John 3:16'], ['John 3:16', 'John 3:16'],
    ['turn with me to Romans chapter eight', 'Romans 8'],
    ['first Corinthians thirteen verses four to seven', '1 Corinthians 13:4-7'], ['1st Corinthians 13:4-7', '1 Corinthians 13:4-7'],
    ['second Timothy two fifteen', '2 Timothy 2:15'], ['Psalm twenty three', 'Psalms 23'],
    ['Psalm one hundred and nineteen verse one hundred and five', 'Psalms 119:105'], ['psalms 119 105', 'Psalms 119:105'],
    ['Proverbs three five and six', 'Proverbs 3:5-6'], ['Jeremiah twenty-nine eleven', 'Jeremiah 29:11'],
    ['the book of Job chapter one', 'Job 1'], ['third John verse four', '3 John 1:4'], ['Jude verse twenty four', 'Jude 1:24'],
    ['Revelations twenty one verse four', 'Revelation 21:4'], ['Song of Solomon two four', 'Song of Solomon 2:4'],
    ['Isaiah 40 verses 28 through 31', 'Isaiah 40:28-31'], ['John 3 99', 'John 3'],
  ]) assert.deepEqual(heard(said), [expected], said);
  assert.deepEqual(heard('compare Romans 3 23 with Romans 6 23'), ['Romans 3:23', 'Romans 6:23']);
});

test('everyday speech is not a reference', () => {
  for (const said of ['in the first place we need to pray', 'Mark my words, he will come', 'James and John went fishing', 'great job everyone, three cheers',
    'the numbers don\'t lie', 'Acts of kindness matter', 'John said three things', 'Genesis is where it all begins', 'Psalm', 'Romans chapter ninety']) {
    assert.deepEqual(heard(said), [], said);
  }
});

test('numbers said as words', () => {
  const n = (t) => numberAt(speechWords(t), 0)?.[0];
  assert.deepEqual(['sixteen', 'twenty three', 'one hundred and fifty', 'a hundred', '119', 'hello'].map(n), [16, 23, 150, 100, 119, undefined]);
});

test('recognises quoted verses, and not ordinary preaching', () => {
  const index = new QuoteIndex(kjv);
  const m = (t) => { const p = index.match(t); return p && citationOf(p); };
  assert.equal(m('for God so loved the world that he gave his only begotten son'), 'John 3:16');
  assert.equal(m('the Lord is my shepherd I shall not want'), 'Psalms 23:1');
  assert.equal(m('I can do all things through Christ which strengtheneth me'), 'Philippians 4:13');
  assert.equal(m('trust in the Lord with all thine heart and lean not unto thine own understanding'), 'Proverbs 3:5');
  assert.equal(m('as it says, for all have sinned and come short of the glory of God, amen'), 'Romans 3:23');
  for (const t of ['good morning church, it\'s so good to see you all here today', 'let\'s turn our phones off and open our hearts', 'the Lord is good', 'and it came to pass that we went home']) assert.equal(m(t), null, t);
});

test('online lyrics: no doubles or instrumentals; the part that repeats is the chorus', () => {
  const r = onlineResults([
    { id: 1, trackName: 'Song', artistName: 'A', albumName: 'x', plainLyrics: 'one\n\nsing\n\ntwo\n\nsing' },
    { id: 2, trackName: 'song', artistName: 'a', albumName: 'y', plainLyrics: 'one' },
    { id: 3, trackName: 'Other', artistName: 'A', instrumental: true, plainLyrics: '' },
  ]);
  assert.equal(r.length, 1);
  assert.equal(songFromOnline(r[0]).lyrics, 'Verse 1\none\n\nChorus\nsing\n\nVerse 2\ntwo\n\nChorus\nsing');
});

test('a Planning Center plan', () => {
  const rel = (type, id) => ({ data: { type, id } });
  const items = planItems({
    data: [
      { id: '1', attributes: { title: 'Welcome', item_type: 'header' } },
      { id: '2', attributes: { title: 'Be Thou My Vision', item_type: 'song' }, relationships: { song: rel('Song', 's1'), arrangement: rel('Arrangement', 'a1') } },
      { id: '3', attributes: { title: 'Scripture: John 3:16-17', item_type: 'item' } },
      { id: '4', attributes: { title: 'Announcements', item_type: 'item', description: 'Picnic next Sunday' } },
      { id: '5', attributes: { title: 'New Song', item_type: 'song' }, relationships: { song: { data: null } } },
    ],
    included: [
      { type: 'Song', id: 's1', attributes: { title: 'Be Thou My Vision', author: 'Mary Byrne', ccli_number: 30639 } },
      { type: 'Arrangement', id: 'a1', attributes: { lyrics: 'Verse 1\n[D]Be Thou my vision' } },
    ],
  }, bible);
  assert.deepEqual(items.map((i) => i.kind), ['song', 'reading', 'slides', 'song']);
  assert.deepEqual([items[0].ccli, items[0].lyrics], ['30639', 'Verse 1\nBe Thou my vision']);
  assert.equal(citationOf(items[1].passage), 'John 3:16-17');
  assert.equal(items[2].text, 'Picnic next Sunday');
  assert.equal(items[3].lyrics, '');
});

test('song use counts a song once a day and exports for CCLI', () => {
  let list = [];
  for (const [title, day] of [['It Is Well', '2026-01-04'], ['it is well', '2026-01-04'], ['It Is Well', '2026-01-11'], ['Holy, "Holy"', '2026-01-11'], ['Old', '2025-01-01']]) {
    list = withUse(list, { title, author: 'X', ccli: '7' }, day);
  }
  assert.equal(list.length, 4);
  assert.deepEqual(useReport('2026-01-01', '2026-01-11', list).map((r) => r.dates.length), [2, 1]);
  assert.equal(useCsv('2026-01-01', '2026-12-31', list), 'Title,Author,CCLI Song Number,Times Used,Dates\nIt Is Well,X,7,2,2026-01-04 2026-01-11\n"Holy, ""Holy""",X,7,1,2026-01-11\n');
});

test('two languages stay together when a verse is split', () => {
  const slides = songToSlides({ lyrics: 'Verse 1\na\nb\nc\nd\n//\nw\nx\ny\nz' }, 2);
  assert.deepEqual(slides.map((s) => s.text), ['a\nb\n//\nw\nx', 'c\nd\n//\ny\nz']);
  assert.deepEqual(splitLanguages('a\n // \nb'), { first: 'a', second: 'b' });
  assert.equal(plainText('a\n//\nb'), 'a\nb');
  assert.equal(plainText('http://x'), 'http://x');
  assert.equal(plainText(undefined), '');
});

test('countdowns: a length of time, and to a clock time', () => {
  assert.equal(countdownLeft({ text: 'x' }), null);
  assert.equal(countdownLeft({ countdown: 60 }), 60000);
  assert.equal(countdownLeft({ countdown: 60 }, 1000, 31000), 30000);
  assert.equal(countdownLeft({ countdown: 60 }, 1000, 999000), 0);
  const at = (d, h, m) => new Date(2026, 0, d, h, m).getTime();
  assert.equal(countdownLeft({ countdownTo: 600 }, 0, at(4, 9, 45)), 15 * 60000);
  assert.equal(countdownLeft({ countdownTo: 600 }, 0, at(4, 10, 20)), 0);
  assert.equal(countdownLeft({ countdownTo: 600 }, 0, at(3, 20, 0)), 14 * 3600000); // Saturday evening
  assert.equal(countdownLeft({ countdownTo: 15 }, 0, at(3, 23, 50)), 25 * 60000);
});

test('timing travels in a service file', async () => {
  const schedule = [
    { id: 'a', type: 'countdown', toMinute: 600, text: 'Soon' },
    { id: 'b', type: 'text', title: 'News', slides: ['1', '2'], autoAdvance: 8 },
    { id: 'c', type: 'countdown', minutes: 5, text: 'Soon' },
  ];
  const doc = await serviceToInterchange(schedule, []);
  assert.equal(doc.items[0].title, 'Countdown to 10:00');
  const back = (await serviceFromInterchange(doc, [])).schedule;
  assert.deepEqual(back.map(({ id, ...x }) => x), schedule.map(({ id, ...x }) => x));
});
