// Существа подземелья (CC0, Quaternius: Easy Enemy Pack и Ultimate Animated Animal Pack):
// волк, паук, гигантская крыса и оса. Скелетная анимация через AnimationMixer.
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import * as SkeletonUtils from 'three/examples/jsm/utils/SkeletonUtils.js';
import { CREATURE_GLB } from './creatures-data.js';
import { gradientMap } from './toon.js';

const SRC = {};
const CLIPS = {
  wolf: { walk: 'Gallop', idle: 'Idle', attack: 'Attack', death: 'Death', color: 0x6b6d67 },
  spider: { walk: 'Spider_Walk', idle: 'Spider_Idle', attack: 'Spider_Attack', death: 'Spider_Death', color: 0x3a3a3a },
  rat: { walk: 'Rat_Run', idle: 'Rat_Run', attack: 'Rat_Attack', death: 'Rat_Death', color: 0x5f575b },
  wasp: { walk: 'Wasp_Flying', idle: 'Wasp_Flying', attack: 'Wasp_Attack', death: 'Wasp_Death', color: 0x303030, yaw: -Math.PI / 2 },
};
export let creaturesReady = false;

export function loadCreatures() {
  const loader = new GLTFLoader();
  const jobs = Object.entries(CREATURE_GLB).map(([id, b64]) => new Promise(res => {
    const s = atob(b64), u = new Uint8Array(s.length);
    for (let i = 0; i < s.length; i++) u[i] = s.charCodeAt(i);
    loader.parse(u.buffer, '', g => { SRC[id] = g; res(); }, e => { console.warn('creature', id, e); res(); });
  }));
  return Promise.all(jobs).then(() => { creaturesReady = Object.keys(SRC).length > 0; });
}
export const hasCreature = id => !!SRC[id];

// размер: len — длина (или размах) в единицах модели персонажа (рост авантюриста 1.3)
export function buildCreature(id, len, fly = 0) {
  const src = SRC[id], C = CLIPS[id];
  const model = SkeletonUtils.clone(src.scene);
  model.updateMatrixWorld(true);
  const box = new THREE.Box3(), v = new THREE.Vector3();
  model.traverse(o => {
    if (!o.isMesh) return;
    const pos = o.geometry.attributes.position;
    for (let i = 0; i < pos.count; i += 3) {
      v.fromBufferAttribute(pos, i);
      if (o.isSkinnedMesh) o.applyBoneTransform(i, v);
      v.applyMatrix4(o.matrixWorld);
      if (isFinite(v.x + v.y + v.z)) box.expandByPoint(v);
    }
  });
  const size = box.getSize(new THREE.Vector3());
  const k = len / Math.max(size.x, size.z);
  model.scale.multiplyScalar(k);
  model.position.y = -box.min.y * k;
  const mats = [];
  model.traverse(o => {
    if (!o.isMesh) return;
    const m0 = o.material;
    const m = new THREE.MeshToonMaterial({ color: m0.color, gradientMap: gradientMap() });
    if (/eye/i.test(m0.name)) m.color.set(0x200010);
    o.material = m; mats.push(m); o.frustumCulled = false;
  });
  const root = new THREE.Group(), body = new THREE.Group(); root.add(body); body.add(model);
  model.rotation.y = C.yaw || 0;
  if (fly) model.position.y += fly;
  const mixer = new THREE.AnimationMixer(model);
  const act = {};
  for (const clip of src.animations) act[clip.name.replace(/^.*\|/, '')] = mixer.clipAction(clip);
  let cur = null;
  const play = (name, once = false, fade = 0.15) => {
    const a = act[name]; if (!a || a === cur) return a;
    a.reset(); a.setLoop(once ? THREE.LoopOnce : THREE.LoopRepeat); a.clampWhenFinished = once;
    if (cur) a.crossFadeFrom(cur, fade, false);
    a.play(); cur = a; return a;
  };
  play(C.idle);
  const shadow = new THREE.Mesh(new THREE.CircleGeometry(len * 0.4, 16), new THREE.MeshBasicMaterial({ color: 0x000000, transparent: true, opacity: 0.35, depthWrite: false }));
  shadow.rotation.x = -Math.PI / 2; shadow.position.y = 0.012; root.add(shadow);
  const mat = { emissive: { setRGB: (r, g, b) => { for (const m of mats) m.emissive.setRGB(r * 0.8, g * 0.3, b * 0.8); } } };
  let phase = 0;
  // st: состояние анимации врага (attack 0..1, walkAmp, dead)
  const tick = (dt, st, dead) => {
    if (dead) { play(C.death, true, 0.1); }
    else if (st.attack > 0) play(C.attack, false, 0.08);
    else if (st.walkAmp > 0.25) play(C.walk);
    else play(C.idle);
    if (cur) cur.timeScale = dead ? 1.2 : st.attack > 0 ? 1.4 : st.walkAmp > 0.25 ? 0.6 + st.walkAmp * 0.9 : 1;
    mixer.update(dt);
    if (fly && !dead) { phase += dt; model.position.y = -box.min.y * k + fly + Math.sin(phase * 3) * 0.08; }
    if (fly && dead) model.position.y = Math.max(-box.min.y * k, model.position.y - dt * 3);
  };
  return { root, body, parts: {}, mat, face: null, shadow, setFace: () => {}, variant: id, creature: id, tick, color: C.color, top: (fly || 0) + size.y * k, len, fly, mats };
}
