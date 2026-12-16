extends SceneTree
## Дымовой тест Castle с настоящими Gore/Destruct/FX/Characters и заглушкой игры.
## Без --headless сохраняет снимки комнат в /tmp/d_castle_<id>.png.
## DISPLAY=:99 G --rendering-driver opengl3 --xr-mode off --path . -s test/d_castle.gd

var fails := 0
func ok(c: bool, what: String) -> void:
	print(("OK   " if c else "FAIL ") + what)
	if not c: fails += 1

func _init() -> void:
	await process_frame
	var Stub = load("res://test/d_stub.gd")
	var g = Stub.make(self)
	var cam: Camera3D = g.camera
	cam.fov = 75
	g.fx = load("res://src/fx.gd").new(g.scene, cam)
	g.gore = load("res://src/gore.gd").new(g)
	g.destruct = load("res://src/destruct.gd").new(g)
	g.hud = load("res://src/hud.gd").new(g)
	g.vr = false
	var CastleS = load("res://src/castle.gd")
	var castle = CastleS.new(g)
	g.castle = castle
	castle.reset()
	ok(castle.rooms.size() == 7, "7 комнат")
	ok(castle.doors.size() == 7, "7 дверей")
	ok(castle.propList.size() == castle.props.size() and castle.props.size() > 10, "предметы: %d" % castle.propList.size())
	ok(castle.captives.size() == 2, "пленники")
	var dt := 1.0 / 60.0
	var step := func(n: int) -> void:
		for i in n:
			g.time += dt
			castle.update(dt, dt)
			g.gore.update(dt) if g.gore.has_method("update") else null
			g.fx.update(dt)
			await process_frame
	await step.call(5)
	ok(castle.lastSign == "Волна 3: 0:47", "табло ворот: %s" % castle.lastSign)
	# дверь в казну: подходим к триггеру
	var D = castle.doors[1]
	g.dolly.position = Vector3(D.trig.x, 0, D.trig.z)
	await step.call(30)
	ok(castle.room == castle.rooms[1], "вход в казну")
	var R = castle.room
	# мебель выталкивает
	var p: Vector3 = castle.pushOut(Vector3(R.cx, 0, R.cz - 3.6), 0.3)
	ok(absf(p.z - (R.cz - 3.6)) > 0.1 or absf(p.x - R.cx) > 0.1, "pushOut из стола: %s" % p)
	castle.pullLever("key")
	ok(g.gatesOpened == 0, "рычаг не тянется из комнаты")
	# снимки комнат
	var headless := DisplayServer.get_name() == "headless"
	for i in 6:
		castle.enterRoom(castle.rooms[i])
		await step.call(4)
		if not headless:
			cam.position = Vector3(0, 1.6, 0)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("/tmp/d_castle_%s.png" % castle.rooms[i].id)
	# кузница: закалка оружия (десктоп — рядом с горном)
	var forge = castle.rooms[2]
	castle.enterRoom(forge)
	var W = load("res://src/weapons.gd").WEAPONS
	var slot := {"def": W[0], "mesh": load("res://src/weapons.gd").buildWeaponMesh(W[0]), "hand": "R", "fly": null, "tempered": false}
	g.scene.add_child(slot.mesh)
	g.player.slots = [slot]
	g.player.H.R.slot = slot
	g.dolly.position = Vector3(castle.fire.x + 1.0, 0, castle.fire.z + 1.0)
	cam.position = Vector3.ZERO
	await step.call(100)
	ok(slot.tempered, "закалка в горне")
	castle.clearTemper()
	ok(not slot.tempered, "clearTemper")
	g.player.H.R.slot = null
	# кухня: котёл съедает предмет
	var kit = castle.rooms[3]
	castle.enterRoom(kit)
	var d = null
	for x in castle.propList:
		if x.label == "Тыква": d = x
	ok(d != null, "тыква есть")
	g.player.hp = 10
	if d != null:
		d.obj.position = castle.cauldron.at + Vector3(0, 0.1, 0)
		d.vel = Vector3.ZERO
		await step.call(3)
		ok(g.player.hp >= 50, "котёл: hp %s" % g.player.hp)
	# назад в тронный зал и рычаг
	castle.go("arena")
	await step.call(30)
	ok(castle.room == null, "выход в тронный зал")
	castle.toastCd = 0
	castle.pullLever("key")
	ok(g.gatesOpened == 1 and castle.lever.pulled, "рычаг открывает ворота")
	castle.note("kills", 3)
	var saved = JSON.parse_string(Store.getItem("boss-chronicle"))
	ok(saved is Dictionary and int(saved.kills) == castle.chron.kills, "летопись сохранена")
	# пленник: сломать решётку
	castle.freeCaptive(castle.captives[0])
	ok(castle.captives[0].free, "пленник свободен")
	castle.reset()
	ok(not castle.captives[0].free and castle.room == null, "reset")
	print("FAILS: ", fails)
	quit()
