extends SceneTree
func _init():
	var m := ToonMat.new({"color": 0xff0000, "transparent": true, "inject": {"uniforms": "uniform float dis = 0.5;", "fragment": "if (fract(v_lp.y*10.0) < dis) discard; c += vec3(0.1);"}})
	var b := BasicMat.new({"color": 0xff0000, "additive": true, "inject": {"fragment": "a *= 0.5;"}})
	var mi := MeshInstance3D.new(); mi.mesh = BoxMesh.new(); mi.material_override = m
	var mi2 := MeshInstance3D.new(); mi2.mesh = BoxMesh.new(); mi2.material_override = b
	root.add_child(mi); root.add_child(mi2)
	await process_frame; await process_frame
	print("INJ_OK")
	quit()
