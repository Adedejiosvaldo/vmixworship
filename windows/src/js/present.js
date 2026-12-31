// Presentation page — the Mac app's PresentationView: Order of Service, the
// resource dock (Bible / Songs / Media / Flyers), "On the projector" over
// "Preview", and the stream strip. Cue in Preview, check it, press Go Live.
import { addedBible, addedBibles, loadAdded, readChapter, verseFooter } from './bibles.js';
import { invoke, loadData, saveData } from './bridge.js';
import { CANONICAL_BOOKS, parseReference, resolveBook } from './bible-ref.js';
import {
  BACKGROUNDS, DEFAULT_STYLE, bgName, countdownLeft, drawBackground, drawProjector, drawSlide, formatDuration, normalizeStyle, timerValue,
} from './render.js';
import { defaultSongs, isUuid, plainText, searchSongs, songId, songToSlides, uid } from './songs.js';
import { clockTime, nowIso } from './interchange.js';
import { importDeck } from './deck-import.js';
import { onlineResults, songFromOnline } from './song-sources.js';
import { loadSongUse, recordSongUse } from './song-use.js';
import { fontSelect } from './fonts.js';
import { listening, onListening, translationHeard } from './listen.js';
import { listenBar } from './listen-ui.js';
import { mayGoLive } from './verse-finder.js';
import { importVideo, saveMedia } from './media.js';
import { ARTWORKS, artwork, artworkInfo, artworkStyle, newVersion } from './artwork.js';
import { notice, notify, pres, pushPres, saveSettings, settings } from './store.js';
import { Input } from './switcher.js';
import {
  holdFocus, confirmSheet, el, icon, popMenu, promptSheet, segmented, sheet, splitter, toast,
} from './ui.js';
import { onProjector, takeOff, togglePlay, toggleRoomSound, watchState } from './watch.js';
import { TEMPLATES, entryFrom } from './templates.js';
import { pauseTimer, resetTimer, setStageMessage, startTimer } from './stage-ui.js';

const $ = (id) => document.getElementById(id);

export const SEND_MODES = [
  { id: 'both', label: 'Projector + Stream' },
  { id: 'foh', label: 'Projector Only' },
  { id: 'stream', label: 'Stream Only' },
];

let projectorOpen = () => false; // the projector window, under any live stream
let streamState = () => '';
let sending = () => false; // Program is going out: stream, recording or NDI
let openProjector = () => {};
let entered = null; // the row last put in Preview, and what it put there; Enter on it again takes it live
let refReady = null; // the reference Enter put in Preview; Enter again takes it live
let sw = null; // the switcher (for Back to Camera, the stream strip, the Slides input)
let songs = [];
let deletedSongs = []; // [{ id, at }] so a shared library doesn't bring deleted songs back
let schedule = [];
let flyers = []; // [{ id, name, media }]
const libraryListeners = new Set();
let slideForwarder = null; // set while following a linked desk
let books = CANONICAL_BOOKS.map((name) => ({ name, chapters: 150 }));
let translations = ['KJV'];
let translation = 'KJV';

let cued = null; // { item, index } — Preview
let live = null; // { item, index } — On the projector
let removedEntry = null; // { entry, index } for Ctrl+Z
let lastVideoId = null; // the camera Program came from, for Back to Camera
let dockTab = 'bible';

// Bible dock state
const bible = { book: 'Genesis', chapter: 1, verses: [], sel: new Set(), anchor: null, find: '', found: null };
let songQuery = '';
let songSel = null;

// ------------------------------------------------------------------ items

const KIND = {
  song: { name: 'Song', glyph: 'music' },
  scripture: { name: 'Scripture', glyph: 'book' },
  text: { name: 'Slides', glyph: 'slides' },
  sermon: { name: 'Sermon', glyph: 'sermon' },
  deck: { name: 'Slides', glyph: 'slides' },
  countdown: { name: 'Countdown', glyph: 'timer' },
  media: { name: 'Media', glyph: 'photo' },
  video: { name: 'Video', glyph: 'video' },
};

function themeFor(kind) {
  const key = kind === 'song' ? 'song' : kind === 'scripture' ? 'scripture' : 'other';
  const t = settings.themes?.[key] || {};
  return { bg: t.bg || (key === 'scripture' ? 'goldenGlory' : 'celestialNebula'), style: normalizeStyle(t.style) };
}

/** Background and words for an item: its own look, else the theme for its kind. */
export function lookFor(item) {
  const theme = themeFor(item?.kind);
  return { bg: item?.bg ?? theme.bg, style: item?.style ? normalizeStyle(item.style) : theme.style };
}

function songItem(song, entry) {
  const footer = [song.author, song.ccli && `CCLI ${song.ccli}`].filter(Boolean).join(' • ');
  return {
    key: `song:${song.id}`,
    kind: 'song',
    title: song.title,
    subtitle: song.author || '',
    songId: song.id,
    ccli: song.ccli || '',
    slides: songToSlides(song, Number(settings.lines) || 4).map((s) => ({ label: s.label, title: s.label, text: s.text, footer, type: 'song' })),
    scheduleId: entry?.id,
    bg: entry?.bg,
    style: entry?.style,
  };
}

function verseRef(v) {
  return `${v.book} ${v.chapter}:${v.verse}`;
}

/** "John 3:16-18" for a run of verses (or a list when they jump). */
export function citation(verses) {
  if (!verses.length) return '';
  const a = verses[0];
  const b = verses[verses.length - 1];
  if (verses.length === 1) return verseRef(a);
  if (a.book === b.book && a.chapter === b.chapter) {
    const contiguous = verses.every((v, i) => i === 0 || v.verse === verses[i - 1].verse + 1);
    return contiguous ? `${a.book} ${a.chapter}:${a.verse}-${b.verse}` : `${a.book} ${a.chapter}:${verses.map((v) => v.verse).join(',')}`;
  }
  return `${verseRef(a)} – ${verseRef(b)}`;
}

function scriptureItem(entry) {
  const tr = entry.translation || translation;
  const footer = verseFooter(tr, entry.copyright || addedBible(tr)?.copyright);
  return {
    key: `bible:${entry.ref}:${tr}`,
    kind: 'scripture',
    title: entry.ref || citation(entry.verses),
    subtitle: tr,
    slides: entry.verses.map((v) => ({
      label: verseRef(v), title: verseRef(v), header: verseRef(v), text: v.text, footer, ref: `${verseRef(v)} ${tr}`, type: 'scripture',
    })),
    scheduleId: entry.id,
    bg: entry.bg,
    style: entry.style,
    verses: entry.verses,
    translation: tr,
  };
}

function textItem(entry) {
  const sermon = entry.sermon;
  return {
    key: `text:${entry.id}`,
    kind: sermon ? 'sermon' : 'text',
    title: entry.title,
    subtitle: '',
    slides: entry.slides.map((t, i) => ({
      label: `Slide ${i + 1}`, title: `Slide ${i + 1}`, text: t, header: sermon ? entry.title : undefined, type: sermon ? 'sermon' : 'text',
    })),
    autoAdvance: entry.autoAdvance,
    scheduleId: entry.id,
    bg: entry.bg,
    style: entry.style,
  };
}

function deckItem(entry) {
  return {
    key: `deck:${entry.id}`,
    kind: 'deck',
    title: entry.title,
    subtitle: '',
    slides: entry.slides.map((s, i) => ({ label: s.label || `Slide ${i + 1}`, title: s.label || `Slide ${i + 1}`, text: s.text || '', media: s.media, type: 'deck' })),
    autoAdvance: entry.autoAdvance,
    scheduleId: entry.id,
    bg: entry.bg,
    style: entry.style,
  };
}

const countdownName = (entry) => entry.title || (entry.toMinute != null ? `Countdown to ${clockTime(entry.toMinute)}` : `${entry.minutes || 5} Minute Countdown`);

function countdownItem(entry) {
  const time = entry.toMinute != null ? { countdownTo: entry.toMinute } : { countdown: (Number(entry.minutes) || 5) * 60 };
  return {
    key: `countdown:${entry.id}`,
    kind: 'countdown',
    title: countdownName(entry),
    subtitle: '',
    slides: [{ label: 'Countdown', title: 'Countdown', text: entry.text ?? 'We’ll begin shortly', ...time, type: 'countdown' }],
    scheduleId: entry.id,
    bg: entry.bg,
    style: entry.style,
  };
}

/** A video that plays once, with sound, when it goes live (Mac .feature slide). */
function videoItem(entry) {
  return {
    key: `video:${entry.id}`,
    kind: 'video',
    title: entry.title || 'Video',
    subtitle: 'Video',
    slides: [{ label: entry.title || 'Video', title: entry.title || 'Video', text: '', video: entry.media, type: 'video' }],
    scheduleId: entry.id,
  };
}

function itemFromSchedule(entry) {
  if (!entry) return null;
  if (entry.type === 'song') {
    const song = songs.find((s) => s.id === entry.songId);
    return song ? songItem(song, entry) : null;
  }
  if (entry.type === 'scripture') return scriptureItem(entry);
  if (entry.type === 'text') return textItem(entry);
  if (entry.type === 'deck') return deckItem(entry);
  if (entry.type === 'countdown') return countdownItem(entry);
  if (entry.type === 'video' && entry.media) return videoItem(entry);
  return null;
}

function entryTitle(entry) {
  if (entry.type === 'song') return songs.find((s) => s.id === entry.songId)?.title || '(missing song)';
  if (entry.type === 'countdown') return countdownName(entry);
  return entry.title || entry.ref || '';
}

function entryKind(entry) {
  if (entry.type === 'text' && entry.sermon) return 'sermon';
  return entry.type;
}

const same = (a, b) => Boolean(a && b && a.key === b.key && a.scheduleId === b.scheduleId);
const scheduleIndex = (item) => (item?.scheduleId ? schedule.findIndex((e) => e.id === item.scheduleId) : -1);

// ------------------------------------------------------------------ cue / live (FusionEngine)

export function cue(item, index = 0) {
  if (!item?.slides.length) return;
  cued = { item, index: Math.max(0, Math.min(index, item.slides.length - 1)) };
  renderPresentation();
}

/** selectSlide: put a slide on the projector (and the Slides input). */
function selectSlide(item, index) {
  if (!item || index < 0 || index >= item.slides.length) return;
  if (item.kind === 'song' && !same(live?.item, item) && settings.songUse !== false) {
    recordSongUse({ title: item.title, author: item.subtitle, ccli: item.ccli });
  }
  if (pres.mode !== 'stream') takeOff(); // the last thing sent to the projector is what shows
  live = { item, index };
  playByItself();
  const look = lookFor(item);
  const slide = item.slides[index];
  pres.slide = { ...slide };
  pres.bg = look.bg;
  pres.style = look.style;
  pres.itemTitle = item.title;
  pres.since = Date.now();
  pres.clear = false;
  pres.black = false;
  pres.logoOn = false;
  pres.next = nextSlideInfo();
  // Preview follows along, one step ahead (like the Mac's cued slide).
  if (same(cued?.item, item)) cued = { item, index: Math.min(index + 1, item.slides.length - 1) };
  pushPres();
  renderPresentation();
  notify('slide');
}

let playTimer;
/** Announcements: while such an item is live its slides move on by themselves, round and round. */
function playByItself() {
  clearTimeout(playTimer);
  const seconds = Number(live?.item.autoAdvance);
  if (!(seconds > 0) || live.item.slides.length < 2) return;
  playTimer = setTimeout(() => {
    // Showing a slide lifts Blackout, Hide Text and the logo, which only the operator may do.
    if (slideForwarder || pres.black || pres.clear || pres.logoOn || onProjector()) playByItself();
    else selectSlide(live.item, (live.index + 1) % live.item.slides.length);
  }, seconds * 1000);
}

function nextSlideInfo() {
  if (!live) return null;
  const { item, index } = live;
  if (index + 1 < item.slides.length) return item.slides[index + 1];
  const next = itemFromSchedule(schedule[scheduleIndex(item) + 1]);
  if (next?.slides.length) return { ...next.slides[0], label: `${next.title} · ${next.slides[0].label}` };
  return null;
}

/** Return on the Presentation page: whatever is in Preview goes live. */
export function takeCued() {
  if (cued) takeItem(cued.item, cued.index);
}

function takeItem(item, index) {
  if (slideForwarder) return;
  const lowerThird = item.kind === 'scripture' && settings.scriptureSendMode === 'lowerThird';
  selectSlide(item, index);
  if (lowerThird) {
    if (programIsSlides()) returnToVideo(true);
    else setLowerThird(true);
  } else {
    setLowerThird(false);
    showSlidesOnProgram();
  }
}

export function nextSlide() {
  if (slideForwarder) return slideForwarder('slide.next');
  if (!live) {
    if (cued) takeCued();
    return;
  }
  const { item, index } = live;
  if (index + 1 < item.slides.length) return selectSlide(item, index + 1);
  const next = itemFromSchedule(schedule[scheduleIndex(item) + 1]);
  if (next?.slides.length) selectSlide(next, 0);
}

export function prevSlide() {
  if (slideForwarder) return slideForwarder('slide.prev');
  if (!live) return;
  const { item, index } = live;
  if (index > 0) return selectSlide(item, index - 1);
  const i = scheduleIndex(item);
  const prev = i > 0 ? itemFromSchedule(schedule[i - 1]) : null;
  if (prev?.slides.length) selectSlide(prev, prev.slides.length - 1);
}

function stepCued(d) {
  if (!cued) return;
  const i = cued.index + d;
  if (i >= 0 && i < cued.item.slides.length) cue(cued.item, i);
}

/** While following a linked desk, slide keys drive the lead desk instead. */
export function setSlideForwarder(fn) {
  slideForwarder = fn;
}

export function toggleClear(force) {
  pres.clear = force ?? !pres.clear;
  pushPres();
  renderPresentation();
  notify('pres');
}

export function toggleBlack(force) {
  pres.black = force ?? !pres.black;
  if (pres.black) takeOff();
  pushPres();
  renderPresentation();
  notify('pres');
}

export function toggleLogo(force) {
  pres.logoOn = force ?? !pres.logoOn;
  if (pres.logoOn) takeOff();
  pushPres();
  renderPresentation();
  notify('pres');
}

export function setSendMode(mode) {
  pres.mode = mode;
  pushPres();
  renderPresentation();
  notify('pres');
}

// ------------------------------------------------------------------ switcher hand-off (AppState)

const slidesInput = () => sw?.inputs.find((i) => i.type === 'slides') || null;
const programIsSlides = () => sw?.get(sw.pgm)?.type === 'slides';
function lowerThirdOn() {
  return Boolean(sw?.overlays.find((o) => o.id === 'lyrics')?.on);
}
function setLowerThird(on) {
  if (!sw) return;
  if (lowerThirdOn() !== on) sw.toggleOverlay('lyrics', on);
}

/** True while the stream shows presentation content: full-screen slides or a lower third. */
export function isStreamShowingPresentation() {
  return programIsSlides() || (lowerThirdOn() && Boolean(live));
}

function returnVideoInput() {
  if (!sw) return null;
  const pgm = sw.get(sw.pgm);
  if (pgm && pgm.type !== 'slides') return pgm;
  const last = sw.get(lastVideoId);
  if (last && last.type !== 'slides') return last;
  const pvw = sw.get(sw.pvw);
  if (pvw && pvw.type !== 'slides') return pvw;
  return sw.inputs.find((i) => i.type !== 'slides') || null;
}

/** Cut Program to the slides, remembering the camera so Back to Camera is one click. */
export function showSlidesOnProgram() {
  if (!sw) return;
  const prevPvw = sw.pvw;
  const current = sw.get(sw.pgm);
  if (current && current.type !== 'slides') lastVideoId = current.id;
  let slides = slidesInput();
  if (!slides) {
    slides = sw.add(new Input({ type: 'slides', name: 'Slides' }));
    sw.onChange('inputs');
  }
  if (sw.pgm !== slides.id) sw.cut(slides.id);
  // Never leave Preview on the slides input we just took; restore what was there.
  if (sw.get(sw.pvw)?.type === 'slides' || sw.pvw === sw.pgm) {
    const back = sw.get(prevPvw);
    if (back && back.id !== sw.pgm && back.type !== 'slides') sw.setPreview(back.id);
    else {
      const v = returnVideoInput();
      if (v) sw.setPreview(v.id);
    }
  }
  renderPresentation();
}

function returnToVideo(keepLowerThird = false) {
  const target = returnVideoInput();
  if (target && sw.pgm !== target.id) {
    const slides = sw.pgm;
    sw.cut(target.id);
    if (sw.pvw === target.id || !sw.pvw) sw.setPreview(slides);
  }
  setLowerThird(keepLowerThird);
  renderPresentation();
}

/** "I'm done with the words": stream back to the last camera, lower third off. */
export function backToCamera() {
  if (!isStreamShowingPresentation()) return false;
  returnToVideo(false);
  return true;
}

function takeInputLive(id) {
  if (sw.get(id)?.type === 'slides') return showSlidesOnProgram();
  lastVideoId = id;
  sw.cut(id);
  renderPresentation();
}

function applyScriptureSendMode(mode) {
  settings.scriptureSendMode = mode;
  saveSettings();
  if (live?.item.kind !== 'scripture') return;
  if (mode === 'lowerThird') returnToVideo(true);
  else {
    setLowerThird(false);
    showSlidesOnProgram();
  }
}

// ------------------------------------------------------------------ page layout

function build(page) {
  page.replaceChildren();
  const bar = el('div', 'pres-bar');
  bar.id = 'presBar';
  const body = el('div', 'pres-body');

  const sched = el('div', 'sched');
  sched.id = 'schedCol';
  const split1 = el('div', 'split');
  const dock = el('div', 'dock');
  dock.id = 'dock';
  const split2 = el('div', 'split');
  const right = el('div', 'right-col');
  right.id = 'rightCol';
  const livePane = el('div', 'live-pane');
  livePane.id = 'livePane';
  const vsplit = el('div', 'vsplit');
  const prevPane = el('div', 'prev-pane');
  prevPane.id = 'prevPane';
  right.append(livePane, vsplit, prevPane);
  body.append(sched, split1, dock, split2, right);

  const strip = el('div', 'busstrip');
  strip.id = 'busStrip';
  page.append(bar, body, strip);

  splitter(split1, sched, { min: 210, max: 360 });
  splitter(split2, right, { min: 340, max: 600, invert: true });
  splitter(vsplit, livePane, { axis: 'y', min: 220, max: 600 });

  buildPanes();
  buildStrip();
  buildDock();
}

// ------------------------------------------------------------------ toolbar

/** Where the live slide really is. Never says "on the projector" when nobody can see it. */
function projectorState() {
  const page = onProjector();
  if (page) return { on: false, page, label: `${page.name} on the projector` };
  if (pres.mode === 'stream') return { on: false, label: 'Stream only' };
  if (!projectorOpen()) return { on: false, off: true, label: 'Projector off' };
  return { on: true, label: 'On the projector' };
}

/** Can anyone see the live slide? Only then do we call it Live. */
const slideIsOut = () => projectorState().on || (sending() && isStreamShowingPresentation());

function renderBar() {
  const bar = $('presBar');
  if (!bar) return;
  holdFocus(bar);
  bar.replaceChildren();
  const projector = projectorState();
  const now = el('div', `now${live && projector.on ? ' on' : ''}`);
  now.append(icon('live', 'live-ic'));
  if (live && pres.slide) {
    now.append(el('span', 'ttl', live.item.title), el('span', 'sub', live.item.slides[live.index]?.title || ''));
  } else if (pres.slide && slideForwarder) {
    now.append(el('span', 'ttl', pres.itemTitle || 'Following'), el('span', 'sub', pres.slide.label || ''));
  } else if (projector.on) now.append(el('span', 'none', 'Nothing on the projector'));
  if (projector.page) {
    const { paused, muted } = watchState();
    const button = (label, title, fn, cls = 'btn') => {
      const b = el('button', cls, label);
      b.title = title;
      b.addEventListener('click', fn);
      return b;
    };
    now.classList.add('on');
    now.append(el('span', 'none', projector.label),
      button(paused ? 'Play' : 'Pause', 'Pause or play the stream (Ctrl+Shift+Space)', togglePlay),
      button(muted ? 'Unmute' : 'Mute', 'The stream’s sound in the room', toggleRoomSound, `btn${muted ? ' covers' : ''}`),
      button('Take Off', 'Back to the slides (Ctrl+Shift+P)', takeOff));
  } else if (projector.off) {
    const turnOn = el('button', 'btn warn', [icon('warn'), projector.label]);
    turnOn.title = 'Nobody can see the slides on the projector. Click to open it.';
    turnOn.addEventListener('click', () => openProjector());
    now.append(turnOn);
  } else if (!projector.on) now.append(el('span', 'none', projector.label));
  bar.append(now, el('span', 'vr'));

  // Next item in the order of service
  const i = live ? scheduleIndex(live.item) : -1;
  let nextIdx = i + 1;
  while (nextIdx < schedule.length && !itemFromSchedule(schedule[nextIdx])?.slides.length) nextIdx++;
  const nextEntry = schedule[nextIdx];
  if (nextEntry) {
    const nextItem = itemFromSchedule(nextEntry);
    const inPreview = same(cued?.item, nextItem);
    const b = el('button', `next-btn${inPreview ? ' ready' : ''}`, [
      el('span', 'lbl', inPreview ? 'In Preview' : 'Next'), icon(KIND[entryKind(nextEntry)]?.glyph || 'slides'), el('span', 't', entryTitle(nextEntry)),
    ]);
    b.title = inPreview ? 'In Preview: press Go Live to show it' : 'Put the next item in Preview';
    b.addEventListener('click', () => cue(nextItem, 0));
    bar.append(b);
  }
  bar.append(el('span', 'flex'));

  // Sermon timer
  const t = pres.stage.timer;
  const v = timerValue(t);
  const over = t.countDown && v < 0;
  const warn = t.countDown && v >= 0 && v < 5 * 60000 && (t.running || t.accumulated > 0);
  const started = t.running || t.accumulated > 0;
  const sermon = el('div', `sermon${over ? ' over' : ''}`);
  const run = el('button', `run${t.running ? ' on' : ''}${warn ? ' warn' : ''}${over ? ' over' : ''}`, [
    icon(t.running ? 'pause' : 'play'), el('span', 'st', t.running ? 'Running' : started ? 'Paused' : t.title || 'Sermon'), el('span', 'tm', formatDuration(v)),
  ]);
  run.id = 'sermonRun';
  run.title = t.running ? 'Pause the sermon timer' : 'Start the sermon timer';
  run.addEventListener('click', () => { (t.running ? pauseTimer : startTimer)(); renderBar(); });
  const menu = el('button', 'menu', icon('chevDown', 'chev'));
  menu.title = 'Sermon length and reset';
  menu.addEventListener('click', () => popMenu(menu, [
    ...[15, 20, 25, 30, 40, 45, 60].map((m) => ({
      label: `${m} minutes`, checked: t.durationMs === m * 60000,
      action: () => { Object.assign(t, { durationMs: m * 60000, countDown: true, accumulated: 0, running: false }); pushPres(); renderBar(); },
    })),
    '-',
    { label: 'Add 5 Minutes', action: () => { t.durationMs += 5 * 60000; pushPres(); renderBar(); } },
    { label: 'Reset', action: () => { resetTimer(); renderBar(); } },
  ]));
  sermon.append(run, menu);
  bar.append(sermon);

  // The three to reach for when something goes wrong. Always here, and held in while on.
  const cover = (label, on, cls, title, fn) => {
    const b = el('button', `btn${on ? ` ${cls} on-now` : ''}`, label);
    b.title = title;
    b.setAttribute('aria-pressed', String(Boolean(on)));
    b.addEventListener('click', () => fn());
    return b;
  };
  const logo = cover('Logo', pres.logoOn, 'covers', 'Show the logo instead of the slide', toggleLogo);
  const words = cover('Hide Text', pres.clear, 'covers', 'Hide the words, keep the background (Ctrl+Shift+C)', toggleClear);
  const black = cover('Blackout', pres.black, 'live', 'Black out the projector (Ctrl+K)', toggleBlack);
  const more = el('button', 'btn', ['More', icon('chevDown', 'chev')]);
  more.addEventListener('click', () => popMenu(more, [
    { label: 'Send Slides To', sub: SEND_MODES.map((m) => ({ label: m.label, checked: pres.mode === m.id, action: () => setSendMode(m.id) })) },
    '-',
    { label: 'Stage Message…', action: async () => {
      const text = await promptSheet({ title: 'Stage Message', message: 'Shown on the stage screen for the people up front. Leave empty to clear it.', value: pres.stage.message, ok: 'Send' });
      if (text != null) setStageMessage(text.trim());
    } },
  ]));
  bar.append(more, el('span', 'vr'), logo, words, black, el('span', 'vr'));

  if (isStreamShowingPresentation()) {
    const target = returnVideoInput();
    const back = el('button', 'btn', [icon('video'), `Back to ${target?.name || 'Camera'}`]);
    back.title = 'Stream back to the camera (Esc)';
    back.disabled = !target;
    back.addEventListener('click', backToCamera);
    bar.append(back);
  } else {
    const pgm = sw?.get(sw.pgm);
    const sign = el('span', 'cam-sign');
    if (sw?.ftb.on) {
      sign.classList.add('ftb');
      sign.append(icon('video'), 'Faded to Black');
    } else if (pgm) {
      sign.classList.toggle('on', sending()); // red only when it's going out
      sign.append(icon('video'), el('span', 'nm', `On ${pgm.name}`));
    } else sign.append(icon('video'), 'No Camera');
    bar.append(sign);
  }
  const go = el('button', 'btn prominent go-live', 'Go Live');
  go.title = 'Show what is in Preview (Enter)';
  go.disabled = !cued || Boolean(slideForwarder);
  go.addEventListener('click', takeCued);
  bar.append(go);
}

// ------------------------------------------------------------------ order of service

function addMenuItems() {
  return [
    { label: 'Song…', action: () => showDock('songs', true) },
    { label: 'Scripture…', action: () => showDock('bible', true) },
    { label: 'New Slides…', action: () => editEntry(null, 'text') },
    { label: 'From a Template…', action: addFromTemplate },
    { label: 'Sermon Deck', sub: sermonMenu() },
    { label: 'Video…', action: addVideo },
    { label: 'Countdown', sub: countdownMenu() },
  ];
}

const sermonMenu = () => [
  { label: 'Write Slides…', action: () => editEntry(null, 'sermon') },
  { label: 'Import PDF or PowerPoint…', action: addDeck },
];

const countdownMenu = () => [
  ...[1, 2, 3, 5, 10, 15].map((m) => ({ label: `${m} min`, action: () => addToSchedule({ type: 'countdown', minutes: m }) })),
  '-',
  { label: 'To a Time…', action: () => {
    // The next :00 or :30; the editor opens so it can be changed.
    const now = new Date();
    const next = ((Math.floor((now.getHours() * 60 + now.getMinutes()) / 30) + 1) * 30) % 1440;
    editEntry(addToSchedule({ type: 'countdown', toMinute: next }));
  } },
];

/** Mac SlideImporter: each page of the deck becomes a slide. */
async function addDeck() {
  try {
    const deck = await importDeck((n, count) => notice(count ? `Importing page ${n} of ${count}` : 'Opening the deck. PowerPoint files take a little longer.', 120000));
    if (!deck) return;
    addToSchedule({ type: 'deck', title: deck.title, slides: deck.slides });
    toast(`Added ${deck.title}: ${deck.slides.length} slide${deck.slides.length === 1 ? '' : 's'}`);
  } catch (e) {
    toast(String(e.message || e), true);
  } finally {
    notice('');
  }
}

/** Ready-made slides. The chosen one goes into the service and opens for its words to be changed. */
async function addFromTemplate() {
  let chosen = TEMPLATES[0];
  const grid = el('div', 'templates');
  const waiting = [];
  const cards = TEMPLATES.map((t) => {
    const c = Object.assign(el('canvas'), { width: 480, height: 270 });
    const item = itemFromSchedule({ id: t.id, ...entryFrom(t) });
    waiting.push(() => drawSlide(c.getContext('2d'), 480, 270, item.slides[0], { ...lookFor(item), t: 40 }));
    const b = el('button', 'template', [c, el('span', null, t.name)]);
    b.setAttribute('aria-pressed', String(t === chosen));
    b.addEventListener('click', () => {
      chosen = t;
      cards.forEach((x) => x.setAttribute('aria-pressed', String(x === b)));
    });
    b.addEventListener('dblclick', () => grid.closest('.sheet')?.querySelector('footer .prominent')?.click());
    return b;
  });
  grid.append(...cards);
  // One at a time, with a gap: the live picture is drawn on this thread too and mustn't stutter.
  const next = () => { waiting.shift()?.(); if (waiting.length) setTimeout(next, 40); };
  setTimeout(next, 0);
  const template = await sheet({
    title: 'Templates', message: 'Pick one, then change the words. You can change its background and font too.',
    body: grid, cls: 'template-sheet',
    buttons: [{ label: 'Cancel', value: null }, { label: 'Add to Service', value: () => chosen, kind: 'prominent' }],
  });
  if (template) editEntry(addToSchedule(entryFrom(template)));
}

/** A small picture of an item's first slide, drawn once for each look and words. */
const pictures = new Map();
function itemPicture(item) {
  const c = Object.assign(el('canvas', 'pic'), { width: 128, height: 72 });
  c.setAttribute('aria-hidden', 'true');
  if (!item?.slides.length) return c;
  const look = lookFor(item);
  const slide = item.slides[0];
  // The words would be too small to read. A clock and an imported page are worth seeing.
  const shown = slide.media || slide.video || item.kind === 'countdown' ? { ...slide, text: '', footer: '' } : null;
  const draw = () => drawSlide(c.getContext('2d'), 128, 72, shown, { ...look, t: 40, showText: Boolean(shown) });
  const loads = slide.media || slide.video || look.bg?.image || look.bg?.video;
  if (loads) { // comes from disk, so it may not be ready the first time
    draw();
    for (const wait of [300, 1500]) setTimeout(() => { if (c.isConnected) draw(); }, wait);
    return c;
  }
  const k = JSON.stringify([look, slide.countdown, slide.countdownTo]);
  let done = pictures.get(k);
  if (!done) {
    draw();
    done = Object.assign(el('canvas'), { width: 128, height: 72 });
    done.getContext('2d').drawImage(c, 0, 0);
    if (pictures.size > 200) pictures.clear();
    pictures.set(k, done);
  } else c.getContext('2d').drawImage(done, 0, 0);
  return c;
}

function renderSchedule() {
  const col = $('schedCol');
  if (!col) return;
  holdFocus(col);
  const scrolled = col.querySelector('.list')?.scrollTop || 0;
  col.replaceChildren();
  const head = el('div', 'pane-head');
  const add = el('button', 'menu-btn', [el('span', 'plus', '+'), 'Add', icon('chevDown', 'chev')]);
  add.addEventListener('click', () => popMenu(add, addMenuItems()));
  head.append(el('span', 'ttl', 'Order of Service'), el('span', 'cnt', schedule.length ? String(schedule.length) : ''), el('span', 'sp'), add);
  col.append(head);

  if (!schedule.length) {
    const build = el('div', 'build', [el('h3', null, 'Build this service'), el('p', null, 'Add what happens, in order. You can change it any time.')]);
    const choices = [
      ['music', 'Song', 'Lyrics from your library', () => showDock('songs', true)],
      ['book', 'Scripture', 'A reading, verse by verse', () => showDock('bible', true)],
      ['slides', 'Slides', 'Announcements and words', () => editEntry(null, 'text')],
      ['palette', 'Template', 'Welcome, giving, prayer…', addFromTemplate],
      ['sermon', 'Sermon deck', 'From PDF or PowerPoint, or write it', (b) => popMenu(b, sermonMenu())],
      ['video', 'Video', 'A clip from a file', addVideo],
      ['timer', 'Countdown', 'Before the service starts', (b) => popMenu(b, countdownMenu())],
    ];
    for (const [glyph, title, detail, fn] of choices) {
      const b = el('button', 'choice', [el('span', 'ic', icon(glyph)), el('div', null, [el('div', 'tt', title), el('div', 'dt', detail)]), icon('chevRight', 'chev')]);
      b.addEventListener('click', () => fn(b));
      build.append(b);
    }
    col.append(build);
    return;
  }

  const list = el('div', 'list');
  const out = slideIsOut();
  schedule.forEach((entry, idx) => {
    const item = itemFromSchedule(entry);
    const isLive = live?.item.scheduleId === entry.id;
    const isCued = !isLive && cued?.item.scheduleId === entry.id;
    const kind = KIND[entryKind(entry)] || KIND.text;
    const row = el('div', `sched-row${isLive ? (out ? ' live' : ' held') : isCued ? ' cued' : ''}`);
    row.dataset.k = `s-${entry.id}`;
    const meta = el('div', 'm', [icon(kind.glyph), `${item?.slides.length ?? 0} slide${item?.slides.length === 1 ? '' : 's'}`]);
    meta.title = kind.name;
    if (isLive) meta.append(el('span', 'flag', out ? 'Live' : 'Selected'));
    else if (isCued) meta.append(el('span', 'flag', 'Preview'));
    row.append(el('span', 'n', String(idx + 1)), itemPicture(item), el('div', 'bd', [el('div', 't', entryTitle(entry)), meta]));
    row.addEventListener('click', () => item && cue(item, 0));
    row.addEventListener('dblclick', () => {
      if (!item) return;
      cue(item, 0);
      takeCued();
    });
    row.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      popMenu({ x: e.clientX, y: e.clientY }, [
        { label: 'Edit…', action: () => editEntry(entry) },
        { label: 'Duplicate', action: () => { schedule.splice(idx + 1, 0, { ...structuredClone(entry), id: uid() }); saveSchedule(); } },
        '-',
        { label: 'Move Up', disabled: idx === 0, action: () => moveEntry(idx, -1) },
        { label: 'Move Down', disabled: idx === schedule.length - 1, action: () => moveEntry(idx, 1) },
        '-',
        { label: 'Delete', danger: true, action: () => deleteEntry(idx) },
      ]);
    });
    row.draggable = true;
    row.addEventListener('dragstart', (e) => e.dataTransfer.setData('text/x-entry', String(idx)));
    row.addEventListener('dragover', (e) => { if (e.dataTransfer.types.includes('text/x-entry')) e.preventDefault(); });
    row.addEventListener('drop', (e) => {
      const from = Number(e.dataTransfer.getData('text/x-entry'));
      if (Number.isNaN(from) || from === idx) return;
      const [moved] = schedule.splice(from, 1);
      schedule.splice(idx, 0, moved);
      saveSchedule();
    });
    list.append(row);
  });
  const more = el('button', 'menu-btn add-more', [el('span', 'plus', '+'), 'Add Item', icon('chevDown', 'chev')]);
  more.addEventListener('click', () => popMenu(more, addMenuItems()));
  list.append(more);
  col.append(list);
  walkRows(list, 'Order of Service');
  list.scrollTop = scrolled;
}

function moveEntry(i, d) {
  const j = i + d;
  if (j < 0 || j >= schedule.length) return;
  [schedule[i], schedule[j]] = [schedule[j], schedule[i]];
  saveSchedule();
}

async function deleteEntry(idx) {
  const entry = schedule[idx];
  if (!entry) return;
  if (live?.item.scheduleId === entry.id) {
    const ok = await confirmSheet({
      title: `Delete “${entryTitle(entry)}”?`,
      message: 'It is on the projector now. It stays on screen until you show something else.',
      ok: 'Delete', danger: true,
    });
    if (!ok) return;
  }
  removedEntry = { entry, index: idx };
  schedule.splice(idx, 1);
  if (cued?.item.scheduleId === entry.id) cued = null;
  saveSchedule();
  notice(`Deleted ${entryTitle(entry)} — Ctrl+Z to undo`, 8000);
}

/** Ctrl+Z on the Presentation page. Returns false when there is nothing to undo. */
export function undoScheduleRemoval() {
  if (!removedEntry) return false;
  schedule.splice(Math.min(removedEntry.index, schedule.length), 0, removedEntry.entry);
  notice(`Restored ${entryTitle(removedEntry.entry)}`, 3000);
  removedEntry = null;
  saveSchedule();
  return true;
}

function addToSchedule(entry, { cueIt = true } = {}) {
  const full = { id: uid(), ...entry };
  schedule.push(full);
  saveSchedule();
  if (cueIt) {
    const item = itemFromSchedule(full);
    if (item) cue(item, 0);
  }
  return full;
}

/** Mac addVideo: a video in the order of service plays once, with sound. */
async function addVideo() {
  try {
    const v = await importVideo('Choose a video to play from the service (it plays once, with sound)');
    if (v) addToSchedule({ type: 'video', title: v.title, media: v.name });
  } catch (e) {
    toast(`Couldn’t add the video: ${e.message || e}`, true);
  }
}

function saveSchedule() {
  saveData('schedule', schedule);
  if (live) {
    // Keep the live item in step with edits (it may have been renamed or re-split).
    const fresh = live.item.scheduleId ? itemFromSchedule(schedule.find((e) => e.id === live.item.scheduleId)) : null;
    if (fresh) live = { item: fresh, index: Math.min(live.index, fresh.slides.length - 1) };
    pres.next = nextSlideInfo();
    pushPres();
    playByItself();
  }
  if (cued?.item.scheduleId) {
    const fresh = itemFromSchedule(schedule.find((e) => e.id === cued.item.scheduleId));
    cued = fresh ? { item: fresh, index: Math.min(cued.index, fresh.slides.length - 1) } : null;
  }
  renderPresentation();
}

// ------------------------------------------------------------------ resource dock

function buildDock() {
  const dock = $('dock');
  dock.replaceChildren();
  const tabs = el('div', 'dock-tabs');
  const seg = segmented([
    { value: 'bible', label: 'Bible' }, { value: 'songs', label: 'Songs' }, { value: 'media', label: 'Media' }, { value: 'flyers', label: 'Flyers' },
  ], dockTab, (v) => showDock(v));
  seg.id = 'dockSeg';
  tabs.append(seg);
  const body = el('div', 'dock-body');
  body.id = 'dockBody';
  dock.append(tabs, body);
  renderDock();
}

function showDock(tab, focus = false) {
  dockTab = tab;
  if (tab === 'bible') openMissed();
  $('dockSeg')?.sync(tab);
  renderDock();
  if (focus) setTimeout(() => (tab === 'bible' ? $('refBox') : $('songFind'))?.focus(), 0);
}

function renderDock() {
  const body = $('dockBody');
  if (!body) return;
  holdFocus(body);
  body.replaceChildren();
  if (dockTab === 'bible') bibleDock(body);
  else if (dockTab === 'songs') songsDock(body);
  else if (dockTab === 'media') mediaDock(body);
  else flyersDock(body);
}

// ---- Bible

function bibleDock(body) {
  const bar = el('div', 'inbar');
  const row1 = el('div', 'row');
  const trans = el('button', 'trans-btn', [translation, icon('chevDown', 'chev')]);
  const choose = (code, label) => ({ label, checked: code === translation, action: () => { translation = code; lastChose = Date.now(); loadChapter(); if (bible.find) runFind(bible.find); } });
  trans.addEventListener('click', () => popMenu(trans, [
    ...translations.map((t) => choose(t, t)),
    ...(addedBibles().length ? ['-', ...addedBibles().map((b) => choose(b.code, `${b.code}  ${b.name}`))] : []),
    '-',
    { label: 'Add a Bible…', action: () => document.dispatchEvent(new CustomEvent('open-settings', { detail: 'library' })) },
  ]));
  const ref = el('input', 'ref-box');
  ref.id = 'refBox';
  ref.placeholder = 'Type a book, then Space…';
  ref.spellcheck = false;
  ref.value = bible.verses.length ? currentCitation() : '';
  ref.addEventListener('keydown', onRefKey);
  ref.addEventListener('input', () => { lastTyped = Date.now(); onRefInput(ref.value); });
  const browse = el('button', 'plain-btn', 'Browse');
  browse.addEventListener('click', () => popMenu(browse, [
    { heading: 'Old Testament' },
    ...books.slice(0, 39).map(bookMenu),
    '-',
    { heading: 'New Testament' },
    ...books.slice(39).map(bookMenu),
  ]));
  row1.append(trans, ref, browse);
  const find = el('div', 'find-box', [icon('search')]);
  const fin = el('input');
  fin.placeholder = 'Find words, e.g. faith hope love';
  fin.value = bible.find;
  fin.id = 'wordFind';
  fin.spellcheck = false;
  const clear = el('button', 'clear', icon('xCircle'));
  clear.title = 'Clear search';
  clear.hidden = !bible.find;
  const reset = () => { fin.value = ''; clear.hidden = true; runFind(''); };
  clear.addEventListener('click', () => { reset(); fin.focus(); });
  fin.addEventListener('input', () => {
    lastTyped = Date.now();
    clear.hidden = !fin.value;
    clearTimeout(findTimer);
    findTimer = setTimeout(() => runFind(fin.value), 160);
  });
  fin.addEventListener('keydown', (e) => { if (e.key === 'Enter') runFind(fin.value); if (e.key === 'Escape') reset(); });
  find.append(fin, clear);
  bar.append(row1, find);
  body.append(bar, listenBar(cueHeard));

  const list = el('div', 'verses');
  list.id = 'verseList';
  fillVerses(list);
  body.append(list);

  const foot = el('div', 'foot');
  const sel = selectedVerses();
  const lbl = el('div', null, [
    el('div', `sel-lbl${sel.length ? '' : ' none'}`, sel.length ? citation(sel) : 'No verse chosen'),
    el('div', 'sel-sub', sel.length ? 'Shift-click to choose more' : 'Click a verse to put it in Preview'),
  ]);
  lbl.style.minWidth = '0';
  const mode = segmented([{ value: 'full', label: 'Full Screen' }, { value: 'lowerThird', label: 'Lower Third' }],
    settings.scriptureSendMode || 'full', (v) => { applyScriptureSendMode(v); renderDock(); });
  foot.append(lbl, el('span', 'sp'), mode);
  if (settings.scriptureSendMode === 'lowerThird') {
    const ltBtn = el('button', 'btn plain', [icon('lowerThird'), icon('chevDown', 'chev')]);
    ltBtn.title = 'Lower third style';
    ltBtn.addEventListener('click', () => lowerThirdMenu(ltBtn));
    foot.append(ltBtn);
  }
  if (sel.length) {
    const remove = el('button', 'btn plain', 'Remove');
    remove.title = 'Clear the selection';
    remove.addEventListener('click', () => { bible.sel.clear(); renderDock(); });
    foot.append(remove);
  }
  const add = el('button', 'btn', 'Add to Service');
  add.disabled = !sel.length;
  add.addEventListener('click', () => {
    const verses = selectedVerses();
    if (!verses.length) return;
    const copyright = addedBible(translation)?.copyright;
    addToSchedule({ type: 'scripture', ref: citation(verses), translation, verses, ...(copyright && { copyright }) }, { cueIt: false });
    toast(`Added ${citation(verses)} to the service`);
  });
  foot.append(add);
  body.append(foot);
  list.querySelector('.verse.sel')?.scrollIntoView({ block: 'center' });
}

/** The search results, or the chapter showing. */
function fillVerses(list) {
  list.replaceChildren();
  if (bible.found) {
    if (bible.findProblem) list.append(nothing('search', 'The search didn’t work', bible.findProblem));
    else if (!bible.found.length) {
      list.append(addedBible(translation)?.kind === 'online'
        ? nothing('search', 'Can’t search this one', `${translation} is read online a chapter at a time. Type a reference, or choose another translation to search.`)
        : nothing('search', 'No verses found', `Nothing in ${translation} matches “${bible.find}”. For a reference like John 3:16, use the box above.`));
    }
    for (const v of bible.found) {
      const r = el('div', 'verse wide', [el('span', 'vn', verseRef(v)), el('span', 'vt', v.text)]);
      r.dataset.k = `f-${v.book}-${v.chapter}-${v.verse}`;
      r.addEventListener('click', async () => {
        const focused = document.activeElement === r;
        leaveFind();
        bible.book = v.book;
        bible.chapter = v.chapter;
        await loadChapter([v.verse]);
        if (!focused) return;
        // The chapter took the place of the results: stay on the verse that was chosen.
        $('verseList')?.querySelector('.verse.sel')?.focus({ preventScroll: true });
        entered = { k: `v-${v.verse}`, item: cued?.item, index: cued?.index };
      });
      list.append(r);
    }
  } else if (bible.loading) {
    list.append(nothing('book', `Getting ${bible.book} ${bible.chapter}`, `${translation} is read online.`));
  } else if (bible.problem) {
    list.append(nothing('book', `${bible.book} ${bible.chapter} isn’t available`, bible.problem));
  } else if (!bible.verses.length) {
    list.append(nothing('book', 'Type a reference', 'For example John 3:16 or Psalm 23. Space moves on to the chapter and verse. Enter puts it in Preview, Enter again takes it live.'));
  } else {
    for (const v of bible.verses) {
      const r = el('div', `verse${bible.sel.has(v.verse) ? ' sel' : ''}`, [el('span', 'vn', String(v.verse)), el('span', 'vt', v.text)]);
      r.dataset.v = String(v.verse);
      r.dataset.k = `v-${v.verse}`;
      r.addEventListener('click', (e) => selectVerse(v.verse, e));
      r.addEventListener('dblclick', () => { selectVerse(v.verse, {}); takeCued(); });
      list.append(r);
    }
  }
  walkRows(list, bible.found ? 'Search results' : 'Verses');
}

function lowerThirdMenu(anchor) {
  const lt = pres.lowerThird;
  const set = (patch) => { Object.assign(lt, patch); pushPres(); };
  popMenu(anchor, [
    { heading: 'Position' },
    { label: 'Left', checked: lt.position === 'left', action: () => set({ position: 'left' }) },
    { label: 'Centre', checked: lt.position !== 'left', action: () => set({ position: 'centre' }) },
    '-',
    { heading: 'Size' },
    ...[['small', 'Small'], ['medium', 'Medium'], ['large', 'Large']].map(([v, l]) => ({ label: l, checked: lt.size === v, action: () => set({ size: v }) })),
    '-',
    { label: 'Show Reference', checked: lt.showsReference, action: () => set({ showsReference: !lt.showsReference }) },
    { label: 'Background', sub: [0.6, 0.75, 0.85, 1].map((o) => ({ label: `${Math.round(o * 100)}%`, checked: lt.opacity === o, action: () => set({ opacity: o }) })) },
  ]);
}

/** Rows reached with Tab and walked with Up and Down. Enter puts one in Preview, Enter again takes it live. */
function walkRows(list, label) {
  const all = () => [...list.querySelectorAll('[data-k]')];
  const rows = all();
  list.setAttribute('role', rows.length ? 'listbox' : 'presentation');
  list.setAttribute('aria-label', label);
  const start = rows.find((r) => r.matches('.sel, .cued')) || rows.find((r) => r.matches('.live, .held')) || rows[0];
  for (const r of rows) {
    r.tabIndex = r === start ? 0 : -1;
    r.setAttribute('role', 'option');
    r.setAttribute('aria-selected', String(r.matches('.sel, .cued')));
  }
  if (list.dataset.walk) return;
  list.dataset.walk = '1';
  list.addEventListener('click', (e) => {
    const row = e.target.closest('[data-k]');
    if (row) entered = { k: row.dataset.k, item: cued?.item, index: cued?.index };
  });
  list.addEventListener('keydown', (e) => {
    const row = e.target;
    if (!row.dataset.k || e.ctrlKey || e.altKey) return;
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      const now = all();
      const to = now[now.indexOf(row) + (e.key === 'ArrowDown' ? 1 : -1)];
      if (!to) return;
      row.tabIndex = -1;
      to.tabIndex = 0;
      to.focus();
    } else if (e.key === 'Enter') {
      e.preventDefault();
      e.stopPropagation();
      if (e.repeat) return; // a held key must not run on from Preview to live
      const again = !e.shiftKey && cued && entered?.k === row.dataset.k && entered.item === cued.item && entered.index === cued.index;
      if (again) {
        entered = null;
        takeCued();
      } else row.dispatchEvent(new MouseEvent('click', { bubbles: true, shiftKey: e.shiftKey }));
    }
  });
}

function bookMenu(b) {
  const n = Math.min(150, b.chapters || 1);
  return {
    label: b.name,
    sub: Array.from({ length: n }, (_, i) => ({ label: `Chapter ${i + 1}`, action: () => { leaveFind(); bible.book = b.name; bible.chapter = i + 1; loadChapter([1]); } })),
  };
}

function nothing(glyph, title, text) {
  return el('div', 'nothing', [el('span', 'big', icon(glyph)), el('b', null, title), el('span', null, text)]);
}

function currentCitation() {
  const sel = selectedVerses();
  return sel.length ? citation(sel) : `${bible.book} ${bible.chapter}`;
}

function selectedVerses() {
  return bible.verses.filter((v) => bible.sel.has(v.verse));
}

function selectVerse(n, e) {
  lastChose = Date.now();
  if (e.shiftKey && bible.anchor != null) {
    const [a, b] = [Math.min(bible.anchor, n), Math.max(bible.anchor, n)];
    bible.sel = new Set(bible.verses.filter((v) => v.verse >= a && v.verse <= b).map((v) => v.verse));
  } else if (e.ctrlKey || e.metaKey) {
    if (bible.sel.has(n)) bible.sel.delete(n); else bible.sel.add(n);
    bible.anchor = n;
  } else {
    bible.sel = new Set([n]);
    bible.anchor = n;
  }
  cueBibleSelection();
  renderDock();
}

/** One verse cues the whole chapter at that verse; several cue just those verses. */
function cueBibleSelection() {
  const sel = selectedVerses();
  if (!sel.length || !bible.verses.length) return;
  if (sel.length === 1) {
    const all = bible.verses;
    const item = scriptureItem({ ref: `${bible.book} ${bible.chapter}:${all[0].verse}-${all[all.length - 1].verse}`, translation, verses: all });
    cue(item, all.indexOf(sel[0]));
  } else cue(scriptureItem({ ref: citation(sel), translation, verses: sel }), 0);
}

/** Reads the chapter showing. False when another one was asked for meanwhile. */
let chapterRequest = 0;
async function fetchChapter() {
  const request = ++chapterRequest;
  if (addedBible(translation)?.kind === 'online') {
    Object.assign(bible, { verses: [], problem: '', loading: true });
    bible.sel.clear();
    if (dockTab === 'bible') renderDockKeepingFocus();
  }
  const { verses, problem } = await readChapter(translation, bible.book, bible.chapter);
  if (request !== chapterRequest) return false;
  Object.assign(bible, { verses, problem, loading: false });
  return true;
}

/** Goes to a passage the preacher mentioned, cued in Preview: a verse with its chapter, or just the range. */
async function cueHeard({ book, chapter, start, end }) {
  const typing = document.activeElement === $('refBox');
  leaveFind();
  Object.assign(bible, { book, chapter });
  const first = start || 1;
  await loadChapter(Array.from({ length: (end || first) - first + 1 }, (_, i) => first + i));
  if (typing) $('refBox')?.select(); // the box was redrawn; the next thing typed replaces the reference
}

// ---- Following the preacher (the Mac's VerseFollower.swift). It never interrupts the
// operator, and never lifts Blackout, Hide Text or the logo.

/** How long the operator must have stopped typing. */
const TYPING_PAUSE = 3000;
/** A passage must stay the same this long before it goes live: "John 3" is often on its way to "John 3:16". */
const SETTLE = 1200;
/** A passage that couldn't go live by then is old news. */
const TOO_LATE = 8000;
let lastTyped = 0; // in the reference or search box
let lastChose = 0; // a verse or translation
let followed = null; // the finder's passage acted on last
let sentLive = null; // what this put on the screen last
let ticket = 0;
const pause = (ms) => new Promise((r) => setTimeout(r, ms));
const following = () => listening.on && listening.verses && settings.listenMode !== 'suggest';

onListening(() => {
  const latest = listening.on && listening.verses ? listening.finder?.latest || null : null;
  if (latest === followed) return;
  followed = latest;
  sentLive = null;
  ticket++;
  if (latest && following()) follow(latest);
});

async function follow(passage) {
  const mine = ticket;
  const heard = Date.now();
  const onScreen = live?.item;
  while (dockTab === 'bible' && Date.now() - lastTyped < TYPING_PAUSE) await pause(100);
  if (mine !== ticket || !following()) return;
  if (dockTab === 'bible') cueHeard(passage);
  await goLive(passage, mine, heard, onScreen);
}

async function goLive(passage, mine, heard, onScreen) {
  if (settings.listenMode !== 'live' || onProjector() || !mayGoLive(passage)) return;
  const opened = Date.now();
  const code = translation;
  const [{ verses }] = await Promise.all([readChapter(code, passage.book, passage.chapter), pause(SETTLE)]);
  // Anything the operator did meanwhile stands.
  if (mine !== ticket || !following() || settings.listenMode !== 'live' || onProjector() || Date.now() - heard > TOO_LATE
    || lastTyped > opened || lastChose > opened || code !== translation || live?.item !== onScreen
    || pres.black || pres.clear || pres.logoOn) return;
  const range = passage.end ? verses.filter((v) => v.verse >= passage.start && v.verse <= passage.end) : verses;
  const at = range.findIndex((v) => v.verse >= passage.start);
  if (at < 0) return;
  sentLive = passage;
  const ref = passage.end ? citation(range) : `${passage.book} ${passage.chapter}:${verses[0].verse}-${verses.at(-1).verse}`;
  takeItem(scriptureItem({ ref, translation: code, verses: range }), at);
}

/** Verses heard while another tab was open. */
function openMissed() {
  if (followed && following()) cueHeard(followed);
}

/** "Read that in the ASV." */
translationHeard.act = (code) => {
  if (!following() || code === translation || !(translations.includes(code) || addedBible(code))) return;
  translation = code;
  if (dockTab === 'bible') loadChapter(bible.sel.size ? [...bible.sel].sort((a, b) => a - b) : undefined);
  // What's on the screen changes too, if it was put there by this.
  if (sentLive && sentLive === followed) goLive(sentLive, ++ticket, Date.now(), live?.item);
};

/** The church added or removed a Bible in Settings. */
export async function biblesChanged() {
  await loadAdded();
  if (!translations.includes(translation) && !addedBible(translation)) translation = translations.includes('KJV') ? 'KJV' : translations[0];
  loadChapter();
}

async function loadChapter(select) {
  if (!(await fetchChapter())) return;
  const { verses } = bible;
  bible.sel = new Set(select || []);
  bible.anchor = select?.[0] ?? null;
  if (select?.length) cueBibleSelection();
  if (dockTab === 'bible') {
    renderDock();
    const ref = $('refBox');
    if (ref && document.activeElement !== ref) ref.value = verses.length ? currentCitation() : `${bible.book} ${bible.chapter}`;
  }
}

let refTimer;
function onRefInput(text) {
  refReady = null;
  clearTimeout(refTimer);
  refTimer = setTimeout(async () => {
    const q = parseReference(text, books.map((b) => b.name));
    if (!q) return;
    leaveFind();
    const changed = q.book !== bible.book || q.chapter !== bible.chapter || !bible.verses.length;
    bible.book = q.book;
    bible.chapter = q.chapter;
    const hasVerse = /:\s*\d/.test(text);
    const range = [];
    if (hasVerse) for (let v = q.start; v <= Math.min(q.end, q.start + 200); v++) range.push(v);
    if (changed && !(await fetchChapter())) return;
    bible.sel = new Set(range.filter((v) => bible.verses.some((x) => x.verse === v)));
    bible.anchor = range[0] ?? null;
    if (bible.sel.size) cueBibleSelection();
    renderDockKeepingFocus();
  }, 160);
}

function renderDockKeepingFocus() {
  const ref = $('refBox');
  const val = ref?.value;
  const pos = ref?.selectionStart;
  renderDock();
  const r2 = $('refBox');
  if (r2 && val != null) {
    r2.value = val;
    r2.focus();
    r2.setSelectionRange(pos, pos);
  }
}

/** Space steps book → chapter → verse; Enter puts it in Preview, Enter again takes it live. */
function onRefKey(e) {
  const box = e.target;
  if (e.key === 'Enter') {
    e.preventDefault();
    clearTimeout(refTimer);
    const q = parseReference(box.value, books.map((b) => b.name));
    if (!q) return;
    leaveFind();
    (async () => {
      bible.book = q.book;
      bible.chapter = q.chapter;
      if (!(await fetchChapter())) return;
      const hasVerse = /:\s*\d/.test(box.value);
      const pick = [];
      for (let v = hasVerse ? q.start : 1; v <= (hasVerse ? q.end : 1); v++) pick.push(v);
      bible.sel = new Set(pick);
      bible.anchor = pick[0];
      // Only what was asked for goes live, never whatever was cued before.
      if (selectedVerses().length) {
        const wanted = `${translation} ${bible.book} ${bible.chapter}:${pick.join()}`;
        const again = refReady === wanted;
        cueBibleSelection();
        if (again) {
          takeCued();
          notice('');
        } else notice('In Preview. Press Enter again to take it live.', 5000);
        refReady = again ? null : wanted;
      } else toast(bible.problem || `${bible.book} ${bible.chapter} doesn’t have that verse.`, true);
      renderDock();
      $('refBox')?.focus();
      $('refBox')?.select(); // the next thing typed replaces it
    })();
    return;
  }
  if (e.key === ' ') {
    const v = box.value;
    // "joh" + Space → "John "; "John 3" + Space → "John 3:"
    if (/^\s*\d?\s*[a-z][a-z .]*$/i.test(v.trim()) && !/\d\s*$/.test(v.replace(/^\s*\d\s*/, ''))) {
      const book = resolveBook(v.trim(), books.map((b) => b.name));
      if (book) {
        e.preventDefault();
        box.value = `${book} `;
      }
    } else if (/\s\d+$/.test(v) && !v.includes(':')) {
      e.preventDefault();
      box.value = `${v}:`;
    }
  }
  if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
    e.preventDefault();
    const cur = bible.anchor ?? 0;
    const idx = bible.verses.findIndex((x) => x.verse === cur);
    const next = bible.verses[Math.max(0, Math.min(bible.verses.length - 1, idx + (e.key === 'ArrowDown' ? 1 : -1)))];
    if (next) {
      selectVerse(next.verse, {});
      $('refBox')?.focus();
    }
  }
}

let findTimer;
let findRequest = 0;

/** Back to the chapter, dropping any search still on its way. */
function leaveFind() {
  clearTimeout(findTimer);
  findRequest++;
  Object.assign(bible, { find: '', found: null, findProblem: '' });
}

/** Searches as you type. Only the list is redrawn, so the box keeps its cursor. */
async function runFind(text) {
  leaveFind();
  const request = findRequest;
  bible.find = text.trim();
  if (bible.find) {
    let found = [];
    let problem = '';
    try {
      found = await invoke('bible_search', { translation, text: bible.find, limit: 100 });
    } catch (e) {
      problem = String(e.message || e);
    }
    if (request !== findRequest) return;
    bible.found = found;
    bible.findProblem = problem;
  }
  const list = $('verseList');
  if (!list) return;
  fillVerses(list);
  list.scrollTop = 0;
}

// ---- Songs

function songsDock(body) {
  const bar = el('div', 'inbar');
  const row = el('div', 'row');
  const find = el('div', 'find-box', [icon('search')]);
  find.style.flex = '1';
  const fin = el('input');
  fin.id = 'songFind';
  fin.placeholder = 'Find a song by title, words or author';
  fin.value = songQuery;
  fin.addEventListener('input', () => {
    songQuery = fin.value;
    renderSongList();
  });
  find.append(fin);
  const add = el('button', 'btn', [icon('plus'), 'Add Songs', icon('chevDown', 'chev')]);
  add.addEventListener('click', () => popMenu(add, [
    { label: 'New Song…', action: () => editSong(null) },
    { label: 'Find Lyrics Online…', action: () => findOnline(songQuery) },
    '-',
    { label: 'Import Song Files…', action: importSongFiles },
    { label: 'Import from EasyWorship…', action: importEasyWorship },
  ]));
  row.append(find, add);
  bar.append(row);
  const list = el('div', 'lib-list');
  list.id = 'songList';
  const foot = el('div', 'foot');
  foot.id = 'songFoot';
  body.append(bar, list, foot);
  renderSongList();
}

function renderSongList() {
  const list = $('songList');
  if (!list) return;
  holdFocus(list);
  list.replaceChildren();
  const found = searchSongs(songs, songQuery);
  for (const song of found) {
    const first = String(song.lyrics || '').split('\n').map((l) => l.trim()).find((l) => l && !/^(verse|chorus|bridge|pre-?chorus|tag|intro|outro)\b/i.test(l)) || '';
    const r = el('div', `lib-row${songSel === song.id ? ' sel' : ''}`, [
      icon('music'),
      el('div', 'bd', [el('div', 't', song.title), el('div', 'm', [song.author, song.ccli && `CCLI ${song.ccli}`].filter(Boolean).join(' · ')), el('div', 'first', first)]),
    ]);
    r.dataset.k = `song-${song.id}`;
    r.addEventListener('click', () => {
      songSel = song.id;
      cue(songItem(song), 0);
      renderSongList();
    });
    r.addEventListener('dblclick', () => {
      cue(songItem(song), 0);
      takeCued();
    });
    r.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      popMenu({ x: e.clientX, y: e.clientY }, [
        { label: 'Add to Service', action: () => addSongToService(song) },
        { label: 'Edit…', action: () => editSong(song) },
        '-',
        { label: 'Delete', danger: true, action: () => deleteSong(song) },
      ]);
    });
    list.append(r);
  }
  walkRows(list, 'Songs');
  if (!found.length) list.append(nothing('music', songs.length ? 'No songs match' : 'No songs yet', songs.length ? 'Try fewer words, or look for it online.' : 'Click Add Songs to write, find or import some.'));
  if (!found.length && songQuery.trim()) {
    const online = el('button', 'btn', [icon('search'), `Find “${songQuery.trim()}” Online`]);
    online.style.cssText = 'display:flex;margin:0 auto';
    online.addEventListener('click', () => findOnline(songQuery));
    list.append(online);
  }
  const foot = $('songFoot');
  foot.replaceChildren();
  const song = songs.find((s) => s.id === songSel);
  foot.append(el('div', null, [
    el('div', `sel-lbl${song ? '' : ' none'}`, song ? song.title : 'No song chosen'),
    el('div', 'sel-sub', song ? 'Double-click to show it now' : 'Click a song to put it in Preview'),
  ]), el('span', 'sp'));
  if (song) {
    const edit = el('button', 'btn plain', 'Edit…');
    edit.addEventListener('click', () => editSong(song));
    foot.append(edit);
  }
  const add = el('button', 'btn', 'Add to Service');
  add.disabled = !song;
  add.addEventListener('click', () => addSongToService(song));
  foot.append(add);
}

// ---- Songs from elsewhere (Mac ResourceDock online search and SongImport)

/** Search LRCLIB, choose one, check the words in the editor, then save. */
async function findOnline(text = '') {
  const box = Object.assign(el('input', 'tf'), { value: text.trim(), placeholder: 'Title, artist or a line of the song', spellcheck: false });
  const list = el('div', 'lib-list online-list');
  const status = el('p', 'hint', 'Lyrics come from LRCLIB, a free public library. Check the words before Sunday, and make sure your church is licensed to show them.');
  let request = 0;
  let chosen = null;
  let close;
  const search = async () => {
    const q = box.value.trim();
    if (!q) return;
    const mine = ++request;
    list.replaceChildren(nothing('search', 'Searching…', ''));
    let found = [];
    let problem = '';
    try {
      found = onlineResults(await invoke('lyrics_search', { query: q }));
    } catch (e) {
      problem = String(e.message || e);
    }
    if (mine !== request) return;
    list.replaceChildren(...found.map((r) => {
      const row = el('div', 'lib-row', [icon('music'), el('div', 'bd', [el('div', 't', r.title), el('div', 'm', [r.artist, r.album].filter(Boolean).join(' · ')), el('div', 'first', r.lyrics.split('\n').find((l) => l.trim()) || '')])]);
      row.addEventListener('click', () => { chosen = r; close('chosen'); });
      return row;
    }));
    if (problem) list.append(nothing('search', 'The search didn’t work', problem));
    else if (!found.length) list.append(nothing('search', 'Nothing found', 'Try the title with the artist’s name, or fewer words.'));
  };
  box.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); e.stopPropagation(); search(); } });
  const go = el('button', 'btn', 'Search');
  go.addEventListener('click', search);
  const row = el('div', 'online-row', [box, go]);
  await sheet({
    title: 'Find Lyrics Online', body: el('div', null, [row, list, status]), width: 620,
    buttons: [{ label: 'Cancel', value: null }],
    onOpen: (_, c) => { close = c; search(); },
  });
  if (chosen) editSong(null, null, songFromOnline(chosen));
}

async function importSongs(paths) {
  try {
    const { songs: found, problems } = await invoke('songs_import', { paths });
    const { added, existing } = addSongs(found);
    const parts = [`Added ${added} song${added === 1 ? '' : 's'}.`];
    if (existing) parts.push(`${existing} ${existing === 1 ? 'was' : 'were'} already in the library.`);
    toast([...parts, ...problems.slice(0, 3)].join(' '), problems.length > 0);
  } catch (e) {
    toast(String(e.message || e), true);
  }
}

export async function importSongFiles() {
  const paths = await invoke('pick_files', {
    title: 'Choose song files: OpenLyrics, SongSelect or plain text', filters: [{ name: 'Songs', extensions: ['xml', 'usr', 'txt', 'db'] }], directory: null,
  });
  if (paths?.length) importSongs(paths);
}

/** EasyWorship 6 and 7: this PC's library if it has one, or a folder copied from another. */
export async function importEasyWorship() {
  let folder = await invoke('easyworship_folder').catch(() => null);
  const ok = await sheet({
    title: 'Import from EasyWorship', cls: 'alert-sheet',
    message: folder ? `Found your EasyWorship songs in ${folder}. They are copied; EasyWorship isn’t changed.`
      : 'EasyWorship isn’t on this PC. Choose the folder that has Songs.db and SongWords.db, copied from the PC that has it.',
    buttons: [{ label: 'Cancel', value: null }, folder && { label: 'Choose Another Folder…', value: 'pick' }, { label: folder ? 'Import Songs' : 'Choose Folder…', value: folder ? 'go' : 'pick', kind: 'prominent' }].filter(Boolean),
  });
  if (!ok) return;
  if (ok === 'pick') folder = await invoke('pick_folder', { title: 'Choose the folder with Songs.db' });
  if (folder) importSongs([folder]);
}

function addSongToService(song) {
  addToSchedule({ type: 'song', songId: song.id }, { cueIt: false });
  toast(`Added “${song.title}” to the service`);
}

async function deleteSong(song) {
  const ok = await confirmSheet({ title: `Delete “${song.title}”?`, message: 'It is removed from the song library and from this service.', ok: 'Delete', danger: true });
  if (!ok) return;
  songs = songs.filter((s) => s.id !== song.id);
  deletedSongs = [...deletedSongs.filter((d) => d.id !== song.id), { id: song.id, at: nowIso() }];
  schedule = schedule.filter((e) => e.songId !== song.id);
  libraryChanged();
  saveSchedule();
  renderDock();
}

// ---- Media (motion backgrounds and pictures)

function mediaDock(body) {
  const bar = el('div', 'inbar');
  const row = el('div', 'row');
  row.append(el('span', 'sel-sub', 'Backgrounds go behind the words. Click one to put it in Preview on its own.'), el('span', 'grow'));
  const pic = el('button', 'btn', [icon('plus'), 'Add Picture…']);
  pic.addEventListener('click', () => pickImages(async (files) => {
    const lib = await loadData('media-library', []);
    for (const f of files) lib.push({ id: uid(), name: f.name.replace(/\.[^.]+$/, ''), image: await imageToDataUrl(f, 1920, 1080) });
    saveData('media-library', lib);
    mediaLibrary = lib;
    renderDock();
  }));
  // Mac Import…: your own pictures and videos, as backgrounds. Videos loop, muted.
  const vid = el('button', 'btn', [icon('plus'), 'Add Video…']);
  vid.addEventListener('click', async () => {
    try {
      const v = await importVideo('Choose a video background (it loops, without sound)');
      if (!v) return;
      const lib = await loadData('media-library', []);
      lib.push({ id: uid(), name: v.title, video: v.name });
      saveData('media-library', lib);
      mediaLibrary = lib;
      renderDock();
    } catch (e) {
      toast(`Couldn’t add the video: ${e.message || e}`, true);
    }
  });
  row.append(pic, vid);
  bar.append(row);
  const grid = el('div', 'thumbs');
  const all = [...ARTWORKS.map((a) => ({ id: `art-${a.id}`, name: a.title, bg: currentArt(a.id), art: true })),
    ...BACKGROUNDS.map((b) => ({ id: b.id, name: b.name, bg: b.id })), ...mediaLibrary.map((m) => ({ id: m.id, name: m.name, bg: m.video ? { video: m.video } : { image: m.image }, own: m }))];
  for (const m of all) {
    const c = el('canvas');
    c.width = 320;
    c.height = 180;
    drawBackground(c.getContext('2d'), 320, 180, m.bg, m.art ? 40 : 6);
    if (m.own) for (const ms of [250, 800, 2000]) setTimeout(() => drawBackground(c.getContext('2d'), 320, 180, m.bg, 6), ms);
    const sel = cued?.item.kind === 'media' && cued.item.key === `media:${m.id}`;
    const cell = el('div', `thumb${sel ? ' sel' : ''}`, [c, el('div', 'cap', m.art ? [m.name, el('span', 'kind', 'Art')] : m.name)]);
    cell.dataset.k = `m-${m.id}`;
    const item = { key: `media:${m.id}`, kind: 'media', title: m.name, subtitle: '', bg: m.bg, slides: [{ label: m.name, title: m.name, text: '', type: 'media' }] };
    cell.addEventListener('click', () => { cue(item, 0); renderDock(); });
    cell.addEventListener('dblclick', () => { cue(item, 0); takeCued(); });
    cell.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      popMenu({ x: e.clientX, y: e.clientY }, [
        { label: 'Use for Songs', action: () => setTheme('song', m.bg) },
        { label: 'Use for Scripture', action: () => setTheme('scripture', m.bg) },
        { label: 'Use for Everything Else', action: () => setTheme('other', m.bg) },
        ...(m.own ? ['-', { label: 'Remove', danger: true, action: () => { mediaLibrary = mediaLibrary.filter((x) => x.id !== m.id); saveData('media-library', mediaLibrary); renderDock(); } }] : []),
      ]);
    });
    grid.append(cell);
  }
  body.append(bar, grid);
  walkRows(grid, 'Backgrounds');
}
let mediaLibrary = [];

/** The version of a design already in use, so its tile shows that one. */
function currentArt(id) {
  for (const bg of [pres.slide?.bg, pres.bg, settings.themes?.scripture?.bg, settings.themes?.song?.bg, settings.themes?.other?.bg]) {
    if (bg && typeof bg === 'object' && bg.art === id) return bg;
  }
  return artwork(id);
}

/** Menu items for the eight signature designs. */
export function artMenuItems(current, choose) {
  return ARTWORKS.map((a) => ({
    label: a.title,
    checked: current?.art === a.id,
    action: () => choose(current?.art === a.id ? current : currentArt(a.id)),
  }));
}

/** The version before the last "Draw a New One", per design, so a favourite isn't lost. */
const previousArt = new Map();
/** Colours for a piece of art, and a button that draws a new one (Mac ArtworkControls). */
export function artControls(art, onChange) {
  const info = artworkInfo(art.art);
  const colours = el('select');
  info.palettes.forEach((name, i) => colours.append(new Option(name, String(i))));
  colours.value = String(Math.min(Math.max(0, art.palette || 0), info.palettes.length - 1));
  colours.title = 'Colours';
  colours.addEventListener('change', () => onChange({ ...art, palette: Number(colours.value) }));
  const again = el('button', 'btn', 'Draw a New One');
  again.title = 'Draw this design again, differently. It’s saved with your slides.';
  again.addEventListener('click', () => { previousArt.set(art.art, art); onChange(newVersion(art)); });
  const out = el('div', 'fmtbar', [colours, again]);
  const prev = previousArt.get(art.art);
  if (prev && prev.seed !== art.seed) {
    const back = el('button', 'btn', 'Go Back');
    back.title = 'Bring back the one before';
    back.addEventListener('click', () => { previousArt.delete(art.art); onChange(prev); });
    out.append(back);
  }
  return out;
}
export { artworkStyle };

function setTheme(key, bg) {
  settings.themes[key] = { ...settings.themes[key], bg };
  saveSettings();
  toast(`${bgName(bg)} is now the ${key === 'other' ? 'default' : key} background`);
  renderPresentation();
}

// ---- Flyers (announcement pictures)

function flyersDock(body) {
  const bar = el('div', 'inbar');
  const row = el('div', 'row');
  row.append(el('span', 'sel-sub', 'Announcement pictures, shown full screen.'), el('span', 'grow'));
  const add = el('button', 'btn', [icon('plus'), 'Add Flyers…']);
  add.addEventListener('click', () => pickImages(async (files) => {
    for (const f of files) {
      const name = `flyers/${uid()}.png`;
      await saveMedia(name, f);
      flyers.push({ id: uid(), name: f.name.replace(/\.[^.]+$/, ''), media: name, url: URL.createObjectURL(f) });
    }
    saveData('flyers', flyers.map(({ url, ...f }) => f));
    renderDock();
  }));
  row.append(add);
  bar.append(row);
  if (!flyers.length) {
    body.append(bar, nothing('photo', 'No flyers yet', 'Add pictures of this week’s announcements. Click one to put it in Preview.'));
    return;
  }
  const grid = el('div', 'thumbs');
  for (const f of flyers) {
    const img = el('img');
    img.alt = f.name;
    if (f.url) img.src = f.url;
    else import('./media.js').then(({ mediaUrl }) => mediaUrl(f.media)).then((u) => { f.url = u; img.src = u; });
    const item = { key: `flyer:${f.id}`, kind: 'deck', title: f.name, subtitle: '', slides: [{ label: f.name, title: f.name, text: '', media: f.media, type: 'deck' }] };
    const sel = cued?.item.key === item.key;
    const cell = el('div', `thumb${sel ? ' sel' : ''}`, [img, el('div', 'cap', f.name)]);
    cell.dataset.k = `fl-${f.id}`;
    cell.addEventListener('click', () => { cue(item, 0); renderDock(); });
    cell.addEventListener('dblclick', () => { cue(item, 0); takeCued(); });
    cell.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      popMenu({ x: e.clientX, y: e.clientY }, [
        { label: 'Add to Service', action: () => addToSchedule({ type: 'deck', title: f.name, slides: [{ label: f.name, text: '', media: f.media }] }, { cueIt: false }) },
        '-',
        { label: 'Remove', danger: true, action: () => { flyers = flyers.filter((x) => x !== f); saveData('flyers', flyers.map(({ url, ...x }) => x)); renderDock(); } },
      ]);
    });
    grid.append(cell);
  }
  const foot = el('div', 'foot');
  const all = el('button', 'btn', 'Add All to Service');
  all.addEventListener('click', () => {
    addToSchedule({ type: 'deck', title: 'Announcements', slides: flyers.map((f) => ({ label: f.name, text: '', media: f.media })) }, { cueIt: false });
    toast('Added the flyers to the service');
  });
  const loop = el('button', 'btn', 'Add as a Loop');
  loop.title = 'Each flyer shows for 10 seconds, round and round, while the item is live';
  loop.addEventListener('click', () => {
    addToSchedule({ type: 'deck', title: 'Announcements', autoAdvance: 10, slides: flyers.map((f) => ({ label: f.name, text: '', media: f.media })) }, { cueIt: false });
    toast('Added a loop of the flyers to the service');
  });
  foot.append(el('span', 'sp'), all, loop);
  body.append(bar, grid, foot);
  walkRows(grid, 'Flyers');
}

function pickImages(fn) {
  const pick = $('filePick');
  pick.accept = 'image/*';
  pick.multiple = true;
  pick.onchange = () => {
    const files = [...pick.files];
    pick.value = '';
    pick.multiple = false;
    if (files.length) fn(files);
  };
  pick.click();
}

// ------------------------------------------------------------------ projector + preview panes

let liveCtx;
let cuedCtx;
let busCtx;

function buildPanes() {
  const lp = $('livePane');
  const lhead = el('div', 'p-head');
  lhead.id = 'liveHead';
  const proj = el('div', 'proj');
  proj.id = 'liveProj';
  const c = el('canvas');
  c.width = 960;
  c.height = 540;
  proj.append(c);
  const hint = el('div', 'hint-line', 'Pick a verse or a song, check it in Preview, then press Go Live.');
  hint.id = 'liveHint';
  lp.append(lhead, proj, hint);
  liveCtx = c.getContext('2d');

  const pp = $('prevPane');
  const phead = el('div', 'p-head');
  phead.id = 'prevHead';
  const pproj = el('div', 'proj cued');
  pproj.id = 'prevProj';
  const c2 = el('canvas');
  c2.width = 640;
  c2.height = 360;
  pproj.append(c2);
  pproj.addEventListener('dblclick', takeCued);
  const rows = el('div', 'slide-rows');
  rows.id = 'slideRows';
  pp.append(phead, pproj, rows);
  cuedCtx = c2.getContext('2d');
}

function stepButtons(onPrev, onNext, canPrev, canNext) {
  const p = el('button', 'step', icon('chevLeft'));
  p.title = 'Previous slide';
  p.disabled = !canPrev;
  p.addEventListener('click', onPrev);
  const n = el('button', 'step', icon('chevRight'));
  n.title = 'Next slide';
  n.disabled = !canNext;
  n.addEventListener('click', onNext);
  return [p, n];
}

function renderPanes() {
  const lhead = $('liveHead');
  if (!lhead) return;
  holdFocus(lhead);
  holdFocus($('prevHead'));
  lhead.replaceChildren();
  const projector = projectorState();
  const on = Boolean(live && !pres.black && projector.on);
  lhead.append(el('span', `gl${on ? ' red' : ''}`, icon('live')), el('span', `ti${projector.off ? ' warn' : ''}`, projector.label), el('span', 'st', live ? live.item.title : ''), el('span', 'sp'));
  if (live) {
    lhead.append(el('span', 'cnt', `${live.index + 1} of ${live.item.slides.length}`));
    lhead.append(...stepButtons(prevSlide, nextSlide, live.index > 0 || scheduleIndex(live.item) > 0, true));
  }
  $('liveProj').classList.toggle('live', Boolean(live && projector.on));
  $('liveHint').hidden = Boolean(live);

  const phead = $('prevHead');
  phead.replaceChildren();
  phead.append(el('span', 'gl prev', icon('eye')), el('span', 'ti', 'Preview'), el('span', 'st', cued ? cued.item.title : ''), el('span', 'sp'));
  if (cued) {
    const isLive = live && same(live.item, cued.item) && live.index === cued.index;
    phead.append(el('span', 'note', isLive ? (projector.on ? 'On screen now' : projector.label) : ''));
    const entry = cued.item.scheduleId && schedule.find((e) => e.id === cued.item.scheduleId);
    const editable = entry || cued.item.kind === 'song';
    if (editable) {
      const edit = el('button', 'btn plain', 'Edit');
      edit.addEventListener('click', () => (entry ? editEntry(entry) : editSong(songs.find((s) => s.id === cued.item.songId))));
      phead.append(edit);
    }
    phead.append(...stepButtons(() => stepCued(-1), () => stepCued(1), cued.index > 0, cued.index < cued.item.slides.length - 1));
  }
  $('prevProj').hidden = !cued;
  renderSlideRows();
}

function renderSlideRows() {
  const rows = $('slideRows');
  holdFocus(rows);
  rows.replaceChildren();
  if (!cued) {
    rows.append(nothing('eye', 'Nothing in Preview', 'Click a song, a verse or an item in the order of service.'));
    return;
  }
  const { item } = cued;
  const out = slideIsOut();
  item.slides.forEach((s, i) => {
    const isLive = live && same(live.item, item) && live.index === i;
    const isCued = !isLive && cued.index === i;
    const r = el('div', `slide-row${isLive ? (out ? ' live' : ' held') : isCued ? ' cued' : ''}`, [
      el('span', 'n', String(i + 1)),
      el('div', 'bd', [
        el('div', 'hd', [el('span', 'tt', s.title || s.label || ''), isLive ? el('span', 'fl', out ? 'Live' : 'Selected') : isCued ? el('span', 'fl', 'Preview') : null]),
        s.text ? el('div', 'tx', plainText(s.text)) : s.media ? el('div', 'tx', 'Picture') : countdownLeft(s) != null ? el('div', 'tx', formatDuration(countdownLeft(s))) : null,
      ]),
    ]);
    r.dataset.k = `slide-${i}`;
    r.addEventListener('click', () => cue(item, i));
    r.addEventListener('dblclick', () => { cue(item, i); takeCued(); });
    rows.append(r);
  });
  walkRows(rows, 'Slides in Preview');
  rows.querySelector('.slide-row.cued, .slide-row.live, .slide-row.held')?.scrollIntoView({ block: 'nearest' });
}

// ------------------------------------------------------------------ stream strip

function buildStrip() {
  const strip = $('busStrip');
  const mini = el('div', 'mini');
  const c = el('canvas');
  c.width = 224;
  c.height = 126;
  mini.append(c);
  busCtx = c.getContext('2d');
  const cap = el('div', 'cap', [el('b', null, 'Stream'), el('span', null, '')]);
  cap.id = 'streamCap';
  const keys = el('div', 'keys');
  keys.id = 'busKeys';
  strip.append(mini, cap, el('span', 'vr'), keys);
}

function renderStrip() {
  const keys = $('busKeys');
  if (!keys || !sw) return;
  const pgm = sw.get(sw.pgm);
  let caption;
  if (sw.ftb.on) caption = 'Faded to black';
  else if (pgm?.type === 'slides') caption = 'Slides, full screen';
  else if (pgm && lowerThirdOn() && pres.slide?.text) caption = `${pgm.name} + lower third`;
  else caption = pgm?.name || 'Nothing';
  const air = streamState();
  $('busStrip').classList.toggle('on-air', air === 'live');
  $('streamCap').firstChild.textContent = air === 'live' ? 'Stream: On Air' : air ? 'Stream: Connecting…' : 'Stream: Off';
  $('streamCap').lastChild.textContent = caption;
  holdFocus(keys);
  keys.replaceChildren();
  const list = [...sw.inputs.filter((i) => i.type === 'slides').slice(0, 1), ...sw.inputs.filter((i) => i.type !== 'slides')];
  if (!list.some((i) => i.type === 'slides')) list.unshift({ id: '__slides', name: 'Slides', type: 'slides' });
  for (const input of list) {
    const isLive = input.id === sw.pgm;
    const glyph = input.type === 'slides' ? 'slides' : input.type === 'camera' ? 'camera' : input.type === 'video' ? 'video' : 'photo';
    const b = el('button', `bus-key${isLive ? ' live' : ''}`, [icon(glyph), input.name]);
    b.title = isLive ? (air === 'live' ? 'On the stream now' : 'Chosen for the stream. The stream is off.') : `Put ${input.name} on the stream`;
    if (isLive && air && air !== 'live') b.title = 'On the stream as soon as it connects';
    b.setAttribute('aria-pressed', String(isLive));
    b.addEventListener('click', () => (input.type === 'slides' ? showSlidesOnProgram() : takeInputLive(input.id)));
    keys.append(b);
  }
}

// ------------------------------------------------------------------ render all

let renderQueued = false;
/** Re-draw the page's controls (batched). */
export function renderPresentation() {
  if (renderQueued) return;
  renderQueued = true;
  queueMicrotask(() => {
    renderQueued = false;
    renderBar();
    renderSchedule();
    renderPanes();
    renderStrip();
    syncStatusLive();
  });
}

function syncStatusLive() {
  const sb = $('sbLive');
  if (!sb) return;
  const text = live && pres.slide ? `${live.item.title} — ${live.item.slides[live.index]?.title || ''}` : pres.slide ? `${pres.itemTitle} — ${pres.slide.label || ''}` : '';
  sb.textContent = text;
  sb.classList.toggle('on', slideIsOut());
  sb.hidden = !text || pres.black;
}

let lastSecond = -1;
/** Called every frame by app.js. */
export function drawPresent(t, programCanvas, visible) {
  const sec = Math.floor(Date.now() / 1000);
  if (sec !== lastSecond) {
    lastSecond = sec;
    if (visible) {
      const run = $('sermonRun');
      const tm = run?.querySelector('.tm');
      if (tm) tm.textContent = formatDuration(timerValue(pres.stage.timer));
    }
  }
  if (!visible) return;
  drawProjector(liveCtx, 960, 540, pres, t, 1, undefined, 'foh');
  if (!live && !pres.black && !pres.logoOn) {
    liveCtx.fillStyle = '#000';
    liveCtx.fillRect(0, 0, 960, 540);
  }
  if (cued) {
    const look = lookFor(cued.item);
    drawSlide(cuedCtx, 640, 360, cued.item.slides[cued.index], { bg: look.bg, style: look.style, t });
  }
  busCtx.drawImage(programCanvas, 0, 0, 224, 126);
}

// ------------------------------------------------------------------ editors

/** Mac ItemEditor: title, words on the left, slide previews and the look on the right. */
async function editEntry(entry, newKind) {
  const kind = entry ? entryKind(entry) : newKind;
  if (kind === 'song') return editSong(songs.find((s) => s.id === entry.songId), entry);
  const isNew = !entry;
  const draft = entry ? structuredClone(entry) : { id: uid(), type: 'text', title: kind === 'sermon' ? 'Sermon' : 'Announcements', slides: [''], sermon: kind === 'sermon' };
  if (draft.type === 'countdown') draft.shownTitle = countdownName(draft);
  let wordsText = '';
  if (draft.type === 'text') wordsText = draft.slides.join('\n\n');
  else if (draft.type === 'deck') wordsText = draft.slides.map((s) => s.text || '').join('\n\n');
  else if (draft.type === 'countdown') wordsText = draft.text ?? 'We’ll begin shortly';
  else if (draft.type === 'scripture') wordsText = (draft.verses || []).map((v) => `${v.verse}  ${v.text}`).join('\n\n');
  // Imported pages are pictures: there are no words to edit.
  const pictures = draft.type === 'deck' && draft.slides.every((s) => s.media && !s.text);
  const wordsEditable = draft.type !== 'scripture' && draft.type !== 'video' && !pictures;
  const result = await itemEditor({
    title: draft.title || draft.ref || entryTitle(draft),
    words: wordsText,
    wordsEditable,
    timing: (changed) => timingControls(draft, changed),
    wordsHint: pictures ? 'Each slide is a picture' : draft.type === 'video' ? 'Plays once, with sound, when it goes live' : draft.type === 'countdown' ? 'Words under the clock' : draft.type === 'scripture' ? `${draft.translation || ''} · one verse per slide` : 'Blank line: new slide. //: second language',
    kindKey: kind === 'scripture' ? 'scripture' : 'other',
    lookEditable: draft.type !== 'video',
    look: { bg: draft.bg, style: draft.style },
    makeItem: (title, words, look) => {
      const d = applyDraft(draft, title, words, look);
      return itemFromSchedule(d);
    },
    isNew,
  });
  if (!result) return;
  const updated = applyDraft(draft, result.title, result.words, result.look);
  if (result.remove) {
    deleteEntry(schedule.findIndex((e) => e.id === draft.id));
    return;
  }
  if (isNew) addToSchedule(updated);
  else {
    const i = schedule.findIndex((e) => e.id === draft.id);
    if (i >= 0) schedule[i] = updated;
    saveSchedule();
  }
}

/** How a countdown counts, or whether slides play by themselves. Changes `draft`. */
function timingControls(draft, changed) {
  const box = el('div', 'fmtbar');
  const number = (value, min, max, set) => {
    const n = Object.assign(el('input', 'tf num'), { type: 'number', min, max, value, ariaLabel: draft.type === 'countdown' ? 'Minutes' : 'Seconds each' });
    n.addEventListener('change', () => { set(Math.max(min, Math.min(max, Math.round(Number(n.value)) || min))); draw(); });
    return n;
  };
  const draw = () => {
    changed();
    if (draft.type === 'countdown') {
      const kind = el('select');
      kind.append(new Option('Count down a length of time', 'length'), new Option('Count down to a time', 'time'));
      kind.value = draft.toMinute != null ? 'time' : 'length';
      kind.addEventListener('change', () => {
        if (kind.value === 'time') draft.toMinute = 600;
        else { delete draft.toMinute; draft.minutes ??= 5; }
        draw();
      });
      if (draft.toMinute != null) {
        const at = Object.assign(el('input', 'tf'), { type: 'time', value: clockTime(draft.toMinute).padStart(5, '0') });
        at.addEventListener('change', () => {
          const [h, m] = at.value.split(':').map(Number);
          if (Number.isFinite(h + m)) { draft.toMinute = h * 60 + m; changed(); }
        });
        box.replaceChildren(kind, at);
      } else box.replaceChildren(kind, number(draft.minutes ?? 5, 1, 120, (v) => { draft.minutes = v; }), el('span', 'hint', 'minutes'));
    } else if (draft.type === 'text' || draft.type === 'deck') {
      const on = Object.assign(el('input'), { type: 'checkbox', checked: Boolean(draft.autoAdvance) });
      on.addEventListener('change', () => { if (on.checked) draft.autoAdvance = 8; else delete draft.autoAdvance; draw(); });
      const label = el('label', 'check', [on, 'Play slides by themselves, then start again']);
      box.replaceChildren(label, ...(draft.autoAdvance ? [number(draft.autoAdvance, 3, 120, (v) => { draft.autoAdvance = v; }), el('span', 'hint', 'seconds each')] : []));
    }
  };
  draw();
  return box.childNodes.length ? box : null;
}

function applyDraft(draft, title, words, look) {
  const d = structuredClone(draft);
  if (d.type === 'scripture') d.ref = title;
  // An unchanged countdown keeps naming itself after its time.
  else if (d.type !== 'countdown' || d.title || title.trim() !== d.shownTitle) d.title = title;
  delete d.shownTitle;
  const parts = words.split(/\n\s*\n/).map((s) => s.trim()).filter(Boolean);
  if (d.type === 'text') d.slides = parts.length ? parts : [''];
  if (d.type === 'deck') d.slides = d.slides.map((s, i) => ({ ...s, text: parts[i] ?? s.text }));
  if (d.type === 'countdown') d.text = words.trim();
  if (look.bg !== undefined) d.bg = look.bg ?? undefined;
  if (look.style !== undefined) d.style = look.style ?? undefined;
  if (d.bg == null) delete d.bg;
  if (d.style == null) delete d.style;
  return d;
}

/** `start` fills in a new song, e.g. lyrics found online. */
async function editSong(song, entry, start) {
  const isNew = !song;
  const from = song ?? start;
  const meta = { author: from?.author || '', key: from?.key || '', ccli: from?.ccli || '' };
  const result = await itemEditor({
    title: from?.title || '',
    titlePlaceholder: 'Song title',
    words: from?.lyrics || 'Verse 1\n\n\nChorus\n',
    wordsEditable: true,
    wordsHint: 'Name parts (Verse 1, Chorus…) on their own line. Blank line: new slide. //: second language',
    kindKey: 'song',
    look: { bg: entry?.bg, style: entry?.style },
    lookEditable: Boolean(entry),
    meta,
    makeItem: (title, words) => songItem({ id: song?.id || 'draft', title, lyrics: words, ...meta }),
    isNew,
    canDelete: !isNew,
  });
  if (!result) return;
  if (result.remove) return deleteSong(song);
  if (!result.title.trim()) return;
  const data = { title: result.title.trim(), lyrics: result.words, ...meta };
  let target = song;
  if (target) Object.assign(target, data, { updatedAt: nowIso() });
  else {
    target = { id: songId(), ...data, updatedAt: nowIso() };
    songs.push(target);
  }
  songs.sort((a, b) => a.title.localeCompare(b.title));
  libraryChanged();
  if (entry) {
    const i = schedule.findIndex((e) => e.id === entry.id);
    if (i >= 0) schedule[i] = applyDraft(schedule[i], '', '', result.look);
  }
  saveSchedule();
  songSel = target.id;
  if (isNew) cue(songItem(target), 0);
  renderDock();
  toast(`Saved “${target.title}”`);
}

function itemEditor(opts) {
  const look = { bg: opts.look?.bg, style: opts.look?.style ? normalizeStyle(opts.look.style) : undefined };
  const box = el('div', 'editor-body');
  box.style.cssText = 'display:flex;flex-direction:column;height:100%';
  const titleRow = el('div', 'title-row');
  const title = el('input');
  title.value = opts.title;
  title.placeholder = opts.titlePlaceholder || 'Title';
  titleRow.append(title);
  if (opts.meta) {
    for (const [k, ph] of [['author', 'Author'], ['ccli', 'CCLI number'], ['key', 'Key']]) {
      const f = el('input', 'tf');
      f.placeholder = ph;
      f.value = opts.meta[k];
      f.style.width = k === 'author' ? '180px' : '110px';
      f.style.font = '400 13px var(--ui)';
      f.addEventListener('input', () => { opts.meta[k] = f.value.trim(); refresh(); });
      titleRow.append(f);
    }
  }
  const cols = el('div', 'cols');
  const words = el('div', 'words');
  const ta = el('textarea');
  ta.value = opts.words;
  ta.readOnly = !opts.wordsEditable;
  ta.spellcheck = true;
  words.append(el('div', 'hd', ['Words', el('span', 'hint', opts.wordsHint || '')]), ta);
  const prevs = el('div', 'prevs');
  const grid = el('div', 'grid');
  const lookBox = el('div', 'look');
  prevs.append(el('div', 'hd', 'Slides'), grid, lookBox);
  cols.append(words, prevs);
  box.append(titleRow, cols);

  const theme = themeFor(opts.kindKey === 'song' ? 'song' : opts.kindKey === 'scripture' ? 'scripture' : 'text');
  const effective = () => ({ bg: look.bg ?? theme.bg, style: look.style ?? theme.style });

  const refresh = () => {
    const item = opts.makeItem(title.value, ta.value, look);
    grid.replaceChildren();
    const eff = effective();
    (item?.slides || []).slice(0, 40).forEach((s, i) => {
      const c = el('canvas');
      c.width = 400;
      c.height = 225;
      drawSlide(c.getContext('2d'), 400, 225, s, { bg: eff.bg, style: eff.style, t: 8 });
      grid.append(el('div', 'cell', [c, el('div', 'c', [el('b', null, String(i + 1)), s.title || s.label || ''])]));
    });
  };

  const renderLook = () => {
    lookBox.replaceChildren();
    if (opts.lookEditable === false) {
      lookBox.append(el('span', 'hint', 'Add the song to the service to give it its own background.'));
      return;
    }
    const eff = effective();
    const st = eff.style;
    const bgBtn = el('button', 'btn', [`Background: ${look.bg === undefined ? `Theme (${bgName(theme.bg)})` : bgName(look.bg)}`, icon('chevDown', 'chev')]);
    bgBtn.addEventListener('click', () => popMenu(bgBtn, [
      { label: 'Use the Theme', checked: look.bg === undefined, action: () => { look.bg = undefined; renderLook(); refresh(); } },
      '-',
      { label: 'Art', sub: artMenuItems(look.bg, (a) => { look.bg = a; renderLook(); refresh(); }) },
      '-',
      ...BACKGROUNDS.map((b) => ({ label: b.name, hint: b.mood, checked: look.bg === b.id, action: () => { look.bg = b.id; renderLook(); refresh(); } })),
      { label: 'Black', checked: look.bg === 'black', action: () => { look.bg = 'black'; renderLook(); refresh(); } },
      '-',
      { label: 'Picture…', action: () => pickImages(async ([f]) => { look.bg = { image: await imageToDataUrl(f, 1920, 1080) }; renderLook(); refresh(); }) },
    ]));
    const looks = el('button', 'btn', ['Template Look', icon('chevDown', 'chev')]);
    looks.title = 'Use a template’s background and font. Your words stay.';
    looks.addEventListener('click', () => popMenu(looks, TEMPLATES.map((t) => ({
      label: t.name,
      // Verses and lyrics are read as a whole, so they never get a large first line.
      action: () => { const { bg, style } = entryFrom(t); if (opts.kindKey !== 'other') delete style.lead; Object.assign(look, { bg, style }); renderLook(); refresh(); },
    }))));
    const setStyle = (patch) => { look.style = { ...st, ...patch }; renderLook(); refresh(); };
    const font = fontSelect(st.font, (v) => setStyle({ font: v }));
    const minus = el('button', 'key', 'A−');
    minus.addEventListener('click', () => setStyle({ scale: Math.max(0.5, Math.round((st.scale - 0.1) * 10) / 10) }));
    const plus = el('button', 'key', 'A+');
    plus.addEventListener('click', () => setStyle({ scale: Math.min(2.5, Math.round((st.scale + 0.1) * 10) / 10) }));
    const bold = el('button', `key${st.bold ? ' lit-sel' : ''}`, 'B');
    bold.style.fontWeight = '800';
    bold.addEventListener('click', () => setStyle({ bold: !st.bold }));
    const first = el('button', `key${st.lead ? ' lit-sel' : ''}`, 'Big First Line');
    first.setAttribute('aria-pressed', String(Boolean(st.lead)));
    first.addEventListener('click', () => setStyle({ lead: !st.lead }));
    const align = segmented([{ value: 'left', label: 'Left' }, { value: 'center', label: 'Centre' }, { value: 'right', label: 'Right' }], st.align, (v) => setStyle({ align: v }));
    const vert = segmented([{ value: 'top', label: 'Top' }, { value: 'middle', label: 'Middle' }, { value: 'bottom', label: 'Bottom' }], st.vertical, (v) => setStyle({ vertical: v }));
    const reset = el('button', 'btn plain', 'Use Theme Words');
    reset.disabled = look.style === undefined;
    reset.addEventListener('click', () => { look.style = undefined; renderLook(); refresh(); });
    const artRow = look.bg?.art ? artControls(look.bg, (a) => { look.bg = a; renderLook(); refresh(); }) : null;
    lookBox.append(el('div', 'row', [bgBtn, looks]), ...(artRow ? [artRow] : []), el('div', 'fmtbar', [font, minus, el('span', 'hint', `${Math.round(st.scale * 100)}%`), plus, bold, ...(opts.kindKey === 'other' ? [first] : [])]), el('div', 'fmtbar', [align, vert]), el('div', 'row', [reset]));
  };

  let timer;
  ta.addEventListener('input', () => { clearTimeout(timer); timer = setTimeout(refresh, 200); });
  title.addEventListener('input', () => { clearTimeout(timer); timer = setTimeout(refresh, 200); });
  renderLook();
  const timing = opts.timing?.(() => refresh());
  if (timing) prevs.append(timing);
  refresh();
  const buttons = [{ label: 'Cancel', value: null }, { label: 'Done', value: () => ({ title: title.value, words: ta.value, look }), kind: 'prominent' }];
  if (opts.canDelete || (!opts.isNew && !opts.meta)) buttons.unshift({ label: opts.meta ? 'Delete Song…' : 'Delete', value: { remove: true }, kind: 'danger', left: true });
  return sheet({ body: box, cls: 'editor', buttons, onOpen: (s) => { s.querySelector('.body').style.cssText = 'padding:0;display:flex;flex-direction:column'; setTimeout(() => (opts.isNew ? title : ta).focus(), 0); } });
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
  saveSchedule();
  if (dockTab === 'songs') renderDock();
}

/** Add a song (online lyrics, Planning Center) or update the copy with the same title + author. */
export function upsertSong(song) {
  const norm = (x) => String(x || '').trim().toLowerCase();
  const existing = songs.find((s) => s.id === song.id)
    || songs.find((s) => norm(s.title) === norm(song.title) && norm(s.author) === norm(song.author));
  if (existing) {
    if (song.lyrics?.trim()) Object.assign(existing, { ...song, id: existing.id, updatedAt: nowIso() });
    libraryChanged();
    if (dockTab === 'songs') renderDock();
    return existing;
  }
  const added = { ...song, id: isUuid(song.id) ? song.id : songId(), updatedAt: nowIso() };
  songs.push(added);
  songs.sort((a, b) => a.title.localeCompare(b.title));
  libraryChanged();
  if (dockTab === 'songs') renderDock();
  return added;
}

/** Adds songs to the library; ones already there (same title and author) aren't doubled. */
export function addSongs(list) {
  const key = (s) => [s.title, s.author].map((x) => String(x || '').trim().toLowerCase()).join('|');
  const have = new Set(songs.map(key));
  let added = 0;
  for (const song of list) {
    if (have.has(key(song))) continue;
    have.add(key(song));
    songs.push({ ...song, id: songId(), key: song.key || '', updatedAt: nowIso() });
    added++;
  }
  if (added) {
    songs.sort((a, b) => a.title.localeCompare(b.title));
    libraryChanged();
    if (dockTab === 'songs') renderDock();
  }
  return { added, existing: list.length - added };
}

export function getSchedule() {
  return schedule;
}

/** What a saved service file would hold, for "Edited" (ids and live state left out). */
export function scheduleContents() {
  return JSON.stringify(schedule.map(({ id, ...rest }) => rest));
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
    notify('setup');
  }
  removedEntry = null;
  if (!append) cued = null;
  saveSchedule();
  if (!append && schedule.length) {
    const first = itemFromSchedule(schedule[0]);
    if (first) cue(first, 0);
  }
}

export function addScheduleEntry(entry) {
  addToSchedule(entry);
}

/** Remote control: take a service item live (index into the service order). */
export function gotoItem(index, slide = 0) {
  const item = itemFromSchedule(schedule[index]);
  if (!item?.slides.length) throw new Error(`There is no service item ${index + 1}`);
  cue(item, Math.max(0, Math.min(slide, item.slides.length - 1)));
  takeCued();
}

/** Remote control: go to a slide of the live (or cued) item. */
export function gotoSlide(index) {
  const item = live?.item || cued?.item;
  if (!item?.slides[index]) throw new Error(`There is no slide ${index + 1}`);
  selectSlide(item, index);
  if (!isStreamShowingPresentation() && settings.scriptureSendMode !== 'lowerThird') showSlidesOnProgram();
}

/** The live slide, for crash recovery (recovery.js). */
export function liveSnapshot() {
  return live ? { item: live.item, index: live.index, since: pres.since } : { item: null, index: 0, since: 0 };
}

/** Puts a slide back exactly as it was. One still in the service order is used from there. */
export function restoreLive(saved) {
  const entry = schedule.find((e) => e.id === saved.item.scheduleId);
  const current = entry && itemFromSchedule(entry);
  selectSlide(current?.slides[saved.index] ? current : saved.item, saved.index);
  // Countdowns keep counting from when the slide first went live.
  if (saved.since) pres.since = saved.since;
  pushPres();
}

/** What's live, for the remote control and linked desks. */
export function liveInfo() {
  return {
    itemIndex: live ? scheduleIndex(live.item) : -1,
    itemTitle: live?.item.title || '',
    itemKind: live?.item.kind || '',
    slideIndex: live ? live.index : -1,
    slideCount: live?.item.slides.length || 0,
  };
}

export function serviceSummary() {
  return schedule.map((entry) => ({ title: entryTitle(entry), type: entry.type }));
}

/** Downscale an image file to a data URL (keeps saved settings and window messages small). */
export async function imageToDataUrl(file, maxW, maxH, type = 'image/jpeg') {
  const bmp = await createImageBitmap(file);
  const scale = Math.min(1, maxW / bmp.width, maxH / bmp.height);
  const c = document.createElement('canvas');
  c.width = Math.round(bmp.width * scale);
  c.height = Math.round(bmp.height * scale);
  c.getContext('2d').drawImage(bmp, 0, 0, c.width, c.height);
  return c.toDataURL(type, 0.86);
}

/** Re-split song slides after "lines per slide" or a theme changes. */
export function refreshSlides() {
  saveSchedule();
}

export function presentSync() {
  renderPresentation();
}

export function hasCued() {
  return Boolean(cued);
}

export function isLive() {
  return Boolean(live);
}

// ------------------------------------------------------------------ init

export async function initPresent(opts) {
  projectorOpen = opts.projectorOpen || projectorOpen;
  streamState = opts.streamState || streamState;
  sending = opts.sending || sending;
  openProjector = opts.openProjector || openProjector;
  sw = opts.sw;
  songs = await loadData('songs', null);
  if (!songs) {
    songs = defaultSongs();
    saveData('songs', songs);
  }
  schedule = await loadData('schedule', []);
  deletedSongs = await loadData('songs-deleted', []);
  await loadSongUse();
  flyers = await loadData('flyers', []);
  mediaLibrary = await loadData('media-library', []);
  migrateSongIds();

  try {
    const [b, trans] = await Promise.all([invoke('bible_books'), invoke('bible_translations')]);
    if (b?.length) books = b;
    if (trans?.length) translations = trans;
    translation = translations.includes('KJV') ? 'KJV' : translations[0];
  } catch {
    toast('Bible database not found — reinstall to restore it.', true);
  }
  await loadAdded();

  build($('page-presentation'));
  // A linked lead desk changed the live slide.
  document.addEventListener('aether-follow-slide', renderPresentation);
  renderPresentation();
  loadChapter();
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

export { DEFAULT_STYLE };
