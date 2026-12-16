## Снимки Казарм (запускать без --headless): вид с балкона на плац, как на референсе, казармы слева,
## псарня и навесы справа, стол войны на балконе. godot --path . -s res://test/barracks_shots.gd -- [префикс] [время суток]
extends SceneTree

var g
var t := 0.0
var step := 0
var prefix := "barracks"
var frames := 0
var fps_acc := 0.0
var cam: Camera3D
var R
var peak := 0.0

## p — глаз, look — куда смотрим (координаты комнаты)
const VIEWS := [
	{"n": "1_balcony_view", "p": Vector3(0, 1.7, 14.3), "look": Vector3(0, -3.5, -12)},
	{"n": "2_overview", "p": Vector3(-1.0, 1.75, 13.6), "look": Vector3(1.5, -5.5, 0)},
	{"n": "3_left_barracks", "p": Vector3(-3.0, 1.7, 13.6), "look": Vector3(-10.0, -3.0, 0.0)},
	{"n": "4_right_kennels", "p": Vector3(4.0, 1.7, 13.6), "look": Vector3(12.0, -4.6, 4.0)},
	{"n": "5_war_table", "p": Vector3(1.6, 1.9, 16.2), "look": Vector3(5.2, 0.7, 14.8)},
	{"n": "6_gate", "p": Vector3(0, 1.7, 13.4), "look": Vector3(0, 1.0, -24)},
]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: prefix = args[0]
	g = load("res://main.tscn").instantiate()
	root.add_child(g)

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	var path := "user://shots/%s_%s.png" % [prefix, n]
	root.get_viewport().get_texture().get_image().save_png(path)
	print("[shots] ", ProjectSettings.globalize_path(path))

func look(pos: Vector3, target: Vector3) -> void:
	if cam == null:
		cam = Camera3D.new(); cam.fov = 80; cam.near = 0.05; cam.far = 260
		root.add_child(cam)
	cam.current = true
	var o := Vector3(R.cx, 0, R.cz)
	cam.global_position = o + pos
	cam.look_at(o + target, Vector3.UP)

func _process(d: float) -> bool:
	t += d
	if step >= 1 and step <= VIEWS.size() * 2:
		frames += 1; fps_acc += d
	if step == 0:
		if t > 1.0 and t - d <= 1.0:
			g.court.realm.reset()
			g.begin()
		if t > 2.4 and t - d <= 2.4:
			g.hud.root.visible = false
			var a := OS.get_cmdline_user_args()
			if a.size() > 1: g.world.setTime(a[1])
			for X in g.castle.rooms:
				if X.id == "barracks": R = X
			g.castle.enterRoom(R)
		if t > 3.4:
			step = 1; t = 0
	elif step <= VIEWS.size() * 2:
		var vi := (step - 1) / 2
		var V: Dictionary = VIEWS[vi]
		if step % 2 == 1:
			look(V.p, V.look)
			step += 1; t = 0
		elif t > 0.6:
			shot(V.n)
			step += 1; t = 0
	elif step == VIEWS.size() * 2 + 1:
		if t > 0.3:
			print("[shots] avg frame ms: %.2f" % (fps_acc / maxf(1, frames) * 1000.0))
			print("[shots] draw calls: ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "  prims: ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			# разрушение: меч по ограде, взрывы по мишеням, навесу и кузне, луч по фасаду казарм (только следы)
			var D = g.destruct
			var o := Vector3(R.cx, 0, R.cz)
			var n0: int = D.list.size()
			var t0 := Time.get_ticks_usec()
			var tm := func(nm: String, f: Callable) -> void:
				var a0 := Time.get_ticks_usec(); f.call()
				print("[destruct] %-14s %.2f ms" % [nm, (Time.get_ticks_usec() - a0) / 1000.0])
			tm.call("sword rail", func(): D.weapon(o + Vector3(-3.4, 1.2, 13.4), o + Vector3(-1.0, 0.3, 13.4), Vector3(0, -6, -2), 14.0, {"dmg": 900.0, "ref": 6.0}, "bk1"))
			tm.call("blast targets", func(): D.blast(o + Vector3(-6.4, -4.5, 4.8), 2.2, 90.0, {"force": 6}))
			tm.call("blast canopy", func(): D.blast(o + Vector3(-5.5, -3.5, -12.0), 2.4, 120.0, {"force": 6}))
			tm.call("blast forge", func(): D.blast(o + Vector3(7.2, -4.4, -9.0), 2.0, 400.0, {"force": 6}))
			tm.call("beam facade x4", func():
				for k in 4: D.beam(o + Vector3(0, 1.6, 12.5), o + Vector3(-10.45, -3.0 + k * 0.5, 2.0), 2.0))
			print("[destruct] hits: %.2f ms, objects %d -> %d" % [(Time.get_ticks_usec() - t0) / 1000.0, n0, D.list.size()])
			look(VIEWS[1].p, VIEWS[1].look)
			step += 1; t = 0; frames = 0; fps_acc = 0.0
	elif step == VIEWS.size() * 2 + 2:
		frames += 1; fps_acc += d
		peak = maxf(peak, d)
		if t > 1.6:
			shot("7_destroyed")
			print("[destruct] after: avg %.2f ms, worst %.1f ms" % [fps_acc / maxf(1, frames) * 1000.0, peak * 1000.0])
			step += 1; t = 0
	elif t > 0.3:
		return true
	return false
