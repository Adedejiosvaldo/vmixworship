// Song model helpers. Pure module (no DOM).
// A song stores its lyrics as plain text so it is easy to paste and edit:
//
//   Verse 1
//   When peace like a river attendeth my way
//
//   Chorus
//   It is well, it is well with my soul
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

/** A line holding only "//" starts the second language (Mac PresentationSlide.languages). */
export function splitLanguages(text) {
  const lines = String(text ?? '').split('\n');
  const at = lines.findIndex((l) => l.trim() === '//');
  if (at < 0) return { first: String(text ?? ''), second: '' };
  return { first: lines.slice(0, at).join('\n').trim(), second: lines.slice(at + 1).join('\n').trim() };
}

/** Both languages as plain lines, for places with no room to style them. */
export function plainText(text) {
  const { first, second } = splitLanguages(text);
  return second ? `${first}\n${second}` : first;
}

/** Turn a song into slides, splitting long sections into chunks of `maxLines`. */
export function songToSlides(song, maxLines = 4) {
  const slides = [];
  for (const section of parseLyrics(song.lyrics)) {
    // Split evenly (5 lines -> 3 + 2, not 4 + 1) so no slide is left with one stray line.
    // Two languages are split at the same places, so each slide has both.
    const { first, second } = splitLanguages(section.lines.join('\n'));
    const [one, two] = [first, second].map((t) => (t ? t.split('\n') : []));
    const chunks = Math.ceil(Math.max(one.length, two.length) / maxLines);
    const part = (all, i) => all.slice(i * Math.ceil(all.length / chunks), (i + 1) * Math.ceil(all.length / chunks));
    for (let i = 0; i < chunks; i++) {
      const lines = part(one, i);
      const other = part(two, i);
      if (other.length) lines.push('//', ...other);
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

// Hymns in the public domain, so the app can be shared freely.
const SEED = 
[
  {
    "title": "Amazing Grace",
    "author": "John Newton",
    "key": "G",
    "tempo": 72,
    "ccli": "",
    "sections": [
      {
        "type": "Verse",
        "number": 1,
        "lyrics": "Amazing grace, how sweet the sound\nThat saved a wretch like me\nI once was lost, but now am found\nWas blind, but now I see"
      },
      {
        "type": "Verse",
        "number": 2,
        "lyrics": "'Twas grace that taught my heart to fear\nAnd grace my fears relieved\nHow precious did that grace appear\nThe hour I first believed"
      },
      {
        "type": "Verse",
        "number": 3,
        "lyrics": "Through many dangers, toils and snares\nI have already come\n'Tis grace hath brought me safe thus far\nAnd grace will lead me home"
      },
      {
        "type": "Verse",
        "number": 4,
        "lyrics": "The Lord has promised good to me\nHis word my hope secures\nHe will my shield and portion be\nAs long as life endures"
      },
      {
        "type": "Verse",
        "number": 5,
        "lyrics": "When we've been there ten thousand years\nBright shining as the sun\nWe've no less days to sing God's praise\nThan when we'd first begun"
      }
    ]
  },
  {
    "title": "It Is Well with My Soul",
    "author": "Horatio G. Spafford / Philip P. Bliss",
    "key": "C",
    "tempo": 66,
    "ccli": "",
    "sections": [
      {
        "type": "Verse",
        "number": 1,
        "lyrics": "When peace like a river attendeth my way\nWhen sorrows like sea billows roll\nWhatever my lot, Thou hast taught me to say\nIt is well, it is well with my soul"
      },
      {
        "type": "Chorus",
        "number": 1,
        "lyrics": "It is well (it is well)\nWith my soul (with my soul)\nIt is well, it is well with my soul"
      },
      {
        "type": "Verse",
        "number": 2,
        "lyrics": "Though Satan should buffet, though trials should come\nLet this blest assurance control\nThat Christ has regarded my helpless estate\nAnd hath shed His own blood for my soul"
      },
      {
        "type": "Verse",
        "number": 3,
        "lyrics": "My sin, oh, the bliss of this glorious thought\nMy sin, not in part but the whole\nIs nailed to the cross, and I bear it no more\nPraise the Lord, praise the Lord, O my soul"
      },
      {
        "type": "Verse",
        "number": 4,
        "lyrics": "And Lord, haste the day when my faith shall be sight\nThe clouds be rolled back as a scroll\nThe trump shall resound, and the Lord shall descend\nEven so, it is well with my soul"
      }
    ]
  },
  {
    "title": "Holy, Holy, Holy",
    "author": "Reginald Heber / John B. Dykes",
    "key": "D",
    "tempo": 84,
    "ccli": "",
    "sections": [
      {
        "type": "Verse",
        "number": 1,
        "lyrics": "Holy, holy, holy! Lord God Almighty!\nEarly in the morning our song shall rise to Thee\nHoly, holy, holy! Merciful and mighty!\nGod in three Persons, blessed Trinity!"
      },
      {
        "type": "Verse",
        "number": 2,
        "lyrics": "Holy, holy, holy! All the saints adore Thee\nCasting down their golden crowns around the glassy sea\nCherubim and seraphim falling down before Thee\nWhich wert, and art, and evermore shalt be"
      },
      {
        "type": "Verse",
        "number": 3,
        "lyrics": "Holy, holy, holy! Though the darkness hide Thee\nThough the eye of sinful man Thy glory may not see\nOnly Thou art holy; there is none beside Thee\nPerfect in power, in love, and purity"
      },
      {
        "type": "Verse",
        "number": 4,
        "lyrics": "Holy, holy, holy! Lord God Almighty!\nAll Thy works shall praise Thy name, in earth, and sky, and sea\nHoly, holy, holy! Merciful and mighty!\nGod in three Persons, blessed Trinity!"
      }
    ]
  },
  {
    "title": "Come, Thou Fount of Every Blessing",
    "author": "Robert Robinson",
    "key": "D",
    "tempo": 88,
    "ccli": "",
    "sections": [
      {
        "type": "Verse",
        "number": 1,
        "lyrics": "Come, Thou Fount of every blessing\nTune my heart to sing Thy grace\nStreams of mercy, never ceasing\nCall for songs of loudest praise\nTeach me some melodious sonnet\nSung by flaming tongues above\nPraise the mount, I'm fixed upon it\nMount of Thy redeeming love"
      },
      {
        "type": "Verse",
        "number": 2,
        "lyrics": "Here I raise my Ebenezer\nHither by Thy help I'm come\nAnd I hope, by Thy good pleasure\nSafely to arrive at home\nJesus sought me when a stranger\nWandering from the fold of God\nHe, to rescue me from danger\nInterposed His precious blood"
      },
      {
        "type": "Verse",
        "number": 3,
        "lyrics": "O to grace how great a debtor\nDaily I'm constrained to be\nLet Thy goodness, like a fetter\nBind my wandering heart to Thee\nProne to wander, Lord, I feel it\nProne to leave the God I love\nHere's my heart, O take and seal it\nSeal it for Thy courts above"
      }
    ]
  },
  {
    "title": "Be Thou My Vision",
    "author": "Irish hymn, tr. Mary E. Byrne / Eleanor H. Hull",
    "key": "Eb",
    "tempo": 76,
    "ccli": "",
    "sections": [
      {
        "type": "Verse",
        "number": 1,
        "lyrics": "Be Thou my Vision, O Lord of my heart\nNaught be all else to me, save that Thou art\nThou my best Thought, by day or by night\nWaking or sleeping, Thy presence my light"
      },
      {
        "type": "Verse",
        "number": 2,
        "lyrics": "Be Thou my Wisdom, and Thou my true Word\nI ever with Thee and Thou with me, Lord\nThou my great Father, I Thy true son\nThou in me dwelling, and I with Thee one"
      },
      {
        "type": "Verse",
        "number": 3,
        "lyrics": "Riches I heed not, nor man's empty praise\nThou mine inheritance, now and always\nThou and Thou only, first in my heart\nHigh King of Heaven, my Treasure Thou art"
      },
      {
        "type": "Verse",
        "number": 4,
        "lyrics": "High King of Heaven, my victory won\nMay I reach Heaven's joys, O bright Heaven's Sun!\nHeart of my own heart, whatever befall\nStill be my Vision, O Ruler of all"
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
  // Every word, in any order; punctuation and accents don't matter.
  const plain = (t) => String(t ?? '').normalize('NFD').replace(/[\u0300-\u036f'’‘]/g, '').toLowerCase().replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
  const q = plain(query);
  if (!q) return songs;
  const words = q.split(' ');
  const hits = songs.map((s) => ({ s, title: plain(s.title), all: plain(`${s.title} ${s.author} ${s.ccli} ${s.lyrics}`) }))
    .filter((h) => words.every((w) => h.all.includes(w)));
  // The closest first: the title, then the exact line, then the rest.
  const rank = (h) => (h.title.includes(q) ? 0 : h.all.includes(q) ? 1 : 2);
  return hits.sort((a, b) => rank(a) - rank(b)).map((h) => h.s);
}
