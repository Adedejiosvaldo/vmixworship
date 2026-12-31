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
| `src/assets/` | Pictures drawn by the Mac app, and two of the Windows app |
| `src/scripts/pickers.ts` | Hero backgrounds, and one slide on three screens |
| `src/scripts/motion.ts` | Parallax, off for visitors who ask for reduced motion |

## Downloads

The buttons link to the latest release of this repository, which is public:

- `https://github.com/Adedejiosvaldo/vmixworship/releases/latest/download/AetherCast-Mac.dmg`
- `https://github.com/Adedejiosvaldo/vmixworship/releases/latest/download/AetherCast-Windows.exe`

Every release attaches copies with these fixed names (`.github/workflows/release.yml`),
so the links always give the newest version. Set a value in `src/content.ts` to `null`
to show "Coming soon" instead. The songs bundled with both apps are public-domain hymns.

## Pictures

Every picture comes from the apps, with public-domain words only. From the
repository root, after the app changes. Slides use the site's font, so run
`npm install` in `website` first:

```bash
WEBSITE_PICTURES="$PWD/website/src/assets" swift test --filter testWebsitePictures
```

`app-windows.jpg` and `app-windows-templates.jpg` are screenshots of the Windows app at twice
the size (1320 x 860). Take them again when its Presentation page or templates change.
