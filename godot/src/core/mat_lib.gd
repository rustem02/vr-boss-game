## Генерация шейдеров для материалов в духе three.js (тун, basic, контур).
## Все цвета в материалах ЛИНЕЙНЫЕ (как THREE.Color), текстуры sRGB.
## Свет и туман — глобальные uniform'ы (см. Lights).
class_name MatLib
extends RefCounted

static var _cache := {}

const GLOBALS := """

vec3 s2l(vec3 c) { return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045))); }
vec3 l2s(vec3 c) { c = clamp(c, vec3(0.0), vec3(1.0)); return mix(pow(c, vec3(0.416667)) * 1.055 - vec3(0.055), c * 12.92, lessThan(c, vec3(0.0031308))); }
vec3 outc(vec3 c) { return OUTPUT_IS_SRGB ? l2s(c) : c; }
global uniform vec4 g_fog;        // rgb = цвет тумана (линейный), a = вкл
global uniform vec2 g_fog_range;  // near, far
"""
const LIGHT_GLOBALS := """
global uniform vec3 g_hemi_sky;
global uniform vec3 g_hemi_ground;
global uniform vec3 g_dir_dir;
global uniform vec3 g_dir_col;
global uniform vec3 g_pl0_pos;
global uniform vec3 g_pl0_col;
global uniform vec2 g_pl0_par;
global uniform vec3 g_pl1_pos;
global uniform vec3 g_pl1_col;
global uniform vec2 g_pl1_par;
"""

static func _modes(o: Dictionary) -> String:
	var m := ["unshaded", "shadows_disabled", "specular_disabled"]
	match int(o.get("side", 0)):
		0: m.append("cull_back")
		1: m.append("cull_front")
		_: m.append("cull_disabled")
	if o.get("additive", false): m.append("blend_add")
	else: m.append("blend_mix")
	if not o.get("depthWrite", true): m.append("depth_draw_never")
	elif o.get("transparent", false): m.append("depth_draw_always")
	else: m.append("depth_draw_opaque")
	if not o.get("depthTest", true): m.append("depth_test_disabled")
	if not o.get("fog", true) or true: m.append("fog_disabled")
	return "render_mode " + ", ".join(m) + ";\n"

## Вставки кода в шейдер: opts.inject = {uniforms = "...", vertex = "...", fragment = "..."}.
## В fragment доступны: vec3 c (линейный цвет до тумана), float a (альфа), v_lp (локальная позиция),
## v_wp (мировая позиция), v_wn (мировая нормаль), UV, TIME. Можно делать discard.
static func _inj(o: Dictionary, k: String) -> String:
	var d = o.get("inject")
	if d is Dictionary: return "\n" + str(d.get(k, "")) + "\n"
	return ""

static func _key(kind: String, o: Dictionary) -> String:
	var ks := o.keys(); ks.sort()
	var s := kind
	for k in ks: s += "|" + str(k) + "=" + str(o[k])
	return s

static func _vertex_common(o: Dictionary) -> String:
	var s := ""
	if o.get("billboard", false):
		s += """
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	float cr = cos(rotation); float sr = sin(rotation);
	VERTEX.xy = vec2(VERTEX.x * cr - VERTEX.y * sr, VERTEX.x * sr + VERTEX.y * cr);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
"""
	if o.get("polygonOffset", false) or o.get("billboard", false):
		s += """
	vec4 vp_ = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp_.xyz -= normalize(vp_.xyz) * poly_offset;
	POSITION = PROJECTION_MATRIX * vp_;
"""
	return s

## Basic: MeshBasicMaterial. opts: transparent, additive, side(0 front,1 back,2 double), depthWrite, depthTest, fog, vertexColors, polygonOffset, billboard, alphaTest
static func basic_shader(o: Dictionary) -> Shader:
	var key := _key("basic", o)
	if _cache.has(key): return _cache[key]
	var vc: bool = o.get("vertexColors", false)
	var code := "shader_type spatial;\n" + _modes(o) + GLOBALS + """
uniform vec4 color = vec4(1.0);
uniform float opacity = 1.0;
uniform float alpha_test = 0.0;
uniform float poly_offset = 0.0;
uniform float rotation = 0.0;
uniform float use_fog = 1.0;
uniform sampler2D map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 uv_xform = vec4(1.0, 1.0, 0.0, 0.0);
uniform float map_premul = 0.0;
varying vec4 v_col;
varying vec3 v_lp;
varying vec3 v_wp;
varying vec3 v_wn;
""" + _inj(o, "uniforms") + """
void vertex() {
	UV = UV * uv_xform.xy + uv_xform.zw;
	v_col = COLOR;
	v_lp = VERTEX;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
""" + _inj(o, "vertex") + _vertex_common(o) + """
}
void fragment() {
	vec4 tex = texture(map, UV);
	if (map_premul > 0.5 && tex.a > 0.002) tex.rgb /= tex.a;
	tex.rgb = s2l(tex.rgb);
	vec3 c = color.rgb * tex.rgb""" + (" * v_col.rgb" if vc else "") + """;
	float a = opacity * tex.a""" + (" * v_col.a" if vc else "") + """;
""" + _inj(o, "fragment") + """
	float f = g_fog.a * use_fog * smoothstep(g_fog_range.x, g_fog_range.y, -VERTEX.z);
	c = mix(c, g_fog.rgb, f);
	ALBEDO = outc(c);
"""
	if o.get("transparent", false) or o.get("additive", false):
		code += "	ALPHA = a;\n"
	if o.get("alphaTest", false):
		code += "	if (a < alpha_test) { discard; }\n"
	code += "}\n"
	var sh := Shader.new(); sh.code = code
	_cache[key] = sh
	return sh

## Toon: MeshToonMaterial с 3 ступенями света (как gradientMap в toon.js)
static func toon_shader(o: Dictionary) -> Shader:
	var key := _key("toon", o)
	if _cache.has(key): return _cache[key]
	var vc: bool = o.get("vertexColors", false)
	var code := "shader_type spatial;\n" + _modes(o) + GLOBALS + LIGHT_GLOBALS + """
uniform vec4 color = vec4(1.0);
uniform vec3 emissive = vec3(0.0);
uniform float opacity = 1.0;
uniform float poly_offset = 0.0;
uniform float rotation = 0.0;
uniform float use_fog = 1.0;
uniform sampler2D map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 uv_xform = vec4(1.0, 1.0, 0.0, 0.0);
uniform float map_premul = 0.0;
varying vec3 v_wn;
varying vec3 v_wp;
varying vec4 v_col;
varying vec3 v_lp;
""" + _inj(o, "uniforms") + """
float grad(float d) { float c = d * 0.5 + 0.5; return c < 0.33333 ? 0.35294 : (c < 0.66667 ? 0.68627 : 1.0); }
vec3 plight(vec3 n, vec3 lp, vec3 lc, vec2 par) {
	vec3 L = lp - v_wp; float d = max(length(L), 1e-4);
	float att = 1.0 / max(pow(d, par.y), 0.01);
	if (par.x > 0.0) { float q = clamp(1.0 - pow(d / par.x, 4.0), 0.0, 1.0); att *= q * q; }
	return lc * att * grad(dot(n, L / d));
}
void vertex() {
	UV = UV * uv_xform.xy + uv_xform.zw;
	v_wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_col = COLOR;
	v_lp = VERTEX;
""" + _inj(o, "vertex") + _vertex_common(o) + """
}
void fragment() {
	vec3 n = normalize(v_wn);
	if (!FRONT_FACING) n = -n;
	vec4 tex = texture(map, UV);
	if (map_premul > 0.5 && tex.a > 0.002) tex.rgb /= tex.a;
	tex.rgb = s2l(tex.rgb);
	vec3 base = color.rgb * tex.rgb""" + (" * v_col.rgb" if vc else "") + """;
	vec3 irr = mix(g_hemi_ground, g_hemi_sky, 0.5 * n.y + 0.5);
	irr += g_dir_col * grad(dot(n, g_dir_dir));
	irr += plight(n, g_pl0_pos, g_pl0_col, g_pl0_par);
	irr += plight(n, g_pl1_pos, g_pl1_col, g_pl1_par);
	vec3 c = base * irr * 0.31831 + emissive;
	float a = opacity * tex.a""" + (" * v_col.a" if vc else "") + """;
""" + _inj(o, "fragment") + """
	float f = g_fog.a * use_fog * smoothstep(g_fog_range.x, g_fog_range.y, -VERTEX.z);
	c = mix(c, g_fog.rgb, f);
	ALBEDO = outc(c);
"""
	if o.get("transparent", false):
		code += "	ALPHA = a;\n"
	code += "}\n"
	var sh := Shader.new(); sh.code = code
	_cache[key] = sh
	return sh

## Контур (inverted hull): сдвиг вдоль нормали, рисуются задние грани
static func outline_shader(skinned := false) -> Shader:
	var key := "outline"
	if _cache.has(key): return _cache[key]
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, specular_disabled, fog_disabled;
uniform float w = 0.012;
uniform vec4 color = vec4(0.0078, 0.0024, 0.011, 1.0);
void vertex() { VERTEX += normalize(NORMAL) * w; }
void fragment() { ALBEDO = OUTPUT_IS_SRGB ? pow(clamp(color.rgb, 0.0, 1.0), vec3(0.416667)) * 1.055 - 0.055 : color.rgb; }
"""
	_cache[key] = sh
	return sh

## Точки-спрайты для MultiMesh (порт THREE.Points): позиция = origin инстанса,
## INSTANCE_CUSTOM.x = размер (м), COLOR инстанса = цвет и прозрачность.
static func points_shader(additive := true, fog := true) -> Shader:
	var key := "points|%s|%s" % [additive, fog]
	if _cache.has(key): return _cache[key]
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, " + ("blend_add" if additive else "blend_mix") + ";\n" + GLOBALS + """
uniform sampler2D map : filter_linear_mipmap, hint_default_white;
uniform float use_fog = %s;
uniform float size_mul = 1.0;
uniform float map_premul = 0.0;
varying vec4 v_col;
void vertex() {
	v_col = COLOR;
	vec4 c = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float s = INSTANCE_CUSTOM.x * size_mul;
	c.xy += VERTEX.xy * s;
	POSITION = PROJECTION_MATRIX * c;
}
void fragment() {
	vec4 t = texture(map, UV);
	if (map_premul > 0.5 && t.a > 0.002) t.rgb /= t.a;
	t.rgb = s2l(t.rgb);
	vec3 col = v_col.rgb * t.rgb;
	float f = g_fog.a * use_fog * smoothstep(g_fog_range.x, g_fog_range.y, -VERTEX.z);
	col = mix(col, g_fog.rgb, f);
	ALBEDO = outc(col);
	ALPHA = v_col.a * t.a;
}
""" % ("1.0" if fog else "0.0")
	_cache[key] = sh
	return sh
