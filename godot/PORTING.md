# Перенос «Финального босса» (three.js → Godot 4.7, GDScript)

Исходник: /mnt/project-files/vr-boss-game/src/*.js (только читать, не менять).
Godot-проект: /home/user/vrgodot. Godot: /home/user/godot/Godot_v4.7.2-stable_linux.x86_64 (G).
Рендер: Compatibility (GLES3), OpenXR для Quest 3. Цель — ТА ЖЕ игра: переносим всю логику,
числа, тексты (русские), тайминги один в один. Не упрощать и не выкидывать механики.

## Правила переноса
- Каждый модуль x.js → src/x.gd с class_name (таблица ниже). Экспортные функции и константы
  модуля → `static func` / `const` / `static var` этого класса. Экспортные классы:
  главный класс = class_name файла; остальные — внутренние классы (`class Projectiles:`) —
  обращение `Enemies.Projectiles.new(game)`.
- Имена методов и полей сохраняем как в JS (camelCase), чтобы модули стыковались:
  `game.player.hands.R`, `enemy.hp`, `sfx.playR(...)`. Приватные — тоже как в JS.
- Объектные литералы → Dictionary (`{"a": 1}`; доступ `d.a` работает для чтения
  существующих ключей, но для необязательных ключей используйте `d.get("a", def)`).
  Массивы → Array. `??` → `x if x != null else d`. `Math.random()` → `randf()`.
- Vector3 в Godot — значение, а не ссылка! `const p = obj.position; p.x = 1` в JS меняет
  объект; в GDScript — нет. Пишите `obj.position.x = 1`. `a.add(b)` → `a += b`;
  `v.copy(o)` → `v = o`; `clone()` не нужен. Если в JS вектор хранится как общий
  изменяемый объект (передан в другой модуль и меняется там), храните его в Dictionary
  или в узле.
- Лямбды GDScript захватывают локальные переменные ПО ЗНАЧЕНИЮ (на момент создания).
  Счётчики внутри лямбды → Dictionary/Array (`var st := {"t": 0.0}`).
- Порядок поворотов как в three ('XYZ'): все G3/M3 уже rotation_order = XYZ, так что
  `node.rotation = Vector3(x, y, z)` == three `rotation.set(x, y, z)`. Для голых Node3D
  ставьте rotation_order = EULER_ORDER_XYZ. Basis из эйлера: `T3.euler(v)`.
- Кватернионы: `node.quaternion` (Godot). three `q.setFromUnitVectors(a,b)` →
  `Quaternion(a, b)`; `slerp` есть; `setFromAxisAngle` → `Quaternion(axis, angle)`.
  three `obj.quaternion.multiply(q)` (локально справа) → `node.quaternion = node.quaternion * q`.
- Мировые координаты: `T3.world_pos(n)`, `T3.world_quat(n)`, `T3.world_xf(n)` (работают и
  вне дерева). `obj.getWorldPosition(v)` → `T3.world_pos(obj)`. `obj.localToWorld(v)` →
  `T3.world_xf(obj) * v`; `worldToLocal(v)` → `T3.world_xf(obj).affine_inverse() * v`.
  `vec.applyQuaternion(q)` → `q * vec`. `obj.lookAt(t)` (не камера: +Z на цель) →
  `T3.look_at(obj, t)`.
- `scene.add(o)` → `T3.add(game.scene, o)` (= add_child, снимает с прежнего родителя
  сохраняя локальный transform). three `parent.attach(o)` (сохранить мировой) →
  `T3.attach(parent, o)`. `remove` / `removeFromParent()` → `T3.detach(o)` если объект
  потом переиспользуется, иначе `o.queue_free()`. `geometry.dispose()` / `material.dispose()`
  — можно опустить.
- Узлы: группа → `G3.new()` (Node3D с userData, noRaycast); меш → `M3.new(geo, mat)`
  (MeshInstance3D с полями userData, noRaycast, renderOrder, frustumCulled, свойства
  geometry/material как в three). `obj.visible`, `position`, `rotation`, `scale`,
  `quaternion` — как у Node3D. `scale.setScalar(s)` → `scale = Vector3.ONE * s`.
  `traverse(fn)` → `T3.traverse(node, fn)`. `children` → `get_children()`.
  `userData` у G3/M3 — Dictionary.
- Геометрия: `Geo` (src/core/geo.gd) — аналог BufferGeometry с генераторами:
  `Geo.box(w,h,d)`, `sphere(r, ws, hs, ...)`, `cylinder(rt, rb, h, rs, hs, open, ...)`,
  `cone`, `plane`, `circle`, `ring`, `torus`, `octa`, `icosa`, `dodeca`, `lathe(points)`,
  `capsule`, `tube(path)`, `extrude(shape, opts)`; операции `clone()`, `apply(xf)`,
  `scale()`, `translate()`, `rotateX/Y/Z()`, `toNonIndexed()`, `compute_normals()`,
  `Geo.merge(list)` (= mergeGeometries), `smooth()` (= mergeVertices + нормали),
  `aabb()`, `bounding_radius()`. Поля pos/nrm/uv/col/idx публичные (Packed*Array);
  после правки атрибутов вызвать `geo.commit()` (= needsUpdate). Кривые: `ShapePath`
  (= THREE.Shape), `CatmullRom` (= CatmullRomCurve3).
- Материалы (все цвета ЛИНЕЙНЫЕ, конструктор принимает hex-число как в three):
  - `Toon.toon(color, opts)` / `ToonMat.new(opts)` = MeshToonMaterial с gradientMap
    (3 ступени). opts: color, emissive, map, side (T3.FRONT/BACK/DOUBLE), transparent,
    opacity, depthWrite, vertexColors, fog, polygonOffset.
  - `BasicMat.new(opts)` = MeshBasicMaterial/SpriteMaterial. opts: color, map, transparent,
    opacity, additive (или blending = T3.ADDITIVE), side, depthWrite, depthTest, fog,
    vertexColors, billboard (спрайт), rotation, alphaTest, polygonOffset.
  - Свойства как в three: `mat.color = T3.col(0xff00ff)` (или `.color.set(x)` →
    `mat.color = T3.col(x)`), `mat.opacity`, `mat.emissive`, `mat.map`, `mat.visible`.
    `color.lerp(c2, t)` → `mat.color = mat.color.lerp(T3.col(c2), t)`.
    `color.setHSL(h,s,l)` → `T3.hsl(h,s,l)` (линейный результат).
  - Свои шейдеры (onBeforeCompile в JS): опция `inject` = {uniforms = "...",
    vertex = "...", fragment = "..."} в ToonMat/BasicMat. Во fragment доступны
    `vec3 c` (линейный цвет до тумана), `float a`, `v_lp` (локальная позиция вершины),
    `v_wp` (мировая), `v_wn`, UV, TIME; можно `discard`. Uniform'ы ставить через
    `mat.set_shader_parameter("имя", v)`. Полностью свой шейдер — тоже можно
    (`ShaderMaterial` + код с `MatLib.GLOBALS` для s2l/l2s/outc и тумана; на выходе
    `ALBEDO = outc(c)`, цвета в коде — линейные).
  - Контур: `Toon.mesh(geo, mat, width)`, `Toon.partMesh`, `Toon.outlineFor`,
    `Toon.mergeColored(items)`, `Toon.vcToon()`, `Toon.outlineMat()`. Константы
    `Toon.PURPLE`, `PURPLE_HOT`, `PURPLE_DEEP`.
- Цвета: `new THREE.Color(hex)` → `T3.col(hex)` (линейный, как в three r152+).
  CSS-строки → `T3.css(str)` (sRGB). `color.getHex()` → `T3.hex(c)`.
- Точки (THREE.Points) → `Points3D.new(max, tex, additive, fog, size_mul)`;
  `set_point(i, pos, Color(линейный, a), size_m)`; `commit(count)`. Размер three
  `PointsMaterial.size` (sizeAttenuation) ≈ метрам.
- InstancedMesh → MultiMeshInstance3D (или пул M3, если немного).
- Raycaster → `T3.raycast(origin, dir, objs, recursive, far, near)` → массив
  [{distance, point, normal, face: {normal (в объектных коорд.)}, object}] по
  M3.geometry. Невидимые и noRaycast пропускаются.
- Canvas-текстуры: `Toon.canvasTex(w, h, func(ctx, w, h): ...)` — статичная
  (рисуется через эмулятор Canvas2D, `ctx` = Ctx2D с API CanvasRenderingContext2D:
  fillStyle, strokeStyle, font, fillText, arc, gradients, shadowBlur, save/restore...).
  Динамические (перерисовка) → `JsCanvas.new(w, h)`, `.getContext()`, рисовать,
  `.update()`; текстура `.texture`. Для обоих в материале просто `map = tex`.
  `texture.repeat.set(x,y)` → `mat.uv_repeat = Vector2(x,y)`, offset → `mat.uv_offset`.
- localStorage → `Store.getItem(key)` / `Store.setItem(key, str)`; JSON → `JSON.stringify`
  / `JSON.parse_string`.
- Время: модули НЕ используют _process; всё обновляется из Game.frame(dt) так же,
  как в JS (`update(dt)` и т.п.). `performance.now()` → `T3.now()` (секунды!), учитывайте
  единицы. `setTimeout(fn, ms)` → `game.later(sec, fn)` если есть game, иначе
  `Engine.get_main_loop().create_timer(sec).timeout.connect(fn)`.
- Утилиты MathUtils: `T3.clamp`, `lerp`, `T3.damp`, `T3.randFloat`, `T3.randFloatSpread`,
  `T3.randInt`, `T3.smoothstep`, `T3.euclideanModulo`, `T3.pick(arr)`.
- Отладка: проект должен грузиться без ошибок парсинга:
  `cd /home/user/vrgodot && G --headless --path . --quit 2>&1 | grep -E "ERROR|SCRIPT"`.
  Скрипт-тест: `G --headless --path . -s test/имя.gd` (extends SceneTree). Скриншот —
  через Xvfb `DISPLAY=:99 G --rendering-driver opengl3 --xr-mode off --path . -s ...`
  (Xvfb уже запущен на :99). Пример теста: test/foundation_test.gd.

## Модули (файл → class_name)
| JS | GD | class_name |
|---|---|---|
| toon.js | src/toon.gd | Toon (готов) |
| world.js | src/world.gd | Arena: const ARENA_R=11.5, GATE_Z=-11, CEIL_Y=12, START; static ROOMS, regionAt(x,z), keepIn(p: Vector3, margin, arenaMax) -> Vector3 (ВОЗВРАЩАЕТ исправленный вектор, т.к. Vector3 — значение), ceilAt, outside(p, arenaR, ceil), roomRayLength(a, dir, max), buildWorld(scene, fx) |
| game.js | src/game.gd | Game |
| player.js | src/player.gd | Player |
| hands.js | src/hands.gd | Hands (внутр. класс Hand; const GRIP_R) |
| weapons.js | src/weapons.gd | Weapons (WEAPONS, LOOSE_WEAPONS, buildWeaponMesh, addDissolve, setDissolve, buildGauntlet, swingPose(def, k) -> [pos, quat]) |
| fx.js | src/fx.gd | FX (внутр. Particles, Trail) |
| audio.js | src/audio.gd | Sfx |
| models.js | src/models.gd | Models |
| creatures.js | src/creatures.gd | Creatures |
| characters.js | src/characters.gd | Characters |
| enemies.js | src/enemies.gd | Enemies (внутр. Enemy, Projectiles, Hero; static pick, distToBossCapsule) |
| magic.js | src/magic.gd | Magic (внутр. PlayerShots; SPELLS, FINGER, BIG, SKILLS, aoe, groundPoint, castSpell, weaponSkill, yank, fingerTick, fingerStop, castBig, clapWave) |
| vfx.js | src/vfx.gd | Vfx (static var TIME := {"value": 0.0}; energyMat, runeTexture, runeCircle, glowSprite, chargeOrb, animateOrb, explosion, внутр. Beam, beamLength, vortex) |
| runes.js | src/runes.gd | Runes (RUNE_NAMES, внутр. RuneStroke, recognize, castRune) |
| powers.js | src/powers.gd | Powers |
| gore.js | src/gore.gd | Gore (внутр. Debris) |
| destruct.js | src/destruct.gd | Destruct |
| castle.js | src/castle.gd | Castle |
| menu.js | src/menu.gd | VrMenu |
| hud.js | src/hud.gd | Hud |
| controls.js | src/controls.gd | VrControls (const VR_LAYOUT) |

Функции, которые в JS меняют переданный вектор на месте (keepIn и т.п.), в GDScript
возвращают новый вектор: `p = Arena.keepIn(p)`. Если вы делаете такую функцию — опишите
это в комментарии к ней.

## Game (что модули могут использовать)
`game.scene` (Node3D, корень мира), `game.camera` (Camera3D; в VR — XRCamera3D;
мировая позиция `game.camera.global_position`, направление взгляда
`-game.camera.global_transform.basis.z`), `game.dolly` (XROrigin3D/Node3D, игрок),
`game.fx`, `game.sfx`, `game.world`, `game.player`, `game.enemies`, `game.hero`,
`game.projectiles`, `game.shots`, `game.gore`, `game.destruct`, `game.powers`,
`game.hud`, `game.menu`, `game.castle`, `game.vrControls`, `game.vr` (bool),
`game.time`, `game.state`, `game.stats`, а также методы из game.js с теми же
именами: later(sec, fn), shake(a), haptic(hand, intensity, ms), hitEnemy(...),
goreHit(...), damageBoss(...), onKill(...), panic(...), targets(), parryTest(...),
spawnSoul(...) и т.д. (смотрите game.js; сигнатуры сохраняются).
Ввод VR приходит в player.update(dt, xrIn) в том же формате, что readXR() в game.js.
Desktop-режим (мышь/клавиатура) тоже переносится: события клавиш/мыши Game передаёт
в player так же, как это делал JS (см. player.js: обработчики keydown/mousedown) —
делайте у Player метод `on_input(event: InputEvent)`, который Game вызывает из _input.
