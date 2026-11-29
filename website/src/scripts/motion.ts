// Parallax. Only transforms move, everything is readable without it, and none
// of it runs for visitors who ask for reduced motion.
import gsap from 'gsap';
import { ScrollTrigger } from 'gsap/ScrollTrigger';
import Lenis from 'lenis';

gsap.registerPlugin(ScrollTrigger);

gsap.matchMedia().add('(prefers-reduced-motion: no-preference)', () => {
  const lenis = new Lenis({ lerp: 0.14, smoothWheel: true, anchors: true });
  lenis.on('scroll', ScrollTrigger.update);
  const raf = (time: number) => lenis.raf(time * 1000);
  gsap.ticker.add(raf);
  gsap.ticker.lagSmoothing(0);

  // The art is further away than the words, so it scrolls more slowly.
  gsap.to('[data-art]', {
    yPercent: 14, ease: 'none',
    scrollTrigger: { trigger: '.hero', start: 'top top', end: 'bottom top', scrub: true },
  });
  // App windows come up to full size as they arrive.
  gsap.utils.toArray<HTMLElement>('[data-rise]').forEach((el) => {
    gsap.fromTo(el, { scale: 0.94, transformOrigin: el.dataset.rise === 'left' ? '0% 50%' : '50% 0%' }, {
      scale: 1, ease: 'none',
      scrollTrigger: { trigger: el, start: 'top bottom', end: 'top 35%', scrub: true },
    });
  });
  // Each full-width scene drifts behind its words.
  gsap.utils.toArray<HTMLElement>('[data-drift]').forEach((el) => {
    gsap.fromTo(el, { yPercent: -5 }, {
      yPercent: 5, ease: 'none',
      scrollTrigger: { trigger: el.parentElement, start: 'top bottom', end: 'bottom top', scrub: true },
    });
  });

  return () => {
    gsap.ticker.remove(raf);
    lenis.destroy();
  };
});
