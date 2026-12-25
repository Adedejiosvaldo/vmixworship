// Converts between the Windows app's own data and the shared file format
// read by both the Mac and Windows apps (see docs/FORMAT.md).
// Pure module (no DOM) apart from the optional media callbacks.
import { isUuid, parseLyrics, songId, uid } from './songs.js';

export const SECTION_TYPES = ['Verse', 'Chorus', 'Pre-Chorus', 'Bridge', 'Tag', 'Intro', 'Outro'];

const time = (iso) => (iso ? Date.parse(iso) || 0 : 0);
export const nowIso = () => new Date().toISOString();

/** 600 -> "10:00" (minutes after midnight). */
export const clockTime = (m) => `${Math.floor(m / 60)}:${String(m % 60).padStart(2, '0')}`;

// ------------------------------------------------------------------ songs

/** "Verse 2" -> { type: 'Verse', number: 2 }, "Chorus" -> { type: 'Chorus', number: 0 } */
export function labelToSection(label) {
  const m = String(label).trim().match(/^(.*?)(?:\s+(\d+))?$/);
  const word = (m?.[1] || 'Verse').toLowerCase();
  const type = SECTION_TYPES.find((t) => t.toLowerCase() === word)
    || (word.startsWith('pre') ? 'Pre-Chorus' : word.replace(/^./, (c) => c.toUpperCase()));
  return { type, number: m?.[2] ? Number(m[2]) : 0 };
}

export function sectionLabel(section) {
  const type = section.type || 'Verse';
  return section.number > 0 ? `${type} ${section.number}` : type;
}

/** Windows song ({ lyrics: text }) -> shared Song ({ sections: [...] }). */
export function songToInterchange(song) {
  return {
    id: song.id,
    title: song.title || '',
    author: song.author || '',
    key: song.key || '',
    tempo: Number(song.tempo) || 0,
    ccli: song.ccli || '',
    sections: parseLyrics(song.lyrics || '').map((s) => ({ ...labelToSection(s.label), lyrics: s.lines.join('\n') })),
    updatedAt: song.updatedAt || undefined,
  };
}

/** Shared Song -> Windows song. */
export function songFromInterchange(s) {
  const sections = Array.isArray(s.sections) ? s.sections : [];
  return {
    id: isUuid(s.id) ? String(s.id).toUpperCase() : String(s.id || songId()),
    title: String(s.title || 'Untitled'),
    author: String(s.author || ''),
    key: String(s.key || ''),
    tempo: Number(s.tempo) || 0,
    ccli: String(s.ccli || ''),
    lyrics: sections
      .filter((sec) => String(sec.lyrics || '').trim())
      .map((sec) => `${sectionLabel(sec)}\n${String(sec.lyrics).trim()}`)
      .join('\n\n'),
    updatedAt: s.updatedAt || undefined,
  };
}

function sameSong(a, b) {
  const norm = (x) => String(x || '').trim().toLowerCase();
  return norm(a.title) === norm(b.title) && norm(a.author) === norm(b.author);
}

// ------------------------------------------------------------------ library

export function libraryToInterchange(songs, deleted = []) {
  return {
    format: 'aethercast.library',
    version: 1,
    updatedAt: nowIso(),
    songs: songs.map(songToInterchange),
    deleted,
  };
}

export function libraryFromInterchange(doc) {
  if (!doc || doc.format !== 'aethercast.library') throw new Error('This is not an AetherCast library file.');
  return {
    songs: (doc.songs || []).map(songFromInterchange),
    deleted: (doc.deleted || []).filter((d) => d && d.id && d.at),
  };
}

/**
 * Merge two libraries ({ songs, deleted }). Newer `updatedAt` wins per song;
 * a deletion removes a song unless the song was edited after it.
 */
export function mergeLibraries(a, b) {
  const tomb = new Map();
  for (const d of [...(a.deleted || []), ...(b.deleted || [])]) {
    if (!tomb.has(d.id) || time(d.at) > time(tomb.get(d.id))) tomb.set(d.id, d.at);
  }
  const byId = new Map();
  for (const song of [...(a.songs || []), ...(b.songs || [])]) {
    const cur = byId.get(song.id);
    if (!cur || time(song.updatedAt) > time(cur.updatedAt)) byId.set(song.id, song);
  }
  const songs = [...byId.values()]
    .filter((s) => !tomb.has(s.id) || time(s.updatedAt) > time(tomb.get(s.id)))
    .sort((x, y) => x.title.localeCompare(y.title));
  // Forget deletions after 90 days so the file doesn't grow forever.
  const cutoff = Date.now() - 90 * 86400000;
  const deleted = [...tomb].filter(([, at]) => time(at) > cutoff).map(([id, at]) => ({ id, at }));
  return { songs, deleted };
}

/** True when two song lists differ in content (ignores order). */
export function songsDiffer(a, b) {
  if (a.length !== b.length) return true;
  const key = (s) => JSON.stringify([s.id, s.title, s.author, s.key, s.ccli, s.lyrics, s.updatedAt || '']);
  const set = new Set(a.map(key));
  return b.some((s) => !set.has(key(s)));
}

// ------------------------------------------------------------------ services

/**
 * Windows schedule -> shared service file.
 * @param {object[]} schedule  entries from the Service list
 * @param {object[]} songs     the song library
 * @param {(name: string) => Promise<string>} mediaToDataUrl  loads a stored slide image
 */
export async function serviceToInterchange(schedule, songs, { title, date, createdBy, mediaToDataUrl } = {}) {
  const items = [];
  for (const entry of schedule) {
    if (entry.type === 'song') {
      const song = songs.find((s) => s.id === entry.songId);
      if (song) items.push({ type: 'song', title: song.title, song: songToInterchange(song) });
    } else if (entry.type === 'scripture') {
      items.push({
        type: 'scripture',
        title: entry.ref,
        translation: entry.translation,
        ...(entry.copyright && { copyright: entry.copyright }),
        verses: (entry.verses || []).map(({ book, chapter, verse, text }) => ({ book, chapter, verse, text })),
      });
    } else if (entry.type === 'text') {
      items.push({
        type: 'slides',
        title: entry.title,
        slides: entry.slides.map((text, i) => ({ label: `Slide ${i + 1}`, text })),
        ...(entry.autoAdvance && { autoAdvanceSeconds: entry.autoAdvance }),
      });
    } else if (entry.type === 'countdown' && entry.toMinute != null) {
      items.push({
        type: 'slides',
        title: entry.title || `Countdown to ${clockTime(entry.toMinute)}`,
        slides: [{ label: 'Countdown', text: entry.text ?? 'We’ll begin shortly', countdownToMinute: entry.toMinute }],
      });
    } else if (entry.type === 'countdown') {
      const seconds = Math.round((Number(entry.minutes) || 5) * 60);
      items.push({
        type: 'slides',
        title: entry.title || `${entry.minutes || 5} Minute Countdown`,
        slides: [{ label: 'Countdown', text: entry.text ?? 'We’ll begin shortly', countdownSeconds: seconds }],
      });
    } else if (entry.type === 'deck') {
      const slides = [];
      for (const s of entry.slides) {
        const slide = { label: s.label, text: s.text || '' };
        if (s.media && mediaToDataUrl) slide.image = await mediaToDataUrl(s.media);
        slides.push(slide);
      }
      items.push({ type: 'slides', title: entry.title, slides, ...(entry.autoAdvance && { autoAdvanceSeconds: entry.autoAdvance }) });
    }
  }
  return {
    format: 'aethercast.service',
    version: 1,
    title: title || 'Service',
    date: date || new Date().toISOString().slice(0, 10),
    createdBy: createdBy || 'AetherCast Studio (Windows)',
    items,
  };
}

/**
 * Shared service file -> { schedule, songs } for the Windows app.
 * Songs are matched against the library by id, then by title + author;
 * new songs are added and newer copies replace older ones.
 * @param {(dataUrl: string) => Promise<string>} saveImage  stores a slide image, returns its media name
 */
export async function serviceFromInterchange(doc, library, { saveImage } = {}) {
  if (!doc || doc.format !== 'aethercast.service') throw new Error('This is not an AetherCast service file.');
  const songs = [...library];
  const schedule = [];
  let added = 0;
  for (const item of doc.items || []) {
    if (item.type === 'song' && item.song) {
      const incoming = songFromInterchange(item.song);
      let idx = songs.findIndex((s) => s.id === incoming.id);
      if (idx < 0) idx = songs.findIndex((s) => sameSong(s, incoming));
      if (idx < 0) {
        songs.push(incoming);
        added++;
        schedule.push({ id: uid(), type: 'song', songId: incoming.id });
      } else {
        if (time(incoming.updatedAt) > time(songs[idx].updatedAt)) songs[idx] = { ...incoming, id: songs[idx].id };
        schedule.push({ id: uid(), type: 'song', songId: songs[idx].id });
      }
    } else if (item.type === 'scripture' && Array.isArray(item.verses) && item.verses.length) {
      schedule.push({ id: uid(), type: 'scripture', ref: item.title, translation: item.translation || '', verses: item.verses, ...(item.copyright && { copyright: item.copyright }) });
    } else if (item.type === 'slides' && Array.isArray(item.slides)) {
      const hasImages = item.slides.some((s) => s.image);
      const count = item.slides.length === 1 && !hasImages ? Number(item.slides[0].countdownSeconds) : 0;
      const toMinute = item.slides.length === 1 && !hasImages ? item.slides[0].countdownToMinute : null;
      const autoAdvance = Number(item.autoAdvanceSeconds) > 0 && { autoAdvance: Number(item.autoAdvanceSeconds) };
      if (Number.isInteger(toMinute) && toMinute >= 0 && toMinute < 1440) {
        schedule.push({
          id: uid(), type: 'countdown', toMinute, text: item.slides[0].text ?? '',
          ...(item.title && item.title !== `Countdown to ${clockTime(toMinute)}` ? { title: item.title } : {}),
        });
      } else if (count > 0) {
        schedule.push({
          id: uid(), type: 'countdown', minutes: count / 60, text: item.slides[0].text ?? '',
          ...(item.title && item.title !== `${count / 60} Minute Countdown` ? { title: item.title } : {}),
        });
      } else if (!hasImages) {
        schedule.push({ id: uid(), type: 'text', title: item.title || 'Slides', slides: item.slides.map((s) => s.text || ''), ...autoAdvance });
      } else {
        const slides = [];
        for (const [i, s] of item.slides.entries()) {
          const slide = { label: s.label || `Slide ${i + 1}`, text: s.text || '' };
          if (s.image && saveImage) slide.media = await saveImage(s.image);
          slides.push(slide);
        }
        schedule.push({ id: uid(), type: 'deck', title: item.title || 'Slides', slides, ...autoAdvance });
      }
    }
  }
  songs.sort((a, b) => a.title.localeCompare(b.title));
  return { schedule, songs, added, title: doc.title || 'Service' };
}
