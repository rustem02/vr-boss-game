## Помощники для переноса кода с three.js: цвета, узлы, Euler XYZ, lookAt, raycast, MathUtils.
class_name T3
extends RefCounted

const FRONT := 0
const BACK := 1
const DOUBLE := 2
const NORMAL_BLEND := 1
const ADDITIVE := 2

# ---------- цвета ----------
## hex (sRGB, как 0xa040ff в three) или CSS-строка -> ЛИНЕЙНЫЙ Color (как THREE.Color). Color возвращается как есть.
static func col(c) -> Color:
	if c is Color: return c
	if c is String: return css(c).srgb_to_linear()
	var h := int(c)
	return Color8((h >> 16) & 255, (h >> 8) & 255, h & 255).srgb_to_linear()

## Линейный Color -> sRGB hex (как color.getHex())
static func hex(c: Color) -> int:
	var s := c.linear_to_srgb()
	return (clampi(roundi(s.r * 255), 0, 255) << 16) | (clampi(roundi(s.g * 255), 0, 255) << 8) | clampi(roundi(s.b * 255), 0, 255)

## HSL как THREE.Color.setHSL (результат линейный)
static func hsl(h: float, s: float, l: float) -> Color:
	h = fposmod(h, 1.0)
	var c: Color
	if s == 0: c = Color(l, l, l)
	else:
		var p := l * (1 + s) if l <= 0.5 else l + s - l * s
		var q := 2 * l - p
		c = Color(_hue(q, p, h + 1.0 / 3.0), _hue(q, p, h), _hue(q, p, h - 1.0 / 3.0))
	return c.srgb_to_linear()

static func _hue(p: float, q: float, t: float) -> float:
	t = fposmod(t, 1.0)
	if t < 1.0 / 6.0: return p + (q - p) * 6 * t
	if t < 0.5: return q
	if t < 2.0 / 3.0: return p + (q - p) * 6 * (2.0 / 3.0 - t)
	return p

## CSS-цвет ('#a040ff', '#fff', 'rgba(255,0,0,.5)', 'rgb()', 'hsl()', 'hsla()', имена) -> sRGB Color (без перевода в линейный)
static func css(s: String) -> Color:
	s = s.strip_edges().to_lower()
	if s == "transparent": return Color(0, 0, 0, 0)
	if s.begins_with("#"): return Color.html(s)
	if s.begins_with("rgb"):
		var a := s.substr(s.find("(") + 1).trim_suffix(")").replace("/", ",").split(",", false)
		var r := []
		for x in a: r.append(x.strip_edges())
		var cc := Color(_num(r[0], 255.0), _num(r[1], 255.0), _num(r[2], 255.0), 1.0)
		if r.size() > 3: cc.a = _num(r[3], 1.0)
		return cc
	if s.begins_with("hsl"):
		var a := s.substr(s.find("(") + 1).trim_suffix(")").replace("/", ",").split(",", false)
		var r := []
		for x in a: r.append(x.strip_edges())
		var cc := hsl(float(r[0].trim_suffix("deg")) / 360.0, _num(r[1], 100.0), _num(r[2], 100.0)).linear_to_srgb()
		if r.size() > 3: cc.a = _num(r[3], 1.0)
		return cc
	return Color.from_string(s, Color.WHITE)

static func _num(x: String, scale: float) -> float:
	if x.ends_with("%"): return float(x.trim_suffix("%")) / 100.0
	return float(x) / scale

# ---------- узлы ----------
static func group(nm := "") -> G3: return G3.new(nm)
static func mesh(geo: Geo, mat: Material) -> M3: return M3.new(geo, mat)

## Как parent.add(child) в three: переносит узел из старого родителя (локальная трансформация сохраняется).
static func add(parent: Node, child: Node) -> Node:
	if child.get_parent() == parent: return child
	if child.get_parent(): child.get_parent().remove_child(child)
	parent.add_child(child)
	return child

## Как parent.attach(child): сохраняет мировую трансформацию.
static func attach(parent: Node3D, child: Node3D) -> Node3D:
	if child.get_parent() == parent: return child
	if child.get_parent() and child.is_inside_tree() and parent.is_inside_tree():
		child.reparent(parent, true)
	else:
		var gt := world_xf(child)
		if child.get_parent(): child.get_parent().remove_child(child)
		parent.add_child(child)
		child.transform = world_xf(parent).affine_inverse() * gt
	return child

## Как obj.removeFromParent(): узел остаётся жив (для пулов). Чтобы удалить навсегда — queue_free().
static func detach(child: Node) -> void:
	if child and child.get_parent(): child.get_parent().remove_child(child)

static func traverse(n: Node, fn: Callable) -> void:
	fn.call(n)
	for c in n.get_children(): traverse(c, fn)

## Мировая трансформация, работает и вне дерева сцены (как matrixWorld)
static func world_xf(n: Node3D) -> Transform3D:
	if n.is_inside_tree(): return n.global_transform
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

static func world_pos(n: Node3D) -> Vector3: return world_xf(n).origin
static func world_quat(n: Node3D) -> Quaternion: return world_xf(n).basis.get_rotation_quaternion()

## three Object3D.lookAt для НЕ-камер: ось +Z смотрит на цель (в мировых координатах).
static func look_at(n: Node3D, target: Vector3, up := Vector3.UP) -> void:
	var gt := world_xf(n)
	var d := target - gt.origin
	if d.length_squared() < 1e-12: return
	if absf(d.normalized().dot(up)) > 0.9999: up = Vector3.BACK if absf(up.z) < 0.9 else Vector3.RIGHT
	var sc := n.scale
	var wb := Basis.looking_at(d, up, true)
	var pb := Basis()
	var p := n.get_parent()
	if p is Node3D: pb = world_xf(p).basis.orthonormalized()
	n.basis = (pb.inverse() * wb).orthonormalized().scaled_local(sc) if sc != Vector3.ONE else (pb.inverse() * wb).orthonormalized()

# ---------- математика ----------
static func v3(a) -> Vector3:
	if a == null: return Vector3.ZERO
	if a is Vector3: return a
	return Vector3(a[0], a[1], a[2])

static func euler(r) -> Basis: return Basis.from_euler(v3(r), EULER_ORDER_XYZ)
static func quat_euler(r) -> Quaternion: return euler(r).get_rotation_quaternion()
static func euler_of(q) -> Vector3:
	var b: Basis = q if q is Basis else Basis(q)
	return b.get_euler(EULER_ORDER_XYZ)

## Матрица из p=[x,y,z], r=[x,y,z] (Euler XYZ), s=число|[x,y,z] (как Matrix4.compose)
static func compose(p = null, r = null, s = null) -> Transform3D:
	var sc := Vector3.ONE
	if s is float or s is int: sc = Vector3.ONE * s
	elif s != null: sc = v3(s)
	var b := (euler(r) if r != null else Basis()).scaled_local(sc)
	return Transform3D(b, v3(p))

static func clamp(x: float, a: float, b: float) -> float: return clampf(x, a, b)
static func damp(x, y, l: float, dt: float): return lerp(x, y, 1.0 - exp(-l * dt))
static func randFloat(a: float, b: float) -> float: return randf_range(a, b)
static func randFloatSpread(r: float) -> float: return r * (0.5 - randf())
static func randInt(a: int, b: int) -> int: return randi_range(a, b)
static func euclideanModulo(n: float, m: float) -> float: return fposmod(n, m)
static func smoothstep(x: float, a: float, b: float) -> float:
	if x <= a: return 0.0
	if x >= b: return 1.0
	x = (x - a) / (b - a); return x * x * (3 - 2 * x)
static func pick(arr: Array): return arr[randi() % arr.size()]
static func now() -> float: return Time.get_ticks_msec() / 1000.0

# ---------- raycast по геометрии (THREE.Raycaster.intersectObjects) ----------
## objs: Array узлов; recursive: обходить детей. Возвращает [{distance, point, normal, face: {normal}, object}] по возрастанию.
static func raycast(origin: Vector3, dir: Vector3, objs: Array, recursive := true, far := INF, near := 0.0) -> Array:
	var hits := []
	dir = dir.normalized()
	for o in objs: _ray_obj(o, origin, dir, recursive, far, near, hits)
	hits.sort_custom(func(a, b): return a.distance < b.distance)
	return hits

static func _ray_obj(o: Node, origin: Vector3, dir: Vector3, rec: bool, far: float, near: float, hits: Array) -> void:
	if o is Node3D and not (o as Node3D).visible: return
	if o is M3 and not o.noRaycast and o.geometry:
		_ray_mesh(o, origin, dir, far, near, hits)
	if rec:
		for c in o.get_children(): _ray_obj(c, origin, dir, rec, far, near, hits)

static func _ray_mesh(m: M3, origin: Vector3, dir: Vector3, far: float, near: float, hits: Array) -> void:
	var g: Geo = m.geometry
	var xf := world_xf(m)
	var inv := xf.affine_inverse()
	var lo := inv * origin
	var ld := inv.basis * dir
	var bb := g.aabb().grow(1e-4)
	if not bb.has_point(lo) and bb.intersects_ray(lo, ld) == null: return
	var tm := g.tri()
	if tm != null:
		# BVH: ближайшая грань от начала луча (с отступом near), нормаль — как у перебора: (b - a) × (c - a)
		var lb := lo if near <= 0.0 else inv * (origin + dir * near)
		var r: Dictionary = tm.intersect_ray(lb, ld)
		if r.is_empty(): return
		var wp: Vector3 = xf * (r.position as Vector3)
		var dist := origin.distance_to(wp)
		if dist > far: return
		var fi: int = int(r.face_index) * 3
		var nn: Vector3 = r.normal
		if fi + 2 < g._faces.size():
			nn = (g._faces[fi + 1] - g._faces[fi]).cross(g._faces[fi + 2] - g._faces[fi]).normalized()
			if g._triFlip: nn = -nn
		hits.append({"distance": dist, "point": wp, "normal": nn, "face": {"normal": nn}, "object": m})
		return
	_ray_mesh_bf(m, origin, dir, far, near, hits)

## Перебор всех граней (запасной путь, когда дерево не построилось)
static func _ray_mesh_bf(m: M3, origin: Vector3, dir: Vector3, far: float, near: float, hits: Array) -> void:
	var g: Geo = m.geometry
	var xf := world_xf(m)
	var inv := xf.affine_inverse()
	var lo := inv * origin
	var ld := inv.basis * dir
	var best := INF; var bn := Vector3.ZERO; var bp := Vector3.ZERO
	var n := g.idx.size() if not g.idx.is_empty() else g.pos.size()
	for f in range(0, n - 2, 3):
		var a: Vector3; var b: Vector3; var c: Vector3
		if g.idx.is_empty(): a = g.pos[f]; b = g.pos[f + 1]; c = g.pos[f + 2]
		else: a = g.pos[g.idx[f]]; b = g.pos[g.idx[f + 1]]; c = g.pos[g.idx[f + 2]]
		var hit = Geometry3D.ray_intersects_triangle(lo, ld, a, b, c)
		if hit == null: continue
		var wp: Vector3 = xf * hit
		var dist := origin.distance_to(wp)
		if dist < near or dist > far or dist >= best: continue
		best = dist; bp = wp; bn = (b - a).cross(c - a).normalized()
	if best < INF:
		hits.append({"distance": best, "point": bp, "normal": bn, "face": {"normal": bn}, "object": m})
