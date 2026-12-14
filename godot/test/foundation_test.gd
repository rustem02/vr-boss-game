extends Node3D
# Проверка основы: геометрия, тун-материал, контур, canvas-текстура, Euler XYZ.
func _ready() -> void:
	var a := 0.3; var b := -0.7; var c := 1.1
	var b1 := Basis.from_euler(Vector3(a, b, c), EULER_ORDER_XYZ)
	var b2 := Basis(Vector3.RIGHT, a) * Basis(Vector3.UP, b) * Basis(Vector3.BACK, c)
	print("EULER_XYZ_MATCH ", b1.is_equal_approx(b2))
	Lights.hemi(0x9a7cff, 0x2a1838, 1.6)
	Lights.directional(0xe8d8ff, 1.6, Vector3(3, 6, 4))
	Lights.point(0, Vector3(0, 4, 2), 0xb060ff, 18, 16, 1.5)
	Lights.fog(0x0d0716, 14, 34)
	var cam := Camera3D.new(); cam.position = Vector3(0, 1.6, 4); cam.fov = 70; add_child(cam); cam.look_at(Vector3(0, 1, 0))
	var geos := [Geo.box(0.8, 0.8, 0.8), Geo.sphere(0.5, 24, 16), Geo.cylinder(0.3, 0.5, 1, 16), Geo.cone(0.5, 1, 16), Geo.torus(0.4, 0.12, 12, 32), Geo.dodeca(0.5), Geo.capsule(0.3, 0.5, 4, 12), Geo.icosa(0.5, 1)]
	for i in geos.size():
		var m := Toon.mesh(geos[i], Toon.toon(0xa040ff))
		m.position = Vector3(-2.6 + (i % 4) * 1.7, 0.6 + (i / 4) * 1.4, -1)
		m.rotation = Vector3(0.4, 0.5, 0)
		add_child(m)
	var tex := Toon.canvasTex(256, 128, func(ctx, w, h):
		var g = ctx.createLinearGradient(0, 0, 0, h); g.addColorStop(0, "#3a1060"); g.addColorStop(1, "#d890ff")
		ctx.fillStyle = g; ctx.fillRect(0, 0, w, h)
		ctx.fillStyle = "#fff"; ctx.font = "600 34px Rubik"; ctx.textAlign = "center"; ctx.textBaseline = "middle"
		ctx.shadowColor = "#a040ff"; ctx.shadowBlur = 10
		ctx.fillText("Финальный босс", w / 2, h / 2)
		ctx.shadowBlur = 0
		ctx.strokeStyle = "rgba(255,255,255,0.8)"; ctx.lineWidth = 4; ctx.beginPath(); ctx.arc(30, 30, 20, 0, TAU); ctx.stroke()
	)
	var sign := M3.new(Geo.plane(2.4, 1.2), BasicMat.new({"map": tex, "transparent": true}))
	sign.position = Vector3(0, 2.6, -1.5); add_child(sign)
	var e := Geo.extrude(ShapePath.new().moveTo(0, -0.12).quadraticCurveTo(0.35, -0.35, 0.45, -0.05).quadraticCurveTo(0.5, 0.2, 0.42, 0.45).quadraticCurveTo(0.3, 0.2, 0, 0.12), {"depth": 0.05, "bevelThickness": 0.02, "bevelSize": 0.02, "bevelSegments": 1})
	var em := Toon.mesh(e, Toon.toon(0xc8c0e0)); em.position = Vector3(2.2, 2.4, -1); em.scale = Vector3.ONE * 1.5; add_child(em)
	var floor_m := M3.new(Geo.plane(30, 30), Toon.toon(0x3a2a50)); floor_m.rotation.x = -PI / 2; add_child(floor_m)
	var hits := T3.raycast(Vector3(0, 5, 0), Vector3.DOWN, [floor_m])
	print("RAY_HITS ", hits.size(), " ", hits[0].point if hits.size() else null)
	await get_tree().create_timer(0.6).timeout
	if DisplayServer.get_name() != "headless":
		var img := get_viewport().get_texture().get_image()
		img.save_png("/tmp/foundation.png")
		print("SHOT saved")
	get_tree().quit()
