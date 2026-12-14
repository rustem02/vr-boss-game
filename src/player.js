// Повелитель подземелья — это игрок. Управление: VR-контроллеры или мышь/клавиатура.
// Обе руки равноправны: каждая может достать оружие со спины, колдовать своим заклинанием,
// стрелять магией пальца, хватать, держать телекинез и ставить щит.
import * as THREE from 'three';
import { chargeOrb, animateOrb, vortex } from './vfx.js';
import { RuneStroke, castRune } from './runes.js';
import { WEAPONS, LOOSE_WEAPONS, buildWeaponMesh, swingPose, setDissolve } from './weapons.js';
import { SPELLS, BIG, castSpell, castBig, fingerTick, fingerStop, weaponSkill, aoe, clapWave } from './magic.js';
import { Trail } from './fx.js';
import { ARENA_R, keepIn, regionAt } from './world.js';
import { PURPLE, PURPLE_HOT } from './toon.js';
import { Hand } from './hands.js';

const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3(), tmp3 = new THREE.Vector3(), tmpQ = new THREE.Quaternion();
const UP = new THREE.Vector3(0, 1, 0);

// Оружие на теле (координаты относительно головы, без наклона: +X вправо, −Z вперёд).
// pos — где рукоять, dir — куда смотрит клинок.
const SLOT_DEFS = [
  { w: 0, pos: [0.2, -0.12, 0.16], dir: [-0.45, -1, 0.22] },   // меч — за правым плечом
  { w: 1, pos: [-0.2, -0.12, 0.16], dir: [0.45, -1, 0.22] },   // секира — за левым плечом
  { w: 4, pos: [0, 0.1, 0.2], dir: [0.18, -1, 0.14] },          // копьё — над затылком
  { w: 2, pos: [0, -0.62, 0.22], dir: [0, -1, 0.18] },          // молот — на пояснице
  { w: 3, pos: [0.27, -0.8, -0.02], dir: [0.05, -1, 0.15] },    // кинжал — правое бедро
  { w: 3, pos: [-0.27, -0.8, -0.02], dir: [-0.05, -1, 0.15] },  // кинжал — левое бедро
];
const BACK_SCALE = 0.55;   // на спине оружие уменьшено, в руке вырастает до полного размера
const REACH_SLOT = 0.27, REACH_CATCH = 0.45;
const MERGE_DIST = 0.3, MERGE_COST = 55;
// чужое оружие воткнуто в пол арены: x, z, поворот
const LOOSE_SPOTS = [[-8.2, 2.4, 0.4], [8.2, 2.4, 2.6], [-6, -6, -0.9], [6, -6, 4.0]];
const DIS_T = 0.32;        // сборка / распад оружия, сек
const STUCK_T = 4;         // столько своё брошенное оружие торчит, потом возвращается на спину
const RECALL_CONE = 0.3;   // угол наведения для призыва оружия в руку
const WALL_STICK = 17.3, CEIL = 11.8;
const tipLen = d => Math.max(...d.hits.map(h => -h[2] + h[3]));

function orbMesh(r, color = 0xf0d0ff) {
  const m = new THREE.Mesh(new THREE.SphereGeometry(r, 14, 10), new THREE.MeshBasicMaterial({ color }));
  const halo = new THREE.Mesh(new THREE.SphereGeometry(r * 1.9, 14, 10), new THREE.MeshBasicMaterial({ color: PURPLE, transparent: true, opacity: 0.4, blending: THREE.AdditiveBlending, depthWrite: false }));
  m.add(halo); m.userData.halo = halo;
  return m;
}
function shieldMesh() {
  const g = new THREE.Group();
  const disc = new THREE.Mesh(new THREE.CircleGeometry(0.42, 6), new THREE.MeshBasicMaterial({ color: 0x7030d0, transparent: true, opacity: 0.28, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }));
  const rim = new THREE.Mesh(new THREE.RingGeometry(0.38, 0.44, 6), new THREE.MeshBasicMaterial({ color: 0xd8a0ff, transparent: true, opacity: 0.9, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }));
  const inner = new THREE.Mesh(new THREE.RingGeometry(0.18, 0.21, 6), new THREE.MeshBasicMaterial({ color: 0xb070ff, transparent: true, opacity: 0.7, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }));
  disc.rotation.z = rim.rotation.z = inner.rotation.z = Math.PI / 6;
  g.add(disc, rim, inner); g.userData = { disc, rim, inner };
  g.visible = false;
  return g;
}

export class Player {
  constructor(game) {
    this.game = game;
    const { camera, scene } = game;
    this.maxHp = 650; this.hp = this.maxHp;
    this.maxMana = 200; this.mana = this.maxMana;
    this.cd = { dash: 0, roar: 0, rage: 0, skill: 0, clap: 0, big: 0, rune: 0 };
    this.cdMax = { dash: 2.5, roar: 9, rage: 22, skill: 3.5, clap: 1.5, big: 4, rune: 1 };
    this.rageT = 0; this.broken = false; this.disabled = false; this.bloody = 0;
    this.yaw = 0; this.pitch = 0;
    this.keys = new Set(); this.mouse = { l: false, r: false }; this.wheel = 0; this.qEdge = false;
    this.dash = null; this.slamCd = 0; this.parryPts = [];
    this.flying = [];
    this.merge = null;

    // тело: точка крепления оружия, следует за головой с плавным поворотом
    this.body = new THREE.Group(); scene.add(this.body); this.bodyYaw = 0;
    this.slots = SLOT_DEFS.map((s, i) => {
      const def = WEAPONS[s.w], mesh = buildWeaponMesh(def);
      const z = new THREE.Vector3(...s.dir).normalize().negate();   // клинок вдоль −Z
      const x = new THREE.Vector3(0, 0, 1).addScaledVector(z, -z.z).normalize(); // плоскость клинка прилегает к спине
      const y = new THREE.Vector3().crossVectors(z, x);
      const quat = new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(x, y, z));
      const slot = { i, def, pos: new THREE.Vector3(...s.pos), quat, mesh, hand: null, fly: null, grow: 1, hover: 0, dis: 0, disDir: 0 };
      this.toBody(slot);
      return slot;
    });
    // чужое оружие на арене
    this.loose = LOOSE_WEAPONS.map((def, i) => {
      const L = { i: 100 + i, def, mesh: buildWeaponMesh(def), loose: true, spot: LOOSE_SPOTS[i % LOOSE_SPOTS.length], hand: null, fly: null, grow: 1, hover: 0, dis: 0, disDir: 0 };
      this.placeLoose(L);
      return L;
    });

    this.H = { R: this.newHand('R'), L: this.newHand('L') };
    // режим мыши: руки — дети камеры
    this.deskR = new THREE.Group(); this.deskL = new THREE.Group();
    camera.add(this.deskR, this.deskL);
    this.deskR.add(this.H.R.hold); this.deskL.add(this.H.L.hold);
    this.swing = { t: -1, hand: 'R', id: 0 };
    this.mergeOrb = chargeOrb(0.09, true); this.mergeOrb.visible = false; scene.add(this.mergeOrb);
  }

  newHand(h) {
    const left = h === 'L', g = this.game;
    const hold = new THREE.Group();
    // поворот кисти: держит оружие — кулак на ребре; пустая — тыльной стороной вверх; заряд — ладонью вперёд
    const orient = new THREE.Group(); hold.add(orient);
    const model = new Hand(left); orient.add(model.root);
    const orb = chargeOrb(0.035); orb.visible = false; orient.add(orb);
    orb.position.set(left ? 0.075 : -0.075, -0.04, -0.03); // перед ладонью
    const shield = shieldMesh(); g.scene.add(shield);
    const trail = new Trail(g.scene, 0xe0b0ff);
    return {
      h, left, hold, orient, oq: new THREE.Quaternion(), gest: null, velHist: [], model, orb, shield, trail, slot: null, hidden: 0, prev: [], spellIdx: left ? 1 : 0,
      charge: null, finger: null, fingerSt: {}, shieldOn: false, shieldPrev: null, shieldVel: new THREE.Vector3(), bashCd: new Map(),
      guardT: -1, last: {}, vel: new THREE.Vector3(), prevPos: null, hoverSlot: null, raw: { trig: 0, grip: 0, touch: false, thumb: false },
    };
  }

  get dmgMult() { return this.rageT > 0 ? 1.8 : 1; }
  get vr() { return this.game.vr; }
  get holdR() { return this.H.R.hold; }
  get holdL() { return this.H.L.hold; }
  spell(h) { return SPELLS[this.H[h].spellIdx]; }
  weaponIn(h) { const s = this.H[h].slot; return s ? s.def : null; }

  // ===== оружие на теле =====
  toBody(slot, form = false) {
    slot.hand = null; slot.fly = null;
    this.body.add(slot.mesh);
    slot.mesh.position.copy(slot.pos); slot.mesh.quaternion.copy(slot.quat); slot.mesh.scale.setScalar(BACK_SCALE);
    slot.mesh.visible = !this.broken;
    slot.dis = form ? 1 : 0; slot.disDir = form ? -1 : 0; setDissolve(slot.mesh, slot.dis);
  }
  // чужое оружие воткнуто в пол на своём месте
  placeLoose(L) {
    const [x, z, yaw] = L.spot, tilt = 0.22, m = L.mesh;
    L.hand = null; L.fly = null; L.dis = 0; L.disDir = 0; setDissolve(m, 0);
    this.game.scene.add(m); m.scale.setScalar(1); m.visible = true;
    const dir = new THREE.Vector3(Math.sin(tilt) * Math.cos(yaw), -Math.cos(tilt), Math.sin(tilt) * Math.sin(yaw));
    m.quaternion.setFromUnitVectors(new THREE.Vector3(0, 0, -1), dir);
    m.position.set(x, 0, z).addScaledVector(dir, -(tipLen(L.def) - 0.14));
  }
  slotWorld(slot, v = new THREE.Vector3()) { return this.body.localToWorld(v.copy(slot.pos)); }
  // how: 'back' — собрать из частиц со спины, 'catch' — поймать готовое, 'pick' — поднять чужое
  draw(h, slot, how = 'back') {
    const H = this.H[h], g = this.game;
    if (H.slot || slot.hand || this.broken) return;
    const from = slot.mesh.getWorldPosition(new THREE.Vector3());
    if (slot.fly) this.flying = this.flying.filter(f => f !== slot.fly);
    slot.fly = null; slot.hand = h; H.slot = slot;
    H.hold.add(slot.mesh); slot.mesh.position.set(0, 0, 0); slot.mesh.quaternion.identity();
    slot.grow = 1; slot.mesh.scale.setScalar(1);
    slot.mesh.visible = true;
    H.prev = []; H.hidden = 0;
    H.trail.setColor(slot.def.color);
    if (slot.mesh.material.emissive) slot.mesh.material.emissive.setRGB(0, 0, 0);
    slot.hover = 0;
    const hp = H.hold.getWorldPosition(tmp3).clone(), P = g.fx.particles;
    if (how === 'back') {
      // оружие исчезает со спины и собирается в руке из потока частиц
      slot.dis = 1; slot.disDir = -1; setDissolve(slot.mesh, 1);
      for (let i = 0; i < 22; i++) {
        const st = from.clone().add(tmp.set(Math.random() - 0.5, Math.random() - 0.5, Math.random() - 0.5).multiplyScalar(0.25));
        const life = 0.18 + Math.random() * 0.14;
        P.spawn(st, tmp2.subVectors(hp, st).divideScalar(life), i % 3 ? PURPLE : 0xffffff, 0.05 + Math.random() * 0.03, life, { drag: 0, star: i % 4 === 0 });
      }
      g.sfx.forge && g.sfx.forge();
    } else {
      slot.dis = 0; slot.disDir = 0; setDissolve(slot.mesh, 0);
      P.burst(hp, 14, PURPLE_HOT, 2, 0.1, 0.35, { star: true });
      g.sfx.clang();
    }
    g.haptic(h, 0.8, 60);
    g.hud && g.hud.toast(slot.def.name);
  }
  // вернуть оружие на спину (летит назад), throwVel — бросок
  // throwVel — бросок; без него своё оружие рассыпается и собирается на спине, чужое падает на пол
  letGo(h, throwVel) {
    const H = this.H[h], slot = H.slot; if (!slot) return;
    H.slot = null; slot.hand = null;
    const m = slot.mesh;
    m.updateWorldMatrix(true, false);
    m.getWorldPosition(tmp); m.getWorldQuaternion(tmpQ);
    this.game.scene.add(m); m.position.copy(tmp); m.quaternion.copy(tmpQ); m.scale.setScalar(1);
    const mode = throwVel ? 'throw' : slot.loose ? 'drop' : 'dis';
    const vel = throwVel ? this.aimAssist(m.position, throwVel) : H.vel.clone().multiplyScalar(0.4);
    const f = { slot, mesh: m, def: slot.def, vel, t: 0, mode, hits: new Set(), spin: slot.def.reach ? 0 : (slot.def.heavy ? 14 : 20), thrower: h };
    if (mode === 'throw' && f.spin) {
      // ровное вращение «через голову» в плоскости полёта: ось — поперёк скорости, остриё в начале смотрит вверх
      const ax = new THREE.Vector3().crossVectors(vel, UP);
      if (ax.lengthSq() < 1e-4) ax.crossVectors(this.forwardFlat(), UP);
      ax.normalize();
      const tip = UP.clone().addScaledVector(ax, -UP.dot(ax)).normalize();
      const Z = tip.clone().negate(), Y = new THREE.Vector3().crossVectors(Z, ax);
      f.axis = ax; f.ang = 0; f.base = new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(ax, Y, Z));
    }
    slot.fly = f; this.flying.push(f);
    if (mode === 'dis') this.unforge(slot);
    if (throwVel) {
      this.game.sfx.whoosh(); this.game.haptic(h, 0.6, 50);
      this.game.fx.text(this.game.bossHead.clone().addScaledVector(this.forwardFlat(), 1.6), 'Бросок оружия!', { color: '#e0b0ff', size: 0.18, life: 0.5 });
    }
  }
  hideWeapon(h, t) { this.H[h].hidden = t; }
  handPos(h = 'R', v = new THREE.Vector3()) { return this.H[h].hold.getWorldPosition(v); }

  resetLoadout() {
    for (const h of ['R', 'L']) { const H = this.H[h]; H.slot = null; this.stopCharge(h); this.stopFinger(h); H.shieldOn = false; H.shield.visible = false; H.rune = null; H.gest = null; if (H.stroke) H.stroke.clear(); }
    for (const f of this.flying) this.game.scene.remove(f.mesh);
    this.flying.length = 0; this.merge = null; this.mergeOrb.visible = false; this.stopMergeSnd();
    this.broken = false;
    for (const s of this.slots) this.toBody(s);
    for (const L of this.loose) this.placeLoose(L);
  }
  breakWeapon() {
    if (this.broken) return;
    for (const h of ['R', 'L']) { const S = this.H[h].slot; if (S && S.loose) this.letGo(h, null); }
    this.broken = true;
    let any = false;
    for (const s of this.slots) {
      if (s.hand || s.fly) {
        any = true;
        const p = s.mesh.getWorldPosition(new THREE.Vector3());
        for (let i = 0; i < 6; i++) this.game.fx.particles.burst(p, 10, i % 2 ? 0xc8c0e0 : PURPLE, 5, 0.25, 1.0, { grav: 6 });
      }
      if (s.hand) this.H[s.hand].slot = null;
      if (s.fly) this.game.scene.remove(s.mesh);
      this.toBody(s); s.mesh.visible = false;
    }
    this.flying = this.flying.filter(f => f.slot.loose);
    this.game.sfx.shatter();
    this.game.fx.text(this.game.bossHead.clone().addScaledVector(this.forwardFlat(), 2.2), any ? 'Оружие разбито!' : 'Твоё оружие рассыпалось в прах!', { color: '#ffe080', size: 0.25, life: 1.5 });
  }

  // ===== VR: переносим руки на контроллеры =====
  attachHand(h, grip) {
    const H = this.H[h];
    grip.add(H.hold);
    H.hold.position.set(0, 0, 0); H.hold.quaternion.identity();
    H.prev = [];
  }
  attachDesktop() {
    this.deskR.add(this.H.R.hold); this.deskL.add(this.H.L.hold);
    this.H.R.hold.position.set(0, 0, 0); this.H.L.hold.position.set(0, 0, 0);
    this.H.R.hold.quaternion.identity(); this.H.L.hold.quaternion.identity();
    this.deskR.visible = this.deskL.visible = true;
  }

  // h: 'L' | 'R' (или true = левая)
  aim(h) {
    if (h === true) h = 'L'; else if (h === false || h == null) h = 'R';
    const origin = new THREE.Vector3(), dir = new THREE.Vector3();
    const src = this.vr ? (h === 'L' ? this.game.xr.rayL : this.game.xr.rayR) : null;
    if (src) {
      src.getWorldPosition(origin);
      dir.set(0, 0, -1).applyQuaternion(src.getWorldQuaternion(tmpQ));
    } else {
      this.game.camera.getWorldPosition(origin);
      this.game.camera.getWorldDirection(dir);
      origin.lerp(this.H[h].hold.getWorldPosition(tmp), 0.5);
    }
    return { origin, dir };
  }
  palm(h, v = new THREE.Vector3()) { return this.H[h].orb.getWorldPosition(v); }
  // куда смотрит ладонь (в мире)
  palmNormal(h) {
    const H = this.H[h];
    return new THREE.Vector3(h === 'R' ? -1 : 1, 0, 0).applyQuaternion(H.orient.getWorldQuaternion(tmpQ)).normalize();
  }
  // самая быстрая скорость руки за последние ~0.12 с (бросок не «глохнет» при отпускании)
  peakVel(h) {
    const H = this.H[h], now = this.game.time;
    let best = H.vel.clone();
    for (const x of H.velHist) if (now - x.t < 0.12 && x.v.lengthSq() > best.lengthSq()) best.copy(x.v);
    return best;
  }
  // лёгкая доводка заклинания к врагу рядом с направлением выстрела
  spellAssist(from, dir) {
    let best = null, ba = 0.2;
    for (const e of this.game.targets()) {
      if (e.dead) continue;
      const v = e.center(new THREE.Vector3()).sub(from), d = v.length();
      if (d > 30 || d < 1) continue;
      const a = v.normalize().angleTo(dir);
      if (a < ba) { ba = a; best = v; }
    }
    if (best) dir.lerp(best, 0.6).normalize();
    return dir;
  }
  // короткие движения пальцев: выстрел, бросок, хват, отпускание
  gesture(h, kind) { this.H[h].gest = { kind, at: this.game.time }; }
  // разворот кисти относительно контроллера: свободная рука — тыльной стороной вверх, при касте — ладонью вперёд
  orientHand(h, dt) {
    const H = this.H[h];
    let mode = 'id';
    if (this.vr && !H.slot) mode = (H.charge || H.shieldOn || this.merge || this.game.powers.hands[h].tk && this.game.powers.holding(h)) ? 'cast' : 'relax';
    if (mode === 'id') tmpQ.identity();
    else {
      const ray = h === 'L' ? this.game.xr.rayL : this.game.xr.rayR;
      if (!ray) tmpQ.identity();
      else {
        const lq = H.hold.getWorldQuaternion(new THREE.Quaternion()).invert().multiply(ray.getWorldQuaternion(new THREE.Quaternion()));
        const f = new THREE.Vector3(0, 0, -1).applyQuaternion(lq), u = new THREE.Vector3(0, 1, 0).applyQuaternion(lq);
        const right = new THREE.Vector3().crossVectors(f, u).normalize();
        let X, Y;
        if (mode === 'relax') {
          const back = u.clone().addScaledVector(right, h === 'R' ? 0.3 : -0.3).normalize();
          X = h === 'R' ? back : back.clone().negate();
          const fo = f.clone().addScaledVector(back, -f.dot(back)).normalize();
          Y = fo.negate();
        } else {
          X = h === 'R' ? f.clone().negate() : f.clone();
          const uo = u.clone().addScaledVector(f, -u.dot(f)).normalize();
          Y = uo.negate();
        }
        const Z = new THREE.Vector3().crossVectors(X, Y);
        tmpQ.setFromRotationMatrix(new THREE.Matrix4().makeBasis(X, Y, Z));
      }
    }
    H.oq.slerp(tmpQ, Math.min(1, dt * 14));
    H.orient.quaternion.copy(H.oq);
  }

  // ===== способности =====
  magicBlocked(cost) {
    const g = this.game;
    if (g.hero && g.hero.phase >= 2) {
      g.fx.text(g.bossHead.clone().addScaledVector(this.forwardFlat(), 2), 'Магия не действует!', { color: '#ffe080', size: 0.18, life: 1 });
      this.mana = Math.max(0, this.mana - cost * 0.5);
      return true;
    }
    return false;
  }
  startCharge(h) {
    const H = this.H[h];
    if (this.disabled || H.charge || H.slot || this.game.powers.holding(h)) return;
    const sp = this.spell(h);
    if (this.mana < sp.cost * 0.4) { this.game.hud.toast('Мало маны'); return; }
    H.charge = { t: 0, sp };
    H.orb.visible = true;
    this.game.sfx.pop && this.game.sfx.pop();
    H.snd = this.game.sfx.loop ? this.game.sfx.loop('MACHMisc_MachineHum_LOOP_01', 0.1, 1.5) : null;
  }
  stopCharge(h) { const H = this.H[h]; H.charge = null; H.orb.visible = false; if (H.snd) { H.snd.stop(); H.snd = null; } }
  stopMergeSnd() { if (this.mergeSnd) { this.mergeSnd.stop(); this.mergeSnd = null; } }
  fireCharge(h) {
    const H = this.H[h], C = H.charge; if (!C) return;
    this.stopCharge(h);
    const k = Math.min(1, C.t / C.sp.charge);
    if (C.t < 0.08 && !this.vr) { /* щелчок мышью — быстрый слабый выстрел */ }
    const cost = C.sp.cost * (0.4 + 0.6 * k);
    if (this.mana < cost) { this.game.hud.toast('Мало маны'); return; }
    if (this.magicBlocked(cost)) return;
    this.mana -= cost;
    const { origin, dir } = this.aim(h);
    // выстрел из ладони: летит туда, куда смотрит ладонь (в позе заряда она развёрнута по лучу руки), с лёгкой доводкой к врагу
    const from = this.palm(h);
    if (this.vr) { const pn = this.palmNormal(h); if (pn.dot(dir) > 0.5) dir.lerp(pn, 0.5).normalize(); }
    this.spellAssist(from, dir);
    castSpell(this.game, C.sp.id, from, dir, 0.6 + 0.9 * k);
    this.gesture(h, 'fire');
    if (k >= 1) this.game.fx.text(from.clone().addScaledVector(dir, 0.8), 'Полный заряд!', { color: '#ffb0ff', size: 0.14, life: 0.5 });
    this.game.haptic(h, 0.4 + 0.6 * k, 80 + 80 * k);
  }
  nextSpell(h, d = 1) {
    const H = this.H[h];
    H.spellIdx = (H.spellIdx + d + SPELLS.length) % SPELLS.length;
    if (H.charge) H.charge.sp = this.spell(h);
    this.game.hud && this.game.hud.toast((h === 'L' ? 'Левая: ' : 'Правая: ') + this.spell(h).name);
  }
  // мощная магия двумя руками
  fireMerge() {
    const M = this.merge; if (!M) return;
    this.merge = null; this.mergeOrb.visible = false; this.stopMergeSnd();
    this.stopCharge('R'); this.stopCharge('L');
    const k = Math.min(1, M.t / 1.4);
    if (k < 0.35) { this.game.hud.toast('Слабый заряд рассеялся'); return; }
    const cost = MERGE_COST * (0.5 + 0.5 * k);
    if (this.mana < cost) { this.game.hud.toast('Мало маны для мощной магии'); return; }
    if (this.cd.big > 0) return;
    if (this.magicBlocked(cost)) return;
    this.mana -= cost; this.cd.big = this.cdMax.big;
    const kind = this.bigKind();
    const getAim = () => {
      const a = this.aim('R'), b = this.aim('L');
      return { origin: this.palm('R').lerp(this.palm('L'), 0.5), dir: a.dir.add(b.dir).normalize() };
    };
    castBig(this.game, kind, getAim, 0.7 + 0.5 * k);
    this.game.haptic('L', 1, 250); this.game.haptic('R', 1, 250);
  }
  bigKind() {
    let y;
    if (this.vr) {
      const v = tmp.copy(this.H.R.vel).add(this.H.L.vel).multiplyScalar(0.5);
      if (v.y > 2.2) return 'meteor';
      if (v.y < -2.2) return 'nova';
      y = this.aim('R').dir.add(this.aim('L').dir).normalize().y;
    } else y = this.game.camera.getWorldDirection(tmp).y;
    return y > 0.5 ? 'meteor' : y < -0.5 ? 'nova' : 'beam';
  }
  tryClap() {
    if (this.disabled || this.cd.clap > 0) return;
    if (this.mana < 20) { this.game.hud.toast('Мало маны'); return; }
    this.mana -= 20; this.cd.clap = this.cdMax.clap;
    const origin = this.vr ? this.palm('R').lerp(this.palm('L'), 0.5) : this.game.bossCenter.clone();
    clapWave(this.game, origin, this.forwardFlat());
    this.game.haptic('L', 1, 120); this.game.haptic('R', 1, 120);
  }
  // магия пальца
  startFinger(h) {
    const H = this.H[h];
    if (this.disabled || H.slot) return;
    if (this.game.hero && this.game.hero.phase >= 2) { this.magicBlocked(0); return; }
    H.finger = this.spell(h).finger; H.fingerSt = H.fingerSt || {};
    H.fingerSt.t = 0; H.fingerSt.cd = 0;
  }
  stopFinger(h) { const H = this.H[h]; if (!H.finger) return; H.finger = null; fingerStop(H.fingerSt); }
  fingerTip(h, v = new THREE.Vector3()) {
    const H = this.H[h];
    if (!this.vr) return H.hold.localToWorld(v.set(H.left ? 0.04 : -0.04, -0.02, -0.15));
    const F = H.model.fingers[0], b = F.bones[2];
    return b.localToWorld(v.set(0, -F.L[2], 0));
  }

  trySkill(h) {
    const H = this.H[h];
    if (this.disabled || this.cd.skill > 0 || H.hidden > 0 || !H.slot) return;
    this.cd.skill = this.cdMax.skill;
    const { dir } = this.aim(h);
    weaponSkill(this.game, H.slot.def, this.handPos(h), dir, this, h);
    if (!this.vr && this.swing.t < 0) this.startSwing(h);
    this.game.haptic(h, 0.8, 100);
  }
  tryDash(moveDir) {
    if (this.disabled || this.cd.dash > 0) return;
    this.cd.dash = this.cdMax.dash;
    const d = moveDir && moveDir.lengthSq() > 0.01 ? moveDir.clone().normalize() : this.forwardFlat();
    this.dash = { dir: d, t: 0, hit: new Set() };
    this.game.sfx.swing(true);
    this.game.fx.text(this.game.bossHead.clone().addScaledVector(d, 1.5), 'Тёмный рывок!', { color: '#e0b0ff', size: 0.2, life: 0.6 });
  }
  tryRoar() {
    if (this.disabled || this.cd.roar > 0) return;
    this.cd.roar = this.cdMax.roar;
    const g = this.game, c = g.bossPos.clone();
    g.fx.ring(c, PURPLE, 7, 0.7, 0.1); g.fx.ring(c, 0xffffff, 4, 0.4, 0.5);
    g.fx.text(g.bossHead.clone().addScaledVector(this.forwardFlat(), 2).setY(g.bossHead.y + 0.3), 'ГРРРАААА!!', { color: '#ff80ff', size: 0.5, life: 1.2, font: 'bold 90px sans-serif' });
    aoe(g, c, 6, 12 * this.dmgMult, 6, { src: 'roar', stun: 2.2, lift: 2.5 });
    if (g.hero && g.hero.phase === 1 && g.hero.state !== 'intro') { g.hero.vel.addScaledVector(tmp.subVectors(g.hero.root.position, c).setY(0).normalize(), 5); }
    g.sfx.roar(); g.shake(0.4);
    g.haptic('L', 1, 300); g.haptic('R', 1, 300);
  }
  tryRage() {
    if (this.disabled || this.cd.rage > 0) return;
    this.cd.rage = this.cdMax.rage; this.rageT = 8;
    this.game.fx.screenFlash(0x8020ff, 0.35, 2);
    this.game.hud.toast('ЯРОСТЬ ПОВЕЛИТЕЛЯ: урон ×1.8');
    this.game.sfx.roar(); setTimeout(() => this.game.sfx.laugh && this.game.sfx.laugh(), 500);
  }
  startSwing(h) {
    const H = this.H[h || 'R'];
    if (this.swing.t >= 0 || this.disabled) return;
    let hand = h || 'R';
    if (!h && this.H.L.slot && this.H.R.slot) hand = this.swing.hand === 'R' ? 'L' : 'R';
    const S = this.H[hand]; if (!S.slot || S.hidden > 0) return;
    this.swing.t = 0; this.swing.id++; this.swing.hand = hand;
    this.game.sfx.swing(S.slot.def.heavy);
  }
  forwardFlat() {
    this.game.camera.getWorldDirection(tmp);
    tmp.y = 0;
    return tmp.lengthSq() > 1e-4 ? tmp.normalize().clone() : new THREE.Vector3(0, 0, -1);
  }

  // ===== щит (барьер) =====
  // пересекает ли отрезок p0→p1 один из щитов
  shieldHit(p0, p1) {
    for (const h of ['R', 'L']) {
      const H = this.H[h]; if (!H.shieldOn) continue;
      const S = H.shield, n = tmp3.set(0, 0, 1).applyQuaternion(S.quaternion), c = S.position;
      const d0 = tmp.subVectors(p0, c).dot(n), d1 = tmp2.subVectors(p1, c).dot(n);
      let hit = false;
      if (d0 * d1 <= 0 && d0 !== d1) { const t = d0 / (d0 - d1); const x = tmp.copy(p0).lerp(p1, t); hit = x.distanceTo(c) < 0.5; }
      else hit = p1.distanceTo(c) < 0.42 && Math.abs(d1) < 0.2;
      if (hit) {
        this.mana = Math.max(0, this.mana - 3);
        this.game.haptic(h, 0.8, 60);
        S.userData.flash = 1;
        return true;
      }
    }
    return false;
  }
  // удар в ближнем бою: блокирует, если атакующий перед щитом
  shieldBlock(src, kind, amount) {
    const on = this.H.R.shieldOn || this.H.L.shieldOn;
    if (!on) return false;
    const g = this.game;
    if (kind === 'hero') { g.fx.text(g.bossHead.clone().addScaledVector(this.forwardFlat(), 1.4), 'Свет Героя пробивает щит!', { color: '#ffe080', size: 0.18, life: 0.9 }); return false; }
    if (kind) return false; // снаряды щит ловит в полёте
    const at = src && src.root ? src.root.position : null; if (!at) return false;
    for (const h of ['R', 'L']) {
      const H = this.H[h]; if (!H.shieldOn) continue;
      const n = tmp3.set(0, 0, 1).applyQuaternion(H.shield.quaternion).setY(0).normalize();
      const to = tmp.subVectors(at, g.bossCenter).setY(0).normalize();
      if (to.dot(n) < 0.1) continue;
      this.mana = Math.max(0, this.mana - amount * 0.3);
      H.shield.userData.flash = 1;
      g.fx.impact(H.shield.position, 'purple', 0.8); g.sfx.clang(); g.haptic(h, 1, 90);
      g.fx.text(H.shield.position.clone().add(tmp.set(0, 0.3, 0)), 'Блок!', { color: '#e0b0ff', size: 0.2, life: 0.6 });
      if (src && !src.dead && src.vel) { src.stun = Math.max(src.stun || 0, 1.2); src.vel.addScaledVector(to, 4).add(tmp2.set(0, 1.5, 0)); }
      return true;
    }
    return false;
  }
  updateShield(h, want, dt) {
    const H = this.H[h], g = this.game, S = H.shield;
    H.shieldOn = want && !this.disabled && this.mana > 1;
    S.visible = H.shieldOn;
    if (!H.shieldOn) { H.shieldPrev = null; return; }
    this.mana -= 6 * dt;
    const { origin, dir } = this.aim(h);
    let c;
    if (this.vr) c = this.palm(h).addScaledVector(dir, 0.28);
    else { c = origin.clone().addScaledVector(dir, 0.75).add(tmp.set(0, -0.15, 0)); }
    S.position.copy(c);
    S.quaternion.setFromUnitVectors(tmp.set(0, 0, 1), dir);
    const u = S.userData; u.flash = Math.max(0, (u.flash || 0) - dt * 4);
    u.rim.material.opacity = 0.7 + Math.sin(g.time * 8) * 0.15 + u.flash * 0.3;
    u.disc.material.opacity = 0.22 + u.flash * 0.4;
    u.inner.rotation.z += dt * 2;
    S.scale.setScalar(1 + u.flash * 0.15);
    // удар щитом
    if (H.shieldPrev && dt > 0) H.shieldVel.subVectors(c, H.shieldPrev).divideScalar(dt);
    H.shieldPrev = (H.shieldPrev || new THREE.Vector3()).copy(c);
    for (const [e, t] of H.bashCd) { if (t - dt <= 0) H.bashCd.delete(e); else H.bashCd.set(e, t - dt); }
    if (this.vr && H.shieldVel.length() > 3) {
      for (const e of g.targets()) {
        if (e.dead || H.bashCd.has(e)) continue;
        if (e.center(tmp).distanceTo(c) < e.radius + 0.55) {
          H.bashCd.set(e, 0.6);
          g.hitEnemy(e, 12 * this.dmgMult, H.shieldVel.clone(), 7, { src: 'bash', stun: 1.5, quiet: true });
          g.fx.text(c.clone().add(tmp.set(0, 0.3, 0)), 'Удар щитом!', { color: '#e0b0ff', size: 0.18, life: 0.6 });
          g.sfx.clang(); g.haptic(h, 1, 80);
        }
      }
    }
  }

  // ===== Ввод: мышь/клавиатура =====
  bindDesktop(dom) {
    addEventListener('keydown', e => {
      if (e.repeat) return;
      this.keys.add(e.code);
      if (!this.game.running) return;
      const k = e.code;
      if (k >= 'Digit1' && k <= 'Digit5') this.deskWeapon(+k.slice(5) - 1);
      if (k === 'KeyX') this.deskWeapon(-1);
      if (k === 'KeyQ') this.nextSpell('R', 1);
      if (k === 'KeyF') this.tryRoar();
      if (k === 'KeyR') this.tryRage();
      if (k === 'KeyZ') this.tryClap();
      if (k === 'Space') { this.trySkill(this.H.R.slot ? 'R' : 'L'); e.preventDefault(); }
      if (k === 'ShiftLeft' || k === 'ShiftRight') this.tryDash(this.moveInput());
      if (k === 'KeyT') { const h = this.H.R.slot ? 'R' : this.H.L.slot ? 'L' : null; if (h) { const { dir } = this.aim(h); this.letGo(h, dir.multiplyScalar(18).add(tmp.set(0, 1.2, 0))); } }
      if (k === 'KeyV') this.game.powers.push('L');
      if (k === 'KeyB') this.game.gore.toggle();
      if (k === 'KeyO' || k === 'Enter') this.game.castle.pullLever('key');
    });
    addEventListener('keyup', e => { this.keys.delete(e.code); });
    dom.addEventListener('mousedown', e => {
      if (!this.game.running) return;
      if (document.pointerLockElement !== dom) { try { const r = dom.requestPointerLock(); r && r.catch && r.catch(() => {}); } catch (err) {} }
      if (e.button === 0) { this.mouse.l = true; if (this.H.R.slot) this.startSwing(); }
      if (e.button === 2) { this.mouse.r = true; if (this.H.L.slot && !this.H.R.slot) this.startSwing('L'); }
    });
    addEventListener('mouseup', e => { if (e.button === 0) this.mouse.l = false; if (e.button === 2) this.mouse.r = false; });
    dom.addEventListener('contextmenu', e => e.preventDefault());
    addEventListener('mousemove', e => {
      if (this.vr || !this.game.running) return;
      const locked = document.pointerLockElement === dom;
      if (!locked && !this.mouse.l && !this.mouse.r) return;
      this.yaw -= e.movementX * 0.0025; this.pitch -= e.movementY * 0.0025;
      this.pitch = Math.max(-1.2, Math.min(1.0, this.pitch));
    });
    dom.addEventListener('wheel', e => { if (this.game.running) this.nextSpell('L', e.deltaY > 0 ? 1 : -1); }, { passive: true });
  }
  // после перехода в другую комнату: сбросить скорости рук, иначе рывок на сотни метров считается ударом или броском
  teleported() {
    for (const h of ['R', 'L']) {
      const H = this.H[h];
      H.prevPos = null; H.velHist.length = 0; H.prev = []; H.vel && H.vel.set(0, 0, 0);
      if (H.trail) { H.trail.base.length = 0; H.trail.tip.length = 0; H.trail.age.length = 0; }
      if (H.rune) { H.rune = null; if (H.stroke) H.stroke.clear(); }
    }
    this.dash = null;
  }
  // 1–5: взять оружие в правую руку (кинжалы — в обе), повтор или X — убрать за спину
  deskWeapon(i) {
    if (this.broken) return;
    const same = i >= 0 && this.H.R.slot && this.H.R.slot.def === WEAPONS[i];
    for (const h of ['R', 'L']) if (this.H[h].slot) this.letGo(h, null);
    for (const f of this.flying) if (f.mode === 'dis') { this.game.scene.remove(f.mesh); this.toBody(f.slot); }
    this.flying = this.flying.filter(f => f.mode !== 'dis');
    if (i < 0 || same) return;
    const free = this.slots.filter(s => s.def === WEAPONS[i] && !s.hand && !s.fly);
    if (!free.length) { this.game.hud.toast('Оружие ещё в полёте'); return; }
    this.draw('R', free[0]);
    if (WEAPONS[i].dual && free[1]) this.draw('L', free[1]);
    this.stopCharge('R'); if (WEAPONS[i].dual) this.stopCharge('L');
  }
  moveInput() {
    const f = this.forwardFlat(), r = tmp2.set(-f.z, 0, f.x);
    const v = new THREE.Vector3();
    if (this.keys.has('KeyW')) v.add(f); if (this.keys.has('KeyS')) v.sub(f);
    if (this.keys.has('KeyD')) v.add(r); if (this.keys.has('KeyA')) v.sub(r);
    return v;
  }
  desktopInput() {
    const K = this.keys, wheel = this.wheel; this.wheel = 0;
    return {
      R: { trig: this.mouse.l && !this.H.R.slot, grip: false, touch: true, cycle: false, guard: false, raw: { trig: this.mouse.l ? 1 : 0, grip: 0 } },
      L: { trig: this.mouse.r && !this.H.L.slot, grip: K.has('KeyG') || K.has('KeyC'), touch: !K.has('KeyC'), finger: K.has('KeyC'), cycle: false, guard: K.has('KeyE'), rune: K.has('KeyH'), raw: { trig: this.mouse.r ? 1 : 0, grip: K.has('KeyG') ? 1 : 0 } },
    };
  }

  // ===== Кадр =====
  update(dt, xrInput) {
    const g = this.game;
    for (const k in this.cd) this.cd[k] = Math.max(0, this.cd[k] - dt);
    this.rageT = Math.max(0, this.rageT - dt);
    this.slamCd -= dt;
    this.mana = Math.min(this.maxMana, this.mana + dt * (this.rageT > 0 ? 22 : 12));
    this.bloody = Math.max(0, this.bloody - dt * 0.12);

    let move = new THREE.Vector3(), input;
    if (!this.vr) {
      g.camera.rotation.set(this.pitch, this.yaw, 0, 'YXZ');
      if (this.keys.has('ArrowLeft')) this.yaw += dt * 2; if (this.keys.has('ArrowRight')) this.yaw -= dt * 2;
      if (this.keys.has('ArrowUp')) this.pitch = Math.min(1, this.pitch + dt * 1.5); if (this.keys.has('ArrowDown')) this.pitch = Math.max(-1.2, this.pitch - dt * 1.5);
      move = this.moveInput();
      input = this.desktopInput();
      if (this.mouse.l && this.H.R.slot && this.swing.t < 0) this.startSwing();
      this.updateDesktopHands(dt);
    } else if (xrInput) {
      move = xrInput.move;
      input = xrInput.hands;
    }
    if (this.disabled) move.set(0, 0, 0);

    // движение
    if (move.lengthSq() > 0.001) {
      if (move.length() > 1) move.normalize();
      g.dolly.position.addScaledVector(move, 3.2 * dt);
    }
    if (this.dash) {
      this.dash.t += dt;
      g.dolly.position.addScaledVector(this.dash.dir, 26 * dt);
      g.fx.particles.burst(g.bossCenter, 4, PURPLE, 1, 0.4, 0.4);
      for (const e of g.targets()) {
        if (e.dead || this.dash.hit.has(e)) continue;
        if (e.center(tmp).distanceTo(g.bossCenter) < 1.3) { this.dash.hit.add(e); g.hitEnemy(e, 15 * this.dmgMult, this.dash.dir, 5, { src: 'dash' }); }
      }
      if (this.dash.t > 0.18) this.dash = null;
    }
    g.camera.getWorldPosition(tmp);
    tmp3.copy(tmp);
    keepIn(tmp3, 0.35, ARENA_R - 0.6);
    if (g.castle) g.castle.pushOut(tmp3, 0.3);
    g.dolly.position.x += tmp3.x - tmp.x; g.dolly.position.z += tmp3.z - tmp.z;
    g.dolly.updateMatrixWorld(true);

    this.updateBody(dt);
    const was = { R: !!this.H.R.last.trig, L: !!this.H.L.last.trig };
    for (const h of ['R', 'L']) this.updateHand(h, input ? input[h] : null, dt);
    this.updateMerge(input, dt, was);
    this.updateFlying(dt);
    this.updateDissolve(dt);
    if (this.rageT > 0) for (const h of ['R', 'L']) g.fx.particles.spawn(this.H[h].hold.getWorldPosition(tmp), tmp2.set((Math.random() - .5), 1.5, (Math.random() - .5)), Math.random() < .5 ? PURPLE : 0xff60c0, 0.25, 0.5);
    this.sampleWeapons(dt);
  }

  updateBody(dt) {
    const g = this.game, cam = g.camera;
    cam.getWorldPosition(this.body.position);
    const f = cam.getWorldDirection(tmp); f.y = 0;
    if (f.lengthSq() > 1e-4) {
      const yaw = Math.atan2(-f.x, -f.z);
      let d = yaw - this.bodyYaw; d = Math.atan2(Math.sin(d), Math.cos(d));
      this.bodyYaw += d * Math.min(1, dt * (Math.abs(d) > 1.2 ? 8 : 2.5));
    }
    this.body.rotation.set(0, this.bodyYaw, 0);
    this.body.updateMatrixWorld(true);
    // на компьютере оружие за спиной не мешает обзору
    for (const s of this.slots) {
      if (s.hand || s.fly) continue;
      s.mesh.visible = !this.broken;
      const hv = s.hover; s.hover = Math.max(0, s.hover - dt * 4);
      if (s.mesh.material && s.mesh.material.emissive) s.mesh.material.emissive.setRGB(0.35 * hv, 0.1 * hv, 0.6 * hv);
    }
    // чужое оружие слегка мерцает, чтобы его было видно; ярче — когда рука рядом
    for (const L of this.loose) {
      if (L.hand) continue;
      const hv = L.hover; L.hover = Math.max(0, L.hover - dt * 4);
      const p = 0.08 + 0.06 * Math.sin(this.game.time * 3 + L.i);
      L.mesh.material.emissive.setRGB(p + 0.35 * hv, p * 0.4 + 0.1 * hv, p * 1.4 + 0.6 * hv);
    }
  }

  updateHand(h, I, dt) {
    const g = this.game, H = this.H[h], L = H.last;
    I = I || { trig: false, grip: false, touch: false, cycle: false, guard: false, raw: { trig: 0, grip: 0 } };
    if (this.disabled) I = { ...I, trig: false, grip: false, cycle: false, guard: false, rune: false };
    H.raw = I.raw || H.raw;
    H.hidden = Math.max(0, H.hidden - dt);
    // скорость руки
    const pos = H.hold.getWorldPosition(new THREE.Vector3());
    if (H.prevPos && dt > 0) {
      const v = tmp.subVectors(pos, H.prevPos).divideScalar(dt);
      H.vel.lerp(v, 0.5);
      H.velHist.push({ v: v.clone(), t: this.game.time }); if (H.velHist.length > 8) H.velHist.shift();
    }
    H.prevPos = pos;
    const P = g.powers;

    // подсветка ближайшего оружия на теле
    const near = (!H.slot && !P.holding(h) && !this.broken) ? this.nearSlot(pos) : null;
    if (near) near.hover = 1;
    if (!near && !H.slot && !this.broken && this.vr) { const lw = this.nearLoose(pos); if (lw) lw.hover = 1; }
    if (near && near !== H.hoverSlot && this.vr) g.haptic(h, 0.25, 25);
    H.hoverSlot = near;

    // --- хват ---
    if (I.grip && !L.grip) {
      const lw = (!H.slot && !near && !this.broken) ? this.nearLoose(pos) : null;
      if (near && this.vr) this.draw(h, near);
      else if (lw) this.draw(h, lw, 'pick');
      else if (!H.slot && this.catchFlying(h, pos)) {}
      else if (!this.vr && I.finger) this.startFinger(h);
      else if (!H.slot && !P.holding(h)) {
        // хват = общий телекинез: ближайшая по направлению руки цель — враг, существо, тело, предмет или оружие
        const wpn = this.recallTarget(h), obj = P.grab(h, { probe: true });
        if (obj === 'grab') {}                       // рядом что-то — просто схватили рукой
        else if (wpn && (!obj || wpn.ang <= obj.ang)) this.tryRecall(h, wpn.slot);
        else if (obj) P.grab(h, { take: obj.o });
        else P.heroCheck(h);
        this.gesture(h, 'grab');
      }
      if (H.charge && (H.slot || P.holding(h) || H.finger)) this.stopCharge(h);
    }
    if (!I.grip && L.grip) {
      if (H.slot && this.vr) {
        const pk = this.peakVel(h), sp = pk.length();
        this.letGo(h, sp > 3 ? pk.multiplyScalar(2.3).add(tmp.set(0, 1.2, 0)) : null);
        this.gesture(h, sp > 3 ? 'throw' : 'open');
      }
      if (P.holding(h)) { if (H.vel.length() > 3) this.gesture(h, 'throw'); else this.gesture(h, 'open'); P.release(h); }
      this.stopFinger(h);
    }
    if (H.finger) {
      // палец согнули (курок) — магия пальца прекращается
      if (this.vr && I.touch && !I.finger && H.fingerSt.t > 0.25) this.stopFinger(h);
      else {
        const { dir } = this.aim(h);
        const ok = fingerTick(g, H.finger, this.fingerTip(h), dir, dt, H.fingerSt);
        if (!ok) { this.stopFinger(h); g.hud.toast('Мало маны'); }
      }
    }

    // --- курок ---
    if (I.trig && !L.trig) {
      if (H.slot) this.trySkill(h);
      else if (!I.grip && !P.holding(h)) this.startCharge(h);
    }
    if (H.charge) {
      H.charge.t += dt;
      const C = H.charge, k = Math.min(1, C.t / C.sp.charge);
      const pulse = k >= 1 ? 1 + Math.sin(g.time * 30) * 0.15 : 1;
      H.orb.scale.setScalar((0.5 + 1.6 * k) * pulse);
      animateOrb(H.orb, k, g.time);
      if (H.snd) H.snd.set(this.merge ? 0.02 : 0.07 + 0.16 * k, 1.3 + 0.9 * k);
      if (Math.random() < 0.6) {
        const o = this.palm(h);
        const a = tmp.set(Math.random() - 0.5, Math.random() - 0.5, Math.random() - 0.5).normalize().multiplyScalar(0.25);
        g.fx.particles.spawn(o.clone().add(a), a.multiplyScalar(-3), k >= 1 ? 0xffffff : PURPLE, 0.06, 0.12);
      }
      if (k >= 1 && !C.full) {
        C.full = true; g.haptic(h, 0.5, 40);
        // заряд полный: вспышка-звёздочка и звонкий отклик
        const o = this.palm(h); g.fx.impact(o, 'purple', 0.5); g.fx.particles.burst(o, 14, 0xffffff, 2, 0.05, 0.3, { star: true });
        g.sfx.chargeFull?.();
      }
      if (this.vr && C.t > 0.1) g.haptic(h, 0.08 + 0.2 * k, 16);
      if (!this.merge) {
        if (!I.trig && L.trig) this.fireCharge(h);   // выстрел только когда отпустил курок — держать можно сколько угодно
      }
    }

    // --- смена заклинания ---
    if (I.cycle) this.nextSpell(h, 1);
    // --- A/X: короткое нажатие меняет заклинание, удержание — рисуем руну пальцем ---
    this.updateRune(h, I, dt);

    // --- B/Y: короткое нажатие — толчок, удержание — щит ---
    if (I.guard && !L.guard) H.guardT = 0;
    let shield = false;
    if (I.guard && H.guardT >= 0) { H.guardT += dt; if (H.guardT > 0.25 || !this.vr) shield = true; }
    if (!I.guard && L.guard) { if (this.vr && H.guardT >= 0 && H.guardT <= 0.25) P.push(h); H.guardT = -1; }
    this.updateShield(h, shield, dt);

    // --- поза пальцев ---
    this.orientHand(h, dt);
    this.poseHand(h, I);
    H.model.update(dt);
    // оружие вырастает в руке
    if (H.slot) {
      const m = H.slot.mesh;
      if (H.slot.grow < 1) { H.slot.grow = Math.min(1, H.slot.grow + dt * 5); m.scale.setScalar(H.slot.grow); }
      m.visible = H.hidden <= 0 && !this.broken;
      const bk = g.gore && g.gore.enabled ? this.bloody : 0;
      if (m.material && m.material.color) m.material.color.setRGB(1, 1 - bk * 0.55, 1 - bk * 0.55);
    }
    H.last = { trig: I.trig, grip: I.grip, guard: I.guard, rune: !!I.rune };
  }

  // точка, которой рисуем: кончик указательного пальца (на компьютере — точка перед глазами)
  runePoint(h) {
    if (this.vr) return this.fingerTip(h);
    const cam = this.game.camera, d = cam.getWorldDirection(new THREE.Vector3());
    return cam.getWorldPosition(new THREE.Vector3()).addScaledVector(d, 1.2);
  }
  updateRune(h, I, dt) {
    const g = this.game, H = this.H[h], L = H.last;
    if (I.rune && !L.rune) {
      H.rune = { t: 0, drawing: false, start: this.runePoint(h) };
    }
    const R = H.rune;
    if (!R) return;
    if (I.rune) {
      R.t += dt;
      const p = this.runePoint(h);
      if (!R.drawing && (R.t > 0.22 || p.distanceTo(R.start) > 0.05)) {
        R.drawing = true;
        if (!H.stroke) H.stroke = new RuneStroke(g.scene);
        H.stroke.start(R.start);
        g.sfx.tone(700, 0.15, 0.04, 'sine', 1.5);
      }
      if (R.drawing) {
        if (H.stroke.add(p) && this.vr && Math.random() < 0.3) g.haptic(h, 0.12, 10);
        H.stroke.update(g.time);
        if (Math.random() < 0.4) g.fx.particles.spawn(p, tmp.set(0, 0.2, 0), 0xe0b0ff, 0.04, 0.3, { star: true });
      }
      return;
    }
    // отпустили кнопку
    H.rune = null;
    if (!R.drawing) { this.nextSpell(h, 1); return; }
    const pts = H.stroke.pts.slice();
    H.stroke.clear();
    this.gesture(h, 'fire');
    let len = 0; for (let i = 1; i < pts.length; i++) len += pts[i].distanceTo(pts[i - 1]);
    if (len < 0.12) return;
    const cost = THREE.MathUtils.clamp(8 + 20 * len, 15, 45);
    if (this.mana < cost) { g.hud.toast('Мало маны'); g.sfx.tone(200, 0.2, 0.1, 'square', 0.6); return; }
    const head = g.camera.getWorldPosition(new THREE.Vector3()), look = g.camera.getWorldDirection(new THREE.Vector3());
    let dir = look.clone();
    if (this.vr) { const c = pts.reduce((a, p) => a.add(p), new THREE.Vector3()).divideScalar(pts.length); const hd = c.clone().sub(head); if (hd.lengthSq() > 0.01) dir = hd.normalize().lerp(look, 0.5).normalize(); }
    const R2 = castRune(g, pts, dir, this.vr ? this.fingerTip(h) : head, this.rageT > 0 ? 1.5 : 1);
    if (R2) { this.mana -= cost; if (this.vr) g.haptic(h, 0.6, 60); }
  }

  // ближайшее чужое оружие, до рукояти или древка которого дотянулась рука
  nearLoose(p) {
    let best = null, bd = this.vr ? 0.22 : 1.3;
    for (const L of this.loose) {
      if (L.hand || (L.fly && L.fly.mode !== 'stuck')) continue;
      const m = L.mesh; m.updateWorldMatrix(true, false);
      const a = m.localToWorld(new THREE.Vector3(0, 0, 0.22)), b = m.localToWorld(new THREE.Vector3(0, 0, -Math.max(0.15, tipLen(L.def) - 0.55)));
      const d = segPointDist(a, b, p);
      if (d < bd) { bd = d; best = L; }
    }
    return best;
  }
  // Призыв: открытая рука, направленная на своё брошенное или чужое оружие, притягивает его в ладонь
  recallTarget(h) {
    const { origin, dir } = this.aim(h);
    let best = null, ba = RECALL_CONE;
    const cand = [...this.flying.filter(f => f.mode !== 'recall').map(f => f.slot), ...this.loose.filter(L => !L.hand && (!L.fly || L.fly.mode === 'stuck'))];
    for (const s of cand) {
      const c = s.mesh.localToWorld(tmp.set(0, 0, -tipLen(s.def) * 0.4));
      const v = tmp2.subVectors(c, origin), dist = v.length();
      if (dist > 26 || dist < 0.5) continue;
      const ang = v.normalize().angleTo(dir) - Math.min(0.1, 0.6 / dist);
      if (ang < ba) { ba = ang; best = s; }
    }
    return best ? { slot: best, ang: ba } : null;
  }
  tryRecall(h, best) {
    if (!best) { const t = this.recallTarget(h); if (!t) return false; best = t.slot; }
    let f = best.fly;
    if (!f) {
      f = { slot: best, mesh: best.mesh, def: best.def, vel: new THREE.Vector3(0, 3, 0), t: 0, mode: 'recall', hits: new Set(), spin: 0, thrower: h };
      best.fly = f; this.flying.push(f);
    }
    if (f.mode === 'dis') { best.dis = Math.min(best.dis, 0.5); best.disDir = -1; }
    f.mode = 'recall'; f.recall = h; f.t = 0; f.hits.clear();
    const g = this.game;
    g.sfx.force(); g.haptic(h, 0.6, 80);
    g.fx.text(g.bossHead.clone().addScaledVector(this.forwardFlat(), 1.6), 'Ко мне!', { color: '#e0b0ff', size: 0.18, life: 0.6 });
    return true;
  }
  // Подправить бросок к ближайшему врагу в узком конусе (с учётом падения)
  aimAssist(from, vel) {
    const sp = Math.max(14, vel.length()), dir = tmp.copy(vel).normalize();
    let best = null, ba = 0.42;
    for (const e of this.game.targets()) {
      if (e.dead) continue;
      const c = e.center(new THREE.Vector3()), v = c.clone().sub(from), d = v.length();
      if (d > 24 || d < 1) continue;
      const a = v.normalize().angleTo(dir);
      if (a < ba) { ba = a; best = c; }
    }
    if (!best) return dir.clone().multiplyScalar(sp);
    const t = best.distanceTo(from) / sp;
    const aimP = best.clone(); aimP.y += 0.5 * 5 * t * t;
    return aimP.sub(from).normalize().multiplyScalar(sp);
  }
  unforge(slot) {
    slot.disDir = 1; slot.dis = Math.max(0, slot.dis);
    this.game.sfx.unforge && this.game.sfx.unforge();
  }
  // Сборка и распад оружия: шейдер растворения + частицы
  updateDissolve(dt) {
    const P = this.game.fx.particles;
    for (const s of this.slots.concat(this.loose)) {
      if (!s.disDir) continue;
      s.dis = Math.min(1, Math.max(0, s.dis + s.disDir * dt / DIS_T));
      setDissolve(s.mesh, s.dis);
      const m = s.mesh, pos = m.geometry.getAttribute('position');
      if (m.visible && m.parent) {
        m.updateWorldMatrix(true, false);
        const n = s.hand ? 5 : 3;
        for (let k = 0; k < n; k++) {
          const w = m.localToWorld(tmp.fromBufferAttribute(pos, (Math.random() * pos.count) | 0));
          if (s.disDir < 0) {
            // частицы слетаются к поверхности оружия
            const o = tmp2.set(Math.random() - 0.5, Math.random() - 0.5, Math.random() - 0.5).normalize().multiplyScalar(0.18 + Math.random() * 0.15);
            const life = 0.16 + Math.random() * 0.08;
            P.spawn(tmp3.copy(w).add(o), o.multiplyScalar(-1 / life), k % 2 ? PURPLE : 0xf0d8ff, 0.035 + Math.random() * 0.03, life, { drag: 0, star: k === 0 });
          } else {
            // и разлетаются искрами вверх
            P.spawn(w, tmp2.set((Math.random() - 0.5) * 1.2, 0.6 + Math.random() * 1.2, (Math.random() - 0.5) * 1.2), k % 2 ? PURPLE : PURPLE_HOT, 0.04 + Math.random() * 0.03, 0.45, { drag: 1.2, star: k === 0 });
          }
        }
      }
      if (s.dis <= 0 || s.dis >= 1) s.disDir = 0;
    }
  }
  nearSlot(p) {
    let best = null, bd = REACH_SLOT;
    for (const s of this.slots) {
      if (s.hand || s.fly) continue;
      const d = this.slotWorld(s, tmp2).distanceTo(p);
      if (d < bd) { bd = d; best = s; }
    }
    return best;
  }
  catchFlying(h, p) {
    for (const f of this.flying) {
      if (f.mesh.position.distanceTo(p) < REACH_CATCH) {
        this.game.scene.remove(f.mesh); this.flying.splice(this.flying.indexOf(f), 1); f.slot.fly = null;
        this.draw(h, f.slot, 'catch');
        this.game.fx.text(p.clone().add(tmp.set(0, 0.25, 0)), 'Поймал!', { color: '#e0b0ff', size: 0.16, life: 0.5 });
        return true;
      }
    }
    return false;
  }

  poseHand(h, I) {
    const H = this.H[h], M = H.model, P = this.game.powers, t = this.game.time;
    const raw = H.raw || {};
    const tw = i => Math.sin(t * 37 + i * 1.7) * 0.04;      // дрожь пальцев от силы
    let o;
    if (H.slot) o = { index: 1, middle: 1, ring: 1, pinky: 1, thumb: 1, up: 0, wrap: true, wrapR: H.slot.def.gripR, spread: 0 };
    else if (H.finger) o = { index: 0, middle: 1, ring: 1, pinky: 1, thumb: 0.9, up: 0.3, wrap: false, spread: 0 };
    else if (H.rune && H.rune.drawing) o = { index: 0, middle: 0.85, ring: 0.9, pinky: 0.95, thumb: 0.7, up: 0.2, wrap: false, spread: 0 };
    else if (P.holding(h)) {
      const tk = P.hands[h].tk;
      o = tk ? { index: 0.45 + tw(0), middle: 0.5 + tw(1), ring: 0.55 + tw(2), pinky: 0.6 + tw(3), thumb: 0.4, up: 0, wrap: false, spread: 1.1 }
        : { index: 0.75, middle: 0.75, ring: 0.75, pinky: 0.75, thumb: 0.55, up: 0, wrap: false, spread: 0.3 };
    } else if (H.charge || this.merge) {
      // заряд: пальцы «когтем», чем сильнее заряд — тем сильнее сжаты и дрожат
      const k = this.merge ? 1 : Math.min(1, H.charge.t / H.charge.sp.charge);
      const c = 0.1 + 0.3 * k, a = 1 + 2 * k;
      o = { index: c + tw(0) * a, middle: c + 0.03 + tw(1) * a, ring: c + 0.06 + tw(2) * a, pinky: c + 0.09 + tw(3) * a, thumb: 0.15, up: 0, wrap: false, spread: 1.3 };
    } else if (H.shieldOn) o = { index: 0.02, middle: 0.02, ring: 0.03, pinky: 0.05, thumb: 0.05, up: 0, wrap: false, spread: 1.5 };
    else if (!this.vr) o = { index: 0.45, middle: 0.5, ring: 0.55, pinky: 0.6, thumb: 0.4, up: 0.5, wrap: false, spread: 0.2 };
    else {
      // свободная рука: пальцы вытянуты и чуть разведены, курок сгибает указательный, хват — остальные; лёгкое «дыхание» пальцев
      const tr = Math.max(raw.trig || 0, I.touch ? 0.15 : 0), gr = raw.grip || 0;
      const w = i => (Math.sin(t * 1.6 + i * 0.9) + 1) * 0.03;
      o = { index: tr + w(0), middle: gr + w(1), ring: gr + w(2), pinky: gr + w(3), thumb: raw.thumb ? 0.3 : 0.12 + gr * 0.5, up: 0, wrap: false, spread: 1.2 * (1 - gr) };
    }
    // жесты поверх позы
    const G = H.gest;
    if (G) {
      const age = t - G.at;
      const D = { fire: 0.3, throw: 0.35, open: 0.25, grab: 0.18 }[G.kind] || 0.3;
      if (age > D) H.gest = null;
      else if (!H.slot || G.kind === 'grab') {
        const k = 1 - age / D;
        if (G.kind === 'grab') for (const n of ['index', 'middle', 'ring', 'pinky']) o[n] = Math.min(1.1, o[n] + 0.35 * k);
        else {
          // пальцы резко раскрываются и разлетаются в стороны
          for (const n of ['index', 'middle', 'ring', 'pinky']) o[n] = o[n] * (1 - k);
          o.thumb = o.thumb * (1 - k); o.spread = Math.max(o.spread || 0, 1.7 * k);
          if (G.kind === 'throw' || G.kind === 'fire') o.up = 0;
        }
      }
    }
    M.pose(o);
  }

  updateMerge(input, dt, was = {}) {
    const g = this.game, R = this.H.R, L = this.H.L;
    const both = R.charge && L.charge;
    if (!this.merge && both) {
      const close = this.vr ? this.palm('R').distanceTo(this.palm('L', tmp3)) < MERGE_DIST : (this.mouse.l && this.mouse.r);
      if (close) {
        this.merge = { t: Math.min(R.charge.t, L.charge.t) * 0.5 };
        R.orb.visible = L.orb.visible = false; this.mergeOrb.visible = true;
        g.fx.text(g.bossHead.clone().addScaledVector(this.forwardFlat(), 1.4).add(tmp.set(0, -0.4, 0)), 'Мощная магия: ' + BIG[this.bigKind()].name, { color: '#ffb0ff', size: 0.14, life: 0.9 });
        g.sfx.magic(); g.haptic('L', 0.7, 80); g.haptic('R', 0.7, 80);
        this.stopMergeSnd(); this.mergeSnd = g.sfx.loop ? g.sfx.loop('DSGNDron_DroneCreepy_OS_01', 0.25, 0.8) : null;
      }
    }
    if (this.merge) {
      if (!R.charge || !L.charge) { this.merge = null; this.mergeOrb.visible = false; this.stopMergeSnd(); return; }
      const M = this.merge; M.t += dt;
      const k = Math.min(1, M.t / 1.4);
      const c = this.vr ? this.palm('R').lerp(this.palm('L', tmp3), 0.5) : g.camera.localToWorld(tmp.set(0, -0.25, -0.75));
      this.mergeOrb.position.copy(c);
      this.mergeOrb.scale.setScalar((0.6 + 1.6 * k) * (k >= 1 ? 1 + Math.sin(g.time * 30) * 0.12 : 1));
      animateOrb(this.mergeOrb, k, g.time, g.camera);
      if (this.mergeSnd) this.mergeSnd.set(0.25 + 0.45 * k, 0.8 + 0.7 * k);
      // вихрь: частицы закручиваются и всасываются в сферу вокруг оси взгляда
      const axis = g.camera.getWorldDirection(tmp2).clone();
      vortex(g.fx.particles, c, k, g.time, axis);
      // молнии от ладоней к сфере
      M.arc = (M.arc || 0) - dt;
      if (M.arc <= 0) {
        M.arc = 0.18 - 0.1 * k;
        const src = this.vr ? this.palm(Math.random() < 0.5 ? 'R' : 'L') : c.clone().add(tmp.set((Math.random() - 0.5) * 0.6, -0.2, 0.1));
        g.fx.bolt([src.clone(), c.clone()], 0xd090ff, 0.008 + 0.01 * k, 0.12);
      }
      if (k >= 1 && !M.full) {
        M.full = true;
        g.fx.impact(c, 'white', 1.2); g.fx.particles.burst(c, 40, 0xffffff, 4, 0.07, 0.4, { star: true });
        g.haptic('L', 0.9, 60); g.haptic('R', 0.9, 60); g.sfx.chargeFull?.(true);
      }
      if (this.vr) { g.haptic('L', 0.15 + 0.3 * k, 16); g.haptic('R', 0.15 + 0.3 * k, 16); }
      const released = input && ((!input.R.trig && was.R) || (!input.L.trig && was.L));
      if (released) this.fireMerge();
    } else if (this.vr && !R.charge && !L.charge && !R.slot && !L.slot) {
      // хлопок ладонями
      const d = this.palm('R').distanceTo(this.palm('L', tmp3));
      const closing = tmp.subVectors(R.vel, L.vel).dot(tmp2.subVectors(this.palm('L'), this.palm('R')).normalize());
      if (d < 0.16 && closing > 2.2 && this.cd.clap <= 0) this.tryClap();
    }
  }

  updateDesktopHands(dt) {
    const bob = Math.sin(this.game.time * 2) * 0.01;
    for (const h of ['R', 'L']) {
      const H = this.H[h], D = h === 'R' ? this.deskR : this.deskL, s = h === 'R' ? 1 : -1;
      if (H.slot) {
        const d = H.slot.def;
        D.position.set(s * d.swing[0][1][0], d.swing[0][1][1] + bob, d.swing[0][1][2]);
        const e = new THREE.Euler(...d.swing[0][2], 'YXZ'); if (s < 0) { e.y *= -1; e.z *= -1; }
        D.quaternion.setFromEuler(e);
      } else {
        const push = H.charge ? Math.min(1, H.charge.t / H.charge.sp.charge) * 0.12 : 0;
        D.position.set(s * 0.33, -0.32 + bob, -0.5 - push - (H.shieldOn ? 0.1 : 0));
        D.rotation.set(0.85 + (H.charge || H.shieldOn ? -0.5 : 0), -0.15 * s, 0, 'YXZ');
      }
    }
    if (this.swing.t >= 0) {
      const H = this.H[this.swing.hand]; if (!H.slot) { this.swing.t = -1; return; }
      const d = H.slot.def;
      this.swing.t += dt / (d.dur / (this.rageT > 0 ? 1.3 : 1));
      const k = Math.min(1, this.swing.t);
      const target = this.swing.hand === 'R' ? this.deskR : this.deskL;
      swingPose(d, k, target.position, target.quaternion);
      if (this.swing.hand === 'L') { target.position.x *= -1; const e = new THREE.Euler().setFromQuaternion(target.quaternion, 'YXZ'); e.y *= -1; e.z *= -1; target.quaternion.setFromEuler(e); }
      if (this.swing.t >= 1) this.swing.t = -1;
    }
  }

  // ===== брошенное оружие: летит, рубит, втыкается; потом рассыпается и собирается на спине =====
  updateFlying(dt) {
    const g = this.game;
    for (let i = this.flying.length - 1; i >= 0; i--) {
      const F = this.flying[i], m = F.mesh, d = F.def, S = F.slot;
      F.t += dt;
      if (F.mode === 'throw' || F.mode === 'fall' || F.mode === 'drop') {
        F.vel.y -= (F.mode === 'throw' ? 5 : 12) * dt;
        if (F.mode === 'drop') F.vel.multiplyScalar(Math.max(0, 1 - dt * 1.5));
        m.position.addScaledVector(F.vel, dt);
        if (F.mode === 'drop') m.quaternion.slerp(this.lyingQuat(m, tmpQ.clone()), Math.min(1, dt * 4));
        else if (F.spin && F.axis) {
          F.ang += F.spin * dt;
          tmpQ.setFromAxisAngle(F.axis, -F.ang).multiply(F.base);
          if (F.t < 0.15) m.quaternion.slerp(tmpQ, Math.min(1, dt * 22)); else m.quaternion.copy(tmpQ);
        }
        else if (F.spin) { tmpQ.setFromAxisAngle(tmp.set(1, 0, 0), -F.spin * dt); m.quaternion.multiply(tmpQ); }
        else { tmp.copy(m.position).sub(F.vel); m.lookAt(tmp); }
        if (F.mode !== 'drop') this.flyHits(F);
        if (F.hits.size >= 4 && F.mode === 'throw') { F.mode = 'fall'; F.vel.multiplyScalar(0.3); }
        if (F.mode === 'throw' && F.t > 3) F.mode = 'fall';
        const room = regionAt(m.position.x, m.position.z);
        const ceil = room ? room.h - 0.15 : CEIL;
        if (m.position.y > ceil) { m.position.y = ceil; F.vel.y = -Math.abs(F.vel.y) * 0.3; }
        let hitPillar = false;
        if (!room) for (const pl of g.world.pillars || []) if (Math.hypot(m.position.x - pl.x, m.position.z - pl.z) < 0.75 && m.position.y < 9) hitPillar = true;
        const wallHit = keepIn(m.position, room ? 0.12 : 0, WALL_STICK);
        if (wallHit || hitPillar) {
          this.stick(F, 'wall');
        } else if (m.position.y < 0.12) {
          m.position.y = 0.12;
          this.stick(F, F.mode === 'drop' ? 'lie' : 'floor');
        }
      } else if (F.mode === 'stuck') {
        if (!S.loose && F.t > STUCK_T) { F.mode = 'dis'; this.unforge(S); }
      } else if (F.mode === 'dis') {
        if (S.dis >= 1) { this.flying.splice(i, 1); g.scene.remove(m); this.toBody(S, true); }
      } else if (F.mode === 'recall') {
        const H = this.H[F.recall];
        if (H.slot || this.broken) { F.mode = 'fall'; continue; }
        const target = H.hold.getWorldPosition(tmp3);
        const to = tmp2.subVectors(target, m.position); const dist = to.length();
        F.vel.lerp(to.normalize().multiplyScalar(Math.min(30, 10 + F.t * 30) * Math.min(1, dist + 0.4)), Math.min(1, dt * 7));
        m.position.addScaledVector(F.vel, dt);
        m.quaternion.slerp(H.hold.getWorldQuaternion(tmpQ), Math.min(1, dt * (dist < 2 ? 12 : 4)));
        if (Math.random() < 0.6) g.fx.particles.spawn(m.position, tmp.set(0, 0, 0), PURPLE, 0.12, 0.3, { star: true });
        if (F.t > 0.05) this.flyHits(F);
        if (dist < 0.3 || F.t > 2.5) {
          this.flying.splice(i, 1); S.fly = null;
          this.draw(F.recall, S, 'catch');
          g.haptic(F.recall, 1, 90);
        }
      }
    }
  }
  // положение «лёжа на полу»: клинок горизонтально, плашмя
  lyingQuat(m, q) {
    const f = tmp.set(0, 0, -1).applyQuaternion(m.quaternion); f.y = 0;
    if (f.lengthSq() < 1e-4) f.set(1, 0, 0);
    q.setFromUnitVectors(tmp2.set(0, 0, -1), f.normalize());
    return q.multiply(new THREE.Quaternion().setFromAxisAngle(tmp2.set(0, 0, 1), Math.PI / 2));
  }
  stick(F, where) {
    const g = this.game, m = F.mesh;
    if (where === 'lie' || (where === 'floor' && (F.def.blunt || F.spin))) {
      // падает плашмя
      m.quaternion.copy(this.lyingQuat(m, tmpQ.clone())); m.position.y = 0.1;
      g.sfx.thud(0.4);
    } else {
      // втыкается остриём
      g.sfx.clang(); g.shake(0.03);
    }
    g.fx.particles.burst(m.position, 12, 0x8a7aa0, 2.5, 0.12, 0.45, { grav: 6, up: 1 });
    F.mode = 'stuck'; F.t = 0; F.vel.set(0, 0, 0);
  }
  flyHits(F) {
    const g = this.game, m = F.mesh, d = F.def;
    const a = m.localToWorld(new THREE.Vector3(...d.hits[0].slice(0, 3)));
    const b = m.localToWorld(new THREE.Vector3(...d.hits[d.hits.length - 1].slice(0, 3)));
    const r = Math.max(...d.hits.map(h => h[3])) + 0.1;
    for (const e of g.targets()) {
      if (e.dead || F.hits.has(e)) continue;
      const c = e.center(new THREE.Vector3());
      if (segPointDist(a, b, c) < r + e.radius + 0.15) {
        F.hits.add(e);
        g.hitEnemy(e, d.dmg * 1.1 * this.dmgMult * (F.slot.tempered ? 1.5 : 1), F.vel.clone(), d.heavy ? 6 : 4, { src: 'weaponThrow', at: c.clone(), cut: d.blunt ? null : { a: a.clone(), b: b.clone() }, blunt: !!d.blunt, heavy: d.heavy, crit: true });
        g.sfx.hit(d.heavy);
        if (d.heavy) F.vel.multiplyScalar(0.7);
      }
    }
    if (g.gore && !d.blunt) g.gore.cutCorpses(a, b, F.vel.clone().setLength(4), 0.8);
    if (g.destruct) g.destruct.weapon(a, b, F.vel, F.vel.length(), d, 'fly' + d.id, this.dmgMult);
  }

  // Проверка попаданий оружием (по скорости клинка)
  sampleWeapons(dt) {
    const g = this.game;
    this.parryPts.length = 0;
    for (const hk of ['R', 'L']) {
      const H = this.H[hk], hold = H.hold, prev = H.prev, trail = H.trail;
      if (!H.slot) { trail.push(hold.getWorldPosition(tmp), tmp, 0); H.prev = []; continue; }
      const d = H.slot.def;
      const hiddenH = H.hidden > 0 || this.broken;
      let active = !hiddenH, tipVel = null;
      const bladeA = hold.localToWorld(new THREE.Vector3(...d.hits[0].slice(0, 3)));
      const bladeB = hold.localToWorld(new THREE.Vector3(...d.hits[d.hits.length - 1].slice(0, 3)));
      const cut = d.blunt ? null : { a: bladeA, b: bladeB.clone().addScaledVector(bladeB.clone().sub(bladeA).normalize(), 0.1) };
      if (!this.vr) { const k = this.swing.t; active = active && this.swing.hand === hk && k >= d.hitWindow[0] && k <= d.hitWindow[1]; }
      let maxSpeed = 0;
      d.hits.forEach((h, i) => {
        const wp = hold.localToWorld(new THREE.Vector3(h[0], h[1], h[2]));
        const pv = prev[i];
        const speed = pv && dt > 0 ? wp.distanceTo(pv) / dt : 0;
        const vel = pv ? wp.clone().sub(pv) : new THREE.Vector3();
        prev[i] = wp.clone();
        maxSpeed = Math.max(maxSpeed, speed);
        if (i === d.hits.length - 1) tipVel = vel;
        if (hiddenH) return;
        if (speed > 2.5) this.parryPts.push(wp.clone());
        if (!active || speed < d.minSpeed) return;
        for (const e of g.targets()) {
          if (e.dead || e.held) continue;
          const key = hk + (this.vr ? '' : this.swing.id);
          if (e.hitCd.has(key)) continue;
          const ep = e.root.position;
          const top = ep.y + e.height + (this.vr ? 0.05 : 0.8);
          const cy = Math.max(ep.y + 0.05, Math.min(top, wp.y));
          const dist = Math.hypot(wp.x - ep.x, wp.y - cy, wp.z - ep.z);
          if (dist < h[3] + e.radius + (this.vr ? 0 : 0.2)) {
            e.hitCd.set(key, this.vr ? 0.45 : 1);
            const k = Math.min(1.5, Math.max(0.55, speed / d.ref));
            const crit = speed > d.ref * 1.5;
            const dmg = d.dmg * k * this.dmgMult * (crit ? 1.5 : 1) * (H.slot.tempered ? 1.5 : 1);
            g.hitEnemy(e, dmg, vel.lengthSq() > 1e-6 ? vel : this.forwardFlat(), (d.heavy ? 5 : 3) * k, { src: 'melee', crit, heavy: d.heavy, blunt: !!d.blunt, at: wp.clone(), cut });
            g.haptic(hk, d.heavy ? 1 : 0.6, d.heavy ? 90 : 50);
          }
        }
        if (d.slam && i === 0 && wp.y < 0.3 && vel.y < -0.02 && speed > 3 && this.slamCd <= 0 && active) {
          this.slamCd = 0.7;
          const c = wp.clone().setY(0);
          g.fx.ring(c, PURPLE, 2.8, 0.5); g.fx.particles.burst(c.clone().setY(0.2), 30, 0x8a7aa0, 4, 0.2, 0.7, { grav: 9, up: 1.5 });
          aoe(g, c, 2.4, 28 * this.dmgMult, 3, { src: 'slam', lift: 4, stun: 0.8 });
          g.sfx.boom(); g.shake(0.2); g.haptic(hk, 1, 150);
        }
      });
      if (active && cut && g.gore && maxSpeed > d.minSpeed * 1.2 && tipVel) g.gore.cutCorpses(cut.a, cut.b, tipVel.clone().setLength(4), 0.8);
      if (active && !hiddenH && maxSpeed > d.minSpeed && tipVel && g.destruct) {
        const key = 'w' + hk + (this.vr ? '' : this.swing.id);
        if (g.destruct.weapon(bladeA, bladeB, tipVel, maxSpeed, d, key, this.dmgMult)) g.haptic(hk, d.heavy ? 0.9 : 0.5, 60);
      }
      const b = hold.localToWorld(tmp.set(...d.trail[0])).clone(), t = hold.localToWorld(tmp.set(...d.trail[1])).clone();
      trail.push(b, t, hiddenH ? 0 : Math.min(1, Math.max(0, (maxSpeed - 2) / 6)));
      if (!hiddenH && maxSpeed > 7 && Math.random() < 0.5) g.fx.particles.spawn(t, tmp.set(0, 0, 0), d.color, 0.15, 0.3, { star: true });
    }
    this.H.R.trail.update(dt); this.H.L.trail.update(dt);
  }
}

const _sa = new THREE.Vector3(), _sb = new THREE.Vector3();
function segPointDist(a, b, p) {
  const ab = _sa.subVectors(b, a), t = THREE.MathUtils.clamp(_sb.subVectors(p, a).dot(ab) / Math.max(1e-6, ab.lengthSq()), 0, 1);
  return _sb.copy(a).addScaledVector(ab, t).distanceTo(p);
}
