## Порт creatures.js. Существа подземелья (CC0, Quaternius: Easy Enemy Pack и Ultimate Animated
## Animal Pack): волк, паук, гигантская крыса и оса. Скелетная анимация через AnimationPlayer
## (в ручном режиме: advance(dt) = mixer.update(dt)).
## GLB лежат в res://assets/creatures/{id}.glb (импортированы Godot как PackedScene).
class_name Creatures
extends RefCounted

static var SRC := {}
static var _boxes := {} # id -> AABB модели в позе покоя (кэш)
const CLIPS := {
	"wolf": {"walk": "Gallop", "idle": "Idle", "attack": "Attack", "death": "Death", "color": 0x6b6d67},
	"spider": {"walk": "Spider_Walk", "idle": "Spider_Idle", "attack": "Spider_Attack", "death": "Spider_Death", "color": 0x3a3a3a},
	"rat": {"walk": "Rat_Run", "idle": "Rat_Run", "attack": "Rat_Attack", "death": "Rat_Death", "color": 0x5f575b},
	"wasp": {"walk": "Wasp_Flying", "idle": "Wasp_Flying", "attack": "Wasp_Attack", "death": "Wasp_Death", "color": 0x303030, "yaw": -PI / 2},
}
static var creaturesReady := false
static var _tried := false

## Синхронная загрузка (в JS — Promise). Можно не вызывать: hasCreature/buildCreature загрузят сами.
static func loadCreatures() -> bool:
	_tried = true
	for id in CLIPS:
		if SRC.has(id): continue
		var path := "res://assets/creatures/%s.glb" % id
		if ResourceLoader.exists(path):
			var ps = load(path)
			if ps is PackedScene: SRC[id] = ps
			else: push_warning("creature %s: не удалось загрузить" % id)
	creaturesReady = SRC.size() > 0
	return creaturesReady

static func hasCreature(id) -> bool:
	if not _tried: loadCreatures()
	return SRC.has(id)

## Как mat.emissive.setRGB из JS: ch.mat.emissive = Color(r, g, b) красит все материалы существа
class CreatureMat extends RefCounted:
	var mats := []
	var _e := Color(0, 0, 0)
	var emissive: Color:
		get: return _e
		set(v):
			_e = v
			for m in mats: m.emissive = Color(v.r * 0.8, v.g * 0.3, v.b * 0.8)

class CreatureCh extends Characters.Ch:
	var model: Node3D
	var ap: AnimationPlayer
	var act := {} # короткое имя клипа -> полное имя анимации
	var cur := ""
	var C: Dictionary
	var baseY := 0.0 # -box.min.y * k
	var phase := 0.0

	func play(name: String, once := false, fade := 0.15) -> void:
		if ap == null or not act.has(name) or name == cur: return
		var full: String = act[name]
		var anim := ap.get_animation(full)
		if anim: anim.loop_mode = Animation.LOOP_NONE if once else Animation.LOOP_LINEAR
		ap.play(full, fade if cur != "" else 0.0)
		cur = name

	# st: состояние анимации врага (attack 0..1, walkAmp, dead)
	func tick(dt: float, st, dead := false) -> void:
		var atk: float = float(st.get("attack", 0.0)) if st.get("attack") != null else 0.0
		var wamp: float = float(st.get("walkAmp", 0.0)) if st.get("walkAmp") != null else 0.0
		if dead: play(C.death, true, 0.1)
		elif atk > 0: play(C.attack, false, 0.08)
		elif wamp > 0.25: play(C.walk)
		else: play(C.idle)
		if ap and cur != "":
			ap.speed_scale = 1.2 if dead else (1.4 if atk > 0 else (0.6 + wamp * 0.9 if wamp > 0.25 else 1.0))
		if ap: ap.advance(dt)
		if fly and not dead:
			phase += dt; model.position.y = baseY + fly + sin(phase * 3) * 0.08
		if fly and dead: model.position.y = maxf(baseY, model.position.y - dt * 3)

## Габариты в позе покоя с учётом скиннинга (как applyBoneTransform в JS), каждая 3-я вершина.
static func _measure(model: Node3D) -> AABB:
	var box := AABB(); var first := true
	for mi0 in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = mi0
		var m: Mesh = mi.mesh
		if m == null: continue
		var xf := T3.world_xf(mi)
		var sk: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.skin else null
		var binds := [] # индекс бинда -> мировая матрица кости * bind pose
		if sk:
			var sxf := T3.world_xf(sk)
			for b in mi.skin.get_bind_count():
				var bone := mi.skin.get_bind_bone(b)
				if bone < 0: bone = sk.find_bone(mi.skin.get_bind_name(b))
				binds.append(sxf * sk.get_bone_global_pose(maxi(bone, 0)) * mi.skin.get_bind_pose(b))
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones = arr[Mesh.ARRAY_BONES]; var wts = arr[Mesh.ARRAY_WEIGHTS]
			var skinned: bool = sk != null and bones != null and wts != null and bones.size() > 0
			var nb: int = (bones.size() / pos.size()) if skinned else 0
			for i in range(0, pos.size(), 3):
				var v: Vector3
				if skinned:
					v = Vector3.ZERO; var wsum := 0.0
					for j in nb:
						var w: float = wts[i * nb + j]
						if w <= 0: continue
						v += (binds[bones[i * nb + j]] * pos[i]) * w; wsum += w
					if wsum <= 0: v = xf * pos[i]
					elif wsum != 1.0: v /= wsum
				else: v = xf * pos[i]
				if not v.is_finite(): continue
				if first: box = AABB(v, Vector3.ZERO); first = false
				else: box = box.expand(v)
	return box

## размер: len — длина (или размах) в единицах модели персонажа (рост авантюриста 1.3)
static func buildCreature(id: String, len: float, fly := 0.0) -> CreatureCh:
	if not hasCreature(id): return null
	var C: Dictionary = CLIPS[id]
	var model: Node3D = SRC[id].instantiate()
	if not _boxes.has(id): _boxes[id] = _measure(model)
	var box: AABB = _boxes[id]
	var size := box.size
	var k := len / maxf(size.x, size.z)
	model.scale *= k
	model.position.y = -box.position.y * k
	var mats := []
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = mi.mesh
		if m == null: continue
		for s in m.get_surface_count():
			var m0: Material = mi.get_surface_override_material(s)
			if m0 == null: m0 = m.surface_get_material(s)
			var c := Color(1, 1, 1)
			if m0 is BaseMaterial3D: c = (m0 as BaseMaterial3D).albedo_color.srgb_to_linear()
			var tm := ToonMat.new({"color": c})
			if m0 and m0.resource_name.to_lower().contains("eye"): tm.color = T3.col(0x200010)
			mi.set_surface_override_material(s, tm); mats.append(tm)
		mi.extra_cull_margin = 16000.0 # frustumCulled = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ch := CreatureCh.new()
	var root := G3.new(); var body := G3.new(); root.add_child(body); body.add_child(model)
	model.rotation_order = EULER_ORDER_XYZ
	model.rotation.y = C.get("yaw", 0.0)
	if fly: model.position.y += fly
	var ap: AnimationPlayer = null
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	if aps.size(): ap = aps[0]
	ch.model = model; ch.ap = ap; ch.C = C; ch.baseY = -box.position.y * k
	if ap:
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for full in ap.get_animation_list():
			var s: String = full
			var bar := s.rfind("|")
			ch.act[s.substr(bar + 1) if bar >= 0 else s] = s
	ch.play(C.idle)
	var shadow := Characters._shadow(len * 0.4)
	root.add_child(shadow)
	var cm := CreatureMat.new(); cm.mats = mats
	ch.root = root; ch.body = body; ch.parts = {}; ch.mat = cm; ch.face = null; ch.shadow = shadow
	ch.variant = id; ch.creature = id; ch.color = C.color; ch.top = fly + size.y * k; ch.len = len; ch.fly = fly; ch.mats = mats
	ch.race = ""
	return ch
