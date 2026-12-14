## Порт menu.js. Меню в VR: открывается кликом левого стика. Игра на паузе, указка — луч правого
## контроллера, выбор — правый курок. Вкладки: «Как играть», «Магия», «Настройки»; внизу
## «Продолжить» и «Выйти из VR». Настройки (settings.hints/turn/vol/gate) — в Store, ключ boss-settings.
class_name VrMenu
extends RefCounted

const FONT := "\"Rubik\", \"Segoe UI\", sans-serif"
const HEAD := "\"Russo One\", \"Segoe UI\", sans-serif"
const W := 1400
const H := 1050
const MW := 1.5          # ширина панели в метрах
const MH := MW * H / W

const HOWTO := [
	["Цель", "ты — финальный босс и хозяин замка; отбивай волны героев, а потом встреть Героя пророчества"],
	["Замок", "между волнами ворота закрыты: подойди к двери с табличкой — попадёшь в покои, казну, кузницу, кухню, подвал или зал трофеев"],
	["Ворота", "рычаг «Открыть ворота» у трона (возьмись или толкни рукой) или таймер на табло; таймер — в настройках"],
	["Оружие", "руки пустые; хват у плеча, пояса или бедра достаёт оружие со спины, отпустил — оно рассыпается"],
	["Удар", "просто маши рукой с оружием: режет тела по линии удара, ломает предметы, стены и колонны"],
	["Бросок оружия", "резкий замах и отпусти хват в движении; своё оружие потом само вернётся"],
	["Чужое оружие", "коса, булава, катана и алебарда у колонн: хват рядом — подобрать"],
	["Телекинез", "наведи руку на врага, существо, тело, предмет или оружие вдали и зажми хват — оно прилетит к руке"],
	["Бросок телекинезом", "держа хват, махни и отпусти — бросок; резкий рывок от себя — откинуть"],
	["Толчок и щит", "B / Y: коротко — толчок, держать — щит из ладони (отражает снаряды)"],
	["Движение", "левый стик — ходьба, правый ← → — поворот, ↑ рык, ↓ ярость, клик — рывок"],
	["Меню", "клик левого стика: пауза, это меню, настройки, выход"],
]

var game
var open := false
var tab := "howto"
var hover = null
var buttons := []
var settings := {"hints": true, "turn": 30, "vol": 100, "gate": 60}
var cv: JsCanvas
var tex: Texture2D
var mesh: M3
var laser: M3
var dot: M3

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
static func _f(o, k: String, def = null):
	if o == null: return def
	if o is Dictionary: return o.get(k, def)
	if o is Object:
		var v = o.get(k)
		return def if v == null else v
	return def
func _sfx(m: String) -> void:
	var s = _f(game, "sfx")
	if s != null and s.has_method(m): s.call(m)

func _init(g) -> void:
	game = g
	open = false; tab = "howto"; hover = null; buttons = []
	settings = {"hints": true, "turn": 30, "vol": 100, "gate": 60}
	var raw = Store.getItem("boss-settings")
	var saved = JSON.parse_string(raw if raw is String else "{}")
	if saved is Dictionary:
		for k in saved: settings[k] = saved[k]
	for k in ["turn", "vol", "gate"]: settings[k] = int(settings[k])
	settings.hints = bool(settings.hints)
	cv = JsCanvas.new(W, H)
	tex = cv.texture
	var mm := BasicMat.new({"map": tex, "transparent": true, "depthTest": false, "depthWrite": false, "fog": false})
	mm.render_priority = 110
	mesh = M3.new(Geo.plane(MW, MH), mm)
	mesh.renderOrder = 1100; mesh.visible = false
	T3.add(g.scene, mesh)
	# луч-указка и точка
	var lg := Geo.cylinder(0.003, 0.003, 1, 6, 1, true); lg.translate(0, 0.5, 0); lg.rotateX(-PI / 2)
	var lm := BasicMat.new({"color": 0xd090ff, "transparent": true, "opacity": 0.8, "depthTest": false, "fog": false})
	lm.render_priority = 111
	laser = M3.new(lg, lm)
	laser.renderOrder = 1101; laser.visible = false; laser.frustumCulled = false; laser.noRaycast = true
	var dm := BasicMat.new({"color": 0xffffff, "depthTest": false, "fog": false})
	dm.render_priority = 112
	dot = M3.new(Geo.sphere(0.008, 8, 6), dm)
	dot.renderOrder = 1102; dot.visible = false; dot.noRaycast = true
	T3.add(g.scene, laser); T3.add(g.scene, dot)
	apply()

func save() -> void: Store.setItem("boss-settings", JSON.stringify(settings))

## применить настройки к игре
func apply() -> void:
	var g = game
	var S := settings
	g.snapAngle = S.turn * PI / 180.0
	var vc = _f(g, "vrControls")
	if vc != null: vc.userToggle = null if S.hints else false
	var sfx = _f(g, "sfx")
	if sfx != null:
		if "volume" in sfx: sfx.volume = S.vol / 100.0
		# в JS: sfx.master.gain.value = 0.5 * volume — громкость применяет сам Sfx
		if sfx.has_method("applyVolume"): sfx.applyVolume()

func toggle() -> void:
	if open: close()
	else: show()

func show() -> void:
	var g = game
	open = true
	if tab == "": tab = "howto"
	var cam: Node3D = g.camera
	var p := T3.world_pos(cam)
	var f := -T3.world_xf(cam).basis.z
	f.y = 0
	if f.length_squared() < 1e-4: f = Vector3(0, 0, -1)
	f = f.normalized()
	var mp := p + f * 1.35
	mp.y = p.y - 0.12
	mesh.position = mp
	T3.look_at(mesh, Vector3(p.x, mp.y, p.z))
	mesh.visible = true
	# отпускаем всё, что было в руках, чтобы ничего не «застряло» на паузе
	var P = g.player
	for h in ["R", "L"]:
		P.stopCharge(h)
		var HH = P.H[h]
		if _f(HH, "rune"):
			HH.rune = null
			var stroke = _f(HH, "stroke")
			if stroke != null: stroke.clear()
	P.merge = null
	if _f(P, "mergeOrb") != null: P.mergeOrb.visible = false
	if P.has_method("stopMergeSnd"): P.stopMergeSnd()
	draw()
	_sfx("pop")

func close() -> void:
	open = false; mesh.visible = false; laser.visible = false; dot.visible = false
	_sfx("pop")

## Пересечение луча с панелью: {distance, point, uv} или null (как Raycaster по плоскости, лицевая сторона)
func _hitPanel(o: Vector3, d: Vector3):
	var xf := T3.world_xf(mesh)
	var inv := xf.affine_inverse()
	var lo := inv * o
	var ld := inv.basis * d
	if ld.z >= -1e-6: return null      # луч должен входить с лицевой стороны (+Z)
	var t := -lo.z / ld.z
	if t < 0: return null
	var lp := lo + ld * t
	if absf(lp.x) > MW / 2 or absf(lp.y) > MH / 2: return null
	var wp := xf * lp
	return {"distance": o.distance_to(wp), "point": wp, "uv": Vector2(lp.x / MW + 0.5, lp.y / MH + 0.5)}

## кадр: луч правого контроллера, наведение, щелчок курком
func update(click := false) -> void:
	if not open: return
	var g = game
	var src = _f(_f(g, "xr"), "rayR")
	if src == null: return
	var sx := T3.world_xf(src)
	var o := sx.origin
	var d := (sx.basis.get_rotation_quaternion() * Vector3(0, 0, -1)).normalized()
	var hit = _hitPanel(o, d) if mesh.visible else null
	var over = null
	var len := 3.0
	if hit != null:
		len = hit.distance
		var x: float = hit.uv.x * W
		var y: float = (1 - hit.uv.y) * H
		for b in buttons:
			if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h: over = b
		dot.position = hit.point; dot.visible = true
	else: dot.visible = false
	# Луч: геометрия вытянута вдоль -Z, поэтому ориентируем -Z на цель
	# (в JS lookAt разворачивал +Z к цели и луч уходил назад; здесь луч смотрит вперёд).
	laser.visible = true; laser.position = o
	laser.basis = VrControls.lookBasis(o, o + d)
	laser.scale = Vector3(1, 1, len)
	var oid = over.id if over != null else null
	var hid = hover.id if hover != null else null
	if oid != hid:
		hover = over; draw()
		if over != null: g.haptic("R", 0.2, 15)
	if click and over != null:
		g.haptic("R", 0.5, 30); press(over.id)

func press(id: String) -> void:
	var g = game
	var S := settings
	if id.begins_with("tab:"): tab = id.substr(4)
	elif id == "resume": close(); return
	elif id == "exit":
		close()
		if g.has_method("exitVR"): g.exitVR()
		else:
			var xri := XRServer.find_interface("OpenXR")
			if xri and xri.is_initialized(): xri.uninitialize()
		return
	elif id == "gore": g.gore.toggle()
	elif id == "hints": S.hints = not S.hints
	elif id == "turn-": S.turn = maxi(15, S.turn - 15)
	elif id == "turn+": S.turn = mini(90, S.turn + 15)
	elif id == "vol-": S.vol = maxi(0, S.vol - 10)
	elif id == "vol+": S.vol = mini(100, S.vol + 10)
	elif id == "gate":
		var o := [60, 120, 180, 0]
		S.gate = o[(o.find(int(S.gate)) + 1) % o.size()]
		if g.state == "home": g.gateT = g.gateDelay()
	save(); apply()
	_sfx("pop")
	draw()

# ===== рисование =====
func btn(c: Ctx2D, id: String, x: float, y: float, w: float, h: float, label: String, o := {}) -> void:
	var on: bool = hover != null and hover.id == id
	var act: bool = o.get("active", false)
	c.beginPath(); c.roundRect(x, y, w, h, 18)
	c.fillStyle = "rgba(140,60,230,0.9)" if act else ("rgba(110,50,190,0.85)" if on else "rgba(40,18,70,0.9)"); c.fill()
	c.lineWidth = 5 if on else 3; c.strokeStyle = "#ffffff" if on else "#a060ff"; c.stroke()
	c.fillStyle = "#fff"; c.font = "%dpx %s" % [o.get("size", 34), HEAD if o.get("head", false) else FONT]; c.textAlign = "center"; c.textBaseline = "middle"
	c.fillText(label, x + w / 2, y + h / 2 + 2)
	buttons.append({"id": id, "x": x, "y": y, "w": w, "h": h})

func draw() -> void:
	var c: Ctx2D = cv.getContext("2d")
	buttons = []
	c.clearRect(0, 0, W, H)
	c.beginPath(); c.roundRect(6, 6, W - 12, H - 12, 40); c.fillStyle = "rgba(12,4,24,0.985)"; c.fill()
	c.lineWidth = 6; c.strokeStyle = "#a060ff"; c.stroke()
	c.textAlign = "left"; c.textBaseline = "middle"
	c.fillStyle = "#fff"; c.font = "56px " + HEAD; c.shadowColor = "#a040ff"; c.shadowBlur = 20
	c.fillText("Пауза", 50, 70); c.shadowBlur = 0
	c.fillStyle = "#c8b0f0"; c.font = "28px " + FONT; c.fillText("Наведи правый контроллер и нажми курок", 300, 74)
	var tabs := [["howto", "Как играть"], ["magic", "Магия"], ["settings", "Настройки"]]
	for i in tabs.size():
		btn(c, "tab:" + tabs[i][0], 50 + i * 330, 120, 310, 72, tabs[i][1], {"active": tab == tabs[i][0], "head": true, "size": 32})
	var top := 220
	if tab == "howto": drawRows(c, HOWTO, top, 300, 56)
	elif tab == "magic": drawMagic(c, top)
	else: drawSettings(c, top)
	btn(c, "resume", 50, H - 120, 640, 80, "Продолжить", {"head": true, "size": 36})
	btn(c, "exit", W - 690, H - 120, 640, 80, "Выйти из VR", {"head": true, "size": 36})
	cv.update()

func drawRows(c: Ctx2D, rows: Array, top: float, kw: float, gap := 66.0) -> void:
	c.textAlign = "left"; c.textBaseline = "middle"
	# ширина колонки ключей не меньше самого длинного ключа (в JS «Бросок телекинезом» налезал на текст)
	c.font = "bold 30px " + FONT
	for r in rows: kw = maxf(kw, c.measureText(r[0]).width + 22)
	for i in rows.size():
		var y := top + 26 + i * gap
		c.textAlign = "left"
		c.font = "bold 30px " + FONT; c.fillStyle = "#e8d4ff"; c.fillText(rows[i][0], 56, y)
		c.font = "27px " + FONT; c.fillStyle = "#d0c0e8"
		wrapText(c, rows[i][1], 56 + kw, y, W - 110 - kw, 30)

func wrapText(c: Ctx2D, text: String, x: float, y: float, maxW: float, lh: float) -> void:
	var words := text.split(" ")
	var line := ""
	var lines := []
	for w in words:
		var t := line + " " + w if line != "" else w
		if c.measureText(t).width > maxW and line != "": lines.append(line); line = w
		else: line = t
	lines.append(line)
	var y0 := y - (lines.size() - 1) * lh / 2
	for i in lines.size(): c.fillText(lines[i], x, y0 + i * lh)

func drawMagic(c: Ctx2D, top: float) -> void:
	c.textAlign = "left"; c.textBaseline = "middle"
	c.font = "bold 30px " + FONT; c.fillStyle = "#ffe080"
	c.fillText("Курок: держи — заряд в ладони, отпусти — выстрел из ладони. A / X коротко — следующее заклинание.", 56, top + 10)
	var SPELLS: Array = _const("Magic", "SPELLS", [])
	var BIG: Dictionary = _const("Magic", "BIG", {})
	for i in SPELLS.size():
		var s = SPELLS[i]
		c.textAlign = "left"
		var col := 0 if i < 4 else 1
		var row := i % 4
		var x := 56 + col * 650
		var y := top + 70 + row * 56
		c.font = "bold 28px " + FONT; c.fillStyle = "#e8d4ff"; c.fillText("%d. %s" % [i + 1, _f(s, "name", "")], x, y)
		c.font = "24px " + FONT; c.fillStyle = "#c8b8e0"; c.fillText(str(_f(s, "desc", "")), x + 36, y + 26)
	var bn := func(k: String) -> String: return str(_f(BIG.get(k), "name", ""))
	var rows := [
		["Руны", "держи A / X и рисуй указательным пальцем, отпусти: круг — пила, линия — режущая волна, зигзаг — цепная молния, другой знак — взрывная руна. Можно двумя руками сразу"],
		["Мощная магия", "оба курка, сведи ладони, держи, отпусти: руки вверх — %s, вниз — %s, вперёд — %s" % [bn.call("meteor"), bn.call("nova"), bn.call("beam")]],
		["Хлопок", "хлопни ладонями — ударная волна, отражает снаряды"],
	]
	drawRows(c, rows, top + 300, 230, 96)

func drawSettings(c: Ctx2D, top: float) -> void:
	var g = game
	var S := settings
	c.textAlign = "left"; c.textBaseline = "middle"
	var row := func(i: int, label: String, val) -> float:
		var y := top + 30 + i * 110
		c.textAlign = "left"; c.textBaseline = "middle"
		c.font = "bold 34px " + FONT; c.fillStyle = "#e8d4ff"; c.fillText(label, 60, y + 38)
		if val != null:
			c.font = "bold 36px " + FONT; c.fillStyle = "#ffe080"; c.textAlign = "center"; c.fillText(str(val), 1010, y + 38); c.textAlign = "left"
		return y
	var goreOn: bool = bool(_f(_f(g, "gore"), "enabled", true))
	var y: float = row.call(0, "Кровь", null)
	btn(c, "gore", 760, y, 500, 76, "Включена" if goreOn else "Выкл (фиолетовые искры)", {"active": goreOn, "size": 30})
	y = row.call(1, "Подсказки над контроллерами", null)
	btn(c, "hints", 760, y, 500, 76, "Включены" if S.hints else "Выключены", {"active": S.hints})
	y = row.call(2, "Угол поворота стиком", "%d°" % S.turn)
	btn(c, "turn-", 760, y, 120, 76, "−", {"size": 48}); btn(c, "turn+", 1140, y, 120, 76, "+", {"size": 48})
	y = row.call(3, "Громкость", "%d%%" % S.vol)
	btn(c, "vol-", 760, y, 120, 76, "−", {"size": 48}); btn(c, "vol+", 1140, y, 120, 76, "+", {"size": 48})
	y = row.call(4, "Ворота открываются сами", null)
	var gl := "только по рычагу"
	if S.gate: gl = "через 1 минуту" if S.gate < 120 else "через %d минуты" % (S.gate / 60)
	btn(c, "gate", 760, y, 500, 76, gl, {"active": S.gate != 0, "size": 30})
