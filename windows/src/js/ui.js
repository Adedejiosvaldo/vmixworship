// Small shared UI pieces: pop-up menus, a choice dialog and toasts.

const el = (tag, cls, text) => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text != null) e.textContent = text;
  return e;
};

export function closeMenus() {
  document.querySelectorAll('.pop-menu').forEach((m) => {
    m._off?.();
    m.remove();
  });
}

/**
 * Shows a menu under `anchor`. items: [{ label, action, disabled?, hint? } | '-' | { heading }]
 */
export function popMenu(anchor, items) {
  closeMenus();
  const menu = el('div', 'pop-menu');
  menu.setAttribute('role', 'menu');
  const r = anchor.getBoundingClientRect();
  menu.style.left = `${Math.max(8, Math.min(r.left, innerWidth - 260))}px`;
  menu.style.top = `${Math.min(r.bottom + 4, innerHeight - 40)}px`;
  for (const item of items) {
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
    b.append(el('span', null, item.label));
    if (item.hint) b.append(el('span', 'pm-hint', item.hint));
    b.disabled = Boolean(item.disabled);
    b.addEventListener('click', () => {
      closeMenus();
      item.action();
    });
    menu.append(b);
  }
  document.body.append(menu);
  // Keep the menu on screen.
  const mr = menu.getBoundingClientRect();
  if (mr.bottom > innerHeight - 8) menu.style.top = `${Math.max(8, r.top - mr.height - 4)}px`;
  const onAway = (e) => {
    if (!menu.contains(e.target)) closeMenus();
  };
  const onKey = (e) => {
    if (e.key === 'Escape') closeMenus();
  };
  setTimeout(() => {
    addEventListener('pointerdown', onAway);
    addEventListener('keydown', onKey);
  }, 0);
  menu._off = () => {
    removeEventListener('pointerdown', onAway);
    removeEventListener('keydown', onKey);
  };
  menu.querySelector('button:not(:disabled)')?.focus();
  return menu;
}

/**
 * Asks a question with several buttons. Resolves to the chosen value (or null on Esc).
 * buttons: [{ label, value, primary? }]
 */
export function choose({ title, message, buttons }) {
  return new Promise((resolve) => {
    const dlg = el('dialog', 'dlg');
    const form = el('form');
    form.method = 'dialog';
    form.append(el('h2', null, title));
    if (message) form.append(el('p', 'dlg-msg', message));
    const foot = el('div', 'dlg-foot');
    foot.append(el('span', 'spacer'));
    for (const b of buttons) {
      const btn = el('button', b.primary ? 'primary' : 'ghost', b.label);
      btn.value = b.value;
      foot.append(btn);
    }
    form.append(foot);
    dlg.append(form);
    document.body.append(dlg);
    dlg.addEventListener('close', () => {
      resolve(dlg.returnValue && dlg.returnValue !== 'cancel' ? dlg.returnValue : null);
      dlg.remove();
    });
    dlg.showModal();
  });
}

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
