// Рисованная магия: зажми A/X (на компьютере H) и рисуй в воздухе, отпусти — руна летит и ранит.
// Форма рисунка меняет заклинание: круг — пила, линия — режущая волна, зигзаг — цепная молния,
// любой другой знак — взрывная руна. Края рисунка режут врагов и всё вокруг.
import * as THREE from 'three';
import { explosion } from './vfx.js';
import { aoe } from './magic.js';
import { PURPLE } from './toon.js';

const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3(), tmp3 = new THREE.Vector3();
const UP = new THREE.Vector3(0, 1, 0);
const MAXPTS = 220, STEP = 0.018;

export const RUNE_NAMES = { circle: 'Кольцо-пила', line: 'Режущая волна', zigzag: 'Цепная молния', glyph: 'Взрывная руна' };

// светящиеся точки (свой Points-меш на рисунок)
function glyphMaterial(size) {
  return new THREE.ShaderMaterial({
    uniforms: { uSize: { value: size }, uA: { value: 1 }, uT: { value: 0 } },
    vertexShader: `attribute float k; varying float vK; uniform float uSize;
      void main(){ vK = k; vec4 mv = modelViewMatrix*vec4(position,1.0);
        gl_PointSize = uSize * 600.0 / max(0.1, -mv.z); gl_Position = projectionMatrix*mv; }`,
    fragmentShader: `varying float vK; uniform float uA; uniform float uT;
      void main(){ vec2 u = gl_PointCoord*2.0-1.0; float d = length(u); float a = smoothstep(1.0, 0.0, d); a *= a;
        float core = smoothstep(0.35, 0.0, d);
        float fl = 0.75 + 0.25*sin(uT*18.0 + vK*30.0);
        vec3 c = mix(vec3(0.62,0.25,1.0), vec3(1.0,0.85,1.0), core*0.8 + vK*0.3);
        if (a < 0.01) discard; gl_FragColor = vec4(c*(1.2+core)*fl, a*uA); }`,
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
  });
}
function glyphPoints(pts, size = 0.05) {
  const g = new THREE.BufferGeometry();
  const pos = new Float32Array(MAXPTS * 3), k = new Float32Array(MAXPTS);
  g.setAttribute('position', new THREE.BufferAttribute(pos, 3).setUsage(THREE.DynamicDrawUsage));
  g.setAttribute('k', new THREE.BufferAttribute(k, 1));
  const m = new THREE.Points(g, glyphMaterial(size));
  m.frustumCulled = false; m.renderOrder = 11;
  setGlyph(m, pts);
  return m;
}
function setGlyph(m, pts) {
  const pos = m.geometry.attributes.position.array, k = m.geometry.attributes.k.array;
  const n = Math.min(MAXPTS, pts.length);
  for (let i = 0; i < n; i++) { pos[i * 3] = pts[i].x; pos[i * 3 + 1] = pts[i].y; pos[i * 3 + 2] = pts[i].z; k[i] = i / Math.max(1, n - 1); }
  m.geometry.setDrawRange(0, n);
  m.geometry.attributes.position.needsUpdate = true; m.geometry.attributes.k.needsUpdate = true;
}

// Штрих, который игрок рисует сейчас (в мировых координатах)
export class RuneStroke {
  constructor(scene) {
    this.pts = [];
    this.mesh = glyphPoints([], 0.045);
    this.mesh.visible = false;
    scene.add(this.mesh);
  }
  start(p) { this.pts = [p.clone()]; this.mesh.visible = true; setGlyph(this.mesh, this.pts); }
  add(p) {
    const last = this.pts[this.pts.length - 1];
    const d = last.distanceTo(p);
    if (d < STEP) return false;
    const n = Math.min(12, Math.floor(d / STEP));
    for (let i = 1; i <= n && this.pts.length < MAXPTS; i++) this.pts.push(last.clone().lerp(p, i / n));
    setGlyph(this.mesh, this.pts);
    return true;
  }
  length() { let L = 0; for (let i = 1; i < this.pts.length; i++) L += this.pts[i].distanceTo(this.pts[i - 1]); return L; }
  update(t) { this.mesh.material.uniforms.uT.value = t; }
  clear() { this.pts = []; this.mesh.visible = false; }
}

// Распознать форму: круг, линия, зигзаг или просто знак
export function recognize(pts) {
  const n = pts.length;
  const c = new THREE.Vector3(); for (const p of pts) c.add(p); c.divideScalar(Math.max(1, n));
  let L = 0; for (let i = 1; i < n; i++) L += pts[i].distanceTo(pts[i - 1]);
  const chord = pts[0].distanceTo(pts[n - 1]);
  let rAvg = 0; for (const p of pts) rAvg += p.distanceTo(c); rAvg /= Math.max(1, n);
  let rDev = 0; for (const p of pts) rDev += Math.abs(p.distanceTo(c) - rAvg); rDev /= Math.max(1, n);
  // острые углы по крупным шагам
  const step = Math.max(2, Math.round(n / 18));
  let corners = 0, prevD = null;
  for (let i = step; i < n; i += step) {
    const d = tmp.subVectors(pts[i], pts[i - step]).normalize().clone();
    if (prevD && d.dot(prevD) < 0.45) corners++;
    prevD = d;
  }
  let kind = 'glyph';
  if (L < 0.12) kind = 'none';
  else if (chord / L > 0.86) kind = 'line';
  else if (chord < Math.max(0.12, L * 0.22) && corners <= 1 && rDev / Math.max(0.01, rAvg) < 0.3 && L > 0.45) kind = 'circle';
  else if (corners >= 3 && chord > L * 0.22) kind = 'zigzag';
  return { kind, c, L, rAvg, chord, corners };
}

// Выпустить нарисованную руну
export function castRune(game, pts, dir, origin, mult = 1) {
  const R = recognize(pts);
  if (R.kind === 'none') return null;
  const fx = game.fx, P = fx.particles;
  const c = R.c.clone();
  const local = pts.map(p => p.clone().sub(c));
  game.sfx.magic(); game.sfx.play && game.sfx.play('MAGSpel_MagicSpell_OS_02', 0.5, 0.7);
  P.burst(c, 20, 0xffffff, 2, 0.06, 0.35, { star: true });
  const fwd = assistDir(game, c, dir.clone().normalize());
  fx.text(c.clone().addScaledVector(fwd, 3).add(tmp.set(0, 0.6, 0)), RUNE_NAMES[R.kind] + '!', { color: '#ff90ff', size: 0.2, life: 0.9 });

  const segHit = (S, a, b, dmg, opts) => {
    for (const e of game.targets()) {
      if (e.dead || S.hitSet.has(e)) continue;
      const ec = e.center(tmp3);
      if (segDist(a, b, ec) < e.radius + (opts.pad ?? 0.25)) {
        S.hitSet.add(e);
        game.hitEnemy(e, dmg, opts.vel || fwd, opts.force ?? 4, { src: 'rune', cut: opts.cut === false ? null : { a: a.clone(), b: b.clone() }, at: ec.clone(), stun: opts.stun });
        game.sfx.slice && game.sfx.slice(true);
      }
    }
    if (game.gore) game.gore.cutCorpses(a, b, (opts.vel || fwd).clone().setLength(4), 0.9);
    if (game.destruct && (opts.objDmg ?? 4) > 0) game.destruct.beam(a, b, opts.objDmg ?? 4, 'laser');
  };

  if (R.kind === 'line') {
    // режущая волна: линия растягивается и летит вперёд, рубит в своей плоскости
    const half = local[local.length - 1].clone().sub(local[0]).multiplyScalar(0.5);
    half.setLength(THREE.MathUtils.clamp(half.length() * 3, 0.9, 2.6));
    const line = [];
    for (let i = 0; i <= 40; i++) line.push(half.clone().multiplyScalar(i / 20 - 1));
    const m = glyphPoints(line, 0.09); m.position.copy(c);
    game.shots.add({ kind: 'rune', mesh: m, vel: fwd.clone().multiplyScalar(18), life: 1.3, radius: -99, dmg: 0,
      update(S, dt) {
        const n = Math.max(1, Math.ceil(S.vel.length() * dt / 0.3));
        let a, b;
        for (let k = 0; k < n; k++) {
          m.position.addScaledVector(S.vel, dt / n);
          const gs = 1 + Math.min(1, S.t) * 0.7; m.scale.setScalar(gs);
          a = m.position.clone().addScaledVector(half, gs); b = m.position.clone().addScaledVector(half, -gs);
          segHit(S, a, b, 42 * mult, { vel: S.vel, force: 5, objDmg: k === n - 1 ? 10 : 0 });
        }
        m.material.uniforms.uT.value += dt; m.material.uniforms.uA.value = 1 - S.t / S.life * 0.6;
        for (let i = 0; i < 3; i++) P.spawn(a.clone().lerp(b, Math.random()), tmp.set(0, 0, 0), i ? PURPLE : 0xffffff, 0.08, 0.25, { star: !i });
        if (Math.hypot(m.position.x, m.position.z) > 17.2) S.life = 0;
      },
      onEnd() { m.geometry.dispose(); m.material.dispose(); } });
  } else if (R.kind === 'circle') {
    // кольцо-пила: крутится и само ищет врагов
    const rad = THREE.MathUtils.clamp(R.rAvg * 1.8, 0.45, 1.1), k = rad / Math.max(0.05, R.rAvg);
    const ring = local.map(p => p.clone().multiplyScalar(k));
    const grp = new THREE.Group(); grp.position.copy(c);
    const m = glyphPoints(ring, 0.08); grp.add(m);
    const m2 = glyphPoints(ring.map(p => p.clone().multiplyScalar(0.75)), 0.05); grp.add(m2);
    let target = null, hits = 0;
    game.shots.add({ kind: 'rune', mesh: grp, vel: fwd.clone().multiplyScalar(10), life: 4, radius: -99, dmg: 0,
      update(S, dt) {
        if (!target || target.dead) {
          target = null; let bd = 22;
          for (const e of game.targets()) { if (e.dead || (S.hitSet.has(e) && S.cd > 0)) continue; const d = e.center(tmp).distanceTo(grp.position); if (d < bd) { bd = d; target = e; } }
        }
        if (target) { const to = target.center(tmp).sub(grp.position); S.vel.lerp(to.setLength(15), Math.min(1, dt * 3)); }
        const n = Math.max(1, Math.ceil(S.vel.length() * dt / 0.3));
        for (let k = 0; k < n - 1; k++) {
          grp.position.addScaledVector(S.vel, dt / n);
          const sd = tmp2.crossVectors(S.vel, UP); if (sd.lengthSq() < 1e-4) sd.set(1, 0, 0); sd.setLength(rad);
          const before = S.hitSet.size;
          segHit(S, grp.position.clone().add(sd), grp.position.clone().sub(sd), 24 * mult, { vel: S.vel, force: 3, pad: 0.3, objDmg: 0 });
          if (S.hitSet.size > before) { hits += S.hitSet.size - before; S.cd = 0.35; target = null; }
        }
        grp.position.addScaledVector(S.vel, dt / n);
        if (grp.position.y < 0.4) grp.position.y = 0.4;
        grp.rotation.z += dt * 18; m.material.uniforms.uT.value += dt; m2.material.uniforms.uT.value += dt;
        S.cd = (S.cd || 0) - dt;
        if (S.cd <= 0 && S.hitSet.size) { S.hitSet.clear(); }
        const side = tmp2.crossVectors(S.vel, UP); if (side.lengthSq() < 1e-4) side.set(1, 0, 0); side.setLength(rad);
        const a = grp.position.clone().add(side), b = grp.position.clone().sub(side);
        const before = S.hitSet.size;
        segHit(S, a, b, 24 * mult, { vel: S.vel, force: 3, pad: 0.3, objDmg: 6 });
        if (S.hitSet.size > before) { hits += S.hitSet.size - before; S.cd = 0.35; target = null; if (hits >= 8) S.life = 0; }
        if (Math.random() < 0.7) P.spawn(a, tmp.copy(S.vel).multiplyScalar(-0.1), 0xffffff, 0.05, 0.2, { star: true });
      },
      onEnd() { for (const x of [m, m2]) { x.geometry.dispose(); x.material.dispose(); } P.burst(grp.position, 24, PURPLE, 3, 0.1, 0.4, { star: true }); } });
  } else if (R.kind === 'zigzag') {
    // цепная молния: от руки к врагу и дальше по цепочке
    const chain = [];
    let from = origin.clone(), best = null, ba = 0.7;
    for (const e of game.targets()) {
      if (e.dead) continue;
      const v = e.center(tmp).sub(origin), d = v.length();
      if (d > 22) continue;
      const a = v.normalize().angleTo(fwd);
      if (a < ba) { ba = a; best = e; }
    }
    while (best && chain.length < 6) {
      chain.push(best);
      const bc = best.center(new THREE.Vector3());
      let nb = null, nd = 7;
      for (const e of game.targets()) { if (e.dead || chain.includes(e)) continue; const d = e.center(tmp).distanceTo(bc); if (d < nd) { nd = d; nb = e; } }
      best = nb;
    }
    const pts2 = [origin.clone()];
    if (!chain.length) pts2.push(origin.clone().addScaledVector(fwd, 10));
    chain.forEach((e, i) => {
      const ec = e.center(new THREE.Vector3()); pts2.push(ec);
      game.later(i * 0.06, () => { if (!e.dead) game.hitEnemy(e, 34 * mult, tmp.subVectors(ec, origin).setY(0.3), 3, { src: 'rune', stun: 1.2, at: ec.clone() }); P.burst(ec, 16, 0xffffff, 3, 0.07, 0.3, { star: true }); });
    });
    for (let k = 0; k < 3; k++) game.later(k * 0.07, () => fx.bolt(pts2, k ? 0xc080ff : 0xffffff, 0.05, 0.25));
    if (!chain.length && game.destruct) game.destruct.beam(pts2[0], pts2[1], 20, 'beam');
    game.sfx.zap(); game.shake(0.08);
    // сам рисунок вспыхивает и гаснет
    const m = glyphPoints(local, 0.06); m.position.copy(c);
    fx.add(m, 0.4, (it, kk) => { m.material.uniforms.uA.value = 1 - kk; m.scale.setScalar(1 + kk * 0.6); }, () => { m.geometry.dispose(); m.material.dispose(); });
  } else {
    // взрывная руна: знак увеличивается и летит, режет своими линиями, взрывается при касании
    const sc = THREE.MathUtils.clamp(0.8 / Math.max(0.15, R.rAvg * 2), 1.5, 3);
    const big = local.map(p => p.clone().multiplyScalar(sc));
    const m = glyphPoints(big, 0.08); m.position.copy(c);
    const size = R.rAvg * sc;
    const segs = [];
    const st = Math.max(1, Math.floor(big.length / 10));
    for (let i = st; i < big.length; i += st) segs.push([big[i - st], big[i]]);
    game.shots.add({ kind: 'rune', mesh: m, vel: fwd.clone().multiplyScalar(14), life: 2.4, radius: -99, dmg: 0,
      update(S, dt) {
        S.vel.y -= 2 * dt;
        const n = Math.max(1, Math.ceil(S.vel.length() * dt / 0.3));
        let boom = false;
        for (let k = 0; k < n && !boom; k++) {
          m.position.addScaledVector(S.vel, dt / n);
          for (const [p0, p1] of segs) segHit(S, p0.clone().add(m.position), p1.clone().add(m.position), 16 * mult, { vel: S.vel, force: 2, objDmg: k === n - 1 ? 3 : 0 });
          boom = m.position.y < 0.25 || Math.hypot(m.position.x, m.position.z) > 17.2 || m.position.y > 11.6;
          if (!boom) for (const e of game.targets()) if (!e.dead && e.center(tmp).distanceTo(m.position) < e.radius + size * 0.6) { boom = true; break; }
        }
        m.material.uniforms.uT.value += dt;
        if (Math.random() < 0.8) P.spawn(m.position.clone().add(big[(Math.random() * big.length) | 0]), tmp.set(0, 0, 0), PURPLE, 0.07, 0.3);
        if (!boom && game.destruct && game.destruct.hitSphere(m.position, size * 0.4)) boom = true;
        if (boom) S.life = 0;
      },
      onEnd() {
        const p = m.position.clone();
        explosion(fx, p, 1.4 + size, { sparks: 60, height: 5, life: 0.55 });
        aoe(game, p, 1.6 + size * 1.5, 46 * mult, 6, { src: 'rune', lift: 4, stun: 0.6, falloff: true });
        game.sfx.boom(); game.shake(0.15);
        m.geometry.dispose(); m.material.dispose();
      } });
  }
  return R;
}

// лёгкая доводка: если враг почти по курсу, руна летит в его центр
function assistDir(game, from, dir) {
  let best = null, ba = 0.38;
  for (const e of game.targets()) {
    if (e.dead) continue;
    const v = e.center(new THREE.Vector3()).sub(from), d = v.length();
    if (d > 24 || d < 0.5) continue;
    const a = v.normalize().angleTo(dir);
    if (a < ba) { ba = a; best = v; }
  }
  return best ? best : dir;
}

function segDist(a, b, p) {
  const ab = tmp.subVectors(b, a), t = THREE.MathUtils.clamp(tmp2.subVectors(p, a).dot(ab) / Math.max(1e-6, ab.lengthSq()), 0, 1);
  return tmp2.copy(a).addScaledVector(ab, t).distanceTo(p);
}
