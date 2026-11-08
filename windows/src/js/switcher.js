// Video switcher: inputs, preview/program buses, transitions and overlays.
// Everything is drawn with Canvas 2D (GPU-accelerated in WebView2), which is
// plenty for a 720p/1080p church stream and keeps the app tiny.
import {
  drawBackground, drawContain, drawCover, drawLowerThird, drawSlideMedia, drawSlideText,
  formatDuration, roundRect, timerValue, BACKGROUNDS,
} from './render.js';
import { uid } from './songs.js';

export const INPUT_TYPES = [
  { type: 'camera', name: 'Camera', desc: 'Webcam, capture card or virtual camera' },
  { type: 'screen', name: 'Screen', desc: 'Share a display or app window' },
  { type: 'video', name: 'Video file', desc: 'MP4 / WebM, loops with audio' },
  { type: 'image', name: 'Image', desc: 'Still graphic or announcement' },
  { type: 'slides', name: 'Slides', desc: 'Full-screen lyrics & scripture' },
  { type: 'background', name: 'Motion background', desc: 'Animated backdrop' },
  { type: 'countdown', name: 'Countdown', desc: 'Big service countdown' },
  { type: 'bars', name: 'Colour bars', desc: 'Test pattern' },
  { type: 'color', name: 'Solid colour', desc: 'Black or brand colour' },
];

// ------------------------------------------------------------------ inputs

export class Input {
  constructor(desc) {
    this.id = desc.id || uid();
    this.type = desc.type;
    this.name = desc.name || INPUT_TYPES.find((t) => t.type === desc.type)?.name || 'Input';
    this.config = { ...(desc.config || {}) };
    this.el = null; // <video> or <img>
    this.stream = null;
    this.status = '';
  }

  toJSON() {
    // Video files can't be re-opened after restart from a web file picker, so they aren't saved.
    const config = { ...this.config };
    return { id: this.id, type: this.type, name: this.name, config };
  }

  get persistable() {
    return this.type !== 'video';
  }

  async start() {
    try {
      if (this.type === 'camera') {
        const video = { width: { ideal: 1920 }, height: { ideal: 1080 }, frameRate: { ideal: 30 } };
        if (this.config.deviceId) video.deviceId = { exact: this.config.deviceId };
        this.attachStream(await navigator.mediaDevices.getUserMedia({ video, audio: false }));
      } else if (this.type === 'screen') {
        this.attachStream(await navigator.mediaDevices.getDisplayMedia({ video: { frameRate: 30 }, audio: false }));
      } else if (this.type === 'image' && this.config.src) {
        const img = new Image();
        img.src = this.config.src;
        await img.decode().catch(() => {});
        this.el = img;
      }
      this.status = '';
    } catch (e) {
      this.status = this.type === 'screen' ? 'Click ⋯ → Reconnect to share' : 'No signal';
      console.warn('input start failed', this.name, e);
    }
  }

  attachStream(stream) {
    this.stopMedia();
    this.stream = stream;
    const v = document.createElement('video');
    v.muted = true;
    v.playsInline = true;
    v.srcObject = stream;
    v.play().catch(() => {});
    this.el = v;
    stream.getVideoTracks()[0]?.addEventListener('ended', () => {
      this.status = 'Signal lost';
      this.el = null;
    });
  }

  attachFile(file) {
    this.stopMedia();
    const v = document.createElement('video');
    v.src = URL.createObjectURL(file);
    v.loop = this.config.loop !== false;
    v.playsInline = true;
    v.preload = 'auto';
    this.el = v;
    this.name = file.name.replace(/\.[^.]+$/, '').slice(0, 40);
    return v;
  }

  stopMedia() {
    this.stream?.getTracks().forEach((t) => t.stop());
    this.stream = null;
    if (this.el?.src?.startsWith('blob:')) URL.revokeObjectURL(this.el.src);
    if (this.el instanceof HTMLVideoElement) this.el.pause();
    this.el = null;
  }

  destroy() {
    this.stopMedia();
  }

  /** Draw this input into the w×h box. env = { pres, now }. */
  draw(ctx, w, h, t, env) {
    switch (this.type) {
      case 'camera':
      case 'screen':
      case 'video': {
        const v = this.el;
        if (v && v.readyState >= 2 && v.videoWidth) {
          if (this.type === 'screen') {
            ctx.fillStyle = '#000';
            ctx.fillRect(0, 0, w, h);
            drawContain(ctx, v, 0, 0, w, h, v.videoWidth, v.videoHeight);
          } else drawCover(ctx, v, 0, 0, w, h, v.videoWidth, v.videoHeight);
        } else this.drawNoSignal(ctx, w, h);
        break;
      }
      case 'image': {
        ctx.fillStyle = '#000';
        ctx.fillRect(0, 0, w, h);
        const img = this.el;
        if (img?.naturalWidth) drawContain(ctx, img, 0, 0, w, h, img.naturalWidth, img.naturalHeight);
        else this.drawNoSignal(ctx, w, h);
        break;
      }
      case 'slides': {
        const pres = env.pres;
        if (pres.black) {
          ctx.fillStyle = '#000';
          ctx.fillRect(0, 0, w, h);
        } else {
          drawBackground(ctx, w, h, pres.bg, t);
          if (!pres.clear) {
            drawSlideMedia(ctx, w, h, pres.slide);
            drawSlideText(ctx, w, h, pres.slide, pres.style);
          }
        }
        break;
      }
      case 'background':
        drawBackground(ctx, w, h, this.config.bg || 'aurora', t);
        break;
      case 'countdown':
        drawCountdown(ctx, w, h, t, env, this.config);
        break;
      case 'bars':
        drawBars(ctx, w, h);
        break;
      case 'color':
        ctx.fillStyle = this.config.color || '#000000';
        ctx.fillRect(0, 0, w, h);
        break;
      default:
        this.drawNoSignal(ctx, w, h);
    }
  }

  drawNoSignal(ctx, w, h) {
    ctx.fillStyle = '#0d0e10';
    ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = '#5c6068';
    ctx.font = `600 ${Math.round(h * 0.07)}px "Segoe UI", system-ui, sans-serif`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(this.status || 'Connecting…', w / 2, h / 2);
  }
}

function drawBars(ctx, w, h) {
  const colors = ['#c0c0c0', '#c0c000', '#00c0c0', '#00c000', '#c000c0', '#c00000', '#0000c0'];
  const bw = w / 7;
  colors.forEach((c, i) => {
    ctx.fillStyle = c;
    ctx.fillRect(Math.floor(i * bw), 0, Math.ceil(bw), h * 0.67);
  });
  const low = ['#0000c0', '#131313', '#c000c0', '#131313', '#00c0c0', '#131313', '#c0c0c0'];
  low.forEach((c, i) => {
    ctx.fillStyle = c;
    ctx.fillRect(Math.floor(i * bw), h * 0.67, Math.ceil(bw), h * 0.08);
  });
  ctx.fillStyle = '#00214c'; ctx.fillRect(0, h * 0.75, w * 0.18, h * 0.25);
  ctx.fillStyle = '#ffffff'; ctx.fillRect(w * 0.18, h * 0.75, w * 0.18, h * 0.25);
  ctx.fillStyle = '#32006a'; ctx.fillRect(w * 0.36, h * 0.75, w * 0.18, h * 0.25);
  ctx.fillStyle = '#131313'; ctx.fillRect(w * 0.54, h * 0.75, w * 0.46, h * 0.25);
}

function drawCountdown(ctx, w, h, t, env, config) {
  drawBackground(ctx, w, h, config.bg || 'aurora', t);
  const timer = env.pres.stage?.timer;
  let value;
  if (config.targetTime) {
    // Count down to a clock time, e.g. "10:30" service start.
    const [hh, mm] = config.targetTime.split(':').map(Number);
    const target = new Date();
    target.setHours(hh, mm, 0, 0);
    value = Math.max(0, target - Date.now());
  } else value = Math.max(0, timerValue(timer));
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = 'rgba(255,255,255,0.8)';
  ctx.font = `600 ${Math.round(h * 0.05)}px "Segoe UI Variable Display", "Segoe UI", sans-serif`;
  ctx.fillText(config.title || 'Service starts in', w / 2, h * 0.36);
  ctx.fillStyle = '#fff';
  ctx.font = `700 ${Math.round(h * 0.2)}px "Segoe UI Variable Display", "Segoe UI", sans-serif`;
  ctx.fillText(formatDuration(value), w / 2, h * 0.55);
}

// ------------------------------------------------------------------ switcher

const EASE = (p) => (p < 0.5 ? 2 * p * p : 1 - (-2 * p + 2) ** 2 / 2);

export const DEFAULT_OVERLAYS = () => [
  { id: 'lyrics', n: 1, name: 'Lyrics', on: true },
  { id: 'logo', n: 2, name: 'Logo', on: false, text: 'Grace Church', image: null },
  { id: 'ticker', n: 3, name: 'Ticker', on: false, text: 'Welcome! Connect with us at the welcome desk after the service.' },
  { id: 'pip', n: 4, name: 'Picture-in-picture', on: false, inputId: null },
];

export class Switcher {
  constructor() {
    this.inputs = [];
    this.pvw = null;
    this.pgm = null;
    this.transType = 'fade';
    this.transDur = 750;
    this.active = null; // { from, to, start, dur, manual, p }
    this.ftb = { on: false, v: 0 };
    this.overlays = DEFAULT_OVERLAYS();
    this.alpha = {}; // overlay id -> current fade 0..1
    this.onChange = () => {};
    this.lastTick = performance.now();
  }

  get(id) {
    return this.inputs.find((i) => i.id === id) || null;
  }

  add(input) {
    this.inputs.push(input);
    if (!this.pgm) this.pgm = input.id;
    else if (!this.pvw) this.pvw = input.id;
    this.onChange('inputs');
    return input;
  }

  remove(id) {
    const input = this.get(id);
    if (!input) return;
    input.destroy();
    this.inputs = this.inputs.filter((i) => i.id !== id);
    if (this.pvw === id) this.pvw = null;
    if (this.pgm === id) this.pgm = null;
    for (const o of this.overlays) if (o.inputId === id) o.inputId = null;
    this.onChange('inputs');
  }

  move(id, delta) {
    const i = this.inputs.findIndex((x) => x.id === id);
    const j = i + delta;
    if (i < 0 || j < 0 || j >= this.inputs.length) return;
    [this.inputs[i], this.inputs[j]] = [this.inputs[j], this.inputs[i]];
    this.onChange('inputs');
  }

  setPreview(id) {
    if (this.active) return;
    this.pvw = id;
    this.onChange('bus');
  }

  cut(id) {
    if (this.active) this.finish();
    const to = id ?? this.pvw;
    if (!to || to === this.pgm) return;
    const from = this.pgm;
    this.pgm = to;
    this.pvw = id ? (this.pvw === id ? from : this.pvw) : from;
    this.onChange('bus');
  }

  auto() {
    if (this.active || !this.pvw || this.pvw === this.pgm) return;
    this.active = { from: this.pgm, to: this.pvw, start: performance.now(), dur: this.transDur, manual: false, p: 0 };
    this.onChange('trans');
  }

  /** T-bar: p in 0..1. Reaching the end completes the transition. */
  setManual(p) {
    if (!this.active) {
      if (p <= 0 || !this.pvw || this.pvw === this.pgm) return;
      this.active = { from: this.pgm, to: this.pvw, start: 0, dur: 0, manual: true, p: 0 };
    }
    this.active.manual = true;
    this.active.p = p;
    if (p >= 1) this.finish();
    else if (p <= 0) {
      this.active = null;
      this.onChange('trans');
    }
  }

  finish() {
    const a = this.active;
    if (!a) return;
    this.active = null;
    this.pgm = a.to;
    this.pvw = a.from;
    this.onChange('bus');
  }

  toggleFtb() {
    this.ftb.on = !this.ftb.on;
    this.onChange('ftb');
  }

  toggleOverlay(id, on) {
    const o = this.overlays.find((x) => x.id === id);
    if (!o) return;
    o.on = on ?? !o.on;
    this.onChange('overlays');
  }

  clearOverlays() {
    this.overlays.forEach((o) => { o.on = false; });
    this.onChange('overlays');
  }

  tick(now) {
    const dt = Math.min(0.1, (now - this.lastTick) / 1000);
    this.lastTick = now;
    if (this.active && !this.active.manual) {
      this.active.p = Math.min(1, (now - this.active.start) / this.active.dur);
      if (this.active.p >= 1) this.finish();
    }
    const ftbTarget = this.ftb.on ? 1 : 0;
    this.ftb.v += Math.sign(ftbTarget - this.ftb.v) * Math.min(Math.abs(ftbTarget - this.ftb.v), dt / 0.6);
    for (const o of this.overlays) {
      const cur = this.alpha[o.id] ?? 0;
      const target = o.on ? 1 : 0;
      this.alpha[o.id] = cur + Math.sign(target - cur) * Math.min(Math.abs(target - cur), dt / 0.25);
    }
  }

  drawInput(id, ctx, w, h, t, env) {
    const input = this.get(id);
    if (input) input.draw(ctx, w, h, t, env);
    else {
      ctx.fillStyle = '#000';
      ctx.fillRect(0, 0, w, h);
    }
  }

  renderPreview(ctx, w, h, t, env) {
    this.drawInput(this.pvw, ctx, w, h, t, env);
  }

  renderProgram(ctx, w, h, t, env) {
    const a = this.active;
    if (!a) this.drawInput(this.pgm, ctx, w, h, t, env);
    else this.drawTransition(ctx, w, h, t, env, a, EASE(a.p));
    this.drawOverlays(ctx, w, h, t, env);
    if (this.ftb.v > 0) {
      ctx.fillStyle = `rgba(0,0,0,${this.ftb.v})`;
      ctx.fillRect(0, 0, w, h);
    }
  }

  drawTransition(ctx, w, h, t, env, a, p) {
    const type = a.manual && this.transType === 'zoom' ? 'fade' : this.transType;
    switch (type) {
      case 'dip':
        if (p < 0.5) this.drawInput(a.from, ctx, w, h, t, env);
        else this.drawInput(a.to, ctx, w, h, t, env);
        ctx.fillStyle = `rgba(0,0,0,${1 - Math.abs(p - 0.5) * 2})`;
        ctx.fillRect(0, 0, w, h);
        break;
      case 'wipe':
        this.drawInput(a.from, ctx, w, h, t, env);
        ctx.save();
        ctx.beginPath();
        ctx.rect(0, 0, w * p, h);
        ctx.clip();
        this.drawInput(a.to, ctx, w, h, t, env);
        ctx.restore();
        ctx.fillStyle = 'rgba(255,255,255,0.6)';
        ctx.fillRect(w * p - 1, 0, 2, h);
        break;
      case 'slide':
        ctx.save();
        ctx.translate(-w * p, 0);
        this.drawInput(a.from, ctx, w, h, t, env);
        ctx.translate(w, 0);
        this.drawInput(a.to, ctx, w, h, t, env);
        ctx.restore();
        break;
      case 'zoom':
        this.drawInput(a.from, ctx, w, h, t, env);
        ctx.save();
        ctx.globalAlpha = p;
        ctx.translate(w / 2, h / 2);
        ctx.scale(0.7 + 0.3 * p, 0.7 + 0.3 * p);
        ctx.translate(-w / 2, -h / 2);
        this.drawInput(a.to, ctx, w, h, t, env);
        ctx.restore();
        break;
      case 'fade':
      default:
        this.drawInput(a.from, ctx, w, h, t, env);
        ctx.save();
        ctx.globalAlpha = p;
        this.drawInput(a.to, ctx, w, h, t, env);
        ctx.restore();
    }
  }

  drawOverlays(ctx, w, h, t, env) {
    const o = Object.fromEntries(this.overlays.map((x) => [x.id, x]));
    const A = this.alpha;
    // 4: picture-in-picture
    if (A.pip > 0 && o.pip.inputId && o.pip.inputId !== this.pgm) {
      const pw = w * 0.3;
      const ph = pw * 9 / 16;
      const x = w - pw - w * 0.03;
      const y = h * 0.05;
      ctx.save();
      ctx.globalAlpha = A.pip;
      ctx.shadowColor = 'rgba(0,0,0,.5)';
      ctx.shadowBlur = h * 0.02;
      ctx.fillStyle = '#000';
      ctx.fillRect(x, y, pw, ph);
      ctx.shadowBlur = 0;
      ctx.beginPath();
      ctx.rect(x, y, pw, ph);
      ctx.clip();
      ctx.translate(x, y);
      this.drawInput(o.pip.inputId, ctx, pw, ph, t, env);
      ctx.restore();
      ctx.save();
      ctx.globalAlpha = A.pip;
      ctx.strokeStyle = 'rgba(255,255,255,.85)';
      ctx.lineWidth = Math.max(2, h * 0.003);
      ctx.strokeRect(x, y, pw, ph);
      ctx.restore();
    }
    // 3: ticker
    const tickerH = h * 0.065;
    if (A.ticker > 0 && o.ticker.text) {
      ctx.save();
      ctx.globalAlpha = A.ticker;
      ctx.fillStyle = 'rgba(10,12,18,0.9)';
      ctx.fillRect(0, h - tickerH, w, tickerH);
      ctx.fillStyle = '#f2b54a';
      ctx.fillRect(0, h - tickerH, w, Math.max(2, h * 0.004));
      ctx.font = `600 ${Math.round(tickerH * 0.5)}px "Segoe UI", system-ui, sans-serif`;
      ctx.fillStyle = '#fff';
      ctx.textBaseline = 'middle';
      const text = `${o.ticker.text}     •     `;
      const tw = ctx.measureText(text).width;
      const speed = w * 0.09;
      let x = -((t * speed) % tw);
      while (x < w) {
        ctx.fillText(text, x, h - tickerH / 2);
        x += tw;
      }
      ctx.restore();
    }
    // 1: lyrics / scripture lower third
    const pres = env.pres;
    const pgmInput = this.get(this.pgm);
    const showLyrics = pres.slide?.text && !pres.clear && pres.mode !== 'foh' && pgmInput?.type !== 'slides';
    if (A.lyrics > 0 && showLyrics) {
      drawLowerThird(ctx, w, h, pres.slide, pres.style, A.lyrics, A.ticker > 0 ? tickerH * A.ticker : 0);
    }
    // 2: logo bug (top-left so it never collides with PiP)
    if (A.logo > 0 && (o.logo.text || o.logo.image)) {
      ctx.save();
      ctx.globalAlpha = A.logo * 0.92;
      const m = h * 0.045;
      if (o.logo.image) {
        const img = logoImage(o.logo.image);
        if (img.naturalWidth) {
          const bh = h * 0.1;
          const bw = (img.naturalWidth / img.naturalHeight) * bh;
          ctx.drawImage(img, m, m, Math.min(bw, w * 0.25), bh);
        }
      } else {
        ctx.font = `700 ${Math.round(h * 0.03)}px "Segoe UI", system-ui, sans-serif`;
        const tw = ctx.measureText(o.logo.text).width;
        const padX = h * 0.02;
        const bh = h * 0.055;
        ctx.fillStyle = 'rgba(0,0,0,0.45)';
        roundRect(ctx, m, m, tw + padX * 2, bh, bh / 2);
        ctx.fill();
        ctx.fillStyle = '#fff';
        ctx.textBaseline = 'middle';
        ctx.fillText(o.logo.text, m + padX, m + bh / 2);
      }
      ctx.restore();
    }
  }
}

const logoCache = new Map();
function logoImage(src) {
  if (!logoCache.has(src)) {
    const img = new Image();
    img.src = src;
    logoCache.set(src, img);
  }
  return logoCache.get(src);
}

export { BACKGROUNDS };
