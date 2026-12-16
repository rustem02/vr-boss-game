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
		{"id": "bed", "name": "Покои", "sub": "Здесь Повелитель отдыхает. Иногда.", "theta": 37.5, "hx": 5.0, "hz": 5.0, "h": 4.4, "light": 0xc890ff, "wall": bricks("#1e1428", 285), "floor": planks, "build": buildBedroom},
		{"id": "gold", "name": "Казна", "sub": "И рабочий кабинет. Счета сами себя не оплатят.", "theta": -52.5, "hx": 5.0, "hz": 5.0, "h": 4.4, "light": 0xffd070, "wall": bricks("#221a10", 40), "floor": flagstones, "build": buildTreasury},
		{"id": "forge", "name": "Кузница", "sub": "Подержи клинок в огне горна — закалишь его.", "theta": 97.5, "hx": 5.5, "hz": 5.0, "h": 4.6, "light": 0xff9050, "wall": bricks("#1e1412", 15), "floor": flagstones, "build": buildForge},
		{"id": "kitchen", "name": "Кухня", "sub": "Брось что-нибудь в котёл — подкрепишься.", "theta": -82.5, "hx": 5.0, "hz": 5.0, "h": 4.4, "light": 0xffc080, "wall": bricks("#1c1812", 35), "floor": planks, "build": buildKitchen},
		{"id": "cellar", "name": "Подвал", "sub": "Темницы, бочки и кое-кто ещё.", "theta": 127.5, "hx": 6.0, "hz": 5.0, "h": 3.2, "light": 0x80ffb8, "wall": bricks("#121614", 150), "floor": flagstones, "build": buildCellar},
		{"id": "trophy", "name": "Зал трофеев", "sub": "Летопись правления и память о павших (не наших).", "theta": -142.5, "hx": 6.0, "hz": 5.0, "h": 4.6, "light": 0xb880ff, "wall": bricks("#1a1424", 270), "floor": flagstones, "build": buildTrophy},
		{"id": "barracks", "name": "Казармы", "sub": "Легион тренируется. Стол войны — на балконе.", "hx": 24.0, "hz": 24.0, "h": 40.0, "light": 0xffb878, "custom": true, "cx": 0.0, "cz": 650.0, "build": buildBarracks},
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
		if not d.get("custom", false): shell(R)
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
	butler = {"ch": ch, "t": 0.0, "say": 6.0, "home": home, "hide": Vector3(8.9, 0, 7.5), "pos": home, "hitCd": 0.0, "walk": 0.0}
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
func buildBedroom(R: Dictionary) -> void:
	var g: G3 = R.group
	# кровать с балдахином
	var bed := G3.new(); bed.position = Vector3(-2.7, 0, -2.9); g.add_child(bed)
	var frameM := toon(0x2a1630); var sheet := toon(0x5a1a8a); var pillow := toon(0xe8d8f0)
	var base := mesh(Geo.box(2.4, 0.5, 3.0), frameM, 0.02); base.position.y = 0.25; bed.add_child(base)
	var mat := mesh(Geo.box(2.3, 0.25, 2.9), sheet, 0.02); mat.position.y = 0.62; bed.add_child(mat)
	for x in [-0.6, 0.6]:
		var p := mesh(Geo.box(0.8, 0.2, 0.45), pillow, 0.015); p.position = Vector3(x, 0.85, -1.15); bed.add_child(p)
	for xz in [[-1.15, -1.45], [1.15, -1.45], [-1.15, 1.45], [1.15, 1.45]]:
		var p := mesh(Geo.cylinder(0.07, 0.08, 3.0, 8), frameM, 0.015); p.position = Vector3(xz[0], 1.5, xz[1]); bed.add_child(p)
	var can := mesh(Geo.box(2.5, 0.12, 3.1), toon(0x3a0a5a), 0.02); can.position.y = 3.0; bed.add_child(can)
	var hb := mesh(Geo.box(2.4, 1.6, 0.15), frameM, 0.02); hb.position = Vector3(0, 1.1, -1.48); bed.add_child(hb)
	for x in [-0.7, 0.7]:
		var horn := mesh(Geo.cone(0.1, 0.5, 8), toon(0xd8c8a0), 0.01); horn.position = Vector3(x, 2.05, -1.48); horn.rotation.z = -0.4 if x > 0 else 0.4; bed.add_child(horn)
	for o in [base, mat, hb, can]: breakable(R, o, "wood", 240 if o == base else 120)
	solid(R, -2.7, -2.9, 1.25, 1.55, base)
	var bs := makeSign("Кровать", "Матрас набит перьями грифона. Под подушкой — план захвата мира. Версия 47.", 1.2, 0.72, "paper", {"size": 34})
	bs.position = Vector3(-1.0, 1.4, -4.93); g.add_child(bs)
	# тапочки с рожками
	for sx in [-1, 1]:
		var sl := prop([{"g": Geo.box(0.16, 0.08, 0.32), "c": 0x6a2a9a}, {"g": Geo.sphere(0.08, 10, 8), "c": 0x7a3ab0, "p": [0, 0.04, 0.1], "s": [1, 0.6, 1]}, {"g": Geo.cone(0.025, 0.12, 6), "c": 0xf0e0c0, "p": [-0.05, 0.1, 0.12], "r": [0, 0, 0.5]}, {"g": Geo.cone(0.025, 0.12, 6), "c": 0xf0e0c0, "p": [0.05, 0.1, 0.12], "r": [0, 0, -0.5]}], 0.008)
		sl.position = Vector3(-1.25 + sx * 0.12, 0.04, -1.1); sl.rotation.y = 0.2 * sx; g.add_child(sl)
	var ss := makeSign("", "Тапочки. Грозные.", 0.6, 0.18, "paper", {"size": 40}); ss.rotation.x = -PI / 2; ss.position = Vector3(-1.25, 0.02, -0.7); g.add_child(ss)
	# шкаф
	var wr := mesh(Geo.box(1.4, 2.8, 0.8), toon(0x2a1a22), 0.02); wr.position = Vector3(4.25, 1.4, -3.4); g.add_child(wr)
	breakable(R, wr, "wood", 200); solid(R, 4.25, -3.4, 0.75, 0.45, wr)
	var ws := makeSign("Гардероб", "12 одинаковых чёрных плащей. И один розовый — подарок, не спрашивай.", 1.0, 0.8, "paper", {"size": 30})
	ws.position = Vector3(3.53, 1.6, -3.4); ws.rotation.y = -PI / 2; g.add_child(ws)
	# зеркало
	var mirror := kit(R, "prop_mirror", Vector3(-4.86, 1.95, 1.4), -PI / 2, 0.02)
	breakable(R, mirror, "crystal", 60)
	var mcap := makeSign("Зеркало одержимости", "Свет мой зеркальце... — ...ты прекрасен. Ужасающе. Рога сегодня особенно блестят.", 1.1, 0.42, "paper", {"size": 28})
	mcap.position = Vector3(-4.93, 0.62, 1.4); mcap.rotation.y = PI / 2; g.add_child(mcap)
	var hs := kit(R, "prop_helm_stand", Vector3(3.9, 0, 2.3), -0.6)
	var helm := kit(R, "prop_helm", Vector3(3.9, 1.47, 2.3), -0.6 + PI, 0.012)
	breakable(R, hs, "wood", 70, {"falls": [{"mesh": helm, "mat": "metal", "groundY": 0.18}]}); breakable(R, helm, "metal", 90)
	solid(R, 3.9, 2.3, 0.3, 0.3, hs)
	# список дел и календарь
	var todo := makeSign("Дела на сегодня", "1. Захватить мир\n2. Купить новые тапки (эти съела крыса)\n3. Покормить крысу\n4. Разобраться с пророчеством — перенесено на завтра\n5. Улыбаться героям перед боем", 1.3, 1.3, "paper", {"size": 30, "left": true})
	todo.position = Vector3(4.93, 1.8, 0.6); todo.rotation.y = -PI / 2; g.add_child(todo)
	var cal := makeSign("Календарь", "Дней без героев:\n0", 0.9, 0.9, "paper", {"size": 52})
	cal.position = Vector3(1.6, 2.0, -4.93); g.add_child(cal)
	R["cal"] = cal
	# ковёр, тумбочка со свечой
	var rug := M3.new(Geo.circle(1.4, 24), toon(0x4a1070)); rug.rotation.x = -PI / 2; rug.position = Vector3(0.8, 0.01, 0.3); g.add_child(rug)
	var ns := mesh(Geo.box(0.6, 0.6, 0.5), toon(0x2a1630), 0.015); ns.position = Vector3(-0.9, 0.3, -4.4); g.add_child(ns); breakable(R, ns, "wood", 60); solid(R, -0.9, -4.4, 0.32, 0.27, ns)
	var candle := mesh(Geo.cylinder(0.04, 0.04, 0.18, 8), toon(0xf0e8d0), 0); candle.position = Vector3(-0.9, 0.69, -4.4); g.add_child(candle)
	R["flames"] = [Vector3(R.cx - 0.9, 0.82, R.cz - 4.4)]
	# Мистер Пушистик — плюшевый дракончик, его можно взять и бросить в героев
	addProp(R, func(): return {"mesh": prop([{"g": Geo.sphere(0.2, 12, 10), "c": 0xb070e0}, {"g": Geo.sphere(0.13, 12, 10), "c": 0xc890f0, "p": [0, 0.24, 0.04]}, {"g": Geo.sphere(0.03, 6, 6), "c": 0x101010, "p": [-0.05, 0.27, 0.15]}, {"g": Geo.sphere(0.03, 6, 6), "c": 0x101010, "p": [0.05, 0.27, 0.15]}, {"g": Geo.cone(0.04, 0.12, 6), "c": 0xffe0a0, "p": [-0.07, 0.36, 0], "r": [0, 0, 0.4]}, {"g": Geo.cone(0.04, 0.12, 6), "c": 0xffe0a0, "p": [0.07, 0.36, 0], "r": [0, 0, -0.4]}, {"g": Geo.cone(0.12, 0.25, 4), "c": 0x8a40c0, "p": [0, 0.06, -0.2], "r": [-1.2, 0, 0]}, {"g": Geo.box(0.3, 0.02, 0.14), "c": 0x9a50d0, "p": [-0.2, 0.12, -0.04], "r": [0, 0, 0.5]}, {"g": Geo.box(0.3, 0.02, 0.14), "c": 0x9a50d0, "p": [0.2, 0.12, -0.04], "r": [0, 0, -0.5]}], 0.01), "radius": 0.24, "mass": 0.6, "label": "Мистер Пушистик", "mat": "wood"}, -2.4, -3.3, {"y": 0.98, "rot": 0.3, "squeak": true, "hp": 999})

func buildTreasury(R: Dictionary) -> void:
	var g: G3 = R.group
	var goldM := toon(0xffc030); var coinM := toon(0xffd860)
	for xzs in [[-3.3, -3.4, 1.4], [3.4, -3.6, 1.1], [-3.8, 0.6, 0.9], [3.8, 1.8, 0.8]]:
		var x: float = xzs[0]; var z: float = xzs[1]; var s: float = xzs[2]
		var pile := mesh(Geo.cone(1.0 * s, 0.9 * s, 14), goldM, 0.02); pile.position = Vector3(x, 0.45 * s, z); g.add_child(pile)
		for i in 6:
			var c := mesh(Geo.cylinder(0.06, 0.06, 0.015, 10), coinM, 0); c.position = Vector3(x + (randf() - 0.5) * 2 * s, 0.01, z + (randf() - 0.5) * 2 * s); g.add_child(c)
		breakable(R, pile, "metal", 90); solid(R, x, z, 0.8 * s, 0.8 * s, pile)
	# стол и бумаги
	var desk := mesh(Geo.box(2.4, 0.9, 1.0), toon(0x3a2216), 0.02); desk.position = Vector3(0, 0.45, -3.7); g.add_child(desk)
	solid(R, 0, -3.7, 1.25, 0.55, desk)
	for i in 5:
		var p := M3.new(Geo.plane(0.3, 0.4), toon(0xe8dcc0)); p.rotation = Vector3(-PI / 2, 0, (randf() - 0.5) * 0.8); p.position = Vector3(-0.8 + i * 0.4, 0.91, -3.7 + (randf() - 0.5) * 0.3); g.add_child(p)
	var ink := kit(R, "prop_quill_ink", Vector3(0.95, 0.9, -3.5), 0.4, 0.008)
	var ledger := kit(R, "prop_ledger", Vector3(0.1, 0.9, -3.45), 0.15 + PI, 0.01)
	var pouch := kit(R, "prop_pouch", Vector3(-0.85, 0.9, -3.4), 0.5 + PI, 0.01)
	breakable(R, ledger, "wood", 40); breakable(R, ink, "crystal", 20); breakable(R, pouch, "wood", 40)
	var deskB = breakable(R, desk, "wood", 160)   # стол ломается — вещи падают
	if deskB != null: deskB.falls = [{"mesh": ledger, "mat": "wood", "groundY": 0.07}, {"mesh": ink, "mat": "crystal", "groundY": 0.06}, {"mesh": pouch, "mat": "wood", "groundY": 0.1}]
	var bill := makeSign("Счёт", "Гильдия строителей. Ремонт ворот: 3-й раз за месяц. 500 золотых. Просим героев выбивать ворота аккуратнее.", 1.1, 0.95, "paper", {"size": 28})
	bill.position = Vector3(-1.3, 2.1, -4.93); g.add_child(bill)
	var comp := makeSign("Жалоба", "От Гильдии авантюристов: «В вашем подземелье слишком много подземелья и слишком мало выживших».", 1.1, 0.95, "paper", {"size": 28})
	comp.position = Vector3(0, 2.25, -4.93); g.add_child(comp)
	reportSign = makeSign("Отчёт", "", 1.1, 0.95, "paper", {"size": 28, "live": true})
	reportSign.position = Vector3(1.3, 2.1, -4.93); g.add_child(reportSign)
	# автопортрет
	var portrait := Toon.canvasTex(256, 320, func(c, w, h) -> void:
		var gr = c.createLinearGradient(0, 0, 0, h); gr.addColorStop(0, "#3a1060"); gr.addColorStop(1, "#0a0410"); c.fillStyle = gr; c.fillRect(0, 0, w, h)
		c.fillStyle = "#1a0a24"; c.beginPath(); c.ellipse(128, 150, 60, 72, 0, 0, 7); c.fill(); c.fillRect(48, 210, 160, 120)
		c.fillStyle = "#e8d8b0"; c.beginPath(); c.moveTo(80, 100); c.lineTo(50, 30); c.lineTo(100, 90); c.fill(); c.beginPath(); c.moveTo(176, 100); c.lineTo(206, 30); c.lineTo(156, 90); c.fill()
		c.fillStyle = "#e080ff"; c.shadowColor = "#c040ff"; c.shadowBlur = 16; c.fillRect(98, 140, 20, 8); c.fillRect(138, 140, 20, 8)
		c.shadowBlur = 0; c.strokeStyle = "#c8a030"; c.lineWidth = 14; c.strokeRect(7, 7, w - 14, h - 14)
	)
	var pf := M3.new(Geo.plane(1.4, 1.75), BasicMat.new({"map": portrait})); pf.position = Vector3(-4.93, 2.2, -0.8); pf.rotation.y = PI / 2; g.add_child(pf)
	var pc := makeSign("", "Автопортрет. Скромный. Художник был отпущен (из пасти мимика).", 1.3, 0.38, "gold", {"size": 34}); pc.position = Vector3(-4.93, 1.1, -0.8); pc.rotation.y = PI / 2; g.add_child(pc)
	# мимик
	var chest := G3.new(); chest.position = Vector3(2.6, 0, -0.2); chest.rotation.y = -0.6; g.add_child(chest)
	var cb := mesh(Geo.box(1.0, 0.6, 0.65), toon(0x6a3a1a), 0.02); cb.position.y = 0.3; chest.add_child(cb)
	var lidP := G3.new(); lidP.position = Vector3(0, 0.6, -0.32); chest.add_child(lidP)
	var lid := mesh(Geo.box(1.0, 0.2, 0.65), toon(0x7a4a22), 0.02); lid.position = Vector3(0, 0.1, 0.32); lidP.add_child(lid)
	var teeth := []
	for i in 7:
		var t := mesh(Geo.cone(0.04, 0.12, 4), toon(0xf8f0e0), 0); t.position = Vector3(-0.4 + i * 0.133, 0.58, 0.3); t.rotation.x = PI; chest.add_child(t); teeth.append(t)
	var tongue := mesh(Geo.box(0.3, 0.04, 0.4), toon(0xd04060), 0); tongue.position = Vector3(0, 0.55, 0.05); chest.add_child(tongue)
	var eyeM := BasicMat.new({"color": 0xffe060})
	var eye := M3.new(Geo.sphere(0.05, 8, 6), eyeM); eye.position = Vector3(-0.2, 0.3, 0.33); chest.add_child(eye)
	var eye2 := M3.new(eye.geometry, eyeM); eye2.position = Vector3(0.2, 0.3, 0.33); chest.add_child(eye2)
	for o in [cb, lid]: breakable(R, o, "wood", 150)
	solid(R, 2.6, -0.2, 0.6, 0.6, cb)
	var ms := makeSign("", "Обычный сундук. Не мимик.", 0.8, 0.25, "paper", {"size": 40}); ms.position = Vector3(2.6, 0.02, 0.6); ms.rotation.x = -PI / 2; g.add_child(ms)
	mimic = {"R": R, "chest": chest, "lidP": lidP, "cb": cb, "t": 0.0, "bite": 0.0, "line": 0, "cd": 0.0, "at": Vector3(R.cx + 2.6, 0, R.cz - 0.2)}
	# запасная корона на подушке
	var cush := mesh(Geo.box(0.6, 0.18, 0.6), toon(0x8a1a3a), 0.015); cush.position = Vector3(-1.8, 0.95, 1.8); g.add_child(cush)
	var stand := mesh(Geo.cylinder(0.18, 0.25, 0.86, 8), toon(0x4a3a5a), 0.015); stand.position = Vector3(-1.8, 0.43, 1.8); g.add_child(stand)
	breakable(R, stand, "stone", 80, {"falls": [{"mesh": cush, "mat": "wood", "groundY": 0.1}]}); solid(R, -1.8, 1.8, 0.3, 0.3, stand)
	addProp(R, func(): return kitItem("prop_crown", "Корона (запасная)", "metal", 0.8), -1.8, 1.8, {"y": 1.1, "hp": 999})
	var cs := makeSign("", "Корона (запасная). Основную украл герой. Опять.", 0.9, 0.3, "gold", {"size": 34}); cs.position = Vector3(-1.8, 0.5, 2.14); g.add_child(cs)
	# мешки с золотом можно швырять
	for xz in [[1.6, 2.4], [2.3, 2.8], [-3.0, 3.0]]:
		addProp(R, func(): return {"mesh": prop([{"g": Geo.sphere(0.22, 10, 8), "c": 0x8a6a3a, "s": [1, 0.85, 1]}, {"g": Geo.cylinder(0.06, 0.1, 0.12, 8), "c": 0x7a5a2a, "p": [0, 0.2, 0]}, {"g": Geo.cylinder(0.05, 0.05, 0.01, 8), "c": 0xffd040, "p": [0, 0.27, 0]}], 0.01), "radius": 0.24, "mass": 2.5, "label": "Мешок золота", "mat": "wood"}, xz[0], xz[1])
	R["flames"] = [Vector3(R.cx + 0.95, 1.3, R.cz - 3.5)]

func _goreItem(kind: String, mat: String) -> Dictionary:
	var m = game.gore.call(kind)
	var d: Dictionary = (m as Dictionary).duplicate() if m is Dictionary else {"mesh": _f(m, "mesh"), "radius": _f(m, "radius", 0.3), "mass": _f(m, "mass", 1.0), "label": _f(m, "label", "")}
	d["mat"] = mat
	return d

func buildForge(R: Dictionary) -> void:
	var g: G3 = R.group
	# горн
	var fm := toon(0x3a2a2a)
	var fb := mesh(Geo.box(2.4, 1.0, 1.8), fm, 0.03); fb.position = Vector3(-3.7, 0.5, -3.5); g.add_child(fb)
	var back := mesh(Geo.box(2.4, 2.0, 0.5), fm, 0.03); back.position = Vector3(-3.7, 2.0, -4.2); g.add_child(back)
	var hood := mesh(Geo.cylinder(0.5, 1.3, 1.2, 4), fm, 0.03); hood.position = Vector3(-3.7, 3.5, -3.6); hood.rotation.y = PI / 4; g.add_child(hood)
	var coals := M3.new(Geo.box(1.8, 0.1, 1.2), BasicMat.new({"color": 0xff6020})); coals.position = Vector3(-3.7, 1.04, -3.3); g.add_child(coals)
	solid(R, -3.7, -3.5, 1.25, 0.95, fb)
	breakable(R, back, "stone", 300); breakable(R, hood, "stone", 200)
	fire = Vector3(R.cx - 3.7, 1.35, R.cz - 3.3)
	var fs := makeSign("Горн", "Подержи клинок в огне — закалишь: урон ×1.5 до конца следующей волны.", 1.4, 0.7, "wood", {"size": 30})
	fs.position = Vector3(-1.8, 2.2, -4.93); g.add_child(fs)
	# наковальня
	var anvil := kit(R, "prop_anvil", Vector3(-0.6, 0, -2.4), PI, 0.02)
	var hammer := kit(R, "prop_forge_hammer", Vector3(-0.55, 0.78, -2.32), 0.35, 0.01)
	var tongs := kit(R, "prop_tongs", Vector3(-0.75, 0.735, -2.5), -0.25, 0.008)
	breakable(R, anvil, "metal", 220, {"falls": [{"mesh": hammer, "mat": "metal", "groundY": 0.1}, {"mesh": tongs, "mat": "metal", "groundY": 0.05}]})
	solid(R, -0.6, -2.4, 0.5, 0.25, anvil)
	# точильный круг
	var gs := G3.new(); gs.position = Vector3(1.8, 0, -4.0); g.add_child(gs)
	var gbase := mesh(Geo.box(0.9, 0.7, 0.5), toon(0x4a2c18), 0.02); gbase.position.y = 0.35; gs.add_child(gbase)
	var wh := mesh(Geo.cylinder(0.42, 0.42, 0.14, 18), toon(0x8a8090), 0.015); wh.rotation.z = PI / 2; wh.position.y = 1.0; gs.add_child(wh)
	wheel = wh; breakable(R, gbase, "wood", 100); solid(R, 1.8, -4.0, 0.5, 0.3, gbase)
	# стойка с оружием (украшение)
	var rack := mesh(Geo.box(0.2, 0.15, 3.4), toon(0x3a2216), 0.015); rack.position = Vector3(5.3, 2.2, -0.5); g.add_child(rack)
	var Wp = _cls("Weapons")
	if Wp != null:
		var all: Array = _const("Weapons", "WEAPONS", []) + _const("Weapons", "LOOSE_WEAPONS", [])
		for i in mini(7, all.size()):
			var m: Node3D = Wp.buildWeaponMesh(all[i]); m.position = Vector3(5.25, 1.6, -2.0 + i * 0.5); m.rotation = Vector3.ZERO; m.scale = Vector3.ONE * 0.85; g.add_child(m)
	var rs := makeSign("Стойка", "Запасное оружие. Не трогать — это на чёрный день. Каждый день чёрный.", 1.3, 0.55, "wood", {"size": 30})
	rs.position = Vector3(5.43, 3.05, -0.5); rs.rotation.y = -PI / 2; g.add_child(rs)
	# чучело героя
	var dum := G3.new(); dum.position = Vector3(1.8, 0, 0.6); g.add_child(dum)
	var post := mesh(Geo.cylinder(0.06, 0.08, 1.5, 8), toon(0x5a3a20), 0.015); post.position.y = 0.75; dum.add_child(post)
	var body := mesh(Geo.cylinder(0.28, 0.24, 0.75, 10), toon(0xc8a850), 0.02); body.position.y = 1.2; dum.add_child(body)
	var arms := mesh(Geo.cylinder(0.06, 0.06, 1.2, 8), toon(0xc8a850), 0.015); arms.rotation.z = PI / 2; arms.position.y = 1.4; dum.add_child(arms)
	var head := mesh(Geo.sphere(0.2, 12, 10), toon(0xe8d8a0), 0.015); head.position.y = 1.78; dum.add_child(head)
	var hair := mesh(Geo.cone(0.22, 0.25, 8), toon(0xffe060), 0.01); hair.position.y = 1.95; dum.add_child(hair)
	var cape := M3.new(Geo.plane(0.6, 0.9), toon(0xf4f6ff, {"side": T3.DOUBLE})); cape.position = Vector3(0, 1.15, -0.27); dum.add_child(cape)
	breakable(R, body, "wood", 160, {"falls": [{"mesh": head, "mat": "wood", "groundY": 0.2}, {"mesh": hair, "mat": "wood", "groundY": 0.1}, {"mesh": arms, "mat": "wood", "groundY": 0.06}]})
	breakable(R, head, "wood", 50, {"falls": [{"mesh": hair, "mat": "wood", "groundY": 0.1}]})
	solid(R, 1.8, 0.6, 0.25, 0.25, post)
	var ds := makeSign("Чучело Героя пророчества", "Тренировочное. Пятьдесят третье по счёту.", 1.2, 0.5, "paper", {"size": 32, "titleSize": 36})
	ds.position = Vector3(1.8, 0.02, 1.5); ds.rotation.x = -PI / 2; g.add_child(ds)
	# ведро и бочка с водой — можно бросать
	addProp(R, func(): return _goreItem("barrel", "wood"), -1.8, 1.8)
	addProp(R, func(): return {"mesh": prop([{"g": Geo.cylinder(0.17, 0.13, 0.3, 10), "c": 0x6a6a78}, {"g": Geo.torus(0.16, 0.01, 4, 12), "c": 0x3a3a44, "p": [0, 0.17, 0], "r": [PI / 2, 0, 0]}], 0.01), "radius": 0.18, "mass": 1.0, "label": "Ведро", "mat": "metal"}, -2.4, 0.9)
	R["flames"] = []

func buildKitchen(R: Dictionary) -> void:
	var g: G3 = R.group
	# котёл
	var pot := mesh(Geo.sphere(0.85, 16, 12, 0, TAU, PI * 0.35, PI * 0.65), toon(0x1a1a22, {"side": T3.DOUBLE}), 0.02)
	pot.position = Vector3(0, 0.95, -2.6); g.add_child(pot)
	var soup := M3.new(Geo.circle(0.75, 20), BasicMat.new({"color": 0x70e060})); soup.rotation.x = -PI / 2; soup.position = Vector3(0, 1.35, -2.6); g.add_child(soup)
	for a in [0.0, 2.1, 4.2]:
		var leg := mesh(Geo.cylinder(0.05, 0.05, 0.6, 6), toon(0x1a1a22), 0.01); leg.position = Vector3(sin(a) * 0.6, 0.3, -2.6 + cos(a) * 0.6); g.add_child(leg)
	solid(R, 0, -2.6, 0.85, 0.85, pot)
	breakable(R, pot, "metal", 400)
	cauldron = {"at": Vector3(R.cx, 1.3, R.cz - 2.6), "soup": soup, "t": 0.0}
	var cs := makeSign("Котёл", "Брось сюда что угодно — сварю. Восстанавливает ману и здоровье.", 1.2, 0.6, "wood", {"size": 30})
	cs.position = Vector3(0, 2.6, -4.93); g.add_child(cs)
	var menu := makeSign("Меню недели", "Пн — похлёбка из драконьих хвостиков\nВт — пирог с паутиной\nСр — грибы подземелья (светятся не все)\nЧт — «Сюрприз некроманта»\nПт — что приползёт\nСб — пир в честь себя\nВс — разгрузочный день: только души", 1.6, 1.6, "paper", {"size": 30, "left": true})
	menu.position = Vector3(-4.93, 2.0, -1.0); menu.rotation.y = PI / 2; g.add_child(menu)
	# стол на одного
	var table := mesh(Geo.box(1.6, 0.85, 1.0), toon(0x4a2c18), 0.02); table.position = Vector3(3.0, 0.42, 0.6); g.add_child(table)
	var chair := mesh(Geo.box(0.6, 1.5, 0.6), toon(0x3a2216), 0.02); chair.position = Vector3(3.0, 0.75, 1.55); g.add_child(chair)
	breakable(R, table, "wood", 140); breakable(R, chair, "wood", 80)
	solid(R, 3.0, 0.6, 0.85, 0.55, table); solid(R, 3.0, 1.55, 0.32, 0.32, chair)
	var plate := mesh(Geo.cylinder(0.2, 0.18, 0.03, 14), toon(0xf0f0f0), 0.005); plate.position = Vector3(3.0, 0.87, 0.75); g.add_child(plate)
	var ts := makeSign("", "Стол на одного. Гостей не ждём, гости сами приходят.", 1.0, 0.3, "paper", {"size": 32}); ts.position = Vector3(3.0, 0.02, -0.25); ts.rotation.x = -PI / 2; g.add_child(ts)
	# полка с банками
	var shelf := mesh(Geo.box(0.4, 0.08, 2.6), toon(0x3a2216), 0.01); shelf.position = Vector3(4.8, 1.7, -2.6); g.add_child(shelf)
	var jars := [["Сушёные глаза", 0x9ad0ff], ["Соль", 0xffffff], ["Слизь (свежая)", 0x80ff60], ["Не открывать", 0xff6080]]
	for i in jars.size():
		var j := mesh(Geo.cylinder(0.13, 0.13, 0.35, 10), toon(jars[i][1], {"transparent": true, "opacity": 0.85}), 0.01); j.position = Vector3(4.8, 1.92, -3.6 + i * 0.6); g.add_child(j); breakable(R, j, "crystal", 10)
	var js := makeSign("", "Сушёные глаза · Соль · Слизь (свежая) · Не открывать", 2.4, 0.22, "paper", {"size": 30}); js.position = Vector3(4.93, 1.48, -2.6); js.rotation.y = -PI / 2; g.add_child(js)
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
		, 2.5 + i * 0.32, 0.45 + (i % 2) * 0.25, {"y": 0.85 + 0.15, "hp": 20})
	addProp(R, func(): return _goreItem("crate", "wood"), -3.4, 2.4)
	addProp(R, func(): return _goreItem("barrel", "wood"), -3.9, 1.4)
	R["flames"] = [Vector3(R.cx, 0.15, R.cz - 2.6)]

func buildCellar(R: Dictionary) -> void:
	var g: G3 = R.group
	# две камеры с решётками вдоль задней стены
	captives = []
	var lines := [["Выпусти! Я больше не буду!", "Я тут с прошлой пятницы...", "А обед будет?"], ["Пророчество тебя победит!", "...но не сегодня, да?", "Можно мне хотя бы подушку?"]]
	var xs := [-3.0, 0.6]
	for i in 2:
		var x: float = xs[i]
		var bars := []
		for k in 9: bars.append({"g": Geo.cylinder(0.035, 0.035, 2.4, 6), "c": 0x3a3a44, "p": [-1.2 + k * 0.3, 1.2, 0]})
		bars.append({"g": Geo.box(2.6, 0.08, 0.08), "c": 0x2a2a30, "p": [0, 2.35, 0]}); bars.append({"g": Geo.box(2.6, 0.08, 0.08), "c": 0x2a2a30, "p": [0, 0.3, 0]})
		var bm := prop(bars, 0.008); bm.position = Vector3(x, 0, -3.0); g.add_child(bm)
		for sx in [-1, 1]:
			var wl := mesh(Geo.box(0.3, R.h, 2.0), toon(0x2a2e2a), 0.02); wl.position = Vector3(x + sx * 1.45, R.h / 2, -4.0); g.add_child(wl)
		solid(R, x, -3.0, 1.3, 0.12, bm)
		var ch = buildCharacter("priest" if i else "warrior", i, {"model": "proc"})
		if ch != null:
			_hideWeapons(ch)
			var root := _root(ch)
			root.scale = Vector3.ONE * 0.66; root.position = Vector3(R.cx + x, 0, R.cz - 4.0); _call(ch, "setFace", ["scared"])
			T3.add(game.scene, root)
			var C := {"R": R, "ch": ch, "home": root.position, "free": false, "gone": false, "t": randf() * 5, "lines": lines[i], "li": 0, "say": 3.0 + i * 4, "bars": bm}
			captives.append(C)
			breakable(R, bm, "metal", 70, {"onBreak": func(_a = null, _b = null): freeCaptive(C)})
		else: breakable(R, bm, "metal", 70)
		var s := makeSign("Камера %d" % (i + 1), "Жрица. Пыталась исцелить Повелителя. Без спроса." if i else "Рыцарь. Вызвал Повелителя на дуэль. Проиграл камню-ножницам-бумаге.", 1.2, 0.55, "paper", {"size": 28})
		s.position = Vector3(x, 2.65, -2.9)
		if R.h < 3.3: s.position.y = 2.75
		s.scale = Vector3.ONE * 0.8; g.add_child(s)
	# бочки «Слёзы героев»
	for xz in [[5.2, -4.2], [5.2, -3.4], [4.4, -4.2]]:
		var b: Node3D = _f(game.gore.barrel(), "mesh"); b.scale = Vector3.ONE * 1.7; b.position = Vector3(xz[0], 0.53, xz[1]); g.add_child(b); breakable(R, b, "wood", 60); solid(R, xz[0], xz[1], 0.45, 0.45, b)
	var bs := makeSign("Слёзы героев", "Урожай 1247 года. Выдержка — до следующего пророчества.", 1.2, 0.6, "wood", {"size": 28})
	bs.position = Vector3(5.93, 2.0, -3.6); bs.rotation.y = -PI / 2; g.add_child(bs)
	addProp(R, func(): return _goreItem("barrel", "wood"), 4.6, -1.8)
	addProp(R, func(): return _goreItem("crate", "wood"), 3.8, -1.2)
	addProp(R, func(): return _goreItem("rock", "stone"), -4.8, 1.8)
	# котёл извлечения душ с перегонной колбой
	var cru := kit(R, "prop_crucible", Vector3(-3.0, 0, 2.3), 0.0, 0.02)
	breakable(R, cru, "metal", 300); solid(R, -3.0, 2.3, 0.65, 0.65, cru)
	for fl in [["prop_flask_0", -1.9, 2.9], ["prop_flask_1", -1.65, 3.1]]:
		var fn: String = fl[0]
		addProp(R, func(): return kitItem(fn, "Зелье", "crystal", 0.4), fl[1], fl[2], {"hp": 15})
	var csub := makeSign("", "Котёл душ. Не пробовать. Особенно фиолетовое.", 1.0, 0.3, "paper", {"size": 32})
	csub.rotation.x = -PI / 2; csub.position = Vector3(-3.0, 0.02, 3.3); g.add_child(csub)
	# подвесная клетка
	var cage := kit(R, "prop_cage", Vector3(4.4, 0, 2.0), 0.4, 0.015)
	breakable(R, cage, "metal", 160); solid(R, 4.4, 2.0, 0.62, 0.62, cage)
	# колесо дознания
	var wf := kit(R, "prop_wheel_frame", Vector3(5.2, 0, 0.2), 0.0, 0.015)
	var wd := kit(R, "prop_rack_disc", Vector3(5.2, 1.18, 0.2), 0.0, 0.015)
	breakable(R, wf, "wood", 120, {"falls": [{"mesh": wd, "mat": "metal", "groundY": 0.8}]}); breakable(R, wd, "metal", 110)
	solid(R, 5.2, 0.2, 0.3, 0.6, wf)
	# жаровня с углями — в ней раскалённое клеймо, рядом ключи от камер
	var cb := kit(R, "prop_coal_brazier", Vector3(-0.9, 0, -1.3), 0.0, 0.012)
	breakable(R, cb, "metal", 80); solid(R, -0.9, -1.3, 0.4, 0.4, cb)
	addProp(R, func(): return kitItem("prop_branding_iron", "Клеймо покорности", "metal", 1.2), -0.75, -1.3, {"y": 0.74, "rot": 0.3, "hp": 999})
	addProp(R, func(): return kitItem("prop_keys", "Ключи от камер", "metal", 0.3), 0.1, -1.6, {"hp": 999})
	# прикованный скелет-стажёр
	var sk = buildCharacter("skeleton", 0, {"model": "skel_minion"})
	if sk != null:
		_hideWeapons(sk)
		var sr := _root(sk)
		sr.scale = Vector3.ONE * 0.66; sr.position = Vector3(R.cx - 5.6, 0, R.cz + 1.0); sr.rotation.y = PI / 2
		animate(sk, {"cheer": true, "t": 0.0})
		T3.add(game.scene, sr); intern = sk
	for y in [1.6]:
		for dz in [-0.35, 0.35]:
			var chn := mesh(Geo.torus(0.06, 0.015, 6, 10), toon(0x3a3a44), 0); chn.position = Vector3(-5.93, y, 1.0 + dz); chn.rotation.y = PI / 2; g.add_child(chn)
	var isn := makeSign("Стажёр", "Спросил про отпуск.", 0.9, 0.4, "paper", {"size": 36}); isn.position = Vector3(-5.93, 2.45, 1.0); isn.rotation.y = PI / 2; g.add_child(isn)
	# книга жалоб
	var lec := mesh(Geo.box(0.5, 1.0, 0.4), toon(0x3a2216), 0.015); lec.position = Vector3(-2.6, 0.5, 2.6); lec.rotation.y = 0.4; g.add_child(lec)
	var book := mesh(Geo.box(0.5, 0.06, 0.36), toon(0x6a1a2a), 0.01); book.position = Vector3(-2.6, 1.05, 2.6); book.rotation = Vector3(-0.3, 0.4, 0); g.add_child(book)
	breakable(R, lec, "wood", 60, {"falls": [{"mesh": book, "mat": "wood", "groundY": 0.05}]}); solid(R, -2.6, 2.6, 0.3, 0.3, lec)
	var ks := makeSign("Книга жалоб", "Жалоб: 0. Жалобщиков: тоже 0. Совпадение?", 0.9, 0.5, "paper", {"size": 32}); ks.position = Vector3(-2.6, 1.5, 2.95); ks.rotation.y = 0.4 + PI; g.add_child(ks)
	# крыса (появится, когда загрузятся модели существ)
	rat = {"R": R, "ch": null, "t": 0.0}
	R["flames"] = [Vector3(R.cx - 5.8, 2.0, R.cz - 1.5), Vector3(R.cx + 5.8, 2.0, R.cz + 1.5)]
	for f in R.flames:
		var t := mesh(Geo.cylinder(0.04, 0.06, 0.4, 6), toon(0x3a2216), 0.01); t.position = Vector3(f.x - R.cx, f.y - 0.25, f.z - R.cz); g.add_child(t)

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
	for i in fallen.size():
		var side := -1 if i < 3 else 1
		var k := i % 3
		var s := makeSign(fallen[i][0], fallen[i][1], 1.3, 0.75, "gold", {"size": 30, "titleSize": 44})
		s.position = Vector3(side * 5.93, 2.4, -3.0 + k * 2.4); s.rotation.y = -side * PI / 2; g.add_child(s)
		# трофей под табличкой
		var ped := mesh(Geo.box(0.5, 1.1, 0.5), toon(0x3a2a4a), 0.015); ped.position = Vector3(side * 5.55, 0.55, -3.0 + k * 2.4); g.add_child(ped)
		var tr := prop(trophies[i], 0.008); tr.position = Vector3(side * 5.55, 1.3, -3.0 + k * 2.4); g.add_child(tr)
		breakable(R, ped, "stone", 80, {"falls": [{"mesh": tr, "mat": "wood", "groundY": 0.08}]}); solid(R, side * 5.55, -3.0 + k * 2.4, 0.3, 0.3, ped)
	# статуя Повелителя
	var st := G3.new(); st.position = Vector3(0, 0, -3.4); g.add_child(st)
	var sm := toon(0x7a7088)
	var ped := mesh(Geo.box(1.6, 0.8, 1.6), toon(0x4a3a5a), 0.02); ped.position.y = 0.4; st.add_child(ped)
	var body := mesh(Geo.cylinder(0.45, 0.65, 1.8, 10), sm, 0.02); body.position.y = 1.7; st.add_child(body)
	var head := mesh(Geo.sphere(0.35, 12, 10), sm, 0.02); head.position.y = 2.85; st.add_child(head)
	var horns := prop([{"g": Geo.cone(0.08, 0.5, 8), "c": 0x7a7088, "p": [-0.25, 0.3, 0], "r": [0, 0, 0.5]}, {"g": Geo.cone(0.08, 0.5, 8), "c": 0x7a7088, "p": [0.25, 0.3, 0], "r": [0, 0, -0.5]}], 0.015); horns.position.y = 2.85; st.add_child(horns)
	var arm := mesh(Geo.cylinder(0.1, 0.1, 1.0, 8), sm, 0.015); arm.position = Vector3(0.55, 2.4, 0); arm.rotation.z = -0.6; st.add_child(arm)
	breakable(R, body, "stone", 260, {"falls": [{"mesh": head, "mat": "stone", "groundY": 0.3}, {"mesh": horns, "mat": "stone", "groundY": 0.1}, {"mesh": arm, "mat": "stone", "groundY": 0.1}], "onBreak": func(_a = null, _b = null): game.hud.toast("Третья статуя за неделю. Скульптор будет рад.")})
	breakable(R, head, "stone", 80, {"falls": [{"mesh": horns, "mat": "stone", "groundY": 0.1}]})
	breakable(R, ped, "stone", 300)
	solid(R, 0, -3.4, 0.85, 0.85, ped)
	var ss := makeSign("Повелитель", "В полный рост (почти). Скульптор попросил не уточнять.", 1.3, 0.5, "gold", {"size": 30}); ss.position = Vector3(0, 0.4, -2.58); g.add_child(ss)
	# пустая витрина
	var vit := mesh(Geo.box(0.9, 1.0, 0.9), toon(0x3a2a4a), 0.015); vit.position = Vector3(2.6, 0.5, 1.6); g.add_child(vit)
	var glass := M3.new(Geo.box(0.8, 0.8, 0.8), BasicMat.new({"color": 0xc0e0ff, "transparent": true, "opacity": 0.18, "depthWrite": false})); glass.position = Vector3(2.6, 1.4, 1.6); g.add_child(glass)
	breakable(R, glass, "crystal", 15); breakable(R, vit, "stone", 100); solid(R, 2.6, 1.6, 0.5, 0.5, vit)
	var vs := makeSign("", "Место для головы Героя пророчества. Пока пусто.", 1.0, 0.32, "gold", {"size": 32}); vs.position = Vector3(2.6, 0.5, 2.06); g.add_child(vs)
	# летопись правления
	chronSign = makeSign("Летопись правления", "", 1.8, 1.6, "stone", {"size": 34, "left": true, "titleSize": 54, "live": true})
	chronSign.position = Vector3(-2.4, 2.2, -4.93); g.add_child(chronSign)
	# проклятый двуручник Владыки — воткнут в камень
	var sst := kit(R, "prop_sword_stone", Vector3(-2.6, 0, 1.6), 0.3, 0.02)
	var gsw := kit(R, "prop_greatsword", Vector3(-2.6, 0.3, 1.6), 0.6, 0.012)
	breakable(R, gsw, "metal", 400); breakable(R, sst, "stone", 260, {"falls": [{"mesh": gsw, "mat": "metal", "groundY": 0.05}]})
	solid(R, -2.6, 1.6, 0.45, 0.45, sst)
	var gss := makeSign("Клинок Владыки", "Проклят. Вытащить нельзя — пробовали трое героев. Теперь они в летописи.", 1.2, 0.36, "gold", {"size": 30})
	gss.rotation.x = -PI / 2; gss.position = Vector3(-2.6, 0.02, 2.45); g.add_child(gss)
	R["flames"] = [Vector3(R.cx - 5.8, 3.4, R.cz + 1.8), Vector3(R.cx + 5.8, 3.4, R.cz + 1.8)]

# ===== партия =====
func reset() -> void:
	if room != null and room.has("yard"): _restoreSky()
	room = null; fading = null; armed = true; since = 9
	for R in rooms:
		R.group.visible = false
		if R.has("abs"): R.abs.visible = false
	light.intensity = 0
	spawnProps()
	for C in captives:
		C.free = false; C.gone = false
		var root := _root(C.ch)
		root.visible = true; root.position = C.home; root.rotation.y = 0; _call(C.ch, "setFace", ["scared"])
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
	if R.has("yard"):
		# под открытым небом: свет над балконом, дальний туман грозового неба, камера видит дальше
		light.intensity = 16; light.position = Vector3(R.cx, 4.5, R.cz + 15.0)
		_fogSave = Lights.cur_fog.duplicate()
		Lights.fog(0x3a3448, 30, 330)
		g.camera.far = 200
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
	if R.has("yard"): _restoreSky()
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
		for f in room.get("flames", []): fx.particles.spawn(f, Vector3((randf() - 0.5) * 0.1, 0.5, (randf() - 0.5) * 0.1), 0xffb050 if randf() < 0.5 else 0xff6020, 0.08, 0.35, {"drag": 0.5})
	if room != null and room.get("portal") != null: room.portal.material.opacity = 0.75 + sin(g.time * 3) * 0.15

	updateButler(dt, cam)
	if room != null and room.has("yard"): updateBarracks(dt)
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
		s.position.y = 1.35 + sin(cauldron.t * 2) * 0.02
		if rid == "kitchen" and randf() < 0.3:
			g.fx.particles.spawn(cauldron.at + Vector3((randf() - 0.5) * 1.0, 0.05, (randf() - 0.5) * 1.0), Vector3(0, 0.6, 0), 0x90ff70, 0.08, 0.5, {"drag": 0.5})
	if rid == "forge" and fire != null and randf() < 0.9:
		for i in 2:
			var c = Toon.PURPLE if randf() < 0.25 else (0xff9030 if randf() < 0.5 else 0xff5010)
			g.fx.particles.spawn(fire + Vector3((randf() - 0.5) * 1.4, -0.25, (randf() - 0.5) * 0.9), Vector3(0, 1.2 + randf(), 0), c, 0.14, 0.55, {"drag": 0.5})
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
			var to := Vector3(ex.x - root.position.x, 0, ex.z - root.position.z)
			var d := to.length()
			if C.t > 1.5:
				var n := to.normalized()
				root.position += n * minf(d, dt * 1.8); root.rotation.y = atan2(n.x, n.z)
			animate(C.ch, {"walkPhase": C.t * 10, "walkAmp": 1 if C.t > 1.5 else 0, "t": C.t, "cheer": C.t < 1.5})
			if d < 0.5:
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
		var px: float = r.R.cx + cos(a) * 3.6
		var pz: float = r.R.cz + 0.4 + sin(a * 2) * 1.6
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

	# балкон: шипастая ограда (5 звеньев), стойка с оружием, рог войны на тумбе, стол войны (court.gd)
	var rail := []
	for i in 5: rail.append([Vector3(-8.3 + 3.32 * (i + 0.5), 0, 12.85), 0.0])
	_bkGrid(R, "bk_railing", "metal", 140, 0.012, rail)
	_bkGrid(R, "bk_rack_weapons", "wood", 60, 0.012, [[Vector3(-8.3, 0, 14.8), 0.0], [Vector3(-9.6, BK_Y, 9.4), 0.0]])
	solid(R, -8.3, 14.8, 0.3, 1.0)
	var ped := kit(R, "prop_pedestal", Vector3(-5.8, 0, 15.9), 0.0, 0.015)
	breakable(R, ped, "stone", 90); solid(R, -5.8, 15.9, 0.35, 0.35, ped)
	addProp(R, func(): return kitItem("prop_war_horn", "Рог войны", "wood", 1.4), -5.8, 15.9, {"y": 1.13, "rot": 0.4, "hp": 999})
	solid(R, Court.TABLE_POS.x, Court.TABLE_POS.z, 1.6, 1.6)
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
	game.camera.far = 80
