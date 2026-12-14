## Аналог THREE.MeshToonMaterial с gradientMap из toon.js (3 ступени света).
## ToonMat.new({color = 0xffffff, map = tex, side = T3.DOUBLE, transparent = true, opacity = 0.8, emissive = 0x5010a0, vertexColors = true})
class_name ToonMat
extends ShaderMaterial

var _o := {}
var needsUpdate := false
var color: Color = Color(1, 1, 1):
	set(v): color = v; set_shader_parameter("color", v)
var emissive: Color = Color(0, 0, 0):
	set(v): emissive = v; set_shader_parameter("emissive", Vector3(v.r, v.g, v.b))
var opacity: float = 1.0:
	set(v): opacity = v; set_shader_parameter("opacity", v)
var map: Texture2D = null:
	set(v):
		map = v; set_shader_parameter("map", v)
		set_shader_parameter("map_premul", 1.0 if v and v.has_meta("premul") else 0.0)
		if v and v.has_meta("repeat"):
			var r: Vector2 = v.get_meta("repeat"); uv_repeat = r
var uv_repeat := Vector2.ONE:
	set(v): uv_repeat = v; set_shader_parameter("uv_xform", Vector4(v.x, v.y, uv_offset.x, uv_offset.y))
var uv_offset := Vector2.ZERO:
	set(v): uv_offset = v; set_shader_parameter("uv_xform", Vector4(uv_repeat.x, uv_repeat.y, v.x, v.y))
var transparent: bool:
	get: return _o.get("transparent", false)
	set(v): _set_opt("transparent", v)
var depthWrite: bool:
	get: return _o.get("depthWrite", true)
	set(v): _set_opt("depthWrite", v)
var side: int:
	get: return _o.get("side", 0)
	set(v): _set_opt("side", v)
var visible := true

func _init(opts := {}) -> void:
	for k in ["transparent", "side", "depthWrite", "depthTest", "vertexColors", "polygonOffset", "inject"]:
		if opts.has(k): _o[k] = opts[k]
	shader = MatLib.toon_shader(_o)
	color = T3.col(opts.get("color", 0xffffff))
	emissive = T3.col(opts.get("emissive", 0x000000))
	opacity = opts.get("opacity", 1.0)
	if opts.get("map") != null: map = opts["map"]
	set_shader_parameter("poly_offset", 0.003 if opts.get("polygonOffset", false) else 0.0)
	set_shader_parameter("use_fog", 1.0 if opts.get("fog", true) else 0.0)
	_o["fog"] = opts.get("fog", true)

func _set_opt(k: String, v) -> void:
	if _o.get(k) == v: return
	_o[k] = v; shader = MatLib.toon_shader(_o)

func clone() -> ToonMat:
	var o := _o.duplicate()
	o["color"] = color; o["emissive"] = emissive; o["opacity"] = opacity; o["map"] = map
	var m := ToonMat.new(o)
	m.uv_repeat = uv_repeat; m.uv_offset = uv_offset
	return m

func dispose() -> void: pass
