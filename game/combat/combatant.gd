extends Node
## Joins a Fighter (the rules) to a body in the world: plays the right clips,
## and when the blade goes live decides who it hits. The player and every
## enemy carry one.

const Fighter := preload("res://combat/fighter.gd")
const WeaponVisual := preload("res://combat/weapon_visual.gd")
const HitFx := preload("res://combat/hit_fx.gd")
const SwingDriver := preload("res://combat/swing_driver.gd")
const Gore := preload("res://combat/gore.gd")

## How a killing blow ends things, by the blow's direction.
const FINISHERS := {"left": "behead", "right": "behead", "overhead": "behead", "thrust": "visor"}

signal hit_landed(target: Node, result: Dictionary)
signal was_hit(result: Dictionary)

const ATTACK_CLIPS := {"left": &"atk_left", "right": &"atk_right", "overhead": &"atk_overhead", "thrust": &"atk_thrust"}
## Width of a swing: the target must be within this angle of straight ahead.
const ARC_COS := 0.62
const EXTRA_REACH := 0.1

var fighter: Fighter
var body: Node3D
var anim
var team := "enemy"
## Returns the unit vector the body faces.
var facing: Callable
## How many impact effects this combatant's blows have thrown up.
var hits_shown := 0
## Moves the sword arm and torso through each blow; null on bodies without the bones.
var driver: SkeletonModifier3D
## Blood on this body, and the finishers.
var gore: Node
## The last finisher this combatant dealt ("" if none yet).
var last_finisher := ""


func setup(p_body: Node3D, p_anim, p_team: String, p_facing: Callable, weapon_id: String, armour_id: String,
		max_health: float, skeleton: Skeleton3D = null) -> void:
	name = "Combat"
	body = p_body
	anim = p_anim
	team = p_team
	facing = p_facing
	fighter = Fighter.new()
	fighter.name = "Fighter"
	fighter.weapon_id = weapon_id
	fighter.armour_id = armour_id
	fighter.max_health = max_health
	add_child(fighter)
	add_to_group(&"combatants")
	body.add_to_group(&"combatants_alive")
	fighter.attack_started.connect(_on_attack_started)
	fighter.released.connect(_strike)
	fighter.block_changed.connect(_on_block_changed)
	fighter.damaged.connect(_on_damaged)
	fighter.staggered.connect(_on_staggered)
	fighter.died.connect(_on_died)
	fighter.dodge_started.connect(_on_dodge)
	fighter.kicked.connect(_kick)
	if skeleton:
		WeaponVisual.attach(skeleton, weapon_id)
		var drv: SkeletonModifier3D = SwingDriver.new()
		drv.setup(fighter, facing)
		skeleton.add_child(drv)
		# Code-driven arcs only for the player's first-person view; everyone seen in third
		# person swings with the authored full-body sword animations, which read far better.
		if drv.usable() and p_team == "player":
			driver = drv
		else:
			drv.queue_free()
		var model: Node3D = p_body.get_node_or_null("Model")
		gore = Gore.new()
		add_child(gore)
		gore.setup(model if model else skeleton, skeleton)


func attack(direction: String) -> bool:
	return fighter.start_attack(direction)


func block(on: bool, direction := "") -> void:
	fighter.set_block(on, direction)


func revive() -> void:
	fighter.revive()
	if "frozen" in body:
		body.frozen = false
	if anim:
		anim.revive()
	# A beheaded fighter gets their head back when they get up again.
	if gore:
		gore.restore_head()
	body.add_to_group(&"combatants_alive")


func _on_attack_started(direction: String) -> void:
	var w := fighter.weapon()
	# With a swing driver the arm is moved by code, every blow its own arc.
	if anim and (driver == null or not driver.active):
		anim.play_action(ATTACK_CLIPS.get(direction, &"atk_right"), (w.windup + w.release + w.recover) * 1.15)


func _on_block_changed(blocking: bool, _direction: String) -> void:
	if anim and (driver == null or not driver.active):
		anim.set_guard(blocking)


func _on_damaged(_amount: float, _direction: String) -> void:
	if anim and fighter.is_alive():
		# The head snaps back from a blow to the helm; otherwise the body doubles.
		anim.play_full(&"hit_head" if fighter.last_zone == "head" else &"hit_chest", 0.45)


func _on_staggered(seconds: float) -> void:
	# A parried attacker reels; a struck defender already plays its hit clip.
	if anim and seconds > 0.6:
		anim.play_full(&"knockback", seconds)


## The boot lands: whoever is in front and close is shoved, or loses their guard.
func _kick(_dir: Vector3) -> void:
	if not is_instance_valid(body) or not body.is_inside_tree():
		return
	var forward: Vector3 = facing.call()
	for other in get_tree().get_nodes_in_group(&"combatants"):
		if other == self or other.team == team or not other.fighter.is_alive() or not is_instance_valid(other.body):
			continue
		var to: Vector3 = other.body.global_position - body.global_position
		to.y = 0.0
		if to.length() > fighter.Rules.KICK_REACH or forward.dot(to.normalized()) < ARC_COS:
			continue
		var what: String = other.fighter.receive_kick(fighter)
		if what != "ignored" and what != "dodged" and other.body.has_method("push"):
			other.body.push(to.normalized() * (2.6 if what == "guard_broken" else 1.8))
		hit_landed.emit(other, {"outcome": "kicked", "damage": 0.0, "kick": what})


## A wound: blood on the victim where it struck, spatter on the attacker,
## a pool on the ground, fury for both, and a finisher if it killed.
func _bleed(other: Node, to: Vector3, result: Dictionary) -> void:
	var dir := to.normalized()
	var chest: Vector3 = other.body.global_position + Vector3(0, 1.25, 0) - dir * 0.2
	var wound := chest + Vector3(randf_range(-0.15, 0.15), randf_range(-0.25, 0.2), 0)
	if other.gore:
		other.gore.splat(wound, randf_range(0.1, 0.18) * (1.4 if result.get("heavy", false) else 1.0))
	if gore and randf() < 0.6:
		# It sprays back onto the one who struck.
		gore.splat(body.global_position + Vector3(0, randf_range(1.0, 1.5), 0) + dir * 0.25, randf_range(0.05, 0.1))
	if randf() < 0.4:
		Gore.pool(body.get_parent(), other.body.global_position + dir * 0.4, randf_range(0.5, 0.9))
	fighter.rage = minf(100.0, fighter.rage + (16.0 if result.get("heavy", false) else 10.0))
	other.fighter.rage = minf(100.0, other.fighter.rage + 6.0)
	if not other.fighter.is_alive():
		Gore.pool(body.get_parent(), other.body.global_position + dir * 0.6, 1.4)
		var fury := fighter.rage >= 100.0
		var flourish: bool = (result.get("heavy", false) or result.get("riposte", false)) and randf() < 0.6
		if fury or flourish or randf() < 0.25:
			finish(other, String(FINISHERS.get(fighter.direction, "knee")), dir)


## The killing blow as a finisher. Also called directly (tests, the trailer).
func finish(other: Node, kind: String, dir: Vector3) -> void:
	fighter.rage = 0.0
	last_finisher = kind
	if other.gore == null:
		return
	var skel: Skeleton3D = other.gore._skeleton
	var head_bone := skel.find_bone("DEF-head")
	var head: Vector3 = other.body.global_position + Vector3(0, 1.6, 0)
	if head_bone >= 0:
		head = (skel.global_transform * skel.get_bone_global_pose(head_bone)).origin
	match kind:
		"behead":
			if other.gore.behead(dir * 3.0 + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))) == null:
				kind = "visor"
		"knee":
			var knee: Vector3 = other.body.global_position + Vector3(0, 0.5, 0)
			HitFx.spawn(body.get_parent(), knee, "hit", -dir)
			other.gore.jet(knee, 0.5)
	if kind == "visor":
		# Through the eye-slit: the head snaps back and blood bursts from the helm.
		for i in 3:
			HitFx.spawn(body.get_parent(), head, "hit", dir)
		other.gore.jet(head, 0.7)
		other.gore.splat(head, 0.2)
		if other.driver:
			other.driver.impact(dir, 3.0)
	last_finisher = kind
	if team == "player" and DisplayServer.get_name() != "headless":
		# A moment of slow time to see it.
		Engine.time_scale = 0.35
		get_tree().create_timer(0.9, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)


func _on_dodge() -> void:
	if anim:
		anim.play_full(&"roll", fighter.Rules.DODGE_TIME + 0.15)


func _on_died() -> void:
	body.remove_from_group(&"combatants_alive")
	if "frozen" in body:
		body.frozen = true
	if anim:
		anim.set_guard(false)
		anim.play_death()


## The blade is live: everyone on another team, in reach and in front, is struck.
func _strike(direction: String) -> void:
	if not is_instance_valid(body) or not body.is_inside_tree():
		return
	var reach: float = fighter.weapon().reach + EXTRA_REACH
	if fighter.sweeping:
		reach += 0.4
	var forward: Vector3 = facing.call()
	for other in get_tree().get_nodes_in_group(&"combatants"):
		if other == self or other.team == team or not other.fighter.is_alive():
			continue
		if not is_instance_valid(other.body) or not other.body.is_inside_tree():
			continue
		var to: Vector3 = other.body.global_position - body.global_position
		to.y = 0.0
		var dist := to.length()
		if dist > reach:
			continue
		if dist > 0.05 and forward.dot(to / dist) < ARC_COS and not fighter.sweeping:
			continue
		# Two blows meeting in the air, face to face: the blades bounce off each other.
		var of: Node = other.fighter
		var meeting: bool = (of.state == "windup" and of.phase_left() < 0.1) or (of.state == "release" and of.phase_progress() < 0.25)
		if meeting and dist > 0.05 and (other.facing.call() as Vector3).dot(-to / dist) > 0.5 \
				and not fighter.unblockable and not of.unblockable and not fighter.sweeping:
			fighter.stagger(fighter.Rules.CLASH_STAGGER)
			of.stagger(fighter.Rules.CLASH_STAGGER)
			fighter.clashed.emit()
			of.clashed.emit()
			var mid: Vector3 = body.global_position.lerp(other.body.global_position, 0.5) + Vector3(0, 1.4, 0)
			HitFx.spawn(body.get_parent(), mid, "parried", -to)
			var clash := {"outcome": "clash", "damage": 0.0, "attacker_team": team, "from": -to.normalized()}
			other.was_hit.emit(clash)
			hit_landed.emit(other, clash)
			hits_shown += 1
			return
		var result: Dictionary = other.fighter.receive(fighter.weapon_id, direction, fighter)
		result["attacker_team"] = team
		result["from"] = -to.normalized()
		if result.outcome == "glanced":
			var skid: Vector3 = other.body.global_position + Vector3(0, 1.3, 0) - to.normalized() * 0.3
			HitFx.spawn(body.get_parent(), skid, "blocked", -to)
			fighter.hitstop = fighter.Rules.HITSTOP * 0.6
		if result.outcome in ["hit", "blocked", "parried"]:
			# Steel meets: both swings hang for an instant, and the struck body recoils.
			fighter.hitstop = fighter.Rules.HITSTOP * (1.6 if result.get("heavy", false) else 1.0)
			other.fighter.hitstop = fighter.hitstop
			if other.driver:
				other.driver.impact(to.normalized(), (1.0 if result.outcome == "hit" else 0.4) * (1.5 if result.get("heavy", false) else 1.0))
		other.was_hit.emit(result)
		hit_landed.emit(other, result)
		if result.outcome == "hit":
			_bleed(other, to, result)
		if result.outcome in ["hit", "blocked", "parried"]:
			# Chest height for a wound; between the two for steel on steel.
			var at: Vector3 = other.body.global_position + Vector3(0, 1.25, 0) - to.normalized() * (0.25 if result.outcome == "hit" else 0.55)
			HitFx.spawn(body.get_parent(), at, result.outcome, -to)
			hits_shown += 1
		if result.outcome == "hit" and other.body.has_method("push"):
			other.body.push(to.normalized() * 1.3)
