import { test } from 'node:test';
import assert from 'node:assert/strict';
import { defaultSongs, parseLyrics, searchSongs, sectionBadge, songToSlides } from '../src/js/songs.js';

test('parses sections with and without headers', () => {
  const s = parseLyrics('Verse 1\na\nb\n\nChorus\nc\n\nd\ne');
  assert.deepEqual(s.map((x) => x.label), ['Verse 1', 'Chorus', 'Verse 1']);
  assert.deepEqual(s[0].lines, ['a', 'b']);
  assert.equal(parseLyrics('Pre-Chorus\nx')[0].label, 'Pre-Chorus');
});

test('splits long sections evenly', () => {
  const slides = songToSlides({ lyrics: 'Bridge\n1\n2\n3\n4\n5' }, 4);
  assert.deepEqual(slides.map((s) => s.text.split('\n').length), [3, 2]);
  assert.equal(slides[0].label, 'Bridge (1/2)');
});

test('seed library and search', () => {
  const songs = defaultSongs();
  assert.equal(songs.length, 5);
  assert.ok(songToSlides(songs[0]).length >= 5);
  assert.equal(searchSongs(songs, 'peace like a river')[0].title, 'It Is Well with My Soul');
  assert.equal(searchSongs(songs, 'soul well')[0].title, 'It Is Well with My Soul');
  assert.equal(searchSongs(songs, 'Heavens joys')[0].title, searchSongs(songs, 'heaven’s joys')[0].title);
  assert.equal(searchSongs(songs, 'zzzz').length, 0);
  assert.equal(searchSongs(songs, ' ').length, songs.length);
  assert.equal(sectionBadge('Verse 2'), 'V2');
  assert.equal(sectionBadge('Pre-Chorus'), 'PC');
});
