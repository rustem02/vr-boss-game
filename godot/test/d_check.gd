extends SceneTree
# Проверка компиляции модулей d: castle, menu, hud, controls
func _init():
	await process_frame
	for p in ["res://src/controls.gd", "res://src/hud.gd", "res://src/menu.gd", "res://src/castle.gd"]:
		if not FileAccess.file_exists(p): print("MISSING ", p); continue
		var s = load(p)
		print("LOAD ", p, " -> ", s != null and s.can_instantiate())
	quit()
