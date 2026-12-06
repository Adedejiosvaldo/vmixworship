// NDI® on Windows. The Rust side (src-tauri/src/ndi.rs) loads NDI's own free
// runtime when it is installed; nothing of NDI is shipped with the app.
//  - Sources on the network: ndi_sources, polled every 2 s while something wants them.
//  - Receiving: pictures come in as MJPEG from a loopback address (an <img>), sound on
//    an IPC channel (u32 rate, u32 channels, interleaved f32), played through the mixer.
//  - Sending Program: the finished picture is read back (asynchronously on the GPU) and
//    passed as raw RGBA; Main's sound is tapped by an AudioWorklet and sent in 20 ms blocks.
import { invoke, isNative } from './bridge.js';

export const NDI_TRADEMARK = 'NDI® is a registered trademark of Vizrt NDI AB.';
const T = globalThis.__TAURI__;

let info = null;
/** { available, version, path } — cached; pass true to look again. */
export async function ndiInfo(refresh = false) {
  if (!info || refresh) info = await invoke('ndi_info').catch(() => ({ available: false }));
  return info;
}
export const ndiAvailable = () => Boolean(info?.available);

export function openNdiLink(which) {
  if (isNative) return invoke('ndi_open_link', { which });
  window.open(which === 'download' ? 'http://ndi.link/NDIRedistV6' : 'https://ndi.video', '_blank', 'noopener');
  return Promise.resolve();
}

/** "STUDIO-PC (Camera 1)" → "Camera 1" (as the Mac app names them). */
export function ndiShortName(source) {
  if (!source.endsWith(')') || !source.includes('(')) return source;
  return source.slice(source.lastIndexOf('(') + 1, -1);
}

// ------------------------------------------------------------------ discovery

export let ndiSources = [];
const watchers = new Set();
let pollTimer = null;

async function pollSources() {
  const list = await invoke('ndi_sources').catch(() => []);
  if (list.join('\n') !== ndiSources.join('\n')) {
    ndiSources = list;
    watchers.forEach((fn) => fn(list));
  }
}

/** Calls fn with the source list whenever it changes. Returns a function that stops watching. */
export function watchNdiSources(fn) {
  watchers.add(fn);
  if (!pollTimer) {
    pollSources();
    pollTimer = setInterval(pollSources, 2000);
  }
  return () => {
    watchers.delete(fn);
    if (!watchers.size) {
      clearInterval(pollTimer);
      pollTimer = null;
    }
  };
}

export function setNdiAddresses(addresses) {
  return invoke('ndi_set_addresses', { addresses }).catch(() => {});
}

// ------------------------------------------------------------------ receiving

/** Connects to a source. onAudio gets interleaved stereo Float32Arrays at 48 kHz. */
export async function ndiReceive(source, onAudio) {
  if (!isNative) throw new Error('NDI needs the desktop app');
  const channel = new T.core.Channel();
  const state = { pos: 0, last: [0, 0] };
  channel.onmessage = (msg) => {
    const data = decodeAudio(msg, state);
    if (data) onAudio(data);
  };
  return invoke('ndi_receive_start', { source, audio: channel });
}

export function ndiStopReceive(id) {
  return invoke('ndi_receive_stop', { id }).catch(() => {});
}

export function ndiStatus(id) {
  return invoke('ndi_receive_status', { id }).catch(() => null);
}

/** Text for Settings, as the Mac's ndiStatusText. */
export function ndiStatusText(status) {
  if (!ndiAvailable()) return 'NDI isn’t installed';
  if (!status?.connected) return 'Not connected. Check that the camera is on.';
  if (!(status.width > 0 && status.fps > 0)) return 'Connected. Waiting for a picture…';
  return `Connected · ${status.width} × ${status.height} · ${status.fps} fps · ${status.has_audio ? 'with sound' : 'no sound'}`;
}

/**
 * One block from the receiver → interleaved stereo at 48 kHz. Mono is doubled;
 * other rates are resampled linearly, carrying the position across blocks.
 */
export function decodeAudio(msg, state = { pos: 0, last: [0, 0] }) {
  const buf = msg instanceof ArrayBuffer ? msg : ArrayBuffer.isView(msg) ? msg.buffer.slice(msg.byteOffset, msg.byteOffset + msg.byteLength)
    : Array.isArray(msg) ? new Uint8Array(msg).buffer : null;
  if (!buf || buf.byteLength < 8) return null;
  const view = new DataView(buf);
  const rate = view.getUint32(0, true);
  const channels = Math.max(1, view.getUint32(4, true));
  const samples = new Float32Array(buf, 8, Math.floor((buf.byteLength - 8) / 4));
  const frames = Math.floor(samples.length / channels);
  if (!frames || !rate) return null;
  const at = (i, c) => samples[i * channels + Math.min(c, channels - 1)];
  if (rate === 48000) {
    const out = new Float32Array(frames * 2);
    for (let i = 0; i < frames; i++) {
      out[i * 2] = at(i, 0);
      out[i * 2 + 1] = at(i, 1);
    }
    return out;
  }
  const step = rate / 48000;
  const outFrames = Math.floor((frames - state.pos) / step);
  const out = new Float32Array(Math.max(0, outFrames) * 2);
  let p = state.pos;
  for (let o = 0; o < outFrames; o++, p += step) {
    const i = Math.floor(p);
    const f = p - i;
    for (let c = 0; c < 2; c++) {
      const a = i < 0 ? state.last[c] : at(i, c);
      const b = i + 1 < frames ? at(i + 1, c) : a;
      out[o * 2 + c] = a + (b - a) * f;
    }
  }
  state.pos = p - frames;
  state.last = [at(frames - 1, 0), at(frames - 1, 1)];
  return out;
}

// ------------------------------------------------------------------ sending Program

export const ndiOut = {
  on: false,
  name: '',
  busy: false,
  pbo: null,
  fence: null,
  size: [0, 0],
  audio: null, // { node, parts, frames }
  error: '',

  async start(name, fps, mixer) {
    this.audio?.stop();
    this.audio = null;
    await invoke('ndi_send_start', { name: name || 'AetherCast-PGM', fps: Number(fps) || 30 });
    this.on = true;
    this.name = name;
    this.error = '';
    if (mixer) await this.startAudio(mixer).catch((e) => console.warn('NDI audio send', e));
  },

  async stop() {
    this.on = false;
    this.audio?.stop();
    this.audio = null;
    await invoke('ndi_send_stop').catch(() => {});
  },

  /** Sends Program's latest picture; skips frames while the previous one is still going. */
  frame(canvas, gl) {
    if (!this.on) return;
    if (gl && !gl.isContextLost()) this.readGl(gl, canvas.width, canvas.height);
    else this.read2d(canvas);
  },

  read2d(canvas) {
    if (this.busy) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    const img = ctx.getImageData(0, 0, canvas.width, canvas.height);
    this.post(new Uint8Array(img.data.buffer), canvas.width, canvas.height, false);
  },

  // WebGL 2: read into a pixel buffer and collect it a frame later, so the GPU never stalls.
  readGl(gl, w, h) {
    if (this.fence) {
      const state = gl.clientWaitSync(this.fence, 0, 0);
      if (state === gl.TIMEOUT_EXPIRED) return;
      gl.deleteSync(this.fence);
      this.fence = null;
      if (!this.busy) {
        const [fw, fh] = this.size;
        const bytes = new Uint8Array(fw * fh * 4);
        gl.bindBuffer(gl.PIXEL_PACK_BUFFER, this.pbo);
        gl.getBufferSubData(gl.PIXEL_PACK_BUFFER, 0, bytes);
        gl.bindBuffer(gl.PIXEL_PACK_BUFFER, null);
        this.post(bytes, fw, fh, true);
      }
    }
    if (!this.pbo || this.size[0] !== w || this.size[1] !== h) {
      if (this.pbo) gl.deleteBuffer(this.pbo);
      this.pbo = gl.createBuffer();
      gl.bindBuffer(gl.PIXEL_PACK_BUFFER, this.pbo);
      gl.bufferData(gl.PIXEL_PACK_BUFFER, w * h * 4, gl.STREAM_READ);
      this.size = [w, h];
    }
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, this.pbo);
    gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, 0);
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, null);
    this.fence = gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE, 0);
    gl.flush();
  },

  /** The GPU context went away (or GPU mixing was turned off): drop its buffers. */
  resetGl() {
    this.pbo = null;
    this.fence = null;
  },

  post(bytes, w, h, flip) {
    this.busy = true;
    invoke('ndi_send_video', bytes, { headers: { 'x-width': String(w), 'x-height': String(h), 'x-flip': flip ? '1' : '0' } })
      .catch((e) => { this.error = String(e); })
      .finally(() => { this.busy = false; });
  },

  async startAudio(mixer) {
    const node = await mixer.tap();
    if (!this.on) { node.stop(); return; }
    const BLOCK = 960; // 20 ms at 48 kHz
    let parts = [];
    let frames = 0;
    node.onData = (data) => {
      parts.push(data);
      frames += data.length / 2;
      if (frames < BLOCK) return;
      const all = new Float32Array(frames * 2);
      let o = 0;
      for (const p of parts) { all.set(p, o); o += p.length; }
      parts = [];
      frames = 0;
      invoke('ndi_send_audio', new Uint8Array(all.buffer), { headers: { 'x-rate': String(mixer.ctx.sampleRate), 'x-channels': '2' } }).catch(() => {});
    };
    this.audio = node;
  },
};
