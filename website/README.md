# AetherCast landing page

Built with [Astro](https://astro.build) (static output, almost no JavaScript),
[GSAP ScrollTrigger](https://gsap.com/docs/v3/Plugins/ScrollTrigger/) for the
parallax effects and [Lenis](https://lenis.darkroom.engineering/) for smooth
scrolling. Fonts are self-hosted through Fontsource.

```bash
cd website
npm install
npm run dev      # http://localhost:4321
npm run build    # static site in dist/ — upload to any static host
```

## Where things live

| | |
| --- | --- |
| `src/content.ts` | All page copy (features, FAQ, specs, demo slides) |
| `src/components/` | One component per section |
| `src/scripts/parallax.ts` | Scroll effects |
| `src/scripts/demo.ts` | The hero demo (click a slide, all three screens change) |

## Scroll effects

- **Hero:** projector beams, glows and each headline line move at different depths; the demo tilts up into place.
- **Before / after cards** and **download cards** drift against each other.
- **Marquee:** two giant word rows slide in opposite directions.
- **Sunday rundown:** a sticky service clock shows the time of the section being read, with a progress bar.
- **Keyboard keys** settle into the grid at different rates.
- **Closing:** the projector beam widens as the page ends.

Effects use transforms only, so the page is fully readable without
JavaScript, and they are switched off when the visitor's system asks for
reduced motion.
