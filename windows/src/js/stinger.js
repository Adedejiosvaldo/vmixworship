// A stinger: a short clip that plays over a change, which happens halfway through it
// (Mac Stinger.swift). FFmpeg turns the clip into still frames once (src-tauri/src/clips.rs),
// so the T-bar, Program and the recording all show the same frame at the same point.
import { invoke } from './bridge.js';
import { loadMediaBlob } from './media.js';

export const STINGER_FPS = 30;

export class Stinger {
  constructor(frames, info) {
    this.frames = frames;
    this.info = info; // { name, folder, count }
  }

  get durationMs() {
    return (this.frames.length / STINGER_FPS) * 1000;
  }

  /** The frame for a point in the transition, 0..1. */
  at(p) {
    return this.frames[Math.round(Math.min(1, Math.max(0, p)) * (this.frames.length - 1))];
  }

  close() {
    this.frames.forEach((f) => f.close?.());
  }
}

/** Loads a clip that was imported before. */
export async function loadStinger(info) {
  const frames = [];
  for (let n = 1; n <= info.count; n++) {
    const blob = await loadMediaBlob(`${info.folder}/${String(n).padStart(3, '0')}.png`);
    if (!blob) throw new Error('The stinger’s frames are missing. Choose the clip again.');
    frames.push(await createImageBitmap(blob, { premultiplyAlpha: 'premultiply' }));
  }
  if (!frames.length) throw new Error('That file has no video AetherCast can use as a stinger.');
  return new Stinger(frames, info);
}

/** Asks for a clip and imports it. Null when nothing was chosen. */
export async function chooseStinger(ffmpeg, working) {
  const path = await invoke('pick_open', { title: 'Choose a short stinger clip, up to 4 seconds', filters: [{ name: 'Video', extensions: ['mov', 'webm', 'mp4', 'mkv'] }], directory: null });
  if (!path) return null;
  working?.();
  const folder = `stinger-${Date.now().toString(36)}`;
  const count = await invoke('stinger_import', { path, folder, ffmpeg: ffmpeg || null });
  return loadStinger({ name: String(path).split(/[\\/]/).pop().replace(/\.[^.]+$/, ''), folder, count });
}
