// App-wide state shared by the workspaces. The presentation slice (`pres`)
// is broadcast to the projector and stage windows whenever it changes.
import { emit, listen, saveData } from './bridge.js';
import { DEFAULT_STYLE } from './render.js';

export const pres = {
  slide: null, // { label, text, ref }
  next: null,
  itemTitle: '',
  bg: 'aurora',
  style: { ...DEFAULT_STYLE },
  clear: false,
  black: false,
  mode: 'both', // both | foh | stream
  stage: {
    message: '',
    showClock: true,
    showNext: true,
    timer: { title: 'Sermon', running: false, startedAt: 0, accumulated: 0, durationMs: 30 * 60000, countDown: true },
  },
};

export const settings = {
  platform: 'youtube',
  server: 'rtmp://a.rtmp.youtube.com/live2',
  key: '',
  bitrate: 4500,
  ffmpeg: '',
  res: '1280x720',
  fps: 30,
  lines: 4,
  fohMonitor: '',
  stageMonitor: '',
};

let pending = false;
/** Broadcast the presentation state (batched to one message per frame). */
export function pushPres() {
  if (pending) return;
  pending = true;
  queueMicrotask(() => {
    pending = false;
    emit('pres-state', pres);
    saveData('look', { bg: pres.bg, style: pres.style, mode: pres.mode, stage: { ...pres.stage, message: '' } });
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
/** Tell every workspace that something changed (e.g. a slide went live). */
export function notify(what) {
  for (const fn of listeners) fn(what);
}
