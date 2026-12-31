// AetherCast Studio — window shell: toolbar (setup title, page tabs, Screens,
// Stream, Record), status bar, keyboard map, the main render loop and the
// output windows. The pages live in switcher-ui, present, stage-ui and settings-ui.
import { invoke, isNative, listen, loadData, saveData } from './bridge.js';
import { Mixer } from './mixer.js';
import { HEALTH, Outputs, destinationProblem, destinationsFrom, streamStateText } from './outputs.js';
import {
  backToCamera, drawPresent, getSongs, initPresent, isStreamShowingPresentation, liveSnapshot, nextSlide, prevSlide, renderPresentation, restoreLive,
  setSchedule, takeCued, toggleBlack, toggleClear, undoScheduleRemoval,
} from './present.js';
import { formatDuration, setSlideVideoAudio } from './render.js';
import { ndiInfo, ndiOut, setNdiAddresses } from './ndi.js';
import { drawMultiview, isMultiviewOpen, openMultiview } from './multiview.js';
import { GpuCompositor } from './gpu.js';
import { readChapter } from './bibles.js';
import { uid } from './songs.js';
import { sundayService } from './template.js';
import { startUpdateChecks } from './updates.js';
import { interrupted, makeNoter, monitorFor, summary } from './recovery.js';
import { initStage, restoreTimer, tickStageUi } from './stage-ui.js';
import {
  addMicFlow, drawMeters, drawSwitcher, editTone, webTitle, forgetUndo, initSwitcherUi, renderAudio, renderBusPanel, renderInputs, renderTally, saveLive, syncPgmStatus, undoRemoval,
} from './switcher-ui.js';
import { currentSection, initSettingsUi, show as showSettings, tickSettings } from './settings-ui.js';
import { exportLibraryFile, fileName, importLibraryFile, isEdited, markSaved, openServiceFile, recentServices, saveServiceFile } from './files.js';
import { initLink } from './link.js';
import { drawDesk, initAudioUi, renderDesk, showDesk } from './audio-ui.js';
import { initWatch, onProjector, toggleLast, togglePlay } from './watch.js';
import { initLinkUi } from './link-ui.js';
import { initSync, libraryFolder, syncNow } from './sync.js';
import { notice, onUpdate, pres, pushPres, saveSettings, settings } from './store.js';
import { Switcher, setNdiAudio } from './switcher.js';
import { choose, closeMenus, confirmSheet, popMenu, promptSheet, sheetOpen, toast } from './ui.js';

const $ = (id) => document.getElementById(id);

// ------------------------------------------------------------------ engines

const sw = new Switcher();
const mixer = new Mixer();
// Full-resolution program feed: composited on the GPU when it can be (gpu.js).
let programOut = document.createElement('canvas');
let gpu = null;
let outCtx = null;
const outputs = new Outputs(() => programOut, () => mixer.stream, () => settings);
const ticker = new Worker('js/ticker-worker.js');
let resLabel = '720p30';

function applyResolution() {
  const [w, h] = String(settings.res).split('x').map(Number);
  programOut.width = w || 1280;
  programOut.height = h || 720;
  resLabel = `${programOut.height}p${settings.fps}`;
}

// ------------------------------------------------------------------ pages

let page = 'switcher';
function showTab(name) {
  page = name;
  for (const b of document.querySelectorAll('[data-tab]')) b.setAttribute('aria-selected', String(b.dataset.tab === name));
  for (const v of document.querySelectorAll('[data-page]')) v.hidden = v.dataset.page !== name;
  if (name === 'switcher') renderTally();
  if (name === 'presentation') renderPresentation();
  if (name === 'audio') showDesk();
  if (name === 'settings') showSettings(currentSection());
}

// ------------------------------------------------------------------ main loop

/** Program canvas: WebGL 2 unless it's off or unavailable, then Canvas 2D. */
function setupProgramCanvas(useGpu) {
  const c = document.createElement('canvas');
  c.width = programOut.width;
  c.height = programOut.height;
  gpu = null;
  outCtx = null;
  if (useGpu) {
    try {
      gpu = new GpuCompositor(c);
    } catch (e) {
      console.warn('GPU compositing unavailable', e);
      gpu = null;
    }
  }
  if (!gpu) outCtx = c.getContext('2d');
  programOut = c;
}

/** What draws Program, for Settings. */
export function graphicsInfo() {
  return gpu ? { gpu: true, renderer: gpu.renderer } : { gpu: false, renderer: settings.gpu === false ? 'Off' : 'Not available' };
}
let frame = 0;
let fpsCount = 0;
let fps = 0;
let fpsAt = performance.now();
const t0 = performance.now();
let lastBus = '';

function loop() {
  const now = performance.now();
  const t = (now - t0) / 1000;
  const env = { pres };
  sw.tick(now);
  if (gpu && !gpu.ok) {
    // The graphics card reset (driver update, sleep): carry on without it.
    setupProgramCanvas(false);
    ndiOut.resetGl();
    notice('Graphics card reset: Program is now drawn without it', 6000);
  }
  if (gpu) gpu.render(sw, t, env);
  else sw.renderProgram(outCtx, programOut.width, programOut.height, t, env);
  if (ndiOut.on) ndiOut.frame(programOut, gpu?.gl);
  if (page === 'switcher') drawSwitcher(t, env, programOut);
  drawPresent(t, programOut, page === 'presentation');
  if (isMultiviewOpen()) drawMultiview(t, env, programOut, resLabel);

  const onAir = new Set([sw.pgm, sw.active?.to].filter(Boolean));
  const pip = sw.overlays.find((o) => o.id === 'pip');
  if (pip.on && pip.inputId) onAir.add(pip.inputId);
  mixer.update(onAir);
  if (frame % 2 === 0) {
    if (page === 'switcher') drawMeters();
    if (page === 'audio') drawDesk();
    if (page === 'settings') tickSettings(mixer.master.level);
  }
  const bus = `${sw.pgm}|${sw.pvw}|${sw.active ? (sw.active.manual ? 'm' : 'a') : ''}|${sw.ftb.on}`;
  if (bus !== lastBus) {
    lastBus = bus;
    renderTally();
    renderPresentation();
  }
  frame++;
  fpsCount++;
  if (now - fpsAt >= 1000) {
    fps = fpsCount;
    fpsCount = 0;
    fpsAt = now;
    tickClocks();
  }
}

let cpuLabel = 'CPU —';
function tickClocks() {
  $('sbClock').textContent = new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit', second: '2-digit' });
  // Mac: "CPU n%" (100% = one core). In a plain browser there's no way to measure it.
  if (isNative) {
    invoke('cpu_usage').then((v) => { cpuLabel = `CPU ${Math.round(v)}%`; }).catch(() => {});
    $('sbFps').textContent = cpuLabel;
    $('sbFps').title = `AetherCast's processor use (100% = one core) · ${fps} fps · ${resLabel}`;
  } else {
    $('sbFps').textContent = `${fps} fps · ${resLabel}`;
  }
  tickStageUi();
  syncAirButtons();
  syncPgmStatus(resLabel);
  syncSetupTitle();
  if (outputs.rec.failed) {
    toast(`Recording problem: ${outputs.rec.failed}`, true);
    outputs.rec.failed = null;
  }
}

// ------------------------------------------------------------------ output windows (Screens)

const openOutputs = new Set();
const outputMonitors = {}; // kind -> name of the monitor it's on, or null for a window

const listMonitors = () => (isNative ? invoke('list_monitors').catch(() => []) : Promise.resolve([]));

async function toggleOutput(kind, onMonitor) {
  if (openOutputs.has(kind)) {
    await invoke('close_output', { kind }).catch(() => {});
    openOutputs.delete(kind);
  } else {
    const key = kind === 'foh' ? 'fohMonitor' : 'stageMonitor';
    const monitor = onMonitor ?? (settings[key] === '' || settings[key] == null ? null : Number(settings[key]));
    try {
      outputMonitors[kind] = monitor == null ? null : (await listMonitors()).find((m) => m.index === monitor)?.name ?? null;
      if (isNative) await invoke('open_output', { kind, monitor });
      else window.open(kind === 'foh' ? 'output.html' : 'stage.html', kind, 'width=960,height=540');
      openOutputs.add(kind);
      setTimeout(pushPres, 400);
    } catch (e) {
      toast(`Could not open the window: ${e}`, true);
    }
  }
  syncScreensKey();
}

function syncScreensKey() {
  const b = $('btnScreens');
  b.classList.remove('lit-red', 'lit-amber');
  let label = 'Screens';
  if (openOutputs.has('foh') || onProjector()) {
    label = 'Projecting';
    b.classList.add('lit-red');
  } else if (openOutputs.has('stage')) {
    label = 'Stage On';
    b.classList.add('lit-red');
  }
  $('screensLbl').textContent = label;
  renderPresentation(); // it says whether the projector is on
}

function screensMenu() {
  popMenu($('btnScreens'), [
    { label: 'Projector (Front of House)', checked: openOutputs.has('foh'), action: () => toggleOutput('foh') },
    { label: 'Stage Monitor', checked: openOutputs.has('stage'), action: () => toggleOutput('stage') },
    { label: 'Multiview', checked: isMultiviewOpen(), action: () => openMultiview(sw) },
    '-',
    { label: 'Display Settings…', action: () => { showTab('settings'); showSettings('displays'); } },
  ]);
}

// ------------------------------------------------------------------ record / stream

let streamBusy = false;
async function toggleRecording() {
  const btn = $('btnRecord');
  if (btn.dataset.busy) return;
  btn.dataset.busy = '1';
  try {
    mixer.ensure();
    if (outputs.rec.running) {
      const path = await outputs.stopRecording();
      toast(`Recording saved${path ? `: ${path}` : ''}`);
    } else {
      await outputs.startRecording();
      notice('Recording started', 3000);
    }
  } catch (e) {
    toast(String(e.message || e), true);
  } finally {
    delete btn.dataset.busy;
    syncAirButtons();
  }
}

async function toggleStreaming(skipConfirm = false) {
  if (streamBusy) return;
  if (outputs.live.running) {
    if (!skipConfirm && !(await confirmSheet({ title: 'End the stream?', message: 'Viewers will see the stream end.', ok: 'End Stream', danger: true }))) return;
  } else if (!outputs.destinations.length || outputs.destinations.some(destinationProblem)) {
    const d = outputs.destinations.find(destinationProblem);
    toast(d ? `${d.name}: ${destinationProblem(d)}` : 'Add somewhere to stream to first.', true);
    showTab('settings');
    showSettings('streaming');
    return;
  }
  streamBusy = true;
  syncAirButtons();
  try {
    mixer.ensure();
    if (outputs.live.running) {
      await outputs.stopStreaming();
      notice('Stream ended', 4000);
    } else {
      await outputs.startStreaming();
    }
  } catch (e) {
    toast(String(e.message || e), true);
  } finally {
    streamBusy = false;
    syncAirButtons();
  }
}

let lastAir = '';
function syncAirButtons() {
  const s = $('btnStream');
  const state = outputs.streamState || (streamBusy ? 'connecting' : '');
  // Amber too when it can't keep up, so it can't go unnoticed.
  const health = state === 'live' ? outputs.quality?.health || 'good' : 'good';
  s.classList.toggle('lit-red', state === 'live' && health !== 'struggling');
  s.classList.toggle('lit-amber', Boolean(state) && (state !== 'live' || health === 'struggling'));
  s.textContent = { live: `On Air ${formatDuration(Date.now() - outputs.live.startedAt)}${health === 'good' ? '' : ` · ${HEALTH[health]}`}`, reconnecting: 'Reconnecting…', connecting: 'Connecting…' }[state] || 'Stream';
  s.title = outputs.live.running ? outputs.destinations.map((d) => `${d.name}: ${streamStateText(outputs.states.get(d.id), outputs.quality)}`).join('\n') : '';
  const air = `${outputs.streamState || ''}|${outputs.rec.running}|${ndiOut.on}`;
  if (air !== lastAir) {
    lastAir = air;
    renderPresentation(); // red there means it's going out
  }
  const r = $('btnRecord');
  r.classList.toggle('lit-red', outputs.rec.running);
  r.textContent = outputs.rec.running ? `Rec ${formatDuration(Date.now() - outputs.rec.startedAt)}` : 'Record';
}

// ------------------------------------------------------------------ setup title menu

function syncSetupTitle() {
  const name = settings.serviceTitle || 'Untitled Setup';
  $('setupName').textContent = name;
  const edited = isEdited();
  $('setupEdited').hidden = !edited;
  $('setupTitle').title = `${name}: rename, save or open another setup`;
  $('setupTitle').setAttribute('aria-label', `Setup: ${name}${edited ? ', edited' : ''}`);
}

/** True when it's fine to replace the open service (Mac mayReplaceSetup). */
async function mayReplaceSetup() {
  const edited = isEdited();
  const isLive = outputs.live.running || outputs.rec.running || openOutputs.has('foh') || openOutputs.has('stage');
  if (!edited && !isLive) return true;
  const name = settings.serviceTitle || 'Untitled Setup';
  const live = 'You’re live, so people will see the change straight away.';
  // The first button is what Enter does. While live, that's always the safe one.
  const buttons = [];
  if (isLive) buttons.push({ label: 'Keep This Setup', value: 'cancel' });
  if (edited) buttons.push({ label: isLive ? 'Save and Change' : 'Save', value: 'save', primary: !isLive });
  if (!isLive) buttons.push({ label: 'Cancel', value: 'cancel' });
  buttons.push({ label: edited ? 'Don’t Save' : 'Change Setup', value: 'replace', danger: true });
  const answer = await choose({
    title: edited ? `Save changes to “${name}”?` : 'Change setup while you’re live?',
    message: edited ? `If you don’t save, your changes will be lost.${isLive ? `\n\n${live}` : ''}` : live,
    buttons,
  });
  if (answer === 'replace') return true;
  if (answer === 'save') return !!(await saveServiceFile());
  return false;
}

async function openService(path) {
  if (!(await mayReplaceSetup())) return;
  await openServiceFile(path);
  forgetUndo();
  syncSetupTitle();
}

async function newService(entries) {
  if (!(await mayReplaceSetup())) return;
  forgetUndo();
  setSchedule(entries, { title: 'Untitled Setup' });
  markSaved(); // nothing to save until something changes
  settings.serviceSavedOnce = false;
  settings.serviceFile = null;
  saveSettings();
  syncSetupTitle();
}

function setupMenu() {
  const recents = recentServices();
  popMenu($('setupTitle'), [
    { label: 'New Service', action: () => newService([]) },
    { label: 'New from Sunday Template', action: async () => {
      const { verses } = await readChapter('KJV', 'Genesis', 1);
      newService(sundayService(getSongs(), verses.slice(0, 3), uid));
    } },
    { label: 'Open…', hint: 'Ctrl+O', action: () => openService() },
    { label: 'Open Recent', disabled: !recents.length, sub: recents.map((p) => ({ label: fileName(p), action: () => openService(p) })) },
    '-',
    { label: 'Save…', hint: 'Ctrl+S', action: () => saveServiceFile().then(syncSetupTitle) },
    { label: 'Rename…', action: async () => {
      const name = await promptSheet({ title: 'Rename', value: settings.serviceTitle || 'Untitled Setup', ok: 'Rename' });
      if (name?.trim()) {
        settings.serviceTitle = name.trim();
        saveSettings();
        syncSetupTitle();
      }
    } },
    '-',
    { label: 'Song Library', sub: [
      { label: 'Import…', action: importLibraryFile },
      { label: 'Export…', action: exportLibraryFile },
      libraryFolder() ? { label: 'Sync Now', action: syncNow } : { label: 'Share…', action: () => { showTab('settings'); showSettings('library'); } },
    ] },
  ]);
}

// ------------------------------------------------------------------ keyboard (Mac ⌘ → Ctrl)

function onKey(e) {
  if (sheetOpen() || document.querySelector('.pop-menu')) return;
  const tag = e.target.tagName;
  const typing = tag === 'TEXTAREA' || tag === 'SELECT' || (tag === 'INPUT' && !['range', 'checkbox', 'button'].includes(e.target.type));
  const ctrl = e.ctrlKey || e.metaKey;
  const k = e.key.toLowerCase();

  // Always-on shortcuts
  if (ctrl && !e.shiftKey && k === 'o') { e.preventDefault(); openService(); return; }
  if (ctrl && !e.shiftKey && k === 's') { e.preventDefault(); saveServiceFile().then(syncSetupTitle); return; }
  if (ctrl && e.shiftKey && k === 'r') { e.preventDefault(); toggleRecording(); return; }
  if (ctrl && e.shiftKey && k === 'l') { e.preventDefault(); toggleStreaming(); return; }
  if (e.key === 'F5' || (ctrl && k === 'r')) { e.preventDefault(); return; } // a reload would drop the live show
  if (ctrl && !e.shiftKey && /^[1-5]$/.test(e.key)) {
    e.preventDefault();
    showTab(['switcher', 'presentation', 'stage', 'settings', 'audio'][Number(e.key) - 1]);
    return;
  }
  if (ctrl && e.shiftKey && k === 'p') { e.preventDefault(); if (!e.repeat) toggleLast(); return; }
  if (ctrl && e.shiftKey && e.code === 'Space') { e.preventDefault(); if (!e.repeat) togglePlay(); return; }
  if (typing) return;
  // A focused control keeps its own keys: Space flips a switch, it doesn't cut the show.
  if (e.target.closest('input') && !ctrl && e.key !== 'Escape') return;

  if (ctrl && !e.shiftKey && k === 'z') {
    // Undo a removal; leave the key alone when there is nothing to undo.
    const done = page === 'presentation' ? (undoScheduleRemoval() || undoInput()) : (undoInput() || undoScheduleRemoval());
    if (done) e.preventDefault();
    return;
  }
  if (ctrl && !e.shiftKey && k === 'f') { e.preventDefault(); sw.auto(); return; }
  if (ctrl && e.shiftKey && k === 'b') { e.preventDefault(); sw.toggleFtb(); return; }
  if (ctrl && e.shiftKey && k === 'c') { e.preventDefault(); toggleClear(); return; }
  if (ctrl && !e.shiftKey && k === 'k') { e.preventDefault(); toggleBlack(); return; }
  if (ctrl || e.altKey) return;

  // Page Up / Page Down come from the preacher's clicker, so they work on every page.
  const arrows = page !== 'settings';
  if (e.key === 'PageDown' || (arrows && e.key === 'ArrowRight')) {
    e.preventDefault();
    nextSlide();
  } else if (e.key === 'PageUp' || (arrows && e.key === 'ArrowLeft')) {
    e.preventDefault();
    prevSlide();
  } else if (e.key === ' ' && page === 'switcher') {
    if (e.target.closest('button')) return;
    e.preventDefault();
    sw.cut();
  } else if (e.key === 'Enter' && page === 'presentation' && !e.target.closest('button')) {
    e.preventDefault();
    takeCued();
  } else if (e.key === 'Escape') {
    closeMenus();
    if (page !== 'switcher' && page !== 'presentation') return;
    if (page === 'presentation' && isStreamShowingPresentation()) backToCamera();
    sw.clearOverlays();
    saveLive();
  } else if (/^[1-9]$/.test(e.key) && page === 'switcher') {
    const input = sw.inputs[Number(e.key) - 1];
    if (input) {
      e.preventDefault();
      sw.setPreview(input.id);
    }
  }
}

function undoInput() {
  return undoRemoval();
}

// ------------------------------------------------------------------ crash recovery

function liveSession() {
  const s = liveSnapshot();
  const t = pres.stage.timer;
  const output = (kind) => (openOutputs.has(kind) ? { monitor: outputMonitors[kind] ?? null } : null);
  return {
    savedAt: Date.now(),
    ...s,
    clear: pres.clear,
    black: pres.black,
    logoOn: Boolean(pres.logoOn),
    pgm: sw.pgm,
    pvw: sw.pvw,
    pgmName: sw.get(sw.pgm)?.name || '',
    ftb: sw.ftb.on,
    overlays: sw.overlays.filter((o) => o.on).map((o) => o.id),
    timer: t.running ? { ...t } : null,
    projector: output('foh'),
    stage: output('stage'),
    streaming: outputs.live.running,
    recording: outputs.rec.running,
  };
}

async function restoreSession(s) {
  const missing = [];
  if (s.item) restoreLive(s);
  Object.assign(pres, { clear: s.clear, black: s.black, logoOn: s.logoOn });
  if (s.timer) restoreTimer(s.timer);
  // The switcher before the outputs, so they open on the right picture.
  if (sw.get(s.pgm)) sw.pgm = s.pgm;
  else if (s.pgmName) missing.push(`“${s.pgmName}”`);
  if (sw.get(s.pvw)) sw.pvw = s.pvw;
  sw.ftb.on = Boolean(s.ftb);
  for (const o of sw.overlays) o.on = s.overlays.includes(o.id) && !o.autoOff; // a timed name strap has had its turn
  sw.onChange('overlays');
  pushPres();

  const monitors = await listMonitors();
  for (const [kind, output, key, name] of [['foh', s.projector, 'fohMonitor', 'the projector'], ['stage', s.stage, 'stageMonitor', 'the stage display']]) {
    if (!output || openOutputs.has(kind)) continue;
    const monitor = monitorFor(output, monitors);
    if (monitor === undefined) {
      missing.push(name);
      continue;
    }
    settings[key] = monitor == null ? '' : String(monitor);
    await toggleOutput(kind);
  }
  if (s.recording && !outputs.rec.running) await toggleRecording();
  if (s.streaming && !outputs.live.running) await toggleStreaming(true);
  if (missing.length) toast(`Back, except ${missing.join(' and ')}. Check the connection, then turn it on again.`, true);
  else toast('What was live is back');
}

/** Offers back what was live if the last run ended unexpectedly, then starts keeping the note. */
async function startRecovery() {
  const s = interrupted(await loadData('live-session', null));
  // The note stays on disk until the answer, so a second crash here loses nothing.
  if (s) {
    const answer = await choose({
      title: 'Put back what was live?',
      message: `AetherCast closed unexpectedly. This was live:\n\n${summary(s).map((l) => `•  ${l}`).join('\n')}`,
      buttons: [{ label: 'Put It Back', value: 'restore', primary: true }, { label: 'Start With Nothing Live', value: 'cancel' }],
    });
    if (answer === 'restore') await restoreSession(s);
    else sw.clearOverlays();
  }
  const note = makeNoter((session) => saveData('live-session', session));
  note(liveSession());
  setInterval(() => note(liveSession()), 1000);
}

// ------------------------------------------------------------------ start

async function start() {
  Object.assign(settings, await loadData('settings', {}));
  settings.themes = { ...structuredClone(settingsDefaults.themes), ...(settings.themes || {}) };
  settings.destinations = destinationsFrom(settings);
  const look = await loadData('look', null);
  if (look) {
    if (look.mode) pres.mode = look.mode;
    if (look.logo) Object.assign(pres.logo, look.logo);
    if (look.lowerThird) Object.assign(pres.lowerThird, look.lowerThird);
    if (look.stage) Object.assign(pres.stage, look.stage, { timer: { ...pres.stage.timer, ...(look.stage.timer || {}), running: false, accumulated: look.stage.timer?.running ? 0 : look.stage.timer?.accumulated || 0 } });
  }
  applyResolution();
  setupProgramCanvas(settings.gpu !== false);
  syncSetupTitle();

  sw.onChange = (what) => {
    if (what === 'inputs') renderInputs();
    if (what === 'overlays' || what === 'inputs') renderBusPanel();
    renderTally();
    renderPresentation();
  };
  onUpdate((what) => {
    if (what === 'pres' || what === 'slide') renderBusPanel();
    if (what === 'setup') syncSetupTitle();
    if (what === 'settings') renderInputs();
  });

  // A video in the order of service is heard through the mixer (room, stream and recording).
  setSlideVideoAudio((el) => mixer.addSlideVideo(el));
  // NDI: sound from network cameras goes through the mixer; Program can go out as NDI.
  setNdiAudio((input) => mixer.ndiChannel(input));
  const ndi = await ndiInfo();
  if (ndi.available) {
    if (settings.ndiAddresses) setNdiAddresses(settings.ndiAddresses);
    if (settings.ndiSend) ndiOut.start(settings.ndiName || 'AetherCast-PGM', settings.fps, mixer).catch((e) => toast(`NDI: ${e}`, true));
  }
  initWatch({
    sw,
    titleOf: webTitle,
    projector: () => (settings.fohMonitor === '' || settings.fohMonitor == null ? null : Number(settings.fohMonitor)),
    openProjector: async (monitor) => { if (!openOutputs.has('foh')) await toggleOutput('foh', monitor); },
    lift: () => { pres.black = false; pres.logoOn = false; pushPres(); },
    changed: () => { syncScreensKey(); renderTally(); renderBusPanel(); },
  });
  await initSwitcherUi({ sw, mixer, outputs, renderDesk, saved: await loadData('live', null) });
  await initPresent({ sw, projectorOpen: () => openOutputs.has('foh'), streamState: () => outputs.streamState, sending: () => outputs.streamState === 'live' || outputs.rec.running || ndiOut.on, openProjector: () => toggleOutput('foh') });
  initAudioUi({ mixer, act: { save: saveLive, render: renderAudio, addSource: addMicFlow, editTone } });
  initStage({ openStageWindow: () => toggleOutput('stage') });
  initSettingsUi({ sw, mixer, outputs, applyResolution, openOutput: toggleOutput, openOutputs, ticker, graphicsInfo });
  const linkStatus = await initLink({
    sw,
    outputs,
    actions: { record: () => toggleRecording(), stream: () => toggleStreaming(true) },
  });
  await initLinkUi(linkStatus);
  initSync();

  for (const b of document.querySelectorAll('[data-tab]')) b.addEventListener('click', () => showTab(b.dataset.tab));
  $('setupTitle').addEventListener('click', setupMenu);
  $('btnScreens').addEventListener('click', screensMenu);
  $('btnStream').addEventListener('click', () => toggleStreaming());
  $('btnRecord').addEventListener('click', toggleRecording);
  addEventListener('keydown', onKey);
  // A clicked button lets go of the keyboard. Otherwise Space presses it again (FTB!) instead of cutting.
  // Before the click does its work, as that can redraw the button. Pressing one from the keyboard has no detail.
  addEventListener('click', (e) => {
    if (!e.detail || sheetOpen() || !e.target.closest?.('button, input[type="range"], input[type="checkbox"]')) return;
    if (document.activeElement?.matches('button, input[type="range"], input[type="checkbox"]')) document.activeElement.blur();
  }, true);
  document.addEventListener('open-settings', (e) => { showTab('settings'); showSettings(e.detail); });
  if (isNative) addEventListener('contextmenu', (e) => { if (!e.target.closest('input, textarea')) e.preventDefault(); });

  listen('output-closed', (label) => {
    if (openOutputs.delete(label)) syncScreensKey();
  });
  listen('stream-state', async (s) => {
    const name = outputs.destinations.find((d) => d.id === s.id)?.name || 'The stream';
    const before = outputs.states.get(s.id)?.state;
    const over = outputs.streamReport(s);
    if (before && before !== s.state) {
      if (s.state === 'live') notice(before === 'reconnecting' ? `${name} is back` : `Live on ${name}`, 5000);
      if (s.state === 'reconnecting') toast(`${name} dropped: ${s.reason} Reconnecting by itself.`, true);
      if (s.state === 'failed') toast(`${name} couldn’t connect: ${s.reason}`, true);
    }
    if (over) await outputs.stopStreaming();
    syncAirButtons();
  });
  // The connection slowed down or recovered (quality.rs).
  listen('stream-quality', (q) => { if (outputs.live.running) outputs.quality = q; syncAirButtons(); });
  listen('stream-next', ({ gen }) => outputs.nextRecording(gen).catch((e) => console.warn('stream quality', e)));
  listen('stream-swapped', (gen) => outputs.swapped(gen));
  listen('stream-abandoned', (gen) => { if (outputs.next?.gen === gen) outputs.dropNext(); });
  listen('stream-encoder-ended', async () => {
    if (!outputs.live.running) return;
    try {
      if (!(await outputs.restartStream())) toast('The stream stopped and couldn’t be started again.', true);
    } catch (e) {
      toast(`The stream stopped: ${e.message || e}`, true);
    }
    syncAirButtons();
  });

  ticker.onmessage = loop;
  ticker.postMessage(Number(settings.fps) || 30);
  pushPres();
  tickClocks();
  renderAudio();
  showTab('switcher');
  await startRecovery();
  startUpdateChecks({ isLive: () => outputs.live.running || outputs.rec.running || Boolean(pres.slide), say: (text) => notice(text, 12000) });
}

const settingsDefaults = structuredClone(settings);

start().catch((e) => {
  console.error(e);
  toast(`Startup problem: ${e.message || e}`, true);
});

