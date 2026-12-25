class_name SFX
extends Node
## Fully procedural audio: no proprietary sounds. Synthesizes gunshots,
## explosions, pickups, sirens and engine noise as AudioStreamWAV buffers.

const RATE := 22050
var engine_player: AudioStreamPlayer
var siren_player: AudioStreamPlayer
var siren_stream: AudioStreamWAV
var engine_stream: AudioStreamWAV
var _bufs := {}

func _ready() -> void:
	engine_stream = _make_engine()
	siren_stream = _make_siren()
	_bufs["shot"] = _make_shot(0.09, 900)
	_bufs["shotgun"] = _make_shot(0.22, 400)
	_bufs["explosion"] = _make_explosion()
	_bufs["pickup"] = _make_beep(880, 0.09)
	_bufs["cash"] = _make_beep(1320, 0.12)
	_bufs["crash"] = _make_shot(0.15, 300)
	_bufs["siren_blip"] = _make_beep(700, 0.2)
	engine_player = AudioStreamPlayer.new()
	engine_player.stream = engine_stream
	engine_player.volume_db = -80
	add_child(engine_player)
	siren_player = AudioStreamPlayer.new()
	siren_player.stream = siren_stream
	siren_player.volume_db = -80
	add_child(siren_player)

func play(name: String, volume := 0.0) -> void:
	if not _bufs.has(name):
		return
	var p := AudioStreamPlayer.new()
	p.stream = _bufs[name]
	p.volume_db = volume
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func update_engine(in_car: bool, speed: float, max_speed: float, throttle: float) -> void:
	if in_car and speed > 5:
		engine_player.volume_db = linear_to_db(0.10 + absf(throttle) * 0.12)
		engine_player.pitch_scale = 0.5 + clampf(speed / maxf(max_speed, 1.0), 0, 1) * 1.6
	else:
		engine_player.volume_db = -80

func update_siren(active: bool, distance_factor: float) -> void:
	if active:
		siren_player.volume_db = linear_to_db(clampf(0.16 * distance_factor, 0.0, 0.16))
		siren_player.pitch_scale = 1.0
	else:
		siren_player.volume_db = -80

func _make_engine() -> AudioStreamWAV:
	# rough idling engine: low-frequency buzz + noise
	var n := int(RATE * 0.6)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in n:
		var t := i / float(RATE)
		phase += TAU * 55.0 / float(RATE)
		var v := sin(phase) * 0.4 + sin(phase * 2.0) * 0.25 + (rng.randf() * 2 - 1) * 0.12
		# loop seam smoothing
		var env := 1.0
		if i < 200: env = i / 200.0
		if i > n - 200: env = (n - i) / 200.0
		var s := int(clampf(v * env, -1, 1) * 32767)
		data.encode_s16(i * 2, s)
	return _wrap(data, true)

func _make_siren() -> AudioStreamWAV:
	# two-tone wail, 1.6 s loop
	var n := int(RATE * 1.6)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := i / float(RATE)
		var f := 660.0 if fmod(t, 0.8) < 0.4 else 880.0
		var v := sin(TAU * f * t) * 0.5 + sin(TAU * f * 2 * t) * 0.15
		var s := int(clampf(v, -1, 1) * 32767)
		data.encode_s16(i * 2, s)
	return _wrap(data, true)

func _make_shot(duration: float, tone: float) -> AudioStreamWAV:
	var n := int(RATE * duration)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(duration * 1000) + int(tone)
	var phase := 0.0
	for i in n:
		var env := 1.0 - i / float(n)
		env *= env
		phase += TAU * tone / float(RATE)
		var v := (rng.randf() * 2 - 1) * 0.6 + sin(phase) * 0.4
		var s := int(clampf(v * env, -1, 1) * 32767)
		data.encode_s16(i * 2, s)
	return _wrap(data, false)

func _make_explosion() -> AudioStreamWAV:
	var n := int(RATE * 0.7)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var low := 0.0
	for i in n:
		var t := i / float(n)
		var env := (1.0 - t); env = env * env
		low = low * 0.86 + (rng.randf() * 2 - 1) * 0.14
		var v := low * 3.0 * env + sin(TAU * 60 * (i / float(RATE))) * 0.3 * env
		var s := int(clampf(v, -1, 1) * 32767)
		data.encode_s16(i * 2, s)
	return _wrap(data, false)

func _make_beep(freq: float, duration: float) -> AudioStreamWAV:
	var n := int(RATE * duration)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var env := 1.0 - i / float(n)
		var v := sin(TAU * freq * i / float(RATE)) * 0.6 * env
		var s := int(clampf(v, -1, 1) * 32767)
		data.encode_s16(i * 2, s)
	return _wrap(data, false)

func _wrap(data: PackedByteArray, loop: bool) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = data.size() / 2
	return s