import test from 'node:test';
import assert from 'node:assert/strict';
import { TEMPLATES, entryFrom } from '../src/js/templates.js';
import { BACKGROUNDS, FONTS, normalizeStyle } from '../src/js/render.js';
import { ARTWORKS } from '../src/js/artwork.js';

test('every template uses a background, font and palette that exist', () => {
  const fonts = new Set([...FONTS.map((f) => f.id), ...ARTWORKS.map((a) => a.font)]);
  for (const t of TEMPLATES) {
    if (typeof t.bg === 'string') assert.ok(BACKGROUNDS.some((b) => b.id === t.bg), t.id);
    else assert.ok(ARTWORKS.find((a) => a.id === t.bg.art)?.palettes[t.bg.palette], t.id);
    assert.ok(fonts.has(t.style.font), `${t.id}: ${t.style.font}`);
  }
  assert.equal(new Set(TEMPLATES.map((t) => t.id)).size, TEMPLATES.length);
});

test('a slide made from a template is its own copy', () => {
  const t = TEMPLATES.find((x) => x.id === 'week');
  const entry = entryFrom(t);
  entry.slides[0] = 'Changed';
  entry.style.scale = 2;
  assert.notEqual(t.entry.slides[0], 'Changed');
  assert.notEqual(t.style.scale, 2);
  assert.equal(entry.autoAdvance, 8);
});

test('a large first line is kept, and is off unless asked for', () => {
  assert.equal(normalizeStyle({ lead: true }).lead, true);
  assert.equal(normalizeStyle({ scale: 1 }).lead, undefined);
});
