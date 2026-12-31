// Runs inside a page opened as an input (clips.rs), before the page's own scripts. It can only do
// two things: fill the window with the page's video, and ask to come off the projector.
(() => {
  if (window.top !== window || window.__aethercast) return;
  const sheet = new CSSStyleSheet();
  sheet.replaceSync(`
    html.ac-full, html.ac-full body { overflow: hidden !important; background: #000 !important; }
    html.ac-full * { cursor: none !important; }
    html.ac-full body :not(.ac-up):not(.ac-pick):not(.ac-pick *) { visibility: hidden !important; }
    html.ac-full .ac-up { transform: none !important; filter: none !important; contain: none !important; perspective: none !important; clip-path: none !important; overflow: visible !important; opacity: 1 !important; }
    html.ac-full .ac-pick { position: fixed !important; inset: 0 !important; width: 100vw !important; height: 100vh !important; max-width: none !important; max-height: none !important; margin: 0 !important; transform: none !important; border: 0 !important; border-radius: 0 !important; z-index: 2147483647 !important; background: #000 !important; object-fit: contain !important; }
    html.ac-full .ac-pick video { left: 0 !important; top: 0 !important; width: 100% !important; height: 100% !important; object-fit: contain !important; }
  `);
  const area = (e) => { const r = e.getBoundingClientRect(); return r.width * r.height; };
  const biggest = (sel) => [...document.querySelectorAll(sel)].filter((e) => area(e) > 20000).sort((a, b) => area(b) - area(a))[0];
  const video = () => document.querySelector('.ac-pick video, video.ac-pick') || biggest('video') || document.querySelector('video');
  let full = false;
  let hushed = false;
  let timer;

  const clear = () => document.querySelectorAll('.ac-pick, .ac-up').forEach((e) => e.classList.remove('ac-pick', 'ac-up'));
  function fill() {
    if (document.querySelector('.ac-pick')) return;
    const found = biggest('video') || biggest('iframe');
    // YouTube's own player, so captions and Skip Ad stay with the picture.
    const pick = found?.closest('#movie_player') || found;
    if (!pick) return; // no video: the page shows as it is
    clear();
    pick.classList.add('ac-pick');
    for (let e = pick.parentElement; e && e !== document.body; e = e.parentElement) e.classList.add('ac-up');
    document.documentElement.classList.add('ac-full');
  }

  const api = {
    full(on) {
      full = on;
      clearInterval(timer);
      if (!document.adoptedStyleSheets.includes(sheet)) document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet];
      if (on) {
        fill();
        timer = setInterval(fill, 1000); // pages swap their player for ads, or load it late
      } else {
        document.documentElement.classList.remove('ac-full');
        clear();
      }
    },
    play(on) {
      const v = video();
      if (!v) return;
      if (on) v.play().catch(() => {});
      else v.pause();
    },
    // "Only what we muted": taking a page off never turns on sound the page had off itself.
    mute(on, ours) {
      if (!on && ours && !hushed) return;
      hushed = on;
      for (const v of document.querySelectorAll('video, audio')) v.muted = on;
    },
  };
  Object.defineProperty(window, '__aethercast', { value: Object.freeze(api) });

  addEventListener('keydown', (e) => {
    const off = e.key === 'Escape' || (e.ctrlKey && e.shiftKey && e.key.toLowerCase() === 'p');
    if (!full || !off) return;
    e.preventDefault();
    e.stopImmediatePropagation();
    location.href = 'https://aethercast.invalid/off'; // never loaded: clips.rs takes it as "off"
  }, true);
})();
