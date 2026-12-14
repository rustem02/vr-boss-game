// Расчленение, кровь и физика обломков: отрубленные части тела, трупы, предметы арены.
// Всё своё: части тела — группы-суставы персонажа; при разрезе сустав отделяется,
// на обоих срезах появляются «культи», из них бьёт кровь, капли оставляют лужи на полу.
import * as THREE from 'three';
import { ARENA_R, keepIn, ceilAt } from './world.js';
import { toon, mergeColored, outlineFor, partMesh, vcToon, PURPLE } from './toon.js';

const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3(), tmp3 = new THREE.Vector3(), tmpQ = new THREE.Quaternion();
const UP = new THREE.Vector3(0, 1, 0);
const GRAV = 14;

// ---------- Капли крови: свои частицы с обычным (не светящимся) смешиванием ----------
const MAXB = 1400;
class BloodDrops {
  constructor(scene) {
    this.pos = new Float32Array(MAXB * 3); this.vel = new Float32Array(MAXB * 3);
    this.col = new Float32Array(MAXB * 3); this.size = new Float32Array(MAXB); this.alpha = new Float32Array(MAXB);
    this.life = new Float32Array(MAXB); this.next = 0; this.used = 0; this.alive = 0;
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(this.pos, 3).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('color', new THREE.BufferAttribute(this.col, 3).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('size', new THREE.BufferAttribute(this.size, 1).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('alpha', new THREE.BufferAttribute(this.alpha, 1).setUsage(THREE.DynamicDrawUsage));
    const m = new THREE.ShaderMaterial({
      uniforms: { scale: { value: 420 } },
      vertexShader: `attribute float size; attribute float alpha; attribute vec3 color; varying vec3 vC; varying float vA; uniform float scale;
        void main(){ vC=color; vA=alpha; vec4 mv=modelViewMatrix*vec4(position,1.0); gl_PointSize=size*scale/max(0.1,-mv.z); gl_Position=projectionMatrix*mv; }`,
      fragmentShader: `varying vec3 vC; varying float vA;
        void main(){ vec2 u=gl_PointCoord*2.0-1.0; float r=length(u); if(r>1.0||vA<0.01) discard;
          float hl = smoothstep(0.45,0.0,length(u-vec2(-0.35,-0.35)));  // аниме-блик на капле
          gl_FragColor=vec4(mix(vC, vec3(1.0,0.75,0.8), hl*0.6), vA); }`,
      transparent: true, depthWrite: false,
    });
    this.points = new THREE.Points(g, m); this.points.frustumCulled = false; this.points.renderOrder = 9;
    scene.add(this.points); this.geo = g; this.c = new THREE.Color();
  }
  spawn(p, v, size, life, color) {
    const i = this.next; this.next = (this.next + 1) % MAXB; this.used = Math.max(this.used, i + 1); this.alive++;
    this.pos.set([p.x, p.y, p.z], i * 3); this.vel.set([v.x, v.y, v.z], i * 3);
    this.c.set(color); this.col.set([this.c.r, this.c.g, this.c.b], i * 3);
    this.size[i] = size; this.life[i] = life; this.alpha[i] = 1;
  }
  update(dt, onLand) {
    this.points.visible = this.alive > 0;
    if (!this.alive) return;
    let alive = 0;
    for (let i = 0; i < this.used; i++) {
      if (this.life[i] <= 0) { this.alpha[i] = 0; continue; }
      this.life[i] -= dt;
      const k = i * 3;
      this.vel[k + 1] -= GRAV * 0.75 * dt;
      this.pos[k] += this.vel[k] * dt; this.pos[k + 1] += this.vel[k + 1] * dt; this.pos[k + 2] += this.vel[k + 2] * dt;
      if (this.pos[k + 1] < 0.01) { this.life[i] = 0; this.alpha[i] = 0; onLand(this.pos[k], this.pos[k + 2], this.size[i]); continue; }
      this.alpha[i] = Math.min(1, this.life[i] * 3); alive++;
    }
    this.alive = alive;
    this.geo.setDrawRange(0, this.used);
    for (const a of ['position', 'color', 'size', 'alpha']) this.geo.attributes[a].needsUpdate = true;
  }
  clear() { this.life.fill(0); this.alpha.fill(0); this.alive = 0; this.used = 0; this.next = 0; this.points.visible = false; }
}

// ---------- Лужи и брызги на полу ----------
const MAXD = 260;
class Decals {
  constructor(scene) {
    const g = new THREE.CircleGeometry(1, 14); g.rotateX(-Math.PI / 2);
    const m = new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.9, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 });
    this.mesh = new THREE.InstancedMesh(g, m, MAXD);
    this.mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
    this.mesh.frustumCulled = false; this.mesh.renderOrder = 1;
    this.next = 0; this.m4 = new THREE.Matrix4(); this.c = new THREE.Color();
    for (let i = 0; i < MAXD; i++) { this.m4.makeScale(0, 0, 0); this.mesh.setMatrixAt(i, this.m4); this.mesh.setColorAt(i, this.c.set(0)); }
    this.mesh.count = 0;
    scene.add(this.mesh);
  }
  add(x, z, r, color) {
    const i = this.next; this.next = (this.next + 1) % MAXD; this.mesh.count = Math.max(this.mesh.count, i + 1);
    const sx = r * (0.8 + Math.random() * 0.5), sz = r * (0.8 + Math.random() * 0.5);
    tmpQ.setFromAxisAngle(UP, Math.random() * 6.3);
    this.m4.compose(tmp.set(x, 0.008 + i * 0.00001, z), tmpQ, tmp2.set(sx, 1, sz));
    this.mesh.setMatrixAt(i, this.m4); this.mesh.setColorAt(i, this.c.set(color));
    this.mesh.instanceMatrix.needsUpdate = true; this.mesh.instanceColor.needsUpdate = true;
  }
  clear() { for (let i = 0; i < MAXD; i++) { this.m4.makeScale(0, 0, 0); this.mesh.setMatrixAt(i, this.m4); } this.mesh.instanceMatrix.needsUpdate = true; this.next = 0; this.mesh.count = 0; }
}

// ---------- Отрубленные части, трупы и предметы ----------
export class Debris {
  constructor(gore, obj, o = {}) {
    this.gore = gore; this.obj = obj; this.kind = o.kind || 'gib';
    this.vel = (o.vel || new THREE.Vector3()).clone();
    this.ang = (o.ang || new THREE.Vector3()).clone();
    this.radius = o.radius ?? 0.12; this.mass = o.mass ?? 1; this.dmg = o.dmg ?? 6;
    this.life = o.life ?? 14; this.maxLife = this.life;
    this.localCenter = o.localCenter || new THREE.Vector3();
    this.ch = o.ch || null; this.enemy = o.enemy || null; this.lie = Math.random() < 0.5 ? -1 : 1;
    this.held = false; this.thrown = false; this.hitSet = new Set(); this.cutCd = 0; this.bleeds = o.bleeds ?? 0;
    this.groundY = o.groundY ?? this.radius * 0.6;
    this.label = o.label || '';
  }
  center(v = new THREE.Vector3()) {
    if (this.kind === 'corpse') return v.copy(this.obj.position).setY(this.obj.position.y + (this.held ? 0.3 : 0.12));
    return this.obj.localToWorld(v.copy(this.localCenter));
  }
  setHeld(b) { this.held = b; if (b) { this.vel.set(0, 0, 0); this.thrown = false; } }
  holdAt(p) {
    if (this.kind === 'corpse') { this.obj.position.copy(p).y -= 0.3; return; }
    tmp.copy(this.center(tmp3)).sub(this.obj.position);
    this.obj.position.copy(p).sub(tmp);
  }
  release(v) {
    this.held = false; this.vel.copy(v); this.thrown = v.length() > 3; this.hitSet.clear();
    const s = Math.min(20, v.length());
    this.ang.set((Math.random() - 0.5) * s, (Math.random() - 0.5) * s, (Math.random() - 0.5) * s);
  }
}

const PIECE = { // радиус среза (в единицах модели), длина кости до центра куска, вес
  head: { r: 0.06, c: [0, 0.22, 0], mass: 1, label: 'Голова' },
  torso: { r: 0.15, c: [0, 0.22, 0], mass: 3, label: 'Пополам' },
  armL: { r: 0.055, c: [0, -0.15, 0], mass: 0.8 }, armR: { r: 0.055, c: [0, -0.15, 0], mass: 0.8 },
  foreL: { r: 0.05, c: [0, -0.09, 0], mass: 0.5 }, foreR: { r: 0.05, c: [0, -0.09, 0], mass: 0.5 },
  legL: { r: 0.07, c: [0, -0.2, 0], mass: 1.2 }, legR: { r: 0.07, c: [0, -0.2, 0], mass: 1.2 },
  shinL: { r: 0.065, c: [0, -0.12, 0], mass: 0.8 }, shinR: { r: 0.065, c: [0, -0.12, 0], mass: 0.8 },
};
const KIDS = { torso: ['head', 'armL', 'armR', 'foreL', 'foreR'], armL: ['foreL'], armR: ['foreR'], legL: ['shinL'], legR: ['shinR'] };
// кости для выбора места разреза: [часть, локальная точка конца кости]
const BONES = [
  ['head', [0, 0.3, 0]], ['torso', [0, 0.36, 0]],
  ['armL', 'foreL'], ['armR', 'foreR'], ['foreL', [0, -0.16, 0]], ['foreR', [0, -0.16, 0]],
  ['legL', 'shinL'], ['legR', 'shinR'], ['shinL', [0, -0.2, 0]], ['shinR', [0, -0.2, 0]],
];

// ближайшее расстояние между отрезками
function segSegDist(p1, q1, p2, q2) {
  const d1 = tmp.subVectors(q1, p1), d2 = tmp2.subVectors(q2, p2), r = tmp3.subVectors(p1, p2);
  const a = d1.dot(d1), e = d2.dot(d2), f = d2.dot(r);
  let s, t;
  if (a < 1e-8 && e < 1e-8) return p1.distanceTo(p2);
  if (a < 1e-8) { s = 0; t = THREE.MathUtils.clamp(f / e, 0, 1); }
  else {
    const c = d1.dot(r);
    if (e < 1e-8) { t = 0; s = THREE.MathUtils.clamp(-c / a, 0, 1); }
    else {
      const b = d1.dot(d2), den = a * e - b * b;
      s = den !== 0 ? THREE.MathUtils.clamp((b * f - c * e) / den, 0, 1) : 0;
      t = (b * s + f) / e;
      if (t < 0) { t = 0; s = THREE.MathUtils.clamp(-c / a, 0, 1); } else if (t > 1) { t = 1; s = THREE.MathUtils.clamp((b - c) / a, 0, 1); }
    }
  }
  const c1 = p1.clone().addScaledVector(d1, s), c2 = p2.clone().addScaledVector(d2, t);
  return c1.distanceTo(c2);
}

export class Gore {
  constructor(game) {
    this.game = game; this.scene = game.scene;
    this.drops = new BloodDrops(this.scene); this.decals = new Decals(this.scene);
    this.list = []; this.emitters = [];
    this.enabled = !/[?&]gore=0/.test(location.search);
    try { if (localStorage.getItem('boss-gore') === '0') this.enabled = false; } catch (e) {}
    this.landBudget = 0;
    const capGeo = new THREE.SphereGeometry(1, 12, 8, 0, Math.PI * 2, 0, Math.PI / 2); capGeo.scale(1, 0.35, 1);
    this.capGeo = capGeo;
    this.capMat = toon(0xc0102a); this.boneMat = new THREE.MeshBasicMaterial({ color: 0xfff0e0 });
    this.capMatClean = toon(0x6a2aa8);
  }
  get bloodColor() { return this.enabled ? (Math.random() < 0.3 ? 0x8a0014 : Math.random() < 0.5 ? 0xd0102a : 0xe8203a) : (Math.random() < 0.5 ? 0xa040ff : 0xd890ff); }
  toggle() {
    this.enabled = !this.enabled;
    try { localStorage.setItem('boss-gore', this.enabled ? '1' : '0'); } catch (e) {}
    this.game.hud.toast(this.enabled ? 'Кровь: включена' : 'Кровь: выключена (фиолетовые искры)');
  }

  // ---- кровь ----
  spray(p, dir, n = 20, speed = 4, spread = 0.6, size = 0.05) {
    for (let i = 0; i < n; i++) {
      tmp.set(Math.random() - 0.5, Math.random() - 0.5, Math.random() - 0.5).multiplyScalar(spread * 2).add(dir).normalize().multiplyScalar(speed * (0.4 + Math.random() * 0.8));
      if (this.enabled) this.drops.spawn(p, tmp, size * (0.5 + Math.random()), 2.5, this.bloodColor);
      else if (i % 2 === 0) this.game.fx.particles.spawn(p, tmp, this.bloodColor, size * 1.5, 0.6, { star: true, grav: 4 });
    }
  }
  splat(p, power = 1) {
    this.spray(p, UP, Math.round(18 * power), 1.5 + power * 1.5, 1.2, 0.04);
    if (this.enabled) this.decals.add(p.x, p.z, 0.25 + power * 0.25, 0x8a0014);
  }
  onLand(x, z, size) {
    if (this.landBudget-- <= 0) return;
    if (Math.random() < 0.3) this.decals.add(x, z, size * (1.2 + Math.random() * 1.6), Math.random() < 0.5 ? 0x9a0018 : 0x6a0010);
  }

  // ---- культи ----
  makeCap(parent, pos, quat, r, flip) {
    const g = new THREE.Group();
    g.position.copy(pos); g.quaternion.copy(quat);
    const cap = new THREE.Mesh(this.capGeo, this.enabled ? this.capMat : this.capMatClean);
    cap.scale.setScalar(r * 1.05);
    if (!flip) cap.rotation.x = Math.PI; // смотрит вниз — туда, где была отрубленная часть
    g.add(cap);
    if (this.enabled) { const bone = new THREE.Mesh(new THREE.CircleGeometry(r * 0.3, 8), this.boneMat); bone.rotation.x = flip ? -Math.PI / 2 : Math.PI / 2; bone.position.y = flip ? r * 0.37 : -r * 0.37; g.add(bone); }
    parent.add(g);
    return g;
  }
  emit(obj, localDir, t = 1.6, rate = 1) { this.emitters.push({ obj, dir: localDir.clone(), t, t0: t, rate }); }

  // ---- выбор места разреза по линии клинка ----
  pickPart(ch, severed, a, b, maxDist = 0.35) {
    let best = null, bd = maxDist;
    const P = ch.parts;
    for (const [k, end] of BONES) {
      if (severed.has(k) || !P[k]) continue;
      const s = P[k].localToWorld(new THREE.Vector3());
      const ov = ch.ends && ch.ends[k];
      const e = typeof end === 'string' ? P[end].localToWorld(new THREE.Vector3()) : P[k].localToWorld(new THREE.Vector3(...(ov || end)));
      const d = segSegDist(a, b, s, e) - (k === 'torso' ? 0.04 : 0);
      if (d < bd) { bd = d; best = k; }
    }
    return best;
  }

  // отрубить часть тела. who: Enemy или труп (Debris kind corpse). cut: направление удара
  sever(who, key, cut, opts = {}) {
    const ch = who.ch, severed = who.severed || (who.severed = new Set());
    if (!ch || severed.has(key) || !ch.parts[key]) return null;
    const part = ch.parts[key], par = part.parent, info = PIECE[key];
    if (!par) return null;
    const sc = who.scale || (who.enemy && who.enemy.scale) || 0.66;
    // культя на теле
    const stump = this.makeCap(par, part.position, part.quaternion, info.r, false);
    // отделяем часть, сохраняя её положение в мире
    this.scene.attach(part);
    severed.add(key); for (const k of (KIDS[key] || [])) severed.add(k);
    const pieceCap = this.makeCap(part, new THREE.Vector3(), new THREE.Quaternion(), info.r, true);
    // скорость куска: инерция тела + удар клинка + немного вверх
    const base = (who.vel || new THREE.Vector3()).clone();
    const v = base.multiplyScalar(0.5).addScaledVector(cut, (opts.power ?? 0.6) * 0.6).add(tmp.set(0, 1.2 + Math.random() * 1.3, 0));
    if (v.length() > 8) v.setLength(8);
    const d = new Debris(this, part, {
      kind: 'gib', vel: v, ang: new THREE.Vector3((Math.random() - 0.5) * 14, (Math.random() - 0.5) * 14, (Math.random() - 0.5) * 14),
      radius: info.r * sc * 2.2 + 0.03, mass: info.mass, dmg: 5 + info.mass * 4, life: 16, localCenter: new THREE.Vector3(...((ch.centers && ch.centers[key]) || info.c)), label: info.label || '',
    });
    d.ch = { parts: { [key]: part } }; d.partKey = key;
    this.add(d);
    // кровь: фонтан из культи и из отрубленного куска
    const jw = part.getWorldPosition(new THREE.Vector3());
    this.spray(jw, cut.clone().normalize().add(tmp2.set(0, 0.6, 0)), 24, 3.2, 0.5, 0.04);
    this.emit(stump, new THREE.Vector3(0, -1, 0), key === 'torso' ? 2.4 : 1.8, key === 'torso' || key === 'head' ? 1.6 : 1);
    this.emit(pieceCap, new THREE.Vector3(0, 1, 0), 1.0, 0.6);
    if (this.enabled) this.decals.add(jw.x, jw.z, 0.18 + info.r * 2, 0x8a0014);
    this.game.sfx.slice && this.game.sfx.slice(key === 'torso' || key === 'head');
    return d;
  }

  // труп: тело врага становится обломком, его можно резать дальше, хватать и бросать
  adoptCorpse(e) {
    const d = new Debris(this, e.root, { kind: 'corpse', vel: e.vel, radius: 0.32, mass: 4, dmg: 14, life: 16, groundY: 0 });
    d.ch = e.ch; d.enemy = e; d.severed = e.severed || new Set(); d.scale = e.scale; d.spin = e.spin.clone();
    this.add(d);
    e.corpse = d;
    return d;
  }

  // существо разрубили или раздавили: куски туши и кровь
  creatureGibs(e, dir, force = 6) {
    const c = e.center(new THREE.Vector3()), col = e.ch.color || 0x555555, sc = e.ch.len || 1;
    const n = 4 + ((Math.random() * 3) | 0);
    for (let i = 0; i < n; i++) {
      const g = new THREE.DodecahedronGeometry(1, 0); g.scale(1, 0.7, 0.9);
      const geo = mergeColored([{ g, c: i % 3 === 2 ? (this.enabled ? 0xa01020 : 0x6a2aa8) : col }, { g: new THREE.SphereGeometry(0.6, 6, 4), c: this.enabled ? 0xc0102a : 0x8a40d0, p: [0, 0.35, 0], s: [1, 0.4, 1] }]);
      const m = partMesh(geo, outlineFor(geo), vcToon(), 0.06);
      const r = 0.06 + Math.random() * 0.06 * sc;
      m.scale.setScalar(r); m.position.copy(c).add(tmp.set((Math.random() - 0.5) * 0.4, Math.random() * 0.2, (Math.random() - 0.5) * 0.4));
      this.scene.add(m);
      const v = tmp2.set(Math.random() - 0.5, 0.6 + Math.random(), Math.random() - 0.5).normalize().multiplyScalar(2 + Math.random() * 3).addScaledVector(tmp3.copy(dir).setY(0).normalize(), Math.min(4, force * 0.4));
      this.add(new Debris(this, m, { kind: 'gib', vel: v, ang: new THREE.Vector3((Math.random() - 0.5) * 12, (Math.random() - 0.5) * 12, (Math.random() - 0.5) * 12), radius: r * 1.1, mass: 0.5, dmg: 4, life: 12 }));
    }
    this.splat(c, 1.1); this.spray(c, UP, 30, 3.5, 1, 0.05);
    this.game.sfx.slice && this.game.sfx.slice(true);
  }

  // молот: тело разлетается на части
  explode(who, dir, power = 1) {
    const keys = ['head', 'armL', 'armR', 'legL', 'legR', 'foreL', 'foreR'].filter(k => !(who.severed && who.severed.has(k)));
    const c = (who.center ? who.center(new THREE.Vector3()) : who.root.position.clone().setY(0.45));
    let n = 0;
    for (const k of keys) {
      if (Math.random() < 0.35 && n >= 2) continue;
      const part = who.ch.parts[k]; if (!part || (who.severed && who.severed.has(k))) continue;
      const out = part.getWorldPosition(new THREE.Vector3()).sub(c).setY(0.3).normalize();
      const v = out.multiplyScalar(2.5 + Math.random() * 2.5 * power).addScaledVector(dir, 2).add(tmp.set(0, 1.5, 0));
      if (this.sever(who, k, v, { power: 1 })) n++;
    }
    this.splat(c, 1.4);
    this.spray(c, UP, 40, 4, 1.2, 0.05);
    this.game.fx.text(c.clone().add(tmp.set(0, 0.6, 0)), 'ВДРЕБЕЗГИ!', { color: '#ff6080', stroke: '#300010', size: 0.32, life: 0.9 });
  }

  add(d) {
    this.list.push(d);
    if (d.kind === 'corpse') { // не больше 10 тел сразу
      const cs = this.list.filter(x => x.kind === 'corpse' && !x.held && x.life > 1);
      if (cs.length > 8) cs[0].life = 0.8;
    }
    // ограничиваем количество: убираем самые старые (не те, что в руке)
    const soft = x => x.kind === 'gib' || x.kind === 'corpse';
    let n = this.list.filter(soft).length;
    for (let i = 0; i < this.list.length && n > 50; i++) { const o = this.list[i]; if (soft(o) && !o.held && o.life > 1) { o.life = 0.8; n--; } }
  }
  remove(d) {
    const i = this.list.indexOf(d); if (i >= 0) this.list.splice(i, 1);
    this.scene.remove(d.obj);
    if (!d.dead) { d.dead = true; d.onRemove && d.onRemove(); }
  }

  // разрез трупов и кусков, через которые прошёл клинок
  cutCorpses(a, b, vel, power) {
    let n = 0;
    for (const d of this.list) {
      if (d.kind !== 'corpse' || d.held || d.cutCd > 0) continue;
      if (d.center(tmp).distanceTo(a) > 1.6 && d.center(tmp).distanceTo(b) > 1.6) continue;
      const key = this.pickPart(d.ch, d.severed, a, b, 0.22);
      if (!key) continue;
      d.cutCd = 0.25;
      const piece = this.sever(d, key, vel, { power });
      if (piece) n++;
    }
    return n;
  }

  // предметы арены, которые можно бросать
  spawnProps(pillars) {
    const defs = [
      () => this.barrel(), () => this.crate(), () => this.rock(), () => this.barrel(), () => this.crate(), () => this.rock(), () => this.barrel(), () => this.crate(),
    ];
    defs.forEach((mk, i) => {
      const a = (i / defs.length) * Math.PI * 2 + 0.35, r = 6.5 + (i % 3) * 1.2;
      const p = new THREE.Vector3(Math.sin(a) * r, 0, Math.cos(a) * r);
      if (p.z < -7.5) p.z += 4; // не загораживаем ворота
      const { mesh, radius, mass, label } = mk();
      mesh.position.copy(p).setY(radius * 0.6); mesh.rotation.y = Math.random() * 6;
      this.scene.add(mesh);
      const d = new Debris(this, mesh, { kind: 'prop', radius, mass, dmg: 8 + mass * 3, life: Infinity, label });
      this.add(d);
      this.game.destruct?.add(mesh, { mat: label === 'Валун' ? 'stone' : 'wood', debris: d, hp: label === 'Валун' ? 70 : 34 });
    });
  }
  barrel() {
    const items = [{ g: new THREE.CylinderGeometry(0.26, 0.26, 0.62, 12), c: 0x7a4a26 }];
    for (const y of [-0.22, 0, 0.22]) items.push({ g: new THREE.CylinderGeometry(0.275, 0.275, 0.05, 12), c: 0x3a3040, p: [0, y, 0] });
    const geo = mergeColored(items);
    return { mesh: partMesh(geo, outlineFor(geo), vcToon(), 0.012), radius: 0.32, mass: 3, label: 'Бочка' };
  }
  crate() {
    const items = [{ g: new THREE.BoxGeometry(0.5, 0.5, 0.5), c: 0x9a6a3a }];
    for (const s of [-1, 1]) { items.push({ g: new THREE.BoxGeometry(0.52, 0.07, 0.52), c: 0x5a3a20, p: [0, s * 0.2, 0] }); items.push({ g: new THREE.BoxGeometry(0.07, 0.52, 0.52), c: 0x5a3a20, p: [s * 0.2, 0, 0] }); }
    const geo = mergeColored(items);
    return { mesh: partMesh(geo, outlineFor(geo), vcToon(), 0.012), radius: 0.3, mass: 2.5, label: 'Ящик' };
  }
  rock() {
    const g = new THREE.DodecahedronGeometry(0.28, 0); g.scale(1, 0.8, 1.1);
    const geo = mergeColored([{ g, c: 0x6a6478 }, { g: new THREE.OctahedronGeometry(0.08), c: PURPLE, p: [0.1, 0.18, 0.05] }]);
    return { mesh: partMesh(geo, outlineFor(geo), vcToon(), 0.012), radius: 0.3, mass: 4, label: 'Валун' };
  }

  clear() {
    for (const d of this.list) { this.scene.remove(d.obj); if (!d.dead) { d.dead = true; d.onRemove && d.onRemove(); } }
    this.list.length = 0; this.emitters.length = 0;
    this.drops.clear(); this.decals.clear();
  }

  update(dt) {
    const g = this.game;
    this.landBudget = 25;
    this.drops.update(dt, (x, z, s) => this.onLand(x, z, s));
    // фонтаны из культей
    for (let i = this.emitters.length - 1; i >= 0; i--) {
      const em = this.emitters[i];
      em.t -= dt;
      if (em.t <= 0 || !em.obj.parent) { this.emitters.splice(i, 1); continue; }
      const k = em.t / em.t0, n = Math.random() < k * em.rate * 2 ? (k > 0.5 ? 2 : 1) : 0;
      if (!n) continue;
      const p = em.obj.getWorldPosition(tmp3);
      const dir = em.dir.clone().applyQuaternion(em.obj.getWorldQuaternion(tmpQ));
      // пульсирующая струя
      const pulse = 0.6 + 0.4 * Math.max(0, Math.sin(g.time * 14));
      this.spray(p.clone(), dir, n * 2, 1.8 * pulse * (0.5 + k), 0.25, 0.028);
    }
    // физика обломков
    for (let i = this.list.length - 1; i >= 0; i--) {
      const d = this.list[i];
      d.cutCd -= dt;
      if (d.life !== Infinity) {
        d.life -= dt;
        if (d.life < 1) d.obj.position.y -= dt * 0.4; // уходит в пол
        if (d.life <= 0) { this.remove(d); continue; }
      }
      if (d.kind === 'corpse') this.corpsePose(d, dt);
      if (d.held) continue;
      const p = d.obj.position, v = d.vel;
      const moving = v.lengthSq() > 0.0004 || p.y > d.groundY + 0.01;
      if (!moving) { d.ang.multiplyScalar(Math.max(0, 1 - dt * 6)); continue; }
      v.y -= GRAV * dt;
      p.addScaledVector(v, dt);
      if (d.kind !== 'corpse' && d.ang.lengthSq() > 1e-4) { tmpQ.setFromAxisAngle(tmp.copy(d.ang).normalize(), d.ang.length() * dt); d.obj.quaternion.premultiply(tmpQ); }
      if (p.y < d.groundY) {
        p.y = d.groundY;
        const impact = -v.y;
        if (impact > 3) {
          const hard = d.kind === 'prop' || d.kind === 'shard';
          if (!hard) { this.splat(d.center(tmp), Math.min(1.2, impact / 8)); }
          g.sfx.thud && g.sfx.thud(Math.min(1, impact / 10));
          if (hard) g.fx.particles.burst(p.clone().setY(0.1), 8, 0x8a7a90, 2, 0.1, 0.4, { grav: 6 });
          // брошенный предмет разбивается о пол
          if (d.breakable && (d.kind === 'prop' || d.thrown) && impact > 6.5 && g.destruct) { g.destruct.impact(d.breakable, d.center(new THREE.Vector3()), v.clone(), d.mass); if (d.dead) continue; }
        }
        v.y = impact > 2 ? impact * 0.25 : 0;
        v.x *= 0.55; v.z *= 0.55; d.ang.multiplyScalar(0.6);
        if (impact < 2 && Math.hypot(v.x, v.z) < 0.4) { v.set(0, 0, 0); d.thrown = false; }
        if (d.thrown && v.length() < 3) d.thrown = false;
      }
      // стены арены
      const wn = keepIn(p, d.radius * 0.8 + 0.05, d.wallR ?? ARENA_R - 0.25);
      if (wn) { const dn = v.x * wn.x + v.z * wn.z; if (dn > 0) { v.x -= wn.x * dn * 1.5; v.z -= wn.z * dn * 1.5; if (dn > 6) g.sfx.thud && g.sfx.thud(0.6); } }
      // потолок комнаты
      const cy = ceilAt(p.x, p.z) - d.radius;
      if (p.y > cy) { p.y = cy; if (v.y > 0) v.y = -v.y * 0.3; }
      // попадания брошенным
      if (d.thrown) {
        const sp = v.length();
        if (sp < 3) { d.thrown = false; continue; }
        const c = d.center(new THREE.Vector3());
        for (const e of g.targets()) {
          if (e.dead || e.held || d.hitSet.has(e)) continue;
          if (e.center(tmp).distanceTo(c) < d.radius + (e.radius || 0.25) + 0.15) {
            d.hitSet.add(e);
            const dmg = d.dmg * Math.min(3, sp / 6) * g.player.dmgMult;
            g.hitEnemy(e, dmg, v.clone(), Math.min(9, sp * 0.45 * d.mass / 2 + 2), { src: 'throw', at: c.clone(), lift: 2.5, stun: 1.2 });
            if (!e.isHero && this.enabled) this.spray(c, v.clone().normalize(), 10, 2.5, 0.8, 0.05);
            g.fx.text(c.clone().add(tmp.set(0, 0.4, 0)), 'Бросок!', { color: '#ffb0ff', size: 0.2, life: 0.6 });
            v.multiplyScalar(0.55);
            if (d.breakable && g.destruct && sp > 7) { g.destruct.impact(d.breakable, c.clone(), v.clone(), d.mass * 0.7); if (d.dead) break; }
          }
        }
      }
    }
  }

  // поза трупа: в полёте крутится, на земле ложится плашмя, в руке висит
  corpsePose(d, dt) {
    const body = d.ch.body, onGround = d.obj.position.y <= 0.001 && Math.abs(d.vel.y) < 0.01;
    if (d.held) {
      body.rotation.x += (0.15 - body.rotation.x) * Math.min(1, dt * 6); body.rotation.z += (Math.sin(this.game.time * 3) * 0.2 - body.rotation.z) * Math.min(1, dt * 4);
      body.position.y += (0 - body.position.y) * Math.min(1, dt * 6);
      const P = d.ch.parts; // руки и ноги болтаются
      for (const k of ['armL', 'armR', 'legL', 'legR']) if (P[k] && !d.severed.has(k)) P[k].rotation.x = Math.sin(this.game.time * 5 + k.length) * 0.4;
      return;
    }
    if (!onGround) { body.rotation.x += d.spin.x * dt * 0.6; body.rotation.z += d.spin.z * dt * 0.6; d.spin.multiplyScalar(Math.max(0, 1 - dt * 0.5)); return; }
    const tx = -Math.PI / 2 * d.lie;
    body.rotation.x += (tx - body.rotation.x) * Math.min(1, dt * 7);
    body.rotation.z += (0 - body.rotation.z) * Math.min(1, dt * 7);
    body.position.y += (0.1 - body.position.y) * Math.min(1, dt * 7);
  }
}
