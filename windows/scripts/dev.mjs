// Runs the app from source with everything the installer has: FFmpeg, the speech model and a
// speech engine built with optimisation. Changes in src/ reload by themselves; changes in
// src-tauri/ rebuild and reopen the app.
import { spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const env = { ...process.env };
const node = (...args) => {
  const { status, error } = spawnSync(process.execPath, args, { cwd: root, env, stdio: 'inherit' });
  if (error) console.error(error.message);
  if (status !== 0) process.exit(status ?? 1);
};
const args = ['node_modules/@tauri-apps/cli/tauri.js', 'dev'];

if (process.platform === 'win32') {
  // The same settings as .github/workflows/windows.yml: without them listening is far too slow.
  env.CMAKE_C_FLAGS_RELEASE ??= '/MT /O2 /Ob2 /DNDEBUG';
  env.CMAKE_CXX_FLAGS_RELEASE ??= '/MT /O2 /Ob2 /DNDEBUG /EHsc';
  const llvm = join(process.env.ProgramFiles ?? 'C:\\Program Files', 'LLVM', 'bin');
  if (!env.LIBCLANG_PATH && existsSync(join(llvm, 'libclang.dll'))) env.LIBCLANG_PATH = llvm;
  node('scripts/fetch-ffmpeg.mjs');
  node('scripts/fetch-speech.mjs');
  args.push('--config', 'src-tauri/tauri.release.conf.json');
}
node(...args, ...process.argv.slice(2));
