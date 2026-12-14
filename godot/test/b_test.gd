extends Node3D
# Логика: Runes.recognize на синтетических штрихах + прогон заклинаний/рун/телекинеза на заглушках game.
# G --headless --path . test/b_test.tscn

class StubP:
	var n := 0
	func spawn(_p, _v, _c, _s = 0.1, _l = 0.6, _o = {}): n += 1
	func burst(_p, k, _c, _sp = 3, _s = 0.12, _l = 0.6, _o = {}): n += int(k)

class StubFX:
	var scene: Node3D
	var particles := StubP.new()
	var items := []
	var texts := []
	func add(obj, life, upd = null, disp = null):
		T3.add(scene, obj); items.append({"obj": obj, "t": 0.0, "life": life, "update": upd, "dispose": disp})
	func ring(_p, _c = 0, _r = 3, _l = 0.5, _y = 0.05): pass
	func impact(_p, _k = "white", _s = 0.6): pass
	func bolt(_pts, _c = 0, _w = 0.05, _l = 0.25): pass
	func screenFlash(_c = 0, _a = 0.6, _d = 3): pass
	func text(_p, s, _o = {}): texts.append(s)
	func update(dt):
		Vfx.TIME.value += dt
		for i in range(items.size() - 1, -1, -1):
			var it = items[i]
			it.t += dt
			var k := minf(1.0, it.t / it.life)
			if it.update: it.update.call(it, k, dt)
			if it.t >= it.life:
				if it.dispose: it.dispose.call()
				it.obj.queue_free(); items.remove_at(i)

class StubSfx:
	func magic(): pass
	func boom(_b = false): pass
	func zap(): pass
	func swing(_h = false): pass
	func whoosh(): pass
	func thud(_k = 1): pass
	func force(): pass
	func slice(_b = false): pass
	func play(_n, _v = 0.6, _r = 1, _d = 0, _l = false): return null
	func loop(_n, _v = 0.4, _r = 1): return {"set": func(_v2, _r2 = null): pass, "stop": func(): pass}

class StubEnemy:
	var root := Node3D.new()
	var radius := 0.4
	var dead := false
	var hp := 100.0
	var vel := Vector3.ZERO
	var stun = 0.0
	var thrown := false
	var thrownSet = {}
	var held := false
	var attacking := 0
	var ch := {}
	var isHero := false
	var corpse = null
	func center(_v = null) -> Vector3: return root.position + Vector3(0, 1, 0)
	func headPos(_v = null) -> Vector3: return root.position + Vector3(0, 1.6, 0)
	func takeHit(): pass

class StubPlayer:
	var dmgMult := 1.0
	var mana := 100.0
	var disabled := false
	var H := {}
	func aim(_h = "R"): return {"origin": Vector3(0, 1.5, 0), "dir": Vector3(0, 0, -1)}
	func forwardFlat(): return Vector3(0, 0, -1)
	func hideWeapon(_h, _t): pass
	func handPos(_h = "R", _v = null): return Vector3(0.3, 1.2, 0)

class StubHud:
	var last := ""
	func toast(s): last = s

class StubGame:
	var scene: Node3D
	var fx: StubFX
	var sfx := StubSfx.new()
	var player := StubPlayer.new()
	var shots
	var destruct = null
	var gore = null
	var projectiles := {"list": []}
	var enemies := []
	var hero = null
	var hud := StubHud.new()
	var camera: Camera3D
	var vr := false
	var running := true
	var time := 0.0
	var bossCenter := Vector3(0, 1.2, 0)
	var bossHead := Vector3(0, 1.7, 0)
	var bossPos := Vector3(0, 0, 0)
	var timers := []
	var hits := []
	func targets(): return enemies
	func later(t, fn): timers.append({"t": t, "fn": fn})
	func shake(_a): pass
	func haptic(_h, _i, _ms): pass
	func hitEnemy(e, dmg, _dir, _force, opts = {}):
		hits.append([opts.get("src"), dmg]); e.hp -= dmg
	func step(dt):
		time += dt
		for i in range(timers.size() - 1, -1, -1):
			timers[i].t -= dt
			if timers[i].t <= 0:
				var f = timers[i].fn; timers.remove_at(i); f.call()
		shots.update(dt)
		fx.update(dt)

var fails := 0
func check(name: String, cond: bool, extra = "") -> void:
	print(("PASS " if cond else "FAIL ") + name + " " + str(extra))
	if not cond: fails += 1

func stroke_circle(r: float, n: int) -> Array:
	var a := []
	for i in n + 1: var t := i / float(n) * TAU * 0.97; a.append(Vector3(cos(t) * r, 1.5 + sin(t) * r, -0.5))
	return a
func stroke_line(L: float, n: int) -> Array:
	var a := []
	for i in n + 1: a.append(Vector3(-L / 2 + L * i / n, 1.4 + 0.01 * sin(i), -0.5))
	return a
func stroke_zigzag(n: int) -> Array:
	var a := []
	var pts := [Vector2(0, 0), Vector2(0.15, 0.25), Vector2(0.3, 0), Vector2(0.45, 0.25), Vector2(0.6, 0), Vector2(0.75, 0.25)]
	for s in pts.size() - 1:
		for i in n: var p: Vector2 = (pts[s] as Vector2).lerp(pts[s + 1], i / float(n)); a.append(Vector3(p.x, 1.4 + p.y, -0.5))
	a.append(Vector3(0.75, 1.65, -0.5))
	return a
func stroke_glyph(n: int) -> Array:
	# «альфа»-петля с хвостом: не линия, не круг, не зигзаг
	var a := []
	for i in n + 1:
		var t := i / float(n) * 1.6 * PI
		a.append(Vector3(0.25 * sin(t) + t * 0.05, 1.5 + 0.18 * sin(2 * t), -0.5))
	return a

func _ready() -> void:
	# ---- recognize ----
	var rc := Runes.recognize(stroke_circle(0.2, 60)); check("circle", rc.kind == "circle", rc)
	var rl := Runes.recognize(stroke_line(0.5, 30)); check("line", rl.kind == "line", rl)
	var rz := Runes.recognize(stroke_zigzag(10)); check("zigzag", rz.kind == "zigzag", rz)
	var rg := Runes.recognize(stroke_glyph(60)); check("glyph", rg.kind == "glyph", rg)
	var rn := Runes.recognize(stroke_line(0.05, 4)); check("none(short)", rn.kind == "none", rn)
	# RuneStroke
	var g := StubGame.new()
	g.scene = self
	g.fx = StubFX.new(); g.fx.scene = self
	g.camera = Camera3D.new(); add_child(g.camera)
	g.shots = Magic.PlayerShots.new(g)
	for i in 4:
		var e := StubEnemy.new(); e.root.position = Vector3(-1.5 + i, 0, -6 - i * 0.5); add_child(e.root); g.enemies.append(e)
	var rs := Runes.RuneStroke.new(self)
	rs.start(Vector3(0, 1.5, -0.5))
	var added := 0
	for p in stroke_circle(0.2, 60): if rs.add(p): added += 1
	rs.update(0.5)
	check("stroke pts", rs.pts.size() > 50 and rs.pts.size() <= Runes.MAXPTS, rs.pts.size())
	check("stroke len", absf(rs.length() - Runes.recognize(rs.pts).L) < 1e-4, rs.length())
	# ---- castRune на всех формах ----
	for st in [stroke_circle(0.2, 60), stroke_line(0.5, 30), stroke_zigzag(10), stroke_glyph(60)]:
		var R = Runes.castRune(g, st, Vector3(0, 0, -1), Vector3(0, 1.5, 0), 1.0)
		check("castRune " + R.kind, R != null)
	# ---- заклинания ----
	for sp in Magic.SPELLS:
		Magic.castSpell(g, sp.id, Vector3(0, 1.4, 0), Vector3(0, -0.1, -1).normalized(), 1.0)
	for k in ["meteor", "nova", "beam"]:
		Magic.castBig(g, k, func(): return {"origin": Vector3(0, 1.4, 0), "dir": Vector3(0, -0.05, -1).normalized()}, 1.0)
	var fst := {}
	for id in ["needle", "zap", "laser", "hook"]:
		for f in 5: Magic.fingerTick(g, id, Vector3(0.2, 1.4, 0), Vector3(0, 0, -1), 0.05, fst)
	Magic.fingerStop(fst)
	Magic.weaponSkill(g, {"id": "sword"}, Vector3(0.3, 1.2, 0), Vector3(0, 0, -1), g.player, "R")
	Magic.weaponSkill(g, {"id": "hammer"}, Vector3(0.3, 1.2, 0), Vector3(0, 0, -1), g.player, "R")
	var W = Magic.getWEAPONS()
	check("WEAPONS reexport", W.size() > 0, W.size())
	for wd in W:
		if wd.get("skill", wd.id) in ["axe", "daggers", "spear"]:
			Magic.weaponSkill(g, wd, Vector3(0.3, 1.2, 0), Vector3(0, 0, -1), g.player, "R")
	var nclap := Magic.clapWave(g, Vector3(0, 1.3, 0), Vector3(0, 0, -1))
	print("clap n=", nclap)
	# ---- Powers ----
	var pw := Powers.new(g)
	g.player.H = {"R": {"hold": g.camera, "slot": null}, "L": {"hold": g.camera, "slot": null}}
	var r1 = pw.grab("R")
	check("tk grab", r1 == "tk", r1)
	for f in 10: pw.update(0.016, 0.016)
	pw.release("R")
	pw.push("L")
	pw.reset()
	# ---- шаги мира ----
	for f in 300: g.step(1.0 / 60.0)
	check("hits registered", g.hits.size() > 10, g.hits.size())
	check("shots drained", g.shots.list.size() == 0, g.shots.list.size())
	check("fx drained", g.fx.items.size() == 0, g.fx.items.size())
	check("beamLength floor", absf(Vfx.beamLength(Vector3(0, 2, 0), Vector3(0, -1, 0)) - 2.0) < 1e-4)
	check("groundPoint", Magic.groundPoint(Vector3(0, 2, 0), Vector3(0, -1, -1).normalized()).is_equal_approx(Vector3(0, 0, -2)))
	var srcs := {}
	for h in g.hits: srcs[h[0]] = true
	print("hit srcs: ", srcs.keys())
	print("texts: ", g.fx.texts)
	print("B_TEST ", "OK" if fails == 0 else "FAILS=%d" % fails)
	get_tree().quit()
