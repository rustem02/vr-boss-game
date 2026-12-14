extends Node3D
## Визуальный тест: всё оружие, перчатка, руки в позах, растворение 0.5, частицы, след, текст, кольцо, молния.
var fx: FX
var trail
var hands := []
var t := 0.0

func _ready() -> void:
	Lights.hemi(0x9a7cff, 0x2a1838, 1.6)
	Lights.directional(0xe8d8ff, 1.6, Vector3(3, 6, 4))
	Lights.point(0, Vector3(0, 4, 2), 0xb060ff, 18, 16, 1.5)
	Lights.fog(0x0d0716, 14, 34)
	var cam := Camera3D.new(); cam.position = Vector3(0, 1.25, 4.2); cam.fov = 70; add_child(cam); cam.look_at(Vector3(0, 1.05, 0))
	var floor_m := M3.new(Geo.plane(30, 30), Toon.toon(0x3a2a50)); floor_m.rotation.x = -PI / 2; add_child(floor_m)
	var defs := Weapons.WEAPONS + Weapons.LOOSE_WEAPONS
	for i in defs.size():
		var m: M3 = Weapons.buildWeaponMesh(defs[i])
		m.position = Vector3(-4.0 + i * 0.95, 0.15, -1.5)
		m.rotation = Vector3(PI / 2, 0, 0.0)
		add_child(m)
	# растворение 0.5
	var dm: M3 = Weapons.buildWeaponMesh(Weapons.WEAPONS[0])
	Weapons.setDissolve(dm, 0.5)
	dm.position = Vector3(4.6, 0.15, -1.0); dm.rotation = Vector3(PI / 2, 0, 0.0); add_child(dm)
	# перчатки
	for k in 2:
		var g: M3 = Weapons.buildGauntlet(k == 1)
		g.position = Vector3(-1.9 + k * 0.4, 1.75, 2.4); g.scale *= 2.0; g.rotation.y = PI + 0.35
		add_child(g)
	# руки: раскрытая, кулак, указательный, хват рукояти; левая
	var poses := [
		{"index": 0, "middle": 0, "ring": 0, "pinky": 0, "thumb": 0, "up": 0, "wrap": false, "spread": 1.2},
		{"index": 1, "middle": 1, "ring": 1, "pinky": 1, "thumb": 1, "up": 0, "wrap": false, "spread": 0},
		{"index": 0, "middle": 1, "ring": 1, "pinky": 1, "thumb": 0.9, "up": 0.3, "wrap": false, "spread": 0},
		{"index": 1, "middle": 1, "ring": 1, "pinky": 1, "thumb": 1, "up": 0, "wrap": true, "wrapR": 0.036, "spread": 0},
		{"index": 0.1, "middle": 0.3, "ring": 0.5, "pinky": 0.7, "thumb": 0.2, "up": 0.5, "wrap": false, "spread": 0.6},
	]
	for i in poses.size():
		var h := Hands.Hand.new(i == 4)
		h.pose(poses[i])
		for f in 60: h.update(1.0 / 60)
		var holder := Node3D.new()
		holder.position = Vector3(-0.9 + i * 0.45, 1.75, 2.4)
		holder.scale = Vector3.ONE * 2.0
		holder.rotation.y = PI + 0.35
		holder.add_child(h.root)
		add_child(holder)
		hands.append(h)
	# FX
	fx = FX.new(self, cam)
	fx.particles.burst(Vector3(-1.5, 0.9, 0.5), 120, Toon.PURPLE, 2.0, 0.15, 1.5, {"drag": 3.0})
	fx.particles.burst(Vector3(1.5, 0.9, 0.5), 60, 0xfff0a0, 1.5, 0.2, 1.5, {"star": true, "drag": 3.0})
	trail = FX.Trail.new(self, 0xe0b0ff)
	for i in 14:
		var a := -1.2 + i * 0.17
		trail.push(Vector3(0.2 + cos(a) * 0.4, 0.6 + sin(a) * 0.4, 0.8), Vector3(0.2 + cos(a) * 1.3, 0.6 + sin(a) * 1.3, 0.8), 1.0)
	fx.text(Vector3(-0.6, 2.6, 0), "-34", {"color": "#ffd040", "life": 5.0, "rise": 0.0})
	fx.text(Vector3(1.0, 2.6, 0), "Пощади!", {"bubble": true, "size": 0.3, "life": 5.0, "rise": 0.0})
	fx.ring(Vector3(2.5, 0, 1.0), Toon.PURPLE, 2.0, 5.0)
	fx.impact(Vector3(3.2, 1.4, 0.5), "gold", 0.8)
	fx.bolt([Vector3(2.4, 2.2, 0), Vector3(3.6, 1.6, 0), Vector3(4.2, 2.4, 0)], 0xc080ff, 0.03, 5.0)
	await get_tree().create_timer(0.7).timeout
	if DisplayServer.get_name() != "headless":
		var img := get_viewport().get_texture().get_image()
		img.save_png("/tmp/e_weapons.png")
		print("SHOT saved")
	cam.position = Vector3(0, 1.72, 3.45); cam.look_at(Vector3(0, 1.66, 2.4))
	await get_tree().create_timer(0.3).timeout
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png("/tmp/e_hands.png")
	print("particles visible=", fx.particles.points.multimesh.visible_instance_count, " items=", fx.items.size())
	get_tree().quit()

func _process(dt: float) -> void:
	t += dt
	if fx:
		fx.update(minf(dt, 0.02) * 0.5 if t < 0.5 else 0.0)
		trail.update(0.0)
