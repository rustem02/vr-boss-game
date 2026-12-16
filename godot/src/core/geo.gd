## Аналог THREE.BufferGeometry: вершины в соглашениях three.js (обход против часовой, UV снизу вверх).
## В меш Godot превращается через mesh(): порядок обхода и V-координата переворачиваются автоматически.
class_name Geo
extends RefCounted

var pos := PackedVector3Array()
var nrm := PackedVector3Array()
var uv := PackedVector2Array()
var col := PackedColorArray()     # цвета вершин (линейные), пусто = нет
var custom0 := PackedFloat32Array() # 4 float на вершину (ARRAY_CUSTOM0), пусто = нет
var idx := PackedInt32Array()     # пусто = без индексов
var userData := {}
var _mesh: ArrayMesh = null
var _smooth: Geo = null
var _aabb_cache = null
var _tri: TriangleMesh = null          # дерево треугольников для луча (C++ BVH), строится при первом попадании
var _faces := PackedVector3Array()     # те же треугольники подряд — нормаль грани по face_index
var _meshOk := false                   # _mesh собран из текущих массивов (после apply() — уже нет)
var _triFlip := false                  # грани взяты из меша: там обход обратный (_fill меняет местами 2-ю и 3-ю вершины)

func count() -> int: return pos.size()

# ---------------- генераторы (порт THREE.*Geometry) ----------------
static func box(w := 1.0, h := 1.0, d := 1.0, ws := 1, hs := 1, ds := 1) -> Geo:
	var g := Geo.new()
	g._box_plane(2, 1, 0, -1, -1, d, h, w, ds, hs)
	g._box_plane(2, 1, 0, 1, -1, d, h, -w, ds, hs)
	g._box_plane(0, 2, 1, 1, 1, w, d, h, ws, ds)
	g._box_plane(0, 2, 1, 1, -1, w, d, -h, ws, ds)
	g._box_plane(0, 1, 2, 1, -1, w, h, d, ws, hs)
	g._box_plane(0, 1, 2, -1, -1, w, h, -d, ws, hs)
	return g

func _box_plane(u: int, v: int, w: int, udir: float, vdir: float, width: float, height: float, depth: float, gx: int, gy: int) -> void:
	var sw := width / gx; var sh := height / gy
	var wh := width / 2.0; var hh := height / 2.0; var dh := depth / 2.0
	var gx1 := gx + 1; var gy1 := gy + 1
	var start := pos.size()
	for iy in gy1:
		var y := iy * sh - hh
		for ix in gx1:
			var x := ix * sw - wh
			var p := Vector3(); p[u] = x * udir; p[v] = y * vdir; p[w] = dh
			var n := Vector3(); n[w] = 1.0 if depth > 0 else -1.0
			pos.append(p); nrm.append(n); uv.append(Vector2(float(ix) / gx, 1.0 - float(iy) / gy))
	for iy in gy:
		for ix in gx:
			var a := start + ix + gx1 * iy
			var b := start + ix + gx1 * (iy + 1)
			var c := start + (ix + 1) + gx1 * (iy + 1)
			var d := start + (ix + 1) + gx1 * iy
			idx.append_array([a, b, d, b, c, d])

static func sphere(r := 1.0, ws := 32, hs := 16, phi_start := 0.0, phi_len := TAU, theta_start := 0.0, theta_len := PI) -> Geo:
	var g := Geo.new()
	ws = maxi(3, ws); hs = maxi(2, hs)
	var theta_end := minf(theta_start + theta_len, PI)
	var grid := []
	var index := 0
	for iy in hs + 1:
		var row := []
		var v := float(iy) / hs
		var u_off := 0.0
		if iy == 0 and theta_start == 0: u_off = 0.5 / ws
		elif iy == hs and theta_end == PI: u_off = -0.5 / ws
		for ix in ws + 1:
			var u := float(ix) / ws
			var p := Vector3(-r * cos(phi_start + u * phi_len) * sin(theta_start + v * theta_len),
				r * cos(theta_start + v * theta_len),
				r * sin(phi_start + u * phi_len) * sin(theta_start + v * theta_len))
			g.pos.append(p); g.nrm.append(p.normalized() if p.length_squared() > 0 else Vector3.UP)
			g.uv.append(Vector2(u + u_off, 1.0 - v))
			row.append(index); index += 1
		grid.append(row)
	for iy in hs:
		for ix in ws:
			var a: int = grid[iy][ix + 1]; var b: int = grid[iy][ix]
			var c: int = grid[iy + 1][ix]; var d: int = grid[iy + 1][ix + 1]
			if iy != 0 or theta_start > 0: g.idx.append_array([a, b, d])
			if iy != hs - 1 or theta_end < PI: g.idx.append_array([b, c, d])
	return g

static func cylinder(rt := 1.0, rb := 1.0, h := 1.0, rs := 32, hs := 1, open := false, theta_start := 0.0, theta_len := TAU) -> Geo:
	var g := Geo.new()
	var hh := h / 2.0
	var slope := (rb - rt) / h
	var grid := []
	var index := 0
	for y in hs + 1:
		var row := []
		var v := float(y) / hs
		var radius := v * (rb - rt) + rt
		for x in rs + 1:
			var u := float(x) / rs
			var th := u * theta_len + theta_start
			var st := sin(th); var ct := cos(th)
			g.pos.append(Vector3(radius * st, -v * h + hh, radius * ct))
			g.nrm.append(Vector3(st, slope, ct).normalized())
			g.uv.append(Vector2(u, 1.0 - v))
			row.append(index); index += 1
		grid.append(row)
	for x in rs:
		for y in hs:
			var a: int = grid[y][x]; var b: int = grid[y + 1][x]
			var c: int = grid[y + 1][x + 1]; var d: int = grid[y][x + 1]
			g.idx.append_array([a, b, d, b, c, d])
	if not open:
		if rt > 0: g._cyl_cap(true, rt, hh, rs, theta_start, theta_len)
		if rb > 0: g._cyl_cap(false, rb, hh, rs, theta_start, theta_len)
	return g

func _cyl_cap(top: bool, radius: float, hh: float, rs: int, theta_start: float, theta_len: float) -> void:
	var sgn := 1.0 if top else -1.0
	var cstart := pos.size()
	for x in range(1, rs + 1):
		pos.append(Vector3(0, hh * sgn, 0)); nrm.append(Vector3(0, sgn, 0)); uv.append(Vector2(0.5, 0.5))
	var cend := pos.size()
	for x in rs + 1:
		var u := float(x) / rs
		var th := u * theta_len + theta_start
		var ct := cos(th); var st := sin(th)
		pos.append(Vector3(radius * st, hh * sgn, radius * ct)); nrm.append(Vector3(0, sgn, 0))
		uv.append(Vector2(ct * 0.5 + 0.5, st * 0.5 * sgn + 0.5))
	for x in rs:
		var c := cstart + x; var i := cend + x
		if top: idx.append_array([i, i + 1, c])
		else: idx.append_array([i + 1, i, c])

static func cone(r := 1.0, h := 1.0, rs := 32, hs := 1, open := false, theta_start := 0.0, theta_len := TAU) -> Geo:
	return cylinder(0.0, r, h, rs, hs, open, theta_start, theta_len)

static func plane(w := 1.0, h := 1.0, ws := 1, hs := 1) -> Geo:
	var g := Geo.new()
	var sw := w / ws; var sh := h / hs
	for iy in hs + 1:
		var y := iy * sh - h / 2.0
		for ix in ws + 1:
			var x := ix * sw - w / 2.0
			g.pos.append(Vector3(x, -y, 0)); g.nrm.append(Vector3(0, 0, 1))
			g.uv.append(Vector2(float(ix) / ws, 1.0 - float(iy) / hs))
	var gx1 := ws + 1
	for iy in hs:
		for ix in ws:
			var a := ix + gx1 * iy; var b := ix + gx1 * (iy + 1)
			var c := ix + 1 + gx1 * (iy + 1); var d := ix + 1 + gx1 * iy
			g.idx.append_array([a, b, d, b, c, d])
	return g

static func circle(r := 1.0, seg := 32, theta_start := 0.0, theta_len := TAU) -> Geo:
	var g := Geo.new()
	seg = maxi(3, seg)
	g.pos.append(Vector3.ZERO); g.nrm.append(Vector3(0, 0, 1)); g.uv.append(Vector2(0.5, 0.5))
	for s in seg + 1:
		var a := theta_start + float(s) / seg * theta_len
		var p := Vector3(r * cos(a), r * sin(a), 0)
		g.pos.append(p); g.nrm.append(Vector3(0, 0, 1)); g.uv.append(Vector2((p.x / r + 1) / 2, (p.y / r + 1) / 2))
	for i in range(1, seg + 1): g.idx.append_array([i, i + 1, 0])
	return g

static func ring(ri := 0.5, ro := 1.0, tseg := 32, pseg := 1, theta_start := 0.0, theta_len := TAU) -> Geo:
	var g := Geo.new()
	tseg = maxi(3, tseg); pseg = maxi(1, pseg)
	var radius := ri; var step := (ro - ri) / pseg
	for j in pseg + 1:
		for i in tseg + 1:
			var a := theta_start + float(i) / tseg * theta_len
			var p := Vector3(radius * cos(a), radius * sin(a), 0)
			g.pos.append(p); g.nrm.append(Vector3(0, 0, 1)); g.uv.append(Vector2((p.x / ro + 1) / 2, (p.y / ro + 1) / 2))
		radius += step
	for j in pseg:
		var lvl := j * (tseg + 1)
		for i in tseg:
			var s := i + lvl
			var a := s; var b := s + tseg + 1; var c := s + tseg + 2; var d := s + 1
			g.idx.append_array([a, b, d, b, c, d])
	return g

static func torus(radius := 1.0, tube := 0.4, rseg := 12, tseg := 48, arc := TAU) -> Geo:
	var g := Geo.new()
	for j in rseg + 1:
		for i in tseg + 1:
			var u := float(i) / tseg * arc
			var v := float(j) / rseg * TAU
			var p := Vector3((radius + tube * cos(v)) * cos(u), (radius + tube * cos(v)) * sin(u), tube * sin(v))
			var c := Vector3(radius * cos(u), radius * sin(u), 0)
			g.pos.append(p); g.nrm.append((p - c).normalized()); g.uv.append(Vector2(float(i) / tseg, float(j) / rseg))
	for j in range(1, rseg + 1):
		for i in range(1, tseg + 1):
			var a := (tseg + 1) * j + i - 1
			var b := (tseg + 1) * (j - 1) + i - 1
			var c := (tseg + 1) * (j - 1) + i
			var d := (tseg + 1) * j + i
			g.idx.append_array([a, b, d, b, c, d])
	return g

static func _polyhedron(verts: Array, inds: Array, radius: float, detail: int) -> Geo:
	var g := Geo.new()
	var cols := detail + 1
	for f in range(0, inds.size(), 3):
		var a: Vector3 = verts[inds[f]]; var b: Vector3 = verts[inds[f + 1]]; var c: Vector3 = verts[inds[f + 2]]
		var vv := []
		for i in cols + 1:
			var aj := a.lerp(c, float(i) / cols); var bj := b.lerp(c, float(i) / cols)
			var rows := cols - i
			var row := []
			for j in rows + 1:
				if j == 0 and i == cols: row.append(aj)
				else: row.append(aj.lerp(bj, float(j) / rows))
			vv.append(row)
		for i in cols:
			for j in 2 * (cols - i) - 1:
				var k := j / 2
				if j % 2 == 0:
					g.pos.append(vv[i][k + 1]); g.pos.append(vv[i + 1][k]); g.pos.append(vv[i][k])
				else:
					g.pos.append(vv[i][k + 1]); g.pos.append(vv[i + 1][k + 1]); g.pos.append(vv[i + 1][k])
	for i in g.pos.size():
		g.pos[i] = g.pos[i].normalized() * radius
		var p: Vector3 = g.pos[i]
		var u := atan2(p.z, -p.x) / TAU + 0.5
		var v := atan2(-p.y, sqrt(p.x * p.x + p.z * p.z)) / PI + 0.5
		g.uv.append(Vector2(u, v))
	if detail == 0: g.compute_normals()
	else:
		for p in g.pos: g.nrm.append(p.normalized())
	return g

static func octa(r := 1.0, detail := 0) -> Geo:
	var v := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]
	return _polyhedron(v, [0, 2, 4, 0, 4, 3, 0, 3, 5, 0, 5, 2, 1, 2, 5, 1, 5, 3, 1, 3, 4, 1, 4, 2], r, detail)

static func icosa(r := 1.0, detail := 0) -> Geo:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var f := [-1, t, 0, 1, t, 0, -1, -t, 0, 1, -t, 0, 0, -1, t, 0, 1, t, 0, -1, -t, 0, 1, -t, t, 0, -1, t, 0, 1, -t, 0, -1, -t, 0, 1]
	var v := []
	for i in range(0, f.size(), 3): v.append(Vector3(f[i], f[i + 1], f[i + 2]))
	return _polyhedron(v, [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1], r, detail)

static func dodeca(r := 1.0, detail := 0) -> Geo:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var q := 1.0 / t
	var f := [-1, -1, -1, -1, -1, 1, -1, 1, -1, -1, 1, 1, 1, -1, -1, 1, -1, 1, 1, 1, -1, 1, 1, 1,
		0, -q, -t, 0, -q, t, 0, q, -t, 0, q, t, -q, -t, 0, -q, t, 0, q, -t, 0, q, t, 0,
		-t, 0, -q, t, 0, -q, -t, 0, q, t, 0, q]
	var v := []
	for i in range(0, f.size(), 3): v.append(Vector3(f[i], f[i + 1], f[i + 2]))
	return _polyhedron(v, [3, 11, 7, 3, 7, 15, 3, 15, 13, 7, 19, 17, 7, 17, 6, 7, 6, 15, 17, 4, 8, 17, 8, 10, 17, 10, 6, 8, 0, 16, 8, 16, 2, 8, 2, 10, 0, 12, 1, 0, 1, 18, 0, 18, 16, 6, 10, 2, 6, 2, 13, 6, 13, 15, 2, 16, 18, 2, 18, 3, 2, 3, 13, 18, 1, 9, 18, 9, 11, 18, 11, 3, 4, 14, 12, 4, 12, 0, 4, 0, 8, 11, 9, 5, 11, 5, 19, 11, 19, 7, 19, 5, 14, 19, 14, 4, 19, 4, 17, 1, 12, 14, 1, 14, 5, 1, 5, 9], r, detail)

## Тело вращения вокруг Y (THREE.LatheGeometry). points: Array[Vector2] (x = радиус, y = высота)
static func lathe(points: Array, segments := 12, phi_start := 0.0, phi_len := TAU) -> Geo:
	var g := Geo.new()
	var n := points.size()
	# нормали профиля
	var pn := []
	for j in n:
		var t: Vector2
		if j == 0: t = points[1] - points[0]
		elif j == n - 1: t = points[j] - points[j - 1]
		else: t = points[j + 1] - points[j - 1]
		pn.append(Vector2(t.y, -t.x).normalized())
	for i in segments + 1:
		var phi := phi_start + float(i) / segments * phi_len
		var s := sin(phi); var c := cos(phi)
		for j in n:
			var p: Vector2 = points[j]
			g.pos.append(Vector3(p.x * s, p.y, p.x * c))
			var q: Vector2 = pn[j]
			g.nrm.append(Vector3(q.x * s, q.y, q.x * c).normalized())
			g.uv.append(Vector2(float(i) / segments, float(j) / (n - 1)))
	for i in segments:
		for j in n - 1:
			var base := j + i * n
			var a := base; var b := base + n; var c := base + n + 1; var d := base + 1
			g.idx.append_array([a, b, d, c, d, b])
	return g

## THREE.CapsuleGeometry(radius, length, capSegments, radialSegments) (r170): высота = length + 2r
static func capsule(r := 1.0, length := 1.0, cap_seg := 4, radial := 8) -> Geo:
	var pts := []
	for i in cap_seg + 1:
		var a := PI * 1.5 + float(i) / cap_seg * (PI * 0.5)
		pts.append(Vector2(cos(a) * r, sin(a) * r - length / 2.0))
	for i in cap_seg + 1:
		var a := float(i) / cap_seg * (PI * 0.5)
		pts.append(Vector2(cos(a) * r, sin(a) * r + length / 2.0))
	pts[0].x = 0.0; pts[pts.size() - 1].x = 0.0
	return lathe(pts, radial)

## Труба вдоль кривой (THREE.TubeGeometry). path: CurvePath3 (см. ниже) или Array[Vector3] (кривая Катмулла-Рома)
static func tube(path, tub_seg := 64, radius := 1.0, rad_seg := 8, closed := false) -> Geo:
	var curve: CatmullRom = path if path is CatmullRom else CatmullRom.new(path)
	var g := Geo.new()
	var pts := []; var tans := []
	for i in tub_seg + 1:
		var u := float(i) / tub_seg
		pts.append(curve.get_point_at(u)); tans.append(curve.get_tangent(u))
	# параллельный перенос рамок
	var t0: Vector3 = tans[0]
	var n := Vector3.UP if absf(t0.y) < 0.9 else Vector3.RIGHT
	n = t0.cross(n).normalized()
	var norms := [n]; var binos := [t0.cross(n).normalized()]
	for i in range(1, tub_seg + 1):
		var vec: Vector3 = (tans[i - 1] as Vector3).cross(tans[i])
		var nn: Vector3 = norms[i - 1]
		if vec.length() > 1e-6:
			vec = vec.normalized()
			var th := acos(clampf((tans[i - 1] as Vector3).dot(tans[i]), -1, 1))
			nn = nn.rotated(vec, th)
		norms.append(nn); binos.append((tans[i] as Vector3).cross(nn).normalized())
	for i in tub_seg + 1:
		var P: Vector3 = pts[i]; var N: Vector3 = norms[i]; var B: Vector3 = binos[i]
		for j in rad_seg + 1:
			var v := float(j) / rad_seg * TAU
			var nv := (N * -cos(v) + B * sin(v)).normalized()
			g.nrm.append(nv); g.pos.append(P + nv * radius); g.uv.append(Vector2(float(i) / tub_seg, float(j) / rad_seg))
	for j in range(1, tub_seg + 1):
		for i in range(1, rad_seg + 1):
			var a := (rad_seg + 1) * (j - 1) + (i - 1)
			var b := (rad_seg + 1) * j + (i - 1)
			var c := (rad_seg + 1) * j + i
			var d := (rad_seg + 1) * (j - 1) + i
			g.idx.append_array([a, b, d, b, c, d])
	return g

## Выдавливание плоского контура (THREE.ExtrudeGeometry, упрощённо, с фаской).
## shape: ShapePath или Array[Vector2]; opts: depth, bevelEnabled, bevelThickness, bevelSize, bevelSegments, curveSegments
static func extrude(shape, opts := {}) -> Geo:
	var depth: float = opts.get("depth", 1.0)
	var bevel: bool = opts.get("bevelEnabled", true)
	var bt: float = opts.get("bevelThickness", 0.2) if bevel else 0.0
	var bsz: float = opts.get("bevelSize", maxf(0.0, bt - 0.1)) if bevel else 0.0
	var bseg: int = opts.get("bevelSegments", 3) if bevel else 0
	var cseg: int = opts.get("curveSegments", 12)
	var contour: PackedVector2Array = shape.get_points(cseg) if shape is ShapePath else PackedVector2Array(shape)
	if contour.size() > 2 and contour[0].distance_to(contour[contour.size() - 1]) < 1e-6: contour.resize(contour.size() - 1)
	# против часовой стрелки
	var area := 0.0
	for i in contour.size():
		var a: Vector2 = contour[i]; var b: Vector2 = contour[(i + 1) % contour.size()]
		area += a.x * b.y - b.x * a.y
	if area < 0: contour.reverse()
	var cnt := contour.size()
	# векторы смещения наружу
	var mv := PackedVector2Array()
	for i in cnt:
		var p: Vector2 = contour[i]; var pp: Vector2 = contour[(i - 1 + cnt) % cnt]; var pn: Vector2 = contour[(i + 1) % cnt]
		var e1 := (p - pp).normalized(); var e2 := (pn - p).normalized()
		var n1 := Vector2(e1.y, -e1.x); var n2 := Vector2(e2.y, -e2.x)
		var m := (n1 + n2)
		if m.length() < 1e-5: m = n1
		m = m.normalized()
		var cs := maxf(0.25, m.dot(n1))
		mv.append(m / cs)
	var tris := Geometry2D.triangulate_polygon(contour)
	# слои: передняя фаска -> основа -> задняя фаска
	var layers := [] # [Array of Vector3]
	for b in bseg:
		var t := float(b) / bseg
		var z := bt * cos(t * PI / 2); var bs := bsz * sin(t * PI / 2)
		layers.append(_ex_layer(contour, mv, bs, -z))
	layers.append(_ex_layer(contour, mv, bsz, 0.0))
	layers.append(_ex_layer(contour, mv, bsz, depth))
	for b in range(bseg - 1, -1, -1):
		var t := float(b) / bseg
		var z := bt * cos(t * PI / 2); var bs := bsz * sin(t * PI / 2)
		layers.append(_ex_layer(contour, mv, bs, depth + z))
	var g := Geo.new()
	# крышки
	var front: Array = layers[0]; var back: Array = layers[layers.size() - 1]
	for i in range(0, tris.size(), 3):
		for k in [2, 1, 0]:
			g.pos.append(front[tris[i + k]]); g.nrm.append(Vector3(0, 0, -1))
			var p: Vector2 = contour[tris[i + k]]; g.uv.append(p)
		for k in [0, 1, 2]:
			g.pos.append(back[tris[i + k]]); g.nrm.append(Vector3(0, 0, 1))
			var p: Vector2 = contour[tris[i + k]]; g.uv.append(p)
	# боковины
	for l in layers.size() - 1:
		var L0: Array = layers[l]; var L1: Array = layers[l + 1]
		for i in cnt:
			var j := (i + 1) % cnt
			var a: Vector3 = L0[i]; var b: Vector3 = L0[j]; var c: Vector3 = L1[j]; var d: Vector3 = L1[i]
			for p in [a, b, d, b, c, d]: g.pos.append(p)
			g.uv.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	g.compute_normals_partial(tris.size() * 2)
	return g

static func _ex_layer(contour: PackedVector2Array, mv: PackedVector2Array, bs: float, z: float) -> Array:
	var r := []
	for i in contour.size():
		var p: Vector2 = contour[i] + mv[i] * bs
		r.append(Vector3(p.x, p.y, z))
	return r

# ---------------- операции ----------------
func clone() -> Geo:
	var g := Geo.new()
	g.pos = pos.duplicate(); g.nrm = nrm.duplicate(); g.uv = uv.duplicate()
	g.col = col.duplicate(); g.custom0 = custom0.duplicate(); g.idx = idx.duplicate()
	g.userData = userData.duplicate(true)
	return g

func apply(t: Transform3D) -> Geo:
	var nb := t.basis.inverse().transposed()
	for i in pos.size(): pos[i] = t * pos[i]
	for i in nrm.size(): nrm[i] = (nb * nrm[i]).normalized()
	_dirty_all()
	return self

func scale(x: float, y := INF, z := INF) -> Geo:
	if y == INF: y = x
	if z == INF: z = x
	return apply(Transform3D(Basis.from_scale(Vector3(x, y, z)), Vector3.ZERO))
func translate(x: float, y: float, z: float) -> Geo: return apply(Transform3D(Basis(), Vector3(x, y, z)))
func rotateX(a: float) -> Geo: return apply(Transform3D(Basis(Vector3.RIGHT, a), Vector3.ZERO))
func rotateY(a: float) -> Geo: return apply(Transform3D(Basis(Vector3.UP, a), Vector3.ZERO))
func rotateZ(a: float) -> Geo: return apply(Transform3D(Basis(Vector3.BACK, a), Vector3.ZERO))
## Поворот, перенос и масштаб как у mergeColored: p=[x,y,z], r=[x,y,z] (Euler XYZ), s=число или [x,y,z]
func compose(p = null, r = null, s = null) -> Geo:
	return apply(T3.compose(p, r, s))

func toNonIndexed() -> Geo:
	if idx.is_empty(): return clone()
	var g := Geo.new()
	for i in idx:
		g.pos.append(pos[i])
		if nrm.size() > i: g.nrm.append(nrm[i])
		if uv.size() > i: g.uv.append(uv[i])
		if col.size() > i: g.col.append(col[i])
		if custom0.size() >= (i + 1) * 4:
			for k in 4: g.custom0.append(custom0[i * 4 + k])
	g.userData = userData.duplicate(true)
	return g

func set_color(c: Color) -> Geo:
	col.resize(pos.size()); col.fill(c); _dirty_all(); return self

## Нормали как THREE.computeVertexNormals (для индексных — сглаженные, для остальных — плоские)
func compute_normals() -> void:
	nrm.resize(pos.size()); nrm.fill(Vector3.ZERO)
	if idx.is_empty():
		for i in range(0, pos.size() - 2, 3):
			var n := (pos[i + 2] - pos[i + 1]).cross(pos[i] - pos[i + 1]).normalized()
			nrm[i] = n; nrm[i + 1] = n; nrm[i + 2] = n
	else:
		for f in range(0, idx.size(), 3):
			var a := idx[f]; var b := idx[f + 1]; var c := idx[f + 2]
			var n := (pos[c] - pos[b]).cross(pos[a] - pos[b])
			nrm[a] += n; nrm[b] += n; nrm[c] += n
		for i in nrm.size(): nrm[i] = nrm[i].normalized()
	_dirty_all()

func compute_normals_partial(from_vertex: int) -> void:
	var keep := nrm.duplicate()
	compute_normals()
	for i in mini(from_vertex, keep.size()): nrm[i] = keep[i]

## mergeVertices(1e-4) + computeVertexNormals: сглаженные нормали для контура (кэшируется)
func smooth() -> Geo:
	if _smooth: return _smooth
	var g := Geo.new()
	var map := {}
	var src := idx if not idx.is_empty() else PackedInt32Array(range(pos.size()))
	for i in src:
		var p := pos[i]
		var key := Vector3i(roundi(p.x * 1e4), roundi(p.y * 1e4), roundi(p.z * 1e4))
		var ni: int = map.get(key, -1)
		if ni < 0:
			ni = g.pos.size(); map[key] = ni; g.pos.append(p)
		g.idx.append(ni)
	g.compute_normals()
	_smooth = g
	return g

static func merge(list: Array) -> Geo:
	var g := Geo.new()
	var any_col := false; var any_c0 := false
	for s in list:
		if not s.col.is_empty(): any_col = true
		if not s.custom0.is_empty(): any_c0 = true
	for s0 in list:
		var s: Geo = s0 if s0.idx.is_empty() else s0.toNonIndexed()
		var n := s.pos.size()
		g.pos.append_array(s.pos)
		if s.nrm.size() == n: g.nrm.append_array(s.nrm)
		else:
			var t := s.clone(); t.compute_normals(); g.nrm.append_array(t.nrm)
		if s.uv.size() == n: g.uv.append_array(s.uv)
		else:
			for i in n: g.uv.append(Vector2.ZERO)
		if any_col:
			if s.col.size() == n: g.col.append_array(s.col)
			else:
				for i in n: g.col.append(Color(1, 1, 1))
		if any_c0:
			if s.custom0.size() == n * 4: g.custom0.append_array(s.custom0)
			else:
				for i in n * 4: g.custom0.append(0.0)
	return g

func aabb() -> AABB:
	if _aabb_cache != null: return _aabb_cache
	if pos.is_empty(): return AABB()
	var b := AABB(pos[0], Vector3.ZERO)
	for p in pos: b = b.expand(p)
	_aabb_cache = b
	return b

func bounding_radius() -> float:
	var b := aabb(); var c := b.get_center(); var r := 0.0
	for p in pos: r = maxf(r, c.distance_squared_to(p))
	return sqrt(r)

func _dirty_all() -> void:
	_smooth = null; _aabb_cache = null; _tri = null; _faces = PackedVector3Array(); _meshOk = false

## Дерево треугольников для быстрого луча (точка удара, след): вместо перебора всех граней в GDScript —
## BVH на C++, строится один раз на геометрию. null — граней нет.
func tri() -> TriangleMesh:
	if _tri != null: return _tri
	if _mesh != null and _meshOk:   # меш уже на GPU-стороне: грани и дерево собирает C++ без цикла в GDScript
		var tm := _mesh.generate_triangle_mesh()
		if tm != null:
			_tri = tm; _faces = tm.get_faces(); _triFlip = true
			return _tri
	var f: PackedVector3Array
	if idx.is_empty():
		f = pos.slice(0, pos.size() - pos.size() % 3)
	else:
		var n := idx.size() - idx.size() % 3
		f.resize(n)
		for i in n: f[i] = pos[idx[i]]
	if f.is_empty(): return null
	var t := TriangleMesh.new()
	if not t.create_from_faces(f): return null
	_tri = t; _faces = f; _triFlip = false
	return _tri

## Пересобрать меш после изменения массивов (тот же ArrayMesh, узлы обновятся сами).
func commit() -> void:
	_dirty_all()
	if _mesh: _fill(_mesh)

func mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = ArrayMesh.new()
		_fill(_mesh)
	return _mesh

func _fill(m: ArrayMesh) -> void:
	m.clear_surfaces()
	var n := pos.size()
	if n == 0: return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	if nrm.size() == n: arr[Mesh.ARRAY_NORMAL] = nrm
	if uv.size() == n:
		var u2 := PackedVector2Array(); u2.resize(n)
		for i in n: u2[i] = Vector2(uv[i].x, 1.0 - uv[i].y)
		arr[Mesh.ARRAY_TEX_UV] = u2
	if col.size() == n: arr[Mesh.ARRAY_COLOR] = col
	var fmt := 0
	if custom0.size() == n * 4:
		arr[Mesh.ARRAY_CUSTOM0] = custom0
		fmt = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var ix := PackedInt32Array()
	if idx.is_empty():
		ix.resize(n - n % 3)
		for i in range(0, n - n % 3, 3):
			ix[i] = i; ix[i + 1] = i + 2; ix[i + 2] = i + 1
	else:
		ix.resize(idx.size())
		for i in range(0, idx.size() - 2, 3):
			ix[i] = idx[i]; ix[i + 1] = idx[i + 2]; ix[i + 2] = idx[i + 1]
	arr[Mesh.ARRAY_INDEX] = ix
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
	if m == _mesh: _meshOk = true
