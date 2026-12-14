extends Node3D
# Сцена-проверка Gore/Destruct: разрез ящика и колонны плоскостью + следы (декали), отрубание конечности.

class FakeParticles:
	var n := 0
	func spawn(_p, _v, _c, _s, _l, _o = {}): n += 1
	func burst(_p, k, _c, _sp, _s, _l, _o = {}): n += k
class FakeFx:
	var particles = FakeParticles.new()
	func text(_p, t, _o = {}): print("FX_TEXT ", t)
class FakeSfx:
	func slice(_b): pass
	func thud(_x): pass
	func impact(_s, _v): pass
	func smash(_s, _v): pass
class FakeHud:
	func toast(t): print("TOAST ", t)
class FakePlayer:
	var dmgMult := 1.0
class FakeGame:
	var scene: Node3D
	var fx = FakeFx.new()
	var sfx = FakeSfx.new()
	var hud = FakeHud.new()
	var player = FakePlayer.new()
	var gore
	var destruct
	var time := 0.0
	var shakes := 0
	func targets(): return []
	func hitEnemy(_e, _d, _dir, _f, _o): pass
	func shake(_a): shakes += 1
class FakeWho:
	var ch
	var severed := {}
	var vel := Vector3.ZERO
	var scale := 1.0
	var root: Node3D
	var spin := Vector3(0.5, 0, 0.3)
	var corpse = null
	func center(_v = null) -> Vector3: return root.position + Vector3(0, 0.45, 0)

var game
var report := {}

func ok(name: String, cond: bool) -> void:
	report[name] = cond
	print(("PASS " if cond else "FAIL ") + name)

func _ready() -> void:
	Lights.hemi(0x9a7cff, 0x2a1838, 1.6)
	Lights.directional(0xe8d8ff, 1.6, Vector3(4, 10, 6))
	Lights.point(0, Vector3(0, 4, 2), 0xb060ff, 18, 16, 1.5)
	Lights.fog(0x0d0716, 14, 34)
	var cam := Camera3D.new(); cam.position = Vector3(0.2, 1.7, 1.6); cam.fov = 70; add_child(cam); cam.look_at(Vector3(0, 0.9, -2.6))
	var fl := M3.new(Geo.plane(30, 30), Toon.toon(0x3a2a50)); fl.rotation.x = -PI / 2; add_child(fl)
	game = FakeGame.new(); game.scene = self
	var GoreS = load("res://src/gore.gd"); var DestructS = load("res://src/destruct.gd")
	game.gore = GoreS.new(game); game.destruct = DestructS.new(game)
	var gore = game.gore; var D = game.destruct

	# ---- стена-сетка (3x2 плиты) ----
	var items := []
	for y in 2:
		for x in 3: items.append({"pos": Vector3(-1.6 + x * 1.6, 0.75 + y * 1.5, -5.5), "quat": Quaternion.IDENTITY})
	var G = D.addGrid({"tag": "wall", "items": items, "size": [1.58, 1.48, 0.5], "mat": Toon.toon(0x3a3048), "color": 0x3a3048, "matName": "stone", "hp": 120, "outline": 0.02, "scene": self})
	# ---- колонна (статичная) ----
	var pil := Toon.mesh(Geo.cylinder(0.55, 0.65, 3, 12), Toon.toon(0x6a5a80), 0.04)
	pil.position = Vector3(-1.3, 1.5, -3.2); add_child(pil)
	var cap := Toon.mesh(Geo.box(1.6, 0.4, 1.6), Toon.toon(0x7a6890), 0.04); cap.position = Vector3(-1.3, 3.2, -3.2); add_child(cap)
	var PB = D.add(pil, {"mat": "stone", "falls": [{"mesh": cap, "mat": "stone", "groundY": 0.2}]})
	D.add(cap, {"mat": "stone"})
	# ---- ящик (предмет) ----
	var cr: Dictionary = gore.crate()
	var crate: M3 = cr.mesh; crate.position = Vector3(0.55, cr.radius * 0.6, -1.6); crate.rotation.y = 0.5; add_child(crate)
	var cd = GoreS.Debris.new(gore, crate, {"kind": "prop", "radius": cr.radius, "mass": cr.mass, "dmg": 8 + cr.mass * 3, "life": INF, "label": cr.label})
	gore.add(cd)
	var CB = D.add(crate, {"mat": "wood", "debris": cd, "hp": 34})
	ok("crate_breakable_link", cd.breakable == CB)
	# ---- «враг» с рукой-капсулой ----
	var body := G3.new(); body.position = Vector3(1.7, 0, -2.6); add_child(body)
	var torso := G3.new(); torso.position = Vector3(0, 0.9, 0); body.add_child(torso)
	var tm := Toon.mesh(Geo.capsule(0.16, 0.3, 4, 12), Toon.toon(0x806040), 0.012); tm.position.y = 0.2; torso.add_child(tm)
	var head := G3.new(); head.position = Vector3(0, 0.45, 0); torso.add_child(head)
	var hm := Toon.mesh(Geo.sphere(0.13, 12, 8), Toon.toon(0xe0b090), 0.012); hm.position.y = 0.12; head.add_child(hm)
	var armL := G3.new(); armL.position = Vector3(-0.24, 0.35, 0); armL.rotation.z = -0.5; torso.add_child(armL)
	var am := Toon.mesh(Geo.capsule(0.055, 0.2, 4, 10), Toon.toon(0xe0b090), 0.012); am.position.y = -0.15; armL.add_child(am)
	var foreL := G3.new(); foreL.position = Vector3(0, -0.3, 0); armL.add_child(foreL)
	var fm := Toon.mesh(Geo.capsule(0.05, 0.14, 4, 10), Toon.toon(0xe0b090), 0.012); fm.position.y = -0.09; foreL.add_child(fm)
	var who := FakeWho.new(); who.ch = {"parts": {"torso": torso, "head": head, "armL": armL, "foreL": foreL}, "body": body}
	await get_tree().process_frame
	await get_tree().process_frame

	# ---- следы на колонне: скорч и порез, потом разрез плоскостью ----
	var front: Vector3 = D.worldCenter(PB) + Vector3(0.1, -0.3, 1.0)
	D.surface(PB, front)
	ok("pillar_surface_hit", D.surf.ln != null)
	D.mark(PB, D.surf, "scorch", Vector3(1, 0, 0), 0.6)
	D.weapon(Vector3(-1.75, 2.0, -2.45), Vector3(-1.0, 2.3, -2.45), Vector3(0, 0, -8), 8.0, {"dmg": 30}, "w1")
	ok("pillar_marks", PB.marks.size() == 2)
	print("pillar marks ", PB.marks.size(), " verts ", PB.marks.map(func(m): return m.geometry.pos.size()))
	var pre_shards: int = D.shards
	D.weapon(Vector3(-1.7, 1.2, -2.5), Vector3(-0.9, 1.6, -2.5), Vector3(0, 0, -8), 8.0, {"dmg": 900}, "w2")
	ok("pillar_sliced", not PB.mesh.visible and D.shards >= pre_shards + 2)
	ok("cap_dropped", not cap.visible)
	var marked := 0
	for B in D.list:
		if B.debris != null and B.get("depth", 0) == 1 and B.marks.size() > 0: marked += 1
	ok("marks_moved_to_fragments", marked >= 1)
	print("fragments with marks: ", marked, " markCount ", D.markCount)

	# ---- ящик: порез, скорч лучом, потом разрез ----
	D.weapon(crate.position + Vector3(-0.4, 0.15, 0.35), crate.position + Vector3(0.4, 0.05, 0.35), Vector3(0, 0, -6), 6.0, {"dmg": 10}, "c1")
	D.beam(crate.position + Vector3(0, 0.1, 2.0), crate.position + Vector3(0, 0.1, -0.1), 3.0, "laser")
	print("crate marks ", CB.marks.size(), " hp ", CB.hp)
	ok("crate_marks", CB.marks.size() >= 1)
	D.weapon(crate.position + Vector3(0.05, 0.6, 0.4), crate.position + Vector3(0.0, -0.3, 0.4), Vector3(0, 0, -8), 8.0, {"dmg": 200}, "c2")
	ok("crate_sliced", cd.dead and D.shards >= pre_shards + 4)

	# ---- стена: молот ----
	D.weapon(Vector3(-1.6, 0.9, -5.2), Vector3(-1.4, 0.5, -5.2), Vector3(0, 0, -9), 9.0, {"dmg": 300, "blunt": true}, "h1")
	var dead_slabs := 0
	for it in G.items:
		if not it.live: dead_slabs += 1
	ok("grid_materialized", dead_slabs >= 1)

	# ---- взрыв: ожог на полу ----
	D.blast(Vector3(-0.6, 0.2, -1.3), 0.6, 30, {"src": "fire"})
	ok("floor_scorch", D.floor.scorch.count == 1)

	# ---- отрубаем руку ----
	var key = gore.pickPart(who.ch, who.severed, Vector3(1.3, 1.1, -2.6), Vector3(1.6, 1.15, -2.3), 0.45)
	print("picked part ", key)
	ok("pick_arm", key == "armL")
	var piece = gore.sever(who, key, Vector3(-3, 0.5, 1), {"power": 1})
	ok("severed", piece != null and who.severed.has("armL") and who.severed.has("foreL") and armL.get_parent() == self)
	ok("emitters", gore.emitters.size() == 2)
	# ---- труп: режем голову клинком через cutCorpses ----
	who.root = body
	var corpse = gore.adoptCorpse(who)
	ok("corpse", who.corpse == corpse and corpse.kind == "corpse")
	var hp_ := T3.world_pos(head)
	var ncut: int = gore.cutCorpses(hp_ + Vector3(-0.3, 0.05, 0), hp_ + Vector3(0.3, 0.05, 0), Vector3(4, 0, 0), 0.8)
	ok("corpse_head_cut", ncut == 1 and who.severed.has("head"))

	# ---- кадры физики ----
	var dt: float = 1.0 / 60.0
	for f in 18:
		game.time += dt
		gore.update(dt); D.update(dt)
	var maxy := 0.0
	for d in gore.list: if d.kind == "shard": maxy = maxf(maxy, d.vel.length())
	ok("debris_moving", maxy > 0.1)
	ok("blood_drops", gore.drops.alive > 0)
	ok("blood_decals", gore.decals.count >= 1)
	for f in 60:
		game.time += dt
		gore.update(dt); D.update(dt)
	ok("corpse_lies", absf(absf(body.rotation.x) - PI / 2) < 0.2)
	print("corpse rot ", body.rotation, " pos ", body.position)
	print("gore list ", gore.list.size(), " drops ", gore.drops.alive, " decals ", gore.decals.count, " shards ", D.shards, " particles ", game.fx.particles.n)

	# ---- ещё проверки API ----
	var c2 = gore.barrel(); ok("barrel", c2.mesh is M3 and c2.radius == 0.32)
	ok("segseg", absf(GoreS.segSegDist(Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0.5, 1, 0), Vector3(0.5, 2, 0)) - 1.0) < 1e-5)
	var fails := 0
	for k in report: if not report[k]: fails += 1
	print("C_RESULT fails=", fails, " of ", report.size())
	await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	if DisplayServer.get_name() != "headless":
		var img := get_viewport().get_texture().get_image()
		img.save_png("/tmp/c_gore.png")
		print("SHOT saved")
	# reset: колонна возвращается
	D.reset(); gore.clear()
	ok("reset_pillar_visible", pil.visible and cap.visible and D.markCount == 0)
	get_tree().quit()
