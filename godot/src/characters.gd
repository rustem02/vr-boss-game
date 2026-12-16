## Порт characters.js. Процедурные аниме-персонажи (чиби-пропорции): большие глаза, острые пряди
## волос, контуры; плюс готовые «запечённые» модели из Models.
## buildCharacter возвращает Characters.Ch (поля как у объекта из JS: root, body, parts, mat, face,
## shadow, setFace(m), variant, race, raceName, ends, centers, top, female, undead, baked;
## у существ ещё creature, tick, color, len, fly, mats — см. Creatures.CreatureCh).
## ch.mat.emissive = Color(r, g, b) — вместо JS ch.mat.emissive.setRGB(r, g, b).
## ch.tick(dt, st, dead) есть у всех (у людей ничего не делает).
class_name Characters
extends RefCounted

## Объект персонажа (в JS — литерал объекта)
class Ch extends RefCounted:
	var root: Node3D
	var body: Node3D
	var parts := {}
	var mat = null
	var face = null
	var shadow = null
	var variant = null
	var race := "human"
	var raceName := ""
	var ends = null
	var centers = null
	var top := 1.32
	var female := false
	var undead := false
	var baked := false
	var cutR = null # {часть: радиус культи}, если у модели он свой (AdvModels); иначе Gore.PIECE
	var realH := 0.0 # рост в метрах (AdvModels): враг масштабируется к нему, а не к общим 0.66
	var creature = null
	var color = null
	var len := 0.0
	var fly := 0.0
	var mats := []
	var userData := {}
	var _faceOf = null # Callable(mood) -> Texture2D
	var _mood := "normal"

	func setFace(m: String) -> void:
		if _faceOf == null or face == null: return
		if m == _mood: return
		_mood = m
		face.material.map = _faceOf.call(m)

	func tick(_dt: float, _st, _dead := false) -> void:
		pass

const TYPES := {
	"warrior": {"name": "Воин", "hp": 60, "speed": 1.7, "hair": 0x7a4020, "eye": "#d08020", "skin": 0xffe0c8, "cloth": 0xc83040, "cloth2": 0x9aa4b8, "hairStyle": "spiky"},
	"archer": {"name": "Лучница", "hp": 40, "speed": 1.9, "hair": 0xf0d060, "eye": "#30a050", "skin": 0xffe4cc, "cloth": 0x3a9a50, "cloth2": 0x6a4a2a, "hairStyle": "pony"},
	"mage": {"name": "Маг", "hp": 45, "speed": 1.5, "hair": 0xd8d8f0, "eye": "#3070e0", "skin": 0xffe0c8, "cloth": 0x2a50c0, "cloth2": 0xf0c040, "hairStyle": "hat"},
	"priest": {"name": "Жрица", "hp": 50, "speed": 1.5, "hair": 0xff90c0, "eye": "#e04090", "skin": 0xffe6d4, "cloth": 0xf8f4ff, "cloth2": 0xe0b040, "hairStyle": "long"},
	"skeleton": {"name": "Скелет", "cls": "warrior", "hp": 40, "speed": 1.6, "models": ["skel_warrior", "skel_minion"], "undead": true},
	"skelarcher": {"name": "Скелет-арбалетчик", "cls": "archer", "hp": 32, "speed": 1.6, "models": ["skel_rogue"], "undead": true},
	"skelmage": {"name": "Скелет-колдун", "cls": "mage", "hp": 36, "speed": 1.4, "models": ["skel_mage"], "undead": true},
	"wolf": {"name": "Волк", "cls": "warrior", "hp": 34, "speed": 3.4, "creature": "wolf", "len": 1.7},
	"spider": {"name": "Паук", "cls": "warrior", "hp": 30, "speed": 2.4, "creature": "spider", "len": 1.5},
	"rat": {"name": "Гигантская крыса", "cls": "warrior", "hp": 14, "speed": 3.0, "creature": "rat", "len": 1.3},
	"wasp": {"name": "Оса", "cls": "warrior", "hp": 16, "speed": 2.6, "creature": "wasp", "len": 0.9, "fly": 1.1},
	"hero": {"name": "Герой пророчества", "hp": 900, "speed": 4.2, "hair": 0xffe060, "eye": "#20a0ff", "skin": 0xffe6d0, "cloth": 0xf4f6ff, "cloth2": 0xffc020, "hairStyle": "hero"},
}
# Варианты внешности: у каждого класса несколько причёсок и расцветок, отряд выглядит разношёрстно.
const VARIANTS := {
	"warrior": [{}, {"hair": 0x202028, "eye": "#c03030", "cloth": 0x3050b0, "hairStyle": "short", "helm": true}, {"hair": 0xe06020, "eye": "#e0a020", "cloth": 0x407040, "hairStyle": "spiky", "band": 0xf0f0f0}],
	"archer": [{}, {"hair": 0x6a3a20, "eye": "#a06020", "cloth": 0x2a6a70, "hairStyle": "twin"}, {"hair": 0x60c070, "eye": "#208060", "cloth": 0x8a3a6a, "hairStyle": "pony", "hood": true}],
	"mage": [{}, {"hair": 0x9040c0, "eye": "#c040e0", "cloth": 0x6a2a2a, "cloth2": 0xe0a030, "hairStyle": "hat"}, {"hair": 0x203060, "eye": "#40c0e0", "cloth": 0x203a5a, "cloth2": 0xc0c0e0, "hairStyle": "hood"}],
	"priest": [{}, {"hair": 0x80b0ff, "eye": "#4060e0", "cloth": 0xfff4e0, "cloth2": 0x60a0e0, "hairStyle": "veil"}, {"hair": 0xf0e0a0, "eye": "#a07020", "cloth": 0xf0f0ff, "cloth2": 0xe06080, "hairStyle": "twin"}],
	"hero": [{}],
}

static func variantOf(type: String, v) -> Dictionary:
	var t: Dictionary = TYPES[type].duplicate()
	var vl: Array = VARIANTS.get(type, [])
	if v != null and int(v) >= 0 and int(v) < vl.size(): t.merge(vl[int(v)], true)
	return t

# Готовые модели для классов (proc — свои процедурные аниме-персонажи).
# adv_* — авантюристы из VRoid (AdvModels): мечник, паладины, ассасины, новичок и рыцарша — бойцы ближнего боя,
# лучник и лучница — лучники, маг, колдун и колдунья — маги, лекари и паладинша — жрецы-целители.
# Без файлов в assets/adventurers они не выбираются.
const MODEL_POOL := {
	"warrior": ["knight_a", "knight_b", "barb_a", "barb_b", "rogue_h", "q_soldier_f", "q_adv_m", "proc",
		"adv_swordsman", "adv_paladin_m", "adv_paladin_f", "adv_assassin_m", "adv_assassin_f", "adv_novice", "adv_knight_f"],
	"archer": ["rogue_a", "rogue_a", "q_medieval", "proc", "adv_archer_m", "adv_archer_f"],
	"mage": ["mage_a", "mage_b", "q_witch", "proc", "adv_mage", "adv_mage", "adv_sorcerer_m", "adv_sorcerer_f"],
	"priest": ["proc", "adv_paladin_f", "adv_healer_m", "adv_healer_f"],
}
const RACE_W := [["human", 4.0], ["elf", 1.5], ["dwarf", 1.5], ["orc", 1.5], ["halfling", 1.2]]

static func pickRace(onlyTall: bool) -> String:
	var list: Array = RACE_W.slice(0, 2) if onlyTall else RACE_W
	var tot := 0.0
	for e in list: tot += e[1]
	var t := randf() * tot
	for e in list:
		t -= e[1]
		if t <= 0: return e[0]
	return "human"

# ---------- геометрия (сокращения G из JS) ----------
static func _sph(r: float, w := 16, h := 12) -> Geo: return Geo.sphere(r, w, h)
static func _cap(r: float, l: float) -> Geo: return Geo.capsule(r, l, 4, 10)
static func _box(x: float, y: float, z: float) -> Geo: return Geo.box(x, y, z)
static func _cone(r: float, h: float, s := 8) -> Geo: return Geo.cone(r, h, s)
static func _cyl(a: float, b: float, h: float, s := 10) -> Geo: return Geo.cylinder(a, b, h, s)
static func _tor(r: float, t: float, a := TAU) -> Geo: return Geo.torus(r, t, 6, 16, a)

# ---------- лица ----------
static func faceTexture(eye: String, opts := {}) -> Texture2D:
	return Toon.canvasTex(256, 256, func(c, _w, _h): _drawFace(c, eye, opts))

static func _drawFace(c, eye: String, opts: Dictionary) -> void:
	if opts.get("mood") == "dead":
		deadFace(c); return
	var scared: bool = opts.get("mood") == "scared"
	var angry: bool = opts.get("angry", false)
	var drawEye := func(cx: float, flip: float) -> void:
		if scared:
			# испуг: маленькие дрожащие зрачки, брови домиком, слеза
			c.save(); c.translate(cx, 132)
			c.fillStyle = "#fff"; c.beginPath(); c.ellipse(0, 0, 30, 40, 0, 0, 7); c.fill()
			c.fillStyle = eye; c.beginPath(); c.ellipse(flip * 3, 6, 11, 15, 0, 0, 7); c.fill()
			c.fillStyle = "#100818"; c.beginPath(); c.ellipse(flip * 3, 7, 5, 7, 0, 0, 7); c.fill()
			c.fillStyle = "#fff"; c.beginPath(); c.arc(flip * 3 - 3, 1, 3, 0, 7); c.fill()
			c.strokeStyle = "#1a0a20"; c.lineWidth = 6; c.lineCap = "round"
			c.beginPath(); c.ellipse(0, 0, 31, 41, 0, PI * 1.1, PI * 1.9); c.stroke()
			c.fillStyle = "rgba(120,200,255,0.9)"; c.beginPath(); c.moveTo(flip * 20, 36); c.quadraticCurveTo(flip * 30, 60, flip * 20, 66); c.quadraticCurveTo(flip * 10, 60, flip * 20, 36); c.fill()
			c.restore()
			c.strokeStyle = "#3a2030"; c.lineWidth = 6; c.beginPath(); c.moveTo(cx - 26 * flip, 84); c.lineTo(cx + 20 * flip, 70); c.stroke()
			return
		c.save(); c.translate(cx, 132)
		c.fillStyle = "#fff"; c.beginPath(); c.ellipse(0, 0, 30, 38, 0, 0, 7); c.fill()
		var g = c.createLinearGradient(0, -34, 0, 34); g.addColorStop(0, "#1a1030"); g.addColorStop(0.45, eye); g.addColorStop(1, "#ffffff")
		c.fillStyle = g; c.beginPath(); c.ellipse(flip * 2, 4, 22, 32, 0, 0, 7); c.fill()
		c.fillStyle = "#100818"; c.beginPath(); c.ellipse(flip * 2, 6, 10, 15, 0, 0, 7); c.fill()
		c.fillStyle = "#fff"; c.beginPath(); c.ellipse(-8 + flip * 2, -10, 8, 10, 0, 0, 7); c.fill()
		c.beginPath(); c.arc(8 + flip * 2, 14, 4, 0, 7); c.fill()
		if opts.get("star", false):
			c.fillStyle = "#fffbd0"; c.beginPath()
			for i in 8:
				var r := 3.0 if i % 2 else 9.0
				var a := i / 8.0 * PI * 2
				c.lineTo(flip * 2 + cos(a) * r, 2 + sin(a) * r)
			c.fill()
		c.strokeStyle = "#1a0a20"; c.lineWidth = 7; c.lineCap = "round"
		c.beginPath(); c.ellipse(0, 0, 31, 39, 0, PI * 1.08, PI * 1.92); c.stroke()
		c.lineWidth = 5; c.beginPath(); c.moveTo(-34 * flip, -24); c.lineTo(-44 * flip, -34); c.stroke()
		c.restore()
		# бровь
		c.strokeStyle = "#3a2030"; c.lineWidth = 6; c.beginPath()
		if angry:
			c.moveTo(cx - 28 * flip, 72); c.lineTo(cx + 22 * flip, 84)
		else:
			c.moveTo(cx - 26, 80); c.quadraticCurveTo(cx, 70, cx + 26, 80)
		c.stroke()
	drawEye.call(84.0, 1.0); drawEye.call(172.0, -1.0)
	c.fillStyle = "rgba(255,110,140,0.45)"
	c.beginPath(); c.ellipse(52, 184, 22, 9, 0, 0, 7); c.fill()
	c.beginPath(); c.ellipse(204, 184, 22, 9, 0, 0, 7); c.fill()
	c.strokeStyle = "#6a2030"; c.lineWidth = 4; c.lineCap = "round"
	c.beginPath()
	if scared:
		c.fillStyle = "#5a1828"; c.ellipse(128, 206, 12, 15, 0, 0, 7); c.fill(); c.stroke()
	elif angry:
		c.moveTo(116, 208); c.lineTo(140, 204); c.stroke()
	else:
		c.arc(128, 196, 10, 0.2, PI - 0.2); c.stroke()
	if scared:
		c.fillStyle = "rgba(140,210,255,0.85)"; c.beginPath(); c.moveTo(222, 40); c.quadraticCurveTo(240, 72, 222, 80); c.quadraticCurveTo(204, 72, 222, 40); c.fill()

# глаза-крестики и высунутый язык
static func deadFace(c) -> void:
	c.strokeStyle = "#1a0a20"; c.lineWidth = 9; c.lineCap = "round"
	for cx in [84.0, 172.0]:
		c.beginPath(); c.moveTo(cx - 20, 112); c.lineTo(cx + 20, 152); c.moveTo(cx + 20, 112); c.lineTo(cx - 20, 152); c.stroke()
	c.lineWidth = 5; c.beginPath(); c.moveTo(108, 200); c.quadraticCurveTo(128, 192, 148, 200); c.stroke()
	c.fillStyle = "#ff7090"; c.beginPath(); c.ellipse(136, 210, 10, 13, 0.2, 0, PI); c.fill()

static var _faceGeo: Geo = null
static func faceGeo() -> Geo:
	if _faceGeo == null: _faceGeo = Geo.sphere(0.251, 24, 16, PI / 2 - 0.75, 1.5, PI / 2 - 0.62, 1.05)
	return _faceGeo
static var faceTexCache := {}

# ---------- причёски ----------
static func hairItems(t: Dictionary) -> Array:
	var H: int = t.hair
	var items := []
	var hs: String = t.get("hairStyle", "")
	# "шапка" волос
	items.append({"g": Geo.sphere(0.262, 16, 10, 0, PI * 2, 0, PI * 0.56), "c": H, "p": [0, 0.235, -0.01], "r": [-0.55, 0, 0]})
	# чёлка — острые пряди вниз по лбу
	for e in [[-0.14, 0.3], [-0.05, 0.1], [0.05, -0.1], [0.14, -0.3]]:
		items.append({"g": _cone(0.065, 0.2, 6), "c": H, "p": [e[0], 0.33, 0.19], "r": [PI - 0.5, 0, e[1]]})
	if hs == "spiky" or hs == "hero":
		var n := 9 if hs == "hero" else 7
		for i in n:
			var a := (float(i) / (n - 1) - 0.5) * 2.6
			items.append({"g": _cone(0.08, 0.32, 6), "c": H, "p": [sin(a) * 0.2, 0.42 + cos(a) * 0.05, -0.1 - cos(a) * 0.06], "r": [-0.9 + absf(a) * 0.1, 0, -a * 0.8]})
		if hs == "hero": items.append({"g": _cone(0.05, 0.3, 5), "c": H, "p": [0.02, 0.56, 0.08], "r": [0.5, 0, -0.3]}) # антенна-прядь
	if hs == "pony":
		items.append({"g": _cone(0.1, 0.55, 8), "c": H, "p": [0, 0.2, -0.32], "r": [-2.4, 0, 0]})
		items.append({"g": _sph(0.06), "c": 0xe04060, "p": [0, 0.32, -0.25]})
	if hs == "long":
		items.append({"g": _box(0.46, 0.55, 0.12), "c": H, "p": [0, 0.08, -0.17]})
		for x in [-0.2, 0.2]: items.append({"g": _cone(0.07, 0.45, 6), "c": H, "p": [x, 0.05, 0.05], "r": [PI, 0, 0]})
	# пряди у висков есть у всех — так голова читается как аниме-причёска
	for x in [-0.22, 0.22]: items.append({"g": _cone(0.055, 0.28, 5), "c": H, "p": [x, 0.17, 0.08], "r": [PI, 0, -0.15 if x > 0 else 0.15]})
	if hs == "short":
		for i in 5:
			var a := (i / 4.0 - 0.5) * 2
			items.append({"g": _cone(0.07, 0.18, 5), "c": H, "p": [sin(a) * 0.18, 0.4, -0.12 - cos(a) * 0.04], "r": [-1.2, 0, -a * 0.6]})
	if hs == "twin":
		for x in [-0.27, 0.27]:
			items.append({"g": _sph(0.06), "c": 0xe04060, "p": [x * 0.9, 0.36, -0.08]})
			items.append({"g": _cone(0.085, 0.5, 7), "c": H, "p": [x * 1.12, 0.1, -0.1], "r": [PI - 0.15, 0, -0.35 if x > 0 else 0.35]})
	if hs == "veil" or t.get("hood", false) or hs == "hood":
		var col: int = t.cloth2 if hs == "veil" else t.cloth
		items.append({"g": Geo.sphere(0.29, 16, 10, PI * 0.85, PI * 1.3, 0, PI * 0.62), "c": col, "p": [0, 0.22, -0.02], "r": [-0.15, 0, 0]})
		items.append({"g": _box(0.44, 0.5, 0.06), "c": col, "p": [0, 0.02, -0.22], "r": [0.15, 0, 0]})
	if t.get("helm", false):
		items.append({"g": Geo.sphere(0.275, 16, 10, 0, PI * 2, 0, PI * 0.42), "c": 0xb8c0d0, "p": [0, 0.25, -0.02], "r": [-0.4, 0, 0]})
		items.append({"g": _cone(0.04, 0.22, 5), "c": 0xe0b040, "p": [0, 0.55, -0.08], "r": [-0.3, 0, 0]})
	if t.get("band") != null: items.append({"g": _tor(0.255, 0.022), "c": t.band, "p": [0, 0.31, 0.01], "r": [PI / 2 - 0.3, 0, 0]})
	# хохолок-«антенна»
	if hs != "hat" and hs != "hood" and hs != "veil" and not t.get("helm", false):
		items.append({"g": _cone(0.03, 0.2, 4), "c": H, "p": [0.03, 0.52, 0.02], "r": [0.7, 0, -0.4]})
	if hs == "hat":
		items.append({"g": _cyl(0.42, 0.42, 0.04, 16), "c": t.cloth, "p": [0, 0.4, 0]})
		items.append({"g": _cone(0.24, 0.6, 12), "c": t.cloth, "p": [0, 0.68, -0.05], "r": [-0.35, 0, 0]})
		items.append({"g": _cyl(0.25, 0.25, 0.06, 14), "c": t.cloth2, "p": [0, 0.45, 0]})
	return items

# ---------- тело ----------
static func bodySpec(type: String, v = 0) -> Dictionary:
	var t := variantOf(type, v)
	var S: int = t.get("skin", 0xffe0c8); var C: int = t.get("cloth", 0xc83040); var C2: int = t.get("cloth2", 0x9aa4b8)
	var boot := 0x4a3020
	var robe := type == "priest" or type == "mage"
	var legC: int = C if robe else 0x3a3050
	var head_items: Array = [{"g": _sph(0.245, 18, 14), "c": S, "p": [0, 0.22, 0]}, {"g": _cyl(0.05, 0.06, 0.1), "c": S, "p": [0, 0.03, 0]}]
	head_items.append_array(hairItems(t) if t.has("hair") else [])
	var spec := {
		"hips": {"pivot": [0, 0.45, 0], "items": [{"g": _cap(0.15, 0.08), "c": C, "p": [0, 0, 0]}]},
		"torso": {"pivot": [0, 0.45, 0], "items": [
			{"g": _cap(0.155, 0.2), "c": C, "p": [0, 0.2, 0]},
			{"g": _cyl(0.165, 0.165, 0.06, 12), "c": 0x5a3a20, "p": [0, 0.06, 0]},
		]},
		"head": {"pivot": [0, 0.82, 0], "parent": "torso", "items": head_items},
		# руки и ноги из двух сегментов: плечо + предплечье с кистью, бедро + голень с сапогом
		"armL": {"pivot": [0.2, 0.76, 0], "parent": "torso", "items": [{"g": _cap(0.056, 0.08), "c": C, "p": [0, -0.075, 0]}]},
		"armR": {"pivot": [-0.2, 0.76, 0], "parent": "torso", "items": [{"g": _cap(0.056, 0.08), "c": C, "p": [0, -0.075, 0]}]},
		"foreL": {"pivot": [0.2, 0.6, 0], "parent": "armL", "items": [{"g": _cap(0.05, 0.07), "c": C, "p": [0, -0.065, 0]}, {"g": _sph(0.06), "c": S, "p": [0, -0.15, 0]}]},
		"foreR": {"pivot": [-0.2, 0.6, 0], "parent": "armR", "items": [{"g": _cap(0.05, 0.07), "c": C, "p": [0, -0.065, 0]}, {"g": _sph(0.06), "c": S, "p": [0, -0.15, 0]}]},
		"legL": {"pivot": [0.08, 0.42, 0], "items": [{"g": _cap(0.07, 0.07), "c": legC, "p": [0, -0.1, 0]}]},
		"legR": {"pivot": [-0.08, 0.42, 0], "items": [{"g": _cap(0.07, 0.07), "c": legC, "p": [0, -0.1, 0]}]},
		"shinL": {"pivot": [0.08, 0.22, 0], "parent": "legL", "items": [{"g": _cap(0.065, 0.05), "c": legC, "p": [0, -0.07, 0]}, {"g": _box(0.13, 0.12, 0.2), "c": boot, "p": [0, -0.17, 0.03]}]},
		"shinR": {"pivot": [-0.08, 0.22, 0], "parent": "legR", "items": [{"g": _cap(0.065, 0.05), "c": legC, "p": [0, -0.07, 0]}, {"g": _box(0.13, 0.12, 0.2), "c": boot, "p": [0, -0.17, 0.03]}]},
		"weapon": {"pivot": [-0.2, 0.45, 0.06], "items": []},
		"offhand": {"pivot": [0.24, 0.48, 0.08], "items": []},
	}
	var T: Array = spec.torso.items; var W: Array = spec.weapon.items; var O: Array = spec.offhand.items
	# общие детали: воротник, ремень с пряжкой и сумкой, наручи, ремешки сапог
	T.append({"g": _tor(0.1, 0.03), "c": C2, "p": [0, 0.43, 0], "r": [PI / 2, 0, 0]})
	T.append({"g": _box(0.07, 0.06, 0.03), "c": 0xe0c060, "p": [0, 0.06, 0.16]})
	T.append({"g": _box(0.1, 0.09, 0.07), "c": 0x6a4428, "p": [0.13, 0.03, 0.11], "r": [0, -0.5, 0]})
	for k in ["foreL", "foreR"]: spec[k].items.append({"g": _cyl(0.058, 0.058, 0.05, 10), "c": C2, "p": [0, -0.1, 0]})
	for k in ["shinL", "shinR"]: spec[k].items.append({"g": _cyl(0.072, 0.072, 0.03, 10), "c": 0xc09050, "p": [0, -0.09, 0]})
	if type == "warrior":
		T.append({"g": _box(0.34, 0.24, 0.3), "c": C2, "p": [0, 0.27, 0]})
		T.append({"g": _box(0.4, 0.55, 0.03), "c": C, "p": [0, 0.12, -0.18], "r": [0.2, 0, 0]}) # короткий плащ
		T.append({"g": _box(0.07, 0.4, 0.06), "c": 0x4a3020, "p": [-0.12, 0.2, -0.2], "r": [0, 0, 0.6]}) # ножны за спиной
		T.append({"g": _sph(0.05), "c": 0xe0b040, "p": [0, 0.3, 0.16]})
		for x in [-0.19, 0.19]: T.append({"g": _sph(0.09), "c": C2, "p": [x, 0.33, 0], "s": [1, 0.7, 1]})
		W.append_array([{"g": _box(0.05, 0.08, 0.04), "c": 0x4a3020, "p": [0, 0, 0]}, {"g": _box(0.2, 0.03, 0.05), "c": 0xd0a040, "p": [0, 0.05, 0]}, {"g": _box(0.06, 0.45, 0.02), "c": 0xe0e8f0, "p": [0, 0.28, 0]}])
		O.append_array([{"g": _cyl(0.2, 0.2, 0.04, 16), "c": 0x3060c0, "p": [0, 0, 0.04], "r": [PI / 2, 0, 0]}, {"g": _cyl(0.07, 0.07, 0.05, 10), "c": 0xd0a040, "p": [0, 0, 0.07], "r": [PI / 2, 0, 0]}])
	elif type == "archer":
		T.append({"g": _box(0.12, 0.45, 0.12), "c": C2, "p": [0.06, 0.25, -0.18], "r": [0, 0, 0.4]})
		for i in 4: T.append({"g": _cone(0.025, 0.08, 4), "c": [0xffffff, 0xe04040, 0xffffff, 0x40a0e0][i], "p": [0.15 + i * 0.03, 0.5 - i * 0.012, -0.2], "r": [0, 0, 0.4]}) # оперение стрел
		T.append({"g": _tor(0.17, 0.02, PI), "c": C2, "p": [0, 0.25, 0.05], "r": [0.2, 0, 0.8]}) # перевязь
		spec.foreL.items.append({"g": _cyl(0.062, 0.058, 0.1, 10), "c": 0x7a5030, "p": [0, -0.06, 0]})
		O.append({"g": _tor(0.32, 0.018, PI), "c": 0x8a5a2a, "p": [0, 0, 0], "r": [0, PI / 2, PI / 2]})
		T.append({"g": _cone(0.22, 0.35, 10), "c": C, "p": [0, 0.03, 0], "r": [PI, 0, 0]})
	elif type == "mage":
		T.append({"g": _cone(0.3, 0.5, 12), "c": C, "p": [0, -0.02, 0], "r": [0, 0, 0]})
		T.append({"g": _tor(0.29, 0.025), "c": C2, "p": [0, -0.24, 0], "r": [PI / 2, 0, 0]}) # кайма мантии
		T.append({"g": _box(0.14, 0.18, 0.05), "c": 0x7a2a2a, "p": [-0.16, 0.02, 0.08], "r": [0, 0.6, 0]}) # книга на поясе
		T.append({"g": _box(0.4, 0.08, 0.2), "c": C2, "p": [0, 0.4, 0]}) # наплечная накидка
		T.append({"g": _box(0.08, 0.3, 0.02), "c": C2, "p": [0, 0.2, 0.15]})
		W.append_array([{"g": _cyl(0.02, 0.025, 1.0), "c": 0x6a4020, "p": [0, 0.25, 0]}, {"g": _sph(0.08), "c": 0xff8020, "p": [0, 0.78, 0]}])
	elif type == "priest":
		T.append({"g": _cone(0.32, 0.55, 14), "c": C, "p": [0, -0.02, 0]})
		T.append({"g": _tor(0.31, 0.022), "c": C2, "p": [0, -0.26, 0], "r": [PI / 2, 0, 0]})
		T.append({"g": _tor(0.12, 0.012), "c": 0xa08040, "p": [0, 0.32, 0.06], "r": [PI / 2 + 0.6, 0, 0]}) # чётки
		T.append_array([{"g": _box(0.06, 0.32, 0.02), "c": C2, "p": [0, 0.22, 0.15]}, {"g": _box(0.18, 0.06, 0.02), "c": C2, "p": [0, 0.28, 0.15]}])
		W.append_array([{"g": _cyl(0.02, 0.02, 1.0), "c": 0xf0f0f0, "p": [0, 0.25, 0]}, {"g": _tor(0.1, 0.02), "c": C2, "p": [0, 0.82, 0]}, {"g": _sph(0.05), "c": 0x80ffd0, "p": [0, 0.82, 0]}])
	elif type == "hero":
		T.append_array([{"g": _box(0.34, 0.26, 0.3), "c": 0xf8f8ff, "p": [0, 0.27, 0]}, {"g": _box(0.1, 0.1, 0.02), "c": C2, "p": [0, 0.3, 0.16]}])
		for x in [-0.2, 0.2]: T.append({"g": _sph(0.11), "c": C2, "p": [x, 0.34, 0], "s": [1, 0.7, 1]})
		T.append({"g": _box(0.52, 0.7, 0.03), "c": 0x2050d0, "p": [0, 0.05, -0.2], "r": [0.25, 0, 0]}) # плащ
		T.append({"g": _tor(0.12, 0.04), "c": 0xe03040, "p": [0, 0.36, 0], "r": [PI / 2, 0, 0]}) # шарф
		spec.head.items.append({"g": _tor(0.255, 0.025), "c": 0xe03040, "p": [0, 0.3, 0], "r": [PI / 2 - 0.25, 0, 0]})
		W.append_array([{"g": _box(0.05, 0.1, 0.04), "c": 0x3050a0, "p": [0, 0, 0]}, {"g": _box(0.26, 0.04, 0.06), "c": C2, "p": [0, 0.06, 0]}, {"g": _box(0.08, 0.8, 0.025), "c": 0xfff8d0, "p": [0, 0.48, 0]}, {"g": _cone(0.04, 0.1, 4), "c": 0xfff8d0, "p": [0, 0.93, 0]}])
	return spec

static var specCache := {}
static func getBuilt(type: String, v) -> Dictionary:
	var ck := type + str(v)
	if specCache.has(ck): return specCache[ck]
	var spec := bodySpec(type, v)
	var built := {}
	for k in spec:
		var s: Dictionary = spec[k]
		var pv := T3.v3(s.pivot)
		if s.items.is_empty():
			built[k] = {"pivot": pv, "parent": s.get("parent")}
			continue
		var geo := Toon.mergeColored(s.items)
		built[k] = {"pivot": pv, "parent": s.get("parent"), "geo": geo, "outline": Toon.outlineFor(geo)}
	specCache[ck] = built
	return built

const ORDER := ["hips", "torso", "legL", "legR", "shinL", "shinR", "head", "armL", "armR", "foreL", "foreR", "weapon", "offhand"]

## opts: { model: id|'proc', race, skin }
static func buildCharacter(type: String, variant = null, opts := {}) -> Ch:
	var def: Dictionary = TYPES[type]
	var cls: String = def.get("cls", type)
	var pool = def.get("models", MODEL_POOL.get(type))
	var mid: String = opts.get("model") if opts.get("model") != null else (_pickModel(pool) if pool != null else "proc")
	if AdvModels.has(mid):
		var ach := AdvModels.build(type, cls, mid, opts)
		if ach != null: return ach
	if mid != "proc" and Models.hasModel(mid): return buildBaked(type, cls, mid, opts)
	return buildProc(cls if VARIANTS.has(cls) else type, variant)

## случайная модель из пула; авантюристы из VRoid — только если их файлы на месте
static func _pickModel(pool: Array) -> String:
	var ok := []
	for m in pool:
		if not str(m).begins_with("adv_") or AdvModels.has(m): ok.append(m)
	return ok[randi() % ok.size()] if not ok.is_empty() else "proc"

static func _shadow(r: float) -> M3:
	var shadow := M3.new(Geo.circle(r, 16), BasicMat.new({"color": 0x000000, "transparent": true, "opacity": 0.35, "depthWrite": false}))
	shadow.rotation.x = -PI / 2; shadow.position.y = 0.012
	shadow.noRaycast = false
	return shadow

static var psCache := {}
static func buildBaked(_type: String, cls: String, mid: String, opts: Dictionary) -> Ch:
	var skel := mid.begins_with("skel"); var q := mid.begins_with("q_")
	var race: String = opts.get("race") if opts.get("race") != null else ("human" if skel else pickRace(q))
	var skin: int = opts.get("skin") if opts.get("skin") != null else randi() % 3
	var ps = null
	if q:
		if not psCache.has(cls): psCache[cls] = bodySpec(cls)
		ps = psCache[cls]
	var M := Models.buildModel(mid, race, skin, {"weaponItems": ps.weapon.items, "offhandItems": ps.offhand.items, "key": cls} if q else {})
	var built: Dictionary = M.built
	var mat := Toon.vcToon()
	var ch := Ch.new()
	var root := G3.new(); var body := G3.new(); root.add_child(body)
	var parts := {}
	for k in ORDER:
		var g := G3.new(k)
		var b = built.get(k)
		if b == null or b.pivot == null:
			parts[k] = g; body.add_child(g); continue
		var par = b.get("parent")
		if par != null and parts.has(par):
			g.position = b.pivot - built[par].pivot; parts[par].add_child(g)
		else:
			g.position = b.pivot; body.add_child(g)
		parts[k] = g
	for pair in [["weapon", "foreR"], ["offhand", "foreL"]]:
		var k: String = pair[0]; var hand: String = pair[1]
		var b = built.get(k); var h = built.get(hand)
		if b == null or b.pivot == null or h == null: continue
		T3.add(parts[hand], parts[k]); parts[k].position = b.pivot - h.pivot
		if b.get("proc", false) and k == "weapon": parts[k].rotation.x = PI / 2 - 0.2
	for k in parts:
		if built.has(k) and built[k].get("geo") != null:
			var ol = built[k].get("outline")
			var m := Toon.partMesh(built[k].geo, ol, mat, (0.01 if k == "head" else 0.012) if ol != null else 0.0)
			m.name = k + "Mesh"; parts[k].add_child(m)
	var shadow := _shadow(0.3 * float(Models.RACES[race].get("wB", 1.0)))
	root.add_child(shadow)
	var female := mid.begins_with("q_witch") or mid.begins_with("q_medieval") or mid.begins_with("q_soldier_f") or mid.contains("mage_") or mid.contains("rogue_a")
	ch.root = root; ch.body = body; ch.parts = parts; ch.mat = mat; ch.face = null; ch.shadow = shadow
	ch.variant = mid; ch.race = race; ch.raceName = Models.RACES[race].name; ch.ends = M.ends; ch.centers = M.centers
	ch.top = M.top; ch.female = female; ch.undead = skel; ch.baked = true
	return ch

static func buildProc(type: String, variant = null) -> Ch:
	var nv: int = VARIANTS[type].size()
	var v: int = int(variant) if variant != null else randi() % nv
	var t := variantOf(type, v)
	var built := getBuilt(type, v)
	var mat := Toon.vcToon()
	var root := G3.new()
	var body := G3.new(); root.add_child(body)
	var parts := {}
	# части тела — группы-суставы; позиция ребёнка = его сустав минус сустав родителя
	for k in ORDER:
		var g := G3.new(k)
		var b: Dictionary = built[k]
		var par = b.get("parent")
		if par != null:
			g.position = b.pivot - built[par].pivot; parts[par].add_child(g)
		else:
			g.position = b.pivot; body.add_child(g)
		parts[k] = g
	# оружие держит правая кисть, щит/лук — левая
	T3.add(parts.foreR, parts.weapon); parts.weapon.position = Vector3(0, -0.15, 0.04); parts.weapon.rotation.x = PI / 2 - 0.2
	T3.add(parts.foreL, parts.offhand); parts.offhand.position = Vector3(0.02, -0.14, 0.05)
	for k in parts:
		if built[k].get("geo") != null:
			var m := Toon.partMesh(built[k].geo, built[k].outline, mat, 0.012 if k == "head" else 0.014)
			m.name = k + "Mesh"; parts[k].add_child(m)
	# лицо
	var eye: String = t.eye
	var faceOf := func(mood: String) -> Texture2D:
		var key := eye + type + mood
		if not faceTexCache.has(key):
			faceTexCache[key] = faceTexture(eye, {"star": type == "hero", "angry": type == "warrior" or type == "hero", "mood": mood})
		return faceTexCache[key]
	var face := M3.new(faceGeo(), BasicMat.new({"map": faceOf.call("normal"), "transparent": true, "depthWrite": false}))
	face.position = Vector3(0, 0.22, 0); face.renderOrder = 2
	face.name = "face"
	parts.head.add_child(face)
	# тень-пятно
	var shadow := _shadow(0.3)
	root.add_child(shadow)
	var ch := Ch.new()
	ch.root = root; ch.body = body; ch.parts = parts; ch.mat = mat; ch.face = face; ch.shadow = shadow
	ch._faceOf = faceOf
	ch.variant = v; ch.race = "human"; ch.top = 1.32; ch.female = type == "archer" or type == "priest"
	return ch

## Процедурная анимация. st (Dictionary): {walkPhase, walkAmp, attack (0..1), hurt, style, cheer, t}
static func animate(ch, st) -> void:
	if ch.creature: return
	var p: Dictionary = ch.parts
	var w: float = _n(st, "walkPhase"); var wa: float = _n(st, "walkAmp")
	var t: float = _n(st, "t")
	p.legL.rotation.x = sin(w) * 0.8 * wa; p.legR.rotation.x = -sin(w) * 0.8 * wa
	p.armL.rotation.x = -sin(w) * 0.6 * wa; p.armR.rotation.x = sin(w) * 0.6 * wa
	p.armL.rotation.z = 0.15; p.armR.rotation.z = -0.15
	if p.get("shinL"):
		p.shinL.rotation.x = maxf(0, -sin(w)) * 0.9 * wa; p.shinR.rotation.x = maxf(0, sin(w)) * 0.9 * wa
		p.foreL.rotation.x = -0.25; p.foreR.rotation.x = -0.25
	ch.body.position.y = absf(sin(w)) * 0.05 * wa + sin(t * 2) * 0.008
	p.torso.rotation.x = 0.12 * wa; p.torso.rotation.y = 0; p.head.rotation = Vector3(-0.1 * wa, 0, 0)
	var atk: float = _n(st, "attack")
	if atk > 0:
		var a := atk
		var k := a / 0.6 if a < 0.6 else 1 - (a - 0.6) / 0.4
		var style = st.get("style")
		if style == "melee":
			p.armR.rotation.x = -2.6 * k + (1.2 if a > 0.6 else 0.0) * (1 - k); p.torso.rotation.y = -0.4 * k
		elif style == "bow":
			p.armL.rotation.x = -1.5; p.armR.rotation.x = -1.4 * k; p.armR.rotation.z = 0.4 * k
		else:
			p.armR.rotation.x = -2.2 * k; p.armL.rotation.x = -1.2 * k
	var hurt: float = _n(st, "hurt")
	if hurt > 0:
		p.torso.rotation.x = -0.5 * hurt; p.head.rotation.x = -0.4 * hurt
	if st.get("cheer", false):
		p.armL.rotation.x = -2.8; p.armR.rotation.x = -2.8

static func _n(st, k: String) -> float:
	var v = st.get(k)
	return float(v) if v != null and not (v is bool) else 0.0
