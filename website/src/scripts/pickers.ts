// The two pickers. Each picture is fetched and decoded before it's shown, and
// only the latest choice wins, so fast clicking never shows the wrong one.

function heroArt() {
  const stage = document.querySelector<HTMLElement>('[data-art]');
  const picker = document.querySelector<HTMLElement>('[data-art-picker]');
  if (!stage || !picker) return;
  let latest = 0;

  picker.addEventListener('change', async (event) => {
    const input = event.target as HTMLInputElement;
    const turn = ++latest;
    const next = new Image(2400, 1350);
    next.alt = '';
    next.sizes = 'max(100vw, 160vh)';
    next.srcset = input.dataset.srcset!;
    next.src = input.dataset.src!;
    try { await next.decode(); } catch { return; } // keep the current picture
    if (turn !== latest) return;

    stage.append(next);
    next.getBoundingClientRect(); // start the fade from clear
    next.classList.add('on');
    setTimeout(() => {
      while (stage.firstElementChild && stage.firstElementChild !== next && next.isConnected) stage.firstElementChild.remove();
    }, 600);
  });
}

function oneClickThreeScreens() {
  const show = document.querySelector<HTMLElement>('[data-show]');
  if (!show) return;
  const screens = [...show.querySelectorAll<HTMLImageElement>('[data-screen]')];
  const inputs = [...show.querySelectorAll<HTMLInputElement>('input[name="cue"]')];
  const status = show.querySelector<HTMLElement>('[data-status]')!;
  let latest = 0;

  const load = (src: string) => {
    const image = new Image();
    image.src = src;
    return image.decode();
  };
  const pictures = (input: HTMLInputElement): Record<string, string> => JSON.parse(input.dataset.pictures!);

  // Fetch the other slides once the section is near.
  new IntersectionObserver((entries, observer) => {
    if (!entries.some((entry) => entry.isIntersecting)) return;
    observer.disconnect();
    for (const input of inputs) for (const src of Object.values(pictures(input))) load(src).catch(() => {});
  }, { rootMargin: '400px' }).observe(show);

  const choose = async (input: HTMLInputElement, announce = true) => {
    const turn = ++latest;
    const next = pictures(input);
    try { await Promise.all(Object.values(next).map(load)); } catch {
      if (turn === latest) status.textContent = 'Those pictures didn’t load. Check your connection and try again.';
      return;
    }
    if (turn !== latest) return;
    screens.forEach((screen) => screen.classList.add('swap'));
    setTimeout(() => {
      if (turn !== latest) return;
      // All three change together, as they do in the app.
      for (const screen of screens) {
        screen.src = next[screen.dataset.screen!];
        screen.alt = `${screen.dataset.label} showing ${input.dataset.words}`;
        screen.classList.remove('swap');
      }
      if (announce) status.textContent = `All three screens show ${input.dataset.words}`;
    }, 120);
  };
  show.addEventListener('change', (event) => choose(event.target as HTMLInputElement));

  // Browsers can restore an earlier choice after a reload.
  const restored = inputs.find((input) => input.checked);
  if (restored && restored !== inputs[0]) choose(restored, false);
}

heroArt();
oneClickThreeScreens();
const art = document.querySelector<HTMLInputElement>('[data-art-picker] input:checked');
if (art && art !== document.querySelector('[data-art-picker] input')) art.dispatchEvent(new Event('change', { bubbles: true }));
