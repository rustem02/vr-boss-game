// Фиолетовая магия, приёмы оружия и способности Повелителя.
import * as THREE from 'three';
import { outside, keepIn } from './world.js';
import { explosion, Beam, beamLength, runeCircle, chargeOrb, animateOrb, energyMat } from './vfx.js';
const tailGeo = new THREE.ConeGeometry(1, 1, 10, 1, true); tailGeo.translate(0, -0.5, 0); tailGeo.rotateX(-Math.PI / 2);
import { PURPLE, PURPLE_HOT, mesh, toon } from './toon.js';
import { buildWeaponMesh, WEAPONS } from './weapons.js';

export const SPELLS = [
  { id: 'orb', name: 'Сфера Бездны', cost: 14, charge: 0.7, finger: 'needle', desc: 'взрывающийся снаряд' },
  { id: 'bolt', name: 'Фиолетовая молния', cost: 18, charge: 0.8, finger: 'zap', desc: 'бьёт цепочкой' },
  { id: 'shards', name: 'Аметистовые осколки', cost: 16, charge: 0.7, finger: 'needle', desc: 'веер режущих кристаллов' },
  { id: 'scythe', name: 'Серп Луны', cost: 22, charge: 0.9, finger: 'laser', desc: 'летящий серп отсекает части тела' },
  { id: 'spikes', name: 'Шипы Бездны', cost: 24, charge: 1.0, finger: 'laser', desc: 'кристаллы из-под земли' },
  { id: 'chains', name: 'Цепи Бездны', cost: 20, charge: 0.8, finger: 'hook', desc: 'притягивают врагов к тебе' },
  { id: 'hole', name: 'Чёрная дыра', cost: 42, charge: 1.3, finger: 'zap', desc: 'затягивает врагов' },
];
// Магия указательного пальца: работает, пока держишь хват с вытянутым пальцем.
export const FINGER = {
  needle: { name: 'Иглы Бездны', perSec: 18 },
  zap: { name: 'Разряд', perSec: 16 },
  laser: { name: 'Перст Смерти', perSec: 24 },
  hook: { name: 'Крюк-цепь', perSec: 0 },
};
// Мощная магия двумя руками: соедини заряженные ладони, затем отпусти.
export const BIG = {
  meteor: { name: 'Звездопад', hint: 'руки вверх' },
  nova: { name: 'Сверхновая', hint: 'руки вниз' },
  beam: { name: 'Луч Бездны', hint: 'руки вперёд' },
};

export const SKILLS = {
  sword: 'Разрез Бездны', axe: 'Секира-бумеранг', hammer: 'Сокрушение земли', daggers: 'Веер кинжалов', spear: 'Пронзающий бросок',
  scythe: 'Жатва', mace: 'Сокрушение земли', katana: 'Лунный разрез', halberd: 'Пронзающий бросок',
};

const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3(), tmp3 = new THREE.Vector3();
const UP = new THREE.Vector3(0, 1, 0);
const shardGeo = new THREE.OctahedronGeometry(0.07, 0); shardGeo.scale(0.6, 2.2, 0.6);
const shardMat = new THREE.MeshBasicMaterial({ color: 0xe8c0ff });
const hookGeo = new THREE.ConeGeometry(0.07, 0.22, 4);
const hookMat = new THREE.MeshBasicMaterial({ color: 0xd8a0ff });
const linkGeo = new THREE.TorusGeometry(0.035, 0.011, 4, 8);
const linkMat = new THREE.MeshBasicMaterial({ color: 0xb070ff });
const orbGeo = new THREE.SphereGeometry(0.2, 14, 10);
const orbCore = new THREE.MeshBasicMaterial({ color: 0xf0d0ff });
const orbHalo = new THREE.MeshBasicMaterial({ color: PURPLE, transparent: true, opacity: 0.5, blending: THREE.AdditiveBlending, depthWrite: false });
const spikeGeo = new THREE.ConeGeometry(0.22, 1.6, 5); spikeGeo.translate(0, 0.8, 0);
const spikeMat = toon(0xb060ff, { emissive: 0x5010a0 });

// Снаряды игрока
export class PlayerShots {
  constructor(game) { this.game = game; this.list = []; }
  add(s) { s.hitSet = new Set(); s.t = 0; this.game.scene.add(s.mesh); this.list.push(s); return s; }
  update(dt) {
    const g = this.game;
    for (let i = this.list.length - 1; i >= 0; i--) {
      const s = this.list[i];
      s.t += dt;
      if (s.update) s.update(s, dt);
      else s.mesh.position.addScaledVector(s.vel, dt);
      const pos = s.mesh.position;
      let end = s.t > s.life;
      for (const e of g.targets()) {
        if (e.dead || s.hitSet.has(e)) continue;
        if (e.center(tmp).distanceTo(pos) < s.radius + e.radius + 0.1) {
          s.hitSet.add(e);
          if (s.onHit) { s.onHit(s, e); end = true; break; }
          if (s.explode) { end = true; break; }
          let cut = null;
          if (s.cutter && s.vel) { const side = tmp2.crossVectors(s.vel, UP).normalize().multiplyScalar(0.5); cut = { a: pos.clone().add(side), b: pos.clone().sub(side) }; }
          g.hitEnemy(e, s.dmg, tmp2.copy(s.vel ?? tmp2.set(0, 0, 1)), s.force ?? 3, { src: s.kind, cut, at: pos.clone() });
          if (!s.pierce) { end = true; break; }
        }
      }
      if (!end && g.destruct) { const B = g.destruct.hitSphere(pos, s.radius); if (B) { g.destruct.projectile(B, s, pos); if (!s.pierce || s.explode) end = true; } }
      if (!end && pos.y < 0.05 && s.groundHit) end = true;
      if (!end && s.t > 0.05 && outside(pos)) end = true;
      if (end) {
        if (s.explode) s.explode(s);
        g.scene.remove(s.mesh);
        s.onEnd && s.onEnd(s);
        this.list.splice(i, 1);
      }
    }
  }
  clear() { for (const s of this.list) { this.game.scene.remove(s.mesh); s.onEnd && s.onEnd(s); } this.list.length = 0; }
}

export function aoe(game, center, radius, dmg, force = 4, opts = {}) {
  const CRATER = { meteor: 1.1, slam: 1.3, spikes: 0.7, nova: 2.6 };
  if (game.destruct) game.destruct.blast(center, radius, dmg, { src: opts.src, force, falloff: !!opts.falloff, crater: CRATER[opts.src] });
  for (const e of game.targets()) {
    if (e.dead) continue;
    const c = e.center(tmp);
    const d = Math.hypot(c.x - center.x, c.z - center.z);
    if (d < radius + e.radius && Math.abs(c.y - center.y) < radius + 1) {
      tmp2.set(c.x - center.x, 0, c.z - center.z);
      if (tmp2.lengthSq() < 1e-4) tmp2.set(0, 0, 1);
      game.hitEnemy(e, dmg * (opts.falloff ? 1 - 0.5 * d / radius : 1), tmp2, force, { src: opts.src || 'aoe', lift: opts.lift, stun: opts.stun, quiet: true });
    }
  }
}

export function groundPoint(origin, dir, max = 16) {
  if (dir.y < -0.05) {
    const t = -origin.y / dir.y;
    if (t < max) return origin.clone().addScaledVector(dir, t).setY(0);
  }
  const flat = tmp.set(dir.x, 0, dir.z).normalize();
  return origin.clone().addScaledVector(flat, 8).setY(0);
}

// ================= Заклинания =================
export function castSpell(game, id, origin, dir, power = 1) {
  const fx = game.fx, P = fx.particles, mult = game.player.dmgMult * power, sz = Math.sqrt(power);
  game.sfx.magic();
  P.burst(origin, 14, PURPLE_HOT, 2, 0.12, 0.4, { star: true });
  if (id === 'orb') {
    const m = new THREE.Mesh(orbGeo, orbCore); m.scale.setScalar(sz);
    const halo = new THREE.Mesh(orbGeo, orbHalo); halo.scale.setScalar(1.8); m.add(halo);
    m.position.copy(origin);
    game.shots.add({ kind: 'orb', mesh: m, vel: dir.clone().multiplyScalar(13), life: 2.5, radius: 0.25, dmg: 0, groundHit: true,
      update(s, dt) { s.mesh.position.addScaledVector(s.vel, dt); halo.scale.setScalar(1.6 + Math.sin(s.t * 30) * 0.3); P.spawn(s.mesh.position, tmp.set((Math.random() - .5), (Math.random() - .5), (Math.random() - .5)), PURPLE, 0.3, 0.4); },
      explode(s) {
        const c = s.mesh.position.clone(); c.y = Math.max(c.y, 0.3);
        explosion(fx, c, 1.6 * sz, { sparks: 45, height: 3 });
        aoe(game, c, 2.2 * sz, 40 * mult, 5, { src: 'orb', falloff: true, lift: 3 });
        game.sfx.boom();
      } });
  } else if (id === 'bolt') {
    // цепная молния
    const targets = game.targets().filter(e => !e.dead);
    let first = null, best = 0.8;
    for (const e of targets) {
      const v = e.center(tmp).sub(origin); const d = v.length(); v.normalize();
      const score = v.dot(dir) - d * 0.008;
      if (d < 25 && score > best) { best = score; first = e; }
    }
    const pts = [origin.clone()];
    if (!first) { pts.push(origin.clone().addScaledVector(dir, 8)); fx.bolt(pts, 0xc080ff, 0.04); game.sfx.zap(); return; }
    const hit = new Set();
    let cur = first;
    for (let j = 0; j < 5 && cur; j++) {
      hit.add(cur); pts.push(cur.center());
      game.hitEnemy(cur, 30 * mult, tmp2.copy(cur.center()).sub(pts[pts.length - 2]), 2, { src: 'bolt', stun: 0.8 });
      P.burst(cur.center(), 16, 0xe0b0ff, 3, 0.15, 0.4, { star: true });
      let nx = null, nd = 6;
      for (const e of targets) { if (hit.has(e) || e.dead) continue; const d = e.center(tmp).distanceTo(cur.center(tmp2)); if (d < nd) { nd = d; nx = e; } }
      cur = nx;
    }
    fx.bolt(pts, 0xc080ff, 0.05, 0.3);
    fx.screenFlash(0xc080ff, 0.12, 4);
    game.sfx.zap();
  } else if (id === 'spikes') {
    const gp = groundPoint(origin, dir);
    fx.ring(gp, PURPLE, 2.2, 0.35);
    game.later(0.28, () => {
      const grp = new THREE.Group(); grp.position.copy(gp);
      const n = 9;
      for (let i = 0; i < n; i++) {
        const sp = mesh(spikeGeo, spikeMat, 0.02);
        const a = i / n * Math.PI * 2, r = i === 0 ? 0 : (0.6 + Math.random() * 1.1) * sz;
        sp.position.set(Math.cos(a) * r, 0, Math.sin(a) * r);
        sp.rotation.set((Math.random() - 0.5) * 0.6, Math.random() * 3, (Math.random() - 0.5) * 0.6);
        sp.userData.s = 0.6 + Math.random() * 0.8;
        grp.add(sp);
      }
      fx.add(grp, 1.3, (it, k) => {
        for (const sp of grp.children) { const s = sp.userData.s * (k < 0.12 ? k / 0.12 : k > 0.75 ? (1 - k) / 0.25 : 1); sp.scale.set(s, s, s); }
      });
      P.burst(gp.clone().setY(0.3), 40, PURPLE, 5, 0.25, 0.6, { star: true, up: 1.5 });
      aoe(game, gp, 2.0 * sz, 50 * mult, 1.5, { src: 'spikes', lift: 7, stun: 1 });
      game.sfx.boom();
    });
  } else if (id === 'shards') {
    // веер аметистовых осколков: режут то, через что пролетают
    const n = Math.round(5 + 4 * power), side = new THREE.Vector3().crossVectors(dir, UP).normalize();
    for (let i = 0; i < n; i++) {
      const d = dir.clone().applyAxisAngle(UP, (i / (n - 1) - 0.5) * 0.5).addScaledVector(side, 0).add(tmp.set(0, (Math.random() - 0.5) * 0.12, 0)).normalize();
      const m = new THREE.Mesh(shardGeo, shardMat);
      m.position.copy(origin);
      m.quaternion.setFromUnitVectors(UP, d);
      game.shots.add({ kind: 'shard', mesh: m, vel: d.multiplyScalar(22), life: 0.9, radius: 0.12, dmg: 15 * mult, force: 2, cutter: true, groundHit: true,
        update(s, dt) { s.mesh.position.addScaledVector(s.vel, dt); if (Math.random() < 0.4) P.spawn(s.mesh.position, tmp2.set(0, 0, 0), PURPLE_HOT, 0.08, 0.2, { star: true }); } });
    }
    game.sfx.zap();
  } else if (id === 'scythe') {
    // Серп Луны: горизонтальный полумесяц, пролетает насквозь и отсекает части тела
    const flat = tmp.set(dir.x, Math.max(-0.15, Math.min(0.15, dir.y)), dir.z).normalize().clone();
    const geo = new THREE.TorusGeometry(0.85 * sz, 0.05, 4, 24, Math.PI * 0.9);
    const mat = new THREE.MeshBasicMaterial({ color: 0xe0b0ff, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide });
    const m = new THREE.Mesh(geo, mat);
    const glow = new THREE.Mesh(new THREE.TorusGeometry(0.85 * sz, 0.14, 4, 24, Math.PI * 0.9), new THREE.MeshBasicMaterial({ color: PURPLE, transparent: true, opacity: 0.45, blending: THREE.AdditiveBlending, depthWrite: false }));
    m.add(glow);
    m.position.copy(origin); m.position.y = Math.max(0.5, origin.y);
    // плоскость серпа горизонтальна, выпуклость вперёд
    { const X = flat.clone().setY(0).normalize().applyAxisAngle(UP, -Math.PI * 0.45), Y = new THREE.Vector3().crossVectors(UP, X); m.quaternion.setFromRotationMatrix(new THREE.Matrix4().makeBasis(X, Y, UP)); }
    game.shots.add({ kind: 'scythe', mesh: m, vel: flat.clone().multiplyScalar(15), life: 1.1, radius: 0.75 * sz, dmg: 36 * mult, pierce: true, force: 4, cutter: true,
      update(s, dt) { s.mesh.position.addScaledVector(s.vel, dt); mat.opacity = 1 - Math.max(0, s.t - 0.8) * 3; for (let i = 0; i < 2; i++) P.spawn(s.mesh.position.clone().add(tmp2.set((Math.random() - 0.5) * 1.4, 0, (Math.random() - 0.5) * 1.4)), tmp2.set(0, 0, 0), PURPLE, 0.15, 0.3, { star: true }); },
      onEnd() { geo.dispose(); glow.geometry.dispose(); mat.dispose(); glow.material.dispose(); } });
    game.sfx.swing(true);
  } else if (id === 'chains') {
    // Цепи Бездны: три цепи веером, каждая притягивает первого, в кого попала
    const n = power > 1.2 ? 5 : 3;
    for (let i = 0; i < n; i++) {
      const d = dir.clone().applyAxisAngle(UP, (i / (n - 1) - 0.5) * 0.45).normalize();
      const m = new THREE.Mesh(hookGeo, hookMat); m.position.copy(origin);
      m.quaternion.setFromUnitVectors(UP, d);
      const from = origin.clone();
      game.shots.add({ kind: 'chain', mesh: m, vel: d.multiplyScalar(24), life: 0.6, radius: 0.3, dmg: 0, force: 0,
        update(s, dt) { s.mesh.position.addScaledVector(s.vel, dt); chainLinks(game, from, s.mesh.position, 0.02); },
        explode(s) {},
        onHit(s, e) { yank(game, e, 10 * mult); } });
    }
    game.sfx.whoosh && game.sfx.whoosh();
  } else if (id === 'hole') {
    const gp = groundPoint(origin, dir); gp.y = 0.9;
    const grp = new THREE.Group(); grp.position.copy(gp);
    const core = new THREE.Mesh(new THREE.SphereGeometry(0.45, 16, 12), new THREE.MeshBasicMaterial({ color: 0x000000 }));
    const rim = new THREE.Mesh(new THREE.SphereGeometry(0.55, 16, 12), new THREE.MeshBasicMaterial({ color: PURPLE, transparent: true, opacity: 0.6, blending: THREE.AdditiveBlending, side: THREE.BackSide, depthWrite: false }));
    const disk = new THREE.Mesh(new THREE.RingGeometry(0.6, 1.6, 32), new THREE.MeshBasicMaterial({ color: 0xa040ff, transparent: true, opacity: 0.7, blending: THREE.AdditiveBlending, side: THREE.DoubleSide, depthWrite: false }));
    disk.rotation.x = -Math.PI / 2 + 0.3;
    grp.add(core, rim, disk);
    let tick = 0;
    fx.add(grp, 4.2, (it, k, dt) => {
      dt = dt || 0.016;
      disk.rotation.z += dt * 4;
      const s = k < 0.1 ? k / 0.1 : k > 0.9 ? 1 + (k - 0.9) * 20 : 1;
      grp.scale.setScalar(k > 0.9 ? Math.max(0.01, 1 - (k - 0.9) * 10) : s);
      for (let i = 0; i < 3; i++) {
        const a = Math.random() * 6.28, r = 3 + Math.random() * 2;
        const p = tmp.set(gp.x + Math.cos(a) * r, 0.2 + Math.random() * 2, gp.z + Math.sin(a) * r);
        P.spawn(p, tmp2.copy(gp).sub(p).multiplyScalar(1.5), Math.random() < 0.3 ? 0xffffff : PURPLE, 0.2, 0.6, { drag: 0 });
      }
      tick += dt;
      for (const e of game.targets()) {
        if (e.dead) continue;
        const c = e.root.position;
        const dx = gp.x - c.x, dz = gp.z - c.z, d = Math.hypot(dx, dz);
        if (d < 7 && d > 0.3 && !e.isHero) { c.x += dx / d * dt * 3.2; c.z += dz / d * dt * 3.2; e.stun = Math.max(e.stun || 0, 0.2); }
      }
      if (tick > 0.5) { tick = 0; aoe(game, gp, 1.6, 10 * mult, 0.5, { src: 'hole', lift: 1.5, stun: 0.5 }); }
      if (k > 0.98 && !it.boomed) {
        it.boomed = true;
        explosion(fx, gp.clone().setY(0.6), 3, { sparks: 70, height: 7, life: 0.7 });
        fx.screenFlash(0xa040ff, 0.25, 3);
        aoe(game, gp, 3.2, 60 * mult, 7, { src: 'hole', lift: 5 });
        game.sfx.boom();
      }
    }, () => { core.geometry.dispose(); rim.geometry.dispose(); disk.geometry.dispose(); });
  }
}

// ================= Приёмы оружия =================
export function weaponSkill(game, def, origin, dir, player, h = 'R') {
  const fx = game.fx, P = fx.particles, mult = player.dmgMult;
  const flat = tmp.set(dir.x, 0, dir.z).normalize().clone();
  game.sfx.swing(true);
  const id = def.skill || def.id;
  if (id === 'sword') {
    const geo = new THREE.TorusGeometry(1.1, 0.08, 6, 24, Math.PI);
    const m = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ color: 0xd090ff, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }));
    m.position.copy(origin).setY(0.7);
    m.lookAt(m.position.clone().add(flat));
    m.rotateZ(Math.PI / 2 + 0.3);
    game.shots.add({ kind: 'wave', mesh: m, vel: flat.clone().multiplyScalar(14), life: 1.0, radius: 1.0, dmg: 45 * mult, pierce: true, force: 4,
      update(s, dt) { s.mesh.position.addScaledVector(s.vel, dt); P.spawn(s.mesh.position, tmp2.set(0, 0, 0), PURPLE, 0.35, 0.3, { star: true }); s.mesh.material.opacity = 1 - s.t; },
      onEnd() { geo.dispose(); } });
    game.sfx.magic();
  } else if (id === 'axe') {
    const m = buildWeaponMesh(def);
    m.position.copy(origin);
    player.hideWeapon(h, 1.2);
    const out = flat.clone();
    game.shots.add({ kind: 'axe', mesh: m, vel: out.clone(), life: 1.25, radius: 0.6, dmg: 42 * mult, pierce: true, force: 5,
      update(s, dt) {
        const k = s.t / 1.25;
        const dist = Math.sin(k * Math.PI) * 9;
        const home = player.handPos(h);
        s.mesh.position.copy(home).addScaledVector(out, dist).setY(0.8 + Math.sin(k * Math.PI) * 0.4);
        s.mesh.rotation.set(0, Math.atan2(out.x, out.z), 0); s.mesh.rotateX(s.t * 25);
        s.vel.copy(out);
        if (k > 0.5 && s.hitSet.size) s.hitSet.clear();
        P.spawn(s.mesh.position, tmp2.set(0, 0, 0), PURPLE, 0.3, 0.3);
      },
      onEnd() { player.hideWeapon(h, 0); } });
  } else if (id === 'hammer') {
    const gp = origin.clone().addScaledVector(flat, 2.5).setY(0);
    game.later(0.15, () => {
      fx.ring(gp, PURPLE, 4.5, 0.6);
      fx.ring(gp, 0xffffff, 2.5, 0.3);
      P.burst(gp.clone().setY(0.2), 60, 0x8a7aa0, 6, 0.25, 0.8, { grav: 9, up: 1.5 });
      P.burst(gp.clone().setY(0.3), 40, PURPLE, 6, 0.25, 0.6, { star: true });
      aoe(game, gp, 3.6, 60 * mult, 4, { src: 'slam', lift: 6, stun: 1.2, falloff: true });
      fx.screenFlash(0xffffff, 0.15, 4);
      game.shake(0.3);
      game.sfx.boom();
    });
  } else if (id === 'daggers') {
    for (let i = -2; i <= 2; i++) {
      const d = flat.clone().applyAxisAngle(new THREE.Vector3(0, 1, 0), i * 0.14);
      const m = buildWeaponMesh(def);
      m.position.copy(origin);
      m.lookAt(m.position.clone().sub(d));
      m.material.emissive.set(0x6010c0);
      game.shots.add({ kind: 'dagger', mesh: m, vel: d.multiplyScalar(16), life: 1.0, radius: 0.25, dmg: 22 * mult, force: 2,
        update(s, dt) { s.mesh.position.addScaledVector(s.vel, dt); s.mesh.position.y += (0.55 - s.mesh.position.y) * Math.min(1, dt * 4); P.spawn(s.mesh.position, tmp2.set(0, 0, 0), PURPLE, 0.15, 0.25); } });
    }
  } else if (id === 'spear') {
    const m = buildWeaponMesh(def);
    m.position.copy(origin);
    m.lookAt(m.position.clone().sub(dir));
    player.hideWeapon(h, 0.6);
    const v = dir.clone().multiplyScalar(22); if (v.y < -4) v.y = -4;
    game.shots.add({ kind: 'spear', mesh: m, vel: v, life: 0.9, radius: 0.35, dmg: 55 * mult, pierce: true, force: 6,
      update(s, dt) { s.mesh.position.addScaledVector(s.vel, dt); if (s.mesh.position.y < 0.3) s.mesh.position.y = 0.3; for (let i = 0; i < 2; i++) P.spawn(s.mesh.position, tmp2.set((Math.random() - .5) * 2, (Math.random() - .5) * 2, (Math.random() - .5) * 2), i ? 0xffffff : PURPLE, 0.25, 0.35, { star: !!i }); } });
    fx.bolt([origin.clone(), origin.clone().addScaledVector(dir, 3)], 0xc080ff, 0.03, 0.15);
  }
}


// ================= Цепи и рывок к себе =================
function chainLinks(game, a, b, life) {
  const P = game.fx.particles, d = tmp3.subVectors(b, a), n = Math.min(24, Math.ceil(d.length() / 0.35));
  for (let i = 1; i < n; i++) P.spawn(tmp.copy(a).addScaledVector(d, i / n), tmp2.set(0, 0, 0), i % 2 ? 0xb070ff : 0x6030a0, 0.07, life + 0.03);
}
export function yank(game, e, dmg) {
  if (!e || e.dead) return;
  const P = game.player;
  if (e.isHero) { game.fx.text(e.headPos().add(tmp.set(0, 0.4, 0)), 'Цепь рассыпалась!', { color: '#ffe080', size: 0.2, life: 0.9 }); return; }
  game.hitEnemy(e, dmg, tmp.subVectors(game.bossCenter, e.center()).setY(0), 0, { src: 'chain', stun: 1.6, quiet: true });
  if (e.dead) return;
  const to = tmp.subVectors(game.bossCenter, e.center()); const dist = to.setY(0).length();
  e.vel.copy(to.normalize().multiplyScalar(Math.min(16, 4 + dist * 1.6))).add(tmp2.set(0, 3.5, 0));
  e.thrown = true; e.thrownSet = new Set(); e.stun = Math.max(e.stun || 0, 1.6);
  game.fx.bolt([game.bossCenter.clone(), e.center()], 0xb070ff, 0.025, 0.2);
  if (Math.random() < 0.5) game.fx.text(e.headPos(), ['Отпусти!', 'Нет!', 'Тянет!'][(Math.random() * 3) | 0], { bubble: true, size: 0.22, life: 0.9, follow: e.root, off: 1.1 });
  game.sfx.thud && game.sfx.thud(0.4);
}
function coneTarget(game, origin, dir, maxAng, range) {
  let best = null, bs = maxAng;
  for (const e of game.targets()) {
    if (e.dead) continue;
    const v = e.center(tmp).sub(origin); const d = v.length(); if (d > range) continue;
    const a = v.normalize().angleTo(dir) - Math.min(0.1, 0.4 / Math.max(1, d));
    if (a < bs) { bs = a; best = e; }
  }
  return best;
}
function segDist(a, b, p) {
  const ab = tmp2.subVectors(b, a), t = THREE.MathUtils.clamp(tmp3.subVectors(p, a).dot(ab) / Math.max(1e-6, ab.lengthSq()), 0, 1);
  return tmp3.copy(a).addScaledVector(ab, t).distanceTo(p);
}

// ================= Магия указательного пальца =================
// st — состояние руки ({ t, cd, beam }), вызывается каждый кадр, пока палец вытянут. Возвращает false, если не хватило маны.
const beamGeo = new THREE.CylinderGeometry(1, 1, 1, 8, 1, true); beamGeo.translate(0, 0.5, 0); beamGeo.rotateX(Math.PI / 2);
export function fingerTick(game, id, origin, dir, dt, st) {
  const P = game.player, fx = game.fx, Pa = fx.particles, mult = P.dmgMult;
  st.t = (st.t || 0) + dt; st.cd = (st.cd || 0) - dt;
  Pa.spawn(origin, tmp.set(0, 0.2, 0), PURPLE_HOT, 0.05, 0.15);
  if (id === 'needle') {
    if (st.cd > 0) return true;
    if (P.mana < 2.2) return false;
    P.mana -= 2.2; st.cd = 0.1;
    const d = dir.clone().add(tmp.set((Math.random() - 0.5) * 0.04, (Math.random() - 0.5) * 0.04, (Math.random() - 0.5) * 0.04)).normalize();
    const m = new THREE.Mesh(shardGeo, shardMat); m.scale.setScalar(0.6); m.position.copy(origin); m.quaternion.setFromUnitVectors(UP, d);
    game.shots.add({ kind: 'needle', mesh: m, vel: d.multiplyScalar(32), life: 0.7, radius: 0.08, dmg: 7 * mult, force: 1, groundHit: true });
    game.sfx.zap && Math.random() < 0.3 && game.sfx.zap();
  } else if (id === 'zap') {
    P.mana -= 16 * dt; if (P.mana <= 0) { P.mana = 0; return false; }
    if (st.cd > 0) return true;
    st.cd = 0.08;
    const e = coneTarget(game, origin, dir, 0.35, 12);
    const end = e ? e.center() : origin.clone().addScaledVector(dir, 4 + Math.random() * 2);
    fx.bolt([origin.clone(), end], 0xc890ff, 0.018, 0.09);
    if (e) { game.hitEnemy(e, 4.5 * mult, dir.clone(), 0.3, { src: 'bolt', stun: 0.35, quiet: true }); Pa.burst(end, 4, 0xe0b0ff, 2, 0.08, 0.2, { star: true }); }
    if (Math.random() < 0.25) game.sfx.zap();
  } else if (id === 'laser') {
    P.mana -= 24 * dt; if (P.mana <= 0) { P.mana = 0; if (st.beam) st.beam.visible = false; return false; }
    if (!st.beam) {
      st.beam = new THREE.Mesh(beamGeo, new THREE.MeshBasicMaterial({ color: 0xe8b8ff, transparent: true, opacity: 0.85, blending: THREE.AdditiveBlending, depthWrite: false }));
      const glow = new THREE.Mesh(beamGeo, new THREE.MeshBasicMaterial({ color: PURPLE, transparent: true, opacity: 0.35, blending: THREE.AdditiveBlending, depthWrite: false }));
      glow.scale.set(3, 3, 1); st.beam.add(glow); st.beam.frustumCulled = glow.frustumCulled = false;
      game.scene.add(st.beam);
    }
    let len = beamLength(origin, dir, 18);
    const end = origin.clone().addScaledVector(dir, len);
    const b = st.beam; b.visible = true; b.position.copy(origin); b.lookAt(end); b.scale.set(0.012, 0.012, len);
    b.material.opacity = 0.7 + Math.sin(st.t * 60) * 0.2;
    if (len < 17.9) { Pa.burst(end, 2, PURPLE_HOT, 2, 0.1, 0.25, { up: 1 }); }
    if (st.cd <= 0) {
      st.cd = 0.1;
      for (const e of game.targets()) {
        if (e.dead) continue;
        if (segDist(origin, end, e.center(tmp)) < e.radius + 0.12 || segDist(origin, end, e.headPos ? e.headPos() : e.center()) < 0.25) {
          game.hitEnemy(e, 6 * mult, dir.clone(), 0.2, { src: 'laser', quiet: true, cut: { a: origin.clone(), b: end.clone() } });
        }
      }
      if (game.gore) game.gore.cutCorpses(origin, end, tmp.crossVectors(dir, UP).setLength(2), 0.6);
      if (game.destruct) game.destruct.beam(origin, end, 9 * mult, 'laser');
    }
  } else if (id === 'hook') {
    if (st.cd > 0) return true;
    if (P.mana < 9) return false;
    st.cd = 0.75;
    const e = coneTarget(game, origin, dir, 0.3, 16);
    P.mana -= 9;
    const end = e ? e.center() : origin.clone().addScaledVector(dir, 10);
    for (let i = 0; i < 6; i++) chainLinks(game, origin, end, 0.25);
    if (e) yank(game, e, 8 * mult);
  }
  return true;
}
export function fingerStop(st) { if (st && st.beam) st.beam.visible = false; }

// ================= Мощная магия двумя руками =================
// getAim() возвращает { origin, dir } — для луча он обновляется каждый кадр (луч следует за руками).
export function castBig(game, kind, getAim, power = 1) {
  const fx = game.fx, P = fx.particles, mult = game.player.dmgMult * power;
  const { origin, dir } = getAim();
  game.sfx.boom(); game.sfx.magic();
  fx.screenFlash(0xa040ff, 0.25, 3);
  fx.text(game.bossHead.clone().addScaledVector(game.player.forwardFlat(), 2).setY(game.bossHead.y + 0.4), BIG[kind].name + '!', { color: '#ff90ff', size: 0.4, life: 1.3, font: 'bold 90px sans-serif' });
  if (kind === 'meteor') {
    const center = groundPoint(origin, tmp.set(dir.x, -0.35, dir.z).normalize(), 12);
    keepIn(center, 1.2, 16);
    const n = Math.round(12 + 6 * power);
    fx.ring(center, PURPLE, 4, 1.2);
    for (let i = 0; i < n; i++) {
      game.later(0.15 + i * 0.12, () => {
        const a = Math.random() * 6.28, r = Math.sqrt(Math.random()) * 3.8;
        const at = center.clone().add(tmp.set(Math.cos(a) * r, 0, Math.sin(a) * r));
        const m = chargeOrb(0.26);
        const halo = m.userData.outer;
        const tail = new THREE.Mesh(tailGeo, energyMat(PURPLE, 0xffffff, { rim: 0.9, speed: 5, side: THREE.DoubleSide }));
        tail.scale.set(0.22, 0.22, 3.2); m.add(tail);
        m.scale.setScalar(1.3);
        const from = at.clone().add(tmp.set(-2 + Math.random() * 4, 14, -2 + Math.random() * 4));
        fx.add(m, 0.55, (it, k) => {
          m.position.lerpVectors(from, at, k * k);
          // пробивает потолок: дыра и камни падают вниз
          if (!it.ceil && m.position.y < 12.4 && game.destruct) {
            it.ceil = true;
            if (i % 3 === 0) game.destruct.blast(m.position.clone().setY(12.1), 1.2, 60, { src: "meteor", force: 4 });
          }
          tail.lookAt(from); animateOrb(m, 1, game.time);
          P.spawn(m.position, tmp2.set(0, 2, 0), Math.random() < 0.5 ? PURPLE : PURPLE_HOT, 0.3, 0.4);
          if (k >= 1 && !it.done) {
            it.done = true;
            explosion(fx, at.clone().setY(0.4), 1.6, { sparks: 26, height: 4, life: 0.45 });
            aoe(game, at, 1.7, 34 * mult, 4, { src: 'meteor', lift: 5, stun: 0.8, falloff: true });
            game.sfx.boom(); game.shake(0.12);
          }
        }, () => { tail.material.dispose(); m.traverse(o => { if (o.geometry && o.geometry !== tailGeo) o.geometry.dispose(); if (o.material) o.material.dispose(); }); });
      });
    }
  } else if (kind === 'nova') {
    const c = game.bossPos.clone();
    for (let i = 0; i < 3; i++) game.later(i * 0.12, () => fx.ring(c, i === 1 ? 0xffffff : PURPLE, 9 - i * 2, 0.8, 0.1 + i * 0.3));
    explosion(fx, c.clone().setY(1), 8, { sparks: 120, height: 14, life: 0.8 });
    game.sfx.boom(true); game.sfx.play && game.sfx.play('DSGNImpt_ImpactCreepyReverb_OS_03', 1, 0.5, 0.1);
    // ударная руна под ногами
    const rc = runeCircle(1, 0xd090ff, 1); rc.rotation.x = -Math.PI / 2; rc.position.set(c.x, 0.06, c.z);
    fx.add(rc, 1.1, (it, k) => { rc.scale.setScalar(1 + k * 8); rc.rotation.z = k * 3; rc.material.opacity = 1 - k; }, () => rc.geometry.dispose());
    aoe(game, c, 8.5, 70 * mult, 9, { src: 'nova', lift: 6, stun: 2.2, falloff: true });
    fx.screenFlash(0xffffff, 0.35, 2.5);
    game.shake(0.5);
  } else if (kind === 'beam') {
    const B = new Beam(fx, power);
    let tick = 0, sparkT = 0;
    game.sfx.zap(); game.sfx.boom(true);
    const hum = game.sfx.loop ? game.sfx.loop('MACHMisc_MachineHum_LOOP_01', 0.7, 0.55) : null;
    const drone = game.sfx.loop ? game.sfx.loop('DSGNDron_DroneCreepy_OS_01', 0.5, 1.4) : null;
    // старт: ударная волна от ладоней
    { const a0 = getAim(); explosion(fx, a0.origin.clone().addScaledVector(a0.dir, 0.6), 0.5, { sparks: 30, pillar: false, sphere: false, star: false, flash: 0.35, life: 0.35 }); }
    const holder = new THREE.Object3D();
    fx.add(holder, 2.8, (it, k, dt) => {
      const a = getAim();
      a.origin.addScaledVector(a.dir, 0.35); // начинаем чуть впереди ладоней, чтобы луч не слепил
      const len = beamLength(a.origin, a.dir);
      const w = k < 0.06 ? k / 0.06 : k > 0.86 ? (1 - k) / 0.14 : 1;
      const end = B.set(a.origin, a.dir, len, w, game.time);
      if (hum) hum.set(0.7 * w, 0.5 + 0.1 * Math.sin(game.time * 9)); if (drone) drone.set(0.5 * w);
      // искры вдоль луча и фонтан в точке попадания
      for (let i = 0; i < 2; i++) P.spawn(a.origin.clone().addScaledVector(a.dir, Math.random() * len), tmp.set((Math.random() - 0.5) * 3, (Math.random() - 0.5) * 3, (Math.random() - 0.5) * 3), Math.random() < 0.5 ? PURPLE : 0xffffff, 0.16, 0.3, { star: true });
      sparkT += dt;
      if (sparkT > 0.03) {
        sparkT = 0;
        const back = tmp2.copy(a.dir).negate();
        for (let i = 0; i < 4; i++) P.spawn(end, tmp.set(Math.random() - 0.5, Math.random(), Math.random() - 0.5).multiplyScalar(6).addScaledVector(back, 3), Math.random() < 0.4 ? 0xffffff : 0xff90ff, 0.12, 0.5, { grav: 9 });
        if (Math.random() < 0.3) fx.ring(end, PURPLE, 1.2, 0.25, Math.max(0.05, end.y));
      }
      tick += dt;
      if (tick > 0.1) {
        tick = 0;
        for (const e of game.targets()) {
          if (e.dead) continue;
          if (segDist(a.origin, end, e.center(tmp)) < e.radius + 0.45) {
            game.hitEnemy(e, 11 * mult, a.dir.clone(), 2.5, { src: 'beam', quiet: true, stun: 0.5, cut: { a: a.origin.clone(), b: end.clone() } });
          }
        }
        if (game.gore) game.gore.cutCorpses(a.origin, end, tmp.copy(a.dir).setLength(4), 0.8);
        if (game.destruct) game.destruct.beam(a.origin, end, 40 * mult, 'beam');
        game.shake(0.05);
      }
    }, () => { B.dispose(); hum && hum.stop(); drone && drone.stop(); });
  }
}

// Хлопок ладонями: ударная волна вперёд
export function clapWave(game, origin, dir) {
  const fx = game.fx, P = fx.particles, mult = game.player.dmgMult;
  const flat = tmp.set(dir.x, 0, dir.z).normalize().clone();
  fx.ring(origin.clone().addScaledVector(flat, 1), 0xffffff, 3, 0.4, origin.y);
  for (let i = 0; i < 80; i++) {
    tmp2.set((Math.random() - 0.5), (Math.random() - 0.5) * 0.6, (Math.random() - 0.5)).multiplyScalar(1.4).add(flat).normalize().multiplyScalar(10 + Math.random() * 6);
    P.spawn(origin, tmp2, Math.random() < 0.5 ? 0xffffff : PURPLE_HOT, 0.14, 0.5, { drag: 2.5, star: Math.random() < 0.3 });
  }
  let n = 0;
  for (const e of game.targets()) {
    if (e.dead || e.held) continue;
    const v = e.center(tmp2).sub(origin); const d = v.length();
    if (d > 6.5 || v.setY(0).normalize().angleTo(flat) > 0.75) continue;
    if (e.isHero) { fx.text(e.headPos().add(tmp2.set(0, 0.4, 0)), 'Хм.', { color: '#ffe080', size: 0.2, life: 0.8 }); continue; }
    game.hitEnemy(e, 16 * mult, flat.clone(), 0, { src: 'clap', stun: 2, quiet: true });
    if (!e.dead) { e.vel.addScaledVector(flat, 13 - d).add(tmp2.set(0, 4, 0)); e.thrown = true; e.thrownSet = new Set(); }
    n++;
  }
  for (const p of game.projectiles.list) if (p.hostile && p.kind !== 'wave' && p.mesh.position.distanceTo(origin) < 6) game.projectiles.reflect(p, 'Хлоп!');
  if (game.destruct) game.destruct.blast(origin.clone().addScaledVector(flat, 2.5), 3, 16, { src: 'clap', force: 9, objMult: 0.8 });
  fx.text(game.bossHead.clone().addScaledVector(flat, 1.5), 'ХЛОП!', { color: '#ffffff', size: 0.35, life: 0.8 });
  game.sfx.boom(); game.shake(0.2);
  return n;
}

export { WEAPONS };
