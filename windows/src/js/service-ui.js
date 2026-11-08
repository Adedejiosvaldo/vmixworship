// Service pane header: name, Open / Save, and the "⋯" menu that other
// features (Planning Center, shared library, decks) add their entries to.
import {
  exportLibraryFile, fileName, importLibraryFile, openServiceFile, recentServices, saveServiceFile,
} from './files.js';
import { saveSettings, settings } from './store.js';
import { popMenu } from './ui.js';

const providers = [];

/** Register a function returning extra menu items for the "⋯" menu. */
export function addServiceMenuItems(fn) {
  providers.push(fn);
}

export function initServiceUi() {
  const title = document.getElementById('serviceTitle');
  title.value = settings.serviceTitle || 'Sunday Service';
  title.addEventListener('change', () => {
    settings.serviceTitle = title.value.trim() || 'Service';
    saveSettings();
  });
  title.addEventListener('keydown', (e) => {
    if (e.key === 'Enter') title.blur();
  });
  document.getElementById('btnServiceOpen').addEventListener('click', () => openServiceFile());
  document.getElementById('btnServiceSave').addEventListener('click', async () => {
    const saved = await saveServiceFile();
    if (saved) title.value = saved;
  });
  const more = document.getElementById('btnServiceMore');
  more.addEventListener('click', () => {
    const recents = recentServices();
    const items = [];
    if (recents.length) {
      items.push({ heading: 'Recent services' });
      for (const path of recents) items.push({ label: fileName(path), hint: '', action: () => openServiceFile(path) });
      items.push('-');
    }
    for (const fn of providers) {
      const extra = fn();
      if (extra.length) items.push(...extra, '-');
    }
    items.push({ heading: 'Song library' });
    items.push({ label: 'Import song library…', action: importLibraryFile });
    items.push({ label: 'Export song library…', action: exportLibraryFile });
    popMenu(more, items);
  });
}
