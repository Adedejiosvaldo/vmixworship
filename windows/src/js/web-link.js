/** A usable web address, adding https:// when it was left off. Null if it isn't one (Mac WebInputLink). */
export function webLink(text) {
  const t = String(text || '').trim();
  if (!t || /\s/.test(t)) return null;
  const full = t.includes('://') ? t : `https://${t}`;
  try {
    const u = new URL(full);
    return ['http:', 'https:'].includes(u.protocol) && (u.hostname.includes('.') || u.hostname === 'localhost') ? full : null;
  } catch {
    return null;
  }
}
