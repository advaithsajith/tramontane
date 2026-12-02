extends "res://combat/enemy.gd"
## A person of the ward. Walks a route or keeps a post, sees, talks and can be
## robbed. Guards also fight raiders and, while the player has a bounty and
## they have seen the player, the player. Townsfolk never fight; they run.

signal shouted(text: String)

const SIGHT_RANGE := 14.0
const SIGHT_RANGE_CROUCHED := 6.5
const SIGHT_COS := 0.5  ## sees 60 degrees either side of straight ahead
const WALK_SPEED := 1.3
const FLEE_SPEED := 4.2

@export var npc_id := ""
@export var display_name := ""
## "guard" or "commoner".
@export var role := "commoner"
## res:// path of this person's dialogue file; empty for none.
@export var dialogue := ""
## Story people cannot die: they fall, get up hurt, and run.
@export var essential := false
@export var purse := 0
## Points to walk between, pausing at each. Empty: keep to where placed.
var route: Array = []
## [{"if": [...], "do": [...]}] run when this purse is lifted.
var robbed_actions: Array = []
var talking := false
## Cloth colour for townsfolk; alpha 0 keeps the model's own.
var tint := Color(0, 0, 0, 0)
## A guard who fights the player whatever the bounty (a cart guard in an ambush).
var force_hostile := false
## A merchant or shopkeeper: raise your sword (guard) and press E to hold them up.
var merchant := false
## Goods (in sous) a merchant hands over with the purse.
var cargo := 0
## Run to this guard and report a crime of `report_amount`.
var report_to: Node = null
var report_amount := 0
var held_up := 0.0
## Hunters sent by the hue and cry: they despawn once it dies down.
var hunter := false
## On the road (or searching): walk on without stopping to idle at each point.
var travelling := false

var _aggro := false
var _flee := 0.0
var _route_i := 0
var _pause := 0.0
var _look_timer := 0.0
var _home := Vector3.ZERO
var _home_yaw := 0.0


func _ready() -> void:
	team = "town" if role == "guard" else "bystander"
	passive = role != "guard"
	super._ready()
	add_to_group(&"npcs")
	add_to_group(&"interactable")
	_home = position
	_home_yaw = rotation.y
	if tint.a > 0.0:
		_tint_cloth(tint)
	combat.was_hit.connect(_on_was_hit)
	combat.fighter.died.connect(_on_died_npc)
	Story.changed.connect(_on_story_changed)


func _player() -> CharacterBody3D:
	return get_tree().get_first_node_in_group(&"player") as CharacterBody3D


func forward() -> Vector3:
	return -global_transform.basis.z


func is_hostile() -> bool:
	return role == "guard" and (force_hostile or (_aggro and Story.bounty > 0))


func is_behind(point: Vector3) -> bool:
	var to := point - global_position
	to.y = 0.0
	return to.length() > 0.01 and forward().dot(to.normalized()) < -0.3


## True if this person can see the point: in range, in front, nothing between.
func sees(point: Vector3, crouched := false) -> bool:
	if not combat.fighter.is_alive():
		return false
	var to := point - global_position
	to.y = 0.0
	var d := to.length()
	if d > (SIGHT_RANGE_CROUCHED if crouched else SIGHT_RANGE):
		return false
	if d > 1.2 and forward().dot(to / d) < SIGHT_COS:
		return false
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.6, 0), point + Vector3(0, 1.0, 0))
	var ex: Array[RID] = [get_rid()]
	var p := _player()
	if p:
		ex.append(p.get_rid())
	q.exclude = ex
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# --- what the player can do with this person ---

func interact_kind(p: Node3D) -> String:
	if not combat.fighter.is_alive():
		return ""
	var d := global_position.distance_to(p.global_position)
	if is_hostile():
		return "yield" if d < 3.2 else ""
	if merchant and (purse > 0 or cargo > 0) and d < 2.8 and _flee <= 0.0 and _brandishing(p):
		return "holdup"
	if _flee > 0.0 or (role == "guard" and _target() != null):
		return ""
	if p.get("is_crouching") and purse > 0 and d < 1.6 and is_behind(p.global_position):
		return "pick"
	if dialogue != "" and d < 2.8:
		return "talk"
	return ""


func interact_label(kind: String) -> String:
	match kind:
		"talk":
			return "E   Talk to %s" % display_name
		"pick":
			return "Hold E   Pick %s's purse" % display_name
		"yield":
			return "E   Yield and pay your fine (%d sous)" % Story.bounty
		"holdup":
			return "E   \"Your purse or your life!\""
	return ""


func _brandishing(p: Node3D) -> bool:
	var pc: Node = p.get_node_or_null("Combat")
	return pc != null and pc.fighter.state in ["block", "windup"]


## Held up at sword point: hands over purse and goods, then backs away, hands
## raised. Any hired swords nearby fight. A witness (the merchant included)
## will run for the guards unless they like you.
func hold_up() -> int:
	var got := purse + cargo
	Story.add_coins(purse)
	Story.act("goods:+%d" % cargo)
	purse = 0
	cargo = 0
	held_up = 4.0
	_shout(["Take it, take it! Only spare me!", "Mercy! Here, all of it!", "You'll hang for this, knight."].pick_random())
	return got


## Someone saw a crime against this person, or this person saw one.
func alarm() -> void:
	if role == "guard":
		_aggro = true
		_shout("Halt, thief! In the King's name!")
	else:
		_flee = 6.0
		_shout("Thief! Guards! Thief!")


func on_robbed() -> void:
	purse = 0
	for e in robbed_actions:
		if Story.check_all(e.get("if", [])):
			for a in e.get("do", []):
				Story.act(String(a))


# --- behaviour ---

func _target() -> Node:
	if role != "guard":
		return null
	var p := _player()
	if is_hostile() and p:
		var pc: Node = p.get_node_or_null("Combat")
		if pc and pc.fighter.is_alive():
			# In an ambush the nearest foe may be one of the player's allies.
			if force_hostile:
				return _nearest_foe(pc)
			return pc
	var best: Node = null
	var best_d := 16.0 * 16.0
	for c in get_tree().get_nodes_in_group(&"combatants"):
		if c.team != "enemy" or not c.fighter.is_alive() or not is_instance_valid(c.body):
			continue
		var d: float = c.body.global_position.distance_squared_to(global_position)
		if d < best_d:
			best_d = d
			best = c
	return best


func _nearest_foe(fallback: Node) -> Node:
	var best := fallback
	var best_d: float = fallback.body.global_position.distance_squared_to(global_position)
	for c in get_tree().get_nodes_in_group(&"combatants"):
		if c.team != "player" or not c.fighter.is_alive() or not is_instance_valid(c.body):
			continue
		var d: float = c.body.global_position.distance_squared_to(global_position)
		if d < best_d:
			best_d = d
			best = c
	return best


func _physics_process(delta: float) -> void:
	if not combat.fighter.is_alive():
		super._physics_process(delta)
		return
	_flee = maxf(0.0, _flee - delta)
	if held_up > 0.0:
		held_up -= delta
		if held_up <= 0.0:
			alarm()
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = 0.25
		_watch()
	if role == "guard" and not talking and _target() != null:
		super._physics_process(delta)
		return
	_routine(delta)


## Guards keep an eye out for anyone with a price on their head.
func _watch() -> void:
	if role != "guard" or Story.bounty <= 0 or _aggro:
		return
	var p := _player()
	if p and sees(p.global_position, bool(p.get("is_crouching"))):
		_aggro = true
		_shout("You there! Halt!")
		# Recognised: the hue and cry starts again.
		var outlaw := get_tree().get_first_node_in_group(&"outlaw")
		if outlaw and Story.heat == 0 and not force_hostile:
			outlaw.raise(0, p.global_position)


func _routine(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	var wish := Vector3.ZERO
	var p := _player()
	if held_up > 0.0 and p:
		_face(p.global_position, delta)
	elif report_to != null and is_instance_valid(report_to) and report_to.combat.fighter.is_alive():
		var to: Vector3 = report_to.global_position - global_position
		to.y = 0.0
		if to.length() < 2.2:
			_shout("Guard! That knight - a thief, a cutthroat!")
			var outlaw := get_tree().get_first_node_in_group(&"outlaw")
			if outlaw:
				outlaw.reported(report_amount, self)
			report_to = null
		else:
			wish = to.normalized() * FLEE_SPEED
			_face(report_to.global_position, delta)
	elif talking and p:
		_face(p.global_position, delta)
	elif _flee > 0.0 and p:
		var away := global_position - p.global_position
		away.y = 0.0
		wish = away.normalized() * FLEE_SPEED
		_face(global_position + away, delta)
	elif route.size() >= 2:
		if _pause > 0.0:
			_pause -= delta
		else:
			var goal: Vector3 = route[_route_i]
			var to := goal - global_position
			to.y = 0.0
			if to.length() < 0.4:
				_route_i = (_route_i + 1) % route.size()
				_pause = 0.0 if travelling or hunter else _rng.randf_range(1.5, 4.0)
			else:
				wish = to.normalized() * WALK_SPEED * (2.6 if hunter else 1.0)
				_face(goal, delta)
	else:
		var home := _home - global_position
		home.y = 0.0
		if home.length() > 0.5:
			wish = home.normalized() * WALK_SPEED
			_face(_home, delta)
		else:
			rotation.y = lerp_angle(rotation.y, _home_yaw, minf(1.0, delta * 3.0))
	wish += _separation()
	_push = _push.move_toward(Vector3.ZERO, delta * 9.0)
	_walk = _walk.move_toward(wish, 8.0 * delta)
	velocity.x = _walk.x + _push.x
	velocity.z = _walk.z + _push.z
	move_and_slide()
	if anim:
		anim.update(delta, _walk.length() / _cfg.scale, true, false)


func _face(point: Vector3, delta: float) -> void:
	var to := point - global_position
	to.y = 0.0
	if to.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 6.0))


func _shout(text: String) -> void:
	shouted.emit("%s: \"%s\"" % [display_name, text])


func _on_story_changed() -> void:
	if Story.bounty == 0:
		_aggro = false


func _on_was_hit(result: Dictionary) -> void:
	if result.get("attacker_team", "") != "player" or not (result.outcome in ["hit", "blocked", "parried", "glanced"]):
		return
	Story.add_bounty(50 if role == "guard" else 25)
	alarm()


func _on_died_npc() -> void:
	if essential:
		combat.revive()
		combat.fighter.health = combat.fighter.max_health * 0.3
		_flee = 5.0


func _tint_cloth(c: Color) -> void:
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i)
			if base is BaseMaterial3D and String(base.resource_name).contains("cloth"):
				var m: BaseMaterial3D = base.duplicate()
				m.albedo_color = c
				mi.set_surface_override_material(i, m)
