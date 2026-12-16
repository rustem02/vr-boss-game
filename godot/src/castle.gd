## Порт castle.js. Замок Повелителя: двери из тронного зала в семь комнат (покои, казна, кузница,
## кухня, подвал, зал трофеев, казармы), рычаг «Открыть ворота», табло обратного отсчёта и скелет-дворецкий.
## Комнаты стоят далеко от арены, переход — через двери с коротким затемнением. Всё в комнатах можно
## ломать, а мелочи — брать и бросать.
class_name Castle
extends RefCounted

const FONT := "\"Rubik\", \"Segoe UI\", sans-serif"
const HEAD := "\"Russo One\", \"Segoe UI\", sans-serif"
const BUTLER := "Скелет-дворецкий"
const LIGHT_SLOT := 1   # общий свет комнат — точечный источник №1 (Lights.point), №0 — у арены

var game
var rooms := []
var doors := []
var room = null
var fading = null
var armed := true
var since := 9.0
var fadeOut := 0.0
var npcs := []
var props := []
var propList := []
var lastSign = null
var toastCd := 0.0
var temperT := 0.0
var chron := {"games": 0, "kills": 0, "waves": 0, "falls": 0, "mrFluffy": 0}
var light: RoomLight
var lever := {}
var gateSign: M3
var butler := {}
var reportSign: M3
var chronSign: M3
var mimic = null
var fire = null
var wheel: Node3D
var cauldron = null
var captives := []
var intern = null
var rat = null
var mrFluffyEaten := false
var _fogSave = null   # туман зала, пока Повелитель в Казармах
var _lightSave = null # свет неба зала, пока Повелитель на утёсе
var vistas := {}      # виды с утёса: id -> {R, wheel, smoke, fires, ...}
var barracks := {}     # Казармы: солдаты, гончие, огни
var _pst := {}   # данные замка у Debris-предметов (в JS — поля d.castle, d.restY, d.wasThrown)
static var _portalTex: Texture2D = null

## Общий свет комнат: одна лампа, которая переезжает в текущую комнату (число источников не меняется).
## Аналог THREE.PointLight(0xc080ff, 0, 18, 1.2) через глобальный точечный свет Lights.
class RoomLight:
	var hex := 0xc080ff
	var distance := 18.0
	var decay := 1.2
	var intensity := 0.0:
		set(v): intensity = v; _push()
	var position := Vector3.ZERO:
		set(v): position = v; _push()
	func setColor(h) -> void: hex = h; _push()
	func _push() -> void:
		if intensity <= 0: Lights.point_off(LIGHT_SLOT)
		else: Lights.point(LIGHT_SLOT, position, hex, intensity, distance, decay)

# ---------- классы других модулей (без статических ссылок, чтобы модуль собирался отдельно) ----------
static var _K := {}
static func _cls(n: String):
	if _K.has(n): return _K[n]
	var s = null
	for c in ProjectSettings.get_global_class_list():
		if c["class"] == n: s = load(c["path"]); break
	_K[n] = s
	return s
static func _const(cls: String, n: String, def):
	var s = _cls(cls)
	if s == null: return def
	var v = s.get(n) if s is Object else null
	if v == null and s is Script: v = s.get_script_constant_map().get(n, def)
	return v
## Поле объекта или словаря (как необязательное obj.k в JS)
static func _f(o, k: String, def = null):
	if o == null: return def
	if o is Dictionary: return o.get(k, def)
	if o is Object:
		var v = o.get(k)
		if v == null and o.has_meta(k): v = o.get_meta(k)
		return def if v == null else v
	return def
## Запись поля: словарь, свойство объекта или meta (в JS — новое поле на лету)
static func _put(o, k: String, v) -> void:
	if o is Dictionary: o[k] = v
	elif o is Object:
		if k in o: o.set(k, v)
		else: o.set_meta(k, v)
## Вызов метода объекта или функции в словаре (как ch.setFace && ch.setFace('scared'))
static func _call(o, m: String, args := []):
	if o is Dictionary:
		var f = o.get(m)
		if f is Callable and f.is_valid(): return f.callv(args)
		return null
	if o is Object and o.has_method(m): return o.callv(m, args)
	return null
static func _center(d) -> Vector3:
	if d is Object and d.has_method("center"):
		return d.call("center", Vector3()) if d.get_method_argument_count("center") > 0 else d.call("center")
	return T3.world_pos(_f(d, "obj"))
func _sfx(m: String, args := []) -> void:
	var s = _f(game, "sfx")
	if s != null and s.has_method(m): s.callv(m, args)

func buildCharacter(kind: String, variant: int, opts := {}):
	var C = _cls("Characters")
	return C.buildCharacter(kind, variant, opts) if C != null else null
func animate(ch, st: Dictionary) -> void:
	var C = _cls("Characters")
	if C != null and ch != null: C.animate(ch, st)
static func _root(ch) -> Node3D: return _f(ch, "root")
static func _hideWeapons(ch) -> void:
	var parts = _f(ch, "parts", {})
	for k in ["weapon", "offhand"]:
		var p = _f(parts, k)
		if p != null: p.visible = false

# ---------- таблички ----------
static func wrapLines(c: Ctx2D, text, maxW: float) -> Array:
	var out := []
	for para in str(text).split("\n"):
		var words := para.split(" ")
		var line := ""
		for w in words:
			var t := line + " " + w if line != "" else w
			if c.measureText(t).width > maxW and line != "": out.append(line); line = w
			else: line = t
		out.append(line)
	return out

## холст таблички: title — заголовок, text — текст (переносится), style: wood | paper | stone | gold | glass | dark
static func drawSign(c: Ctx2D, w: int, h: int, title, text, style := "wood", o := {}) -> void:
	var S: Array = {
		"wood": ["#3a2416", "#5a3a22", "#f4e2c4", "#ffd890"],
		"paper": ["#e8dcc0", "#b89a6a", "#3a2614", "#6a1020"],
		"stone": ["#2a2232", "#5a4a6a", "#e8dcff", "#d8a0ff"],
		"gold": ["#3a2a08", "#c8a030", "#fff0c0", "#ffe070"],
		"glass": ["#9aa8c8", "#e0e8ff", "#20304a", "#4a2a7a"],
		"dark": ["#140a20", "#a060ff", "#f0e0ff", "#ffd890"],
	}[style]
	c.clearRect(0, 0, w, h)
	c.fillStyle = S[0]; c.beginPath(); c.roundRect(4, 4, w - 8, h - 8, 18); c.fill()
	c.lineWidth = 8; c.strokeStyle = S[1]; c.stroke()
	if style == "wood":
		c.strokeStyle = "rgba(0,0,0,0.18)"; c.lineWidth = 2
		var y := 20
		while y < h:
			c.beginPath(); c.moveTo(12, y + sin(y) * 3); c.lineTo(w - 12, y + cos(y) * 3); c.stroke()
			y += 18
	if style == "glass":
		var g := c.createLinearGradient(0, 0, w, h)
		g.addColorStop(0, "rgba(255,255,255,0.5)"); g.addColorStop(0.5, "rgba(255,255,255,0)"); g.addColorStop(1, "rgba(255,255,255,0.3)")
		c.fillStyle = g; c.fillRect(8, 8, w - 16, h - 16)
	c.textAlign = "center"; c.textBaseline = "top"
	var yy := 22.0
	var ts: float = o.get("titleSize", mini(64, roundi(w / 9.0)))
	if title != null and str(title) != "":
		c.font = "%dpx %s" % [ts, HEAD]; c.fillStyle = S[3]
		for l in wrapLines(c, title, w - 50): c.fillText(l, w / 2.0, yy); yy += ts * 1.1
		yy += 8
	if text != null and str(text) != "":
		var fs: float = o.get("size", roundi(w / 16.0))
		c.font = "%dpx %s" % [fs, FONT]; c.fillStyle = S[2]
		var left: bool = o.get("left", false)
		c.textAlign = "left" if left else "center"
		for l in wrapLines(c, text, w - 60): c.fillText(l, 30 if left else w / 2.0, yy); yy += fs * 1.22

## Табличка (в JS — sign()). o.live = true: живой холст (часто перерисовывается: табло, летопись, отчёт);
## иначе текстура запекается (с mip-уровнями), redraw запекает заново. userData.redraw(title, text).
func makeSign(title, text, w := 1.2, h := 0.7, style := "wood", o := {}) -> M3:
	var pw: int = o.get("px", 640)
	var ph := roundi(pw * h / w)
	var mat := BasicMat.new({"transparent": true})
	var m := M3.new(Geo.plane(w, h), mat)
	if o.get("live", false):
		var cv := JsCanvas.new(pw, ph)
		drawSign(cv.ctx, pw, ph, title, text, style, o); cv.update()
		mat.map = cv.texture
		m.userData["redraw"] = func(t, x) -> void:
			drawSign(cv.ctx, pw, ph, t, x, style, o); cv.update()
	else:
		mat.map = JsCanvas.bake(pw, ph, func(c, ww, hh): drawSign(c, ww, hh, title, text, style, o))
		m.userData["redraw"] = func(t, x) -> void:
			mat.map = JsCanvas.bake(pw, ph, func(c, ww, hh): drawSign(c, ww, hh, t, x, style, o))
	return m

static func texOf(draw: Callable, w := 256, h := 256, rx := 1.0, ry := 1.0) -> Texture2D:
	var t := Toon.canvasTex(w, h, draw)
	t.set_meta("repeat", Vector2(rx, ry))
	return t

static func bricks(base: String, hue: int) -> Callable:
	return func(c, w, h) -> void:
		c.fillStyle = base; c.fillRect(0, 0, w, h)
		var bw: float = w / 4.0
		var bh: float = h / 8.0
		for y in 8:
			for x in range(-1, 5):
				c.fillStyle = "hsl(%d, 18%%, %.1f%%)" % [hue, 18 + randf() * 9]
				c.fillRect(x * bw + (y % 2) * bw / 2 + 2, y * bh + 2, bw - 4, bh - 4)

static func planks(c, w, h) -> void:
	c.fillStyle = "#3a2416"; c.fillRect(0, 0, w, h)
	for x in 8:
		c.fillStyle = "hsl(25, 38%%, %.1f%%)" % (20 + randf() * 10)
		c.fillRect(x * w / 8.0 + 2, 0, w / 8.0 - 4, h)
	c.strokeStyle = "rgba(0,0,0,0.3)"
	for i in 30:
		c.beginPath(); var x: float = randf() * w; c.moveTo(x, randf() * h); c.lineTo(x + 2, randf() * h); c.stroke()

static func flagstones(c, w, h) -> void:
	c.fillStyle = "#1a1420"; c.fillRect(0, 0, w, h)
	for y in 4:
		for x in 4:
			c.fillStyle = "hsl(260, 10%%, %.1f%%)" % (20 + randf() * 10)
			c.fillRect(x * w / 4.0 + 3, y * h / 4.0 + 3, w / 4.0 - 6, h / 4.0 - 6)

## мелкие предметы из примитивов (одна геометрия с цветами вершин)
static func prop(items: Array, outline := 0.012) -> M3:
	var geo := Toon.mergeColored(items)
	return Toon.partMesh(geo, Toon.outlineFor(geo), Toon.vcToon(), outline)

static func mesh(geo: Geo, mat: Material, outline := 0.012) -> M3: return Toon.mesh(geo, mat, outline)

## модуль из наборов Blender (HallKit: зал, предметы, казарма) — в группу комнаты, координаты комнаты
static func kit(R: Dictionary, name: String, pos: Vector3, yaw := 0.0, outline := 0.015) -> M3:
	var m := HallKit.mesh(name, outline)
	m.position = pos; m.rotation.y = yaw
	(R.group as Node3D).add_child(m)
	return m

## предмет из набора, который можно взять и бросить (для addProp): начало координат — центр габаритов
static func kitItem(name: String, label: String, mat: String, mass: float, outline := 0.01) -> Dictionary:
	var m := HallKit.centered(name, outline)
	var size: Vector3 = HallKit.geo(name).aabb().size
	return {"mesh": m, "radius": clampf(size.length() * 0.32, 0.07, 0.6), "mass": mass, "label": label, "mat": mat}
static func toon(color, opts := {}) -> ToonMat: return Toon.toon(color, opts)

## Шесть граней BoxGeometry отдельными геометриями (в three — один меш с массивом материалов):
## порядок +x, -x, +y, -y, +z, -z
static func boxFaces(w: float, h: float, d: float) -> Array:
	var b := Geo.box(w, h, d)
	var out := []
	for i in 6:
		var g := Geo.new()
		for k in 4:
			g.pos.append(b.pos[i * 4 + k]); g.nrm.append(b.nrm[i * 4 + k]); g.uv.append(b.uv[i * 4 + k])
		for k in 6: g.idx.append(b.idx[i * 6 + k] - i * 4)
		out.append(g)
	return out

# =====================================================================
func _init(g) -> void:
	game = g
	var scene: Node3D = g.scene
	rooms = []; doors = []; room = null; fading = null; armed = true; since = 9
	npcs = []; props = []; lastSign = null; toastCd = 0; temperT = 0
	chron = {"games": 0, "kills": 0, "waves": 0, "falls": 0, "mrFluffy": 0}
	var raw = Store.getItem("boss-chronicle")
	var saved = JSON.parse_string(raw if raw is String else "{}")
	if saved is Dictionary:
		for k in saved: chron[k] = saved[k]
	for k in chron: chron[k] = int(chron[k])
	# общий свет комнат: одна лампа, которая переезжает в текущую комнату
	light = RoomLight.new()
	light.intensity = 0

	var defs := [
		{"id": "bed", "name": "Покои", "sub": "Здесь Повелитель отдыхает. Иногда.", "hx": 5.0, "hz": 5.0, "h": 6.2, "ys": 3.9, "light": 0xc890ff, "kit": ["rm_bed_shell"],
			"ops": {"W": [[-2.5, 0.55]], "E": [[2.5, 0.55]]}, "build": buildBedroom},
		{"id": "gold", "name": "Казна", "sub": "И рабочий кабинет. Счета сами себя не оплатят.", "hx": 7.0, "hz": 6.0, "h": 7.0, "ys": 4.3, "light": 0xffd070, "kit": ["rm_gold_shell"],
			"ops": {"N": [[-4.667, 1.25], [0.0, 1.25], [4.667, 1.25]]}, "build": buildTreasury},
		{"id": "forge", "name": "Кузница", "sub": "Подержи клинок в огне горна — закалишь его.", "hx": 7.0, "hz": 6.0, "h": 7.5, "ys": 4.4, "light": 0xff7a30,
			"kit": ["rm_forge_door", "rm_forge_cave", "rm_forge_floor", "rm_forge_lava"], "markSides": "S", "build": buildForge},
		{"id": "kitchen", "name": "Кухня", "sub": "Брось что-нибудь в котёл — подкрепишься.", "hx": 5.0, "hz": 5.0, "h": 4.9, "ys": 4.9, "light": 0xffc080, "kit": ["rm_kitchen_shell"],
			"ops": {"E": [[2.6, 0.45]]}, "build": buildKitchen},
		{"id": "cellar", "name": "Темница", "sub": "Камеры, бочки и кое-кто ещё.", "hx": 3.0, "hz": 9.0, "h": 5.4, "ys": 3.3, "light": 0x80ffb8, "kit": ["rm_cellar_shell"],
			"ops": {"W": [[-4.5, 1.15], [1.5, 1.15]], "E": [[-4.5, 1.15], [1.5, 1.15]], "N": [[0.0, 1.3]]}, "build": buildCellar},
		{"id": "trophy", "name": "Зал трофеев", "sub": "Летопись правления и память о павших (не наших).", "hx": 6.0, "hz": 5.0, "h": 6.6, "ys": 4.2, "light": 0xb880ff, "kit": ["rm_trophy_shell"],
			"ops": {"N": [[3.4, 0.55]]}, "build": buildTrophy},
		{"id": "council", "name": "Зал совета", "sub": "Стол войны: коснись поселения — отряд уйдёт в набег ночью.", "hx": 7.0, "hz": 7.0, "h": 10.0, "ys": 6.0, "light": 0xff6070, "kit": ["rm_council_shell"],
			"ops": {"N": [[-4.667, 0.85], [0.0, 1.05], [4.667, 0.85]], "W": [[-3.5, 0.85], [3.5, 0.85]], "E": [[-3.5, 0.85], [3.5, 0.85]]}, "build": buildCouncil},
		{"id": "eye", "name": "Башня Ока", "sub": "Всевидящее Око смотрит на королевство. Королевство нервничает.", "hx": 6.5, "hz": 6.5, "h": 10.5, "ys": 6.0, "light": 0x9a80ff,
			"kit": ["rm_eye_walls", "rm_eye_floor", "rm_eye_pool", "rm_eye_village", "rm_eye_sky"], "round": 6.5, "markSides": "", "fog": [0x0c0a1e, 30.0, 140.0], "build": buildEye},
		{"id": "barracks", "name": "Казармы", "sub": "Легион тренируется. Подъём — по крику, отбой — по трупам.", "hx": 24.0, "hz": 24.0, "h": 40.0, "light": 0xffb878, "custom": true, "cx": 0.0, "cz": 650.0, "build": buildBarracks},
		{"id": "village", "name": "Деревня", "sub": "Хутора Ольхи у реки. Спят. Пока.", "hx": 92.0, "hz": 78.0, "h": 60.0, "light": 0xffc890, "custom": true, "cx": 0.0, "cz": 1100.0, "build": buildVillage},
		{"id": "kingdom", "name": "Королевство людей", "sub": "Столица людей. Отсюда к тебе и приходят герои.", "hx": 92.0, "hz": 78.0, "h": 60.0, "light": 0xfff0d8, "custom": true, "cx": 0.0, "cz": 1450.0, "build": buildKingdom},
	]
	var ROOMS = _const("Arena", "ROOMS", null)
	for i in defs.size():
		var d: Dictionary = defs[i]
		var R := d.duplicate()
		R["i"] = i; R["cx"] = d.get("cx", -150.0 + i * 60); R["cz"] = d.get("cz", 250.0); R["solids"] = []
		var grp := G3.new("room_" + d.id)
		R["group"] = grp
		grp.position = Vector3(R.cx, 0, R.cz); grp.visible = false
		T3.add(scene, grp)
		if d.has("kit"): kitShell(R)
		elif not d.get("custom", false): shell(R)
		(d.build as Callable).call(R)
		if ROOMS is Array: ROOMS.append(R)
		rooms.append(R)
		arenaDoor(R)
	buildLever()
	buildGateSign()
	buildButler()

# ===== общие части =====
## стены, пол, потолок и дверь назад
func shell(R: Dictionary) -> void:
	var g: G3 = R.group
	var w: float = R.hx * 2
	var d: float = R.hz * 2
	var h: float = R.h
	var wt := texOf(R.wall, 256, 256, roundi(w / 2.2), roundi(h / 2.2))
	var wt2 := texOf(R.wall, 256, 256, roundi(d / 2.2), roundi(h / 2.2))
	var ft := texOf(R.floor, 256, 256, w / 3, d / 3)
	var ceil_t := texOf(func(c, cw, ch) -> void:
		c.fillStyle = "#120c18"; c.fillRect(0, 0, cw, ch); c.strokeStyle = "#2a1e34"; c.lineWidth = 10
		for i in 5: c.beginPath(); c.moveTo(i * cw / 4.0, 0); c.lineTo(i * cw / 4.0, ch); c.stroke()
	, 128, 128, w / 3, 1)
	var mats := [toon(0xffffff, {"map": wt2, "side": T3.BACK}), toon(0xffffff, {"map": wt2, "side": T3.BACK}), toon(0xffffff, {"map": ceil_t, "side": T3.BACK}), toon(0xffffff, {"map": ft, "side": T3.BACK}), toon(0xffffff, {"map": wt, "side": T3.BACK}), toon(0xffffff, {"map": wt, "side": T3.BACK})]
	var box := G3.new("shell")
	var faces := boxFaces(w, h, d)
	for i in 6: box.add_child(M3.new(faces[i], mats[i]))
	box.position.y = h / 2; g.add_child(box)
	# балки под потолком
	var beamM := toon(0x3a2418)
	var x: float = -R.hx + 1.5
	while x < R.hx:
		var b := mesh(Geo.box(0.3, 0.35, d), beamM, 0.02); b.position = Vector3(x, h - 0.2, 0); g.add_child(b)
		x += 2.5
	# дверь назад в тронный зал (на стене +z)
	var frame := toon(0x4a3a5a)
	var dz: float = R.hz - 0.05
	for sx in [-1, 1]:
		var p := mesh(Geo.box(0.35, 2.9, 0.35), frame, 0.02); p.position = Vector3(sx * 1.05, 1.45, dz - 0.1); g.add_child(p)
	var top := mesh(Geo.box(2.5, 0.4, 0.4), frame, 0.02); top.position = Vector3(0, 3.0, dz - 0.1)
	if R.h > 3.3: g.add_child(top)
	var portal := portalMesh(1.8, 2.7); portal.position = Vector3(0, 1.4, dz - 0.02); portal.rotation.y = PI; g.add_child(portal)
	R["portal"] = portal
	var s := makeSign("Тронный зал", "подойди к двери", 1.2, 0.45, "dark")
	s.position = Vector3(0, minf(R.h - 0.45, 3.5), dz - 0.12); s.rotation.y = PI
	if R.h < 3.3: s.position = Vector3(1.9, 2.2, dz - 0.12)
	g.add_child(s)
	R["exit"] = Vector3(R.cx, 0, R.cz + R.hz - 0.55)
	R["entry"] = Vector3(R.cx, 0, R.cz + R.hz - 2.1)

func portalMesh(w: float, h: float) -> M3:
	if _portalTex == null:
		_portalTex = Toon.canvasTex(256, 384, func(c, cw, ch) -> void:
			var gr = c.createRadialGradient(cw / 2.0, ch / 2.0, 10, cw / 2.0, ch / 2.0, ch / 2.0)
			gr.addColorStop(0, "#f0c8ff"); gr.addColorStop(0.3, "#8a30e0"); gr.addColorStop(1, "#14041e")
			c.fillStyle = gr; c.fillRect(0, 0, cw, ch)
			c.strokeStyle = "rgba(230,190,255,0.6)"; c.lineWidth = 6
			for i in 7: c.beginPath(); c.ellipse(cw / 2.0, ch / 2.0, 20 + i * 18, 30 + i * 26, i * 0.4, 0, 4.5); c.stroke()
		)
	return M3.new(Geo.plane(w, h), BasicMat.new({"map": _portalTex, "transparent": true, "opacity": 0.92, "fog": false}))

## как Arena.regionAt (world.js) по тем же объектам комнат, что лежат в Arena.ROOMS
func regionAt(x: float, z: float):
	for R in rooms:
		if absf(x - R.cx) < R.hx + 8 and absf(z - R.cz) < R.hz + 8: return R
	return null

func solid(R: Dictionary, x: float, z: float, hx: float, hz: float, meshRef = null) -> void:
	R.solids.append({"x": R.cx + x, "z": R.cz + z, "hx": hx, "hz": hz, "mesh": meshRef})

## вытолкнуть точку из мебели текущей комнаты.
## ВНИМАНИЕ: в JS меняет p на месте; здесь ВОЗВРАЩАЕТ исправленный вектор: p = castle.pushOut(p, r)
func pushOut(p: Vector3, r: float) -> Vector3:
	var R = regionAt(p.x, p.z)
	if R == null: return p
	if R.has("yard"):
		var Y: Dictionary = R.yard
		p.x = clampf(p.x, R.cx - Y.bx + r, R.cx + Y.bx - r)
		p.z = clampf(p.z, R.cz + Y.rail + r, R.cz + Y.bz1 - r)
	for s in R.solids:
		var sm = s.mesh
		if sm != null:
			var par = sm.get_parent()
			if not sm.visible or (par != null and not par.visible and par != R.group): continue
		var dx: float = p.x - s.x
		var dz: float = p.z - s.z
		var ox: float = s.hx + r - absf(dx)
		var oz: float = s.hz + r - absf(dz)
		if ox > 0 and oz > 0:
			if ox < oz: p.x += (signf(dx) if dx != 0 else 1.0) * ox
			else: p.z += (signf(dz) if dz != 0 else 1.0) * oz
	return p

## статичная разрушаемая вещь
func breakable(_R, m: Node3D, mat: String, hp: float, extra := {}):
	var o := {"mat": mat, "hp": hp}
	o.merge(extra, true)
	var B = game.destruct.add(m, o)
	if extra.has("onReset") and B != null: _put(B, "onReset", extra.onReset)
	return B

## предмет, который можно взять и бросить (создаётся заново в каждой партии)
func addProp(R: Dictionary, mk: Callable, x: float, z: float, o := {}) -> void:
	props.append({"R": R, "mk": mk, "x": x, "z": z, "o": o})

func spawnProps() -> void:
	var g = game
	propList = []
	_pst = {}
	var Gore = _cls("Gore")
	for P in props:
		var r = (P.mk as Callable).call()
		var m: Node3D = r.mesh
		var radius: float = r.radius
		var mass: float = r.mass
		var y: float = P.o.get("y", radius * 0.6)
		m.position = Vector3(P.R.cx + P.x, y, P.R.cz + P.z)
		m.rotation.y = P.o.get("rot", randf() * 6)
		T3.add(g.scene, m)
		if Gore == null: continue
		var d = Gore.Debris.new(g.gore, m, {"kind": "prop", "radius": radius, "mass": mass, "dmg": 6 + mass * 3, "life": INF, "label": r.get("label", "")})
		var st := {"castle": P.o, "restY": null, "wasThrown": false}
		if P.o.get("y"): d.groundY = P.o.y; st.restY = radius * 0.6
		_pst[d] = st
		g.gore.add(d)
		var mt = r.get("mat")
		g.destruct.add(m, {"mat": mt if mt else "wood", "debris": d, "hp": P.o.get("hp", 30)})
		propList.append(d)

# ===== двери из тронного зала =====
func arenaDoor(R: Dictionary) -> void:
	var g = game
	# дверь в стене бокового нефа (Arena.DOORS): сторона и пролёт; th — куда смотрит вошедший в зал
	var dd: Array = Arena.DOORS[R.id]
	var sd: float = float(dd[0]); var dz: float = float(dd[1])
	var th: float = sd * PI / 2
	var grp := G3.new("door_" + R.id)
	grp.position = Vector3(sd * (Arena.AISLE_X - 0.05), 0, dz); grp.rotation.y = th + PI
	var stone := toon(0x5a4a70); var wood := toon(0x4a2c18); var iron := toon(0x2a2430)
	for sx in [-1, 1]:
		var p := mesh(Geo.box(0.45, 3.4, 0.5), stone, 0.03); p.position = Vector3(sx * 1.2, 1.7, 0); grp.add_child(p)
	var top := mesh(Geo.box(2.9, 0.5, 0.55), stone, 0.03); top.position = Vector3(0, 3.6, 0); grp.add_child(top)
	var portal := portalMesh(1.95, 3.2); portal.position = Vector3(0, 1.6, -0.12); grp.add_child(portal)
	var leaves := []
	for sx in [-1, 1]:
		var piv := G3.new(); piv.position = Vector3(sx * 0.98, 0, 0.05)
		var leaf := mesh(Geo.box(0.98, 3.2, 0.1), wood, 0.02); leaf.position = Vector3(-sx * 0.49, 1.6, 0); piv.add_child(leaf)
		for y in [0.7, 2.5]:
			var band := mesh(Geo.box(0.96, 0.1, 0.12), iron, 0); band.position = Vector3(-sx * 0.49, y, 0.02); piv.add_child(band)
		var ring := mesh(Geo.torus(0.08, 0.02, 6, 12), iron, 0); ring.position = Vector3(-sx * 0.14, 1.5, 0.1); piv.add_child(ring)
		grp.add_child(piv); leaves.append(piv)
	var plaque := makeSign(R.name, "", 1.6, 0.42, "dark", {"titleSize": 70}); plaque.position = Vector3(0, 4.15, 0.3); grp.add_child(plaque)
	var seal := makeSign("Заперто", "идёт бой", 1.1, 0.6, "stone"); seal.position = Vector3(0, 1.7, 0.2); seal.visible = false; grp.add_child(seal)
	T3.add(g.scene, grp)
	var D := {"R": R, "grp": grp, "leaves": leaves, "seal": seal, "open": 0.0, "th": th, "trig": Vector3(sd * (Arena.AISLE_X - 1.1), 0, dz), "back": Vector3(sd * (Arena.AISLE_X - 2.5), 0, dz)}
	R["door"] = D; doors.append(D)

# ===== рычаг и табло ворот =====
func buildLever() -> void:
	var g = game
	var grp := G3.new("lever")
	grp.position = Vector3(2.1, 0, 2.4); grp.rotation.y = -0.5
	var ped := mesh(Geo.cylinder(0.32, 0.42, 0.95, 8), toon(0x4a3a5a), 0.02); ped.position.y = 0.47; grp.add_child(ped)
	var slot := mesh(Geo.box(0.12, 0.06, 0.42), toon(0x1a1020), 0); slot.position.y = 0.97; grp.add_child(slot)
	var piv := G3.new(); piv.position.y = 0.97; grp.add_child(piv)
	var stick := mesh(Geo.cylinder(0.03, 0.04, 0.6, 8), toon(0x2a2430), 0.01); stick.position.y = 0.3; piv.add_child(stick)
	var knob := mesh(Geo.sphere(0.085, 12, 10), BasicMat.new({"color": 0xc070ff}), 0.01); knob.position.y = 0.62; piv.add_child(knob)
	piv.rotation.x = -0.6
	var label := makeSign("Открыть ворота", "", 0.62, 0.3, "dark", {"titleSize": 56}); label.position = Vector3(0, 0.62, 0.36); label.rotation.x = -0.25; grp.add_child(label)
	T3.add(g.scene, grp)
	lever = {"grp": grp, "piv": piv, "knob": knob, "t": 0.0, "pulled": false, "label": label}

func buildGateSign() -> void:
	var s := makeSign("Ворота", "", 4.2, 1.0, "dark", {"titleSize": 120, "size": 70, "live": true})
	s.position = Vector3(0, 9.9, Arena.Z_GATE + 0.9) # над стрельчатой аркой ворот, между пинаклями
	T3.add(game.scene, s)
	gateSign = s

func knobPos() -> Vector3: return T3.world_pos(lever.knob)

func pullLever(who := "hand") -> void:
	var g = game
	if room != null: toast("Рычаг в тронном зале"); return
	if g.state != "home":
		if who == "key": toast("Идёт приём" if g.state == "court" else "Ворота уже открыты")
		return
	lever.pulled = true; lever.t = 0.0
	_sfx("clang"); _sfx("boom", [false]); g.haptic("R", 0.8, 80); g.haptic("L", 0.8, 80)
	g.fx.particles.burst(knobPos(), 20, Toon.PURPLE_HOT, 2.5, 0.1, 0.4, {"star": true})
	g.openGates()

func toast(t: String) -> void:
	if toastCd > 0: return
	toastCd = 2.5; game.hud.toast(t)

# ===== скелет-дворецкий =====
func buildButler() -> void:
	var g = game
	var ch = buildCharacter("skeleton", 0, {"model": "skel_minion"})
	if ch == null: ch = buildCharacter("warrior", 0, {"model": "proc"})
	var home := Vector3(3.4, 0, 5.4)
	butler = {"ch": ch, "t": 0.0, "say": 6.0, "home": home, "hide": Vector3(8.9, 0, 10.2), "pos": home, "hitCd": 0.0, "walk": 0.0}
	if ch == null: return
	_hideWeapons(ch)
	var root := _root(ch)
	root.scale = Vector3.ONE * 0.66
	# поднос с чашкой
	var tray := prop([{"g": Geo.cylinder(0.16, 0.16, 0.02, 14), "c": 0xc8c0d0}, {"g": Geo.cylinder(0.04, 0.035, 0.06, 10), "c": 0xffffff, "p": [0.03, 0.04, 0]}, {"g": Geo.torus(0.02, 0.006, 6, 10), "c": 0xffffff, "p": [0.075, 0.045, 0]}], 0.006)
	tray.position = Vector3(0, 0.95, 0.2); root.add_child(tray)
	T3.add(g.scene, root)
	root.position = home

func butlerSay(text: String, big := false) -> void:
	var g = game
	var B := butler
	if big: g.hud.say(BUTLER, text, 3.6)
	if room == null and B.ch != null:
		var root := _root(B.ch)
		g.fx.text(root.position, text, {"bubble": true, "size": 0.32, "life": 3.2, "follow": root, "off": 1.35})

# ===== КОМНАТЫ =====
## Оболочка комнаты из набора rooms.glb (tools/blender/rooms.py): стены, свод, пол и окна — одним мешем.
## Дверь назад в тронный зал — в стене +Z (стрельчатый проём), портал — в глубине проёма.
## R.ops — проёмы по сторонам {"N": [[центр, полуширина], …]}: стены между ними получают невидимые коробки для следов.
func kitShell(R: Dictionary) -> void:
	var g: G3 = R.group
	R["lights"] = []; R["halos"] = []; R["flames"] = []
	for n in R.kit: kit(R, n, Vector3.ZERO, 0.0, 0.0)
	var hz: float = R.hz
	var portal := portalMesh(2.1, 3.25); portal.position = Vector3(0, 1.62, hz + 0.3); portal.rotation.y = PI; g.add_child(portal)
	R["portal"] = portal
	var s := makeSign("Тронный зал", "подойди к двери", 1.2, 0.45, "dark"); s.position = Vector3(0, 3.95, hz - 0.1); s.rotation.y = PI; g.add_child(s)
	R["exit"] = Vector3(R.cx, 0, R.cz + hz - 0.55)
	R["entry"] = Vector3(R.cx, 0, R.cz + hz - 2.1)
	wallMarks(R)

func wallMarks(R: Dictionary) -> void:
	var hx: float = R.hx; var hz: float = R.hz; var ys: float = R.get("ys", R.h)
	var ops: Dictionary = R.get("ops", {})
	for side in R.get("markSides", "NSWE"):
		var half: float = hx if side in "NS" else hz
		var cut: Array = (ops.get(side, []) as Array).duplicate()
		if side == "S": cut.append([0.0, 1.05])
		cut.sort_custom(func(a, b): return a[0] < b[0])
		var a0 := -half
		var segs := []
		for c in cut:
			segs.append([a0, float(c[0]) - float(c[1]) - 0.1]); a0 = float(c[0]) + float(c[1]) + 0.1
		segs.append([a0, half])
		for sg in segs:
			var L: float = sg[1] - sg[0]
			if L < 0.3: continue
			var m: float = (sg[0] + sg[1]) / 2
			var p: Vector3; var sz: Vector3
			match side:
				"N": p = Vector3(m, ys / 2, -hz - 0.2); sz = Vector3(L, ys, 0.4)
				"S": p = Vector3(m, ys / 2, hz + 0.2); sz = Vector3(L, ys, 0.4)
				"W": p = Vector3(-hx - 0.2, ys / 2, m); sz = Vector3(0.4, ys, L)
				_: p = Vector3(hx + 0.2, ys / 2, m); sz = Vector3(0.4, ys, L)
			markBox(R, p, sz)

func markBox(R: Dictionary, p: Vector3, sz: Vector3, yaw := 0.0) -> void:
	breakable(R, HallKit.proxy(R.group, Transform3D(Basis(Vector3.UP, yaw), p), sz), "stone", 1e9, {"box": true, "fixed": true})

## настенные факелы [[позиция, поворот], …]: модель — одна сетка, огонь — частицы, свет — в шейдер, ореол — GlowFX
func sconces(R: Dictionary, list: Array, color := 0xff9a48, energy := 3.0, rng := 6.0) -> void:
	var o := Vector3(R.cx, 0, R.cz)
	var xfs := []
	for s in list:
		var p: Vector3 = s[0]
		var b := Basis(Vector3.UP, float(s[1]))
		xfs.append(Transform3D(b, p))
		var f: Vector3 = p + b * Vector3(0, 0.36, 0.32)
		R.flames.append(o + f)
		R.lights.append({"pos": o + f + Vector3(0, 0.3, 0), "color": color, "energy": energy, "range": rng, "flicker": 1.0})
		R.halos.append({"pos": f + Vector3(0, 0.1, 0), "color": color, "size": 0.9, "k": 0.5})
	HallKit.multi(R.group, "rm_sconce", xfs, 0.012)

## огонь в чаше/корзине: свет, ореол, частицы (top — высота огня в модели)
func fireAt(R: Dictionary, p: Vector3, top: float, color := 0xff9040, energy := 5.0, rng := 7.0, halo := 1.6, particles := true) -> void:
	var o := Vector3(R.cx, 0, R.cz)
	var f := p + Vector3(0, top, 0)
	if particles: R.flames.append(o + f)
	R.lights.append({"pos": o + f + Vector3(0, 0.4, 0), "color": color, "energy": energy, "range": rng, "flicker": 1.0})
	R.halos.append({"pos": f + Vector3(0, 0.15, 0), "color": color, "size": halo, "k": 0.55})

## свет без огня (окно, руны, лава): только для шейдера окружения
func glowLight(R: Dictionary, p: Vector3, color, energy: float, rng: float, flicker := 0.0) -> void:
	R.lights.append({"pos": Vector3(R.cx, 0, R.cz) + p, "color": color, "energy": energy, "range": rng, "flicker": flicker})

## в конце сборки: все ореолы комнаты одним мультимешем, лучи окон — другим
func roomGlow(R: Dictionary, shafts := []) -> void:
	if not R.halos.is_empty(): GlowFX.halos(R.group, R.halos, "halos")
	if not shafts.is_empty(): GlowFX.shafts(R.group, shafts, "shafts", GlowFX.roomShaftMat())

## живой обитатель комнаты (гоблин-кузнец, генерал): полная анимация, только пока комната видна
## Возвращает запись обитателя (A.ch — персонаж) или пустой словарь.
## Роли: idle — стоит; smith — бьёт молотом (искры в hit); pump — качает меха; count — пересчитывает золото (блеск в hit)
func roomActor(R: Dictionary, kind: String, model: String, race, sc: float, pos: Vector3, yaw: float, role: String, ph := 0.0, hit := Vector3.ZERO) -> Dictionary:
	var opts := {"model": model}
	if race != null: opts["race"] = race
	var ch = buildCharacter(kind, 0, opts)
	if ch == null: return {}
	var root := _root(ch)
	root.scale = Vector3.ONE * sc; root.position = pos; root.rotation.y = yaw
	(R.group as Node3D).add_child(root)
	if not R.has("actors"): R["actors"] = []
	var A := {"ch": ch, "role": role, "ph": ph, "t": randf() * 3, "last": 0.0, "hit": Vector3(R.cx, 0, R.cz) + hit}
	R.actors.append(A)
	return A

## деталь из набора на часть тела персонажа: at — точка в долях габарита части (0…1 по x, y, z; лицо — +Z), off — сдвиг, м
func _attach(ch, part: String, name: String, at: Vector3, off := Vector3.ZERO, outline := 0.01) -> M3:
	var P = _f(_f(ch, "parts", {}), part)
	if P == null or not HallKit.has(name): return null
	var bb := AABB()
	for c in (P as Node3D).get_children():
		if c is MeshInstance3D: bb = (c as MeshInstance3D).get_aabb(); break
	var m := HallKit.mesh(name, outline)
	m.position = bb.position + bb.size * at + off
	(P as Node3D).add_child(m)
	return m

## гоблин с вещью в правой лапе (факел, слиток): оружие спрятано
func _goblin(R: Dictionary, pos: Vector3, yaw: float, role: String, held: String, sc := 0.7, hit := Vector3.ZERO) -> Dictionary:
	var A := roomActor(R, "warrior", "rogue_h", "orc", sc, pos, yaw, role, randf(), hit)
	if A.is_empty(): return A
	_hideWeapons(A.ch)
	var m := _attach(A.ch, "foreR", held, Vector3(0.5, 0.0, 0.6), Vector3(0, 0.02, 0.0), 0.008)
	if m != null and held == "rm_hand_torch":
		A["torch"] = m; m.scale = Vector3.ONE * 1.3
	if m != null and held == "rm_gold_bar": m.rotation = Vector3(0.0, 0.3, 0.0)
	return A

func buildBedroom(R: Dictionary) -> void:
	var g: G3 = R.group
	R["flameCol"] = [0xd890ff, 0x9a40ff]
	# кровать с балдахином: рама и постель ломаются по отдельности
	var bed := kit(R, "rm_bed_frame", Vector3(-2.6, 0, -3.0), 0.0, 0.02)
	var linen := kit(R, "rm_bed_linen", Vector3(-2.6, 0, -3.0), 0.0, 0.015)
	breakable(R, bed, "wood", 240, {"falls": [{"mesh": linen, "mat": "cloth", "groundY": 0.1}]}); breakable(R, linen, "cloth", 60)
	solid(R, -2.6, -3.0, 1.25, 1.55, bed)
	var bs := makeSign("Кровать", "Матрас набит перьями грифона. Под подушкой — план захвата мира. Версия 47.", 1.2, 0.72, "paper", {"size": 34})
	bs.position = Vector3(-0.85, 1.6, -4.95); g.add_child(bs)
	# тапочки с рожками
	for sx in [-1, 1]:
		var sl := prop([{"g": Geo.box(0.16, 0.08, 0.32), "c": 0x6a2a9a}, {"g": Geo.sphere(0.08, 10, 8), "c": 0x7a3ab0, "p": [0, 0.04, 0.1], "s": [1, 0.6, 1]}, {"g": Geo.cone(0.025, 0.12, 6), "c": 0xf0e0c0, "p": [-0.05, 0.1, 0.12], "r": [0, 0, 0.5]}, {"g": Geo.cone(0.025, 0.12, 6), "c": 0xf0e0c0, "p": [0.05, 0.1, 0.12], "r": [0, 0, -0.5]}], 0.008)
		sl.position = Vector3(-1.1 + sx * 0.12, 0.04, -1.05); sl.rotation.y = 0.2 * sx; g.add_child(sl)
	var ss := makeSign("", "Тапочки. Грозные.", 0.6, 0.18, "paper", {"size": 40}); ss.rotation.x = -PI / 2; ss.position = Vector3(-1.1, 0.02, -0.65); g.add_child(ss)
	# гардероб у восточной стены
	var wr := kit(R, "rm_wardrobe", Vector3(4.5, 0, -3.2), -PI / 2, 0.02)
	breakable(R, wr, "wood", 200); solid(R, 4.5, -3.2, 0.45, 0.75, wr)
	var ws := makeSign("Гардероб", "12 одинаковых чёрных плащей. И один розовый — подарок, не спрашивай.", 1.0, 0.8, "paper", {"size": 30})
	ws.position = Vector3(4.95, 1.55, -1.3); ws.rotation.y = -PI / 2; g.add_child(ws)
	# зеркало
	var mirror := kit(R, "prop_mirror", Vector3(-4.86, 1.95, 2.0), -PI / 2, 0.02)
	breakable(R, mirror, "crystal", 60)
	var mcap := makeSign("Зеркало одержимости", "Свет мой зеркальце... — ...ты прекрасен. Ужасающе. Рога сегодня особенно блестят.", 1.1, 0.42, "paper", {"size": 28})
	mcap.position = Vector3(-4.95, 0.62, 2.0); mcap.rotation.y = PI / 2; g.add_child(mcap)
	var hs := kit(R, "prop_helm_stand", Vector3(3.5, 0, 3.6), -0.6)
	var helm := kit(R, "prop_helm", Vector3(3.5, 1.47, 3.6), -0.6 + PI, 0.012)
	breakable(R, hs, "wood", 70, {"falls": [{"mesh": helm, "mat": "metal", "groundY": 0.18}]}); breakable(R, helm, "metal", 90)
	solid(R, 3.5, 3.6, 0.3, 0.3, hs)
	# список дел и календарь
	var todo := makeSign("Дела на сегодня", "1. Захватить мир\n2. Купить новые тапки (эти съела крыса)\n3. Покормить крысу\n4. Разобраться с пророчеством — перенесено на завтра\n5. Улыбаться героям перед боем", 1.3, 1.3, "paper", {"size": 30, "left": true})
	todo.position = Vector3(4.95, 1.85, 1.0); todo.rotation.y = -PI / 2; g.add_child(todo)
	var cal := makeSign("Календарь", "Дней без героев:\n0", 0.9, 0.9, "paper", {"size": 52})
	cal.position = Vector3(3.85, 2.0, -4.95); g.add_child(cal)
	R["cal"] = cal
	# ковёр, тумбочка со свечой
	kit(R, "rm_rug", Vector3(0.7, 0, 0.8), 0.3, 0.0)
	var ns := kit(R, "rm_nightstand", Vector3(-0.9, 0, -4.5), 0.0, 0.012)
	breakable(R, ns, "wood", 60); solid(R, -0.9, -4.5, 0.32, 0.27, ns)
	fireAt(R, Vector3(-0.9, 0, -4.5), 0.95, 0xffb060, 1.6, 3.5, 0.4)
	sconces(R, [[Vector3(0, 2.3, -4.8), 0.0], [Vector3(-4.8, 2.3, 0), PI / 2], [Vector3(4.8, 2.3, 0), -PI / 2]], 0xb070ff, 2.6, 6.0)
	# лунный свет из окон
	glowLight(R, Vector3(-4.2, 2.4, -2.5), 0x6a7aff, 2.4, 5.5)
	glowLight(R, Vector3(4.2, 2.4, 2.5), 0x6a7aff, 2.4, 5.5)
	roomGlow(R, [{"from": Vector3(-5.3, 2.4, -2.5), "dir": Vector3(1, -0.8, 0.35), "len": 4.6, "width": 0.7, "color": 0x8a9aff, "k": 0.24},
		{"from": Vector3(5.3, 2.4, 2.5), "dir": Vector3(-1, -0.8, -0.35), "len": 4.6, "width": 0.7, "color": 0x8a9aff, "k": 0.24}])
	R["scene"] = [0.8, 0.8, 4.2, 3.0, 0.35]
	R["views"] = [{"n": "1_entry", "p": Vector3(0, 1.7, 3.8), "look": Vector3(0, 2.4, -5)}, {"n": "2_corner", "p": Vector3(3.0, 1.75, 1.2), "look": Vector3(-3.4, 1.4, -4.0)},
		{"n": "3_up", "p": Vector3(0, 1.7, 0), "look": Vector3(0.5, 6.0, -2.0)}]
	# Мистер Пушистик — плюшевый дракончик, его можно взять и бросить в героев
	addProp(R, func(): return {"mesh": prop([{"g": Geo.sphere(0.2, 12, 10), "c": 0xb070e0}, {"g": Geo.sphere(0.13, 12, 10), "c": 0xc890f0, "p": [0, 0.24, 0.04]}, {"g": Geo.sphere(0.03, 6, 6), "c": 0x101010, "p": [-0.05, 0.27, 0.15]}, {"g": Geo.sphere(0.03, 6, 6), "c": 0x101010, "p": [0.05, 0.27, 0.15]}, {"g": Geo.cone(0.04, 0.12, 6), "c": 0xffe0a0, "p": [-0.07, 0.36, 0], "r": [0, 0, 0.4]}, {"g": Geo.cone(0.04, 0.12, 6), "c": 0xffe0a0, "p": [0.07, 0.36, 0], "r": [0, 0, -0.4]}, {"g": Geo.cone(0.12, 0.25, 4), "c": 0x8a40c0, "p": [0, 0.06, -0.2], "r": [-1.2, 0, 0]}, {"g": Geo.box(0.3, 0.02, 0.14), "c": 0x9a50d0, "p": [-0.2, 0.12, -0.04], "r": [0, 0, 0.5]}, {"g": Geo.box(0.3, 0.02, 0.14), "c": 0x9a50d0, "p": [0.2, 0.12, -0.04], "r": [0, 0, -0.5]}], 0.01), "radius": 0.24, "mass": 0.6, "label": "Мистер Пушистик", "mat": "wood"}, -2.4, -3.3, {"y": 0.95, "rot": 0.3, "squeak": true, "hp": 999})

func buildTreasury(R: Dictionary) -> void:
	var g: G3 = R.group
	# груды золота с самоцветами — ломаются, раскатываясь монетами
	for p in [["rm_gold_pile_a", Vector3(-4.4, 0, -3.0), 0.4, 1.6], ["rm_gold_pile_b", Vector3(4.3, 0, -2.9), 2.1, 1.1],
			["rm_gold_pile_c", Vector3(-5.9, 0, 1.0), 0.0, 0.6], ["rm_gold_pile_c", Vector3(5.6, 0, 1.4), 1.3, 0.6], ["rm_gold_pile_b", Vector3(-4.6, 0, 4.3), 0.8, 1.1]]:
		var m := kit(R, p[0], p[1], p[2], 0.015)
		var r: float = p[3]
		breakable(R, m, "metal", 90); solid(R, p[1].x, p[1].z, r * 0.7, r * 0.7, m)
	# сундуки: демонический переполнен золотом, крышки откинуты
	for c in [["rm_chest_demon", "rm_chest_demon_lid", Vector3(-2.0, 0, -4.7), 0.25, 0.7, 0.4], ["rm_chest_gold", "rm_chest_lid", Vector3(2.35, 0, -4.9), -0.15, 0.5, 0.3]]:
		var yaw: float = c[3]
		var body := kit(R, c[0], c[2], yaw, 0.015)
		var lid := kit(R, c[1], c[2] + Basis(Vector3.UP, yaw) * Vector3(0, c[4], -c[5]), yaw, 0.012)
		breakable(R, body, "wood", 160, {"falls": [{"mesh": lid, "mat": "wood", "groundY": 0.2}]}); breakable(R, lid, "wood", 60)
		solid(R, c[2].x, c[2].z, 0.6, 0.45, body)
	for b in [[Vector3(-2.9, 0, -5.3), 0.4], [Vector3(5.8, 0, -0.6), -0.3]]:
		var gb := kit(R, "rm_gold_bars", b[0], b[1], 0.012)
		breakable(R, gb, "metal", 120)
	for b in [[Vector3(6.1, 0, -1.3), 0.5], [Vector3(-6.2, 0, -0.2), 2.0], [Vector3(3.3, 0, -5.4), 1.0]]:
		breakable(R, kit(R, "rm_sack", b[0], b[1], 0.012), "wood", 40)
	# реликвия: меч Первого Владыки парит над рунным постаментом
	var ped := kit(R, "rm_pedestal_rune", Vector3(0, 0, -2.3), 0.0, 0.015)
	var sw := kit(R, "rm_sword_glow", Vector3(0, 1.22, -2.3), 0.0, 0.012)
	breakable(R, ped, "stone", 200, {"falls": [{"mesh": sw, "mat": "metal", "groundY": 0.05}]}); breakable(R, sw, "metal", 300)
	solid(R, 0, -2.3, 0.35, 0.35, ped)
	R["relic"] = {"m": sw, "y": 1.22, "t": 0.0}
	var rs := makeSign("Реликвия", "Меч Первого Владыки. Охраняет казну лучше стражи. И честнее.", 1.2, 0.4, "gold", {"size": 30})
	rs.rotation.x = -PI / 2; rs.position = Vector3(0, 0.02, -1.55); g.add_child(rs)
	fireAt(R, Vector3(0, 0, -2.3), 1.6, 0x60c8ff, 3.0, 5.0, 1.4, false)
	# запасная корона на подушке, книга долгов
	var cp := kit(R, "rm_pedestal_rune", Vector3(3.0, 0, 0.6), 0.3, 0.015)
	var cush := kit(R, "rm_cushion", Vector3(3.0, 1.05, 0.6), 0.3, 0.012)
	breakable(R, cp, "stone", 90, {"falls": [{"mesh": cush, "mat": "cloth", "groundY": 0.1}]}); solid(R, 3.0, 0.6, 0.35, 0.35, cp)
	addProp(R, func(): return kitItem("prop_crown", "Корона (запасная)", "metal", 0.8), 3.0, 0.6, {"y": 1.32, "hp": 999})
	var cs := makeSign("", "Корона (запасная). Основную украл герой. Опять.", 0.9, 0.3, "gold", {"size": 34}); cs.rotation.x = -PI / 2; cs.position = Vector3(3.0, 0.02, 1.25); g.add_child(cs)
	var bp := kit(R, "rm_pedestal_rune", Vector3(-3.0, 0, 0.6), -0.3, 0.015)
	var book := kit(R, "rm_book_glow", Vector3(-3.0, 1.05, 0.6), -0.3, 0.01)
	breakable(R, bp, "stone", 90, {"falls": [{"mesh": book, "mat": "wood", "groundY": 0.05}]}); breakable(R, book, "wood", 40)
	solid(R, -3.0, 0.6, 0.35, 0.35, bp)
	var bks := makeSign("", "Книга долгов. Должны все герои. Многие — жизнь.", 0.9, 0.3, "gold", {"size": 34}); bks.rotation.x = -PI / 2; bks.position = Vector3(-3.0, 0.02, 1.25); g.add_child(bks)
	# конторка казначея у восточной стены, счета над ней
	var desk := kit(R, "rm_desk", Vector3(6.0, 0, 3.0), -PI / 2, 0.02)
	solid(R, 6.0, 3.0, 0.5, 1.05, desk)
	for i in 5:
		var pp := M3.new(Geo.plane(0.3, 0.4), toon(0xe8dcc0)); pp.rotation = Vector3(-PI / 2, 0, (randf() - 0.5) * 0.8); pp.position = Vector3(6.0 + (randf() - 0.5) * 0.3, 0.905, 2.2 + i * 0.4); g.add_child(pp)
	var ink := kit(R, "prop_quill_ink", Vector3(6.15, 0.9, 3.85), 0.4, 0.008)
	var ledger := kit(R, "prop_ledger", Vector3(5.85, 0.9, 3.0), PI / 2 + 0.15, 0.01)
	var pouch := kit(R, "prop_pouch", Vector3(6.0, 0.9, 2.1), 0.5, 0.01)
	breakable(R, ledger, "wood", 40); breakable(R, ink, "crystal", 20); breakable(R, pouch, "wood", 40)
	breakable(R, desk, "wood", 160, {"falls": [{"mesh": ledger, "mat": "wood", "groundY": 0.07}, {"mesh": ink, "mat": "crystal", "groundY": 0.06}, {"mesh": pouch, "mat": "wood", "groundY": 0.1}]})
	var bill := makeSign("Счёт", "Гильдия строителей. Ремонт ворот: 3-й раз за месяц. 500 золотых. Просим героев выбивать ворота аккуратнее.", 1.1, 0.95, "paper", {"size": 28})
	bill.position = Vector3(6.95, 2.15, 1.6); bill.rotation.y = -PI / 2; g.add_child(bill)
	var comp := makeSign("Жалоба", "От Гильдии авантюристов: «В вашем подземелье слишком много подземелья и слишком мало выживших».", 1.1, 0.95, "paper", {"size": 28})
	comp.position = Vector3(6.95, 2.3, 2.95); comp.rotation.y = -PI / 2; g.add_child(comp)
	reportSign = makeSign("Отчёт", "", 1.1, 0.95, "paper", {"size": 28, "live": true})
	reportSign.position = Vector3(6.95, 2.15, 4.3); reportSign.rotation.y = -PI / 2; g.add_child(reportSign)
	# автопортрет в золочёной раме
	var portrait := Toon.canvasTex(256, 320, func(c, w, h) -> void:
		var gr = c.createLinearGradient(0, 0, 0, h); gr.addColorStop(0, "#3a1060"); gr.addColorStop(1, "#0a0410"); c.fillStyle = gr; c.fillRect(0, 0, w, h)
		c.fillStyle = "#1a0a24"; c.beginPath(); c.ellipse(128, 150, 60, 72, 0, 0, 7); c.fill(); c.fillRect(48, 210, 160, 120)
		c.fillStyle = "#e8d8b0"; c.beginPath(); c.moveTo(80, 100); c.lineTo(50, 30); c.lineTo(100, 90); c.fill(); c.beginPath(); c.moveTo(176, 100); c.lineTo(206, 30); c.lineTo(156, 90); c.fill()
		c.fillStyle = "#e080ff"; c.shadowColor = "#c040ff"; c.shadowBlur = 16; c.fillRect(98, 140, 20, 8); c.fillRect(138, 140, 20, 8)
	)
	var fr := kit(R, "rm_frame", Vector3(-6.97, 2.7, -3.0), PI / 2, 0.01)
	breakable(R, fr, "wood", 60)
	var pf := M3.new(Geo.plane(1.5, 1.85), BasicMat.new({"map": portrait})); pf.position = Vector3(-6.95, 2.7, -3.0); pf.rotation.y = PI / 2; g.add_child(pf)
	var pc := makeSign("", "Автопортрет. Скромный. Художник был отпущен (из пасти мимика).", 1.3, 0.38, "gold", {"size": 34}); pc.position = Vector3(-6.95, 1.45, -3.0); pc.rotation.y = PI / 2; g.add_child(pc)
	# мимик
	var chest := G3.new(); chest.position = Vector3(-5.0, 0, 2.4); chest.rotation.y = PI / 2 + 0.25; g.add_child(chest)
	var cb := HallKit.mesh("rm_mimic_body", 0.015); chest.add_child(cb)
	var lidP := G3.new(); lidP.position = Vector3(0, 0.6, -0.325); chest.add_child(lidP)
	var lid := HallKit.mesh("rm_mimic_lid", 0.012); lidP.add_child(lid)
	breakable(R, cb, "wood", 150); breakable(R, lid, "wood", 80)
	solid(R, -5.0, 2.4, 0.55, 0.55, cb)
	var fwd := Basis(Vector3.UP, PI / 2 + 0.25) * Vector3(0, 0, 1)
	var ms := makeSign("", "Обычный сундук. Не мимик.", 0.8, 0.25, "paper", {"size": 40}); ms.position = Vector3(-5.0, 0.02, 2.4) + fwd * 0.75; ms.rotation = Vector3(-PI / 2, 0, 0); g.add_child(ms)
	mimic = {"R": R, "chest": chest, "lidP": lidP, "cb": cb, "t": 0.0, "bite": 0.0, "line": 0, "cd": 0.0, "at": Vector3(R.cx - 5.0, 0, R.cz + 2.4)}
	# гоблины-счетоводы: один стучит костяшками счётов за конторкой, другой пересчитывает слитки у груды золота
	var ab := kit(R, "rm_abacus", Vector3(6.02, 0.9, 3.5), PI / 2 - 0.25, 0.006)
	var cs2 := kit(R, "rm_coin_stacks", Vector3(6.05, 0.9, 2.55), 0.3, 0.006)
	breakable(R, ab, "wood", 30); breakable(R, cs2, "metal", 40)
	_goblin(R, Vector3(5.2, 0, 3.15), PI / 2, "count", "rm_gold_bar", 0.74, Vector3(6.0, 0.95, 3.4))
	_goblin(R, Vector3(-3.25, 0, -1.85), atan2(-1.1, -1.15), "count", "rm_gold_bar", 0.7, Vector3(-4.1, 0.7, -2.7))
	var cs3 := kit(R, "rm_coin_stacks", Vector3(-3.2, 0, -2.75), 1.1, 0.008)
	breakable(R, cs3, "metal", 40)
	# мешки с золотом можно швырять
	for xz in [[1.6, 3.4], [2.3, 3.9], [-2.4, 3.6]]:
		addProp(R, func(): return kitItem("rm_sack", "Мешок золота", "wood", 2.5), xz[0], xz[1])
	# факелы на пилястрах; тёплый свет золота
	sconces(R, [[Vector3(-2.333, 2.7, -5.8), 0.0], [Vector3(2.333, 2.7, -5.8), 0.0], [Vector3(-6.8, 2.7, 0), PI / 2], [Vector3(6.8, 2.7, 0), -PI / 2],
		[Vector3(-2.333, 2.7, 5.8), PI], [Vector3(2.333, 2.7, 5.8), PI]], 0xffa050, 3.0, 6.5)
	glowLight(R, Vector3(-4.4, 1.2, -3.0), 0xffc040, 2.2, 4.0)
	R.halos.append({"pos": Vector3(-4.4, 1.0, -3.0), "color": 0xffc040, "size": 3.2, "k": 0.18, "flicker": 0.0})
	R.halos.append({"pos": Vector3(4.3, 0.8, -2.9), "color": 0xffc040, "size": 2.4, "k": 0.16, "flicker": 0.0})
	roomGlow(R)
	R["scene"] = [0.85, 0.8, 4.4, 3.0, 0.4]

func _goreItem(kind: String, mat: String) -> Dictionary:
	var m = game.gore.call(kind)
	var d: Dictionary = (m as Dictionary).duplicate() if m is Dictionary else {"mesh": _f(m, "mesh"), "radius": _f(m, "radius", 0.3), "mass": _f(m, "mass", 1.0), "label": _f(m, "label", "")}
	d["mat"] = mat
	return d

## Кузница — лавовая пещера (референс «кузница»): лава слева (x < −4.3), горны у дальней стены, гоблины-кузнецы
const FORGE_RIVER_X := -4.3
func buildForge(R: Dictionary) -> void:
	var g: G3 = R.group
	# горны: большой (закалка) и малый; трубы уходят в свод
	var fb := kit(R, "rm_furnace", Vector3(1.2, 0, -4.6), 0.0, 0.025)
	breakable(R, fb, "stone", 1e9, {"box": true, "fixed": true})
	solid(R, 1.2, -4.6, 1.15, 0.85, fb)
	var fs2 := kit(R, "rm_furnace_small", Vector3(5.0, 0, -4.4), -0.35, 0.02)
	breakable(R, fs2, "stone", 1e9, {"box": true, "fixed": true})
	solid(R, 5.0, -4.4, 0.85, 0.75, fs2)
	fire = Vector3(R.cx + 1.2, 0.8, R.cz - 4.0)
	var fsn := makeSign("Горн", "Подержи клинок в огне — закалишь: урон ×1.5 до конца следующей волны.", 1.4, 0.7, "wood", {"size": 30})
	fsn.position = Vector3(2.33, 0.95, -4.6); fsn.rotation.y = PI / 2; g.add_child(fsn)
	var bel := kit(R, "rm_bellows", Vector3(-0.5, 0, -4.4), PI / 2, 0.015)
	breakable(R, bel, "wood", 90); solid(R, -0.5, -4.4, 0.6, 0.35, bel)
	# наковальня
	var anvil := kit(R, "prop_anvil", Vector3(1.4, 0, -1.6), PI, 0.02)
	var hammer := kit(R, "prop_forge_hammer", Vector3(1.45, 0.78, -1.52), 0.35, 0.01)
	var tongs := kit(R, "prop_tongs", Vector3(1.25, 0.735, -1.7), -0.25, 0.008)
	breakable(R, anvil, "metal", 220, {"falls": [{"mesh": hammer, "mat": "metal", "groundY": 0.1}, {"mesh": tongs, "mat": "metal", "groundY": 0.05}]})
	solid(R, 1.4, -1.6, 0.5, 0.25, anvil)
	var q := kit(R, "rm_quench", Vector3(3.2, 0, -2.4), 0.0, 0.015)
	breakable(R, q, "wood", 80); solid(R, 3.2, -2.4, 0.45, 0.3, q)
	# точильный круг
	var gb := kit(R, "rm_grind_base", Vector3(4.8, 0, 0.6), 0.0, 0.015)
	var wh := kit(R, "rm_grind_stone", Vector3(4.8, 0.98, 0.6), 0.0, 0.012)
	wheel = wh; breakable(R, gb, "wood", 100, {"falls": [{"mesh": wh, "mat": "stone", "groundY": 0.42}]}); breakable(R, wh, "stone", 120)
	solid(R, 4.8, 0.6, 0.45, 0.35, gb)
	# доспехи и запасное оружие у восточной стены
	var ar := kit(R, "rm_armor_rack", Vector3(6.2, 0, -1.4), -PI / 2, 0.02)
	breakable(R, ar, "metal", 200); solid(R, 6.2, -1.4, 0.3, 1.2, ar)
	var wb := kit(R, "rm_weapon_board", Vector3(6.75, 2.3, 2.6), PI, 0.015)
	breakable(R, wb, "wood", 90)
	var Wp = _cls("Weapons")
	if Wp != null:
		var all: Array = _const("Weapons", "WEAPONS", []) + _const("Weapons", "LOOSE_WEAPONS", [])
		for i in mini(7, all.size()):
			var m: Node3D = Wp.buildWeaponMesh(all[i]); m.position = Vector3(6.55, 1.55, 1.2 + i * 0.45); m.rotation = Vector3.ZERO; m.scale = Vector3.ONE * 0.85; g.add_child(m)
	var rs := makeSign("Стойка", "Запасное оружие. Не трогать — это на чёрный день. Каждый день чёрный.", 1.3, 0.55, "wood", {"size": 30})
	rs.position = Vector3(6.6, 3.3, 2.6); rs.rotation.y = -PI / 2; g.add_child(rs)
	# чучело героя
	var dum := kit(R, "bk_dummy", Vector3(2.6, 0, 2.4), PI + 0.4, 0.015)
	breakable(R, dum, "wood", 120); solid(R, 2.6, 2.4, 0.3, 0.3, dum)
	var ds := makeSign("Чучело Героя пророчества", "Тренировочное. Пятьдесят третье по счёту.", 1.2, 0.5, "paper", {"size": 32, "titleSize": 36})
	ds.position = Vector3(2.6, 0.02, 3.3); ds.rotation.x = -PI / 2; g.add_child(ds)
	for b in [[Vector3(5.9, 0, 4.4), "rm_barrel", 0.2], [Vector3(5.2, 0, 5.1), "rm_crate", 0.5], [Vector3(6.1, 0, 5.2), "rm_barrel", 1.0]]:
		var m := kit(R, b[1], b[0], b[2], 0.012)
		breakable(R, m, "wood", 50); solid(R, b[0].x, b[0].z, 0.35, 0.35, m)
	# ведро и бочка с водой — можно бросать
	addProp(R, func(): return _goreItem("barrel", "wood"), -1.6, 2.6)
	addProp(R, func(): return {"mesh": prop([{"g": Geo.cylinder(0.17, 0.13, 0.3, 10), "c": 0x6a6a78}, {"g": Geo.torus(0.16, 0.01, 4, 12), "c": 0x3a3a44, "p": [0, 0.17, 0], "r": [PI / 2, 0, 0]}], 0.01), "radius": 0.18, "mass": 1.0, "label": "Ведро", "mat": "metal"}, -2.4, 1.6)
	# лава: в неё не зайти (берег — граница), свет снизу, ореолы
	solid(R, -6.2, 0, 1.9, 6.6)
	R["lava"] = {"x0": -6.9, "x1": FORGE_RIVER_X - 0.2}
	for z in [-3.6, 0.4, 4.2]:
		glowLight(R, Vector3(-5.6, 0.6, z), 0xff5a18, 6.0, 7.5, 0.25)
		R.halos.append({"pos": Vector3(-5.6, -0.1, z), "color": 0xff5010, "size": 4.0, "k": 0.22, "flicker": 0.3})
	glowLight(R, Vector3(-5.4, 3.5, -5.3), 0xff6a20, 5.0, 7.0, 0.3)
	for y in [0.8, 2.6, 4.4]: R.halos.append({"pos": Vector3(-5.6, y, -5.6), "color": 0xff6a20, "size": 2.4, "k": 0.3, "flicker": 0.4})
	# огонь горнов — внутри устьев (без частиц пламени; искры рисует updateRoomLife)
	fireAt(R, Vector3(1.2, 0, -3.8), 0.75, 0xff8030, 7.0, 7.5, 1.5, false)
	fireAt(R, Vector3(5.0, 0, -4.4) + Basis(Vector3.UP, -0.35) * Vector3(0, 0, 0.6), 0.55, 0xff8030, 4.0, 6.0, 1.1, false)
	roomGlow(R)
	R["scene"] = [0.55, 0.6, 3.2, 4.0, 0.5]
	# гоблины-кузнецы: один бьёт молотом по наковальне, другой качает меха
	roomActor(R, "warrior", "rogue_h", "orc", 0.66, Vector3(1.4, 0, -0.85), PI, "smith", 0.0, Vector3(1.4, 0.85, -1.6))
	roomActor(R, "warrior", "rogue_h", "orc", 0.66, Vector3(-1.3, 0, -4.4), PI / 2, "pump", 0.4)

func buildKitchen(R: Dictionary) -> void:
	var g: G3 = R.group
	# очаг у северной стены, котёл на треноге над огнём посреди кухни
	var hearth := kit(R, "rm_hearth", Vector3(0, 0, -5.0), 0.0, 0.02)
	breakable(R, hearth, "stone", 1e9, {"box": true, "fixed": true}); solid(R, 0, -4.55, 1.35, 0.5, hearth)
	var pot := kit(R, "bk_cauldron_fire", Vector3(0, 0, -2.2), 0.3, 0.015)
	breakable(R, pot, "metal", 400); solid(R, 0, -2.2, 0.6, 0.6, pot)
	var soup := M3.new(Geo.circle(0.42, 20), BasicMat.new({"color": 0x70e060})); soup.rotation.x = -PI / 2; soup.position = Vector3(0, 1.2, -2.2); g.add_child(soup)
	cauldron = {"at": Vector3(R.cx, 1.2, R.cz - 2.2), "soup": soup, "t": 0.0, "y": 1.2}
	var cs := makeSign("Котёл", "Брось сюда что угодно — сварю. Восстанавливает ману и здоровье.", 1.2, 0.6, "wood", {"size": 30})
	cs.position = Vector3(-2.2, 2.4, -4.95); g.add_child(cs)
	var menu := makeSign("Меню недели", "Пн — похлёбка из драконьих хвостиков\nВт — пирог с паутиной\nСр — грибы подземелья (светятся не все)\nЧт — «Сюрприз некроманта»\nПт — что приползёт\nСб — пир в честь себя\nВс — разгрузочный день: только души", 1.6, 1.6, "paper", {"size": 30, "left": true})
	menu.position = Vector3(-4.95, 2.0, -1.0); menu.rotation.y = PI / 2; g.add_child(menu)
	# стол на одного
	var table := kit(R, "rm_kitchen_table", Vector3(2.8, 0, 0.6), 0.0, 0.02)
	var chair := kit(R, "rm_chair", Vector3(2.8, 0, 1.55), 0.0, 0.015)
	breakable(R, table, "wood", 140); breakable(R, chair, "wood", 80)
	solid(R, 2.8, 0.6, 0.85, 0.55, table); solid(R, 2.8, 1.55, 0.3, 0.3, chair)
	var plate := mesh(Geo.cylinder(0.2, 0.18, 0.03, 14), toon(0xf0f0f0), 0.005); plate.position = Vector3(2.8, 0.885, 0.75); g.add_child(plate)
	var ts := makeSign("", "Стол на одного. Гостей не ждём, гости сами приходят.", 1.0, 0.3, "paper", {"size": 32}); ts.position = Vector3(2.8, 0.02, -0.25); ts.rotation.x = -PI / 2; g.add_child(ts)
	# полка с банками
	var shelf := kit(R, "rm_shelf", Vector3(4.98, 1.7, -2.6), 0.0, 0.01)
	breakable(R, shelf, "wood", 60)
	var jars := [["Сушёные глаза", 0x9ad0ff], ["Соль", 0xffffff], ["Слизь (свежая)", 0x80ff60], ["Не открывать", 0xff6080]]
	for i in jars.size():
		var j := mesh(Geo.cylinder(0.13, 0.13, 0.35, 10), toon(jars[i][1], {"transparent": true, "opacity": 0.85}), 0.01); j.position = Vector3(4.78, 1.91, -3.6 + i * 0.6); g.add_child(j); breakable(R, j, "crystal", 10)
	var js := makeSign("", "Сушёные глаза · Соль · Слизь (свежая) · Не открывать", 2.4, 0.22, "paper", {"size": 30}); js.position = Vector3(4.95, 1.45, -2.6); js.rotation.y = -PI / 2; g.add_child(js)
	for b in [[Vector3(-4.2, 0, 4.1), "rm_barrel", 0.0], [Vector3(-4.3, 0, 3.1), "rm_barrel", 0.7], [Vector3(-3.5, 0, 4.3), "rm_crate", 0.2], [Vector3(4.3, 0, -4.3), "rm_sack", 0.4]]:
		var m := kit(R, b[1], b[0], b[2], 0.012)
		breakable(R, m, "wood", 50); solid(R, b[0].x, b[0].z, 0.35, 0.35, m)
	# овощи и прочее — на столе, бросать в котёл или в героев
	var veg := [
		func(): return {"mesh": prop([{"g": Geo.sphere(0.2, 12, 8), "c": 0xff8a20, "s": [1, 0.8, 1]}, {"g": Geo.cylinder(0.02, 0.03, 0.08, 6), "c": 0x3a6a20, "p": [0, 0.18, 0]}], 0.01), "radius": 0.2, "mass": 1.5, "label": "Тыква"},
		func(): return {"mesh": prop([{"g": Geo.sphere(0.15, 10, 8), "c": 0x80c050}, {"g": Geo.sphere(0.155, 10, 8), "c": 0x60a040, "s": [1, 0.6, 1]}], 0.01), "radius": 0.16, "mass": 0.8, "label": "Капуста"},
		func(): return {"mesh": prop([{"g": Geo.capsule(0.07, 0.25, 4, 8), "c": 0xc88a40, "r": [0, 0, PI / 2]}], 0.01), "radius": 0.14, "mass": 0.4, "label": "Батон"},
		func(): return {"mesh": prop([{"g": Geo.cylinder(0.08, 0.12, 0.26, 10), "c": 0x8a5a3a}, {"g": Geo.torus(0.06, 0.015, 6, 10), "c": 0x8a5a3a, "p": [0.12, 0.02, 0], "r": [0, 0, 0]}], 0.01), "radius": 0.14, "mass": 0.7, "label": "Кувшин"},
	]
	for i in veg.size():
		var mk: Callable = veg[i]
		var mt := "crystal" if i == 3 else "wood"
		addProp(R, func():
			var d: Dictionary = mk.call(); d["mat"] = mt; return d
		, 2.3 + i * 0.32, 0.45 + (i % 2) * 0.25, {"y": 0.88 + 0.15, "hp": 20})
	addProp(R, func(): return _goreItem("crate", "wood"), -3.4, 1.6)
	addProp(R, func(): return _goreItem("barrel", "wood"), -2.2, 3.6)
	fireAt(R, Vector3(0, 0, -4.6), 0.4, 0xff8a30, 6.0, 7.0, 1.4)
	fireAt(R, Vector3(0, 0, -2.2), 0.3, 0xff8a30, 3.5, 5.0, 1.0)
	sconces(R, [[Vector3(-5.0, 2.4, 2.2), PI / 2], [Vector3(5.0, 2.4, -0.2), -PI / 2], [Vector3(-2.6, 2.4, 5.0), PI], [Vector3(2.6, 2.4, 5.0), PI]], 0xffa050, 2.6, 6.0)
	glowLight(R, Vector3(4.2, 2.3, 2.6), 0xff9070, 2.4, 5.0)
	roomGlow(R, [{"from": Vector3(5.3, 2.5, 2.6), "dir": Vector3(-1, -0.6, -0.2), "len": 5.0, "width": 0.7, "color": 0xffa070, "k": 0.3}])
	R["scene"] = [0.75, 0.75, 3.4, 1.5, 0.45]

## Темница (референс «темница»): длинный сводчатый коридор, по бокам камеры за решётками
func buildCellar(R: Dictionary) -> void:
	var g: G3 = R.group
	R["flameCol"] = [0x90ffb0, 0x30c070]
	captives = []
	var lines := [["Выпусти! Я больше не буду!", "Я тут с прошлой пятницы...", "А обед будет?"], ["Пророчество тебя победит!", "...но не сегодня, да?", "Можно мне хотя бы подушку?"]]
	# решётки камер: ломаются (пленник уходит), в проёме — по стене коридора
	var cells := [[-1.0, -4.5], [1.0, -4.5], [-1.0, 1.5]]
	for i in cells.size():
		var sx: float = cells[i][0]; var z: float = cells[i][1]
		var yaw := -sx * PI / 2
		var bm := kit(R, "rm_cell_bars", Vector3(sx * 3.1, 0, z), yaw, 0.008)
		solid(R, sx * 3.1, z, 0.12, 1.15, bm)
		if i < 2:
			var ch = buildCharacter("priest" if i else "warrior", i, {"model": "proc"})
			if ch != null:
				_hideWeapons(ch)
				var root := _root(ch)
				root.scale = Vector3.ONE * 0.66; root.position = Vector3(R.cx + sx * 4.3, 0, R.cz + z); root.rotation.y = yaw; _call(ch, "setFace", ["scared"])
				T3.add(game.scene, root)
				var C := {"R": R, "ch": ch, "home": root.position, "yaw": yaw, "via": Vector3(R.cx + sx * 1.6, 0, R.cz + z), "out": false, "free": false, "gone": false, "t": randf() * 5, "lines": lines[i], "li": 0, "say": 3.0 + i * 4, "bars": bm}
				captives.append(C)
				breakable(R, bm, "metal", 70, {"onBreak": func(_a = null, _b = null): freeCaptive(C)})
			else: breakable(R, bm, "metal", 70)
			var s := makeSign("Камера %d" % (i + 1), "Жрица. Пыталась исцелить Повелителя. Без спроса." if i else "Рыцарь. Вызвал Повелителя на дуэль. Проиграл камню-ножницам-бумаге.", 1.2, 0.55, "paper", {"size": 28})
			s.position = Vector3(sx * 2.93, 2.95, z); s.rotation.y = yaw; s.scale = Vector3.ONE * 0.8; g.add_child(s)
		else: breakable(R, bm, "metal", 70)
	# прикованный скелет-стажёр — в третьей камере
	var sk = buildCharacter("skeleton", 0, {"model": "skel_minion"})
	if sk != null:
		_hideWeapons(sk)
		var sr := _root(sk)
		sr.scale = Vector3.ONE * 0.66; sr.position = Vector3(R.cx - 5.0, 0, R.cz + 1.5); sr.rotation.y = PI / 2
		animate(sk, {"cheer": true, "t": 0.0})
		T3.add(game.scene, sr); intern = sk
	var isn := makeSign("Стажёр", "Спросил про отпуск.", 0.9, 0.4, "paper", {"size": 36}); isn.position = Vector3(-2.93, 2.95, 1.5); isn.rotation.y = PI / 2; g.add_child(isn)
	# четвёртая камера — кладовая: бочки «Слёзы героев»
	for b in [[Vector3(4.2, 0, 1.0), 0.0], [Vector3(4.25, 0, 2.05), 0.6], [Vector3(5.0, 0, 1.5), 1.2]]:
		var m := kit(R, "rm_barrel", b[0], b[1], 0.012)
		breakable(R, m, "wood", 60)
	var bs := makeSign("Слёзы героев", "Урожай 1247 года. Выдержка — до следующего пророчества.", 1.2, 0.6, "wood", {"size": 28})
	bs.position = Vector3(2.93, 2.9, 1.5); bs.rotation.y = -PI / 2; bs.scale = Vector3.ONE * 0.8; g.add_child(bs)
	addProp(R, func(): return _goreItem("barrel", "wood"), 2.2, 6.4)
	addProp(R, func(): return _goreItem("crate", "wood"), -2.2, 7.0)
	addProp(R, func(): return _goreItem("rock", "stone"), -2.3, -2.3)
	# котёл извлечения душ с перегонной колбой — в глубине
	var cru := kit(R, "prop_crucible", Vector3(1.6, 0, -6.8), 0.0, 0.02)
	breakable(R, cru, "metal", 300); solid(R, 1.6, -6.8, 0.65, 0.65, cru)
	for fl in [["prop_flask_0", 0.55, -6.0], ["prop_flask_1", 0.8, -5.75]]:
		var fn: String = fl[0]
		addProp(R, func(): return kitItem(fn, "Зелье", "crystal", 0.4), fl[1], fl[2], {"hp": 15})
	var csub := makeSign("", "Котёл душ. Не пробовать. Особенно фиолетовое.", 1.0, 0.3, "paper", {"size": 32})
	csub.rotation.x = -PI / 2; csub.position = Vector3(1.6, 0.02, -5.7); g.add_child(csub)
	# колесо дознания
	var wf := kit(R, "prop_wheel_frame", Vector3(-1.9, 0, -7.4), 0.3, 0.015)
	var wd := kit(R, "prop_rack_disc", Vector3(-1.9, 1.18, -7.4), 0.3, 0.015)
	breakable(R, wf, "wood", 120, {"falls": [{"mesh": wd, "mat": "metal", "groundY": 0.8}]}); breakable(R, wd, "metal", 110)
	solid(R, -1.9, -7.4, 0.45, 0.6, wf)
	# подвесные клетки под сводом
	for c in [["rm_hang_cage", Vector3(-1.3, 4.95, -2.4), 0.4], ["rm_hang_cage_e", Vector3(1.25, 4.95, 4.2), -0.3]]:
		breakable(R, kit(R, c[0], c[1], c[2], 0.012), "metal", 120)
	# жаровня с углями — в ней раскалённое клеймо, рядом ключи от камер
	var cb := kit(R, "prop_coal_brazier", Vector3(2.0, 0, -1.6), 0.0, 0.012)
	breakable(R, cb, "metal", 80); solid(R, 2.0, -1.6, 0.4, 0.4, cb)
	addProp(R, func(): return kitItem("prop_branding_iron", "Клеймо покорности", "metal", 1.2), 2.15, -1.6, {"y": 0.74, "rot": 0.3, "hp": 999})
	addProp(R, func(): return kitItem("prop_keys", "Ключи от камер", "metal", 0.3), 2.5, -0.7, {"hp": 999})
	# книга жалоб на кафедре
	var lec := kit(R, "rm_lectern", Vector3(-2.2, 0, -1.4), 0.5, 0.015)
	var book := mesh(Geo.box(0.5, 0.06, 0.36), toon(0x6a1a2a), 0.01); book.position = Vector3(-2.2, 1.1, -1.4); book.rotation = Vector3(-0.3, 0.5, 0); g.add_child(book)
	breakable(R, lec, "wood", 60, {"falls": [{"mesh": book, "mat": "wood", "groundY": 0.05}]}); solid(R, -2.2, -1.4, 0.3, 0.3, lec)
	var ks := makeSign("Книга жалоб", "Жалоб: 0. Жалобщиков: тоже 0. Совпадение?", 0.9, 0.5, "paper", {"size": 32}); ks.position = Vector3(-2.2, 1.75, -1.25); ks.rotation.y = 0.5; g.add_child(ks)
	# тюремщики-гоблины с факелами
	_goblin(R, Vector3(0.95, 0, 0.5), 0.15, "idle", "rm_hand_torch", 0.7)
	_goblin(R, Vector3(-1.0, 0, -4.8), -PI / 2 + 0.2, "idle", "rm_hand_torch", 0.68)
	# клетка на полу с пленным авантюристом; сломаешь — сбежит (на словах)
	var fc := kit(R, "rm_floor_cage", Vector3(-1.75, 0, 4.7), 0.15, 0.01)
	solid(R, -1.75, 4.7, 0.72, 0.72, fc)
	var pr := roomActor(R, "warrior", "q_adv_m", "halfling", 0.82, Vector3(-1.75, 0, 4.7), PI / 2 + 0.4, "idle", 0.3)
	var prR = _root(pr.ch) if not pr.is_empty() else null
	breakable(R, fc, "metal", 150, {"onBreak": func(_a = null, _b = null):
		if prR != null and is_instance_valid(prR): game.fx.text(prR.global_position, "Свобода!.. Ой, тут гоблины.", {"bubble": true, "size": 0.3, "life": 2.5, "follow": prR, "off": 1.1})})
	var fcs := makeSign("", "Полурослик. Пришёл «просто посмотреть».", 1.0, 0.28, "paper", {"size": 34})
	fcs.rotation.x = -PI / 2; fcs.position = Vector3(-1.75, 0.02, 3.75); g.add_child(fcs)
	# ядро на цепи у камеры
	var bc := kit(R, "rm_ball_chain", Vector3(2.25, 0, -3.25), -0.35, 0.01)
	breakable(R, bc, "metal", 400); solid(R, 2.25, -3.25, 0.22, 0.22, bc)
	# крыса (появится, когда загрузятся модели существ)
	rat = {"R": R, "ch": null, "t": 0.0}
	sconces(R, [[Vector3(-2.8, 2.15, -6.0), PI / 2], [Vector3(2.8, 2.15, -6.0), -PI / 2], [Vector3(-2.8, 2.15, 3.0), PI / 2], [Vector3(2.8, 2.15, 3.0), -PI / 2]], 0x60ff98, 2.4, 6.0)
	fireAt(R, Vector3(2.0, 0, -1.6), 0.75, 0xff7030, 2.0, 3.5, 0.7, false)
	glowLight(R, Vector3(1.6, 1.3, -6.8), 0xb050ff, 2.4, 4.0, 0.2)
	R.halos.append({"pos": Vector3(1.6, 1.25, -6.8), "color": 0xb050ff, "size": 1.3, "k": 0.35})
	roomGlow(R)
	R["scene"] = [0.5, 0.65, 3.0, 2.4, 0.45]

func freeCaptive(C: Dictionary) -> void:
	if C.free: return
	C.free = true; C.t = 0.0
	_call(C.ch, "setFace", ["normal"])
	var root := _root(C.ch)
	game.fx.text(root.position, "Свобода!.. А куда идти?", {"bubble": true, "size": 0.3, "life": 2.5, "follow": root, "off": 1.2})

func buildTrophy(R: Dictionary) -> void:
	var g: G3 = R.group
	var fallen := [
		["Сэр Храбрец III", "Пал от тапка. Тапок цел."],
		["Лучница Эльза", "Промахнулась. Один раз, но вовремя."],
		["Маг Бобур", "Телепортировался в стену. Стена цела."],
		["Паладин Гена", "Забыл щит. И меч. И зачем пришёл."],
		["Жрица Мира", "Исцелила не того."],
		["Бард Лютик", "Пел. Долго. Очень долго."],
	]
	var trophies := [
		[{"g": Geo.box(0.24, 0.08, 0.36), "c": 0x7a3a9a}], # тапок
		[{"g": Geo.torus(0.16, 0.012, 4, 16, PI), "c": 0x8a5a2a, "r": [0, 0, PI / 2]}], # лук
		[{"g": Geo.cone(0.16, 0.4, 10), "c": 0x2a50c0}, {"g": Geo.cylinder(0.24, 0.24, 0.02, 12), "c": 0x2a50c0, "p": [0, -0.2, 0]}], # шляпа
		[{"g": Geo.sphere(0.16, 10, 8, 0, TAU, 0, PI / 2), "c": 0xa0a8b8}], # шлем
		[{"g": Geo.torus(0.1, 0.02, 6, 14), "c": 0xffe060, "r": [PI / 2, 0, 0]}], # нимб
		[{"g": Geo.box(0.2, 0.3, 0.06), "c": 0x8a5a2a}, {"g": Geo.cylinder(0.015, 0.015, 0.35, 5), "c": 0x5a3a20, "p": [0, 0.3, 0]}], # лютня
	]
	var zs := [-3.2, -1.3, 2.2]
	for i in fallen.size():
		var side := -1 if i < 3 else 1
		var z: float = zs[i % 3]
		var s := makeSign(fallen[i][0], fallen[i][1], 1.3, 0.75, "gold", {"size": 30, "titleSize": 44})
		s.position = Vector3(side * 5.95, 2.45, z); s.rotation.y = -side * PI / 2; g.add_child(s)
		var ped := kit(R, "rm_pedestal_rune", Vector3(side * 5.5, 0, z), 0.0, 0.015)
		var tr := prop(trophies[i], 0.008); tr.position = Vector3(side * 5.5, 1.3, z); g.add_child(tr)
		breakable(R, ped, "stone", 80, {"falls": [{"mesh": tr, "mat": "wood", "groundY": 0.08}]}); solid(R, side * 5.5, z, 0.32, 0.32, ped)
	# статуя Повелителя на фоне знамени
	var sp := kit(R, "rm_statue_ped", Vector3(0, 0, -3.4), 0.0, 0.025)
	var body := kit(R, "rm_statue_body", Vector3(0, 0, -3.4), 0.0, 0.025)
	var head := kit(R, "rm_statue_head", Vector3(0, 0, -3.4), 0.0, 0.02)
	breakable(R, body, "stone", 260, {"falls": [{"mesh": head, "mat": "stone", "groundY": 0.3}], "onBreak": func(_a = null, _b = null): game.hud.toast("Третья статуя за неделю. Скульптор будет рад.")})
	breakable(R, head, "stone", 80)
	breakable(R, sp, "stone", 300, {"falls": [{"mesh": body, "mat": "stone", "groundY": 0.0}, {"mesh": head, "mat": "stone", "groundY": 0.3}]})
	solid(R, 0, -3.4, 0.95, 0.95, sp)
	var ss := makeSign("Повелитель", "В полный рост (почти). Скульптор попросил не уточнять.", 1.3, 0.5, "gold", {"size": 30}); ss.rotation.x = -PI / 2; ss.position = Vector3(0, 0.02, -2.15); g.add_child(ss)
	kit(R, "rm_banner_skull", Vector3(0, 4.05, -4.78), 0.0, 0.0)
	for b in [[Vector3(-5.78, 3.95, 0), PI / 2], [Vector3(5.78, 3.95, 0), -PI / 2]]:
		breakable(R, kit(R, "rm_banner", b[0], b[1], 0.0), "cloth", 25)
	# пустая витрина
	var vit := kit(R, "rm_pedestal_rune", Vector3(2.6, 0, 1.6), 0.0, 0.015)
	var glass := M3.new(Geo.box(0.62, 0.62, 0.62), BasicMat.new({"color": 0xc0e0ff, "transparent": true, "opacity": 0.18, "depthWrite": false})); glass.position = Vector3(2.6, 1.36, 1.6); g.add_child(glass)
	breakable(R, glass, "crystal", 15); breakable(R, vit, "stone", 100); solid(R, 2.6, 1.6, 0.35, 0.35, vit)
	var vs := makeSign("", "Место для головы Героя пророчества. Пока пусто.", 1.0, 0.32, "gold", {"size": 32}); vs.rotation.x = -PI / 2; vs.position = Vector3(2.6, 0.02, 2.25); g.add_child(vs)
	# летопись правления
	chronSign = makeSign("Летопись правления", "", 1.8, 1.6, "stone", {"size": 34, "left": true, "titleSize": 54, "live": true})
	chronSign.position = Vector3(-2.6, 2.2, -4.95); g.add_child(chronSign)
	# проклятый двуручник Владыки — воткнут в камень
	var sst := kit(R, "prop_sword_stone", Vector3(-2.6, 0, 1.6), 0.3, 0.02)
	var gsw := kit(R, "prop_greatsword", Vector3(-2.6, 0.3, 1.6), 0.6, 0.012)
	breakable(R, gsw, "metal", 400); breakable(R, sst, "stone", 260, {"falls": [{"mesh": gsw, "mat": "metal", "groundY": 0.05}]})
	solid(R, -2.6, 1.6, 0.45, 0.45, sst)
	var gss := makeSign("Клинок Владыки", "Проклят. Вытащить нельзя — пробовали трое героев. Теперь они в летописи.", 1.2, 0.36, "gold", {"size": 30})
	gss.rotation.x = -PI / 2; gss.position = Vector3(-2.6, 0.02, 2.45); g.add_child(gss)
	sconces(R, [[Vector3(-6.0, 2.6, 3.7), PI / 2], [Vector3(6.0, 2.6, 3.7), -PI / 2], [Vector3(-4.6, 2.6, -5.0), 0.0], [Vector3(1.6, 2.6, -5.0), 0.0]], 0xffa050, 2.8, 6.0)
	glowLight(R, Vector3(0, 1.6, -2.4), 0xb060ff, 2.0, 3.5, 0.1)
	glowLight(R, Vector3(3.4, 2.6, -4.2), 0xc080ff, 2.6, 5.0)
	roomGlow(R, [{"from": Vector3(3.4, 2.9, -5.3), "dir": Vector3(0, -0.6, 1), "len": 5.2, "width": 0.75, "color": 0xd0a0ff, "k": 0.26}])
	R["scene"] = [0.75, 0.8, 4.4, 2.5, 0.4]

## Зал совета (референс «стратегическая карта»): стол войны в рунном круге, генералы, кровавые витражи
func buildCouncil(R: Dictionary) -> void:
	var g: G3 = R.group
	# стол войны ставит court.gd (Court.TABLE_POS); вокруг — генералы
	solid(R, Court.TABLE_POS.x, Court.TABLE_POS.z, 1.55, 1.55)
	var tc: Vector3 = Court.TABLE_POS
	for gen in [["warrior", "barb_a", "orc", 1.0, Vector3(-1.75, 0, -2.4)], ["skelmage", "skel_mage", null, 0.95, Vector3(1.75, 0, -2.4)], ["mage", "q_medieval", "demon", 0.94, Vector3(0, 0, -2.95)]]:
		var p: Vector3 = gen[4]
		var to := tc - p
		var A := roomActor(R, gen[0], gen[1], gen[2], gen[3], p, atan2(to.x, to.z), "idle", randf())
		if gen[2] == "demon" and not A.is_empty():
			# суккуб: рога, перепончатые крылья (медленно взмахивают), хвост
			_hideWeapons(A.ch)
			_attach(A.ch, "head", "rm_succ_horns", Vector3(0.5, 0.92, 0.5), Vector3.ZERO, 0.008)
			var wl := _attach(A.ch, "torso", "rm_succ_wing_l", Vector3(0.5, 0.82, 0.12), Vector3(-0.05, 0, 0), 0.008)
			var wr := _attach(A.ch, "torso", "rm_succ_wing_r", Vector3(0.5, 0.82, 0.12), Vector3(0.05, 0, 0), 0.008)
			_attach(A.ch, "hips", "rm_succ_tail", Vector3(0.5, 0.45, 0.05), Vector3.ZERO, 0.008)
			A["wings"] = [wl, wr]
	# знамёна с гербом на пилястрах
	for b in [[Vector3(-2.333, 5.4, -6.78), 0.0], [Vector3(2.333, 5.4, -6.78), 0.0], [Vector3(-6.78, 5.4, 0), PI / 2], [Vector3(6.78, 5.4, 0), -PI / 2], [Vector3(-2.333, 5.4, 6.78), PI], [Vector3(2.333, 5.4, 6.78), PI]]:
		var ban := kit(R, "rm_banner_skull", b[0], b[1], 0.0)
		breakable(R, ban, "cloth", 25)
	# огненные корзины по углам
	for p in [Vector3(-4.6, 0, -4.6), Vector3(4.6, 0, -4.6), Vector3(-4.6, 0, 3.4), Vector3(4.6, 0, 3.4)]:
		var fb := kit(R, "rm_fire_basket", p, 0.4, 0.015)
		breakable(R, fb, "metal", 90); solid(R, p.x, p.z, 0.35, 0.35, fb)
		fireAt(R, p, 1.25, 0xff7a30, 4.5, 8.0, 1.5)
	var ts := makeSign("Зал совета", "Здесь решают, кого завтра грабить. Генералы ждут приказов у карты.", 2.2, 0.62, "stone", {"size": 30, "titleSize": 46})
	ts.position = Vector3(-4.6, 2.4, 6.93); ts.rotation.y = PI; g.add_child(ts)
	# рунный круг в полу и кровавый свет витражей
	glowLight(R, tc + Vector3(0, 0.5, 0), 0xff2a50, 2.4, 4.5, 0.15)
	for x in [-4.667, 0.0, 4.667]: glowLight(R, Vector3(x, 3.6, -6.2), 0xff3050, 2.4, 6.0)
	var sh := []
	# закат светит с одной стороны (запад): лучи не перекрещиваются
	for x in [-4.667, 0.0, 4.667]: sh.append({"from": Vector3(x, 4.2, -7.4), "dir": Vector3(0.35, -0.8, 1), "len": 7.0, "width": 1.0 if x != 0.0 else 1.2, "color": 0xff5a40, "k": 0.16})
	for z in [-3.5, 3.5]: sh.append({"from": Vector3(-7.4, 4.2, z), "dir": Vector3(1, -0.85, 0.3), "len": 6.0, "width": 0.85, "color": 0xff7040, "k": 0.12})
	roomGlow(R, sh)
	R["scene"] = [0.65, 0.7, 6.0, 4.0, 0.5]

## Башня Всевидящего ока (референс «все_видящее_око»): восьмигранник с арками на ночное небо,
## в купели — деревня под водой, вокруг парят руны; дверь в зал — на стороне +Z
const EYE_R := 6.5
func buildEye(R: Dictionary) -> void:
	var g: G3 = R.group
	# следы: на простенках между арками
	var half := EYE_R * tan(PI / 8)
	for k in 8:
		var a: float = TAU * k / 8.0
		var o := Vector3(sin(a), 0, cos(a)) * (EYE_R + 0.2)
		var t := Vector3(cos(a), 0, -sin(a))
		var hw := 1.05 if k == 0 else 1.3
		var L := half - hw - 0.1
		for sgn in [-1.0, 1.0]:
			markBox(R, o + t * sgn * (hw + 0.1 + L / 2) + Vector3(0, 3.0, 0), Vector3(L, 6.0, 0.4), a)
	# купель: вода с отражённой деревней, вокруг — кольцо рун
	solid(R, 0, 0, 2.3, 2.3)
	var water := M3.new(Geo.circle(2.14, 40), eyeWaterMat()); water.rotation.x = -PI / 2; water.position.y = 0.62; g.add_child(water)
	var runes := kit(R, "rm_eye_runes", Vector3.ZERO, 0.0, 0.0)
	R["eye"] = {"runes": runes, "crystals": [], "t": 0.0}
	for c in [[Vector3(-4.3, 1.7, 2.2), 0.0], [Vector3(4.3, 1.9, 2.2), 1.0], [Vector3(0, 2.6, -4.6), 2.0]]:
		var cr := kit(R, "rm_crystal", c[0], 0.0, 0.0)
		breakable(R, cr, "crystal", 20)
		R.eye.crystals.append({"m": cr, "y": c[0].y, "ph": c[1]})
		R.halos.append({"pos": c[0] + Vector3(0, 0.25, 0), "color": 0xb070ff, "size": 1.1, "k": 0.4, "flicker": 0.0})
	# армиллярная сфера и кафедра с хроникой Ока
	var arm := kit(R, "rm_armillary", Vector3(-3.9, 0, -3.1), 0.5, 0.012)
	breakable(R, arm, "metal", 120); solid(R, -3.9, -3.1, 0.35, 0.35, arm)
	var lec := kit(R, "rm_lectern", Vector3(3.9, 0, -3.1), -0.8, 0.015)
	var book := kit(R, "rm_book_glow", Vector3(3.9, 0.98, -3.1), -0.8, 0.01)
	breakable(R, lec, "wood", 60, {"falls": [{"mesh": book, "mat": "wood", "groundY": 0.05}]}); breakable(R, book, "wood", 40)
	solid(R, 3.9, -3.1, 0.3, 0.3, lec)
	var es := makeSign("Всевидящее Око", "Купель показывает королевство. Сейчас — деревню, которая ещё не знает, что она следующая.", 1.5, 0.6, "stone", {"size": 28, "titleSize": 42})
	es.rotation.x = -PI / 2; es.position = Vector3(0, 0.02, 3.2); g.add_child(es)
	# свет: купель, руны, луна из арок
	glowLight(R, Vector3(0, 1.2, 0), 0x8a60ff, 4.0, 6.0, 0.1)
	glowLight(R, Vector3(0, 0.0, 0), 0x40a0ff, 2.0, 3.0)
	for k in [2, 3, 5, 6]:
		var a: float = TAU * k / 8.0
		glowLight(R, Vector3(sin(a), 0, cos(a)) * 5.6 + Vector3(0, 2.4, 0), 0x6a7aff, 1.6, 5.0)
	R.halos.append({"pos": Vector3(0, 0.8, 0), "color": 0x7050ff, "size": 4.6, "k": 0.2, "flicker": 0.0})
	sconces(R, [[Vector3(-1.9, 2.4, 6.48), PI], [Vector3(1.9, 2.4, 6.48), PI]], 0xc080ff, 2.2, 5.0)
	R["flameCol"] = [0xd890ff, 0x9a40ff]
	var sh := []
	for k in [3, 4, 5]:
		var a: float = TAU * k / 8.0
		var o := Vector3(sin(a), 0, cos(a))
		sh.append({"from": o * 7.0 + Vector3(0, 4.6, 0), "dir": -o + Vector3(0, -0.7, 0), "len": 6.0, "width": 1.3, "color": 0x8a9aff, "k": 0.2})
	roomGlow(R, sh)
	R["scene"] = [0.6, 0.75, 6.0, 4.5, 0.45]

static var _eyeWater: ShaderMaterial = null
## Вода купели: полупрозрачная, тёмно-синяя, с бликами и кругами — сквозь неё видна деревня
static func eyeWaterMat() -> ShaderMaterial:
	if _eyeWater == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable, hint_default_black;
void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p) * 2.0;
	float n1 = texture(detail, UV * 1.7 + vec2(TIME * 0.018, TIME * 0.011)).r;
	float n2 = texture(detail, UV * 2.9 - vec2(TIME * 0.013, -TIME * 0.016)).r;
	float glint = smoothstep(0.55, 0.8, n1 * n2 * 2.2);
	float rip = sin(r * 22.0 - TIME * 1.4) * 0.5 + 0.5;
	vec3 c = mix(vec3(0.03, 0.06, 0.16), vec3(0.22, 0.12, 0.5), smoothstep(0.55, 1.0, r));
	c += vec3(0.5, 0.42, 1.0) * glint * 0.35 + vec3(0.3, 0.25, 0.7) * rip * 0.05 * (1.0 - r);
	ALBEDO = OUTPUT_IS_SRGB ? pow(clamp(c, 0.0, 1.0), vec3(0.416667)) * 1.055 - 0.055 : c;
	ALPHA = mix(0.42, 0.86, smoothstep(0.62, 1.0, r)) + glint * 0.2;
}
"""
		MatLib._cache["eye_water"] = sh
		_eyeWater = ShaderMaterial.new(); _eyeWater.shader = sh
		_eyeWater.set_shader_parameter("detail", WorldMat.detail())
		_eyeWater.render_priority = 1
	return _eyeWater

# ===== партия =====
func reset() -> void:
	if room != null and (room.has("yard") or room.has("fog")): _restoreSky()
	room = null; fading = null; armed = true; since = 9
	for R in rooms:
		R.group.visible = false
		if R.has("abs"): R.abs.visible = false
	light.intensity = 0
	if game.world: game.world.useHallLights()
	spawnProps()
	for C in captives:
		C.free = false; C.gone = false
		var root := _root(C.ch)
		root.visible = true; root.position = C.home; root.rotation.y = C.get("yaw", 0.0); _call(C.ch, "setFace", ["scared"])
		C["out"] = false
	lever.pulled = false; lever.t = 0.0
	var B := butler
	B.pos = B.home
	if B.ch != null: _root(B.ch).position = B.home
	if mimic != null: mimic.bite = 0.0
	chron.games += 1; saveChron(); redrawBoards()

func saveChron() -> void: Store.setItem("boss-chronicle", JSON.stringify(chron))

func note(kind: String, n := 1) -> void:
	chron[kind] = int(chron.get(kind, 0)) + n; saveChron()

func redrawBoards() -> void:
	var c := chron
	var g = game
	if chronSign:
		chronSign.userData.redraw.call("Летопись правления",
			"Партий сыграно: %d\nАвантюристов повержено: %d\nВолн отбито: %d\nПадений подземелья: %d\nБросков Мистером Пушистиком: %d\nГероев пророчества побеждено: 0\n(это пророчество, сир)" % [c.games, c.kills, c.waves, c.falls, c.mrFluffy])
	var C = _f(g, "court")
	if reportSign and C != null:
		var r = C.realm
		var rep: Array = r.report
		reportSign.userData.redraw.call("Казна", "%s\n%s\nВ ночь: дань %d, налоги с %d земель.%s" % [r.dayTitle(), r.summary(), r.tribute, r.owned.size(), ("\nВчера: " + str(rep[0])) if rep.size() else ""])
	elif reportSign:
		var st = _f(g, "stats")
		reportSign.userData.redraw.call("Отчёт", "За эту партию повержено: %d. За всё правление: %d. Героев пророчества: 0. Настроение: зловещее." % [int(_f(st, "kills", 0)), c.kills])

# ===== переходы =====
func go(dest) -> void:
	if fading != null: return
	fading = {"t": 0.0, "dest": dest, "done": false}; _sfx("whoosh")

func teleport(pos: Vector3, yaw: float) -> void:
	var g = game
	var P = g.player
	var cam: Node3D = g.camera
	var dolly: Node3D = g.dolly
	var before := T3.world_pos(cam)
	if g.vr:
		var f := -T3.world_xf(cam).basis.z
		var cur := atan2(-f.x, -f.z)
		g.snapTurn(yaw - cur)
		var c := T3.world_pos(cam)
		dolly.position.x += pos.x - c.x; dolly.position.z += pos.z - c.z
	else:
		P.yaw = yaw; dolly.position = Vector3(pos.x, 0, pos.z)
		cam.basis = Basis.from_euler(Vector3(P.pitch, P.yaw, 0), EULER_ORDER_YXZ)
	var after := T3.world_pos(cam)
	var delta := after - before
	# то, что в руках или в телекинезе, переносим вместе с Повелителем
	for h in ["R", "L"]:
		var H = g.powers.hands[h]
		var obj = _f(H, "obj")
		if obj != null:
			var r = _f(obj, "root")
			if r is Node3D: r.position += delta
			else:
				var o2 = _f(obj, "obj")
				if o2 is Node3D: o2.position += delta
		H.prev = null
		var hist = _f(H, "hist")
		if hist is Array: hist.clear()
		H.vel = Vector3.ZERO
	P.teleported()
	if g.has_method("updateBoss"): g.updateBoss()

func enterRoom(R: Dictionary) -> void:
	var g = game
	teleport(R.entry, 0)
	room = R
	for X in rooms:
		X.group.visible = X == R
		if X.has("abs"): X.abs.visible = X == R
	light.setColor(R.light); light.intensity = 26; light.position = Vector3(R.cx, R.h - 0.7, R.cz)
	if R.has("vista"):
		# вид с утёса: своё небо и свет (ночь над деревней, день над столицей), камера видит до гор
		var S: Dictionary = R.vista
		_fogSave = Lights.cur_fog.duplicate()
		_lightSave = [Lights.cur_hemi.duplicate(), Lights.cur_dir.duplicate()]
		Lights.fog(S.fog[0], S.fog[1], S.fog[2])
		Lights.hemi(S.hemi[0], S.hemi[1], S.hemi[2])
		Lights.directional(S.dir[0], S.dir[1], S.dir[2])
		light.setColor(S.get("pl", R.light)); light.intensity = float(S.get("pi", 5.0)); light.position = Vector3(R.cx, 3.0, R.cz + 5.0)
		g.camera.far = 720; g.camera.near = 0.08
	elif R.has("yard"):
		# под открытым небом: свет над балконом, дальний туман грозового неба, камера видит дальше
		light.intensity = 16; light.position = Vector3(R.cx, 4.5, R.cz + 15.0)
		_fogSave = Lights.cur_fog.duplicate()
		Lights.fog(0x3a3448, 30, 330)
		g.camera.far = 200
	elif R.has("fog"):
		_fogSave = Lights.cur_fog.duplicate()
		Lights.fog(R.fog[0], R.fog[1], R.fog[2])
		g.camera.far = 90
	WorldMat.setLights(R.get("lights", []))   # огни комнаты (горн, жаровни, факелы) — для шейдера окружения
	var sc: Array = R.get("scene", [1.0, 1.0, 0.0, 12.0, 0.0])
	WorldMat.setScene(sc[0], sc[1], sc[2], sc[3], sc[4])
	g.hud.title(R.name, R.sub, 2.6)
	if R.id == "cellar": ensureRat()
	redrawBoards()

func leaveRoom() -> void:
	var g = game
	var R: Dictionary = room
	teleport(R.door.back, R.door.th)
	room = null
	for X in rooms:
		X.group.visible = false
		if X.has("abs"): X.abs.visible = false
	light.intensity = 0
	if R.has("yard") or R.has("fog"): _restoreSky()
	if g.world: g.world.useHallLights()
	if g.state == "home" and g.gateT <= 0: g.hud.title("Герои у ворот!", "Ворота открываются", 2)

func ensureRat() -> void:
	var r = rat
	var Cr = _cls("Creatures")
	if r == null or r.ch != null or Cr == null or not Cr.hasCreature("rat"): return
	var ch = Cr.buildCreature("rat", 1.3)
	if ch == null: return
	r.ch = ch
	var root := _root(ch)
	root.scale = Vector3.ONE * 0.66; T3.add(game.scene, root)

# ===== кадр =====
func update(dt: float, rdt: float) -> void:
	var g = game
	var P = g.player
	toastCd -= rdt; since += rdt
	# затемнение и переход
	var fx = g.fx
	if fading != null:
		var F: Dictionary = fading
		F.t += rdt
		fx.fade = maxf(fx.fade, minf(1.0, F.t / 0.22)); fx.fadeTarget = 1
		if F.t >= 0.24 and not F.done:
			F.done = true
			if F.dest is String and F.dest == "arena": leaveRoom()
			else: enterRoom(F.dest)
			fx.fade = 1; fx.fadeTarget = 0; fading = null; armed = false; since = 0; fadeOut = 0.35
	elif fadeOut > 0:
		fadeOut -= rdt; fx.fade = minf(fx.fade, maxf(0.0, fadeOut / 0.35))
	if not g.running: return
	var cam := T3.world_pos(g.camera)
	var home: bool = g.state == "home"
	# двери тронного зала
	var nearest := 99.0
	for D in doors:
		var d := Vector2(cam.x - D.trig.x, cam.z - D.trig.z).length()
		nearest = minf(nearest, d)
		var want := 1.0 if home and room == null and d < 3.2 else 0.0
		D.open += (want - D.open) * minf(1.0, dt * 4)
		D.leaves[0].rotation.y = D.open * 1.5; D.leaves[1].rotation.y = -D.open * 1.5
		D.seal.visible = not home and g.state != "title"
		if room == null and fading == null and armed and d < 0.75:
			if home: go(D.R)
			else: toast("Сначала закончи приём" if g.state == "court" else "Двери заперты, пока идёт бой")
	if room != null: nearest = Vector2(cam.x - room.exit.x, cam.z - room.exit.z).length()
	if not armed and nearest > 1.3 and since > 0.6: armed = true
	if room != null and fading == null and armed and nearest < 0.8: go("arena")

	# рычаг
	var L := lever
	L.t += dt
	var target := 0.6 if L.pulled or not home else -0.6
	L.piv.rotation.x += (target - L.piv.rotation.x) * minf(1.0, dt * 10)
	L.knob.material.color = T3.col((0xe0a0ff if sin(g.time * 4) > 0 else 0xa040ff) if home else 0x4a3a5a)
	if home and room == null and g.vr:
		var kp := knobPos()
		for h in ["R", "L"]:
			var H = P.H[h]
			var hp := T3.world_pos(H.hold)
			var raw = _f(H, "raw")
			var vel = _f(H, "vel")
			var grab: bool = raw != null and (float(_f(raw, "grip", 0)) > 0.5 or float(_f(raw, "trig", 0)) > 0.5)
			if hp.distance_to(kp) < 0.28 and (grab or (vel is Vector3 and vel.length() > 1.2)):
				pullLever("hand"); break
	# табло ворот
	var txt := ""
	var C = _f(g, "court")
	if C != null and C.active: txt = C.gateText()
	elif home:
		var last: bool = g.waveIdx >= g.wavesTotal - 1
		var gt: float = g.gateT
		txt = "по рычагу" if gt == INF else (fmt(gt) if gt > 0 else "открываются!")
		txt = ("Герой пророчества: " if last else "Волна %d: " % (g.waveIdx + 2)) + txt
	elif g.state == "wave": txt = "Открыты. Бой!"
	if txt != lastSign:
		lastSign = txt; gateSign.userData.redraw.call("Ворота", txt)
	gateSign.visible = txt != ""

	# огоньки свечей и факелов в текущей комнате
	if room != null and randf() < 0.5:
		var fc: Array = room.get("flameCol", [0xffb050, 0xff6020])
		for f in room.get("flames", []): fx.particles.spawn(f, Vector3((randf() - 0.5) * 0.1, 0.5, (randf() - 0.5) * 0.1), fc[0] if randf() < 0.5 else fc[1], 0.08, 0.35, {"drag": 0.5})
	if room != null and room.get("portal") != null: room.portal.material.opacity = 0.75 + sin(g.time * 3) * 0.15

	updateButler(dt, cam)
	if room != null and room.id == "barracks": updateBarracks(dt)
	if room != null and room.has("vista"): updateVista(dt)
	updateRoomLife(dt, cam)
	updateTemper(dt, cam)
	updateProps(dt)

func updateButler(dt: float, cam: Vector3) -> void:
	var g = game
	var B := butler
	var ch = B.ch
	if ch == null: return
	var root := _root(ch)
	B.t += dt; B.say -= dt; B.hitCd -= dt
	var want: Vector3 = B.home if g.state == "home" or g.state == "title" else B.hide
	var to: Vector3 = want - B.pos; to.y = 0
	var d := to.length()
	if d > 0.05:
		to = to.normalized()
		B.pos += to * minf(d, dt * 1.6); root.rotation.y = atan2(to.x, to.z); B.walk += dt * 9
	else:
		var f := Vector3(cam.x - B.pos.x, 0, cam.z - B.pos.z)
		root.rotation.y += (atan2(f.x, f.z) - root.rotation.y) * minf(1.0, dt * 2)
	root.position = B.pos
	animate(ch, {"walkPhase": B.walk, "walkAmp": 1 if d > 0.05 else 0, "t": B.t})
	if room == null and g.state == "home" and B.say <= 0 and cam.distance_to(B.pos) < 4.5:
		B.say = 14 + randf() * 8
		var L := ["Чаю, сир? С ромашкой. Ромашку я вырастил в склепе.", "Сир, героев сегодня завезли свежих.", "Ворота починили. Опять.", "В покоях убрано. Мистер Пушистик ждёт.", "Кухарка спрашивает, что подать героям. Я сказал: вас.", "Напоминаю: пророчество в пятницу. Не планируйте ничего на вечер.", "Сир, в подвале снова кто-то плачет. Записать в бочку?"]
		butlerSay(L[randi() % L.size()])
	# не бей дворецкого
	if B.hitCd <= 0:
		for h in ["R", "L"]:
			var H = g.player.H[h]
			var vel = _f(H, "vel")
			if not (vel is Vector3): continue
			var bp := Vector3(B.pos.x, 0.6, B.pos.z)
			if T3.world_pos(H.hold).distance_to(bp) < 0.55 and vel.length() > 3:
				B.hitCd = 3.0; _sfx("clang")
				var L := ["Сир! Я же на вас работаю!", "Ай. Ключица. Опять.", "Это вычтут из моего жалованья?", "Я уже мёртв, сир, но всё равно неприятно."]
				butlerSay(L[randi() % L.size()])
				g.fx.particles.burst(bp, 10, 0xf0e8d0, 2, 0.06, 0.4, {"grav": 6})
				break

func updateRoomLife(dt: float, cam: Vector3) -> void:
	var g = game
	var R = room
	var rid = R.id if R != null else ""
	if wheel: wheel.rotation.x += dt * 4
	if cauldron != null:
		cauldron.t += dt
		var s: Node3D = cauldron.soup
		s.position.y = float(cauldron.get("y", 1.35)) + sin(cauldron.t * 2) * 0.015
		if rid == "kitchen" and randf() < 0.3:
			g.fx.particles.spawn(cauldron.at + Vector3((randf() - 0.5) * 1.0, 0.05, (randf() - 0.5) * 1.0), Vector3(0, 0.6, 0), 0x90ff70, 0.08, 0.5, {"drag": 0.5})
	if rid == "forge" and fire != null:
		# искры из устья горна и пепел над лавовой рекой
		if randf() < 0.6:
			var c = Toon.PURPLE if randf() < 0.2 else (0xffb040 if randf() < 0.5 else 0xff6010)
			g.fx.particles.spawn(fire + Vector3((randf() - 0.5) * 0.7, (randf() - 0.3) * 0.3, 0.15), Vector3((randf() - 0.5) * 0.6, 1.0 + randf() * 0.8, 0.7 + randf() * 0.6), c, 0.07, 0.6, {"drag": 0.4})
		var L = R.get("lava")
		if L != null and randf() < 0.7:
			g.fx.particles.spawn(Vector3(R.cx + randf_range(L.x0, L.x1), -0.2, R.cz + randf_range(-5.8, 5.8)), Vector3((randf() - 0.5) * 0.3, 0.9 + randf() * 1.2, (randf() - 0.5) * 0.3), 0xff7a20 if randf() < 0.6 else 0xffc060, 0.09, 1.4, {"drag": 0.3})
	# обитатели комнаты: гоблины-кузнецы, генералы
	if R != null and R.has("actors"):
		for A in R.actors:
			A.t += dt
			var tch = A.get("torch")
			if tch != null and is_instance_valid(tch):
				# факел в лапе всегда стоит торчком, пламя — частицы над обмоткой
				(tch as Node3D).global_rotation = Vector3(0.12, (_root(A.ch) as Node3D).global_rotation.y, 0.0)
				var fc: Array = R.get("flameCol", [0xffb040, 0xff6010])
				var tp: Vector3 = (tch as Node3D).global_transform * Vector3(0, 0.6, 0)
				for k in 2:
					g.fx.particles.spawn(tp + Vector3(randf_range(-0.03, 0.03), 0.0, randf_range(-0.03, 0.03)), Vector3(randf_range(-0.1, 0.1), 0.6 + randf() * 0.5, randf_range(-0.1, 0.1)), fc[randi() % fc.size()], 0.08, 0.42, {"drag": 0.6})
			var wg = A.get("wings")
			if wg != null:
				var fl := sin(A.t * 1.4) * 0.14
				if is_instance_valid(wg[0]): (wg[0] as Node3D).rotation.y = -0.25 - fl
				if is_instance_valid(wg[1]): (wg[1] as Node3D).rotation.y = 0.25 + fl
			if A.role == "idle":
				animate(A.ch, {"t": A.t + A.ph * 7})
				continue
			var cyc: float = fmod(A.t * (0.9 if A.role == "smith" else (0.45 if A.role == "count" else 0.6)) + A.ph, 1.0)
			animate(A.ch, {"attack": cyc, "style": "melee", "t": A.t})
			if A.role == "count" and A.last < 0.6 and cyc >= 0.6:   # стук слитком — золотой блеск
				g.fx.particles.burst(A.hit, 5, 0xffe070, 1.0, 0.03, 0.3, {"grav": 3})
			if A.role == "smith" and A.last < 0.6 and cyc >= 0.6:   # молот по наковальне — сноп искр
				g.fx.particles.burst(A.hit, 8, 0xffb040, 2.2, 0.05, 0.35, {"grav": 6})
				if cam.distance_to(A.hit) < 6: _sfx("clang")
			A.last = cyc
	# реликвия казны парит и медленно вращается
	if R != null and R.has("relic"):
		var rl: Dictionary = R.relic
		rl.t += dt
		var sm: Node3D = rl.m
		if is_instance_valid(sm) and sm.get_parent() == R.group:
			sm.position.y = rl.y + sin(rl.t * 1.6) * 0.05; sm.rotation.y += dt * 0.5
	# башня Ока: кольцо рун вращается, кристаллы покачиваются
	if R != null and R.has("eye"):
		var E: Dictionary = R.eye
		E.t += dt
		(E.runes as Node3D).rotation.y += dt * 0.12
		for cr in E.crystals:
			var m: Node3D = cr.m
			if is_instance_valid(m) and m.get_parent() == R.group:
				m.position.y = cr.y + sin(E.t * 1.3 + cr.ph * 2.1) * 0.12; m.rotation.y += dt * 0.6
	# мимик
	var M = mimic
	if M != null and R != null and R == M.R:
		M.cd -= dt
		var d := Vector2(cam.x - M.at.x, cam.z - M.at.z).length()
		if d < 1.9 and M.cd <= 0 and g.destruct.alive({"mesh": M.cb}):
			M.cd = 5.0; M.bite = 1.2
			var L := ["Я не мимик. Честно.", "Обычный сундук. Совсем обычный.", "Ам!", "Золота нет. Иди отсюда.", "Не корми меня героями после полуночи."]
			g.fx.text(Vector3(M.at.x, 1.3, M.at.z), L[M.line % L.size()], {"bubble": true, "size": 0.3, "life": 2.4})
			M.line += 1
			_sfx("clang"); g.haptic("R", 0.4, 40); g.haptic("L", 0.4, 40)
		if M.bite > 0:
			M.bite -= dt; M.lidP.rotation.x = -absf(sin(M.bite * 14)) * 0.9
		else: M.lidP.rotation.x += (0 - M.lidP.rotation.x) * minf(1.0, dt * 6)
	# пленники
	for C in captives:
		if C.gone: continue
		C.t += dt
		var root := _root(C.ch)
		if C.free:
			var ex: Vector3 = C.R.exit
			if C.has("via") and not C.get("out", false):   # сначала из камеры в коридор
				var v: Vector3 = C.via
				if Vector2(v.x - root.position.x, v.z - root.position.z).length() < 0.35: C["out"] = true
				else: ex = v
			var to := Vector3(ex.x - root.position.x, 0, ex.z - root.position.z)
			var d := to.length()
			if C.t > 1.5:
				var n := to.normalized()
				root.position += n * minf(d, dt * 1.8); root.rotation.y = atan2(n.x, n.z)
			animate(C.ch, {"walkPhase": C.t * 10, "walkAmp": 1 if C.t > 1.5 else 0, "t": C.t, "cheer": C.t < 1.5})
			if d < 0.5 and (not C.has("via") or C.get("out", false)):
				C.gone = true; root.visible = false
				g.fx.particles.burst(Vector3(ex.x, 0.8, ex.z), 20, Toon.PURPLE_HOT, 2, 0.1, 0.5, {"star": true})
				if R != null and R == C.R: g.hud.toast("Пленник сбежал. Бывает.")
			continue
		animate(C.ch, {"t": C.t, "hurt": 0.4 + sin(C.t * 3) * 0.2})
		if R != null and R == C.R:
			C.say -= dt
			if C.say <= 0 and Vector2(cam.x - C.home.x, cam.z - C.home.z).length() < 4:
				C.say = 9 + randf() * 6
				g.fx.text(root.position, C.lines[C.li % C.lines.size()], {"bubble": true, "size": 0.28, "life": 2.6, "follow": root, "off": 1.15})
				C.li += 1
	# крыса бегает по подвалу
	var r = rat
	if r != null and r.ch != null and R != null and R == r.R:
		r.t += dt
		var a: float = r.t * 0.5
		var px: float = r.R.cx + sin(a * 2) * 1.7
		var pz: float = r.R.cz - 1.0 + cos(a) * 6.0
		var root := _root(r.ch)
		var vx := px - root.position.x; var vz := pz - root.position.z
		root.position = Vector3(px, 0, pz)
		if vx * vx + vz * vz > 1e-6: root.rotation.y = atan2(vx, vz)
		_call(r.ch, "tick", [dt, {"walkAmp": 1, "attack": 0}, false])

## Материал с emissive у меша оружия (в JS — S.mesh.material.emissive)
static func _emiMat(m) -> Material:
	if m == null: return null
	var mt = _f(m, "material")
	if mt is Material and "emissive" in mt: return mt
	return null

## закалка оружия в горне
func updateTemper(dt: float, cam: Vector3) -> void:
	var g = game
	var P = g.player
	var inFire = null
	if room != null and room.id == "forge" and fire != null:
		for h in ["R", "L"]:
			var H = P.H[h]
			var S = _f(H, "slot")
			if S == null or _f(S, "tempered", false): continue
			var d = S.def
			var hits: Array = d.hits
			var mid: Array = hits[hits.size() / 2]
			var p := T3.world_xf(S.mesh) * Vector3(mid[0], mid[1], mid[2])
			var close := false
			if g.vr: close = Vector2(p.x - fire.x, p.z - fire.z).length() < 1.0 and p.y < fire.y + 0.9 and p.y > fire.y - 0.6
			else: close = Vector2(cam.x - fire.x, cam.z - fire.z).length() < 2.6
			if close: inFire = S; break
	var all: Array = []
	all.append_array(_f(P, "slots", []))
	all.append_array(_f(P, "loose", []))
	if inFire != null:
		temperT += dt
		if randf() < 0.6: g.fx.particles.spawn(T3.world_pos(inFire.mesh), Vector3(randf() - 0.5, 1.5, randf() - 0.5), 0xffa040, 0.1, 0.4, {"star": true})
		if temperT > 1.3:
			temperT = 0
			for S in all:
				if S.def == inFire.def: _put(S, "tempered", true)
			_sfx("forge"); _sfx("clang")
			g.hud.toast("%s: закалка! Урон ×1.5 до конца следующей волны" % _f(inFire.def, "name", ""))
			g.haptic("R", 0.8, 120)
	else: temperT = maxf(0.0, temperT - dt * 2)
	# свечение закалённого оружия
	for S in all:
		var mt := _emiMat(_f(S, "mesh"))
		if not _f(S, "tempered", false) or mt == null: continue
		var inHand = _f(S, "hand")
		if inHand or _f(S, "fly"):
			var k := 0.5 + sin(g.time * 6) * 0.15
			mt.set("emissive", Color(0.55 * k, 0.18 * k, 0.05 * k))
			if inHand and randf() < 0.25:
				g.fx.particles.spawn(T3.world_pos(S.mesh), Vector3(0, 0.6, 0), 0xff9040 if randf() < 0.5 else Toon.PURPLE, 0.06, 0.3, {"star": true})

func clearTemper() -> void:
	var P = game.player
	var all: Array = []
	all.append_array(_f(P, "slots", []))
	all.append_array(_f(P, "loose", []))
	for S in all:
		var mt := _emiMat(_f(S, "mesh"))
		if _f(S, "tempered", false) and mt != null: mt.set("emissive", Color(0, 0, 0))
		_put(S, "tempered", false)

## предметы: подставки, писк, котёл
func updateProps(_dt: float) -> void:
	var g = game
	for d in propList:
		if d.dead: continue
		var st: Dictionary = _pst.get(d, {})
		if st.get("restY") != null and (d.held or d.thrown or (d.vel as Vector3).length_squared() > 0.5):
			d.groundY = st.restY; st.restY = null
		var co = st.get("castle")
		if co != null and co.get("squeak", false):
			if d.thrown and not st.wasThrown: note("mrFluffy")
			if not d.thrown and st.wasThrown:
				g.fx.text(_center(d) + Vector3(0, 0.4, 0), "Пи!", {"color": "#ffb0ff", "size": 0.25, "life": 0.7})
				_sfx("tone", [1400, 0.12, 0.15, "sine", 1.6])
			st.wasThrown = d.thrown
	# котёл ест всё, что в него попало
	var C = cauldron
	if C != null and room != null and room.id == "kitchen":
		for d in (g.gore.list as Array).duplicate():
			if d.held or d.dead: continue
			var c := _center(d)
			if Vector2(c.x - C.at.x, c.z - C.at.z).length() < 0.62 and c.y < 1.6 and c.y > 0.3:
				g.gore.remove(d)
				var P = g.player
				P.mana = minf(P.maxMana, P.mana + 40); P.hp = minf(P.maxHp, P.hp + 40)
				var lines := {"Тыква": "Суп дня!", "Капуста": "Щи!", "Мистер Пушистик": "НЕТ! Только не он!", "Батон": "Гренки!", "Мешок золота": "Дорогой суп.", "Корона (запасная)": "Королевская уха!"}
				var lbl: String = str(_f(d, "label", ""))
				var t: String = lines.get(lbl, "Наваристо." if _f(d, "kind") == "corpse" else "Бульк!")
				g.fx.text(Vector3(C.at.x, 2.0, C.at.z), t, {"bubble": true, "size": 0.32, "life": 2})
				g.fx.particles.burst(C.at, 30, 0x90ff70, 3, 0.12, 0.6, {"grav": 6, "up": 2})
				_sfx("tone", [180, 0.3, 0.25, "sine", 0.5]); _sfx("pop")
				g.hud.toast("+40 маны и здоровья")
				if lbl == "Мистер Пушистик": mrFluffyEaten = true

static func fmt(t: float) -> String:
	var n := int(maxf(0, ceilf(t)))
	return "%d:%02d" % [n / 60, n % 60]

# ===== Казармы (референс «казарма»): балкон Владыки над плацем =====
## Модели — tools/blender/barracks.py (bk_*). Координаты комнаты: балкон на y = 0 (z 12.6…17), плац ниже, y = BK_Y.
## Повелитель ходит только по балкону; всё на плацу ломается магией и брошенными вещами.
## Строи солдат — «снимки» поз персонажей в MultiMesh (2 вызова отрисовки на строй), живые — только спарринги.
const BK_Y := -5.5

func buildBarracks(R: Dictionary) -> void:
	var g: G3 = R.group
	R["yard"] = {"y": BK_Y, "bx": 9.0, "bz0": 12.6, "rail": 12.85, "railH": 1.15, "bz1": 17.0, "x0": -10.4, "x1": 16.9, "z0": -18.8, "z1": 12.5}
	# мультимеши разрушения — в мировых координатах, прячутся вместе с комнатой
	var absG := G3.new("room_barracks_abs"); absG.visible = false
	T3.add(game.scene, absG); R["abs"] = absG
	var o := Vector3(R.cx, 0, R.cz)
	barracks = {"R": R, "actors": [], "hounds": [], "fires": [], "crowds": [], "t": 0.0}
	# небо, горы, земля, весь камень замка одним мешем
	for n in ["bk_sky", "bk_cliffs", "bk_ground"]: kit(R, n, Vector3.ZERO, 0.0, 0.0)
	kit(R, "bk_castle", Vector3.ZERO, 0.0, 0.025)
	var towers := [Vector3(17.5, BK_Y, -19.5), Vector3(17.8, BK_Y, -1.5), Vector3(-12.6, BK_Y, -20.6)]
	var txf := []
	for p in towers: txf.append(Transform3D(Basis(), p))
	HallKit.multi(g, "bk_round_tower", txf, 0.025)
	for t in [[Vector3(-9.2, BK_Y + 8.2, -20.0), PI / 2], [Vector3(12.0, BK_Y + 8.2, -20.0), PI / 2], [Vector3(18.0, BK_Y + 6.7, -8.0), 0.0]]:
		breakable(R, kit(R, "bk_trebuchet", t[0], t[1], 0.015), "wood", 220)

	# балкон: шипастая ограда (5 звеньев), стойка с оружием, рог войны на тумбе
	var rail := []
	for i in 5: rail.append([Vector3(-8.3 + 3.32 * (i + 0.5), 0, 12.85), 0.0])
	_bkGrid(R, "bk_railing", "metal", 140, 0.012, rail)
	_bkGrid(R, "bk_rack_weapons", "wood", 60, 0.012, [[Vector3(-8.3, 0, 14.8), 0.0], [Vector3(-9.6, BK_Y, 9.4), 0.0]])
	solid(R, -8.3, 14.8, 0.3, 1.0)
	var ped := kit(R, "prop_pedestal", Vector3(-5.8, 0, 15.9), 0.0, 0.015)
	breakable(R, ped, "stone", 90); solid(R, -5.8, 15.9, 0.35, 0.35, ped)
	addProp(R, func(): return kitItem("prop_war_horn", "Рог войны", "wood", 1.4), -5.8, 15.9, {"y": 1.13, "rot": 0.4, "hp": 999})
	# арка назад в тронный зал
	var back := mesh(Geo.box(2.6, 3.8, 0.1), toon(0x0c0810), 0); back.position = Vector3(0, 1.9, 17.55); g.add_child(back)
	var portal := portalMesh(2.3, 3.5); portal.position = Vector3(0, 1.75, 17.3); portal.rotation.y = PI; g.add_child(portal)
	R["portal"] = portal
	var s := makeSign("Тронный зал", "подойди к арке", 1.4, 0.45, "dark"); s.position = Vector3(0, 4.25, 16.9); s.rotation.y = PI; g.add_child(s)
	R["exit"] = Vector3(R.cx, 0, R.cz + 16.55)
	R["entry"] = Vector3(R.cx, 0, R.cz + 14.3)
	var bs := makeSign("Казармы", "Легион Владыки. Подъём — по крику, отбой — по трупам.", 3.0, 0.9, "wood", {"titleSize": 70, "size": 26})
	bs.position = Vector3(-8.65, BK_Y + 4.3, -1.5); bs.rotation.y = PI / 2; g.add_child(bs)

	# плац слева: мишени к балкону, чучела, стойки
	_bkGrid(R, "bk_target", "wood", 40, 0.012, [[Vector3(-8.2, BK_Y, 4.2), -PI / 2 + 0.2], [Vector3(-6.4, BK_Y, 4.8), -PI / 2], [Vector3(-4.6, BK_Y, 5.2), -PI / 2 - 0.2]])
	_bkGrid(R, "bk_dummy", "wood", 50, 0.012, [[Vector3(-7.4, BK_Y, 8.0), PI], [Vector3(-5.4, BK_Y, 8.6), PI + 0.3]])
	_bkGrid(R, "bk_rack_spears", "wood", 60, 0.012, [[Vector3(-3.0, BK_Y, 10.0), PI / 2], [Vector3(-9.6, BK_Y, 1.4), 0.0]])
	# у ворот: рогатки, шатёр интенданта
	_bkGrid(R, "bk_barricade", "wood", 50, 0.012, [[Vector3(-5.0, BK_Y, -15.5), 0.2], [Vector3(5.5, BK_Y, -15.5), -0.2]])
	breakable(R, kit(R, "bk_canopy", Vector3(-5.5, BK_Y, -12.0), 0.3, 0.015), "wood", 90)
	# справа: кузня легиона, котёл, навесы, поленница, псарня за оградой
	breakable(R, kit(R, "bk_forge", Vector3(7.2, BK_Y, -9.0), PI, 0.02), "stone", 300)
	breakable(R, kit(R, "bk_cauldron_fire", Vector3(11.0, BK_Y, -2.0), 0.0, 0.012), "metal", 120)
	for st in [Vector3(15.4, BK_Y, -7.6), Vector3(15.4, BK_Y, -13.2)]: breakable(R, kit(R, "bk_stall", st, 0.0, 0.015), "wood", 160)
	breakable(R, kit(R, "bk_woodpile", Vector3(10.0, BK_Y, -18.0), PI / 2, 0.012), "wood", 80)
	var fence := []
	for k in 5: fence.append([Vector3(7.0, BK_Y, 1.6 + 2.0 * k), PI / 2])
	_bkGrid(R, "bk_fence", "metal", 70, 0.01, fence)
	var cages := [Vector3(9.8, BK_Y, 7.4), Vector3(13.0, BK_Y, 7.6), Vector3(15.9, BK_Y, 6.4)]
	var cl := []
	for c in cages: cl.append([c, 0.0])
	_bkGrid(R, "bk_kennel_cage", "metal", 110, 0.01, cl)
	# костры
	var pits := [Vector3(1.6, BK_Y, 10.4), Vector3(-3.6, BK_Y, -4.0), Vector3(4.5, BK_Y, -13.0)]
	var pxf := []
	for p in pits: pxf.append(Transform3D(Basis(), o + p))
	if HallKit.has("bk_firepit"): HallKit.multi(absG, "bk_firepit", pxf, 0.012)
	for p in pits: barracks.fires.append(o + p + Vector3(0, 0.45, 0))
	barracks.fires.append(o + Vector3(11.0, BK_Y + 0.35, -2.0))
	barracks.fires.append(o + Vector3(7.2, BK_Y + 1.15, -9.0))
	for p in [towers[0], towers[1]]: barracks.fires.append(o + p + Vector3(0, 13.9, 0))
	var bl := []
	for f in barracks.fires: bl.append({"pos": f + Vector3(0, 0.4, 0), "color": 0xff9040, "energy": 7.0, "range": 9.0, "flicker": 1.0})
	R["lights"] = bl
	# ореолы огней (дешёвое «свечение» без постобработки)
	var hl := []
	for f in barracks.fires: hl.append({"pos": f + Vector3(0, 0.25, 0), "color": 0xff9a40, "size": 2.4, "k": 0.5})
	GlowFX.halos(absG, hl, "bk_halos")
	# следы на неразрушаемом: стены лоджии, задняя стена балкона, фасад казарм, фасад под балконом, стены двора
	for b in [[Vector3(-9.3, 3.2, 14.8), Vector3(0.6, 6.6, 4.4)], [Vector3(9.3, 3.2, 14.8), Vector3(0.6, 6.6, 4.4)], [Vector3(0, 3.2, 17.2), Vector3(18.0, 6.6, 0.4)],
			[Vector3(-10.7, BK_Y + 5.1, -3.2), Vector3(0.4, 10.2, 31.6)], [Vector3(3.2, BK_Y + 2.6, 12.9), Vector3(27.4, 5.2, 0.4)],
			[Vector3(17.2, BK_Y + 3.25, -3.6), Vector3(0.4, 6.5, 32.4)], [Vector3(2.0, BK_Y + 4.0, -19.1), Vector3(33.0, 8.0, 0.4)]]:
		var px := HallKit.proxy(g, Transform3D(Basis(), b[0]), b[1])
		breakable(R, px, "stone", 1e9, {"box": true, "fixed": true})

	# легион: строй орков салютует Владыке, шеренга скелетов, лучники у мишеней, гоблины у котла
	var orcA := []; var orcB := []
	for r in 3:
		for c in 4:
			var xf := Transform3D(Basis(Vector3.UP, randf_range(-0.08, 0.08)).scaled(Vector3.ONE * 0.95), Vector3(-2.0 + c * 1.6 + (0.35 if r % 2 else 0.0), BK_Y, -7.2 + r * 1.55))
			(orcA if c % 2 == 0 else orcB).append(xf)
	_bkCrowd(R, "warrior", "barb_a", "orc", orcA, 1.3, 0.0, "melee")
	_bkCrowd(R, "warrior", "barb_b", "orc", orcB, 1.3, 0.0, "melee")
	var sk := []
	for r in 2:
		for c in 4: sk.append(Transform3D(Basis().scaled(Vector3.ONE * 0.86), Vector3(-2.0 + c * 1.4, BK_Y, -13.2 + r * 1.4)))
	_bkCrowd(R, "skeleton", "skel_warrior", null, sk, 1.6, 0.5, "melee", 0.0)   # дальние — без контура (экономия на Quest)
	var ar := []
	for p in [Vector3(-7.6, BK_Y, -0.8), Vector3(-5.8, BK_Y, -1.1), Vector3(-4.0, BK_Y, -1.3)]: ar.append(Transform3D(Basis().scaled(Vector3.ONE * 0.86), p))
	_bkCrowd(R, "skelarcher", "skel_rogue", null, ar, 2.2, 0.2, "bow", 0.0)
	var gb := []
	for k in 3:
		var a := 0.6 + k * 2.1
		var p := Vector3(11.0 + sin(a) * 1.25, BK_Y, -2.0 + cos(a) * 1.25)
		gb.append(Transform3D(Basis(Vector3.UP, a + PI).scaled(Vector3.ONE * 0.66), p))
	_bkCrowd(R, "warrior", "rogue_h", "orc", gb, 0.9, 0.3, "melee")
	# живые: орк против скелета, гоблины, орк у чучела
	_bkActor("warrior", "barb_a", "orc", 0.95, Vector3(-1.2, BK_Y, 3.4), PI / 2, "spar", 0.0)
	_bkActor("skeleton", "skel_warrior", null, 0.86, Vector3(0.5, BK_Y, 3.4), -PI / 2, "spar", 0.5)
	_bkActor("warrior", "rogue_h", "orc", 0.66, Vector3(3.0, BK_Y, 7.4), PI / 2, "spar", 0.25)
	_bkActor("warrior", "rogue_h", "orc", 0.66, Vector3(4.2, BK_Y, 7.4), -PI / 2, "spar", 0.75)
	_bkActor("warrior", "barb_b", "orc", 0.95, Vector3(-7.4, BK_Y, 9.3), PI, "dummy", 0.2)
	# адские гончие: две в клетках, одна ходит по псарне
	var Cr = _cls("Creatures")
	if Cr != null and Cr.hasCreature("wolf"):
		for c in [[cages[0], 0.55, 0.0], [cages[2], 0.55, 0.0], [Vector3(11.6, BK_Y, 3.4), 2.6, 1.0]]:
			var ch = Cr.buildCreature("wolf", 1.7)
			if ch == null: continue
			var root := _root(ch)
			root.scale = Vector3.ONE * 0.85; root.position = c[0]
			g.add_child(root)
			barracks.hounds.append({"ch": ch, "c": c[0], "amp": c[1], "t": randf() * 6 + c[2] * 2})

## повторяющиеся вещи — одна сетка (мультимеш); удар «будит» экземпляр, и он ломается как обычный
func _bkGrid(R: Dictionary, name: String, mat: String, hp: float, outline: float, items: Array) -> void:
	if not HallKit.has(name): return
	var o := Vector3(R.cx, 0, R.cz)
	var list := []
	for it in items: list.append({"pos": o + (it[0] as Vector3), "quat": Quaternion(Vector3.UP, float(it[1]))})
	game.destruct.addGrid({"tag": name, "items": list, "geo": HallKit.geo(name), "mat": HallKit.lit(), "matName": mat, "hp": hp, "outline": outline, "scene": R.abs})

## живой солдат (полная анимация частей)
func _bkActor(kind: String, model: String, race, sc: float, pos: Vector3, yaw: float, role: String, ph: float) -> void:
	var R: Dictionary = barracks.R
	var opts := {"model": model}
	if race != null: opts["race"] = race
	var ch = buildCharacter(kind, 0, opts)
	if ch == null: return
	var root := _root(ch)
	root.scale = Vector3.ONE * sc; root.position = pos; root.rotation.y = yaw
	(R.group as Node3D).add_child(root)
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	barracks.actors.append({"ch": ch, "role": role, "ph": ph, "t": randf() * 3, "home": pos, "side": fwd, "last": 0.0,
		"hit": Vector3(R.cx, 0, R.cz) + pos + fwd * 1.0 + Vector3(0, 1.0, 0)})

## строй: две позы (замах / удар) одним MultiMesh каждая, по очереди — «муштра» за 4 вызова отрисовки
func _bkCrowd(R: Dictionary, kind: String, model: String, race, xfs: Array, period: float, ph: float, style: String, outline := 0.012) -> void:
	if xfs.is_empty(): return
	var a := _poseGeo(kind, model, race, {"attack": 0.15, "style": style, "t": 0.0})
	var b := _poseGeo(kind, model, race, {"attack": 0.6, "style": style, "t": 0.0})
	if a == null or b == null: return
	var ga := _crowdMM(R.group, a, xfs, outline)
	var gb := _crowdMM(R.group, b, xfs, outline)
	barracks.crowds.append({"a": ga, "b": gb, "period": period, "ph": ph})

static var _crowdMat: ToonMat = null
func _crowdMM(parent: Node3D, geo: Geo, xfs: Array, outline := 0.012) -> Node3D:
	if _crowdMat == null: _crowdMat = Toon.vcToon()
	var grp := G3.new("crowd")
	var mk := func(m: Mesh, mat: Material) -> void:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = m; mm.instance_count = xfs.size()
		for i in xfs.size(): mm.set_instance_transform(i, xfs[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm; mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grp.add_child(mi)
	mk.call(geo.mesh(), _crowdMat)
	if outline > 0: mk.call(geo.smooth().mesh(), Toon.outlineMat(outline))
	parent.add_child(grp)
	return grp

## снимок персонажа в позе: все части одним Geo с вершинными цветами
func _poseGeo(kind: String, model: String, race, st: Dictionary) -> Geo:
	var opts := {"model": model}
	if race != null: opts["race"] = race
	var ch = buildCharacter(kind, 0, opts)
	if ch == null: return null
	animate(ch, st)
	var root := _root(ch)
	var list := []
	_collectGeo(root, Transform3D(), list)
	root.free()
	return Geo.merge(list) if not list.is_empty() else null

func _collectGeo(n: Node, xf: Transform3D, out: Array) -> void:
	for c in n.get_children():
		if not (c is Node3D) or not (c as Node3D).visible: continue
		var cx: Transform3D = xf * (c as Node3D).transform
		if c is M3:
			var m := c as M3
			if m.name == "outline" or m.geometry == null: continue
			if m.geometry.col.size() == m.geometry.pos.size(): out.append(m.geometry.clone().apply(cx))
		_collectGeo(c, cx, out)

func updateBarracks(dt: float) -> void:
	var B := barracks
	if B.is_empty(): return
	var g = game
	B.t += dt
	for C in B.crowds:
		var on: bool = fmod(B.t / C.period + C.ph, 1.0) < 0.5
		C.a.visible = on; C.b.visible = not on
	for A in B.actors:
		A.t += dt
		var root := _root(A.ch)
		var cyc: float = fmod(A.t * 0.75 + A.ph, 1.0)
		animate(A.ch, {"attack": cyc, "style": "melee", "t": A.t, "walkPhase": A.t * 5, "walkAmp": 0.25 if A.role == "spar" else 0.0})
		root.position = A.home + A.side * (sin(A.t * 1.3 + A.ph * 6) * 0.12)
		if A.role == "dummy" and A.last < 0.6 and cyc >= 0.6:   # удар по чучелу — летит солома
			g.fx.particles.burst(A.hit, 6, 0xe2c278, 1.2, 0.06, 0.45)
		A.last = cyc
	for H in B.hounds:
		H.t += dt
		var root := _root(H.ch)
		var w: float = 0.9 / maxf(0.5, H.amp)
		root.position = H.c + Vector3(sin(H.t * w) * H.amp, 0, 0)
		root.rotation.y = PI / 2 if cos(H.t * w) > 0 else -PI / 2
		_call(H.ch, "tick", [dt, {"walkAmp": 0.6, "attack": 0}, false])
		if randf() < 0.15: g.fx.particles.spawn(root.global_position + Vector3(0, 0.55, 0), Vector3(0, 0.6, 0), 0xff5020, 0.07, 0.6, {"drag": 0.5})
	for f in B.fires:
		if randf() < 0.35:
			g.fx.particles.spawn(f + Vector3((randf() - 0.5) * 0.4, 0, (randf() - 0.5) * 0.4), Vector3(0, 1.2 + randf() * 0.8, 0), 0xffb050 if randf() < 0.5 else 0xff6020, 0.28, 0.6, {"drag": 0.6})

## вернуть туман и дальность камеры зала после Казарм
func _restoreSky() -> void:
	if _fogSave != null: Lights.fog(_fogSave[0], _fogSave[1], _fogSave[2], _fogSave[3])
	_fogSave = null
	if _lightSave != null:
		Lights.hemi(_lightSave[0][0], _lightSave[0][1], _lightSave[0][2])
		Lights.directional(_lightSave[1][0], _lightSave[1][1], _lightSave[1][2])
	_lightSave = null
	game.camera.far = 80; game.camera.near = 0.03

# ===== виды с утёса: «Деревня» (ночь) и «Королевство людей» (день) =====
## Модели — tools/blender/vista.py (vl_*, kg_*, vs_*); расстановка домов, деревьев, фонарей, труб и тумана —
## assets/vista/vista_layout.json (пишет тот же скрипт). Повелитель стоит на скальном уступе (y = 0, z 2…9.7), долина — ниже (vy).
## Всё ближе VISTA_NEAR ломается (магия, брошенные камни): одна разрушаемая сетка на вид модуля;
## дальше — статичные мультимеши без контура, деревья — упрощённые (_lo). Разрушенный дом перестаёт дымить и горит;
## утром (Destruct.reset) деревня снова цела.
const VISTA_LAYOUT := "res://assets/vista/vista_layout.json"
const VISTA_NEAR := 70.0
const VISTA_LO := 110.0
const VISTA_MAT := {"vl_house_b": "stone", "vs_well": "stone", "vl_bridge": "stone", "kg_house_a": "stone", "kg_watchtower": "stone"}
## прочность: сфера (40–80 урона взрывом) рушит деревянный дом с одного-двух попаданий, каменный — с двух-трёх
const VISTA_HP := {"vl_house_a": 70, "vl_house_b": 120, "vl_house_c": 80, "vl_house_d": 70, "vl_barn": 60, "kg_house_a": 120, "kg_house_b": 80,
	"kg_watchtower": 170, "vl_bridge": 300, "vl_lamp": 40, "vs_fence": 35, "vs_haystack": 30, "vs_well": 140, "vs_cart": 60, "vs_pine": 45, "vs_oak": 50, "vs_poplar": 40}
const VISTA_HOUSES := ["vl_house_a", "vl_house_b", "vl_house_c", "vl_house_d", "vl_barn", "kg_house_a", "kg_house_b", "kg_watchtower"]
static var _vistaLayout = null

static func vistaLayout() -> Dictionary:
	if _vistaLayout == null:
		_vistaLayout = {}
		var d = null
		if ResourceLoader.exists(VISTA_LAYOUT):
			var res = load(VISTA_LAYOUT)
			if res is JSON: d = res.data
		if d == null and FileAccess.file_exists(VISTA_LAYOUT): d = JSON.parse_string(FileAccess.get_file_as_string(VISTA_LAYOUT))
		if d is Dictionary: _vistaLayout = d
		else: push_error("castle: нет расстановки видов " + VISTA_LAYOUT)
	return _vistaLayout

func buildVillage(R: Dictionary) -> void:
	_buildVista(R, "village", "vl", {
		"fog": [0x34365e, 35.0, 480.0], "hemi": [0x5a64b0, 0x161628, 0.95], "dir": [0xa8b2ff, 0.8, Vector3(0.24, 0.42, -0.87)],
		"pl": 0xffc890, "pi": 5.0, "scene": [0.9, 1.0, 60.0, 12.0, 0.0],
		"water": {"deep": 0x050818, "sky": 0x141838, "glint": 0xc8ccf0, "sun": Vector3(0.24, 0.42, -0.87), "gk": 0.45},
		"smoke": 0x7c7ea4, "smokeK": 0.32, "mist": 0x7074a8, "lamp": 0xffb050, "night": true})

func buildKingdom(R: Dictionary) -> void:
	_buildVista(R, "kingdom", "kg", {
		"fog": [0xd0d8de, 90.0, 700.0], "hemi": [0xc8d4e8, 0x6a5e40, 1.25], "dir": [0xffe4b8, 1.6, Vector3(0.7, 0.75, 0.25)],
		"pl": 0xfff0d8, "pi": 3.0, "scene": [1.0, 1.0, 60.0, 12.0, 0.0],
		"water": {"deep": 0x14406a, "sky": 0x8ab8e0, "glint": 0xfff4d8, "sun": Vector3(0.5, 0.36, -0.79), "gk": 1.0, "scale": 0.05},
		"smoke": 0xe4e4ec, "smokeK": 0.38, "mist": 0xeef2f6, "night": false})

## крупный неподвижный меш вида (небо, земля, горы, поля, вода, город): без контура и без проверок попаданий
func _vkit(R: Dictionary, name: String, mat: Material = null) -> M3:
	if not HallKit.has(name): return null
	var m := HallKit.mesh(name, 0.0, mat)
	m.noRaycast = true
	(R.group as Node3D).add_child(m)
	return m

func _buildVista(R: Dictionary, key: String, pre: String, S: Dictionary) -> void:
	var g: G3 = R.group
	var L: Dictionary = vistaLayout().get(key, {})
	var vy: float = float(L.get("vy", -14.0))
	R["yard"] = {"y": vy, "bx": 4.3, "bz0": 1.9, "rail": 2.25, "railH": 1.0, "bz1": 9.7, "x0": -86.0, "x1": 86.0, "z0": -74.0, "z1": 1.4}
	R["vista"] = S
	R["scene"] = S.scene
	var absG := G3.new("room_" + key + "_abs"); absG.visible = false
	T3.add(game.scene, absG); R["abs"] = absG
	var o := Vector3(R.cx, 0, R.cz)
	var Vd := {"R": R, "key": key, "vy": vy, "wheel": null, "smoke": null, "smokeAt": [], "fires": [], "t": 0.0, "lights0": []}
	vistas[key] = Vd
	# небо, горы, земля, поля, вода, город — по одному мешу; уступ под ногами — с контуром
	_vkit(R, pre + "_sky", VistaFX.skyMat())
	for n in [pre + "_mountains", pre + "_terrain", pre + "_fields", pre + "_city"]: _vkit(R, n)
	_vkit(R, pre + "_water", VistaFX.waterMat(S.water))
	kit(R, pre + "_ledge", Vector3.ZERO, 0.0, 0.015)

	# расстановка: ближнее — разрушаемые сетки, дальнее — статичные мультимеши
	var near := {}; var far := {}
	var smokeItems := []; var lamps := []
	var chim: Dictionary = L.get("chimney", {})
	for it in L.get("items", []):
		var name: String = it[0]
		var p := Vector3(float(it[1]), float(it[2]), float(it[3]))
		var yaw := float(it[4]); var sc := float(it[5])
		var d := Vector2(p.x, p.z).length()
		var bas := Basis(Vector3.UP, yaw)
		if chim.has(name):
			for c in chim[name]:
				smokeItems.append({"pos": p + bas * (Vector3(float(c[0]), float(c[1]), float(c[2])) * sc), "h": randf_range(6.0, 9.0), "w": 1.3, "k": S.get("smokeK", 0.4) * (1.0 if d < 140.0 else 0.75)})
		if name == "vl_lamp": lamps.append({"pos": p + bas * Vector3(0.45, 2.45, 0), "d": d})
		if name == "vl_mill":
			breakable(R, kit(R, name, p, yaw, 0.015), "wood", 420)
			if L.has("wheel"):
				var w := kit(R, "vl_millrotor", T3.v3(L.wheel), 0.0, 0.012)
				Vd.wheel = w
				breakable(R, w, "wood", 200)
			continue
		if d < VISTA_NEAR and name != "vl_church":
			(near.get_or_add(name, []) as Array).append({"pos": o + p, "quat": Quaternion(Vector3.UP, yaw)})
		else:
			var nm := name
			if d > VISTA_LO and HallKit.has(name + "_lo"): nm = name + "_lo"
			(far.get_or_add(nm, []) as Array).append(Transform3D(bas.scaled(Vector3.ONE * sc), p))
	for name in near:
		if not HallKit.has(name): continue
		var house: bool = name in VISTA_HOUSES
		game.destruct.addGrid({"tag": name, "items": near[name], "geo": HallKit.geo(name), "mat": HallKit.lit(), "matName": VISTA_MAT.get(name, "wood"),
			"hp": VISTA_HP.get(name, 120), "outline": 0.012, "scene": absG,
			"onBreak": (func(B): _vistaBreak(key, B)) if house else null, "onReset": (func(B): _vistaRestore(key, B)) if house else null})
	for name in far:
		if HallKit.has(name): HallKit.multi(g, name, far[name], 0.0)

	# дым из труб, туман, огни фонарей
	if not smokeItems.is_empty():
		Vd.smoke = VistaFX.smoke(g, smokeItems, S.smoke)
		for s in smokeItems: Vd.smokeAt.append(s.pos)
	var mist := []
	for m in L.get("mist", []):
		mist.append({"pos": Vector3(float(m[0]), float(m[1]), float(m[2])), "sx": float(m[3]), "sz": float(m[4]), "k": float(m[5]), "yaw": float(m[6]) if m.size() > 6 else randf() * TAU})
	if not mist.is_empty(): VistaFX.mist(g, mist, S.mist)
	lamps.sort_custom(func(a, b): return a.d < b.d)
	var hl := []; var bl := []
	for lp in lamps:
		if lp.d < VISTA_NEAR: hl.append({"pos": lp.pos, "color": S.get("lamp", 0xffb050), "size": 1.6, "k": 0.55})
		if bl.size() < 7: bl.append({"pos": o + lp.pos + Vector3(0, -0.3, 0), "color": S.get("lamp", 0xffb050), "energy": 3.2, "range": 8.0, "flicker": 0.6})
	if not hl.is_empty(): GlowFX.halos(g, hl, key + "_halos")
	R["lights"] = bl
	Vd.lights0 = bl.duplicate()

	# следы на неразрушаемом: пол и край уступа, скалы по бокам и позади, обрыв, дно долины
	for b in [[Vector3(0, -0.3, 5.7), Vector3(10.4, 0.6, 8.4)], [Vector3(0, 0.4, 1.9), Vector3(10.0, 0.8, 0.7)],
			[Vector3(-6.3, 2.5, 5.5), Vector3(1.6, 5.0, 9.0)], [Vector3(6.3, 2.5, 5.5), Vector3(1.6, 5.0, 9.0)], [Vector3(0, 3.5, 10.9), Vector3(13.0, 7.0, 1.0)],
			[Vector3(0, vy * 0.5 - 0.6, 2.3), Vector3(26.0, absf(vy), 2.0)], [Vector3(0, vy - 0.3, -36.0), Vector3(170.0, 0.6, 72.0)]]:
		var px := HallKit.proxy(g, Transform3D(Basis(), b[0]), b[1])
		breakable(R, px, "stone", 1e9, {"box": true, "fixed": true})
	# камни на уступе — швырять в долину
	for c in [Vector3(-3.4, 0, 3.2), Vector3(-3.0, 0, 3.6), Vector3(3.3, 0, 3.0), Vector3(3.6, 0, 8.4)]:
		addProp(R, func(): return kitItem("vs_rock", "Камень", "stone", 5.0), c.x, c.z, {"hp": 999})
	# пещера назад в замок
	var portal := portalMesh(2.3, 3.5); portal.position = Vector3(0, 1.75, 10.25); portal.rotation.y = PI; g.add_child(portal)
	R["portal"] = portal
	var s := makeSign("Тронный зал", "подойди к пещере", 1.4, 0.45, "dark"); s.position = Vector3(0, 4.3, 9.95); s.rotation.y = PI; g.add_child(s)
	R["exit"] = Vector3(R.cx, 0, R.cz + 9.3)
	R["entry"] = Vector3(R.cx, 0, R.cz + 6.4)
	R["views"] = [{"n": "1_view", "p": Vector3(0, 1.7, 2.6), "look": Vector3(0, vy * 0.55, -60.0)},
		{"n": "2_down", "p": Vector3(0, 1.7, 3.0), "look": Vector3(4.0, vy, -26.0)},
		{"n": "3_left", "p": Vector3(0, 1.7, 4.0), "look": Vector3(-45.0, vy + 2.0, -40.0)},
		{"n": "4_right", "p": Vector3(0, 1.7, 4.0), "look": Vector3(45.0, vy + 2.0, -50.0)},
		{"n": "5_back", "p": Vector3(0, 1.7, 3.2), "look": Vector3(0, 1.6, 10.0)}]

## дом разрушен: его труба гаснет, на месте — пожар (с огнём в шейдере окружения)
func _vistaBreak(key: String, B) -> void:
	var Vd: Dictionary = vistas.get(key, {})
	if Vd.is_empty() or not (B is Dictionary) or not B.has("grid"): return
	var R: Dictionary = Vd.R
	var c: Vector3 = B.grid.c
	var local := c - Vector3(R.cx, 0, R.cz)
	for i in Vd.smokeAt.size():
		var sp: Vector3 = Vd.smokeAt[i]
		if Vector2(sp.x - local.x, sp.z - local.z).length() < 6.0: VistaFX.hideSmoke(Vd.smoke, i, false)
	var f := {"pos": Vector3(c.x, float(Vd.vy) + 0.6, c.z), "k": 1.0, "t": 0.0}
	Vd.fires.append(f)
	if Vd.fires.size() > 8: Vd.fires.pop_front()
	var bl: Array = R.lights
	var fl := {"pos": f.pos + Vector3(0, 2.0, 0), "color": 0xff7a30, "energy": 7.0, "range": 16.0, "flicker": 1.0}
	if bl.size() < 8: bl.append(fl)
	else: bl[7] = fl
	if room == R: WorldMat.setLights(bl)

## утро (Destruct.reset): дом снова цел — снова дымит, пожары гаснут
func _vistaRestore(key: String, B) -> void:
	var Vd: Dictionary = vistas.get(key, {})
	if Vd.is_empty(): return
	if Vd.smoke != null:
		for i in Vd.smokeAt.size(): VistaFX.hideSmoke(Vd.smoke, i, true)
	Vd.fires.clear()
	var R: Dictionary = Vd.R
	R["lights"] = (Vd.lights0 as Array).duplicate()
	if room == R: WorldMat.setLights(R.lights)

func updateVista(dt: float) -> void:
	var Vd: Dictionary = vistas.get(room.id, {})
	if Vd.is_empty(): return
	Vd.t += dt
	if Vd.wheel != null and is_instance_valid(Vd.wheel) and (Vd.wheel as Node3D).visible: (Vd.wheel as Node3D).rotation.x -= dt * 0.6
	var ps = game.fx.particles
	for f in Vd.fires:
		f.t += dt
		var p: Vector3 = f.pos
		var k: float = f.k
		for i in 2:
			var q := p + Vector3(randf_range(-1.8, 1.8) * k, randf() * 1.6 * k, randf_range(-1.8, 1.8) * k)
			ps.spawn(q, Vector3(randf_range(-0.4, 0.4), randf_range(2.0, 4.2), randf_range(-0.4, 0.4)), [0xffa040, 0xff6020, 0xffd060][randi() % 3], randf_range(0.5, 1.1) * k, randf_range(0.7, 1.3), {"drag": 0.4})
		if randf() < 0.2:
			ps.spawn(p + Vector3(randf_range(-1, 1), 2.0, randf_range(-1, 1)), Vector3(randf_range(-1.2, 1.2), randf_range(4.0, 6.5), randf_range(-1.2, 1.2)), 0xffc060, 0.08, 2.2, {"drag": 0.25, "star": true})
