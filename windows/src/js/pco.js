// Planning Center Services: turn a plan into the shared service format
// (docs/FORMAT.md). Pure functions here; requests go through the native side,
// which keeps the access token out of the web page.

const SECTION = /^\s*(verse|chorus|pre[- ]?chorus|bridge|tag|intro|outro|ending|interlude|refrain|vamp|instrumental)\s*(\d+)?\s*:?\s*$/i;
const TYPES = { verse: 'Verse', chorus: 'Chorus', prechorus: 'Pre-Chorus', bridge: 'Bridge', tag: 'Tag', intro: 'Intro', outro: 'Outro' };

/**
 * Planning Center lyrics -> shared-format sections.
 * Section headers like "VERSE 1" or "Chorus:" start a section; blank lines split
 * stanzas; chords in brackets ([G], [D/F#]) and instrumental sections are dropped.
 */
export function parsePcoLyrics(text) {
  const sections = [];
  let current = null;
  let skip = false;
  const verseCount = { n: 0 };
  const push = () => {
    if (current && current.lines.length && !skip) {
      sections.push({ type: current.type, number: current.number, lyrics: current.lines.join('\n') });
    }
    current = null;
  };
  for (const raw of String(text || '').replace(/\r/g, '').split('\n')) {
    const line = raw.replace(/\[[^\]]*\]/g, '').replace(/\s{2,}/g, ' ').trim();
    const m = line.match(SECTION);
    if (m) {
      push();
      const word = m[1].toLowerCase().replace(/[- ]/g, '');
      skip = ['interlude', 'instrumental', 'vamp'].includes(word);
      const type = TYPES[word] || (word === 'ending' ? 'Outro' : word === 'refrain' ? 'Chorus' : 'Verse');
      current = { type, number: m[2] ? Number(m[2]) : 0, named: true, lines: [] };
      continue;
    }
    if (!line) {
      // A blank line inside a named section keeps the name (long sections); an unnamed one ends.
      if (current?.lines.length) {
        const { type, number, named } = current;
        push();
        if (named) current = { type, number, named, lines: [] };
      }
      continue;
    }
    if (!current) {
      verseCount.n++;
      skip = false;
      current = { type: 'Verse', number: verseCount.n, lines: [] };
    }
    current.lines.push(line);
  }
  push();
  return sections;
}

/** JSON:API response for a plan's items (with included songs/arrangements) -> service file. */
export function planToService(plan, itemsResponse, { serviceTypeName = '' } = {}) {
  const included = new Map((itemsResponse.included || []).map((r) => [`${r.type}:${r.id}`, r]));
  const items = [];
  const sorted = [...(itemsResponse.data || [])].sort((a, b) => (a.attributes?.sequence ?? 0) - (b.attributes?.sequence ?? 0));
  for (const item of sorted) {
    const a = item.attributes || {};
    const type = a.item_type;
    const title = String(a.title || '').trim();
    if (type === 'song') {
      const songRef = item.relationships?.song?.data;
      const arrRef = item.relationships?.arrangement?.data;
      const song = songRef ? included.get(`Song:${songRef.id}`) : null;
      const arrangement = arrRef ? included.get(`Arrangement:${arrRef.id}`) : null;
      const sections = parsePcoLyrics(arrangement?.attributes?.lyrics || '');
      items.push({
        type: 'song',
        title: song?.attributes?.title || title,
        song: {
          // Same id on Mac and Windows for the same Planning Center song.
          id: songRef ? `pco-song-${songRef.id}` : undefined,
          title: song?.attributes?.title || title || 'Untitled song',
          author: song?.attributes?.author || '',
          key: a.key_name || arrangement?.attributes?.chord_chart_key || '',
          tempo: Math.round(Number(arrangement?.attributes?.bpm) || 0),
          ccli: song?.attributes?.ccli_number ? String(song.attributes.ccli_number) : '',
          sections,
        },
      });
    } else if (type === 'item' && title) {
      const description = String(a.description || '').replace(/<[^>]+>/g, '').trim();
      items.push({ type: 'slides', title, slides: [{ label: 'Slide 1', text: description ? `${title}\n${description}` : title }] });
    }
    // Headers and media items aren't slides.
  }
  const p = plan?.attributes || {};
  return {
    format: 'aethercast.service',
    version: 1,
    title: [p.title || p.dates || 'Plan', serviceTypeName && `(${serviceTypeName})`].filter(Boolean).join(' '),
    date: (p.sort_date || '').slice(0, 10),
    createdBy: 'Planning Center import',
    items,
  };
}

export function planLabel(plan) {
  const p = plan.attributes || {};
  return [p.dates, p.title || p.series_title].filter(Boolean).join(' · ') || `Plan ${plan.id}`;
}
