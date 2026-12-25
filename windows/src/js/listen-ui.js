// "Listen for Verses" in the Bible dock: what happens to verses mentioned, and what's being heard.
// The last few stay as buttons to go back to; those only ever go to Preview.
import { chooseMic, listening, onListening, toggleListening } from './listen.js';
import { saveSettings, settings } from './store.js';
import { el, icon, popMenu, segmented } from './ui.js';

let node;
const HINTS = {
  suggest: 'Verses the preacher mentions appear here. Click one to put it in Preview.',
  preview: 'Goes to verses the preacher mentions, ready in Preview.',
  live: 'Verses the preacher names go straight on the screen.',
};

/** The bar. The same one is reused, so new suggestions don't disturb what's being typed. */
export function listenBar(cue) {
  if (!node) {
    node = el('div', 'listen');
    onListening(() => render(cue));
    render(cue);
  }
  return node;
}

function render(cue) {
  const { starting, problem, finder } = listening;
  const on = listening.on && listening.verses; // listening for captions alone doesn't count
  const main = el('button', `btn${on ? ' sel' : ''}`, [icon('wave'), on ? 'Listening' : starting ? 'Starting…' : 'Listen for Verses']);
  main.title = on ? 'Stop listening' : 'Find the verses the preacher mentions. Speech stays on this PC.';
  main.setAttribute('aria-pressed', String(on));
  main.disabled = starting;
  main.addEventListener('click', toggleListening);
  const more = el('button', 'plain-btn', ['Microphone', icon('chevDown', 'chev')]);
  more.addEventListener('click', async () => {
    const mics = ((await navigator.mediaDevices?.enumerateDevices?.().catch(() => [])) || []).filter((d) => d.kind === 'audioinput' && d.deviceId && !['default', 'communications'].includes(d.deviceId));
    popMenu(more, [
      { label: 'Default microphone', checked: !settings.listenMic, action: () => chooseMic('') },
      ...mics.map((d) => ({ label: d.label || 'Microphone', checked: settings.listenMic === d.deviceId, action: () => chooseMic(d.deviceId) })),
      '-',
      { label: 'Recognise Quoted Verses', checked: settings.listenQuotes !== false, action: () => { settings.listenQuotes = settings.listenQuotes === false; saveSettings(); } },
      { label: 'Clear Suggestions', disabled: !finder?.suggestions.length, action: () => { finder.suggestions = []; render(cue); } },
    ]);
  });
  const mode = segmented([
    { value: 'suggest', label: 'Suggest', title: 'List verses here' },
    { value: 'preview', label: 'Preview', title: 'Go to each verse, ready in Preview' },
    { value: 'live', label: 'Live', title: 'Also put verses that are named on the screen. Quoted verses stop at Preview.' },
  ], settings.listenMode, (v) => { settings.listenMode = v; saveSettings(); render(cue); });
  mode.setAttribute('aria-label', 'When a verse is mentioned');
  const rows = [el('div', 'row', [main, mode, more])];
  if (problem) rows.push(el('p', 'hint bad', problem));
  if (on) rows.push(el('p', 'hint said', finder?.caption ? `“…${finder.caption.replace('\n', ' ')}”` : HINTS[settings.listenMode]));
  if (finder?.suggestions.length) {
    rows.push(el('div', 'heard', finder.suggestions.map((s) => {
      const b = el('button', 'btn', [el('span', 'how', s.quoted ? 'Quoted' : 'Heard'), el('b', null, s.citation)]);
      b.title = `“…${s.heard.slice(-80)}”\nClick to put it in Preview.`;
      b.addEventListener('click', () => cue(s.passage));
      b.addEventListener('contextmenu', (e) => {
        e.preventDefault();
        popMenu({ x: e.clientX, y: e.clientY }, [{ label: 'Dismiss', action: () => { finder.dismiss(s.id); render(cue); } }]);
      });
      return b;
    })));
  }
  node.replaceChildren(...rows);
}
