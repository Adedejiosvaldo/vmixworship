import assert from 'node:assert/strict';
import { test } from 'node:test';
import { interrupted, MAX_AGE, makeNoter, monitorFor, summary } from '../src/js/recovery.js';

const song = { title: 'Amazing Grace', slides: [{}, {}] };

test('only a recent note with something live is offered back', () => {
  const now = Date.now();
  const s = { savedAt: now - 30000, item: song, index: 1 };
  assert.equal(interrupted(s, now), s);
  assert.equal(interrupted({ ...s, savedAt: now - MAX_AGE - 1 }, now), null);
  assert.equal(interrupted({ savedAt: now, pgmName: 'Cam 1' }, now), null); // nothing was live
  assert.equal(interrupted({ item: song }, now), null);
  assert.equal(interrupted(null, now), null);
});

test('the note is saved when the show changes, refreshed each minute and cleared', () => {
  const saved = [];
  const note = makeNoter((s) => saved.push(s));
  note({ savedAt: 0, item: null }); // clears any old note once
  note({ savedAt: 1000, item: null });
  assert.deepEqual(saved, [null]);
  note({ savedAt: 2000, item: song, index: 0 });
  note({ savedAt: 3000, item: song, index: 0 });
  assert.equal(saved.length, 2);
  note({ savedAt: 4000, item: song, index: 1 });
  note({ savedAt: 65000, item: song, index: 1 });
  assert.deepEqual(saved.slice(2).map((s) => [s.savedAt, s.index]), [[4000, 1], [65000, 1]]);
  note({ savedAt: 66000, item: null });
  assert.equal(saved.at(-1), null);
});

test('says what would come back', () => {
  assert.deepEqual(summary({ item: song, index: 1, pgmName: 'Pulpit', projector: { monitor: 'B' }, streaming: true }), [
    'Slide 2 of “Amazing Grace”', '“Pulpit” on Program', 'The projector', 'The live stream',
  ]);
});

test('an output goes back to its own monitor or not at all', () => {
  const monitors = [{ index: 0, name: 'A' }, { index: 1, name: 'B' }, { index: 2, name: 'C' }, { index: 3, name: 'C' }];
  assert.equal(monitorFor({ monitor: 'B' }, monitors), 1);
  assert.equal(monitorFor({ monitor: 'gone' }, monitors), undefined);
  assert.equal(monitorFor({ monitor: 'C' }, monitors), undefined); // two with that name
  assert.equal(monitorFor({ monitor: null }, monitors), null); // it was a window
});
