## Аналог CanvasRenderingContext2D: записывает команды, их рисует CanvasPainter.
class_name Ctx2D
extends RefCounted

var canvas # JsCanvas
var cmds := []
var fillStyle = "#000"
var strokeStyle = "#000"
var lineWidth := 1.0
var lineCap := "butt"
var lineJoin := "miter"
var globalAlpha := 1.0
var globalCompositeOperation := "source-over"
var font := "10px sans-serif"
var textAlign := "start"
var textBaseline := "alphabetic"
var shadowBlur := 0.0
var shadowColor = "rgba(0,0,0,0)"
var shadowOffsetX := 0.0
var shadowOffsetY := 0.0
var filter := "none"
var imageSmoothingEnabled := true
var xf := Transform2D.IDENTITY
var _stack := []
var _path := [] # [{pts: PackedVector2Array, closed: bool}]
var _cur = null

func _init(c = null) -> void: canvas = c

# ---------- состояние ----------
func save() -> void:
	_stack.append([fillStyle, strokeStyle, lineWidth, lineCap, lineJoin, globalAlpha, globalCompositeOperation, font, textAlign, textBaseline, shadowBlur, shadowColor, filter, xf, shadowOffsetX, shadowOffsetY])
func restore() -> void:
	if _stack.is_empty(): return
	var s = _stack.pop_back()
	fillStyle = s[0]; strokeStyle = s[1]; lineWidth = s[2]; lineCap = s[3]; lineJoin = s[4]; globalAlpha = s[5]
	globalCompositeOperation = s[6]; font = s[7]; textAlign = s[8]; textBaseline = s[9]; shadowBlur = s[10]; shadowColor = s[11]; filter = s[12]; xf = s[13]
	shadowOffsetX = s[14]; shadowOffsetY = s[15]
func translate(x: float, y: float) -> void: xf = xf * Transform2D(0.0, Vector2(x, y))
func rotate(a: float) -> void: xf = xf * Transform2D(a, Vector2.ZERO)
func scale(x: float, y: float) -> void: xf = xf * Transform2D(Vector2(x, 0), Vector2(0, y), Vector2.ZERO)
func setTransform(a: float, b: float, c: float, d: float, e: float, f: float) -> void: xf = Transform2D(Vector2(a, b), Vector2(c, d), Vector2(e, f))
func resetTransform() -> void: xf = Transform2D.IDENTITY
func setLineDash(_a) -> void: pass

func createLinearGradient(x0: float, y0: float, x1: float, y1: float) -> CanvasGrad:
	var g := CanvasGrad.new(); g.p0 = Vector2(x0, y0); g.p1 = Vector2(x1, y1); return g
func createRadialGradient(x0: float, y0: float, r0: float, x1: float, y1: float, r1: float) -> CanvasGrad:
	var g := CanvasGrad.new(); g.radial = true; g.p0 = Vector2(x0, y0); g.p1 = Vector2(x1, y1); g.r0 = r0; g.r1 = r1; return g

# ---------- путь ----------
func beginPath() -> void: _path = []; _cur = null
func _sub() -> Dictionary:
	if _cur == null:
		_cur = {"pts": PackedVector2Array(), "closed": false}; _path.append(_cur)
	return _cur
func moveTo(x: float, y: float) -> void:
	_cur = {"pts": PackedVector2Array([xf * Vector2(x, y)]), "closed": false}; _path.append(_cur)
func lineTo(x: float, y: float) -> void: _sub().pts.append(xf * Vector2(x, y))
func closePath() -> void:
	if _cur != null:
		_cur.closed = true
		var p: PackedVector2Array = _cur.pts
		_cur = {"pts": PackedVector2Array([p[0]]) if p.size() > 0 else PackedVector2Array(), "closed": false}; _path.append(_cur)
func _last_local() -> Vector2:
	var s := _sub()
	if s.pts.is_empty(): return Vector2.ZERO
	return xf.affine_inverse() * s.pts[s.pts.size() - 1]
func quadraticCurveTo(cx: float, cy: float, x: float, y: float) -> void:
	var a := _last_local(); var c := Vector2(cx, cy); var b := Vector2(x, y)
	for i in range(1, 17):
		var t := i / 16.0
		_sub().pts.append(xf * ((1 - t) * (1 - t) * a + 2 * (1 - t) * t * c + t * t * b))
func bezierCurveTo(c1x: float, c1y: float, c2x: float, c2y: float, x: float, y: float) -> void:
	var a := _last_local(); var c1 := Vector2(c1x, c1y); var c2 := Vector2(c2x, c2y); var b := Vector2(x, y)
	for i in range(1, 21):
		var t := i / 20.0; var k := 1 - t
		_sub().pts.append(xf * (k * k * k * a + 3 * k * k * t * c1 + 3 * k * t * t * c2 + t * t * t * b))
func arc(x: float, y: float, r: float, a0: float, a1: float, ccw := false) -> void:
	ellipse(x, y, r, r, 0.0, a0, a1, ccw)
func ellipse(x: float, y: float, rx: float, ry: float, rot: float, a0: float, a1: float, ccw := false) -> void:
	var d := a1 - a0
	if not ccw:
		if d >= TAU: d = TAU
		else: d = fposmod(d, TAU)
	else:
		if -d >= TAU: d = -TAU
		else: d = -fposmod(-d, TAU)
	var sc := maxf(xf.x.length(), xf.y.length()) * maxf(rx, ry)
	var n := clampi(int(absf(d) / TAU * maxf(16.0, sc * 0.8)), 4, 96)
	var cr := cos(rot); var sr := sin(rot)
	var s := _sub()
	for i in n + 1:
		var a := a0 + d * float(i) / n
		var px := cos(a) * rx; var py := sin(a) * ry
		s.pts.append(xf * Vector2(x + px * cr - py * sr, y + px * sr + py * cr))
func rect(x: float, y: float, w: float, h: float) -> void:
	moveTo(x, y); lineTo(x + w, y); lineTo(x + w, y + h); lineTo(x, y + h); closePath()
func roundRect(x: float, y: float, w: float, h: float, r = 0.0) -> void:
	var rr: float = r[0] if r is Array else float(r)
	rr = minf(rr, minf(absf(w), absf(h)) / 2)
	if rr <= 0: rect(x, y, w, h); return
	moveTo(x + rr, y)
	lineTo(x + w - rr, y); arc(x + w - rr, y + rr, rr, -PI / 2, 0)
	lineTo(x + w, y + h - rr); arc(x + w - rr, y + h - rr, rr, 0, PI / 2)
	lineTo(x + rr, y + h); arc(x + rr, y + h - rr, rr, PI / 2, PI)
	lineTo(x, y + rr); arc(x + rr, y + rr, rr, PI, PI * 1.5)
	closePath()

# ---------- рисование ----------
func _style(s, a: float) -> Variant:
	if s is CanvasGrad: return s
	var c: Color = T3.css(s) if s is String else (s if s is Color else Color.WHITE)
	c.a *= a
	return c
func _shadow() -> Variant:
	if shadowBlur <= 0: return null
	var c: Color = T3.css(shadowColor) if shadowColor is String else shadowColor
	if c.a <= 0: return null
	c.a *= globalAlpha
	return [c, shadowBlur * (xf.x.length() + xf.y.length()) * 0.5, Vector2(shadowOffsetX, shadowOffsetY)]
func _polys(only_closed := false) -> Array:
	var r := []
	for s in _path:
		if s.pts.size() >= (3 if only_closed else 2): r.append({"pts": s.pts, "closed": s.closed})
	return r
func fill() -> void:
	cmds.append({"t": "fill", "polys": _polys(true), "style": _style(fillStyle, globalAlpha), "ga": globalAlpha, "xf": xf, "shadow": _shadow(), "add": globalCompositeOperation == "lighter", "blur": filter != "none"})
func stroke() -> void:
	cmds.append({"t": "stroke", "polys": _polys(), "style": _style(strokeStyle, globalAlpha), "ga": globalAlpha, "xf": xf, "w": lineWidth * (xf.x.length() + xf.y.length()) * 0.5, "cap": lineCap, "shadow": _shadow(), "add": globalCompositeOperation == "lighter"})
func fillRect(x: float, y: float, w: float, h: float) -> void:
	var p := PackedVector2Array([xf * Vector2(x, y), xf * Vector2(x + w, y), xf * Vector2(x + w, y + h), xf * Vector2(x, y + h)])
	cmds.append({"t": "fill", "polys": [{"pts": p, "closed": true}], "style": _style(fillStyle, globalAlpha), "ga": globalAlpha, "xf": xf, "shadow": _shadow(), "add": globalCompositeOperation == "lighter", "blur": filter != "none"})
func strokeRect(x: float, y: float, w: float, h: float) -> void:
	var p := PackedVector2Array([xf * Vector2(x, y), xf * Vector2(x + w, y), xf * Vector2(x + w, y + h), xf * Vector2(x, y + h)])
	cmds.append({"t": "stroke", "polys": [{"pts": p, "closed": true}], "style": _style(strokeStyle, globalAlpha), "ga": globalAlpha, "xf": xf, "w": lineWidth, "cap": lineCap, "shadow": _shadow(), "add": false})
func clearRect(x: float, y: float, w: float, h: float) -> void:
	if canvas and x <= 0 and y <= 0 and x + w >= canvas.width and y + h >= canvas.height and xf == Transform2D.IDENTITY:
		cmds.clear()
	else:
		var p := PackedVector2Array([xf * Vector2(x, y), xf * Vector2(x + w, y), xf * Vector2(x + w, y + h), xf * Vector2(x, y + h)])
		cmds.append({"t": "clear", "pts": p})

func _font_info() -> Dictionary:
	var f := font
	var size := 10.0
	var re := RegEx.create_from_string("([0-9.]+)px")
	var m := re.search(f)
	if m: size = float(m.get_string(1))
	var w := 400
	var re2 := RegEx.create_from_string("(^|\\s)([1-9]00)(\\s|$)")
	var m2 := re2.search(f)
	if m2: w = int(m2.get_string(2))
	if f.find("bold") >= 0: w = 700
	var fam := "rubik"
	if f.to_lower().find("russo") >= 0: fam = "russo"
	return {"size": size, "weight": w, "family": fam}
## maxWidth как в браузере: слишком длинная строка сжимается по горизонтали
func _fit_xf(text, x: float, maxw) -> Transform2D:
	if maxw == null or float(maxw) <= 0: return xf
	var w: float = measureText(text).width
	if w <= float(maxw): return xf
	var s := float(maxw) / w
	return xf * Transform2D(0.0, Vector2(s, 1), 0.0, Vector2(x - s * x, 0))
func fillText(text, x: float, y: float, maxw = null) -> void:
	cmds.append({"t": "text", "text": str(text), "x": x, "y": y, "font": _font_info(), "align": textAlign, "base": textBaseline, "style": _style(fillStyle, globalAlpha), "xf": _fit_xf(text, x, maxw), "shadow": _shadow(), "outline": 0.0})
func strokeText(text, x: float, y: float, maxw = null) -> void:
	cmds.append({"t": "text", "text": str(text), "x": x, "y": y, "font": _font_info(), "align": textAlign, "base": textBaseline, "style": _style(strokeStyle, globalAlpha), "xf": _fit_xf(text, x, maxw), "shadow": null, "outline": lineWidth})
func measureText(text) -> Dictionary:
	var fi := _font_info()
	var fnt := CanvasPainter.get_font(fi)
	var w := fnt.get_string_size(str(text), HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(fi.size))).x
	return {"width": w, "actualBoundingBoxAscent": fnt.get_ascent(int(fi.size)), "actualBoundingBoxDescent": fnt.get_descent(int(fi.size))}
func drawImage(_img, _a = 0, _b = 0, _c = null, _d = null) -> void: pass
