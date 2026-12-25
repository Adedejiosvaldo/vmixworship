// Which songs went live and when, for the church's CCLI copy report (Mac SongUsageLog).
// A song counts once a day, however often its slides change. Pure apart from storage.
import { loadData, saveData } from './bridge.js';

let entries = []; // [{ date: 'YYYY-MM-DD', title, author, ccli }]

export const localDay = (d = new Date()) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;

export async function loadSongUse() {
  entries = await loadData('song-use', []);
  if (!Array.isArray(entries)) entries = [];
}

/** Adds today's use unless it's there already. Returns the new list. */
export function withUse(list, song, day = localDay()) {
  const ccli = String(song.ccli || '');
  const same = (e) => e.date === day && e.ccli === ccli && e.title.toLowerCase() === song.title.toLowerCase();
  return list.some(same) ? list : [...list, { date: day, title: song.title, author: song.author || '', ccli }];
}

export function recordSongUse(song) {
  const next = withUse(entries, song);
  if (next === entries) return;
  entries = next;
  saveData('song-use', entries);
}

/** Songs used from one day to another (both included), most used first. */
export function useReport(from, to, list = entries) {
  const by = new Map();
  for (const e of list) {
    if (e.date < from || e.date > to) continue;
    const key = `${e.title.toLowerCase()}|${e.ccli}`;
    if (!by.has(key)) by.set(key, { title: e.title, author: e.author, ccli: e.ccli, dates: [] });
    by.get(key).dates.push(e.date);
  }
  return [...by.values()].map((r) => ({ ...r, dates: r.dates.sort() })).sort((a, b) => b.dates.length - a.dates.length || a.title.localeCompare(b.title));
}

export function useCsv(from, to, list = entries) {
  const cell = (v) => (/[",\n]/.test(v) ? `"${v.replace(/"/g, '""')}"` : v);
  const rows = useReport(from, to, list).map((r) => [r.title, r.author, r.ccli, String(r.dates.length), r.dates.join(' ')]);
  return `${[['Title', 'Author', 'CCLI Song Number', 'Times Used', 'Dates'], ...rows].map((r) => r.map(cell).join(',')).join('\n')}\n`;
}
