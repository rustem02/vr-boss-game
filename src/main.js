import { Game } from './game.js';

const canvas = document.getElementById('c');
const game = new Game(canvas);
window.__game = game;

const $ = id => document.getElementById(id);
$('play').onclick = () => { game.begin(); try { const r = canvas.requestPointerLock(); r && r.catch && r.catch(() => {}); } catch (e) {} };
$('again').onclick = () => { game.begin(); try { const r = canvas.requestPointerLock(); r && r.catch && r.catch(() => {}); } catch (e) {} };

const vrBtns = [$('vr'), $('vr2')];
const vrNote = $('vrnote');
async function checkVR() {
  let ok = false;
  try { ok = !!(navigator.xr && await navigator.xr.isSessionSupported('immersive-vr')); } catch (e) { ok = false; }
  vrBtns.forEach(b => b && (b.hidden = !ok));
  if (vrNote) vrNote.hidden = ok;
}
checkVR();
vrBtns.forEach(b => b && (b.onclick = () => game.enterVR().catch(e => { vrNote.hidden = false; vrNote.textContent = 'Не удалось войти в VR: ' + e.message; })));
