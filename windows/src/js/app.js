// AetherCast Studio — control window bootstrap: main render loop, workspaces,
// keyboard shortcuts, output windows, recording/streaming and settings.
import { invoke, isNative, listen, loadData } from './bridge.js';
import {
  drawMeters, drawThumbs, initLive, renderInputs, renderOverlays, renderTally, saveLive, syncTbar,
} from './live.js';
import { Mixer } from './mixer.js';
import { Outputs, PLATFORMS } from './outputs.js';
import {
  drawFohPreview, fillMonitorSelects, initPresent, nextSlide, prevSlide, refreshSlides, toggleBlack, toggleClear,
} from './present.js';
import { formatClock, formatDuration } from './render.js';
import { initStage, tickStageUi } from './stage-ui.js';
import { openServiceFile, saveServiceFile } from './files.js';
import { initServiceUi } from './service-ui.js';
import { initLink } from './link.js';
import { initLinkUi } from './link-ui.js';
import { chooseLibraryFolder, initSync, libraryFolder, onSyncStatus, stopSharing, syncNow } from './sync.js';
import { addServiceMenuItems } from './service-ui.js';
import { pres, pushPres, saveSettings, settings } from './store.js';
import { Switcher } from './switcher.js';

const $ = (id) => document.getElementById(id);

// ------------------------------------------------------------------ toast

let toastTimer;
function toast(msg, isError = false) {
  const t = $('toast');
  t.textContent = msg;
  t.classList.toggle('err', isError);
  t.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.classList.remove('show'), isError ? 6000 : 2600);
}

// ------------------------------------------------------------------ engines

const sw = new Switcher();
const mixer = new Mixer();
const programOut = document.createElement('canvas'); // full-resolution program feed
const outputs = new Outputs(() => programOut, () => mixer.stream, () => settings);

function applyResolution() {
  const [w, h] = String(settings.res).split('x').map(Number);
  programOut.width = w || 1280;
  programOut.height = h || 720;
  $('stRes2').textContent = `${programOut.height}p${settings.fps}`;
}

// ------------------------------------------------------------------ main loop

const pgmCtx = $('pgmCanvas').getContext('2d');
const pvwCtx = $('pvwCanvas').getContext('2d');
const outCtx = programOut.getContext('2d');
let frame = 0;
let fpsCount = 0;
let fpsAt = performance.now();
const t0 = performance.now();

function loop() {
  const now = performance.now();
  const t = (now - t0) / 1000;
  const env = { pres };
  const prevBus = `${sw.pgm}|${sw.pvw}|${sw.active ? 1 : 0}`;
  sw.tick(now);

  sw.renderProgram(outCtx, programOut.width, programOut.height, t, env);
  const liveVisible = $('view-live').offsetParent !== null;
  if (liveVisible) {
    pgmCtx.drawImage(programOut, 0, 0, 960, 540);
    sw.renderPreview(pvwCtx, 960, 540, t, env);
    drawThumbs(t, env, 3);
    syncTbar();
  }
  drawFohPreview(t);

  const onAir = new Set([sw.pgm, sw.active?.to].filter(Boolean));
  mixer.update(onAir);
  if (frame % 2 === 0) drawMeters();
  if (`${sw.pgm}|${sw.pvw}|${sw.active ? 1 : 0}` !== prevBus) renderTally();

  frame++;
  fpsCount++;
  if (now - fpsAt >= 1000) {
    $('fps').textContent = `${fpsCount} fps · ${programOut.width}×${programOut.height}`;
    fpsCount = 0;
    fpsAt = now;
    tickClocks();
  }
}

function tickClocks() {
  $('clock').textContent = formatClock();
  tickStageUi();
  $('recTime').textContent = outputs.rec.running ? formatDuration(Date.now() - outputs.rec.startedAt) : '';
  $('streamTime').textContent = outputs.live.running ? formatDuration(Date.now() - outputs.live.startedAt) : '';
  if (outputs.rec.failed) {
    toast(`Recording problem: ${outputs.rec.failed}`, true);
    outputs.rec.failed = null;
  }
}

const ticker = new Worker('js/ticker-worker.js');
ticker.onmessage = loop;

// ------------------------------------------------------------------ workspaces

function showTab(name) {
  for (const b of document.querySelectorAll('[data-tab]')) b.setAttribute('aria-selected', String(b.dataset.tab === name));
  for (const v of document.querySelectorAll('[data-view]')) v.hidden = v.dataset.view !== name;
  if (name === 'live') renderTally();
}

// ------------------------------------------------------------------ output windows

const openOutputs = new Set();

async function toggleOutput(kind) {
  if (openOutputs.has(kind)) {
    await invoke('close_output', { kind });
    openOutputs.delete(kind);
  } else {
    const key = kind === 'foh' ? 'fohMonitor' : 'stageMonitor';
    const monitor = settings[key] === '' || settings[key] == null ? null : Number(settings[key]);
    try {
      await invoke('open_output', { kind, monitor });
      openOutputs.add(kind);
      setTimeout(pushPres, 400);
    } catch (e) {
      toast(`Could not open window: ${e}`, true);
    }
  }
  syncOutputButtons();
}

function syncOutputButtons() {
  $('btnFoh').classList.toggle('on', openOutputs.has('foh'));
  $('btnStageOut').classList.toggle('on', openOutputs.has('stage'));
}

// ------------------------------------------------------------------ record / stream

async function toggleRecording() {
  const btn = $('btnRec');
  if (btn.classList.contains('busy')) return;
  btn.classList.add('busy');
  try {
    mixer.ensure();
    if (outputs.rec.running) {
      const path = await outputs.stopRecording();
      toast(`Recording saved${path ? `: ${path}` : ''}`);
    } else {
      await outputs.startRecording();
      toast('Recording started');
    }
  } catch (e) {
    toast(String(e.message || e), true);
  } finally {
    btn.classList.remove('busy');
    syncAirButtons();
  }
}

async function toggleStreaming(skipConfirm = false) {
  const btn = $('btnStream');
  if (btn.classList.contains('busy')) return;
  if (!outputs.live.running && !skipConfirm && !confirm(`Go live to ${$('stPlatform').selectedOptions[0].textContent}?`)) return;
  btn.classList.add('busy');
  try {
    mixer.ensure();
    if (outputs.live.running) {
      await outputs.stopStreaming();
      toast('Stream ended');
    } else {
      await outputs.startStreaming();
      toast('You are live');
    }
  } catch (e) {
    toast(String(e.message || e), true);
  } finally {
    btn.classList.remove('busy');
    syncAirButtons();
  }
}

function syncAirButtons() {
  $('btnRec').classList.toggle('on', outputs.rec.running);
  $('btnRec').querySelector('.lbl').textContent = outputs.rec.running ? 'REC' : 'Record';
  $('btnStream').classList.toggle('on', outputs.live.running);
  $('btnStream').querySelector('.lbl').textContent = outputs.live.running ? 'LIVE' : 'Go live';
  tickClocks();
}

// ------------------------------------------------------------------ keyboard

function onKey(e) {
  const tag = e.target.tagName;
  const typing = tag === 'TEXTAREA' || (tag === 'INPUT' && !['range', 'checkbox'].includes(e.target.type)) || tag === 'SELECT';
  if (document.querySelector('dialog[open]')) return;
  const ctrl = e.ctrlKey || e.metaKey;
  const view = document.querySelector('[data-view]:not([hidden])')?.dataset.view;

  // Always-on shortcuts
  if (ctrl && !e.shiftKey && e.key.toLowerCase() === 'o') {
    e.preventDefault();
    openServiceFile();
    return;
  }
  if (ctrl && !e.shiftKey && e.key.toLowerCase() === 's') {
    e.preventDefault();
    saveServiceFile();
    return;
  }
  if (ctrl && e.key.toLowerCase() === 'r') {
    e.preventDefault();
    toggleRecording();
    return;
  }
  if (ctrl && e.shiftKey && e.key.toLowerCase() === 's') {
    e.preventDefault();
    toggleStreaming();
    return;
  }
  if (e.key === 'F5') {
    e.preventDefault(); // a reload would drop the live show
    return;
  }
  if (e.altKey && /^[1-4]$/.test(e.key)) {
    e.preventDefault();
    showTab(['live', 'present', 'stage', 'settings'][Number(e.key) - 1]);
    return;
  }
  if (typing) return;

  const key = e.key;
  if (key === 'ArrowRight' || key === 'PageDown' || (key === ' ' && view === 'present')) {
    e.preventDefault();
    nextSlide();
  } else if (key === 'ArrowLeft' || key === 'PageUp') {
    e.preventDefault();
    prevSlide();
  } else if (key === ' ' && view !== 'present') {
    e.preventDefault();
    sw.cut();
  } else if (key === 'Enter' && view === 'live' && !e.target.closest('button, [role=button]')) {
    e.preventDefault();
    sw.auto();
  } else if (key.toLowerCase() === 'c' && !ctrl) {
    toggleClear();
  } else if (key.toLowerCase() === 'b' && !ctrl) {
    toggleBlack();
  } else if (key === 'F9') {
    e.preventDefault();
    sw.toggleFtb();
  } else if (key === 'Escape') {
    sw.clearOverlays();
    saveLive();
  } else if (/^Digit[1-9]$/.test(e.code) && e.shiftKey && !ctrl) {
    const o = sw.overlays[Number(e.code.slice(5)) - 1];
    if (o) { sw.toggleOverlay(o.id); saveLive(); }
  } else if (/^[1-9]$/.test(key)) {
    const input = sw.inputs[Number(key) - 1];
    if (!input) return;
    e.preventDefault();
    if (ctrl) sw.cut(input.id);
    else sw.setPreview(input.id);
  }
}

// ------------------------------------------------------------------ settings

function bindSettings() {
  const bind = (id, key, after) => {
    const control = $(id);
    control.value = settings[key] ?? '';
    control.addEventListener('change', () => {
      settings[key] = control.type === 'number' ? Number(control.value) : control.value;
      saveSettings();
      after?.();
    });
  };
  bind('stPlatform', 'platform', () => {
    const p = PLATFORMS[settings.platform];
    if (p && settings.platform !== 'custom') {
      settings.server = p.server;
      $('stServer').value = p.server;
      saveSettings();
    }
  });
  bind('stServer', 'server');
  bind('stKey', 'key');
  bind('stBitrate', 'bitrate');
  bind('stFfmpeg', 'ffmpeg');
  bind('stRes', 'res', () => {
    if (outputs.rec.running || outputs.live.running) toast('New resolution applies to the next recording or stream.');
    applyResolution();
  });
  bind('stFps', 'fps', () => {
    ticker.postMessage(Number(settings.fps));
    applyResolution();
  });
  bind('stLines', 'lines', refreshSlides);
  bind('fohMonitor', 'fohMonitor');
  bind('stageMonitor', 'stageMonitor');
  $('btnFfmpeg').addEventListener('click', async () => {
    const status = $('ffmpegStatus');
    try {
      const v = await invoke('ffmpeg_check', { path: settings.ffmpeg || null });
      status.textContent = `Ready: ${v}`;
      status.style.color = 'var(--pvw)';
    } catch (e) {
      status.textContent = String(e);
      status.style.color = 'var(--pgm)';
    }
  });
  $('btnOpenRecs').addEventListener('click', () => invoke('open_recordings_folder').catch((e) => toast(String(e), true)));
}

// ------------------------------------------------------------------ shared library

function initLibraryCard() {
  const show = () => {
    $('libFolder').value = libraryFolder();
    $('btnLibStop').disabled = !libraryFolder();
  };
  onSyncStatus((text) => { $('libStatus').textContent = text; });
  $('btnLibChoose').addEventListener('click', async () => {
    if (await chooseLibraryFolder()) toast('Song library is now shared');
    show();
  });
  $('btnLibStop').addEventListener('click', () => {
    stopSharing();
    show();
  });
  addServiceMenuItems(() => [
    { heading: 'Shared library' },
    libraryFolder()
      ? { label: 'Sync songs now', action: syncNow }
      : { label: 'Share the song library…', action: () => { document.querySelector('[data-tab=settings]').click(); $('libraryCard').scrollIntoView(); } },
  ]);
  show();
  initSync();
}

// ------------------------------------------------------------------ start

async function start() {
  Object.assign(settings, await loadData('settings', {}));
  const look = await loadData('look', null);
  if (look) {
    pres.bg = look.bg ?? pres.bg;
    Object.assign(pres.style, look.style || {});
    pres.mode = look.mode || pres.mode;
    if (look.stage) Object.assign(pres.stage, look.stage, { timer: { ...pres.stage.timer, ...(look.stage.timer || {}) } });
  }
  applyResolution();

  sw.onChange = (what) => {
    if (what === 'inputs') renderInputs();
    if (what === 'overlays') renderOverlays();
    renderTally();
  };

  await initPresent({ toast });
  initServiceUi();
  await initLive({ sw, mixer, toast, saved: await loadData('live', null) });
  initStage();
  await fillMonitorSelects();
  bindSettings();
  const linkStatus = await initLink({
    sw,
    outputs,
    actions: { record: () => toggleRecording(), stream: () => toggleStreaming(true) },
  });
  await initLinkUi(linkStatus);
  initLibraryCard();

  for (const b of document.querySelectorAll('[data-tab]')) b.addEventListener('click', () => showTab(b.dataset.tab));
  $('btnFoh').addEventListener('click', () => toggleOutput('foh'));
  $('btnStageOut').addEventListener('click', () => toggleOutput('stage'));
  $('btnRec').addEventListener('click', toggleRecording);
  $('btnStream').addEventListener('click', () => toggleStreaming());
  addEventListener('keydown', onKey);
  if (isNative) addEventListener('contextmenu', (e) => { if (!e.target.closest('input, textarea')) e.preventDefault(); });

  listen('output-closed', (label) => {
    if (openOutputs.delete(label)) syncOutputButtons();
  });
  listen('stream-ended', async () => {
    if (outputs.live.running) {
      await outputs.streamEnded();
      syncAirButtons();
      toast('The stream stopped. Check your stream key and internet connection.', true);
    }
  });
  let lastLog = 0;
  listen('stream-log', (line) => {
    if (Date.now() - lastLog > 4000) {
      $('stStatus').textContent = `Stream: ${line}`;
      lastLog = Date.now();
    }
  });

  ticker.postMessage(Number(settings.fps) || 30);
  pushPres();
  tickClocks();
}

start().catch((e) => {
  console.error(e);
  toast(`Startup problem: ${e.message || e}`, true);
});
