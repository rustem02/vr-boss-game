## Аналог THREE.Group / Object3D: Node3D с userData и порядком поворотов XYZ.
class_name G3
extends Node3D

var userData := {}
var noRaycast := false

func _init(nm := "") -> void:
	rotation_order = EULER_ORDER_XYZ
	if nm != "": name = nm
