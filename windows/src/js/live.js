// Live workspace UI: monitors, transition controls, overlay bar, input grid
// and mixer strips. The engines live in switcher.js and mixer.js.
import { saveData } from './bridge.js';
import { drawMeter, formatDb, gainToDb } from './mixer.js';
import { BACKGROUNDS } from './render.js';
import { imageToDataUrl } from './present.js';
import { INPUT_TYPES, Input } from './switcher.js';

const $ = (id) => document.getElementById(id);
const el = (tag, cls, text) => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text != null) e.textContent = text;
  return e;
};

let sw;
let mixer;
let toast;
const thumbs = new Map(); // input id -> canvas
const meters = new Map(); // channel id -> { canvas, db }

export function saveLive() {
  saveData('live', {
    inputs: sw.inputs.filter((i) => i.persistable).map((i) => i.toJSON()),
    pvw: sw.pvw,
    pgm: sw.pgm,
    transType: sw.transType,
    transDur: sw.transDur,
    overlays: sw.overlays,
    audio: mixer.toJSON(),
  });
}

// ------------------------------------------------------------------ inputs

export function renderInputs() {
  const grid = $('inputGrid');
  grid.replaceChildren();
  thumbs.clear();
  sw.inputs.forEach((input, i) => {
    const card = el('div', 'input-card');
    card.tabIndex = 0;
    card.dataset.id = input.id;
    card.setAttribute('role', 'button');
    card.title = `${input.name} — click for preview, double-click to cut to air`;
    const c = el('canvas');
    c.width = 256;
    c.height = 144;
    thumbs.set(input.id, c);
    const foot = el('div', 'ic-foot');
    const menu = el('button', 'ic-menu', '⋯');
    menu.title = 'Input options';
    menu.addEventListener('click', (e) => {
      e.stopPropagation();
      inputMenu(input, menu);
    });
    foot.append(el('span', 'ic-n', String(i + 1)), el('span', 'ic-name', input.name), menu);
    card.append(c, foot, el('span', 'ic-tally'));
    card.addEventListener('click', () => sw.setPreview(input.id));
    card.addEventListener('dblclick', () => sw.cut(input.id));
    card.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') sw.setPreview(input.id);
    });
    grid.append(card);
  });
  const add = el('button', 'input-card add-card');
  add.style.cssText = 'display:grid;place-items:center;min-height:120px;border-style:dashed;color:var(--text-2)';
  add.textContent = '+ Add input';
  add.addEventListener('click', openAddInput);
  grid.append(add);
  renderTally();
}

export function renderTally() {
  for (const card of $('inputGrid').querySelectorAll('[data-id]')) {
    const id = card.dataset.id;
    card.classList.toggle('is-pgm', id === sw.pgm || id === sw.active?.to);
    card.classList.toggle('is-pvw', id === sw.pvw && id !== sw.pgm && id !== sw.active?.to);
  }
  $('pvwName').textContent = sw.get(sw.pvw)?.name || '—';
  $('pgmName').textContent = sw.get(sw.pgm)?.name || '—';
  $('btnFtb').classList.toggle('on', sw.ftb.on);
  document.querySelector('.monitor.pgm').classList.toggle('ftb', sw.ftb.on);
}

/** Thumbnails are cheap 256×144 renders, refreshed a few at a time. */
let thumbCursor = 0;
export function drawThumbs(t, env, count = 3) {
  const list = sw.inputs;
  if (!list.length || !$('inputGrid').offsetParent) return;
  for (let k = 0; k < Math.min(count, list.length); k++) {
    const input = list[thumbCursor++ % list.length];
    const c = thumbs.get(input.id);
    if (c) input.draw(c.getContext('2d'), c.width, c.height, t, env);
  }
}

function inputMenu(input, anchor) {
  closeMenus();
  const menu = el('div', 'pop-menu');
  const r = anchor.getBoundingClientRect();
  menu.style.cssText = `position:fixed;left:${Math.min(r.left, innerWidth - 200)}px;top:${r.bottom + 4}px;z-index:50;background:var(--card);border:1px solid var(--line-2);border-radius:8px;padding:4px;display:flex;flex-direction:column;min-width:180px;box-shadow:0 12px 30px rgba(0,0,0,.45)`;
  const item = (label, fn) => {
    const b = el('button', null, label);
    b.style.cssText = 'border:0;background:transparent;text-align:left;padding:7px 10px';
    b.addEventListener('click', () => {
      closeMenus();
      fn();
    });
    menu.append(b);
  };
  item('Rename…', () => {
    const name = prompt('Input name', input.name);
    if (name?.trim()) {
      input.name = name.trim().slice(0, 40);
      renderInputs();
      saveLive();
    }
  });
  if (['camera', 'screen'].includes(input.type)) item('Reconnect', async () => { await input.start(); });
  if (input.type === 'video' && input.el) {
    item(input.el.paused ? 'Play' : 'Pause', () => (input.el.paused ? input.el.play() : input.el.pause()));
    item('Restart from beginning', () => { input.el.currentTime = 0; input.el.play(); });
  }
  if (input.type === 'background') {
    for (const bg of BACKGROUNDS) item(`Style: ${bg.name}`, () => { input.config.bg = bg.id; saveLive(); });
  }
  if (input.type === 'color') {
    item('Change colour…', () => {
      const c = prompt('Colour (e.g. #000000 or #1b3a6b)', input.config.color || '#000000');
      if (c && /^#?[0-9a-f]{6}$/i.test(c.trim())) {
        input.config.color = c.trim().startsWith('#') ? c.trim() : `#${c.trim()}`;
        saveLive();
      }
    });
  }
  if (input.type === 'countdown') {
    item('Count down to a time…', () => {
      const v = prompt('Service start time (24h, e.g. 10:30). Leave empty to use the stage timer.', input.config.targetTime || '');
      if (v === null) return;
      input.config.targetTime = /^\d{1,2}:\d{2}$/.test(v.trim()) ? v.trim() : '';
      saveLive();
    });
    item('Change title…', () => {
      const v = prompt('Title', input.config.title || 'Service starts in');
      if (v !== null) { input.config.title = v; saveLive(); }
    });
  }
  item('Move left', () => { sw.move(input.id, -1); saveLive(); });
  item('Move right', () => { sw.move(input.id, 1); saveLive(); });
  item('Remove', () => {
    mixer.removeForInput(input.id);
    sw.remove(input.id);
    saveLive();
  });
  document.body.append(menu);
  setTimeout(() => addEventListener('pointerdown', onAway), 0);
  function onAway(e) {
    if (!menu.contains(e.target)) closeMenus();
  }
  menu._off = () => removeEventListener('pointerdown', onAway);
}

function closeMenus() {
  document.querySelectorAll('.pop-menu').forEach((m) => {
    m._off?.();
    m.remove();
  });
}

async function openAddInput() {
  const dlg = $('inputDialog');
  const box = $('inputTypes');
  box.replaceChildren();
  $('camField').hidden = true;
  for (const t of INPUT_TYPES) {
    const b = el('button');
    b.type = 'button';
    b.append(el('b', null, t.name), el('span', null, t.desc));
    b.addEventListener('click', () => addInputOfType(t.type));
    box.append(b);
  }
  dlg.showModal();
}

async function addInputOfType(type) {
  const dlg = $('inputDialog');
  if (type === 'camera') {
    // Ask permission once so device names are available, then list devices.
    const field = $('camField');
    const sel = $('camSelect');
    try {
      const s = await navigator.mediaDevices.getUserMedia({ video: true });
      s.getTracks().forEach((t) => t.stop());
    } catch {
      toast('Camera access was blocked. Allow it in Windows Settings › Privacy › Camera.', true);
      return;
    }
    const devices = (await navigator.mediaDevices.enumerateDevices()).filter((d) => d.kind === 'videoinput');
    if (!devices.length) {
      toast('No cameras found.', true);
      return;
    }
    sel.replaceChildren(new Option('Choose a camera…', ''), ...devices.map((d, i) => new Option(d.label || `Camera ${i + 1}`, d.deviceId)));
    field.hidden = false;
    sel.onchange = async () => {
      if (!sel.value) return;
      const label = sel.selectedOptions[0].textContent.replace(/\s*\([0-9a-f]{4}:[0-9a-f]{4}\)/i, '');
      dlg.close();
      const input = sw.add(new Input({ type: 'camera', name: label.slice(0, 32), config: { deviceId: sel.value } }));
      renderInputs();
      await input.start();
      saveLive();
    };
    sel.focus();
    return;
  }
  if (type === 'video' || type === 'image') {
    const pick = $('filePick');
    pick.accept = type === 'video' ? 'video/*' : 'image/*';
    pick.onchange = async () => {
      const file = pick.files[0];
      pick.value = '';
      if (!file) return;
      dlg.close();
      if (type === 'video') {
        const input = new Input({ type: 'video' });
        const v = input.attachFile(file);
        sw.add(input);
        renderInputs();
        await new Promise((r) => v.addEventListener('loadeddata', r, { once: true }));
        mixer.addMedia(input);
        v.play().catch(() => {});
      } else {
        const src = await imageToDataUrl(file, 1920, 1080, file.type === 'image/png' ? 'image/png' : 'image/jpeg');
        const input = sw.add(new Input({ type: 'image', name: file.name.replace(/\.[^.]+$/, '').slice(0, 32), config: { src } }));
        await input.start();
        renderInputs();
        saveLive();
      }
    };
    pick.click();
    return;
  }
  dlg.close();
  const config = type === 'background' ? { bg: 'aurora' } : type === 'color' ? { color: '#000000' } : {};
  const input = sw.add(new Input({ type, config }));
  renderInputs();
  await input.start();
  saveLive();
}

// ------------------------------------------------------------------ overlays

export function renderOverlays() {
  const row = $('dskRow');
  row.replaceChildren();
  for (const o of sw.overlays) {
    const box = el('div', `dsk${o.on ? ' on' : ''}`);
    const main = el('button', 'dsk-main');
    main.title = `Toggle ${o.name} (Shift+${o.n})`;
    main.append(el('span', 'dsk-n', `DSK${o.n}`), el('span', null, o.name), el('span', 'dsk-state', o.on ? 'ON' : 'OFF'));
    main.addEventListener('click', () => {
      sw.toggleOverlay(o.id);
      saveLive();
    });
    box.append(main);
    if (o.id !== 'lyrics') {
      const cfg = el('button', 'dsk-cfg', '⚙');
      cfg.title = `${o.name} settings`;
      cfg.addEventListener('click', () => editOverlay(o));
      box.append(cfg);
    }
    row.append(box);
  }
}

function editOverlay(o) {
  const body = $('ovBody');
  body.replaceChildren();
  $('ovTitle').textContent = o.name;
  const field = (label, control) => {
    const f = el('div', 'field');
    f.append(el('label', null, label), control);
    body.append(f);
    return control;
  };
  if (o.id === 'logo') {
    const text = field('Text (shown when there is no image)', el('input'));
    text.value = o.text || '';
    text.addEventListener('input', () => { o.text = text.value; saveLive(); });
    const row = el('div', 'btn-row');
    const pickBtn = el('button', 'ghost', o.image ? 'Change logo image…' : 'Use a logo image…');
    pickBtn.type = 'button';
    pickBtn.addEventListener('click', () => {
      const pick = $('filePick');
      pick.accept = 'image/*';
      pick.onchange = async () => {
        const file = pick.files[0];
        pick.value = '';
        if (!file) return;
        o.image = await imageToDataUrl(file, 600, 300, 'image/png');
        pickBtn.textContent = 'Change logo image…';
        saveLive();
      };
      pick.click();
    });
    const clear = el('button', 'ghost', 'Remove image');
    clear.type = 'button';
    clear.addEventListener('click', () => { o.image = null; saveLive(); });
    row.append(pickBtn, clear);
    field('Image', row);
  } else if (o.id === 'ticker') {
    const text = field('Scrolling text', el('textarea'));
    text.rows = 3;
    text.value = o.text || '';
    text.addEventListener('input', () => { o.text = text.value.replace(/\n/g, ' '); saveLive(); });
  } else if (o.id === 'pip') {
    const sel = field('Input shown in the corner', el('select'));
    sel.append(new Option('— choose —', ''));
    for (const i of sw.inputs) sel.append(new Option(i.name, i.id));
    sel.value = o.inputId || '';
    sel.addEventListener('change', () => { o.inputId = sel.value || null; saveLive(); });
  }
  $('overlayDialog').showModal();
}

// ------------------------------------------------------------------ mixer

export function renderMixer() {
  const box = $('strips');
  box.replaceChildren();
  meters.clear();
  for (const ch of mixer.channels) box.append(strip(ch, false));
  if (!mixer.channels.length) {
    const note = el('p', 'empty-note', 'Add a microphone or the audio from your mixing desk / capture card. Video files add their own audio.');
    box.append(note);
  }
  box.append(strip(mixer.master, true));
  $('stAudio').textContent = `Audio: ${mixer.channels.length} source${mixer.channels.length === 1 ? '' : 's'}`;
}

function strip(ch, isMaster) {
  const s = el('div', `strip${isMaster ? ' master' : ''}`);
  const name = el('div', 's-name', isMaster ? 'Master' : ch.name);
  name.title = isMaster ? 'Master — feeds recording and stream' : ch.error ? `${ch.name} (${ch.error})` : ch.name;
  if (ch.error) name.style.color = 'var(--pgm)';
  const body = el('div', 's-body');
  const meter = el('canvas', 'meter');
  meter.width = 10;
  meter.height = 160;
  const fader = el('input');
  fader.type = 'range';
  fader.min = '0';
  fader.max = '1.5';
  fader.step = '0.01';
  fader.value = String(ch.vol);
  fader.setAttribute('aria-label', `${isMaster ? 'Master' : ch.name} volume`);
  const db = el('div', 's-db', gainToDb(ch.vol));
  fader.addEventListener('input', () => {
    ch.vol = Number(fader.value);
    db.textContent = gainToDb(ch.vol);
    if (isMaster) mixer.applyMaster();
    saveLive();
  });
  fader.addEventListener('dblclick', () => {
    ch.vol = 1;
    fader.value = '1';
    db.textContent = gainToDb(1);
    if (isMaster) mixer.applyMaster();
  });
  body.append(meter, fader);
  const btns = el('div', 's-btns');
  const mute = el('button', `mute${ch.mute ? ' on' : ''}`, 'M');
  mute.title = 'Mute';
  mute.addEventListener('click', () => {
    mixer.ensure();
    ch.mute = !ch.mute;
    mute.classList.toggle('on', ch.mute);
    if (isMaster) mixer.applyMaster();
    saveLive();
  });
  btns.append(mute);
  if (isMaster) {
    const mon = el('button', `mon${ch.monitor ? ' on' : ''}`, '🎧');
    mon.title = 'Listen on this computer (use headphones to avoid feedback)';
    mon.addEventListener('click', () => {
      mixer.ensure();
      ch.monitor = !ch.monitor;
      mon.classList.toggle('on', ch.monitor);
      mixer.applyMaster();
    });
    btns.append(mon);
  } else {
    const afv = el('button', `afv${ch.afv ? ' on' : ''}`, 'AFV');
    afv.title = 'Audio follows video: only heard when its input is on air';
    afv.addEventListener('click', () => {
      ch.afv = !ch.afv;
      afv.classList.toggle('on', ch.afv);
      saveLive();
    });
    if (ch.inputId || ch.kind === 'mic') btns.append(afv);
    if (ch.kind === 'mic') {
      const del = el('button', null, '✕');
      del.title = 'Remove';
      del.addEventListener('click', () => {
        mixer.remove(ch.id);
        saveLive();
      });
      btns.append(del);
    }
  }
  s.append(name, body, db, btns);
  meters.set(isMaster ? 'master' : ch.id, { canvas: meter, ch });
  return s;
}

export function drawMeters() {
  if (!$('strips').offsetParent) return;
  for (const { canvas, ch } of meters.values()) drawMeter(canvas, ch.level, ch.peak);
}

async function addMicFlow() {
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
  // Small inline chooser using the overlay dialog.
  const body = $('ovBody');
  body.replaceChildren();
  $('ovTitle').textContent = 'Add audio source';
  const list = el('div', 'type-grid');
  list.style.gridTemplateColumns = '1fr';
  for (const d of options) {
    const b = el('button');
    b.type = 'button';
    b.append(el('b', null, d.label || 'Microphone'), el('span', null, d.deviceId === 'default' ? 'Windows default input' : 'Audio input'));
    b.addEventListener('click', async () => {
      $('overlayDialog').close();
      await mixer.addMic({ deviceId: d.deviceId });
      saveLive();
    });
    list.append(b);
  }
  body.append(list);
  $('overlayDialog').showModal();
}

// ------------------------------------------------------------------ init

export async function initLive(opts) {
  ({ sw, mixer, toast } = opts);
  const saved = opts.saved;

  if (saved?.inputs?.length) {
    for (const d of saved.inputs) sw.add(new Input(d));
    if (saved.pvw && sw.get(saved.pvw)) sw.pvw = saved.pvw;
    if (saved.pgm && sw.get(saved.pgm)) sw.pgm = saved.pgm;
    sw.transType = saved.transType || 'fade';
    sw.transDur = saved.transDur || 750;
    if (saved.overlays) {
      for (const o of sw.overlays) Object.assign(o, saved.overlays.find((x) => x.id === o.id) || {});
    }
  } else {
    // First run: a useful starting rig.
    sw.add(new Input({ type: 'slides', name: 'Slides' }));
    sw.add(new Input({ type: 'background', name: 'Motion background', config: { bg: 'aurora' } }));
    sw.add(new Input({ type: 'countdown', name: 'Countdown' }));
    sw.add(new Input({ type: 'bars', name: 'Colour bars' }));
    sw.pgm = sw.inputs[1].id;
    sw.pvw = sw.inputs[0].id;
  }
  renderInputs();
  renderOverlays();
  sw.inputs.filter((i) => i.type !== 'screen').forEach((i) => i.start());
  sw.inputs.filter((i) => i.type === 'screen').forEach((i) => { i.status = 'Click ⋯ → Reconnect to share'; });

  if (saved?.audio) {
    Object.assign(mixer.master, saved.audio.master || {});
    // Microphones need a running AudioContext; restore them on first interaction.
    const mics = saved.audio.mics || [];
    if (mics.length) {
      const restore = async () => {
        removeEventListener('pointerdown', restore);
        mixer.ensure();
        for (const m of mics) await mixer.addMic(m);
      };
      addEventListener('pointerdown', restore);
      $('stStatus').textContent = 'Click anywhere to reconnect audio sources';
    }
  }
  renderMixer();
  mixer.onChange = renderMixer;

  $('transType').value = sw.transType;
  $('transDur').value = String(sw.transDur);
  $('transType').addEventListener('change', (e) => { sw.transType = e.target.value; saveLive(); });
  $('transDur').addEventListener('change', (e) => { sw.transDur = Number(e.target.value); saveLive(); });
  $('btnCut').addEventListener('click', () => sw.cut());
  $('btnAuto').addEventListener('click', () => sw.auto());
  $('btnFtb').addEventListener('click', () => sw.toggleFtb());
  $('btnClearDsk').addEventListener('click', () => { sw.clearOverlays(); saveLive(); });
  $('btnAddInput').addEventListener('click', openAddInput);
  $('btnAddMic').addEventListener('click', addMicFlow);

  const tbar = $('tbar');
  tbar.addEventListener('input', () => sw.setManual(Number(tbar.value) / 1000));
  tbar.addEventListener('change', () => {
    // Snap back so the next pull starts from the top again.
    if (!sw.active) tbar.value = '0';
  });
}

export function syncTbar() {
  const tbar = $('tbar');
  if (!sw.active && tbar.value !== '0' && document.activeElement !== tbar) tbar.value = '0';
  else if (sw.active && !sw.active.manual) tbar.value = String(Math.round(sw.active.p * 1000));
}
