extends Node3D
## One camera for both views.
## Third person: orbits a point above the body on a spring arm that shortens
## when anything is in the way, set off over the right shoulder.
## First person: sits at the head and follows it with a little smoothing.
## The rig is turned only by look input, never by the body's facing.

@export var distance := 3.2
@export var shoulder_offset := 0.45
@export var pivot_height := 1.55
@export var crouch_pivot_height := 1.0
## Space kept between the arm's start and a wall beside the body.
@export var side_clearance := 0.3
## Eye position relative to the head bone: up, and forward along the look yaw.
@export var eye_up := 0.08
## Measured: 0.1 put the eye 0.24 m ahead of the shoulders, beyond the sword arm's
## reach (0.55 m), so first-person hands locked out right in front of the lens.
@export var eye_forward := 0.0
## Space kept between the first-person camera and a wall in front of the head.
@export var eye_clearance := 0.15
## How quickly the first-person camera catches up with the head bone, per second.
## Lower is steadier (less head-bob), higher is tighter. At 3.5 the jog's 16 cm
## head-bob reaches the camera as about 5 cm.
@export var head_follow_rate := 3.5
@export_range(0.0, 89.0, 0.1, "radians_as_degrees") var pitch_up_third := deg_to_rad(60.0)
@export_range(0.0, 89.0, 0.1, "radians_as_degrees") var pitch_down_third := deg_to_rad(75.0)
@export_range(0.0, 89.0, 0.1, "radians_as_degrees") var pitch_limit_first := deg_to_rad(85.0)

var yaw := 0.0
var pitch := 0.0
var first_person := false

@onready var pivot: Node3D = $Pivot
@onready var arm: SpringArm3D = $Pivot/Arm
@onready var camera: Camera3D = $Pivot/Arm/Camera

var _body: CharacterBody3D
var _head := Vector3.ZERO
var _shoulder := 0.0
var _height := 0.0


func setup(body: CharacterBody3D) -> void:
	_body = body
	arm.add_excluded_object(body.get_rid())
	# Walls and ground only: people (layer 2) never shove the camera into the knight's back.
	arm.collision_mask = 1
	_shoulder = shoulder_offset
	_height = pivot_height
	arm.spring_length = distance
	arm.position = Vector3(_shoulder, 0.0, 0.0)
	pivot.position = Vector3(0.0, _height, 0.0)


## Yaw 0 looks along -Z and grows turning left; pitch grows looking up. Radians.
func set_look(new_yaw: float, new_pitch: float) -> void:
	yaw = wrapf(new_yaw, -PI, PI)
	if first_person:
		pitch = clampf(new_pitch, -pitch_limit_first, pitch_limit_first)
	else:
		pitch = clampf(new_pitch, -pitch_down_third, pitch_up_third)
	pivot.rotation = Vector3(pitch, yaw, 0.0)


func add_look(d_yaw: float, d_pitch: float) -> void:
	set_look(yaw + d_yaw, pitch + d_pitch)


func forward() -> Vector3:
	return -pivot.global_transform.basis.z


## `head` is the head bone's position relative to the body.
func set_first_person(on: bool, head: Vector3) -> void:
	first_person = on
	_head = head
	set_look(yaw, pitch)
	if on:
		arm.spring_length = 0.0
		arm.position = Vector3.ZERO
		camera.position = Vector3.ZERO
		pivot.position = _eye(head)
	else:
		_shoulder = _free_shoulder()
		arm.spring_length = distance
		arm.position = Vector3(_shoulder, 0.0, 0.0)
		pivot.position = Vector3(0.0, _height, 0.0)


## Call once per physics tick after the body has moved. `lift` is the body's
## visual height offset while it smooths over a step.
func tick(delta: float, head: Vector3, crouching: bool, lift: float) -> void:
	_height = lerpf(_height, crouch_pivot_height if crouching else pivot_height, 1.0 - exp(-8.0 * delta))
	if first_person:
		_head = _head.lerp(head, 1.0 - exp(-head_follow_rate * delta))
		pivot.position = _eye(_head)
		return
	pivot.position = Vector3(0.0, _height + lift, 0.0)
	# Pull the shoulder offset in at once, let it back out gently.
	var free := _free_shoulder()
	_shoulder = minf(free, lerpf(_shoulder, free, 1.0 - exp(-6.0 * delta)))
	arm.position = Vector3(_shoulder, 0.0, 0.0)


## Horizontal distance from the camera to the body's axis.
func closeness() -> float:
	var d := camera.global_position - _body.global_position
	return Vector2(d.x, d.z).length()


func _eye(head: Vector3) -> Vector3:
	var eye := head + Vector3(0.0, eye_up, 0.0) + Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, -eye_forward)
	# The head leans out ahead of the capsule when running or crouching; do not
	# let the camera follow it into a wall.
	var out := Vector3(eye.x, 0.0, eye.z)
	var reach := out.length()
	if reach < 0.01:
		return eye
	var from := _body.global_position + Vector3(0.0, eye.y, 0.0)
	var dir := out / reach
	var hit := _ray(from, from + dir * (reach + eye_clearance))
	if hit.is_empty():
		return eye
	var allowed := maxf(from.distance_to(hit.position) - eye_clearance, 0.0)
	return Vector3(dir.x * allowed, eye.y, dir.z * allowed)


func _free_shoulder() -> float:
	var from := pivot.global_position
	var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT
	var hit := _ray(from, from + right * (shoulder_offset + side_clearance))
	if hit.is_empty():
		return shoulder_offset
	return maxf(from.distance_to(hit.position) - side_clearance, 0.0)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, arm.collision_mask)
	q.exclude = [_body.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)
