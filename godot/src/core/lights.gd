## Глобальный свет и туман (глобальные uniform'ы шейдеров). Цвета: hex sRGB как в three.
class_name Lights
extends RefCounted

static func _gs(n: String, v) -> void: RenderingServer.global_shader_parameter_set(n, v)
static func _lin(c) -> Vector3:
	var k := T3.col(c); return Vector3(k.r, k.g, k.b)

static var cur_hemi := [0x9ea6c6, 0x2a2830, 1.65]          # последние заданные (чтобы вернуть после видов с утёса)
static var cur_dir := [0xfff0e4, 1.45, Vector3(4, 10, 6)]
static func hemi(sky, ground, intensity: float) -> void:
	cur_hemi = [sky, ground, intensity]
	_gs("g_hemi_sky", _lin(sky) * intensity); _gs("g_hemi_ground", _lin(ground) * intensity)
## dir: направление НА источник (как position у DirectionalLight при target в нуле)
static func directional(color, intensity: float, dir: Vector3) -> void:
	cur_dir = [color, intensity, dir]
	_gs("g_dir_col", _lin(color) * intensity); _gs("g_dir_dir", dir.normalized())
static func point(i: int, pos: Vector3, color, intensity: float, distance := 0.0, decay := 2.0) -> void:
	_gs("g_pl%d_pos" % i, pos); _gs("g_pl%d_col" % i, _lin(color) * intensity); _gs("g_pl%d_par" % i, Vector2(distance, decay))
static func point_off(i: int) -> void: _gs("g_pl%d_col" % i, Vector3.ZERO)
static var cur_fog := [0x141626, 12.0, 42.0, true]   # последний заданный туман (чтобы вернуть его после казарм)
static func fog(color, near: float, far: float, on := true) -> void:
	cur_fog = [color, near, far, on]
	var c := T3.col(color)
	_gs("g_fog", Vector4(c.r, c.g, c.b, 1.0 if on else 0.0)); _gs("g_fog_range", Vector2(near, far))
