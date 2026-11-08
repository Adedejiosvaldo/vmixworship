// Shared drawing for slides, motion backgrounds and lower thirds.
import { bitmapNow } from './media.js';
// Used by the projector window, the switcher's program feed and the previews,
// so what the operator sees is exactly what goes out.

export const BACKGROUNDS = [
  { id: 'aurora', name: 'Aurora' },
  { id: 'ocean', name: 'Deep Ocean' },
  { id: 'dawn', name: 'Dawn' },
  { id: 'ember', name: 'Ember' },
  { id: 'slate', name: 'Slate' },
  { id: 'black', name: 'Black' },
];

export const FONTS = [
  'Segoe UI Variable Display', 'Segoe UI', 'Bahnschrift', 'Georgia', 'Cambria', 'Arial', 'Trebuchet MS',
];

export const DEFAULT_STYLE = {
  font: 'Segoe UI Variable Display',
  weight: 600,
  scale: 1,
  color: '#ffffff',
  upper: false,
  shadow: true,
  align: 'center',
};

function glow(ctx, x, y, r, color) {
  const g = ctx.createRadialGradient(x, y, 0, x, y, r);
  g.addColorStop(0, color);
  g.addColorStop(1, 'rgba(0,0,0,0)');
  ctx.fillStyle = g;
  ctx.fillRect(x - r, y - r, r * 2, r * 2);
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

/** Draw `bg` (a background id, or { image: dataUrl }) filling the w×h area. t = seconds. */
export function drawBackground(ctx, w, h, bg, t) {
  ctx.save();
  if (bg && typeof bg === 'object' && bg.image) {
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, w, h);
    const img = cachedImage(bg.image);
    if (img.complete && img.naturalWidth) drawCover(ctx, img, 0, 0, w, h, img.naturalWidth, img.naturalHeight);
    ctx.restore();
    return;
  }
  const s = Math.max(w, h);
  switch (bg) {
    case 'ocean': {
      const g = ctx.createLinearGradient(0, 0, 0, h);
      g.addColorStop(0, '#031a2b'); g.addColorStop(1, '#042f3a');
      ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
      ctx.globalCompositeOperation = 'lighter';
      for (let i = 0; i < 4; i++) {
        const x = w * (0.5 + 0.45 * Math.sin(t * 0.07 + i * 1.7));
        const y = h * (0.2 + 0.18 * i + 0.05 * Math.cos(t * 0.11 + i));
        glow(ctx, x, y, s * 0.42, `rgba(20,${120 + i * 20},${150 + i * 15},0.16)`);
      }
      break;
    }
    case 'dawn': {
      const g = ctx.createLinearGradient(0, 0, 0, h);
      g.addColorStop(0, '#1b1530'); g.addColorStop(0.6, '#5a2b3c'); g.addColorStop(1, '#c46a3a');
      ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
      ctx.globalCompositeOperation = 'lighter';
      glow(ctx, w * (0.5 + 0.08 * Math.sin(t * 0.05)), h * 1.02, s * 0.6, 'rgba(255,170,90,0.35)');
      glow(ctx, w * (0.2 + 0.1 * Math.cos(t * 0.04)), h * 0.3, s * 0.35, 'rgba(160,90,200,0.12)');
      break;
    }
    case 'ember': {
      ctx.fillStyle = '#120806'; ctx.fillRect(0, 0, w, h);
      ctx.globalCompositeOperation = 'lighter';
      for (let i = 0; i < 5; i++) {
        const x = w * (0.5 + 0.48 * Math.sin(t * 0.05 * (1 + i * 0.2) + i * 2.1));
        const y = h * (0.5 + 0.45 * Math.cos(t * 0.04 * (1 + i * 0.15) + i));
        glow(ctx, x, y, s * 0.35, i % 2 ? 'rgba(220,90,30,0.16)' : 'rgba(255,170,60,0.11)');
      }
      break;
    }
    case 'slate': {
      const g = ctx.createLinearGradient(0, 0, w, h);
      g.addColorStop(0, '#2a2d34'); g.addColorStop(1, '#15171b');
      ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
      break;
    }
    case 'black':
      ctx.fillStyle = '#000'; ctx.fillRect(0, 0, w, h);
      break;
    case 'aurora':
    default: {
      ctx.fillStyle = '#070a18'; ctx.fillRect(0, 0, w, h);
      ctx.globalCompositeOperation = 'lighter';
      const colors = ['rgba(60,90,220,0.20)', 'rgba(130,60,200,0.16)', 'rgba(20,170,170,0.13)', 'rgba(70,40,160,0.18)'];
      colors.forEach((c, i) => {
        const x = w * (0.5 + 0.42 * Math.sin(t * 0.06 + i * 1.6));
        const y = h * (0.5 + 0.38 * Math.cos(t * 0.05 + i * 2.3));
        glow(ctx, x, y, s * 0.5, c);
      });
    }
  }
  ctx.restore();
}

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

function wrap(ctx, text, maxW) {
  const out = [];
  for (const para of text.split('\n')) {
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

/** Largest font size (px) at which `text` fits in maxW×maxH. Returns { size, lines }. */
export function fitText(ctx, text, maxW, maxH, family, weight, maxPx, minPx = 10) {
  // Prefer keeping each written line on one line (lyrics read better that way),
  // as long as that doesn't make the text much smaller.
  const rows = text.split('\n');
  ctx.font = `${weight} 100px "${family}", "Segoe UI", system-ui, sans-serif`;
  const widest = Math.max(...rows.map((r) => ctx.measureText(r).width), 1);
  const noWrap = Math.floor(Math.min(maxPx, (maxW / widest) * 100, maxH / (rows.length * 1.22)));
  if (noWrap >= maxPx * 0.62) return { size: noWrap, lines: rows };

  let lo = minPx;
  let hi = maxPx;
  let best = { size: minPx, lines: [] };
  for (let i = 0; i < 14 && lo <= hi; i++) {
    const mid = Math.floor((lo + hi) / 2);
    ctx.font = `${weight} ${mid}px "${family}", "Segoe UI", system-ui, sans-serif`;
    const lines = wrap(ctx, text, maxW);
    const fits = lines.length * mid * 1.22 <= maxH && lines.every((l) => ctx.measureText(l).width <= maxW);
    if (fits) {
      best = { size: mid, lines };
      lo = mid + 1;
    } else hi = mid - 1;
  }
  if (!best.lines.length) {
    ctx.font = `${weight} ${minPx}px "${family}", "Segoe UI", system-ui, sans-serif`;
    best.lines = wrap(ctx, text, maxW);
  }
  return best;
}

function applyCase(text, style) {
  return style.upper ? text.toUpperCase() : text;
}

/** Imported slide image (PDF / PowerPoint page), letterboxed on black. Returns true if drawn. */
export function drawSlideMedia(ctx, w, h, slide, alpha = 1) {
  const img = slide?.media ? bitmapNow(slide.media) : null;
  if (!img || alpha <= 0) return false;
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.fillStyle = '#000';
  ctx.fillRect(0, 0, w, h);
  drawContain(ctx, img, 0, 0, w, h, img.width, img.height);
  ctx.restore();
  return true;
}

/** Full-screen slide text (projector + "Slides" switcher input). */
export function drawSlideText(ctx, w, h, slide, style = DEFAULT_STYLE, alpha = 1) {
  if (!slide || !slide.text || alpha <= 0) return;
  const st = { ...DEFAULT_STYLE, ...style };
  const pad = w * 0.07;
  const refH = slide.ref ? h * 0.07 : 0;
  const boxW = w - pad * 2;
  const boxH = h - pad * 1.3 - refH;
  const fit = fitText(ctx, applyCase(slide.text, st), boxW, boxH, st.font, st.weight, h * 0.105 * st.scale, h * 0.025);
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.font = `${st.weight} ${fit.size}px "${st.font}", "Segoe UI", system-ui, sans-serif`;
  ctx.fillStyle = st.color;
  ctx.textBaseline = 'middle';
  ctx.textAlign = st.align;
  if (st.shadow) {
    ctx.shadowColor = 'rgba(0,0,0,0.75)';
    ctx.shadowBlur = fit.size * 0.25;
    ctx.shadowOffsetY = fit.size * 0.05;
  }
  const lineH = fit.size * 1.22;
  const total = fit.lines.length * lineH;
  const x = st.align === 'left' ? pad : st.align === 'right' ? w - pad : w / 2;
  let y = (h - refH) / 2 - total / 2 + lineH / 2;
  for (const line of fit.lines) {
    ctx.fillText(line, x, y);
    y += lineH;
  }
  if (slide.ref) {
    ctx.font = `600 ${Math.round(h * 0.04)}px "${st.font}", "Segoe UI", system-ui, sans-serif`;
    ctx.fillStyle = 'rgba(255,255,255,0.75)';
    ctx.fillText(slide.ref, x, h - pad * 0.65 - refH / 2);
  }
  ctx.restore();
}

/** Broadcast lower third for lyrics/scripture over camera shots. */
export function drawLowerThird(ctx, w, h, slide, style = DEFAULT_STYLE, alpha = 1, bottomOffset = 0) {
  if (!slide || !slide.text || alpha <= 0) return;
  const st = { ...DEFAULT_STYLE, ...style };
  const bandH = h * 0.24;
  const y0 = h - bandH - h * 0.05 - bottomOffset;
  const x0 = w * 0.06;
  const bw = w * 0.88;
  ctx.save();
  ctx.globalAlpha = alpha;
  const g = ctx.createLinearGradient(0, y0, 0, y0 + bandH);
  g.addColorStop(0, 'rgba(8,10,16,0.82)');
  g.addColorStop(1, 'rgba(8,10,16,0.92)');
  ctx.fillStyle = g;
  roundRect(ctx, x0, y0, bw, bandH, h * 0.012);
  ctx.fill();
  ctx.fillStyle = '#f2b54a';
  ctx.fillRect(x0, y0, h * 0.006, bandH);
  const padX = w * 0.03;
  const refH = slide.ref ? h * 0.045 : 0;
  const text = applyCase(slide.text.replace(/\n/g, ' \n'), st);
  const fit = fitText(ctx, text, bw - padX * 2, bandH - h * 0.04 - refH, st.font, st.weight, h * 0.05, h * 0.018);
  ctx.font = `${st.weight} ${fit.size}px "${st.font}", "Segoe UI", system-ui, sans-serif`;
  ctx.fillStyle = '#fff';
  ctx.textBaseline = 'middle';
  ctx.textAlign = 'center';
  const lineH = fit.size * 1.22;
  let y = y0 + refH + (bandH - refH) / 2 - (fit.lines.length * lineH) / 2 + lineH / 2;
  for (const line of fit.lines) {
    ctx.fillText(line, w / 2, y);
    y += lineH;
  }
  if (slide.ref) {
    ctx.font = `700 ${Math.round(h * 0.026)}px "Segoe UI", system-ui, sans-serif`;
    ctx.fillStyle = '#f2b54a';
    ctx.textAlign = 'left';
    ctx.fillText(slide.ref.toUpperCase(), x0 + padX, y0 + h * 0.032);
  }
  ctx.restore();
}

export function roundRect(ctx, x, y, w, h, r) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

/** Projector frame: background + slide text, honouring clear/black/mode. */
export function drawProjector(ctx, w, h, pres, t, textAlpha = 1, slideOverride) {
  if (pres.black) {
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, w, h);
    return;
  }
  drawBackground(ctx, w, h, pres.bg, t);
  if (pres.clear || pres.mode === 'stream') return;
  const slide = slideOverride ?? pres.slide;
  drawSlideMedia(ctx, w, h, slide, textAlpha);
  if (!slide?.media || slide.text) drawSlideText(ctx, w, h, slide, pres.style, textAlpha);
}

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
