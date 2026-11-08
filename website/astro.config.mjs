// @ts-check
import { defineConfig } from 'astro/config';

// Static site: `npm run build` writes plain HTML/CSS/JS to dist/,
// which any static host (GitHub Pages, Netlify, Vercel) can serve.
export default defineConfig({
  site: 'https://adedejiosvaldo.github.io',
  build: { inlineStylesheets: 'auto', assets: 'assets' },
});
