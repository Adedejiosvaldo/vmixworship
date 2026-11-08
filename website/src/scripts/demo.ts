// Hero demo: one click on a slide updates the projector, stream lower third
// and stage monitor together — the app's core idea in miniature.

interface Slide { text: string; tag: string; ref?: string }

export function startDemo(root: HTMLElement) {
  const slides: Slide[] = JSON.parse(root.dataset.slides || '[]');
  const q = <T extends HTMLElement>(sel: string) => root.querySelector<T>(sel)!;
  const cues = [...root.querySelectorAll<HTMLButtonElement>('.cue')];
  const foh = q('[data-foh]');
  const stream = q('[data-stream]');
  const stage = q('[data-stage]');
  const next = q('[data-next]');
  let current = 0;

  const apply = (i: number) => {
    const s = slides[i];
    foh.textContent = s.text;
    if (s.ref) {
      const small = document.createElement('small');
      small.textContent = s.ref.toUpperCase();
      foh.append(small);
    }
    stream.textContent = s.text.replace(/\s+/g, ' ');
    const tag = document.createElement('i');
    tag.textContent = s.tag;
    stream.prepend(tag);
    stage.textContent = s.text;
    next.textContent = slides[i + 1] ? `NEXT  ${slides[i + 1].text.split('\n')[0]}` : 'NEXT  —';
    [foh, stream, stage].forEach((el) => el.classList.remove('fade'));
  };

  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const show = (i: number) => {
    current = i;
    cues.forEach((c, k) => c.setAttribute('aria-pressed', String(k === i)));
    if (reduce) return apply(i);
    [foh, stream, stage].forEach((el) => el.classList.add('fade'));
    setTimeout(() => apply(i), 220);
  };

  let auto = reduce ? 0 : window.setInterval(() => show((current + 1) % slides.length), 4200);
  cues.forEach((c) => c.addEventListener('click', () => {
    clearInterval(auto);
    auto = 0;
    show(Number(c.dataset.i));
  }));

  // Booth clock and stream timecode.
  const start = new Date();
  start.setHours(10, 42, 7);
  const t0 = Date.now();
  const pad = (n: number) => String(n).padStart(2, '0');
  setInterval(() => {
    const d = new Date(start.getTime() + (Date.now() - t0));
    q('[data-tc]').textContent = `${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
    q('[data-clock]').textContent = `${d.getHours()}:${pad(d.getMinutes())}`;
    const live = 42 * 60 + 7 + Math.floor((Date.now() - t0) / 1000);
    q('[data-rec]').textContent = `LIVE 00:${pad(Math.floor(live / 60))}:${pad(live % 60)}`;
  }, 1000);
}
