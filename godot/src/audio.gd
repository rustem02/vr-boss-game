## Порт audio.js. Звуки: записанные сэмплы Meta Open Sound (CC0, res://assets/sfx/<имя>.ogg)
## + процедурные слои. Процедурные звуки WebAudio (осцилляторы, шум, биквад-фильтры, огибающие)
## заранее просчитываются в AudioStreamWAV (16 бит, RATE Гц) и кэшируются по параметрам;
## фоновый поток прогревает кэш в init(). Музыка (startMusic) — тоже просчитанная петля.
## Sfx — Node: Game добавляет его в дерево (нужен _process для задержек, огибающих петель и музыки).
## API как в JS: init()/unlock(), play(name, vol, rate, delay, loop) -> handle|null, playR, loop(name, vol, rate)
## -> handle с set(v, r)/stop(), tone, noiseHit, swing, hit, ..., startMusic, stopMusic,
## поля volume, master.gain.value (громкость шины "Sfx" = 0.5 * volume), buf, last, ctx, music.
class_name Sfx
extends Node

const RATE := 22050
const POOL := 32
const SFX_DIR := "res://assets/sfx/"
const SFX_NAMES := [
	"ANMLDog_DogBark_OS_01", "CERMImpt_CeramicSmallImpact_OS_01", "CHAINMvmt_ChainsCreepy_OS_01", "CREAHmn_GiantEffort_OS_01",
	"CREAHmn_OgreDeath_OS_01", "CREAMnstr_CreatureCreepy_OS_01", "CREAMnstr_CreatureCreepy_OS_02", "DSGNDron_DroneCreepy_OS_01",
	"DSGNImpt_ImpactCreepyReverb_OS_01", "DSGNImpt_ImpactCreepyReverb_OS_02", "DSGNImpt_ImpactCreepyReverb_OS_03",
	"FGHTImpt_PunchHarder_OS_01", "FGHTImpt_PunchHarder_OS_02", "GLASBrk_GlassBottleBreak_OS_01", "GOREBone_BonesBreaking_OS_01",
	"GOREBone_SkullCracking_OS_01", "GORESqsh_BloodSquishSlimy_OS_01", "GORESqsh_BloodSquishSlimy_OS_02", "LASRGun_LaserShootUI_OS_01",
	"LASRGun_LaserShootUI_OS_02", "MACHMisc_MachineHum_LOOP_01", "MAGSpel_MagicSpell_OS_01", "MAGSpel_MagicSpell_OS_02",
	"METLImpt_HammerAnvil_OS_01", "METLImpt_MetalHitSurface_OS_01", "SWSH_Swoosh_OS_01", "SWSH_Swoosh_OS_02", "UIMisc_Powerup_OS_01",
	"UIMisc_Powerup_OS_02", "VOXFem_Female01Death_OS_01", "VOXFem_Female01Hurt_OS_01", "VOXFem_Female01Hurt_OS_02",
	"VOXLaff_EvilLaugh_OS_01", "VOXMale_Male01DeathScream_OS_01", "VOXMale_Male01Death_OS_01", "VOXMale_Male01Hurt_OS_01",
	"VOXMale_Male01Hurt_OS_02", "VOXScrm_FemaleScream_OS_01", "VOXScrm_MaleScream_OS_01", "WEAPAxe_WoodCutAxe_OS_01",
	"WEAPSwrd_SwordClash_OS_01", "WEAPSwrd_Sword_OS_01", "WHSH_WhooshMedium_OS_01", "WHSH_WhooshMedium_OS_02",
	"WHSH_WhooshMedium_OS_03", "WOODImpt_LargeWoodDrop_OS_01",
]

const MAT := {
	"wood": {"hit": ["WEAPAxe_WoodCutAxe_OS_01", "WOODImpt_LargeWoodDrop_OS_01"], "rate": [0.9, 1.15], "brk": ["WOODImpt_LargeWoodDrop_OS_01", "WEAPAxe_WoodCutAxe_OS_01"]},
	"stone": {"hit": ["FGHTImpt_PunchHarder_OS_01", "CERMImpt_CeramicSmallImpact_OS_01"], "rate": [0.5, 0.7], "brk": ["DSGNImpt_ImpactCreepyReverb_OS_02", "CERMImpt_CeramicSmallImpact_OS_01"]},
	"metal": {"hit": ["METLImpt_HammerAnvil_OS_01", "METLImpt_MetalHitSurface_OS_01"], "rate": [0.85, 1.1], "brk": ["METLImpt_HammerAnvil_OS_01", "METLImpt_MetalHitSurface_OS_01"]},
	"crystal": {"hit": ["GLASBrk_GlassBottleBreak_OS_01", "CERMImpt_CeramicSmallImpact_OS_01"], "rate": [1.1, 1.4], "brk": ["GLASBrk_GlassBottleBreak_OS_01"]},
	"bone": {"hit": ["GOREBone_BonesBreaking_OS_01"], "rate": [0.9, 1.1], "brk": ["GOREBone_SkullCracking_OS_01", "GOREBone_BonesBreaking_OS_01"]},
}

static func pick(a: Array): return a[randi() % a.size()]

# ---------------- вспомогательные классы ----------------
## AudioParam-подобный объект: menu.js делает sfx.master.gain.value = x
class Param extends RefCounted:
	var _on_set: Callable
	var value := 1.0:
		set(v):
			value = v
			if _on_set.is_valid(): _on_set.call(v)
	func _init(cb: Callable, v := 1.0) -> void:
		_on_set = cb; value = v

class Gain extends RefCounted:
	var gain: Param
	func _init(cb: Callable, v := 1.0) -> void: gain = Param.new(cb, v)

class Voice extends RefCounted:
	var player: AudioStreamPlayer
	var gen := 0
	var busy := false
	var loop := false
	var started := 0.0
	var gain := 1.0
	var mode := 0            # 0 — постоянная, 1 — экспоненциальная рампа, 2 — setTargetAtTime
	var r0 := 1.0; var r1 := 1.0; var rt0 := 0.0; var rt1 := 0.0
	var tgt := 1.0; var tau := 0.05
	var rate := 1.0; var rate_tgt := 1.0; var rate_mode := 0
	var stop_at := -1.0
	var base_db := 0.0

## Источник, который вернул play(): stop() и т.п.
class Src extends RefCounted:
	var sfx
	var v: Voice
	var g := 0
	func _init(s, voice: Voice) -> void: sfx = s; v = voice; g = voice.gen if voice else 0
	func alive() -> bool: return v != null and v.gen == g and v.busy
	func stop(when := 0.0) -> void:
		if not alive(): return
		if when <= 0.0: sfx._free_voice(v)
		else: v.stop_at = sfx._t() + when

## Петля (гул заряда, луч): set(v, r) / stop()
class LoopH extends RefCounted:
	var src: Src = null
	func _init(s: Src = null) -> void: src = s
	@warning_ignore("native_method_override")
	func set(v = null, r = null) -> void:
		if src == null or not src.alive(): return
		var V: Voice = src.v; var now: float = src.sfx._t()
		if v != null:
			V.mode = 2; V.tgt = maxf(0.0001, float(v)); V.tau = 0.05
		if r != null:
			V.rate_mode = 2; V.rate_tgt = float(r)
	func stop() -> void:
		if src == null or not src.alive(): return
		var V: Voice = src.v; var now: float = src.sfx._t()
		V.mode = 2; V.tgt = 0.0001; V.tau = 0.08
		V.stop_at = now + 0.4

# ---------------- состояние ----------------
var ctx := false          # «AudioContext» создан (init)
var master: Gain
var music = null
var buf := {}
var last := {}
var volume := 1.0
var noise := PackedFloat32Array()
var _voices: Array[Voice] = []
var _pending := []        # [время старта, функция]
var _loopbuf := {}
var _bus := "Master"
var _cache := {}
var _mutex := Mutex.new()
var _warm_task := -1
var _collect = null       # при прогреве: сюда складываются спецификации вместо проигрывания

func _init() -> void:
	name = "Sfx"
	master = Gain.new(_apply_master, 0.5)
	for i in POOL:
		var v := Voice.new()
		v.player = AudioStreamPlayer.new()
		add_child(v.player)
		_voices.append(v)

func _t() -> float: return Time.get_ticks_usec() / 1000000.0

func _apply_master(v: float) -> void:
	var i := AudioServer.get_bus_index(_bus)
	if i >= 0 and _bus != "Master": AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.00001, v)))

func _ensure_bus() -> void:
	var i := AudioServer.get_bus_index("Sfx")
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Sfx")
		AudioServer.set_bus_send(i, "Master")
	_bus = "Sfx"
	for v in _voices: v.player.bus = _bus
	if music != null: (music.player as AudioStreamPlayer).bus = _bus
	_apply_master(master.gain.value)

# ---------------- сэмплы ----------------
## Сэмпл: имя, громкость, скорость (высота), задержка. Возвращает источник (для петель) или null
func play(nm: String, vol := 0.6, rate := 1.0, delay := 0.0, loop_ := false):
	if _collect != null: return null
	var b = buf.get(nm)
	if not ctx or b == null: return null
	# одинаковый звук не чаще раза в 40 мс — иначе пачка ударов превращается в треск
	var now := _t()
	if not loop_ and last.has(nm) and now - float(last[nm]) < 0.04: return null
	last[nm] = now
	var stream: AudioStream = b
	if loop_:
		if not _loopbuf.has(nm):
			var lb: AudioStream = b.duplicate()
			if "loop" in lb: lb.set("loop", true)
			_loopbuf[nm] = lb
		stream = _loopbuf[nm]
	if delay > 0.0:
		_pending.append([now + delay, func(): _start(stream, vol, rate, loop_)])
		return Src.new(self, null)
	return _start(stream, vol, rate, loop_)

func _alloc() -> Voice:
	var best: Voice = null
	for v in _voices:
		if not v.busy or not v.player.playing and not v.loop:
			return v
	for v in _voices:
		if not v.loop and (best == null or v.started < best.started): best = v
	if best == null: best = _voices[0]
	return best

func _start(stream: AudioStream, vol: float, rate: float, loop_ := false) -> Src:
	var v := _alloc()
	v.player.stop()
	v.gen += 1; v.busy = true; v.loop = loop_
	v.started = _t(); v.stop_at = -1.0
	v.mode = 0; v.gain = vol; v.rate = rate; v.rate_mode = 0
	v.player.stream = stream
	v.player.pitch_scale = maxf(0.01, rate)
	v.player.volume_db = linear_to_db(maxf(0.000001, vol))
	v.player.play()
	return Src.new(self, v)

func _free_voice(v: Voice) -> void:
	v.player.stop(); v.busy = false; v.loop = false; v.gen += 1

func playR(names, vol := 0.6, lo := 0.9, hi := 1.1, delay := 0.0):
	return play(pick(names) if names is Array else str(names), vol, lo + randf() * (hi - lo), delay)

## Петля (гул заряда, луч): возвращает объект с set(v, r) и stop()
func loop(nm: String, vol := 0.4, rate := 1.0) -> LoopH:
	var s = play(nm, 0.0001, rate, 0.0, true)
	if s == null or not (s as Src).alive(): return LoopH.new(null)
	var V: Voice = s.v
	var t := _t()
	V.mode = 1; V.r0 = 0.0001; V.r1 = maxf(0.0001, vol); V.rt0 = t; V.rt1 = t + 0.15
	return LoopH.new(s)

func decodeAll() -> void:
	for k in SFX_NAMES:
		var p: String = SFX_DIR + k + ".ogg"
		if ResourceLoader.exists(p):
			var s = load(p)
			if s: buf[k] = s

func init() -> void:
	if ctx: return
	ctx = true
	_ensure_bus()
	master.gain.value = 0.5 * volume
	_make_noise()
	decodeAll()
	_prewarm()

## В браузере звук «разблокируется» жестом пользователя; здесь — то же, что init()
func unlock() -> void: init()

func _exit_tree() -> void:
	if _warm_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_warm_task); _warm_task = -1

# ---------------- обновление (задержки, огибающие петель, музыка) ----------------
func _process(dt: float) -> void:
	var now := _t()
	if not _pending.is_empty():
		var keep := []
		for p in _pending:
			if now >= float(p[0]): (p[1] as Callable).call()
			else: keep.append(p)
		_pending = keep
	for v in _voices:
		if not v.busy: continue
		if v.stop_at >= 0.0 and now >= v.stop_at: _free_voice(v); continue
		if not v.loop and not v.player.playing: v.busy = false; continue
		if v.mode == 1:
			var k := clampf((now - v.rt0) / maxf(1e-4, v.rt1 - v.rt0), 0.0, 1.0)
			v.gain = v.r0 * pow(v.r1 / v.r0, k)
			if k >= 1.0: v.mode = 0
			v.player.volume_db = linear_to_db(maxf(0.000001, v.gain))
		elif v.mode == 2:
			v.gain = v.tgt + (v.gain - v.tgt) * exp(-dt / v.tau)
			v.player.volume_db = linear_to_db(maxf(0.000001, v.gain))
		if v.rate_mode == 2:
			v.rate = v.rate_tgt + (v.rate - v.rate_tgt) * exp(-dt / 0.05)
			v.player.pitch_scale = maxf(0.01, v.rate)
	_music_update(now)

# ---------------- процедурные звуки ----------------
func _make_noise() -> void:
	if noise.size() > 0: return
	noise.resize(RATE)
	for i in RATE: noise[i] = randf() * 2 - 1

## Округление параметров для ключа кэша (3 значащие цифры)
static func _q(x: float) -> float:
	if x == 0.0: return 0.0
	var e := floori(log(absf(x)) / log(10.0)) - 2
	var m := pow(10.0, e)
	return roundf(x / m) * m

func _cached(key: String, render: Callable) -> AudioStreamWAV:
	_mutex.lock()
	var list = _cache.get(key)
	_mutex.unlock()
	# два варианта шума на ключ — звук не повторяется слово в слово
	if list != null and (list.size() >= 2 or not key.begins_with("n|")): return pick(list)
	var w := _to_wav(render.call())
	_mutex.lock()
	if not _cache.has(key): _cache[key] = []
	_cache[key].append(w)
	_mutex.unlock()
	return w

static func _to_wav(data: PackedFloat32Array) -> AudioStreamWAV:
	var n := data.size()
	var bytes := PackedByteArray(); bytes.resize(n * 2)
	for i in n:
		var x := clampf(data[i], -1.0, 1.0)
		bytes.encode_s16(i * 2, int(x * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w

func _play_wav(w: AudioStreamWAV, delay := 0.0) -> void:
	if delay > 0.0: _pending.append([_t() + delay, func(): _start(w, 1.0, 1.0)])
	else: _start(w, 1.0, 1.0)

## Огибающая _env: 0.0001 -> peak за a (эксп.), затем -> 0.0001 за dec (эксп.)
static func _env_fill(out: PackedFloat32Array, a: float, peak: float, dec: float) -> void:
	peak = maxf(peak, 0.0001)
	var n := out.size()
	var na := maxi(1, int(a * RATE)); var nd := maxi(1, int(dec * RATE))
	var g := 0.0001
	var m1 := pow(peak / 0.0001, 1.0 / na)
	var m2 := pow(0.0001 / peak, 1.0 / nd)
	for i in n:
		out[i] *= g
		if i < na: g *= m1
		elif i == na: g = peak * m2
		elif i < na + nd: g *= m2
		else: g = 0.0001

static func _type_id(t: String) -> int:
	match t:
		"square": return 1
		"sawtooth": return 2
		"triangle": return 3
	return 0

static func _blep(t: float, dt: float) -> float:
	if t < dt:
		t /= dt; return t + t - t * t - 1.0
	if t > 1.0 - dt:
		t = (t - 1.0) / dt; return t * t + t + t + 1.0
	return 0.0

## Осциллятор WebAudio (band-limited через PolyBLEP): частота exp-рампой f0 -> f1 за nd сэмплов
static func _osc(n: int, type: int, f0: float, f1: float, nd: int) -> PackedFloat32Array:
	var out := PackedFloat32Array(); out.resize(n)
	var f := f0
	var mul := pow(f1 / f0, 1.0 / maxi(1, nd))
	var ph := 0.0
	var inv := 1.0 / RATE
	for i in n:
		var dt := f * inv
		var x: float
		if type == 0: x = sin(ph * TAU)
		elif type == 1:
			x = 1.0 if ph < 0.5 else -1.0
			var p2 := ph + 0.5
			if p2 >= 1.0: p2 -= 1.0
			x += _blep(ph, dt) - _blep(p2, dt)
		elif type == 2:
			var p2 := ph + 0.5
			if p2 >= 1.0: p2 -= 1.0
			x = 2.0 * p2 - 1.0 - _blep(p2, dt)
		else:
			var p3 := ph + 0.25
			if p3 >= 1.0: p3 -= 1.0
			x = 1.0 - 4.0 * absf(p3 - 0.5)
		out[i] = x
		ph += dt
		if ph >= 1.0: ph -= 1.0
		if i < nd: f *= mul
		else: f = f1
	return out

## Биквад-фильтр WebAudio (Audio EQ Cookbook). Q для lowpass/highpass — в дБ, для bandpass — линейный.
## Частота — exp-рампа f0 -> f1 за nd сэмплов (f1 == f0 — без развёртки).
static func _biquad(x: PackedFloat32Array, type: String, f0: float, f1: float, nd: int, q: float) -> PackedFloat32Array:
	var n := x.size()
	var y := PackedFloat32Array(); y.resize(n)
	var f := f0
	var mul := pow(f1 / f0, 1.0 / maxi(1, nd))
	var b0 := 0.0; var b1 := 0.0; var b2 := 0.0; var a1 := 0.0; var a2 := 0.0
	var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0
	var qlin := pow(10.0, q / 20.0)
	for i in n:
		if i % 16 == 0:
			var fc := clampf(f, 10.0, RATE * 0.49)
			var w0 := TAU * fc / RATE
			var cw := cos(w0); var sw := sin(w0)
			var alpha: float
			var a0: float
			if type == "bandpass":
				alpha = sw / (2.0 * maxf(0.0001, q))
				a0 = 1.0 + alpha
				b0 = alpha / a0; b1 = 0.0; b2 = -alpha / a0
			elif type == "highpass":
				alpha = sw / (2.0 * qlin)
				a0 = 1.0 + alpha
				b0 = (1.0 + cw) / 2.0 / a0; b1 = -(1.0 + cw) / a0; b2 = b0
			else:
				alpha = sw / (2.0 * qlin)
				a0 = 1.0 + alpha
				b0 = (1.0 - cw) / 2.0 / a0; b1 = (1.0 - cw) / a0; b2 = b0
			a1 = -2.0 * cw / a0; a2 = (1.0 - alpha) / a0
		var xi := x[i]
		var yi := b0 * xi + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1; x1 = xi; y2 = y1; y1 = yi
		y[i] = yi
		if i < nd: f *= mul
		else: f = f1
	return y

static func render_tone(freq: float, dur: float, vol: float, type: String, slide: float) -> PackedFloat32Array:
	var n := int((dur + 0.05) * RATE)
	var out := _osc(n, _type_id(type), freq, maxf(20.0, freq * slide), int(dur * RATE))
	_env_fill(out, 0.01, vol, dur)
	return out

func render_noise(freq: float, q: float, dur: float, vol: float, type: String, sweep: float) -> PackedFloat32Array:
	_make_noise()
	var n := int((dur + 0.05) * RATE)
	var src := PackedFloat32Array(); src.resize(n)
	var off := int(randf() * 0.5 * RATE)
	var N := noise.size()
	for i in n: src[i] = noise[off + i] if off + i < N else 0.0
	var f1 := maxf(40.0, freq * sweep) if sweep != 0.0 else freq
	var out := _biquad(src, type, freq, f1, int(dur * RATE), q)
	_env_fill(out, 0.005, vol, dur)
	return out

func noiseHit(freq := 800.0, q := 1.0, dur := 0.2, vol := 0.5, type := "bandpass", sweep := 0.0) -> void:
	if _collect != null: _collect.append(["n", freq, q, dur, vol, type, sweep]); return
	if not ctx: return
	freq = _q(freq); vol = _q(vol)
	var key := "n|%s|%s|%s|%s|%s|%s" % [freq, q, dur, vol, type, sweep]
	_play_wav(_cached(key, func(): return render_noise(freq, q, dur, vol, type, sweep)))

func tone(freq: float, dur := 0.2, vol := 0.3, type := "sine", slide := 1.0, delay := 0.0) -> void:
	if _collect != null: _collect.append(["t", freq, dur, vol, type, slide]); return
	if not ctx: return
	freq = _q(freq); vol = _q(vol)
	var key := "t|%s|%s|%s|%s|%s" % [freq, dur, vol, type, slide]
	_play_wav(_cached(key, func(): return render_tone(freq, dur, vol, type, slide)), delay)

## Прогрев кэша процедурных звуков и музыки в фоновом потоке
func _prewarm() -> void:
	_collect = []
	swing(true); swing(false); hit(true); hit(false); clang(); magic(); zap(); boom(true); roar(); pop(); hurt(); arrow(); holy()
	slice(true); slice(false); thud(1); whoosh(); force(); forge(); unforge(); smash("stone", 1.0)
	var specs: Array = _collect
	_collect = null
	_warm_task = WorkerThreadPool.add_task(func():
		for s in specs:
			if s[0] == "t":
				var f := _q(s[1]); var v := _q(s[3])
				_cached("t|%s|%s|%s|%s|%s" % [f, s[2], v, s[4], s[5]], func(): return render_tone(f, s[2], v, s[4], s[5]))
			else:
				var f := _q(s[1]); var v := _q(s[4])
				for rep in 2: _cached("n|%s|%s|%s|%s|%s|%s" % [f, s[2], s[3], v, s[5], s[6]], func(): return render_noise(f, s[2], s[3], v, s[5], s[6]))
		_music_wav("dark"); _music_wav("hero")
	, false, "sfx prewarm")

func _env(_g, _t0, _a, _peak, _dec) -> void: pass # в JS — огибающая GainNode; здесь огибающая запекается (_env_fill)

# ---------------- звуки игры (как в audio.js) ----------------
func swing(heavy := false) -> void:
	if playR(["SWSH_Swoosh_OS_01", "SWSH_Swoosh_OS_02"] if heavy else ["WHSH_WhooshMedium_OS_01", "WHSH_WhooshMedium_OS_02", "WHSH_WhooshMedium_OS_03"], 0.7 if heavy else 0.5, 0.7 if heavy else 0.95, 0.85 if heavy else 1.2) == null:
		noiseHit(500 if heavy else 1400, 0.8, 0.35 if heavy else 0.18, 0.35, "bandpass", 0.4 if heavy else 2.5)
func hit(heavy := false) -> void:
	tone(90 if heavy else 160, 0.25, 0.4, "sine", 0.4)
	if playR(["FGHTImpt_PunchHarder_OS_01", "FGHTImpt_PunchHarder_OS_02"], 0.9 if heavy else 0.6, 0.7 if heavy else 0.95, 0.85 if heavy else 1.15) == null:
		noiseHit(600 if heavy else 2200, 1, 0.12, 0.45)
func clang() -> void:
	if playR(["WEAPSwrd_SwordClash_OS_01", "METLImpt_MetalHitSurface_OS_01"], 0.6, 0.9, 1.15) == null:
		tone(1800, 0.3, 0.12, "triangle", 0.98); tone(2600, 0.25, 0.08, "triangle", 0.97)
	noiseHit(4000, 2, 0.08, 0.2)
func magic() -> void:
	tone(300, 0.4, 0.1, "sawtooth", 3)
	if playR(["MAGSpel_MagicSpell_OS_01", "MAGSpel_MagicSpell_OS_02"], 0.55, 0.9, 1.15) == null:
		tone(450, 0.5, 0.12, "square", 2.2, 0.02); noiseHit(3000, 4, 0.3, 0.15, "bandpass", 0.3)
func zap() -> void:
	if playR(["LASRGun_LaserShootUI_OS_01", "LASRGun_LaserShootUI_OS_02"], 0.5, 0.6, 0.9) == null:
		for i in 4: noiseHit(2500 + randf() * 3000, 6, 0.08, 0.3, "bandpass", 0.5)
	tone(120, 0.3, 0.2, "sawtooth", 0.5)
func boom(big := false) -> void:
	tone(60, 0.7, 0.6, "sine", 0.3); noiseHit(300, 0.7, 0.6, 0.5, "lowpass", 0.2)
	playR(["DSGNImpt_ImpactCreepyReverb_OS_01", "DSGNImpt_ImpactCreepyReverb_OS_02", "DSGNImpt_ImpactCreepyReverb_OS_03"], 1.0 if big else 0.75, 0.6 if big else 0.8, 0.7 if big else 1.05)
func roar() -> void:
	tone(80, 1.0, 0.4, "sawtooth", 0.6); noiseHit(400, 0.5, 0.9, 0.4, "lowpass", 0.4)
	if play("CREAHmn_GiantEffort_OS_01", 1, 0.62) == null: tone(110, 0.9, 0.4, "square", 0.5)
	play("CREAMnstr_CreatureCreepy_OS_01", 0.6, 0.55, 0.05)
func laugh() -> void: play("VOXLaff_EvilLaugh_OS_01", 0.8, 0.75)
func pop() -> void: tone(600, 0.15, 0.2, "sine", 2.5); noiseHit(5000, 3, 0.1, 0.15)
func hurt() -> void:
	if play("CREAHmn_GiantEffort_OS_01", 0.7, 0.9 + randf() * 0.2) == null: tone(200, 0.3, 0.35, "square", 0.5)
	noiseHit(800, 1, 0.2, 0.25)
func arrow() -> void: noiseHit(3000, 3, 0.15, 0.2, "bandpass", 0.5); tone(700, 0.1, 0.1, "triangle", 0.6)
func holy() -> void:
	var fs := [523, 659, 784, 1046]
	for i in fs.size(): tone(fs[i], 1.6, 0.08, "sine", 1.0, i * 0.08)
	play("UIMisc_Powerup_OS_02", 0.4, 0.7)
func slice(big := false) -> void:
	if playR(["WEAPSwrd_Sword_OS_01"], 0.8 if big else 0.6, 0.75 if big else 0.95, 0.9 if big else 1.2) == null:
		noiseHit(1200 if big else 2400, 1.5, 0.3 if big else 0.18, 0.45, "bandpass", 0.6)
	playR(["GORESqsh_BloodSquishSlimy_OS_01", "GORESqsh_BloodSquishSlimy_OS_02"], 0.7 if big else 0.45, 0.9, 1.2, 0.02)
	noiseHit(500, 0.6, 0.25, 0.2, "lowpass", 0.5)
func thud(k := 1.0) -> void:
	tone(60 + 30 * k, 0.25, 0.2 + 0.25 * k, "sine", 0.5)
	if playR("WOODImpt_LargeWoodDrop_OS_01", 0.25 + 0.4 * k, 0.55, 0.75) == null: noiseHit(300, 0.8, 0.15, 0.25 * k + 0.1, "lowpass", 0.4)
func whoosh() -> void:
	if playR(["SWSH_Swoosh_OS_01", "SWSH_Swoosh_OS_02"], 0.6, 0.6, 0.8) == null: noiseHit(900, 0.7, 0.4, 0.25, "bandpass", 3)
func force() -> void:
	tone(160, 0.5, 0.3, "sawtooth", 0.4); noiseHit(700, 0.5, 0.5, 0.4, "lowpass", 0.3)
	playR(["MAGSpel_MagicSpell_OS_02"], 0.7, 0.5, 0.6); playR("SWSH_Swoosh_OS_01", 0.6, 0.6, 0.7)
func shatter() -> void:
	if playR("GLASBrk_GlassBottleBreak_OS_01", 0.7, 0.8, 1.2) == null:
		for i in 6: tone(1500 + randf() * 2500, 0.4, 0.1, "triangle", 0.7, i * 0.03)
	noiseHit(5000, 1, 0.5, 0.25)
## оружие собирается из частиц / рассыпается
func forge() -> void: play("UIMisc_Powerup_OS_02", 0.32, 1.6 + randf() * 0.2); tone(520, 0.25, 0.06, "sine", 2.2)
func unforge() -> void: playR(["MAGSpel_MagicSpell_OS_01", "MAGSpel_MagicSpell_OS_02"], 0.22, 1.5, 1.8); tone(900, 0.3, 0.05, "sine", 0.4)
func chargeFull(big := false) -> void: play("UIMisc_Powerup_OS_01", 0.7 if big else 0.35, 0.8 if big else 1.3)
## Удар по предмету и его разрушение — звук по материалу
func impact(mat = "stone", vol := 0.6) -> void:
	var M: Dictionary = MAT.get(mat, MAT.stone)
	playR(M.hit, 0.2 + 0.6 * vol, M.rate[0], M.rate[1])
func smash(mat = "stone", size := 0.5) -> void:
	var M: Dictionary = MAT.get(mat, MAT.stone)
	playR(M.brk, 0.5 + 0.5 * size, M.rate[0] * (1.1 - size * 0.4), M.rate[1] * (1.1 - size * 0.4))
	if mat == "stone" or mat == "crystal": playR("CERMImpt_CeramicSmallImpact_OS_01", 0.5, 0.6, 1.0, 0.06)
	if size > 0.7: tone(55, 0.6, 0.4, "sine", 0.4)
func creature(kind, attack := false) -> void:
	if kind == "wolf": playR("ANMLDog_DogBark_OS_01", 0.8 if attack else 0.5, 0.7 if attack else 0.8, 0.85 if attack else 1.0)
	else:
		var lo := 1.6 if kind == "rat" else (2.2 if kind == "wasp" else 1.0)
		var hi := 2.0 if kind == "rat" else (2.6 if kind == "wasp" else 1.3)
		playR(["CREAMnstr_CreatureCreepy_OS_01", "CREAMnstr_CreatureCreepy_OS_02"], 0.6 if attack else 0.35, lo, hi)

static func _f(o, k: String):
	if o == null: return null
	if o is Dictionary: return o.get(k)
	if o is Object and is_instance_valid(o): return o.get(k)
	return null

func death(e) -> void:
	if e == null: return
	if _f(e, "beast"):
		creature(_f(_f(e, "def"), "creature"), true); return
	if _f(e, "undead"):
		playR(["GOREBone_BonesBreaking_OS_01", "GOREBone_SkullCracking_OS_01"], 0.7, 0.8, 1.1); return
	var ch = _f(e, "ch")
	var fem: bool = ch != null and bool(_f(ch, "female"))
	var race = _f(ch, "race")
	var big: bool = ch != null and (race == "orc" or race == "dwarf")
	if randf() < 0.5: playR(["VOXFem_Female01Death_OS_01", "VOXScrm_FemaleScream_OS_01"] if fem else ["VOXMale_Male01Death_OS_01", "VOXMale_Male01DeathScream_OS_01", "VOXScrm_MaleScream_OS_01"], 0.6, 0.75 if big else 0.95, 0.85 if big else 1.1)
	else: playR(["VOXFem_Female01Hurt_OS_01", "VOXFem_Female01Hurt_OS_02"] if fem else ["VOXMale_Male01Hurt_OS_01", "VOXMale_Male01Hurt_OS_02"], 0.55, 0.75 if big else 0.95, 0.85 if big else 1.1)
func ogre() -> void: play("CREAHmn_OgreDeath_OS_01", 0.8, 0.9)

# ---------------- музыка ----------------
## Тёмный гул (пила + 2 треугольника через НЧ 400 Гц) и ритм: квадратная нота через НЧ 1200 Гц
## каждые 320 мс (герой — 230 мс), на каждый 4-й шаг — «бочка» 110->40 Гц. Петля просчитана целиком.
func _music_wav(mode: String) -> AudioStreamWAV:
	var key := "music|" + mode
	_mutex.lock()
	var have = _cache.get(key)
	_mutex.unlock()
	if have != null: return have[0]
	var hero := mode == "hero"
	var notes := [65.4, 82.4, 98.0, 110.0] if hero else [55.0, 65.4, 73.4, 82.4, 61.7]
	var iv := 0.23 if hero else 0.32
	var steps := 28 if hero else 20
	var N := int(steps * iv * RATE)
	var X := int(0.1 * RATE)
	var mix := PackedFloat32Array(); mix.resize(N + X)
	var oscs := [[notes[0], 2, 0.3], [notes[0] * 1.5, 3, 0.15], [notes[0] * 2.01, 3, 0.15]]
	for o in oscs:
		var w := _osc(N + X, o[1], o[0], o[0], 0)
		w = _biquad(w, "lowpass", 400.0, 400.0, 0, 1.0)
		var g: float = o[2]
		for i in N + X: mix[i] += w[i] * g
	# шов петли: хвост плавно переходит в начало
	var out := PackedFloat32Array(); out.resize(N)
	for i in N: out[i] = mix[i]
	for i in X:
		var k := float(i) / X
		out[i] = mix[i] * k + mix[N + i] * (1.0 - k)
	for s in steps:
		var t0 := int(s * iv * RATE)
		var f: float = notes[s % notes.size()] * 4
		var nn := int(0.4 * RATE)
		var w := _osc(nn, 1, f, f, 0)
		w = _biquad(w, "lowpass", 1200.0, 1200.0, 0, 1.0)
		_env_fill(w, 0.01, 0.06, 0.35)
		for i in nn: out[(t0 + i) % N] += w[i]
		if s % 4 == 0:
			var kn := int(0.3 * RATE)
			var kw := _osc(kn, 0, 110.0, 40.0, int(0.2 * RATE))
			_env_fill(kw, 0.005, 0.5, 0.25)
			for i in kn: out[(t0 + i) % N] += kw[i]
	for i in N: out[i] *= 0.22   # out.gain после нарастания
	var wav := _to_wav(out)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = N
	_mutex.lock()
	_cache[key] = [wav]
	_mutex.unlock()
	return wav

func _music_ready(mode: String) -> bool:
	_mutex.lock()
	var ok := _cache.has("music|" + mode)
	_mutex.unlock()
	return ok

func startMusic(mode := "dark") -> void:
	if not ctx: return
	stopMusic()
	var pl := AudioStreamPlayer.new()
	pl.bus = _bus
	add_child(pl)
	music = {"mode": mode, "state": "wait", "t0": _t(), "g": 0.0001 / 0.22, "player": pl}
	_music_update(_t())

func stopMusic() -> void:
	if music == null: return
	var M = music
	music = null
	if M.state == "play":
		M.state = "fade"; M.t0 = _t(); M.g0 = M.g
		_fading.append(M)
	else:
		(M.player as Node).queue_free()

var _fading := []

func _music_update(now: float) -> void:
	var M = music
	if M != null and M.state == "wait":
		# петлю считает фоновый поток прогрева; если его нет — считаем сразу
		if _music_ready(M.mode) or _warm_task < 0 or WorkerThreadPool.is_task_completed(_warm_task):
			var pl: AudioStreamPlayer = M.player
			pl.stream = _music_wav(M.mode)
			pl.volume_db = linear_to_db(M.g)
			pl.play()
			M.state = "play"; M.t0 = now
	if M != null and M.state == "play":
		# out.gain: 0.0001 -> 0.22 экспоненциально за 2 с (0.22 уже запечено в петлю)
		var k := clampf((now - float(M.t0)) / 2.0, 0.0, 1.0)
		M.g = (0.0001 / 0.22) * pow(0.22 / 0.0001, k)
		(M.player as AudioStreamPlayer).volume_db = linear_to_db(M.g)
	for i in range(_fading.size() - 1, -1, -1):
		var F = _fading[i]
		var k := now - float(F.t0)
		if k >= 1.1:
			(F.player as Node).queue_free(); _fading.remove_at(i)
		else:
			var g := float(F.g0) * pow((0.0001 / 0.22) / maxf(1e-6, float(F.g0)), minf(1.0, k))
			(F.player as AudioStreamPlayer).volume_db = linear_to_db(maxf(1e-6, g))
