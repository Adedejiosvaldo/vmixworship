// Front-of-house projector window: the live slide, full screen.
// Changes crossfade over 0.4 s like the Mac's SlideRendererView.
import { emit, listen } from './bridge.js';
import { drawProjector } from './render.js';

const canvas = document.getElementById('out');
const ctx = canvas.getContext('2d');
const prev = document.createElement('canvas');
const prevCtx = prev.getContext('2d');
let pres = null;
let fadeStart = -1e9;
const FADE_MS = 400;

function resize() {
  const dpr = window.devicePixelRatio || 1;
  canvas.width = prev.width = Math.round(innerWidth * dpr);
  canvas.height = prev.height = Math.round(innerHeight * dpr);
}
addEventListener('resize', resize);
resize();

const sig = (p) => JSON.stringify([p.slide?.text, p.slide?.media, p.slide?.header, p.clear, p.black, p.logoOn, p.mode, p.bg]);

listen('pres-state', (state) => {
  if (pres && sig(state) !== sig(pres)) {
    // Freeze what is on screen now and fade the new picture in over it.
    prevCtx.drawImage(canvas, 0, 0);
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
  const p = Math.min(1, (now - fadeStart) / FADE_MS);
  if (p < 1) {
    ctx.globalAlpha = 1;
    ctx.drawImage(prev, 0, 0);
    ctx.globalAlpha = p * p * (3 - 2 * p);
  }
  drawProjector(ctx, w, h, pres, now / 1000, 1, undefined, 'foh');
  ctx.globalAlpha = 1;
}
requestAnimationFrame(frame);

// Double-click toggles full screen when the window is used on a single monitor.
addEventListener('dblclick', () => {
  if (document.fullscreenElement) document.exitFullscreen();
  else document.documentElement.requestFullscreen?.();
});
