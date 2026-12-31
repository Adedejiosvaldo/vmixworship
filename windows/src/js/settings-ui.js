// Settings page — the Mac SettingsView: a sidebar of grouped sections and a
// page of titled groups with a line between rows. Remote Control keeps the
// markup in index.html for link-ui.js.
import { fontSelect } from './fonts.js';
import { checkForUpdate, openDownload, updates } from './updates.js';
import { slider } from './input-panels.js';
import { saveLive } from './switcher-ui.js';
import { SoundHeard } from './sound-check.js';
import { appVersion, invoke } from './bridge.js';
import { exportLibraryFile, importLibraryFile, openServiceFile, saveServiceFile } from './files.js';
import { HEALTH, PLATFORMS, RECORD_FORMATS, destinationProblem, newDestination, streamStateText, suggestBitrate } from './outputs.js';
import { BACKGROUNDS, bgName, drawSlide, normalizeStyle } from './render.js';
import { appearance, notify, pres, pushPres, saveSettings, setAppearance, settings } from './store.js';
import { chooseLibraryFolder, libraryFolder, onSyncStatus, stopSharing, syncNow, syncStatus } from './sync.js';
import { addedBibles } from './bibles.js';
import { loadPlan, planningReady, plansFor, serviceTypes } from './planning.js';
import { localDay, useCsv, useReport } from './song-use.js';
import { el, icon, popMenu, segmented, sheet, toast } from './ui.js';
import { biblesChanged, artControls, artMenuItems, artworkStyle, imageToDataUrl, importEasyWorship, importSongFiles, refreshSlides } from './present.js';
import { ARTWORKS, artwork, artworkInfo, drawArtwork } from './artwork.js';
import { NDI_TRADEMARK, ndiInfo, ndiOut, ndiSources, ndiStatusText, openNdiLink, setNdiAddresses, watchNdiSources } from './ndi.js';

const $ = (id) => document.getElementById(id);

const SECTIONS = [
  { group: null, items: [['check', 'Service Check', 'checkCircle'], ['general', 'General', 'gear']] },
  { group: 'Audio & Video', items: [['audio', 'Audio', 'speaker'], ['video', 'Video Quality', 'hd'], ['ndi', 'NDI', 'network']] },
  { group: 'Outputs', items: [['displays', 'Screens', 'monitor'], ['streaming', 'Streaming', 'stream'], ['recording', 'Recording', 'record']] },
  { group: 'Presentation', items: [['themes', 'Slide Themes', 'palette'], ['library', 'Songs & Files', 'book']] },
  { group: 'Network', items: [['remote', 'Remote Control', 'phone']] },
];

let ctx; // { sw, mixer, outputs, applyResolution, openOutput, openOutputs, ticker }
let section = 'check';

// ------------------------------------------------------------------ building blocks

function group(title, rows, footnote) {
  const g = el('div', 'sgroup', [el('h2', null, title), el('div', 'box', rows.filter(Boolean))]);
  if (footnote) g.append(el('p', 'foot-note', footnote));
  return g;
}

let rowId = 0;
function row(label, detail, control) {
  // The words name the control, and clicking them works it.
  const one = control instanceof Element && control.matches('input, select');
  if (one && !control.id) control.id = `set-row-${++rowId}`;
  if (control instanceof Element && !one) {
    if (control.matches('.seg')) { control.setAttribute('role', 'group'); control.setAttribute('aria-label', label); }
    for (const f of control.querySelectorAll('input, select')) if (!f.labels?.length && !f.getAttribute('aria-label')) f.setAttribute('aria-label', label);
  }
  return el('div', 'srow', [Object.assign(el(one ? 'label' : 'div', 'lbl', [el('b', null, label), detail ? el('span', null, detail) : null]), one && { htmlFor: control.id }), control]);
}

function sw(checked, onChange) {
  const s = el('input', 'switch');
  s.type = 'checkbox';
  s.checked = checked;
  s.addEventListener('change', () => onChange(s.checked));
  return s;
}

function select(options, value, onChange) {
  const s = el('select');
  for (const [v, label] of options) s.append(new Option(label, v));
  s.value = String(value);
  s.addEventListener('change', () => onChange(s.value));
  return s;
}

function button(label, fn, cls = 'btn') {
  const b = el('button', cls, label);
  b.addEventListener('click', fn);
  return b;
}

const CHECK_ICONS = { ready: 'checkCircle', attention: 'warn', off: 'circle' };

function checkRow(mark, label, detail, action) {
  const r = row(label, detail, action);
  r.classList.add('check-row', mark);
  r.prepend(el('span', 'ic', icon(CHECK_ICONS[mark])));
  return r;
}

const soundHeard = new SoundHeard();
const SOUND_WAITING = 'No signal';
const SOUND_HEARD = 'Receiving audio';

const open = (id, label) => button(label || `Open ${SECTIONS.flatMap((g) => g.items).find((i) => i[0] === id)[1]}`, () => show(id));

// ------------------------------------------------------------------ sections

const BUILD = {
  async check() {
    const { sw: switcher, mixer, outputs, openOutputs } = ctx;
    const cams = switcher.inputs.filter((i) => ['camera', 'ndi', 'screen'].includes(i.type));
    const lost = cams.find((i) => i.status && i.status !== '');
    const ndiMissing = cams.some((i) => i.type === 'ndi') && !(await ndiInfo()).available;
    const outMuted = mixer.master.mute || mixer.master.vol < 0.01;
    const broken = mixer.channels.find((c) => c.error);
    const meter = el('div', 'meter h');
    meter.style.width = '150px';
    for (let i = 0; i < 24; i++) meter.append(el('i'));
    meter.id = 'checkMeter';
    const monitors = await invoke('list_monitors').catch(() => []);
    const places = outputs.destinations;
    const unready = places.find(destinationProblem);
    const health = outputs.quality?.health || 'good';
    const trouble = outputs.live.running && outputs.streamState !== 'live';
    return [
      group('Inputs', [
        Object.assign(checkRow(broken || outMuted ? 'attention' : 'off', 'Sound',
          broken ? `${broken.name}: no signal` : outMuted ? 'Main is muted'
            : SOUND_WAITING,
          el('div', 'ctl', [meter, open('audio')])), { id: 'checkSound' }),
        checkRow(lost || ndiMissing ? 'attention' : cams.length ? 'ready' : 'off', 'Cameras and video',
          ndiMissing ? 'NDI Runtime not installed. See Settings → NDI.' : lost ? `${lost.name}: ${lost.status}` : cams.length ? cams.map((c) => c.name).join(', ') : 'No cameras added',
          button('Open Switcher', () => document.querySelector('[data-tab=switcher]').click())),
      ]),
      group('Outputs', [
        checkRow(openOutputs.has('foh') ? 'ready' : monitors.length < 2 ? 'attention' : 'off', 'Projector',
          openOutputs.has('foh') ? 'Live' : monitors.length < 2 ? 'No second screen detected' : 'Off',
          open('displays')),
        checkRow(trouble || unready || (outputs.live.running && health === 'struggling') ? 'attention' : places.length ? 'ready' : 'off', 'Streaming',
          outputs.live.running ? (trouble ? 'Connecting…' : `Live. Connection: ${HEALTH[health]}.`)
            : unready ? `${unready.name}: ${destinationProblem(unready)}` : places.length ? `${places.map((d) => d.name).join(', ')} set up. Not tested.` : 'No destinations',
          open('streaming')),
        checkRow('ready', 'Recording', settings.recordFolder || 'Videos › AetherCast', open('recording')),
      ]),
    ];
  },

  async general() {
    const version = await appVersion();
    const keys = [
      ['Space', 'Cut Preview to Program (Switcher)'],
      ['1 – 9', 'Input to Preview (Switcher)'],
      ['Enter', 'Go live (Presentation). In a list or the Bible box: Preview first, then live'],
      ['↑ ↓', 'Move through verses, songs, slides and the order of service. On an audio fader, change the level'],
      ['← →', 'Previous / next slide, except in Settings. Page Up / Page Down work on every page'],
      ['Esc', 'Clear overlays (Switcher and Presentation). In Presentation, return to camera'],
      ['Ctrl+F', 'Run the transition (Auto)'],
      ['Ctrl+Shift+B', 'Fade to black'],
      ['Ctrl+Shift+C', 'Hide slide text'],
      ['Ctrl+K', 'Blackout'],
      ['Ctrl+Shift+P', 'Live stream full screen on the projector, or off again. Esc also works when it covers this screen'],
      ['Ctrl+Shift+Space', 'Pause or play that stream'],
      ['Ctrl+1 – 4, Ctrl+5', 'Switcher, Presentation, Stage, Settings, Audio'],
      ['Ctrl+Z', 'Undo remove'],
      ['Ctrl+Shift+L / Ctrl+Shift+R', 'Start or stop streaming / recording'],
    ];
    const table = el('table', 'keys-table');
    for (const [k, a] of keys) table.append(el('tr', null, [el('td', null, el('kbd', null, k)), el('td', null, a)]));
    return [
      group('Appearance', [
        row('Theme', null,
          segmented([{ value: 'dark', label: 'Black' }, { value: 'sanctuary', label: 'Sanctuary' }, { value: 'light', label: 'Light' }], appearance.theme, (v) => setAppearance({ theme: v }))),
        row('Text size', null,
          segmented([{ value: 'standard', label: 'Standard' }, { value: 'large', label: 'Large' }, { value: 'extraLarge', label: 'Extra Large' }], appearance.size, (v) => setAppearance({ size: v }))),
      ], 'Doesn’t affect outputs.'),
      group('Switcher', [
        row('Double-click input to go live', null,
          sw(settings.doubleClickSendsToLive !== false, (v) => { settings.doubleClickSendsToLive = v; saveSettings(); notify('settings'); })),
      ]),
      group('Updates', [
        row('Version', `${version}${{ idle: '', checking: ' · Checking…', newest: ' · Up to date', available: ` · ${updates.release?.version} available`, failed: ` · ${updates.problem}` }[updates.state]}`,
          updates.state === 'available' ? button(`Download ${updates.release.version}`, () => openDownload().catch((e) => toast(String(e.message || e), true)), 'btn prominent')
            : button('Check Now', async (e) => { e.currentTarget.disabled = true; await checkForUpdate(); show('general'); })),
        row('Check for updates automatically', null, sw(settings.updateAuto !== false, (v) => { settings.updateAuto = v; saveSettings(); })),
      ]),
      group('Keyboard Shortcuts', [table]),
    ];
  },

  async audio() {
    const { mixer } = ctx;
    const devices = (await navigator.mediaDevices?.enumerateDevices?.().catch(() => []) || []).filter((d) => d.kind === 'audioinput');
    const add = button('Add Microphone…', () => { document.querySelector('[data-tab=audio]').click(); document.querySelector('.desk-bar .btn')?.click(); });
    const vol = el('input');
    vol.type = 'range';
    vol.min = '0';
    vol.max = '125';
    vol.value = String(Math.round(mixer.master.vol * 100));
    const pct = el('span', 'hint', `${vol.value}%`);
    const delay = slider('Audio delay', { min: 0, max: 500, step: 10, value: mixer.master.delay || 0, show: (v) => `${v} ms` }, (v) => { mixer.master.delay = v; mixer.applyMaster(); saveLive(); });
    delay.node.firstChild.remove(); // the row has the name
    vol.addEventListener('input', () => { mixer.master.vol = Number(vol.value) / 100; mixer.applyMaster(); pct.textContent = `${vol.value}%`; });
    return [
      group('Input', [
        row('Devices', devices.length ? devices.map((d) => d.label || 'Microphone').join(', ') : 'Microphone access required', add),
        ...mixer.channels.map((c) => row(c.name, c.error ? 'No signal' : c.ndi ? 'NDI' : c.kind === 'media' ? 'Video' : 'Microphone', el('span', 'hint', `${Math.round(c.vol * 100)}%${c.mute ? ' · muted' : ''}`))),
      ]),
      group('Output', [
        row('Level', null, el('div', 'ctl', [vol, pct])),
        row('Audio delay', 'Increase if sound is ahead of video.', delay.node),
        row('Monitor on this PC', 'Use headphones to avoid feedback.',
          sw(mixer.master.monitor, (v) => { mixer.ensure(); mixer.master.monitor = v; mixer.applyMaster(); })),
      ]),
    ];
  },

  video() {
    return [
      group('Output', [
        row('Resolution', null, select([['1280x720', '720p'], ['1920x1080', '1080p'], ['3840x2160', '4K']], settings.res, (v) => {
          settings.res = v;
          saveSettings();
          ctx.applyResolution();
          if (ctx.outputs.rec.running || ctx.outputs.live.running) toast('Applies to the next recording or stream.');
        })),
        row('Frame rate', null, select([['25', '25 fps'], ['30', '30 fps'], ['50', '50 fps'], ['60', '60 fps']], settings.fps, (v) => {
          settings.fps = Number(v);
          saveSettings();
          ctx.ticker.postMessage(settings.fps);
          if (ndiOut.on) ndiOut.start(settings.ndiName || 'AetherCast-PGM', settings.fps, ctx.mixer).catch(() => {});
          ctx.applyResolution();
        })),
        row('Bitrate', 'Recommended: 4,500 for 720p, 6,000 for 1080p, 20,000 for 4K.',
          select([1500, 2000, 2500, 3000, 3500, 4000, 4500, 5000, 5500, 6000, 8000, 12000, 20000, 30000].map((n) => [n, `${n.toLocaleString('en')} kbps`]), settings.bitrate, (v) => { settings.bitrate = Number(v); saveSettings(); })),
      ]),
      group('Graphics', [
        row('GPU acceleration', (() => {
          const g = ctx.graphicsInfo?.();
          return g?.gpu ? g.renderer : 'Not in use';
        })(), sw(settings.gpu !== false, (on) => {
          settings.gpu = on;
          saveSettings();
          toast('Restart AetherCast to apply.');
        })),
      ], 'Turn off only if Program shows glitches.'),
    ];
  },

  async ndi() {
    const info = await ndiInfo(true);
    const installed = info.available;
    const link = (label, which, cls = 'btn') => button(label, () => openNdiLink(which), cls);
    const { sw: switcher, mixer } = ctx;

    // Cameras and video coming in: the sources found, with the status of those added.
    const list = el('div');
    const sourceRows = (sources) => {
      const rows = sources.map((source) => {
        const input = switcher.inputs.find((i) => i.type === 'ndi' && i.config.deviceId === source);
        return row(source, input ? ndiStatusText(input.ndiStatus) : 'Available', el('span'));
      });
      if (!sources.length) {
        rows.push(Object.assign(el('p', 'hint', installed ? 'No sources found'
          : 'Requires NDI Runtime'), { style: 'margin: 10px 14px' }));
      }
      list.replaceChildren(...rows);
    };
    sourceRows(ndiSources);
    if (installed) {
      const stop = watchNdiSources(sourceRows);
      const timer = setInterval(() => {
        if (!list.isConnected) { clearInterval(timer); stop(); return; }
        sourceRows(ndiSources);
      }, 1000);
    }

    const addresses = el('input');
    addresses.placeholder = '192.168.1.50';
    addresses.spellcheck = false;
    addresses.style.width = '280px';
    addresses.value = settings.ndiAddresses || '';
    addresses.disabled = !installed;
    addresses.setAttribute('aria-label', 'Manual IP addresses');
    addresses.addEventListener('change', () => {
      settings.ndiAddresses = addresses.value.trim();
      saveSettings();
      setNdiAddresses(settings.ndiAddresses);
    });

    const name = el('input');
    name.placeholder = 'AetherCast-PGM';
    name.spellcheck = false;
    name.style.width = '280px';
    name.value = settings.ndiName || 'AetherCast-PGM';
    name.disabled = !installed;
    name.setAttribute('aria-label', 'NDI name');
    const restart = () => ndiOut.start(settings.ndiName || 'AetherCast-PGM', settings.fps, mixer).catch((e) => toast(`NDI: ${e}`, true));
    name.addEventListener('change', async () => {
      settings.ndiName = name.value.trim() || 'AetherCast-PGM';
      saveSettings();
      if (ndiOut.on) { await ndiOut.stop(); restart(); }
    });
    const send = sw(Boolean(settings.ndiSend && ndiOut.on), async (on) => {
      settings.ndiSend = on;
      saveSettings();
      if (on) await restart();
      else await ndiOut.stop();
    });
    send.disabled = !installed;

    return [
      group('NDI® Runtime', installed ? [
        row('Installed', `Version ${info.version || 'unknown'}`, link('ndi.video', 'website', 'btn plain')),
      ] : [
        row('Not installed',
          'Separate from NDI Tools. Restart AetherCast after installing.',
          el('div', 'ctl', [link('Download from NDI', 'download', 'btn prominent'), link('ndi.video', 'website', 'btn plain')])),
      ], NDI_TRADEMARK),
      group('Sources', [
        list,
        row('Manual IP addresses', 'Separate with commas.', addresses),
      ], 'New NDI sources start muted.'),
      group('Output', [
        row('Send Program as NDI', null, send),
        row('Source name', null, name),
      ]),
    ];
  },

  async displays() {
    const monitors = await invoke('list_monitors').catch(() => []);
    const opts = [['', 'Window'], ...monitors.map((m) => [String(m.index), `${m.name.replace(/^\\\\\.\\/, '')} — ${m.width}×${m.height}${m.primary ? ' (main)' : ''}`])];
    const state = (k) => (ctx.openOutputs.has(k) ? 'Live' : 'Off');
    return [
      group('Projector', [
        row('Screen', null, select(opts, settings.fohMonitor ?? '', (v) => { settings.fohMonitor = v; saveSettings(); })),
        row('Content', null, select(SEND_MODES_LOCAL, pres.mode, (v) => { pres.mode = v; pushPres(); notify('pres'); })),
        row(state('foh'), null, button(ctx.openOutputs.has('foh') ? 'Close' : 'Open', () => ctx.openOutput('foh').then(() => show('displays')))),
      ]),
      group('Stage Display', [
        row('Screen', null, select(opts, settings.stageMonitor ?? '', (v) => { settings.stageMonitor = v; saveSettings(); })),
        row(state('stage'), null, button(ctx.openOutputs.has('stage') ? 'Close' : 'Open', () => ctx.openOutput('stage').then(() => show('displays')))),
      ]),
    ];
  },

  streaming() {
    const list = settings.destinations;
    const locked = ctx.outputs.live.running;
    const field = (value, onChange, more = {}) => {
      const i = Object.assign(el('input'), { value: value || '', spellcheck: false, disabled: locked, ...more });
      i.addEventListener('change', () => { onChange(i.value.trim()); saveSettings(); show('streaming'); });
      return i;
    };
    const places = list.map((d) => {
      const problem = destinationProblem(d);
      const state = el('span', null, ctx.outputs.live.running && d.on ? '' : problem || 'Not tested');
      state.dataset.destination = d.id;
      const on = sw(d.on, (v) => { d.on = v; saveSettings(); });
      on.disabled = locked;
      on.setAttribute('aria-label', `Stream to ${d.name}`);
      const top = el('div', 'srow', [el('div', 'lbl', [el('b', null, 'Enabled'), state]), on]);
      const remove = button('Remove', () => { settings.destinations = list.filter((x) => x !== d); saveSettings(); show('streaming'); }, 'btn danger');
      remove.disabled = locked;
      return group(d.name, [
        top,
        row('Name', null, field(d.name, (v) => { d.name = v || PLATFORMS[d.platform].name; })),
        row('Server', null, field(d.server, (v) => { d.server = v; }, { placeholder: 'rtmp://, rtmps:// or srt://' })),
        row('Stream key', d.server.trim().toLowerCase().startsWith('srt://') ? 'Not needed for SRT.' : 'Keep your stream key private.',
          el('div', 'ctl', [field(d.key, (v) => { d.key = v; }, { type: 'password', placeholder: 'Stream key' }), remove])),
      ]);
    });
    const add = button('Add Destination', () => popMenu(add, Object.entries(PLATFORMS).map(([id, p]) => ({
      label: id === 'custom' ? 'Custom (RTMP, RTMPS or SRT)' : p.name,
      action: () => { list.push(newDestination(id)); saveSettings(); show('streaming'); },
    }))), list.length ? 'btn' : 'btn prominent');
    add.disabled = locked;
    const auto = sw(settings.autoQuality !== false, (v) => { settings.autoQuality = v; saveSettings(); });
    auto.disabled = locked;
    const speed = row('Upload speed', 'Sends test data to Cloudflare. Takes a few seconds.', el('div', 'ctl'));
    const say = (text) => { speed.querySelector('.lbl span').textContent = text; };
    const test = button('Test', async () => {
      test.disabled = true;
      test.textContent = 'Testing…';
      say('Sending test data…');
      speed.querySelector('.use')?.remove();
      try {
        const kbps = await invoke('upload_speed');
        const places = Math.max(1, list.filter((d) => d.on && !destinationProblem(d)).length);
        const best = suggestBitrate(kbps, places, Number(String(settings.res).split('x')[1]) || 1080);
        const each = places > 1 ? ` for each of ${places} destinations` : '';
        say(`${(kbps / 1000).toFixed(1)} Mbps. ${best ? `Recommended: ${best.toLocaleString('en')} kbps${each}.` : `Too slow for a steady stream${places > 1 ? ` to ${places} destinations` : ''}.`}`);
        if (best && best !== Number(settings.bitrate)) {
          speed.querySelector('.ctl').prepend(button(`Use ${best.toLocaleString('en')} kbps`, (e) => { settings.bitrate = best; saveSettings(); e.currentTarget.remove(); show('streaming'); }, 'btn use'));
        }
      } catch (e) {
        say(String(e.message || e));
      }
      test.disabled = false;
      test.textContent = 'Test';
    });
    test.disabled = locked;
    speed.querySelector('.ctl').append(test);
    const ff = field(settings.ffmpeg, (v) => { settings.ffmpeg = v; }, { placeholder: 'Built in' });
    const status = el('span', 'hint', '');
    const check = button('Check', async () => {
      try {
        status.textContent = `Ready: ${await invoke('ffmpeg_check', { path: settings.ffmpeg || null })}`;
      } catch (e) {
        status.textContent = String(e.message || e);
      }
    });
    return [
      group('Destinations', [
        row(list.length ? `${list.length} added` : 'No destinations', null, add),
      ], locked ? 'Stop the stream to make changes.' : 'Dropped streams reconnect automatically.'),
      ...places,
      group('Quality', [
        row('Bitrate', 'Change it in Settings › Video Quality.', el('span', 'hint', `${Number(settings.bitrate).toLocaleString('en')} kbps`)),
        row('Automatic quality', 'Lowers the bitrate when the internet slows down, then restores it.', auto),
        speed,
      ]),
      group('Encoder', [
        row('FFmpeg', 'Leave empty to use the built-in version.', el('div', 'ctl', [ff, check])),
        status,
      ]),
    ];
  },

  recording() {
    const locked = ctx.outputs.rec.running;
    const format = select(Object.entries(RECORD_FORMATS).map(([id, f]) => [id, f.name]), settings.recordFormat || 'mp4', (v) => { settings.recordFormat = v; saveSettings(); show('recording'); });
    format.disabled = locked;
    const about = {
      mp4: 'Best compatibility.',
      hevc: 'Smaller files. Needs a newer player.',
      prores: 'For editing. About 60 GB per hour at 1080p.',
    };
    return [
      group('Format', [row('Recording format', about[settings.recordFormat] || about.mp4, format)],
        locked ? 'Stop recording to make changes.' : null),
      group('Folder', [
        row('Save to', settings.recordFolder || 'Videos › AetherCast', el('div', 'ctl', [
          button('Change…', async () => {
            const folder = await invoke('pick_folder', { title: 'Choose where recordings are saved' });
            if (folder) { settings.recordFolder = folder; saveSettings(); show('recording'); }
          }),
          settings.recordFolder ? button('Use Videos', () => { settings.recordFolder = ''; saveSettings(); show('recording'); }, 'btn plain') : null,
          button('Show Folder', () => invoke('open_recordings_folder', { folder: settings.recordFolder || null }).catch((e) => toast(String(e), true))),
        ])),
      ]),
    ];
  },

  themes() {
    const logoText = el('input');
    logoText.value = pres.logo.text || '';
    logoText.addEventListener('change', () => { pres.logo.text = logoText.value.trim(); pushPres(); });
    const logoPick = button(pres.logo.image ? 'Change Picture…' : 'Choose Picture…', () => {
      const pick = $('filePick');
      pick.accept = 'image/*';
      pick.onchange = async () => {
        const f = pick.files[0];
        pick.value = '';
        if (!f) return;
        pres.logo.image = await imageToDataUrl(f, 1600, 900, 'image/png');
        pushPres();
        show('themes');
      };
      pick.click();
    });
    const rows = [['song', 'Songs'], ['scripture', 'Scripture'], ['other', 'Everything else']].map(([k, label]) => themeRow(k, label));
    return [
      group('Logo', [
        row('Church name', null, logoText),
        row('Logo picture', pres.logo.image ? 'Replaces the name.' : null, el('div', 'ctl', [logoPick, pres.logo.image ? button('Remove', () => { pres.logo.image = null; pushPres(); show('themes'); }, 'btn plain') : null])),
      ]),
      signatureThemes(),
      group('Default Styles', rows, 'Slides with their own style keep it.'),
      group('Songs', [
        row('Lines per slide', null, select([[2, '2'], [3, '3'], [4, '4'], [5, '5'], [6, '6']], settings.lines, (v) => { settings.lines = Number(v); saveSettings(); refreshSlides(); })),
      ]),
    ];
  },

  library() {
    const statusLine = el('span', null, syncStatus() || (libraryFolder() ? 'Synced' : 'Not shared'));
    onSyncStatus((t) => { statusLine.textContent = t; });
    return [
      group('Shared Library', [
        row('Folder', libraryFolder() || 'Not shared',
          el('div', 'ctl', [
            button(libraryFolder() ? 'Change…' : 'Choose…', async () => { if (await chooseLibraryFolder()) toast('Song library is now shared'); show('library'); }),
            libraryFolder() ? button('Sync Now', syncNow) : null,
            libraryFolder() ? button('Stop Sharing', () => { stopSharing(); show('library'); }, 'btn danger') : null,
          ])),
        el('div', 'srow', [el('div', 'lbl', el('span', null, statusLine))]),
      ], 'Use a folder synced by OneDrive or Dropbox.'),
      group('Files', [
        el('div', 'srow', [el('div', 'ctl', [
          button('Open Service File…', () => openServiceFile()),
          button('Export Service File…', () => saveServiceFile()),
          button('Import Song Library…', importLibraryFile),
          button('Export Song Library…', exportLibraryFile),
        ])]),
      ]),
      group('Import', [
        row('Song files', 'OpenLyrics, SongSelect, plain text', button('Import Songs…', importSongFiles)),
        row('EasyWorship 6 and 7', null, button('Import from EasyWorship…', importEasyWorship)),
      ]),
      planningGroup(),
      songUseGroup(),
      biblesGroup(),
    ];
  },
};

// ---- Planning Center (Mac PlanningCenterSettings)

const planning = { types: null, type: '', plans: [], plan: '', append: false };

function planningGroup() {
  const rows = el('div');
  const status = el('p', 'hint');
  status.style.margin = '8px 14px';
  const run = async (work) => {
    status.textContent = 'Connecting…';
    try {
      status.textContent = (await work()) || '';
      draw();
    } catch (e) {
      status.textContent = String(e.message || e);
    }
  };
  const field = (key, label, type) => {
    const i = Object.assign(el('input'), { type, value: settings[key] || '', placeholder: label, spellcheck: false });
    i.addEventListener('change', () => { settings[key] = i.value.trim(); saveSettings(); draw(); });
    return row(label, null, i);
  };
  const draw = () => {
    const connect = button(planning.types ? 'Refresh' : 'Connect', () => run(async () => {
      planning.types = await serviceTypes();
      return planning.types.length ? '' : 'No service types found.';
    }));
    connect.disabled = !planningReady();
    const list = [field('planningId', 'Application ID', 'text'), field('planningSecret', 'Secret', 'password')];
    const type = planning.types?.length && select([['', 'Choose…'], ...planning.types.map((t) => [t.id, t.name])], planning.type, (v) => {
      Object.assign(planning, { type: v, plan: '', plans: [] });
      if (v) run(async () => { planning.plans = await plansFor(v); return planning.plans.length ? '' : 'No upcoming plans.'; });
      else draw();
    });
    list.push(row('Service type', planningReady() ? null : 'Enter your token to connect.', el('div', 'ctl', [type, connect])));
    if (planning.plans.length) {
      const load = button('Load', () => run(async () => {
        const plan = planning.plans.find((p) => p.id === planning.plan);
        const n = await loadPlan(planning.type, plan, planning);
        return `Loaded ${n} item${n === 1 ? '' : 's'} from ${plan.title}.`;
      }), 'btn prominent');
      load.disabled = !planning.plan;
      list.push(row('Plan', null, el('div', 'ctl', [
        select([['', 'Choose…'], ...planning.plans.map((p) => [p.id, `${p.dates}  ${p.title}`])], planning.plan, (v) => { planning.plan = v; draw(); }),
        select([['', 'Replace the order'], ['add', 'Add to the order']], planning.append ? 'add' : '', (v) => { planning.append = Boolean(v); }),
        load,
      ])));
    }
    rows.replaceChildren(...list);
  };
  draw();
  return group('Planning Center', [rows, status], 'Requires a personal access token from api.planningcenteronline.com.');
}

// ---- Song use for CCLI (Mac SongUseSettings)

function songUseGroup() {
  const half = new Date();
  half.setMonth(half.getMonth() - 6);
  const day = (d) => Object.assign(el('input'), { type: 'date', value: localDay(d) });
  const from = day(half);
  const to = day(new Date());
  const count = el('span');
  const update = () => {
    const n = useReport(from.value, to.value).length;
    count.textContent = `${n} song${n === 1 ? '' : 's'}`;
  };
  from.addEventListener('change', update);
  to.addEventListener('change', update);
  update();
  const report = row('Report', '', el('div', 'ctl', [from, 'to', to, button('Export…', async () => {
    try {
      const path = await invoke('pick_save', { title: 'Save the song use report', fileName: `Song use ${from.value} to ${to.value}.csv`, filters: [{ name: 'Spreadsheet (CSV)', extensions: ['csv'] }], directory: null });
      if (!path) return;
      await invoke('file_write_text', { path, text: `\ufeff${useCsv(from.value, to.value)}` }); // Excel needs the mark to read accents
      toast('Report saved');
    } catch (e) {
      toast(`The report wasn’t saved: ${e.message || e}`, true);
    }
  })]));
  report.querySelector('.lbl').append(count);
  return group('CCLI Reporting', [
    row('Log songs used', null, sw(settings.songUse !== false, (v) => { settings.songUse = v; saveSettings(); })),
    report,
  ]);
}

// ---- More Bibles (Mac BibleSettings)

let onlineBibles = null; // what the key can read, after Show Bibles

function biblesGroup() {
  const changed = async () => { await biblesChanged(); if (currentSection() === 'library') show('library'); };
  const attempt = async (work) => {
    try {
      await work();
    } catch (e) {
      toast(String(e.message || e), true);
    }
  };
  const key = Object.assign(el('input'), { type: 'password', value: settings.apiBibleKey || '', placeholder: 'Key' });
  key.addEventListener('change', () => { settings.apiBibleKey = key.value.trim(); saveSettings(); });
  const list = el('div', 'bible-list');
  const renderOnline = () => {
    list.hidden = !onlineBibles;
    if (!onlineBibles) return;
    list.replaceChildren(...onlineBibles.map((b) => {
      const code = b.abbreviation.toUpperCase();
      const add = button('Add', () => attempt(async () => {
        await invoke('bible_online_add', { id: b.id, code, name: b.name });
        await changed();
        toast(`${code} is in the translation menu`);
      }));
      add.disabled = addedBibles().some((a) => a.code === code);
      return row(`${code}  ${b.name}`, b.language, add);
    }));
    if (!onlineBibles.length) list.append(el('p', 'hint', 'No Bibles on this key. Add some at api.bible.'));
  };
  renderOnline();
  return group('Bibles', [
    ...addedBibles().map((b) => row(`${b.code}  ${b.name}`, b.kind === 'online' ? 'API.Bible' : 'Imported',
      button('Remove', () => attempt(async () => { await invoke('bible_remove', { code: b.code }); await changed(); }), 'btn danger'))),
    row('Bible file', 'Zefania XML or OSIS', button('Import Bible…', () => attempt(() => importBible(changed)))),
    row('API.Bible key', 'Get a key at api.bible', el('div', 'ctl', [key, button('Show Bibles', () => attempt(async () => {
      settings.apiBibleKey = key.value.trim();
      saveSettings();
      if (!settings.apiBibleKey) throw new Error('Enter your API.Bible key first.');
      onlineBibles = await invoke('bible_online_list', { key: settings.apiBibleKey });
      renderOnline();
    }))])),
    list,
  ], 'Only add Bibles your church is licensed to use.');
}

async function importBible(changed) {
  const path = await invoke('pick_open', { title: 'Choose a Bible your church owns or is licensed to use', filters: [{ name: 'Zefania XML or OSIS', extensions: ['xml', 'osis'] }], directory: null });
  if (!path) return;
  const file = path.split(/[\\/]/).pop().replace(/\.[^.]+$/, '');
  const code = Object.assign(el('input', 'tf'), { placeholder: 'e.g. NIV', maxLength: 16 });
  const name = Object.assign(el('input', 'tf'), { value: file });
  const ok = await sheet({
    title: 'Name this translation', cls: 'alert-sheet',
    body: el('div', null, [el('div', 'field', [el('label', null, 'Short code'), code]), el('div', 'field', [el('label', null, 'Full name'), name])]),
    buttons: [{ label: 'Cancel', value: false }, { label: 'Import', value: true, kind: 'prominent' }],
  });
  if (!ok) return;
  const count = await invoke('bible_import', { path, code: code.value, name: name.value });
  await changed();
  toast(`Added ${code.value.trim().toUpperCase()}: ${count.toLocaleString()} verses`);
}

const SEND_MODES_LOCAL = [['both', 'Projector + Stream'], ['foh', 'Projector Only'], ['stream', 'Stream Only']];

function themeRow(key, label) {
  const theme = settings.themes[key] || {};
  const st = normalizeStyle(theme.style);
  const c = el('canvas');
  c.width = 320;
  c.height = 180;
  c.style.cssText = 'width:160px;aspect-ratio:16/9;border-radius:5px;border:1px solid var(--line-1)';
  const sample = key === 'scripture'
    ? { header: 'John 3:16', text: 'For God so loved the world, that he gave his only begotten Son', footer: 'KJV' }
    : key === 'song' ? { text: 'Amazing grace, how sweet the sound\nThat saved a wretch like me', footer: 'John Newton' } : { text: 'Welcome' };
  drawSlide(c.getContext('2d'), 320, 180, sample, { bg: theme.bg, style: st, t: 8 });
  const save = (patch) => {
    settings.themes[key] = { ...settings.themes[key], ...patch };
    saveSettings();
    refreshSlides();
    show('themes');
  };
  const bg = el('button', 'btn', [bgName(theme.bg), icon('chevDown', 'chev')]);
  bg.addEventListener('click', () => popMenu(bg, [
    { label: 'Art', sub: artMenuItems(theme.bg, (a) => save({ bg: a })) },
    '-',
    ...BACKGROUNDS.map((b) => ({ label: b.name, hint: b.mood, checked: theme.bg === b.id, action: () => save({ bg: b.id }) })),
    { label: 'Black', checked: theme.bg === 'black', action: () => save({ bg: 'black' }) },
    '-',
    { label: 'Picture…', action: () => {
      const pick = $('filePick');
      pick.accept = 'image/*';
      pick.onchange = async () => {
        const f = pick.files[0];
        pick.value = '';
        if (f) save({ bg: { image: await imageToDataUrl(f, 1920, 1080) } });
      };
      pick.click();
    } },
  ]));
  const font = fontSelect(st.font, (v) => save({ style: { ...st, font: v } }));
  const size = select([[0.7, '70%'], [0.85, '85%'], [1, '100%'], [1.15, '115%'], [1.3, '130%'], [1.6, '160%'], [2, '200%']], st.scale, (v) => save({ style: { ...st, scale: Number(v) } }));
  const align = segmented([{ value: 'left', label: 'Left' }, { value: 'center', label: 'Centre' }, { value: 'right', label: 'Right' }], st.align, (v) => save({ style: { ...st, align: v } }));
  const bold = el('button', `key${st.bold ? ' lit-sel' : ''}`, 'B');
  bold.style.cssText = 'font-weight:800;height:28px;min-width:30px';
  bold.addEventListener('click', () => save({ style: { ...st, bold: !st.bold } }));
  const ctl = el('div', null, [el('div', 'fmtbar', [bg, font, size, bold]), theme.bg?.art ? artControls(theme.bg, (a) => save({ bg: a })) : null, el('div', 'fmtbar', [align])]);
  ctl.style.cssText = 'display:flex;flex-direction:column;gap:6px;align-items:flex-end';
  const r = el('div', 'srow', [c, el('div', 'lbl', el('b', null, label)), ctl]);
  return r;
}

// Ready-made looks: art with the font and text position made for it (Mac SignatureThemes).
let sigChoice = null;      // the design being looked at, before a Use button
let sigBefore = null;      // both themes before the last change, for Undo
function signatureThemes() {
  const themes = settings.themes;
  const shown = sigChoice
    || [themes.scripture?.bg, themes.song?.bg, themes.other?.bg].find((b) => b && typeof b === 'object' && b.art)
    || artwork('mendedGold');
  const info = artworkInfo(shown.art);
  const look = { bg: shown, style: { ...normalizeStyle(null), ...artworkStyle(shown.art) } };
  const same = (t) => JSON.stringify(t?.bg) === JSON.stringify(look.bg) && JSON.stringify(normalizeStyle(t?.style)) === JSON.stringify(normalizeStyle(look.style));
  const sample = el('canvas');
  sample.width = 800;
  sample.height = 450;
  drawSlide(sample.getContext('2d'), 800, 450, {
    header: 'Psalm 46:10', footer: 'KJV',
    text: 'Be still, and know that I am God: I will be exalted among the heathen, I will be exalted in the earth.',
  }, { bg: look.bg, style: look.style, t: 40 });
  const apply = (change) => {
    sigBefore = JSON.parse(JSON.stringify({ scripture: themes.scripture, song: themes.song, other: themes.other }));
    change();
    saveSettings();
    refreshSlides();
    show('themes');
  };
  const useScripture = button('Use for Scripture', () => apply(() => { themes.scripture = { ...themes.scripture, ...look }; }));
  useScripture.disabled = same(themes.scripture);
  const useSlides = button('Use for Songs & Slides', () => apply(() => {
    themes.song = { ...themes.song, ...look };
    themes.other = { ...themes.other, ...look };
  }));
  useSlides.disabled = same(themes.song) && same(themes.other);
  const undo = sigBefore ? button('Undo', () => {
    Object.assign(themes, sigBefore);
    sigBefore = null;
    saveSettings();
    refreshSlides();
    show('themes');
  }) : null;
  if (undo) undo.title = 'Restore both themes';
  const pick = (a) => { sigChoice = a; show('themes'); };
  const top = el('div', 'sig', [sample, el('div', 'info', [
    el('h3', null, info.title),
    el('span', 'hint', `Font: ${look.style.font || 'System'}`),
    artControls(shown, pick),
    el('div', 'fmtbar', [useScripture, useSlides]),
    undo,
  ])]);
  const grid = el('div', 'sig-grid');
  for (const a of ARTWORKS) {
    const isSel = a.id === shown.art;
    const art = isSel ? shown : artwork(a.id);
    const c = el('canvas');
    c.width = 320;
    c.height = 180;
    drawArtwork(c.getContext('2d'), 320, 180, art, 40);
    const b = el('button', null, [c, el('span', null, a.title)]);
    b.setAttribute('aria-selected', String(isSel));
    b.addEventListener('click', () => pick(art));
    grid.append(b);
  }
  return group('Signature Themes', [top, grid]);
}

// ------------------------------------------------------------------ navigation

export async function show(id) {
  section = id;
  for (const b of $('setSide').querySelectorAll('button')) b.setAttribute('aria-selected', String(b.dataset.section === id));
  const main = $('setMain');
  const remote = main.querySelector('[data-section=remote]');
  for (const n of [...main.children]) if (n !== remote) n.remove();
  remote.hidden = id !== 'remote';
  if (id === 'remote') {
    if (!remote.querySelector('.sum-remote')) {
      // The static markup carries its own heading; keep the summary consistent.
    }
    return;
  }
  const title = SECTIONS.flatMap((g) => g.items).find((i) => i[0] === id)[1];
  const parts = await BUILD[id]();
  if (section !== id) return;
  main.insertBefore(el('h1', null, title), remote);
  for (const p of parts) main.insertBefore(p, remote);
}

/** Called every frame while Settings › Service Check is showing. */
export function tickSettings(level) {
  for (const s of document.querySelectorAll('[data-destination]')) {
    const text = streamStateText(ctx.outputs.states.get(s.dataset.destination), ctx.outputs.quality);
    if (text && s.textContent !== text) s.textContent = text;
  }
  const meter = $('checkMeter');
  if (!meter) return;
  const n = Number.isFinite(level) ? Math.round(Math.max(0, Math.min(24, ((level + 60) / 60) * 24))) : 0;
  [...meter.children].forEach((c, i) => { c.className = i < n ? (i >= 22 ? 'r' : i >= 17 ? 'a' : 'g') : ''; });
  const r = $('checkSound');
  const mark = soundHeard.update(level) ? 'ready' : 'off';
  if (!r || r.classList.contains('attention') || r.classList.contains(mark)) return;
  r.classList.remove('ready', 'off');
  r.classList.add(mark);
  r.querySelector('.ic').replaceChildren(icon(CHECK_ICONS[mark]));
  r.querySelector('.lbl span').textContent = mark === 'ready' ? SOUND_HEARD : SOUND_WAITING;
}

export function initSettingsUi(opts) {
  ctx = opts;
  const side = $('setSide');
  side.replaceChildren();
  for (const g of SECTIONS) {
    if (g.group) side.append(el('div', 'grp-t', g.group));
    for (const [id, label, ic] of g.items) {
      const b = el('button', null, [icon(ic), label]);
      b.dataset.section = id;
      b.addEventListener('click', () => show(id));
      side.append(b);
    }
  }
  show(section);
}

export function currentSection() {
  return section;
}
