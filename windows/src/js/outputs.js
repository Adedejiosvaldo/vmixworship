// Recording and streaming of the program feed.
// The program canvas + master audio go through the WebView's MediaRecorder
// (hardware-encoded where available). Chunks are handed to the Rust side,
// which writes them to disk, or pipes them into ffmpeg for HEVC, ProRes and streams.
import { invoke, isNative } from './bridge.js';

export const PLATFORMS = {
  youtube: { name: 'YouTube', server: 'rtmp://a.rtmp.youtube.com/live2' },
  facebook: { name: 'Facebook', server: 'rtmps://live-api-s.facebook.com:443/rtmp' },
  twitch: { name: 'Twitch', server: 'rtmp://live.twitch.tv/app' },
  custom: { name: 'Custom server', server: '' },
};

export function newDestination(platform = 'youtube', more = {}) {
  return { id: crypto.randomUUID(), platform, name: PLATFORMS[platform].name, server: PLATFORMS[platform].server, key: '', on: true, ...more };
}

/** Settings from before there could be several destinations held just one. */
export function destinationsFrom(s) {
  if (Array.isArray(s.destinations)) return s.destinations;
  if (!s.key && s.platform !== 'custom') return [];
  const platform = PLATFORMS[s.platform] ? s.platform : 'custom';
  return [newDestination(platform, { server: s.server || PLATFORMS[platform].server, key: s.key || '' })];
}

/** What's missing, in words for the operator; '' when it's ready. */
export function destinationProblem(d) {
  const url = (d.server || '').trim().toLowerCase();
  if (!url) return 'Add the server address.';
  if (!/^(rtmps?|srt):\/\//.test(url)) return 'The server address should start with rtmp://, rtmps:// or srt://.';
  if (!url.startsWith('srt://') && !(d.key || '').trim()) return 'Add the stream key.';
  return '';
}

/** The stream in one word, from its destinations: '' | connecting | live | reconnecting | failed. */
export function streamSummary(states) {
  const all = states.map((s) => s.state);
  if (!all.length) return '';
  if (all.includes('reconnecting')) return 'reconnecting';
  if (all.includes('live')) return 'live';
  return all.includes('connecting') ? 'connecting' : 'failed';
}

export const HEALTH = { good: 'Good', weak: 'Weak', struggling: 'Struggling' };

/** `quality`: how the connection is doing, from quality.rs. */
export function streamStateText(s, quality) {
  if (!s) return '';
  switch (s.state) {
    case 'connecting': return 'Connecting…';
    case 'live': {
      const live = s.drops ? `Live (reconnected ${s.drops}×)` : 'Live';
      if (!quality) return live;
      const lowered = quality.kbps < quality.max ? ` Quality lowered to ${quality.kbps.toLocaleString('en')} kbps.` : '';
      return `${live}. Connection: ${HEALTH[quality.health]}.${lowered}`;
    }
    case 'reconnecting': return `Reconnecting, try ${s.attempt}. ${s.reason}`;
    case 'failed': return `Couldn’t connect: ${s.reason}`;
    default: return '';
  }
}

/**
 * The bitrate to use for each destination: 60% of the upload speed, shared out, and no more
 * than the picture needs. 0 when even the lowest setting wouldn't fit. (Mac: UploadTest.suggest)
 */
export function suggestBitrate(uploadKbps, destinations, height) {
  const share = (uploadKbps * 0.6) / Math.max(1, destinations) - 160;
  const enough = height <= 720 ? 4500 : height <= 1080 ? 6000 : 20000;
  const kbps = Math.min(enough, Math.floor(share / 500) * 500);
  return kbps >= 1500 ? kbps : 0;
}

export const RECORD_FORMATS = {
  mp4: { name: 'MP4', ext: 'mp4' },
  hevc: { name: 'HEVC (H.265)', ext: 'mp4' },
  prores: { name: 'ProRes 422', ext: 'mov' },
};

/** Recording bitrate for a frame height, in bits a second. */
export const recordBitrate = (height) => (height >= 2160 ? 45_000_000 : height >= 1080 ? 16_000_000 : 10_000_000);

export function streamUrl(server, key) {
  const s = (server || '').trim().replace(/\/+$/, '');
  const k = (key || '').trim();
  if (!s) return '';
  if (!k || s.startsWith('srt://')) return s;
  return `${s}/${k}`;
}

function pickMime(list) {
  return list.find((m) => window.MediaRecorder && MediaRecorder.isTypeSupported(m)) || '';
}

class Job {
  constructor(name, chunkCmd) {
    this.name = name;
    this.chunkCmd = chunkCmd;
    this.recorder = null;
    this.chain = Promise.resolve();
    this.startedAt = 0;
    this.failed = null;
    this.localChunks = [];
    this.waiting = 0; // bytes not yet written
    this.gen = 0; // which of the stream's encoders this is for (streams.rs)
  }

  get running() {
    return Boolean(this.recorder);
  }

  start(stream, mime, opts, timeslice) {
    this.failed = null;
    this.recorder = new MediaRecorder(stream, { mimeType: mime, ...opts });
    this.recorder.ondataavailable = (e) => {
      if (!e.data.size) return;
      if (!isNative) {
        this.localChunks.push(e.data);
        return;
      }
      // Keep chunks in order: each write waits for the previous one.
      this.waiting += e.data.size;
      if (this.waiting > 300_000_000) this.failed ??= 'this computer can’t keep up. Choose a smaller picture size or another format.';
      this.chain = this.chain
        .then(() => e.data.arrayBuffer())
        .then((buf) => invoke(this.chunkCmd, new Uint8Array(buf), { headers: { gen: String(this.gen) } }))
        .catch((err) => {
          this.failed ??= String(err);
        })
        .finally(() => { this.waiting -= e.data.size; });
    };
    this.recorder.start(timeslice);
    this.startedAt = Date.now();
  }

  async stop() {
    const rec = this.recorder;
    if (!rec) return;
    this.recorder = null;
    await new Promise((resolve) => {
      rec.addEventListener('stop', resolve, { once: true });
      rec.stop();
    });
    rec.stream.getVideoTracks().forEach((t) => t.stop()); // its own copy of Program; the sound is shared
    await this.chain;
  }
}

export class Outputs {
  /**
   * @param {() => HTMLCanvasElement} getCanvas program canvas at output resolution
   * @param {() => MediaStream} getAudio master audio stream
   */
  constructor(getCanvas, getAudio, getSettings) {
    this.getCanvas = getCanvas;
    this.getAudio = getAudio;
    this.getSettings = getSettings;
    this.rec = new Job('record', 'rec_chunk');
    this.live = new Job('stream', 'stream_chunk');
    this.recPath = '';
    this.states = new Map(); // destination id -> { state, attempt, drops, reason }
    this.restarts = 0;
    this.next = null; // a second recording, for an encoder at another quality
    this.quality = null; // { health, kbps, max }
    this.onChange = () => {};
  }

  mediaStream() {
    const fps = Number(this.getSettings().fps) || 30;
    const video = this.getCanvas().captureStream(fps);
    const tracks = [...video.getVideoTracks(), ...this.getAudio().getAudioTracks()];
    return new MediaStream(tracks);
  }

  async startRecording() {
    const s = this.getSettings();
    const format = RECORD_FORMATS[s.recordFormat] ? s.recordFormat : 'mp4';
    const encoded = format !== 'mp4' && isNative;
    const height = this.getCanvas().height;
    // HEVC and ProRes are made by ffmpeg from a high-quality copy.
    const mime = pickMime(encoded ? ['video/webm;codecs=h264,opus', 'video/webm;codecs=vp8,opus', 'video/webm'] : [
      'video/mp4;codecs=avc1.640028,mp4a.40.2',
      'video/mp4;codecs=avc1,opus',
      'video/mp4',
      'video/webm;codecs=h264,opus',
      'video/webm;codecs=vp9,opus',
      'video/webm',
    ]);
    if (!mime) throw new Error('Recording is not supported by this WebView2 version.');
    const ext = encoded ? RECORD_FORMATS[format].ext : mime.startsWith('video/mp4') ? 'mp4' : 'webm';
    const bitrate = recordBitrate(height);
    const d = new Date();
    const pad = (n) => String(n).padStart(2, '0');
    const fileName = `AetherCast-${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}_${pad(d.getHours())}-${pad(d.getMinutes())}-${pad(d.getSeconds())}.${ext}`;
    this.recPath = await invoke('rec_start', {
      fileName,
      folder: s.recordFolder || null,
      encoded: encoded ? { format, kbps: bitrate / 1000, fps: Number(s.fps) || 30, ffmpeg: s.ffmpeg || null } : null,
    });
    this.rec.localChunks = [];
    this.rec.ext = ext;
    this.rec.start(this.mediaStream(), mime, { videoBitsPerSecond: encoded ? Math.max(bitrate * 2, 40_000_000) : bitrate, audioBitsPerSecond: 192_000 }, 1000);
    this.onChange();
  }

  async stopRecording() {
    await this.rec.stop();
    const path = await invoke('rec_stop');
    if (!isNative && this.rec.localChunks.length) {
      // Browser preview: download the file instead.
      const a = document.createElement('a');
      a.href = URL.createObjectURL(new Blob(this.rec.localChunks));
      a.download = this.recPath.split('/').pop();
      a.click();
    }
    this.onChange();
    return path || this.recPath;
  }

  /** The destinations that are switched on. */
  get destinations() {
    return destinationsFrom(this.getSettings()).filter((d) => d.on);
  }

  get streamState() {
    return this.live.running ? streamSummary([...this.states.values()]) : '';
  }

  async startStreaming({ again = false } = {}) {
    const s = this.getSettings();
    const to = this.destinations;
    if (!to.length) throw new Error('Add somewhere to stream to in Settings › Streaming first.');
    for (const d of to) {
      const problem = destinationProblem(d);
      if (problem) throw new Error(`${d.name}: ${problem}`);
    }
    const mime = pickMime(['video/webm;codecs=h264,opus', 'video/webm;codecs=vp8,opus', 'video/webm;codecs=vp9,opus', 'video/webm']);
    if (!mime) throw new Error('Streaming is not supported by this WebView2 version.');
    if (!again) this.restarts = 0;
    this.states = new Map(to.map((d) => [d.id, { state: again ? 'reconnecting' : 'connecting', attempt: 1, drops: 0, reason: '' }]));
    const bitrate = Number(s.bitrate) || 4500;
    await invoke('stream_start', {
      destinations: to.map((d) => ({ id: d.id, url: streamUrl(d.server, d.key), key: (d.key || '').trim() })),
      bitrateKbps: bitrate,
      fps: Number(s.fps) || 30,
      wasLive: again,
      automatic: s.autoQuality !== false,
      ffmpeg: s.ffmpeg || null,
    });
    const since = this.live.startedAt;
    this.live.gen = 0;
    this.quality = { health: 'good', kbps: bitrate, max: bitrate };
    this.recordOpts = [mime, { videoBitsPerSecond: Math.max(10_000_000, bitrate * 2500), audioBitsPerSecond: 192_000 }, 200];
    // High-quality intermediate; ffmpeg re-encodes to H.264 at the chosen bitrate.
    this.live.start(this.mediaStream(), ...this.recordOpts);
    if (again) this.live.startedAt = since;
    this.onChange();
  }

  /**
   * The quality is changing: record Program a second time for the new encoder. Both run for
   * about a second, until the new one has its first picture (streams.rs).
   */
  async nextRecording(gen) {
    if (!this.live.running || this.next?.gen === gen || this.live.gen === gen) return;
    await this.dropNext();
    const next = new Job('stream', 'stream_chunk');
    next.gen = gen;
    this.next = next;
    await invoke('stream_prepare', { gen });
    if (this.next === next && this.live.running) next.start(this.mediaStream(), ...this.recordOpts);
  }

  /** The new encoder is on air: the recording before it has done its work. */
  async swapped(gen) {
    if (this.next?.gen !== gen) return;
    const old = this.live;
    this.live = this.next;
    this.next = null;
    this.live.startedAt = old.startedAt;
    await old.stop();
  }

  async dropNext() {
    const next = this.next;
    this.next = null;
    await next?.stop();
  }

  async stopStreaming() {
    await this.dropNext();
    await this.live.stop();
    this.quality = null;
    await invoke('stream_stop');
    this.states.clear();
    this.onChange();
  }

  /** News from one destination. True when none is left trying, so the stream is over. */
  streamReport({ id, ...state }) {
    if (!this.live.running || !this.states.has(id)) return false;
    this.states.set(id, state);
    return streamSummary([...this.states.values()]) === 'failed';
  }

  /**
   * The encoder itself stopped (rare: a graphics driver reset, out of memory). Starts
   * everything again. False when it keeps happening.
   */
  async restartStream() {
    if (!this.live.running) return true;
    await this.dropNext();
    await this.live.stop();
    await invoke('stream_stop');
    if (++this.restarts > 5) {
      this.states.clear();
      return false;
    }
    await this.startStreaming({ again: true });
    return true;
  }
}
