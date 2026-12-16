## Прогрев шейдеров на старте.
## Шейдер в Compatibility (GLES3) компилируется при первой отрисовке. На Quest (Adreno) это десятки мс:
## если обломки, следы или вспышка впервые появятся посреди боя — в шлеме будет рывок.
## Здесь каждый известный шейдер один раз рисуется на крошечном треугольнике перед камерой (меньше пикселя),
## пока игрок в меню, — и потом в бою компилировать уже нечего.
extends RefCounted

const FRAMES := 3

static func run(game) -> void:
	_precreate(game)
	var holder := Node3D.new()
	holder.name = "ShaderWarmup"
	holder.position = Vector3(0, 0, -0.5)
	game.camera.add_child(holder)
	var tri := _tiny_tri()
	var shaders := {}
	for sh in MatLib._cache.values():
		if sh is Shader: shaders[sh] = true
	for sh in [FX.particleShader(), FX.trailShader()]:
		if sh != null: shaders[sh] = true
	for sh in shaders:
		var m := MeshInstance3D.new()
		m.mesh = tri
		var mat := ShaderMaterial.new(); mat.shader = sh
		m.material_override = mat
		m.extra_cull_margin = 1.0
		holder.add_child(m)
	# те же материалы, что у обломков и следов (у них свои параметры, но шейдеры уже в списке)
	var tree: SceneTree = game.get_tree()
	for i in FRAMES: await tree.process_frame
	holder.queue_free()
	print("[warmup] shaders: %d" % shaders.size())

## Материалы, которые иначе впервые создаются только в бою: создаём заранее, чтобы их шейдеры попали в кэш.
static func _precreate(game) -> void:
	for k in Destruct.MATS: Destruct.shardMat(k)
	Destruct.markMats()
	Toon.outlineMat(0.01)
	AdvModels.warm()   # модели авантюристов из VRoid: загрузка, контур и их варианты тун-шейдера
	Hands.mats()       # руки Повелителя из GLB: их тун-шейдер со свечением трещин и контур
	var opts := [
		{"transparent": true, "depthWrite": false, "additive": true, "billboard": true, "rotation": 0.0, "renderOrder": 11},   # fx.impact
		{"transparent": true, "depthWrite": false, "additive": true, "side": T3.DOUBLE, "renderOrder": 8},                    # fx.ring
		{"transparent": true, "depthWrite": false, "depthTest": false, "billboard": true, "renderOrder": 20},                 # fx.text
		{"color": 0xc080ff, "transparent": true, "additive": true, "depthWrite": false},                                      # fx.bolt
		{"color": 0xffffff},
	]
	for o in opts: BasicMat.new(o)
	# частые надписи — сразу в кэш текстур, чтобы первый разрез не рисовал холст
	for s in ["Разрез!"]:
		var n: Node3D = game.fx.text(Vector3(0, -50, 0), s, {"color": "#ffd0ff", "size": 0.16, "life": 0.01})
		if n: n.visible = false

static func _tiny_tri() -> ArrayMesh:
	var e := 0.0005
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-e, -e, 0), Vector3(e, -e, 0), Vector3(0, e, 0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)])
	arr[Mesh.ARRAY_COLOR] = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 0)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1)])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
