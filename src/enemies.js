// Авантюристы, Герой пророчества и снаряды.
import * as THREE from 'three';
import { buildCharacter, animate, TYPES } from './characters.js';
import { buildCreature, hasCreature } from './creatures.js';
import { ARENA_R, GATE_Z } from './world.js';

const UP = new THREE.Vector3(0, 1, 0);
const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3();

const BARKS = {
  warrior: ['За славу!', 'Он всего один!', 'Вперёд, отряд!', 'Мой меч — твоя погибель!'],
  archer: ['Цель на виду!', 'Не промахнусь!', 'Прикрываю!'],
  mage: ['Огненный шар!', 'Чувствую тёмную ману...', 'Пламя, услышь меня!'],
  priest: ['Свет, защити нас!', 'Я вылечу вас!', 'Держитесь, все!'],
  undead: ['Кх-х-х...', '*стук костей*', 'Хозяин зовёт...', 'Ш-ш-ш!'],
};
const DEATH = ['Невозможно...!', 'Мамочка...', 'Я же только вступил в гильдию...', 'Слишком силён...', 'Отступаем!', 'Кья-а-а!', 'Ещё бы чуть-чуть...'];
export const pick = a => a[(Math.random() * a.length) | 0];

export class Enemy {
  constructor(game, type, pos, hpMul = 1) {
    if (TYPES[type].creature && !hasCreature(TYPES[type].creature)) type = 'skeleton';
    this.game = game; this.type = type; this.def = TYPES[type]; this.cls = this.def.cls || type;
    this.ch = this.def.creature ? buildCreature(this.def.creature, this.def.len, this.def.fly || 0) : buildCharacter(type);
    this.beast = !!this.def.creature; this.undead = !!this.def.undead;
    this.root = this.ch.root;
    this.scale = 0.66;
    this.root.scale.setScalar(this.scale);
    this.root.position.copy(pos);
    game.scene.add(this.root);
    this.hp = this.maxHp = this.def.hp * hpMul;
    this.vel = new THREE.Vector3();
    this.anim = { walkPhase: Math.random() * 6, walkAmp: 0, attack: 0, hurt: 0, t: Math.random() * 10, style: this.cls === 'warrior' ? 'melee' : this.cls === 'archer' ? 'bow' : 'cast' };
    this.atkT = 1 + Math.random() * 1.5;
    this.attacking = -1;
    this.stun = 0; this.dead = false; this.deadT = 0; this.gone = false;
    this.flash = 0;
    this.radius = this.beast ? Math.max(0.24, this.def.len * 0.2) : 0.24; this.height = 0.9;
    this.range = { warrior: this.beast ? 1.05 : 0.95, archer: 6.5, mage: 6, priest: 7.5 }[this.cls];
    this.strafe = Math.random() < 0.5 ? -1 : 1;
    this.hitCd = new Map();
    this.spin = new THREE.Vector3();
    // расчленение, захват и бросок
    this.severed = new Set(); this.held = false; this.thrown = false; this.bleed = 0; this.crippled = false; this.disarmed = false; this.dripT = 0;
    if (this.beast) { game.sfx.creature && game.sfx.creature(this.def.creature); }
    else if (Math.random() < 0.35) game.fx.text(this.headPos(), pick(this.undead ? BARKS.undead : BARKS[this.cls]), { bubble: true, size: 0.28, life: 1.6, follow: this.root, off: 1.2 });
  }
  headPos(v = new THREE.Vector3()) { return v.copy(this.root.position).setY(this.root.position.y + (this.ch.top || 1.1) * 0.85 * this.scale); }
  center(v = new THREE.Vector3()) { const c = this.ch; return v.copy(this.root.position).setY(this.root.position.y + (c.fly ? (c.fly + 0.15) : (c.top || 1.3) * 0.5) * this.scale); }
  get airborne() { return this.root.position.y > 0.01 || this.vel.y > 0.01; }

  takeHit(dmg, dir, force = 3, opts = {}) {
    if (this.dead) return false;
    this.hp -= dmg;
    this.flash = 1;
    this.anim.hurt = 1;
    this.stun = Math.max(this.stun, opts.stun ?? 0.35);
    tmp.copy(dir).setY(0).normalize();
    this.vel.addScaledVector(tmp, force);
    this.vel.y += opts.lift ?? force * 0.35;
    if (this.attacking >= 0 && dmg > 5) { this.attacking = -1; this.anim.attack = 0; }
    if (this.hp <= 0) this.die(dir, force);
    return this.dead;
  }
  die(dir, force) {
    this.dead = true; this.deadT = 0;
    this.vel.y = Math.max(this.vel.y, 2.5 + force * 0.3);
    this.spin.set((Math.random() - 0.5) * 12, (Math.random() - 0.5) * 12, (Math.random() - 0.5) * 12);
    if (this.beast && this.game.gore && force > 4.5) { this.game.gore.creatureGibs(this, dir, force); this.held = false; this.game.onKill(this); this.gone = true; this.deadT = 2; this.game.scene.remove(this.root); return; }
    this.game.sfx.death && this.game.sfx.death(this);
    if (!this.beast && !this.undead && Math.random() < 0.45 && !this.severed.has('head')) this.game.fx.text(this.headPos(), pick(DEATH), { bubble: true, size: 0.26, life: 1.3, rise: 0.4 });
    this.held = false;
    this.ch.setFace && this.ch.setFace('dead');
    this.game.onKill(this);
    if (this.game.gore) this.game.gore.adoptCorpse(this);
  }
  // отрубленная конечность у живого врага
  onSever(key) {
    const g = this.game;
    this.bleed += key === 'shinL' || key === 'shinR' || key === 'foreL' || key === 'foreR' ? 2.5 : 4;
    if (key === 'head' || key === 'torso') { if (!this.dead) { this.hp = 0; this.die(new THREE.Vector3(0, 0, 0), 2); } return; }
    if (key === 'armR' || key === 'foreR') {
      this.disarmed = true; this.attacking = -1; this.anim.attack = 0;
      g.fx.text(this.headPos(), pick(['Моя рука-а-а!', 'Где мой меч?!', 'Не-е-ет!']), { bubble: true, size: 0.26, life: 1.2, follow: this.root, off: 1.2 });
    }
    if (key.startsWith('leg') || key.startsWith('shin')) {
      this.crippled = true;
      if (Math.random() < 0.6) g.fx.text(this.headPos(), pick(['Мои ноги!', 'Помогите!', 'Пощади!']), { bubble: true, size: 0.26, life: 1.2, follow: this.root, off: 0.9 });
    }
    this.stun = Math.max(this.stun, 0.8);
  }
  physics(dt) {
    const p = this.root.position;
    p.addScaledVector(this.vel, dt);
    if (p.y > 0 || this.vel.y > 0) this.vel.y -= 14 * dt;
    if (this.thrown && !this.dead) this.thrownHits();
    if (p.y <= 0) {
      p.y = 0;
      const impact = -this.vel.y;
      if (this.thrown) {
        this.thrown = false;
        const sp = Math.max(impact, Math.hypot(this.vel.x, this.vel.z) * 0.6);
        if (sp > 5 && !this.dead) {
          const g = this.game;
          g.gore && g.gore.splat(this.center(), Math.min(1.3, sp / 9));
          g.sfx.thud(Math.min(1, sp / 12));
          g.hitEnemy(this, (sp - 3) * 4 * g.player.dmgMult, this.vel.clone(), 1, { src: 'throw', stun: 1.2, lift: 1.5, quiet: false });
        }
      }
      if (this.vel.y < 0) this.vel.y = 0; const f = Math.max(0, 1 - 8 * dt); this.vel.x *= f; this.vel.z *= f; }
    const r = Math.hypot(p.x, p.z);
    if (r > ARENA_R + 3) { p.x *= (ARENA_R + 3) / r; p.z *= (ARENA_R + 3) / r; }
    if (this.thrown && r > ARENA_R - 0.3) { // удар о стену арены
      const sp = Math.hypot(this.vel.x, this.vel.z);
      p.x *= (ARENA_R - 0.3) / r; p.z *= (ARENA_R - 0.3) / r;
      if (sp > 5 && !this.dead) { const g = this.game; g.gore && g.gore.splat(this.center(), 0.8); g.sfx.thud(1); g.hitEnemy(this, sp * 3 * g.player.dmgMult, this.vel.clone().negate(), 1, { src: 'throw', stun: 1.2 }); }
      this.vel.x *= -0.3; this.vel.z *= -0.3;
    }
  }
  // летящий брошенный враг сбивает других
  thrownHits() {
    const g = this.game, sp = this.vel.length();
    if (sp < 4) return;
    const c = this.center(tmp2);
    this.thrownSet = this.thrownSet || new Set();
    for (const o of g.targets()) {
      if (o === this || o.dead || o.held || this.thrownSet.has(o)) continue;
      if (o.center(tmp).distanceTo(c) < 0.6) {
        this.thrownSet.add(o);
        g.hitEnemy(o, sp * 2.5 * g.player.dmgMult, this.vel.clone(), Math.min(8, sp * 0.6), { src: 'throw', lift: 3, stun: 1.4 });
        g.hitEnemy(this, sp * 1.5 * g.player.dmgMult, this.vel.clone().negate(), 1, { src: 'throw', quiet: true });
        g.fx.text(c.clone().setY(c.y + 0.5), 'Страйк!', { color: '#ffb0ff', size: 0.24, life: 0.7 });
        g.sfx.thud(1);
        if (this.dead) return;
      }
    }
  }
  update(dt) {
    const g = this.game, a = this.anim;
    a.t += dt;
    if (this.ch.tick) this.ch.tick(dt, a, this.dead);
    a.hurt = Math.max(0, a.hurt - dt * 3);
    this.flash = Math.max(0, this.flash - dt * 6);
    this.ch.mat.emissive.setRGB(this.flash * 0.9, this.flash * 0.9, this.flash * 0.9);
    for (const [k, v] of this.hitCd) { if (v - dt <= 0) this.hitCd.delete(k); else this.hitCd.set(k, v - dt); }
    if (this.dead) {
      this.deadT += dt;
      if (!this.corpse) { this.physics(dt); this.ch.body.rotation.x += this.spin.x * dt; this.ch.body.rotation.z += this.spin.z * dt; }
      if (this.deadT > 0.9 && !this.gone) {
        this.gone = true;
        const c = this.corpse ? this.corpse.center() : this.center();
        g.fx.particles.burst(c, 22, 0xb060ff, 2.5, 0.16, 0.7, { star: true, up: 1 });
        g.sfx.pop();
        if (!this.escaped) g.spawnSoul(c);
        if (!this.corpse) g.scene.remove(this.root); // тело остаётся на арене (его можно резать и бросать)
      }
      return;
    }
    // кровотечение из культей
    if (this.bleed > 0) {
      this.hp -= this.bleed * dt;
      this.dripT -= dt;
      if (this.dripT <= 0 && g.gore) { this.dripT = 0.12; g.gore.spray(this.center(tmp2), tmp.set(0, -1, 0), 2, 1, 0.5, 0.04); }
      if (this.hp <= 0) { this.die(tmp.set(0, 0, 0), 1); return; }
    }
    // враг в руке Повелителя: дёргается, ничего не может
    if (this.held) { this.ch.setFace("scared");
      a.hurt = 0.6 + Math.sin(a.t * 20) * 0.3; this.stun = 1; this.attacking = -1; a.attack = 0;
      a.walkPhase += dt * 25; a.walkAmp = 1;
      animate(this.ch, a);
      this.ch.body.rotation.z = Math.sin(a.t * 9) * 0.3;
      return;
    }
    const boss = g.bossPos;
    const p = this.root.position;
    tmp.subVectors(boss, p).setY(0);
    const dist = tmp.length();
    tmp.normalize();
    this.root.rotation.y = Math.atan2(tmp.x, tmp.z);
    this.stun -= dt;
    this.ch.setFace(this.held || this.disarmed || this.crippled || this.stun > 0.5 || this.bleed > 0 ? 'scared' : 'normal');
    let moving = 0;
    this.ch.body.rotation.z = 0;
    if (this.disarmed) this.root.rotation.y += Math.PI; // отворачивается и бежит
    if (this.stun <= 0 && !this.airborne && g.allowEnemies) {
      const want = this.disarmed ? 99 : this.range;
      const move = tmp2.set(0, 0, 0);
      if (this.disarmed) {
        move.set(-p.x * 0.2, 0, GATE_Z - p.z).normalize();
        if (p.z < GATE_Z + 0.8 && Math.abs(p.x) < 2.5) { // сбежал через ворота
          this.dead = true; this.gone = true; this.escaped = true; this.deadT = 2;
          g.fx.text(this.headPos(), 'Сбежал!', { color: '#ffd0d0', size: 0.25, life: 1 });
          g.scene.remove(this.root);
          return;
        }
      } else if (dist > want + 0.25) move.copy(tmp);
      else if (dist < want - 0.6 && this.cls !== 'warrior') move.copy(tmp).negate();
      else if (this.cls !== 'warrior') move.set(-tmp.z * this.strafe * 0.5, 0, tmp.x * this.strafe * 0.5);
      // расталкивание
      for (const o of g.enemies) {
        if (o === this || o.dead) continue;
        const dx = p.x - o.root.position.x, dz = p.z - o.root.position.z, d2 = dx * dx + dz * dz;
        if (d2 < 0.36 && d2 > 1e-4) { const d = Math.sqrt(d2); move.x += dx / d * (0.6 - d) * 3; move.z += dz / d * (0.6 - d) * 3; }
      }
      if (this.attacking >= 0) move.multiplyScalar(0.15);
      const sp = this.def.speed * g.difficulty * (this.crippled ? 0.3 : 1) * (this.disarmed ? 0.9 : 1);
      if (move.lengthSq() > 0.01) { p.addScaledVector(move, sp * dt); moving = Math.min(1, move.length()); }
      const r = Math.hypot(p.x, p.z);
      if (r > ARENA_R && p.z > GATE_Z + 0.5) { p.x *= ARENA_R / r; p.z *= ARENA_R / r; }
      // атака
      this.atkT -= dt;
      if (this.attacking < 0 && this.atkT <= 0 && dist < want + 0.7 && !this.disarmed) {
        this.attacking = 0;
        a.attack = 0.001;
      }
      if (this.attacking >= 0) {
        const dur = { warrior: this.beast ? 0.6 : 0.75, archer: 0.9, mage: 1.1, priest: 1.0 }[this.cls];
        const prev = this.attacking;
        this.attacking += dt / dur;
        a.attack = Math.min(1, this.attacking);
        const fireAt = this.cls === 'warrior' ? 0.6 : 0.7;
        if (prev < fireAt && this.attacking >= fireAt) this.fire(dist);
        if (this.attacking >= 1) { this.attacking = -1; a.attack = 0; this.atkT = { warrior: 1.4, archer: 2.6, mage: 3.6, priest: 4.2 }[this.cls] * (0.8 + Math.random() * 0.4) / g.difficulty; }
      }
    }
    this.physics(dt);
    a.walkPhase += dt * 11 * moving; a.walkAmp += (moving - a.walkAmp) * Math.min(1, dt * 8);
    animate(this.ch, a);
    if (this.crippled) { this.ch.body.position.y = -0.3; this.ch.body.rotation.x = 1.1; } // ползёт
    else this.ch.body.rotation.x = 0;
  }
  fire(dist) {
    const g = this.game;
    if (this.cls === 'warrior') {
      if (this.beast && dist < 1.6) { g.sfx.creature && g.sfx.creature(this.def.creature, true); g.damageBoss(this.def.creature === 'rat' || this.def.creature === 'wasp' ? 5 : 8, this); g.fx.impact(this.center().add(tmp.set(0, 0.2, 0)), 'red', 0.4); return; }
      if (dist < 1.35) { g.sfx.hit(false); g.damageBoss(9, this); g.fx.impact(this.center().add(tmp.set(0, 0.3, 0)), 'red', 0.5); }
      else g.sfx.swing(false);
    } else if (this.cls === 'archer') {
      g.projectiles.spawn('arrow', this.center().add(tmp.set(0, 0.2, 0)), g.bossHead, 15, 7, this);
      g.sfx.arrow();
    } else if (this.cls === 'mage') {
      g.projectiles.spawn('fireball', this.headPos().add(tmp.set(0, 0.35, 0)), g.bossHead, 7, 14, this);
      g.sfx.magic();
    } else if (this.cls === 'priest') {
      let best = null;
      for (const o of g.enemies) if (!o.dead && o !== this && o.hp < o.maxHp && (!best || o.hp / o.maxHp < best.hp / best.maxHp)) best = o;
      if (best) {
        best.hp = Math.min(best.maxHp, best.hp + 25);
        const a = this.headPos(), b = best.center();
        for (let i = 0; i < 16; i++) g.fx.particles.spawn(a.clone().lerp(b, i / 16), new THREE.Vector3(0, 1, 0), 0x80ffb0, 0.18, 0.6, { star: true });
        g.fx.particles.burst(b, 14, 0x80ffb0, 1.5, 0.15, 0.8, { star: true, up: 1 });
        g.fx.text(b.clone().setY(b.y + 0.5), '+25', { color: '#80ffa0', stroke: '#003010', size: 0.25 });
      } else {
        // благословение: замедляет ману босса
        g.fx.particles.burst(this.headPos(), 10, 0xfff0a0, 1, 0.15, 0.6, { star: true });
      }
    }
  }
  dispose() { this.game.scene.remove(this.root); }
}

// ============ Снаряды ============
export class Projectiles {
  constructor(game) {
    this.game = game; this.list = [];
    this.arrowGeo = new THREE.CylinderGeometry(0.012, 0.012, 0.5, 5); this.arrowGeo.rotateX(Math.PI / 2);
    this.arrowMat = new THREE.MeshBasicMaterial({ color: 0xf0e0c0 });
    this.fireGeo = new THREE.SphereGeometry(0.14, 10, 8);
    this.fireMat = new THREE.MeshBasicMaterial({ color: 0xffa030 });
    this.waveGeo = new THREE.TorusGeometry(0.6, 0.06, 6, 20, Math.PI);
    this.waveMat = new THREE.MeshBasicMaterial({ color: 0xffe070, transparent: true, opacity: 0.9, blending: THREE.AdditiveBlending });
  }
  spawn(kind, from, target, speed, dmg, owner) {
    let mesh;
    if (kind === 'arrow') mesh = new THREE.Mesh(this.arrowGeo, this.arrowMat);
    else if (kind === 'fireball') mesh = new THREE.Mesh(this.fireGeo, this.fireMat);
    else mesh = new THREE.Mesh(this.waveGeo, this.waveMat);
    mesh.position.copy(from);
    const dir = target.clone().sub(from);
    const d = dir.length();
    dir.normalize();
    const vel = dir.multiplyScalar(speed);
    if (kind === 'arrow') vel.y += Math.min(1.5, d * 0.1);
    this.game.scene.add(mesh);
    this.list.push({ kind, mesh, vel, dmg, owner, hostile: true, life: 6, target: target.clone() });
  }
  reflect(p, msg = 'Отражено!') {
    p.hostile = false;
    if (p.owner && !p.owner.dead && p.owner.center) p.vel.copy(p.owner.center().sub(p.mesh.position).normalize().multiplyScalar(p.vel.length() * 1.3));
    else p.vel.negate();
    this.game.fx.impact(p.mesh.position, 'purple', 0.6);
    this.game.fx.text(p.mesh.position.clone(), msg, { color: '#e0b0ff', size: 0.25, life: 0.7 });
    this.game.sfx.clang();
  }
  update(dt) {
    const g = this.game;
    for (let i = this.list.length - 1; i >= 0; i--) {
      const p = this.list[i];
      p.life -= dt;
      if (p.kind === 'arrow') p.vel.y -= 3 * dt;
      if (p.kind === 'fireball' && p.hostile) { tmp.copy(g.bossHead).sub(p.mesh.position).normalize().multiplyScalar(7); p.vel.lerp(tmp, Math.min(1, dt * 0.8)); }
      const prevPos = (p.prevPos || (p.prevPos = new THREE.Vector3())).copy(p.mesh.position);
      p.mesh.position.addScaledVector(p.vel, dt);
      tmp.copy(p.mesh.position).add(p.vel);
      p.mesh.lookAt(tmp);
      if (p.kind === 'fireball') { g.fx.particles.spawn(p.mesh.position, new THREE.Vector3(0, 0.5, 0), Math.random() < 0.5 ? 0xff6020 : 0xffd040, 0.25, 0.35); }
      if (p.kind === 'wave') { g.fx.particles.spawn(p.mesh.position, new THREE.Vector3(0, 0, 0), 0xffe080, 0.3, 0.4, { star: true }); }
      const pos = p.mesh.position;
      let remove = p.life <= 0 || pos.y < -0.1;
      if (!remove && p.hostile) {
        // щит на руке: ловит снаряд, который пересёк его диск (свет Героя проходит насквозь)
        if (p.kind !== 'wave' && g.player.shieldHit(prevPos, pos)) { this.reflect(p, 'Щит!'); continue; }
        // парирование оружием
        if (p.kind !== 'wave' && g.parryTest(pos)) { this.reflect(p, 'Парирование!'); continue; }
        // попадание в босса
        if (distToBossCapsule(pos, g) < 0.35) {
          g.damageBoss(p.dmg, p.owner, p.kind);
          g.fx.impact(pos, p.kind === 'fireball' ? 'red' : 'white', 0.6);
          if (p.kind === 'fireball') g.fx.particles.burst(pos, 20, 0xff8030, 3, 0.2, 0.5);
          remove = true;
        }
      } else if (!remove) {
        for (const e of g.enemies) {
          if (e.dead) continue;
          if (e.center(tmp).distanceTo(pos) < 0.45) { g.hitEnemy(e, p.dmg * 2, p.vel, 3, { src: 'reflect' }); remove = true; break; }
        }
      }
      if (remove) { g.scene.remove(p.mesh); this.list.splice(i, 1); }
    }
  }
  clear() { for (const p of this.list) this.game.scene.remove(p.mesh); this.list.length = 0; }
}

export function distToBossCapsule(pos, g) {
  const a = g.bossPos, top = g.bossHead.y;
  const y = Math.max(0.3, Math.min(top, pos.y));
  return Math.hypot(pos.x - a.x, pos.y - y, pos.z - a.z);
}

// ============ Герой пророчества ============
const HERO_LINES = {
  parry: ['Слишком медленно!', 'Я вижу твой удар!', 'Не сегодня!', 'Хах!'],
  hit: ['Кх...!', 'Ещё не всё!', 'Ты силён...'],
  attack: ['Получай!', 'Сияющий разрез!', 'Хаа!'],
};

export class Hero {
  constructor(game, pos) {
    this.game = game;
    this.ch = buildCharacter('hero');
    this.root = this.ch.root;
    this.scale = 0.95;
    this.root.scale.setScalar(this.scale);
    this.root.position.copy(pos);
    game.scene.add(this.root);
    this.maxHp = this.hp = 900;
    this.vel = new THREE.Vector3();
    this.anim = { walkPhase: 0, walkAmp: 0, attack: 0, hurt: 0, t: 0, style: 'melee' };
    this.state = 'intro'; this.stT = 0;
    this.phase = 1;
    this.invuln = true;
    this.combo = 0;
    this.flash = 0;
    this.radius = 0.3; this.height = 1.3;
    this.dead = false; this.isHero = true;
    this.hitCd = new Map();
    this.lineCd = 0;
    // золотая аура
    this.aura = new THREE.Mesh(new THREE.SphereGeometry(0.9, 16, 12), new THREE.MeshBasicMaterial({ color: 0xffe080, transparent: true, opacity: 0.0, blending: THREE.AdditiveBlending, depthWrite: false }));
    this.aura.position.y = 0.7; this.root.add(this.aura);
  }
  center(v = new THREE.Vector3()) { return v.copy(this.root.position).setY(this.root.position.y + 0.65); }
  headPos(v = new THREE.Vector3()) { return v.copy(this.root.position).setY(this.root.position.y + 1.05); }
  say(t, cd = 2.5) { if (this.lineCd > 0) return; this.lineCd = cd; this.game.fx.text(this.headPos(), t, { bubble: true, size: 0.3, life: 1.5, follow: this.root, off: 1.6 }); }
  takeHit(dmg, dir) {
    const g = this.game;
    if (this.invuln || this.state === 'guard' || (this.phase === 1 && Math.random() < 0.3)) {
      g.fx.impact(this.center().add(tmp.set(0, 0.2, 0)), 'gold', 0.8);
      g.sfx.clang();
      this.say(this.phase >= 2 ? 'Бесполезно!' : pick(HERO_LINES.parry), 1.5);
      if (this.state !== 'guard' && this.phase === 1 && !this.invuln) this.setState('guard');
      return false;
    }
    this.hp = Math.max(this.maxHp * 0.15, this.hp - dmg * 0.7);
    this.flash = 1; this.anim.hurt = 1;
    tmp.copy(dir).setY(0).normalize(); this.vel.addScaledVector(tmp, 2);
    if (Math.random() < 0.3) this.say(pick(HERO_LINES.hit));
    return false;
  }
  setState(s) { this.state = s; this.stT = 0; }
  update(dt) {
    const g = this.game, a = this.anim, p = this.root.position;
    a.t += dt; this.stT += dt; this.lineCd -= dt;
    a.hurt = Math.max(0, a.hurt - dt * 3);
    this.flash = Math.max(0, this.flash - dt * 6);
    this.ch.mat.emissive.setRGB(this.flash, this.flash * 0.9, this.flash * 0.6);
    for (const [k, v] of this.hitCd) { if (v - dt <= 0) this.hitCd.delete(k); else this.hitCd.set(k, v - dt); }
    const target = g.bossPos;
    tmp.subVectors(target, p).setY(0);
    const dist = tmp.length(); tmp.normalize();
    this.root.rotation.y = Math.atan2(tmp.x, tmp.z);
    let moving = 0;
    a.cheer = false;
    this.aura.material.opacity = this.phase >= 2 ? 0.18 + Math.sin(a.t * 8) * 0.05 : 0.0;
    if (Math.random() < (this.phase >= 2 ? 0.6 : 0.15)) g.fx.particles.spawn(this.center().add(tmp2.set((Math.random() - 0.5) * 0.8, (Math.random() - 0.5) * 1.2, (Math.random() - 0.5) * 0.8)), new THREE.Vector3(0, 1.2, 0), 0xffe070, 0.15, 0.6, { star: true });

    switch (this.state) {
      case 'intro': case 'idle': case 'kneel': case 'awaken': break;
      case 'approach': {
        if (dist > 1.5) { p.addScaledVector(tmp, TYPES.hero.speed * dt); moving = 1; }
        else this.setState('combo');
        if (this.stT > 4) this.setState(Math.random() < 0.5 ? 'wave' : 'combo');
        break;
      }
      case 'combo': {
        const swingDur = this.phase >= 2 ? 0.38 : 0.5;
        const k = (this.stT % swingDur) / swingDur;
        a.attack = k;
        const n = Math.floor(this.stT / swingDur);
        if (n !== this.combo) {
          this.combo = n;
          if (dist < 1.9) {
            const dmg = this.phase >= 2 ? 34 : 13;
            g.damageBoss(dmg, this, 'hero');
            g.fx.impact(g.bossCenter.clone().lerp(p, 0.4).setY(1.2), 'gold', 0.9);
            g.sfx.hit(true);
          } else g.sfx.swing(false);
          if (n === 1) this.say(pick(HERO_LINES.attack));
        }
        if (dist > 1.6) p.addScaledVector(tmp, 2.5 * dt);
        if (n >= (this.phase >= 2 ? 4 : 3)) { this.combo = 0; a.attack = 0; this.setState(this.phase >= 2 ? 'approach' : 'dashback'); }
        break;
      }
      case 'dashback': {
        if (this.stT < 0.3) { p.addScaledVector(tmp, -14 * dt); g.fx.particles.spawn(this.center(), new THREE.Vector3(), 0xffffff, 0.4, 0.3, { star: true }); }
        else if (this.stT > 0.9) this.setState(Math.random() < 0.6 ? 'wave' : 'approach');
        break;
      }
      case 'wave': {
        a.attack = Math.min(1, this.stT / 0.6); a.style = 'cast';
        if (this.stT > 0.6 && !this.fired) {
          this.fired = true;
          g.projectiles.spawn('wave', this.center().add(tmp2.set(0, 0.3, 0)), g.bossCenter, 9, 18, this);
          g.sfx.holy();
          this.say('Небесный серп!', 3);
        }
        if (this.stT > 1.1) { this.fired = false; a.style = 'melee'; a.attack = 0; this.setState('approach'); }
        break;
      }
      case 'guard': {
        a.attack = 0;
        if (this.stT > 0.6) this.setState(Math.random() < 0.5 ? 'combo' : 'dashback');
        break;
      }
      case 'final': {
        // взлёт для финального удара
        p.y = Math.min(3.2, this.stT * 3);
        a.cheer = true;
        break;
      }
    }
    if (this.state !== 'final' && this.state !== 'awaken') {
      p.addScaledVector(this.vel, dt);
      this.vel.multiplyScalar(Math.max(0, 1 - dt * 6));
      if (p.y > 0) p.y = Math.max(0, p.y - dt * 4);
    }
    if (this.state === 'awaken') { p.y = Math.min(0.6, p.y + dt * 0.5); a.cheer = true; }
    if (this.state === 'kneel') { this.ch.parts.torso.rotation.x = 0.6; }
    // не подходить вплотную
    if (dist < 1.1 && this.state !== 'final') p.addScaledVector(tmp, -(1.1 - dist));
    const r = Math.hypot(p.x, p.z);
    if (r > ARENA_R) { p.x *= ARENA_R / r; p.z *= ARENA_R / r; }
    a.walkPhase += dt * 14 * moving; a.walkAmp += (moving - a.walkAmp) * Math.min(1, dt * 8);
    animate(this.ch, a);
    if (this.state === 'kneel') { const P = this.ch.parts; P.torso.rotation.x = 0.7; P.legL.rotation.x = -1.4; if (P.shinL) { P.shinL.rotation.x = 1.5; P.legR.rotation.x = 0.1; P.shinR.rotation.x = 1.4; } this.ch.body.position.y = -0.18; }
  }
  dispose() { this.game.scene.remove(this.root); }
}
