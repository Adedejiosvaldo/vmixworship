import { test } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { fileURLToPath } from 'node:url';
import { QuoteIndex, citationOf, shapeFrom, spokenReferences, spokenTranslation } from '../src/js/spoken.js';
import { VerseFinder, captionText, mayGoLive } from '../src/js/verse-finder.js';

const db = new DatabaseSync(fileURLToPath(new URL('../../Sources/AetherCast/Resources/bible.sqlite', import.meta.url)), { readOnly: true });
const kjv = db.prepare("SELECT b.name AS book, v.chapter, v.verse, v.text FROM verses v JOIN books b ON b.id = v.book_id WHERE v.translation = 'KJV' ORDER BY v.id").all();
const counts = new Map();
for (const v of kjv) counts.set(`${v.book}|${v.chapter}`, Math.max(counts.get(`${v.book}|${v.chapter}`) || 0, v.verse));
const bible = shapeFrom([...counts].map(([k, n]) => [k.split('|')[0], Number(k.split('|')[1]), n]));
const index = new QuoteIndex(kjv);
const finder = () => new VerseFinder(bible, async (t) => index.match(t));
const found = (f) => f.suggestions.map((s) => s.citation);

test('a phrase that grows gives one suggestion, which becomes more precise', async () => {
  const f = finder();
  for (const [text, want] of [['turn with me to John chapter 3', 'John 3'], ['turn with me to John chapter 3 verse 1', 'John 3:1'],
    ['turn with me to John chapter 3 verse 16', 'John 3:16'], ['turn with me to John chapter 3 verse 16 for God so loved', 'John 3:16']]) {
    await f.heard({ text, done: false }, 1000);
    assert.deepEqual(found(f), [want]);
  }
});

test('the engine’s real output for a sermon', async () => {
  // As heard from src-tauri/src/listen.rs, half-heard numbers included.
  const f = finder();
  let now = 0;
  for (const [text, done] of [['Good morning church.', false], ['Good morning church. Turn with me to Romans chapter 8, verse 28.', true],
    ['And we will also read from 1 Corinthians 3,', false], ['And we will also read from 1 Corinthians 13 verses', false], ['And we will also read from 1 Corinthians 13 verses 4 to 7.', true],
    ['For God so loved the world that He gave His only begotten Son.', false], ['For God so loved the world that He gave His only begotten Son that whosoever belief in Him should not perish.', true],
    ['That was John 3, 16.', false], ['That was John 3.16. Now, Psalm 100.', false], ['That was John 3.16. Now, Psalm 119, verse 100.', false], ['That was John 3, 16. Now, Psalm 119, verse 105.', true]]) {
    await f.heard({ text, done }, now += 2000);
  }
  assert.deepEqual(found(f), ['Psalms 119:105', 'John 3:16', '1 Corinthians 13:4-7', 'Romans 8:28']);
  assert.equal(f.suggestions[1].quoted, true, 'the words came before the reference');
});

test('a reference said across a pause', async () => {
  const f = finder();
  await f.heard({ text: 'Let us open to Isaiah chapter 40.', done: true }, 0);
  await f.heard({ text: 'Verse 31.', done: true }, 5000);
  assert.deepEqual(found(f), ['Isaiah 40:31']);
});

test('not again within 90 seconds, and different verses in one phrase stay', async () => {
  const f = finder();
  await f.heard({ text: 'Romans 8 28', done: true }, 0);
  await f.heard({ text: 'as that says, and Psalm 23', done: true }, 20000);
  assert.deepEqual(found(f), ['Psalms 23', 'Romans 8:28']);
  await f.heard({ text: 'again Romans 8 28', done: true }, 40000);
  assert.equal(f.suggestions.length, 2);
  await f.heard({ text: 'one more time Romans 8 28', done: true }, 140000);
  assert.deepEqual(found(f), ['Romans 8:28', 'Psalms 23', 'Romans 8:28']);
  await f.heard({ text: 'Romans 12 1 and then Romans 12 9', done: true }, 150000);
  assert.equal(found(f)[0], 'Romans 12:9');
  f.dismiss(f.suggestions[0].id);
  assert.equal(found(f)[0], 'Romans 8:28');
});

test('captions show the last two lines', () => {
  const lines = captionText('and so brothers and sisters we come to the end of the reading and we pray together now'.split(' ')).split('\n');
  assert.equal(lines.length, 2);
  assert.ok(lines.every((l) => l.length <= 42) && lines[1].endsWith('pray together now'));
  assert.equal(captionText(['Amen.']), 'Amen.');
});

test('follow-ups belong to the last passage', () => {
  const after = (text, context) => spokenReferences(text, bible, context).map(citationOf);
  const james = { book: 'James', chapter: 4 };
  assert.deepEqual(after('look at verse 10', james), ['James 4:10']);
  assert.deepEqual(after('verses four to seven', james), ['James 4:4-7']);
  assert.deepEqual(after('now chapter 5 verse 16', james), ['James 5:16']);
  assert.deepEqual(after('James 4 7 and then verse 10', null), ['James 4:7', 'James 4:10']);
  assert.deepEqual(after('look at verse 10', null), []);
  assert.deepEqual(after('verse 99', james), []);
  assert.deepEqual(after('let us sing verse two of the hymn', james), []);
});

test('a book whose number was cut off is not another book', async () => {
  const f = finder();
  const rest = Array.from({ length: 30 }, () => 'amen').join(' ');
  for (let n = 0; n <= 30; n++) await f.heard({ text: `first John 3 16 ${rest.split(' ').slice(0, n).join(' ')}`, done: false }, n * 300);
  assert.deepEqual(found(f), ['1 John 3:16']);
});

test('asking for a translation', () => {
  const have = [{ code: 'KJV' }, { code: 'ASV' }, { code: 'WEB' }, { code: 'YLT' }, { code: 'NLT', name: 'New Living Translation' }];
  const asked = (t) => spokenTranslation(t, have);
  assert.equal(asked('read that in the ASV'), 'ASV');
  assert.equal(asked('read that in N L T please'), 'NLT');
  assert.equal(asked('what does it say in the New Living Translation'), 'NLT');
  assert.equal(asked('in the King James version, and now from the American Standard'), 'ASV');
  assert.equal(asked('Young’s Literal'), null);
  assert.equal(asked('in Young’s Literal Translation'), 'YLT');
  for (const no of ['caught in the web of sin', 'King James was a king', 'in the NIV']) assert.equal(asked(no), null, no);
});

test('the passage being talked about', async () => {
  const f = finder();
  const asked = [];
  f.translations = () => [{ code: 'ASV' }];
  f.onTranslation = (c) => asked.push(c);
  const at = [];
  let now = 0;
  for (const text of ['Romans 8 28', 'so in Romans chapter 8 we see', 'and Psalm 23', 'verse 4', 'read that in the ASV', 'and again', 'now back to Romans 8 28']) {
    f.said = [];
    await f.heard({ text, done: true }, now += 10000);
    at.push(citationOf(f.latest));
  }
  assert.deepEqual(at, ['Romans 8:28', 'Romans 8:28', 'Psalms 23', 'Psalms 23:4', 'Psalms 23:4', 'Psalms 23:4', 'Romans 8:28']);
  assert.deepEqual(asked, ['ASV']);
  f.said = [];
  f.latest = null;
  await f.heard({ text: 'for God so loved the world that he gave his only begotten son', done: true }, now += 10000);
  assert.equal(citationOf(f.latest), 'John 3:16');
  assert.equal(mayGoLive(f.latest), false, 'a quote is a guess');
  await f.heard({ text: 'that is John 3 16', done: true }, now += 5000);
  assert.equal(mayGoLive(f.latest), true, 'now it has been named');
  assert.equal(mayGoLive({ book: 'Romans', chapter: 8, start: null }), false);
});
