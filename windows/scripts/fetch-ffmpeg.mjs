// Downloads the FFmpeg that ships inside the Windows installers into
// src-tauri/ffmpeg (tauri.release.conf.json bundles it). A fixed version, checked
// against its SHA-256. Needs a tar that reads zip files: Windows 10+ and macOS have one.
//
//   node scripts/fetch-ffmpeg.mjs && npx tauri build --config src-tauri/tauri.release.conf.json
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const VERSION = '9.1';
const NAME = `ffmpeg-${VERSION}-essentials_build`;
const URL_ = `https://github.com/GyanD/codexffmpeg/releases/download/${VERSION}/${NAME}.zip`;
const SHA256 = 'b9bbbb3acece000cbeec994f856649354e52c773807841e78908374b24d658fd';

const out = fileURLToPath(new URL('../src-tauri/ffmpeg/', import.meta.url));
if (existsSync(join(out, 'ffmpeg.exe')) && existsSync(join(out, 'FFMPEG-NOTICE.txt'))) {
  console.log('FFmpeg is already here.');
  process.exit(0);
}
console.log(`Downloading ${URL_}`);
const res = await fetch(URL_);
if (!res.ok) throw new Error(`Download failed: ${res.status}`);
const zip = Buffer.from(await res.arrayBuffer());
const sum = createHash('sha256').update(zip).digest('hex');
if (sum !== SHA256) throw new Error(`FFmpeg's checksum is ${sum}, not ${SHA256}. Not using it.`);

const dir = mkdtempSync(join(tmpdir(), 'ffmpeg-'));
writeFileSync(join(dir, 'f.zip'), zip);
// Windows' own tar: Git's doesn't read zip files.
const tar = process.platform === 'win32' ? join(process.env.SystemRoot, 'System32', 'tar.exe') : 'tar';
execFileSync(tar, ['-xf', 'f.zip', `${NAME}/bin/ffmpeg.exe`, `${NAME}/LICENSE`], { cwd: dir, stdio: 'inherit' });
mkdirSync(out, { recursive: true });
copyFileSync(join(dir, NAME, 'bin', 'ffmpeg.exe'), join(out, 'ffmpeg.exe'));
copyFileSync(join(dir, NAME, 'LICENSE'), join(out, 'FFMPEG-LICENSE.txt'));
writeFileSync(join(out, 'FFMPEG-NOTICE.txt'), `AetherCast uses FFmpeg ${VERSION} (ffmpeg.exe, a separate program) to send streams and
to record HEVC and ProRes. FFmpeg is free software under the GNU General Public
License, version 3; see FFMPEG-LICENSE.txt. AetherCast itself is under the MIT licence.

This copy, unchanged: ${URL_}
Its source code:      https://ffmpeg.org/releases/ffmpeg-${VERSION}.tar.xz
How it was built:     https://www.gyan.dev/ffmpeg/builds/

You can use your own copy instead: Settings > Streaming > FFmpeg.
`);
rmSync(dir, { recursive: true, force: true });
console.log(`FFmpeg ${VERSION} is in ${out}`);
