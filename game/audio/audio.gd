extends Node
## Autoload `Audio`. Builds the mixer buses in code, plays pooled positional
## one-shots, gives torches their crackle and owns the combat sounds.

const Sounds := preload("res://audio/sounds.gd")
const CombatSfx := preload("res://audio/combat_sfx.gd")
## Loaded when first needed: both scripts call back into this autoload.
const AMBIENCE_SCRIPT := "res://audio/ambience.gd"
const MUSIC_SCRIPT := "res://audio/music.gd"

const BUSES: Array[StringName] = [&"Master", &"Music", &"Ambience", &"SFX", &"Footsteps"]
const POOL_SIZE := 24
const TORCH_DB := -6.0
const TORCH_RANGE := 12.0

var combat: Node

var _pool: Array[AudioStreamPlayer3D] = []
var _started: Array[int] = []
var _serial := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_buses()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.name = "Shot%d" % i
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_pool.append(p)
		_started.append(0)
	combat = CombatSfx.new()
	combat.name = "CombatSfx"
	add_child(combat)


# --- buses ---

func _build_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) >= 0:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, bus)
		AudioServer.set_bus_send(idx, &"Master")
	for bus in [&"SFX", &"Footsteps"]:
		if not _has_effect(bus, "AudioEffectReverb"):
			AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), _courtyard_reverb())
	if not _has_effect(&"Master", "AudioEffectHardLimiter"):
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -0.5
		limiter.release = 0.12
		AudioServer.add_bus_effect(0, limiter)


## An enclosed stone ward: a short, bright slap off the walls, mostly dry.
func _courtyard_reverb() -> AudioEffectReverb:
	var r := AudioEffectReverb.new()
	r.room_size = 0.32
	r.damping = 0.22
	r.spread = 0.75
	r.predelay_msec = 38.0
	r.predelay_feedback = 0.12
	r.hipass = 0.18
	r.dry = 1.0
	r.wet = 0.13
	return r


func _has_effect(bus: StringName, type: String) -> bool:
	var idx := AudioServer.get_bus_index(bus)
	for i in AudioServer.get_bus_effect_count(idx):
		if AudioServer.get_bus_effect(idx, i).is_class(type):
			return true
	return false


## `linear` is 0 (silent) to 1 (unity); up to 2 is allowed as a boost.
func set_bus_volume(bus: StringName, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	linear = clampf(linear, 0.0, 2.0)
	AudioServer.set_bus_mute(idx, linear <= 0.0001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))


func get_bus_volume(bus: StringName) -> float:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0 or AudioServer.is_bus_mute(idx):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(idx))


# --- one-shots ---

## Plays a positional one-shot from the pool. `pitch_range` 0.1 means a random
## pitch from 0.9 to 1.1. Returns the player used, or null for a null stream.
func play_at(stream: AudioStream, position: Vector3, bus: StringName = &"SFX", volume_db: float = 0.0,
		pitch_range: float = 0.0, unit_size: float = 4.0, max_distance: float = 60.0) -> AudioStreamPlayer3D:
	if stream == null:
		return null
	var pick := 0
	var oldest := -1
	for i in _pool.size():
		if not _pool[i].playing:
			pick = i
			oldest = -1
			break
		if oldest < 0 or _started[i] < oldest:
			oldest = _started[i]
			pick = i
	var p := _pool[pick]
	_serial += 1
	_started[pick] = _serial
	p.stream = stream
	p.bus = bus
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_range, pitch_range) if pitch_range > 0.0 else 1.0
	p.unit_size = unit_size
	p.max_distance = max_distance
	p.global_position = position
	p.play()
	return p


func stop_all() -> void:
	for p in _pool:
		p.stop()


# --- torches ---

## Called by a torch whenever it is lit or put out. The crackle loop lives on
## the torch as a child named "Crackle" and starts at a random point.
func set_torch_crackle(torch: Node3D, on: bool) -> void:
	var p := torch.get_node_or_null(^"Crackle") as AudioStreamPlayer3D
	if p == null:
		var s := Sounds.stream(Sounds.TORCH)
		if not on or s == null:
			return
		p = AudioStreamPlayer3D.new()
		p.name = "Crackle"
		p.stream = s
		p.bus = &"SFX"
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size = 2.5
		p.max_db = 0.0
		p.max_distance = TORCH_RANGE
		p.pitch_scale = randf_range(0.92, 1.08)
		p.volume_db = -40.0
		torch.add_child(p)
	var old: Variant = p.get_meta(&"fade") if p.has_meta(&"fade") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	var tween := p.create_tween()
	if on:
		if not p.playing:
			var offset := randf() * p.stream.get_length()
			p.set_meta(&"start_offset", offset)
			p.volume_db = -40.0
			p.play(offset)
		tween.tween_property(p, ^"volume_db", TORCH_DB, 1.2)
	else:
		tween.tween_property(p, ^"volume_db", -40.0, 0.6)
		tween.tween_callback(p.stop)
	p.set_meta(&"fade", tween)


# --- world wiring ---

## Gives a level its time-of-day ambience and its music, as children named
## "Ambience" and "Music".
func add_world_audio(level: Node) -> void:
	if level.get_node_or_null(^"Ambience") == null:
		var amb: Node = (load(AMBIENCE_SCRIPT) as GDScript).new()
		amb.name = "Ambience"
		level.add_child(amb)
	if level.get_node_or_null(^"Music") == null:
		var music: Node = (load(MUSIC_SCRIPT) as GDScript).new()
		music.name = "Music"
		level.add_child(music)
