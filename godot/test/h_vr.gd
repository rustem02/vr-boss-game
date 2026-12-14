## Эмуляция контроллеров Quest 3 без шлема: свои XRControllerTracker с позами и кнопками.
extends Node
var g; var t := 0.0; var step := 0; var log_ := []
var head: XRPositionalTracker; var L: XRControllerTracker; var R: XRControllerTracker
var lp := Vector3(-0.25, 1.2, -0.35); var rp := Vector3(0.25, 1.2, -0.35)
var rq := Basis.IDENTITY; var lq := Basis.IDENTITY
var swing := false; var swingT := 0.0
func _ready():
	head = XRPositionalTracker.new(); head.type = XRServer.TRACKER_HEAD; head.name = "head"
	L = XRControllerTracker.new(); L.name = "left_hand"; L.hand = XRPositionalTracker.TRACKER_HAND_LEFT
	R = XRControllerTracker.new(); R.name = "right_hand"; R.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
	for tr in [head, L, R]: XRServer.add_tracker(tr)
	head.set_pose("default", Transform3D(Basis.IDENTITY, Vector3(0, 1.7, 0)), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	pose()
	g = load("res://main.tscn").instantiate()
	add_child(g)
	g._session_start()
	g.camera.position.y = 1.7
	print("VR=", g.vr, " state=", g.state)
func pose():
	for p in ["grip", "aim"]:
		L.set_pose(p, Transform3D(lq, lp), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		R.set_pose(p, Transform3D(rq, rp), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
func btn(tr, name, v): tr.set_input(name, v)
func shot(n):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % n)
func local_of(world: Vector3) -> Vector3: return g.dolly.global_transform.affine_inverse() * world
func _process(d):
	t += d
	if swing:
		swingT += d
		var k := clampf(swingT / 0.25, 0, 1)
		rp = Vector3(0.6 - 1.2 * k, 1.6 - 0.7 * k, -0.6)
		rq = Basis.from_euler(Vector3(-0.6 + 1.2 * k, 0, 0))
	pose()
	match step:
		0: if t > 1.0: step = 1; shot("h0_title"); btn(R, "trigger", 1.0); btn(R, "trigger_click", true)
		1: if t > 1.3:
			step = 2; btn(R, "trigger", 0.0); btn(R, "trigger_click", false)
			print("after trigger: running=", g.running, " state=", g.state)
		2: if t > 2.5:
			step = 3
			# хват у правого плеча — достать меч
			var s = g.player.slots[0]
			rp = local_of(g.player.slotWorld(s)); pose()
			print("slot0 local=", rp, " def=", s.def.get("name"))
		3: if t > 3.0: step = 4; btn(R, "grip", 1.0); btn(R, "grip_click", true)
		4: if t > 3.6:
			step = 5; print("R holds=", g.player.H.R.get("slot") != null, " slot0.hand=", g.player.slots[0].hand)
			rp = Vector3(0.3, 1.3, -0.4)
			g.waveIdx = 0; g.state = "wave"
			g.spawnEnemy("warrior"); var e = g.enemies[-1]
			e.root.position = Vector3(0.0, 0, 3.3)  # прямо перед игроком
			e.stun = 99
		5: if t > 4.6: step = 6; shot("h1_sword"); swing = true; swingT = 0
		6: if t > 5.2:
			step = 7; swing = false
			var e = g.enemies[-1]
			print("enemy hp after swing=", e.hp, "/", e.maxHp, " dead=", e.dead, " dmg=", g.stats.dmg)
			shot("h2_after_swing")
			btn(R, "grip", 0.0); btn(R, "grip_click", false)
			rp = Vector3(0.25, 1.2, -0.35); rq = Basis.IDENTITY
		7: if t > 5.8:
			step = 8; lq = Basis.from_euler(Vector3(0, 0, 0)); btn(L, "trigger", 1.0); btn(L, "trigger_click", true)
		8: if t > 6.8:
			step = 9; print("charging L=", g.player.H.L.charge != null, " mana=", g.player.mana); btn(L, "trigger", 0.0); btn(L, "trigger_click", false)
		9: if t > 6.9:
			step = 10; print("player shots=", g.shots.list.size(), " mana=", g.player.mana); shot("h3_magic")
			btn(L, "primary", Vector2(0, 1))
		10: if t > 8.0:
			step = 11; btn(L, "primary", Vector2.ZERO); print("dolly after stick=", g.dolly.position)
			var y0: float = g.dolly.rotation.y
			btn(R, "primary", Vector2(1, 0))
			set_meta("y0", y0)
		11: if t > 8.3:
			step = 12; btn(R, "primary", Vector2.ZERO); print("snap turn dy=", g.dolly.rotation.y - get_meta("y0"))
			btn(R, "by_button", true)
		12: if t > 9.0:
			step = 13; print("shield on=", g.player.H.R.shieldOn); btn(R, "by_button", false)
			btn(L, "primary_click", true)
		13: if t > 9.2: step = 14; btn(L, "primary_click", false)
		14: if t > 9.6: step = 15; print("menu open=", g.menu.open); shot("h4_menu")
		15: if t > 10.0: step = 16; btn(L, "primary_click", true)
		16: if t > 10.2: step = 17; btn(L, "primary_click", false)
		17: if t > 10.5: print("menu open=", g.menu.open); get_tree().quit()
