## Порт game.js: сценарий игры — мирное время в замке -> волны авантюристов -> Герой пророчества ->
## неизбежное поражение и финал. Плюс OpenXR (Meta Quest 3) и режим мыши/клавиатуры.
class_name Game
extends Node3D

const WAVES := [
	{"name": "Отряд новичков", "list": ["warrior", "warrior", "rat", "warrior", "warrior", "rat"]},
	{"name": "Укротители зверей", "list": ["warrior", "wolf", "archer", "wolf", "archer", "spider", "warrior"]},
	{"name": "Охотники за сокровищами", "list": ["warrior", "mage", "archer", "wasp", "warrior", "mage", "wasp", "archer", "warrior"]},
	{"name": "Некромант и его нежить", "list": ["skeleton", "skeleton", "mage", "skeleton", "skelarcher", "skeleton", "skelmage", "skelarcher", "skeleton", "spider"]},
	{"name": "Рыцари Ордена", "list": ["warrior", "warrior", "priest", "archer", "wolf", "mage", "warrior", "archer", "priest", "wolf"]},
	{"name": "Королевский авангард", "list": ["warrior", "priest", "mage", "warrior", "archer", "wasp", "warrior", "mage", "archer", "priest", "spider", "warrior", "warrior", "mage"]},
]
const WAVE_LINES := [
	["Повелитель", "Ещё одна партия глупцов... Подземелье голодно."],
	["Повелитель", "Звери чуют, кто здесь хозяин. Их хозяева — нет."],
	["Повелитель", "Сокровищ здесь нет. Только я."],
	["Повелитель", "Некромант привёл мне моих же мертвецов? Как трогательно."],
	["Повелитель", "Рыцари... Ваши доспехи звенят так громко, когда падают."],
	["Повелитель", "Королевская армия? Значит, король уже в отчаянии."],
]
const SEER := "Голос пророчества"

var scene: Node3D
const Warmup := preload("res://src/warmup.gd")
var camera: XRCamera3D
var dolly: XROrigin3D
var fx
var sfx
var world
var projectiles
var shots
var enemies: Array = []
var hero = null
var souls: Array = []
var timers: Array = []
var player
var gore
var destruct
var powers
var slowmo := 0.0
var hud
var vrControls
var snapAngle := PI / 6
var menu
var castle
var interact     # касаемые предметы (печати, карта, кровать)
var court        # день Владыки: фазы, приём, совет, ночь, осада
var wavesTotal := WAVES.size()
var gateT := INF
var gateWarned := false
var bossPos := Vector3.ZERO
var bossHead := Vector3.ZERO
var bossCenter := Vector3.ZERO
var time := 0.0
var timeScale := 1.0
var hitStop := 0.0
var shakeAmt := 0.0
var vr := false
var running := false
var state := "title"
var difficulty := 1.0
var allowEnemies := true
var stats := {"kills": 0, "dmg": 0.0, "t0": 0.0, "bestCombo": 0}
var combo := {"n": 0, "t": 0.0}
var xr := {"rayL": null, "rayR": null, "gripL": null, "gripR": null, "prev": {"left": {}, "right": {}}, "turnReady": true}
var pendingDash := false
var waveIdx := -1
var waveLabel := ""
var queue: Array = []
var spawnT := 0.0
var fightT := 0.0
var judgeT := 0.0
var pillar = null
var lightSword = null
var xr_interface: XRInterface = null
var ui: CanvasLayer
var screens := {}

func _ready() -> void:
	scene = Node3D.new(); scene.name = "Scene"
	add_child(scene)
	dolly = XROrigin3D.new(); dolly.name = "Dolly"; dolly.rotation_order = EULER_ORDER_XYZ
	scene.add_child(dolly)
	camera = XRCamera3D.new(); camera.name = "Camera"
	camera.fov = 72; camera.near = 0.03; camera.far = 80
	dolly.add_child(camera)
	camera.position = Vector3(0, 1.7, 0)
	camera.current = true
	Creatures.loadCreatures()
	fx = FX.new(scene, camera)
	sfx = Sfx.new(); sfx.name = "Sfx"; add_child(sfx)
	world = Arena.buildWorld(scene, fx)
	projectiles = Enemies.Projectiles.new(self)
	shots = Magic.PlayerShots.new(self)
	player = Player.new(self)
	gore = Gore.new(self)
	destruct = Destruct.new(self)
	for w in world.breakables:
		var B = destruct.add(w.mesh, w)
		B.onReset = w.get("onReset")
	for gdef in world.grids:
		var gd: Dictionary = gdef.duplicate(); gd["scene"] = scene
		destruct.addGrid(gd)
	powers = Powers.new(self)
	ui = CanvasLayer.new(); ui.name = "UI"; add_child(ui)
	hud = Hud.new(self, self)
	vrControls = VrControls.new(self)
	menu = VrMenu.new(self)
	castle = Castle.new(self)
	interact = Interact.new(self)
	court = Court.new(self)
	player.bindDesktop()
	_build_screens()
	setupXR()
	resetDolly()
	updateBoss()
	Warmup.run(self)

func resetDolly() -> void:
	dolly.position = Arena.START; dolly.rotation = Vector3.ZERO; player.yaw = 0.0; player.pitch = -0.12

# ================= OpenXR =================
func _mk_ctrl(tracker: String, pose: String, nm: String) -> XRController3D:
	var c := XRController3D.new(); c.name = nm
	c.tracker = tracker; c.pose = pose
	dolly.add_child(c)
	return c

func setupXR() -> void:
	xr.rayL = _mk_ctrl("left_hand", "aim", "RayL"); xr.rayR = _mk_ctrl("right_hand", "aim", "RayR")
	xr.gripL = _mk_ctrl("left_hand", "grip", "GripL"); xr.gripR = _mk_ctrl("right_hand", "grip", "GripR")
	vrControls.attach("left", xr.gripL); vrControls.attach("right", xr.gripR)
	xr_interface = XRServer.find_interface("OpenXR")
	if xr_interface and xr_interface.is_initialized():
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if xr_interface.has_signal("session_begun"): xr_interface.connect("session_begun", _session_start)
		if xr_interface.has_signal("session_stopping"): xr_interface.connect("session_stopping", _session_end)
		# частота кадров: Quest 3 умеет 90 Гц
		if xr_interface.has_method("get_available_display_refresh_rates"):
			var rates: Array = xr_interface.get_available_display_refresh_rates()
			if rates.has(90.0): xr_interface.set_display_refresh_rate(90.0)
		Engine.physics_ticks_per_second = 90
		_session_start()

func _session_start() -> void:
	if vr: return
	vr = true
	camera.position = Vector3.ZERO; camera.rotation = Vector3.ZERO
	player.attachHand("R", xr.gripR)
	player.attachHand("L", xr.gripL)
	player.deskR.visible = false; player.deskL.visible = false
	T3.add(xr.gripL, hud.wrist)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_screens()
	# в шлеме сначала показываем доску с раскладкой кнопок; игра стартует по правому курку
	if not running and state != "ending": state = "title"

func _session_end() -> void:
	if not vr: return
	vr = false
	camera.position = Vector3(0, 1.7, 0)
	player.attachDesktop()
	hud.banner.visible = false
	_show_screens()

func enterVR() -> void:
	sfx.init()

func exitVR() -> void:
	if xr_interface and xr_interface.is_initialized():
		get_viewport().use_xr = false
		xr_interface.uninitialize()
	_session_end()

func haptic(hand: String, intensity: float, ms: float) -> void:
	if not vr: return
	var c: XRController3D = xr.gripL if hand == "L" else xr.gripR
	if c: c.trigger_haptic_pulse("haptic", 0.0, clampf(intensity, 0, 1), ms / 1000.0, 0.0)

## Кнопки как в WebXR gamepad (xr-standard): 0 курок, 1 хват, 3 клик стика, 4 A/X, 5 B/Y
func _xr_buttons(c: XRController3D) -> Dictionary:
	return {
		0: c.is_button_pressed("trigger_click") or c.get_float("trigger") > 0.6,
		1: c.is_button_pressed("grip_click") or c.get_float("grip") > 0.6,
		3: c.is_button_pressed("primary_click"),
		4: c.is_button_pressed("ax_button"),
		5: c.is_button_pressed("by_button"),
	}

func readXR():
	if not vr: return null
	var out := {"move": Vector3.ZERO, "hands": {}}
	var P = player
	var menuClick := false; var menuToggle := false
	for h in ["left", "right"]:
		var c: XRController3D = xr.gripL if h == "left" else xr.gripR
		if c == null or not c.get_is_active(): continue
		var prev: Dictionary = xr.prev[h]
		var btn := _xr_buttons(c)
		var pressed := func(i): return bool(btn.get(i, false))
		var edge := func(i): return bool(btn.get(i, false)) and not bool(prev.get(i, false))
		var touched := func(i):
			match i:
				0: return c.is_button_pressed("trigger_touch") or btn[0]
				3: return c.is_button_pressed("primary_touch") or btn[3]
				4: return c.is_button_pressed("ax_touch") or btn[4]
				5: return c.is_button_pressed("by_touch") or btn[5]
				6: return c.is_button_pressed("thumbrest_touch")
			return false
		var stick: Vector2 = c.get_vector2("primary")
		var ax := [stick.x, -stick.y]   # в WebXR «вверх» — минус
		var k := "L" if h == "left" else "R"
		# пальцы и кнопки одной руки: курок — указательный, хват — средний, безымянный и мизинец
		var hd := {
			"trig": pressed.call(0), "touch": touched.call(0), "grip": pressed.call(1), "cycle": false, "guard": false, "rune": false,
			"raw": {"trig": c.get_float("trigger"), "grip": c.get_float("grip"), "thumb": touched.call(3) or touched.call(4) or touched.call(5) or touched.call(6)},
		}
		out.hands[k] = hd
		if menu.open:
			# меню: игра на паузе, руки ничего не делают; правый курок — выбор, клик левого стика — закрыть
			hd.trig = false; hd.grip = false
			if h == "right" and edge.call(0): menuClick = true
			if h == "left" and edge.call(3): menuToggle = true
		elif not running or state == "ending":
			if h == "left" and edge.call(3): menuToggle = true
			hd.trig = false; hd.grip = false
			if edge.call(0) and h == "right" and (state == "ending" or state == "title"): begin()
		else:
			hd.rune = pressed.call(4)   # A / X — короткое нажатие: сменить заклинание, удержание: рисовать руну
			hd.guard = pressed.call(5)  # B / Y — коротко толчок, удержание щит
			if h == "left":
				if Vector2(ax[0], ax[1]).length() > 0.15:
					var f: Vector3 = P.forwardFlat(); var r := Vector3(-f.z, 0, f.x)
					out.move += f * -ax[1] + r * ax[0]
				if edge.call(3): menuToggle = true
			else:
				if xr.turnReady and absf(ax[0]) > 0.7:
					snapTurn(-snapAngle if ax[0] > 0 else snapAngle); xr.turnReady = false
				if absf(ax[0]) < 0.3 and absf(ax[1]) < 0.3: xr.turnReady = true
				if xr.turnReady and ax[1] < -0.75 and absf(ax[0]) < 0.5: P.tryRoar(); xr.turnReady = false
				if xr.turnReady and ax[1] > 0.75 and absf(ax[0]) < 0.5: P.tryRage(); xr.turnReady = false
				if edge.call(3): pendingDash = true
		for i in btn: prev[i] = btn[i]
	if pendingDash:
		pendingDash = false
		if not menu.open: P.tryDash(out.move)
	if menuToggle: menu.toggle()
	else: menu.update(menuClick)
	return out

func snapTurn(a: float) -> void:
	var c := camera.global_position
	dolly.position = (dolly.position - c).rotated(Vector3.UP, a) + c
	dolly.rotation.y += a

# ================= Общие механики =================
func targets() -> Array:
	if hero: return enemies + [hero]
	return enemies

func later(t: float, fn: Callable) -> void: timers.append({"t": t, "fn": fn})
func shake(a: float) -> void:
	if not vr: shakeAmt = maxf(shakeAmt, a)
func parryTest(pos: Vector3) -> bool:
	for p in player.parryPts:
		if p.distance_to(pos) < 0.4: return true
	return false

func hitEnemy(e, dmg: float, dir: Vector3, force := 0.0, opts := {}) -> void:
	if e.dead: return
	var at: Vector3 = opts.get("at") if opts.get("at") != null else e.center()
	if e.get("isHero"):
		e.takeHit(dmg, dir)
		if not e.invuln and e.state != "guard": fx.impact(at, "purple", 0.7)
		return
	var killed = e.takeHit(dmg, dir, force, opts)
	stats.dmg += dmg
	var src = opts.get("src")
	fx.impact(at, "gold" if opts.get("crit") else ("white" if src == "melee" else "purple"), 1.0 if (opts.get("heavy") or opts.get("crit")) else 0.7)
	fx.particles.burst(at, 10 if src == "melee" else 5, 0xffffff if src == "melee" else Toon.PURPLE, 4, 0.1, 0.3, {"star": true})
	if not opts.get("quiet", false) or dmg >= 20:
		fx.text(at + Vector3(0, 0.35, 0), ("КРИТ! " if opts.get("crit") else "") + str(roundi(dmg)), {"color": "#ffe060" if opts.get("crit") else "#ffffff", "size": 0.3 if opts.get("crit") else 0.22, "life": 0.8})
	if src == "melee":
		sfx.hit(opts.get("heavy", false))
		hitStop = maxf(hitStop, 0.09 if (opts.get("crit") or killed) else 0.05)
		if opts.get("heavy") or opts.get("crit"): shake(0.12)
	goreHit(e, dmg, dir, opts, killed)
	if src == "melee" or src == "weaponThrow": player.bloody = 1

## Кровь и расчленение: часть тела выбирается по тому, где прошёл клинок
func goreHit(e, dmg: float, dir: Vector3, opts: Dictionary, killed) -> void:
	var G = gore
	if not G: return
	var at: Vector3 = opts.get("at") if opts.get("at") != null else e.center()
	var nd := Vector3(dir.x, maxf(0, dir.y), dir.z)
	if nd.length_squared() < 1e-6: nd = player.forwardFlat()
	nd = nd.normalized()
	var src = opts.get("src")
	var physical: bool = src == "melee" or src == "throw" or src == "weaponThrow" or src == "dash" or src == "slam"
	if physical: G.spray(at, nd + Vector3(0, 0.4, 0), 20 if killed else 10, 3.0 if killed else 2.4, 0.6, 0.04)
	var who = e.corpse if e.get("corpse") else e
	var cut = opts.get("cut")
	if cut:
		var key = G.pickPart(e.ch, e.severed, cut.a, cut.b, 0.45)
		var strong: bool = killed or opts.get("crit", false) or dmg >= 18
		if key == "head" or key == "torso":
			if not (killed or dmg >= 30 or (opts.get("crit") and dmg >= 22)):
				key = (("armL" if randf() < 0.5 else "armR") if strong else null)
		elif not strong: key = null
		if key and e.severed.has(key): key = null
		if not key and killed: key = G.pickPart(e.ch, e.severed, cut.a, cut.b, 0.9)
		if key:
			var piece = G.sever(who, key, nd * (2.5 + minf(3, dmg / 15)), {"power": 1})
			if piece and not e.dead: e.onSever(key)
			if piece and (key == "head" or key == "torso"):
				fx.text(at + Vector3(0, 0.5, 0), "ОБЕЗГЛАВЛЕН!" if key == "head" else "ПОПОЛАМ!", {"color": "#ff5070", "stroke": "#300010", "size": 0.34, "life": 1.1})
				slowmo = maxf(slowmo, 0.35 if vr else 0.55)
				panic(at)
	elif killed and (opts.get("blunt") or (src == "slam" and randf() < 0.5)):
		G.explode(who, nd, 1)
		slowmo = maxf(slowmo, 0.25 if vr else 0.4)
		panic(at)

## соседи в ужасе: короткое оцепенение
func panic(at: Vector3) -> void:
	for o in enemies:
		if o.dead or o.get("held") or o.center().distance_to(at) > 4: continue
		o.stun = maxf(o.stun, 0.9)
		if randf() < 0.3:
			fx.text(o.headPos(), T3.pick(["Ч-что это?!", "Он чудовище!", "Бегите!", "Кья-а-а!"]), {"bubble": true, "size": 0.24, "life": 1, "follow": o.root, "off": 1.2})

func onKill(_e = null) -> void:
	stats.kills += 1
	castle.note("kills")
	if _e != null: court.onKill(_e)
	combo.n = combo.n + 1 if combo.t > 0 else 1
	combo.t = 2.5
	stats.bestCombo = maxi(stats.bestCombo, combo.n)
	if combo.n >= 3:
		fx.text(bossHead + player.forwardFlat() * 2.2 + Vector3(0.6, 0.2, 0), "%d ПОДРЯД!" % combo.n, {"color": "#ff90ff", "size": 0.28, "life": 1.0})

## Чемпион недели повержен (Hero.takeHit с mortal)
func championDown() -> void:
	court.championDown()

func spawnSoul(pos: Vector3) -> void:
	var m := M3.new(Geo.sphere(0.08, 8, 6), BasicMat.new({"color": 0xe0b0ff}))
	m.noRaycast = true
	m.position = pos
	scene.add_child(m)
	souls.append({"m": m, "v": Vector3((randf() - 0.5) * 2, 3, (randf() - 0.5) * 2), "t": 0.0})

func damageBoss(amount: float, src = null, kind = null) -> void:
	var P = player
	if state == "ending" or state == "finale" or P.hp <= 0: return
	if P.shieldBlock(src, kind, amount): return
	var hp: float = P.hp - amount
	if state == "heroFight": hp = maxf(P.maxHp * 0.3, hp)
	if state == "judgement": hp = maxf(P.maxHp * 0.08, hp)
	P.hp = hp
	fx.screenFlash(0xff2040, 0.18, 4)
	sfx.hurt()
	haptic("L", 0.5, 60); haptic("R", 0.5, 60)
	shake(0.1)
	if P.hp <= 0 and (state == "wave" or state == "champion"): fallen()

func updateBoss() -> void:
	bossHead = camera.global_position if camera.is_inside_tree() else T3.world_pos(camera)
	bossPos = Vector3(bossHead.x, 0, bossHead.z)
	bossCenter = Vector3(bossHead.x, maxf(0.6, bossHead.y - 0.6), bossHead.z)

# ================= Сценарий =================
func begin() -> void:
	sfx.init()
	clearAll()
	destruct.reset()
	var P = player
	P.hp = P.maxHp; P.mana = P.maxMana; P.broken = false; P.disabled = false; P.rageT = 0
	for k in P.cd: P.cd[k] = 0
	P.resetLoadout()
	resetDolly()
	if vr: dolly.position = Arena.START
	fx.fadeTarget = 0; fx.fade = 0
	timeScale = 1
	stats = {"kills": 0, "dmg": 0.0, "t0": time, "bestCombo": 0}
	running = true
	world.setMood("dark")
	hud.clearSubs()
	_show_screens()
	if not vr: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	sfx.startMusic("dark")
	gore.spawnProps()
	castle.clearTemper()
	castle.reset()
	waveIdx = -1
	court.begin()

## мирное время в замке: ворота закрыты, двери в комнаты открыты
func gateDelay() -> float:
	var v = menu.settings.get("gate", 60)
	if v == null: v = 60
	return float(v) if float(v) > 0 else INF

func toHome(first := false) -> void:
	state = "home"
	world.openGate(false)
	gateT = gateDelay()
	gateWarned = false
	if not first:
		castle.clearTemper()
		var last := waveIdx >= WAVES.size() - 1
		hud.title("Передышка", "За воротами — Герой пророчества. Ворота откроешь сам, когда будешь готов" if last else "Двери замка открыты. Ворота откроются по рычагу или сами", 4)

func openGates() -> void:
	if state != "home" or not running: return
	if castle.room: return
	if court.active: court.lever(); return
	gateT = 0
	nextWave()

func clearAll() -> void:
	for e in enemies: e.dispose()
	enemies.clear()
	if hero: hero.dispose(); hero = null
	for s in souls:
		if is_instance_valid(s.m): s.m.queue_free()
	souls.clear()
	projectiles.clear(); shots.clear()
	timers.clear()
	powers.reset(); gore.clear(); slowmo = 0
	if pillar: pillar.queue_free(); pillar = null
	if lightSword: lightSword.queue_free(); lightSword = null

func nextWave() -> void:
	waveIdx += 1
	if waveIdx >= WAVES.size(): heroIntro(); return
	var w: Dictionary = WAVES[waveIdx]
	state = "wave"
	waveLabel = "Волна %d/%d: %s" % [waveIdx + 1, WAVES.size(), w.name]
	hud.title("Волна %d" % (waveIdx + 1), w.name, 3)
	var ln: Array = WAVE_LINES[waveIdx] if waveIdx > 0 else WAVE_LINES[0]
	hud.say(ln[0], ln[1], 3.5)
	world.openGate(true)
	queue = (w.list as Array).duplicate()
	spawnT = 1.5
	difficulty = 1 + waveIdx * 0.08

func spawnEnemy(type: String) -> void:
	var pos := Vector3((randf() - 0.5) * 3.5, 0, Arena.GATE_Z - 0.6 + randf() * 0.6)
	var e = Enemies.Enemy.new(self, type, pos, 1 + waveIdx * 0.12)
	enemies.append(e)
	fx.particles.burst(e.center(), 10, 0xffffff, 1.5, 0.12, 0.4)

func fallen() -> void:
	castle.note("falls")
	if court.active: court.onFallen(); return
	state = "fallen"
	player.disabled = true
	hud.title("Подземелье пало раньше срока", "Пророчество не терпит спешки. Попробуй волну снова.", 4)
	fx.fadeTarget = 0.7
	later(4.5, func():
		for e in enemies: e.dispose()
		enemies.clear(); projectiles.clear()
		powers.reset()
		var P = player
		P.hp = P.maxHp; P.mana = P.maxMana; P.disabled = false
		fx.fadeTarget = 0; waveIdx -= 1; toHome())

func waveCleared() -> void:
	if court.active:
		castle.note("waves"); court.fightOver(); return
	state = "between"
	world.openGate(false)
	var P = player
	P.hp = minf(P.maxHp, P.hp + P.maxHp * 0.2)
	hud.title("Волна отбита!", "Повержено: %d" % stats.kills, 3)
	castle.note("waves")
	later(3.5, func(): if state == "between": toHome())

func heroIntro() -> void:
	state = "heroIntro"
	waveLabel = "Герой пророчества"
	sfx.stopMusic()
	world.setMood("hero")
	world.openGate(true)
	hud.title("???", "Земля дрожит...", 3)
	hud.say(SEER, "Пала сотня храбрецов... нет — %d душ. Пророчество исполняется." % stats.kills, 4)
	# столп света
	var p := M3.new(Geo.cylinder(1.2, 1.2, 30, 24, 1, true), BasicMat.new({"color": 0xffe890, "transparent": true, "opacity": 0.0, "additive": true, "side": T3.DOUBLE, "depthWrite": false}))
	p.noRaycast = true
	p.position = Vector3(0, 15, Arena.GATE_Z + 3.5)
	scene.add_child(p); pillar = p
	sfx.holy()
	later(2.5, func():
		hero = Enemies.Hero.new(self, Vector3(0, 0, Arena.GATE_Z + 3.5))
		fx.particles.burst(hero.center(), 80, 0xffe070, 5, 0.25, 1.2, {"star": true})
		fx.screenFlash(0xfff0c0, 0.6, 1.5)
		sfx.holy()
		hud.title("ГЕРОЙ ПРОРОЧЕСТВА", "Финальная битва", 4)
		hud.say("Герой пророчества", "Повелитель подземелья! Я пришёл, как и было предсказано.", 3.6)
		hud.say("Повелитель", "Ещё один «избранный»... Твои друзья лежат у моих ног.", 3.6)
		hud.say("Герой пророчества", "Ради каждого из них — я положу этому конец!", 3.4))
	later(13.5, _startFight)

func _startFight() -> void:
	if not hero: later(0.2, _startFight); return
	state = "heroFight"
	fightT = 0
	hero.invuln = false
	hero.setState("approach")
	sfx.startMusic("hero")

func awaken() -> void:
	state = "awaken"
	var h = hero
	h.invuln = true; h.setState("kneel")
	projectiles.clear()
	sfx.stopMusic()
	hud.clearSubs()
	hud.say("Герой пророчества", "Кх... Он... слишком силён...", 3)
	hud.say("Повелитель", "Пророчество — сказка для детей. Склонись.", 3.2)
	hud.say("Голоса павших", "...Не сдавайся! Мы с тобой!", 3)
	hud.say("Герой пророчества", "Я слышу их... Все, кто верил в меня — дайте мне силу!", 3.6)
	# души павших авантюристов летят к герою
	var n := mini(60, 12 + stats.kills * 2)
	for i in n:
		later(3 + randf() * 6, _soulToHero)
	later(12.5, func():
		h.phase = 2; h.setState("awaken"); h.hp = h.maxHp
		fx.screenFlash(0xfff4c0, 0.9, 1.2)
		fx.particles.burst(h.center(), 120, 0xffe070, 7, 0.3, 1.2, {"star": true})
		fx.ring(h.root.position, 0xffe070, 8, 1.0)
		sfx.holy(); sfx.boom()
		hud.title("ПРОБУЖДЕНИЕ", "Сила пророчества", 3)
		hud.say("Герой пророчества", "Это конец, Повелитель. Свет — со мной!", 3))
	later(15.5, func():
		state = "judgement"
		judgeT = 0
		h.setState("approach")
		sfx.startMusic("hero"))

func _soulToHero() -> void:
	if not hero: return
	var a := randf() * PI * 2; var r := 4 + randf() * 7
	var p := Vector3(cos(a) * r, 0.2, sin(a) * r)
	var m := M3.new(Geo.sphere(0.07, 8, 6), BasicMat.new({"color": 0xfff0a0}))
	m.noRaycast = true
	m.position = p
	fx.add(m, 1.6, func(_it, k):
		var target: Vector3 = hero.center() if hero else p
		var np := p.lerp(target, k * k)
		np.y = p.y + sin(k * PI) * 2.5 + (target.y - p.y) * k
		m.position = np
		fx.particles.spawn(m.position, Vector3.ZERO, 0xffe080, 0.18, 0.4, {"star": true}))

func finale() -> void:
	if state == "finale": return
	state = "finale"
	var h = hero; var P = player
	P.breakWeapon()
	P.disabled = true
	hud.clearSubs()
	hud.say("Герой пророчества", "Клинок пророчества — пронзи тьму!", 3)
	h.setState("final")
	sfx.stopMusic()
	# гигантский меч света
	var sw := G3.new()
	var blade := M3.new(Geo.box(1.2, 9, 0.2), BasicMat.new({"color": 0xfff6d0}))
	var glow := M3.new(Geo.box(1.8, 9.6, 0.6), BasicMat.new({"color": 0xffd860, "transparent": true, "opacity": 0.4, "additive": true, "depthWrite": false}))
	var guard := M3.new(Geo.box(4, 0.6, 0.6), BasicMat.new({"color": 0xffe070}))
	guard.position.y = 4.8
	sw.add_child(blade); sw.add_child(glow); sw.add_child(guard)
	T3.traverse(sw, func(o): if o is M3: o.noRaycast = true)
	var fwd: Vector3 = P.forwardFlat()
	var target: Vector3 = bossPos + fwd * 1.2
	sw.position = Vector3(target.x, 25, target.z)
	scene.add_child(sw); lightSword = sw
	sfx.holy()
	later(1.5, func(): timeScale = 0.3; hud.title("", "", 0.01))
	fx.add(G3.new(), 3.2, func(it, k):
		sw.position.y = 25 - 20.5 * minf(1, k * k * 1.3)
		for i in 3:
			fx.particles.spawn(sw.position + Vector3((randf() - 0.5) * 1.5, -4.5, randf() - 0.5), Vector3(0, 3, 0), 0xffe080, 0.3, 0.5, {"star": true})
		if k >= 0.86 and not it.get("hit", false):
			it["hit"] = true
			fx.screenFlash(0xffffff, 1.0, 0.5)
			fx.ring(bossPos, 0xffe070, 10, 1.5)
			sfx.boom(); sfx.holy(); sfx.shatter()
			player.hp = 0
			timeScale = 0.15)
	later(3.0, func():
		timeScale = 1
		fx.fadeTarget = 1
		hud.say("Повелитель", "Так вот каково это... быть финальным боссом...", 3.6)
		hud.say("Герой пророчества", "Прощай, Повелитель. Подземелье свободно.", 3.6))
	later(10.5, ending)

func ending() -> void:
	state = "ending"
	running = false
	var t := roundi(time - stats.t0)
	var mm := t / 60; var ss := "%02d" % (t % 60)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_endstats([[str(stats.kills), "авантюристов повержено"], ["%d:%s" % [mm, ss], "время правления"], [str(stats.bestCombo), "лучшая серия"]])
	_show_screens()
	hud.title("КОНЕЦ", "Пророчество исполнилось. Нажми курок, чтобы сыграть снова", 9999)
	fx.fadeTarget = 0.85

# ================= Кадр =================
func _process(delta: float) -> void:
	frame(minf(0.05, delta))

func _input(event: InputEvent) -> void:
	if vr: return
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if not running: return
	player.on_input(event)

func frame(rdt: float) -> void:
	hitStop -= rdt
	slowmo -= rdt
	var xrIn = readXR() if vr else null
	if not vr and menu.open: menu.close()
	var paused: bool = menu.open
	var dt := 0.0 if paused else rdt * timeScale * (0.08 if hitStop > 0 else 1.0) * (0.3 if slowmo > 0 else 1.0)
	if not paused: time += rdt
	updateBoss()
	if running and not paused: player.update(rdt, xrIn)
	else: player.updateBody(rdt)
	updateBoss()
	powers.update(dt, rdt)
	gore.update(dt)
	destruct.update(dt)
	world.update(dt, time)

	# таймеры сценария
	for i in range(timers.size() - 1, -1, -1):
		if i >= timers.size(): continue
		var tm: Dictionary = timers[i]
		tm.t -= dt
		if tm.t <= 0:
			timers.remove_at(i)
			(tm.fn as Callable).call()

	# мирное время: таймер ворот
	if (state == "home" or state == "court") and running and not paused and court.active:
		var P = player
		P.hp = minf(P.maxHp, P.hp + rdt * 8)
		waveLabel = court.label()
	elif state == "home" and running and not paused:
		var P = player
		P.hp = minf(P.maxHp, P.hp + rdt * 8)
		if gateT != INF: gateT -= rdt
		var last := waveIdx >= WAVES.size() - 1
		if last and gateT != INF: gateT = maxf(gateT, 1) # героя пророчества впускаем только рычагом
		if gateT <= 0:
			if castle.room:
				if not gateWarned:
					gateWarned = true; hud.say("Скелет-дворецкий", "Сир, герои у ворот! Вернитесь в тронный зал.", 4)
			elif castle.since > 1.5 and not castle.fading: openGates()
		var t := maxi(0, ceili(gateT)) if gateT != INF else 0
		waveLabel = "Покой · ворота по рычагу" if (gateT == INF or last) else "Покой · ворота через %d:%02d" % [t / 60, t % 60]
	castle.update(dt, rdt)
	interact.update(rdt)
	court.update(dt, rdt)

	# спавн волн
	if state == "wave":
		spawnT -= dt
		var alive := 0
		for e in enemies:
			if not e.dead: alive += 1
		if queue.size() and spawnT <= 0 and alive < 9:
			spawnEnemy(queue.pop_front()); spawnT = 0.9
		if queue.is_empty() and alive == 0 and enemies.all(func(e): return e.gone):
			waveCleared()
	for e in enemies.duplicate(): e.update(dt)
	for i in range(enemies.size() - 1, -1, -1):
		if enemies[i].gone and enemies[i].deadT > 1.2: enemies.remove_at(i)
	if hero: hero.update(dt)
	projectiles.update(dt)
	shots.update(dt)
	combo.t -= dt

	# души поверженных летят к Повелителю
	for i in range(souls.size() - 1, -1, -1):
		var s: Dictionary = souls[i]
		s.t += dt
		var m: M3 = s.m
		var to: Vector3 = bossCenter - m.position
		var d := to.length()
		s.v = (s.v as Vector3).lerp(to.normalized() * 9, minf(1, dt * (1 + s.t * 3)))
		m.position += s.v * dt
		if randf() < 0.6: fx.particles.spawn(m.position, Vector3.ZERO, Toon.PURPLE, 0.15, 0.35, {"star": true})
		if d < 0.5 or s.t > 4:
			m.queue_free(); souls.remove_at(i)
			var P = player
			if running and P.hp > 0:
				P.mana = minf(P.maxMana, P.mana + 10); P.hp = minf(P.maxHp, P.hp + 6)

	# логика финальной битвы
	if state == "heroFight":
		fightT += dt
		var h = hero; var P = player
		if h.hp <= h.maxHp * 0.5 or fightT > 55 or P.hp <= P.maxHp * 0.3 + 1: awaken()
	if state == "judgement":
		judgeT += dt
		var P = player
		if judgeT > 7 and not P.broken: P.breakWeapon()
		if P.hp <= P.maxHp * 0.08 + 1 or judgeT > 14: finale()
	if pillar:
		var m: BasicMat = pillar.material
		var target := 0.5 if state == "heroIntro" else 0.0
		m.opacity += (target - m.opacity) * minf(1, dt * 2)
		pillar.rotation.y += dt
		if m.opacity < 0.01 and state != "heroIntro": pillar.queue_free(); pillar = null
	# финал: камера падает (только без VR)
	if state == "finale" and not vr and player.hp <= 0:
		player.pitch = minf(0.9, player.pitch + rdt * 0.4)
		camera.position.y = maxf(0.6, camera.position.y - rdt * 0.5)
		_finale_roll = minf(0.6, _finale_roll + rdt * 0.3)
		camera.basis = Basis.from_euler(Vector3(player.pitch, player.yaw, _finale_roll), EULER_ORDER_YXZ)
	elif not vr and state != "finale" and state != "ending":
		camera.position.y = 1.7; _finale_roll = 0.0

	fx.update(dt)
	hud.update(rdt)
	vrControls.update(rdt)

	# тряска камеры (только мышь/клавиатура)
	if not vr and shakeAmt > 0:
		shakeAmt = maxf(0, shakeAmt - rdt * 1.5)
		camera.position.x = (randf() - 0.5) * shakeAmt * 0.15; camera.position.z = (randf() - 0.5) * shakeAmt * 0.15
	elif not vr:
		camera.position.x = 0; camera.position.z = 0

var _finale_roll := 0.0

# ================= Экраны начала и конца (режим без шлема) =================
const _C_P := Color("#b060ff")
const _C_P2 := Color("#d9b0ff")

func _font(russo: bool, weight := 400) -> Font:
	if russo: return load("res://assets/fonts/RussoOne.ttf")
	var f := FontVariation.new(); f.base_font = load("res://assets/fonts/Rubik.ttf")
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return f

func _lbl(t: String, size: int, col: Color, russo := false, weight := 400) -> Label:
	var l := Label.new(); l.text = t
	l.add_theme_font_override("font", _font(russo, weight)); l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _btn(t: String, ghost: bool, cb: Callable) -> Button:
	var b := Button.new(); b.text = t
	b.add_theme_font_override("font", _font(false, 600)); b.add_theme_font_size_override("font_size", 17)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0) if ghost else Color("#8a30e0")
	sb.border_color = _C_P; sb.set_border_width_all(2); sb.set_corner_radius_all(12)
	sb.content_margin_left = 22; sb.content_margin_right = 22; sb.content_margin_top = 12; sb.content_margin_bottom = 12
	var sh := sb.duplicate(); sh.bg_color = Color("#a050ff") if not ghost else Color(0.6, 0.3, 1, 0.2)
	b.add_theme_stylebox_override("normal", sb); b.add_theme_stylebox_override("hover", sh); b.add_theme_stylebox_override("pressed", sh)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color.WHITE)
	b.pressed.connect(cb)
	return b

func _screen(nm: String) -> Dictionary:
	var root := Control.new(); root.name = nm
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new(); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.color = Color(0.04, 0.016, 0.08, 0.9)
	root.add_child(bg)
	var center := CenterContainer.new(); center.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(center)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.08, 0.035, 0.14, 0.92); sb.border_color = Color("#6a3aa8")
	sb.set_border_width_all(1); sb.set_corner_radius_all(22)
	sb.content_margin_left = 32; sb.content_margin_right = 32; sb.content_margin_top = 28; sb.content_margin_bottom = 28
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)
	ui.add_child(root)
	return {"root": root, "card": card}

func _ctl_table(title: String, rows: Array) -> VBoxContainer:
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 3)
	v.add_child(_lbl(title, 18, Color.WHITE, true))
	var g := GridContainer.new(); g.columns = 2
	g.add_theme_constant_override("h_separation", 12); g.add_theme_constant_override("v_separation", 3)
	for r in rows:
		var a := _lbl(r[0], 13, _C_P2, false, 600); a.autowrap_mode = TextServer.AUTOWRAP_OFF
		var b := _lbl(r[1], 13, Color(0.88, 0.84, 0.95)); b.custom_minimum_size.x = 300
		g.add_child(a); g.add_child(b)
	v.add_child(g)
	return v

func _build_screens() -> void:
	var st := _screen("Start")
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 32); st.card.add_child(hb)
	var left := VBoxContainer.new(); left.custom_minimum_size.x = 360; left.add_theme_constant_override("separation", 14); hb.add_child(left)
	var h1 := _lbl("Финальный\nбосс", 54, Color.WHITE, true); h1.autowrap_mode = TextServer.AUTOWRAP_OFF
	h1.add_theme_color_override("font_shadow_color", Color("#3a0870")); h1.add_theme_constant_override("shadow_offset_x", 3); h1.add_theme_constant_override("shadow_offset_y", 3)
	left.add_child(h1)
	left.add_child(_lbl("Ты — Повелитель подземелья. Громи авантюристов гигантским оружием и фиолетовой магией, пока не придёт Герой пророчества.", 16, Color(0.9, 0.86, 0.97)))
	left.add_child(_btn("Играть мышью и клавиатурой", false, begin))
	left.add_child(_lbl("VR-режим включается, когда игра запущена в шлеме Meta Quest (APK). Здесь можно играть мышью и клавиатурой.", 13, Color(0.72, 0.64, 0.85)))
	var right := VBoxContainer.new(); right.add_theme_constant_override("separation", 16); hb.add_child(right)
	right.add_child(_ctl_table("Мышь и клавиатура", [
		["WASD, мышь", "ходить и смотреть"],
		["1–5, X", "достать меч, секиру, молот, кинжалы, копьё / убрать за спину"],
		["ЛКМ / ПКМ", "удар оружием или заряд магии правой / левой рукой, отпустить — выстрел"],
		["ЛКМ + ПКМ", "мощная магия двумя руками (смотри вверх, вниз или вперёд)"],
		["Q / колесо", "заклинание правой / левой руки"],
		["C (держать)", "магия пальца левой руки"],
		["G (держать)", "схватить / телекинез (притягивает), отпустить — бросок; у чужого оружия — подобрать"],
		["H (держать)", "рисовать руну мышью, отпусти — руна летит"],
		["E (держать), V, Z", "щит, толчок, хлопок"],
		["Пробел, T", "приём оружия, метнуть оружие"],
		["Shift, F, R, B", "рывок, рык, ярость, кровь вкл/выкл"],
		["O / Enter", "открыть ворота (дёрнуть рычаг у трона)"],
		["Подойти к двери", "войти в комнату замка: покои, казна, кузница, кухня, подвал, зал трофеев"],
		["Esc", "освободить мышь"],
	]))
	screens.start = st.root
	var en := _screen("End")
	var v := VBoxContainer.new(); v.custom_minimum_size.x = 560; v.add_theme_constant_override("separation", 16); en.card.add_child(v)
	var e1 := _lbl("Конец", 58, Color.WHITE, true); e1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(e1)
	var e2 := _lbl("Пророчество исполнилось. Герой победил Повелителя подземелья.", 16, Color(0.9, 0.86, 0.97)); e2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(e2)
	var stats_box := HBoxContainer.new(); stats_box.add_theme_constant_override("separation", 12); stats_box.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(stats_box); screens.endstats = stats_box
	var bc := CenterContainer.new(); bc.add_child(_btn("Сыграть снова", false, begin)); v.add_child(bc)
	screens.end = en.root
	_show_screens()

func _set_endstats(items: Array) -> void:
	var box: HBoxContainer = screens.endstats
	for c in box.get_children(): c.queue_free()
	for it in items:
		var p := PanelContainer.new()
		var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.12, 0.05, 0.2, 0.8); sb.border_color = Color("#6a3aa8"); sb.set_border_width_all(1); sb.set_corner_radius_all(14)
		sb.content_margin_left = 14; sb.content_margin_right = 14; sb.content_margin_top = 10; sb.content_margin_bottom = 10
		p.add_theme_stylebox_override("panel", sb); p.custom_minimum_size.x = 170
		var vb := VBoxContainer.new(); p.add_child(vb)
		var b := _lbl(it[0], 34, Color.WHITE, true); b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; vb.add_child(b)
		var s := _lbl(it[1], 13, _C_P2); s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; vb.add_child(s)
		box.add_child(p)

func _show_screens() -> void:
	if screens.is_empty(): return
	screens.start.visible = not vr and not running and state != "ending"
	screens.end.visible = not vr and state == "ending"
