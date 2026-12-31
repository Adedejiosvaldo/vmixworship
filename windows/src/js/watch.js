// A live stream (or any web page) shown full screen on the projector, over the slides.
// The page plays in its own window; showing it moves that window to the projector's screen, so
// the room gets the full picture and sound with nothing in between. The last thing sent to the
// projector wins: a new slide, the logo or Blackout takes the stream off again.
import { invoke, isNative, listen } from './bridge.js';
import { confirmSheet, toast } from './ui.js';

const state = { id: null, paused: false, muted: false };
let deps = null; // { sw, projector() -> chosen monitor or null, openProjector, titleOf, lift, changed }
let last = null; // the one the shortcut brings back
let busy = false;

/** The input on the projector now, or null. */
export const onProjector = () => (state.id && deps?.sw.get(state.id)) || null;
export const watchState = () => state;

/** Which screen to fill: the projector's, or the only other one. null when there is just one screen. */
export function screenFor(chosen, monitors) {
  if (chosen != null && monitors.some((m) => m.index === chosen)) return chosen;
  return monitors.find((m) => !m.primary)?.index ?? null;
}

export function initWatch(options) {
  deps = options;
  listen('web-screen-off', () => takeOff());
  listen('output-closed', (label) => {
    if (state.id && label === `web-${state.id}`) forget();
  });
}

function forget() {
  Object.assign(state, { id: null, paused: false, muted: false });
  deps.changed();
}

export async function putOnProjector(input) {
  if (busy || !input) return;
  busy = true;
  try {
    if (state.id && state.id !== input.id) await takeOff();
    const monitors = isNative ? await invoke('list_monitors').catch(() => []) : [];
    const monitor = screenFor(deps.projector(), monitors);
    if (monitor == null && isNative) {
      const ok = await confirmSheet({
        title: 'Fill this screen?',
        message: 'No second screen is connected, so the stream will cover AetherCast. Press Esc to come back.',
        ok: 'Fill the Screen',
      });
      if (!ok) return;
    }
    // Slides stay ready underneath, so taking the stream off never shows the desktop.
    if (monitor != null) await deps.openProjector(monitor);
    await invoke('web_screen', { id: input.id, url: input.config.url, title: deps.titleOf(input), monitor, on: true, play: true });
    Object.assign(state, { id: input.id, paused: false, muted: false });
    last = input.id;
    deps.lift(); // Blackout and the logo, as a new slide does
    deps.changed();
  } catch (e) {
    toast(`Couldn’t show it on the projector: ${e.message || e}`, true);
  } finally {
    busy = false;
  }
}

export async function takeOff() {
  const input = onProjector();
  if (!state.id) return;
  const { id } = state;
  forget();
  // It stops playing in the room, unless the Switcher is sending it out right now.
  const keepPlaying = deps.sw.isOnAir(id);
  await invoke('web_screen', { id, url: input?.config.url || '', title: input ? deps.titleOf(input) : '', monitor: null, on: false, play: keepPlaying }).catch(() => {});
}

export function toggleProjector(input) {
  return state.id === input.id ? takeOff() : putOnProjector(input);
}

/** Ctrl+Shift+P: off if one is showing, otherwise the last one shown (or the first there is). */
export function toggleLast() {
  if (state.id) return takeOff();
  const pages = deps.sw.inputs.filter((i) => i.type === 'web');
  const input = pages.find((i) => i.id === last) || pages[0];
  if (!input) {
    toast('Add a live stream first: Switcher › Add Input.');
    return undefined;
  }
  return putOnProjector(input);
}

export async function togglePlay() {
  if (!state.id) return;
  state.paused = !state.paused;
  await invoke('web_media', { id: state.id, action: state.paused ? 'pause' : 'play' }).catch(() => {});
  deps.changed();
}

export async function toggleRoomSound() {
  if (!state.id) return;
  state.muted = !state.muted;
  await invoke('web_media', { id: state.id, action: state.muted ? 'mute' : 'unmute' }).catch(() => {});
  deps.changed();
}
