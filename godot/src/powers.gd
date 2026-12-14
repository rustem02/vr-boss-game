## Порт powers.js: захват и бросок, телекинез (притянуть, удержать, отбросить) и толчок. Работают обеими руками.
##
## Отличия от JS: anchor(h) возвращает новый Vector3 (аргумента-приёмника нет);
## hands[h] — Dictionary {obj, tk, dist, pos, prev, vel, hist, pull}; thrownSet = {} (вместо Set).
## Ожидается от Player: aim(h) → {origin, dir}, H[h].hold (Node3D), H[h].slot, mana, dmgMult, disabled, forwardFlat().
class_name Powers
extends RefCounted

const PURPLE := 0xa040ff
const PURPLE_HOT := 0xd890ff
const UP := Vector3(0, 1, 0)
const REACH_VR := 0.5
const REACH_DESK := 2.4
const TK_RANGE := 24.0
const TK_CONE := 0.3
const TK_COST := 5.0
const PUSH_COST := 15.0

var game
var hands := {}
var pushCd := 0.0
var beams := {"R": null, "L": null}

## Обёртка над тем, что держим: живой враг или обломок (кусок тела, труп, предмет).
static func isEnemy(o) -> bool:
	return o != null and o is Object and o.has_method("takeHit") and o.get("ch") != null

func _init(g) -> void:
	game = g
	hands = {"R": newHand(), "L": newHand()}
	pushCd = 0.0
	# луч телекинеза
	var geo := Geo.cylinder(0.012, 0.03, 1, 6, 1, true); geo.translate(0, 0.5, 0); geo.rotateX(PI / 2)
	for h in ["R", "L"]:
		var m := M3.new(geo, BasicMat.new({"color": PURPLE_HOT, "transparent": true, "opacity": 0.55, "additive": true, "depthWrite": false}))
		m.visible = false; m.frustumCulled = false; T3.add(game.scene, m); beams[h] = m

func newHand() -> Dictionary:
	return {"obj": null, "tk": false, "dist": 3.0, "pos": Vector3.ZERO, "prev": null, "vel": Vector3.ZERO, "hist": [], "pull": false}

func reset() -> void:
	for h in ["R", "L"]:
		var H: Dictionary = hands[h]
		if H.obj: drop(H.obj)
		hands[h] = newHand(); beams[h].visible = false

func holding(h: String) -> bool: return hands[h].obj != null

static func _camDir(cam: Node3D) -> Vector3:
	return -T3.world_xf(cam).basis.z.normalized()

## точка «ладони» для захвата
func anchor(h: String) -> Vector3:
	var g = game; var P = g.player
	if g.vr: return T3.world_xf(P.H[h].hold) * Vector3(-0.06 if h == "R" else 0.06, -0.04, -0.02)
	# мышь: держим перед камерой, справа или слева и чуть ниже
	var cam: Node3D = g.camera
	var v := T3.world_pos(cam)
	var f := _camDir(cam)
	var r := f.cross(UP).normalized()
	var H: Dictionary = hands[h]
	var d: float = H.dist if H.obj and H.tk else 1.7
	return v + f * d + r * (0.45 if h == "R" else -0.45) + Vector3(0, -0.35, 0)

func candidates() -> Array:
	var g = game; var out := []
	for e in g.enemies:
		if not e.dead and not e.held: out.append(e)
	if g.gore:
		for d in g.gore.list:
			if not d.held and d.life > 1.2: out.append(d)
	return out

func centerOf(o) -> Vector3: return o.center()

# ===== Захват =====
## opts.probe: если рядом с ладонью есть что схватить — схватить ('grab'), иначе вернуть лучшую цель
## телекинеза {o, ang} без захвата. opts.take: взять эту цель телекинезом.
func grab(h: String, opts := {}):
	var g = game; var P = g.player; var H: Dictionary = hands[h]
	if H.obj or P.disabled or not g.running or P.H[h].slot: return null
	if opts.get("take"): return tkTake(h, opts.take)
	var a := anchor(h)
	var reach := REACH_VR if g.vr else REACH_DESK
	var best = null; var bd := reach
	for o in candidates():
		var rr = o.get("radius")
		var d: float = o.center().distance_to(a) - (0.2 if isEnemy(o) else (float(rr) if rr else 0.1) * 0.5)
		if d < bd: bd = d; best = o
	if best != null: take(h, best, false); return "grab"
	var tb = tkTarget(h)
	if opts.get("probe"): return tb
	if tb: return tkTake(h, tb.o)
	heroCheck(h)
	return null

## лучшая цель телекинеза вдоль луча руки: враги, существа, тела, части тел, предметы и обломки
func tkTarget(h: String):
	var P = game.player
	var am = P.aim(h)
	var origin: Vector3 = am.origin; var dir: Vector3 = am.dir
	var tbest = null; var ts := TK_CONE
	for o in candidates():
		var c: Vector3 = o.center()
		var v := c - origin
		var dist := v.length()
		if dist > TK_RANGE or dist < 0.3: continue
		var ang := v.normalized().angle_to(dir) - minf(0.08, 0.5 / dist)
		if ang < ts: ts = ang; tbest = o
	return {"o": tbest, "ang": ts} if tbest != null else null

func tkTake(h: String, o):
	var g = game; var P = g.player; var H: Dictionary = hands[h]
	if P.mana < 6: g.hud.toast("Мало маны для телекинеза"); return null
	var origin: Vector3 = P.aim(h).origin
	take(h, o, true)
	H.dist = clampf(o.center().distance_to(origin), 1.6, 12)
	H.pull = g.vr # в VR цель сама летит к руке
	g.sfx.magic()
	return "tk"

func heroCheck(h: String) -> void:
	var g = game; var hero = g.hero
	if not hero or hero.dead: return
	var am = g.player.aim(h)
	if (hero.center() - am.origin).normalized().angle_to(am.dir) < 0.3:
		g.fx.text(hero.headPos() + Vector3(0, 0.4, 0), "Свет Героя отталкивает твою хватку!", {"color": "#ffe080", "size": 0.2, "life": 1})

func take(h: String, o, tk: bool) -> void:
	var g = game; var H: Dictionary = hands[h]
	H.obj = o; H.tk = tk; H.prev = null; H.hist.clear(); H.vel = Vector3.ZERO
	if isEnemy(o):
		o.held = true; o.thrown = false; o.vel = Vector3.ZERO; o.attacking = -1
		if randf() < 0.6: g.fx.text(o.headPos(), ["Отпусти!", "А-а-а!", "Мама!", "Нет-нет-нет!"][randi() % 4], {"bubble": true, "size": 0.24, "life": 1, "follow": o.root, "off": 1.1})
	else: o.setHeld(true)
	g.haptic(h, 0.7, 60)
	g.sfx.thud(0.3)
	if not tk and g.gore and isEnemy(o): g.gore.spray(o.center(), UP, 4, 1, 1, 0.03)

## отпустить = бросить с текущей скоростью руки
func release(h: String) -> void:
	var g = game; var H: Dictionary = hands[h]; var o = H.obj
	if not o: return
	H.obj = null; beams[h].visible = false
	var v: Vector3 = H.vel
	if g.vr: v *= 3.0 if H.tk else 1.5
	else: # мышь: бросок вперёд туда, куда смотрит камера
		var f := _camDir(g.camera)
		v = f * (17.0 if H.tk else 14.0) + Vector3(0, 2.5, 0)
	if v.length() > 30: v = v.normalized() * 30
	drop(o, v)
	if v.length() > 5: g.sfx.whoosh(); g.haptic(h, 0.5, 40)

## откинуть цель телекинеза вдоль луча руки
func fling(h: String, dir: Vector3, speed := 20.0) -> void:
	var g = game; var H: Dictionary = hands[h]; var o = H.obj
	if not o: return
	H.obj = null; beams[h].visible = false
	var v := dir * speed + Vector3(0, 2.5, 0)
	drop(o, v)
	if isEnemy(o) and not o.dead: g.hitEnemy(o, 6 * g.player.dmgMult, dir, 0, {"src": "push", "quiet": true})
	g.fx.particles.burst(o.center(), 16, PURPLE_HOT, 4, 0.12, 0.4, {"star": true})
	g.fx.text(o.center() + Vector3(0, 0.6, 0), "Отброшен!", {"color": "#e0b0ff", "size": 0.18, "life": 0.6})
	g.sfx.force(); g.haptic(h, 1, 90)

func drop(o, v := Vector3.ZERO) -> void:
	if isEnemy(o):
		o.held = false
		if not o.dead:
			o.vel = v; o.thrown = v.length() > 4; o.thrownSet = {}; o.stun = maxf(float(o.stun) if o.stun != null else 0.0, 1.3)
	else: o.release(v)

# ===== Толчок =====
func push(h := "L") -> void:
	var g = game; var P = g.player
	if P.disabled or not g.running or pushCd > 0: return
	if P.mana < PUSH_COST: g.hud.toast("Мало маны"); return
	P.mana -= PUSH_COST; pushCd = 1.1
	var am = P.aim(h)
	var origin: Vector3 = am.origin; var dir: Vector3 = am.dir
	var flat := Vector3(dir.x, clampf(dir.y, -0.2, 0.3), dir.z).normalized()
	var n := 0
	for e in g.targets():
		if e.dead or Magic._b(e, "held"): continue
		var c: Vector3 = e.center(); var d := c - origin; var dist := d.length()
		if dist > 7.5 or d.normalized().angle_to(dir) > 0.8: continue
		var k := 1 - dist / 8
		if Magic._b(e, "isHero"):
			g.fx.text(e.headPos() + Vector3(0, 0.4, 0), "Не сдвинуть!", {"color": "#ffe080", "size": 0.22, "life": 0.8}); continue
		g.hitEnemy(e, 8 * P.dmgMult, flat, 0, {"src": "push", "stun": 1.2, "lift": 0, "quiet": true})
		if not e.dead:
			e.vel = e.vel + flat * (9 + 6 * k) + Vector3(0, 3 + 2 * k, 0); e.thrown = true; e.thrownSet = {}
		n += 1
	if g.gore:
		for d in g.gore.list:
			if d.held: continue
			var c: Vector3 = d.center(); var dd := c - origin; var dist := dd.length()
			if dist > 7.5 or dd.normalized().angle_to(dir) > 0.8: continue
			d.vel = d.vel + flat * ((10 + 6 * (1 - dist / 8)) / sqrt(d.mass)) + Vector3(0, 3, 0); d.thrown = true; d.hitSet.clear()
			d.ang = Vector3((randf() - 0.5) * 10, (randf() - 0.5) * 10, (randf() - 0.5) * 10)
	for p in g.projectiles.list:
		if p.hostile and p.mesh.position.distance_to(origin) < 7 and (p.mesh.position - origin).normalized().angle_to(dir) < 0.9: g.projectiles.reflect(p, "Отброшено!")
	# эффект: фиолетовая волна
	for i in 70:
		var v := (Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 1.1 + dir).normalized() * (8 + randf() * 6)
		g.fx.particles.spawn(origin + dir * 0.3, v, PURPLE if randf() < 0.5 else PURPLE_HOT, 0.12 + randf() * 0.1, 0.45, {"star": randf() < 0.3, "drag": 2.5})
	g.fx.ring(origin + dir * 1.2, PURPLE, 2.2, 0.35)
	g.sfx.force(); g.shake(0.1); g.haptic(h, 1, 120)
	g.fx.text(g.bossHead + P.forwardFlat() * 1.6 + Vector3(0, -0.3, 0), "Толчок!" if n else "Толчок", {"color": "#e0b0ff", "size": 0.18, "life": 0.5})

# ===== Кадр =====
func update(dt: float, rdt: float) -> void:
	var g = game; var P = g.player
	pushCd -= dt
	for h in ["R", "L"]:
		var H: Dictionary = hands[h]
		# скорость руки (по последним кадрам)
		var a := anchor(h)
		if H.prev != null and rdt > 0:
			var v: Vector3 = (a - H.prev) / rdt
			H.hist.append(v)
			if H.hist.size() > 4: H.hist.pop_front()
			# берём самый быстрый из последних кадров — бросок не «глохнет» в момент отпускания
			var best: Vector3 = H.hist[0]
			for x in H.hist:
				if (x as Vector3).length_squared() > best.length_squared(): best = x
			H.vel = best
		H.prev = a
		var o = H.obj
		if not o: beams[h].visible = false; continue
		# враг умер в руке — продолжаем держать его тело
		if isEnemy(o) and o.dead:
			o.held = false
			if o.get("corpse"):
				o = o.corpse; H.obj = o; o.setHeld(true)
			else: H.obj = null; continue
		if not isEnemy(o) and o.life <= 1.2 and o.life != INF:
			o.setHeld(false); H.obj = null; continue
		var target: Vector3
		if H.tk:
			var am = P.aim(h)
			var origin: Vector3 = am.origin; var dir: Vector3 = am.dir
			if g.vr:
				# цель сама подлетает к руке; рывок к себе — быстрее, рывок от себя — откинуть
				var along: float = H.vel.dot(dir)
				if H.pull: H.dist = maxf(1.5, H.dist - dt * maxf(4, H.dist * 2.2))
				if along < -1.8: H.dist = maxf(1.4, H.dist + along * dt * 2.2)
				if along > 4.5 and H.dist > 1: fling(h, dir, minf(30, 12 + along * 2)); continue
			else: H.dist += (2 - H.dist) * minf(1, dt * 2.5)
			target = origin + dir * H.dist
			target.y = maxf(0.35, target.y)
			P.mana -= TK_COST * dt
			if P.mana <= 0: P.mana = 0; release(h); g.hud.toast("Мана кончилась"); continue
			var cur: Vector3 = o.center()
			target = cur.lerp(target, minf(1, dt * 10))
			# луч от руки к цели
			var from := T3.world_pos(P.H[h].hold)
			var bm: M3 = beams[h]; bm.visible = true; bm.position = from
			T3.look_at(bm, target); bm.scale = Vector3(1, 1, maxf(1e-4, from.distance_to(target)))
			bm.material.opacity = 0.35 + sin(g.time * 30) * 0.15
			if randf() < 0.5: g.fx.particles.spawn(target, Vector3(randf() - 0.5, randf(), randf() - 0.5), PURPLE_HOT, 0.12, 0.4, {"star": true})
		else: target = a
		if isEnemy(o):
			var rp := target + Vector3(0, -0.62, 0); rp.y = maxf(-0.3, rp.y)
			o.root.position = rp; o.vel = Vector3.ZERO
		else: o.holdAt(target)

static func _segPointDist(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(1e-6, ab.length_squared()), 0, 1)
	return (a + ab * t).distance_to(p)
