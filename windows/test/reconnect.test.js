import assert from 'node:assert/strict';
import { test } from 'node:test';
import { camerasToRetry, canReconnect, Input } from '../src/js/switcher.js';

const input = (type, status = '', config = {}) => Object.assign(new Input({ type, config }), { status });

test('Reconnect is offered only when a source has stopped', () => {
  assert.equal(input('camera', 'Signal lost').isLost, true);
  assert.equal(input('camera').isLost, false);
  assert.equal(input('ndi', 'No signal').isLost, true);
  assert.equal(input('slides', 'anything').isLost, false);
  assert.equal(canReconnect(Object.assign(input('video', 'File not found'), { file: {} })), false);
});

test('a camera plugged back in is opened again, but not one still missing or just tried', () => {
  const back = input('camera', 'Signal lost', { deviceId: 'a' });
  const missing = input('camera', 'Signal lost', { deviceId: 'b' });
  const working = input('camera', '', { deviceId: 'a' });
  const screen = input('screen', 'Not shared');
  const all = [back, missing, working, screen];
  assert.deepEqual(camerasToRetry(all, ['a'], 10000), [back]);
  back.triedAt = 5000;
  assert.deepEqual(camerasToRetry(all, ['a'], 10000), []);
  assert.deepEqual(camerasToRetry(all, ['a'], 13000), [back]);
});
