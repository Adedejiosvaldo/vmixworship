// Service Check's Sound row goes green only after it has really heard something,
// matching SoundHeard in the Mac app (Views/Settings/SoundHeard.swift).

/** Louder than a quiet room's hiss. */
export const HEARD_DB = -45;
/** Pauses in speech don't turn it off again. */
export const HOLD_MS = 10000;

export class SoundHeard {
  #last = -Infinity;

  /** Give it each level in dBFS; true while sound has been heard lately. */
  update(db, now = Date.now()) {
    if (Number.isFinite(db) && db >= HEARD_DB) this.#last = now;
    return now - this.#last <= HOLD_MS;
  }
}
