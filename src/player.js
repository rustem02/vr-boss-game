// Повелитель подземелья — это игрок. Управление: VR-контроллеры или мышь/клавиатура.
import * as THREE from 'three';
import { WEAPONS, buildWeaponMesh, buildGauntlet, swingPose } from './weapons.js';
import { SPELLS, castSpell, weaponSkill, aoe } from './magic.js';
import { Trail } from './fx.js';
import { ARENA_R } from './world.js';
import { PURPLE, PURPLE_HOT } from './toon.js';

const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3(), tmpQ = new THREE.Quaternion();

export class Player {
  constructor(game) {
    this.game = game;
    const { camera, dolly, scene } = game;
    this.maxHp = 650; this.hp = this.maxHp;
    this.maxMana = 100; this.mana = this.maxMana;
    this.weaponIdx = 0; this.spellIdx = 0;
    this.cd = { dash: 0, roar: 0, rage: 0, skill: 0, cast: 0 };
    this.cdMax = { dash: 2.5, roar: 9, rage: 22, skill: 3.5, cast: 0.35 };
    this.rageT = 0; this.barrier = false; this.weaponHidden = 0; this.broken = false; this.disabled = false;
    this.weaponOut = false; this.handBusyR = false; this.bloody = 0;
    this.yaw = 0; this.pitch = 0;
    this.keys = new Set(); this.mouse = { l: false, r: false };
    this.dash = null;

    // Руки
    this.holdR = new THREE.Group(); this.holdL = new THREE.Group();
    this.holdR.add(buildGauntlet(false)); this.holdL.add(buildGauntlet(true));
    this.weaponMeshes = WEAPONS.map(d => { const m = buildWeaponMesh(d); m.visible = false; this.holdR.add(m); return m; });
    this.leftDagger = buildWeaponMesh(WEAPONS[3]); this.leftDagger.visible = false; this.holdL.add(this.leftDagger);
    // магический огонь в левой руке
    this.flame = new THREE.Mesh(new THREE.SphereGeometry(0.04, 12, 8), new THREE.MeshBasicMaterial({ color: 0xd8a0ff }));
    const halo = new THREE.Mesh(new THREE.SphereGeometry(0.075, 12, 8), new THREE.MeshBasicMaterial({ color: PURPLE, transparent: true, opacity: 0.35, blending: THREE.AdditiveBlending, depthWrite: false }));
    this.flame.add(halo); this.flameHalo = halo;
    this.flame.position.set(0, -0.02, -0.11); // над большим пальцем
    this.holdL.add(this.flame);

    // Режим мыши: руки — дети камеры
    this.deskR = new THREE.Group(); this.deskL = new THREE.Group();
    camera.add(this.deskR, this.deskL);
    this.deskR.add(this.holdR); this.deskL.add(this.holdL);
    this.swing = { t: -1, hand: 'R', id: 0 };
    this.castAnim = 0;

    this.trailR = new Trail(scene, WEAPONS[0].color); this.trailL = new Trail(scene, 0xe0b0ff);
    this.prevR = []; this.prevL = []; this.speedR = []; this.speedL = [];
    this.parryPts = [];
    this.slamCd = 0;

    // барьер
    const bgeo = new THREE.IcosahedronGeometry(1.4, 1);
    this.barrierMesh = new THREE.Group();
    this.barrierMesh.add(new THREE.Mesh(bgeo, new THREE.MeshBasicMaterial({ color: 0xa050ff, wireframe: true, transparent: true, opacity: 0.8, blending: THREE.AdditiveBlending, depthWrite: false })));
    this.barrierMesh.add(new THREE.Mesh(bgeo, new THREE.MeshBasicMaterial({ color: 0x6020c0, transparent: true, opacity: 0.15, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide })));
    this.barrierMesh.visible = false;
    scene.add(this.barrierMesh);
    this.setWeapon(0);
  }

  get def() { return WEAPONS[this.weaponIdx]; }
  get dmgMult() { return this.rageT > 0 ? 1.8 : 1; }
  get vr() { return this.game.vr; }

  setWeapon(i) {
    if (this.broken) return;
    this.weaponIdx = (i + WEAPONS.length) % WEAPONS.length;
    this.weaponMeshes.forEach((m, k) => m.visible = k === this.weaponIdx);
    this.leftDagger.visible = !!this.def.dual;
    this.flame.visible = !this.def.dual;
    this.trailR.setColor(this.def.color);
    this.prevR = []; this.prevL = [];
    this.game.hud && this.game.hud.toast(this.def.name);
    this.game.sfx.swing(false);
  }
  nextSpell(d = 1) { this.spellIdx = (this.spellIdx + d + SPELLS.length) % SPELLS.length; this.game.hud && this.game.hud.toast(SPELLS[this.spellIdx].name); }

  // ===== VR: переносим руки на контроллеры =====
  attachHand(h, grip) {
    const hold = h === 'R' ? this.holdR : this.holdL;
    grip.add(hold);
    hold.position.set(0, 0, 0); hold.quaternion.identity();
    if (h === 'R') this.prevR = []; else this.prevL = [];
  }
  attachDesktop() {
    this.deskR.add(this.holdR); this.deskL.add(this.holdL);
    this.deskR.visible = this.deskL.visible = true;
  }

  handPos(v = new THREE.Vector3()) { return this.holdR.getWorldPosition(v); }

  aim(left) {
    const origin = new THREE.Vector3(), dir = new THREE.Vector3();
    const src = this.vr ? (left ? this.game.xr.rayL : this.game.xr.rayR) : null;
    if (src) {
      src.getWorldPosition(origin);
      dir.set(0, 0, -1).applyQuaternion(src.getWorldQuaternion(tmpQ));
    } else {
      this.game.camera.getWorldPosition(origin);
      this.game.camera.getWorldDirection(dir);
      const hand = (left ? this.holdL : this.holdR).getWorldPosition(new THREE.Vector3());
      origin.lerp(hand, 0.5);
    }
    return { origin, dir };
  }

  // ===== Действия =====
  tryCast() {
    if (this.disabled || this.cd.cast > 0) return;
    const sp = SPELLS[this.spellIdx];
    if (this.mana < sp.cost) { this.game.hud.toast('Мало маны'); return; }
    if (this.game.hero && this.game.hero.phase >= 2) { this.game.fx.text(this.game.bossHead.clone().addScaledVector(this.forwardFlat(), 2), 'Магия не действует!', { color: '#ffe080', size: 0.18, life: 1 }); this.mana -= sp.cost * 0.5; this.cd.cast = 0.6; return; }
    this.mana -= sp.cost; this.cd.cast = this.cdMax.cast;
    const { origin, dir } = this.aim(true);
    castSpell(this.game, sp.id, origin, dir);
    this.castAnim = 1;
    this.game.haptic('L', 0.6, 80);
  }
  trySkill() {
    if (this.disabled || this.cd.skill > 0 || this.weaponHidden > 0 || this.broken) return;
    this.cd.skill = this.cdMax.skill;
    const { origin, dir } = this.aim(false);
    weaponSkill(this.game, this.def, this.handPos(), dir, this);
    if (!this.vr && this.swing.t < 0) this.startSwing();
    this.game.haptic('R', 0.8, 100);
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
    this.game.haptic('L', 1, 300); this.game.haptic('R', 1, 300);
  }
  tryRage() {
    if (this.disabled || this.cd.rage > 0) return;
    this.cd.rage = this.cdMax.rage; this.rageT = 8;
    this.game.fx.screenFlash(0x8020ff, 0.35, 2);
    this.game.hud.toast('ЯРОСТЬ ПОВЕЛИТЕЛЯ: урон ×1.8');
    this.game.sfx.roar();
  }
  startSwing() {
    if (this.swing.t >= 0 || this.weaponHidden > 0 || this.broken || this.disabled) return;
    this.swing.t = 0; this.swing.id++;
    if (this.def.dual) this.swing.hand = this.swing.hand === 'R' ? 'L' : 'R'; else this.swing.hand = 'R';
    this.game.sfx.swing(this.def.heavy);
  }
  forwardFlat() {
    this.game.camera.getWorldDirection(tmp);
    tmp.y = 0;
    return tmp.lengthSq() > 1e-4 ? tmp.normalize().clone() : new THREE.Vector3(0, 0, -1);
  }

  breakWeapon() {
    if (this.broken) return;
    this.broken = true;
    const m = this.weaponMeshes[this.weaponIdx];
    const p = m.getWorldPosition(new THREE.Vector3());
    for (let i = 0; i < 6; i++) this.game.fx.particles.burst(p.clone().add(tmp.set(0, 0, 0)), 10, i % 2 ? 0xc8c0e0 : PURPLE, 5, 0.25, 1.0, { grav: 6 });
    m.visible = false; this.leftDagger.visible = false;
    this.game.sfx.shatter();
    this.game.fx.text(this.game.bossHead.clone().addScaledVector(this.forwardFlat(), 2.2), 'Оружие разбито!', { color: '#ffe080', size: 0.25, life: 1.5 });
  }

  // ===== Ввод: мышь/клавиатура =====
  bindDesktop(dom) {
    addEventListener('keydown', e => {
      if (e.repeat) return;
      this.keys.add(e.code);
      if (!this.game.running) return;
      const k = e.code;
      if (k >= 'Digit1' && k <= 'Digit5') this.setWeapon(+k.slice(5) - 1);
      if (k === 'KeyQ') this.nextSpell(1);
      if (k === 'KeyF') this.tryRoar();
      if (k === 'KeyR') this.tryRage();
      if (k === 'Space') { this.trySkill(); e.preventDefault(); }
      if (k === 'ShiftLeft' || k === 'ShiftRight') this.tryDash(this.moveInput());
      if (k === 'KeyG') this.game.powers.grab('L');
      if (k === 'KeyT') this.game.powers.throwWeapon();
      if (k === 'KeyV') this.game.powers.push();
      if (k === 'KeyB') this.game.gore.toggle();
    });
    addEventListener('keyup', e => { this.keys.delete(e.code); if (e.code === 'KeyG') this.game.powers.release('L'); });
    dom.addEventListener('mousedown', e => {
      if (!this.game.running) return;
      if (document.pointerLockElement !== dom) { try { const r = dom.requestPointerLock(); r && r.catch && r.catch(() => {}); } catch (err) {} }
      if (e.button === 0) { this.mouse.l = true; this.startSwing(); }
      if (e.button === 2) { this.mouse.r = true; this.tryCast(); }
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
    dom.addEventListener('wheel', e => { if (this.game.running) this.nextSpell(e.deltaY > 0 ? 1 : -1); }, { passive: true });
  }
  moveInput() {
    const f = this.forwardFlat(), r = tmp2.set(-f.z, 0, f.x);
    const v = new THREE.Vector3();
    if (this.keys.has('KeyW')) v.add(f); if (this.keys.has('KeyS')) v.sub(f);
    if (this.keys.has('KeyD')) v.add(r); if (this.keys.has('KeyA')) v.sub(r);
    return v;
  }

  // ===== Кадр =====
  update(dt, xrInput) {
    const g = this.game;
    for (const k in this.cd) this.cd[k] = Math.max(0, this.cd[k] - dt);
    this.rageT = Math.max(0, this.rageT - dt);
    this.weaponHidden = Math.max(0, this.weaponHidden - dt);
    this.slamCd -= dt;
    this.mana = Math.min(this.maxMana, this.mana + dt * (this.rageT > 0 ? 11 : 6));
    this.castAnim = Math.max(0, this.castAnim - dt * 4);
    const curW = this.weaponMeshes[this.weaponIdx];
    curW.visible = this.weaponHidden <= 0 && !this.broken && !this.weaponOut && !this.handBusyR;
    // кровь на клинке постепенно стекает
    this.bloody = Math.max(0, this.bloody - dt * 0.12);
    const bk = g.gore && g.gore.enabled ? this.bloody : 0;
    for (const m of [curW, this.leftDagger]) if (m.material && m.material.color) m.material.color.setRGB(1, 1 - bk * 0.55, 1 - bk * 0.55);
    if (this.def.dual) this.leftDagger.visible = !this.broken && !(g.powers && g.powers.holding('L'));

    let move = new THREE.Vector3();
    let barrierHeld = false;
    if (!this.vr) {
      g.camera.rotation.set(this.pitch, this.yaw, 0, 'YXZ');
      if (this.keys.has('ArrowLeft')) this.yaw += dt * 2; if (this.keys.has('ArrowRight')) this.yaw -= dt * 2;
      if (this.keys.has('ArrowUp')) this.pitch = Math.min(1, this.pitch + dt * 1.5); if (this.keys.has('ArrowDown')) this.pitch = Math.max(-1.2, this.pitch - dt * 1.5);
      move = this.moveInput();
      barrierHeld = this.keys.has('KeyE');
      if (this.mouse.l && this.swing.t < 0) this.startSwing();
      this.updateDesktopHands(dt);
    } else if (xrInput) {
      move = xrInput.move;
      barrierHeld = xrInput.barrier;
    }
    if (this.disabled) { move.set(0, 0, 0); barrierHeld = false; }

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
    // ограничение ареной (по позиции головы)
    g.camera.getWorldPosition(tmp);
    const r = Math.hypot(tmp.x, tmp.z), maxR = ARENA_R - 0.6;
    if (r > maxR) { const k = (r - maxR) / r; g.dolly.position.x -= tmp.x * k; g.dolly.position.z -= tmp.z * k; }

    // барьер
    this.barrier = barrierHeld && this.mana > 1;
    if (this.barrier) this.mana -= dt * 12;
    this.barrierMesh.visible = this.barrier;
    if (this.barrier) { this.barrierMesh.position.copy(g.bossCenter); this.barrierMesh.rotation.y += dt; this.barrierMesh.scale.setScalar(1 + Math.sin(g.time * 10) * 0.02); }

    // пламя в руке
    const fs = 1 + Math.sin(g.time * 12) * 0.15 + this.castAnim * 0.8;
    this.flame.scale.setScalar(fs * (this.vr ? 1 : 0.6));
    if (Math.random() < 0.5) g.fx.particles.spawn(this.flame.getWorldPosition(tmp), tmp2.set(0, 0.6, 0), this.mana >= SPELLS[this.spellIdx].cost ? PURPLE : 0x503070, 0.1, 0.4);
    if (this.rageT > 0) for (const h of [this.holdR, this.holdL]) g.fx.particles.spawn(h.getWorldPosition(tmp), tmp2.set((Math.random() - .5), 1.5, (Math.random() - .5)), Math.random() < .5 ? PURPLE : 0xff60c0, 0.25, 0.5);

    g.dolly.updateMatrixWorld(true);
    this.sampleWeapons(dt);
  }

  updateDesktopHands(dt) {
    const d = this.def;
    const idlePos = new THREE.Vector3(...d.swing[0][1]), idleQ = new THREE.Quaternion().setFromEuler(new THREE.Euler(...d.swing[0][2], 'YXZ'));
    // покачивание
    const bob = Math.sin(this.game.time * 2) * 0.01;
    this.deskR.position.copy(idlePos).add(tmp.set(0, bob, 0)); this.deskR.quaternion.copy(idleQ);
    // левая рука
    this.deskL.position.set(-0.36, -0.34 + bob, -0.52 - this.castAnim * 0.25);
    this.deskL.rotation.set(0.85 + this.castAnim * 0.3, 0.15, 0, 'YXZ'); // кулак на ребре, большой палец вверх
    if (d.dual) { this.deskL.position.set(-idlePos.x, idlePos.y + bob, idlePos.z); this.deskL.quaternion.copy(idleQ); }
    if (this.swing.t >= 0) {
      this.swing.t += dt / (d.dur / (this.rageT > 0 ? 1.3 : 1));
      const k = Math.min(1, this.swing.t);
      const target = this.swing.hand === 'R' ? this.deskR : this.deskL;
      swingPose(d, k, target.position, target.quaternion);
      if (this.swing.hand === 'L') { target.position.x *= -1; const e = new THREE.Euler().setFromQuaternion(target.quaternion, 'YXZ'); e.y *= -1; e.z *= -1; target.quaternion.setFromEuler(e); }
      if (this.swing.t >= 1) this.swing.t = -1;
    }
  }

  // Проверка попаданий оружием (по скорости клинка)
  sampleWeapons(dt) {
    const g = this.game, d = this.def;
    this.parryPts.length = 0;
    const hidden = this.weaponHidden > 0 || this.broken || this.weaponOut || this.handBusyR;
    const hands = [['R', this.holdR, this.prevR, this.trailR]];
    if (d.dual) hands.push(['L', this.holdL, this.prevL, this.trailL]);
    else { this.trailL.push(this.holdL.getWorldPosition(tmp), tmp, 0); }
    for (const [hk, hold, prev, trail] of hands) {
      const hiddenH = hk === 'R' ? hidden : (this.weaponHidden > 0 || this.broken || g.powers.holding('L'));
      let active = !hiddenH, tipVel = null;
      const bladeA = hold.localToWorld(new THREE.Vector3(...d.hits[0].slice(0, 3)));
      const bladeB = hold.localToWorld(new THREE.Vector3(...d.hits[d.hits.length - 1].slice(0, 3)));
      const cut = d.id === 'hammer' ? null : { a: bladeA, b: bladeB.clone().addScaledVector(bladeB.clone().sub(bladeA).normalize(), 0.1) };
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
          if (e.dead) continue;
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
            const dmg = d.dmg * k * this.dmgMult * (crit ? 1.5 : 1);
            g.hitEnemy(e, dmg, vel.lengthSq() > 1e-6 ? vel : this.forwardFlat(), (d.heavy ? 5 : 3) * k, { src: 'melee', crit, heavy: d.heavy, at: wp.clone(), cut });
            g.haptic(hk, d.heavy ? 1 : 0.6, d.heavy ? 90 : 50);
          }
        }
        // молот: удар о землю
        if (d.slam && i === 0 && wp.y < 0.3 && vel.y < -0.02 && speed > 3 && this.slamCd <= 0 && active) {
          this.slamCd = 0.7;
          const c = wp.clone().setY(0);
          g.fx.ring(c, PURPLE, 2.8, 0.5); g.fx.particles.burst(c.clone().setY(0.2), 30, 0x8a7aa0, 4, 0.2, 0.7, { grav: 9, up: 1.5 });
          aoe(g, c, 2.4, 28 * this.dmgMult, 3, { src: 'slam', lift: 4, stun: 0.8 });
          g.sfx.boom(); g.shake(0.2); g.haptic('R', 1, 150);
        }
      });
      // клинок режет лежащие тела
      if (active && cut && g.gore && maxSpeed > d.minSpeed * 1.2 && tipVel) g.gore.cutCorpses(cut.a, cut.b, tipVel.clone().setLength(4), 0.8);
      // след
      const b = hold.localToWorld(tmp.set(...d.trail[0])).clone(), t = hold.localToWorld(tmp.set(...d.trail[1])).clone();
      trail.push(b, t, hiddenH ? 0 : Math.min(1, Math.max(0, (maxSpeed - 2) / 6)));
      if (!hiddenH && maxSpeed > 7 && Math.random() < 0.5) g.fx.particles.spawn(t, tmp.set(0, 0, 0), d.color, 0.15, 0.3, { star: true });
    }
    this.trailR.update(dt); this.trailL.update(dt);
  }
}
