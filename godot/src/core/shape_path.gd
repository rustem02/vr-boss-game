## Аналог THREE.Shape / THREE.Path: контур из отрезков и кривых для Geo.extrude().
class_name ShapePath
extends RefCounted

var _segs := [] # [type, data...]
var _cur := Vector2.ZERO
var _start := Vector2.ZERO

func moveTo(x: float, y: float) -> ShapePath:
	_cur = Vector2(x, y); _start = _cur
	_segs.append(["m", _cur]); return self
func lineTo(x: float, y: float) -> ShapePath:
	_segs.append(["l", _cur, Vector2(x, y)]); _cur = Vector2(x, y); return self
func quadraticCurveTo(cx: float, cy: float, x: float, y: float) -> ShapePath:
	_segs.append(["q", _cur, Vector2(cx, cy), Vector2(x, y)]); _cur = Vector2(x, y); return self
func bezierCurveTo(c1x: float, c1y: float, c2x: float, c2y: float, x: float, y: float) -> ShapePath:
	_segs.append(["b", _cur, Vector2(c1x, c1y), Vector2(c2x, c2y), Vector2(x, y)]); _cur = Vector2(x, y); return self
func absarc(x: float, y: float, r: float, a0: float, a1: float, cw := false) -> ShapePath:
	_segs.append(["a", Vector2(x, y), r, a0, a1, cw])
	var a := a1
	_cur = Vector2(x + r * cos(a), y + r * sin(a)); return self
func closePath() -> ShapePath:
	if _cur != _start: lineTo(_start.x, _start.y)
	return self

func get_points(div := 12) -> PackedVector2Array:
	var out := PackedVector2Array()
	var add := func(p: Vector2):
		if out.is_empty() or out[out.size() - 1].distance_squared_to(p) > 1e-12: out.append(p)
	for s in _segs:
		match s[0]:
			"m": add.call(s[1])
			"l": add.call(s[1]); add.call(s[2])
			"q":
				for i in div + 1:
					var t := float(i) / div
					add.call((1 - t) * (1 - t) * s[1] + 2 * (1 - t) * t * s[2] + t * t * s[3])
			"b":
				for i in div + 1:
					var t := float(i) / div; var k := 1 - t
					add.call(k * k * k * s[1] + 3 * k * k * t * s[2] + 3 * k * t * t * s[3] + t * t * t * s[4])
			"a":
				var a0: float = s[3]; var a1: float = s[4]; var cw: bool = s[5]
				var d := a1 - a0
				while d < 0: d += TAU
				while d > TAU: d -= TAU
				if d < 1e-6: d = TAU
				if cw: d = -(TAU - d) if d != TAU else -TAU
				var n := div * 2
				for i in n + 1:
					var a := a0 + d * float(i) / n
					add.call(s[1] + Vector2(cos(a), sin(a)) * s[2])
	return out
