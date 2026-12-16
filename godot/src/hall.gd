## Модули тронного зала из Blender: assets/hall/throne_hall.glb (собирается скриптом tools/blender/throne_hall.py).
## Каждый модуль — меш с цветом в вершинах (аниме-тона, фаски, «запечённая» тень), без текстур:
## такие меши режет и колет Destruct, и обломки сохраняют окраску.
class_name HallKit
extends RefCounted

const PATH := "res://assets/hall/throne_hall.glb"
## Все наборы модулей: зал (hall_*), предметы (prop_*, tools/blender/props.py), казарма (bk_*, tools/blender/barracks.py),
## комнаты замка (rm_*, tools/blender/rooms.py), виды с утёса (vl_*, kg_*, vs_*, tools/blender/vista.py)
const PATHS := ["res://assets/hall/throne_hall.glb", "res://assets/props/props.glb", "res://assets/barracks/barracks.glb", "res://assets/rooms/rooms.glb",
	"res://assets/vista/vista.glb"]

static var _geo := {}
static var _mats := {}

## Geo модуля по имени объекта из Blender (hall_pillar_shaft, hall_bay, ...)
static func geo(name: String) -> Geo:
	if _geo.is_empty(): _load()
	var g = _geo.get(name)
	if g == null: push_error("HallKit: нет модуля " + name)
	return g

static func _load() -> void:
	for path in PATHS:
		if not ResourceLoader.exists(path):
			push_error("HallKit: нет файла " + path); continue
		var ps = load(path)
		if ps == null:
			push_error("HallKit: не загружен " + path); continue
		var root: Node = ps.instantiate()
		for n in root.find_children("*", "MeshInstance3D", true, false):
			_geo[String(n.name)] = Destruct._geo_of(n)
		root.free()

## Есть ли модуль с таким именем (для необязательных наборов)
static func has(name: String) -> bool:
	if _geo.is_empty(): _load()
	return _geo.has(name)

## Освещаемый материал окружения (общий на все наборы): аниме-свет, детали материалов, огни локации — см. WorldMat.
## Материал и свечение грани закодированы в альфе цвета вершины, поэтому срез и обломки их сохраняют.
static func lit() -> WorldMat:
	if not _mats.has("lit"): _mats["lit"] = WorldMat.new()
	return _mats["lit"]

## Без освещения — витражи, руны, самоцветы: светятся своими цветами
static func glow(key := "glow") -> BasicMat:
	if not _mats.has(key): _mats[key] = BasicMat.new({"vertexColors": true})
	return _mats[key]

## Меш модуля с контуром (outline = 0 — без контура)
static func mesh(name: String, outline := 0.03, mat: Material = null) -> M3:
	var g := geo(name)
	var m := Toon.mesh(g, mat if mat != null else lit(), outline)
	m.name = name
	return m

## Статичные одинаковые модули одним MultiMesh (+ контур вторым): один вызов отрисовки на все копии.
static func multi(parent: Node3D, name: String, xfs: Array, outline := 0.03, mat: Material = null) -> MultiMeshInstance3D:
	var g := geo(name)
	var mk := func(mesh: Mesh, m: Material, nm: String) -> MultiMeshInstance3D:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		for i in xfs.size(): mm.set_instance_transform(i, xfs[i])
		var inst := MultiMeshInstance3D.new()
		inst.name = nm
		inst.multimesh = mm; inst.material_override = m
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(inst)
		return inst
	var main: MultiMeshInstance3D = mk.call(g.mesh(), mat if mat != null else lit(), "MM_" + name)
	if outline > 0: mk.call(Toon.outlineFor(g).mesh(), Toon.outlineMat(outline), "MM_" + name + "_outline")
	return main

## Невидимая «мишень» для следов на неразрушаемой архитектуре: коробка, которую видит Destruct
## (попадания, сколы, порезы, подпалины), но не камера. Следы — её дочерние меши, они видны.
static func proxy(parent: Node3D, xf: Transform3D, size: Vector3) -> M3:
	var m := M3.new(Geo.box(size.x, size.y, size.z), lit())
	m.name = "proxy"
	m.layers = 0
	m.transform = xf
	parent.add_child(m)
	return m

## Меш модуля, сдвинутый так, что начало координат — в центре его габаритов (для предметов-«снарядов»)
static var _centered := {}
static func centered(name: String, outline := 0.012) -> M3:
	if not _centered.has(name):
		var g0 := geo(name)
		var c: Vector3 = g0.aabb().get_center()
		_centered[name] = g0.clone().translate(-c.x, -c.y, -c.z)
	var m := Toon.mesh(_centered[name], lit(), outline)
	m.name = name
	return m
