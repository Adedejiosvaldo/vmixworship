import { test } from 'node:test';
import assert from 'node:assert/strict';
import { destinationProblem, destinationsFrom, newDestination, recordBitrate, streamStateText, streamSummary, streamUrl, suggestBitrate } from '../src/js/outputs.js';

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

test('says how the connection is doing', () => {
  const live = { state: 'live', drops: 0 };
  assert.equal(streamStateText(live, { health: 'good', kbps: 4500, max: 4500 }), 'Live. Connection: Good.');
  assert.equal(streamStateText(live, { health: 'weak', kbps: 1200, max: 4500 }), 'Live. Connection: Weak. Quality lowered to 1,200 kbps.');
});

test('suggests a bitrate that leaves room, as on the Mac', () => {
  assert.equal(suggestBitrate(50000, 1, 1080), 6000);
  assert.equal(suggestBitrate(50000, 1, 720), 4500);
  assert.equal(suggestBitrate(8000, 1, 1080), 4500);
  assert.equal(suggestBitrate(8000, 2, 1080), 2000);
  assert.equal(suggestBitrate(2000, 1, 1080), 0);
});

test('a change of quality records twice for a moment, then keeps only the new one', async () => {
  const made = [];
  globalThis.localStorage = { getItem: () => '1', setItem() {}, removeItem() {} };
  globalThis.MediaStream = class { constructor(t) { this.t = t; } getVideoTracks() { return this.t.slice(0, 1); } };
  globalThis.MediaRecorder = class extends EventTarget {
    static isTypeSupported() { return true; }
    constructor(stream) { super(); this.stream = stream; this.on = false; made.push(this); }
    start() { this.on = true; }
    stop() { this.on = false; queueMicrotask(() => this.dispatchEvent(new Event('stop'))); }
  };
  globalThis.window = globalThis;
  let stopped = 0;
  const canvas = { height: 1080, captureStream: () => ({ getVideoTracks: () => [{ stop: () => { stopped++; } }] }) };
  const { Outputs } = await import('../src/js/outputs.js');
  const o = new Outputs(() => canvas, () => ({ getAudioTracks: () => [{ stop: () => assert.fail('the sound is shared') }] }), () => ({ destinations: [newDestination('youtube', { key: 'k' })], bitrate: 4000 }));
  await o.startStreaming();
  o.live.startedAt = 123;
  await o.nextRecording(1);
  await o.nextRecording(1); // news can arrive twice
  assert.deepEqual(made.map((r) => r.on), [true, true]);
  await o.swapped(1);
  await o.swapped(1);
  assert.deepEqual([made.map((r) => r.on), o.live.gen, o.live.startedAt, stopped], [[false, true], 1, 123, 1]);
  await o.nextRecording(2);
  await o.dropNext(); // given up on
  assert.deepEqual([made.map((r) => r.on), o.live.gen], [[false, true, false], 1]);
  await o.nextRecording(3);
  await o.stopStreaming();
  assert.ok(made.every((r) => !r.on));
});
