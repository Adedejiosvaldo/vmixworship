// App-wide state shared by the pages. The presentation slice (`pres`)
// is broadcast to the projector and stage windows whenever it changes.
import { emit, listen, saveData } from './bridge.js';
import { DEFAULT_LOWER_THIRD, DEFAULT_STYLE } from './render.js';

export const pres = {
  // The live slide: { label, text, ref, media, header, footer, type, countdown, bg?, style? }
  slide: null,
  next: null,
  itemTitle: '',
  since: 0, // when the live slide went up (countdown slides count from here)
  bg: 'celestialNebula', // background of the live slide (resolved from its theme)
  style: { ...DEFAULT_STYLE },
  clear: false, // Hide Text
  black: false, // Blackout
  logoOn: false, // Show Logo
  logo: { text: 'Welcome', image: null },
  mode: 'both', // Send Slides To: both (Projector + Stream) | foh (Projector Only) | stream (Stream Only)
  lowerThird: { ...DEFAULT_LOWER_THIRD },
  stage: {
    message: '',
    showClock: true,
    showNext: true,
    timer: { title: 'Sermon', running: false, startedAt: 0, accumulated: 0, durationMs: 30 * 60000, countDown: true },
  },
};

export const settings = {
  destinations: undefined, // where the stream goes (outputs.js); older settings had platform, server and key
  bitrate: 4500,
  autoQuality: true, // lower the stream's quality when the internet slows down
  ffmpeg: '',
  listenMic: '', // the preacher's microphone; empty for the PC's default
  listenQuotes: true,
  listenMode: 'preview', // a mentioned verse: 'suggest', 'preview' or 'live' (present.js)
  res: '1280x720',
  fps: 30,
  lines: 4,
  fohMonitor: '',
  stageMonitor: '',
  doubleClickSendsToLive: true,
  scriptureSendMode: 'full', // full | lowerThird
  // Slide Themes: background and words for each kind of item (ThemeStore).
  themes: {
    song: { bg: 'celestialNebula', style: { ...DEFAULT_STYLE } },
    scripture: { bg: 'goldenGlory', style: { ...DEFAULT_STYLE } },
    other: { bg: 'celestialNebula', style: { ...DEFAULT_STYLE } },
  },
  audioDevice: '',
  recordFolder: '',
  recordFormat: 'mp4', // mp4 | hevc | prores
  apiBibleKey: '',
  planningId: '', // Planning Center personal access token
  planningSecret: '',
  songUse: true, // note songs as they go live, for the CCLI report
};

let pending = false;
/** Broadcast the presentation state (batched to one message per frame). */
export function pushPres() {
  if (pending) return;
  pending = true;
  queueMicrotask(() => {
    pending = false;
    emit('pres-state', pres);
    saveData('look', {
      bg: pres.bg, style: pres.style, mode: pres.mode, logo: pres.logo, lowerThird: pres.lowerThird,
      stage: { ...pres.stage, message: '' },
    });
  });
}

export function saveSettings() {
  saveData('settings', settings);
}

listen('pres-request', () => pushPres());

const listeners = new Set();
export function onUpdate(fn) {
  listeners.add(fn);
}
/** Tell every page that something changed (e.g. a slide went live). */
export function notify(what) {
  for (const fn of listeners) fn(what);
}

// ------------------------------------------------------------------ appearance (Settings › General)

export const appearance = { theme: 'dark', size: 'large' }; // index.html has the same defaults
try {
  Object.assign(appearance, JSON.parse(localStorage.getItem('aether.appearance') || '{}'));
} catch { /* first run */ }

export function setAppearance(patch) {
  Object.assign(appearance, patch);
  localStorage.setItem('aether.appearance', JSON.stringify(appearance));
  document.documentElement.dataset.theme = appearance.theme;
  document.documentElement.dataset.size = appearance.size;
  notify('appearance');
}

// ------------------------------------------------------------------ status-bar notices

let noticeTimer;
/** A short note in the status bar ("Removed Camera 2 — Ctrl+Z to undo"). */
export function notice(text, ms = 6000) {
  const n = document.getElementById('sbNotice');
  if (!n) return;
  n.textContent = text;
  n.hidden = !text;
  clearTimeout(noticeTimer);
  if (text) noticeTimer = setTimeout(() => { n.hidden = true; }, ms);
}
