## Аналог THREE.Mesh: MeshInstance3D с полями geometry (Geo) и material, как в three.
## Повороты в порядке XYZ (как three.js).
class_name M3
extends MeshInstance3D

var userData := {}
var noRaycast := false      # аналог obj.raycast = () => {}
var frustumCulled := true:
	set(v):
		frustumCulled = v; extra_cull_margin = 0.0 if v else 16000.0
var renderOrder := 0:
	set(v):
		renderOrder = v; sorting_offset = v * 0.05
var castShadow := false
var receiveShadow := false
var geometry: Geo = null:
	set(v):
		geometry = v; mesh = v.mesh() if v else null
var material: Material = null:
	set(v):
		material = v; material_override = v

func _init(geo: Geo = null, mat: Material = null) -> void:
	rotation_order = EULER_ORDER_XYZ
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if geo: geometry = geo
	if mat: material = mat
