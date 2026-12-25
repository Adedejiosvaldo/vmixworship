// Camera Control in an input's settings: moves a network PTZ camera with VISCA
// (src-tauri/src/ptz.rs; the Mac's PTZSection).
import { invoke } from './bridge.js';
import { el } from './ui.js';

const WIRES = [['udp', 'VISCA over UDP'], ['tcp', 'VISCA over TCP'], ['sony', 'Sony VISCA over IP']];
const PAD = [
  ['↖', 'Up and left', -1, 1], ['↑', 'Tilt up', 0, 1], ['↗', 'Up and right', 1, 1],
  ['←', 'Pan left', -1, 0], null, ['→', 'Pan right', 1, 0],
  ['↙', 'Down and left', -1, -1], ['↓', 'Tilt down', 0, -1], ['↘', 'Down and right', 1, -1],
];

/** "192.168.1.60" or "192.168.1.60:1259" as { host, port }; port is null when it isn't given. */
export function parseAddress(text) {
  const m = /^\s*(?:\w+:\/\/)?([^\s:/]+)(?::(\d{1,5}))?\/?\s*$/.exec(text || '');
  if (!m) return null;
  const port = m[2] ? Number(m[2]) : null;
  return port === 0 || port > 65535 ? null : { host: m[1], port };
}

/** One command at a time and in order, so a Stop can never overtake the move before it. */
let chain = Promise.resolve();
function send(ptz, action) {
  chain = chain.then(() => invoke('ptz_send', { ...ptz, action }));
  const result = chain;
  chain = chain.catch(() => {});
  return result;
}

/**
 * @param {object} input     the camera or NDI input; its address is kept in input.config.ptz
 * @param {() => boolean} isLive
 * @param {() => HTMLCanvasElement|null} picture  the input's live picture
 * @param {() => void} save
 * @returns {{ view: HTMLElement, node: HTMLElement, close: (keep: boolean) => void }}
 *   the live picture, the controls, and what to call when the sheet goes (keep a half-typed address or not)
 */
export function ptzPanel({ input, isLive, picture, save }) {
  let speed = 0.5;
  let storing = false;
  let armed = 0; // the preset waiting for a second press, while live
  let armedTimer;
  let stopMoving = null; // set while a key is held

  const node = el('div', 'ptz');
  const status = el('p', 'hint');
  const controls = el('div');
  const address = el('input', 'tf');
  address.placeholder = 'Camera IP address';
  address.spellcheck = false;
  const saved = input.config.ptz;
  address.value = saved ? `${saved.host}${saved.port ? `:${saved.port}` : ''}` : '';
  const wire = el('select', 'tf');
  wire.append(...WIRES.map(([v, l]) => new Option(l, v)));
  wire.value = saved?.wire || 'udp';

  const say = (text, bad = false) => { status.textContent = text; status.classList.toggle('bad', bad); };
  const run = (action) => send(input.config.ptz, action).then(refresh, (e) => say(String(e.message || e), true));
  function refresh() {
    if (!input.config.ptz) say('For a PTZ camera on the network. Type its address to move it from here. Most use VISCA over UDP.');
    else if (storing) say('Press a number to save the camera’s position there. It replaces what’s saved.');
    else if (armed) say(`Press ${armed} again to move the live camera. People will see it move.`, true);
    else if (isLive()) say('This camera is live: moves are seen on air.', true);
    else say('Hold an arrow to move. Let go to stop.');
  }

  function apply() {
    const parsed = parseAddress(address.value);
    if (address.value.trim() && !parsed) return say('That isn’t an address. Try something like 192.168.1.60.', true);
    const next = parsed ? { ...parsed, wire: wire.value } : null;
    if (JSON.stringify(next) !== JSON.stringify(input.config.ptz || null)) {
      if (next) input.config.ptz = next; else delete input.config.ptz;
      save();
    }
    render();
  }
  address.addEventListener('change', apply);
  wire.addEventListener('change', apply);

  /** Moves while held, by mouse, touch or keyboard; always stops on release. */
  function hold(label, title, start, stop) {
    const b = el('button', 'key icon', label);
    b.type = 'button';
    b.title = title;
    b.setAttribute('aria-label', title);
    const begin = () => {
      if (stopMoving) return;
      run(start());
      stopMoving = () => { stopMoving = null; run(stop); };
    };
    b.addEventListener('pointerdown', (e) => { if (e.button === 0) { b.setPointerCapture(e.pointerId); begin(); } });
    for (const t of ['pointerup', 'pointercancel', 'lostpointercapture', 'blur']) b.addEventListener(t, () => stopMoving?.());
    b.addEventListener('keydown', (e) => { if ((e.key === ' ' || e.key === 'Enter') && !e.repeat) { e.preventDefault(); begin(); } });
    b.addEventListener('keyup', (e) => { if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); stopMoving?.(); } });
    return b;
  }

  function preset(n) {
    if (storing) {
      storing = false;
      run({ do: 'store', preset: n }).then(() => { if (!status.classList.contains('bad')) say(`Saved as preset ${n}.`); });
    } else if (isLive() && armed !== n) {
      armed = n;
      clearTimeout(armedTimer);
      armedTimer = setTimeout(() => { armed = 0; render(); }, 4000);
    } else {
      armed = 0;
      run({ do: 'recall', preset: n });
    }
    render();
  }

  function render() {
    controls.hidden = !input.config.ptz;
    controls.replaceChildren();
    const pad = el('div', 'ptz-pad', PAD.map((p) => {
      if (p) return hold(p[0], p[1], () => ({ do: 'drive', pan: p[2], tilt: p[3], speed }), { do: 'stop' });
      const home = el('button', 'key icon', '⌂');
      home.type = 'button';
      home.title = 'Home position';
      home.setAttribute('aria-label', 'Home position');
      home.addEventListener('click', () => run({ do: 'home' }));
      return home;
    }));
    const slider = el('input');
    slider.type = 'range';
    Object.assign(slider, { min: 0.1, max: 1, step: 0.1, value: speed });
    slider.setAttribute('aria-label', 'Speed');
    slider.addEventListener('input', () => { speed = Number(slider.value); });
    const zoomStop = { do: 'zoom', direction: 0, speed: 0 };
    const side = el('div', 'ptz-side', [
      el('div', 'row', [el('span', null, 'Zoom'),
        hold('−', 'Zoom out', () => ({ do: 'zoom', direction: -1, speed }), zoomStop),
        hold('+', 'Zoom in', () => ({ do: 'zoom', direction: 1, speed }), zoomStop)]),
      el('div', 'row', [el('span', null, 'Speed'), slider]),
    ]);
    const presets = el('div', 'row', [el('span', null, 'Presets'), ...[1, 2, 3, 4, 5, 6].map((n) => {
      const b = el('button', `key${armed === n ? ' lit-red' : ''}`, String(n));
      b.type = 'button';
      b.title = storing ? `Save here as preset ${n}` : `Move to preset ${n}`;
      b.addEventListener('click', () => preset(n));
      return b;
    })]);
    const store = el('button', `key${storing ? ' lit-sel' : ''}`, storing ? 'Cancel' : 'Save Position…');
    store.type = 'button';
    store.addEventListener('click', () => { storing = !storing; armed = 0; render(); });
    presets.append(store);
    controls.append(el('div', 'ptz-move', [pad, side]), presets);
    refresh();
  }

  const view = el('canvas');
  view.width = 480;
  view.height = 270;
  let frame;
  const draw = () => {
    const source = picture();
    if (source?.width) view.getContext('2d').drawImage(source, 0, 0, view.width, view.height);
    frame = requestAnimationFrame(draw);
  };
  draw();

  node.append(el('div', 'field', [el('label', null, 'Camera control'), el('div', 'ptz-addr', [address, wire])]), status, controls);
  render();
  return {
    view,
    node,
    close(keep) {
      cancelAnimationFrame(frame);
      clearTimeout(armedTimer);
      stopMoving?.(); // never leave a camera moving
      if (keep) apply();
    },
  };
}
