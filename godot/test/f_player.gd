extends SceneTree
## Дымовой тест Player: фальшивый game, десктоп и VR-кадры, оружие, бросок, заряд, мощная магия, щит, руна.
## G --headless --path . -s test/f_player.gd

class FakeParticles:
	var n := 0
	func spawn(_p, _v, _c, _s = 0.1, _l = 0.6, _o = {}): n += 1
	func burst(_p, k, _c, _sp = 3, _s = 0.12, _l = 0.6, _o = {}): n += k

class FakeFx:
	var particles := FakeParticles.new()
	var texts := []
	func text(_p, s, _o = {}): texts.append(s)
	func ring(_p, _c = 0, _r = 3, _l = 0.5, _y = 0.05): pass
	func impact(_p, _k = "white", _s = 0.6): pass
	func bolt(_pts, _c = 0, _w = 0.05, _l = 0.25): pass
	func screenFlash(_c = 0, _a = 0.6, _d = 3): pass

class FakeSfx:
	func clang(): pass
	func whoosh(): pass
	func swing(_h = false): pass
	func roar(): pass
	func magic(): pass
	func shatter(): pass
	func force(): pass
	func thud(_a = 1): pass
	func hit(_h = false): pass
	func boom(_b = false): pass
	func tone(_f, _d = 0.2, _v = 0.3, _t = "sine", _s = 1, _dl = 0): pass
	func loop(_n, _v = 0.4, _r = 1): return {"stop": func(): pass, "set": func(_a, _b): pass}
	func pop(): pass

class FakeHud:
	var toasts := []
	func toast(s): toasts.append(s)

class FakePowers:
	var hands := {"R": {"tk": false, "obj": null}, "L": {"tk": false, "obj": null}}
	func holding(h): return hands[h].obj != null
	func grab(_h, _o = {}): return null
	func release(h): hands[h].obj = null
	func heroCheck(_h): pass
	func push(_h = "L"): pass

class FakeEnemy:
	var dead := false
	var held := false
	var radius := 0.3
	var height := 1.3
	var hitCd := {}
	var root := Node3D.new()
	var hits := 0
	func center(): return root.position + Vector3(0, 0.65, 0)

class FakeGame:
	extends Node3D
	var scene := Node3D.new()
	var dolly := Node3D.new()
	var camera := Camera3D.new()
	var fx := FakeFx.new()
	var sfx := FakeSfx.new()
	var hud := FakeHud.new()
	var powers := FakePowers.new()
	var player
	var vr := false
	var running := true
	var time := 0.0
	var hero = null
	var castle = null
	var gore = null
	var destruct = null
	var world := {"pillars": []}
	var xr := {}
	var bossHead := Vector3.ZERO
	var bossPos := Vector3.ZERO
	var bossCenter := Vector3.ZERO
	var enemies := []
	var hitLog := []
	func _init():
		add_child(scene); scene.add_child(dolly); dolly.add_child(camera); camera.position = Vector3(0, 1.7, 0)
	func targets(): return enemies
	func hitEnemy(e, dmg, _dir, _f, opts = {}): hitLog.append([opts.get("src"), dmg]); e.hits += 1
	func haptic(_h, _i, _ms): pass
	func shake(_a): pass
	func later(_t, fn): fn.call()
	func frame(dt, xrIn = null):
		time += dt
		bossHead = T3.world_pos(camera); bossPos = Vector3(bossHead.x, 0, bossHead.z); bossCenter = Vector3(bossHead.x, maxf(0.6, bossHead.y - 0.6), bossHead.z)
		player.update(dt, xrIn)

func _key(g, code: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = code; e.pressed = down
	g.player.on_input(e)

func _mouse(g, b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down
	g.player.on_input(e)

func _run(g, n: int, xrIn = null) -> void:
	for i in n: g.frame(1.0 / 60.0, xrIn)

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var g := FakeGame.new()
	root.add_child(g)
	g.dolly.position = Vector3(0, 0, 6)
	var P := Player.new(g)
	g.player = P
	var ok := true
	_run(g, 10)
	print("SLOTS ", P.slots.size(), " LOOSE ", P.loose.size(), " body at ", P.body.position)
	# меч в правую руку
	_key(g, KEY_1, true); _key(g, KEY_1, false)
	_run(g, 30)
	print("R slot: ", P.H.R.slot.def.id if P.H.R.slot else null, " toasts ", g.hud.toasts)
	ok = ok and P.H.R.slot != null
	# враг перед игроком, удар мышью
	var e := FakeEnemy.new(); g.add_child(e.root)
	e.root.position = g.camera.global_position + Vector3(0, -1.7, -1.2)
	g.enemies.append(e)
	_mouse(g, MOUSE_BUTTON_LEFT, true); _run(g, 40); _mouse(g, MOUSE_BUTTON_LEFT, false); _run(g, 10)
	print("melee hits ", g.hitLog)
	# бросок оружия T
	_key(g, KEY_T, true); _key(g, KEY_T, false)
	print("flying after T: ", P.flying.size(), " mode ", P.flying[0].mode if P.flying.size() else "")
	_run(g, 400)
	print("flying after wait: ", P.flying.size(), " sword on body ", P.slots[0].mesh.get_parent() == P.body, " texts ", g.fx.texts)
	# кинжалы в обе руки, убрать X
	_key(g, KEY_4, true); _key(g, KEY_4, false); _run(g, 5)
	print("daggers R ", P.H.R.slot != null, " L ", P.H.L.slot != null)
	_key(g, KEY_X, true); _key(g, KEY_X, false); _run(g, 30)
	print("after X R ", P.H.R.slot, " flying ", P.flying.size())
	# заряд правой рукой
	var m0 := P.mana
	_mouse(g, MOUSE_BUTTON_LEFT, true); _run(g, 50)
	print("charging ", P.H.R.charge != null)
	_mouse(g, MOUSE_BUTTON_LEFT, false); _run(g, 2)
	print("fired, mana ", m0, " -> ", P.mana, " charge ", P.H.R.charge)
	# мощная магия: обе кнопки
	P.mana = P.maxMana
	_mouse(g, MOUSE_BUTTON_LEFT, true); _mouse(g, MOUSE_BUTTON_RIGHT, true); _run(g, 100)
	print("merge ", P.merge != null)
	_mouse(g, MOUSE_BUTTON_LEFT, false); _mouse(g, MOUSE_BUTTON_RIGHT, false); _run(g, 2)
	print("merge after release ", P.merge, " cd.big ", P.cd.big)
	# щит E
	_key(g, KEY_E, true); _run(g, 5); print("shield L ", P.H.L.shieldOn); _key(g, KEY_E, false); _run(g, 2)
	# руна H
	_key(g, KEY_H, true); _run(g, 30); print("rune drawing ", P.H.L.rune.drawing if P.H.L.rune else null); _key(g, KEY_H, false); _run(g, 2)
	# рёв, ярость, рывок, хлопок
	_key(g, KEY_F, true); _key(g, KEY_F, false); _key(g, KEY_R, true); _key(g, KEY_R, false)
	_key(g, KEY_W, true); _key(g, KEY_SHIFT, true); _key(g, KEY_SHIFT, false); _run(g, 20); _key(g, KEY_W, false)
	_key(g, KEY_Z, true); _key(g, KEY_Z, false); _run(g, 5)
	print("cd ", P.cd, " rage ", P.rageT, " dolly ", g.dolly.position)
	# мышь: поворот
	var mm := InputEventMouseMotion.new(); mm.screen_relative = Vector2(100, 20); P.mouse.l = true; P.on_input(mm); P.mouse.l = false
	_run(g, 2); print("yaw ", P.yaw, " pitch ", P.pitch)
	# сломать оружие
	_key(g, KEY_2, true); _key(g, KEY_2, false); _run(g, 5)
	P.breakWeapon(); _run(g, 5); print("broken ", P.broken, " R ", P.H.R.slot)
	P.resetLoadout(); _run(g, 5)
	# VR
	g.vr = true
	var gR := Node3D.new(); var gL := Node3D.new(); g.dolly.add_child(gR); g.dolly.add_child(gL)
	g.xr = {"rayR": gR, "rayL": gL, "gripR": gR, "gripL": gL}
	P.attachHand("R", gR); P.attachHand("L", gL)
	g.camera.position = Vector3(0, 1.7, 0); g.camera.basis = Basis()
	gR.position = Vector3(0.3, 1.2, -0.3); gL.position = Vector3(-0.3, 1.2, -0.3)
	var hand := func(trig, grip): return {"trig": trig, "touch": trig, "grip": grip, "cycle": false, "guard": false, "rune": false, "raw": {"trig": 1.0 if trig else 0.0, "grip": 1.0 if grip else 0.0, "thumb": false}}
	_run(g, 10, {"move": Vector3.ZERO, "hands": {"R": hand.call(false, false), "L": hand.call(false, false)}})
	# рука к мечу за плечом и хват
	var sw := P.slotWorld(P.slots[0])
	gR.global_position = sw
	_run(g, 2, {"move": Vector3.ZERO, "hands": {"R": hand.call(false, false), "L": hand.call(false, false)}})
	_run(g, 2, {"move": Vector3.ZERO, "hands": {"R": hand.call(false, true), "L": hand.call(false, false)}})
	print("VR draw R ", P.H.R.slot.def.id if P.H.R.slot else null)
	# бросок: быстрое движение и отпускание
	for i in 6:
		gR.global_position += Vector3(0, 0.02, -0.12)
		_run(g, 1, {"move": Vector3.ZERO, "hands": {"R": hand.call(false, true), "L": hand.call(false, false)}})
	_run(g, 1, {"move": Vector3.ZERO, "hands": {"R": hand.call(false, false), "L": hand.call(false, false)}})
	print("VR throw flying ", P.flying.size(), " mode ", P.flying[0].mode if P.flying.size() else "")
	_run(g, 30, {"move": Vector2(0, -1), "hands": {"R": hand.call(false, false), "L": hand.call(false, false)}})
	# два заряда, ладони рядом -> мощная магия
	gR.position = Vector3(0.1, 1.3, -0.4); gL.position = Vector3(-0.1, 1.3, -0.4)
	P.mana = P.maxMana; P.cd.big = 0
	_run(g, 90, {"move": Vector3.ZERO, "hands": {"R": hand.call(true, false), "L": hand.call(true, false)}})
	print("VR merge ", P.merge != null, " charges ", P.H.R.charge != null)
	_run(g, 2, {"move": Vector3.ZERO, "hands": {"R": hand.call(false, false), "L": hand.call(false, false)}})
	print("VR after merge ", P.merge, " cd.big ", P.cd.big)
	P.teleported()
	print("fingerTip ", P.fingerTip("R"), " palm ", P.palm("R"))
	print("F_PLAYER_DONE ok=", ok)
	quit()
