## Порт hands.js. Латные руки Повелителя с настоящими пальцами.
## В JS рука — один SkinnedMesh; здесь — жёсткие куски (тун + контур) под узлами-«костями» (G3):
## ладонь, 4 пальца по 3 фаланги и большой палец.
## Куски — из assets/hands/hands.glb (модель из Blender: 3d_models/tools/hands/build_hands.py):
## по объекту на кость, начало объекта в точке привязки кости, координаты — grip space правой руки.
## Текстуры: hands_base.png (цвет) и hands_glow.png (R — светящиеся трещины, G — блеск металла и когтей).
## Если GLB нет — старые куски из примитивов (buildGeo). API как в JS:
##   var h := Hands.Hand.new(left); parent.add_child(h.root); h.pose({...}); h.update(dt)
##   h.fingers[i].bones[j] (Node3D, кончик фаланги — локально (0, -L[j], 0)), h.fingers[i].L, h.thumb[j],
##   h.target / h.cur (Dictionary).
## Оси как у WebXR grip space (правая рука): рукоять контроллера идёт вдоль Z (−Z — к большому пальцу),
## тыльная сторона кисти смотрит в +X, ладонь — в −X, пальцы в раскрытой руке — в −Y, запястье — в +Y/+Z.
## Левая рука — зеркало по X.
class_name Hands
extends RefCounted

const DARK := 0x2a2236
const PLATE := 0x3a2e4a
const METAL := 0x9a90b0
const GLOW := 0xc070ff
const PALM := Vector3(0.044, 0, 0)           # центр ладони
const KNUCKLE_Y := -0.045
const FINGERS := [                            # z, длины фаланг
	{"name": "index", "z": -0.034, "L": [0.05, 0.034, 0.028]},
	{"name": "middle", "z": -0.0115, "L": [0.053, 0.036, 0.029]},
	{"name": "ring", "z": 0.0115, "L": [0.05, 0.034, 0.027]},
	{"name": "pinky", "z": 0.034, "L": [0.041, 0.028, 0.024]},
]
const THUMB_BASE := Vector3(0.034, -0.002, -0.05)
const THUMB_L := [0.04, 0.032, 0.028]
const SPLAY := [0.13, 0.03, -0.07, -0.17]     # разведение пальцев в раскрытой ладони

## Положение фаланг вокруг рукояти радиуса r (сечение XY): каждая фаланга ложится концом на окружность.
const GRIP_R := 0.034

static func wrapAngles(L: Array, r := GRIP_R) -> Array:
	var R := r + 0.012
	var S := Vector2(PALM.x, KNUCKLE_Y)
	var phi := -PI / 2
	var out := []
	for l0 in L:
		var l: float = l0
		var s := S.length()
		var ca := (R * R - s * s - l * l) / (2 * l * s)
		var best = null
		if ca < -1: best = atan2(-S.y, -S.x) # не дотягивается — прямо к центру
		else:
			ca = minf(1.0, ca)
			var a := acos(ca)
			var base := atan2(S.y, S.x)
			for cand in [base + a, base - a]:
				var E := Vector2(S.x + l * cos(cand), S.y + l * sin(cand))
				if S.x * E.y - S.y * E.x < 0: best = cand # по часовой: обхват идёт от костяшек к ладони
			if best == null: best = base - a
		# угол сгиба = насколько повернули направление «по часовой»
		var th: float = phi - float(best)
		while th < -PI: th += TAU
		while th > PI: th -= TAU
		th = clampf(th, 0.0, 1.95)
		phi -= th
		out.append(th)
		S = Vector2(S.x + l * cos(phi), S.y + l * sin(phi))
	return out

const POSE := {
	"open": [0.1, 0.1, 0.06],
	"fist": [1.5, 1.75, 1.15],
}
# большой палец: направления трёх фаланг в системе ладони
const T_OPEN := [Vector3(-0.25, -0.45, -0.86), Vector3(-0.2, -0.55, -0.81), Vector3(-0.12, -0.62, -0.77)]
const T_UP := [Vector3(-0.05, -0.12, -0.99), Vector3(0.0, -0.05, -1), Vector3(0.05, 0.0, -1)]
const T_CLOSED := [Vector3(-0.35, -0.78, -0.52), Vector3(-0.85, -0.52, 0.05), Vector3(-0.75, -0.1, 0.65)]
const NEG_Y := Vector3(0, -1, 0)

## THREE.Quaternion.setFromUnitVectors
static func fromUnitVectors(a: Vector3, b: Vector3) -> Quaternion:
	var r := a.dot(b) + 1.0
	var q: Quaternion
	if r < 1e-8:
		if absf(a.x) > absf(a.z): q = Quaternion(-a.y, a.x, 0, 0)
		else: q = Quaternion(0, -a.z, a.y, 0)
	else:
		var c := a.cross(b)
		q = Quaternion(c.x, c.y, c.z, r)
	return q.normalized()

# ---- материал (общий на обе руки) ----
static var toonMat: ToonMat = null      # запасные куски из примитивов (цвета вершин)
static var glbMat: ToonMat = null       # модель из GLB: атлас + свечение трещин
const DIR := "res://assets/hands/"
const OUTLINE_W := 0.0022               # контур тоньше, чем у запасных кусков: пальцы узкие
const GLOW_COL := Color(0.62, 0.22, 1.0)
const GLOW_HOT := Color(0.95, 0.78, 1.0)
static func mats() -> void:
	if toonMat == null: toonMat = Toon.vcToon()
	if glbMat == null and loadModel(): glbMat = _glbMat()
	Toon.outlineMat(OUTLINE_W)

## Тун с картой цвета; поверх — свечение трещин (пульсирует и бежит по руке), ступенчатый блик
## на когтях и заклёпках и слабый фиолетовый ободок по контуру кожи (glow_map: R трещины, G блик, B кожа). Шейдер попадает в MatLib._cache, его прогревает Warmup.
static func _glbMat() -> ToonMat:
	var m := ToonMat.new({"color": 0xffffff, "map": load(DIR + "hands_base.png"), "inject": {
		"uniforms": "uniform sampler2D glow_map : filter_linear_mipmap, hint_default_black;\nuniform vec3 glow_col = vec3(0.62, 0.22, 1.0);\nuniform vec3 glow_hot = vec3(0.95, 0.78, 1.0);\nuniform float glow_k = 1.0;\nuniform float spec_k = 0.55;\nuniform float rim_k = 0.16;\n",
		"fragment": """	vec4 gm = texture(glow_map, UV);
	vec3 vdir = normalize(CAMERA_POSITION_WORLD - v_wp);
	vec3 nv = dot(n, vdir) < 0.0 ? -n : n;   // у зеркальной (левой) руки нормаль может прийти вывернутой
	float sp = step(0.93, dot(nv, normalize(g_dir_dir + vdir))) * gm.g;
	c += sp * spec_k * (g_dir_col * 0.6 + vec3(0.25, 0.2, 0.35));
	float pulse = 0.72 + 0.28 * sin(TIME * 2.3 - (v_lp.y + v_lp.z) * 55.0);
	float rim = pow(1.0 - abs(dot(n, vdir)), 3.0);
	c += glow_col * gm.b * (0.008 + rim * rim_k * (0.8 + 0.2 * pulse));
	float core = smoothstep(0.5, 0.92, gm.r);
	c = mix(c, glow_hot * (0.8 + 0.2 * pulse), core * glow_k) + glow_col * gm.r * (0.3 + 0.55 * pulse) * glow_k;
"""}})
	m.set_shader_parameter("glow_map", load(DIR + "hands_glow.png"))
	return m

## Загрузить GLB с кусками рук (один раз). false — модели нет, тогда руки из примитивов.
static var glbParts = null      # null — ещё не пробовали; [] — нет модели; иначе 16 × {mesh, ol}
static func loadModel() -> bool:
	if glbParts != null: return glbParts.size() == 16
	glbParts = []
	var gp := DIR + "hands.glb"
	if not ResourceLoader.exists(gp) or not ResourceLoader.exists(DIR + "hands_base.png") or not ResourceLoader.exists(DIR + "hands_glow.png"):
		return false
	var ps = load(gp)
	if not (ps is PackedScene):
		push_warning("Hands: не удалось загрузить " + gp); return false
	var scene: Node = ps.instantiate()
	var out := []
	for b in 16:
		var mi := scene.find_child(boneName(b), true, false) as MeshInstance3D
		if mi == null or mi.mesh == null:
			push_warning("Hands: в %s нет куска %s" % [gp, boneName(b)])
			scene.free(); return false
		var mesh: Mesh = mi.mesh
		# контур: сглаженные нормали, обход граней обратный (как у Geo из three.js)
		var og := Geo.new()
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ix = arr[Mesh.ARRAY_INDEX]
			if ix == null or (ix as PackedInt32Array).is_empty(): ix = PackedInt32Array(range(pos.size()))
			var base := og.pos.size()
			og.pos.append_array(pos)
			for i in range(0, ix.size() - ix.size() % 3, 3):
				og.idx.append(base + ix[i]); og.idx.append(base + ix[i + 2]); og.idx.append(base + ix[i + 1])
		out.append({"mesh": mesh, "ol": og.smooth()})
	scene.free()
	glbParts = out
	return true

## Имя кости по индексу (как у узлов-костей руки и объектов в GLB)
static func boneName(b: int) -> String:
	if b == 0: return "palm"
	if b <= 12: return "%s%d" % [FINGERS[(b - 1) / 3].name, (b - 1) % 3]
	return "thumb%d" % (b - 13)

# ---- геометрия: куски, каждый привязан к одной кости ----
## Кости: 0 — ладонь; пальцы 1..12; большой 13..15. Возвращает [{geo, ol}] по костям
## (геометрия в системе своей кости в позе привязки).
static var built = null

static func _bind_pos(bone: int) -> Vector3:
	if bone == 0: return PALM
	if bone <= 12:
		var i := (bone - 1) / 3; var j := (bone - 1) % 3
		var f: Dictionary = FINGERS[i]
		var y := KNUCKLE_Y
		for k in j: y -= float(f.L[k])
		return Vector3(PALM.x, y, f.z)
	var tj := bone - 13
	var ty := THUMB_BASE.y
	for k in tj: ty -= float(THUMB_L[k])
	return Vector3(THUMB_BASE.x, ty, THUMB_BASE.z)

static func _P(x: float, y: float, z: float) -> Array: return [x, y, z]
static func _pc(parts: Array, geo: Geo, color: int, bone: int, p: Array, r = [0, 0, 0], s = [1, 1, 1]) -> void:
	parts[bone].append({"g": geo, "c": color, "p": p, "r": r, "s": s})

static func buildGeo() -> Array:
	if built != null: return built
	var parts := []
	for b in 16: parts.append([])
	# ладонь (в координатах grip space, кость 0 стоит в PALM)
	_pc(parts, Geo.box(0.022, 0.094, 0.094), PLATE, 0, _P(0.041, 0.003, 0))
	_pc(parts, Geo.box(0.012, 0.086, 0.086), DARK, 0, _P(0.057, 0.0, 0))
	_pc(parts, Geo.box(0.008, 0.04, 0.04), Toon.PURPLE, 0, _P(0.064, 0.004, 0), [0, 0, 0], [1, 1, 1])
	_pc(parts, Geo.octa(0.018, 0), GLOW, 0, _P(0.066, 0.004, 0), [0, 0, 0], [0.5, 1, 1])
	# запястье и наруч
	_pc(parts, Geo.cylinder(0.05, 0.066, 0.19, 8), PLATE, 0, _P(0.028, 0.1, 0.082), [PI / 4, 0, 0])
	_pc(parts, Geo.cylinder(0.07, 0.07, 0.028, 8), Toon.PURPLE, 0, _P(0.028, 0.068, 0.05), [PI / 4, 0, 0])
	for s2 in [-1.0, 1.0]:
		_pc(parts, Geo.cone(0.02, 0.09, 5), METAL, 0, _P(0.08, 0.12 + s2 * 0.02, 0.1 - s2 * 0.02), [0, 0, -1.2])
	# мякоть ладони у основания большого пальца
	_pc(parts, Geo.box(0.02, 0.05, 0.03), PLATE, 0, _P(0.03, 0.01, -0.036))
	# пальцы: в позе привязки прямые, вдоль −Y
	for i in FINGERS.size():
		var f: Dictionary = FINGERS[i]
		var y := KNUCKLE_Y
		var fz: float = f.z
		for j in 3:
			var l: float = f.L[j]
			var bone := 1 + i * 3 + j
			var w := 0.019 - j * 0.0015
			var t := 0.022 - j * 0.002
			if j < 2:
				_pc(parts, Geo.box(t, l, w), PLATE, bone, _P(PALM.x, y - l / 2, fz))
				_pc(parts, Geo.box(0.008, l * 0.8, w * 0.8), DARK, bone, _P(PALM.x + t / 2 + 0.002, y - l / 2, fz))        # пластина сверху
				_pc(parts, Geo.sphere(w * 0.55, 8, 6), DARK, bone, _P(PALM.x, y, fz))                                       # сустав
				if j == 0: _pc(parts, Geo.cone(0.008, 0.026, 4), METAL, bone, _P(PALM.x + 0.022, y - 0.012, fz), [0, 0, -PI / 2]) # шип на костяшке
			else:
				_pc(parts, Geo.box(t, l * 0.55, w), PLATE, bone, _P(PALM.x, y - l * 0.275, fz))
				_pc(parts, Geo.cone(w * 0.55, l * 0.75, 4), METAL, bone, _P(PALM.x, y - l * 0.55 - l * 0.3, fz), [PI, PI / 4, 0]) # коготь
				_pc(parts, Geo.sphere(w * 0.5, 8, 6), DARK, bone, _P(PALM.x, y, fz))
			y -= l
	# большой палец (в привязке тоже вдоль −Y от основания)
	var ty := THUMB_BASE.y
	for j in 3:
		var l: float = THUMB_L[j]
		var bone := 13 + j
		var r := 0.013 - j * 0.0015
		if j < 2: _pc(parts, Geo.capsule(r, l - r * 1.2, 3, 8), PLATE, bone, _P(THUMB_BASE.x, ty - l / 2, THUMB_BASE.z))
		else:
			_pc(parts, Geo.capsule(r, l * 0.35, 3, 8), PLATE, bone, _P(THUMB_BASE.x, ty - l * 0.3, THUMB_BASE.z))
			_pc(parts, Geo.cone(r * 0.9, l * 0.7, 4), METAL, bone, _P(THUMB_BASE.x, ty - l * 0.78, THUMB_BASE.z), [PI, PI / 4, 0])
		_pc(parts, Geo.sphere(r * 1.05, 8, 6), DARK, bone, _P(THUMB_BASE.x, ty, THUMB_BASE.z))
		ty -= l
	built = []
	for b in 16:
		var geo := Toon.mergeColored(parts[b])
		var bp := _bind_pos(b)
		geo.translate(-bp.x, -bp.y, -bp.z)
		# контур: сглаженные нормали, вершины сливаются только внутри одной кости
		built.append({"geo": geo, "ol": Toon.outlineFor(geo)})
	return built


class Hand extends RefCounted:
	var left := false
	var root: G3
	var palm: G3
	var fingers := []
	var thumb := []
	var bones := []
	var meshes := []
	var mesh: M3 = null       # кусок ладони (аналог this.mesh в JS)
	var target := {}
	var cur := {}

	func _init(is_left := false) -> void:
		Hands.mats()
		var glb := Hands.loadModel()
		var parts: Array = Hands.glbParts if glb else Hands.buildGeo()
		left = is_left
		root = G3.new("hand_L" if left else "hand_R")
		if left: root.scale.x = -1
		# кости
		palm = G3.new("palm"); palm.position = Hands.PALM; bones.append(palm)
		for i in Hands.FINGERS.size():
			var f: Dictionary = Hands.FINGERS[i]
			var chain := []
			var parent: G3 = palm
			for j in 3:
				var b := G3.new("%s%d" % [f.name, j])
				if j == 0: b.position = Vector3(0, Hands.KNUCKLE_Y - Hands.PALM.y, float(f.z) - Hands.PALM.z)
				else: b.position = Vector3(0, -float(f.L[j - 1]), 0)
				parent.add_child(b); bones.append(b); chain.append(b); parent = b
			fingers.append({"bones": chain, "L": f.L, "wraps": {}, "cur": 0.3, "splay": Hands.SPLAY[i]})
		var tp: G3 = palm
		for j in 3:
			var b := G3.new("thumb%d" % j)
			if j == 0: b.position = Hands.THUMB_BASE - Hands.PALM
			else: b.position = Vector3(0, -float(Hands.THUMB_L[j - 1]), 0)
			tp.add_child(b); bones.append(b); thumb.append(b); tp = b
		root.add_child(palm)
		# жёсткие куски на костях (+ контур)
		for bi in bones.size():
			var d: Dictionary = parts[bi]
			var m: M3
			if glb:
				m = M3.new(null, Hands.glbMat); m.mesh = d.mesh
				var o := M3.new(d.ol, Toon.outlineMat(Hands.OUTLINE_W))
				o.noRaycast = true; o.name = "outline"
				m.add_child(o)
			else:
				m = Toon.partMesh(d.geo, d.ol, Hands.toonMat, 0.006)
			m.name = "piece"
			(bones[bi] as Node3D).add_child(m)
			meshes.append(m)
		mesh = meshes[0]
		# цели: значения сгиба 0..1
		target = {"index": 0.3, "middle": 0.3, "ring": 0.3, "pinky": 0.3, "thumb": 0.3, "up": 0.0, "wrap": false, "spread": 0.0, "wrapR": Hands.GRIP_R}
		cur = {"index": 0.3, "middle": 0.3, "ring": 0.3, "pinky": 0.3, "thumb": 0.3, "up": 0.0, "wrap": 0.0, "spread": 0.0}
		apply()

	## поза одной командой (Object.assign(target, o))
	func pose(o: Dictionary) -> void:
		for k in o: target[k] = o[k]

	func update(dt: float) -> void:
		var k := minf(1.0, dt * 22)
		for n in ["index", "middle", "ring", "pinky", "thumb", "up", "spread"]:
			cur[n] += (float(target.get(n, cur[n])) - cur[n]) * k
		cur.wrap += ((1.0 if target.get("wrap", false) else 0.0) - cur.wrap) * k
		apply()

	func apply() -> void:
		var C := cur
		var wr = target.get("wrapR")
		if wr == null or float(wr) == 0.0: wr = Hands.GRIP_R
		var rkey := roundi(float(wr) * 1000)
		for i in Hands.FINGERS.size():
			var f: Dictionary = Hands.FINGERS[i]
			var F: Dictionary = fingers[i]
			var c: float = C[f.name]
			if not F.wraps.has(rkey): F.wraps[rkey] = Hands.wrapAngles(F.L, rkey / 1000.0)
			var wrap: Array = F.wraps[rkey]
			var bl: Array = F.bones
			for j in 3:
				var fist: float = Hands.POSE.fist[j]; var open: float = Hands.POSE.open[j]
				var closed := fist + (float(wrap[j]) - fist) * float(C.wrap)
				var a := open + (closed - open) * c
				var sp: float = F.splay
				(bl[j] as Node3D).rotation = Vector3(sp * float(C.spread) * (1 - c) + sp * 0.25 if j == 0 else 0.0, 0, -a)
		# большой палец: направления фаланг смешиваем и переводим в локальные повороты костей
		var parentQ := Quaternion.IDENTITY
		for j in 3:
			var d: Vector3 = (Hands.T_OPEN[j] as Vector3).lerp(Hands.T_UP[j], float(C.up)).lerp(Hands.T_CLOSED[j], float(C.thumb)).normalized()
			var world := Hands.fromUnitVectors(Hands.NEG_Y, d)
			(thumb[j] as Node3D).quaternion = parentQ.inverse() * world
			parentQ = world
