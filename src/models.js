// Готовые модели (CC0): KayKit Adventurers/Skeletons (Kay Lousberg) и Quaternius Ultimate Modular Women/Characters.
// Скелетные модели заранее «запечены» в жёсткие части тела (голова, плечо, предплечье, бедро, голень...),
// чтобы работало расчленение. Здесь же — расы: другие пропорции, цвет кожи, уши, бороды, клыки.
import * as THREE from 'three';
import { MQ, MODEL_META, MODEL_B64 } from './models-data.js';
import { mergeColored, outlineFor } from './toon.js';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';

let BUF = null;
function buf() {
  if (BUF) return BUF;
  const s = atob(MODEL_B64), u = new Uint8Array(s.length);
  for (let i = 0; i < s.length; i++) u[i] = s.charCodeAt(i);
  return (BUF = u.buffer);
}

// Расы: sL — длина ног, sB — длина тела, wB/wL — ширина тела/ног, sH — размер головы
export const RACES = {
  human: { name: 'Человек', sL: 1, sB: 1, wB: 1, wL: 1, sH: 1, skins: [null, [235, 180, 140], [150, 100, 70]] },
  elf: { name: 'Эльф', sL: 1.14, sB: 1.04, wB: 0.86, wL: 0.88, sH: 0.94, skins: [[255, 232, 218], [240, 215, 230]], ears: true },
  dwarf: { name: 'Гном', sL: 0.62, sB: 0.86, wB: 1.32, wL: 1.25, sH: 1.06, skins: [[240, 170, 130], [215, 150, 115]], beard: true },
  orc: { name: 'Орк', sL: 1.0, sB: 1.1, wB: 1.38, wL: 1.2, sH: 0.96, skins: [[120, 170, 90], [100, 140, 80], [140, 150, 95]], tusks: true },
  halfling: { name: 'Полурослик', sL: 0.66, sB: 0.78, wB: 1.0, wL: 1.0, sH: 0.92, skins: [[250, 205, 165], [220, 170, 130]] },
};
const BODY = new Set(['hips', 'torso', 'armL', 'armR', 'foreL', 'foreR', 'weapon', 'offhand']);
const LEGS = new Set(['legL', 'legR', 'shinL', 'shinR']);
const BEARDS = [0x8a4a20, 0xd07a30, 0x505050, 0xe0e0e0, 0x3a2414];

function raceXform(meta, race) {
  const R = RACES[race], hipY = meta.piv.hips[1], neck = meta.piv.head;
  const body = (x, y, z) => [x * R.wB, hipY * R.sL + (y - hipY) * R.sB, z * R.wB];
  const nk = body(...neck);
  return (k, x, y, z) => {
    if (LEGS.has(k)) return [x * R.wL, y * R.sL, z * R.wL];
    if (k === 'head') return [nk[0] + (x - neck[0]) * R.sH, nk[1] + (y - neck[1]) * R.sH, nk[2] + (z - neck[2]) * R.sH];
    return body(x, y, z);
  };
}

const cache = {};
// opts: { race, skin (индекс варианта цвета кожи), weaponItems, offhandItems }
export function buildModel(id, race = 'human', skinIdx = 0, extra = {}) {
  const key = id + '|' + race + '|' + skinIdx + '|' + (extra.key || '');
  if (cache[key]) return cache[key];
  const meta = MODEL_META[id], R = RACES[race], ab = buf();
  const xf = raceXform(meta, race);
  const skinTo = meta.skin && R.skins[skinIdx % R.skins.length];
  const c = new THREE.Color();
  const built = {}, abs = {};
  const piv = k => meta.piv[k] ? xf(BODY.has(k) || LEGS.has(k) || k === 'head' ? k : 'torso', ...meta.piv[k]) : null;
  for (const P of meta.parts) {
    const pv = piv(P.n);
    let off = P.o;
    const q = new Int16Array(ab, off, P.nv * 3); off += P.nv * 6;
    const col = new Uint8Array(ab, off, P.nv * 3); off += P.nv * 3;
    const sk = new Uint8Array(ab, off, P.nv); off += P.nv; if (off % 2) off++;
    const idx = new Uint16Array(ab, off, P.ni);
    const pos = new Float32Array(P.nv * 3), cl = new Float32Array(P.nv * 3), ap = new Float32Array(P.nv * 3);
    for (let i = 0; i < P.nv; i++) {
      const a = xf(P.n, q[i * 3] / MQ, q[i * 3 + 1] / MQ, q[i * 3 + 2] / MQ);
      ap[i * 3] = a[0]; ap[i * 3 + 1] = a[1]; ap[i * 3 + 2] = a[2];
      pos[i * 3] = a[0] - pv[0]; pos[i * 3 + 1] = a[1] - pv[1]; pos[i * 3 + 2] = a[2] - pv[2];
      let r = col[i * 3], g = col[i * 3 + 1], b = col[i * 3 + 2];
      if (sk[i] && skinTo) { r = Math.min(255, skinTo[0] * r / meta.skin[0]); g = Math.min(255, skinTo[1] * g / meta.skin[1]); b = Math.min(255, skinTo[2] * b / meta.skin[2]); }
      if (id.startsWith('q_')) { r = Math.min(255, r * 1.25 + 12); g = Math.min(255, g * 1.25 + 12); b = Math.min(255, b * 1.25 + 12); } // реалистичные модели чуть светлее, под общий мультяшный свет
      c.setRGB(r / 255, g / 255, b / 255, THREE.SRGBColorSpace);
      cl[i * 3] = c.r; cl[i * 3 + 1] = c.g; cl[i * 3 + 2] = c.b;
    }
    let geo = new THREE.BufferGeometry();
    geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    geo.setAttribute('color', new THREE.BufferAttribute(cl, 3));
    geo.setIndex(new THREE.BufferAttribute(new Uint16Array(idx), 1));
    geo = geo.toNonIndexed(); geo.computeVertexNormals();
    built[P.n] = { pivot: pv, parent: P.par, geo };
    abs[P.n] = ap;
  }
  for (const k of Object.keys(meta.piv)) if (!built[k]) built[k] = { pivot: piv(k), parent: { head: 'torso', armL: 'torso', armR: 'torso', foreL: 'armL', foreR: 'armR', shinL: 'legL', shinR: 'legR', weapon: 'foreR', offhand: 'foreL' }[k] || null };
  // расовые детали — на голову
  if (built.head && (R.ears || R.beard || R.tusks)) {
    const a = abs.head; let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9, z1 = -1e9;
    for (let i = 0; i < a.length; i += 3) { x0 = Math.min(x0, a[i]); x1 = Math.max(x1, a[i]); y0 = Math.min(y0, a[i + 1]); y1 = Math.max(y1, a[i + 1]); z1 = Math.max(z1, a[i + 2]); }
    const pv = built.head.pivot, h = y1 - y0, w = (x1 - x0) / 2, cx = (x0 + x1) / 2;
    const rel = (x, y, z) => [x - pv[0], y - pv[1], z - pv[2]];
    const skinHex = skinTo ? new THREE.Color().setRGB(skinTo[0] / 255, skinTo[1] / 255, skinTo[2] / 255, THREE.SRGBColorSpace).getHex() : 0xffd0b0;
    const items = [];
    if (R.ears) for (const s of [-1, 1]) items.push({ g: new THREE.ConeGeometry(0.035 * h * 3, 0.22 * h * 3 / 2, 4), c: skinHex, p: rel(cx + s * w * 0.9, y0 + h * 0.42, (z1 - 0.15 * h)), r: [0, 0, -s * 1.15] });
    if (R.beard) { const bc = BEARDS[(skinIdx * 7 + id.length) % BEARDS.length]; items.push({ g: new THREE.ConeGeometry(w * 0.55, h * 0.55, 7), c: bc, p: rel(cx, y0 + h * 0.12, z1 - h * 0.12), r: [Math.PI + 0.35, 0, 0] }, { g: new THREE.SphereGeometry(w * 0.4, 8, 6), c: bc, p: rel(cx, y0 + h * 0.3, z1 - h * 0.12), s: [1.2, 0.6, 0.7] }); }
    if (R.tusks) for (const s of [-1, 1]) items.push({ g: new THREE.ConeGeometry(0.018 * h * 3, 0.06 * h * 3, 5), c: 0xfff4dc, p: rel(cx + s * w * 0.28, y0 + h * 0.3, z1 - h * 0.02), r: [-0.3, 0, s * 0.2] });
    const add = mergeColored(items);
    built.head.geo = mergeGeometries([built.head.geo, add], false);
  }
  // оружие из процедурных деталей (у моделей Quaternius своего оружия нет)
  for (const [k, items] of [['weapon', extra.weaponItems], ['offhand', extra.offhandItems]]) {
    if (items && items.length && !built[k].geo) { built[k].geo = mergeColored(items); built[k].proc = true; }
  }
  const heavy = id.startsWith('q_');
  for (const k in built) if (built[k].geo && !heavy) built[k].outline = outlineFor(built[k].geo);
  // концы костей для выбора места разреза и центры кусков (в координатах части)
  const loc = (k, p) => p && built[k] ? [p[0] - built[k].pivot[0], p[1] - built[k].pivot[1], p[2] - built[k].pivot[2]] : null;
  const E = meta.ends, X = (k, p) => p ? xf(k, ...p) : null;
  const ends = {
    head: loc('head', X('head', E.head)), torso: loc('torso', built.head.pivot),
    foreL: loc('foreL', X('foreL', E.foreL)), foreR: loc('foreR', X('foreR', E.foreR)),
    shinL: loc('shinL', X('shinL', E.shinL)), shinR: loc('shinR', X('shinR', E.shinR)),
  };
  const centers = {};
  for (const k in built) if (abs[k]) { const a = abs[k]; let sx = 0, sy = 0, sz = 0, n = a.length / 3; for (let i = 0; i < a.length; i += 3) { sx += a[i]; sy += a[i + 1]; sz += a[i + 2]; } centers[k] = loc(k, [sx / n, sy / n, sz / n]); }
  let top = 0; for (const k in abs) { const a = abs[k]; for (let i = 1; i < a.length; i += 3) top = Math.max(top, a[i]); }
  return (cache[key] = { built, ends, centers, top, hipY: built.hips.pivot[1] });
}
export const hasModel = id => !!MODEL_META[id];
