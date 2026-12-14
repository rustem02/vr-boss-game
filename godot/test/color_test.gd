extends Node3D
func _ready() -> void:
	var cam := Camera3D.new(); cam.position = Vector3(0, 0, 4); add_child(cam)
	var sm := StandardMaterial3D.new(); sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.albedo_color = Color.html("a040ff")
	var q := MeshInstance3D.new(); q.mesh = QuadMesh.new(); q.material_override = sm; q.position = Vector3(-1.2, 0, 0); add_child(q)
	var sh := Shader.new(); sh.code = "shader_type spatial; render_mode unshaded; uniform vec4 c : source_color; uniform vec4 d; void fragment(){ ALBEDO = UV.x < 0.5 ? c.rgb : d.rgb; }"
	var m2 := ShaderMaterial.new(); m2.shader = sh; m2.set_shader_parameter("c", Color.html("a040ff")); m2.set_shader_parameter("d", Color.html("a040ff"))
	var q2 := MeshInstance3D.new(); q2.mesh = QuadMesh.new(); q2.material_override = m2; q2.position = Vector3(1.2, 0, 0); add_child(q2)
	await get_tree().create_timer(0.3).timeout
	var img := get_viewport().get_texture().get_image()
	print("STD ", img.get_pixel(500, 360).to_html(false), " SRC ", img.get_pixel(760, 360).to_html(false), " RAW ", img.get_pixel(810, 360).to_html(false))
	get_tree().quit()
