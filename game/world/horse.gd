extends CharacterBody3D
## A riding horse. Grazes where it stands until mounted (E); then W and S ask
## for more or less pace (walk, trot, canter), Shift gallops, A and D steer,
## and E gets down again.

const MODEL := "res://assets/characters/horse_real.glb"
const STANDIN := "res://assets/characters/horse.glb"
## The real horse comes as one long take at 24 fps; these are its clean loops.
const TAKE := "Take 001"
const TAKE_FPS := 24.0
const SLICES := {"idle": [36, 220], "walk": [720, 752], "trot": [856, 892], "run": [808, 824],
	"walk_slow": [720, 752], "rear": [1028, 1090], "death": [930, 990]}
## Gaits: [speed m/s, clip, clip's natural speed at playback rate 1].
const GAITS := [[0.0, "idle", 1.0], [1.7, "walk", 2.2], [4.0, "trot", 4.2], [7.5, "run", 9.0]]
const GALLOP := 11.5
const TURN := 1.9        ## radians a second at a walk; less at speed
const ACCEL := 5.5
const SADDLE := Vector3(0.0, 1.42, -0.12)  ## seat height and position on the back

var rider: CharacterBody3D = null
## 0 stand, 1 slow walk, 2 walk, 3 canter.
var gait := 0
var speed := 0.0
var galloping := false
## Off when something other than the keyboard rides (tests, cut-scenes).
var auto_input := true

var _ap: AnimationPlayer
var _model: Node3D
var _gravity := 9.8
var _clip := ""
var _mounted_for := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 7
	add_to_group(&"interactable")
	add_to_group(&"horses")
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(42.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 1.4, 2.4)
	shape.shape = box
	shape.position = Vector3(0, 1.0, 0)
	add_child(shape)
	_model = Node3D.new()
	_model.name = "Model"
	add_child(_model)
	var path := MODEL if ResourceLoader.exists(MODEL) else STANDIN
	if ResourceLoader.exists(path):
		var h: Node3D = (load(path) as PackedScene).instantiate()
		h.rotation.y = PI  # the model faces +Z; bodies here face -Z
		_model.add_child(h)
		var players := h.find_children("*", "AnimationPlayer", true, false)
		if not players.is_empty():
			_ap = players[0]
			_slice_take(_ap)
			for c in ["idle", "walk", "walk_slow", "trot", "run"]:
				if _ap.has_animation(c):
					_ap.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	_play("idle", 1.0)


## Cuts the one long take into named clips, keeping each track's keys in range.
static func _slice_take(ap: AnimationPlayer) -> void:
	if not ap.has_animation(TAKE):
		return
	var src := ap.get_animation(TAKE)
	var lib := ap.get_animation_library(&"")
	for clip in SLICES:
		if lib.has_animation(clip):
			continue
		var t0: float = SLICES[clip][0] / TAKE_FPS
		var t1: float = SLICES[clip][1] / TAKE_FPS
		var a := Animation.new()
		a.length = t1 - t0
		for i in src.get_track_count():
			var ti := a.add_track(src.track_get_type(i))
			a.track_set_path(ti, src.track_get_path(i))
			a.track_set_interpolation_type(ti, src.track_get_interpolation_type(i))
			for k in src.track_get_key_count(i):
				var kt := src.track_get_key_time(i, k)
				if kt >= t0 - 0.001 and kt <= t1 + 0.001:
					a.track_insert_key(ti, kt - t0, src.track_get_key_value(i, k))
		lib.add_animation(clip, a)


func forward() -> Vector3:
	return -global_transform.basis.z


# --- the player's E ---

func interact_kind(p: Node3D) -> String:
	if rider != null:
		return ""
	return "mount" if global_position.distance_to(p.global_position) < 2.6 else ""


func interact_label(_kind: String) -> String:
	return "E   Mount the horse"


func mount(p: CharacterBody3D) -> void:
	if rider != null:
		return
	rider = p
	_mounted_for = 0.0
	gait = 0
	speed = 0.0
	p.set_riding(self)


func dismount() -> void:
	if rider == null:
		return
	var p := rider
	rider = null
	gait = 0
	galloping = false
	p.set_riding(null, _step_down_spot())


## Riding controls, also used by tests: throttle -1/0/+1 changes gait once,
## steer -1..1, gallop held.
func ride_input(throttle: int, steer: float, gallop: bool, delta: float) -> void:
	if throttle != 0:
		gait = clampi(gait + throttle, 0, GAITS.size() - 1)
	galloping = gallop and gait >= 2
	var target: float = GALLOP if galloping else float(GAITS[gait][0])
	speed = move_toward(speed, target, ACCEL * delta * (2.0 if target < speed else 1.0))
	var turn := TURN * lerpf(1.0, 0.45, clampf(speed / GALLOP, 0.0, 1.0))
	rotation.y -= steer * turn * delta * (1.0 if speed > 0.2 else 0.6)


func _physics_process(delta: float) -> void:
	if rider:
		_mounted_for += delta
		if auto_input:
			# Hold W to ride on (walk, then trot, then canter), Shift to gallop; let go and she slows.
			var held := Input.is_action_pressed(&"move_forward")
			var back := Input.is_action_pressed(&"move_back")
			var want := 0
			if held:
				want = 3 if speed > 3.5 else (2 if speed > 1.2 else 1)
			var throttle := signi(want - gait) if not back else -1
			var steer := Input.get_axis(&"move_left", &"move_right")
			ride_input(throttle, steer, Input.is_action_pressed(&"sprint") and held, delta)
			# The E that mounted is still "just pressed" this frame: ignore it for a moment.
			if Input.is_action_just_pressed(&"interact") and _mounted_for > 0.4:
				dismount()
	else:
		speed = move_toward(speed, 0.0, ACCEL * delta * 2.0)
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = -0.5
	var f := forward() * speed
	velocity.x = f.x
	velocity.z = f.z
	move_and_slide()
	# Lean the body with the ground under it.
	if is_on_floor():
		var n := get_floor_normal()
		var pitch := asin(clampf(-n.dot(forward()), -0.5, 0.5))
		_model.rotation.x = lerp_angle(_model.rotation.x, pitch, minf(1.0, delta * 6.0))
	_animate()
	if rider:
		rider.ride_follow(global_transform * SADDLE, rotation.y)


func _animate() -> void:
	if speed < 0.15:
		_play("idle", 1.0)
		return
	var best := 1
	for i in range(1, GAITS.size()):
		if speed >= float(GAITS[i][0]) * 0.7:
			best = i
	var g: Array = GAITS[best]
	_play(g[1], clampf(speed / float(g[2]), 0.6, 1.8))


func _play(clip: String, rate: float) -> void:
	if _ap == null or not _ap.has_animation(clip):
		return
	if clip != _clip:
		_ap.play(clip, 0.25)
		_clip = clip
	_ap.speed_scale = rate


## Where the rider steps down: the left side, else the right, else behind, at
## the height of the ground there (a plain offset buried the knight on slopes).
func _step_down_spot() -> Vector3:
	var space := get_world_3d().direct_space_state
	var b := global_transform.basis
	for off in [b.x * -1.3, b.x * 1.3, b.z * 2.2, b.x * -2.0]:
		var at: Vector3 = global_position + off
		var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 4.0, at + Vector3.DOWN * 8.0, 1)
		var hit := space.intersect_ray(down)
		if hit.is_empty():
			continue
		var feet: Vector3 = hit.position + Vector3(0, 0.08, 0)
		# Room to stand: nothing solid between the knees and above the head.
		var body_q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.4, feet + Vector3.UP * 1.8, 1)
		if space.intersect_ray(body_q).is_empty():
			return feet
	return global_position + Vector3(0, 1.5, 0)

