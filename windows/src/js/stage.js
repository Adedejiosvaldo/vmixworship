// Stage display / confidence monitor (Mac StageDisplayView layout).
import { emit, listen } from './bridge.js';
import { formatDuration, timerValue } from './render.js';
import { plainText } from './songs.js';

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
  $('curLabel').textContent = pres.slide?.label || '';
  if (pres.black) {
    cur.textContent = 'Screens are blacked out';
    cur.className = 'text cleared';
  } else if (!pres.slide) {
    cur.textContent = 'No presentation slide currently live';
    cur.className = 'text cleared';
  } else {
    cur.textContent = plainText(pres.slide.text) || (pres.slide.media ? 'Picture on screen' : pres.slide.countdown || pres.slide.countdownTo != null ? 'Countdown' : '');
    cur.className = 'text';
  }
  fitText(cur, 7.4);
  $('nextBox').hidden = s.showNext === false;
  $('nextLabel').textContent = pres.next?.label || '';
  $('nextText').textContent = plainText(pres.next?.text) || '(End of current item)';
  fitText($('nextText'), 4.2);
  const msg = $('message');
  msg.hidden = !s.message;
  msg.textContent = s.message || '';
}

function tick() {
  $('clock').textContent = new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit', second: '2-digit' });
  $('clockBox').style.visibility = pres?.stage?.showClock === false ? 'hidden' : 'visible';
  const timer = pres?.stage?.timer;
  const box = $('timer');
  if (timer) {
    const v = timerValue(timer);
    $('timerTitle').textContent = timer.title || 'Timer';
    $('timerVal').textContent = formatDuration(v);
    box.classList.toggle('over', timer.countDown && v < 0);
    box.classList.toggle('warn', timer.countDown && v >= 0 && v < 5 * 60000);
  }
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
if (location.search.includes('embedded')) document.body.style.cursor = 'auto';
