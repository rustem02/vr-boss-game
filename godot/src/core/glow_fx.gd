## Дешёвая «атмосфера» без постобработки (в шлеме полноэкранные эффекты дороги):
## - ореолы: мягкие светящиеся диски вокруг огня, рун, глаз — имитация bloom, один MultiMesh на локацию;
## - лучи: полупрозрачные световые столбы из окон с медленно плывущей пылью — тоже один MultiMesh.
## Оба рисуются аддитивно, без записи глубины; вблизи камеры гаснут (чтобы не слепить в шлеме).
class_name GlowFX
extends RefCounted

static var _haloMat: ShaderMaterial = null
static var _shaftMat: ShaderMaterial = null

const HALO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
varying vec4 v_c;
varying float v_k;
void vertex() {
	vec3 wp = MODEL_MATRIX[3].xyz;
	float sz = length(MODEL_MATRIX[0].xyz);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 toCam = normalize(cam - wp);
	vec3 p = wp + toCam * sz * 0.3 + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * sz;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	float d = distance(cam, wp);
	float ph = INSTANCE_CUSTOM.x * 6.2831;
	float fl = 1.0 + INSTANCE_CUSTOM.y * (sin(TIME * 9.0 + ph) * 0.12 + sin(TIME * 17.0 + ph * 2.0) * 0.08);
	v_k = smoothstep(0.5, 1.8, d) * (1.0 - smoothstep(40.0, 70.0, d)) * fl;
	v_c = COLOR;
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float g = exp(-r * r * 3.2) * 0.55 + exp(-r * r * 14.0) * 0.45;
	g *= 1.0 - smoothstep(0.8, 1.0, r);
	vec3 c = v_c.rgb * g * v_k * v_c.a;
	ALBEDO = OUTPUT_IS_SRGB ? pow(clamp(c, 0.0, 1.0), vec3(0.416667)) * 1.055 - 0.055 : c;
	ALPHA = 1.0;
}
"""

const SHAFT := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform vec3 tint = vec3(1.0);
uniform float strength = 1.0;
varying vec4 v_c;
varying float v_k;
varying vec2 v_uv;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 A = MODEL_MATRIX[1].xyz;            // ось луча × длина
	float W = length(MODEL_MATRIX[0].xyz);   // ширина у окна
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 mid = o + A * 0.5;
	vec3 side = normalize(cross(normalize(A), cam - mid));
	vec3 p = o + A * VERTEX.y + side * VERTEX.x * W * (0.75 + VERTEX.y * 0.7);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	// у самой камеры луч гаснет: в шлеме плоская полоса перед глазами выглядит фальшиво
	vec3 q = cam - o; float t = clamp(dot(q, A) / dot(A, A), 0.0, 1.0);
	float dAxis = length(q - A * t);
	v_k = smoothstep(0.8, 2.5, dAxis);
	v_c = COLOR;
	v_uv = vec2(VERTEX.x, VERTEX.y) + vec2(INSTANCE_CUSTOM.x, 0.0);
}
void fragment() {
	float across = 1.0 - abs(UV.x - 0.5) * 2.0;
	float along = UV.y;
	float g = smoothstep(0.0, 0.55, across) * smoothstep(0.0, 0.08, along) * (1.0 - smoothstep(0.45, 1.0, along));
	float streak = texture(detail, vec2(v_uv.x * 0.7 + TIME * 0.004, v_uv.y * 0.05)).a;
	float dust = texture(detail, vec2(v_uv.x * 2.3, v_uv.y * 0.6 - TIME * 0.02)).r;
	g *= 0.55 + streak * 0.6 + smoothstep(0.62, 0.75, dust) * 0.5;
	vec3 c = v_c.rgb * tint * g * v_k * strength * v_c.a;
	ALBEDO = OUTPUT_IS_SRGB ? pow(clamp(c, 0.0, 1.0), vec3(0.416667)) * 1.055 - 0.055 : c;
	ALPHA = 1.0;
}
"""

static func haloMat() -> ShaderMaterial:
	if _haloMat == null:
		var sh := Shader.new(); sh.code = HALO
		MatLib._cache["halo"] = sh
		_haloMat = ShaderMaterial.new(); _haloMat.shader = sh
		_haloMat.render_priority = 2
	return _haloMat

static func shaftMat() -> ShaderMaterial:
	if _shaftMat == null:
		var sh := Shader.new(); sh.code = SHAFT
		MatLib._cache["shaft"] = sh
		_shaftMat = ShaderMaterial.new(); _shaftMat.shader = sh
		_shaftMat.set_shader_parameter("detail", WorldMat.detail())
		_shaftMat.render_priority = 1
	return _shaftMat

static var _roomShaftMat: ShaderMaterial = null
## Лучи в комнатах замка: свой материал — не гаснут вместе с лучами зала ночью
static func roomShaftMat() -> ShaderMaterial:
	if _roomShaftMat == null:
		_roomShaftMat = shaftMat().duplicate()
		_roomShaftMat.set_shader_parameter("tint", Vector3.ONE)
		_roomShaftMat.set_shader_parameter("strength", 1.0)
	return _roomShaftMat

## Лучи окон: общий оттенок и сила (по времени суток)
static func setShafts(tint, strength: float) -> void:
	var c := T3.col(tint)
	shaftMat().set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	shaftMat().set_shader_parameter("strength", strength)

static func _quad(y0: float, y1: float) -> ArrayMesh:
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, y0, 0), Vector3(0.5, y0, 0), Vector3(0.5, y1, 0), Vector3(-0.5, y1, 0)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-50, -50, -50), Vector3(100, 100, 100))
	return m

static func _mm(parent: Node3D, mesh: Mesh, mat: Material, n: int, name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true; mm.use_custom_data = true
	mm.mesh = mesh; mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.name = name; mi.multimesh = mm; mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 50.0
	parent.add_child(mi)
	return mi

## Ореолы: items = [{pos: Vector3, color: hex, size: м, k: яркость 0..1, flicker: 0..1}]
static func halos(parent: Node3D, items: Array, name := "Halos") -> MultiMeshInstance3D:
	var mi := _mm(parent, _quad(-0.5, 0.5), haloMat(), items.size(), name)
	var mm := mi.multimesh
	for i in items.size():
		var it: Dictionary = items[i]
		var sz: float = it.get("size", 1.0)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sz), it.pos))
		var c := T3.col(it.get("color", 0xffa050))
		mm.set_instance_color(i, Color(c.r, c.g, c.b, it.get("k", 0.6)))
		mm.set_instance_custom_data(i, Color(randf(), it.get("flicker", 1.0), 0, 0))
	return mi

## Лучи: items = [{from: Vector3 (окно), dir: Vector3 (куда падает свет), len: м, width: м, color: hex, k: 0..1}]
static func shafts(parent: Node3D, items: Array, name := "Shafts", mat: Material = null) -> MultiMeshInstance3D:
	var mi := _mm(parent, _quad(0.0, 1.0), mat if mat != null else shaftMat(), items.size(), name)
	var mm := mi.multimesh
	for i in items.size():
		var it: Dictionary = items[i]
		var d: Vector3 = (it.dir as Vector3).normalized() * float(it.get("len", 8.0))
		var x := d.cross(Vector3.UP)
		if x.length_squared() < 1e-6: x = Vector3(1, 0, 0)
		x = x.normalized() * float(it.get("width", 1.2))
		var z := x.cross(d).normalized()
		mm.set_instance_transform(i, Transform3D(Basis(x, d, z), it.from))
		var c := T3.col(it.get("color", 0xffffff))
		mm.set_instance_color(i, Color(c.r, c.g, c.b, it.get("k", 0.5)))
		mm.set_instance_custom_data(i, Color(randf() * 10.0, 0, 0, 0))
	return mi
