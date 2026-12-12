class_name Sfx
extends Node

## Small procedural sound set (no external audio assets): card flick, chip clink,
## check knock, fold whoosh, brass win arpeggio, UI click.

const RATE := 22050

var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "Sfx"
	_rng.randomize()
	_streams["deal"] = _make_deal()
	_streams["chip"] = _make_chip()
	_streams["knock"] = _make_knock()
	_streams["fold"] = _make_fold()
	_streams["click"] = _make_click()
	_streams["win"] = _make_win()
	_streams["allin"] = _make_allin()
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		p.volume_db = -8.0
		add_child(p)
		_players.append(p)


func play(sound: String, volume_db: float = -8.0, pitch_jitter: float = 0.06) -> void:
	if not _streams.has(sound):
		return
	var p := _idle_player()
	if p == null:
		return
	p.stream = _streams[sound]
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	p.play()


func _idle_player() -> AudioStreamPlayer:
	for p in _players:
		if not p.playing:
			return p
	return _players[0] if _players.size() > 0 else null


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32000.0)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = bytes
	return s


func _buf(seconds: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	return out


func _make_deal() -> AudioStreamWAV:
	var dur := 0.075
	var out := _buf(dur)
	var last := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var env := exp(-t * 55.0)
		var noise := _rng.randf_range(-1.0, 1.0)
		last = last * 0.55 + noise * 0.45
		out[i] = last * env * 0.55
	return _wav(out)


func _make_chip() -> AudioStreamWAV:
	var dur := 0.16
	var out := _buf(dur)
	for i in out.size():
		var t := float(i) / RATE
		var env := exp(-t * 32.0)
		var s := sin(TAU * 2050.0 * t) * 0.35 + sin(TAU * 3180.0 * t) * 0.22
		var crack := _rng.randf_range(-1.0, 1.0) * exp(-t * 220.0) * 0.35
		out[i] = (s + crack) * env * 0.6
	return _wav(out)


func _make_knock() -> AudioStreamWAV:
	var dur := 0.22
	var out := _buf(dur)
	for i in out.size():
		var t := float(i) / RATE
		var env := exp(-t * 26.0)
		out[i] = (sin(TAU * 155.0 * t) * 0.6 + sin(TAU * 92.0 * t) * 0.25) * env * 0.5
	return _wav(out)


func _make_fold() -> AudioStreamWAV:
	var dur := 0.26
	var out := _buf(dur)
	var last := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var env := sin(PI * clampf(t / dur, 0.0, 1.0))
		var noise := _rng.randf_range(-1.0, 1.0)
		last = last * 0.90 + noise * 0.10
		out[i] = last * env * 0.5
	return _wav(out)


func _make_click() -> AudioStreamWAV:
	var dur := 0.035
	var out := _buf(dur)
	for i in out.size():
		var t := float(i) / RATE
		var env := exp(-t * 140.0)
		out[i] = sin(TAU * 1450.0 * t) * env * 0.35
	return _wav(out)


func _make_allin() -> AudioStreamWAV:
	var dur := 0.5
	var out := _buf(dur)
	for i in out.size():
		var t := float(i) / RATE
		var env := exp(-t * 8.0)
		var sweep := 420.0 + 900.0 * clampf(t / dur, 0.0, 1.0)
		out[i] = (sin(TAU * sweep * t) * 0.35 + sin(TAU * sweep * 2.0 * t) * 0.12) * env * 0.5
	return _wav(out)


func _make_win() -> AudioStreamWAV:
	var notes := [523.25, 659.25, 783.99, 1046.5]
	var step := 0.11
	var dur := step * notes.size() + 0.5
	var out := _buf(dur)
	for n in notes.size():
		var start := int(n * step * RATE)
		for i in range(start, out.size()):
			var t := float(i - start) / RATE
			var env := exp(-t * 5.5) * minf(1.0, t * 60.0)
			out[i] += (sin(TAU * notes[n] * t) * 0.22 + sin(TAU * notes[n] * 2.0 * t) * 0.06) * env
	return _wav(out)
