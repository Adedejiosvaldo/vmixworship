// Installs AetherCast from its installer and uses it, as a church would. Used by CI, on a
// machine that has never had it.   node windows/scripts/check-installed.mjs <folder with the .exe>
import { execFileSync, spawn } from 'node:child_process';
import { existsSync, readdirSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';

const folder = resolve(process.argv[2]);
const setup = readdirSync(folder).find((f) => f.endsWith('-setup.exe'));
const version = setup.match(/^AetherCast-Studio-(.+)-Windows-x64-setup\.exe$/)[1];
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
async function until(what, seconds, check) {
  let last;
  for (const end = Date.now() + seconds * 1000; Date.now() < end; await wait(500)) {
    try { const r = await check(); if (r) return r; } catch (e) { last = e; }
  }
  throw new Error(`${what} (waited ${seconds} s)${last ? `: ${last.message}` : ''}`);
}

execFileSync(join(folder, setup), ['/S'], { stdio: 'inherit' });
const home = join(process.env.LOCALAPPDATA, 'AetherCast Studio');
for (const f of ['aethercast.exe', 'bible.sqlite', 'ffmpeg.exe', 'FFMPEG-LICENSE.txt', 'THIRD-PARTY.txt', 'speech/base.en-q5_1.bin']) {
  if (!existsSync(join(home, f))) throw new Error(`The installer left out ${f}`);
}

let closed = null;
const app = spawn(join(home, 'aethercast.exe'), [], {
  env: { ...process.env, AETHERCAST_CHECK_PORT: '9222' }, stdio: 'ignore',
});
app.on('exit', (code) => { closed = code ?? 'killed'; });

try {
  const page = await until('AetherCast didn’t open its window', 90, async () => {
    if (closed !== null) throw new Error(`it closed with ${closed}`);
    return (await (await fetch('http://127.0.0.1:9222/json')).json()).find((t) => t.type === 'page' && /tauri\.localhost/.test(t.url));
  });
  const socket = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((ok, no) => { socket.onopen = ok; socket.onerror = () => no(new Error('couldn’t talk to the page')); });
  const waiting = new Map();
  const errors = [];
  let id = 0;
  socket.onmessage = ({ data }) => {
    const m = JSON.parse(data);
    if (m.id) { waiting.get(m.id)?.(m); waiting.delete(m.id); }
    if (m.method === 'Runtime.exceptionThrown') errors.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text);
  };
  const send = (method, params = {}) => new Promise((ok, no) => {
    waiting.set(++id, (m) => (m.error ? no(new Error(m.error.message)) : ok(m.result)));
    socket.send(JSON.stringify({ id, method, params }));
  });
  const run = async (script) => {
    const r = await send('Runtime.evaluate', { expression: `(async () => { ${script} })()`, awaitPromise: true, returnByValue: true });
    if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
    return r.result.value;
  };
  await send('Runtime.enable');
  await until('The pages didn’t appear', 60, () => run(`return document.querySelectorAll('[data-tab]').length >= 4`));

  const call = (name, args = {}) => run(`return await window.__TAURI__.core.invoke(${JSON.stringify(name)}, ${JSON.stringify(args)})`);
  const says = await run('return await window.__TAURI__.app.getVersion()');
  if (says !== version) throw new Error(`The installer is ${version} but the app says ${says}`);
  const verses = await run(`return (await window.__TAURI__.core.invoke('bible_all', { translation: 'KJV' })).length`);
  if (verses < 31000) throw new Error(`The Bible has only ${verses} verses`);
  const ffmpeg = await call('ffmpeg_check', { path: null });
  if (!/ffmpeg/i.test(ffmpeg)) throw new Error(`FFmpeg doesn’t run: ${ffmpeg}`);
  if (!await call('listen_ready')) throw new Error('The speech model isn’t ready');
  for (const tab of await run(`return [...new Set([...document.querySelectorAll('[data-tab]')].map((b) => b.dataset.tab))]`)) {
    await run(`document.querySelector('[data-tab="${tab}"]').click()`);
    await wait(1500);
  }
  await run(`document.querySelector('[data-tab=presentation]').click()`);
  await wait(3000);
  writeFileSync('opened-windows.png', Buffer.from((await send('Page.captureScreenshot')).data, 'base64'));
  await wait(10000);
  if (closed !== null) throw new Error(`AetherCast closed by itself with ${closed}`);
  if (errors.length) throw new Error(`Errors in the app:\n${errors.join('\n')}`);
  console.log(`AetherCast ${version} installs and opens. ${verses} verses, ${ffmpeg}, speech model ready, every page opens.`);
  socket.close();
} catch (e) {
  // What was on screen, and what was running, to see why.
  const look = `Add-Type -AssemblyName System.Windows.Forms,System.Drawing
    Get-Process | Where-Object { $_.ProcessName -match 'aethercast|msedgewebview2' } | Format-Table Id, ProcessName, MainWindowTitle, Responding
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $p = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    [System.Drawing.Graphics]::FromImage($p).CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
    $p.Save("$PWD\\opened-windows.png")`;
  try { execFileSync('powershell', ['-NoProfile', '-Command', look], { stdio: 'inherit' }); } catch { /* the first error matters more */ }
  throw e;
} finally {
  app.kill();
}
process.exit(0);
