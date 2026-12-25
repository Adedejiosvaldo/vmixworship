// Crash recovery, matching the Mac app's CrashRecovery.swift: while something is
// live, a small note of it is kept on disk. A normal quit deletes the note (lib.rs),
// so finding one at launch means the last run ended badly. Nothing goes back on air
// until the operator says so.

/** Older than this it's another service, not this one. */
export const MAX_AGE = 4 * 3600 * 1000;

/** An open setup with nothing on air comes back by itself, so there's nothing to ask about. */
export function worthRestoring(s) {
  return Boolean(s && (s.item || s.projector || s.stage || s.streaming || s.recording || s.timer));
}

/** The note to offer back, or null. */
export function interrupted(s, now = Date.now()) {
  const age = now - (s?.savedAt ?? NaN);
  return worthRestoring(s) && age >= -60000 && age <= MAX_AGE ? s : null;
}

const show = (s) => JSON.stringify({ ...s, savedAt: 0 });

/** Keeps the note up to date through `save`, which gets null when nothing is live. */
export function makeNoter(save) {
  let last = null;
  return (session) => {
    if (!worthRestoring(session)) {
      if (last !== 'none') save(null);
      last = 'none';
      return;
    }
    // Saved when the show changes, and once a minute to keep its time fresh.
    if (last && last !== 'none' && show(last) === show(session) && session.savedAt - last.savedAt < 60000) return;
    last = structuredClone(session);
    save(last);
  };
}

/** One line for each thing that would come back. */
export function summary(s) {
  return [
    s.item && `Slide ${s.index + 1} of “${s.item.title}”`,
    s.pgmName && `“${s.pgmName}” on Program`,
    s.projector && 'The projector',
    s.stage && 'The stage display',
    s.timer && 'The sermon timer, with the lost time counted',
    s.streaming && 'The live stream',
    s.recording && 'Recording, in a new file. The earlier file is kept.',
  ].filter(Boolean);
}

/**
 * Which monitor an output goes back to: its index, null for a window, or undefined
 * when that monitor isn't connected (never guess, it could cover the operator's screen).
 */
export function monitorFor(output, monitors) {
  if (output.monitor == null) return null;
  const named = monitors.filter((m) => m.name === output.monitor);
  return named.length === 1 ? named[0].index : undefined;
}
