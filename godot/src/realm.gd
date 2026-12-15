## Королевство Владыки: ресурсы, день и неделя, провинции, набеги, итоги ночи.
## Хранится между запусками (Store, ключ boss-realm). Сохраняется на каждом переходе фазы.
class_name Realm
extends RefCounted

const KEY := "boss-realm"
const SQUAD := 5            # миньонов в одном отряде набега
const PHASE_NAMES := {"morning": "Утро", "court": "Приём", "council": "Совет", "night": "Ночь", "siege": "Осада"}
const WEEKDAY_NOTE := [
	"",
	"Затишье. Мелкие отряды и просители",
	"Затишье. Разведай приграничье",
	"Люди назначили награду за твою голову",
	"К замку идут опытные отряды",
	"В замке неспокойно…",
	"Разведка: армия идёт к замку",
	"ОСАДА",
]
## провинции королевства людей; x, y — место на карте (0..1); def — защита; loot — добыча набега
const PROVINCES := [
	{"id": "marsh", "name": "Гнилые топи", "x": 0.2, "y": 0.72, "def": 0.15, "loot": 40, "tax": 15},
	{"id": "farms", "name": "Хутора Ольхи", "x": 0.42, "y": 0.78, "def": 0.25, "loot": 60, "tax": 20},
	{"id": "mill", "name": "Мельничный тракт", "x": 0.66, "y": 0.7, "def": 0.35, "loot": 80, "tax": 25},
	{"id": "mines", "name": "Серебряные копи", "x": 0.82, "y": 0.45, "def": 0.5, "loot": 120, "tax": 35},
	{"id": "abbey", "name": "Белое аббатство", "x": 0.3, "y": 0.38, "def": 0.55, "loot": 90, "tax": 30},
	{"id": "capital", "name": "Столица", "x": 0.56, "y": 0.18, "def": 0.85, "loot": 250, "tax": 60},
]

var day := 1
var phase := "morning"
var gold := 120
var souls := 0
var minions := 20
var terror := 10.0
var threat := 0.0
var tribute := 0          # дань в день (барон и прочие)
var prisoners := 0
var owned: Array = []     # id провинций Владыки
var razed := {}           # id -> сколько дней провинция приходит в себя после набега
var orders: Array = []    # id провинций, куда ушли отряды этой ночью
var log: Array = []       # события дня (строки) — для итогов ночи
var report: Array = []    # итоги последней ночи
var news: Array = []      # новости мира (показываются утром)
var stats := {"heroes": 0, "executions": 0, "raids": 0, "weeks": 0, "visitors": 0}

func _init() -> void:
	load_state()

# ===== неделя =====
func weekDay() -> int: return (day - 1) % 7 + 1
func week() -> int: return (day - 1) / 7 + 1
func daysToSiege() -> int: return 7 - weekDay()
func dayTitle() -> String: return "День %d · неделя %d" % [day, week()]
func phaseName() -> String: return PHASE_NAMES.get(phase, phase)
func province(id: String):
	for p in PROVINCES:
		if p.id == id: return p
	return null
func isOwned(id: String) -> bool: return owned.has(id)

func summary() -> String:
	return "Золото %d · Души %d · Миньоны %d · Ужас %d" % [gold, souls, minions, roundi(terror)]

# ===== ресурсы =====
## n может быть отрицательным; why попадает в итоги дня
func add(res: String, n, why := "") -> void:
	match res:
		"gold": gold = maxi(0, gold + int(n))
		"souls": souls = maxi(0, souls + int(n))
		"minions": minions = maxi(0, minions + int(n))
		"terror": terror = clampf(terror + float(n), 0.0, 100.0)
		"threat": threat = maxf(0.0, threat + float(n))
		"tribute": tribute = maxi(0, tribute + int(n))
		"prisoners": prisoners = maxi(0, prisoners + int(n))
	if why != "": log.append(why)

## убит авантюрист (не посетитель приёма)
func onKill(e) -> void:
	souls += 1
	gold += 2 + randi() % 3
	terror = minf(100.0, terror + 0.4)

# ===== приём: кто придёт сегодня =====
func visitorsForToday() -> Array:
	var wd := weekDay()
	var pool := ["orcs", "baron", "peasants", "cultist", "spy", "herald", "merc"]
	if tribute > 0: pool.erase("baron")
	if wd <= 2: pool.erase("herald")
	pool.shuffle()
	var n := 3 if wd <= 2 else 4
	var list: Array = pool.slice(0, n)
	# авантюристы врываются посреди приёма; с 3-го дня — чаще и сильнее
	var raids := 1 if wd <= 2 else 2
	if terror > 60 and wd <= 4: raids = maxi(1, raids - 1)   # сильный ужас отпугивает мелочь
	for i in raids:
		list.insert(mini(list.size(), 1 + i * 2), "raid")
	if wd == 5: list.insert(mini(list.size(), 2), "plot")
	return list

## состав отряда авантюристов для набега на замок (днём, на приёме)
func raidParty() -> Dictionary:
	var wd := weekDay()
	var W: Array = Game.WAVES
	var idx := clampi((wd - 1) / 2 + (week() - 1), 0, W.size() - 1)
	return W[idx]

## волны осады 7-го дня
func siegeWaves() -> Array:
	var W: Array = Game.WAVES
	var k := clampi(week() - 1, 0, 3)
	var out := [W[mini(1 + k, 5)], W[mini(3 + k, 5)], W[5]]
	return out

func championHp() -> float: return 520.0 + 160.0 * (week() - 1) + threat * 2.0

# ===== итоги ночи =====
func raidChance(p: Dictionary) -> float:
	var c := 0.85 - float(p.def) + terror / 250.0
	if razed.has(p.id): c -= 0.15
	return clampf(c, 0.1, 0.95)

func toggleOrder(id: String) -> String:
	if isOwned(id): return "Это уже твоя земля"
	if orders.has(id):
		orders.erase(id); minions += SQUAD
		return "Отряд отозван"
	if minions < SQUAD: return "Не хватает миньонов (нужно %d)" % SQUAD
	orders.append(id); minions -= SQUAD
	return "Отряд выступит ночью"

func resolveNight() -> Array:
	var r: Array = []
	r.append_array(log)
	# набеги
	for id in orders:
		var p = province(id)
		if p == null: continue
		stats.raids += 1
		if randf() < raidChance(p):
			var lootG := int(p.loot * (0.6 + randf() * 0.6) * (0.5 if razed.has(id) else 1.0))
			var lootS := 2 + randi() % 4
			var back := SQUAD - (1 if randf() < 0.4 else 0)
			gold += lootG; souls += lootS; minions += back
			terror = minf(100.0, terror + 4); threat += 3
			razed[id] = 2
			r.append("Набег на %s удался: +%d золота, +%d душ%s." % [p.name, lootG, lootS, "" if back == SQUAD else ", один миньон не вернулся"])
		else:
			var back := randi() % 3
			minions += back
			threat += 1
			r.append("Набег на %s отбит. Вернулось миньонов: %d из %d." % [p.name, back, SQUAD])
	orders.clear()
	# доход
	var taxes := 0
	for id in owned:
		var p = province(id)
		if p != null: taxes += int(p.tax)
	if tribute > 0: r.append("Дань баронов: +%d золота." % tribute)
	if taxes > 0: r.append("Налоги с твоих земель: +%d золота." % taxes)
	gold += tribute + taxes
	# пленники работают в шахтах
	if prisoners > 0:
		var g2 := prisoners * 4
		gold += g2; r.append("Пленники в шахтах добыли %d золота." % g2)
	# миньоны едят
	var upkeep := minions / 4
	if upkeep > 0:
		if gold >= upkeep: gold -= upkeep; r.append("Прокорм гарнизона: −%d золота." % upkeep)
		else:
			gold = 0; minions = maxi(0, minions - 2); r.append("Казна пуста: двое миньонов сбежали от голода.")
	for k in razed.keys():
		razed[k] = int(razed[k]) - 1
		if razed[k] <= 0: razed.erase(k)
	threat += terror / 25.0
	terror = maxf(0.0, terror - 1.5)
	# новости на утро
	day += 1
	news = makeNews()
	phase = "morning"
	log.clear()
	report = r
	save()
	return r

func makeNews() -> Array:
	var wd := weekDay()
	var n: Array = []
	match wd:
		1: n.append("Новая неделя. Королевство зализывает раны.")
		2: n.append("Купцы объезжают твои земли стороной.")
		3: n.append("На стенах городов — листовки: «Награда за голову Владыки: %d золотых»." % (500 + int(threat) * 20))
		4: n.append("Гильдия авантюристов набирает опытных бойцов.")
		5: n.append("Дворецкий шепчет: кто-то из генералов недоволен.")
		6: n.append("Разведка: войско Королевства будет у ворот завтра.")
		7: n.append("Сегодня осада. Королевство привело армию и своего чемпиона.")
	if terror > 70: n.append("Люди боятся произносить твоё имя.")
	elif terror < 15: n.append("Над тобой посмеиваются в тавернах.")
	return n

## победа в осаде: провинция становится твоей
func annex() -> String:
	stats.weeks += 1
	threat = maxf(0.0, threat * 0.5)
	for p in PROVINCES:
		if not owned.has(p.id) and p.id != "capital":
			owned.append(p.id)
			razed.erase(p.id)
			save()
			return p.name
	save()
	return ""

# ===== сохранение =====
func to_dict() -> Dictionary:
	return {"day": day, "gold": gold, "souls": souls, "minions": minions, "terror": terror, "threat": threat,
		"tribute": tribute, "prisoners": prisoners, "owned": owned, "razed": razed, "news": news, "report": report, "stats": stats}

func save() -> void:
	Store.setItem(KEY, JSON.stringify(to_dict()))

func load_state() -> void:
	var raw = Store.getItem(KEY)
	var d = JSON.parse_string(raw) if raw is String else null
	if not (d is Dictionary): return
	day = int(d.get("day", 1)); gold = int(d.get("gold", 120)); souls = int(d.get("souls", 0)); minions = int(d.get("minions", 20))
	terror = float(d.get("terror", 10)); threat = float(d.get("threat", 0)); tribute = int(d.get("tribute", 0)); prisoners = int(d.get("prisoners", 0))
	owned = (d.get("owned", []) as Array).duplicate()
	razed = (d.get("razed", {}) as Dictionary).duplicate()
	news = (d.get("news", []) as Array).duplicate()
	report = (d.get("report", []) as Array).duplicate()
	var st = d.get("stats", {})
	if st is Dictionary:
		for k in st: stats[k] = int(st[k])
	phase = "morning"

func reset() -> void:
	day = 1; phase = "morning"; gold = 120; souls = 0; minions = 20; terror = 10.0; threat = 0.0
	tribute = 0; prisoners = 0; owned = []; razed = {}; orders = []; log = []; report = []
	news = ["Ты взошёл на трон. Королевство людей ещё не знает, что его ждёт."]
	stats = {"heroes": 0, "executions": 0, "raids": 0, "weeks": 0, "visitors": 0}
	save()
