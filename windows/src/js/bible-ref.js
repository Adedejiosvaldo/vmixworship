// Scripture reference parser: "John 3:16", "Jn 3:16-18", "Psalm 23", "1 Cor 13 4-7".
// Pure module (no DOM) so it can be unit-tested with `node --test`.
import { BOOK_ALIASES } from './book-aliases.js';

export const CANONICAL_BOOKS = [
  'Genesis', 'Exodus', 'Leviticus', 'Numbers', 'Deuteronomy', 'Joshua', 'Judges', 'Ruth',
  '1 Samuel', '2 Samuel', '1 Kings', '2 Kings', '1 Chronicles', '2 Chronicles', 'Ezra',
  'Nehemiah', 'Esther', 'Job', 'Psalms', 'Proverbs', 'Ecclesiastes', 'Song of Solomon',
  'Isaiah', 'Jeremiah', 'Lamentations', 'Ezekiel', 'Daniel', 'Hosea', 'Joel', 'Amos',
  'Obadiah', 'Jonah', 'Micah', 'Nahum', 'Habakkuk', 'Zephaniah', 'Haggai', 'Zechariah',
  'Malachi', 'Matthew', 'Mark', 'Luke', 'John', 'Acts', 'Romans', '1 Corinthians',
  '2 Corinthians', 'Galatians', 'Ephesians', 'Philippians', 'Colossians', '1 Thessalonians',
  '2 Thessalonians', '1 Timothy', '2 Timothy', 'Titus', 'Philemon', 'Hebrews', 'James',
  '1 Peter', '2 Peter', '1 John', '2 John', '3 John', 'Jude', 'Revelation',
];

/** Resolve "gen", "1cor", "matth" etc. to a canonical book name, or null. */
export function resolveBook(raw, books = CANONICAL_BOOKS) {
  const cleaned = String(raw).trim().toLowerCase().replace(/\s+/g, ' ')
    .replace(/^(iii|ii|i)\s+/, (m) => ({ 'i ': '1 ', 'ii ': '2 ', 'iii ': '3 ' })[m]);
  if (!cleaned) return null;
  const stripped = cleaned.replace(/ /g, '');
  if (BOOK_ALIASES[cleaned]) return BOOK_ALIASES[cleaned];
  if (BOOK_ALIASES[stripped]) return BOOK_ALIASES[stripped];
  const lower = books.map((b) => [b, b.toLowerCase(), b.toLowerCase().replace(/ /g, '')]);
  for (const [b, l, s] of lower) if (l === cleaned || s === stripped) return b;
  for (const [b, l] of lower) if (l.startsWith(cleaned)) return b;
  for (const [b, , s] of lower) if (s.startsWith(stripped)) return b;
  const alias = Object.keys(BOOK_ALIASES)
    .filter((k) => k.startsWith(cleaned) || k.startsWith(stripped))
    .sort((a, b) => a.length - b.length)[0];
  return alias ? BOOK_ALIASES[alias] : null;
}

/**
 * Parse a reference. Returns { book, chapter, start, end } or null.
 * A chapter on its own ("Psalm 23") returns the whole chapter (end = 999).
 */
export function parseReference(input, books = CANONICAL_BOOKS) {
  const text = String(input).trim().replace(/[–—]/g, '-').replace(/\s+/g, ' ');
  const m = text.match(/^((?:[1-3]|i{1,3})?\s*[a-z][a-z ]*?)\s*(\d+)(?:\s*[:. ]\s*(\d+)(?:\s*-\s*(\d+))?)?$/i);
  if (!m) return null;
  const book = resolveBook(m[1], books);
  if (!book) return null;
  const chapter = Number(m[2]);
  if (!chapter) return null;
  let start = 1;
  let end = 999;
  if (m[3]) {
    start = Number(m[3]);
    end = m[4] ? Math.max(Number(m[4]), start) : start;
  }
  return { book, chapter, start, end };
}

export function formatReference({ book, chapter, start, end }, verses) {
  if (end >= 999 && verses?.length) end = verses[verses.length - 1].verse;
  if (end >= 999) return `${book} ${chapter}`;
  return start === end ? `${book} ${chapter}:${start}` : `${book} ${chapter}:${start}-${end}`;
}
