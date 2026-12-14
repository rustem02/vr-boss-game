## Аналог HTML canvas + THREE.CanvasTexture.
## var cv := JsCanvas.new(512, 256); var c := cv.getContext("2d"); ... ; cv.update()
## cv.texture — живая текстура (ViewportTexture) для часто перерисовываемых табличек/меню.
## Для статичных текстур используйте JsCanvas.bake(w, h, func(c, w, h): ...) -> ImageTexture с mip-уровнями.
class_name JsCanvas
extends RefCounted

var width: int
var height: int
var vp: SubViewport
var painter: CanvasPainter
var ctx: Ctx2D
var texture: Texture2D

func _init(w: int, h: int) -> void:
	width = w; height = h
	ctx = Ctx2D.new(self)
	vp = SubViewport.new()
	vp.size = Vector2i(w, h)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	painter = CanvasPainter.new()
	painter.ctx = ctx
	vp.add_child(painter)
	CanvasHostSrv.host().add_child(vp)
	texture = vp.get_texture()
	texture.set_meta("premul", true)

func getContext(_kind := "2d") -> Ctx2D: return ctx

## Как tex.needsUpdate = true: перерисовать в следующем кадре
func update() -> void:
	painter.queue_redraw()
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func free_canvas() -> void:
	if vp: vp.queue_free(); vp = null

## Статичная текстура: рисуем один раз, потом копируем в ImageTexture с mip-уровнями.
static func bake(w: int, h: int, draw: Callable) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var tex := ImageTexture.create_from_image(img)
	tex.set_meta("premul", true)
	var cv := JsCanvas.new(w, h)
	draw.call(cv.ctx, w, h)
	cv.update()
	CanvasHostSrv.host().queue_bake(cv, tex)
	return tex
