import { test } from 'node:test';
import assert from 'node:assert/strict';
import { DEFAULT_PICTURE, fillsByDefault, framing, pictureFilter, pictureOf } from '../src/js/picture.js';
import { graphicName, isGraphic, newPicture, newStrap, placeGraphic } from '../src/js/graphics.js';
import { TONE_OFF, TONE_PRESETS, buildTone, toneName } from '../src/js/tone.js';
import { STINGER_FPS, Stinger } from '../src/js/stinger.js';
import { Switcher } from '../src/js/switcher.js';
import { webLink } from '../src/js/web-link.js';
import { Mixer } from '../src/js/mixer.js';

const near = (a, b, what) => assert.ok(Math.abs(a - b) < 1e-6, `${what}: ${a} is not ${b}`);
const at = (sw, sh, p) => framing(sw, sh, 0, 0, 1600, 900, { ...DEFAULT_PICTURE, ...p });

test('a 4:3 camera fills the frame or shows whole', () => {
  const fill = at(1200, 900, {});
  assert.ok(fill.whole);
  near(fill.dv, 0.75, 'trimmed top and bottom');
  near(fill.v, 0.125, 'evenly');
  const all = at(1200, 900, { fill: false });
  assert.ok(!all.whole);
  near(all.dx, 200, 'black at the sides');
  near(all.dw, 1200, 'width');
});

test('zoom and moving never leave a gap in a filled frame', () => {
  for (const x of [-1, 0, 1]) for (const y of [-1, 0, 1]) for (const zoom of [1, 1.7, 2.5]) {
    const f = at(1920, 1080, { x, y, zoom });
    assert.ok(f.whole, `${x} ${y} ${zoom}`);
    near(f.du, 1 / zoom, 'part shown');
    assert.ok(f.u >= -1e-9 && f.u + f.du <= 1 + 1e-9 && f.v >= -1e-9 && f.v + f.dv <= 1 + 1e-9);
  }
  near(at(1920, 1080, { zoom: 2, x: 1 }).u, 0, 'moved right shows its left side');
  assert.equal(framing(0, 0, 0, 0, 10, 10), null);
});

test('framing comes from the input’s kind until it is changed', () => {
  assert.ok(fillsByDefault('camera') && fillsByDefault('ndi') && !fillsByDefault('web') && !fillsByDefault('image'));
  assert.equal(pictureOf({ type: 'screen', config: {} }).fill, false);
  assert.equal(pictureOf({ type: 'screen', config: { picture: { fill: true } } }).fill, true);
  assert.equal(pictureFilter(DEFAULT_PICTURE), 'none');
  assert.equal(pictureFilter({ ...DEFAULT_PICTURE, brightness: 0.1 }), 'brightness(1.1) contrast(1) saturate(1)');
});

test('graphics sit inside the frame, above a ticker', () => {
  assert.deepEqual(placeGraphic('bottomLeft', 400, 100, 1600, 900), { x: 64, y: 746 });
  assert.deepEqual(placeGraphic('topRight', 400, 100, 1600, 900), { x: 1136, y: 54 });
  assert.deepEqual(placeGraphic('center', 400, 100, 1600, 900), { x: 600, y: 400 });
  assert.ok(placeGraphic('bottom', 400, 100, 1600, 900, 80).y + 100 < 820);
});

test('name straps: added off, numbered for remotes, and off by themselves', () => {
  const sw = new Switcher();
  const before = sw.overlays.length;
  sw.addGraphic({ ...newStrap(), title: 'Ruth' });
  sw.addGraphic(newPicture('Watermark', 'data:'));
  const [strap, picture] = sw.overlays.slice(before);
  assert.ok(isGraphic(strap) && !strap.on && graphicName(strap) === 'Ruth' && graphicName(picture) === 'Watermark');
  assert.equal(picture.n, strap.n + 1);
  assert.equal(new Set(sw.overlays.map((o) => o.n)).size, sw.overlays.length);
  sw.toggleOverlay(strap.id);
  sw.toggleOverlay(picture.id);
  sw.tick(performance.now() + 7000);
  assert.ok(strap.on, 'still on at 7 seconds');
  sw.tick(performance.now() + 8100);
  assert.ok(!strap.on && picture.on, 'off after 8; the picture stays');
  sw.removeGraphic('logo');
  sw.removeGraphic(strap.id);
  assert.equal(sw.overlays.length, before + 1, 'only graphics can be removed');
});

test('a stinger takes as long as its clip and changes halfway', () => {
  const s = new Stinger(Array.from({ length: 45 }, (_, i) => i), { name: 'Wipe' });
  assert.equal(STINGER_FPS, 30);
  assert.equal(s.durationMs, 1500);
  assert.deepEqual([s.at(0), s.at(0.5), s.at(1), s.at(9)], [0, 22, 44, 44]);
  const sw = new Switcher();
  sw.transDur = 500;
  sw.setTransition('stinger');
  assert.equal(sw.autoDur, 500, 'no clip: a mix');
  sw.stinger = s;
  assert.equal(sw.autoDur, 1500);
  sw.setTransition('fade');
  assert.equal(sw.autoDur, 500);
});

test('tone presets are recognised, and sliders move without rebuilding', async () => {
  assert.equal(toneName(undefined), 'Off');
  for (const [name, t] of Object.entries(TONE_PRESETS)) assert.equal(toneName({ ...t }), name);
  assert.equal(toneName({ ...TONE_PRESETS.Speech, high: 3 }), 'Custom');
  assert.equal(toneName({ ...TONE_OFF, lowCutHz: 60 }), 'Off');

  const set = [];
  globalThis.BiquadFilterNode = class {
    constructor(_, o) { for (const k of ['frequency', 'gain']) this[k] = { setTargetAtTime: (v) => set.push(`${o.type} ${k} ${v}`) }; }
  };
  const tone = await buildTone({ currentTime: 0 }, {}, {}, { ...TONE_OFF, lowCut: true });
  assert.equal(tone.update({ ...TONE_OFF, lowCut: true, lowCutHz: 80, mid: 4 }), true);
  assert.ok(set.includes('highpass frequency 80') && set.includes('peaking gain 4'));
  assert.equal(tone.update(TONE_OFF), false, 'switching a part off needs a rebuild');
  delete globalThis.BiquadFilterNode;
});

test('the noise gate quiets the room and lets speech through', async () => {
  let Gate;
  globalThis.sampleRate = 48000;
  globalThis.AudioWorkletProcessor = class { port = {}; };
  globalThis.registerProcessor = (_, c) => { Gate = c; };
  await import('../src/js/gate-worklet.js');
  const run = (gate, level, seconds) => {
    let peak = 0;
    for (let n = 0; n < seconds * 375; n++) {
      const input = [Float32Array.from({ length: 128 }, (_, i) => level * Math.sin(((n * 128 + i) * Math.PI) / 24))];
      const out = [new Float32Array(128), new Float32Array(128)];
      assert.equal(gate.process([input], [out]), true);
      assert.deepEqual(out[0], out[1], 'mono plays on both sides');
      if (n > seconds * 300) peak = Math.max(peak, ...out[0]);
    }
    return 20 * Math.log10(peak / level);
  };
  const gate = new Gate();
  assert.ok(Math.abs(run(gate, 0.1, 0.5)) < 0.1, 'speech untouched');
  const quiet = run(gate, 0.001, 1.5); // -60 dB: 10 under, so 30 quieter
  assert.ok(quiet < -28 && quiet > -32, `room ${quiet} dB`);
  assert.ok(Math.abs(run(gate, 0.1, 0.5)) < 0.1, 'and opens again');
  const out = [new Float32Array(128)];
  gate.process([[]], [out]);
  assert.ok(out[0].every((v) => v === 0), 'nothing plugged in is silence');
  gate.port.onmessage();
  assert.equal(gate.process([[]], [out]), false, 'taken out, it stops');
});

test('sound settings of inputs are kept between launches', () => {
  const m = new Mixer();
  m.remembered = new Map([['cam', { vol: 0.5, mute: false, afv: false }]]);
  assert.deepEqual(m.recall('cam', { vol: 1, mute: true, afv: true }), { vol: 0.5, mute: false, afv: false });
  assert.deepEqual(m.recall('new', { vol: 1, mute: true, afv: true }), { vol: 1, mute: true, afv: true });
  m.channels = [{ id: 'a', kind: 'mic', name: 'Pulpit', deviceId: 'd', vol: 1, mute: false, afv: false, tone: TONE_PRESETS.Speech },
    { id: 'b', kind: 'media', inputId: 'vid', vol: 0.8, mute: true, afv: true, tone: TONE_OFF }];
  m.master.delay = 120;
  const saved = JSON.parse(JSON.stringify(m.toJSON()));
  assert.equal(saved.master.delay, 120);
  assert.deepEqual(saved.mics[0].tone, TONE_PRESETS.Speech);
  assert.deepEqual(saved.inputs, { cam: { vol: 0.5, mute: false, afv: false }, vid: { vol: 0.8, mute: true, afv: true } });
});

test('web links', () => {
  assert.equal(webLink(' youtube.com/watch?v=1 '), 'https://youtube.com/watch?v=1');
  assert.equal(webLink('http://localhost:8080'), 'http://localhost:8080');
  for (const bad of ['', 'hello', 'two words.com', 'file:///c:/x', 'javascript://a.b']) assert.equal(webLink(bad), null, bad);
});
