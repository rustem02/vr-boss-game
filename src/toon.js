// Аниме-стиль: тун-шейдинг (3 ступени света) + чёрный контур методом "inverted hull".
import * as THREE from 'three';
import { mergeGeometries, mergeVertices } from 'three/examples/jsm/utils/BufferGeometryUtils.js';

let grad = null;
export function gradientMap() {
  if (grad) return grad;
  const d = new Uint8Array([90, 90, 110, 255, 175, 170, 190, 255, 255, 255, 255, 255]);
  grad = new THREE.DataTexture(d, 3, 1, THREE.RGBAFormat);
  grad.minFilter = grad.magFilter = THREE.NearestFilter;
  grad.needsUpdate = true;
  return grad;
}

const matCache = new Map();
export function toon(color, opts = {}) {
  const key = color + '|' + JSON.stringify(opts);
  if (matCache.has(key)) return matCache.get(key);
  const m = new THREE.MeshToonMaterial({ color, gradientMap: gradientMap(), ...opts });
  matCache.set(key, m);
  return m;
}

export function vcToon() {
  return new THREE.MeshToonMaterial({ vertexColors: true, gradientMap: gradientMap() });
}

const outlineCache = new Map();
export function outlineMat(width = 0.012, color = 0x14081c) {
  const key = width + '|' + color;
  if (outlineCache.has(key)) return outlineCache.get(key);
  const m = new THREE.ShaderMaterial({
    uniforms: { w: { value: width }, c: { value: new THREE.Color(color) } },
    vertexShader: 'uniform float w; void main(){ vec3 p = position + normalize(normal) * w; gl_Position = projectionMatrix * modelViewMatrix * vec4(p, 1.0); }',
    fragmentShader: 'uniform vec3 c; void main(){ gl_FragColor = vec4(c, 1.0); }',
    side: THREE.BackSide,
  });
  outlineCache.set(key, m);
  return m;
}

const smoothCache = new WeakMap();
export function smoothGeo(geo) {
  if (smoothCache.has(geo)) return smoothCache.get(geo);
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', geo.getAttribute('position').clone());
  if (geo.index) g.setIndex(geo.index.clone());
  const m = mergeVertices(g, 1e-4);
  m.computeVertexNormals();
  smoothCache.set(geo, m);
  return m;
}

// Меш с контуром. Контур — дочерний объект, двигается вместе с мешем.
export function mesh(geo, mat, outline = 0.012) {
  const m = new THREE.Mesh(geo, mat);
  if (outline > 0) {
    const o = new THREE.Mesh(smoothGeo(geo), outlineMat(outline));
    o.raycast = () => {};
    m.add(o);
  }
  return m;
}

// Собирает много примитивов разного цвета в одну геометрию с цветами вершин.
// items: [{g: geometry, c: color, p:[x,y,z], r:[x,y,z], s:[x,y,z] | number}]
const _m = new THREE.Matrix4(), _q = new THREE.Quaternion(), _e = new THREE.Euler(), _v = new THREE.Vector3(), _s = new THREE.Vector3();
export function mergeColored(items) {
  const geos = [];
  for (const it of items) {
    let g = it.g.index ? it.g.toNonIndexed() : it.g.clone();
    for (const k of Object.keys(g.attributes)) if (k !== 'position' && k !== 'normal') g.deleteAttribute(k);
    _e.set(...(it.r || [0, 0, 0]));
    _q.setFromEuler(_e);
    _v.set(...(it.p || [0, 0, 0]));
    if (typeof it.s === 'number') _s.setScalar(it.s); else _s.set(...(it.s || [1, 1, 1]));
    _m.compose(_v, _q, _s);
    g.applyMatrix4(_m);
    const col = new THREE.Color(it.c);
    const n = g.getAttribute('position').count;
    const arr = new Float32Array(n * 3);
    for (let i = 0; i < n; i++) { arr[i * 3] = col.r; arr[i * 3 + 1] = col.g; arr[i * 3 + 2] = col.b; }
    g.setAttribute('color', new THREE.BufferAttribute(arr, 3));
    geos.push(g);
  }
  return mergeGeometries(geos, false);
}

// Геометрия-контур для слитой геометрии: сглаженные нормали без цвета.
export function outlineFor(geo) {
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', geo.getAttribute('position').clone());
  const m = mergeVertices(g, 1e-4);
  m.computeVertexNormals();
  return m;
}

export function partMesh(geo, outlineGeo, mat, width = 0.012) {
  const m = new THREE.Mesh(geo, mat);
  if (width > 0) {
    const o = new THREE.Mesh(outlineGeo, outlineMat(width));
    o.raycast = () => {};
    m.add(o);
  }
  return m;
}

// Простые canvas-текстуры
export function canvasTex(w, h, draw) {
  const c = document.createElement('canvas');
  c.width = w; c.height = h;
  const ctx = c.getContext('2d');
  draw(ctx, w, h);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 4;
  return t;
}

export const PURPLE = 0xa040ff;
export const PURPLE_HOT = 0xd890ff;
export const PURPLE_DEEP = 0x5a10b0;
