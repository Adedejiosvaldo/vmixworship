import { test } from 'node:test';
import assert from 'node:assert/strict';
import { isDue, isNewer, parseRelease } from '../src/js/updates.js';
import { sundayService } from '../src/js/template.js';
import { defaultSongs, uid } from '../src/js/songs.js';

test('newer versions are recognised', () => {
  assert.ok(isNewer('1.10.0', '1.9.2') && isNewer('1.3', '1.2.9') && isNewer('2.0.0', '1.9.9'));
  assert.ok(!isNewer('1.2.0', '1.2.0') && !isNewer('1.2.0', '1.10.0') && !isNewer('1.2', '1.2.0'));
  assert.ok(isNewer('1.3.0', '1.3.0-staging.12') && !isNewer('1.2.0', '1.3.0-staging.12') && !isNewer('1.3.0-staging.12', '1.3.0'));
});

test('the setup program is offered; drafts and test versions are not', () => {
  const at = (name) => ({ name, browser_download_url: `https://x/${name}` });
  const release = { tag_name: 'v1.3.0', html_url: 'https://x/page', assets: [at('AetherCast-Mac.dmg'), at('AetherCast-Windows.exe'), at('AetherCast-1.3.0.msi'), at('AetherCast-1.3.0-setup.exe')] };
  assert.deepEqual(parseRelease(release), { version: '1.3.0', url: 'https://x/AetherCast-1.3.0-setup.exe' });
  assert.equal(parseRelease({ ...release, assets: [at('AetherCast-Mac.dmg')] }).url, 'https://x/page');
  assert.equal(parseRelease({ ...release, prerelease: true }), null);
  assert.equal(parseRelease({ message: 'Not Found' }), null);
});

test('checks once a day and never while live', () => {
  const day = 86400000;
  assert.ok(isDue(10 * day, 0, true, false) && isDue(10 * day, 8 * day, true, false));
  assert.ok(!isDue(10 * day, 9.5 * day, true, false) && !isDue(10 * day, 0, true, true) && !isDue(10 * day, 0, false, false));
  assert.ok(isDue(10 * day, 20 * day, true, false), 'a clock that was wrong doesn’t stop checks');
});

test('the Sunday template is a service that can be saved and shared', () => {
  const songs = defaultSongs();
  const verses = [1, 2, 3].map((verse) => ({ book: 'Genesis', chapter: 1, verse, text: `v${verse}` }));
  const service = sundayService(songs, verses, uid);
  assert.deepEqual(service.map((e) => e.title || e.ref || songs.find((s) => s.id === e.songId).title), ['Welcome', songs[0].title, songs[1].title, 'Genesis 1:1-3', 'Sermon']);
  assert.equal(new Set(service.map((e) => e.id)).size, 5);
  assert.equal(sundayService(songs, [], uid).length, 4, 'without a Bible the reading is left out');
});
