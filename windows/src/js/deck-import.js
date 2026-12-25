// Sermon decks from PDF and PowerPoint: each page becomes a picture in the media store.
// PowerPoint files are turned into a PDF first (src-tauri/src/decks.rs).
import { invoke } from './bridge.js';
import { newMediaFolder, saveMedia } from './media.js';

const WIDTH = 1920;
const HEIGHT = 1080;
const VENDOR = new URL('../vendor/pdfjs/', import.meta.url).href;

/** Draws every page of a PDF and stores it. Returns [{ label, text, media }]. */
export async function pagesFromPdf(data, onProgress = () => {}) {
  const pdfjs = await import('../vendor/pdfjs/pdf.min.js');
  pdfjs.GlobalWorkerOptions.workerSrc = `${VENDOR}pdf.worker.min.js`;
  const task = pdfjs.getDocument({
    data, cMapUrl: `${VENDOR}cmaps/`, cMapPacked: true, standardFontDataUrl: `${VENDOR}standard_fonts/`, wasmUrl: `${VENDOR}wasm/`,
    useWasm: false, isEvalSupported: false, enableXfa: false,
  });
  const doc = await task.promise;
  const folder = newMediaFolder('deck');
  const slides = [];
  try {
    for (let n = 1; n <= doc.numPages; n++) {
      onProgress(n, doc.numPages);
      const page = await doc.getPage(n);
      const size = page.getViewport({ scale: 1 });
      const viewport = page.getViewport({ scale: Math.min(WIDTH / size.width, HEIGHT / size.height) });
      const canvas = document.createElement('canvas');
      canvas.width = Math.round(viewport.width);
      canvas.height = Math.round(viewport.height);
      await page.render({ canvas, viewport, background: '#fff' }).promise;
      const blob = await new Promise((r) => canvas.toBlob(r, 'image/jpeg', 0.92));
      const media = await saveMedia(`${folder}/${String(n).padStart(3, '0')}.jpg`, blob);
      slides.push({ label: `Slide ${n}`, text: '', media });
      page.cleanup();
    }
  } finally {
    task.destroy();
  }
  return slides;
}

/** Asks for a deck. Returns { title, slides }, or null if nothing was chosen. */
export async function importDeck(onProgress) {
  const path = await invoke('pick_open', {
    title: 'Choose a sermon deck', filters: [{ name: 'PDF or PowerPoint', extensions: ['pdf', 'pptx', 'ppt', 'ppsx', 'pps', 'key'] }], directory: null,
  });
  if (!path) return null;
  const title = String(path).split(/[\\/]/).pop().replace(/^browser:/, '').replace(/:\d+$/, '').replace(/\.[^.]+$/, '');
  onProgress?.(0, 0);
  const pdf = await invoke('deck_pdf', { path });
  try {
    const slides = await pagesFromPdf(new Uint8Array(await invoke('file_read_bytes', { path: pdf })), onProgress);
    if (!slides.length) throw new Error('That deck has no pages.');
    return { title, slides };
  } catch (e) {
    if (e?.name === 'PasswordException') throw new Error('That PDF has a password. Save a copy without one, then import it.');
    if (e?.name === 'InvalidPDFException') throw new Error('That file isn’t a PDF AetherCast can read.');
    throw e;
  } finally {
    if (pdf !== path) invoke('deck_done', { path: pdf });
  }
}
