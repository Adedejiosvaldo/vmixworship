// Signature artwork backgrounds — a Canvas 2D port of the Mac app's ArtworkBackgrounds.
// The seed decides every detail, so the same seed draws the same picture on Mac and
// Windows, and "Draw a New One" gives a picture nobody else has.
// Everything is drawn in units of the picture's height, so thumbnails, the projector
// and a 4K recording all match.

export const ARTWORKS = [
  { id: 'mendedGold', title: 'Mended in Gold', palettes: ['Black', 'Celadon', 'Oxblood'], font: 'Constantia', align: 'left' },
  { id: 'stainedLight', title: 'Stained Light', palettes: ['Jewel', 'Dawn', 'Sea'], font: 'Palatino Linotype', align: 'left' },
  { id: 'veil', title: 'The Veil', palettes: ['Purple', 'Scarlet', 'Blue'], font: 'Baskerville Old Face', align: 'left' },
  { id: 'livingWater', title: 'Living Water', palettes: ['Teal', 'Deep Blue', 'Moss'], font: 'Candara', align: 'left' },
  { id: 'oliveGrove', title: 'Olive Grove', palettes: ['Clay', 'Olive', 'Dusk'], font: 'Garamond', align: 'left' },
  { id: 'indigoCloth', title: 'Indigo Cloth', palettes: ['Indigo', 'Madder', 'Walnut'], font: 'Gill Sans MT', align: 'center' },
  { id: 'heavens', title: 'The Heavens', palettes: ['Midnight', 'Bronze', 'Emerald'], font: 'Bodoni MT', align: 'left' },
  { id: 'harvest', title: 'Harvest', palettes: ['Amber', 'Rose', 'Moonlight'], font: 'Cambria', align: 'center', vertical: 'top' },
];

export const artworkInfo = (id) => ARTWORKS.find((a) => a.id === id);

/** A background value for this design: { art, seed, palette }. */
export function artwork(id, seed = 1, palette = 0) {
  return { art: id, seed, palette };
}

/** The same design and colours, drawn differently. */
export function newVersion(art) {
  return { ...art, seed: 1000 + Math.floor(Math.random() * 999000) };
}

/** The font and text position made for this design (Mac Design.textStyle). */
export function artworkStyle(id) {
  const a = artworkInfo(id);
  if (!a) return null;
  return { font: a.font, align: a.align || 'center', vertical: a.vertical || 'middle' };
}

// ------------------------------------------------------------------ helpers

const M64 = (1n << 64n) - 1n;
const randCache = new Map();
/** The same 0…1 value every time for this seed, index and purpose (bit-exact with the Mac). */
function rand0(seed, i, salt) {
  const k = `${seed}|${i}|${salt}`;
  let v = randCache.get(k);
  if (v !== undefined) return v;
  let x = (BigInt.asUintN(64, BigInt(seed)) * 0x9E3779B97F4A7C15n) & M64;
  x ^= (BigInt.asUintN(64, BigInt(i)) * 0xBF58476D1CE4E5B9n) & M64;
  x ^= (BigInt.asUintN(64, BigInt(salt)) * 0x94D049BB133111EBn) & M64;
  x ^= x >> 30n; x = (x * 0xBF58476D1CE4E5B9n) & M64;
  x ^= x >> 27n; x = (x * 0x94D049BB133111EBn) & M64;
  x ^= x >> 31n;
  v = Number(x % 1000000n) / 1000000;
  if (randCache.size > 400000) randCache.clear();
  randCache.set(k, v);
  return v;
}

const hex = (n) => [(n >> 16) & 255, (n >> 8) & 255, n & 255];
const css = (c, a = 1) => `rgba(${Math.round(c[0])},${Math.round(c[1])},${Math.round(c[2])},${Math.max(0, Math.min(1, a))})`;
const mix = (a, b, amount) => { const x = hex(a), y = hex(b); return x.map((v, i) => v * (1 - amount) + y[i] * amount); };
const WHITE = [255, 255, 255], BLACK = [0, 0, 0];

function smooth(points, closed, path = new Path2D()) {
  if (points.length <= 2) return path;
  const mid = (a, b) => [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
  if (closed) {
    const s = mid(points[points.length - 1], points[0]);
    path.moveTo(s[0], s[1]);
    for (let i = 0; i < points.length; i++) {
      const m = mid(points[i], points[(i + 1) % points.length]);
      path.quadraticCurveTo(points[i][0], points[i][1], m[0], m[1]);
    }
    path.closePath();
  } else {
    path.moveTo(points[0][0], points[0][1]);
    for (let i = 1; i < points.length - 1; i++) {
      const m = mid(points[i], points[i + 1]);
      path.quadraticCurveTo(points[i][0], points[i][1], m[0], m[1]);
    }
    const last = points[points.length - 1];
    path.lineTo(last[0], last[1]);
  }
  return path;
}

function poly(points, path = new Path2D()) {
  points.forEach((p, i) => (i ? path.lineTo(p[0], p[1]) : path.moveTo(p[0], p[1])));
  path.closePath();
  return path;
}

function ellipse(path, x, y, rx, ry) {
  path.moveTo(x + rx, y);
  path.ellipse(x, y, Math.max(0, rx), Math.max(0, ry), 0, 0, Math.PI * 2);
}

/** Small reusable canvases, for layers drawn once and composited. */
const scratch = [];
function layer(n, w, h) {
  let c = scratch[n];
  if (!c) c = scratch[n] = typeof OffscreenCanvas !== 'undefined' ? new OffscreenCanvas(w, h) : Object.assign(document.createElement('canvas'), { width: w, height: h });
  if (c.width !== w || c.height !== h) { c.width = w; c.height = h; }
  const x = c.getContext('2d');
  x.setTransform(1, 0, 0, 1, 0, 0);
  x.globalAlpha = 1;
  x.globalCompositeOperation = 'source-over';
  x.filter = 'none';
  x.clearRect(0, 0, w, h);
  return [c, x];
}

/** Work that doesn't change with time, kept per picture and size. */
const cache = new Map();
function cached(key, make) {
  let v = cache.get(key);
  if (!v) {
    v = make();
    cache.set(key, v);
    if (cache.size > 24) cache.delete(cache.keys().next().value);
  }
  return v;
}

// ------------------------------------------------------------------ painter

class Painter {
  constructor(ctx, w, h, art, t) {
    this.c = ctx; this.w = w; this.h = h; this.t = t;
    this.seed = art.seed ?? 1; this.palette = art.palette ?? 0; this.design = art.art;
    this.wide = w / Math.max(1, h);
    this.key = `${this.design}|${this.seed}|${this.palette}|${Math.round(w)}x${Math.round(h)}`;
  }
  rand(i, salt, lo, hi) {
    const v = rand0(this.seed, i, salt);
    return lo === undefined ? v : lo + v * (hi - lo);
  }
  pick(options) { return options[Math.min(Math.max(0, this.palette), options.length - 1)]; }
  P(x, y) { return [x * this.h, y * this.h]; }
  /** Fill the frame with a gradient between unit points. */
  fill(colors, from = [0.5, 0], to = [0.5, 1]) {
    const { c, w, h } = this;
    const g = c.createLinearGradient(from[0] * w, from[1] * h, to[0] * w, to[1] * h);
    colors.forEach((col, i) => g.addColorStop(colors.length === 1 ? 0 : i / (colors.length - 1), Array.isArray(col) ? css(col) : css(hex(col))));
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
  }
  glow(p, radius, color, alpha, ctx = this.c) {
    const r = radius * this.h;
    if (r <= 0 || alpha <= 0) return;
    const col = Array.isArray(color) ? color : hex(color);
    const g = ctx.createRadialGradient(p[0], p[1], 0, p[0], p[1], r);
    g.addColorStop(0, css(col, alpha));
    g.addColorStop(0.5, css(col, alpha * 0.35));
    g.addColorStop(1, css(col, 0));
    ctx.fillStyle = g;
    ctx.beginPath();
    ctx.arc(p[0], p[1], r, 0, Math.PI * 2);
    ctx.fill();
  }
  addLeaf(path, base, angle, length, width) {
    const l = length * this.h, wd = width * this.h;
    const dx = Math.cos(angle), dy = Math.sin(angle);
    const tip = [base[0] + dx * l, base[1] + dy * l];
    const m = [base[0] + dx * l * 0.5, base[1] + dy * l * 0.5];
    path.moveTo(base[0], base[1]);
    path.quadraticCurveTo(m[0] - dy * wd, m[1] + dx * wd, tip[0], tip[1]);
    path.quadraticCurveTo(m[0] + dy * wd, m[1] - dx * wd, base[0], base[1]);
  }

  draw() {
    const f = this[this.design];
    if (typeof f === 'function') f.call(this);
    else { this.c.fillStyle = '#000'; this.c.fillRect(0, 0, this.w, this.h); }
  }

  // Mended in Gold — "we have this treasure in jars of clay"
  mendedGold() {
    const { c, h, w, wide, t } = this;
    const glaze = this.pick([[0x23252B, 0x08090B, 0x59606E], [0x1F3A34, 0x0A1613, 0x5FA08E], [0x3A1216, 0x130507, 0xA04545]]);
    const geo = cached(this.key, () => {
      // Pottery breaks one crack at a time, and each new crack stops at an older one.
      const shards = [[this.P(-0.1, -0.1), this.P(wide + 0.1, -0.1), this.P(wide + 0.1, 1.1), this.P(-0.1, 1.1)]];
      const cracks = [];
      const area = (pl) => {
        let sum = 0;
        for (let i = 0; i < pl.length; i++) { const a = pl[i], b = pl[(i + 1) % pl.length]; sum += a[0] * b[1] - b[0] * a[1]; }
        return Math.abs(sum) / 2 / (h * h);
      };
      for (let n = 0; n < 9; n++) {
        // Pieces on the right count for more, so the words stay clear.
        const weight = (pl) => {
          const middle = pl.reduce((s, p) => s + p[0], 0) / pl.length / h / wide;
          return area(pl) * (0.25 + Math.max(0, middle) * 1.6);
        };
        let target = 0;
        for (let i = 1; i < shards.length; i++) if (weight(shards[i]) > weight(shards[target])) target = i;
        const pl = shards[target];
        let longest = 0, axis = 0;
        for (const a of pl) for (const b of pl) {
          const d = Math.hypot(b[0] - a[0], b[1] - a[1]);
          if (d > longest) { longest = d; axis = Math.atan2(b[1] - a[1], b[0] - a[0]); }
        }
        let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
        for (const p of pl) { minX = Math.min(minX, p[0]); maxX = Math.max(maxX, p[0]); minY = Math.min(minY, p[1]); maxY = Math.max(maxY, p[1]); }
        const middle = [(minX + maxX) / 2 + Math.cos(axis) * longest * this.rand(n, 1, -0.12, 0.12),
          (minY + maxY) / 2 + Math.sin(axis) * longest * this.rand(n, 1, -0.12, 0.12)];
        const turn = axis + Math.PI / 2 + this.rand(n, 2, -0.5, 0.5);
        let ahead = null, behind = null;
        for (let k = 0; k < pl.length; k++) {
          const a = pl[k], b = pl[(k + 1) % pl.length];
          const ex = b[0] - a[0], ey = b[1] - a[1];
          const cross = Math.cos(turn) * ey - Math.sin(turn) * ex;
          if (Math.abs(cross) <= 0.0001) continue;
          const at = ((a[0] - middle[0]) * ey - (a[1] - middle[1]) * ex) / cross;
          const f = ((a[0] - middle[0]) * Math.sin(turn) - (a[1] - middle[1]) * Math.cos(turn)) / cross;
          if (!(f >= 0 && f < 1)) continue;
          if (at > 0 && at < (ahead?.at ?? Infinity)) ahead = { side: k, at };
          if (at <= 0 && at > (behind?.at ?? -Infinity)) behind = { side: k, at };
        }
        if (!behind || !ahead || behind.side === ahead.side) continue;
        const first = behind.side, second = ahead.side;
        const from = [middle[0] + Math.cos(turn) * behind.at, middle[1] + Math.sin(turn) * behind.at];
        const to = [middle[0] + Math.cos(turn) * ahead.at, middle[1] + Math.sin(turn) * ahead.at];
        // A long, slow bow with small knocks in it.
        const steps = 14, dx = to[0] - from[0], dy = to[1] - from[1];
        const bow = this.rand(n, 3, -0.07, 0.07);
        const crack = [];
        for (let k = 0; k <= steps; k++) {
          const f = k / steps;
          const knock = k === 0 || k === steps ? 0 : this.rand(n * 40 + k, 4, -0.012, 0.012);
          const off = Math.sin(f * Math.PI) * bow + knock;
          crack.push([from[0] + dx * f - dy * off, from[1] + dy * f + dx * off]);
        }
        cracks.push({ points: crack, width: Math.max(0.0030, 0.0078 - n * 0.0006) });
        const lo = Math.min(first, second), hi = Math.max(first, second);
        const path = first < second ? crack : [...crack].reverse();
        shards[target] = [...pl.slice(0, lo + 1), ...path, ...pl.slice(hi + 1)];
        shards.push([...pl.slice(lo + 1, hi + 1), ...[...path].reverse()]);
      }
      // Gold laid by hand is never one width, so each seam is a shape rather than a line.
      const gold = new Path2D();
      cracks.forEach((cr, n) => {
        const left = [], right = [], pts = cr.points;
        for (let k = 0; k < pts.length; k++) {
          const a = pts[Math.max(0, k - 1)], b = pts[Math.min(pts.length - 1, k + 1)];
          const len = Math.max(0.001, Math.hypot(b[0] - a[0], b[1] - a[1]));
          const pool = k === 0 || k === pts.length - 1 ? 1.5 : 1.0;
          const wd = cr.width * h * this.rand(n * 40 + k, 8, 0.45, 1.15) * pool;
          const nx = -(b[1] - a[1]) / len * wd, ny = (b[0] - a[0]) / len * wd;
          left.push([pts[k][0] + nx, pts[k][1] + ny]);
          right.push([pts[k][0] - nx, pts[k][1] - ny]);
        }
        poly([...left, ...right.reverse()], gold);
      });
      const ridges = cracks.map((cr) => {
        const p = new Path2D();
        cr.points.forEach((q, i) => (i ? p.lineTo(q[0] - 0.0010 * h, q[1] - 0.0014 * h) : p.moveTo(q[0] - 0.0010 * h, q[1] - 0.0014 * h)));
        return { path: p, width: cr.width };
      });
      return { shards, gold, ridges };
    });

    this.fill([glaze[0], glaze[1]], [1, 0], [0, 1]);
    // Each piece of the pot catches the light slightly differently.
    geo.shards.forEach((shard, i) => {
      let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
      for (const p of shard) { minX = Math.min(minX, p[0]); maxX = Math.max(maxX, p[0]); minY = Math.min(minY, p[1]); maxY = Math.max(maxY, p[1]); }
      const g = c.createLinearGradient(maxX, minY, minX, maxY);
      g.addColorStop(0, css(hex(glaze[2]), 0.05 + this.rand(i, 6) * 0.20));
      g.addColorStop(1, css(hex(glaze[2]), 0.01));
      c.fillStyle = g;
      c.fill(poly(shard));
    });
    this.glow(this.P(wide * 0.85, 0.1), 0.9, 0xE9B44C, 0.10);

    c.save();
    c.translate(0.003 * h, 0.004 * h);
    c.fillStyle = 'rgba(0,0,0,0.55)';
    c.fill(geo.gold);
    c.restore();
    // A slow gleam travels across the gold.
    const gleam = ((t * 0.035) % 1.6) - 0.3;
    const shine = (dim, bright) => {
      const at = [gleam - 0.18, gleam, gleam + 0.18].map((v) => Math.min(1, Math.max(0, v)));
      const g = c.createLinearGradient(0, 0, w, h);
      g.addColorStop(at[0], css(hex(dim))); g.addColorStop(at[1], css(hex(bright))); g.addColorStop(at[2], css(hex(dim)));
      return g;
    };
    c.fillStyle = shine(0xB98233, 0xF3CE7C);
    c.fill(geo.gold);
    c.strokeStyle = shine(0x7A5019, 0xC99745);
    c.lineWidth = 0.0012 * h;
    c.stroke(geo.gold);
    c.strokeStyle = shine(0xE2B562, 0xFFF3CE);
    c.lineCap = 'round'; c.lineJoin = 'round';
    for (const r of geo.ridges) { c.lineWidth = r.width * 0.28 * h; c.stroke(r.path); }
  }

  // Stained Light
  stainedLight() {
    const { c, h, w, wide, t } = this;
    this.fill([0x2E2925, 0x3A332D, 0x1A1715], [0, 0], [1, 1]);
    const course = 1 / 5.5;
    for (let row = 0; row < 6; row++) {
      for (let block = -1; block < 5; block++) {
        const key = row * 9 + block + 1;
        const x = (block + (row % 2 === 0 ? 0.5 : 0)) * 0.52 + this.rand(key, 1, -0.05, 0.05);
        const next = (block + 1 + (row % 2 === 0 ? 0.5 : 0)) * 0.52 + this.rand(key + 1, 1, -0.05, 0.05);
        c.fillStyle = css(hex(0x8A7A69), this.rand(key, 2, 0.02, 0.11));
        c.beginPath();
        c.roundRect((x + 0.003) * h, (row * course + 0.003) * h, Math.max(0, (next - x - 0.006) * h), (course - 0.006) * h, 0.006 * h);
        c.fill();
      }
    }
    const glass = this.pick([
      [0xE0202E, 0x2F62F0, 0xF2AE1C, 0x14A56F, 0x9238E0, 0x1FBFD2],
      [0xF28482, 0xF6BD60, 0xE56B6F, 0xC9627F, 0xF7A072, 0xA07AD6],
      [0x0A8FD6, 0x00B8B0, 0x48CAE4, 0x3A86C8, 0x7FD1AE, 0x5B8DEF],
    ]);
    const cloud = 0.86 + 0.14 * Math.sin(t * 0.13) * Math.sin(t * 0.07 + 1);
    const lean = this.rand(0, 4, 0.30, 0.42);

    // Light from three tall windows, slanting across the stone, blurred together.
    const lightLayer = cached(`${this.key}|light`, () => {
      const cv = typeof OffscreenCanvas !== 'undefined' ? new OffscreenCanvas(Math.ceil(w), Math.ceil(h)) : Object.assign(document.createElement('canvas'), { width: Math.ceil(w), height: Math.ceil(h) });
      const lc = cv.getContext('2d');
      for (let win = 0; win < 3; win++) {
        const middle = wide * 0.62 + win * 0.31, width = 0.225;
        const top = win === 1 ? 0.03 : 0.10, bottom = 0.93;
        const cast = (u, v) => this.P(middle + (u - 0.5) * width - (v - 0.5) * lean, top + v * (bottom - top) + (u - 0.5) * 0.05);
        const arch = 0.24;
        const opening = new Path2D();
        let p = cast(0, 1); opening.moveTo(p[0], p[1]);
        p = cast(0, arch); opening.lineTo(p[0], p[1]);
        let q = cast(0.04, arch * 0.35); p = cast(0.5, 0); opening.quadraticCurveTo(q[0], q[1], p[0], p[1]);
        q = cast(0.96, arch * 0.35); p = cast(1, arch); opening.quadraticCurveTo(q[0], q[1], p[0], p[1]);
        p = cast(1, 1); opening.lineTo(p[0], p[1]);
        opening.closePath();
        lc.save();
        lc.clip(opening);
        const rows = 9, columns = 3;
        const corner = (col, row) => {
          const inside = col > 0 && col < columns;
          const key = win * 1000 + row * 10 + col;
          return cast(col / columns + (inside ? this.rand(key, 5, -0.12, 0.12) : 0),
            row / rows + (row > 0 && row < rows ? this.rand(key, 6, -0.034, 0.034) : 0));
        };
        for (let row = 0; row < rows; row++) {
          for (let col = 0; col < columns; col++) {
            const key = win * 1000 + row * 10 + col;
            const color = hex(glass[Math.floor(this.rand(key, 7) * 5.999)]);
            const strength = (0.50 + this.rand(key, 8) * 0.38) * (1 - row / rows * 0.45);
            const four = [corner(col, row), corner(col + 1, row), corner(col + 1, row + 1), corner(col, row + 1)];
            const mx = four.reduce((s, v) => s + v[0], 0) / 4, my = four.reduce((s, v) => s + v[1], 0) / 4;
            lc.fillStyle = css(color, strength);
            lc.fill(poly(four.map((v) => [mx + (v[0] - mx) * 0.91, my + (v[1] - my) * 0.91])));
          }
        }
        lc.restore();
      }
      return cv;
    });
    c.save();
    c.globalCompositeOperation = 'lighter';
    c.filter = `blur(${0.0055 * h}px)`;
    c.globalAlpha = cloud;
    c.drawImage(lightLayer, 0, 0);
    c.filter = 'none';
    c.globalAlpha = 1;
    for (let i = 0; i < 5; i++) this.glow(this.P(wide * 0.52 + i * 0.20, this.rand(i, 13, 0.25, 0.8)), 0.42, glass[i], 0.13 * cloud);
    // Dust in the beam.
    for (let i = 0; i < 40; i++) {
      const x = this.rand(i, 9, 0.30, 1.0) * wide + Math.sin(t * 0.09 + i) * 0.03;
      const y = (this.rand(i, 10) + t * this.rand(i, 11, 0.002, 0.006)) % 1;
      this.glow(this.P(x, y), this.rand(i, 12, 0.002, 0.006), 0xFFE9C9, 0.5 * (0.5 + 0.5 * Math.sin(t * 0.5 + i * 2)));
    }
    c.restore();
  }

  // The Veil — "torn in two from top to bottom"
  veil() {
    const { c, h, wide, t } = this;
    const cloth = this.pick([[0x16081F, 0x7B3AA6], [0x1C0507, 0xB02A34], [0x050D22, 0x2F62C0]]);
    const tear = this.rand(0, 1, 0.72, 0.80) * wide;
    // Light behind the cloth, seen only through the tear.
    this.fill([0xD69C62, 0xC4853C, 0x8A5220]);
    const rows = 90;
    const run = (y, salt) => {
      const k = y * 13, i = Math.floor(k), f = k - i;
      const eased = f < 0.8 ? f * 0.35 : 0.28 + (f - 0.8) * 3.6;
      return this.rand(i, salt, -1, 1) * (1 - eased) + this.rand(i + 1, salt, -1, 1) * eased;
    };
    const edge = (side, y) => {
      const opening = 0.004 + 0.062 * Math.pow(1 - y, 1.3);
      const sway = Math.sin(y * 3 + t * 0.30 + side) * 0.005 * (1 - y * 0.5);
      const line = run(y, 2) * 0.022 + Math.sin(y * 5 + this.rand(0, 3) * 6) * 0.020;
      return tear + line + side * opening + run(y, side < 0 ? 4 : 5) * 0.006 + sway;
    };
    for (const side of [-1, 1]) {
      const half = new Path2D();
      let p = this.P(side < 0 ? 0 : wide, 0); half.moveTo(p[0], p[1]);
      for (let k = 0; k <= rows; k++) { const y = k / rows; p = this.P(edge(side, y), y); half.lineTo(p[0], p[1]); }
      p = this.P(side < 0 ? 0 : wide, 1); half.lineTo(p[0], p[1]);
      half.closePath();
      c.fillStyle = css(hex(cloth[0]));
      c.fill(half);
      // Folds: one gradient, with a bright crest and a deep valley for each.
      const a = this.P(0, 0), b = this.P(wide, 0.06);
      const g = c.createLinearGradient(a[0], a[1], b[0], b[1]);
      const count = 120;
      for (let k = 0; k <= count; k++) {
        const x = k / count;
        const drift = Math.sin(t * 0.10 + x * 3) * 0.40;
        const wave = Math.sin(x * 62 + this.rand(1, 6) * 6 + Math.sin(x * 11 + this.rand(2, 6) * 6) * 1.8 + drift);
        const fine = Math.sin(x * 131 + this.rand(3, 6) * 6) * 0.22;
        const crest = Math.pow(Math.max(0, (wave + fine) * 0.5 + 0.5), 1.7);
        const nearTear = Math.exp(-Math.abs(x * wide - tear) * 3.0);
        g.addColorStop(x, css(hex(cloth[1]), Math.min(1, 0.06 + crest * (0.36 + nearTear * 0.5))));
      }
      c.fillStyle = g;
      c.fill(half);
      const d0 = this.P(0, 0.15), d1 = this.P(0, 1);
      const dg = c.createLinearGradient(d0[0], d0[1], d1[0], d1[1]);
      dg.addColorStop(0, 'rgba(0,0,0,0)'); dg.addColorStop(1, 'rgba(0,0,0,0.55)');
      c.fillStyle = dg;
      c.fill(half);
      // Light catches the torn edge. A few loose threads hang from it.
      const rim = new Path2D(), threads = new Path2D();
      for (let k = 0; k <= rows; k++) {
        const y = k / rows, q = this.P(edge(side, y), y);
        if (k === 0) rim.moveTo(q[0], q[1]); else rim.lineTo(q[0], q[1]);
        if (y < 0.85 && this.rand(k, side < 0 ? 7 : 8) < 0.15) {
          const drop = this.rand(k, 9, 0.03, 0.10), out = this.rand(k, 10, 0.004, 0.016);
          const sway = Math.sin(t * 0.5 + k) * 0.004;
          const e = edge(side, y);
          const c1 = this.P(e - side * out * 1.6, y + drop * 0.15), c2 = this.P(e - side * out * 0.4, y + drop * 0.6), end = this.P(e - side * (out + sway), y + drop);
          threads.moveTo(q[0], q[1]);
          threads.bezierCurveTo(c1[0], c1[1], c2[0], c2[1], end[0], end[1]);
        }
      }
      c.strokeStyle = css(hex(0xFFDFA0), 0.75); c.lineWidth = 0.0018 * h; c.stroke(rim);
      c.strokeStyle = css(hex(cloth[0]), 0.75); c.lineWidth = 0.0010 * h; c.stroke(threads);
    }
    c.save();
    c.globalCompositeOperation = 'lighter';
    const breath = 0.9 + 0.1 * Math.sin(t * 0.4);
    this.glow(this.P(tear, 0.0), 0.75, 0xFFB85C, 0.30 * breath);
    this.glow(this.P(tear, 0.40), 0.40, 0xFFC678, 0.14 * breath);
    c.restore();
  }

  // Living Water — a stream parting around stones
  livingWater() {
    const { c, h, w, wide, t } = this;
    const water = this.pick([[0x0F5E6B, 0x031A22, 0xA6F0E4], [0x174F97, 0x050F2B, 0xB4DAFF], [0x2F6344, 0x07170F, 0xDDF2B4]]);
    this.fill([water[1], water[0], water[1]], [0, 0], [1, 1]);
    c.save();
    c.translate(w / 2, h / 2);
    c.rotate(this.rand(0, 1, -0.34, -0.22));
    c.translate(-w / 2, -h / 2);
    const stones = [0, 1, 2].map((i) => ({
      x: wide * [0.60, 0.80, 0.97][i] + this.rand(i, 2, -0.04, 0.04),
      y: [0.36, 0.70, 0.30][i] + this.rand(i, 3, -0.06, 0.06),
      r: [0.085, 0.125, 0.060][i] * this.rand(i, 4, 0.85, 1.15),
    }));
    const swell = this.rand(0, 5) * 6, count = 66, steps = 70;
    const dim = new Path2D(), bright = new Path2D();
    for (let line = 0; line < count; line++) {
      const base = -0.55 + (line + this.rand(line, 6, -0.30, 0.30)) / count * 2.1;
      const shifts = [];
      const flow = (x) => {
        let y = base;
        for (let s = 0; s < shifts.length; s++) {
          const stone = stones[s], dx = x - stone.x, room = stone.r * 1.12;
          const reach = dx > 0 ? 5.0 : 2.6;
          y += shifts[s] * Math.exp(-dx * dx / (room * room * reach));
        }
        return y;
      };
      for (const stone of stones) {
        const away = flow(stone.x) - stone.y, room = stone.r * 1.12;
        shifts.push((away < 0 ? -1 : 1) * (Math.sqrt(away * away + room * room) - Math.abs(away)));
      }
      const points = [];
      for (let k = 0; k <= steps; k++) {
        const x = -0.3 + k / steps * (wide + 0.6);
        const y = flow(x);
        let calm = 0;
        for (const stone of stones) {
          const dx = x - stone.x, dy = y - stone.y;
          calm = Math.max(calm, Math.exp(-(dx * dx + dy * dy) / (stone.r * stone.r * 5)));
        }
        const slow = Math.sin(x * 2.3 + base * 2.2 + swell - t * 0.25) * 0.020;
        const quick = Math.sin(x * 5.1 - base * 3.1 - t * 0.4) * 0.006;
        points.push(this.P(x, y + (slow + quick) * (1 - calm)));
      }
      smooth(points, false, this.rand(line, 7) < 0.4 ? bright : dim);
    }
    const shade = (alpha) => {
      const g = c.createLinearGradient(0, 0, w, 0);
      g.addColorStop(0, css(hex(water[2]), alpha * 0.45)); g.addColorStop(1, css(hex(water[2]), alpha));
      return g;
    };
    c.strokeStyle = shade(0.10); c.lineWidth = 0.0085 * h; c.stroke(dim);
    c.strokeStyle = shade(0.30); c.lineWidth = 0.0016 * h; c.stroke(dim);
    c.strokeStyle = shade(0.46); c.lineWidth = 0.0024 * h; c.stroke(bright);
    // Glints carried along by the current.
    c.save();
    c.strokeStyle = shade(0.70); c.lineWidth = 0.0036 * h; c.lineCap = 'round';
    c.setLineDash([0.05 * h, 0.55 * h, 0.12 * h, 0.83 * h]);
    c.lineDashOffset = -((t * 0.05) % 1.55) * h;
    c.stroke(bright);
    c.restore();

    stones.forEach((stone, i) => {
      const outline = [];
      // Worn pebbles: longer than they are tall, and never quite even.
      for (let k = 0; k < 9; k++) {
        const a = k / 9 * 2 * Math.PI, r = stone.r * this.rand(i * 20 + k, 8, 0.84, 1.08);
        outline.push(this.P(stone.x + Math.cos(a) * r * 1.28, stone.y + Math.sin(a) * r * 0.88));
      }
      const shape = smooth(outline, true);
      const lit = this.P(stone.x - stone.r * 0.35, stone.y - stone.r * 0.5);
      c.save(); c.translate(0.006 * h, 0.010 * h); c.fillStyle = 'rgba(0,0,0,0.35)'; c.fill(shape); c.restore();
      const g = c.createRadialGradient(lit[0], lit[1], 0, lit[0], lit[1], stone.r * 2.0 * h);
      g.addColorStop(0, css(mix(water[1], water[0], 0.55))); g.addColorStop(0.5, css(mix(water[1], water[0], 0.22))); g.addColorStop(1, css(hex(water[1])));
      c.fillStyle = g; c.fill(shape);
      const s0 = this.P(stone.x, stone.y - stone.r), s1 = this.P(stone.x, stone.y + stone.r * 0.2);
      const sg = c.createLinearGradient(s0[0], s0[1], s1[0], s1[1]);
      sg.addColorStop(0, css(hex(water[2]), 0.45)); sg.addColorStop(1, css(hex(water[2]), 0));
      c.strokeStyle = sg; c.lineWidth = 0.002 * h; c.stroke(shape);
    });
    c.restore();
  }

  // Olive Grove
  oliveGrove() {
    const { c, h, w, wide, t } = this;
    const wall = this.pick([[0x6E4530, 0x2A1812, 0xE9A66B], [0x55562F, 0x1C1E12, 0xD9CF84], [0x4B3B5C, 0x17121F, 0xD9A0A8]]);
    this.fill([wall[1], wall[0], wall[1]], [0, 0], [1, 1]);
    // Late sun through a doorway.
    const lean = this.rand(0, 1, 0.16, 0.30);
    const sun = poly([this.P(wide * 0.50 + lean, -0.05), this.P(wide * 1.02 + lean, -0.05), this.P(wide * 1.02 - lean, 1.05), this.P(wide * 0.50 - lean, 1.05)]);
    for (const [grow, alpha] of [[0.05, 0.05], [0.03, 0.06], [0.012, 0.08], [0.0, 0.18]]) {
      c.fillStyle = css(hex(wall[2]), alpha); c.fill(sun);
      if (grow > 0) { c.strokeStyle = css(hex(wall[2]), alpha * 0.8); c.lineWidth = grow * h; c.stroke(sun); }
    }
    // Branch shadows: soft ones far from the wall, sharp ones close to it.
    const tone = hex(wall[1]);
    for (let lay = 0; lay < 2; lay++) {
      const isNear = lay === 1;
      const shadow = new Path2D(), stems = new Path2D();
      for (let b = 0; b < (isNear ? 5 : 6); b++) {
        const key = lay * 100 + b;
        const sway = Math.sin(t * this.rand(key, 2, 0.25, 0.45) + key) * (isNear ? 0.030 : 0.022);
        const p = { x: wide * this.rand(key, 3, 0.72, 1.10), y: this.rand(key, 4, -0.15, 0.30) + b * 0.10 };
        let angle = Math.PI * this.rand(key, 5, 0.80, 0.98) - b * 0.04 + sway;
        const steps = 15, length = this.rand(key, 6, 0.048, 0.064);
        const stem = [this.P(p.x, p.y)];
        for (let k = 0; k < steps; k++) {
          angle += this.rand(key * 50 + k, 7, -0.10, 0.055) + sway * 0.12;
          p.x += Math.cos(angle) * length;
          p.y += Math.sin(angle) * length;
          const joint = this.P(p.x, p.y);
          stem.push(joint);
          const shrink = 1 - k / steps * 0.45;
          for (const side of [-1, 1]) {
            if (!(this.rand(key * 50 + k, side < 0 ? 8 : 9) < 0.88)) continue;
            const turn = angle + side * this.rand(key * 50 + k, side < 0 ? 10 : 11, 0.45, 0.95) + sway;
            this.addLeaf(shadow, joint, turn, this.rand(key * 50 + k, side < 0 ? 12 : 13, 0.065, 0.105) * shrink, 0.017 * shrink);
          }
          if (this.rand(key * 50 + k, 14) < 0.22) {
            const r = 0.0105 * h;
            ellipse(shadow, joint[0], joint[1] + r * 0.6 + r * 1.1, r * 0.8, r * 1.1);
          }
        }
        smooth(stem, false, stems);
      }
      // Drawn solid on a layer, then laid on the wall, so overlaps don't darken twice.
      const [lc, lx] = layer(0, Math.ceil(w), Math.ceil(h));
      lx.fillStyle = css(tone);
      lx.fill(shadow);
      lx.strokeStyle = css(tone); lx.lineWidth = 0.0045 * h; lx.lineCap = 'round'; lx.lineJoin = 'round';
      lx.stroke(stems);
      c.save();
      if (isNear) {
        c.globalAlpha = 0.74;
        c.drawImage(lc, 0, 0);
      } else {
        c.globalAlpha = 0.11;
        for (let k = 0; k < 6; k++) {
          const a = k / 6 * 2 * Math.PI;
          c.drawImage(lc, Math.cos(a) * 0.007 * h, Math.sin(a) * 0.007 * h);
        }
      }
      c.restore();
    }
    // Plaster grain.
    const grain = cached(`${this.key}|grain`, () => {
      const g = new Path2D();
      for (let i = 0; i < 420; i++) {
        const r = this.rand(i, 15, 0.0006, 0.0018) * h;
        ellipse(g, this.rand(i, 16) * w + r, this.rand(i, 17) * h + r, r, r);
      }
      return g;
    });
    c.fillStyle = 'rgba(0,0,0,0.22)';
    c.fill(grain);
  }

  // Indigo Cloth
  indigoCloth() {
    const { c, h, w, wide, t } = this;
    const dye = this.pick([[0x1B2F6B, 0x0A1233, 0xC9D8F5], [0x7A2320, 0x2B0A0C, 0xF3CDB8], [0x4A3020, 0x1A0F0A, 0xE8D2B0]]);
    this.fill([dye[0], dye[1]], [0, 0], [1, 1]);
    for (let i = 0; i < 9; i++) this.glow(this.P(this.rand(i, 1) * wide, this.rand(i, 2)), this.rand(i, 3, 0.22, 0.5), i % 2 === 0 ? dye[0] : dye[1], 0.55);
    // Each square is tied, dotted or combed by hand, so no two come out alike.
    const geo = cached(this.key, () => {
      const cell = 0.25;
      const dots = new Path2D(), faint = new Path2D(), lines = new Path2D();
      const dot = (path, x, y, r) => ellipse(path, x * h, y * h, r * h, r * h);
      for (let row = 0; row < 4; row++) {
        for (let col = 0; col <= Math.floor(wide / cell); col++) {
          const key = row * 40 + col;
          const cx = (col + 0.5) * cell + this.rand(key, 4, -0.004, 0.004), cy = (row + 0.5) * cell + this.rand(key, 5, -0.004, 0.004);
          const motif = Math.floor(this.rand(key, 6) * 4.999);
          const wobble = (k) => this.rand(key * 400 + k, 7, -0.0026, 0.0026);
          if (motif === 0) { // rings
            for (let ring = 1; ring <= 5; ring++) {
              const radius = ring * 0.020, n0 = ring * 9;
              for (let k = 0; k < n0; k++) {
                const a = k / n0 * 2 * Math.PI + ring * 0.2, n = ring * 60 + k;
                dot(dots, cx + Math.cos(a) * radius + wobble(n), cy + Math.sin(a) * radius + wobble(n + 1), 0.0030 + wobble(n + 2) * 0.4);
              }
            }
          } else if (motif === 1) { // sun
            for (let ray = 0; ray < 14; ray++) {
              const a = ray / 14 * 2 * Math.PI;
              for (let k = 0; k < 5; k++) {
                const radius = 0.036 + k * 0.0155, n = ray * 8 + k;
                dot(dots, cx + Math.cos(a) * radius + wobble(n), cy + Math.sin(a) * radius + wobble(n + 1), 0.0052 - k * 0.0007);
              }
            }
            dot(faint, cx, cy, 0.022);
          } else if (motif === 2) { // combed waves
            for (let line = 0; line < 7; line++) {
              const pts = [];
              for (let k = 0; k <= 12; k++) {
                const x = cx - 0.105 + k * 0.0175;
                pts.push(this.P(x, cy - 0.084 + line * 0.028 + Math.sin(k * 1.05 + this.rand(key, 8) * 6) * 0.010 + wobble(line * 20 + k)));
              }
              smooth(pts, false, lines);
            }
          } else if (motif === 3) { // seeds
            for (let gx = 0; gx < 7; gx++) {
              for (let gy = 0; gy < 7; gy++) {
                if ((gx + gy) % 2 !== 0) continue;
                const n = gx * 10 + gy;
                const p = this.P(cx - 0.090 + gx * 0.030 + wobble(n), cy - 0.090 + gy * 0.030 + wobble(n + 1));
                this.addLeaf(dots, p, (gx % 2 === 0 ? 0.78 : 2.36) + wobble(n) * 40, 0.024, 0.008);
              }
            }
          } else { // nested diamonds
            const corners = [[0, -1], [1, 0], [0, 1], [-1, 0], [0, -1]];
            for (let ring = 1; ring <= 4; ring++) {
              const radius = ring * 0.026;
              for (let k = 0; k < ring * 8; k++) {
                const u = k / (ring * 8) * 4, side = Math.floor(u), f = u - side, n = ring * 60 + k;
                const x = corners[side][0] + (corners[side + 1][0] - corners[side][0]) * f;
                const y = corners[side][1] + (corners[side + 1][1] - corners[side][1]) * f;
                dot(dots, cx + x * radius + wobble(n), cy + y * radius + wobble(n + 1), 0.0034);
              }
            }
          }
          // The line between squares, stitched.
          for (let k = 0; k < 10; k++) {
            const d = (k + 0.5) / 10 * cell;
            dot(faint, col * cell + wobble(300 + k), row * cell + d, 0.0021);
            dot(faint, col * cell + d, row * cell + wobble(320 + k), 0.0021);
          }
        }
      }
      return { dots, faint, lines };
    });
    // A slow light passes over the cloth.
    const sweep = 0.5 + 0.5 * Math.sin(t * 0.07);
    const light = (low, high) => {
      const x = w * (0.25 + sweep * 0.6), y = h * 0.2;
      const g = c.createRadialGradient(x, y, 0, x, y, w * 0.75);
      g.addColorStop(0, css(hex(dye[2]), high)); g.addColorStop(1, css(hex(dye[2]), low));
      return g;
    };
    c.fillStyle = light(0.14, 0.60); c.fill(geo.dots);
    c.fillStyle = light(0.10, 0.42); c.fill(geo.faint);
    c.strokeStyle = light(0.14, 0.55); c.lineWidth = 0.0036 * h; c.lineCap = 'round'; c.stroke(geo.lines);
    // Darker in the middle, behind the words.
    const g = c.createRadialGradient(w / 2, h / 2, 0, w / 2, h / 2, w * 0.56);
    g.addColorStop(0, css(hex(dye[1]), 0.86)); g.addColorStop(0.5, css(hex(dye[1]), 0.70)); g.addColorStop(1, css(hex(dye[1]), 0));
    c.fillStyle = g;
    c.fillRect(0, 0, w, h);
  }

  // The Heavens
  heavens() {
    const { c, h, wide, t } = this;
    const sky = this.pick([[0x0B1638, 0x03050F, 0xE2B866], [0x2A1A10, 0x0A0604, 0xE9A667], [0x06302B, 0x020E0D, 0xE6D08A]]);
    this.fill([sky[1], sky[0], sky[1]], [0, 1], [1, 0]);
    for (let i = 0; i < 230; i++) {
      const twinkle = 0.45 + 0.55 * Math.sin(t * this.rand(i, 1, 0.3, 1.2) + i);
      const r = Math.pow(this.rand(i, 2), 4) * 0.0028 + 0.0007;
      const p = this.P(this.rand(i, 3) * wide, this.rand(i, 4));
      c.fillStyle = css(WHITE, Math.max(0.08, twinkle) * this.rand(i, 5, 0.25, 0.85));
      c.beginPath(); c.arc(p[0], p[1], r * h, 0, Math.PI * 2); c.fill();
    }
    const brass = hex(sky[2]);
    const center = this.P(wide * this.rand(0, 6, 0.74, 0.84), this.rand(0, 7, 0.40, 0.60));
    this.glow(center, 0.95, brass, 0.20);
    const circle = (radius) => { const p = new Path2D(); p.arc(center[0], center[1], Math.max(0, radius * h), 0, Math.PI * 2); return p; };
    let radius = 0.13;
    for (let ring = 0; ring < 7; ring++) {
      radius += this.rand(ring, 8, 0.055, 0.115);
      const turn = t * this.rand(ring, 9, 0.006, 0.024) * (ring % 2 === 0 ? 1 : -1) + this.rand(ring, 10) * 6.28;
      const fade = 1 - ring * 0.085;
      c.strokeStyle = css(brass, 0.55 * fade); c.lineWidth = 0.0017 * h; c.stroke(circle(radius));
      c.save();
      c.translate(center[0], center[1]); c.rotate(turn); c.translate(-center[0], -center[1]);
      // Engraved marks: every ring is divided differently.
      const divisions = [24, 36, 48, 60, 72, 90, 120][Math.floor(this.rand(ring, 11) * 6.999)];
      const marks = new Path2D();
      for (let k = 0; k < divisions; k++) {
        const a = k / divisions * 2 * Math.PI;
        const long = k % 6 === 0 ? 0.024 : 0.011;
        marks.moveTo(center[0] + Math.cos(a) * radius * h, center[1] + Math.sin(a) * radius * h);
        marks.lineTo(center[0] + Math.cos(a) * (radius + long) * h, center[1] + Math.sin(a) * (radius + long) * h);
      }
      c.strokeStyle = css(brass, 0.62 * fade); c.lineWidth = 0.0014 * h; c.stroke(marks);
      if (ring % 2 === 1) {
        c.strokeStyle = css(brass, 0.35 * fade); c.lineWidth = 0.0012 * h; c.stroke(circle(radius + 0.030));
        // A tilted orbit crossing the rings.
        c.save();
        c.translate(center[0], center[1]); c.scale(1, this.rand(ring, 12, 0.22, 0.60)); c.translate(-center[0], -center[1]);
        c.strokeStyle = css(brass, 0.42 * fade); c.lineWidth = 0.0015 * h; c.stroke(circle(radius + 0.16));
        c.restore();
      }
      c.restore();
      const body = [center[0] + Math.cos(turn * 3) * radius * h, center[1] + Math.sin(turn * 3) * radius * h];
      const r = this.rand(ring, 13, 0.006, 0.015) * h;
      this.glow(body, 0.055, brass, 0.6);
      const g = c.createRadialGradient(body[0] - r * 0.4, body[1] - r * 0.4, 0, body[0] - r * 0.4, body[1] - r * 0.4, r * 1.5);
      g.addColorStop(0, css(hex(0xFFF6DC))); g.addColorStop(1, css(brass));
      c.fillStyle = g; c.beginPath(); c.arc(body[0], body[1], r, 0, Math.PI * 2); c.fill();
    }
    // The morning star at the centre.
    const star = [];
    for (let k = 0; k < 16; k++) {
      const a = k / 16 * 2 * Math.PI - Math.PI / 2;
      const reach = k % 2 === 1 ? 0.018 : (k % 4 === 0 ? 0.105 : 0.056);
      star.push([center[0] + Math.cos(a) * reach * h, center[1] + Math.sin(a) * reach * h]);
    }
    this.glow(center, 0.24, 0xFFF0C4, 0.6 + 0.08 * Math.sin(t * 0.5));
    const g = c.createRadialGradient(center[0], center[1], 0, center[0], center[1], 0.11 * h);
    g.addColorStop(0, '#fff'); g.addColorStop(1, css(brass));
    c.fillStyle = g; c.fill(poly(star));
  }

  // Harvest
  harvest() {
    const { c, h, wide, t } = this;
    const field = this.pick([[0x2A1508, 0xB5651D, 0xFFD27A], [0x2A1020, 0xB0506A, 0xFFC7B0], [0x0A1424, 0x3E5F88, 0xD6E6FF]]);
    this.fill([hex(field[0]), mix(field[0], field[1], 0.25), mix(field[0], field[1], 0.8)]);
    const sun = this.P(wide * this.rand(0, 1, 0.25, 0.75), 0.80);
    this.glow(sun, 0.95, field[2], 0.42);
    this.glow(sun, 0.34, field[2], 0.75);
    const gust = Math.sin(t * 0.22) * 0.5 + Math.sin(t * 0.13 + 2) * 0.5;
    for (let lay = 0; lay < 3; lay++) {
      const near = lay / 2;
      const count = [64, 46, 26][lay];
      const stems = new Path2D(), grain = new Path2D(), beards = new Path2D();
      for (let i = 0; i < count; i++) {
        const key = lay * 1000 + i;
        const x = (i + this.rand(key, 2, -0.45, 0.45)) / (count - 1) * (wide + 0.2) - 0.1;
        const height = [0.30, 0.37, 0.44][lay] * this.rand(key, 3, 0.74, 1.10);
        const bend = this.rand(key, 4, -0.035, 0.075) + (gust * 0.030 + Math.sin(t * 0.9 + x * 4 + i) * 0.008) * (0.6 + near);
        const base = this.P(x, 1.03), top = this.P(x + bend, 1.03 - height), control = this.P(x, 1.03 - height * 0.62);
        stems.moveTo(base[0], base[1]);
        stems.quadraticCurveTo(control[0], control[1], top[0], top[1]);
        // The ear follows the bend of its stem, nodding further with its own weight.
        const scale = 0.62 + near * 0.55;
        let angle = Math.atan2(top[1] - control[1], top[0] - control[0]), p = top;
        for (let k = 0; k < 9; k++) {
          angle += (bend >= 0 ? 1 : -1) * 0.035;
          const step = 0.0125 * scale * h;
          p = [p[0] + Math.cos(angle) * step, p[1] + Math.sin(angle) * step];
          const size = (k < 2 || k > 7 ? 0.80 : 1.0) * scale;
          for (const side of [-1, 1]) {
            this.addLeaf(grain, p, angle + side * 0.46, 0.027 * size, 0.0095 * size);
            if (k > 2 && (k + i) % 2 === 0) {
              const a = angle + side * 0.24, reach = 0.068 * scale * h;
              beards.moveTo(p[0], p[1]);
              beards.lineTo(p[0] + Math.cos(a) * reach, p[1] + Math.sin(a) * reach);
            }
          }
        }
        this.addLeaf(grain, p, angle, 0.026 * scale, 0.009 * scale);
        if (this.rand(key, 5) < 0.30) { // a long dry leaf: up from the stem, then drooping over
          const side = this.rand(key, 6) < 0.5 ? -1 : 1, reach = this.rand(key, 11, 0.07, 0.12) * scale;
          const y = 1.03 - height * this.rand(key, 12, 0.30, 0.50), rise = reach * this.rand(key, 13, 0.7, 1.1);
          const root = this.P(x + bend * 0.15, y), tip = this.P(x + bend * 0.15 + side * reach, y - rise * 0.35);
          const c1 = this.P(x + side * reach * 0.45, y - rise * 1.55), c2 = this.P(x + side * reach * 0.40, y - rise * 1.25);
          grain.moveTo(root[0], root[1]);
          grain.quadraticCurveTo(c1[0], c1[1], tip[0], tip[1]);
          grain.quadraticCurveTo(c2[0], c2[1], root[0], root[1]);
        }
      }
      // Far stalks glow with the light behind them; near ones are almost silhouettes.
      const lit = [0.75, 0.50, 0.16][lay];
      const shade = (extra) => {
        const g = c.createRadialGradient(sun[0], sun[1], 0, sun[0], sun[1], wide * 0.72 * h);
        g.addColorStop(0, css(mix(field[0], field[2], Math.min(1, lit + extra))));
        g.addColorStop(0.5, css(mix(field[0], field[1], Math.min(1, lit * 0.8 + extra * 0.5))));
        g.addColorStop(1, css(hex(field[0])));
        return g;
      };
      c.strokeStyle = shade(0.10); c.lineWidth = (0.0010 + near * 0.0006) * h; c.lineCap = 'butt'; c.stroke(beards);
      c.strokeStyle = shade(0); c.lineWidth = (0.0026 + near * 0.0026) * h; c.lineCap = 'round'; c.stroke(stems);
      c.fillStyle = shade(0.06); c.fill(grain);
    }
    // Chaff on the breeze.
    for (let i = 0; i < 34; i++) {
      const drift = (this.rand(i, 7) + t * this.rand(i, 8, 0.004, 0.012)) % 1;
      const y = 0.92 - this.rand(i, 9) * 0.55 + Math.sin(t * 0.4 + i) * 0.015;
      this.glow(this.P(drift * wide, y), this.rand(i, 10, 0.003, 0.008), field[2], 0.65 * Math.sin(drift * Math.PI));
    }
  }
}

/** Draw a piece of art filling w×h. `mirror` flips it, for words on the right. */
export function drawArtwork(ctx, w, h, art, t = 40, mirror = false) {
  ctx.save();
  ctx.beginPath();
  ctx.rect(0, 0, w, h);
  ctx.clip();
  if (mirror) { ctx.translate(w, 0); ctx.scale(-1, 1); }
  ctx.lineCap = 'butt'; ctx.lineJoin = 'miter';
  new Painter(ctx, w, h, art, t).draw();
  ctx.restore();
}

/** The Mac's shade behind words on art: radial for centred words, a side wash otherwise. */
export function drawWordShade(ctx, w, h, align) {
  let g;
  if (align === 'center') {
    g = ctx.createRadialGradient(w / 2, h / 2, 0, w / 2, h / 2, w * 0.6);
    g.addColorStop(0, 'rgba(0,0,0,0.58)'); g.addColorStop(0.5, 'rgba(0,0,0,0.46)'); g.addColorStop(1, 'rgba(0,0,0,0.12)');
  } else {
    g = align === 'left' ? ctx.createLinearGradient(0, 0, w, 0) : ctx.createLinearGradient(w, 0, 0, 0);
    g.addColorStop(0, 'rgba(0,0,0,0.62)'); g.addColorStop(0.5, 'rgba(0,0,0,0.46)');
    g.addColorStop(0.66, 'rgba(0,0,0,0.26)'); g.addColorStop(0.8, 'rgba(0,0,0,0)');
  }
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, w, h);
}
