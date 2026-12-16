## Порт magic.js: фиолетовая магия, приёмы оружия и способности Повелителя.
##
## Отличия от JS (для стыковки):
## - Снаряд игрока — Dictionary: {kind, mesh, vel, life, radius, dmg, force, pierce, cutter, groundHit,
##   update: Callable(s, dt), explode: Callable(s), onHit: Callable(s, e), onEnd: Callable(s)}.
##   PlayerShots.add дополняет отсутствующие ключи значениями null/false, поэтому s.explode, s.vel,
##   s.dmg, s.cutter всегда читаются (Destruct.projectile(B, s, pos) может обращаться к ним напрямую).
##   s.hitSet — Dictionary {враг: true} (вместо Set).
## - castBig(game, kind, getAim: Callable, power): getAim.call() → {origin: Vector3, dir: Vector3}.
## - fingerTick(..., st: Dictionary): st.t, st.cd, st.beam хранятся в словаре (как объект в JS).
## - Враги: e.center() / e.headPos() вызываются БЕЗ аргумента и должны возвращать новый Vector3.
## - Петля звука (sfx.loop): Dictionary {set: Callable(v, r), stop: Callable()} или объект с методами
##   setv(v, r) / stop() (у Object метод set занят). См. _loopSet.
## - WEAPONS реэкспортируется как Magic.getWEAPONS() (ленивая загрузка weapons.gd).
class_name Magic
extends RefCounted

const PURPLE := 0xa040ff
const PURPLE_HOT := 0xd890ff
const UP := Vector3(0, 1, 0)

const SPELLS := [
	{"id": "orb", "name": "Сфера Бездны", "cost": 14, "charge": 0.7, "finger": "needle", "desc": "взрывающийся снаряд"},
	{"id": "bolt", "name": "Фиолетовая молния", "cost": 18, "charge": 0.8, "finger": "zap", "desc": "бьёт цепочкой"},
	{"id": "shards", "name": "Аметистовые осколки", "cost": 16, "charge": 0.7, "finger": "needle", "desc": "веер режущих кристаллов"},
	{"id": "scythe", "name": "Серп Луны", "cost": 22, "charge": 0.9, "finger": "laser", "desc": "летящий серп отсекает части тела"},
	{"id": "spikes", "name": "Шипы Бездны", "cost": 24, "charge": 1.0, "finger": "laser", "desc": "кристаллы из-под земли"},
	{"id": "chains", "name": "Цепи Бездны", "cost": 20, "charge": 0.8, "finger": "hook", "desc": "притягивают врагов к тебе"},
	{"id": "hole", "name": "Чёрная дыра", "cost": 42, "charge": 1.3, "finger": "zap", "desc": "затягивает врагов"},
]
## Магия указательного пальца: работает, пока держишь хват с вытянутым пальцем.
const FINGER := {
	"needle": {"name": "Иглы Бездны", "perSec": 18},
	"zap": {"name": "Разряд", "perSec": 16},
	"laser": {"name": "Перст Смерти", "perSec": 24},
	"hook": {"name": "Крюк-цепь", "perSec": 0},
}
## Мощная магия двумя руками: соедини заряженные ладони, затем отпусти.
const BIG := {
	"meteor": {"name": "Звездопад", "hint": "руки вверх"},
	"nova": {"name": "Сверхновая", "hint": "руки вниз"},
	"beam": {"name": "Луч Бездны", "hint": "руки вперёд"},
}
const SKILLS := {
	"sword": "Разрез Бездны", "axe": "Секира-бумеранг", "hammer": "Сокрушение земли", "daggers": "Веер кинжалов", "spear": "Пронзающий бросок",
	"scythe": "Жатва", "mace": "Сокрушение земли", "katana": "Лунный разрез", "halberd": "Пронзающий бросок",
}

# ---------- общие ресурсы (создаются лениво) ----------
static var _R := {}
static func _res() -> Dictionary:
	if not _R.is_empty(): return _R
	var tail := Geo.cone(1, 1, 10, 1, true); tail.translate(0, -0.5, 0); tail.rotateX(-PI / 2)
	_R["tailGeo"] = tail
	var sh := Geo.octa(0.07, 0); sh.scale(0.6, 2.2, 0.6)
	_R["shardGeo"] = sh
	_R["shardMat"] = BasicMat.new({"color": 0xe8c0ff})
	_R["hookGeo"] = Geo.cone(0.07, 0.22, 4)
	_R["hookMat"] = BasicMat.new({"color": 0xd8a0ff})
	_R["orbGeo"] = Geo.sphere(0.2, 14, 10)
	_R["orbCore"] = BasicMat.new({"color": 0xf0d0ff})
	_R["orbHalo"] = BasicMat.new({"color": PURPLE, "transparent": true, "opacity": 0.5, "additive": true, "depthWrite": false})
	var sp := Geo.cone(0.22, 1.6, 5); sp.translate(0, 0.8, 0)
	_R["spikeGeo"] = sp
	_R["spikeMat"] = Toon.toon(0xb060ff, {"emissive": 0x5010a0})
	var bg := Geo.cylinder(1, 1, 1, 8, 1, true); bg.translate(0, 0.5, 0); bg.rotateX(PI / 2)
	_R["beamGeo"] = bg
	_R["holeCore"] = Geo.sphere(0.45, 16, 12)
	_R["holeRim"] = Geo.sphere(0.55, 16, 12)
	_R["holeDisk"] = Geo.ring(0.6, 1.6, 32)
	return _R

# ---------- внешние модули (грузим лениво: порядок сборки не важен) ----------
static var _world_s = null
static var _weapons_s = null
static func _W():
	if _world_s == null and ResourceLoader.exists("res://src/world.gd"): _world_s = load("res://src/world.gd")
	return _world_s
static func _Wp():
	if _weapons_s == null and ResourceLoader.exists("res://src/weapons.gd"): _weapons_s = load("res://src/weapons.gd")
	return _weapons_s

## world.outside(p) (с её значениями по умолчанию)
static func outside(p: Vector3) -> bool:
	var W = _W()
	if W: return W.outside(p)
	return Vector2(p.x, p.z).length() > 17.2 or p.y > 11.6

## world.keepIn: возвращает исправленный вектор
static func keepIn(p: Vector3, margin := 0.25, arenaMax := 11.25) -> Vector3:
	var W = _W()
	if W:
		var r = W.keepIn(p, margin, arenaMax)
		return r if r is Vector3 else p
	var r := Vector2(p.x, p.z).length()
	if r > arenaMax: p.x *= arenaMax / r; p.z *= arenaMax / r
	return p

static func getWEAPONS():
	var w = _Wp()
	return w.WEAPONS if w else []

static func _buildWeaponMesh(def) -> Node3D:
	return _Wp().buildWeaponMesh(def)

# ---------- мелкие помощники ----------
static func _b(o, k: String) -> bool:
	if o == null: return false
	var v = o.get(k)
	return v != null and v != false and v != 0
static func _num(o, k: String, d := 0.0) -> float:
	var v = o.get(k)
	return float(v) if v != null else d
static func _has(o, m: String) -> bool:
	return o != null and o is Object and o.has_method(m)
static func _setLen(v: Vector3, l: float) -> Vector3:
	return v.normalized() * l
static func _rv(s := 1.0) -> Vector3:
	return Vector3((randf() - 0.5) * s, (randf() - 0.5) * s, (randf() - 0.5) * s)
## Сбор опций без null-ключей (в JS undefined просто отсутствовал)
static func _o(d: Dictionary) -> Dictionary:
	var r := {}
	for k in d:
		if d[k] != null: r[k] = d[k]
	return r
static func _loopSet(h, v, r = null) -> void:
	if h == null: return
	if h is Dictionary:
		var f = h.get("set")
		if f is Callable: f.call(v, r)
	elif h.has_method("setv"): h.setv(v, r)
	elif h.has_method("set_vol"): h.set_vol(v, r)
static func _loopStop(h) -> void:
	if h == null: return
	if h is Dictionary:
		var f = h.get("stop")
		if f is Callable: f.call()
	elif h.has_method("stop"): h.stop()

const _SHOT_KEYS := ["update", "explode", "onHit", "onEnd", "vel", "kind", "force"]
static func _shot_defaults(s: Dictionary) -> void:
	for k in _SHOT_KEYS:
		if not s.has(k): s[k] = null
	for k in ["pierce", "cutter", "groundHit"]:
		if not s.has(k): s[k] = false
	if not s.has("dmg"): s["dmg"] = 0.0
	if not s.has("radius"): s["radius"] = 0.1
	if not s.has("life"): s["life"] = 1.0

# ================= Снаряды игрока =================
class PlayerShots extends RefCounted:
	var game
	var list := []
	func _init(g) -> void: game = g
	func add(s: Dictionary) -> Dictionary:
		Magic._shot_defaults(s)
		# вид с утёса: до деревни внизу десятки метров — снаряд летит втрое дольше
		var C = game.get("castle")
		if C != null and C.room != null and C.room.has("vista"): s.life = float(s.life) * 3.0
		s["hitSet"] = {}; s["t"] = 0.0
		T3.add(game.scene, s.mesh); list.append(s)
		return s
	func update(dt: float) -> void:
		var g = game
		for i in range(list.size() - 1, -1, -1):
			if i >= list.size(): continue
			var s: Dictionary = list[i]
			s.t += dt
			if s.update != null: s.update.call(s, dt)
			else: s.mesh.position += s.vel * dt
			var pos: Vector3 = s.mesh.position
			var end: bool = s.t > s.life
			for e in g.targets():
				if e.dead or s.hitSet.has(e): continue
				if e.center().distance_to(pos) < s.radius + e.radius + 0.1:
					s.hitSet[e] = true
					if s.onHit != null: s.onHit.call(s, e); end = true; break
					if s.explode != null: end = true; break
					var cut = null
					if s.cutter and s.vel != null:
						var side: Vector3 = (s.vel as Vector3).cross(Magic.UP).normalized() * 0.5
						cut = {"a": pos + side, "b": pos - side}
					var v: Vector3 = s.vel if s.vel != null else Vector3(0, 0, 1)
					g.hitEnemy(e, s.dmg, v, s.force if s.force != null else 3, Magic._o({"src": s.kind, "cut": cut, "at": pos}))
					if not s.pierce: end = true; break
			if not end and g.destruct:
				var B = g.destruct.hitSphere(pos, s.radius)
				if B:
					g.destruct.projectile(B, s, pos)
					if not s.pierce or s.explode != null: end = true
			if not end and s.groundHit and pos.y < (0.05 if pos.z < 100.0 else Arena.floorY(pos.x, pos.z) + 0.05): end = true
			if not end and s.t > 0.05 and Magic.outside(pos): end = true
			if end:
				if s.explode != null: s.explode.call(s)
				T3.detach(s.mesh)
				if s.onEnd != null: s.onEnd.call(s)
				s.mesh.queue_free()
				if i < list.size() and is_same(list[i], s): list.remove_at(i)
				else: list.erase(s)
	func clear() -> void:
		for s in list:
			T3.detach(s.mesh)
			if s.onEnd != null: s.onEnd.call(s)
			s.mesh.queue_free()
		list.clear()

## Урон по площади (+ разрушение объектов). opts: {src, falloff, lift, stun}
static func aoe(game, center: Vector3, radius: float, dmg: float, force := 4.0, opts := {}) -> void:
	const CRATER := {"meteor": 1.1, "slam": 1.3, "spikes": 0.7, "nova": 2.6}
	var src = opts.get("src")
	if game.destruct: game.destruct.blast(center, radius, dmg, _o({"src": src, "force": force, "falloff": bool(opts.get("falloff", false)), "crater": CRATER.get(src)}))
	for e in game.targets():
		if e.dead: continue
		var c: Vector3 = e.center()
		var d := Vector2(c.x - center.x, c.z - center.z).length()
		if d < radius + e.radius and absf(c.y - center.y) < radius + 1:
			var v := Vector3(c.x - center.x, 0, c.z - center.z)
			if v.length_squared() < 1e-4: v = Vector3(0, 0, 1)
			game.hitEnemy(e, dmg * ((1 - 0.5 * d / radius) if opts.get("falloff", false) else 1.0), v, force, _o({"src": src if src else "aoe", "lift": opts.get("lift"), "stun": opts.get("stun"), "quiet": true}))

## Точка на земле по лучу (или в 8 м впереди)
## Точка на полу, куда смотрит луч. Пол — Arena.floorY (помост, ступени, плац казарм, дно долины под утёсом):
## если луч уходит за край уступа, целимся в то, что внизу (на видах с утёса — в 5 раз дальше).
static func groundPoint(origin: Vector3, dir: Vector3, mx := 16.0) -> Vector3:
	var C = _castle()
	if C != null and C.room != null and C.room.has("vista"): mx *= 5.0
	if dir.y < -0.05:
		var t := -origin.y / dir.y
		var p := origin + dir * t
		var fy := Arena.floorY(p.x, p.z)
		if fy < -0.5:
			t = (fy - origin.y) / dir.y; p = origin + dir * t
			fy = Arena.floorY(p.x, p.z)
		if t < mx:
			p.y = fy; return p
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	var q := origin + flat * 8; q.y = Arena.floorY(q.x, q.z)
	return q

static func _castle():
	var ml = Engine.get_main_loop()
	if not (ml is SceneTree): return null
	for n in (ml as SceneTree).root.get_children():
		var c = n.get("castle")
		if c != null: return c
	return null

# ================= Заклинания =================
static func castSpell(game, id: String, origin: Vector3, dir: Vector3, power := 1.0) -> void:
	var R := _res()
	var fx = game.fx; var P = fx.particles
	var mult: float = game.player.dmgMult * power
	var sz := sqrt(power)
	game.sfx.magic()
	P.burst(origin, 14, PURPLE_HOT, 2, 0.12, 0.4, {"star": true})
	if id == "orb":
		var m := M3.new(R.orbGeo, R.orbCore); m.scale = Vector3.ONE * sz
		var halo := M3.new(R.orbGeo, R.orbHalo); halo.scale = Vector3.ONE * 1.8; m.add_child(halo)
		m.position = origin
		game.shots.add({"kind": "orb", "mesh": m, "vel": dir * 13, "life": 2.5, "radius": 0.25, "dmg": 0, "groundHit": true,
			"update": func(s, dt):
				s.mesh.position += s.vel * dt
				halo.scale = Vector3.ONE * (1.6 + sin(s.t * 30) * 0.3)
				P.spawn(s.mesh.position, _rv(), PURPLE, 0.3, 0.4),
			"explode": func(s):
				var c: Vector3 = s.mesh.position; c.y = maxf(c.y, Arena.floorY(c.x, c.z) + 0.3)
				Vfx.explosion(fx, c, 1.6 * sz, {"sparks": 45, "height": 3})
				aoe(game, c, 2.2 * sz, 40 * mult, 5, {"src": "orb", "falloff": true, "lift": 3})
				game.sfx.boom()})
	elif id == "bolt":
		# цепная молния
		var targets := []
		for e in game.targets():
			if not e.dead: targets.append(e)
		var first = null; var best := 0.8
		for e in targets:
			var v: Vector3 = e.center() - origin; var d := v.length(); v = v.normalized()
			var score := v.dot(dir) - d * 0.008
			if d < 25 and score > best: best = score; first = e
		var pts := [origin]
		if first == null:
			pts.append(origin + dir * 8); fx.bolt(pts, 0xc080ff, 0.04); game.sfx.zap(); return
		var hit := {}
		var cur = first
		var j := 0
		while j < 5 and cur != null:
			hit[cur] = true; pts.append(cur.center())
			game.hitEnemy(cur, 30 * mult, cur.center() - pts[pts.size() - 2], 2, {"src": "bolt", "stun": 0.8})
			P.burst(cur.center(), 16, 0xe0b0ff, 3, 0.15, 0.4, {"star": true})
			var nx = null; var nd := 6.0
			for e in targets:
				if hit.has(e) or e.dead: continue
				var d: float = e.center().distance_to(cur.center())
				if d < nd: nd = d; nx = e
			cur = nx
			j += 1
		fx.bolt(pts, 0xc080ff, 0.05, 0.3)
		fx.screenFlash(0xc080ff, 0.12, 4)
		game.sfx.zap()
	elif id == "spikes":
		var gp := groundPoint(origin, dir)
		fx.ring(gp, PURPLE, 2.2, 0.35)
		game.later(0.28, func():
			var grp := G3.new(); grp.position = gp
			var n := 9
			for i in n:
				var sp := Toon.mesh(R.spikeGeo, R.spikeMat, 0.02)
				var a := i / float(n) * PI * 2; var r := 0.0 if i == 0 else (0.6 + randf() * 1.1) * sz
				sp.position = Vector3(cos(a) * r, 0, sin(a) * r)
				sp.rotation = Vector3((randf() - 0.5) * 0.6, randf() * 3, (randf() - 0.5) * 0.6)
				sp.userData["s"] = 0.6 + randf() * 0.8
				grp.add_child(sp)
			fx.add(grp, 1.3, func(_it, k, _dt = 0.0):
				for sp in grp.get_children():
					var s: float = sp.userData.s * ((k / 0.12) if k < 0.12 else ((1 - k) / 0.25 if k > 0.75 else 1.0))
					sp.scale = Vector3.ONE * maxf(1e-4, s), func(): pass)
			P.burst(gp + Vector3(0, 0.3, 0), 40, PURPLE, 5, 0.25, 0.6, {"star": true, "up": 1.5})
			aoe(game, gp, 2.0 * sz, 50 * mult, 1.5, {"src": "spikes", "lift": 7, "stun": 1})
			game.sfx.boom())
	elif id == "shards":
		# веер аметистовых осколков: режут то, через что пролетают
		var n := roundi(5 + 4 * power)
		for i in n:
			var d := (dir.rotated(UP, (i / float(n - 1) - 0.5) * 0.5) + Vector3(0, (randf() - 0.5) * 0.12, 0)).normalized()
			var m := M3.new(R.shardGeo, R.shardMat)
			m.position = origin
			m.quaternion = Quaternion(UP, d)
			game.shots.add({"kind": "shard", "mesh": m, "vel": d * 22, "life": 0.9, "radius": 0.12, "dmg": 15 * mult, "force": 2, "cutter": true, "groundHit": true,
				"update": func(s, dt):
					s.mesh.position += s.vel * dt
					if randf() < 0.4: P.spawn(s.mesh.position, Vector3.ZERO, PURPLE_HOT, 0.08, 0.2, {"star": true})})
		game.sfx.zap()
	elif id == "scythe":
		# Серп Луны: горизонтальный полумесяц, пролетает насквозь и отсекает части тела
		var flat := Vector3(dir.x, clampf(dir.y, -0.15, 0.15), dir.z).normalized()
		var geo := Geo.torus(0.85 * sz, 0.05, 4, 24, PI * 0.9)
		var mat := BasicMat.new({"color": 0xe0b0ff, "transparent": true, "additive": true, "depthWrite": false, "side": T3.DOUBLE})
		var m := M3.new(geo, mat)
		var glow := M3.new(Geo.torus(0.85 * sz, 0.14, 4, 24, PI * 0.9), BasicMat.new({"color": PURPLE, "transparent": true, "opacity": 0.45, "additive": true, "depthWrite": false}))
		m.add_child(glow)
		m.position = origin; m.position.y = maxf(0.5, origin.y)
		# плоскость серпа горизонтальна, выпуклость вперёд
		var X := Vector3(flat.x, 0, flat.z).normalized().rotated(UP, -PI * 0.45)
		var Y := UP.cross(X)
		m.quaternion = Basis(X, Y, UP).get_rotation_quaternion()
		game.shots.add({"kind": "scythe", "mesh": m, "vel": flat * 15, "life": 1.1, "radius": 0.75 * sz, "dmg": 36 * mult, "pierce": true, "force": 4, "cutter": true,
			"update": func(s, dt):
				s.mesh.position += s.vel * dt
				mat.opacity = 1 - maxf(0, s.t - 0.8) * 3
				for i in 2: P.spawn(s.mesh.position + Vector3((randf() - 0.5) * 1.4, 0, (randf() - 0.5) * 1.4), Vector3.ZERO, PURPLE, 0.15, 0.3, {"star": true}),
			"onEnd": func(_s): pass})
		game.sfx.swing(true)
	elif id == "chains":
		# Цепи Бездны: три цепи веером, каждая притягивает первого, в кого попала
		var n := 5 if power > 1.2 else 3
		for i in n:
			var d := dir.rotated(UP, (i / float(n - 1) - 0.5) * 0.45).normalized()
			var m := M3.new(R.hookGeo, R.hookMat); m.position = origin
			m.quaternion = Quaternion(UP, d)
			var from := origin
			game.shots.add({"kind": "chain", "mesh": m, "vel": d * 24, "life": 0.6, "radius": 0.3, "dmg": 0, "force": 0,
				"update": func(s, dt):
					s.mesh.position += s.vel * dt
					_chainLinks(game, from, s.mesh.position, 0.02),
				"explode": func(_s): pass,
				"onHit": func(_s, e): yank(game, e, 10 * mult)})
		if _has(game.sfx, "whoosh"): game.sfx.whoosh()
	elif id == "hole":
		var gp := groundPoint(origin, dir); gp.y += 0.9
		var grp := G3.new(); grp.position = gp
		var core := M3.new(R.holeCore, BasicMat.new({"color": 0x000000}))
		var rim := M3.new(R.holeRim, BasicMat.new({"color": PURPLE, "transparent": true, "opacity": 0.6, "additive": true, "side": T3.BACK, "depthWrite": false}))
		var disk := M3.new(R.holeDisk, BasicMat.new({"color": 0xa040ff, "transparent": true, "opacity": 0.7, "additive": true, "side": T3.DOUBLE, "depthWrite": false}))
		disk.rotation.x = -PI / 2 + 0.3
		grp.add_child(core); grp.add_child(rim); grp.add_child(disk)
		var st := {"tick": 0.0, "boomed": false}
		fx.add(grp, 4.2, func(_it, k, dt = 0.016):
			if not dt: dt = 0.016
			disk.rotation.z += dt * 4
			var s: float = (k / 0.1) if k < 0.1 else (1 + (k - 0.9) * 20 if k > 0.9 else 1.0)
			grp.scale = Vector3.ONE * (maxf(0.01, 1 - (k - 0.9) * 10) if k > 0.9 else maxf(1e-4, s))
			for i in 3:
				var a := randf() * 6.28; var r := 3 + randf() * 2
				var p := Vector3(gp.x + cos(a) * r, gp.y - 0.7 + randf() * 2, gp.z + sin(a) * r)
				P.spawn(p, (gp - p) * 1.5, 0xffffff if randf() < 0.3 else PURPLE, 0.2, 0.6, {"drag": 0})
			st.tick += dt
			for e in game.targets():
				if e.dead: continue
				var c: Vector3 = e.root.position
				var dx := gp.x - c.x; var dz := gp.z - c.z; var d := Vector2(dx, dz).length()
				if d < 7 and d > 0.3 and not _b(e, "isHero"):
					e.root.position.x += dx / d * dt * 3.2; e.root.position.z += dz / d * dt * 3.2
					e.stun = maxf(_num(e, "stun"), 0.2)
			if st.tick > 0.5:
				st.tick = 0.0
				aoe(game, gp, 1.6, 10 * mult, 0.5, {"src": "hole", "lift": 1.5, "stun": 0.5})
			if k > 0.98 and not st.boomed:
				st.boomed = true
				Vfx.explosion(fx, gp - Vector3(0, 0.3, 0), 3, {"sparks": 70, "height": 7, "life": 0.7})
				fx.screenFlash(0xa040ff, 0.25, 3)
				aoe(game, gp, 3.2, 60 * mult, 7, {"src": "hole", "lift": 5})
				game.sfx.boom(), func(): pass)

# ================= Приёмы оружия =================
static func weaponSkill(game, def, origin: Vector3, dir: Vector3, player, h := "R") -> void:
	var fx = game.fx; var P = fx.particles
	var mult: float = player.dmgMult
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	game.sfx.swing(true)
	var id = def.get("skill") if def.get("skill") else def.get("id")
	if id == "sword":
		var geo := Geo.torus(1.1, 0.08, 6, 24, PI)
		var m := M3.new(geo, BasicMat.new({"color": 0xd090ff, "transparent": true, "additive": true, "depthWrite": false, "side": T3.DOUBLE}))
		m.position = Vector3(origin.x, 0.7, origin.z)
		T3.look_at(m, m.position + flat)
		m.quaternion = m.quaternion * Quaternion(Vector3.BACK, PI / 2 + 0.3)
		game.shots.add({"kind": "wave", "mesh": m, "vel": flat * 14, "life": 1.0, "radius": 1.0, "dmg": 45 * mult, "pierce": true, "force": 4,
			"update": func(s, dt):
				s.mesh.position += s.vel * dt
				P.spawn(s.mesh.position, Vector3.ZERO, PURPLE, 0.35, 0.3, {"star": true})
				s.mesh.material.opacity = 1 - s.t,
			"onEnd": func(_s): pass})
		game.sfx.magic()
	elif id == "axe":
		var m := _buildWeaponMesh(def)
		m.position = origin
		player.hideWeapon(h, 1.2)
		var out := flat
		game.shots.add({"kind": "axe", "mesh": m, "vel": out, "life": 1.25, "radius": 0.6, "dmg": 42 * mult, "pierce": true, "force": 5,
			"update": func(s, _dt):
				var k: float = s.t / 1.25
				var dist := sin(k * PI) * 9
				var home: Vector3 = player.handPos(h)
				var p := home + out * dist; p.y = 0.8 + sin(k * PI) * 0.4
				s.mesh.position = p
				s.mesh.quaternion = Quaternion(UP, atan2(out.x, out.z)) * Quaternion(Vector3.RIGHT, s.t * 25)
				s.vel = out
				if k > 0.5 and s.hitSet.size(): s.hitSet.clear()
				P.spawn(s.mesh.position, Vector3.ZERO, PURPLE, 0.3, 0.3),
			"onEnd": func(_s): player.hideWeapon(h, 0)})
	elif id == "hammer":
		var gp := origin + flat * 2.5; gp.y = 0
		game.later(0.15, func():
			fx.ring(gp, PURPLE, 4.5, 0.6)
			fx.ring(gp, 0xffffff, 2.5, 0.3)
			P.burst(Vector3(gp.x, 0.2, gp.z), 60, 0x8a7aa0, 6, 0.25, 0.8, {"grav": 9, "up": 1.5})
			P.burst(Vector3(gp.x, 0.3, gp.z), 40, PURPLE, 6, 0.25, 0.6, {"star": true})
			aoe(game, gp, 3.6, 60 * mult, 4, {"src": "slam", "lift": 6, "stun": 1.2, "falloff": true})
			fx.screenFlash(0xffffff, 0.15, 4)
			game.shake(0.3)
			game.sfx.boom())
	elif id == "daggers":
		for i in range(-2, 3):
			var d := flat.rotated(UP, i * 0.14)
			var m := _buildWeaponMesh(def)
			m.position = origin
			T3.look_at(m, m.position - d)
			var mt = m.get("material")
			if mt != null and "emissive" in mt: mt.emissive = T3.col(0x6010c0)
			game.shots.add({"kind": "dagger", "mesh": m, "vel": d * 16, "life": 1.0, "radius": 0.25, "dmg": 22 * mult, "force": 2,
				"update": func(s, dt):
					s.mesh.position += s.vel * dt
					s.mesh.position.y += (0.55 - s.mesh.position.y) * minf(1, dt * 4)
					P.spawn(s.mesh.position, Vector3.ZERO, PURPLE, 0.15, 0.25)})
	elif id == "spear":
		var m := _buildWeaponMesh(def)
		m.position = origin
		T3.look_at(m, m.position - dir)
		player.hideWeapon(h, 0.6)
		var v := dir * 22
		if v.y < -4: v.y = -4
		game.shots.add({"kind": "spear", "mesh": m, "vel": v, "life": 0.9, "radius": 0.35, "dmg": 55 * mult, "pierce": true, "force": 6,
			"update": func(s, dt):
				s.mesh.position += s.vel * dt
				var fy := Arena.floorY(s.mesh.position.x, s.mesh.position.z) + 0.3
				if s.mesh.position.y < fy: s.mesh.position.y = fy
				for i in 2: P.spawn(s.mesh.position, _rv(2.0), 0xffffff if i else PURPLE, 0.25, 0.35, {"star": i != 0})})
		fx.bolt([origin, origin + dir * 3], 0xc080ff, 0.03, 0.15)

# ================= Цепи и рывок к себе =================
static func _chainLinks(game, a: Vector3, b: Vector3, life: float) -> void:
	var P = game.fx.particles
	var d := b - a
	var n := mini(24, ceili(d.length() / 0.35))
	for i in range(1, n):
		P.spawn(a + d * (float(i) / n), Vector3.ZERO, 0xb070ff if i % 2 else 0x6030a0, 0.07, life + 0.03)

static func yank(game, e, dmg: float) -> void:
	if e == null or e.dead: return
	if _b(e, "isHero"):
		game.fx.text(e.headPos() + Vector3(0, 0.4, 0), "Цепь рассыпалась!", {"color": "#ffe080", "size": 0.2, "life": 0.9}); return
	var bc: Vector3 = game.bossCenter
	var hv: Vector3 = bc - e.center(); hv.y = 0
	game.hitEnemy(e, dmg, hv, 0, {"src": "chain", "stun": 1.6, "quiet": true})
	if e.dead: return
	var to: Vector3 = game.bossCenter - e.center(); to.y = 0
	var dist := to.length()
	e.vel = to.normalized() * minf(16, 4 + dist * 1.6) + Vector3(0, 3.5, 0)
	e.thrown = true; e.thrownSet = {}; e.stun = maxf(_num(e, "stun"), 1.6)
	game.fx.bolt([game.bossCenter, e.center()], 0xb070ff, 0.025, 0.2)
	if randf() < 0.5: game.fx.text(e.headPos(), ["Отпусти!", "Нет!", "Тянет!"][randi() % 3], {"bubble": true, "size": 0.22, "life": 0.9, "follow": e.root, "off": 1.1})
	if _has(game.sfx, "thud"): game.sfx.thud(0.4)

static func _coneTarget(game, origin: Vector3, dir: Vector3, maxAng: float, range_: float):
	var best = null; var bs := maxAng
	for e in game.targets():
		if e.dead: continue
		var v: Vector3 = e.center() - origin; var d := v.length()
		if d > range_: continue
		var a := v.normalized().angle_to(dir) - minf(0.1, 0.4 / maxf(1, d))
		if a < bs: bs = a; best = e
	return best

static func segDist(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(1e-6, ab.length_squared()), 0, 1)
	return (a + ab * t).distance_to(p)

# ================= Магия указательного пальца =================
## st — состояние руки ({t, cd, beam}), вызывается каждый кадр, пока палец вытянут.
## Возвращает false, если не хватило маны.
static func fingerTick(game, id: String, origin: Vector3, dir: Vector3, dt: float, st: Dictionary) -> bool:
	var R := _res()
	var P = game.player; var fx = game.fx; var Pa = fx.particles
	var mult: float = P.dmgMult
	st["t"] = float(st.get("t", 0.0)) + dt; st["cd"] = float(st.get("cd", 0.0)) - dt
	Pa.spawn(origin, Vector3(0, 0.2, 0), PURPLE_HOT, 0.05, 0.15)
	if id == "needle":
		if st.cd > 0: return true
		if P.mana < 2.2: return false
		P.mana -= 2.2; st.cd = 0.1
		var d := (dir + _rv(0.04)).normalized()
		var m := M3.new(R.shardGeo, R.shardMat); m.scale = Vector3.ONE * 0.6; m.position = origin; m.quaternion = Quaternion(UP, d)
		game.shots.add({"kind": "needle", "mesh": m, "vel": d * 32, "life": 0.7, "radius": 0.08, "dmg": 7 * mult, "force": 1, "groundHit": true})
		if randf() < 0.3: game.sfx.zap()
	elif id == "zap":
		P.mana -= 16 * dt
		if P.mana <= 0: P.mana = 0; return false
		if st.cd > 0: return true
		st.cd = 0.08
		var e = _coneTarget(game, origin, dir, 0.35, 12)
		var end: Vector3 = e.center() if e != null else origin + dir * (4 + randf() * 2)
		fx.bolt([origin, end], 0xc890ff, 0.018, 0.09)
		if e != null:
			game.hitEnemy(e, 4.5 * mult, dir, 0.3, {"src": "bolt", "stun": 0.35, "quiet": true})
			Pa.burst(end, 4, 0xe0b0ff, 2, 0.08, 0.2, {"star": true})
		if randf() < 0.25: game.sfx.zap()
	elif id == "laser":
		P.mana -= 24 * dt
		if P.mana <= 0:
			P.mana = 0
			if st.get("beam"): st.beam.visible = false
			return false
		if not st.get("beam"):
			var bm := M3.new(R.beamGeo, BasicMat.new({"color": 0xe8b8ff, "transparent": true, "opacity": 0.85, "additive": true, "depthWrite": false}))
			var glow := M3.new(R.beamGeo, BasicMat.new({"color": PURPLE, "transparent": true, "opacity": 0.35, "additive": true, "depthWrite": false}))
			glow.scale = Vector3(3, 3, 1); bm.add_child(glow); bm.frustumCulled = false; glow.frustumCulled = false
			T3.add(game.scene, bm)
			st["beam"] = bm
		var len := Vfx.beamLength(origin, dir, 18)
		var end := origin + dir * len
		var b: M3 = st.beam
		b.visible = true; b.position = origin; T3.look_at(b, end); b.scale = Vector3(0.012, 0.012, len)
		b.material.opacity = 0.7 + sin(st.t * 60) * 0.2
		if len < 17.9: Pa.burst(end, 2, PURPLE_HOT, 2, 0.1, 0.25, {"up": 1})
		if st.cd <= 0:
			st.cd = 0.1
			for e in game.targets():
				if e.dead: continue
				var hp: Vector3 = e.headPos() if _has(e, "headPos") else e.center()
				if segDist(origin, end, e.center()) < e.radius + 0.12 or segDist(origin, end, hp) < 0.25:
					game.hitEnemy(e, 6 * mult, dir, 0.2, {"src": "laser", "quiet": true, "cut": {"a": origin, "b": end}})
			if game.gore: game.gore.cutCorpses(origin, end, _setLen(dir.cross(UP), 2), 0.6)
			if game.destruct: game.destruct.beam(origin, end, 9 * mult, "laser")
	elif id == "hook":
		if st.cd > 0: return true
		if P.mana < 9: return false
		st.cd = 0.75
		var e = _coneTarget(game, origin, dir, 0.3, 16)
		P.mana -= 9
		var end: Vector3 = e.center() if e != null else origin + dir * 10
		for i in 6: _chainLinks(game, origin, end, 0.25)
		if e != null: yank(game, e, 8 * mult)
	return true

static func fingerStop(st) -> void:
	if st and st.get("beam"): st.beam.visible = false

# ================= Мощная магия двумя руками =================
## getAim.call() возвращает {origin, dir} — для луча он вызывается каждый кадр (луч следует за руками).
static func castBig(game, kind: String, getAim: Callable, power := 1.0) -> void:
	var R := _res()
	var fx = game.fx; var P = fx.particles
	var mult: float = game.player.dmgMult * power
	var a0 = getAim.call()
	var origin: Vector3 = a0.origin; var dir: Vector3 = a0.dir
	game.sfx.boom(); game.sfx.magic()
	fx.screenFlash(0xa040ff, 0.25, 3)
	var bh: Vector3 = game.bossHead
	var tp: Vector3 = bh + game.player.forwardFlat() * 2; tp.y = bh.y + 0.4
	fx.text(tp, BIG[kind].name + "!", {"color": "#ff90ff", "size": 0.4, "life": 1.3, "font": "bold 90px sans-serif"})
	if kind == "meteor":
		var center := groundPoint(origin, Vector3(dir.x, -0.35, dir.z).normalized(), 12)
		center = keepIn(center, 1.2, 16)
		var n := roundi(12 + 6 * power)
		fx.ring(center, PURPLE, 4, 1.2)
		for i in n:
			game.later(0.15 + i * 0.12, func():
				var a := randf() * 6.28; var r := sqrt(randf()) * 3.8
				var at := center + Vector3(cos(a) * r, 0, sin(a) * r)
				var m := Vfx.chargeOrb(0.26)
				var tail := M3.new(R.tailGeo, Vfx.energyMat(PURPLE, 0xffffff, {"rim": 0.9, "speed": 5, "side": T3.DOUBLE}))
				tail.scale = Vector3(0.22, 0.22, 3.2); m.add_child(tail)
				m.scale = Vector3.ONE * 1.3
				var from := at + Vector3(-2 + randf() * 4, 14, -2 + randf() * 4)
				var st := {"ceil": false, "done": false}
				fx.add(m, 0.55, func(_it, k, _dt = 0.0):
					m.position = from.lerp(at, k * k)
					# пробивает потолок: дыра и камни падают вниз
					if not st.ceil and m.position.y < 12.4 and game.destruct:
						st.ceil = true
						if i % 3 == 0: game.destruct.blast(Vector3(m.position.x, 12.1, m.position.z), 1.2, 60, {"src": "meteor", "force": 4})
					T3.look_at(tail, from); Vfx.animateOrb(m, 1, game.time)
					P.spawn(m.position, Vector3(0, 2, 0), PURPLE if randf() < 0.5 else PURPLE_HOT, 0.3, 0.4)
					if k >= 1 and not st.done:
						st.done = true
						Vfx.explosion(fx, at + Vector3(0, 0.4, 0), 1.6, {"sparks": 26, "height": 4, "life": 0.45})
						aoe(game, at, 1.7, 34 * mult, 4, {"src": "meteor", "lift": 5, "stun": 0.8, "falloff": true})
						game.sfx.boom(); game.shake(0.12), func(): pass))
	elif kind == "nova":
		var c: Vector3 = game.bossPos
		for i in 3: game.later(i * 0.12, func(): fx.ring(c, 0xffffff if i == 1 else PURPLE, 9 - i * 2, 0.8, 0.1 + i * 0.3))
		Vfx.explosion(fx, Vector3(c.x, 1, c.z), 8, {"sparks": 120, "height": 14, "life": 0.8})
		game.sfx.boom(true)
		if _has(game.sfx, "play"): game.sfx.play("DSGNImpt_ImpactCreepyReverb_OS_03", 1, 0.5, 0.1)
		# ударная руна под ногами
		var rc := Vfx.runeCircle(1, 0xd090ff, 1); rc.rotation.x = -PI / 2; rc.position = Vector3(c.x, 0.06, c.z)
		fx.add(rc, 1.1, func(_it, k, _dt = 0.0):
			rc.scale = Vector3.ONE * (1 + k * 8); rc.rotation.z = k * 3; rc.material.opacity = 1 - k, func(): pass)
		aoe(game, c, 8.5, 70 * mult, 9, {"src": "nova", "lift": 6, "stun": 2.2, "falloff": true})
		fx.screenFlash(0xffffff, 0.35, 2.5)
		game.shake(0.5)
	elif kind == "beam":
		var B := Vfx.Beam.new(fx, power)
		var st := {"tick": 0.0, "sparkT": 0.0}
		game.sfx.zap(); game.sfx.boom(true)
		var hum = game.sfx.loop("MACHMisc_MachineHum_LOOP_01", 0.7, 0.55) if _has(game.sfx, "loop") else null
		var drone = game.sfx.loop("DSGNDron_DroneCreepy_OS_01", 0.5, 1.4) if _has(game.sfx, "loop") else null
		# старт: ударная волна от ладоней
		Vfx.explosion(fx, origin + dir * 0.6, 0.5, {"sparks": 30, "pillar": false, "sphere": false, "star": false, "flash": 0.35, "life": 0.35})
		var holder := G3.new("beamHolder")
		fx.add(holder, 2.8, func(_it, k, dt = 0.016):
			var a = getAim.call()
			var ad: Vector3 = a.dir
			var ao: Vector3 = a.origin + ad * 0.35 # начинаем чуть впереди ладоней, чтобы луч не слепил
			var len := Vfx.beamLength(ao, ad)
			var w: float = (k / 0.06) if k < 0.06 else ((1 - k) / 0.14 if k > 0.86 else 1.0)
			var end := B.set_beam(ao, ad, len, w, game.time)
			_loopSet(hum, 0.7 * w, 0.5 + 0.1 * sin(game.time * 9)); _loopSet(drone, 0.5 * w)
			# искры вдоль луча и фонтан в точке попадания
			for i in 2: P.spawn(ao + ad * (randf() * len), _rv(3.0), PURPLE if randf() < 0.5 else 0xffffff, 0.16, 0.3, {"star": true})
			st.sparkT += dt
			if st.sparkT > 0.03:
				st.sparkT = 0.0
				var back := -ad
				for i in 4: P.spawn(end, Vector3(randf() - 0.5, randf(), randf() - 0.5) * 6 + back * 3, 0xffffff if randf() < 0.4 else 0xff90ff, 0.12, 0.5, {"grav": 9})
				if randf() < 0.3: fx.ring(end, PURPLE, 1.2, 0.25, maxf(0.05, end.y))
			st.tick += dt
			if st.tick > 0.1:
				st.tick = 0.0
				for e in game.targets():
					if e.dead: continue
					if segDist(ao, end, e.center()) < e.radius + 0.45:
						game.hitEnemy(e, 11 * mult, ad, 2.5, {"src": "beam", "quiet": true, "stun": 0.5, "cut": {"a": ao, "b": end}})
				if game.gore: game.gore.cutCorpses(ao, end, _setLen(ad, 4), 0.8)
				if game.destruct: game.destruct.beam(ao, end, 40 * mult, "beam")
				game.shake(0.05), func():
			B.dispose(); _loopStop(hum); _loopStop(drone))

## Хлопок ладонями: ударная волна вперёд. Возвращает число отброшенных врагов.
static func clapWave(game, origin: Vector3, dir: Vector3) -> int:
	var fx = game.fx; var P = fx.particles
	var mult: float = game.player.dmgMult
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	fx.ring(origin + flat, 0xffffff, 3, 0.4, origin.y)
	for i in 80:
		var v := (Vector3(randf() - 0.5, (randf() - 0.5) * 0.6, randf() - 0.5) * 1.4 + flat).normalized() * (10 + randf() * 6)
		P.spawn(origin, v, 0xffffff if randf() < 0.5 else PURPLE_HOT, 0.14, 0.5, {"drag": 2.5, "star": randf() < 0.3})
	var n := 0
	for e in game.targets():
		if e.dead or _b(e, "held"): continue
		var v: Vector3 = e.center() - origin; var d := v.length()
		v.y = 0
		if d > 6.5 or v.normalized().angle_to(flat) > 0.75: continue
		if _b(e, "isHero"):
			fx.text(e.headPos() + Vector3(0, 0.4, 0), "Хм.", {"color": "#ffe080", "size": 0.2, "life": 0.8}); continue
		game.hitEnemy(e, 16 * mult, flat, 0, {"src": "clap", "stun": 2, "quiet": true})
		if not e.dead:
			e.vel = e.vel + flat * (13 - d) + Vector3(0, 4, 0); e.thrown = true; e.thrownSet = {}
		n += 1
	for p in game.projectiles.list:
		if p.hostile and p.kind != "wave" and p.mesh.position.distance_to(origin) < 6: game.projectiles.reflect(p, "Хлоп!")
	if game.destruct: game.destruct.blast(origin + flat * 2.5, 3, 16, {"src": "clap", "force": 9, "objMult": 0.8})
	fx.text(game.bossHead + flat * 1.5, "ХЛОП!", {"color": "#ffffff", "size": 0.35, "life": 0.8})
	game.sfx.boom(); game.shake(0.2)
	return n
