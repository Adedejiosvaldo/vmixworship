// Audio mixer on Web Audio: microphones / capture-card audio and video-file
// audio, each with fader, mute, audio-follow-video and a peak meter.
// The master bus feeds recording/streaming; speakers only when "Listen" is on.
import { uid } from './songs.js';
import { TONE_OFF, buildTone, toneName } from './tone.js';

const dbFromGain = (g) => (g <= 0.0001 ? -Infinity : 20 * Math.log10(g));

export class Mixer {
  constructor() {
    this.ctx = null;
    this.channels = [];
    this.master = { vol: 1, mute: false, monitor: false, delay: 0, level: -Infinity, peak: -Infinity };
    this.onChange = () => {};
    this.remembered = new Map(); // input id -> its sound settings, kept between launches
    this.buf = null;
  }

  ensure() {
    if (this.ctx) {
      if (this.ctx.state === 'suspended') this.ctx.resume();
      return this.ctx;
    }
    const ctx = new AudioContext({ sampleRate: 48000, latencyHint: 'interactive' });
    this.ctx = ctx;
    this.masterGain = ctx.createGain();
    this.dest = ctx.createMediaStreamDestination();
    this.monitorGain = ctx.createGain();
    this.monitorGain.gain.value = 0;
    // Everything after the delay hears Main as the stream does.
    this.out = ctx.createDelay(0.5);
    this.masterGain.connect(this.out);
    this.masterMeter = this.stereoMeter(this.out);
    this.out.connect(this.dest);
    // What the operator hears: Main, or only the channels being listened to. Never part of the stream.
    this.phones = ctx.createGain();
    this.out.connect(this.monitorGain).connect(this.phones);
    this.phones.connect(ctx.destination);
    if (this.phonesId) this.setPhones(this.phonesId);
    this.buf = new Float32Array(2048);
    this.applyMaster();
    return ctx;
  }

  /** Which output "Listen" plays on ('' is the usual one). False when it can't be used. */
  async setPhones(deviceId) {
    this.phonesId = deviceId || '';
    if (!this.ctx) return true; // ensure() comes back here
    const usual = () => {
      this.phonesId = '';
      this.phonesEl?.pause();
      this.phones.disconnect();
      this.phones.connect(this.ctx.destination);
      this.applyMaster();
    };
    if (!deviceId) {
      usual();
      return true;
    }
    try {
      this.phonesOut ??= this.ctx.createMediaStreamDestination();
      this.phonesEl ??= Object.assign(new Audio(), { srcObject: this.phonesOut.stream });
      await this.phonesEl.setSinkId(deviceId);
      if (this.phonesId !== deviceId) return true; // another was chosen meanwhile
      this.phones.disconnect();
      this.phones.connect(this.phonesOut);
      await this.phonesEl.play();
      this.applyMaster();
      return true;
    } catch (e) {
      console.warn('headphones', e);
      usual();
      return false;
    }
  }

  applyBalance(ch) {
    ch.pan?.pan.setTargetAtTime(ch.balance || 0, this.ctx.currentTime, 0.02);
  }

  /** Audio track(s) for recording / streaming. */
  get stream() {
    this.ensure();
    return this.dest.stream;
  }

  wire(ch, sourceNode) {
    const ctx = this.ctx;
    ch.src = sourceNode;
    ch.entry = ctx.createGain();
    ch.pre = ctx.createGain(); // after the tone, before the fader: what "Listen" hears
    ch.gain = ctx.createGain();
    ch.pre.connect(ch.gain);
    ch.ear = ctx.createGain();
    ch.ear.gain.value = 0;
    ch.pre.connect(ch.ear).connect(this.phones);
    // Always stereo in, so a mono microphone keeps its level in the centre.
    ch.pan = new StereoPannerNode(ctx, { channelCount: 2, channelCountMode: 'explicit', pan: ch.balance || 0 });
    ch.gain.connect(ch.pan);
    sourceNode.connect(ch.entry);
    this.applyTone(ch);
    ch.meter = this.stereoMeter(ch.pan);
    ch.pan.connect(this.masterGain);
    this.applyMaster();
  }

  /** Puts a channel's tone settings to work. The old ones play on until the new are ready. */
  async applyTone(ch) {
    if (!ch.entry) return;
    const job = (ch.toneJob = {});
    let next;
    try {
      next = await buildTone(this.ctx, ch.entry, ch.pre, ch.tone);
    } catch (e) {
      console.warn('tone', e);
      next = await buildTone(this.ctx, ch.entry, ch.pre, TONE_OFF);
    }
    if (ch.toneJob !== job) return;
    ch.toneNodes?.disconnect();
    next.connect();
    ch.toneNodes = next;
  }

  setTone(ch, tone) {
    ch.tone = tone;
    if (!ch.toneNodes?.update(tone)) this.applyTone(ch);
  }

  /** The settings an input's sound had last time, over the usual ones. */
  recall(inputId, usual) {
    return { ...usual, ...this.remembered.get(inputId) };
  }

  soundOf(ch) {
    const { vol, mute, afv, tone, balance } = ch;
    return { vol, mute, afv, ...(balance && { balance }), ...(tone && toneName(tone) !== 'Off' && { tone }) };
  }

  async addMic({ deviceId, name, vol = 1, mute = false, afv = false, tone, balance = 0, id } = {}) {
    this.ensure();
    const ch = { id: id || uid(), kind: 'mic', name: name || 'Microphone', deviceId, vol, mute, afv, tone, balance, inputId: null, level: -Infinity, peak: -Infinity };
    try {
      const audio = { echoCancellation: false, noiseSuppression: false, autoGainControl: false };
      if (deviceId) audio.deviceId = { exact: deviceId };
      ch.stream = await navigator.mediaDevices.getUserMedia({ audio, video: false });
      const track = ch.stream.getAudioTracks()[0];
      if (!name && track) ch.name = shortName(track.label);
      this.wire(ch, this.ctx.createMediaStreamSource(ch.stream));
    } catch (e) {
      ch.error = 'Not available';
      console.warn('mic failed', e);
    }
    this.channels.push(ch);
    this.onChange();
    return ch;
  }

  /** Audio from a video-file input. Follows video by default: only heard when on air. */
  addMedia(input) {
    this.ensure();
    const ch = { id: uid(), kind: 'media', name: input.name, inputId: input.id, ...this.recall(input.id, { vol: 1, mute: false, afv: true }), level: -Infinity, peak: -Infinity };
    this.wire(ch, this.ctx.createMediaElementSource(input.el));
    this.channels.push(ch);
    this.onChange();
    return ch;
  }

  /** Sound that comes with a captured web page. Follows video, like a video file. */
  addStream(input) {
    this.removeForInput(input.id);
    if (!input.stream?.getAudioTracks().length) return null;
    this.ensure();
    const ch = { id: uid(), kind: 'media', name: input.name, inputId: input.id, ...this.recall(input.id, { vol: 1, mute: false, afv: true }), level: -Infinity, peak: -Infinity };
    this.wire(ch, this.ctx.createMediaStreamSource(new MediaStream(input.stream.getAudioTracks())));
    this.channels.push(ch);
    this.onChange();
    return ch;
  }

  /**
   * Sound of a video in the order of service. It plays in the room (the speakers) and,
   * through Main, on the stream and recording. While "Listen" is on, the room hears it
   * through Main instead, so it isn't doubled.
   */
  addSlideVideo(el, name = 'Slide Video') {
    this.ensure();
    // One strip for every slide video.
    const existing = this.channels.find((c) => c.slideVideo);
    if (existing) {
      this.ctx.createMediaElementSource(el).connect(existing.entry);
      return existing;
    }
    const ch = { id: uid(), kind: 'media', name, inputId: null, vol: 1, mute: false, afv: false, level: -Infinity, peak: -Infinity, slideVideo: true };
    this.wire(ch, this.ctx.createMediaElementSource(el));
    ch.room = this.ctx.createGain();
    ch.pan.connect(ch.room).connect(this.ctx.destination);
    this.channels.push(ch);
    this.applyMaster();
    this.onChange();
    return ch;
  }

  /** Loads the NDI audio worklets once. */
  worklet() {
    this.ensure();
    this.workletReady ??= this.ctx.audioWorklet.addModule(new URL('./ndi-audio-worklet.js', import.meta.url).href);
    return this.workletReady;
  }

  /**
   * Sound of an NDI input. Like the Mac, it starts muted so a camera's own microphone
   * can't join the mix by accident, and it follows video. Returns where to push sound.
   */
  ndiChannel(input) {
    this.ensure();
    let ch = this.channels.find((c) => c.ndi && c.inputId === input.id);
    if (!ch) {
      ch = { id: uid(), kind: 'media', ndi: true, name: input.name, inputId: input.id, ...this.recall(input.id, { vol: 1, mute: true, afv: true }), level: -Infinity, peak: -Infinity };
      ch.push = (data) => ch.node?.port.postMessage(data, [data.buffer]);
      this.channels.push(ch);
      this.worklet().then(() => {
        if (!this.channels.includes(ch)) return;
        ch.node = new AudioWorkletNode(this.ctx, 'ndi-in', { numberOfInputs: 0, numberOfOutputs: 1, outputChannelCount: [2] });
        this.wire(ch, ch.node);
        this.onChange();
      }).catch((e) => {
        ch.error = 'Not available';
        console.warn('NDI audio', e);
        this.onChange();
      });
      this.onChange();
    }
    return ch.push;
  }

  /** A copy of Main in blocks of interleaved stereo (for sending Program as NDI). */
  async tap() {
    await this.worklet();
    const node = new AudioWorkletNode(this.ctx, 'ndi-tap', { numberOfInputs: 1, numberOfOutputs: 1, outputChannelCount: [2] });
    const silent = this.ctx.createGain();
    silent.gain.value = 0;
    this.out.connect(node);
    node.connect(silent).connect(this.ctx.destination); // keeps the worklet running
    const tap = { onData: null };
    node.port.onmessage = (e) => tap.onData?.(e.data);
    tap.stop = () => {
      node.port.onmessage = null;
      try { this.out.disconnect(node); node.disconnect(); silent.disconnect(); } catch { /* gone */ }
    };
    return tap;
  }

  remove(id) {
    const ch = this.channels.find((c) => c.id === id);
    if (!ch) return;
    if (ch.inputId) this.remembered.set(ch.inputId, this.soundOf(ch));
    ch.toneJob = null;
    ch.stream?.getTracks().forEach((t) => t.stop());
    try { ch.toneNodes?.disconnect(); ch.src?.disconnect(); ch.pre?.disconnect(); ch.ear?.disconnect(); ch.gain?.disconnect(); ch.pan?.disconnect(); ch.node?.disconnect(); } catch { /* already gone */ }
    if (ch.node) ch.node.port.close();
    this.channels = this.channels.filter((c) => c !== ch);
    this.onChange();
  }

  removeForInput(inputId) {
    this.channels.filter((c) => c.inputId === inputId).forEach((c) => this.remove(c.id));
  }

  applyMaster() {
    if (!this.ctx) return;
    const t = this.ctx.currentTime;
    this.masterGain.gain.setTargetAtTime(this.master.mute ? 0 : this.master.vol, t, 0.02);
    this.out.delayTime.setTargetAtTime(Math.min(500, Math.max(0, this.master.delay || 0)) / 1000, t, 0.02);
    const solo = this.channels.some((c) => c.solo);
    this.monitorGain.gain.setTargetAtTime(this.master.monitor && !solo ? 1 : 0, t, 0.02);
    // The room only hears slide videos through Main when "Listen" plays in the room too.
    const doubled = this.master.monitor && !solo && !this.phonesId;
    for (const ch of this.channels) {
      ch.ear?.gain.setTargetAtTime(ch.solo ? 1 : 0, t, 0.02);
      ch.room?.gain.setTargetAtTime(doubled ? 0 : 1, t, 0.02);
    }
  }

  /** Called every frame with the inputs currently on air (program + incoming transition). */
  update(onAir) {
    if (!this.ctx) return;
    const t = this.ctx.currentTime;
    for (const ch of this.channels) {
      if (!ch.gain) continue;
      const live = !ch.afv || (ch.inputId ? onAir.has(ch.inputId) : true);
      ch.gain.gain.setTargetAtTime(ch.mute || !live ? 0 : ch.vol, t, 0.05);
      ch.levels = ch.meter.map((a) => this.measure(a));
      ch.level = Math.max(...ch.levels);
      ch.top = Math.max(ch.top ?? -Infinity, ch.level);
      ch.peak = Math.max(ch.level, (ch.peak ?? -Infinity) - 0.6);
    }
    this.master.levels = this.masterMeter.map((a) => this.measure(a));
    this.master.level = Math.max(...this.master.levels);
    this.master.top = Math.max(this.master.top ?? -Infinity, this.master.level);
    this.master.peak = Math.max(this.master.level, this.master.peak - 0.6);
  }

  /** Left and right, each measured. A mono source reaches both sides, as it does in the stream. */
  stereoMeter(node) {
    const both = this.ctx.createGain();
    both.channelCount = 2;
    both.channelCountMode = 'explicit';
    const split = this.ctx.createChannelSplitter(2);
    node.connect(both).connect(split);
    return [0, 1].map((side) => {
      const a = this.ctx.createAnalyser();
      a.fftSize = 2048; // longer than a frame at 25 fps, so no peak slips through
      split.connect(a, side);
      return a;
    });
  }

  measure(analyser) {
    if (!analyser) return -Infinity;
    analyser.getFloatTimeDomainData(this.buf);
    let peak = 0;
    for (let i = 0; i < this.buf.length; i++) {
      const v = Math.abs(this.buf[i]);
      if (v > peak) peak = v;
    }
    return dbFromGain(peak);
  }

  toJSON() {
    return {
      master: { vol: this.master.vol, mute: this.master.mute, delay: this.master.delay },
      mics: this.channels.filter((c) => c.kind === 'mic').map((c) => ({ id: c.id, name: c.name, deviceId: c.deviceId, ...this.soundOf(c) })),
      inputs: Object.fromEntries([...this.remembered, ...this.channels.filter((c) => c.inputId).map((c) => [c.inputId, this.soundOf(c)])]),
    };
  }
}

function shortName(label) {
  return (label || 'Microphone').replace(/\s*\([0-9a-f]{4}:[0-9a-f]{4}\)/i, '').replace(/^(Default|Communications) - /, '').slice(0, 24);
}

/** Draw a vertical meter: -60 dB..+6 dB, green/yellow/red with peak hold line. */
export function drawMeter(canvas, level, peak) {
  const ctx = canvas.getContext('2d');
  const w = canvas.width;
  const h = canvas.height;
  ctx.fillStyle = '#0b0c0e';
  ctx.fillRect(0, 0, w, h);
  const norm = (db) => Math.max(0, Math.min(1, (db + 60) / 66));
  const lh = norm(level) * h;
  const g = ctx.createLinearGradient(0, h, 0, 0);
  g.addColorStop(0, '#1fa34f');
  g.addColorStop(0.72, '#1fa34f');
  g.addColorStop(0.78, '#e2b31b');
  g.addColorStop(0.9, '#e2b31b');
  g.addColorStop(0.92, '#e5322d');
  ctx.fillStyle = g;
  ctx.fillRect(0, h - lh, w, lh);
  const ph = norm(peak) * h;
  if (ph > 1) {
    ctx.fillStyle = peak > -0.5 ? '#ff4a3d' : '#d9dbe0';
    ctx.fillRect(0, h - ph, w, 2);
  }
  // 0 dB tick
  ctx.fillStyle = 'rgba(255,255,255,0.25)';
  ctx.fillRect(0, h - norm(0) * h, w, 1);
}

export function formatDb(db) {
  if (!Number.isFinite(db)) return '-∞';
  return (db > 0 ? '+' : '') + db.toFixed(1);
}

export function gainToDb(g) {
  return formatDb(dbFromGain(g));
}
