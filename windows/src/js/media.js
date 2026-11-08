// Stored slide images (imported PDF / PowerPoint pages, images from service
// files). The desktop app keeps them in the app-data folder via Rust; the
// browser preview uses Cache Storage, which every window of the page shares.
import { invoke, isNative } from './bridge.js';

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
