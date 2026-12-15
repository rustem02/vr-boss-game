## Порт world.js: тронный зал подземелья — круглая арена, колонны, фиолетовые жаровни,
## ворота, трон, разбиваемые стены и потолок, пещера и звёздное небо.
class_name Arena
extends RefCounted

const ARENA_R := 11.5
const GATE_Z := -11.0
const CEIL_Y := 12.0
const START := Vector3(0, 0, 4.5)

# ===== Комнаты замка =====
# Комнаты стоят далеко от арены (переход через двери с затемнением). Здесь — общие проверки
# «где находится точка», чтобы обломки, брошенное оружие, руны и лучи упирались в стены комнаты.
static var ROOMS: Array = []

static func _rv(R, k: String) -> float:
	return float(R[k]) if R is Dictionary else float(R.get(k))

static func regionAt(x: float, z: float):
	for R in ROOMS:
		if absf(x - _rv(R, "cx")) < _rv(R, "hx") + 8 and absf(z - _rv(R, "cz")) < _rv(R, "hz") + 8: return R
	return null

## Удержать точку внутри арены (круг) или комнаты (коробка).
## В JS функция меняла p и возвращала нормаль стены; здесь Vector3 — значение, поэтому
## keepIn ВОЗВРАЩАЕТ исправленную точку, а keepInN — [точка, нормаль наружу или null].
static func keepIn(p: Vector3, margin := 0.25, arenaMax := ARENA_R - 0.25) -> Vector3:
	return keepInN(p, margin, arenaMax)[0]

static func keepInN(p: Vector3, margin := 0.25, arenaMax := ARENA_R - 0.25) -> Array:
	var R = regionAt(p.x, p.z)
	if R == null:
		var r := Vector2(p.x, p.z).length()
		if r <= arenaMax: return [p, null]
		p.x *= arenaMax / r; p.z *= arenaMax / r
		return [p, Vector3(p.x / arenaMax, 0, p.z / arenaMax)]
	var hit = null
	var cx := _rv(R, "cx"); var cz := _rv(R, "cz")
	var mx := _rv(R, "hx") - margin; var mz := _rv(R, "hz") - margin
	var dx := p.x - cx; var dz := p.z - cz
	if dx > mx: p.x = cx + mx; hit = Vector3(1, 0, 0)
	elif dx < -mx: p.x = cx - mx; hit = Vector3(-1, 0, 0)
	if dz > mz: p.z = cz + mz; hit = Vector3(0, 0, 1)
	elif dz < -mz: p.z = cz - mz; hit = Vector3(0, 0, -1)
	return [p, hit]

## высота потолка в этой точке
static func ceilAt(x: float, z: float) -> float:
	var R = regionAt(x, z)
	return _rv(R, "h") if R != null else 11.8

## точка вылетела за стены/потолок (для снарядов и рун)
static func outside(p: Vector3, arenaR := 17.2, ceil := 11.6) -> bool:
	var R = regionAt(p.x, p.z)
	if R == null: return Vector2(p.x, p.z).length() > arenaR or p.y > ceil
	return absf(p.x - _rv(R, "cx")) > _rv(R, "hx") - 0.05 or absf(p.z - _rv(R, "cz")) > _rv(R, "hz") - 0.05 or p.y > _rv(R, "h") - 0.05

## длина луча внутри комнаты (пол, стены, потолок) или null, если точка на арене
static func roomRayLength(a: Vector3, dir: Vector3, mx: float):
	var R = regionAt(a.x, a.z)
	if R == null: return null
	var t := mx
	var lo := [_rv(R, "cx") - _rv(R, "hx"), 0.0, _rv(R, "cz") - _rv(R, "hz")]
	var hi := [_rv(R, "cx") + _rv(R, "hx"), _rv(R, "h"), _rv(R, "cz") + _rv(R, "hz")]
	var o := [a.x, a.y, a.z]; var d := [dir.x, dir.y, dir.z]
	for i in 3:
		if absf(d[i]) < 1e-6: continue
		var tt: float = ((hi[i] if d[i] > 0 else lo[i]) - o[i]) / d[i]
		if tt > 0: t = minf(t, tt)
	return maxf(0.3, t)

# ---------- текстуры ----------
static func _hslcss(h: float, s: float, l: float) -> String:
	return "hsl(%d, %d%%, %.1f%%)" % [h, s, l]

static func floorTex() -> ImageTexture:
	return Toon.canvasTex(1024, 1024, func(c, w, h):
		c.fillStyle = "#4a4058"; c.fillRect(0, 0, w, h)
		var n := 8; var s: float = w / n
		for y in n:
			for x in n:
				var off: float = (y % 2) * s / 2
				var l := 42 + randf() * 14
				c.fillStyle = _hslcss(268, 14, l)
				c.fillRect(x * s + off + 4, y * s + 4, s - 8, s - 8)
				c.fillStyle = "rgba(255,255,255,0.06)"; c.fillRect(x * s + off + 4, y * s + 4, s - 8, 10)
		c.strokeStyle = "rgba(20,10,30,0.5)"; c.lineWidth = 3
		for i in 30:
			c.beginPath()
			var x: float = randf() * w; var y: float = randf() * h
			c.moveTo(x, y)
			for k in 4:
				x += (randf() - 0.5) * 60; y += (randf() - 0.5) * 60; c.lineTo(x, y)
			c.stroke())

static func runeTex() -> ImageTexture:
	return Toon.canvasTex(512, 512, func(c, w, h):
		c.translate(256, 256)
		c.strokeStyle = "#d9a0ff"; c.shadowColor = "#b050ff"; c.shadowBlur = 20
		c.lineWidth = 6; c.beginPath(); c.arc(0, 0, 240, 0, 7); c.stroke()
		c.lineWidth = 3; c.beginPath(); c.arc(0, 0, 200, 0, 7); c.stroke()
		c.beginPath()
		for i in 6:
			var a := i * PI * 4 / 5 - PI / 2
			c.lineTo(cos(a) * 200, sin(a) * 200)
		c.stroke()
		c.font = "bold 30px serif"; c.fillStyle = "#e8c8ff"
		var glyphs := "ᚠᚢᚦᚨᚱᚲᚷᚹᚺᚾᛁᛃᛇᛈᛉᛊᛏᛒᛖᛗᛚᛜᛞᛟ"
		for i in 24:
			c.save(); c.rotate(i / 24.0 * PI * 2); c.fillText(glyphs[i], -10, -212); c.restore())

## Мир: объект с полями и методами, как возвращал buildWorld в JS.
class World extends RefCounted:
	var pillars: Array = []      # Vector3
	var braziers: Array = []     # {pos: Vector3, dead: bool} (в JS — Vector3 с полем dead)
	var rune: M3
	var gate: G3
	var breakables: Array = []
	var grids: Array = []
	var CEIL_Y := 12.0
	var scene: Node3D
	var fx
	var dl: G3
	var dr: G3
	var crystals: Array = []
	var state := {"doorOpen": 0.0, "doorTarget": 0.0}
	var tAcc := 0.0
	var lightIntensity := 18.0

	func openGate(v) -> void: state.doorTarget = 1.0 if v else 0.0

	func update(dt: float, time: float) -> void:
		state.doorOpen += (state.doorTarget - state.doorOpen) * minf(1.0, dt * 2)
		dl.rotation.y = -state.doorOpen * 1.6; dr.rotation.y = state.doorOpen * 1.6
		rune.rotation.z += dt * 0.2
		for c in crystals:
			c.m.position.y = c.y + sin(time + c.ph) * 0.3; c.m.rotation.y += dt
		tAcc += dt
		if tAcc > 0.05:
			tAcc = 0.0
			for b in braziers:
				if b.dead: continue
				fx.particles.spawn(b.pos + Vector3((randf() - 0.5) * 0.4, 0, (randf() - 0.5) * 0.4), Vector3(0, 1.4 + randf(), 0), 0xffd0ff if randf() < 0.3 else Toon.PURPLE, 0.35, 0.7, {"drag": 0.5})
		lightIntensity = 16 + sin(time * 7) * 1.5 + sin(time * 13) * 1
		Lights.point(0, Vector3(0, 4, 2), 0xb060ff, lightIntensity, 16, 1.5)

	func setMood(m: String) -> void:
		var c := 0x1a1428 if m == "hero" else 0x0d0716
		Lights.fog(c, 14, 34)
		RenderingServer.set_default_clear_color(Color.hex(c * 256 + 255))

	## освещение по времени суток Владыки: morning (багровый рассвет), court (день), council (сумерки), night
	const TIMES := {
		"morning": {"fog": 0x2a0e18, "sky": 0xff8a7a, "ground": 0x3a1828, "hemi": 1.7, "dir": 0xffb090, "di": 1.8, "pl": 0xff6a50, "pi": 16.0},
		"court": {"fog": 0x150c22, "sky": 0xb09cff, "ground": 0x2a1838, "hemi": 1.8, "dir": 0xf0e4ff, "di": 1.8, "pl": 0xb060ff, "pi": 18.0},
		"council": {"fog": 0x1a0a20, "sky": 0xc07aff, "ground": 0x281030, "hemi": 1.4, "dir": 0xff9ad0, "di": 1.2, "pl": 0xd060ff, "pi": 18.0},
		"night": {"fog": 0x05030c, "sky": 0x5a4cb0, "ground": 0x140a20, "hemi": 0.9, "dir": 0x8090ff, "di": 0.5, "pl": 0xff7a30, "pi": 22.0},
		"siege": {"fog": 0x200808, "sky": 0xff6a6a, "ground": 0x301010, "hemi": 1.5, "dir": 0xffa080, "di": 1.6, "pl": 0xff3040, "pi": 20.0},
	}
	func setTime(k: String) -> void:
		var T: Dictionary = TIMES.get(k, TIMES.court)
		Lights.fog(T.fog, 14, 34)
		RenderingServer.set_default_clear_color(Color.hex(int(T.fog) * 256 + 255))
		Lights.hemi(T.sky, T.ground, T.hemi)
		Lights.directional(T.dir, T.di, Vector3(4, 10, 6))
		Lights.point(0, Vector3(0, 4, 2), T.pl, T.pi, 16, 1.5)

static func buildWorld(scene: Node3D, fx) -> World:
	var W := World.new()
	W.scene = scene; W.fx = fx
	RenderingServer.set_default_clear_color(Color.hex(0x0d0716ff))
	Lights.fog(0x0d0716, 14, 34)
	Lights.hemi(0x9a7cff, 0x2a1838, 1.6)
	Lights.directional(0xe8d8ff, 1.6, Vector3(4, 10, 6))
	Lights.point(0, Vector3(0, 4, 2), 0xb060ff, 18, 16, 1.5)
	Lights.point_off(1)

	var ft := floorTex(); ft.set_meta("repeat", Vector2(3, 3))
	var floor_m := M3.new(Geo.circle(ARENA_R + 6, 64), Toon.toon(0xffffff, {"map": ft}))
	floor_m.rotation.x = -PI / 2
	scene.add_child(floor_m)

	# Магический круг под ногами босса
	var rune := M3.new(Geo.plane(5, 5), BasicMat.new({"map": runeTex(), "transparent": true, "additive": true, "depthWrite": false, "color": 0xb070ff}))
	rune.rotation.x = -PI / 2; rune.position = Vector3(START.x, 0.02, START.z)
	scene.add_child(rune); W.rune = rune

	# Стены и потолок — из отдельных плит, каждую можно разбить (см. destruct.addGrid).
	var WALL_R := ARENA_R + 6; var COLS := 48; var ROWS := 8; var ROW_H := 1.5
	var CY := ROWS * ROW_H
	var slabW := 2 * PI * (WALL_R + 0.25) / COLS
	var bt := Toon.canvasTex(256, 128, func(c, w, h):
		c.fillStyle = "#1d1626"; c.fillRect(0, 0, w, h)
		var bw: float = w / 4.0; var bh: float = h / 4.0
		for y in 4:
			for x in range(-1, 5):
				var off: float = (y % 2) * bw / 2
				c.fillStyle = _hslcss(270, 16, 21 + randf() * 8)
				c.fillRect(x * bw + off + 2, y * bh + 2, bw - 4, bh - 4))
	var slabMat := Toon.toon(0xffffff, {"map": bt})
	var wallItems := []
	for r in ROWS:
		for i in COLS:
			var a := (i + (r % 2) * 0.5) / COLS * PI * 2
			var pos := Vector3(sin(a) * (WALL_R + 0.25), r * ROW_H + ROW_H / 2, cos(a) * (WALL_R + 0.25))
			wallItems.append({"pos": pos, "quat": Quaternion(Vector3.UP, a)})
	var ct := Toon.canvasTex(256, 256, func(c, w, h):
		c.fillStyle = "#17111f"; c.fillRect(0, 0, w, h)
		c.fillStyle = "#2a2134"; c.fillRect(6, 6, w - 12, h - 12)
		c.strokeStyle = "rgba(10,4,16,0.8)"; c.lineWidth = 3
		for i in 6:
			c.beginPath()
			var x: float = randf() * w; var y: float = randf() * h
			c.moveTo(x, y)
			for k in 4:
				x += (randf() - 0.5) * 50; y += (randf() - 0.5) * 50; c.lineTo(x, y)
			c.stroke())
	var ceilMat := Toon.toon(0xffffff, {"map": ct})
	var ceilItems := []; var TILE := 2.6
	for x in range(-7, 8):
		for z in range(-7, 8):
			var px := x * TILE; var pz := z * TILE
			if Vector2(px, pz).length() > WALL_R + 0.6: continue
			ceilItems.append({"pos": Vector3(px, CY + 0.3, pz), "quat": Quaternion()})
	W.grids = [
		{"tag": "wall", "items": wallItems, "size": [slabW + 0.02, ROW_H, 0.5], "mat": slabMat, "color": 0x3a3048, "matName": "stone", "hp": 120, "outline": 0.02},
		{"tag": "ceil", "items": ceilItems, "size": [TILE + 0.01, 0.6, TILE + 0.01], "mat": ceilMat, "color": 0x2a2134, "matName": "stone", "hp": 90, "outline": 0.03},
	]
	W.CEIL_Y = CY
	# пещера за стеной
	var caveTex := Toon.canvasTex(1024, 256, func(c, w, h):
		c.fillStyle = "#0b0710"; c.fillRect(0, 0, w, h)
		for i in 260:
			c.fillStyle = "rgba(%d,%d,%d,0.8)" % [40 + randf() * 30, 25 + randf() * 20, 55 + randf() * 30]
			var x: float = randf() * w; var y: float = randf() * h; var r := 6 + randf() * 26
			c.beginPath(); c.ellipse(x, y, r, r * 0.6, randf() * 3, 0, 7); c.fill()
		for i in 60:
			var x: float = randf() * w; var y: float = randf() * h
			c.fillStyle = "#c070ff"; c.shadowColor = "#b050ff"; c.shadowBlur = 12
			c.beginPath(); c.moveTo(x, y - 8); c.lineTo(x + 3, y); c.lineTo(x, y + 8); c.lineTo(x - 3, y); c.fill())
	caveTex.set_meta("repeat", Vector2(4, 1))
	var cave := M3.new(Geo.cylinder(WALL_R + 3, WALL_R + 3, CY + 4, 32, 1, true), BasicMat.new({"map": caveTex, "side": T3.BACK, "fog": false}))
	cave.position.y = (CY + 4) / 2 - 1; scene.add_child(cave)
	var skyTex := Toon.canvasTex(512, 512, func(c, w, h):
		var g = c.createRadialGradient(256, 256, 10, 256, 256, 256); g.addColorStop(0, "#2a1050"); g.addColorStop(1, "#07030c")
		c.fillStyle = g; c.fillRect(0, 0, w, h)
		for i in 400:
			c.fillStyle = "rgba(255,%d,255,%.2f)" % [220 + randf() * 35, 0.3 + randf() * 0.7]
			c.fillRect(randf() * w, randf() * h, 2 if randf() < 0.1 else 1, 2 if randf() < 0.1 else 1)
		c.fillStyle = "#f0e0ff"; c.shadowColor = "#d0a0ff"; c.shadowBlur = 30; c.beginPath(); c.arc(330, 190, 34, 0, 7); c.fill())
	var sky := M3.new(Geo.circle(60, 32), BasicMat.new({"map": skyTex, "fog": false}))
	sky.rotation.x = PI / 2; sky.position.y = CY + 14; scene.add_child(sky)

	# Колонны
	var colGeo := Geo.cylinder(0.55, 0.65, 9, 12)
	var capGeo := Geo.box(1.6, 0.4, 1.6)
	for i in 12:
		var a := (i / 12.0) * PI * 2 + 0.13
		if absf(atan2(sin(a), cos(a)) + PI / 2) < 0.4: continue # проход к воротам
		var x := cos(a) * (ARENA_R + 1.5); var z := sin(a) * (ARENA_R + 1.5)
		var c := Toon.mesh(colGeo, Toon.toon(0x6a5a80), 0.04); c.position = Vector3(x, 4.5, z); scene.add_child(c)
		var cap := Toon.mesh(capGeo, Toon.toon(0x7a6890), 0.04); cap.position = Vector3(x, 0.2, z); scene.add_child(cap)
		var cap2 := Toon.mesh(capGeo, Toon.toon(0x7a6890), 0.04); cap2.position = Vector3(x, 8.6, z); scene.add_child(cap2)
		W.pillars.append(Vector3(x, 0, z))
		W.breakables.append({"mesh": c, "mat": "stone", "falls": [{"mesh": cap2, "mat": "stone", "groundY": 0.2}]})
		W.breakables.append({"mesh": cap, "mat": "stone"})

	# Жаровни с фиолетовым огнём
	var bowl := Geo.cylinder(0.45, 0.2, 0.35, 10)
	var stand := Geo.cylinder(0.08, 0.15, 1.2, 8)
	for i in 8:
		var a := (i / 8.0) * PI * 2 + PI / 8
		var x := cos(a) * (ARENA_R - 0.3); var z := sin(a) * (ARENA_R - 0.3)
		var g := G3.new()
		var s := Toon.mesh(stand, Toon.toon(0x302838), 0.02); s.position.y = 0.6; g.add_child(s)
		var b := Toon.mesh(bowl, Toon.toon(0x403550), 0.02); b.position.y = 1.3; g.add_child(b)
		g.position = Vector3(x, 0, z); scene.add_child(g)
		var fire := {"pos": Vector3(x, 1.5, z), "dead": false}
		W.braziers.append(fire)
		var out := func(_b): fire.dead = true
		var relit := func(_b): fire.dead = false
		W.breakables.append({"mesh": b, "mat": "metal", "hp": 60, "onBreak": out, "onReset": relit})
		W.breakables.append({"mesh": s, "mat": "metal", "hp": 50, "falls": [{"mesh": b, "mat": "metal", "groundY": 0.15}], "onBreak": out, "onReset": relit})

	# Ворота
	var gate := G3.new()
	var archMat := Toon.toon(0x584870)
	var sideGeo := Geo.box(1.4, 7, 1.4)
	var l := Toon.mesh(sideGeo, archMat, 0.04); l.position = Vector3(-3.2, 3.5, 0); gate.add_child(l)
	var r := Toon.mesh(sideGeo, archMat, 0.04); r.position = Vector3(3.2, 3.5, 0); gate.add_child(r)
	var top := Toon.mesh(Geo.box(8, 1.4, 1.6), archMat, 0.04); top.position = Vector3(0, 7.2, 0); gate.add_child(top)
	var skull := Toon.mesh(Geo.sphere(0.6, 12, 10), Toon.toon(0xe8e0d0), 0.03); skull.position = Vector3(0, 7.2, 0.8); gate.add_child(skull)
	var doorGeo := Geo.box(2.5, 6, 0.25)
	var doorMat := Toon.toon(0x3a2418)
	var dl := G3.new(); var dr := G3.new()
	var dlm := Toon.mesh(doorGeo, doorMat, 0.03); dlm.position = Vector3(1.25, 3, 0); dl.add_child(dlm); dl.position = Vector3(-2.5, 0, 0.2)
	var drm := Toon.mesh(doorGeo, doorMat, 0.03); drm.position = Vector3(-1.25, 3, 0); dr.add_child(drm); dr.position = Vector3(2.5, 0, 0.2)
	gate.add_child(dl); gate.add_child(dr)
	W.dl = dl; W.dr = dr
	W.breakables.append({"mesh": dlm, "mat": "wood", "hp": 160})
	W.breakables.append({"mesh": drm, "mat": "wood", "hp": 160})
	W.breakables.append({"mesh": skull, "mat": "bone", "hp": 80})
	var darkness := M3.new(Geo.plane(5, 6), BasicMat.new({"color": 0x000000}))
	darkness.position = Vector3(0, 3, -0.3); gate.add_child(darkness)
	gate.position = Vector3(0, 0, GATE_Z - 1.5)
	scene.add_child(gate); W.gate = gate

	# Знамёна
	var banTex := Toon.canvasTex(128, 256, func(c, w, h):
		c.fillStyle = "#4a0c80"; c.fillRect(0, 0, w, h)
		c.fillStyle = "#c070ff"; c.beginPath(); c.arc(64, 100, 34, 0, 7); c.fill()
		c.fillStyle = "#4a0c80"; c.beginPath(); c.arc(76, 92, 28, 0, 7); c.fill()
		c.fillStyle = "#e0b0ff"; c.fillRect(0, h - 20, w, 20))
	for x in [-5.5, 5.5]:
		var b := M3.new(Geo.plane(1.4, 3.6), Toon.toon(0xffffff, {"map": banTex, "side": T3.DOUBLE}))
		b.position = Vector3(x, 5, GATE_Z - 1.1); scene.add_child(b)

	# Трон за спиной
	var throne := G3.new()
	var tm := Toon.toon(0x2a1a3a); var tg := Toon.toon(0x9060d0)
	var seat := Toon.mesh(Geo.box(2.4, 1.0, 1.8), tm, 0.03); seat.position.y = 0.5; throne.add_child(seat)
	var back := Toon.mesh(Geo.box(2.4, 4.5, 0.5), tm, 0.03); back.position = Vector3(0, 2.6, 0.8); throne.add_child(back)
	for x in [-1.1, 1.1]:
		var s := Toon.mesh(Geo.cone(0.25, 1.4, 6), tg, 0.02); s.position = Vector3(x, 5.4, 0.8); throne.add_child(s)
	var gem := Toon.mesh(Geo.octa(0.4), BasicMat.new({"color": 0xd090ff}), 0.02); gem.position = Vector3(0, 4.2, 0.5); throne.add_child(gem)
	throne.position = Vector3(0, 0, 8.5)
	scene.add_child(throne)
	var tch := throne.get_children()
	for o in tch:
		var falls := []
		if o == back:
			for x in tch:
				if x != seat and x != back: falls.append({"mesh": x, "mat": "crystal" if x == gem else "stone", "groundY": 0.15})
		W.breakables.append({"mesh": o, "mat": "crystal" if o == gem else "stone", "hp": 40 if o == gem else (220 if o == back else (160 if o == seat else 50)), "falls": falls})

	# Парящие кристаллы
	var cg := Geo.octa(0.35); cg.scale(1, 1.8, 1)
	for i in 10:
		var m := Toon.mesh(cg, BasicMat.new({"color": 0xb468ff}), 0.02)
		var a := randf() * PI * 2; var rr := 5 + randf() * 6
		m.position = Vector3(cos(a) * rr, 4 + randf() * 3, sin(a) * rr)
		scene.add_child(m); W.crystals.append({"m": m, "ph": randf() * 6, "y": m.position.y})
		W.breakables.append({"mesh": m, "mat": "crystal", "hp": 20})
	return W
