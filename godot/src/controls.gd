## Порт controls.js: подсказки управления для контроллеров Meta Quest 3 (Touch Plus) в VR:
## карточки над каждым контроллером и большая доска с раскладкой перед игроком.
class_name VrControls
extends RefCounted

const VR_LAYOUT := {
	"right": {
		"title": "Правый контроллер",
		"rows": [
			["Хват у плеча / пояса", "взять оружие со спины"],
			["Взмах", "удар, режет тела и ломает всё"],
			["Отпустить хват", "оружие рассыпается (в замахе — бросок)"],
			["Курок держать / отпустить", "заряд в ладони / выстрел"],
			["Хват, рука на цель", "телекинез: враг, тело, предмет, оружие"],
			["Хват у чужого оружия", "подобрать (коса, булава...)"],
			["A нажать / держать", "сменить заклинание / рисовать руну"],
			["B нажать / держать", "толчок / щит"],
			["Стик ← →", "поворот"],
			["Стик ↑ / ↓", "рык / ярость"],
			["Клик стика", "тёмный рывок"],
		],
	},
	"left": {
		"title": "Левый контроллер",
		"rows": [
			["Хват у плеча / пояса", "взять оружие со спины"],
			["Взмах", "удар, режет тела и ломает всё"],
			["Отпустить хват", "оружие рассыпается (в замахе — бросок)"],
			["Курок держать / отпустить", "заряд в ладони / выстрел"],
			["Хват, рука на цель", "телекинез: враг, тело, предмет, оружие"],
			["Хват у чужого оружия", "подобрать (коса, булава...)"],
			["X нажать / держать", "сменить заклинание / рисовать руну"],
			["Y нажать / держать", "толчок / щит"],
			["Стик", "ходьба"],
			["Клик стика", "меню: пауза, магия, настройки, выход"],
			["Рукой по рычагу", "открыть ворота (у трона)"],
			["Подойти к двери", "войти в комнату замка"],
		],
	},
	"both": {
		"title": "Обе руки",
		"rows": [
			["Заряды в ладонях вместе", "держи, отпусти: вверх Звездопад, вниз Сверхновая, вперёд Луч"],
			["Хлопок ладонями", "ударная волна, отражает снаряды"],
			["Телекинез: махни и отпусти", "бросок; резкий рывок от себя — откинуть"],
			["Курок отпущен", "заклинание вылетает из ладони; держать можно сколько угодно"],
			["Предметы, стены, потолок", "режь, круши, бросай — ломается всё, следы остаются"],
			["Руна: круг/линия/зигзаг/знак", "пила / волна / цепная молния / взрыв; двумя руками сразу"],
		],
	},
}

const FONT := "Rubik"
const HEAD := "Russo One"
const PRIORITY := 100   # three renderOrder 1000 -> render_priority (макс. 127)

var game
var cards := {}
var board := {}
var boardMode := "title"
var userToggle = null   # null — авто, true/false — игрок сам включил/выключил

## Панель на холсте: {mesh, redraw: Callable(mode, extra), cv}
static func panel(w: int, h: int, mw: float, draw: Callable) -> Dictionary:
	var cv := JsCanvas.new(w, h)
	var mat := BasicMat.new({"map": cv.texture, "transparent": true, "depthTest": false, "depthWrite": false, "fog": false})
	mat.render_priority = PRIORITY
	var mesh := M3.new(Geo.plane(mw, mw * h / w), mat)
	mesh.renderOrder = 1000
	mesh.noRaycast = true
	var redraw := func(mode = "", extra = "") -> void:
		var c: Ctx2D = cv.getContext("2d")
		c.clearRect(0, 0, w, h)
		draw.call(c, w, h, mode, extra)
		cv.update()
	redraw.call("", "")
	return {"mesh": mesh, "redraw": redraw, "cv": cv}

## Подбор размеров шрифта колонки «кнопка — действие», чтобы текст не налезал (в JS размеры были
## фиксированы, и длинные строки перекрывались). Начинает с исходных размеров JS. -> [kf, vf, kw]
static func fitCol(c: Ctx2D, rows: Array, colW: float, kf0: int, vf0: int, kw0: float, gap := 18.0) -> Array:
	var kf := kf0; var vf := vf0
	while true:
		c.font = "bold %dpx %s" % [kf, FONT]
		var kmax := 0.0
		for r in rows: kmax = maxf(kmax, c.measureText(r[0]).width)
		c.font = "%dpx %s" % [vf, FONT]
		var vmax := 0.0
		for r in rows: vmax = maxf(vmax, c.measureText(r[1]).width)
		var kw := maxf(kw0 * kf / kf0, kmax + gap)
		if kw + vmax <= colW or vf <= 16: return [kf, vf, kw]
		kf -= 1; vf -= 1
	return [kf0, vf0, kw0]

static func drawCard(c: Ctx2D, w: int, h: int, side: String) -> void:
	var L: Dictionary = VR_LAYOUT[side]
	c.beginPath(); c.roundRect(4, 4, w - 8, h - 8, 26); c.fillStyle = "rgba(16,6,30,0.9)"; c.fill()
	c.lineWidth = 4; c.strokeStyle = "#a060ff"; c.stroke()
	c.fillStyle = "#e0c0ff"; c.font = "34px " + HEAD; c.textBaseline = "middle"; c.fillText(L.title, 28, 46)
	var rows: Array = L.rows
	var rowH := (h - 96.0) / rows.size()
	var F := fitCol(c, rows, w - 48.0, 26, 24, 306.0)
	for i in rows.size():
		var y := 96 + rowH * (i + 0.5)
		c.font = "bold %dpx %s" % [F[0], FONT]; c.fillStyle = "#ffffff"; c.fillText(rows[i][0], 24, y)
		c.font = "%dpx %s" % [F[1], FONT]; c.fillStyle = "#d8c4f0"; c.fillText(rows[i][1], 24 + F[2], y)

static func drawBoard(c: Ctx2D, w: int, h: int, mode = "", extra = "") -> void:
	c.beginPath(); c.roundRect(6, 6, w - 12, h - 12, 40); c.fillStyle = "rgba(14,5,28,0.92)"; c.fill()
	c.lineWidth = 6; c.strokeStyle = "#a060ff"; c.stroke()
	c.textAlign = "center"; c.textBaseline = "middle"
	c.fillStyle = "#ffffff"; c.font = "70px " + HEAD; c.shadowColor = "#a040ff"; c.shadowBlur = 24
	c.fillText("Пророчество исполнилось" if mode == "ending" else "Финальный босс", w / 2.0, 82)
	c.shadowBlur = 0
	c.fillStyle = "#d0b0ff"; c.font = "32px " + FONT
	c.fillText(extra if mode == "ending" and str(extra) != "" else "Управление контроллерами Meta Quest 3", w / 2.0, 146)
	c.textAlign = "left"
	# раскладка как в JS (строки по 46 px от 276), но сжимается, если строк больше (в левой их 12)
	# или текст шире колонки — в JS здесь всё перекрывалось
	var nmax: int = maxi(VR_LAYOUT.left.rows.size(), VR_LAYOUT.right.rows.size())
	var B: Dictionary = VR_LAYOUT.both
	var brows: Array = B.rows
	var step := minf(46.0, (h - 90.0 - 276.0 - 64.0) / (nmax + brows.size() - 1))
	var colW := w / 2.0 - 70
	var col := func(side: String, x: float) -> void:
		var L: Dictionary = VR_LAYOUT[side]
		c.fillStyle = "#e0c0ff"; c.font = "40px " + HEAD; c.fillText(L.title, x, 222)
		var rows: Array = L.rows
		var F := fitCol(c, rows, colW, 27, 26, 300.0)
		for i in rows.size():
			var y := 276 + i * step
			c.font = "bold %dpx %s" % [F[0], FONT]; c.fillStyle = "#fff"; c.fillText(rows[i][0], x, y)
			c.font = "%dpx %s" % [F[1], FONT]; c.fillStyle = "#d8c4f0"; c.fillText(rows[i][1], x + F[2], y)
	col.call("left", 50.0); col.call("right", w / 2.0 + 20)
	var by := 276 + nmax * step + 14
	c.fillStyle = "#e0c0ff"; c.font = "40px " + HEAD; c.fillText(B.title, 50, by)
	var bstep := step
	var FB := fitCol(c, brows, w - 100.0, 27, 26, 510.0)
	for i in brows.size():
		var y := by + 50 + i * bstep
		c.font = "bold %dpx %s" % [FB[0], FONT]; c.fillStyle = "#fff"; c.fillText(brows[i][0], 50, y)
		c.font = "%dpx %s" % [FB[1], FONT]; c.fillStyle = "#d8c4f0"; c.fillText(brows[i][1], 50 + FB[2], y)
	c.textAlign = "center"
	c.fillStyle = "#ffe080"; c.font = "bold 40px " + FONT
	c.fillText("Нажми правый курок, чтобы сыграть снова" if mode == "ending" else "Нажми правый курок, чтобы начать", w / 2.0, h - 52)

func _init(g) -> void:
	game = g
	cards = {
		"left": panel(700, 620, 0.19, func(c, w, h, _m, _e): drawCard(c, w, h, "left")),
		"right": panel(700, 670, 0.19, func(c, w, h, _m, _e): drawCard(c, w, h, "right")),
	}
	for s in ["left", "right"]: cards[s].mesh.visible = false
	board = panel(1600, 1100, 2.0, func(c, w, h, m, e): drawBoard(c, w, h, m, e))
	board.mesh.visible = false
	boardMode = "title"
	T3.add(g.scene, board.mesh)
	userToggle = null

func attach(side: String, grip: Node) -> void: T3.add(grip, cards[side].mesh)

func toggle() -> void:
	userToggle = not hintsVisible()
	if game.sfx and game.sfx.has_method("pop"): game.sfx.pop()

func hintsVisible() -> bool:
	if userToggle != null: return userToggle
	var g = game
	return g.state == "title" or g.state == "intro" or (g.state == "wave" and g.waveIdx == 0)

func showBoard(mode: String) -> void:
	if mode != boardMode or mode == "ending":
		boardMode = mode
		var extra := ""
		if mode == "ending":
			var st = game.stats
			var t := int(round(game.time - st.t0))
			extra = "Повержено: %d  ·  Время правления: %d:%02d  ·  Лучшая серия: %d" % [int(st.kills), t / 60, t % 60, int(st.bestCombo)]
		board.redraw.call(mode, extra)
	var cam: Node3D = game.camera
	var m: M3 = board.mesh
	var p := T3.world_pos(cam)
	var f := -T3.world_xf(cam).basis.z
	f.y = 0
	if f.length_squared() < 1e-4: f = Vector3(0, 0, -1)
	f = f.normalized()
	var pos := p + f * 2.3
	pos.y = maxf(1.0, p.y - 0.1)
	m.position = pos
	T3.look_at(m, Vector3(p.x, pos.y, p.z))
	m.visible = true

## Базис как three Matrix4.lookAt(eye, target, up): +Z = eye - target
static func lookBasis(eye: Vector3, target: Vector3, up := Vector3.UP) -> Basis:
	var z := eye - target
	if z.length_squared() < 1e-12: z = Vector3(0, 0, 1)
	z = z.normalized()
	var x := up.cross(z)
	if x.length_squared() < 1e-12:
		z.x += 0.0001; z = z.normalized(); x = up.cross(z)
	x = x.normalized()
	var y := z.cross(x)
	return Basis(x, y, z)

func update(_dt: float) -> void:
	var g = game
	if not g.vr:
		board.mesh.visible = false
		for s in cards: cards[s].mesh.visible = false
		return
	var boardOn: bool = g.state == "title" or g.state == "ending"
	if boardOn:
		if not board.mesh.visible or boardMode != g.state: showBoard(g.state)
	else: board.mesh.visible = false
	var vis := hintsVisible() and not boardOn
	var camPos := T3.world_pos(g.camera)
	for side in ["left", "right"]:
		var m: M3 = cards[side].mesh
		m.visible = vis and m.get_parent() != null
		if not m.visible: continue
		# карточка висит над контроллером, сбоку наружу, и всегда смотрит на игрока
		var grip: Node3D = m.get_parent()
		var gx := T3.world_xf(grip)
		var gp := gx.origin
		var right := gp - camPos; right.y = 0
		right = right.normalized().cross(Vector3.UP) # вправо от взгляда
		var base := gp + Vector3(0, 0.15, 0) + right * (-0.09 if side == "left" else 0.09)
		m.position = gx.affine_inverse() * base
		var q := lookBasis(camPos, base).get_rotation_quaternion()
		var gq := gx.basis.get_rotation_quaternion().inverse()
		m.quaternion = gq * q
