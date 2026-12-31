// Audio page: the full mixing desk. The Switcher keeps its small strips for quick changes;
// both work the same channels (mixer.js), so a move on one shows on the other.
import { FADER_MAX, lightMeter, makeFader, makeMeter } from './fader.js';
import { gainToDb } from './mixer.js';
import { notice, saveSettings, settings } from './store.js';
import { toneName } from './tone.js';
import { el, holdFocus, icon, popMenu, promptSheet } from './ui.js';

const $ = (id) => document.getElementById(id);
const strips = [];
let mixer;
let act; // { save, render, addSource, editTone }
let warned = false;

const MARKS = [[1.25, '+2'], [1, '0'], [0.708, '−3'], [0.5, '−6'], [0.25, '−12'], [0.1, '−20'], [0, '−∞']];

export function initAudioUi(options) {
  ({ mixer, act } = options);
  const page = $('page-audio');
  const add = el('button', 'btn', [icon('plus'), 'Add Microphone']);
  add.addEventListener('click', () => act.addSource());

  const phones = el('select');
  phones.id = 'phonesPick';
  phones.addEventListener('focus', listOutputs);
  phones.addEventListener('change', async () => {
    settings.headphones = phones.value;
    saveSettings();
    if (!(await mixer.setPhones(phones.value))) notice('Those headphones aren’t available. Using this PC’s usual output.', 6000);
  });
  const label = el('label', 'lbl', 'Headphones');
  label.htmlFor = phones.id;

  const delay = el('input');
  delay.type = 'range';
  delay.min = '0';
  delay.max = '500';
  delay.step = '10';
  delay.id = 'deskDelay';
  const delayed = el('span', 'num');
  const showDelay = () => { delayed.textContent = `${delay.value} ms`; };
  delay.addEventListener('input', () => { mixer.master.delay = Number(delay.value); mixer.applyMaster(); showDelay(); });
  delay.addEventListener('change', () => act.save());
  const delayLabel = el('label', 'lbl', 'Audio delay');
  delayLabel.htmlFor = delay.id;
  delayLabel.title = 'Increase if sound is ahead of the picture';

  const stop = el('button', 'btn', 'Stop Listening');
  stop.id = 'stopListening';
  stop.addEventListener('click', () => {
    mixer.channels.forEach((c) => { c.solo = false; });
    mixer.master.monitor = false;
    mixer.applyMaster();
    act.render();
  });

  page.replaceChildren(
    el('div', 'desk-bar', [add, el('span', 'grow'), delayLabel, delay, delayed, el('span', 'hair'), label, phones, stop]),
    Object.assign(el('div', 'desk'), { id: 'desk' }),
  );
  mixer.setPhones(settings.headphones || '');
  listOutputs();
  renderDesk();
}

async function listOutputs() {
  const pick = $('phonesPick');
  const all = (await navigator.mediaDevices?.enumerateDevices?.().catch(() => []) || [])
    .filter((d) => d.kind === 'audiooutput' && d.deviceId && !['default', 'communications'].includes(d.deviceId));
  const now = settings.headphones || '';
  pick.replaceChildren(new Option('This PC’s usual output', ''), ...all.map((d, i) => new Option(d.label || `Output ${i + 1}`, d.deviceId)));
  if (now && !all.some((d) => d.deviceId === now)) pick.append(new Option('Not connected', now));
  pick.value = now;
}

export function renderDesk() {
  const desk = $('desk');
  if (!desk || !mixer) return;
  holdFocus(desk);
  const scrolled = desk.querySelector('.desk-strips')?.scrollLeft || 0;
  strips.length = 0;
  const channels = mixer.channels.filter((c) => !c.parked);
  const row = el('div', 'desk-strips', channels.map((c) => channelStrip(c)));
  if (!channels.length) {
    row.append(el('div', 'nothing', [el('b', null, 'No microphones or sources yet'),
      el('span', null, 'Add a microphone or audio interface. Videos, live streams and NDI cameras add their own sound here.')]));
  }
  desk.replaceChildren(row, channelStrip({ id: 'main', name: 'Main', master: true }));
  row.scrollLeft = scrolled;
  $('stopListening').hidden = !(mixer.master.monitor || channels.some((c) => c.solo));
  const delay = $('deskDelay');
  if (document.activeElement !== delay) {
    delay.value = String(mixer.master.delay || 0);
    delay.nextSibling.textContent = `${delay.value} ms`;
  }
  requestAnimationFrame(() => strips.forEach((s) => s.place()));
}

/** Faders are placed by their height, which is only known while the page shows. */
export const showDesk = () => strips.forEach((s) => s.place());

function kindOf(ch) {
  if (ch.error) return 'No signal';
  if (ch.ndi) return 'NDI';
  if (ch.kind === 'mic') return 'Microphone';
  return ch.slideVideo ? 'Slide video' : 'Input';
}

function key(label, { k, on, lit = 'lit-sel', title, press }) {
  const b = el('button', `key${on ? ` ${lit}` : ''}`, label);
  b.dataset.k = k;
  if (title) b.title = title;
  b.setAttribute('aria-pressed', String(Boolean(on)));
  b.addEventListener('click', press);
  return b;
}

function channelStrip(ch) {
  const isMain = Boolean(ch.master);
  const state = isMain ? mixer.master : ch;
  const root = el('section', `desk-strip${isMain ? ' main' : ''}${state.mute ? ' muted' : ''}`);
  root.setAttribute('aria-label', ch.name);

  const head = el('div', 'desk-name', [el('b', null, ch.name), el('span', null, isMain ? 'Stream and recording' : kindOf(ch))]);
  head.title = ch.name;
  root.append(head);

  if (isMain) root.append(el('div', 'desk-tools'));
  else {
    const tone = toneName(ch.tone);
    const more = el('button', 'key icon', icon('chevDown', 'chev'));
    more.title = `More for ${ch.name}`;
    more.dataset.k = `desk-more-${ch.id}`;
    more.addEventListener('click', () => popMenu(more, [
      { label: 'Rename…', action: async () => {
        const name = await promptSheet({ title: 'Rename', value: ch.name });
        if (!name?.trim()) return;
        ch.name = name.trim();
        act.render();
        act.save();
      } },
      { label: 'Only When Its Picture Is Live', checked: ch.afv, disabled: !ch.inputId, action: () => { ch.afv = !ch.afv; act.render(); act.save(); } },
      ...(ch.kind === 'mic' ? ['-', { label: 'Remove', danger: true, action: () => { mixer.remove(ch.id); act.save(); } }] : []),
    ]));
    const balance = el('input');
    balance.type = 'range';
    balance.min = '-1';
    balance.max = '1';
    balance.step = '0.05';
    balance.value = String(ch.balance || 0);
    balance.setAttribute('aria-label', `${ch.name} balance, left to right`);
    const where = el('span', 'num');
    const showWhere = () => { const b = Math.round((ch.balance || 0) * 100); where.textContent = b ? `${b < 0 ? 'L' : 'R'} ${Math.abs(b)}` : 'Centre'; };
    const setBalance = (v) => { ch.balance = Math.abs(v) < 0.04 ? 0 : v; mixer.applyBalance(ch); showWhere(); };
    balance.addEventListener('input', () => setBalance(Number(balance.value)));
    balance.addEventListener('change', () => act.save());
    balance.addEventListener('dblclick', () => { balance.value = '0'; setBalance(0); act.save(); });
    balance.title = 'Left to right. Double-click for the centre.';
    showWhere();
    root.append(el('div', 'desk-tools', [
      el('div', 'pair', [
        key(tone === 'Off' ? 'TONE' : tone.toUpperCase(), { k: `desk-tone-${ch.id}`, on: tone !== 'Off', title: 'Low cut, EQ, compressor and noise gate', press: () => act.editTone(ch) }),
        more,
      ]),
      balance, where,
    ]));
  }

  const db = el('div', 'desk-db num');
  const showDb = () => { db.textContent = `${gainToDb(state.vol).replace('-', '−')} dB`; };
  const fader = makeFader({
    id: `desk-${ch.id}`, name: ch.name, state,
    onStart: () => mixer.ensure(),
    onSet: () => { if (isMain) mixer.applyMaster(); showDb(); },
    onDone: () => act.save(),
  });
  const scale = el('div', 'desk-scale', MARKS.map(([v, text]) => {
    const m = el('span', null, text);
    m.style.top = `calc(9px + (100% - 18px) * ${1 - v / FADER_MAX})`;
    return m;
  }));
  const left = makeMeter(40);
  const right = makeMeter(40);
  root.append(el('div', 'desk-body', [scale, fader.node, el('div', 'meters', [left, right])]), db);
  showDb();

  const peak = el('button', 'desk-peak num', 'Peak −∞');
  peak.title = 'Loudest so far. Red means it was too loud and distorted. Click to start again.';
  peak.addEventListener('click', () => { state.top = -Infinity; });
  root.append(peak);

  root.append(
    key('LISTEN', {
      k: `desk-listen-${ch.id}`, on: isMain ? state.monitor : ch.solo, lit: 'lit-amber',
      title: isMain ? 'Hear Main in your headphones' : 'Hear only this in your headphones. The stream and recording don’t change.',
      press: () => {
        mixer.ensure();
        if (isMain) state.monitor = !state.monitor;
        else ch.solo = !ch.solo;
        mixer.applyMaster();
        if (!settings.headphones && !warned && (state.monitor || ch.solo)) {
          warned = true;
          notice('Playing on this PC’s usual output. If that’s the room’s speakers, choose your headphones at the top.', 9000);
        }
        act.render();
      },
    }),
    key('MUTE', {
      k: `desk-mute-${ch.id}`, on: state.mute, lit: 'lit-red', title: state.mute ? `Turn ${ch.name} back on` : `Mute ${ch.name}`,
      press: () => {
        state.mute = !state.mute;
        if (isMain) mixer.applyMaster();
        act.render();
        act.save();
      },
    }),
  );
  strips.push({ state, left, right, peak, place: fader.place });
  return root;
}

/** Every other frame while the page shows. */
export function drawDesk() {
  for (const s of strips) {
    lightMeter(s.left, s.state.levels?.[0]);
    lightMeter(s.right, s.state.levels?.[1]);
    const top = s.state.top ?? -Infinity;
    const text = `Peak ${Number.isFinite(top) ? top.toFixed(1).replace('-', '−') : '−∞'}`;
    if (s.peak.textContent !== text) s.peak.textContent = text;
    s.peak.classList.toggle('clip', top > -0.1);
  }
}
