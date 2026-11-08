import { combineRgb } from '@companion-module/base';

const WHITE = combineRgb(255, 255, 255);
const DARK = combineRgb(30, 32, 38);
const button = (category, name, text, steps, feedbacks = [], extra = {}) => ({
  type: 'button',
  category,
  name,
  style: { text, size: 'auto', color: WHITE, bgcolor: DARK, ...extra },
  steps,
  feedbacks,
});
const press = (actionId, options = {}) => [{ down: [{ actionId, options }], up: [] }];

export function getPresets() {
  const p = {};
  p.next = button('Slides', 'Next slide', 'NEXT\\n$(aethercast:next_label)', press('next_slide'), [], { bgcolor: combineRgb(76, 141, 240) });
  p.prev = button('Slides', 'Previous slide', 'PREV', press('prev_slide'));
  p.live = button('Slides', 'Live slide', '$(aethercast:slide_label)\\n$(aethercast:slide_number)/$(aethercast:slide_count)', press('next_slide'));
  p.clear = button('Slides', 'Clear text', 'CLEAR\\nTEXT', press('clear_text', { mode: 'toggle' }), [{ feedbackId: 'text_cleared', options: {} }]);
  p.black = button('Slides', 'Black screen', 'BLACK', press('black', { mode: 'toggle' }), [{ feedbackId: 'black', options: {} }]);
  for (let i = 1; i <= 8; i++) {
    p[`pvw${i}`] = button('Switcher', `Preview input ${i}`, `PVW\\n${i}`, press('preview', { input: i }), [
      { feedbackId: 'program_input', options: { input: i } },
      { feedbackId: 'preview_input', options: { input: i } },
    ]);
    p[`pgm${i}`] = button('Switcher', `Cut input ${i} to air`, `PGM\\n${i}`, press('program', { input: i }), [
      { feedbackId: 'program_input', options: { input: i } },
    ]);
  }
  p.cut = button('Switcher', 'CUT', 'CUT', press('cut'));
  p.auto = button('Switcher', 'AUTO', 'AUTO', press('auto'));
  p.ftb = button('Switcher', 'Fade to black', 'FTB', press('ftb', { mode: 'toggle' }), [{ feedbackId: 'ftb', options: {} }]);
  for (let n = 1; n <= 4; n++) {
    p[`ovl${n}`] = button('Overlays', `Overlay ${n}`, `DSK ${n}`, press('overlay', { number: n, mode: 'toggle' }), [{ feedbackId: 'overlay_on', options: { number: n } }]);
  }
  p.ovlclear = button('Overlays', 'Clear all overlays', 'CLEAR\\nALL', press('overlays_clear'));
  p.timer = button('Stage', 'Timer (start / pause)', '$(aethercast:timer_title)\\n$(aethercast:timer)', [
    { down: [{ actionId: 'timer_start', options: {} }], up: [] },
    { down: [{ actionId: 'timer_pause', options: {} }], up: [] },
  ], [{ feedbackId: 'timer_warning', options: {} }, { feedbackId: 'timer_overtime', options: {} }]);
  p.reset = button('Stage', 'Timer reset', 'RESET\\nTIMER', press('timer_reset'));
  p.wrap = button('Stage', 'Message: wrap up', 'WRAP\\nUP', press('stage_message', { text: 'Please wrap up' }));
  p.msgclear = button('Stage', 'Clear stage message', 'CLEAR\\nMSG', press('stage_message_clear'));
  p.rec = button('Output', 'Start recording', 'REC', press('record', { mode: 'start' }), [{ feedbackId: 'recording', options: {} }]);
  return p;
}
