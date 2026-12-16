## Тронный зал Владыки: готический неф с боковыми нефами из модулей Blender (HallKit, tools/blender/throne_hall.py).
## Неф 9.6 м шириной и 30 м длиной: два ряда пучковых колонн со стрельчатой аркадой, трифорий, окна верхнего яруса,
## нервюрный свод на 20 м; в боковых нефах — высокие витражи и двери в комнаты замка. От ворот к трону — дорога
## между рунными полосами и жаровнями, в конце — лестница с резными парапетами на помост с троном.
## Каркас (стены, своды боковых нефов, нервюры) не ломается — на нём остаются следы. Колонны, арки, витражи,
## блоки кладки, распалубки свода нефа, парапеты, жаровни, трон, ворота, знамёна — ломаются.
class_name Arena
extends RefCounted

const ARENA_R := 11.5       # «радиус арены» из прежних вызовов keepIn(…, arenaMax): arenaMax < 15 — отступ от стен
const GATE_Z := -13.6       # линия входа и ухода врагов — перед воротами
const CEIL_Y := 15.0
const START := Vector3(0, 0, 4.5)

# размеры зала — те же, что в tools/blender/throne_hall.py
const BAY := 5.0
const PIER_X := 6.5
const PIER_Z := [-10.0, -5.0, 0.0, 5.0, 10.0]
const BAY_Z := [-12.5, -7.5, -2.5, 2.5, 7.5, 12.5]
const Z_GATE := -15.0
const Z_END := 15.0
const AISLE_X := 11.5
const NAVE_X := 6.05
const WALL_T := 0.9
const PIER_R := 0.82
const SPRING := 6.9
const ARC_HW := 1.7
const ARC_H := 2.6
const NV_SPRING := 15.0
const NV_H := 6.3
const NV_TOP := 21.3
const AV_H := 2.6
const AV_X0 := 0.3
const AV_X1 := 4.55
const AW_SILL := 4.6
const LOW_TOP := 4.4
const CL_SILL := 12.6
const STAIR_Z0 := 6.4
const STAIR_N := 6
const STAIR_T := 0.4
const STAIR_R := 0.14
const DAIS_Z0 := 8.8
const DAIS_Y := 0.84
const DAIS_HX := 5.3
const STAIR_HX := 4.4
const BAL_X0 := 4.4
const BAL_X1 := 4.8
const THRONE_HX := 2.55          # основание трона (×1.3 в Blender): полуширина, от −Z до +Z относительно THRONE_Z
const THRONE_Z0 := -2.0
const THRONE_Z1 := 1.63
const THRONE_Z := 12.0
const DOOR_HW := 1.45

## Двери в комнаты: [сторона (+1 — справа, x > 0), z середины пролёта]
const DOORS := {"bed": [1, 2.5], "forge": [1, -2.5], "cellar": [1, -7.5], "barracks": [1, -12.5], "gold": [-1, 2.5], "kitchen": [-1, -2.5], "trophy": [-1, -7.5],
	"council": [-1, 7.5], "eye": [1, 7.5],
	"village": [-1, -12.5], "kingdom": [-1, 12.5]}

## Препятствия на полу: [x0, x1, z0, z1, высота]. Выталкиваем только вперёд (−z) и вбок: сзади — стена за троном.
static var SOLIDS: Array = _solids()
static func _solids() -> Array:
	var s := [
		[-DAIS_HX, DAIS_HX, DAIS_Z0, Z_END, DAIS_Y],       # помост
		[BAL_X0 - 0.1, BAL_X1 + 0.1, 6.0, 10.4, 2.1], [-BAL_X1 - 0.1, -BAL_X0 + 0.1, 6.0, 10.4, 2.1],   # парапеты лестницы
		[-THRONE_HX, THRONE_HX, THRONE_Z + THRONE_Z0, THRONE_Z + THRONE_Z1, DAIS_Y + 1.6],      # трон
	]
	for k in range(STAIR_N, 0, -1):                       # ступени — от верхней к нижней
		s.append([-STAIR_HX, STAIR_HX, STAIR_Z0 + STAIR_T * (k - 1), DAIS_Z0, STAIR_R * k])
	return s

## Центры колонн (вместе с полуколоннами у торцов)
static var PIERS: Array = _piers()
static func _piers() -> Array:
	var a := []
	for s in [-1.0, 1.0]:
		for z in [Z_GATE] + PIER_Z + [Z_END]: a.append(Vector2(s * PIER_X, z))
	return a

## Высота пола: помост, ступени, иначе 0
static func floorY(x: float, z: float) -> float:
	if z > 100.0: return roomFloor(x, z)   # комнаты замка стоят далеко от зала (cz = 250)
	var ax := absf(x)
	if z >= DAIS_Z0 and ax <= DAIS_HX:
		if ax <= THRONE_HX and z >= THRONE_Z + THRONE_Z0 and z <= THRONE_Z + THRONE_Z1: return DAIS_Y + 0.29
		return DAIS_Y
	if z >= STAIR_Z0 and ax <= STAIR_HX: return minf(DAIS_Y, (floorf((z - STAIR_Z0) / STAIR_T) + 1.0) * STAIR_R)
	return 0.0

## Пол комнаты: у Казарм — балкон (0) и плац ниже (yard.y), в остальных — 0
static func roomFloor(x: float, z: float) -> float:
	var R = regionAt(x, z)
	if not (R is Dictionary) or not R.has("yard"): return 0.0
	var Y: Dictionary = R.yard
	if z - float(R.cz) >= float(Y.bz0) and absf(x - float(R.cx)) <= float(Y.bx) + 0.6: return 0.0
	return float(Y.y)

## Казармы: на уровне балкона — его коробка (перила держат ниже railH), ниже и перед перилами — плац
static func _keepYard(R: Dictionary, p: Vector3, margin: float) -> Array:
	var Y: Dictionary = R.yard
	var cx := float(R.cx); var cz := float(R.cz)
	var lx := p.x - cx; var lz := p.z - cz
	var hit = null
	if lz >= float(Y.rail) - 0.05 and p.y > float(Y.y) + 2.0:
		var mx := float(Y.bx) - margin
		if lx > mx: lx = mx; hit = Vector3(1, 0, 0)
		elif lx < -mx: lx = -mx; hit = Vector3(-1, 0, 0)
		if lz > float(Y.bz1) - margin: lz = float(Y.bz1) - margin; hit = Vector3(0, 0, 1)
		elif p.y < float(Y.railH) and lz < float(Y.rail) + margin: lz = float(Y.rail) + margin; hit = Vector3(0, 0, -1)
	else:
		if lx > float(Y.x1) - margin: lx = float(Y.x1) - margin; hit = Vector3(1, 0, 0)
		elif lx < float(Y.x0) + margin: lx = float(Y.x0) + margin; hit = Vector3(-1, 0, 0)
		if lz > float(Y.z1) - margin: lz = float(Y.z1) - margin; hit = Vector3(0, 0, 1)
		elif lz < float(Y.z0) + margin: lz = float(Y.z0) + margin; hit = Vector3(0, 0, -1)
	p.x = cx + lx; p.z = cz + lz
	return [p, hit]

static func _outYard(R: Dictionary, p: Vector3) -> bool:
	var Y: Dictionary = R.yard
	var lx := p.x - float(R.cx); var lz := p.z - float(R.cz)
	if p.y > float(R.h) - 0.05 or p.y < float(Y.y) - 0.05: return true
	if lz > float(Y.bz0) - 0.05:
		if lz > float(Y.bz1) - 0.05 or absf(lx) > float(Y.bx): return p.y < 6.6   # стены донжона и лоджии
		return p.y < -0.05
	return lx < float(Y.x0) or lx > float(Y.x1) or lz < float(Y.z0)

## Подъём арки над пятой на расстоянии a от середины пролёта S (стрельчатая при H ≥ S/2, иначе лучковая)
static func _rise(a: float, S: float, H: float) -> float:
	var h := S * 0.5
	a = minf(absf(a), h)
	if H >= h - 1e-6:
		var R := (h * h + H * H) / S
		var xc := h - R
		return sqrt(maxf(0.0, R * R - (a - xc) * (a - xc)))
	var R2 := (h * h + H * H) / (2.0 * H)
	return (H - R2) + sqrt(maxf(0.0, R2 * R2 - a * a))

## Верх проёма аркады в точке z (между колоннами — по арке, над колонной — пята)
static func _arcadeTop(z: float) -> float:
	var a := z - (floorf(z / BAY) * BAY + BAY * 0.5)
	if absf(a) >= ARC_HW: return SPRING
	return SPRING + _rise(a, 2.0 * ARC_HW, ARC_H)

## Свод над точкой (по поперечной арке — нижняя оценка)
static func ceilY(x: float, z: float) -> float:
	var ax := absf(x)
	if ax <= NAVE_X: return NV_SPRING + _rise(ax, 2.0 * NAVE_X, NV_H)
	if ax <= PIER_X + WALL_T * 0.5: return _arcadeTop(z)
	return SPRING + _rise(ax - (AISLE_X - (AV_X0 + AV_X1) * 0.5), AV_X1 - AV_X0, AV_H)

# ===== Комнаты замка =====
# Комнаты стоят далеко от зала (переход через двери с затемнением). Здесь — общие проверки
# «где находится точка», чтобы обломки, брошенное оружие, руны и лучи упирались в стены комнаты.
static var ROOMS: Array = []

static func _rv(R, k: String) -> float:
	return float(R[k]) if R is Dictionary else float(R.get(k))

static func regionAt(x: float, z: float):
	for R in ROOMS:
		if absf(x - _rv(R, "cx")) < _rv(R, "hx") + 8 and absf(z - _rv(R, "cz")) < _rv(R, "hz") + 8: return R
	return null

## Отступ от стен зала: arenaMax ≥ 15 — «почти до стены» (17.5 − arenaMax), иначе как в прежнем круглом зале
static func _pad(margin: float, arenaMax: float) -> float:
	if arenaMax >= 15.0: return maxf(0.02, 17.5 - arenaMax)
	return maxf(margin, ARENA_R - arenaMax)

## Удержать точку в зале (стены, колонны, помост, лестница) или в комнате (коробка).
## keepIn ВОЗВРАЩАЕТ исправленную точку, keepInN — [точка, нормаль препятствия (от точки к нему) или null].
static func keepIn(p: Vector3, margin := 0.25, arenaMax := ARENA_R - 0.25) -> Vector3:
	return keepInN(p, margin, arenaMax)[0]

static func keepInN(p: Vector3, margin := 0.25, arenaMax := ARENA_R - 0.25) -> Array:
	var R = regionAt(p.x, p.z)
	var hit = null
	if R == null:
		# помост, ступени, парапеты
		for S in SOLIDS:
			if p.y >= S[4]: continue
			var x0: float = S[0] - margin; var x1: float = S[1] + margin; var z0: float = S[2] - margin
			if p.x <= x0 or p.x >= x1 or p.z <= z0 or p.z >= S[3]: continue
			var dz := p.z - z0; var dl := p.x - x0; var dr := x1 - p.x
			if dz <= dl and dz <= dr: p.z = z0; hit = Vector3(0, 0, 1)
			elif dl <= dr: p.x = x0; hit = Vector3(1, 0, 0)
			else: p.x = x1; hit = Vector3(-1, 0, 0)
		# колонны
		if p.y < SPRING:
			var rr := PIER_R + 0.12 + margin
			for c in PIERS:
				var d := Vector2(p.x - c.x, p.z - c.y)
				var l := d.length()
				if l >= rr: continue
				if l < 1e-4: d = Vector2(-signf(c.x), 0); l = 1.0
				p.x = c.x + d.x / l * rr; p.z = c.y + d.y / l * rr
				hit = Vector3(-d.x / l, 0, -d.y / l)
		# стены
		var pad := _pad(margin, arenaMax)
		var mx := AISLE_X - pad
		if p.x > mx: p.x = mx; hit = Vector3(1, 0, 0)
		elif p.x < -mx: p.x = -mx; hit = Vector3(-1, 0, 0)
		if p.z > Z_END - pad: p.z = Z_END - pad; hit = Vector3(0, 0, 1)
		elif p.z < Z_GATE + pad: p.z = Z_GATE + pad; hit = Vector3(0, 0, -1)
		return [p, hit]
	if R is Dictionary and R.has("yard"): return _keepYard(R, p, margin)
	if R is Dictionary and R.has("round"):
		# круглая башня: по радиусу от центра
		var rr: float = float(R.round) - margin
		var d2 := Vector2(p.x - float(R.cx), p.z - float(R.cz))
		if d2.length() > rr:
			var n2 := d2.normalized()
			p.x = float(R.cx) + n2.x * rr; p.z = float(R.cz) + n2.y * rr
			hit = Vector3(n2.x, 0, n2.y)
		return [p, hit]
	var cx := _rv(R, "cx"); var cz := _rv(R, "cz")
	var mxr := _rv(R, "hx") - margin; var mz := _rv(R, "hz") - margin
	var dx := p.x - cx; var dz2 := p.z - cz
	if dx > mxr: p.x = cx + mxr; hit = Vector3(1, 0, 0)
	elif dx < -mxr: p.x = cx - mxr; hit = Vector3(-1, 0, 0)
	if dz2 > mz: p.z = cz + mz; hit = Vector3(0, 0, 1)
	elif dz2 < -mz: p.z = cz - mz; hit = Vector3(0, 0, -1)
	return [p, hit]

## высота потолка в этой точке
static func ceilAt(x: float, z: float) -> float:
	var R = regionAt(x, z)
	return _rv(R, "h") if R != null else ceilY(x, z) - 0.55

## точка вылетела за стены/потолок или врезалась в колонну, помост, парапет (для снарядов и рун);
## ceil < 0 — по своду зала
static func outside(p: Vector3, arenaR := 17.2, ceil := -1.0) -> bool:
	var R = regionAt(p.x, p.z)
	if R != null:
		if R is Dictionary and R.has("yard"): return _outYard(R, p)
		return absf(p.x - _rv(R, "cx")) > _rv(R, "hx") - 0.05 or absf(p.z - _rv(R, "cz")) > _rv(R, "hz") - 0.05 or p.y > _rv(R, "h") - 0.05
	var pad := maxf(0.0, 17.5 - arenaR)
	if absf(p.x) > AISLE_X - pad or p.z < Z_GATE + pad or p.z > Z_END - pad: return true
	if p.y > (ceil if ceil >= 0 else ceilY(p.x, p.z) - 0.3): return true
	for S in SOLIDS:
		if p.y < S[4] and p.x > S[0] and p.x < S[1] and p.z > S[2] and p.z < S[3]: return true
	if p.y < SPRING:
		for c in PIERS:
			if Vector2(p.x - c.x, p.z - c.y).length() < PIER_R: return true
	return false

## длина луча внутри комнаты (пол, стены, потолок) или null, если точка в зале
static func roomRayLength(a: Vector3, dir: Vector3, mx: float):
	var R = regionAt(a.x, a.z)
	if R == null: return null
	var t := mx
	var lo := [_rv(R, "cx") - _rv(R, "hx"), roomFloor(a.x, a.z), _rv(R, "cz") - _rv(R, "hz")]
	var hi := [_rv(R, "cx") + _rv(R, "hx"), _rv(R, "h"), _rv(R, "cz") + _rv(R, "hz")]
	var o := [a.x, a.y, a.z]; var d := [dir.x, dir.y, dir.z]
	for i in 3:
		if absf(d[i]) < 1e-6: continue
		var tt: float = ((hi[i] if d[i] > 0 else lo[i]) - o[i]) / d[i]
		if tt > 0: t = minf(t, tt)
	return maxf(0.3, t)

# ---------- текстуры ----------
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
	var pillars: Array = []      # Vector3 — центры колонн (для брошенного оружия)
	var braziers: Array = []     # {pos: Vector3, dead: bool}
	var torches: Array = []      # {pos: Vector3, flame: Node3D}

	## огни зала для шейдера окружения (WorldMat): жаровни; погасшая жаровня не светит
	## + настроение зала: рассеянный свет слабее, своды тонут во мраке — огни и витражи читаются ярче
	func useHallLights() -> void:
		WorldMat.setScene(0.78, 0.5, 4.5, 12.0, 0.6)
		var L := []
		for b in braziers:
			if not b.dead: L.append({"pos": b.pos + Vector3(0, 0.35, 0), "color": 0xa050ff, "energy": 2.6, "range": 6.0, "flicker": 1.0})
		# алый отсвет трещин трона на помост и стены за ним
		L.append({"pos": Vector3(0, DAIS_Y + 1.9, THRONE_Z - 2.8), "color": 0xff3a6a, "energy": 4.2, "range": 7.0, "flicker": 0.4})
		WorldMat.setLights(L)
	var rune: M3
	var cup: Node3D   # кубок душ у трона: над ним вьются души
	var gate: G3
	var breakables: Array = []
	var grids: Array = []
	var CEIL_Y := 15.0
	var scene: Node3D
	var fx
	var dl: G3
	var dr: G3
	var state := {"doorOpen": 0.0, "doorTarget": 0.0}
	var tAcc := 0.0
	var lightIntensity := 18.0
	var lightBase := 18.0
	var lightCol = 0xb060ff
	var runeGlow: BasicMat     # светящиеся руны пола и лестницы — пульсируют

	func openGate(v) -> void: state.doorTarget = 1.0 if v else 0.0

	func update(dt: float, time: float) -> void:
		state.doorOpen += (state.doorTarget - state.doorOpen) * minf(1.0, dt * 2)
		dl.rotation.y = -state.doorOpen * 1.6; dr.rotation.y = state.doorOpen * 1.6
		if runeGlow:
			var k := 0.72 + 0.28 * sin(time * 1.6)
			runeGlow.color = Color(k, k, k)
		for i in torches.size():
			var T: Dictionary = torches[i]
			var f := 1.0 + 0.12 * sin(time * 11.0 + i * 1.7) + 0.08 * sin(time * 23.0 + i)
			T.flame.scale = Vector3(1.0 / f, f, 1.0 / f)
		tAcc += dt
		if tAcc > 0.05:
			tAcc = 0.0
			for b in braziers:
				if b.dead: continue
				fx.particles.spawn(b.pos + Vector3((randf() - 0.5) * 0.5, 0, (randf() - 0.5) * 0.5), Vector3(0, 1.4 + randf(), 0), 0xffd0ff if randf() < 0.3 else Toon.PURPLE, 0.35, 0.7, {"drag": 0.5})
			if cup != null and is_instance_valid(cup) and cup.visible and randf() < 0.6:
				fx.particles.spawn(cup.global_position + Vector3((randf() - 0.5) * 0.12, 0.3, (randf() - 0.5) * 0.12), Vector3(0, 0.35 + randf() * 0.3, 0), 0xc8b0ff if randf() < 0.5 else 0x8a60ff, 0.12, 1.1, {"drag": 0.8})
			for T in torches:
				if randf() < 0.5:
					fx.particles.spawn(T.pos + Vector3((randf() - 0.5) * 0.1, 0.1, (randf() - 0.5) * 0.1), Vector3(0, 1.0 + randf() * 0.6, 0), 0xffc060 if randf() < 0.5 else 0xff7030, 0.16, 0.45, {"drag": 0.6})
		lightIntensity = lightBase - 2 + sin(time * 7) * 1.5 + sin(time * 13) * 1
		Lights.point(0, Vector3(0, 4, -2), lightCol, lightIntensity, 20, 1.5)

	func setMood(m: String) -> void:
		var c := 0x241a30 if m == "hero" else 0x141626
		Lights.fog(c, 12, 42)
		RenderingServer.set_default_clear_color(Color.hex(c * 256 + 255))

	## освещение по времени суток Владыки: morning (багровый рассвет), court (день), council (сумерки), night
	const TIMES := {
		"morning": {"fog": 0x2a1420, "sky": 0xff9a8a, "ground": 0x3a2030, "hemi": 1.7, "dir": 0xffb090, "di": 1.6, "pl": 0xff6a50, "pi": 16.0, "shaft": 0xff9a7a, "sk": 1.0},
		"court": {"fog": 0x1a1c28, "sky": 0x9ea6c6, "ground": 0x2a2830, "hemi": 1.65, "dir": 0xfff0e4, "di": 1.45, "pl": 0xb060ff, "pi": 13.0, "shaft": 0xd8d4ff, "sk": 0.8},
		"council": {"fog": 0x1c1026, "sky": 0xb48ae8, "ground": 0x281834, "hemi": 1.4, "dir": 0xff9ad0, "di": 1.1, "pl": 0xd060ff, "pi": 18.0, "shaft": 0xff8ad8, "sk": 0.75},
		"night": {"fog": 0x06060e, "sky": 0x4c4ca0, "ground": 0x12101e, "hemi": 0.9, "dir": 0x8090ff, "di": 0.5, "pl": 0xff7a30, "pi": 22.0, "shaft": 0x7088ff, "sk": 0.4},
		"siege": {"fog": 0x200a0c, "sky": 0xff7a70, "ground": 0x301414, "hemi": 1.5, "dir": 0xffa080, "di": 1.5, "pl": 0xff3040, "pi": 20.0, "shaft": 0xff5a40, "sk": 0.85},
	}
	func setTime(k: String) -> void:
		var T: Dictionary = TIMES.get(k, TIMES.court)
		Lights.fog(T.fog, 12, 42)
		RenderingServer.set_default_clear_color(Color.hex(int(T.fog) * 256 + 255))
		Lights.hemi(T.sky, T.ground, T.hemi)
		Lights.directional(T.dir, T.di, Vector3(4, 10, 6))
		lightCol = T.pl; lightBase = T.pi
		Lights.point(0, Vector3(0, 4, -2), T.pl, T.pi, 20, 1.5)
		GlowFX.setShafts(T.shaft, T.sk)


# ---------- сборка зала ----------
static func _yaw(a: float) -> Basis: return Basis(Vector3.UP, a)

static func _item(xf: Transform3D) -> Dictionary:
	return {"pos": xf.origin, "quat": xf.basis.get_rotation_quaternion()}

static func buildWorld(scene: Node3D, fx) -> World:
	var W := World.new()
	W.scene = scene; W.fx = fx
	W.setTime("court")
	Lights.point_off(1)
	var hall := Node3D.new(); hall.name = "ThroneHall"
	scene.add_child(hall)
	var proxies := Node3D.new(); proxies.name = "Proxies"; hall.add_child(proxies)
	var px := func(pos: Vector3, size: Vector3) -> void:
		_breakProxy(W, proxies, Transform3D(Basis(), pos), size)

	# ---- пол с дорогой и рунами, лестница с помостом, парапеты ----
	hall.add_child(HallKit.mesh("hall_floor", 0))
	W.runeGlow = HallKit.glow("runes")
	hall.add_child(HallKit.mesh("hall_floor_runes", 0, W.runeGlow))
	hall.add_child(HallKit.mesh("hall_dais", 0.015))
	for s in ["R", "L"]:
		var bal := HallKit.mesh("hall_balustrade_" + s, 0.02)
		hall.add_child(bal)
		W.breakables.append({"mesh": bal, "mat": "stone", "hp": 150})
	for s in [-1.0, 1.0]:
		px.call(Vector3(s * (DAIS_HX - 0.1), DAIS_Y * 0.5, (DAIS_Z0 + Z_END) * 0.5), Vector3(0.2, DAIS_Y, Z_END - DAIS_Z0))
		px.call(Vector3(s * (BAL_X1 + 0.1 + DAIS_HX) * 0.5, DAIS_Y * 0.5, DAIS_Z0 + 0.1), Vector3(DAIS_HX - BAL_X1 - 0.1, DAIS_Y, 0.2))

	# ---- пролёты: стены нефа с трифорием и окнами, нервюры свода, боковые нефы ----
	var navR := []; var navL := []; var ribs := []; var aisR := []; var aisL := []
	for bz in BAY_Z:
		navR.append(Transform3D(Basis(), Vector3(PIER_X, 0, bz)))
		navL.append(Transform3D(Basis(), Vector3(-PIER_X, 0, bz)))
		ribs.append(Transform3D(Basis(), Vector3(0, 0, bz)))
		aisR.append(Transform3D(Basis(), Vector3(AISLE_X, 0, bz)))
		aisL.append(Transform3D(Basis(), Vector3(-AISLE_X, 0, bz)))
	HallKit.multi(hall, "hall_nave_wall_R", navR, 0.03)
	HallKit.multi(hall, "hall_nave_wall_L", navL, 0.03)
	HallKit.multi(hall, "hall_nave_ribs", ribs, 0.03)
	HallKit.multi(hall, "hall_aisle_bay_R", aisR, 0.03)
	HallKit.multi(hall, "hall_aisle_bay_L", aisL, 0.03)
	hall.add_child(HallKit.mesh("hall_tr_ribs_end", 0.03))
	hall.add_child(HallKit.mesh("hall_entrance", 0.03))
	hall.add_child(HallKit.mesh("hall_end", 0.03))

	# нижняя стена боковых нефов: в пролётах с дверью — стенка с проёмом, в остальных — цоколь и блоки
	var doorZ := {1.0: [], -1.0: []}
	for k in DOORS: doorZ[float(DOORS[k][0])].append(float(DOORS[k][1]))
	var lowItems := []; var sideItems := []
	var flip := Basis(Vector3(0, 0, 1), PI)   # перевёрнутый блок — другой рисунок швов
	for s in [-1.0, 1.0]:
		var sn := "R" if s > 0 else "L"
		var doorXf := []; var plinthXf := []
		var face := _yaw(-s * PI / 2)          # лицом в зал
		var wx: float = s * (AISLE_X + 0.3)    # центр блока: лицо — в плоскости стены
		for bz in BAY_Z:
			var xf := Transform3D(Basis(), Vector3(s * AISLE_X, 0, bz))
			if doorZ[s].has(bz):
				doorXf.append(xf)
				for e in [-1.0, 1.0]:
					px.call(Vector3(s * (AISLE_X - 0.1), (0.44 + LOW_TOP) * 0.5, bz + e * (DOOR_HW + 2.05) * 0.5), Vector3(0.2, LOW_TOP - 0.44, 2.05 - DOOR_HW))
				px.call(Vector3(s * (AISLE_X - 0.1), 4.15, bz), Vector3(0.2, 0.5, 2 * DOOR_HW))
			else:
				plinthXf.append(xf)
				var bw := 2.0 * 2.05 / 3.0; var bh := (LOW_TOP - 0.44) / 3.0
				for row in 3:
					for c in 3:
						var b: Basis = face * (flip if (row + c) % 2 == 1 else Basis())
						lowItems.append(_item(Transform3D(b, Vector3(wx, 0.44 + bh * (row + 0.5), bz - 2.05 + bw * (c + 0.5)))))
				px.call(Vector3(s * (AISLE_X - 0.1), 0.22, bz), Vector3(0.25, 0.44, 4.1))
			for row in 2:
				for e in [-1.0, 1.0]:
					var b2: Basis = face * (flip if (row + int(e > 0)) % 2 == 1 else Basis())
					sideItems.append(_item(Transform3D(b2, Vector3(wx, LOW_TOP + 0.65 + row * 1.3, bz + e * 1.575))))
			# пилястра, люнет над окном, стена нефа над аркадой — следы
			px.call(Vector3(s * (AISLE_X - 0.2), 3.2, bz - 2.5), Vector3(0.5, 6.45, 0.9))
			px.call(Vector3(s * (AISLE_X - 0.08), 8.25, bz), Vector3(0.16, 2.5, 4.1))
			px.call(Vector3(s * PIER_X, 12.7, bz), Vector3(WALL_T, 4.6, 5.0))
		px.call(Vector3(s * (AISLE_X - 0.2), 3.2, Z_END), Vector3(0.5, 6.45, 0.9))
		HallKit.multi(hall, "hall_aisle_door_" + sn, doorXf, 0.02)
		HallKit.multi(hall, "hall_plinth_" + sn, plinthXf, 0.02)
		for pz in [Z_GATE] + PIER_Z + [Z_END]:
			px.call(Vector3(s * PIER_X, 8.7, pz), Vector3(WALL_T, 3.6, 1.4))

	# витражи: боковые нефы, верхний ярус, тройные окна торцов
	var gAisle := []; var gHigh := []; var gTall := []; var gSide := []
	for s in [-1.0, 1.0]:
		for bz in BAY_Z:
			gAisle.append(_item(Transform3D(_yaw(-s * PI / 2), Vector3(s * (AISLE_X + 0.35), AW_SILL, bz))))
			gHigh.append(_item(Transform3D(_yaw(-s * PI / 2), Vector3(s * (PIER_X + 0.12), CL_SILL, bz))))
	for e in [[Z_GATE - 0.5, 0.0], [Z_END + 0.5, PI]]:
		gTall.append(_item(Transform3D(_yaw(e[1]), Vector3(0, 10.6, e[0]))))
		for x in [-2.7, 2.7]:
			gSide.append(_item(Transform3D(_yaw(e[1]), Vector3(x, 11.0, e[0]))))

	# распалубки свода нефа — по четыре в пролёте
	var wR := []; var wL := []; var wT := []
	for bz in BAY_Z:
		var xf := Transform3D(Basis(), Vector3(0, 0, bz))
		wR.append(_item(xf)); wL.append(_item(xf))
		wT.append(_item(xf)); wT.append(_item(Transform3D(_yaw(PI), Vector3(0, 0, bz))))

	var stone := HallKit.lit(); var glass := HallKit.glow("glass")
	W.grids = [
		{"tag": "wall", "items": lowItems, "geo": HallKit.geo("hall_block"), "mat": stone, "matName": "stone", "hp": 120, "outline": 0.02},
		{"tag": "wall", "items": sideItems, "geo": HallKit.geo("hall_block_side"), "mat": stone, "matName": "stone", "hp": 120, "outline": 0.02},
		{"tag": "glass", "items": gAisle, "geo": HallKit.geo("hall_glass_aisle"), "mat": glass, "matName": "glass", "hp": 16, "outline": 0.0},
		{"tag": "glass", "items": gHigh, "geo": HallKit.geo("hall_glass_high"), "mat": glass, "matName": "glass", "hp": 16, "outline": 0.0},
		{"tag": "glass", "items": gTall, "geo": HallKit.geo("hall_glass_tall"), "mat": glass, "matName": "glass", "hp": 16, "outline": 0.0},
		{"tag": "glass", "items": gSide, "geo": HallKit.geo("hall_glass_side"), "mat": glass, "matName": "glass", "hp": 16, "outline": 0.0},
		{"tag": "ceil", "items": wR, "geo": HallKit.geo("hall_web_side_R"), "mat": stone, "matName": "stone", "hp": 140, "outline": 0.03},
		{"tag": "ceil", "items": wL, "geo": HallKit.geo("hall_web_side_L"), "mat": stone, "matName": "stone", "hp": 140, "outline": 0.03},
		{"tag": "ceil", "items": wT, "geo": HallKit.geo("hall_web_tr"), "mat": stone, "matName": "stone", "hp": 140, "outline": 0.03},
	]
	W.CEIL_Y = CEIL_Y

	# торцы: стены у ворот и за троном (следы)
	for e in [[Z_GATE, -1.0], [Z_END, 1.0]]:
		var z: float = e[0] + e[1] * 0.2
		for s in [-1.0, 1.0]:
			px.call(Vector3(s * (3.75 + AISLE_X) * 0.5, 4.8, z), Vector3(AISLE_X - 3.75, 9.6, 0.4))
		px.call(Vector3(0, 15.1, z), Vector3(2 * NAVE_X, 11.0, 0.4))
	px.call(Vector3(0, 8.8, Z_GATE - 0.2), Vector3(2 * 3.6, 1.6, 0.4))
	px.call(Vector3(0, DAIS_Y + 4.4, Z_END + 0.2), Vector3(2 * 3.75, 8.8 - DAIS_Y, 0.4))

	# пещера за стенами и небо над сводом (видны сквозь проломы)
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
	caveTex.set_meta("repeat", Vector2(5, 1))
	var CR := 22.0; var CH := NV_TOP + 8
	var cave := M3.new(Geo.cylinder(CR, CR, CH, 32, 1, true), BasicMat.new({"map": caveTex, "side": T3.BACK, "fog": false}))
	cave.position.y = CH / 2 - 1; scene.add_child(cave)
	var skyTex := Toon.canvasTex(512, 512, func(c, w, h):
		var g = c.createRadialGradient(256, 256, 10, 256, 256, 256); g.addColorStop(0, "#2a1050"); g.addColorStop(1, "#07030c")
		c.fillStyle = g; c.fillRect(0, 0, w, h)
		for i in 400:
			c.fillStyle = "rgba(255,%d,255,%.2f)" % [220 + randf() * 35, 0.3 + randf() * 0.7]
			c.fillRect(randf() * w, randf() * h, 2 if randf() < 0.1 else 1, 2 if randf() < 0.1 else 1)
		c.fillStyle = "#f0e0ff"; c.shadowColor = "#d0a0ff"; c.shadowBlur = 30; c.beginPath(); c.arc(330, 190, 34, 0, 7); c.fill())
	var sky := M3.new(Geo.circle(60, 32), BasicMat.new({"map": skyTex, "fog": false}))
	sky.rotation.x = PI / 2; sky.position.y = NV_TOP + 3.0; scene.add_child(sky)

	# ---- колонны: база — статичная, ствол и капитель — ломаются; полуколонны у торцов — статичные ----
	var baseXf := []; var respXf := []; var respCap := []
	for c in PIERS:
		baseXf.append(Transform3D(Basis(), Vector3(c.x, 0, c.y)))
		px.call(Vector3(c.x, 0.275, c.y), Vector3(1.96, 0.55, 1.96))
		if absf(c.y) > Z_END - 0.1:
			respXf.append(Transform3D(Basis(), Vector3(c.x, 0.55, c.y)))
			respCap.append(Transform3D(Basis(), Vector3(c.x, SPRING - 0.6, c.y)))
	HallKit.multi(hall, "hall_pier_base", baseXf, 0.03)
	HallKit.multi(hall, "hall_pier_shaft", respXf, 0.035)
	HallKit.multi(hall, "hall_pier_cap", respCap, 0.03)
	var shafts := {}
	for s in [-1.0, 1.0]:
		for z in PIER_Z:
			var shaft := HallKit.mesh("hall_pier_shaft", 0.035); shaft.position = Vector3(s * PIER_X, 0.55, z); hall.add_child(shaft)
			var cap := HallKit.mesh("hall_pier_cap", 0.03); cap.position = Vector3(s * PIER_X, SPRING - 0.6, z); hall.add_child(cap)
			W.pillars.append(Vector3(s * PIER_X, 0, z))
			var sb := {"mesh": shaft, "mat": "stone", "hp": 260, "falls": [{"mesh": cap, "mat": "stone", "groundY": 0.2}]}
			W.breakables.append(sb)
			shafts[Vector2(s, z)] = sb
			# знамя на пилястре стены бокового нефа — лицом в зал
			var ban := HallKit.mesh("hall_banner", 0.0)
			ban.position = Vector3(s * (AISLE_X - 0.68), SPRING - 0.7, z)
			ban.rotation.y = -s * PI / 2
			hall.add_child(ban)
			W.breakables.append({"mesh": ban, "mat": "cloth", "hp": 25})
	# стрельчатые арки аркады: держатся на соседних колоннах
	for s in [-1.0, 1.0]:
		for bz in BAY_Z:
			var arch := HallKit.mesh("hall_arcade", 0.035)
			arch.position = Vector3(s * PIER_X, SPRING, bz)
			hall.add_child(arch)
			W.breakables.append({"mesh": arch, "mat": "stone", "hp": 200})
			for e in [-1.0, 1.0]:
				var key := Vector2(s, bz + e * BAY * 0.5)
				if shafts.has(key): shafts[key].falls.append({"mesh": arch, "mat": "stone", "groundY": 0.4})
	# знамёна по сторонам ворот
	for s in [-1.0, 1.0]:
		var ban := HallKit.mesh("hall_banner", 0.0)
		ban.position = Vector3(s * 4.2, 9.4, Z_GATE + 0.06)
		hall.add_child(ban)
		W.breakables.append({"mesh": ban, "mat": "cloth", "hp": 25})

	# ---- жаровни с фиолетовым огнём вдоль дороги и на помосте ----
	var brz := []
	for z in [-8.6, -3.6, 1.4]:
		for s in [-1.0, 1.0]: brz.append(Vector3(s * 4.45, 0, z))
	for s in [-1.0, 1.0]: brz.append(Vector3(s * 3.85, DAIS_Y, 10.2))
	for p in brz:
		var st := HallKit.mesh("hall_brazier_stand", 0.015); st.position = p; st.rotation.y = randf() * TAU; hall.add_child(st)
		var b := HallKit.mesh("hall_brazier_bowl", 0.015); b.position = p + Vector3(0, 0.45, 0); hall.add_child(b)
		var fire := {"pos": p + Vector3(0, 0.82, 0), "dead": false}
		W.braziers.append(fire)
		var out := func(_b): fire.dead = true; W.useHallLights()
		var relit := func(_b): fire.dead = false; W.useHallLights()
		W.breakables.append({"mesh": b, "mat": "metal", "hp": 60, "onBreak": out, "onReset": relit})
		W.breakables.append({"mesh": st, "mat": "metal", "hp": 50, "falls": [{"mesh": b, "mat": "metal", "groundY": 0.15}], "onBreak": out, "onReset": relit})

	# ---- факелы у ворот и за троном ----
	var tXf := []
	for t in [[Vector3(-4.3, 3.2, Z_GATE), 0.0], [Vector3(4.3, 3.2, Z_GATE), 0.0], [Vector3(-4.6, 4.0, Z_END), PI], [Vector3(4.6, 4.0, Z_END), PI]]:
		var xf := Transform3D(_yaw(t[1]), t[0])
		tXf.append(xf)
		var fp: Vector3 = xf * Vector3(0, 0.2, 0.44)
		var fl := HallKit.mesh("hall_torch_flame", 0.0, HallKit.glow("flame"))
		fl.position = fp; hall.add_child(fl)
		W.torches.append({"pos": fp, "flame": fl})
	HallKit.multi(hall, "hall_torch", tXf, 0.015)
	W.useHallLights()

	# ---- атмосфера: ореолы огня (имитация свечения) и лучи из витражей ----
	var halos := []
	for b in W.braziers: halos.append({"pos": b.pos + Vector3(0, 0.25, 0), "color": 0xa050ff, "size": 1.7, "k": 0.55, "flicker": 1.0})
	for T in W.torches: halos.append({"pos": T.pos + Vector3(0, 0.12, 0), "color": 0xff8a30, "size": 0.9, "k": 0.6, "flicker": 1.0})
	GlowFX.halos(hall, halos, "HallHalos")
	var sh := []
	for x in [-2.7, 0.0, 2.7]:   # три окна над троном: лучи падают на трон и помост
		sh.append({"from": Vector3(x, 14.2 if x != 0.0 else 14.8, Z_END - 0.3), "dir": Vector3(-x * 0.04, -0.82, -0.57), "len": 15.0, "width": 1.5 if x != 0.0 else 1.9, "color": 0xe8c8ff, "k": 0.26})
	for bz in BAY_Z:             # окна правого бокового нефа: свет наискось через неф
		sh.append({"from": Vector3(AISLE_X + 0.2, AW_SILL + 2.2, bz), "dir": Vector3(-0.78, -0.58, -0.22), "len": 11.0, "width": 1.4, "color": 0xffffff, "k": 0.3})
	GlowFX.shafts(hall, sh, "HallShafts")

	# ---- ворота: стрельчатый портал, створки на петлях, череп-замок ----
	var gate := G3.new(); gate.name = "Gate"
	gate.add_child(HallKit.mesh("hall_gate_frame", 0.04))
	var skull := HallKit.mesh("hall_gate_skull", 0.025); skull.position = Vector3(0, 8.55, 0.85); gate.add_child(skull)
	var dl := G3.new(); var dr := G3.new()
	var dlm := HallKit.mesh("hall_gate_door_L", 0.03); dl.add_child(dlm); dl.position = Vector3(-2.5, 0, 0)
	var drm := HallKit.mesh("hall_gate_door_R", 0.03); dr.add_child(drm); dr.position = Vector3(2.5, 0, 0)
	gate.add_child(dl); gate.add_child(dr)
	W.dl = dl; W.dr = dr
	W.breakables.append({"mesh": dlm, "mat": "wood", "hp": 160})
	W.breakables.append({"mesh": drm, "mat": "wood", "hp": 160})
	W.breakables.append({"mesh": skull, "mat": "bone", "hp": 80})
	var darkness := M3.new(Geo.plane(5.2, 8.4), BasicMat.new({"color": 0x000000}))
	darkness.position = Vector3(0, 4.2, -3.4); gate.add_child(darkness)
	gate.position = Vector3(0, 0, Z_GATE - 0.35)
	scene.add_child(gate); W.gate = gate
	for s in [-1, 1]:
		_breakProxy(W, gate, Transform3D(Basis(), Vector3(s * 3.05, 2.5, -0.05)), Vector3(1.1, 5.0, 1.5))

	# ---- трон на помосте (по референсу): основание, сиденье, подлокотники, спинка, бивни, череп, крылья ----
	var throne := G3.new(); throne.name = "Throne"
	var parts := {}
	for nm in ["plinth", "seat", "arms", "back", "tusks_L", "tusks_R", "skull", "wing_L", "wing_R"]:
		var m := HallKit.mesh("hall_throne_" + nm, 0.02 if nm in ["wing_L", "wing_R", "tusks_L", "tusks_R"] else 0.025)
		throne.add_child(m); parts[nm] = m
	throne.position = Vector3(0, DAIS_Y, THRONE_Z)
	scene.add_child(throne)
	var topFalls := []
	for nm in ["skull", "tusks_L", "tusks_R", "wing_L", "wing_R"]:
		topFalls.append({"mesh": parts[nm], "mat": "bone", "groundY": 0.15})
	W.breakables.append({"mesh": parts.plinth, "mat": "stone", "hp": 1e9, "box": true, "fixed": true})   # основание — только следы
	W.breakables.append({"mesh": parts.seat, "mat": "stone", "hp": 170})
	W.breakables.append({"mesh": parts.arms, "mat": "stone", "hp": 150})
	W.breakables.append({"mesh": parts.back, "mat": "stone", "hp": 260, "falls": topFalls})
	W.breakables.append({"mesh": parts.skull, "mat": "bone", "hp": 70})
	for nm in ["tusks_L", "tusks_R", "wing_L", "wing_R"]:
		W.breakables.append({"mesh": parts[nm], "mat": "bone", "hp": 80})

	# гонг созыва слева от трона, кубок душ на тумбе справа
	var gong := HallKit.mesh("prop_gong", 0.02); gong.position = Vector3(-4.3, DAIS_Y, 13.3); gong.rotation.y = -0.45; hall.add_child(gong)
	var mallet := HallKit.mesh("prop_gong_mallet", 0.01); mallet.position = Vector3(-3.55, DAIS_Y + 0.02, 12.7); mallet.rotation = Vector3(0, 0.8, 1.35); hall.add_child(mallet)
	W.breakables.append({"mesh": gong, "mat": "metal", "hp": 180})
	W.breakables.append({"mesh": mallet, "mat": "wood", "hp": 30})
	var ped := HallKit.mesh("prop_pedestal", 0.015); ped.position = Vector3(4.3, DAIS_Y, 13.3); hall.add_child(ped)
	var cup := HallKit.mesh("prop_chalice", 0.01); cup.position = Vector3(4.3, DAIS_Y + 0.99, 13.3); cup.rotation.y = 2.6; hall.add_child(cup)
	W.breakables.append({"mesh": ped, "mat": "stone", "hp": 90, "falls": [{"mesh": cup, "mat": "metal", "groundY": 0.12}]})
	W.breakables.append({"mesh": cup, "mat": "metal", "hp": 40})
	W.cup = cup
	return W

## Неразрушаемая архитектура: невидимая коробка, на которой остаются следы ударов и магии
static func _breakProxy(W: World, parent: Node3D, xf: Transform3D, size: Vector3) -> void:
	var m := HallKit.proxy(parent, xf, size)
	W.breakables.append({"mesh": m, "mat": "stone", "hp": 1e9, "box": true, "fixed": true})
