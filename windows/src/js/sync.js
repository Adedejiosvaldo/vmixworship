// Shared library folder: keeps the song library in a folder that OneDrive,
// iCloud Drive, Dropbox or a network share syncs between computers. The Mac
// app reads and writes the same file (docs/FORMAT.md).
import { invoke, isNative } from './bridge.js';
import { libraryFromInterchange, libraryToInterchange, mergeLibraries, songsDiffer } from './interchange.js';
import { getDeletedSongs, getSongs, onLibraryChanged, replaceLibrary } from './present.js';
import { saveSettings, settings } from './store.js';

export const LIBRARY_FILE = 'AetherCast Library.json';
let lastMtime = null;
let busy = false;
let again = false;
let status = '';
const listeners = new Set();

const sep = (folder) => (folder.includes('\\') ? '\\' : '/');
export const libraryFolder = () => settings.libraryFolder || '';
export const servicesFolder = () => (libraryFolder() ? `${libraryFolder()}${sep(libraryFolder())}Services` : null);
const libraryPath = () => `${libraryFolder()}${sep(libraryFolder())}${LIBRARY_FILE}`;

export function syncStatus() {
  return status;
}

export function onSyncStatus(fn) {
  listeners.add(fn);
}

function setStatus(text) {
  status = text;
  for (const fn of listeners) fn(text);
}

const deletedDiffer = (a, b) => JSON.stringify([...a].sort((x, y) => x.id.localeCompare(y.id)))
  !== JSON.stringify([...b].sort((x, y) => x.id.localeCompare(y.id)));

/** Merge the local library with the shared file, then update whichever side is behind. */
export async function syncNow() {
  if (!libraryFolder() || !isNative) return;
  if (busy) {
    again = true;
    return;
  }
  busy = true;
  try {
    const path = libraryPath();
    const mtime = await invoke('file_mtime', { path });
    let remote = { songs: [], deleted: [] };
    if (mtime != null) remote = libraryFromInterchange(JSON.parse(await invoke('file_read_text', { path })));
    const local = { songs: getSongs(), deleted: getDeletedSongs() };
    const merged = mergeLibraries(local, remote);
    if (songsDiffer(merged.songs, local.songs) || deletedDiffer(merged.deleted, local.deleted)) {
      replaceLibrary(merged.songs, merged.deleted);
    }
    if (mtime == null || songsDiffer(merged.songs, remote.songs) || deletedDiffer(merged.deleted, remote.deleted)) {
      const doc = libraryToInterchange(merged.songs, merged.deleted);
      await invoke('file_write_text', { path, text: JSON.stringify(doc, null, 2) });
    }
    lastMtime = await invoke('file_mtime', { path });
    setStatus(`Synced ${merged.songs.length} songs at ${new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })}`);
  } catch (e) {
    setStatus(`Couldn't sync: ${e.message || e}`);
  } finally {
    busy = false;
    if (again) {
      again = false;
      syncNow();
    }
  }
}

export async function chooseLibraryFolder() {
  const folder = await invoke('pick_folder', { title: 'Choose a shared folder (OneDrive, iCloud Drive, Dropbox…)' });
  if (!folder) return false;
  settings.libraryFolder = folder;
  saveSettings();
  lastMtime = null;
  await syncNow();
  return true;
}

export function stopSharing() {
  settings.libraryFolder = '';
  saveSettings();
  setStatus('');
}

export function initSync() {
  let timer;
  onLibraryChanged(() => {
    clearTimeout(timer);
    timer = setTimeout(syncNow, 800);
  });
  // Pick up changes made on other computers.
  setInterval(async () => {
    if (!libraryFolder() || busy || !isNative) return;
    const mtime = await invoke('file_mtime', { path: libraryPath() }).catch(() => null);
    if (mtime !== lastMtime) syncNow();
  }, 4000);
  if (libraryFolder()) syncNow();
}
