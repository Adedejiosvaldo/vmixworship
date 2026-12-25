// "Listen for Verses" in the Bible dock: suggestions appear, one click puts one in Preview.
import { chooseMic, listening, onListening, toggleListening } from './listen.js';
import { saveSettings, settings } from './store.js';
import { el, icon, popMenu } from './ui.js';

let node;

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
  const { on, starting, problem, finder } = listening;
  const main = el('button', `btn${on ? ' sel' : ''}`, [icon('wave'), on ? 'Listening' : starting ? 'Starting…' : 'Listen for Verses']);
  main.title = on ? 'Stop listening' : 'Suggest the verses the preacher mentions. Speech stays on this PC.';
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
  const rows = [el('div', 'row', [main, more])];
  if (problem) rows.push(el('p', 'hint bad', problem));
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
  } else if (on) rows.push(el('p', 'hint', 'Verses the preacher mentions appear here. Click one to put it in Preview.'));
  node.replaceChildren(...rows);
}
