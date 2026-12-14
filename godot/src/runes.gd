## Порт runes.js. Рисованная магия: зажми A/X (на компьютере H) и рисуй в воздухе, отпусти — руна летит и ранит.
## Форма рисунка меняет заклинание: круг — пила, линия — режущая волна, зигзаг — цепная молния,
## любой другой знак — взрывная руна. Края рисунка режут врагов и всё вокруг.
##
## Отличия от JS: recognize/castRune возвращают Dictionary {kind, c, L, rAvg, chord, corners};
## светящиеся точки — Points3D со своим шейдером (размер точки uSize*600/z px пересчитан в метры, GLYPH_PT).
class_name Runes
extends RefCounted

const PURPLE := 0xa040ff
const UP := Vector3(0, 1, 0)
const MAXPTS := 220
const STEP := 0.018
## three: gl_PointSize = uSize*600/z (px). Метров на единицу uSize ≈ 600 / f (f ≈ 770 px — фокус камеры на Quest/1080p).
const GLYPH_PT := 0.78

const RUNE_NAMES := {"circle": "Кольцо-пила", "line": "Режущая волна", "zigzag": "Цепная молния", "glyph": "Взрывная руна"}

static var _shader: Shader = null

# светящиеся точки (свой Points-меш на рисунок)
static func _glyph_shader() -> Shader:
	if _shader: return _shader
	_shader = Shader.new()
	_shader.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, specular_disabled, fog_disabled, blend_add;\n" + MatLib.GLOBALS + """
vec3 raw(vec3 c) { c = clamp(c, vec3(0.0), vec3(1.0)); return OUTPUT_IS_SRGB ? c : s2l(c); }
uniform float uSize = 0.05;
uniform float uA = 1.0;
uniform float uT = 0.0;
uniform float uPt = 0.7;
varying float vK;
void vertex() {
	vK = COLOR.r;
	vec4 c = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	c.xy += VERTEX.xy * uSize * uPt;
	POSITION = PROJECTION_MATRIX * c;
}
void fragment() {
	vec2 u = UV * 2.0 - 1.0; float d = length(u);
	float a = 1.0 - smoothstep(0.0, 1.0, d); a *= a;
	float core = 1.0 - smoothstep(0.0, 0.35, d);
	float fl = 0.75 + 0.25 * sin(uT * 18.0 + vK * 30.0);
	vec3 c = mix(vec3(0.62, 0.25, 1.0), vec3(1.0, 0.85, 1.0), core * 0.8 + vK * 0.3);
	if (a < 0.01) discard;
	ALBEDO = raw(c * (1.2 + core) * fl);
	ALPHA = clamp(a * uA, 0.0, 1.0);
}
"""
	return _shader

## Облако светящихся точек рисунка (аналог THREE.Points с glyphMaterial). Узел — Points3D.
## userData.uA / userData.uT — текущие значения uniform'ов (меняйте через setU).
static func glyphPoints(pts: Array, size := 0.05) -> Points3D:
	var m := Points3D.new(MAXPTS, null, true, false)
	var mat := ShaderMaterial.new()
	mat.shader = _glyph_shader()
	mat.set_shader_parameter("uSize", size)
	mat.set_shader_parameter("uPt", GLYPH_PT)
	m.material_override = mat; m.mat = mat
	m.userData = {"uA": 1.0, "uT": 0.0, "size": size}
	m.frustumCulled = false; m.renderOrder = 11
	m.rotation_order = EULER_ORDER_XYZ
	setGlyph(m, pts)
	return m

## Аналог material.uniforms[name].value = v
static func setU(m: Points3D, name: String, v: float) -> void:
	m.userData[name] = v
	m.mat.set_shader_parameter(name, v)

static func setGlyph(m: Points3D, pts: Array) -> void:
	var n := mini(MAXPTS, pts.size())
	for i in n:
		m.set_point(i, pts[i], Color(float(i) / maxi(1, n - 1), 0, 0, 1), 1.0)
	m.commit(n)

## Штрих, который игрок рисует сейчас (в мировых координатах)
class RuneStroke extends RefCounted:
	var pts := []
	var mesh: Points3D
	func _init(scene: Node) -> void:
		pts = []
		mesh = Runes.glyphPoints([], 0.045)
		mesh.visible = false
		T3.add(scene, mesh)
	func start(p: Vector3) -> void:
		pts = [p]; mesh.visible = true; Runes.setGlyph(mesh, pts)
	func add(p: Vector3) -> bool:
		var last: Vector3 = pts[pts.size() - 1]
		var d := last.distance_to(p)
		if d < Runes.STEP: return false
		var n := mini(12, floori(d / Runes.STEP))
		var i := 1
		while i <= n and pts.size() < Runes.MAXPTS:
			pts.append(last.lerp(p, float(i) / n)); i += 1
		Runes.setGlyph(mesh, pts)
		return true
	func length() -> float:
		var L := 0.0
		for i in range(1, pts.size()): L += (pts[i] as Vector3).distance_to(pts[i - 1])
		return L
	func update(t: float) -> void: Runes.setU(mesh, "uT", t)
	func clear() -> void:
		pts = []; mesh.visible = false

## Распознать форму: круг, линия, зигзаг или просто знак
static func recognize(pts: Array) -> Dictionary:
	var n := pts.size()
	var c := Vector3.ZERO
	for p in pts: c += p
	c /= maxi(1, n)
	if n == 0: return {"kind": "none", "c": c, "L": 0.0, "rAvg": 0.0, "chord": 0.0, "corners": 0}
	var L := 0.0
	for i in range(1, n): L += (pts[i] as Vector3).distance_to(pts[i - 1])
	var chord: float = (pts[0] as Vector3).distance_to(pts[n - 1])
	var rAvg := 0.0
	for p in pts: rAvg += (p as Vector3).distance_to(c)
	rAvg /= maxi(1, n)
	var rDev := 0.0
	for p in pts: rDev += absf((p as Vector3).distance_to(c) - rAvg)
	rDev /= maxi(1, n)
	# острые углы по крупным шагам
	var step := maxi(2, roundi(n / 18.0))
	var corners := 0
	var prevD = null
	var i := step
	while i < n:
		var d: Vector3 = ((pts[i] as Vector3) - pts[i - step]).normalized()
		if prevD != null and d.dot(prevD) < 0.45: corners += 1
		prevD = d
		i += step
	var kind := "glyph"
	if L < 0.12: kind = "none"
	elif chord / L > 0.86: kind = "line"
	elif chord < maxf(0.12, L * 0.22) and corners <= 1 and rDev / maxf(0.01, rAvg) < 0.3 and L > 0.45: kind = "circle"
	elif corners >= 3 and chord > L * 0.22: kind = "zigzag"
	return {"kind": kind, "c": c, "L": L, "rAvg": rAvg, "chord": chord, "corners": corners}

static func _segDist(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(1e-6, ab.length_squared()), 0, 1)
	return (a + ab * t).distance_to(p)

# лёгкая доводка: если враг почти по курсу, руна летит в его центр
static func _assistDir(game, from: Vector3, dir: Vector3) -> Vector3:
	var best = null; var ba := 0.38
	for e in game.targets():
		if e.dead: continue
		var v: Vector3 = e.center() - from; var d := v.length()
		if d > 24 or d < 0.5: continue
		v = v.normalized()
		var a := v.angle_to(dir)
		if a < ba: ba = a; best = v
	return best if best != null else dir

## Выпустить нарисованную руну. pts — Array[Vector3] (мировые), dir — куда, origin — рука/голова.
## Возвращает результат recognize или null.
static func castRune(game, pts: Array, dir: Vector3, origin: Vector3, mult := 1.0):
	var R := recognize(pts)
	if R.kind == "none": return null
	var fx = game.fx; var P = fx.particles
	var c: Vector3 = R.c
	var local := []
	for p in pts: local.append((p as Vector3) - c)
	game.sfx.magic()
	if Magic._has(game.sfx, "play"): game.sfx.play("MAGSpel_MagicSpell_OS_02", 0.5, 0.7)
	P.burst(c, 20, 0xffffff, 2, 0.06, 0.35, {"star": true})
	var fwd := _assistDir(game, c, dir.normalized())
	fx.text(c + fwd * 3 + Vector3(0, 0.6, 0), RUNE_NAMES[R.kind] + "!", {"color": "#ff90ff", "size": 0.2, "life": 0.9})

	var segHit := func(S: Dictionary, a: Vector3, b: Vector3, dmg: float, opts: Dictionary) -> void:
		var vel: Vector3 = opts.get("vel", fwd)
		for e in game.targets():
			if e.dead or S.hitSet.has(e): continue
			var ec: Vector3 = e.center()
			if _segDist(a, b, ec) < e.radius + float(opts.get("pad", 0.25)):
				S.hitSet[e] = true
				game.hitEnemy(e, dmg, vel, opts.get("force", 4), Magic._o({"src": "rune", "cut": null if opts.get("cut") == false else {"a": a, "b": b}, "at": ec, "stun": opts.get("stun")}))
				if Magic._has(game.sfx, "slice"): game.sfx.slice(true)
		if game.gore: game.gore.cutCorpses(a, b, Magic._setLen(vel, 4), 0.9)
		var od: float = opts.get("objDmg", 4)
		if game.destruct and od > 0: game.destruct.beam(a, b, od, "laser")

	if R.kind == "line":
		# режущая волна: линия растягивается и летит вперёд, рубит в своей плоскости
		var half: Vector3 = ((local[local.size() - 1] as Vector3) - local[0]) * 0.5
		half = Magic._setLen(half, clampf(half.length() * 3, 0.9, 2.6))
		var line := []
		for i in 41: line.append(half * (i / 20.0 - 1))
		var m := glyphPoints(line, 0.09); m.position = c
		game.shots.add({"kind": "rune", "mesh": m, "vel": fwd * 18, "life": 1.3, "radius": -99, "dmg": 0,
			"update": func(S, dt):
				var n := maxi(1, ceili(S.vel.length() * dt / 0.3))
				var a := Vector3.ZERO; var b := Vector3.ZERO
				for k in n:
					m.position += S.vel * (dt / n)
					var gs := 1 + minf(1, S.t) * 0.7; m.scale = Vector3.ONE * gs
					a = m.position + half * gs; b = m.position - half * gs
					segHit.call(S, a, b, 42 * mult, {"vel": S.vel, "force": 5, "objDmg": 10 if k == n - 1 else 0})
				setU(m, "uT", m.userData.uT + dt); setU(m, "uA", 1 - S.t / S.life * 0.6)
				for i in 3: P.spawn(a.lerp(b, randf()), Vector3.ZERO, PURPLE if i else 0xffffff, 0.08, 0.25, {"star": i == 0})
				if Magic.outside(m.position): S.life = 0.0,
			"onEnd": func(_S): pass})
	elif R.kind == "circle":
		# кольцо-пила: крутится и само ищет врагов
		var rad := clampf(R.rAvg * 1.8, 0.45, 1.1); var k := rad / maxf(0.05, R.rAvg)
		var ring := []
		for p in local: ring.append(p * k)
		var grp := G3.new(); grp.position = c
		var m := glyphPoints(ring, 0.08); grp.add_child(m)
		var r2 := []
		for p in ring: r2.append(p * 0.75)
		var m2 := glyphPoints(r2, 0.05); grp.add_child(m2)
		var st := {"target": null, "hits": 0}
		game.shots.add({"kind": "rune", "mesh": grp, "vel": fwd * 10, "life": 4, "radius": -99, "dmg": 0,
			"update": func(S, dt):
				if st.target == null or st.target.dead:
					st.target = null; var bd := 22.0
					for e in game.targets():
						if e.dead or (S.hitSet.has(e) and S.get("cd", 0.0) > 0): continue
						var d: float = e.center().distance_to(grp.position)
						if d < bd: bd = d; st.target = e
				if st.target != null:
					var to: Vector3 = st.target.center() - grp.position
					S.vel = S.vel.lerp(Magic._setLen(to, 15), minf(1, dt * 3))
				var n := maxi(1, ceili(S.vel.length() * dt / 0.3))
				for kk in n - 1:
					grp.position += S.vel * (dt / n)
					var sd: Vector3 = S.vel.cross(UP)
					if sd.length_squared() < 1e-4: sd = Vector3(1, 0, 0)
					sd = Magic._setLen(sd, rad)
					var before: int = S.hitSet.size()
					segHit.call(S, grp.position + sd, grp.position - sd, 24 * mult, {"vel": S.vel, "force": 3, "pad": 0.3, "objDmg": 0})
					if S.hitSet.size() > before: st.hits += S.hitSet.size() - before; S.cd = 0.35; st.target = null
				grp.position += S.vel * (dt / n)
				if grp.position.y < 0.4: grp.position.y = 0.4
				grp.rotation.z += dt * 18
				setU(m, "uT", m.userData.uT + dt); setU(m2, "uT", m2.userData.uT + dt)
				S.cd = S.get("cd", 0.0) - dt
				if S.cd <= 0 and S.hitSet.size(): S.hitSet.clear()
				var side: Vector3 = S.vel.cross(UP)
				if side.length_squared() < 1e-4: side = Vector3(1, 0, 0)
				side = Magic._setLen(side, rad)
				var a: Vector3 = grp.position + side; var b: Vector3 = grp.position - side
				var before2: int = S.hitSet.size()
				segHit.call(S, a, b, 24 * mult, {"vel": S.vel, "force": 3, "pad": 0.3, "objDmg": 6})
				if S.hitSet.size() > before2:
					st.hits += S.hitSet.size() - before2; S.cd = 0.35; st.target = null
					if st.hits >= 8: S.life = 0.0
				if randf() < 0.7: P.spawn(a, S.vel * -0.1, 0xffffff, 0.05, 0.2, {"star": true}),
			"onEnd": func(_S): P.burst(grp.position, 24, PURPLE, 3, 0.1, 0.4, {"star": true})})
	elif R.kind == "zigzag":
		# цепная молния: от руки к врагу и дальше по цепочке
		var chain := []
		var best = null; var ba := 0.7
		for e in game.targets():
			if e.dead: continue
			var v: Vector3 = e.center() - origin; var d := v.length()
			if d > 22: continue
			var a := v.normalized().angle_to(fwd)
			if a < ba: ba = a; best = e
		while best != null and chain.size() < 6:
			chain.append(best)
			var bc: Vector3 = best.center()
			var nb = null; var nd := 7.0
			for e in game.targets():
				if e.dead or chain.has(e): continue
				var d: float = e.center().distance_to(bc)
				if d < nd: nd = d; nb = e
			best = nb
		var pts2 := [origin]
		if chain.is_empty(): pts2.append(origin + fwd * 10)
		for i in chain.size():
			var e = chain[i]
			var ec: Vector3 = e.center(); pts2.append(ec)
			game.later(i * 0.06, func():
				if not e.dead:
					var hv := ec - origin; hv.y = 0.3
					game.hitEnemy(e, 34 * mult, hv, 3, {"src": "rune", "stun": 1.2, "at": ec})
				P.burst(ec, 16, 0xffffff, 3, 0.07, 0.3, {"star": true}))
		for k in 3: game.later(k * 0.07, func(): fx.bolt(pts2, 0xc080ff if k else 0xffffff, 0.05, 0.25))
		if chain.is_empty() and game.destruct: game.destruct.beam(pts2[0], pts2[1], 20, "beam")
		game.sfx.zap(); game.shake(0.08)
		# сам рисунок вспыхивает и гаснет
		var m := glyphPoints(local, 0.06); m.position = c
		fx.add(m, 0.4, func(_it, kk, _dt = 0.0):
			setU(m, "uA", 1 - kk); m.scale = Vector3.ONE * (1 + kk * 0.6), func(): pass)
	else:
		# взрывная руна: знак увеличивается и летит, режет своими линиями, взрывается при касании
		var sc := clampf(0.8 / maxf(0.15, R.rAvg * 2), 1.5, 3)
		var big := []
		for p in local: big.append(p * sc)
		var m := glyphPoints(big, 0.08); m.position = c
		var size: float = R.rAvg * sc
		var segs := []
		var stp := maxi(1, floori(big.size() / 10.0))
		var i := stp
		while i < big.size():
			segs.append([big[i - stp], big[i]]); i += stp
		game.shots.add({"kind": "rune", "mesh": m, "vel": fwd * 14, "life": 2.4, "radius": -99, "dmg": 0,
			"update": func(S, dt):
				var vv: Vector3 = S.vel; vv.y -= 2 * dt; S.vel = vv
				var n := maxi(1, ceili(vv.length() * dt / 0.3))
				var boom := false
				var k := 0
				while k < n and not boom:
					m.position += S.vel * (dt / n)
					for sg in segs: segHit.call(S, (sg[0] as Vector3) + m.position, (sg[1] as Vector3) + m.position, 16 * mult, {"vel": S.vel, "force": 2, "objDmg": 3 if k == n - 1 else 0})
					boom = m.position.y < 0.25 or Magic.outside(m.position)
					if not boom:
						for e in game.targets():
							if not e.dead and e.center().distance_to(m.position) < e.radius + size * 0.6: boom = true; break
					k += 1
				setU(m, "uT", m.userData.uT + dt)
				if randf() < 0.8: P.spawn(m.position + big[randi() % big.size()], Vector3.ZERO, PURPLE, 0.07, 0.3)
				if not boom and game.destruct and game.destruct.hitSphere(m.position, size * 0.4): boom = true
				if boom: S.life = 0.0,
			"onEnd": func(_S):
				var p := m.position
				Vfx.explosion(fx, p, 1.4 + size, {"sparks": 60, "height": 5, "life": 0.55})
				Magic.aoe(game, p, 1.6 + size * 1.5, 46 * mult, 6, {"src": "rune", "lift": 4, "stun": 0.6, "falloff": true})
				game.sfx.boom(); game.shake(0.15)})
	return R
