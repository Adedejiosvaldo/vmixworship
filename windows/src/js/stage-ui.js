// Stage page — the Mac StageDisplayView: a live picture of the stage screen
// (clock, alert, timer, NOW / NEXT) with the TIMER and ALERT controls under it.
import { formatDuration, timerValue } from './render.js';
import { pres, pushPres } from './store.js';
import { el, icon } from './ui.js';

const $ = (id) => document.getElementById(id);

function timer() {
  return pres.stage.timer;
}

// Timer actions, shared by the buttons, the Presentation sermon timer and the remote control.
export function startTimer() {
  const t = timer();
  if (t.running) return;
  t.startedAt = Date.now();
  t.running = true;
  pushPres();
  syncStageUi();
}

export function pauseTimer() {
  const t = timer();
  if (!t.running) return;
  t.accumulated += Date.now() - t.startedAt;
  t.running = false;
  pushPres();
  syncStageUi();
}

export function resetTimer() {
  Object.assign(timer(), { accumulated: 0, running: false });
  pushPres();
  syncStageUi();
}

export function setTimer({ minutes, countDown, title } = {}) {
  const t = timer();
  if (minutes != null) {
    const m = Number(minutes);
    if (!Number.isFinite(m) || m < 0 || m > 600) throw new Error('minutes must be between 0 and 600');
    t.durationMs = m * 60000;
  }
  if (countDown != null) t.countDown = Boolean(countDown);
  if (title != null) t.title = String(title).slice(0, 60);
  Object.assign(t, { accumulated: 0, running: false });
  pushPres();
  syncStageUi();
}

/** Puts a running timer back after a crash, with the lost time counted. */
export function restoreTimer(saved) {
  Object.assign(timer(), saved);
  pushPres();
  syncStageUi();
}

export function setStageMessage(text) {
  pres.stage.message = String(text || '').slice(0, 200);
  pushPres();
  syncStageUi();
}

function syncStageUi() {
  const run = $('stRun');
  if (!run) return;
  const t = timer();
  run.replaceChildren(icon(t.running ? 'pause' : 'play'), t.running ? 'PAUSE' : 'START');
  run.classList.toggle('lit-green', t.running);
  const box = $('stAlert');
  const msg = box.value.trim();
  const active = Boolean(pres.stage.message);
  $('stUpdate').hidden = !active;
  $('stUpdate').disabled = !msg || msg === pres.stage.message;
  $('stClear').hidden = !active;
  $('stSend').hidden = active;
  $('stSend').disabled = !msg;
  $('stClock').classList.toggle('lit-sel', pres.stage.showClock !== false);
  $('stNext').classList.toggle('lit-sel', pres.stage.showNext !== false);
  tickStageUi();
}

export function tickStageUi() {
  const r = $('stReadout');
  if (!r) return;
  const t = timer();
  const v = timerValue(t);
  r.textContent = formatDuration(v);
  r.classList.toggle('over', t.countDown && v < 0);
  r.classList.toggle('warn', t.countDown && v >= 0 && v < 5 * 60000);
}

export function initStage({ openStageWindow } = {}) {
  const page = $('page-stage');
  page.replaceChildren();
  const frame = el('div', 'stage-frame');
  frame.style.cssText = 'aspect-ratio:16/9;flex:0 1 auto;max-height:calc(100% - 60px);align-self:center;width:100%;max-width:calc((100vh - 200px) * 16 / 9)';
  const iframe = el('iframe');
  iframe.src = 'stage.html?embedded=1';
  iframe.title = 'Stage screen preview';
  frame.append(iframe);

  const tools = el('div', 'stage-tools');
  // TIMER
  const tg = el('div', 'grp');
  const run = el('button', 'key');
  run.id = 'stRun';
  run.addEventListener('click', () => (timer().running ? pauseTimer() : startTimer()));
  const reset = el('button', 'key', 'Reset');
  reset.addEventListener('click', resetTimer);
  const plus5 = el('button', 'key', '+5 MIN');
  plus5.addEventListener('click', () => { timer().durationMs += 5 * 60000; pushPres(); tickStageUi(); });
  const readout = el('span', 'readout');
  readout.id = 'stReadout';
  const title = el('input');
  title.type = 'text';
  title.value = timer().title;
  title.title = 'What the timer is for';
  title.style.minWidth = '90px';
  title.style.width = '90px';
  title.addEventListener('input', () => { timer().title = title.value; pushPres(); });
  tg.append(el('span', 'lbl', [icon('timer'), 'TIMER']), title, readout, run, reset, plus5);

  // ALERT
  const ag = el('div', 'grp');
  const box = el('input');
  box.type = 'text';
  box.id = 'stAlert';
  box.placeholder = 'Nursery or stage message';
  box.value = pres.stage.message;
  box.addEventListener('input', syncStageUi);
  box.addEventListener('keydown', (e) => {
    if (e.key !== 'Enter') return;
    e.preventDefault();
    if (box.value.trim()) setStageMessage(box.value.trim());
  });
  const update = el('button', 'key', [icon('arrowBack'), 'UPDATE']);
  update.id = 'stUpdate';
  update.title = 'Replace the message currently on the stage screen';
  update.addEventListener('click', () => setStageMessage(box.value.trim()));
  const clear = el('button', 'key lit-red', [icon('x'), 'CLEAR']);
  clear.id = 'stClear';
  clear.title = 'Take the alert off the stage screen';
  clear.addEventListener('click', () => setStageMessage(''));
  const send = el('button', 'key lit-amber', 'SEND');
  send.id = 'stSend';
  send.addEventListener('click', () => setStageMessage(box.value.trim()));
  ag.append(el('span', 'lbl', [icon('warn'), 'ALERT']), box, update, clear, send);

  // SHOW
  const og = el('div', 'grp');
  const clock = el('button', 'key', 'Clock');
  clock.id = 'stClock';
  clock.addEventListener('click', () => { pres.stage.showClock = pres.stage.showClock === false; pushPres(); syncStageUi(); });
  const next = el('button', 'key', 'Next');
  next.id = 'stNext';
  next.addEventListener('click', () => { pres.stage.showNext = pres.stage.showNext === false; pushPres(); syncStageUi(); });
  og.append(el('span', 'lbl', [icon('eye'), 'SHOW']), clock, next);

  const open = el('button', 'btn', [icon('monitor'), 'Open in Window']);
  open.addEventListener('click', () => openStageWindow?.());
  tools.append(tg, ag, og, el('span', 'grow'), open);
  page.append(frame, tools);
  syncStageUi();
}
