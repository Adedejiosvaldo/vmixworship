// Name straps and pictures over Program (the Mac's Graphic.swift): any number, each with
// its own place and size, and able to take itself off after a few seconds.
import { uid } from './songs.js';

export const PLACES = [
  ['bottomLeft', 'Bottom left'], ['bottom', 'Bottom'], ['bottomRight', 'Bottom right'],
  ['left', 'Left'], ['center', 'Centre'], ['right', 'Right'],
  ['topLeft', 'Top left'], ['top', 'Top'], ['topRight', 'Top right'],
];

export const isGraphic = (o) => o.kind === 'strap' || o.kind === 'picture';
export const graphicName = (o) => (o.kind === 'strap' ? o.title || 'Name Strap' : o.name);

export function newStrap() {
  return { id: `gfx-${uid()}`, kind: 'strap', name: 'Name Strap', on: false, title: '', subtitle: '', position: 'bottomLeft', size: 1, opacity: 1, autoOff: 8 };
}

export function newPicture(name, image) {
  return { id: `gfx-${uid()}`, kind: 'picture', name, on: false, image, position: 'topRight', size: 0.12, opacity: 0.9, autoOff: 0 };
}

/** The box's top-left corner: 4% in from the sides and 6% from the top and bottom, above a ticker. */
export function placeGraphic(position, bw, bh, w, h, bottomInset = 0) {
  const p = String(position || 'bottomLeft').toLowerCase();
  const mx = w * 0.04;
  const my = h * 0.06;
  const x = p.endsWith('left') ? mx : p.endsWith('right') ? w - mx - bw : (w - bw) / 2;
  const y = p.startsWith('top') ? my : p.startsWith('bottom') ? Math.min(h - my, h - bottomInset - h * 0.02) - bh : (h - bh) / 2;
  return { x, y };
}

const pictures = new Map();
function pictureFor(src) {
  let img = pictures.get(src);
  if (!img) {
    img = new Image();
    img.src = src;
    pictures.set(src, img);
  }
  return img.naturalWidth ? img : null;
}

export function drawGraphic(ctx, w, frameH, o, alpha, bottomInset = 0) {
  ctx.save();
  ctx.globalAlpha = alpha * (o.opacity ?? 1);
  if (o.kind === 'picture') {
    const img = pictureFor(o.image);
    if (img) {
      const bw = w * o.size;
      const bh = (bw * img.naturalHeight) / img.naturalWidth;
      const at = placeGraphic(o.position, bw, bh, w, frameH, bottomInset);
      ctx.drawImage(img, at.x, at.y, bw, bh);
    }
    ctx.restore();
    return;
  }
  const font = (weight, px) => `${weight} ${px}px "Segoe UI", system-ui, sans-serif`;
  let h = frameH * o.size;
  const widest = (size) => {
    ctx.font = font(700, size * 0.048);
    const a = ctx.measureText(o.title || '').width;
    ctx.font = font(500, size * 0.03);
    return Math.max(a, ctx.measureText(o.subtitle || '').width) + size * 0.064;
  };
  // A long name gets smaller rather than running off the frame.
  const room = w * 0.92;
  if (widest(h) > room) h *= room / widest(h);
  const bar = Math.max(2, h * 0.008);
  const bw = widest(h);
  const bh = h * 0.036 + h * 0.058 + (o.subtitle ? h * 0.006 + h * 0.036 : 0);
  const { x, y } = placeGraphic(o.position, bw, bh, w, frameH, bottomInset);
  ctx.beginPath();
  ctx.roundRect(x, y, bw, bh, h * 0.006);
  ctx.clip();
  ctx.fillStyle = 'rgba(0,0,0,0.82)';
  ctx.fillRect(x, y, bw, bh);
  ctx.fillStyle = 'rgb(201,161,89)';
  ctx.fillRect(x, y, bar, bh);
  ctx.textAlign = 'left';
  ctx.textBaseline = 'middle';
  const tx = x + bar + h * 0.028;
  ctx.fillStyle = '#fff';
  ctx.font = font(700, h * 0.048);
  ctx.fillText(o.title || '', tx, y + h * 0.018 + h * 0.029);
  if (o.subtitle) {
    ctx.fillStyle = 'rgba(255,255,255,0.75)';
    ctx.font = font(500, h * 0.03);
    ctx.fillText(o.subtitle, tx, y + h * 0.018 + h * 0.058 + h * 0.006 + h * 0.018);
  }
  ctx.restore();
}

/** Live captions: up to two lines, over the stream and recording. */
export function drawCaption(ctx, w, h, text, top, bottomInset = 0) {
  const size = h * 0.042;
  ctx.save();
  ctx.font = `600 ${size}px "Segoe UI", system-ui, sans-serif`;
  const lines = text.split('\n');
  const bw = Math.max(...lines.map((l) => ctx.measureText(l).width)) + h * 0.05;
  const bh = lines.length * size * 1.25 + h * 0.024;
  const y = top ? h * 0.05 : h - Math.max(h * 0.05, bottomInset + h * 0.02) - bh;
  ctx.fillStyle = 'rgba(0,0,0,0.78)';
  ctx.beginPath();
  ctx.roundRect((w - bw) / 2, y, bw, bh, h * 0.008);
  ctx.fill();
  ctx.fillStyle = '#fff';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  lines.forEach((l, i) => ctx.fillText(l, w / 2, y + h * 0.012 + size * 1.25 * (i + 0.5)));
  ctx.restore();
}
