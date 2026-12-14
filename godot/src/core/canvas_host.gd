## Автозагрузка: держит SubViewport'ы для JsCanvas и запекает статичные текстуры.
class_name CanvasHostSrv
extends Node

static var _inst: Node = null
var _bakes := []

static func host() -> Node:
	if _inst == null:
		var ml := Engine.get_main_loop() as SceneTree
		_inst = ml.root.get_node_or_null("CanvasHost")
		if _inst == null:
			var h := CanvasHostSrv.new(); h.name = "CanvasHost"
			ml.root.add_child.call_deferred(h); _inst = h
	return _inst

func _enter_tree() -> void:
	_inst = self

func queue_bake(cv, tex: ImageTexture) -> void:
	_bakes.append([cv, tex, 0])

func _process(_dt: float) -> void:
	if _bakes.is_empty(): return
	var headless := DisplayServer.get_name() == "headless"
	var keep := []
	for b in _bakes:
		b[2] += 1
		if b[2] < 3: keep.append(b); continue
		if not headless:
			var img: Image = b[0].vp.get_texture().get_image()
			if img:
				img.convert(Image.FORMAT_RGBA8)
				img.generate_mipmaps()
				b[1].set_image(img)
		b[0].free_canvas()
	_bakes = keep
