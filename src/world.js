// Тронный зал подземелья: круглая арена, колонны, фиолетовые жаровни, ворота, трон.
import * as THREE from 'three';
import { toon, mesh, canvasTex, PURPLE } from './toon.js';

export const ARENA_R = 11.5;
export const GATE_Z = -11;
export const CEIL_Y = 12;
export const START = new THREE.Vector3(0, 0, 4.5);

// ===== Комнаты замка =====
// Комнаты стоят далеко от арены (переход через двери с затемнением). Здесь — общие проверки
// «где находится точка», чтобы обломки, брошенное оружие, руны и лучи упирались в стены комнаты.
export const ROOMS = [];
export function regionAt(x, z) {
  for (const R of ROOMS) if (Math.abs(x - R.cx) < R.hx + 8 && Math.abs(z - R.cz) < R.hz + 8) return R;
  return null;
}
// Удержать точку внутри арены (круг) или комнаты (коробка). Возвращает нормаль стены (наружу) или null.
const _n = new THREE.Vector3();
export function keepIn(p, margin = 0.25, arenaMax = ARENA_R - 0.25) {
  const R = regionAt(p.x, p.z);
  if (!R) {
    const r = Math.hypot(p.x, p.z);
    if (r <= arenaMax) return null;
    p.x *= arenaMax / r; p.z *= arenaMax / r;
    return _n.set(p.x / arenaMax, 0, p.z / arenaMax);
  }
  let hit = null;
  const mx = R.hx - margin, mz = R.hz - margin, dx = p.x - R.cx, dz = p.z - R.cz;
  if (dx > mx) { p.x = R.cx + mx; hit = _n.set(1, 0, 0); } else if (dx < -mx) { p.x = R.cx - mx; hit = _n.set(-1, 0, 0); }
  if (dz > mz) { p.z = R.cz + mz; hit = _n.set(0, 0, 1); } else if (dz < -mz) { p.z = R.cz - mz; hit = _n.set(0, 0, -1); }
  return hit;
}
// высота потолка в этой точке
export function ceilAt(x, z) { const R = regionAt(x, z); return R ? R.h : 11.8; }
// точка вылетела за стены/потолок (для снарядов и рун)
export function outside(p, arenaR = 17.2, ceil = 11.6) {
  const R = regionAt(p.x, p.z);
  if (!R) return Math.hypot(p.x, p.z) > arenaR || p.y > ceil;
  return Math.abs(p.x - R.cx) > R.hx - 0.05 || Math.abs(p.z - R.cz) > R.hz - 0.05 || p.y > R.h - 0.05;
}
// длина луча внутри комнаты (пол, стены, потолок) или null, если точка на арене
export function roomRayLength(a, dir, max) {
  const R = regionAt(a.x, a.z); if (!R) return null;
  let t = max;
  const lo = [R.cx - R.hx, 0, R.cz - R.hz], hi = [R.cx + R.hx, R.h, R.cz + R.hz], o = [a.x, a.y, a.z], d = [dir.x, dir.y, dir.z];
  for (let i = 0; i < 3; i++) {
    if (Math.abs(d[i]) < 1e-6) continue;
    const tt = ((d[i] > 0 ? hi[i] : lo[i]) - o[i]) / d[i];
    if (tt > 0) t = Math.min(t, tt);
  }
  return Math.max(0.3, t);
}

function floorTex() {
  return canvasTex(1024, 1024, (c, w, h) => {
    c.fillStyle = '#4a4058'; c.fillRect(0, 0, w, h);
    const n = 8, s = w / n;
    for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
      const off = (y % 2) * s / 2;
      const l = 42 + Math.random() * 14;
      c.fillStyle = `hsl(268, 14%, ${l}%)`;
      c.fillRect(x * s + off + 4, y * s + 4, s - 8, s - 8);
      c.fillStyle = 'rgba(255,255,255,0.06)'; c.fillRect(x * s + off + 4, y * s + 4, s - 8, 10);
    }
    c.strokeStyle = 'rgba(20,10,30,0.5)'; c.lineWidth = 3;
    for (let i = 0; i < 30; i++) { c.beginPath(); let x = Math.random() * w, y = Math.random() * h; c.moveTo(x, y); for (let k = 0; k < 4; k++) { x += (Math.random() - 0.5) * 60; y += (Math.random() - 0.5) * 60; c.lineTo(x, y); } c.stroke(); }
  });
}

function wallTex() {
  return canvasTex(1024, 512, (c, w, h) => {
    c.fillStyle = '#2b2236'; c.fillRect(0, 0, w, h);
    const bw = 128, bh = 64;
    for (let y = 0; y < h / bh; y++) for (let x = -1; x < w / bw + 1; x++) {
      const off = (y % 2) * bw / 2;
      c.fillStyle = `hsl(270, 16%, ${20 + Math.random() * 8}%)`;
      c.fillRect(x * bw + off + 3, y * bh + 3, bw - 6, bh - 6);
    }
  });
}

function runeTex() {
  return canvasTex(512, 512, (c, w, h) => {
    c.translate(256, 256);
    c.strokeStyle = '#d9a0ff'; c.shadowColor = '#b050ff'; c.shadowBlur = 20;
    c.lineWidth = 6; c.beginPath(); c.arc(0, 0, 240, 0, 7); c.stroke();
    c.lineWidth = 3; c.beginPath(); c.arc(0, 0, 200, 0, 7); c.stroke();
    c.beginPath(); for (let i = 0; i <= 5; i++) { const a = i * Math.PI * 4 / 5 - Math.PI / 2; c.lineTo(Math.cos(a) * 200, Math.sin(a) * 200); } c.stroke();
    c.font = 'bold 30px serif'; c.fillStyle = '#e8c8ff';
    const glyphs = 'ᚠᚢᚦᚨᚱᚲᚷᚹᚺᚾᛁᛃᛇᛈᛉᛊᛏᛒᛖᛗᛚᛜᛞᛟ';
    for (let i = 0; i < 24; i++) { c.save(); c.rotate(i / 24 * Math.PI * 2); c.fillText(glyphs[i], -10, -212); c.restore(); }
  });
}

export function buildWorld(scene, fx) {
  scene.background = new THREE.Color(0x0d0716);
  scene.fog = new THREE.Fog(0x0d0716, 14, 34);

  scene.add(new THREE.HemisphereLight(0x9a7cff, 0x2a1838, 1.6));
  const moon = new THREE.DirectionalLight(0xe8d8ff, 1.6);
  moon.position.set(4, 10, 6);
  scene.add(moon);
  const purpleLight = new THREE.PointLight(0xb060ff, 18, 16, 1.5);
  purpleLight.position.set(0, 4, 2);
  scene.add(purpleLight);

  const ft = floorTex(); ft.wrapS = ft.wrapT = THREE.RepeatWrapping; ft.repeat.set(3, 3);
  const floor = new THREE.Mesh(new THREE.CircleGeometry(ARENA_R + 6, 64), toon(0xffffff, { map: ft }));
  floor.rotation.x = -Math.PI / 2;
  scene.add(floor);

  // Магический круг под ногами босса
  const rune = new THREE.Mesh(new THREE.PlaneGeometry(5, 5), new THREE.MeshBasicMaterial({ map: runeTex(), transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, color: 0xb070ff }));
  rune.rotation.x = -Math.PI / 2; rune.position.set(START.x, 0.02, START.z);
  scene.add(rune);

  // Стены и потолок — из отдельных плит, каждую можно разбить (см. destruct.addGrid).
  // За стеной — тёмная пещера с кристаллами, над потолком — звёздное небо.
  const WALL_R = ARENA_R + 6, COLS = 48, ROWS = 8, ROW_H = 1.5, CEIL_Y = ROWS * ROW_H;
  const slabW = 2 * Math.PI * (WALL_R + 0.25) / COLS;
  const bt = canvasTex(256, 128, (c, w, h) => {
    c.fillStyle = '#1d1626'; c.fillRect(0, 0, w, h);
    const bw = w / 4, bh = h / 4;
    for (let y = 0; y < 4; y++) for (let x = -1; x < 5; x++) {
      const off = (y % 2) * bw / 2;
      c.fillStyle = `hsl(270, 16%, ${21 + Math.random() * 8}%)`;
      c.fillRect(x * bw + off + 2, y * bh + 2, bw - 4, bh - 4);
    }
  });
  const slabMat = toon(0xffffff, { map: bt });
  const wallItems = [];
  for (let r = 0; r < ROWS; r++) for (let i = 0; i < COLS; i++) {
    const a = (i + (r % 2) * 0.5) / COLS * Math.PI * 2;
    const pos = new THREE.Vector3(Math.sin(a) * (WALL_R + 0.25), r * ROW_H + ROW_H / 2, Math.cos(a) * (WALL_R + 0.25));
    const quat = new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 1, 0), a);
    wallItems.push({ pos, quat });
  }
  const ct = canvasTex(256, 256, (c, w, h) => {
    c.fillStyle = '#17111f'; c.fillRect(0, 0, w, h);
    c.fillStyle = '#2a2134'; c.fillRect(6, 6, w - 12, h - 12);
    c.strokeStyle = 'rgba(10,4,16,0.8)'; c.lineWidth = 3;
    for (let i = 0; i < 6; i++) { c.beginPath(); let x = Math.random() * w, y = Math.random() * h; c.moveTo(x, y); for (let k = 0; k < 4; k++) { x += (Math.random() - 0.5) * 50; y += (Math.random() - 0.5) * 50; c.lineTo(x, y); } c.stroke(); }
  });
  const ceilMat = toon(0xffffff, { map: ct });
  const ceilItems = [], TILE = 2.6;
  for (let x = -7; x <= 7; x++) for (let z = -7; z <= 7; z++) {
    const px = x * TILE, pz = z * TILE;
    if (Math.hypot(px, pz) > WALL_R + 0.6) continue;
    ceilItems.push({ pos: new THREE.Vector3(px, CEIL_Y + 0.3, pz), quat: new THREE.Quaternion() });
  }
  const grids = [
    { tag: 'wall', items: wallItems, size: [slabW + 0.02, ROW_H, 0.5], mat: slabMat, color: 0x3a3048, matName: 'stone', hp: 120, outline: 0.02 },
    { tag: 'ceil', items: ceilItems, size: [TILE + 0.01, 0.6, TILE + 0.01], mat: ceilMat, color: 0x2a2134, matName: 'stone', hp: 90, outline: 0.03 },
  ];
  // пещера за стеной
  const caveTex = canvasTex(1024, 256, (c, w, h) => {
    c.fillStyle = '#0b0710'; c.fillRect(0, 0, w, h);
    for (let i = 0; i < 260; i++) { c.fillStyle = `rgba(${40 + Math.random() * 30},${25 + Math.random() * 20},${55 + Math.random() * 30},0.8)`; const x = Math.random() * w, y = Math.random() * h, r = 6 + Math.random() * 26; c.beginPath(); c.ellipse(x, y, r, r * 0.6, Math.random() * 3, 0, 7); c.fill(); }
    for (let i = 0; i < 60; i++) { const x = Math.random() * w, y = Math.random() * h; c.fillStyle = '#c070ff'; c.shadowColor = '#b050ff'; c.shadowBlur = 12; c.beginPath(); c.moveTo(x, y - 8); c.lineTo(x + 3, y); c.lineTo(x, y + 8); c.lineTo(x - 3, y); c.fill(); }
  });
  caveTex.wrapS = THREE.RepeatWrapping; caveTex.repeat.set(4, 1);
  const cave = new THREE.Mesh(new THREE.CylinderGeometry(WALL_R + 3, WALL_R + 3, CEIL_Y + 4, 32, 1, true), new THREE.MeshBasicMaterial({ map: caveTex, side: THREE.BackSide, fog: false }));
  cave.position.y = (CEIL_Y + 4) / 2 - 1; scene.add(cave);
  const skyTex = canvasTex(512, 512, (c, w, h) => {
    const g = c.createRadialGradient(256, 256, 10, 256, 256, 256); g.addColorStop(0, '#2a1050'); g.addColorStop(1, '#07030c'); c.fillStyle = g; c.fillRect(0, 0, w, h);
    for (let i = 0; i < 400; i++) { c.fillStyle = `rgba(255,${220 + Math.random() * 35},255,${0.3 + Math.random() * 0.7})`; c.fillRect(Math.random() * w, Math.random() * h, Math.random() < 0.1 ? 2 : 1, Math.random() < 0.1 ? 2 : 1); }
    c.fillStyle = '#f0e0ff'; c.shadowColor = '#d0a0ff'; c.shadowBlur = 30; c.beginPath(); c.arc(330, 190, 34, 0, 7); c.fill();
  });
  const sky = new THREE.Mesh(new THREE.CircleGeometry(60, 32), new THREE.MeshBasicMaterial({ map: skyTex, fog: false }));
  sky.rotation.x = Math.PI / 2; sky.position.y = CEIL_Y + 14; scene.add(sky);

  // Колонны
  const colGeo = new THREE.CylinderGeometry(0.55, 0.65, 9, 12);
  const capGeo = new THREE.BoxGeometry(1.6, 0.4, 1.6);
  const pillars = [], breakables = [];
  for (let i = 0; i < 12; i++) {
    const a = (i / 12) * Math.PI * 2 + 0.13;
    if (Math.abs(Math.atan2(Math.sin(a), Math.cos(a)) + Math.PI / 2) < 0.4) continue; // проход к воротам
    const x = Math.cos(a) * (ARENA_R + 1.5), z = Math.sin(a) * (ARENA_R + 1.5);
    const c = mesh(colGeo, toon(0x6a5a80), 0.04); c.position.set(x, 4.5, z); scene.add(c);
    const cap = mesh(capGeo, toon(0x7a6890), 0.04); cap.position.set(x, 0.2, z); scene.add(cap);
    const cap2 = cap.clone(); cap2.position.y = 8.6; scene.add(cap2);
    pillars.push(new THREE.Vector3(x, 0, z));
    breakables.push({ mesh: c, mat: 'stone', falls: [{ mesh: cap2, mat: 'stone', groundY: 0.2 }] }, { mesh: cap, mat: 'stone' });
  }

  // Жаровни с фиолетовым огнём
  const braziers = [];
  const bowl = new THREE.CylinderGeometry(0.45, 0.2, 0.35, 10);
  const stand = new THREE.CylinderGeometry(0.08, 0.15, 1.2, 8);
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2 + Math.PI / 8;
    const x = Math.cos(a) * (ARENA_R - 0.3), z = Math.sin(a) * (ARENA_R - 0.3);
    const g = new THREE.Group();
    const s = mesh(stand, toon(0x302838), 0.02); s.position.y = 0.6; g.add(s);
    const b = mesh(bowl, toon(0x403550), 0.02); b.position.y = 1.3; g.add(b);
    g.position.set(x, 0, z); scene.add(g);
    const fire = new THREE.Vector3(x, 1.5, z); braziers.push(fire);
    const out = () => { fire.dead = true; }, relit = () => { fire.dead = false; };
    breakables.push({ mesh: b, mat: 'metal', hp: 60, onBreak: out, onReset: relit }, { mesh: s, mat: 'metal', hp: 50, falls: [{ mesh: b, mat: 'metal', groundY: 0.15 }], onBreak: out, onReset: relit });
  }

  // Ворота
  const gate = new THREE.Group();
  const archMat = toon(0x584870);
  const sideGeo = new THREE.BoxGeometry(1.4, 7, 1.4);
  const l = mesh(sideGeo, archMat, 0.04); l.position.set(-3.2, 3.5, 0); gate.add(l);
  const r = mesh(sideGeo, archMat, 0.04); r.position.set(3.2, 3.5, 0); gate.add(r);
  const top = mesh(new THREE.BoxGeometry(8, 1.4, 1.6), archMat, 0.04); top.position.set(0, 7.2, 0); gate.add(top);
  const skull = mesh(new THREE.SphereGeometry(0.6, 12, 10), toon(0xe8e0d0), 0.03); skull.position.set(0, 7.2, 0.8); gate.add(skull);
  const doorGeo = new THREE.BoxGeometry(2.5, 6, 0.25);
  const doorMat = toon(0x3a2418);
  const dl = new THREE.Group(), dr = new THREE.Group();
  const dlm = mesh(doorGeo, doorMat, 0.03); dlm.position.set(1.25, 3, 0); dl.add(dlm); dl.position.set(-2.5, 0, 0.2);
  const drm = mesh(doorGeo, doorMat, 0.03); drm.position.set(-1.25, 3, 0); dr.add(drm); dr.position.set(2.5, 0, 0.2);
  gate.add(dl, dr);
  breakables.push({ mesh: dlm, mat: 'wood', hp: 160 }, { mesh: drm, mat: 'wood', hp: 160 }, { mesh: skull, mat: 'bone', hp: 80 });
  const darkness = new THREE.Mesh(new THREE.PlaneGeometry(5, 6), new THREE.MeshBasicMaterial({ color: 0x000000 }));
  darkness.position.set(0, 3, -0.3); gate.add(darkness);
  gate.position.set(0, 0, GATE_Z - 1.5);
  scene.add(gate);

  // Знамёна
  const banTex = canvasTex(128, 256, (c, w, h) => {
    c.fillStyle = '#4a0c80'; c.fillRect(0, 0, w, h);
    c.fillStyle = '#c070ff'; c.beginPath(); c.arc(64, 100, 34, 0, 7); c.fill();
    c.fillStyle = '#4a0c80'; c.beginPath(); c.arc(76, 92, 28, 0, 7); c.fill();
    c.fillStyle = '#e0b0ff'; c.fillRect(0, h - 20, w, 20);
  });
  for (const x of [-5.5, 5.5]) {
    const b = new THREE.Mesh(new THREE.PlaneGeometry(1.4, 3.6), toon(0xffffff, { map: banTex, side: THREE.DoubleSide }));
    b.position.set(x, 5, GATE_Z - 1.1); scene.add(b);
  }

  // Трон за спиной
  const throne = new THREE.Group();
  const tm = toon(0x2a1a3a), tg = toon(0x9060d0);
  const seat = mesh(new THREE.BoxGeometry(2.4, 1.0, 1.8), tm, 0.03); seat.position.y = 0.5; throne.add(seat);
  const back = mesh(new THREE.BoxGeometry(2.4, 4.5, 0.5), tm, 0.03); back.position.set(0, 2.6, 0.8); throne.add(back);
  for (const x of [-1.1, 1.1]) { const s = mesh(new THREE.ConeGeometry(0.25, 1.4, 6), tg, 0.02); s.position.set(x, 5.4, 0.8); throne.add(s); }
  const gem = mesh(new THREE.OctahedronGeometry(0.4), new THREE.MeshBasicMaterial({ color: 0xd090ff }), 0.02); gem.position.set(0, 4.2, 0.5); throne.add(gem);
  throne.position.set(0, 0, 8.5);
  scene.add(throne);
  for (const o of throne.children) breakables.push({ mesh: o, mat: o === gem ? 'crystal' : 'stone', hp: o === gem ? 40 : o === back ? 220 : o === seat ? 160 : 50, falls: o === back ? throne.children.filter(x => x !== seat && x !== back).map(x => ({ mesh: x, mat: x === gem ? 'crystal' : 'stone', groundY: 0.15 })) : [] });

  // Парящие кристаллы
  const crystals = [];
  const cg = new THREE.OctahedronGeometry(0.35); cg.scale(1, 1.8, 1);
  for (let i = 0; i < 10; i++) {
    const m = mesh(cg, new THREE.MeshBasicMaterial({ color: 0xb468ff }), 0.02);
    const a = Math.random() * Math.PI * 2, rr = 5 + Math.random() * 6;
    m.position.set(Math.cos(a) * rr, 4 + Math.random() * 3, Math.sin(a) * rr);
    scene.add(m); crystals.push({ m, ph: Math.random() * 6, y: m.position.y });
    breakables.push({ mesh: m, mat: 'crystal', hp: 20 });
  }

  const state = { doorOpen: 0, doorTarget: 0 };
  let tAcc = 0;
  return {
    pillars, braziers, rune, gate, breakables, grids, CEIL_Y,
    openGate(v) { state.doorTarget = v ? 1 : 0; },
    update(dt, time) {
      state.doorOpen += (state.doorTarget - state.doorOpen) * Math.min(1, dt * 2);
      dl.rotation.y = -state.doorOpen * 1.6; dr.rotation.y = state.doorOpen * 1.6;
      rune.rotation.z += dt * 0.2;
      for (const c of crystals) { c.m.position.y = c.y + Math.sin(time + c.ph) * 0.3; c.m.rotation.y += dt; }
      tAcc += dt;
      if (tAcc > 0.05) {
        tAcc = 0;
        for (const b of braziers) {
          if (b.dead) continue;
          fx.particles.spawn(b.clone().add(new THREE.Vector3((Math.random() - 0.5) * 0.4, 0, (Math.random() - 0.5) * 0.4)), new THREE.Vector3(0, 1.4 + Math.random(), 0), Math.random() < 0.3 ? 0xffd0ff : PURPLE, 0.35, 0.7, { drag: 0.5 });
        }
      }
      purpleLight.intensity = 16 + Math.sin(time * 7) * 1.5 + Math.sin(time * 13) * 1;
    },
    setMood(m) {
      if (m === 'hero') { scene.fog.color.set(0x1a1428); scene.background.set(0x1a1428); }
      else { scene.fog.color.set(0x0d0716); scene.background.set(0x0d0716); }
    },
  };
}
