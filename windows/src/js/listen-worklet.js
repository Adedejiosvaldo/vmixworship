// Sends a microphone to the main thread as one channel, a quarter of a second at a time (listen.js).
class MonoTap extends AudioWorkletProcessor {
  constructor() {
    super();
    this.block = new Float32Array(sampleRate / 4);
    this.n = 0;
  }

  process([input]) {
    if (!input.length) return true;
    for (let i = 0; i < input[0].length; i++) {
      let sum = 0;
      for (const ch of input) sum += ch[i];
      this.block[this.n++] = sum / input.length;
      if (this.n === this.block.length) {
        this.port.postMessage(this.block.buffer, [this.block.buffer]);
        this.block = new Float32Array(sampleRate / 4);
        this.n = 0;
      }
    }
    return true;
  }
}

registerProcessor('mono-tap', MonoTap);
