// Front-of-house projector window: background + slide text, full screen.
import { emit, listen } from './bridge.js';
import { drawBackground, drawSlideMedia, drawSlideText } from './render.js';

const canvas = document.getElementById('out');
const ctx = canvas.getContext('2d');
let pres = null;
let prevSlide = null;
let fadeStart = 0;
const FADE_MS = 280;

function resize() {
  const dpr = window.devicePixelRatio || 1;
  canvas.width = Math.round(innerWidth * dpr);
  canvas.height = Math.round(innerHeight * dpr);
}
addEventListener('resize', resize);
resize();

listen('pres-state', (state) => {
  const changed = !pres || state.slide?.text !== pres.slide?.text || state.clear !== pres.clear;
  if (changed && pres) {
    prevSlide = pres.clear ? null : pres.slide;
    fadeStart = performance.now();
  }
  pres = state;
});
// Ask the control window for the current state until it answers.
emit('pres-request');
const retry = setInterval(() => (pres ? clearInterval(retry) : emit('pres-request')), 1000);

function frame(now) {
  requestAnimationFrame(frame);
  const w = canvas.width;
  const h = canvas.height;
  if (!pres) {
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, w, h);
    return;
  }
  if (pres.black) {
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, w, h);
    return;
  }
  drawBackground(ctx, w, h, pres.bg, now / 1000);
  if (pres.mode === 'stream') return; // stream-only: projector shows the background
  // Old text fades out while the new text fades in over the same background.
  const p = Math.min(1, (now - fadeStart) / FADE_MS);
  if (p < 1 && prevSlide) {
    drawSlideMedia(ctx, w, h, prevSlide, 1 - p);
    drawSlideText(ctx, w, h, prevSlide, pres.style, 1 - p);
  }
  if (!pres.clear) {
    drawSlideMedia(ctx, w, h, pres.slide, p);
    drawSlideText(ctx, w, h, pres.slide, pres.style, p);
  }
}
requestAnimationFrame(frame);

// Double-click toggles full screen when the window is used on a single monitor.
addEventListener('dblclick', () => {
  if (document.fullscreenElement) document.exitFullscreen();
  else document.documentElement.requestFullscreen?.();
});
