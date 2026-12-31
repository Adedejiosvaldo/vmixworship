// Shared drawing for slides, motion backgrounds and lower thirds — a Canvas 2D port
// of the Mac app's SlideCanvas, SyntheticGenerators, WorshipBackgrounds and
// BroadcastLowerThirdView. Used by the projector window, the switcher's program
// feed and every preview, so what the operator sees is exactly what goes out.
import { plainText, splitLanguages } from './songs.js';
import { bitmapNow, videoUrl } from './media.js';
import { ARTWORKS, artworkInfo, drawArtwork, drawWordShade } from './artwork.js';

export { ARTWORKS };

// ------------------------------------------------------------------ catalogue

/** Slide backgrounds, in the Mac app's order (SyntheticPatternType.backgrounds). */
export const BACKGROUNDS = [
  { id: 'celestialNebula', name: 'Celestial Nebula', mood: 'Worship' },
  { id: 'deepOceanWaves', name: 'Deep Ocean Waves', mood: 'Calm' },
  { id: 'goldenGlory', name: 'Golden Glory', mood: 'Praise' },
  { id: 'royalPurpleAura', name: 'Royal Purple Aura', mood: 'Intimate' },
  { id: 'heavenlyLight', name: 'Heavenly Light', mood: 'Worship' },
  { id: 'goldenBokeh', name: 'Golden Bokeh', mood: 'Celebration' },
  { id: 'aurora', name: 'Aurora', mood: 'Reflective' },
  { id: 'starryNight', name: 'Starry Night', mood: 'Christmas' },
  { id: 'morningMist', name: 'Morning Mist', mood: 'Prayer' },
  { id: 'sunriseCross', name: 'Sunrise Cross', mood: 'Easter' },
  { id: 'quietSlate', name: 'Quiet Slate', mood: 'Scripture' },
  { id: 'embers', name: 'Embers', mood: 'Pentecost' },
];

/** Older Windows background ids, kept so saved services still open. */
const LEGACY_BG = { ocean: 'deepOceanWaves', dawn: 'sunriseCross', ember: 'embers', slate: 'quietSlate' };

export function bgName(bg) {
  if (!bg) return 'Default';
  if (typeof bg === 'object' && bg.art) return artworkInfo(bg.art)?.title || 'Art';
  if (typeof bg === 'object' && bg.video) return 'Your video';
  if (typeof bg === 'object') return bg.image ? 'Your picture' : bg.color ? 'Solid colour' : 'Background';
  if (bg === 'black') return 'Black';
  return BACKGROUNDS.find((b) => b.id === (LEGACY_BG[bg] || bg))?.name || 'Background';
}

/** Fonts offered for slide text (Windows equivalents of the Mac picks). */
export const FONTS = [
  { id: '', name: 'System Rounded' },
  { id: 'Segoe UI Variable Display', name: 'Segoe UI' },
  { id: 'Georgia', name: 'Georgia' },
  { id: 'Cambria', name: 'Cambria' },
  { id: 'Sitka Heading', name: 'Sitka' },
  { id: 'Palatino Linotype', name: 'Palatino' },
  { id: 'Book Antiqua', name: 'Book Antiqua' },
  { id: 'Garamond', name: 'Garamond' },
  { id: 'Gill Sans MT', name: 'Gill Sans' },
  { id: 'Bahnschrift', name: 'Bahnschrift' },
  { id: 'Trebuchet MS', name: 'Trebuchet' },
  { id: 'Arial', name: 'Arial' },
  { id: 'Constantia', name: 'Constantia' },
  { id: 'Baskerville Old Face', name: 'Baskerville' },
  { id: 'Candara', name: 'Candara' },
  { id: 'Bodoni MT', name: 'Bodoni' },
];

/** Mac SlideTextStyle: font, size 0.5–2.5, bold, horizontal and vertical position. */
export const DEFAULT_STYLE = { font: '', scale: 1, bold: true, align: 'center', vertical: 'middle' };

/** Accept styles saved by older Windows builds ({ weight, upper, shadow, color }). */
export function normalizeStyle(s) {
  const out = { ...DEFAULT_STYLE };
  if (!s) return out;
  if (typeof s.font === 'string') out.font = s.font === 'Segoe UI Variable Display' && s.weight ? '' : s.font;
  if (Number.isFinite(Number(s.scale))) out.scale = Math.min(2.5, Math.max(0.5, Number(s.scale)));
  if (typeof s.bold === 'boolean') out.bold = s.bold;
  if (s.lead) out.lead = true; // the first line large, the rest small under it
  else if (s.weight != null) out.bold = Number(s.weight) >= 600;
  if (['left', 'center', 'right'].includes(s.align)) out.align = s.align;
  if (['top', 'middle', 'bottom'].includes(s.vertical)) out.vertical = s.vertical;
  return out;
}

const ROUNDED = '"AetherCast Rounded", "Segoe UI Variable Display", "Segoe UI", system-ui, sans-serif';
function fontStack(font) {
  return font ? `"${font}", ${ROUNDED}` : ROUNDED;
}

// Canvas text only uses a web font once it has loaded, so ask for it up front.
if (typeof document !== 'undefined' && document.fonts?.load) {
  for (const w of [400, 700]) document.fonts.load(`${w} 40px "AetherCast Rounded"`).catch(() => {});
}

// ------------------------------------------------------------------ helpers

const rgba = (r, g, b, a = 1) => `rgba(${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)},${a})`;

/** Deterministic 0..1 per particle (WorshipBackgrounds.rand), cached. */
const randCache = new Map();
const M64 = (1n << 64n) - 1n;
function rand(i, salt) {
  const k = i * 64 + salt;
  let v = randCache.get(k);
  if (v !== undefined) return v;
  let x = BigInt.asUintN(64, BigInt(i * 73856093) ^ BigInt(salt * 19349663));
  x ^= x >> 33n; x = (x * 0xff51afd7ed558ccdn) & M64;
  x ^= x >> 33n; x = (x * 0xc4ceb9fe1a85ec53n) & M64;
  x ^= x >> 33n;
  v = Number(x % 10000n) / 10000;
  randCache.set(k, v);
  return v;
}

function linear(ctx, w, h, stops, vertical = true) {
  const g = ctx.createLinearGradient(0, 0, vertical ? 0 : w, vertical ? h : 0);
  stops.forEach((c, i) => g.addColorStop(stops.length === 1 ? 0 : i / (stops.length - 1), c));
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, w, h);
}

function glow(ctx, x, y, r, color, colorClear) {
  if (r <= 0) return;
  const g = ctx.createRadialGradient(x, y, 0, x, y, r);
  g.addColorStop(0, color);
  g.addColorStop(1, colorClear);
  ctx.fillStyle = g;
  ctx.beginPath();
  ctx.arc(x, y, r, 0, Math.PI * 2);
  ctx.fill();
}

function vignette(ctx, w, h, strength = 0.55) {
  const g = ctx.createRadialGradient(w / 2, h / 2, Math.min(w, h) * 0.35, w / 2, h / 2, Math.max(w, h) * 0.75);
  g.addColorStop(0, 'rgba(0,0,0,0)');
  g.addColorStop(1, `rgba(0,0,0,${strength})`);
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, w, h);
}

/** Radial gradient with explicit stops between r0 and r1, filling the frame. */
function radial(ctx, w, h, cx, cy, r0, r1, stops) {
  const g = ctx.createRadialGradient(cx, cy, r0, cx, cy, r1);
  stops.forEach((c, i) => g.addColorStop(i / (stops.length - 1), c));
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, w, h);
}

const imageCache = new Map();
function cachedImage(src) {
  if (!imageCache.has(src)) {
    const img = new Image();
    img.src = src;
    imageCache.set(src, img);
  }
  return imageCache.get(src);
}

// ------------------------------------------------------------------ motion backgrounds

const PATTERNS = {
  // SyntheticGenerators.swift — radii were points on a ~640-wide frame.
  celestialNebula(ctx, w, h, t) {
    const k = w / 640;
    ctx.fillStyle = rgba(0.05, 0.06, 0.1);
    ctx.fillRect(0, 0, w, h);
    const cx1 = w * (0.5 + Math.sin(t * 0.3) * 0.25);
    const cy1 = h * (0.5 + Math.cos(t * 0.2) * 0.25);
    radial(ctx, w, h, cx1, cy1, 20 * k, 400 * k, [rgba(0.12, 0.25, 0.6, 0.7), rgba(0.12, 0.25, 0.6, 0)]);
    const cx2 = w * (0.5 - Math.cos(t * 0.35) * 0.2);
    const cy2 = h * (0.5 - Math.sin(t * 0.3) * 0.2);
    radial(ctx, w, h, cx2, cy2, 10 * k, 350 * k, [rgba(0.45, 0.15, 0.55, 0.5), rgba(0.45, 0.15, 0.55, 0)]);
  },
  deepOceanWaves(ctx, w, h, t) {
    ctx.fillStyle = rgba(0.03, 0.07, 0.12);
    ctx.fillRect(0, 0, w, h);
    const shift = Math.sin(t * 0.25) * 0.2;
    const g = ctx.createLinearGradient(w * (0.5 + shift), 0, w * (0.5 - shift), h);
    g.addColorStop(0, rgba(0.02, 0.25, 0.4, 0.6));
    g.addColorStop(0.5, rgba(0.04, 0.12, 0.25, 0.8));
    g.addColorStop(1, rgba(0.02, 0.05, 0.1));
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, w, h);
  },
  goldenGlory(ctx, w, h, t) {
    const k = w / 640;
    ctx.fillStyle = rgba(0.08, 0.06, 0.03);
    ctx.fillRect(0, 0, w, h);
    const p = Math.sin(t * 0.3) * 0.15;
    radial(ctx, w, h, w * (0.5 + p), h * (0.4 - p), 30 * k, 400 * k,
      [rgba(0.75, 0.55, 0.15, 0.6), rgba(0.4, 0.2, 0.05, 0.4), 'rgba(0,0,0,0)']);
  },
  royalPurpleAura(ctx, w, h, t) {
    const k = w / 640;
    ctx.fillStyle = rgba(0.06, 0.03, 0.09);
    ctx.fillRect(0, 0, w, h);
    const p = Math.cos(t * 0.25) * 0.15;
    radial(ctx, w, h, w * (0.5 - p), h * (0.5 + p), 20 * k, 360 * k,
      [rgba(0.45, 0.15, 0.6, 0.6), rgba(0.15, 0.05, 0.25, 0.4), 'rgba(0,0,0,0)']);
  },
  // WorshipBackgrounds.swift
  heavenlyLight(ctx, w, h, t) {
    linear(ctx, w, h, [rgba(0.22, 0.16, 0.08), rgba(0.05, 0.04, 0.03)]);
    const ox = w * 0.5;
    const oy = -h * 0.15;
    const length = Math.hypot(w, h) * 1.2;
    for (let i = 0; i < 14; i++) {
      const base = (i / 14) * Math.PI + Math.PI * 0.02;
      const angle = base + Math.sin(t * 0.08 + i) * 0.05;
      const spread = 0.035 + rand(i, 1) * 0.04;
      const alpha = 0.06 + 0.06 * (0.5 + 0.5 * Math.sin(t * 0.4 + i * 1.7));
      const g = ctx.createRadialGradient(ox, oy, 0, ox, oy, length * 0.75);
      g.addColorStop(0, rgba(1, 0.88, 0.6, Math.min(1, alpha * 2.2)));
      g.addColorStop(1, rgba(1, 0.88, 0.6, 0));
      ctx.fillStyle = g;
      ctx.beginPath();
      ctx.moveTo(ox, oy);
      ctx.lineTo(ox + Math.cos(angle - spread) * length, oy + Math.sin(angle - spread) * length);
      ctx.lineTo(ox + Math.cos(angle + spread) * length, oy + Math.sin(angle + spread) * length);
      ctx.closePath();
      ctx.fill();
    }
    glow(ctx, w * 0.5, 0, h * 0.6, rgba(1, 0.85, 0.55, 0.35), rgba(1, 0.85, 0.55, 0));
    vignette(ctx, w, h, 0.5);
  },
  goldenBokeh(ctx, w, h, t) {
    linear(ctx, w, h, [rgba(0.12, 0.07, 0.03), rgba(0.04, 0.02, 0.02)]);
    for (let i = 0; i < 34; i++) {
      const speed = 0.008 + rand(i, 2) * 0.012;
      const y = (1.15 - ((rand(i, 3) + t * speed) % 1.3)) * h;
      const x = (rand(i, 4) + Math.sin(t * 0.1 + i) * 0.02) * w;
      const r = h * (0.03 + rand(i, 5) * 0.08);
      const warm = rand(i, 6);
      const a = 0.18 + rand(i, 7) * 0.22;
      glow(ctx, x, y, r, rgba(1, 0.6 + warm * 0.3, 0.25 + warm * 0.2, a), rgba(1, 0.6 + warm * 0.3, 0.25 + warm * 0.2, 0));
    }
    vignette(ctx, w, h);
  },
  aurora(ctx, w, h, t) {
    linear(ctx, w, h, [rgba(0.02, 0.04, 0.1), rgba(0.01, 0.02, 0.05)]);
    const bands = [[[0.15, 0.85, 0.55], 0.38, 0], [[0.1, 0.6, 0.85], 0.5, 2.1], [[0.45, 0.3, 0.85], 0.3, 4.2]];
    for (const [c, yBase, phase] of bands) {
      ctx.beginPath();
      ctx.moveTo(0, h);
      for (let k = 0; k <= 48; k++) {
        const x = k / 48;
        const wave = Math.sin(x * 5 + t * 0.25 + phase) * 0.06 + Math.sin(x * 11 - t * 0.17 + phase) * 0.025;
        ctx.lineTo(x * w, (yBase + wave) * h);
      }
      ctx.lineTo(w, h);
      ctx.closePath();
      const g = ctx.createLinearGradient(0, h * (yBase - 0.08), 0, h * (yBase + 0.45));
      g.addColorStop(0, rgba(...c, 0.35));
      g.addColorStop(0.5, rgba(...c, 0.08));
      g.addColorStop(1, rgba(...c, 0));
      ctx.fillStyle = g;
      ctx.fill();
    }
    vignette(ctx, w, h, 0.45);
  },
  starryNight(ctx, w, h, t) {
    linear(ctx, w, h, [rgba(0.01, 0.02, 0.07), rgba(0.05, 0.08, 0.2)]);
    for (let i = 0; i < 180; i++) {
      const x = rand(i, 8) * w;
      const y = rand(i, 9) * h * 0.95;
      const twinkle = 0.35 + 0.65 * (0.5 + 0.5 * Math.sin(t * (0.6 + rand(i, 10) * 1.6) + i));
      const r = h * (0.0012 + rand(i, 11) * 0.0025);
      ctx.fillStyle = `rgba(255,255,255,${twinkle * (0.4 + rand(i, 12) * 0.6)})`;
      ctx.beginPath();
      ctx.arc(x, y, r, 0, Math.PI * 2);
      ctx.fill();
    }
    const pulse = 0.85 + 0.15 * Math.sin(t * 0.8);
    glow(ctx, w * 0.72, h * 0.22, h * 0.12 * pulse, rgba(0.85, 0.9, 1, 0.35), rgba(0.85, 0.9, 1, 0));
    glow(ctx, w * 0.72, h * 0.22, h * 0.025, 'rgba(255,255,255,1)', 'rgba(255,255,255,0)');
    vignette(ctx, w, h, 0.4);
  },
  morningMist(ctx, w, h, t) {
    linear(ctx, w, h, [rgba(0.32, 0.38, 0.46), rgba(0.12, 0.15, 0.2)]);
    for (let i = 0; i < 9; i++) {
      const speed = 0.004 + rand(i, 13) * 0.006;
      const x = (((rand(i, 14) + t * speed) % 1.4) - 0.2) * w;
      const y = (0.35 + rand(i, 15) * 0.6) * h;
      const r = h * (0.35 + rand(i, 16) * 0.35);
      ctx.save();
      ctx.translate(x, y);
      ctx.scale(1, 0.9 / 3.2);
      const g = ctx.createRadialGradient(0, 0, 0, 0, 0, r * 1.6);
      g.addColorStop(0, `rgba(255,255,255,${0.1 + rand(i, 17) * 0.08})`);
      g.addColorStop(1, 'rgba(255,255,255,0)');
      ctx.fillStyle = g;
      ctx.beginPath();
      ctx.arc(0, 0, r * 1.6, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }
    vignette(ctx, w, h, 0.45);
  },
  sunriseCross(ctx, w, h, t) {
    linear(ctx, w, h, [rgba(0.16, 0.1, 0.24), rgba(0.75, 0.38, 0.2), rgba(0.98, 0.72, 0.4)]);
    const sx = w * 0.5;
    const sy = h * 0.74;
    const pulse = 0.92 + 0.08 * Math.sin(t * 0.35);
    glow(ctx, sx, sy, h * 0.65 * pulse, rgba(1, 0.85, 0.55, 0.55), rgba(1, 0.85, 0.55, 0));
    glow(ctx, sx, sy, h * 0.12, rgba(1, 0.95, 0.8), rgba(1, 0.95, 0.8, 0));
    for (const [depth, shade] of [[0.7, 0.18], [0.8, 0.07]]) {
      ctx.beginPath();
      ctx.moveTo(0, h);
      for (let k = 0; k <= 40; k++) {
        const x = k / 40;
        const y = depth + Math.sin(x * 3.4 + depth * 10) * 0.035 + Math.sin(x * 9 + depth) * 0.012;
        ctx.lineTo(x * w, y * h);
      }
      ctx.lineTo(w, h);
      ctx.closePath();
      ctx.fillStyle = rgba(shade, shade * 0.7, shade * 0.9);
      ctx.fill();
    }
    const ch = h * 0.26;
    const cw = ch * 0.07;
    const bx = w * 0.5;
    const by = h * 0.79;
    ctx.fillStyle = 'rgba(0,0,0,0.92)';
    ctx.fillRect(bx - cw / 2, by - ch, cw, ch);
    ctx.fillRect(bx - ch * 0.3, by - ch * 0.76, ch * 0.6, cw);
    vignette(ctx, w, h, 0.35);
  },
  quietSlate(ctx, w, h, t) {
    linear(ctx, w, h, [rgba(0.13, 0.15, 0.18), rgba(0.06, 0.07, 0.09)]);
    glow(ctx, w * (0.5 + Math.sin(t * 0.05) * 0.25), h * (0.35 + Math.cos(t * 0.04) * 0.1), w * 0.6,
      rgba(0.45, 0.52, 0.62, 0.18), rgba(0.45, 0.52, 0.62, 0));
    vignette(ctx, w, h, 0.4);
  },
  embers(ctx, w, h, t) {
    linear(ctx, w, h, [rgba(0.06, 0.01, 0.01), rgba(0.28, 0.05, 0.02)]);
    glow(ctx, w * 0.5, h * 1.1, h * 0.9, rgba(0.95, 0.35, 0.08, 0.35 + 0.08 * Math.sin(t * 0.9)), rgba(0.95, 0.35, 0.08, 0));
    for (let i = 0; i < 70; i++) {
      const speed = 0.02 + rand(i, 18) * 0.05;
      const progress = (rand(i, 19) + t * speed) % 1;
      const x = (rand(i, 20) + Math.sin(t * 0.6 + i) * 0.015) * w;
      const y = (1.05 - progress * 1.15) * h;
      const r = h * (0.002 + rand(i, 21) * 0.005);
      const fade = Math.sin(progress * Math.PI);
      const g = 0.55 + rand(i, 22) * 0.3;
      glow(ctx, x, y, r * 4, rgba(1, g, 0.15, 0.8 * fade), rgba(1, g, 0.15, 0));
    }
    vignette(ctx, w, h, 0.5);
  },
};

/** Draw `bg` (a background id, { image }, { color } or 'black') filling the w×h area. t = seconds. */
export function drawBackground(ctx, w, h, bg, t, mirror = false, live = false) {
  if (bg && typeof bg === 'object' && bg.art) {
    drawArtwork(ctx, w, h, bg, t, mirror);
    return;
  }
  if (bg && typeof bg === 'object' && bg.video) {
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, w, h);
    const el = videoFrame(bg.video, live ? 'loop' : 'still');
    if (el) drawCover(ctx, el, 0, 0, w, h, el.videoWidth, el.videoHeight);
    return;
  }
  ctx.save();
  if (bg && typeof bg === 'object') {
    ctx.fillStyle = bg.color || '#000';
    ctx.fillRect(0, 0, w, h);
    if (bg.image) {
      const img = cachedImage(bg.image);
      if (img.complete && img.naturalWidth) drawCover(ctx, img, 0, 0, w, h, img.naturalWidth, img.naturalHeight);
    }
    ctx.restore();
    return;
  }
  if (bg === 'black') {
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, w, h);
    ctx.restore();
    return;
  }
  const draw = PATTERNS[LEGACY_BG[bg] || bg] || PATTERNS.celestialNebula;
  draw(ctx, w, h, t);
  ctx.restore();
}

/** Mac digitalCountdown generator: a 5-minute ring and "SERVICE BEGINS". */
export function drawServiceCountdown(ctx, w, h, remainingMs, title = 'SERVICE BEGINS') {
  ctx.save();
  linear(ctx, w, h, [rgba(0.04, 0.05, 0.09), rgba(0.02, 0.02, 0.04)]);
  const d = Math.min(w, h) * 0.62;
  const lw = Math.max(3, d * 0.045);
  const cx = w / 2;
  const cy = h / 2;
  const frac = Math.max(0, Math.min(1, remainingMs / 300000));
  ctx.lineCap = 'round';
  ctx.lineWidth = lw;
  ctx.strokeStyle = 'rgba(255,255,255,0.08)';
  ctx.beginPath();
  ctx.arc(cx, cy, d / 2, 0, Math.PI * 2);
  ctx.stroke();
  const g = ctx.createLinearGradient(cx - d / 2, cy - d / 2, cx + d / 2, cy + d / 2);
  g.addColorStop(0, rgba(0.95, 0.7, 0.25));
  g.addColorStop(1, rgba(0.85, 0.35, 0.15));
  ctx.strokeStyle = g;
  ctx.beginPath();
  ctx.arc(cx, cy, d / 2, -Math.PI / 2, -Math.PI / 2 + frac * Math.PI * 2);
  ctx.stroke();
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = 'rgba(255,255,255,0.65)';
  ctx.font = `600 ${Math.round(d * 0.06)}px ${fontStack('')}`;
  ctx.letterSpacing = `${Math.round(d * 0.012)}px`;
  ctx.fillText(title, cx, cy - d * 0.16);
  ctx.letterSpacing = '0px';
  ctx.fillStyle = '#fff';
  ctx.font = `700 ${Math.round(d * 0.2)}px ${fontStack('')}`;
  ctx.fillText(formatDuration(Math.max(0, remainingMs)), cx, cy + d * 0.04);
  ctx.restore();
}

// ------------------------------------------------------------------ media

/** Draw an image/video frame covering the box (like CSS object-fit: cover). */
export function drawCover(ctx, src, x, y, w, h, sw, sh) {
  if (!sw || !sh) return;
  const scale = Math.max(w / sw, h / sh);
  const cw = w / scale;
  const ch = h / scale;
  ctx.drawImage(src, (sw - cw) / 2, (sh - ch) / 2, cw, ch, x, y, w, h);
}

/** Draw a frame letterboxed inside the box (object-fit: contain). */
export function drawContain(ctx, src, x, y, w, h, sw, sh) {
  if (!sw || !sh) return;
  const scale = Math.min(w / sw, h / sh);
  const dw = sw * scale;
  const dh = sh * scale;
  ctx.drawImage(src, x + (w - dw) / 2, y + (h - dh) / 2, dw, dh);
}

/** Imported slide image (PDF / PowerPoint page), letterboxed on black. Returns true if drawn. */
// ------------------------------------------------------------------ videos

// Slide videos ("feature" items, Mac .feature): play once with sound from when the slide
// went live, then hold the last frame. Video backgrounds (Mac .video) loop, muted.
// Still in thumbnails and Preview: a frame from near the start.
const videos = new Map(); // `${mode}:${name}` -> { el, used, since }
let videoAudio = null;
/** The main window routes a live slide video's sound through the mixer; other windows stay muted. */
export function setSlideVideoAudio(fn) { videoAudio = fn; }

function videoFor(name, mode) {
  const key = `${mode}:${name}`;
  let v = videos.get(key);
  if (!v) {
    const el = document.createElement('video');
    el.crossOrigin = 'anonymous';
    el.playsInline = true;
    el.preload = 'auto';
    el.loop = mode === 'loop';
    el.muted = mode !== 'live' || !videoAudio;
    v = { el, used: 0, since: null, mode };
    videos.set(key, v);
    videoUrl(name).then((url) => {
      if (!url) return;
      el.src = url;
      if (mode === 'still') el.addEventListener('loadedmetadata', () => { el.currentTime = Math.min(0.5, (el.duration || 1) / 3); }, { once: true });
    }).catch(() => {});
    if (mode === 'live' && videoAudio) videoAudio(el, name);
  }
  v.used = performance.now();
  return v;
}

if (typeof window !== 'undefined') {
  // Videos nobody has drawn for a moment stop playing.
  setInterval(() => {
    const now = performance.now();
    for (const v of videos.values()) {
      if (now - v.used > 400 && !v.el.paused) {
        v.el.pause();
        v.since = null;
      }
    }
  }, 250);
}

/** The frame to draw for a stored video, or null while it loads. `since` (ms) = live from then. */
function videoFrame(name, mode, since) {
  const v = videoFor(name, mode);
  const el = v.el;
  if (mode === 'live' && v.since !== since && el.readyState >= 1) {
    // Every window starts it from the moment it went live, so they stay together.
    v.since = since;
    const at = Math.max(0, (Date.now() - since) / 1000);
    el.currentTime = Number.isFinite(el.duration) ? Math.min(at, Math.max(0, el.duration - 0.05)) : at;
    if (!Number.isFinite(el.duration) || at < el.duration) el.play().catch(() => {});
  } else if (mode === 'loop' && el.paused && el.readyState >= 2) {
    el.play().catch(() => {});
  }
  return el.readyState >= 2 && el.videoWidth ? el : null;
}

/** True when a slide fills the screen itself (imported page or video): no dimming. */
export function isFullBleed(slide) {
  return Boolean(slide?.media || slide?.video);
}

export function drawSlideMedia(ctx, w, h, slide, alpha = 1, since) {
  if (slide?.video) {
    if (alpha <= 0) return true;
    const el = videoFrame(slide.video, since != null ? 'live' : 'still', since);
    ctx.save();
    ctx.globalAlpha *= alpha;
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, w, h);
    if (el) drawContain(ctx, el, 0, 0, w, h, el.videoWidth, el.videoHeight);
    ctx.restore();
    return true;
  }
  const img = slide?.media ? bitmapNow(slide.media) : null;
  if (!img || alpha <= 0) return false;
  ctx.save();
  ctx.globalAlpha *= alpha;
  ctx.fillStyle = '#000';
  ctx.fillRect(0, 0, w, h);
  drawContain(ctx, img, 0, 0, w, h, img.width, img.height);
  ctx.restore();
  return true;
}

// ------------------------------------------------------------------ text

function wrap(ctx, text, maxW) {
  const out = [];
  for (const para of String(text).split('\n')) {
    const words = para.split(/\s+/).filter(Boolean);
    let line = '';
    for (const word of words) {
      const test = line ? `${line} ${word}` : word;
      if (ctx.measureText(test).width > maxW && line) {
        out.push(line);
        line = word;
      } else line = test;
    }
    out.push(line);
  }
  return out;
}

/**
 * Largest size ≤ maxPx (down to minPx) at which `text` fits maxW×maxH.
 * Like SwiftUI's minimumScaleFactor: start at the design size and only shrink when needed.
 */
export function fitText(ctx, text, maxW, maxH, fontFor, maxPx, minPx, lineGap = 0) {
  let size = Math.max(6, maxPx);
  for (let i = 0; i < 24; i++) {
    ctx.font = fontFor(size);
    const lines = wrap(ctx, text, maxW);
    const lineH = size * 1.2 + lineGap;
    if (lines.length * lineH <= maxH || size <= minPx) return { size, lines, lineH };
    size = Math.max(minPx, size * 0.92);
  }
  ctx.font = fontFor(minPx);
  return { size: minPx, lines: wrap(ctx, text, maxW), lineH: minPx * 1.2 + lineGap };
}

/**
 * SlideCanvas: vignette, then header / body / footer text.
 * slide: { text, header, footer, countdown } · style: DEFAULT_STYLE shape.
 * opts.since: when a countdown slide went live (ms, Date.now() clock).
 */
export function drawSlideText(ctx, w, h, slide, style = DEFAULT_STYLE, alpha = 1, opts = {}) {
  if (!slide || alpha <= 0) return;
  const st = normalizeStyle(style);
  const left = countdownLeft(slide, opts.since);
  const countdown = left != null;
  const { first: body, second } = splitLanguages(slide.text);
  if (!body && !slide.header && !slide.footer && !countdown) return;
  const stack = fontStack(st.font);
  const small = Math.min(st.scale, 1.6);
  const padX = w * 0.07;
  // Beside art, the words keep to their own side.
  const side = opts.art && st.align !== 'center' ? w * 0.24 : 0;
  const boxW = w - padX * 2 - side;
  const x = st.align === 'left' ? padX : st.align === 'right' ? w - padX : w / 2;
  const position = countdown ? 'middle' : st.vertical;
  ctx.save();
  ctx.globalAlpha *= alpha;
  ctx.textAlign = st.align;
  ctx.textBaseline = 'alphabetic';

  // Header: uppercase, tracked, 75% white, at the top.
  let top = 0;
  if (slide.header) {
    const size = h * 0.045 * small;
    ctx.font = `700 ${size}px ${stack}`;
    ctx.letterSpacing = '2px';
    ctx.fillStyle = 'rgba(255,255,255,0.75)';
    const lines = wrap(ctx, String(slide.header).toUpperCase(), boxW);
    let y = h * 0.04;
    for (const line of lines) {
      y += size * 1.2;
      ctx.fillText(line, x, y - size * 0.25);
    }
    ctx.letterSpacing = '0px';
    top = y + h * 0.02;
  }
  // Footer: 70% white, at the bottom.
  let bottom = h;
  if (slide.footer) {
    const size = h * 0.032 * small;
    ctx.font = `400 ${size}px ${stack}`;
    ctx.fillStyle = 'rgba(255,255,255,0.7)';
    const lines = wrap(ctx, slide.footer, boxW);
    let y = h - h * 0.03 - (lines.length - 1) * size * 1.2;
    bottom = y - size - h * 0.02;
    for (const line of lines) {
      ctx.fillText(line, x, y - size * 0.2);
      y += size * 1.2;
    }
  }

  // Countdown clock sits above the words.
  if (countdown) {
    const size = h * 0.24 * Math.min(st.scale, 1.4);
    ctx.font = `700 ${size}px ${stack}`;
    ctx.fillStyle = '#fff';
    ctx.textBaseline = 'middle';
    ctx.shadowColor = 'rgba(0,0,0,0.9)';
    ctx.shadowBlur = h * 0.012;
    ctx.shadowOffsetY = h * 0.004;
    ctx.fillText(formatDuration(left), x, h * 0.42);
    ctx.textBaseline = 'alphabetic';
    top = Math.max(top, h * 0.62);
  }

  // A headline with small words under it (templates).
  const lines = String(body || '').split('\n').filter((l) => l.trim());
  const lead = st.lead && !second && !countdown;
  if (body && lead) {
    const areaTop = Math.max(top, h * 0.07);
    const areaBottom = Math.min(bottom, h * 0.93);
    const area = Math.max(10, areaBottom - areaTop);
    const rest = lines.slice(1).join('\n');
    const headFont = (s) => `${st.bold ? 700 : 400} ${s}px ${stack}`;
    const restFont = (s) => `400 ${s}px ${stack}`;
    const big = h * 0.145 * st.scale;
    const little = h * 0.075 * st.scale; // near the size of a verse, to be read from the back
    const head = fitText(ctx, lines[0] || '', boxW, area * (rest ? 0.6 : 1), headFont, big, big * 0.4);
    const gap = rest ? h * 0.03 : 0;
    const under = rest ? fitText(ctx, rest, boxW, area - head.lines.length * head.lineH - gap, restFont, little, little * 0.5, h * 0.008) : { lines: [], lineH: 0 };
    const total = head.lines.length * head.lineH + gap + under.lines.length * under.lineH;
    let y = position === 'top' ? areaTop : position === 'bottom' ? areaBottom - total : areaTop + (area - total) / 2;
    ctx.shadowColor = 'rgba(0,0,0,0.9)';
    ctx.shadowBlur = h * 0.024;
    ctx.shadowOffsetY = h * 0.004;
    ctx.textBaseline = 'middle';
    ctx.fillStyle = '#fff';
    ctx.font = headFont(head.size);
    for (const line of head.lines) { ctx.fillText(line, x, y + head.lineH / 2); y += head.lineH; }
    y += gap;
    ctx.fillStyle = 'rgba(255,255,255,0.9)';
    ctx.font = restFont(under.size || little);
    for (const line of under.lines) { ctx.fillText(line, x, y + under.lineH / 2); y += under.lineH; }
  } else if (body) { // Body: bold, white, soft shadow.
    const padTop = position === 'top' && !slide.header ? h * 0.07 : 0;
    const padBottom = position === 'bottom' && !slide.footer ? h * 0.07 : 0;
    const areaTop = top + padTop;
    const areaBottom = bottom - padBottom;
    const maxPx = h * 0.085 * st.scale;
    // The second language: smaller, in italics, under the first.
    const area = Math.max(10, areaBottom - areaTop);
    const gap = second ? h * 0.02 : 0;
    const maxTwo = maxPx * 0.62;
    const fontTwo = (s) => `italic 400 ${s}px ${stack}`;
    const two = second ? fitText(ctx, second, boxW, area * 0.42, fontTwo, maxTwo, maxTwo * 0.4, h * 0.008) : { lines: [], lineH: 0 };
    const twoH = two.lines.length * two.lineH + gap;
    const fit = fitText(ctx, body, boxW, Math.max(10, area - twoH), (s) => `${st.bold ? 700 : 400} ${s}px ${stack}`,
      maxPx, maxPx * Math.min(0.4, 0.4 / st.scale), h * 0.012);
    ctx.font = `${st.bold ? 700 : 400} ${fit.size}px ${stack}`;
    ctx.fillStyle = '#fff';
    ctx.shadowColor = 'rgba(0,0,0,0.9)';
    ctx.shadowBlur = h * 0.024;
    ctx.shadowOffsetY = h * 0.004;
    ctx.textBaseline = 'middle';
    const total = fit.lines.length * fit.lineH + twoH;
    let y0;
    if (position === 'top') y0 = areaTop;
    else if (position === 'bottom') y0 = areaBottom - total;
    else y0 = areaTop + (areaBottom - areaTop - total) / 2;
    let y = y0 + fit.lineH / 2;
    for (const line of fit.lines) {
      ctx.fillText(line, x, y);
      y += fit.lineH;
    }
    if (second) {
      ctx.font = fontTwo(two.size);
      ctx.fillStyle = 'rgba(255,255,255,0.86)';
      y += gap - fit.lineH / 2 + two.lineH / 2;
      for (const line of two.lines) {
        ctx.fillText(line, x, y);
        y += two.lineH;
      }
    }
  }
  ctx.restore();
}

/**
 * Milliseconds left on a countdown slide, or null for any other slide. Counts from when it
 * went live, or to a time of day (`countdownTo`, minutes after midnight).
 */
export function countdownLeft(slide, since, now = Date.now()) {
  if (slide?.countdownTo != null) {
    const at = new Date(now);
    at.setHours(0, slide.countdownTo, 0, 0);
    // More than an hour past means tomorrow's: Saturday evening counts to Sunday morning.
    if (now - at > 3600000) at.setDate(at.getDate() + 1);
    return Math.max(0, Math.ceil((at - now) / 1000) * 1000);
  }
  const total = Number(slide?.countdown) * 1000;
  if (!(total > 0)) return null;
  return Math.max(0, since ? total - (now - since) : total);
}

/** The radial vignette the Mac draws under slide words (not on imported pages). */
export function drawLegibility(ctx, w, h) {
  const g = ctx.createRadialGradient(w / 2, h / 2, w * 0.1, w / 2, h / 2, Math.max(w, h) * 0.75);
  g.addColorStop(0, 'rgba(0,0,0,0)');
  g.addColorStop(1, 'rgba(0,0,0,0.6)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, w, h);
}

/** One complete slide: background, vignette, media, words. */
export function drawSlide(ctx, w, h, slide, { bg, style, t = 0, showText = true, alpha = 1, since } = {}) {
  const back = slide?.bg ?? bg;
  const st = normalizeStyle(slide?.style ?? style);
  const art = !!(back && typeof back === 'object' && back.art);
  // The art sits on the right. Words on the right swap sides with it.
  drawBackground(ctx, w, h, back, t, art && st.align === 'right', since != null);
  const hasMedia = drawSlideMedia(ctx, w, h, slide, alpha, since);
  const words = showText && (slide?.text || slide?.header || slide?.footer);
  if (art) {
    // Art is dimmed only behind the words.
    if (words && !hasMedia) drawWordShade(ctx, w, h, st.align);
  } else if (!hasMedia) drawLegibility(ctx, w, h);
  if (showText && (!hasMedia || slide?.text)) drawSlideText(ctx, w, h, slide, st, alpha, { since, art });
}

// ------------------------------------------------------------------ lower third

export const DEFAULT_LOWER_THIRD = { position: 'left', size: 'medium', showsReference: true, opacity: 0.85 };
const LT_SIZE = { small: 0.8, medium: 1, large: 1.25 };

/** What the lower third says for the live slide (FusionEngine.updateLowerThirdFormatted). */
export function lowerThirdContent(pres) {
  const s = pres?.slide && { ...pres.slide, text: plainText(pres.slide.text) };
  if (!s || !s.text.trim()) return null;
  const kind = s.type || '';
  if (kind === 'song') return { kind, badge: s.label || '', title: s.text, subtitle: pres.itemTitle || '' };
  if (kind === 'scripture') return { kind, badge: s.label || s.ref || '', title: s.text, subtitle: s.footer || 'Holy Bible' };
  return { kind, badge: s.header || pres.itemTitle || '', title: s.text, subtitle: s.header ? pres.itemTitle || '' : '' };
}

/** BroadcastLowerThirdView: accent bar, badge pill, bold words, subtitle, dark card. */
export function drawLowerThird(ctx, w, h0, pres, alpha = 1, bottomOffset = 0) {
  const lt = lowerThirdContent(pres);
  if (!lt || alpha <= 0) return;
  const st = { ...DEFAULT_LOWER_THIRD, ...(pres.lowerThird || {}) };
  const scale = LT_SIZE[st.size] || 1;
  const h = h0 * scale;
  const centered = st.position === 'centre' || st.position === 'center';
  const isScripture = lt.kind === 'scripture';
  const isSong = lt.kind === 'song';
  const maxW = w * (centered ? 0.82 : 0.76);
  const padX = h * 0.026;
  const padY = h * 0.018;
  const bar = Math.max(3.5, h * 0.009);
  const sans = '"Segoe UI Variable Display", "Segoe UI", system-ui, sans-serif';

  ctx.save();
  ctx.globalAlpha *= alpha;
  const textW = maxW - bar - padX * 2;
  // Measure
  const titleSize = h * 0.04;
  const fit = fitText(ctx, lt.title.replace(/\n/g, ' '), textW, titleSize * 1.2 * 3 + h * 0.012, (s) => `700 ${s}px ${sans}`, titleSize, titleSize * 0.65, h * 0.006);
  const lines = fit.lines.slice(0, 3);
  const badgeH = st.showsReference && lt.badge ? h * 0.024 + h * 0.01 + 2 : 0;
  const subH = st.showsReference && lt.subtitle ? h * 0.022 * 1.25 : 0;
  const gap = h * 0.007;
  const contentH = (badgeH ? badgeH + gap : 0) + lines.length * fit.lineH + (subH ? gap + subH : 0);
  const boxH = contentH + padY * 2;
  ctx.font = `700 ${fit.size}px ${sans}`;
  const widest = Math.max(...lines.map((l) => ctx.measureText(l).width), 0);
  let need = widest;
  if (badgeH) {
    ctx.font = `600 ${h * 0.024}px ${sans}`;
    need = Math.max(need, ctx.measureText(lt.badge.toUpperCase()).width + h * 0.03 + h * 0.03);
  }
  if (subH) {
    ctx.font = `500 ${h * 0.022}px ${sans}`;
    need = Math.max(need, ctx.measureText(lt.subtitle).width + 6);
  }
  const boxW = Math.min(maxW, need + bar + padX * 2);
  const bx = centered ? (w - boxW) / 2 : w * 0.045;
  const by = h0 - h0 * 0.065 - boxH - bottomOffset;
  const r = Math.max(6, h * 0.012);

  // Card
  ctx.shadowColor = 'rgba(0,0,0,0.6)';
  ctx.shadowBlur = h * 0.05;
  ctx.shadowOffsetY = h * 0.008;
  const bgG = ctx.createLinearGradient(bx, 0, bx + boxW, 0);
  bgG.addColorStop(0, rgba(0.05, 0.06, 0.08, st.opacity));
  bgG.addColorStop(1, rgba(0.03, 0.035, 0.05, st.opacity * 0.92));
  ctx.fillStyle = bgG;
  roundRect(ctx, bx, by, boxW, boxH, r);
  ctx.fill();
  ctx.shadowColor = 'transparent';
  ctx.strokeStyle = 'rgba(255,255,255,0.12)';
  ctx.lineWidth = 1;
  ctx.stroke();
  ctx.save();
  roundRect(ctx, bx, by, boxW, boxH, r);
  ctx.clip();
  // Accent bar
  const accent = ctx.createLinearGradient(0, by, 0, by + boxH);
  const [a1, a2] = isScripture ? [[1, 0.82, 0.38], [0.9, 0.58, 0.12]] : isSong ? [[0.35, 0.78, 1], [0.15, 0.45, 0.95]] : [[0.85, 0.45, 0.95], [0.55, 0.2, 0.85]];
  accent.addColorStop(0, rgba(...a1));
  accent.addColorStop(1, rgba(...a2));
  ctx.fillStyle = accent;
  roundRect(ctx, bx, by, bar, boxH, 2);
  ctx.fill();
  ctx.restore();

  const cx = centered ? bx + bar + (boxW - bar) / 2 : bx + bar + padX;
  ctx.textAlign = centered ? 'center' : 'left';
  ctx.textBaseline = 'middle';
  let y = by + padY;
  if (badgeH) {
    ctx.font = `600 ${h * 0.024}px ${sans}`;
    ctx.letterSpacing = `${h * 0.0015}px`;
    const label = lt.badge.toUpperCase();
    const pw = ctx.measureText(label).width + h * 0.03;
    const px = centered ? cx - pw / 2 : cx;
    const fillC = isScripture ? rgba(0.85, 0.55, 0.15, 0.35) : isSong ? rgba(0.15, 0.45, 0.9, 0.35) : 'rgba(255,255,255,0.05)';
    const strokeC = isScripture ? rgba(1, 0.78, 0.35, 0.5) : isSong ? rgba(0.4, 0.75, 1, 0.5) : 'rgba(255,255,255,0.15)';
    ctx.fillStyle = fillC;
    roundRect(ctx, px, y, pw, badgeH, badgeH / 2);
    ctx.fill();
    ctx.strokeStyle = strokeC;
    ctx.lineWidth = 0.8;
    ctx.stroke();
    ctx.fillStyle = isScripture ? rgba(1, 0.88, 0.55) : isSong ? rgba(0.7, 0.9, 1) : '#fff';
    ctx.textAlign = 'left';
    ctx.fillText(label, px + h * 0.015, y + badgeH / 2);
    ctx.letterSpacing = '0px';
    ctx.textAlign = centered ? 'center' : 'left';
    y += badgeH + gap;
  }
  ctx.font = `700 ${fit.size}px ${sans}`;
  ctx.fillStyle = '#fff';
  ctx.shadowColor = 'rgba(0,0,0,0.9)';
  ctx.shadowBlur = h * 0.016;
  ctx.shadowOffsetY = h * 0.002;
  for (const line of lines) {
    ctx.fillText(line, cx, y + fit.lineH / 2);
    y += fit.lineH;
  }
  ctx.shadowColor = 'transparent';
  if (subH) {
    y += gap;
    ctx.font = `500 ${h * 0.022}px ${sans}`;
    const sw = ctx.measureText(lt.subtitle).width + 6;
    const sx = centered ? cx - sw / 2 : cx;
    ctx.fillStyle = 'rgba(255,255,255,0.4)';
    ctx.beginPath();
    ctx.arc(sx + 1.5, y + subH / 2, 1.5, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = 'rgba(255,255,255,0.7)';
    ctx.textAlign = 'left';
    ctx.fillText(lt.subtitle, sx + 6, y + subH / 2);
  }
  ctx.restore();
}

export function roundRect(ctx, x, y, w, h, r) {
  r = Math.min(r, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

// ------------------------------------------------------------------ projector

/** Logo slide (Show Logo): the church name or picture centred on the background. */
export function drawLogoSlide(ctx, w, h, pres, t) {
  drawBackground(ctx, w, h, pres.bg, t);
  const logo = pres.logo || {};
  if (logo.image) {
    const img = cachedImage(logo.image);
    if (img.naturalWidth) {
      const bh = h * 0.35;
      const bw = Math.min(w * 0.6, (img.naturalWidth / img.naturalHeight) * bh);
      drawContain(ctx, img, (w - bw) / 2, (h - bh) / 2, bw, bh, img.naturalWidth, img.naturalHeight);
      return;
    }
  }
  ctx.save();
  ctx.fillStyle = '#fff';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.font = `700 ${h * 0.09}px ${fontStack('')}`;
  ctx.shadowColor = 'rgba(0,0,0,0.8)';
  ctx.shadowBlur = h * 0.02;
  ctx.fillText(logo.text || 'Welcome', w / 2, h / 2);
  ctx.restore();
}

/**
 * Projector frame, honouring blackout, logo, hidden text and "Send Slides To".
 * dest: 'foh' (projector) or 'stream' (switcher Slides input).
 */
export function drawProjector(ctx, w, h, pres, t, textAlpha = 1, slideOverride, dest = 'foh') {
  const showsHere = dest === 'foh' ? pres.mode !== 'stream' : pres.mode !== 'foh';
  if (pres.black || !showsHere) {
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, w, h);
    return;
  }
  if (pres.logoOn) {
    drawLogoSlide(ctx, w, h, pres, t);
    return;
  }
  const slide = slideOverride ?? pres.slide;
  if (!slide) {
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, w, h);
    return;
  }
  drawSlide(ctx, w, h, slide, { bg: pres.bg, style: pres.style, t, showText: !pres.clear, alpha: textAlpha, since: pres.since });
}

// ------------------------------------------------------------------ time

export function formatClock(date = new Date()) {
  return date.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
}

export function formatDuration(ms) {
  const neg = ms < 0;
  const s = Math.floor(Math.abs(ms) / 1000);
  const hh = Math.floor(s / 3600);
  const mm = Math.floor((s % 3600) / 60);
  const ss = s % 60;
  const body = hh ? `${hh}:${String(mm).padStart(2, '0')}:${String(ss).padStart(2, '0')}` : `${mm}:${String(ss).padStart(2, '0')}`;
  return (neg ? '-' : '') + body;
}

/** Remaining (count-down) or elapsed (count-up) ms of the shared stage timer. */
export function timerValue(timer, now = Date.now()) {
  if (!timer) return 0;
  const elapsed = timer.accumulated + (timer.running ? now - timer.startedAt : 0);
  return timer.countDown ? timer.durationMs - elapsed : elapsed;
}
