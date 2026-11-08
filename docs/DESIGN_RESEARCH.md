# Design research: worship presentation + live switcher apps

Research done before building the Windows app and the landing page. Findings
are grouped by where they were applied.

## 1. Operator interface

| Finding | Source | Applied in AetherCast (Windows) |
| --- | --- | --- |
| ProPresenter's main view works **left to right**: pick an item from a library/playlist, its slides fill the centre, the live output preview sits on the right. Operators praise it as learnable in one service. | [Renewed Vision – interface overview](https://renewedvision.com/tutorials/propresenter-7-interface-overview), [Volunteer operator's guide](https://renewedvision.com/blog/?p=214247) | **Present** workspace is Service/Songs/Bible → slide grid → "On screen" preview and controls. |
| The most common complaint about ProPresenter is feature density: "convoluted with features they never use". | [G2 reviews](https://www.g2.com/products/renewed-vision-propresenter/reviews), [Capterra reviews](https://www.capterra.com/p/170172/ProPresenter/reviews/) | Four workspaces only (Live, Present, Stage, Settings). Everything used during a service is a visible button; set-up lives in Settings. |
| vMix opens with **Preview and Program side by side** and every input listed underneath; OBS needs Studio Mode for the same. Operators expect this layout. | [StreamGeeks – OBS vs vMix](https://streamgeeks.us/obs-vs-vmix/) | **Live** workspace: PVW left, transition column, PGM right; input grid below with mixer to the side. |
| vMix multiview users criticise tally shown only as a coloured title bar; they want a **full border** around preview/program. OBS users were confused when preview/program order flipped between views. | [vMix forum – multiview design](https://forums.vmix.com/posts/m98326-Fullscreen-MultiView-design), [OBS forum](https://obsproject.com/forum/threads/studio-mode-program-and-preview-placement-swap.136080) | Full 3 px tally borders on monitors and input cards. Preview is always left, program always right. |
| Tally convention (TSL UMD): red = on air, green = preview, amber = other states. Some operators find colours alone ambiguous; control-room tools add colour-blind-safe modes. | [TSL UMD protocol](https://tslumd.readthedocs.io/en/latest/reference/tallyobj.html), [Stage Precision accessibility](https://stage-precision.gitbook.io/grid/grid-studio-fundamentals/fundamentals/interface/grid-studio-ui/accessibility) | Red = program only, green = preview only, amber = overlays only, blue = selection. Every state also carries a **text tag** (PGM / PVW / LIVE / NEXT / ON) so it never relies on colour. |
| Dark, low-luminance UIs reduce glare in dim booths over long shifts. | [Visual Radio Assist](https://www.visualradioassist.live/blog/vra-cloud-has-a-new-look) | Low-luminance neutral greys; colour reserved for state. |
| EasyWorship's pitch is "one place for the whole service" (songs, scripture, media). | [Capterra directory](https://www.capterra.com/church-presentation-software/s/free/) | Service order list drives Next/Prev across items, so a clicker walks through the whole service. |

## 2. Landing page

| Finding | Source | Applied |
| --- | --- | --- |
| A one-sentence hero naming the buyer and the outcome, with the live product above the fold. | [Veza Digital](https://vezadigital.com/post/best-saas-landing-page-examples), [Krishaweb](https://www.krishaweb.com/blog/saas-homepage-conversion-best-practices/) | Hero: "Run the whole service from one desk." with an interactive demo of the three outputs. Built with Astro; parallax via GSAP ScrollTrigger + Lenis, disabled for reduced-motion users. |
| Proof strip directly under the hero; order: hero → proof → features as outcomes → demo → FAQ → closing CTA. | [Indie Hackers – SaaS patterns](https://www.indiehackers.com/post/common-design-patterns-used-by-successful-saas-landing-pages-3ac5ce41c6), [SaaS Hero](https://www.saashero.net/?p=13203) | Facts strip (real product numbers, no invented logos or testimonials), before/after, features as a Sunday rundown, platforms, FAQ, CTA. |
| Clarity beats effects; one strong moment instead of scattered animation. | [Line25 – 2026 examples](https://line25.com/articles/best-landing-page-design-examples-2026/) | One interactive moment (click a slide → all screens change); everything else is static. |

## 3. Windows technology choice

Tauri 2 (Rust + the WebView2 already in Windows 10/11) was chosen over
Electron because the app must stay light: the release binary is ~5 MB plus
the 59 MB Bible database, with no bundled Chromium. ffmpeg (for RTMP/SRT) is
optional and found on PATH, so installs that only project lyrics stay small.
