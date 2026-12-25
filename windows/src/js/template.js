/** A Sunday service to fill in (the Mac's Sunday Template): a welcome, two songs, a reading and the sermon. */
export function sundayService(songs, verses, uid) {
  return [
    { id: uid(), type: 'text', title: 'Welcome', slides: ['Welcome\nThe service will begin shortly'] },
    ...songs.slice(0, 2).map((s) => ({ id: uid(), type: 'song', songId: s.id })),
    ...(verses.length ? [{ id: uid(), type: 'scripture', ref: 'Genesis 1:1-3', translation: 'KJV', verses }] : []),
    { id: uid(), type: 'text', title: 'Sermon', slides: ['Sermon title', 'Point 1', 'Point 2'], sermon: true },
  ];
}
