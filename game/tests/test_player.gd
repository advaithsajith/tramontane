extends RefCounted
## Player controller: movement, both views, camera, crouch, respawn, animation.
## Each case builds its own floor (and wall, step or ceiling) from StaticBody3D boxes.

const SCENE := "res://player/player.tscn"
const ANIM := "res://characters/character_anim.gd"
const ACTIONS: Array[StringName] = [&"move_forward", &"move_back", &"move_left", &"move_right",
	&"sprint", &"crouch", &"jump", &"toggle_view"]

var t: SceneTree
var world: Node3D
var player: CharacterBody3D


func run(tree) -> void:
	t = tree
	t.check(ResourceLoader.exists(SCENE), "player scene exists")
	t.check(ResourceLoader.exists(ANIM), "character_anim.gd exists")
	if not ResourceLoader.exists(SCENE) or not ResourceLoader.exists(ANIM):
		return
	for case in [_interface, _jog_distance, _sprint_distance, _views, _state_survives_view_switch,
			_respawn, _camera_against_wall, _look, _crouch, _animation, _steps, _gait_maths]:
		await _begin()
		await case.call()
		await _end()


# --- scaffolding ---

func _begin() -> void:
	world = Node3D.new()
	t.root.add_child(world)
	_box(Vector3(80, 1, 80), Vector3(0, -0.5, 0))
	player = load(SCENE).instantiate()
	player.position = Vector3(0, 0.02, 0)
	world.add_child(player)
	await _frames(20)


func _end() -> void:
	for a in ACTIONS:
		Input.action_release(a)
	world.queue_free()
	await _frames(2)


func _box(size: Vector3, center: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = center
	world.add_child(body)
	return body


func _frames(n: int) -> void:
	for i in n:
		await t.physics_frame


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)
	await _frames(2)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _look_dir(yaw: float, pitch: float) -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


func _cam_forward() -> Vector3:
	return -player.camera.global_transform.basis.z


# --- cases ---

func _interface() -> void:
	t.check(player is CharacterBody3D, "Player is a CharacterBody3D")
	t.check(player.is_in_group("player"), "Player is in group 'player'")
	t.check(player in t.get_nodes_in_group("player"), "Debug can find the player by group")
	t.check(player.view == "third", "starts in third person")
	t.near(player.speed_walk, 1.6, 0.001, "speed_walk")
	t.near(player.speed_jog, 3.6, 0.001, "speed_jog")
	t.near(player.speed_sprint, 5.6, 0.001, "speed_sprint")
	t.near(player.speed_crouch, 1.2, 0.001, "speed_crouch")
	t.check(player.spawn_position.distance_to(Vector3(0, 0.02, 0)) < 0.01, "spawn_position is where it started")
	t.check(player.is_on_floor(), "stands on the floor")
	t.check(player.camera is Camera3D, "exposes its camera")
	t.check(player.mouse_sensitivity > 0.0, "mouse sensitivity is a positive export")
	var yaw0: float = player.look_yaw
	player.apply_mouse_motion(Vector2(100, 0))
	t.near(player.look_yaw, yaw0 - 100.0 * player.mouse_sensitivity, 0.0001, "mouse right turns the view right")
	player.apply_mouse_motion(Vector2(0, -100000))
	t.check(player.look_pitch > 0.5 and player.look_pitch < PI / 2.0, "pitch is clamped short of straight up")
	player.apply_mouse_motion(Vector2(0, 100000))
	t.check(player.look_pitch < -0.5 and player.look_pitch > -PI / 2.0, "pitch is clamped short of straight down")


func _jog_distance() -> void:
	var from := player.global_position
	Input.action_press(&"move_forward")
	await _frames(120)
	var moved := _flat(player.global_position - from)
	t.check(moved.length() >= 6.5 and moved.length() <= 7.5, "2 s of move_forward jogs 6.5-7.5 m (got %.2f)" % moved.length())
	t.check(moved.normalized().dot(Vector3.FORWARD) > 0.99, "forward is the camera's forward")
	t.near(_flat(player.velocity).length(), 3.6, 0.05, "settles at jog speed")
	Input.action_release(&"move_forward")
	await _frames(40)
	t.check(_flat(player.velocity).length() < 0.05, "comes to rest when the key is released")


func _sprint_distance() -> void:
	var from := player.global_position
	Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	await _frames(120)
	var d := _flat(player.global_position - from).length()
	t.check(d >= 10.0 and d <= 11.5, "2 s of sprinting covers 10-11.5 m (got %.2f)" % d)
	t.check(player.is_sprinting, "is_sprinting while sprint is held and moving")


func _views() -> void:
	var helm: MeshInstance3D = player.find_child("helm", true, false)
	var coif: MeshInstance3D = player.find_child("coif", true, false)
	var body: MeshInstance3D = player.find_child("body", true, false)
	t.check(helm != null and coif != null and body != null, "model has helm, coif and body meshes")
	if helm == null or coif == null or body == null:
		return
	var seen: Array[String] = []
	player.view_changed.connect(func(v: String) -> void: seen.append(v))
	var on := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var only := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	t.check(helm.cast_shadow == on, "helm is drawn in third person")

	player.set_view("first")
	t.check(player.view == "first", "set_view('first') switches")
	t.check(seen == ["first"], "view_changed('first') emitted once")
	t.check(helm.cast_shadow == only, "helm is shadows-only in first person")
	t.check(coif.cast_shadow == only, "coif is shadows-only in first person")
	t.check(body.cast_shadow == on and body.visible, "body stays drawn in first person")
	t.check(helm.visible, "helm stays visible so it still casts a shadow")
	await _frames(30)
	var head := player.global_position + Vector3(0, 1.6, 0)
	t.check(player.camera.global_position.distance_to(head) < 0.35, "first-person camera sits at the head (%.2f m off)"
		% player.camera.global_position.distance_to(head))
	t.check(player.camera.near <= 0.06, "near clip is small enough to see the knight's own body")

	player.set_view("sideways")
	t.check(player.view == "first" and seen.size() == 1, "an invalid view name is ignored")
	player.set_view("first")
	t.check(seen.size() == 1, "setting the same view again does not re-emit")

	player.set_view("third")
	t.check(player.view == "third" and seen == ["first", "third"], "set_view('third') switches back and emits")
	t.check(helm.cast_shadow == on and coif.cast_shadow == on, "helm and coif are drawn again in third person")
	await _frames(30)
	var back := _flat(player.camera.global_position - player.global_position)
	t.near(back.length(), sqrt(3.2 * 3.2 + 0.45 * 0.45), 0.15, "third-person camera sits 3.2 m back with a shoulder offset")
	t.check(back.x > 0.2, "the offset is over the right shoulder")

	await _tap(&"toggle_view")
	t.check(player.view == "first", "toggle_view action switches to first person")
	await _tap(&"toggle_view")
	t.check(player.view == "third", "toggle_view action switches back")


func _state_survives_view_switch() -> void:
	await _tap(&"crouch")
	t.check(player.is_crouching, "crouch action toggles crouching on")
	player.set_view("first")
	t.check(player.is_crouching, "switching to first person keeps crouching")
	await _tap(&"toggle_view")
	t.check(player.view == "third" and player.is_crouching, "toggling back keeps crouching")
	await _tap(&"crouch")
	t.check(not player.is_crouching, "crouch action toggles crouching off")

	Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	await _frames(40)
	var dir := _flat(player.velocity).normalized()
	player.set_view("first")
	await _frames(20)
	t.check(player.is_sprinting, "switching view keeps sprinting")
	t.near(_flat(player.velocity).length(), 5.6, 0.05, "sprint speed carries through the switch")
	t.check(_flat(player.velocity).normalized().dot(dir) > 0.999, "direction of travel carries through the switch")

	Input.action_press(&"jump")
	await _frames(2)
	Input.action_release(&"jump")
	await _frames(6)
	t.check(not player.is_on_floor() and player.velocity.y > 0.5, "jump leaves the floor")
	var v: Vector3 = player.velocity
	player.set_view("third")
	t.check(player.velocity == v, "switching view mid-jump leaves velocity untouched")
	await _frames(1)
	t.check(not player.is_on_floor(), "still airborne after the switch")
	t.check(player.velocity.y < v.y and player.velocity.y > v.y - 0.5, "only gravity changed the vertical speed")
	t.near(_flat(player.velocity).length(), _flat(v).length(), 0.1, "horizontal speed in the air is unchanged")
	await _frames(90)
	t.check(player.is_on_floor(), "lands again")


func _respawn() -> void:
	var spawn: Vector3 = player.spawn_position
	Input.action_press(&"move_forward")
	await _frames(60)
	Input.action_release(&"move_forward")
	player.global_position = Vector3(30, -25, 12)
	player.velocity = Vector3(1, -30, 2)
	await _frames(60)
	t.check(player.global_position.distance_to(spawn) < 0.3, "below y = -20 the player is back at spawn within a second (%.2f m away)"
		% player.global_position.distance_to(spawn))
	t.check(player.velocity.length() < 0.2, "respawn zeroes velocity")
	player.global_position = Vector3(5, 0.02, 5)
	player.velocity = Vector3(3, 0, 0)
	player.respawn()
	t.check(player.global_position == spawn and player.velocity == Vector3.ZERO, "respawn() is callable directly")


func _camera_against_wall() -> void:
	var chest := player.global_position + Vector3(0, 1.3, 0)
	await _frames(20)
	t.check(player.camera.global_position.distance_to(chest) > 3.0, "in the open the camera is about 3.2 m back")
	# The player looks along -Z, so the camera hangs behind at +Z. Wall face 0.5 m
	# behind the player's back (capsule radius 0.35).
	var wall_z := 0.35 + 0.5
	_box(Vector3(12, 8, 1), Vector3(0, 4, wall_z + 0.5))
	player.set_look(0.0, deg_to_rad(-10.0))
	await _frames(30)
	var cam: Vector3 = player.camera.global_position
	t.check(cam.distance_to(chest) < 1.0, "against a wall the camera pulls in under 1.0 m (got %.2f)" % cam.distance_to(chest))
	t.check(cam.z < wall_z - player.camera.near, "the camera and its near plane stay on the player's side of the wall")
	var q := PhysicsRayQueryParameters3D.create(cam, chest)
	q.exclude = [player.get_rid()]
	t.check(player.get_world_3d().direct_space_state.intersect_ray(q).is_empty(), "nothing lies between camera and chest")
	t.check(_cam_forward().dot(_look_dir(0.0, deg_to_rad(-10.0))) > 0.999, "the look direction is unchanged by the pull-in")
	# A wall on the right as well: the shoulder offset must not push the camera through it.
	_box(Vector3(1, 8, 12), Vector3(0.35 + 0.2 + 0.5, 4, 0))
	await _frames(30)
	cam = player.camera.global_position
	t.check(cam.x < 0.55 - player.camera.near and cam.z < wall_z - player.camera.near, "in a corner the camera stays inside the room")


func _look() -> void:
	for v in ["third", "first"]:
		player.set_view(v)
		player.set_look(0.7, -0.3)
		await _frames(3)
		t.check(_cam_forward().dot(_look_dir(0.7, -0.3)) > 0.9999, "set_look sets the camera's forward in %s person" % v)
		t.near(player.look_yaw, 0.7, 0.0001, "look_yaw reads back in %s person" % v)
		t.near(player.look_pitch, -0.3, 0.0001, "look_pitch reads back in %s person" % v)
	player.set_look(-2.0, 0.4)
	var before := _cam_forward()
	player.set_view("third")
	await _frames(3)
	t.check(_cam_forward().dot(before) > 0.9999, "switching view keeps the look direction")
	Input.action_press(&"move_forward")
	await _frames(60)
	t.check(_flat(player.velocity).normalized().dot(_flat(_look_dir(-2.0, 0.0)).normalized()) > 0.999,
		"move_forward follows the look yaw")
	Input.action_release(&"move_forward")
	# A level may place the player with a turned transform (a spawn marker's).
	player.set_look(0.0, 0.0)
	player.global_rotation = Vector3(0.0, 1.0, 0.0)
	await _frames(3)
	t.near(player.look_yaw, 1.0, 0.001, "a turned body becomes the look direction")
	t.check(player.global_basis.is_equal_approx(Basis.IDENTITY), "and the body node itself stays unturned")
	t.check(_cam_forward().dot(_look_dir(1.0, 0.0)) > 0.9999, "so camera and movement still agree")


func _crouch() -> void:
	var shape: CapsuleShape3D = (player.find_child("Collision", true, false) as CollisionShape3D).shape
	var standing := shape.height
	t.check(standing > 1.7, "standing capsule is knight-sized")
	await _tap(&"crouch")
	t.check(player.is_crouching, "crouching")
	t.check(shape.height < 1.2, "crouched capsule fits under 1.2 m (%.2f)" % shape.height)
	Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	await _frames(60)
	var from := player.global_position
	await _frames(60)
	t.near(_flat(player.global_position - from).length(), 1.2, 0.08, "crouched speed is about 1.2 m/s, sprint key or not")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(30)

	# A slab whose underside is 1.2 m above the floor.
	_box(Vector3(4, 0.5, 4), Vector3(20, 1.45, 20))
	player.global_position = Vector3(20, 0.02, 20)
	player.velocity = Vector3.ZERO
	await _frames(10)
	t.check(player.is_on_floor() and player.global_position.y < 0.1, "crouched player fits under the slab")
	await _tap(&"crouch")
	t.check(player.is_crouching, "cannot stand up under a 1.2 m ceiling")
	Input.action_press(&"jump")
	await _frames(3)
	Input.action_release(&"jump")
	t.check(player.is_crouching and player.velocity.y <= 0.0, "jump does not stand up or lift under the ceiling")
	player.global_position = Vector3(30, 0.02, 20)
	await _frames(10)
	await _tap(&"crouch")
	t.check(not player.is_crouching, "stands up once clear of the ceiling")
	t.near(shape.height, standing, 0.001, "capsule returns to standing height")


func _animation() -> void:
	t.check(player.anim != null, "player has an animation driver")
	if player.anim == null:
		return
	await _frames(20)
	t.check(player.anim.dominant() == &"idle", "at rest the animation is idle (got %s)" % player.anim.dominant())
	var skel: Skeleton3D = player.find_children("*", "Skeleton3D", true, false)[0]
	var foot := skel.find_bone("DEF-foot.L")
	t.check(foot >= 0, "skeleton has the library's bone names")
	var rest_spread := await _foot_travel(skel, foot, 30)
	t.check(rest_spread < 0.05, "feet stay planted at rest (moved %.2f m)" % rest_spread)

	Input.action_press(&"move_forward")
	await _frames(60)
	t.check(player.anim.dominant() == &"jog", "after a second of jogging the blend is dominated by jog (got %s)" % player.anim.dominant())
	var w: Dictionary = player.anim.weights()
	t.check(w.get(&"jog", 0.0) > 0.5 and w.get(&"idle", 1.0) < 0.01, "jog carries most of the blend and idle none")
	var jog_spread := await _foot_travel(skel, foot, 60)
	t.check(jog_spread > 0.5, "the skeleton is really striding (foot sweeps %.2f m)" % jog_spread)
	var slide := await _planted_slide(skel, 120)
	t.check(slide < 0.6, "a planted foot barely slides over the ground at a jog (%.2f m/s of 3.6)" % slide)
	var model: Node3D = player.find_child("Model", true, false)
	var toe := skel.find_bone("DEF-toe.L")
	var toes: Vector3 = (skel.global_transform * skel.get_bone_global_rest(toe)).origin
	var heel: Vector3 = (skel.global_transform * skel.get_bone_global_rest(foot)).origin
	t.check(model != null and _flat(toes - heel).normalized().dot(_flat(player.velocity).normalized()) > 0.9,
		"the body faces the way it is moving")

	Input.action_press(&"sprint")
	await _frames(60)
	var ws: Dictionary = player.anim.weights()
	t.check(ws.get(&"jog", 0.0) + ws.get(&"sprint", 0.0) > 0.9, "sprinting blends in the faster clips")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(40)
	await _tap(&"crouch")
	await _frames(30)
	t.check(player.anim.dominant() == &"crouch_idle", "crouched at rest plays crouch_idle (got %s)" % player.anim.dominant())
	Input.action_press(&"move_forward")
	await _frames(40)
	t.check(player.anim.dominant() == &"crouch_walk", "crouched and moving plays crouch_walk (got %s)" % player.anim.dominant())
	Input.action_release(&"move_forward")
	await _tap(&"crouch")
	await _frames(20)
	Input.action_press(&"jump")
	await _frames(2)
	Input.action_release(&"jump")
	await _frames(4)
	t.check(player.anim.dominant() == &"jump_start", "jumping plays jump_start (got %s)" % player.anim.dominant())
	await _frames(100)
	t.check(player.is_on_floor() and player.anim.dominant() == &"idle", "back to idle after landing (got %s)" % player.anim.dominant())

	var anim_script = load(ANIM)
	var ap: AnimationPlayer = player.find_children("*", "AnimationPlayer", true, false)[0]
	for clip in [&"jump_start", &"land"]:
		ap.get_animation(clip).loop_mode = Animation.LOOP_NONE
	for clip in [&"idle", &"walk", &"jog", &"sprint", &"crouch_idle", &"crouch_walk", &"fall"]:
		ap.get_animation(clip).loop_mode = Animation.LOOP_NONE
	anim_script.setup_loops(ap)
	var looped := true
	for clip in [&"idle", &"walk", &"jog", &"sprint", &"crouch_idle", &"crouch_walk", &"fall"]:
		looped = looped and ap.get_animation(clip).loop_mode == Animation.LOOP_LINEAR
	t.check(looped, "setup_loops sets linear looping on the seven cyclic clips")
	t.check(ap.get_animation(&"jump_start").loop_mode == Animation.LOOP_NONE
		and ap.get_animation(&"land").loop_mode == Animation.LOOP_NONE, "setup_loops leaves jump_start and land one-shot")


## Mean horizontal speed over the ground, in m/s, of the ball of the left foot
## while it is within 2.5 cm of its lowest point. 0 would be a perfectly planted foot.
func _planted_slide(skel: Skeleton3D, n: int) -> float:
	var toe := skel.find_bone("DEF-toe.L")
	var samples: Array[Vector2] = []
	var prev: Vector3 = (skel.global_transform * skel.get_bone_global_pose(toe)).origin
	var lowest := INF
	for i in n:
		await t.physics_frame
		var p: Vector3 = (skel.global_transform * skel.get_bone_global_pose(toe)).origin
		var height := p.y - player.global_position.y
		samples.append(Vector2(height, _flat(p - prev).length() * 60.0))
		lowest = minf(lowest, height)
		prev = p
	var total := 0.0
	var count := 0
	for s in samples:
		if s.x - lowest < 0.025:
			total += s.y
			count += 1
	return total / maxf(count, 1.0)


## How far the left foot bone ranges along the direction of travel over n frames, in metres.
func _foot_travel(skel: Skeleton3D, bone: int, n: int) -> float:
	var lo := INF
	var hi := -INF
	for i in n:
		await t.physics_frame
		var p: Vector3 = (skel.global_transform * skel.get_bone_global_pose(bone)).origin - player.global_position
		var along := p.dot(Vector3.FORWARD)
		lo = minf(lo, along)
		hi = maxf(hi, along)
	return hi - lo


func _steps() -> void:
	# Two 0.25 m steps with risers at z = -3 and z = -4, a landing to z = -7,
	# then a 0.5 m drop back to the floor.
	_box(Vector3(6, 0.25, 4), Vector3(0, 0.125, -5))
	_box(Vector3(6, 0.25, 3), Vector3(0, 0.375, -5.5))
	Input.action_press(&"move_forward")
	var top_speed := 0.0
	for i in 95:
		await t.physics_frame
		top_speed = maxf(top_speed, absf(player.velocity.y))
	t.check(player.global_position.z < -4.5 and player.global_position.z > -6.5,
		"walks on past both risers (z = %.2f)" % player.global_position.z)
	t.near(player.global_position.y, 0.5, 0.03, "climbs two 0.25 m steps")
	t.check(player.is_on_floor(), "is on the floor on top of the steps")
	t.check(top_speed < 0.5, "is not thrown into the air by the steps (peak vertical speed %.2f)" % top_speed)
	t.near(_flat(player.velocity).length(), 3.6, 0.1, "keeps its pace over the steps")
	await _frames(120)
	t.check(player.global_position.z < -7.5, "carries on off the far side (z = %.2f)" % player.global_position.z)
	t.near(player.global_position.y, 0.0, 0.03, "comes back down to the floor")
	Input.action_release(&"move_forward")

	_box(Vector3(6, 0.7, 2), Vector3(20, 0.35, -4))
	player.global_position = Vector3(20, 0.02, 0)
	player.velocity = Vector3.ZERO
	await _frames(5)
	Input.action_press(&"move_forward")
	await _frames(120)
	t.check(player.global_position.y < 0.05 and player.global_position.z > -3.0 - 0.36,
		"a 0.7 m block is a wall, not a step (y = %.2f, z = %.2f)" % [player.global_position.y, player.global_position.z])

	# A 30 degree ramp is walked up; a 60 degree one is not.
	var ramp := _box(Vector3(4, 0.2, 8), Vector3(-20, 0, -4))
	ramp.rotation.x = deg_to_rad(30.0)
	ramp.position = Vector3(-20, 4.0 * sin(deg_to_rad(30.0)) - 0.1, -3.0 - 4.0 * cos(deg_to_rad(30.0)))
	player.global_position = Vector3(-20, 0.02, 0)
	player.velocity = Vector3.ZERO
	await _frames(5)
	await _frames(120)
	t.check(player.global_position.y > 1.0, "walks up a 30 degree slope (y = %.2f)" % player.global_position.y)
	Input.action_release(&"move_forward")
	var steep := _box(Vector3(4, 0.2, 8), Vector3.ZERO)
	steep.rotation.x = deg_to_rad(60.0)
	steep.position = Vector3(-40, 4.0 * sin(deg_to_rad(60.0)) - 0.1, -3.0 - 4.0 * cos(deg_to_rad(60.0)))
	player.global_position = Vector3(-40, 0.02, 0)
	player.velocity = Vector3.ZERO
	await _frames(5)
	Input.action_press(&"move_forward")
	await _frames(150)
	t.check(player.global_position.y < 0.5, "does not walk up a 60 degree slope (y = %.2f)" % player.global_position.y)


func _gait_maths() -> void:
	var anim_script = load(ANIM)
	var speeds: Dictionary = anim_script.NATURAL_SPEED
	t.check(speeds.has(&"walk") and speeds.has(&"jog") and speeds.has(&"sprint") and speeds.has(&"crouch_walk"),
		"natural speeds are recorded for the four moving clips")
	var lengths := {&"walk": 4.0 / 3.0, &"jog": 14.0 / 15.0, &"sprint": 2.0 / 3.0}
	for v in [1.6, 3.6, 5.6]:
		var b: Dictionary = anim_script.gait_blend(v, lengths)
		var stride := 0.0
		var total := 0.0
		for clip in [&"walk", &"jog", &"sprint"]:
			stride += float(b.weights[clip]) * float(speeds[clip]) * float(lengths[clip])
			total += float(b.weights[clip])
		t.near(total, 1.0, 0.001, "gait weights sum to 1 at %.1f m/s" % v)
		t.near(stride / float(b.cycle), v, 0.02, "blended stride over blended cycle equals ground speed at %.1f m/s" % v)
	var slow: Dictionary = anim_script.gait_blend(0.0, lengths)
	t.near(slow.move, 0.0, 0.001, "no stride at rest")
