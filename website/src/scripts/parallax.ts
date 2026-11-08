// Scroll effects. Everything here only moves elements with transforms, so the
// page is complete and readable without JavaScript, and none of it runs for
// visitors who ask for reduced motion.
import gsap from 'gsap';
import { ScrollTrigger } from 'gsap/ScrollTrigger';
import Lenis from 'lenis';

gsap.registerPlugin(ScrollTrigger);

const mm = gsap.matchMedia();

mm.add('(prefers-reduced-motion: no-preference)', () => {
  // Smooth, inertial scrolling that ScrollTrigger reads from.
  const lenis = new Lenis({ lerp: 0.11, smoothWheel: true });
  lenis.on('scroll', ScrollTrigger.update);
  const raf = (time: number) => lenis.raf(time * 1000);
  gsap.ticker.add(raf);
  gsap.ticker.lagSmoothing(0);

  // In-page links go through Lenis so they glide too.
  const onClick = (e: MouseEvent) => {
    const a = (e.target as HTMLElement).closest<HTMLAnchorElement>('a[href^="#"]');
    if (!a) return;
    const target = document.querySelector(a.getAttribute('href')!);
    if (!target) return;
    e.preventDefault();
    lenis.scrollTo(target as HTMLElement, { offset: -10 });
  };
  document.addEventListener('click', onClick);

  heroDepth();
  demoRise();
  layered();
  marquee();
  serviceClock();
  keysFloat();
  closingBeam();

  return () => {
    gsap.ticker.remove(raf);
    document.removeEventListener('click', onClick);
    lenis.destroy();
  };
});

/** Hero: beams, glows and each headline line sink at their own depth. */
function heroDepth() {
  const hero = document.querySelector<HTMLElement>('.hero');
  if (!hero) return;
  hero.querySelectorAll<HTMLElement>('[data-speed]').forEach((el) => {
    const speed = Number(el.dataset.speed);
    gsap.to(el, {
      y: () => speed * hero.offsetHeight * 0.6,
      ease: 'none',
      scrollTrigger: { trigger: hero, start: 'top top', end: 'bottom top', scrub: true, invalidateOnRefresh: true },
    });
  });
}

/** Hero demo tilts up into place like a screen being raised. */
function demoRise() {
  const demo = document.querySelector('#demo');
  if (!demo) return;
  gsap.fromTo(
    demo,
    { rotateX: 16, scale: 0.94, y: 30 },
    {
      rotateX: 0, scale: 1, y: 0, ease: 'none',
      scrollTrigger: { trigger: demo, start: 'top 98%', end: 'top 30%', scrub: 0.6 },
    },
  );
}

/** Other [data-speed] elements drift around their resting place (y = 0 when centred on screen). */
function layered() {
  document.querySelectorAll<HTMLElement>('[data-speed]').forEach((el) => {
    if (el.closest('.hero')) return;
    const d = Number(el.dataset.speed) * window.innerHeight;
    gsap.fromTo(el, { y: d }, {
      y: -d, ease: 'none',
      scrollTrigger: { trigger: el, start: 'top bottom', end: 'bottom top', scrub: true },
    });
  });
}

/** Giant word rows slide in opposite directions. */
function marquee() {
  document.querySelectorAll<HTMLElement>('[data-marquee]').forEach((row) => {
    const dir = Number(row.dataset.marquee);
    gsap.fromTo(row, { xPercent: dir > 0 ? -18 : 6 }, {
      xPercent: dir > 0 ? 6 : -18, ease: 'none',
      scrollTrigger: { trigger: row.parentElement, start: 'top bottom', end: 'bottom top', scrub: true },
    });
  });
}

/** Sticky clock in the rundown shows the time of the row being read. */
function serviceClock() {
  const time = document.querySelector<HTMLElement>('[data-clock-time]');
  const cue = document.querySelector<HTMLElement>('[data-clock-cue]');
  const fill = document.querySelector<HTMLElement>('[data-clock-fill]');
  const rows = document.querySelector<HTMLElement>('#features .rows');
  if (!time || !cue || !fill || !rows) return;

  const set = (row: HTMLElement) => {
    if (time.textContent === row.dataset.time) return;
    gsap.fromTo([time, cue], { yPercent: 35, opacity: 0.2 }, { yPercent: 0, opacity: 1, duration: 0.35, ease: 'power2.out' });
    time.textContent = row.dataset.time!;
    cue.textContent = row.dataset.cue!;
  };
  rows.querySelectorAll<HTMLElement>('.row').forEach((row) => {
    ScrollTrigger.create({
      trigger: row, start: 'top 55%', end: 'bottom 55%',
      onToggle: (self) => self.isActive && set(row),
    });
  });
  gsap.fromTo(fill, { scaleX: 0.04 }, {
    scaleX: 1, ease: 'none',
    scrollTrigger: { trigger: rows, start: 'top 55%', end: 'bottom 55%', scrub: true },
  });
}

/** Keyboard keys settle into the grid at slightly different rates. */
function keysFloat() {
  document.querySelectorAll<HTMLElement>('[data-key-index]').forEach((key) => {
    const i = Number(key.dataset.keyIndex);
    gsap.fromTo(key, { y: 26 + (i % 4) * 16 }, {
      y: 0, ease: 'none',
      scrollTrigger: { trigger: key.parentElement, start: 'top bottom', end: 'top 35%', scrub: true },
    });
  });
}

/** Closing projector beam widens as the page ends. */
function closingBeam() {
  const cone = document.querySelector('[data-cone]');
  if (!cone) return;
  gsap.fromTo(cone, { scaleX: 0.4 }, {
    scaleX: 1.25, ease: 'none',
    scrollTrigger: { trigger: cone, start: 'top bottom', end: 'bottom bottom', scrub: true },
  });
}
