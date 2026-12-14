// Замок Повелителя: двери из тронного зала в шесть комнат (покои, казна, кузница, кухня, подвал, зал трофеев),
// рычаг «Открыть ворота», табло обратного отсчёта и скелет-дворецкий. Комнаты стоят далеко от арены,
// переход — через двери с коротким затемнением. Всё в комнатах можно ломать, а мелочи — брать и бросать.
import * as THREE from 'three';
import { toon, mesh, canvasTex, mergeColored, outlineFor, partMesh, vcToon, PURPLE, PURPLE_HOT } from './toon.js';
import { ROOMS, regionAt } from './world.js';
import { Debris } from './gore.js';
import { buildCharacter, animate } from './characters.js';
import { buildCreature, hasCreature } from './creatures.js';
import { buildWeaponMesh, WEAPONS, LOOSE_WEAPONS } from './weapons.js';

const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3(), UP = new THREE.Vector3(0, 1, 0);
const FONT = '"Rubik", "Segoe UI", sans-serif', HEAD = '"Russo One", "Segoe UI", sans-serif';
const BUTLER = 'Скелет-дворецкий';

// ---------- таблички ----------
function wrapLines(c, text, maxW) {
  const out = [];
  for (const para of String(text).split('\n')) {
    const words = para.split(' '); let line = '';
    for (const w of words) { const t = line ? line + ' ' + w : w; if (c.measureText(t).width > maxW && line) { out.push(line); line = w; } else line = t; }
    out.push(line);
  }
  return out;
}
// холст таблички: title — заголовок, text — текст (переносится), style: wood | paper | stone | gold | glass
function drawSign(c, w, h, title, text, style = 'wood', o = {}) {
  const S = {
    wood: ['#3a2416', '#5a3a22', '#f4e2c4', '#ffd890'],
    paper: ['#e8dcc0', '#b89a6a', '#3a2614', '#6a1020'],
    stone: ['#2a2232', '#5a4a6a', '#e8dcff', '#d8a0ff'],
    gold: ['#3a2a08', '#c8a030', '#fff0c0', '#ffe070'],
    glass: ['#9aa8c8', '#e0e8ff', '#20304a', '#4a2a7a'],
    dark: ['#140a20', '#a060ff', '#f0e0ff', '#ffd890'],
  }[style];
  c.clearRect(0, 0, w, h);
  c.fillStyle = S[0]; c.beginPath(); c.roundRect(4, 4, w - 8, h - 8, 18); c.fill();
  c.lineWidth = 8; c.strokeStyle = S[1]; c.stroke();
  if (style === 'wood') { c.strokeStyle = 'rgba(0,0,0,0.18)'; c.lineWidth = 2; for (let y = 20; y < h; y += 18) { c.beginPath(); c.moveTo(12, y + Math.sin(y) * 3); c.lineTo(w - 12, y + Math.cos(y) * 3); c.stroke(); } }
  if (style === 'glass') { const g = c.createLinearGradient(0, 0, w, h); g.addColorStop(0, 'rgba(255,255,255,0.5)'); g.addColorStop(0.5, 'rgba(255,255,255,0)'); g.addColorStop(1, 'rgba(255,255,255,0.3)'); c.fillStyle = g; c.fillRect(8, 8, w - 16, h - 16); }
  c.textAlign = 'center'; c.textBaseline = 'top';
  let y = 22;
  const ts = o.titleSize || Math.min(64, Math.round(w / 9));
  if (title) { c.font = `${ts}px ${HEAD}`; c.fillStyle = S[3]; for (const l of wrapLines(c, title, w - 50)) { c.fillText(l, w / 2, y); y += ts * 1.1; } y += 8; }
  if (text) {
    const fs = o.size || Math.round(w / 16);
    c.font = `${fs}px ${FONT}`; c.fillStyle = S[2];
    c.textAlign = o.left ? 'left' : 'center';
    for (const l of wrapLines(c, text, w - 60)) { c.fillText(l, o.left ? 30 : w / 2, y); y += fs * 1.22; }
  }
}
function sign(title, text, w = 1.2, h = 0.7, style = 'wood', o = {}) {
  const pw = o.px || 640, ph = Math.round(pw * h / w);
  const cv = document.createElement('canvas'); cv.width = pw; cv.height = ph;
  drawSign(cv.getContext('2d'), pw, ph, title, text, style, o);
  const tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.SRGBColorSpace; tex.anisotropy = 4;
  const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ map: tex, transparent: true }));
  m.userData.redraw = (t, x) => { drawSign(cv.getContext('2d'), pw, ph, t, x, style, o); tex.needsUpdate = true; };
  return m;
}
function texOf(draw, w = 256, h = 256, rx = 1, ry = 1) { const t = canvasTex(w, h, draw); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(rx, ry); return t; }
function bricks(base, hue) {
  return (c, w, h) => {
    c.fillStyle = base; c.fillRect(0, 0, w, h);
    const bw = w / 4, bh = h / 8;
    for (let y = 0; y < 8; y++) for (let x = -1; x < 5; x++) {
      c.fillStyle = `hsl(${hue}, 18%, ${18 + Math.random() * 9}%)`;
      c.fillRect(x * bw + (y % 2) * bw / 2 + 2, y * bh + 2, bw - 4, bh - 4);
    }
  };
}
function planks(c, w, h) {
  c.fillStyle = '#3a2416'; c.fillRect(0, 0, w, h);
  for (let x = 0; x < 8; x++) { c.fillStyle = `hsl(25, 38%, ${20 + Math.random() * 10}%)`; c.fillRect(x * w / 8 + 2, 0, w / 8 - 4, h); }
  c.strokeStyle = 'rgba(0,0,0,0.3)'; for (let i = 0; i < 30; i++) { c.beginPath(); const x = Math.random() * w; c.moveTo(x, Math.random() * h); c.lineTo(x + 2, Math.random() * h); c.stroke(); }
}
function flagstones(c, w, h) {
  c.fillStyle = '#1a1420'; c.fillRect(0, 0, w, h);
  for (let y = 0; y < 4; y++) for (let x = 0; x < 4; x++) { c.fillStyle = `hsl(260, 10%, ${20 + Math.random() * 10}%)`; c.fillRect(x * w / 4 + 3, y * h / 4 + 3, w / 4 - 6, h / 4 - 6); }
}

// мелкие предметы из примитивов (одна геометрия с цветами вершин)
function prop(items, outline = 0.012) { const geo = mergeColored(items); return partMesh(geo, outlineFor(geo), vcToon(), outline); }

export class Castle {
  constructor(game) {
    this.game = game;
    const g = game, scene = g.scene;
    this.rooms = []; this.doors = []; this.room = null; this.fading = null; this.armed = true; this.since = 9;
    this.npcs = []; this.props = []; this.lastSign = ''; this.toastCd = 0; this.temperT = 0;
    this.chron = { games: 0, kills: 0, waves: 0, falls: 0, mrFluffy: 0 };
    try { Object.assign(this.chron, JSON.parse(localStorage.getItem('boss-chronicle') || '{}')); } catch (e) {}
    // общий свет комнат: одна лампа, которая переезжает в текущую комнату (число источников не меняется)
    this.light = new THREE.PointLight(0xc080ff, 0, 18, 1.2);
    scene.add(this.light);

    const defs = [
      { id: 'bed', name: 'Покои', sub: 'Здесь Повелитель отдыхает. Иногда.', theta: 37.5, hx: 5, hz: 5, h: 4.4, light: 0xc890ff, wall: bricks('#1e1428', 285), floor: planks, build: R => this.buildBedroom(R) },
      { id: 'gold', name: 'Казна', sub: 'И рабочий кабинет. Счета сами себя не оплатят.', theta: -52.5, hx: 5, hz: 5, h: 4.4, light: 0xffd070, wall: bricks('#221a10', 40), floor: flagstones, build: R => this.buildTreasury(R) },
      { id: 'forge', name: 'Кузница', sub: 'Подержи клинок в огне горна — закалишь его.', theta: 97.5, hx: 5.5, hz: 5, h: 4.6, light: 0xff9050, wall: bricks('#1e1412', 15), floor: flagstones, build: R => this.buildForge(R) },
      { id: 'kitchen', name: 'Кухня', sub: 'Брось что-нибудь в котёл — подкрепишься.', theta: -82.5, hx: 5, hz: 5, h: 4.4, light: 0xffc080, wall: bricks('#1c1812', 35), floor: planks, build: R => this.buildKitchen(R) },
      { id: 'cellar', name: 'Подвал', sub: 'Темницы, бочки и кое-кто ещё.', theta: 127.5, hx: 6, hz: 5, h: 3.2, light: 0x80ffb8, wall: bricks('#121614', 150), floor: flagstones, build: R => this.buildCellar(R) },
      { id: 'trophy', name: 'Зал трофеев', sub: 'Летопись правления и память о павших (не наших).', theta: -142.5, hx: 6, hz: 5, h: 4.6, light: 0xb880ff, wall: bricks('#1a1424', 270), floor: flagstones, build: R => this.buildTrophy(R) },
    ];
    defs.forEach((d, i) => {
      const R = { ...d, i, cx: -150 + i * 60, cz: 250, solids: [], group: new THREE.Group() };
      R.group.position.set(R.cx, 0, R.cz); R.group.visible = false;
      scene.add(R.group);
      this.shell(R);
      d.build(R);
      ROOMS.push(R); this.rooms.push(R);
      this.arenaDoor(R);
    });
    this.buildLever();
    this.buildGateSign();
    this.buildButler();
  }

  // ===== общие части =====
  // стены, пол, потолок и дверь назад
  shell(R) {
    const g = R.group, w = R.hx * 2, d = R.hz * 2, h = R.h;
    const wt = texOf(R.wall, 256, 256, Math.round(w / 2.2), Math.round(h / 2.2)), wt2 = texOf(R.wall, 256, 256, Math.round(d / 2.2), Math.round(h / 2.2));
    const ft = texOf(R.floor, 256, 256, w / 3, d / 3);
    const ceil = texOf((c, cw, ch) => { c.fillStyle = '#120c18'; c.fillRect(0, 0, cw, ch); c.strokeStyle = '#2a1e34'; c.lineWidth = 10; for (let i = 0; i <= 4; i++) { c.beginPath(); c.moveTo(i * cw / 4, 0); c.lineTo(i * cw / 4, ch); c.stroke(); } }, 128, 128, w / 3, 1);
    const mats = [toon(0xffffff, { map: wt2, side: THREE.BackSide }), toon(0xffffff, { map: wt2, side: THREE.BackSide }), toon(0xffffff, { map: ceil, side: THREE.BackSide }), toon(0xffffff, { map: ft, side: THREE.BackSide }), toon(0xffffff, { map: wt, side: THREE.BackSide }), toon(0xffffff, { map: wt, side: THREE.BackSide })];
    const box = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mats);
    box.position.y = h / 2; g.add(box);
    // балки под потолком
    const beamM = toon(0x3a2418);
    for (let x = -R.hx + 1.5; x < R.hx; x += 2.5) { const b = mesh(new THREE.BoxGeometry(0.3, 0.35, d), beamM, 0.02); b.position.set(x, h - 0.2, 0); g.add(b); }
    // дверь назад в тронный зал (на стене +z)
    const frame = toon(0x4a3a5a), dz = R.hz - 0.05;
    for (const sx of [-1, 1]) { const p = mesh(new THREE.BoxGeometry(0.35, 2.9, 0.35), frame, 0.02); p.position.set(sx * 1.05, 1.45, dz - 0.1); g.add(p); }
    const top = mesh(new THREE.BoxGeometry(2.5, 0.4, 0.4), frame, 0.02); top.position.set(0, 3.0, dz - 0.1); if (R.h > 3.3) g.add(top);
    const portal = this.portalMesh(1.8, 2.7); portal.position.set(0, 1.4, dz - 0.02); portal.rotation.y = Math.PI; g.add(portal);
    R.portal = portal;
    const s = sign('Тронный зал', 'подойди к двери', 1.2, 0.45, 'dark'); s.position.set(0, Math.min(R.h - 0.45, 3.5), dz - 0.12); s.rotation.y = Math.PI;
    if (R.h < 3.3) s.position.set(1.9, 2.2, dz - 0.12);
    g.add(s);
    R.exit = new THREE.Vector3(R.cx, 0, R.cz + R.hz - 0.55);
    R.entry = new THREE.Vector3(R.cx, 0, R.cz + R.hz - 2.1);
  }
  portalMesh(w, h) {
    const t = canvasTex(256, 384, (c, cw, ch) => {
      const gr = c.createRadialGradient(cw / 2, ch / 2, 10, cw / 2, ch / 2, ch / 2); gr.addColorStop(0, '#f0c8ff'); gr.addColorStop(0.3, '#8a30e0'); gr.addColorStop(1, '#14041e');
      c.fillStyle = gr; c.fillRect(0, 0, cw, ch);
      c.strokeStyle = 'rgba(230,190,255,0.6)'; c.lineWidth = 6;
      for (let i = 0; i < 7; i++) { c.beginPath(); c.ellipse(cw / 2, ch / 2, 20 + i * 18, 30 + i * 26, i * 0.4, 0, 4.5); c.stroke(); }
    });
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ map: t, transparent: true, opacity: 0.92, fog: false }));
    return m;
  }
  solid(R, x, z, hx, hz, meshRef = null) { R.solids.push({ x: R.cx + x, z: R.cz + z, hx, hz, mesh: meshRef }); }
  // вытолкнуть точку из мебели текущей комнаты
  pushOut(p, r) {
    const R = regionAt(p.x, p.z); if (!R) return;
    for (const s of R.solids) {
      if (s.mesh && (!s.mesh.visible || (s.mesh.parent && !s.mesh.parent.visible && s.mesh.parent !== R.group))) continue;
      const dx = p.x - s.x, dz = p.z - s.z, ox = s.hx + r - Math.abs(dx), oz = s.hz + r - Math.abs(dz);
      if (ox > 0 && oz > 0) { if (ox < oz) p.x += Math.sign(dx || 1) * ox; else p.z += Math.sign(dz || 1) * oz; }
    }
  }
  // статичная разрушаемая вещь
  breakable(R, m, mat, hp, extra = {}) {
    const B = this.game.destruct.add(m, { mat, hp, ...extra });
    if (extra.onReset) B.onReset = extra.onReset;
    return B;
  }
  // предмет, который можно взять и бросить (создаётся заново в каждой партии)
  addProp(R, mk, x, z, o = {}) {
    this.props.push({ R, mk, x, z, o });
  }
  spawnProps() {
    const g = this.game;
    this.propList = [];
    for (const P of this.props) {
      const { mesh: m, radius, mass, label, mat } = P.mk();
      const y = P.o.y ?? radius * 0.6;
      m.position.set(P.R.cx + P.x, y, P.R.cz + P.z); m.rotation.y = P.o.rot ?? Math.random() * 6;
      g.scene.add(m);
      const d = new Debris(g.gore, m, { kind: 'prop', radius, mass, dmg: 6 + mass * 3, life: Infinity, label });
      if (P.o.y) { d.groundY = P.o.y; d.restY = radius * 0.6; }
      d.castle = P.o;
      g.gore.add(d);
      g.destruct.add(m, { mat: mat || 'wood', debris: d, hp: P.o.hp ?? 30 });
      this.propList.push(d);
    }
  }

  // ===== двери из тронного зала =====
  arenaDoor(R) {
    const g = this.game, th = R.theta * Math.PI / 180, r = 11.75;
    const grp = new THREE.Group();
    grp.position.set(Math.sin(th) * r, 0, Math.cos(th) * r); grp.rotation.y = th + Math.PI;
    const stone = toon(0x5a4a70), wood = toon(0x4a2c18), iron = toon(0x2a2430);
    for (const sx of [-1, 1]) { const p = mesh(new THREE.BoxGeometry(0.45, 3.4, 0.5), stone, 0.03); p.position.set(sx * 1.2, 1.7, 0); grp.add(p); }
    const top = mesh(new THREE.BoxGeometry(2.9, 0.5, 0.55), stone, 0.03); top.position.set(0, 3.6, 0); grp.add(top);
    const portal = this.portalMesh(1.95, 3.2); portal.position.set(0, 1.6, -0.12); grp.add(portal);
    const leaves = [];
    for (const sx of [-1, 1]) {
      const piv = new THREE.Group(); piv.position.set(sx * 0.98, 0, 0.05);
      const leaf = mesh(new THREE.BoxGeometry(0.98, 3.2, 0.1), wood, 0.02); leaf.position.set(-sx * 0.49, 1.6, 0); piv.add(leaf);
      for (const y of [0.7, 2.5]) { const band = mesh(new THREE.BoxGeometry(0.96, 0.1, 0.12), iron, 0); band.position.set(-sx * 0.49, y, 0.02); piv.add(band); }
      const ring = mesh(new THREE.TorusGeometry(0.08, 0.02, 6, 12), iron, 0); ring.position.set(-sx * 0.14, 1.5, 0.1); piv.add(ring);
      grp.add(piv); leaves.push(piv);
    }
    const plaque = sign(R.name, '', 1.6, 0.42, 'dark', { titleSize: 70 }); plaque.position.set(0, 4.15, 0.3); grp.add(plaque);
    const seal = sign('Заперто', 'идёт бой', 1.1, 0.6, 'stone'); seal.position.set(0, 1.7, 0.2); seal.visible = false; grp.add(seal);
    g.scene.add(grp);
    const D = { R, grp, leaves, seal, open: 0, th, trig: new THREE.Vector3(Math.sin(th) * 10.7, 0, Math.cos(th) * 10.7), back: new THREE.Vector3(Math.sin(th) * 9.3, 0, Math.cos(th) * 9.3) };
    R.door = D; this.doors.push(D);
  }

  // ===== рычаг и табло ворот =====
  buildLever() {
    const g = this.game, grp = new THREE.Group();
    grp.position.set(2.1, 0, 2.4); grp.rotation.y = -0.5;
    const ped = mesh(new THREE.CylinderGeometry(0.32, 0.42, 0.95, 8), toon(0x4a3a5a), 0.02); ped.position.y = 0.47; grp.add(ped);
    const slot = mesh(new THREE.BoxGeometry(0.12, 0.06, 0.42), toon(0x1a1020), 0); slot.position.y = 0.97; grp.add(slot);
    const piv = new THREE.Group(); piv.position.y = 0.97; grp.add(piv);
    const stick = mesh(new THREE.CylinderGeometry(0.03, 0.04, 0.6, 8), toon(0x2a2430), 0.01); stick.position.y = 0.3; piv.add(stick);
    const knob = mesh(new THREE.SphereGeometry(0.085, 12, 10), new THREE.MeshBasicMaterial({ color: 0xc070ff }), 0.01); knob.position.y = 0.62; piv.add(knob);
    piv.rotation.x = -0.6;
    const label = sign('Открыть ворота', '', 0.62, 0.3, 'dark', { titleSize: 56 }); label.position.set(0, 0.62, 0.36); label.rotation.x = -0.25; grp.add(label);
    g.scene.add(grp);
    this.lever = { grp, piv, knob, t: 0, pulled: false, label };
  }
  buildGateSign() {
    const s = sign('Ворота', '', 4.2, 1.0, 'dark', { titleSize: 120, size: 70 });
    s.position.set(0, 9.0, -12.0);
    this.game.scene.add(s);
    this.gateSign = s;
  }
  knobPos(v = new THREE.Vector3()) { return this.lever.knob.getWorldPosition(v); }
  pullLever(who = 'hand') {
    const g = this.game;
    if (this.room) { this.toast('Рычаг в тронном зале'); return; }
    if (g.state !== 'home') { if (who === 'key') this.toast('Ворота уже открыты'); return; }
    this.lever.pulled = true; this.lever.t = 0;
    g.sfx.clang(); g.sfx.boom(false); g.haptic('R', 0.8, 80); g.haptic('L', 0.8, 80);
    g.fx.particles.burst(this.knobPos(tmp), 20, PURPLE_HOT, 2.5, 0.1, 0.4, { star: true });
    g.openGates();
  }
  toast(t) { if (this.toastCd > 0) return; this.toastCd = 2.5; this.game.hud.toast(t); }

  // ===== скелет-дворецкий =====
  buildButler() {
    const g = this.game;
    let ch;
    try { ch = buildCharacter('skeleton', 0, { model: 'skel_minion' }); } catch (e) { ch = buildCharacter('warrior', 0, { model: 'proc' }); }
    for (const k of ['weapon', 'offhand']) if (ch.parts[k]) ch.parts[k].visible = false;
    ch.root.scale.setScalar(0.66);
    // поднос с чашкой
    const tray = prop([{ g: new THREE.CylinderGeometry(0.16, 0.16, 0.02, 14), c: 0xc8c0d0 }, { g: new THREE.CylinderGeometry(0.04, 0.035, 0.06, 10), c: 0xffffff, p: [0.03, 0.04, 0] }, { g: new THREE.TorusGeometry(0.02, 0.006, 6, 10), c: 0xffffff, p: [0.075, 0.045, 0] }], 0.006);
    tray.position.set(0, 0.95, 0.2); ch.root.add(tray);
    g.scene.add(ch.root);
    this.butler = { ch, t: 0, say: 6, home: new THREE.Vector3(2.7, 0, 6.4), hide: new THREE.Vector3(2.4, 0, 10.3), pos: new THREE.Vector3(2.7, 0, 6.4), hitCd: 0, walk: 0 };
    ch.root.position.copy(this.butler.home);
  }
  butlerSay(text, big = false) {
    const g = this.game, B = this.butler;
    if (big) g.hud.say(BUTLER, text, 3.6);
    if (!this.room) g.fx.text(B.ch.root.position, text, { bubble: true, size: 0.32, life: 3.2, follow: B.ch.root, off: 1.35 });
  }

  // ===== КОМНАТЫ =====
  buildBedroom(R) {
    const g = R.group;
    // кровать с балдахином
    const bed = new THREE.Group(); bed.position.set(-2.7, 0, -2.9); g.add(bed);
    const frameM = toon(0x2a1630), sheet = toon(0x5a1a8a), pillow = toon(0xe8d8f0);
    const base = mesh(new THREE.BoxGeometry(2.4, 0.5, 3.0), frameM, 0.02); base.position.y = 0.25; bed.add(base);
    const mat = mesh(new THREE.BoxGeometry(2.3, 0.25, 2.9), sheet, 0.02); mat.position.y = 0.62; bed.add(mat);
    for (const x of [-0.6, 0.6]) { const p = mesh(new THREE.BoxGeometry(0.8, 0.2, 0.45), pillow, 0.015); p.position.set(x, 0.85, -1.15); bed.add(p); }
    for (const [x, z] of [[-1.15, -1.45], [1.15, -1.45], [-1.15, 1.45], [1.15, 1.45]]) { const p = mesh(new THREE.CylinderGeometry(0.07, 0.08, 3.0, 8), frameM, 0.015); p.position.set(x, 1.5, z); bed.add(p); }
    const can = mesh(new THREE.BoxGeometry(2.5, 0.12, 3.1), toon(0x3a0a5a), 0.02); can.position.y = 3.0; bed.add(can);
    const hb = mesh(new THREE.BoxGeometry(2.4, 1.6, 0.15), frameM, 0.02); hb.position.set(0, 1.1, -1.48); bed.add(hb);
    for (const x of [-0.7, 0.7]) { const horn = mesh(new THREE.ConeGeometry(0.1, 0.5, 8), toon(0xd8c8a0), 0.01); horn.position.set(x, 2.05, -1.48); horn.rotation.z = x > 0 ? -0.4 : 0.4; bed.add(horn); }
    for (const o of [base, mat, hb, can]) this.breakable(R, o, 'wood', o === base ? 240 : 120);
    this.solid(R, -2.7, -2.9, 1.25, 1.55, base);
    const bs = sign('Кровать', 'Матрас набит перьями грифона. Под подушкой — план захвата мира. Версия 47.', 1.2, 0.72, 'paper', { size: 34 });
    bs.position.set(-1.0, 1.4, -4.93); g.add(bs);
    // тапочки с рожками
    for (const sx of [-1, 1]) {
      const sl = prop([{ g: new THREE.BoxGeometry(0.16, 0.08, 0.32), c: 0x6a2a9a }, { g: new THREE.SphereGeometry(0.08, 10, 8), c: 0x7a3ab0, p: [0, 0.04, 0.1], s: [1, 0.6, 1] }, { g: new THREE.ConeGeometry(0.025, 0.12, 6), c: 0xf0e0c0, p: [-0.05, 0.1, 0.12], r: [0, 0, 0.5] }, { g: new THREE.ConeGeometry(0.025, 0.12, 6), c: 0xf0e0c0, p: [0.05, 0.1, 0.12], r: [0, 0, -0.5] }], 0.008);
      sl.position.set(-1.25 + sx * 0.12, 0.04, -1.1); sl.rotation.y = 0.2 * sx; g.add(sl);
    }
    const ss = sign('', 'Тапочки. Грозные.', 0.6, 0.18, 'paper', { size: 40 }); ss.rotation.x = -Math.PI / 2; ss.position.set(-1.25, 0.02, -0.7); g.add(ss);
    // шкаф
    const wr = mesh(new THREE.BoxGeometry(1.4, 2.8, 0.8), toon(0x2a1a22), 0.02); wr.position.set(4.25, 1.4, -3.4); g.add(wr);
    this.breakable(R, wr, 'wood', 200); this.solid(R, 4.25, -3.4, 0.75, 0.45, wr);
    const ws = sign('Гардероб', '12 одинаковых чёрных плащей. И один розовый — подарок, не спрашивай.', 1.0, 0.8, 'paper', { size: 30 });
    ws.position.set(3.53, 1.6, -3.4); ws.rotation.y = -Math.PI / 2; g.add(ws);
    // зеркало
    const mirror = sign('Свет мой зеркальце...', '...ты прекрасен. Ужасающе прекрасен. Рога сегодня особенно блестят.', 1.2, 1.9, 'glass', { size: 42, titleSize: 48 });
    mirror.position.set(-4.93, 1.8, 1.4); mirror.rotation.y = Math.PI / 2; g.add(mirror);
    const mf = mesh(new THREE.BoxGeometry(0.08, 2.1, 1.4), toon(0x8a6a20), 0.01); mf.position.set(-4.98, 1.8, 1.4); g.add(mf);
    // список дел и календарь
    const todo = sign('Дела на сегодня', '1. Захватить мир\n2. Купить новые тапки (эти съела крыса)\n3. Покормить крысу\n4. Разобраться с пророчеством — перенесено на завтра\n5. Улыбаться героям перед боем', 1.3, 1.3, 'paper', { size: 30, left: true });
    todo.position.set(4.93, 1.8, 0.6); todo.rotation.y = -Math.PI / 2; g.add(todo);
    const cal = sign('Календарь', 'Дней без героев:\n0', 0.9, 0.9, 'paper', { size: 52 });
    cal.position.set(1.6, 2.0, -4.93); g.add(cal);
    // ковёр, тумбочка со свечой
    const rug = new THREE.Mesh(new THREE.CircleGeometry(1.4, 24), toon(0x4a1070)); rug.rotation.x = -Math.PI / 2; rug.position.set(0.8, 0.01, 0.3); g.add(rug);
    const ns = mesh(new THREE.BoxGeometry(0.6, 0.6, 0.5), toon(0x2a1630), 0.015); ns.position.set(-0.9, 0.3, -4.4); g.add(ns); this.breakable(R, ns, 'wood', 60); this.solid(R, -0.9, -4.4, 0.32, 0.27, ns);
    const candle = mesh(new THREE.CylinderGeometry(0.04, 0.04, 0.18, 8), toon(0xf0e8d0), 0); candle.position.set(-0.9, 0.69, -4.4); g.add(candle);
    R.flames = [new THREE.Vector3(R.cx - 0.9, 0.82, R.cz - 4.4)];
    // Мистер Пушистик — плюшевый дракончик, его можно взять и бросить в героев
    this.addProp(R, () => ({ mesh: prop([{ g: new THREE.SphereGeometry(0.2, 12, 10), c: 0xb070e0 }, { g: new THREE.SphereGeometry(0.13, 12, 10), c: 0xc890f0, p: [0, 0.24, 0.04] }, { g: new THREE.SphereGeometry(0.03, 6, 6), c: 0x101010, p: [-0.05, 0.27, 0.15] }, { g: new THREE.SphereGeometry(0.03, 6, 6), c: 0x101010, p: [0.05, 0.27, 0.15] }, { g: new THREE.ConeGeometry(0.04, 0.12, 6), c: 0xffe0a0, p: [-0.07, 0.36, 0], r: [0, 0, 0.4] }, { g: new THREE.ConeGeometry(0.04, 0.12, 6), c: 0xffe0a0, p: [0.07, 0.36, 0], r: [0, 0, -0.4] }, { g: new THREE.ConeGeometry(0.12, 0.25, 4), c: 0x8a40c0, p: [0, 0.06, -0.2], r: [-1.2, 0, 0] }, { g: new THREE.BoxGeometry(0.3, 0.02, 0.14), c: 0x9a50d0, p: [-0.2, 0.12, -0.04], r: [0, 0, 0.5] }, { g: new THREE.BoxGeometry(0.3, 0.02, 0.14), c: 0x9a50d0, p: [0.2, 0.12, -0.04], r: [0, 0, -0.5] }], 0.01), radius: 0.24, mass: 0.6, label: 'Мистер Пушистик', mat: 'wood' }), -2.4, -3.3, { y: 0.98, rot: 0.3, squeak: true, hp: 999 });
  }

  buildTreasury(R) {
    const g = R.group;
    const goldM = toon(0xffc030), coinM = toon(0xffd860);
    for (const [x, z, s] of [[-3.3, -3.4, 1.4], [3.4, -3.6, 1.1], [-3.8, 0.6, 0.9], [3.8, 1.8, 0.8]]) {
      const pile = mesh(new THREE.ConeGeometry(1.0 * s, 0.9 * s, 14), goldM, 0.02); pile.position.set(x, 0.45 * s, z); g.add(pile);
      for (let i = 0; i < 6; i++) { const c = mesh(new THREE.CylinderGeometry(0.06, 0.06, 0.015, 10), coinM, 0); c.position.set(x + (Math.random() - 0.5) * 2 * s, 0.01, z + (Math.random() - 0.5) * 2 * s); g.add(c); }
      this.breakable(R, pile, 'metal', 90); this.solid(R, x, z, 0.8 * s, 0.8 * s, pile);
    }
    // стол и бумаги
    const desk = mesh(new THREE.BoxGeometry(2.4, 0.9, 1.0), toon(0x3a2216), 0.02); desk.position.set(0, 0.45, -3.7); g.add(desk);
    this.breakable(R, desk, 'wood', 160); this.solid(R, 0, -3.7, 1.25, 0.55, desk);
    for (let i = 0; i < 5; i++) { const p = new THREE.Mesh(new THREE.PlaneGeometry(0.3, 0.4), toon(0xe8dcc0)); p.rotation.set(-Math.PI / 2, 0, (Math.random() - 0.5) * 0.8); p.position.set(-0.8 + i * 0.4, 0.91, -3.7 + (Math.random() - 0.5) * 0.3); g.add(p); }
    const ink = mesh(new THREE.CylinderGeometry(0.06, 0.07, 0.1, 8), toon(0x101018), 0.01); ink.position.set(0.95, 0.95, -3.5); g.add(ink);
    const quill = mesh(new THREE.ConeGeometry(0.02, 0.4, 5), toon(0xf0f0ff), 0); quill.position.set(0.95, 1.12, -3.5); quill.rotation.z = 0.4; g.add(quill);
    const bill = sign('Счёт', 'Гильдия строителей. Ремонт ворот: 3-й раз за месяц. 500 золотых. Просим героев выбивать ворота аккуратнее.', 1.1, 0.95, 'paper', { size: 28 });
    bill.position.set(-1.3, 2.1, -4.93); g.add(bill);
    const comp = sign('Жалоба', 'От Гильдии авантюристов: «В вашем подземелье слишком много подземелья и слишком мало выживших».', 1.1, 0.95, 'paper', { size: 28 });
    comp.position.set(0, 2.25, -4.93); g.add(comp);
    this.reportSign = sign('Отчёт', '', 1.1, 0.95, 'paper', { size: 28 });
    this.reportSign.position.set(1.3, 2.1, -4.93); g.add(this.reportSign);
    // автопортрет
    const portrait = canvasTex(256, 320, (c, w, h) => {
      const gr = c.createLinearGradient(0, 0, 0, h); gr.addColorStop(0, '#3a1060'); gr.addColorStop(1, '#0a0410'); c.fillStyle = gr; c.fillRect(0, 0, w, h);
      c.fillStyle = '#1a0a24'; c.beginPath(); c.ellipse(128, 150, 60, 72, 0, 0, 7); c.fill(); c.fillRect(48, 210, 160, 120);
      c.fillStyle = '#e8d8b0'; c.beginPath(); c.moveTo(80, 100); c.lineTo(50, 30); c.lineTo(100, 90); c.fill(); c.beginPath(); c.moveTo(176, 100); c.lineTo(206, 30); c.lineTo(156, 90); c.fill();
      c.fillStyle = '#e080ff'; c.shadowColor = '#c040ff'; c.shadowBlur = 16; c.fillRect(98, 140, 20, 8); c.fillRect(138, 140, 20, 8);
      c.shadowBlur = 0; c.strokeStyle = '#c8a030'; c.lineWidth = 14; c.strokeRect(7, 7, w - 14, h - 14);
    });
    const pf = new THREE.Mesh(new THREE.PlaneGeometry(1.4, 1.75), new THREE.MeshBasicMaterial({ map: portrait })); pf.position.set(-4.93, 2.2, -0.8); pf.rotation.y = Math.PI / 2; g.add(pf);
    const pc = sign('', 'Автопортрет. Скромный. Художник был отпущен (из пасти мимика).', 1.3, 0.38, 'gold', { size: 34 }); pc.position.set(-4.93, 1.1, -0.8); pc.rotation.y = Math.PI / 2; g.add(pc);
    // мимик
    const chest = new THREE.Group(); chest.position.set(2.6, 0, -0.2); chest.rotation.y = -0.6; g.add(chest);
    const cb = mesh(new THREE.BoxGeometry(1.0, 0.6, 0.65), toon(0x6a3a1a), 0.02); cb.position.y = 0.3; chest.add(cb);
    const lidP = new THREE.Group(); lidP.position.set(0, 0.6, -0.32); chest.add(lidP);
    const lid = mesh(new THREE.BoxGeometry(1.0, 0.2, 0.65), toon(0x7a4a22), 0.02); lid.position.set(0, 0.1, 0.32); lidP.add(lid);
    const teeth = [];
    for (let i = 0; i < 7; i++) { const t = mesh(new THREE.ConeGeometry(0.04, 0.12, 4), toon(0xf8f0e0), 0); t.position.set(-0.4 + i * 0.133, 0.58, 0.3); t.rotation.x = Math.PI; chest.add(t); teeth.push(t); }
    const tongue = mesh(new THREE.BoxGeometry(0.3, 0.04, 0.4), toon(0xd04060), 0); tongue.position.set(0, 0.55, 0.05); chest.add(tongue);
    const eye = new THREE.Mesh(new THREE.SphereGeometry(0.05, 8, 6), new THREE.MeshBasicMaterial({ color: 0xffe060 })); eye.position.set(-0.2, 0.3, 0.33); chest.add(eye); const eye2 = eye.clone(); eye2.position.x = 0.2; chest.add(eye2);
    for (const o of [cb, lid]) this.breakable(R, o, 'wood', 150);
    this.solid(R, 2.6, -0.2, 0.6, 0.6, cb);
    const ms = sign('', 'Обычный сундук. Не мимик.', 0.8, 0.25, 'paper', { size: 40 }); ms.position.set(2.6, 0.02, 0.6); ms.rotation.x = -Math.PI / 2; g.add(ms);
    this.mimic = { R, chest, lidP, cb, t: 0, bite: 0, line: 0, cd: 0, at: new THREE.Vector3(R.cx + 2.6, 0, R.cz - 0.2) };
    // запасная корона на подушке
    const cush = mesh(new THREE.BoxGeometry(0.6, 0.18, 0.6), toon(0x8a1a3a), 0.015); cush.position.set(-1.8, 0.95, 1.8); g.add(cush);
    const stand = mesh(new THREE.CylinderGeometry(0.18, 0.25, 0.86, 8), toon(0x4a3a5a), 0.015); stand.position.set(-1.8, 0.43, 1.8); g.add(stand);
    this.breakable(R, stand, 'stone', 80, { falls: [{ mesh: cush, mat: 'wood', groundY: 0.1 }] }); this.solid(R, -1.8, 1.8, 0.3, 0.3, stand);
    this.addProp(R, () => ({ mesh: prop([{ g: new THREE.CylinderGeometry(0.17, 0.15, 0.1, 12, 1, true), c: 0xffc830 }, { g: new THREE.ConeGeometry(0.04, 0.12, 4), c: 0xffd040, p: [0.15, 0.1, 0] }, { g: new THREE.ConeGeometry(0.04, 0.12, 4), c: 0xffd040, p: [-0.15, 0.1, 0] }, { g: new THREE.ConeGeometry(0.04, 0.12, 4), c: 0xffd040, p: [0, 0.1, 0.15] }, { g: new THREE.ConeGeometry(0.04, 0.12, 4), c: 0xffd040, p: [0, 0.1, -0.15] }, { g: new THREE.OctahedronGeometry(0.04), c: 0xc040ff, p: [0, 0.03, 0.16] }], 0.008), radius: 0.18, mass: 0.8, label: 'Корона (запасная)', mat: 'metal' }), -1.8, 1.8, { y: 1.1, hp: 999 });
    const cs = sign('', 'Корона (запасная). Основную украл герой. Опять.', 0.9, 0.3, 'gold', { size: 34 }); cs.position.set(-1.8, 0.5, 2.14); g.add(cs);
    // мешки с золотом можно швырять
    for (const [x, z] of [[1.6, 2.4], [2.3, 2.8], [-3.0, 3.0]]) this.addProp(R, () => ({ mesh: prop([{ g: new THREE.SphereGeometry(0.22, 10, 8), c: 0x8a6a3a, s: [1, 0.85, 1] }, { g: new THREE.CylinderGeometry(0.06, 0.1, 0.12, 8), c: 0x7a5a2a, p: [0, 0.2, 0] }, { g: new THREE.CylinderGeometry(0.05, 0.05, 0.01, 8), c: 0xffd040, p: [0, 0.27, 0] }], 0.01), radius: 0.24, mass: 2.5, label: 'Мешок золота', mat: 'wood' }), x, z);
    R.flames = [new THREE.Vector3(R.cx + 0.95, 1.3, R.cz - 3.5)];
  }

  buildForge(R) {
    const g = R.group;
    // горн
    const fm = toon(0x3a2a2a);
    const fb = mesh(new THREE.BoxGeometry(2.4, 1.0, 1.8), fm, 0.03); fb.position.set(-3.7, 0.5, -3.5); g.add(fb);
    const back = mesh(new THREE.BoxGeometry(2.4, 2.0, 0.5), fm, 0.03); back.position.set(-3.7, 2.0, -4.2); g.add(back);
    const hood = mesh(new THREE.CylinderGeometry(0.5, 1.3, 1.2, 4), fm, 0.03); hood.position.set(-3.7, 3.5, -3.6); hood.rotation.y = Math.PI / 4; g.add(hood);
    const coals = new THREE.Mesh(new THREE.BoxGeometry(1.8, 0.1, 1.2), new THREE.MeshBasicMaterial({ color: 0xff6020 })); coals.position.set(-3.7, 1.04, -3.3); g.add(coals);
    this.solid(R, -3.7, -3.5, 1.25, 0.95, fb);
    this.breakable(R, back, 'stone', 300); this.breakable(R, hood, 'stone', 200);
    this.fire = new THREE.Vector3(R.cx - 3.7, 1.35, R.cz - 3.3);
    const fs = sign('Горн', 'Подержи клинок в огне — закалишь: урон ×1.5 до конца следующей волны.', 1.4, 0.7, 'wood', { size: 30 });
    fs.position.set(-1.8, 2.2, -4.93); g.add(fs);
    // наковальня
    const anvil = prop([{ g: new THREE.BoxGeometry(0.4, 0.5, 0.3), c: 0x3a3a44, p: [0, 0.25, 0] }, { g: new THREE.BoxGeometry(0.9, 0.22, 0.36), c: 0x4a4a56, p: [0, 0.61, 0] }, { g: new THREE.ConeGeometry(0.14, 0.35, 8), c: 0x4a4a56, p: [0.6, 0.61, 0], r: [0, 0, -Math.PI / 2] }], 0.02);
    anvil.position.set(-0.6, 0, -2.4); g.add(anvil); this.breakable(R, anvil, 'metal', 220); this.solid(R, -0.6, -2.4, 0.5, 0.25, anvil);
    const hammer = prop([{ g: new THREE.CylinderGeometry(0.02, 0.02, 0.4, 6), c: 0x5a3a20 }, { g: new THREE.BoxGeometry(0.15, 0.08, 0.08), c: 0x6a6a78, p: [0, 0.2, 0] }], 0.008);
    hammer.position.set(-0.4, 0.76, -2.4); hammer.rotation.z = Math.PI / 2; g.add(hammer);
    // точильный круг
    const gs = new THREE.Group(); gs.position.set(1.8, 0, -4.0); g.add(gs);
    const gbase = mesh(new THREE.BoxGeometry(0.9, 0.7, 0.5), toon(0x4a2c18), 0.02); gbase.position.y = 0.35; gs.add(gbase);
    const wheel = mesh(new THREE.CylinderGeometry(0.42, 0.42, 0.14, 18), toon(0x8a8090), 0.015); wheel.rotation.z = Math.PI / 2; wheel.position.y = 1.0; gs.add(wheel);
    this.wheel = wheel; this.breakable(R, gbase, 'wood', 100); this.solid(R, 1.8, -4.0, 0.5, 0.3, gbase);
    // стойка с оружием (украшение)
    const rack = mesh(new THREE.BoxGeometry(0.2, 0.15, 3.4), toon(0x3a2216), 0.015); rack.position.set(5.3, 2.2, -0.5); g.add(rack);
    [...WEAPONS, ...LOOSE_WEAPONS].slice(0, 7).forEach((d, i) => {
      const m = buildWeaponMesh(d); m.position.set(5.25, 1.6, -2.0 + i * 0.5); m.rotation.set(0, 0, 0); m.scale.setScalar(0.85); g.add(m);
    });
    const rs = sign('Стойка', 'Запасное оружие. Не трогать — это на чёрный день. Каждый день чёрный.', 1.3, 0.55, 'wood', { size: 30 });
    rs.position.set(5.43, 3.05, -0.5); rs.rotation.y = -Math.PI / 2; g.add(rs);
    // чучело героя
    const dum = new THREE.Group(); dum.position.set(1.8, 0, 0.6); g.add(dum);
    const post = mesh(new THREE.CylinderGeometry(0.06, 0.08, 1.5, 8), toon(0x5a3a20), 0.015); post.position.y = 0.75; dum.add(post);
    const body = mesh(new THREE.CylinderGeometry(0.28, 0.24, 0.75, 10), toon(0xc8a850), 0.02); body.position.y = 1.2; dum.add(body);
    const arms = mesh(new THREE.CylinderGeometry(0.06, 0.06, 1.2, 8), toon(0xc8a850), 0.015); arms.rotation.z = Math.PI / 2; arms.position.y = 1.4; dum.add(arms);
    const head = mesh(new THREE.SphereGeometry(0.2, 12, 10), toon(0xe8d8a0), 0.015); head.position.y = 1.78; dum.add(head);
    const hair = mesh(new THREE.ConeGeometry(0.22, 0.25, 8), toon(0xffe060), 0.01); hair.position.y = 1.95; dum.add(hair);
    const cape = new THREE.Mesh(new THREE.PlaneGeometry(0.6, 0.9), toon(0xf4f6ff, { side: THREE.DoubleSide })); cape.position.set(0, 1.15, -0.27); dum.add(cape);
    this.breakable(R, body, 'wood', 160, { falls: [{ mesh: head, mat: 'wood', groundY: 0.2 }, { mesh: hair, mat: 'wood', groundY: 0.1 }, { mesh: arms, mat: 'wood', groundY: 0.06 }] });
    this.breakable(R, head, 'wood', 50, { falls: [{ mesh: hair, mat: 'wood', groundY: 0.1 }] });
    this.solid(R, 1.8, 0.6, 0.25, 0.25, post);
    const ds = sign('Чучело Героя пророчества', 'Тренировочное. Пятьдесят третье по счёту.', 1.2, 0.5, 'paper', { size: 32, titleSize: 36 });
    ds.position.set(1.8, 0.02, 1.5); ds.rotation.x = -Math.PI / 2; g.add(ds);
    // ведро и бочка с водой — можно бросать
    this.addProp(R, () => { const m = this.game.gore.barrel(); return { ...m, mat: 'wood' }; }, -1.8, 1.8);
    this.addProp(R, () => ({ mesh: prop([{ g: new THREE.CylinderGeometry(0.17, 0.13, 0.3, 10), c: 0x6a6a78 }, { g: new THREE.TorusGeometry(0.16, 0.01, 4, 12), c: 0x3a3a44, p: [0, 0.17, 0], r: [Math.PI / 2, 0, 0] }], 0.01), radius: 0.18, mass: 1, label: 'Ведро', mat: 'metal' }), -2.4, 0.9);
    R.flames = [];
  }

  buildKitchen(R) {
    const g = R.group;
    // котёл
    const pot = mesh(new THREE.SphereGeometry(0.85, 16, 12, 0, Math.PI * 2, Math.PI * 0.35, Math.PI * 0.65), toon(0x1a1a22, { side: THREE.DoubleSide }), 0.02);
    pot.position.set(0, 0.95, -2.6); g.add(pot);
    const soup = new THREE.Mesh(new THREE.CircleGeometry(0.75, 20), new THREE.MeshBasicMaterial({ color: 0x70e060 })); soup.rotation.x = -Math.PI / 2; soup.position.set(0, 1.35, -2.6); g.add(soup);
    for (const a of [0, 2.1, 4.2]) { const leg = mesh(new THREE.CylinderGeometry(0.05, 0.05, 0.6, 6), toon(0x1a1a22), 0.01); leg.position.set(Math.sin(a) * 0.6, 0.3, -2.6 + Math.cos(a) * 0.6); g.add(leg); }
    this.solid(R, 0, -2.6, 0.85, 0.85, pot);
    this.breakable(R, pot, 'metal', 400);
    this.cauldron = { at: new THREE.Vector3(R.cx, 1.3, R.cz - 2.6), soup, t: 0 };
    const cs = sign('Котёл', 'Брось сюда что угодно — сварю. Восстанавливает ману и здоровье.', 1.2, 0.6, 'wood', { size: 30 });
    cs.position.set(0, 2.6, -4.93); g.add(cs);
    const menu = sign('Меню недели', 'Пн — похлёбка из драконьих хвостиков\nВт — пирог с паутиной\nСр — грибы подземелья (светятся не все)\nЧт — «Сюрприз некроманта»\nПт — что приползёт\nСб — пир в честь себя\nВс — разгрузочный день: только души', 1.6, 1.6, 'paper', { size: 30, left: true });
    menu.position.set(-4.93, 2.0, -1.0); menu.rotation.y = Math.PI / 2; g.add(menu);
    // стол на одного
    const table = mesh(new THREE.BoxGeometry(1.6, 0.85, 1.0), toon(0x4a2c18), 0.02); table.position.set(3.0, 0.42, 0.6); g.add(table);
    const chair = mesh(new THREE.BoxGeometry(0.6, 1.5, 0.6), toon(0x3a2216), 0.02); chair.position.set(3.0, 0.75, 1.55); g.add(chair);
    this.breakable(R, table, 'wood', 140); this.breakable(R, chair, 'wood', 80);
    this.solid(R, 3.0, 0.6, 0.85, 0.55, table); this.solid(R, 3.0, 1.55, 0.32, 0.32, chair);
    const plate = mesh(new THREE.CylinderGeometry(0.2, 0.18, 0.03, 14), toon(0xf0f0f0), 0.005); plate.position.set(3.0, 0.87, 0.75); g.add(plate);
    const ts = sign('', 'Стол на одного. Гостей не ждём, гости сами приходят.', 1.0, 0.3, 'paper', { size: 32 }); ts.position.set(3.0, 0.02, -0.25); ts.rotation.x = -Math.PI / 2; g.add(ts);
    // полка с банками
    const shelf = mesh(new THREE.BoxGeometry(0.4, 0.08, 2.6), toon(0x3a2216), 0.01); shelf.position.set(4.8, 1.7, -2.6); g.add(shelf);
    const jars = [['Сушёные глаза', 0x9ad0ff], ['Соль', 0xffffff], ['Слизь (свежая)', 0x80ff60], ['Не открывать', 0xff6080]];
    jars.forEach(([n, c], i) => { const j = mesh(new THREE.CylinderGeometry(0.13, 0.13, 0.35, 10), toon(c, { transparent: true, opacity: 0.85 }), 0.01); j.position.set(4.8, 1.92, -3.6 + i * 0.6); g.add(j); this.breakable(R, j, 'crystal', 10); });
    const js = sign('', 'Сушёные глаза · Соль · Слизь (свежая) · Не открывать', 2.4, 0.22, 'paper', { size: 30 }); js.position.set(4.93, 1.48, -2.6); js.rotation.y = -Math.PI / 2; g.add(js);
    // овощи и прочее — на столе, бросать в котёл или в героев
    const veg = [
      () => ({ mesh: prop([{ g: new THREE.SphereGeometry(0.2, 12, 8), c: 0xff8a20, s: [1, 0.8, 1] }, { g: new THREE.CylinderGeometry(0.02, 0.03, 0.08, 6), c: 0x3a6a20, p: [0, 0.18, 0] }], 0.01), radius: 0.2, mass: 1.5, label: 'Тыква' }),
      () => ({ mesh: prop([{ g: new THREE.SphereGeometry(0.15, 10, 8), c: 0x80c050 }, { g: new THREE.SphereGeometry(0.155, 10, 8), c: 0x60a040, s: [1, 0.6, 1] }], 0.01), radius: 0.16, mass: 0.8, label: 'Капуста' }),
      () => ({ mesh: prop([{ g: new THREE.CapsuleGeometry(0.07, 0.25, 4, 8), c: 0xc88a40, r: [0, 0, Math.PI / 2] }], 0.01), radius: 0.14, mass: 0.4, label: 'Батон' }),
      () => ({ mesh: prop([{ g: new THREE.CylinderGeometry(0.08, 0.12, 0.26, 10), c: 0x8a5a3a }, { g: new THREE.TorusGeometry(0.06, 0.015, 6, 10), c: 0x8a5a3a, p: [0.12, 0.02, 0], r: [0, 0, 0] }], 0.01), radius: 0.14, mass: 0.7, label: 'Кувшин' }),
    ];
    veg.forEach((mk, i) => this.addProp(R, () => ({ ...mk(), mat: i === 3 ? 'crystal' : 'wood' }), 2.5 + i * 0.32, 0.45 + (i % 2) * 0.25, { y: 0.85 + 0.15, hp: 20 }));
    this.addProp(R, () => { const m = this.game.gore.crate(); return { ...m, mat: 'wood' }; }, -3.4, 2.4);
    this.addProp(R, () => { const m = this.game.gore.barrel(); return { ...m, mat: 'wood' }; }, -3.9, 1.4);
    R.flames = [new THREE.Vector3(R.cx, 0.15, R.cz - 2.6)];
  }

  buildCellar(R) {
    const g = R.group;
    // две камеры с решётками вдоль задней стены
    this.captives = [];
    const lines = [['Выпусти! Я больше не буду!', 'Я тут с прошлой пятницы...', 'А обед будет?'], ['Пророчество тебя победит!', '...но не сегодня, да?', 'Можно мне хотя бы подушку?']];
    [-3.0, 0.6].forEach((x, i) => {
      const bars = [];
      for (let k = 0; k < 9; k++) bars.push({ g: new THREE.CylinderGeometry(0.035, 0.035, 2.4, 6), c: 0x3a3a44, p: [-1.2 + k * 0.3, 1.2, 0] });
      bars.push({ g: new THREE.BoxGeometry(2.6, 0.08, 0.08), c: 0x2a2a30, p: [0, 2.35, 0] }, { g: new THREE.BoxGeometry(2.6, 0.08, 0.08), c: 0x2a2a30, p: [0, 0.3, 0] });
      const bm = prop(bars, 0.008); bm.position.set(x, 0, -3.0); g.add(bm);
      for (const sx of [-1, 1]) { const wl = mesh(new THREE.BoxGeometry(0.3, R.h, 2.0), toon(0x2a2e2a), 0.02); wl.position.set(x + sx * 1.45, R.h / 2, -4.0); g.add(wl); }
      this.solid(R, x, -3.0, 1.3, 0.12, bm);
      const ch = buildCharacter(i ? 'priest' : 'warrior', i, { model: 'proc' });
      for (const k of ['weapon', 'offhand']) if (ch.parts[k]) ch.parts[k].visible = false;
      ch.root.scale.setScalar(0.66); ch.root.position.set(R.cx + x, 0, R.cz - 4.0); ch.setFace && ch.setFace('scared');
      this.game.scene.add(ch.root);
      const C = { R, ch, home: ch.root.position.clone(), free: false, gone: false, t: Math.random() * 5, lines: lines[i], li: 0, say: 3 + i * 4, bars: bm };
      this.captives.push(C);
      this.breakable(R, bm, 'metal', 70, { onBreak: () => this.freeCaptive(C) });
      const s = sign('Камера ' + (i + 1), i ? 'Жрица. Пыталась исцелить Повелителя. Без спроса.' : 'Рыцарь. Вызвал Повелителя на дуэль. Проиграл камню-ножницам-бумаге.', 1.2, 0.55, 'paper', { size: 28 });
      s.position.set(x, 2.65, -2.9); if (R.h < 3.3) s.position.y = 2.75; s.scale.setScalar(0.8); g.add(s);
    });
    // бочки «Слёзы героев»
    for (const [x, z] of [[5.2, -4.2], [5.2, -3.4], [4.4, -4.2]]) {
      const b = this.game.gore.barrel().mesh; b.scale.setScalar(1.7); b.position.set(x, 0.53, z); g.add(b); this.breakable(R, b, 'wood', 60); this.solid(R, x, z, 0.45, 0.45, b);
    }
    const bs = sign('Слёзы героев', 'Урожай 1247 года. Выдержка — до следующего пророчества.', 1.2, 0.6, 'wood', { size: 28 });
    bs.position.set(5.93, 2.0, -3.6); bs.rotation.y = -Math.PI / 2; g.add(bs);
    this.addProp(R, () => { const m = this.game.gore.barrel(); return { ...m, mat: 'wood' }; }, 4.6, -1.8);
    this.addProp(R, () => { const m = this.game.gore.crate(); return { ...m, mat: 'wood' }; }, 3.8, -1.2);
    this.addProp(R, () => { const m = this.game.gore.rock(); return { ...m, mat: 'stone' }; }, -4.8, 1.8);
    // прикованный скелет-стажёр
    let sk;
    try { sk = buildCharacter('skeleton', 0, { model: 'skel_minion' }); } catch (e) { sk = null; }
    if (sk) {
      for (const k of ['weapon', 'offhand']) if (sk.parts[k]) sk.parts[k].visible = false;
      sk.root.scale.setScalar(0.66); sk.root.position.set(R.cx - 5.6, 0, R.cz + 1.0); sk.root.rotation.y = Math.PI / 2;
      animate(sk, { cheer: true, t: 0 });
      this.game.scene.add(sk.root); this.intern = sk;
    }
    for (const y of [1.6]) for (const dz of [-0.35, 0.35]) { const ch = mesh(new THREE.TorusGeometry(0.06, 0.015, 6, 10), toon(0x3a3a44), 0); ch.position.set(-5.93, y, 1.0 + dz); ch.rotation.y = Math.PI / 2; g.add(ch); }
    const is = sign('Стажёр', 'Спросил про отпуск.', 0.9, 0.4, 'paper', { size: 36 }); is.position.set(-5.93, 2.45, 1.0); is.rotation.y = Math.PI / 2; g.add(is);
    // книга жалоб
    const lec = mesh(new THREE.BoxGeometry(0.5, 1.0, 0.4), toon(0x3a2216), 0.015); lec.position.set(-2.6, 0.5, 2.6); lec.rotation.y = 0.4; g.add(lec);
    const book = mesh(new THREE.BoxGeometry(0.5, 0.06, 0.36), toon(0x6a1a2a), 0.01); book.position.set(-2.6, 1.05, 2.6); book.rotation.set(-0.3, 0.4, 0); g.add(book);
    this.breakable(R, lec, 'wood', 60, { falls: [{ mesh: book, mat: 'wood', groundY: 0.05 }] }); this.solid(R, -2.6, 2.6, 0.3, 0.3, lec);
    const ks = sign('Книга жалоб', 'Жалоб: 0. Жалобщиков: тоже 0. Совпадение?', 0.9, 0.5, 'paper', { size: 32 }); ks.position.set(-2.6, 1.5, 2.95); ks.rotation.y = 0.4 + Math.PI; g.add(ks);
    // крыса (появится, когда загрузятся модели существ)
    this.rat = { R, ch: null, t: 0 };
    R.flames = [new THREE.Vector3(R.cx - 5.8, 2.0, R.cz - 1.5), new THREE.Vector3(R.cx + 5.8, 2.0, R.cz + 1.5)];
    for (const f of R.flames) { const t = mesh(new THREE.CylinderGeometry(0.04, 0.06, 0.4, 6), toon(0x3a2216), 0.01); t.position.set(f.x - R.cx, f.y - 0.25, f.z - R.cz); g.add(t); }
  }
  freeCaptive(C) {
    if (C.free) return;
    C.free = true; C.t = 0;
    C.ch.setFace && C.ch.setFace('normal');
    this.game.fx.text(C.ch.root.position, 'Свобода!.. А куда идти?', { bubble: true, size: 0.3, life: 2.5, follow: C.ch.root, off: 1.2 });
  }

  buildTrophy(R) {
    const g = R.group;
    const fallen = [
      ['Сэр Храбрец III', 'Пал от тапка. Тапок цел.'],
      ['Лучница Эльза', 'Промахнулась. Один раз, но вовремя.'],
      ['Маг Бобур', 'Телепортировался в стену. Стена цела.'],
      ['Паладин Гена', 'Забыл щит. И меч. И зачем пришёл.'],
      ['Жрица Мира', 'Исцелила не того.'],
      ['Бард Лютик', 'Пел. Долго. Очень долго.'],
    ];
    fallen.forEach(([n, d], i) => {
      const side = i < 3 ? -1 : 1, k = i % 3;
      const s = sign(n, d, 1.3, 0.75, 'gold', { size: 30, titleSize: 44 });
      s.position.set(side * 5.93, 2.4, -3.0 + k * 2.4); s.rotation.y = -side * Math.PI / 2; g.add(s);
      // трофей под табличкой
      const ped = mesh(new THREE.BoxGeometry(0.5, 1.1, 0.5), toon(0x3a2a4a), 0.015); ped.position.set(side * 5.55, 0.55, -3.0 + k * 2.4); g.add(ped);
      const items = [
        [{ g: new THREE.BoxGeometry(0.24, 0.08, 0.36), c: 0x7a3a9a }], // тапок
        [{ g: new THREE.TorusGeometry(0.16, 0.012, 4, 16, Math.PI), c: 0x8a5a2a, r: [0, 0, Math.PI / 2] }], // лук
        [{ g: new THREE.ConeGeometry(0.16, 0.4, 10), c: 0x2a50c0 }, { g: new THREE.CylinderGeometry(0.24, 0.24, 0.02, 12), c: 0x2a50c0, p: [0, -0.2, 0] }], // шляпа
        [{ g: new THREE.SphereGeometry(0.16, 10, 8, 0, Math.PI * 2, 0, Math.PI / 2), c: 0xa0a8b8 }], // шлем
        [{ g: new THREE.TorusGeometry(0.1, 0.02, 6, 14), c: 0xffe060, r: [Math.PI / 2, 0, 0] }], // нимб
        [{ g: new THREE.BoxGeometry(0.2, 0.3, 0.06), c: 0x8a5a2a }, { g: new THREE.CylinderGeometry(0.015, 0.015, 0.35, 5), c: 0x5a3a20, p: [0, 0.3, 0] }], // лютня
      ][i];
      const tr = prop(items, 0.008); tr.position.set(side * 5.55, 1.3, -3.0 + k * 2.4); g.add(tr);
      this.breakable(R, ped, 'stone', 80, { falls: [{ mesh: tr, mat: 'wood', groundY: 0.08 }] }); this.solid(R, side * 5.55, -3.0 + k * 2.4, 0.3, 0.3, ped);
    });
    // статуя Повелителя
    const st = new THREE.Group(); st.position.set(0, 0, -3.4); g.add(st);
    const sm = toon(0x7a7088);
    const ped = mesh(new THREE.BoxGeometry(1.6, 0.8, 1.6), toon(0x4a3a5a), 0.02); ped.position.y = 0.4; st.add(ped);
    const body = mesh(new THREE.CylinderGeometry(0.45, 0.65, 1.8, 10), sm, 0.02); body.position.y = 1.7; st.add(body);
    const head = mesh(new THREE.SphereGeometry(0.35, 12, 10), sm, 0.02); head.position.y = 2.85; st.add(head);
    const horns = prop([{ g: new THREE.ConeGeometry(0.08, 0.5, 8), c: 0x7a7088, p: [-0.25, 0.3, 0], r: [0, 0, 0.5] }, { g: new THREE.ConeGeometry(0.08, 0.5, 8), c: 0x7a7088, p: [0.25, 0.3, 0], r: [0, 0, -0.5] }], 0.015); horns.position.y = 2.85; st.add(horns);
    const arm = mesh(new THREE.CylinderGeometry(0.1, 0.1, 1.0, 8), sm, 0.015); arm.position.set(0.55, 2.4, 0); arm.rotation.z = -0.6; st.add(arm);
    this.breakable(R, body, 'stone', 260, { falls: [{ mesh: head, mat: 'stone', groundY: 0.3 }, { mesh: horns, mat: 'stone', groundY: 0.1 }, { mesh: arm, mat: 'stone', groundY: 0.1 }], onBreak: () => this.game.hud.toast('Третья статуя за неделю. Скульптор будет рад.') });
    this.breakable(R, head, 'stone', 80, { falls: [{ mesh: horns, mat: 'stone', groundY: 0.1 }] });
    this.breakable(R, ped, 'stone', 300);
    this.solid(R, 0, -3.4, 0.85, 0.85, ped);
    const ss = sign('Повелитель', 'В полный рост (почти). Скульптор попросил не уточнять.', 1.3, 0.5, 'gold', { size: 30 }); ss.position.set(0, 0.4, -2.58); g.add(ss);
    // пустая витрина
    const vit = mesh(new THREE.BoxGeometry(0.9, 1.0, 0.9), toon(0x3a2a4a), 0.015); vit.position.set(2.6, 0.5, 1.6); g.add(vit);
    const glass = new THREE.Mesh(new THREE.BoxGeometry(0.8, 0.8, 0.8), new THREE.MeshBasicMaterial({ color: 0xc0e0ff, transparent: true, opacity: 0.18, depthWrite: false })); glass.position.set(2.6, 1.4, 1.6); g.add(glass);
    this.breakable(R, glass, 'crystal', 15); this.breakable(R, vit, 'stone', 100); this.solid(R, 2.6, 1.6, 0.5, 0.5, vit);
    const vs = sign('', 'Место для головы Героя пророчества. Пока пусто.', 1.0, 0.32, 'gold', { size: 32 }); vs.position.set(2.6, 0.5, 2.06); g.add(vs);
    // летопись правления
    this.chronSign = sign('Летопись правления', '', 1.8, 1.6, 'stone', { size: 34, left: true, titleSize: 54 });
    this.chronSign.position.set(-2.4, 2.2, -4.93); g.add(this.chronSign);
    R.flames = [new THREE.Vector3(R.cx - 5.8, 3.4, R.cz + 1.8), new THREE.Vector3(R.cx + 5.8, 3.4, R.cz + 1.8)];
  }

  // ===== партия =====
  reset() {
    const g = this.game;
    this.room = null; this.fading = null; this.armed = true; this.since = 9;
    for (const R of this.rooms) R.group.visible = false;
    this.light.intensity = 0;
    this.spawnProps();
    for (const C of this.captives || []) { C.free = false; C.gone = false; C.ch.root.visible = true; C.ch.root.position.copy(C.home); C.ch.root.rotation.y = 0; C.ch.setFace && C.ch.setFace('scared'); }
    this.lever.pulled = false; this.lever.t = 0;
    const B = this.butler; B.pos.copy(B.home); B.ch.root.position.copy(B.home);
    if (this.mimic) this.mimic.bite = 0;
    this.chron.games++; this.saveChron(); this.redrawBoards();
  }
  saveChron() { try { localStorage.setItem('boss-chronicle', JSON.stringify(this.chron)); } catch (e) {} }
  note(kind, n = 1) { this.chron[kind] = (this.chron[kind] || 0) + n; this.saveChron(); }
  redrawBoards() {
    const c = this.chron, g = this.game;
    if (this.chronSign) this.chronSign.userData.redraw('Летопись правления',
      `Партий сыграно: ${c.games}\nАвантюристов повержено: ${c.kills}\nВолн отбито: ${c.waves}\nПадений подземелья: ${c.falls}\nБросков Мистером Пушистиком: ${c.mrFluffy}\nГероев пророчества побеждено: 0\n(это пророчество, сир)`);
    if (this.reportSign) this.reportSign.userData.redraw('Отчёт', `За эту партию повержено: ${g.stats ? g.stats.kills : 0}. За всё правление: ${c.kills}. Героев пророчества: 0. Настроение: зловещее.`);
  }

  // ===== переходы =====
  go(dest) { if (this.fading) return; this.fading = { t: 0, dest }; this.game.sfx.whoosh(); }
  teleport(pos, yaw) {
    const g = this.game, P = g.player;
    const before = g.camera.getWorldPosition(new THREE.Vector3());
    if (g.vr) {
      const f = g.camera.getWorldDirection(tmp); const cur = Math.atan2(-f.x, -f.z);
      g.snapTurn(yaw - cur);
      g.dolly.updateMatrixWorld(true);
      const c = g.camera.getWorldPosition(tmp2);
      g.dolly.position.x += pos.x - c.x; g.dolly.position.z += pos.z - c.z;
    } else {
      P.yaw = yaw; g.dolly.position.set(pos.x, 0, pos.z);
      g.camera.rotation.set(P.pitch, P.yaw, 0, 'YXZ');
    }
    g.dolly.updateMatrixWorld(true);
    const after = g.camera.getWorldPosition(new THREE.Vector3());
    const delta = after.sub(before);
    // то, что в руках или в телекинезе, переносим вместе с Повелителем
    for (const h of ['R', 'L']) {
      const H = g.powers.hands[h];
      if (H.obj) { if (H.obj.root) H.obj.root.position.add(delta); else if (H.obj.obj) H.obj.obj.position.add(delta); }
      H.prev = null; H.hist.length = 0; H.vel.set(0, 0, 0);
    }
    P.teleported();
    g.updateBoss && g.updateBoss();
  }
  enterRoom(R) {
    const g = this.game;
    this.teleport(R.entry, 0);
    this.room = R;
    for (const X of this.rooms) X.group.visible = X === R;
    this.light.color.set(R.light); this.light.intensity = 26; this.light.position.set(R.cx, R.h - 0.7, R.cz);
    g.hud.title(R.name, R.sub, 2.6);
    if (R.id === 'cellar') this.ensureRat();
    this.redrawBoards();
  }
  leaveRoom() {
    const g = this.game, R = this.room;
    this.teleport(R.door.back, R.door.th);
    this.room = null;
    for (const X of this.rooms) X.group.visible = false;
    this.light.intensity = 0;
    if (g.state === 'home' && g.gateT <= 0) g.hud.title('Герои у ворот!', 'Ворота открываются', 2);
  }
  ensureRat() {
    const r = this.rat; if (!r || r.ch || !hasCreature('rat')) return;
    try { r.ch = buildCreature('rat', 1.3); r.ch.root.scale.setScalar(0.66); this.game.scene.add(r.ch.root); } catch (e) { r.ch = null; }
  }

  // ===== кадр =====
  update(dt, rdt) {
    const g = this.game, P = g.player;
    this.toastCd -= rdt; this.since += rdt;
    // затемнение и переход
    if (this.fading) {
      const F = this.fading; F.t += rdt;
      g.fx.fade = Math.max(g.fx.fade, Math.min(1, F.t / 0.22)); g.fx.fadeTarget = 1;
      if (F.t >= 0.24 && !F.done) {
        F.done = true;
        if (F.dest === 'arena') this.leaveRoom(); else this.enterRoom(F.dest);
        g.fx.fade = 1; g.fx.fadeTarget = 0; this.fading = null; this.armed = false; this.since = 0; this.fadeOut = 0.35;
      }
    } else if (this.fadeOut > 0) { this.fadeOut -= rdt; g.fx.fade = Math.min(g.fx.fade, Math.max(0, this.fadeOut / 0.35)); }
    if (!g.running) return;
    const cam = g.camera.getWorldPosition(this._cam || (this._cam = new THREE.Vector3()));
    const home = g.state === 'home';
    // двери тронного зала
    let nearest = 99;
    for (const D of this.doors) {
      const d = Math.hypot(cam.x - D.trig.x, cam.z - D.trig.z);
      nearest = Math.min(nearest, d);
      const want = home && !this.room && d < 3.2 ? 1 : 0;
      D.open += (want - D.open) * Math.min(1, dt * 4);
      D.leaves[0].rotation.y = D.open * 1.5; D.leaves[1].rotation.y = -D.open * 1.5;
      D.seal.visible = !home && g.state !== 'title';
      if (!this.room && !this.fading && this.armed && d < 0.75) {
        if (home) this.go(D.R); else this.toast('Двери заперты, пока идёт бой');
      }
    }
    if (this.room) nearest = Math.hypot(cam.x - this.room.exit.x, cam.z - this.room.exit.z);
    if (!this.armed && nearest > 1.3 && this.since > 0.6) this.armed = true;
    if (this.room && !this.fading && this.armed && nearest < 0.8) this.go('arena');

    // рычаг
    const L = this.lever;
    L.t += dt;
    const target = L.pulled || !home ? 0.6 : -0.6;
    L.piv.rotation.x += (target - L.piv.rotation.x) * Math.min(1, dt * 10);
    L.knob.material.color.setHex(home ? (Math.sin(g.time * 4) > 0 ? 0xe0a0ff : 0xa040ff) : 0x4a3a5a);
    if (home && !this.room && g.vr) {
      const kp = this.knobPos(tmp2);
      for (const h of ['R', 'L']) {
        const H = P.H[h], hp = H.hold.getWorldPosition(new THREE.Vector3());
        if (hp.distanceTo(kp) < 0.28 && ((H.raw && (H.raw.grip > 0.5 || H.raw.trig > 0.5)) || (H.vel && H.vel.length() > 1.2))) { this.pullLever('hand'); break; }
      }
    }
    // табло ворот
    let txt;
    if (home) {
      const last = g.waveIdx >= g.wavesTotal - 1;
      txt = g.gateT === Infinity ? 'по рычагу' : g.gateT > 0 ? fmt(g.gateT) : 'открываются!';
      txt = (last ? 'Герой пророчества: ' : `Волна ${g.waveIdx + 2}: `) + txt;
    } else if (g.state === 'wave') txt = 'Открыты. Бой!';
    else txt = '';
    if (txt !== this.lastSign) { this.lastSign = txt; this.gateSign.userData.redraw('Ворота', txt); }
    this.gateSign.visible = !!txt;

    // огоньки свечей и факелов в текущей комнате
    if (this.room && Math.random() < 0.5) for (const f of this.room.flames || []) g.fx.particles.spawn(f, tmp2.set((Math.random() - 0.5) * 0.1, 0.5, (Math.random() - 0.5) * 0.1), Math.random() < 0.5 ? 0xffb050 : 0xff6020, 0.08, 0.35, { drag: 0.5 });
    if (this.room) for (const R of [this.room]) if (R.portal) R.portal.material.opacity = 0.75 + Math.sin(g.time * 3) * 0.15;

    this.updateButler(dt, cam);
    this.updateRoomLife(dt, cam);
    this.updateTemper(dt, cam);
    this.updateProps(dt);
  }

  updateButler(dt, cam) {
    const g = this.game, B = this.butler, ch = B.ch;
    B.t += dt; B.say -= dt; B.hitCd -= dt;
    const want = g.state === 'home' || g.state === 'title' ? B.home : B.hide;
    const to = tmp2.subVectors(want, B.pos); to.y = 0;
    const d = to.length();
    if (d > 0.05) { B.pos.addScaledVector(to.normalize(), Math.min(d, dt * 1.6)); ch.root.rotation.y = Math.atan2(to.x, to.z); B.walk += dt * 9; }
    else { const f = tmp2.set(cam.x - B.pos.x, 0, cam.z - B.pos.z); ch.root.rotation.y += (Math.atan2(f.x, f.z) - ch.root.rotation.y) * Math.min(1, dt * 2); }
    ch.root.position.copy(B.pos);
    animate(ch, { walkPhase: B.walk, walkAmp: d > 0.05 ? 1 : 0, t: B.t });
    if (!this.room && g.state === 'home' && B.say <= 0 && cam.distanceTo(B.pos) < 4.5) {
      B.say = 14 + Math.random() * 8;
      const L = ['Чаю, сир? С ромашкой. Ромашку я вырастил в склепе.', 'Сир, героев сегодня завезли свежих.', 'Ворота починили. Опять.', 'В покоях убрано. Мистер Пушистик ждёт.', 'Кухарка спрашивает, что подать героям. Я сказал: вас.', 'Напоминаю: пророчество в пятницу. Не планируйте ничего на вечер.', 'Сир, в подвале снова кто-то плачет. Записать в бочку?'];
      this.butlerSay(L[(Math.random() * L.length) | 0]);
    }
    // не бей дворецкого
    if (B.hitCd <= 0) for (const h of ['R', 'L']) {
      const H = g.player.H[h]; if (!H.vel) continue;
      if (H.hold.getWorldPosition(tmp2).distanceTo(tmp.copy(B.pos).setY(0.6)) < 0.55 && H.vel.length() > 3) {
        B.hitCd = 3; g.sfx.clang();
        const L = ['Сир! Я же на вас работаю!', 'Ай. Ключица. Опять.', 'Это вычтут из моего жалованья?', 'Я уже мёртв, сир, но всё равно неприятно.'];
        this.butlerSay(L[(Math.random() * L.length) | 0]);
        g.fx.particles.burst(tmp.copy(B.pos).setY(0.6), 10, 0xf0e8d0, 2, 0.06, 0.4, { grav: 6 });
        break;
      }
    }
  }
  updateRoomLife(dt, cam) {
    const g = this.game, R = this.room;
    if (this.wheel) this.wheel.rotation.x += dt * 4;
    if (this.cauldron) { this.cauldron.t += dt; const s = this.cauldron.soup; s.position.y = 1.35 + Math.sin(this.cauldron.t * 2) * 0.02; if (R && R.id === 'kitchen' && Math.random() < 0.3) g.fx.particles.spawn(tmp2.copy(this.cauldron.at).add(tmp.set((Math.random() - 0.5) * 1.0, 0.05, (Math.random() - 0.5) * 1.0)), tmp.set(0, 0.6, 0), 0x90ff70, 0.08, 0.5, { drag: 0.5 }); }
    if (R && R.id === 'forge' && this.fire && Math.random() < 0.9) for (let i = 0; i < 2; i++) g.fx.particles.spawn(tmp2.copy(this.fire).add(tmp.set((Math.random() - 0.5) * 1.4, -0.25, (Math.random() - 0.5) * 0.9)), tmp.set(0, 1.2 + Math.random(), 0), Math.random() < 0.25 ? PURPLE : Math.random() < 0.5 ? 0xff9030 : 0xff5010, 0.14, 0.55, { drag: 0.5 });
    // мимик
    const M = this.mimic;
    if (M && R === M.R) {
      M.cd -= dt;
      const d = Math.hypot(cam.x - M.at.x, cam.z - M.at.z);
      if (d < 1.9 && M.cd <= 0 && g.destruct.alive({ mesh: M.cb })) {
        M.cd = 5; M.bite = 1.2;
        const L = ['Я не мимик. Честно.', 'Обычный сундук. Совсем обычный.', 'Ам!', 'Золота нет. Иди отсюда.', 'Не корми меня героями после полуночи.'];
        g.fx.text(tmp2.copy(M.at).setY(1.3), L[M.line++ % L.length], { bubble: true, size: 0.3, life: 2.4 });
        g.sfx.clang(); g.haptic('R', 0.4, 40); g.haptic('L', 0.4, 40);
      }
      if (M.bite > 0) { M.bite -= dt; M.lidP.rotation.x = -Math.abs(Math.sin(M.bite * 14)) * 0.9; } else M.lidP.rotation.x += (0 - M.lidP.rotation.x) * Math.min(1, dt * 6);
    }
    // пленники
    for (const C of this.captives || []) {
      if (C.gone) continue;
      C.t += dt;
      if (C.free) {
        const ex = C.R.exit, to = tmp2.set(ex.x - C.ch.root.position.x, 0, ex.z - C.ch.root.position.z), d = to.length();
        if (C.t > 1.5) { C.ch.root.position.addScaledVector(to.normalize(), Math.min(d, dt * 1.8)); C.ch.root.rotation.y = Math.atan2(to.x, to.z); }
        animate(C.ch, { walkPhase: C.t * 10, walkAmp: C.t > 1.5 ? 1 : 0, t: C.t, cheer: C.t < 1.5 });
        if (d < 0.5) { C.gone = true; C.ch.root.visible = false; g.fx.particles.burst(tmp2.copy(ex).setY(0.8), 20, PURPLE_HOT, 2, 0.1, 0.5, { star: true }); if (R === C.R) g.hud.toast('Пленник сбежал. Бывает.'); }
        continue;
      }
      animate(C.ch, { t: C.t, hurt: 0.4 + Math.sin(C.t * 3) * 0.2 });
      if (R === C.R) {
        C.say -= dt;
        if (C.say <= 0 && Math.hypot(cam.x - C.home.x, cam.z - C.home.z) < 4) { C.say = 9 + Math.random() * 6; g.fx.text(C.ch.root.position, C.lines[C.li++ % C.lines.length], { bubble: true, size: 0.28, life: 2.6, follow: C.ch.root, off: 1.15 }); }
      }
    }
    // крыса бегает по подвалу
    const r = this.rat;
    if (r && r.ch && R === r.R) {
      r.t += dt;
      const a = r.t * 0.5, px = r.R.cx + Math.cos(a) * 3.6, pz = r.R.cz + 0.4 + Math.sin(a * 2) * 1.6;
      const p = r.ch.root.position, vx = px - p.x, vz = pz - p.z;
      p.set(px, 0, pz); if (vx * vx + vz * vz > 1e-6) r.ch.root.rotation.y = Math.atan2(vx, vz);
      r.ch.tick(dt, { walkAmp: 1, attack: 0 }, false);
    }
  }
  // закалка оружия в горне
  updateTemper(dt, cam) {
    const g = this.game, P = g.player;
    let inFire = null;
    if (this.room && this.room.id === 'forge' && this.fire) {
      for (const h of ['R', 'L']) {
        const H = P.H[h], S = H.slot; if (!S || S.tempered) continue;
        const d = S.def, mid = d.hits[Math.floor(d.hits.length / 2)];
        const p = S.mesh.localToWorld(tmp2.set(mid[0], mid[1], mid[2]));
        const close = g.vr ? Math.hypot(p.x - this.fire.x, p.z - this.fire.z) < 1.0 && p.y < this.fire.y + 0.9 && p.y > this.fire.y - 0.6
          : Math.hypot(cam.x - this.fire.x, cam.z - this.fire.z) < 2.6;
        if (close) { inFire = S; break; }
      }
    }
    if (inFire) {
      this.temperT += dt;
      if (Math.random() < 0.6) g.fx.particles.spawn(inFire.mesh.getWorldPosition(tmp2), tmp.set((Math.random() - 0.5), 1.5, (Math.random() - 0.5)), 0xffa040, 0.1, 0.4, { star: true });
      if (this.temperT > 1.3) {
        this.temperT = 0;
        for (const S of P.slots.concat(P.loose || [])) if (S.def === inFire.def) S.tempered = true;
        g.sfx.forge && g.sfx.forge(); g.sfx.clang();
        g.hud.toast(`${inFire.def.name}: закалка! Урон ×1.5 до конца следующей волны`);
        g.haptic('R', 0.8, 120);
      }
    } else this.temperT = Math.max(0, this.temperT - dt * 2);
    // свечение закалённого оружия
    for (const S of P.slots.concat(P.loose || [])) {
      if (!S.tempered || !S.mesh.material || !S.mesh.material.emissive) continue;
      if (S.hand || S.fly) { const k = 0.5 + Math.sin(g.time * 6) * 0.15; S.mesh.material.emissive.setRGB(0.55 * k, 0.18 * k, 0.05 * k); if (S.hand && Math.random() < 0.25) g.fx.particles.spawn(S.mesh.getWorldPosition(tmp2), tmp.set(0, 0.6, 0), Math.random() < 0.5 ? 0xff9040 : PURPLE, 0.06, 0.3, { star: true }); }
    }
  }
  clearTemper() {
    const P = this.game.player;
    for (const S of P.slots.concat(P.loose || [])) { if (S.tempered && S.mesh.material && S.mesh.material.emissive) S.mesh.material.emissive.setRGB(0, 0, 0); S.tempered = false; }
  }
  // предметы: подставки, писк, котёл
  updateProps(dt) {
    const g = this.game;
    for (const d of this.propList || []) {
      if (d.dead) continue;
      if (d.restY != null && (d.held || d.thrown || d.vel.lengthSq() > 0.5)) { d.groundY = d.restY; d.restY = null; }
      if (d.castle && d.castle.squeak) {
        if (d.thrown && !d.wasThrown) { this.note('mrFluffy'); }
        if (!d.thrown && d.wasThrown) { g.fx.text(d.center(tmp2).add(tmp.set(0, 0.4, 0)), 'Пи!', { color: '#ffb0ff', size: 0.25, life: 0.7 }); g.sfx.tone(1400, 0.12, 0.15, 'sine', 1.6); }
        d.wasThrown = d.thrown;
      }
    }
    // котёл ест всё, что в него попало
    const C = this.cauldron;
    if (C && this.room && this.room.id === 'kitchen') {
      for (const d of g.gore.list.slice()) {
        if (d.held || d.dead) continue;
        const c = d.center(tmp2);
        if (Math.hypot(c.x - C.at.x, c.z - C.at.z) < 0.62 && c.y < 1.6 && c.y > 0.3) {
          g.gore.remove(d);
          const P = g.player; P.mana = Math.min(P.maxMana, P.mana + 40); P.hp = Math.min(P.maxHp, P.hp + 40);
          const lines = { 'Тыква': 'Суп дня!', 'Капуста': 'Щи!', 'Мистер Пушистик': 'НЕТ! Только не он!', 'Батон': 'Гренки!', 'Мешок золота': 'Дорогой суп.', 'Корона (запасная)': 'Королевская уха!' };
          const t = lines[d.label] || (d.kind === 'corpse' ? 'Наваристо.' : 'Бульк!');
          g.fx.text(tmp.copy(C.at).setY(2.0), t, { bubble: true, size: 0.32, life: 2 });
          g.fx.particles.burst(tmp.copy(C.at), 30, 0x90ff70, 3, 0.12, 0.6, { grav: 6, up: 2 });
          g.sfx.tone(180, 0.3, 0.25, 'sine', 0.5); g.sfx.pop && g.sfx.pop();
          g.hud.toast('+40 маны и здоровья');
          if (d.label === 'Мистер Пушистик') { this.mrFluffyEaten = true; }
        }
      }
    }
  }
}

function fmt(t) { t = Math.max(0, Math.ceil(t)); return `${Math.floor(t / 60)}:${String(t % 60).padStart(2, '0')}`; }
