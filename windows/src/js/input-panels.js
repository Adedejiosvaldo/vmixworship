// The sheets behind the switcher's picture, sound and graphics controls: framing and
// colour of an input, tone of a channel, and name straps and pictures.
import { PLACES, drawGraphic, newPicture, newStrap } from './graphics.js';
import { DEFAULT_PICTURE, isColoured, pictureOf } from './picture.js';
import { TONE_OFF, TONE_PRESETS, toneName } from './tone.js';
import { el, segmented, sheet } from './ui.js';

const field = (label, control) => el('div', 'field', [el('label', null, label), control]);
const signed = (v) => `${v > 0 ? '+' : v < 0 ? '−' : ''}${Math.abs(Math.round(v))}`;
const percent = (v) => `${Math.round(v * 100)}%`;

/** A labelled slider that shows its value. `set` moves it without telling anyone. */
export function slider(label, { min, max, step, value, show }, onInput) {
  const input = Object.assign(el('input'), { type: 'range', min, max, step });
  input.setAttribute('aria-label', label);
  const out = el('span', 'val');
  const node = el('div', 'slider-row', [el('span', null, label), input, out]);
  const set = (v) => { input.value = String(v); out.textContent = show(v); };
  input.addEventListener('input', () => { out.textContent = show(Number(input.value)); onInput(Number(input.value)); });
  set(value);
  return { node, set };
}

/** Framing and colour. Changes show at once; `cancel` puts back what was there. */
export function picturePanel(input) {
  const before = input.config.picture;
  let p = pictureOf(input);
  const apply = (change) => { p = { ...p, ...change }; input.config.picture = p; sync(); };
  const head = (title, keys) => {
    const reset = el('button', 'btn plain', 'Reset');
    reset.type = 'button';
    reset.addEventListener('click', () => apply(Object.fromEntries(keys.map((k) => [k, DEFAULT_PICTURE[k]]))));
    return { node: el('div', 'panel-head', [el('b', null, title), reset]), reset };
  };
  const shape = segmented([
    { value: 'all', label: 'Show All', title: 'May leave black edges' }, { value: 'fill', label: 'Fill Screen', title: 'Trims the picture to fit' },
  ], p.fill ? 'fill' : 'all', (v) => apply({ fill: v === 'fill' }));
  const rows = {
    zoom: slider('Zoom', { min: 1, max: 2.5, step: 0.01, value: p.zoom, show: percent }, (zoom) => apply({ zoom })),
    x: slider('Left / right', { min: -1, max: 1, step: 0.01, value: p.x, show: (v) => signed(v * 100) }, (x) => apply({ x })),
    y: slider('Up / down', { min: -1, max: 1, step: 0.01, value: p.y, show: (v) => signed(v * 100) }, (y) => apply({ y })),
    brightness: slider('Brightness', { min: -0.5, max: 0.5, step: 0.01, value: p.brightness, show: (v) => signed(v * 100) }, (brightness) => apply({ brightness })),
    contrast: slider('Contrast', { min: 0.5, max: 2, step: 0.01, value: p.contrast, show: percent }, (contrast) => apply({ contrast })),
    saturation: slider('Colour strength', { min: 0, max: 2, step: 0.01, value: p.saturation, show: percent }, (saturation) => apply({ saturation })),
  };
  const framing = head('Framing', ['zoom', 'x', 'y']);
  const colour = head('Colour', ['brightness', 'contrast', 'saturation']);
  function sync() {
    for (const [k, r] of Object.entries(rows)) r.set(p[k]);
    framing.reset.style.visibility = p.zoom !== 1 || p.x || p.y ? 'visible' : 'hidden';
    colour.reset.style.visibility = isColoured(p) ? 'visible' : 'hidden';
  }
  sync();
  return {
    node: el('div', 'picture-panel', [framing.node, shape, rows.zoom.node, rows.x.node, rows.y.node, colour.node, rows.brightness.node, rows.contrast.node, rows.saturation.node]),
    cancel() { if (before) input.config.picture = before; else delete input.config.picture; },
  };
}

/** The input's live picture, copied from its tile. */
export function liveView(picture) {
  const node = Object.assign(el('canvas'), { width: 480, height: 270 });
  let frame;
  const draw = () => {
    const src = picture();
    if (src?.width) node.getContext('2d').drawImage(src, 0, 0, 480, 270);
    frame = requestAnimationFrame(draw);
  };
  draw();
  return { node, close: () => cancelAnimationFrame(frame) };
}

/** Tone for one channel. It's heard as it changes. */
export async function toneSheet(ch, mixer) {
  const before = ch.tone;
  let t = { ...TONE_OFF, ...ch.tone };
  const apply = (change) => { t = { ...t, ...change }; mixer.setTone(ch, t); sync(); };
  const presets = segmented(Object.keys(TONE_PRESETS).map((n) => ({ value: n, label: n })), toneName(t), (n) => apply(TONE_PRESETS[n]));
  const check = (label, key) => {
    const box = Object.assign(el('input'), { type: 'checkbox' });
    box.addEventListener('change', () => apply({ [key]: box.checked }));
    const text = el('span', null, label);
    return { node: el('label', 'check-line', [box, text]), box, text };
  };
  const db = (v) => `${signed(v)} dB`;
  const band = (label, key) => slider(label, { min: -12, max: 12, step: 1, value: t[key], show: db }, (v) => apply({ [key]: v }));
  const cut = check('', 'lowCut');
  const cutAt = slider('Cut below', { min: 40, max: 200, step: 10, value: t.lowCutHz, show: (v) => `${v} Hz` }, (lowCutHz) => apply({ lowCutHz }));
  const bands = { low: band('Low', 'low'), mid: band('Middle', 'mid'), high: band('High', 'high') };
  const comp = check('Compressor: evens out loud and quiet', 'compressor');
  const gate = check('Noise gate: quiets the room between phrases', 'gate');
  const custom = el('span', 'hint', 'Custom');
  function sync() {
    const name = toneName(t);
    presets.sync(name);
    custom.hidden = name !== 'Custom';
    cut.box.checked = t.lowCut;
    cut.text.textContent = 'Low cut: removes rumble';
    cutAt.node.hidden = !t.lowCut;
    cutAt.set(t.lowCutHz);
    for (const k of Object.keys(bands)) bands[k].set(t[k]);
    comp.box.checked = t.compressor;
    gate.box.checked = t.gate;
  }
  sync();
  const ok = await sheet({
    title: `Tone: ${ch.name}`, message: 'Speech suits a preacher’s microphone. Music only removes rumble.', width: 440,
    body: el('div', 'tone-panel', [el('div', 'row', [presets, custom]), cut.node, cutAt.node, bands.low.node, bands.mid.node, bands.high.node, comp.node, gate.node]),
    buttons: [{ label: 'Cancel', value: false }, { label: 'Done', value: true, kind: 'prominent' }],
  });
  if (!ok) mixer.setTone(ch, before);
  return ok;
}

const SHOW_FOR = [0, 5, 8, 10, 15, 30, 60];

/**
 * Makes or edits a name strap or picture. `pickImage` asks for a file and resolves to
 * { name, image }. Resolves to the graphic, 'remove', or null for Cancel.
 */
export async function graphicSheet(existing, kind, { pickImage, backdrop }) {
  const strap = kind === 'strap';
  const g = existing ? { ...existing } : strap ? newStrap() : newPicture('', '');
  const text = (key, placeholder) => {
    const i = Object.assign(el('input', 'tf'), { value: g[key] || '', placeholder, spellcheck: false });
    i.addEventListener('input', () => { g[key] = i.value; render(); });
    return i;
  };
  const view = Object.assign(el('canvas', 'graphic-view'), { width: 960, height: 540 });
  const pick = el('button', 'btn', g.image ? 'Change Picture…' : 'Choose Picture…');
  pick.type = 'button';
  pick.addEventListener('click', async () => {
    const got = await pickImage();
    if (!got) return;
    Object.assign(g, got);
    pick.textContent = 'Change Picture…';
    render();
  });
  const place = el('select', 'tf');
  place.append(...PLACES.map(([v, l]) => new Option(l, v)));
  place.value = g.position;
  place.addEventListener('change', () => { g.position = place.value; render(); });
  const show = el('select', 'tf');
  show.append(...SHOW_FOR.map((n) => new Option(n ? `${n} seconds` : 'Until turned off', n)));
  show.value = String(g.autoOff);
  show.addEventListener('change', () => { g.autoOff = Number(show.value); });
  const size = strap
    ? slider('Size', { min: 0.5, max: 2, step: 0.05, value: g.size, show: percent }, (v) => { g.size = v; render(); })
    : slider('Width', { min: 0.05, max: 1, step: 0.01, value: g.size, show: percent }, (v) => { g.size = v; render(); });
  const opacity = slider('Strength', { min: 0.1, max: 1, step: 0.05, value: g.opacity, show: percent }, (v) => { g.opacity = v; render(); });
  let frame;
  let save;
  function render() {
    if (save) save.disabled = strap ? !g.title.trim() : !g.image;
  }
  const draw = () => {
    const ctx = view.getContext('2d');
    ctx.drawImage(backdrop, 0, 0, 960, 540);
    drawGraphic(ctx, 960, 540, strap && !g.title ? { ...g, title: 'Name', subtitle: g.subtitle || 'Title' } : g, 1);
    frame = requestAnimationFrame(draw);
  };
  draw();
  const answer = await sheet({
    title: strap ? 'Name Strap' : 'Picture', width: 480,
    message: strap ? 'A name and title over the picture, for speakers, singers and guests.' : 'A picture over the video, such as a watermark or a sponsor.',
    body: el('div', null, [
      view,
      ...(strap ? [field('Name', text('title', 'Pastor Ruth Adeyemi')), field('Title', text('subtitle', 'Guest speaker'))]
        : [el('div', 'row field-row', [pick]), field('Name', text('name', 'Watermark'))]),
      el('div', 'two-up', [field('Position', place), field('Show for', show)]),
      size.node, opacity.node,
    ]),
    buttons: [
      ...(existing ? [{ label: 'Remove', value: 'remove', left: true }] : []),
      { label: 'Cancel', value: null }, { label: 'Save', value: 'save', kind: 'prominent', id: 'save' },
    ],
    onOpen: (box) => { save = box.querySelector('[data-id=save]'); render(); },
  });
  cancelAnimationFrame(frame);
  if (answer !== 'save') return answer;
  if (strap ? !g.title.trim() : !g.image) return null;
  if (!strap) g.name = g.name.trim() || 'Picture';
  return g;
}
