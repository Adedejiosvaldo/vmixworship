// Runs inside a page opened as an input (clips.rs), before the page's own scripts. It can only do
// two things: fill the window with the page's video, and ask to come off the projector.
(() => {
  if (window.top !== window || window.__aethercast) return;
  const sheet = new CSSStyleSheet();
  // Marks are attributes, because pages like YouTube rewrite their classes as they load.
  sheet.replaceSync(`
    html[data-ac-full], html[data-ac-full] body { overflow: hidden !important; background: #000 !important; }
    html[data-ac-full] * { cursor: none !important; }
    html[data-ac-full] body * { visibility: hidden !important; }
    html[data-ac-full] [data-ac-up] { transform: none !important; filter: none !important; contain: none !important; perspective: none !important; clip-path: none !important; overflow: visible !important; opacity: 1 !important; }
    html[data-ac-full] [data-ac-pick], html[data-ac-full] [data-ac-pick] * { visibility: visible !important; }
    html[data-ac-full] [data-ac-pick], html[data-ac-full] [data-ac-pick] video { position: fixed !important; inset: 0 !important; width: 100vw !important; height: 100vh !important; max-width: none !important; max-height: none !important; margin: 0 !important; transform: none !important; border: 0 !important; border-radius: 0 !important; background: #000 !important; object-fit: contain !important; }
    html[data-ac-full] [data-ac-pick] { z-index: 2147483647 !important; }
    html[data-ac-full] .html5-video-container { transform: none !important; }
  `);
  const area = (e) => { const r = e.getBoundingClientRect(); return r.width * r.height; };
  const biggest = (sel) => [...document.querySelectorAll(sel)].filter((e) => area(e) > 20000).sort((a, b) => area(b) - area(a))[0];
  const video = () => document.querySelector('[data-ac-pick] video, video[data-ac-pick]') || biggest('video') || document.querySelector('video');
  let full = false;
  let hushed = false;
  let timer;

  const clear = () => document.querySelectorAll('[data-ac-pick], [data-ac-up]').forEach((e) => { e.removeAttribute('data-ac-pick'); e.removeAttribute('data-ac-up'); });
  function fill() {
    let pick = document.querySelector('[data-ac-pick]');
    if (!pick) {
      const found = biggest('video') || biggest('iframe');
      // YouTube's own player, so captions and Skip Ad stay with the picture.
      pick = found?.closest('#movie_player') || found;
      if (!pick) return; // no video: the page shows as it is
      pick.setAttribute('data-ac-pick', '');
      document.documentElement.setAttribute('data-ac-full', '');
    }
    // Every time, because the page can move its player somewhere else.
    for (let e = pick.parentElement; e && e !== document.body; e = e.parentElement) if (!e.hasAttribute('data-ac-up')) e.setAttribute('data-ac-up', '');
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
        document.documentElement.removeAttribute('data-ac-full');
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
