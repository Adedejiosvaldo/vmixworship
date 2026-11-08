// Stage display / confidence monitor for singers and the preacher.
import { emit, listen } from './bridge.js';
import { formatClock, formatDuration, timerValue } from './render.js';

const $ = (id) => document.getElementById(id);
let pres = null;

function fitText(el, maxVh) {
  // Shrink long passages until they fit their box.
  let size = maxVh;
  el.style.fontSize = `${size}vh`;
  while (size > 2.4 && el.scrollHeight > el.clientHeight + 2) {
    size -= 0.3;
    el.style.fontSize = `${size}vh`;
  }
}

function render() {
  if (!pres) return;
  const s = pres.stage || {};
  const cur = $('curText');
  $('item').textContent = pres.itemTitle || '';
  $('curLabel').textContent = pres.slide?.label || 'Current';
  if (pres.black) {
    cur.textContent = 'Screens are blacked out';
    cur.className = 'text cleared';
  } else if (pres.clear || !pres.slide) {
    cur.textContent = pres.slide ? 'Text cleared' : 'Nothing on screen';
    cur.className = 'text cleared';
  } else {
    cur.textContent = (pres.slide.text || (pres.slide.media ? `[${pres.slide.label} — image slide]` : ''))
      + (pres.slide.ref ? `\n— ${pres.slide.ref}` : '');
    cur.className = 'text';
  }
  fitText(cur, 7.4);
  $('nextBox').hidden = s.showNext === false;
  $('nextLabel').textContent = pres.next ? `Next · ${pres.next.label}` : 'Next';
  $('nextText').textContent = pres.next?.text || '—';
  const msg = $('message');
  msg.hidden = !s.message;
  msg.textContent = s.message || '';
}

function tick() {
  $('clock').textContent = formatClock();
  $('clock').style.visibility = pres?.stage?.showClock === false ? 'hidden' : 'visible';
  const timer = pres?.stage?.timer;
  const box = $('timer');
  if (timer && (timer.running || timer.accumulated > 0)) {
    const v = timerValue(timer);
    $('timerTitle').textContent = timer.title || 'Timer';
    $('timerVal').textContent = formatDuration(v);
    box.classList.toggle('over', timer.countDown && v < 0);
    box.classList.toggle('warn', timer.countDown && v >= 0 && v < 60000);
    box.style.visibility = 'visible';
  } else box.style.visibility = 'hidden';
}

listen('pres-state', (state) => {
  pres = state;
  render();
  tick();
});
emit('pres-request');
const retry = setInterval(() => (pres ? clearInterval(retry) : emit('pres-request')), 1000);
setInterval(tick, 250);
addEventListener('resize', render);
