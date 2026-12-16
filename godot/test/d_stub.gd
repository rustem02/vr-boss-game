## Заглушки игры для тестов агента D (hud, menu, controls, castle).
extends RefCounted

class StubSfx extends RefCounted:
	var volume := 1.0
	var calls := []
	func pop() -> void: calls.append("pop")
	func clang() -> void: calls.append("clang")
	func boom(_a = null) -> void: calls.append("boom")
	func whoosh() -> void: calls.append("whoosh")
	func forge() -> void: calls.append("forge")
	func tone(_a = null, _b = null, _c = null, _d = null, _e = null) -> void: calls.append("tone")
	func applyVolume() -> void: calls.append("applyVolume")

class StubPlayer extends RefCounted:
	var hp := 72.0
	var maxHp := 100.0
	var mana := 45.0
	var maxMana := 100.0
	var broken := false
	var H := {}
	var cd := {"skill": 0.0, "dash": 2.0, "roar": 0.0, "rage": 5.0, "clap": 0.0, "big": 10.0}
	var cdMax := {"skill": 6.0, "dash": 4.0, "roar": 10.0, "rage": 20.0, "clap": 8.0, "big": 30.0}
	var rageT := 0.0
	var merge = null
	var slots := []
	var loose := []
	var yaw := 0.0
	var pitch := 0.0
	var teleports := 0
	func _init(scene: Node3D) -> void:
		for h in ["R", "L"]:
			var hold := Node3D.new(); scene.add_child(hold); hold.position = Vector3(0, -50, 0)
			H[h] = {"spellIdx": 0 if h == "R" else 2, "shieldOn": false, "hold": hold, "raw": {"trig": 0.0, "grip": 0.0}, "vel": Vector3.ZERO, "slot": null}
	func weaponIn(h: String):
		var W: Array = Weapons.WEAPONS
		return W[0] if h == "R" else (W[3] if W.size() > 3 else null)
	func spell(h: String): return Magic.SPELLS[H[h].spellIdx]
	func stopCharge(_h) -> void: pass
	func teleported() -> void: teleports += 1

class StubGame extends RefCounted:
	var scene: Node3D
	var camera: Camera3D
	var dolly: Node3D
	var player
	var sfx
	var hud
	var menu
	var vrControls
	var castle
	var world = null
	var gore
	var destruct
	var fx
	var powers := {"hands": {"R": {"obj": null, "prev": null, "hist": [], "vel": Vector3.ZERO}, "L": {"obj": null, "prev": null, "hist": [], "vel": Vector3.ZERO}}}
	var vr := false
	var running := true
	var state := "home"
	var gateT := 47.0
	var waveIdx := 1
	var wavesTotal := 6
	var waveLabel := "Волна 2 / 6"
	var stats := {"kills": 37, "t0": 0.0, "bestCombo": 12}
	var hero = null
	var time := 0.0
	var snapAngle := 0.5
	var xr := {}
	var gatesOpened := 0
	var haptics := 0
	func openGates() -> void: gatesOpened += 1; state = "wave"
	func haptic(_h, _a, _d) -> void: haptics += 1
	func snapTurn(a: float) -> void: dolly.rotate_y(a)
	func gateDelay() -> float: return 60.0

static func make(tree: SceneTree) -> StubGame:
	var scene := Node3D.new(); scene.name = "Scene"
	tree.root.add_child(scene)
	var env := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.09, 0.07, 0.12)
	env.environment = e; scene.add_child(env)
	var g := StubGame.new()
	g.scene = scene
	g.dolly = Node3D.new(); scene.add_child(g.dolly)
	g.camera = Camera3D.new(); g.dolly.add_child(g.camera); g.camera.position = Vector3(0, 1.6, 0); g.camera.current = true
	g.player = StubPlayer.new(scene)
	g.sfx = StubSfx.new()
	return g
