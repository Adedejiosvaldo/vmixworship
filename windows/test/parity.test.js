import assert from 'node:assert/strict';
import { test } from 'node:test';
import { verseFooter } from '../src/js/bibles.js';
import { serviceFromInterchange, serviceToInterchange } from '../src/js/interchange.js';
import { parseAddress } from '../src/js/ptz-ui.js';
import { qrCard } from '../src/js/qr.js';

test('camera addresses', () => {
  assert.deepEqual(parseAddress(' 192.168.1.60 '), { host: '192.168.1.60', port: null });
  assert.deepEqual(parseAddress('cam.local:5678'), { host: 'cam.local', port: 5678 });
  assert.deepEqual(parseAddress('http://10.0.0.5/'), { host: '10.0.0.5', port: null });
  for (const bad of ['', 'two words', '10.0.0.5:0', '10.0.0.5:99999']) assert.equal(parseAddress(bad), null, bad);
});

test('the QR card stays in the frame and above the ticker', () => {
  for (const position of ['bottomRight', 'bottomLeft', 'topRight', 'topLeft', 'center']) {
    for (const size of [0.08, 0.16, 0.4]) {
      const r = qrCard({ position, size, caption: 'Scan to give' }, 1920, 1080, 70);
      assert.ok(r.x >= 0 && r.y >= 0 && r.x + r.w <= 1920 && r.y + r.h <= 1080 - 70 + (position.startsWith('bottom') ? 0 : 70), `${position} ${size}`);
    }
  }
});

test('an added translation keeps its name and copyright in a service file', async () => {
  assert.equal(verseFooter('KJV', undefined), 'KJV');
  assert.equal(verseFooter('NIV', '© Biblica'), 'NIV · © Biblica');
  const entry = { id: 'a', type: 'scripture', ref: 'John 3:16', translation: 'NIV', copyright: '© Biblica', verses: [{ book: 'John', chapter: 3, verse: 16, text: 'Words' }] };
  const file = await serviceToInterchange([entry], [], {});
  assert.equal(file.items[0].copyright, '© Biblica');
  const back = await serviceFromInterchange(file, []);
  assert.equal(back.schedule[0].copyright, '© Biblica');
});
