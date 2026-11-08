// All landing-page copy in one place.

export const DOWNLOAD_URL = 'https://github.com/adedejiosvaldo/vmixworship/releases/latest';

export const facts = [
  { n: '11', label: 'Bible translations, stored on your computer' },
  { n: '9', label: 'input types: cameras, screens, video, slides and more' },
  { n: '4', label: 'overlays: lyrics lower third, logo, ticker, picture-in-picture' },
  { n: '3', label: 'outputs from one click: projector, stream, stage' },
];

export const before = [
  'A presentation computer and a streaming computer',
  'Capture card or NDI link between them',
  'Two volunteers who have to stay in sync',
  'Lower thirds keyed from a second output, a beat late',
  'Stage monitor driven by a third app or a spare laptop',
];

export const after = [
  'One computer with two display outputs',
  'No capture loop: slides are drawn into the program feed',
  'One operator, or two sharing one keyboard map',
  'Lyric lower third follows the slide automatically',
  'Stage display built in, with timer and messages',
];

export interface Row {
  time: string;
  cue: string;
  title: string;
  body: string;
  verse?: { text: string; cite: string };
  tags: string[];
}

export const rundown: Row[] = [
  {
    time: '09:30', cue: 'Soundcheck', title: 'Mix the room into the stream',
    body: 'Add microphones, the feed from your sound desk or a capture card. Each source gets a fader, mute, a peak meter and audio-follow-video, so a video clip is only heard while it is on air.',
    tags: ['Peak meters −60 to +6 dB', 'Audio follows video', 'Headphone monitor', 'Master to stream & recording'],
  },
  {
    time: '09:55', cue: 'Countdown', title: 'Start on time',
    body: 'A full-screen countdown to the service start, over a moving background. Send it to the stream while the projector shows announcements.',
    tags: ['Count to a clock time', '6 motion backgrounds', 'Your own images', 'Colour bars for line-up'],
  },
  {
    time: '10:00', cue: 'Worship', title: 'Lyrics that keep up with the band',
    body: 'Paste lyrics once; blank lines become slides and long verses split evenly so no slide ends on one stray line. Arrow keys, Page Down and presentation clickers all advance, and the next song in the service follows on.',
    tags: ['Verse / Chorus / Bridge tags', 'Key & CCLI number', 'Clear text, keep background', 'Black out'],
  },
  {
    time: '10:25', cue: 'Reading', title: 'Type the reference you heard',
    body: '“jn 3 16”, “1 cor 13:4-7”, “Psalm 23”. The parser knows 270 book abbreviations, and anything that isn’t a reference becomes a full-text search.',
    verse: { text: '“The LORD is my shepherd; I shall not want.”', cite: 'PSALMS 23:1 · KJV' },
    tags: ['KJV', 'ASV', 'WEB', 'BSB', 'YLT', 'BBE', 'Darby', 'Douay-Rheims', 'Geneva', 'NHEB', 'Webster'],
  },
  {
    time: '10:30', cue: 'Sermon', title: 'Cut cameras like a broadcast desk',
    body: 'Preview in green, program in red, each with a text label as well as colour. Cut, auto-transition or pull the T-bar. Put the pastor’s slides in a picture-in-picture corner.',
    tags: ['Fade · Dip · Wipe · Slide · Zoom', 'Fade to black', 'Webcams & capture cards', 'Screen & window share'],
  },
  {
    time: '10:31', cue: 'Stage', title: 'Talk to the stage without a walkie-talkie',
    body: 'The confidence monitor shows the current and next slide, the time and the sermon timer, which turns amber in the last minute and red when over. Send “Please wrap up” or a nursery call with one click.',
    tags: ['Count up or down', 'Quick messages', 'Second display, full screen'],
  },
  {
    time: '11:15', cue: 'Benediction', title: 'Record and stream the same feed',
    body: 'Record the program to MP4 while streaming to YouTube, Facebook, Twitch or any RTMP or SRT server. Recordings land in your Videos folder.',
    tags: ['720p or 1080p', '30 or 60 fps', 'RTMP · RTMPS · SRT'],
  },
];

export const keys = [
  ['Space', 'Cut to air'], ['Enter', 'Auto transition'], ['→', 'Next slide'], ['←', 'Previous slide'],
  ['C', 'Clear lyrics'], ['B', 'Black screen'], ['1–9', 'Input to preview'], ['Esc', 'Clear overlays'],
];

export const platforms = [
  {
    name: 'Windows 10 and 11', primary: true, cta: 'Download for Windows',
    specs: [
      ['Built with', 'Tauri and Rust, using the Edge WebView2 already in Windows. No bundled browser.'],
      ['Inputs', 'Webcams, capture cards, virtual cameras, screen share, video and image files'],
      ['Streaming', 'Uses ffmpeg. Install it once with winget install ffmpeg'],
      ['Installs', 'Per user, no admin rights needed'],
    ],
  },
  {
    name: 'macOS 14 and later', primary: false, cta: 'Download for Mac',
    specs: [
      ['Built with', 'Swift and Metal for Apple silicon'],
      ['Inputs', 'Cameras, NDI, ScreenCaptureKit, video files'],
      ['Encoding', 'VideoToolbox hardware H.264, HEVC and ProRes'],
      ['Requires', 'M1 or newer'],
    ],
  },
];

export const faqs = [
  ['Do we need internet during the service?', 'Only to stream. Songs, Bible translations, recording, the projector and the stage display all work offline.'],
  ['Will our presentation clicker work?', 'Yes. Most clickers send Page Down and Page Up, which move to the next and previous slide. The arrow keys do the same.'],
  ['What hardware do we need for two screens?', 'A computer with two video outputs besides its own screen: one for the sanctuary projector and one for the stage monitor. Pick each display in the Present workspace and the windows open full screen there.'],
  ['Can I use NDI or a capture card?', 'Capture cards and virtual cameras show up as cameras. On Windows, NDI sources can come in through NDI Webcam Input. The Mac version reads NDI directly.'],
  ['Does it handle CCLI licensing?', 'Each song stores its CCLI song number so you can report usage. Your church still needs its own CCLI license to project and stream lyrics.'],
];

/** Public-domain lyrics and KJV scripture for the hero demo. */
export const demoSlides = [
  { short: 'Amazing grace, how sweet the sound', badge: 'V1', tag: 'VERSE 1', text: 'Amazing grace, how sweet the sound\nThat saved a wretch like me\nI once was lost, but now am found\nWas blind, but now I see' },
  { short: '’Twas grace that taught my heart to fear', badge: 'V2', tag: 'VERSE 2', text: '’Twas grace that taught my heart to fear\nAnd grace my fears relieved\nHow precious did that grace appear\nThe hour I first believed' },
  { short: 'Through many dangers, toils and snares', badge: 'V3', tag: 'VERSE 3', text: 'Through many dangers, toils and snares\nI have already come\n’Tis grace hath brought me safe thus far\nAnd grace will lead me home' },
  { short: 'Psalm 23:1 · KJV', badge: 'PS', tag: 'PSALMS 23:1 · KJV', ref: 'Psalms 23:1 KJV', text: 'The LORD is my shepherd;\nI shall not want.' },
];
