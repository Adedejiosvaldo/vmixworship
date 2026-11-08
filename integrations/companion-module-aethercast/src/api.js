// Pure helpers for the AetherLink API (docs/AETHERLINK.md), unit-tested without Companion.

/** Incremental Server-Sent Events parser. Feed text chunks; get complete events back. */
export class SseParser {
  constructor() {
    this.buffer = '';
    this.event = '';
    this.data = [];
  }

  push(chunk) {
    this.buffer += chunk;
    const out = [];
    let nl;
    while ((nl = this.buffer.indexOf('\n')) >= 0) {
      const line = this.buffer.slice(0, nl).replace(/\r$/, '');
      this.buffer = this.buffer.slice(nl + 1);
      if (line === '') {
        if (this.data.length) out.push({ event: this.event || 'message', data: this.data.join('\n') });
        this.event = '';
        this.data = [];
      } else if (line.startsWith(':')) {
        // comment / keep-alive
      } else if (line.startsWith('event:')) {
        this.event = line.slice(6).trim();
      } else if (line.startsWith('data:')) {
        this.data.push(line.slice(5).replace(/^ /, ''));
      }
    }
    return out;
  }
}

export function formatSeconds(sec) {
  const neg = sec < 0;
  const s = Math.abs(Math.round(sec));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const r = s % 60;
  const body = h ? `${h}:${String(m).padStart(2, '0')}:${String(r).padStart(2, '0')}` : `${m}:${String(r).padStart(2, '0')}`;
  return (neg ? '-' : '') + body;
}

/** Timer seconds now, given a state received `ageMs` ago. */
export function timerSecondsNow(state, ageMs) {
  const t = state?.stage?.timer;
  if (!t) return 0;
  if (!t.running) return t.seconds;
  const elapsed = Math.floor(ageMs / 1000);
  return t.countDown ? t.seconds - elapsed : t.seconds + elapsed;
}

export const VARIABLES = [
  ['desk_name', 'Desk name'],
  ['item_title', 'Live service item'],
  ['slide_label', 'Live slide label (Verse 1, Chorus…)'],
  ['slide_text', 'Live slide text'],
  ['slide_number', 'Live slide number'],
  ['slide_count', 'Slides in the live item'],
  ['next_label', 'Next slide label'],
  ['next_text', 'Next slide text'],
  ['timer', 'Stage timer (m:ss)'],
  ['timer_title', 'Stage timer title'],
  ['program_input', 'Program input number'],
  ['program_name', 'Program input name'],
  ['preview_input', 'Preview input number'],
  ['preview_name', 'Preview input name'],
  ['stage_message', 'Message on the stage display'],
  ['recording', 'Recording (true/false)'],
  ['streaming', 'Streaming (true/false)'],
];

export function stateToVariables(state, ageMs = 0) {
  const p = state?.presentation || {};
  const sw = state?.switcher;
  const input = (n) => sw?.inputs?.find((i) => i.number === n);
  return {
    desk_name: state?.name || '',
    item_title: p.item?.title || '',
    slide_label: p.slide?.label || '',
    slide_text: p.slide ? (p.slide.text || '').replace(/\n/g, ' / ') : '',
    slide_number: p.slide ? p.slide.index + 1 : 0,
    slide_count: p.slide?.count || 0,
    next_label: p.next?.label || '',
    next_text: p.next ? (p.next.text || '').replace(/\n/g, ' / ') : '',
    timer: formatSeconds(timerSecondsNow(state, ageMs)),
    timer_title: state?.stage?.timer?.title || '',
    program_input: sw?.program || 0,
    program_name: input(sw?.program)?.name || '',
    preview_input: sw?.preview || 0,
    preview_name: input(sw?.preview)?.name || '',
    stage_message: state?.stage?.message || '',
    recording: Boolean(state?.output?.recording),
    streaming: Boolean(state?.output?.streaming),
  };
}

/** Maps a toggle/on/off dropdown to the API's optional `on` argument. */
export function onArg(mode) {
  if (mode === 'on') return { on: true };
  if (mode === 'off') return { on: false };
  return {};
}

export function baseUrl(config) {
  const host = String(config?.host || '').trim().replace(/^https?:\/\//, '').replace(/\/+$/, '');
  const port = Number(config?.port) || 7420;
  return host ? `http://${host}:${port}` : '';
}
