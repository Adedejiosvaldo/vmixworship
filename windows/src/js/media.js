// Stored slide images (imported PDF / PowerPoint pages, images from service
// files). The desktop app keeps them in the app-data folder via Rust; the
// browser preview uses Cache Storage, which every window of the page shares.
import { fileSrc, invoke, isNative } from './bridge.js';

const CACHE = 'aethercast-media';
const bitmaps = new Map(); // name -> ImageBitmap
const pending = new Map(); // name -> Promise<ImageBitmap|null>
const urls = new Map(); // name -> object URL

export async function saveMedia(name, blob) {
  if (isNative) {
    const bytes = new Uint8Array(await blob.arrayBuffer());
    await invoke('media_save', bytes, { headers: { 'x-name': name } });
  } else {
    const cache = await caches.open(CACHE);
    await cache.put(`/media/${name}`, new Response(blob, { headers: { 'content-type': blob.type || 'image/jpeg' } }));
  }
  return name;
}

export async function loadMediaBlob(name) {
  if (isNative) {
    const buf = await invoke('media_load', { name });
    return new Blob([buf], { type: name.endsWith('.png') ? 'image/png' : 'image/jpeg' });
  }
  const cache = await caches.open(CACHE);
  const res = await cache.match(`/media/${name}`);
  return res ? res.blob() : null;
}

/** Loads (once) and returns a promise of the decoded image. */
export function loadBitmap(name) {
  if (bitmaps.has(name)) return Promise.resolve(bitmaps.get(name));
  if (!pending.has(name)) {
    pending.set(name, loadMediaBlob(name)
      .then((blob) => (blob ? createImageBitmap(blob) : null))
      .then((bmp) => {
        if (bmp) bitmaps.set(name, bmp);
        return bmp;
      })
      .catch(() => null));
  }
  return pending.get(name);
}

/** For render loops: the image if it's ready, otherwise null (and starts loading it). */
export function bitmapNow(name) {
  if (!name) return null;
  const bmp = bitmaps.get(name);
  if (!bmp) loadBitmap(name);
  return bmp || null;
}

export async function mediaUrl(name) {
  if (urls.has(name)) return urls.get(name);
  const blob = await loadMediaBlob(name);
  if (!blob) return '';
  const url = URL.createObjectURL(blob);
  urls.set(name, url);
  return url;
}

export const VIDEO_EXTENSIONS = ['mp4', 'm4v', 'mov', 'webm', 'mkv'];
export const isVideoName = (name) => VIDEO_EXTENSIONS.includes(String(name).split('.').pop().toLowerCase());

/** Asks for a video file and copies it into the media store. Returns { name, title } or null. */
export async function importVideo(title = 'Choose a video') {
  const path = await invoke('pick_open', { title, filters: [{ name: 'Video', extensions: VIDEO_EXTENSIONS }] });
  if (!path) return null;
  const base = String(path).split(/[\\/]/).pop().replace(/^browser:/, '').replace(/:\d+$/, '');
  const ext = (base.split('.').pop() || 'mp4').toLowerCase();
  const name = `videos/${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}.${VIDEO_EXTENSIONS.includes(ext) ? ext : 'mp4'}`;
  await invoke('media_import', { path, name });
  return { name, title: base.replace(/\.[^.]+$/, '') };
}

/** A URL a <video> can play a stored video from: streamed from disk in the app. */
export async function videoUrl(name) {
  if (urls.has(name)) return urls.get(name);
  if (!isNative) return mediaUrl(name);
  const url = fileSrc(await invoke('media_file', { name }));
  urls.set(name, url);
  return url;
}

export async function mediaToDataUrl(name) {
  const blob = await loadMediaBlob(name);
  if (!blob) return '';
  return new Promise((resolve) => {
    const r = new FileReader();
    r.onload = () => resolve(r.result);
    r.readAsDataURL(blob);
  });
}

export function newMediaFolder(prefix = 'deck') {
  return `${prefix}-${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`;
}

/** Saves a data: URL image (from a service file) and returns its media name. */
export async function saveDataUrl(dataUrl, folder, index) {
  const blob = await (await fetch(dataUrl)).blob();
  const ext = blob.type === 'image/png' ? 'png' : 'jpg';
  return saveMedia(`${folder}/${String(index + 1).padStart(3, '0')}.${ext}`, blob);
}
