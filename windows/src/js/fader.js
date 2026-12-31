// The fader and level meter, shared by the Switcher's audio strips and the Audio page.
import { el } from './ui.js';

export const FADER_MAX = 1.25;

/**
 * state: { vol }. onSet runs for every move (apply it, show it); onDone when a move ends (save it).
 * Returns { node, place }: call place() once it's on the page, and after vol changes elsewhere.
 */
export function makeFader({ id, name, state, onStart, onSet, onDone }) {
  const cap = el('div', 'cap', el('i'));
  const unity = el('div', 'unity');
  const node = el('div', 'fader', [el('div', 'groove'), unity, cap]);
  node.tabIndex = 0;
  node.dataset.k = `fader-${id}`;
  node.setAttribute('role', 'slider');
  node.setAttribute('aria-orientation', 'vertical');
  node.setAttribute('aria-label', `${name} level`);
  node.setAttribute('aria-valuemin', '0');
  node.setAttribute('aria-valuemax', String(FADER_MAX * 100));
  node.title = 'Drag, or use the up and down arrow keys (Shift for bigger steps). Double-click for 100%.';

  const place = () => {
    const h = node.clientHeight - 18;
    const percent = Math.round(state.vol * 100);
    cap.style.top = `${(1 - state.vol / FADER_MAX) * h}px`;
    unity.style.top = `${(1 - 1 / FADER_MAX) * h + 9}px`;
    node.setAttribute('aria-valuenow', String(percent));
    node.setAttribute('aria-valuetext', `${percent}%`);
  };
  const set = (v) => {
    state.vol = Math.max(0, Math.min(FADER_MAX, Math.round(v * 100) / 100));
    place();
    onSet();
  };

  node.addEventListener('pointerdown', (e) => {
    e.preventDefault();
    onStart?.();
    node.setPointerCapture(e.pointerId);
    const r = node.getBoundingClientRect();
    const toV = (y) => (1 - (y - r.top - 9) / (r.height - 18)) * FADER_MAX;
    const onCap = e.target.closest('.cap');
    const startV = state.vol;
    const startY = e.clientY;
    if (!onCap) set(toV(e.clientY));
    const move = (ev) => (onCap ? set(startV - ((ev.clientY - startY) / (r.height - 18)) * FADER_MAX) : set(toV(ev.clientY)));
    const up = () => {
      node.removeEventListener('pointermove', move);
      node.removeEventListener('pointerup', up);
      node.removeEventListener('pointercancel', up);
      onDone();
    };
    node.addEventListener('pointermove', move);
    node.addEventListener('pointerup', up);
    node.addEventListener('pointercancel', up);
  });
  node.addEventListener('dblclick', () => { set(1); onDone(); });
  node.addEventListener('wheel', (e) => { e.preventDefault(); set(state.vol - Math.sign(e.deltaY) * 0.02); onDone(); }, { passive: false });
  // Up and Down only: Left, Right and Page Up/Down stay with the slides, for the preacher's clicker.
  node.addEventListener('keydown', (e) => {
    if ((e.key !== 'ArrowUp' && e.key !== 'ArrowDown') || e.ctrlKey || e.altKey) return;
    e.preventDefault();
    onStart?.();
    set(state.vol + (e.key === 'ArrowUp' ? 1 : -1) * (e.shiftKey ? 0.05 : 0.01));
    onDone();
  });
  return { node, place };
}

export function makeMeter(cells = 24) {
  const m = el('div', 'meter v');
  for (let i = 0; i < cells; i++) m.append(el('i'));
  return m;
}

/** -60 dB to 0: green, amber from about -18, red from about -5. */
export function lightMeter(meter, db) {
  const cells = meter.children;
  const all = cells.length;
  const n = Number.isFinite(db) ? Math.round(Math.max(0, Math.min(all, ((db + 60) / 60) * all))) : 0;
  for (let i = 0; i < all; i++) {
    const cls = i < n ? (i >= (all * 22) / 24 ? 'r' : i >= (all * 17) / 24 ? 'a' : 'g') : '';
    if (cells[i].className !== cls) cells[i].className = cls;
  }
}
