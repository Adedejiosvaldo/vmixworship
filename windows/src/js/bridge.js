// Thin wrapper over the Tauri API. When the pages are opened in a normal
// browser (for UI work: `npm run preview`) it falls back to BroadcastChannel,
// localStorage and a few sample verses so everything still renders.

const T = globalThis.__TAURI__;
export const isNative = Boolean(T);

// Also used in the desktop app: the stage preview inside the main window is an
// iframe without Tauri access, and it listens here.
const channel = new BroadcastChannel('aethercast');
channel.unref?.(); // Node (unit tests) only: don't keep the process alive

export function invoke(cmd, args, options) {
  if (isNative) return T.core.invoke(cmd, args, options);
  return mock(cmd, args);
}

export function emit(event, payload) {
  channel.postMessage({ event, payload: structuredClone(payload) });
  if (isNative) return T.event.emit(event, payload);
  return Promise.resolve();
}

export function listen(event, handler) {
  // Messages may arrive twice in the desktop app (Tauri event + channel);
  // every handler here just applies the latest state, so that's harmless.
  channel.addEventListener('message', (m) => {
    if (m.data?.event === event) handler(m.data.payload);
  });
  if (isNative) return T.event.listen(event, (e) => handler(e.payload));
  return Promise.resolve(() => {});
}

/** A URL the page can stream a file on disk from (Tauri asset protocol). */
export function fileSrc(path) {
  return isNative ? T.core.convertFileSrc(path) : URL.createObjectURL(picked.get(path));
}

let versionPromise;
/** The app's version (from tauri.conf.json). */
export function appVersion() {
  versionPromise ??= isNative ? T.app.getVersion().catch(() => 'dev') : Promise.resolve('preview');
  return versionPromise;
}

// ---- storage helpers

export async function loadData(name, fallback) {
  try {
    const json = await invoke('data_load', { name });
    return json ? JSON.parse(json) : fallback;
  } catch {
    return fallback;
  }
}

const saveTimers = {};
/** Debounced save so dragging a slider doesn't hammer the disk. */
export function saveData(name, value) {
  clearTimeout(saveTimers[name]);
  saveTimers[name] = setTimeout(() => {
    invoke('data_save', { name, json: JSON.stringify(value) }).catch((e) => console.warn('save failed', name, e));
  }, 400);
}

// ---- browser fallback

const SAMPLE = {
  'John 3': [
    [16, 'For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.'],
    [17, 'For God sent not his Son into the world to condemn the world; but that the world through him might be saved.'],
  ],
  'Psalms 23': [
    [1, 'The LORD is my shepherd; I shall not want.'],
    [2, 'He maketh me to lie down in green pastures: he leadeth me beside the still waters.'],
    [3, "He restoreth my soul: he leadeth me in the paths of righteousness for his name's sake."],
    [4, 'Yea, though I walk through the valley of the shadow of death, I will fear no evil: for thou art with me; thy rod and thy staff they comfort me.'],
  ],
  'Romans 8': [[28, 'And we know that all things work together for good to them that love God, to them who are the called according to his purpose.']],
};

async function mock(cmd, args = {}) {
  switch (cmd) {
    case 'data_load':
      return localStorage.getItem(`ac.${args.name}`);
    case 'data_save':
      localStorage.setItem(`ac.${args.name}`, args.json);
      return null;
    case 'bible_translations':
      return ['KJV'];
    case 'bible_added':
      return JSON.parse(localStorage.getItem('mock-bibles') || '[]');
    case 'ptz_send':
      (globalThis.mockPtz ??= []).push(args);
      return null;
    case 'bible_all':
      return Object.entries(SAMPLE).flatMap(([k, rows]) => rows.map(([verse, text]) => ({ book: k.replace(/ \d+$/, ''), chapter: Number(k.match(/\d+$/)[0]), verse, text })));
    // localStorage 'mock-listen' = '1' hears a few lines over and over.
    case 'listen_ready':
      return Boolean(localStorage.getItem('mock-listen'));
    case 'listen_start': {
      const lines = ['Good morning church, please turn with me to John chapter 3', 'Good morning church, please turn with me to John chapter 3 verse 16.', 'And remember, he maketh me to lie down in green pastures, he leadeth me beside the still waters.'];
      let n = 0;
      globalThis.mockHeard = setInterval(() => channel.dispatchEvent(new MessageEvent('message', { data: { event: 'heard', payload: { text: lines[n % 3], done: n++ % 3 > 0 } } })), 1200);
      return null;
    }
    case 'listen_stop':
      clearInterval(globalThis.mockHeard);
      return null;
    case 'font_families':
      return ['Arial', 'Avenir Next', 'Futura', 'Georgia', 'Helvetica Neue', 'Optima'];
    case 'update_latest':
      return { tag_name: 'v9.0.0', html_url: 'https://github.com/Adedejiosvaldo/vmixworship/releases', assets: [] };
    case 'listen_push':
      return null;
    case 'listen_download':
      throw new Error('Listening needs the desktop app.');
    case 'bible_verse_counts':
      return Object.entries(SAMPLE).map(([k, rows]) => [k.replace(/ \d+$/, ''), Number(k.match(/\d+$/)[0]), Math.max(...rows.map(([v]) => v))]);
    case 'lyrics_search': // localStorage 'mock-lyrics' = '1' answers with a hymn
      if (!localStorage.getItem('mock-lyrics')) throw new Error('Online lyrics need the desktop app.');
      return [{ id: 1, trackName: 'Blessed Assurance', artistName: 'Fanny Crosby', albumName: 'Hymns', plainLyrics: 'Blessed assurance, Jesus is mine\nO what a foretaste of glory divine\n\nThis is my story, this is my song\nPraising my Savior all the day long\n\nPerfect submission, all is at rest\nI in my Savior am happy and blest\n\nThis is my story, this is my song\nPraising my Savior all the day long' }];
    case 'lyrics_tidy':
      return args.text;
    case 'easyworship_folder':
      return null;
    case 'songs_import':
    case 'planning_get':
      throw new Error('This needs the desktop app.');
    case 'stinger_import': // draws one: a brass band crossing the frame
      return mockStinger(args.folder);
    case 'video_allow':
    case 'web_open':
    case 'web_close':
    case 'web_screen':
    case 'web_media':
      return null;
    case 'deck_pdf':
      return args.path;
    case 'deck_done':
      return null;
    case 'pick_files':
      return [await browserPick(args.filters)].filter(Boolean);
    case 'bible_import':
    case 'bible_remove':
    case 'bible_online_list':
    case 'bible_online_add':
    case 'bible_online_chapter':
      throw new Error('Adding Bibles needs the desktop app.');
    case 'qr_matrix':
      if (localStorage.getItem('mock-qr')) return JSON.parse(localStorage.getItem('mock-qr'));
      throw new Error('QR codes need the desktop app.');
    case 'bible_books': {
      const { CANONICAL_BOOKS } = await import('./bible-ref.js');
      return CANONICAL_BOOKS.map((name, i) => ({ id: i + 1, name, testament: i < 39 ? 'OT' : 'NT', chapters: 150 }));
    }
    case 'bible_passage': {
      const rows = SAMPLE[`${args.book} ${args.chapter}`] || [];
      return rows.filter(([v]) => v >= args.start && v <= args.end)
        .map(([verse, text]) => ({ book: args.book, chapter: args.chapter, verse, text }));
    }
    case 'bible_search': {
      const q = args.text.toLowerCase();
      return Object.entries(SAMPLE).flatMap(([k, rows]) => rows
        .filter(([, t]) => t.toLowerCase().includes(q))
        .map(([verse, text]) => ({ book: k.replace(/ \d+$/, ''), chapter: Number(k.match(/\d+$/)[0]), verse, text })));
    }
    case 'list_monitors':
      return [{ index: 0, name: 'Browser', width: screen.width, height: screen.height, primary: true }];
    case 'open_output':
      window.open(args.kind === 'foh' ? 'output.html' : 'stage.html', args.kind, 'width=960,height=540');
      return null;
    case 'ffmpeg_check':
      throw new Error('Streaming needs the desktop app.');
    case 'rec_start':
      return `Downloads/${args.fileName}`;
    case 'rec_chunk':
    case 'stream_chunk':
    case 'stream_prepare':
    case 'stream_stop':
    case 'close_output':
    case 'open_recordings_folder':
      return null;
    case 'rec_stop':
      return null;
    case 'stream_start':
      // localStorage 'mock-stream' = '1' pretends every place answers.
      if (!localStorage.getItem('mock-stream')) throw new Error('Streaming needs the desktop app.');
      setTimeout(() => args.destinations.forEach((d) => channel.dispatchEvent(new MessageEvent('message', { data: { event: 'stream-state', payload: { id: d.id, state: 'live', attempt: 0, drops: 0, reason: '' } } }))), 500);
      return null;
    case 'upload_speed':
      // localStorage 'mock-upload' is a speed in kbps.
      await new Promise((r) => { setTimeout(r, 600); });
      if (!localStorage.getItem('mock-upload')) throw new Error('The test didn’t finish. Check your internet connection.');
      return Number(localStorage.getItem('mock-upload'));
    case 'pick_open':
      return browserPick(args.filters);
    case 'pick_save':
      return `browser-save:${args.fileName}`;
    case 'pick_folder':
      return null;
    case 'file_read_text': {
      const f = picked.get(args.path);
      if (!f) throw new Error('File not found');
      return f.text();
    }
    case 'file_read_bytes': {
      const f = picked.get(args.path);
      if (!f) throw new Error('File not found');
      return f.arrayBuffer();
    }
    case 'file_write_text': {
      const a = document.createElement('a');
      a.href = URL.createObjectURL(new Blob([args.text], { type: 'application/json' }));
      a.download = args.path.replace(/^browser-save:/, '');
      a.click();
      return null;
    }
    case 'file_mtime':
      return null;
    case 'media_import': {
      const f = picked.get(args.path);
      if (!f) throw new Error('File not found');
      const cache = await caches.open('aethercast-media');
      await cache.put(`/media/${args.name}`, new Response(f, { headers: { 'content-type': f.type || 'video/mp4' } }));
      return null;
    }
    case 'cpu_usage':
      return 0;
    // NDI needs the desktop app. localStorage 'mock-ndi' = '1' shows the installed screens.
    case 'ndi_info':
      return localStorage.getItem('mock-ndi') ? { available: true, version: 'preview', path: null } : { available: false, version: null, path: null };
    case 'ndi_sources':
      return localStorage.getItem('mock-ndi') ? ['STUDIO-PC (Camera 1)', 'FOH-LAPTOP (OBS)'] : [];
    case 'ndi_set_addresses':
    case 'ndi_send_stop':
    case 'ndi_receive_stop':
    case 'ndi_receive_status':
      return null;
    case 'ndi_send_start':
    case 'ndi_receive_start':
      throw new Error('NDI needs the desktop app');
    default:
      throw new Error(`no mock for ${cmd}`);
  }
}

async function mockStinger(folder) {
  const cache = await caches.open('aethercast-media');
  const c = new OffscreenCanvas(640, 360);
  const ctx = c.getContext('2d');
  for (let n = 1; n <= 30; n++) {
    ctx.clearRect(0, 0, 640, 360);
    ctx.fillStyle = 'rgba(201,161,89,0.95)';
    ctx.fillRect(-900 + (n - 1) * 60, 0, 900, 360);
    await cache.put(`/media/${folder}/${String(n).padStart(3, '0')}.png`, new Response(await c.convertToBlob()));
  }
  return 30;
}

// Browser preview: a hidden file input stands in for the native open dialog.
const picked = new Map();
function browserPick(filters = []) {
  return new Promise((resolve) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = filters.flatMap((f) => f.extensions.map((e) => `.${e}`)).join(',');
    input.onchange = () => {
      const file = input.files[0];
      if (!file) return resolve(null);
      const key = `browser:${file.name}:${Date.now()}`;
      picked.set(key, file);
      resolve(key);
    };
    input.click();
  });
}
