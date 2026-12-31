// Video switcher: inputs, preview/program buses, transitions and overlays.
// Everything is drawn with Canvas 2D (GPU-accelerated in WebView2), which is
// plenty for a 720p/1080p church stream and keeps the app tiny.
import { fileSrc, invoke } from './bridge.js';
import { drawCaption, drawGraphic, isGraphic } from './graphics.js';
import { drawPicture, pictureOf } from './picture.js';
import { drawQr } from './qr.js';
import {
  drawBackground, drawLowerThird, drawProjector, drawServiceCountdown,
  roundRect, timerValue, BACKGROUNDS,
} from './render.js';
import { uid } from './songs.js';
import { ndiReceive, ndiStatus, ndiStopReceive } from './ndi.js';

export const INPUT_TYPES = [
  { type: 'camera', name: 'Camera', desc: 'USB, capture card or virtual camera', group: 'Cameras', icon: 'camera' },
  { type: 'ndi', name: 'NDI Source', desc: 'A camera or app on the network', group: 'Cameras', icon: 'network' },
  { type: 'screen', name: 'Screen', desc: 'Share a display or an app window', group: 'Other', icon: 'monitor' },
  { type: 'web', name: 'Live Stream or Web Page', desc: 'YouTube, Facebook or any link', group: 'Media', icon: 'live' },
  { type: 'video', name: 'Video File', desc: 'MP4 or WebM, plays with sound', group: 'Media', icon: 'video' },
  { type: 'image', name: 'Picture', desc: 'A still graphic or announcement', group: 'Media', icon: 'photo' },
  { type: 'slides', name: 'Slides', desc: 'Words from the Presentation page', group: 'Slides', icon: 'slides' },
  { type: 'background', name: 'Motion Background', desc: 'A moving backdrop', group: 'Other', icon: 'sun' },
  { type: 'countdown', name: 'Countdown', desc: 'Counts down to the service', group: 'Other', icon: 'timer' },
  { type: 'bars', name: 'Colour Bars', desc: 'For checking screens and the stream', group: 'Other', icon: 'grid' },
  { type: 'color', name: 'Solid Colour', desc: 'Black, or pick a colour in its settings', group: 'Other', icon: 'rect' },
];

/** Filter chips over the inputs (Mac InputFilter). */
export const INPUT_FILTERS = ['All', 'Cameras', 'Media', 'Slides', 'Other'];
export function inputGroup(input) {
  return INPUT_TYPES.find((t) => t.type === input.type)?.group || 'Other';
}

/** Transitions and rates, as on the Mac's transition column. */
export const TRANSITIONS = [
  { id: 'fade', label: 'MIX' },
  { id: 'slideLeft', label: 'SLIDE' },
  { id: 'wipeLeft', label: 'WIPE L' },
  { id: 'wipeRight', label: 'WIPE R' },
  { id: 'zoom', label: 'ZOOM' },
  { id: 'stinger', label: 'STING' },
];
export const RATES = [250, 500, 750, 1000, 1500, 2000];
const LEGACY_TRANS = { dip: 'fade', wipe: 'wipeRight', slide: 'slideLeft' };

// ------------------------------------------------------------------ inputs

/** Where an NDI input's sound goes (the mixer, set by app.js): returns a push function. */
let ndiAudio = () => null;
export function setNdiAudio(fn) {
  ndiAudio = fn;
}

const RECONNECTS = ['camera', 'screen', 'ndi', 'web', 'video'];
/** A video dropped in by hand has no path to open it from again. */
export const canReconnect = (input) => RECONNECTS.includes(input.type) && !input.file;

/**
 * Lost cameras to open again now: plugged in, silent, and not tried in the last 8 s.
 * Screens and web pages need a person to choose the window, and NDI comes back by itself.
 */
export function camerasToRetry(inputs, connectedIds, now) {
  return inputs.filter((i) => i.type === 'camera' && i.isLost && now - (i.triedAt ?? -Infinity) >= 8000
    && (i.config.deviceId ? connectedIds.includes(i.config.deviceId) : connectedIds.length > 0));
}

export class Input {
  constructor(desc) {
    this.id = desc.id || uid();
    this.type = desc.type;
    this.name = desc.name || INPUT_TYPES.find((t) => t.type === desc.type)?.name || 'Input';
    this.config = { ...(desc.config || {}) };
    this.el = null; // <video> or <img>
    this.stream = null;
    this.status = '';
    this.file = null; // a video's File, so undo can bring it back
  }

  /** Its picture has stopped, or never started, and Reconnect can open it again. */
  get isLost() {
    return canReconnect(this) && Boolean(this.status);
  }

  get isVideo() {
    return this.type === 'video';
  }

  toJSON() {
    const config = { ...this.config };
    return { id: this.id, type: this.type, name: this.name, config };
  }

  get persistable() {
    // A dropped video has no path to open it from again.
    return this.type !== 'video' || Boolean(this.config.path);
  }

  async start() {
    this.triedAt = Date.now();
    try {
      if (this.type === 'camera') {
        const video = { width: { ideal: 1920 }, height: { ideal: 1080 }, frameRate: { ideal: 30 } };
        if (this.config.deviceId) video.deviceId = { exact: this.config.deviceId };
        this.attachStream(await navigator.mediaDevices.getUserMedia({ video, audio: false }));
      } else if (this.type === 'screen' || this.type === 'web') {
        const web = this.type === 'web'; // its window is opened first (switcher-ui.js)
        this.attachStream(await navigator.mediaDevices.getDisplayMedia({
          video: { frameRate: 30 }, audio: web && { echoCancellation: false, noiseSuppression: false, autoGainControl: false }, ...(web && { systemAudio: 'include', windowAudio: 'window' }),
        }));
      } else if (this.type === 'video' && this.config.path) {
        await invoke('video_allow', { path: this.config.path });
        await this.attachUrl(fileSrc(this.config.path));
      } else if (this.type === 'ndi') {
        this.stopMedia();
        if (!this.config.deviceId) throw new Error('No NDI source chosen');
        const push = ndiAudio(this);
        const r = await ndiReceive(this.config.deviceId, (data) => push?.(data));
        this.ndiId = r.id;
        const img = new Image();
        img.crossOrigin = 'anonymous'; // drawn into Program, which is recorded
        img.decoding = 'async';
        img.src = r.url;
        this.el = img;
        this.ndiStatus = null;
        this.ndiPoll = setInterval(async () => {
          this.ndiStatus = await ndiStatus(r.id);
          this.status = this.ndiStatus?.connected ? '' : 'No signal';
        }, 1000);
      } else if (this.type === 'image' && this.config.src) {
        const img = new Image();
        img.src = this.config.src;
        await img.decode().catch(() => {});
        this.el = img;
      }
      this.status = '';
    } catch (e) {
      if (this.type === 'video') this.el = null;
      this.status = { screen: 'Not shared', web: 'Not in the Switcher yet', video: 'File not found' }[this.type] || 'No signal';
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

  /** Plays a video from an address, paused at its start. Resolves once its first picture is in. */
  attachUrl(url) {
    this.stopMedia();
    const v = document.createElement('video');
    v.crossOrigin = 'anonymous'; // drawn into Program, which is recorded
    v.loop = this.config.loop !== false;
    v.playsInline = true;
    v.preload = 'auto';
    v.src = url;
    this.el = v;
    return new Promise((resolve, reject) => {
      v.addEventListener('loadeddata', resolve, { once: true });
      v.addEventListener('error', () => reject(new Error('This video can’t be played. MP4 with H.264 works everywhere.')), { once: true });
    });
  }

  attachFile(file) {
    this.file = file;
    const ready = this.attachUrl(URL.createObjectURL(file));
    this.name = file.name.replace(/\.[^.]+$/, '').slice(0, 40);
    return ready;
  }

  stopMedia() {
    if (this.ndiId) {
      clearInterval(this.ndiPoll);
      ndiStopReceive(this.ndiId);
      if (this.el) this.el.src = ''; // closes the picture connection
      this.ndiId = null;
    }
    this.stream?.getTracks().forEach((t) => t.stop());
    this.stream = null;
    if (this.el?.src?.startsWith('blob:')) URL.revokeObjectURL(this.el.src);
    if (this.el instanceof HTMLVideoElement) this.el.pause();
    this.el = null;
  }

  destroy() {
    this.stopMedia();
    if (this.type === 'web') invoke('web_close', { id: this.id }).catch(() => {});
  }

  /** Draw this input into the w×h box. env = { pres, now }. */
  draw(ctx, w, h, t, env) {
    switch (this.type) {
      case 'camera':
      case 'screen':
      case 'web':
      case 'video': {
        const v = this.el;
        if (v && v.readyState >= 2 && v.videoWidth) {
          drawPicture(ctx, v, v.videoWidth, v.videoHeight, w, h, pictureOf(this));
        } else this.drawNoSignal(ctx, w, h);
        break;
      }
      case 'ndi': {
        const img = this.el;
        if (img?.naturalWidth && this.ndiStatus?.connected !== false) drawPicture(ctx, img, img.naturalWidth, img.naturalHeight, w, h, pictureOf(this));
        else this.drawNoSignal(ctx, w, h);
        break;
      }
      case 'image': {
        const img = this.el;
        if (img?.naturalWidth) drawPicture(ctx, img, img.naturalWidth, img.naturalHeight, w, h, pictureOf(this));
        else this.drawNoSignal(ctx, w, h);
        break;
      }
      case 'slides':
        drawProjector(ctx, w, h, env.pres, t, 1, undefined, 'stream');
        break;
      case 'background':
        drawBackground(ctx, w, h, this.config.bg || 'celestialNebula', t);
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
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = 'rgba(255,255,255,0.45)';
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
  const timer = env.pres.stage?.timer;
  let value;
  if (config.targetTime) {
    // Count down to a clock time, e.g. "10:30" service start.
    const [hh, mm] = config.targetTime.split(':').map(Number);
    const target = new Date();
    target.setHours(hh, mm, 0, 0);
    value = Math.max(0, target - Date.now());
  } else if (config.minutes) {
    value = config.minutes * 60000 - ((Date.now() - (config.startedAt || Date.now())) % (config.minutes * 60000));
  } else value = Math.max(0, timerValue(timer));
  drawServiceCountdown(ctx, w, h, value, (config.title || 'Service begins').toUpperCase());
}

// ------------------------------------------------------------------ switcher

const EASE = (p) => (p < 0.5 ? 2 * p * p : 1 - (-2 * p + 2) ** 2 / 2);

export const DEFAULT_OVERLAYS = () => [
  { id: 'lyrics', n: 1, name: 'Lower Third', on: false },
  { id: 'logo', n: 2, name: 'Logo', on: false, text: 'Grace Church', image: null },
  { id: 'ticker', n: 3, name: 'Ticker', on: false, text: 'Welcome! Connect with us at the welcome desk after the service.' },
  { id: 'pip', n: 4, name: 'PiP', on: false, inputId: null },
  { id: 'qr', n: 5, name: 'QR Code', on: false, link: '', caption: 'Scan to give', position: 'bottomRight', size: 0.16 },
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
    this.caption = () => ''; // live captions (app.js)
    this.stinger = null; // stinger.js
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

  /** Remove an input; it is kept aside so Ctrl+Z can bring it back. */
  remove(id) {
    const input = this.get(id);
    if (!input) return;
    if (this.active && (this.active.from === id || this.active.to === id)) this.finish();
    this.forgetRemoved();
    const index = this.inputs.indexOf(input);
    const pip = this.overlays.find((o) => o.id === 'pip');
    this.removed = {
      input, index, wasPgm: this.pgm === id, wasPvw: this.pvw === id, wasPip: pip?.inputId === id,
      paused: input.el instanceof HTMLVideoElement ? input.el.paused : true,
    };
    if (input.el instanceof HTMLVideoElement) input.el.pause();
    if (input.stream) input.stream.getTracks().forEach((tr) => { tr.enabled = false; });
    this.inputs = this.inputs.filter((i) => i.id !== id);
    if (this.pvw === id) this.pvw = null;
    if (this.pgm === id) this.pgm = null;
    for (const o of this.overlays) if (o.inputId === id) o.inputId = null;
    this.onChange('inputs');
  }

  /** Ctrl+Z after a removal. Returns the input, or null when there is nothing to undo. */
  restoreRemoved() {
    const r = this.removed;
    if (!r) return null;
    this.removed = null;
    const at = Math.min(r.index, this.inputs.length);
    this.inputs.splice(at, 0, r.input);
    if (r.input.stream) r.input.stream.getTracks().forEach((tr) => { tr.enabled = true; });
    if (r.input.el instanceof HTMLVideoElement && !r.paused) r.input.el.play().catch(() => {});
    if (r.wasPgm) this.pgm = r.input.id;
    if (r.wasPvw) this.pvw = r.input.id;
    if (r.wasPip) this.overlays.find((o) => o.id === 'pip').inputId = r.input.id;
    this.onChange('inputs');
    return r.input;
  }

  /** Drop the undo copy for good (another removal, or a new setup was opened). */
  forgetRemoved() {
    this.removed?.input.destroy();
    this.removed = null;
  }

  /** True when this input is what the audience sees (Program, PiP, or mid-transition). */
  isOnAir(id) {
    if (!id) return false;
    if (id === this.pgm || id === this.active?.to || id === this.active?.from) return true;
    const pip = this.overlays.find((o) => o.id === 'pip');
    return Boolean(pip?.on && pip.inputId === id);
  }

  setTransition(type) {
    this.transType = LEGACY_TRANS[type] || (TRANSITIONS.some((x) => x.id === type) ? type : 'fade');
    this.onChange('trans');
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

  /** A stinger takes as long as its clip. */
  get autoDur() {
    return this.transType === 'stinger' && this.stinger ? this.stinger.durationMs : this.transDur;
  }

  /** AUTO: run the transition; from a half-pulled T-bar it continues from there. */
  auto() {
    if (this.active?.manual) {
      const p = this.active.p;
      this.active.manual = false;
      this.active.dur = this.autoDur;
      this.active.start = performance.now() - p * this.active.dur;
      this.onChange('trans');
      return;
    }
    if (this.active || !this.pvw || this.pvw === this.pgm) return;
    this.active = { from: this.pgm, to: this.pvw, start: performance.now(), dur: this.autoDur, manual: false, p: 0 };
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
    o.offAt = o.on && o.autoOff > 0 ? performance.now() + o.autoOff * 1000 : null;
    this.onChange('overlays');
  }

  /** Adds a name strap or picture (graphics.js), numbered after the others for remotes. */
  addGraphic(o) {
    this.overlays.push({ ...o, n: o.n ?? Math.max(...this.overlays.map((x) => x.n)) + 1 });
    this.onChange('overlays');
  }

  removeGraphic(id) {
    this.overlays = this.overlays.filter((o) => o.id !== id || !isGraphic(o));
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
      if (o.on && o.offAt && now >= o.offAt) this.toggleOverlay(o.id, false);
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
    switch (this.transType) {
      case 'wipeLeft': // the new picture grows from the right edge
      case 'wipeRight': { // … or from the left edge
        this.drawInput(a.from, ctx, w, h, t, env);
        ctx.save();
        ctx.beginPath();
        if (this.transType === 'wipeLeft') ctx.rect(w * (1 - p), 0, w * p, h);
        else ctx.rect(0, 0, w * p, h);
        ctx.clip();
        this.drawInput(a.to, ctx, w, h, t, env);
        ctx.restore();
        break;
      }
      case 'slideLeft':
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
      case 'stinger':
        if (this.stinger) {
          // The change happens under the clip, halfway through. a.p: a clip plays at its own speed.
          this.drawInput(a.p < 0.5 ? a.from : a.to, ctx, w, h, t, env);
          ctx.drawImage(this.stinger.at(a.p), 0, 0, w, h);
          break;
        }
      // falls through: no clip chosen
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
      const pw = w * 0.26;
      const ph = pw * 9 / 16;
      const x = w - pw - w * 0.03;
      const y = h * 0.04;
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
    // 1: lower third (hidden while Program already shows the slides)
    const pres = env.pres;
    const pgmInput = this.get(this.pgm);
    const showLyrics = pres.slide?.text && !pres.clear && !pres.black && pres.mode !== 'foh' && pgmInput?.type !== 'slides';
    if (A.lyrics > 0 && showLyrics) {
      drawLowerThird(ctx, w, h, pres, A.lyrics, A.ticker > 0 ? tickerH * A.ticker : 0);
    }
    // Name straps and pictures
    for (const g of this.overlays) if (isGraphic(g) && A[g.id] > 0) drawGraphic(ctx, w, h, g, A[g.id], A.ticker > 0 ? tickerH * A.ticker : 0);
    // 5: QR code, above the ticker
    if (A.qr > 0) drawQr(ctx, w, h, o.qr, A.qr, A.ticker > 0 ? tickerH * A.ticker : 0);
    const caption = this.caption();
    if (caption) {
      // At the top while something is along the bottom, so the two never overlap.
      const low = (A.lyrics > 0 && showLyrics) || this.overlays.some((g) => isGraphic(g) && A[g.id] > 0 && String(g.position).startsWith('bottom'));
      drawCaption(ctx, w, h, caption, low, A.ticker > 0 ? tickerH * A.ticker : 0);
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

