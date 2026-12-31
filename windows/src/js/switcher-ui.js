// Switcher page — the Mac app's console: Preview | transition column | Program,
// the bus panel (overlays + slides), the input tiles and the audio strips.
// The engines live in switcher.js and mixer.js.
import { invoke, isNative, saveData } from './bridge.js';
import { graphicName, isGraphic } from './graphics.js';
import { graphicSheet, liveView, picturePanel, toneSheet } from './input-panels.js';
import { chooseStinger, loadStinger } from './stinger.js';
import { listening, onListening, toggleCaptions } from './listen.js';
import { toneName } from './tone.js';
import { webLink } from './web-link.js';
import { lightMeter, makeFader, makeMeter } from './fader.js';
import { onProjector, putOnProjector, takeOff, toggleProjector } from './watch.js';
import { BACKGROUNDS, drawBackground, formatDuration } from './render.js';
import { INPUT_FILTERS, INPUT_TYPES, Input, RATES, TRANSITIONS, camerasToRetry, canReconnect, inputGroup } from './switcher.js';
import { pres, settings, notice } from './store.js';
import { ptzPanel } from './ptz-ui.js';
import { QR_POSITIONS, makeQr } from './qr.js';
import { holdFocus, confirmSheet, el, icon, popMenu, promptSheet, sheet, toast } from './ui.js';
import { imageToDataUrl, setSendMode, toggleBlack, toggleClear, SEND_MODES } from './present.js';
import { NDI_TRADEMARK, ndiAvailable, ndiInfo, ndiShortName, ndiSources, openNdiLink, watchNdiSources } from './ndi.js';

let sw;
let mixer;
let outputs;
const $ = (id) => document.getElementById(id);
const view = { perRow: 4, filter: 'All', audio: true };
const tiles = new Map(); // input id -> { root, canvas, … }
const strips = new Map(); // channel id | 'main' -> { … }
let pvwCtx;
let pgmCtx;
let dragging = null; // T-bar drag state
let renderDesk = () => {}; // the Audio page shows the same channels

export function saveLive() {
  saveData('live', {
    inputs: sw.inputs.filter((i) => i.persistable).map((i) => i.toJSON()),
    pvw: sw.pvw,
    pgm: sw.pgm,
    transType: sw.transType,
    transDur: sw.transDur,
    overlays: sw.overlays,
    stinger: sw.stinger?.info || null,
    audio: mixer.toJSON(),
    view,
  });
}

// ------------------------------------------------------------------ layout

function build(page) {
  page.replaceChildren();

  // Dual bus: Preview | transitions | Program
  const bus = el('div', 'dualbus plate');
  const prv = monitor('pvw');
  const pgm = monitor('pgm');
  bus.append(prv, transitionColumn(), pgm);

  // Bus panel: OVERLAYS … | SLIDES …
  const panel = el('div', 'buspanel plate');
  panel.id = 'busPanel';

  // Inputs + audio
  const lower = el('div', 'lower');
  const inputs = el('div', 'inputs plate');
  inputs.id = 'inputsPane';
  const head = el('div', 'sec-head');
  const filters = el('div', 'grp');
  filters.id = 'inputFilters';
  filters.style.cssText = 'display:flex;gap:4px';
  const perRow = el('button', 'key', [el('span', null, ''), icon('chevDown', 'chev')]);
  perRow.id = 'btnPerRow';
  perRow.title = 'Inputs per row';
  perRow.addEventListener('click', () => popMenu(perRow, [3, 4, 5, 6, 7, 8].map((n) => ({
    label: `${n} per Row`, checked: view.perRow === n, action: () => { view.perRow = n; renderInputs(); saveLive(); },
  }))));
  const add = el('button', 'key', [icon('plus'), el('span', null, 'Add Input')]);
  add.addEventListener('click', openAddInput);
  const side = el('button', 'key icon', icon('sliders'));
  side.title = 'Show or hide the audio mixer';
  side.addEventListener('click', () => { view.audio = !view.audio; syncAudioShown(); saveLive(); });
  head.append(el('span', 'title', 'Inputs'), filters, el('span', 'grow'), perRow, add, side);
  const grid = el('div', 'grid');
  grid.id = 'inputGrid';
  inputs.append(head, grid);
  wireDrop(inputs);

  const audio = el('div', 'audio plate');
  audio.id = 'audioPane';
  const ahead = el('div', 'sec-head');
  const addMic = el('button', 'key icon', icon('plus'));
  addMic.title = 'Add a microphone or audio interface';
  addMic.addEventListener('click', addMicFlow);
  ahead.append(el('span', 'title', 'Audio'), el('span', 'grow'), addMic);
  const problem = el('button', 'problem');
  problem.id = 'audioProblem';
  problem.hidden = true;
  const stripsBox = el('div', 'strips');
  stripsBox.id = 'audioStrips';
  audio.append(ahead, problem, stripsBox);
  lower.append(inputs, audio);

  page.append(bus, panel, lower);
  pvwCtx = $('pvwCanvas').getContext('2d');
  pgmCtx = $('pgmCanvas').getContext('2d');
}

function monitor(kind) {
  const isPgm = kind === 'pgm';
  const m = el('div', 'mon');
  const head = el('div', 'mon-head');
  const badge = el('span', `tally-badge ${isPgm ? 'red' : 'green'}`);
  badge.id = `${kind}Badge`;
  const name = el('span', 'name');
  name.id = `${kind}Name`;
  head.append(badge, name);
  if (isPgm) {
    const status = el('span', 'status');
    status.id = 'pgmStatus';
    head.append(status);
  } else {
    const transport = el('div', 'transport');
    transport.id = 'pvwTransport';
    head.append(transport);
  }
  const pic = el('div', 'mon-pic');
  const frame = el('div', 'frame');
  frame.style.setProperty('--frame', isPgm ? 'var(--red-line)' : 'var(--green-line)');
  const c = el('canvas');
  c.id = `${kind}Canvas`;
  c.width = 960;
  c.height = 540;
  frame.append(c);
  if (isPgm) {
    const flag = el('div', 'ftb-flag', 'Audience sees black');
    flag.id = 'ftbFlag';
    flag.hidden = true;
    frame.append(flag);
  }
  frame.addEventListener('dblclick', () => (isPgm ? null : sw.cut()));
  pic.append(frame);
  m.append(head, pic);
  return m;
}

function transitionColumn() {
  const col = el('div', 'tcol');
  const styles = el('div', 'styles');
  for (const t of TRANSITIONS) {
    const b = el('button', 'key', t.label);
    b.dataset.trans = t.id;
    b.addEventListener('click', () => (t.id === 'stinger' ? pickStinger(b) : useTransition(t.id)));
    styles.append(b);
  }
  const rate = el('button', 'key', [el('span', null, ''), icon('chevDown', 'chev')]);
  rate.id = 'btnRate';
  rate.title = 'Transition length';
  rate.addEventListener('click', () => popMenu(rate, RATES.map((ms) => ({
    label: `${ms / 1000} s`, checked: sw.transDur === ms, action: () => { sw.transDur = ms; syncTransition(); saveLive(); },
  }))));
  styles.append(rate);

  const take = el('div', 'take');
  const cut = el('button', 'key primary', 'CUT');
  cut.style.height = '42px';
  cut.title = 'Cut Preview to Program (Space)';
  cut.addEventListener('click', () => sw.cut());
  const auto = el('button', 'key second', 'AUTO');
  auto.id = 'btnAuto';
  auto.style.height = '42px';
  auto.title = 'Run the transition (Ctrl+F)';
  auto.addEventListener('click', () => sw.auto());
  take.append(cut, auto);

  const tbar = el('div', 'tbar');
  tbar.id = 'tbar';
  const scale = el('div', 'scale');
  for (const [v, label] of [[0, '0'], [0.25, ''], [0.5, '50'], [0.75, ''], [1, '100']]) {
    const mark = el('span', 'mark', [label ? el('span', null, label) : null, el('i')]);
    mark.style.top = `calc(12px + (100% - 24px) * ${v} - 7px)`;
    mark.querySelector('i').style.width = label ? '6px' : '4px';
    scale.append(mark);
  }
  const slot = el('div', 'slot');
  slot.style.padding = '12px 0';
  const handle = el('div', 'handle', [el('i'), el('i', 'mid'), el('i')]);
  handle.id = 'tbarHandle';
  slot.append(el('div', 'groove'), handle);
  const ladder = el('div', 'ladder');
  ladder.id = 'tbarLadder';
  for (let i = 0; i < 10; i++) ladder.append(el('i'));
  tbar.append(scale, slot, ladder);
  wireTbar(slot, handle);

  const ftb = el('button', 'key ftb guard', 'FTB');
  ftb.id = 'btnFtb';
  ftb.style.height = '42px';
  ftb.title = 'Fade to black (Ctrl+Shift+B)';
  ftb.addEventListener('click', () => sw.toggleFtb());
  col.append(styles, take, tbar, ftb);
  return col;
}

function useTransition(id) {
  sw.setTransition(id);
  syncTransition();
  saveLive();
}

/** STING: the first press asks for a clip. Pressed again, it offers another. */
async function pickStinger(button) {
  if (sw.stinger && sw.transType !== 'stinger') return useTransition('stinger');
  if (sw.stinger) {
    popMenu(button, [
      { heading: sw.stinger.info.name },
      { label: 'Choose Another Clip…', action: changeStinger },
      { label: 'Remove Clip', action: () => { sw.stinger.close(); sw.stinger = null; useTransition('fade'); } },
    ]);
    return undefined;
  }
  return changeStinger();
}

async function changeStinger() {
  try {
    const next = await chooseStinger(settings.ffmpeg, () => toast('Getting the stinger ready…'));
    if (!next) return;
    const old = sw.stinger;
    sw.stinger = next;
    old?.close();
    useTransition('stinger');
    toast(`Stinger ready: ${next.info.name}. The change happens halfway through.`);
  } catch (e) {
    toast(String(e.message || e), true);
  }
}

function wireTbar(slot, handle) {
  const toP = (clientY) => {
    const r = slot.getBoundingClientRect();
    const travel = r.height - 24 - 24;
    return Math.max(0, Math.min(1, (clientY - r.top - 12 - dragging.grab) / travel));
  };
  handle.addEventListener('pointerdown', (e) => {
    if (!sw.pvw || sw.pvw === sw.pgm) return;
    if (sw.active && !sw.active.manual) return;
    e.preventDefault();
    handle.setPointerCapture(e.pointerId);
    dragging = { grab: e.clientY - handle.getBoundingClientRect().top };
    handle.classList.add('moving');
  });
  handle.addEventListener('pointermove', (e) => {
    if (!dragging) return;
    const p = toP(e.clientY);
    if (p >= 0.94) {
      sw.setManual(1); // completes the transition
      endDrag(handle);
    } else sw.setManual(p);
  });
  const up = () => {
    if (!dragging) return;
    if (sw.active?.manual && sw.active.p <= 0.06) sw.setManual(0);
    endDrag(handle);
  };
  handle.addEventListener('pointerup', up);
  handle.addEventListener('pointercancel', up);
}

function endDrag(handle) {
  dragging = null;
  handle.classList.remove('moving');
}

function syncTbar() {
  const slot = document.querySelector('#tbar .slot');
  const handle = $('tbarHandle');
  if (!slot || !handle) return;
  const p = sw.active ? sw.active.p : 0;
  const travel = slot.clientHeight - 24 - 24;
  handle.style.top = `${12 + p * travel}px`;
  const lit = Math.round(p * 10);
  $('tbarLadder').querySelectorAll('i').forEach((i, k) => i.classList.toggle('on', k < lit));
  $('tbar').classList.toggle('disabled', !sw.pvw || sw.pvw === sw.pgm);
}

function syncTransition() {
  document.querySelectorAll('[data-trans]').forEach((b) => b.classList.toggle('lit-sel', b.dataset.trans === sw.transType));
  const sting = sw.transType === 'stinger' && sw.stinger;
  $('btnRate').firstChild.textContent = `${Math.round(sw.autoDur / 10) / 100} s`;
  $('btnRate').disabled = Boolean(sting);
  $('btnRate').title = sting ? 'A stinger takes as long as its clip' : 'Transition length';
}

// ------------------------------------------------------------------ bus panel

export function renderBusPanel() {
  const panel = $('busPanel');
  if (!panel) return;
  holdFocus(panel);
  panel.replaceChildren();
  const ov = Object.fromEntries(sw.overlays.map((o) => [o.id, o]));
  const left = el('div', 'grp');
  left.append(el('span', 'legend', [icon('lowerThird'), 'Overlays']));

  const lt = el('button', `key${ov.lyrics.on ? ' lit-red' : ''}`, 'Lower Third');
  lt.title = 'Show the live slide as a lower third over the cameras';
  lt.addEventListener('click', () => { sw.toggleOverlay('lyrics'); saveLive(); });
  left.append(lt);

  const pipInput = sw.get(ov.pip.inputId);
  const pipWrap = el('div', 'pip-wrap');
  const pip = el('button', `key${ov.pip.on && pipInput ? ' lit-red' : ''}`, [
    el('span', null, 'PiP'), el('span', null, pipInput ? pipInput.name : 'No input'),
  ]);
  pip.style.gap = '8px';
  pip.disabled = !pipInput;
  pip.addEventListener('click', () => { sw.toggleOverlay('pip'); saveLive(); });
  const pipMenu = el('button', 'key icon', icon('chevDown', 'chev'));
  pipMenu.title = 'Choose the picture-in-picture input';
  pipMenu.addEventListener('click', () => popMenu(pipMenu, [
    ...sw.inputs.map((i, k) => ({ label: `${k + 1}  ${i.name}`, checked: ov.pip.inputId === i.id, action: () => assignPip(i.id) })),
    '-',
    { label: 'No Input', checked: !ov.pip.inputId, action: () => assignPip(null) },
  ]));
  pipWrap.append(pip, pipMenu);
  left.append(pipWrap, el('span', 'hair'));

  const graphics = sw.overlays.filter(isGraphic);
  const gfx = el('button', `key${ov.logo.on || ov.ticker.on || ov.qr.on || graphics.some((g) => g.on) ? ' lit-red' : ''}`, 'Graphics…');
  gfx.addEventListener('click', () => popMenu(gfx, [
    { label: 'Logo', checked: ov.logo.on, action: () => { sw.toggleOverlay('logo'); saveLive(); } },
    { label: 'Ticker', checked: ov.ticker.on, action: () => { sw.toggleOverlay('ticker'); saveLive(); } },
    { label: 'QR Code', checked: ov.qr.on, action: () => { if (ov.qr.link) { sw.toggleOverlay('qr'); saveLive(); } else editQr(ov.qr); } },
    ...(graphics.length ? ['-'] : []),
    ...graphics.map((g) => ({ label: graphicName(g), checked: g.on, action: () => { sw.toggleOverlay(g.id); saveLive(); } })),
    '-',
    { label: 'Add Name Strap…', action: () => editOverlay(null, 'strap') },
    { label: 'Add Picture…', action: () => editOverlay(null, 'picture') },
    ...graphics.map((g) => ({ label: `Edit ${graphicName(g)}…`, action: () => editOverlay(g, g.kind) })),
    '-',
    { label: 'Edit Logo…', action: () => editGraphic(ov.logo) },
    { label: 'Edit Ticker…', action: () => editGraphic(ov.ticker) },
    { label: 'Edit QR Code…', action: () => editQr(ov.qr) },
  ]));
  const clear = el('button', 'key', 'Clear');
  clear.title = 'Take every overlay off (Esc)';
  clear.disabled = !sw.overlays.some((o) => o.on);
  clear.addEventListener('click', () => { sw.clearOverlays(); saveLive(); });
  const cap = el('button', `key${listening.captions ? ' lit-amber' : ''}`, 'Captions');
  cap.title = listening.captions ? 'Live captions are on the stream. Click to take them off.' : 'Show live captions of the preacher’s microphone on the stream and recording';
  cap.setAttribute('aria-pressed', String(listening.captions));
  cap.addEventListener('click', toggleCaptions);
  left.append(gfx, cap, clear);

  const right = el('div', 'grp');
  right.append(el('span', 'legend', 'Slides'));
  const mode = el('button', 'key', [el('span', null, SEND_MODES.find((m) => m.id === pres.mode)?.label || 'Projector + Stream'), icon('chevDown', 'chev')]);
  mode.title = 'Where slides go';
  mode.addEventListener('click', () => popMenu(mode, SEND_MODES.map((m) => ({
    label: m.label, checked: pres.mode === m.id, action: () => setSendMode(m.id),
  }))));
  const hide = el('button', `key${pres.clear ? ' lit-amber' : ''}`, pres.clear ? 'Show Text' : 'Hide Text');
  hide.dataset.k = 'hide-text';
  hide.title = 'Hide the words, keep the background (Ctrl+Shift+C)';
  hide.addEventListener('click', () => toggleClear());
  const black = el('button', `key${pres.black ? ' lit-red' : ''}`, 'Blackout');
  black.title = 'Black out the projector (Ctrl+K)';
  black.addEventListener('click', () => toggleBlack());
  right.append(mode, hide, black);
  panel.append(left, el('span', 'grow'), right);
}

function assignPip(id) {
  const pip = sw.overlays.find((o) => o.id === 'pip');
  pip.inputId = id;
  if (!id) pip.on = false;
  sw.onChange('overlays');
  saveLive();
}

async function editOverlay(g, kind) {
  const answer = await graphicSheet(g, kind, {
    backdrop: $('pgmCanvas'),
    pickImage: () => new Promise((resolve) => {
      pickFile('image/*', async (file) => resolve({ name: file.name.replace(/\.[^.]+$/, '').slice(0, 40), image: await imageToDataUrl(file, 1920, 1080, 'image/png') }));
    }),
  });
  if (!answer) return;
  if (answer === 'remove') sw.removeGraphic(g.id);
  else if (g) { Object.assign(g, answer, { on: g.on }); sw.onChange('overlays'); }
  else sw.addGraphic(answer);
  saveLive();
}

async function editQr(o) {
  const field = (label, control) => el('div', 'field', [el('label', null, label), control]);
  const text = (value, placeholder) => Object.assign(el('input', 'tf'), { value: value || '', placeholder, spellcheck: false });
  const link = text(o.link, 'https://');
  const caption = text(o.caption, 'e.g. Scan to give');
  const position = el('select', 'tf');
  position.append(...QR_POSITIONS.map(([v, l]) => new Option(l, v)));
  position.value = o.position;
  const size = Object.assign(el('input'), { type: 'range', min: 0.08, max: 0.4, step: 0.01 });
  size.value = String(o.size);
  const ok = await sheet({
    title: 'QR Code',
    message: 'People scan it with their phone to give, fill in a connect card or get the notes. Try it with yours before the service.',
    body: el('div', null, [field('Link', link), field('Words under it', caption), field('Position', position), field('Size', size)]),
    cls: 'alert-sheet', buttons: [{ label: 'Cancel', value: false }, { label: 'Save', value: true, kind: 'prominent' }],
  });
  if (!ok) return;
  const next = link.value.trim();
  try {
    if (next) await makeQr(next);
  } catch (e) {
    toast(String(e.message || e), true);
    return;
  }
  Object.assign(o, { link: next, caption: caption.value.trim(), position: position.value, size: Number(size.value) });
  if (!next) o.on = false;
  sw.onChange('overlays');
  saveLive();
}

async function editGraphic(o) {
  if (o.id === 'ticker') {
    const text = await promptSheet({ title: 'Ticker', message: 'Words that scroll along the bottom of the stream.', value: o.text, ok: 'Save', multiline: true });
    if (text == null) return;
    o.text = text.trim();
  } else {
    const input = el('input', 'tf');
    input.value = o.text || '';
    input.style.width = '100%';
    const pick = el('button', 'btn', o.image ? 'Change Picture…' : 'Choose Picture…');
    const remove = el('button', 'btn plain', 'Use Words Instead');
    remove.hidden = !o.image;
    let image = o.image;
    pick.addEventListener('click', () => pickFile('image/*', async (file) => {
      image = await imageToDataUrl(file, 800, 400, 'image/png');
      pick.textContent = 'Change Picture…';
      remove.hidden = false;
    }));
    remove.addEventListener('click', () => { image = null; remove.hidden = true; });
    const body = el('div', null, [
      el('div', 'field', [el('label', null, 'Church name'), input]),
      el('div', 'row', [pick, remove]),
    ]);
    const ok = await sheet({ title: 'Logo', message: 'Shown in the top-left corner of the stream.', body, cls: 'alert-sheet', buttons: [{ label: 'Cancel', value: false }, { label: 'Save', value: true, kind: 'prominent' }] });
    if (!ok) return;
    o.text = input.value.trim();
    o.image = image;
  }
  sw.onChange('overlays');
  saveLive();
}

// ------------------------------------------------------------------ inputs

function visibleInputs() {
  return sw.inputs.filter((i) => view.filter === 'All' || inputGroup(i) === view.filter);
}

export function renderInputs() {
  const grid = $('inputGrid');
  if (!grid) return;
  holdFocus($('inputsPane'));
  // Filters
  const filters = $('inputFilters');
  filters.replaceChildren();
  for (const f of INPUT_FILTERS) {
    const b = el('button', `key${view.filter === f ? ' lit-sel' : ''}`, f);
    b.addEventListener('click', () => { view.filter = f; renderInputs(); saveLive(); });
    filters.append(b);
  }
  $('btnPerRow').firstChild.textContent = `${view.perRow} / Row`;

  grid.replaceChildren();
  tiles.clear();
  const list = visibleInputs();
  if (!sw.inputs.length) {
    grid.style.display = 'flex';
    const empty = el('div', 'empty-state', [
      el('h3', null, 'Add your first input'),
      el('p', null, 'Cameras, video files, pictures and the slides from the Presentation page all become inputs here.'),
      el('div', 'row', [Object.assign(el('button', 'btn prominent', 'Add Input'), { onclick: openAddInput })]),
    ]);
    grid.append(empty);
    return;
  }
  grid.style.display = '';
  grid.style.gridTemplateColumns = `repeat(${view.perRow}, minmax(0, 1fr))`;
  grid.style.justifyContent = 'stretch';
  for (const input of list) grid.append(tile(input, sw.inputs.indexOf(input)));
  if (!list.length) grid.append(el('p', 'hint', `No ${view.filter.toLowerCase()} inputs.`));
  renderTally();
}

function tile(input, index) {
  const root = el('div', 'tile');
  root.dataset.id = input.id;
  root.draggable = true;
  const top = el('div', 'top');
  const nb = el('div', 'namebar', [el('span', 'n', String(index + 1)), el('span', 'nm', input.name), el('span', 'tl')]);
  const x = el('button', 'key icon x', icon('x'));
  x.title = 'Remove this input';
  x.addEventListener('click', (e) => { e.stopPropagation(); removeInput(input); });
  const c = el('canvas');
  c.width = 384;
  c.height = 216;
  const again = el('button', 'key again', 'Reconnect');
  again.title = 'Open this input again. It keeps its place and settings.';
  again.setAttribute('aria-label', `Reconnect ${input.name}`);
  again.hidden = !input.isLost;
  again.addEventListener('click', (e) => { e.stopPropagation(); reconnect(input); });
  again.addEventListener('dblclick', (e) => e.stopPropagation());
  top.append(nb, x, c, again);
  top.title = settings.doubleClickSendsToLive ? 'Click for Preview, double-click to take it live' : 'Click for Preview';
  top.tabIndex = 0;
  top.dataset.k = `tile-${input.id}`;
  top.setAttribute('role', 'group');
  top.setAttribute('aria-label', `Input ${index + 1}, ${input.name}. Enter puts it in Preview.`);
  top.addEventListener('keydown', (e) => {
    if (e.key !== 'Enter' || e.target !== top) return;
    e.preventDefault();
    sw.setPreview(input.id);
  });
  top.addEventListener('click', () => sw.setPreview(input.id));
  top.addEventListener('dblclick', () => { if (settings.doubleClickSendsToLive) sw.cut(input.id); });
  top.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    contextMenu(input, { x: e.clientX, y: e.clientY });
  });
  const tally = el('div', 'tally');
  const level = el('div', 'meter h level');
  for (let i = 0; i < 24; i++) level.append(el('i'));
  level.style.visibility = input.isVideo ? 'visible' : 'hidden';

  const keys = el('div', 'keys');
  const cut = el('button', 'key', 'Cut');
  cut.title = 'Put this input on Program now';
  cut.addEventListener('click', () => sw.cut(input.id));
  keys.append(cut);
  let play = null;
  let mute = null;
  if (input.isVideo) {
    play = el('button', 'key icon', icon('play'));
    play.title = 'Play or pause';
    play.addEventListener('click', () => {
      const v = input.el;
      if (!v) return;
      if (v.paused) v.play().catch(() => {}); else v.pause();
    });
    keys.append(play);
  }
  keys.append(el('span', 'sp'));
  const pipKey = el('button', 'key', 'PiP');
  pipKey.title = 'Show this input as picture-in-picture';
  pipKey.addEventListener('click', () => {
    const pip = sw.overlays.find((o) => o.id === 'pip');
    if (pip.inputId === input.id && pip.on) sw.toggleOverlay('pip', false);
    else {
      pip.inputId = input.id;
      sw.toggleOverlay('pip', true);
    }
    saveLive();
  });
  keys.append(pipKey);
  if (input.isVideo) {
    mute = el('button', 'key icon', icon('speaker'));
    mute.title = 'Mute this video';
    mute.addEventListener('click', () => {
      const ch = mixer.channels.find((k) => k.inputId === input.id);
      if (ch) { ch.mute = !ch.mute; renderAudio(); saveLive(); }
    });
    keys.append(mute);
  }
  let screen = null;
  if (input.type === 'web') {
    screen = el('button', 'key icon', icon('monitor'));
    screen.title = 'Full screen on the projector, or off again (Ctrl+Shift+P)';
    screen.setAttribute('aria-label', `${input.name} on the projector`);
    screen.addEventListener('click', () => toggleProjector(input));
    keys.append(screen);
  }
  const gear = el('button', 'key icon', icon('gear'));
  gear.title = 'Input settings';
  gear.addEventListener('click', () => inputSettings(input));
  keys.append(gear);
  root.append(top, tally, level, keys);

  root.addEventListener('dragstart', (e) => {
    e.dataTransfer.setData('text/x-input', input.id);
    root.classList.add('dragging');
  });
  root.addEventListener('dragend', () => root.classList.remove('dragging'));
  root.addEventListener('dragover', (e) => { if (e.dataTransfer.types.includes('text/x-input')) e.preventDefault(); });
  root.addEventListener('drop', (e) => {
    const id = e.dataTransfer.getData('text/x-input');
    if (!id || id === input.id) return;
    e.preventDefault();
    e.stopPropagation();
    const from = sw.inputs.findIndex((i) => i.id === id);
    const to = sw.inputs.indexOf(input);
    const [moved] = sw.inputs.splice(from, 1);
    sw.inputs.splice(to, 0, moved);
    sw.onChange('inputs');
    saveLive();
  });
  tiles.set(input.id, { root, again, canvas: c, nb, tally, level, cut, play, mute, pipKey, screen });
  return root;
}

function contextMenu(input, at) {
  const pip = sw.overlays.find((o) => o.id === 'pip');
  popMenu(at, [
    { label: 'Go Live Now', action: () => sw.cut(input.id), disabled: input.id === sw.pgm },
    { label: 'Put in Preview', action: () => sw.setPreview(input.id), disabled: input.id === sw.pvw },
    { label: 'Picture in Picture', checked: pip.inputId === input.id && pip.on, action: () => { pip.inputId = input.id; sw.toggleOverlay('pip', !(pip.on && pip.inputId === input.id)); saveLive(); } },
    ...(input.type === 'web' ? [{ label: 'Full Screen on Projector', hint: 'Ctrl+Shift+P', checked: onProjector()?.id === input.id, action: () => toggleProjector(input) }] : []),
    '-',
    ...(canReconnect(input) ? [{ label: 'Reconnect', action: () => reconnect(input) }] : []),
    { label: 'Input Settings…', action: () => inputSettings(input) },
    '-',
    { label: 'Remove', danger: true, action: () => removeInput(input) },
  ]);
}

async function removeInput(input) {
  if (sw.isOnAir(input.id)) {
    const ok = await confirmSheet({
      title: `Remove “${input.name}”?`,
      message: 'It is on air right now. The audience will see what is in Preview instead.',
      ok: 'Remove', danger: true,
    });
    if (!ok) return;
    if (input.id === sw.pgm && sw.pvw && sw.pvw !== input.id) sw.cut();
  }
  if (onProjector()?.id === input.id) await takeOff();
  mixer.channels.filter((c) => c.inputId === input.id).forEach((c) => { c.parked = true; });
  sw.remove(input.id);
  notice(`Removed ${input.name} — Ctrl+Z to undo`, 8000);
  saveLive();
}

/** Ctrl+Z on the Switcher. Returns false when there was nothing to undo. */
export function undoRemoval() {
  const input = sw.restoreRemoved();
  if (!input) return false;
  mixer.channels.filter((c) => c.inputId === input.id).forEach((c) => { c.parked = false; });
  notice(`Restored ${input.name}`, 3000);
  saveLive();
  return true;
}

/** A new setup was opened: the undo copy belongs to the old one. */
export function forgetUndo() {
  if (sw.removed) mixer.removeForInput(sw.removed.input.id);
  sw.forgetRemoved();
}

async function inputSettings(input) {
  const name = el('input', 'tf');
  name.value = input.name;
  name.style.width = '100%';
  const body = el('div', null, [el('div', 'field', [el('label', null, 'Name'), name])]);
  const framed = ['camera', 'ndi', 'screen', 'web', 'video', 'image'].includes(input.type) && picturePanel(input);
  const extra = {};
  if (input.type === 'camera') {
    const sel = el('select', 'tf');
    const devices = (await navigator.mediaDevices?.enumerateDevices?.().catch(() => []) || []).filter((d) => d.kind === 'videoinput');
    sel.append(...devices.map((d, i) => new Option(d.label || `Camera ${i + 1}`, d.deviceId)));
    sel.value = input.config.deviceId || '';
    extra.device = sel;
    body.append(el('div', 'field', [el('label', null, 'Camera'), sel]));
  }
  if (input.type === 'ndi') {
    const sel = el('select', 'tf');
    const sources = [...new Set([...ndiSources, input.config.deviceId].filter(Boolean))];
    if (!input.config.deviceId) sel.append(new Option('Choose a source', ''));
    sel.append(...sources.map((s) => new Option(s, s)));
    sel.value = input.config.deviceId || '';
    extra.device = sel;
    body.append(el('div', 'field', [el('label', null, 'Device'), sel]));
  }
  if (input.type === 'background') {
    const sel = el('select', 'tf');
    sel.append(...BACKGROUNDS.map((b) => new Option(`${b.name} (${b.mood})`, b.id)));
    sel.value = input.config.bg || 'celestialNebula';
    extra.bg = sel;
    body.append(el('div', 'field', [el('label', null, 'Background'), sel]));
  }
  if (input.type === 'color') {
    const c = el('input');
    c.type = 'color';
    c.value = input.config.color || '#000000';
    extra.color = c;
    body.append(el('div', 'field', [el('label', null, 'Colour'), c]));
  }
  if (input.type === 'countdown') {
    const time = el('input', 'tf');
    time.type = 'time';
    time.value = input.config.targetTime || '';
    const title = el('input', 'tf');
    title.value = input.config.title || 'Service begins';
    extra.time = time;
    extra.title = title;
    body.append(el('div', 'field', [el('label', null, 'Count down to (empty: use the Stage timer)'), time]),
      el('div', 'field', [el('label', null, 'Words above the clock'), title]));
  }
  if (input.type === 'web') {
    extra.url = Object.assign(el('input', 'tf'), { value: input.config.url || '', spellcheck: false });
    body.append(el('div', 'field', [el('label', null, 'Link'), extra.url]));
  }
  if (input.isVideo) {
    const loop = el('input', 'switch');
    loop.type = 'checkbox';
    loop.checked = input.config.loop !== false;
    extra.loop = loop;
    body.append(el('div', 'srow', [el('div', 'lbl', el('b', null, 'Loop')), loop]));
  }
  let ptz;
  if (['camera', 'ndi'].includes(input.type)) {
    ptz = ptzPanel({ input, isLive: () => sw.pgm === input.id, picture: () => tiles.get(input.id)?.canvas, save: saveLive });
    body.append(ptz.node);
  }
  const view = framed && !ptz && liveView(() => tiles.get(input.id)?.canvas);
  if (framed) {
    const side = el('div', null, [...body.childNodes]);
    body.className = 'cam-sheet';
    body.append(el('div', null, [ptz ? ptz.view : view.node, framed.node]), side);
  }
  const buttons = [{ label: 'Cancel', value: false }, { label: 'Done', value: true, kind: 'prominent' }];
  if (canReconnect(input)) buttons.unshift({ label: 'Reconnect', value: 'reconnect', left: true });
  const v = await sheet({ title: 'Input Settings', body, buttons, width: framed ? 820 : 420 });
  ptz?.close(Boolean(v));
  view?.close?.();
  if (!v) { framed?.cancel?.(); return; }
  input.name = name.value.trim().slice(0, 40) || input.name;
  if (extra.device && extra.device.value !== input.config.deviceId) {
    input.config.deviceId = extra.device.value;
    input.start();
  }
  if (extra.bg) input.config.bg = extra.bg.value;
  if (extra.color) input.config.color = extra.color.value;
  if (extra.time) {
    input.config.targetTime = extra.time.value;
    input.config.title = extra.title.value.trim();
  }
  if (extra.loop) {
    input.config.loop = extra.loop.checked;
    if (input.el) input.el.loop = extra.loop.checked;
  }
  if (extra.url && extra.url.value.trim() !== input.config.url) {
    const url = webLink(extra.url.value);
    if (!url) toast('That isn’t a web address.', true);
    else {
      input.config.url = url;
      if (v !== 'reconnect') await invoke('web_open', { id: input.id, url, title: webTitle(input) }).catch((e) => toast(String(e.message || e), true));
    }
  }
  const ch = mixer.channels.find((c) => c.inputId === input.id);
  if (ch) ch.name = input.name;
  renderInputs();
  renderAudio();
  saveLive();
  if (v === 'reconnect') await reconnect(input);
}

/** Opens an input again in place. One at a time: a second press while it's opening is ignored. */
async function reconnect(input) {
  if (input.opening) return;
  input.opening = true;
  try {
    await startInput(input);
  } finally {
    input.opening = false;
  }
}

/** A camera that was unplugged comes back by itself once it's plugged in again. */
async function retryCameras() {
  if (!sw.inputs.some((i) => i.type === 'camera' && i.isLost)) return;
  const devices = await navigator.mediaDevices?.enumerateDevices?.().catch(() => []) || [];
  const ids = devices.filter((d) => d.kind === 'videoinput').map((d) => d.deviceId);
  for (const input of camerasToRetry(sw.inputs, ids, Date.now())) reconnect(input);
}

export const webTitle = (input) => `AetherCast Web: ${input.name}`;
let heard; // resolves on the first click: sound can't start before one
const firstClick = new Promise((resolve) => { heard = resolve; });

/** Opens the input's picture, and its sound if it brings any. */
async function startInput(input) {
  if (input.type === 'web') {
    try {
      await invoke('web_open', { id: input.id, url: input.config.url, title: webTitle(input) });
    } catch (e) {
      toast(String(e.message || e), true);
      return;
    }
    // A press here is also what lets this window ask for the page's picture.
    const go = await sheet({
      title: 'Where should it show?',
      message: `The page is open in its own window. Get it ready there: sign in, skip ads and start the video.

Put on Projector fills the room's screen, with sound from this computer.

Use in Switcher brings it in for the stream and recording. Pick “${webTitle(input)}” from the list, and keep its window open and not minimised.

You can do both. Each input has a projector button.`,
      cls: 'alert-sheet', buttons: [{ label: 'Later', value: false, left: true }, { label: 'Use in Switcher', value: true }, { label: 'Put on Projector', value: 'projector', kind: 'prominent' }],
    });
    if (go !== true) {
      input.status = 'Not in the Switcher yet';
      if (go === 'projector') await putOnProjector(input);
      return;
    }
  }
  await input.start();
  if (input.type === 'web' && input.stream && !mixer.addStream(input)) {
    toast('Picture only: Windows didn’t share this page’s sound. To send its sound too, reconnect and turn on sound in the list, or add your sound card under Audio.', true);
  }
  if (input.isVideo && input.el) {
    await firstClick;
    if (!input.el || !sw.get(input.id)) return;
    mixer.removeForInput(input.id);
    mixer.addMedia(input);
  }
  renderAudio();
}

// ------------------------------------------------------------------ add inputs

/** Everything that can become an input, on one page, as on the Mac. One click adds it, and the
    page stays open so a whole setup can be added in one go. */
function openAddInput() {
  let close;
  let status;
  let open = true;
  let count = 0;
  const added = (input) => {
    if (!input) return;
    count++;
    if (status) status.textContent = `Added ${input.name}${count > 1 ? ` · ${count} inputs so far` : ''}`;
    if (open) renderCameras();
  };
  const add = async (desc) => {
    const input = sw.add(new Input({ ...desc, name: freeName(desc.name || INPUT_TYPES.find((t) => t.type === desc.type).name) }));
    renderInputs();
    if (desc.type !== 'screen') added(input);
    await startInput(input);
    if (desc.type === 'screen') {
      if (input.stream) added(input);
      else { // the choice of screen was cancelled
        sw.remove(input.id);
        sw.forgetRemoved();
        renderInputs();
      }
    }
    saveLive();
    return input;
  };

  const section = (title, ...kids) => el('section', 'add-part', [el('h3', null, title), ...kids]);
  const note = (text, warn) => el('p', `hint${warn ? ' warn' : ''}`, text);
  const row = (pic, title, detail, label, action) => {
    const b = el('button', 'btn', label);
    b.type = 'button';
    b.setAttribute('aria-label', `${label.replace('…', '')}: ${title}`);
    b.addEventListener('click', action);
    const words = el('div', 'words', [el('div', 'tt', title), ...(detail ? [el('div', 'dt', detail)] : [])]);
    words.title = detail ? `${title}\n${detail}` : title;
    return el('div', 'add-row', [icon(pic), words, b]);
  };
  const typeRow = (type, label, action, title) => {
    const t = INPUT_TYPES.find((x) => x.type === type);
    return row(t.icon, title || t.name, t.desc, label, action);
  };
  const again = (type, deviceId) => (sw.inputs.some((i) => i.type === type && i.config.deviceId === deviceId) ? 'Add Again' : 'Add');

  // Cameras: the ones plugged in, and NDI ones on the network
  const cameraList = el('div', 'add-list');
  let cameras = null; // null while looking
  let blocked = false;
  const cameraName = (d) => (d.label || 'Camera').replace(/\s*\([0-9a-f]{4}:[0-9a-f]{4}\)/i, '');
  const findCameras = async (ask = false) => {
    if (ask) {
      blocked = false;
      try {
        (await navigator.mediaDevices.getUserMedia({ video: true })).getTracks().forEach((t) => t.stop());
      } catch (e) {
        blocked = e.name === 'NotAllowedError';
      }
    }
    cameras = (await navigator.mediaDevices.enumerateDevices().catch(() => [])).filter((d) => d.kind === 'videoinput');
    if (open) renderCameras();
  };
  const ndiLink = (label, which) => Object.assign(el('button', 'btn', label), { type: 'button', onclick: () => openNdiLink(which) });
  function renderCameras() {
    const kids = [];
    // Their names stay hidden until Windows lets AetherCast use cameras.
    const hidden = cameras?.length && cameras.every((d) => !d.label);
    if (blocked) kids.push(note('AetherCast isn’t allowed to use cameras. Allow it in Windows Settings › Privacy › Camera, then click Refresh.', true));
    else if (hidden) kids.push(row('camera', 'Cameras on this computer', 'Windows may ask if AetherCast can use them', 'Find', () => findCameras(true)));
    else if (cameras && !cameras.length && !ndiSources.length) kids.push(note('No cameras found. Plug one in and it appears here.'));
    if (!hidden && !blocked) {
      for (const d of cameras || []) {
        kids.push(row('camera', cameraName(d), '', again('camera', d.deviceId), () => add({ type: 'camera', name: cameraName(d), config: { deviceId: d.deviceId } })));
      }
    }
    for (const source of ndiSources) {
      kids.push(row('network', ndiShortName(source), `NDI · ${source}`, again('ndi', source), () => add({ type: 'ndi', name: ndiShortName(source), config: { deviceId: source } })));
    }
    if (!ndiAvailable()) {
      kids.push(note(`For NDI® and NDI|HX network cameras, install NDI’s free library. ${NDI_TRADEMARK}`),
        el('div', 'row', [ndiLink('Download from NDI', 'download'), ndiLink('ndi.video', 'website')]));
    } else if (!ndiSources.length) {
      kids.push(note('NDI and NDI|HX cameras on your network appear here. If one doesn’t, add its address in Settings › NDI.'));
    }
    // Keep the keyboard where it was when the list is drawn again.
    const at = [...cameraList.querySelectorAll('button')].indexOf(document.activeElement);
    cameraList.replaceChildren(...kids);
    if (at >= 0) cameraList.querySelectorAll('button')[at]?.focus();
  }
  const refresh = Object.assign(el('button', 'btn', 'Refresh'), { type: 'button', title: 'Look again for cameras', onclick: () => findCameras(blocked) });
  const cameraPart = el('section', 'add-part', [el('div', 'top', [el('h3', null, 'Cameras'), refresh]), cameraList]);

  // A link: its page opens in a window of its own, and asks where to show it.
  const link = Object.assign(el('input', 'tf'), { type: 'text', placeholder: 'Paste a link', ariaLabel: 'Link to a live stream or web page', spellcheck: false });
  link.dataset.enter = 'own';
  const go = Object.assign(el('button', 'btn', 'Add'), { type: 'button', disabled: true, ariaLabel: 'Add: live stream or web page' });
  const bad = note('That doesn’t look like a web link. It should start with https://', true);
  bad.hidden = true;
  link.addEventListener('input', () => {
    go.disabled = !webLink(link.value);
    bad.hidden = true;
  });
  const addLink = () => {
    const url = webLink(link.value);
    bad.hidden = Boolean(url) || !link.value.trim();
    if (!url) return;
    close(null);
    add({ type: 'web', name: new URL(url).hostname.replace(/^www\./, ''), config: { url } });
  };
  link.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); addLink(); } });
  go.addEventListener('click', addLink);

  const chooseVideo = async () => {
    if (!isNative) { pickFile('video/*', async (file) => added(await addFile(file))); return; }
    // By its place on disk, so it comes back next time.
    const path = await invoke('pick_open', { title: 'Choose a video', filters: [{ name: 'Video', extensions: ['mp4', 'm4v', 'mov', 'webm', 'mkv', 'avi'] }], directory: null });
    if (!path) return;
    const input = await add({ type: 'video', name: path.split(/[\\/]/).pop().replace(/\.[^.]+$/, ''), config: { path } });
    if (input.el) input.el.play().catch(() => {});
    else toast('This video can’t be played. MP4 with H.264 works everywhere.', true);
  };

  const backs = el('div', 'bg-grid');
  const waiting = [];
  for (const b of BACKGROUNDS) {
    const c = Object.assign(el('canvas'), { width: 240, height: 135 });
    const cell = Object.assign(el('button', 'bg-cell', [c, el('span', null, b.name)]), { type: 'button', title: `Add ${b.name}` });
    cell.addEventListener('click', () => add({ type: 'background', name: b.name, config: { bg: b.id } }));
    backs.append(cell);
    waiting.push(() => drawBackground(c.getContext('2d'), 240, 135, b.id, 6));
  }
  // One at a time, with a gap: the live picture is drawn on this thread too and mustn't stutter.
  const next = () => { if (!open) return; waiting.shift()?.(); if (waiting.length) setTimeout(next, 40); };
  setTimeout(next, 0);

  const body = el('div', 'add-cols', [
    el('div', 'add-col', [
      cameraPart,
      section('Live stream or web page', el('div', 'add-link', [link, go]), bad, note('YouTube, Facebook or any page. Only show what your church has permission to use.')),
      section('Screens', typeRow('screen', 'Choose…', () => add({ type: 'screen' }), 'Screen or app window')),
    ]),
    el('div', 'add-col', [
      section('Slides, files and tools', el('div', 'add-list', [
        typeRow('slides', 'Add', () => add({ type: 'slides' })),
        typeRow('video', 'Choose…', chooseVideo),
        typeRow('image', 'Choose…', () => pickFile('image/*', async (file) => added(await addFile(file)))),
        typeRow('countdown', 'Add', () => add({ type: 'countdown' })),
        typeRow('color', 'Add', () => add({ type: 'color', config: { color: '#000000' } })),
        typeRow('bars', 'Add', () => add({ type: 'bars' })),
      ])),
      section('Motion backgrounds', backs),
    ]),
  ]);

  renderCameras();
  findCameras();
  const plugged = () => findCameras();
  navigator.mediaDevices.addEventListener('devicechange', plugged);
  let stopNdi = () => {};
  ndiInfo(true).then(() => {
    if (!open) return;
    renderCameras();
    if (ndiAvailable()) stopNdi = watchNdiSources(renderCameras);
  });
  sheet({
    title: 'Add Inputs',
    message: sw.inputs.length ? 'Add everything you need, then click Done. What’s live now won’t change.' : 'Add everything you need, then click Done. The first one goes straight to Program.',
    body, cls: 'add-sheet',
    buttons: [{ label: 'Done', value: null, kind: 'prominent' }],
    onOpen: (box, c) => {
      close = c;
      status = box.querySelector('footer .sp');
      status.setAttribute('role', 'status');
      status.textContent = 'Nothing added yet';
    },
  }).then(() => {
    open = false;
    navigator.mediaDevices.removeEventListener('devicechange', plugged);
    stopNdi();
  });
}

/** "Slides", then "Slides 2", so two inputs never look the same in a list. */
function freeName(name) {
  const base = name.slice(0, 32).trim() || 'Input';
  let n = 1;
  let free = base;
  while (sw.inputs.some((i) => i.name === free)) free = `${base} ${++n}`;
  return free;
}

function pickFile(accept, fn) {
  const pick = $('filePick');
  pick.accept = accept;
  pick.multiple = false;
  pick.onchange = () => {
    const file = pick.files[0];
    pick.value = '';
    if (file) fn(file);
  };
  pick.click();
}

/** Adds a picture or video. Gives back the input, or nothing if it can't be used. */
async function addFile(file) {
  if (file.type.startsWith('video/')) {
    const input = new Input({ type: 'video' });
    const ready = input.attachFile(file);
    sw.add(input);
    renderInputs();
    try {
      await ready;
    } catch (e) {
      sw.remove(input.id);
      sw.forgetRemoved();
      toast(e.message, true);
      return null;
    }
    mixer.addMedia(input);
    input.el.play().catch(() => {});
    return input;
  } else if (file.type.startsWith('image/')) {
    const src = await imageToDataUrl(file, 1920, 1080, file.type === 'image/png' ? 'image/png' : 'image/jpeg');
    const input = sw.add(new Input({ type: 'image', name: file.name.replace(/\.[^.]+$/, '').slice(0, 32), config: { src } }));
    await input.start();
    renderInputs();
    saveLive();
    return input;
  }
  return null;
}

function wireDrop(pane) {
  pane.addEventListener('dragover', (e) => {
    if (!e.dataTransfer.types.includes('Files')) return;
    e.preventDefault();
    pane.classList.add('drop');
  });
  pane.addEventListener('dragleave', (e) => { if (!pane.contains(e.relatedTarget)) pane.classList.remove('drop'); });
  pane.addEventListener('drop', async (e) => {
    pane.classList.remove('drop');
    if (!e.dataTransfer.files.length) return;
    e.preventDefault();
    for (const f of e.dataTransfer.files) await addFile(f);
  });
}

// ------------------------------------------------------------------ tally, monitors

export function renderTally() {
  const pgmIn = sw.get(sw.active?.to || sw.pgm);
  const pvwIn = sw.get(sw.pvw);
  const num = (i) => (i ? sw.inputs.indexOf(i) + 1 : '–');
  if (!$('pgmBadge')) return;
  $('pgmBadge').textContent = `${num(pgmIn)} PGM`;
  $('pgmName').textContent = pgmIn?.name || 'No input';
  $('pvwBadge').textContent = `${num(pvwIn)} PRV`;
  $('pvwName').textContent = pvwIn?.name || 'No input';
  $('pvwName').classList.toggle('dim', !pvwIn);
  $('ftbFlag').hidden = !sw.ftb.on;
  $('btnFtb').classList.toggle('lit-red', sw.ftb.on);
  $('btnAuto').classList.toggle('lit-red', Boolean(sw.active && !sw.active.manual));
  const pip = sw.overlays.find((o) => o.id === 'pip');
  for (const [id, t] of tiles) {
    const onPgm = id === sw.pgm || id === sw.active?.to;
    const onPvw = !onPgm && id === sw.pvw;
    const tl = t.nb.querySelector('.tl');
    tl.className = `tl${onPgm ? ' pgm' : onPvw ? ' prv' : ''}`;
    tl.textContent = onPgm ? 'PGM' : onPvw ? 'PRV' : '';
    t.tally.className = `tally${onPgm ? ' pgm' : onPvw ? ' prv' : ''}`;
    t.cut.disabled = onPgm;
    t.pipKey.classList.toggle('lit-red', pip.on && pip.inputId === id);
    t.screen?.classList.toggle('lit-red', onProjector()?.id === id);
    t.screen?.setAttribute('aria-pressed', String(onProjector()?.id === id));
  }
  syncTransition();
  syncPvwTransport();
}

function syncPvwTransport() {
  const box = $('pvwTransport');
  if (!box) return;
  const input = sw.get(sw.pvw);
  if (!input?.isVideo || !input.el) {
    if (box.childElementCount) box.replaceChildren();
    box.dataset.id = '';
    return;
  }
  if (box.dataset.id !== input.id) {
    box.dataset.id = input.id;
    const play = el('button', 'key icon', icon('play'));
    play.title = 'Play or pause';
    play.addEventListener('click', () => (input.el.paused ? input.el.play().catch(() => {}) : input.el.pause()));
    const restart = el('button', 'key', 'Restart');
    restart.addEventListener('click', () => { input.el.currentTime = 0; });
    const scrub = el('div', 'scrub', el('div', 'bar', el('i')));
    scrub.addEventListener('pointerdown', (e) => {
      const r = scrub.getBoundingClientRect();
      if (input.el.duration) input.el.currentTime = ((e.clientX - r.left) / r.width) * input.el.duration;
    });
    box.replaceChildren(play, restart, scrub, el('span', 'time'));
  }
  const v = input.el;
  box.querySelector('.key.icon').replaceChildren(icon(v.paused ? 'play' : 'pause'));
  box.querySelector('.scrub i').style.width = `${v.duration ? (v.currentTime / v.duration) * 100 : 0}%`;
  const left = v.duration ? (v.duration - v.currentTime) * 1000 : 0;
  const time = box.querySelector('.time');
  time.textContent = `-${formatDuration(left)}`;
  time.classList.toggle('warn', left < 10000 && !v.loop);
}

// ------------------------------------------------------------------ audio

export function renderAudio() {
  renderDesk();
  const box = $('audioStrips');
  if (!box) return;
  holdFocus(box);
  box.replaceChildren();
  strips.clear();
  box.append(strip({ id: 'main', name: 'Main', master: true }));
  for (const ch of mixer.channels) if (!ch.parked) box.append(strip(ch));
  const broken = mixer.channels.filter((c) => c.error);
  const problem = $('audioProblem');
  problem.hidden = !broken.length;
  problem.textContent = broken.length ? `${broken.map((c) => c.name).join(', ')} isn’t sending sound. Check it is plugged in, then click here to try again.` : '';
  problem.onclick = async () => {
    for (const c of broken) {
      mixer.remove(c.id);
      await mixer.addMic({ deviceId: c.deviceId, name: c.name, vol: c.vol, mute: c.mute, afv: c.afv, tone: c.tone, balance: c.balance, id: c.id });
    }
    saveLive();
  };
}

function strip(ch) {
  const isMain = ch.master;
  const state = isMain ? mixer.master : ch;
  const root = el('div', `strip${state.mute ? ' muted' : ''}`);
  const nm = el('div', 'nm', ch.name);
  nm.title = ch.name;
  if (!isMain) {
    nm.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      popMenu({ x: e.clientX, y: e.clientY }, [
        { label: 'Tone…', action: () => editTone(ch) },
        { label: 'Rename…', action: async () => { const n = await promptSheet({ title: 'Rename', value: ch.name }); if (n?.trim()) { ch.name = n.trim(); renderAudio(); saveLive(); } } },
        { label: 'Follow Video', checked: ch.afv, disabled: !ch.inputId, action: () => { ch.afv = !ch.afv; saveLive(); } },
        ...(ch.kind === 'mic' ? ['-', { label: 'Remove', danger: true, action: () => { mixer.remove(ch.id); saveLive(); } }] : []),
      ]);
    });
  } else {
    nm.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      popMenu({ x: e.clientX, y: e.clientY }, [
        { label: 'Listen on This Computer', checked: mixer.master.monitor, action: () => { mixer.ensure(); mixer.master.monitor = !mixer.master.monitor; mixer.applyMaster(); } },
      ]);
    });
  }
  const bodyEl = el('div', 'body');
  const pct = el('div', 'pct');
  const { node: fader, place: placeFader } = makeFader({
    id: ch.id, name: ch.name, state,
    onStart: () => mixer.ensure(),
    onSet: () => { if (isMain) mixer.applyMaster(); showPct(); },
    onDone: saveLive,
  });
  const showPct = () => { pct.textContent = `${Math.round(state.vol * 100)}%`; };
  const place = () => { placeFader(); showPct(); };
  const meters = el('div', 'meters');
  const mL = makeMeter();
  const mR = makeMeter();
  meters.append(mL, mR);
  bodyEl.append(fader, meters);
  const mute = el('button', `key${state.mute ? ' lit-red' : ''}`, 'Mute');
  mute.style.width = '100%';
  mute.dataset.k = `mute-${ch.id}`;
  mute.setAttribute('aria-label', `Mute ${ch.name}`);
  mute.setAttribute('aria-pressed', String(Boolean(state.mute)));
  mute.addEventListener('click', () => {
    state.mute = !state.mute;
    if (isMain) mixer.applyMaster();
    renderAudio();
    saveLive();
  });
  root.append(nm, bodyEl, pct);
  if (!isMain) {
    const name = toneName(ch.tone);
    const tone = el('button', `key${name !== 'Off' ? ' lit-sel' : ''}`, 'Tone');
    tone.style.width = '100%';
    tone.dataset.k = `tone-${ch.id}`;
    tone.setAttribute('aria-label', `Tone, ${ch.name}`);
    tone.title = `Tone and level: ${name}`;
    tone.addEventListener('click', () => editTone(ch));
    root.append(tone);
  }
  root.append(mute);

  requestAnimationFrame(place);
  strips.set(ch.id, { mL, mR, state, place });
  return root;
}

export async function editTone(ch) {
  mixer.ensure();
  await toneSheet(ch, mixer);
  renderAudio();
  saveLive();
}

export function drawMeters() {
  for (const [, s] of strips) {
    lightMeter(s.mL, s.state.levels?.[0]);
    lightMeter(s.mR, s.state.levels?.[1]);
  }
  for (const ch of mixer.channels) {
    const t = ch.inputId && tiles.get(ch.inputId);
    if (t) lightMeter(t.level, ch.level);
  }
}

function syncAudioShown() {
  $('audioPane').hidden = !view.audio;
}

export async function addMicFlow() {
  mixer.ensure();
  try {
    const s = await navigator.mediaDevices.getUserMedia({ audio: true });
    s.getTracks().forEach((t) => t.stop());
  } catch {
    toast('Microphone access was blocked. Allow it in Windows Settings › Privacy › Microphone.', true);
    return;
  }
  const devices = (await navigator.mediaDevices.enumerateDevices()).filter((d) => d.kind === 'audioinput' && d.deviceId !== 'communications');
  const used = new Set(mixer.channels.map((c) => c.deviceId));
  const options = devices.filter((d) => !used.has(d.deviceId));
  if (!options.length) {
    toast('Every audio input is already in the mixer.');
    return;
  }
  const list = el('div');
  let close;
  for (const d of options) {
    const b = el('button', 'choice', [el('span', 'ic', icon('wave')), el('div', null, [
      el('div', 'tt', d.label || 'Microphone'), el('div', 'dt', d.deviceId === 'default' ? 'Windows default input' : 'Audio input'),
    ])]);
    b.addEventListener('click', async () => {
      close(null);
      await mixer.addMic({ deviceId: d.deviceId });
      saveLive();
    });
    list.append(b);
  }
  sheet({ title: 'Add Audio', body: list, width: 440, buttons: [{ label: 'Cancel', value: null }], onOpen: (_, c) => { close = c; } });
}

// ------------------------------------------------------------------ frame loop

let thumbCursor = 0;
/** Called every frame by app.js while the Switcher is showing. */
export function drawSwitcher(t, env, programCanvas) {
  pgmCtx.drawImage(programCanvas, 0, 0, 960, 540);
  sw.renderPreview(pvwCtx, 960, 540, t, env);
  const list = sw.inputs.filter((i) => tiles.has(i.id));
  for (let k = 0; k < Math.min(3, list.length); k++) {
    const input = list[thumbCursor++ % list.length];
    const c = tiles.get(input.id)?.canvas;
    if (c) input.draw(c.getContext('2d'), c.width, c.height, t, env);
  }
  for (const [id, tl] of tiles) {
    tl.again.hidden = !sw.get(id)?.isLost;
    if (tl.play) {
      const paused = sw.get(id)?.el?.paused ?? true;
      if (tl.play.dataset.p !== String(paused)) {
        tl.play.dataset.p = String(paused);
        tl.play.replaceChildren(icon(paused ? 'play' : 'pause'));
      }
    }
    if (tl.mute) {
      const ch = mixer.channels.find((c) => c.inputId === id);
      tl.mute.classList.toggle('lit-red', Boolean(ch?.mute));
    }
  }
  syncTbar();
  syncPvwTransport();
}

/** Programme status at the top right: resolution, recording and stream times. */
export function syncPgmStatus(res) {
  const box = $('pgmStatus');
  if (!box) return;
  box.replaceChildren();
  if (outputs.rec.running) box.append(el('span', 'red', `REC ${formatDuration(Date.now() - outputs.rec.startedAt)}`));
  if (outputs.live.running) box.append(el('span', 'red', `ON AIR ${formatDuration(Date.now() - outputs.live.startedAt)}`));
  box.append(el('span', 'dim', res));
}

// ------------------------------------------------------------------ init

export async function initSwitcherUi(opts) {
  ({ sw, mixer, outputs } = opts);
  renderDesk = opts.renderDesk || renderDesk;
  const saved = opts.saved;
  build($('page-switcher'));
  if (saved?.view) Object.assign(view, saved.view);

  if (saved?.inputs?.length) {
    for (const d of saved.inputs) sw.add(new Input(d));
    if (saved.pvw && sw.get(saved.pvw)) sw.pvw = saved.pvw;
    if (saved.pgm && sw.get(saved.pgm)) sw.pgm = saved.pgm;
    sw.setTransition(saved.transType || 'fade');
    sw.transDur = RATES.includes(saved.transDur) ? saved.transDur : 500;
    if (saved.overlays) {
      for (const o of sw.overlays) {
        const s = saved.overlays.find((x) => x.id === o.id) || {};
        Object.assign(o, s, { name: o.name, n: o.n });
      }
      for (const s of saved.overlays.filter(isGraphic)) sw.addGraphic({ ...s, on: s.on && !s.autoOff, offAt: null });
    }
  } else {
    // First run: the same starting rig as the Mac app.
    sw.add(new Input({ type: 'slides', name: 'Slides' }));
    sw.add(new Input({ type: 'background', name: 'Sunrise Cross', config: { bg: 'sunriseCross' } }));
    sw.add(new Input({ type: 'background', name: 'Aurora', config: { bg: 'aurora' } }));
    sw.add(new Input({ type: 'background', name: 'Golden Bokeh', config: { bg: 'goldenBokeh' } }));
    sw.pgm = sw.inputs[0].id;
    sw.pvw = sw.inputs[1].id;
    sw.transDur = 500;
  }
  addEventListener('pointerdown', heard, { capture: true, once: true });
  addEventListener('keydown', heard, { capture: true, once: true });
  mixer.remembered = new Map(Object.entries(saved?.audio?.inputs || {}).filter(([id]) => sw.get(id)));
  const asks = ['screen', 'web']; // these need a person to pick a window
  sw.inputs.filter((i) => !asks.includes(i.type)).forEach(startInput);
  if (saved?.stinger) {
    loadStinger(saved.stinger).then((s) => { sw.stinger = s; syncTransition(); }, (e) => toast(e.message, true));
  }
  sw.inputs.filter((i) => asks.includes(i.type)).forEach((i) => { i.status = i.type === 'web' ? 'Not in the Switcher yet' : 'Not shared'; });
  navigator.mediaDevices?.addEventListener?.('devicechange', retryCameras);
  setInterval(retryCameras, 4000);

  if (saved?.audio) {
    Object.assign(mixer.master, saved.audio.master || {});
    const mics = saved.audio.mics || [];
    if (mics.length) {
      // Microphones need a running AudioContext; restore them on the first click.
      const restore = async () => {
        removeEventListener('pointerdown', restore, true);
        removeEventListener('keydown', restore, true);
        mixer.ensure();
        for (const m of mics) await mixer.addMic(m);
      };
      addEventListener('pointerdown', restore, true);
      addEventListener('keydown', restore, true);
      notice('Click anywhere to reconnect the microphones', 10000);
    }
  }
  mixer.onChange = () => { renderAudio(); };
  sw.caption = () => (listening.captions && listening.finder?.caption) || '';
  let shown = '';
  onListening(() => {
    const now = `${listening.captions}`;
    if (now === shown) return;
    shown = now;
    if (!listening.captions && listening.problem) toast(listening.problem, true);
    renderBusPanel();
  });
  renderInputs();
  renderBusPanel();
  renderAudio();
  syncAudioShown();
  syncTransition();
}
