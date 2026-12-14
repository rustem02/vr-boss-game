## Аналог THREE.Points: облако спрайтов-квадратов, всегда повёрнутых к камере (MultiMesh).
## var pts := Points3D.new(2000, tex, true)  # макс. число, текстура, аддитивно
## pts.set_point(i, pos, Color(r,g,b,a) линейный, size_m); pts.commit(count)
class_name Points3D
extends MultiMeshInstance3D

var max_count: int
var buf := PackedFloat32Array()
var mat: ShaderMaterial
var userData := {}
var renderOrder := 0:
	set(v): renderOrder = v; sorting_offset = v * 0.05
var frustumCulled := false

func _init(n: int, map: Texture2D = null, additive := true, fog := true, size_mul := 1.0) -> void:
	max_count = n
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var q := QuadMesh.new(); q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = n
	mm.visible_instance_count = 0
	multimesh = mm
	buf.resize(n * 20)
	mat = ShaderMaterial.new()
	mat.shader = MatLib.points_shader(additive, fog)
	if map: mat.set_shader_parameter("map", map); mat.set_shader_parameter("map_premul", 1.0 if map.has_meta("premul") else 0.0)
	mat.set_shader_parameter("size_mul", size_mul)
	material_override = mat
	custom_aabb = AABB(Vector3(-200, -200, -200), Vector3(400, 400, 400))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_point(i: int, p: Vector3, c: Color, size: float) -> void:
	var o := i * 20
	buf[o] = 1; buf[o + 1] = 0; buf[o + 2] = 0; buf[o + 3] = p.x
	buf[o + 4] = 0; buf[o + 5] = 1; buf[o + 6] = 0; buf[o + 7] = p.y
	buf[o + 8] = 0; buf[o + 9] = 0; buf[o + 10] = 1; buf[o + 11] = p.z
	buf[o + 12] = c.r; buf[o + 13] = c.g; buf[o + 14] = c.b; buf[o + 15] = c.a
	buf[o + 16] = size; buf[o + 17] = 0; buf[o + 18] = 0; buf[o + 19] = 0

func commit(count: int) -> void:
	multimesh.buffer = buf
	multimesh.visible_instance_count = mini(count, max_count)
