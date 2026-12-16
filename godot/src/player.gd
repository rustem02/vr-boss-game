## Порт player.js: Повелитель подземелья — это игрок. Управление: VR-контроллеры или мышь/клавиатура.
## Обе руки равноправны: каждая может достать оружие со спины, колдовать своим заклинанием,
## стрелять магией пальца, хватать, держать телекинез и ставить щит.
## Зависимости (другие модули) вызываются утиной типизацией: Vfx, Runes, Weapons, Magic, FX.Trail, Arena, Hands.Hand.
class_name Player
extends RefCounted

const UP := Vector3(0, 1, 0)

# Оружие на теле (координаты относительно головы, без наклона: +X вправо, −Z вперёд).
# pos — где рукоять, dir — куда смотрит клинок.
const SLOT_DEFS := [
	{"w": 0, "pos": [0.2, -0.12, 0.16], "dir": [-0.45, -1, 0.22]},    # меч — за правым плечом
	{"w": 1, "pos": [-0.2, -0.12, 0.16], "dir": [0.45, -1, 0.22]},    # секира — за левым плечом
	{"w": 4, "pos": [0, 0.1, 0.2], "dir": [0.18, -1, 0.14]},           # копьё — над затылком
	{"w": 2, "pos": [0, -0.62, 0.22], "dir": [0, -1, 0.18]},           # молот — на пояснице
	{"w": 3, "pos": [0.27, -0.8, -0.02], "dir": [0.05, -1, 0.15]},     # кинжал — правое бедро
	{"w": 3, "pos": [-0.27, -0.8, -0.02], "dir": [-0.05, -1, 0.15]},   # кинжал — левое бедро
]
const BACK_SCALE := 0.55   # на спине оружие уменьшено, в руке вырастает до полного размера
const REACH_SLOT := 0.27
const REACH_CATCH := 0.45
const MERGE_DIST := 0.3
const MERGE_COST := 55.0
# чужое оружие воткнуто в пол арены: x, z, поворот
const LOOSE_SPOTS := [[-8.2, 2.4, 0.4], [8.2, 2.4, 2.6], [-6, -6, -0.9], [6, -6, 4.0]]
const DIS_T := 0.32        # сборка / распад оружия, сек
const STUCK_T := 4.0       # столько своё брошенное оружие торчит, потом возвращается на спину
const RECALL_CONE := 0.3   # угол наведения для призыва оружия в руку
const WALL_STICK := 17.3
const CEIL := 11.8

static func tipLen(d) -> float:
	var m := -INF
	for h in d.hits: m = maxf(m, -float(h[2]) + float(h[3]))
	return m

static func _v(a) -> Vector3: return Vector3(float(a[0]), float(a[1]), float(a[2]))

## three Quaternion.setFromUnitVectors (с тем же разбором противоположных векторов)
static func fromUnit(a: Vector3, b: Vector3) -> Quaternion:
	var r := a.dot(b) + 1.0
	var q: Quaternion
	if r < 1e-8:
		if absf(a.x) > absf(a.z): q = Quaternion(-a.y, a.x, 0, 0)
		else: q = Quaternion(0, -a.z, a.y, 0)
	else:
		var c := a.cross(b)
		q = Quaternion(c.x, c.y, c.z, r)
	return q.normalized()

static func _basisQ(x: Vector3, y: Vector3, z: Vector3) -> Quaternion:
	return Basis(x, y, z).orthonormalized().get_rotation_quaternion()

static func _euYXZ(v: Vector3) -> Quaternion:
	return Basis.from_euler(v, EULER_ORDER_YXZ).get_rotation_quaternion()

static func _setTRS(n: Node3D, p: Vector3, q: Quaternion, s: float) -> void:
	n.transform = Transform3D(Basis(q.normalized()).scaled(Vector3.ONE * s), p)

static func orbMesh(r: float, color = 0xf0d0ff) -> M3:
	var m := M3.new(Geo.sphere(r, 14, 10), BasicMat.new({"color": color}))
	var halo := M3.new(Geo.sphere(r * 1.9, 14, 10), BasicMat.new({"color": Toon.PURPLE, "transparent": true, "opacity": 0.4, "blending": T3.ADDITIVE, "depthWrite": false}))
	m.add_child(halo); m.userData["halo"] = halo
	return m

static func shieldMesh() -> G3:
	var g := G3.new()
	var disc := M3.new(Geo.circle(0.42, 6), BasicMat.new({"color": 0x7030d0, "transparent": true, "opacity": 0.28, "blending": T3.ADDITIVE, "depthWrite": false, "side": T3.DOUBLE}))
	var rim := M3.new(Geo.ring(0.38, 0.44, 6), BasicMat.new({"color": 0xd8a0ff, "transparent": true, "opacity": 0.9, "blending": T3.ADDITIVE, "depthWrite": false, "side": T3.DOUBLE}))
	var inner := M3.new(Geo.ring(0.18, 0.21, 6), BasicMat.new({"color": 0xb070ff, "transparent": true, "opacity": 0.7, "blending": T3.ADDITIVE, "depthWrite": false, "side": T3.DOUBLE}))
	disc.rotation.z = PI / 6; rim.rotation.z = PI / 6; inner.rotation.z = PI / 6
	g.add_child(disc); g.add_child(rim); g.add_child(inner)
	g.userData = {"disc": disc, "rim": rim, "inner": inner, "flash": 0.0}
	g.visible = false
	return g

static func segPointDist(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(1e-6, ab.length_squared()), 0.0, 1.0)
	return (a + ab * t).distance_to(p)

# ---------------- состояние ----------------
var game
var maxHp := 650.0
var hp := 650.0
var maxMana := 200.0
var mana := 200.0
var cd := {"dash": 0.0, "roar": 0.0, "rage": 0.0, "skill": 0.0, "clap": 0.0, "big": 0.0, "rune": 0.0}
var cdMax := {"dash": 2.5, "roar": 9.0, "rage": 22.0, "skill": 3.5, "clap": 1.5, "big": 4.0, "rune": 1.0}
var rageT := 0.0
var broken := false
var disabled := false
var bloody := 0.0
var yaw := 0.0
var pitch := 0.0
var keys := {}          # Set кодов клавиш (как KeyboardEvent.code)
var mouse := {"l": false, "r": false}
var wheel := 0
var qEdge := false
var dash = null
var slamCd := 0.0
var parryPts: Array = []
var flying: Array = []
var merge = null
var mergeSnd = null

var body: G3
var bodyYaw := 0.0
var slots: Array = []
var loose: Array = []
var H := {}
var deskR: G3
var deskL: G3
var swing := {"t": -1.0, "hand": "R", "id": 0}
var mergeOrb

var dmgMult: float:
	get: return 1.8 if rageT > 0 else 1.0
var vr: bool:
	get: return bool(game.vr)
var holdR: Node3D:
	get: return H.R.hold
var holdL: Node3D:
	get: return H.L.hold

func _init(g) -> void:
	game = g
	var camera = g.camera
	var scene = g.scene
	hp = maxHp; mana = maxMana
	# тело: точка крепления оружия, следует за головой с плавным поворотом
	body = G3.new("PlayerBody"); T3.add(scene, body); bodyYaw = 0.0
	for i in SLOT_DEFS.size():
		var s: Dictionary = SLOT_DEFS[i]
		var def = Weapons.WEAPONS[s.w]
		var mesh = Weapons.buildWeaponMesh(def)
		var z := -_v(s.dir).normalized()                         # клинок вдоль −Z
		var x := (Vector3(0, 0, 1) + z * -z.z).normalized()       # плоскость клинка прилегает к спине
		var y := z.cross(x)
		var quat := _basisQ(x, y, z)
		var slot := {"i": i, "def": def, "pos": _v(s.pos), "quat": quat, "mesh": mesh, "hand": null, "fly": null, "grow": 1.0, "hover": 0.0, "dis": 0.0, "disDir": 0, "loose": false, "tempered": false}
		toBody(slot)
		slots.append(slot)
	# чужое оружие на арене
	for i in Weapons.LOOSE_WEAPONS.size():
		var def = Weapons.LOOSE_WEAPONS[i]
		var L := {"i": 100 + i, "def": def, "mesh": Weapons.buildWeaponMesh(def), "loose": true, "spot": LOOSE_SPOTS[i % LOOSE_SPOTS.size()], "hand": null, "fly": null, "grow": 1.0, "hover": 0.0, "dis": 0.0, "disDir": 0, "tempered": false}
		placeLoose(L)
		loose.append(L)

	H = {"R": newHand("R"), "L": newHand("L")}
	# режим мыши: руки — дети камеры
	deskR = G3.new("DeskR"); deskL = G3.new("DeskL")
	camera.add_child(deskR); camera.add_child(deskL)
	T3.add(deskR, H.R.hold); T3.add(deskL, H.L.hold)
	swing = {"t": -1.0, "hand": "R", "id": 0}
	mergeOrb = Vfx.chargeOrb(0.09, true); mergeOrb.visible = false; T3.add(scene, mergeOrb)

func newHand(h: String) -> Dictionary:
	var left := h == "L"
	var g = game
	var hold := G3.new("Hold" + h)
	# поворот кисти: держит оружие — кулак на ребре; пустая — тыльной стороной вверх; заряд — ладонью вперёд
	var orient := G3.new("Orient" + h); hold.add_child(orient)
	var model = Hands.Hand.new(left); orient.add_child(model.root)
	var orb = Vfx.chargeOrb(0.035); orb.visible = false; orient.add_child(orb)
	orb.position = Vector3(0.075 if left else -0.075, -0.04, -0.03) # перед ладонью
	var shield := shieldMesh(); T3.add(g.scene, shield)
	var trail = FX.Trail.new(g.scene, 0xe0b0ff)
	return {
		"h": h, "left": left, "hold": hold, "orient": orient, "oq": Quaternion.IDENTITY, "gest": null, "velHist": [], "model": model, "orb": orb, "shield": shield, "trail": trail, "slot": null, "hidden": 0.0, "prev": [], "spellIdx": 1 if left else 0,
		"charge": null, "finger": null, "fingerSt": {}, "shieldOn": false, "shieldPrev": null, "shieldVel": Vector3.ZERO, "bashCd": {},
		"guardT": -1.0, "last": {}, "vel": Vector3.ZERO, "prevPos": null, "hoverSlot": null, "raw": {"trig": 0.0, "grip": 0.0, "touch": false, "thumb": false},
		"snd": null, "rune": null, "stroke": null,
	}

func spell(h: String): return Magic.SPELLS[H[h].spellIdx]
func weaponIn(h: String):
	var s = H[h].slot
	return s.def if s else null

# ---------------- утилиты утиной типизации ----------------
func _has(o, m: String) -> bool:
	return o != null and o is Object and (o as Object).has_method(m)
func _toast(s: String) -> void:
	if game.hud: game.hud.toast(s)
## Звук-петля из sfx.loop(): {stop, set} как в JS. Поддерживаем Dictionary с Callable или объект
## (у объекта метод set() конфликтует с Object.set, поэтому ищем set_/setv/set_params).
func _snd(snd, m: String, args := []) -> void:
	if snd == null: return
	if snd is Dictionary:
		if snd.has(m) and snd[m] is Callable: (snd[m] as Callable).callv(args)
		return
	if not (snd is Object): return
	var names := [m] if m != "set" else ["set_", "setv", "set_params", "set_vol"]
	for n in names:
		if (snd as Object).has_method(n): (snd as Object).callv(n, args); return
func _xr(k: String):
	var x = game.get("xr")
	if x == null: return null
	return x.get(k)
func _ray(h: String): return _xr("rayL" if h == "L" else "rayR")
func _same(a, b) -> bool: return is_same(a, b)
func _sameDef(a, b) -> bool:
	if a == null or b == null: return false
	return is_same(a, b) or a.get("id") == b.get("id")
func _idx(arr: Array, x) -> int:
	for i in arr.size():
		if is_same(arr[i], x): return i
	return -1
func _matHas(m, p: String) -> bool:
	return m != null and m.material != null and p in m.material
func _camPos() -> Vector3: return T3.world_pos(game.camera)
func _camDir() -> Vector3: return (-T3.world_xf(game.camera).basis.z).normalized()
func _bool(d, k: String) -> bool:
	if d == null: return false
	var v = d.get(k)
	return bool(v) if v != null else false
## Ввод движения: Vector3 (мировой, как out.move в readXR), Vector2 (оси стика) или {x,y,z}
func _toMove(m) -> Vector3:
	if m == null: return Vector3.ZERO
	if m is Vector3: return m
	if m is Vector2:
		if (m as Vector2).length() < 1e-6: return Vector3.ZERO
		var f := forwardFlat(); var r := Vector3(-f.z, 0, f.x)
		return f * -m.y + r * m.x
	if m is Dictionary: return Vector3(float(m.get("x", 0)), float(m.get("y", 0)), float(m.get("z", 0)))
	return Vector3.ZERO

# ===== оружие на теле =====
func toBody(slot: Dictionary, form := false) -> void:
	slot.hand = null; slot.fly = null
	T3.add(body, slot.mesh)
	_setTRS(slot.mesh, slot.pos, slot.quat, BACK_SCALE)
	slot.mesh.visible = not broken
	slot.dis = 1.0 if form else 0.0; slot.disDir = -1 if form else 0; Weapons.setDissolve(slot.mesh, slot.dis)

# чужое оружие воткнуто в пол на своём месте
func placeLoose(L: Dictionary) -> void:
	var x := float(L.spot[0]); var z := float(L.spot[1]); var yw := float(L.spot[2]); var tilt := 0.22
	var m = L.mesh
	L.hand = null; L.fly = null; L.dis = 0.0; L.disDir = 0; Weapons.setDissolve(m, 0.0)
	T3.add(game.scene, m); m.visible = true
	var dir := Vector3(sin(tilt) * cos(yw), -cos(tilt), sin(tilt) * sin(yw))
	_setTRS(m, Vector3(x, 0, z) + dir * -(tipLen(L.def) - 0.14), fromUnit(Vector3(0, 0, -1), dir), 1.0)

func slotWorld(slot: Dictionary) -> Vector3: return T3.world_xf(body) * slot.pos

# how: 'back' — собрать из частиц со спины, 'catch' — поймать готовое, 'pick' — поднять чужое
func draw(h: String, slot: Dictionary, how := "back") -> void:
	var Hh: Dictionary = H[h]; var g = game
	if Hh.slot or slot.hand or broken: return
	var from := T3.world_pos(slot.mesh)
	if slot.fly:
		var i := _idx(flying, slot.fly)
		if i >= 0: flying.remove_at(i)
	slot.fly = null; slot.hand = h; Hh.slot = slot
	T3.add(Hh.hold, slot.mesh); slot.mesh.transform = Transform3D.IDENTITY
	slot.grow = 1.0
	slot.mesh.visible = true
	Hh.prev = []; Hh.hidden = 0.0
	Hh.trail.setColor(slot.def.color)
	if _matHas(slot.mesh, "emissive"): slot.mesh.material.emissive = Color(0, 0, 0)
	slot.hover = 0.0
	var hp_ := T3.world_pos(Hh.hold); var P = g.fx.particles
	if how == "back":
		# оружие исчезает со спины и собирается в руке из потока частиц
		slot.dis = 1.0; slot.disDir = -1; Weapons.setDissolve(slot.mesh, 1.0)
		for i in 22:
			var st := from + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.25
			var life := 0.18 + randf() * 0.14
			P.spawn(st, (hp_ - st) / life, Toon.PURPLE if i % 3 else 0xffffff, 0.05 + randf() * 0.03, life, {"drag": 0, "star": i % 4 == 0})
		if _has(g.sfx, "forge"): g.sfx.forge()
	else:
		slot.dis = 0.0; slot.disDir = 0; Weapons.setDissolve(slot.mesh, 0.0)
		P.burst(hp_, 14, Toon.PURPLE_HOT, 2, 0.1, 0.35, {"star": true})
		g.sfx.clang()
	g.haptic(h, 0.8, 60)
	_toast(slot.def.name)

# вернуть оружие на спину (летит назад), throwVel — бросок
# throwVel — бросок; без него своё оружие рассыпается и собирается на спине, чужое падает на пол
func letGo(h: String, throwVel = null) -> void:
	var Hh: Dictionary = H[h]; var slot = Hh.slot
	if not slot: return
	Hh.slot = null; slot.hand = null
	var m = slot.mesh
	var wx := T3.world_xf(m)
	T3.add(game.scene, m)
	_setTRS(m, wx.origin, wx.basis.get_rotation_quaternion(), 1.0)
	var mode := "throw" if throwVel != null else ("drop" if slot.loose else "dis")
	var vel: Vector3 = aimAssist(m.position, throwVel) if throwVel != null else Hh.vel * 0.4
	var f := {"slot": slot, "mesh": m, "def": slot.def, "vel": vel, "t": 0.0, "mode": mode, "hits": {}, "spin": 0.0 if slot.def.get("reach") else (14.0 if slot.def.get("heavy") else 20.0), "thrower": h, "axis": null, "ang": 0.0, "base": null, "recall": null}
	if mode == "throw" and f.spin:
		# ровное вращение «через голову» в плоскости полёта: ось — поперёк скорости, остриё в начале смотрит вверх
		var ax := vel.cross(UP)
		if ax.length_squared() < 1e-4: ax = forwardFlat().cross(UP)
		ax = ax.normalized()
		var tip := (UP + ax * -UP.dot(ax)).normalized()
		var Z := -tip; var Y := Z.cross(ax)
		f.axis = ax; f.ang = 0.0; f.base = _basisQ(ax, Y, Z)
	slot.fly = f; flying.append(f)
	if mode == "dis": unforge(slot)
	if throwVel != null:
		game.sfx.whoosh(); game.haptic(h, 0.6, 50)
		game.fx.text(game.bossHead + forwardFlat() * 1.6, "Бросок оружия!", {"color": "#e0b0ff", "size": 0.18, "life": 0.5})

func hideWeapon(h: String, t: float) -> void: H[h].hidden = t
func handPos(h := "R") -> Vector3: return T3.world_pos(H[h].hold)

func resetLoadout() -> void:
	for h in ["R", "L"]:
		var Hh: Dictionary = H[h]
		Hh.slot = null; stopCharge(h); stopFinger(h); Hh.shieldOn = false; Hh.shield.visible = false; Hh.rune = null; Hh.gest = null
		if Hh.stroke: Hh.stroke.clear()
	for f in flying: T3.detach(f.mesh)
	flying.clear(); merge = null; mergeOrb.visible = false; stopMergeSnd()
	broken = false
	for s in slots: toBody(s)
	for L in loose: placeLoose(L)

func breakWeapon() -> void:
	if broken: return
	for h in ["R", "L"]:
		var S = H[h].slot
		if S and S.loose: letGo(h, null)
	broken = true
	var any := false
	for s in slots:
		if s.hand or s.fly:
			any = true
			var p := T3.world_pos(s.mesh)
			for i in 6: game.fx.particles.burst(p, 10, 0xc8c0e0 if i % 2 else Toon.PURPLE, 5, 0.25, 1.0, {"grav": 6})
		if s.hand: H[s.hand].slot = null
		if s.fly: T3.detach(s.mesh)
		toBody(s); s.mesh.visible = false
	flying = flying.filter(func(f): return f.slot.loose)
	game.sfx.shatter()
	game.fx.text(game.bossHead + forwardFlat() * 2.2, "Оружие разбито!" if any else "Твоё оружие рассыпалось в прах!", {"color": "#ffe080", "size": 0.25, "life": 1.5})

# ===== VR: переносим руки на контроллеры =====
func attachHand(h: String, grip: Node3D) -> void:
	var Hh: Dictionary = H[h]
	T3.add(grip, Hh.hold)
	Hh.hold.transform = Transform3D.IDENTITY
	Hh.prev = []

func attachDesktop() -> void:
	T3.add(deskR, H.R.hold); T3.add(deskL, H.L.hold)
	H.R.hold.transform = Transform3D.IDENTITY; H.L.hold.transform = Transform3D.IDENTITY
	deskR.visible = true; deskL.visible = true

## совместимость с game.js: события ввода Game передаёт в on_input()
func bindDesktop(_dom = null) -> void: pass

# h: 'L' | 'R' (или true = левая)
func aim(h = "R") -> Dictionary:
	if h is bool: h = "L" if h else "R"
	elif h == null: h = "R"
	var origin: Vector3; var dir: Vector3
	var src = _ray(h) if vr else null
	if src:
		origin = T3.world_pos(src)
		dir = T3.world_quat(src) * Vector3(0, 0, -1)
	else:
		origin = _camPos()
		dir = _camDir()
		origin = origin.lerp(T3.world_pos(H[h].hold), 0.5)
	return {"origin": origin, "dir": dir}

func palm(h: String) -> Vector3: return T3.world_pos(H[h].orb)
# куда смотрит ладонь (в мире)
func palmNormal(h: String) -> Vector3:
	return (T3.world_quat(H[h].orient) * Vector3(-1 if h == "R" else 1, 0, 0)).normalized()
# самая быстрая скорость руки за последние ~0.12 с (бросок не «глохнет» при отпускании)
func peakVel(h: String) -> Vector3:
	var Hh: Dictionary = H[h]; var now: float = game.time
	var best: Vector3 = Hh.vel
	for x in Hh.velHist:
		if now - x.t < 0.12 and (x.v as Vector3).length_squared() > best.length_squared(): best = x.v
	return best
# лёгкая доводка заклинания к врагу рядом с направлением выстрела
func spellAssist(from: Vector3, dir: Vector3) -> Vector3:
	var best = null; var ba := 0.2
	for e in game.targets():
		if e.dead: continue
		var v: Vector3 = e.center() - from; var d := v.length()
		if d > 30 or d < 1: continue
		v = v.normalized()
		var a := v.angle_to(dir)
		if a < ba: ba = a; best = v
	if best != null: dir = dir.lerp(best, 0.6).normalized()
	return dir
# короткие движения пальцев: выстрел, бросок, хват, отпускание
func gesture(h: String, kind: String) -> void: H[h].gest = {"kind": kind, "at": game.time}
# разворот кисти относительно контроллера: свободная рука — тыльной стороной вверх, при касте — ладонью вперёд
func orientHand(h: String, dt: float) -> void:
	var Hh: Dictionary = H[h]
	var mode := "id"
	if vr and not Hh.slot:
		mode = "cast" if (Hh.charge or Hh.shieldOn or merge or (game.powers.hands[h].tk and game.powers.holding(h))) else "relax"
	var q := Quaternion.IDENTITY
	if mode != "id":
		var ray = _ray(h)
		if ray:
			var lq: Quaternion = T3.world_quat(Hh.hold).inverse() * T3.world_quat(ray)
			var f: Vector3 = lq * Vector3(0, 0, -1); var u: Vector3 = lq * Vector3(0, 1, 0)
			var right := f.cross(u).normalized()
			var X: Vector3; var Y: Vector3
			if mode == "relax":
				var back := (u + right * (0.3 if h == "R" else -0.3)).normalized()
				X = back if h == "R" else -back
				var fo := (f + back * -f.dot(back)).normalized()
				Y = -fo
			else:
				X = -f if h == "R" else f
				var uo := (u + f * -u.dot(f)).normalized()
				Y = -uo
			var Z := X.cross(Y)
			q = _basisQ(X, Y, Z)
	Hh.oq = (Hh.oq as Quaternion).normalized().slerp(q, minf(1.0, dt * 14))
	Hh.orient.quaternion = Hh.oq

# ===== способности =====
func magicBlocked(cost: float) -> bool:
	var g = game
	if g.hero and g.hero.phase >= 2:
		g.fx.text(g.bossHead + forwardFlat() * 2, "Магия не действует!", {"color": "#ffe080", "size": 0.18, "life": 1})
		mana = maxf(0.0, mana - cost * 0.5)
		return true
	return false

func startCharge(h: String) -> void:
	var Hh: Dictionary = H[h]
	if disabled or Hh.charge or Hh.slot or game.powers.holding(h): return
	var sp = spell(h)
	if mana < sp.cost * 0.4: game.hud.toast("Мало маны"); return
	Hh.charge = {"t": 0.0, "sp": sp, "full": false}
	Hh.orb.visible = true
	if _has(game.sfx, "pop"): game.sfx.pop()
	Hh.snd = game.sfx.loop("MACHMisc_MachineHum_LOOP_01", 0.1, 1.5) if _has(game.sfx, "loop") else null

func stopCharge(h: String) -> void:
	var Hh: Dictionary = H[h]
	Hh.charge = null; Hh.orb.visible = false
	if Hh.snd: _snd(Hh.snd, "stop"); Hh.snd = null

func stopMergeSnd() -> void:
	if mergeSnd: _snd(mergeSnd, "stop"); mergeSnd = null

func fireCharge(h: String) -> void:
	var Hh: Dictionary = H[h]; var C = Hh.charge
	if not C: return
	stopCharge(h)
	var k := minf(1.0, C.t / C.sp.charge)
	if C.t < 0.08 and not vr: pass # щелчок мышью — быстрый слабый выстрел
	var cost: float = C.sp.cost * (0.4 + 0.6 * k)
	if mana < cost: game.hud.toast("Мало маны"); return
	if magicBlocked(cost): return
	mana -= cost
	var a := aim(h); var dir: Vector3 = a.dir
	# выстрел из ладони: летит туда, куда смотрит ладонь (в позе заряда она развёрнута по лучу руки), с лёгкой доводкой к врагу
	var from := palm(h)
	if vr:
		var pn := palmNormal(h)
		if pn.dot(dir) > 0.5: dir = dir.lerp(pn, 0.5).normalized()
	dir = spellAssist(from, dir)
	Magic.castSpell(game, C.sp.id, from, dir, 0.6 + 0.9 * k)
	gesture(h, "fire")
	if k >= 1: game.fx.text(from + dir * 0.8, "Полный заряд!", {"color": "#ffb0ff", "size": 0.14, "life": 0.5})
	game.haptic(h, 0.4 + 0.6 * k, 80 + 80 * k)

func nextSpell(h: String, d := 1) -> void:
	var Hh: Dictionary = H[h]
	var n: int = Magic.SPELLS.size()
	Hh.spellIdx = (int(Hh.spellIdx) + d + n) % n
	if Hh.charge: Hh.charge.sp = spell(h)
	_toast(("Левая: " if h == "L" else "Правая: ") + spell(h).name)

# мощная магия двумя руками
func fireMerge() -> void:
	var M = merge
	if not M: return
	merge = null; mergeOrb.visible = false; stopMergeSnd()
	stopCharge("R"); stopCharge("L")
	var k := minf(1.0, M.t / 1.4)
	if k < 0.35: game.hud.toast("Слабый заряд рассеялся"); return
	var cost := MERGE_COST * (0.5 + 0.5 * k)
	if mana < cost: game.hud.toast("Мало маны для мощной магии"); return
	if cd.big > 0: return
	if magicBlocked(cost): return
	mana -= cost; cd.big = cdMax.big
	var kind := bigKind()
	var getAim := func():
		var a := aim("R"); var b := aim("L")
		return {"origin": palm("R").lerp(palm("L"), 0.5), "dir": ((a.dir as Vector3) + (b.dir as Vector3)).normalized()}
	Magic.castBig(game, kind, getAim, 0.7 + 0.5 * k)
	game.haptic("L", 1, 250); game.haptic("R", 1, 250)

func bigKind() -> String:
	var y: float
	if vr:
		var v: Vector3 = ((H.R.vel as Vector3) + (H.L.vel as Vector3)) * 0.5
		if v.y > 2.2: return "meteor"
		if v.y < -2.2: return "nova"
		y = ((aim("R").dir as Vector3) + (aim("L").dir as Vector3)).normalized().y
	else: y = _camDir().y
	return "meteor" if y > 0.5 else ("nova" if y < -0.5 else "beam")

func tryClap() -> void:
	if disabled or cd.clap > 0: return
	if mana < 20: game.hud.toast("Мало маны"); return
	mana -= 20; cd.clap = cdMax.clap
	var origin: Vector3 = palm("R").lerp(palm("L"), 0.5) if vr else game.bossCenter
	Magic.clapWave(game, origin, forwardFlat())
	game.haptic("L", 1, 120); game.haptic("R", 1, 120)

# магия пальца
func startFinger(h: String) -> void:
	var Hh: Dictionary = H[h]
	if disabled or Hh.slot: return
	if game.hero and game.hero.phase >= 2: magicBlocked(0); return
	Hh.finger = spell(h).finger
	if Hh.fingerSt == null: Hh.fingerSt = {}
	Hh.fingerSt["t"] = 0.0; Hh.fingerSt["cd"] = 0.0

func stopFinger(h: String) -> void:
	var Hh: Dictionary = H[h]
	if not Hh.finger: return
	Hh.finger = null; Magic.fingerStop(Hh.fingerSt)

func fingerTip(h: String) -> Vector3:
	var Hh: Dictionary = H[h]
	var hv := Vector3(0.04 if Hh.left else -0.04, -0.02, -0.15)
	if not vr: return T3.world_xf(Hh.hold) * hv
	var fs = Hh.model.get("fingers")
	if fs and fs.size() > 0:
		var F = fs[0]; var b = F.bones[2]
		if b is Node3D: return T3.world_xf(b) * Vector3(0, -float(F.L[2]), 0)
	return T3.world_xf(Hh.hold) * hv

func trySkill(h: String) -> void:
	var Hh: Dictionary = H[h]
	if disabled or cd.skill > 0 or Hh.hidden > 0 or not Hh.slot: return
	cd.skill = cdMax.skill
	var dir: Vector3 = aim(h).dir
	Magic.weaponSkill(game, Hh.slot.def, handPos(h), dir, self, h)
	if not vr and swing.t < 0: startSwing(h)
	game.haptic(h, 0.8, 100)

func tryDash(moveDir = null) -> void:
	if disabled or cd.dash > 0: return
	cd.dash = cdMax.dash
	var md := _toMove(moveDir)
	var d: Vector3 = md.normalized() if md.length_squared() > 0.01 else forwardFlat()
	dash = {"dir": d, "t": 0.0, "hit": {}}
	game.sfx.swing(true)
	game.fx.text(game.bossHead + d * 1.5, "Тёмный рывок!", {"color": "#e0b0ff", "size": 0.2, "life": 0.6})

func tryRoar() -> void:
	if disabled or cd.roar > 0: return
	cd.roar = cdMax.roar
	var g = game; var c: Vector3 = g.bossPos
	g.fx.ring(c, Toon.PURPLE, 7, 0.7, 0.1); g.fx.ring(c, 0xffffff, 4, 0.4, 0.5)
	var tp: Vector3 = g.bossHead + forwardFlat() * 2; tp.y = g.bossHead.y + 0.3
	g.fx.text(tp, "ГРРРАААА!!", {"color": "#ff80ff", "size": 0.5, "life": 1.2, "font": "bold 90px sans-serif"})
	Magic.aoe(g, c, 6, 12 * dmgMult, 6, {"src": "roar", "stun": 2.2, "lift": 2.5})
	if g.hero and g.hero.phase == 1 and g.hero.state != "intro":
		var dv: Vector3 = g.hero.root.position - c; dv.y = 0
		g.hero.vel += dv.normalized() * 5
	g.sfx.roar(); g.shake(0.4)
	g.haptic("L", 1, 300); g.haptic("R", 1, 300)

func tryRage() -> void:
	if disabled or cd.rage > 0: return
	cd.rage = cdMax.rage; rageT = 8.0
	game.fx.screenFlash(0x8020ff, 0.35, 2)
	game.hud.toast("ЯРОСТЬ ПОВЕЛИТЕЛЯ: урон ×1.8")
	game.sfx.roar()
	var g = game
	g.later(0.5, func():
		if _has(g.sfx, "laugh"): g.sfx.laugh()
	)

func startSwing(h = null) -> void:
	if swing.t >= 0 or disabled: return
	var hand: String = h if h else "R"
	if not h and H.L.slot and H.R.slot: hand = "L" if swing.hand == "R" else "R"
	var S: Dictionary = H[hand]
	if not S.slot or S.hidden > 0: return
	swing.t = 0.0; swing.id += 1; swing.hand = hand
	game.sfx.swing(S.slot.def.get("heavy", false))

func forwardFlat() -> Vector3:
	var t := _camDir()
	t.y = 0
	return t.normalized() if t.length_squared() > 1e-4 else Vector3(0, 0, -1)

# ===== щит (барьер) =====
# пересекает ли отрезок p0→p1 один из щитов
func shieldHit(p0: Vector3, p1: Vector3) -> bool:
	for h in ["R", "L"]:
		var Hh: Dictionary = H[h]
		if not Hh.shieldOn: continue
		var S: Node3D = Hh.shield
		var n: Vector3 = S.quaternion * Vector3(0, 0, 1); var c: Vector3 = S.position
		var d0 := (p0 - c).dot(n); var d1 := (p1 - c).dot(n)
		var hit := false
		if d0 * d1 <= 0 and d0 != d1:
			var t := d0 / (d0 - d1); var x := p0.lerp(p1, t); hit = x.distance_to(c) < 0.5
		else: hit = p1.distance_to(c) < 0.42 and absf(d1) < 0.2
		if hit:
			mana = maxf(0.0, mana - 3)
			game.haptic(h, 0.8, 60)
			S.userData["flash"] = 1.0
			return true
	return false

# удар в ближнем бою: блокирует, если атакующий перед щитом
func shieldBlock(src, kind, amount: float) -> bool:
	var on: bool = H.R.shieldOn or H.L.shieldOn
	if not on: return false
	var g = game
	if kind is String and kind == "hero":
		g.fx.text(g.bossHead + forwardFlat() * 1.4, "Свет Героя пробивает щит!", {"color": "#ffe080", "size": 0.18, "life": 0.9})
		return false
	if kind: return false # снаряды щит ловит в полёте
	var root = src.get("root") if src != null else null
	if root == null: return false
	var at: Vector3 = root.position
	for h in ["R", "L"]:
		var Hh: Dictionary = H[h]
		if not Hh.shieldOn: continue
		var S: Node3D = Hh.shield
		var n: Vector3 = S.quaternion * Vector3(0, 0, 1); n.y = 0; n = n.normalized()
		var to: Vector3 = at - g.bossCenter; to.y = 0; to = to.normalized()
		if to.dot(n) < 0.1: continue
		mana = maxf(0.0, mana - amount * 0.3)
		S.userData["flash"] = 1.0
		g.fx.impact(S.position, "purple", 0.8); g.sfx.clang(); g.haptic(h, 1, 90)
		g.fx.text(S.position + Vector3(0, 0.3, 0), "Блок!", {"color": "#e0b0ff", "size": 0.2, "life": 0.6})
		if src != null and not src.get("dead") and src.get("vel") != null:
			var st = src.get("stun")
			src.stun = maxf(float(st) if st != null else 0.0, 1.2)
			src.vel = (src.vel as Vector3) + to * 4 + Vector3(0, 1.5, 0)
		return true
	return false

func updateShield(h: String, want: bool, dt: float) -> void:
	var Hh: Dictionary = H[h]; var g = game; var S: G3 = Hh.shield
	Hh.shieldOn = want and not disabled and mana > 1
	S.visible = Hh.shieldOn
	if not Hh.shieldOn: Hh.shieldPrev = null; return
	mana -= 6 * dt
	var a := aim(h); var origin: Vector3 = a.origin; var dir: Vector3 = a.dir
	var c: Vector3
	if vr: c = palm(h) + dir * 0.28
	else: c = origin + dir * 0.75 + Vector3(0, -0.15, 0)
	S.position = c
	S.quaternion = fromUnit(Vector3(0, 0, 1), dir.normalized())
	var u: Dictionary = S.userData; u.flash = maxf(0.0, float(u.get("flash", 0.0)) - dt * 4)
	u.rim.material.opacity = 0.7 + sin(g.time * 8) * 0.15 + u.flash * 0.3
	u.disc.material.opacity = 0.22 + u.flash * 0.4
	u.inner.rotation.z += dt * 2
	S.scale = Vector3.ONE * (1 + u.flash * 0.15)
	# удар щитом
	if Hh.shieldPrev != null and dt > 0: Hh.shieldVel = (c - Hh.shieldPrev) / dt
	Hh.shieldPrev = c
	var bc: Dictionary = Hh.bashCd
	for e in bc.keys():
		var t: float = bc[e]
		if t - dt <= 0: bc.erase(e)
		else: bc[e] = t - dt
	if vr and (Hh.shieldVel as Vector3).length() > 3:
		for e in g.targets():
			if e.dead or bc.has(e): continue
			if (e.center() as Vector3).distance_to(c) < e.radius + 0.55:
				bc[e] = 0.6
				g.hitEnemy(e, 12 * dmgMult, Hh.shieldVel, 7, {"src": "bash", "stun": 1.5, "quiet": true})
				g.fx.text(c + Vector3(0, 0.3, 0), "Удар щитом!", {"color": "#e0b0ff", "size": 0.18, "life": 0.6})
				g.sfx.clang(); g.haptic(h, 1, 80)

# ===== Ввод: мышь/клавиатура =====
## KeyboardEvent.code из события Godot (по физической клавише)
static func keyCode(ev: InputEventKey) -> String:
	var k := ev.physical_keycode
	if k == KEY_NONE: k = ev.keycode
	if k >= KEY_A and k <= KEY_Z: return "Key" + char(k)
	if k >= KEY_0 and k <= KEY_9: return "Digit" + char(k)
	match k:
		KEY_SPACE: return "Space"
		KEY_SHIFT: return "ShiftRight" if ev.location == KEY_LOCATION_RIGHT else "ShiftLeft"
		KEY_CTRL: return "ControlRight" if ev.location == KEY_LOCATION_RIGHT else "ControlLeft"
		KEY_ALT: return "AltRight" if ev.location == KEY_LOCATION_RIGHT else "AltLeft"
		KEY_ENTER: return "Enter"
		KEY_KP_ENTER: return "NumpadEnter"
		KEY_LEFT: return "ArrowLeft"
		KEY_RIGHT: return "ArrowRight"
		KEY_UP: return "ArrowUp"
		KEY_DOWN: return "ArrowDown"
		KEY_ESCAPE: return "Escape"
		KEY_TAB: return "Tab"
	return OS.get_keycode_string(k)

## Game вызывает из _input(event): аналог обработчиков keydown/keyup/mousedown/mouseup/mousemove/wheel в bindDesktop
func on_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var e := event as InputEventKey
		var code := keyCode(e)
		if not e.pressed: keys.erase(code); return
		if e.echo: return
		keys[code] = true
		if not game.running: return
		var k := code
		if k.begins_with("Digit") and k >= "Digit1" and k <= "Digit5": deskWeapon(int(k.substr(5)) - 1)
		if k == "KeyX": deskWeapon(-1)
		if k == "KeyQ": nextSpell("R", 1)
		if k == "KeyF": tryRoar()
		if k == "KeyR": tryRage()
		if k == "KeyZ": tryClap()
		if k == "Space": trySkill("R" if H.R.slot else "L")
		if k == "ShiftLeft" or k == "ShiftRight": tryDash(moveInput())
		if k == "KeyT":
			var h = "R" if H.R.slot else ("L" if H.L.slot else null)
			if h:
				var dir: Vector3 = aim(h).dir
				letGo(h, dir * 18 + Vector3(0, 1.2, 0))
		if k == "KeyV": game.powers.push("L")
		if k == "KeyB": game.gore.toggle()
		if k == "KeyO" or k == "Enter":
			if not game.interact.use(): game.castle.pullLever("key")
	elif event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		if not e.pressed:
			if e.button_index == MOUSE_BUTTON_LEFT: mouse.l = false
			if e.button_index == MOUSE_BUTTON_RIGHT: mouse.r = false
			return
		if not game.running: return
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN or e.button_index == MOUSE_BUTTON_WHEEL_UP:
			nextSpell("L", 1 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			return
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if e.button_index == MOUSE_BUTTON_LEFT:
			mouse.l = true
			if H.R.slot: startSwing()
		if e.button_index == MOUSE_BUTTON_RIGHT:
			mouse.r = true
			if H.L.slot and not H.R.slot: startSwing("L")
	elif event is InputEventMouseMotion:
		if vr or not game.running: return
		var locked := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if not locked and not mouse.l and not mouse.r: return
		var rel := (event as InputEventMouseMotion).screen_relative
		yaw -= rel.x * 0.0025; pitch -= rel.y * 0.0025
		pitch = maxf(-1.2, minf(1.0, pitch))

# после перехода в другую комнату: сбросить скорости рук, иначе рывок на сотни метров считается ударом или броском
func teleported() -> void:
	for h in ["R", "L"]:
		var Hh: Dictionary = H[h]
		Hh.prevPos = null; Hh.velHist.clear(); Hh.prev = []; Hh.vel = Vector3.ZERO
		if Hh.trail: Hh.trail.base.clear(); Hh.trail.tip.clear(); Hh.trail.age.clear()
		if Hh.rune:
			Hh.rune = null
			if Hh.stroke: Hh.stroke.clear()
	dash = null

# 1–5: взять оружие в правую руку (кинжалы — в обе), повтор или X — убрать за спину
func deskWeapon(i: int) -> void:
	if broken: return
	var same: bool = i >= 0 and H.R.slot != null and _sameDef(H.R.slot.def, Weapons.WEAPONS[i])
	for h in ["R", "L"]:
		if H[h].slot: letGo(h, null)
	for f in flying:
		if f.mode == "dis": T3.detach(f.mesh); toBody(f.slot)
	flying = flying.filter(func(f): return f.mode != "dis")
	if i < 0 or same: return
	var W = Weapons.WEAPONS[i]
	var free := slots.filter(func(s): return _sameDef(s.def, W) and not s.hand and not s.fly)
	if free.is_empty(): game.hud.toast("Оружие ещё в полёте"); return
	draw("R", free[0])
	if W.get("dual") and free.size() > 1: draw("L", free[1])
	stopCharge("R")
	if W.get("dual"): stopCharge("L")

func moveInput() -> Vector3:
	var f := forwardFlat(); var r := Vector3(-f.z, 0, f.x)
	var v := Vector3.ZERO
	if keys.has("KeyW"): v += f
	if keys.has("KeyS"): v -= f
	if keys.has("KeyD"): v += r
	if keys.has("KeyA"): v -= r
	return v

func desktopInput() -> Dictionary:
	var K := keys; wheel = 0
	return {
		"R": {"trig": mouse.l and not H.R.slot, "grip": false, "touch": true, "cycle": false, "guard": false, "raw": {"trig": 1.0 if mouse.l else 0.0, "grip": 0.0}},
		"L": {"trig": mouse.r and not H.L.slot, "grip": K.has("KeyG") or K.has("KeyC"), "touch": not K.has("KeyC"), "finger": K.has("KeyC"), "cycle": false, "guard": K.has("KeyE"), "rune": K.has("KeyH"), "raw": {"trig": 1.0 if mouse.r else 0.0, "grip": 1.0 if K.has("KeyG") else 0.0}},
	}

# ===== Кадр =====
func update(dt: float, xrInput = null) -> void:
	var g = game
	for k in cd.keys(): cd[k] = maxf(0.0, cd[k] - dt)
	rageT = maxf(0.0, rageT - dt)
	slamCd -= dt
	mana = minf(maxMana, mana + dt * (22.0 if rageT > 0 else 12.0))
	bloody = maxf(0.0, bloody - dt * 0.12)

	var move := Vector3.ZERO
	var input = null
	if not vr:
		g.camera.basis = Basis.from_euler(Vector3(pitch, yaw, 0), EULER_ORDER_YXZ)
		if keys.has("ArrowLeft"): yaw += dt * 2
		if keys.has("ArrowRight"): yaw -= dt * 2
		if keys.has("ArrowUp"): pitch = minf(1.0, pitch + dt * 1.5)
		if keys.has("ArrowDown"): pitch = maxf(-1.2, pitch - dt * 1.5)
		move = moveInput()
		input = desktopInput()
		if mouse.l and H.R.slot and swing.t < 0: startSwing()
		updateDesktopHands(dt)
	elif xrInput:
		move = _toMove(xrInput.get("move"))
		input = xrInput.get("hands")
	if disabled: move = Vector3.ZERO

	# движение
	if move.length_squared() > 0.001:
		if move.length() > 1: move = move.normalized()
		g.dolly.position += move * (3.2 * dt)
	if dash:
		dash.t += dt
		g.dolly.position += (dash.dir as Vector3) * (26 * dt)
		g.fx.particles.burst(g.bossCenter, 4, Toon.PURPLE, 1, 0.4, 0.4)
		for e in g.targets():
			if e.dead or dash.hit.has(e): continue
			if (e.center() as Vector3).distance_to(g.bossCenter) < 1.3:
				dash.hit[e] = true; g.hitEnemy(e, 15 * dmgMult, dash.dir, 5, {"src": "dash"})
		if dash.t > 0.18: dash = null
	var cp := _camPos()
	var kp: Vector3 = Arena.keepIn(Vector3(cp.x, 0, cp.z), 0.35, Arena.ARENA_R - 0.6)
	if g.castle:
		var r = g.castle.pushOut(kp, 0.3)   # если castle.pushOut возвращает вектор — берём его
		if r is Vector3: kp = r
	g.dolly.position.x += kp.x - cp.x; g.dolly.position.z += kp.z - cp.z

	updateBody(dt)
	var was := {"R": _bool(H.R.last, "trig"), "L": _bool(H.L.last, "trig")}
	for h in ["R", "L"]: updateHand(h, input.get(h) if input else null, dt)
	updateMerge(input, dt, was)
	updateFlying(dt)
	updateDissolve(dt)
	if rageT > 0:
		for h in ["R", "L"]: g.fx.particles.spawn(T3.world_pos(H[h].hold), Vector3(randf() - .5, 1.5, randf() - .5), Toon.PURPLE if randf() < .5 else 0xff60c0, 0.25, 0.5)
	sampleWeapons(dt)

func updateBody(dt: float) -> void:
	var g = game
	body.position = _camPos()
	var f := _camDir(); f.y = 0
	if f.length_squared() > 1e-4:
		var yw := atan2(-f.x, -f.z)
		var d := yw - bodyYaw; d = atan2(sin(d), cos(d))
		bodyYaw += d * minf(1.0, dt * (8.0 if absf(d) > 1.2 else 2.5))
	body.rotation = Vector3(0, bodyYaw, 0)
	# на компьютере оружие за спиной не мешает обзору
	for s in slots:
		if s.hand or s.fly: continue
		s.mesh.visible = not broken
		var hv: float = s.hover; s.hover = maxf(0.0, s.hover - dt * 4)
		if _matHas(s.mesh, "emissive"): s.mesh.material.emissive = Color(0.35 * hv, 0.1 * hv, 0.6 * hv)
	# чужое оружие слегка мерцает, чтобы его было видно; ярче — когда рука рядом
	for L in loose:
		if L.hand: continue
		var hv: float = L.hover; L.hover = maxf(0.0, L.hover - dt * 4)
		var p := 0.08 + 0.06 * sin(g.time * 3 + L.i)
		if _matHas(L.mesh, "emissive"): L.mesh.material.emissive = Color(p + 0.35 * hv, p * 0.4 + 0.1 * hv, p * 1.4 + 0.6 * hv)

func updateHand(h: String, I, dt: float) -> void:
	var g = game; var Hh: Dictionary = H[h]; var L: Dictionary = Hh.last
	if I == null: I = {"trig": false, "grip": false, "touch": false, "cycle": false, "guard": false, "raw": {"trig": 0.0, "grip": 0.0}}
	if disabled:
		I = (I as Dictionary).duplicate()
		I.trig = false; I.grip = false; I.cycle = false; I.guard = false; I.rune = false
	var iTrig := _bool(I, "trig"); var iGrip := _bool(I, "grip"); var iGuard := _bool(I, "guard")
	var iFinger := _bool(I, "finger"); var iTouch := _bool(I, "touch")
	var lTrig := _bool(L, "trig"); var lGrip := _bool(L, "grip"); var lGuard := _bool(L, "guard")
	if I.get("raw"): Hh.raw = I.raw
	Hh.hidden = maxf(0.0, Hh.hidden - dt)
	# скорость руки
	var pos := T3.world_pos(Hh.hold)
	if Hh.prevPos != null and dt > 0:
		var v: Vector3 = (pos - Hh.prevPos) / dt
		Hh.vel = (Hh.vel as Vector3).lerp(v, 0.5)
		Hh.velHist.append({"v": v, "t": g.time})
		if Hh.velHist.size() > 8: Hh.velHist.pop_front()
	Hh.prevPos = pos
	var P = g.powers

	# подсветка ближайшего оружия на теле
	var near = nearSlot(pos) if (not Hh.slot and not P.holding(h) and not broken) else null
	if near: near.hover = 1.0
	if not near and not Hh.slot and not broken and vr:
		var lw0 = nearLoose(pos)
		if lw0: lw0.hover = 1.0
	if near and not _same(near, Hh.hoverSlot) and vr: g.haptic(h, 0.25, 25)
	Hh.hoverSlot = near

	# --- хват ---
	if iGrip and not lGrip:
		var lw = nearLoose(pos) if (not Hh.slot and not near and not broken) else null
		if near and vr: draw(h, near)
		elif lw: draw(h, lw, "pick")
		elif not Hh.slot and catchFlying(h, pos): pass
		elif not vr and iFinger: startFinger(h)
		elif not Hh.slot and not P.holding(h):
			# хват = общий телекинез: ближайшая по направлению руки цель — враг, существо, тело, предмет или оружие
			var wpn = recallTarget(h); var obj = P.grab(h, {"probe": true})
			if obj is String and obj == "grab": pass          # рядом что-то — просто схватили рукой
			elif wpn and (not obj or wpn.ang <= obj.ang): tryRecall(h, wpn.slot)
			elif obj: P.grab(h, {"take": obj.o})
			else: P.heroCheck(h)
			gesture(h, "grab")
		if Hh.charge and (Hh.slot or P.holding(h) or Hh.finger): stopCharge(h)
	if not iGrip and lGrip:
		if Hh.slot and vr:
			var pk := peakVel(h); var sp := pk.length()
			letGo(h, pk * 2.3 + Vector3(0, 1.2, 0) if sp > 3 else null)
			gesture(h, "throw" if sp > 3 else "open")
		if P.holding(h):
			if (Hh.vel as Vector3).length() > 3: gesture(h, "throw")
			else: gesture(h, "open")
			P.release(h)
		stopFinger(h)
	if Hh.finger:
		# палец согнули (курок) — магия пальца прекращается
		if vr and iTouch and not iFinger and Hh.fingerSt.t > 0.25: stopFinger(h)
		else:
			var dir: Vector3 = aim(h).dir
			var ok = Magic.fingerTick(g, Hh.finger, fingerTip(h), dir, dt, Hh.fingerSt)
			if not ok: stopFinger(h); g.hud.toast("Мало маны")

	# --- курок ---
	if iTrig and not lTrig:
		if Hh.slot: trySkill(h)
		elif not iGrip and not P.holding(h): startCharge(h)
	if Hh.charge:
		Hh.charge.t += dt
		var C = Hh.charge; var k := minf(1.0, C.t / C.sp.charge)
		var pulse := 1 + sin(g.time * 30) * 0.15 if k >= 1 else 1.0
		Hh.orb.scale = Vector3.ONE * ((0.5 + 1.6 * k) * pulse)
		Vfx.animateOrb(Hh.orb, k, g.time)
		if Hh.snd: _snd(Hh.snd, "set", [0.02 if merge else 0.07 + 0.16 * k, 1.3 + 0.9 * k])
		if randf() < 0.6:
			var o := palm(h)
			var a := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized() * 0.25
			g.fx.particles.spawn(o + a, a * -3, 0xffffff if k >= 1 else Toon.PURPLE, 0.06, 0.12)
		if k >= 1 and not C.get("full"):
			C.full = true; g.haptic(h, 0.5, 40)
			# заряд полный: вспышка-звёздочка и звонкий отклик
			var o := palm(h); g.fx.impact(o, "purple", 0.5); g.fx.particles.burst(o, 14, 0xffffff, 2, 0.05, 0.3, {"star": true})
			if _has(g.sfx, "chargeFull"): g.sfx.chargeFull()
		if vr and C.t > 0.1: g.haptic(h, 0.08 + 0.2 * k, 16)
		if not merge:
			if not iTrig and lTrig: fireCharge(h)   # выстрел только когда отпустил курок — держать можно сколько угодно

	# --- смена заклинания ---
	if _bool(I, "cycle"): nextSpell(h, 1)
	# --- A/X: короткое нажатие меняет заклинание, удержание — рисуем руну пальцем ---
	updateRune(h, I, dt)

	# --- B/Y: короткое нажатие — толчок, удержание — щит ---
	if iGuard and not lGuard: Hh.guardT = 0.0
	var shield := false
	if iGuard and Hh.guardT >= 0:
		Hh.guardT += dt
		if Hh.guardT > 0.25 or not vr: shield = true
	if not iGuard and lGuard:
		if vr and Hh.guardT >= 0 and Hh.guardT <= 0.25: P.push(h)
		Hh.guardT = -1.0
	updateShield(h, shield, dt)

	# --- поза пальцев ---
	orientHand(h, dt)
	poseHand(h, I)
	Hh.model.update(dt)
	# оружие вырастает в руке
	if Hh.slot:
		var m = Hh.slot.mesh
		if Hh.slot.grow < 1:
			Hh.slot.grow = minf(1.0, Hh.slot.grow + dt * 5); m.scale = Vector3.ONE * Hh.slot.grow
		m.visible = Hh.hidden <= 0 and not broken
		var bk: float = bloody if (g.gore and g.gore.enabled) else 0.0
		if _matHas(m, "color"): m.material.color = Color(1, 1 - bk * 0.55, 1 - bk * 0.55)
	Hh.last = {"trig": iTrig, "grip": iGrip, "guard": iGuard, "rune": _bool(I, "rune")}

# точка, которой рисуем: кончик указательного пальца (на компьютере — точка перед глазами)
func runePoint(h: String) -> Vector3:
	if vr: return fingerTip(h)
	return _camPos() + _camDir() * 1.2

func updateRune(h: String, I, dt: float) -> void:
	var g = game; var Hh: Dictionary = H[h]; var L: Dictionary = Hh.last
	var iRune := _bool(I, "rune")
	if iRune and not _bool(L, "rune"):
		Hh.rune = {"t": 0.0, "drawing": false, "start": runePoint(h)}
	var R = Hh.rune
	if not R: return
	if iRune:
		R.t += dt
		var p := runePoint(h)
		if not R.drawing and (R.t > 0.22 or p.distance_to(R.start) > 0.05):
			R.drawing = true
			if not Hh.stroke: Hh.stroke = Runes.RuneStroke.new(g.scene)
			Hh.stroke.start(R.start)
			g.sfx.tone(700, 0.15, 0.04, "sine", 1.5)
		if R.drawing:
			if Hh.stroke.add(p) and vr and randf() < 0.3: g.haptic(h, 0.12, 10)
			Hh.stroke.update(g.time)
			if randf() < 0.4: g.fx.particles.spawn(p, Vector3(0, 0.2, 0), 0xe0b0ff, 0.04, 0.3, {"star": true})
		return
	# отпустили кнопку
	Hh.rune = null
	if not R.drawing: nextSpell(h, 1); return
	var pts: Array = Array(Hh.stroke.pts).duplicate()
	Hh.stroke.clear()
	gesture(h, "fire")
	var ln := 0.0
	for i in range(1, pts.size()): ln += (pts[i] as Vector3).distance_to(pts[i - 1])
	if ln < 0.12: return
	var cost := clampf(8 + 20 * ln, 15, 45)
	if mana < cost: g.hud.toast("Мало маны"); g.sfx.tone(200, 0.2, 0.1, "square", 0.6); return
	var head := _camPos(); var look := _camDir()
	var dir := look
	if vr:
		var c := Vector3.ZERO
		for p in pts: c += p
		c /= pts.size()
		var hd := c - head
		if hd.length_squared() > 0.01: dir = hd.normalized().lerp(look, 0.5).normalized()
	var R2 = Runes.castRune(g, pts, dir, fingerTip(h) if vr else head, 1.5 if rageT > 0 else 1.0)
	if R2:
		mana -= cost
		if vr: g.haptic(h, 0.6, 60)

# ближайшее чужое оружие, до рукояти или древка которого дотянулась рука
func nearLoose(p: Vector3):
	var best = null; var bd := 0.22 if vr else 1.3
	for L in loose:
		if L.hand or (L.fly and L.fly.mode != "stuck"): continue
		var xf := T3.world_xf(L.mesh)
		var a := xf * Vector3(0, 0, 0.22); var b := xf * Vector3(0, 0, -maxf(0.15, tipLen(L.def) - 0.55))
		var d := segPointDist(a, b, p)
		if d < bd: bd = d; best = L
	return best

# Призыв: открытая рука, направленная на своё брошенное или чужое оружие, притягивает его в ладонь
func recallTarget(h: String):
	var a := aim(h); var origin: Vector3 = a.origin; var dir: Vector3 = a.dir
	var best = null; var ba := RECALL_CONE
	var cand := []
	for f in flying:
		if f.mode != "recall": cand.append(f.slot)
	for L in loose:
		if not L.hand and (not L.fly or L.fly.mode == "stuck"): cand.append(L)
	for s in cand:
		var c: Vector3 = T3.world_xf(s.mesh) * Vector3(0, 0, -tipLen(s.def) * 0.4)
		var v := c - origin; var dist := v.length()
		if dist > 26 or dist < 0.5: continue
		var ang := v.normalized().angle_to(dir) - minf(0.1, 0.6 / dist)
		if ang < ba: ba = ang; best = s
	return {"slot": best, "ang": ba} if best else null

func tryRecall(h: String, best = null) -> bool:
	if not best:
		var t = recallTarget(h)
		if not t: return false
		best = t.slot
	var f = best.fly
	if not f:
		f = {"slot": best, "mesh": best.mesh, "def": best.def, "vel": Vector3(0, 3, 0), "t": 0.0, "mode": "recall", "hits": {}, "spin": 0.0, "thrower": h, "axis": null, "ang": 0.0, "base": null, "recall": null}
		best.fly = f; flying.append(f)
	if f.mode == "dis": best.dis = minf(best.dis, 0.5); best.disDir = -1
	f.mode = "recall"; f.recall = h; f.t = 0.0; f.hits.clear()
	var g = game
	g.sfx.force(); g.haptic(h, 0.6, 80)
	g.fx.text(g.bossHead + forwardFlat() * 1.6, "Ко мне!", {"color": "#e0b0ff", "size": 0.18, "life": 0.6})
	return true

# Подправить бросок к ближайшему врагу в узком конусе (с учётом падения)
func aimAssist(from: Vector3, vel: Vector3) -> Vector3:
	var sp := maxf(14.0, vel.length()); var dir := vel.normalized()
	var best = null; var ba := 0.42
	for e in game.targets():
		if e.dead: continue
		var c: Vector3 = e.center(); var v := c - from; var d := v.length()
		if d > 24 or d < 1: continue
		var a := v.normalized().angle_to(dir)
		if a < ba: ba = a; best = c
	if best == null: return dir * sp
	var t: float = (best as Vector3).distance_to(from) / sp
	var aimP: Vector3 = best; aimP.y += 0.5 * 5 * t * t
	return (aimP - from).normalized() * sp

func unforge(slot: Dictionary) -> void:
	slot.disDir = 1; slot.dis = maxf(0.0, slot.dis)
	if _has(game.sfx, "unforge"): game.sfx.unforge()

# Сборка и распад оружия: шейдер растворения + частицы
func updateDissolve(dt: float) -> void:
	var P = game.fx.particles
	for s in slots + loose:
		if not s.disDir: continue
		s.dis = minf(1.0, maxf(0.0, s.dis + s.disDir * dt / DIS_T))
		Weapons.setDissolve(s.mesh, s.dis)
		var m = s.mesh
		var pos: PackedVector3Array = m.geometry.pos if m.geometry else PackedVector3Array()
		if m.visible and m.get_parent() and pos.size() > 0:
			var xf := T3.world_xf(m)
			var n := 5 if s.hand else 3
			for k in n:
				var w: Vector3 = xf * pos[randi() % pos.size()]
				if s.disDir < 0:
					# частицы слетаются к поверхности оружия
					var o := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized() * (0.18 + randf() * 0.15)
					var life := 0.16 + randf() * 0.08
					P.spawn(w + o, o * (-1.0 / life), Toon.PURPLE if k % 2 else 0xf0d8ff, 0.035 + randf() * 0.03, life, {"drag": 0, "star": k == 0})
				else:
					# и разлетаются искрами вверх
					P.spawn(w, Vector3((randf() - 0.5) * 1.2, 0.6 + randf() * 1.2, (randf() - 0.5) * 1.2), Toon.PURPLE if k % 2 else Toon.PURPLE_HOT, 0.04 + randf() * 0.03, 0.45, {"drag": 1.2, "star": k == 0})
		if s.dis <= 0 or s.dis >= 1: s.disDir = 0

func nearSlot(p: Vector3):
	var best = null; var bd := REACH_SLOT
	for s in slots:
		if s.hand or s.fly: continue
		var d := slotWorld(s).distance_to(p)
		if d < bd: bd = d; best = s
	return best

func catchFlying(h: String, p: Vector3) -> bool:
	for f in flying:
		if (f.mesh.position as Vector3).distance_to(p) < REACH_CATCH:
			T3.detach(f.mesh); flying.remove_at(_idx(flying, f)); f.slot.fly = null
			draw(h, f.slot, "catch")
			game.fx.text(p + Vector3(0, 0.25, 0), "Поймал!", {"color": "#e0b0ff", "size": 0.16, "life": 0.5})
			return true
	return false

func poseHand(h: String, I) -> void:
	var Hh: Dictionary = H[h]; var M = Hh.model; var P = game.powers; var t: float = game.time
	var raw = Hh.raw if Hh.raw else {}
	var tw := func(i: int) -> float: return sin(t * 37 + i * 1.7) * 0.04      # дрожь пальцев от силы
	var o: Dictionary
	if Hh.slot: o = {"index": 1.0, "middle": 1.0, "ring": 1.0, "pinky": 1.0, "thumb": 1.0, "up": 0.0, "wrap": true, "wrapR": Hh.slot.def.gripR, "spread": 0.0}
	elif Hh.finger: o = {"index": 0.0, "middle": 1.0, "ring": 1.0, "pinky": 1.0, "thumb": 0.9, "up": 0.3, "wrap": false, "spread": 0.0}
	elif Hh.rune and Hh.rune.drawing: o = {"index": 0.0, "middle": 0.85, "ring": 0.9, "pinky": 0.95, "thumb": 0.7, "up": 0.2, "wrap": false, "spread": 0.0}
	elif P.holding(h):
		var tk = P.hands[h].tk
		if tk: o = {"index": 0.45 + tw.call(0), "middle": 0.5 + tw.call(1), "ring": 0.55 + tw.call(2), "pinky": 0.6 + tw.call(3), "thumb": 0.4, "up": 0.0, "wrap": false, "spread": 1.1}
		else: o = {"index": 0.75, "middle": 0.75, "ring": 0.75, "pinky": 0.75, "thumb": 0.55, "up": 0.0, "wrap": false, "spread": 0.3}
	elif Hh.charge or merge:
		# заряд: пальцы «когтем», чем сильнее заряд — тем сильнее сжаты и дрожат
		var k := 1.0 if merge else minf(1.0, Hh.charge.t / Hh.charge.sp.charge)
		var c := 0.1 + 0.3 * k; var a := 1 + 2 * k
		o = {"index": c + tw.call(0) * a, "middle": c + 0.03 + tw.call(1) * a, "ring": c + 0.06 + tw.call(2) * a, "pinky": c + 0.09 + tw.call(3) * a, "thumb": 0.15, "up": 0.0, "wrap": false, "spread": 1.3}
	elif Hh.shieldOn: o = {"index": 0.02, "middle": 0.02, "ring": 0.03, "pinky": 0.05, "thumb": 0.05, "up": 0.0, "wrap": false, "spread": 1.5}
	elif not vr: o = {"index": 0.45, "middle": 0.5, "ring": 0.55, "pinky": 0.6, "thumb": 0.4, "up": 0.5, "wrap": false, "spread": 0.2}
	else:
		# свободная рука: пальцы вытянуты и чуть разведены, курок сгибает указательный, хват — остальные; лёгкое «дыхание» пальцев
		var tr := maxf(float(raw.get("trig", 0.0)), 0.15 if _bool(I, "touch") else 0.0); var gr := float(raw.get("grip", 0.0))
		var w := func(i: int) -> float: return (sin(t * 1.6 + i * 0.9) + 1) * 0.03
		o = {"index": tr + w.call(0), "middle": gr + w.call(1), "ring": gr + w.call(2), "pinky": gr + w.call(3), "thumb": 0.3 if raw.get("thumb", false) else 0.12 + gr * 0.5, "up": 0.0, "wrap": false, "spread": 1.2 * (1 - gr)}
	# жесты поверх позы
	var G = Hh.gest
	if G:
		var age: float = t - G.at
		var D: float = {"fire": 0.3, "throw": 0.35, "open": 0.25, "grab": 0.18}.get(G.kind, 0.3)
		if age > D: Hh.gest = null
		elif not Hh.slot or G.kind == "grab":
			var k := 1 - age / D
			if G.kind == "grab":
				for n in ["index", "middle", "ring", "pinky"]: o[n] = minf(1.1, o[n] + 0.35 * k)
			else:
				# пальцы резко раскрываются и разлетаются в стороны
				for n in ["index", "middle", "ring", "pinky"]: o[n] = o[n] * (1 - k)
				o.thumb = o.thumb * (1 - k); o.spread = maxf(float(o.get("spread", 0.0)), 1.7 * k)
				if G.kind == "throw" or G.kind == "fire": o.up = 0.0
	M.pose(o)

func updateMerge(input, dt: float, was := {}) -> void:
	var g = game; var R: Dictionary = H.R; var L: Dictionary = H.L
	var both = R.charge and L.charge
	if not merge and both:
		var close: bool = palm("R").distance_to(palm("L")) < MERGE_DIST if vr else (mouse.l and mouse.r)
		if close:
			merge = {"t": minf(R.charge.t, L.charge.t) * 0.5, "arc": 0.0, "full": false}
			R.orb.visible = false; L.orb.visible = false; mergeOrb.visible = true
			g.fx.text(g.bossHead + forwardFlat() * 1.4 + Vector3(0, -0.4, 0), "Мощная магия: " + Magic.BIG[bigKind()].name, {"color": "#ffb0ff", "size": 0.14, "life": 0.9})
			g.sfx.magic(); g.haptic("L", 0.7, 80); g.haptic("R", 0.7, 80)
			stopMergeSnd(); mergeSnd = g.sfx.loop("DSGNDron_DroneCreepy_OS_01", 0.25, 0.8) if _has(g.sfx, "loop") else null
	if merge:
		if not R.charge or not L.charge: merge = null; mergeOrb.visible = false; stopMergeSnd(); return
		var M = merge; M.t += dt
		var k := minf(1.0, M.t / 1.4)
		var c: Vector3 = palm("R").lerp(palm("L"), 0.5) if vr else T3.world_xf(g.camera) * Vector3(0, -0.25, -0.75)
		mergeOrb.position = c
		mergeOrb.scale = Vector3.ONE * ((0.6 + 1.6 * k) * (1 + sin(g.time * 30) * 0.12 if k >= 1 else 1.0))
		Vfx.animateOrb(mergeOrb, k, g.time, g.camera)
		if mergeSnd: _snd(mergeSnd, "set", [0.25 + 0.45 * k, 0.8 + 0.7 * k])
		# вихрь: частицы закручиваются и всасываются в сферу вокруг оси взгляда
		var axis := _camDir()
		Vfx.vortex(g.fx.particles, c, k, g.time, axis)
		# молнии от ладоней к сфере
		M.arc = float(M.get("arc", 0.0)) - dt
		if M.arc <= 0:
			M.arc = 0.18 - 0.1 * k
			var src: Vector3 = palm("R" if randf() < 0.5 else "L") if vr else c + Vector3((randf() - 0.5) * 0.6, -0.2, 0.1)
			g.fx.bolt([src, c], 0xd090ff, 0.008 + 0.01 * k, 0.12)
		if k >= 1 and not M.get("full"):
			M.full = true
			g.fx.impact(c, "white", 1.2); g.fx.particles.burst(c, 40, 0xffffff, 4, 0.07, 0.4, {"star": true})
			g.haptic("L", 0.9, 60); g.haptic("R", 0.9, 60)
			if _has(g.sfx, "chargeFull"): g.sfx.chargeFull(true)
		if vr: g.haptic("L", 0.15 + 0.3 * k, 16); g.haptic("R", 0.15 + 0.3 * k, 16)
		var released: bool = input != null and ((not _bool(input.get("R"), "trig") and was.get("R", false)) or (not _bool(input.get("L"), "trig") and was.get("L", false)))
		if released: fireMerge()
	elif vr and not R.charge and not L.charge and not R.slot and not L.slot:
		# хлопок ладонями
		var pr := palm("R"); var pl := palm("L")
		var d := pr.distance_to(pl)
		var closing := ((R.vel as Vector3) - (L.vel as Vector3)).dot((pl - pr).normalized())
		if d < 0.16 and closing > 2.2 and cd.clap <= 0: tryClap()

func updateDesktopHands(dt: float) -> void:
	var bob := sin(game.time * 2) * 0.01
	for h in ["R", "L"]:
		var Hh: Dictionary = H[h]; var D: G3 = deskR if h == "R" else deskL; var s := 1.0 if h == "R" else -1.0
		if Hh.slot:
			var d = Hh.slot.def
			var p0 = d.swing[0][1]; var r0 = d.swing[0][2]
			D.position = Vector3(s * float(p0[0]), float(p0[1]) + bob, float(p0[2]))
			var e := _v(r0)
			if s < 0: e.y *= -1; e.z *= -1
			D.quaternion = _euYXZ(e)
		else:
			var push := minf(1.0, Hh.charge.t / Hh.charge.sp.charge) * 0.12 if Hh.charge else 0.0
			D.position = Vector3(s * 0.33, -0.32 + bob, -0.5 - push - (0.1 if Hh.shieldOn else 0.0))
			D.quaternion = _euYXZ(Vector3(0.85 + (-0.5 if (Hh.charge or Hh.shieldOn) else 0.0), -0.15 * s, 0))
	if swing.t >= 0:
		var Hs: Dictionary = H[swing.hand]
		if not Hs.slot: swing.t = -1.0; return
		var d = Hs.slot.def
		swing.t += dt / (d.dur / (1.3 if rageT > 0 else 1.0))
		var k := minf(1.0, swing.t)
		var target: G3 = deskR if swing.hand == "R" else deskL
		var pq: Array = Weapons.swingPose(d, k)
		var tp: Vector3 = pq[0]; var tq: Quaternion = pq[1]
		if swing.hand == "L":
			tp.x *= -1
			var e := Basis(tq).get_euler(EULER_ORDER_YXZ); e.y *= -1; e.z *= -1
			tq = _euYXZ(e)
		target.position = tp; target.quaternion = tq
		if swing.t >= 1: swing.t = -1.0

# ===== брошенное оружие: летит, рубит, втыкается; потом рассыпается и собирается на спине =====
func updateFlying(dt: float) -> void:
	var g = game
	var i := flying.size() - 1
	while i >= 0:
		var F = flying[i]; var m = F.mesh; var S = F.slot
		i -= 1
		F.t += dt
		if F.mode == "throw" or F.mode == "fall" or F.mode == "drop":
			F.vel.y -= (5.0 if F.mode == "throw" else 12.0) * dt
			if F.mode == "drop": F.vel *= maxf(0.0, 1 - dt * 1.5)
			m.position += (F.vel as Vector3) * dt
			if F.mode == "drop": m.quaternion = (m.quaternion as Quaternion).normalized().slerp(lyingQuat(m), minf(1.0, dt * 4))
			elif F.spin and F.axis != null:
				F.ang += F.spin * dt
				var q: Quaternion = Quaternion(F.axis, -F.ang) * (F.base as Quaternion)
				if F.t < 0.15: m.quaternion = (m.quaternion as Quaternion).normalized().slerp(q.normalized(), minf(1.0, dt * 22))
				else: m.quaternion = q.normalized()
			elif F.spin: m.quaternion = (m.quaternion as Quaternion) * Quaternion(Vector3(1, 0, 0), -F.spin * dt)
			else: T3.look_at(m, m.position - F.vel)
			if F.mode != "drop": flyHits(F)
			if F.hits.size() >= 4 and F.mode == "throw": F.mode = "fall"; F.vel *= 0.3
			if F.mode == "throw" and F.t > 3: F.mode = "fall"
			var room = Arena.regionAt(m.position.x, m.position.z)
			var ceil: float = room.h - 0.15 if room else Arena.ceilAt(m.position.x, m.position.z)
			if m.position.y > ceil: m.position.y = ceil; F.vel.y = -absf(F.vel.y) * 0.3
			var hitPillar := false
			if not room:
				var pills = g.world.get("pillars") if g.world else null
				for pl in (pills if pills else []):
					if Vector2(m.position.x - pl.x, m.position.z - pl.z).length() < Arena.PIER_R + 0.05 and m.position.y < Arena.SPRING: hitPillar = true
			var before: Vector3 = m.position
			var after: Vector3 = Arena.keepIn(before, 0.12 if room else 0.0, WALL_STICK)
			var wallHit := after != before
			m.position = after
			if wallHit or hitPillar:
				stick(F, "wall")
			elif m.position.y < 0.12:
				m.position.y = 0.12
				stick(F, "lie" if F.mode == "drop" else "floor")
		elif F.mode == "stuck":
			if not S.loose and F.t > STUCK_T: F.mode = "dis"; unforge(S)
		elif F.mode == "dis":
			if S.dis >= 1: flying.remove_at(i + 1); T3.detach(m); toBody(S, true)
		elif F.mode == "recall":
			var Hr: Dictionary = H[F.recall]
			if Hr.slot or broken: F.mode = "fall"; continue
			var target := T3.world_pos(Hr.hold)
			var to: Vector3 = target - m.position; var dist := to.length()
			F.vel = (F.vel as Vector3).lerp(to.normalized() * (minf(30.0, 10 + F.t * 30) * minf(1.0, dist + 0.4)), minf(1.0, dt * 7))
			m.position += (F.vel as Vector3) * dt
			m.quaternion = (m.quaternion as Quaternion).normalized().slerp(T3.world_quat(Hr.hold).normalized(), minf(1.0, dt * (12.0 if dist < 2 else 4.0)))
			if randf() < 0.6: g.fx.particles.spawn(m.position, Vector3.ZERO, Toon.PURPLE, 0.12, 0.3, {"star": true})
			if F.t > 0.05: flyHits(F)
			if dist < 0.3 or F.t > 2.5:
				flying.remove_at(i + 1); S.fly = null
				draw(F.recall, S, "catch")
				g.haptic(F.recall, 1, 90)

# положение «лёжа на полу»: клинок горизонтально, плашмя
func lyingQuat(m: Node3D) -> Quaternion:
	var f: Vector3 = m.quaternion * Vector3(0, 0, -1); f.y = 0
	if f.length_squared() < 1e-4: f = Vector3(1, 0, 0)
	var q := fromUnit(Vector3(0, 0, -1), f.normalized())
	return (q * Quaternion(Vector3(0, 0, 1), PI / 2)).normalized()

func stick(F: Dictionary, where: String) -> void:
	var g = game; var m = F.mesh
	if where == "lie" or (where == "floor" and (F.def.get("blunt") or F.spin)):
		# падает плашмя
		m.quaternion = lyingQuat(m); m.position.y = 0.1
		g.sfx.thud(0.4)
	else:
		# втыкается остриём
		g.sfx.clang(); g.shake(0.03)
	g.fx.particles.burst(m.position, 12, 0x8a7aa0, 2.5, 0.12, 0.45, {"grav": 6, "up": 1})
	F.mode = "stuck"; F.t = 0.0; F.vel = Vector3.ZERO

func flyHits(F: Dictionary) -> void:
	var g = game; var m = F.mesh; var d = F.def
	var xf := T3.world_xf(m)
	var a: Vector3 = xf * _v(d.hits[0]); var b: Vector3 = xf * _v(d.hits[d.hits.size() - 1])
	var r := -INF
	for hh in d.hits: r = maxf(r, float(hh[3]))
	r += 0.1
	var blunt: bool = bool(d.get("blunt", false)); var heavy: bool = bool(d.get("heavy", false))
	for e in g.targets():
		if e.dead or F.hits.has(e): continue
		var c: Vector3 = e.center()
		if segPointDist(a, b, c) < r + e.radius + 0.15:
			F.hits[e] = true
			g.hitEnemy(e, d.dmg * 1.1 * dmgMult * (1.5 if F.slot.get("tempered", false) else 1.0), F.vel, 6 if heavy else 4, {"src": "weaponThrow", "at": c, "cut": null if blunt else {"a": a, "b": b}, "blunt": blunt, "heavy": heavy, "crit": true})
			g.sfx.hit(heavy)
			if heavy: F.vel *= 0.7
	if g.gore and not blunt: g.gore.cutCorpses(a, b, (F.vel as Vector3).normalized() * 4, 0.8)
	if g.destruct: g.destruct.weapon(a, b, F.vel, (F.vel as Vector3).length(), d, "fly" + str(d.id), dmgMult)

# Проверка попаданий оружием (по скорости клинка)
func sampleWeapons(dt: float) -> void:
	var g = game
	parryPts.clear()
	for hk in ["R", "L"]:
		var Hh: Dictionary = H[hk]; var hold: Node3D = Hh.hold; var prev: Array = Hh.prev; var trail = Hh.trail
		if not Hh.slot:
			var hp_ := T3.world_pos(hold)
			trail.push(hp_, hp_, 0); Hh.prev = []; continue
		var d = Hh.slot.def
		var heavy: bool = bool(d.get("heavy", false)); var blunt: bool = bool(d.get("blunt", false))
		var hiddenH: bool = Hh.hidden > 0 or broken
		var active := not hiddenH; var tipVel = null
		var hx := T3.world_xf(hold)
		var nh: int = d.hits.size()
		var bladeA: Vector3 = hx * _v(d.hits[0])
		var bladeB: Vector3 = hx * _v(d.hits[nh - 1])
		var cut = null if blunt else {"a": bladeA, "b": bladeB + (bladeB - bladeA).normalized() * 0.1}
		if not vr:
			var ks: float = swing.t
			active = active and swing.hand == hk and ks >= d.hitWindow[0] and ks <= d.hitWindow[1]
		var maxSpeed := 0.0
		if prev.size() < nh: prev.resize(nh)
		for i in nh:
			var hh = d.hits[i]
			var wp: Vector3 = hx * _v(hh)
			var pv = prev[i]
			var speed: float = wp.distance_to(pv) / dt if (pv != null and dt > 0) else 0.0
			var vel: Vector3 = wp - pv if pv != null else Vector3.ZERO
			prev[i] = wp
			maxSpeed = maxf(maxSpeed, speed)
			if i == nh - 1: tipVel = vel
			if hiddenH: continue
			if speed > 2.5: parryPts.append(wp)
			if not active or speed < d.minSpeed: continue
			for e in g.targets():
				if e.dead or e.get("held"): continue
				var key: String = hk + ("" if vr else str(swing.id))
				if e.hitCd.has(key): continue
				var ep: Vector3 = e.root.position
				var top: float = ep.y + e.height + (0.05 if vr else 0.8)
				var cy := maxf(ep.y + 0.05, minf(top, wp.y))
				var dist := Vector3(wp.x - ep.x, wp.y - cy, wp.z - ep.z).length()
				if dist < float(hh[3]) + e.radius + (0.0 if vr else 0.2):
					e.hitCd[key] = 0.45 if vr else 1.0
					var k := minf(1.5, maxf(0.55, speed / d.ref))
					var crit: bool = speed > d.ref * 1.5
					var dmg: float = d.dmg * k * dmgMult * (1.5 if crit else 1.0) * (1.5 if Hh.slot.get("tempered", false) else 1.0)
					g.hitEnemy(e, dmg, vel if vel.length_squared() > 1e-6 else forwardFlat(), (5.0 if heavy else 3.0) * k, {"src": "melee", "crit": crit, "heavy": heavy, "blunt": blunt, "at": wp, "cut": cut})
					g.haptic(hk, 1.0 if heavy else 0.6, 90 if heavy else 50)
			if d.get("slam") and i == 0 and wp.y < 0.3 and vel.y < -0.02 and speed > 3 and slamCd <= 0 and active:
				slamCd = 0.7
				var c := Vector3(wp.x, 0, wp.z)
				g.fx.ring(c, Toon.PURPLE, 2.8, 0.5); g.fx.particles.burst(Vector3(c.x, 0.2, c.z), 30, 0x8a7aa0, 4, 0.2, 0.7, {"grav": 9, "up": 1.5})
				Magic.aoe(g, c, 2.4, 28 * dmgMult, 3, {"src": "slam", "lift": 4, "stun": 0.8})
				g.sfx.boom(); g.shake(0.2); g.haptic(hk, 1, 150)
		if active and cut and g.gore and maxSpeed > d.minSpeed * 1.2 and tipVel != null: g.gore.cutCorpses(cut.a, cut.b, (tipVel as Vector3).normalized() * 4, 0.8)
		if active and not hiddenH and maxSpeed > d.minSpeed and tipVel != null and g.destruct:
			var key2: String = "w" + hk + ("" if vr else str(swing.id))
			if g.destruct.weapon(bladeA, bladeB, tipVel, maxSpeed, d, key2, dmgMult): g.haptic(hk, 0.9 if heavy else 0.5, 60)
		var b: Vector3 = hx * _v(d.trail[0]); var t: Vector3 = hx * _v(d.trail[1])
		trail.push(b, t, 0.0 if hiddenH else minf(1.0, maxf(0.0, (maxSpeed - 2) / 6)))
		if not hiddenH and maxSpeed > 7 and randf() < 0.5: g.fx.particles.spawn(t, Vector3.ZERO, d.color, 0.15, 0.3, {"star": true})
	H.R.trail.update(dt); H.L.trail.update(dt)
