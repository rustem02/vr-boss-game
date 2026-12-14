## Градиент canvas (createLinearGradient / createRadialGradient)
class_name CanvasGrad
extends RefCounted

var radial := false
var p0 := Vector2.ZERO
var p1 := Vector2.ZERO
var r0 := 0.0
var r1 := 0.0
var stops := [] # [[offset, Color(sRGB)]]

func addColorStop(o: float, c) -> void:
	stops.append([o, T3.css(c) if c is String else c])
	stops.sort_custom(func(a, b): return a[0] < b[0])

## Цвет в точке (координаты уже в пространстве пикселей; xf — трансформация на момент fill)
func at(p: Vector2, xf: Transform2D) -> Color:
	var t := 0.0
	var a := xf * p0; var b := xf * p1
	if radial:
		var sc := (xf.x.length() + xf.y.length()) * 0.5
		var R0 := r0 * sc; var R1 := r1 * sc
		var d := p.distance_to(b)
		t = (d - R0) / maxf(1e-5, R1 - R0)
	else:
		var ab := b - a
		t = (p - a).dot(ab) / maxf(1e-9, ab.length_squared())
	return sample(t)

func sample(t: float) -> Color:
	if stops.is_empty(): return Color(0, 0, 0, 0)
	t = clampf(t, 0, 1)
	if t <= stops[0][0]: return stops[0][1]
	for i in range(1, stops.size()):
		if t <= stops[i][0]:
			var a = stops[i - 1]; var b = stops[i]
			var k: float = (t - a[0]) / maxf(1e-9, b[0] - a[0])
			return (a[1] as Color).lerp(b[1], k)
	return stops[stops.size() - 1][1]
