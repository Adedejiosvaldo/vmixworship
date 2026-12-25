// Bible references and quotes in speech: "John chapter three verse sixteen", "first
// Corinthians thirteen four to seven", "turn with me to Romans 8". Everything is checked
// against the real chapter and verse counts, so ordinary sentences don't produce
// references. A port of the Mac's SpokenScripture.swift, with the same tests. Pure module.
//
// `bible` below is { chapters(book) -> number, verses(book, chapter) -> number }.

/** [[book, chapter, verses]] -> what the parser needs. */
export function shapeFrom(rows) {
  const books = new Map();
  for (const [book, chapter, count] of rows) {
    if (!books.has(book)) books.set(book, []);
    books.get(book)[chapter] = count;
  }
  return { chapters: (b) => (books.get(b)?.length ?? 1) - 1, verses: (b, c) => books.get(b)?.[c] ?? 0 };
}

const NAMES = [
  ['genesis', 'Genesis'], ['exodus', 'Exodus'], ['leviticus', 'Leviticus'], ['numbers', 'Numbers'],
  ['deuteronomy', 'Deuteronomy'], ['joshua', 'Joshua'], ['judges', 'Judges'], ['ruth', 'Ruth'], ['ezra', 'Ezra'],
  ['nehemiah', 'Nehemiah'], ['esther', 'Esther'], ['job', 'Job'], ['psalm', 'Psalms'], ['psalms', 'Psalms'],
  ['proverbs', 'Proverbs'], ['proverb', 'Proverbs'], ['ecclesiastes', 'Ecclesiastes'], ['song of solomon', 'Song of Solomon'],
  ['song of songs', 'Song of Solomon'], ['songs of solomon', 'Song of Solomon'], ['isaiah', 'Isaiah'], ['jeremiah', 'Jeremiah'],
  ['lamentations', 'Lamentations'], ['ezekiel', 'Ezekiel'], ['daniel', 'Daniel'], ['hosea', 'Hosea'], ['joel', 'Joel'],
  ['amos', 'Amos'], ['obadiah', 'Obadiah'], ['jonah', 'Jonah'], ['micah', 'Micah'], ['nahum', 'Nahum'], ['habakkuk', 'Habakkuk'],
  ['zephaniah', 'Zephaniah'], ['haggai', 'Haggai'], ['zechariah', 'Zechariah'], ['malachi', 'Malachi'], ['matthew', 'Matthew'],
  ['mark', 'Mark'], ['luke', 'Luke'], ['john', 'John'], ['acts', 'Acts'], ['acts of the apostles', 'Acts'], ['romans', 'Romans'],
  ['galatians', 'Galatians'], ['ephesians', 'Ephesians'], ['philippians', 'Philippians'], ['colossians', 'Colossians'],
  ['titus', 'Titus'], ['philemon', 'Philemon'], ['hebrews', 'Hebrews'], ['james', 'James'], ['jude', 'Jude'],
  ['revelation', 'Revelation'], ['revelations', 'Revelation'], ['the revelation', 'Revelation'],
];
const NUMBERED = { samuel: 2, kings: 2, chronicles: 2, corinthians: 2, thessalonians: 2, timothy: 2, peter: 2, john: 3 };
const ORDINALS = [['first', '1st', '1', 'one', 'i'], ['second', '2nd', '2', 'two', 'ii'], ['third', '3rd', '3', 'three', 'iii']];

/** Longest first, so "first john" wins over "john". */
const BOOKS = (() => {
  const all = [...NAMES];
  for (const [name, count] of Object.entries(NUMBERED)) {
    const canonical = name[0].toUpperCase() + name.slice(1);
    for (let n = 1; n <= count; n++) {
      for (const word of ORDINALS[n - 1]) all.push([`${word} ${name}`, `${n} ${canonical}`]);
      all.push([`${ORDINALS[n - 1][0]} book of ${name}`, `${n} ${canonical}`]);
    }
  }
  return all.map(([words, book]) => ({ words: words.split(' '), book })).sort((a, b) => b.words.length - a.words.length);
})();

/** Book names that are also everyday words: they need "chapter", "book of" or a verse. */
const EVERYDAY = new Set(['job', 'mark', 'acts', 'numbers', 'james', 'john', 'ruth', 'jude', 'judges', 'amos', 'joel', 'luke', 'titus']);

const UNITS = Object.fromEntries([
  ...['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen',
    'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen'].map((w, i) => [w, i]),
  ['oh', 0],
  ...['first', 'second', 'third', 'fourth', 'fifth', 'sixth', 'seventh', 'eighth', 'ninth', 'tenth'].map((w, i) => [w, i + 1]),
]);
const TENS = { twenty: 20, thirty: 30, forty: 40, fifty: 50, sixty: 60, seventy: 70, eighty: 80, ninety: 90 };

/** Reads a number at `i`: [value, how many words it used], or null. */
export function numberAt(w, i) {
  if (i >= w.length) return null;
  if (/^\d+$/.test(w[i])) return [Number(w[i]), 1];
  let j = i;
  let total = 0;
  let used = false;
  const unit = (x) => (Object.hasOwn(UNITS, x) ? UNITS[x] : undefined);
  if ((w[j] === 'a' || w[j] === 'one') && w[j + 1] === 'hundred') { total = 100; j += 2; used = true; }
  else if (unit(w[j]) > 0 && unit(w[j]) < 10 && w[j + 1] === 'hundred') { total = unit(w[j]) * 100; j += 2; used = true; }
  if (used && w[j] === 'and') j++;
  if (Object.hasOwn(TENS, w[j])) {
    total += TENS[w[j]];
    j++;
    used = true;
    if (unit(w[j]) > 0 && unit(w[j]) < 10) { total += unit(w[j]); j++; }
  } else if (unit(w[j]) !== undefined && !(used && unit(w[j]) === 0)) {
    total += unit(w[j]);
    j++;
    used = true;
  }
  if (!used) return null;
  if (j > i && w[j - 1] === 'and') j--; // "a hundred and" with nothing after
  return [total, j - i];
}

/** Lower case, "3:16" as "3 : 16", hyphens and punctuation as spaces. */
export function speechWords(text) {
  return String(text).toLowerCase()
    .replace(/–/g, ' to ').replace(/—/g, ' ')
    .replace(/(\d)\s*-\s*(\d)/g, '$1 to $2')
    .replace(/(\d)\s*:\s*(\d)/g, '$1 : $2')
    .replace(/-/g, ' ')
    .replace(/[^a-z0-9: ]/g, ' ')
    .split(' ').filter(Boolean);
}

/** Every reference in the text, in order: { book, chapter, start, end } (start null for a whole chapter). */
export function spokenReferences(text, bible) {
  const w = speechWords(text);
  const found = [];
  let i = 0;
  while (i < w.length) {
    const r = referenceAt(w, i, bible);
    if (r) {
      found.push(r.passage);
      i += r.used;
    } else i++;
  }
  return found;
}

function referenceAt(w, at, bible) {
  let i = at;
  let introduced = false;
  if (w[i] === 'the' && w[i + 1] === 'book' && w[i + 2] === 'of') { i += 3; introduced = true; }
  else if (w[i] === 'book' && w[i + 1] === 'of') { i += 2; introduced = true; }
  const name = BOOKS.find((b) => b.words.every((x, k) => w[i + k] === x));
  if (!name) return null;
  i += name.words.length;
  const maxChapter = bible.chapters(name.book);
  if (!(maxChapter > 0)) return null;

  let saidChapter = false;
  if (w[i] === 'chapter') { i++; saidChapter = true; }
  let chapter = 1;
  // Books with one chapter: "Jude verse three".
  if (!(maxChapter === 1 && (w[i] === 'verse' || w[i] === 'verses'))) {
    const n = numberAt(w, i);
    if (!n || n[0] < 1) return null;
    [chapter] = n;
    i += n[1];
  }
  if (EVERYDAY.has(name.words.join(' ')) && !saidChapter && !introduced) {
    // "John 3 16" is fine; "James 3" on its own could be anything.
    if (![':', 'verse', 'verses'].includes(w[i]) && !numberAt(w, i)) return null;
  }
  if (chapter > maxChapter) {
    // "Jude 3" means verse 3 of the only chapter.
    if (maxChapter === 1 && chapter <= bible.verses(name.book, 1)) {
      return { passage: { book: name.book, chapter: 1, start: chapter, end: null }, used: i - at };
    }
    return null;
  }
  const verseCount = bible.verses(name.book, chapter);
  const passage = { book: name.book, chapter, start: null, end: null };
  let j = i;
  if ([':', 'verse', 'verses', 'and'].includes(w[j])) j++;
  if (w[j] === 'verse' || w[j] === 'verses') j++;
  const v = numberAt(w, j);
  if (v && v[0] >= 1 && v[0] <= verseCount) {
    [passage.start] = v;
    j += v[1];
    if (['to', 'through', 'thru', 'till', 'until'].includes(w[j]) || (w[j] === 'and' && numberAt(w, j + 1))) {
      let k = j + 1;
      if (w[k] === 'verse') k++;
      const e = numberAt(w, k);
      if (e && e[0] > v[0] && e[0] <= verseCount) {
        [passage.end] = e;
        j = k + e[1];
      }
    }
    i = j;
  }
  return { passage, used: i - at };
}

export function citationOf({ book, chapter, start, end }) {
  if (!start) return `${book} ${chapter}`;
  return end && end !== start ? `${book} ${chapter}:${start}-${end}` : `${book} ${chapter}:${start}`;
}

// ------------------------------------------------------------------ quotes

function runs(text) {
  const w = speechWords(text).filter((x) => x !== ':');
  return w.slice(2).map((x, i) => `${w[i]} ${w[i + 1]} ${x}`);
}

/**
 * Recognises a verse from its words, without the reference: "for God so loved the world
 * that he gave his only begotten son". Built once, from three-word runs.
 */
export class QuoteIndex {
  /** @param {{ book: string, chapter: number, verse: number, text: string }[]} verses */
  constructor(verses) {
    this.entries = [];
    this.index = new Map();
    verses.forEach((v, n) => {
      const r = runs(v.text);
      this.entries.push({ book: v.book, chapter: v.chapter, verse: v.verse, runs: r.length });
      for (const run of new Set(r)) {
        const list = this.index.get(run);
        if (list) list.push(n);
        else this.index.set(run, [n]);
      }
    });
    // Runs found in dozens of verses ("and it came", "the lord said") say nothing.
    for (const [run, list] of this.index) if (list.length > 40) this.index.delete(run);
  }

  /** The verse being quoted, if one stands out clearly. */
  match(speech) {
    const votes = new Map();
    for (const run of new Set(runs(speech))) for (const n of this.index.get(run) || []) votes.set(n, (votes.get(n) || 0) + 1);
    const ranked = [...votes].sort((a, b) => b[1] - a[1]);
    if (!ranked.length || ranked[0][1] < 4) return null;
    const [n, count] = ranked[0];
    const e = this.entries[n];
    if (count < e.runs * 0.4 && count < 8) return null;
    if (ranked.length > 1 && ranked[1][1] > count * 0.8) {
      // Two equally likely (a parallel passage): only if they're neighbours.
      const o = this.entries[ranked[1][0]];
      if (o.book !== e.book || o.chapter !== e.chapter || Math.abs(o.verse - e.verse) > 1) return null;
    }
    return { book: e.book, chapter: e.chapter, start: e.verse, end: null };
  }
}
