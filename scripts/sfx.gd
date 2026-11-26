extends Node
## Autoload: small UI sounds synthesised in code (no audio files needed). Press M to mute.

const RATE := 22050

var muted := false
var volume := 0.55
var ambience_enabled := true
var music_enabled := true
var music_vol := 0.5
var sfx_vol := 0.8
var _music: AudioStreamWAV
var _music_player: AudioStreamPlayer
var _music_gain := 0.0
var music_duck := 0.0       # 0 menu .. 1 in a shift (music sits lower under the action)
var _wind: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _amb_thread: Thread
var _amb_gain := 0.0
var _sting: AudioStreamWAV
var _sting_player: AudioStreamPlayer
var _sting_pending := false
var _sounds := {}
var _players: Array = []
var _next := 0
var _last_play := {}


func _ready() -> void:
	_sounds["hover"] = _make([[1500.0, 0.018, 0.10]])
	_sounds["click"] = _make([[820.0, 0.045, 0.28], [1240.0, 0.03, 0.18]])
	_sounds["confirm"] = _make([[660.0, 0.07, 0.26], [990.0, 0.11, 0.26]])
	_sounds["alert"] = _make([[560.0, 0.11, 0.26], [420.0, 0.16, 0.26]])
	_sounds["error"] = _make([[200.0, 0.14, 0.30]], true)
	_sounds["tick"] = _make([[1100.0, 0.02, 0.14]])
	_sounds["thunder"] = _make_thunder()
	_sounds["roar"] = _make_roar()
	_sounds["touchdown"] = _make_touchdown()
	_sounds["beep"] = _make([[1000.0, 0.09, 0.22], [0.0, 0.07, 0.0], [1000.0, 0.09, 0.22]], true)
	_sounds["tug"] = _make_tug()
	_sounds["depart"] = _make([[784.0, 0.08, 0.20], [1047.0, 0.08, 0.20], [1319.0, 0.18, 0.22]])
	_sounds["challenge"] = _make([[523.0, 0.09, 0.24], [659.0, 0.09, 0.24], [784.0, 0.09, 0.24], [1047.0, 0.30, 0.26]])
	_load_files()
	_balance_levels()
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	# ambience beds are generated off the main thread so start-up stays instant
	_amb_thread = Thread.new()
	_amb_thread.start(_build_ambience)


## Target loudness (RMS, 0 to 1) for each effect. Interface ticks are quiet, confirmations and chimes sit in the middle,
## and the big physical sounds (jet roar, touchdown, thunder) are loudest. Measured, not guessed: see SoundLevels.
const LEVELS := {"hover": 0.03, "tick": 0.04, "click": 0.06, "beep": 0.08, "tug": 0.07, "error": 0.09, "confirm": 0.09, "depart": 0.09,
		"alert": 0.10, "challenge": 0.10, "roar": 0.11, "touchdown": 0.13, "thunder": 0.14}


func _balance_levels() -> void:
	for k in LEVELS:
		if _sounds.has(k) and _sounds[k] is AudioStreamWAV:
			SoundLevels.normalise(_sounds[k], LEVELS[k])


## Measured RMS and peak of every balanced effect, for the self-test.
func level_report() -> Dictionary:
	var out := {}
	for k in LEVELS:
		if _sounds.has(k) and _sounds[k] is AudioStreamWAV:
			out[k] = {"rms": SoundLevels.rms(_sounds[k]), "peak": SoundLevels.peak(_sounds[k]), "target": LEVELS[k]}
	return out


func _exit_tree() -> void:
	if _amb_thread != null and _amb_thread.is_started():
		_amb_thread.wait_to_finish()


## Seamless loop of filtered white noise. "rain" is broadband hiss plus random droplets,
## "wind" is slowly gusting low-pass noise. The end is cross-faded into the start.
func _noise_loop(kind: String, seconds: float, rate: int, seed_v: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := int(rate * seconds)
	var fade := int(rate * 0.4)
	var gen := PackedFloat32Array()
	gen.resize(n + fade)
	var lp1 := 0.0
	var lp2 := 0.0
	var hp := 0.0
	var drop := 0.0
	var drop_lp := 0.0
	for i in n + fade:
		var w := rng.randf() * 2.0 - 1.0
		var v := 0.0
		if kind == "rain":
			lp1 += (w - lp1) * 0.50
			hp += (lp1 - hp) * 0.11
			v = (lp1 - hp) * 0.55
			if rng.randf() < 0.0030:
				drop = rng.randf_range(0.4, 1.0)
			drop *= 0.90
			drop_lp += ((rng.randf() * 2.0 - 1.0) * drop - drop_lp) * 0.55
			v += drop_lp * 1.4
			v *= 0.82 + 0.18 * sin(TAU * 3.0 * float(i) / n)
		else:
			lp1 += (w - lp1) * 0.035
			lp2 += (lp1 - lp2) * 0.05
			v = lp2 * 12.0
			v *= 0.62 + 0.38 * sin(TAU * 1.0 * float(i) / n + 0.7) * sin(TAU * 2.0 * float(i) / n)
		gen[i] = v
	var out := PackedFloat32Array()
	out.resize(n)
	var peak := 0.0001
	for i in n:
		var vv := gen[i]
		if i < fade:
			var tt := float(i) / fade
			vv = gen[i] * tt + gen[n + i] * (1.0 - tt)
		out[i] = vv
		peak = maxf(peak, absf(vv))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var q := int(clampf(out[i] / peak * 0.85, -1.0, 1.0) * 32767.0)
		data[i * 2] = q & 0xFF
		data[i * 2 + 1] = (q >> 8) & 0xFF
	var wv := AudioStreamWAV.new()
	wv.format = AudioStreamWAV.FORMAT_16_BITS
	wv.mix_rate = rate
	wv.stereo = false
	wv.data = data
	wv.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wv.loop_begin = 0
	wv.loop_end = n
	return wv


## Distant thunder: a very low rumble that swells and rolls away.
func _make_thunder() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var secs := 3.6
	var n := int(RATE * secs)
	var lp1 := 0.0
	var lp2 := 0.0
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		lp1 += ((rng.randf() * 2.0 - 1.0) - lp1) * 0.020
		lp2 += (lp1 - lp2) * 0.035
		var env := minf(t / 0.25, 1.0) * exp(-t * 1.05) * (0.65 + 0.35 * sin(t * 7.0 + sin(t * 2.3) * 2.0))
		var q := int(clampf(lp2 * 24.0 * env, -1.0, 1.0) * 32767.0)
		data[i * 2] = q & 0xFF
		data[i * 2 + 1] = (q >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


## Deadserpent Studios sting: a low drone swells under the logo, a deep impact lands as it resolves,
## a snake-like hiss slides across, and cold metallic partials ring out.
func _make_sting() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var secs := 4.2
	var n := int(RATE * secs)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var ratios := [1.0, 2.76, 5.40, 8.93]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		var swell := smoothstep(0.0, 1.5, t) * (1.0 - smoothstep(3.2, 4.2, t))
		v += swell * (0.30 * sin(TAU * 55.0 * t) + 0.20 * sin(TAU * 82.5 * t + 0.5 * sin(TAU * 0.35 * t)) + 0.09 * sin(TAU * 110.3 * t))
		if t >= 0.85:
			var ti := t - 0.85
			v += 0.95 * sin(TAU * (44.0 + 34.0 * exp(-ti * 8.0)) * ti) * exp(-ti * 1.6)
			lp2 += ((rng.randf() * 2.0 - 1.0) - lp2) * 0.06
			v += lp2 * 3.0 * exp(-ti * 5.0)
			for k in 4:
				v += 0.075 * sin(TAU * 196.0 * ratios[k] * ti) * exp(-ti * (1.2 + 0.55 * k))
		var w := rng.randf() * 2.0 - 1.0
		lp += (w - lp) * 0.55
		var hiss_env := smoothstep(1.05, 1.55, t) * (1.0 - smoothstep(2.1, 3.0, t))
		v += (w - lp) * 0.16 * hiss_env * (0.6 + 0.4 * sin(TAU * 7.0 * t))
		buf[i] = v
	var peak := 0.0001
	for i in n:
		peak = maxf(peak, absf(buf[i]))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var q := int(clampf(buf[i] / peak * 0.9, -1.0, 1.0) * 32767.0)
		data[i * 2] = q & 0xFF
		data[i * 2 + 1] = (q >> 8) & 0xFF
	var wv := AudioStreamWAV.new()
	wv.format = AudioStreamWAV.FORMAT_16_BITS
	wv.mix_rate = RATE
	wv.stereo = false
	wv.data = data
	return wv


func play_sting() -> void:
	if _sting == null:
		_sting_pending = true
		return
	if muted:
		return
	if _sting_player == null:
		_sting_player = AudioStreamPlayer.new()
		add_child(_sting_player)
	_sting_player.stream = _sting
	_sting_player.volume_db = linear_to_db(maxf(volume, 0.05)) + 2.0
	_sting_player.play()


func _sting_ready(w: AudioStreamWAV) -> void:
	_sting = w
	if _sting_pending:
		_sting_pending = false
		play_sting()


## Jet take-off roar: filtered noise that swells, with a rising turbine whine.
func _make_roar() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var secs := 5.5
	var n := int(RATE * secs)
	var lp := 0.0
	var lp2 := 0.0
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var swell := smoothstep(0.0, 3.2, t) * (1.0 - smoothstep(3.6, 5.5, t))
		var a := 0.04 + 0.16 * swell
		lp += ((rng.randf() * 2.0 - 1.0) - lp) * a
		lp2 += (lp - lp2) * 0.35
		var whine := sin(TAU * (520.0 + 900.0 * swell) * t) * 0.05 * swell
		var q := int(clampf((lp2 * 1.7 + whine) * swell, -1.0, 1.0) * 32767.0)
		data[i * 2] = q & 0xFF
		data[i * 2 + 1] = (q >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


## Pushback tug: a low diesel rumble with a slow pulse, about a second and a half.
func _make_tug() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var n := int(RATE * 1.5)
	var lp := 0.0
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		lp += ((rng.randf() * 2.0 - 1.0) - lp) * 0.06
		var pulse := 0.6 + 0.4 * sin(TAU * 9.0 * t)
		var tone := sin(TAU * 58.0 * t) * 0.35 + sin(TAU * 116.0 * t) * 0.12
		var env := smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(1.1, 1.5, t))
		var q := int(clampf((lp * 1.6 + tone) * pulse * env, -1.0, 1.0) * 32767.0)
		data[i * 2] = q & 0xFF
		data[i * 2 + 1] = (q >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


## Touchdown: tyre chirp and a short low thump.
func _make_touchdown() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var n := int(RATE * 1.4)
	var lp := 0.0
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		lp += ((rng.randf() * 2.0 - 1.0) - lp) * 0.5
		var chirp := lp * 0.5 * exp(-t * 4.0) * (1.0 if t < 0.5 else 0.0)
		var thump := sin(TAU * 62.0 * t) * 0.8 * exp(-t * 9.0)
		var q := int(clampf(chirp + thump, -1.0, 1.0) * 32767.0)
		data[i * 2] = q & 0xFF
		data[i * 2 + 1] = (q >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


## Calm ambient bed for the whole game: four chords over eight bars, slow pad, soft pluck, low bass.
## Built on a worker thread; every voice wraps modulo the loop so it repeats without a seam.
func _make_music() -> AudioStreamWAV:
	var rate := 16000
	var bpm := 72.0
	var beat := 60.0 / bpm
	var bar := beat * 4.0
	var bars := 8
	var n := int(rate * bar * bars)
	var chords := [
		[220.00, 261.63, 329.63, 392.00],   # Am7
		[174.61, 220.00, 261.63, 329.63],   # Fmaj7
		[130.81, 196.00, 261.63, 329.63],   # Cmaj7
		[196.00, 246.94, 293.66, 349.23],   # G7sus
	]
	var roots := [110.0, 87.31, 65.41, 98.0]
	var buf := PackedFloat32Array()
	buf.resize(n)
	var step := beat * 0.5
	for i in n:
		var t := float(i) / rate
		var bi := int(t / bar)
		var u := fposmod(t, bar) / bar
		var ci: int = bi % 4
		var pi: int = (bi + 3) % 4
		var w := smoothstep(0.0, 0.22, u)
		var v := 0.0
		for k in 4:
			var fc: float = chords[ci][k]
			var fp: float = chords[pi][k]
			v += (sin(TAU * fc * t) + 0.35 * sin(TAU * fc * 2.003 * t)) * w * 0.07
			v += (sin(TAU * fp * t) + 0.35 * sin(TAU * fp * 2.003 * t)) * (1.0 - w) * 0.07
		var wb := smoothstep(0.0, 0.1, u) * (1.0 - smoothstep(0.6, 1.0, u))
		v += sin(TAU * roots[ci] * t) * 0.16 * wb
		var si := int(t / step)
		var su := t - si * step
		var sc: int = (si / 8) % 4
		var tones: Array = chords[sc]
		var f: float = tones[[0, 2, 1, 3, 2, 1, 3, 2][si % 8]] * 2.0
		v += sin(TAU * f * su) * 0.05 * exp(-su * 5.5) * (1.0 if si % 8 != 7 else 0.6)
		buf[i] = v
	var peak := 0.0001
	for i in n:
		peak = maxf(peak, absf(buf[i]))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var q := int(clampf(buf[i] / peak * 0.75, -1.0, 1.0) * 32767.0)
		data[i * 2] = q & 0xFF
		data[i * 2 + 1] = (q >> 8) & 0xFF
	var wv := AudioStreamWAV.new()
	wv.format = AudioStreamWAV.FORMAT_16_BITS
	wv.mix_rate = rate
	wv.stereo = false
	wv.data = data
	wv.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wv.loop_begin = 0
	wv.loop_end = n
	return wv


func _music_ready(w: AudioStreamWAV) -> void:
	_music = w
	_music_player = AudioStreamPlayer.new()
	_music_player.stream = _music
	_music_player.volume_db = -80.0
	add_child(_music_player)
	_music_player.play()


func update_music(delta: float) -> void:
	if _music_player == null:
		return
	var on := music_enabled and not muted
	_music_gain = move_toward(_music_gain, 1.0 if on else 0.0, delta * 0.8)
	var base := lerpf(-9.0, -15.0, music_duck)
	_music_player.volume_db = linear_to_db(maxf(_music_gain, 0.0001)) + base + linear_to_db(maxf(volume * music_vol * 1.6, 0.0003))


func _build_ambience() -> void:
	_sting_ready.call_deferred(_make_sting())
	_music_ready.call_deferred(_make_music())
	var wind := _noise_loop("wind", 4.0, 22050, 11)
	var rain := _noise_loop("rain", 4.0, 22050, 23)
	_ambience_ready.call_deferred(wind, rain)


func _ambience_ready(wind: AudioStreamWAV, rain: AudioStreamWAV) -> void:
	_wind = AudioStreamPlayer.new()
	_wind.stream = wind
	_wind.volume_db = -80.0
	add_child(_wind)
	_wind.play()
	_rain = AudioStreamPlayer.new()
	_rain.stream = rain
	_rain.volume_db = -80.0
	add_child(_rain)
	_rain.play()


## level: 0.5 in menus, 1.0 in a shift. storm / fog from the simulation.
func update_ambience(delta: float, level: float, storm: float, fog: float) -> void:
	if _wind == null:
		return
	var on := ambience_enabled and not muted
	_amb_gain = move_toward(_amb_gain, 1.0 if on else 0.0, delta * 1.5)
	var wind_db := lerpf(-38.0, -27.0 - 4.0 * level - 5.0 * fog, 0.5 + 0.5 * level) + 6.0 * storm
	var rain_db := lerpf(-70.0, -17.0, storm)
	var amb_scale := linear_to_db(maxf(sfx_vol, 0.05))
	_wind.volume_db = linear_to_db(maxf(_amb_gain, 0.0001)) + wind_db + linear_to_db(maxf(volume, 0.05)) + amb_scale
	_rain.volume_db = linear_to_db(maxf(_amb_gain, 0.0001)) + rain_db + linear_to_db(maxf(volume, 0.05)) + amb_scale


## Real sound files override the synthesised ones. Drop .ogg / .wav / .mp3 files into
## res://assets/audio/ and name them (or prefix them) like the keys below, e.g. Kenney's
## click_001.ogg, tick_001.ogg, confirmation_001.ogg, error_001.ogg, select_001.ogg.
const FILE_PREFIXES := {
	"hover": ["hover", "select", "switch"],
	"click": ["click", "button"],
	"confirm": ["confirm", "confirmation", "success"],
	"alert": ["alert", "question", "warning"],
	"error": ["error", "fail"],
	"tick": ["tick"],
}


func _load_files() -> void:
	var dir := DirAccess.open("res://assets/audio")
	if dir == null:
		return
	var files: Array = []
	for f in dir.get_files():
		var name := f.trim_suffix(".import")
		if name.get_extension().to_lower() in ["ogg", "wav", "mp3"] and not files.has(name):
			files.append(name)
	files.sort()
	for key in FILE_PREFIXES:
		for prefix in FILE_PREFIXES[key]:
			var found := false
			for f in files:
				if String(f).to_lower().begins_with(prefix):
					var res = load("res://assets/audio/" + f)
					if res is AudioStream:
						_sounds[key] = res
						found = true
						break
			if found:
				break


## segments: [[frequency, seconds, volume], ...] played back to back with a quick decay each
func _make(segments: Array, square: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	for seg in segments:
		var n := int(RATE * float(seg[1]))
		for i in n:
			var t := float(i) / RATE
			var env := pow(1.0 - float(i) / n, 1.6) * minf(1.0, float(i) / 90.0)
			var v := sin(TAU * float(seg[0]) * t)
			if square:
				v = signf(v) * 0.6 + v * 0.4
			var s := int(clampf(v * env * float(seg[2]), -1.0, 1.0) * 32767.0)
			data.append(s & 0xFF)
			data.append((s >> 8) & 0xFF)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func play(sound: String, pitch: float = 1.0, gain: float = 1.0) -> void:
	if muted or not _sounds.has(sound):
		return
	# rate-limit identical sounds so hover ticks never machine-gun
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(sound, -1000)) < 45:
		return
	_last_play[sound] = now
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _sounds[sound]
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.volume_db = linear_to_db(maxf(volume * sfx_vol * gain, 0.0005))
	p.play()


func toggle_mute() -> bool:
	muted = not muted
	return muted
