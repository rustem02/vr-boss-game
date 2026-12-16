## Порт gore.js: расчленение, кровь и физика обломков (отрубленные части тела, трупы, предметы арены).
## Части тела — группы-суставы персонажа; при разрезе сустав отделяется, на обоих срезах появляются
## «культи», из них бьёт кровь, капли оставляют лужи на полу.
## Внутренний класс Debris: Gore.Debris.new(gore, obj, {kind = "prop", radius = .., ...}).
class_name Gore
extends RefCounted

const GRAV := 14.0
const UP := Vector3(0, 1, 0)
const MAXB := 1400
const MAXD := 260
const PURPLE := 0xa040ff

const PIECE := { # радиус среза (в единицах модели), длина кости до центра куска, вес
	"head": {"r": 0.06, "c": Vector3(0, 0.22, 0), "mass": 1.0, "label": "Голова"},
	"torso": {"r": 0.15, "c": Vector3(0, 0.22, 0), "mass": 3.0, "label": "Пополам"},
	"armL": {"r": 0.055, "c": Vector3(0, -0.15, 0), "mass": 0.8}, "armR": {"r": 0.055, "c": Vector3(0, -0.15, 0), "mass": 0.8},
	"foreL": {"r": 0.05, "c": Vector3(0, -0.09, 0), "mass": 0.5}, "foreR": {"r": 0.05, "c": Vector3(0, -0.09, 0), "mass": 0.5},
	"legL": {"r": 0.07, "c": Vector3(0, -0.2, 0), "mass": 1.2}, "legR": {"r": 0.07, "c": Vector3(0, -0.2, 0), "mass": 1.2},
	"shinL": {"r": 0.065, "c": Vector3(0, -0.12, 0), "mass": 0.8}, "shinR": {"r": 0.065, "c": Vector3(0, -0.12, 0), "mass": 0.8},
}
const KIDS := {"torso": ["head", "armL", "armR", "foreL", "foreR"], "armL": ["foreL"], "armR": ["foreR"], "legL": ["shinL"], "legR": ["shinR"]}
# кости для выбора места разреза: [часть, локальная точка конца кости или имя следующей части]
const BONES := [
	["head", Vector3(0, 0.3, 0)], ["torso", Vector3(0, 0.36, 0)],
	["armL", "foreL"], ["armR", "foreR"], ["foreL", Vector3(0, -0.16, 0)], ["foreR", Vector3(0, -0.16, 0)],
	["legL", "shinL"], ["legR", "shinR"], ["shinL", Vector3(0, -0.2, 0)], ["shinR", Vector3(0, -0.2, 0)],
]

# ---------- мир (Arena из src/world.gd): подгружается по пути, чтобы модуль жил и без него (тесты) ----------
static var _arena_s = null
static var _arena_tried := false
static func _arena():
	if not _arena_tried:
		_arena_tried = true
		if ResourceLoader.exists("res://src/world.gd"):
			var s = load("res://src/world.gd")
			if s and s.can_instantiate(): _arena_s = s
	return _arena_s

static func _arenaR() -> float:
	var A = _arena()
	return float(A.ARENA_R) if A else 11.5

## Как keepIn из world.js. Возвращает [исправленная точка, нормаль стены наружу или null].
static func _keepIn(p: Vector3, margin: float, arenaMax: float) -> Array:
	var A = _arena()
	if A == null:
		var r := Vector2(p.x, p.z).length()
		if r <= arenaMax: return [p, null]
		p.x *= arenaMax / r; p.z *= arenaMax / r
		return [p, Vector3(p.x / arenaMax, 0, p.z / arenaMax)]
	return A.keepInN(p, margin, arenaMax)

static func _floorY(x: float, z: float) -> float:
	var A = _arena()
	return float(A.floorY(x, z)) if A else 0.0

static func _ceilAt(x: float, z: float) -> float:
	var A = _arena()
	return float(A.ceilAt(x, z)) if A else 11.8

# ---------- мелкие помощники для объектов других модулей (Dictionary или Object) ----------
static func _shas(s, k) -> bool: return s != null and s.has(k)
static func _sadd(s, k) -> void:
	if s is Dictionary: s[k] = true
	elif s is Array and not s.has(k): s.append(k)
static func _num(x, def: float) -> float:
	if (x is float or x is int) and x != 0: return float(x)
	return def
## безопасный вызов колбэка с аргументом или без (в JS лишние аргументы игнорируются)
static func _call(cb, arg = null) -> void:
	if not (cb is Callable) or not cb.is_valid(): return
	if cb.get_argument_count() >= 1: cb.call(arg)
	else: cb.call()

# ---------- Капли крови: свои частицы с обычным (не светящимся) смешиванием ----------
static var _drop_sh: Shader = null
static func _drop_shader() -> Shader:
	if _drop_sh: return _drop_sh
	_drop_sh = Shader.new()
	# размер как gl_PointSize = size * scale / -mv.z (в пикселях), аниме-блик на капле
	_drop_sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_mix;
uniform float scale_px = 420.0;
varying vec4 v_col;
vec3 l2s_(vec3 c) { c = clamp(c, vec3(0.0), vec3(1.0)); return mix(pow(c, vec3(0.416667)) * 1.055 - vec3(0.055), c * 12.92, lessThan(c, vec3(0.0031308))); }
void vertex() {
	v_col = COLOR;
	vec4 c = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float d = -c.z;
	float px = INSTANCE_CUSTOM.x * scale_px / max(0.1, d);
	float w = px * 2.0 * max(d, 0.0) / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	c.xy += VERTEX.xy * w;
	POSITION = PROJECTION_MATRIX * c;
}
void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	float r = length(u);
	if (r > 1.0 || v_col.a < 0.01) { discard; }
	float hl = smoothstep(0.45, 0.0, length(u - vec2(-0.35, -0.35)));
	vec3 col = mix(v_col.rgb, vec3(1.0, 0.75, 0.8), hl * 0.6);
	ALBEDO = OUTPUT_IS_SRGB ? l2s_(col) : col;
	ALPHA = v_col.a;
}
"""
	return _drop_sh

class BloodDrops:
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var col := PackedColorArray()
	var size := PackedFloat32Array()
	var alpha := PackedFloat32Array()
	var life := PackedFloat32Array()
	var next := 0
	var used := 0
	var alive := 0
	var points: Points3D

	func _init(scene: Node) -> void:
		var n: int = Gore.MAXB
		pos.resize(n); vel.resize(n); col.resize(n); size.resize(n); alpha.resize(n); life.resize(n)
		points = Points3D.new(n, null, false, false)
		points.mat.shader = Gore._drop_shader()
		points.mat.set_shader_parameter("scale_px", 420.0)
		points.renderOrder = 9
		points.name = "BloodDrops"
		points.visible = false
		T3.add(scene, points)

	func spawn(p: Vector3, v: Vector3, sz: float, lf: float, color) -> void:
		var i := next
		next = (next + 1) % Gore.MAXB; used = maxi(used, i + 1); alive += 1
		pos[i] = p; vel[i] = v
		col[i] = T3.col(color)
		size[i] = sz; life[i] = lf; alpha[i] = 1.0

	func update(dt: float, gore) -> void:
		points.visible = alive > 0
		if alive == 0: return
		var n := 0
		var g := Gore.GRAV * 0.75 * dt
		for i in used:
			if life[i] <= 0:
				if alpha[i] != 0.0:
					alpha[i] = 0.0; points.set_point(i, pos[i], Color(0, 0, 0, 0), 0.0)
				continue
			life[i] -= dt
			var v := vel[i]
			v.y -= g
			vel[i] = v
			var p := pos[i] + v * dt
			pos[i] = p
			if p.y < 0.01:
				life[i] = 0; alpha[i] = 0
				points.set_point(i, p, Color(0, 0, 0, 0), 0.0)
				gore.onLand(p.x, p.z, size[i])
				continue
			alpha[i] = minf(1.0, life[i] * 3)
			var c := col[i]; c.a = alpha[i]
			points.set_point(i, p, c, size[i])
			n += 1
		alive = n
		points.commit(used)

	func clear() -> void:
		life.fill(0); alpha.fill(0); alive = 0; used = 0; next = 0
		points.commit(0); points.visible = false

# ---------- Лужи и брызги на полу ----------
class Decals:
	var mm: MultiMesh
	var mesh: MultiMeshInstance3D
	var next := 0
	var count := 0

	func _init(scene: Node) -> void:
		var g := Geo.circle(1, 14).rotateX(-PI / 2)
		var m := BasicMat.new({"color": 0xffffff, "transparent": true, "opacity": 0.9, "depthWrite": false, "polygonOffset": true, "vertexColors": true})
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = g.mesh()
		mm.instance_count = Gore.MAXD
		var z := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
		for i in Gore.MAXD:
			mm.set_instance_transform(i, z); mm.set_instance_color(i, Color(0, 0, 0))
		mm.visible_instance_count = 0
		mesh = MultiMeshInstance3D.new()
		mesh.name = "BloodDecals"
		mesh.multimesh = mm
		mesh.material_override = m
		mesh.sorting_offset = 1 * 0.05
		mesh.custom_aabb = AABB(Vector3(-200, -5, -200), Vector3(400, 10, 400))
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		T3.add(scene, mesh)

	func add(x: float, z: float, r: float, color) -> void:
		var i := next
		next = (next + 1) % Gore.MAXD; count = maxi(count, i + 1)
		var sx := r * (0.8 + randf() * 0.5); var sz := r * (0.8 + randf() * 0.5)
		var b := Basis(Gore.UP, randf() * 6.3) * Basis.from_scale(Vector3(sx, 1, sz))
		mm.set_instance_transform(i, Transform3D(b, Vector3(x, 0.008 + i * 0.00001, z)))
		mm.set_instance_color(i, T3.col(color))
		mm.visible_instance_count = count

	func clear() -> void:
		var z := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
		for i in Gore.MAXD: mm.set_instance_transform(i, z)
		next = 0; count = 0; mm.visible_instance_count = 0

# ---------- Отрубленные части, трупы и предметы ----------
class Debris:
	var gore
	var obj: Node3D
	var kind := "gib"
	var vel := Vector3.ZERO
	var ang := Vector3.ZERO
	var radius := 0.12
	var mass := 1.0
	var dmg := 6.0
	var life := 14.0
	var maxLife := 14.0
	var localCenter := Vector3.ZERO
	var ch = null
	var enemy = null
	var lie := 1.0
	var held := false
	var thrown := false
	var hitSet := {}
	var cutCd := 0.0
	var bleeds := 0.0
	var groundY := 0.0
	var label := ""
	# поля, которые выставляют другие модули (в JS — динамические свойства)
	var dead := false
	var partKey = null
	var severed = null
	var scale = null
	var spin := Vector3.ZERO
	var breakable = null
	var wallR = null
	var onRemove = null
	var restY = null
	var wasThrown := false
	var castle = null
	var takeHit = null # чтобы isEnemy(o) (o.ch && o.takeHit) было ложным и для трупов
	var root = null
	var isHero := false
	var _ext := {}

	func _init(gore_, obj_: Node3D, o := {}) -> void:
		gore = gore_; obj = obj_
		var k = o.get("kind"); kind = k if k else "gib"
		if o.get("vel") != null: vel = o.vel
		if o.get("ang") != null: ang = o.ang
		radius = o.radius if o.get("radius") != null else 0.12
		mass = o.mass if o.get("mass") != null else 1.0
		dmg = o.dmg if o.get("dmg") != null else 6.0
		life = o.life if o.get("life") != null else 14.0
		maxLife = life
		if o.get("localCenter") != null: localCenter = o.localCenter
		ch = o.get("ch"); enemy = o.get("enemy")
		lie = -1.0 if randf() < 0.5 else 1.0
		bleeds = o.bleeds if o.get("bleeds") != null else 0.0
		groundY = o.groundY if o.get("groundY") != null else radius * 0.6
		var lb = o.get("label"); label = lb if lb else ""

	# прочие динамические свойства (как в JS-объектах)
	func _set(prop: StringName, value) -> bool:
		if prop == &"script": return false
		_ext[prop] = value; return true
	func _get(prop: StringName):
		return _ext.get(prop)

	func center(_v = null) -> Vector3:
		if kind == "corpse":
			var p := obj.position
			return Vector3(p.x, p.y + (0.3 if held else 0.12), p.z)
		return T3.world_xf(obj) * localCenter

	func setHeld(b: bool) -> void:
		held = b
		if b: vel = Vector3.ZERO; thrown = false

	func holdAt(p: Vector3) -> void:
		if kind == "corpse":
			obj.position = p - Vector3(0, 0.3, 0); return
		var off := center() - obj.position
		obj.position = p - off

	func release(v: Vector3) -> void:
		held = false; vel = v; thrown = v.length() > 3; hitSet.clear()
		var s := minf(20.0, v.length())
		ang = Vector3((randf() - 0.5) * s, (randf() - 0.5) * s, (randf() - 0.5) * s)

# ближайшее расстояние между отрезками
static func segSegDist(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var d1 := q1 - p1; var d2 := q2 - p2; var r := p1 - p2
	var a := d1.dot(d1); var e := d2.dot(d2); var f := d2.dot(r)
	var s := 0.0; var t := 0.0
	if a < 1e-8 and e < 1e-8: return p1.distance_to(p2)
	if a < 1e-8:
		s = 0; t = clampf(f / e, 0, 1)
	else:
		var c := d1.dot(r)
		if e < 1e-8:
			t = 0; s = clampf(-c / a, 0, 1)
		else:
			var b := d1.dot(d2); var den := a * e - b * b
			s = clampf((b * f - c * e) / den, 0, 1) if den != 0 else 0.0
			t = (b * s + f) / e
			if t < 0:
				t = 0; s = clampf(-c / a, 0, 1)
			elif t > 1:
				t = 1; s = clampf((b - c) / a, 0, 1)
	return (p1 + d1 * s).distance_to(p2 + d2 * t)

# ---------- Gore ----------
var game
var scene: Node3D
var drops: BloodDrops
var decals: Decals
var list := []
var emitters := []
var enabled := true
var landBudget := 0
var capGeo: Geo
var capMat
var boneMat
var capMatClean
var bloodColor: int:
	get: return _blood_color()

static var _vc: ToonMat = null
static var _geo_cache := {}
var _circles := {}

func _init(game_) -> void:
	game = game_; scene = game.scene
	drops = BloodDrops.new(scene); decals = Decals.new(scene)
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.trim_prefix("--") == "gore=0" or a.ends_with("gore=0"): enabled = false
	if Store.getItem("boss-gore") == "0": enabled = false
	landBudget = 0
	capGeo = Geo.sphere(1, 12, 8, 0, TAU, 0, PI / 2).scale(1, 0.35, 1)
	capMat = Toon.toon(0xc0102a); boneMat = BasicMat.new({"color": 0xfff0e0})
	capMatClean = Toon.toon(0x6a2aa8)

static func vcMat() -> ToonMat:
	if _vc == null: _vc = Toon.vcToon()
	return _vc

func _blood_color() -> int:
	if enabled: return 0x8a0014 if randf() < 0.3 else (0xd0102a if randf() < 0.5 else 0xe8203a)
	return 0xa040ff if randf() < 0.5 else 0xd890ff

func toggle() -> void:
	enabled = not enabled
	Store.setItem("boss-gore", "1" if enabled else "0")
	game.hud.toast("Кровь: включена" if enabled else "Кровь: выключена (фиолетовые искры)")

# ---- кровь ----
func spray(p: Vector3, dir: Vector3, n := 20, speed := 4.0, spread := 0.6, size := 0.05) -> void:
	for i in n:
		var t := (Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * (spread * 2) + dir).normalized() * (speed * (0.4 + randf() * 0.8))
		if enabled: drops.spawn(p, t, size * (0.5 + randf()), 2.5, bloodColor)
		elif i % 2 == 0: game.fx.particles.spawn(p, t, bloodColor, size * 1.5, 0.6, {"star": true, "grav": 4})

func splat(p: Vector3, power := 1.0) -> void:
	spray(p, UP, roundi(18 * power), 1.5 + power * 1.5, 1.2, 0.04)
	if enabled: decals.add(p.x, p.z, 0.25 + power * 0.25, 0x8a0014)

func onLand(x: float, z: float, size: float) -> void:
	landBudget -= 1
	if landBudget + 1 <= 0: return
	if randf() < 0.3: decals.add(x, z, size * (1.2 + randf() * 1.6), 0x9a0018 if randf() < 0.5 else 0x6a0010)

# ---- культи ----
func _circle(r: float) -> Geo:
	var k := snappedf(r, 0.0001)
	if not _circles.has(k): _circles[k] = Geo.circle(r, 8)
	return _circles[k]

func makeCap(parent: Node3D, pos: Vector3, quat: Quaternion, r: float, flip: bool) -> G3:
	var g := G3.new()
	g.position = pos; g.quaternion = quat
	var cap := M3.new(capGeo, capMat if enabled else capMatClean)
	cap.scale = Vector3.ONE * (r * 1.05)
	if not flip: cap.rotation.x = PI # смотрит вниз — туда, где была отрубленная часть
	g.add_child(cap)
	if enabled:
		var bone := M3.new(_circle(r * 0.3), boneMat)
		bone.rotation.x = -PI / 2 if flip else PI / 2
		bone.position.y = r * 0.37 if flip else -r * 0.37
		g.add_child(bone)
	parent.add_child(g)
	return g

func emit(obj: Node3D, localDir: Vector3, t := 1.6, rate := 1.0) -> void:
	emitters.append({"obj": obj, "dir": localDir, "t": t, "t0": t, "rate": rate})

# ---- выбор места разреза по линии клинка ----
func pickPart(ch, severed, a: Vector3, b: Vector3, maxDist := 0.35):
	var best = null; var bd := maxDist
	var P = ch.parts
	var ends = ch.get("ends")
	for bone in BONES:
		var k: String = bone[0]; var end = bone[1]
		if _shas(severed, k) or P.get(k) == null: continue
		var s := T3.world_pos(P[k])
		var e: Vector3
		if end is String:
			if P.get(end) == null: continue
			e = T3.world_pos(P[end])
		else:
			var ov = ends.get(k) if ends != null else null
			e = T3.world_xf(P[k]) * (T3.v3(ov) if ov != null else end)
		var d := segSegDist(a, b, s, e) - (0.04 if k == "torso" else 0.0)
		if d < bd: bd = d; best = k
	return best

# отрубить часть тела. who: Enemy или труп (Debris kind corpse). cut: направление удара
func sever(who, key: String, cut: Vector3, opts := {}):
	var ch = who.ch
	var severed = who.get("severed")
	if severed == null:
		severed = {}; who.set("severed", severed)
	if ch == null or _shas(severed, key) or ch.parts.get(key) == null: return null
	var part: Node3D = ch.parts[key]
	var par := part.get_parent() as Node3D
	var info: Dictionary = PIECE[key]
	if par == null: return null
	var sc := _num(who.get("scale"), 0.0)
	if sc == 0.0:
		var en = who.get("enemy")
		sc = _num(en.get("scale"), 0.66) if en != null else 0.66
	# культя на теле (радиус — свой у модели, если она его задала)
	var cutR = ch.get("cutR")
	var capR: float = float(cutR[key]) if cutR is Dictionary and cutR.has(key) else float(info.r)
	var stump := makeCap(par, part.position, part.quaternion, capR, false)
	# отделяем часть, сохраняя её положение в мире
	T3.attach(scene, part)
	_sadd(severed, key)
	for k in KIDS.get(key, []): _sadd(severed, k)
	var pieceCap := makeCap(part, Vector3.ZERO, Quaternion.IDENTITY, capR, true)
	# скорость куска: инерция тела + удар клинка + немного вверх
	var base = who.get("vel")
	var v: Vector3 = (base if base is Vector3 else Vector3.ZERO) * 0.5 + cut * (float(opts.get("power", 0.6)) * 0.6) + Vector3(0, 1.2 + randf() * 1.3, 0)
	if v.length() > 8: v = v.normalized() * 8
	var centers = ch.get("centers")
	var lc = centers.get(key) if centers != null else null
	var d := Debris.new(self, part, {
		"kind": "gib", "vel": v, "ang": Vector3((randf() - 0.5) * 14, (randf() - 0.5) * 14, (randf() - 0.5) * 14),
		"radius": info.r * sc * 2.2 + 0.03, "mass": info.mass, "dmg": 5 + info.mass * 4, "life": 16.0,
		"localCenter": T3.v3(lc) if lc != null else info.c, "label": info.get("label", ""),
	})
	d.ch = {"parts": {key: part}}; d.partKey = key
	add(d)
	# кровь: фонтан из культи и из отрубленного куска
	var jw := T3.world_pos(part)
	spray(jw, cut.normalized() + Vector3(0, 0.6, 0), 24, 3.2, 0.5, 0.04)
	emit(stump, Vector3(0, -1, 0), 2.4 if key == "torso" else 1.8, 1.6 if key == "torso" or key == "head" else 1.0)
	emit(pieceCap, Vector3(0, 1, 0), 1.0, 0.6)
	if enabled: decals.add(jw.x, jw.z, 0.18 + info.r * 2, 0x8a0014)
	if game.sfx and game.sfx.has_method("slice"): game.sfx.slice(key == "torso" or key == "head")
	return d

# труп: тело врага становится обломком, его можно резать дальше, хватать и бросать
func adoptCorpse(e) -> Debris:
	var d := Debris.new(self, e.root, {"kind": "corpse", "vel": e.vel, "radius": 0.32, "mass": 4.0, "dmg": 14.0, "life": 16.0, "groundY": 0.0})
	d.ch = e.ch; d.enemy = e
	var sv = e.get("severed"); d.severed = sv if sv != null else {}
	d.scale = e.get("scale")
	var spn = e.get("spin"); d.spin = spn if spn is Vector3 else Vector3.ZERO
	add(d)
	e.corpse = d
	return d

func _gib_geo(c1: int, c2: int) -> Array:
	var key := "gib|%d|%d" % [c1, c2]
	if not _geo_cache.has(key):
		var g := Geo.dodeca(1, 0).scale(1, 0.7, 0.9)
		var geo := Toon.mergeColored([{"g": g, "c": c1}, {"g": Geo.sphere(0.6, 6, 4), "c": c2, "p": [0, 0.35, 0], "s": [1, 0.4, 1]}])
		_geo_cache[key] = [geo, Toon.outlineFor(geo)]
	return _geo_cache[key]

# существо разрубили или раздавили: куски туши и кровь
func creatureGibs(e, dir: Vector3, force := 6.0) -> void:
	var c: Vector3 = e.center()
	var colv = e.ch.get("color"); var col: int = colv if colv else 0x555555
	var sc := _num(e.ch.get("len"), 1.0)
	var n := 4 + randi() % 3
	for i in n:
		var gg := _gib_geo((0xa01020 if enabled else 0x6a2aa8) if i % 3 == 2 else col, 0xc0102a if enabled else 0x8a40d0)
		var m := Toon.partMesh(gg[0], gg[1], vcMat(), 0.06)
		var r := 0.06 + randf() * 0.06 * sc
		m.scale = Vector3.ONE * r
		m.position = c + Vector3((randf() - 0.5) * 0.4, randf() * 0.2, (randf() - 0.5) * 0.4)
		T3.add(scene, m)
		var fl := Vector3(dir.x, 0, dir.z).normalized()
		var v := Vector3(randf() - 0.5, 0.6 + randf(), randf() - 0.5).normalized() * (2 + randf() * 3) + fl * minf(4, force * 0.4)
		add(Debris.new(self, m, {"kind": "gib", "vel": v, "ang": Vector3((randf() - 0.5) * 12, (randf() - 0.5) * 12, (randf() - 0.5) * 12), "radius": r * 1.1, "mass": 0.5, "dmg": 4.0, "life": 12.0}))
	splat(c, 1.1); spray(c, UP, 30, 3.5, 1, 0.05)
	if game.sfx and game.sfx.has_method("slice"): game.sfx.slice(true)

# молот: тело разлетается на части
func explode(who, dir: Vector3, power := 1.0) -> void:
	var sev = who.get("severed")
	var keys := []
	for k in ["head", "armL", "armR", "legL", "legR", "foreL", "foreR"]:
		if not _shas(sev, k): keys.append(k)
	var c: Vector3
	if who.has_method("center"): c = who.center()
	else:
		var rp: Vector3 = who.root.position; c = Vector3(rp.x, 0.45, rp.z)
	var n := 0
	for k in keys:
		if randf() < 0.35 and n >= 2: continue
		var part = who.ch.parts.get(k)
		if part == null or _shas(who.get("severed"), k): continue
		var out: Vector3 = T3.world_pos(part) - c
		out.y = 0.3; out = out.normalized()
		var v := out * (2.5 + randf() * 2.5 * power) + dir * 2 + Vector3(0, 1.5, 0)
		if sever(who, k, v, {"power": 1.0}): n += 1
	splat(c, 1.4)
	spray(c, UP, 40, 4, 1.2, 0.05)
	game.fx.text(c + Vector3(0, 0.6, 0), "ВДРЕБЕЗГИ!", {"color": "#ff6080", "stroke": "#300010", "size": 0.32, "life": 0.9})

func add(d) -> void:
	list.append(d)
	if d.kind == "corpse": # не больше 10 тел сразу
		var cs := []
		for x in list:
			if x.kind == "corpse" and not x.held and x.life > 1: cs.append(x)
		if cs.size() > 8: cs[0].life = 0.8
	# ограничиваем количество: убираем самые старые (не те, что в руке). Уже исчезающие не считаем,
	# иначе каждый новый кусок гасил бы всё больше старых и пол очищался целиком
	var n := 0
	for x in list:
		if (x.kind == "gib" or x.kind == "corpse") and not x.held and x.life > 1: n += 1
	var i := 0
	while i < list.size() and n > 50:
		var o = list[i]
		if (o.kind == "gib" or o.kind == "corpse") and not o.held and o.life > 1:
			o.life = 0.8; n -= 1
		i += 1

## Убрать объект из сцены. Свои куски (обломки, туши, предметы) освобождаются;
## отрубленные части и тела врагов только снимаются со сцены — их узлами владеет Enemies.
func _drop_obj(d) -> void:
	var o = d.obj
	if not is_instance_valid(o): return
	if o.get_parent() == scene: scene.remove_child(o)
	if d.kind == "shard" or d.kind == "prop" or (d.kind == "gib" and d.partKey == null):
		if o.get_parent() == null: o.queue_free()

func remove(d) -> void:
	for i in list.size():
		if is_same(list[i], d):
			list.remove_at(i); break
	_drop_obj(d)
	if not d.dead:
		d.dead = true
		d.breakable = null
		_call(d.onRemove)

# разрез трупов и кусков, через которые прошёл клинок
func cutCorpses(a: Vector3, b: Vector3, vel: Vector3, power: float) -> int:
	var n := 0
	for d in list.duplicate():
		if d.dead or d.kind != "corpse" or d.held or d.cutCd > 0: continue
		var c: Vector3 = d.center()
		if c.distance_to(a) > 1.6 and c.distance_to(b) > 1.6: continue
		var key = pickPart(d.ch, d.severed, a, b, 0.22)
		if key == null: continue
		d.cutCd = 0.25
		var piece = sever(d, key, vel, {"power": power})
		if piece: n += 1
	return n

# предметы арены, которые можно бросать
func spawnProps(_pillars = null) -> void:
	var defs := [barrel, crate, rock, barrel, crate, rock, barrel, crate]
	# по краям нефа и в боковых нефах — не на дороге к трону и не у дверей
	var spots := [Vector3(-4.0, 0, -1.2), Vector3(4.1, 0, -6.1), Vector3(-4.2, 0, -11.2), Vector3(3.6, 0, -12.4),
		Vector3(-9.0, 0, 0.0), Vector3(9.1, 0, 6.5), Vector3(-8.9, 0, 11.0), Vector3(9.0, 0, -4.6)]
	for i in defs.size():
		var p: Vector3 = spots[i]
		var o: Dictionary = defs[i].call()
		var mesh: M3 = o.mesh
		mesh.position = Vector3(p.x, o.radius * 0.6, p.z); mesh.rotation.y = randf() * 6
		T3.add(scene, mesh)
		var d := Debris.new(self, mesh, {"kind": "prop", "radius": o.radius, "mass": o.mass, "dmg": 8 + o.mass * 3, "life": INF, "label": o.label})
		add(d)
		if game.get("destruct") != null:
			var stone: bool = o.label == "Валун"
			game.destruct.add(mesh, {"mat": "stone" if stone else "wood", "debris": d, "hp": 70 if stone else 34})

static func _prop_geo(key: String, items_fn: Callable) -> Array:
	if not _geo_cache.has(key):
		var geo := Toon.mergeColored(items_fn.call())
		_geo_cache[key] = [geo, Toon.outlineFor(geo)]
	return _geo_cache[key]

func barrel() -> Dictionary:
	var gg := _prop_geo("barrel", func():
		var items := [{"g": Geo.cylinder(0.26, 0.26, 0.62, 12), "c": 0x7a4a26}]
		for y in [-0.22, 0.0, 0.22]: items.append({"g": Geo.cylinder(0.275, 0.275, 0.05, 12), "c": 0x3a3040, "p": [0, y, 0]})
		return items)
	return {"mesh": Toon.partMesh(gg[0], gg[1], vcMat(), 0.012), "radius": 0.32, "mass": 3.0, "label": "Бочка"}

func crate() -> Dictionary:
	var gg := _prop_geo("crate", func():
		var items := [{"g": Geo.box(0.5, 0.5, 0.5), "c": 0x9a6a3a}]
		for s in [-1, 1]:
			items.append({"g": Geo.box(0.52, 0.07, 0.52), "c": 0x5a3a20, "p": [0, s * 0.2, 0]})
			items.append({"g": Geo.box(0.07, 0.52, 0.52), "c": 0x5a3a20, "p": [s * 0.2, 0, 0]})
		return items)
	return {"mesh": Toon.partMesh(gg[0], gg[1], vcMat(), 0.012), "radius": 0.3, "mass": 2.5, "label": "Ящик"}

func rock() -> Dictionary:
	var gg := _prop_geo("rock", func():
		var g := Geo.dodeca(0.28, 0).scale(1, 0.8, 1.1)
		return [{"g": g, "c": 0x6a6478}, {"g": Geo.octa(0.08), "c": PURPLE, "p": [0.1, 0.18, 0.05]}])
	return {"mesh": Toon.partMesh(gg[0], gg[1], vcMat(), 0.012), "radius": 0.3, "mass": 4.0, "label": "Валун"}

func clear() -> void:
	for d in list:
		_drop_obj(d)
		if not d.dead:
			d.dead = true; d.breakable = null; _call(d.onRemove)
	list.clear(); emitters.clear()
	drops.clear(); decals.clear()

func update(dt: float) -> void:
	var g = game
	landBudget = 25
	drops.update(dt, self)
	# фонтаны из культей
	for i in range(emitters.size() - 1, -1, -1):
		var em: Dictionary = emitters[i]
		em.t -= dt
		if em.t <= 0 or not is_instance_valid(em.obj) or em.obj.get_parent() == null:
			emitters.remove_at(i); continue
		var k: float = em.t / em.t0
		var n := ((2 if k > 0.5 else 1) if randf() < k * em.rate * 2 else 0)
		if n == 0: continue
		var xf := T3.world_xf(em.obj)
		var dir: Vector3 = xf.basis.get_rotation_quaternion() * em.dir
		# пульсирующая струя
		var pulse := 0.6 + 0.4 * maxf(0, sin(g.time * 14))
		spray(xf.origin, dir, n * 2, 1.8 * pulse * (0.5 + k), 0.25, 0.028)
	# физика обломков
	var i := list.size() - 1
	while i >= 0:
		if i >= list.size():
			i -= 1; continue
		var d = list[i]
		i -= 1
		if not is_instance_valid(d.obj): # узел освободил другой модуль
			list.remove_at(i + 1)
			if not d.dead:
				d.dead = true; d.breakable = null; _call(d.onRemove)
			continue
		d.cutCd -= dt
		if d.life != INF:
			d.life -= dt
			if d.life < 1: d.obj.position.y -= dt * 0.4 # уходит в пол
			if d.life <= 0:
				remove(d); continue
		if d.kind == "corpse": corpsePose(d, dt)
		if d.held: continue
		var p: Vector3 = d.obj.position
		var v: Vector3 = d.vel
		var gy: float = d.groundY + _floorY(p.x, p.z)   # помост и ступени
		var moving: bool = v.length_squared() > 0.0004 or p.y > gy + 0.01
		if not moving:
			d.ang *= maxf(0, 1 - dt * 6); continue
		v.y -= GRAV * dt
		p += v * dt
		gy = d.groundY + _floorY(p.x, p.z)
		if d.kind != "corpse" and d.ang.length_squared() > 1e-4:
			var q := Quaternion(d.ang.normalized(), d.ang.length() * dt)
			d.obj.quaternion = (q * d.obj.quaternion).normalized()
		if p.y < gy:
			p.y = gy
			var impact := -v.y
			if impact > 3:
				d.obj.position = p; d.vel = v
				var hard: bool = d.kind == "prop" or d.kind == "shard"
				if not hard: splat(d.center(), minf(1.2, impact / 8))
				if g.sfx and g.sfx.has_method("thud"): g.sfx.thud(minf(1, impact / 10))
				if hard: g.fx.particles.burst(Vector3(p.x, 0.1, p.z), 8, 0x8a7a90, 2, 0.1, 0.4, {"grav": 6})
				# брошенный предмет разбивается о пол
				if d.breakable != null and (d.kind == "prop" or d.thrown) and impact > 6.5 and g.get("destruct") != null:
					g.destruct.impact(d.breakable, d.center(), v, d.mass)
					if d.dead: continue
					v = d.vel
			v.y = impact * 0.25 if impact > 2 else 0.0
			v.x *= 0.55; v.z *= 0.55; d.ang *= 0.6
			if impact < 2 and Vector2(v.x, v.z).length() < 0.4:
				v = Vector3.ZERO; d.thrown = false
			if d.thrown and v.length() < 3: d.thrown = false
		# стены арены
		var kr := _keepIn(p, d.radius * 0.8 + 0.05, d.wallR if d.wallR != null else _arenaR() - 0.25)
		p = kr[0]
		var wn = kr[1]
		if wn != null:
			var dn: float = v.x * wn.x + v.z * wn.z
			if dn > 0:
				v.x -= wn.x * dn * 1.5; v.z -= wn.z * dn * 1.5
				if dn > 6 and g.sfx and g.sfx.has_method("thud"): g.sfx.thud(0.6)
		# потолок комнаты
		var cy: float = _ceilAt(p.x, p.z) - d.radius
		if p.y > cy:
			p.y = cy
			if v.y > 0: v.y = -v.y * 0.3
		d.obj.position = p; d.vel = v
		# попадания брошенным
		if d.thrown:
			var sp := v.length()
			if sp < 3:
				d.thrown = false; continue
			var c: Vector3 = d.center()
			for e in g.targets():
				if e.get("dead") or e.get("held") or d.hitSet.has(e): continue
				var er := _num(e.get("radius"), 0.25)
				if e.center().distance_to(c) < d.radius + er + 0.15:
					d.hitSet[e] = true
					var dmg: float = d.dmg * minf(3, sp / 6) * g.player.dmgMult
					g.hitEnemy(e, dmg, d.vel, minf(9, sp * 0.45 * d.mass / 2 + 2), {"src": "throw", "at": c, "lift": 2.5, "stun": 1.2})
					if not e.get("isHero") and enabled: spray(c, d.vel.normalized(), 10, 2.5, 0.8, 0.05)
					g.fx.text(c + Vector3(0, 0.4, 0), "Бросок!", {"color": "#ffb0ff", "size": 0.2, "life": 0.6})
					d.vel *= 0.55
					if d.breakable != null and g.get("destruct") != null and sp > 7:
						g.destruct.impact(d.breakable, c, d.vel, d.mass * 0.7)
						if d.dead: break

# поза трупа: в полёте крутится, на земле ложится плашмя, в руке висит
func corpsePose(d, dt: float) -> void:
	var body: Node3D = d.ch.body
	var on_ground: bool = d.obj.position.y <= 0.001 and absf(d.vel.y) < 0.01
	var t: float = game.time
	if d.held:
		body.rotation.x += (0.15 - body.rotation.x) * minf(1, dt * 6)
		body.rotation.z += (sin(t * 3) * 0.2 - body.rotation.z) * minf(1, dt * 4)
		body.position.y += (0 - body.position.y) * minf(1, dt * 6)
		var P = d.ch.parts # руки и ноги болтаются
		for k in ["armL", "armR", "legL", "legR"]:
			if P.get(k) != null and not _shas(d.severed, k): P[k].rotation.x = sin(t * 5 + k.length()) * 0.4
		return
	if not on_ground:
		body.rotation.x += d.spin.x * dt * 0.6; body.rotation.z += d.spin.z * dt * 0.6
		d.spin *= maxf(0, 1 - dt * 0.5)
		return
	var tx: float = -PI / 2 * d.lie
	body.rotation.x += (tx - body.rotation.x) * minf(1, dt * 7)
	body.rotation.z += (0 - body.rotation.z) * minf(1, dt * 7)
	body.position.y += (0.1 - body.position.y) * minf(1, dt * 7)
