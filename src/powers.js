// Захват и бросок, телекинез (притянуть, удержать, отбросить) и толчок. Работают обеими руками.
import * as THREE from 'three';
import { ARENA_R } from './world.js';
import { PURPLE, PURPLE_HOT } from './toon.js';

const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3(), tmp3 = new THREE.Vector3(), tmpQ = new THREE.Quaternion();
const UP = new THREE.Vector3(0, 1, 0);

const REACH_VR = 0.5, REACH_DESK = 2.4;
const TK_RANGE = 24, TK_CONE = 0.3, TK_COST = 5, PUSH_COST = 15;

// Обёртка над тем, что держим: живой враг или обломок (кусок тела, труп, предмет).
function isEnemy(o) { return o && o.ch && o.takeHit; }

export class Powers {
  constructor(game) {
    this.game = game;
    this.hands = { R: this.newHand(), L: this.newHand() };
    this.pushCd = 0;
    // луч телекинеза
    const geo = new THREE.CylinderGeometry(0.012, 0.03, 1, 6, 1, true); geo.translate(0, 0.5, 0); geo.rotateX(Math.PI / 2);
    this.beams = { R: null, L: null };
    for (const h of ['R', 'L']) {
      const m = new THREE.Mesh(geo, new THREE.MeshBasicMaterial({ color: PURPLE_HOT, transparent: true, opacity: 0.55, blending: THREE.AdditiveBlending, depthWrite: false }));
      m.visible = false; m.frustumCulled = false; game.scene.add(m); this.beams[h] = m;
    }
  }
  newHand() { return { obj: null, tk: false, dist: 3, pos: new THREE.Vector3(), prev: null, vel: new THREE.Vector3(), hist: [] }; }

  reset() {
    for (const h of ['R', 'L']) { const H = this.hands[h]; if (H.obj) this.drop(H.obj); this.hands[h] = this.newHand(); this.beams[h].visible = false; }
  }
  holding(h) { return !!this.hands[h].obj; }

  // точка «ладони» для захвата
  anchor(h, v = new THREE.Vector3()) {
    const g = this.game, P = g.player;
    if (g.vr) return P.H[h].hold.localToWorld(v.set(h === 'R' ? -0.06 : 0.06, -0.04, -0.02));
    // мышь: держим перед камерой, справа или слева и чуть ниже
    const cam = g.camera; cam.getWorldPosition(v);
    const f = cam.getWorldDirection(new THREE.Vector3());
    const r = new THREE.Vector3().crossVectors(f, UP).normalize();
    const H = this.hands[h], d = H.obj && H.tk ? H.dist : 1.7;
    return v.addScaledVector(f, d).addScaledVector(r, h === 'R' ? 0.45 : -0.45).add(new THREE.Vector3(0, -0.35, 0));
  }

  candidates() {
    const g = this.game, out = [];
    for (const e of g.enemies) if (!e.dead && !e.held) out.push(e);
    if (g.gore) for (const d of g.gore.list) if (!d.held && d.life > 1.2) out.push(d);
    return out;
  }
  centerOf(o, v) { return o.center(v); }

  // ===== Захват =====
  // opts.probe: если рядом с ладонью есть что схватить — схватить ('grab'), иначе вернуть лучшую цель телекинеза { o, ang } без захвата
  // opts.take: взять эту цель телекинезом
  grab(h, opts = {}) {
    const g = this.game, P = g.player, H = this.hands[h];
    if (H.obj || P.disabled || !g.running || P.H[h].slot) return;
    if (opts.take) return this.tkTake(h, opts.take);
    const a = this.anchor(h, new THREE.Vector3());
    const reach = g.vr ? REACH_VR : REACH_DESK;
    let best = null, bd = reach;
    for (const o of this.candidates()) {
      const d = o.center(tmp).distanceTo(a) - (isEnemy(o) ? 0.2 : (o.radius || 0.1) * 0.5);
      if (d < bd) { bd = d; best = o; }
    }
    if (best) { this.take(h, best, false); return 'grab'; }
    const tb = this.tkTarget(h);
    if (opts.probe) return tb;
    if (tb) return this.tkTake(h, tb.o);
    this.heroCheck(h);
    return null;
  }
  // лучшая цель телекинеза вдоль луча руки: враги, существа, тела, части тел, предметы и обломки
  tkTarget(h) {
    const P = this.game.player;
    const { origin, dir } = P.aim(h);
    let tbest = null, ts = TK_CONE;
    for (const o of this.candidates()) {
      const c = o.center(tmp);
      const dist = tmp2.subVectors(c, origin).length();
      if (dist > TK_RANGE || dist < 0.3) continue;
      const ang = tmp2.normalize().angleTo(dir) - Math.min(0.08, 0.5 / dist);
      if (ang < ts) { ts = ang; tbest = o; }
    }
    return tbest ? { o: tbest, ang: ts } : null;
  }
  tkTake(h, o) {
    const g = this.game, P = g.player, H = this.hands[h];
    if (P.mana < 6) { g.hud.toast('Мало маны для телекинеза'); return null; }
    const { origin } = P.aim(h);
    this.take(h, o, true);
    H.dist = THREE.MathUtils.clamp(o.center(tmp).distanceTo(origin), 1.6, 12);
    H.pull = g.vr; // в VR цель сама летит к руке
    g.sfx.magic();
    return 'tk';
  }
  heroCheck(h) {
    const g = this.game, hero = g.hero; if (!hero || hero.dead) return;
    const { origin, dir } = g.player.aim(h);
    if (tmp.subVectors(hero.center(), origin).normalize().angleTo(dir) < 0.3) g.fx.text(hero.headPos().add(tmp.set(0, 0.4, 0)), 'Свет Героя отталкивает твою хватку!', { color: '#ffe080', size: 0.2, life: 1 });
  }
  take(h, o, tk) {
    const g = this.game, H = this.hands[h];
    H.obj = o; H.tk = tk; H.prev = null; H.hist.length = 0; H.vel.set(0, 0, 0);
    if (isEnemy(o)) { o.held = true; o.thrown = false; o.vel.set(0, 0, 0); o.attacking = -1; if (Math.random() < 0.6) g.fx.text(o.headPos(), ['Отпусти!', 'А-а-а!', 'Мама!', 'Нет-нет-нет!'][(Math.random() * 4) | 0], { bubble: true, size: 0.24, life: 1, follow: o.root, off: 1.1 }); }
    else o.setHeld(true);
    g.haptic(h, 0.7, 60);
    g.sfx.thud(0.3);
    if (!tk) g.gore && isEnemy(o) && g.gore.spray(o.center(tmp), UP, 4, 1, 1, 0.03);
  }
  // отпустить = бросить с текущей скоростью руки
  release(h) {
    const g = this.game, H = this.hands[h], o = H.obj;
    if (!o) return;
    H.obj = null; this.beams[h].visible = false;
    const v = H.vel.clone();
    if (g.vr) v.multiplyScalar(H.tk ? 3 : 1.5);
    else { // мышь: бросок вперёд туда, куда смотрит камера
      const f = g.camera.getWorldDirection(tmp);
      v.copy(f).multiplyScalar(H.tk ? 17 : 14).add(tmp2.set(0, 2.5, 0));
    }
    if (v.length() > 30) v.setLength(30);
    this.drop(o, v);
    if (v.length() > 5) { g.sfx.whoosh(); g.haptic(h, 0.5, 40); }
  }
  // откинуть цель телекинеза вдоль луча руки
  fling(h, dir, speed = 20) {
    const g = this.game, H = this.hands[h], o = H.obj; if (!o) return;
    H.obj = null; this.beams[h].visible = false;
    const v = dir.clone().multiplyScalar(speed).add(tmp.set(0, 2.5, 0));
    this.drop(o, v);
    if (isEnemy(o) && !o.dead) g.hitEnemy(o, 6 * g.player.dmgMult, dir, 0, { src: 'push', quiet: true });
    g.fx.particles.burst(o.center(tmp), 16, PURPLE_HOT, 4, 0.12, 0.4, { star: true });
    g.fx.text(o.center(tmp).add(tmp2.set(0, 0.6, 0)), 'Отброшен!', { color: '#e0b0ff', size: 0.18, life: 0.6 });
    g.sfx.force(); g.haptic(h, 1, 90);
  }
  drop(o, v = new THREE.Vector3()) {
    if (isEnemy(o)) {
      o.held = false;
      if (!o.dead) { o.vel.copy(v); o.thrown = v.length() > 4; o.thrownSet = new Set(); o.stun = Math.max(o.stun, 1.3); }
    } else o.release(v);
  }

  // ===== Толчок =====
  push(h = 'L') {
    const g = this.game, P = g.player;
    if (P.disabled || !g.running || this.pushCd > 0) return;
    if (P.mana < PUSH_COST) { g.hud.toast('Мало маны'); return; }
    P.mana -= PUSH_COST; this.pushCd = 1.1;
    const { origin, dir } = P.aim(h);
    const flat = dir.clone().setY(Math.max(-0.2, Math.min(0.3, dir.y))).normalize();
    let n = 0;
    for (const e of g.targets()) {
      if (e.dead || e.held) continue;
      const c = e.center(tmp); const d = tmp2.subVectors(c, origin); const dist = d.length();
      if (dist > 7.5 || d.normalize().angleTo(dir) > 0.8) continue;
      const k = 1 - dist / 8;
      if (e.isHero) { g.fx.text(e.headPos().add(tmp.set(0, 0.4, 0)), 'Не сдвинуть!', { color: '#ffe080', size: 0.22, life: 0.8 }); continue; }
      g.hitEnemy(e, 8 * P.dmgMult, flat, 0, { src: 'push', stun: 1.2, lift: 0, quiet: true });
      if (!e.dead) { e.vel.addScaledVector(flat, 9 + 6 * k).add(tmp.set(0, 3 + 2 * k, 0)); e.thrown = true; e.thrownSet = new Set(); }
      n++;
    }
    if (g.gore) for (const d of g.gore.list) {
      if (d.held) continue;
      const c = d.center(tmp); const dd = tmp2.subVectors(c, origin); const dist = dd.length();
      if (dist > 7.5 || dd.normalize().angleTo(dir) > 0.8) continue;
      d.vel.addScaledVector(flat, (10 + 6 * (1 - dist / 8)) / Math.sqrt(d.mass)).add(tmp.set(0, 3, 0)); d.thrown = true; d.hitSet.clear();
      d.ang.set((Math.random() - 0.5) * 10, (Math.random() - 0.5) * 10, (Math.random() - 0.5) * 10);
    }
    for (const p of g.projectiles.list) if (p.hostile && p.mesh.position.distanceTo(origin) < 7 && tmp.subVectors(p.mesh.position, origin).normalize().angleTo(dir) < 0.9) g.projectiles.reflect(p, 'Отброшено!');
    // эффект: фиолетовая волна
    for (let i = 0; i < 70; i++) {
      tmp.set((Math.random() - 0.5), (Math.random() - 0.5), (Math.random() - 0.5)).multiplyScalar(1.1).add(dir).normalize().multiplyScalar(8 + Math.random() * 6);
      g.fx.particles.spawn(origin.clone().addScaledVector(dir, 0.3), tmp, Math.random() < 0.5 ? PURPLE : PURPLE_HOT, 0.12 + Math.random() * 0.1, 0.45, { star: Math.random() < 0.3, drag: 2.5 });
    }
    g.fx.ring(origin.clone().addScaledVector(dir, 1.2), PURPLE, 2.2, 0.35);
    g.sfx.force(); g.shake(0.1); g.haptic(h, 1, 120);
    g.fx.text(g.bossHead.clone().addScaledVector(P.forwardFlat(), 1.6).add(tmp.set(0, -0.3, 0)), n ? 'Толчок!' : 'Толчок', { color: '#e0b0ff', size: 0.18, life: 0.5 });
  }

  // ===== Кадр =====
  update(dt, rdt) {
    const g = this.game, P = g.player;
    this.pushCd -= dt;
    for (const h of ['R', 'L']) {
      const H = this.hands[h];
      // скорость руки (по последним кадрам)
      const a = this.anchor(h, new THREE.Vector3());
      if (H.prev && rdt > 0) {
        const v = tmp.subVectors(a, H.prev).divideScalar(rdt);
        H.hist.push(v.clone()); if (H.hist.length > 4) H.hist.shift();
        // берём самый быстрый из последних кадров — бросок не «глохнет» в момент отпускания
        let best = H.hist[0]; for (const x of H.hist) if (x.lengthSq() > best.lengthSq()) best = x;
        H.vel.copy(best);
      }
      H.prev = (H.prev || new THREE.Vector3()).copy(a);
      let o = H.obj;
      if (!o) { this.beams[h].visible = false; continue; }
      // враг умер в руке — продолжаем держать его тело
      if (isEnemy(o) && o.dead) {
        o.held = false;
        if (o.corpse) { H.obj = o = o.corpse; o.setHeld(true); } else { H.obj = null; continue; }
      }
      if (!isEnemy(o) && o.life <= 1.2 && o.life !== Infinity) { o.setHeld(false); H.obj = null; continue; }
      let target;
      if (H.tk) {
        const { origin, dir } = P.aim(h);
        if (g.vr) {
          // цель сама подлетает к руке; рывок к себе — быстрее, рывок от себя — откинуть
          const along = H.vel.dot(dir);
          if (H.pull) H.dist = Math.max(1.5, H.dist - dt * Math.max(4, H.dist * 2.2));
          if (along < -1.8) H.dist = Math.max(1.4, H.dist + along * dt * 2.2);
          if (along > 4.5 && H.dist > 1) { this.fling(h, dir, Math.min(30, 12 + along * 2)); continue; }
        } else H.dist += (2 - H.dist) * Math.min(1, dt * 2.5);
        target = tmp2.copy(origin).addScaledVector(dir, H.dist);
        target.y = Math.max(0.35, target.y);
        P.mana -= TK_COST * dt;
        if (P.mana <= 0) { P.mana = 0; this.release(h); g.hud.toast('Мана кончилась'); continue; }
        const cur = o.center(tmp);
        target = cur.lerp(target, Math.min(1, dt * 10)).clone();
        // луч от руки к цели
        const from = P.H[h].hold.getWorldPosition(new THREE.Vector3());
        const bm = this.beams[h]; bm.visible = true; bm.position.copy(from);
        bm.lookAt(target); bm.scale.set(1, 1, from.distanceTo(target));
        bm.material.opacity = 0.35 + Math.sin(g.time * 30) * 0.15;
        if (Math.random() < 0.5) g.fx.particles.spawn(target, tmp.set((Math.random() - 0.5), Math.random(), (Math.random() - 0.5)), PURPLE_HOT, 0.12, 0.4, { star: true });
      } else target = a.clone();
      if (isEnemy(o)) { o.root.position.copy(target).add(tmp.set(0, -0.62, 0)); o.root.position.y = Math.max(-0.3, o.root.position.y); o.vel.set(0, 0, 0); }
      else o.holdAt(target);
    }
  }
}

function segPointDist(a, b, p) {
  const ab = tmp.subVectors(b, a), t = THREE.MathUtils.clamp(tmp2.subVectors(p, a).dot(ab) / Math.max(1e-6, ab.lengthSq()), 0, 1);
  return tmp2.copy(a).addScaledVector(ab, t).distanceTo(p);
}
