extends Node
var g; var t := 0.0; var step := 0
func _ready():
	g = load("res://main.tscn").instantiate()
	add_child(g)
func shot(n):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % n)
	print("SHOT ", n)
func _process(d):
	t += d
	if step == 0 and t > 1.0: step = 1; shot("g0_start")
	elif step == 1 and t > 1.5: step = 2; g.begin(); print("BEGIN state=", g.state)
	elif step == 2 and t > 3.0: step = 3; shot("g1_home")
	elif step == 3 and t > 3.5: step = 4; g.openGates(); print("GATES state=", g.state)
	elif step == 4 and t > 9.0:
		step = 5; print("enemies=", g.enemies.size()); shot("g2_wave")
	elif step == 5 and t > 9.5:
		step = 6
		# достать меч и ударить ближайшего врага
		for e in g.enemies: g.hitEnemy(e, 200, Vector3(0,0,-1), 3, {"src":"melee", "heavy":true})
	elif step == 6 and t > 11.0: step = 7; shot("g3_hits"); print("kills=", g.stats.kills, " state=", g.state)
	elif step == 7 and t > 16.0:
		step = 8; print("enemies=", g.enemies.size(), " state=", g.state)
		g.waveIdx = 5; g.clearAll(); g.heroIntro()
	elif step == 8 and t > 20.0: step = 9; shot("g4_hero"); print("state=", g.state)
	elif step == 9 and t > 31.0: step = 10; shot("g5_fight"); print("state=", g.state, " hp=", g.player.hp)
	elif step == 10 and t > 32: step = 11; g.awaken()
	elif step == 11 and t > 50: step = 12; print("state=", g.state); g.finale()
	elif step == 12 and t > 53: step = 13; shot("g6_finale")
	elif step == 13 and t > 63: step = 14; shot("g7_end"); print("state=", g.state); get_tree().quit()
