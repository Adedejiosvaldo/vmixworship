import { test } from 'node:test';
import assert from 'node:assert/strict';
import { decodeAudio, ndiShortName } from '../src/js/ndi.js';

function block(rate, channels, samples) {
  const buf = new ArrayBuffer(8 + samples.length * 4);
  const view = new DataView(buf);
  view.setUint32(0, rate, true);
  view.setUint32(4, channels, true);
  new Float32Array(buf, 8).set(samples);
  return buf;
}

test('NDI source names are shortened like the Mac', () => {
  assert.equal(ndiShortName('STUDIO-PC (Camera 1)'), 'Camera 1');
  assert.equal(ndiShortName('PC (OBS) (Program)'), 'Program');
  assert.equal(ndiShortName('Plain'), 'Plain');
});

test('48 kHz stereo passes straight through', () => {
  const out = decodeAudio(block(48000, 2, [0.1, -0.1, 0.2, -0.2]));
  assert.deepEqual(Array.from(out, (v) => +v.toFixed(3)), [0.1, -0.1, 0.2, -0.2]);
});

test('mono is doubled to both sides', () => {
  const out = decodeAudio(block(48000, 1, [0.5, 0.25]));
  assert.deepEqual(Array.from(out), [0.5, 0.5, 0.25, 0.25]);
});

test('other rates are resampled to 48 kHz across blocks', () => {
  const state = { pos: 0, last: [0, 0] };
  let frames = 0;
  // 1 s of 44.1 kHz in 441-frame blocks → about 48000 frames out.
  for (let b = 0; b < 100; b++) {
    const s = new Array(441 * 2).fill(0.3);
    frames += decodeAudio(block(44100, 2, s), state).length / 2;
  }
  assert.ok(Math.abs(frames - 48000) <= 2, `got ${frames}`);
});

test('a short or empty block is ignored', () => {
  assert.equal(decodeAudio(new ArrayBuffer(4)), null);
  assert.equal(decodeAudio(block(48000, 2, [])), null);
});
