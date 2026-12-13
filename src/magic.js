// Фиолетовая магия, приёмы оружия и способности Повелителя.
import * as THREE from 'three';
import { PURPLE, PURPLE_HOT, mesh, toon } from './toon.js';
import { buildWeaponMesh, WEAPONS } from './weapons.js';

export const SPELLS = [
  { id: 'orb', name: 'Сфера Бездны', cost: 14, desc: 'взрывающийся снаряд' },
  { id: 'bolt', name: 'Фиолетовая молния', cost: 18, desc: 'бьёт цепочкой' },
  { id: 'spikes', name: 'Шипы Бездны', cost: 24, desc: 'кристаллы из-под земли' },
  { id: 'hole', name: 'Чёрная дыра', cost: 42, desc: 'затягивает врагов' },
];

export const SKILLS = {
  sword: 'Разрез Бездны', axe: 'Секира-бумеранг', hammer: 'Сокрушение земли', daggers: 'Веер кинжалов', spear: 'Пронзающий бросок',
};

const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3();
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
          if (s.explode) { end = true; break; }
          g.hitEnemy(e, s.dmg, tmp2.copy(s.vel ?? tmp2.set(0, 0, 1)), s.force ?? 3, { src: s.kind });
          if (!s.pierce) { end = true; break; }
        }
      }
      if (!end && pos.y < 0.05 && s.groundHit) end = true;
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
export function castSpell(game, id, origin, dir) {
  const fx = game.fx, P = fx.particles, mult = game.player.dmgMult;
  game.sfx.magic();
  P.burst(origin, 14, PURPLE_HOT, 2, 0.12, 0.4, { star: true });
  if (id === 'orb') {
    const m = new THREE.Mesh(orbGeo, orbCore);
    const halo = new THREE.Mesh(orbGeo, orbHalo); halo.scale.setScalar(1.8); m.add(halo);
    m.position.copy(origin);
    game.shots.add({ kind: 'orb', mesh: m, vel: dir.clone().multiplyScalar(13), life: 2.5, radius: 0.25, dmg: 0, groundHit: true,
      update(s, dt) { s.mesh.position.addScaledVector(s.vel, dt); halo.scale.setScalar(1.6 + Math.sin(s.t * 30) * 0.3); P.spawn(s.mesh.position, tmp.set((Math.random() - .5), (Math.random() - .5), (Math.random() - .5)), PURPLE, 0.3, 0.4); },
      explode(s) {
        const c = s.mesh.position.clone(); c.y = Math.max(c.y, 0.3);
        fx.ring(c, PURPLE, 2.6, 0.45, 0.06);
        P.burst(c, 50, PURPLE, 6, 0.25, 0.6, { star: true });
        P.burst(c, 20, 0xffffff, 3, 0.15, 0.4);
        fx.impact(c, 'purple', 1.6);
        aoe(game, c, 2.2, 40 * mult, 5, { src: 'orb', falloff: true, lift: 3 });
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
        const a = i / n * Math.PI * 2, r = i === 0 ? 0 : 0.6 + Math.random() * 1.1;
        sp.position.set(Math.cos(a) * r, 0, Math.sin(a) * r);
        sp.rotation.set((Math.random() - 0.5) * 0.6, Math.random() * 3, (Math.random() - 0.5) * 0.6);
        sp.userData.s = 0.6 + Math.random() * 0.8;
        grp.add(sp);
      }
      fx.add(grp, 1.3, (it, k) => {
        for (const sp of grp.children) { const s = sp.userData.s * (k < 0.12 ? k / 0.12 : k > 0.75 ? (1 - k) / 0.25 : 1); sp.scale.set(s, s, s); }
      });
      P.burst(gp.clone().setY(0.3), 40, PURPLE, 5, 0.25, 0.6, { star: true, up: 1.5 });
      aoe(game, gp, 2.0, 50 * mult, 1.5, { src: 'spikes', lift: 7, stun: 1 });
      game.sfx.boom();
    });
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
        fx.ring(gp, PURPLE, 4, 0.6);
        P.burst(gp, 80, PURPLE, 8, 0.3, 0.8, { star: true });
        fx.screenFlash(0xa040ff, 0.25, 3);
        aoe(game, gp, 3.2, 60 * mult, 7, { src: 'hole', lift: 5 });
        game.sfx.boom();
      }
    }, () => { core.geometry.dispose(); rim.geometry.dispose(); disk.geometry.dispose(); });
  }
}

// ================= Приёмы оружия =================
export function weaponSkill(game, def, origin, dir, player) {
  const fx = game.fx, P = fx.particles, mult = player.dmgMult;
  const flat = tmp.set(dir.x, 0, dir.z).normalize().clone();
  game.sfx.swing(true);
  if (def.id === 'sword') {
    const geo = new THREE.TorusGeometry(1.1, 0.08, 6, 24, Math.PI);
    const m = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ color: 0xd090ff, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }));
    m.position.copy(origin).setY(0.7);
    m.lookAt(m.position.clone().add(flat));
    m.rotateZ(Math.PI / 2 + 0.3);
    game.shots.add({ kind: 'wave', mesh: m, vel: flat.clone().multiplyScalar(14), life: 1.0, radius: 1.0, dmg: 45 * mult, pierce: true, force: 4,
      update(s, dt) { s.mesh.position.addScaledVector(s.vel, dt); P.spawn(s.mesh.position, tmp2.set(0, 0, 0), PURPLE, 0.35, 0.3, { star: true }); s.mesh.material.opacity = 1 - s.t; },
      onEnd() { geo.dispose(); } });
    game.sfx.magic();
  } else if (def.id === 'axe') {
    const m = buildWeaponMesh(def);
    m.position.copy(origin);
    player.weaponHidden = 1.2;
    const out = flat.clone();
    game.shots.add({ kind: 'axe', mesh: m, vel: out.clone(), life: 1.25, radius: 0.6, dmg: 42 * mult, pierce: true, force: 5,
      update(s, dt) {
        const k = s.t / 1.25;
        const dist = Math.sin(k * Math.PI) * 9;
        const home = player.handPos();
        s.mesh.position.copy(home).addScaledVector(out, dist).setY(0.8 + Math.sin(k * Math.PI) * 0.4);
        s.mesh.rotation.set(0, Math.atan2(out.x, out.z), 0); s.mesh.rotateX(s.t * 25);
        s.vel.copy(out);
        if (k > 0.5 && s.hitSet.size) s.hitSet.clear();
        P.spawn(s.mesh.position, tmp2.set(0, 0, 0), PURPLE, 0.3, 0.3);
      },
      onEnd() { player.weaponHidden = 0; } });
  } else if (def.id === 'hammer') {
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
  } else if (def.id === 'daggers') {
    for (let i = -2; i <= 2; i++) {
      const d = flat.clone().applyAxisAngle(new THREE.Vector3(0, 1, 0), i * 0.14);
      const m = buildWeaponMesh(def);
      m.position.copy(origin);
      m.lookAt(m.position.clone().sub(d));
      m.material.emissive.set(0x6010c0);
      game.shots.add({ kind: 'dagger', mesh: m, vel: d.multiplyScalar(16), life: 1.0, radius: 0.25, dmg: 22 * mult, force: 2,
        update(s, dt) { s.mesh.position.addScaledVector(s.vel, dt); s.mesh.position.y += (0.55 - s.mesh.position.y) * Math.min(1, dt * 4); P.spawn(s.mesh.position, tmp2.set(0, 0, 0), PURPLE, 0.15, 0.25); } });
    }
  } else if (def.id === 'spear') {
    const m = buildWeaponMesh(def);
    m.position.copy(origin);
    m.lookAt(m.position.clone().sub(dir));
    player.weaponHidden = 0.6;
    const v = dir.clone().multiplyScalar(22); if (v.y < -4) v.y = -4;
    game.shots.add({ kind: 'spear', mesh: m, vel: v, life: 0.9, radius: 0.35, dmg: 55 * mult, pierce: true, force: 6,
      update(s, dt) { s.mesh.position.addScaledVector(s.vel, dt); if (s.mesh.position.y < 0.3) s.mesh.position.y = 0.3; for (let i = 0; i < 2; i++) P.spawn(s.mesh.position, tmp2.set((Math.random() - .5) * 2, (Math.random() - .5) * 2, (Math.random() - .5) * 2), i ? 0xffffff : PURPLE, 0.25, 0.35, { star: !!i }); } });
    fx.bolt([origin.clone(), origin.clone().addScaledVector(dir, 3)], 0xc080ff, 0.03, 0.15);
  }
}

export { WEAPONS };
