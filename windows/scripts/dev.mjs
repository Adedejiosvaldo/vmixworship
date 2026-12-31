// Runs the app from source with everything the installer has: FFmpeg, the speech model and a
// speech engine built with optimisation. Changes in src/ reload by themselves; changes in
// src-tauri/ rebuild and reopen the app.
import { spawnSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const env = { ...process.env };
const node = (...args) => {
  const { status, error } = spawnSync(process.execPath, args, { cwd: root, env, stdio: 'inherit' });
  if (error) console.error(error.message);
  if (status !== 0) process.exit(status ?? 1);
};
/** Uses the newest Visual Studio that has the C++ tools. Left alone, CMake picks the newest one even without them. */
function loadVisualStudio() {
  if (env.VCINSTALLDIR) return; // already in a developer prompt
  const vswhere = join(env['ProgramFiles(x86)'] ?? 'C:\\Program Files (x86)', 'Microsoft Visual Studio', 'Installer', 'vswhere.exe');
  if (!existsSync(vswhere)) return;
  const found = spawnSync(vswhere, ['-latest', '-products', '*', '-requires', 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64', '-property', 'installationPath'], { encoding: 'utf8' });
  const setup = join(found.stdout?.trim() || '.', 'VC', 'Auxiliary', 'Build', 'vcvars64.bat');
  if (!existsSync(setup)) return;
  const { stdout } = spawnSync('cmd.exe', ['/d', '/s', '/c', `""${setup}" >nul && set"`], { env, encoding: 'utf8', windowsVerbatimArguments: true });
  for (const line of (stdout ?? '').split(/\r?\n/)) {
    const at = line.indexOf('=');
    if (at < 1) continue;
    const name = line.slice(0, at);
    for (const old of Object.keys(env)) if (old.toLowerCase() === name.toLowerCase()) delete env[old];
    env[name] = line.slice(at + 1);
  }
}
const version = `${readFileSync(new URL('../../VERSION', import.meta.url), 'utf8').trim()}-dev`;
const args = ['node_modules/@tauri-apps/cli/tauri.js', 'dev', '--config', JSON.stringify({ version })];

if (process.platform === 'win32') {
  // The same settings as .github/workflows/windows.yml: without them listening is far too slow.
  env.CMAKE_C_FLAGS_RELEASE ??= '/MT /O2 /Ob2 /DNDEBUG';
  env.CMAKE_CXX_FLAGS_RELEASE ??= '/MT /O2 /Ob2 /DNDEBUG /EHsc';
  const llvm = join(process.env.ProgramFiles ?? 'C:\\Program Files', 'LLVM', 'bin');
  if (!env.LIBCLANG_PATH && existsSync(join(llvm, 'libclang.dll'))) env.LIBCLANG_PATH = llvm;
  loadVisualStudio();
  // Newer LLVMs don't tell the speech engine's build where Clang's own headers are. Without them it
  // quietly uses Linux bindings and fails with "attempt to compute 12_usize - 16_usize".
  const headers = join(env.LIBCLANG_PATH ?? llvm, '..', 'lib', 'clang');
  if (!env.BINDGEN_EXTRA_CLANG_ARGS && existsSync(headers)) {
    const newest = readdirSync(headers).sort((a, b) => parseInt(b, 10) - parseInt(a, 10))[0];
    if (newest) env.BINDGEN_EXTRA_CLANG_ARGS = `"-resource-dir=${join(headers, newest).replaceAll('\\', '/')}"`;
  }
  node('scripts/fetch-ffmpeg.mjs');
  node('scripts/fetch-speech.mjs');
  args.push('--config', 'src-tauri/tauri.release.conf.json');
}
node(...args, ...process.argv.slice(2));
