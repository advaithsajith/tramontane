class_name Player
extends CharacterBody3D
## The knight the player controls. One body for first and third person: `V`
## only moves the camera and hides the helm, so movement state carries across.
##
## The body node itself never turns. `body_yaw` turns the Model child, and the
## camera rig keeps its own yaw and pitch.

signal view_changed(v: String)

const VIEWS: Array[String] = ["first", "third"]
const KNIGHT := "res://assets/characters/knight.glb"
const STANDIN := "res://assets/characters/knight_standin.glb"
## Meshes that would block the first-person camera. They keep casting shadows.
const HIDDEN_IN_FIRST: Array[String] = ["helm", "coif"]
const HEAD_BONE := "DEF-head"
const COYOTE_TIME := 0.1
const Anim := preload("res://characters/character_anim.gd")

@export_group("Speeds")
@export var speed_walk := 1.6
@export var speed_jog := 3.6
@export var speed_sprint := 5.6
@export var speed_crouch := 1.2

@export_group("Movement")
@export var acceleration := 20.0
@export var deceleration := 18.0
## Share of ground acceleration available in the air.
@export_range(0.0, 1.0) var air_control := 0.2
@export var jump_height := 0.8
## How fast the body turns to face its movement in third person, radians per second.
@export var turn_speed := 10.0
## Tallest ledge walked up without jumping.
@export var step_height := 0.3
@export var stand_height := 1.8
@export var crouch_height := 1.1
## Falling below this height returns the player to `spawn_position`.
@export var fall_limit := -20.0

@export_group("Look")
## Radians of turn per pixel of mouse travel.
@export var mouse_sensitivity := 0.0025
@export var capture_mouse := true

var view := "third"
var is_crouching := false
var is_sprinting := false
## Caps Lock toggles a slow walk in place of the default jog.
var is_walking := false
## Multiplies movement speed; combat lowers it while swinging or guarding.
var speed_scale := 1.0
## True while dead: no walking, jumping or crouching.
var frozen := false
## The horse being ridden, or null.
var riding: Node = null
## The play-test bot moves the mouse without capturing the real cursor.
var synthetic_look := false
var _combat_cam := 0.0
var body_yaw := 0.0
var anim: Anim
var camera: Camera3D
var look_yaw: float:
	get:
		return _rig.yaw
var look_pitch: float:
	get:
		return _rig.pitch
## Set from where the player starts, unless something sets it first.
var spawn_position := Vector3.ZERO:
	set(v):
		spawn_position = v
		_spawn_set = true

@onready var _collision: CollisionShape3D = $Collision
@onready var _model: Node3D = $Model
@onready var _rig: Node3D = $CameraRig

var _capsule: CapsuleShape3D
var _gravity := 9.8
var _spawn_set := false
var _skeleton: Skeleton3D
var _head_bone := -1
var _meshes: Array[MeshInstance3D] = []
var _shadow_default: Dictionary = {}
var _camera_inside := false
var _coyote := 0.0
var _on_step := false
var _lift := 0.0  # visual height offset that eases the body over steps


func _ready() -> void:
	# Bump into people (layer 2) as well as the world (layer 1).
	# The player is one of the people (layer 2), like everyone else. On the world
	# layer, a thrown man's ragdoll started inside the player's body and was fired
	# 20-80 m away.
	collision_layer = 2
	collision_mask = 7  # world, people, props
	add_to_group(&"player")
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	_capsule = _collision.shape
	camera = _rig.camera
	_rig.setup(self)
	_load_model()
	_absorb_body_rotation()
	body_yaw = _rig.yaw
	_rig.set_first_person(view == "first", _head_offset())
	_refresh_meshes()
	_capture_spawn.call_deferred()
	if anim and _skeleton:
		var combat: Node = preload("res://combat/player_combat.gd").new()
		add_child(combat)
		combat.setup_player(self)
		add_child(preload("res://player/traversal.gd").new())
	Profile.apply_to_player(self)
	if capture_mouse and _is_live_play():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_view(v: String) -> void:
	if v not in VIEWS or v == view:
		return
	view = v
	if view == "first":
		body_yaw = _rig.yaw
		_model.rotation.y = body_yaw
		_camera_inside = false
	_rig.set_first_person(view == "first", _head_offset())
	_refresh_meshes()
	view_changed.emit(view)


## Yaw 0 looks along -Z and grows turning left; pitch grows looking up. Radians.
func set_look(yaw: float, pitch: float) -> void:
	_rig.set_look(yaw, pitch)


func apply_mouse_motion(relative: Vector2) -> void:
	var c := get_node_or_null("Combat")
	if c and c.fighter.state == "release":
		relative *= c.fighter.Rules.TURN_CAP
	_rig.add_look(-relative.x * mouse_sensitivity, -relative.y * mouse_sensitivity)


## Eases the third-person camera between its travelling and fighting framing.
## Gets on a horse (or off, with horse null, stepping down at `step_to`).
func set_riding(horse: Node, step_to: Vector3 = Vector3.ZERO) -> void:
	riding = horse
	frozen = horse != null
	_collision.disabled = horse != null
	velocity = Vector3.ZERO
	if is_crouching:
		_set_crouching(false)
	if horse == null:
		global_position = step_to
	if anim:
		anim.set_riding(horse != null)


## Called by the horse every physics frame: sit in the saddle, face its way.
func ride_follow(seat: Vector3, yaw: float) -> void:
	var hips := Vector3(0, 0.55, 0)
	if _skeleton:
		var b := _skeleton.find_bone("DEF-hips")
		if b >= 0:
			hips = (_skeleton.global_transform * _skeleton.get_bone_global_pose(b)).origin - global_position
			hips.x = 0.0
			hips.z = 0.0
	global_position = seat - hips
	body_yaw = yaw
	_model.rotation.y = yaw


func set_combat_camera(on: bool) -> void:
	_combat_cam = move_toward(_combat_cam, 1.0 if on else 0.0, get_physics_process_delta_time() * 2.5)
	if view == "first":
		return  # the first-person rig sets its own arm; leave it alone
	var k := smoothstep(0.0, 1.0, _combat_cam)
	_rig.arm.spring_length = lerpf(_rig.distance, 4.9, k)
	_rig.pivot_height = lerpf(1.55, 2.05, k)
	_rig.shoulder_offset = lerpf(0.45, 1.0, k)


func skeleton() -> Skeleton3D:
	return _skeleton


## Turns the body to face where the camera looks (used while fighting).
func face_look() -> void:
	body_yaw = _rig.yaw
	_model.rotation.y = body_yaw


## A shove from a blow.
func push(impulse: Vector3) -> void:
	velocity.x += impulse.x
	velocity.z += impulse.z


func respawn() -> void:
	_capture_spawn()
	global_position = spawn_position
	velocity = Vector3.ZERO
	_on_step = false
	_lift = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or synthetic_look:
			apply_mouse_motion((event as InputEventMouseMotion).screen_relative)
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton:
		if event.pressed and capture_mouse and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey:
		if event.pressed and not event.echo and event.physical_keycode == KEY_CAPSLOCK:
			is_walking = not is_walking


func _physics_process(delta: float) -> void:
	_capture_spawn()
	_absorb_body_rotation()
	if riding:
		_rig.tick(delta, _head_offset(), false, 0.0)
		return
	if global_position.y < fall_limit:
		respawn()
	if Input.is_action_just_pressed(&"toggle_view"):
		set_view("first" if view == "third" else "third")
	# Shield slides, the glider and the thrown shield take over when in use.
	var trav: Node = get_node_or_null("Traversal")
	if trav and trav.step(delta):
		return
	if Input.is_action_just_pressed(&"crouch") and not frozen:
		_set_crouching(not is_crouching)

	var grounded := is_on_floor() or _on_step
	var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if frozen:
		input = Vector2.ZERO
	var wish := Basis(Vector3.UP, _rig.yaw) * Vector3(input.x, 0.0, input.y)
	var moving := wish.length_squared() > 0.0001
	# In first person the body faces the camera, so only a forward run is a sprint.
	is_sprinting = (Input.is_action_pressed(&"sprint") and moving and not is_crouching
		and (view == "third" or input.y < 0.0))

	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var rate := acceleration if moving else deceleration
	if not grounded:
		rate *= air_control
	flat = flat.move_toward(wish * _top_speed(), rate * delta)
	velocity.x = flat.x
	velocity.z = flat.z

	if grounded:
		_coyote = COYOTE_TIME
		if _on_step:
			velocity.y = 0.0
	else:
		_coyote -= delta
		velocity.y -= _gravity * delta
	if Input.is_action_just_pressed(&"jump") and _coyote > 0.0 and not frozen:
		if is_crouching:
			_set_crouching(false)
		else:
			velocity.y = sqrt(2.0 * _gravity * jump_height)
			_coyote = 0.0
			if anim:
				anim.jump()

	var fall_speed := maxf(-velocity.y, 0.0)
	var before := global_position
	var was_grounded := grounded
	_on_step = _step_up(delta)
	if not _on_step:
		move_and_slide()
	_ease_steps(delta, before, was_grounded)
	_turn_body(delta, wish, moving)
	_animate(delta, fall_speed)
	_rig.tick(delta, _head_offset(), is_crouching, _lift)
	_hide_body_when_camera_inside()


func _top_speed() -> float:
	var c := get_node_or_null("Combat")
	var g: float = c.fighter.gait() if c else 1.0
	return _base_speed() * g


func _base_speed() -> float:
	if is_crouching:
		return speed_crouch * speed_scale
	if is_sprinting and speed_scale >= 1.0:
		return speed_sprint
	return (speed_walk if is_walking else speed_jog) * speed_scale


# --- crouching ---

func _set_crouching(on: bool) -> void:
	if on == is_crouching or (not on and not _can_stand()):
		return
	is_crouching = on
	_capsule.height = crouch_height if on else stand_height
	_collision.position.y = _capsule.height * 0.5


func _can_stand() -> bool:
	# A slightly slimmer standing capsule, lifted clear of the floor.
	var probe := CapsuleShape3D.new()
	probe.radius = _capsule.radius - 0.03
	probe.height = stand_height - 0.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, 0.1 + probe.height * 0.5, 0.0))
	q.collision_mask = 5
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# --- steps ---

## Walks up a ledge no taller than `step_height`. A capsule on its own treats
## the riser as a wall. Returns true if it moved the body this tick.
func _step_up(delta: float) -> bool:
	if velocity.y > 0.01 or not (is_on_floor() or _on_step):
		return false
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length_squared() < 0.0000001:
		return false
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, motion, hit):
		return false
	if hit.get_normal().angle_to(Vector3.UP) <= floor_max_angle + 0.01:
		return false  # a slope; move_and_slide walks it
	var lift := Vector3.UP * (step_height + 0.02)
	if test_move(global_transform, lift):
		return false  # no headroom
	var raised := global_transform.translated(lift)
	if test_move(raised, motion):
		return false  # still blocked higher up: a wall
	var landing := KinematicCollision3D.new()
	if not test_move(raised.translated(motion), -lift, landing):
		return false
	var target := raised.origin + motion + landing.get_travel()
	var rise := target.y - global_position.y
	if rise < 0.002 or rise > step_height:
		return false
	if not _is_tread(landing.get_position() + motion.normalized() * 0.1):
		return false
	global_position = target
	return true


## True if there is level, walkable ground just under `point`.
func _is_tread(point: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * step_height, point + Vector3.DOWN * 0.1, 5)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and (hit.normal as Vector3).angle_to(Vector3.UP) <= floor_max_angle


## Steps move the capsule in jolts. The model and camera take the same height
## change spread over a few frames.
func _ease_steps(delta: float, before: Vector3, was_grounded: bool) -> void:
	var dy := global_position.y - before.y
	if _on_step:
		_lift -= dy
	elif was_grounded and is_on_floor():
		var run := Vector2(global_position.x - before.x, global_position.z - before.z).length()
		if dy < -(run * tan(floor_max_angle) + 0.02):
			_lift -= dy  # dropped off a ledge faster than any slope would
	_lift = clampf(_lift, -0.4, 0.4) * exp(-12.0 * delta)
	_model.position.y = _lift


# --- facing, animation, visibility ---

func _turn_body(delta: float, wish: Vector3, moving: bool) -> void:
	if view == "first":
		body_yaw = _rig.yaw
	elif moving:
		body_yaw = rotate_toward(body_yaw, atan2(-wish.x, -wish.z), turn_speed * delta)
	_model.rotation.y = body_yaw


func _animate(delta: float, fall_speed: float) -> void:
	if anim == null:
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	var facing := Basis(Vector3.UP, body_yaw) * Vector3.FORWARD
	if flat.dot(facing) < -0.3 * speed:
		speed = -speed  # backing away in first person: run the stride in reverse
	anim.update(delta, speed, is_on_floor() or _on_step, is_crouching, fall_speed)


func _hide_body_when_camera_inside() -> void:
	# In a tight corner the third-person camera can be pushed into the knight.
	var inside := false
	if view == "third":
		var d: float = _rig.closeness()
		inside = d < (0.65 if _camera_inside else 0.5)
	if inside != _camera_inside:
		_camera_inside = inside
		_refresh_meshes()


func _refresh_meshes() -> void:
	for m in _meshes:
		var hide := _camera_inside or (view == "first" and String(m.name).to_lower() in HIDDEN_IN_FIRST)
		m.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if hide
			else _shadow_default[m])


# --- setup ---

func _load_model() -> void:
	var scene: PackedScene = null
	if ResourceLoader.exists(KNIGHT):
		scene = load(KNIGHT) as PackedScene
	if scene == null:
		scene = load(STANDIN) as PackedScene
	if scene == null:
		push_error("Player: no knight model at %s or %s" % [KNIGHT, STANDIN])
		return
	var knight := scene.instantiate() as Node3D
	knight.name = "Knight"
	_model.add_child(knight)
	# Meshes, skeleton and clips are found by name or type: the real knight and
	# the stand-in nest their nodes differently.
	for n in knight.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		_meshes.append(m)
		_shadow_default[m] = m.cast_shadow
	var skeletons := knight.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		_skeleton = skeletons[0]
		_head_bone = _skeleton.find_bone(HEAD_BONE)
		knight.rotation.y = _yaw_to_face_forward(knight)
		# Surcoat skirt: swings on spring bones and drapes over the legs.
		preload("res://characters/character_cloth.gd").setup(_skeleton)
	var players := knight.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty() and Anim.has_clips(players[0]):
		anim = Anim.new(players[0])
	else:
		push_warning("Player: model has no AnimationPlayer with the locomotion clips")


## glTF models face +Z and Godot's forward is -Z. Rather than assume, read the
## way the toes point in the rest pose and turn the model to face -Z.
func _yaw_to_face_forward(knight: Node3D) -> float:
	var toe := _skeleton.find_bone("DEF-toe.L")
	var foot := _skeleton.find_bone("DEF-foot.L")
	if toe < 0 or foot < 0:
		return PI
	var to_model := knight.global_transform.affine_inverse() * _skeleton.global_transform
	var toes := to_model.basis * (_skeleton.get_bone_global_rest(toe).origin - _skeleton.get_bone_global_rest(foot).origin)
	if Vector2(toes.x, toes.z).length() < 0.01:
		return PI
	return -atan2(-toes.x, -toes.z)


## The head bone's position relative to the body.
func _head_offset() -> Vector3:
	if _skeleton == null or _head_bone < 0:
		return Vector3(0.0, (crouch_height if is_crouching else stand_height) - 0.25, 0.0)
	return (_skeleton.global_transform * _skeleton.get_bone_global_pose(_head_bone)).origin - global_position


func _capture_spawn() -> void:
	if not _spawn_set:
		spawn_position = global_position


## If a level places the player with a rotated transform, treat the rotation as
## the way to look and keep the body node itself upright and unturned.
func _absorb_body_rotation() -> void:
	if global_basis.is_equal_approx(Basis.IDENTITY):
		return
	var yaw := global_rotation.y
	global_basis = Basis.IDENTITY
	_rig.set_look(_rig.yaw + yaw, _rig.pitch)
	body_yaw += yaw


## False for headless runs and for runs scripted through the Debug layer, which
## should not grab the mouse of whoever is using the machine.
func _is_live_play() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var debug := get_node_or_null(^"/root/Debug")
	return debug == null or not ("args" in debug) or (debug.args as Dictionary).size() <= 1
