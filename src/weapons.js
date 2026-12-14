// Оружие Повелителя: гигантский меч, секира, молот, кинжалы, копьё.
// Все модели строятся вдоль оси -Z (как держит контроллер в VR).
import * as THREE from 'three';
import { mergeColored, outlineFor, partMesh, vcToon, PURPLE } from './toon.js';

const B = (x, y, z) => new THREE.BoxGeometry(x, y, z);
const C = (a, b, h, s = 10) => new THREE.CylinderGeometry(a, b, h, s);
const R90 = Math.PI / 2;
const STEEL = 0x3a3448, EDGE = 0xc8c0e0, GRIP = 0x281830, GOLD = 0x9a70d0, GLOW = 0xc070ff;

function blade2D(len, w, tipLen) {
  const s = new THREE.Shape();
  s.moveTo(-w / 2, 0); s.lineTo(-w / 2, len - tipLen); s.lineTo(0, len); s.lineTo(w / 2, len - tipLen); s.lineTo(w / 2, 0); s.lineTo(-w / 2, 0);
  return s;
}
function extr(shape, depth) {
  const g = new THREE.ExtrudeGeometry(shape, { depth, bevelEnabled: true, bevelThickness: depth * 0.4, bevelSize: depth * 0.4, bevelSegments: 1 });
  g.translate(0, 0, -depth / 2);
  return g;
}

export const WEAPONS = [
  {
    id: 'sword', gripR: 0.036, name: 'Гигантский меч', key: '1', dmg: 34, ref: 6, minSpeed: 2.2, heavy: false, dur: 0.42, color: 0xd9a8ff,
    build() {
      const blade = extr(blade2D(1.35, 0.2, 0.3), 0.04);
      blade.rotateX(-R90); blade.translate(0, 0, -0.095);
      const fuller = B(0.04, 0.01, 1.0); fuller.translate(0, 0, -0.665);
      return [
        { g: C(0.033, 0.038, 0.17), c: GRIP, r: [R90, 0, 0], p: [0, 0, 0.005] },
        { g: B(0.42, 0.07, 0.08), c: GOLD, p: [0, 0, -0.075] },
        { g: new THREE.SphereGeometry(0.055, 10, 8), c: GOLD, p: [0, 0, 0.115] },
        { g: blade, c: EDGE },
        { g: fuller, c: GLOW, p: [0, 0.027, 0] }, { g: fuller, c: GLOW, p: [0, -0.027, 0] },
      ];
    },
    hits: [[0, 0, -0.42, 0.14], [0, 0, -0.82, 0.14], [0, 0, -1.22, 0.14]],
    trail: [[0, 0, -0.22], [0, 0, -1.42]],
    // поза в режиме мыши: [время, позиция руки, поворот]
    swing: [[0, [0.42, -0.3, -0.55], [0.6, 0, 0]], [0.32, [0.62, 0.05, -0.35], [1.3, -1.0, -0.6]], [0.62, [-0.45, -0.7, -0.6], [-1.05, 1.15, 0.8]], [1, [0.42, -0.3, -0.55], [0.6, 0, 0]]],
    hitWindow: [0.32, 0.66],
  },
  {
    id: 'axe', gripR: 0.034, name: 'Гигантская секира', key: '2', dmg: 46, ref: 6, minSpeed: 2.2, heavy: true, dur: 0.58, color: 0xffb0d0,
    build() {
      const s = new THREE.Shape();
      s.moveTo(0, -0.12); s.quadraticCurveTo(0.35, -0.35, 0.45, -0.05); s.quadraticCurveTo(0.5, 0.2, 0.42, 0.45); s.quadraticCurveTo(0.3, 0.2, 0, 0.12);
      const head = extr(s, 0.05); head.rotateY(R90); head.rotateX(-R90);
      // лезвия в плоскости удара (по линии костяшек), а не плашмя
      head.rotateZ(R90);
      const head2 = head.clone(); head2.rotateZ(Math.PI);
      head.translate(0, 0, -1.05); head2.translate(0, 0, -1.05);
      return [
        { g: C(0.033, 0.033, 0.26), c: GRIP, r: [R90, 0, 0], p: [0, 0, -0.01] },
        { g: C(0.036, 0.04, 1.05), c: 0x4a2c20, r: [R90, 0, 0], p: [0, 0, -0.665] },
        { g: C(0.041, 0.041, 0.025), c: GOLD, r: [R90, 0, 0], p: [0, 0, -0.145] },
        { g: C(0.04, 0.04, 0.025), c: GOLD, r: [R90, 0, 0], p: [0, 0, 0.125] },
        { g: new THREE.SphereGeometry(0.045, 10, 8), c: GOLD, p: [0, 0, 0.155] },
        { g: B(0.1, 0.1, 0.3), c: STEEL, p: [0, 0, -1.05] },
        { g: head, c: EDGE }, { g: head2, c: EDGE },
        { g: new THREE.ConeGeometry(0.05, 0.2, 6), c: GOLD, r: [-R90, 0, 0], p: [0, 0, -1.28] },
        { g: B(0.12, 0.12, 0.04), c: GLOW, p: [0, 0, -1.05] },
      ];
    },
    hits: [[0.3, 0, -1.05, 0.26], [-0.3, 0, -1.05, 0.26], [0, 0, -0.8, 0.12]],
    trail: [[0, 0, -0.6], [0.45, 0, -1.05]],
    swing: [[0, [0.42, -0.3, -0.5], [0.7, 0, 0]], [0.38, [0.5, 0.25, -0.2], [1.9, -0.4, -0.4]], [0.66, [-0.2, -0.75, -0.65], [-1.15, 0.6, 0.6]], [1, [0.42, -0.3, -0.5], [0.7, 0, 0]]],
    hitWindow: [0.38, 0.7],
  },
  {
    id: 'hammer', gripR: 0.036, name: 'Гигантский молот', key: '3', dmg: 52, ref: 5, minSpeed: 2.0, heavy: true, dur: 0.72, color: 0xa0c0ff, slam: true, blunt: true,
    build() {
      return [
        { g: C(0.035, 0.035, 0.26), c: GRIP, r: [R90, 0, 0], p: [0, 0, -0.01] },
        { g: C(0.04, 0.045, 0.95), c: 0x3a2418, r: [R90, 0, 0], p: [0, 0, -0.615] },
        { g: C(0.044, 0.044, 0.025), c: GOLD, r: [R90, 0, 0], p: [0, 0, -0.145] },
        { g: C(0.042, 0.042, 0.025), c: GOLD, r: [R90, 0, 0], p: [0, 0, 0.125] },
        { g: new THREE.SphereGeometry(0.05, 10, 8), c: GOLD, p: [0, 0, 0.16] },
        { g: B(0.36, 0.36, 0.62), c: STEEL, p: [0, 0, -1.15], r: [0, R90, 0] },
        { g: B(0.4, 0.4, 0.08), c: GOLD, p: [0.25, 0, -1.15], r: [0, R90, 0] },
        { g: B(0.4, 0.4, 0.08), c: GOLD, p: [-0.25, 0, -1.15], r: [0, R90, 0] },
        { g: new THREE.ConeGeometry(0.09, 0.25, 6), c: EDGE, p: [0, 0, -1.47], r: [-R90, 0, 0] },
        { g: B(0.38, 0.06, 0.38), c: GLOW, p: [0, 0, -1.15], r: [0, R90, 0] },
      ];
    },
    hits: [[0, 0, -1.15, 0.36], [0, 0, -0.8, 0.12]],
    trail: [[0, 0, -0.8], [0, 0, -1.4]],
    swing: [[0, [0.38, -0.3, -0.5], [0.7, 0, 0]], [0.42, [0.2, 0.35, -0.15], [2.4, 0, -0.1]], [0.66, [0.05, -0.65, -0.7], [-1.1, 0, 0]], [1, [0.38, -0.3, -0.5], [0.7, 0, 0]]],
    hitWindow: [0.45, 0.72],
  },
  {
    id: 'daggers', gripR: 0.03, name: 'Кинжалы-близнецы', key: '4', dmg: 16, ref: 4, minSpeed: 1.6, heavy: false, dur: 0.2, color: 0xe0b0ff, dual: true,
    build() {
      const blade = extr(blade2D(0.42, 0.07, 0.12), 0.02); blade.rotateX(-R90); blade.translate(0, 0, -0.08);
      return [
        { g: C(0.025, 0.03, 0.14), c: GRIP, r: [R90, 0, 0], p: [0, 0, 0.02] },
        { g: B(0.16, 0.03, 0.04), c: GOLD, p: [0, 0, -0.07] },
        { g: blade, c: EDGE }, { g: B(0.015, 0.03, 0.25), c: GLOW, p: [0, 0, -0.25] },
      ];
    },
    hits: [[0, 0, -0.25, 0.12], [0, 0, -0.45, 0.12]],
    trail: [[0, 0, -0.1], [0, 0, -0.5]],
    swing: [[0, [0.3, -0.32, -0.45], [0.2, 0, 0]], [0.3, [0.25, -0.25, -0.3], [0.3, 0.1, 0]], [0.6, [0.08, -0.5, -1.15], [-0.4, -0.05, 0]], [1, [0.3, -0.32, -0.45], [0.2, 0, 0]]],
    hitWindow: [0.3, 0.75],
  },
  {
    id: 'spear', gripR: 0.035, name: 'Копьё Бездны', key: '5', dmg: 40, ref: 6, minSpeed: 2.2, heavy: false, dur: 0.4, color: 0xc890ff, reach: true,
    build() {
      const tip = extr(blade2D(0.45, 0.16, 0.25), 0.03); tip.rotateX(-R90); tip.translate(0, 0, -2.0);
      return [
        { g: C(0.035, 0.035, 2.2), c: 0x2a1c3a, r: [R90, 0, 0], p: [0, 0, -0.85] },
        { g: C(0.06, 0.05, 0.12), c: GOLD, r: [R90, 0, 0], p: [0, 0, -1.98] },
        { g: tip, c: EDGE },
        { g: B(0.3, 0.04, 0.04), c: GOLD, p: [0, 0, -2.02] },
        { g: C(0.04, 0.04, 0.08), c: GLOW, r: [R90, 0, 0], p: [0, 0, 0.25] },
      ];
    },
    hits: [[0, 0, -2.15, 0.16], [0, 0, -1.85, 0.12], [0, 0, -1.5, 0.1]],
    trail: [[0, 0, -1.6], [0, 0, -2.45]],
    swing: [[0, [0.3, -0.35, -0.2], [0.05, 0, 0]], [0.3, [0.3, -0.3, 0.15], [0.1, 0.05, 0]], [0.55, [0.12, -0.5, -1.0], [-0.25, 0.02, 0]], [1, [0.3, -0.35, -0.2], [0.05, 0, 0]]],
    hitWindow: [0.3, 0.7],
  },
];

// Чужое оружие: лежит по арене, его можно подобрать, бить им и бросать.
export const LOOSE_WEAPONS = [
  {
    id: 'scythe', gripR: 0.032, name: 'Коса Жнеца', dmg: 38, ref: 6, minSpeed: 2.0, heavy: false, dur: 0.5, color: 0xb080ff, skill: 'sword',
    build() {
      const s = new THREE.Shape();
      s.moveTo(0, 0.06); s.quadraticCurveTo(0.55, 0.14, 1.0, -0.4); s.quadraticCurveTo(0.55, -0.02, 0, -0.08); s.lineTo(0, 0.06);
      const blade = extr(s, 0.03); blade.rotateX(-R90); blade.translate(0, 0, -1.72);
      return [
        { g: C(0.032, 0.032, 0.3), c: GRIP, r: [R90, 0, 0], p: [0, 0, 0.02] },
        { g: C(0.028, 0.03, 1.9), c: 0x1e1626, r: [R90, 0, 0], p: [0, 0, -0.75] },
        { g: C(0.04, 0.04, 0.1), c: GOLD, r: [R90, 0, 0], p: [0, 0, -1.7] },
        { g: blade, c: EDGE },
        { g: new THREE.SphereGeometry(0.05, 8, 6), c: GLOW, p: [0, 0, -1.76] },
        { g: new THREE.ConeGeometry(0.03, 0.12, 5), c: GOLD, r: [R90, 0, 0], p: [0, 0, 0.24] },
      ];
    },
    hits: [[0.25, 0, -1.74, 0.13], [0.55, 0, -1.68, 0.13], [0.85, 0, -1.5, 0.12], [0, 0, -1.45, 0.1]],
    trail: [[0, 0, -1.2], [0.95, 0, -1.4]],
    swing: [[0, [0.42, -0.3, -0.5], [0.7, 0, 0]], [0.38, [0.5, 0.25, -0.2], [1.9, -0.4, -0.4]], [0.66, [-0.2, -0.75, -0.65], [-1.15, 0.6, 0.6]], [1, [0.42, -0.3, -0.5], [0.7, 0, 0]]],
    hitWindow: [0.38, 0.7],
  },
  {
    id: 'mace', gripR: 0.033, name: 'Шипастая булава', dmg: 44, ref: 5, minSpeed: 2.0, heavy: true, blunt: true, dur: 0.6, color: 0xffa070, skill: 'hammer', slam: true,
    build() {
      const items = [
        { g: C(0.032, 0.034, 0.28), c: 0x3a2018, r: [R90, 0, 0], p: [0, 0, 0] },
        { g: C(0.036, 0.042, 0.55), c: STEEL, r: [R90, 0, 0], p: [0, 0, -0.42] },
        { g: new THREE.SphereGeometry(0.05, 8, 6), c: GOLD, p: [0, 0, 0.16] },
        { g: new THREE.IcosahedronGeometry(0.17, 1), c: 0x4a4058, p: [0, 0, -0.85] },
        { g: B(0.36, 0.05, 0.05), c: GLOW, p: [0, 0, -0.85] },
      ];
      const dirs = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, -1], [0.7, 0.7, 0], [-0.7, 0.7, 0], [0.7, -0.7, 0], [-0.7, -0.7, 0], [0.6, 0, -0.8], [-0.6, 0, -0.8], [0, 0.6, -0.8], [0, -0.6, -0.8]];
      for (const d of dirs) {
        const v = new THREE.Vector3(...d).normalize();
        const g = new THREE.ConeGeometry(0.04, 0.16, 5);
        g.applyQuaternion(new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), v));
        g.translate(v.x * 0.2, v.y * 0.2, -0.85 + v.z * 0.2);
        items.push({ g, c: EDGE });
      }
      return items;
    },
    hits: [[0, 0, -0.86, 0.26], [0, 0, -0.55, 0.1]],
    trail: [[0, 0, -0.6], [0, 0, -1.05]],
    swing: [[0, [0.38, -0.3, -0.5], [0.7, 0, 0]], [0.42, [0.2, 0.35, -0.15], [2.4, 0, -0.1]], [0.66, [0.05, -0.65, -0.7], [-1.1, 0, 0]], [1, [0.38, -0.3, -0.5], [0.7, 0, 0]]],
    hitWindow: [0.45, 0.72],
  },
  {
    id: 'katana', gripR: 0.029, name: 'Лунная катана', dmg: 30, ref: 5, minSpeed: 1.8, heavy: false, dur: 0.3, color: 0xa0e0ff, skill: 'sword',
    build() {
      const s = new THREE.Shape();
      s.moveTo(-0.028, 0); s.quadraticCurveTo(-0.03, 0.62, 0.01, 1.08); s.lineTo(0.032, 1.12);
      s.quadraticCurveTo(0.04, 0.6, 0.028, 0); s.lineTo(-0.028, 0);
      const blade = extr(s, 0.016); blade.rotateX(-R90); blade.translate(0, 0, -0.14);
      return [
        { g: C(0.028, 0.03, 0.27), c: 0x1a1428, r: [R90, 0, 0], p: [0, 0, 0.01] },
        { g: C(0.07, 0.07, 0.014, 12), c: GOLD, r: [R90, 0, 0], p: [0, 0, -0.13] },
        { g: blade, c: 0xe8f0ff },
        { g: B(0.006, 0.02, 0.8), c: 0x80c0ff, p: [-0.012, 0, -0.58] },
      ];
    },
    hits: [[0, 0, -0.42, 0.1], [0, 0, -0.8, 0.1], [0.02, 0, -1.1, 0.1]],
    trail: [[0, 0, -0.2], [0.03, 0, -1.25]],
    swing: [[0, [0.42, -0.3, -0.55], [0.6, 0, 0]], [0.32, [0.62, 0.05, -0.35], [1.3, -1.0, -0.6]], [0.62, [-0.45, -0.7, -0.6], [-1.05, 1.15, 0.8]], [1, [0.42, -0.3, -0.55], [0.6, 0, 0]]],
    hitWindow: [0.32, 0.66],
  },
  {
    id: 'halberd', gripR: 0.034, name: 'Алебарда Стража', dmg: 48, ref: 6, minSpeed: 2.2, heavy: true, dur: 0.55, color: 0xffd080, skill: 'spear', reach: true,
    build() {
      const s = new THREE.Shape();
      s.moveTo(0, -0.1); s.lineTo(0.34, -0.24); s.quadraticCurveTo(0.44, 0, 0.34, 0.24); s.lineTo(0, 0.12); s.lineTo(0, -0.1);
      const axe = extr(s, 0.035); axe.rotateX(-R90); axe.translate(0, 0, -1.85);
      const tip = extr(blade2D(0.4, 0.1, 0.22), 0.025); tip.rotateX(-R90); tip.translate(0, 0, -1.98);
      const hook = new THREE.ConeGeometry(0.035, 0.22, 5); hook.rotateZ(R90); hook.translate(-0.12, 0, -1.85);
      return [
        { g: C(0.033, 0.033, 2.25), c: 0x3a2a20, r: [R90, 0, 0], p: [0, 0, -0.82] },
        { g: C(0.05, 0.05, 0.16), c: STEEL, r: [R90, 0, 0], p: [0, 0, -1.88] },
        { g: axe, c: EDGE }, { g: tip, c: EDGE }, { g: hook, c: GOLD },
        { g: C(0.04, 0.035, 0.08), c: GOLD, r: [R90, 0, 0], p: [0, 0, 0.3] },
      ];
    },
    hits: [[0, 0, -2.25, 0.12], [0.3, 0, -1.85, 0.2], [0, 0, -1.95, 0.1]],
    trail: [[0, 0, -1.5], [0, 0, -2.4]],
    swing: [[0, [0.3, -0.35, -0.2], [0.05, 0, 0]], [0.3, [0.3, -0.3, 0.15], [0.1, 0.05, 0]], [0.55, [0.12, -0.5, -1.0], [-0.25, 0.02, 0]], [1, [0.3, -0.35, -0.2], [0.05, 0, 0]]],
    hitWindow: [0.3, 0.7],
  },
];

// Лезвие разворачиваем ребром по линии костяшек (как держат настоящий меч):
// ширина клинка идёт вдоль оси Y рукояти, рукоять — по оси Z контроллера.
const rotZ = v => [-v[1], v[0], v[2], ...v.slice(3)];
for (const d of [...WEAPONS, ...LOOSE_WEAPONS]) { d.hits = d.hits.map(rotZ); d.trail = d.trail.map(rotZ); }

const builtCache = {};
export function buildWeaponMesh(def) {
  if (!builtCache[def.id]) { const geo = mergeColored(def.build()); geo.rotateZ(R90); builtCache[def.id] = { geo, ol: outlineFor(geo) }; }
  const b = builtCache[def.id];
  const mat = vcToon();
  mat.emissive = new THREE.Color(0x000000);
  addDissolve(mat);
  return partMesh(b.geo, b.ol, mat, 0.01);
}

// Растворение оружия: 0 — целое, 1 — исчезло. Край распада светится фиолетовым.
const DIS_NOISE = `
  float dHash(vec3 p){ p = fract(p*0.3183099+0.1); p *= 17.0; return fract(p.x*p.y*p.z*(p.x+p.y+p.z)); }
  float dNoise(vec3 x){ vec3 i = floor(x), f = fract(x); f = f*f*(3.0-2.0*f);
    return mix(mix(mix(dHash(i), dHash(i+vec3(1,0,0)), f.x), mix(dHash(i+vec3(0,1,0)), dHash(i+vec3(1,1,0)), f.x), f.y),
               mix(mix(dHash(i+vec3(0,0,1)), dHash(i+vec3(1,0,1)), f.x), mix(dHash(i+vec3(0,1,1)), dHash(i+vec3(1,1,1)), f.x), f.y), f.z); }`;
export function addDissolve(mat) {
  const u = { value: 0 };
  mat.userData.dis = u;
  mat.customProgramCacheKey = () => 'wdis';
  mat.onBeforeCompile = sh => {
    sh.uniforms.uDis = u;
    sh.vertexShader = 'varying vec3 vOP;\n' + sh.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\nvOP = position;');
    sh.fragmentShader = 'varying vec3 vOP;\nuniform float uDis;\n' + DIS_NOISE + '\n' + sh.fragmentShader
      .replace('void main() {', `void main() {
        float dn = dNoise(vOP*11.0)*0.7 + dNoise(vOP*31.0)*0.3;
        float dth = uDis*1.12 - 0.06;
        if (dn < dth) discard;
        float dEdge = uDis > 0.001 ? smoothstep(0.09, 0.0, dn - dth) : 0.0;`)
      .replace('#include <dithering_fragment>', '#include <dithering_fragment>\ngl_FragColor.rgb = mix(gl_FragColor.rgb, vec3(0.85,0.45,1.0)*2.2, dEdge);');
  };
  return u;
}
export function setDissolve(mesh, v) {
  const u = mesh.material && mesh.material.userData.dis; if (!u) return;
  u.value = v;
  for (const c of mesh.children) c.visible = v < 0.01;   // контур прячем, пока оружие собирается
}

// Латная перчатка босса — сжатый кулак, обхвативший рукоять.
// Оси как у WebXR grip space (правая рука): рукоять идёт по оси Z (−Z — в сторону большого пальца),
// тыльная сторона кисти смотрит в +X, ладонь — в −X, костяшки — в −Y, запястье и предплечье — в +Y/+Z.
// Левую руку получаем зеркалом по X.
let gauntGeo = null;
export function buildGauntlet(left) {
  if (!gauntGeo) {
    const DARK = 0x2a2236, PLATE = 0x3a2e4a, METAL = 0x9a90b0;
    const items = [
      { g: B(0.03, 0.1, 0.095), c: DARK, p: [0.038, -0.005, 0] },          // тыльная сторона кисти
      { g: B(0.012, 0.06, 0.06), c: PURPLE, p: [0.056, 0.0, 0] },           // фиолетовая пластина
      { g: B(0.028, 0.05, 0.085), c: PLATE, p: [-0.042, 0.042, 0.005] },    // основание ладони
    ];
    const zs = [-0.033, -0.011, 0.011, 0.033], len = [1, 1.05, 1, 0.85];
    zs.forEach((z, i) => {
      const k = len[i];
      items.push({ g: B(0.075 * k, 0.026, 0.02), c: PLATE, p: [0.0, -0.052, z] });               // основные фаланги (лицевая сторона кулака)
      items.push({ g: B(0.024, 0.05 * k, 0.02), c: PLATE, p: [-0.047, -0.027, z] });             // согнутые пальцы на ладонной стороне
      items.push({ g: B(0.03, 0.022, 0.022), c: DARK, p: [0.03, -0.058, z] });                   // костяшка
      items.push({ g: new THREE.ConeGeometry(0.011, 0.04, 4), c: METAL, p: [0.034, -0.078, z], r: [Math.PI, 0, 0] }); // шип на костяшке
    });
    // большой палец обхватывает рукоять со стороны −Z и ложится на указательный
    items.push({ g: B(0.024, 0.055, 0.024), c: PLATE, p: [-0.03, 0.012, -0.058], r: [0, 0, 0.5] });
    items.push({ g: B(0.022, 0.03, 0.022), c: DARK, p: [-0.04, -0.022, -0.052] });
    // запястье и наруч уходят назад вдоль предплечья
    items.push({ g: C(0.05, 0.068, 0.2, 8), c: PLATE, r: [Math.PI / 4, 0, 0], p: [0.006, 0.105, 0.085] });
    items.push({ g: C(0.072, 0.072, 0.03, 8), c: PURPLE, r: [Math.PI / 4, 0, 0], p: [0.006, 0.072, 0.052] });
    for (const s2 of [-1, 1]) items.push({ g: new THREE.ConeGeometry(0.022, 0.1, 5), c: METAL, p: [0.06, 0.12 + s2 * 0.02, 0.1 - s2 * 0.02], r: [0, 0, -1.2] });
    const geo = mergeColored(items); gauntGeo = { geo, ol: outlineFor(geo) };
  }
  const m = partMesh(gauntGeo.geo, gauntGeo.ol, vcToon(), 0.006);
  if (left) m.scale.x = -1;
  return m;
}

// Интерполяция позы для режима мыши
const _a = new THREE.Vector3(), _b = new THREE.Vector3(), _ea = new THREE.Euler(), _eb = new THREE.Euler(), _qa = new THREE.Quaternion(), _qb = new THREE.Quaternion();
export function swingPose(def, k, outPos, outQuat) {
  const s = def.swing;
  let i = 0; while (i < s.length - 2 && k > s[i + 1][0]) i++;
  const [t0, p0, r0] = s[i], [t1, p1, r1] = s[i + 1];
  let u = Math.min(1, Math.max(0, (k - t0) / (t1 - t0)));
  u = u * u * (3 - 2 * u);
  _a.set(...p0); _b.set(...p1); outPos.copy(_a.lerp(_b, u));
  // линейная интерполяция углов: дуга удара идёт так, как задумано (slerp срезал путь через верх)
  _ea.set(r0[0] + (r1[0] - r0[0]) * u, r0[1] + (r1[1] - r0[1]) * u, r0[2] + (r1[2] - r0[2]) * u, 'YXZ');
  outQuat.setFromEuler(_ea);
}
