## Снимки комнат замка (запускать без --headless): заходит в каждую комнату, снимает виды, меряет кадр.
## godot --path . --resolution 1600x900 -s res://test/room_shots.gd -- [префикс] [id,id,... | all] [время суток]
## Виды: R.views ([{n, p, look}] в координатах комнаты), иначе — от входа на дальнюю стену и из угла.
extends SceneTree

var g
var t := 0.0
var prefix := "room"
var cam: Camera3D
var queue := []      # [{R, views}]
var qi := -1
var vi := 0
var phase := 0       # 0 — старт игры, 1 — вход в комнату, 2 — навести камеру, 3 — снимок, 4 — итог комнаты
var frames := 0
var acc := 0.0
var peak := 0.0

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: prefix = a[0]
	g = load("res://main.tscn").instantiate()
	root.add_child(g)

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	var path := "user://shots/%s_%s.png" % [prefix, n]
	root.get_viewport().get_texture().get_image().save_png(path)
	print("[shots] ", ProjectSettings.globalize_path(path))

func look(R: Dictionary, pos: Vector3, target: Vector3) -> void:
	if cam == null:
		cam = Camera3D.new(); cam.fov = 80; cam.near = 0.05; cam.far = 260
		root.add_child(cam)
	cam.current = true
	cam.far = 760.0 if R.has("vista") else 260.0
	cam.near = 0.08 if R.has("vista") else 0.05
	var o := Vector3(R.cx, 0, R.cz)
	cam.global_position = o + pos
	cam.look_at(o + target, Vector3.UP)

func viewsOf(R: Dictionary) -> Array:
	if R.has("views"): return R.views
	var hx: float = R.hx; var hz: float = R.hz
	return [
		{"n": "1_entry", "p": Vector3(0, 1.7, hz - 1.2), "look": Vector3(0, 1.3, -hz)},
		{"n": "2_corner", "p": Vector3(hx * 0.7, 1.75, hz * 0.7), "look": Vector3(-hx * 0.5, 0.9, -hz * 0.6)},
		{"n": "3_back", "p": Vector3(-hx * 0.3, 1.7, -hz * 0.6), "look": Vector3(hx * 0.2, 1.4, hz)},
	]

func _process(d: float) -> bool:
	t += d
	match phase:
		0:
			if t > 1.0 and t - d <= 1.0:
				g.court.realm.reset()
				g.begin()
			if t > 2.4:
				g.hud.root.visible = false
				var a := OS.get_cmdline_user_args()
				if a.size() > 2: g.world.setTime(a[2])
				var want := "all" if a.size() < 2 else a[1]
				for R in g.castle.rooms:
					if want == "all" or (want.split(",") as Array).has(R.id): queue.append(R)
				phase = 1; t = 0
		1:
			qi += 1
			if qi >= queue.size():
				return true
			if g.castle.room != null: g.castle.leaveRoom()
			g.castle.enterRoom(queue[qi])
			vi = 0; frames = 0; acc = 0.0; peak = 0.0
			phase = 2; t = 0
		2:
			if t > 0.8:
				var R: Dictionary = queue[qi]
				var V: Dictionary = viewsOf(R)[vi]
				look(R, V.p, V.look)
				phase = 3; t = 0
		3:
			frames += 1; acc += d; peak = maxf(peak, d)
			if t > 0.6:
				var R: Dictionary = queue[qi]
				shot("%s_%s" % [R.id, viewsOf(R)[vi].n])
				vi += 1
				if vi >= viewsOf(R).size(): phase = 4
				else: phase = 2
				t = 0
		4:
			if t > 0.2:
				var R: Dictionary = queue[qi]
				print("[rooms] %s: avg %.2f ms, peak %.1f ms, draw calls %d, prims %d" % [R.id, acc / maxf(1, frames) * 1000.0, peak * 1000.0,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
				phase = 1; t = 0
	return false
