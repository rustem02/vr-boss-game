extends SceneTree
func _init():
	await process_frame
	var s = load("res://test/c_scene.gd")
	if s == null or not s.can_instantiate(): print("C_SCENE_LOAD_FAIL"); quit(1); return
	var n := Node3D.new(); n.set_script(s); root.add_child(n)
	create_timer(25).timeout.connect(func(): print("C_TIMEOUT"); quit(2))
