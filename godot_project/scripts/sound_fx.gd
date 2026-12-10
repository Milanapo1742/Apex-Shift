extends Node

var _sfx_player: AudioStreamPlayer
var _engine_player: AudioStreamPlayer

var _wav_clunk: AudioStreamWAV
var _wav_ratchet: AudioStreamWAV
var _wav_impact: AudioStreamWAV
var _wav_cash: AudioStreamWAV
var _wav_beep: AudioStreamWAV
var _wav_go: AudioStreamWAV
var _wav_paint: AudioStreamWAV

func _ready() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.volume_db = -6.0
	add_child(_sfx_player)

	_engine_player = AudioStreamPlayer.new()
	_engine_player.volume_db = -14.0
	_engine_player.stream = _make_engine_loop()
	add_child(_engine_player)

	_wav_clunk = _make_tone(150.0, 75.0, 0.08, false)
	_wav_ratchet = _make_tone(620.0, 420.0, 0.045, false)
	_wav_impact = _make_tone(280.0, 520.0, 0.11, false)
	_wav_cash = _make_tone(880.0, 1320.0, 0.16, false)
	_wav_beep = _make_tone(520.0, 520.0, 0.14, false)
	_wav_go = _make_tone(920.0, 960.0, 0.25, false)
	_wav_paint = _make_noise(0.18)

func _make_tone(f_start: float, f_end: float, dur: float, loop: bool) -> AudioStreamWAV:
	var rate: int = 22050
	var count: int = int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(max(1, count))
		var freq: float = lerpf(f_start, f_end, t)
		phase += TAU * freq / float(rate)
		var env: float = 1.0 - t
		var s: float = sin(phase) * env * 0.45
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = count
	return wav

func _make_noise(dur: float) -> AudioStreamWAV:
	var rate: int = 22050
	var count: int = int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t: float = float(i) / float(max(1, count))
		var env: float = sin(t * PI)
		var s: float = (randf() * 2.0 - 1.0) * env * 0.35
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav

func _make_engine_loop() -> AudioStreamWAV:
	var rate: int = 22050
	var freq: float = 65.0
	var count: int = int(rate / freq) * 4
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t: float = float(i) / float(rate)
		var s: float = (sin(TAU * freq * t) * 0.4 + sin(TAU * freq * 2.0 * t) * 0.25 + sin(TAU * freq * 3.0 * t) * 0.15) * 0.35
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = count
	return wav

func play_clunk() -> void:
	_sfx_player.stream = _wav_clunk
	_sfx_player.play()

func play_ratchet() -> void:
	_sfx_player.stream = _wav_ratchet
	_sfx_player.play()

func play_impact() -> void:
	_sfx_player.stream = _wav_impact
	_sfx_player.play()

func play_cash() -> void:
	_sfx_player.stream = _wav_cash
	_sfx_player.play()

func play_countdown_beep(is_go: bool) -> void:
	_sfx_player.stream = _wav_go if is_go else _wav_beep
	_sfx_player.play()

func play_paint() -> void:
	_sfx_player.stream = _wav_paint
	_sfx_player.play()

func update_engine_audio(driving: bool, rpm: float, throttle: bool) -> void:
	if driving:
		if not _engine_player.playing:
			_engine_player.play()
		_engine_player.pitch_scale = clampf(0.65 + (rpm / 7500.0) * 1.9, 0.5, 3.0)
		_engine_player.volume_db = -10.0 if throttle else -16.0
	else:
		if _engine_player.playing:
			_engine_player.stop()
