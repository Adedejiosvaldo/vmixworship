// A Planning Center plan as the order of service (Mac PlanningCenter.swift).
import { invoke } from './bridge.js';
import { bibleShape, readChapter } from './bibles.js';
import { getSongs, setSchedule, upsertSong } from './present.js';
import { planItems } from './song-sources.js';
import { uid } from './songs.js';
import { citationOf } from './spoken.js';
import { settings } from './store.js';

export const planningReady = () => Boolean(settings.planningId?.trim() && settings.planningSecret?.trim());

async function get(path) {
  return invoke('planning_get', { path, appId: settings.planningId, secret: settings.planningSecret });
}

export async function serviceTypes() {
  return (await get('service_types?per_page=100')).data.map((r) => ({ id: r.id, name: r.attributes?.name || 'Service' }));
}

export async function plansFor(type) {
  return (await get(`service_types/${type}/plans?filter=future&order=sort_date&per_page=12`)).data
    .map((r) => ({ id: r.id, title: r.attributes?.title || 'Untitled plan', dates: r.attributes?.dates || '' }));
}

/** Loads a plan. Returns how many items it added. */
export async function loadPlan(type, plan, { append }) {
  const json = await get(`service_types/${type}/plans/${plan.id}/items?include=song,arrangement&per_page=100`);
  const entries = [];
  for (const item of planItems(json, await bibleShape())) {
    const entry = await entryFor(item);
    if (entry) entries.push({ id: uid(), ...entry });
  }
  if (!entries.length) throw new Error('That plan has nothing AetherCast can show yet.');
  setSchedule(entries, { append, title: plan.title });
  return entries.length;
}

async function entryFor(item) {
  if (item.kind === 'song') {
    // The library's copy if there is one, then the plan's lyrics, then a slide that says what's missing.
    const plain = (x) => String(x || '').trim().toLowerCase();
    const known = getSongs().find((s) => plain(s.title) === plain(item.title) && plain(s.author) === plain(item.author))
      || getSongs().find((s) => item.ccli && s.ccli === item.ccli);
    if (known) return { type: 'song', songId: known.id };
    const lyrics = item.lyrics.trim() && await invoke('lyrics_tidy', { text: item.lyrics });
    if (lyrics) return { type: 'song', songId: upsertSong({ title: item.title, author: item.author, ccli: item.ccli, key: '', lyrics }).id };
    return { type: 'text', title: item.title, slides: [`${item.title}\n(Add the lyrics in Songs)`] };
  }
  if (item.kind === 'reading') {
    const p = item.passage;
    const { verses } = await readChapter('KJV', p.book, p.chapter);
    const chosen = p.start ? verses.filter((v) => v.verse >= p.start && v.verse <= (p.end || p.start)) : verses;
    if (chosen.length) return { type: 'scripture', ref: citationOf(p), translation: 'KJV', verses: chosen };
  }
  return { type: 'text', title: item.title, slides: [item.text || item.title] };
}
