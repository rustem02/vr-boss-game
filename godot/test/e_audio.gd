extends Node
## Аудио-тест (headless): просчёт всех процедурных звуков, пики/длины, вызовы всех методов Sfx.
func _stat(nm: String, d: PackedFloat32Array) -> void:
	var peak := 0.0; var nan := false; var rms := 0.0
	for x in d:
		if is_nan(x) or is_inf(x): nan = true
		peak = maxf(peak, absf(x)); rms += x * x
	rms = sqrt(rms / maxi(1, d.size()))
	print("%-34s len=%.3fs peak=%.3f rms=%.4f %s" % [nm, d.size() / float(Sfx.RATE), peak, rms, "NaN!" if nan else ("SILENT!" if peak < 1e-3 else "ok")])

func _ready():
	var s := Sfx.new()
	add_child(s)
	var t0 := Time.get_ticks_msec()
	s._make_noise()
	s._collect = []
	s.swing(true); s.swing(false); s.hit(true); s.hit(false); s.clang(); s.magic(); s.zap(); s.boom(true); s.roar(); s.pop(); s.hurt(); s.arrow(); s.holy()
	s.slice(true); s.slice(false); s.thud(1); s.thud(0.2); s.whoosh(); s.force(); s.shatter(); s.forge(); s.unforge(); s.smash("stone", 1.0)
	var specs: Array = s._collect
	s._collect = null
	print("specs: ", specs.size())
	for sp in specs:
		var t1 := Time.get_ticks_msec()
		var d: PackedFloat32Array
		if sp[0] == "t": d = Sfx.render_tone(sp[1], sp[2], sp[3], sp[4], sp[5])
		else: d = s.render_noise(sp[1], sp[2], sp[3], sp[4], sp[5], sp[6])
		_stat(str(sp).substr(0, 34), d)
	print("render all ms: ", Time.get_ticks_msec() - t0)
	var t2 := Time.get_ticks_msec()
	var md: AudioStreamWAV = s._music_wav("dark")
	var mh: AudioStreamWAV = s._music_wav("hero")
	print("music render ms: ", Time.get_ticks_msec() - t2, " dark bytes ", md.data.size(), " hero bytes ", mh.data.size())
	for w in [md, mh]:
		var peak := 0
		for i in range(0, w.data.size(), 2): peak = maxi(peak, absi(w.data.decode_s16(i)))
		print("music peak ", peak / 32767.0)
	# полноценный путь: init + вызовы
	s.init()
	print("samples loaded: ", s.buf.size())
	s.swing(true); s.hit(false); s.clang(); s.magic(); s.zap(); s.boom(false); s.roar(); s.laugh(); s.pop(); s.hurt(); s.arrow(); s.holy()
	s.slice(true); s.thud(0.5); s.whoosh(); s.force(); s.shatter(); s.forge(); s.unforge(); s.chargeFull(true)
	s.impact("wood", 0.5); s.smash("crystal", 0.9); s.creature("wolf", true); s.creature("rat", false)
	s.death({"beast": true, "def": {"creature": "wasp"}}); s.death({"undead": true}); s.death({"ch": {"female": true, "race": "orc"}}); s.ogre()
	var r1 = s.play("CHAINMvmt_ChainsCreepy_OS_01", 0.5); var r2 = s.play("CHAINMvmt_ChainsCreepy_OS_01", 0.5)
	print("throttle: first=", r1 != null, " second(null expected)=", r2 == null)
	var hum = s.loop("MACHMisc_MachineHum_LOOP_01", 0.4, 1.0)
	hum.set(0.3, 1.2); hum.set(0.5)
	s.master.gain.value = 0.25
	s.startMusic("hero")
	await get_tree().create_timer(0.5).timeout
	print("hum alive ", hum.src.alive(), " gain ", hum.src.v.gain, " rate ", hum.src.v.rate)
	hum.stop()
	s.startMusic("dark")
	await get_tree().create_timer(0.6).timeout
	print("hum after stop alive=", hum.src.alive(), " music=", s.music.state, " fading=", s._fading.size())
	s.stopMusic()
	await get_tree().create_timer(1.3).timeout
	print("fading after=", s._fading.size(), " busy voices=", s._voices.filter(func(v): return v.busy).size())
	print("AUDIO_DONE")
	get_tree().quit()
