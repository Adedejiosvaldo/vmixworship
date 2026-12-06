// Audio worklets for NDI (see ndi.js).
//  ndi-in:  plays interleaved stereo blocks posted from the main thread, with a small
//           jitter buffer so network timing doesn't click.
//  ndi-tap: copies Main to the main thread in blocks, for sending Program as NDI.

class NdiIn extends AudioWorkletProcessor {
  constructor() {
    super();
    this.cap = sampleRate * 2; // frames: two seconds is plenty
    this.buf = new Float32Array(this.cap * 2);
    this.r = 0;
    this.n = 0;
    this.primed = false;
    this.target = Math.round(sampleRate * 0.06); // keep about 60 ms queued
    this.port.onmessage = (e) => this.push(e.data);
  }

  push(data) {
    const frames = data.length / 2;
    for (let i = 0; i < frames; i++) {
      const w = (this.r + this.n) % this.cap;
      this.buf[w * 2] = data[i * 2];
      this.buf[w * 2 + 1] = data[i * 2 + 1];
      if (this.n < this.cap) this.n++;
      else this.r = (this.r + 1) % this.cap;
    }
    // Drifted far behind (a sender's clock runs fast, or we were paused): catch up.
    if (this.n > this.target * 4) {
      const drop = this.n - this.target;
      this.r = (this.r + drop) % this.cap;
      this.n -= drop;
    }
  }

  process(_inputs, outputs) {
    const out = outputs[0];
    const L = out[0];
    const R = out[1] || out[0];
    if (!this.primed && this.n >= this.target) this.primed = true;
    for (let i = 0; i < L.length; i++) {
      if (this.primed && this.n > 0) {
        L[i] = this.buf[this.r * 2];
        R[i] = this.buf[this.r * 2 + 1];
        this.r = (this.r + 1) % this.cap;
        this.n--;
      } else {
        L[i] = 0;
        R[i] = 0;
        this.primed = false; // ran dry: wait for the buffer to fill again
      }
    }
    return true;
  }
}

class NdiTap extends AudioWorkletProcessor {
  process(inputs) {
    const input = inputs[0];
    if (input && input.length) {
      const L = input[0];
      const R = input[1] || input[0];
      const data = new Float32Array(L.length * 2);
      for (let i = 0; i < L.length; i++) {
        data[i * 2] = L[i];
        data[i * 2 + 1] = R[i];
      }
      this.port.postMessage(data, [data.buffer]);
    }
    return true;
  }
}

registerProcessor('ndi-in', NdiIn);
registerProcessor('ndi-tap', NdiTap);
