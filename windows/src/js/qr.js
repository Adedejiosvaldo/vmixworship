// The QR code graphic: a link people scan from their seats or at home.
// Matches the Mac's Graphic.qr (Models/Graphic.swift).
import { invoke } from './bridge.js';

export const QR_POSITIONS = [
  ['bottomRight', 'Bottom right'], ['bottomLeft', 'Bottom left'], ['topRight', 'Top right'], ['topLeft', 'Top left'], ['center', 'Centre'],
];

const cache = new Map(); // link -> canvas, null while it's being made, or an error message

/** Makes the code for `link` ahead of time. Rejects when it's too long. */
export async function makeQr(link) {
  const text = link.trim();
  if (cache.get(text) instanceof HTMLCanvasElement) return;
  cache.set(text, null);
  try {
    const { size, squares } = await invoke('qr_matrix', { text });
    const c = document.createElement('canvas');
    c.width = size;
    c.height = size;
    const g = c.getContext('2d');
    g.fillStyle = '#000';
    for (let i = 0; i < squares.length; i++) if (squares[i] === '1') g.fillRect(i % size, Math.floor(i / size), 1, 1);
    cache.set(text, c);
  } catch (e) {
    cache.set(text, String(e.message || e));
    throw e;
  }
}

/** Where the white card goes. `size` is the code's width as a share of the frame. */
export function qrCard(o, w, h, bottomInset = 0) {
  const mx = w * 0.04;
  const my = h * 0.06;
  const bottom = Math.min(h - my, h - bottomInset - h * 0.02);
  // The card is 1.2 codes tall, or 1.4 with words; a big one shrinks to fit the frame.
  const side = Math.min(w * Math.min(0.4, Math.max(0.08, o.size || 0.16)), (bottom - my) / (o.caption ? 1.4 : 1.2));
  const pad = side * 0.1; // four squares of quiet zone on a small code, so phones can find it
  const words = o.caption ? side * 0.2 : 0;
  const cw = side + pad * 2;
  const ch = side + pad * 2 + words;
  const pos = o.position || 'bottomRight';
  const x = pos === 'center' ? (w - cw) / 2 : pos.endsWith('Left') ? mx : w - mx - cw;
  const y = pos === 'center' ? (h - ch) / 2 : pos.startsWith('top') ? my : bottom - ch;
  return { x, y, w: cw, h: ch, side, pad, words };
}

export function drawQr(ctx, w, h, o, alpha, bottomInset) {
  const text = (o.link || '').trim();
  if (!text) return;
  if (!cache.has(text)) makeQr(text).catch(() => {});
  const code = cache.get(text);
  if (!(code instanceof HTMLCanvasElement)) return;
  const r = qrCard(o, w, h, bottomInset);
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.fillStyle = '#fff';
  ctx.beginPath();
  ctx.roundRect(r.x, r.y, r.w, r.h, r.side * 0.04);
  ctx.fill();
  ctx.imageSmoothingEnabled = false; // sharp squares at any size
  ctx.drawImage(code, Math.round(r.x + r.pad), Math.round(r.y + r.pad), Math.round(r.side), Math.round(r.side));
  if (o.caption) {
    let px = r.side * 0.12;
    const font = () => { ctx.font = `600 ${px}px "Segoe UI", system-ui, sans-serif`; };
    font();
    const tw = ctx.measureText(o.caption).width;
    if (tw > r.side) { px *= r.side / tw; font(); }
    ctx.fillStyle = '#000';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(o.caption, r.x + r.w / 2, r.y + r.pad + r.side + r.words * 0.65);
  }
  ctx.restore();
}
