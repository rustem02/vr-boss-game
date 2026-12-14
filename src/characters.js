// Процедурные аниме-персонажи (чиби-пропорции): большие глаза, острые пряди волос, контуры.
import * as THREE from 'three';
import { mergeColored, outlineFor, partMesh, vcToon, canvasTex } from './toon.js';
import { buildModel, hasModel, RACES } from './models.js';

const G = {
  sph: (r, w = 16, h = 12) => new THREE.SphereGeometry(r, w, h),
  cap: (r, l) => new THREE.CapsuleGeometry(r, l, 4, 10),
  box: (x, y, z) => new THREE.BoxGeometry(x, y, z),
  cone: (r, h, s = 8) => new THREE.ConeGeometry(r, h, s),
  cyl: (a, b, h, s = 10) => new THREE.CylinderGeometry(a, b, h, s),
  tor: (r, t, a = Math.PI * 2) => new THREE.TorusGeometry(r, t, 6, 16, a),
};

export const TYPES = {
  warrior: { name: 'Воин', hp: 60, speed: 1.7, hair: 0x7a4020, eye: '#d08020', skin: 0xffe0c8, cloth: 0xc83040, cloth2: 0x9aa4b8, hairStyle: 'spiky' },
  archer: { name: 'Лучница', hp: 40, speed: 1.9, hair: 0xf0d060, eye: '#30a050', skin: 0xffe4cc, cloth: 0x3a9a50, cloth2: 0x6a4a2a, hairStyle: 'pony' },
  mage: { name: 'Маг', hp: 45, speed: 1.5, hair: 0xd8d8f0, eye: '#3070e0', skin: 0xffe0c8, cloth: 0x2a50c0, cloth2: 0xf0c040, hairStyle: 'hat' },
  priest: { name: 'Жрица', hp: 50, speed: 1.5, hair: 0xff90c0, eye: '#e04090', skin: 0xffe6d4, cloth: 0xf8f4ff, cloth2: 0xe0b040, hairStyle: 'long' },
  skeleton: { name: 'Скелет', cls: 'warrior', hp: 40, speed: 1.6, models: ['skel_warrior', 'skel_minion'], undead: true },
  skelarcher: { name: 'Скелет-арбалетчик', cls: 'archer', hp: 32, speed: 1.6, models: ['skel_rogue'], undead: true },
  skelmage: { name: 'Скелет-колдун', cls: 'mage', hp: 36, speed: 1.4, models: ['skel_mage'], undead: true },
  wolf: { name: 'Волк', cls: 'warrior', hp: 34, speed: 3.4, creature: 'wolf', len: 1.7 },
  spider: { name: 'Паук', cls: 'warrior', hp: 30, speed: 2.4, creature: 'spider', len: 1.5 },
  rat: { name: 'Гигантская крыса', cls: 'warrior', hp: 14, speed: 3.0, creature: 'rat', len: 1.3 },
  wasp: { name: 'Оса', cls: 'warrior', hp: 16, speed: 2.6, creature: 'wasp', len: 0.9, fly: 1.1 },
  hero: { name: 'Герой пророчества', hp: 900, speed: 4.2, hair: 0xffe060, eye: '#20a0ff', skin: 0xffe6d0, cloth: 0xf4f6ff, cloth2: 0xffc020, hairStyle: 'hero' },
};
// Варианты внешности: у каждого класса несколько причёсок и расцветок, отряд выглядит разношёрстно.
const VARIANTS = {
  warrior: [{}, { hair: 0x202028, eye: '#c03030', cloth: 0x3050b0, hairStyle: 'short', helm: true }, { hair: 0xe06020, eye: '#e0a020', cloth: 0x407040, hairStyle: 'spiky', band: 0xf0f0f0 }],
  archer: [{}, { hair: 0x6a3a20, eye: '#a06020', cloth: 0x2a6a70, hairStyle: 'twin' }, { hair: 0x60c070, eye: '#208060', cloth: 0x8a3a6a, hairStyle: 'pony', hood: true }],
  mage: [{}, { hair: 0x9040c0, eye: '#c040e0', cloth: 0x6a2a2a, cloth2: 0xe0a030, hairStyle: 'hat' }, { hair: 0x203060, eye: '#40c0e0', cloth: 0x203a5a, cloth2: 0xc0c0e0, hairStyle: 'hood' }],
  priest: [{}, { hair: 0x80b0ff, eye: '#4060e0', cloth: 0xfff4e0, cloth2: 0x60a0e0, hairStyle: 'veil' }, { hair: 0xf0e0a0, eye: '#a07020', cloth: 0xf0f0ff, cloth2: 0xe06080, hairStyle: 'twin' }],
  hero: [{}],
};
export function variantOf(type, v) { return { ...TYPES[type], ...((VARIANTS[type] || [])[v] || {}) }; }
// Готовые модели для классов (proc — свои процедурные аниме-персонажи)
const MODEL_POOL = {
  warrior: ['knight_a', 'knight_b', 'barb_a', 'barb_b', 'rogue_h', 'q_soldier_f', 'q_adv_m', 'proc'],
  archer: ['rogue_a', 'rogue_a', 'q_medieval', 'proc'],
  mage: ['mage_a', 'mage_b', 'q_witch', 'proc'],
  priest: ['proc'],
};
const RACE_W = [['human', 4], ['elf', 1.5], ['dwarf', 1.5], ['orc', 1.5], ['halfling', 1.2]];
function pickRace(onlyTall) {
  const list = onlyTall ? RACE_W.slice(0, 2) : RACE_W;
  let t = Math.random() * list.reduce((a, b) => a + b[1], 0);
  for (const [r, w] of list) { if ((t -= w) <= 0) return r; }
  return 'human';
}

function faceTexture(eye, opts = {}) {
  return canvasTex(256, 256, (c, w, h) => {
    if (opts.mood === 'dead') return deadFace(c);
    const scared = opts.mood === 'scared';
    const drawEye = (cx, flip) => {
      if (scared) {
        // испуг: маленькие дрожащие зрачки, брови домиком, слеза
        c.save(); c.translate(cx, 132);
        c.fillStyle = '#fff'; c.beginPath(); c.ellipse(0, 0, 30, 40, 0, 0, 7); c.fill();
        c.fillStyle = eye; c.beginPath(); c.ellipse(flip * 3, 6, 11, 15, 0, 0, 7); c.fill();
        c.fillStyle = '#100818'; c.beginPath(); c.ellipse(flip * 3, 7, 5, 7, 0, 0, 7); c.fill();
        c.fillStyle = '#fff'; c.beginPath(); c.arc(flip * 3 - 3, 1, 3, 0, 7); c.fill();
        c.strokeStyle = '#1a0a20'; c.lineWidth = 6; c.lineCap = 'round';
        c.beginPath(); c.ellipse(0, 0, 31, 41, 0, Math.PI * 1.1, Math.PI * 1.9); c.stroke();
        c.fillStyle = 'rgba(120,200,255,0.9)'; c.beginPath(); c.moveTo(flip * 20, 36); c.quadraticCurveTo(flip * 30, 60, flip * 20, 66); c.quadraticCurveTo(flip * 10, 60, flip * 20, 36); c.fill();
        c.restore();
        c.strokeStyle = '#3a2030'; c.lineWidth = 6; c.beginPath(); c.moveTo(cx - 26 * flip, 84); c.lineTo(cx + 20 * flip, 70); c.stroke();
        return;
      }
      c.save(); c.translate(cx, 132);
      c.fillStyle = '#fff'; c.beginPath(); c.ellipse(0, 0, 30, 38, 0, 0, 7); c.fill();
      const g = c.createLinearGradient(0, -34, 0, 34); g.addColorStop(0, '#1a1030'); g.addColorStop(0.45, eye); g.addColorStop(1, '#ffffff');
      c.fillStyle = g; c.beginPath(); c.ellipse(flip * 2, 4, 22, 32, 0, 0, 7); c.fill();
      c.fillStyle = '#100818'; c.beginPath(); c.ellipse(flip * 2, 6, 10, 15, 0, 0, 7); c.fill();
      c.fillStyle = '#fff'; c.beginPath(); c.ellipse(-8 + flip * 2, -10, 8, 10, 0, 0, 7); c.fill();
      c.beginPath(); c.arc(8 + flip * 2, 14, 4, 0, 7); c.fill();
      if (opts.star) { c.fillStyle = '#fffbd0'; c.beginPath(); for (let i = 0; i < 8; i++) { const r = i % 2 ? 3 : 9, a = i / 8 * Math.PI * 2; c.lineTo(flip * 2 + Math.cos(a) * r, 2 + Math.sin(a) * r); } c.fill(); }
      c.strokeStyle = '#1a0a20'; c.lineWidth = 7; c.lineCap = 'round';
      c.beginPath(); c.ellipse(0, 0, 31, 39, 0, Math.PI * 1.08, Math.PI * 1.92); c.stroke();
      c.lineWidth = 5; c.beginPath(); c.moveTo(-34 * flip, -24); c.lineTo(-44 * flip, -34); c.stroke();
      c.restore();
      // бровь
      c.strokeStyle = '#3a2030'; c.lineWidth = 6; c.beginPath();
      if (opts.angry) { c.moveTo(cx - 28 * flip, 72); c.lineTo(cx + 22 * flip, 84); } else { c.moveTo(cx - 26, 80); c.quadraticCurveTo(cx, 70, cx + 26, 80); }
      c.stroke();
    };
    drawEye(84, 1); drawEye(172, -1);
    c.fillStyle = 'rgba(255,110,140,0.45)';
    c.beginPath(); c.ellipse(52, 184, 22, 9, 0, 0, 7); c.fill();
    c.beginPath(); c.ellipse(204, 184, 22, 9, 0, 0, 7); c.fill();
    c.strokeStyle = '#6a2030'; c.lineWidth = 4; c.lineCap = 'round';
    c.beginPath();
    if (scared) { c.fillStyle = '#5a1828'; c.ellipse(128, 206, 12, 15, 0, 0, 7); c.fill(); c.stroke(); }
    else if (opts.angry) { c.moveTo(116, 208); c.lineTo(140, 204); c.stroke(); } else { c.arc(128, 196, 10, 0.2, Math.PI - 0.2); c.stroke(); }
    if (scared) { c.fillStyle = 'rgba(140,210,255,0.85)'; c.beginPath(); c.moveTo(222, 40); c.quadraticCurveTo(240, 72, 222, 80); c.quadraticCurveTo(204, 72, 222, 40); c.fill(); }
  });
}
// глаза-крестики и высунутый язык
function deadFace(c) {
  c.strokeStyle = '#1a0a20'; c.lineWidth = 9; c.lineCap = 'round';
  for (const cx of [84, 172]) { c.beginPath(); c.moveTo(cx - 20, 112); c.lineTo(cx + 20, 152); c.moveTo(cx + 20, 112); c.lineTo(cx - 20, 152); c.stroke(); }
  c.lineWidth = 5; c.beginPath(); c.moveTo(108, 200); c.quadraticCurveTo(128, 192, 148, 200); c.stroke();
  c.fillStyle = '#ff7090'; c.beginPath(); c.ellipse(136, 210, 10, 13, 0.2, 0, Math.PI); c.fill();
}

const faceGeo = new THREE.SphereGeometry(0.251, 24, 16, Math.PI / 2 - 0.75, 1.5, Math.PI / 2 - 0.62, 1.05);
const faceTexCache = {};

function hairItems(t) {
  const H = t.hair, items = [];
  // "шапка" волос
  items.push({ g: new THREE.SphereGeometry(0.262, 16, 10, 0, Math.PI * 2, 0, Math.PI * 0.56), c: H, p: [0, 0.235, -0.01], r: [-0.55, 0, 0] });
  // чёлка — острые пряди вниз по лбу
  for (const [x, rz] of [[-0.14, 0.3], [-0.05, 0.1], [0.05, -0.1], [0.14, -0.3]]) items.push({ g: G.cone(0.065, 0.2, 6), c: H, p: [x, 0.33, 0.19], r: [Math.PI - 0.5, 0, rz] });
  if (t.hairStyle === 'spiky' || t.hairStyle === 'hero') {
    const n = t.hairStyle === 'hero' ? 9 : 7;
    for (let i = 0; i < n; i++) {
      const a = (i / (n - 1) - 0.5) * 2.6;
      items.push({ g: G.cone(0.08, 0.32, 6), c: H, p: [Math.sin(a) * 0.2, 0.42 + Math.cos(a) * 0.05, -0.1 - Math.cos(a) * 0.06], r: [-0.9 + Math.abs(a) * 0.1, 0, -a * 0.8] });
    }
    if (t.hairStyle === 'hero') items.push({ g: G.cone(0.05, 0.3, 5), c: H, p: [0.02, 0.56, 0.08], r: [0.5, 0, -0.3] }); // антенна-прядь
  }
  if (t.hairStyle === 'pony') {
    items.push({ g: G.cone(0.1, 0.55, 8), c: H, p: [0, 0.2, -0.32], r: [-2.4, 0, 0] });
    items.push({ g: G.sph(0.06), c: 0xe04060, p: [0, 0.32, -0.25] });
  }
  if (t.hairStyle === 'long') {
    items.push({ g: G.box(0.46, 0.55, 0.12), c: H, p: [0, 0.08, -0.17] });
    for (const x of [-0.2, 0.2]) items.push({ g: G.cone(0.07, 0.45, 6), c: H, p: [x, 0.05, 0.05], r: [Math.PI, 0, 0] });
  }
  // пряди у висков есть у всех — так голова читается как аниме-причёска
  for (const x of [-0.22, 0.22]) items.push({ g: G.cone(0.055, 0.28, 5), c: H, p: [x, 0.17, 0.08], r: [Math.PI, 0, x > 0 ? -0.15 : 0.15] });
  if (t.hairStyle === 'short') {
    for (let i = 0; i < 5; i++) { const a = (i / 4 - 0.5) * 2; items.push({ g: G.cone(0.07, 0.18, 5), c: H, p: [Math.sin(a) * 0.18, 0.4, -0.12 - Math.cos(a) * 0.04], r: [-1.2, 0, -a * 0.6] }); }
  }
  if (t.hairStyle === 'twin') {
    for (const x of [-0.27, 0.27]) {
      items.push({ g: G.sph(0.06), c: 0xe04060, p: [x * 0.9, 0.36, -0.08] });
      items.push({ g: G.cone(0.085, 0.5, 7), c: H, p: [x * 1.12, 0.1, -0.1], r: [Math.PI - 0.15, 0, x > 0 ? -0.35 : 0.35] });
    }
  }
  if (t.hairStyle === 'veil' || t.hood || t.hairStyle === 'hood') {
    const col = t.hairStyle === 'veil' ? t.cloth2 : t.cloth;
    items.push({ g: new THREE.SphereGeometry(0.29, 16, 10, Math.PI * 0.85, Math.PI * 1.3, 0, Math.PI * 0.62), c: col, p: [0, 0.22, -0.02], r: [-0.15, 0, 0] });
    items.push({ g: G.box(0.44, 0.5, 0.06), c: col, p: [0, 0.02, -0.22], r: [0.15, 0, 0] });
  }
  if (t.helm) {
    items.push({ g: new THREE.SphereGeometry(0.275, 16, 10, 0, Math.PI * 2, 0, Math.PI * 0.42), c: 0xb8c0d0, p: [0, 0.25, -0.02], r: [-0.4, 0, 0] });
    items.push({ g: G.cone(0.04, 0.22, 5), c: 0xe0b040, p: [0, 0.55, -0.08], r: [-0.3, 0, 0] });
  }
  if (t.band) items.push({ g: G.tor(0.255, 0.022), c: t.band, p: [0, 0.31, 0.01], r: [Math.PI / 2 - 0.3, 0, 0] });
  // хохолок-«антенна»
  if (t.hairStyle !== 'hat' && t.hairStyle !== 'hood' && t.hairStyle !== 'veil' && !t.helm) items.push({ g: G.cone(0.03, 0.2, 4), c: H, p: [0.03, 0.52, 0.02], r: [0.7, 0, -0.4] });
  if (t.hairStyle === 'hat') {
    items.push({ g: G.cyl(0.42, 0.42, 0.04, 16), c: t.cloth, p: [0, 0.4, 0] });
    items.push({ g: G.cone(0.24, 0.6, 12), c: t.cloth, p: [0, 0.68, -0.05], r: [-0.35, 0, 0] });
    items.push({ g: G.cyl(0.25, 0.25, 0.06, 14), c: t.cloth2, p: [0, 0.45, 0] });
  }
  return items;
}

function bodySpec(type, v = 0) {
  const t = variantOf(type, v);
  const S = t.skin, C = t.cloth, C2 = t.cloth2, boot = 0x4a3020;
  const spec = {
    hips: { pivot: [0, 0.45, 0], items: [{ g: G.cap(0.15, 0.08), c: C, p: [0, 0, 0] }] },
    torso: { pivot: [0, 0.45, 0], items: [
      { g: G.cap(0.155, 0.2), c: C, p: [0, 0.2, 0] },
      { g: G.cyl(0.165, 0.165, 0.06, 12), c: 0x5a3a20, p: [0, 0.06, 0] },
    ] },
    head: { pivot: [0, 0.82, 0], parent: 'torso', items: [{ g: G.sph(0.245, 18, 14), c: S, p: [0, 0.22, 0] }, { g: G.cyl(0.05, 0.06, 0.1), c: S, p: [0, 0.03, 0] }, ...hairItems(t)] },
    // руки и ноги из двух сегментов: плечо + предплечье с кистью, бедро + голень с сапогом
    armL: { pivot: [0.2, 0.76, 0], parent: 'torso', items: [{ g: G.cap(0.056, 0.08), c: C, p: [0, -0.075, 0] }] },
    armR: { pivot: [-0.2, 0.76, 0], parent: 'torso', items: [{ g: G.cap(0.056, 0.08), c: C, p: [0, -0.075, 0] }] },
    foreL: { pivot: [0.2, 0.6, 0], parent: 'armL', items: [{ g: G.cap(0.05, 0.07), c: C, p: [0, -0.065, 0] }, { g: G.sph(0.06), c: S, p: [0, -0.15, 0] }] },
    foreR: { pivot: [-0.2, 0.6, 0], parent: 'armR', items: [{ g: G.cap(0.05, 0.07), c: C, p: [0, -0.065, 0] }, { g: G.sph(0.06), c: S, p: [0, -0.15, 0] }] },
    legL: { pivot: [0.08, 0.42, 0], items: [{ g: G.cap(0.07, 0.07), c: type === 'priest' || type === 'mage' ? C : 0x3a3050, p: [0, -0.1, 0] }] },
    legR: { pivot: [-0.08, 0.42, 0], items: [{ g: G.cap(0.07, 0.07), c: type === 'priest' || type === 'mage' ? C : 0x3a3050, p: [0, -0.1, 0] }] },
    shinL: { pivot: [0.08, 0.22, 0], parent: 'legL', items: [{ g: G.cap(0.065, 0.05), c: type === 'priest' || type === 'mage' ? C : 0x3a3050, p: [0, -0.07, 0] }, { g: G.box(0.13, 0.12, 0.2), c: boot, p: [0, -0.17, 0.03] }] },
    shinR: { pivot: [-0.08, 0.22, 0], parent: 'legR', items: [{ g: G.cap(0.065, 0.05), c: type === 'priest' || type === 'mage' ? C : 0x3a3050, p: [0, -0.07, 0] }, { g: G.box(0.13, 0.12, 0.2), c: boot, p: [0, -0.17, 0.03] }] },
    weapon: { pivot: [-0.2, 0.45, 0.06], items: [] },
    offhand: { pivot: [0.24, 0.48, 0.08], items: [] },
  };
  const T = spec.torso.items, W = spec.weapon.items, O = spec.offhand.items;
  // общие детали: воротник, ремень с пряжкой и сумкой, наручи, ремешки сапог
  T.push({ g: G.tor(0.1, 0.03), c: C2, p: [0, 0.43, 0], r: [Math.PI / 2, 0, 0] });
  T.push({ g: G.box(0.07, 0.06, 0.03), c: 0xe0c060, p: [0, 0.06, 0.16] });
  T.push({ g: G.box(0.1, 0.09, 0.07), c: 0x6a4428, p: [0.13, 0.03, 0.11], r: [0, -0.5, 0] });
  for (const k of ['foreL', 'foreR']) spec[k].items.push({ g: G.cyl(0.058, 0.058, 0.05, 10), c: C2, p: [0, -0.1, 0] });
  for (const k of ['shinL', 'shinR']) spec[k].items.push({ g: G.cyl(0.072, 0.072, 0.03, 10), c: 0xc09050, p: [0, -0.09, 0] });
  if (type === 'warrior') {
    T.push({ g: G.box(0.34, 0.24, 0.3), c: C2, p: [0, 0.27, 0] });
    T.push({ g: G.box(0.4, 0.55, 0.03), c: C, p: [0, 0.12, -0.18], r: [0.2, 0, 0] }); // короткий плащ
    T.push({ g: G.box(0.07, 0.4, 0.06), c: 0x4a3020, p: [-0.12, 0.2, -0.2], r: [0, 0, 0.6] }); // ножны за спиной
    T.push({ g: G.sph(0.05), c: 0xe0b040, p: [0, 0.3, 0.16] });
    for (const x of [-0.19, 0.19]) T.push({ g: G.sph(0.09), c: C2, p: [x, 0.33, 0], s: [1, 0.7, 1] });
    W.push({ g: G.box(0.05, 0.08, 0.04), c: 0x4a3020, p: [0, 0, 0] }, { g: G.box(0.2, 0.03, 0.05), c: 0xd0a040, p: [0, 0.05, 0] }, { g: G.box(0.06, 0.45, 0.02), c: 0xe0e8f0, p: [0, 0.28, 0] });
    O.push({ g: G.cyl(0.2, 0.2, 0.04, 16), c: 0x3060c0, p: [0, 0, 0.04], r: [Math.PI / 2, 0, 0] }, { g: G.cyl(0.07, 0.07, 0.05, 10), c: 0xd0a040, p: [0, 0, 0.07], r: [Math.PI / 2, 0, 0] });
  } else if (type === 'archer') {
    T.push({ g: G.box(0.12, 0.45, 0.12), c: C2, p: [0.06, 0.25, -0.18], r: [0, 0, 0.4] });
    for (let i = 0; i < 4; i++) T.push({ g: G.cone(0.025, 0.08, 4), c: [0xffffff, 0xe04040, 0xffffff, 0x40a0e0][i], p: [0.15 + i * 0.03, 0.5 - i * 0.012, -0.2], r: [0, 0, 0.4] }); // оперение стрел
    T.push({ g: G.tor(0.17, 0.02, Math.PI), c: C2, p: [0, 0.25, 0.05], r: [0.2, 0, 0.8] }); // перевязь
    spec.foreL.items.push({ g: G.cyl(0.062, 0.058, 0.1, 10), c: 0x7a5030, p: [0, -0.06, 0] });
    O.push({ g: G.tor(0.32, 0.018, Math.PI), c: 0x8a5a2a, p: [0, 0, 0], r: [0, Math.PI / 2, Math.PI / 2] });
    T.push({ g: G.cone(0.22, 0.35, 10), c: C, p: [0, 0.03, 0], r: [Math.PI, 0, 0] });
  } else if (type === 'mage') {
    T.push({ g: G.cone(0.3, 0.5, 12), c: C, p: [0, -0.02, 0], r: [0, 0, 0] });
    T.push({ g: G.tor(0.29, 0.025), c: C2, p: [0, -0.24, 0], r: [Math.PI / 2, 0, 0] }); // кайма мантии
    T.push({ g: G.box(0.14, 0.18, 0.05), c: 0x7a2a2a, p: [-0.16, 0.02, 0.08], r: [0, 0.6, 0] }); // книга на поясе
    T.push({ g: G.box(0.4, 0.08, 0.2), c: C2, p: [0, 0.4, 0] }); // наплечная накидка
    T.push({ g: G.box(0.08, 0.3, 0.02), c: C2, p: [0, 0.2, 0.15] });
    W.push({ g: G.cyl(0.02, 0.025, 1.0), c: 0x6a4020, p: [0, 0.25, 0] }, { g: G.sph(0.08), c: 0xff8020, p: [0, 0.78, 0] });
  } else if (type === 'priest') {
    T.push({ g: G.cone(0.32, 0.55, 14), c: C, p: [0, -0.02, 0] });
    T.push({ g: G.tor(0.31, 0.022), c: C2, p: [0, -0.26, 0], r: [Math.PI / 2, 0, 0] });
    T.push({ g: G.tor(0.12, 0.012), c: 0xa08040, p: [0, 0.32, 0.06], r: [Math.PI / 2 + 0.6, 0, 0] }); // чётки
    T.push({ g: G.box(0.06, 0.32, 0.02), c: C2, p: [0, 0.22, 0.15] }, { g: G.box(0.18, 0.06, 0.02), c: C2, p: [0, 0.28, 0.15] });
    W.push({ g: G.cyl(0.02, 0.02, 1.0), c: 0xf0f0f0, p: [0, 0.25, 0] }, { g: G.tor(0.1, 0.02), c: C2, p: [0, 0.82, 0] }, { g: G.sph(0.05), c: 0x80ffd0, p: [0, 0.82, 0] });
  } else if (type === 'hero') {
    T.push({ g: G.box(0.34, 0.26, 0.3), c: 0xf8f8ff, p: [0, 0.27, 0] }, { g: G.box(0.1, 0.1, 0.02), c: C2, p: [0, 0.3, 0.16] });
    for (const x of [-0.2, 0.2]) T.push({ g: G.sph(0.11), c: C2, p: [x, 0.34, 0], s: [1, 0.7, 1] });
    T.push({ g: G.box(0.52, 0.7, 0.03), c: 0x2050d0, p: [0, 0.05, -0.2], r: [0.25, 0, 0] }); // плащ
    T.push({ g: G.tor(0.12, 0.04), c: 0xe03040, p: [0, 0.36, 0], r: [Math.PI / 2, 0, 0] }); // шарф
    spec.head.items.push({ g: G.tor(0.255, 0.025), c: 0xe03040, p: [0, 0.3, 0], r: [Math.PI / 2 - 0.25, 0, 0] });
    W.push({ g: G.box(0.05, 0.1, 0.04), c: 0x3050a0, p: [0, 0, 0] }, { g: G.box(0.26, 0.04, 0.06), c: C2, p: [0, 0.06, 0] }, { g: G.box(0.08, 0.8, 0.025), c: 0xfff8d0, p: [0, 0.48, 0] }, { g: G.cone(0.04, 0.1, 4), c: 0xfff8d0, p: [0, 0.93, 0] });
  }
  return spec;
}

const specCache = {};
function getBuilt(type, v) {
  const ck = type + v;
  if (specCache[ck]) return specCache[ck];
  const spec = bodySpec(type, v);
  const built = {};
  for (const [k, v] of Object.entries(spec)) {
    if (!v.items.length) { built[k] = { pivot: v.pivot, parent: v.parent }; continue; }
    const geo = mergeColored(v.items);
    built[k] = { pivot: v.pivot, parent: v.parent, geo, outline: outlineFor(geo) };
  }
  specCache[ck] = built;
  return built;
}

export function buildCharacter(type, variant, opts = {}) {
  const def = TYPES[type], cls = def.cls || type;
  const pool = def.models || MODEL_POOL[type];
  const mid = opts.model || (pool ? pool[(Math.random() * pool.length) | 0] : 'proc');
  if (mid !== 'proc' && hasModel(mid)) return buildBaked(type, cls, mid, opts);
  return buildProc(cls in VARIANTS ? cls : type, variant);
}

const psCache = {};
function buildBaked(type, cls, mid, opts) {
  const skel = mid.startsWith('skel'), q = mid.startsWith('q_');
  const race = opts.race || (skel ? 'human' : pickRace(q));
  const skin = opts.skin ?? ((Math.random() * 3) | 0);
  const ps = q ? (psCache[cls] || (psCache[cls] = bodySpec(cls))) : null;
  const M = buildModel(mid, race, skin, q ? { weaponItems: ps.weapon.items, offhandItems: ps.offhand.items, key: cls } : {});
  const built = M.built, mat = vcToon();
  const root = new THREE.Group(), body = new THREE.Group(); root.add(body);
  const parts = {};
  const order = ['hips', 'torso', 'legL', 'legR', 'shinL', 'shinR', 'head', 'armL', 'armR', 'foreL', 'foreR', 'weapon', 'offhand'];
  for (const k of order) {
    const g = new THREE.Group(); g.name = k;
    const b = built[k];
    if (!b || !b.pivot) { parts[k] = g; body.add(g); continue; }
    const par = b.parent;
    if (par && parts[par]) { const pp = built[par].pivot; g.position.set(b.pivot[0] - pp[0], b.pivot[1] - pp[1], b.pivot[2] - pp[2]); parts[par].add(g); }
    else { g.position.set(...b.pivot); body.add(g); }
    parts[k] = g;
  }
  for (const [k, hand] of [['weapon', 'foreR'], ['offhand', 'foreL']]) {
    const b = built[k], h = built[hand];
    if (!b || !b.pivot || !h) continue;
    parts[hand].add(parts[k]); parts[k].position.set(b.pivot[0] - h.pivot[0], b.pivot[1] - h.pivot[1], b.pivot[2] - h.pivot[2]);
    if (b.proc && k === 'weapon') parts[k].rotation.x = Math.PI / 2 - 0.2;
  }
  for (const k of Object.keys(parts)) if (built[k] && built[k].geo) {
    const m = partMesh(built[k].geo, built[k].outline, mat, built[k].outline ? (k === 'head' ? 0.01 : 0.012) : 0);
    m.name = k + 'Mesh'; parts[k].add(m);
  }
  const shadow = new THREE.Mesh(new THREE.CircleGeometry(0.3 * (RACES[race].wB || 1), 16), new THREE.MeshBasicMaterial({ color: 0x000000, transparent: true, opacity: 0.35, depthWrite: false }));
  shadow.rotation.x = -Math.PI / 2; shadow.position.y = 0.012; root.add(shadow);
  const female = /q_(witch|medieval|soldier_f)|mage_|rogue_a/.test(mid);
  return { root, body, parts, mat, face: null, shadow, setFace: () => {}, variant: mid, race, raceName: RACES[race].name, ends: M.ends, centers: M.centers, top: M.top, female, undead: skel, baked: true };
}

function buildProc(type, variant) {
  const nv = VARIANTS[type].length;
  const v = variant ?? ((Math.random() * nv) | 0);
  const t = variantOf(type, v);
  const built = getBuilt(type, v);
  const mat = vcToon();
  const root = new THREE.Group();
  const body = new THREE.Group(); root.add(body);
  const parts = {};
  // части тела — группы-суставы; позиция ребёнка = его сустав минус сустав родителя
  const order = ['hips', 'torso', 'legL', 'legR', 'shinL', 'shinR', 'head', 'armL', 'armR', 'foreL', 'foreR', 'weapon', 'offhand'];
  for (const k of order) {
    const g = new THREE.Group(); g.name = k;
    const b = built[k], par = b.parent;
    if (par) { const pp = built[par].pivot; g.position.set(b.pivot[0] - pp[0], b.pivot[1] - pp[1], b.pivot[2] - pp[2]); parts[par].add(g); }
    else { g.position.set(...b.pivot); body.add(g); }
    parts[k] = g;
  }
  // оружие держит правая кисть, щит/лук — левая
  parts.foreR.add(parts.weapon); parts.weapon.position.set(0, -0.15, 0.04); parts.weapon.rotation.x = Math.PI / 2 - 0.2;
  parts.foreL.add(parts.offhand); parts.offhand.position.set(0.02, -0.14, 0.05);
  for (const k of Object.keys(parts)) if (built[k].geo) { const m = partMesh(built[k].geo, built[k].outline, mat, k === 'head' ? 0.012 : 0.014); m.name = k + 'Mesh'; parts[k].add(m); }
  // лицо
  const faceOf = mood => { const key = t.eye + type + mood; return faceTexCache[key] || (faceTexCache[key] = faceTexture(t.eye, { star: type === 'hero', angry: type === 'warrior' || type === 'hero', mood })); };
  const face = new THREE.Mesh(faceGeo, new THREE.MeshBasicMaterial({ map: faceOf('normal'), transparent: true, depthWrite: false }));
  face.position.set(0, 0.22, 0); face.renderOrder = 2;
  parts.head.add(face);
  // тень-пятно
  const shadow = new THREE.Mesh(new THREE.CircleGeometry(0.3, 16), new THREE.MeshBasicMaterial({ color: 0x000000, transparent: true, opacity: 0.35, depthWrite: false }));
  shadow.rotation.x = -Math.PI / 2; shadow.position.y = 0.012; root.add(shadow);
  let mood = 'normal';
  const setFace = m => { if (m === mood) return; mood = m; face.material.map = faceOf(m); face.material.needsUpdate = true; };
  return { root, body, parts, mat, face, shadow, setFace, variant: v, race: 'human', top: 1.32, female: type === 'archer' || type === 'priest' };
}

// Процедурная анимация. pose: {walk, attack(0..1), hurt, cast, t}
export function animate(ch, st) {
  if (ch.creature) return;
  const p = ch.parts, w = st.walkPhase || 0, wa = st.walkAmp || 0;
  p.legL.rotation.x = Math.sin(w) * 0.8 * wa; p.legR.rotation.x = -Math.sin(w) * 0.8 * wa;
  p.armL.rotation.x = -Math.sin(w) * 0.6 * wa; p.armR.rotation.x = Math.sin(w) * 0.6 * wa;
  p.armL.rotation.z = 0.15; p.armR.rotation.z = -0.15;
  if (p.shinL) { p.shinL.rotation.x = Math.max(0, -Math.sin(w)) * 0.9 * wa; p.shinR.rotation.x = Math.max(0, Math.sin(w)) * 0.9 * wa; p.foreL.rotation.x = -0.25; p.foreR.rotation.x = -0.25; }
  ch.body.position.y = Math.abs(Math.sin(w)) * 0.05 * wa + Math.sin(st.t * 2) * 0.008;
  p.torso.rotation.x = 0.12 * wa; p.torso.rotation.y = 0; p.head.rotation.set(-0.1 * wa, 0, 0);
  if (st.attack > 0) {
    const a = st.attack;
    const k = a < 0.6 ? a / 0.6 : 1 - (a - 0.6) / 0.4;
    if (st.style === 'melee') { p.armR.rotation.x = -2.6 * k + (a > 0.6 ? 1.2 : 0) * (1 - k); p.torso.rotation.y = -0.4 * k; }
    else if (st.style === 'bow') { p.armL.rotation.x = -1.5; p.armR.rotation.x = -1.4 * k; p.armR.rotation.z = 0.4 * k; }
    else { p.armR.rotation.x = -2.2 * k; p.armL.rotation.x = -1.2 * k; }
  }
  if (st.hurt > 0) { p.torso.rotation.x = -0.5 * st.hurt; p.head.rotation.x = -0.4 * st.hurt; }
  if (st.cheer) { p.armL.rotation.x = -2.8; p.armR.rotation.x = -2.8; }
}
