## Снимки набора предметов (assets/props/props.glb) прямо в тронном зале: крупные — на полу, мелкие — на столе.
## godot --path . --resolution 1600x900 -s res://test/props_shots.gd
extends SceneTree

var g
var t := 0.0
var step := 0
var cam: Camera3D
var HK   # HallKit, загружается после старта игры (прямая ссылка на класс из скрипта SceneTree не компилируется)

const BIG := [
	["prop_war_table", Vector3(-3.6, 0, -5.4), 0.0], ["prop_crucible", Vector3(-0.4, 0, -5.8), 0.0], ["prop_cage", Vector3(2.1, 0, -5.8), 0.0],
	["prop_gong", Vector3(4.7, 0, -5.8), 0.0], ["prop_anvil", Vector3(-1.9, 0, -2.6), 0.3], ["prop_coal_brazier", Vector3(0.4, 0, -2.6), 0.0],
	["prop_wheel_frame", Vector3(2.5, 0, -3.2), 1.2], ["prop_pedestal", Vector3(-4.9, 0, -2.4), 0.0], ["prop_helm_stand", Vector3(4.9, 0, -2.4), 0.0],
]
const SMALL := [
	["prop_chalice", Vector3(-1.05, 0, 0.0)], ["prop_crown", Vector3(-0.7, 0, 0.0)], ["prop_pouch", Vector3(-0.35, 0, 0.05)], ["prop_ledger", Vector3(0.15, 0, 0.0)],
	["prop_quill_ink", Vector3(0.62, 0, 0.05)], ["prop_hourglass", Vector3(0.95, 0, 0.0)], ["prop_compass", Vector3(-1.05, 0, 0.35)], ["prop_seal_dark", Vector3(-0.8, 0, 0.35)],
	["prop_seal_green", Vector3(-0.62, 0, 0.35)], ["prop_fig_skeleton", Vector3(-0.4, 0, 0.35)], ["prop_fig_goblin", Vector3(-0.28, 0, 0.35)], ["prop_fig_orc", Vector3(-0.15, 0, 0.35)],
	["prop_fig_troll", Vector3(0.0, 0, 0.35)], ["prop_fig_knight", Vector3(0.14, 0, 0.35)], ["prop_flask_0", Vector3(0.35, 0, 0.35)], ["prop_flask_1", Vector3(0.52, 0, 0.35)],
	["prop_cmd_dagger", Vector3(0.75, 0, 0.35)], ["prop_tongs", Vector3(-0.6, 0, -0.35)], ["prop_forge_hammer", Vector3(0.3, 0, -0.35)], ["prop_war_horn", Vector3(-0.05, 0.2, -0.6)],
]

func _initialize() -> void:
	g = load("res://main.tscn").instantiate()
	root.add_child(g)

func put(name: String, pos: Vector3, yaw := 0.0) -> Node3D:
	var m: Node3D = HK.mesh(name, 0.012)
	m.position = pos; m.rotation.y = PI + yaw
	g.scene.add_child(m)
	return m

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	var path := "user://shots/props_%s.png" % n
	root.get_viewport().get_texture().get_image().save_png(path)
	print("[shots] ", ProjectSettings.globalize_path(path))

func look(pos: Vector3, target: Vector3, fov := 70.0) -> void:
	if cam == null:
		cam = Camera3D.new(); cam.near = 0.02; cam.far = 200
		root.add_child(cam)
	cam.fov = fov; cam.current = true
	cam.global_position = pos
	cam.look_at(target, Vector3.UP)

func _process(d: float) -> bool:
	t += d
	if step == 0 and t > 1.0:
		g.court.realm.reset(); g.begin(); step = 1; t = 0
	elif step == 1 and t > 1.2:
		g.hud.root.visible = false
		HK = load("res://src/hall.gd")
		for b in BIG: put(b[0], b[1], b[2])
		put("prop_wheel", Vector3(2.5, 1.18, -3.2), 1.2)
		put("prop_greatsword", Vector3(-4.9, 0.95, -2.4))
		put("prop_helm", Vector3(4.9, 1.47, -2.4))
		var bi := put("prop_branding_iron", Vector3(0.4, 0.75, -2.6), 0.5); bi.rotation.z = 0.25
		put("prop_mirror", Vector3(1.9, 1.75, 0.4))
		put("prop_keys", Vector3(1.4, 1.5, 0.4))
		var tb := MeshInstance3D.new(); tb.mesh = BoxMesh.new(); tb.scale = Vector3(2.6, 1.0, 1.6); tb.material_override = HK.lit(); tb.position = Vector3(0, 0.5, 0.4); g.scene.add_child(tb)
		for s in SMALL:
			var m := put(s[0], s[1] + Vector3(0, 1.0, 0.4))
			if s[0] == "prop_war_horn": m.position.y = 1.15
		step = 2; t = 0
	elif step == 2 and t > 0.6:
		look(Vector3(0, 2.3, 3.2), Vector3(0, 0.9, -3.8), 75); step = 3; t = 0
	elif step == 3 and t > 0.5:
		shot("big"); step = 4; t = 0
	elif step == 4 and t > 0.3:
		look(Vector3(0, 1.75, 1.95), Vector3(0, 1.0, 0.45), 60); step = 5; t = 0
	elif step == 5 and t > 0.5:
		shot("small"); step = 6; t = 0
	elif step == 6 and t > 0.5:
		return true
	return false
