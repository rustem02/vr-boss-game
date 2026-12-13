// Процедурные звуки на WebAudio: без внешних файлов.
export class Sfx {
  constructor() { this.ctx = null; this.master = null; this.music = null; }
  init() {
    if (this.ctx) { this.ctx.resume(); return; }
    try {
      this.ctx = new (window.AudioContext || window.webkitAudioContext)();
      this.master = this.ctx.createGain(); this.master.gain.value = 0.5; this.master.connect(this.ctx.destination);
      const len = this.ctx.sampleRate;
      this.noise = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
      const d = this.noise.getChannelData(0); for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
    } catch (e) { this.ctx = null; }
  }
  _env(g, t, a, peak, dec) { g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(peak, t + a); g.gain.exponentialRampToValueAtTime(0.0001, t + a + dec); }
  noiseHit(freq = 800, q = 1, dur = 0.2, vol = 0.5, type = 'bandpass', sweep = 0) {
    if (!this.ctx) return; const t = this.ctx.currentTime;
    const s = this.ctx.createBufferSource(); s.buffer = this.noise;
    const f = this.ctx.createBiquadFilter(); f.type = type; f.frequency.setValueAtTime(freq, t); f.Q.value = q;
    if (sweep) f.frequency.exponentialRampToValueAtTime(Math.max(40, freq * sweep), t + dur);
    const g = this.ctx.createGain(); this._env(g, t, 0.005, vol, dur);
    s.connect(f); f.connect(g); g.connect(this.master); s.start(t, Math.random() * 0.5); s.stop(t + dur + 0.05);
  }
  tone(freq, dur = 0.2, vol = 0.3, type = 'sine', slide = 1, delay = 0) {
    if (!this.ctx) return; const t = this.ctx.currentTime + delay;
    const o = this.ctx.createOscillator(); o.type = type; o.frequency.setValueAtTime(freq, t);
    o.frequency.exponentialRampToValueAtTime(Math.max(20, freq * slide), t + dur);
    const g = this.ctx.createGain(); this._env(g, t, 0.01, vol, dur);
    o.connect(g); g.connect(this.master); o.start(t); o.stop(t + dur + 0.05);
  }
  swing(heavy) { this.noiseHit(heavy ? 500 : 1400, 0.8, heavy ? 0.35 : 0.18, 0.35, 'bandpass', heavy ? 0.4 : 2.5); }
  hit(heavy) { this.tone(heavy ? 90 : 160, 0.25, 0.5, 'sine', 0.4); this.noiseHit(heavy ? 600 : 2200, 1, 0.12, 0.45); }
  clang() { this.tone(1800, 0.3, 0.12, 'triangle', 0.98); this.tone(2600, 0.25, 0.08, 'triangle', 0.97); this.noiseHit(4000, 2, 0.08, 0.3); }
  magic() { this.tone(300, 0.4, 0.18, 'sawtooth', 3); this.tone(450, 0.5, 0.12, 'square', 2.2, 0.02); this.noiseHit(3000, 4, 0.3, 0.15, 'bandpass', 0.3); }
  zap() { for (let i = 0; i < 4; i++) this.noiseHit(2500 + Math.random() * 3000, 6, 0.08, 0.3, 'bandpass', 0.5); this.tone(120, 0.3, 0.25, 'sawtooth', 0.5); }
  boom() { this.tone(70, 0.6, 0.6, 'sine', 0.3); this.noiseHit(300, 0.7, 0.6, 0.6, 'lowpass', 0.2); }
  roar() { this.tone(80, 1.0, 0.5, 'sawtooth', 0.6); this.tone(110, 0.9, 0.4, 'square', 0.5); this.noiseHit(400, 0.5, 0.9, 0.5, 'lowpass', 0.4); }
  pop() { this.tone(600, 0.15, 0.2, 'sine', 2.5); this.noiseHit(5000, 3, 0.1, 0.15); }
  hurt() { this.tone(200, 0.3, 0.35, 'square', 0.5); this.noiseHit(800, 1, 0.2, 0.3); }
  arrow() { this.noiseHit(3000, 3, 0.15, 0.2, 'bandpass', 0.5); this.tone(700, 0.1, 0.1, 'triangle', 0.6); }
  holy() { [523, 659, 784, 1046].forEach((f, i) => this.tone(f, 1.6, 0.08, 'sine', 1.0, i * 0.08)); }
  slice(big) { this.noiseHit(big ? 1200 : 2400, 1.5, big ? 0.3 : 0.18, 0.45, 'bandpass', 0.6); this.tone(big ? 140 : 220, 0.2, 0.3, 'sawtooth', 0.5); this.noiseHit(500, 0.6, 0.25, 0.3, 'lowpass', 0.5); }
  thud(k = 1) { this.tone(60 + 30 * k, 0.25, 0.25 + 0.3 * k, 'sine', 0.5); this.noiseHit(300, 0.8, 0.15, 0.25 * k + 0.1, 'lowpass', 0.4); }
  whoosh() { this.noiseHit(900, 0.7, 0.4, 0.25, 'bandpass', 3); }
  force() { this.tone(160, 0.5, 0.35, 'sawtooth', 0.4); this.noiseHit(700, 0.5, 0.5, 0.5, 'lowpass', 0.3); this.tone(420, 0.4, 0.12, 'square', 0.5); }
  shatter() { for (let i = 0; i < 6; i++) this.tone(1500 + Math.random() * 2500, 0.4, 0.1, 'triangle', 0.7, i * 0.03); this.noiseHit(5000, 1, 0.5, 0.4); }
  startMusic(mode = 'dark') {
    if (!this.ctx) return;
    this.stopMusic();
    const ctx = this.ctx, out = ctx.createGain(); out.gain.value = 0.0001; out.connect(this.master);
    out.gain.exponentialRampToValueAtTime(0.22, ctx.currentTime + 2);
    const notes = mode === 'hero' ? [65.4, 82.4, 98, 110] : [55, 65.4, 73.4, 82.4, 61.7];
    const oscs = [];
    for (const [i, f] of [notes[0], notes[0] * 1.5, notes[0] * 2.01].entries()) {
      const o = ctx.createOscillator(); o.type = i === 0 ? 'sawtooth' : 'triangle'; o.frequency.value = f;
      const flt = ctx.createBiquadFilter(); flt.type = 'lowpass'; flt.frequency.value = 400;
      const g = ctx.createGain(); g.gain.value = i === 0 ? 0.3 : 0.15;
      o.connect(flt); flt.connect(g); g.connect(out); o.start(); oscs.push(o);
    }
    let step = 0;
    const tick = () => {
      const f = notes[step % notes.length] * (mode === 'hero' ? 4 : 4);
      const t = ctx.currentTime;
      const o = ctx.createOscillator(); o.type = 'square'; o.frequency.value = f;
      const flt = ctx.createBiquadFilter(); flt.type = 'lowpass'; flt.frequency.value = 1200;
      const g = ctx.createGain(); this._env(g, t, 0.01, 0.06, 0.35);
      o.connect(flt); flt.connect(g); g.connect(out); o.start(t); o.stop(t + 0.4);
      if (step % 4 === 0) { const k = ctx.createOscillator(); k.frequency.setValueAtTime(110, t); k.frequency.exponentialRampToValueAtTime(40, t + 0.2); const kg = ctx.createGain(); this._env(kg, t, 0.005, 0.5, 0.25); k.connect(kg); kg.connect(out); k.start(t); k.stop(t + 0.3); }
      step++;
    };
    const id = setInterval(tick, mode === 'hero' ? 230 : 320);
    this.music = { out, oscs, id };
  }
  stopMusic() {
    if (!this.music) return;
    const { out, oscs, id } = this.music; clearInterval(id);
    try { out.gain.exponentialRampToValueAtTime(0.0001, this.ctx.currentTime + 1); oscs.forEach(o => o.stop(this.ctx.currentTime + 1.1)); } catch (e) {}
    this.music = null;
  }
}
