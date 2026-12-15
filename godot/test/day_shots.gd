## Снимки нового цикла дня (запускать без --headless): печати на приёме, стол с картой, покои ночью.
extends SceneTree

var g
var t := 0.0
var step := 0

func _initialize() -> void:
	g = load("res://main.tscn").instantiate()
	root.add_child(g)

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	root.get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % n)
	print("[shots] ", n)

func look(pos: Vector3, target: Vector3, pitch := -0.35) -> void:
	var d := target - pos
	g.castle.teleport(pos, atan2(-d.x, -d.z))
	g.player.pitch = pitch

func _process(d: float) -> bool:
	t += d
	var C = g.court
	match step:
		0:
			if t > 1.0:
				step = 1
				C.realm.reset()
				g.begin()
		1:
			if t > 2.0:
				step = 2
				look(Vector3(0, 0, 3.0), Vector3(1.0, 0, 1.0), -0.25)
				shot("s0_morning_table")
				C.queue = ["herald", "orcs"]
				g.castle.pullLever("key")
				C.queue = ["herald", "orcs"]
		2:
			if C.cur != null and C.cur.stage == "choose" and C.cur.t > 1.2:
				step = 3; t = 0
				shot("s1_herald_seals")
		3:
			if t > 0.5:
				step = 4; t = 0
				C.choose(0)
		4:
			if C.cur != null and C.cur.kind == "orcs" and C.cur.stage == "choose" and C.cur.t > 1.0:
				step = 5; t = 0
				shot("s2_orcs_seals")
				C.choose(2)
		5:
			if t > 2.6 and step == 5:
				step = 6
				shot("s3_orc_duel")
		6:
			if C.phase == "council":
				step = 7; t = 0
				C.order("mill")
				look(Vector3(-2.0, 0, 3.9), Vector3(-3.0, 0.9, 5.0), -0.55)
		7:
			if t > 0.6:
				step = 8; t = 0
				shot("s4_war_table")
		8:
			if t > 0.5:
				step = 9; t = 0
				look(Vector3(-1.0, 0, 3.0), Vector3(-3.0, 1.6, 5.0), -0.05)
		9:
			if t > 0.6:
				step = 10; t = 0
				shot("s5_board")
				g.castle.lever.pulled = false
				look(Vector3(0, 0, 4.5), Vector3(0, 0, 0), 0)
				g.castle.pullLever("key")
		10:
			if t > 1.0:
				step = 11; t = 0
				var R = C.bedRoom
				g.castle.enterRoom(R)
		11:
			if t > 0.8:
				step = 12; t = 0
				var R = C.bedRoom
				var base := Vector3(R.cx, 0, R.cz)
				look(base + Vector3(-0.6, 0, 0.8), base + Vector3(-2.7, 1.45, -1.05), -0.15)
		12:
			if t > 0.6:
				step = 13; t = 0
				print("[shots] moon visible=", C.sleepNode.is_visible_in_tree(), " pos=", C.sleepNode.global_position, " cam=", g.camera.global_position)
				shot("s6_bedroom_night")
		13:
			if t > 0.4 and C.phase == "night": C.sleep()
			if t > 3.4:
				step = 14; t = 0
				var R = C.bedRoom
				var base := Vector3(R.cx, 0, R.cz)
				look(base + Vector3(1.9, 0, -2.6), base + Vector3(1.9, 1.85, -4.93), 0.05)
		14:
			if t > 0.6:
				step = 15
				shot("s7_dawn_report")
		15:
			if t > 1.5:
				g.court.realm.reset(); quit()
	return false
