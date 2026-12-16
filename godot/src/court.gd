## День Владыки Тьмы: фазы (утро → приём → совет → ночь), посетители и печати выбора,
## тактический стол с набегами, ночные итоги и осада 7-го дня с Чемпионом недели.
## Все решения принимаются руками: коснуться печати, воткнуть кинжал в карту, лечь в кровать.
## Любого посетителя можно просто убить — у этого тоже есть последствия.
class_name Court
extends RefCounted

const BUTLER := "Скелет-дворецкий"
const TABLE_POS := Vector3(0, 0, -0.6)   # стол войны — в центре Зала совета, в рунном круге (координаты комнаты)
const MAP_W := 1.9                          # карта на круглой столешнице (радиус 1.25)
const MAP_H := 1.24
const MAP_Y := 0.992
const CHAMPIONS := ["сэр Алдрик Светлый", "архиепископ Валериан", "генерал Бранд Железный", "леди Сельвина Клинок", "паладин Орен Неукротимый"]
const TONES := {"good": 0xffc840, "dark": 0xff3050, "calm": 0x70d0ff, "gold": 0xffe070}

## посетители приёма: who — внешность (тип персонажа, модель, раса), choices — печати
const VISITORS := {
	"orcs": {
		"speaker": "Орки-командиры", "announce": "Сир, Грок и Бугай опять делят добычу.",
		"who": [{"type": "warrior", "model": "barb_a", "race": "orc", "name": "Грок"}, {"type": "warrior", "model": "barb_b", "race": "orc", "name": "Бугай"}],
		"line": "Владыка! Мы взяли обоз вместе, а этот хряк хочет всё себе! Рассуди!",
		"choices": [["Добыча — Гроку", "good"], ["Добыча — Бугаю", "good"], ["Пусть дерутся!", "dark"]],
	},
	"baron": {
		"speaker": "Барон фон Грюнвальд", "announce": "Сир, барон из приграничья. Трясётся, но пришёл.",
		"who": [{"type": "warrior", "model": "q_adv_m", "race": "human", "unarmed": true}],
		"line": "Ваше Тёмнейшество… Мои поля горят третью неделю. Я буду платить дань — только пусть ваши гоблины обходят мои земли.",
		"choices": [["Принять дань", "gold"], ["Отказать", "dark"]],
	},
	"peasants": {
		"speaker": "Беглые крестьяне", "announce": "Сир, у ворот оборванцы. Говорят, бегут от короля.",
		"who": [{"type": "warrior", "model": "rogue_h", "race": "human", "unarmed": true}, {"type": "archer", "model": "q_medieval", "race": "human", "unarmed": true}],
		"line": "Господин… В королевстве голод, король забрал последнее. Мы будем служить, только дайте кров.",
		"choices": [["В слуги", "good"], ["В темницу", "dark"], ["Отпустить", "calm"]],
	},
	"cultist": {
		"speaker": "Культист Пепельного Круга", "announce": "Сир, ваши поклонники. Опять с дарами.",
		"who": [{"type": "mage", "model": "mage_b", "race": "human", "unarmed": true}],
		"line": "О Владыка Бездны! Мы принесли тебе души неверных. Позволь нам и дальше молиться тебе!",
		"choices": [["Принять дар", "good"], ["Потребовать больше", "dark"], ["Прогнать", "calm"]],
	},
	"spy": {
		"speaker": "Шпион", "announce": "Сир, какой-то коротышка. Говорит, у него товар.",
		"who": [{"type": "warrior", "model": "rogue_h", "race": "halfling", "unarmed": true}],
		"line": "Пст. Знаю, где войско короля разобьёт лагерь перед осадой. Сто золотых — и карта ваша.",
		"choices": [["Заплатить 100", "gold"], ["Казнить", "dark"], ["Прогнать", "calm"]],
	},
	"herald": {
		"speaker": "Глашатай короля", "announce": "Сир, гонец с королевской печатью. Наглый.",
		"who": [{"type": "warrior", "model": "knight_a", "race": "human", "unarmed": true}],
		"line": "Его Величество повелевает: сложи оружие, распусти орды — и тебе сохранят жизнь!",
		"choices": [["Порвать ультиматум", "dark"], ["Казнить гонца", "dark"], ["«Я подумаю»", "calm"]],
	},
	"merc": {
		"speaker": "Гном-наёмник", "announce": "Сир, гном с топором. Ищет работу.",
		"who": [{"type": "warrior", "model": "barb_b", "race": "dwarf"}],
		"line": "Слыхал, тут платят. Я и мои парни — пятеро топоров. Шестьдесят золотых, и мы твои.",
		"choices": [["Нанять за 60", "gold"], ["Отказать", "calm"]],
	},
}

var game
var realm: Realm
var active := false
var phase := "morning"
var queue: Array = []
var cur = null              # событие приёма: {kind, def, envoys, stage, t}
var nextT := -1.0
var fight = null            # {kind: raid|plot|siege, gold0, souls0}
var siegeWaves: Array = []
var siegeStep := 0
var seals: Array = []       # [{grp, it}]
var hintShown := false
# тактический стол
var table: G3
var tableRoom = null   # комната, где стоит стол (Зал совета)
var mapCv: JsCanvas
var pins := {}              # id -> {grp, head, dagger, it}
var board: M3
var lastBoard := ""
# покои
var bedRoom = null
var sleepNode: G3
var dawnSign: M3

func _init(g) -> void:
	game = g
	realm = Realm.new()
	buildTable()
	buildBedroom()

# ================= фазы дня =================
func begin() -> void:
	active = true
	fight = null; cur = null; queue = []
	clearSeals()
	setPhase("morning")
	var g = game
	g.hud.title("ВЛАДЫКА ТЬМЫ", "%s · %s" % [realm.dayTitle(), Realm.WEEKDAY_NOTE[realm.weekDay()]], 5)
	if realm.day == 1 and realm.stats.visitors == 0:
		g.hud.say(BUTLER, "Доброе утро, сир. Королевство ждёт вашей воли. Стол войны с картой — в Зале совета, рычаг начинает приём.", 6)
	else:
		g.hud.say(BUTLER, "С возвращением, сир. %s" % ("Сегодня осада — готовьтесь." if realm.weekDay() == 7 else "Доклад — на доске у стола войны в Зале совета."), 5)
	redrawAll()

func setPhase(p: String) -> void:
	var g = game
	phase = p; realm.phase = p
	g.castle.lever.pulled = false
	var lbl := {"morning": "Начать приём", "court": "Идёт приём", "council": "Завершить день", "night": "Ночь", "siege": "Осада"}
	if p == "morning" and realm.weekDay() == 7: lbl.morning = "Встретить осаду"
	var L: M3 = g.castle.lever.label
	L.userData.redraw.call(lbl.get(p, ""), "")
	g.world.setTime(p)
	if p in ["morning", "council", "night"]:
		g.state = "home"; g.world.openGate(false)
	g.gateT = INF
	redrawAll()

## рычаг у трона (через game.openGates)
func lever() -> void:
	var g = game
	match phase:
		"morning":
			if realm.weekDay() == 7: startSiege()
			else: startCourt()
		"council":
			setPhase("night")
			g.hud.title("Ночь", "Жаровни горят ярче. Иди в Покои и ложись спать — утром узнаешь итоги дня", 4.5)
			g.castle.butlerSay("Постель согрета, сир. Отряды выступят, как только вы уснёте.", true)
			g.sfx.boom(false)
		"night":
			g.castle.lever.pulled = false
			g.castle.toast("Ночь. Иди спать в Покои")

func label() -> String:
	return "%s · %s" % [realm.dayTitle(), realm.phaseName()]

func wristText() -> String:
	return "День %d · %s" % [realm.day, realm.phaseName()]

func gateText() -> String:
	match phase:
		"morning": return "Утро · рычаг: " + ("ОСАДА" if realm.weekDay() == 7 else "приём")
		"court": return "Приём" if fight == null else "Бой!"
		"council": return "Совет · рычаг: конец дня"
		"night": return "Ночь · спать в Покоях"
		"siege": return "ОСАДА"
	return ""

# ================= приём =================
func startCourt() -> void:
	var g = game
	setPhase("court")
	g.state = "court"
	queue = realm.visitorsForToday()
	g.world.openGate(true)
	g.sfx.boom(true)
	g.hud.title("Приём открыт", "Посетители входят по одному. Реши судьбу каждого — коснись печати. Или реши по-своему.", 4.5)
	g.hud.say(BUTLER, "Впускаю просителей, сир. Постарайтесь не забрызгать ковёр.", 4)
	nextT = 3.5

func endCourt() -> void:
	var g = game
	g.world.openGate(false)
	setPhase("council")
	g.hud.title("Совет", "Приём окончен. Стол войны — в Зале совета: коснись поселения — отряд уйдёт в набег ночью. Потом рычаг «Завершить день»", 5.5)
	g.hud.say(BUTLER, "Генералы ждут приказов в Зале совета, сир.", 4)

func nextVisitor() -> void:
	if queue.is_empty():
		endCourt(); return
	var k: String = queue.pop_front()
	match k:
		"raid": startRaid()
		"plot": startPlot()
		_: startVisit(k)

func _gatePos(i: int, n: int) -> Vector3:
	return Vector3((i - (n - 1) * 0.5) * 0.9, 0, Arena.GATE_Z - 0.4)

func _spawnEnvoy(look: Dictionary, pos: Vector3, kind: String, hpMul := 1.0):
	var g = game
	var o := look.duplicate(); o["quiet"] = true
	var e = Enemies.Enemy.new(g, look.type, pos, hpMul, o)
	e.userData["envoy"] = kind
	e.userData["name"] = look.get("name", "")
	if look.get("unarmed", false): Castle._hideWeapons(e.ch)
	g.enemies.append(e)
	return e

func startVisit(k: String) -> void:
	var g = game
	var def: Dictionary = VISITORS[k]
	var envoys: Array = []
	var n: int = def.who.size()
	for i in n:
		var e = _spawnEnvoy(def.who[i], _gatePos(i, n), k)
		e.userData["slot"] = i
		envoys.append(e)
	cur = {"kind": k, "def": def, "envoys": envoys, "stage": "walk", "t": 0.0}
	realm.stats.visitors += 1
	g.hud.clearSubs()
	g.hud.say(BUTLER, def.announce, 3.5)

func _bubble(e, text: String, life := 3.5) -> void:
	if e == null or e.dead: return
	game.fx.text(e.headPos(), text, {"bubble": true, "size": 0.26, "life": life, "follow": e.root, "off": 1.25})

func _alive(list: Array) -> Array:
	return list.filter(func(e): return not e.dead)

func updateEvent(dt: float) -> void:
	var g = game
	var C: Dictionary = cur
	C.t += dt
	var envoys: Array = C.envoys
	var alive := _alive(envoys)
	if C.stage in ["walk", "choose"]:
		# встают полукругом перед Владыкой, где бы он ни стоял
		var dir: Vector3 = Vector3(0, 0, Arena.GATE_Z) - g.bossPos; dir.y = 0
		dir = dir.normalized() if dir.length() > 0.1 else Vector3(0, 0, -1)
		var perp := Vector3(-dir.z, 0, dir.x)
		var n := envoys.size()
		for e in alive:
			var i: int = e.userData.get("slot", 0)
			var gp: Vector3 = g.bossPos + dir * 2.1 + perp * ((i - (n - 1) * 0.5) * 0.9)
			gp = Arena.keepIn(gp, 0.5)
			e.userData["goal"] = gp
			e.userData.erase("face")
	match C.stage:
		"walk":
			var ready := alive.size() > 0 and alive.all(func(e): return e.userData.get("arrived", false))
			if ready or C.t > 16: present()
		"duel":
			if C.t > 3.4 and not C.get("duelDone", false):
				C["duelDone"] = true
				var a = C.envoys[0]; var b = C.envoys[1]
				if a.dead or b.dead: leave(); return
				var lose = a if randf() < 0.5 else b
				var win = b if lose == a else a
				win.userData.erase("duel"); lose.userData.erase("duel")
				lose.userData["doomed"] = true
				var dir: Vector3 = lose.center() - win.center(); dir.y = 0.3
				g.hitEnemy(lose, 9999, dir.normalized(), 5, {"src": "melee", "heavy": true})
				win.userData["cheer"] = true
				_bubble(win, "Ха! Вся добыча моя!")
				g.hud.say("Орки-командиры", "%s повержен. %s забирает всё — и отдаёт тебе долю." % [lose.userData.name, win.userData.name], 4)
				realm.add("gold", 40, "Орки дрались насмерть: +40 золота в казну, один командир погиб.")
				realm.add("terror", 4); realm.add("minions", -1)
				C.t = 0; C.stage = "afterDuel"
		"afterDuel":
			if C.t > 2.2:
				for e in _alive(envoys): e.userData.erase("cheer")
				leave()
		"plot":
			if C.t > 3.2:
				# заговорщики выхватывают оружие
				for e in alive:
					e.userData.erase("envoy")
					e.hp *= 1.6
				g.hud.title("Заговор!", "Генерал и его гвардия обнажили клинки", 3)
				g.sfx.roar()
				_bubble(alive[0] if alive.size() else null, "Трон будет моим!", 2.5)
				cur = null
				fight = {"kind": "plot", "gold0": realm.gold, "souls0": realm.souls}
				g.state = "wave"; g.queue = []; g.spawnT = 0.0
				g.waveLabel = "Заговор генерала"
		"leaving":
			var done := envoys.all(func(e): return e.gone or e.dead)
			if done or C.t > 12:
				for e in envoys:
					if not e.dead and not e.gone:
						e.gone = true; e.dead = true; e.escaped = true; e.deadT = 2; Enemies._drop(e.root)
				cur = null; nextT = 1.6

func present() -> void:
	var g = game
	var C: Dictionary = cur
	var def: Dictionary = C.def
	C.stage = "choose"; C.t = 0.0
	var alive := _alive(C.envoys)
	if alive.is_empty(): leave(); return
	g.hud.clearSubs()
	g.hud.say(def.speaker, def.line, 6)
	_bubble(alive[0], def.line, 5)
	for e in alive: e.userData["bow"] = C.kind in ["baron", "peasants", "cultist"]
	var ch: Array = def.choices
	for i in ch.size():
		var idx := i
		makeSeal(i, ch.size(), ch[i][0], ch[i][1], func(): choose(idx))
	if not hintShown:
		hintShown = true
		g.hud.toast("Коснись печати рукой — это твой приговор" if g.vr else "Посмотри на печать и нажми Enter")

func leave() -> void:
	if cur == null: return
	var C: Dictionary = cur
	clearSeals()
	for e in _alive(C.envoys):
		e.userData["leave"] = true; e.userData.erase("bow")
	C.stage = "leaving"; C.t = 0.0

## исполнить решение (индекс печати)
func choose(i: int) -> void:
	var g = game
	if cur == null or cur.stage != "choose": return
	var C: Dictionary = cur
	clearSeals()
	var E := _alive(C.envoys)
	var e0 = E[0] if E.size() else null
	C.stage = "react"
	match C.kind:
		"orcs":
			if i < 2:
				var win = C.envoys[i]; var lose = C.envoys[1 - i]
				realm.add("gold", 20, "Рассудил орков: десятина с обоза, +20 золота.")
				realm.add("terror", 1)
				_bubble(win, "Слава Владыке!"); _bubble(lose, "Р-р-р… Как скажешь.")
				g.later(2.0, leave)
			else:
				var a = C.envoys[0]; var b = C.envoys[1]
				if a.dead or b.dead: leave(); return
				var mid: Vector3 = (a.root.position + b.root.position) * 0.5
				var ax: Vector3 = (a.root.position - b.root.position); ax.y = 0; ax = ax.normalized() * 0.55
				a.userData["goal"] = mid + ax; b.userData["goal"] = mid - ax
				a.userData["face"] = b.root.position; b.userData["face"] = a.root.position
				a.userData["duel"] = true; b.userData["duel"] = true
				_bubble(a, "Ну держись!", 2); _bubble(b, "Я тебя порву!", 2)
				g.hud.say(BUTLER, "Делаю ставку на того, что слева, сир.", 3)
				C.stage = "duel"; C.t = 0.0
		"baron":
			if i == 0:
				realm.add("tribute", 25, "Барон фон Грюнвальд платит дань: +25 золота каждую ночь.")
				realm.add("threat", -2); realm.add("terror", -1)
				_bubble(e0, "Благодарю, Ваше Тёмнейшество! Первый мешок — у ворот.")
				realm.add("gold", 25)
			else:
				realm.add("terror", 3, "Отказал барону. Его поля будут гореть дальше.")
				if e0: e0.userData["scared"] = true
				_bubble(e0, "Н-но… как же…")
			g.later(2.0, leave)
		"peasants":
			match i:
				0:
					realm.add("minions", 3, "Беглые крестьяне стали слугами замка: +3 миньона.")
					realm.add("gold", -10)
					for e in E: _bubble(e, "Спасибо, господин!", 2.5)
				1:
					realm.add("prisoners", 2, "Беглецов бросили в темницу: работают в шахтах.")
					realm.add("terror", 2)
					for e in E: e.userData["scared"] = true
					_bubble(e0, "Нет! Пощадите!")
				2:
					realm.add("terror", -2, "Отпустил беглецов. В тавернах шепчутся о милосердии Владыки.")
					realm.add("threat", -1)
					_bubble(e0, "Да хранит… э-э… кто-нибудь вас!")
			g.later(2.2, leave)
		"cultist":
			match i:
				0:
					realm.add("souls", 8, "Культисты принесли в дар 8 душ.")
					realm.add("terror", 2)
					_bubble(e0, "Слава Бездне!")
					_soulsFrom(e0, 4)
				1:
					if randf() < 0.55:
						realm.add("souls", 16, "Культисты отдали всё: 16 душ.")
						_bubble(e0, "Д-да, Владыка! Всё, что есть!")
						_soulsFrom(e0, 7)
					else:
						realm.add("terror", 1, "Культист сбежал, не отдав даров.")
						if e0: e0.userData["scared"] = true
						_bubble(e0, "Это уж слишком!..")
				2:
					_bubble(e0, "Мы… мы ещё вернёмся.")
			g.later(2.0, leave)
		"spy":
			match i:
				0:
					if realm.gold >= 100:
						realm.add("gold", -100); realm.add("threat", -8, "Шпион продал план лагеря королевской армии: осада будет слабее.")
						_bubble(e0, "Приятно иметь дело!")
					else:
						_bubble(e0, "Пустая казна? Ха! Прощайте.")
				1:
					execute(e0)
					realm.add("terror", 4, "Шпиона казнили на месте.")
				2:
					_bubble(e0, "Пожалеете!")
			g.later(2.0, leave)
		"herald":
			match i:
				0:
					realm.add("terror", 3); realm.add("threat", 4, "Ты порвал королевский ультиматум. Король в ярости.")
					_bubble(e0, "Ты пожалеешь об этом!")
					g.fx.particles.burst(e0.headPos() if e0 else g.bossHead, 30, 0xf0e0c0, 3, 0.05, 0.8, {"grav": 3})
				1:
					execute(e0)
					realm.add("terror", 8); realm.add("threat", 10, "Ты казнил королевского гонца. Королевство собирает армию.")
				2:
					realm.add("terror", -3); realm.add("threat", -3, "«Я подумаю». Король решил, что ты колеблешься.")
					_bubble(e0, "Его Величество ждёт ответа.")
			g.later(2.0, leave)
		"merc":
			if i == 0:
				if realm.gold >= 60:
					realm.add("gold", -60); realm.add("minions", 5, "Нанял гномов-наёмников: +5 миньонов.")
					_bubble(e0, "Вот это разговор! Топоры к бою!")
				else:
					_bubble(e0, "Без денег? Не, так не пойдёт.")
			else:
				_bubble(e0, "Ну и сиди тут со своими скелетами.")
			g.later(2.0, leave)
	g.sfx.pop()
	redrawAll()

func _soulsFrom(e, n: int) -> void:
	if e == null: return
	for k in n:
		game.later(0.15 * k, func(): if not e.dead: game.spawnSoul(e.center() + Vector3(0, 0.3, 0)))

## казнь по приговору: тёмная молния с потолка
func execute(e) -> void:
	var g = game
	if e == null or e.dead: return
	e.userData["doomed"] = true
	var top: Vector3 = e.center() + Vector3(0, 7, 0)
	g.fx.bolt([top, top.lerp(e.center(), 0.5) + Vector3(randf() - 0.5, 0, randf() - 0.5), e.center()], 0xc040ff, 0.12, 0.4)
	g.fx.screenFlash(0xb040ff, 0.25, 4)
	g.sfx.boom(false); g.shake(0.3)
	var dir: Vector3 = e.center() - g.bossCenter; dir.y = 0.5
	g.hitEnemy(e, 9999, dir.normalized(), 4, {"src": "spell", "heavy": true})
	realm.add("souls", 1)
	realm.stats.executions += 1

## убит любой враг или посетитель (из game.onKill)
func onKill(e) -> void:
	if not active: return
	var U: Dictionary = e.userData
	if not U.has("envoy"):
		realm.onKill(e); return
	if U.get("doomed", false): return
	# Владыка убил посетителя сам
	var k: String = U.envoy
	realm.stats.executions += 1
	realm.add("terror", 6); realm.add("souls", 1)
	match k:
		"herald": realm.add("threat", 10, "Ты собственноручно убил королевского гонца. Война неизбежна.")
		"baron": realm.add("threat", 4, "Барон фон Грюнвальд не вернулся домой. Соседи напуганы.")
		"cultist": realm.add("souls", 3, "Культист сам стал жертвой. Бездна довольна.")
		"orcs": realm.add("minions", -1, "Ты убил орка-командира. Остальные притихли.")
		"merc": realm.add("threat", 2, "Гномы не простят смерти своего.")
		"peasants": realm.log.append("Ты убил беглого крестьянина. Остальные запомнят.")
		_: realm.log.append("Ты казнил посетителя.")
	if cur != null and cur.kind == k and cur.stage in ["walk", "choose", "react"]:
		for o in _alive(cur.envoys):
			o.userData["scared"] = true
			_bubble(o, T3.pick(["Бежим!!", "Он безумен!", "Пощади!"]), 2)
		leave()
	redrawAll()

# ================= бои =================
func startFight(kind: String, list: Array, lbl: String) -> void:
	var g = game
	fight = {"kind": kind, "gold0": realm.gold, "souls0": realm.souls}
	g.state = "wave"
	g.world.openGate(true)
	g.queue = list.duplicate()
	g.spawnT = 1.5
	g.waveIdx = clampi(realm.week() - 1 + (realm.weekDay() - 1) / 2, 0, 5)
	g.difficulty = 1 + g.waveIdx * 0.08
	g.waveLabel = lbl

func startRaid() -> void:
	var g = game
	var W: Dictionary = realm.raidParty()
	var list: Array = (W.list as Array).duplicate()
	# отряд на приёме не больше 6 человек
	list.shuffle(); list = list.slice(0, mini(list.size(), 4 + realm.weekDay() / 2))
	g.hud.title("Тревога!", "Авантюристы ворвались в тронный зал: «%s»" % W.name, 3)
	g.hud.say(BUTLER, T3.pick(["Сир! Это не просители — это герои!", "Сир, они прорвались мимо стражи!", "Опять герои. Я принесу тряпку."]), 3)
	g.sfx.roar()
	startFight("raid", list, "Налёт: " + str(W.name))

func startPlot() -> void:
	var g = game
	var envoys: Array = []
	var looks := [{"type": "warrior", "model": "barb_a", "race": "orc", "name": "Генерал Мрак"}, {"type": "warrior", "model": "barb_b", "race": "orc"}, {"type": "warrior", "model": "knight_b", "race": "orc"}, {"type": "archer", "model": "rogue_a", "race": "orc"}]
	for i in looks.size():
		var e = _spawnEnvoy(looks[i], _gatePos(i, looks.size()), "plot", 1.4 + 0.2 * (realm.week() - 1))
		e.userData["slot"] = i
		envoys.append(e)
	cur = {"kind": "plot", "def": {}, "envoys": envoys, "stage": "plot", "t": 0.0}
	g.hud.say(BUTLER, "Сир… генерал Мрак привёл свою гвардию. Без приглашения.", 3)
	g.later(1.6, func(): g.hud.say("Генерал Мрак", "Ты ослаб, Владыка. Сегодня трон займёт достойный!", 3))

## волна или налёт отбиты (из game.waveCleared)
func fightOver() -> void:
	var g = game
	var F: Dictionary = fight
	var P = g.player
	P.hp = minf(P.maxHp, P.hp + P.maxHp * 0.2)
	g.world.openGate(false)
	var dg: int = realm.gold - int(F.gold0); var ds: int = realm.souls - int(F.souls0)
	match F.kind:
		"raid":
			fight = null; g.state = "court"
			realm.add("terror", 3, "Отбит налёт авантюристов: +%d золота, +%d душ с тел." % [dg, ds])
			g.hud.title("Налёт отбит", "Добыча с тел: %d золота, %d душ" % [dg, ds], 3)
			g.hud.say(BUTLER, T3.pick(["Импы уже несут вёдра, сир.", "Тела — гончим, кости — некроманту. Ничего не пропадёт.", "Прекрасная работа, сир. Ковёр, правда, всё."]), 3.5)
			if queue.size(): g.world.openGate(true)
			nextT = 3.5
		"plot":
			fight = null; g.state = "court"
			realm.add("terror", 10); realm.add("minions", -4)
			realm.add("gold", 60, "Заговор генерала Мрака подавлен. Казна заговорщиков (+60) — твоя.")
			g.hud.title("Заговор подавлен", "Миньоны видели, что бывает с предателями", 3.5)
			g.hud.say(BUTLER, "Генерала Мрака повесим над воротами, сир? Для назидания.", 3.5)
			if queue.size(): g.world.openGate(true)
			nextT = 3.5
		"siege":
			siegeStep += 1
			if siegeStep < siegeWaves.size():
				g.state = "between"
				g.hud.title("Волна отбита", "Следующая волна штурма уже у ворот", 3)
				g.later(4.5, func(): if fight != null: _siegeWave())
			else:
				g.state = "between"
				g.later(3.0, startChampion)
	redrawAll()

## Владыка пал (из game.fallen)
func onFallen() -> void:
	var g = game
	var F = fight
	var kind: String = F.kind if F != null else "raid"
	g.state = "fallen"
	g.player.disabled = true
	g.fx.fadeTarget = 0.7
	if kind == "siege":
		g.hud.title("Замок устоял, но ты пал", "Королевство отступило с добычей. Осада повторится — соберись с силами", 4)
	else:
		g.hud.title("Ты повержен", "Авантюристы бежали и унесли часть казны", 4)
	g.later(4.5, func():
		for e in g.enemies: e.dispose()
		g.enemies.clear(); g.projectiles.clear(); g.powers.reset()
		if g.hero: g.hero.dispose(); g.hero = null
		var P = g.player
		P.hp = P.maxHp; P.mana = P.maxMana; P.disabled = false
		g.fx.fadeTarget = 0
		var lost := int(realm.gold * (0.3 if kind == "siege" else 0.2))
		realm.add("gold", -lost, "Ты пал в бою и потерял %d золота." % lost)
		realm.add("terror", -8)
		fight = null; cur = null
		clearSeals()
		if kind == "siege":
			realm.save()
			setPhase("morning")
		else:
			g.state = "court"; g.world.openGate(true); nextT = 2.5
		redrawAll())

# ================= осада =================
func startSiege() -> void:
	var g = game
	setPhase("siege")
	siegeWaves = realm.siegeWaves()
	siegeStep = 0
	fight = {"kind": "siege", "gold0": realm.gold, "souls0": realm.souls}
	g.hud.title("ОСАДА", "Армия Королевства у стен. Отбей три волны, а потом — их Чемпиона", 4.5)
	g.hud.say(BUTLER, "Сир, ворота долго не продержатся. Я буду… за троном.", 4)
	g.sfx.roar()
	g.later(3.5, _siegeWave)

func _siegeWave() -> void:
	var W: Dictionary = siegeWaves[siegeStep]
	game.hud.title("Штурм · волна %d/%d" % [siegeStep + 1, siegeWaves.size()], W.name, 3)
	var list: Array = (W.list as Array).duplicate()
	startFight("siege", list, "Осада · волна %d/%d" % [siegeStep + 1, siegeWaves.size()])
	fight.gold0 = realm.gold
	game.waveIdx = clampi(2 + realm.week() - 1 + siegeStep, 0, 5)

func championName() -> String:
	return CHAMPIONS[(realm.week() - 1) % CHAMPIONS.size()]

func startChampion() -> void:
	var g = game
	var nm := championName()
	g.world.openGate(true)
	g.world.setMood("hero")
	var h = Enemies.Hero.new(g, Vector3(0, 0, Arena.GATE_Z + 0.4))
	h.mortal = true
	h.maxHp = realm.championHp(); h.hp = h.maxHp
	h.invuln = false
	h.setState("approach")
	g.hero = h
	g.state = "champion"
	g.waveLabel = "Чемпион: " + nm
	g.hud.title(nm, "Чемпион Королевства вошёл в тронный зал", 4)
	g.later(1.0, func(): if g.hero: g.hero.say("Чудовище! Сегодня твоё правление окончено!", 3))
	g.sfx.holy()

## Чемпион повержен (из Hero.takeHit → game.championDown)
func championDown() -> void:
	var g = game
	var h = g.hero
	g.state = "between"
	g.world.openGate(false)
	g.world.setTime("night")
	realm.stats.heroes += 1
	var prov := realm.annex()
	realm.add("souls", 20); realm.add("gold", 150); realm.add("terror", 15)
	realm.log.append("Осада отбита. Чемпион %s повержен." % championName())
	if prov != "": realm.log.append("Провинция «%s» склонилась перед тобой и будет платить налог." % prov)
	g.hud.title("Осада отбита!", ("«%s» теперь твоя земля" % prov) if prov != "" else "Королевство повержено", 5)
	g.hud.say(BUTLER, "Превосходно, сир! Соседние королевства уже шлют гонцов… и армии.", 5)
	g.fx.screenFlash(0xffe080, 0.5, 2)
	if h:
		for k in 8: g.later(0.12 * k, func(): if g.hero: g.spawnSoul(g.hero.center()))
	g.later(5.0, func():
		if g.hero: g.hero.dispose(); g.hero = null
		fight = null
		setPhase("night")
		g.hud.say(BUTLER, "Неделя позади, сир. Отдохните — завтра всё начнётся снова, но страшнее.", 5))
	redrawAll()

# ================= ночь =================
func sleep() -> void:
	var g = game
	if phase != "night": return
	phase = "sleeping"
	g.fx.fadeTarget = 1.0
	g.sfx.whoosh()
	g.later(1.6, func():
		realm.resolveNight()
		var P = g.player
		P.hp = P.maxHp; P.mana = P.maxMana
		setPhase("morning")
		g.fx.fadeTarget = 0.0
		g.hud.title("День %d — утро" % realm.day, Realm.WEEKDAY_NOTE[realm.weekDay()], 4.5)
		var r: Array = realm.report
		g.hud.say(BUTLER, "Доброе утро, сир. Ночной доклад — на стене, рядом с кроватью.", 4)
		for i in mini(3, r.size()):
			if str(r[i]).begins_with("Набег"): g.hud.say("Гонец", r[i], 4)
		redrawAll())

# ================= печати выбора =================
func makeSeal(i: int, n: int, text: String, tone: String, cb: Callable) -> void:
	var g = game
	var f: Vector3 = g.player.forwardFlat()
	var right := Vector3(-f.z, 0, f.x)
	var grp := G3.new("seal")
	var col: int = TONES.get(tone, 0xb070ff)
	var disk := M3.new(Geo.cylinder(0.1, 0.1, 0.025, 24), BasicMat.new({"color": col}))
	disk.rotation.x = PI / 2; grp.add_child(disk)
	var ring := M3.new(Geo.torus(0.12, 0.012, 6, 24), BasicMat.new({"color": 0x2a1030}))
	grp.add_child(ring)
	var lbl: M3 = g.castle.makeSign("", text, 0.34, 0.12, "dark", {"size": 40, "px": 400})
	lbl.position = Vector3(0, 0.18, 0); grp.add_child(lbl)
	var near: float = 0.55 if g.vr else 1.05
	var spread: float = 0.38 if g.vr else 0.42
	var pos: Vector3 = g.bossHead + f * near + right * ((i - (n - 1) * 0.5) * spread)
	pos.y = maxf(0.9, g.bossHead.y - (0.4 if g.vr else 0.3))
	grp.position = pos
	grp.rotation.y = atan2(-f.x, -f.z)
	T3.add(g.scene, grp)
	var it = g.interact.add(grp, 0.14, cb)
	seals.append({"grp": grp, "it": it})
	g.fx.particles.burst(pos, 10, col, 1.2, 0.06, 0.4, {"star": true})

func clearSeals() -> void:
	for s in seals:
		game.interact.remove(s.it)
		if is_instance_valid(s.grp): s.grp.queue_free()
	seals.clear()

# ================= тактический стол =================
func canOrder() -> bool:
	var g = game
	return active and phase in ["morning", "council"] and g.state == "home" and g.castle.room != null and g.castle.room == tableRoom

func buildTable() -> void:
	var g = game
	for X in g.castle.rooms:
		if X.id == "council": tableRoom = X
	var grp := G3.new("warTable")
	grp.position = TABLE_POS
	var entry: Vector3 = (tableRoom.entry - Vector3(tableRoom.cx, 0, tableRoom.cz)) if tableRoom != null else Arena.START
	var to: Vector3 = entry - TABLE_POS
	grp.rotation.y = atan2(to.x, to.z)
	table = grp
	# круглый каменный стол совета (Blender) — только следы, карта и булавки на нём
	var top := HallKit.mesh("prop_war_table", 0.02); grp.add_child(top)
	mapCv = JsCanvas.new(640, 416)
	var mapM := M3.new(Geo.plane(MAP_W, MAP_H), BasicMat.new({"map": mapCv.texture}))
	mapM.rotation.x = -PI / 2; mapM.position.y = MAP_Y; grp.add_child(mapM)
	for p in Realm.PROVINCES:
		var pg := G3.new("pin_" + p.id)
		pg.position = Vector3((p.x - 0.5) * MAP_W, MAP_Y + 0.005, (p.y - 0.5) * MAP_H)
		var stalk := M3.new(Geo.cylinder(0.008, 0.008, 0.1, 6), BasicMat.new({"color": 0x2a1a10})); stalk.position.y = 0.05; pg.add_child(stalk)
		var head := G3.new("head"); head.position.y = 0.11; pg.add_child(head)
		var ball := M3.new(Geo.sphere(0.035, 12, 10), BasicMat.new({"color": 0xd03030})); head.add_child(ball)
		var dg := G3.new("dagger")
		var blade := M3.new(Geo.box(0.018, 0.2, 0.005), BasicMat.new({"color": 0xd8d8e8})); blade.position.y = 0.1; dg.add_child(blade)
		var guard := M3.new(Geo.box(0.08, 0.014, 0.016), BasicMat.new({"color": 0x6a20a0})); guard.position.y = 0.2; dg.add_child(guard)
		var grip := M3.new(Geo.cylinder(0.01, 0.01, 0.08, 6), BasicMat.new({"color": 0x201018})); grip.position.y = 0.25; dg.add_child(grip)
		dg.position = Vector3(0.05, -0.05, 0.02); dg.rotation.z = 0.25; dg.visible = false
		pg.add_child(dg)
		grp.add_child(pg)
		var id: String = p.id
		var it = g.interact.add(head, 0.1, func(): order(id), {"on": func(): return canOrder() and not realm.isOwned(id)})
		pins[id] = {"grp": pg, "ball": ball, "dagger": dg, "it": it}
	# фигурки армий, кинжал командующего, песочные часы, компас и печати — на ободе (по референсу)
	var deco := [["prop_fig_orc", 2.5], ["prop_fig_troll", 2.85], ["prop_fig_goblin", 3.2], ["prop_fig_skeleton", 3.5], ["prop_fig_knight", 0.35],
		["prop_hourglass", -2.4], ["prop_compass", -2.0], ["prop_seal_dark", 1.9], ["prop_seal_green", 1.6]]
	for d in deco:
		if not HallKit.has(d[0]): continue
		var a: float = d[1]
		var m := HallKit.mesh(d[0], 0.006)
		m.position = Vector3(sin(a) * 1.43, 1.07, cos(a) * 1.43); m.rotation.y = a + PI
		grp.add_child(m)
	if HallKit.has("prop_cmd_dagger"):
		var cd := HallKit.mesh("prop_cmd_dagger", 0.008)   # воткнут в карту у «Твоей башни»
		cd.position = Vector3(0.18, MAP_Y - 0.02, 0.5 * MAP_H - 0.12); cd.rotation = Vector3(0.12, 0.6, 0.1)
		grp.add_child(cd)
	board = g.castle.makeSign("Владения", "", 1.5, 1.05, "dark", {"live": true, "size": 30, "titleSize": 46, "left": true, "px": 720})
	board.position = Vector3(0, 2.95, -3.5); board.rotation.x = 0.06; board.scale = Vector3.ONE * 1.35
	grp.add_child(board)
	if tableRoom != null:
		(tableRoom.group as Node3D).add_child(grp)
		g.destruct.add(top, {"mat": "stone", "hp": 1e9, "box": true, "fixed": true})
	else: T3.add(g.scene, grp)

func order(id: String) -> void:
	var g = game
	var msg := realm.toggleOrder(id)
	var p = realm.province(id)
	g.hud.toast("%s: %s" % [p.name, msg])
	if realm.orders.has(id):
		g.hud.say("Генерал", T3.pick(["Отряд выступит в полночь, Владыка.", "Будет сделано. Вернёмся с добычей.", "Сожжём всё, что горит."]), 3)
	redrawAll()

func drawMap() -> void:
	var c: Ctx2D = mapCv.getContext("2d")
	var W := 640.0; var H := 416.0
	c.clearRect(0, 0, W, H)
	c.fillStyle = "#d8c090"; c.fillRect(0, 0, W, H)
	c.fillStyle = "#c8ac78"
	for i in 9:
		c.beginPath(); c.arc(fmod(i * 173.0, W), fmod(i * 97.0, H), 40 + (i % 3) * 18, 0, TAU); c.fill()
	c.strokeStyle = "#5a3a20"; c.lineWidth = 6; c.strokeRect(6, 6, W - 12, H - 12)
	# твоя башня внизу
	var tx := W * 0.5; var ty := H * 0.94
	c.strokeStyle = "rgba(90,40,90,0.6)"; c.lineWidth = 3
	for p in Realm.PROVINCES:
		c.beginPath(); c.moveTo(tx, ty); c.lineTo(p.x * W, p.y * H); c.stroke()
	c.fillStyle = "#2a0a3a"; c.beginPath(); c.moveTo(tx - 16, ty + 10); c.lineTo(tx, ty - 26); c.lineTo(tx + 16, ty + 10); c.closePath(); c.fill()
	c.font = "bold 18px sans-serif"; c.textAlign = "center"; c.fillStyle = "#2a0a3a"
	c.fillText("Твоя башня", tx + 70, ty + 4)
	for p in Realm.PROVINCES:
		var x: float = p.x * W; var y: float = p.y * H
		var owned := realm.isOwned(p.id)
		var ord: bool = realm.orders.has(p.id)
		var razed: bool = realm.razed.has(p.id)
		c.beginPath(); c.arc(x, y, 34, 0, TAU)
		c.fillStyle = "#1a0820" if owned else ("#e08040" if razed else "#f0e0b0")
		c.fill()
		c.lineWidth = 4; c.strokeStyle = "#a040ff" if owned else ("#c02020" if ord else "#5a3a20"); c.stroke()
		c.font = "bold 24px sans-serif"; c.textAlign = "center"
		c.fillStyle = "#3a1a10"
		c.fillText(str(p.name), x, y - 44)
		c.font = "bold 19px sans-serif"
		var sub := "твоя земля" if owned else ("набег ночью" if ord else ("разорено" if razed else "защита %d%%" % roundi(float(p.def) * 100)))
		c.fillStyle = "#c0a0ff" if owned else "#3a1a10"
		c.fillText(sub, x, y + 54 if not owned else y + 6)
	c.textAlign = "left"; c.font = "bold 17px sans-serif"; c.fillStyle = "#3a1a10"
	c.fillText("Коснись поселения — отряд (%d миньонов) уйдёт в набег ночью" % Realm.SQUAD, 18, 28)
	mapCv.update()

func boardText() -> String:
	var r := realm
	var lines: Array = []
	lines.append("Золото: %d    Души: %d" % [r.gold, r.souls])
	lines.append("Миньоны: %d    Пленники: %d" % [r.minions, r.prisoners])
	lines.append("Ужас: %d/100    Угроза: %d" % [roundi(r.terror), roundi(r.threat)])
	if r.tribute > 0: lines.append("Дань: +%d в ночь" % r.tribute)
	lines.append("Земли: %d из %d" % [r.owned.size(), Realm.PROVINCES.size()])
	var wd := r.weekDay()
	lines.append("До осады: %s" % ("СЕГОДНЯ" if wd == 7 else "%d дн." % r.daysToSiege()))
	if r.orders.size(): lines.append("Набеги этой ночью: %d" % r.orders.size())
	for n in r.news: lines.append("• " + str(n))
	return "\n".join(lines)

# ================= покои =================
func buildBedroom() -> void:
	var g = game
	for R in g.castle.rooms:
		if R.id == "bed": bedRoom = R
	if bedRoom == null: return
	var grp: G3 = bedRoom.group
	var cal = bedRoom.get("cal")
	if cal is Node3D: cal.visible = false
	# луна над кроватью: коснуться — лечь спать
	sleepNode = G3.new("sleep")
	sleepNode.position = Vector3(-2.7, 1.45, -1.05)
	var moon := M3.new(Geo.sphere(0.12, 16, 12), BasicMat.new({"color": 0xe8e0ff}))
	sleepNode.add_child(moon)
	var halo := M3.new(Geo.torus(0.17, 0.015, 6, 24), BasicMat.new({"color": 0xa070ff}))
	sleepNode.add_child(halo)
	var sl: M3 = g.castle.makeSign("", "Лечь спать", 0.5, 0.14, "dark", {"size": 48, "px": 420})
	sl.position = Vector3(0, 0.26, 0); sleepNode.add_child(sl)
	grp.add_child(sleepNode)
	sleepNode.visible = false
	g.interact.add(sleepNode, 0.45, sleep, {"on": func(): return phase == "night" and g.castle.room == bedRoom})
	dawnSign = g.castle.makeSign("Утренний доклад", "", 1.7, 1.35, "paper", {"live": true, "size": 26, "titleSize": 40, "left": true, "px": 760})
	dawnSign.position = Vector3(1.9, 1.85, -4.93)
	grp.add_child(dawnSign)

func dawnText() -> String:
	var r := realm
	var lines: Array = ["%s — %s" % [r.dayTitle(), Realm.WEEKDAY_NOTE[r.weekDay()]], ""]
	if r.report.is_empty(): lines.append("Ночь прошла спокойно.")
	for s in r.report: lines.append("• " + str(s))
	lines.append("")
	lines.append(r.summary())
	return "\n".join(lines)

# ================= кадр =================
func redrawAll() -> void:
	if mapCv: drawMap()
	lastBoard = ""

func update(dt: float, _rdt: float) -> void:
	var g = game
	if not active: return
	if sleepNode: sleepNode.visible = phase == "night"
	if sleepNode and sleepNode.visible: sleepNode.position.y = 1.45 + sin(g.time * 2.0) * 0.04
	# доска владений и утренний доклад
	var bt := realm.dayTitle() + "|" + realm.phaseName() + "|" + boardText()
	if bt != lastBoard:
		lastBoard = bt
		board.userData.redraw.call("%s · %s" % [realm.dayTitle(), realm.phaseName()], boardText())
		if dawnSign: dawnSign.userData.redraw.call("Утренний доклад", dawnText())
	for id in pins:
		var P: Dictionary = pins[id]
		var owned := realm.isOwned(id)
		P.dagger.visible = realm.orders.has(id)
		P.ball.material.color = T3.col(0x1a0820 if owned else (0xff6020 if realm.razed.has(id) else 0xd03030))
	if not g.running: return
	if g.state == "court" and fight == null:
		if cur == null:
			nextT -= dt
			if nextT <= 0: nextVisitor()
		else: updateEvent(dt)
	elif cur != null and cur.stage == "plot":
		updateEvent(dt)
	# Чемпион входит во вторую фазу
	if g.state == "champion" and g.hero and g.hero.phase == 1 and g.hero.hp < g.hero.maxHp * 0.5:
		g.hero.phase = 2
		g.hero.say("Свет, дай мне сил!", 3)
		g.fx.screenFlash(0xffe080, 0.3, 3)
