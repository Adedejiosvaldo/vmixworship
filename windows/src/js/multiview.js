// Multiview window (Mac MultiviewView): Preview and Program on top, every input below.
// The window is opened from here with window.open, so this page keeps a handle on its
// document and draws straight into its canvases: the camera pictures only live here.
import { INPUT_TYPES } from './switcher.js';

let win = null;
let sw = null;
let parts = null;
let cursor = 0;

export function isMultiviewOpen() {
  return Boolean(win && !win.closed && parts);
}

/** Opens the window, or brings it forward. */
export function openMultiview(switcher) {
  sw = switcher;
  if (win && !win.closed) {
    win.focus();
    return;
  }
  parts = null;
  win = window.open('multiview.html', 'multiview', 'width=1280,height=800');
  if (!win) return;
  const ready = () => {
    if (!win || win.closed || parts) return;
    const d = win.document;
    if (!d.getElementById('grid')) return;
    d.body.classList.add('ready');
    parts = {
      d,
      pvw: d.getElementById('pvw').getContext('2d'),
      pgm: d.getElementById('pgm').getContext('2d'),
      pvwName: d.getElementById('pvwName'),
      pgmName: d.getElementById('pgmName'),
      pvwFmt: d.getElementById('pvwFmt'),
      pgmFmt: d.getElementById('pgmFmt'),
      grid: d.getElementById('grid'),
      tiles: new Map(),
      order: '',
    };
    // Double-click fills the screen; Esc leaves.
    d.addEventListener('dblclick', (e) => {
      if (e.target.closest('.tile')) return;
      if (d.fullscreenElement) d.exitFullscreen(); else d.documentElement.requestFullscreen().catch(() => {});
    });
    d.addEventListener('click', () => d.querySelector('.menu')?.remove());
    win.addEventListener('pagehide', () => { parts = null; });
  };
  win.addEventListener('load', ready);
  // The load event can come before the listener is attached.
  setTimeout(ready, 300);
}

export function closeMultiview() {
  if (win && !win.closed) win.close();
  win = null;
  parts = null;
}

function menu(d, x, y, items) {
  d.querySelector('.menu')?.remove();
  const m = d.createElement('div');
  m.className = 'menu';
  for (const [label, fn] of items) {
    const b = d.createElement('button');
    b.textContent = label;
    b.addEventListener('click', (e) => { e.stopPropagation(); m.remove(); fn(); });
    m.append(b);
  }
  m.style.left = `${x}px`;
  m.style.top = `${y}px`;
  d.body.append(m);
}

function buildTiles() {
  const { d, grid, tiles } = parts;
  grid.replaceChildren();
  tiles.clear();
  sw.inputs.forEach((input) => {
    const tile = d.createElement('button');
    tile.className = 'tile';
    const c = d.createElement('canvas');
    c.width = 480;
    c.height = 270;
    const hud = d.createElement('div');
    hud.className = 'hud';
    const num = d.createElement('span');
    num.className = 'num';
    const name = d.createElement('span');
    name.className = 'name';
    const type = d.createElement('span');
    type.className = 'type';
    type.textContent = INPUT_TYPES.find((x) => x.type === input.type)?.name || input.type;
    hud.append(num, name, type);
    tile.append(c, hud);
    tile.addEventListener('click', () => sw.setPreview(input.id));
    tile.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      menu(d, e.clientX, e.clientY, [
        ['Cue to Preview', () => sw.setPreview(input.id)],
        ['Cut to Program', () => sw.cut(input.id)],
      ]);
    });
    grid.append(tile);
    tiles.set(input.id, { tile, ctx: c.getContext('2d'), num, name });
  });
}

/** Called every frame by the main loop while the window is open. */
export function drawMultiview(t, env, programCanvas, format) {
  if (!win || win.closed) {
    parts = null;
    return;
  }
  if (!parts || !sw) return;
  const order = sw.inputs.map((i) => i.id).join(',');
  if (order !== parts.order) {
    parts.order = order;
    buildTiles();
  }
  const pvwInput = sw.get(sw.pvw);
  const pgmInput = sw.get(sw.pgm);
  sw.renderPreview(parts.pvw, 960, 540, t, env);
  parts.pgm.drawImage(programCanvas, 0, 0, 960, 540);
  const set = (node, text) => { if (node.textContent !== text) node.textContent = text; };
  set(parts.pvwName, pvwInput?.name || 'Standby');
  set(parts.pgmName, pgmInput?.name || 'On Air');
  set(parts.pvwFmt, format);
  set(parts.pgmFmt, format);
  // Tiles: a few each frame, so many inputs don't slow the program feed.
  const list = sw.inputs;
  sw.inputs.forEach((input, i) => {
    const tl = parts.tiles.get(input.id);
    if (!tl) return;
    const state = input.id === sw.pgm ? 'tile pgm' : input.id === sw.pvw ? 'tile pvw' : 'tile';
    if (tl.tile.className !== state) tl.tile.className = state;
    set(tl.num, String(i + 1));
    set(tl.name, input.name);
  });
  for (let k = 0; k < Math.min(4, list.length); k++) {
    const input = list[cursor++ % list.length];
    const tl = parts.tiles.get(input.id);
    if (tl) input.draw(tl.ctx, 480, 270, t, env);
  }
}
