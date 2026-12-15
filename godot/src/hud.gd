## Порт hud.js. Интерфейс: оверлей (Control) для мыши/клавиатуры и canvas-панели для VR
## (на запястье и перед глазами). В JS десктопный HUD был DOM (#hud в index.html) — здесь это
## CanvasLayer с Control-узлами, стилизованными по CSS из index.html.
class_name Hud
extends RefCounted

const ME := "Повелитель"

var game
var toastT := 0.0
var titleT := 0.0
var subs := []
var subT := 0.0
# VR: панель на левом запястье
var wristCanvas: JsCanvas
var wristTex: Texture2D
var wrist: M3
# VR: баннер перед глазами (титры, волны)
var bannerCanvas: JsCanvas
var bannerTex: Texture2D
var banner: M3
var bannerState := {"title": "", "sub": "", "speaker": "", "text": "", "toast": ""}
var vrTick := 0.0
var bannerDirty := true
# десктоп
var layer: CanvasLayer
var root: Control
var el := {}          # id -> узел (как $('id') в JS)
var _fade := {}       # id -> [текущая непрозрачность, цель, длительность перехода]
var _fonts := {}

# ---------- классы других модулей (без статических ссылок, чтобы модуль собирался отдельно) ----------
static var _K := {}
static func _cls(n: String):
	if _K.has(n): return _K[n]
	var s = null
	for c in ProjectSettings.get_global_class_list():
		if c["class"] == n: s = load(c["path"]); break
	_K[n] = s
	return s
static func _const(cls: String, n: String, def):
	var s = _cls(cls)
	if s == null: return def
	var v = s.get(n) if s is Object else null
	if v == null:
		var m: Dictionary = s.get_script_constant_map() if s is Script else {}
		v = m.get(n, def)
	return v

static func _f(o, k: String, def = null):
	if o == null: return def
	if o is Dictionary: return o.get(k, def)
	if o is Object:
		var v = o.get(k)
		return def if v == null else v
	return def

func _init(g, ui_parent: Node = null) -> void:
	game = g
	toastT = 0; subs = []; subT = 0
	# VR: панель на левом запястье
	wristCanvas = JsCanvas.new(512, 300)
	wristTex = wristCanvas.texture
	var wm := BasicMat.new({"map": wristTex, "transparent": true, "depthTest": false, "fog": false})
	wm.render_priority = 50
	wrist = M3.new(Geo.plane(0.2, 0.117), wm)
	wrist.renderOrder = 50
	wrist.noRaycast = true
	wrist.position = Vector3(0, 0.06, 0.12); wrist.rotation = Vector3(-1.0, 0, 0)
	# VR: баннер перед глазами (титры, волны)
	bannerCanvas = JsCanvas.new(1024, 320)
	bannerTex = bannerCanvas.texture
	var bm := BasicMat.new({"map": bannerTex, "transparent": true, "depthTest": false, "fog": false})
	bm.render_priority = 101
	banner = M3.new(Geo.plane(1.2, 0.375), bm)
	banner.renderOrder = 1001; banner.visible = false; banner.noRaycast = true
	T3.add(g.scene, banner)
	bannerState = {"title": "", "sub": "", "speaker": "", "text": "", "toast": ""}
	vrTick = 0
	bannerDirty = true
	_buildLayer(ui_parent if ui_parent != null else g.scene)
	buildDesktop()

# =====================================================================
# Десктоп: оверлей (аналог #hud из index.html)
# =====================================================================
func _font(kind: String, weight := 400) -> Font:
	var key := "%s|%d" % [kind, weight]
	if _fonts.has(key): return _fonts[key]
	var f: Font
	if kind == "russo": f = load("res://assets/fonts/RussoOne.ttf")
	else:
		var v := FontVariation.new()
		v.base_font = load("res://assets/fonts/Rubik.ttf")
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		f = v
	_fonts[key] = f
	return f

func _label(text: String, kind: String, weight: int, size: int, col: Color, shadow := Color(0, 0, 0, 0), shadow_off := Vector2(0, 1), shadow_size := 2) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", _font(kind, weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if shadow.a > 0:
		l.add_theme_color_override("font_shadow_color", shadow)
		l.add_theme_constant_override("shadow_offset_x", int(shadow_off.x))
		l.add_theme_constant_override("shadow_offset_y", int(shadow_off.y))
		l.add_theme_constant_override("shadow_outline_size", shadow_size)
	return l

static func _box(bg: Color, border: Color, bw: int, radius: int, pad := Vector4(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg; s.border_color = border
	s.set_border_width_all(bw); s.set_corner_radius_all(radius)
	s.content_margin_left = pad.x; s.content_margin_top = pad.y; s.content_margin_right = pad.z; s.content_margin_bottom = pad.w
	s.anti_aliasing = true
	return s

static func _grad_tex(top: Color, bottom: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, top); g.set_color(1, bottom)
	var t := GradientTexture2D.new()
	t.gradient = g; t.width = 4; t.height = 32
	t.fill_from = Vector2(0, 0); t.fill_to = Vector2(0, 1)
	return t

## .bar: полоска 18px с рамкой 2px #000 и скруглением, заливка — вертикальный градиент
func _bar(fill_top: Color, fill_bottom: Color, border: Color) -> Dictionary:
	var bar := Panel.new()
	bar.custom_minimum_size = Vector2(0, 18)
	bar.clip_contents = true
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("panel", _box(Color("#1c0e2c"), border, 2, 9))
	var fill := TextureRect.new()
	fill.texture = _grad_tex(fill_top, fill_bottom)
	fill.stretch_mode = TextureRect.STRETCH_SCALE
	fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.position = Vector2(2, 2)
	bar.add_child(fill)
	return {"bar": bar, "fill": fill}

func _setBar(b: Dictionary, f: float) -> void:
	var bar: Control = b.bar
	var inner := bar.size - Vector2(4, 4)
	var fill: TextureRect = b.fill
	fill.size = Vector2(maxf(0.0, inner.x * clampf(f, 0.0, 1.0)), maxf(0.0, inner.y))

func _buildLayer(parent: Node) -> void:
	layer = CanvasLayer.new()
	layer.layer = 10
	layer.name = "Hud"
	layer.visible = false
	parent.add_child(layer)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var P := Color("#b35cff"); var P2 := Color("#e2b8ff")
	# --- .bars: имя, HP и мана ---
	var bars := VBoxContainer.new()
	bars.position = Vector2(18, 16)
	bars.add_theme_constant_override("separation", 0)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bars); el["bars"] = bars
	var nm := _label("Повелитель подземелья", "russo", 400, 15, Color.WHITE, Color(P, 0.9), Vector2.ZERO, 8)
	bars.add_child(nm)
	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 4); bars.add_child(sp)
	var hp := _bar(Color("#ff5a8a"), Color("#e0306a"), Color.BLACK)
	bars.add_child(hp.bar); el["hpbar"] = hp
	var hpt := _label("", "rubik", 600, 13, Color.WHITE, Color(0, 0, 0, 1), Vector2(0, 1), 2)
	hpt.position = Vector2(10, -1)
	hp.bar.add_child(hpt); el["hptext"] = hpt
	var sp2 := Control.new(); sp2.custom_minimum_size = Vector2(0, 6); bars.add_child(sp2)
	var mp := _bar(Color("#c080ff"), Color("#6a20d0"), Color.BLACK)
	bars.add_child(mp.bar); el["mpbar"] = mp
	# --- #herobar ---
	var hb := VBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.visible = false
	root.add_child(hb); el["herobar"] = hb
	var hn := _label("Герой пророчества", "russo", 400, 15, Color.WHITE, Color("#ffc040"), Vector2.ZERO, 8)
	hn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hb.add_child(hn)
	var hhp := _bar(Color("#fff0a0"), Color("#ffb820"), Color("#6a5010"))
	hb.add_child(hhp.bar); el["herohp"] = hhp
	# --- #wave, #kills ---
	var wave := _label("", "rubik", 600, 15, Color.WHITE, Color(0, 0, 0, 0.9), Vector2(0, 1), 3)
	wave.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wave.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	wave.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	wave.offset_right = -18; wave.offset_top = 16; wave.offset_left = -18
	root.add_child(wave); el["wave"] = wave
	var kills := _label("", "rubik", 400, 14, P2, Color(0, 0, 0, 0.9), Vector2(0, 1), 3)
	kills.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	kills.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	kills.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	kills.offset_right = -18; kills.offset_top = 40; kills.offset_left = -18
	root.add_child(kills); el["kills"] = kills
	# --- #cross: кружок прицела ---
	var cross := Panel.new()
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0), Color(230 / 255.0, 200 / 255.0, 1, 0.7), 2, 9))
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.offset_left = -9; cross.offset_top = -9; cross.offset_right = 9; cross.offset_bottom = 9
	root.add_child(cross); el["cross"] = cross
	# --- .bottom: оружие, заклинания, способности ---
	var bottom := HFlowContainer.new()
	bottom.alignment = FlowContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("h_separation", 16)
	bottom.add_theme_constant_override("v_separation", 16)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.anchor_left = 0; bottom.anchor_right = 1; bottom.anchor_top = 1; bottom.anchor_bottom = 1
	bottom.offset_left = 12; bottom.offset_right = -12; bottom.offset_bottom = -12; bottom.offset_top = -12
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(bottom); el["bottom"] = bottom
	for id in ["weapons", "spells", "abilities"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bottom.add_child(row); el[id] = row
	# --- #subs: субтитры ---
	var subsBox := PanelContainer.new()
	subsBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subsBox.add_theme_stylebox_override("panel", _box(Color(14 / 255.0, 6 / 255.0, 26 / 255.0, 0.82), Color("#6a3aa8"), 1, 14, Vector4(18, 10, 18, 10)))
	var sv := VBoxContainer.new(); sv.add_theme_constant_override("separation", 0); sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subsBox.add_child(sv)
	var sb := _label("", "rubik", 700, 13, Color.WHITE)
	sb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sv.add_child(sb)
	var stx := _label("", "rubik", 400, 17, Color("#f4ecff"))
	stx.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(stx)
	root.add_child(subsBox)
	el["subs"] = subsBox; el["subsB"] = sb; el["subsT"] = stx
	subsBox.modulate.a = 0; _fade["subs"] = [0.0, 0.0, 0.25]
	# --- #toast ---
	var toastL := _label("", "russo", 400, 22, Color.WHITE, Color(P, 0.85), Vector2.ZERO, 10)
	toastL.add_theme_color_override("font_outline_color", Color("#300060"))
	toastL.add_theme_constant_override("outline_size", 3)
	toastL.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(toastL)
	el["toast"] = toastL
	toastL.modulate.a = 0; _fade["toast"] = [0.0, 0.0, 0.2]
	# --- #title: h2 + p ---
	var tb := VBoxContainer.new()
	tb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tb.add_theme_constant_override("separation", 6)
	tb.anchor_left = 0; tb.anchor_right = 1; tb.anchor_top = 0.18; tb.anchor_bottom = 0.18
	root.add_child(tb)
	var h2wrap := Control.new(); h2wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tb.add_child(h2wrap)
	# text-shadow: 0 0 22px фиолетовое свечение, 4px 4px 0 #3a0870 — копия со сдвигом под текстом
	var h2s := _label("", "russo", 400, 60, Color("#3a0870"), Color(P, 0.85), Vector2.ZERO, 22)
	h2s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h2wrap.add_child(h2s)
	var h2 := _label("", "russo", 400, 60, Color.WHITE)
	h2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h2wrap.add_child(h2)
	var tp := _label("", "rubik", 600, 18, P2, Color(0, 0, 0, 1), Vector2(0, 2), 4)
	tp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tb.add_child(tp)
	el["title"] = tb; el["titleH"] = h2; el["titleHS"] = h2s; el["titleWrap"] = h2wrap; el["titleP"] = tp
	tb.modulate.a = 0; _fade["title"] = [0.0, 0.0, 0.4]

## Слоты оружия, заклинаний и способностей (как buildDesktop в JS)
func buildDesktop() -> void:
	var wl: Control = el.get("weapons")
	if wl == null: return
	for ch in wl.get_children(): ch.queue_free()
	for ch in el.spells.get_children(): ch.queue_free()
	for ch in el.abilities.get_children(): ch.queue_free()
	var WEAPONS: Array = _const("Weapons", "WEAPONS", [])
	var SPELLS: Array = _const("Magic", "SPELLS", [])
	for i in WEAPONS.size():
		var w = WEAPONS[i]
		var s := _slot()
		s.box.add_child(_label(str(_f(w, "key", "")), "rubik", 700, 13, Color.WHITE))
		var nl := _label(str(_f(w, "name", "")), "rubik", 400, 12, Color("#cbb6e8"))
		s.box.add_child(nl); s["txt"] = [nl]
		wl.add_child(s.panel); el["w%d" % i] = s
	for i in SPELLS.size():
		var sd = SPELLS[i]
		var s := _slot()
		var nl := _label(str(_f(sd, "name", "")), "rubik", 400, 12, Color("#cbb6e8"))
		var cl := _label(str(_f(sd, "cost", "")), "rubik", 400, 12, Color("#9a80c0"))
		s.box.add_child(nl); s.box.add_child(cl); s["txt"] = [nl]
		el.spells.add_child(s.panel); el["s%d" % i] = s
	var ab := [["skill", "Пробел", "Приём оружия"], ["dash", "Shift", "Тёмный рывок"], ["roar", "F", "Рык"], ["rage", "R", "Ярость"], ["clap", "Z", "Хлопок"], ["big", "ЛКМ+ПКМ", "Мощная магия"], ["barrier", "E", "Щит"], ["rune", "H", "Руна (рисовать)"]]
	for a in ab:
		el["ab-" + a[0]] = _ability(a[1], a[2])
		el.abilities.add_child(el["ab-" + a[0]].panel)

## .slot: рамка 2px, скругление 10, отступы 5/8, промежуток 6
func _slot() -> Dictionary:
	var st := _box(Color(20 / 255.0, 8 / 255.0, 36 / 255.0, 0.8), Color("#4a2a70"), 2, 10, Vector4(8, 5, 8, 5))
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", st)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(hb)
	return {"panel": p, "box": hb, "style": st, "state": ""}

## .ab: 74×54, клавиша, название и тень перезарядки снизу (em)
func _ability(key: String, nm: String) -> Dictionary:
	var st := _box(Color(20 / 255.0, 8 / 255.0, 36 / 255.0, 0.85), Color("#4a2a70"), 2, 10)
	var p := Panel.new()
	p.custom_minimum_size = Vector2(74, 54)
	p.clip_contents = true
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", st)
	var kb := _label(key, "rubik", 700, 12, Color.WHITE)
	kb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kb.position = Vector2(2, 4); kb.size = Vector2(70, 16)
	p.add_child(kb)
	var sp := _label(nm, "rubik", 400, 11, Color("#cbb6e8"))
	sp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sp.add_theme_constant_override("line_spacing", -2)
	sp.position = Vector2(4, 19); sp.size = Vector2(66, 30)
	p.add_child(sp)
	var em := ColorRect.new()
	em.color = Color(0, 0, 0, 0.65)
	em.mouse_filter = Control.MOUSE_FILTER_IGNORE
	em.position = Vector2(2, 52); em.size = Vector2(70, 0)
	p.add_child(em)
	return {"panel": p, "style": st, "em": em, "span": sp, "ready": false, "active": false}

func _slotState(s: Dictionary, on: bool, onL := false, low := false) -> void:
	var key := "%s%s%s" % [on, onL, low]
	if s.state == key: return
	s.state = key
	var st: StyleBoxFlat = s.style
	if on and onL:
		st.bg_color = Color(70 / 255.0, 65 / 255.0, 185 / 255.0, 0.78); st.border_color = Color("#60c8ff")
	elif onL:
		st.bg_color = Color(30 / 255.0, 90 / 255.0, 170 / 255.0, 0.7); st.border_color = Color("#60c8ff")
	elif on:
		st.bg_color = Color(110 / 255.0, 40 / 255.0, 200 / 255.0, 0.75); st.border_color = Color("#e2b8ff")
	else:
		st.bg_color = Color(20 / 255.0, 8 / 255.0, 36 / 255.0, 0.8); st.border_color = Color("#4a2a70")
	for l in s.get("txt", []): (l as Label).add_theme_color_override("font_color", Color.WHITE if (on or onL) else Color("#cbb6e8"))
	(s.panel as Control).modulate.a = 0.5 if low else 1.0

func _abState(a: Dictionary, f: float, ready: bool, active: bool) -> void:
	var em: ColorRect = a.em
	var h := 50.0 * clampf(round(f * 100.0) / 100.0, 0.0, 1.0)
	em.position = Vector2(2, 52 - h); em.size = Vector2(70, h)
	if a.ready == ready and a.active == active: return
	a.ready = ready; a.active = active
	var st: StyleBoxFlat = a.style
	st.border_color = Color("#ff70d0") if active else (Color("#b35cff") if ready else Color("#4a2a70"))
	st.shadow_color = Color("#ff70d0") if active else Color(0, 0, 0, 0)
	st.shadow_size = 12 if active else 0

func _show(id: String, on: bool) -> void:
	if _fade.has(id): _fade[id][1] = 1.0 if on else 0.0

# =====================================================================
# Общий интерфейс (как в JS)
# =====================================================================
func toast(t) -> void:
	bannerState.toast = str(t); toastT = 1.6
	var l: Label = el.get("toast")
	if l: l.text = str(t); _show("toast", true)
	bannerDirty = true

func title(t, sub = "", dur := 3.0) -> void:
	bannerState.title = str(t); bannerState.sub = str(sub); titleT = dur; bannerDirty = true
	if el.has("titleH"):
		el.titleH.text = str(t); el.titleHS.text = str(t)
		el.titleP.text = str(sub); el.titleP.visible = str(sub) != ""
		_show("title", true)

func say(speaker, text, dur := 3.2) -> void: subs.append({"speaker": str(speaker), "text": str(text), "dur": dur})

func clearSubs() -> void:
	subs.clear(); subT = 0; showSub(null)

func showSub(s) -> void:
	bannerState.speaker = s.speaker if s else ""; bannerState.text = s.text if s else ""; bannerDirty = true
	if not el.has("subs"): return
	if not s: _show("subs", false); return
	var b: Label = el.subsB
	b.text = s.speaker
	var sp: String = s.speaker
	b.add_theme_color_override("font_color", Color("#d090ff") if sp == ME else (Color("#ffd860") if sp.begins_with("Герой") else Color.WHITE))
	el.subsT.text = s.text
	_show("subs", true)
	_layoutSubs()

func update(dt: float) -> void:
	var g = game
	var p = g.player
	if toastT > 0:
		toastT -= dt
		if toastT <= 0: _show("toast", false); bannerState.toast = ""; bannerDirty = true
	if titleT > 0:
		titleT -= dt
		if titleT <= 0: _show("title", false); bannerState.title = ""; bannerDirty = true
	if subT > 0:
		subT -= dt
		if subT <= 0: showSub(null)
	if subT <= 0 and subs.size():
		var s = subs.pop_front(); subT = s.dur; showSub(s)
	_fades(dt)
	if not g.vr:
		layer.visible = bool(g.running)  # body.playing и не in-vr
		if layer.visible: updateDesktop(p)
		banner.visible = false
	else:
		layer.visible = false
		vrTick -= dt
		if vrTick <= 0: vrTick = 0.12; drawWrist(p)
		if bannerDirty: bannerDirty = false; drawBanner()
		# баннер мягко следует за взглядом
		var cx := T3.world_xf(g.camera)
		var target := cx * Vector3(0, -0.15, -1.6)
		var k := minf(1.0, dt * 3)
		banner.position = banner.position.lerp(target, k)
		banner.quaternion = banner.quaternion.slerp(cx.basis.get_rotation_quaternion(), k)
		var st := bannerState
		var vc = _f(g, "vrControls")
		var boardOn: bool = vc != null and vc.board.mesh.visible
		banner.visible = (st.title != "" or st.text != "" or st.toast != "") and not boardOn

func _fades(dt: float) -> void:
	for id in _fade:
		var f: Array = _fade[id]
		if f[0] == f[1]: continue
		var step: float = dt / f[2]
		f[0] = minf(f[1], f[0] + step) if f[1] > f[0] else maxf(f[1], f[0] - step)
		(el[id] as Control).modulate.a = f[0]

func _layoutSubs() -> void:
	var vs := root.get_viewport_rect().size if root.is_inside_tree() else Vector2(1280, 720)
	var box: PanelContainer = el.subs
	var maxw := minf(760.0, vs.x * 0.92)
	var t: Label = el.subsT
	var f: Font = t.get_theme_font("font")
	var tw := f.get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var bw := f.get_string_size(el.subsB.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var inner := minf(maxf(tw, bw) + 2.0, maxw - 36)
	t.custom_minimum_size.x = inner
	box.size = Vector2.ZERO
	box.reset_size()
	var sz := box.get_combined_minimum_size()
	box.size = sz
	box.position = Vector2((vs.x - sz.x) / 2.0, vs.y - 150 - sz.y)

func updateDesktop(p) -> void:
	var vs := root.get_viewport_rect().size
	var WEAPONS: Array = _const("Weapons", "WEAPONS", [])
	var SPELLS: Array = _const("Magic", "SPELLS", [])
	var SKILLS: Dictionary = _const("Magic", "SKILLS", {})
	# раскладка, зависящая от ширины окна (min(...vw) из CSS)
	var bw := minf(360.0, vs.x * 0.42)
	el.bars.custom_minimum_size.x = bw; el.bars.size.x = bw
	var hw := minf(460.0, vs.x * 0.5)
	el.herobar.custom_minimum_size.x = hw; el.herobar.size.x = hw
	el.herobar.position = Vector2((vs.x - hw) / 2.0, 16)
	var h2size := int(clampf(vs.x * 0.06, 34, 60))
	if el.titleH.get_theme_font_size("font_size") != h2size:
		el.titleH.add_theme_font_size_override("font_size", h2size); el.titleHS.add_theme_font_size_override("font_size", h2size)
	var wrap: Control = el.titleWrap
	wrap.custom_minimum_size = Vector2(vs.x, h2size * 1.2)
	el.titleH.position = Vector2.ZERO; el.titleH.size = wrap.custom_minimum_size
	el.titleHS.position = Vector2(4, 4); el.titleHS.size = wrap.custom_minimum_size
	el.title.position = Vector2(0, vs.y * 0.18); el.title.size.x = vs.x
	var tl: Label = el.toast
	tl.reset_size()
	var ts := tl.get_combined_minimum_size()
	tl.size = ts; tl.position = Vector2((vs.x - ts.x) / 2.0, vs.y * 0.4)
	if el.subs.modulate.a > 0: _layoutSubs()
	# полоски
	_setBar(el.hpbar, float(p.hp) / float(p.maxHp))
	el.hptext.text = "%d / %d" % [ceili(p.hp), int(p.maxHp)]
	_setBar(el.mpbar, float(p.mana) / float(p.maxMana))
	var inHand := [p.weaponIn("R"), p.weaponIn("L")]
	var ids := []
	for d in inHand: if d != null: ids.append(_f(d, "id"))
	for i in WEAPONS.size():
		if el.has("w%d" % i): _slotState(el["w%d" % i], ids.has(_f(WEAPONS[i], "id")) and not p.broken)
	for i in SPELLS.size():
		if not el.has("s%d" % i): continue
		_slotState(el["s%d" % i], i == p.H.R.spellIdx, i == p.H.L.spellIdx, p.mana < float(_f(SPELLS[i], "cost", 0)))
	for k in ["skill", "dash", "roar", "rage", "clap", "big"]:
		var f: float = float(p.cd[k]) / float(p.cdMax[k])
		var a: Dictionary = el["ab-" + k]
		_abState(a, f, f <= 0, a.active)
	var wd = inHand[0] if inHand[0] != null else inHand[1]
	el["ab-skill"].span.text = str(SKILLS.get(_f(wd, "id"), "Приём оружия")) if wd != null else "Приём оружия"
	var bar: Dictionary = el["ab-barrier"]
	_abState(bar, 0.0, bar.ready, bool(p.H.R.shieldOn or p.H.L.shieldOn))
	var rg: Dictionary = el["ab-rage"]
	_abState(rg, float(p.cd.rage) / float(p.cdMax.rage), rg.ready, p.rageT > 0)
	var g = game
	var wl = _f(g, "waveLabel", "")
	el.wave.text = str(wl) if wl else ""
	el.kills.text = "Повержено: %d" % int(g.stats.kills)
	for id in ["wave", "kills"]:   # right: 18px
		var lb: Label = el[id]
		var sz := lb.get_combined_minimum_size()
		lb.size = sz; lb.position = Vector2(vs.x - 18 - sz.x, 16 if id == "wave" else 40)
	var hero = _f(g, "hero")
	if hero != null and hero.state != "intro":
		el.herobar.visible = true
		el.herobar.reset_size()
		_setBar(el.herohp, float(hero.hp) / float(hero.maxHp))
	else: el.herobar.visible = false

# =====================================================================
# VR: холсты
# =====================================================================
func drawWrist(p) -> void:
	var c: Ctx2D = wristCanvas.getContext("2d")
	var W := 512; var H := 300
	c.clearRect(0, 0, W, H)
	c.fillStyle = "rgba(20,8,36,0.85)"; c.beginPath(); c.roundRect(4, 4, W - 8, H - 8, 24); c.fill()
	c.strokeStyle = "#b070ff"; c.lineWidth = 4; c.stroke()
	var bar := func(y: float, f: float, col: String, label: String) -> void:
		c.fillStyle = "#2a1a3a"; c.fillRect(24, y, W - 48, 34)
		c.fillStyle = col; c.fillRect(24, y, (W - 48) * maxf(0, f), 34)
		c.fillStyle = "#fff"; c.font = "bold 24px sans-serif"; c.fillText(label, 34, y + 26)
	bar.call(20.0, float(p.hp) / float(p.maxHp), "#d0306a", "HP %d" % ceili(p.hp))
	bar.call(62.0, float(p.mana) / float(p.maxMana), "#8040ff", "Мана %d" % floori(p.mana))
	var g = game
	var C = _f(g, "court")
	if C != null and C.active:
		c.textAlign = "right"; c.font = "bold 22px sans-serif"; c.fillStyle = "#ffe080"
		c.fillText(C.wristText(), W - 34, 46); c.textAlign = "left"
	elif g.state == "home":
		c.textAlign = "right"; c.font = "bold 22px sans-serif"; c.fillStyle = "#ffe080"
		var gt: float = g.gateT
		var txt := ""
		if gt == INF or g.waveIdx >= g.wavesTotal - 1: txt = "ворота: рычаг"
		else:
			var t := int(maxf(0, ceilf(gt)))
			txt = "ворота %d:%02d" % [t / 60, t % 60]
		c.fillText(txt, W - 34, 46); c.textAlign = "left"
	c.font = "bold 28px sans-serif"; c.fillStyle = "#e8d0ff"
	var wn := func(h: String) -> String:
		var d = p.weaponIn(h)
		return str(_f(d, "name", "")) if d != null else "пусто"
	fitText(c, "Оружие разбито" if p.broken else "Л: %s · П: %s" % [wn.call("L"), wn.call("R")], 24, 132, W - 48, "bold %dpx sans-serif", 24)
	c.fillStyle = "#c890ff"
	var spL = p.spell("L"); var spR = p.spell("R")
	fitText(c, "✦Л %s" % _f(spL, "name", ""), 24, 164, 238, "bold %dpx sans-serif", 24)
	fitText(c, "✦П %s" % _f(spR, "name", ""), 270, 164, 218, "bold %dpx sans-serif", 24)
	c.fillStyle = "#9a80c0"
	var FINGER: Dictionary = _const("Magic", "FINGER", {})
	fitText(c, "☝ %s" % _f(FINGER.get(_f(spL, "finger", "")), "name", ""), 24, 188, 238, "%dpx sans-serif", 18)
	fitText(c, "☝ %s" % _f(FINGER.get(_f(spR, "finger", "")), "name", ""), 270, 188, 218, "%dpx sans-serif", 18)
	var ab := [["skill", "Приём"], ["dash", "Рывок"], ["roar", "Рык"], ["rage", "Ярость"]]
	for i in ab.size():
		var k: String = ab[i][0]
		var x := 24 + i * 118
		var f: float = float(p.cd[k]) / float(p.cdMax[k])
		c.fillStyle = "#7a30d0" if f <= 0 else "#3a2a4a"; c.fillRect(x, 200, 108, 70)
		c.fillStyle = "rgba(0,0,0,0.5)"; c.fillRect(x, 200, 108, 70 * f)
		c.fillStyle = "#fff"; c.font = "bold 22px sans-serif"; c.fillText(ab[i][1], x + 8, 242)
	wristCanvas.update()

## fillText с подбором размера шрифта под ширину (Ctx2D игнорирует maxWidth; Rubik шире
## браузерного sans-serif, и в JS-раскладке строки запястья налезали друг на друга)
static func fitText(c: Ctx2D, t: String, x: float, y: float, maxW: float, fontFmt: String, size: int) -> void:
	c.font = fontFmt % size
	while size > 12 and c.measureText(t).width > maxW:
		size -= 1; c.font = fontFmt % size
	c.fillText(t, x, y)

func drawBanner() -> void:
	var c: Ctx2D = bannerCanvas.getContext("2d")
	var W := 1024; var H := 320
	var st := bannerState
	c.clearRect(0, 0, W, H)
	c.textAlign = "center"
	var shadowText := func(t: String, y: float, font: String, col: String) -> void:
		c.font = font; c.lineWidth = 10; c.strokeStyle = "#1a0830"; c.strokeText(t, W / 2.0, y, W - 40); c.fillStyle = col; c.fillText(t, W / 2.0, y, W - 40)
	if st.title != "":
		shadowText.call(st.title, 90.0, "bold 72px sans-serif", "#f0d0ff")
		if st.sub != "": shadowText.call(st.sub, 140.0, "bold 34px sans-serif", "#d8b8ff")
	elif st.toast != "": shadowText.call(st.toast, 110.0, "bold 44px sans-serif", "#e8c8ff")
	if st.text != "":
		c.fillStyle = "rgba(16,6,30,0.8)"; c.beginPath(); c.roundRect(40, 180, W - 80, 128, 20); c.fill()
		var spk: String = st.speaker
		c.font = "bold 30px sans-serif"; c.fillStyle = "#d090ff" if spk == ME else ("#ffe070" if spk.begins_with("Герой") else "#ffffff")
		c.fillText(spk, W / 2.0, 220)
		c.font = "32px sans-serif"; c.fillStyle = "#fff"
		var words: PackedStringArray = st.text.split(" ")
		var line := ""
		var lines := []
		for w in words:
			var t := line + " " + w if line != "" else w
			if c.measureText(t).width > W - 120: lines.append(line); line = w
			else: line = t
		lines.append(line)
		for i in mini(2, lines.size()): c.fillText(lines[i], W / 2.0, 262 + i * 36)
	bannerCanvas.update()
