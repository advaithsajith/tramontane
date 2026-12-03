class_name CharacterAnim
extends RefCounted
## Locomotion animation for anyone on the shared humanoid rig.
##
## The clips are in place (no root motion), so the feet only stay planted if the
## clip is played at the speed its stride was animated for. Each moving clip has
## a natural ground speed: how fast the ball of the planted foot travels
## backwards. Measured by tools/blender/make_standin.py on the Quaternius
## Universal Animation Library clips (30 fps, 1.83 m mannequin):
##
##   clip          cycle     natural speed   stride per cycle
##   walk          1.333 s   1.02 m/s        1.36 m
##   jog           0.933 s   5.90 m/s        5.50 m
##   sprint        0.667 s   8.90 m/s        5.94 m
##   crouch_walk   2.000 s   0.69 m/s        1.39 m
##
## The library's jog and sprint are long-striding runs, far faster than the
## game's 3.6 and 5.6 m/s, so slowing one clip to fit would look like slow
## motion. Instead the gait clips are kept in phase (every cycle starts on the
## left foot's strike), blended by speed, and the shared cycle time is chosen
## so that blended stride / blended cycle equals the ground speed.

const LOOPING: Array[StringName] = [&"idle", &"walk", &"jog", &"sprint", &"crouch_idle", &"crouch_walk", &"fall"]
const ONE_SHOT: Array[StringName] = [&"jump_start", &"land"]
const NATURAL_SPEED := {&"walk": 1.02, &"jog": 5.90, &"sprint": 8.90, &"crouch_walk": 0.69}
## Standing gaits, slowest first.
const GAITS: Array[StringName] = [&"walk", &"jog", &"sprint"]

const FADE := 0.15  ## cross-fade between ground, jump, fall and land
const CROUCH_FADE := 0.25
const FALL_GRACE := 0.2  ## airborne this long without jumping before the fall pose (steps, kerbs)
const LAND_MIN_AIR := 0.3  ## shorter hops skip the landing crouch
const MAX_RATE := 2.2  ## never play a cycle faster than this multiple of its own speed

const COMBAT_CLIPS := "res://assets/characters/anim_combat.glb"
## The full library: the seated "Driving_Loop" pose stands in for riding.
const LIBRARY_CLIPS := "res://assets/characters/anim_library.glb"
const RIDE_CLIP := &"Driving_Loop"
## Lower-body bones: actions and the guard leave these to the walk cycle.
const LEG_WORDS := ["root", "hips", "thigh", "shin", "foot", "toe", "cloth_"]
const GUARD_HOLD := 0.38  ## how far into the block clip the held guard pose sits

var tree: AnimationTree
var has_combat := false
var _ap: AnimationPlayer
var _guard := 0.0
var _guard_target := 0.0
var _dead := false

var _lengths: Dictionary = {}
var _state: StringName = &"ground"
var _state_time := 0.0
var _air_time := 0.0
var _land_left := 0.0
var _crouch := 0.0
var _ground_weights: Dictionary = {&"idle": 1.0}


## Marks the cyclic clips as looping; the library ships them without loop flags.
static func setup_loops(ap: AnimationPlayer) -> void:
	for clip in LOOPING:
		if ap.has_animation(clip):
			ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR


static func has_clips(ap: AnimationPlayer) -> bool:
	for clip in LOOPING + ONE_SHOT:
		if not ap.has_animation(clip):
			return false
	return true


## How to mix the standing gaits at a ground speed. `lengths` maps clip name to
## cycle seconds. Returns `move` (0 = idle, 1 = full stride), `weights` (share
## of walk, jog and sprint within the moving part) and `cycle` (seconds for one
## shared cycle).
static func gait_blend(speed: float, lengths: Dictionary) -> Dictionary:
	var v := absf(speed)
	var weights := {}
	for g in GAITS:
		weights[g] = 0.0
	var slow: StringName = GAITS[0]
	var slow_speed: float = NATURAL_SPEED[slow]
	if v <= slow_speed:
		# Slower than a walk: shorten the stride by mixing in idle, keep the cadence.
		weights[slow] = 1.0
		return {"move": v / slow_speed, "weights": weights, "cycle": float(lengths[slow])}
	for i in range(1, GAITS.size()):
		var a: StringName = GAITS[i - 1]
		var b: StringName = GAITS[i]
		if v > float(NATURAL_SPEED[b]):
			continue
		var ta: float = lengths[a]
		var tb: float = lengths[b]
		var da: float = float(NATURAL_SPEED[a]) * ta
		var db: float = float(NATURAL_SPEED[b]) * tb
		# Solve (da + w (db - da)) / (ta + w (tb - ta)) = v for the share of b.
		var w := clampf((v * ta - da) / ((db - da) - v * (tb - ta)), 0.0, 1.0)
		weights[a] = 1.0 - w
		weights[b] = w
		return {"move": 1.0, "weights": weights, "cycle": lerpf(ta, tb, w)}
	var fast: StringName = GAITS[GAITS.size() - 1]
	var tf: float = lengths[fast]
	weights[fast] = 1.0
	return {"move": 1.0, "weights": weights, "cycle": maxf(float(NATURAL_SPEED[fast]) * tf / v, tf / MAX_RATE)}


func _init(ap: AnimationPlayer) -> void:
	_ap = ap
	setup_loops(ap)
	has_combat = add_clips_from(ap, COMBAT_CLIPS) and ap.has_animation(&"block")
	add_clips_from(ap, LIBRARY_CLIPS)
	for clip in LOOPING + ONE_SHOT:
		_lengths[clip] = ap.get_animation(clip).length
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	tree.tree_root = _build()
	ap.get_parent().add_child(tree)
	tree.root_node = tree.get_path_to(ap.get_node(ap.root_node))
	tree.anim_player = tree.get_path_to(ap)
	tree.active = true


## Copies every clip in another model file into this player's library,
## re-addressed to this character's skeleton. Both files must use the same
## bone names. Returns false if the file is missing.
static func add_clips_from(ap: AnimationPlayer, path: String) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var lib := ap.get_animation_library(&"")
	var skel_path := String(ap.get_animation(&"idle").track_get_path(0)).get_slice(":", 0)
	var scene: Node = (load(path) as PackedScene).instantiate()
	var players := scene.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		scene.free()
		return false
	var src: AnimationPlayer = players[0]
	for clip in src.get_animation_list():
		if lib.has_animation(clip):
			continue
		var a: Animation = src.get_animation(clip).duplicate()
		for i in a.get_track_count():
			var bone := String(a.track_get_path(i)).get_slice(":", 1)
			a.track_set_path(i, NodePath(skel_path + ":" + bone))
		lib.add_animation(clip, a)
	scene.free()
	pin_in_place(ap)
	return true


## Movement comes from the game, never from a clip. Some library clips slide
## the hips or root sideways (a knockback, a lunge, a death), which showed as
## the body flying off and snapping back. This holds every clip to the spot it
## starts on, keeping only its up-and-down motion.
static func pin_in_place(ap: AnimationPlayer) -> void:
	for clip in ap.get_animation_list():
		var a := ap.get_animation(clip)
		# Walk cycles keep their hip sway: it is what stops the feet sliding.
		if a.has_meta(&"pinned") or clip in LOOPING or clip in ONE_SHOT:
			continue
		for i in a.get_track_count():
			if a.track_get_type(i) != Animation.TYPE_POSITION_3D or a.track_get_key_count(i) == 0:
				continue
			var first: Vector3 = a.track_get_key_value(i, 0)
			for k in a.track_get_key_count(i):
				var v: Vector3 = a.track_get_key_value(i, k)
				a.track_set_key_value(i, k, Vector3(first.x, v.y, first.z))
		a.set_meta(&"pinned", true)


## Plays a one-off upper-body clip (a sword swing) over the walk cycle,
## stretched or squeezed to last `duration` seconds.
func play_action(clip: StringName, duration: float = 0.0) -> void:
	if not has_combat or _dead or not _ap.has_animation(clip):
		return
	(tree.tree_root.get_node(&"action_clip") as AnimationNodeAnimation).animation = clip
	var length := _ap.get_animation(clip).length
	tree.set(&"parameters/action_rate/scale", length / duration if duration > 0.0 else 1.0)
	tree.set(&"parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Playback speed of the running one-off clip (the combatant steers it phase by phase).
func set_action_rate(rate: float) -> void:
	if has_combat:
		tree.set(&"parameters/action_rate/scale", rate)


## Native length of a clip in seconds, 0 if missing.
func clip_length(clip: StringName) -> float:
	return _ap.get_animation(clip).length if _ap.has_animation(clip) else 0.0


func stop_action() -> void:
	if has_combat:
		tree.set(&"parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


## Plays a one-off whole-body clip (a stagger, a roll).
func play_full(clip: StringName, duration: float = 0.0) -> void:
	if not has_combat or _dead or not _ap.has_animation(clip):
		return
	(tree.tree_root.get_node(&"full_clip") as AnimationNodeAnimation).animation = clip
	var length := _ap.get_animation(clip).length
	tree.set(&"parameters/full_rate/scale", length / duration if duration > 0.0 else 1.0)
	tree.set(&"parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	tree.set(&"parameters/full/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Raises or lowers the guard; it eases in and out in update().
func set_guard(on: bool) -> void:
	_guard_target = 1.0 if on else 0.0


## The tree is switched off and the death clip plays once and holds.
## Holds the current pose for `seconds` (hit-stop on contact).
func freeze(seconds: float) -> void:
	if tree == null or seconds <= 0.0 or _dead:
		return
	_freeze_token += 1
	var token := _freeze_token
	if tree.callback_mode_process != AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL:
		_resume_mode = tree.callback_mode_process
		tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var t := tree.get_tree().create_timer(seconds, true, true, true)
	t.timeout.connect(_unfreeze.bind(token))


## Only the latest freeze's timer thaws the pose (game time, not the wall clock).
func _unfreeze(token: int) -> void:
	if tree == null or token != _freeze_token:
		return
	tree.callback_mode_process = _resume_mode


var _freeze_token := 0
var _resume_mode := AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS


## Dead and handed over to a ragdoll: the clips stop driving the bones.
func go_limp() -> void:
	_dead = true
	tree.active = false
	_ap.pause()


func play_death() -> void:
	if _dead:
		return
	_dead = true
	tree.active = false
	if _ap.has_animation(&"death"):
		_ap.get_animation(&"death").loop_mode = Animation.LOOP_NONE
		_ap.play(&"death", 0.15)


## Sitting a horse: the tree stops and the seated loop plays.
func set_riding(on: bool) -> void:
	if on:
		tree.active = false
		if _ap.has_animation(RIDE_CLIP):
			_ap.get_animation(RIDE_CLIP).loop_mode = Animation.LOOP_LINEAR
			_ap.play(RIDE_CLIP, 0.25)
	else:
		_ap.stop()
		tree.active = not _dead


func revive() -> void:
	if not _dead:
		return
	_dead = false
	_ap.stop()
	tree.active = true


## Call on the frame the character leaves the ground by jumping.
func jump() -> void:
	_enter(&"jump_start")


## `speed` is horizontal ground speed in m/s, negative when moving backwards
## relative to the body. `fall_speed` is the downward speed just before this
## frame's move, used to size the landing.
func update(delta: float, speed: float, grounded: bool, crouching: bool, fall_speed: float = 0.0) -> void:
	if has_combat:
		# The guard clip is frozen at its raised pose.
		tree.set(&"parameters/guard_hold/scale", 0.0)
		_guard = move_toward(_guard, _guard_target, delta / 0.12)
		tree.set(&"parameters/guard/blend_amount", _guard)
	var back := speed < -0.05
	var v := absf(speed)

	var g := gait_blend(v, _lengths)
	var w: Dictionary = g.weights
	var lower: float = float(w[&"walk"]) + float(w[&"jog"])
	tree.set(&"parameters/gait_lo/blend_amount", float(w[&"jog"]) / lower if lower > 0.0 else 1.0)
	tree.set(&"parameters/gait_hi/blend_amount", float(w[&"sprint"]))
	tree.set(&"parameters/stand_rate/scale", (-1.0 if back else 1.0) / float(g.cycle))
	tree.set(&"parameters/move/blend_amount", float(g.move))

	var crouch_speed: float = NATURAL_SPEED[&"crouch_walk"]
	var crouch_len: float = _lengths[&"crouch_walk"]
	var crouch_move := minf(v / crouch_speed, 1.0)
	var crouch_cycle := crouch_len if v <= crouch_speed else maxf(crouch_speed * crouch_len / v, crouch_len / MAX_RATE)
	tree.set(&"parameters/crouch_rate/scale", (-1.0 if back else 1.0) / crouch_cycle)
	tree.set(&"parameters/crouch_move/blend_amount", crouch_move)

	_crouch = move_toward(_crouch, 1.0 if crouching else 0.0, delta / CROUCH_FADE)
	var c := smoothstep(0.0, 1.0, _crouch)
	tree.set(&"parameters/crouch/blend_amount", c)

	_ground_weights = {
		&"idle": (1.0 - c) * (1.0 - float(g.move)),
		&"walk": (1.0 - c) * float(g.move) * float(w[&"walk"]),
		&"jog": (1.0 - c) * float(g.move) * float(w[&"jog"]),
		&"sprint": (1.0 - c) * float(g.move) * float(w[&"sprint"]),
		&"crouch_idle": c * (1.0 - crouch_move),
		&"crouch_walk": c * crouch_move,
	}
	_update_air(delta, grounded, fall_speed)


## The blend being aimed for: clip name to share, summing to 1. Cross-fades
## between ground, jump, fall and land are not included.
func weights() -> Dictionary:
	if _state != &"ground":
		return {_state: 1.0}
	return _ground_weights


## The clip with the largest share of the blend.
func dominant() -> StringName:
	var best: StringName = &""
	var most := -1.0
	var all := weights()
	for clip in all:
		if float(all[clip]) > most:
			most = all[clip]
			best = clip
	return best


func _update_air(delta: float, grounded: bool, fall_speed: float) -> void:
	_state_time += delta
	if grounded:
		if _state == &"fall" or (_state == &"jump_start" and _state_time > 0.1):
			if _air_time >= LAND_MIN_AIR:
				_land_left = lerpf(0.1, 0.45, clampf((fall_speed - 3.0) / 6.0, 0.0, 1.0))
				_enter(&"land")
			else:
				_enter(&"ground")
		elif _state == &"land":
			_land_left -= delta
			if _land_left <= 0.0:
				_enter(&"ground")
		_air_time = 0.0
		return
	_air_time += delta
	if _state == &"jump_start":
		if _state_time >= float(_lengths[&"jump_start"]) - FADE:
			_enter(&"fall")
	elif _state != &"fall" and _air_time > FALL_GRACE:
		_enter(&"fall")


func _enter(state: StringName) -> void:
	if state == _state:
		return
	_state = state
	_state_time = 0.0
	tree.set(&"parameters/air/transition_request", String(state))


func _build() -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()
	for clip in [&"idle", &"crouch_idle", &"jump_start", &"fall", &"land"]:
		bt.add_node(clip, _clip(clip, false))
	for clip in [&"walk", &"jog", &"sprint", &"crouch_walk"]:
		bt.add_node(clip, _clip(clip, true))
	_blend(bt, &"gait_lo", &"walk", &"jog")
	_blend(bt, &"gait_hi", &"gait_lo", &"sprint")
	_rate(bt, &"stand_rate", &"gait_hi")
	_blend(bt, &"move", &"idle", &"stand_rate")
	_rate(bt, &"crouch_rate", &"crouch_walk")
	_blend(bt, &"crouch_move", &"crouch_idle", &"crouch_rate")
	_blend(bt, &"crouch", &"move", &"crouch_move")

	var air := AnimationNodeTransition.new()
	air.xfade_time = FADE
	var inputs: Array[StringName] = [&"ground", &"jump_start", &"fall", &"land"]
	air.input_count = inputs.size()
	bt.add_node(&"air", air)
	for i in inputs.size():
		air.set_input_name(i, String(inputs[i]))
		# The ground blend keeps its place in the stride; the air clips restart.
		air.set_input_reset(i, inputs[i] != &"ground")
	bt.connect_node(&"air", 0, &"crouch")
	bt.connect_node(&"air", 1, &"jump_start")
	bt.connect_node(&"air", 2, &"fall")
	bt.connect_node(&"air", 3, &"land")
	if not has_combat:
		bt.connect_node(&"output", 0, &"air")
		return bt

	# Guard: the block clip frozen at its raised pose, blended over the arms.
	var guard_clip := AnimationNodeAnimation.new()
	guard_clip.animation = &"block"
	guard_clip.use_custom_timeline = true
	guard_clip.timeline_length = 1.0
	guard_clip.stretch_time_scale = true
	guard_clip.start_offset = GUARD_HOLD * _ap.get_animation(&"block").length
	bt.add_node(&"guard_clip", guard_clip)
	var guard_hold := AnimationNodeTimeScale.new()
	bt.add_node(&"guard_hold", guard_hold)
	bt.connect_node(&"guard_hold", 0, &"guard_clip")
	var guard := AnimationNodeBlend2.new()
	_upper_body_only(guard)
	bt.add_node(&"guard", guard)
	bt.connect_node(&"guard", 0, &"air")
	bt.connect_node(&"guard", 1, &"guard_hold")

	# Action: a swing on the upper body while the legs keep walking.
	var action_clip := AnimationNodeAnimation.new()
	action_clip.animation = &"atk_left"
	bt.add_node(&"action_clip", action_clip)
	bt.add_node(&"action_rate", AnimationNodeTimeScale.new())
	bt.connect_node(&"action_rate", 0, &"action_clip")
	var action := AnimationNodeOneShot.new()
	action.fadein_time = 0.07
	action.fadeout_time = 0.2
	_upper_body_only(action)
	bt.add_node(&"action", action)
	bt.connect_node(&"action", 0, &"guard")
	bt.connect_node(&"action", 1, &"action_rate")

	# Full: whole-body one-offs such as a stagger.
	var full_clip := AnimationNodeAnimation.new()
	full_clip.animation = &"knockback"
	bt.add_node(&"full_clip", full_clip)
	bt.add_node(&"full_rate", AnimationNodeTimeScale.new())
	bt.connect_node(&"full_rate", 0, &"full_clip")
	var full := AnimationNodeOneShot.new()
	full.fadein_time = 0.06
	full.fadeout_time = 0.25
	bt.add_node(&"full", full)
	bt.connect_node(&"full", 0, &"action")
	bt.connect_node(&"full", 1, &"full_rate")
	bt.connect_node(&"output", 0, &"full")
	return bt


## Restricts a blend node to bones above the hips.
func _upper_body_only(node: AnimationNode) -> void:
	node.filter_enabled = true
	var idle := _ap.get_animation(&"idle")
	for i in idle.get_track_count():
		var path := String(idle.track_get_path(i))
		var bone := path.get_slice(":", 1)
		var lower := false
		for word in LEG_WORDS:
			if bone.contains(word):
				lower = true
		if not lower:
			node.set_filter_path(NodePath(path), true)


## A clip node. Gait clips are stretched to a one-second cycle so that they stay
## in phase with each other whatever their own lengths; a TimeScale node after
## the blend then sets the real cadence.
func _clip(clip: StringName, one_second_cycle: bool) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = clip
	if one_second_cycle:
		n.use_custom_timeline = true
		n.timeline_length = 1.0
		n.stretch_time_scale = true
		n.loop_mode = Animation.LOOP_LINEAR
	return n


func _blend(bt: AnimationNodeBlendTree, id: StringName, a: StringName, b: StringName) -> void:
	var n := AnimationNodeBlend2.new()
	n.sync = true  # keep the silent input's clock running so the gaits stay in phase
	bt.add_node(id, n)
	bt.connect_node(id, 0, a)
	bt.connect_node(id, 1, b)


func _rate(bt: AnimationNodeBlendTree, id: StringName, input: StringName) -> void:
	bt.add_node(id, AnimationNodeTimeScale.new())
	bt.connect_node(id, 0, input)
