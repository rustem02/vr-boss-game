// Латные руки Повелителя с настоящими пальцами.
// Каждая рука — один SkinnedMesh (+ контур), кости: ладонь, 4 пальца по 3 фаланги и большой палец.
// Оси как у WebXR grip space (правая рука): рукоять контроллера идёт вдоль Z (−Z — к большому пальцу),
// тыльная сторона кисти смотрит в +X, ладонь — в −X, пальцы в раскрытой руке — в −Y, запястье — в +Y/+Z.
// Левая рука — зеркало по X.
import * as THREE from 'three';
import { mergeGeometries, mergeVertices } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { gradientMap, PURPLE } from './toon.js';

const DARK = 0x2a2236, PLATE = 0x3a2e4a, METAL = 0x9a90b0, GLOW = 0xc070ff;
const PALM = new THREE.Vector3(0.044, 0, 0);           // центр ладони
const KNUCKLE_Y = -0.045;
const FINGERS = [                                      // z, длины фаланг
  { name: 'index', z: -0.034, L: [0.05, 0.034, 0.028] },
  { name: 'middle', z: -0.0115, L: [0.053, 0.036, 0.029] },
  { name: 'ring', z: 0.0115, L: [0.05, 0.034, 0.027] },
  { name: 'pinky', z: 0.034, L: [0.041, 0.028, 0.024] },
];
const THUMB_BASE = new THREE.Vector3(0.034, -0.002, -0.05);
const THUMB_L = [0.04, 0.032, 0.028];
const SPLAY = [0.13, 0.03, -0.07, -0.17];               // разведение пальцев в раскрытой ладони

// Положение фаланг вокруг рукояти радиуса r (сечение XY): каждая фаланга ложится концом на окружность.
export const GRIP_R = 0.034;
function wrapAngles(L, r = GRIP_R) {
  const R = r + 0.012;
  let S = new THREE.Vector2(PALM.x, KNUCKLE_Y), phi = -Math.PI / 2;
  const out = [];
  for (const l of L) {
    const s = S.length();
    let ca = (R * R - s * s - l * l) / (2 * l * s);
    let best = null;
    if (ca < -1) { best = Math.atan2(-S.y, -S.x); } // не дотягивается — прямо к центру
    else {
      ca = Math.min(1, ca);
      const a = Math.acos(ca), base = Math.atan2(S.y, S.x);
      for (const cand of [base + a, base - a]) {
        const E = new THREE.Vector2(S.x + l * Math.cos(cand), S.y + l * Math.sin(cand));
        if (S.x * E.y - S.y * E.x < 0) best = cand; // по часовой: обхват идёт от костяшек к ладони
      }
      if (best == null) best = base - a;
    }
    // угол сгиба = насколько повернули направление «по часовой»
    let th = phi - best; while (th < -Math.PI) th += Math.PI * 2; while (th > Math.PI) th -= Math.PI * 2;
    th = THREE.MathUtils.clamp(th, 0, 1.95);
    phi -= th;
    out.push(th);
    S = new THREE.Vector2(S.x + l * Math.cos(phi), S.y + l * Math.sin(phi));
  }
  return out;
}

const POSE = {
  open: [0.1, 0.1, 0.06],
  fist: [1.5, 1.75, 1.15],
};
// большой палец: направления трёх фаланг в системе ладони
const T_OPEN = [[-0.25, -0.45, -0.86], [-0.2, -0.55, -0.81], [-0.12, -0.62, -0.77]];
const T_UP = [[-0.05, -0.12, -0.99], [0.0, -0.05, -1], [0.05, 0.0, -1]];
const T_CLOSED = [[-0.35, -0.78, -0.52], [-0.85, -0.52, 0.05], [-0.75, -0.1, 0.65]];
const NEG_Y = new THREE.Vector3(0, -1, 0);

// ---- материалы со скиннингом ----
let toonMat = null, outlineMat = null;
function mats() {
  if (toonMat) return;
  toonMat = new THREE.MeshToonMaterial({ vertexColors: true, gradientMap: gradientMap() });
  outlineMat = new THREE.ShaderMaterial({
    uniforms: { w: { value: 0.006 }, c: { value: new THREE.Color(0x14081c) } },
    vertexShader: `#include <common>
#include <skinning_pars_vertex>
uniform float w;
void main(){
  #include <beginnormal_vertex>
  #include <skinbase_vertex>
  #include <skinnormal_vertex>
  #include <begin_vertex>
  #include <skinning_vertex>
  vec3 p = transformed + normalize(objectNormal) * w;
  gl_Position = projectionMatrix * modelViewMatrix * vec4(p, 1.0);
}`,
    fragmentShader: 'uniform vec3 c; void main(){ gl_FragColor = vec4(c, 1.0); }',
    side: THREE.BackSide,
  });
}

// ---- геометрия: куски, каждый привязан к одной кости ----
const _m = new THREE.Matrix4(), _q = new THREE.Quaternion(), _e = new THREE.Euler(), _v = new THREE.Vector3(), _s = new THREE.Vector3();
function piece(geo, color, bone, p = [0, 0, 0], r = [0, 0, 0], s = [1, 1, 1]) {
  let g = geo.index ? geo.toNonIndexed() : geo.clone();
  for (const k of Object.keys(g.attributes)) if (k !== 'position' && k !== 'normal') g.deleteAttribute(k);
  _q.setFromEuler(_e.set(...r)); _m.compose(_v.set(...p), _q, _s.set(...s));
  g.applyMatrix4(_m);
  const n = g.getAttribute('position').count, col = new THREE.Color(color);
  const c = new Float32Array(n * 3), si = new Uint16Array(n * 4), sw = new Float32Array(n * 4);
  for (let i = 0; i < n; i++) { c[i * 3] = col.r; c[i * 3 + 1] = col.g; c[i * 3 + 2] = col.b; si[i * 4] = bone; sw[i * 4] = 1; }
  g.setAttribute('color', new THREE.BufferAttribute(c, 3));
  g.setAttribute('skinIndex', new THREE.BufferAttribute(si, 4));
  g.setAttribute('skinWeight', new THREE.BufferAttribute(sw, 4));
  return g;
}
const B = (x, y, z) => new THREE.BoxGeometry(x, y, z);

let built = null;
function buildGeo() {
  if (built) return built;
  const parts = [];
  // кости: 0 — ладонь; пальцы 1..12; большой 13..15
  // ладонь (в координатах grip space, кость 0 стоит в PALM)
  const P = (x, y, z) => [x, y, z];
  parts.push(piece(B(0.022, 0.094, 0.094), PLATE, 0, P(0.041, 0.003, 0)));
  parts.push(piece(B(0.012, 0.086, 0.086), DARK, 0, P(0.057, 0.0, 0)));
  parts.push(piece(B(0.008, 0.04, 0.04), PURPLE, 0, P(0.064, 0.004, 0), [0, 0, 0], [1, 1, 1]));
  parts.push(piece(new THREE.OctahedronGeometry(0.018, 0), GLOW, 0, P(0.066, 0.004, 0), [0, 0, 0], [0.5, 1, 1]));
  // запястье и наруч
  parts.push(piece(new THREE.CylinderGeometry(0.05, 0.066, 0.19, 8), PLATE, 0, P(0.028, 0.1, 0.082), [Math.PI / 4, 0, 0]));
  parts.push(piece(new THREE.CylinderGeometry(0.07, 0.07, 0.028, 8), PURPLE, 0, P(0.028, 0.068, 0.05), [Math.PI / 4, 0, 0]));
  for (const s2 of [-1, 1]) parts.push(piece(new THREE.ConeGeometry(0.02, 0.09, 5), METAL, 0, P(0.08, 0.12 + s2 * 0.02, 0.1 - s2 * 0.02), [0, 0, -1.2]));
  // мякоть ладони у основания большого пальца
  parts.push(piece(B(0.02, 0.05, 0.03), PLATE, 0, P(0.03, 0.01, -0.036)));
  // пальцы: в позе привязки прямые, вдоль −Y
  FINGERS.forEach((f, i) => {
    let y = KNUCKLE_Y;
    f.L.forEach((l, j) => {
      const bone = 1 + i * 3 + j, w = 0.019 - j * 0.0015, t = 0.022 - j * 0.002;
      if (j < 2) {
        parts.push(piece(B(t, l, w), PLATE, bone, P(PALM.x, y - l / 2, f.z)));
        parts.push(piece(B(0.008, l * 0.8, w * 0.8), DARK, bone, P(PALM.x + t / 2 + 0.002, y - l / 2, f.z)));        // пластина сверху
        parts.push(piece(new THREE.SphereGeometry(w * 0.55, 8, 6), DARK, bone, P(PALM.x, y, f.z)));                   // сустав
        if (j === 0) parts.push(piece(new THREE.ConeGeometry(0.008, 0.026, 4), METAL, bone, P(PALM.x + 0.022, y - 0.012, f.z), [0, 0, -Math.PI / 2])); // шип на костяшке
      } else {
        parts.push(piece(B(t, l * 0.55, w), PLATE, bone, P(PALM.x, y - l * 0.275, f.z)));
        parts.push(piece(new THREE.ConeGeometry(w * 0.55, l * 0.75, 4), METAL, bone, P(PALM.x, y - l * 0.55 - l * 0.3, f.z), [Math.PI, Math.PI / 4, 0])); // коготь
        parts.push(piece(new THREE.SphereGeometry(w * 0.5, 8, 6), DARK, bone, P(PALM.x, y, f.z)));
      }
      y -= l;
    });
  });
  // большой палец (в привязке тоже вдоль −Y от основания)
  let ty = THUMB_BASE.y;
  THUMB_L.forEach((l, j) => {
    const bone = 13 + j, r = 0.013 - j * 0.0015;
    if (j < 2) parts.push(piece(new THREE.CapsuleGeometry(r, l - r * 1.2, 3, 8), PLATE, bone, P(THUMB_BASE.x, ty - l / 2, THUMB_BASE.z)));
    else {
      parts.push(piece(new THREE.CapsuleGeometry(r, l * 0.35, 3, 8), PLATE, bone, P(THUMB_BASE.x, ty - l * 0.3, THUMB_BASE.z)));
      parts.push(piece(new THREE.ConeGeometry(r * 0.9, l * 0.7, 4), METAL, bone, P(THUMB_BASE.x, ty - l * 0.78, THUMB_BASE.z), [Math.PI, Math.PI / 4, 0]));
    }
    parts.push(piece(new THREE.SphereGeometry(r * 1.05, 8, 6), DARK, bone, P(THUMB_BASE.x, ty, THUMB_BASE.z)));
    ty -= l;
  });
  const geo = mergeGeometries(parts, false);
  // контур: сглаженные нормали, вершины сливаются только внутри одной кости
  const og = new THREE.BufferGeometry();
  og.setAttribute('position', geo.getAttribute('position').clone());
  og.setAttribute('skinIndex', geo.getAttribute('skinIndex').clone());
  og.setAttribute('skinWeight', geo.getAttribute('skinWeight').clone());
  const outline = mergeVertices(og, 1e-4); outline.computeVertexNormals();
  built = { geo, outline };
  return built;
}

export class Hand {
  constructor(left) {
    mats();
    const { geo, outline } = buildGeo();
    this.left = left;
    this.root = new THREE.Group();
    if (left) this.root.scale.x = -1;
    // кости
    const bones = [];
    const palm = new THREE.Bone(); palm.position.copy(PALM); bones.push(palm);
    this.fingers = FINGERS.map((f, i) => {
      const chain = [];
      let parent = palm, base = new THREE.Vector3(PALM.x, KNUCKLE_Y, f.z);
      f.L.forEach((l, j) => {
        const b = new THREE.Bone();
        if (j === 0) b.position.set(0, KNUCKLE_Y - PALM.y, f.z - PALM.z); else b.position.set(0, -f.L[j - 1], 0);
        parent.add(b); bones.push(b); chain.push(b); parent = b;
      });
      return { bones: chain, L: f.L, wraps: {}, cur: 0.3, splay: SPLAY[i] };
    });
    this.thumb = [];
    {
      let parent = palm;
      THUMB_L.forEach((l, j) => {
        const b = new THREE.Bone();
        if (j === 0) b.position.copy(THUMB_BASE).sub(PALM); else b.position.set(0, -THUMB_L[j - 1], 0);
        parent.add(b); bones.push(b); this.thumb.push(b); parent = b;
      });
    }
    this.root.add(palm);
    this.mesh = new THREE.SkinnedMesh(geo, toonMat);
    this.outline = new THREE.SkinnedMesh(outline, outlineMat);
    this.mesh.frustumCulled = this.outline.frustumCulled = false;
    this.outline.raycast = () => {};
    this.root.add(this.mesh, this.outline);
    this.root.updateMatrixWorld(true);
    this.skeleton = new THREE.Skeleton(bones);
    this.mesh.bind(this.skeleton); this.outline.bind(this.skeleton);
    // цели: значения сгиба 0..1
    this.target = { index: 0.3, middle: 0.3, ring: 0.3, pinky: 0.3, thumb: 0.3, up: 0, wrap: false, spread: 0, wrapR: GRIP_R };
    this.cur = { index: 0.3, middle: 0.3, ring: 0.3, pinky: 0.3, thumb: 0.3, up: 0, wrap: 0, spread: 0 };
    this._q = new THREE.Quaternion(); this._q2 = new THREE.Quaternion(); this._d = new THREE.Vector3(); this._d2 = new THREE.Vector3();
    this.apply();
  }
  // поза одной командой
  pose(o) { Object.assign(this.target, o); }
  update(dt) {
    const k = Math.min(1, dt * 22), T = this.target, C = this.cur;
    for (const n of ['index', 'middle', 'ring', 'pinky', 'thumb', 'up', 'spread']) C[n] += (T[n] - C[n]) * k;
    C.wrap += ((T.wrap ? 1 : 0) - C.wrap) * k;
    this.apply();
  }
  apply() {
    const C = this.cur;
    FINGERS.forEach((f, i) => {
      const F = this.fingers[i], c = C[f.name];
      const r = Math.round((this.target.wrapR || GRIP_R) * 1000) / 1000;
      const wrap = F.wraps[r] || (F.wraps[r] = wrapAngles(F.L, r));
      F.bones.forEach((b, j) => {
        const closed = POSE.fist[j] + (wrap[j] - POSE.fist[j]) * C.wrap;
        const a = POSE.open[j] + (closed - POSE.open[j]) * c;
        b.rotation.set(j === 0 ? F.splay * C.spread * (1 - c) + F.splay * 0.25 : 0, 0, -a);
      });
    });
    // большой палец: направления фаланг смешиваем и переводим в локальные повороты костей
    let parentQ = this._q2.identity();
    for (let j = 0; j < 3; j++) {
      const d = this._d.set(...T_OPEN[j]).lerp(this._d2.set(...T_UP[j]), C.up).lerp(this._d2.set(...T_CLOSED[j]), C.thumb).normalize();
      const world = this._q.setFromUnitVectors(NEG_Y, d);
      const local = parentQ.clone().invert().multiply(world);
      this.thumb[j].quaternion.copy(local);
      parentQ = world.clone();
    }
  }
}
