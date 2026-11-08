// Bitfocus Companion module for AetherCast Studio (Mac and Windows).
// Talks to the app's AetherLink API: state over Server-Sent Events, commands over HTTP.
import { InstanceBase, InstanceStatus, Regex, runEntrypoint } from '@companion-module/base';
import { SseParser, baseUrl, stateToVariables, VARIABLES } from './api.js';
import { getActions } from './actions.js';
import { getFeedbacks } from './feedbacks.js';
import { getPresets } from './presets.js';

class AetherCastInstance extends InstanceBase {
  async init(config) {
    this.config = config;
    this.state = null;
    this.stateAt = 0;
    this.setActionDefinitions(getActions(this));
    this.setFeedbackDefinitions(getFeedbacks(this));
    this.setVariableDefinitions(VARIABLES.map(([variableId, name]) => ({ variableId, name })));
    this.setPresetDefinitions(getPresets());
    this.connect();
    // The stage timer counts on this side between state updates.
    this.tick = setInterval(() => {
      if (this.state?.stage?.timer?.running) {
        this.setVariableValues(stateToVariables(this.state, Date.now() - this.stateAt));
        this.checkFeedbacks('timer_warning', 'timer_overtime');
      }
    }, 1000);
  }

  async destroy() {
    clearInterval(this.tick);
    this.disconnect();
  }

  async configUpdated(config) {
    this.config = config;
    this.connect();
  }

  getConfigFields() {
    return [
      {
        type: 'static-text', id: 'info', width: 12, label: 'Setup',
        value: 'In AetherCast, open Settings › Phone remote (Windows) or Settings › Remote & Link (Mac), turn it on, and copy the address and PIN here.',
      },
      { type: 'textinput', id: 'host', label: 'Computer address (IP)', width: 6, default: '', regex: Regex.HOSTNAME },
      { type: 'number', id: 'port', label: 'Port', width: 3, default: 7420, min: 1, max: 65535 },
      { type: 'textinput', id: 'pin', label: 'PIN', width: 3, default: '' },
    ];
  }

  // ------------------------------------------------------------ connection

  disconnect() {
    this.abort?.abort();
    this.abort = null;
    clearTimeout(this.retry);
  }

  connect() {
    this.disconnect();
    const base = baseUrl(this.config);
    if (!base || !this.config.pin) {
      this.updateStatus(InstanceStatus.BadConfig, 'Enter the address and PIN');
      return;
    }
    const abort = new AbortController();
    this.abort = abort;
    this.updateStatus(InstanceStatus.Connecting);
    this.listen(`${base}/api/events?pin=${encodeURIComponent(this.config.pin)}`, abort.signal)
      .catch((e) => {
        if (abort.signal.aborted) return;
        this.updateStatus(InstanceStatus.ConnectionFailure, String(e.message || e));
      })
      .finally(() => {
        if (abort.signal.aborted) return;
        this.retry = setTimeout(() => this.connect(), 3000);
      });
  }

  async listen(url, signal) {
    const res = await fetch(url, { signal, headers: { accept: 'text/event-stream' } });
    if (res.status === 401) throw new Error('Wrong PIN');
    if (!res.ok || !res.body) throw new Error(`AetherCast answered ${res.status}`);
    this.updateStatus(InstanceStatus.Ok);
    const parser = new SseParser();
    const decoder = new TextDecoder();
    for await (const chunk of res.body) {
      for (const ev of parser.push(decoder.decode(chunk, { stream: true }))) {
        if (ev.event === 'state') this.applyState(ev.data);
      }
    }
    throw new Error('Connection closed');
  }

  applyState(json) {
    try {
      this.state = JSON.parse(json);
    } catch {
      return;
    }
    this.stateAt = Date.now();
    this.setVariableValues(stateToVariables(this.state));
    this.checkFeedbacks();
  }

  async send(cmd, args = {}) {
    const base = baseUrl(this.config);
    if (!base) return;
    try {
      const res = await fetch(`${base}/api/command?pin=${encodeURIComponent(this.config.pin || '')}`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ cmd, args }),
      });
      const body = await res.json().catch(() => ({}));
      if (!res.ok || body.ok === false) this.log('warn', `${cmd}: ${body.error || res.status}`);
    } catch (e) {
      this.log('error', `Couldn't reach AetherCast: ${e.message || e}`);
    }
  }
}

runEntrypoint(AetherCastInstance, []);
