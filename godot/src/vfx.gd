## Порт vfx.js: спецэффекты магии — энергетические сферы, руны, вихрь заряда, слоистый луч, взрывы.
## Всё на дешёвых шейдерах (без постобработки), чтобы держать 72-90 кадров на Quest.
##
## Отличия от JS:
## - Материалы energyMat/beam — ShaderMaterial; uniform'ы ставятся через
##   `mat.set_shader_parameter("uPower", v)` (или Vfx.setPower(mat, v)) вместо `mat.uniforms.uPower.value = v`.
## - Общее время шейдеров: `Vfx.TIME.value` (FX.update делает `Vfx.TIME.value += dt`, как в JS).
##   Значение каждый кадр копируется в глобальный uniform `vfx_time` служебным узлом VfxTimeSync
##   (создаётся сам при первом материале).
## - Beam.set(...) → Beam.set_beam(...) (в GDScript нельзя переопределить Object.set).
## - Шейдеры three.js (ShaderMaterial без colorspace_fragment) писали цвет в буфер «как есть», без
##   перевода linear→sRGB. Чтобы сохранить тот же насыщенный фиолетовый вид, наши шейдеры выводят
##   raw(c) = c как готовое к экрану значение (при линейном выходе — s2l(c)).
class_name Vfx
extends RefCounted

static var TIME := {"value": 0.0}   # общее время для всех шейдеров

const PURPLE := 0xa040ff
const RUNES := "ᚠᚢᚦᚨᚱᚲᚷᚹᚺᚾᛁᛃᛇᛈᛉᛊᛏᛒᛖᛗᛚᛜᛞᛟ"

static var _time_ready := false
static var _shaders := {}
static var runeTex: Texture2D = null
static var glowTex: Texture2D = null
static var streakTex: Texture2D = null
static var _plane_cache := {}
static var _sphere_geo: Geo = null
static var _pillar_geo: Geo = null
static var _beam_cyl: Geo = null
static var _helix_geo: Geo = null
static var _arena_s = null

# ---------- время шейдеров ----------
class _TimeSync extends Node:
	func _ready() -> void: process_mode = Node.PROCESS_MODE_ALWAYS
	func _process(_d: float) -> void:
		RenderingServer.global_shader_parameter_set(&"vfx_time", float(Vfx.TIME.value))

static func _ensure_time() -> void:
	if _time_ready: return
	_time_ready = true
	RenderingServer.global_shader_parameter_add(&"vfx_time", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root and not tree.root.has_node("VfxTimeSync"):
		var n := _TimeSync.new(); n.name = "VfxTimeSync"
		tree.root.add_child.call_deferred(n)

## Принудительно отправить TIME в шейдеры (если нужно в этом же кадре).
static func syncTime() -> void:
	_ensure_time()
	RenderingServer.global_shader_parameter_set(&"vfx_time", float(TIME.value))

const _RAW := """
vec3 raw(vec3 c) { c = clamp(c, vec3(0.0), vec3(1.0)); return OUTPUT_IS_SRGB ? c : s2l(c); }
global uniform float vfx_time;
"""

# ---------- энергетический материал: френель + бегущие разводы ----------
static func _energy_shader(side: int) -> Shader:
	var key := "energy%d" % side
	if _shaders.has(key): return _shaders[key]
	var cull: String = ["cull_back", "cull_front", "cull_disabled"][clampi(side, 0, 2)]
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never, shadows_disabled, specular_disabled, fog_disabled, " + cull + ";\n" + MatLib.GLOBALS + _RAW + """
uniform vec3 uColor = vec3(0.35, 0.05, 1.0);
uniform vec3 uHot = vec3(1.0, 0.8, 1.0);
uniform float uPower = 1.0;
uniform float uRim = 1.6;
uniform float uSpeed = 1.5;
varying vec3 vP;
float h(vec3 p){ return fract(sin(dot(p, vec3(12.9898,78.233,45.164))) * 43758.5453); }
float n3(vec3 p){ vec3 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),
	           mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z); }
void vertex() { vP = VERTEX; }
void fragment() {
	float fr = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), uRim);
	vec3 q = normalize(vP) * 3.0;
	float t = vfx_time * uSpeed;
	float s = n3(q + vec3(t, -t*0.7, t*0.4)) * 0.6 + n3(q*2.3 - vec3(t*1.3)) * 0.4;
	float veins = smoothstep(0.55, 0.62, s) - smoothstep(0.62, 0.75, s);
	vec3 c = mix(uColor, uHot, clamp(fr*1.2 + veins, 0.0, 1.0));
	float a = clamp(fr * 1.3 + veins * 0.9 + 0.12, 0.0, 1.0) * uPower;
	ALBEDO = raw(c * (1.0 + veins));
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
	_shaders[key] = sh
	return sh

static func _v3c(c) -> Vector3:
	var k := T3.col(c); return Vector3(k.r, k.g, k.b)

## energyMat(color, hot, {power, rim, speed, side}) — аддитивный «энергетический» материал.
static func energyMat(color = PURPLE, hot = 0xffe8ff, o := {}) -> ShaderMaterial:
	_ensure_time()
	var m := ShaderMaterial.new()
	m.shader = _energy_shader(int(o.get("side", T3.FRONT)))
	m.set_shader_parameter("uColor", _v3c(color))
	m.set_shader_parameter("uHot", _v3c(hot))
	m.set_shader_parameter("uPower", float(o.get("power", 1.0)))
	m.set_shader_parameter("uRim", float(o.get("rim", 1.6)))
	m.set_shader_parameter("uSpeed", float(o.get("speed", 1.5)))
	return m

## Аналог `mat.uniforms.uPower.value = v`
static func setPower(mat, v: float) -> void:
	if mat is ShaderMaterial: (mat as ShaderMaterial).set_shader_parameter("uPower", v)

# ---------- текстуры ----------
static func textures() -> void:
	if runeTex: return
	runeTex = Toon.canvasTex(256, 256, func(c, _w, _h):
		c.translate(128, 128); c.strokeStyle = "#fff"; c.fillStyle = "#fff"
		c.lineWidth = 5; c.beginPath(); c.arc(0, 0, 120, 0, 7); c.stroke()
		c.lineWidth = 3; c.beginPath(); c.arc(0, 0, 92, 0, 7); c.stroke()
		c.lineWidth = 2; c.beginPath(); c.arc(0, 0, 60, 0, 7); c.stroke()
		# шестиконечная звезда
		c.lineWidth = 3; c.beginPath()
		for i in 7:
			var a := i * PI * 2 / 3 - PI / 2
			if i: c.lineTo(cos(a) * 88, sin(a) * 88)
			else: c.moveTo(cos(a) * 88, sin(a) * 88)
		c.stroke()
		c.beginPath()
		for i in 7:
			var a := i * PI * 2 / 3 + PI / 2
			if i: c.lineTo(cos(a) * 88, sin(a) * 88)
			else: c.moveTo(cos(a) * 88, sin(a) * 88)
		c.stroke()
		c.font = "bold 22px serif"; c.textAlign = "center"; c.textBaseline = "middle"
		for i in 16:
			var a := i / 16.0 * PI * 2
			c.save(); c.rotate(a); c.fillText(RUNES[i % RUNES.length()], 0, -106); c.restore()
	)
	glowTex = Toon.canvasTex(128, 128, func(c, _w, _h):
		var g = c.createRadialGradient(64, 64, 0, 64, 64, 64)
		g.addColorStop(0, "rgba(255,255,255,1)"); g.addColorStop(0.25, "rgba(255,255,255,0.6)"); g.addColorStop(1, "rgba(255,255,255,0)")
		c.fillStyle = g; c.fillRect(0, 0, 128, 128)
	)
	# полосы для луча: бегут вдоль, повторяются по V
	streakTex = Toon.canvasTex(64, 256, func(c, w, h):
		c.fillStyle = "#000"; c.fillRect(0, 0, w, h)
		for i in 26:
			var x: float = randf() * w; var y: float = randf() * h; var l := 20 + randf() * 70; var a := 0.3 + randf() * 0.7
			var g = c.createLinearGradient(0, y, 0, y + l)
			g.addColorStop(0, "rgba(255,255,255,0)"); g.addColorStop(0.5, "rgba(255,255,255,%s)" % a); g.addColorStop(1, "rgba(255,255,255,0)")
			c.fillStyle = g; c.fillRect(x, y, 2 + randf() * 5, l)
	)

static func runeTexture() -> Texture2D:
	textures(); return runeTex

static func _plane(size: float) -> Geo:
	if not _plane_cache.has(size): _plane_cache[size] = Geo.plane(size, size)
	return _plane_cache[size]

static func runeCircle(radius: float, color = 0xd090ff, opacity := 0.9) -> M3:
	textures()
	var m := M3.new(_plane(radius * 2), BasicMat.new({"map": runeTex, "color": color, "transparent": true, "opacity": opacity, "additive": true, "depthWrite": false, "side": T3.DOUBLE}))
	m.renderOrder = 9
	return m

## Спрайт-свечение (THREE.Sprite): квад 1x1, всегда повёрнут к камере. scale = size.
static func glowSprite(size: float, color = PURPLE, opacity := 1.0) -> M3:
	textures()
	var s := M3.new(_plane(1.0), BasicMat.new({"map": glowTex, "color": color, "transparent": true, "opacity": opacity, "additive": true, "depthWrite": false, "billboard": true, "side": T3.DOUBLE}))
	s.scale = Vector3.ONE * size; s.renderOrder = 10
	s.frustumCulled = false
	return s

# ---------- сфера заряда (в ладони и общая двуручная) ----------
static var _orb_geos := {}
static func _sph(r: float, ws: int, hs: int) -> Geo:
	var k := "%s|%d|%d" % [r, ws, hs]
	if not _orb_geos.has(k): _orb_geos[k] = Geo.sphere(r, ws, hs)
	return _orb_geos[k]

static func chargeOrb(r: float, big := false) -> G3:
	var g := G3.new("chargeOrb")
	var core := M3.new(_sph(r * 0.55, 12, 8), BasicMat.new({"color": 0xffffff}))
	var shell := M3.new(_sph(r, 18, 12), energyMat(PURPLE, 0xffe0ff, {"rim": 1.4, "speed": 2.2}))
	var outer := M3.new(_sph(r * 1.7, 16, 10), energyMat(0x6a20c0, 0xd090ff, {"rim": 2.6, "speed": -1.2, "power": 0.7}))
	var glow := glowSprite(r * 7, PURPLE, 0.55)
	g.add_child(core); g.add_child(shell); g.add_child(outer); g.add_child(glow)
	var rings := []
	if big:
		for i in 2:
			var c := runeCircle(r * (2.0 + i * 0.8), 0xff9cff if i else 0xc080ff, 0.8)
			g.add_child(c); rings.append(c)
	else:
		var ring := M3.new(Geo.torus(r * 1.45, r * 0.06, 4, 28), BasicMat.new({"color": 0xf0c8ff, "transparent": true, "opacity": 0.8, "additive": true, "depthWrite": false}))
		g.add_child(ring); rings.append(ring)
	g.userData = {"core": core, "shell": shell, "outer": outer, "glow": glow, "rings": rings, "halo": outer, "big": big}
	return g

## k — заряд 0..1 (1 = полностью заряжен), t — время, camera — чтобы руны большой сферы смотрели на игрока
static func animateOrb(o: Node3D, k: float, t: float, camera = null) -> void:
	var U: Dictionary = o.userData
	setPower(U.shell.material, 0.6 + 0.6 * k)
	setPower(U.outer.material, 0.35 + 0.65 * k)
	U.glow.material.opacity = 0.3 + 0.6 * k
	U.core.scale = Vector3.ONE * (0.7 + 0.5 * k + (sin(t * 40) * 0.12 if k >= 1 else 0.0))
	if U.big:
		# руны всегда смотрят на игрока и крутятся в разные стороны
		for i in U.rings.size():
			var R: M3 = U.rings[i]
			if camera: R.quaternion = o.quaternion.inverse() * T3.world_quat(camera)
			R.quaternion = R.quaternion * Quaternion(Vector3.BACK, (-1.0 if i else 1.0) * t * (0.8 + k * 2.5))
			R.material.opacity = (0.25 + 0.65 * k) * (0.85 + sin(t * 20) * 0.15 if k >= 1 else 1.0)
			R.scale = Vector3.ONE * (0.4 + 0.6 * k)
	else:
		var R: M3 = U.rings[0]
		R.rotation.x = t * 2.3; R.rotation.y = t * 1.7
		R.material.opacity = 0.3 + 0.6 * k

# ---------- взрыв: вспышка, ударная сфера, столб света, кольцо ----------
## o: {color, sphere, life, flash, pillar, height, sparks, star}
static func explosion(fx, p: Vector3, radius: float, o := {}) -> void:
	textures()
	var color = o.get("color", PURPLE)
	var P = fx.particles
	var life: float = o.get("life", 0.55)
	var flash: float = o.get("flash", 1.0)
	# ударная сфера
	if o.get("sphere", true) != false:
		if _sphere_geo == null: _sphere_geo = Geo.sphere(1, 20, 12)
		var sph := M3.new(_sphere_geo, energyMat(color, 0xffffff, {"rim": 1.1, "speed": 3}))
		sph.position = p
		fx.add(sph, life, func(_it, k, _dt = 0.0):
			sph.scale = Vector3.ONE * (0.2 + radius * pow(k, 0.45))
			setPower(sph.material, (1 - k) * 1.4), func(): pass)
	# вспышка
	var fl := glowSprite(radius * 2.2, 0xffffff, flash); fl.position = p
	fx.add(fl, 0.3, func(_it, k, _dt = 0.0):
		fl.material.opacity = flash * (1 - k)
		fl.scale = Vector3.ONE * (radius * (1.4 + k * 1.6)), func(): pass)
	var fl2 := glowSprite(radius * 3, color, 0.8); fl2.position = p
	fx.add(fl2, 0.6, func(_it, k, _dt = 0.0): fl2.material.opacity = 0.8 * (1 - k), func(): pass)
	# столб света
	if o.get("pillar", true) != false:
		if _pillar_geo == null:
			_pillar_geo = Geo.cylinder(1, 1, 1, 12, 1, true); _pillar_geo.translate(0, 0.5, 0)
		var col := M3.new(_pillar_geo, energyMat(color, 0xffffff, {"rim": 0.8, "speed": 4, "side": T3.DOUBLE}))
		col.position = Vector3(p.x, maxf(0, p.y - 0.4), p.z)
		var H: float = o.get("height", radius * 3)
		fx.add(col, 0.5, func(_it, k, _dt = 0.0):
			var w: float = radius * 0.35 * (1 - k * 0.7)
			col.scale = Vector3(w, maxf(1e-4, H * minf(1, k * 4)), w)
			setPower(col.material, 1 - k), func(): pass)
	# кольца по земле
	if p.y < 1.5:
		fx.ring(p, color, radius * 1.3, 0.45); fx.ring(p, 0xffffff, radius * 0.8, 0.3)
	# искры и звёзды
	var sparks: int = o.get("sparks", 50)
	P.burst(p, sparks, color, radius * 3, 0.16, 0.7, {"star": true, "up": 0.6})
	P.burst(p, roundi(sparks * 0.5), 0xffffff, radius * 4, 0.09, 0.45, {"grav": 6})
	if o.get("star", true) != false: fx.impact(p, "purple", radius * 1.5)

# ---------- слоистый луч ----------
static func _beamCyl() -> Geo:
	if _beam_cyl == null:
		_beam_cyl = Geo.cylinder(1, 1, 1, 14, 1, true); _beam_cyl.translate(0, 0.5, 0); _beam_cyl.rotateX(PI / 2)
	return _beam_cyl

static func _beam_shader() -> Shader:
	if _shaders.has("beam"): return _shaders["beam"]
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;\n" + MatLib.GLOBALS + _RAW + """
uniform vec3 uColor = vec3(1.0);
uniform float uPower = 1.0;
uniform sampler2D uTex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform float uScroll = 1.0;
uniform float uLen = 20.0;
void fragment() {
	float fr = abs(dot(normalize(NORMAL), normalize(VIEW)));          // центр луча ярче краёв
	vec2 vUv = vec2(UV.x, 1.0 - UV.y);
	float s = s2l(texture(uTex, vec2(vUv.x*2.0, vUv.y*uLen*0.25 - vfx_time*uScroll)).rgb).r;
	float a = (pow(fr, 1.5) * 0.8 + s * 0.7) * uPower;
	ALBEDO = raw(uColor * (1.0 + s));
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
	_shaders["beam"] = sh
	return sh

static func _beamLayer(color, scroll: float, power: float) -> M3:
	textures(); _ensure_time()
	var m := ShaderMaterial.new()
	m.shader = _beam_shader()
	m.set_shader_parameter("uColor", _v3c(color))
	m.set_shader_parameter("uPower", power)
	m.set_shader_parameter("uTex", streakTex)
	m.set_shader_parameter("uScroll", scroll)
	m.set_shader_parameter("uLen", 20.0)
	var mesh := M3.new(_beamCyl(), m); mesh.frustumCulled = false; mesh.renderOrder = 9
	return mesh

static func _helix() -> Geo:
	if _helix_geo == null:
		var pts := []
		for i in 161:
			var t := i / 160.0
			pts.append(Vector3(cos(t * 60), sin(t * 60), t))
		_helix_geo = Geo.tube(CatmullRom.new(pts), 320, 0.05, 4, false)
	return _helix_geo

## Слоистый луч (Луч Бездны). Объекты добавляются в fx.scene.
class Beam extends RefCounted:
	var fx
	var power := 1.0
	var g: G3
	var core: M3
	var mid: M3
	var outer: M3
	var helix: M3
	var helixGeo: Geo
	var rune: M3
	var rune2: M3
	var muzzle: M3
	var hit: M3
	var hit2: M3

	func _init(fx_, power_ := 1.0) -> void:
		Vfx.textures()
		fx = fx_; power = power_
		g = G3.new("beam")
		core = M3.new(Vfx._beamCyl(), BasicMat.new({"color": 0xffffff, "transparent": true, "opacity": 0.95, "additive": true, "depthWrite": false}))
		core.frustumCulled = false
		mid = Vfx._beamLayer(0xd890ff, 3.0, 1.0)
		outer = Vfx._beamLayer(0x7a28ff, -1.6, 0.55)
		# спираль вокруг луча
		helixGeo = Vfx._helix()
		helix = M3.new(helixGeo, BasicMat.new({"color": 0xf0b8ff, "transparent": true, "opacity": 0.7, "additive": true, "depthWrite": false}))
		helix.frustumCulled = false
		g.add_child(outer); g.add_child(mid); g.add_child(core); g.add_child(helix)
		# рунический круг и вспышка у ладоней, вспышка в точке попадания
		rune = Vfx.runeCircle(0.3, 0xe0a0ff, 0.9)
		rune2 = Vfx.runeCircle(0.5, 0x9040ff, 0.6)
		muzzle = Vfx.glowSprite(1.4, 0xffffff, 1)
		hit = Vfx.glowSprite(2.4, 0xff9cff, 1)
		hit2 = Vfx.glowSprite(4, Vfx.PURPLE, 0.7)
		for o in [g, rune, rune2, muzzle, hit, hit2]: T3.add(fx.scene, o)

	## (JS: set) a — начало, dir — направление, len — длина до попадания, w — 0..1 ширина, t — время.
	## Возвращает точку попадания.
	func set_beam(a: Vector3, dir: Vector3, len: float, w: float, t: float) -> Vector3:
		var W := maxf(1e-5, 0.12 * sqrt(power) * w)
		len = maxf(1e-4, len)
		g.position = a; T3.look_at(g, a + dir)
		core.scale = Vector3(W * 0.45, W * 0.45, len)
		mid.scale = Vector3(W * (1.1 + sin(t * 50) * 0.08), W * 1.1, len); mid.material.set_shader_parameter("uLen", len)
		outer.scale = Vector3(W * 1.9, W * 1.9, len); outer.material.set_shader_parameter("uLen", len)
		helix.scale = Vector3(W * 1.5, W * 1.5, len); helix.rotation.z = t * 14; helix.material.opacity = 0.7 * w
		var q := g.quaternion
		for rs in [[rune, 1.0], [rune2, -0.6]]:
			var r: M3 = rs[0]; var s: float = rs[1]
			r.position = a - dir * 0.1
			r.quaternion = q * Quaternion(Vector3.BACK, t * 3 * s)
			r.scale = Vector3.ONE * (maxf(0.01, w) * (1 + sin(t * 25) * 0.04))
		muzzle.position = a; muzzle.scale = Vector3.ONE * maxf(1e-5, (0.45 + randf() * 0.15) * w * sqrt(power))
		var e := a + dir * len
		hit.position = e; hit2.position = e
		hit.scale = Vector3.ONE * maxf(1e-5, (1.6 + randf() * 1.2) * w); hit2.scale = Vector3.ONE * maxf(1e-5, (3 + sin(t * 30)) * w)
		hit.material.rotation = t * 5
		return e

	func dispose() -> void:
		for o in [g, rune, rune2, muzzle, hit, hit2]:
			if is_instance_valid(o):
				T3.detach(o); o.queue_free()

# ---------- геометрия арены (world.gd грузим лениво, чтобы модуль не зависел от порядка сборки) ----------
static func _arena():
	if _arena_s == null and ResourceLoader.exists("res://src/world.gd"): _arena_s = load("res://src/world.gd")
	return _arena_s

## Длина луча до пола/стены арены
static func beamLength(a: Vector3, dir: Vector3, mx := 22.0, arenaR := 17.0) -> float:
	var W = _arena()
	var inRoom = W.roomRayLength(a, dir, mx) if W else null
	if inRoom != null: return inRoom
	var len := mx
	if dir.y < -0.02: len = minf(len, a.y / -dir.y)
	# пересечение с цилиндром арены
	var A := dir.x * dir.x + dir.z * dir.z
	if A > 1e-6:
		var B := 2 * (a.x * dir.x + a.z * dir.z)
		var C := a.x * a.x + a.z * a.z - arenaR * arenaR
		var D := B * B - 4 * A * C
		if D > 0:
			var t := (-B + sqrt(D)) / (2 * A)
			if t > 0: len = minf(len, t)
	return maxf(0.5, len)

## Вихрь частиц, засасываемых в точку (двуручный заряд). P — fx.particles.
static func vortex(P, c: Vector3, k: float, _t: float, axis: Vector3) -> void:
	var n := 2 + roundi(k * 4)
	for i in n:
		var a := randf() * 6.283; var r := 0.6 + randf() * 0.8 * (0.5 + k)
		# точка на диске вокруг оси, скорость — по касательной и внутрь
		var u := Vector3(1, 0, 0)
		if absf(axis.x) > 0.9: u = Vector3(0, 1, 0)
		u = axis.cross(u).normalized()
		var v := axis.cross(u)
		var p := c + u * (cos(a) * r) + v * (sin(a) * r) + axis * ((randf() - 0.5) * 0.4)
		var vel := (c - p) * 2.2 + u * (-sin(a) * 3) + v * (cos(a) * 3)
		var col = 0xffffff if randf() < 0.35 else (PURPLE if randf() < 0.5 else 0xff7cf0)
		P.spawn(p, vel, col, 0.05 + k * 0.05, 0.4, {"drag": 0.5, "star": randf() < 0.2})
