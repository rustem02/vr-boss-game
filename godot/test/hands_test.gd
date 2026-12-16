extends Node3D
# Руки Повелителя (Hands): модель из GLB, позы, материалы, запасной вариант.
# G --headless --path . test/hands_test.tscn
# скриншоты: G --rendering-driver opengl3 --xr-mode off --resolution 1280x960 --path . test/hands_test.tscn -- --out=<папка>

var fails := 0
func ok(name: String, cond: bool) -> void:
	print("HANDS_", "OK " if cond else "FAIL ", name)
	if not cond: fails += 1

func _arg(k: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="): return a.trim_prefix("--" + k + "=")
	return ""

func _shot(path: String) -> void:
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(path)
	print("HANDS_SHOT ", path)

const P_OPEN := {"index": 0.0, "middle": 0.02, "ring": 0.04, "pinky": 0.06, "thumb": 0.12, "up": 0.0, "wrap": false, "spread": 1.2}
const P_RELAX := {"index": 0.15, "middle": 0.2, "ring": 0.25, "pinky": 0.3, "thumb": 0.25, "up": 0.0, "wrap": false, "spread": 0.8}
const P_FIST := {"index": 1.0, "middle": 1.0, "ring": 1.0, "pinky": 1.0, "thumb": 1.0, "up": 0.0, "wrap": false, "spread": 0.0}
const P_POINT := {"index": 0.0, "middle": 1.0, "ring": 1.0, "pinky": 1.0, "thumb": 0.9, "up": 0.3, "wrap": false, "spread": 0.0}
const P_CLAW := {"index": 0.4, "middle": 0.43, "ring": 0.46, "pinky": 0.49, "thumb": 0.15, "up": 0.0, "wrap": false, "spread": 1.3}
const P_WRAP := {"index": 1.0, "middle": 1.0, "ring": 1.0, "pinky": 1.0, "thumb": 1.0, "up": 0.0, "wrap": true, "wrapR": 0.016, "spread": 0.0}

var hands := []      # [{h, pivot}]
var handle: MeshInstance3D

func _pose(o: Dictionary) -> void:
	for d in hands:
		d.h.pose(o)
		for i in 40: d.h.update(0.05)
	handle.visible = o.get("wrap", false)

## Кисть тыльной стороной к камере (+Z мира), пальцы вверх
func _backBasis(left: bool) -> Basis:
	if left: return Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0))
	return Basis(Vector3(0, 0, 1), Vector3(0, -1, 0), Vector3(1, 0, 0))

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.09, 0.1, 0.14))
	Lights.hemi(0x9ea6c6, 0x2a2830, 1.65)
	Lights.directional(0xfff0e4, 1.45, Vector3(2, 6, 6))
	var cam := Camera3D.new(); cam.fov = 32; cam.near = 0.01; add_child(cam)
	# сетка-фон как на листе референса
	var t0 := Time.get_ticks_msec()
	Hands.mats()
	var model_ok := Hands.loadModel()
	print("HANDS_LOAD_MS ", Time.get_ticks_msec() - t0)
	ok("glb_loaded", model_ok)
	for left in [false, true]:
		var pv := Node3D.new(); add_child(pv)
		var h = Hands.Hand.new(left)
		pv.add_child(h.root)
		hands.append({"h": h, "pivot": pv, "left": left})
		ok("bones16_" + str(left), h.bones.size() == 16)
		ok("meshes16_" + str(left), h.meshes.size() == 16 and h.mesh == h.meshes[0])
		ok("fingers_" + str(left), h.fingers.size() == 4 and h.thumb.size() == 3 and h.fingers[0].bones.size() == 3)
	var tris := 0
	for m in hands[0].h.meshes:
		var mesh: Mesh = (m as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var a = mesh.surface_get_arrays(s)
			var ix = a[Mesh.ARRAY_INDEX]
			tris += (ix.size() if ix != null and ix.size() > 0 else a[Mesh.ARRAY_VERTEX].size()) / 3
	print("HANDS_TRIS_PER_HAND ", tris)
	ok("tris_budget", tris <= 16000)
	# кости на тех же местах, что и раньше
	var h0 = hands[0].h
	ok("bind_palm", (h0.palm.position - Hands.PALM).length() < 1e-6)
	ok("bind_thumb", (h0.thumb[0].position - (Hands.THUMB_BASE - Hands.PALM)).length() < 1e-6)
	# рукоять меча для позы хвата (вдоль Z grip space)
	var hg := Geo.cylinder(0.016, 0.016, 0.34, 16)
	handle = M3.new(hg, Toon.toon(0x4a3020)); handle.rotation.x = PI / 2
	hands[0].pivot.add_child(handle)
	# позы применяются без ошибок
	for o in [P_OPEN, P_FIST, P_POINT, P_CLAW, P_WRAP]: _pose(o)
	var tip: Vector3 = T3.world_xf(h0.fingers[0].bones[2]) * Vector3(0, -float(h0.fingers[0].L[2]), 0)
	ok("fingertip_finite", tip.is_finite())

	var out := _arg("out")
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		# 1) обе руки тыльной стороной, как в VR (раскрытые)
		for d in hands:
			d.pivot.transform = Transform3D(_backBasis(d.left), Vector3(0.075 if not d.left else -0.075, 0, 0))
		_pose(P_OPEN)
		cam.position = Vector3(0, 0.02, 0.62); cam.look_at(Vector3(0, 0.0, 0))
		await _shot(out + "/hands_open_back.png")
		_pose(P_RELAX)
		cam.position = Vector3(0, -0.22, 0.5); cam.look_at(Vector3(0, -0.02, 0))
		await _shot(out + "/hands_relax_pov.png")
		# 2) кулак, указание, коготь
		for nm in ["fist", "point", "claw"]:
			_pose({"fist": P_FIST, "point": P_POINT, "claw": P_CLAW}[nm])
			cam.position = Vector3(0.18, 0.05, 0.5); cam.look_at(Vector3(0, 0.02, 0))
			await _shot(out + "/hands_%s.png" % nm)
		# 3) хват рукояти (только правая рука, сбоку)
		hands[1].pivot.visible = false
		hands[0].pivot.transform = Transform3D(Basis.IDENTITY, Vector3.ZERO)
		_pose(P_WRAP)
		cam.position = Vector3(0.38, 0.12, 0.22); cam.look_at(Vector3(0.03, 0.0, 0.0))
		await _shot(out + "/hands_wrap.png")
		cam.position = Vector3(-0.3, -0.25, 0.1); cam.look_at(Vector3(0.03, 0.0, 0.0))
		await _shot(out + "/hands_wrap_under.png")
		# 4) крупно: тыльная сторона и ладонь
		_pose(P_OPEN)
		cam.position = Vector3(0.34, -0.02, 0.0); cam.look_at(Vector3(0.044, -0.03, 0.0), Vector3(0, -1, 0))
		cam.fov = 40
		await _shot(out + "/hands_back_close.png")
		cam.position = Vector3(-0.3, -0.02, 0.0); cam.look_at(Vector3(0.044, -0.03, 0.0), Vector3(0, -1, 0))
		await _shot(out + "/hands_palm_close.png")
		cam.position = Vector3(0.12, 0.3, 0.28); cam.look_at(Vector3(0.04, 0.05, 0.05))
		await _shot(out + "/hands_bracer.png")
		cam.position = Vector3(0.1, -0.05, -0.33); cam.look_at(Vector3(0.04, -0.03, 0.0), Vector3(0, -1, 0))
		await _shot(out + "/hands_thumb_side.png")
	print("HANDS_DONE fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)
