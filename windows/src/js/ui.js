// Shared UI pieces: element builder, icons, pop-up menus (with ticks and
// submenus, like the Mac's), sheets, confirmations and toasts.

/** el('div', 'cls', 'text') or el('div', 'cls', [child, 'text', …]) */
export function el(tag, cls, content) {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (Array.isArray(content)) e.append(...content.filter((c) => c != null && c !== false));
  else if (content instanceof Node) e.append(content);
  else if (content != null) e.textContent = content;
  return e;
}

// ------------------------------------------------------------------ icons (SF Symbol stand-ins)

const P = {
  chevDown: '<path d="M3 6l5 5 5-5"/>',
  chevUp: '<path d="M3 10l5-5 5 5"/>',
  chevLeft: '<path d="M10 3L5 8l5 5"/>',
  chevRight: '<path d="M6 3l5 5-5 5"/>',
  play: '<path d="M4.5 2.8v10.4L13 8z" fill="currentColor" stroke="none"/>',
  pause: '<path d="M4.5 3h2.4v10H4.5zM9.1 3h2.4v10H9.1z" fill="currentColor" stroke="none"/>',
  playPause: '<path d="M2 3.5v9L7.5 8z" fill="currentColor" stroke="none"/><path d="M9.5 3.5h1.8v9H9.5zM12.6 3.5h1.8v9h-1.8z" fill="currentColor" stroke="none"/>',
  plus: '<path d="M8 3v10M3 8h10"/>',
  plusCircle: '<circle cx="8" cy="8" r="6"/><path d="M8 5.2v5.6M5.2 8h5.6"/>',
  x: '<path d="M4 4l8 8M12 4l-8 8"/>',
  gear: '<path d="M12.8 6.7L14.8 6.8L14.8 9.2L12.8 9.3L12.3 10.5L13.7 12.0L12.0 13.7L10.5 12.3L9.3 12.8L9.2 14.8L6.8 14.8L6.7 12.8L5.5 12.3L4.0 13.7L2.3 12.0L3.7 10.5L3.2 9.3L1.2 9.2L1.2 6.8L3.2 6.7L3.7 5.5L2.3 4.0L4.0 2.3L5.5 3.7L6.7 3.2L6.8 1.2L9.2 1.2L9.3 3.2L10.5 3.7L12.0 2.3L13.7 4.0L12.3 5.5zM8 5.7a2.3 2.3 0 100 4.6 2.3 2.3 0 000-4.6z" fill="currentColor" fill-rule="evenodd" stroke="none"/>',
  pip: '<rect x="1.8" y="3" width="12.4" height="10" rx="1.5"/><rect x="8.3" y="7.6" width="4.4" height="3.6" rx=".6" fill="currentColor" stroke="none"/>',
  speaker: '<path d="M2.5 6h2.5l3.5-3v10l-3.5-3H2.5z"/><path d="M11 5.5a3.5 3.5 0 010 5M12.8 3.6a6 6 0 010 8.8"/>',
  speakerOff: '<path d="M2.5 6h2.5l3.5-3v10l-3.5-3H2.5z"/><path d="M11 6l3.5 4M14.5 6L11 10"/>',
  book: '<path d="M8 4.2C6.6 3.2 4.6 2.8 2 3v9.4c2.6-.2 4.6.2 6 1.2 1.4-1 3.4-1.4 6-1.2V3c-2.6-.2-4.6.2-6 1.2zM8 4.2v9.4"/>',
  music: '<path d="M6 12.2V3.6l7-1.4v8.6"/><circle cx="4.4" cy="12.2" r="1.7"/><circle cx="11.4" cy="10.8" r="1.7"/>',
  text: '<path d="M3 3.5h10M8 3.5v9.5M5.5 13h5"/>',
  slides: '<rect x="1.8" y="3" width="12.4" height="8.4" rx="1.2"/><path d="M8 11.4V14M5.5 14h5"/>',
  sermon: '<rect x="3" y="1.8" width="10" height="12.4" rx="1.2"/><path d="M5.5 5h5M5.5 7.6h5M5.5 10.2h3"/>',
  video: '<rect x="1.6" y="3.6" width="9" height="8.8" rx="1.4"/><path d="M10.6 7l3.8-2.2v6.4L10.6 9z"/>',
  timer: '<circle cx="8" cy="9" r="5.2"/><path d="M8 9V6.2M6.4 1.8h3.2"/>',
  photo: '<rect x="1.8" y="2.8" width="12.4" height="10.4" rx="1.4"/><circle cx="5.6" cy="6.3" r="1.2"/><path d="M2.4 12l3.8-3.6 2.6 2.3 2.2-1.9 3 3"/>',
  search: '<circle cx="7" cy="7" r="4.4"/><path d="M10.3 10.3l3.6 3.6"/>',
  xCircle: '<circle cx="8" cy="8" r="6" fill="currentColor" stroke="none" opacity=".55"/><path d="M5.8 5.8l4.4 4.4M10.2 5.8l-4.4 4.4" stroke="var(--canvas)"/>',
  camera: '<path d="M2 5.2h2.6L5.8 3.6h4.4l1.2 1.6H14v7.6H2z"/><circle cx="8" cy="8.8" r="2.4"/>',
  record: '<circle cx="8" cy="8" r="4.6" fill="currentColor" stroke="none"/>',
  monitor: '<rect x="1.6" y="2.6" width="12.8" height="8.6" rx="1.2"/><path d="M5.6 14h4.8M8 11.2V14"/>',
  live: '<circle cx="8" cy="8" r="1.9" fill="currentColor" stroke="none"/><path d="M5 5a4.2 4.2 0 000 6M11 5a4.2 4.2 0 010 6M3 3a7 7 0 000 10M13 3a7 7 0 010 10"/>',
  eye: '<path d="M1.5 8S4 3.5 8 3.5 14.5 8 14.5 8 12 12.5 8 12.5 1.5 8 1.5 8z"/><circle cx="8" cy="8" r="2"/>',
  edit: '<path d="M10.8 2.6l2.6 2.6-7.6 7.6-3.2.6.6-3.2z"/>',
  ellipsis: '<circle cx="3.5" cy="8" r="1.1" fill="currentColor" stroke="none"/><circle cx="8" cy="8" r="1.1" fill="currentColor" stroke="none"/><circle cx="12.5" cy="8" r="1.1" fill="currentColor" stroke="none"/>',
  check: '<path d="M3 8.5l3.2 3.2L13 5"/>',
  checkCircle: '<circle cx="8" cy="8" r="6.2"/><path d="M5.2 8.2l2 2 3.8-4"/>',
  warn: '<path d="M8 2l6.4 11.2H1.6z"/><path d="M8 6.4v3.2M8 11.4v.2"/>',
  circle: '<circle cx="8" cy="8" r="6.2"/>',
  sliders: '<path d="M2.5 4.5h11M2.5 8h11M2.5 11.5h11"/><circle cx="5.5" cy="4.5" r="1.4" fill="var(--panel)"/><circle cx="10.5" cy="8" r="1.4" fill="var(--panel)"/><circle cx="7" cy="11.5" r="1.4" fill="var(--panel)"/>',
  wave: '<path d="M2 8h1.5M4.5 5v6M7 3v10M9.5 5.5v5M12 6.8v2.4M14 8h.5"/>',
  hd: '<rect x="1.6" y="3.2" width="12.8" height="9.6" rx="1.4"/><path d="M4.4 6v4M4.4 8h2.4M6.8 6v4M9.2 6v4h1.2a2 2 0 000-4z"/>',
  network: '<circle cx="8" cy="3.4" r="1.6"/><circle cx="3.4" cy="12.4" r="1.6"/><circle cx="12.6" cy="12.4" r="1.6"/><path d="M7.2 4.8l-3 6.2M8.8 4.8l3 6.2M5 12.4h6"/>',
  phone: '<rect x="4.4" y="1.6" width="7.2" height="12.8" rx="1.6"/><path d="M7.2 12.4h1.6"/>',
  palette: '<path d="M8 1.8a6.2 6.2 0 100 12.4c1 0 1.4-.6 1.4-1.3 0-1.2-1.2-1.4-.4-2.4.6-.8 2.2-.3 3.4-.8 1.2-.5 1.8-1.6 1.8-2.6C14.2 4.2 11.4 1.8 8 1.8z"/><circle cx="5" cy="7" r=".9" fill="currentColor" stroke="none"/><circle cx="7.6" cy="4.8" r=".9" fill="currentColor" stroke="none"/><circle cx="10.6" cy="5.6" r=".9" fill="currentColor" stroke="none"/>',
  folder: '<path d="M1.8 4.2v8.4h12.4V5.6H7.6L6.2 4.2z"/>',
  stream: '<circle cx="8" cy="8" r="1.6" fill="currentColor" stroke="none"/><path d="M5.2 5.2a4 4 0 000 5.6M10.8 5.2a4 4 0 010 5.6"/>',
  list: '<path d="M5.5 4h8M5.5 8h8M5.5 12h8"/><circle cx="2.6" cy="4" r=".8" fill="currentColor" stroke="none"/><circle cx="2.6" cy="8" r=".8" fill="currentColor" stroke="none"/><circle cx="2.6" cy="12" r=".8" fill="currentColor" stroke="none"/>',
  keyboard: '<rect x="1.4" y="4" width="13.2" height="8.4" rx="1.2"/><path d="M4 6.6h.2M6.6 6.6h.2M9.2 6.6h.2M11.8 6.6h.2M4.8 9.6h6.4"/>',
  stethoscope: '<path d="M4 2v4a3 3 0 006 0V2M7 9v1.5a3 3 0 006 0V9"/><circle cx="13" cy="7.8" r="1.2"/>',
  sun: '<circle cx="8" cy="8" r="2.8"/><path d="M8 1.5v1.6M8 12.9v1.6M1.5 8h1.6M12.9 8h1.6M3.4 3.4l1.1 1.1M11.5 11.5l1.1 1.1M3.4 12.6l1.1-1.1M11.5 4.5l1.1-1.1"/>',
  rect: '<rect x="2" y="3" width="12" height="10" rx="1.4" fill="currentColor" stroke="none"/>',
  arrowBack: '<path d="M6 4L2.5 7.5 6 11M2.8 7.5H10a3.5 3.5 0 010 7H8"/>',
  grid: '<rect x="2" y="2" width="5" height="5" rx="1"/><rect x="9" y="2" width="5" height="5" rx="1"/><rect x="2" y="9" width="5" height="5" rx="1"/><rect x="9" y="9" width="5" height="5" rx="1"/>',
  trash: '<path d="M2.8 4.2h10.4M6.2 4.2V2.6h3.6v1.6M4.2 4.2l.7 9.4h6.2l.7-9.4"/>',
  copy: '<rect x="5" y="5" width="8.6" height="8.6" rx="1.2"/><path d="M11 5V3.4A1 1 0 0010 2.4H3.4a1 1 0 00-1 1V10a1 1 0 001 1H5"/>',
  arrowUp: '<path d="M8 13V3M4 7l4-4 4 4"/>',
  arrowDown: '<path d="M8 3v10M4 9l4 4 4-4"/>',
  lowerThird: '<rect x="1.8" y="2.6" width="12.4" height="10.8" rx="1.4"/><rect x="3.4" y="9.2" width="7" height="2.4" rx=".5" fill="currentColor" stroke="none"/>',
};

export function icon(name, cls = '') {
  const t = document.createElement('template');
  t.innerHTML = `<svg class="ic ${cls}" viewBox="0 0 16 16" aria-hidden="true">${P[name] || P.circle}</svg>`;
  return t.content.firstChild;
}

// ------------------------------------------------------------------ menus

export function closeMenus(level = 0) {
  [...document.querySelectorAll('.pop-menu')].reverse().forEach((m) => {
    if (Number(m.dataset.level || 0) < level) return;
    m._off?.();
    const inside = m.contains(document.activeElement);
    m.remove();
    if (inside) m._from?.focus({ preventScroll: true });
  });
}

/**
 * Show a menu under `anchor` (an element, or { x, y } for a context menu).
 * items: [{ label, action, disabled?, hint?, checked?, danger?, sub: items } | '-' | { heading }]
 */
export function popMenu(anchor, items, level = 0) {
  // Opened from the keyboard? Then the keyboard goes into the menu, and back again when it closes.
  // (A mouse click lets go of its button first, see app.js.)
  const focused = document.activeElement;
  const byKey = anchor instanceof Element ? focused === anchor : focused?.matches('[data-k]:focus-visible');
  closeMenus(level);
  const menu = el('div', 'pop-menu');
  if (byKey) menu._from = focused;
  menu.dataset.level = String(level);
  menu.setAttribute('role', 'menu');
  const r = anchor instanceof Element ? anchor.getBoundingClientRect() : { left: anchor.x, right: anchor.x, top: anchor.y, bottom: anchor.y };
  for (const item of items) {
    if (!item) continue;
    if (item === '-') {
      menu.append(el('div', 'pm-sep'));
      continue;
    }
    if (item.heading) {
      menu.append(el('div', 'pm-head', item.heading));
      continue;
    }
    const b = el('button', 'pm-item');
    b.setAttribute('role', 'menuitem');
    if (item.checked) b.classList.add('checked');
    if (item.danger) b.classList.add('danger');
    if (item.sub) b.classList.add('sub');
    b.append(el('span', null, item.label));
    if (item.hint) b.append(el('span', 'pm-hint', item.hint));
    b.disabled = Boolean(item.disabled);
    if (item.sub) {
      const open = () => popMenu(b, item.sub, level + 1);
      b.addEventListener('mouseenter', open);
      b.addEventListener('click', open);
    } else {
      b.addEventListener('mouseenter', () => closeMenus(level + 1));
      b.addEventListener('click', () => {
        closeMenus();
        item.action?.();
      });
    }
    menu.append(b);
  }
  menu.addEventListener('keydown', (e) => {
    const all = [...menu.querySelectorAll('.pm-item:not(:disabled)')];
    const at = all.indexOf(document.activeElement);
    const to = { ArrowDown: all[(at + 1) % all.length], ArrowUp: all.at(at < 1 ? -1 : at - 1), Home: all[0], End: all.at(-1) }[e.key];
    if (to) to.focus();
    else if (e.key === 'ArrowRight' && all[at]?.classList.contains('sub')) all[at].click();
    else if (e.key === 'ArrowLeft' && level > 0) closeMenus(level);
    else if (e.key === 'Tab') closeMenus();
    else return;
    e.preventDefault();
  });
  document.body.append(menu);
  const mr = menu.getBoundingClientRect();
  let left = level > 0 ? r.right + 2 : r.left;
  let top = level > 0 ? r.top - 5 : r.bottom + 4;
  if (left + mr.width > innerWidth - 8) left = level > 0 ? r.left - mr.width - 2 : innerWidth - mr.width - 8;
  if (top + mr.height > innerHeight - 8) top = Math.max(8, (level > 0 ? r.bottom : r.top) - mr.height - 4);
  menu.style.left = `${Math.max(8, left)}px`;
  menu.style.top = `${Math.max(8, top)}px`;
  if (level === 0) {
    const onAway = (e) => {
      if (!e.target.closest?.('.pop-menu')) closeMenus();
    };
    const onKey = (e) => {
      if (e.key === 'Escape') {
        e.stopPropagation();
        closeMenus();
      }
    };
    setTimeout(() => {
      addEventListener('pointerdown', onAway, true);
      addEventListener('keydown', onKey, true);
    }, 0);
    menu._off = () => {
      removeEventListener('pointerdown', onAway, true);
      removeEventListener('keydown', onKey, true);
    };
  }
  if (byKey) menu.querySelector('.pm-item:not(:disabled)')?.focus();
  return menu;
}

/**
 * Call just before redrawing `box`: the control being used from the keyboard gets the focus back.
 * Only when it can be recognised for certain, so the next key never lands on a different button.
 */
export function holdFocus(box) {
  const was = document.activeElement;
  if (!box?.contains(was) || !was.matches('button, [tabindex]')) return;
  const nameOf = (e) => e.dataset.k || e.id || e.textContent.trim() || e.title;
  const name = nameOf(was);
  queueMicrotask(() => {
    if (document.activeElement && document.activeElement !== document.body) return;
    const found = [...box.querySelectorAll('button, [tabindex]')].filter((e) => nameOf(e) === name);
    if (name && found.length === 1) found[0].focus({ preventScroll: true });
  });
}

// ------------------------------------------------------------------ sheets

let openSheets = 0;
export const sheetOpen = () => openSheets > 0;

/**
 * A modal sheet. body: Node. buttons: [{ label, value, kind: 'prominent'|'danger'|'plain', left? }]
 * Resolves with the chosen value (null for Cancel / Esc / click outside).
 * onOpen(sheetEl, close) lets callers wire extra controls.
 */
export function sheet({ title, message, body, buttons = [{ label: 'OK', value: 'ok', kind: 'prominent' }], cls = '', width, onOpen, cancelValue = null }) {
  return new Promise((resolve) => {
    const back = el('div', 'sheet-back');
    const box = el('div', `sheet ${cls}`);
    box.setAttribute('role', 'dialog');
    box.setAttribute('aria-modal', 'true');
    if (title) box.setAttribute('aria-label', title);
    const from = document.activeElement;
    if (width) box.style.width = `${width}px`;
    if (title || message) {
      const head = el('header');
      if (title) head.append(el('h2', null, title));
      if (message) head.append(el('p', null, message));
      box.append(head);
    }
    if (body) box.append(el('div', 'body', body));
    const foot = el('footer');
    const left = buttons.filter((b) => b.left);
    const right = buttons.filter((b) => !b.left);
    let done = false;
    const close = (value) => {
      if (done) return;
      done = true;
      openSheets--;
      removeEventListener('keydown', onKey, true);
      back.remove();
      if (from?.isConnected && from !== document.body) from.focus({ preventScroll: true });
      resolve(value);
    };
    const mk = (b) => {
      const btn = el('button', `btn ${b.kind || ''}`, b.label);
      btn.type = 'button';
      btn.addEventListener('click', () => close(typeof b.value === 'function' ? b.value() : b.value));
      if (b.disabled) btn.disabled = true;
      if (b.id) btn.dataset.id = b.id;
      return btn;
    };
    left.forEach((b) => foot.append(mk(b)));
    foot.append(el('span', 'sp'));
    right.forEach((b) => foot.append(mk(b)));
    if (buttons.length) box.append(foot);
    back.append(box);
    const onKey = (e) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        close(cancelValue);
      } else if (e.key === 'Enter' && !e.shiftKey && e.target.tagName !== 'TEXTAREA' && !e.target.dataset?.enter && !e.target.closest('.pop-menu')) {
        const def = buttons.find((b) => b.kind === 'prominent' && !b.disabled);
        if (def && !e.target.closest('button')) {
          e.preventDefault();
          close(typeof def.value === 'function' ? def.value() : def.value);
        }
      }
    };
    addEventListener('keydown', onKey, true);
    back.addEventListener('pointerdown', (e) => {
      if (e.target === back) close(cancelValue);
    });
    openSheets++;
    document.body.append(back);
    onOpen?.(box, close);
    (box.querySelector('input, textarea, select') || box.querySelector('.btn.prominent'))?.focus();
  });
}

/** Mac-style alert: "Remove X?" with a destructive button. Resolves true/false. */
export async function confirmSheet({ title, message, ok = 'OK', danger = false }) {
  const v = await sheet({
    title, message, cls: 'alert-sheet',
    buttons: [{ label: 'Cancel', value: false }, { label: ok, value: true, kind: danger ? 'danger prominent' : 'prominent' }],
  });
  return v === true;
}

/** Ask for one line of text. Resolves to the string, or null. */
export async function promptSheet({ title, message, value = '', placeholder = '', ok = 'OK', multiline = false }) {
  const input = multiline ? el('textarea', 'tf') : el('input', 'tf');
  input.value = value;
  input.placeholder = placeholder;
  input.style.width = '100%';
  if (multiline) input.rows = 4;
  const v = await sheet({
    title, message, body: input, cls: 'alert-sheet',
    buttons: [{ label: 'Cancel', value: null }, { label: ok, value: () => input.value, kind: 'prominent' }],
    onOpen: () => setTimeout(() => input.select(), 0),
  });
  return v;
}

/** Several buttons; resolves to the chosen value (or null). Kept for files.js. */
export async function choose({ title, message, buttons }) {
  const list = buttons.some((b) => b.value === 'cancel') ? buttons : [{ label: 'Cancel', value: 'cancel' }, ...buttons];
  const v = await sheet({
    title, message, cls: 'alert-sheet',
    buttons: list.map((b) => ({ label: b.label, value: b.value, kind: b.primary ? 'prominent' : b.danger ? 'danger' : '' })),
  });
  return v === 'cancel' ? null : v;
}

// ------------------------------------------------------------------ toast

let toastTimer;
export function toast(msg, isError = false) {
  const t = document.getElementById('toast');
  if (!t) return;
  t.textContent = msg;
  t.classList.toggle('err', isError);
  t.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.classList.remove('show'), isError ? 6500 : 2800);
}

/** Segmented control. options: [{ value, label }] */
export function segmented(options, value, onChange) {
  const seg = el('div', 'seg');
  const sync = (v) => {
    for (const b of seg.children) b.setAttribute('aria-pressed', String(b.dataset.value === String(v)));
  };
  for (const o of options) {
    const b = el('button', null, o.label);
    b.type = 'button';
    b.dataset.value = String(o.value);
    if (o.title) b.title = o.title;
    b.addEventListener('click', () => {
      sync(o.value);
      onChange(o.value);
    });
    seg.append(b);
  }
  sync(value);
  seg.sync = sync;
  return seg;
}

/** Drag a splitter to resize `target` along `axis` ('x'|'y'). */
export function splitter(handle, target, { axis = 'x', min, max, invert = false, onDone } = {}) {
  handle.addEventListener('pointerdown', (e) => {
    e.preventDefault();
    handle.setPointerCapture(e.pointerId);
    const start = axis === 'x' ? e.clientX : e.clientY;
    const size = axis === 'x' ? target.getBoundingClientRect().width : target.getBoundingClientRect().height;
    const move = (ev) => {
      const d = (axis === 'x' ? ev.clientX : ev.clientY) - start;
      const v = Math.max(min, Math.min(max, size + (invert ? -d : d)));
      target.style[axis === 'x' ? 'width' : 'height'] = `${v}px`;
      if (axis === 'y') target.style.flex = 'none';
    };
    const up = () => {
      handle.removeEventListener('pointermove', move);
      handle.removeEventListener('pointerup', up);
      onDone?.();
    };
    handle.addEventListener('pointermove', move);
    handle.addEventListener('pointerup', up);
  });
}
