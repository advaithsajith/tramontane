extends Node
## One looping ambience bed. Its level eases toward `target` over seconds, and
## a file that is not a seamless loop is looped by overlapping its own tail
## and head (`xfade` seconds) on two voices.

var stream: AudioStream
var gain_db := 0.0
var xfade := 0.0
var fade_seconds := 6.0
var level := 0.0
var target := 0.0

var _voices: Array[AudioStreamPlayer] = []
var _active := 0
var _running := false
var _t := 0.0
var _mix := 1.0  # share of the active voice while the other one fades out


func setup(s: AudioStream, bus: StringName, gain: float, overlap: float) -> void:
	stream = s
	gain_db = gain
	xfade = overlap
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.bus = bus
		p.volume_db = -80.0
		add_child(p)
		_voices.append(p)


func length() -> float:
	return stream.get_length() if stream != null else 0.0


func is_playing() -> bool:
	return _running and _voices[_active].playing


func advance(delta: float) -> void:
	if stream == null:
		return
	level = move_toward(level, target, delta / fade_seconds)
	if level <= 0.0:
		if _running:
			_running = false
			for p in _voices:
				p.stop()
		return
	var total := length()
	if not _running:
		_running = true
		_mix = 1.0
		_t = randf() * maxf(total - xfade - 1.0, 0.0)
		_voices[_active].play(_t)
	elif not _voices[_active].playing:
		_voices[_active].play(0.0)  # the file ran out before the overlap began
		_t = 0.0
	_t += delta
	if xfade > 0.0:
		if _mix < 1.0:
			_mix = minf(1.0, _mix + delta / xfade)
			if _mix >= 1.0:
				_voices[1 - _active].stop()
		elif _t >= total - xfade:
			_active = 1 - _active
			_voices[_active].play(0.0)
			_t = 0.0
			_mix = 0.0
	_voices[_active].volume_db = _db(level * sin(_mix * PI * 0.5))
	if _mix < 1.0:
		_voices[1 - _active].volume_db = _db(level * cos(_mix * PI * 0.5))


func _db(linear: float) -> float:
	return gain_db + maxf(linear_to_db(maxf(linear, 0.00001)), -80.0)
