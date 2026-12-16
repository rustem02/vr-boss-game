## Виды с утёса: заклинание из рук Повелителя долетает до дома в долине и ломает его; труба гаснет, дом горит;
## утро (Destruct.reset) — дом цел, снова дымит. Печатает времена и делает снимки.
## godot --path . --resolution 1600x900 -s res://test/vista_destruct.gd -- [village|kingdom]
extends SceneTree

var g
var t := 0.0
var step := 0
var key := "village"
var R: Dictionary
var target := Vector3.ZERO
var cam: Camera3D
var peak := 0.0
var fails := 0
var casts := 0
var lastOrb := Vector3.ZERO

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: key = a[0]
	g = load("res://main.tscn").instantiate()
	root.add_child(g)

func ok(cond: bool, msg: String) -> void:
	print("[vista] %s %s" % ["OK  " if cond else "FAIL", msg])
	if not cond: fails += 1

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	var path := "user://shots/vista_%s_%s.png" % [key, n]
	root.get_viewport().get_texture().get_image().save_png(path)
	print("[vista] shot ", ProjectSettings.globalize_path(path))

func view(from: Vector3, at: Vector3) -> void:
	if cam == null:
		cam = Camera3D.new(); cam.fov = 70; cam.near = 0.08; cam.far = 760
		root.add_child(cam)
	cam.current = true
	cam.global_position = from
	cam.look_at(at, Vector3.UP)

func smokeOn(Vd: Dictionary) -> int:
	var n := 0
	var mm: MultiMesh = (Vd.smoke as MultiMeshInstance3D).multimesh
	for i in mm.instance_count:
		if mm.get_instance_color(i).a > 0.5: n += 1
	return n

var busy := false
func snap(n: String, next: int) -> void:
	busy = true
	await shot(n)
	step = next; t = 0; busy = false

func _process(d: float) -> bool:
	if busy: return false
	t += d
	if step >= 4 and step <= 5: peak = maxf(peak, d)
	if step == 4 and g.shots.list.size() > 0: lastOrb = g.shots.list[0].mesh.position
	if step == 4 and g.shots.list.size() > 0 and fmod(t, 0.25) < d:
		var s0: Dictionary = g.shots.list[0]
		print("[vista] orb t=%.2f life=%.2f pos=%s floor=%.1f out=%s" % [s0.t, s0.life, s0.mesh.position - Vector3(R.cx, 0, R.cz), Arena.floorY(s0.mesh.position.x, s0.mesh.position.z), Magic.outside(s0.mesh.position)])
	if step >= 4 and step <= 5 and d > 0.03: print("[vista] long frame %.1f ms at step %d t=%.2f (jobs %d)" % [d * 1000.0, step, t, g.destruct.jobs.size()])
	var C = g.castle
	match step:
		0:
			if t > 1.0:
				g.court.realm.reset(); g.begin()
				step = 1; t = 0
		1:
			if t > 1.0:
				for r in C.rooms:
					if r.id == key: R = r
				C.enterRoom(R)
				g.hud.root.visible = false
				step = 2; t = 0
		2:
			if t > 0.8:
				# ближайший к уступу дом из разрушаемых сеток
				var o := Vector3(R.cx, 0, R.cz)
				var best := INF
				for G in g.destruct.grids:
					if not String(G.get("tag", "")).contains("house"): continue
					for it in G.items:
						var p: Vector3 = it.c
						var dd := Vector2(p.x - o.x, p.z - o.z).length()
						if dd < best and dd > 22.0 and absf(p.x - o.x) < 30: best = dd; target = p
				ok(best < 1e9, "near house found at %.1f m" % best)
				var Vd: Dictionary = C.vistas[key]
				print("[vista] smoke plumes: %d, grids: %d" % [smokeOn(Vd), g.destruct.grids.size()])
				view(o + Vector3(0, 1.7, 2.6), target + Vector3(0, 2, 0))
				snap("1_before", 3)
		3:
			# орб из рук Повелителя — в дом
			var from := Vector3(R.cx, 1.4, R.cz + 1.3)   # рука над краем уступа
			var dir := (target + Vector3(0, 2.5, 0) - from).normalized()
			var t0 := Time.get_ticks_usec()
			Magic.castSpell(g, "orb", from, dir, 2.0)
			print("[vista] cast %.2f ms, dist %.1f m" % [(Time.get_ticks_usec() - t0) / 1000.0, from.distance_to(target)])
			step = 4; t = 0
		4:
			var Vd: Dictionary = C.vistas[key]
			if Vd.fires.size() == 0 and g.shots.list.is_empty() and casts < 3 and t > 0.8:
				casts += 1
				var B = g.destruct.hitSphere(lastOrb, 0.6)
				print("[vista] orb #%d ended short at %s (floor %.1f, hit %s) — casting again" % [casts, lastOrb - Vector3(R.cx, 0, R.cz), Arena.floorY(lastOrb.x, lastOrb.z), ("%s parent=%s c=%s hp=%s grid=%s" % [B.mesh.name, B.mesh.get_parent().name, g.destruct.worldCenter(B) - Vector3(R.cx, 0, R.cz), B.get("hp"), B.get("grid") != null]) if B != null else "-"])
				step = 3; return false
			if Vd.fires.size() > 0 or t > 9.0:
				ok(Vd.fires.size() > 0, "orb reached the valley and a house burns (casts %d)" % (casts + 1))
				step = 5; t = 0
		5:
			if t > 1.6:
				var Vd: Dictionary = C.vistas[key]
				print("[vista] smoke plumes after: %d, worst frame %.1f ms" % [smokeOn(Vd), peak * 1000.0])
				snap("2_after", 6)
		6:
			g.destruct.reset()
			var Vd: Dictionary = C.vistas[key]
			ok(Vd.fires.is_empty(), "morning: fires out")
			print("[vista] smoke plumes after reset: %d" % smokeOn(Vd))
			step = 7; t = 0
		7:
			if t > 0.5:
				print("[vista] done, fails: %d" % fails)
				return true
	return false
