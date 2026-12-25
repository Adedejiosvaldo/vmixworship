// Every font on this PC, after the ones that suit slides best.
import { invoke } from './bridge.js';
import { FONTS } from './render.js';
import { el } from './ui.js';

let families;
const allFonts = () => (families ??= invoke('font_families').catch(() => []));

/** A font menu. A font that isn't on this PC stays chosen, and says so. */
export function fontSelect(value, onChange) {
  const s = el('select', 'font-select');
  const picks = el('optgroup');
  picks.label = 'Good for slides';
  picks.append(...FONTS.map((f) => new Option(f.name, f.id)));
  const rest = el('optgroup');
  rest.label = 'All fonts';
  s.append(picks, rest);
  const own = value && !FONTS.some((f) => f.id === value) ? new Option(value, value) : null;
  if (own) rest.append(own);
  s.value = value || '';
  s.addEventListener('change', () => onChange(s.value));
  allFonts().then((names) => {
    if (own && names.length && !names.includes(value)) own.textContent = `${value} (not on this PC)`;
    rest.append(...names.filter((n) => n !== value && !FONTS.some((f) => f.id === n)).map((n) => new Option(n, n)));
    if (!rest.childElementCount) rest.remove();
  });
  return s;
}
