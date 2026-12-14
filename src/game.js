// Сценарий игры: волны авантюристов -> появление Героя пророчества -> неизбежное поражение и финал.
import * as THREE from 'three';
import { FX } from './fx.js';
import { Sfx } from './audio.js';
import { VrMenu } from './menu.js';
import { buildWorld, START, GATE_Z } from './world.js';
import { Player } from './player.js';
import { Hud } from './hud.js';
import { loadCreatures } from './creatures.js';
import { Enemy, Projectiles, Hero, pick } from './enemies.js';
import { PlayerShots } from './magic.js';
import { Destruct } from './destruct.js';
import { PURPLE } from './toon.js';
import { VrControls } from './controls.js';
import { Gore } from './gore.js';
import { Powers } from './powers.js';
import { Castle } from './castle.js';

const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3();

const WAVES = [
  { name: 'Отряд новичков', list: ['warrior', 'warrior', 'rat', 'warrior', 'warrior', 'rat'] },
  { name: 'Укротители зверей', list: ['warrior', 'wolf', 'archer', 'wolf', 'archer', 'spider', 'warrior'] },
  { name: 'Охотники за сокровищами', list: ['warrior', 'mage', 'archer', 'wasp', 'warrior', 'mage', 'wasp', 'archer', 'warrior'] },
  { name: 'Некромант и его нежить', list: ['skeleton', 'skeleton', 'mage', 'skeleton', 'skelarcher', 'skeleton', 'skelmage', 'skelarcher', 'skeleton', 'spider'] },
  { name: 'Рыцари Ордена', list: ['warrior', 'warrior', 'priest', 'archer', 'wolf', 'mage', 'warrior', 'archer', 'priest', 'wolf'] },
  { name: 'Королевский авангард', list: ['warrior', 'priest', 'mage', 'warrior', 'archer', 'wasp', 'warrior', 'mage', 'archer', 'priest', 'spider', 'warrior', 'warrior', 'mage'] },
];
const WAVE_LINES = [
  ['Повелитель', 'Ещё одна партия глупцов... Подземелье голодно.'],
  ['Повелитель', 'Звери чуют, кто здесь хозяин. Их хозяева — нет.'],
  ['Повелитель', 'Сокровищ здесь нет. Только я.'],
  ['Повелитель', 'Некромант привёл мне моих же мертвецов? Как трогательно.'],
  ['Повелитель', 'Рыцари... Ваши доспехи звенят так громко, когда падают.'],
  ['Повелитель', 'Королевская армия? Значит, король уже в отчаянии.'],
];
const SEER = 'Голос пророчества';

export class Game {
  constructor(canvas) {
    const renderer = this.renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
    renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
    renderer.setSize(innerWidth, innerHeight);
    renderer.xr.enabled = true;
    loadCreatures();
    renderer.xr.setReferenceSpaceType('local-floor');
    renderer.xr.setFoveation && renderer.xr.setFoveation(1);
    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(72, innerWidth / innerHeight, 0.03, 80);
    this.dolly = new THREE.Group();
    this.dolly.add(this.camera);
    this.scene.add(this.dolly);
    this.camera.position.set(0, 1.7, 0);
    this.fx = new FX(this.scene, this.camera);
    this.sfx = new Sfx();
    this.world = buildWorld(this.scene, this.fx);
    this.projectiles = new Projectiles(this);
    this.shots = new PlayerShots(this);
    this.enemies = []; this.hero = null; this.souls = []; this.timers = [];
    this.player = new Player(this);
    this.gore = new Gore(this);
    this.destruct = new Destruct(this);
    for (const w of this.world.breakables) { const B = this.destruct.add(w.mesh, w); B.onReset = w.onReset || null; }
    for (const gdef of this.world.grids || []) this.destruct.addGrid({ ...gdef, scene: this.scene });
    this.powers = new Powers(this);
    this.slowmo = 0;
    this.hud = new Hud(this);
    this.vrControls = new VrControls(this);
    this.snapAngle = Math.PI / 6;
    this.menu = new VrMenu(this);
    this.castle = new Castle(this);
    this.wavesTotal = WAVES.length; this.gateT = Infinity;
    this.player.bindDesktop(canvas);
    this.bossPos = new THREE.Vector3(); this.bossHead = new THREE.Vector3(); this.bossCenter = new THREE.Vector3();
    this.time = 0; this.timeScale = 1; this.hitStop = 0; this.shakeAmt = 0;
    this.vr = false; this.running = false; this.state = 'title';
    this.difficulty = 1; this.allowEnemies = true;
    this.stats = { kills: 0, dmg: 0, t0: 0, bestCombo: 0 };
    this.combo = { n: 0, t: 0 };
    this.xr = { rayL: null, rayR: null, gripL: null, gripR: null, prev: { left: [], right: [] }, turnReady: true };
    this.setupXR();
    this.resetDolly();
    addEventListener('resize', () => { if (this.vr) return; this.camera.aspect = innerWidth / innerHeight; this.camera.updateProjectionMatrix(); renderer.setSize(innerWidth, innerHeight); });
    this.clock = new THREE.Clock();
    renderer.setAnimationLoop(() => this.frame());
    this.updateBoss();
  }

  resetDolly() { this.dolly.position.copy(START); this.dolly.rotation.set(0, 0, 0); this.player.yaw = 0; this.player.pitch = -0.12; }

  // ================= WebXR =================
  setupXR() {
    const xr = this.renderer.xr;
    for (let i = 0; i < 2; i++) {
      const ray = xr.getController(i), grip = xr.getControllerGrip(i);
      this.dolly.add(ray, grip);
      ray.addEventListener('connected', e => {
        const h = e.data.handedness;
        if (h === 'left') { this.xr.rayL = ray; this.xr.gripL = grip; this.vrControls.attach('left', grip); if (this.vr) { this.player.attachHand('L', grip); grip.add(this.hud.wrist); } }
        if (h === 'right') { this.xr.rayR = ray; this.xr.gripR = grip; this.vrControls.attach('right', grip); if (this.vr) this.player.attachHand('R', grip); }
      });
    }
    xr.addEventListener('sessionstart', () => {
      this.vr = true;
      this.camera.position.set(0, 0, 0); this.camera.rotation.set(0, 0, 0);
      if (this.xr.gripR) this.player.attachHand('R', this.xr.gripR);
      if (this.xr.gripL) this.player.attachHand('L', this.xr.gripL);
      this.player.deskR.visible = this.player.deskL.visible = false;
      if (this.xr.gripL) this.xr.gripL.add(this.hud.wrist);
      document.body.classList.add('in-vr');
      // в шлеме сначала показываем доску с раскладкой кнопок; игра стартует по правому курку
      if (!this.running && this.state !== 'ending') this.state = 'title';
    });
    xr.addEventListener('sessionend', () => {
      this.vr = false;
      this.camera.position.set(0, 1.7, 0);
      this.player.attachDesktop();
      this.hud.banner.visible = false;
      document.body.classList.remove('in-vr');
      this.camera.aspect = innerWidth / innerHeight; this.camera.updateProjectionMatrix();
      this.renderer.setSize(innerWidth, innerHeight);
    });
  }
  async enterVR() {
    this.sfx.init();
    if (!navigator.xr) return;
    const session = await navigator.xr.requestSession('immersive-vr', { optionalFeatures: ['local-floor', 'bounded-floor'] });
    await this.renderer.xr.setSession(session);
  }
  haptic(hand, intensity, ms) {
    const s = this.renderer.xr.getSession(); if (!s) return;
    const want = hand === 'L' ? 'left' : 'right';
    for (const src of s.inputSources) if (src.handedness === want && src.gamepad && src.gamepad.hapticActuators && src.gamepad.hapticActuators[0]) { try { src.gamepad.hapticActuators[0].pulse(intensity, ms); } catch (e) {} }
  }
  readXR() {
    const s = this.renderer.xr.getSession(); if (!s) return null;
    const out = { move: new THREE.Vector3(), hands: {} };
    const P = this.player;
    for (const src of s.inputSources) {
      const gp = src.gamepad; if (!gp) continue;
      const h = src.handedness;
      if (h !== 'left' && h !== 'right') continue;
      const prev = this.xr.prev[h] || (this.xr.prev[h] = []);
      const B = i => gp.buttons[i];
      const pressed = i => !!(B(i) && B(i).pressed);
      const touched = i => !!(B(i) && (B(i).touched || B(i).pressed));
      const val = i => B(i) ? (B(i).value || (B(i).pressed ? 1 : 0)) : 0;
      const edge = i => pressed(i) && !prev[i];
      const ax = gp.axes.length >= 4 ? [gp.axes[2], gp.axes[3]] : [gp.axes[0] || 0, gp.axes[1] || 0];
      const k = h === 'left' ? 'L' : 'R';
      // пальцы и кнопки одной руки: курок — указательный, хват — средний, безымянный и мизинец
      out.hands[k] = {
        trig: pressed(0), touch: touched(0), grip: pressed(1), cycle: false, guard: false,
        raw: { trig: val(0), grip: val(1), thumb: touched(3) || touched(4) || touched(5) || touched(6) },
      };
      if (this.menu.open) {
        // меню: игра на паузе, руки ничего не делают; правый курок — выбор, клик левого стика — закрыть
        out.hands[k].trig = out.hands[k].grip = false;
        if (h === 'right' && edge(0)) out.menuClick = true;
        if (h === 'left' && edge(3)) out.menuToggle = true;
      } else if (!this.running || this.state === 'ending') {
        if (h === 'left' && edge(3)) out.menuToggle = true;
        out.hands[k].trig = out.hands[k].grip = false;
        if (edge(0) && h === 'right' && (this.state === 'ending' || this.state === 'title')) this.begin();
      } else {
        out.hands[k].rune = pressed(4);   // A / X — короткое нажатие: сменить заклинание, удержание: рисовать руну
        out.hands[k].guard = pressed(5);  // B / Y — коротко толчок, удержание щит
        if (h === 'left') {
          if (Math.hypot(ax[0], ax[1]) > 0.15) {
            const f = P.forwardFlat(), r = tmp2.set(-f.z, 0, f.x);
            out.move.addScaledVector(f, -ax[1]).addScaledVector(r, ax[0]);
          }
          if (edge(3)) out.menuToggle = true;
        } else {
          if (this.xr.turnReady && Math.abs(ax[0]) > 0.7) { this.snapTurn(ax[0] > 0 ? -this.snapAngle : this.snapAngle); this.xr.turnReady = false; }
          if (Math.abs(ax[0]) < 0.3 && Math.abs(ax[1]) < 0.3) this.xr.turnReady = true;
          if (this.xr.turnReady && ax[1] < -0.75 && Math.abs(ax[0]) < 0.5) { P.tryRoar(); this.xr.turnReady = false; }
          if (this.xr.turnReady && ax[1] > 0.75 && Math.abs(ax[0]) < 0.5) { P.tryRage(); this.xr.turnReady = false; }
          if (edge(3)) this.pendingDash = true;
        }
      }
      for (let i = 0; i < gp.buttons.length; i++) prev[i] = pressed(i);
    }
    if (this.pendingDash) { this.pendingDash = false; if (!this.menu.open) P.tryDash(out.move); }
    if (out.menuToggle) this.menu.toggle();
    else this.menu.update(!!out.menuClick);
    return out;
  }
  snapTurn(a) {
    const c = this.camera.getWorldPosition(tmp);
    this.dolly.position.sub(c).applyAxisAngle(new THREE.Vector3(0, 1, 0), a).add(c);
    this.dolly.rotation.y += a;
  }

  // ================= Общие механики =================
  targets() { return this.hero ? [...this.enemies, this.hero] : this.enemies; }
  later(t, fn) { this.timers.push({ t, fn }); }
  shake(a) { if (!this.vr) this.shakeAmt = Math.max(this.shakeAmt, a); }
  parryTest(pos) { for (const p of this.player.parryPts) if (p.distanceTo(pos) < 0.4) return true; return false; }

  hitEnemy(e, dmg, dir, force, opts = {}) {
    if (e.dead) return;
    const at = opts.at || e.center();
    if (e.isHero) { e.takeHit(dmg, dir); if (!e.invuln && e.state !== 'guard') this.fx.impact(at, 'purple', 0.7); return; }
    const killed = e.takeHit(dmg, dir, force, opts);
    this.stats.dmg += dmg;
    this.fx.impact(at, opts.crit ? 'gold' : opts.src === 'melee' ? 'white' : 'purple', opts.heavy || opts.crit ? 1.0 : 0.7);
    this.fx.particles.burst(at, opts.src === 'melee' ? 10 : 5, opts.src === 'melee' ? 0xffffff : PURPLE, 4, 0.1, 0.3, { star: true });
    if (!opts.quiet || dmg >= 20) this.fx.text(at.clone().add(tmp.set(0, 0.35, 0)), (opts.crit ? 'КРИТ! ' : '') + Math.round(dmg), { color: opts.crit ? '#ffe060' : '#ffffff', size: opts.crit ? 0.3 : 0.22, life: 0.8 });
    if (opts.src === 'melee') { this.sfx.hit(opts.heavy); this.hitStop = Math.max(this.hitStop, opts.crit || killed ? 0.09 : 0.05); if (opts.heavy || opts.crit) this.shake(0.12); }
    this.goreHit(e, dmg, dir, opts, killed);
    if (opts.src === 'melee' || opts.src === 'weaponThrow') this.player.bloody = 1;
  }
  // Кровь и расчленение: часть тела выбирается по тому, где прошёл клинок
  goreHit(e, dmg, dir, opts, killed) {
    const G = this.gore; if (!G) return;
    const at = opts.at || e.center();
    const nd = tmp2.copy(dir).setY(Math.max(0, dir.y)); if (nd.lengthSq() < 1e-6) nd.copy(this.player.forwardFlat()); nd.normalize();
    const physical = opts.src === 'melee' || opts.src === 'throw' || opts.src === 'weaponThrow' || opts.src === 'dash' || opts.src === 'slam';
    if (physical) G.spray(at, nd.clone().add(tmp.set(0, 0.4, 0)), killed ? 20 : 10, killed ? 3 : 2.4, 0.6, 0.04);
    const who = e.corpse || e;
    if (opts.cut) {
      let key = G.pickPart(e.ch, e.severed, opts.cut.a, opts.cut.b, 0.45);
      const strong = killed || opts.crit || dmg >= 18;
      if (key === 'head' || key === 'torso') { if (!(killed || dmg >= 30 || (opts.crit && dmg >= 22))) key = strong ? (Math.random() < 0.5 ? 'armL' : 'armR') : null; }
      else if (!strong) key = null;
      if (key && e.severed.has(key)) key = null;
      if (!key && killed) key = G.pickPart(e.ch, e.severed, opts.cut.a, opts.cut.b, 0.9);
      if (key) {
        const piece = G.sever(who, key, nd.clone().multiplyScalar(2.5 + Math.min(3, dmg / 15)), { power: 1 });
        if (piece && !e.dead) e.onSever(key);
        if (piece && (key === 'head' || key === 'torso')) {
          this.fx.text(at.clone().add(tmp.set(0, 0.5, 0)), key === 'head' ? 'ОБЕЗГЛАВЛЕН!' : 'ПОПОЛАМ!', { color: '#ff5070', stroke: '#300010', size: 0.34, life: 1.1 });
          this.slowmo = Math.max(this.slowmo, this.vr ? 0.35 : 0.55);
          this.panic(at);
        }
      }
    } else if (killed && (opts.blunt || (opts.heavy && opts.src === 'melee' && opts.blunt) || (opts.src === 'slam' && Math.random() < 0.5))) {
      G.explode(who, nd, 1);
      this.slowmo = Math.max(this.slowmo, this.vr ? 0.25 : 0.4);
      this.panic(at);
    }
  }
  // соседи в ужасе: короткое оцепенение
  panic(at) {
    for (const o of this.enemies) {
      if (o.dead || o.held || o.center(tmp).distanceTo(at) > 4) continue;
      o.stun = Math.max(o.stun, 0.9);
      if (Math.random() < 0.3) this.fx.text(o.headPos(), pick(['Ч-что это?!', 'Он чудовище!', 'Бегите!', 'Кья-а-а!']), { bubble: true, size: 0.24, life: 1, follow: o.root, off: 1.2 });
    }
  }
  onKill(e) {
    this.stats.kills++;
    this.castle.note('kills');
    this.combo.n = this.combo.t > 0 ? this.combo.n + 1 : 1;
    this.combo.t = 2.5;
    this.stats.bestCombo = Math.max(this.stats.bestCombo, this.combo.n);
    if (this.combo.n >= 3) this.fx.text(this.bossHead.clone().addScaledVector(this.player.forwardFlat(), 2.2).add(tmp.set(0.6, 0.2, 0)), `${this.combo.n} ПОДРЯД!`, { color: '#ff90ff', size: 0.28, life: 1.0 });
  }
  spawnSoul(pos) {
    const m = new THREE.Mesh(new THREE.SphereGeometry(0.08, 8, 6), new THREE.MeshBasicMaterial({ color: 0xe0b0ff }));
    m.position.copy(pos);
    this.scene.add(m);
    this.souls.push({ m, v: new THREE.Vector3((Math.random() - 0.5) * 2, 3, (Math.random() - 0.5) * 2), t: 0 });
  }
  damageBoss(amount, src, kind) {
    const P = this.player;
    if (this.state === 'ending' || this.state === 'finale' || P.hp <= 0) return;
    if (P.shieldBlock(src, kind, amount)) return;
    let hp = P.hp - amount;
    if (this.state === 'heroFight') hp = Math.max(P.maxHp * 0.3, hp);
    if (this.state === 'judgement') hp = Math.max(P.maxHp * 0.08, hp);
    P.hp = hp;
    this.fx.screenFlash(0xff2040, 0.18, 4);
    this.sfx.hurt();
    this.haptic('L', 0.5, 60); this.haptic('R', 0.5, 60);
    this.shake(0.1);
    if (P.hp <= 0 && this.state === 'wave') this.fallen();
  }

  updateBoss() {
    this.camera.getWorldPosition(this.bossHead);
    this.bossPos.set(this.bossHead.x, 0, this.bossHead.z);
    this.bossCenter.set(this.bossHead.x, Math.max(0.6, this.bossHead.y - 0.6), this.bossHead.z);
  }

  // ================= Сценарий =================
  begin() {
    this.sfx.init();
    this.clearAll();
    this.destruct.reset();
    const P = this.player;
    P.hp = P.maxHp; P.mana = P.maxMana; P.broken = false; P.disabled = false; P.rageT = 0;
    for (const k in P.cd) P.cd[k] = 0;
    P.resetLoadout();
    this.resetDolly();
    if (this.vr) { this.dolly.position.copy(START); }
    this.fx.fadeTarget = 0; this.fx.fade = 0;
    this.timeScale = 1;
    this.stats = { kills: 0, dmg: 0, t0: this.time, bestCombo: 0 };
    this.running = true;
    this.world.setMood('dark');
    this.hud.clearSubs();
    document.body.classList.add('playing'); document.body.classList.remove('ended');
    this.sfx.startMusic('dark');
    this.gore.spawnProps();
    this.castle.clearTemper();
    this.castle.reset();
    this.waveIdx = -1;
    this.toHome(true);
    this.hud.title('ФИНАЛЬНЫЙ БОСС', 'Это твой замок. Осмотрись, а когда будешь готов — дёрни рычаг «Открыть ворота»', 5);
    this.hud.say(SEER, 'Когда тьма поглотит сотню храбрецов, придёт Герой пророчества...', 4);
    this.hud.say('Скелет-дворецкий', 'Доброе утро, сир. Герои толпятся у ворот. Можно не спешить: пусть помёрзнут.', 4.5);
  }
  // мирное время в замке: ворота закрыты, двери в комнаты открыты
  gateDelay() { const v = this.menu.settings.gate ?? 60; return v > 0 ? v : Infinity; }
  toHome(first = false) {
    this.state = 'home';
    this.world.openGate(false);
    this.gateT = this.gateDelay();
    this.gateWarned = false;
    if (!first) {
      this.castle.clearTemper();
      const last = this.waveIdx >= WAVES.length - 1;
      this.hud.title('Передышка', last ? 'За воротами — Герой пророчества. Ворота откроешь сам, когда будешь готов' : 'Двери замка открыты. Ворота откроются по рычагу или сами', 4);
    }
  }
  openGates() {
    if (this.state !== 'home' || !this.running) return;
    if (this.castle.room) return;
    this.gateT = 0;
    this.nextWave();
  }
  clearAll() {
    for (const e of this.enemies) e.dispose();
    this.enemies.length = 0;
    if (this.hero) { this.hero.dispose(); this.hero = null; }
    for (const s of this.souls) this.scene.remove(s.m);
    this.souls.length = 0;
    this.projectiles.clear(); this.shots.clear();
    this.timers.length = 0;
    this.powers.reset(); this.gore.clear(); this.slowmo = 0;
    if (this.pillar) { this.scene.remove(this.pillar); this.pillar = null; }
    if (this.lightSword) { this.scene.remove(this.lightSword); this.lightSword = null; }
  }
  nextWave() {
    this.waveIdx++;
    if (this.waveIdx >= WAVES.length) { this.heroIntro(); return; }
    const w = WAVES[this.waveIdx];
    this.state = 'wave';
    this.waveLabel = `Волна ${this.waveIdx + 1}/${WAVES.length}: ${w.name}`;
    this.hud.title(`Волна ${this.waveIdx + 1}`, w.name, 3);
    if (this.waveIdx > 0) this.hud.say(...WAVE_LINES[this.waveIdx], 3.5); else this.hud.say(...WAVE_LINES[0], 3.5);
    this.world.openGate(true);
    this.queue = [...w.list];
    this.spawnT = 1.5;
    this.difficulty = 1 + this.waveIdx * 0.08;
  }
  spawnEnemy(type) {
    const pos = new THREE.Vector3((Math.random() - 0.5) * 3.5, 0, GATE_Z - 0.6 + Math.random() * 0.6);
    const e = new Enemy(this, type, pos, 1 + this.waveIdx * 0.12);
    this.enemies.push(e);
    this.fx.particles.burst(e.center(), 10, 0xffffff, 1.5, 0.12, 0.4);
  }
  fallen() {
    this.state = 'fallen';
    this.castle.note('falls');
    this.player.disabled = true;
    this.hud.title('Подземелье пало раньше срока', 'Пророчество не терпит спешки. Попробуй волну снова.', 4);
    this.fx.fadeTarget = 0.7;
    this.later(4.5, () => {
      for (const e of this.enemies) e.dispose(); this.enemies.length = 0; this.projectiles.clear();
      this.powers.reset();
      const P = this.player; P.hp = P.maxHp; P.mana = P.maxMana; P.disabled = false;
      this.fx.fadeTarget = 0; this.waveIdx--; this.toHome();
    });
  }
  waveCleared() {
    this.state = 'between';
    this.world.openGate(false);
    const P = this.player;
    P.hp = Math.min(P.maxHp, P.hp + P.maxHp * 0.2);
    this.hud.title('Волна отбита!', `Повержено: ${this.stats.kills}`, 3);
    this.castle.note('waves');
    this.later(3.5, () => { if (this.state === 'between') this.toHome(); });
  }

  heroIntro() {
    this.state = 'heroIntro';
    this.waveLabel = 'Герой пророчества';
    this.sfx.stopMusic();
    this.world.setMood('hero');
    this.world.openGate(true);
    this.hud.title('???', 'Земля дрожит...', 3);
    this.hud.say(SEER, `Пала сотня храбрецов... нет — ${this.stats.kills} душ. Пророчество исполняется.`, 4);
    // столп света
    const pillar = new THREE.Mesh(new THREE.CylinderGeometry(1.2, 1.2, 30, 24, 1, true), new THREE.MeshBasicMaterial({ color: 0xffe890, transparent: true, opacity: 0, blending: THREE.AdditiveBlending, side: THREE.DoubleSide, depthWrite: false }));
    pillar.position.set(0, 15, GATE_Z + 3.5);
    this.scene.add(pillar); this.pillar = pillar;
    this.sfx.holy();
    this.later(2.5, () => {
      this.hero = new Hero(this, new THREE.Vector3(0, 0, GATE_Z + 3.5));
      this.fx.particles.burst(this.hero.center(), 80, 0xffe070, 5, 0.25, 1.2, { star: true });
      this.fx.screenFlash(0xfff0c0, 0.6, 1.5);
      this.sfx.holy();
      this.hud.title('ГЕРОЙ ПРОРОЧЕСТВА', 'Финальная битва', 4);
      this.hud.say('Герой пророчества', 'Повелитель подземелья! Я пришёл, как и было предсказано.', 3.6);
      this.hud.say('Повелитель', 'Ещё один «избранный»... Твои друзья лежат у моих ног.', 3.6);
      this.hud.say('Герой пророчества', 'Ради каждого из них — я положу этому конец!', 3.4);
    });
    const startFight = () => {
      if (!this.hero) { this.later(0.2, startFight); return; }
      this.state = 'heroFight';
      this.fightT = 0;
      this.hero.invuln = false;
      this.hero.setState('approach');
      this.sfx.startMusic('hero');
    };
    this.later(13.5, startFight);
  }
  awaken() {
    this.state = 'awaken';
    const h = this.hero;
    h.invuln = true; h.setState('kneel');
    this.projectiles.clear();
    this.sfx.stopMusic();
    this.hud.clearSubs();
    this.hud.say('Герой пророчества', 'Кх... Он... слишком силён...', 3);
    this.hud.say('Повелитель', 'Пророчество — сказка для детей. Склонись.', 3.2);
    this.hud.say('Голоса павших', '...Не сдавайся! Мы с тобой!', 3);
    this.hud.say('Герой пророчества', 'Я слышу их... Все, кто верил в меня — дайте мне силу!', 3.6);
    // души павших авантюристов летят к герою
    const n = Math.min(60, 12 + this.stats.kills * 2);
    for (let i = 0; i < n; i++) {
      this.later(3 + Math.random() * 6, () => {
        if (!this.hero) return;
        const a = Math.random() * Math.PI * 2, r = 4 + Math.random() * 7;
        const p = new THREE.Vector3(Math.cos(a) * r, 0.2, Math.sin(a) * r);
        const m = new THREE.Mesh(new THREE.SphereGeometry(0.07, 8, 6), new THREE.MeshBasicMaterial({ color: 0xfff0a0 }));
        m.position.copy(p);
        this.fx.add(m, 1.6, (it, k) => { const target = this.hero ? this.hero.center() : p; m.position.copy(p).lerp(target, k * k).setY(p.y + Math.sin(k * Math.PI) * 2.5 + (target.y - p.y) * k); this.fx.particles.spawn(m.position, tmp.set(0, 0, 0), 0xffe080, 0.18, 0.4, { star: true }); }, () => m.geometry.dispose());
      });
    }
    this.later(12.5, () => {
      h.phase = 2; h.setState('awaken'); h.hp = h.maxHp;
      this.fx.screenFlash(0xfff4c0, 0.9, 1.2);
      this.fx.particles.burst(h.center(), 120, 0xffe070, 7, 0.3, 1.2, { star: true });
      this.fx.ring(h.root.position, 0xffe070, 8, 1.0);
      this.sfx.holy(); this.sfx.boom();
      this.hud.title('ПРОБУЖДЕНИЕ', 'Сила пророчества', 3);
      this.hud.say('Герой пророчества', 'Это конец, Повелитель. Свет — со мной!', 3);
    });
    this.later(15.5, () => {
      this.state = 'judgement';
      this.judgeT = 0;
      h.setState('approach');
      this.sfx.startMusic('hero');
    });
  }
  finale() {
    if (this.state === 'finale') return;
    this.state = 'finale';
    const h = this.hero, P = this.player;
    P.breakWeapon();
    P.disabled = true;
    this.hud.clearSubs();
    this.hud.say('Герой пророчества', 'Клинок пророчества — пронзи тьму!', 3);
    h.setState('final');
    this.sfx.stopMusic();
    // гигантский меч света
    const sw = new THREE.Group();
    const blade = new THREE.Mesh(new THREE.BoxGeometry(1.2, 9, 0.2), new THREE.MeshBasicMaterial({ color: 0xfff6d0 }));
    const glow = new THREE.Mesh(new THREE.BoxGeometry(1.8, 9.6, 0.6), new THREE.MeshBasicMaterial({ color: 0xffd860, transparent: true, opacity: 0.4, blending: THREE.AdditiveBlending, depthWrite: false }));
    const guard = new THREE.Mesh(new THREE.BoxGeometry(4, 0.6, 0.6), new THREE.MeshBasicMaterial({ color: 0xffe070 }));
    guard.position.y = 4.8; sw.add(blade, glow, guard);
    const fwd = P.forwardFlat();
    const target = this.bossPos.clone().addScaledVector(fwd, 1.2);
    sw.position.copy(target).setY(25);
    this.scene.add(sw); this.lightSword = sw;
    this.sfx.holy();
    this.later(1.5, () => { this.timeScale = 0.3; this.hud.title('', '', 0.01); });
    this.fx.add(new THREE.Group(), 3.2, (it, k) => {
      sw.position.y = 25 - 20.5 * Math.min(1, k * k * 1.3);
      for (let i = 0; i < 3; i++) this.fx.particles.spawn(sw.position.clone().add(tmp.set((Math.random() - 0.5) * 1.5, -4.5, (Math.random() - 0.5))), tmp2.set(0, 3, 0), 0xffe080, 0.3, 0.5, { star: true });
      if (k >= 0.86 && !it.hit) {
        it.hit = true;
        this.fx.screenFlash(0xffffff, 1.0, 0.5);
        this.fx.ring(this.bossPos, 0xffe070, 10, 1.5);
        this.sfx.boom(); this.sfx.holy(); this.sfx.shatter();
        P.hp = 0;
        this.timeScale = 0.15;
      }
    });
    this.later(3.0, () => {
      this.timeScale = 1;
      this.fx.fadeTarget = 1;
      this.hud.say('Повелитель', 'Так вот каково это... быть финальным боссом...', 3.6);
      this.hud.say('Герой пророчества', 'Прощай, Повелитель. Подземелье свободно.', 3.6);
    });
    this.later(10.5, () => this.ending());
  }
  ending() {
    this.state = 'ending';
    this.running = false;
    const t = Math.round(this.time - this.stats.t0);
    const mm = Math.floor(t / 60), ss = String(t % 60).padStart(2, '0');
    document.body.classList.remove('playing'); document.body.classList.add('ended');
    if (document.pointerLockElement) document.exitPointerLock();
    const el = document.getElementById('endstats');
    if (el) el.innerHTML = `<div><b>${this.stats.kills}</b><span>авантюристов повержено</span></div><div><b>${mm}:${ss}</b><span>время правления</span></div><div><b>${this.stats.bestCombo}</b><span>лучшая серия</span></div>`;
    this.hud.title('КОНЕЦ', 'Пророчество исполнилось. Нажми курок, чтобы сыграть снова', 9999);
    this.fx.fadeTarget = 0.85;
  }

  // ================= Кадр =================
  frame() {
    const rdt = Math.min(0.05, this.clock.getDelta());
    this.hitStop -= rdt;
    this.slowmo -= rdt;
    const xrIn = this.vr ? this.readXR() : null;
    if (!this.vr && this.menu.open) this.menu.close();
    const paused = this.menu.open;
    const dt = paused ? 0 : rdt * this.timeScale * (this.hitStop > 0 ? 0.08 : 1) * (this.slowmo > 0 ? 0.3 : 1);
    if (!paused) this.time += rdt;
    this.scene.updateMatrixWorld();
    this.updateBoss();
    if (this.running && !paused) this.player.update(rdt, xrIn); else this.player.updateBody(rdt);
    this.updateBoss();
    this.powers.update(dt, rdt);
    this.gore.update(dt);
    this.destruct.update(dt);
    this.world.update(dt, this.time);

    // таймеры сценария
    for (let i = this.timers.length - 1; i >= 0; i--) { const tm = this.timers[i]; tm.t -= dt; if (tm.t <= 0) { this.timers.splice(i, 1); tm.fn(); } }

    // мирное время: таймер ворот
    if (this.state === 'home' && this.running && !paused) {
      const P = this.player;
      P.hp = Math.min(P.maxHp, P.hp + rdt * 8);
      if (this.gateT !== Infinity) this.gateT -= rdt;
      const last = this.waveIdx >= WAVES.length - 1;
      if (last && this.gateT !== Infinity) this.gateT = Math.max(this.gateT, 1); // героя пророчества впускаем только рычагом
      if (this.gateT <= 0) {
        if (this.castle.room) { if (!this.gateWarned) { this.gateWarned = true; this.hud.say('Скелет-дворецкий', 'Сир, герои у ворот! Вернитесь в тронный зал.', 4); } }
        else if (this.castle.since > 1.5 && !this.castle.fading) this.openGates();
      }
      const t = Math.max(0, Math.ceil(this.gateT));
      this.waveLabel = this.gateT === Infinity || last ? 'Покой · ворота по рычагу' : `Покой · ворота через ${Math.floor(t / 60)}:${String(t % 60).padStart(2, '0')}`;
    }
    this.castle.update(dt, rdt);

    // спавн волн
    if (this.state === 'wave') {
      this.spawnT -= dt;
      const alive = this.enemies.filter(e => !e.dead).length;
      if (this.queue.length && this.spawnT <= 0 && alive < 9) { this.spawnEnemy(this.queue.shift()); this.spawnT = 0.9; }
      if (!this.queue.length && alive === 0 && this.enemies.every(e => e.gone)) this.waveCleared();
    }
    for (const e of this.enemies) e.update(dt);
    for (let i = this.enemies.length - 1; i >= 0; i--) if (this.enemies[i].gone && this.enemies[i].deadT > 1.2) this.enemies.splice(i, 1);
    if (this.hero) this.hero.update(dt);
    this.projectiles.update(dt);
    this.shots.update(dt);
    this.combo.t -= dt;

    // души поверженных летят к Повелителю
    for (let i = this.souls.length - 1; i >= 0; i--) {
      const s = this.souls[i];
      s.t += dt;
      tmp.copy(this.bossCenter).sub(s.m.position);
      const d = tmp.length();
      s.v.lerp(tmp.normalize().multiplyScalar(9), Math.min(1, dt * (1 + s.t * 3)));
      s.m.position.addScaledVector(s.v, dt);
      if (Math.random() < 0.6) this.fx.particles.spawn(s.m.position, tmp2.set(0, 0, 0), PURPLE, 0.15, 0.35, { star: true });
      if (d < 0.5 || s.t > 4) {
        this.scene.remove(s.m); s.m.geometry.dispose(); this.souls.splice(i, 1);
        const P = this.player;
        if (this.running && P.hp > 0) { P.mana = Math.min(P.maxMana, P.mana + 10); P.hp = Math.min(P.maxHp, P.hp + 6); }
      }
    }

    // логика финальной битвы
    if (this.state === 'heroFight') {
      this.fightT += dt;
      const h = this.hero, P = this.player;
      if (h.hp <= h.maxHp * 0.5 || this.fightT > 55 || P.hp <= P.maxHp * 0.3 + 1) this.awaken();
    }
    if (this.state === 'judgement') {
      this.judgeT += dt;
      const P = this.player;
      if (this.judgeT > 7 && !P.broken) P.breakWeapon();
      if (P.hp <= P.maxHp * 0.08 + 1 || this.judgeT > 14) this.finale();
    }
    if (this.pillar) { const m = this.pillar.material; const target = this.state === 'heroIntro' ? 0.5 : 0; m.opacity += (target - m.opacity) * Math.min(1, dt * 2); this.pillar.rotation.y += dt; if (m.opacity < 0.01 && this.state !== 'heroIntro') { this.scene.remove(this.pillar); this.pillar = null; } }
    // финал: камера падает (только без VR)
    if (this.state === 'finale' && !this.vr && this.player.hp <= 0) { this.player.pitch = Math.min(0.9, this.player.pitch + rdt * 0.4); this.camera.position.y = Math.max(0.6, this.camera.position.y - rdt * 0.5); this.camera.rotation.set(this.player.pitch, this.player.yaw, Math.min(0.6, (this.camera.rotation.z || 0) + rdt * 0.3), 'YXZ'); }
    else if (!this.vr && this.state !== 'finale' && this.state !== 'ending') this.camera.position.y = 1.7;

    this.fx.update(dt);
    this.hud.update(rdt);
    this.vrControls.update(rdt);

    // тряска камеры (только мышь/клавиатура)
    let ox = 0, oy = 0;
    if (!this.vr && this.shakeAmt > 0) { this.shakeAmt = Math.max(0, this.shakeAmt - rdt * 1.5); ox = (Math.random() - 0.5) * this.shakeAmt * 0.15; oy = (Math.random() - 0.5) * this.shakeAmt * 0.15; this.camera.position.x = ox; this.camera.position.z = oy; }
    else if (!this.vr) { this.camera.position.x = 0; this.camera.position.z = 0; }

    this.renderer.render(this.scene, this.camera);
  }
}
