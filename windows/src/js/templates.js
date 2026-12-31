// Slide templates: ready-made slides for the moments every service has. Each is an ordinary
// order-of-service entry with its own background and words, so everything can be changed after.
// Our own designs, drawn with AetherCast's art and backgrounds. No picture files.
import { artwork, artworkStyle } from './artwork.js';

/** The art's own font and position, with the first line large (`lead`). */
const onArt = (id, seed, palette, style) => ({
  bg: artwork(id, seed, palette),
  style: { scale: 1, bold: true, ...artworkStyle(id), lead: true, ...style },
});
const on = (bg, style) => ({ bg, style: { font: '', scale: 1, bold: true, align: 'center', vertical: 'middle', lead: true, ...style } });
const slides = (title, ...text) => ({ type: 'text', title, slides: text });

export const TEMPLATES = [
  { id: 'welcome', name: 'Welcome', entry: slides('Welcome', 'Welcome\nWe’re glad you’re here'), ...onArt('stainedLight', 3, 1) },
  { id: 'soon', name: 'Starting Soon', entry: { type: 'countdown', minutes: 5, text: 'We’ll begin shortly' }, ...onArt('heavens', 7, 0, { align: 'center', lead: false }) },
  { id: 'series', name: 'Sermon Title', entry: slides('Sermon Title', 'Sermon title\nSpeaker’s name'), ...onArt('mendedGold', 5, 0, { scale: 1.1 }) },
  { id: 'point', name: 'Sermon Points', entry: { ...slides('Sermon', 'First point\nA line to remember', 'Second point\nA line to remember', 'Third point\nA line to remember'), sermon: true }, ...on('quietSlate', { font: 'Georgia', align: 'left' }) },
  { id: 'week', name: 'This Week', entry: { ...slides('This Week', 'Bible study\nWednesday, 6:30 pm', 'Prayer meeting\nFriday, 7:00 pm', 'Choir practice\nSaturday, 4:00 pm'), autoAdvance: 8 }, ...onArt('indigoCloth', 4, 0) },
  { id: 'prayer', name: 'Prayer', entry: slides('Prayer', 'Let us pray'), ...on('morningMist', { font: 'Constantia', bold: false, scale: 1.1 }) },
  { id: 'giving', name: 'Giving', entry: slides('Giving', 'Giving\nThank you for your generosity'), ...onArt('harvest', 6, 0) },
  { id: 'communion', name: 'Communion', entry: slides('Communion', 'Communion\nDo this in remembrance of me'), ...onArt('veil', 5, 1) },
  { id: 'baptism', name: 'Baptism', entry: slides('Baptism', 'Baptism\nBuried with him, raised to new life'), ...onArt('livingWater', 8, 1) },
  { id: 'testimony', name: 'Testimony', entry: slides('Testimony', 'Testimony\nWhat has God done for you?'), ...on('heavenlyLight', { font: 'Gill Sans MT' }) },
  { id: 'birthday', name: 'Birthday', entry: slides('Birthday', 'Happy birthday\nName'), ...on('goldenBokeh', { font: 'Candara' }) },
  { id: 'dedication', name: 'Child Dedication', entry: slides('Child Dedication', 'Child dedication\nName'), ...onArt('oliveGrove', 5, 1) },
  { id: 'christmas', name: 'Christmas', entry: slides('Christmas', 'Unto us a child is born\nIsaiah 9:6'), ...on('starryNight', { font: 'Baskerville Old Face' }) },
  { id: 'easter', name: 'Easter', entry: slides('Easter', 'He is risen\nHe is risen indeed'), ...on('sunriseCross', { font: 'Palatino Linotype', vertical: 'top' }) },
  { id: 'goodbye', name: 'Goodbye', entry: slides('Goodbye', 'Go in peace\nSee you next Sunday'), ...onArt('heavens', 12, 1) },
];

/** A new order-of-service entry (without an id) from a template. */
export function entryFrom(template) {
  return structuredClone({ ...template.entry, bg: template.bg, style: template.style });
}
