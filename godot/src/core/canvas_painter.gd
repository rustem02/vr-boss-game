## Рисует команды Ctx2D внутри SubViewport.
class_name CanvasPainter
extends Node2D

var ctx: Ctx2D
static var _fonts := {}

static func get_font(fi: Dictionary) -> Font:
	var key := "%s|%d" % [fi.family, fi.weight]
	if _fonts.has(key): return _fonts[key]
	var f: Font
	if fi.family == "russo":
		f = load("res://assets/fonts/RussoOne.ttf")
	else:
		var v := FontVariation.new()
		v.base_font = load("res://assets/fonts/Rubik.ttf")
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): clampi(fi.weight, 300, 900)}
		f = v
	_fonts[key] = f
	return f

func _draw() -> void:
	if ctx == null: return
	for c in ctx.cmds:
		match c.t:
			"fill": _fill(c)
			"stroke": _stroke(c)
			"text": _text(c)

func _col(style, p: Vector2, xf: Transform2D) -> Color:
	if style is CanvasGrad: return (style as CanvasGrad).at(p, xf) * Color(1, 1, 1, 1)
	return style

func _fill(c: Dictionary) -> void:
	var ga: float = c.ga
	var blur: bool = c.get("blur", false)
	for poly in c.polys:
		var pts: PackedVector2Array = poly.pts
		var tri := Geometry2D.triangulate_polygon(pts)
		if tri.is_empty():
			var hull := Geometry2D.convex_hull(pts)
			if hull.size() < 3: continue
			pts = hull; tri = Geometry2D.triangulate_polygon(pts)
			if tri.is_empty(): continue
		if c.shadow != null: _shadow_fill(pts, tri, c.shadow)
		if c.style is CanvasGrad: _grad_fill(pts, tri, c.style, c.xf, ga)
		else:
			var col: Color = c.style
			if blur: col.a *= 0.85
			var cols := PackedColorArray(); cols.resize(pts.size()); cols.fill(col)
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), tri, pts, cols)

func _shadow_fill(pts: PackedVector2Array, tri: PackedInt32Array, sh: Array) -> void:
	var col: Color = sh[0]; var r: float = sh[1]; var off: Vector2 = sh[2]
	var n := 6
	var cen := Vector2.ZERO
	for p in pts: cen += p
	cen /= pts.size()
	for k in n:
		var g := r * (1.0 - float(k) / n) * 0.6
		var cc := col; cc.a *= 0.22
		var p2 := PackedVector2Array()
		for p in pts:
			var d := (p - cen)
			p2.append(p + off + (d.normalized() * g if d.length() > 0 else Vector2.ZERO))
		var cols := PackedColorArray(); cols.resize(p2.size()); cols.fill(cc)
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), tri, p2, cols)

func _grad_fill(pts: PackedVector2Array, tri: PackedInt32Array, g: CanvasGrad, xf: Transform2D, ga: float) -> void:
	# подразбиение треугольников для плавного градиента
	var bb := Rect2(pts[0], Vector2.ZERO)
	for p in pts: bb = bb.expand(p)
	var maxe := maxf(4.0, maxf(bb.size.x, bb.size.y) / 24.0)
	var out_p := PackedVector2Array(); var out_c := PackedColorArray()
	var stack := []
	for i in range(0, tri.size(), 3): stack.append([pts[tri[i]], pts[tri[i + 1]], pts[tri[i + 2]]])
	var guard := 0
	while not stack.is_empty() and guard < 20000:
		guard += 1
		var t = stack.pop_back()
		var a: Vector2 = t[0]; var b: Vector2 = t[1]; var cc: Vector2 = t[2]
		var lab := a.distance_to(b); var lbc := b.distance_to(cc); var lca := cc.distance_to(a)
		var m := maxf(lab, maxf(lbc, lca))
		if m > maxe:
			if m == lab: var mid := (a + b) * 0.5; stack.append([a, mid, cc]); stack.append([mid, b, cc])
			elif m == lbc: var mid := (b + cc) * 0.5; stack.append([a, b, mid]); stack.append([a, mid, cc])
			else: var mid := (cc + a) * 0.5; stack.append([a, b, mid]); stack.append([mid, b, cc])
			continue
		for p in [a, b, cc]:
			out_p.append(p)
			var col := g.at(p, xf); col.a *= ga
			out_c.append(col)
	var ind := PackedInt32Array(range(out_p.size()))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), ind, out_p, out_c)

func _stroke(c: Dictionary) -> void:
	var w: float = maxf(0.5, c.w)
	for poly in c.polys:
		var pts: PackedVector2Array = poly.pts.duplicate()
		if poly.closed and pts.size() > 2: pts.append(pts[0])
		if c.shadow != null:
			var sc: Color = c.shadow[0]
			for k in 4:
				var cc := sc; cc.a *= 0.25
				draw_polyline(pts, cc, w + c.shadow[1] * (1.0 - k / 4.0), true)
		if c.style is CanvasGrad:
			var cols := PackedColorArray()
			for p in pts: var cc := (c.style as CanvasGrad).at(p, c.xf); cc.a *= c.ga; cols.append(cc)
			draw_polyline_colors(pts, cols, w, true)
		else:
			draw_polyline(pts, c.style, w, true)
			if c.cap == "round" and not poly.closed and pts.size() > 1:
				draw_circle(pts[0], w / 2, c.style, true, -1, true)
				draw_circle(pts[pts.size() - 1], w / 2, c.style, true, -1, true)

func _text(c: Dictionary) -> void:
	var fi: Dictionary = c.font
	var size := int(round(fi.size))
	if size <= 0: return
	var f := get_font(fi)
	var text: String = c.text
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x: float = c.x; var y: float = c.y
	match c.align:
		"center": x -= w / 2
		"right", "end": x -= w
	var asc := f.get_ascent(size); var desc := f.get_descent(size)
	match c.base:
		"middle": y += (asc - desc) / 2 - desc * 0.1
		"top", "hanging": y += asc
		"bottom", "ideographic": y -= desc
	draw_set_transform_matrix(c.xf)
	var col: Color = c.style if not (c.style is CanvasGrad) else (c.style as CanvasGrad).sample(0.5)
	if c.outline > 0:
		draw_string_outline(f, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, int(ceil(c.outline)), col)
	else:
		if c.shadow != null:
			var sc: Color = c.shadow[0]; var r: float = c.shadow[1]
			var steps := 8
			for k in steps:
				var a := TAU * k / steps
				var cc := sc; cc.a *= 0.35
				var off: Vector2 = Vector2(cos(a), sin(a)) * r * 0.35 + c.shadow[2]
				draw_string_outline(f, Vector2(x, y) + off, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, int(max(1.0, r * 0.4)), cc)
		draw_string(f, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	draw_set_transform_matrix(Transform2D.IDENTITY)
