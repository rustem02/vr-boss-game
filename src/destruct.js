// Разрушаемость: всё на арене режется, крошится и взрывается.
// Объект режется плоскостью клинка (как ударил — так и разрезал) или раскалывается на куски.
// Следы ударов (порезы, трещины, ожоги) — дочерние объекты меша, при разрушении переезжают на свой обломок.
import * as THREE from 'three';
import { vcToon, outlineFor, partMesh, canvasTex, PURPLE } from './toon.js';
import { Debris } from './gore.js';
import { DecalGeometry } from 'three/examples/jsm/geometries/DecalGeometry.js';

const MATS = {
  wood: { hp: 40, inner: 0xe0b070, chip: 0x9a6a3a, cut: 1.0, dens: 500, snd: 'wood' },
  stone: { hp: 110, inner: 0xb0a6c0, chip: 0x8a7a90, cut: 0.55, dens: 2200, snd: 'stone' },
  metal: { hp: 80, inner: 0xc8c8d8, chip: 0xb0b0c0, cut: 0.6, dens: 3000, snd: 'metal' },
  crystal: { hp: 26, inner: 0xffe0ff, chip: 0xd090ff, cut: 1.3, dens: 1500, snd: 'crystal', glow: true },
  bone: { hp: 50, inner: 0xfff0e0, chip: 0xe8e0d0, cut: 0.9, dens: 1200, snd: 'bone' },
};
const MAX_SHARDS = 90, MARKS_PER = 14;
const UP = new THREE.Vector3(0, 1, 0), Z = new THREE.Vector3(0, 0, 1);
const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3(), tmp3 = new THREE.Vector3(), tmpQ = new THREE.Quaternion(), tmpM = new THREE.Matrix4();
const ray = new THREE.Raycaster();

// ---------- текстуры следов ----------
let MARK = null;
function markMats() {
  if (MARK) return MARK;
  const slash = canvasTex(128, 32, (c, w, h) => {
    c.clearRect(0, 0, w, h);
    const grd = c.createLinearGradient(0, 0, 0, h);
    grd.addColorStop(0, 'rgba(0,0,0,0)'); grd.addColorStop(0.35, 'rgba(60,20,40,0.9)'); grd.addColorStop(0.5, 'rgba(10,2,8,1)'); grd.addColorStop(0.65, 'rgba(60,20,40,0.9)'); grd.addColorStop(1, 'rgba(0,0,0,0)');
    c.fillStyle = grd; c.beginPath(); c.moveTo(0, h / 2); c.quadraticCurveTo(w / 2, -2, w, h / 2); c.quadraticCurveTo(w / 2, h + 2, 0, h / 2); c.fill();
    c.strokeStyle = 'rgba(255,230,255,0.5)'; c.lineWidth = 1; c.beginPath(); c.moveTo(6, h / 2 - 3); c.quadraticCurveTo(w / 2, 3, w - 6, h / 2 - 3); c.stroke();
  });
  const scorch = canvasTex(128, 128, (c, w, h) => {
    const g = c.createRadialGradient(64, 64, 2, 64, 64, 62);
    g.addColorStop(0, 'rgba(8,0,12,0.95)'); g.addColorStop(0.35, 'rgba(25,4,34,0.85)'); g.addColorStop(0.7, 'rgba(70,20,110,0.3)'); g.addColorStop(1, 'rgba(0,0,0,0)');
    c.fillStyle = g; c.fillRect(0, 0, w, h);
    // неровный рваный край — лучи сажи
    c.globalCompositeOperation = 'source-over';
    for (let i = 0; i < 22; i++) {
      const a = Math.random() * 6.283, l = 34 + Math.random() * 24, wd = 0.08 + Math.random() * 0.12;
      const gr = c.createLinearGradient(64, 64, 64 + Math.cos(a) * l, 64 + Math.sin(a) * l);
      gr.addColorStop(0, 'rgba(15,2,22,0.6)'); gr.addColorStop(1, 'rgba(15,2,22,0)');
      c.fillStyle = gr; c.beginPath(); c.moveTo(64, 64);
      c.lineTo(64 + Math.cos(a - wd) * l, 64 + Math.sin(a - wd) * l); c.lineTo(64 + Math.cos(a + wd) * l, 64 + Math.sin(a + wd) * l); c.fill();
    }
    // тлеющие фиолетовые прожилки
    c.strokeStyle = 'rgba(200,120,255,0.45)'; c.lineWidth = 1.2;
    for (let i = 0; i < 7; i++) { let a = Math.random() * 6.283, r = 10; c.beginPath(); c.moveTo(64 + Math.cos(a) * r, 64 + Math.sin(a) * r); for (let k = 0; k < 5; k++) { r += 6 + Math.random() * 6; a += (Math.random() - 0.5) * 0.6; c.lineTo(64 + Math.cos(a) * r, 64 + Math.sin(a) * r); } c.stroke(); }
  });
  const crack = canvasTex(128, 128, (c, w, h) => {
    c.strokeStyle = 'rgba(15,5,20,0.95)'; c.lineCap = 'round';
    for (let i = 0; i < 8; i++) {
      let x = 64, y = 64, a = (i / 8) * 6.28 + Math.random() * 0.5; c.lineWidth = 4;
      c.beginPath(); c.moveTo(x, y);
      for (let s = 0; s < 6; s++) { a += (Math.random() - 0.5) * 0.9; x += Math.cos(a) * 9; y += Math.sin(a) * 9; c.lineTo(x, y); c.lineWidth = Math.max(1, 4 - s * 0.6); }
      c.stroke();
    }
    const g = c.createRadialGradient(64, 64, 0, 64, 64, 22); g.addColorStop(0, 'rgba(20,8,26,0.9)'); g.addColorStop(1, 'rgba(0,0,0,0)'); c.fillStyle = g; c.fillRect(0, 0, w, h);
  });
  const mk = (map, opts = {}) => new THREE.MeshBasicMaterial({ map, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -4, polygonOffsetUnits: -4, ...opts });
  MARK = { slash: mk(slash), scorch: mk(scorch), crack: mk(crack), geo: new THREE.PlaneGeometry(1, 1) };
  return MARK;
}

const matCache = {};
function shardMat(type) {
  if (matCache[type]) return matCache[type];
  const m = vcToon();
  if (MATS[type].glow) m.emissive = new THREE.Color(0x5018a0);
  return (matCache[type] = m);
}

// ---------- геометрия: плоский разрез с заглушкой ----------
// pos, col: плоские массивы треугольников. Возвращает [перед, зад] — {pos, col} или null.
function splitTris(pos, col, n, c, capCol, noCap = false) {
  const F = [], Fc = [], B = [], Bc = [], cut = [];
  const v = [[0, 0, 0], [0, 0, 0], [0, 0, 0]], k = [[0, 0, 0], [0, 0, 0], [0, 0, 0]], d = [0, 0, 0];
  const lerp = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
  for (let i = 0; i < pos.length; i += 9) {
    let pos_ = 0, neg = 0;
    for (let j = 0; j < 3; j++) {
      const o = i + j * 3;
      v[j][0] = pos[o]; v[j][1] = pos[o + 1]; v[j][2] = pos[o + 2];
      k[j][0] = col[o]; k[j][1] = col[o + 1]; k[j][2] = col[o + 2];
      d[j] = n.x * v[j][0] + n.y * v[j][1] + n.z * v[j][2] - c;
      if (d[j] > 1e-6) pos_++; else if (d[j] < -1e-6) neg++;
    }
    if (!neg) { for (let j = 0; j < 3; j++) { F.push(...v[j]); Fc.push(...k[j]); } continue; }
    if (!pos_) { for (let j = 0; j < 3; j++) { B.push(...v[j]); Bc.push(...k[j]); } continue; }
    const fp = [], fc = [], bp = [], bc = [];
    for (let j = 0; j < 3; j++) {
      const jn = (j + 1) % 3, a = d[j], b = d[jn];
      if (a >= 0) { fp.push(v[j].slice()); fc.push(k[j].slice()); }
      if (a <= 0) { bp.push(v[j].slice()); bc.push(k[j].slice()); }
      if ((a > 0 && b < 0) || (a < 0 && b > 0)) {
        const t = a / (a - b), p = lerp(v[j], v[jn], t), q = lerp(k[j], k[jn], t);
        fp.push(p); fc.push(q); bp.push(p.slice()); bc.push(q.slice()); cut.push(p);
      }
    }
    for (let j = 1; j + 1 < fp.length; j++) { F.push(...fp[0], ...fp[j], ...fp[j + 1]); Fc.push(...fc[0], ...fc[j], ...fc[j + 1]); }
    for (let j = 1; j + 1 < bp.length; j++) { B.push(...bp[0], ...bp[j], ...bp[j + 1]); Bc.push(...bc[0], ...bc[j], ...bc[j + 1]); }
  }
  // заглушка: выпуклая оболочка точек среза
  if (!noCap && cut.length >= 3) {
    const u = new THREE.Vector3(), w = new THREE.Vector3();
    u.copy(Math.abs(n.y) < 0.9 ? UP : Z).cross(n).normalize(); w.crossVectors(n, u); // u × w = n
    const pts = cut.map(p => ({ p, x: p[0] * u.x + p[1] * u.y + p[2] * u.z, y: p[0] * w.x + p[1] * w.y + p[2] * w.z }));
    pts.sort((a, b) => a.x - b.x || a.y - b.y);
    const cr = (o, a, b) => (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
    const lo = [], hi = [];
    for (const p of pts) { while (lo.length >= 2 && cr(lo[lo.length - 2], lo[lo.length - 1], p) <= 1e-9) lo.pop(); lo.push(p); }
    for (let i = pts.length - 1; i >= 0; i--) { const p = pts[i]; while (hi.length >= 2 && cr(hi[hi.length - 2], hi[hi.length - 1], p) <= 1e-9) hi.pop(); hi.push(p); }
    const hull = lo.slice(0, -1).concat(hi.slice(0, -1)); // против часовой вокруг n
    if (hull.length >= 3) {
      const cen = [0, 0, 0]; for (const h of hull) { cen[0] += h.p[0]; cen[1] += h.p[1]; cen[2] += h.p[2]; }
      cen[0] /= hull.length; cen[1] /= hull.length; cen[2] /= hull.length;
      const cc = [capCol.r, capCol.g, capCol.b], cd = [capCol.r * 0.8, capCol.g * 0.8, capCol.b * 0.8];
      for (let i = 0; i < hull.length; i++) {
        const a = hull[i].p, b = hull[(i + 1) % hull.length].p;
        F.push(...cen, ...b, ...a); Fc.push(...cc, ...cd, ...cd);   // нормаль −n
        B.push(...cen, ...a, ...b); Bc.push(...cc, ...cd, ...cd);   // нормаль +n
      }
    }
  }
  return [F.length >= 9 ? { pos: F, col: Fc } : null, B.length >= 9 ? { pos: B, col: Bc } : null];
}

function bbox(pos) {
  const mn = [Infinity, Infinity, Infinity], mx = [-Infinity, -Infinity, -Infinity];
  for (let i = 0; i < pos.length; i += 3) for (let j = 0; j < 3; j++) { const x = pos[i + j]; if (x < mn[j]) mn[j] = x; if (x > mx[j]) mx[j] = x; }
  return { mn, mx, c: [(mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2, (mn[2] + mx[2]) / 2], s: [mx[0] - mn[0], mx[1] - mn[1], mx[2] - mn[2]] };
}
const volOf = bb => Math.max(1e-5, bb.s[0] * bb.s[1] * bb.s[2] * 0.6);

// Готовим меш: треугольники + цвета вершин, масштаб запечён.
function prepGeo(mesh) {
  let g = mesh.geometry;
  g = g.index ? g.toNonIndexed() : g;
  const p = g.getAttribute('position'), n = p.count, pos = new Float32Array(n * 3), col = new Float32Array(n * 3);
  const s = mesh.scale, cAttr = g.getAttribute('color');
  const mc = (mesh.material && mesh.material.color) ? mesh.material.color : new THREE.Color(0xffffff);
  const vc = mesh.material && mesh.material.vertexColors && cAttr;
  for (let i = 0; i < n; i++) {
    pos[i * 3] = p.getX(i) * s.x; pos[i * 3 + 1] = p.getY(i) * s.y; pos[i * 3 + 2] = p.getZ(i) * s.z;
    if (vc) { col[i * 3] = cAttr.getX(i); col[i * 3 + 1] = cAttr.getY(i); col[i * 3 + 2] = cAttr.getZ(i); }
    else { col[i * 3] = mc.r; col[i * 3 + 1] = mc.g; col[i * 3 + 2] = mc.b; }
  }
  return { pos, col };
}

export class Destruct {
  constructor(game) {
    this.game = game; this.list = []; this.shards = 0; this.markCount = 0; this.now = 0;
    markMats();
    // следы на полу
    this.floor = {};
    for (const k of ['scorch', 'crack']) {
      const g = new THREE.PlaneGeometry(1, 1); g.rotateX(-Math.PI / 2);
      const m = new THREE.InstancedMesh(g, MARK[k], 80);
      m.frustumCulled = false; m.count = 0; m.renderOrder = 2;
      game.scene.add(m); this.floor[k] = { m, next: 0 };
    }
  }

  // ---------- регистрация ----------
  // mesh — меш в сцене; o: { mat, hp, debris, onBreak, statics: [меши, которые упадут вместе] }
  add(mesh, o = {}) {
    const { pos, col } = o.data || prepGeo(mesh);
    const bb = bbox(pos), M = MATS[o.mat || 'stone'];
    const vol = o.vol || volOf(bb);
    let r = 0; for (let i = 0; i < pos.length; i += 3) r = Math.max(r, Math.hypot(pos[i] - bb.c[0], pos[i + 1] - bb.c[1], pos[i + 2] - bb.c[2]));
    const hp = o.hp ?? Math.round(M.hp * Math.max(0.3, Math.cbrt(vol / 0.12)));
    const B = { mesh, pos, col, mat: o.mat || 'stone', M, hp, maxHp: hp, vol, center: new THREE.Vector3(...bb.c), r, debris: o.debris || null, box: o.box ? bb : null, grid: o.grid || null,
      onBreak: o.onBreak || null, world: !o.debris, marks: [], cd: new Map(), burn: 0, planes: o.planes || [], depth: o.depth || 0, falls: o.falls || [], original: !o.debris && !o.shard };
    if (B.debris) B.debris.breakable = B;
    this.list.push(B);
    return B;
  }
  remove(B) { const i = this.list.indexOf(B); if (i >= 0) this.list.splice(i, 1); }
  worldCenter(B, v = new THREE.Vector3()) { return B.mesh.localToWorld(v.copy(B.center)); }
  alive(B) { return B.mesh.visible && B.mesh.parent && !(B.debris && B.debris.dead); }
  // свежие обломки неуязвимы долю секунды, иначе луч дробит их лавиной
  hittable(B) { return this.alive(B) && !(B.immune > this.now); }

  // ---------- общие попадания ----------
  // Ближайший объект к отрезку a-b (для клинка, луча) в пределах rad
  *alongSeg(a, b, rad) {
    this.wake(gi => { const d = segPoint(a, b, gi.c); return d.dist < gi.r + rad && boxDist(gi, d.p) < rad + 0.02 ? d.p : null; });
    for (const B of this.list) {
      if (!this.hittable(B)) continue;
      const c = this.worldCenter(B, tmp3);
      const d = segPoint(a, b, c);
      if (d.dist >= B.r + rad) continue;
      if (B.box && this.boxGap(B, d.p) > rad + 0.02) continue;
      yield { B, at: d.p };
    }
  }
  hitSphere(p, r) {
    this.wake(gi => gi.c.distanceTo(p) < gi.r + r && boxDist(gi, p) < r ? p : null);
    for (const B of this.list) {
      if (!this.hittable(B)) continue;
      if (B.box) { if (this.boxGap(B, p) < r) return B; continue; }
      if (this.worldCenter(B, tmp3).distanceTo(p) < B.r * 0.85 + r) return B;
    }
    return null;
  }
  // расстояние от точки до плоского «ящика» (стены, плиты потолка) — для них сфера слишком груба
  boxGap(B, p) {
    const l = B.mesh.worldToLocal(tmp2.copy(p)), bb = B.box;
    const dx = Math.max(0, Math.abs(l.x - bb.c[0]) - bb.s[0] / 2), dy = Math.max(0, Math.abs(l.y - bb.c[1]) - bb.s[1] / 2), dz = Math.max(0, Math.abs(l.z - bb.c[2]) - bb.s[2] / 2);
    return Math.hypot(dx, dy, dz);
  }

  // ---------- сетки (стены, потолок): тысячи плит одним InstancedMesh, настоящий меш появляется только при попадании ----------
  // items: [{ pos: Vector3, quat: Quaternion }], size: [w, h, d]
  addGrid(o) {
    const { items, size, mat, color, matName = 'stone', hp, scene, map } = o;
    const geo = new THREE.BoxGeometry(...size);
    const material = mat;
    const inst = new THREE.InstancedMesh(geo, material, items.length);
    const m4 = new THREE.Matrix4(), one = new THREE.Vector3(1, 1, 1);
    const half = new THREE.Vector3(...size).multiplyScalar(0.5);
    const G = { inst, geo, material, matName, hp, color: new THREE.Color(color), items: [], size, outline: o.outline ?? 0.03, tag: o.tag || 'grid' };
    items.forEach((it, i) => {
      m4.compose(it.pos, it.quat, one); inst.setMatrixAt(i, m4);
      G.items.push({ i, c: it.pos.clone(), q: it.quat.clone(), qi: it.quat.clone().invert(), half, r: half.length(), live: true, G });
    });
    inst.instanceMatrix.needsUpdate = true;
    inst.computeBoundingSphere();
    scene.add(inst);
    if (G.outline > 0) {
      const ol = new THREE.InstancedMesh(smoothBox(geo), outlineInst(G.outline), items.length);
      ol.instanceMatrix = inst.instanceMatrix; ol.frustumCulled = false; ol.raycast = () => {};
      scene.add(ol); G.ol = ol;
    }
    inst.frustumCulled = false;
    // данные для разрушения — одни на всю сетку
    const tmpMesh = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ color: G.color }));
    G.data = prepGeo(tmpMesh);
    this.grids = this.grids || []; this.grids.push(G);
    return G;
  }
  // будит плиты, которых коснулось попадание: test(item) -> точка или null
  wake(test) {
    if (!this.grids) return;
    for (const G of this.grids) for (const it of G.items) {
      if (!it.live) continue;
      if (test(it)) this.materialize(it);
    }
  }
  materialize(it) {
    const G = it.G; it.live = false;
    const m4 = new THREE.Matrix4().makeScale(0, 0, 0);
    G.inst.setMatrixAt(it.i, m4); G.inst.instanceMatrix.needsUpdate = true;
    const mesh = new THREE.Mesh(G.geo, G.material);
    if (G.outline > 0) { const o = new THREE.Mesh(smoothBox(G.geo), outlineMat0(G.outline)); o.raycast = () => {}; mesh.add(o); }
    mesh.position.copy(it.c); mesh.quaternion.copy(it.q);
    this.game.scene.add(mesh); mesh.updateMatrixWorld(true);
    const B = this.add(mesh, { mat: G.matName, hp: G.hp, data: G.data, box: true, grid: it });
    B.onReset = null;
    it.B = B;
    return B;
  }

  // Удар оружием. Возвращает true, если что-то задели.
  weapon(a, b, vel, speed, def, key, mult = 1) {
    let any = false;
    const blunt = !!def.blunt;
    for (const { B, at } of [...this.alongSeg(a, b, 0.08)]) {
      if ((B.cd.get(key) || 0) > 0) continue;
      if (!this.surface(B, at)) continue;
      B.cd.set(key, 0.3);
      any = true;
      const k = Math.min(1.6, Math.max(0.5, speed / (def.ref || 6)));
      const dmg = def.dmg * k * mult;
      const sp = this.surf;
      const vdir = (vel.lengthSq() > 1e-8 ? vel.clone() : new THREE.Vector3().subVectors(b, a)).normalize();
      this.chips(B, sp.p, sp.n, 6 + k * 6);
      this.game.sfx.impact?.(B.M.snd, Math.min(1, k * 0.7));
      if (blunt) {
        this.mark(B, sp, 'crack', vdir, 0.25 + 0.15 * k);
        B.hp -= dmg;
        if (B.hp <= 0) this.shatter(B, sp.p, vdir, 2 + k * 2);
        else this.nudge(B, vdir, 2.5 * k);
      } else {
        const cutPow = dmg * B.M.cut;
        if (cutPow >= B.hp || cutPow >= B.maxHp * 0.5) {
          // режем по плоскости клинка
          const n = tmp.crossVectors(tmp3.subVectors(b, a), vdir);
          if (n.lengthSq() < 1e-8) n.crossVectors(tmp3.subVectors(b, a), UP);
          this.slice(B, sp.p, n.normalize(), vdir, 1.2 + k);
        } else {
          this.mark(B, sp, 'slash', tmp3.subVectors(b, a).normalize(), 0.35 + 0.15 * k);
          B.hp -= dmg;
          if (B.hp <= 0) { const n = tmp.crossVectors(tmp3.subVectors(b, a), vdir); if (n.lengthSq() < 1e-8) n.set(1, 0, 0); this.slice(B, sp.p, n.normalize(), vdir, 1.2 + k); }
          else this.nudge(B, vdir, 1.5 * k);
        }
      }
    }
    return any;
  }

  // Взрыв / волна магии
  blast(center, radius, dmg, o = {}) {
    if (o.src !== 'roar' && o.src !== 'clap' && dmg >= 18 && center.y < 1.6) this.floorMark('scorch', center, Math.min(1.5, radius * 0.3 + dmg * 0.006));
    if (o.crater) this.floorMark('crack', center, o.crater);
    this.wake(gi => gi.c.distanceTo(center) < gi.r + radius && boxDist(gi, center) < radius ? center : null);
    for (const B of [...this.list]) {
      if (!this.hittable(B)) continue;
      const c = this.worldCenter(B, new THREE.Vector3());
      const d = B.box ? this.boxGap(B, center) : c.distanceTo(center) - B.r * 0.7;
      if (d > radius) continue;
      const k = o.falloff === false ? 1 : 1 - 0.5 * Math.max(0, d) / radius;
      const dir = c.clone().sub(center); if (dir.lengthSq() < 1e-4) dir.set(0, 1, 0); dir.normalize();
      if (o.src !== 'roar' && dmg >= 12 && this.surface(B, c.clone().addScaledVector(dir, -B.r * 2), dir.clone().negate())) this.mark(B, this.surf, 'scorch', dir, Math.min(1.1, 0.3 + dmg * 0.008));
      B.hp -= dmg * k * (o.objMult ?? 1.2);
      if (B.hp <= 0) this.shatter(B, c.clone().addScaledVector(dir, -B.r * 0.6), dir, 3 + dmg * 0.05 + (o.force || 0) * 0.3);
      else this.nudge(B, dir.setY(Math.max(dir.y, 0.3)).normalize(), (o.force || 3) * k);
    }
  }

  // Луч / лазер: постоянный урон по отрезку
  beam(a, b, dmg, kind = 'beam') {
    for (const { B, at } of [...this.alongSeg(a, b, kind === 'beam' ? 0.35 : 0.06)]) {
      B.hp -= dmg;
      B.burn -= 1;
      if (B.burn <= 0 && this.surface(B, at)) {
        B.burn = kind === 'beam' ? 2 : 4;
        this.mark(B, this.surf, 'scorch', tmp.subVectors(b, a).normalize(), kind === 'beam' ? 0.5 : 0.18);
        this.chips(B, this.surf.p, this.surf.n, 4, PURPLE);
      }
      if (B.hp <= 0) {
        const dir = tmp.subVectors(b, a).normalize().clone();
        if (kind === 'laser') { const n = tmp2.crossVectors(dir, UP); if (n.lengthSq() < 1e-6) n.set(1, 0, 0); this.slice(B, at, n.normalize(), dir, 1.5); }
        else this.shatter(B, at, dir, 5);
      }
    }
    // прожжённый пол
    if (a.y > 0.05 && b.y < 0.1 && Math.random() < 0.35) { const t = a.y / Math.max(1e-4, a.y - b.y); this.floorMark('scorch', a.clone().lerp(b, Math.min(1, t)), kind === 'beam' ? 0.9 : 0.25); }
  }

  // Снаряд игрока задел объект
  projectile(B, s, pos) {
    if (s.explode) return; // взрыв сам ударит через blast
    const dir = s.vel ? tmp.copy(s.vel).normalize().clone() : new THREE.Vector3(0, 0, 1);
    if (!this.surface(B, pos.clone().addScaledVector(dir, -0.5), dir)) return;
    const sp = this.surf;
    this.chips(B, sp.p, sp.n, 8, PURPLE);
    this.game.sfx.impact?.(B.M.snd, 0.6);
    B.hp -= (s.dmg || 10) * 1.3;
    if (s.cutter) {
      const n = tmp2.crossVectors(dir, UP); if (n.lengthSq() < 1e-6) n.set(1, 0, 0);
      if (B.hp <= 0 || s.dmg * B.M.cut > B.maxHp * 0.4) return this.slice(B, sp.p, n.normalize(), dir, 2);
      this.mark(B, sp, 'slash', n.cross(sp.n).normalize(), 0.45);
    } else this.mark(B, sp, 'scorch', dir, 0.3);
    if (B.hp <= 0) this.shatter(B, sp.p, dir, 3);
    else this.nudge(B, dir, 2);
  }

  // Брошенный предмет / тело врезался
  impact(B, at, vel, mass) {
    const sp = vel.length(); if (sp < 4) return;
    const dir = vel.clone().normalize();
    const dmg = sp * mass * 2.2;
    if (this.surface(B, at.clone().addScaledVector(dir, -0.5), dir)) { this.mark(B, this.surf, 'crack', dir, 0.3); this.chips(B, this.surf.p, this.surf.n, 6); }
    this.game.sfx.impact?.(B.M.snd, Math.min(1, sp / 12));
    B.hp -= dmg;
    if (B.hp <= 0) this.shatter(B, at, dir, sp * 0.4);
    else this.nudge(B, dir, sp * 0.4 * Math.min(1, mass / 3));
  }

  // ---------- поверхность и следы ----------
  // Находит точку на поверхности объекта у точки p (луч к центру). Результат в this.surf (локальные p, n + мировая точка).
  surface(B, p, dir = null) {
    const c = this.worldCenter(B, new THREE.Vector3());
    const d = dir ? dir.clone() : c.clone().sub(p);
    if (d.lengthSq() < 1e-6) d.set(0, -1, 0);
    d.normalize();
    const from = dir ? p.clone() : c.clone().addScaledVector(d, -(B.r + 0.4));
    if (!dir) { // целимся в точку контакта сбоку, а не строго в центр
      const side = p.clone().sub(c); const len = side.length();
      if (len > 1e-3) { from.copy(c).addScaledVector(side.normalize(), B.r + 0.4); d.copy(side).negate(); }
    }
    ray.set(from, d); ray.far = B.r * 2 + 1;
    const hit = ray.intersectObject(B.mesh, false)[0];
    if (!hit) { this.surf = { p: p.clone(), n: d.clone().negate(), lp: B.mesh.worldToLocal(p.clone()), ln: null }; return true; }
    this.surf = { p: hit.point.clone(), lp: B.mesh.worldToLocal(hit.point.clone()), ln: hit.face.normal.clone(), n: hit.face.normal.clone().transformDirection(B.mesh.matrixWorld) };
    return true;
  }
  // След проецируется на поверхность (декаль) и хранится в локальных координатах меша
  mark(B, sp, kind, dirW, size) {
    if (!sp) return;
    const m = B.mesh; m.updateWorldMatrix(true, false);
    const n = sp.n.clone().normalize();
    const x = dirW.clone().addScaledVector(n, -dirW.dot(n));
    if (x.lengthSq() < 1e-6) x.set(Math.random() - 0.5, Math.random() - 0.5, Math.random() - 0.5).addScaledVector(n, -0.0);
    x.addScaledVector(n, -x.dot(n)).normalize();
    const y = new THREE.Vector3().crossVectors(n, x);
    const q = new THREE.Quaternion().setFromRotationMatrix(tmpM.makeBasis(x, y, n));
    const s = Math.min(size, B.r * 1.3);
    const sz = kind === 'slash' ? new THREE.Vector3(s * 1.7, s * 0.3, Math.min(0.35, s)) : new THREE.Vector3(s, s, Math.min(0.35, s * 0.8));
    let geo;
    try { geo = new DecalGeometry(m, sp.p, new THREE.Euler().setFromQuaternion(q), sz); } catch (e) { return; }
    if (!geo.attributes.position || geo.attributes.position.count < 3) { geo.dispose(); return; }
    geo.applyMatrix4(tmpM.copy(m.matrixWorld).invert());
    this.attachMark(B, m, geo, kind);
  }
  attachMark(B, parent, geo, kind) {
    geo.computeBoundingBox();
    const c = geo.boundingBox.getCenter(new THREE.Vector3());
    geo.translate(-c.x, -c.y, -c.z);
    const mk = new THREE.Mesh(geo, MARK[kind]);
    mk.raycast = () => {}; mk.position.copy(c); mk.renderOrder = 3; mk.userData.kind = kind;
    parent.add(mk); B && B.marks.push(mk); this.markCount++;
    if (B && B.marks.length > MARKS_PER) { const o = B.marks.shift(); o.parent && o.parent.remove(o); o.geometry.dispose(); this.markCount--; }
    return mk;
  }
  floorMark(kind, p, r) {
    const F = this.floor[kind], i = F.next; F.next = (F.next + 1) % 80; F.m.count = Math.max(F.m.count, i + 1);
    tmpQ.setFromAxisAngle(UP, Math.random() * 6.3);
    tmpM.compose(tmp.set(p.x, 0.012 + i * 0.00002 + (kind === 'crack' ? 0.002 : 0), p.z), tmpQ, tmp2.set(r * 2, 1, r * 2));
    F.m.setMatrixAt(i, tmpM); F.m.instanceMatrix.needsUpdate = true;
  }
  chips(B, p, n, count, color) {
    const P = this.game.fx.particles;
    for (let i = 0; i < count; i++) {
      const v = tmp.copy(n).multiplyScalar(2 + Math.random() * 3).add(tmp2.set(Math.random() - 0.5, Math.random() * 0.8, Math.random() - 0.5).multiplyScalar(3));
      P.spawn(p, v, color ?? (Math.random() < 0.6 ? B.M.chip : B.M.inner), 0.05 + Math.random() * 0.05, 0.5 + Math.random() * 0.4, { grav: 9 });
    }
  }
  nudge(B, dir, s) {
    const d = B.debris; if (!d || d.held) return;
    const k = s / Math.max(0.6, d.mass);
    d.vel.addScaledVector(dir, k).add(tmp.set(0, k * 0.4, 0));
    d.ang.add(tmp.set(Math.random() - 0.5, Math.random() - 0.5, Math.random() - 0.5).multiplyScalar(k * 3));
  }

  // ---------- разрушение ----------
  slice(B, atW, nW, dirW, power) {
    nW = nW.clone(); dirW = dirW.clone(); atW = atW.clone();
    const m = B.mesh; m.updateWorldMatrix(true, false);
    const inv = tmpQ.copy(m.getWorldQuaternion(new THREE.Quaternion())).invert();
    const nL = nW.clone().applyQuaternion(inv).normalize();
    const pL = m.worldToLocal(atW.clone());
    const c = nL.dot(pL);
    const [f, b] = splitTris(B.pos, B.col, nL, c, new THREE.Color(B.M.inner));
    if (!f || !b) return this.shatter(B, atW, dirW, power);
    f.planes = [...B.planes, { n: nL.clone(), c, s: 1 }]; b.planes = [...B.planes, { n: nL.clone(), c, s: -1 }];
    this.game.fx.text?.(atW.clone().add(tmp.set(0, 0.3, 0)), 'Разрез!', { color: '#ffd0ff', size: 0.16, life: 0.6 });
    this.burst(B, [f, b], atW, dirW, power, nW);
  }
  shatter(B, atW, dirW, power) {
    dirW = dirW.clone(); atW = atW.clone();
    const m = B.mesh; m.updateWorldMatrix(true, false);
    const impL = m.worldToLocal(atW.clone());
    const big = B.vol > 1;
    let n = Math.min(big ? 12 : 8, Math.max(3, Math.round(3 + Math.cbrt(B.vol / 0.02) * 1.5 + power * 0.3)));
    // под нагрузкой (много обломков) дробим скромнее, на пределе — мелочь просто рассыпается искрами
    if (this.shards > MAX_SHARDS) n = Math.min(n, 3);
    if (this.shards > MAX_SHARDS * 1.6 && !B.original) { this.chips(B, atW, dirW.clone().negate(), 10, B.M.chip); this.destroy(B, atW); return; }
    const capCol = new THREE.Color(B.M.inner);
    let pieces = [{ pos: B.pos, col: B.col, planes: B.planes }];
    let guard = 0;
    while (pieces.length < n && guard++ < n * 4) {
      pieces.sort((a, b) => volOf(bbox(b.pos)) - volOf(bbox(a.pos)));
      const P0 = pieces[0], bb = bbox(P0.pos);
      const size = Math.max(...bb.s);
      const pt = new THREE.Vector3(...bb.c).lerp(impL, 0.35).add(tmp.set(Math.random() - 0.5, Math.random() - 0.5, Math.random() - 0.5).multiplyScalar(size * 0.35));
      // у высоких объектов режем чаще поперёк
      const nL = new THREE.Vector3(Math.random() - 0.5, (Math.random() - 0.5) * (bb.s[1] > size * 0.9 ? 3 : 1), Math.random() - 0.5).normalize();
      const c = nL.dot(pt);
      const [f, b] = splitTris(P0.pos, P0.col, nL, c, capCol);
      if (!f || !b) continue;
      f.planes = [...P0.planes, { n: nL, c, s: 1 }]; b.planes = [...P0.planes, { n: nL.clone(), c, s: -1 }];
      pieces.splice(0, 1, f, b);
    }
    if (pieces.length < 2) { this.destroy(B, atW); return; }
    this.burst(B, pieces, atW, dirW, power, null);
  }

  // превращаем куски в обломки
  burst(B, pieces, atW, dirW, power, sliceN) {
    const g = this.game, m = B.mesh;
    m.updateWorldMatrix(true, false);
    const wq = m.getWorldQuaternion(new THREE.Quaternion());
    const marks = B.marks.slice();
    this.destroy(B, atW);
    const made = [];
    for (const P of pieces) {
      const bb = bbox(P.pos), vol = volOf(bb);
      const pos = new Float32Array(P.pos.length), col = new Float32Array(P.col);
      for (let i = 0; i < pos.length; i += 3) { pos[i] = P.pos[i] - bb.c[0]; pos[i + 1] = P.pos[i + 1] - bb.c[1]; pos[i + 2] = P.pos[i + 2] - bb.c[2]; }
      const geo = new THREE.BufferGeometry();
      geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
      geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
      geo.computeVertexNormals(); geo.computeBoundingSphere();
      const outline = vol > 0.004 && this.shards < MAX_SHARDS * 0.6;
      const mesh = outline ? partMesh(geo, outlineFor(geo), shardMat(B.mat), Math.min(0.012, Math.cbrt(vol) * 0.05)) : new THREE.Mesh(geo, shardMat(B.mat));
      const lc = new THREE.Vector3(...bb.c);
      mesh.position.copy(m.localToWorld(lc.clone()));
      mesh.quaternion.copy(wq);
      g.scene.add(mesh);
      // скорость: от точки удара + вдоль удара; при разрезе половинки расходятся
      const away = mesh.position.clone().sub(atW); if (away.lengthSq() < 1e-4) away.set(0, 1, 0); away.normalize();
      const k = Math.min(1, 0.4 / Math.cbrt(vol + 1e-3) * 0.3 + 0.3);
      const v = sliceN
        ? dirW.clone().multiplyScalar(power * 0.5).addScaledVector(sliceN, (P.planes[P.planes.length - 1].s > 0 ? 1 : -1) * (1 + power * 0.4))
        : away.multiplyScalar((1.5 + power * 0.8) * (0.6 + k)).addScaledVector(dirW, power * 0.5);
      v.y += sliceN ? 0.6 : 1 + Math.random() * 1.5;
      const ext = Math.max(...bb.s) / 2, minExt = Math.max(0.03, Math.min(...bb.s) / 2);
      const mass = Math.max(0.2, Math.min(8, vol * B.M.dens / 100));
      const life = B.world && vol > 0.6 ? Infinity : 18 + Math.random() * 8;
      const d = new Debris(g.gore, mesh, { kind: 'shard', radius: Math.min(0.6, ext), mass, dmg: 6 + mass * 2, life, groundY: minExt, vel: v, label: '' });
      d.ang.set(Math.random() - 0.5, Math.random() - 0.5, Math.random() - 0.5).multiplyScalar(sliceN ? 2 : 4 + power);
      d.wallR = 17;
      g.gore.add(d);
      this.shards++;
      d.onRemove = () => { this.shards--; };
      // кусок тоже можно рубить дальше
      let NB = null;
      if (vol > 0.0015 && B.depth < 4 && this.shards < MAX_SHARDS * 1.3) NB = this.add(mesh, { mat: B.mat, debris: d, data: { pos, col }, vol, depth: B.depth + 1, shard: true, planes: P.planes.map(q => ({ n: q.n, c: q.c - q.n.dot(lc), s: q.s })), hp: Math.max(6, B.maxHp * Math.pow(vol / B.vol, 0.66)) });
      if (NB) NB.immune = this.now + 0.4;
      made.push({ P, mesh, NB, lc });
    }
    // следы режутся вместе с объектом и остаются на своих обломках
    for (const mk of marks) {
      const gp = mk.geometry.attributes.position, uv = mk.geometry.attributes.uv;
      const pos = [], col = [];
      for (let i = 0; i < gp.count; i++) { pos.push(gp.getX(i) + mk.position.x, gp.getY(i) + mk.position.y, gp.getZ(i) + mk.position.z); col.push(uv.getX(i), uv.getY(i), 0); }
      for (const it of made) {
        if (!it.NB || this.markCount > 260) continue;
        let cur = { pos, col };
        for (const q of it.P.planes.slice(B.planes.length)) {
          const [f, b] = splitTris(cur.pos, cur.col, q.n, q.c, null, true);
          cur = q.s > 0 ? f : b; if (!cur) break;
        }
        if (!cur) continue;
        const P2 = new Float32Array(cur.pos.length), U = new Float32Array(cur.pos.length / 3 * 2);
        for (let i = 0, j = 0; i < cur.pos.length; i += 3, j += 2) { P2[i] = cur.pos[i] - it.lc.x; P2[i + 1] = cur.pos[i + 1] - it.lc.y; P2[i + 2] = cur.pos[i + 2] - it.lc.z; U[j] = cur.col[i]; U[j + 1] = cur.col[i + 1]; }
        const geo = new THREE.BufferGeometry();
        geo.setAttribute('position', new THREE.BufferAttribute(P2, 3)); geo.setAttribute('uv', new THREE.BufferAttribute(U, 2));
        this.attachMark(it.NB, it.mesh, geo, mk.userData.kind || 'slash');
      }
      mk.geometry.dispose();
    }
    // чем больше объект — тем сильнее
    const big = B.vol > 0.5;
    g.fx.particles.burst(atW, big ? 40 : 18, B.M.chip, big ? 5 : 3.5, 0.12, 0.7, { grav: 8 });
    if (B.M.glow) g.fx.particles.burst(atW, 24, PURPLE, 5, 0.12, 0.6, { star: true });
    g.sfx.smash?.(B.M.snd, Math.min(1, B.vol * 2 + 0.3));
    if (big) g.shake?.(0.15);
    // старые обломки уходят
    if (this.shards > MAX_SHARDS) {
      let over = this.shards - MAX_SHARDS;
      for (const d of g.gore.list) { if (over <= 0) break; if (d.kind === 'shard' && !d.held && d.life !== Infinity && d.life > 1) { d.life = 0.8; over--; } }
    }
  }

  // убрать исходный объект
  destroy(B, atW) {
    this.remove(B);
    for (const mk of B.marks) { mk.parent && mk.parent.remove(mk); this.markCount--; }
    B.marks.length = 0;
    if (B.debris) { this.game.gore.remove(B.debris); }
    else { B.mesh.visible = false; B.broken = true; this.broken = this.broken || []; this.broken.push(B); }
    B.onBreak && B.onBreak(B);
    for (const F of B.falls) this.drop(F);
  }
  // статичный объект падает (например, капитель колонны без опоры)
  drop(F) {
    if (!F.mesh.visible) return;
    const B = this.list.find(x => x.mesh === F.mesh) || { mesh: F.mesh, stub: true };
    this.remove(B);
    const g = this.game, src = F.mesh;
    src.updateWorldMatrix(true, false);
    const mesh = src.clone(); mesh.position.setFromMatrixPosition(src.matrixWorld); mesh.quaternion.copy(src.getWorldQuaternion(new THREE.Quaternion()));
    src.visible = false; this.broken = this.broken || []; this.broken.push(B);
    g.scene.add(mesh);
    const d = new Debris(g.gore, mesh, { kind: 'shard', radius: 0.8, mass: 8, dmg: 30, life: Infinity, groundY: F.groundY ?? 0.2 });
    d.ang.set(Math.random() - 0.5, 0, Math.random() - 0.5).multiplyScalar(2); d.wallR = 17; d.thrown = true; d.vel.set(0, -1, 0);
    g.gore.add(d); this.shards++; d.onRemove = () => { this.shards--; };
    this.add(mesh, { mat: F.mat || 'stone', debris: d, shard: true });
  }

  update(dt) {
    this.now += dt;
    for (let i = this.list.length - 1; i >= 0; i--) {
      const B = this.list[i];
      if (B.debris && B.debris.dead) { this.list.splice(i, 1); continue; }
      for (const [k, v] of B.cd) { if (v - dt <= 0) B.cd.delete(k); else B.cd.set(k, v - dt); }
      // брошенный обломок/предмет бьёт по другим объектам
      const d = B.debris;
      if (d && d.thrown && !d.held && d.vel.lengthSq() > 25) {
        const c = d.center(tmp);
        for (const O of this.list) {
          if (O === B || !this.alive(O) || (O.cd.get('thr') || 0) > 0) continue;
          if (this.worldCenter(O, tmp2).distanceTo(c) < O.r * 0.8 + d.radius) {
            O.cd.set('thr', 0.4); B.cd.set('thr', 0.4);
            this.impact(O, c.clone(), d.vel.clone(), d.mass);
            if (this.alive(B)) this.impact(B, c.clone(), d.vel.clone().multiplyScalar(0.6), d.mass);
            d.vel.multiplyScalar(0.5);
            break;
          }
        }
      }
    }
  }

  // при новой игре всё восстанавливается
  reset() {
    for (const B of this.broken || []) { B.mesh.visible = true; if (B.stub) continue; B.hp = B.maxHp; B.broken = false; if (!this.list.includes(B)) this.list.push(B); }
    this.broken = [];
    this.list = this.list.filter(B => !(B.debris && B.debris.dead));
    for (const B of this.list) {
      for (const mk of B.marks) mk.parent && mk.parent.remove(mk);
      B.marks.length = 0; B.hp = B.maxHp;
      if (B.onReset) B.onReset(B);
    }
    this.markCount = 0;
    for (const k in this.floor) { this.floor[k].m.count = 0; this.floor[k].next = 0; }
  }
}

// расстояние от точки до плиты сетки
const _bl = new THREE.Vector3();
function boxDist(it, p) {
  _bl.subVectors(p, it.c).applyQuaternion(it.qi);
  return Math.hypot(Math.max(0, Math.abs(_bl.x) - it.half.x), Math.max(0, Math.abs(_bl.y) - it.half.y), Math.max(0, Math.abs(_bl.z) - it.half.z));
}
const _sb = new WeakMap();
function smoothBox(geo) { if (!_sb.has(geo)) _sb.set(geo, outlineFor(geo)); return _sb.get(geo); }
const _om = {};
function outlineMat0(w) {
  if (_om[w]) return _om[w];
  return (_om[w] = new THREE.ShaderMaterial({
    uniforms: { w: { value: w }, c: { value: new THREE.Color(0x14081c) } },
    vertexShader: 'uniform float w; void main(){ vec3 p = position + normalize(normal) * w; gl_Position = projectionMatrix * modelViewMatrix * vec4(p, 1.0); }',
    fragmentShader: 'uniform vec3 c; void main(){ gl_FragColor = vec4(c, 1.0); }', side: THREE.BackSide }));
}
const _oi = {};
function outlineInst(w) {
  if (_oi[w]) return _oi[w];
  return (_oi[w] = new THREE.ShaderMaterial({
    uniforms: { w: { value: w }, c: { value: new THREE.Color(0x14081c) } },
    vertexShader: 'uniform float w; void main(){ vec3 p = position + normalize(normal) * w; gl_Position = projectionMatrix * modelViewMatrix * instanceMatrix * vec4(p, 1.0); }',
    fragmentShader: 'uniform vec3 c; void main(){ gl_FragColor = vec4(c, 1.0); }', side: THREE.BackSide }));
}

function segPoint(a, b, p) {
  const ab = tmp.subVectors(b, a), t = THREE.MathUtils.clamp(tmp2.subVectors(p, a).dot(ab) / Math.max(1e-6, ab.lengthSq()), 0, 1);
  const q = a.clone().addScaledVector(ab, t);
  return { dist: q.distanceTo(p), p: q };
}
