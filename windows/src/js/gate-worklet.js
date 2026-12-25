// A gentle noise gate: below -50 dB, sound is turned down four times as fast as it falls,
// so the room goes quiet between phrases without a click. Opens in 5 ms, closes in 150 ms.
const THRESHOLD = -50;
const RATIO = 4;

class Gate extends AudioWorkletProcessor {
  constructor() {
    super();
    this.stopped = false;
    this.port.onmessage = () => { this.stopped = true; };
    this.level = 0; // how loud it is, following peaks down over about 50 ms
    this.gain = 1;
    this.fall = Math.exp(-1 / (sampleRate * 0.05));
    this.open = 1 - Math.exp(-1 / (sampleRate * 0.005));
    this.shut = 1 - Math.exp(-1 / (sampleRate * 0.15));
  }

  process([input], [output]) {
    const n = output[0].length;
    for (let i = 0; i < n; i++) {
      let peak = 0;
      for (const ch of input) peak = Math.max(peak, Math.abs(ch[i]));
      this.level = Math.max(peak, this.level * this.fall);
      const db = 20 * Math.log10(this.level + 1e-9);
      const want = db >= THRESHOLD ? 1 : 10 ** (Math.max(-80, (db - THRESHOLD) * (RATIO - 1)) / 20);
      this.gain += (want - this.gain) * (want > this.gain ? this.open : this.shut);
      for (let c = 0; c < output.length; c++) output[c][i] = (input[c] || input[0])?.[i] * this.gain || 0;
    }
    return !this.stopped;
  }
}

registerProcessor('gate', Gate);
