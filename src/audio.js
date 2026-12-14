// Звуки: записанные сэмплы Meta Open Sound (CC0) + процедурные слои на WebAudio.
// Если сэмпл ещё не декодирован, играет только процедурная часть.
import { SFX } from './sfx-data.js';

const pick = a => a[Math.floor(Math.random() * a.length)];
const MAT = {
  wood: { hit: ['WEAPAxe_WoodCutAxe_OS_01', 'WOODImpt_LargeWoodDrop_OS_01'], rate: [0.9, 1.15], brk: ['WOODImpt_LargeWoodDrop_OS_01', 'WEAPAxe_WoodCutAxe_OS_01'] },
  stone: { hit: ['FGHTImpt_PunchHarder_OS_01', 'CERMImpt_CeramicSmallImpact_OS_01'], rate: [0.5, 0.7], brk: ['DSGNImpt_ImpactCreepyReverb_OS_02', 'CERMImpt_CeramicSmallImpact_OS_01'] },
  metal: { hit: ['METLImpt_HammerAnvil_OS_01', 'METLImpt_MetalHitSurface_OS_01'], rate: [0.85, 1.1], brk: ['METLImpt_HammerAnvil_OS_01', 'METLImpt_MetalHitSurface_OS_01'] },
  crystal: { hit: ['GLASBrk_GlassBottleBreak_OS_01', 'CERMImpt_CeramicSmallImpact_OS_01'], rate: [1.1, 1.4], brk: ['GLASBrk_GlassBottleBreak_OS_01'] },
  bone: { hit: ['GOREBone_BonesBreaking_OS_01'], rate: [0.9, 1.1], brk: ['GOREBone_SkullCracking_OS_01', 'GOREBone_BonesBreaking_OS_01'] },
};

export class Sfx {
  constructor() { this.ctx = null; this.master = null; this.music = null; this.buf = {}; this.last = {}; }
  // Сэмпл: имя, громкость, скорость (высота), задержка. Возвращает источник (для петель)
  play(name, vol = 0.6, rate = 1, delay = 0, loop = false) {
    const b = this.buf[name]; if (!this.ctx || !b) return null;
    // одинаковый звук не чаще раза в 40 мс — иначе пачка ударов превращается в треск
    const now = this.ctx.currentTime;
    if (!loop && this.last[name] && now - this.last[name] < 0.04) return null;
    this.last[name] = now;
    const s = this.ctx.createBufferSource(); s.buffer = b; s.playbackRate.value = rate; s.loop = loop;
    const g = this.ctx.createGain(); g.gain.value = vol;
    s.connect(g); g.connect(this.master); s.start(now + delay);
    s._g = g;
    return s;
  }
  playR(names, vol, lo = 0.9, hi = 1.1, delay = 0) { return this.play(Array.isArray(names) ? pick(names) : names, vol, lo + Math.random() * (hi - lo), delay); }
  // Петля (гул заряда, луч): возвращает объект со stop()
  loop(name, vol = 0.4, rate = 1) {
    const s = this.play(name, 0.0001, rate, 0, true); if (!s) return { stop() {}, set() {} };
    const g = s._g, t = this.ctx.currentTime; g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + 0.15);
    return {
      set: (v, r) => { if (v != null) g.gain.setTargetAtTime(Math.max(0.0001, v), this.ctx.currentTime, 0.05); if (r != null) s.playbackRate.setTargetAtTime(r, this.ctx.currentTime, 0.05); },
      stop: () => { try { const t2 = this.ctx.currentTime; g.gain.cancelScheduledValues(t2); g.gain.setTargetAtTime(0.0001, t2, 0.08); s.stop(t2 + 0.4); } catch (e) {} },
    };
  }
  decodeAll() {
    for (const [k, b64] of Object.entries(SFX)) {
      const bin = atob(b64), u = new Uint8Array(bin.length);
      for (let i = 0; i < bin.length; i++) u[i] = bin.charCodeAt(i);
      this.ctx.decodeAudioData(u.buffer).then(b => { this.buf[k] = b; }).catch(() => {});
    }
  }
  init() {
    if (this.ctx) { this.ctx.resume(); return; }
    try {
      this.ctx = new (window.AudioContext || window.webkitAudioContext)();
      this.master = this.ctx.createGain(); this.master.gain.value = 0.5 * (this.volume ?? 1); this.master.connect(this.ctx.destination);
      const len = this.ctx.sampleRate;
      this.noise = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
      const d = this.noise.getChannelData(0); for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
      this.decodeAll();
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
  swing(heavy) {
    if (!this.playR(heavy ? ['SWSH_Swoosh_OS_01', 'SWSH_Swoosh_OS_02'] : ['WHSH_WhooshMedium_OS_01', 'WHSH_WhooshMedium_OS_02', 'WHSH_WhooshMedium_OS_03'], heavy ? 0.7 : 0.5, heavy ? 0.7 : 0.95, heavy ? 0.85 : 1.2))
      this.noiseHit(heavy ? 500 : 1400, 0.8, heavy ? 0.35 : 0.18, 0.35, 'bandpass', heavy ? 0.4 : 2.5);
  }
  hit(heavy) { this.tone(heavy ? 90 : 160, 0.25, 0.4, 'sine', 0.4); if (!this.playR(['FGHTImpt_PunchHarder_OS_01', 'FGHTImpt_PunchHarder_OS_02'], heavy ? 0.9 : 0.6, heavy ? 0.7 : 0.95, heavy ? 0.85 : 1.15)) this.noiseHit(heavy ? 600 : 2200, 1, 0.12, 0.45); }
  clang() { if (!this.playR(['WEAPSwrd_SwordClash_OS_01', 'METLImpt_MetalHitSurface_OS_01'], 0.6, 0.9, 1.15)) { this.tone(1800, 0.3, 0.12, 'triangle', 0.98); this.tone(2600, 0.25, 0.08, 'triangle', 0.97); } this.noiseHit(4000, 2, 0.08, 0.2); }
  magic() { this.tone(300, 0.4, 0.1, 'sawtooth', 3); if (!this.playR(['MAGSpel_MagicSpell_OS_01', 'MAGSpel_MagicSpell_OS_02'], 0.55, 0.9, 1.15)) { this.tone(450, 0.5, 0.12, 'square', 2.2, 0.02); this.noiseHit(3000, 4, 0.3, 0.15, 'bandpass', 0.3); } }
  zap() { if (!this.playR(['LASRGun_LaserShootUI_OS_01', 'LASRGun_LaserShootUI_OS_02'], 0.5, 0.6, 0.9)) for (let i = 0; i < 4; i++) this.noiseHit(2500 + Math.random() * 3000, 6, 0.08, 0.3, 'bandpass', 0.5); this.tone(120, 0.3, 0.2, 'sawtooth', 0.5); }
  boom(big) { this.tone(60, 0.7, 0.6, 'sine', 0.3); this.noiseHit(300, 0.7, 0.6, 0.5, 'lowpass', 0.2); this.playR(['DSGNImpt_ImpactCreepyReverb_OS_01', 'DSGNImpt_ImpactCreepyReverb_OS_02', 'DSGNImpt_ImpactCreepyReverb_OS_03'], big ? 1 : 0.75, big ? 0.6 : 0.8, big ? 0.7 : 1.05); }
  roar() { this.tone(80, 1.0, 0.4, 'sawtooth', 0.6); this.noiseHit(400, 0.5, 0.9, 0.4, 'lowpass', 0.4); if (!this.play('CREAHmn_GiantEffort_OS_01', 1, 0.62)) this.tone(110, 0.9, 0.4, 'square', 0.5); this.play('CREAMnstr_CreatureCreepy_OS_01', 0.6, 0.55, 0.05); }
  laugh() { this.play('VOXLaff_EvilLaugh_OS_01', 0.8, 0.75); }
  pop() { this.tone(600, 0.15, 0.2, 'sine', 2.5); this.noiseHit(5000, 3, 0.1, 0.15); }
  hurt() { if (!this.play('CREAHmn_GiantEffort_OS_01', 0.7, 0.9 + Math.random() * 0.2)) this.tone(200, 0.3, 0.35, 'square', 0.5); this.noiseHit(800, 1, 0.2, 0.25); }
  arrow() { this.noiseHit(3000, 3, 0.15, 0.2, 'bandpass', 0.5); this.tone(700, 0.1, 0.1, 'triangle', 0.6); }
  holy() { [523, 659, 784, 1046].forEach((f, i) => this.tone(f, 1.6, 0.08, 'sine', 1.0, i * 0.08)); this.play('UIMisc_Powerup_OS_02', 0.4, 0.7); }
  slice(big) {
    if (!this.playR(['WEAPSwrd_Sword_OS_01'], big ? 0.8 : 0.6, big ? 0.75 : 0.95, big ? 0.9 : 1.2)) this.noiseHit(big ? 1200 : 2400, 1.5, big ? 0.3 : 0.18, 0.45, 'bandpass', 0.6);
    this.playR(['GORESqsh_BloodSquishSlimy_OS_01', 'GORESqsh_BloodSquishSlimy_OS_02'], big ? 0.7 : 0.45, 0.9, 1.2, 0.02);
    this.noiseHit(500, 0.6, 0.25, 0.2, 'lowpass', 0.5);
  }
  thud(k = 1) { this.tone(60 + 30 * k, 0.25, 0.2 + 0.25 * k, 'sine', 0.5); if (!this.playR('WOODImpt_LargeWoodDrop_OS_01', 0.25 + 0.4 * k, 0.55, 0.75)) this.noiseHit(300, 0.8, 0.15, 0.25 * k + 0.1, 'lowpass', 0.4); }
  whoosh() { if (!this.playR(['SWSH_Swoosh_OS_01', 'SWSH_Swoosh_OS_02'], 0.6, 0.6, 0.8)) this.noiseHit(900, 0.7, 0.4, 0.25, 'bandpass', 3); }
  force() { this.tone(160, 0.5, 0.3, 'sawtooth', 0.4); this.noiseHit(700, 0.5, 0.5, 0.4, 'lowpass', 0.3); this.playR(['MAGSpel_MagicSpell_OS_02'], 0.7, 0.5, 0.6); this.playR('SWSH_Swoosh_OS_01', 0.6, 0.6, 0.7); }
  shatter() { if (!this.playR('GLASBrk_GlassBottleBreak_OS_01', 0.7, 0.8, 1.2)) for (let i = 0; i < 6; i++) this.tone(1500 + Math.random() * 2500, 0.4, 0.1, 'triangle', 0.7, i * 0.03); this.noiseHit(5000, 1, 0.5, 0.25); }
  // оружие собирается из частиц / рассыпается
  forge() { this.play('UIMisc_Powerup_OS_02', 0.32, 1.6 + Math.random() * 0.2); this.tone(520, 0.25, 0.06, 'sine', 2.2); }
  unforge() { this.playR(['MAGSpel_MagicSpell_OS_01', 'MAGSpel_MagicSpell_OS_02'], 0.22, 1.5, 1.8); this.tone(900, 0.3, 0.05, 'sine', 0.4); }
  chargeFull(big) { this.play('UIMisc_Powerup_OS_01', big ? 0.7 : 0.35, big ? 0.8 : 1.3); }
  // Удар по предмету и его разрушение — звук по материалу
  impact(mat, vol = 0.6) { const M = MAT[mat] || MAT.stone; this.playR(M.hit, 0.2 + 0.6 * vol, M.rate[0], M.rate[1]); }
  smash(mat, size = 0.5) {
    const M = MAT[mat] || MAT.stone;
    this.playR(M.brk, 0.5 + 0.5 * size, M.rate[0] * (1.1 - size * 0.4), M.rate[1] * (1.1 - size * 0.4));
    if (mat === 'stone' || mat === 'crystal') this.playR('CERMImpt_CeramicSmallImpact_OS_01', 0.5, 0.6, 1.0, 0.06);
    if (size > 0.7) this.tone(55, 0.6, 0.4, 'sine', 0.4);
  }
  creature(kind, attack) {
    if (kind === 'wolf') this.playR('ANMLDog_DogBark_OS_01', attack ? 0.8 : 0.5, attack ? 0.7 : 0.8, attack ? 0.85 : 1.0);
    else this.playR(['CREAMnstr_CreatureCreepy_OS_01', 'CREAMnstr_CreatureCreepy_OS_02'], attack ? 0.6 : 0.35, kind === 'rat' ? 1.6 : kind === 'wasp' ? 2.2 : 1.0, kind === 'rat' ? 2.0 : kind === 'wasp' ? 2.6 : 1.3);
  }
  death(e) {
    if (!e) return;
    if (e.beast) { this.creature(e.def && e.def.creature, true); return; }
    if (e.undead) { this.playR(['GOREBone_BonesBreaking_OS_01', 'GOREBone_SkullCracking_OS_01'], 0.7, 0.8, 1.1); return; }
    const f = e.ch && e.ch.female, big = e.ch && (e.ch.race === 'orc' || e.ch.race === 'dwarf');
    if (Math.random() < 0.5) this.playR(f ? ['VOXFem_Female01Death_OS_01', 'VOXScrm_FemaleScream_OS_01'] : ['VOXMale_Male01Death_OS_01', 'VOXMale_Male01DeathScream_OS_01', 'VOXScrm_MaleScream_OS_01'], 0.6, big ? 0.75 : 0.95, big ? 0.85 : 1.1);
    else this.playR(f ? ['VOXFem_Female01Hurt_OS_01', 'VOXFem_Female01Hurt_OS_02'] : ['VOXMale_Male01Hurt_OS_01', 'VOXMale_Male01Hurt_OS_02'], 0.55, big ? 0.75 : 0.95, big ? 0.85 : 1.1);
  }
  ogre() { this.play('CREAHmn_OgreDeath_OS_01', 0.8, 0.9); }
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
