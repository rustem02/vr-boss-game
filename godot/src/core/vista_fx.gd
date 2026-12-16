## Эффекты видов с утёса («Деревня», «Королевство людей») — всё дёшево, без постобработки:
## - небо: купол с цветом в вершинах, без тумана и света (градиент, звёзды, луна, солнце, облака уже нарисованы);
## - вода: непрозрачная, блики и рябь из текстуры шума в мировых координатах, отражение неба по Френелю, туман;
## - дым из труб: вертикальные полосы-билборды (один MultiMesh на все трубы), клубы — бегущий вверх шум;
## - туман над рекой и в низинах: горизонтальные полупрозрачные пятна (один MultiMesh), медленно плывут.
class_name VistaFX
extends RefCounted

const SKY := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
varying vec3 v_c;
void vertex() { v_c = COLOR.rgb; }
void fragment() {
	vec3 c = v_c;
	ALBEDO = OUTPUT_IS_SRGB ? pow(clamp(c, 0.0, 1.0), vec3(0.416667)) * 1.055 - 0.055 : c;
}
"""

const WATER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
global uniform vec4 g_fog;
global uniform vec2 g_fog_range;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform vec3 deep = vec3(0.02, 0.05, 0.12);
uniform vec3 skyc = vec3(0.1, 0.12, 0.3);
uniform vec3 glint = vec3(0.8, 0.85, 1.0);
uniform vec3 sun_dir = vec3(0.2, 0.4, -0.9);
uniform float scale = 0.07;
uniform vec2 flow = vec2(0.012, 0.02);
varying vec3 v_wp;
void vertex() { v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 V = CAMERA_POSITION_WORLD - v_wp;
	float dist = length(V); V /= max(dist, 1e-4);
	vec2 uv = v_wp.xz * scale;
	float n1 = texture(detail, uv + TIME * flow).r;
	float n2 = texture(detail, uv * 2.3 - TIME * flow.yx * 0.8).r;
	float lod = 1.0 - smoothstep(60.0, 260.0, dist);      // вдали рябь мельче — меньше мерцания
	vec3 n = normalize(vec3((n1 - 0.5) * 0.5 * lod, 1.0, (n2 - 0.5) * 0.5 * lod));
	float fres = pow(1.0 - max(dot(n, V), 0.0), 2.5);
	vec3 c = mix(deep, skyc, 0.2 + 0.8 * fres);
	vec3 R = reflect(-V, n);
	float sp = pow(max(dot(R, normalize(sun_dir)), 0.0), 90.0);
	float spark = smoothstep(0.58, 0.82, n1 * n2 * 2.2) * lod;
	c += glint * (sp * 1.4 + spark * (0.06 + sp * 3.0));
	float f = g_fog.a * smoothstep(g_fog_range.x, g_fog_range.y, dist);
	c = mix(c, g_fog.rgb, f);
	ALBEDO = OUTPUT_IS_SRGB ? pow(clamp(c, 0.0, 1.0), vec3(0.416667)) * 1.055 - 0.055 : c;
}
"""

const SMOKE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
global uniform vec4 g_fog;
global uniform vec2 g_fog_range;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform vec3 color = vec3(0.5, 0.5, 0.6);
uniform vec2 wind = vec2(0.5, -0.2);
varying vec2 v_uv;
varying float v_seed;
varying float v_k;
varying float v_dist;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float w = length(MODEL_MATRIX[0].xyz);
	float h = length(MODEL_MATRIX[1].xyz);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 to = cam - o; to.y = 0.0;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), normalize(to + vec3(1e-4, 0.0, 0.0))));
	float t = VERTEX.y;
	float seed = INSTANCE_CUSTOM.x;
	// столб изгибается по ветру и плавно извивается (полоса из 10 отрезков)
	vec3 lean = vec3(wind.x, 0.0, wind.y) * h * t * t;
	float sway = sin(t * 5.0 - TIME * 0.9 + seed * 6.283) * t * w * 0.9;
	vec3 p = o + side * (VERTEX.x * w * (0.45 + t * 2.1) + sway) + vec3(0.0, t * h, 0.0) + lean;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	v_uv = vec2(VERTEX.x + 0.5, t);
	v_seed = INSTANCE_CUSTOM.x;
	v_k = INSTANCE_CUSTOM.y * COLOR.a;
	v_dist = distance(cam, p);
}
void fragment() {
	float x = abs(v_uv.x - 0.5) * 2.0;
	float n = texture(detail, vec2(v_uv.x * 0.55 + v_seed, v_uv.y * 0.9 - TIME * 0.11 + v_seed * 3.0)).r;
	float m = texture(detail, vec2(v_uv.x * 1.3 - v_seed, v_uv.y * 2.1 - TIME * 0.2)).r;
	float body = 1.0 - smoothstep(0.25 + n * 0.5, 1.0, x);
	float a = body * smoothstep(0.0, 0.08, v_uv.y) * pow(1.0 - v_uv.y, 1.6) * smoothstep(0.25, 0.7, n * 0.7 + m * 0.6);
	a *= v_k * smoothstep(1.5, 4.0, v_dist);
	vec3 c = color * (0.85 + 0.3 * m);
	float f = g_fog.a * smoothstep(g_fog_range.x, g_fog_range.y, v_dist);
	c = mix(c, g_fog.rgb, f);
	ALBEDO = OUTPUT_IS_SRGB ? pow(clamp(c, 0.0, 1.0), vec3(0.416667)) * 1.055 - 0.055 : c;
	ALPHA = clamp(a, 0.0, 1.0) * (1.0 - f * 0.6);
}
"""

const MIST := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
global uniform vec4 g_fog;
global uniform vec2 g_fog_range;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform vec3 color = vec3(0.4, 0.42, 0.6);
varying vec3 v_wp;
varying vec2 v_uv;
varying float v_k;
void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_uv = VERTEX.xz + 0.5;
	v_k = INSTANCE_CUSTOM.y;
}
void fragment() {
	float r = length((v_uv - 0.5) * 2.0);
	float e = 1.0 - smoothstep(0.35, 1.0, r);
	float n = texture(detail, v_wp.xz * 0.012 + vec2(TIME * 0.004, TIME * 0.0025)).r;
	float m = texture(detail, v_wp.xz * 0.031 - vec2(TIME * 0.006, -TIME * 0.003)).r;
	float a = e * smoothstep(0.25, 0.75, n * 0.8 + m * 0.5) * v_k;
	float dist = distance(CAMERA_POSITION_WORLD, v_wp);
	a *= smoothstep(6.0, 20.0, dist);
	vec3 c = color;
	float f = g_fog.a * smoothstep(g_fog_range.x, g_fog_range.y, dist);
	c = mix(c, g_fog.rgb, f * 0.7);
	ALBEDO = OUTPUT_IS_SRGB ? pow(clamp(c, 0.0, 1.0), vec3(0.416667)) * 1.055 - 0.055 : c;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

static var _sh := {}

static func _shader(key: String, code: String) -> Shader:
	if not _sh.has(key):
		var s := Shader.new(); s.code = code
		_sh[key] = s
		MatLib._cache["vista_" + key] = s   # прогрев на старте (warmup.gd)
	return _sh[key]

static func _lin(c) -> Vector3:
	var k := T3.col(c)
	return Vector3(k.r, k.g, k.b)

## Купол неба: цвет — из вершин (уже «светящийся»), без тумана
static var _sky: ShaderMaterial = null
static func skyMat() -> ShaderMaterial:
	if _sky == null:
		_sky = ShaderMaterial.new(); _sky.shader = _shader("sky", SKY)
		_sky.render_priority = -1
	return _sky

## Вода: o = {deep, sky, glint (hex sRGB), sun (направление на светило), scale, flow}
static func waterMat(o: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = _shader("water", WATER)
	m.set_shader_parameter("detail", WorldMat.detail())
	m.set_shader_parameter("deep", _lin(o.get("deep", 0x0a1430)))
	m.set_shader_parameter("skyc", _lin(o.get("sky", 0x2a3060)))
	m.set_shader_parameter("glint", _lin(o.get("glint", 0xc0c8ff)) * float(o.get("gk", 1.0)))
	m.set_shader_parameter("sun_dir", (o.get("sun", Vector3(0.2, 0.4, -0.9)) as Vector3).normalized())
	m.set_shader_parameter("scale", float(o.get("scale", 0.07)))
	m.set_shader_parameter("flow", o.get("flow", Vector2(0.012, 0.02)))
	return m

## Вертикальная полоса из n отрезков (x −0.5…0.5, y 0…1): шейдер дыма гнёт её по ветру
static func _strip(n: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(1, 1, 1, 1))
	for i in n:
		var y0 := float(i) / n; var y1 := float(i + 1) / n
		for v in [Vector3(-0.5, y0, 0), Vector3(0.5, y0, 0), Vector3(0.5, y1, 0), Vector3(-0.5, y0, 0), Vector3(0.5, y1, 0), Vector3(-0.5, y1, 0)]:
			st.add_vertex(v)
	return st.commit()

static func _quad(xz := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := [Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)]
	if xz: p = [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color(1, 1, 1, 1))
		st.add_vertex(p[i])
	return st.commit()

static func _mm(parent: Node3D, mesh: Mesh, mat: Material, n: int, name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.name = name
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 40.0   # вершины двигает шейдер (билборд, ветер)
	parent.add_child(mi)
	return mi

## Дым из труб: items = [{pos, h (высота столба), w (ширина у трубы), k (плотность)}]; color — hex.
## Экземпляр гасится (hideSmoke) — например, когда дом разрушен.
static func smoke(parent: Node3D, items: Array, color, wind := Vector2(0.45, -0.15)) -> MultiMeshInstance3D:
	var mat := ShaderMaterial.new(); mat.shader = _shader("smoke", SMOKE)
	mat.set_shader_parameter("detail", WorldMat.detail())
	mat.set_shader_parameter("color", _lin(color))
	mat.set_shader_parameter("wind", wind)
	mat.render_priority = 2
	var mi := _mm(parent, _strip(10), mat, items.size(), "Smoke")
	var mm := mi.multimesh
	for i in items.size():
		var it: Dictionary = items[i]
		var w: float = it.get("w", 1.2); var h: float = it.get("h", 9.0)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(w, h, w)), it.pos))
		mm.set_instance_color(i, Color(1, 1, 1, 1))
		mm.set_instance_custom_data(i, Color(randf(), float(it.get("k", 0.55)), 0, 0))
	return mi

static func hideSmoke(mi: MultiMeshInstance3D, i: int, on := false) -> void:
	if mi == null or i < 0 or i >= mi.multimesh.instance_count: return
	var c := mi.multimesh.get_instance_color(i)
	c.a = 1.0 if on else 0.0
	mi.multimesh.set_instance_color(i, c)

## Туман: items = [{pos, sx, sz, yaw, k}] — горизонтальные пятна; color — hex
static func mist(parent: Node3D, items: Array, color) -> MultiMeshInstance3D:
	var mat := ShaderMaterial.new(); mat.shader = _shader("mist", MIST)
	mat.set_shader_parameter("detail", WorldMat.detail())
	mat.set_shader_parameter("color", _lin(color))
	mat.render_priority = 1
	var mi := _mm(parent, _quad(true), mat, items.size(), "Mist")
	var mm := mi.multimesh
	for i in items.size():
		var it: Dictionary = items[i]
		var b := Basis(Vector3.UP, float(it.get("yaw", 0.0))) * Basis.from_scale(Vector3(float(it.sx), 1.0, float(it.sz)))
		mm.set_instance_transform(i, Transform3D(b, it.pos))
		mm.set_instance_color(i, Color(1, 1, 1, 1))
		mm.set_instance_custom_data(i, Color(randf(), float(it.get("k", 0.4)), 0, 0))
	return mi
