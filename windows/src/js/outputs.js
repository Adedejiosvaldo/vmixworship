// Recording and streaming of the program feed.
// The program canvas + master audio go through the WebView's MediaRecorder
// (hardware-encoded where available). Chunks are handed to the Rust side,
// which writes them to disk or pipes them into ffmpeg for RTMP/SRT.
import { invoke, isNative } from './bridge.js';

export const PLATFORMS = {
  youtube: { server: 'rtmp://a.rtmp.youtube.com/live2' },
  facebook: { server: 'rtmps://live-api-s.facebook.com:443/rtmp' },
  twitch: { server: 'rtmp://live.twitch.tv/app' },
  custom: { server: '' },
};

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
      this.chain = this.chain
        .then(() => e.data.arrayBuffer())
        .then((buf) => invoke(this.chunkCmd, new Uint8Array(buf)))
        .catch((err) => {
          this.failed = String(err);
        });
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
    this.onChange = () => {};
  }

  mediaStream() {
    const fps = Number(this.getSettings().fps) || 30;
    const video = this.getCanvas().captureStream(fps);
    const tracks = [...video.getVideoTracks(), ...this.getAudio().getAudioTracks()];
    return new MediaStream(tracks);
  }

  async startRecording() {
    const mime = pickMime([
      'video/mp4;codecs=avc1.640028,mp4a.40.2',
      'video/mp4;codecs=avc1,opus',
      'video/mp4',
      'video/webm;codecs=h264,opus',
      'video/webm;codecs=vp9,opus',
      'video/webm',
    ]);
    if (!mime) throw new Error('Recording is not supported by this WebView2 version.');
    const ext = mime.startsWith('video/mp4') ? 'mp4' : 'webm';
    const d = new Date();
    const pad = (n) => String(n).padStart(2, '0');
    const fileName = `AetherCast-${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}_${pad(d.getHours())}-${pad(d.getMinutes())}-${pad(d.getSeconds())}.${ext}`;
    this.recPath = await invoke('rec_start', { fileName });
    this.rec.localChunks = [];
    this.rec.ext = ext;
    this.rec.start(this.mediaStream(), mime, { videoBitsPerSecond: 12_000_000, audioBitsPerSecond: 192_000 }, 1000);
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

  async startStreaming() {
    const s = this.getSettings();
    const url = streamUrl(s.server, s.key);
    if (!url) throw new Error('Add your stream server and key in Settings first.');
    const mime = pickMime(['video/webm;codecs=vp8,opus', 'video/webm;codecs=vp9,opus', 'video/webm']);
    if (!mime) throw new Error('Streaming is not supported by this WebView2 version.');
    await invoke('stream_start', { url, bitrateKbps: Number(s.bitrate) || 4500, ffmpeg: s.ffmpeg || null });
    // High-quality intermediate; ffmpeg re-encodes to H.264 at the chosen bitrate.
    this.live.start(this.mediaStream(), mime, { videoBitsPerSecond: 10_000_000, audioBitsPerSecond: 192_000 }, 200);
    this.onChange();
  }

  async stopStreaming() {
    await this.live.stop();
    await invoke('stream_stop');
    this.onChange();
  }

  /** ffmpeg exited on its own (wrong key, network loss). */
  async streamEnded() {
    if (!this.live.running) return;
    await this.live.stop();
    this.onChange();
  }
}
