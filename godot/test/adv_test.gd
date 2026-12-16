extends Node3D
# Проверка авантюристов из VRoid (AdvModels): части тела, материалы, контур, анимация, расчленение.
# G --headless --path . test/adv_test.tscn
# скриншоты: G --rendering-driver opengl3 --xr-mode off --path . test/adv_test.tscn -- --out=<папка>

class FakeParticles:
	var n := 0
	func spawn(_p, _v, _c, _s = 0.1, _l = 0.6, _o = {}): n += 1
	func burst(_p, k, _c, _sp = 3, _s = 0.12, _l = 0.6, _o = {}): n += k
class FakeFx:
	var particles = FakeParticles.new()
	func text(_p, _t, _o = {}): pass
class FakeSfx:
	func slice(_b): pass
	func thud(_x = 1): pass
class FakeHud:
	func toast(_t): pass
class FakePlayer:
	var dmgMult := 1.0
class FakeGame:
	var scene: Node3D
	var fx = FakeFx.new()
	var sfx = FakeSfx.new()
	var hud = FakeHud.new()
	var player = FakePlayer.new()
	var gore
	var destruct = null
	var time := 0.0
	func targets(): return []
	func hitEnemy(_e, _d, _dir, _f = 0, _o = {}): pass
class FakeWho:
	var ch
	var severed := {}
	var vel := Vector3.ZERO
	var scale := 0.66
	var root: Node3D

var fails := 0
func ok(name: String, cond: bool) -> void:
	print("ADV_", "OK " if cond else "FAIL ", name)
	if not cond: fails += 1

func _out() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): return a.trim_prefix("--out=")
	return ""

func _shot(path: String) -> void:
	await get_tree().create_timer(0.35).timeout
	get_viewport().get_texture().get_image().save_png(path)
	print("ADV_SHOT ", path)

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.05, 0.03, 0.09))
	Lights.hemi(0x9a7cff, 0x2a1838, 1.6)
	Lights.directional(0xe8d8ff, 1.6, Vector3(3, 6, 4))
	var cam := Camera3D.new(); cam.fov = 40; add_child(cam)
	var floor_m := M3.new(Geo.plane(30, 30), Toon.toon(0x3a2a50)); floor_m.rotation.x = -PI / 2; add_child(floor_m)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--outline="): AdvModels.outline_w = float(a.trim_prefix("--outline=")); AdvModels.outline_head = AdvModels.outline_w * 0.85
	var t0 := Time.get_ticks_msec()
	AdvModels.warm()
	print("ADV_WARM_MS ", Time.get_ticks_msec() - t0)
	ok("has_swordsman", AdvModels.has("adv_swordsman"))
	ok("has_mage", AdvModels.has("adv_mage"))
	ok("no_other_ids", not AdvModels.has("knight_a") and not AdvModels.has(null))
	# пул классов: авантюристы выпадают
	var seen := {}
	for i in 200: seen[Characters._pickModel(Characters.MODEL_POOL.warrior)] = true
	ok("pool_picks_swordsman", seen.has("adv_swordsman"))

	var chars := []
	var x := -0.55
	for id in ["adv_swordsman", "adv_mage"]:
		var t1 := Time.get_ticks_msec()
		var ch = Characters.buildCharacter("mage" if id == "adv_mage" else "warrior", 0, {"model": id})
		print("ADV_BUILD_MS ", id, " ", Time.get_ticks_msec() - t1)
		ok(id + "_built", ch != null and ch.variant == id and ch.baked)
		var meshes := 0; var outlines := 0; var tris := 0
		for k in ["hips", "torso", "head", "armL", "armR", "foreL", "foreR", "legL", "legR", "shinL", "shinR", "weapon"]:
			var m: MeshInstance3D = ch.parts[k].get_node_or_null(k + "Mesh")
			if m == null: print("ADV_MISSING ", id, " ", k); continue
			meshes += 1
			for s in m.mesh.get_surface_count():
				tris += m.mesh.surface_get_array_index_len(s) / 3
				if not (m.get_surface_override_material(s) is ToonMat): print("ADV_NOMAT ", id, " ", k, " ", s)
			if m.get_node_or_null("outline") != null: outlines += 1
		print("ADV_PARTS ", id, " meshes ", meshes, " outlines ", outlines, " tris ", tris, " mats ", ch.mat.mats.size(), " top ", ch.top, " female ", ch.female)
		ok(id + "_parts", meshes == 12 and outlines == 12)
		ok(id + "_hierarchy", ch.parts.weapon.get_parent() == ch.parts.foreR and ch.parts.foreR.get_parent() == ch.parts.armR and ch.parts.head.get_parent() == ch.parts.torso and ch.parts.shinL.get_parent() == ch.parts.legL)
		ok(id + "_ends", ch.ends.head != null and ch.ends.head.y > 0.15 and ch.ends.shinL.y < -0.3 and ch.ends.torso.y > 0.25)
		ok(id + "_cutR", ch.cutR is Dictionary and ch.cutR.has("head"))
		ch.mat.emissive = Color(0.9, 0.9, 0.9)
		ok(id + "_flash", ch.mat.mats[0].emissive.r > 0.8)
		ch.mat.emissive = Color(0, 0, 0)
		ch.root.position = Vector3(x, 0, 0); x += 1.1
		add_child(ch.root); chars.append(ch)
	var st := {"walkPhase": 0.0, "walkAmp": 0.0, "attack": 0.0, "hurt": 0.0, "t": 0.0, "style": "melee"}
	for ch in chars: Characters.animate(ch, st)

	# враг целиком: Enemy с моделью авантюриста (как в волне)
	var game := FakeGame.new()
	game.scene = Node3D.new(); add_child(game.scene)
	var GoreS = load("res://src/gore.gd")
	game.gore = GoreS.new(game)
	var gore = game.gore
	# расчленение: у каждой модели отрубаем голову, руки, ноги; куски падают на пол
	var victims := []
	x = -0.55
	for id in ["adv_swordsman", "adv_mage"]:
		var ch = Characters.buildCharacter("warrior", 0, {"model": id})
		var who := FakeWho.new(); who.ch = ch; who.root = ch.root
		ch.root.scale = Vector3.ONE * 0.66
		ch.root.position = Vector3(x, 0, -2.5); x += 1.1
		game.scene.add_child(ch.root)
		Characters.animate(ch, st)
		victims.append(who)
	# место разреза по линии клинка: поперёк головы на уровне подбородка
	var w0: FakeWho = victims[0]
	var hp: Vector3 = T3.world_pos(w0.ch.parts.head)
	var kh = gore.pickPart(w0.ch, w0.severed, hp + Vector3(-0.3, 0.07, 0), hp + Vector3(0.3, 0.07, 0), 0.3)
	ok("pick_head", kh == "head")
	for who in victims:
		for key in ["head", "armL", "foreR", "legR", "shinL"]:
			var piece = gore.sever(who, key, Vector3(randf_range(-2, 2), 0.5, 1.5), {"power": 1})
			ok("sever_%s_%s" % [who.ch.variant, key], piece != null and who.severed.has(key))
		ok("caps_" + who.ch.variant, who.ch.parts.head.get_child_count() > 1)
	var w1: FakeWho = victims[1]
	ok("weapon_follows_fore", w1.severed.has("foreR") and w1.ch.parts.weapon.get_parent() == w1.ch.parts.foreR)
	for f in 90:
		game.time += 1.0 / 30
		gore.update(1.0 / 30)
	var lying := 0
	for d in gore.list:
		if d.kind == "gib" and d.obj.position.y < 0.3: lying += 1
	ok("pieces_fell", lying >= 8)
	print("ADV_GIBS ", gore.list.size(), " lying ", lying, " drops ", gore.drops.alive)

	var out := _out()
	if out != "" and DisplayServer.get_name() != "headless":
		cam.position = Vector3(0, 1.0, 3.6); cam.look_at(Vector3(0, 0.66, 0)); await _shot(out + "/adv_front.png")
		for ch in chars: ch.root.rotation.y = PI
		cam.position = Vector3(0, 1.0, 3.6); cam.look_at(Vector3(0, 0.66, 0)); await _shot(out + "/adv_back.png")
		for ch in chars: ch.root.rotation.y = 0.6
		cam.position = Vector3(0.0, 1.25, 1.2); cam.look_at(Vector3(0, 1.15, 0)); await _shot(out + "/adv_faces.png")
		for ch in chars: ch.root.rotation.y = 0
		st.walkPhase = 1.2; st.walkAmp = 1.0; st.attack = 0.5; st.style = "melee"
		Characters.animate(chars[0], st)
		st.style = "cast"; Characters.animate(chars[1], st)
		cam.position = Vector3(1.8, 1.2, 2.6); cam.look_at(Vector3(0, 0.7, 0)); await _shot(out + "/adv_anim.png")
		cam.position = Vector3(0, 1.4, -0.6); cam.look_at(Vector3(0, 0.2, -2.6)); await _shot(out + "/adv_gore.png")
		# крупно: лица, рукава мага, ноги мечника в шаге (сбоку)
		for ch in chars: ch.root.rotation.y = 0
		st.attack = 0.0; st.walkPhase = 0.0; st.walkAmp = 0.0
		for ch in chars: Characters.animate(ch, st)
		cam.fov = 30
		cam.position = Vector3(-0.55, 1.12, 0.75); cam.look_at(Vector3(-0.55, 1.08, 0)); await _shot(out + "/adv_face_sw.png")
		cam.position = Vector3(0.55, 1.08, 0.75); cam.look_at(Vector3(0.55, 1.04, 0)); await _shot(out + "/adv_face_mg.png")
		cam.position = Vector3(1.25, 0.95, 0.75); cam.look_at(Vector3(0.6, 0.85, 0)); await _shot(out + "/adv_sleeve_mg.png")
		cam.position = Vector3(-1.3, 0.95, 0.75); cam.look_at(Vector3(-0.68, 0.85, 0)); await _shot(out + "/adv_elbow_sw.png")
		st.walkPhase = 1.3; st.walkAmp = 1.0
		Characters.animate(chars[0], st)
		cam.position = Vector3(-1.6, 0.55, 0.2); cam.look_at(Vector3(-0.55, 0.45, 0)); await _shot(out + "/adv_legs_sw.png")
	print("ADV_DONE fails ", fails)
	get_tree().quit()
