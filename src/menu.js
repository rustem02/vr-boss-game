// Меню в VR: открывается кликом левого стика. Игра на паузе, указка — луч правого контроллера, выбор — правый курок.
// Вкладки: «Как играть», «Магия», «Настройки»; внизу «Продолжить» и «Выйти из VR».
import * as THREE from 'three';
import { SPELLS, BIG } from './magic.js';

const FONT = '"Rubik", "Segoe UI", sans-serif';
const HEAD = '"Russo One", "Segoe UI", sans-serif';
const W = 1400, H = 1050, MW = 1.5;          // холст и ширина панели в метрах

function rr(c, x, y, w, h, r) {
  c.beginPath(); c.moveTo(x + r, y); c.arcTo(x + w, y, x + w, y + h, r); c.arcTo(x + w, y + h, x, y + h, r);
  c.arcTo(x, y + h, x, y, r); c.arcTo(x, y, x + w, y, r); c.closePath();
}

const HOWTO = [
  ['Цель', 'ты — финальный босс и хозяин замка; отбивай волны героев, а потом встреть Героя пророчества'],
  ['Замок', 'между волнами ворота закрыты: подойди к двери с табличкой — попадёшь в покои, казну, кузницу, кухню, подвал или зал трофеев'],
  ['Ворота', 'рычаг «Открыть ворота» у трона (возьмись или толкни рукой) или таймер на табло; таймер — в настройках'],
  ['Оружие', 'руки пустые; хват у плеча, пояса или бедра достаёт оружие со спины, отпустил — оно рассыпается'],
  ['Удар', 'просто маши рукой с оружием: режет тела по линии удара, ломает предметы, стены и колонны'],
  ['Бросок оружия', 'резкий замах и отпусти хват в движении; своё оружие потом само вернётся'],
  ['Чужое оружие', 'коса, булава, катана и алебарда у колонн: хват рядом — подобрать'],
  ['Телекинез', 'наведи руку на врага, существо, тело, предмет или оружие вдали и зажми хват — оно прилетит к руке'],
  ['Бросок телекинезом', 'держа хват, махни и отпусти — бросок; резкий рывок от себя — откинуть'],
  ['Толчок и щит', 'B / Y: коротко — толчок, держать — щит из ладони (отражает снаряды)'],
  ['Движение', 'левый стик — ходьба, правый ← → — поворот, ↑ рык, ↓ ярость, клик — рывок'],
  ['Меню', 'клик левого стика: пауза, это меню, настройки, выход'],
];

export class VrMenu {
  constructor(game) {
    this.game = game;
    this.open = false; this.tab = 'howto'; this.hover = null; this.buttons = [];
    this.settings = { hints: true, turn: 30, vol: 100, gate: 60 };
    try { Object.assign(this.settings, JSON.parse(localStorage.getItem('boss-settings') || '{}')); } catch (e) {}
    this.cv = document.createElement('canvas'); this.cv.width = W; this.cv.height = H;
    this.tex = new THREE.CanvasTexture(this.cv); this.tex.colorSpace = THREE.SRGBColorSpace;
    this.mesh = new THREE.Mesh(new THREE.PlaneGeometry(MW, MW * H / W), new THREE.MeshBasicMaterial({ map: this.tex, transparent: true, depthTest: false, depthWrite: false }));
    this.mesh.renderOrder = 1100; this.mesh.visible = false;
    game.scene.add(this.mesh);
    // луч-указка и точка
    const lg = new THREE.CylinderGeometry(0.003, 0.003, 1, 6, 1, true); lg.translate(0, 0.5, 0); lg.rotateX(-Math.PI / 2);
    this.laser = new THREE.Mesh(lg, new THREE.MeshBasicMaterial({ color: 0xd090ff, transparent: true, opacity: 0.8, depthTest: false }));
    this.laser.renderOrder = 1101; this.laser.visible = false; this.laser.frustumCulled = false;
    this.dot = new THREE.Mesh(new THREE.SphereGeometry(0.008, 8, 6), new THREE.MeshBasicMaterial({ color: 0xffffff, depthTest: false }));
    this.dot.renderOrder = 1102; this.dot.visible = false;
    game.scene.add(this.laser, this.dot);
    this.ray = new THREE.Raycaster();
    this.apply();
  }
  save() { try { localStorage.setItem('boss-settings', JSON.stringify(this.settings)); } catch (e) {} }
  // применить настройки к игре
  apply() {
    const g = this.game, S = this.settings;
    g.snapAngle = S.turn * Math.PI / 180;
    if (g.vrControls) g.vrControls.userToggle = S.hints ? null : false;
    g.sfx.volume = S.vol / 100;
    if (g.sfx.master) g.sfx.master.gain.value = 0.5 * g.sfx.volume;
  }

  toggle() { this.open ? this.close() : this.show(); }
  show() {
    const g = this.game;
    this.open = true; this.tab = this.tab || 'howto';
    const cam = g.camera, p = cam.getWorldPosition(new THREE.Vector3());
    const f = cam.getWorldDirection(new THREE.Vector3()).setY(0);
    if (f.lengthSq() < 1e-4) f.set(0, 0, -1);
    f.normalize();
    this.mesh.position.copy(p).addScaledVector(f, 1.35); this.mesh.position.y = p.y - 0.12;
    this.mesh.lookAt(p.x, this.mesh.position.y, p.z);
    this.mesh.visible = true;
    // отпускаем всё, что было в руках, чтобы ничего не «застряло» на паузе
    const P = g.player;
    for (const h of ['R', 'L']) { P.stopCharge(h); if (P.H[h].rune) { P.H[h].rune = null; if (P.H[h].stroke) P.H[h].stroke.clear(); } }
    P.merge = null; P.mergeOrb.visible = false; P.stopMergeSnd();
    this.draw();
    g.sfx.pop && g.sfx.pop();
  }
  close() {
    this.open = false; this.mesh.visible = false; this.laser.visible = false; this.dot.visible = false;
    this.game.sfx.pop && this.game.sfx.pop();
  }

  // кадр: луч правого контроллера, наведение, щелчок курком
  update(click) {
    if (!this.open) return;
    const g = this.game, src = g.xr.rayR;
    if (!src) return;
    const o = src.getWorldPosition(new THREE.Vector3());
    const d = new THREE.Vector3(0, 0, -1).applyQuaternion(src.getWorldQuaternion(new THREE.Quaternion()));
    this.ray.set(o, d);
    this.mesh.updateMatrixWorld();
    const hit = this.ray.intersectObject(this.mesh, false)[0];
    let over = null, len = 3;
    if (hit && hit.uv) {
      len = hit.distance;
      const x = hit.uv.x * W, y = (1 - hit.uv.y) * H;
      for (const b of this.buttons) if (x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h) over = b;
      this.dot.position.copy(hit.point); this.dot.visible = true;
    } else this.dot.visible = false;
    this.laser.visible = true; this.laser.position.copy(o);
    this.laser.lookAt(o.clone().add(d)); this.laser.scale.set(1, 1, len);
    if ((over && over.id) !== (this.hover && this.hover.id)) { this.hover = over; this.draw(); if (over) g.haptic('R', 0.2, 15); }
    if (click && over) { g.haptic('R', 0.5, 30); this.press(over.id); }
  }
  press(id) {
    const g = this.game, S = this.settings;
    if (id.startsWith('tab:')) this.tab = id.slice(4);
    else if (id === 'resume') { this.close(); return; }
    else if (id === 'exit') { this.close(); const s = g.renderer.xr.getSession(); if (s) s.end(); return; }
    else if (id === 'gore') g.gore.toggle();
    else if (id === 'hints') S.hints = !S.hints;
    else if (id === 'turn-') S.turn = Math.max(15, S.turn - 15);
    else if (id === 'turn+') S.turn = Math.min(90, S.turn + 15);
    else if (id === 'vol-') S.vol = Math.max(0, S.vol - 10);
    else if (id === 'vol+') S.vol = Math.min(100, S.vol + 10);
    else if (id === 'gate') { const o = [60, 120, 180, 0]; S.gate = o[(o.indexOf(S.gate) + 1) % o.length]; if (g.state === 'home') g.gateT = g.gateDelay(); }
    this.save(); this.apply();
    g.sfx.pop && g.sfx.pop();
    this.draw();
  }

  // ===== рисование =====
  btn(c, id, x, y, w, h, label, o = {}) {
    const on = this.hover && this.hover.id === id, act = o.active;
    rr(c, x, y, w, h, 18);
    c.fillStyle = act ? 'rgba(140,60,230,0.9)' : on ? 'rgba(110,50,190,0.85)' : 'rgba(40,18,70,0.9)'; c.fill();
    c.lineWidth = on ? 5 : 3; c.strokeStyle = on ? '#ffffff' : '#a060ff'; c.stroke();
    c.fillStyle = '#fff'; c.font = `${o.size || 34}px ${o.head ? HEAD : FONT}`; c.textAlign = 'center'; c.textBaseline = 'middle';
    c.fillText(label, x + w / 2, y + h / 2 + 2);
    this.buttons.push({ id, x, y, w, h });
  }
  draw() {
    const c = this.cv.getContext('2d');
    this.buttons = [];
    c.clearRect(0, 0, W, H);
    rr(c, 6, 6, W - 12, H - 12, 40); c.fillStyle = 'rgba(12,4,24,0.985)'; c.fill();
    c.lineWidth = 6; c.strokeStyle = '#a060ff'; c.stroke();
    c.textAlign = 'left'; c.textBaseline = 'middle';
    c.fillStyle = '#fff'; c.font = `56px ${HEAD}`; c.shadowColor = '#a040ff'; c.shadowBlur = 20;
    c.fillText('Пауза', 50, 70); c.shadowBlur = 0;
    c.fillStyle = '#c8b0f0'; c.font = `28px ${FONT}`; c.fillText('Наведи правый контроллер и нажми курок', 300, 74);
    const tabs = [['howto', 'Как играть'], ['magic', 'Магия'], ['settings', 'Настройки']];
    tabs.forEach(([id, n], i) => this.btn(c, 'tab:' + id, 50 + i * 330, 120, 310, 72, n, { active: this.tab === id, head: true, size: 32 }));
    const top = 220;
    if (this.tab === 'howto') this.drawRows(c, HOWTO, top, 300, 56);
    else if (this.tab === 'magic') this.drawMagic(c, top);
    else this.drawSettings(c, top);
    this.btn(c, 'resume', 50, H - 120, 640, 80, 'Продолжить', { head: true, size: 36 });
    this.btn(c, 'exit', W - 690, H - 120, 640, 80, 'Выйти из VR', { head: true, size: 36 });
    this.tex.needsUpdate = true;
  }
  drawRows(c, rows, top, kw, gap = 66) {
    c.textAlign = 'left'; c.textBaseline = 'middle';
    rows.forEach(([k, v], i) => {
      const y = top + 26 + i * gap;
      c.textAlign = 'left';
      c.font = `bold 30px ${FONT}`; c.fillStyle = '#e8d4ff'; c.fillText(k, 56, y);
      c.font = `27px ${FONT}`; c.fillStyle = '#d0c0e8';
      this.wrap(c, v, 56 + kw, y, W - 110 - kw, 30);
    });
  }
  wrap(c, text, x, y, maxW, lh) {
    const words = text.split(' '); let line = '', lines = [];
    for (const w of words) { const t = line ? line + ' ' + w : w; if (c.measureText(t).width > maxW && line) { lines.push(line); line = w; } else line = t; }
    lines.push(line);
    const y0 = y - (lines.length - 1) * lh / 2;
    lines.forEach((l, i) => c.fillText(l, x, y0 + i * lh));
  }
  drawMagic(c, top) {
    c.textAlign = 'left'; c.textBaseline = 'middle';
    c.font = `bold 30px ${FONT}`; c.fillStyle = '#ffe080';
    c.fillText('Курок: держи — заряд в ладони, отпусти — выстрел из ладони. A / X коротко — следующее заклинание.', 56, top + 10);
    SPELLS.forEach((s, i) => {
      c.textAlign = 'left';
      const col = i < 4 ? 0 : 1, row = i % 4, x = 56 + col * 650, y = top + 70 + row * 56;
      c.font = `bold 28px ${FONT}`; c.fillStyle = '#e8d4ff'; c.fillText(`${i + 1}. ${s.name}`, x, y);
      c.font = `24px ${FONT}`; c.fillStyle = '#c8b8e0'; c.fillText(s.desc, x + 36, y + 26);
    });
    const rows = [
      ['Руны', 'держи A / X и рисуй указательным пальцем, отпусти: круг — пила, линия — режущая волна, зигзаг — цепная молния, другой знак — взрывная руна. Можно двумя руками сразу'],
      ['Мощная магия', `оба курка, сведи ладони, держи, отпусти: руки вверх — ${BIG.meteor.name}, вниз — ${BIG.nova.name}, вперёд — ${BIG.beam.name}`],
      ['Хлопок', 'хлопни ладонями — ударная волна, отражает снаряды'],
    ];
    this.drawRows(c, rows, top + 300, 230, 96);
  }
  drawSettings(c, top) {
    const g = this.game, S = this.settings;
    c.textAlign = 'left'; c.textBaseline = 'middle';
    const row = (i, label, val) => {
      const y = top + 30 + i * 110;
      c.textAlign = 'left'; c.textBaseline = 'middle';
      c.font = `bold 34px ${FONT}`; c.fillStyle = '#e8d4ff'; c.fillText(label, 60, y + 38);
      if (val != null) { c.font = `bold 36px ${FONT}`; c.fillStyle = '#ffe080'; c.textAlign = 'center'; c.fillText(val, 1010, y + 38); c.textAlign = 'left'; }
      return y;
    };
    let y = row(0, 'Кровь', null);
    this.btn(c, 'gore', 760, y, 500, 76, g.gore.enabled ? 'Включена' : 'Выкл (фиолетовые искры)', { active: g.gore.enabled, size: 30 });
    y = row(1, 'Подсказки над контроллерами', null);
    this.btn(c, 'hints', 760, y, 500, 76, S.hints ? 'Включены' : 'Выключены', { active: S.hints });
    y = row(2, 'Угол поворота стиком', S.turn + '°');
    this.btn(c, 'turn-', 760, y, 120, 76, '−', { size: 48 }); this.btn(c, 'turn+', 1140, y, 120, 76, '+', { size: 48 });
    y = row(3, 'Громкость', S.vol + '%');
    this.btn(c, 'vol-', 760, y, 120, 76, '−', { size: 48 }); this.btn(c, 'vol+', 1140, y, 120, 76, '+', { size: 48 });
    y = row(4, 'Ворота открываются сами', null);
    this.btn(c, 'gate', 760, y, 500, 76, S.gate ? (S.gate < 120 ? 'через 1 минуту' : `через ${S.gate / 60} минуты`) : 'только по рычагу', { active: !!S.gate, size: 30 });
  }
}
