// Спецэффекты магии: энергетические сферы, руны, вихрь заряда, слоистый луч, взрывы.
// Всё на дешёвых шейдерах (без постобработки), чтобы держать 72-90 кадров на Quest.
import * as THREE from 'three';
import { roomRayLength } from './world.js';
import { canvasTex, PURPLE } from './toon.js';

export const TIME = { value: 0 };           // общее время для всех шейдеров
const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3();

// ---------- энергетический материал: френель + бегущие разводы ----------
const energyVS = `
  varying vec3 vN; varying vec3 vV; varying vec3 vP; varying vec2 vUv;
  void main(){
    vUv = uv; vP = position;
    vec4 wp = modelMatrix * vec4(position, 1.0);
    vN = normalize(mat3(modelMatrix) * normal);
    vV = normalize(cameraPosition - wp.xyz);
    gl_Position = projectionMatrix * viewMatrix * wp;
  }`;
const energyFS = `
  uniform float uTime; uniform vec3 uColor; uniform vec3 uHot; uniform float uPower; uniform float uRim; uniform float uSpeed;
  varying vec3 vN; varying vec3 vV; varying vec3 vP; varying vec2 vUv;
  float h(vec3 p){ return fract(sin(dot(p, vec3(12.9898,78.233,45.164))) * 43758.5453); }
  float n3(vec3 p){ vec3 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
    return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),
               mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z); }
  void main(){
    float fr = pow(1.0 - abs(dot(normalize(vN), normalize(vV))), uRim);
    vec3 q = normalize(vP) * 3.0;
    float t = uTime * uSpeed;
    float s = n3(q + vec3(t, -t*0.7, t*0.4)) * 0.6 + n3(q*2.3 - vec3(t*1.3)) * 0.4;
    float veins = smoothstep(0.55, 0.62, s) - smoothstep(0.62, 0.75, s);
    vec3 c = mix(uColor, uHot, clamp(fr*1.2 + veins, 0.0, 1.0));
    float a = clamp(fr * 1.3 + veins * 0.9 + 0.12, 0.0, 1.0) * uPower;
    gl_FragColor = vec4(c * (1.0 + veins), a);
  }`;
export function energyMat(color = PURPLE, hot = 0xffe8ff, o = {}) {
  return new THREE.ShaderMaterial({
    uniforms: { uTime: TIME, uColor: { value: new THREE.Color(color) }, uHot: { value: new THREE.Color(hot) }, uPower: { value: o.power ?? 1 }, uRim: { value: o.rim ?? 1.6 }, uSpeed: { value: o.speed ?? 1.5 } },
    vertexShader: energyVS, fragmentShader: energyFS,
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: o.side ?? THREE.FrontSide,
  });
}

// ---------- текстура рунического круга ----------
const RUNES = 'ᚠᚢᚦᚨᚱᚲᚷᚹᚺᚾᛁᛃᛇᛈᛉᛊᛏᛒᛖᛗᛚᛜᛞᛟ';
let runeTex = null, glowTex = null, streakTex = null;
function textures() {
  if (runeTex) return;
  runeTex = canvasTex(256, 256, (c, w, h) => {
    c.translate(128, 128); c.strokeStyle = '#fff'; c.fillStyle = '#fff';
    c.lineWidth = 5; c.beginPath(); c.arc(0, 0, 120, 0, 7); c.stroke();
    c.lineWidth = 3; c.beginPath(); c.arc(0, 0, 92, 0, 7); c.stroke();
    c.lineWidth = 2; c.beginPath(); c.arc(0, 0, 60, 0, 7); c.stroke();
    // шестиконечная звезда
    c.lineWidth = 3; c.beginPath();
    for (let i = 0; i <= 6; i++) { const a = i * Math.PI * 2 / 3 - Math.PI / 2; c[i ? 'lineTo' : 'moveTo'](Math.cos(a) * 88, Math.sin(a) * 88); } c.stroke();
    c.beginPath();
    for (let i = 0; i <= 6; i++) { const a = i * Math.PI * 2 / 3 + Math.PI / 2; c[i ? 'lineTo' : 'moveTo'](Math.cos(a) * 88, Math.sin(a) * 88); } c.stroke();
    c.font = 'bold 22px serif'; c.textAlign = 'center'; c.textBaseline = 'middle';
    for (let i = 0; i < 16; i++) { const a = i / 16 * Math.PI * 2; c.save(); c.rotate(a); c.fillText(RUNES[i % RUNES.length], 0, -106); c.restore(); }
  });
  glowTex = canvasTex(128, 128, (c) => {
    const g = c.createRadialGradient(64, 64, 0, 64, 64, 64);
    g.addColorStop(0, 'rgba(255,255,255,1)'); g.addColorStop(0.25, 'rgba(255,255,255,0.6)'); g.addColorStop(1, 'rgba(255,255,255,0)');
    c.fillStyle = g; c.fillRect(0, 0, 128, 128);
  });
  // полосы для луча: бегут вдоль, повторяются по V
  streakTex = canvasTex(64, 256, (c, w, h) => {
    c.fillStyle = '#000'; c.fillRect(0, 0, w, h);
    for (let i = 0; i < 26; i++) {
      const x = Math.random() * w, y = Math.random() * h, l = 20 + Math.random() * 70, a = 0.3 + Math.random() * 0.7;
      const g = c.createLinearGradient(0, y, 0, y + l); g.addColorStop(0, 'rgba(255,255,255,0)'); g.addColorStop(0.5, `rgba(255,255,255,${a})`); g.addColorStop(1, 'rgba(255,255,255,0)');
      c.fillStyle = g; c.fillRect(x, y, 2 + Math.random() * 5, l);
    }
  });
  streakTex.wrapS = streakTex.wrapT = THREE.RepeatWrapping;
}
export function runeTexture() { textures(); return runeTex; }

export function runeCircle(radius, color = 0xd090ff, opacity = 0.9) {
  textures();
  const m = new THREE.Mesh(new THREE.PlaneGeometry(radius * 2, radius * 2), new THREE.MeshBasicMaterial({ map: runeTex, color, transparent: true, opacity, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }));
  m.renderOrder = 9;
  return m;
}
export function glowSprite(size, color = PURPLE, opacity = 1) {
  textures();
  const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: glowTex, color, transparent: true, opacity, blending: THREE.AdditiveBlending, depthWrite: false }));
  s.scale.setScalar(size); s.renderOrder = 10;
  return s;
}

// ---------- сфера заряда (в ладони и общая двуручная) ----------
export function chargeOrb(r, big = false) {
  const g = new THREE.Group();
  const core = new THREE.Mesh(new THREE.SphereGeometry(r * 0.55, 12, 8), new THREE.MeshBasicMaterial({ color: 0xffffff }));
  const shell = new THREE.Mesh(new THREE.SphereGeometry(r, 18, 12), energyMat(PURPLE, 0xffe0ff, { rim: 1.4, speed: 2.2 }));
  const outer = new THREE.Mesh(new THREE.SphereGeometry(r * 1.7, 16, 10), energyMat(0x6a20c0, 0xd090ff, { rim: 2.6, speed: -1.2, power: 0.7 }));
  const glow = glowSprite(r * 7, PURPLE, 0.55);
  g.add(core, shell, outer, glow);
  const rings = [];
  if (big) {
    for (let i = 0; i < 2; i++) { const c = runeCircle(r * (2.0 + i * 0.8), i ? 0xff9cff : 0xc080ff, 0.8); g.add(c); rings.push(c); }
  } else {
    const ring = new THREE.Mesh(new THREE.TorusGeometry(r * 1.45, r * 0.06, 4, 28), new THREE.MeshBasicMaterial({ color: 0xf0c8ff, transparent: true, opacity: 0.8, blending: THREE.AdditiveBlending, depthWrite: false }));
    g.add(ring); rings.push(ring);
  }
  g.userData = { core, shell, outer, glow, rings, halo: outer, big };
  return g;
}
// k — заряд 0..1, full — полностью заряжен, t — время
export function animateOrb(o, k, t, camera) {
  const U = o.userData;
  U.shell.material.uniforms.uPower.value = 0.6 + 0.6 * k;
  U.outer.material.uniforms.uPower.value = 0.35 + 0.65 * k;
  U.glow.material.opacity = 0.3 + 0.6 * k;
  U.core.scale.setScalar(0.7 + 0.5 * k + (k >= 1 ? Math.sin(t * 40) * 0.12 : 0));
  if (U.big) {
    // руны всегда смотрят на игрока и крутятся в разные стороны
    for (let i = 0; i < U.rings.length; i++) {
      const R = U.rings[i];
      if (camera) { R.quaternion.copy(o.quaternion).invert().multiply(camera.getWorldQuaternion(new THREE.Quaternion())); }
      R.rotateZ((i ? -1 : 1) * t * (0.8 + k * 2.5));
      R.material.opacity = (0.25 + 0.65 * k) * (k >= 1 ? 0.85 + Math.sin(t * 20) * 0.15 : 1);
      R.scale.setScalar(0.4 + 0.6 * k);
    }
  } else {
    const R = U.rings[0];
    R.rotation.x = t * 2.3; R.rotation.y = t * 1.7;
    R.material.opacity = 0.3 + 0.6 * k;
  }
}

// ---------- взрыв: вспышка, ударная сфера, столб света, кольцо ----------
export function explosion(fx, p, radius, o = {}) {
  textures();
  const color = o.color ?? PURPLE, P = fx.particles;
  // ударная сфера
  if (o.sphere !== false) {
  const sph = new THREE.Mesh(new THREE.SphereGeometry(1, 20, 12), energyMat(color, 0xffffff, { rim: 1.1, speed: 3 }));
  sph.position.copy(p);
  fx.add(sph, o.life ?? 0.55, (it, k) => { sph.scale.setScalar(0.2 + radius * Math.pow(k, 0.45)); sph.material.uniforms.uPower.value = (1 - k) * 1.4; }, () => sph.geometry.dispose());
  }
  // вспышка
  const fl = glowSprite(radius * 2.2, 0xffffff, o.flash ?? 1); fl.position.copy(p);
  fx.add(fl, 0.3, (it, k) => { fl.material.opacity = (o.flash ?? 1) * (1 - k); fl.scale.setScalar(radius * (1.4 + k * 1.6)); });
  const fl2 = glowSprite(radius * 3, color, 0.8); fl2.position.copy(p);
  fx.add(fl2, 0.6, (it, k) => { fl2.material.opacity = 0.8 * (1 - k); });
  // столб света
  if (o.pillar !== false) {
    const geo = new THREE.CylinderGeometry(1, 1, 1, 12, 1, true); geo.translate(0, 0.5, 0);
    const col = new THREE.Mesh(geo, energyMat(color, 0xffffff, { rim: 0.8, speed: 4, side: THREE.DoubleSide }));
    col.position.set(p.x, Math.max(0, p.y - 0.4), p.z);
    const H = o.height ?? radius * 3;
    fx.add(col, 0.5, (it, k) => { const w = radius * 0.35 * (1 - k * 0.7); col.scale.set(w, H * Math.min(1, k * 4), w); col.material.uniforms.uPower.value = 1 - k; }, () => geo.dispose());
  }
  // кольца по земле
  if (p.y < 1.5) { fx.ring(p, color, radius * 1.3, 0.45); fx.ring(p, 0xffffff, radius * 0.8, 0.3); }
  // искры и звёзды
  P.burst(p, o.sparks ?? 50, color, radius * 3, 0.16, 0.7, { star: true, up: 0.6 });
  P.burst(p, Math.round((o.sparks ?? 50) * 0.5), 0xffffff, radius * 4, 0.09, 0.45, { grav: 6 });
  if (o.star !== false) fx.impact(p, 'purple', radius * 1.5);
}

// ---------- слоистый луч ----------
const beamCyl = new THREE.CylinderGeometry(1, 1, 1, 14, 1, true); beamCyl.translate(0, 0.5, 0); beamCyl.rotateX(Math.PI / 2);
const beamVS = `varying vec2 vUv; varying vec3 vN; varying vec3 vV;
  void main(){ vUv=uv; vec4 wp=modelMatrix*vec4(position,1.0); vN=normalize(mat3(modelMatrix)*normal); vV=normalize(cameraPosition-wp.xyz); gl_Position=projectionMatrix*viewMatrix*wp; }`;
const beamFS = `uniform float uTime; uniform vec3 uColor; uniform float uPower; uniform sampler2D uTex; uniform float uScroll; uniform float uLen;
  varying vec2 vUv; varying vec3 vN; varying vec3 vV;
  void main(){
    float fr = abs(dot(normalize(vN), normalize(vV)));          // центр луча ярче краёв
    float s = texture2D(uTex, vec2(vUv.x*2.0, vUv.y*uLen*0.25 - uTime*uScroll)).r;
    float a = (pow(fr, 1.5) * 0.8 + s * 0.7) * uPower;
    gl_FragColor = vec4(uColor * (1.0 + s), a);
  }`;
function beamLayer(color, scroll, power) {
  textures();
  const m = new THREE.ShaderMaterial({
    uniforms: { uTime: TIME, uColor: { value: new THREE.Color(color) }, uPower: { value: power }, uTex: { value: streakTex }, uScroll: { value: scroll }, uLen: { value: 20 } },
    vertexShader: beamVS, fragmentShader: beamFS, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide,
  });
  const mesh = new THREE.Mesh(beamCyl, m); mesh.frustumCulled = false; mesh.renderOrder = 9;
  return mesh;
}
export class Beam {
  constructor(fx, power = 1) {
    textures();
    this.fx = fx; this.power = power;
    this.g = new THREE.Group();
    this.core = new THREE.Mesh(beamCyl, new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.95, blending: THREE.AdditiveBlending, depthWrite: false }));
    this.core.frustumCulled = false;
    this.mid = beamLayer(0xd890ff, 3.0, 1.0);
    this.outer = beamLayer(0x7a28ff, -1.6, 0.55);
    // спираль вокруг луча
    const pts = []; for (let i = 0; i <= 160; i++) { const t = i / 160; pts.push(new THREE.Vector3(Math.cos(t * 60), Math.sin(t * 60), t)); }
    this.helixGeo = new THREE.TubeGeometry(new THREE.CatmullRomCurve3(pts), 320, 0.05, 4, false);
    this.helix = new THREE.Mesh(this.helixGeo, new THREE.MeshBasicMaterial({ color: 0xf0b8ff, transparent: true, opacity: 0.7, blending: THREE.AdditiveBlending, depthWrite: false }));
    this.helix.frustumCulled = false;
    this.g.add(this.outer, this.mid, this.core, this.helix);
    // рунический круг и вспышка у ладоней, вспышка в точке попадания
    this.rune = runeCircle(0.3, 0xe0a0ff, 0.9);
    this.rune2 = runeCircle(0.5, 0x9040ff, 0.6);
    this.muzzle = glowSprite(1.4, 0xffffff, 1);
    this.hit = glowSprite(2.4, 0xff9cff, 1);
    this.hit2 = glowSprite(4, PURPLE, 0.7);
    for (const o of [this.g, this.rune, this.rune2, this.muzzle, this.hit, this.hit2]) fx.scene.add(o);
  }
  // a — начало, dir — направление, len — длина до попадания, w — 0..1 ширина, t — время
  set(a, dir, len, w, t) {
    const W = 0.12 * Math.sqrt(this.power) * w;
    this.g.position.copy(a); this.g.lookAt(tmp.copy(a).add(dir));
    this.core.scale.set(W * 0.45, W * 0.45, len);
    this.mid.scale.set(W * (1.1 + Math.sin(t * 50) * 0.08), W * 1.1, len); this.mid.material.uniforms.uLen.value = len;
    this.outer.scale.set(W * 1.9, W * 1.9, len); this.outer.material.uniforms.uLen.value = len;
    this.helix.scale.set(W * 1.5, W * 1.5, len); this.helix.rotation.z = t * 14; this.helix.material.opacity = 0.7 * w;
    const q = this.g.quaternion;
    for (const [r, s] of [[this.rune, 1], [this.rune2, -0.6]]) {
      r.position.copy(a).addScaledVector(dir, -0.1); r.quaternion.copy(q); r.rotateZ(t * 3 * s); r.scale.setScalar(Math.max(0.01, w) * (1 + Math.sin(t * 25) * 0.04));
    }
    this.muzzle.position.copy(a); this.muzzle.scale.setScalar((0.45 + Math.random() * 0.15) * w * Math.sqrt(this.power));
    const e = tmp2.copy(a).addScaledVector(dir, len);
    this.hit.position.copy(e); this.hit2.position.copy(e);
    this.hit.scale.setScalar((1.6 + Math.random() * 1.2) * w); this.hit2.scale.setScalar((3 + Math.sin(t * 30)) * w);
    this.hit.material.rotation = t * 5;
    return e;
  }
  dispose() {
    for (const o of [this.g, this.rune, this.rune2, this.muzzle, this.hit, this.hit2]) o.parent && o.parent.remove(o);
    this.helixGeo.dispose();
    for (const m of [this.core, this.mid, this.outer, this.helix, this.rune, this.rune2, this.muzzle, this.hit, this.hit2]) m.material.dispose();
    this.rune.geometry.dispose(); this.rune2.geometry.dispose();
  }
}

// Длина луча до пола/стены арены
export function beamLength(a, dir, max = 22, arenaR = 17) {
  const inRoom = roomRayLength(a, dir, max);
  if (inRoom != null) return inRoom;
  let len = max;
  if (dir.y < -0.02) len = Math.min(len, a.y / -dir.y);
  // пересечение с цилиндром арены
  const A = dir.x * dir.x + dir.z * dir.z;
  if (A > 1e-6) {
    const B = 2 * (a.x * dir.x + a.z * dir.z), C = a.x * a.x + a.z * a.z - arenaR * arenaR;
    const D = B * B - 4 * A * C;
    if (D > 0) { const t = (-B + Math.sqrt(D)) / (2 * A); if (t > 0) len = Math.min(len, t); }
  }
  return Math.max(0.5, len);
}

// Вихрь частиц, засасываемых в точку (двуручный заряд)
export function vortex(P, c, k, t, axis) {
  const n = 2 + Math.round(k * 4);
  for (let i = 0; i < n; i++) {
    const a = Math.random() * 6.283, r = 0.6 + Math.random() * 0.8 * (0.5 + k);
    // точка на диске вокруг оси, скорость — по касательной и внутрь
    const u = tmp.set(1, 0, 0); if (Math.abs(axis.x) > 0.9) u.set(0, 1, 0);
    u.crossVectors(axis, u).normalize(); const v = tmp2.crossVectors(axis, u);
    const p = c.clone().addScaledVector(u, Math.cos(a) * r).addScaledVector(v, Math.sin(a) * r).addScaledVector(axis, (Math.random() - 0.5) * 0.4);
    const vel = c.clone().sub(p).multiplyScalar(2.2).add(u.clone().multiplyScalar(-Math.sin(a) * 3).addScaledVector(v, Math.cos(a) * 3));
    P.spawn(p, vel, Math.random() < 0.35 ? 0xffffff : (Math.random() < 0.5 ? PURPLE : 0xff7cf0), 0.05 + k * 0.05, 0.4, { drag: 0.5, star: Math.random() < 0.2 });
  }
}
