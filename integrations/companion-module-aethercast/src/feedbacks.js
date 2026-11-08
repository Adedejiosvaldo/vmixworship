import { combineRgb } from '@companion-module/base';
import { timerSecondsNow } from './api.js';

const RED = { bgcolor: combineRgb(229, 50, 45), color: combineRgb(255, 255, 255) };
const GREEN = { bgcolor: combineRgb(34, 164, 84), color: combineRgb(255, 255, 255) };
const AMBER = { bgcolor: combineRgb(242, 163, 58), color: combineRgb(0, 0, 0) };
const NUMBER = (id, label) => ({ type: 'number', id, label, default: 1, min: 1, max: 999 });

export function getFeedbacks(self) {
  const s = () => self.state;
  const bool = (name, style, options, test) => ({ type: 'boolean', name, defaultStyle: style, options, callback: (fb) => Boolean(test(fb.options)) });
  return {
    program_input: bool('Switcher: input is on program', RED, [NUMBER('input', 'Input')], (o) => s()?.switcher?.program === o.input),
    preview_input: bool('Switcher: input is on preview', GREEN, [NUMBER('input', 'Input')], (o) => s()?.switcher?.preview === o.input && s()?.switcher?.program !== o.input),
    overlay_on: bool('Overlay is on', AMBER, [NUMBER('number', 'Overlay')], (o) => s()?.switcher?.overlays?.find((x) => x.number === o.number)?.on),
    ftb: bool('Switcher: faded to black', RED, [], () => s()?.switcher?.ftb),
    text_cleared: bool('Slides: text cleared', RED, [], () => s()?.presentation?.clear),
    black: bool('Slides: black screen', RED, [], () => s()?.presentation?.black),
    item_live: bool('Service: item is live', RED, [NUMBER('item', 'Item number')], (o) => s()?.presentation?.item?.index === o.item - 1),
    recording: bool('Recording', RED, [], () => s()?.output?.recording),
    streaming: bool('Streaming', RED, [], () => s()?.output?.streaming),
    timer_warning: bool('Timer: last minute', AMBER, [], () => {
      const t = s()?.stage?.timer;
      const v = timerSecondsNow(s(), Date.now() - self.stateAt);
      return t?.countDown && v >= 0 && v < 60;
    }),
    timer_overtime: bool('Timer: over time', RED, [], () => s()?.stage?.timer?.countDown && timerSecondsNow(s(), Date.now() - self.stateAt) < 0),
  };
}
