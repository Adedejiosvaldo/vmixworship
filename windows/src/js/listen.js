// Listening to the preacher: microphone → speech engine (src-tauri/src/listen.rs) →
// suggested verses and captions. Everything happens on this PC.
import { addedBibles, bibleShape } from './bibles.js';
import { invoke, listen } from './bridge.js';
import { saveSettings, settings } from './store.js';
import { CAPTION_HOLD_MS, VerseFinder } from './verse-finder.js';
import { el, sheet } from './ui.js';

export const listening = { on: false, starting: false, problem: '', finder: null, captions: false, verses: false }; // verses: not only for captions
export const translationHeard = { act: () => {} }; // set by present.js
/** What the bundled ones are called when someone says the whole name. */
const bundled = ['KJV', 'BSB', 'WEB', 'NHEB', 'ASV', 'BBE', 'YLT', 'DBY', 'WBT', 'DRC', 'GNV'].map((code) => ({ code, name: '' }));
const watchers = new Set();
export const onListening = (fn) => watchers.add(fn);
const changed = () => watchers.forEach((fn) => fn());

let ctx;
let stream;
let captionTimer;
let hooked = false;
let quotes;

/** Asks the quote index, which loads the first time. */
function findQuote(text) {
  if (settings.listenQuotes === false) return Promise.resolve(null);
  if (!quotes) {
    const worker = new Worker(new URL('./quote-worker.js', import.meta.url), { type: 'module' });
    const waiting = new Map();
    worker.onmessage = ({ data }) => { waiting.get(data.id)?.(data.match); waiting.delete(data.id); };
    invoke('bible_all', { translation: 'KJV' }).then((verses) => worker.postMessage({ verses }), (e) => console.warn('quotes', e));
    let n = 0;
    quotes = (t) => new Promise((resolve) => { waiting.set(++n, resolve); worker.postMessage({ id: n, text: t }); });
  }
  return quotes(text);
}

/** Gets the speech model if it isn't here yet, with the person's say-so. False if they'd rather not. */
async function haveModel() {
  if (await invoke('listen_ready')) return true;
  const ok = await sheet({
    title: 'Set up listening',
    message: 'AetherCast listens for the verses your preacher mentions, and can caption the stream. It works on this PC, without the internet, and what’s said never leaves it.\n\nIt needs one download of 60 MB. It understands English.',
    cls: 'alert-sheet', buttons: [{ label: 'Not Now', value: false }, { label: 'Download', value: true, kind: 'prominent' }],
  });
  if (!ok) return false;
  const bar = Object.assign(el('progress'), { max: 1, value: 0 });
  bar.style.width = '100%';
  let close;
  let off = false;
  const shown = sheet({ title: 'Getting ready to listen', body: bar, cls: 'alert-sheet', buttons: [{ label: 'Hide', value: 'hide' }], onOpen: (_, c) => { close = c; } });
  listen('listen-download', (v) => { if (!off) bar.value = v; });
  try {
    await invoke('listen_download');
  } finally {
    off = true;
    close('done');
    await shown;
  }
  return true;
}

export async function startListening() {
  if (listening.starting) return listening.on;
  stopListening();
  listening.starting = true;
  listening.problem = '';
  changed();
  try {
    if (!(await haveModel())) return false;
    listening.finder ??= new VerseFinder(await bibleShape(), findQuote);
    listening.finder.said = [];
    listening.finder.latest = null; // so a new microphone doesn't act on the last verse again
    listening.finder.translations = () => [...bundled, ...addedBibles()];
    listening.finder.onTranslation = (code) => translationHeard.act(code);
    if (!hooked) {
      hooked = true;
      listen('heard', async (h) => {
        if (!listening.on) return;
        await listening.finder.heard(h);
        clearTimeout(captionTimer);
        captionTimer = setTimeout(() => { listening.finder.caption = ''; changed(); }, CAPTION_HOLD_MS);
        changed();
      });
      listen('listen-slow', () => { listening.problem = 'This PC is struggling to keep up, so some words may be missed.'; changed(); });
    }
    const audio = { echoCancellation: false, noiseSuppression: false, autoGainControl: false };
    if (settings.listenMic) audio.deviceId = { exact: settings.listenMic };
    try {
      stream = await navigator.mediaDevices.getUserMedia({ audio });
    } catch {
      throw new Error('Couldn’t open the microphone. Check it’s plugged in, and allowed in Windows Settings › Privacy › Microphone.');
    }
    await invoke('listen_start');
    ctx = new AudioContext({ sampleRate: 16000 });
    await ctx.audioWorklet.addModule(new URL('./listen-worklet.js', import.meta.url).href);
    const tap = new AudioWorkletNode(ctx, 'mono-tap', { numberOfOutputs: 0 });
    tap.port.onmessage = ({ data }) => invoke('listen_push', new Uint8Array(data)).catch(() => {});
    ctx.createMediaStreamSource(stream).connect(tap);
    stream.getAudioTracks()[0].addEventListener('ended', () => {
      stopAll();
      listening.problem = 'The microphone was unplugged. Plug it in, then listen again.';
      changed();
    });
    listening.on = true;
  } catch (e) {
    stopListening();
    listening.problem = String(e.message || e);
  } finally {
    listening.starting = false;
    if (!listening.on) listening.captions = listening.verses = false;
    changed();
  }
  return listening.on;
}

/** Turns everything off. */
function stopAll() {
  listening.captions = listening.verses = false;
  stopListening();
}

export function stopListening() {
  if (listening.on) invoke('listen_stop').catch(() => {});
  listening.on = false;
  stream?.getTracks().forEach((t) => t.stop());
  ctx?.close();
  stream = null;
  ctx = null;
  clearTimeout(captionTimer);
  if (listening.finder) listening.finder.caption = '';
  changed();
}

export async function toggleListening() {
  if (listening.on && listening.verses) return stopAll();
  if (listening.finder) listening.finder.latest = null;
  listening.verses = true;
  if (listening.on) changed(); // it was on already, for captions
  else await startListening();
}

/** Captions on the stream and recording. They need listening, so it starts too. */
export async function toggleCaptions() {
  listening.captions = !listening.captions;
  changed();
  if (listening.captions && !listening.on) await startListening();
}

export async function chooseMic(id) {
  settings.listenMic = id;
  saveSettings();
  if (listening.on) await startListening();
}
