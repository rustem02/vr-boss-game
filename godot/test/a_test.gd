extends Node3D
# Тест агента A: модели, персонажи, существа, Enemy/Hero/Projectiles со стаб-игрой.
# G --headless --path . test/a_test.tscn   |  скриншот: DISPLAY=:99 G --rendering-driver opengl3 --xr-mode off --path . test/a_test.tscn

class StubP:
	var n := 0
	func spawn(_p, _v, _c, _s = 0.1, _l = 0.6, _o = {}): n += 1
	func burst(_p, _n, _c, _sp = 3, _s = 0.12, _l = 0.6, _o = {}): n += 1
class StubFX:
	var particles := StubP.new()
	var texts := []
	func text(p, t, o = {}): texts.append(t)
	func impact(_p, _k = "white", _s = 0.6): pass
class StubSfx:
	var calls := []
	func _get_m(n): calls.append(n)
	func thud(_a = 1): calls.append("thud")
	func pop(): calls.append("pop")
	func hit(_h = false): calls.append("hit")
	func swing(_h = false): calls.append("swing")
	func arrow(): calls.append("arrow")
	func magic(): calls.append("magic")
	func clang(): calls.append("clang")
	func holy(): calls.append("holy")
	func creature(_id, _atk = false): calls.append("creature")
	func death(_e): calls.append("death")
class StubPlayer:
	var dmgMult := 1.0
	func shieldHit(_a, _b): return false
class StubGame:
	var scene: Node3D
	var fx := StubFX.new()
	var sfx := StubSfx.new()
	var player := StubPlayer.new()
	var gore = null
	var enemies := []
	var projectiles
	var bossPos := Vector3(0, 0, 0)
	var bossHead := Vector3(0, 1.6, 0)
	var bossCenter := Vector3(0, 1.1, 0)
	var allowEnemies := true
	var difficulty := 1.0
	var bossDmg := 0.0
	var kills := 0
	func targets(): return enemies
	func parryTest(_p): return false
	func damageBoss(d, _src = null, _kind = null): bossDmg += d
	func hitEnemy(e, dmg, dir, force = 3, opts = {}): e.takeHit(dmg, dir, force, opts)
	func onKill(_e): kills += 1
	func spawnSoul(_c): pass

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.05, 0.03, 0.09))
	Lights.hemi(0x9a7cff, 0x2a1838, 1.6)
	Lights.directional(0xe8d8ff, 1.6, Vector3(3, 6, 4))
	var cam := Camera3D.new(); cam.position = Vector3(0, 1.3, 5.2); cam.fov = 60; add_child(cam); cam.look_at(Vector3(0, 0.8, 0))
	var floor_m := M3.new(Geo.plane(30, 30), Toon.toon(0x3a2a50)); floor_m.rotation.x = -PI / 2; add_child(floor_m)
	var t0 := Time.get_ticks_msec()
	print("A_MODELS ", Models.MODEL_META.size(), " has knight_a ", Models.hasModel("knight_a"), " MQ ", Models.MQ)
	var chars := []
	# процедурные: все типы и варианты
	var x := -3.6
	for type in ["warrior", "archer", "mage", "priest", "hero"]:
		for v in Characters.VARIANTS[type].size():
			var ch := Characters.buildCharacter(type, v, {"model": "proc"})
			ch.root.position = Vector3(x, 0, 0.8); x += 0.55
			add_child(ch.root); chars.append(ch)
	# запечённые модели, расы
	x = -3.6
	var ids := ["knight_a", "knight_b", "barb_a", "barb_b", "mage_a", "mage_b", "rogue_a", "rogue_h", "skel_warrior", "skel_minion", "skel_rogue", "skel_mage", "q_witch", "q_medieval", "q_soldier_f", "q_adv_m"]
	var races := ["human", "elf", "dwarf", "orc", "halfling"]
	var i := 0
	for id in ids:
		var cls := "warrior"
		if id.contains("mage") or id == "q_witch": cls = "mage"
		elif id.contains("rogue_a") or id == "q_medieval" or id == "skel_rogue": cls = "archer"
		var type := cls
		if id.begins_with("skel"): type = {"warrior": "skeleton", "archer": "skelarcher", "mage": "skelmage"}[cls]
		var ch := Characters.buildCharacter(type, 0, {"model": id, "race": "human" if id.begins_with("skel") else races[i % 5], "skin": i % 3})
		ch.root.position = Vector3(x, 0, -4.0); x += 0.48
		add_child(ch.root); chars.append(ch); i += 1
		print("A_BAKED ", id, " race ", ch.race, " ", ch.raceName, " top ", snappedf(ch.top, 0.01), " female ", ch.female, " ends.head ", ch.ends.head)
	print("A_BUILD_MS ", Time.get_ticks_msec() - t0)
	# существа
	x = -2.5
	var cr := []
	for id in ["wolf", "spider", "rat", "wasp"]:
		var d: Dictionary = Characters.TYPES[id]
		var c := Creatures.buildCreature(id, d.len, d.get("fly", 0.0))
		print("A_CREATURE ", id, " ok ", c != null, " top ", snappedf(c.top, 0.01), " anims ", c.act.keys())
		c.root.position = Vector3(x, 0, -8.0); c.root.scale = Vector3.ONE * 0.66; x += 1.6
		add_child(c.root); cr.append(c)
	# анимация
	var st := {"walkPhase": 0.0, "walkAmp": 1.0, "attack": 0.0, "hurt": 0.0, "t": 0.0, "style": "melee"}
	for f in 10:
		st.walkPhase += 0.3; st.t += 0.05
		for ch in chars: Characters.animate(ch, st)
		for c in cr: c.tick(0.05, st, false)
	chars[0].setFace("scared"); chars[1].setFace("dead")
	# враги со стаб-игрой
	var g := StubGame.new(); g.scene = Node3D.new(); add_child(g.scene); g.scene.position = Vector3(0, 0, -30)
	g.projectiles = Enemies.Projectiles.new(g)
	for type in ["warrior", "archer", "mage", "priest", "skeleton", "wolf", "wasp"]:
		var e := Enemies.Enemy.new(g, type, Vector3(randf_range(-4, 4), 0, randf_range(3, 7)), 1.0)
		g.enemies.append(e)
	var hero := Enemies.Hero.new(g, Vector3(0, 0, 4)); hero.invuln = false; hero.setState("approach")
	for f in 300:
		for e in g.enemies: e.update(1.0 / 30)
		hero.update(1.0 / 30)
		g.projectiles.update(1.0 / 30)
	print("A_SIM bossDmg ", g.bossDmg, " proj ", g.projectiles.list.size(), " heroState ", hero.state, " texts ", g.fx.texts.size(), " sfx ", g.sfx.calls.size())
	var e0 = g.enemies[0]
	e0.takeHit(100, Vector3(1, 0, 0), 3, {"stun": null})
	for f in 40: e0.update(1.0 / 30)
	print("A_DEAD ", e0.dead, " gone ", e0.gone, " kills ", g.kills, " pick ", Enemies.pick(["a"]), " dist ", Enemies.distToBossCapsule(Vector3(1, 1, 0), g))
	var e1 = g.enemies[1]
	e1.onSever("armR"); e1.vel = Vector3(6, 2, 0); e1.thrown = true
	for f in 30: e1.update(1.0 / 30)
	print("A_SEVER disarmed ", e1.disarmed, " hp ", e1.hp)
	await get_tree().create_timer(0.8).timeout
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png("/tmp/a_chars.png")
		cam.position = Vector3(2.75, 0.85, 1.9); cam.look_at(Vector3(2.75, 0.8, 0.8))
		await get_tree().create_timer(0.3).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/a_chars_close.png")
		cam.position = Vector3(0, 1.0, -1.0); cam.look_at(Vector3(0, 0.6, -4.0))
		await get_tree().create_timer(0.3).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/a_baked_close.png")
		cam.position = Vector3(0, 1.3, -5.0); cam.look_at(Vector3(0, 0.4, -8.0))
		await get_tree().create_timer(0.3).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/a_creatures.png")
		print("A_SHOT saved")
	print("A_DONE")
	get_tree().quit()
