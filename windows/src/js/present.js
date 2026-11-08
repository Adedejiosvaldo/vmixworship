// Present workspace: service order, song library, Bible lookup, slide grid,
// and the on-screen controls (clear, black, background, text style, outputs).
import { invoke, loadData, saveData } from './bridge.js';
import { CANONICAL_BOOKS, formatReference, parseReference } from './bible-ref.js';
import { BACKGROUNDS, FONTS, drawBackground, drawProjector } from './render.js';
import { defaultSongs, isUuid, searchSongs, sectionBadge, songId, songToSlides, uid } from './songs.js';
import { nowIso } from './interchange.js';
import { mediaUrl } from './media.js';
import { notify, pres, pushPres, saveSettings, settings } from './store.js';

const $ = (id) => document.getElementById(id);
const el = (tag, cls, text) => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text != null) e.textContent = text;
  return e;
};

let songs = [];
let deletedSongs = []; // [{ id, at }] so a shared library doesn't bring deleted songs back
let schedule = [];
const libraryListeners = new Set();
let slideForwarder = null; // set while following a linked desk
let books = CANONICAL_BOOKS.map((name) => ({ name }));
let translation = 'KJV';

let current = null; // item shown in the slide grid: { key, title, meta, slides, scheduleId }
let live = null; // item on screen
let liveIndex = -1;
let bibleSel = null; // { query, verses }

let toast = () => {};

// ------------------------------------------------------------------ items

function songItem(song, scheduleId) {
  return {
    key: `song:${song.id}`,
    kind: 'song',
    title: song.title,
    meta: [song.author, song.key && `Key ${song.key}`, song.ccli && `CCLI ${song.ccli}`].filter(Boolean).join(' · '),
    slides: songToSlides(song, Number(settings.lines) || 4),
    scheduleId,
  };
}

function scriptureItem(entry, scheduleId) {
  return {
    key: `bible:${entry.ref}:${entry.translation}`,
    kind: 'scripture',
    title: entry.ref,
    meta: entry.translation,
    slides: entry.verses.map((v) => ({
      label: `v${v.verse}`,
      text: v.text,
      ref: `${v.book} ${v.chapter}:${v.verse} ${entry.translation}`,
    })),
    scheduleId,
  };
}

function textItem(entry, scheduleId) {
  return {
    key: `text:${entry.id}`,
    kind: 'text',
    title: entry.title,
    meta: 'Text slides',
    slides: entry.slides.map((t, i) => ({ label: `Slide ${i + 1}`, text: t })),
    scheduleId,
  };
}

function deckItem(entry, scheduleId) {
  return {
    key: `deck:${entry.id}`,
    kind: 'deck',
    title: entry.title,
    meta: `${entry.slides.length} slide${entry.slides.length === 1 ? '' : 's'}`,
    slides: entry.slides.map((s, i) => ({ label: s.label || `Slide ${i + 1}`, text: s.text || '', media: s.media })),
    scheduleId,
  };
}

function itemFromSchedule(entry) {
  if (entry.type === 'song') {
    const song = songs.find((s) => s.id === entry.songId);
    return song ? songItem(song, entry.id) : null;
  }
  if (entry.type === 'scripture') return scriptureItem(entry, entry.id);
  if (entry.type === 'text') return textItem(entry, entry.id);
  if (entry.type === 'deck') return deckItem(entry, entry.id);
  return null;
}

// ------------------------------------------------------------------ going live

function setLive(item, index) {
  if (!item || index < 0 || index >= item.slides.length) return;
  live = item;
  liveIndex = index;
  pres.slide = { ...item.slides[index] };
  pres.itemTitle = item.title;
  pres.clear = false;
  pres.next = nextSlideInfo();
  pushPres();
  renderSlides();
  renderSchedule();
  syncToggles();
  notify('slide');
}

function nextSlideInfo() {
  if (!live) return null;
  if (liveIndex + 1 < live.slides.length) return live.slides[liveIndex + 1];
  const next = nextScheduleItem();
  if (next?.slides.length) return { ...next.slides[0], label: `${next.title} · ${next.slides[0].label}` };
  return null;
}

function nextScheduleItem() {
  if (!live?.scheduleId) return null;
  const i = schedule.findIndex((e) => e.id === live.scheduleId);
  for (let j = i + 1; j < schedule.length; j++) {
    const item = itemFromSchedule(schedule[j]);
    if (item?.slides.length) return item;
  }
  return null;
}

function prevScheduleItem() {
  if (!live?.scheduleId) return null;
  const i = schedule.findIndex((e) => e.id === live.scheduleId);
  for (let j = i - 1; j >= 0; j--) {
    const item = itemFromSchedule(schedule[j]);
    if (item?.slides.length) return item;
  }
  return null;
}

/** While following a linked desk, slide keys drive the lead desk instead. */
export function setSlideForwarder(fn) {
  slideForwarder = fn;
}

export function nextSlide() {
  if (slideForwarder) return slideForwarder('slide.next');
  // Nothing live yet: start the item that's open.
  if (!live || (current && live.key !== current.key && liveIndex < 0)) {
    if (current?.slides.length) setLive(current, 0);
    return;
  }
  if (liveIndex + 1 < live.slides.length) return setLive(live, liveIndex + 1);
  const next = nextScheduleItem();
  if (next) {
    current = next;
    setLive(next, 0);
  }
}

export function prevSlide() {
  if (slideForwarder) return slideForwarder('slide.prev');
  if (!live) return;
  if (liveIndex > 0) return setLive(live, liveIndex - 1);
  const prev = prevScheduleItem();
  if (prev) {
    current = prev;
    setLive(prev, prev.slides.length - 1);
  }
}

export function toggleClear(force) {
  pres.clear = force ?? !pres.clear;
  pushPres();
  syncToggles();
}

export function toggleBlack(force) {
  pres.black = force ?? !pres.black;
  pushPres();
  syncToggles();
}

function syncToggles() {
  $('btnClearText').setAttribute('aria-pressed', String(pres.clear));
  $('btnBlack').setAttribute('aria-pressed', String(pres.black));
  for (const b of $('modeSeg').children) b.setAttribute('aria-pressed', String(b.dataset.mode === pres.mode));
  $('nextPreview').textContent = pres.next ? `${pres.next.label ? pres.next.label + ' — ' : ''}${pres.next.text}` : '—';
}

function openItem(item) {
  current = item;
  renderSlides();
  renderSchedule();
}

// ------------------------------------------------------------------ rendering

function renderSlides() {
  const grid = $('slideGrid');
  if (!current) return;
  $('itemTitle').textContent = current.title;
  $('itemMeta').textContent = current.meta || '';
  grid.replaceChildren();
  const isLive = live && live.key === current.key && live.scheduleId === current.scheduleId;
  current.slides.forEach((s, i) => {
    const b = el('button', 'slide');
    if (isLive && i === liveIndex) b.classList.add('live');
    if (isLive && i === liveIndex + 1) b.classList.add('cued');
    const head = el('div', 'sl-head');
    head.append(el('span', 'sl-badge', current.kind === 'song' ? sectionBadge(s.label) : current.kind === 'scripture' ? s.label : String(i + 1)));
    head.append(el('span', null, current.kind === 'song' ? s.label : ''));
    head.append(el('span', 'sl-n', String(i + 1)));
    b.append(head);
    if (s.media) {
      const img = el('img', 'sl-img');
      img.alt = s.label;
      mediaUrl(s.media).then((url) => { img.src = url; });
      b.append(img);
    }
    if (s.text || !s.media) b.append(el('div', 'sl-text', s.text));
    b.addEventListener('click', () => setLive(current, i));
    grid.append(b);
  });
  if (!current.slides.length) grid.append(el('div', 'empty', 'This item has no slides.'));
  grid.querySelector('.slide.live')?.scrollIntoView({ block: 'nearest' });
}

function renderSongs() {
  const list = $('songList');
  list.replaceChildren();
  const found = searchSongs(songs, $('songSearch').value);
  for (const song of found) {
    const li = el('li');
    if (current?.key === `song:${song.id}`) li.classList.add('sel');
    const main = el('div', 'li-main');
    main.append(el('div', 'li-title', song.title), el('div', 'li-sub', song.author || ''));
    const act = el('div', 'li-act');
    const add = el('button', null, '+');
    add.title = 'Add to service';
    add.addEventListener('click', (e) => {
      e.stopPropagation();
      addToSchedule({ type: 'song', songId: song.id });
      toast(`Added “${song.title}” to the service`);
    });
    const edit = el('button', null, 'Edit');
    edit.addEventListener('click', (e) => {
      e.stopPropagation();
      editSong(song);
    });
    act.append(edit, add);
    li.append(main, act);
    li.addEventListener('click', () => {
      openItem(songItem(song));
      renderSongs();
    });
    li.addEventListener('dblclick', () => setLive(current, 0));
    list.append(li);
  }
  if (!found.length) list.append(el('li', 'empty-list', songs.length ? 'No songs match.' : 'No songs yet. Click New to add one.'));
}

function renderSchedule() {
  const list = $('scheduleList');
  list.replaceChildren();
  schedule.forEach((entry, idx) => {
    const li = el('li');
    if (current?.scheduleId === entry.id) li.classList.add('sel');
    if (live?.scheduleId === entry.id) li.classList.add('live-item');
    const kind = { song: 'SONG', scripture: 'BIBLE', text: 'TEXT', deck: 'DECK' }[entry.type];
    const song = entry.type === 'song' ? songs.find((s) => s.id === entry.songId) : null;
    const title = song ? song.title : entry.title || entry.ref;
    const main = el('div', 'li-main');
    main.append(el('div', 'li-title', title || '(missing song)'));
    li.append(el('span', 'li-kind', kind), main);
    const act = el('div', 'li-act');
    const up = el('button', null, '↑');
    up.title = 'Move up';
    up.addEventListener('click', (e) => { e.stopPropagation(); moveEntry(idx, -1); });
    const down = el('button', null, '↓');
    down.title = 'Move down';
    down.addEventListener('click', (e) => { e.stopPropagation(); moveEntry(idx, 1); });
    const del = el('button', null, '✕');
    del.title = 'Remove';
    del.addEventListener('click', (e) => {
      e.stopPropagation();
      schedule.splice(idx, 1);
      saveSchedule();
    });
    act.append(up, down, del);
    li.append(act);
    li.addEventListener('click', () => {
      const item = itemFromSchedule(entry);
      if (item) openItem(item);
    });
    list.append(li);
  });
  if (!schedule.length) {
    list.append(el('li', 'empty-list', 'Build the order of service here: add songs with “+”, passages from Bible, or text slides.'));
  }
}

function moveEntry(i, d) {
  const j = i + d;
  if (j < 0 || j >= schedule.length) return;
  [schedule[i], schedule[j]] = [schedule[j], schedule[i]];
  saveSchedule();
}

function addToSchedule(entry) {
  schedule.push({ id: uid(), ...entry });
  saveSchedule();
}

// ------------------------------------------------------------------ API for other modules

export function getSongs() {
  return songs;
}

export function getDeletedSongs() {
  return deletedSongs;
}

export function onLibraryChanged(fn) {
  libraryListeners.add(fn);
}

function libraryChanged() {
  saveData('songs', songs);
  saveData('songs-deleted', deletedSongs);
  for (const fn of libraryListeners) fn();
}

/** Replace the library. Sync listeners only hear about it when `notify` is set. */
export function replaceLibrary(newSongs, newDeleted, { notify: tell = false } = {}) {
  songs = newSongs;
  deletedSongs = newDeleted;
  if (tell) libraryChanged();
  else {
    saveData('songs', songs);
    saveData('songs-deleted', deletedSongs);
  }
  if (current?.kind === 'song') refreshSlides();
  renderSongs();
  renderSchedule();
}

/** Add a song (online lyrics, Planning Center) or update the copy with the same title + author. */
export function upsertSong(song) {
  const norm = (x) => String(x || '').trim().toLowerCase();
  const existing = songs.find((s) => s.id === song.id)
    || songs.find((s) => norm(s.title) === norm(song.title) && norm(s.author) === norm(song.author));
  if (existing) {
    if (song.lyrics?.trim()) Object.assign(existing, { ...song, id: existing.id, updatedAt: nowIso() });
    libraryChanged();
    renderSongs();
    return existing;
  }
  const added = { ...song, id: isUuid(song.id) ? song.id : songId(), updatedAt: nowIso() };
  songs.push(added);
  songs.sort((a, b) => a.title.localeCompare(b.title));
  libraryChanged();
  renderSongs();
  return added;
}

export function getSchedule() {
  return schedule;
}

export function getServiceTitle() {
  return settings.serviceTitle || 'Service';
}

/** Replace the service, or append to it. */
export function setSchedule(entries, { append = false, title } = {}) {
  schedule = append ? [...schedule, ...entries] : entries;
  if (title && !append) {
    settings.serviceTitle = title;
    saveSettings();
    const input = document.getElementById('serviceTitle');
    if (input) input.value = title;
  }
  saveSchedule();
  if (!append && schedule.length) {
    const first = itemFromSchedule(schedule[0]);
    if (first) openItem(first);
  }
}

export function addScheduleEntry(entry) {
  addToSchedule(entry);
  const item = itemFromSchedule(schedule[schedule.length - 1]);
  if (item) openItem(item);
}

/** Remote control: take a service item live (index into the service order). */
export function gotoItem(index, slide = 0) {
  const entry = schedule[index];
  const item = entry && itemFromSchedule(entry);
  if (!item?.slides.length) throw new Error(`There is no service item ${index + 1}`);
  current = item;
  setLive(item, Math.max(0, Math.min(slide, item.slides.length - 1)));
}

/** Remote control: go to a slide of the live (or open) item. */
export function gotoSlide(index) {
  const item = live || current;
  if (!item?.slides[index]) throw new Error(`There is no slide ${index + 1}`);
  current = item;
  setLive(item, index);
}

/** What's live, for the remote control and linked desks. */
export function liveInfo() {
  const itemIndex = live?.scheduleId ? schedule.findIndex((e) => e.id === live.scheduleId) : -1;
  return {
    itemIndex,
    itemTitle: live?.title || '',
    itemKind: live?.kind || '',
    slideIndex: live ? liveIndex : -1,
    slideCount: live?.slides.length || 0,
  };
}

export function serviceSummary() {
  return schedule.map((entry) => {
    const song = entry.type === 'song' ? songs.find((s) => s.id === entry.songId) : null;
    return { title: song ? song.title : entry.title || entry.ref || '', type: entry.type };
  });
}

function saveSchedule() {
  saveData('schedule', schedule);
  renderSchedule();
  if (live) {
    pres.next = nextSlideInfo();
    pushPres();
    syncToggles();
  }
}

// ------------------------------------------------------------------ songs

function editSong(song) {
  const dlg = $('songDialog');
  const isNew = !song;
  $('songDlgTitle').textContent = isNew ? 'New song' : 'Edit song';
  $('sgTitle').value = song?.title || '';
  $('sgAuthor').value = song?.author || '';
  $('sgKey').value = song?.key || '';
  $('sgCcli').value = song?.ccli || '';
  $('sgLyrics').value = song?.lyrics || 'Verse 1\n\n\nChorus\n';
  $('sgDelete').hidden = isNew;
  dlg.dataset.id = song?.id || '';
  dlg.showModal();
  $('sgTitle').focus();
}

function saveSongFromDialog() {
  const dlg = $('songDialog');
  const data = {
    title: $('sgTitle').value.trim(),
    author: $('sgAuthor').value.trim(),
    key: $('sgKey').value.trim(),
    ccli: $('sgCcli').value.trim(),
    lyrics: $('sgLyrics').value,
  };
  if (!data.title) return;
  let song = songs.find((s) => s.id === dlg.dataset.id);
  if (song) Object.assign(song, data, { updatedAt: nowIso() });
  else {
    song = { id: songId(), ...data, updatedAt: nowIso() };
    songs.push(song);
  }
  songs.sort((a, b) => a.title.localeCompare(b.title));
  libraryChanged();
  openItem(songItem(song, current?.scheduleId));
  renderSongs();
  renderSchedule();
  toast(`Saved “${song.title}”`);
}

// ------------------------------------------------------------------ bible

async function bibleLookup(text) {
  const q = text.trim();
  if (!q) return;
  const query = parseReference(q, books.map((b) => b.name));
  const results = $('bibleResults');
  let verses = [];
  if (query) {
    verses = await invoke('bible_passage', { translation, book: query.book, chapter: query.chapter, start: query.start, end: query.end }).catch(() => []);
  }
  results.replaceChildren();
  if (verses.length) {
    const ref = formatReference(query, verses);
    bibleSel = { ref, verses, translation };
    $('bibleHead').textContent = `${ref} · ${translation}`;
    for (const v of verses) {
      const li = el('li');
      li.append(el('span', 'v-n', String(v.verse)), el('span', 'v-t', v.text));
      li.addEventListener('click', () => {
        // Narrow to a single verse.
        bibleSel = { ref: `${v.book} ${v.chapter}:${v.verse}`, verses: [v], translation };
        results.querySelectorAll('li').forEach((x) => x.classList.toggle('sel', x === li));
        $('bibleHead').textContent = `${bibleSel.ref} · ${translation}`;
      });
      li.addEventListener('dblclick', () => showBible());
      results.append(li);
    }
  } else {
    // Not a reference: full-text search.
    bibleSel = null;
    const found = await invoke('bible_search', { translation, text: q, limit: 60 }).catch(() => []);
    $('bibleHead').textContent = found.length ? `${found.length} verses mention “${q}”` : query ? `${formatReference(query)} not found in ${translation}` : `No verses found for “${q}”`;
    for (const v of found) {
      const li = el('li');
      const t = el('span', 'v-t');
      t.append(el('span', 'v-ref', `${v.book} ${v.chapter}:${v.verse}`), document.createTextNode(v.text));
      li.append(t);
      li.addEventListener('click', () => {
        $('bibleRef').value = `${v.book} ${v.chapter}:${v.verse}`;
        bibleLookup($('bibleRef').value);
      });
      results.append(li);
    }
  }
  $('btnBibleShow').disabled = !bibleSel;
  $('btnBibleAdd').disabled = !bibleSel;
}

function showBible() {
  if (!bibleSel) return;
  openItem(scriptureItem(bibleSel));
}

// ------------------------------------------------------------------ look & outputs

function drawSwatches() {
  const box = $('bgSwatches');
  box.replaceChildren();
  const all = [...BACKGROUNDS.map((b) => ({ id: b.id, name: b.name }))];
  if (typeof pres.bg === 'object' && pres.bg?.image) all.push({ id: 'image', name: 'Your image', image: pres.bg.image });
  for (const bg of all) {
    const b = el('button', 'swatch');
    b.title = bg.name;
    const c = el('canvas');
    c.width = 160;
    c.height = 90;
    drawBackground(c.getContext('2d'), 160, 90, bg.image ? { image: bg.image } : bg.id, 4);
    if (bg.image) setTimeout(() => drawBackground(c.getContext('2d'), 160, 90, { image: bg.image }, 0), 200);
    b.append(c);
    const selected = bg.image ? typeof pres.bg === 'object' : pres.bg === bg.id;
    b.setAttribute('aria-pressed', String(selected));
    b.addEventListener('click', () => {
      pres.bg = bg.image ? { image: bg.image } : bg.id;
      pushPres();
      drawSwatches();
    });
    box.append(b);
  }
  const add = el('button', 'swatch add', '+ Image');
  add.title = 'Use your own background image';
  add.addEventListener('click', pickBackgroundImage);
  box.append(add);
}

function pickBackgroundImage() {
  const input = $('filePick');
  input.accept = 'image/*';
  input.onchange = async () => {
    const file = input.files[0];
    input.value = '';
    if (!file) return;
    pres.bg = { image: await imageToDataUrl(file, 1920, 1080) };
    pushPres();
    drawSwatches();
  };
  input.click();
}

/** Downscale an image file to a JPEG data URL (keeps saved settings and window messages small). */
export async function imageToDataUrl(file, maxW, maxH, type = 'image/jpeg') {
  const bmp = await createImageBitmap(file);
  const scale = Math.min(1, maxW / bmp.width, maxH / bmp.height);
  const c = document.createElement('canvas');
  c.width = Math.round(bmp.width * scale);
  c.height = Math.round(bmp.height * scale);
  c.getContext('2d').drawImage(bmp, 0, 0, c.width, c.height);
  return c.toDataURL(type, 0.86);
}

export async function fillMonitorSelects() {
  const monitors = await invoke('list_monitors').catch(() => []);
  for (const [id, key] of [['fohMonitor', 'fohMonitor'], ['stageMonitor', 'stageMonitor']]) {
    const sel = $(id);
    sel.replaceChildren();
    const win = el('option', null, 'Window (for testing)');
    win.value = '';
    sel.append(win);
    for (const m of monitors) {
      const o = el('option', null, `${m.name.replace(/^\\\\\.\\/, '')} — ${m.width}×${m.height}${m.primary ? ' (main)' : ''}`);
      o.value = String(m.index);
      sel.append(o);
    }
    sel.value = settings[key] && [...sel.options].some((o) => o.value === settings[key]) ? settings[key] : '';
  }
}

/** Live preview of the projector in the right column. Called from the main loop. */
export function drawFohPreview(t) {
  const c = $('fohCanvas');
  if (!c.offsetParent) return; // workspace hidden
  drawProjector(c.getContext('2d'), c.width, c.height, pres, t);
}

// ------------------------------------------------------------------ init

export async function initPresent(opts) {
  toast = opts.toast;
  songs = await loadData('songs', null);
  if (!songs) {
    songs = defaultSongs();
    saveData('songs', songs);
  }
  schedule = await loadData('schedule', []);
  deletedSongs = await loadData('songs-deleted', []);
  migrateSongIds();

  try {
    const [b, trans] = await Promise.all([invoke('bible_books'), invoke('bible_translations')]);
    if (b?.length) books = b;
    const sel = $('bibleTrans');
    for (const t of trans) sel.append(new Option(t, t));
    translation = trans.includes('KJV') ? 'KJV' : trans[0];
    sel.value = translation;
  } catch (e) {
    toast('Bible database not found — reinstall to restore it.', true);
  }

  // Library tabs
  for (const tab of document.querySelectorAll('[data-lib]')) {
    tab.addEventListener('click', () => {
      for (const t of document.querySelectorAll('[data-lib]')) t.setAttribute('aria-selected', String(t === tab));
      for (const p of document.querySelectorAll('[data-pane]')) p.hidden = p.dataset.pane !== tab.dataset.lib;
      if (tab.dataset.lib === 'bible') $('bibleRef').focus();
      if (tab.dataset.lib === 'songs') $('songSearch').focus();
    });
  }

  $('songSearch').addEventListener('input', renderSongs);
  $('btnNewSong').addEventListener('click', () => editSong(null));
  $('songForm').addEventListener('submit', saveSongFromDialog);
  $('sgCancel').addEventListener('click', () => $('songDialog').close());
  $('sgDelete').addEventListener('click', () => {
    const id = $('songDialog').dataset.id;
    const song = songs.find((s) => s.id === id);
    if (!song || !confirm(`Delete “${song.title}” from the library?`)) return;
    songs = songs.filter((s) => s.id !== id);
    deletedSongs = [...deletedSongs.filter((d) => d.id !== id), { id, at: nowIso() }];
    schedule = schedule.filter((e) => e.songId !== id);
    libraryChanged();
    saveSchedule();
    $('songDialog').close();
    renderSongs();
  });

  $('bibleForm').addEventListener('submit', (e) => {
    e.preventDefault();
    bibleLookup($('bibleRef').value);
  });
  $('bibleTrans').addEventListener('change', (e) => {
    translation = e.target.value;
    if ($('bibleRef').value) bibleLookup($('bibleRef').value);
  });
  for (const ref of ['John 3:16', 'Psalm 23', 'Romans 8:28', 'Proverbs 3:5-6', 'Isaiah 40:31', 'Philippians 4:13', 'Jeremiah 29:11', 'Matthew 28:19-20']) {
    const b = el('button', null, ref);
    b.type = 'button';
    b.addEventListener('click', () => {
      $('bibleRef').value = ref;
      bibleLookup(ref);
    });
    $('bibleChips').append(b);
  }
  $('btnBibleShow').addEventListener('click', showBible);
  $('btnBibleAdd').addEventListener('click', () => {
    if (!bibleSel) return;
    addToSchedule({ type: 'scripture', ref: bibleSel.ref, translation: bibleSel.translation, verses: bibleSel.verses });
    toast(`Added ${bibleSel.ref} to the service`);
  });

  $('btnAddText').addEventListener('click', () => {
    $('txTitle').value = '';
    $('txBody').value = '';
    $('textDialog').showModal();
  });
  $('txCancel').addEventListener('click', () => $('textDialog').close());
  $('textForm').addEventListener('submit', () => {
    const slides = $('txBody').value.split(/\n\s*\n/).map((s) => s.trim()).filter(Boolean);
    if (!slides.length) slides.push($('txTitle').value.trim());
    addToSchedule({ type: 'text', title: $('txTitle').value.trim() || 'Text', slides });
  });
  $('btnClearSchedule').addEventListener('click', () => {
    if (!schedule.length || !confirm('Remove every item from the service?')) return;
    schedule = [];
    saveSchedule();
  });

  $('btnPrev').addEventListener('click', prevSlide);
  $('btnNext').addEventListener('click', nextSlide);
  $('btnClearText').addEventListener('click', () => toggleClear());
  $('btnBlack').addEventListener('click', () => toggleBlack());
  for (const b of $('modeSeg').children) {
    b.addEventListener('click', () => {
      pres.mode = b.dataset.mode;
      pushPres();
      syncToggles();
    });
  }

  const fontSel = $('fontSel');
  for (const f of FONTS) fontSel.append(new Option(f.replace(' Variable Display', ''), f));
  fontSel.value = pres.style.font;
  fontSel.addEventListener('change', () => { pres.style.font = fontSel.value; pushPres(); });
  $('fontScale').value = pres.style.scale;
  $('fontScale').addEventListener('input', (e) => { pres.style.scale = Number(e.target.value); pushPres(); });
  $('optUpper').checked = pres.style.upper;
  $('optUpper').addEventListener('change', (e) => { pres.style.upper = e.target.checked; pushPres(); });
  $('optShadow').checked = pres.style.shadow;
  $('optShadow').addEventListener('change', (e) => { pres.style.shadow = e.target.checked; pushPres(); });

  // A linked lead desk changed the live slide.
  document.addEventListener('aether-follow-slide', syncToggles);
  drawSwatches();
  renderSongs();
  renderSchedule();
  syncToggles();
}

/** Songs share ids with the Mac app, which uses UUIDs; give older songs one. */
function migrateSongIds() {
  const renamed = new Map();
  for (const song of songs) {
    if (isUuid(song.id)) continue;
    const id = songId();
    renamed.set(song.id, id);
    song.id = id;
  }
  if (!renamed.size) return;
  for (const entry of schedule) if (renamed.has(entry.songId)) entry.songId = renamed.get(entry.songId);
  saveData('songs', songs);
  saveData('schedule', schedule);
}

/** Re-split song slides after "lines per slide" changes. */
export function refreshSlides() {
  if (current?.kind === 'song') {
    const song = songs.find((s) => `song:${s.id}` === current.key);
    if (song) current = songItem(song, current.scheduleId);
  }
  renderSlides();
}

export function presentSync() {
  syncToggles();
}
