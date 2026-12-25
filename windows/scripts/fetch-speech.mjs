// Downloads the English speech model that ships inside the Windows installers into
// src-tauri/speech, so listening works without a download. A fixed version, checked
// against its SHA-256 (the same one as in src-tauri/src/listen.rs).
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const rust = readFileSync(new URL('../src-tauri/src/listen.rs', import.meta.url), 'utf8');
const url = rust.match(/MODEL_URL: &str = "([^"]+)"/)[1];
const sha256 = rust.match(/MODEL_SHA256: &str = "([^"]+)"/)[1];
const dir = new URL('../src-tauri/speech/', import.meta.url);
const file = new URL('base.en-q5_1.bin', dir);
const sum = (bytes) => createHash('sha256').update(bytes).digest('hex');

if (existsSync(file) && sum(readFileSync(file)) === sha256) {
  console.log('The speech model is already here.');
} else {
  console.log(`Downloading ${url}`);
  const res = await fetch(url);
  if (!res.ok) throw new Error(`Download failed: ${res.status}`);
  const bytes = Buffer.from(await res.arrayBuffer());
  if (sum(bytes) !== sha256) throw new Error(`The speech model's checksum is ${sum(bytes)}, not ${sha256}. Not using it.`);
  mkdirSync(dir, { recursive: true });
  writeFileSync(file, bytes);
  console.log(`The speech model is in ${fileURLToPath(file)}`);
}
