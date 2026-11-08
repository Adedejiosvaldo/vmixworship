import { test } from 'node:test';
import assert from 'node:assert/strict';
import { SseParser, baseUrl, formatSeconds, onArg, stateToVariables, timerSecondsNow } from '../src/api.js';

test('parses server-sent events split across chunks', () => {
  const p = new SseParser();
  assert.deepEqual(p.push('event: state\ndata: {"a"'), []);
  assert.deepEqual(p.push(':1}\n\n: ping\n\nevent: state\r\ndata: {}\r\n\r\n'), [
    { event: 'state', data: '{"a":1}' },
    { event: 'state', data: '{}' },
  ]);
});

test('maps state to variables', () => {
  const state = {
    name: 'Booth', presentation: { item: { index: 0, title: 'Amazing Grace' }, slide: { index: 1, count: 4, label: 'Chorus', text: 'My chains\nare gone' }, next: null },
    switcher: { inputs: [{ number: 1, name: 'Cam 1' }, { number: 2, name: 'Slides' }], program: 1, preview: 2, overlays: [] },
    stage: { message: '', timer: { title: 'Sermon', running: true, countDown: true, seconds: 61 } },
    output: { recording: true, streaming: false },
  };
  const v = stateToVariables(state, 2000);
  assert.equal(v.slide_text, 'My chains / are gone');
  assert.equal(v.slide_number, 2);
  assert.equal(v.program_name, 'Cam 1');
  assert.equal(v.timer, '0:59');
  assert.equal(v.recording, true);
  assert.equal(timerSecondsNow(state, 62000), -1);
  assert.equal(formatSeconds(-75), '-1:15');
  assert.equal(formatSeconds(3725), '1:02:05');
});

test('helpers', () => {
  assert.deepEqual(onArg('toggle'), {});
  assert.deepEqual(onArg('on'), { on: true });
  assert.equal(baseUrl({ host: 'http://192.168.1.5/', port: 7420 }), 'http://192.168.1.5:7420');
  assert.equal(baseUrl({ host: '' }), '');
});
