// All landing-page copy in one place. Every claim here was checked against the apps.

/**
 * Where each installer downloads from: the latest release of the (public) code
 * repository. Each release attaches copies with these fixed names (release.yml).
 * While a value is null, the page says the download is coming soon and shows no button.
 */
const RELEASES = 'https://github.com/Adedejiosvaldo/vmixworship/releases/latest/download';
export const downloads: { mac: string | null; windows: string | null } = {
  mac: `${RELEASES}/AetherCast-Mac.dmg`,
  windows: `${RELEASES}/AetherCast-Windows.exe`,
};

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
  { title: 'One glance says what’s live', body: 'Red shows when you’re projecting, when the slides are blacked out and which input is on the stream.' },
  { title: 'They can look first', body: 'One click brings a slide up in Preview. The church sees it when they send it live.' },
  { title: 'The camera’s easy to find', body: 'After the reading, one click takes the stream from the slides back to your camera.' },
  { title: 'There’s time to say “wait”', body: 'The Mac app asks before you stop the stream, remove something on air or replace your setup while live.' },
];

export const details: { title: string; body: string; art: string }[] = [
  { title: 'Reach the family who couldn’t make it.', art: 'livingWater', body: 'Go live on YouTube, Facebook, Twitch or any RTMP server. Record at the same time, then share the MOV with anyone who missed it.' },
  { title: 'Get your Saturday night back.', art: 'oliveGrove', body: 'Paste lyrics, search for songs online or import your pastor’s PDF. Keynote and PowerPoint files work with their own app on your Mac.' },
  { title: 'Let the quiet voice be heard.', art: 'veil', body: 'Give each microphone its own level. You can set a video to go silent when it leaves the screen.' },
  { title: 'Leave the desk. Keep the slides.', art: 'heavens', body: 'Change slides and message the stage from a phone on the same network. You can also set up buttons with Bitfocus Companion.' },
  { title: 'Fix it before the doors open.', art: 'indigoCloth', body: 'See your screens, cameras, sound and stream settings on one page, while there’s still time to sort them out.' },
  { title: 'Bring the camera you’ve got.', art: 'mendedGold', body: 'Plug in a webcam, or connect a camera with a capture card. NDI cameras can join too, once you install NDI’s free library.' },
];

/** Checked against the Windows app. Move these to `details` once the Mac has them too (CLAUDE.md). */
export const windowsNew = [
  { title: 'Start from a finished slide.', body: 'Choose from 15 templates, from welcome and giving to communion and birthdays. Then type your own words.' },
  { title: 'Bring a live stream into the room.', body: 'Paste a link, and it fills the projector with picture and sound. Your next slide takes its place.' },
  { title: 'Mix the sound on its own page.', body: 'Give each microphone a full-size fader for the stream and recording, and listen to just one in your headphones.' },
];

export const platforms = [
  {
    id: 'mac' as const, name: 'Mac', needs: 'macOS 14 or later, with an Apple silicon chip (M1 or newer)',
    body: 'The full experience, including all eight signature themes.',
  },
  {
    id: 'windows' as const, name: 'Windows', needs: 'Windows 10 or 11',
    body: 'Lyrics, scripture, cameras, the stage, recording and streaming, with the signature themes, slide templates and an audio mixer page. One installer has everything, so there’s nothing else to download.',
  },
];

export const faqs = [
  ['Do we need internet during the service?', 'You need it to stream, play web videos or search for songs online. Your saved songs, all 11 Bible translations, recording, the projector and the stage display work without it.'],
  ['Can we show another live stream to the room?', 'Yes, in the Windows app. Paste a link to the stream and put it on the projector. You need internet for it, and permission to show it.'],
  ['Will our presentation clicker work?', 'On Mac, it works if the clicker sends the left and right arrow keys. On Windows, clickers that send Page Up and Page Down work too.'],
  ['What do we need for two screens?', 'You need a computer that can connect two more displays: one for the projector and one for the stage. If you only need the projector, one extra display is enough.'],
  ['Which Bible translations are included?', 'KJV, ASV, WEB, BSB, NHEB, BBE, YLT, Darby, Webster, Douay-Rheims and the 1599 Geneva Bible. NIV, ESV, NKJV and NLT need a licence from their publishers, so they aren’t included.'],
  ['Does it cover our song licences?', 'No. Songs can store their CCLI number to help with your reports, but your church still needs its own licences to project and stream lyrics.'],
];
