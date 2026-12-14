## Аналог THREE.MeshBasicMaterial / SpriteMaterial.
## BasicMat.new({color = 0xff00ff, transparent = true, opacity = 0.5, additive = true,
##   side = T3.DOUBLE, depthWrite = false, depthTest = true, fog = true, map = tex,
##   vertexColors = false, polygonOffset = false, billboard = false, alphaTest = 0.0})
## color: hex-число (sRGB, как в three) или Color (линейный).
class_name BasicMat
extends ShaderMaterial

var _o := {}
var needsUpdate := false
var color: Color = Color(1, 1, 1):
	set(v): color = v; set_shader_parameter("color", v)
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
var rotation: float = 0.0:
	set(v): rotation = v; set_shader_parameter("rotation", v)
var poly_offset: float = 0.003:
	set(v): poly_offset = v; set_shader_parameter("poly_offset", v)
var alphaTest: float = 0.0:
	set(v): alphaTest = v; set_shader_parameter("alpha_test", v)
var transparent: bool:
	get: return _o.get("transparent", false)
	set(v): _set_opt("transparent", v)
var depthWrite: bool:
	get: return _o.get("depthWrite", true)
	set(v): _set_opt("depthWrite", v)
var depthTest: bool:
	get: return _o.get("depthTest", true)
	set(v): _set_opt("depthTest", v)
var side: int:
	get: return _o.get("side", 0)
	set(v): _set_opt("side", v)
var additive: bool:
	get: return _o.get("additive", false)
	set(v): _set_opt("additive", v)
var visible := true # как three material.visible: учитывает M3

func _init(opts := {}) -> void:
	for k in ["transparent", "additive", "side", "depthWrite", "depthTest", "vertexColors", "polygonOffset", "billboard", "inject"]:
		if opts.has(k): _o[k] = opts[k]
	if opts.get("blending", 0) == T3.ADDITIVE: _o["additive"] = true
	if opts.get("alphaTest", 0.0) > 0.0: _o["alphaTest"] = true
	_apply_shader()
	color = T3.col(opts.get("color", 0xffffff))
	opacity = opts.get("opacity", 1.0)
	if opts.get("map") != null: map = opts["map"]
	if opts.has("alphaTest"): alphaTest = opts["alphaTest"]
	if opts.has("rotation"): rotation = opts["rotation"]
	poly_offset = opts.get("polygonOffsetDist", 0.003 if opts.get("polygonOffset", false) else 0.0)
	set_shader_parameter("use_fog", 1.0 if opts.get("fog", true) else 0.0)
	_o["fog"] = opts.get("fog", true)
	render_priority = clampi(int(opts.get("renderOrder", 0)), -128, 127)

func _apply_shader() -> void:
	shader = MatLib.basic_shader(_o)

func _set_opt(k: String, v) -> void:
	if _o.get(k) == v: return
	_o[k] = v; _apply_shader()

func clone() -> BasicMat:
	var o := _o.duplicate()
	o["color"] = color; o["opacity"] = opacity; o["map"] = map; o["alphaTest"] = alphaTest; o["rotation"] = rotation
	var m := BasicMat.new(o)
	m.uv_repeat = uv_repeat; m.uv_offset = uv_offset; m.poly_offset = poly_offset; m.render_priority = render_priority
	return m

func dispose() -> void: pass
