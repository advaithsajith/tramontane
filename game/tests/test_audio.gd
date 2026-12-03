extends RefCounted
## Sound: buses, time-of-day ambience, footsteps driven by foot plants, torch
## crackle, music. Headless runs have no audio output, so these check logic and
## state (targets, chosen samples, playing flags), never the sound itself.

const SOUNDS := "res://audio/sounds.gd"
const AMBIENCE := "res://audio/ambience.gd"
const FOOTSTEPS := "res://audio/footsteps.gd"
const MUSIC := "res://audio/music.gd"
const NO_REPEAT := "res://audio/no_repeat.gd"
const PLAYER_SCENE := "res://player/player.tscn"
const AUDIO_DIR := "res://assets/audio"
const BUS_NAMES: Array[String] = ["Master", "Music", "Ambience", "SFX", "Footsteps"]
const ACTIONS: Array[StringName] = [&"move_forward", &"move_back", &"move_left", &"move_right",
	&"sprint", &"crouch", &"jump", &"toggle_view"]

var t: SceneTree
var audio: Node
var clock: Node
var world: Node3D
var player: CharacterBody3D
var steps: Array = []  # [foot, surface, sample, volume_db] per step heard
var landings: Array = []  # [fall_speed, volume_db]
var jumps := 0


func run(tree) -> void:
	t = tree
	clock = t.root.get_node("Clock")
	clock.running = false
	audio = t.root.get_node_or_null("Audio")
	t.check(audio != null, "the Audio autoload is registered")
	var missing := false
	for path in [SOUNDS, AMBIENCE, FOOTSTEPS, MUSIC, NO_REPEAT]:
		t.check(ResourceLoader.exists(path), "%s exists" % path)
		missing = missing or not ResourceLoader.exists(path)
	if audio == null or missing:
		return
	for case in [_buses, _one_shot_pool, _streams, _no_repeat, _ambience_targets, _ambience_fades,
			_ambience_one_shots, _foot_plants, _crouch_is_quieter, _jump_and_landing, _combat, _ward, _music]:
		await case.call()
	clock.running = true


func _frames(n: int) -> void:
	for i in n:
		await t.physics_frame


# --- buses ---

func _has_effect(bus: String, type: String) -> bool:
	return _effect(bus, type) != null


func _effect(bus: String, type: String) -> AudioEffect:
	var idx := AudioServer.get_bus_index(bus)
	for i in AudioServer.get_bus_effect_count(idx):
		var fx := AudioServer.get_bus_effect(idx, i)
		if fx.is_class(type) and AudioServer.is_bus_effect_enabled(idx, i):
			return fx
	return null


func _buses() -> void:
	for bus in BUS_NAMES:
		t.check(AudioServer.get_bus_index(bus) >= 0, "bus '%s' exists" % bus)
		if AudioServer.get_bus_index(bus) < 0:
			return
	for bus in ["Music", "Ambience", "SFX", "Footsteps"]:
		t.check(AudioServer.get_bus_send(AudioServer.get_bus_index(bus)) == &"Master", "%s feeds Master" % bus)
	for bus in ["SFX", "Footsteps"]:
		t.check(_has_effect(bus, "AudioEffectReverb"), "%s carries a reverb" % bus)
		var reverb := _effect(bus, "AudioEffectReverb") as AudioEffectReverb
		if reverb:
			t.check(reverb.room_size <= 0.5 and reverb.wet <= 0.3 and reverb.wet > 0.0,
				"%s reverb is a short courtyard slap, not a hall (room %.2f, wet %.2f)" % [bus, reverb.room_size, reverb.wet])
			t.check(reverb.damping <= 0.5, "%s reverb is bright (damping %.2f)" % [bus, reverb.damping])
	for bus in ["Music", "Ambience"]:
		t.check(not _has_effect(bus, "AudioEffectReverb"), "%s is left dry" % bus)
	t.check(_has_effect("Master", "AudioEffectHardLimiter") or _has_effect("Master", "AudioEffectLimiter"),
		"Master carries a limiter")
	t.check(AudioServer.get_bus_count() == BUS_NAMES.size(), "no bus is created twice (count %d)" % AudioServer.get_bus_count())

	var music := AudioServer.get_bus_index("Music")
	audio.set_bus_volume("Music", 0.5)
	t.near(AudioServer.get_bus_volume_db(music), linear_to_db(0.5), 0.01, "set_bus_volume takes a linear volume")
	t.near(audio.get_bus_volume("Music"), 0.5, 0.001, "get_bus_volume reads it back")
	audio.set_bus_volume("Music", 0.0)
	t.check(AudioServer.is_bus_mute(music) or AudioServer.get_bus_volume_db(music) <= -60.0, "volume 0 silences the bus")
	t.near(audio.get_bus_volume("Music"), 0.0, 0.001, "and reads back as 0")
	audio.set_bus_volume("Music", 1.0)
	t.near(AudioServer.get_bus_volume_db(music), 0.0, 0.01, "volume 1 is unity gain")
	t.check(not AudioServer.is_bus_mute(music), "and the bus is unmuted again")
	audio.set_bus_volume("NoSuchBus", 0.3)
	t.check(AudioServer.get_bus_count() == BUS_NAMES.size(), "an unknown bus name is ignored")


func _one_shot_pool() -> void:
	var sounds = load(SOUNDS)
	var stream: AudioStream = sounds.stream(sounds.FOOTSTEPS["stone"][0])
	t.check(stream != null, "a footstep stream loads through sounds.stream")
	if stream == null:
		return
	var p: AudioStreamPlayer3D = audio.play_at(stream, Vector3(3, 1, -2), &"Footsteps", -5.0, 0.1)
	t.check(p != null and p.stream == stream, "play_at returns the player it used")
	if p == null:
		return
	t.check(p.global_position.is_equal_approx(Vector3(3, 1, -2)), "the one-shot is placed in the world")
	t.check(p.bus == &"Footsteps", "on the bus asked for")
	t.near(p.volume_db, -5.0, 0.001, "at the volume asked for")
	t.check(p.pitch_scale >= 0.9 and p.pitch_scale <= 1.1, "pitch stays inside the range given")
	t.check(p.playing, "and it is playing")
	var pitches := {}
	for i in 200:
		var q: AudioStreamPlayer3D = audio.play_at(stream, Vector3(i, 0, 0), &"SFX", 0.0, 0.1)
		pitches[snappedf(q.pitch_scale, 0.001)] = true
	t.check(pitches.size() > 10, "pitch really varies from one shot to the next")
	var players := audio.find_children("*", "AudioStreamPlayer3D", true, false)
	t.check(players.size() <= 32, "200 one-shots reuse a small pool (%d players)" % players.size())
	var flat: AudioStreamPlayer3D = audio.play_at(stream, Vector3.ZERO)
	t.check(flat.bus == &"SFX" and is_equal_approx(flat.pitch_scale, 1.0), "defaults: SFX bus, no pitch change")
	t.check(audio.play_at(null, Vector3.ZERO) == null, "a missing stream plays nothing")
	audio.stop_all()
	var still := 0
	for q in players:
		if q.playing:
			still += 1
	t.check(still == 0, "stop_all silences the pool")


# --- files ---

func _is_looping(stream: AudioStream) -> bool:
	if stream is AudioStreamWAV:
		return stream.loop_mode != AudioStreamWAV.LOOP_DISABLED
	return bool(stream.get("loop"))


func _audio_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".import"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_audio_files(dir + "/" + d))
	return out


func _streams() -> void:
	var sounds = load(SOUNDS)
	var paths: PackedStringArray = sounds.all_paths()
	t.check(paths.size() >= 30, "the sound list names the whole set (%d)" % paths.size())
	var bad := PackedStringArray()
	for path in paths:
		if not path.begins_with(AUDIO_DIR + "/") or not ResourceLoader.exists(path):
			bad.append(path)
			continue
		var s := load(path) as AudioStream
		if s == null or s.get_length() <= 0.05:
			bad.append(path)
	t.check(bad.is_empty(), "every stream the code names exists under res://assets/audio and loads (bad: %s)" % ", ".join(bad))

	var loop_bad := PackedStringArray()
	for path in paths:
		var s := load(path) as AudioStream
		if s == null:
			continue
		var want: bool = path.trim_prefix(AUDIO_DIR + "/") in sounds.LOOPING
		if _is_looping(s) != want:
			loop_bad.append(path)
	t.check(sounds.LOOPING.size() >= 3, "some files are marked as loops")
	t.check(loop_bad.is_empty(), "exactly the files listed as loops are imported looping (wrong: %s)" % ", ".join(loop_bad))

	var on_disk := _audio_files(AUDIO_DIR)
	var total := 0
	var unused := PackedStringArray()
	for f in on_disk:
		total += FileAccess.get_file_as_bytes(f).size()
		if f not in paths:
			unused.append(f)
	t.check(total > 0 and total < 60 * 1024 * 1024, "the audio set is under 60 MB (%.1f MB)" % (total / 1048576.0))
	t.check(unused.is_empty(), "nothing in assets/audio is unused (%s)" % ", ".join(unused))
	t.check(sounds.stream("footsteps/no_such_file.ogg") == null, "a missing sound gives null, not a crash")
	t.check(sounds.FOOTSTEPS["stone"].size() >= 4, "several stone footstep variations")


func _no_repeat() -> void:
	var picker = load(NO_REPEAT).new(6)
	var last := -1
	var repeats := 0
	var seen := {}
	for i in 50:
		var n: int = picker.next()
		if n == last:
			repeats += 1
		if n < 0 or n >= 6:
			repeats += 100
		seen[n] = true
		last = n
	t.check(repeats == 0, "no sample index repeats back to back in 50 picks")
	t.check(seen.size() == 6, "all six variations get used")
	var single = load(NO_REPEAT).new(1)
	t.check(single.next() == 0 and single.next() == 0, "a single variation is still playable")

	# The footsteps node picks through it.
	var steps_node: Node = load(FOOTSTEPS).new()
	t.root.add_child(steps_node)
	var prev := -1
	var same := 0
	var kinds := {}
	for i in 50:
		var s: int = steps_node.pick_sample("stone")
		if s == prev:
			same += 1
		kinds[s] = true
		prev = s
	t.check(same == 0, "the same footstep sample is never chosen twice in a row over 50 picks")
	t.check(kinds.size() >= 4, "footsteps use at least four stone variations (%d)" % kinds.size())
	t.check(steps_node.pick_sample("no_such_surface") >= 0, "an unknown surface falls back to stone samples")
	steps_node.queue_free()


# --- ambience ---

func _ambience_targets() -> void:
	var amb = load(AMBIENCE)
	var day: Array = amb.DAY_LAYERS
	var night: Array = amb.NIGHT_LAYERS
	t.check(day.size() >= 3 and night.size() >= 2, "day has wind, cicadas and birds; night has crickets and wind")
	var noon: Dictionary = amb.layer_targets(12.0)
	var late: Dictionary = amb.layer_targets(23.0)
	var dusk: Dictionary = amb.layer_targets(19.0)
	for layer in day:
		t.check(float(noon[layer]) > 0.5, "day layer %s is audible at noon (%.2f)" % [layer, noon[layer]])
		t.check(float(late[layer]) < 0.001, "day layer %s is silent at 23:00 (%.2f)" % [layer, late[layer]])
		t.check(float(dusk[layer]) > 0.03 and float(dusk[layer]) < 0.97, "day layer %s is partly up at 19:00 (%.2f)" % [layer, dusk[layer]])
	for layer in night:
		t.check(float(noon[layer]) < 0.001, "night layer %s is silent at noon (%.2f)" % [layer, noon[layer]])
		t.check(float(late[layer]) > 0.5, "night layer %s is audible at 23:00 (%.2f)" % [layer, late[layer]])
		t.check(float(dusk[layer]) > 0.03 and float(dusk[layer]) < 0.97, "night layer %s is partly up at 19:00 (%.2f)" % [layer, dusk[layer]])
	# The targets themselves never jump, midnight included.
	var worst := 0.0
	var prev: Dictionary = amb.layer_targets(0.0)
	var silent_hours := 0
	for i in range(1, 481):
		var now: Dictionary = amb.layer_targets(fposmod(i * 0.05, 24.0))
		var loudest := 0.0
		for layer in now:
			worst = maxf(worst, absf(float(now[layer]) - float(prev[layer])))
			loudest = maxf(loudest, float(now[layer]))
		if loudest < 0.3:
			silent_hours += 1
		prev = now
	t.check(worst < 0.08, "targets change smoothly through the whole day (largest 3-minute step %.3f)" % worst)
	t.check(silent_hours == 0, "there is never an hour with no ambience at all")


func _ambience_fades() -> void:
	var amb: Node = load(AMBIENCE).new()
	amb.one_shots_enabled = false
	clock.set_hour(12.0)
	t.root.add_child(amb)
	amb.set_process(false)
	var day: Array = amb.DAY_LAYERS
	var night: Array = amb.NIGHT_LAYERS
	amb.advance(0.1)
	t.check(amb.level(day[0]) < 0.2, "ambience fades in from silence, it does not start at full level")
	for i in 300:
		amb.advance(0.1)
	var ok := true
	for layer in day:
		ok = ok and amb.level(layer) > 0.9 * float(amb.layer_targets(12.0)[layer]) and amb.is_layer_playing(layer)
	t.check(ok, "after half a minute at noon every day layer is up and playing")
	ok = true
	for layer in night:
		ok = ok and amb.level(layer) < 0.001 and not amb.is_layer_playing(layer)
	t.check(ok, "and no night layer is playing")
	var bus_ok := true
	for p in amb.find_children("*", "AudioStreamPlayer", true, false):
		bus_ok = bus_ok and p.bus == &"Ambience"
	t.check(bus_ok and amb.find_children("*", "AudioStreamPlayer", true, false).size() >= 5, "the beds play on the Ambience bus")

	clock.set_hour(23.0)
	amb.advance(0.1)
	t.check(amb.level(day[0]) > 0.7, "a jump of the clock is not a jump in the sound: day layers are still fading")
	t.check(amb.level(night[0]) < 0.3 and amb.level(night[0]) > 0.0, "and night layers are only starting to come in")
	var steps_to_silence := 1
	while amb.level(day[0]) > 0.001 and steps_to_silence < 2000:
		amb.advance(0.1)
		steps_to_silence += 1
	t.check(steps_to_silence >= 30, "the fade takes seconds (%.1f s)" % (steps_to_silence * 0.1))
	for i in 300:
		amb.advance(0.1)
	ok = true
	for layer in night:
		ok = ok and amb.level(layer) > 0.9 * float(amb.layer_targets(23.0)[layer]) and amb.is_layer_playing(layer)
	t.check(ok, "at 23:00 every night layer is up and playing")
	ok = true
	for layer in day:
		ok = ok and amb.level(layer) < 0.001 and not amb.is_layer_playing(layer)
	t.check(ok, "and the day layers have stopped")

	# A bed that is not a seamless file is looped by overlapping itself.
	var longest := 0.0
	for layer in night:
		longest = maxf(longest, amb.layer_length(layer))
	for i in int(longest * 10.0) + 100:
		amb.advance(0.1)
	ok = true
	for layer in night:
		ok = ok and amb.is_layer_playing(layer) and amb.level(layer) > 0.5
	t.check(ok, "beds are still playing after their own length has passed")
	amb.queue_free()
	await _frames(2)


func _ambience_one_shots() -> void:
	var amb: Node = load(AMBIENCE).new()
	clock.set_hour(12.0)
	t.root.add_child(amb)
	amb.set_process(false)
	var heard: Array = []
	amb.one_shot_played.connect(func(id: String, pos: Vector3) -> void: heard.append([id, pos]))
	for i in 6000:  # ten minutes
		amb.advance(0.1)
	t.check(heard.size() >= 8 and heard.size() <= 80, "one-shots are sparse: %d in ten minutes at noon" % heard.size())
	var day_ids: Array = amb.one_shot_ids(12.0)
	var night_ids: Array = amb.one_shot_ids(23.0)
	t.check(day_ids.size() >= 4, "several different sounds can be heard by day (%d)" % day_ids.size())
	t.check(night_ids.size() >= 2, "and some at night (%d)" % night_ids.size())
	t.check("crow" in day_ids and "crow" not in night_ids, "crows call by day only")
	t.check("anvil" in day_ids and "anvil" not in night_ids, "the smith works by day only")
	var listener: Vector3 = amb.listener_position()
	var repeats := 0
	var wrong := 0
	var near := 0
	var kinds := {}
	for i in heard.size():
		kinds[heard[i][0]] = true
		if i > 0 and heard[i][0] == heard[i - 1][0]:
			repeats += 1
		if heard[i][0] not in day_ids:
			wrong += 1
		if (heard[i][1] as Vector3).distance_to(listener) < 8.0:
			near += 1
	t.check(repeats == 0, "the same one-shot never plays twice running")
	t.check(wrong == 0, "only daytime sounds play at noon")
	t.check(near == 0, "one-shots are placed out around the listener, not on top of them")
	t.check(kinds.size() >= 3, "the ten minutes had variety (%d different sounds)" % kinds.size())
	heard.clear()
	clock.set_hour(23.0)
	for i in 6000:
		amb.advance(0.1)
	wrong = 0
	for h in heard:
		if h[0] not in night_ids:
			wrong += 1
	t.check(heard.size() >= 3 and wrong == 0, "at night only night sounds play (%d heard)" % heard.size())
	amb.queue_free()
	audio.stop_all()
	await _frames(2)


# --- footsteps ---

func _begin_walk_world() -> bool:
	world = Node3D.new()
	t.root.add_child(world)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2000, 1, 2000)
	col.shape = shape
	body.add_child(col)
	body.position = Vector3(0, -0.5, 0)
	world.add_child(body)
	player = load(PLAYER_SCENE).instantiate()
	player.position = Vector3(0, 0.02, 0)
	world.add_child(player)
	await _frames(30)
	var node: Node = player.get_node_or_null("Footsteps")
	t.check(node != null, "the player scene has a Footsteps node")
	if node == null:
		await _end_walk_world()
		return false
	steps.clear()
	landings.clear()
	jumps = 0
	node.stepped.connect(func(foot: StringName, surface: String, sample: int, volume_db: float) -> void:
		steps.append([foot, surface, sample, volume_db]))
	node.landed.connect(func(fall_speed: float, volume_db: float) -> void: landings.append([fall_speed, volume_db]))
	node.jumped.connect(func() -> void: jumps += 1)
	return true


func _end_walk_world() -> void:
	for a in ACTIONS:
		Input.action_release(a)
	world.queue_free()
	await _frames(3)
	audio.stop_all()


func _mean_volume(from: int = 0) -> float:
	var sum := 0.0
	for i in range(from, steps.size()):
		sum += float(steps[i][3])
	return sum / maxf(steps.size() - from, 1.0)


func _foot_plants() -> void:
	if not await _begin_walk_world():
		return
	await _frames(90)
	t.check(steps.is_empty(), "standing still makes no footsteps (%d heard)" % steps.size())

	Input.action_press(&"move_forward")
	await _frames(40)
	steps.clear()
	await _frames(600)
	var rate := steps.size() / 10.0
	t.check(rate >= 1.5 and rate <= 2.6, "jogging plants a foot 1.5-2.6 times a second (%.2f)" % rate)
	var alternates := true
	var surfaces_ok := true
	var same_sample := 0
	for i in steps.size():
		surfaces_ok = surfaces_ok and steps[i][1] == "stone"
		if i > 0:
			alternates = alternates and steps[i][0] != steps[i - 1][0]
			if steps[i][2] == steps[i - 1][2]:
				same_sample += 1
	t.check(steps.size() > 2 and alternates, "left and right feet alternate")
	t.check(surfaces_ok, "the bare test floor counts as stone")
	t.check(same_sample == 0, "no two steps in a row used the same sample")
	var jog_volume := _mean_volume()

	Input.action_press(&"sprint")
	await _frames(40)
	steps.clear()
	await _frames(600)
	var sprint_rate := steps.size() / 10.0
	t.check(sprint_rate > rate, "sprinting steps come faster than jogging (%.2f against %.2f a second)" % [sprint_rate, rate])
	t.check(sprint_rate <= 3.2, "and still at a human cadence (%.2f)" % sprint_rate)
	t.check(_mean_volume() > jog_volume, "sprinting steps are louder than jogging steps")
	Input.action_release(&"sprint")

	# Dropped from a height while still holding forward: no steps in the air.
	player.global_position += Vector3(0, 8, 0)
	player.velocity.y = 0.0
	await _frames(8)
	steps.clear()
	var airborne := 0
	for i in 40:
		await t.physics_frame
		if not player.is_on_floor():
			airborne += 1
	t.check(airborne >= 35, "the drop keeps the knight in the air for the check (%d frames)" % airborne)
	t.check(steps.is_empty(), "no footsteps while in the air (%d heard)" % steps.size())
	Input.action_release(&"move_forward")
	await _frames(80)
	t.check(player.is_on_floor(), "the knight lands")
	t.check(landings.size() == 1, "one landing sound for the fall (%d)" % landings.size())
	if landings.size() == 1:
		t.check(float(landings[0][0]) > 8.0, "it knows how fast the fall was (%.1f m/s)" % landings[0][0])
	await _frames(60)
	steps.clear()
	await _frames(60)
	t.check(steps.is_empty(), "silence again once stopped")
	await _end_walk_world()


func _crouch_is_quieter() -> void:
	if not await _begin_walk_world():
		return
	var steps_script = load(FOOTSTEPS)
	t.check(steps_script.step_volume_db(1.2, true) < steps_script.step_volume_db(3.6, false) - 6.0,
		"the volume rule makes a crouched step much quieter than a jogging one")
	t.check(steps_script.step_volume_db(5.6, false) > steps_script.step_volume_db(3.6, false)
		and steps_script.step_volume_db(3.6, false) > steps_script.step_volume_db(1.6, false),
		"and louder with speed: walk, jog, sprint")
	Input.action_press(&"move_forward")
	await _frames(40)
	steps.clear()
	await _frames(240)
	var quietest_jog := INF
	for s in steps:
		quietest_jog = minf(quietest_jog, float(s[3]))
	var jog_count := steps.size()
	Input.action_release(&"move_forward")
	await _frames(40)

	Input.action_press(&"crouch")
	await _frames(2)
	Input.action_release(&"crouch")
	await _frames(30)
	t.check(player.is_crouching, "the knight is crouched")
	Input.action_press(&"move_forward")
	await _frames(60)
	steps.clear()
	await _frames(300)
	var loudest_crouch := -INF
	for s in steps:
		loudest_crouch = maxf(loudest_crouch, float(s[3]))
	var crouch_rate := steps.size() / 5.0
	t.check(jog_count > 0 and steps.size() >= 4, "crouch-walking still plants feet (%d steps in 5 s)" % steps.size())
	t.check(crouch_rate <= 2.6, "at an unhurried cadence (%.2f a second)" % crouch_rate)
	t.check(loudest_crouch < quietest_jog, "every crouched step is quieter than every jogging step (%.1f dB against %.1f dB)"
		% [loudest_crouch, quietest_jog])
	await _end_walk_world()


func _jump_and_landing() -> void:
	if not await _begin_walk_world():
		return
	var steps_script = load(FOOTSTEPS)
	t.check(steps_script.landing_volume_db(9.0) > steps_script.landing_volume_db(3.0) + 3.0,
		"a hard landing is louder than a soft one")
	Input.action_press(&"jump")
	await _frames(2)
	Input.action_release(&"jump")
	await _frames(4)
	t.check(jumps == 1, "jumping makes one effort sound (%d)" % jumps)
	await _frames(100)
	t.check(player.is_on_floor() and landings.size() == 1, "and one landing (%d)" % landings.size())
	var hop_volume: float = landings[0][1] if landings.size() == 1 else 0.0
	player.global_position += Vector3(0, 6, 0)
	player.velocity.y = 0.0
	await _frames(120)
	t.check(landings.size() == 2, "a fall from a height lands once more (%d)" % landings.size())
	if landings.size() == 2:
		t.check(float(landings[1][1]) > hop_volume, "and heavier than the hop (%.1f dB against %.1f dB)" % [landings[1][1], hop_volume])
	t.check(jumps == 1, "being dropped is not a jump")
	# Walking off and on a low step is neither a jump nor a landing.
	var step := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6, 0.25, 3)
	col.shape = shape
	step.add_child(col)
	step.position = player.global_position + Vector3(0, 0.125 - player.global_position.y, -4.0)
	world.add_child(step)
	Input.action_press(&"move_forward")
	await _frames(150)
	t.check(jumps == 1 and landings.size() == 2, "a kerb is neither a jump nor a landing (%d jumps, %d landings)" % [jumps, landings.size()])
	await _end_walk_world()


# --- combat ---

const FAKE_FIGHTER := "extends Node
signal attack_started(direction: String)
signal released(direction: String)
signal died
"
const FAKE_COMBATANT := "extends Node
signal was_hit(result: Dictionary)
var fighter: Node
var body: Node3D
"


func _script(source: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = source
	s.reload()
	return s


func _combat() -> void:
	var sounds = load(SOUNDS)
	var sfx: Node = audio.get("combat")
	t.check(sfx != null, "the Audio autoload owns the combat sounds")
	if sfx == null:
		return
	for kind in ["swish", "hit", "block", "parry", "fall"]:
		t.check(sounds.COMBAT.has(kind) and sounds.COMBAT[kind].size() >= 3, "several '%s' sounds" % kind)
	var heard: Array = []
	var on_played := func(kind: String, path: String, pos: Vector3) -> void: heard.append([kind, path, pos])
	sfx.played.connect(on_played)

	# A stand-in fighter, found the way real ones are: a node named Combat in group "combatants".
	var body := Node3D.new()
	t.root.add_child(body)
	body.global_position = Vector3(7, 0, -3)
	var combatant: Node = _script(FAKE_COMBATANT).new()
	combatant.name = "Combat"
	combatant.fighter = _script(FAKE_FIGHTER).new()
	combatant.add_child(combatant.fighter)
	combatant.body = body
	combatant.add_to_group(&"combatants")
	body.add_child(combatant)
	await _frames(2)

	var cases := [
		["swish", func() -> void: combatant.fighter.released.emit("left")],
		["hit", func() -> void: combatant.was_hit.emit({"outcome": "hit"})],
		["block", func() -> void: combatant.was_hit.emit({"outcome": "blocked"})],
		["parry", func() -> void: combatant.was_hit.emit({"outcome": "parried"})],
		["fall", func() -> void: combatant.fighter.died.emit()],
	]
	for c in cases:
		heard.clear()
		for i in 30:
			(c[1] as Callable).call()
		var kind: String = c[0]
		var wrong := 0
		var repeats := 0
		for i in heard.size():
			if heard[i][0] != kind or heard[i][1] not in sounds.COMBAT[kind]:
				wrong += 1
			if i > 0 and heard[i][1] == heard[i - 1][1]:
				repeats += 1
		t.check(heard.size() == 30, "each '%s' signal plays one sound (%d for 30)" % [kind, heard.size()])
		t.check(wrong == 0, "'%s' picks from its own group of streams" % kind)
		t.check(repeats == 0, "'%s' never plays the same stream twice running" % kind)
		if not heard.is_empty():
			t.check((heard[0][2] as Vector3).distance_to(body.global_position) < 2.0, "'%s' sounds at the body" % kind)
	var p: AudioStreamPlayer3D = null
	for q in audio.find_children("*", "AudioStreamPlayer3D", true, false):
		if q.playing and q.bus == &"SFX":
			p = q
	t.check(p != null, "combat sounds play on the SFX bus")
	t.check(sfx.play("yodel", Vector3.ZERO) == "", "an unknown kind plays nothing")
	sfx.attach(combatant)
	heard.clear()
	combatant.fighter.died.emit()
	t.check(heard.size() == 1, "attaching twice does not double the sounds")
	sfx.played.disconnect(on_played)
	body.queue_free()
	await _frames(2)
	audio.stop_all()


# --- the ward: torches, wiring, surface ---

func _ward() -> void:
	var scene: Node3D = (load("res://world/courtyard.tscn") as PackedScene).instantiate()
	clock.set_hour(22.0)
	t.root.add_child(scene)
	await _frames(4)
	var torches: Array = t.get_nodes_in_group("torches")
	t.check(torches.size() >= 8, "the ward has its torches")
	var playing := 0
	var looping := 0
	var in_range := 0
	var offsets := {}
	for torch in torches:
		var p := torch.get_node_or_null("Crackle") as AudioStreamPlayer3D
		if p == null:
			continue
		if p.playing:
			playing += 1
		if p.stream != null and _is_looping(p.stream):
			looping += 1
		if p.max_distance >= 9.0 and p.max_distance <= 14.0:
			in_range += 1
		offsets[snappedf(float(p.get_meta("start_offset", -1.0)), 0.01)] = true
	t.check(playing == torches.size(), "every lit torch crackles at 22:00 (%d of %d)" % [playing, torches.size()])
	t.check(looping == torches.size(), "the crackle is a loop")
	t.check(in_range == torches.size(), "and carries about 10 m")
	t.check(offsets.size() >= torches.size() - 1, "torches start at different points of the loop (%d distinct)" % offsets.size())

	clock.set_hour(12.0)
	await _frames(90)
	playing = 0
	for torch in torches:
		var p := torch.get_node_or_null("Crackle") as AudioStreamPlayer3D
		if p != null and p.playing:
			playing += 1
	t.check(playing == 0, "no torch crackles once they are out (%d still playing)" % playing)
	clock.set_hour(22.0)
	await _frames(4)
	playing = 0
	for torch in torches:
		var p := torch.get_node_or_null("Crackle") as AudioStreamPlayer3D
		if p != null and p.playing:
			playing += 1
	t.check(playing == torches.size(), "and they crackle again when relit")
	if not torches.is_empty():
		var one: Node3D = torches[0]
		one.set_lit(false)
		one.set_lit(true)
		await _frames(90)
		t.check((one.get_node("Crackle") as AudioStreamPlayer3D).playing, "a torch relit mid fade-out keeps crackling")

	t.check(scene.get_node_or_null("Ambience") != null and scene.get_node("Ambience").get_script() == load(AMBIENCE),
		"the courtyard has its Ambience node")
	t.check(scene.get_node_or_null("Music") != null and scene.get_node("Music").get_script() == load(MUSIC),
		"the courtyard has its Music node")
	var knight: Node = scene.get("player")
	var feet: Node = knight.get_node_or_null("Footsteps") if knight != null else null
	t.check(feet != null, "the knight in the ward has footsteps")
	if feet != null:
		var spawn: Marker3D = scene.get_node("SpawnPoint")
		await _frames(4)
		t.check(feet.surface_at(spawn.global_position) == "stone", "surface_at is stone at the spawn point")
		t.check(feet.surface_at(Vector3(4.0, 0.0, 3.0)) == "stone", "and elsewhere inside the ward")
		# Other surfaces can be added by tagging the ground.
		var plank := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2, 0.2, 2)
		col.shape = shape
		plank.add_child(col)
		plank.set_meta("surface", "wood")
		scene.add_child(plank)
		plank.global_position = spawn.global_position + Vector3(0, 0.3, 0)
		await _frames(3)
		t.check(feet.surface_at(spawn.global_position + Vector3(0, 0.45, 0)) == "wood", "ground tagged with a surface is reported as that surface")
	scene.queue_free()
	await _frames(3)
	audio.stop_all()


# --- music ---

func _music() -> void:
	var sounds = load(SOUNDS)
	var music: Node = load(MUSIC).new()
	clock.set_hour(12.0)
	t.root.add_child(music)
	music.set_process(false)
	t.check(music.mood == "explore", "by day the mood is explore")
	t.check(music.state == "silence" and not music.player.playing, "music does not start with the game")
	t.check(music.time_to_next >= 20.0, "the first track waits a while (%.0f s)" % music.time_to_next)
	t.check(music.player.bus == &"Music", "music plays on the Music bus")
	var waited := 0.0
	while music.state == "silence" and waited < 600.0:
		music.advance(0.5)
		waited += 0.5
	t.check(music.state == "playing" and music.player.playing, "then a track starts (after %.0f s)" % waited)
	t.check(music.current_track in sounds.MUSIC["explore"], "from the explore list (%s)" % music.current_track)
	var target: float = music.track_volume_db()
	t.check(target <= -6.0, "at a low level that sits under the ambience (%.1f dB)" % target)
	t.check(music.player.volume_db < target - 12.0, "it fades in rather than starting at level")
	for i in 40:
		music.advance(0.5)
	t.near(music.player.volume_db, target, 0.1, "and reaches its level within 20 s")
	var first: String = music.current_track
	var length: float = music.player.stream.get_length()
	var played := 20.0
	while music.state == "playing" and played < length + 30.0:
		music.advance(1.0)
		played += 1.0
	t.check(music.state == "silence" and played >= length - 25.0, "the track plays through (%.0f of %.0f s) and then stops" % [played, length])
	t.check(music.time_to_next >= 60.0, "a long silence follows (%.0f s)" % music.time_to_next)
	waited = 0.0
	while music.state == "silence" and waited < 1200.0:
		music.advance(1.0)
		waited += 1.0
	t.check(music.state == "playing" and music.current_track != first, "the next track is a different one")

	# Night falls while a track plays: it fades out, then a night track follows.
	for i in 30:
		music.advance(0.5)
	clock.set_hour(23.0)
	music.advance(0.5)
	t.check(music.mood == "night", "at night the mood follows the clock")
	t.check(music.state == "fading_out" and music.player.playing, "the day track fades out, it is not cut")
	var fade := 0.5
	while music.state == "fading_out" and fade < 60.0:
		music.advance(0.5)
		fade += 0.5
	t.check(fade >= 3.0 and music.state == "silence" and not music.player.playing, "the fade takes seconds (%.1f s) and ends in silence" % fade)
	waited = 0.0
	while music.state == "silence" and waited < 1200.0:
		music.advance(1.0)
		waited += 1.0
	t.check(music.state == "playing" and music.current_track in sounds.MUSIC["night"], "the next track is a night one (%s)" % music.current_track)
	t.check(music.current_track not in sounds.MUSIC["explore"], "night uses different music from day")

	music.set_mood("none")
	t.check(music.mood == "none" and music.state == "fading_out", "set_mood('none') fades the music out")
	for i in 3600:
		music.advance(1.0)
	t.check(music.state == "silence" and not music.player.playing, "and nothing plays for the next hour")
	clock.set_hour(12.0)
	music.advance(1.0)
	t.check(music.mood == "none", "a mood set by hand is not overridden by the clock")
	music.set_mood("battle hymn")
	t.check(music.mood == "none", "an unknown mood is ignored")
	music.set_mood("explore")
	waited = 0.0
	while music.state == "silence" and waited < 1200.0:
		music.advance(1.0)
		waited += 1.0
	t.check(music.state == "playing" and music.current_track in sounds.MUSIC["explore"], "set_mood('explore') brings day music back")
	music.follow_clock = true
	clock.set_hour(2.0)
	music.advance(0.5)
	t.check(music.mood == "night", "follow_clock hands the mood back to the clock")
	music.queue_free()
	await _frames(2)
