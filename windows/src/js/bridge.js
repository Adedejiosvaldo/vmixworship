// Thin wrapper over the Tauri API. When the pages are opened in a normal
// browser (for UI work: `npm run preview`) it falls back to BroadcastChannel,
// localStorage and a few sample verses so everything still renders.

const T = globalThis.__TAURI__;
export const isNative = Boolean(T);

// Also used in the desktop app: the stage preview inside the main window is an
// iframe without Tauri access, and it listens here.
const channel = new BroadcastChannel('aethercast');
channel.unref?.(); // Node (unit tests) only: don't keep the process alive

export function invoke(cmd, args) {
  if (isNative) return T.core.invoke(cmd, args);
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
    case 'stream_stop':
    case 'close_output':
    case 'open_recordings_folder':
      return null;
    case 'rec_stop':
      return null;
    case 'stream_start':
      throw new Error('Streaming needs the desktop app.');
    default:
      throw new Error(`no mock for ${cmd}`);
  }
}
