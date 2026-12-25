// GPU compositing for the Program feed, on WebGL 2 (Direct3D underneath, through
// WebView2's ANGLE). The Windows counterpart of the Mac's Metal compositor:
// camera, screen and video pictures go to the GPU as textures without a copy through
// the CPU, and transitions, fade to black and overlays are blended there.
// Pictures that are drawn rather than captured (slides, backgrounds, countdowns,
// overlays) are still painted with Canvas 2D, then laid on as textures.
//
// If WebGL 2 isn't available, or the GPU resets, app.js falls back to the Canvas 2D
// renderer in switcher.js, which draws the same picture.

import { DEFAULT_PICTURE, framing, pictureOf } from './picture.js';

const VERT = `#version 300 es
in vec2 a;
uniform vec4 uDest;   // x, y, w, h in pixels
uniform vec4 uSrc;    // u, v, du, dv
uniform vec2 uView;
out vec2 vUv;
void main() {
  vec2 p = uDest.xy + a * uDest.zw;
  vec2 c = p / uView * 2.0 - 1.0;
  gl_Position = vec4(c.x, -c.y, 0.0, 1.0);
  vUv = uSrc.xy + a * uSrc.zw;
}`;

const FRAG = `#version 300 es
precision mediump float;
in vec2 vUv;
uniform sampler2D uTex;
uniform float uAlpha;
uniform vec4 uColor;
uniform bool uSolid;
uniform vec3 uAdj; // brightness, contrast, colour (picture.js)
out vec4 o;
void main() {
  vec4 c = uSolid ? uColor : texture(uTex, vUv);
  if (!uSolid && uAdj != vec3(1.0)) {
    // The same steps as the CSS filters Canvas 2D uses. Captured pictures are never see-through.
    c.rgb = clamp(c.rgb * uAdj.x, 0.0, 1.0);
    c.rgb = clamp((c.rgb - 0.5) * uAdj.y + 0.5, 0.0, 1.0);
    c.rgb = clamp(mix(vec3(dot(c.rgb, vec3(0.213, 0.715, 0.072))), c.rgb, uAdj.z), 0.0, 1.0);
  }
  o = c * uAlpha;
}`;

const EASE = (p) => (p < 0.5 ? 2 * p * p : 1 - (-2 * p + 2) ** 2 / 2);
const CAPTURED = new Set(['camera', 'screen', 'web', 'video']);

/** True when this computer can composite on the GPU. */
export function gpuAvailable() {
  try {
    const c = document.createElement('canvas');
    const gl = c.getContext('webgl2');
    const ok = Boolean(gl);
    gl?.getExtension('WEBGL_lose_context')?.loseContext();
    return ok;
  } catch {
    return false;
  }
}

export class GpuCompositor {
  /** @param {HTMLCanvasElement} canvas  the Program canvas (sized by the caller) */
  constructor(canvas) {
    const gl = canvas.getContext('webgl2', {
      alpha: false, antialias: false, depth: false, stencil: false,
      premultipliedAlpha: true,
      // Program is also read back by the monitors, Multiview and the recorder.
      preserveDrawingBuffer: true,
      powerPreference: 'high-performance',
      desynchronized: false,
    });
    if (!gl) throw new Error('WebGL 2 is not available');
    this.gl = gl;
    this.canvas = canvas;
    this.lost = false;
    this.textures = new Map(); // key -> { tex, w, h, src }
    this.scratch = new Map(); // input id -> 2D canvas for drawn inputs
    this.overlay = document.createElement('canvas');
    this.overlayCtx = this.overlay.getContext('2d');
    canvas.addEventListener('webglcontextlost', (e) => { e.preventDefault(); this.lost = true; });

    const sh = (type, src) => {
      const s = gl.createShader(type);
      gl.shaderSource(s, src);
      gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
      return s;
    };
    const prog = gl.createProgram();
    gl.attachShader(prog, sh(gl.VERTEX_SHADER, VERT));
    gl.attachShader(prog, sh(gl.FRAGMENT_SHADER, FRAG));
    gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(prog));
    gl.useProgram(prog);
    this.u = Object.fromEntries(['uDest', 'uSrc', 'uView', 'uTex', 'uAlpha', 'uColor', 'uSolid', 'uAdj'].map((n) => [n, gl.getUniformLocation(prog, n)]));
    const buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([0, 0, 1, 0, 0, 1, 1, 1]), gl.STATIC_DRAW);
    const loc = gl.getAttribLocation(prog, 'a');
    gl.enableVertexAttribArray(loc);
    gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
    gl.uniform1i(this.u.uTex, 0);
    gl.uniform3f(this.u.uAdj, 1, 1, 1);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
    this.renderer = (() => {
      const info = gl.getExtension('WEBGL_debug_renderer_info');
      return info ? gl.getParameter(info.UNMASKED_RENDERER_WEBGL) : 'GPU';
    })();
  }

  get ok() {
    return !this.lost && !this.gl.isContextLost();
  }

  /** Upload a picture (video, image or canvas) to the texture kept under `key`. */
  upload(key, src, sw, sh) {
    const gl = this.gl;
    let t = this.textures.get(key);
    if (!t) {
      t = { tex: gl.createTexture(), w: 0, h: 0 };
      gl.bindTexture(gl.TEXTURE_2D, t.tex);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      this.textures.set(key, t);
    } else gl.bindTexture(gl.TEXTURE_2D, t.tex);
    if (t.w !== sw || t.h !== sh) {
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, src);
      t.w = sw;
      t.h = sh;
    } else {
      gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, gl.RGBA, gl.UNSIGNED_BYTE, src);
    }
    return t;
  }

  /** Forget textures of inputs that are gone. */
  prune(ids) {
    for (const key of [...this.textures.keys()]) {
      const id = key.split(':')[1];
      if (key.startsWith('in:') && !ids.has(id)) {
        this.gl.deleteTexture(this.textures.get(key).tex);
        this.textures.delete(key);
        this.scratch.delete(id);
      }
    }
  }

  /**
   * An input's picture as a texture: { tex, pic, sw, sh }, with how it's framed (picture.js).
   * Captured pictures go straight to the GPU; everything else is painted first.
   */
  source(input, w, h, t, env) {
    if (!input) return null;
    const el = input.el;
    if (CAPTURED.has(input.type) && el && el.readyState >= 2 && el.videoWidth) {
      const tx = this.upload(`in:${input.id}`, el, el.videoWidth, el.videoHeight);
      return { tex: tx.tex, pic: pictureOf(input), sw: el.videoWidth, sh: el.videoHeight };
    }
    if (input.type === 'ndi' && el?.naturalWidth && input.ndiStatus?.connected !== false) {
      // A network camera: the newest picture every frame.
      const tx = this.upload(`in:${input.id}`, el, el.naturalWidth, el.naturalHeight);
      return { tex: tx.tex, pic: pictureOf(input), sw: el.naturalWidth, sh: el.naturalHeight };
    }
    if (input.type === 'image' && el?.naturalWidth) {
      // A still: upload once.
      const key = `in:${input.id}`;
      const have = this.textures.get(key);
      const tx = have && have.src === el.src ? have : this.upload(key, el, el.naturalWidth, el.naturalHeight);
      tx.src = el.src;
      return { tex: tx.tex, pic: pictureOf(input), sw: el.naturalWidth, sh: el.naturalHeight };
    }
    let c = this.scratch.get(input.id);
    if (!c) {
      c = document.createElement('canvas');
      this.scratch.set(input.id, c);
    }
    if (c.width !== w || c.height !== h) {
      c.width = w;
      c.height = h;
    }
    input.draw(c.getContext('2d'), w, h, t, env);
    const tx = this.upload(`in:${input.id}`, c, w, h);
    return { tex: tx.tex, pic: DEFAULT_PICTURE, sw: w, sh: h };
  }

  quad(tex, dx, dy, dw, dh, u, v, du, dv, alpha) {
    const gl = this.gl;
    gl.uniform1i(this.u.uSolid, 0);
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.uniform4f(this.u.uDest, dx, dy, dw, dh);
    gl.uniform4f(this.u.uSrc, u, v, du, dv);
    gl.uniform1f(this.u.uAlpha, alpha);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
  }

  solid(r, g, b, dx, dy, dw, dh, alpha) {
    const gl = this.gl;
    gl.uniform1i(this.u.uSolid, 1);
    gl.uniform4f(this.u.uColor, r, g, b, 1);
    gl.uniform4f(this.u.uDest, dx, dy, dw, dh);
    gl.uniform4f(this.u.uSrc, 0, 0, 1, 1);
    gl.uniform1f(this.u.uAlpha, alpha);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
  }

  /** Lay a source into the box (x, y, w, h), framed and coloured; black where it doesn't reach. */
  layer(src, x, y, w, h, alpha = 1) {
    if (alpha <= 0) return;
    if (!src) {
      this.solid(0, 0, 0, x, y, w, h, alpha);
      return;
    }
    const f = framing(src.sw, src.sh, x, y, w, h, src.pic);
    if (!f?.whole) this.solid(0, 0, 0, x, y, w, h, alpha);
    if (!f) return;
    const p = src.pic;
    this.gl.uniform3f(this.u.uAdj, 1 + p.brightness, p.contrast, p.saturation);
    this.quad(src.tex, f.dx, f.dy, f.dw, f.dh, f.u, f.v, f.du, f.dv, alpha);
    this.gl.uniform3f(this.u.uAdj, 1, 1, 1);
  }

  /** Program: the switcher's picture, transition, overlays and fade to black. */
  render(sw, t, env) {
    const gl = this.gl;
    const w = this.canvas.width;
    const h = this.canvas.height;
    gl.viewport(0, 0, w, h);
    gl.uniform2f(this.u.uView, w, h);
    gl.disable(gl.SCISSOR_TEST);
    gl.clearColor(0, 0, 0, 1);
    gl.clear(gl.COLOR_BUFFER_BIT);
    this.prune(new Set(sw.inputs.map((i) => i.id)));

    const a = sw.active;
    if (!a) {
      this.layer(this.source(sw.get(sw.pgm), w, h, t, env), 0, 0, w, h);
    } else {
      const p = EASE(a.p);
      const from = this.source(sw.get(a.from), w, h, t, env);
      const to = this.source(sw.get(a.to), w, h, t, env);
      switch (sw.transType) {
        case 'wipeLeft':
        case 'wipeRight': {
          this.layer(from, 0, 0, w, h);
          const ww = Math.round(w * p);
          gl.enable(gl.SCISSOR_TEST);
          gl.scissor(sw.transType === 'wipeLeft' ? w - ww : 0, 0, ww, h);
          this.layer(to, 0, 0, w, h);
          gl.disable(gl.SCISSOR_TEST);
          break;
        }
        case 'slideLeft':
          this.layer(from, -w * p, 0, w, h);
          this.layer(to, w - w * p, 0, w, h);
          break;
        case 'zoom': {
          this.layer(from, 0, 0, w, h);
          const s = 0.7 + 0.3 * p;
          this.layer(to, (w - w * s) / 2, (h - h * s) / 2, w * s, h * s, p);
          break;
        }
        case 'stinger':
          if (sw.stinger) {
            this.layer(a.p < 0.5 ? from : to, 0, 0, w, h);
            const clip = sw.stinger.at(a.p);
            this.quad(this.upload('stinger', clip, clip.width, clip.height).tex, 0, 0, w, h, 0, 0, 1, 1, 1);
            break;
          }
        // falls through: no clip chosen
        case 'fade':
        default:
          this.layer(from, 0, 0, w, h);
          this.layer(to, 0, 0, w, h, p);
      }
    }

    // Overlays are words and graphics: painted, then laid on top.
    if (sw.caption() || Object.values(sw.alpha).some((v) => v > 0)) {
      const o = this.overlay;
      if (o.width !== w || o.height !== h) {
        o.width = w;
        o.height = h;
      }
      this.overlayCtx.clearRect(0, 0, w, h);
      sw.drawOverlays(this.overlayCtx, w, h, t, env);
      const tx = this.upload('overlay', o, w, h);
      this.quad(tx.tex, 0, 0, w, h, 0, 0, 1, 1, 1);
    }
    if (sw.ftb.v > 0) this.solid(0, 0, 0, 0, 0, w, h, sw.ftb.v);
  }
}
