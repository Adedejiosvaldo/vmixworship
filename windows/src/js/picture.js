// Framing and colour of an input's picture, shared by the GPU and Canvas renderers so
// both draw the same thing (Mac VideoInput fill, zoom, pan, brightness, contrast, colour).

export const DEFAULT_PICTURE = { fill: true, zoom: 1, x: 0, y: 0, brightness: 0, contrast: 1, saturation: 1 };

/** Shared screens, web pages and stills show whole; cameras and videos fill the frame. */
export const fillsByDefault = (type) => !['screen', 'web', 'image'].includes(type);

export const pictureOf = (input) => ({ ...DEFAULT_PICTURE, fill: fillsByDefault(input.type), ...input.config?.picture });

export const isColoured = (p) => p.brightness !== 0 || p.contrast !== 1 || p.saturation !== 1;

/**
 * Where a sw×sh picture goes in the box (x, y, w, h): the part to draw, as shares of the
 * picture (u, v, du, dv), and where (dx, dy, dw, dh). `whole` is false when some of the box
 * is left uncovered. `x` and `y` in the settings move it: -1 and 1 are the edges, so a
 * filled frame never shows a gap. Null when nothing would show.
 */
export function framing(sw, sh, x, y, w, h, p = DEFAULT_PICTURE) {
  if (!(sw > 0 && sh > 0 && w > 0 && h > 0)) return null;
  const scale = (p.fill ? Math.max(w / sw, h / sh) : Math.min(w / sw, h / sh)) * p.zoom;
  const fw = sw * scale;
  const fh = sh * scale;
  const left = x + (w - fw) / 2 + (p.x * Math.abs(fw - w)) / 2;
  const top = y + (h - fh) / 2 + (p.y * Math.abs(fh - h)) / 2;
  const dx = Math.max(x, left);
  const dy = Math.max(y, top);
  const dw = Math.min(x + w, left + fw) - dx;
  const dh = Math.min(y + h, top + fh) - dy;
  if (dw <= 0 || dh <= 0) return null;
  return {
    dx, dy, dw, dh, u: (dx - left) / fw, v: (dy - top) / fh, du: dw / fw, dv: dh / fh,
    whole: dw >= w - 0.01 && dh >= h - 0.01,
  };
}

/** The same sums as the shader in gpu.js: brightness, then contrast, then colour. */
export const pictureFilter = (p) => (isColoured(p) ? `brightness(${1 + p.brightness}) contrast(${p.contrast}) saturate(${p.saturation})` : 'none');

/** Canvas 2D version of the GPU's layer. */
export function drawPicture(ctx, src, sw, sh, w, h, p) {
  const f = framing(sw, sh, 0, 0, w, h, p);
  if (!f?.whole) {
    ctx.fillStyle = '#000';
    ctx.fillRect(0, 0, w, h);
  }
  if (!f) return;
  const filter = pictureFilter(p);
  if (filter !== 'none') ctx.filter = filter;
  ctx.drawImage(src, f.u * sw, f.v * sh, f.du * sw, f.dv * sh, f.dx, f.dy, f.dw, f.dh);
  if (filter !== 'none') ctx.filter = 'none';
}
