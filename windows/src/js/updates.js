// Looks for a newer AetherCast on GitHub once a day (the Mac's Updates.swift). It only
// tells the operator and opens the download: nothing installs by itself, and nothing is
// said during a service.
import { appVersion, invoke, isNative } from './bridge.js';
import { saveSettings, settings } from './store.js';

const DAY = 24 * 3600 * 1000;
export const updates = { state: 'idle', release: null, problem: '' }; // idle | checking | newest | available | failed

/** 1.10.0 is newer than 1.9.2. */
export function isNewer(candidate, current) {
  const parts = (v) => String(v).split('-')[0].split('.').map((x) => parseInt(x, 10) || 0);
  const a = parts(candidate);
  const b = parts(current);
  for (let i = 0; i < Math.max(a.length, b.length); i++) if ((a[i] || 0) !== (b[i] || 0)) return (a[i] || 0) > (b[i] || 0);
  // 1.3.0 follows its own test versions, such as 1.3.0-staging.12.
  return String(current).includes('-') && !String(candidate).includes('-');
}

/** GitHub's answer as { version, url }, preferring the setup program. Null for drafts and test versions. */
export function parseRelease(json) {
  if (!json?.tag_name || !json.html_url || json.draft || json.prerelease) return null;
  const files = (json.assets || []).filter((a) => a.browser_download_url && /\.(exe|msi)$/i.test(a.name || ''));
  const file = files.find((a) => /setup\.exe$/i.test(a.name)) || files.find((a) => /\.exe$/i.test(a.name)) || files[0];
  return { version: json.tag_name.replace(/^v/, ''), url: file?.browser_download_url || json.html_url };
}

export async function checkForUpdate() {
  Object.assign(updates, { state: 'checking', problem: '' });
  try {
    const release = parseRelease(await invoke('update_latest'));
    settings.updateChecked = Date.now();
    saveSettings();
    const newer = release && isNewer(release.version, await appVersion());
    Object.assign(updates, newer ? { state: 'available', release } : { state: 'newest', release: null });
  } catch (e) {
    Object.assign(updates, { state: 'failed', problem: String(e.message || e) });
  }
  return updates;
}

export const openDownload = () => invoke('update_open', { url: updates.release.url });

/** Whether a check is due: automatic checks on, nothing live, and none in the last day. */
export const isDue = (now, last, automatic, live) => automatic && !live && !(last && now - last < DAY && now >= last);

/** Every minute: checks once a day, and says so once nothing is live. */
export function startUpdateChecks({ isLive, say }) {
  if (!isNative) return;
  let told = '';
  setInterval(async () => {
    if (isDue(Date.now(), settings.updateChecked, settings.updateAuto !== false, isLive())) await checkForUpdate();
    if (updates.state === 'available' && told !== updates.release.version && !isLive()) {
      told = updates.release.version;
      say(`AetherCast ${told} is available. Settings › General › Updates.`);
    }
  }, 60000);
}
