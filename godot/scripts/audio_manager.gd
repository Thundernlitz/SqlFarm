extends Node
## Procedural cozy music & sound effects autoload (zero external audio files needed).
## Uses AudioStreamWAV synthesized on startup so Godot 4.7 plays cleanly out of the box.

const SAMPLE_RATE: int = 22050

var sfx_muted: bool = false
var music_muted: bool = false
var steps_muted: bool = false

var _music_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _step_player: AudioStreamPlayer
var _sfx_idx: int = 0
var _step_flip: int = 0
var _sfx_cache: Dictionary = {}


func _ready() -> void:
	for _i in range(4):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		_sfx_players.append(p)

	_step_player = AudioStreamPlayer.new()
	_step_player.volume_db = -29.0
	add_child(_step_player)

	_music_player = AudioStreamPlayer.new()
	_music_player.volume_db = -17.0
	add_child(_music_player)

	_build_all_sfx()
	_music_player.stream = _build_cozy_music_loop()
	if not music_muted:
		_music_player.play()


func is_muted() -> bool:
	return sfx_muted and music_muted and steps_muted


func toggle_mute() -> bool:
	var mute_now: bool = not is_muted()
	sfx_muted = mute_now
	music_muted = mute_now
	steps_muted = mute_now
	if _music_player != null:
		if music_muted:
			_music_player.stream_paused = true
		else:
			if not _music_player.playing:
				_music_player.play()
			else:
				_music_player.stream_paused = false
	return mute_now


func toggle_steps() -> bool:
	steps_muted = not steps_muted
	return steps_muted


func toggle_music() -> bool:
	music_muted = not music_muted
	if _music_player != null:
		if music_muted:
			_music_player.stream_paused = true
		else:
			if not _music_player.playing:
				_music_player.play()
			else:
				_music_player.stream_paused = false
	return music_muted


func play_sfx(sfx_name: String) -> void:
	if sfx_muted or not _sfx_cache.has(sfx_name):
		return
	var p: AudioStreamPlayer = _sfx_players[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_players.size()
	p.stream = _sfx_cache[sfx_name] as AudioStreamWAV
	p.pitch_scale = randf_range(0.96, 1.04)
	p.play()


func play_step(surface: String) -> void:
	if sfx_muted or steps_muted or _step_player == null:
		return
	_step_flip = 1 - _step_flip
	var key: String = "step_%s_%d" % [surface, _step_flip]
	if not _sfx_cache.has(key):
		return
	_step_player.stream = _sfx_cache[key] as AudioStreamWAV
	if surface == "grass":
		_step_player.volume_db = -32.0
		_step_player.pitch_scale = randf_range(0.95, 1.08)
	elif surface == "sand":
		_step_player.volume_db = -32.5
		_step_player.pitch_scale = randf_range(0.92, 1.06)
	elif surface == "stone":
		_step_player.volume_db = -31.0
		_step_player.pitch_scale = randf_range(0.93, 1.07)
	else:
		_step_player.volume_db = -32.0
		_step_player.pitch_scale = randf_range(0.92, 1.06)
	_step_player.play()


func _build_all_sfx() -> void:
	# Soft wood UI click
	_sfx_cache["click"] = _make_tone_seq([{"freq": 520.0, "end_freq": 380.0, "dur": 0.055, "vol": 0.25, "wave": "tri"}])
	# Warm wood chop (thud + quick crack noise)
	_sfx_cache["chop"] = _make_impact_sfx(170.0, 75.0, 0.14, 0.35, 0.45)
	# Solid stone pickaxe strike + rock crack/pebble scatter
	_sfx_cache["mine"] = _make_mine_stone_sfx()
	# Soft earthy planting pop
	_sfx_cache["plant"] = _make_tone_seq([
		{"freq": 260.0, "end_freq": 390.0, "dur": 0.08, "vol": 0.32, "wave": "sine"},
		{"freq": 420.0, "end_freq": 460.0, "dur": 0.07, "vol": 0.22, "wave": "tri"},
	])
	# Gentle water droplet splash
	_sfx_cache["water"] = _make_water_sfx()
	# Cheerful harvest chime
	_sfx_cache["harvest"] = _make_tone_seq([
		{"freq": 523.25, "end_freq": 523.25, "dur": 0.09, "vol": 0.30, "wave": "sine"},
		{"freq": 659.25, "end_freq": 659.25, "dur": 0.09, "vol": 0.30, "wave": "sine"},
		{"freq": 783.99, "end_freq": 783.99, "dur": 0.18, "vol": 0.34, "wave": "sine"},
	])
	# Sparkling coin clink
	_sfx_cache["coin"] = _make_tone_seq([
		{"freq": 987.77, "end_freq": 987.77, "dur": 0.07, "vol": 0.26, "wave": "sine"},
		{"freq": 1318.51, "end_freq": 1318.51, "dur": 0.20, "vol": 0.28, "wave": "sine"},
	])
	# Cozy hammer & chord for building/crafting
	_sfx_cache["build"] = _make_tone_seq([
		{"freq": 196.0, "end_freq": 110.0, "dur": 0.08, "vol": 0.36, "wave": "tri"},
		{"freq": 392.0, "end_freq": 392.0, "dur": 0.10, "vol": 0.26, "wave": "sine"},
		{"freq": 493.88, "end_freq": 493.88, "dur": 0.18, "vol": 0.28, "wave": "sine"},
	])
	# Soft low error boop
	_sfx_cache["error"] = _make_tone_seq([
		{"freq": 220.0, "end_freq": 180.0, "dur": 0.10, "vol": 0.24, "wave": "tri"},
		{"freq": 170.0, "end_freq": 130.0, "dur": 0.14, "vol": 0.22, "wave": "tri"},
	])
	# Shimmering harp arpeggio for season change
	_sfx_cache["season"] = _make_tone_seq([
		{"freq": 392.00, "end_freq": 392.00, "dur": 0.11, "vol": 0.24, "wave": "sine"},
		{"freq": 493.88, "end_freq": 493.88, "dur": 0.11, "vol": 0.24, "wave": "sine"},
		{"freq": 587.33, "end_freq": 587.33, "dur": 0.11, "vol": 0.24, "wave": "sine"},
		{"freq": 783.99, "end_freq": 783.99, "dur": 0.28, "vol": 0.28, "wave": "sine"},
	])
	# Subtle distinct surface footsteps (grass rustle, dirt thud, sandy quarry crunch, crisp cobblestone tap)
	_sfx_cache["step_grass_0"] = _make_grass_step_sfx(111)
	_sfx_cache["step_grass_1"] = _make_grass_step_sfx(222)
	_sfx_cache["step_dirt_0"] = _make_dirt_step_sfx(333)
	_sfx_cache["step_dirt_1"] = _make_dirt_step_sfx(444)
	_sfx_cache["step_sand_0"] = _make_sand_step_sfx(777)
	_sfx_cache["step_sand_1"] = _make_sand_step_sfx(888)
	_sfx_cache["step_stone_0"] = _make_stone_step_sfx(555)
	_sfx_cache["step_stone_1"] = _make_stone_step_sfx(666)


func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var n: int = samples.size()
	var data: PackedByteArray = PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var v: float = clampf(samples[i], -0.98, 0.98)
		data.encode_s16(i * 2, int(round(v * 32767.0)))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav


func _make_tone_seq(notes: Array[Dictionary]) -> AudioStreamWAV:
	var total_dur: float = 0.0
	for n: Dictionary in notes:
		total_dur += float(n["dur"])
	var total_samples: int = maxi(1, int(round(total_dur * SAMPLE_RATE)))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(total_samples)

	var cursor: int = 0
	for n: Dictionary in notes:
		var dur: float = float(n["dur"])
		var ns: int = maxi(1, int(round(dur * SAMPLE_RATE)))
		var f0: float = float(n["freq"])
		var f1: float = float(n["end_freq"])
		var vol: float = float(n["vol"])
		var wave_type: String = str(n.get("wave", "sine"))
		var phase: float = 0.0
		for i in range(ns):
			if cursor + i >= total_samples:
				break
			var t: float = float(i) / float(ns)
			var freq: float = lerpf(f0, f1, t)
			phase += TAU * freq / float(SAMPLE_RATE)
			var env: float = minf(1.0, t * 18.0) * exp(-t * 4.2)
			var s: float = 0.0
			if wave_type == "tri":
				s = (2.0 / PI) * asin(sin(phase))
			else:
				s = sin(phase) * 0.85 + sin(phase * 2.0) * 0.15
			out[cursor + i] = s * env * vol
		cursor += ns
	return _make_wav(out, false)


func _make_impact_sfx(f0: float, f1: float, dur: float, noise_mix: float, vol: float) -> AudioStreamWAV:
	var ns: int = maxi(1, int(round(dur * SAMPLE_RATE)))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(ns)
	var phase: float = 0.0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(f0 * 100.0)
	for i in range(ns):
		var t: float = float(i) / float(ns)
		var freq: float = lerpf(f0, f1, pow(t, 0.5))
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = minf(1.0, t * 40.0) * exp(-t * 9.0)
		var tone: float = sin(phase)
		var noise: float = rng.randf_range(-1.0, 1.0) * exp(-t * 14.0)
		out[i] = (tone * (1.0 - noise_mix) + noise * noise_mix) * env * vol
	return _make_wav(out, false)


func _make_mine_stone_sfx() -> AudioStreamWAV:
	# Authentic stone strike: heavy rock thud + crisp fracture crack + tiny falling chips
	var dur: float = 0.22
	var ns: int = int(round(dur * SAMPLE_RATE))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(ns)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9090
	var phase_low: float = 0.0
	var phase_mid: float = 0.0
	var lp: float = 0.0
	for i in range(ns):
		var t: float = float(i) / float(ns)
		# Low dense stone thud
		phase_low += TAU * lerpf(165.0, 72.0, pow(t, 0.5)) / float(SAMPLE_RATE)
		var thud: float = sin(phase_low) * exp(-t * 16.0) * 0.40
		# Short rocky clack right on impact (no high metallic ring)
		phase_mid += TAU * lerpf(360.0, 190.0, t) / float(SAMPLE_RATE)
		var clack: float = sin(phase_mid) * exp(-t * 28.0) * 0.22
		# Filtered crunch/crack noise
		var n: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.45)
		var crack: float = lp * exp(-t * 13.0) * 0.36
		# Brief tiny pebble chips scattering near the tail
		var chip: float = 0.0
		if (t > 0.38 and t < 0.44) or (t > 0.56 and t < 0.62) or (t > 0.72 and t < 0.78):
			chip = lp * 0.20 * exp(-fmod(t, 0.06) * 40.0)
		out[i] = thud + clack + crack + chip
	return _make_wav(out, false)


func _make_water_sfx() -> AudioStreamWAV:
	var dur: float = 0.24
	var ns: int = int(round(dur * SAMPLE_RATE))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(ns)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 42
	var phase: float = 0.0
	var prev_noise: float = 0.0
	for i in range(ns):
		var t: float = float(i) / float(ns)
		# Soft droplet rising chirp + filtered splash
		var f: float = 340.0 + 480.0 * t
		phase += TAU * f / float(SAMPLE_RATE)
		var drop: float = sin(phase) * exp(-t * 8.0) * 0.22
		var n: float = rng.randf_range(-1.0, 1.0)
		prev_noise = lerpf(prev_noise, n, 0.25)
		var splash: float = prev_noise * sin(t * PI) * 0.20
		out[i] = drop + splash
	return _make_wav(out, false)


func _make_grass_step_sfx(seed_val: int) -> AudioStreamWAV:
	# Soft, airy blade-brushing swoosh (light, wispy, high-filtered)
	var dur: float = 0.115
	var ns: int = int(round(dur * SAMPLE_RATE))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(ns)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp: float = 0.0
	var hp_prev: float = 0.0
	for i in range(ns):
		var t: float = float(i) / float(ns)
		var env: float = sin(t * PI) * exp(-t * 2.0)
		var n: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.22)
		var rustle: float = lp - hp_prev * 0.85
		hp_prev = lp
		out[i] = rustle * env * 0.62
	return _make_wav(out, false)


func _make_dirt_step_sfx(seed_val: int) -> AudioStreamWAV:
	# Warm muted earthy thud (low, soft, minimal noise)
	var dur: float = 0.085
	var ns: int = int(round(dur * SAMPLE_RATE))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(ns)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var phase: float = 0.0
	var lp: float = 0.0
	for i in range(ns):
		var t: float = float(i) / float(ns)
		var freq: float = lerpf(118.0, 56.0, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var thud: float = sin(phase) * exp(-t * 15.0) * 0.48
		var n: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.12)
		var grit: float = lp * exp(-t * 12.0) * 0.18
		out[i] = thud + grit
	return _make_wav(out, false)


func _make_sand_step_sfx(seed_val: int) -> AudioStreamWAV:
	# Dry, granular sandy crunch (distinct short grain texture, lower & grittier than grass)
	var dur: float = 0.135
	var ns: int = int(round(dur * SAMPLE_RATE))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(ns)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp: float = 0.0
	var grain_env: float = 0.0
	var phase: float = 0.0
	for i in range(ns):
		var t: float = float(i) / float(ns)
		# Crisp two-part heel-shift crunch envelope
		var base_env: float = exp(-pow((t - 0.22) * 5.2, 2.0)) * 0.72 + exp(-pow((t - 0.56) * 4.6, 2.0)) * 0.95
		# Random granular sand pops
		if i % 16 == 0:
			grain_env = rng.randf_range(0.35, 1.0)
		var n: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.42)
		# Very subtle muted low crunch under grains so it never feels airy like grass
		phase += TAU * lerpf(92.0, 48.0, t) / float(SAMPLE_RATE)
		var low_shift: float = sin(phase) * exp(-t * 11.0) * 0.16
		out[i] = (lp * grain_env * base_env * 0.52) + low_shift
	return _make_wav(out, false)


func _make_stone_step_sfx(seed_val: int) -> AudioStreamWAV:
	# Soft, realistic boot-on-cobblestone pat (warm muted stone body + subtle filtered sole click)
	var dur: float = 0.068
	var ns: int = int(round(dur * SAMPLE_RATE))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(ns)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var phase: float = 0.0
	var lp: float = 0.0
	var f0: float = 285.0 + float(seed_val % 35)
	for i in range(ns):
		var t: float = float(i) / float(ns)
		phase += TAU * lerpf(f0, 128.0, t) / float(SAMPLE_RATE)
		var body: float = sin(phase) * exp(-t * 20.0) * 0.34
		var n: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.36)
		var sole: float = lp * exp(-t * 32.0) * 0.30
		out[i] = body + sole
	return _make_wav(out, false)


func _build_cozy_music_loop() -> AudioStreamWAV:
	# Gentle 16-second cozy farm melody (warm marimba + soft bass pad)
	# Progression: Cmaj7 -> Am7 -> Fmaj7 -> G6 (4 seconds per bar)
	var bar_dur: float = 4.0
	var total_dur: float = bar_dur * 4.0
	var total_samples: int = int(round(total_dur * SAMPLE_RATE))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(total_samples)

	var bass_roots: Array[float] = [130.81, 110.00, 174.61, 196.00] # C3, A2, F3, G3
	var chord_notes: Array[Array] = [
		[261.63, 329.63, 392.00, 493.88], # Cmaj7
		[220.00, 261.63, 329.63, 392.00], # Am7
		[174.61, 220.00, 261.63, 329.63], # Fmaj7
		[196.00, 246.94, 293.66, 329.63], # G6
	]
	# Simple warm music-box melody in Hz (0.0 = rest), 8 half-second steps per bar
	var melody: Array[float] = [
		# Bar 1 (C)
		523.25, 0.0, 659.25, 587.33, 523.25, 0.0, 392.00, 0.0,
		# Bar 2 (Am)
		440.00, 0.0, 523.25, 659.25, 587.33, 523.25, 392.00, 0.0,
		# Bar 3 (F)
		349.23, 0.0, 440.00, 523.25, 659.25, 523.25, 440.00, 0.0,
		# Bar 4 (G)
		392.00, 0.0, 493.88, 587.33, 523.25, 493.88, 392.00, 0.0,
	]

	# Warm low pad + soft bass per bar
	for b in range(4):
		var start_s: int = int(round(float(b) * bar_dur * SAMPLE_RATE))
		var len_s: int = int(round(bar_dur * SAMPLE_RATE))
		var root: float = bass_roots[b]
		var chord: Array = chord_notes[b]
		for i in range(len_s):
			var idx: int = start_s + i
			if idx >= total_samples:
				break
			var t_sec: float = float(i) / float(SAMPLE_RATE)
			var norm_t: float = float(i) / float(len_s)
			var pad_env: float = sin(norm_t * PI)
			var sample: float = sin(TAU * root * t_sec) * 0.14 * pad_env
			for cf_v: Variant in chord:
				var cf: float = float(cf_v)
				sample += sin(TAU * cf * t_sec) * 0.032 * pad_env
			out[idx] += sample

	# Plucked gentle marimba melody notes
	var step_dur: float = 0.5
	for s_idx in range(melody.size()):
		var freq: float = melody[s_idx]
		if freq <= 0.0:
			continue
		var start_s: int = int(round(float(s_idx) * step_dur * SAMPLE_RATE))
		var note_len: int = int(round(0.95 * SAMPLE_RATE))
		for i in range(note_len):
			var idx: int = (start_s + i) % total_samples
			var t_sec: float = float(i) / float(SAMPLE_RATE)
			var env: float = minf(1.0, t_sec * 45.0) * exp(-t_sec * 4.4)
			var tone: float = sin(TAU * freq * t_sec) * 0.8 + sin(TAU * freq * 2.0 * t_sec) * 0.18
			out[idx] += tone * env * 0.22

	return _make_wav(out, true)
