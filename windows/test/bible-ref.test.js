import { test } from 'node:test';
import assert from 'node:assert/strict';
import { formatReference, parseReference, resolveBook } from '../src/js/bible-ref.js';

test('parses common references', () => {
  assert.deepEqual(parseReference('John 3:16'), { book: 'John', chapter: 3, start: 16, end: 16 });
  assert.deepEqual(parseReference('jn 3:16-18'), { book: 'John', chapter: 3, start: 16, end: 18 });
  assert.deepEqual(parseReference('Psalm 23'), { book: 'Psalms', chapter: 23, start: 1, end: 999 });
  assert.deepEqual(parseReference('1 Cor 13:4-7'), { book: '1 Corinthians', chapter: 13, start: 4, end: 7 });
  assert.deepEqual(parseReference('1cor 13 4'), { book: '1 Corinthians', chapter: 13, start: 4, end: 4 });
  assert.deepEqual(parseReference('Song of Solomon 2:4'), { book: 'Song of Solomon', chapter: 2, start: 4, end: 4 });
  assert.deepEqual(parseReference('Rom 8:28–31'), { book: 'Romans', chapter: 8, start: 28, end: 31 });
  assert.deepEqual(parseReference('II Kings 2:11'), { book: '2 Kings', chapter: 2, start: 11, end: 11 });
});

test('resolves prefixes and rejects nonsense', () => {
  assert.equal(resolveBook('matth'), 'Matthew');
  assert.equal(resolveBook('gene'), 'Genesis');
  assert.equal(resolveBook('rev'), 'Revelation');
  assert.equal(parseReference('grace and peace'), null);
  assert.equal(parseReference(''), null);
});

test('formats references', () => {
  assert.equal(formatReference({ book: 'John', chapter: 3, start: 16, end: 16 }), 'John 3:16');
  assert.equal(formatReference({ book: 'John', chapter: 3, start: 16, end: 18 }), 'John 3:16-18');
  assert.equal(formatReference({ book: 'Psalms', chapter: 23, start: 1, end: 999 }, [{ verse: 1 }, { verse: 6 }]), 'Psalms 23:1-6');
});
