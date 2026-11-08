import { onArg } from './api.js';

const MODE = {
  type: 'dropdown', id: 'mode', label: 'Action', default: 'toggle',
  choices: [{ id: 'toggle', label: 'Toggle' }, { id: 'on', label: 'On' }, { id: 'off', label: 'Off' }],
};
const NUMBER = (id, label, def = 1) => ({ type: 'number', id, label, default: def, min: 1, max: 999 });

export function getActions(self) {
  const simple = (name, cmd) => ({ name, options: [], callback: () => self.send(cmd) });
  return {
    next_slide: simple('Slides: next', 'slide.next'),
    prev_slide: simple('Slides: previous', 'slide.prev'),
    goto_slide: {
      name: 'Slides: go to slide number', options: [NUMBER('slide', 'Slide number')],
      callback: (a) => self.send('slide.goto', { index: a.options.slide - 1 }),
    },
    goto_item: {
      name: 'Service: take item live', options: [NUMBER('item', 'Item number in the service')],
      callback: (a) => self.send('item.goto', { index: a.options.item - 1 }),
    },
    clear_text: { name: 'Slides: clear text', options: [MODE], callback: (a) => self.send('text.clear', onArg(a.options.mode)) },
    black: { name: 'Slides: black screen', options: [MODE], callback: (a) => self.send('screen.black', onArg(a.options.mode)) },
    cut: simple('Switcher: CUT', 'switcher.cut'),
    auto: simple('Switcher: AUTO transition', 'switcher.auto'),
    preview: {
      name: 'Switcher: input to preview', options: [NUMBER('input', 'Input number')],
      callback: (a) => self.send('switcher.preview', { input: a.options.input }),
    },
    program: {
      name: 'Switcher: cut input to program', options: [NUMBER('input', 'Input number')],
      callback: (a) => self.send('switcher.cut', { input: a.options.input }),
    },
    ftb: { name: 'Switcher: fade to black', options: [MODE], callback: (a) => self.send('switcher.ftb', onArg(a.options.mode)) },
    overlay: {
      name: 'Overlay: on / off', options: [NUMBER('number', 'Overlay number'), MODE],
      callback: (a) => self.send('overlay.toggle', { number: a.options.number, ...onArg(a.options.mode) }),
    },
    overlays_clear: simple('Overlay: clear all', 'overlay.clear'),
    stage_message: {
      name: 'Stage: send message',
      options: [{ type: 'textinput', id: 'text', label: 'Message', default: 'Please wrap up', useVariables: true }],
      callback: async (a) => self.send('stage.message', { text: await self.parseVariablesInString(a.options.text) }),
    },
    stage_message_clear: { name: 'Stage: clear message', options: [], callback: () => self.send('stage.message', { text: '' }) },
    timer_start: simple('Timer: start', 'timer.start'),
    timer_pause: simple('Timer: pause', 'timer.pause'),
    timer_reset: simple('Timer: reset', 'timer.reset'),
    timer_set: {
      name: 'Timer: set',
      options: [
        { type: 'number', id: 'minutes', label: 'Minutes', default: 30, min: 0, max: 600 },
        { type: 'dropdown', id: 'dir', label: 'Direction', default: 'down', choices: [{ id: 'down', label: 'Count down' }, { id: 'up', label: 'Count up' }] },
      ],
      callback: (a) => self.send('timer.set', { minutes: a.options.minutes, countDown: a.options.dir === 'down' }),
    },
    record: {
      name: 'Recording: start / stop',
      options: [{ type: 'dropdown', id: 'mode', label: 'Action', default: 'start', choices: [{ id: 'start', label: 'Start' }, { id: 'stop', label: 'Stop' }] }],
      callback: (a) => self.send(a.options.mode === 'stop' ? 'record.stop' : 'record.start'),
    },
    stream: {
      name: 'Stream: start / stop',
      options: [{ type: 'dropdown', id: 'mode', label: 'Action', default: 'start', choices: [{ id: 'start', label: 'Go live' }, { id: 'stop', label: 'End stream' }] }],
      callback: (a) => self.send(a.options.mode === 'stop' ? 'stream.stop' : 'stream.start'),
    },
    custom: {
      name: 'Advanced: send any AetherLink command',
      options: [
        { type: 'textinput', id: 'cmd', label: 'Command (e.g. timer.set)', default: 'slide.next' },
        { type: 'textinput', id: 'args', label: 'Arguments as JSON', default: '{}' },
      ],
      callback: (a) => {
        let args = {};
        try {
          args = JSON.parse(a.options.args || '{}');
        } catch {
          self.log('warn', 'Arguments must be JSON, like {"minutes": 5}');
          return;
        }
        self.send(a.options.cmd, args);
      },
    },
  };
}
