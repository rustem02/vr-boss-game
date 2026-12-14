// Эффекты: частицы-искры, следы ударов, аниме-вспышки удара, кольца, всплывающий текст.
import * as THREE from 'three';
import { canvasTex, PURPLE } from './toon.js';
import { TIME } from './vfx.js';

const MAXP = 2500;

export class Particles {
  constructor(scene) {
    this.pos = new Float32Array(MAXP * 3);
    this.col = new Float32Array(MAXP * 3);
    this.size = new Float32Array(MAXP);
    this.alpha = new Float32Array(MAXP);
    this.kind = new Float32Array(MAXP);
    this.vel = new Float32Array(MAXP * 3);
    this.life = new Float32Array(MAXP);
    this.maxLife = new Float32Array(MAXP);
    this.grav = new Float32Array(MAXP);
    this.drag = new Float32Array(MAXP);
    this.size0 = new Float32Array(MAXP);
    this.next = 0;
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(this.pos, 3).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('color', new THREE.BufferAttribute(this.col, 3).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('size', new THREE.BufferAttribute(this.size, 1).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('alpha', new THREE.BufferAttribute(this.alpha, 1).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('kind', new THREE.BufferAttribute(this.kind, 1).setUsage(THREE.DynamicDrawUsage));
    const m = new THREE.ShaderMaterial({
      uniforms: { scale: { value: 600 } },
      vertexShader: `
        attribute float size; attribute float alpha; attribute float kind; attribute vec3 color;
        varying vec3 vC; varying float vA; varying float vK; uniform float scale;
        void main(){ vC=color; vA=alpha; vK=kind;
          vec4 mv = modelViewMatrix*vec4(position,1.0);
          gl_PointSize = size * scale / max(0.1, -mv.z);
          gl_Position = projectionMatrix*mv; }`,
      fragmentShader: `
        varying vec3 vC; varying float vA; varying float vK;
        void main(){ vec2 u = gl_PointCoord*2.0-1.0; float a;
          if (vK > 0.5) { // аниме-звёздочка
            float s = max(0.0, 1.0 - abs(u.x*u.y)*14.0 - length(u)*0.6);
            a = s*s + smoothstep(0.35,0.0,length(u));
          } else { a = smoothstep(1.0, 0.0, length(u)); a *= a; }
          if (a < 0.01) discard;
          gl_FragColor = vec4(vC * (1.0 + a*0.6), a*vA); }`,
      transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
    });
    this.points = new THREE.Points(g, m);
    this.points.frustumCulled = false;
    this.points.renderOrder = 10;
    scene.add(this.points);
    this.geo = g;
    this.tmpC = new THREE.Color();
  }
  spawn(p, v, color, size = 0.1, life = 0.6, opts = {}) {
    const i = this.next; this.next = (this.next + 1) % MAXP;
    this.pos[i * 3] = p.x; this.pos[i * 3 + 1] = p.y; this.pos[i * 3 + 2] = p.z;
    this.vel[i * 3] = v.x; this.vel[i * 3 + 1] = v.y; this.vel[i * 3 + 2] = v.z;
    this.tmpC.set(color);
    this.col[i * 3] = this.tmpC.r; this.col[i * 3 + 1] = this.tmpC.g; this.col[i * 3 + 2] = this.tmpC.b;
    this.size[i] = this.size0[i] = size;
    this.life[i] = this.maxLife[i] = life;
    this.grav[i] = opts.grav ?? 0;
    this.drag[i] = opts.drag ?? 1.5;
    this.kind[i] = opts.star ? 1 : 0;
    this.alpha[i] = 1;
  }
  burst(p, n, color, speed = 3, size = 0.12, life = 0.6, opts = {}) {
    const v = new THREE.Vector3();
    for (let k = 0; k < n; k++) {
      v.set(Math.random() * 2 - 1, Math.random() * 2 - 1 + (opts.up || 0), Math.random() * 2 - 1).normalize().multiplyScalar(speed * (0.3 + Math.random() * 0.7));
      this.spawn(p, v, color, size * (0.6 + Math.random() * 0.8), life * (0.6 + Math.random() * 0.6), opts);
    }
  }
  update(dt) {
    for (let i = 0; i < MAXP; i++) {
      if (this.life[i] <= 0) { this.alpha[i] = 0; continue; }
      this.life[i] -= dt;
      const t = Math.max(0, this.life[i] / this.maxLife[i]);
      const d = Math.max(0, 1 - this.drag[i] * dt);
      this.vel[i * 3] *= d; this.vel[i * 3 + 2] *= d;
      this.vel[i * 3 + 1] = this.vel[i * 3 + 1] * d - this.grav[i] * dt;
      this.pos[i * 3] += this.vel[i * 3] * dt;
      this.pos[i * 3 + 1] += this.vel[i * 3 + 1] * dt;
      this.pos[i * 3 + 2] += this.vel[i * 3 + 2] * dt;
      this.alpha[i] = t;
      this.size[i] = this.size0[i] * (0.4 + 0.6 * t);
    }
    for (const k of ['position', 'alpha', 'size', 'color', 'kind']) this.geo.attributes[k].needsUpdate = true;
  }
}

// След оружия: лента между основанием и кончиком клинка
export class Trail {
  constructor(scene, color = 0xd9a8ff, n = 14) {
    this.n = n;
    this.base = []; this.tip = []; this.age = [];
    const pos = new Float32Array(n * 2 * 3);
    const al = new Float32Array(n * 2);
    const idx = [];
    for (let i = 0; i < n - 1; i++) { const a = i * 2; idx.push(a, a + 1, a + 2, a + 1, a + 3, a + 2); }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(pos, 3).setUsage(THREE.DynamicDrawUsage));
    g.setAttribute('alpha', new THREE.BufferAttribute(al, 1).setUsage(THREE.DynamicDrawUsage));
    g.setIndex(idx);
    this.mat = new THREE.ShaderMaterial({
      uniforms: { c: { value: new THREE.Color(color) } },
      vertexShader: 'attribute float alpha; varying float vA; void main(){ vA=alpha; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.0);} ',
      fragmentShader: 'uniform vec3 c; varying float vA; void main(){ gl_FragColor=vec4(c*(1.0+vA), vA*0.85);} ',
      transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: THREE.AdditiveBlending,
    });
    this.mesh = new THREE.Mesh(g, this.mat);
    this.mesh.frustumCulled = false;
    this.mesh.renderOrder = 9;
    scene.add(this.mesh);
    this.geo = g;
    this.active = 0;
  }
  setColor(c) { this.mat.uniforms.c.value.set(c); }
  push(b, t, strength) {
    this.base.unshift(b.clone()); this.tip.unshift(t.clone()); this.age.unshift(strength);
    if (this.base.length > this.n) { this.base.pop(); this.tip.pop(); this.age.pop(); }
  }
  update(dt) {
    const pos = this.geo.attributes.position.array, al = this.geo.attributes.alpha.array;
    for (let i = 0; i < this.n; i++) {
      const b = this.base[i] || this.base[this.base.length - 1], t = this.tip[i] || this.tip[this.tip.length - 1];
      if (!b) { al[i * 2] = al[i * 2 + 1] = 0; continue; }
      this.age[i] = (this.age[i] || 0) * Math.max(0, 1 - dt * 5);
      const a = Math.min(1, this.age[i] || 0) * (1 - i / this.n);
      pos.set([b.x, b.y, b.z], i * 6); pos.set([t.x, t.y, t.z], i * 6 + 3);
      al[i * 2] = a * 0.15; al[i * 2 + 1] = a;
    }
    this.geo.attributes.position.needsUpdate = true;
    this.geo.attributes.alpha.needsUpdate = true;
  }
}

function starTexture(color) {
  return canvasTex(256, 256, (c, w, h) => {
    c.translate(w / 2, h / 2);
    const spikes = 8;
    c.beginPath();
    for (let i = 0; i < spikes * 2; i++) {
      const r = i % 2 ? 26 : (i % 4 === 0 ? 124 : 80);
      const a = (i / (spikes * 2)) * Math.PI * 2;
      c.lineTo(Math.cos(a) * r, Math.sin(a) * r);
    }
    c.closePath();
    c.fillStyle = color; c.fill();
    c.lineWidth = 10; c.strokeStyle = '#fff'; c.stroke();
    const g = c.createRadialGradient(0, 0, 0, 0, 0, 60);
    g.addColorStop(0, '#fff'); g.addColorStop(1, 'rgba(255,255,255,0)');
    c.fillStyle = g; c.beginPath(); c.arc(0, 0, 60, 0, 7); c.fill();
  });
}

function ringTexture() {
  return canvasTex(256, 256, (c, w, h) => {
    const g = c.createRadialGradient(128, 128, 70, 128, 128, 126);
    g.addColorStop(0, 'rgba(255,255,255,0)');
    g.addColorStop(0.7, 'rgba(255,255,255,1)');
    g.addColorStop(1, 'rgba(255,255,255,0)');
    c.fillStyle = g; c.fillRect(0, 0, w, h);
    c.strokeStyle = 'rgba(255,255,255,0.9)'; c.lineWidth = 3;
    for (let i = 0; i < 24; i++) { const a = i / 24 * Math.PI * 2; c.beginPath(); c.moveTo(128 + Math.cos(a) * 92, 128 + Math.sin(a) * 92); c.lineTo(128 + Math.cos(a) * 118, 128 + Math.sin(a) * 118); c.stroke(); }
  });
}

export class FX {
  constructor(scene, camera) {
    this.scene = scene; this.camera = camera;
    this.particles = new Particles(scene);
    this.items = [];
    this.starTex = { white: starTexture('#fff7c0'), purple: starTexture('#c070ff'), gold: starTexture('#ffd040'), red: starTexture('#ff5050') };
    this.ringTex = ringTexture();
    // Полноэкранная вспышка (работает и в VR): квад прямо перед камерой
    this.flashMat = new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0, depthTest: false, depthWrite: false });
    this.flash = new THREE.Mesh(new THREE.PlaneGeometry(4, 4), this.flashMat);
    this.flash.position.z = -0.2; this.flash.renderOrder = 999; this.flash.frustumCulled = false;
    camera.add(this.flash);
    this.flashA = 0; this.flashDecay = 3;
    this.fadeTarget = 0; this.fade = 0; // затемнение
  }
  screenFlash(color = 0xffffff, a = 0.6, decay = 3) {
    this.flashMat.color.set(color); this.flashA = Math.max(this.flashA, a); this.flashDecay = decay;
  }
  impact(p, kind = 'white', size = 0.6) {
    const mat = new THREE.SpriteMaterial({ map: this.starTex[kind], transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, rotation: Math.random() * 6 });
    const s = new THREE.Sprite(mat);
    s.position.copy(p); s.scale.setScalar(size * 0.3); s.renderOrder = 11;
    this.scene.add(s);
    this.items.push({ obj: s, t: 0, life: 0.22, update: (it, k) => { s.scale.setScalar(size * (0.3 + k * 1.2)); mat.opacity = 1 - k; } });
  }
  ring(p, color = PURPLE, radius = 3, life = 0.5, y = 0.05) {
    const mat = new THREE.MeshBasicMaterial({ map: this.ringTex, color, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide });
    const m = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), mat);
    m.rotation.x = -Math.PI / 2; m.position.set(p.x, y, p.z); m.renderOrder = 8;
    this.scene.add(m);
    this.items.push({ obj: m, t: 0, life, update: (it, k) => { m.scale.setScalar(0.2 + radius * Math.sqrt(k)); mat.opacity = 1 - k; } });
  }
  // Текст над головой: урон, реплики, выкрики
  text(p, str, opts = {}) {
    const { color = '#ffffff', stroke = '#2a0040', size = 0.35, life = 1.0, rise = 0.8, bubble = false, font = 'bold 72px sans-serif' } = opts;
    const tex = canvasTex(bubble ? 1024 : 512, bubble ? 256 : 128, (c, w, h) => {
      c.font = font; c.textAlign = 'center'; c.textBaseline = 'middle';
      if (bubble) {
        let fs = 64; c.font = `bold ${fs}px sans-serif`;
        while (c.measureText(str).width > w - 120 && fs > 30) { fs -= 4; c.font = `bold ${fs}px sans-serif`; }
        const tw = Math.min(w - 40, c.measureText(str).width + 80);
        c.fillStyle = '#fff'; c.strokeStyle = '#201030'; c.lineWidth = 8;
        const x0 = (w - tw) / 2, y0 = 30, bh = 160;
        c.beginPath(); c.roundRect(x0, y0, tw, bh, 60); c.fill(); c.stroke();
        c.beginPath(); c.moveTo(w / 2 - 30, y0 + bh - 4); c.lineTo(w / 2, h - 6); c.lineTo(w / 2 + 30, y0 + bh - 4); c.fill();
        c.fillStyle = '#201030'; c.fillText(str, w / 2, y0 + bh / 2);
      } else {
        c.lineWidth = 14; c.strokeStyle = stroke; c.strokeText(str, w / 2, h / 2);
        c.fillStyle = color; c.fillText(str, w / 2, h / 2);
      }
    });
    const mat = new THREE.SpriteMaterial({ map: tex, transparent: true, depthWrite: false, depthTest: false });
    const s = new THREE.Sprite(mat);
    s.renderOrder = 20;
    const aspect = bubble ? 4 : 4;
    s.scale.set(size * aspect, size, 1);
    s.position.copy(p);
    this.scene.add(s);
    const y0 = p.y;
    this.items.push({ obj: s, t: 0, life, follow: opts.follow, off: opts.off, update: (it, k) => {
      if (it.follow) { s.position.copy(it.follow.position); s.position.y += it.off; } else s.position.y = y0 + rise * k;
      const pop = k < 0.1 ? 0.6 + k * 4 : 1;
      s.scale.set(size * aspect * pop, size * pop, 1);
      mat.opacity = k > 0.75 ? (1 - k) * 4 : 1;
    }, dispose: () => tex.dispose() });
    return s;
  }
  // Временный объект с функцией обновления
  add(obj, life, update, dispose) { this.scene.add(obj); this.items.push({ obj, t: 0, life, update, dispose }); }

  // Фиолетовая молния между точками
  bolt(points, color = 0xc080ff, width = 0.05, life = 0.25) {
    const pts = [];
    for (let i = 0; i < points.length - 1; i++) {
      const a = points[i], b = points[i + 1], J = Math.min(0.5, a.distanceTo(b) * 0.3);
      const segs = 8;
      for (let s = 0; s < segs; s++) {
        const p = a.clone().lerp(b, s / segs);
        if (s > 0) p.add(new THREE.Vector3((Math.random() - 0.5) * J, (Math.random() - 0.5) * J, (Math.random() - 0.5) * J));
        pts.push(p);
      }
    }
    pts.push(points[points.length - 1].clone());
    const curve = new THREE.CatmullRomCurve3(pts, false, 'catmullrom', 0.1);
    const geo = new THREE.TubeGeometry(curve, pts.length * 2, width, 5, false);
    const mat = new THREE.MeshBasicMaterial({ color, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false });
    const core = new THREE.Mesh(geo, mat);
    const geo2 = new THREE.TubeGeometry(curve, pts.length * 2, width * 0.4, 4, false);
    const core2 = new THREE.Mesh(geo2, new THREE.MeshBasicMaterial({ color: 0xffffff }));
    core.add(core2);
    this.add(core, life, (it, k) => { mat.opacity = 1 - k; core2.visible = k < 0.5; }, () => { geo.dispose(); geo2.dispose(); });
  }

  update(dt) {
    TIME.value += dt;
    this.particles.update(dt);
    for (let i = this.items.length - 1; i >= 0; i--) {
      const it = this.items[i];
      it.t += dt;
      const k = Math.min(1, it.t / it.life);
      it.update && it.update(it, k, dt);
      if (it.t >= it.life) {
        this.scene.remove(it.obj);
        it.obj.parent && it.obj.parent.remove(it.obj);
        it.dispose && it.dispose();
        if (it.obj.material && it.obj.material.map && !Object.values(this.starTex).includes(it.obj.material.map) && it.obj.material.map !== this.ringTex) it.obj.material.map.dispose();
        it.obj.material && it.obj.material.dispose && it.obj.material.dispose();
        this.items.splice(i, 1);
      }
    }
    this.flashA = Math.max(0, this.flashA - dt * this.flashDecay);
    this.fade += (this.fadeTarget - this.fade) * Math.min(1, dt * 1.5);
    const a = Math.max(this.flashA, this.fade);
    if (this.fade > this.flashA) this.flashMat.color.set(0x000000);
    this.flashMat.opacity = a;
    this.flash.visible = a > 0.003;
  }
}
