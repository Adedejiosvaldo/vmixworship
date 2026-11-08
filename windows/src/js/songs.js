// Song model helpers. Pure module (no DOM).
// A song stores its lyrics as plain text so it is easy to paste and edit:
//
//   Verse 1
//   You are here, moving in our midst
//
//   Chorus
//   Way Maker, Miracle Worker
//
// Blank lines separate sections; an optional first line names the section.

const SECTION_RE = /^(verse|chorus|pre-?chorus|bridge|tag|intro|outro|ending|interlude|refrain)\s*(\d+)?\s*:?$/i;

/** Song ids are UUIDs so the Mac and Windows apps agree on them. */
export function songId() {
  return globalThis.crypto.randomUUID().toUpperCase();
}

export function isUuid(id) {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(String(id || ''));
}

/**
 * A UUID derived from any string (e.g. a Planning Center song id), identical in
 * the Mac app (Interchange.uuid), so both apps give the same song the same id.
 * Two 64-bit FNV-1a hashes of the UTF-8 text ("" and "x" prefixes), version 5 style bits.
 */
export function stableUuid(text) {
  const fnv = (str) => {
    let h = 0xcbf29ce484222325n;
    for (const b of new TextEncoder().encode(str)) {
      h ^= BigInt(b);
      h = (h * 0x100000001b3n) & 0xffffffffffffffffn;
    }
    return h;
  };
  const hex = fnv(String(text)).toString(16).padStart(16, '0') + fnv(`x${text}`).toString(16).padStart(16, '0');
  const bytes = hex.match(/../g).map((x) => parseInt(x, 16));
  bytes[6] = (bytes[6] & 0x0f) | 0x50;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const h = bytes.map((b) => b.toString(16).padStart(2, '0')).join('').toUpperCase();
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
}

export function uid() {
  return Math.random().toString(36).slice(2, 10) + Date.now().toString(36).slice(-4);
}

/** "Verse 1\nline\nline\n\nChorus\nline" -> [{ label, lines }] */
export function parseLyrics(text) {
  const blocks = String(text).replace(/\r/g, '').split(/\n\s*\n/).map((b) => b.trim()).filter(Boolean);
  const counts = {};
  return blocks.map((block) => {
    const lines = block.split('\n').map((l) => l.trim()).filter(Boolean);
    let label = '';
    const m = lines[0].match(SECTION_RE);
    if (m) {
      lines.shift();
      const name = m[1].replace(/^pre-?chorus$/i, 'Pre-Chorus');
      label = name[0].toUpperCase() + name.slice(1).toLowerCase() + (m[2] ? ` ${m[2]}` : '');
      if (/^pre-chorus$/i.test(name)) label = 'Pre-Chorus' + (m[2] ? ` ${m[2]}` : '');
    }
    if (!label) {
      counts.Verse = (counts.Verse || 0) + 1;
      label = `Verse ${counts.Verse}`;
    }
    return { label, lines };
  }).filter((s) => s.lines.length);
}

/** Turn a song into slides, splitting long sections into chunks of `maxLines`. */
export function songToSlides(song, maxLines = 4) {
  const slides = [];
  for (const section of parseLyrics(song.lyrics)) {
    // Split evenly (5 lines -> 3 + 2, not 4 + 1) so no slide is left with one stray line.
    const chunks = Math.ceil(section.lines.length / maxLines);
    const per = Math.ceil(section.lines.length / chunks);
    for (let i = 0; i < chunks; i++) {
      const lines = section.lines.slice(i * per, (i + 1) * per);
      slides.push({
        label: chunks > 1 ? `${section.label} (${i + 1}/${chunks})` : section.label,
        text: lines.join('\n'),
      });
    }
  }
  return slides;
}

export function sectionBadge(label) {
  const l = label.toLowerCase();
  if (l.startsWith('pre')) return 'PC';
  const n = (label.match(/\d+/) || [''])[0];
  return (l[0] || '?').toUpperCase() + n;
}

function toLyrics(sections) {
  return sections.map((s) => `${s.type}${s.number > 1 || s.type === 'Verse' ? ' ' + s.number : ''}\n${s.lyrics}`).join('\n\n');
}

const SEED = 
[
  {
    "title": "Way Maker",
    "author": "Osinachi Kalu Okoro Egbu (Sinach)",
    "key": "E",
    "tempo": 68,
    "ccli": "7115744",
    "sections": [
      {
        "type": "Verse",
        "number": 1,
        "lyrics": "You are here, moving in our midst\nI worship You, I worship You\nYou are here, working in this place\nI worship You, I worship You"
      },
      {
        "type": "Chorus",
        "number": 1,
        "lyrics": "(You are) Way Maker, Miracle Worker\nPromise Keeper, Light in the darkness\nMy God, that is who You are"
      },
      {
        "type": "Verse",
        "number": 2,
        "lyrics": "You are here, touching every heart\nI worship You, I worship You\nYou are here, healing every heart\nI worship You, I worship You"
      },
      {
        "type": "Bridge",
        "number": 1,
        "lyrics": "Even when I don't see it, You're working\nEven when I don't feel it, You're working\nYou never stop, You never stop working\nYou never stop, You never stop working"
      },
      {
        "type": "Tag",
        "number": 1,
        "lyrics": "That is who You are\nThat is who You are\nThat is who You are\nMy God, that is who You are"
      }
    ]
  },
  {
    "title": "10,000 Reasons (Bless The Lord)",
    "author": "Matt Redman / Jonas Myrin",
    "key": "G",
    "tempo": 73,
    "ccli": "6016351",
    "sections": [
      {
        "type": "Chorus",
        "number": 1,
        "lyrics": "Bless the Lord, O my soul, O my soul\nWorship His holy name\nSing like never before, O my soul\nI'll worship Your holy name"
      },
      {
        "type": "Verse",
        "number": 1,
        "lyrics": "The sun comes up, it's a new day dawning\nIt's time to sing Your song again\nWhatever may pass, and whatever lies before me\nLet me be singing when the evening comes"
      },
      {
        "type": "Verse",
        "number": 2,
        "lyrics": "You're rich in love, and You're slow to anger\nYour name is great, and Your heart is kind\nFor all Your goodness I will keep on singing\nTen thousand reasons for my heart to find"
      },
      {
        "type": "Verse",
        "number": 3,
        "lyrics": "And on that day when my strength is failing\nThe end draws near and my time has come\nStill my soul will sing Your praise unending\nTen thousand years and then forevermore"
      }
    ]
  },
  {
    "title": "Goodness of God",
    "author": "Jenn Johnson / Ed Cash / Jason Ingram",
    "key": "Ab",
    "tempo": 70,
    "ccli": "7117726",
    "sections": [
      {
        "type": "Verse",
        "number": 1,
        "lyrics": "I love You Lord, for Your mercy never fails me\nAll my days I've been held in Your hands\nFrom the moment that I wake up until I lay my head\nOh, I will sing of the goodness of God"
      },
      {
        "type": "Chorus",
        "number": 1,
        "lyrics": "'Cause all my life You have been faithful\nAnd all my life You have been so, so good\nWith every breath that I am able\nOh, I will sing of the goodness of God"
      },
      {
        "type": "Verse",
        "number": 2,
        "lyrics": "I love Your voice, You have led me through the fire\nIn darkest night You are close like no other\nI've known You as a father, I've known You as a friend\nAnd I have lived in the goodness of God"
      },
      {
        "type": "Bridge",
        "number": 1,
        "lyrics": "Your goodness is running after, it's running after me\nYour goodness is running after, it's running after me\nWith my life laid down, I'm surrendered now\nI give You everything\nYour goodness is running after, it's running after me"
      }
    ]
  },
  {
    "title": "Amazing Grace (My Chains Are Gone)",
    "author": "John Newton / Chris Tomlin / Louie Giglio",
    "key": "E",
    "tempo": 64,
    "ccli": "4768151",
    "sections": [
      {
        "type": "Verse",
        "number": 1,
        "lyrics": "Amazing grace, how sweet the sound\nThat saved a wretch like me\nI once was lost, but now I'm found\nWas blind, but now I see"
      },
      {
        "type": "Verse",
        "number": 2,
        "lyrics": "'Twas grace that taught my heart to fear\nAnd grace my fears relieved\nHow precious did that grace appear\nThe hour I first believed"
      },
      {
        "type": "Chorus",
        "number": 1,
        "lyrics": "My chains are gone, I've been set free\nMy God, my Savior has ransomed me\nAnd like a flood His mercy reigns\nUnending love, amazing grace"
      },
      {
        "type": "Verse",
        "number": 3,
        "lyrics": "The Lord has promised good to me\nHis word my hope secures\nHe will my shield and portion be\nAs long as life endures"
      }
    ]
  },
  {
    "title": "What A Beautiful Name",
    "author": "Ben Fielding / Brooke Ligertwood",
    "key": "D",
    "tempo": 68,
    "ccli": "7068424",
    "sections": [
      {
        "type": "Verse",
        "number": 1,
        "lyrics": "You were the Word at the beginning\nOne with God the Lord Most High\nYour hidden glory in creation\nNow revealed in You our Christ"
      },
      {
        "type": "Chorus",
        "number": 1,
        "lyrics": "What a beautiful Name it is, what a beautiful Name it is\nThe Name of Jesus Christ my King\nWhat a beautiful Name it is, nothing compares to this\nWhat a beautiful Name it is, the Name of Jesus"
      },
      {
        "type": "Bridge",
        "number": 1,
        "lyrics": "Death could not hold You, the veil tore before You\nYou silence the boast of sin and grave\nThe heavens are roaring the praise of Your glory\nFor You are raised to life again"
      }
    ]
  }
];

export function defaultSongs() {
  return SEED.map((s) => ({
    id: songId(), title: s.title, author: s.author, key: s.key, tempo: s.tempo, ccli: s.ccli,
    lyrics: toLyrics(s.sections),
  }));
}

export function searchSongs(songs, query) {
  const q = query.trim().toLowerCase();
  if (!q) return songs;
  return songs.filter((s) => `${s.title}\n${s.author}\n${s.lyrics}`.toLowerCase().includes(q));
}
