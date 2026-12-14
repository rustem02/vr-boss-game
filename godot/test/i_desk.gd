extends Node
var g; var t := 0.0; var step := 0
func _ready():
	g = load("res://main.tscn").instantiate(); add_child(g)
func key(k, p):
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = p; Input.parse_input_event(e)
func mouse(b, p):
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = p; e.position = Vector2(640, 360); Input.parse_input_event(e)
func shot(n):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % n)
func _process(d):
	t += d
	match step:
		0: if t > 0.8: step = 1; g.begin()
		1: if t > 1.5: step = 2; key(KEY_1, true)
		2: if t > 1.6: step = 3; key(KEY_1, false)
		3: if t > 2.6: step = 4; print("R slot=", g.player.H.R.slot != null); g.waveIdx=0; g.state="wave"; g.spawnEnemy("warrior"); g.enemies[-1].root.position = Vector3(0,0,3.0); g.enemies[-1].stun = 99
		4: if t > 3.0: step = 5; mouse(MOUSE_BUTTON_LEFT, true)
		5: if t > 3.1: step = 6; mouse(MOUSE_BUTTON_LEFT, false)
		6: if t > 3.9: step = 7; print("enemy hp=", g.enemies[-1].hp, " dead=", g.enemies[-1].dead); shot("i0_swing"); mouse(MOUSE_BUTTON_RIGHT, true)
		7: if t > 5.0: step = 8; print("L charge=", g.player.H.L.charge != null); mouse(MOUSE_BUTTON_RIGHT, false)
		8: if t > 5.1: step = 9; print("shots=", g.shots.list.size()); shot("i1_cast"); key(KEY_W, true)
		9: if t > 6.0: step = 10; key(KEY_W, false); print("dolly=", g.dolly.position); key(KEY_O, true)
		10: if t > 6.2: step = 11; key(KEY_O, false)
		11: if t > 7.0: step = 12; print("state after O=", g.state); g.ending()
		12: if t > 8.0: step = 13; shot("i2_end"); get_tree().quit()
