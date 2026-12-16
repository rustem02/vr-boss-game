## Проверка разрушения тронного зала: разрез колонны, взрыв у витража, луч по пилястре (следы),
## удар по знамени, взрыв под сводом. Печатает время каждой операции и делает снимки последствий.
## godot --path . -s res://test/hall_destruct.gd
extends SceneTree

var g
var t := 0.0
var step := 0
var times := {}
var logs := PackedStringArray()
func out(x) -> void: logs.append(str(x))
var peakDt := 0.0

var tail: Tail
var tEntry := 0
var tScriptEnd := 0
var frameLog := 0   # сколько кадров подробно печатать

## Узел, который обрабатывается последним: отметка конца _process всех узлов
class Tail extends Node:
	var tEnd := 0
	func _process(_d): tEnd = Time.get_ticks_usec()

func _initialize() -> void:
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	tail = Tail.new(); tail.process_priority = 100000
	root.add_child(tail)

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	var path := "user://shots/destruct_%s.png" % n
	root.get_viewport().get_texture().get_image().save_png(path)
	out("[destruct] shot " + ProjectSettings.globalize_path(path))

func look(pos: Vector3, target: Vector3, pitch: float) -> void:
	var d := target - pos
	g.castle.teleport(pos, atan2(-d.x, -d.z))
	g.player.pitch = pitch

func timed(name: String, f: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	f.call()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	times[name] = ms
	out("[destruct] %-28s %.2f ms" % [name, ms])

func findB(meshName: String, near: Vector3):
	var best = null; var bd := INF
	for B in g.destruct.list:
		if not is_instance_valid(B.mesh) or not (B.mesh is M3) or B.mesh.geometry != HallKit.geo(meshName): continue
		var d: float = g.destruct.worldCenter(B).distance_to(near)
		if d < bd: bd = d; best = B
	return best

func _process(d: float) -> bool:
	var now := Time.get_ticks_usec()
	if frameLog > 0:
		frameLog -= 1
		out("[frame] script %.1f ms | nodes %.1f ms | render+rest %.1f ms" % [(tScriptEnd - tEntry) / 1000.0, (tail.tEnd - tScriptEnd) / 1000.0, (now - tail.tEnd) / 1000.0])
	tEntry = now
	var r := _step(d)
	tScriptEnd = Time.get_ticks_usec()
	return r

var busy := false
## Снимок, а уже потом следующий шаг (камеру нельзя двигать, пока кадр не сохранён)
func snap(n: String, next: int) -> void:
	busy = true
	await shot(n)
	step = next; t = 0; busy = false

func _step(d: float) -> bool:
	if busy: return false
	t += d
	var D = g.destruct
	match step:
		0:
			if t > 1.0:
				g.court.realm.reset(); g.begin()
				step = 1; t = 0
		1:
			if t > 1.0:
				D.threaded = OS.get_cmdline_user_args().find("sync") < 0
				out("[destruct] threaded: %s" % D.threaded)
				var names := {}
				for B in D.list:
					var nm := String(B.mesh.name).rstrip("0123456789")
					names[nm] = names.get(nm, 0) + 1
				out("[destruct] by name: %s" % names)
				out("[destruct] objects: %d, grids: %d" % [D.list.size(), D.grids.size()])
				var proxies := 0
				for B in D.list:
					if String(B.mesh.name) == "proxy": proxies += 1
				out("[destruct] proxies: %d" % proxies)
				# 1. колонна у трона — разрез мечом наискось
				var B = findB("hall_pier_shaft", Vector3(5.25, 3, 10))
				var c: Vector3 = D.worldCenter(B)
				var a := c + Vector3(-1.5, 1.0, -1.0); var b := c + Vector3(1.5, -0.6, -1.0)
				timed("slice pillar", func(): D.weapon(a + Vector3(0, 0, 1.0), b + Vector3(0, 0, 1.0), Vector3(0, -8, 0), 14.0, {"dmg": 900.0, "ref": 6.0}, "t1"))
				# 2. взрыв у витража (левый боковой неф)
				var wp := Vector3(-10.9, 5.8, -2.5)
				timed("blast window", func(): D.blast(wp, 2.6, 80.0, {"force": 6}))
				# 3. луч по пилястре — подпалины на неразрушаемом каркасе
				var pp := Vector3(-11.4, 3.0, -5.0)
				for k in 6: timed("beam pilaster #%d" % k, func(): D.beam(Vector3(0, 1.6, 0), pp + Vector3(0, k * 0.4, 0), 2.0))
				var Bp = findB("hall_pier_shaft", Vector3(5.25, 3, -10))
				var cp: Vector3 = D.worldCenter(Bp)
				var items := 0
				for G in D.grids: items += G.items.size()
				out("[destruct] grid items: %d, list: %d" % [items, D.list.size()])
				timed("_wake_seg x1", func(): D._wake_seg(Vector3(0, 1.6, 0), pp, 0.35))
				timed("alongSeg x1", func(): D.alongSeg(Vector3(0, 1.6, 0), pp, 0.35))
				var Bs = findB("hall_brazier_stand", Vector3(-3.7, 0.3, -8.6))
				var cs: Vector3 = D.worldCenter(Bs)
				timed("slice brazier (2nd slice)", func(): D.weapon(cs + Vector3(-1, 0.3, 0.5), cs + Vector3(1, -0.2, 0.5), Vector3(0, 0, -8), 14.0, {"dmg": 900.0, "ref": 6.0}, "t7"))
				timed("surface()", func(): D.surface(Bp, cp + Vector3(1.5, 0, 0)))
				timed("chips(12)", func(): D.chips(Bp, cp, Vector3(1, 0, 0), 12))
				timed("fx.text cached", func(): g.fx.text(cp, "Разрез!", {"color": "#ffd0ff", "size": 0.16, "life": 0.6}))
				timed("sfx impact", func(): D._sfx("impact", "stone", 0.7))
				timed("mark()", func(): D.mark(Bp, D.surf, "slash", Vector3(0, 1, 0), 0.4))
				# 4. знамя на колонне — разрез
				var BB = findB("hall_banner", Vector3(-4.35, 4, 10))
				if BB != null:
					var bc: Vector3 = D.worldCenter(BB)
					timed("slice banner", func(): D.weapon(bc + Vector3(-1, 0.6, 0.6), bc + Vector3(1, -0.4, 0.6), Vector3(0, 0, -8), 12.0, {"dmg": 200.0, "ref": 6.0}, "t4"))
				# 5. взрыв под сводом
				timed("blast vault", func(): D.blast(Vector3(4, Arena.ceilY(4, 3) - 0.8, 3), 3.0, 120.0, {"force": 4}))
				# 6. по полу и помосту — следы
				timed("blast at throne", func(): D.blast(Vector3(0, 1.0, 9.6), 1.5, 30.0, {}))
				timed("floor crater", func(): D.blast(Vector3(3, 0.1, -3), 1.5, 30.0, {"crater": 1.2}))
				step = 2; t = 0; frameLog = 4
		2:
			peakDt = maxf(peakDt, d)
			if d > 0.03: out("[destruct] long frame %.1f ms at t=%.2f (jobs %d, ready %d)" % [d * 1000.0, t, D.jobs.size(), D.ready.size()])
			if t > 1.2:
				out("[destruct] jobs left: %d, pump peak: %.2f ms, worst frame: %.1f ms" % [D.jobs.size() + D.ready.size(), D.pumpPeakMs, peakDt * 1000.0])
				g.hud.root.visible = false
				look(Vector3(-3.5, 0, -2.5), Vector3(-11.5, 4.5, -2.5), 0.32)
				step = 3; t = 0
		3:
			if t > 0.4: snap("1_window_wall", 31)
		31:
			look(Vector3(-1, 0, 3.0), Vector3(5.25, 3, 10), 0.12)
			step = 4; t = 0
		4:
			if t > 0.4: snap("2_pillar", 41)
		41:
			look(Vector3(1, 0, -3), Vector3(4, 8, 3), 1.0)
			step = 5; t = 0
		5:
			if t > 0.4: snap("3_vault_hole", 6)
		6:
			if t > 2.5:
				look(Vector3(-1, 0, 1), Vector3(-6, 0.5, 6), -0.3)
				step = 7; t = 0
		7:
			if t > 0.4: snap("4_debris_settled", 71)
		71:
			if true:
				out("[destruct] shards alive: %d, marks: %d" % [D.shards, D.markCount])
				# второй заход: те же виды разрушений в другом месте — рывок первого раза должен уйти
				peakDt = 0.0; D.pumpPeakMs = 0.0
				var B2 = findB("hall_pier_shaft", Vector3(-5.25, 3, 10))
				var c2: Vector3 = D.worldCenter(B2)
				D.weapon(c2 + Vector3(-1.5, 1.0, 0.0), c2 + Vector3(1.5, -0.6, 0.0), Vector3(0, -8, 0), 14.0, {"dmg": 900.0, "ref": 6.0}, "t9")
				D.blast(Vector3(9.9, 5.8, 2.5), 2.6, 80.0, {"force": 6})
				D.blast(Vector3(-4, Arena.ceilY(-4, -3) - 0.8, -3), 3.0, 120.0, {"force": 4})
				step = 8; t = 0; frameLog = 4
		8:
			peakDt = maxf(peakDt, d)
			if d > 0.03: out("[destruct] round2 long frame %.1f ms at t=%.2f process %.1f ms" % [d * 1000.0, t, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
			if t > 1.2:
				out("[destruct] round2 pump peak: %.2f ms, worst frame: %.1f ms" % [D.pumpPeakMs, peakDt * 1000.0])
				out("[destruct] DONE")
				for l in logs: print(l)
				return true
	return false
