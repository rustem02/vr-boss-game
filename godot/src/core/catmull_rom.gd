## Аналог THREE.CatmullRomCurve3 (типы 'centripetal', 'chordal', 'catmullrom').
class_name CatmullRom
extends RefCounted

var points: Array
var closed := false
var curve_type := "centripetal"
var tension := 0.5
var _lens := PackedFloat32Array()

func _init(pts: Array = [], is_closed := false, type := "centripetal", t := 0.5) -> void:
	points = pts; closed = is_closed; curve_type = type; tension = t

func get_point(t: float) -> Vector3:
	var l := points.size()
	if l == 0: return Vector3.ZERO
	if l == 1: return points[0]
	var p := (l - (0 if closed else 1)) * t
	var ip := int(floor(p)); var w := p - ip
	if closed:
		ip += 0 if ip > 0 else (int(floor(absf(ip) / l)) + 1) * l
	elif w == 0 and ip == l - 1:
		ip = l - 2; w = 1
	var p0: Vector3; var p3: Vector3
	if closed or ip > 0: p0 = points[(ip - 1) % l]
	else: p0 = (points[0] as Vector3) - (points[1] as Vector3) + (points[0] as Vector3)
	var p1: Vector3 = points[ip % l]; var p2: Vector3 = points[(ip + 1) % l]
	if closed or ip + 2 < l: p3 = points[(ip + 2) % l]
	else: p3 = (points[l - 1] as Vector3) - (points[l - 2] as Vector3) + (points[l - 1] as Vector3)
	if curve_type == "catmullrom":
		return _cubic(p1, p2, tension * (p2 - p0), tension * (p3 - p1), w)
	var pw := 0.25 if curve_type == "centripetal" else 0.5
	var dt0 := pow(p0.distance_squared_to(p1), pw)
	var dt1 := pow(p1.distance_squared_to(p2), pw)
	var dt2 := pow(p2.distance_squared_to(p3), pw)
	if dt1 < 1e-4: dt1 = 1.0
	if dt0 < 1e-4: dt0 = dt1
	if dt2 < 1e-4: dt2 = dt1
	var t1 := ((p1 - p0) / dt0 - (p2 - p0) / (dt0 + dt1) + (p2 - p1) / dt1) * dt1
	var t2 := ((p2 - p1) / dt1 - (p3 - p1) / (dt1 + dt2) + (p3 - p2) / dt2) * dt1
	return _cubic(p1, p2, t1, t2, w)

static func _cubic(x0: Vector3, x1: Vector3, t0: Vector3, t1: Vector3, w: float) -> Vector3:
	var c2 := -3 * x0 + 3 * x1 - 2 * t0 - t1
	var c3 := 2 * x0 - 2 * x1 + t0 + t1
	return x0 + t0 * w + c2 * w * w + c3 * w * w * w

func _lengths() -> void:
	if not _lens.is_empty(): return
	var div := 200
	_lens.resize(div + 1); _lens[0] = 0
	var last := get_point(0)
	for i in range(1, div + 1):
		var p := get_point(float(i) / div)
		_lens[i] = _lens[i - 1] + p.distance_to(last); last = p

## Параметр по длине дуги (как getPointAt)
func u_to_t(u: float) -> float:
	_lengths()
	var n := _lens.size() - 1
	var target := u * _lens[n]
	var lo := 0; var hi := n
	while lo < hi - 1:
		var mid := (lo + hi) / 2
		if _lens[mid] < target: lo = mid
		else: hi = mid
	var seg := _lens[hi] - _lens[lo]
	var f := 0.0 if seg <= 0 else (target - _lens[lo]) / seg
	return (lo + f) / n

func get_point_at(u: float) -> Vector3: return get_point(u_to_t(u))
func get_tangent(u: float) -> Vector3:
	var t := u_to_t(u)
	var a := get_point(maxf(0.0, t - 1e-4)); var b := get_point(minf(1.0, t + 1e-4))
	var d := b - a
	return d.normalized() if d.length_squared() > 0 else Vector3.FORWARD
