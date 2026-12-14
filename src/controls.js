// Подсказки управления для контроллеров Meta Quest 3 (Touch Plus) в VR:
// карточки над каждым контроллером и большая доска с раскладкой перед игроком.
// Раскладка кнопок — стандартная WebXR «xr-standard»: 0 курок, 1 хват, 3 клик стика, 4 A/X, 5 B/Y, 6 упор большого пальца, оси 2/3 — стик.
import * as THREE from 'three';

export const VR_LAYOUT = {
  right: {
    title: 'Правый контроллер',
    rows: [
      ['Хват у плеча / пояса', 'взять оружие со спины'],
      ['Взмах', 'удар, режет тела и ломает всё'],
      ['Отпустить хват', 'оружие рассыпается (в замахе — бросок)'],
      ['Курок держать / отпустить', 'заряд в ладони / выстрел'],
      ['Хват, рука на цель', 'телекинез: враг, тело, предмет, оружие'],
      ['Хват у чужого оружия', 'подобрать (коса, булава...)'],
      ['A нажать / держать', 'сменить заклинание / рисовать руну'],
      ['B нажать / держать', 'толчок / щит'],
      ['Стик ← →', 'поворот'],
      ['Стик ↑ / ↓', 'рык / ярость'],
      ['Клик стика', 'тёмный рывок'],
    ],
  },
  left: {
    title: 'Левый контроллер',
    rows: [
      ['Хват у плеча / пояса', 'взять оружие со спины'],
      ['Взмах', 'удар, режет тела и ломает всё'],
      ['Отпустить хват', 'оружие рассыпается (в замахе — бросок)'],
      ['Курок держать / отпустить', 'заряд в ладони / выстрел'],
      ['Хват, рука на цель', 'телекинез: враг, тело, предмет, оружие'],
      ['Хват у чужого оружия', 'подобрать (коса, булава...)'],
      ['X нажать / держать', 'сменить заклинание / рисовать руну'],
      ['Y нажать / держать', 'толчок / щит'],
      ['Стик', 'ходьба'],
      ['Клик стика', 'меню: пауза, магия, настройки, выход'],
      ['Рукой по рычагу', 'открыть ворота (у трона)'],
      ['Подойти к двери', 'войти в комнату замка'],
    ],
  },
  both: {
    title: 'Обе руки',
    rows: [
      ['Заряды в ладонях вместе', 'держи, отпусти: вверх Звездопад, вниз Сверхновая, вперёд Луч'],
      ['Хлопок ладонями', 'ударная волна, отражает снаряды'],
      ['Телекинез: махни и отпусти', 'бросок; резкий рывок от себя — откинуть'],
      ['Курок отпущен', 'заклинание вылетает из ладони; держать можно сколько угодно'],
      ['Предметы, стены, потолок', 'режь, круши, бросай — ломается всё, следы остаются'],
      ['Руна: круг/линия/зигзаг/знак', 'пила / волна / цепная молния / взрыв; двумя руками сразу'],
    ],
  },
};

const FONT = '"Rubik", "Segoe UI", sans-serif';
const HEAD = '"Russo One", "Segoe UI", sans-serif';

function roundRect(c, x, y, w, h, r) {
  c.beginPath(); c.moveTo(x + r, y); c.arcTo(x + w, y, x + w, y + h, r); c.arcTo(x + w, y + h, x, y + h, r);
  c.arcTo(x, y + h, x, y, r); c.arcTo(x, y, x + w, y, r); c.closePath();
}

function panel(w, h, mw, draw) {
  const cv = document.createElement('canvas'); cv.width = w; cv.height = h;
  const tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.SRGBColorSpace;
  const mesh = new THREE.Mesh(new THREE.PlaneGeometry(mw, mw * h / w), new THREE.MeshBasicMaterial({ map: tex, transparent: true, depthTest: false, depthWrite: false }));
  mesh.renderOrder = 1000;
  const redraw = (...a) => { const c = cv.getContext('2d'); c.clearRect(0, 0, w, h); draw(c, w, h, ...a); tex.needsUpdate = true; };
  redraw();
  return { mesh, redraw };
}

function drawCard(c, w, h, side) {
  const L = VR_LAYOUT[side];
  roundRect(c, 4, 4, w - 8, h - 8, 26); c.fillStyle = 'rgba(16,6,30,0.9)'; c.fill();
  c.lineWidth = 4; c.strokeStyle = '#a060ff'; c.stroke();
  c.fillStyle = '#e0c0ff'; c.font = `34px ${HEAD}`; c.textBaseline = 'middle'; c.fillText(L.title, 28, 46);
  const rowH = (h - 96) / L.rows.length;
  L.rows.forEach(([k, v], i) => {
    const y = 96 + rowH * (i + 0.5);
    c.font = `bold 26px ${FONT}`; c.fillStyle = '#ffffff'; c.fillText(k, 24, y);
    c.font = `24px ${FONT}`; c.fillStyle = '#d8c4f0'; c.fillText(v, 330, y);
  });
}

function drawBoard(c, w, h, mode, extra) {
  roundRect(c, 6, 6, w - 12, h - 12, 40); c.fillStyle = 'rgba(14,5,28,0.92)'; c.fill();
  c.lineWidth = 6; c.strokeStyle = '#a060ff'; c.stroke();
  c.textAlign = 'center'; c.textBaseline = 'middle';
  c.fillStyle = '#ffffff'; c.font = `70px ${HEAD}`; c.shadowColor = '#a040ff'; c.shadowBlur = 24;
  c.fillText(mode === 'ending' ? 'Пророчество исполнилось' : 'Финальный босс', w / 2, 82);
  c.shadowBlur = 0;
  c.fillStyle = '#d0b0ff'; c.font = `32px ${FONT}`;
  c.fillText(mode === 'ending' && extra ? extra : 'Управление контроллерами Meta Quest 3', w / 2, 146);
  c.textAlign = 'left';
  const col = (side, x) => {
    const L = VR_LAYOUT[side];
    c.fillStyle = '#e0c0ff'; c.font = `40px ${HEAD}`; c.fillText(L.title, x, 222);
    L.rows.forEach(([k, v], i) => {
      const y = 276 + i * 46;
      c.font = `bold 27px ${FONT}`; c.fillStyle = '#fff'; c.fillText(k, x, y);
      c.font = `26px ${FONT}`; c.fillStyle = '#d8c4f0'; c.fillText(v, x + 300, y);
    });
  };
  col('left', 50); col('right', w / 2 + 20);
  const B = VR_LAYOUT.both, by = 276 + 11 * 46 + 10;
  c.fillStyle = '#e0c0ff'; c.font = `40px ${HEAD}`; c.fillText(B.title, 50, by);
  B.rows.forEach(([k, v], i) => {
    const y = by + 56 + i * 46;
    c.font = `bold 27px ${FONT}`; c.fillStyle = '#fff'; c.fillText(k, 50, y);
    c.font = `26px ${FONT}`; c.fillStyle = '#d8c4f0'; c.fillText(v, 560, y);
  });
  c.textAlign = 'center';
  c.fillStyle = '#ffe080'; c.font = `bold 40px ${FONT}`;
  c.fillText(mode === 'ending' ? 'Нажми правый курок, чтобы сыграть снова' : 'Нажми правый курок, чтобы начать', w / 2, h - 70);
}

export class VrControls {
  constructor(game) {
    this.game = game;
    this.cards = {
      left: panel(700, 620, 0.19, (c, w, h) => drawCard(c, w, h, 'left')),
      right: panel(700, 670, 0.19, (c, w, h) => drawCard(c, w, h, 'right')),
    };
    for (const s of ['left', 'right']) this.cards[s].mesh.visible = false;
    this.board = panel(1600, 1100, 2.0, drawBoard);
    this.board.mesh.visible = false;
    this.boardMode = 'title';
    game.scene.add(this.board.mesh);
    this.userToggle = null; // null — авто, true/false — игрок сам включил/выключил
  }
  attach(side, grip) { grip.add(this.cards[side].mesh); }
  toggle() { this.userToggle = !this.hintsVisible(); this.game.sfx.pop && this.game.sfx.pop(); }
  hintsVisible() {
    if (this.userToggle !== null) return this.userToggle;
    const g = this.game;
    return g.state === 'title' || g.state === 'intro' || (g.state === 'wave' && g.waveIdx === 0);
  }
  showBoard(mode) {
    if (mode !== this.boardMode || mode === 'ending') {
      this.boardMode = mode;
      let extra = '';
      if (mode === 'ending') {
        const st = this.game.stats, t = Math.round(this.game.time - st.t0);
        extra = `Повержено: ${st.kills}  ·  Время правления: ${Math.floor(t / 60)}:${String(t % 60).padStart(2, '0')}  ·  Лучшая серия: ${st.bestCombo}`;
      }
      this.board.redraw(mode, extra);
    }
    const cam = this.game.camera, m = this.board.mesh;
    const p = cam.getWorldPosition(new THREE.Vector3());
    const f = cam.getWorldDirection(new THREE.Vector3()).setY(0);
    if (f.lengthSq() < 1e-4) f.set(0, 0, -1);
    f.normalize();
    m.position.copy(p).addScaledVector(f, 2.3); m.position.y = Math.max(1.0, p.y - 0.1);
    m.lookAt(p.x, m.position.y, p.z);
    m.visible = true;
  }
  update(dt) {
    const g = this.game;
    if (!g.vr) { this.board.mesh.visible = false; for (const s in this.cards) this.cards[s].mesh.visible = false; return; }
    const boardOn = g.state === 'title' || g.state === 'ending';
    if (boardOn) { if (!this.board.mesh.visible || this.boardMode !== g.state) this.showBoard(g.state); }
    else this.board.mesh.visible = false;
    const vis = this.hintsVisible() && !boardOn;
    const camPos = g.camera.getWorldPosition(new THREE.Vector3());
    for (const side of ['left', 'right']) {
      const m = this.cards[side].mesh;
      m.visible = vis && !!m.parent;
      if (!m.visible) continue;
      // карточка висит над контроллером, сбоку наружу, и всегда смотрит на игрока
      const grip = m.parent;
      grip.updateMatrixWorld();
      const gp = grip.getWorldPosition(new THREE.Vector3());
      const right = new THREE.Vector3().subVectors(gp, camPos).setY(0).normalize().cross(new THREE.Vector3(0, 1, 0)); // вправо от взгляда
      const base = gp.clone().add(new THREE.Vector3(0, 0.15, 0)).addScaledVector(right, side === 'left' ? -0.09 : 0.09);
      const local = grip.worldToLocal(base.clone());
      m.position.copy(local);
      const q = new THREE.Quaternion();
      const look = new THREE.Matrix4().lookAt(camPos, base, new THREE.Vector3(0, 1, 0));
      q.setFromRotationMatrix(look);
      const gq = grip.getWorldQuaternion(new THREE.Quaternion()).invert();
      m.quaternion.copy(gq.multiply(q));
    }
  }
}
