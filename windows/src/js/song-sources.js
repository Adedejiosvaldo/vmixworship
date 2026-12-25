// Turning what other services send into songs and service items. Pure module (no DOM):
// the Mac's OnlineSongResult and PlanningCenter do the same.
import { spokenReferences } from './spoken.js';

/** LRCLIB records -> [{ id, title, artist, album, lyrics }]; the same recording on several albums once. */
export function onlineResults(records) {
  const seen = new Set();
  return (records || []).filter((r) => {
    if (r.instrumental || !r.plainLyrics) return false;
    const key = `${r.trackName}|${r.artistName}`.toLowerCase();
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  }).map((r) => ({ id: r.id, title: r.trackName, artist: r.artistName || '', album: r.albumName || '', lyrics: r.plainLyrics }));
}

/** Blank lines split the parts; a part that repeats is the chorus. */
export function songFromOnline(r) {
  const parts = r.lyrics.replace(/\r\n/g, '\n').split(/\n\s*\n/).map((p) => p.trim()).filter(Boolean);
  let verse = 0;
  const lyrics = parts.map((p) => (parts.filter((x) => x === p).length > 1 ? `Chorus\n${p}` : `Verse ${++verse}\n${p}`)).join('\n\n');
  return { title: r.title, author: r.artist, key: '', ccli: '', lyrics };
}

const related = (record, name) => record.relationships?.[name]?.data?.id;

/** "Scripture: John 3:16-21", "Reading - Psalm 23", or a reference in the description. */
export function planReading(title, description, bible) {
  for (const text of [title, title.split(/[:\-–—]/).slice(1).join(':'), description || '']) {
    const found = spokenReferences(text, bible)[0];
    if (found) return found;
  }
  return null;
}

/**
 * A Planning Center plan's items as { kind: 'song' | 'reading' | 'slides', … } in order.
 * Headers are left out. `bible` checks references (spoken.js).
 */
export function planItems(json, bible) {
  const included = (type) => new Map((json.included || []).filter((r) => r.type === type).map((r) => [r.id, r.attributes || {}]));
  const songs = included('Song');
  const arrangements = included('Arrangement');
  const out = [];
  for (const item of json.data || []) {
    const a = item.attributes || {};
    const title = (a.title || '').trim();
    if (a.item_type === 'header') continue;
    if (a.item_type === 'song') {
      const info = songs.get(related(item, 'song')) || {};
      const lyrics = String(arrangements.get(related(item, 'arrangement'))?.lyrics || '').replace(/\[[^\]]*\]/g, '');
      out.push({ kind: 'song', title: info.title || title, author: info.author || '', ccli: String(info.ccli_number ?? ''), lyrics });
      continue;
    }
    const passage = planReading(title, a.description, bible);
    if (passage) out.push({ kind: 'reading', title, passage });
    else if (title) out.push({ kind: 'slides', title, text: (a.description || '').trim() || title });
  }
  return out;
}
