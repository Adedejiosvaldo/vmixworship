// Stage workspace: messages to the stage screen and the shared timer.
import { formatDuration, timerValue } from './render.js';
import { pres, pushPres } from './store.js';

const $ = (id) => document.getElementById(id);

function timer() {
  return pres.stage.timer;
}

function syncTimerUi() {
  const t = timer();
  $('btnTimerStart').textContent = t.running ? 'Pause' : t.accumulated > 0 ? 'Resume' : 'Start';
  for (const b of $('timerDir').children) b.setAttribute('aria-pressed', String((b.dataset.dir === 'down') === t.countDown));
  $('timerTitle').value = t.title;
}

export function tickStageUi() {
  const v = timerValue(timer());
  const r = $('timerReadout');
  r.textContent = formatDuration(v);
  r.classList.toggle('over', timer().countDown && v < 0);
}

export function initStage() {
  const presets = [
    ['5 min', 5], ['10 min', 10], ['25 min', 25], ['30 min', 30], ['40 min', 40], ['45 min', 45],
  ];
  for (const [label, min] of presets) {
    const b = document.createElement('button');
    b.textContent = label;
    b.addEventListener('click', () => {
      Object.assign(timer(), { durationMs: min * 60000, accumulated: 0, running: false, countDown: true });
      pushPres();
      syncTimerUi();
    });
    $('timerPresets').append(b);
  }
  $('btnTimerStart').addEventListener('click', () => {
    const t = timer();
    if (t.running) {
      t.accumulated += Date.now() - t.startedAt;
      t.running = false;
    } else {
      t.startedAt = Date.now();
      t.running = true;
    }
    pushPres();
    syncTimerUi();
  });
  $('btnTimerReset').addEventListener('click', () => {
    Object.assign(timer(), { accumulated: 0, running: false });
    pushPres();
    syncTimerUi();
  });
  for (const b of $('timerDir').children) {
    b.addEventListener('click', () => {
      timer().countDown = b.dataset.dir === 'down';
      pushPres();
      syncTimerUi();
    });
  }
  $('timerTitle').addEventListener('input', (e) => {
    timer().title = e.target.value;
    pushPres();
  });

  const quick = ['Please wrap up', '5 minutes left', 'Repeat the chorus', 'Go to the bridge', 'Parent needed in nursery'];
  for (const m of quick) {
    const b = document.createElement('button');
    b.textContent = m;
    b.addEventListener('click', () => { $('stageMsg').value = m; });
    $('msgChips').append(b);
  }
  $('btnSendMsg').addEventListener('click', () => {
    pres.stage.message = $('stageMsg').value.trim();
    pushPres();
  });
  $('btnClearMsg').addEventListener('click', () => {
    pres.stage.message = '';
    $('stageMsg').value = '';
    pushPres();
  });
  $('stageMsg').addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && !e.shiftKey) {
      e.preventDefault();
      $('btnSendMsg').click();
    }
  });
  $('optStageClock').checked = pres.stage.showClock !== false;
  $('optStageNext').checked = pres.stage.showNext !== false;
  $('optStageClock').addEventListener('change', (e) => { pres.stage.showClock = e.target.checked; pushPres(); });
  $('optStageNext').addEventListener('change', (e) => { pres.stage.showNext = e.target.checked; pushPres(); });
  syncTimerUi();
}
