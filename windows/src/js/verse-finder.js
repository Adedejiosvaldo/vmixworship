// Turns what the microphone hears into suggested verses and captions (the Mac's
// VerseFinder.swift). What happens to a passage is up to settings.listenMode (present.js).
import { citationOf, spokenReferences, spokenTranslation } from './spoken.js';

/** The same passage isn't suggested twice within this time. */
const REPEAT_MS = 90000;
/** Captions clear this long after the last words. */
export const CAPTION_HOLD_MS = 4000;
const MOST = 6;
/** "Verse 10" on its own belongs to the last passage for this long. */
const CONTEXT_MS = 20 * 60000;

/** The last words, as at most two lines, filled from the newest word back so it's never a lone word. */
export function captionText(words, lineLength = 42) {
  const lines = [];
  let line = '';
  for (const word of [...words].reverse()) {
    if (line && line.length + word.length + 1 > lineLength) {
      lines.unshift(line);
      if (lines.length === 2) return lines.join('\n');
      line = '';
    }
    line = line ? `${word} ${line}` : word;
  }
  if (line) lines.unshift(line);
  return lines.join('\n');
}

/**
 * Only a verse that was named goes live by itself. A quote is a guess, and a whole chapter is
 * usually about to become a verse.
 */
export const mayGoLive = (passage) => Boolean(passage.start) && !passage.quoted;

export class VerseFinder {
  /**
   * @param bible  the real chapter and verse counts (spoken.js)
   * @param quote  (text) -> a promise of the verse being quoted, or null
   */
  constructor(bible, quote = async () => null) {
    this.bible = bible;
    this.quote = quote;
    this.suggestions = []; // newest first: { id, passage, citation, quoted, heard, at }
    this.latest = null; // the passage being talked about now, with `quoted` if only its words were said
    this.latestAt = -Infinity;
    this.translations = () => []; // [{ code, name }]
    this.onTranslation = () => {}; // "read that in the ASV": its code, once each time it's said
    this.translationHeard = null;
    this.said = []; // the last words of finished phrases
    this.caption = '';
    this.ids = 0;
  }

  /** `text` is the phrase so far; earlier words of it can change until it's `done`. */
  async heard({ text, done }, now = Date.now()) {
    const phrase = String(text || '').split(/\s+/).filter(Boolean);
    const words = [...this.said, ...phrase];
    if (done) {
      this.said = words.slice(-40);
      this.phrase = (this.phrase || 0) + 1;
    }
    if (!phrase.length) return;
    this.caption = captionText(words);
    const number = this.phrase - (done ? 1 : 0) || 0;
    const recent = words.slice(-24).join(' ');
    const code = spokenTranslation(words.slice(-12).join(' '), this.translations());
    if (code !== this.translationHeard) {
      this.translationHeard = code;
      if (code) this.onTranslation(code);
    }
    const context = now - this.latestAt < CONTEXT_MS ? this.latest : null;
    const passage = spokenReferences(words.slice(-28).join(' '), this.bible, context, words.length > 28 ? 4 : 0).at(-1);
    if (passage) this.suggest(passage, { heard: recent, now, number });
    else {
      const quoted = await this.quote(words.slice(-30).join(' '));
      if (quoted) this.suggest(quoted, { heard: recent, now, number, quoted: true });
    }
  }

  /** Going back to an earlier passage counts, though it isn't suggested again. */
  note(passage, quoted, now) {
    this.latestAt = now;
    const on = this.latest;
    if (on) {
      // "John chapter 3" while on John 3:16 doesn't lose the verse.
      if (!passage.start && on.book === passage.book && on.chapter === passage.chapter) return;
      // The reference said after its words is surer than the words were.
      if (citationOf(on) === citationOf(passage) && (!on.quoted || quoted)) return;
    }
    this.latest = { ...passage, quoted };
  }

  suggest(passage, { heard, now, number, quoted = false }) {
    this.note(passage, quoted, now);
    const citation = citationOf(passage);
    const next = { id: ++this.ids, passage, citation, quoted, heard, at: now, number };
    const latest = this.suggestions[0];
    // "John 3" becomes "John 3:16" a moment later, and a half-heard number is put right: replace it.
    if (latest && !latest.quoted && !quoted && latest.passage.book === passage.book && latest.citation !== citation) {
      const chapterOnly = !latest.passage.start && latest.passage.chapter === passage.chapter && now - latest.at < 12000;
      const grew = latest.number === number && isStartOf(latest.passage, passage);
      if (chapterOnly || grew) {
        this.suggestions = [{ ...next, at: latest.at }, ...this.suggestions.slice(1).filter((s) => s.citation !== citation)];
        return;
      }
    }
    if (this.suggestions.some((s) => s.citation === citation && now - s.at < REPEAT_MS)) return;
    this.suggestions = [next, ...this.suggestions].slice(0, MOST);
  }

  dismiss(id) {
    this.suggestions = this.suggestions.filter((s) => s.id !== id);
  }
}

/** Whether `b` is what `a` was becoming: "Psalm 100" → "Psalm 119:105", "3:1" → "3:16", "13:4" → "13:4-7". */
function isStartOf(a, b) {
  if (a.chapter !== b.chapter) return !a.start;
  return !a.end && (a.start === b.start || String(b.start || '').startsWith(String(a.start)) || a.start % 10 === 0);
}
