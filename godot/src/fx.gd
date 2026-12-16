## Порт fx.js. Эффекты: частицы-искры, следы ударов, аниме-вспышки удара, кольца, всплывающий текст.
## API как в JS: FX.new(scene, camera); fx.particles.spawn/burst; fx.screenFlash, impact, ring, text, add, bolt, update;
## поля fade, fadeTarget, flashA, flashDecay, items, scene, camera.
## fx.add(obj, life, update, dispose): update вызывается как update(it, k, dt) — или (it, k), если лямбда
## принимает 2 аргумента; it — Dictionary {obj, t, life, ...}. По окончании obj снимается со сцены и освобождается.
## FX.Trail.new(scene, color, n) — след оружия; FX.Particles — частицы (MAXP = 2500).
class_name FX
extends RefCounted

const MAXP := 2500

## Цвета ShaderMaterial в three пишутся в буфер как есть (без перевода в sRGB) — повторяем это.
const RAW_OUT := """
vec3 fx_s2l(vec3 c) { return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045))); }
vec3 fx_raw(vec3 c) { return OUTPUT_IS_SRGB ? c : fx_s2l(c); }
"""

static var _particle_shader: Shader = null
static var _trail_shader: Shader = null

static func particleShader() -> Shader:
	if _particle_shader: return _particle_shader
	var sh := Shader.new()
	# Размер как gl_PointSize = size * 600 / depth (пиксели), переведённый в метры по текущему вьюпорту.
	sh.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_add;\n" + RAW_OUT + """
varying vec3 vC;
varying float vA;
varying float vK;
void vertex() {
	vC = COLOR.rgb; vA = COLOR.a; vK = INSTANCE_CUSTOM.y;
	vec4 mv = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float d = max(0.1, -mv.z);
	float px = min(INSTANCE_CUSTOM.x * 600.0 / d, 1024.0);
	float s = px * 2.0 * max(1e-4, -mv.z) / (VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]);
	mv.xy += VERTEX.xy * s;
	POSITION = PROJECTION_MATRIX * mv;
}
void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	float a;
	if (vK > 0.5) { // аниме-звёздочка
		float s = max(0.0, 1.0 - abs(u.x * u.y) * 14.0 - length(u) * 0.6);
		a = s * s + (1.0 - smoothstep(0.0, 0.35, length(u)));
	} else { a = 1.0 - smoothstep(0.0, 1.0, length(u)); a *= a; }
	if (a < 0.01) discard;
	ALBEDO = fx_raw(vC * (1.0 + a * 0.6));
	ALPHA = a * vA;
}
"""
	_particle_shader = sh
	return sh

static func trailShader() -> Shader:
	if _trail_shader: return _trail_shader
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_add;\n" + RAW_OUT + """
uniform vec3 c = vec3(1.0);
varying float vA;
void vertex() { vA = COLOR.a; }
void fragment() {
	ALBEDO = fx_raw(c * (1.0 + vA));
	ALPHA = vA * 0.85;
}
"""
	_trail_shader = sh
	return sh

# ---- Vfx.TIME (модуль vfx.gd другого агента): ищем динамически, чтобы fx.gd компилировался и без него ----
static var _vfx = null
static var _time_fallback := {"value": 0.0}
static func _time() -> Dictionary:
	if _vfx == null:
		_vfx = load("res://src/vfx.gd") if ResourceLoader.exists("res://src/vfx.gd") else false
	if _vfx:
		var t = _vfx.get("TIME")
		if t is Dictionary: return t
	return _time_fallback

## Вызов колбэка с тем числом аргументов, которое он принимает (JS спокойно игнорирует лишние)
static func _cb(f, args: Array) -> void:
	if f == null or not (f is Callable) or not (f as Callable).is_valid(): return
	var n := (f as Callable).get_argument_count()
	if n < 0 or n >= args.size(): (f as Callable).callv(args)
	else: (f as Callable).callv(args.slice(0, n))


class Particles extends RefCounted:
	var pos := PackedFloat32Array()
	var col := PackedFloat32Array()
	var size := PackedFloat32Array()
	var alpha := PackedFloat32Array()
	var kind := PackedFloat32Array()
	var vel := PackedFloat32Array()
	var life := PackedFloat32Array()
	var maxLife := PackedFloat32Array()
	var grav := PackedFloat32Array()
	var drag := PackedFloat32Array()
	var size0 := PackedFloat32Array()
	var next := 0
	var points: Points3D
	var mat: ShaderMaterial

	func _init(scene: Node) -> void:
		var M := FX.MAXP
		pos.resize(M * 3); col.resize(M * 3); size.resize(M); alpha.resize(M); kind.resize(M)
		vel.resize(M * 3); life.resize(M); maxLife.resize(M); grav.resize(M); drag.resize(M); size0.resize(M)
		points = Points3D.new(M, null, true, false)
		mat = ShaderMaterial.new(); mat.shader = FX.particleShader()
		points.material_override = mat
		points.renderOrder = 10
		points.name = "particles"
		if scene: scene.add_child(points)

	func spawn(p: Vector3, v: Vector3, color, sz := 0.1, lf := 0.6, opts := {}) -> void:
		var i := next; next = (next + 1) % FX.MAXP
		pos[i * 3] = p.x; pos[i * 3 + 1] = p.y; pos[i * 3 + 2] = p.z
		vel[i * 3] = v.x; vel[i * 3 + 1] = v.y; vel[i * 3 + 2] = v.z
		var c := T3.col(color)
		col[i * 3] = c.r; col[i * 3 + 1] = c.g; col[i * 3 + 2] = c.b
		size[i] = sz; size0[i] = sz
		life[i] = lf; maxLife[i] = lf
		var g = opts.get("grav"); grav[i] = g if g != null else 0.0
		var dr = opts.get("drag"); drag[i] = dr if dr != null else 1.5
		kind[i] = 1.0 if opts.get("star", false) else 0.0
		alpha[i] = 1.0

	func burst(p: Vector3, n, color, speed := 3.0, sz := 0.12, lf := 0.6, opts := {}) -> void:
		var up = opts.get("up", 0.0)
		if up == null or up is bool: up = 0.0
		for k in int(n):
			var v := Vector3(randf() * 2 - 1, randf() * 2 - 1 + float(up), randf() * 2 - 1).normalized() * (speed * (0.3 + randf() * 0.7))
			spawn(p, v, color, sz * (0.6 + randf() * 0.8), lf * (0.6 + randf() * 0.6), opts)

	func update(dt: float) -> void:
		var buf := points.buf
		var cnt := 0
		for i in FX.MAXP:
			if life[i] <= 0: alpha[i] = 0; continue
			life[i] -= dt
			var t := maxf(0.0, life[i] / maxLife[i])
			var d := maxf(0.0, 1 - drag[i] * dt)
			var i3 := i * 3
			vel[i3] *= d; vel[i3 + 2] *= d
			vel[i3 + 1] = vel[i3 + 1] * d - grav[i] * dt
			pos[i3] += vel[i3] * dt
			pos[i3 + 1] += vel[i3 + 1] * dt
			pos[i3 + 2] += vel[i3 + 2] * dt
			alpha[i] = t
			size[i] = size0[i] * (0.4 + 0.6 * t)
			if t <= 0.0: continue
			var o := cnt * 20
			buf[o] = 1; buf[o + 1] = 0; buf[o + 2] = 0; buf[o + 3] = pos[i3]
			buf[o + 4] = 0; buf[o + 5] = 1; buf[o + 6] = 0; buf[o + 7] = pos[i3 + 1]
			buf[o + 8] = 0; buf[o + 9] = 0; buf[o + 10] = 1; buf[o + 11] = pos[i3 + 2]
			buf[o + 12] = col[i3]; buf[o + 13] = col[i3 + 1]; buf[o + 14] = col[i3 + 2]; buf[o + 15] = t
			buf[o + 16] = size[i]; buf[o + 17] = kind[i]; buf[o + 18] = 0; buf[o + 19] = 0
			cnt += 1
		points.buf = buf
		points.commit(cnt)


## След оружия: лента между основанием и кончиком клинка
class Trail extends RefCounted:
	var n := 14
	var base := []
	var tip := []
	var age := []
	var geo: Geo
	var mat: ShaderMaterial
	var mesh: M3
	var active := 0

	func _init(scene: Node, color = 0xd9a8ff, count := 14) -> void:
		n = count
		geo = Geo.new()
		geo.pos.resize(n * 2)
		geo.col.resize(n * 2); geo.col.fill(Color(1, 1, 1, 0))
		for i in n - 1:
			var a := i * 2
			geo.idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
		mat = ShaderMaterial.new(); mat.shader = FX.trailShader()
		setColor(color)
		mesh = M3.new(geo, mat)
		mesh.frustumCulled = false
		mesh.renderOrder = 9
		mesh.noRaycast = true
		mesh.name = "trail"
		if scene: scene.add_child(mesh)

	func setColor(c) -> void:
		var k := T3.col(c)
		mat.set_shader_parameter("c", Vector3(k.r, k.g, k.b))

	func push(b: Vector3, t: Vector3, strength: float) -> void:
		base.push_front(b); tip.push_front(t); age.push_front(strength)
		if base.size() > n: base.pop_back(); tip.pop_back(); age.pop_back()

	func update(dt: float) -> void:
		var P := geo.pos; var A := geo.col
		for i in n:
			if base.is_empty():
				A[i * 2] = Color(1, 1, 1, 0); A[i * 2 + 1] = Color(1, 1, 1, 0); continue
			var b: Vector3 = base[i] if i < base.size() else base[base.size() - 1]
			var t: Vector3 = tip[i] if i < tip.size() else tip[tip.size() - 1]
			var ag := 0.0
			if i < age.size():
				age[i] = float(age[i]) * maxf(0.0, 1 - dt * 5)
				ag = age[i]
			var a := minf(1.0, ag) * (1 - float(i) / n)
			P[i * 2] = b; P[i * 2 + 1] = t
			A[i * 2] = Color(1, 1, 1, a * 0.15); A[i * 2 + 1] = Color(1, 1, 1, a)
		geo.pos = P; geo.col = A
		geo.commit()


static func starTexture(color: String) -> Texture2D:
	return Toon.canvasTex(256, 256, func(c, w, h):
		c.translate(w / 2.0, h / 2.0)
		var spikes := 8
		c.beginPath()
		for i in spikes * 2:
			var r := 26.0 if i % 2 else (124.0 if i % 4 == 0 else 80.0)
			var a := (float(i) / (spikes * 2)) * TAU
			c.lineTo(cos(a) * r, sin(a) * r)
		c.closePath()
		c.fillStyle = color; c.fill()
		c.lineWidth = 10; c.strokeStyle = "#fff"; c.stroke()
		var g = c.createRadialGradient(0, 0, 0, 0, 0, 60)
		g.addColorStop(0, "#fff"); g.addColorStop(1, "rgba(255,255,255,0)")
		c.fillStyle = g; c.beginPath(); c.arc(0, 0, 60, 0, 7); c.fill()
	)

static func ringTexture() -> Texture2D:
	return Toon.canvasTex(256, 256, func(c, w, h):
		var g = c.createRadialGradient(128, 128, 70, 128, 128, 126)
		g.addColorStop(0, "rgba(255,255,255,0)")
		g.addColorStop(0.7, "rgba(255,255,255,1)")
		g.addColorStop(1, "rgba(255,255,255,0)")
		c.fillStyle = g; c.fillRect(0, 0, w, h)
		c.strokeStyle = "rgba(255,255,255,0.9)"; c.lineWidth = 3
		for i in 24:
			var a := float(i) / 24 * TAU
			c.beginPath(); c.moveTo(128 + cos(a) * 92, 128 + sin(a) * 92); c.lineTo(128 + cos(a) * 118, 128 + sin(a) * 118); c.stroke()
	)

static var _plane1: Geo = null
static var _plane2: Geo = null
static var _plane4: Geo = null
## THREE.Sprite: квад 1×1, всегда к камере
static func sprite(mat: Material) -> M3:
	if _plane1 == null: _plane1 = Geo.plane(1, 1)
	var s := M3.new(_plane1, mat)
	s.noRaycast = true
	return s

var scene: Node3D
var camera: Node3D
var particles: Particles
var items := []
var starTex := {}
var textCache := {}   # текст+стиль -> JsCanvas
var ringTex: Texture2D
var flashMat: BasicMat
var flash: M3
var flashA := 0.0
var flashDecay := 3.0
var fadeTarget := 0.0
var fade := 0.0 # затемнение

func _init(sc: Node3D, cam: Node3D) -> void:
	scene = sc; camera = cam
	particles = Particles.new(scene)
	starTex = {"white": starTexture("#fff7c0"), "purple": starTexture("#c070ff"), "gold": starTexture("#ffd040"), "red": starTexture("#ff5050")}
	ringTex = ringTexture()
	# Полноэкранная вспышка (работает и в VR): квад прямо перед камерой
	flashMat = BasicMat.new({"color": 0xffffff, "transparent": true, "opacity": 0.0, "depthTest": false, "depthWrite": false, "renderOrder": 999})
	if _plane4 == null: _plane4 = Geo.plane(4, 4)
	flash = M3.new(_plane4, flashMat)
	flash.position.z = -0.2; flash.renderOrder = 999; flash.frustumCulled = false; flash.noRaycast = true
	flash.visible = false
	flash.name = "screen_flash"
	if camera: camera.add_child(flash)

func screenFlash(color = 0xffffff, a := 0.6, decay := 3.0) -> void:
	flashMat.color = T3.col(color); flashA = maxf(flashA, a); flashDecay = decay

func impact(p: Vector3, kind := "white", size := 0.6) -> void:
	var mat := BasicMat.new({"map": starTex.get(kind, starTex.white), "transparent": true, "depthWrite": false, "additive": true, "billboard": true, "rotation": randf() * 6, "renderOrder": 11})
	var s := sprite(mat)
	s.position = p; s.scale = Vector3.ONE * size * 0.3; s.renderOrder = 11
	scene.add_child(s)
	var upd := func(_it, k):
		s.scale = Vector3.ONE * size * (0.3 + k * 1.2); mat.opacity = 1 - k
	items.append({"obj": s, "t": 0.0, "life": 0.22, "update": upd})

func ring(p: Vector3, color = Toon.PURPLE, radius := 3.0, life := 0.5, y := 0.05) -> void:
	var mat := BasicMat.new({"map": ringTex, "color": color, "transparent": true, "depthWrite": false, "additive": true, "side": T3.DOUBLE, "renderOrder": 8})
	if _plane2 == null: _plane2 = Geo.plane(2, 2)
	var m := M3.new(_plane2, mat)
	m.noRaycast = true
	m.rotation.x = -PI / 2; m.position = Vector3(p.x, y, p.z); m.renderOrder = 8
	scene.add_child(m)
	var upd := func(_it, k):
		m.scale = Vector3.ONE * (0.2 + radius * sqrt(k)); mat.opacity = 1 - k
	items.append({"obj": m, "t": 0.0, "life": life, "update": upd})

## Текст над головой: урон, реплики, выкрики.
## opts: color, stroke, size, life, rise, bubble, font, follow (Node3D), off
func text(p: Vector3, str_in, opts := {}) -> M3:
	var str_ := str(str_in)
	var color: String = opts.get("color", "#ffffff")
	var stroke: String = opts.get("stroke", "#2a0040")
	var size: float = opts.get("size", 0.35)
	var life: float = opts.get("life", 1.0)
	var rise: float = opts.get("rise", 0.8)
	var bubble: bool = opts.get("bubble", false)
	var font: String = opts.get("font", "bold 72px sans-serif")
	# одинаковые надписи («Разрез!», «Крит!») рисуются один раз: холст живёт в кэше, его текстура общая
	var key := "%s|%s|%s|%s|%s" % [str_, color, stroke, font, bubble]
	var cv: JsCanvas = textCache.get(key)
	var cached := cv != null
	if not cached:
		cv = JsCanvas.new(1024 if bubble else 512, 256 if bubble else 128)
		var c: Ctx2D = cv.getContext("2d")
		var w := cv.width; var h := cv.height
		c.font = font; c.textAlign = "center"; c.textBaseline = "middle"
		if bubble:
			var fs := 64
			c.font = "bold %dpx sans-serif" % fs
			while c.measureText(str_).width > w - 120 and fs > 30:
				fs -= 4; c.font = "bold %dpx sans-serif" % fs
			var tw := minf(w - 40, c.measureText(str_).width + 80)
			c.fillStyle = "#fff"; c.strokeStyle = "#201030"; c.lineWidth = 8
			var x0 := (w - tw) / 2.0; var y0 := 30.0; var bh := 160.0
			c.beginPath(); c.roundRect(x0, y0, tw, bh, 60); c.fill(); c.stroke()
			c.beginPath(); c.moveTo(w / 2.0 - 30, y0 + bh - 4); c.lineTo(w / 2.0, h - 6); c.lineTo(w / 2.0 + 30, y0 + bh - 4); c.fill()
			c.fillStyle = "#201030"; c.fillText(str_, w / 2.0, y0 + bh / 2)
		else:
			c.lineWidth = 14; c.strokeStyle = stroke; c.strokeText(str_, w / 2.0, h / 2.0)
			c.fillStyle = color; c.fillText(str_, w / 2.0, h / 2.0)
		cv.update()
		# реплики-пузыри почти не повторяются и крупные (1 МБ) — их не держим; короткие надписи — до 32 (≈8 МБ)
		if not bubble and textCache.size() < 32:
			textCache[key] = cv; cached = true
	var mat := BasicMat.new({"map": cv.texture, "transparent": true, "depthWrite": false, "depthTest": false, "billboard": true, "renderOrder": 20})
	var s := sprite(mat)
	s.renderOrder = 20
	var aspect := 4.0
	s.scale = Vector3(size * aspect, size, 1)
	s.position = p
	scene.add_child(s)
	var y0 := p.y
	var upd := func(it, k):
		var f = it.follow
		if f != null and is_instance_valid(f): s.position = (f as Node3D).position; s.position.y += float(it.off)
		elif f == null: s.position.y = y0 + rise * k
		var pop: float = 0.6 + k * 4 if k < 0.1 else 1.0
		s.scale = Vector3(size * aspect * pop, size * pop, 1)
		mat.opacity = (1 - k) * 4 if k > 0.75 else 1.0
	var disp := func(): if not cached: cv.free_canvas()
	items.append({"obj": s, "t": 0.0, "life": life, "follow": opts.get("follow"), "off": opts.get("off", 0.0), "update": upd, "dispose": disp})
	return s

## Временный объект с функцией обновления
func add(obj: Node, life: float, update = null, dispose = null) -> void:
	if obj.get_parent() != scene: T3.add(scene, obj)
	items.append({"obj": obj, "t": 0.0, "life": life, "update": update, "dispose": dispose})

## Фиолетовая молния между точками
func bolt(points: Array, color = 0xc080ff, width := 0.05, life := 0.25) -> void:
	var pts := []
	for i in points.size() - 1:
		var a: Vector3 = points[i]; var b: Vector3 = points[i + 1]
		var J := minf(0.5, a.distance_to(b) * 0.3)
		var segs := 8
		for s in segs:
			var p := a.lerp(b, float(s) / segs)
			if s > 0: p += Vector3((randf() - 0.5) * J, (randf() - 0.5) * J, (randf() - 0.5) * J)
			pts.append(p)
	pts.append(points[points.size() - 1])
	var curve := CatmullRom.new(pts, false, "catmullrom", 0.1)
	var geo := Geo.tube(curve, pts.size() * 2, width, 5, false)
	var mat := BasicMat.new({"color": color, "transparent": true, "additive": true, "depthWrite": false})
	var core := M3.new(geo, mat)
	core.noRaycast = true
	var geo2 := Geo.tube(curve, pts.size() * 2, width * 0.4, 4, false)
	var core2 := M3.new(geo2, BasicMat.new({"color": 0xffffff}))
	core2.noRaycast = true
	core.add_child(core2)
	var upd := func(_it, k):
		mat.opacity = 1 - k; core2.visible = k < 0.5
	add(core, life, upd)

func update(dt: float) -> void:
	var T := FX._time()
	T.value = float(T.value) + dt
	particles.update(dt)
	for i in range(items.size() - 1, -1, -1):
		var it: Dictionary = items[i]
		it.t += dt
		var k := minf(1.0, it.t / it.life) if it.life > 0 else 1.0
		var o = it.obj
		if o != null and not is_instance_valid(o): o = null
		if o != null: FX._cb(it.get("update"), [it, k, dt])
		if it.t >= it.life or o == null:
			FX._cb(it.get("dispose"), [])
			o = it.obj
			if o != null and is_instance_valid(o):
				T3.detach(o)
				o.queue_free()
			items.remove_at(i)
	flashA = maxf(0.0, flashA - dt * flashDecay)
	fade += (fadeTarget - fade) * minf(1.0, dt * 1.5)
	var a := maxf(flashA, fade)
	if fade > flashA: flashMat.color = T3.col(0x000000)
	flashMat.opacity = a
	flash.visible = a > 0.003
