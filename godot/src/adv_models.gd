## Авантюристы из VRoid: мечник, маг, паладины, ассасины, лекари, колдуны, лучники, новичок и рыцарша. Одеты и нарезаны на жёсткие части в Blender
## (скрипты в папке 3d_models/tools/adventurers, README там же в out/adventurers).
## Модель — GLB с узлом на каждую часть тела (начало узла в суставе, рост 1.3, лицом к +Z, левая сторона +X)
## и JSON с суставами (piv), концами костей (ends) и центрами кусков (centers) — как в models_meta.json.
## У моделей свои текстуры (атлас одежды, кожа, лицо, волосы), поэтому вместо цветов вершин —
## тун-материалы с картой; глаза и волосы — с альфа-отсечением.
## Если папки нет, has() ложно и вместо этих моделей выбираются обычные.
class_name AdvModels
extends RefCounted

const DIR := "res://assets/adventurers/"
# cut — радиус среза для культи (в единицах модели): у этих моделей шея и конечности тоньше, чем у KayKit
const INFO := {
	"adv_swordsman": {"female": false, "bent": ["foreR"], "cut": {"head": 0.05, "torso": 0.105, "armL": 0.05, "armR": 0.045, "foreL": 0.034, "foreR": 0.033, "legL": 0.062, "legR": 0.062, "shinL": 0.037, "shinR": 0.037}},
	"adv_mage": {"female": true, "cut": {"head": 0.052, "torso": 0.105, "armL": 0.042, "armR": 0.042, "foreL": 0.034, "foreR": 0.034, "legL": 0.063, "legR": 0.063, "shinL": 0.034, "shinR": 0.034}},
	"adv_paladin_m": {"female": false, "bent": ["foreR"], "cut": {"head": 0.065, "torso": 0.112, "armL": 0.06, "armR": 0.06, "foreL": 0.033, "foreR": 0.033, "legL": 0.064, "legR": 0.064, "shinL": 0.055, "shinR": 0.055}},
	"adv_paladin_f": {"female": true, "bent": ["foreR"], "cut": {"head": 0.07, "torso": 0.096, "armL": 0.06, "armR": 0.06, "foreL": 0.034, "foreR": 0.034, "legL": 0.066, "legR": 0.066, "shinL": 0.053, "shinR": 0.053}},
	"adv_assassin_m": {"female": false, "bent": ["foreR"], "cut": {"head": 0.045, "torso": 0.125, "armL": 0.066, "armR": 0.072, "foreL": 0.035, "foreR": 0.035, "legL": 0.068, "legR": 0.068, "shinL": 0.047, "shinR": 0.047}},
	"adv_assassin_f": {"female": true, "bent": ["foreR"], "h": 1.63, "cut": {"head": 0.058, "torso": 0.116, "armL": 0.064, "armR": 0.064, "foreL": 0.03, "foreR": 0.03, "legL": 0.064, "legR": 0.064, "shinL": 0.034, "shinR": 0.034}},
	"adv_sorcerer_m": {"female": false, "cut": {"head": 0.045, "torso": 0.09, "armL": 0.042, "armR": 0.042, "foreL": 0.031, "foreR": 0.03, "legL": 0.059, "legR": 0.059, "shinL": 0.035, "shinR": 0.035}},
	"adv_sorcerer_f": {"female": true, "cut": {"head": 0.047, "torso": 0.1, "armL": 0.036, "armR": 0.034, "foreL": 0.027, "foreR": 0.026, "legL": 0.062, "legR": 0.062, "shinL": 0.033, "shinR": 0.033}},
	# у лучников лук — часть offhand в левом кулаке, оружия в правой руке нет; лучница выше из-за ушек (рост 1.3 считан по ним)
	"adv_archer_m": {"female": false, "cut": {"head": 0.06, "torso": 0.105, "armL": 0.065, "armR": 0.065, "foreL": 0.032, "foreR": 0.032, "legL": 0.068, "legR": 0.068, "shinL": 0.038, "shinR": 0.038}},
	"adv_archer_f": {"female": true, "h": 1.71, "cut": {"head": 0.06, "torso": 0.095, "armL": 0.05, "armR": 0.05, "foreL": 0.025, "foreR": 0.025, "legL": 0.062, "legR": 0.062, "shinL": 0.034, "shinR": 0.034}},
	"adv_healer_m": {"female": false, "cut": {"head": 0.045, "torso": 0.115, "armL": 0.06, "armR": 0.06, "foreL": 0.031, "foreR": 0.031, "legL": 0.068, "legR": 0.068, "shinL": 0.045, "shinR": 0.045}},
	"adv_healer_f": {"female": true, "cut": {"head": 0.042, "torso": 0.085, "armL": 0.045, "armR": 0.043, "foreL": 0.026, "foreR": 0.026, "legL": 0.065, "legR": 0.065, "shinL": 0.036, "shinR": 0.036}},
	"adv_novice": {"female": false, "bent": ["foreR"], "cut": {"head": 0.065, "torso": 0.105, "armL": 0.047, "armR": 0.047, "foreL": 0.037, "foreR": 0.036, "legL": 0.072, "legR": 0.072, "shinL": 0.052, "shinR": 0.052}},
	"adv_knight_f": {"female": true, "bent": ["foreR"], "cut": {"head": 0.066, "torso": 0.095, "armL": 0.042, "armR": 0.042, "foreL": 0.03, "foreR": 0.03, "legL": 0.066, "legR": 0.066, "shinL": 0.037, "shinR": 0.037}},
}
static var outline_w := 0.005     # толщина контура (единицы модели); 0 — без контура
static var outline_head := 0.0045
# Контур сдвигается от камеры: у одежды и волос много слоёв ближе толщины контура,
# и без сдвига изнанка внутреннего слоя проступала бы чёрными пятнами сквозь внешний.
const OUTLINE_PUSH := 0.04
# у глаз, бровей и рта контура нет: он лёг бы чёрной каймой поверх лица
const NO_OUTLINE := ["Eye", "FaceMouth", "FaceBrow", "FaceEyeline"]

static var _data := {}   # id -> {meta, parts: {k: {mesh, specs, outline}}}
static var _tried := {}

## ch.mat у этих моделей: вспышка при ударе (ch.mat.emissive = ...) красит все их материалы
class AdvMat extends RefCounted:
	var mats := []
	var base := []   # своё свечение материала (камень меча, кристалл посоха)
	var _e := Color(0, 0, 0)
	var emissive: Color:
		get: return _e
		set(v):
			_e = v
			for i in mats.size(): mats[i].emissive = Color(base[i].r + v.r, base[i].g + v.g, base[i].b + v.b)

static func has(id) -> bool:
	return id is String and INFO.has(id) and _prepare(id) != null

## Загрузить модели заранее (контур считается один раз), чтобы первый враг не дёрнул кадр.
## Заодно создаются все варианты тун-шейдера, которые нужны моделям, — их прогреет Warmup.
static func warm() -> void:
	for id in INFO:
		var D = _prepare(id)
		if D == null: continue
		var am := AdvMat.new()
		var mats := {}
		for k in D.parts:
			for sp in D.parts[k].specs: _mat(sp, mats, am)
	outlineMat(outline_w); outlineMat(outline_head)

static func _prepare(id: String):
	if _data.has(id): return _data[id]
	if _tried.has(id): return null
	_tried[id] = true
	var jp := DIR + id + ".json"
	var gp := DIR + id + ".glb"
	if not FileAccess.file_exists(jp) or not ResourceLoader.exists(gp): return null
	var meta = JSON.parse_string(FileAccess.get_file_as_string(jp))
	if not (meta is Dictionary) or not meta.has("parts") or not meta.has("piv"):
		push_warning("AdvModels: плохой JSON " + jp); return null
	var ps = load(gp)
	if not (ps is PackedScene):
		push_warning("AdvModels: не удалось загрузить " + gp); return null
	var scene: Node = ps.instantiate()
	var parts := {}
	for P in meta.parts:
		var mi := scene.find_child(str(P.node), true, false) as MeshInstance3D
		if mi == null or mi.mesh == null: continue
		var mesh: Mesh = mi.mesh
		var specs := []
		var og := Geo.new()
		for s in mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(s)
			if m == null: m = mesh.surface_get_material(s)
			var sp := _spec(m)
			specs.append(sp)
			if not sp.noOutline: _addOutline(og, mesh.surface_get_arrays(s))
		parts[str(P.n)] = {"mesh": mesh, "specs": specs, "outline": og.smooth() if og.pos.size() > 0 else null}
	scene.free()
	if not parts.has("torso") or not parts.has("head"):
		push_warning("AdvModels: в %s нет частей тела" % gp); return null
	_data[id] = {"meta": meta, "parts": parts}
	return _data[id]

## Что взять из материала, созданного импортом glTF
static func _spec(m: Material) -> Dictionary:
	var nm := m.resource_name if m else ""
	var s := {"key": m.get_instance_id() if m else 0, "name": nm, "color": Color(1, 1, 1), "map": null, "side": 0, "cut": 0.0, "emit": Color(0, 0, 0), "noOutline": false}
	for w in NO_OUTLINE:
		if nm.contains(w): s.noOutline = true
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		s.color = b.albedo_color.srgb_to_linear()
		s.map = b.albedo_texture
		if b.cull_mode == BaseMaterial3D.CULL_DISABLED: s.side = 2
		if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR: s.cut = b.alpha_scissor_threshold
		elif b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: s.cut = 0.3   # полупрозрачные глаза и брови — тоже отсечением, без сортировки
		if b.emission_enabled:
			var e := b.emission.srgb_to_linear() * b.emission_energy_multiplier
			s.emit = Color(e.r, e.g, e.b)
	return s

static func _mat(sp: Dictionary, cache: Dictionary, am: AdvMat) -> ToonMat:
	if cache.has(sp.key): return cache[sp.key]
	var o := {"color": sp.color}
	if sp.map != null: o["map"] = sp.map
	if sp.side: o["side"] = sp.side
	if sp.cut > 0: o["inject"] = {"fragment": "if (a < %.2f) { discard; }" % sp.cut}
	var tm := ToonMat.new(o)
	tm.emissive = sp.emit
	am.mats.append(tm); am.base.append(sp.emit)
	cache[sp.key] = tm
	return tm

static var _olMats := {}
## Контур как Toon.outlineMat, но отодвинутый от камеры на OUTLINE_PUSH (см. выше)
static func outlineMat(w: float) -> ShaderMaterial:
	if _olMats.has(w): return _olMats[w]
	var sh: Shader = MatLib._cache.get("adv_outline")
	if sh == null:
		sh = Shader.new()
		sh.code = """shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, specular_disabled, fog_disabled;
uniform float w = 0.006;
uniform float push = 0.02;
uniform vec4 color = vec4(0.0078, 0.0024, 0.011, 1.0);
void vertex() {
	VERTEX += normalize(NORMAL) * w;
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp.xyz += normalize(vp.xyz) * push;
	POSITION = PROJECTION_MATRIX * vp;
}
void fragment() { ALBEDO = OUTPUT_IS_SRGB ? pow(clamp(color.rgb, 0.0, 1.0), vec3(0.416667)) * 1.055 - 0.055 : color.rgb; }
"""
		MatLib._cache["adv_outline"] = sh   # в общий кэш — его прогреет Warmup
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("w", w)
	m.set_shader_parameter("push", OUTLINE_PUSH)
	m.set_shader_parameter("color", T3.col(0x14081c))
	_olMats[w] = m
	return m

## Треугольники поверхности — в Geo для контура. Обход Godot (по часовой) переводится в обход three.js,
## который ждёт Geo: mesh() перевернёт его обратно.
static func _addOutline(g: Geo, arr: Array) -> void:
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ix = arr[Mesh.ARRAY_INDEX]
	var base := g.pos.size()
	g.pos.append_array(pos)
	if ix == null or (ix as PackedInt32Array).is_empty():
		ix = PackedInt32Array(range(pos.size()))
	var n: int = ix.size() - ix.size() % 3
	for i in range(0, n, 3):
		g.idx.append(base + ix[i]); g.idx.append(base + ix[i + 2]); g.idx.append(base + ix[i + 1])

## Персонаж в формате Characters.Ch: те же части-суставы, что у запечённых моделей
## Characters.animate держит руки в покое разведёнными (z ±0.15) и предплечья согнутыми (x -0.25):
## у низкополигональных моделей это поза по умолчанию, а модели из VRoid одеты уже в своей позе,
## и при таком повороте рукава уходят в торс. Меш, дочерние части, концы костей и центры
## поворачиваются обратно, так что в покое модель стоит как в Blender, а анимация — отклонение от этого.
const REST := {"armL": Vector3(0, 0, 0.15), "armR": Vector3(0, 0, -0.15), "foreL": Vector3(-0.25, 0, 0), "foreR": Vector3(-0.25, 0, 0)}

## bent — части, которые остаются согнутыми, как у остальных моделей (у мечника правое предплечье:
## так меч в покое смотрит вверх-вперёд, а не в лицо игроку)
static func _unrest(k: String, bent := []) -> Basis:
	return Basis.from_euler(REST[k]).inverse() if REST.has(k) and not (k in bent) else Basis.IDENTITY

static func build(_type: String, _cls: String, id: String, _opts := {}) -> Characters.Ch:
	var D = _prepare(id)
	if D == null: return null
	var I: Dictionary = INFO[id]
	var bent: Array = I.get("bent", [])
	var meta: Dictionary = D.meta
	var piv := {}
	for k in meta.piv: piv[k] = T3.v3(meta.piv[k])
	var par_of := {}
	for P in meta.parts: par_of[str(P.n)] = P.get("par")
	var ch := Characters.Ch.new()
	var root := G3.new(); var body := G3.new(); root.add_child(body)
	var parts := {}
	for k in Characters.ORDER:
		var g := G3.new(k)
		parts[k] = g
		if not piv.has(k):
			body.add_child(g); continue
		var par = par_of.get(k, Models.DEF_PARENT.get(k))
		if par != null and parts.has(par) and piv.has(par):
			g.position = _unrest(par, bent) * (piv[k] - piv[par]); parts[par].add_child(g)
		else:
			g.position = piv[k]; body.add_child(g)
	var am := AdvMat.new()
	var mats := {}
	for k in D.parts:
		if not parts.has(k): continue
		var PD: Dictionary = D.parts[k]
		var mi := M3.new()
		mi.mesh = PD.mesh
		mi.name = k + "Mesh"
		for s in PD.specs.size(): mi.set_surface_override_material(s, _mat(PD.specs[s], mats, am))
		var ow: float = outline_head if k == "head" else outline_w
		if PD.outline != null and ow > 0:
			var o := M3.new(PD.outline, outlineMat(ow))
			o.noRaycast = true; o.name = "outline"
			mi.add_child(o)
		mi.basis = _unrest(k, bent)
		parts[k].add_child(mi)
	# оружие и щит повёрнуты вместе с мешем предплечья
	if parts.has("weapon"): parts.weapon.basis = _unrest("foreR", bent)
	if parts.has("offhand"): parts.offhand.basis = _unrest("foreL", bent)
	var shadow := Characters._shadow(0.26)
	root.add_child(shadow)
	# концы костей (для выбора места разреза) — в координатах своей части, как у Models.buildModel
	var E: Dictionary = meta.get("ends", {})
	var loc := func(k: String, p):
		if p == null or not piv.has(k): return null
		return _unrest(k, bent) * (T3.v3(p) - piv[k])
	var ends := {
		"head": loc.call("head", E.get("head")), "torso": loc.call("torso", piv.get("head")),
		"foreL": loc.call("foreL", E.get("foreL")), "foreR": loc.call("foreR", E.get("foreR")),
		"shinL": loc.call("shinL", E.get("shinL")), "shinR": loc.call("shinR", E.get("shinR")),
	}
	var centers := {}
	var C: Dictionary = meta.get("centers", {})
	for k in C: centers[k] = _unrest(str(k), bent) * T3.v3(C[k])
	ch.root = root; ch.body = body; ch.parts = parts; ch.mat = am; ch.face = null; ch.shadow = shadow
	ch.variant = id; ch.race = "human"; ch.raceName = Models.RACES.human.name
	ch.ends = ends; ch.centers = centers; ch.top = float(meta.get("height", 1.3))
	ch.female = I.female; ch.undead = false; ch.baked = true
	ch.cutR = I.cut
	ch.realH = realHeight(I)
	return ch

## Рост в метрах: игрок около 1.8, герои на голову ниже — парни в среднем 1.68, девушки 1.60, с разбросом.
## INFO.h — свой средний рост модели (у ассасинши высота модели считана по капюшону, он выше макушки)
const H_MALE := 1.68
const H_FEMALE := 1.60
static func realHeight(I: Dictionary) -> float:
	var mean: float = I.get("h", H_FEMALE if I.female else H_MALE)
	return mean + clampf(randfn(0.0, 0.025), -0.06, 0.06)
