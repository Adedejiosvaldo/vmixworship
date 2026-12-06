// Service files (*.aetherservice) and song-library files, shared with the Mac app.
import { appVersion, invoke } from './bridge.js';
import {
  libraryFromInterchange, libraryToInterchange, mergeLibraries, serviceFromInterchange, serviceToInterchange,
} from './interchange.js';
import { mediaToDataUrl, newMediaFolder, saveDataUrl } from './media.js';
import {
  getDeletedSongs, getSchedule, getServiceTitle, getSongs, replaceLibrary, scheduleContents, setSchedule,
} from './present.js';
import { saveSettings, settings } from './store.js';
import { servicesFolder } from './sync.js';
import { choose, toast } from './ui.js';

const SERVICE_FILTERS = [{ name: 'AetherCast service', extensions: ['aetherservice', 'json'] }];
const LIBRARY_FILTERS = [{ name: 'AetherCast song library', extensions: ['json'] }];

const fileName = (path) => String(path).split(/[\\/]/).pop().replace(/^browser(-save)?:/, '');
const safeName = (s) => String(s || 'Service').replace(/[\\/:*?"<>|]+/g, '-').trim() || 'Service';

/** The service now matches its file. */
export function markSaved(path) {
  settings.savedService = scheduleContents();
  settings.serviceSavedOnce = true;
  if (path) settings.serviceFile = path;
  saveSettings();
}

/** Mac "Edited": different from the saved file. An empty, never-saved service isn't edited. */
export function isEdited() {
  const contents = scheduleContents();
  if (!settings.serviceSavedOnce && contents === '[]') return false;
  return contents !== (settings.savedService ?? '[]');
}

export function recentServices() {
  return settings.recentServices || [];
}

function addRecent(path) {
  if (String(path).startsWith('browser')) return;
  settings.recentServices = [path, ...recentServices().filter((p) => p !== path)].slice(0, 8);
  saveSettings();
}

/** Turns a parsed service file into the current service (asking replace / add). */
export async function importServiceDoc(doc, { ask = true } = {}) {
  const folder = newMediaFolder('svc');
  let n = 0;
  const result = await serviceFromInterchange(doc, getSongs(), {
    saveImage: (dataUrl) => saveDataUrl(dataUrl, folder, n++),
  });
  let mode = 'replace';
  if (ask && getSchedule().length) {
    mode = await choose({
      title: `Open “${result.title}”`,
      message: `Replace the current service, or add these ${result.schedule.length} items to the end?`,
      buttons: [
        { label: 'Cancel', value: 'cancel' },
        { label: 'Add to end', value: 'append' },
        { label: 'Replace', value: 'replace', primary: true },
      ],
    });
    if (!mode) return null;
  }
  replaceLibrary(result.songs, getDeletedSongs(), { notify: result.added > 0 });
  setSchedule(result.schedule, { append: mode === 'append', title: result.title });
  // A service opened whole matches its file; one added to the end is an edit.
  if (mode !== 'append') markSaved();
  saveSettings();
  return result;
}

export async function openServiceFile(path) {
  try {
    const target = path || await invoke('pick_open', { title: 'Open service', filters: SERVICE_FILTERS, directory: servicesFolder() });
    if (!target) return;
    const doc = JSON.parse(await invoke('file_read_text', { path: target }));
    const result = await importServiceDoc(doc);
    if (!result) return;
    addRecent(target);
    toast(`Opened “${result.title}”: ${result.schedule.length} items${result.added ? `, ${result.added} new song${result.added === 1 ? '' : 's'} added to the library` : ''}`);
  } catch (e) {
    toast(`Couldn't open the service: ${e.message || e}`, true);
  }
}

export async function buildServiceDoc({ includeImages = true } = {}) {
  return serviceToInterchange(getSchedule(), getSongs(), {
    title: getServiceTitle(),
    createdBy: `AetherCast Studio ${await appVersion()} (Windows)`,
    mediaToDataUrl: includeImages ? mediaToDataUrl : null,
  });
}

export async function saveServiceFile() {
  try {
    const path = await invoke('pick_save', {
      title: 'Save service', fileName: `${safeName(getServiceTitle())}.aetherservice`, filters: SERVICE_FILTERS,
      directory: servicesFolder(),
    });
    if (!path) return;
    const doc = await buildServiceDoc();
    doc.title = fileName(path).replace(/\.(aetherservice|json)$/i, '');
    await invoke('file_write_text', { path, text: JSON.stringify(doc, null, 2) });
    settings.serviceTitle = doc.title;
    markSaved(path);
    addRecent(path);
    toast(`Saved “${doc.title}”. It opens in AetherCast on Mac or Windows.`);
    return doc.title;
  } catch (e) {
    toast(`Couldn't save the service: ${e.message || e}`, true);
  }
}

export async function exportLibraryFile() {
  const path = await invoke('pick_save', { title: 'Export song library', fileName: 'AetherCast Library.json', filters: LIBRARY_FILTERS });
  if (!path) return;
  const doc = libraryToInterchange(getSongs(), getDeletedSongs());
  await invoke('file_write_text', { path, text: JSON.stringify(doc, null, 2) });
  toast(`Exported ${doc.songs.length} songs`);
}

export async function importLibraryFile() {
  try {
    const path = await invoke('pick_open', { title: 'Import song library', filters: LIBRARY_FILTERS });
    if (!path) return;
    const incoming = libraryFromInterchange(JSON.parse(await invoke('file_read_text', { path })));
    const before = getSongs().length;
    const merged = mergeLibraries({ songs: getSongs(), deleted: getDeletedSongs() }, incoming);
    replaceLibrary(merged.songs, merged.deleted, { notify: true });
    toast(`Library imported: ${merged.songs.length - before >= 0 ? merged.songs.length - before : 0} new songs`);
  } catch (e) {
    toast(`Couldn't import the library: ${e.message || e}`, true);
  }
}

export { fileName };
