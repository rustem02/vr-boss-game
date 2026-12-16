## Снимки тронного зала (запускать без --headless): с помоста на ворота (как на референсе), от ворот на трон,
## свод, боковой неф, вид Владыки, лестница. Своя камера: игрока на помост не пускает keepIn.
## godot --path . -s res://test/hall_shots.gd -- [префикс] [время суток]
extends SceneTree

var g
var t := 0.0
var step := 0
var prefix := "hall"
var frames := 0
var fps_acc := 0.0
var cam: Camera3D

## p — глаз, look — куда смотрим
const VIEWS := [
	{"n": "1_dais_to_gate", "p": Vector3(0, 2.7, 10.2), "look": Vector3(0, 2.2, -15)},
	{"n": "2_gate_to_throne", "p": Vector3(0, 1.7, -12.0), "look": Vector3(0, 3.2, 12)},
	{"n": "3_vault", "p": Vector3(0, 1.7, 0.0), "look": Vector3(0, 20, -9)},
	{"n": "4_aisle", "p": Vector3(-3.6, 1.7, 1.5), "look": Vector3(-10.2, 4.5, -5.5)},
	{"n": "5_boss_view", "p": Vector3(0, 1.7, 4.5), "look": Vector3(0, 2.4, -10)},
	{"n": "6_stairs", "p": Vector3(2.4, 1.7, 3.2), "look": Vector3(0, 1.6, 10.5)},
	{"n": "7_throne", "p": Vector3(0, 3.4, 6.2), "look": Vector3(0, 3.6, 12.0)},
	{"n": "8_throne_34", "p": Vector3(-3.2, 3.0, 7.6), "look": Vector3(0, 3.2, 12.2)},
]

var only := ""   # третий аргумент: снять только виды, в имени которых есть эта подстрока

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: prefix = args[0]
	if args.size() > 2: only = args[2]
	g = load("res://main.tscn").instantiate()
	root.add_child(g)

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	var path := "user://shots/%s_%s.png" % [prefix, n]
	root.get_viewport().get_texture().get_image().save_png(path)
	print("[shots] ", ProjectSettings.globalize_path(path))

func look(pos: Vector3, target: Vector3) -> void:
	if cam == null:
		cam = Camera3D.new(); cam.fov = 80; cam.near = 0.05; cam.far = 200
		root.add_child(cam)
	cam.current = true
	cam.global_position = pos
	cam.look_at(target, Vector3.UP)

func _process(d: float) -> bool:
	t += d
	if step >= 1 and step <= VIEWS.size() * 2:
		frames += 1; fps_acc += d
	if step == 0:
		if step == 0 and t > 2.4:
			g.hud.root.visible = false
			# второй аргумент — время суток: morning / court / council / night / siege
			var a := OS.get_cmdline_user_args()
			if a.size() > 1: g.world.setTime(a[1])
		if t > 1.0 and t - d <= 1.0:
			g.court.realm.reset()
			g.begin()
		if t > 2.5:
			step = 1; t = 0
	elif step <= VIEWS.size() * 2:
		var vi := (step - 1) / 2
		var V: Dictionary = VIEWS[vi]
		if only != "" and not (V.n as String).contains(only):
			step += 2; t = 0
			return false
		if step % 2 == 1:
			look(V.p, V.look)
			step += 1; t = 0
		elif t > 0.5:
			shot(V.n)
			step += 1; t = 0
	elif t > 0.3:
		print("[shots] avg frame ms: %.2f" % (fps_acc / maxf(1, frames) * 1000.0))
		return true
	return false
