// All landing-page copy in one place. Every claim here was checked against the apps.

/**
 * Where each installer downloads from. The code repository is private, so a link
 * to its releases is a 404 for visitors: use a public address. While a value is
 * null, the page says the download is coming soon and shows no button.
 */
export const downloads: { mac: string | null; windows: string | null } = { mac: null, windows: null };

export const themes = [
  { id: 'mendedGold', name: 'Mended in Gold', alt: 'Psalm 147:3 in white on black pottery joined with gold seams' },
  { id: 'stainedLight', name: 'Stained Light', alt: 'Psalm 119:105 beside coloured window light on a stone wall' },
  { id: 'veil', name: 'The Veil', alt: 'Hebrews 10:19 beside a torn purple curtain with light behind it' },
  { id: 'livingWater', name: 'Living Water', alt: 'Psalm 23:2 over a teal stream flowing around stones' },
  { id: 'oliveGrove', name: 'Olive Grove', alt: 'Psalm 52:8 beside olive branch shadows on a sunlit wall' },
  { id: 'indigoCloth', name: 'Indigo Cloth', alt: 'Psalm 139:14 on hand-dyed indigo cloth patterns' },
  { id: 'heavens', name: 'The Heavens', alt: 'Psalm 19:1 beside a bright star circled by golden rings' },
  { id: 'harvest', name: 'Harvest', alt: 'Psalm 126:5 above wheat in front of a low sun' },
];

/** Public-domain words. The pictures are drawn by the Mac app (see README). */
export const cues = [
  { id: 'grace1', title: 'Amazing Grace', line: 'Amazing grace, how sweet the sound' },
  { id: 'grace2', title: 'Amazing Grace', line: 'I once was lost, but now am found' },
  { id: 'psalm', title: 'Psalm 23:1', line: 'The LORD is my shepherd' },
  { id: 'john', title: 'John 3:16', line: 'For God so loved the world' },
];

export const references = [
  { typed: 'jn 3 16', found: 'John 3:16' },
  { typed: '1 cor 13 4-7', found: '1 Corinthians 13:4-7' },
  { typed: 'pro 3 5-7,9', found: 'Proverbs 3:5-7,9' },
];

export const safeguards = [
  { title: 'Know what people can see', body: 'Clear red signs show when you’re projecting, when the slides are blacked out and which picture is live.' },
  { title: 'Check the slide before they see it', body: 'One click puts it in Preview. Your church sees it when you send it live.' },
  { title: 'Get back to the preacher quickly', body: 'When the reading ends, one click takes the stream from the slides back to your camera.' },
  { title: 'Catch a wrong click in time', body: 'On the Mac, AetherCast asks before you stop the stream, remove something on air or replace your setup while live.' },
];

export const details = [
  { title: 'Start with the cameras you have', body: 'Use a webcam, or connect a camera through a capture card. You can add NDI cameras too, once you’ve installed NDI’s free library.' },
  { title: 'Help every voice come through', body: 'Balance each microphone and video with its own fader. You can set a video’s sound to play only while it’s on air.' },
  { title: 'Reach people who couldn’t come', body: 'Go live on YouTube, Facebook, Twitch or any RTMP server. Record at the same time, and you’ll have a MOV file of the service to share later.' },
  { title: 'Spend less time making slides', body: 'Paste lyrics, search for them online or bring in the sermon slides you already have. PDFs are ready to import. Keynote and PowerPoint files need one of those apps on your Mac.' },
  { title: 'Step away from the desk', body: 'Change slides or message the stage from a phone on the same network. You can also use buttons you’ve set up in Bitfocus Companion.' },
  { title: 'Find problems before people arrive', body: 'Service Check brings your screens, cameras, sound and stream settings together on one page, so there’s time to fix what’s missing.' },
];

export const platforms = [
  {
    id: 'mac' as const, name: 'Mac', needs: 'macOS 14 or later, with an Apple silicon chip (M1 or newer)',
    body: 'Get everything on this page, from the signature themes to the one-page Service Check.',
  },
  {
    id: 'windows' as const, name: 'Windows', needs: 'Windows 10 or 11',
    body: 'Bring lyrics, scripture, cameras, the stage screen, recording and streaming together on a PC. This lighter version doesn’t have everything shown here, including the signature themes. To stream, you’ll also need the free ffmpeg tool.',
  },
];

export const faqs = [
  ['Do we need internet during the service?', 'You need it to stream, play web videos or search for songs online. Your saved songs, all 11 Bible translations, recording, the projector and the stage display work without it.'],
  ['Will our presentation clicker work?', 'On Mac, it works if the clicker sends the left and right arrow keys. On Windows, clickers that send Page Up and Page Down work too.'],
  ['What do we need for two screens?', 'You need a computer that can connect two more displays: one for the projector and one for the stage. If you only need the projector, one extra display is enough.'],
  ['Which Bible translations are included?', 'KJV, ASV, WEB, BSB, NHEB, BBE, YLT, Darby, Webster, Douay-Rheims and the 1599 Geneva Bible. NIV, ESV, NKJV and NLT need a licence from their publishers, so they aren’t included.'],
  ['Does it cover our song licences?', 'No. Songs can store their CCLI number to help with your reports, but your church still needs its own licences to project and stream lyrics.'],
];
