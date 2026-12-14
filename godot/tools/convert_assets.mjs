// Переводит встроенные данные веб-версии (base64 в JS-модулях) в файлы для Godot.
import fs from 'fs';
import path from 'path';
const [src, out] = process.argv.slice(2);
const md = await import(path.resolve(src, 'models-data.js'));
fs.writeFileSync(path.join(out, 'models/models.bin'), Buffer.from(md.MODEL_B64, 'base64'));
fs.writeFileSync(path.join(out, 'models/models_meta.json'), JSON.stringify({ MQ: md.MQ, META: md.MODEL_META }));
const cd = await import(path.resolve(src, 'creatures-data.js'));
for (const [id, b64] of Object.entries(cd.CREATURE_GLB)) fs.writeFileSync(path.join(out, 'creatures', id + '.glb'), Buffer.from(b64, 'base64'));
console.log('models', Object.keys(md.MODEL_META).length, 'creatures', Object.keys(cd.CREATURE_GLB));
