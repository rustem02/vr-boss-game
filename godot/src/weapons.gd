## Порт weapons.js. Оружие Повелителя: гигантский меч, секира, молот, кинжалы, копьё.
## Все модели строятся вдоль оси -Z (как держит контроллер в VR).
## Отличия API от JS:
##  - def.build — Callable: def.build.call() -> Array элементов для Toon.mergeColored.
##  - swingPose(def, k) ВОЗВРАЩАЕТ [pos: Vector3, quat: Quaternion] (в JS заполнял outPos/outQuat).
##  - addDissolve(mat) возвращает Dictionary {"value": 0.0}; он же лежит в mat.get_meta("dis").
class_name Weapons
extends RefCounted

const R90 := PI / 2
const STEEL := 0x3a3448
const EDGE := 0xc8c0e0
const GRIP := 0x281830
const GOLD := 0x9a70d0
const GLOW := 0xc070ff

static func B(x: float, y: float, z: float) -> Geo: return Geo.box(x, y, z)
static func C(a: float, b: float, h: float, s := 10) -> Geo: return Geo.cylinder(a, b, h, s)

static func blade2D(len: float, w: float, tipLen: float) -> ShapePath:
	var s := ShapePath.new()
	s.moveTo(-w / 2, 0); s.lineTo(-w / 2, len - tipLen); s.lineTo(0, len); s.lineTo(w / 2, len - tipLen); s.lineTo(w / 2, 0); s.lineTo(-w / 2, 0)
	return s

static func extr(shape: ShapePath, depth: float) -> Geo:
	var g := Geo.extrude(shape, {"depth": depth, "bevelEnabled": true, "bevelThickness": depth * 0.4, "bevelSize": depth * 0.4, "bevelSegments": 1})
	g.translate(0, 0, -depth / 2)
	return g

## THREE.Quaternion.setFromUnitVectors (точно как в three, включая противоположные векторы)
static func _from_unit(a: Vector3, b: Vector3) -> Quaternion:
	var r := a.dot(b) + 1.0
	var q: Quaternion
	if r < 1e-8:
		if absf(a.x) > absf(a.z): q = Quaternion(-a.y, a.x, 0, 0)
		else: q = Quaternion(0, -a.z, a.y, 0)
	else:
		var c := a.cross(b)
		q = Quaternion(c.x, c.y, c.z, r)
	return q.normalized()

# ---------------- модели ----------------
static func _build_sword() -> Array:
	var blade := extr(blade2D(1.35, 0.2, 0.3), 0.04)
	blade.rotateX(-R90); blade.translate(0, 0, -0.095)
	var fuller := B(0.04, 0.01, 1.0); fuller.translate(0, 0, -0.665)
	return [
		{"g": C(0.033, 0.038, 0.17), "c": GRIP, "r": [R90, 0, 0], "p": [0, 0, 0.005]},
		{"g": B(0.42, 0.07, 0.08), "c": GOLD, "p": [0, 0, -0.075]},
		{"g": Geo.sphere(0.055, 10, 8), "c": GOLD, "p": [0, 0, 0.115]},
		{"g": blade, "c": EDGE},
		{"g": fuller, "c": GLOW, "p": [0, 0.027, 0]}, {"g": fuller, "c": GLOW, "p": [0, -0.027, 0]},
	]

static func _build_axe() -> Array:
	var s := ShapePath.new()
	s.moveTo(0, -0.12); s.quadraticCurveTo(0.35, -0.35, 0.45, -0.05); s.quadraticCurveTo(0.5, 0.2, 0.42, 0.45); s.quadraticCurveTo(0.3, 0.2, 0, 0.12)
	var head := extr(s, 0.05); head.rotateY(R90); head.rotateX(-R90)
	# лезвия в плоскости удара (по линии костяшек), а не плашмя
	head.rotateZ(R90)
	var head2 := head.clone(); head2.rotateZ(PI)
	head.translate(0, 0, -1.05); head2.translate(0, 0, -1.05)
	return [
		{"g": C(0.033, 0.033, 0.26), "c": GRIP, "r": [R90, 0, 0], "p": [0, 0, -0.01]},
		{"g": C(0.036, 0.04, 1.05), "c": 0x4a2c20, "r": [R90, 0, 0], "p": [0, 0, -0.665]},
		{"g": C(0.041, 0.041, 0.025), "c": GOLD, "r": [R90, 0, 0], "p": [0, 0, -0.145]},
		{"g": C(0.04, 0.04, 0.025), "c": GOLD, "r": [R90, 0, 0], "p": [0, 0, 0.125]},
		{"g": Geo.sphere(0.045, 10, 8), "c": GOLD, "p": [0, 0, 0.155]},
		{"g": B(0.1, 0.1, 0.3), "c": STEEL, "p": [0, 0, -1.05]},
		{"g": head, "c": EDGE}, {"g": head2, "c": EDGE},
		{"g": Geo.cone(0.05, 0.2, 6), "c": GOLD, "r": [-R90, 0, 0], "p": [0, 0, -1.28]},
		{"g": B(0.12, 0.12, 0.04), "c": GLOW, "p": [0, 0, -1.05]},
	]

static func _build_hammer() -> Array:
	return [
		{"g": C(0.035, 0.035, 0.26), "c": GRIP, "r": [R90, 0, 0], "p": [0, 0, -0.01]},
		{"g": C(0.04, 0.045, 0.95), "c": 0x3a2418, "r": [R90, 0, 0], "p": [0, 0, -0.615]},
		{"g": C(0.044, 0.044, 0.025), "c": GOLD, "r": [R90, 0, 0], "p": [0, 0, -0.145]},
		{"g": C(0.042, 0.042, 0.025), "c": GOLD, "r": [R90, 0, 0], "p": [0, 0, 0.125]},
		{"g": Geo.sphere(0.05, 10, 8), "c": GOLD, "p": [0, 0, 0.16]},
		{"g": B(0.36, 0.36, 0.62), "c": STEEL, "p": [0, 0, -1.15], "r": [0, R90, 0]},
		{"g": B(0.4, 0.4, 0.08), "c": GOLD, "p": [0.25, 0, -1.15], "r": [0, R90, 0]},
		{"g": B(0.4, 0.4, 0.08), "c": GOLD, "p": [-0.25, 0, -1.15], "r": [0, R90, 0]},
		{"g": Geo.cone(0.09, 0.25, 6), "c": EDGE, "p": [0, 0, -1.47], "r": [-R90, 0, 0]},
		{"g": B(0.38, 0.06, 0.38), "c": GLOW, "p": [0, 0, -1.15], "r": [0, R90, 0]},
	]

static func _build_daggers() -> Array:
	var blade := extr(blade2D(0.42, 0.07, 0.12), 0.02); blade.rotateX(-R90); blade.translate(0, 0, -0.08)
	return [
		{"g": C(0.025, 0.03, 0.14), "c": GRIP, "r": [R90, 0, 0], "p": [0, 0, 0.02]},
		{"g": B(0.16, 0.03, 0.04), "c": GOLD, "p": [0, 0, -0.07]},
		{"g": blade, "c": EDGE}, {"g": B(0.015, 0.03, 0.25), "c": GLOW, "p": [0, 0, -0.25]},
	]

static func _build_spear() -> Array:
	var tip := extr(blade2D(0.45, 0.16, 0.25), 0.03); tip.rotateX(-R90); tip.translate(0, 0, -2.0)
	return [
		{"g": C(0.035, 0.035, 2.2), "c": 0x2a1c3a, "r": [R90, 0, 0], "p": [0, 0, -0.85]},
		{"g": C(0.06, 0.05, 0.12), "c": GOLD, "r": [R90, 0, 0], "p": [0, 0, -1.98]},
		{"g": tip, "c": EDGE},
		{"g": B(0.3, 0.04, 0.04), "c": GOLD, "p": [0, 0, -2.02]},
		{"g": C(0.04, 0.04, 0.08), "c": GLOW, "r": [R90, 0, 0], "p": [0, 0, 0.25]},
	]

static func _build_scythe() -> Array:
	var s := ShapePath.new()
	s.moveTo(0, 0.06); s.quadraticCurveTo(0.55, 0.14, 1.0, -0.4); s.quadraticCurveTo(0.55, -0.02, 0, -0.08); s.lineTo(0, 0.06)
	var blade := extr(s, 0.03); blade.rotateX(-R90); blade.translate(0, 0, -1.72)
	return [
		{"g": C(0.032, 0.032, 0.3), "c": GRIP, "r": [R90, 0, 0], "p": [0, 0, 0.02]},
		{"g": C(0.028, 0.03, 1.9), "c": 0x1e1626, "r": [R90, 0, 0], "p": [0, 0, -0.75]},
		{"g": C(0.04, 0.04, 0.1), "c": GOLD, "r": [R90, 0, 0], "p": [0, 0, -1.7]},
		{"g": blade, "c": EDGE},
		{"g": Geo.sphere(0.05, 8, 6), "c": GLOW, "p": [0, 0, -1.76]},
		{"g": Geo.cone(0.03, 0.12, 5), "c": GOLD, "r": [R90, 0, 0], "p": [0, 0, 0.24]},
	]

static func _build_mace() -> Array:
	var items := [
		{"g": C(0.032, 0.034, 0.28), "c": 0x3a2018, "r": [R90, 0, 0], "p": [0, 0, 0]},
		{"g": C(0.036, 0.042, 0.55), "c": STEEL, "r": [R90, 0, 0], "p": [0, 0, -0.42]},
		{"g": Geo.sphere(0.05, 8, 6), "c": GOLD, "p": [0, 0, 0.16]},
		{"g": Geo.icosa(0.17, 1), "c": 0x4a4058, "p": [0, 0, -0.85]},
		{"g": B(0.36, 0.05, 0.05), "c": GLOW, "p": [0, 0, -0.85]},
	]
	var dirs := [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, -1], [0.7, 0.7, 0], [-0.7, 0.7, 0], [0.7, -0.7, 0], [-0.7, -0.7, 0], [0.6, 0, -0.8], [-0.6, 0, -0.8], [0, 0.6, -0.8], [0, -0.6, -0.8]]
	for d in dirs:
		var v := Vector3(d[0], d[1], d[2]).normalized()
		var g := Geo.cone(0.04, 0.16, 5)
		g.apply(Transform3D(Basis(_from_unit(Vector3.UP, v)), Vector3.ZERO))
		g.translate(v.x * 0.2, v.y * 0.2, -0.85 + v.z * 0.2)
		items.append({"g": g, "c": EDGE})
	return items

static func _build_katana() -> Array:
	var s := ShapePath.new()
	s.moveTo(-0.028, 0); s.quadraticCurveTo(-0.03, 0.62, 0.01, 1.08); s.lineTo(0.032, 1.12)
	s.quadraticCurveTo(0.04, 0.6, 0.028, 0); s.lineTo(-0.028, 0)
	var blade := extr(s, 0.016); blade.rotateX(-R90); blade.translate(0, 0, -0.14)
	return [
		{"g": C(0.028, 0.03, 0.27), "c": 0x1a1428, "r": [R90, 0, 0], "p": [0, 0, 0.01]},
		{"g": C(0.07, 0.07, 0.014, 12), "c": GOLD, "r": [R90, 0, 0], "p": [0, 0, -0.13]},
		{"g": blade, "c": 0xe8f0ff},
		{"g": B(0.006, 0.02, 0.8), "c": 0x80c0ff, "p": [-0.012, 0, -0.58]},
	]

static func _build_halberd() -> Array:
	var s := ShapePath.new()
	s.moveTo(0, -0.1); s.lineTo(0.34, -0.24); s.quadraticCurveTo(0.44, 0, 0.34, 0.24); s.lineTo(0, 0.12); s.lineTo(0, -0.1)
	var axe := extr(s, 0.035); axe.rotateX(-R90); axe.translate(0, 0, -1.85)
	var tip := extr(blade2D(0.4, 0.1, 0.22), 0.025); tip.rotateX(-R90); tip.translate(0, 0, -1.98)
	var hook := Geo.cone(0.035, 0.22, 5); hook.rotateZ(R90); hook.translate(-0.12, 0, -1.85)
	return [
		{"g": C(0.033, 0.033, 2.25), "c": 0x3a2a20, "r": [R90, 0, 0], "p": [0, 0, -0.82]},
		{"g": C(0.05, 0.05, 0.16), "c": STEEL, "r": [R90, 0, 0], "p": [0, 0, -1.88]},
		{"g": axe, "c": EDGE}, {"g": tip, "c": EDGE}, {"g": hook, "c": GOLD},
		{"g": C(0.04, 0.035, 0.08), "c": GOLD, "r": [R90, 0, 0], "p": [0, 0, 0.3]},
	]

# ---------------- описания ----------------
const _SW_SWORD := [[0.0, [0.42, -0.3, -0.55], [0.6, 0, 0]], [0.32, [0.62, 0.05, -0.35], [1.3, -1.0, -0.6]], [0.62, [-0.45, -0.7, -0.6], [-1.05, 1.15, 0.8]], [1.0, [0.42, -0.3, -0.55], [0.6, 0, 0]]]
const _SW_AXE := [[0.0, [0.42, -0.3, -0.5], [0.7, 0, 0]], [0.38, [0.5, 0.25, -0.2], [1.9, -0.4, -0.4]], [0.66, [-0.2, -0.75, -0.65], [-1.15, 0.6, 0.6]], [1.0, [0.42, -0.3, -0.5], [0.7, 0, 0]]]
const _SW_HAMMER := [[0.0, [0.38, -0.3, -0.5], [0.7, 0, 0]], [0.42, [0.2, 0.35, -0.15], [2.4, 0, -0.1]], [0.66, [0.05, -0.65, -0.7], [-1.1, 0, 0]], [1.0, [0.38, -0.3, -0.5], [0.7, 0, 0]]]
const _SW_DAGGERS := [[0.0, [0.3, -0.32, -0.45], [0.2, 0, 0]], [0.3, [0.25, -0.25, -0.3], [0.3, 0.1, 0]], [0.6, [0.08, -0.5, -1.15], [-0.4, -0.05, 0]], [1.0, [0.3, -0.32, -0.45], [0.2, 0, 0]]]
const _SW_SPEAR := [[0.0, [0.3, -0.35, -0.2], [0.05, 0, 0]], [0.3, [0.3, -0.3, 0.15], [0.1, 0.05, 0]], [0.55, [0.12, -0.5, -1.0], [-0.25, 0.02, 0]], [1.0, [0.3, -0.35, -0.2], [0.05, 0, 0]]]

static var WEAPONS: Array = _fix([
	{
		"id": "sword", "gripR": 0.036, "name": "Гигантский меч", "key": "1", "dmg": 34.0, "ref": 6.0, "minSpeed": 2.2, "heavy": false, "dur": 0.42, "color": 0xd9a8ff,
		"build": _build_sword,
		"hits": [[0, 0, -0.42, 0.14], [0, 0, -0.82, 0.14], [0, 0, -1.22, 0.14]],
		"trail": [[0, 0, -0.22], [0, 0, -1.42]],
		# поза в режиме мыши: [время, позиция руки, поворот]
		"swing": _SW_SWORD.duplicate(true),
		"hitWindow": [0.32, 0.66],
	},
	{
		"id": "axe", "gripR": 0.034, "name": "Гигантская секира", "key": "2", "dmg": 46.0, "ref": 6.0, "minSpeed": 2.2, "heavy": true, "dur": 0.58, "color": 0xffb0d0,
		"build": _build_axe,
		"hits": [[0.3, 0, -1.05, 0.26], [-0.3, 0, -1.05, 0.26], [0, 0, -0.8, 0.12]],
		"trail": [[0, 0, -0.6], [0.45, 0, -1.05]],
		"swing": _SW_AXE.duplicate(true),
		"hitWindow": [0.38, 0.7],
	},
	{
		"id": "hammer", "gripR": 0.036, "name": "Гигантский молот", "key": "3", "dmg": 52.0, "ref": 5.0, "minSpeed": 2.0, "heavy": true, "dur": 0.72, "color": 0xa0c0ff, "slam": true, "blunt": true,
		"build": _build_hammer,
		"hits": [[0, 0, -1.15, 0.36], [0, 0, -0.8, 0.12]],
		"trail": [[0, 0, -0.8], [0, 0, -1.4]],
		"swing": _SW_HAMMER.duplicate(true),
		"hitWindow": [0.45, 0.72],
	},
	{
		"id": "daggers", "gripR": 0.03, "name": "Кинжалы-близнецы", "key": "4", "dmg": 16.0, "ref": 4.0, "minSpeed": 1.6, "heavy": false, "dur": 0.2, "color": 0xe0b0ff, "dual": true,
		"build": _build_daggers,
		"hits": [[0, 0, -0.25, 0.12], [0, 0, -0.45, 0.12]],
		"trail": [[0, 0, -0.1], [0, 0, -0.5]],
		"swing": _SW_DAGGERS.duplicate(true),
		"hitWindow": [0.3, 0.75],
	},
	{
		"id": "spear", "gripR": 0.035, "name": "Копьё Бездны", "key": "5", "dmg": 40.0, "ref": 6.0, "minSpeed": 2.2, "heavy": false, "dur": 0.4, "color": 0xc890ff, "reach": true,
		"build": _build_spear,
		"hits": [[0, 0, -2.15, 0.16], [0, 0, -1.85, 0.12], [0, 0, -1.5, 0.1]],
		"trail": [[0, 0, -1.6], [0, 0, -2.45]],
		"swing": _SW_SPEAR.duplicate(true),
		"hitWindow": [0.3, 0.7],
	},
])

## Чужое оружие: лежит по арене, его можно подобрать, бить им и бросать.
static var LOOSE_WEAPONS: Array = _fix([
	{
		"id": "scythe", "gripR": 0.032, "name": "Коса Жнеца", "dmg": 38.0, "ref": 6.0, "minSpeed": 2.0, "heavy": false, "dur": 0.5, "color": 0xb080ff, "skill": "sword",
		"build": _build_scythe,
		"hits": [[0.25, 0, -1.74, 0.13], [0.55, 0, -1.68, 0.13], [0.85, 0, -1.5, 0.12], [0, 0, -1.45, 0.1]],
		"trail": [[0, 0, -1.2], [0.95, 0, -1.4]],
		"swing": _SW_AXE.duplicate(true),
		"hitWindow": [0.38, 0.7],
	},
	{
		"id": "mace", "gripR": 0.033, "name": "Шипастая булава", "dmg": 44.0, "ref": 5.0, "minSpeed": 2.0, "heavy": true, "blunt": true, "dur": 0.6, "color": 0xffa070, "skill": "hammer", "slam": true,
		"build": _build_mace,
		"hits": [[0, 0, -0.86, 0.26], [0, 0, -0.55, 0.1]],
		"trail": [[0, 0, -0.6], [0, 0, -1.05]],
		"swing": _SW_HAMMER.duplicate(true),
		"hitWindow": [0.45, 0.72],
	},
	{
		"id": "katana", "gripR": 0.029, "name": "Лунная катана", "dmg": 30.0, "ref": 5.0, "minSpeed": 1.8, "heavy": false, "dur": 0.3, "color": 0xa0e0ff, "skill": "sword",
		"build": _build_katana,
		"hits": [[0, 0, -0.42, 0.1], [0, 0, -0.8, 0.1], [0.02, 0, -1.1, 0.1]],
		"trail": [[0, 0, -0.2], [0.03, 0, -1.25]],
		"swing": _SW_SWORD.duplicate(true),
		"hitWindow": [0.32, 0.66],
	},
	{
		"id": "halberd", "gripR": 0.034, "name": "Алебарда Стража", "dmg": 48.0, "ref": 6.0, "minSpeed": 2.2, "heavy": true, "dur": 0.55, "color": 0xffd080, "skill": "spear", "reach": true,
		"build": _build_halberd,
		"hits": [[0, 0, -2.25, 0.12], [0.3, 0, -1.85, 0.2], [0, 0, -1.95, 0.1]],
		"trail": [[0, 0, -1.5], [0, 0, -2.4]],
		"swing": _SW_SPEAR.duplicate(true),
		"hitWindow": [0.3, 0.7],
	},
])

## Лезвие разворачиваем ребром по линии костяшек (как держат настоящий меч):
## ширина клинка идёт вдоль оси Y рукояти, рукоять — по оси Z контроллера.
static func _rotZ(v: Array) -> Array:
	var r := [-float(v[1]), float(v[0]), float(v[2])]
	for i in range(3, v.size()): r.append(float(v[i]))
	return r

static func _fix(list: Array) -> Array:
	for d in list:
		var h := []
		for v in d.hits: h.append(_rotZ(v))
		d.hits = h
		var t := []
		for v in d.trail: t.append(_rotZ(v))
		d.trail = t
	return list

static var _builtCache := {}

static func buildWeaponMesh(def: Dictionary) -> M3:
	var id: String = def.id
	if not _builtCache.has(id):
		var geo := Toon.mergeColored((def.build as Callable).call())
		geo.rotateZ(R90)
		_builtCache[id] = {"geo": geo, "ol": Toon.outlineFor(geo)}
	var b: Dictionary = _builtCache[id]
	var mat := Toon.vcToon()
	mat.emissive = T3.col(0x000000)
	addDissolve(mat)
	return Toon.partMesh(b.geo, b.ol, mat, 0.01)

# ---------------- растворение ----------------
## Растворение оружия: 0 — целое, 1 — исчезло. Край распада светится фиолетовым.
const DIS_NOISE := """
uniform float uDis = 0.0;
float dHash(vec3 p){ p = fract(p*0.3183099+0.1); p *= 17.0; return fract(p.x*p.y*p.z*(p.x+p.y+p.z)); }
float dNoise(vec3 x){ vec3 i = floor(x); vec3 f = fract(x); f = f*f*(3.0-2.0*f);
	return mix(mix(mix(dHash(i), dHash(i+vec3(1.0,0.0,0.0)), f.x), mix(dHash(i+vec3(0.0,1.0,0.0)), dHash(i+vec3(1.0,1.0,0.0)), f.x), f.y),
			   mix(mix(dHash(i+vec3(0.0,0.0,1.0)), dHash(i+vec3(1.0,0.0,1.0)), f.x), mix(dHash(i+vec3(0.0,1.0,1.0)), dHash(i+vec3(1.0,1.0,1.0)), f.x), f.y), f.z); }
"""
const DIS_FRAG := """
	float dn = dNoise(v_lp*11.0)*0.7 + dNoise(v_lp*31.0)*0.3;
	float dth = uDis*1.12 - 0.06;
	if (dn < dth) discard;
	float dEdge = uDis > 0.001 ? 1.0 - smoothstep(0.0, 0.09, dn - dth) : 0.0;
	c = mix(c, vec3(0.85, 0.45, 1.0) * 2.2, dEdge);
"""

## Добавляет к ToonMat/BasicMat шейдер растворения. Возвращает {"value": 0.0} (то же — mat.get_meta("dis")).
static func addDissolve(mat: Material) -> Dictionary:
	var u := {"value": 0.0}
	mat.set_meta("dis", u)
	if mat.has_method("_set_opt"):
		mat.call("_set_opt", "inject", {"uniforms": DIS_NOISE, "fragment": DIS_FRAG})
	mat.set_shader_parameter("uDis", 0.0)
	return u

static func setDissolve(mesh: Node, v: float) -> void:
	if mesh == null or not (mesh is M3): return
	var mat: Material = mesh.material
	if mat == null or not mat.has_meta("dis"): return
	var u: Dictionary = mat.get_meta("dis")
	u.value = v
	(mat as ShaderMaterial).set_shader_parameter("uDis", v)
	for c in mesh.get_children():   # контур прячем, пока оружие собирается
		if c is Node3D: c.visible = v < 0.01

# ---------------- латная перчатка ----------------
## Латная перчатка босса — сжатый кулак, обхвативший рукоять.
## Оси как у WebXR grip space (правая рука): рукоять идёт по оси Z (−Z — в сторону большого пальца),
## тыльная сторона кисти смотрит в +X, ладонь — в −X, костяшки — в −Y, запястье и предплечье — в +Y/+Z.
## Левую руку получаем зеркалом по X.
static var _gauntGeo = null

static func buildGauntlet(left := false) -> M3:
	if _gauntGeo == null:
		const DARK := 0x2a2236
		const PLATE := 0x3a2e4a
		const METAL := 0x9a90b0
		var items := [
			{"g": B(0.03, 0.1, 0.095), "c": DARK, "p": [0.038, -0.005, 0]},          # тыльная сторона кисти
			{"g": B(0.012, 0.06, 0.06), "c": Toon.PURPLE, "p": [0.056, 0.0, 0]},     # фиолетовая пластина
			{"g": B(0.028, 0.05, 0.085), "c": PLATE, "p": [-0.042, 0.042, 0.005]},   # основание ладони
		]
		var zs := [-0.033, -0.011, 0.011, 0.033]
		var lens := [1.0, 1.05, 1.0, 0.85]
		for i in zs.size():
			var z: float = zs[i]; var k: float = lens[i]
			items.append({"g": B(0.075 * k, 0.026, 0.02), "c": PLATE, "p": [0.0, -0.052, z]})       # основные фаланги
			items.append({"g": B(0.024, 0.05 * k, 0.02), "c": PLATE, "p": [-0.047, -0.027, z]})     # согнутые пальцы на ладонной стороне
			items.append({"g": B(0.03, 0.022, 0.022), "c": DARK, "p": [0.03, -0.058, z]})           # костяшка
			items.append({"g": Geo.cone(0.011, 0.04, 4), "c": METAL, "p": [0.034, -0.078, z], "r": [PI, 0, 0]}) # шип на костяшке
		# большой палец обхватывает рукоять со стороны −Z и ложится на указательный
		items.append({"g": B(0.024, 0.055, 0.024), "c": PLATE, "p": [-0.03, 0.012, -0.058], "r": [0, 0, 0.5]})
		items.append({"g": B(0.022, 0.03, 0.022), "c": DARK, "p": [-0.04, -0.022, -0.052]})
		# запястье и наруч уходят назад вдоль предплечья
		items.append({"g": C(0.05, 0.068, 0.2, 8), "c": PLATE, "r": [PI / 4, 0, 0], "p": [0.006, 0.105, 0.085]})
		items.append({"g": C(0.072, 0.072, 0.03, 8), "c": Toon.PURPLE, "r": [PI / 4, 0, 0], "p": [0.006, 0.072, 0.052]})
		for s2 in [-1.0, 1.0]:
			items.append({"g": Geo.cone(0.022, 0.1, 5), "c": METAL, "p": [0.06, 0.12 + s2 * 0.02, 0.1 - s2 * 0.02], "r": [0, 0, -1.2]})
		var geo := Toon.mergeColored(items)
		_gauntGeo = {"geo": geo, "ol": Toon.outlineFor(geo)}
	var m := Toon.partMesh(_gauntGeo.geo, _gauntGeo.ol, Toon.vcToon(), 0.006)
	if left: m.scale.x = -1
	return m

# ---------------- поза удара в режиме мыши ----------------
## Интерполяция позы для режима мыши. Возвращает [pos: Vector3, quat: Quaternion]
## (в JS заполняла outPos/outQuat).
static func swingPose(def: Dictionary, k: float) -> Array:
	var s: Array = def.swing
	var i := 0
	while i < s.size() - 2 and k > float(s[i + 1][0]): i += 1
	var t0: float = s[i][0]; var p0: Array = s[i][1]; var r0: Array = s[i][2]
	var t1: float = s[i + 1][0]; var p1: Array = s[i + 1][1]; var r1: Array = s[i + 1][2]
	var u := clampf((k - t0) / (t1 - t0), 0.0, 1.0)
	u = u * u * (3 - 2 * u)
	var pos := Vector3(p0[0], p0[1], p0[2]).lerp(Vector3(p1[0], p1[1], p1[2]), u)
	# линейная интерполяция углов: дуга удара идёт так, как задумано (slerp срезал путь через верх)
	var e := Vector3(r0[0] + (r1[0] - r0[0]) * u, r0[1] + (r1[1] - r0[1]) * u, r0[2] + (r1[2] - r0[2]) * u)
	var q := Basis.from_euler(e, EULER_ORDER_YXZ).get_rotation_quaternion()
	return [pos, q]
