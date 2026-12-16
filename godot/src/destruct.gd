## Порт destruct.js: разрушаемость — всё на арене режется, крошится и взрывается.
## Объект режется плоскостью клинка (как ударил — так и разрезал) или раскалывается на куски.
## Следы ударов (порезы, трещины, ожоги) — дочерние меши (декали), при разрушении переезжают на свой обломок.
## Записи объектов (B) — Dictionary: {mesh, pos, col, mat, M, hp, maxHp, vol, center, r, debris, box, grid,
## onBreak, onReset, world, marks, cd, burn, planes, depth, falls, original, immune, broken}.
## Колбэки onBreak/onReset/debris.onRemove — Callable (с аргументом B или без).
class_name Destruct
extends RefCounted

const MATS := {
	"wood": {"hp": 40.0, "inner": 0xe0b070, "chip": 0x9a6a3a, "cut": 1.0, "dens": 500.0, "snd": "wood"},
	"stone": {"hp": 110.0, "inner": 0xb0a6c0, "chip": 0x8a7a90, "cut": 0.55, "dens": 2200.0, "snd": "stone"},
	"metal": {"hp": 80.0, "inner": 0xc8c8d8, "chip": 0xb0b0c0, "cut": 0.6, "dens": 3000.0, "snd": "metal"},
	"crystal": {"hp": 26.0, "inner": 0xffe0ff, "chip": 0xd090ff, "cut": 1.3, "dens": 1500.0, "snd": "crystal", "glow": true},
	"bone": {"hp": 50.0, "inner": 0xfff0e0, "chip": 0xe8e0d0, "cut": 0.9, "dens": 1200.0, "snd": "bone"},
	"glass": {"hp": 14.0, "inner": 0xe8d8ff, "chip": 0x9a70ff, "cut": 1.6, "dens": 2500.0, "snd": "crystal", "glow": true},
	"cloth": {"hp": 18.0, "inner": 0x5a0a18, "chip": 0x7a1226, "cut": 2.2, "dens": 300.0, "snd": "wood"},
}
const MAX_SHARDS := 90
const MARKS_PER := 14
const UP := Vector3(0, 1, 0)
const Z := Vector3(0, 0, 1)
const PURPLE := 0xa040ff

# ---------- текстуры следов ----------
static var MARK = null
static func markMats() -> Dictionary:
	if MARK: return MARK
	var slash := Toon.canvasTex(128, 32, func(c, w, h):
		c.clearRect(0, 0, w, h)
		var grd = c.createLinearGradient(0, 0, 0, h)
		grd.addColorStop(0, "rgba(0,0,0,0)"); grd.addColorStop(0.35, "rgba(60,20,40,0.9)"); grd.addColorStop(0.5, "rgba(10,2,8,1)"); grd.addColorStop(0.65, "rgba(60,20,40,0.9)"); grd.addColorStop(1, "rgba(0,0,0,0)")
		c.fillStyle = grd; c.beginPath(); c.moveTo(0, h / 2.0); c.quadraticCurveTo(w / 2.0, -2, w, h / 2.0); c.quadraticCurveTo(w / 2.0, h + 2, 0, h / 2.0); c.fill()
		c.strokeStyle = "rgba(255,230,255,0.5)"; c.lineWidth = 1; c.beginPath(); c.moveTo(6, h / 2.0 - 3); c.quadraticCurveTo(w / 2.0, 3, w - 6, h / 2.0 - 3); c.stroke()
	)
	var scorch := Toon.canvasTex(128, 128, func(c, w, h):
		var g = c.createRadialGradient(64, 64, 2, 64, 64, 62)
		g.addColorStop(0, "rgba(8,0,12,0.95)"); g.addColorStop(0.35, "rgba(25,4,34,0.85)"); g.addColorStop(0.7, "rgba(70,20,110,0.3)"); g.addColorStop(1, "rgba(0,0,0,0)")
		c.fillStyle = g; c.fillRect(0, 0, w, h)
		# неровный рваный край — лучи сажи
		c.globalCompositeOperation = "source-over"
		for i in 22:
			var a := randf() * 6.283; var l := 34 + randf() * 24; var wd := 0.08 + randf() * 0.12
			var gr = c.createLinearGradient(64, 64, 64 + cos(a) * l, 64 + sin(a) * l)
			gr.addColorStop(0, "rgba(15,2,22,0.6)"); gr.addColorStop(1, "rgba(15,2,22,0)")
			c.fillStyle = gr; c.beginPath(); c.moveTo(64, 64)
			c.lineTo(64 + cos(a - wd) * l, 64 + sin(a - wd) * l); c.lineTo(64 + cos(a + wd) * l, 64 + sin(a + wd) * l); c.fill()
		# тлеющие фиолетовые прожилки
		c.strokeStyle = "rgba(200,120,255,0.45)"; c.lineWidth = 1.2
		for i in 7:
			var a := randf() * 6.283; var r := 10.0
			c.beginPath(); c.moveTo(64 + cos(a) * r, 64 + sin(a) * r)
			for k in 5:
				r += 6 + randf() * 6; a += (randf() - 0.5) * 0.6; c.lineTo(64 + cos(a) * r, 64 + sin(a) * r)
			c.stroke()
	)
	var crack := Toon.canvasTex(128, 128, func(c, w, h):
		c.strokeStyle = "rgba(15,5,20,0.95)"; c.lineCap = "round"
		for i in 8:
			var x := 64.0; var y := 64.0; var a := (i / 8.0) * 6.28 + randf() * 0.5; c.lineWidth = 4
			c.beginPath(); c.moveTo(x, y)
			for s in 6:
				a += (randf() - 0.5) * 0.9; x += cos(a) * 9; y += sin(a) * 9; c.lineTo(x, y); c.lineWidth = maxf(1, 4 - s * 0.6)
			c.stroke()
		var g = c.createRadialGradient(64, 64, 0, 64, 64, 22); g.addColorStop(0, "rgba(20,8,26,0.9)"); g.addColorStop(1, "rgba(0,0,0,0)"); c.fillStyle = g; c.fillRect(0, 0, w, h)
	)
	var mk := func(map): return BasicMat.new({"map": map, "transparent": true, "depthWrite": false, "polygonOffset": true, "polygonOffsetDist": 0.004})
	MARK = {"slash": mk.call(slash), "scorch": mk.call(scorch), "crack": mk.call(crack), "geo": Geo.plane(1, 1)}
	return MARK

static var matCache := {}
## материал граней по умолчанию для обломков (у мешей из Blender он записан в самих вершинах)
const SHARD_SURF := {"wood": WorldMat.WOOD, "stone": WorldMat.STONE, "metal": WorldMat.IRON, "crystal": WorldMat.GEM, "bone": WorldMat.BONE, "glass": WorldMat.GEM, "cloth": WorldMat.CLOTH}
static func shardMat(type: String) -> WorldMat:
	if matCache.has(type): return matCache[type]
	var m := WorldMat.new(SHARD_SURF.get(type, WorldMat.STONE), T3.col(0x5018a0) if MATS[type].get("glow", false) else Color(0, 0, 0))
	matCache[type] = m
	return m

# ---------- геометрия: плоский разрез с заглушкой ----------
## pos, col: треугольники подряд (PackedVector3Array / PackedColorArray). n·p = c — плоскость.
## Возвращает [перед, зад] — {pos, col} или null. capCol: Color (линейный) заглушки или null.
static func splitTris(pos: PackedVector3Array, col: PackedColorArray, n: Vector3, c: float, capCol = null, noCap := false) -> Array:
	var F := PackedVector3Array(); var Fc := PackedColorArray()
	var B := PackedVector3Array(); var Bc := PackedColorArray()
	var cut := PackedVector3Array()
	var v := [Vector3(), Vector3(), Vector3()]
	var k := [Color(), Color(), Color()]
	var d := [0.0, 0.0, 0.0]
	var cnt := pos.size() - pos.size() % 3
	var i := 0
	while i < cnt:
		var np := 0; var nn := 0
		for j in 3:
			var vv: Vector3 = pos[i + j]
			v[j] = vv; k[j] = col[i + j]
			var dd := n.dot(vv) - c
			d[j] = dd
			if dd > 1e-6: np += 1
			elif dd < -1e-6: nn += 1
		i += 3
		if nn == 0:
			for j in 3: F.append(v[j]); Fc.append(k[j])
			continue
		if np == 0:
			for j in 3: B.append(v[j]); Bc.append(k[j])
			continue
		var fp := PackedVector3Array(); var fc := PackedColorArray()
		var bp := PackedVector3Array(); var bc := PackedColorArray()
		for j in 3:
			var jn := (j + 1) % 3
			var a: float = d[j]; var b: float = d[jn]
			if a >= 0: fp.append(v[j]); fc.append(k[j])
			if a <= 0: bp.append(v[j]); bc.append(k[j])
			if (a > 0 and b < 0) or (a < 0 and b > 0):
				var t := a / (a - b)
				var p: Vector3 = v[j].lerp(v[jn], t)
				var q: Color = k[j].lerp(k[jn], t)
				fp.append(p); fc.append(q); bp.append(p); bc.append(q); cut.append(p)
		for j in range(1, fp.size() - 1):
			F.append(fp[0]); F.append(fp[j]); F.append(fp[j + 1])
			Fc.append(fc[0]); Fc.append(fc[j]); Fc.append(fc[j + 1])
		for j in range(1, bp.size() - 1):
			B.append(bp[0]); B.append(bp[j]); B.append(bp[j + 1])
			Bc.append(bc[0]); Bc.append(bc[j]); Bc.append(bc[j + 1])
	# заглушка: выпуклая оболочка точек среза
	if not noCap and cut.size() >= 3 and capCol != null:
		var u := ((UP if absf(n.y) < 0.9 else Z).cross(n)).normalized()
		var w := n.cross(u) # u × w = n
		var pts := []
		for p in cut: pts.append([p.dot(u), p.dot(w), p])
		pts.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
		var cr := func(o, a, b) -> float: return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
		var lo := []; var hi := []
		for p in pts:
			while lo.size() >= 2 and cr.call(lo[-2], lo[-1], p) <= 1e-9: lo.pop_back()
			lo.append(p)
		for ii in range(pts.size() - 1, -1, -1):
			var p = pts[ii]
			while hi.size() >= 2 and cr.call(hi[-2], hi[-1], p) <= 1e-9: hi.pop_back()
			hi.append(p)
		var hull := lo.slice(0, lo.size() - 1) + hi.slice(0, hi.size() - 1) # против часовой вокруг n
		if hull.size() >= 3:
			var cen := Vector3.ZERO
			for h in hull: cen += h[2]
			cen /= hull.size()
			var cc: Color = capCol; cc.a = 1.0
			var cd := Color(cc.r * 0.8, cc.g * 0.8, cc.b * 0.8, 1.0)
			for ii in hull.size():
				var a: Vector3 = hull[ii][2]; var b: Vector3 = hull[(ii + 1) % hull.size()][2]
				F.append(cen); F.append(b); F.append(a); Fc.append(cc); Fc.append(cd); Fc.append(cd) # нормаль −n
				B.append(cen); B.append(a); B.append(b); Bc.append(cc); Bc.append(cd); Bc.append(cd) # нормаль +n
	return [{"pos": F, "col": Fc} if F.size() >= 3 else null, {"pos": B, "col": Bc} if B.size() >= 3 else null]

## {mn, mx, c, s} — Vector3
static func bbox(pos: PackedVector3Array) -> Dictionary:
	var mn := Vector3(INF, INF, INF); var mx := Vector3(-INF, -INF, -INF)
	for p in pos:
		mn = mn.min(p); mx = mx.max(p)
	return {"mn": mn, "mx": mx, "c": (mn + mx) * 0.5, "s": mx - mn}
static func volOf(bb: Dictionary) -> float:
	var s: Vector3 = bb.s
	return maxf(1e-5, s.x * s.y * s.z * 0.6)
static func _vmax(v: Vector3) -> float: return maxf(v.x, maxf(v.y, v.z))
static func _vmin(v: Vector3) -> float: return minf(v.x, minf(v.y, v.z))
static func _cbrt(x: float) -> float: return signf(x) * pow(absf(x), 1.0 / 3.0)

## Геометрия узла: M3.geometry, иначе ArrayMesh/PrimitiveMesh узла, иначе слияние дочерних M3 (без контуров).
static func _geo_of(node: Node3D) -> Geo:
	var g = node.get("geometry")
	if g is Geo: return g
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		var m: Mesh = (node as MeshInstance3D).mesh
		if m.get_surface_count() > 0:
			var arr := m.surface_get_arrays(0)
			var r := Geo.new()
			r.pos = arr[Mesh.ARRAY_VERTEX]
			if arr[Mesh.ARRAY_NORMAL] != null: r.nrm = arr[Mesh.ARRAY_NORMAL]
			if arr[Mesh.ARRAY_COLOR] != null: r.col = arr[Mesh.ARRAY_COLOR]
			if arr[Mesh.ARRAY_TEX_UV] != null:
				for u in arr[Mesh.ARRAY_TEX_UV]: r.uv.append(Vector2(u.x, 1.0 - u.y))
			var ix = arr[Mesh.ARRAY_INDEX]
			if ix == null:
				ix = PackedInt32Array(range(r.pos.size()))
			for t in range(0, ix.size() - 2, 3): # обход Godot -> three
				r.idx.append(ix[t]); r.idx.append(ix[t + 2]); r.idx.append(ix[t + 1])
			return r
	var parts := []
	var inv := T3.world_xf(node).affine_inverse()
	T3.traverse(node, func(n):
		if n != node and n is M3 and not n.noRaycast and n.geometry:
			var gg: Geo = n.geometry.toNonIndexed()
			gg.apply(inv * T3.world_xf(n))
			if gg.col.size() != gg.pos.size():
				var mc = n.material.get("color") if n.material else null
				gg.set_color(mc if mc is Color else Color(1, 1, 1))
			parts.append(gg))
	return Geo.merge(parts) if parts.size() else Geo.new()

# Готовим меш: треугольники + цвета вершин, масштаб запечён.
static func prepGeo(mesh: Node3D) -> Dictionary:
	var g := _geo_of(mesh)
	if not g.idx.is_empty(): g = g.toNonIndexed()
	var n := g.pos.size()
	var pos := PackedVector3Array(); pos.resize(n)
	var col := PackedColorArray(); col.resize(n)
	var s := mesh.scale
	var mat = mesh.get("material")
	if mat == null and mesh is GeometryInstance3D: mat = (mesh as GeometryInstance3D).material_override
	var mc := Color(1, 1, 1)
	var vc := false
	if mat != null:
		var cc = mat.get("color")
		if cc is Color: mc = cc
		elif mat is StandardMaterial3D: mc = (mat as StandardMaterial3D).albedo_color.srgb_to_linear()
		var o = mat.get("_o")
		if o is Dictionary and o.get("vertexColors", false) and g.col.size() == n: vc = true
	elif g.col.size() == n: vc = true
	mc.a = 1.0
	for i in n:
		pos[i] = g.pos[i] * s
		if vc:
			var c := g.col[i]; c.a = 1.0; col[i] = c
		else: col[i] = mc
	return {"pos": pos, "col": col}

## Порт THREE.DecalGeometry: треугольники меша, обрезанные коробкой проектора (позиция + ориентация, размер),
## UV по проекции. Результат — Geo в МИРОВЫХ координатах (pos, nrm, uv), без индексов.
static func decalGeometry(mesh: Node3D, position: Vector3, orientation: Basis, size: Vector3) -> Geo:
	var g = mesh.get("geometry")
	if not (g is Geo) or g.pos.is_empty(): return Geo.new()
	return decalGeo(g, T3.world_xf(mesh), position, orientation, size)

## То же без узлов сцены (можно в потоке): g — геометрия меша, mw — его мировая матрица
static func decalGeo(g: Geo, mw: Transform3D, position: Vector3, orientation: Basis, size: Vector3) -> Geo:
	var out := Geo.new()
	var proj := Transform3D(orientation, position)
	var to_p := proj.affine_inverse() * mw
	var hs := size * 0.5
	var vp := PackedVector3Array(); var vn := PackedVector3Array()
	var has_n: bool = g.nrm.size() == g.pos.size()
	var use_idx: bool = not g.idx.is_empty()
	var cnt: int = g.idx.size() if use_idx else g.pos.size() - g.pos.size() % 3
	for f in range(0, cnt, 3):
		var ia: int = g.idx[f] if use_idx else f
		var ib: int = g.idx[f + 1] if use_idx else f + 1
		var ic: int = g.idx[f + 2] if use_idx else f + 2
		var a: Vector3 = to_p * g.pos[ia]; var b: Vector3 = to_p * g.pos[ib]; var c: Vector3 = to_p * g.pos[ic]
		# треугольник целиком за одной гранью коробки — обрезка его всё равно выбросит
		if (a.x > hs.x and b.x > hs.x and c.x > hs.x) or (a.x < -hs.x and b.x < -hs.x and c.x < -hs.x): continue
		if (a.y > hs.y and b.y > hs.y and c.y > hs.y) or (a.y < -hs.y and b.y < -hs.y and c.y < -hs.y): continue
		if (a.z > hs.z and b.z > hs.z and c.z > hs.z) or (a.z < -hs.z and b.z < -hs.z and c.z < -hs.z): continue
		vp.append(a); vp.append(b); vp.append(c)
		if has_n:
			vn.append((mw.basis * g.nrm[ia]).normalized()); vn.append((mw.basis * g.nrm[ib]).normalized()); vn.append((mw.basis * g.nrm[ic]).normalized())
		else:
			var fn: Vector3 = (mw.basis * (g.pos[ic] - g.pos[ib]).cross(g.pos[ia] - g.pos[ib])).normalized()
			vn.append(fn); vn.append(fn); vn.append(fn)
	if vp.is_empty(): return out
	for plane in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var r := _decal_clip(vp, vn, plane, size)
		vp = r[0]; vn = r[1]
		if vp.is_empty(): return out
	out.pos.resize(vp.size()); out.nrm = vn; out.uv.resize(vp.size())
	for i in vp.size():
		var v := vp[i]
		out.uv[i] = Vector2(0.5 + v.x / size.x, 0.5 + v.y / size.y)
		out.pos[i] = proj * v
	return out

static func _decal_clip(ip: PackedVector3Array, inn: PackedVector3Array, plane: Vector3, size: Vector3) -> Array:
	var s := 0.5 * absf(size.dot(plane))
	var op := PackedVector3Array(); var on := PackedVector3Array()
	for i in range(0, ip.size(), 3):
		var d1 := ip[i].dot(plane) - s; var d2 := ip[i + 1].dot(plane) - s; var d3 := ip[i + 2].dot(plane) - s
		var o1 := d1 > 0; var o2 := d2 > 0; var o3 := d3 > 0
		var total := int(o1) + int(o2) + int(o3)
		var P1 := ip[i]; var P2 := ip[i + 1]; var P3 := ip[i + 2]
		var N1 := inn[i]; var N2 := inn[i + 1]; var N3 := inn[i + 2]
		match total:
			0:
				op.append(P1); op.append(P2); op.append(P3); on.append(N1); on.append(N2); on.append(N3)
			1:
				if o1:
					var t3 := d1 / (d1 - d2); var t4 := d1 / (d1 - d3)
					var c3 := P1.lerp(P2, t3); var c4 := P1.lerp(P3, t4); var m3 := N1.lerp(N2, t3); var m4 := N1.lerp(N3, t4)
					op.append_array([P2, P3, c3, c4, c3, P3]); on.append_array([N2, N3, m3, m4, m3, N3])
				elif o2:
					var t3 := d2 / (d2 - d1); var t4 := d2 / (d2 - d3)
					var c3 := P2.lerp(P1, t3); var c4 := P2.lerp(P3, t4); var m3 := N2.lerp(N1, t3); var m4 := N2.lerp(N3, t4)
					op.append_array([c3, P3, P1, P3, c3, c4]); on.append_array([m3, N3, N1, N3, m3, m4])
				else:
					var t3 := d3 / (d3 - d1); var t4 := d3 / (d3 - d2)
					var c3 := P3.lerp(P1, t3); var c4 := P3.lerp(P2, t4); var m3 := N3.lerp(N1, t3); var m4 := N3.lerp(N2, t4)
					op.append_array([P1, P2, c3, c4, c3, P2]); on.append_array([N1, N2, m3, m4, m3, N2])
			2:
				var A: Vector3; var Bv: Vector3; var C: Vector3; var NA: Vector3; var NB: Vector3; var NC: Vector3
				var da: float; var db: float; var dc: float
				if not o1: A = P1; Bv = P2; C = P3; NA = N1; NB = N2; NC = N3; da = d1; db = d2; dc = d3
				elif not o2: A = P2; Bv = P3; C = P1; NA = N2; NB = N3; NC = N1; da = d2; db = d3; dc = d1
				else: A = P3; Bv = P1; C = P2; NA = N3; NB = N1; NC = N2; da = d3; db = d1; dc = d2
				var tb := da / (da - db); var tc := da / (da - dc)
				op.append_array([A, A.lerp(Bv, tb), A.lerp(C, tc)]); on.append_array([NA, NA.lerp(NB, tb), NA.lerp(NC, tc)])
	return [op, on]

# ---------- Destruct ----------
var game
var list := []
var shards := 0
var markCount := 0
var now := 0.0
var floor := {}
var grids := []
var broken := []
var surf = null

func _init(game_) -> void:
	game = game_
	markMats()
	# следы на полу
	for k in ["scorch", "crack"]:
		var g := Geo.plane(1, 1).rotateX(-PI / 2)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g.mesh()
		mm.instance_count = 80
		var zx := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
		for i in 80: mm.set_instance_transform(i, zx)
		mm.visible_instance_count = 0
		var m := MultiMeshInstance3D.new()
		m.name = "FloorMarks_" + k
		m.multimesh = mm; m.material_override = MARK[k]
		m.sorting_offset = 2 * 0.05
		m.custom_aabb = AABB(Vector3(-200, -5, -200), Vector3(400, 10, 400))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		T3.add(game.scene, m)
		floor[k] = {"m": m, "mm": mm, "next": 0, "count": 0}

static func _idx(arr: Array, x) -> int:
	for i in arr.size():
		if is_same(arr[i], x): return i
	return -1

# ---------- регистрация ----------
## mesh — меш в сцене; o: {mat, hp, debris, onBreak, onReset, falls: [{mesh, mat, groundY}], data, vol, box, grid, planes, depth, shard}
func add(mesh: Node3D, o := {}) -> Dictionary:
	var data = o.get("data")
	if data == null: data = prepGeo(mesh)
	var pos: PackedVector3Array = data.pos; var col: PackedColorArray = data.col
	var bb: Dictionary = data.bb if data.has("bb") else bbox(pos)
	var matName: String = o.get("mat") if o.get("mat") else "stone"
	var M: Dictionary = MATS[matName]
	var vol: float = o.vol if o.get("vol") else volOf(bb)
	var c: Vector3 = bb.c
	var r := 0.0
	if data.has("r"): r = data.r
	else:
		for p in pos: r = maxf(r, p.distance_to(c))
	var hp: float = float(o.hp) if o.get("hp") != null else float(roundi(M.hp * maxf(0.3, _cbrt(vol / 0.12))))
	var deb = o.get("debris")
	var B := {"mesh": mesh, "pos": pos, "col": col, "mat": matName, "M": M, "hp": hp, "maxHp": hp, "vol": vol, "center": c, "r": r,
		"debris": deb, "box": bb if o.get("box") else null, "grid": o.get("grid"),
		"onBreak": o.get("onBreak"), "onReset": null, "world": deb == null, "marks": [], "cd": {}, "burn": 0.0,
		"planes": o.get("planes") if o.get("planes") != null else [], "depth": int(o.get("depth", 0)),
		"falls": o.get("falls") if o.get("falls") != null else [], "original": deb == null and not o.get("shard", false),
		"immune": 0.0, "broken": false, "stub": false,
		"fixed": o.get("fixed", false), "wc": null, "inv": null}   # fixed — никогда не двигается: центр и обратная матрица кэшируются
	if deb != null: deb.breakable = B
	list.append(B)
	return B

func remove(B) -> void:
	var i := _idx(list, B)
	if i >= 0: list.remove_at(i)

func worldCenter(B, _v = null) -> Vector3:
	if B.fixed:
		if B.wc == null: B.wc = T3.world_xf(B.mesh) * B.center
		return B.wc
	return T3.world_xf(B.mesh) * B.center

func alive(B) -> bool:
	if B.get("pending", false): return false
	var d = B.get("debris")
	if d != null and d.dead: return false
	var m = B.get("mesh")
	if not is_instance_valid(m): return false
	return m.visible and m.get_parent() != null

# свежие обломки неуязвимы долю секунды, иначе луч дробит их лавиной
func hittable(B) -> bool: return alive(B) and not (B.immune > now)

# ---------- общие попадания ----------
static func _segP(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(1e-6, ab.length_squared()), 0, 1)
	return a + ab * t

## Объекты у отрезка a-b (для клинка, луча) в пределах rad: [{B, at}]
func alongSeg(a: Vector3, b: Vector3, rad: float) -> Array:
	_wake_seg(a, b, rad)
	var out := []
	for B in list:
		var c: Vector3
		if B.fixed:   # неподвижные мишени: сначала дешёвая проверка расстояния по кэшу
			c = worldCenter(B)
			if _segP(a, b, c).distance_to(c) >= B.r + rad or not hittable(B): continue
		else:
			if not hittable(B): continue
			c = worldCenter(B)
		var q := _segP(a, b, c)
		if q.distance_to(c) >= B.r + rad: continue
		if B.box != null and boxGap(B, q) > rad + 0.02: continue
		out.append({"B": B, "at": q})
	return out

func hitSphere(p: Vector3, r: float):
	_wake_sphere(p, r)
	for B in list:
		if B.fixed:
			if worldCenter(B).distance_to(p) >= B.r + r: continue
		if not hittable(B): continue
		if B.box != null:
			if boxGap(B, p) < r: return B
			continue
		if worldCenter(B).distance_to(p) < B.r * 0.85 + r: return B
	return null

# расстояние от точки до плоского «ящика» (стены, плиты потолка) — для них сфера слишком груба
func boxGap(B, p: Vector3) -> float:
	var l: Vector3
	if B.fixed:
		if B.inv == null: B.inv = T3.world_xf(B.mesh).affine_inverse()
		l = B.inv * p
	else: l = T3.world_xf(B.mesh).affine_inverse() * p
	var bb: Dictionary = B.box
	var c: Vector3 = bb.c; var s: Vector3 = bb.s
	var dx := maxf(0, absf(l.x - c.x) - s.x / 2); var dy := maxf(0, absf(l.y - c.y) - s.y / 2); var dz := maxf(0, absf(l.z - c.z) - s.z / 2)
	return Vector3(dx, dy, dz).length()

# ---------- сетки (стены, потолок): плиты одним MultiMesh, настоящий меш появляется только при попадании ----------
static var _sb := {}
static func smoothBox(geo: Geo) -> Geo:
	if not _sb.has(geo): _sb[geo] = Toon.outlineFor(geo)
	return _sb[geo]

static func _q(x) -> Quaternion:
	if x is Quaternion: return x
	if x is Basis: return (x as Basis).get_rotation_quaternion()
	if x is Vector3: return T3.quat_euler(x)
	return Quaternion.IDENTITY

## o: {items: [{pos: Vector3, quat: Quaternion}], size: [w, h, d], mat, color, matName = "stone", hp, scene, outline = 0.03, tag = "grid"}
## Вместо size можно дать geo (Geo с цветом вершин, например модуль из Blender): размер берётся по его рамке,
## а сам меш центрируется (позиции плит сдвигаются так, чтобы картинка осталась на месте).
func addGrid(o: Dictionary) -> Dictionary:
	var items: Array = o.items
	var size: Vector3
	var geo: Geo
	var vc := false
	if o.get("geo") != null:
		geo = (o.geo as Geo).clone()
		var bb := geo.aabb()
		var cc := bb.get_center()
		if cc.length() > 1e-4:
			geo.translate(-cc.x, -cc.y, -cc.z)
			var moved := []
			for it in items:
				var q := _q(it.quat)
				moved.append({"pos": (it.pos as Vector3) + q * cc, "quat": q})
			items = moved
		size = bb.size
		vc = geo.col.size() == geo.pos.size()
	else:
		size = T3.v3(o.size)
		geo = Geo.box(size.x, size.y, size.z)
	var material = o.get("mat")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = geo.mesh()
	mm.instance_count = items.size()
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm; inst.material_override = material
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var half := size * 0.5
	var G := {"inst": inst, "mm": mm, "geo": geo, "material": material, "matName": o.get("matName") if o.get("matName") else "stone",
		"hp": o.get("hp"), "color": T3.col(o.get("color", 0xffffff)), "items": [], "size": [size.x, size.y, size.z],
		"outline": float(o.outline) if o.get("outline") != null else 0.03, "tag": o.get("tag") if o.get("tag") else "grid",
		"ol": null, "olmm": null, "gi": grids.size(), "onBreak": o.get("onBreak"), "onReset": o.get("onReset")}
	inst.name = "Grid_" + str(G.tag)
	for i in items.size():
		var it = items[i]
		var q := _q(it.quat)
		var p: Vector3 = it.pos
		mm.set_instance_transform(i, Transform3D(Basis(q), p))
		G.items.append({"i": i, "c": p, "q": q, "qi": q.inverse(), "half": half, "r": half.length(), "live": true, "g": G.gi})
	var scene: Node = o.scene if o.get("scene") != null else game.scene
	T3.add(scene, inst)
	if G.outline > 0:
		var olmm := MultiMesh.new()
		olmm.transform_format = MultiMesh.TRANSFORM_3D
		olmm.mesh = smoothBox(geo).mesh()
		olmm.instance_count = items.size()
		for i in items.size(): olmm.set_instance_transform(i, mm.get_instance_transform(i))
		var ol := MultiMeshInstance3D.new()
		ol.name = inst.name + "_outline"
		ol.multimesh = olmm; ol.material_override = Toon.outlineMat(G.outline)
		ol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		T3.add(scene, ol)
		G.ol = ol; G.olmm = olmm
	# данные для разрушения — одни на всю сетка
	var tmp := M3.new(geo, Toon.vcToon() if vc else BasicMat.new({"color": G.color}))
	G.data = prepGeo(tmp)
	tmp.free()
	grids.append(G)
	return G

## будит плиты, которых коснулось попадание: test(item) -> точка или null
## сетки скрытых комнат не проверяем: удар там невозможен, а элементов сотни (дома, деревья видов с утёса)
static func _gridOn(G: Dictionary) -> bool:
	return (G.inst as Node3D).is_visible_in_tree()

func wake(test: Callable) -> void:
	for G in grids:
		if not _gridOn(G): continue
		for it in G.items:
			if not it.live: continue
			if test.call(it) != null: materialize(it)

func _wake_seg(a: Vector3, b: Vector3, rad: float) -> void:
	for G in grids:
		if not _gridOn(G): continue
		for it in G.items:
			if not it.live: continue
			var q := _segP(a, b, it.c)
			if q.distance_to(it.c) < it.r + rad and boxDist(it, q) < rad + 0.02: materialize(it)

func _wake_sphere(p: Vector3, r: float) -> void:
	for G in grids:
		if not _gridOn(G): continue
		for it in G.items:
			if not it.live: continue
			if (it.c as Vector3).distance_to(p) < it.r + r and boxDist(it, p) < r: materialize(it)

func materialize(it: Dictionary) -> Dictionary:
	var G: Dictionary = grids[it.g]
	it.live = false
	var zx := Transform3D(Basis.from_scale(Vector3.ZERO), it.c)
	G.mm.set_instance_transform(it.i, zx)
	if G.olmm: G.olmm.set_instance_transform(it.i, zx)
	var mesh := M3.new(G.geo, G.material)
	if G.outline > 0:
		var o := M3.new(smoothBox(G.geo), Toon.outlineMat(G.outline))
		o.noRaycast = true; o.name = "outline"
		mesh.add_child(o)
	mesh.position = it.c; mesh.quaternion = it.q
	T3.add(game.scene, mesh)
	var B := add(mesh, {"mat": G.matName, "hp": G.hp, "data": G.data, "box": true, "grid": it, "onBreak": G.get("onBreak")})
	B.onReset = G.get("onReset")
	return B

# Удар оружием. Возвращает true, если что-то задели.
func weapon(a: Vector3, b: Vector3, vel: Vector3, speed: float, def, key, mult := 1.0) -> bool:
	var any := false
	var blunt := true if def.get("blunt") else false
	for h in alongSeg(a, b, 0.08):
		var B: Dictionary = h.B; var at: Vector3 = h.at
		if B.cd.get(key, 0.0) > 0: continue
		if not surface(B, at): continue
		B.cd[key] = 0.3
		any = true
		var ref = def.get("ref")
		var k := minf(1.6, maxf(0.5, speed / (float(ref) if ref else 6.0)))
		var dmg: float = def.dmg * k * mult
		var sp: Dictionary = surf
		var vdir := (vel if vel.length_squared() > 1e-8 else b - a).normalized()
		chips(B, sp.p, sp.n, 6 + k * 6)
		_sfx("impact", B.M.snd, minf(1, k * 0.7))
		if blunt:
			mark(B, sp, "crack", vdir, 0.25 + 0.15 * k)
			B.hp -= dmg
			if B.hp <= 0: shatter(B, sp.p, vdir, 2 + k * 2)
			else: nudge(B, vdir, 2.5 * k)
		else:
			var cutPow: float = dmg * B.M.cut
			if cutPow >= B.hp or cutPow >= B.maxHp * 0.5:
				# режем по плоскости клинка
				var n := (b - a).cross(vdir)
				if n.length_squared() < 1e-8: n = (b - a).cross(UP)
				slice(B, sp.p, n.normalized(), vdir, 1.2 + k)
			else:
				mark(B, sp, "slash", (b - a).normalized(), 0.35 + 0.15 * k)
				B.hp -= dmg
				if B.hp <= 0:
					var n := (b - a).cross(vdir)
					if n.length_squared() < 1e-8: n = Vector3(1, 0, 0)
					slice(B, sp.p, n.normalized(), vdir, 1.2 + k)
				else: nudge(B, vdir, 1.5 * k)
	return any

func _sfx(m: String, a, b) -> void:
	var s = game.get("sfx")
	if s != null and s.has_method(m): s.call(m, a, b)

# Взрыв / волна магии
func blast(center: Vector3, radius: float, dmg: float, o := {}) -> void:
	var src = o.get("src")
	if src != "roar" and src != "clap" and dmg >= 18 and center.y < 1.6: floorMark("scorch", center, minf(1.5, radius * 0.3 + dmg * 0.006))
	if o.get("crater"): floorMark("crack", center, o.crater)
	_wake_sphere(center, radius)
	var fo = o.get("falloff")
	var force = o.get("force")
	var om = o.get("objMult")
	var marks := 0   # следы гари — не больше трёх на взрыв: проекция на меш дорогая, а глаз всё равно видит пятно
	for B in list.duplicate():
		if not hittable(B): continue
		var c := worldCenter(B)
		var d: float = boxGap(B, center) if B.box != null else c.distance_to(center) - B.r * 0.7
		if d > radius: continue
		var k := 1.0 if (fo is bool and fo == false) else 1.0 - 0.5 * maxf(0, d) / radius
		var dir := c - center
		if dir.length_squared() < 1e-4: dir = Vector3(0, 1, 0)
		dir = dir.normalized()
		B.hp -= dmg * k * (float(om) if om != null else 1.2)
		if B.hp <= 0: shatter(B, c - dir * (B.r * 0.6), dir, 3 + dmg * 0.05 + (float(force) if force else 0.0) * 0.3)
		else:
			# след — только на уцелевшем (на разлетающемся он пропадёт вместе с ним)
			if src != "roar" and dmg >= 12 and marks < 3 and surface(B, c - dir * (B.r * 2), -dir):
				mark(B, surf, "scorch", dir, minf(1.1, 0.3 + dmg * 0.008)); marks += 1
			dir.y = maxf(dir.y, 0.3)
			nudge(B, dir.normalized(), (float(force) if force else 3.0) * k)

# Луч / лазер: постоянный урон по отрезку
func beam(a: Vector3, b: Vector3, dmg: float, kind := "beam") -> void:
	for h in alongSeg(a, b, 0.35 if kind == "beam" else 0.06):
		var B: Dictionary = h.B; var at: Vector3 = h.at
		B.hp -= dmg
		B.burn -= 1
		if B.burn <= 0 and surface(B, at):
			B.burn = 2.0 if kind == "beam" else 4.0
			mark(B, surf, "scorch", (b - a).normalized(), 0.5 if kind == "beam" else 0.18)
			chips(B, surf.p, surf.n, 4, PURPLE)
		if B.hp <= 0:
			var dir := (b - a).normalized()
			if kind == "laser":
				var n := dir.cross(UP)
				if n.length_squared() < 1e-6: n = Vector3(1, 0, 0)
				slice(B, at, n.normalized(), dir, 1.5)
			else: shatter(B, at, dir, 5)
	# прожжённый пол
	if a.y > 0.05 and b.y < 0.1 and randf() < 0.35:
		var t := a.y / maxf(1e-4, a.y - b.y)
		floorMark("scorch", a.lerp(b, minf(1, t)), 0.9 if kind == "beam" else 0.25)

# Снаряд игрока задел объект. s — снаряд (Dictionary или объект): explode, vel, dmg, cutter
func projectile(B, s, pos: Vector3) -> void:
	if s.get("explode"): return # взрыв сам ударит через blast
	var sv = s.get("vel")
	var dir: Vector3 = sv.normalized() if sv is Vector3 else Vector3(0, 0, 1)
	if not surface(B, pos - dir * 0.5, dir): return
	var sp: Dictionary = surf
	chips(B, sp.p, sp.n, 8, PURPLE)
	_sfx("impact", B.M.snd, 0.6)
	var sd = s.get("dmg")
	B.hp -= (float(sd) if sd else 10.0) * 1.3
	if s.get("cutter"):
		var n := dir.cross(UP)
		if n.length_squared() < 1e-6: n = Vector3(1, 0, 0)
		if B.hp <= 0 or (float(sd) if sd else 0.0) * B.M.cut > B.maxHp * 0.4:
			slice(B, sp.p, n.normalized(), dir, 2); return
		mark(B, sp, "slash", n.cross(sp.n).normalized(), 0.45)
	else: mark(B, sp, "scorch", dir, 0.3)
	if B.hp <= 0: shatter(B, sp.p, dir, 3)
	else: nudge(B, dir, 2)

# Брошенный предмет / тело врезался
func impact(B, at: Vector3, vel: Vector3, mass: float) -> void:
	var sp := vel.length()
	if sp < 4: return
	var dir := vel.normalized()
	var dmg := sp * mass * 2.2
	if surface(B, at - dir * 0.5, dir):
		mark(B, surf, "crack", dir, 0.3); chips(B, surf.p, surf.n, 6)
	_sfx("impact", B.M.snd, minf(1, sp / 12))
	B.hp -= dmg
	if B.hp <= 0: shatter(B, at, dir, sp * 0.4)
	else: nudge(B, dir, sp * 0.4 * minf(1, mass / 3))

# ---------- поверхность и следы ----------
## Находит точку на поверхности объекта у точки p (луч к центру). Результат в surf: {p, n (мировые), lp, ln (локальные)}.
func surface(B, p: Vector3, dir = null) -> bool:
	var c := worldCenter(B)
	var d: Vector3 = dir if dir != null else c - p
	if d.length_squared() < 1e-6: d = Vector3(0, -1, 0)
	d = d.normalized()
	var from: Vector3 = p if dir != null else c - d * (B.r + 0.4)
	if dir == null: # целимся в точку контакта сбоку, а не строго в центр
		var side := p - c
		if side.length() > 1e-3:
			side = side.normalized()
			from = c + side * (B.r + 0.4); d = -side
	var xf := T3.world_xf(B.mesh)
	var hits := T3.raycast(from, d, [B.mesh], false, B.r * 2 + 1)
	if hits.is_empty():
		surf = {"p": p, "n": -d, "lp": xf.affine_inverse() * p, "ln": null}
		return true
	var hit: Dictionary = hits[0]
	surf = {"p": hit.point, "lp": xf.affine_inverse() * hit.point, "ln": hit.normal, "n": (xf.basis * hit.normal).normalized()}
	return true

# След проецируется на поверхность (декаль) и хранится в локальных координатах меша
func mark(B, sp, kind: String, dirW: Vector3, size: float) -> void:
	if sp == null: return
	var m: Node3D = B.mesh
	var n: Vector3 = (sp.n as Vector3).normalized()
	var x := dirW - n * dirW.dot(n)
	if x.length_squared() < 1e-6: x = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5)
	x = (x - n * x.dot(n)).normalized()
	var y := n.cross(x)
	var s := minf(size, B.r * 1.3)
	var sz := Vector3(s * 1.7, s * 0.3, minf(0.35, s)) if kind == "slash" else Vector3(s, s, minf(0.35, s * 0.8))
	if x.length_squared() < 0.5 or sz.x <= 0 or sz.y <= 0 or sz.z <= 0: return
	var src = m.get("geometry")
	if not (src is Geo) or src.pos.is_empty(): return
	var mw := T3.world_xf(m)
	var tris: int = (src.idx.size() if not src.idx.is_empty() else src.pos.size()) / 3
	if not threaded or tris < MARK_SYNC_TRIS:   # мелкая вещь — сразу
		var geo := decalGeo(src, mw, sp.p, Basis(x, y, n), sz)
		if geo.pos.size() < 3: return
		geo.apply(mw.affine_inverse())
		attachMark(B, m, geo, kind)
		return
	# плотная модель (трон, статуя): обрезка граней по коробке следа — в потоке, след появится кадром позже
	var job := {"g": src, "mw": mw, "p": sp.p, "o": Basis(x, y, n), "sz": sz, "out": null}
	markJobs.append([WorkerThreadPool.add_task(_markWork.bind(job), false, "decal"), job, B, m, kind, _markGen])

const MARK_SYNC_TRIS := 300
var markJobs := []   # [[task_id, job, B, mesh, kind, gen]]
var _markGen := 0    # reset() поднимает: следы, посчитанные до новой игры, не приклеиваются

static func _markWork(job: Dictionary) -> void:
	var geo := decalGeo(job.g, job.mw, job.p, job.o, job.sz)
	if geo.pos.size() < 3: return
	geo.apply((job.mw as Transform3D).affine_inverse())
	job.out = geo

func _pumpMarks(all := false) -> void:
	var i := 0
	while i < markJobs.size():
		var MJ: Array = markJobs[i]
		if not all and not WorkerThreadPool.is_task_completed(MJ[0]):
			i += 1; continue
		WorkerThreadPool.wait_for_task_completion(MJ[0])
		markJobs.remove_at(i)
		var geo = MJ[1].out
		var m = MJ[3]
		if geo == null or MJ[5] != _markGen or not is_instance_valid(m) or not m.is_inside_tree() or not m.visible: continue
		if MJ[2] != null and (MJ[2].get("broken", false) or MJ[2].get("pending", false)): continue
		attachMark(MJ[2], m, geo, MJ[4])

func attachMark(B, parent: Node3D, geo: Geo, kind: String) -> M3:
	var c := geo.aabb().get_center()
	geo.translate(-c.x, -c.y, -c.z)
	var mk := M3.new(geo, MARK[kind])
	mk.noRaycast = true; mk.position = c; mk.renderOrder = 3; mk.userData.kind = kind
	mk.name = "mark_" + kind
	parent.add_child(mk)
	if B != null: B.marks.append(mk)
	markCount += 1
	if B != null and B.marks.size() > MARKS_PER:
		var o = B.marks.pop_front()
		if is_instance_valid(o):
			if o.get_parent(): o.get_parent().remove_child(o)
			o.queue_free()
		markCount -= 1
	return mk

func floorMark(kind: String, p: Vector3, r: float) -> void:
	var F: Dictionary = floor[kind]
	var i: int = F.next
	F.next = (F.next + 1) % 80; F.count = maxi(F.count, i + 1)
	var b := Basis(UP, randf() * 6.3) * Basis.from_scale(Vector3(r * 2, 1, r * 2))
	var fy := Arena.floorY(p.x, p.z) # помост, ковёр
	F.mm.set_instance_transform(i, Transform3D(b, Vector3(p.x, fy + 0.012 + i * 0.00002 + (0.002 if kind == "crack" else 0.0), p.z)))
	F.mm.visible_instance_count = F.count

func chips(B, p: Vector3, n: Vector3, count: float, color = null) -> void:
	var P = game.fx.particles
	var i := 0
	while i < count:
		var v := n * (2 + randf() * 3) + Vector3(randf() - 0.5, randf() * 0.8, randf() - 0.5) * 3
		P.spawn(p, v, color if color != null else (B.M.chip if randf() < 0.6 else B.M.inner), 0.05 + randf() * 0.05, 0.5 + randf() * 0.4, {"grav": 9})
		i += 1

func nudge(B, dir: Vector3, s: float) -> void:
	var d = B.debris
	if d == null or d.held: return
	var k := s / maxf(0.6, d.mass)
	d.vel += dir * k + Vector3(0, k * 0.4, 0)
	d.ang += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * (k * 3)

# ---------- разрушение ----------
# ---------- разрез и раскол: тяжёлая часть — в фоновом потоке ----------
## Резка треугольников, нормали, контуры и массивы мешей считаются в WorkerThreadPool.
## Главный поток только расставляет готовые куски: не дольше SPAWN_BUDGET_MS за кадр (одно задание — всегда),
## остальное ждёт следующего кадра, чтобы удар по толпе вещей не давал фриза в шлеме.
## Пока задание считается, объект на месте и неуязвим (B.pending); исчезает в том же кадре, где появляются куски.
const SPAWN_BUDGET_MS := 2.0
var jobs := []          # [[task_id, job, meta]] — job читает только поток, meta — только главный поток
var ready := []         # [[job, meta]] — посчитано, ждёт своей очереди появиться
var _cancel := {}       # task_id -> true: новая игра началась, пока задание считалось
var _pendingPieces := 0
var pumpPeakMs := 0.0   # самый долгий кадр выпуска кусков (для замеров)
var threaded := true    # false — считать в главном потоке (для сравнения в тестах)

func slice(B, atW: Vector3, nW: Vector3, dirW: Vector3, power: float) -> void:
	if B.get("pending", false): return
	var m: Node3D = B.mesh
	var xf := T3.world_xf(m)
	var nL := (xf.basis.get_rotation_quaternion().inverse() * nW).normalized()
	var pL := xf.affine_inverse() * atW
	if game.fx.has_method("text"): game.fx.text(atW + Vector3(0, 0.3, 0), "Разрез!", {"color": "#ffd0ff", "size": 0.16, "life": 0.6})
	_startJob(B, {"kind": "slice", "n": nL, "c": nL.dot(pL), "count": 2}, atW, dirW, power, nW)

func shatter(B, atW: Vector3, dirW: Vector3, power: float) -> void:
	if B.get("pending", false): return
	var m: Node3D = B.mesh
	var impL := T3.world_xf(m).affine_inverse() * atW
	var big: bool = B.vol > 1
	# кусков больше от сильного удара и у крупных вещей; под нагрузкой — меньше
	var n := mini(12 if big else 8, maxi(3, roundi(3 + _cbrt(B.vol / 0.02) * 1.5 + power * 0.3)))
	var busy := shards + _pendingPieces
	if busy > MAX_SHARDS: n = mini(n, 3)
	if busy > MAX_SHARDS * 1.6 and not B.original:
		chips(B, atW, -dirW, 10, B.M.chip); destroy(B, atW); return
	_startJob(B, {"kind": "shatter", "count": n, "impL": impL, "seed": randi()}, atW, dirW, power, null)

func _startJob(B, op: Dictionary, atW: Vector3, dirW: Vector3, power: float, sliceN) -> void:
	B["pending"] = true
	var marks := []
	for mk in B.marks:
		if is_instance_valid(mk) and mk.geometry:
			var mg: Geo = mk.geometry
			marks.append({"pos": mg.pos, "uv": mg.uv, "off": mk.position, "kind": mk.userData.get("kind", "slash")})
	var job := {"in": {"pos": B.pos, "col": B.col, "planes": B.planes.duplicate(true), "cap": T3.col(B.M.inner), "marks": marks,
		"outline": shards + _pendingPieces < MAX_SHARDS * 0.6, "op": op}, "out": null}
	var meta := {"B": B, "atW": atW, "dirW": dirW, "power": power, "sliceN": sliceN, "n": int(op.count)}
	_pendingPieces += meta.n
	if not threaded:
		_work(job); ready.append([job, meta]); return
	var tid := WorkerThreadPool.add_task(_work.bind(job), false, "destruct")
	jobs.append([tid, job, meta])

## В потоке: только свои данные, никаких узлов сцены.
static func _work(job: Dictionary) -> void:
	var I: Dictionary = job.in
	var op: Dictionary = I.op
	var pieces := []
	if op.kind == "slice":
		var r := splitTris(I.pos, I.col, op.n, op.c, I.cap)
		if r[0] == null or r[1] == null:
			job.out = {"fallback": true}; return
		r[0].planes = I.planes + [{"n": op.n, "c": op.c, "s": 1}]
		r[1].planes = I.planes + [{"n": op.n, "c": op.c, "s": -1}]
		pieces = [r[0], r[1]]
	else:
		var rng := RandomNumberGenerator.new(); rng.seed = op.seed
		pieces = [{"pos": I.pos, "col": I.col, "planes": I.planes}]
		var nmax: int = op.count
		var guard := 0
		while pieces.size() < nmax and guard < nmax * 4:
			guard += 1
			for P in pieces:
				if not P.has("vol"): P.vol = volOf(bbox(P.pos))
			pieces.sort_custom(func(x, y): return x.vol > y.vol)
			var P0: Dictionary = pieces[0]
			var bb := bbox(P0.pos)
			var size := _vmax(bb.s)
			var pt: Vector3 = (bb.c as Vector3).lerp(op.impL, 0.35) + Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5) * (size * 0.35)
			# у высоких объектов режем чаще поперёк
			var nL := Vector3(rng.randf() - 0.5, (rng.randf() - 0.5) * (3.0 if bb.s.y > size * 0.9 else 1.0), rng.randf() - 0.5).normalized()
			var c := nL.dot(pt)
			var r := splitTris(P0.pos, P0.col, nL, c, I.cap)
			if r[0] == null or r[1] == null: continue
			r[0].planes = P0.planes + [{"n": nL, "c": c, "s": 1}]; r[1].planes = P0.planes + [{"n": nL, "c": c, "s": -1}]
			pieces.remove_at(0); pieces.insert(0, r[1]); pieces.insert(0, r[0])
		if pieces.size() < 2:
			job.out = {"destroy": true}; return
	var out := []
	var nb: int = I.planes.size()
	for P in pieces: out.append(_prepPiece(P, I, nb))
	job.out = {"pieces": out}

## Кусок: локальные вершины вокруг центра, нормали, массивы меша и контура, рамка, следы на нём.
static func _prepPiece(P: Dictionary, I: Dictionary, nb: int) -> Dictionary:
	var bb := bbox(P.pos)
	var vol := volOf(bb)
	var lc: Vector3 = bb.c
	var src: PackedVector3Array = P.pos
	var n := src.size()
	var pos := PackedVector3Array(); pos.resize(n)
	var r2 := 0.0
	for i in n:
		var q := src[i] - lc
		pos[i] = q
		r2 = maxf(r2, q.length_squared())
	var geo := Geo.new(); geo.pos = pos; geo.col = P.col
	geo.compute_normals()
	var pl := []
	for q in P.planes: pl.append({"n": q.n, "c": q.c - (q.n as Vector3).dot(lc), "s": q.s})
	var res := {"pos": pos, "col": P.col, "nrm": geo.nrm, "arr": _arrays(geo), "ol": null, "vol": vol, "lc": lc, "r": sqrt(r2),
		"bb": {"mn": bb.mn - lc, "mx": bb.mx - lc, "c": Vector3.ZERO, "s": bb.s}, "planes": P.planes, "plLocal": pl, "marks": []}
	if I.outline and vol > 0.004: res.ol = _arrays(Toon.outlineFor(geo))
	# следы режутся вместе с объектом и остаются на своих кусках
	for mk in I.marks:
		var mp: PackedVector3Array = mk.pos; var muv: PackedVector2Array = mk.uv
		var has_uv := muv.size() == mp.size()
		var cpos := PackedVector3Array(); var ccol := PackedColorArray()
		for i in mp.size():
			cpos.append(mp[i] + mk.off)
			ccol.append(Color(muv[i].x, muv[i].y, 0) if has_uv else Color(0, 0, 0))
		var cur = {"pos": cpos, "col": ccol}
		for qi in range(nb, P.planes.size()):
			var q: Dictionary = P.planes[qi]
			var rr := splitTris(cur.pos, cur.col, q.n, q.c, null, true)
			cur = rr[0] if q.s > 0 else rr[1]
			if cur == null: break
		if cur == null: continue
		var cp: PackedVector3Array = cur.pos; var cc: PackedColorArray = cur.col
		var g2 := Geo.new(); g2.pos.resize(cp.size()); g2.uv.resize(cp.size())
		for i in cp.size():
			g2.pos[i] = cp[i] - lc; g2.uv[i] = Vector2(cc[i].r, cc[i].g)
		res.marks.append({"geo": g2, "kind": mk.kind})
	return res

## Массивы для ArrayMesh (обход Godot), как Geo._fill — но без создания ресурса (можно в потоке)
static func _arrays(g: Geo) -> Array:
	var n := g.pos.size()
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = g.pos
	if g.nrm.size() == n: arr[Mesh.ARRAY_NORMAL] = g.nrm
	if g.col.size() == n: arr[Mesh.ARRAY_COLOR] = g.col
	var ix := PackedInt32Array()
	if g.idx.is_empty():
		ix.resize(n - n % 3)
		for i in range(0, n - n % 3, 3):
			ix[i] = i; ix[i + 1] = i + 2; ix[i + 2] = i + 1
	else:
		ix.resize(g.idx.size())
		for i in range(0, g.idx.size() - 2, 3):
			ix[i] = g.idx[i]; ix[i + 1] = g.idx[i + 2]; ix[i + 2] = g.idx[i + 1]
	arr[Mesh.ARRAY_INDEX] = ix
	return arr

static func _meshGeo(pos: PackedVector3Array, col: PackedColorArray, nrm: PackedVector3Array, arr: Array) -> Geo:
	var g := Geo.new(); g.pos = pos; g.col = col; g.nrm = nrm
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	g._mesh = am
	return g

## Главный поток: забрать посчитанные задания и выпустить куски в пределах бюджета кадра
func _pumpJobs() -> void:
	var i := 0
	while i < jobs.size():
		var tid: int = jobs[i][0]
		if not WorkerThreadPool.is_task_completed(tid):
			i += 1; continue
		WorkerThreadPool.wait_for_task_completion(tid)
		var J = jobs[i]
		jobs.remove_at(i)
		if _cancel.has(tid):
			_cancel.erase(tid); continue
		ready.append([J[1], J[2]])
	var t0 := Time.get_ticks_usec()
	while not ready.is_empty():
		var R = ready.pop_front()
		_finishJob(R[0], R[1])
		if Time.get_ticks_usec() - t0 > SPAWN_BUDGET_MS * 1000.0: break

## Сразу дождаться и выпустить все задания (тесты, смена сцены)
func flushJobs() -> void:
	_pumpMarks(true)
	for J in jobs: WorkerThreadPool.wait_for_task_completion(J[0])
	for J in jobs:
		if _cancel.has(J[0]): _cancel.erase(J[0])
		else: ready.append([J[1], J[2]])
	jobs.clear()
	while not ready.is_empty():
		var R = ready.pop_front()
		_finishJob(R[0], R[1])

func _finishJob(job: Dictionary, meta: Dictionary) -> int:
	_pendingPieces = maxi(0, _pendingPieces - int(meta.n))
	var B: Dictionary = meta.B
	B.erase("pending")
	var out = job.out
	if out == null or B.broken: return 0
	var m = B.mesh
	if not is_instance_valid(m) or not m.visible or not m.is_inside_tree(): return 0
	if B.get("debris") != null and B.debris.dead: return 0
	if out.get("fallback", false):
		shatter(B, meta.atW, meta.dirW, meta.power); return 0
	if out.get("destroy", false):
		destroy(B, meta.atW); return 0
	burst(B, out.pieces, meta.atW, meta.dirW, meta.power, meta.sliceN)
	return out.pieces.size()

# превращаем готовые куски в обломки
func burst(B, pieces: Array, atW: Vector3, dirW: Vector3, power: float, sliceN) -> void:
	var g = game
	var m: Node3D = B.mesh
	var mxf := T3.world_xf(m)
	var wq := mxf.basis.get_rotation_quaternion()
	destroy(B, atW)
	for P in pieces:
		var vol: float = P.vol
		var lc: Vector3 = P.lc
		var bb: Dictionary = P.bb
		var geo := _meshGeo(P.pos, P.col, P.nrm, P.arr)
		var mesh: M3
		if P.ol != null:
			var og := Geo.new()
			og._mesh = ArrayMesh.new(); og._mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, P.ol)
			mesh = Toon.partMesh(geo, og, shardMat(B.mat), minf(0.012, _cbrt(vol) * 0.05))
		else:
			mesh = M3.new(geo, shardMat(B.mat))
		mesh.position = mxf * lc
		mesh.quaternion = wq
		T3.add(g.scene, mesh)
		# скорость: от точки удара + вдоль удара; при разрезе половинки расходятся
		var away := mesh.position - atW
		if away.length_squared() < 1e-4: away = Vector3(0, 1, 0)
		away = away.normalized()
		var k := minf(1, 0.4 / _cbrt(vol + 1e-3) * 0.3 + 0.3)
		var v: Vector3
		if sliceN != null:
			v = dirW * (power * 0.5) + sliceN * ((1.0 if P.planes[-1].s > 0 else -1.0) * (1 + power * 0.4))
		else:
			v = away * ((1.5 + power * 0.8) * (0.6 + k)) + dirW * (power * 0.5)
		v.y += 0.6 if sliceN != null else 1 + randf() * 1.5
		var ext := _vmax(bb.s) / 2; var minExt := maxf(0.03, _vmin(bb.s) / 2)
		var mass := maxf(0.2, minf(8, vol * B.M.dens / 100))
		var life := INF if B.world and vol > 0.6 else 18 + randf() * 8
		var d = Gore.Debris.new(g.gore, mesh, {"kind": "shard", "radius": minf(0.6, ext), "mass": mass, "dmg": 6 + mass * 2, "life": life, "groundY": minExt, "vel": v, "label": ""})
		d.ang = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * (2.0 if sliceN != null else 4 + power)
		d.wallR = 17.0
		g.gore.add(d)
		shards += 1
		d.onRemove = func(): shards -= 1
		# кусок тоже можно рубить дальше
		var NB = null
		if vol > 0.0015 and B.depth < 4 and shards < MAX_SHARDS * 1.3:
			NB = add(mesh, {"mat": B.mat, "debris": d, "data": {"pos": P.pos, "col": P.col, "bb": bb, "r": P.r}, "vol": vol, "depth": B.depth + 1, "shard": true, "planes": P.plLocal, "hp": maxf(6, B.maxHp * pow(vol / B.vol, 0.66))})
		if NB != null:
			NB.immune = now + 0.4
			for mk in P.marks:
				if markCount > 260: break
				attachMark(NB, mesh, mk.geo, mk.kind)
	# чем больше объект — тем сильнее
	var big: bool = B.vol > 0.5
	g.fx.particles.burst(atW, 40 if big else 18, B.M.chip, 5.0 if big else 3.5, 0.12, 0.7, {"grav": 8})
	if B.M.get("glow", false): g.fx.particles.burst(atW, 24, PURPLE, 5, 0.12, 0.6, {"star": true})
	_sfx("smash", B.M.snd, minf(1, B.vol * 2 + 0.3))
	if big and g.has_method("shake"): g.shake(0.15)
	# старые обломки уходят
	if shards > MAX_SHARDS:
		var over := shards - MAX_SHARDS
		for d in g.gore.list:
			if over <= 0: break
			if d.kind == "shard" and not d.held and d.life != INF and d.life > 1:
				d.life = 0.8; over -= 1

# убрать исходный объект
func destroy(B, _atW = null) -> void:
	remove(B)
	for mk in B.marks:
		if is_instance_valid(mk):
			if mk.get_parent(): mk.get_parent().remove_child(mk)
			mk.queue_free()
		markCount -= 1
	B.marks.clear()
	if B.debris != null: game.gore.remove(B.debris)
	else:
		B.mesh.visible = false; B.broken = true; broken.append(B)
	if B.onBreak != null: Gore._call(B.onBreak, B)
	for F in B.falls: drop(F)

## Копия узла как three clone(): общая геометрия и материал, рекурсивно.
static func _clone(n: Node) -> Node:
	var c: Node
	if n is M3:
		var s: M3 = n
		c = M3.new(s.geometry, s.material)
		if s.geometry == null: c.mesh = s.mesh
		if s.material == null: c.material_override = s.material_override
		c.noRaycast = s.noRaycast; c.renderOrder = s.renderOrder; c.frustumCulled = s.frustumCulled; c.userData = s.userData.duplicate()
	elif n is G3:
		c = G3.new(); c.noRaycast = n.noRaycast; c.userData = n.userData.duplicate()
	else:
		return n.duplicate()
	c.name = n.name
	c.transform = n.transform; c.visible = n.visible
	for ch in n.get_children(): c.add_child(_clone(ch))
	return c

# статичный объект падает (например, капитель колонны без опоры)
func drop(F) -> void:
	var src: Node3D = F.mesh
	if not is_instance_valid(src) or not src.visible: return
	var B = null
	for x in list:
		if is_same(x.mesh, src): B = x; break
	if B == null: B = {"mesh": src, "stub": true}
	remove(B)
	var g = game
	var sxf := T3.world_xf(src)
	var mesh: Node3D = _clone(src)
	mesh.position = sxf.origin; mesh.quaternion = sxf.basis.get_rotation_quaternion()
	src.visible = false; broken.append(B)
	T3.add(g.scene, mesh)
	var gy = F.get("groundY")
	var d = Gore.Debris.new(g.gore, mesh, {"kind": "shard", "radius": 0.8, "mass": 8.0, "dmg": 30.0, "life": INF, "groundY": gy if gy != null else 0.2})
	d.ang = Vector3(randf() - 0.5, 0, randf() - 0.5) * 2; d.wallR = 17.0; d.thrown = true; d.vel = Vector3(0, -1, 0)
	g.gore.add(d); shards += 1
	d.onRemove = func(): shards -= 1
	add(mesh, {"mat": F.get("mat") if F.get("mat") else "stone", "debris": d, "shard": true})

func update(dt: float) -> void:
	now += dt
	if not markJobs.is_empty(): _pumpMarks()
	if not jobs.is_empty() or not ready.is_empty():
		var t0 := Time.get_ticks_usec()
		_pumpJobs()
		pumpPeakMs = maxf(pumpPeakMs, (Time.get_ticks_usec() - t0) / 1000.0)
	var i := list.size() - 1
	while i >= 0:
		if i >= list.size():
			i -= 1; continue
		var B: Dictionary = list[i]
		i -= 1
		var d = B.debris
		if d != null and d.dead:
			list.remove_at(i + 1); continue
		var cd: Dictionary = B.cd
		if not cd.is_empty():
			for k in cd.keys():
				var v: float = cd[k] - dt
				if v <= 0: cd.erase(k)
				else: cd[k] = v
		# брошенный обломок/предмет бьёт по другим объектам
		if d != null and d.thrown and not d.held and d.vel.length_squared() > 25:
			var c: Vector3 = d.center()
			for O in list:
				if is_same(O, B) or not alive(O) or O.cd.get("thr", 0.0) > 0: continue
				if worldCenter(O).distance_to(c) < O.r * 0.8 + d.radius:
					O.cd["thr"] = 0.4; B.cd["thr"] = 0.4
					impact(O, c, d.vel, d.mass)
					if alive(B): impact(B, c, d.vel * 0.6, d.mass)
					d.vel *= 0.5
					break

# при новой игре всё восстанавливается
func reset() -> void:
	_markGen += 1
	for J in jobs:
		_cancel[J[0]] = true
		J[2].B.erase("pending")
	for R in ready: R[1].B.erase("pending")
	ready.clear()
	_pendingPieces = 0
	for B in broken:
		if is_instance_valid(B.mesh): B.mesh.visible = true
		if B.get("stub", false): continue
		B.hp = B.maxHp; B.broken = false
		if _idx(list, B) < 0: list.append(B)
	broken = []
	var keep := []
	for B in list:
		if not (B.debris != null and B.debris.dead): keep.append(B)
	list = keep
	for B in list:
		for mk in B.marks:
			if is_instance_valid(mk):
				if mk.get_parent(): mk.get_parent().remove_child(mk)
				mk.queue_free()
		B.marks.clear(); B.hp = B.maxHp
		if B.onReset != null: Gore._call(B.onReset, B)
	markCount = 0
	for k in floor:
		floor[k].count = 0; floor[k].next = 0; floor[k].mm.visible_instance_count = 0

# расстояние от точки до плиты сетки
static func boxDist(it: Dictionary, p: Vector3) -> float:
	var l: Vector3 = (it.qi as Quaternion) * (p - it.c)
	var h: Vector3 = it.half
	return Vector3(maxf(0, absf(l.x) - h.x), maxf(0, absf(l.y) - h.y), maxf(0, absf(l.z) - h.z)).length()
