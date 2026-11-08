import { test } from 'node:test';
import assert from 'node:assert/strict';
import { streamUrl } from '../src/js/outputs.js';

test('builds stream URLs', () => {
  assert.equal(streamUrl('rtmp://a.rtmp.youtube.com/live2/', ' abc-123 '), 'rtmp://a.rtmp.youtube.com/live2/abc-123');
  assert.equal(streamUrl('srt://host:9000?streamid=x', 'ignored'), 'srt://host:9000?streamid=x');
  assert.equal(streamUrl('', 'key'), '');
});
