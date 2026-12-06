# AetherCast landing page

Built with [Astro](https://astro.build) as a static site, with GSAP and Lenis for
gentle parallax. The font is self-hosted. Needs Node 22.23.4 or newer.

```bash
cd website
npm install
npm run dev      # http://localhost:4321
npm run build    # static site in dist/
```

Vercel builds every push: `main` is the live site, other branches get a preview.

## Where things live

| | |
| --- | --- |
| `src/content.ts` | Lists, FAQ and **download links**; headings are in the components |
| `src/components/` | One component per section |
| `src/assets/` | Pictures drawn by the Mac app |
| `src/scripts/pickers.ts` | Hero backgrounds, and one slide on three screens |
| `src/scripts/motion.ts` | Parallax, off for visitors who ask for reduced motion |

## Downloads

The code repository is private, so its release links are a 404 for visitors.
The Release workflow can also copy the installers, and nothing else, to a separate
public repository. See the top of `.github/workflows/release.yml`. Then set
`downloads` in `src/content.ts` to these addresses, which always give the latest
version:

- `https://github.com/OWNER/REPO/releases/latest/download/AetherCast-Mac.dmg`
- `https://github.com/OWNER/REPO/releases/latest/download/AetherCast-Windows.exe`

While they are `null`, the page says "Coming soon". The songs bundled with both apps are
public-domain hymns, so the installers can be shared freely.

## Pictures

Every picture comes from the app, with public-domain words only. From the
repository root, after the app changes. Slides use the site's font, so run
`npm install` in `website` first:

```bash
WEBSITE_PICTURES="$PWD/website/src/assets" swift test --filter testWebsitePictures
```
