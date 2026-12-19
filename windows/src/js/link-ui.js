// Settings card for the phone remote and linked desks, the top-bar status
// button and the "Following …" banner in the Present workspace.
import { invoke, isNative } from './bridge.js';
import { importServiceDoc } from './files.js';
import {
  applyServer, fetchLeadDoc, followState, forgetPaired, linkSettings, newPin, onFollowChange, onPairedChange,
  startFollowing, stopFollowing,
} from './link.js';
import { saveSettings } from './store.js';
import { toast } from './ui.js';

const $ = (id) => document.getElementById(id);
let status = { running: false };

function el(tag, cls, text) {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text != null) e.textContent = text;
  return e;
}

async function renderServer(st) {
  status = st || status;
  const l = linkSettings();
  const remote = $('lkRemote');
  const msg = $('lkStatus');
  if (status.running) {
    const urls = (status.addresses || []).map((ip) => `http://${ip}:${status.port}/?pin=${l.pin}`);
    $('lkUrls').replaceChildren(...urls.map((u) => {
      const li = el('li');
      li.append(el('code', null, u));
      return li;
    }));
    remote.hidden = !urls.length;
    msg.textContent = urls.length
      ? `On as “${status.name}”. Other desks find this one automatically.`
      : 'On, but this computer has no network address. Connect it to the church network.';
    if (urls[0]) {
      try {
        $('lkQr').innerHTML = await invoke('link_qr', { text: urls[0] });
      } catch {
        $('lkQr').textContent = '';
      }
    }
  } else {
    remote.hidden = true;
    msg.textContent = status.error || (l.enabled ? '' : 'Off. Turn it on to use a phone as a remote or to let another desk follow this one.');
  }
  syncTopButton();
}

function syncTopButton() {
  const btn = $('btnLink');
  const f = followState();
  btn.classList.toggle('on', Boolean(status.running) && !f.active);
  btn.classList.toggle('following', f.active && f.connected);
  btn.classList.toggle('warn', f.active && !f.connected);
  $('linkLabel').textContent = f.active ? 'Following' : status.running ? 'Remote on' : 'Remote';
}

function renderFollow(f) {
  const banner = $('followBanner');
  banner.hidden = !f.active;
  banner.classList.toggle('off', f.active && !f.connected);
  $('followText').textContent = f.connected
    ? `Following ${f.leadName || 'the lead desk'}: slides come from there`
    : f.error || 'Connecting to the lead desk…';
  $('lkFollowStatus').textContent = f.active
    ? (f.connected ? `Following ${f.leadName || linkSettings().leadUrl}.` : f.error)
    : '';
  $('lkFollowActions').hidden = !f.active;
  syncTopButton();
}

async function findDesks() {
  const list = $('lkPeers');
  list.replaceChildren(el('li', 'empty-list', 'Looking…'));
  try {
    const peers = isNative ? await invoke('link_discover') : [];
    list.replaceChildren();
    if (!peers.length) {
      list.append(el('li', 'empty-list', 'No other desks found. Make sure the remote is turned on there, or type its address below.'));
      return;
    }
    for (const p of peers) {
      const li = el('li');
      const main = el('div', 'li-main');
      main.append(el('div', 'li-title', p.name), el('div', 'li-sub', `${p.platform === 'macos' ? 'Mac' : p.platform === 'windows' ? 'Windows' : p.platform} · ${p.url}`));
      const pick = el('button', 'ghost sm', 'Use');
      pick.addEventListener('click', () => {
        $('lkUrl').value = p.url;
        $('lkUrl').dataset.name = p.name;
        $('lkLeadPin').focus();
      });
      li.append(main, pick);
      list.append(li);
    }
  } catch (e) {
    list.replaceChildren(el('li', 'empty-list', `Couldn't search the network: ${e}`));
  }
}

function normalizeUrl(raw) {
  let u = String(raw || '').trim();
  if (!u) return '';
  if (!/^https?:\/\//i.test(u)) u = `http://${u}`;
  if (!/:\d+(\/|$)/.test(u.replace(/^https?:\/\//, ''))) u = u.replace(/\/?$/, ':7420');
  return u.replace(/\/+$/, '');
}

export async function initLinkUi(initialStatus) {
  const l = linkSettings();
  $('lkEnabled').checked = l.enabled;
  $('lkName').value = l.name || '';
  $('lkName').placeholder = 'This computer';
  $('lkPort').value = l.port;
  $('lkPin').value = l.pin;
  $('lkUrl').value = l.leadUrl || '';
  $('lkLeadPin').value = l.leadPin || '';

  const apply = async () => {
    l.enabled = $('lkEnabled').checked;
    l.name = $('lkName').value.trim();
    l.port = Math.min(65535, Math.max(1024, Number($('lkPort').value) || 7420));
    l.pin = $('lkPin').value.trim() || l.pin;
    $('lkPin').value = l.pin;
    renderServer(await applyServer());
  };
  for (const id of ['lkEnabled', 'lkName', 'lkPort', 'lkPin']) $(id).addEventListener('change', apply);
  $('lkNewPin').addEventListener('click', () => {
    $('lkPin').value = newPin();
    apply();
  });
  const renderPaired = () => {
    const n = l.paired.length;
    $('lkPairedCount').textContent = n
      ? `${n} paired. They connect without the PIN.`
      : 'None yet. A phone pairs the first time it connects with the PIN.';
    $('lkForget').disabled = !n;
  };
  onPairedChange(renderPaired);
  renderPaired();
  $('lkForget').addEventListener('click', async () => {
    try {
      await forgetPaired();
      toast('Phones forgotten. Each needs the PIN to connect again.');
    } catch (e) {
      toast(`Couldn't forget the phones: ${e.message || e}`, true);
    }
  });
  $('lkFind').addEventListener('click', findDesks);
  $('lkFollow').addEventListener('click', () => {
    const url = normalizeUrl($('lkUrl').value);
    const pin = $('lkLeadPin').value.trim();
    if (!url || !pin) {
      toast('Enter the lead desk’s address and its PIN.', true);
      return;
    }
    $('lkUrl').value = url;
    startFollowing(url, pin, $('lkUrl').dataset.name || '');
  });
  const stop = () => stopFollowing();
  $('lkStop').addEventListener('click', stop);
  $('btnUnfollow').addEventListener('click', stop);
  $('lkCopyService').addEventListener('click', async () => {
    try {
      const doc = await fetchLeadDoc('/api/service');
      const result = await importServiceDoc(doc);
      if (result) toast(`Copied “${result.title}” from the lead desk`);
    } catch (e) {
      toast(`Couldn't copy the service: ${e.message || e}`, true);
    }
  });
  $('btnLink').addEventListener('click', () => {
    document.querySelector('[data-tab=settings]').click();
    $('linkCard').scrollIntoView({ block: 'start', behavior: 'smooth' });
  });
  onFollowChange(renderFollow);
  renderFollow(followState());
  renderServer(initialStatus);
  saveSettings();
}
