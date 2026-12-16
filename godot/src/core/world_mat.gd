## Шейдер окружения в аниме-стиле (модули из Blender: зал, предметы, казармы, комнаты).
## - материал грани закодирован в альфе цвета вершины (см. tools/blender/kit.py, M_*):
##     a < 0.2 — светится своим цветом; a = 0.40 + 0.05·id — материал id; a = 1 — материал по умолчанию (def_mat)
## - детали материала — одна бесшовная текстура assets/tex/detail.png (R камень, G дерево, B металл, A волокно),
##   проекция по главной оси ЛОКАЛЬНОЙ нормали: рисунок «прилипает» к предмету, и у обломков тоже;
## - рельеф из той же текстуры (бамп через производные экрана), гаснет с расстоянием — без мерцания в шлеме;
## - аниме-свет: две ступени с мягкой кромкой, «мазок кисти» по границе тени, холодные лиловые тени,
##   контровой свет, блик у металла/самоцветов/кости;
## - до 8 точечных огней на локацию (жаровни, факелы, горны) с мерцанием огня — WorldMat.setLights().
## Всё в одном проходе, без постобработки: на Quest это 2 выборки текстуры и около сотни операций на пиксель.
class_name WorldMat
extends ShaderMaterial

const MAXL := 8
static var _shader: Shader = null
static var _detail: Texture2D = null
static var _all: Array[WorldMat] = []
static var _lp := PackedVector4Array()
static var _lc := PackedVector4Array()
static var _ln := 0

## Материалы граней (как в kit.py)
const STONE := 0
const WOOD := 1
const IRON := 2
const CLOTH := 3
const BONE := 4
const LEATHER := 5
const FUR := 6
const GEM := 7
const GROUND := 8
const GOLD := 9
const PAPER := 10
const STRAW := 11

const CODE := """
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float def_mat = 0.0;
uniform vec3 emissive = vec3(0.0);
uniform float glow_k = 1.0;
uniform vec4 lp[8];
uniform vec4 lc[8];
uniform int ln = 0;
uniform vec4 scene = vec4(1.0, 1.0, 0.0, 0.0);   // x — рассеянный свет, y — общие огни, z — высота начала тьмы, w — сила тьмы к своду
uniform float scene_h = 12.0;                      // на сколько метров выше z тьма набирает силу
varying vec4 v_col;
varying vec3 v_lp;
varying vec3 v_ln;
varying vec3 v_wp;
varying vec3 v_wn;

// параметры материала: m = маска канала; p = (масштаб, рельеф, пятна цвета, блик); q = (контровой, тон тени, «воск», шум кромки)
void matp(int id, out vec4 m, out vec4 p, out vec4 q) {
	m = vec4(1.0, 0.0, 0.0, 0.0); p = vec4(0.5, 1.0, 0.26, 0.0); q = vec4(0.22, 1.0, 0.0, 0.32);
	if (id == 1) { m = vec4(0.0, 1.0, 0.0, 0.0); p = vec4(0.85, 0.75, 0.42, 0.06); q = vec4(0.25, 1.0, 0.0, 0.3); }
	else if (id == 2) { m = vec4(0.0, 0.0, 1.0, 0.0); p = vec4(1.3, 0.55, 0.24, 0.75); q = vec4(0.5, 0.8, 0.0, 0.18); }
	else if (id == 3) { m = vec4(0.0, 0.0, 0.0, 1.0); p = vec4(2.6, 0.45, 0.22, 0.0); q = vec4(0.42, 1.1, 0.2, 0.35); }
	else if (id == 4) { m = vec4(0.6, 0.4, 0.0, 0.0); p = vec4(1.4, 0.5, 0.26, 0.35); q = vec4(0.45, 0.9, 0.35, 0.22); }
	else if (id == 5) { m = vec4(0.0, 0.0, 0.3, 0.7); p = vec4(1.6, 0.5, 0.28, 0.22); q = vec4(0.4, 1.0, 0.2, 0.3); }
	else if (id == 6) { m = vec4(0.0, 0.0, 0.0, 1.0); p = vec4(1.8, 1.1, 0.5, 0.0); q = vec4(0.7, 1.05, 0.0, 0.55); }
	else if (id == 7) { m = vec4(0.0); p = vec4(1.0, 0.0, 0.0, 1.0); q = vec4(0.85, 0.7, 0.3, 0.05); }
	else if (id == 8) { m = vec4(0.7, 0.0, 0.0, 0.3); p = vec4(0.34, 0.85, 0.5, 0.0); q = vec4(0.12, 1.0, 0.0, 0.4); }
	else if (id == 9) { m = vec4(0.0, 0.0, 1.0, 0.0); p = vec4(0.9, 0.35, 0.18, 1.0); q = vec4(0.6, 0.75, 0.25, 0.12); }
	else if (id == 10) { m = vec4(0.0, 0.0, 0.0, 1.0); p = vec4(1.2, 0.15, 0.2, 0.0); q = vec4(0.3, 1.0, 0.1, 0.25); }
	else if (id == 11) { m = vec4(0.0, 1.0, 0.0, 0.0); p = vec4(2.6, 0.6, 0.45, 0.0); q = vec4(0.4, 1.0, 0.0, 0.4); }
}

// аниме-ступень: тень → свет с мягкой кромкой + узкая полоса «пересвета»
float ramp(float d) { return smoothstep(-0.06, 0.1, d) + 0.1 * smoothstep(0.62, 0.72, d); }

void vertex() {
	v_col = COLOR;
	v_lp = VERTEX;
	v_ln = NORMAL;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float a = v_col.a;
	float glow = 1.0 - smoothstep(0.02, 0.2, a);
	int id = a > 0.98 ? int(def_mat + 0.5) : int(floor((a - 0.40) / 0.05 + 0.5));
	vec4 m; vec4 p; vec4 q;
	matp(clamp(id, 0, 11), m, p, q);

	// проекция по главной оси локальной нормали
	vec3 an = abs(v_ln);
	vec2 uv = an.x > an.y && an.x > an.z ? v_lp.zy : (an.y > an.z ? v_lp.xz : v_lp.xy);
	vec4 dt = texture(detail, uv * p.x);
	float h = dot(dt, m) + (1.0 - dot(m, vec4(1.0))) * 0.5;
	float hm = texture(detail, uv * 0.09 + vec2(0.31, 0.17)).r;     // крупные пятна (непохожесть блоков)

	vec3 base = v_col.rgb;
	base *= 1.0 + (h - 0.5) * p.z * 2.0;
	base *= 1.0 + (hm - 0.5) * 0.4 * (1.0 - glow);

	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 V = cam - v_wp;
	float dist = length(V); V /= max(dist, 1e-4);
	vec3 n = normalize(v_wn);
	if (!FRONT_FACING) n = -n;
	// Рельеф не считаем (бамп по производным экрана в шлеме мерцает и даёт «зерно»):
	// детали материала «нарисованы» в цвете — трещины, волокна, вмятины, как на аниме-фонах.
	float brush = (hm - 0.5) * q.w * 1.6;             // неровная, «рисованная» кромка тени (крупными мазками)

	vec3 sky = mix(g_hemi_ground, g_hemi_sky, 0.5 * n.y + 0.5) * scene.x;
	vec3 tint = mix(vec3(1.0), vec3(0.78, 0.74, 0.92), q.y * 0.6);   // холодные лиловые тени
	vec3 irr = sky * tint;
	vec3 spec = vec3(0.0);
	vec3 rimc = g_hemi_sky * 0.9;
	float gloss = mix(18.0, 90.0, p.w);
	{
		float d = dot(n, g_dir_dir);
		irr += g_dir_col * ramp(d + brush);
		vec3 H = normalize(g_dir_dir + V);
		spec += g_dir_col * smoothstep(0.55, 0.62, pow(max(dot(n, H), 0.0), gloss) * (0.6 + h * 0.8)) * p.w;
		rimc += g_dir_col * 0.35;
	}
	for (int i = 0; i < 8; i++) {
		if (i >= ln) break;
		vec3 L = lp[i].xyz - v_wp; float d = length(L); L /= max(d, 1e-4);
		float x = clamp(d / lp[i].w, 0.0, 1.0);
		float att = (1.0 - x * x); att *= att;
		float fl = 1.0 + lc[i].w * (sin(TIME * 11.0 + float(i) * 3.1) * 0.07 + sin(TIME * 23.0 + float(i) * 1.7) * 0.05);
		vec3 col = lc[i].rgb * att * fl;
		float dl = dot(n, L);
		irr += col * ramp(dl + brush);
		vec3 H = normalize(L + V);
		spec += col * smoothstep(0.55, 0.62, pow(max(dot(n, H), 0.0), gloss) * (0.6 + h * 0.8)) * p.w;
		rimc += col * 0.5;
	}
	// общие огни (центральный свет зала по времени суток, свет комнаты)
	for (int k = 0; k < 2; k++) {
		vec3 P = k == 0 ? g_pl0_pos : g_pl1_pos; vec3 C = k == 0 ? g_pl0_col : g_pl1_col; vec2 par = k == 0 ? g_pl0_par : g_pl1_par;
		vec3 L = P - v_wp; float d = max(length(L), 1e-4); L /= d;
		float att = 1.0 / max(pow(d, par.y), 0.01);
		if (par.x > 0.0) { float qq = clamp(1.0 - pow(d / par.x, 4.0), 0.0, 1.0); att *= qq * qq; }
		float dl = dot(n, L);
		irr += C * att * ramp(dl + brush) * scene.y;
		rimc += C * att * 0.3;
	}
	vec3 c = base * max(irr, vec3(0.0)) * 0.31831;
	// кверху темнее: своды тонут во мраке, огни внизу читаются ярче
	c *= 1.0 - scene.w * smoothstep(scene.z, scene.z + scene_h, v_wp.y);
	// воск/подповерхностный налёт (кость, ткань) — мягкий свет в тени
	c += base * sky * q.z * 0.12;
	c += spec * mix(vec3(1.0), base * 2.0, 0.5) * 0.5;
	float fres = pow(1.0 - max(dot(n, V), 0.0), 3.0);
	c += rimc * base * fres * q.x * 0.9;
	// свечение: руны, трещины, угли, витражи — со своим цветом и лёгкой пульсацией
	float pulse = 0.9 + 0.1 * sin(TIME * 2.2 + dot(v_wp, vec3(0.7, 0.3, 0.5)) * 1.3);
	vec3 gc = v_col.rgb;
	// лава (альфа ≈ 0.01): текучая корка — два слоя шума детали, сдвигаемые во времени
	if (a > 0.004 && a < 0.016) {
		vec2 fu = v_wp.xz * 0.32;
		float n1 = texture(detail, fu + vec2(TIME * 0.031, TIME * 0.019)).r;
		float n2 = texture(detail, fu * 1.9 - vec2(TIME * 0.017, TIME * 0.041)).r;
		float t = n1 * n2 * 2.2;
		gc = mix(gc * 0.42, vec3(1.0, 0.82, 0.34) * 1.25, smoothstep(0.32, 0.8, t));
	}
	c = mix(c, gc * 1.25 * pulse * glow_k, glow);
	c += emissive;
	float f = g_fog.a * smoothstep(g_fog_range.x, g_fog_range.y, dist);
	c = mix(c, g_fog.rgb, f);
	ALBEDO = outc(c);
}
"""

static func code_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = "shader_type spatial;\nrender_mode unshaded, shadows_disabled, specular_disabled, cull_back, blend_mix, depth_draw_opaque, fog_disabled;\n" + MatLib.GLOBALS + MatLib.LIGHT_GLOBALS + CODE
		MatLib._cache["world"] = _shader      # прогрев (warmup.gd) берёт шейдеры из этого кэша
	return _shader

static func detail() -> Texture2D:
	if _detail == null: _detail = load("res://assets/tex/detail.png")
	return _detail

## defMat — материал граней с альфой 1 (старые меши и обломки предметов, собранных в коде)
func _init(defMat := STONE, emis := Color(0, 0, 0)) -> void:
	shader = WorldMat.code_shader()
	set_shader_parameter("detail", WorldMat.detail())
	set_shader_parameter("def_mat", float(defMat))
	set_shader_parameter("emissive", Vector3(emis.r, emis.g, emis.b))
	_apply()
	_all.append(self)

func _apply() -> void:
	set_shader_parameter("lp", _lp)
	set_shader_parameter("lc", _lc)
	set_shader_parameter("ln", _ln)
	set_shader_parameter("scene", _scene)
	set_shader_parameter("scene_h", _sceneH)

static var _scene := Vector4(1, 1, 0, 0)
static var _sceneH := 12.0
## Настроение локации: amb — рассеянный свет, pl — общие огни (центр зала, свет комнаты),
## darkY/darkH/dark — с высоты darkY за darkH метров всё темнеет на долю dark (своды, потолки)
static func setScene(amb := 1.0, pl := 1.0, darkY := 0.0, darkH := 12.0, dark := 0.0) -> void:
	_scene = Vector4(amb, pl, darkY, dark); _sceneH = darkH
	for m in _all:
		if is_instance_valid(m): m._apply()

## Огни локации: [{pos: Vector3, color: hex, energy: float, range: float, flicker: 0..1}], не больше 8 (ближние к центру).
static func setLights(list: Array) -> void:
	_lp = PackedVector4Array(); _lc = PackedVector4Array()
	for i in MAXL:
		if i < list.size():
			var L: Dictionary = list[i]
			var p: Vector3 = L.pos
			var c := T3.col(L.get("color", 0xffa050))
			var e: float = L.get("energy", 6.0)
			_lp.append(Vector4(p.x, p.y, p.z, L.get("range", 8.0)))
			_lc.append(Vector4(c.r * e, c.g * e, c.b * e, L.get("flicker", 1.0)))
		else:
			_lp.append(Vector4(0, -999, 0, 1)); _lc.append(Vector4())
	_ln = mini(list.size(), MAXL)
	for m in _all:
		if is_instance_valid(m): m._apply()
