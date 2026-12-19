import assert from 'node:assert/strict';
import { test } from 'node:test';
import { SoundHeard } from '../src/js/sound-check.js';

test('sound is only "heard" after real sound, and holds through pauses', () => {
  const s = new SoundHeard();
  assert.equal(s.update(-Infinity, 0), false);
  assert.equal(s.update(-58, 100), false); // room hiss
  assert.equal(s.update(-20, 200), true);
  assert.equal(s.update(-Infinity, 9000), true);
  assert.equal(s.update(-Infinity, 11000), false);
});
