// Looks up quoted verses away from the video: building the index takes a moment.
import { QuoteIndex } from './spoken.js';

let index;
onmessage = ({ data }) => {
  if (data.verses) index = new QuoteIndex(data.verses);
  else postMessage({ id: data.id, match: index?.match(data.text) || null });
};
