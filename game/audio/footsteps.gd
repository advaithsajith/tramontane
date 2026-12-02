extends Node3D
## Footsteps for a character on the shared humanoid rig. Add as a child of the
## CharacterBody3D. A step sounds when a foot really plants: the moment the
## foot bone stops swinging forward and starts travelling back under the body.
## Also the landing after a fall and the cloth-and-mail rustle of a jump.

signal stepped(foot: StringName, surface: String, sample: int, volume_db: float)
signal landed(fall_speed: float, volume_db: float)
signal jumped

const Sounds := preload("res://audio/sounds.gd")
const NoRepeat := preload("res://audio/no_repeat.gd")

const FEET: Array[StringName] = [&"L", &"R"]
const FOOT_BONES := {&"L": "DEF-foot.L", &"R": "DEF-foot.R"}
const TOE_BONE := "DEF-toe.L"
const DEFAULT_SURFACE := "stone"
const MIN_SPEED := 0.3  ## slower than this the knight is shuffling, not stepping
const SAME_FOOT_GAP := 0.25
const ANY_FOOT_GAP := 0.12
const AIR_GRACE := 0.08  ## kerbs and stairs lift the body off the floor for a frame or two
const LAND_MIN_AIR := 0.25
const ARMOUR_DELAY := 0.04  ## mail settles just after the boot lands

var body: CharacterBody3D
var skeleton: Skeleton3D

var _bones: Dictionary = {}
var _forward := Vector3.FORWARD  # in skeleton space
var _prev: Dictionary = {}
var _armed: Dictionary = {}
var _since: Dictionary = {}
var _since_any := 1.0
var _last_foot: StringName = &""
var _air_time := 0.0
var _was_grounded := true
var _fall_speed := 0.0
var _airborne_for := 0.0
var _pending: Array = []  # [seconds left, path, volume_db]
var _pickers: Dictionary = {}


static func step_volume_db(speed: float, crouching: bool) -> float:
	var db := lerpf(-8.0, 2.0, clampf(inverse_lerp(1.0, 5.6, speed), 0.0, 1.0))
	return db - 9.0 if crouching else db


static func landing_volume_db(fall_speed: float) -> float:
	return lerpf(-10.0, 3.0, clampf((fall_speed - 2.0) / 8.0, 0.0, 1.0))


func _ready() -> void:
	body = get_parent() as CharacterBody3D
	for foot in FEET:
		_armed[foot] = false
		_since[foot] = 1.0


## Which surface is underfoot at a world position. Ground can be tagged with a
## "surface" metadata string on its collider or an ancestor; untagged is stone.
func surface_at(position: Vector3) -> String:
	if not is_inside_tree():
		return DEFAULT_SURFACE
	var q := PhysicsRayQueryParameters3D.create(position + Vector3.UP * 0.6, position + Vector3.DOWN * 1.0)
	if body != null:
		q.exclude = [body.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var node: Node = hit.get("collider") as Node
	for i in 4:
		if node == null:
			break
		if node.has_meta(&"surface"):
			return str(node.get_meta(&"surface"))
		node = node.get_parent()
	return DEFAULT_SURFACE


## Index of the next sample for a surface: never the same twice running.
func pick_sample(surface: String) -> int:
	return _pick(surface, _step_list(surface).size())


func _step_list(surface: String) -> Array:
	return Sounds.FOOTSTEPS.get(surface, Sounds.FOOTSTEPS[DEFAULT_SURFACE])


func _pick(key: String, count: int) -> int:
	if not _pickers.has(key):
		_pickers[key] = NoRepeat.new(count)
	return (_pickers[key] as NoRepeat).next()


func _find_skeleton() -> bool:
	var found := body.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return false
	var skel := found[0] as Skeleton3D
	for foot in FEET:
		var idx := skel.find_bone(FOOT_BONES[foot])
		if idx < 0:
			return false
		_bones[foot] = idx
	var toe := skel.find_bone(TOE_BONE)
	if toe >= 0:
		var toes := skel.get_bone_global_rest(toe).origin - skel.get_bone_global_rest(_bones[&"L"]).origin
		toes.y = 0.0
		if toes.length() > 0.001:
			_forward = toes.normalized()
	skeleton = skel
	for foot in FEET:
		_prev[foot] = _along(foot)
	return true


## How far forward of the hips a foot is, in metres.
func _along(foot: StringName) -> float:
	return skeleton.get_bone_global_pose(_bones[foot]).origin.dot(_forward) * skeleton.global_basis.get_scale().y


func _physics_process(delta: float) -> void:
	if body == null:
		return
	if not is_instance_valid(skeleton) and not _find_skeleton():
		return
	_play_pending(delta)
	var grounded := body.is_on_floor()
	_air_time = 0.0 if grounded else _air_time + delta
	_track_air(grounded)

	var flat := Vector3(body.velocity.x, 0.0, body.velocity.z)
	var speed := flat.length()
	var world_forward := skeleton.global_basis * _forward
	var reverse := flat.dot(world_forward) < -0.3 * speed * world_forward.length()
	var stepping := _air_time <= AIR_GRACE and speed > MIN_SPEED
	_since_any += delta
	for foot in FEET:
		var now := _along(foot)
		var u: float = (now - float(_prev[foot])) / maxf(delta, 0.0001)
		_prev[foot] = now
		_since[foot] = float(_since[foot]) + delta
		if reverse:
			u = -u
		if not stepping:
			_armed[foot] = false
		elif u > maxf(0.15, 0.25 * speed):
			_armed[foot] = true  # swinging forward
		elif _armed[foot] and u <= 0.0:
			_armed[foot] = false
			_plant(foot, speed)


func _plant(foot: StringName, speed: float) -> void:
	if float(_since[foot]) < SAME_FOOT_GAP or _since_any < ANY_FOOT_GAP:
		return
	if foot == _last_foot and _since_any < 0.8:
		return  # a blend wobble, not a second step on the same foot
	_since[foot] = 0.0
	_since_any = 0.0
	_last_foot = foot
	var pos: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(_bones[foot]).origin
	var surface := surface_at(pos)
	var sample := pick_sample(surface)
	var crouching := bool(body.get(&"is_crouching"))
	var volume := step_volume_db(speed, crouching) + randf_range(-0.8, 0.8)
	Audio.play_at(Sounds.stream(_step_list(surface)[sample]), pos, &"Footsteps", volume - 6.0, 0.06, 3.5, 40.0)
	# Mail on every step, leather creak on most; both follow the step's weight.
	_pending.append([ARMOUR_DELAY, Sounds.MAIL[_pick("mail", Sounds.MAIL.size())], 8.0 + volume * 0.7])
	if randf() < 0.6:
		_pending.append([ARMOUR_DELAY + 0.03, Sounds.LEATHER[_pick("leather", Sounds.LEATHER.size())], 5.0 + volume * 0.7])
	stepped.emit(foot, surface, sample, volume)


func _track_air(grounded: bool) -> void:
	if not grounded:
		_fall_speed = maxf(-body.velocity.y, 0.0)
		if _was_grounded and body.velocity.y > 1.5:
			_jump()
		_was_grounded = false
		_airborne_for = _air_time
		return
	if not _was_grounded and _airborne_for >= LAND_MIN_AIR:
		_land(_fall_speed)
	_was_grounded = true
	_airborne_for = 0.0



func _jump() -> void:
	var pos := body.global_position + Vector3(0.0, 1.0, 0.0)
	Audio.play_at(Sounds.stream(Sounds.CLOTH[_pick("cloth", Sounds.CLOTH.size())]), pos, &"Footsteps", -6.0, 0.08, 3.5, 40.0)
	Audio.play_at(Sounds.stream(Sounds.MAIL[_pick("mail", Sounds.MAIL.size())]), pos, &"Footsteps", 6.0, 0.08, 3.5, 40.0)
	jumped.emit()


func _land(fall_speed: float) -> void:
	var volume := landing_volume_db(fall_speed)
	var pos := body.global_position
	Audio.play_at(Sounds.stream(Sounds.LAND[_pick("land", Sounds.LAND.size())]), pos, &"Footsteps", volume - 4.0, 0.05, 3.5, 40.0)
	if fall_speed > 5.0:
		Audio.play_at(Sounds.stream(Sounds.THUD[_pick("thud", Sounds.THUD.size())]), pos, &"Footsteps", volume - 8.0, 0.05, 3.5, 40.0)
	_pending.append([ARMOUR_DELAY, Sounds.MAIL_HEAVY[_pick("mail_heavy", Sounds.MAIL_HEAVY.size())], volume - 10.0])
	_since_any = 0.0  # the landing is the step; do not double it
	landed.emit(fall_speed, volume)


func _play_pending(delta: float) -> void:
	var i := 0
	while i < _pending.size():
		var item: Array = _pending[i]
		item[0] = float(item[0]) - delta
		if float(item[0]) <= 0.0:
			Audio.play_at(Sounds.stream(item[1]), body.global_position + Vector3(0.0, 1.0, 0.0), &"Footsteps", item[2], 0.07, 3.5, 40.0)
			_pending.remove_at(i)
		else:
			i += 1
