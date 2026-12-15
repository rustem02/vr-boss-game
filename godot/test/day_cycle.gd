## Прогон дня Владыки без шлема: приём -> выборы печатями -> налёт -> совет -> набег -> ночь -> утро;
## затем 5-й день (заговор) и 7-й день (осада и Чемпион).
## Запуск: Godot --headless --path . -s test/day_cycle.gd  (или без --headless, чтобы сохранить снимки)
extends SceneTree

var g
var t := 0.0
var step := 0
var shots := false
var log := []

func _initialize() -> void:
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	shots = DisplayServer.get_name() != "headless"

func say(s) -> void:
	print("[day] ", s)

func shot(n: String) -> void:
	if not shots: return
	await RenderingServer.frame_post_draw
	var dir := "user://shots"
	DirAccess.make_dir_recursive_absolute(dir)
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
	say("shot " + n)

func killAll(envoysToo := false) -> void:
	for e in g.enemies:
		if e.dead: continue
		if e.userData.has("envoy") and not envoysToo: continue
		g.hitEnemy(e, 999, Vector3(0, 0, -1), 3, {"src": "melee", "heavy": true})

func pickSeal(i: int) -> void:
	var S: Array = g.court.seals
	if i < S.size(): (S[i].it.cb as Callable).call()
	else: say("НЕТ ПЕЧАТИ %d (всего %d)" % [i, S.size()])

func R(): return g.court.realm

func _process(d: float) -> bool:
	t += d
	var C = g.court if g else null
	match step:
		0:
			if t > 1.0:
				step = 1
				C.realm.reset()
				g.begin()
				say("begin state=%s phase=%s day=%d" % [g.state, C.phase, R().day])
				shot("d0_morning")
		1:
			if t > 2.5:
				step = 2
				g.castle.pullLever("key")
				say("lever -> state=%s phase=%s queue=%s" % [g.state, C.phase, str(C.queue)])
		2:
			# обрабатываем посетителей по мере появления
			if C.phase == "council":
				step = 3; t = 0
				say("приём окончен. %s" % R().summary())
				say("лог дня: %s" % str(R().log))
				return false
			if g.state == "wave":
				if int(t * 10) % 10 == 0: killAll()
			elif C.cur != null and C.cur.stage == "choose":
				var n: int = C.seals.size()
				var k: String = C.cur.kind
				var pick := randi() % n
				say("визит %s: печатей %d, выбор %d" % [k, n, pick])
				if t > 0: shot("d1_" + k)
				pickSeal(pick)
			if t > 240: say("ТАЙМАУТ приёма"); step = 99
		3:
			if t > 1.0:
				step = 4
				g.court.order("marsh"); g.court.order("farms")
				say("приказы: %s минионы=%d" % [str(R().orders), R().minions])
				shot("d2_council_table")
				g.castle.lever.pulled = false
				g.castle.pullLever("key")
				say("после рычага phase=%s state=%s" % [C.phase, g.state])
		4:
			if t > 2.0:
				step = 5; t = 0
				C.sleep()
		5:
			if t > 3.0:
				step = 6; t = 0
				say("утро: day=%d phase=%s" % [R().day, C.phase])
				for s in R().report: say("  доклад: " + str(s))
				say("  " + R().summary())
				# прыжок к 5-му дню: заговор
				R().day = 5
				C.setPhase("morning")
				g.castle.pullLever("key")
				say("день 5 очередь: %s" % str(C.queue))
		6:
			if C.phase == "council":
				step = 7; t = 0
				say("день 5 окончен. %s" % R().summary())
				say("лог: %s" % str(R().log))
				return false
			if g.state == "wave":
				killAll()
			elif C.cur != null and C.cur.stage == "choose":
				pickSeal(randi() % C.seals.size())
			if t > 240: say("ТАЙМАУТ дня 5"); step = 99
		7:
			if t > 1.0:
				step = 8; t = 0
				R().day = 7
				C.setPhase("morning")
				g.castle.pullLever("key")
				say("день 7: phase=%s" % C.phase)
		8:
			if g.state == "wave": killAll()
			if g.state == "champion" and g.hero:
				if int(t * 4) % 4 == 0:
					shot("d3_champion")
					g.hitEnemy(g.hero, 120, Vector3(0, 0, -1), 3, {"src": "melee"})
			if C.phase == "night":
				step = 9; t = 0
				say("осада отбита: owned=%s heroes=%d" % [str(R().owned), R().stats.heroes])
				say("  " + R().summary())
			if t > 300: say("ТАЙМАУТ осады state=%s" % g.state); step = 99
		9:
			if t > 1.0:
				C.sleep(); step = 10; t = 0
		10:
			if t > 3.0:
				say("неделя 2: day=%d week=%d phase=%s" % [R().day, R().week(), C.phase])
				R().reset()
				say("ГОТОВО")
				quit()
				step = 100
		99:
			say("ОШИБКА: застряли. state=%s phase=%s" % [g.state, C.phase])
			quit(1); step = 100
	return false
