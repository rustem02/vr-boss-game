extends SceneTree
## Снимок интерфейса агента D: VR-холсты (меню, запястье, баннер, доска и карточки управления)
## на плоскостях -> /tmp/d_ui.png; десктопный HUD-оверлей -> /tmp/d_ui_desktop.png.
## DISPLAY=:99 G --rendering-driver opengl3 --xr-mode off --path . -s test/d_shot.gd


func _place(m: Node3D, p: Vector3, s := 1.0) -> void:
	if m.get_parent() == null: (current_scene if current_scene else root).add_child(m)
	m.position = p; m.rotation = Vector3.ZERO; m.scale = Vector3.ONE * s; m.visible = true

func _init() -> void:
	await process_frame
	var Stub = load("res://test/d_stub.gd")
	var VrControls = load("res://src/controls.gd")
	var Hud = load("res://src/hud.gd")
	var VrMenu = load("res://src/menu.gd")
	root.size = Vector2i(1600, 900)
	var g = Stub.make(self)
	g.gore = {"enabled": true}
	var cam: Camera3D = g.camera
	cam.position = Vector3(0, 0, 0); cam.fov = 60
	g.vrControls = VrControls.new(g)
	g.hud = Hud.new(g)
	var menu1 = VrMenu.new(g)
	var menu2 = VrMenu.new(g)
	g.menu = menu1
	menu1.tab = "howto"; menu1.draw()
	menu2.tab = "settings"; menu2.draw()
	var hud = g.hud
	# VR-кадр
	g.vr = true
	var sc: Node3D = g.scene
	_place(menu1.mesh, Vector3(-1.75, 0.62, -3.0), 1.0)
	_place(menu2.mesh, Vector3(-1.75, -0.62, -3.0), 1.0)
	var vc = g.vrControls
	vc.board.redraw.call("title", "")
	_place(vc.board.mesh, Vector3(0.55, 0.55, -3.0), 1.0)
	for s in ["left", "right"]:
		var m: Node3D = vc.cards[s].mesh
		sc.add_child(m)
		_place(m, Vector3(-0.15 + (0 if s == "left" else 0.78), -0.75, -3.0), 3.8)
	sc.add_child(hud.wrist)
	_place(hud.wrist, Vector3(2.3, 0.75, -3.0), 4.5)
	hud.bannerState = {"title": "Казна", "sub": "И рабочий кабинет. Счета сами себя не оплатят.", "speaker": "Скелет-дворецкий", "text": "Чаю, сир? С ромашкой. Ромашку я вырастил в склепе.", "toast": ""}
	hud.drawBanner()
	_place(hud.banner, Vector3(2.35, -0.5, -3.0), 1.45)
	hud.drawWrist(g.player)
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/d_ui.png")
	print("saved /tmp/d_ui.png")
	var texs := {"menu_howto": menu1.tex, "menu_settings": menu2.tex, "board": vc.board.cv.texture, "card_left": vc.cards.left.cv.texture, "card_right": vc.cards.right.cv.texture, "wrist": hud.wristTex, "banner": hud.bannerTex}
	for k in texs: texs[k].get_image().save_png("/tmp/d_tex_%s.png" % k)
	# десктопный кадр
	for m in [menu1.mesh, menu2.mesh, vc.board.mesh, vc.cards.left.mesh, vc.cards.right.mesh, hud.wrist, hud.banner]: m.visible = false
	g.vr = false
	g.hero = {"state": "fight", "hp": 640.0, "maxHp": 1000.0}
	g.player.H.L.shieldOn = true
	g.player.rageT = 3.0
	hud.title("Волна 2", "Скелеты наступают", 30.0)
	hud.toast("Мистер Пушистик: бросок засчитан!")
	hud.say("Скелет-дворецкий", "Сир, героев сегодня завезли свежих. Подать к чаю?", 30.0)
	for i in 40:
		hud.update(1.0 / 30.0)
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/d_ui_desktop.png")
	print("saved /tmp/d_ui_desktop.png")
	quit()
