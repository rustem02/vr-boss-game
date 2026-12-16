## Порт models.js. Готовые модели (CC0): KayKit Adventurers/Skeletons (Kay Lousberg) и Quaternius
## Ultimate Modular Women/Characters. Скелетные модели заранее «запечены» в жёсткие части тела
## (голова, плечо, предплечье, бедро, голень...), чтобы работало расчленение. Здесь же — расы:
## другие пропорции, цвет кожи, уши, бороды, клыки.
## Данные: res://assets/models/models.bin (байты MODEL_B64) и models_meta.json ({MQ, META}).
## Отличия от JS: точки (pivot, ends, centers) — Vector3 (или null), а не массивы [x,y,z].
class_name Models
extends RefCounted

const BIN_PATH := "res://assets/models/models.bin"
const META_PATH := "res://assets/models/models_meta.json"

static var MQ := 12000.0
static var MODEL_META := {}
static var BUF := PackedByteArray()
static var _loaded := false

# Расы: sL — длина ног, sB — длина тела, wB/wL — ширина тела/ног, sH — размер головы
const RACES := {
	"human": {"name": "Человек", "sL": 1.0, "sB": 1.0, "wB": 1.0, "wL": 1.0, "sH": 1.0, "skins": [null, [235, 180, 140], [150, 100, 70]]},
	"elf": {"name": "Эльф", "sL": 1.14, "sB": 1.04, "wB": 0.86, "wL": 0.88, "sH": 0.94, "skins": [[255, 232, 218], [240, 215, 230]], "ears": true},
	"dwarf": {"name": "Гном", "sL": 0.62, "sB": 0.86, "wB": 1.32, "wL": 1.25, "sH": 1.06, "skins": [[240, 170, 130], [215, 150, 115]], "beard": true},
	"orc": {"name": "Орк", "sL": 1.0, "sB": 1.1, "wB": 1.38, "wL": 1.2, "sH": 0.96, "skins": [[120, 170, 90], [100, 140, 80], [140, 150, 95]], "tusks": true},
	"halfling": {"name": "Полурослик", "sL": 0.66, "sB": 0.78, "wB": 1.0, "wL": 1.0, "sH": 0.92, "skins": [[250, 205, 165], [220, 170, 130]]},
	"demon": {"name": "Демон", "sL": 1.08, "sB": 1.0, "wB": 0.9, "wL": 0.9, "sH": 0.95, "skins": [[200, 122, 180], [180, 106, 164]], "ears": true},   # суккуб-генерал (не выпадает героям)
}
const BODY := ["hips", "torso", "armL", "armR", "foreL", "foreR", "weapon", "offhand"]
const LEGS := ["legL", "legR", "shinL", "shinR"]
const BEARDS := [0x8a4a20, 0xd07a30, 0x505050, 0xe0e0e0, 0x3a2414]
const DEF_PARENT := {"head": "torso", "armL": "torso", "armR": "torso", "foreL": "armL", "foreR": "armR", "shinL": "legL", "shinR": "legR", "weapon": "foreR", "offhand": "foreL"}

static var cache := {}

static func _load() -> void:
	if _loaded: return
	_loaded = true
	if FileAccess.file_exists(BIN_PATH):
		BUF = FileAccess.get_file_as_bytes(BIN_PATH)
	if FileAccess.file_exists(META_PATH):
		var j = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
		if j is Dictionary:
			MQ = float(j.get("MQ", 12000))
			MODEL_META = j.get("META", {})

static func _v(a) -> Vector3:
	if a == null: return Vector3.ZERO
	if a is Vector3: return a
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

## Расовое преобразование точки части k (аналог замыкания raceXform из JS)
static func _xf(ctx: Dictionary, k: String, p: Vector3) -> Vector3:
	var R: Dictionary = ctx.R
	if k in LEGS: return Vector3(p.x * R.wL, p.y * R.sL, p.z * R.wL)
	if k == "head":
		var neck: Vector3 = ctx.neck; var nk: Vector3 = ctx.nk
		return nk + (p - neck) * float(R.sH)
	return _body(ctx, p)

static func _body(ctx: Dictionary, p: Vector3) -> Vector3:
	var R: Dictionary = ctx.R; var hipY: float = ctx.hipY
	return Vector3(p.x * R.wB, hipY * R.sL + (p.y - hipY) * R.sB, p.z * R.wB)

static func _race_ctx(meta: Dictionary, race: String) -> Dictionary:
	var ctx := {"R": RACES[race], "hipY": float(meta.piv.hips[1]), "neck": _v(meta.piv.head)}
	ctx["nk"] = _body(ctx, ctx.neck)
	return ctx

## extra: { weaponItems, offhandItems, key } (items в формате Toon.mergeColored)
## Возвращает { built: {k: {pivot: Vector3|null, parent, geo, outline, proc}}, ends: {k: Vector3|null}, centers: {k: Vector3}, top, hipY }
static func buildModel(id: String, race := "human", skinIdx := 0, extra := {}) -> Dictionary:
	_load()
	var key := "%s|%s|%s|%s" % [id, race, skinIdx, extra.get("key", "")]
	if cache.has(key): return cache[key]
	var meta: Dictionary = MODEL_META[id]
	var R: Dictionary = RACES[race]
	var ctx := _race_ctx(meta, race)
	var skins: Array = R.skins
	var skinTo = skins[skinIdx % skins.size()] if meta.get("skin") != null else null
	var mskin = meta.get("skin")
	var built := {}
	var abs_ := {}
	var piv := func(k: String):
		if meta.piv.get(k) == null: return null
		return _xf(ctx, k if (k in BODY or k in LEGS or k == "head") else "torso", _v(meta.piv[k]))
	var q_model := id.begins_with("q_")
	var ab := BUF
	for P in meta.parts:
		var n: String = P.n
		var pv: Vector3 = piv.call(n)
		var nv := int(P.nv); var ni := int(P.ni)
		var off := int(P.o)
		var qo := off; off += nv * 6
		var co := off; off += nv * 3
		var so := off; off += nv
		if off % 2: off += 1
		var io := off
		var g := Geo.new()
		var src_pos := PackedVector3Array(); src_pos.resize(nv)
		var cl := PackedColorArray(); cl.resize(nv)
		var ap := PackedVector3Array(); ap.resize(nv)
		for i in nv:
			var a := _xf(ctx, n, Vector3(ab.decode_s16(qo + i * 6) / MQ, ab.decode_s16(qo + i * 6 + 2) / MQ, ab.decode_s16(qo + i * 6 + 4) / MQ))
			ap[i] = a
			src_pos[i] = a - pv
			var r := float(ab[co + i * 3]); var gg := float(ab[co + i * 3 + 1]); var b := float(ab[co + i * 3 + 2])
			if ab[so + i] != 0 and skinTo != null:
				r = minf(255, skinTo[0] * r / mskin[0]); gg = minf(255, skinTo[1] * gg / mskin[1]); b = minf(255, skinTo[2] * b / mskin[2])
			if q_model: # реалистичные модели чуть светлее, под общий мультяшный свет
				r = minf(255, r * 1.25 + 12); gg = minf(255, gg * 1.25 + 12); b = minf(255, b * 1.25 + 12)
			cl[i] = Color(r / 255.0, gg / 255.0, b / 255.0).srgb_to_linear()
		g.pos = src_pos; g.col = cl
		var ix := PackedInt32Array(); ix.resize(ni)
		for i in ni: ix[i] = ab.decode_u16(io + i * 2)
		g.idx = ix
		g = g.toNonIndexed(); g.compute_normals()
		built[n] = {"pivot": pv, "parent": P.get("par"), "geo": g}
		abs_[n] = ap
	for k in meta.piv.keys():
		if not built.has(k): built[k] = {"pivot": piv.call(k), "parent": DEF_PARENT.get(k)}
	# расовые детали — на голову
	if built.has("head") and built.head.has("geo") and (R.get("ears", false) or R.get("beard", false) or R.get("tusks", false)):
		var a: PackedVector3Array = abs_.head
		var x0 := 1e9; var x1 := -1e9; var y0 := 1e9; var y1 := -1e9; var z1 := -1e9
		for p in a:
			x0 = minf(x0, p.x); x1 = maxf(x1, p.x); y0 = minf(y0, p.y); y1 = maxf(y1, p.y); z1 = maxf(z1, p.z)
		var pv: Vector3 = built.head.pivot
		var h := y1 - y0; var w := (x1 - x0) / 2; var cx := (x0 + x1) / 2
		var rel := func(x: float, y: float, z: float) -> Array: return [x - pv.x, y - pv.y, z - pv.z]
		var skinHex: int = (int(skinTo[0]) << 16 | int(skinTo[1]) << 8 | int(skinTo[2])) if skinTo != null else 0xffd0b0
		var items := []
		if R.get("ears", false):
			for s in [-1, 1]:
				items.append({"g": Geo.cone(0.035 * h * 3, 0.22 * h * 3 / 2, 4), "c": skinHex, "p": rel.call(cx + s * w * 0.9, y0 + h * 0.42, z1 - 0.15 * h), "r": [0, 0, -s * 1.15]})
		if R.get("beard", false):
			var bc: int = BEARDS[(skinIdx * 7 + id.length()) % BEARDS.size()]
			items.append({"g": Geo.cone(w * 0.55, h * 0.55, 7), "c": bc, "p": rel.call(cx, y0 + h * 0.12, z1 - h * 0.12), "r": [PI + 0.35, 0, 0]})
			items.append({"g": Geo.sphere(w * 0.4, 8, 6), "c": bc, "p": rel.call(cx, y0 + h * 0.3, z1 - h * 0.12), "s": [1.2, 0.6, 0.7]})
		if R.get("tusks", false):
			for s in [-1, 1]:
				items.append({"g": Geo.cone(0.018 * h * 3, 0.06 * h * 3, 5), "c": 0xfff4dc, "p": rel.call(cx + s * w * 0.28, y0 + h * 0.3, z1 - h * 0.02), "r": [-0.3, 0, s * 0.2]})
		var add := Toon.mergeColored(items)
		built.head.geo = Geo.merge([built.head.geo, add])
	# оружие из процедурных деталей (у моделей Quaternius своего оружия нет)
	for pair in [["weapon", extra.get("weaponItems")], ["offhand", extra.get("offhandItems")]]:
		var k: String = pair[0]; var items = pair[1]
		if items and items.size() > 0 and built.has(k) and built[k].get("geo") == null:
			built[k].geo = Toon.mergeColored(items); built[k].proc = true
	var heavy := q_model
	for k in built:
		if built[k].get("geo") != null and not heavy: built[k].outline = Toon.outlineFor(built[k].geo)
	# концы костей для выбора места разреза и центры кусков (в координатах части)
	var loc := func(k: String, p):
		if p == null or not built.has(k) or built[k].pivot == null: return null
		return (p as Vector3) - (built[k].pivot as Vector3)
	var E: Dictionary = meta.ends
	var X := func(k: String, p):
		if p == null: return null
		return _xf(ctx, k, _v(p))
	var ends := {
		"head": loc.call("head", X.call("head", E.get("head"))), "torso": loc.call("torso", built.head.pivot),
		"foreL": loc.call("foreL", X.call("foreL", E.get("foreL"))), "foreR": loc.call("foreR", X.call("foreR", E.get("foreR"))),
		"shinL": loc.call("shinL", X.call("shinL", E.get("shinL"))), "shinR": loc.call("shinR", X.call("shinR", E.get("shinR"))),
	}
	var centers := {}
	for k in built:
		if abs_.has(k):
			var a: PackedVector3Array = abs_[k]
			var s := Vector3.ZERO
			for p in a: s += p
			centers[k] = loc.call(k, s / maxf(1, a.size()))
	var top := 0.0
	for k in abs_:
		for p in abs_[k]: top = maxf(top, p.y)
	var res := {"built": built, "ends": ends, "centers": centers, "top": top, "hipY": built.hips.pivot.y}
	cache[key] = res
	return res

static func hasModel(id) -> bool:
	_load()
	return MODEL_META.has(id)
