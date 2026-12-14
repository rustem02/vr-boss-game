// Интерфейс: HTML-оверлей для мыши/клавиатуры и canvas-панели для VR (на запястье и перед глазами).
import * as THREE from 'three';
import { WEAPONS } from './weapons.js';
import { SPELLS, SKILLS, FINGER } from './magic.js';

const $ = id => document.getElementById(id);

export class Hud {
  constructor(game) {
    this.game = game;
    this.toastT = 0;
    this.subs = []; this.subT = 0;
    // VR: панель на левом запястье
    this.wristCanvas = document.createElement('canvas'); this.wristCanvas.width = 512; this.wristCanvas.height = 300;
    this.wristTex = new THREE.CanvasTexture(this.wristCanvas); this.wristTex.colorSpace = THREE.SRGBColorSpace;
    this.wrist = new THREE.Mesh(new THREE.PlaneGeometry(0.2, 0.117), new THREE.MeshBasicMaterial({ map: this.wristTex, transparent: true, depthTest: false }));
    this.wrist.renderOrder = 50;
    this.wrist.position.set(0, 0.06, 0.12); this.wrist.rotation.set(-1.0, 0, 0);
    // VR: баннер перед глазами (титры, волны)
    this.bannerCanvas = document.createElement('canvas'); this.bannerCanvas.width = 1024; this.bannerCanvas.height = 320;
    this.bannerTex = new THREE.CanvasTexture(this.bannerCanvas); this.bannerTex.colorSpace = THREE.SRGBColorSpace;
    this.banner = new THREE.Mesh(new THREE.PlaneGeometry(1.2, 0.375), new THREE.MeshBasicMaterial({ map: this.bannerTex, transparent: true, depthTest: false }));
    this.banner.renderOrder = 1001; this.banner.visible = false;
    game.scene.add(this.banner);
    this.bannerState = { title: '', sub: '', speaker: '', text: '', toast: '' };
    this.vrTick = 0;
    this.bannerDirty = true;
    this.buildDesktop();
  }
  buildDesktop() {
    const wl = $('weapons'); if (!wl) return;
    wl.innerHTML = WEAPONS.map((w, i) => `<div class="slot" id="w${i}"><b>${w.key}</b><span>${w.name}</span></div>`).join('');
    $('spells').innerHTML = SPELLS.map((s, i) => `<div class="slot sp" id="s${i}"><span>${s.name}</span><i>${s.cost}</i></div>`).join('');
    const ab = [['skill', 'Пробел', 'Приём оружия'], ['dash', 'Shift', 'Тёмный рывок'], ['roar', 'F', 'Рык'], ['rage', 'R', 'Ярость'], ['clap', 'Z', 'Хлопок'], ['big', 'ЛКМ+ПКМ', 'Мощная магия'], ['barrier', 'E', 'Щит'], ['rune', 'H', 'Руна (рисовать)']];
    $('abilities').innerHTML = ab.map(([id, k, n]) => `<div class="ab" id="ab-${id}"><b>${k}</b><span>${n}</span><em></em></div>`).join('');
  }
  toast(t) { this.bannerState.toast = t; this.toastT = 1.6; const el = $('toast'); if (el) { el.textContent = t; el.classList.add('on'); } this.bannerDirty = true; }
  title(t, sub = '', dur = 3) {
    this.bannerState.title = t; this.bannerState.sub = sub; this.titleT = dur; this.bannerDirty = true;
    const el = $('title'); if (el) { el.innerHTML = `<h2>${t}</h2>${sub ? `<p>${sub}</p>` : ''}`; el.classList.add('on'); }
  }
  say(speaker, text, dur = 3.2) { this.subs.push({ speaker, text, dur }); }
  clearSubs() { this.subs.length = 0; this.subT = 0; this.showSub(null); }
  showSub(s) {
    this.bannerState.speaker = s ? s.speaker : ''; this.bannerState.text = s ? s.text : ''; this.bannerDirty = true;
    const el = $('subs'); if (!el) return;
    if (!s) { el.classList.remove('on'); return; }
    el.innerHTML = `<b class="${s.speaker === 'Повелитель' ? 'me' : s.speaker.startsWith('Герой') ? 'hero' : ''}">${s.speaker}</b>${s.text}`;
    el.classList.add('on');
  }
  update(dt) {
    const g = this.game, p = g.player;
    if (this.toastT > 0) { this.toastT -= dt; if (this.toastT <= 0) { $('toast') && $('toast').classList.remove('on'); this.bannerState.toast = ''; this.bannerDirty = true; } }
    if (this.titleT > 0) { this.titleT -= dt; if (this.titleT <= 0) { $('title') && $('title').classList.remove('on'); this.bannerState.title = ''; this.bannerDirty = true; } }
    if (this.subT > 0) { this.subT -= dt; if (this.subT <= 0) this.showSub(null); }
    if (this.subT <= 0 && this.subs.length) { const s = this.subs.shift(); this.subT = s.dur; this.showSub(s); }
    if (!g.vr) this.updateDesktop(p);
    else {
      this.vrTick -= dt;
      if (this.vrTick <= 0) { this.vrTick = 0.12; this.drawWrist(p); }
      if (this.bannerDirty) { this.bannerDirty = false; this.drawBanner(); }
      // баннер мягко следует за взглядом
      const cam = g.camera;
      const target = new THREE.Vector3(0, -0.15, -1.6).applyMatrix4(cam.matrixWorld);
      this.banner.position.lerp(target, Math.min(1, dt * 3));
      this.banner.quaternion.slerp(cam.getWorldQuaternion(new THREE.Quaternion()), Math.min(1, dt * 3));
      const st = this.bannerState;
      this.banner.visible = !!(st.title || st.text || st.toast) && !(g.vrControls && g.vrControls.board.mesh.visible);
    }
  }
  updateDesktop(p) {
    $('hpbar').style.width = (100 * p.hp / p.maxHp).toFixed(1) + '%';
    $('hptext').textContent = `${Math.ceil(p.hp)} / ${p.maxHp}`;
    $('mpbar').style.width = (100 * p.mana / p.maxMana).toFixed(1) + '%';
    const inHand = [p.weaponIn('R'), p.weaponIn('L')];
    WEAPONS.forEach((w, i) => $('w' + i).classList.toggle('on', inHand.includes(w) && !p.broken));
    SPELLS.forEach((s, i) => { const el = $('s' + i); el.classList.toggle('on', i === p.H.R.spellIdx); el.classList.toggle('onL', i === p.H.L.spellIdx); el.classList.toggle('low', p.mana < s.cost); });
    for (const k of ['skill', 'dash', 'roar', 'rage', 'clap', 'big']) {
      const el = $('ab-' + k), f = p.cd[k] / p.cdMax[k];
      el.querySelector('em').style.height = (f * 100).toFixed(0) + '%';
      el.classList.toggle('ready', f <= 0);
    }
    const wd = inHand[0] || inHand[1];
    $('ab-skill').querySelector('span').textContent = wd ? SKILLS[wd.id] : 'Приём оружия';
    $('ab-barrier').classList.toggle('active', p.H.R.shieldOn || p.H.L.shieldOn);
    $('ab-rage').classList.toggle('active', p.rageT > 0);
    const g = this.game;
    $('wave').textContent = g.waveLabel || '';
    $('kills').textContent = `Повержено: ${g.stats.kills}`;
    const hb = $('herobar');
    if (g.hero && g.hero.state !== 'intro') { hb.classList.add('on'); $('herohp').style.width = (100 * g.hero.hp / g.hero.maxHp).toFixed(1) + '%'; }
    else hb.classList.remove('on');
  }
  drawWrist(p) {
    const c = this.wristCanvas.getContext('2d'), W = 512, H = 300;
    c.clearRect(0, 0, W, H);
    c.fillStyle = 'rgba(20,8,36,0.85)'; c.beginPath(); c.roundRect(4, 4, W - 8, H - 8, 24); c.fill();
    c.strokeStyle = '#b070ff'; c.lineWidth = 4; c.stroke();
    const bar = (y, f, col, label) => {
      c.fillStyle = '#2a1a3a'; c.fillRect(24, y, W - 48, 34);
      c.fillStyle = col; c.fillRect(24, y, (W - 48) * Math.max(0, f), 34);
      c.fillStyle = '#fff'; c.font = 'bold 24px sans-serif'; c.fillText(label, 34, y + 26);
    };
    bar(20, p.hp / p.maxHp, '#d0306a', `HP ${Math.ceil(p.hp)}`);
    bar(62, p.mana / p.maxMana, '#8040ff', `Мана ${Math.floor(p.mana)}`);
    const g = this.game;
    if (g.state === 'home') { c.textAlign = 'right'; c.font = 'bold 22px sans-serif'; c.fillStyle = '#ffe080'; c.fillText(g.gateT === Infinity || g.waveIdx >= g.wavesTotal - 1 ? 'ворота: рычаг' : `ворота ${Math.floor(Math.max(0, Math.ceil(g.gateT)) / 60)}:${String(Math.max(0, Math.ceil(g.gateT)) % 60).padStart(2, '0')}`, W - 34, 46); c.textAlign = 'left'; }
    c.font = 'bold 28px sans-serif'; c.fillStyle = '#e8d0ff';
    const wn = h => { const d = p.weaponIn(h); return d ? d.name : 'пусто'; };
    c.font = 'bold 24px sans-serif';
    c.fillText(p.broken ? 'Оружие разбито' : `Л: ${wn('L')} · П: ${wn('R')}`, 24, 132);
    c.fillStyle = '#c890ff';
    c.fillText(`✦Л ${p.spell('L').name}`, 24, 164);
    c.fillText(`✦П ${p.spell('R').name}`, 270, 164);
    c.fillStyle = '#9a80c0'; c.font = '18px sans-serif';
    c.fillText(`☝ ${FINGER[p.spell('L').finger].name}`, 24, 188); c.fillText(`☝ ${FINGER[p.spell('R').finger].name}`, 270, 188);
    const ab = [['skill', 'Приём'], ['dash', 'Рывок'], ['roar', 'Рык'], ['rage', 'Ярость']];
    ab.forEach(([k, n], i) => {
      const x = 24 + i * 118, f = p.cd[k] / p.cdMax[k];
      c.fillStyle = f <= 0 ? '#7a30d0' : '#3a2a4a'; c.fillRect(x, 200, 108, 70);
      c.fillStyle = 'rgba(0,0,0,0.5)'; c.fillRect(x, 200, 108, 70 * f);
      c.fillStyle = '#fff'; c.font = 'bold 22px sans-serif'; c.fillText(n, x + 8, 242);
    });
    this.wristTex.needsUpdate = true;
  }
  drawBanner() {
    const c = this.bannerCanvas.getContext('2d'), W = 1024, H = 320, st = this.bannerState;
    c.clearRect(0, 0, W, H);
    c.textAlign = 'center';
    const shadowText = (t, y, font, col) => { c.font = font; c.lineWidth = 10; c.strokeStyle = '#1a0830'; c.strokeText(t, W / 2, y); c.fillStyle = col; c.fillText(t, W / 2, y); };
    if (st.title) { shadowText(st.title, 90, 'bold 72px sans-serif', '#f0d0ff'); if (st.sub) shadowText(st.sub, 140, 'bold 34px sans-serif', '#d8b8ff'); }
    else if (st.toast) shadowText(st.toast, 110, 'bold 44px sans-serif', '#e8c8ff');
    if (st.text) {
      c.fillStyle = 'rgba(16,6,30,0.8)'; c.beginPath(); c.roundRect(40, 180, W - 80, 128, 20); c.fill();
      c.font = 'bold 30px sans-serif'; c.fillStyle = st.speaker === 'Повелитель' ? '#d090ff' : st.speaker.startsWith('Герой') ? '#ffe070' : '#ffffff';
      c.fillText(st.speaker, W / 2, 220);
      c.font = '32px sans-serif'; c.fillStyle = '#fff';
      const words = st.text.split(' '); let line = '', y = 262; const lines = [];
      for (const w of words) { const t = line ? line + ' ' + w : w; if (c.measureText(t).width > W - 120) { lines.push(line); line = w; } else line = t; }
      lines.push(line);
      lines.slice(0, 2).forEach((l, i) => c.fillText(l, W / 2, y + i * 36));
    }
    this.bannerTex.needsUpdate = true;
  }
}
