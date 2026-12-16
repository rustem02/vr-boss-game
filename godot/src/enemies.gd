## Порт enemies.js: авантюристы, Герой пророчества и снаряды.
## Enemies.Enemy.new(game, type, pos, hpMul), Enemies.Projectiles.new(game), Enemies.Hero.new(game, pos),
## Enemies.pick(arr), Enemies.distToBossCapsule(pos, g).
## Отличия от JS:
##  - center(v)/headPos(v) возвращают НОВЫЙ Vector3 (аргумент игнорируется, оставлен для совместимости).
##  - Set/Map → Dictionary: severed {ключ: true}, hitCd {ключ: секунды}, thrownSet {враг: true}.
##    (severed.has(k) работает как в JS; добавление — severed[k] = true; hitCd[k] = v вместо set).
##  - Снаряд в Projectiles.list — Dictionary {kind, mesh, vel, dmg, owner, hostile, life, target, prevPos}.
##  - ch.mat.emissive = Color(...) вместо setRGB.
class_name Enemies
extends RefCounted

const BARKS := {
	"warrior": ["За славу!", "Он всего один!", "Вперёд, отряд!", "Мой меч — твоя погибель!"],
	"archer": ["Цель на виду!", "Не промахнусь!", "Прикрываю!"],
	"mage": ["Огненный шар!", "Чувствую тёмную ману...", "Пламя, услышь меня!"],
	"priest": ["Свет, защити нас!", "Я вылечу вас!", "Держитесь, все!"],
	"undead": ["Кх-х-х...", "*стук костей*", "Хозяин зовёт...", "Ш-ш-ш!"],
}
const DEATH := ["Невозможно...!", "Мамочка...", "Я же только вступил в гильдию...", "Слишком силён...", "Отступаем!", "Кья-а-а!", "Ещё бы чуть-чуть..."]
const HERO_LINES := {
	"parry": ["Слишком медленно!", "Я вижу твой удар!", "Не сегодня!", "Хах!"],
	"hit": ["Кх...!", "Ещё не всё!", "Ты силён..."],
	"attack": ["Получай!", "Сияющий разрез!", "Хаа!"],
}

static func pick(a: Array):
	return a[randi() % a.size()]

## opts.get(k) ?? def
static func _nz(d, k: String, def):
	if d == null: return def
	var v = d.get(k)
	return v if v != null else def

## Убрать корень со сцены (scene.remove). Узел освобождается позже, если его так никто и не вернул в дерево.
static func _drop(n: Node) -> void:
	if n == null or not is_instance_valid(n): return
	T3.detach(n)
	var ml := Engine.get_main_loop() as SceneTree
	if ml: ml.create_timer(8.0).timeout.connect(func():
		if is_instance_valid(n) and not n.is_inside_tree() and n.get_parent() == null: n.queue_free())

static func _has(o, m: String) -> bool:
	return o != null and o is Object and (o as Object).has_method(m)

static func distToBossCapsule(pos: Vector3, g) -> float:
	var a: Vector3 = g.bossPos
	var top: float = g.bossHead.y
	var y := maxf(0.3, minf(top, pos.y))
	return Vector3(pos.x - a.x, pos.y - y, pos.z - a.z).length()

# ======================================================================
class Enemy extends RefCounted:
	var game
	var type: String
	var def: Dictionary
	var cls: String
	var ch
	var beast := false
	var undead := false
	var root: Node3D
	var scale := 0.66
	var hp := 0.0
	var maxHp := 0.0
	var vel := Vector3.ZERO
	var anim := {}
	var atkT := 0.0
	var attacking := -1.0
	var stun := 0.0
	var dead := false
	var deadT := 0.0
	var gone := false
	var flash := 0.0
	var radius := 0.24
	var height := 0.9
	var range := 0.95
	var strafe := 1.0
	var hitCd := {}
	var spin := Vector3.ZERO
	# расчленение, захват и бросок
	var severed := {}
	var held := false
	var thrown := false
	var bleed := 0.0
	var crippled := false
	var disarmed := false
	var dripT := 0.0
	var thrownSet = null
	var corpse = null
	var escaped := false
	var isHero := false
	var userData := {}

	var airborne: bool:
		get: return root.position.y > 0.01 or vel.y > 0.01

	## opts: {race, model, variant} — внешность (для посетителей приёма и изменников)
	func _init(g, t: String, pos: Vector3, hpMul := 1.0, opts := {}) -> void:
		var D: Dictionary = Characters.TYPES
		if D[t].get("creature") != null and not Creatures.hasCreature(D[t].creature): t = "skeleton"
		game = g; type = t; def = D[t]; cls = def.get("cls", t)
		ch = Creatures.buildCreature(def.creature, def.len, def.get("fly", 0.0)) if def.get("creature") != null else Characters.buildCharacter(t, opts.get("variant"), opts)
		beast = def.get("creature") != null; undead = def.get("undead", false)
		root = ch.root
		scale = 0.66
		# авантюристы из VRoid — в человеческий рост (у каждого свой), остальные — как раньше
		var rh = ch.get("realH")
		if rh != null and float(rh) > 0.0: scale = float(rh) / (ch.top if ch.top else 1.3)
		root.scale = Vector3.ONE * scale
		root.position = pos
		T3.add(g.scene, root)
		hp = def.hp * hpMul; maxHp = hp
		vel = Vector3.ZERO
		anim = {"walkPhase": randf() * 6, "walkAmp": 0.0, "attack": 0.0, "hurt": 0.0, "t": randf() * 10, "style": "melee" if cls == "warrior" else ("bow" if cls == "archer" else "cast")}
		atkT = 1 + randf() * 1.5
		attacking = -1
		stun = 0; dead = false; deadT = 0; gone = false
		flash = 0
		var big := scale / 0.66
		radius = maxf(0.24, def.len * 0.2) if beast else 0.24 * (1.0 + (big - 1.0) * 0.3); height = 0.9 * big
		range = {"warrior": 1.05 if beast else 0.95, "archer": 6.5, "mage": 6.0, "priest": 7.5}[cls]
		strafe = -1.0 if randf() < 0.5 else 1.0
		hitCd = {}
		spin = Vector3.ZERO
		severed = {}; held = false; thrown = false; bleed = 0; crippled = false; disarmed = false; dripT = 0
		if beast:
			if Enemies._has(g.sfx, "creature"): g.sfx.creature(def.creature)
		elif randf() < 0.35 and not opts.get("quiet", false):
			g.fx.text(headPos(), Enemies.pick(Enemies.BARKS.undead if undead else Enemies.BARKS[cls]), {"bubble": true, "size": 0.28, "life": 1.6, "follow": root, "off": 1.2})

	func headPos(_v = null) -> Vector3:
		var p := root.position
		var t: float = ch.top if ch.top else 1.1
		return Vector3(p.x, p.y + t * 0.85 * scale, p.z)

	func center(_v = null) -> Vector3:
		var p := root.position
		var c = ch
		var h: float = (c.fly + 0.15) if c.fly else (c.top if c.top else 1.3) * 0.5
		return Vector3(p.x, p.y + h * scale, p.z)

	func takeHit(dmg: float, dir: Vector3, force := 3.0, opts = {}) -> bool:
		if dead: return false
		hp -= dmg
		flash = 1
		anim.hurt = 1.0
		stun = maxf(stun, Enemies._nz(opts, "stun", 0.35))
		var d := Vector3(dir.x, 0, dir.z).normalized()
		vel += d * force
		vel.y += Enemies._nz(opts, "lift", force * 0.35)
		if attacking >= 0 and dmg > 5:
			attacking = -1; anim.attack = 0.0
		if hp <= 0: die(dir, force)
		return dead

	func die(dir: Vector3, force: float) -> void:
		var g = game
		dead = true; deadT = 0
		vel.y = maxf(vel.y, 2.5 + force * 0.3)
		spin = Vector3((randf() - 0.5) * 12, (randf() - 0.5) * 12, (randf() - 0.5) * 12)
		if beast and g.gore and force > 4.5:
			g.gore.creatureGibs(self, dir, force); held = false; g.onKill(self); gone = true; deadT = 2
			Enemies._drop(root)
			return
		if Enemies._has(g.sfx, "death"): g.sfx.death(self)
		if not beast and not undead and randf() < 0.45 and not severed.has("head"):
			g.fx.text(headPos(), Enemies.pick(Enemies.DEATH), {"bubble": true, "size": 0.26, "life": 1.3, "rise": 0.4})
		held = false
		ch.setFace("dead")
		g.onKill(self)
		if g.gore: g.gore.adoptCorpse(self)

	# отрубленная конечность у живого врага
	func onSever(key: String) -> void:
		var g = game
		bleed += 2.5 if (key == "shinL" or key == "shinR" or key == "foreL" or key == "foreR") else 4.0
		if key == "head" or key == "torso":
			if not dead:
				hp = 0; die(Vector3.ZERO, 2)
			return
		if key == "armR" or key == "foreR":
			disarmed = true; attacking = -1; anim.attack = 0.0
			g.fx.text(headPos(), Enemies.pick(["Моя рука-а-а!", "Где мой меч?!", "Не-е-ет!"]), {"bubble": true, "size": 0.26, "life": 1.2, "follow": root, "off": 1.2})
		if key.begins_with("leg") or key.begins_with("shin"):
			crippled = true
			if randf() < 0.6: g.fx.text(headPos(), Enemies.pick(["Мои ноги!", "Помогите!", "Пощади!"]), {"bubble": true, "size": 0.26, "life": 1.2, "follow": root, "off": 0.9})
		stun = maxf(stun, 0.8)

	func physics(dt: float) -> void:
		root.position += vel * dt
		if root.position.y > 0 or vel.y > 0: vel.y -= 14 * dt
		if thrown and not dead: thrownHits()
		if root.position.y <= 0:
			root.position.y = 0
			var impact := -vel.y
			if thrown:
				thrown = false
				var sp := maxf(impact, Vector2(vel.x, vel.z).length() * 0.6)
				if sp > 5 and not dead:
					var g = game
					if g.gore: g.gore.splat(center(), minf(1.3, sp / 9))
					g.sfx.thud(minf(1, sp / 12))
					g.hitEnemy(self, (sp - 3) * 4 * g.player.dmgMult, vel, 1, {"src": "throw", "stun": 1.2, "lift": 1.5, "quiet": false})
			if vel.y < 0: vel.y = 0
			var f := maxf(0, 1 - 8 * dt)
			vel.x *= f; vel.z *= f
		# стены зала, колонны, помост
		var kr: Array = Arena.keepInN(Vector3(root.position.x, 0, root.position.z), 0.3 if thrown else 0.4)
		root.position.x = kr[0].x; root.position.z = kr[0].z
		if thrown and kr[1] != null: # удар о стену
			var sp := Vector2(vel.x, vel.z).length()
			if sp > 5 and not dead:
				var g = game
				if g.gore: g.gore.splat(center(), 0.8)
				g.sfx.thud(1)
				g.hitEnemy(self, sp * 3 * g.player.dmgMult, -vel, 1, {"src": "throw", "stun": 1.2})
			vel.x *= -0.3; vel.z *= -0.3

	# летящий брошенный враг сбивает других
	func thrownHits() -> void:
		var g = game
		var sp := vel.length()
		if sp < 4: return
		var c := center()
		if thrownSet == null: thrownSet = {}
		for o in g.targets():
			if o == self or o.dead or o.held or thrownSet.has(o): continue
			if o.center().distance_to(c) < 0.6:
				thrownSet[o] = true
				g.hitEnemy(o, sp * 2.5 * g.player.dmgMult, vel, minf(8, sp * 0.6), {"src": "throw", "lift": 3, "stun": 1.4})
				g.hitEnemy(self, sp * 1.5 * g.player.dmgMult, -vel, 1, {"src": "throw", "quiet": true})
				g.fx.text(Vector3(c.x, c.y + 0.5, c.z), "Страйк!", {"color": "#ffb0ff", "size": 0.24, "life": 0.7})
				g.sfx.thud(1)
				if dead: return

	func update(dt: float) -> void:
		var g = game
		var a: Dictionary = anim
		a.t += dt
		ch.tick(dt, a, dead)
		a.hurt = maxf(0, a.hurt - dt * 3)
		flash = maxf(0, flash - dt * 6)
		ch.mat.emissive = Color(flash * 0.9, flash * 0.9, flash * 0.9)
		for k in hitCd.keys():
			var v: float = hitCd[k]
			if v - dt <= 0: hitCd.erase(k)
			else: hitCd[k] = v - dt
		if dead:
			deadT += dt
			if corpse == null:
				physics(dt); ch.body.rotation.x += spin.x * dt; ch.body.rotation.z += spin.z * dt
			if deadT > 0.9 and not gone:
				gone = true
				var c: Vector3 = corpse.center() if corpse != null else center()
				g.fx.particles.burst(c, 22, 0xb060ff, 2.5, 0.16, 0.7, {"star": true, "up": 1})
				g.sfx.pop()
				if not escaped: g.spawnSoul(c)
				if corpse == null: Enemies._drop(root) # тело остаётся на арене (его можно резать и бросать)
			return
		# кровотечение из культей
		if bleed > 0:
			hp -= bleed * dt
			dripT -= dt
			if dripT <= 0 and g.gore:
				dripT = 0.12; g.gore.spray(center(), Vector3(0, -1, 0), 2, 1, 0.5, 0.04)
			if hp <= 0:
				die(Vector3.ZERO, 1); return
		# враг в руке Повелителя: дёргается, ничего не может
		if held:
			ch.setFace("scared")
			a.hurt = 0.6 + sin(a.t * 20) * 0.3; stun = 1; attacking = -1; a.attack = 0.0
			a.walkPhase += dt * 25; a.walkAmp = 1.0
			Characters.animate(ch, a)
			ch.body.rotation.z = sin(a.t * 9) * 0.3
			return
		if userData.has("envoy"):
			envoyUpdate(dt); return
		var boss: Vector3 = g.bossPos
		var p := root.position
		var to := Vector3(boss.x - p.x, 0, boss.z - p.z)
		var dist := to.length()
		to = to.normalized()
		root.rotation.y = atan2(to.x, to.z)
		stun -= dt
		ch.setFace("scared" if (held or disarmed or crippled or stun > 0.5 or bleed > 0) else "normal")
		var moving := 0.0
		ch.body.rotation.z = 0
		if disarmed: root.rotation.y += PI # отворачивается и бежит
		if stun <= 0 and not airborne and g.allowEnemies:
			var want := 99.0 if disarmed else range
			var move := Vector3.ZERO
			if disarmed:
				move = Vector3(-p.x * 0.2, 0, Arena.GATE_Z - p.z).normalized()
				if p.z < Arena.GATE_Z + 0.8 and absf(p.x) < 2.5: # сбежал через ворота
					dead = true; gone = true; escaped = true; deadT = 2
					g.fx.text(headPos(), "Сбежал!", {"color": "#ffd0d0", "size": 0.25, "life": 1})
					Enemies._drop(root)
					return
			elif dist > want + 0.25: move = to
			elif dist < want - 0.6 and cls != "warrior": move = -to
			elif cls != "warrior": move = Vector3(-to.z * strafe * 0.5, 0, to.x * strafe * 0.5)
			# расталкивание
			for o in g.enemies:
				if o == self or o.dead: continue
				var op: Vector3 = o.root.position
				var dx := p.x - op.x; var dz := p.z - op.z; var d2 := dx * dx + dz * dz
				if d2 < 0.36 and d2 > 1e-4:
					var d := sqrt(d2); move.x += dx / d * (0.6 - d) * 3; move.z += dz / d * (0.6 - d) * 3
			if attacking >= 0: move *= 0.15
			var sp: float = def.speed * g.difficulty * (0.3 if crippled else 1.0) * (0.9 if disarmed else 1.0)
			if move.length_squared() > 0.01:
				p += move * sp * dt; moving = minf(1, move.length())
			var ky := p.y; p.y = 0.0
			p = Arena.keepIn(p, 0.4); p.y = ky
			root.position = p
			# атака
			atkT -= dt
			if attacking < 0 and atkT <= 0 and dist < want + 0.7 and not disarmed:
				attacking = 0
				a.attack = 0.001
			if attacking >= 0:
				var dur: float = {"warrior": 0.6 if beast else 0.75, "archer": 0.9, "mage": 1.1, "priest": 1.0}[cls]
				var prev := attacking
				attacking += dt / dur
				a.attack = minf(1, attacking)
				var fireAt := 0.6 if cls == "warrior" else 0.7
				if prev < fireAt and attacking >= fireAt: fire(dist)
				if attacking >= 1:
					attacking = -1; a.attack = 0.0
					atkT = {"warrior": 1.4, "archer": 2.6, "mage": 3.6, "priest": 4.2}[cls] * (0.8 + randf() * 0.4) / g.difficulty
		physics(dt)
		a.walkPhase += dt * 11 * moving; a.walkAmp += (moving - a.walkAmp) * minf(1, dt * 8)
		Characters.animate(ch, a)
		if crippled: # ползёт
			ch.body.position.y = -0.3; ch.body.rotation.x = 1.1
		else: ch.body.rotation.x = 0

	## посетитель приёма: идёт к цели (userData.goal), стоит лицом к Владыке, уходит к воротам.
	## userData.duel — изображает удары (драка орков); userData.leave — уходит; при уходе через ворота исчезает без души.
	func envoyUpdate(dt: float) -> void:
		var g = game
		var a: Dictionary = anim
		var U: Dictionary = userData
		var p := root.position
		var goal: Vector3 = Vector3(0, 0, Arena.GATE_Z - 0.5) if U.get("leave", false) else U.get("goal", p)
		var to := Vector3(goal.x - p.x, 0, goal.z - p.z)
		var d := to.length()
		var moving := 0.0
		stun -= dt
		if stun <= 0 and not airborne:
			if d > 0.3: U["arrived"] = false
			if d > 0.15:
				var dir := to / d
				p += dir * def.speed * (1.3 if U.get("leave", false) else 0.9) * minf(1.0, d) * dt
				root.position = p
				root.rotation.y = atan2(dir.x, dir.z)
				moving = minf(1.0, d)
			else:
				var face = U.get("face")
				var f: Vector3 = (face if face is Vector3 else g.bossPos) - p
				root.rotation.y = lerp_angle(root.rotation.y, atan2(f.x, f.z), minf(1.0, dt * 4))
				if U.has("goal"): U["arrived"] = true
		if U.get("leave", false) and p.z < Arena.GATE_Z + 0.2 and absf(p.x) < 3.0:
			dead = true; gone = true; escaped = true; deadT = 2
			Enemies._drop(root)
			return
		ch.setFace("scared" if (stun > 0.3 or U.get("scared", false)) else "normal")
		if U.get("duel", false):
			a.style = "melee"
			a.attack = fmod(a.t * 1.6, 1.0)
		elif a.attack > 0 and attacking < 0: a.attack = 0.0
		physics(dt)
		a.walkPhase += dt * 11 * moving; a.walkAmp += (moving - a.walkAmp) * minf(1, dt * 8)
		a.cheer = U.get("cheer", false)
		Characters.animate(ch, a)
		ch.body.rotation.x = 0.35 if U.get("bow", false) and moving < 0.1 else 0.0

	func fire(dist: float) -> void:
		var g = game
		if cls == "warrior":
			if beast and dist < 1.6:
				if Enemies._has(g.sfx, "creature"): g.sfx.creature(def.creature, true)
				g.damageBoss(5 if (def.creature == "rat" or def.creature == "wasp") else 8, self)
				g.fx.impact(center() + Vector3(0, 0.2, 0), "red", 0.4)
				return
			if dist < 1.35:
				g.sfx.hit(false); g.damageBoss(9, self); g.fx.impact(center() + Vector3(0, 0.3, 0), "red", 0.5)
			else: g.sfx.swing(false)
		elif cls == "archer":
			g.projectiles.spawn("arrow", center() + Vector3(0, 0.2, 0), g.bossHead, 15, 7, self)
			g.sfx.arrow()
		elif cls == "mage":
			g.projectiles.spawn("fireball", headPos() + Vector3(0, 0.35, 0), g.bossHead, 7, 14, self)
			g.sfx.magic()
		elif cls == "priest":
			var best = null
			for o in g.enemies:
				if not o.dead and o != self and o.hp < o.maxHp and (best == null or o.hp / o.maxHp < best.hp / best.maxHp): best = o
			if best != null:
				best.hp = minf(best.maxHp, best.hp + 25)
				var a := headPos(); var b: Vector3 = best.center()
				for i in 16: g.fx.particles.spawn(a.lerp(b, i / 16.0), Vector3(0, 1, 0), 0x80ffb0, 0.18, 0.6, {"star": true})
				g.fx.particles.burst(b, 14, 0x80ffb0, 1.5, 0.15, 0.8, {"star": true, "up": 1})
				g.fx.text(Vector3(b.x, b.y + 0.5, b.z), "+25", {"color": "#80ffa0", "stroke": "#003010", "size": 0.25})
			else:
				# благословение: замедляет ману босса
				g.fx.particles.burst(headPos(), 10, 0xfff0a0, 1, 0.15, 0.6, {"star": true})

	func dispose() -> void:
		Enemies._drop(root)

# ============ Снаряды ============
class Projectiles extends RefCounted:
	var game
	var list := []
	var arrowGeo: Geo
	var arrowMat: BasicMat
	var fireGeo: Geo
	var fireMat: BasicMat
	var waveGeo: Geo
	var waveMat: BasicMat

	func _init(g) -> void:
		game = g; list = []
		arrowGeo = Geo.cylinder(0.012, 0.012, 0.5, 5); arrowGeo.rotateX(PI / 2)
		arrowMat = BasicMat.new({"color": 0xf0e0c0})
		fireGeo = Geo.sphere(0.14, 10, 8)
		fireMat = BasicMat.new({"color": 0xffa030})
		waveGeo = Geo.torus(0.6, 0.06, 6, 20, PI)
		waveMat = BasicMat.new({"color": 0xffe070, "transparent": true, "opacity": 0.9, "additive": true})

	func spawn(kind: String, from: Vector3, target: Vector3, speed: float, dmg: float, owner) -> void:
		var mesh: M3
		if kind == "arrow": mesh = M3.new(arrowGeo, arrowMat)
		elif kind == "fireball": mesh = M3.new(fireGeo, fireMat)
		else: mesh = M3.new(waveGeo, waveMat)
		mesh.position = from
		var dir := target - from
		var d := dir.length()
		var v := dir.normalized() * speed
		if kind == "arrow": v.y += minf(1.5, d * 0.1)
		T3.add(game.scene, mesh)
		list.append({"kind": kind, "mesh": mesh, "vel": v, "dmg": dmg, "owner": owner, "hostile": true, "life": 6.0, "target": target, "prevPos": from})

	func reflect(p: Dictionary, msg := "Отражено!") -> void:
		p.hostile = false
		var o = p.owner
		var mp: Vector3 = p.mesh.position
		if o != null and is_instance_valid(o) and not o.dead and o.has_method("center"):
			p.vel = (o.center() - mp).normalized() * (p.vel.length() * 1.3)
		else: p.vel = -p.vel
		game.fx.impact(mp, "purple", 0.6)
		game.fx.text(mp, msg, {"color": "#e0b0ff", "size": 0.25, "life": 0.7})
		game.sfx.clang()

	func update(dt: float) -> void:
		var g = game
		for i in range(list.size() - 1, -1, -1):
			if i >= list.size(): continue
			var p: Dictionary = list[i]
			var m: M3 = p.mesh
			p.life -= dt
			if p.kind == "arrow": p.vel.y -= 3 * dt
			if p.kind == "fireball" and p.hostile:
				var want: Vector3 = (g.bossHead - m.position).normalized() * 7
				p.vel = p.vel.lerp(want, minf(1, dt * 0.8))
			var prevPos := m.position
			p.prevPos = prevPos
			m.position += p.vel * dt
			T3.look_at(m, m.position + p.vel)
			if p.kind == "fireball": g.fx.particles.spawn(m.position, Vector3(0, 0.5, 0), 0xff6020 if randf() < 0.5 else 0xffd040, 0.25, 0.35)
			if p.kind == "wave": g.fx.particles.spawn(m.position, Vector3.ZERO, 0xffe080, 0.3, 0.4, {"star": true})
			var pos := m.position
			var remove: bool = p.life <= 0 or pos.y < -0.1
			if not remove and p.hostile:
				# щит на руке: ловит снаряд, который пересёк его диск (свет Героя проходит насквозь)
				if p.kind != "wave" and g.player.shieldHit(prevPos, pos):
					reflect(p, "Щит!"); continue
				# парирование оружием
				if p.kind != "wave" and g.parryTest(pos):
					reflect(p, "Парирование!"); continue
				# попадание в босса
				if Enemies.distToBossCapsule(pos, g) < 0.35:
					g.damageBoss(p.dmg, p.owner, p.kind)
					g.fx.impact(pos, "red" if p.kind == "fireball" else "white", 0.6)
					if p.kind == "fireball": g.fx.particles.burst(pos, 20, 0xff8030, 3, 0.2, 0.5)
					remove = true
			elif not remove:
				for e in g.enemies:
					if e.dead: continue
					if e.center().distance_to(pos) < 0.45:
						g.hitEnemy(e, p.dmg * 2, p.vel, 3, {"src": "reflect"}); remove = true; break
			if remove:
				m.queue_free()
				list.remove_at(i)

	func clear() -> void:
		for p in list: p.mesh.queue_free()
		list.clear()

# ============ Герой пророчества ============
class Hero extends RefCounted:
	var game
	var ch
	var root: Node3D
	var scale := 0.95
	var maxHp := 900.0
	var hp := 900.0
	var vel := Vector3.ZERO
	var anim := {}
	var state := "intro"
	var stT := 0.0
	var phase := 1
	var invuln := true
	var combo := 0
	var flash := 0.0
	var radius := 0.3
	var height := 1.3
	var dead := false
	var isHero := true
	var hitCd := {}
	var lineCd := 0.0
	var aura: M3
	var fired := false
	var held := false
	var thrown := false
	var stun := 0.0
	var userData := {}
	var mortal := false        # Чемпион недели: его можно победить (Герой пророчества — нет)

	func _init(g, pos: Vector3) -> void:
		game = g
		ch = Characters.buildCharacter("hero")
		root = ch.root
		scale = 0.95
		root.scale = Vector3.ONE * scale
		root.position = pos
		T3.add(g.scene, root)
		maxHp = 900; hp = 900
		vel = Vector3.ZERO
		anim = {"walkPhase": 0.0, "walkAmp": 0.0, "attack": 0.0, "hurt": 0.0, "t": 0.0, "style": "melee"}
		state = "intro"; stT = 0
		phase = 1
		invuln = true
		combo = 0
		flash = 0
		radius = 0.3; height = 1.3
		dead = false; isHero = true
		hitCd = {}
		lineCd = 0
		# золотая аура
		aura = M3.new(Geo.sphere(0.9, 16, 12), BasicMat.new({"color": 0xffe080, "transparent": true, "opacity": 0.0, "additive": true, "depthWrite": false}))
		aura.position.y = 0.7; root.add_child(aura)

	func center(_v = null) -> Vector3:
		var p := root.position; return Vector3(p.x, p.y + 0.65, p.z)
	func headPos(_v = null) -> Vector3:
		var p := root.position; return Vector3(p.x, p.y + 1.05, p.z)
	func say(t: String, cd := 2.5) -> void:
		if lineCd > 0: return
		lineCd = cd
		game.fx.text(headPos(), t, {"bubble": true, "size": 0.3, "life": 1.5, "follow": root, "off": 1.6})

	func takeHit(dmg: float, dir: Vector3, _force = null, _opts = null) -> bool:
		var g = game
		if invuln or state == "guard" or (phase == 1 and randf() < 0.3):
			g.fx.impact(center() + Vector3(0, 0.2, 0), "gold", 0.8)
			g.sfx.clang()
			say("Бесполезно!" if phase >= 2 else Enemies.pick(Enemies.HERO_LINES.parry), 1.5)
			if state != "guard" and phase == 1 and not invuln: setState("guard")
			return false
		if mortal:
			hp -= dmg * 0.7
			flash = 1; anim.hurt = 1.0
			vel += Vector3(dir.x, 0, dir.z).normalized() * 2
			if hp <= 0:
				hp = 0; dead = true; invuln = true; setState("kneel")
				if g.has_method("championDown"): g.championDown()
				return true
			if randf() < 0.3: say(Enemies.pick(Enemies.HERO_LINES.hit))
			return false
		hp = maxf(maxHp * 0.15, hp - dmg * 0.7)
		flash = 1; anim.hurt = 1.0
		vel += Vector3(dir.x, 0, dir.z).normalized() * 2
		if randf() < 0.3: say(Enemies.pick(Enemies.HERO_LINES.hit))
		return false

	func setState(s: String) -> void:
		state = s; stT = 0

	func update(dt: float) -> void:
		var g = game
		var a: Dictionary = anim
		a.t += dt; stT += dt; lineCd -= dt
		a.hurt = maxf(0, a.hurt - dt * 3)
		flash = maxf(0, flash - dt * 6)
		ch.mat.emissive = Color(flash, flash * 0.9, flash * 0.6)
		for k in hitCd.keys():
			var v: float = hitCd[k]
			if v - dt <= 0: hitCd.erase(k)
			else: hitCd[k] = v - dt
		var target: Vector3 = g.bossPos
		var p0 := root.position
		var to := Vector3(target.x - p0.x, 0, target.z - p0.z)
		var dist := to.length(); to = to.normalized()
		root.rotation.y = atan2(to.x, to.z)
		var moving := 0.0
		a.cheer = false
		aura.material.opacity = 0.18 + sin(a.t * 8) * 0.05 if phase >= 2 else 0.0
		if randf() < (0.6 if phase >= 2 else 0.15):
			g.fx.particles.spawn(center() + Vector3((randf() - 0.5) * 0.8, (randf() - 0.5) * 1.2, (randf() - 0.5) * 0.8), Vector3(0, 1.2, 0), 0xffe070, 0.15, 0.6, {"star": true})

		match state:
			"intro", "idle", "kneel", "awaken": pass
			"approach":
				if dist > 1.5:
					root.position += to * Characters.TYPES.hero.speed * dt; moving = 1
				else: setState("combo")
				if stT > 4: setState("wave" if randf() < 0.5 else "combo")
			"combo":
				var swingDur := 0.38 if phase >= 2 else 0.5
				var k := fmod(stT, swingDur) / swingDur
				a.attack = k
				var n := floori(stT / swingDur)
				if n != combo:
					combo = n
					if dist < 1.9:
						var dmg := 34 if phase >= 2 else 13
						g.damageBoss(dmg, self, "hero")
						var bc: Vector3 = g.bossCenter
						var ip := bc.lerp(root.position, 0.4); ip.y = 1.2
						g.fx.impact(ip, "gold", 0.9)
						g.sfx.hit(true)
					else: g.sfx.swing(false)
					if n == 1: say(Enemies.pick(Enemies.HERO_LINES.attack))
				if dist > 1.6: root.position += to * 2.5 * dt
				if n >= (4 if phase >= 2 else 3):
					combo = 0; a.attack = 0.0; setState("approach" if phase >= 2 else "dashback")
			"dashback":
				if stT < 0.3:
					root.position += to * -14 * dt
					g.fx.particles.spawn(center(), Vector3.ZERO, 0xffffff, 0.4, 0.3, {"star": true})
				elif stT > 0.9: setState("wave" if randf() < 0.6 else "approach")
			"wave":
				a.attack = minf(1, stT / 0.6); a.style = "cast"
				if stT > 0.6 and not fired:
					fired = true
					g.projectiles.spawn("wave", center() + Vector3(0, 0.3, 0), g.bossCenter, 9, 18, self)
					g.sfx.holy()
					say("Небесный серп!", 3)
				if stT > 1.1:
					fired = false; a.style = "melee"; a.attack = 0.0; setState("approach")
			"guard":
				a.attack = 0.0
				if stT > 0.6: setState("combo" if randf() < 0.5 else "dashback")
			"final":
				# взлёт для финального удара
				root.position.y = minf(3.2, stT * 3)
				a.cheer = true
		if state != "final" and state != "awaken":
			root.position += vel * dt
			vel *= maxf(0, 1 - dt * 6)
			if root.position.y > 0: root.position.y = maxf(0, root.position.y - dt * 4)
		if state == "awaken":
			root.position.y = minf(0.6, root.position.y + dt * 0.5); a.cheer = true
		if state == "kneel": ch.parts.torso.rotation.x = 0.6
		# не подходить вплотную
		if dist < 1.1 and state != "final": root.position += to * -(1.1 - dist)
		var kp: Vector3 = Arena.keepIn(Vector3(root.position.x, 0, root.position.z), 0.4)
		root.position.x = kp.x; root.position.z = kp.z
		a.walkPhase += dt * 14 * moving; a.walkAmp += (moving - a.walkAmp) * minf(1, dt * 8)
		Characters.animate(ch, a)
		if state == "kneel":
			var P: Dictionary = ch.parts
			P.torso.rotation.x = 0.7; P.legL.rotation.x = -1.4
			if P.get("shinL"):
				P.shinL.rotation.x = 1.5; P.legR.rotation.x = 0.1; P.shinR.rotation.x = 1.4
			ch.body.position.y = -0.18

	func dispose() -> void:
		Enemies._drop(root)
