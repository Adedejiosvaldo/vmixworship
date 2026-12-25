import { test } from 'node:test';
import assert from 'node:assert/strict';
import { destinationProblem, destinationsFrom, newDestination, recordBitrate, streamStateText, streamSummary, streamUrl } from '../src/js/outputs.js';

test('builds stream URLs', () => {
  assert.equal(streamUrl('rtmp://a.rtmp.youtube.com/live2/', ' abc-123 '), 'rtmp://a.rtmp.youtube.com/live2/abc-123');
  assert.equal(streamUrl('srt://host:9000?streamid=x', 'ignored'), 'srt://host:9000?streamid=x');
  assert.equal(streamUrl('', 'key'), '');
});

test('settings from before several destinations keep their place and key', () => {
  const [d, ...rest] = destinationsFrom({ platform: 'facebook', server: 'rtmps://x/rtmp', key: 'k' });
  assert.equal(rest.length, 0);
  assert.deepEqual([d.platform, d.name, d.server, d.key, d.on], ['facebook', 'Facebook', 'rtmps://x/rtmp', 'k', true]);
  assert.deepEqual(destinationsFrom({ platform: 'youtube', server: 'rtmp://a', key: '' }), []);
  assert.equal(destinationsFrom({ platform: 'custom', server: 'srt://h:9000', key: '' })[0].server, 'srt://h:9000');
  const kept = [newDestination('twitch')];
  assert.equal(destinationsFrom({ destinations: kept, key: 'old' }), kept);
});

test('says what a destination still needs', () => {
  assert.match(destinationProblem(newDestination('youtube')), /stream key/);
  assert.equal(destinationProblem(newDestination('youtube', { key: 'k' })), '');
  assert.equal(destinationProblem(newDestination('custom', { server: 'srt://h:9000' })), '');
  assert.match(destinationProblem(newDestination('custom', { server: 'http://h', key: 'k' })), /should start with/);
  assert.match(destinationProblem(newDestination('custom')), /server address/);
});

test('one word for the whole stream', () => {
  const s = (...states) => streamSummary(states.map((state) => ({ state })));
  assert.equal(s('live', 'live'), 'live');
  assert.equal(s('live', 'reconnecting'), 'reconnecting');
  assert.equal(s('live', 'failed'), 'live');
  assert.equal(s('connecting', 'failed'), 'connecting');
  assert.equal(s('failed', 'failed'), 'failed');
  assert.equal(s(), '');
  assert.equal(streamStateText({ state: 'live', drops: 2 }), 'Live (reconnected 2×)');
  assert.ok(recordBitrate(2160) > recordBitrate(1080) && recordBitrate(1080) > recordBitrate(720));
});
