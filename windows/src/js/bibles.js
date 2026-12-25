// Bibles beyond the bundled ones: files the church owns, or read online from
// API.Bible with its own key (src-tauri/src/bibles.rs; the Mac's BibleLibrary).
import { invoke } from './bridge.js';
import { shapeFrom } from './spoken.js';
import { settings } from './store.js';

/** [{ code, name, kind: 'file' | 'online', remoteId, copyright }] */
let added = [];

export async function loadAdded() {
  added = await invoke('bible_added').catch(() => []);
  return added;
}

export const addedBibles = () => added;
export const addedBible = (code) => added.find((b) => b.code === code) || null;

/** The line at the foot of a verse: an added translation carries the copyright its licence asks for. */
export function verseFooter(code, copyright) {
  return copyright ? `${code} · ${copyright}` : code;
}

/**
 * A whole chapter, as { verses, problem }. Online translations are fetched the
 * first time; `problem` says why when one can't be shown.
 */
export async function readChapter(translation, book, chapter) {
  const bible = addedBible(translation);
  try {
    if (bible?.kind !== 'online') {
      return { verses: await invoke('bible_passage', { translation, book, chapter, start: 1, end: 999 }), problem: '' };
    }
    const r = await invoke('bible_online_chapter', { key: settings.apiBibleKey || '', translation, book, chapter });
    if (r.copyright) bible.copyright = r.copyright;
    return { verses: r.verses, problem: r.verses.length ? '' : `${translation} has no words for ${book} ${chapter}.` };
  } catch (e) {
    return { verses: [], problem: String(e.message || e) };
  }
}

let shape;
/** The real chapter and verse counts, for finding references in speech and plans (spoken.js). */
export function bibleShape() {
  shape ??= invoke('bible_verse_counts').then(shapeFrom).catch((e) => { shape = null; throw e; });
  return shape;
}
