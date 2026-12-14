extends Node3D
# Визуальная проверка vfx: energyMat на сфере, рунический круг, сферы заряда, луч, кадр взрыва.
# DISPLAY=:99 G --rendering-driver opengl3 --xr-mode off --path . test/b_shot.tscn

class StubP:
	func spawn(_p, _v, _c, _s = 0.1, _l = 0.6, _o = {}): pass
	func burst(_p, _n, _c, _sp = 3, _s = 0.12, _l = 0.6, _o = {}): pass

class StubFX:
	var scene: Node3D
	var particles := StubP.new()
	var items := []
	func add(obj, life, upd = null, disp = null):
		T3.add(scene, obj); items.append({"obj": obj, "t": 0.0, "life": life, "update": upd, "dispose": disp})
	func ring(_p, _c = 0, _r = 3, _l = 0.5, _y = 0.05): pass
	func impact(_p, _k = "white", _s = 0.6): pass
	func update(dt):
		Vfx.TIME.value += dt
		for i in range(items.size() - 1, -1, -1):
			var it = items[i]
			it.t += dt
			var k := minf(1.0, it.t / it.life)
			if it.update: it.update.call(it, k, dt)
			if it.t >= it.life:
				if it.dispose: it.dispose.call()
				it.obj.queue_free(); items.remove_at(i)

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.05, 0.03, 0.09))
	var scene := self
	var cam := Camera3D.new(); cam.position = Vector3(0, 1.4, 5.5); cam.fov = 70; scene.add_child(cam)
	cam.look_at(Vector3(0, 1.2, 0))
	var fx := StubFX.new(); fx.scene = scene
	# 1) energyMat на сфере
	var s := M3.new(Geo.sphere(0.6, 32, 20), Vfx.energyMat(Vfx.PURPLE, 0xffe8ff))
	s.position = Vector3(-3.0, 2.3, 0); scene.add_child(s)
	# 2) рунический круг
	var rc := Vfx.runeCircle(0.75)
	rc.position = Vector3(-1.2, 2.3, 0); scene.add_child(rc)
	# 3) сферы заряда: маленькая и большая
	var orb := Vfx.chargeOrb(0.18)
	orb.position = Vector3(0.7, 2.4, 0); scene.add_child(orb)
	var big := Vfx.chargeOrb(0.22, true)
	big.position = Vector3(2.6, 2.3, 0); scene.add_child(big)
	# 3b) рисунок руны (точки)
	var rs := Runes.RuneStroke.new(scene)
	rs.start(Vector3(-1.2 + 0.4, 0.6, 1.5))
	for i in 61:
		var a := i / 60.0 * TAU * 0.95
		rs.add(Vector3(-1.2 + cos(a) * 0.4, 0.6 + sin(a) * 0.4, 1.5))
	rs.update(0.3)
	# 4) луч
	var B := Vfx.Beam.new(fx, 1.0)
	# 5) взрыв
	Vfx.explosion(fx, Vector3(1.6, 0.0, -0.5), 1.0, {"sparks": 10})
	var bl := Vfx.beamLength(Vector3(0, 1, 0), Vector3(0, -0.5, -1).normalized())
	print("BEAM_LEN ", bl)
	for f in 40:
		var t := f * 0.016
		fx.update(0.016)
		Vfx.animateOrb(orb, 0.8, t)
		Vfx.animateOrb(big, 1.0, t, cam)
		B.set_beam(Vector3(-3.6, 0.7, 0.5), Vector3(1, 0.05, -0.1).normalized(), 3.8, 1.0, t)
		await get_tree().process_frame
		if f == 7: break
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("/tmp/b_vfx.png")
	print("SHOT saved")
	B.dispose()
	get_tree().quit()
