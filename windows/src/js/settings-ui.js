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
import { PLATFORMS, RECORD_FORMATS, destinationProblem, newDestination, streamStateText } from './outputs.js';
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
  { group: 'Sound and picture', items: [['audio', 'Audio', 'speaker'], ['video', 'Video Quality', 'hd'], ['ndi', 'NDI', 'network']] },
  { group: 'Where it goes', items: [['displays', 'Screens', 'monitor'], ['streaming', 'Streaming', 'stream'], ['recording', 'Recording', 'record']] },
  { group: 'Slides', items: [['themes', 'Slide Themes', 'palette'], ['library', 'Songs & Files', 'book']] },
  { group: 'Other devices', items: [['remote', 'Remote Control', 'phone']] },
];
const SUMMARY = {
  check: 'What’s ready for the service, and what still needs you.',
  general: 'How AetherCast looks and behaves on this PC.',
  audio: 'The sound that goes to your stream and recording.',
  video: 'Picture size and quality for streaming and recording.',
  ndi: 'Cameras and video over your network, including NDI|HX cameras.',
  displays: 'The projector and the stage screen.',
  streaming: 'Where your live stream goes.',
  recording: 'Where recordings are saved.',
  themes: 'The logo, and the normal look of your slides.',
  library: 'Share songs between computers, and move services between them.',
  remote: 'Control the service from a phone, Stream Deck or another computer.',
};

let ctx; // { sw, mixer, outputs, applyResolution, openOutput, openOutputs, ticker }
let section = 'check';

// ------------------------------------------------------------------ building blocks

function group(title, rows, footnote) {
  const g = el('div', 'sgroup', [el('h2', null, title), el('div', 'box', rows.filter(Boolean))]);
  if (footnote) g.append(el('p', 'foot-note', footnote));
  return g;
}

function row(label, detail, control) {
  return el('div', 'srow', [el('div', 'lbl', [el('b', null, label), detail ? el('span', null, detail) : null]), control]);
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
const SOUND_WAITING = 'Nothing heard yet. Speak or play something.';
const SOUND_HEARD = 'Hearing sound. This is the level going to your stream and recording.';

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
    const trouble = outputs.live.running && outputs.streamState !== 'live';
    return [
      group('Coming in', [
        Object.assign(checkRow(broken || outMuted ? 'attention' : 'off', 'Sound',
          broken ? `${broken.name} isn’t sending sound.` : outMuted ? 'Main is muted or turned all the way down, so nothing goes out.'
            : SOUND_WAITING,
          el('div', 'ctl', [meter, open('audio')])), { id: 'checkSound' }),
        checkRow(lost || ndiMissing ? 'attention' : cams.length ? 'ready' : 'off', 'Cameras and video',
          ndiMissing ? 'You have an NDI input, but NDI’s library isn’t installed. See Settings → NDI.' : lost ? `${lost.name}: ${lost.status}.` : cams.length ? cams.map((c) => c.name).join(', ') : 'No camera has been added.',
          button('Open Switcher', () => document.querySelector('[data-tab=switcher]').click())),
      ]),
      group('Going out', [
        checkRow(openOutputs.has('foh') ? 'ready' : monitors.length < 2 ? 'attention' : 'off', 'Projector',
          openOutputs.has('foh') ? 'Projecting now.' : monitors.length < 2 ? 'Only one screen is connected. Plug in the projector.' : 'Not showing yet. Open it from Screens in the toolbar.',
          open('displays')),
        checkRow(trouble || unready ? 'attention' : places.length ? 'ready' : 'off', 'Streaming',
          outputs.live.running ? (trouble ? 'Connecting. See Settings → Streaming.' : 'Streaming now.')
            : unready ? `${unready.name}: ${destinationProblem(unready)}` : places.length ? `${places.map((d) => d.name).join(', ')}: the server and key are filled in.` : 'Add somewhere to stream to first.',
          open('streaming')),
        checkRow('ready', 'Recording', settings.recordFolder ? `Saves to ${settings.recordFolder}.` : 'Saves to Videos › AetherCast.', open('recording')),
      ], 'Streaming isn’t tested until you start it. Try a private or unlisted stream before Sunday.'),
    ];
  },

  async general() {
    const version = await appVersion();
    const keys = [
      ['Space', 'Cut Preview to Program'],
      ['1 – 9', 'Put that input in Preview (Switcher)'],
      ['Enter', 'Go live with the cued slide (Presentation)'],
      ['← →', 'Previous / next live slide'],
      ['Esc', 'Clear all overlays; back to the camera on Presentation'],
      ['Ctrl+F', 'Run the transition (Auto)'],
      ['Ctrl+Shift+B', 'Fade to black'],
      ['Ctrl+Shift+C', 'Hide or show slide text'],
      ['Ctrl+K', 'Blackout'],
      ['Ctrl+Z', 'Undo removing an input or service item'],
      ['Ctrl+Shift+L / Ctrl+Shift+R', 'Start or stop streaming / recording'],
    ];
    const table = el('table', 'keys-table');
    for (const [k, a] of keys) table.append(el('tr', null, [el('td', null, el('kbd', null, k)), el('td', null, a)]));
    return [
      group('Appearance', [
        row('Theme', 'Sanctuary is warm and easy on the eyes in a dark booth. Outputs never change.',
          segmented([{ value: 'sanctuary', label: 'Sanctuary' }, { value: 'dark', label: 'Black' }, { value: 'light', label: 'Light' }], appearance.theme, (v) => setAppearance({ theme: v }))),
        row('Text size', null,
          segmented([{ value: 'standard', label: 'Standard' }, { value: 'large', label: 'Large' }, { value: 'extraLarge', label: 'Extra Large' }], appearance.size, (v) => setAppearance({ size: v }))),
      ]),
      group('Switcher', [
        row('Double-click an input to take it live', 'Off: double-click does nothing, so a slip of the mouse never goes to air.',
          sw(settings.doubleClickSendsToLive !== false, (v) => { settings.doubleClickSendsToLive = v; saveSettings(); notify('settings'); })),
      ]),
      group('Updates', [
        row('This version', `Version ${version}${{ idle: '', checking: '. Checking…', newest: '. This is the newest.', available: `. ${updates.release?.version} is available.`, failed: `. ${updates.problem}` }[updates.state]}`,
          updates.state === 'available' ? button(`Download ${updates.release.version}`, () => openDownload().catch((e) => toast(String(e.message || e), true)), 'btn prominent')
            : button('Check Now', async (e) => { e.currentTarget.disabled = true; await checkForUpdate(); show('general'); })),
        row('Check automatically', 'Once a day, only while nothing is live.', sw(settings.updateAuto !== false, (v) => { settings.updateAuto = v; saveSettings(); })),
      ], 'AetherCast asks GitHub and tells you when a new version is out. Nothing installs by itself: you download it and run it when you’re ready.'),
      group('Keyboard shortcuts', [table], 'Shortcuts are ignored while you’re typing in a text field.'),
    ];
  },

  async audio() {
    const { mixer } = ctx;
    const devices = (await navigator.mediaDevices?.enumerateDevices?.().catch(() => []) || []).filter((d) => d.kind === 'audioinput');
    const add = button('Add Microphone…', () => { document.querySelector('[data-tab=switcher]').click(); document.querySelector('#audioPane .sec-head .key')?.click(); });
    const vol = el('input');
    vol.type = 'range';
    vol.min = '0';
    vol.max = '125';
    vol.value = String(Math.round(mixer.master.vol * 100));
    const pct = el('span', 'hint', `${vol.value}%`);
    const delay = slider('Sound delay', { min: 0, max: 500, step: 10, value: mixer.master.delay || 0, show: (v) => `${v} ms` }, (v) => { mixer.master.delay = v; mixer.applyMaster(); saveLive(); });
    delay.node.firstChild.remove(); // the row has the name
    vol.addEventListener('input', () => { mixer.master.vol = Number(vol.value) / 100; mixer.applyMaster(); pct.textContent = `${vol.value}%`; });
    return [
      group('Microphone or sound desk', [
        row('Audio inputs', devices.length ? devices.map((d) => d.label || 'Microphone').join(', ') : 'Allow microphone access to see your devices.', add),
        ...mixer.channels.map((c) => row(c.name, c.error ? 'Not sending sound. Check it is plugged in.' : c.ndi ? 'Sound from an NDI source' : c.kind === 'media' ? 'Sound from a video input' : 'Microphone', el('span', 'hint', `${Math.round(c.vol * 100)}%${c.mute ? ' · muted' : ''}`))),
      ]),
      group('What you send out', [
        row('Main level', null, el('div', 'ctl', [vol, pct])),
        row('Sound delay', 'If lips move after the words, add delay until they match.', delay.node),
        row('Listen on this PC', 'Play Main through this computer’s speakers or headphones.',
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
          if (ctx.outputs.rec.running || ctx.outputs.live.running) toast('The new size applies to the next recording or stream.');
        })),
        row('Frame rate', null, select([['25', '25 fps'], ['30', '30 fps'], ['50', '50 fps'], ['60', '60 fps']], settings.fps, (v) => {
          settings.fps = Number(v);
          saveSettings();
          ctx.ticker.postMessage(settings.fps);
          if (ndiOut.on) ndiOut.start(settings.ndiName || 'AetherCast-PGM', settings.fps, ctx.mixer).catch(() => {});
          ctx.applyResolution();
        })),
        row('Bitrate', 'Higher looks better but needs a faster upload. 4500 kbps suits 720p; 6000 suits 1080p, and 4K needs 20000 or more.',
          select([[2500, '2500 kbps'], [3500, '3500 kbps'], [4500, '4500 kbps'], [6000, '6000 kbps'], [8000, '8000 kbps'], [12000, '12000 kbps'], [20000, '20000 kbps'], [30000, '30000 kbps']], settings.bitrate, (v) => { settings.bitrate = Number(v); saveSettings(); })),
      ]),
      group('Graphics', [
        row('Use the graphics card', (() => {
          const g = ctx.graphicsInfo?.();
          return g?.gpu ? `Program is mixed on ${g.renderer}.` : `Program is mixed by the processor (${g?.renderer || 'unknown'}).`;
        })(), sw(settings.gpu !== false, (on) => {
          settings.gpu = on;
          saveSettings();
          toast('This applies the next time AetherCast opens.');
        })),
      ], 'Mixing on the graphics card leaves the processor free for cameras and the stream. Turn it off only if Program shows glitches.'),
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
        return row(source, input ? ndiStatusText(input.ndiStatus) : 'Found. Add it from the Switcher → Add Input.', el('span'));
      });
      if (!sources.length) {
        rows.push(Object.assign(el('p', 'hint', installed ? 'Nothing found yet. Check that the camera is on, uses the same network, and has NDI turned on.'
          : 'Cameras will appear here once NDI’s library is installed.'), { style: 'margin: 10px 14px' }));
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
    addresses.setAttribute('aria-label', 'Camera addresses');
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
      group('NDI® on this PC', installed ? [
        row('Installed', `Version ${info.version || 'unknown'}`, link('ndi.video', 'website', 'btn plain')),
      ] : [
        row('NDI’s free library isn’t installed',
          'NDI Tools doesn’t include the copy other apps can use. Download it from NDI, run the installer, then reopen AetherCast.',
          el('div', 'ctl', [link('Download from NDI', 'download', 'btn prominent'), link('ndi.video', 'website', 'btn plain')])),
      ], NDI_TRADEMARK),
      group('Cameras and video coming in', [
        list,
        row('Camera addresses', 'Only if a camera doesn’t appear. Type its IP address. Separate several with commas.', addresses),
      ], 'NDI|HX cameras appear in this list with full NDI ones. An NDI input’s sound starts muted, so a camera’s own microphone can’t join your mix by accident. Unmute it on the Switcher.'),
      group('Send Program to other apps', [
        row('Send Program as NDI', null, send),
        row('Name', 'What other apps will see.', name),
      ], 'Sends your live picture and sound as full NDI. Sending NDI|HX needs a paid licence from NDI, so AetherCast doesn’t offer it.'),
    ];
  },

  async displays() {
    const monitors = await invoke('list_monitors').catch(() => []);
    const opts = [['', 'A window (for testing)'], ...monitors.map((m) => [String(m.index), `${m.name.replace(/^\\\\\.\\/, '')} — ${m.width}×${m.height}${m.primary ? ' (main)' : ''}`])];
    const state = (k) => (ctx.openOutputs.has(k) ? 'Showing now' : 'Off');
    return [
      group('Projector', [
        row('Screen', null, select(opts, settings.fohMonitor ?? '', (v) => { settings.fohMonitor = v; saveSettings(); })),
        row('Show', null, select(SEND_MODES_LOCAL, pres.mode, (v) => { pres.mode = v; pushPres(); notify('pres'); })),
        row(state('foh'), null, button(ctx.openOutputs.has('foh') ? 'Close' : 'Open', () => ctx.openOutput('foh').then(() => show('displays')))),
      ]),
      group('Stage display', [
        row('Screen', 'Clock, timer, alerts and the words now and next, for the people up front.', select(opts, settings.stageMonitor ?? '', (v) => { settings.stageMonitor = v; saveSettings(); })),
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
      const state = el('span', null, ctx.outputs.live.running && d.on ? '' : problem || 'Ready.');
      state.dataset.destination = d.id;
      const on = sw(d.on, (v) => { d.on = v; saveSettings(); });
      on.disabled = locked;
      on.setAttribute('aria-label', `Stream to ${d.name}`);
      const top = el('div', 'srow', [el('div', 'lbl', [el('b', null, 'Stream here'), state]), on]);
      const remove = button('Remove', () => { settings.destinations = list.filter((x) => x !== d); saveSettings(); show('streaming'); }, 'btn danger');
      remove.disabled = locked;
      return group(d.name, [
        top,
        row('Name', null, field(d.name, (v) => { d.name = v || PLATFORMS[d.platform].name; })),
        row('Server', null, field(d.server, (v) => { d.server = v; }, { placeholder: 'rtmp://, rtmps:// or srt://' })),
        row('Stream key', d.server.trim().toLowerCase().startsWith('srt://') ? 'Not needed for SRT.' : 'Kept on this PC only.',
          el('div', 'ctl', [field(d.key, (v) => { d.key = v; }, { type: 'password', placeholder: 'Paste from YouTube Studio, Facebook or your provider' }), remove])),
      ]);
    });
    const add = button('Add Destination', () => popMenu(add, Object.entries(PLATFORMS).map(([id, p]) => ({
      label: id === 'custom' ? 'Custom server (RTMP, RTMPS or SRT)' : p.name,
      action: () => { list.push(newDestination(id)); saveSettings(); show('streaming'); },
    }))), list.length ? 'btn' : 'btn prominent');
    add.disabled = locked;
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
        row(list.length ? 'Stream to more than one place at once' : 'Nowhere to stream to yet',
          'Each place gets the same picture and sound. If one drops, it reconnects by itself and the others carry on.', add),
      ], locked ? 'End the stream to change these.' : null),
      ...places,
      group('Encoder', [
        row('FFmpeg', 'Sends the stream. Leave empty to use the copy that came with AetherCast.', el('div', 'ctl', [ff, check])),
        status,
      ]),
    ];
  },

  recording() {
    const locked = ctx.outputs.rec.running;
    const format = select(Object.entries(RECORD_FORMATS).map(([id, f]) => [id, f.name]), settings.recordFormat || 'mp4', (v) => { settings.recordFormat = v; saveSettings(); show('recording'); });
    format.disabled = locked;
    const about = {
      mp4: 'Plays everywhere. Older versions of WebView2 save WebM instead.',
      hevc: 'About half the size of MP4 for the same picture. Some older players can’t open it.',
      prores: 'Easy to edit in Premiere, Resolve and Final Cut. Very large: about 60 GB an hour at 1080p.',
    };
    return [
      group('Format', [row('Recording format', about[settings.recordFormat] || about.mp4, format)],
        locked ? 'Stop the recording to change this.' : 'The picture size and frame rate are in Video Quality.'),
      group('Folder', [
        row('Recordings', settings.recordFolder || 'Videos › AetherCast', el('div', 'ctl', [
          button('Change…', async () => {
            const folder = await invoke('pick_folder', { title: 'Choose where recordings are saved' });
            if (folder) { settings.recordFolder = folder; saveSettings(); show('recording'); }
          }),
          settings.recordFolder ? button('Use Videos', () => { settings.recordFolder = ''; saveSettings(); show('recording'); }, 'btn plain') : null,
          button('Show Folder', () => invoke('open_recordings_folder', { folder: settings.recordFolder || null }).catch((e) => toast(String(e), true))),
        ])),
      ], 'Recordings are Program with Main’s sound.'),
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
        row('Church name', 'Shown by More › Show Logo on the Presentation page.', logoText),
        row('Logo picture', pres.logo.image ? 'Used instead of the name.' : null, el('div', 'ctl', [logoPick, pres.logo.image ? button('Remove', () => { pres.logo.image = null; pushPres(); show('themes'); }, 'btn plain') : null])),
      ]),
      signatureThemes(),
      group('Normal look', rows, 'An item can have its own background and words: open it with Edit on the Presentation page.'),
      group('Songs', [
        row('Lines per slide', 'Long verses are split evenly.', select([[2, '2'], [3, '3'], [4, '4'], [5, '5'], [6, '6']], settings.lines, (v) => { settings.lines = Number(v); saveSettings(); refreshSlides(); })),
      ]),
    ];
  },

  library() {
    const statusLine = el('span', null, syncStatus() || (libraryFolder() ? `Shared in ${libraryFolder()}` : 'Only on this PC.'));
    onSyncStatus((t) => { statusLine.textContent = t; });
    return [
      group('Shared song library', [
        row('Library folder', libraryFolder() || 'Choose a folder that OneDrive, Dropbox or a network share keeps in step. The Mac app reads the same file.',
          el('div', 'ctl', [
            button(libraryFolder() ? 'Change…' : 'Choose…', async () => { if (await chooseLibraryFolder()) toast('Song library is now shared'); show('library'); }),
            libraryFolder() ? button('Sync Now', syncNow) : null,
            libraryFolder() ? button('Stop Sharing', () => { stopSharing(); show('library'); }, 'btn danger') : null,
          ])),
        el('div', 'srow', [el('div', 'lbl', el('span', null, statusLine))]),
      ]),
      group('Files', [
        el('div', 'srow', [el('div', 'ctl', [
          button('Open Service File…', () => openServiceFile()),
          button('Export Service File…', () => saveServiceFile()),
          button('Import Song Library…', importLibraryFile),
          button('Export Song Library…', exportLibraryFile),
        ])]),
      ], 'Service and library files open in AetherCast on Mac and Windows.'),
      group('Songs from other software', [
        row('Song files', 'OpenLyrics (OpenLP and others), SongSelect .usr and .txt, or plain text.', button('Import Songs…', importSongFiles)),
        row('EasyWorship 6 or 7', 'Copies its whole song library.', button('Import from EasyWorship…', importEasyWorship)),
      ], 'Songs already in your library aren’t doubled.'),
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
    status.textContent = 'Talking to Planning Center…';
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
      return planning.types.length ? '' : 'Planning Center has no service types yet.';
    }));
    connect.disabled = !planningReady();
    const list = [field('planningId', 'Application ID', 'text'), field('planningSecret', 'Secret', 'password')];
    const type = planning.types?.length && select([['', 'Choose…'], ...planning.types.map((t) => [t.id, t.name])], planning.type, (v) => {
      Object.assign(planning, { type: v, plan: '', plans: [] });
      if (v) run(async () => { planning.plans = await plansFor(v); return planning.plans.length ? '' : 'No upcoming plans here.'; });
      else draw();
    });
    list.push(row('Service type', planningReady() ? null : 'Paste both parts of the token first.', el('div', 'ctl', [type, connect])));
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
  return group('Planning Center', [rows, status], 'Create a personal access token in Planning Center (api.planningcenteronline.com › Personal Access Tokens) and paste both parts here. Songs use your library’s copy when it has one, otherwise the plan’s lyrics.');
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
    count.textContent = `${n} song${n === 1 ? '' : 's'} in these dates`;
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
  return group('Song use for CCLI', [
    row('Record songs as they go live', null, sw(settings.songUse !== false, (v) => { settings.songUse = v; saveSettings(); })),
    report,
  ], 'A song counts once per day, when it first goes live. Export a report for your CCLI copy reporting.');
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
    if (!onlineBibles.length) list.append(el('p', 'hint', 'This key can’t read any Bibles yet. Choose some at api.bible.'));
  };
  renderOnline();
  return group('More Bibles', [
    ...addedBibles().map((b) => row(`${b.code}  ${b.name}`, b.kind === 'online' ? 'Online, from API.Bible' : 'Imported file',
      button('Remove', () => attempt(async () => { await invoke('bible_remove', { code: b.code }); await changed(); }), 'btn danger'))),
    row('Import a Bible file', 'Zefania XML or OSIS', button('Import Bible…', () => attempt(() => importBible(changed)))),
    row('API.Bible key', 'Free for churches at api.bible', el('div', 'ctl', [key, button('Show Bibles', () => attempt(async () => {
      settings.apiBibleKey = key.value.trim();
      saveSettings();
      if (!settings.apiBibleKey) throw new Error('Paste your API.Bible key first.');
      onlineBibles = await invoke('bible_online_list', { key: settings.apiBibleKey });
      renderOnline();
    }))])),
    list,
  ], 'Only add Bibles your church owns or is licensed to use. NIV, ESV, NKJV and other copyrighted versions need permission from their publishers; API.Bible shows only those your key is licensed for. Online chapters are fetched when you open them and aren’t kept, except verses you add to a service.');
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
  if (undo) undo.title = 'Put the themes back as they were';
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
  return group('Signature themes', [top, grid], 'Each one is drawn by AetherCast, with its own font and layout. Nothing changes until you press a Use button. Slides already on screen change straight away.');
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
  main.insertBefore(el('p', 'sum', SUMMARY[id]), remote);
  for (const p of parts) main.insertBefore(p, remote);
}

/** Called every frame while Settings › Service Check is showing. */
export function tickSettings(level) {
  for (const s of document.querySelectorAll('[data-destination]')) {
    const text = streamStateText(ctx.outputs.states.get(s.dataset.destination));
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
