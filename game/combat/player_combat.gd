extends "res://combat/combatant.gd"
## The player's fighting: left mouse swings, right mouse guards. The direction
## of a swing or a guard is the way the mouse was moving just before.

const Rules := preload("res://combat/combat_rules.gd")

## Mouse movement older than this no longer counts toward the direction.
const MOTION_MEMORY := 0.18
## Movement speed while swinging or guarding.
const BUSY_SPEED := 0.55

var _player: CharacterBody3D
var _motion := Vector2.ZERO
var _motion_age := 1.0
var _last_direction := "right"
## The enemy the camera is locked to, or null.
var lock_target: Node = null
var _shake := 0.0
## The weapon put away when fighting with bare hands (H), drawn again with H.
var sheathed := ""
## Camera kick on contact: a small rotation that snaps in and settles.
var _view_kick := Vector2.ZERO
var _view_kick_applied := Vector2.ZERO
const KICK_LAND := 0.022     ## radians, when your blow lands (x yaw, y pitch)
const KICK_TAKEN := 0.045    ## when you are hit
## The way the next blow (or guard) will go, from the mouse; the HUD shows it.
var aim_direction := "right"
## The blow coming at you right now ("" if none), whether it is a red glint,
## where the last hit came from (world direction), and the last flourish.
var threat_direction := ""
var threat_unblockable := false
var last_hit_from := Vector3.ZERO
var last_hit_time := -10.0
var flourish := ""
var flourish_time := -10.0
## True while something other than the mouse drives the fight (the trailer).
var scripted := false


func setup_player(player: CharacterBody3D) -> void:
	_player = player
	_ensure_actions()
	setup(player, player.anim, "player", _facing, "arming_sword", "mail", 120.0, player.skeleton())
	hit_landed.connect(_on_hit_landed)
	was_hit.connect(_on_was_hit)
	fighter.parried.connect(_on_parried)
	fighter.attack_started.connect(func(_d: String) -> void:
		if fighter.riposte:
			flourish = "Riposte"
			flourish_time = Time.get_ticks_msec() / 1000.0)


## Locks the camera to the nearest living enemy within 14 m, or lets go.
func toggle_lock() -> bool:
	if lock_target != null:
		lock_target = null
		return false
	var best: Node = null
	var best_d := 14.0 * 14.0
	for c in get_tree().get_nodes_in_group(&"combatants"):
		if not _is_threat(c):
			continue
		var d: float = c.body.global_position.distance_squared_to(_player.global_position)
		if d < best_d:
			best_d = d
			best = c
	lock_target = best
	return best != null


func _enemy_near() -> bool:
	for c in get_tree().get_nodes_in_group(&"combatants"):
		if _is_threat(c) and c.body.global_position.distance_squared_to(_player.global_position) < 144.0:
			return true
	return false


## Raiders always; the townsfolk and guards only while they are after you.
func _is_threat(c: Node) -> bool:
	if c.team == team or not c.fighter.is_alive() or not is_instance_valid(c.body):
		return false
	if c.team == "enemy":
		return true
	return c.body.has_method("is_hostile") and c.body.is_hostile()


func _on_hit_landed(_target: Node, result: Dictionary) -> void:
	if result.outcome in ["hit", "glanced", "blocked", "parried", "clash"]:
		# The view jolts against the swing: a cut from the right kicks it left.
		var side := {"right": Vector2(-1, -0.3), "left": Vector2(1, -0.3), "overhead": Vector2(0, -1), "thrust": Vector2(0, 0.6)}
		var heavy: float = 1.5 if result.get("heavy", false) else 1.0
		var soft: float = 1.0 if result.outcome == "hit" else 0.6
		view_kick(side.get(fighter.direction, Vector2(0, -1)), KICK_LAND * heavy * soft)
	var said := ""
	match result.outcome:
		"glanced":
			said = "Glanced off the steel"
		"clash":
			said = "Clash!"
		"hit":
			if result.get("zone", "") == "head":
				said = "To the head"
			elif result.get("zone", "") == "legs":
				said = "Hamstrung"
	if said != "":
		flourish = said
		flourish_time = Time.get_ticks_msec() / 1000.0
	_impact(0.5 if result.outcome == "hit" else 0.3, result.outcome == "hit" or result.outcome == "parried")


## The nearest foe winding up at you: which way it will come, and if it is a red glint.
func _read_threat() -> void:
	threat_direction = ""
	threat_unblockable = false
	var best := 9.0
	for c in get_tree().get_nodes_in_group(&"combatants"):
		if not _is_threat(c) or not (c.fighter.state in ["windup", "release"]):
			continue
		var to: Vector3 = _player.global_position - c.body.global_position
		to.y = 0.0
		var d := to.length()
		if d > c.fighter.weapon().reach + 1.6 or d >= best:
			continue
		if (c.facing.call() as Vector3).dot(to.normalized()) < 0.4 and not c.fighter.sweeping:
			continue
		best = d
		threat_direction = c.fighter.direction
		threat_unblockable = c.fighter.unblockable


func _on_parried(_dir: String) -> void:
	flourish = "Parried"
	flourish_time = Time.get_ticks_msec() / 1000.0


func _on_was_hit(result: Dictionary) -> void:
	if result.outcome in ["hit", "glanced"]:
		view_kick(Vector2(randf_range(-1.0, 1.0), 0.7), KICK_TAKEN * (1.4 if result.get("heavy", false) else 1.0))
	if result.outcome == "hit":
		last_hit_time = Time.get_ticks_msec() / 1000.0
		last_hit_from = result.get("from", Vector3.ZERO)
	if result.outcome != "dodged":
		_impact(0.8 if result.outcome == "hit" else 0.35, result.outcome == "hit")


## Camera shake and, for telling blows, a few frames of frozen time.
## A kick of the view: `dir` in screen terms (x right, y up).
func view_kick(dir: Vector2, strength: float) -> void:
	_view_kick += dir.normalized() * strength


func _apply_kick(delta: float) -> void:
	if _player.camera == null:
		return
	var cam: Camera3D = _player.camera
	cam.rotation.y -= _view_kick_applied.x
	cam.rotation.x -= _view_kick_applied.y
	_view_kick = _view_kick.lerp(Vector2.ZERO, minf(1.0, delta * 14.0))
	_view_kick_applied = _view_kick
	cam.rotation.y += _view_kick_applied.x
	cam.rotation.x += _view_kick_applied.y


func _impact(shake: float, freeze: bool) -> void:
	# A light shake only. The frozen-time effect was removed: it read as a stutter.
	_shake = maxf(_shake, shake * 0.35)


func _facing() -> Vector3:
	return Basis(Vector3.UP, _player.body_yaw) * Vector3.FORWARD


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var rel: Vector2 = (event as InputEventMouseMotion).screen_relative
		if _motion_age > MOTION_MEMORY:
			_motion = Vector2.ZERO
		_motion += rel
		_motion_age = 0.0
		_bend_blow(rel)


## Drag and accel: turning with your own blow (the way the blade travels)
## lands it sooner; turning against it holds it back.
var bent_total := 0.0


func _bend_blow(rel: Vector2) -> void:
	if not (fighter.state in ["windup", "release"]):
		bent_total = 0.0
		return
	var with_blade := 0.0
	match fighter.direction:
		"right":
			with_blade = -rel.x   # a blow from the right travels leftward
		"left":
			with_blade = rel.x
		_:
			with_blade = rel.y    # overheads and thrusts: dip the view to speed them
	bent_total += fighter.bend(-with_blade * fighter.Rules.BEND_RATE)


func _physics_process(delta: float) -> void:
	_motion_age += delta
	fighter.low = _player.is_crouching
	if _player.camera:
		_shake = move_toward(_shake, 0.0, delta * 3.0)
		_apply_kick(delta)
		_player.camera.h_offset = randf_range(-1.0, 1.0) * _shake * 0.05
		_player.camera.v_offset = randf_range(-1.0, 1.0) * _shake * 0.05
	# In a fight the camera backs off, rises and moves aside so the knight's
	# own back and shield do not hide the enemy in front of him.
	_read_threat()
	var near := _enemy_near()
	_player.set_combat_camera(near)
	if driver:
		# Code-driven arcs in first person only; third person plays the authored swings.
		driver.active = _player.view == "first"
		# In first person the blade is always in view, held ready.
		driver.ready_stance = near or _player.view == "first"
		driver.view_camera = _player.camera if _player.view == "first" else null
	if fighter == null or not fighter.is_alive():
		lock_target = null
		return
	if _player.frozen:
		return  # talking: a click picks a reply, it does not swing
	if Input.is_action_just_pressed(&"lock_on"):
		toggle_lock()
	if lock_target != null:
		if not is_instance_valid(lock_target) or not lock_target.fighter.is_alive() or not is_instance_valid(lock_target.body):
			lock_target = null
		else:
			var to: Vector3 = lock_target.body.global_position - _player.global_position
			if to.length() > 18.0:
				lock_target = null
			else:
				var want := atan2(-to.x, -to.z)
				_player.set_look(lerp_angle(_player.look_yaw, want, minf(1.0, delta * 10.0)), lerpf(_player.look_pitch, -0.24, minf(1.0, delta * 6.0)))
	if Input.is_action_just_pressed(&"dodge") and fighter.start_dodge():
		# Roll the way you are moving, or straight back if standing still.
		var move := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		var roll := Basis(Vector3.UP, _player.look_yaw) * (Vector3(move.x, 0, move.y) if move.length() > 0.2 else Vector3(0, 0, 1))
		_player.velocity.x = roll.normalized().x * 7.5
		_player.velocity.z = roll.normalized().z * 7.5
	var dir := Rules.direction_from_motion(_motion if _motion_age <= MOTION_MEMORY else Vector2.ZERO, _last_direction)
	aim_direction = dir
	# Tap to strike; keep holding through the wind-up for a charged heavy;
	# strike again during the recovery to chain a combo.
	if Input.is_action_just_pressed(&"attack"):
		if attack(dir):
			_last_direction = dir
	elif Input.is_action_pressed(&"attack") and fighter.state == "windup" and fighter.phase_progress() > 0.7:
		fighter.charge()
	if Input.is_action_just_pressed(&"sheathe") and fighter.state == "idle":
		toggle_fists()
	if Input.is_action_just_pressed(&"kick"):
		fighter.start_kick()
	# Guarding during your own wind-up feints the blow.
	if Input.is_action_just_pressed(&"block") and fighter.state == "windup":
		fighter.feint()
	if Input.is_action_pressed(&"block"):
		if fighter.state == "idle":
			_last_direction = dir
			block(true, dir)
	elif fighter.state == "block" and not scripted:
		block(false)
	var busy := fighter.state != "idle"
	_player.speed_scale = (1.9 if fighter.state == "dodge" else BUSY_SPEED) if busy else 1.0
	if busy and fighter.state != "dodge" or lock_target != null:
		# Fight the way you look, not the way you last ran.
		_player.face_look()


## Bare hands (H): the weapon goes to the hip, and H draws it again.
func toggle_fists() -> void:
	if fighter.weapon_id != "fists":
		sheathed = fighter.weapon_id
		equip("fists", false)
	elif sheathed != "":
		equip(sheathed, false)
		sheathed = ""


static func _ensure_actions() -> void:
	for pair in [[&"dodge", KEY_ALT], [&"dodge", KEY_Q], [&"lock_on", KEY_TAB], [&"kick", KEY_F], [&"sheathe", KEY_H]]:
		if not InputMap.has_action(pair[0]):
			InputMap.add_action(pair[0])
		var key := InputEventKey.new()
		key.physical_keycode = pair[1]
		if not InputMap.action_has_event(pair[0], key):
			InputMap.action_add_event(pair[0], key)
	if not InputMap.has_action(&"lock_on_mouse"):
		var mid := InputEventMouseButton.new()
		mid.button_index = MOUSE_BUTTON_MIDDLE
		InputMap.action_add_event(&"lock_on", mid)
		InputMap.add_action(&"lock_on_mouse")
	for pair in [[&"attack", MOUSE_BUTTON_LEFT], [&"block", MOUSE_BUTTON_RIGHT]]:
		if not InputMap.has_action(pair[0]):
			InputMap.add_action(pair[0])
			var ev := InputEventMouseButton.new()
			ev.button_index = pair[1]
			InputMap.action_add_event(pair[0], ev)
