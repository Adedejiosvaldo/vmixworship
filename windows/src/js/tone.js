// Tone and level for one microphone or source: low cut, three-band EQ, compressor and
// noise gate (Mac ChannelProcessing.swift, same frequencies and presets).

export const TONE_OFF = { lowCut: false, lowCutHz: 100, low: 0, mid: 0, high: 0, compressor: false, gate: false };
export const TONE_PRESETS = {
  Off: TONE_OFF,
  Speech: { lowCut: true, lowCutHz: 100, low: 0, mid: 2, high: 1, compressor: true, gate: true },
  Music: { ...TONE_OFF, lowCut: true, lowCutHz: 60 },
};

// Where the low cut sits makes no difference while it is off.
const same = (a, b) => Object.keys(TONE_OFF).every((k) => a[k] === b[k] || (k === 'lowCutHz' && !a.lowCut && !b.lowCut));
export const toneName = (t) => Object.keys(TONE_PRESETS).find((n) => same({ ...TONE_OFF, ...t }, TONE_PRESETS[n])) || 'Custom';

const switches = (t) => `${t.lowCut}|${t.compressor}|${t.gate}`;

/**
 * The processing for `tone`, ready to go between `input` and `output`. `connect` puts it in,
 * `disconnect` takes it out, and `update` moves the sliders without a click in the sound
 * (false when parts need switching in or out, so it has to be built again).
 */
export async function buildTone(ctx, input, output, tone) {
  const t = { ...TONE_OFF, ...tone };
  const nodes = [];
  const filter = (type, frequency, gain, q) => {
    const f = new BiquadFilterNode(ctx, { type, frequency, gain, Q: q });
    nodes.push(f);
    return f;
  };
  // Q is in dB for a low cut: -3 is flat, with no bump above the cut.
  const cut = t.lowCut && filter('highpass', t.lowCutHz, 0, -3.01);
  const low = filter('lowshelf', 120, t.low, 1);
  const mid = filter('peaking', 1000, t.mid, 0.92); // 1.5 octaves wide
  const high = filter('highshelf', 8000, t.high, 1);
  let gate;
  if (t.gate) {
    await ctx.audioWorklet.addModule(new URL('./gate-worklet.js', import.meta.url).href);
    gate = new AudioWorkletNode(ctx, 'gate');
    nodes.push(gate);
  }
  if (t.compressor) {
    // Chromium's compressor adds its own make-up gain, so none is added after it.
    nodes.push(new DynamicsCompressorNode(ctx, { threshold: -22, knee: 6, ratio: 3, attack: 0.005, release: 0.15 }));
  }
  const chain = [input, ...nodes, output];
  return {
    connect() { for (let i = 1; i < chain.length; i++) chain[i - 1].connect(chain[i]); },
    disconnect() {
      input.disconnect(chain[1]);
      nodes.forEach((n) => n.disconnect());
      gate?.port.postMessage('stop');
    },
    update(tone2) {
      const n = { ...TONE_OFF, ...tone2 };
      if (switches(n) !== switches(t)) return false;
      const set = (param, v) => param.setTargetAtTime(v, ctx.currentTime, 0.02);
      if (cut) set(cut.frequency, n.lowCutHz);
      set(low.gain, n.low);
      set(mid.gain, n.mid);
      set(high.gain, n.high);
      return true;
    },
  };
}
