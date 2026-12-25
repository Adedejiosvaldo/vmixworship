// AetherLink in the web UI: publishes the show state to the network server,
// carries out commands from phones / Companion / linked desks, and follows a
// lead desk (docs/AETHERLINK.md).
import { graphicName, isGraphic } from './graphics.js';
import { invoke, isNative, listen, saveData } from './bridge.js';
import { buildServiceDoc } from './files.js';
import { libraryToInterchange } from './interchange.js';
import { loadMediaBlob, saveMedia } from './media.js';
import {
  getDeletedSongs, getSongs, gotoItem, gotoSlide, liveInfo, nextSlide, prevSlide, serviceSummary,
  setSlideForwarder, toggleBlack, toggleClear,
} from './present.js';
import { timerValue } from './render.js';
import { pauseTimer, resetTimer, setStageMessage, setTimer, startTimer } from './stage-ui.js';
import { pres, pushPres, saveSettings, settings } from './store.js';
import { toast } from './ui.js';

let sw;
let outputs;
let actions;
const pairedListeners = new Set();

/** Six random digits. */
export function newPin() {
  // Values past the last whole million are skipped, so every PIN is equally likely.
  const n = new Uint32Array(1);
  do crypto.getRandomValues(n); while (n[0] >= 4294000000);
  return String(n[0] % 1000000).padStart(6, '0');
}

let lastJson = '';
let lastImage = '';
let follow = { active: false, connected: false, error: '', leadName: '' };
const followListeners = new Set();

export function linkSettings() {
  settings.link ??= {};
  const l = settings.link;
  l.port ??= 7420;
  l.enabled ??= false;
  l.pin ??= newPin();
  l.paired ??= []; // phones that swapped the PIN for a token: { name, token, pairedAt }
  l.name ??= '';
  return l;
}

// ------------------------------------------------------------------ state

export function buildState() {
  const info = liveInfo();
  const slide = pres.slide;
  const t = pres.stage.timer;
  const v = timerValue(t);
  return {
    api: 1,
    platform: 'windows',
    name: linkSettings().name || '',
    presentation: {
      item: info.itemTitle ? { index: info.itemIndex, title: info.itemTitle, kind: info.itemKind } : null,
      slide: slide ? {
        index: info.slideIndex,
        count: info.slideCount,
        label: slide.label || '',
        text: slide.text || '',
        ref: slide.ref || '',
        image: Boolean(slide.media),
        imageId: slide.media || '',
      } : null,
      next: pres.next ? { label: pres.next.label || '', text: pres.next.text || '' } : null,
      clear: pres.clear,
      black: pres.black,
      mode: pres.mode,
    },
    service: serviceSummary(),
    switcher: sw ? {
      inputs: sw.inputs.map((input, i) => ({ number: i + 1, name: input.name, type: input.type })),
      preview: sw.inputs.findIndex((i) => i.id === sw.pvw) + 1,
      program: sw.inputs.findIndex((i) => i.id === sw.pgm) + 1,
      ftb: sw.ftb.on,
      overlays: sw.overlays.map((o) => ({ number: o.n, name: isGraphic(o) ? graphicName(o) : o.name, on: o.on })),
    } : null,
    stage: {
      message: pres.stage.message || '',
      timer: {
        title: t.title,
        running: t.running,
        countDown: t.countDown,
        seconds: Math.round(v / 1000),
        durationSeconds: Math.round(t.durationMs / 1000),
      },
    },
    output: { recording: Boolean(outputs?.rec.running), streaming: Boolean(outputs?.live.running) },
  };
}

async function publish() {
  if (!isNative) return;
  const json = JSON.stringify(buildState());
  if (json !== lastJson) {
    lastJson = json;
    invoke('link_publish_state', { json }).catch(() => {});
  }
  // Image slides are fetched separately by linked desks.
  const media = pres.slide?.media || '';
  if (media !== lastImage) {
    lastImage = media;
    const blob = media ? await loadMediaBlob(media).catch(() => null) : null;
    const bytes = blob ? new Uint8Array(await blob.arrayBuffer()) : new Uint8Array();
    invoke('link_publish_image', bytes, { headers: { 'x-type': blob?.type || 'image/jpeg' } }).catch(() => {});
  }
}

// ------------------------------------------------------------------ commands

const num = (v, name) => {
  const n = Number(v);
  if (!Number.isFinite(n)) throw new Error(`${name} must be a number`);
  return n;
};
const optBool = (v) => (v === undefined || v === null || v === '' ? undefined : v === true || v === 'true' || v === 1);

function inputAt(n) {
  const input = sw.inputs[num(n, 'input') - 1];
  if (!input) throw new Error(`There is no input ${n}`);
  return input;
}

/** Runs one AetherLink command. Throws with a readable message on bad arguments. */
export async function runCommand(cmd, args = {}) {
  switch (cmd) {
    case 'slide.next': return nextSlide();
    case 'slide.prev': return prevSlide();
    case 'slide.goto': return gotoSlide(num(args.index, 'index'));
    case 'item.goto': return gotoItem(num(args.index, 'index'), args.slide == null ? 0 : num(args.slide, 'slide'));
    case 'text.clear': return toggleClear(optBool(args.on));
    case 'screen.black': return toggleBlack(optBool(args.on));
    case 'switcher.cut': return args.input == null ? sw.cut() : sw.cut(inputAt(args.input).id);
    case 'switcher.auto': return sw.auto();
    case 'switcher.preview': return sw.setPreview(inputAt(args.input).id);
    case 'switcher.ftb': {
      const on = optBool(args.on);
      if (on === undefined || on !== sw.ftb.on) sw.toggleFtb();
      return;
    }
    case 'overlay.toggle': {
      const o = sw.overlays.find((x) => x.n === num(args.number, 'number'));
      if (!o) throw new Error(`There is no overlay ${args.number}`);
      sw.toggleOverlay(o.id, optBool(args.on));
      return;
    }
    case 'overlay.clear': return sw.clearOverlays();
    case 'stage.message': return setStageMessage(args.text ?? '');
    case 'timer.start': return startTimer();
    case 'timer.pause': return pauseTimer();
    case 'timer.reset': return resetTimer();
    case 'timer.set': return setTimer({ minutes: args.minutes, countDown: optBool(args.countDown), title: args.title });
    case 'record.start': return outputs.rec.running ? undefined : actions.record();
    case 'record.stop': return outputs.rec.running ? actions.record() : undefined;
    case 'stream.start': return outputs.live.running ? undefined : actions.stream(true);
    case 'stream.stop': return outputs.live.running ? actions.stream(true) : undefined;
    default: throw new Error(`Unknown command “${cmd}”`);
  }
}

async function handleRequest(req) {
  const reply = (ok, value, error) => invoke('link_reply', { id: req.id, ok, value: value ?? null, error: error ?? null });
  try {
    if (req.kind === 'command') {
      await runCommand(req.cmd, req.args || {});
      await reply(true);
    } else if (req.kind === 'service') {
      await reply(true, await buildServiceDoc({ includeImages: req.images !== false }));
    } else if (req.kind === 'library') {
      await reply(true, libraryToInterchange(getSongs(), getDeletedSongs()));
    } else {
      await reply(false, null, 'Unknown request');
    }
  } catch (e) {
    await reply(false, null, String(e.message || e));
  }
}

// ------------------------------------------------------------------ server

export async function applyServer() {
  const l = linkSettings();
  saveSettings();
  if (!isNative) return { running: false, error: 'The remote needs the desktop app.' };
  return invoke('link_configure', { enabled: l.enabled, port: Number(l.port) || 7420, pin: l.pin, tokens: l.paired.map((p) => p.token), name: l.name || null })
    .catch((e) => ({ running: false, error: String(e) }));
}

export function onPairedChange(fn) {
  pairedListeners.add(fn);
}

function pairedChanged() {
  saveSettings();
  for (const fn of pairedListeners) fn();
}

function addPaired({ name, token }) {
  linkSettings().paired.push({ name, token, pairedAt: Date.now() });
  pairedChanged();
}

/** Disconnects every phone; each needs the PIN to come back. */
export async function forgetPaired() {
  if (isNative) await invoke('link_set_tokens', { tokens: [] });
  linkSettings().paired = [];
  pairedChanged();
}

// ------------------------------------------------------------------ following a lead desk

export function followState() {
  return follow;
}

export function onFollowChange(fn) {
  followListeners.add(fn);
}

function followChanged() {
  for (const fn of followListeners) fn(follow);
}

/** Start following the lead desk at `url` (e.g. http://192.168.1.20:7420). */
export function startFollowing(url, pin, leadName = '') {
  const l = linkSettings();
  Object.assign(l, { leadUrl: url, leadPin: pin, leadName, following: true });
  saveSettings();
  follow = { active: true, connected: false, error: 'Connecting…', leadName };
  followChanged();
  setSlideForwarder((cmd) => invoke('link_lead_command', { url, pin, cmd, args: null })
    .catch((e) => toast(String(e), true)));
  if (isNative) invoke('link_follow', { url, pin });
}

export function stopFollowing() {
  const l = linkSettings();
  l.following = false;
  saveSettings();
  follow = { active: false, connected: false, error: '', leadName: '' };
  setSlideForwarder(null);
  if (isNative) invoke('link_unfollow');
  followChanged();
}

let lastLeadImage = '';
async function applyLeadState(json) {
  if (!follow.active) return;
  let s;
  try {
    s = JSON.parse(json);
  } catch {
    return;
  }
  const p = s.presentation || {};
  if (s.name && s.name !== follow.leadName) {
    follow.leadName = s.name;
    followChanged();
  }
  let media;
  if (p.slide?.image && p.slide.imageId) {
    // Fetch the image once per slide and keep it in the media store so the
    // projector and stage windows can show it too.
    const name = `link/${p.slide.imageId.replace(/[^A-Za-z0-9._-]/g, '_').slice(-60)}`;
    if (name !== lastLeadImage) {
      try {
        const l = linkSettings();
        const buf = await invoke('link_lead_image', { url: l.leadUrl, pin: l.leadPin });
        await saveMedia(name, new Blob([buf]));
        lastLeadImage = name;
      } catch {
        // Fall back to text only.
      }
    }
    media = lastLeadImage === name ? name : undefined;
  }
  pres.slide = p.slide ? { label: p.slide.label, text: p.slide.text, ref: p.slide.ref || undefined, media } : null;
  pres.next = p.next || null;
  pres.itemTitle = p.item?.title || '';
  pres.clear = Boolean(p.clear);
  pres.black = Boolean(p.black);
  pushPres();
  document.dispatchEvent(new CustomEvent('aether-follow-slide'));
}

/** Copies the lead desk's service into this desk. */
export async function fetchLeadDoc(path) {
  const l = linkSettings();
  return JSON.parse(await invoke('link_lead_fetch', { url: l.leadUrl, pin: l.leadPin, path }));
}

// ------------------------------------------------------------------ init

export async function initLink(opts) {
  ({ sw, outputs, actions } = opts);
  const l = linkSettings();
  listen('link-request', handleRequest);
  listen('link-paired', addPaired);
  listen('link-follow-state', applyLeadState);
  listen('link-follow-status', (st) => {
    if (!follow.active) return;
    follow.connected = Boolean(st.connected);
    follow.error = st.error || '';
    followChanged();
  });
  setInterval(publish, 250);
  if (l.following && l.leadUrl) startFollowing(l.leadUrl, l.leadPin, l.leadName);
  saveData('settings', settings);
  return l.enabled ? applyServer() : { running: false };
}
