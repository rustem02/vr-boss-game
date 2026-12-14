## Порт toon.js: тун-материалы (3 ступени света) + чёрный контур (inverted hull).
class_name Toon
extends RefCounted

const PURPLE := 0xa040ff
const PURPLE_HOT := 0xd890ff
const PURPLE_DEEP := 0x5a10b0

static var _mat_cache := {}
static var _ol_cache := {}

## toon(0xffffff, {map = tex, side = T3.DOUBLE, transparent = true, opacity = 0.8, emissive = 0x5010a0})
static func toon(color, opts := {}) -> ToonMat:
	var key := str(color) + "|" + str(opts)
	if _mat_cache.has(key): return _mat_cache[key]
	var o := opts.duplicate(); o["color"] = color
	var m := ToonMat.new(o)
	_mat_cache[key] = m
	return m

static func vcToon() -> ToonMat: return ToonMat.new({"vertexColors": true})

static func outlineMat(width := 0.012, color := 0x14081c) -> ShaderMaterial:
	var key := "%s|%s" % [width, color]
	if _ol_cache.has(key): return _ol_cache[key]
	var m := ShaderMaterial.new()
	m.shader = MatLib.outline_shader()
	m.set_shader_parameter("w", width)
	m.set_shader_parameter("color", T3.col(color))
	_ol_cache[key] = m
	return m

static func smoothGeo(geo: Geo) -> Geo: return geo.smooth()

## Меш с контуром: контур — дочерний M3 "outline"
static func mesh(geo: Geo, mat: Material, outline := 0.012) -> M3:
	var m := M3.new(geo, mat)
	if outline > 0:
		var o := M3.new(geo.smooth(), outlineMat(outline))
		o.noRaycast = true; o.name = "outline"
		m.add_child(o)
	return m

## items: [{g = Geo, c = 0xrrggbb, p = [x,y,z], r = [x,y,z], s = число|[x,y,z]}]
static func mergeColored(items: Array) -> Geo:
	var list := []
	for it in items:
		var g: Geo = (it.g as Geo).toNonIndexed()
		g.col = PackedColorArray(); g.custom0 = PackedFloat32Array()
		g.apply(T3.compose(it.get("p"), it.get("r"), it.get("s")))
		g.set_color(T3.col(it.c))
		list.append(g)
	return Geo.merge(list)

static func outlineFor(geo: Geo) -> Geo:
	var g := Geo.new(); g.pos = geo.pos.duplicate(); g.idx = geo.idx.duplicate()
	return g.smooth()

static func partMesh(geo: Geo, outline_geo: Geo, mat: Material, width := 0.012) -> M3:
	var m := M3.new(geo, mat)
	if width > 0:
		var o := M3.new(outline_geo, outlineMat(width))
		o.noRaycast = true; o.name = "outline"
		m.add_child(o)
	return m

## Статичная canvas-текстура: draw(ctx, w, h)
static func canvasTex(w: int, h: int, draw: Callable) -> ImageTexture:
	return JsCanvas.bake(w, h, draw)
