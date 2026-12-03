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
## Bare hands: hooks and elbows on the sides, a jab straight, a cross from above
## (Muay Thai flavour; research-log 2026-12-03).
const FIST_CLIPS := {"left": &"punch", "right": &"Punch_Cross", "overhead": &"Punch_Cross", "thrust": &"Punch_Jab"}
const WorldWeapon := preload("res://world/world_weapon.gd")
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
signal weapon_changed(weapon_id: String)
signal disarmed
## The last blow that landed on this fighter: direction times weight (for the death fall).
var last_blow := Vector3.ZERO
const DeathRagdoll := preload("res://combat/death_ragdoll.gd")
## Blade trace (Mordhau/Chivalry style, after the UE5 socket-to-socket trace and
## Godot's ShapeCast3D docs; see docs/research-log.md): while a blow is live the
## blade's hilt-to-tip line is swept each physics frame, sub-stepped, against
## each opponent's body capsule. The first body the steel passes through is hit,
## where it touched. If the animation never brings the blade through anyone who
## stood in reach, the old reach check lands the blow so play never gets worse.
var trace_hits := 0
## For tuning: how close (m) the blade came to the body on swings that traced nobody.
var miss_gaps: Array = []
var _closest := INF
var fallback_hits := 0
var _tracing := false
var _trace_dir := ""
var _trace_prev: Array = []
var _trace_hit: Dictionary = {}
const TRACE_SUBSTEPS := 3
const TRACE_SAMPLES := 6
const BODY_RADIUS := 0.3
const TRACE_INTO_RECOVER := 0.5
## A swing that traced nobody still lands only if the blade came this close (a
## contact the frame sampling may have stepped over). Further off it is a miss.
const NEAR_MISS := 0.35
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
	fighter.released.connect(_begin_swing)
	fighter.block_changed.connect(_on_block_changed)
	fighter.damaged.connect(_on_damaged)
	fighter.staggered.connect(_on_staggered)
	fighter.died.connect(_on_died)
	fighter.dodge_started.connect(_on_dodge)
	fighter.kicked.connect(_kick)
	_skeleton_ref = skeleton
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
		helmet = preload("res://combat/helmet.gd").fit(self, skeleton)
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
		var clip: StringName = ATTACK_CLIPS.get(direction, &"atk_right")
		if fighter.weapon_id == "fists":
			clip = FIST_CLIPS.get(direction, &"punch")
		_clip_len = anim.clip_length(clip)
		_clip_contact = _clip_len * float(CLIP_CONTACT.get(direction, 0.2))
		_clip_t = 0.0
		_clip_driving = _clip_len > 0.0
		anim.play_action(clip, (w.windup + w.release + w.recover) * 1.15)
		_clip_tick(0.0)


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
		var was_staggered: bool = other.fighter.state == "stagger"
		var what: String = other.fighter.receive_kick(fighter)
		if what != "ignored" and what != "dodged" and other.body.has_method("push"):
			other.body.push(to.normalized() * (2.6 if what == "guard_broken" else 1.8))
		if what == "guard_broken" or (was_staggered and what == "shoved"):
			other.try_disarm(fighter.Rules.DISARM_ON_KICKED_STAGGER, to.normalized() * 3.0)
		hit_landed.emit(other, {"outcome": "kicked", "damage": 0.0, "kick": what})
	# A boot also sends a weapon lying on the ground skidding (Chivalry 2).
	for w in get_tree().get_nodes_in_group(&"world_weapons"):
		var tw: Vector3 = w.global_position - body.global_position
		tw.y = 0.0
		if tw.length() < fighter.Rules.KICK_REACH + 0.3 and forward.dot(tw.normalized()) > ARC_COS:
			(w as RigidBody3D).apply_central_impulse(tw.normalized() * 5.0 + Vector3(0, 1.5, 0))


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
	# Those who die for good go limp and fall where the blow sends them. The
	# player and story people who get up again keep the death clip.
	var stays_dead: bool = team != "player" and body.get("essential") != true
	if stays_dead and _skeleton_ref and DeathRagdoll.start(_skeleton_ref, _fall_push()) != null:
		if anim:
			anim.go_limp()
		return
	if anim:
		anim.play_death()


func _fall_push() -> Vector3:
	var dir := last_blow if last_blow.length() > 0.01 else -(facing.call() as Vector3)
	return (dir.normalized() * 55.0 + Vector3(0, 12.0, 0)) * maxf(1.0, last_blow.length())


func _blade_points() -> Array:
	var hold: Node3D = _skeleton_ref.get_node_or_null("WeaponInHand") if _skeleton_ref else null
	if hold == null or not hold.has_meta(&"blade") or not hold.is_inside_tree():
		return []
	var pts: Array = hold.get_meta(&"blade")
	return [hold.global_transform * (pts[0] as Vector3), hold.global_transform * (pts[1] as Vector3)]


## Takes a weapon into the hand ("fists" for none). The one held before, if any,
## drops at the hand (the player swapping weapons, an enemy picking one up).
func equip(weapon_id: String, drop_old := true) -> void:
	if drop_old and fighter.weapon_id != "fists" and fighter.weapon_id != weapon_id:
		drop_weapon(Vector3.ZERO)
	fighter.weapon_id = weapon_id
	if _skeleton_ref:
		WeaponVisual.attach(_skeleton_ref, weapon_id)
	weapon_changed.emit(weapon_id)


## The weapon leaves the hand and lands in the world, pushed by `push`.
## Afterwards the fighter has only fists.
func drop_weapon(push: Vector3) -> void:
	if fighter.weapon_id == "fists" or not is_instance_valid(body) or not body.is_inside_tree():
		return
	var at: Vector3 = body.global_position + Vector3(0, 1.1, 0)
	var hold: Node3D = _skeleton_ref.get_node_or_null("WeaponInHand") if _skeleton_ref else null
	if hold and hold.is_inside_tree():
		at = hold.global_position
	WorldWeapon.spawn(body.get_parent(), fighter.weapon_id, at, push + Vector3(0, 2.0, 0))
	fighter.weapon_id = "fists"
	if _skeleton_ref:
		WeaponVisual.attach(_skeleton_ref, "fists")
	weapon_changed.emit("fists")


## Knocked out of the hand: when a guard breaks under a heavy blow or a kick.
func try_disarm(odds: float, push: Vector3) -> bool:
	if fighter.weapon_id == "fists" or randf() > odds:
		return false
	drop_weapon(push)
	disarmed.emit()
	return true


## How far this fighter's steel really reaches from its body: arm plus blade.
## Falls back to the weapon table when there is no traced blade.
func blade_reach() -> float:
	var hold: Node3D = _skeleton_ref.get_node_or_null("WeaponInHand") if _skeleton_ref else null
	if hold == null or not hold.has_meta(&"blade"):
		return fighter.weapon().reach
	var pts: Array = hold.get_meta(&"blade")
	var scale: float = hold.global_transform.basis.get_scale().x
	var blade_len: float = (pts[1] as Vector3).length() * scale
	var arm: float = 0.55 * (body.get("_cfg").scale if body.get("_cfg") != null else 1.0)
	return arm + blade_len


func _begin_swing(direction: String) -> void:
	var pts := _blade_points()
	if pts.is_empty():
		_strike(direction)
		return
	_tracing = true
	_closest = INF
	_trace_dir = direction
	_trace_prev = pts
	_trace_hit = {}


## When each attack clip's blade is furthest forward, as a share of the clip
## (measured with tests/probe_swing_paths.gd). The clip is driven in three
## stretches so that moment falls inside the game's strike window: the lead-in
## fills the wind-up (a slow, readable tell), the cut plays inside the release,
## and the follow-through fills the recovery. Like an animation notify window.
const CLIP_CONTACT := {"right": 0.11, "left": 0.17, "overhead": 0.32, "thrust": 0.14}
const CUT_BEFORE := 0.06   ## clip seconds of the cut played before the window opens
const CUT_AFTER := 0.16    ## and after it closes
var _clip_len := 0.0
var _clip_contact := 0.0
var _clip_t := 0.0
var _clip_driving := false


func _clip_tick(delta: float) -> void:
	if not _clip_driving or anim == null:
		return
	if fighter.hitstop > 0.0:
		return   # frozen on contact: the clip's own clock waits too
	var target := 0.0
	match fighter.state:
		"windup":
			target = maxf(0.0, _clip_contact - CUT_BEFORE)
		"release":
			target = minf(_clip_len, _clip_contact + CUT_AFTER)
		"recover":
			target = _clip_len
		_:
			_clip_driving = false
			return
	var left: float = maxf(fighter.phase_left(), 0.02)
	var rate := clampf((target - _clip_t) / left, 0.03, 4.0)
	anim.set_action_rate(rate)
	_clip_t += rate * delta


## Runs on the internal physics tick, so a subclass's own _physics_process
## (the player's) can't switch the trace off by overriding it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		set_physics_process_internal(true)
	elif what == NOTIFICATION_INTERNAL_PHYSICS_PROCESS:
		_clip_tick(get_physics_process_delta_time())
		_trace_tick()


func _trace_tick() -> void:
	if not _tracing:
		return
	if not is_instance_valid(body) or not body.is_inside_tree():
		_tracing = false
		return
	var pts := _blade_points()
	# The authored swing's cut runs a little later than the game's release window,
	# so the blade stays live into the first part of the recovery (measured by the
	# play-test bot: release-only traced 5 of 8 player blows, 3 of 8 enemy blows).
	var live: bool = fighter.state == "release" or (fighter.state == "recover" and fighter.phase_progress() < TRACE_INTO_RECOVER)
	if live and not pts.is_empty():
		_sweep(_trace_prev, pts)
		_trace_prev = pts
		return
	# The blow is over (or broken off). A completed swing that traced nobody, with
	# someone standing in reach, still lands the old way.
	_tracing = false
	if _trace_hit.is_empty() and _closest < INF:
		miss_gaps.append(snappedf(_closest, 0.01))
	if fighter.state in ["recover", "idle"] and _trace_hit.is_empty() and _closest <= NEAR_MISS:
		var before := hits_shown
		_strike(_trace_dir)
		if hits_shown > before:
			fallback_hits += 1


func _sweep(a: Array, b: Array) -> void:
	for other in get_tree().get_nodes_in_group(&"combatants"):
		if other == self or other.team == team or not other.fighter.is_alive() or _trace_hit.has(other):
			continue
		if not is_instance_valid(other.body) or not other.body.is_inside_tree():
			continue
		var feet: Vector3 = other.body.global_position
		if feet.distance_to(body.global_position) > 3.6:
			continue
		var s: float = other.body.get("_cfg").scale if other.body.get("_cfg") != null else 1.0
		var low := feet + Vector3(0, 0.25 * s, 0)
		var high := feet + Vector3(0, 1.72 * s, 0)
		var touched := false
		var at := Vector3.ZERO
		for i in TRACE_SUBSTEPS:
			var t := float(i + 1) / float(TRACE_SUBSTEPS)
			var hilt: Vector3 = (a[0] as Vector3).lerp(b[0], t)
			var tip: Vector3 = (a[1] as Vector3).lerp(b[1], t)
			for k in TRACE_SAMPLES:
				var p := hilt.lerp(tip, 0.15 + 0.85 * float(k) / float(TRACE_SAMPLES - 1))
				var on_axis := Geometry3D.get_closest_point_to_segment(p, low, high)
				_closest = minf(_closest, p.distance_to(on_axis) - BODY_RADIUS)
				if p.distance_to(on_axis) < BODY_RADIUS:
					touched = true
					at = p
					break
			if touched:
				break
		if not touched:
			continue
		_trace_hit[other] = true
		var h: float = (at.y - feet.y) / s
		fighter.strike_zone = "head" if h > 1.45 else ("legs" if h < 0.85 else "torso")
		_contact = at
		_strike(_trace_dir, other)
		fighter.strike_zone = ""
		_contact = Vector3.ZERO
		trace_hits += 1
		if not fighter.sweeping:
			# The blade stops in the first body it meets.
			_tracing = false
			return


var _contact := Vector3.ZERO
var _skeleton_ref: Skeleton3D = null


## The blade is live: everyone on another team, in reach and in front, is struck.
## With `only`, the blade trace already decided: strike just that one, where it touched.
func _strike(direction: String, only: Node = null) -> void:
	if not is_instance_valid(body) or not body.is_inside_tree():
		return
	var reach: float = fighter.weapon().reach + EXTRA_REACH
	if fighter.sweeping:
		reach += 0.4
	var forward: Vector3 = facing.call()
	for other in get_tree().get_nodes_in_group(&"combatants"):
		if other == self or other.team == team or not other.fighter.is_alive():
			continue
		if only != null and other != only:
			continue
		if not is_instance_valid(other.body) or not other.body.is_inside_tree():
			continue
		var to: Vector3 = other.body.global_position - body.global_position
		to.y = 0.0
		var dist := to.length()
		if only == null:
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
			fighter.hitstop = fighter.Rules.HITSTOP_GLANCE
			other.fighter.hitstop = fighter.Rules.HITSTOP_GLANCE
			if anim:
				anim.freeze(fighter.Rules.HITSTOP_GLANCE)
		if result.outcome in ["hit", "blocked", "parried"]:
			# Steel meets: both swings hang for an instant, and the struck body recoils.
			var hs: float = fighter.Rules.hitstop_for(fighter.weapon_id, result.get("heavy", false), result.outcome)
			fighter.hitstop = hs
			other.fighter.hitstop = hs
			# The bodies freeze too, so the blade visibly stops in the target.
			if anim:
				anim.freeze(hs)
			if other.anim:
				other.anim.freeze(hs)
			if other.driver:
				other.driver.impact(to.normalized(), (1.0 if result.outcome == "hit" else 0.4) * (1.5 if result.get("heavy", false) else 1.0))
		if result.outcome in ["hit", "glanced"] and result.get("zone", "") == "head" and other.helmet:
			if other.helmet.batter(float(result.get("damage", 0.0)) + (12.0 if result.outcome == "glanced" else 0.0)):
				HitFx.spawn(body.get_parent(), other.helmet.global_position, "parried", -to)
				if team == "player":
					set("flourish", "Helm shattered!")
					set("flourish_time", Time.get_ticks_msec() / 1000.0)
		if result.outcome in ["hit", "glanced"]:
			other.last_blow = to.normalized() * (1.6 if result.get("heavy", false) else 1.0)
		if result.outcome == "blocked" and other.fighter.state == "stagger" and other.fighter.stamina <= 0.5 \
				and (result.get("heavy", false) or fighter.weapon_id in ["mace", "axe", "plank", "longsword"]):
			other.try_disarm(fighter.Rules.DISARM_ON_GUARD_BREAK, to.normalized() * 4.0)
		other.was_hit.emit(result)
		hit_landed.emit(other, result)
		if result.outcome == "hit":
			_bleed(other, to, result)
		if result.outcome in ["hit", "blocked", "parried"]:
			# Chest height for a wound; between the two for steel on steel.
			var at: Vector3 = other.body.global_position + Vector3(0, 1.25, 0) - to.normalized() * (0.25 if result.outcome == "hit" else 0.55)
			if _contact != Vector3.ZERO:
				at = _contact
			HitFx.spawn(body.get_parent(), at, result.outcome, -to)
			hits_shown += 1
		if result.outcome == "hit" and other.body.has_method("push"):
			other.body.push(to.normalized() * 1.3)


## Knocked off his feet (thrown): a full-size fighter goes limp as a ragdoll and
## gets up where he landed; a scaled one (goblin) plays the knockback clip.
## After get-up he is himself again. Research-log 2026-12-03: knock, then get-up.
var knocked_down := false
## This fighter's helmet (null if his model has none).
var helmet: Node3D = null
## The fighter holding this one in a grapple, if any.
var held_by: Node = null


func knockdown(push: Vector3, seconds := 1.8) -> void:
	if knocked_down or not fighter.is_alive():
		return
	knocked_down = true
	fighter.stagger(seconds + 0.7)
	var sim: PhysicalBoneSimulator3D = null
	if _skeleton_ref and body.get("essential") != true:
		sim = DeathRagdoll.start(_skeleton_ref, push * 0.9)
	if sim:
		if anim:
			anim.go_limp()
	elif anim:
		anim.play_full(&"knockback", seconds)
		if body.has_method("push"):
			body.push(push.normalized() * 3.0)
	get_tree().create_timer(seconds).timeout.connect(_get_up.bind(sim))


func _get_up(sim: PhysicalBoneSimulator3D) -> void:
	if not is_instance_valid(body):
		return
	if sim and is_instance_valid(sim) and fighter.is_alive():
		# Stand up where the body came to rest, not where it was thrown from.
		# Read the physical hip body itself: the skeleton's pose read here is the
		# one from before the ragdoll took over (so he used to stand up where he
		# was thrown from).
		var pb_hips: Node3D = sim.get_node_or_null("PB_DEF-hips")
		if pb_hips:
			var at: Vector3 = pb_hips.global_position
			if OS.get_cmdline_user_args().has("--trace-ragdoll"):
				print("RAGDOLL getup body %s pb_hips %s pb_local %s skel_scale %s" % [body.global_position, at, pb_hips.position, _skeleton_ref.global_transform.basis.get_scale()])
			body.global_position = Vector3(at.x, body.global_position.y, at.z)
		sim.physical_bones_stop_simulation()
		sim.active = false
		if anim:
			anim.revive()
			anim.play_full(&"Sitting_Exit", 0.7)
	knocked_down = false

