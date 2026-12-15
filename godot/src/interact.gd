## Касаемые предметы в мире: печати выбора на приёме, провинции на карте, кровать.
## В шлеме — коснуться рукой и задержать её на миг (dwell), на компьютере — посмотреть и нажать Enter / O.
class_name Interact
extends RefCounted

const DWELL := 0.28        # сколько держать руку на предмете, сек
const GAZE_COS := 0.975    # конус взгляда на компьютере (~13°)
const GAZE_DIST := 4.5

var game
var items: Array = []      # {node, r, cb, on: Callable|null, dwell, hover, base: Vector3, cool}
var hovered = null         # предмет под взглядом (только режим без шлема)

func _init(g) -> void:
	game = g

## node — узел в мире (его центр — точка касания); r — радиус касания; cb() — действие.
## opts.on — Callable() -> bool, активен ли предмет сейчас.
func add(node: Node3D, r: float, cb: Callable, opts := {}) -> Dictionary:
	var it := {"node": node, "r": r, "cb": cb, "on": opts.get("on"), "dwell": 0.0, "hover": 0.0, "base": node.scale, "cool": 0.0, "pulse": opts.get("pulse", true)}
	items.append(it)
	return it

func remove(it) -> void:
	if it == null: return
	items.erase(it)
	if is_instance_valid(it.node): it.node.scale = it.base

func clear_where(pred: Callable) -> void:
	for it in items.duplicate():
		if pred.call(it): remove(it)

func _active(it: Dictionary) -> bool:
	if not is_instance_valid(it.node) or not it.node.is_inside_tree() or not it.node.is_visible_in_tree(): return false
	var on = it.on
	return on == null or bool((on as Callable).call())

func _fire(it: Dictionary) -> void:
	it.cool = 0.8; it.dwell = 0.0
	game.sfx.pop()
	game.fx.particles.burst(T3.world_pos(it.node), 14, Toon.PURPLE_HOT, 1.8, 0.08, 0.35, {"star": true})
	(it.cb as Callable).call()

func update(dt: float) -> void:
	var g = game
	hovered = null
	if not g.vr:
		hovered = _gazed()
	for it in items.duplicate():
		if not items.has(it): continue
		it.cool -= dt
		var act := _active(it)
		var touching := false
		var hand := ""
		if act and g.vr and it.cool <= 0:
			var p := T3.world_pos(it.node)
			for h in ["R", "L"]:
				var H = g.player.H[h]
				if H.hold == null: continue
				if T3.world_pos(H.hold).distance_to(p) < it.r:
					touching = true; hand = h; break
		if touching:
			if it.dwell <= 0: g.haptic(hand, 0.25, 30)
			it.dwell += dt
			if it.dwell >= DWELL:
				g.haptic(hand, 0.7, 70)
				_fire(it)
				continue
		else:
			it.dwell = maxf(0.0, it.dwell - dt * 2)
		var want := 1.0 if (touching or (hovered == it)) else 0.0
		it.hover += (want - it.hover) * minf(1.0, dt * 12)
		if is_instance_valid(it.node):
			var pulse := (0.03 * sin(g.time * 4)) if (act and it.pulse) else 0.0
			it.node.scale = it.base * (1.0 + it.hover * 0.12 + pulse + it.dwell * 0.3)

func _gazed():
	var g = game
	var cam: Node3D = g.camera
	var o := T3.world_pos(cam)
	var f := -T3.world_xf(cam).basis.z.normalized()
	var best = null
	var bestC := GAZE_COS
	for it in items:
		if not _active(it): continue
		var to := T3.world_pos(it.node) - o
		var d := to.length()
		if d > GAZE_DIST or d < 0.05: continue
		var c := f.dot(to / d)
		if c > bestC: bestC = c; best = it
	return best

## клавиша «использовать» без шлема: true, если сработал предмет под взглядом
func use() -> bool:
	var it = _gazed()
	if it == null or it.cool > 0: return false
	_fire(it)
	return true
