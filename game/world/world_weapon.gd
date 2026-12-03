extends RigidBody3D
## A weapon lying in the world: dropped by a disarmed or dead fighter, or junk
## left about (a plank). Anyone can pick it up: the player with E, an unarmed
## enemy by walking over to it. Kicking it sends it skidding.
##
## Godot docs (RigidBody3D, research-log 2026-12-03): a plain rigid body while
## loose; picked up, it is freed and the fighter's hand shows its own copy.

const WeaponVisual := preload("res://combat/weapon_visual.gd")

var weapon_id := "plank"
## Seconds before it can be picked up again (so a disarm doesn't hand it straight back).
var cooldown := 0.0


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"world_weapons")
	# Loose items get their own layer (16): they land on the ground and on props,
	# but people walk over them. On the props layer a plank or a dropped sword lying
	# flat was a wall that a disarmed man couldn't cross to fetch his weapon.
	collision_layer = 16
	collision_mask = 1 | 4
	mass = 2.0 if weapon_id == "plank" else 1.4
	var model := WeaponVisual.loose_model(weapon_id)
	if model:
		add_child(model)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.12, 0.06, WeaponVisual.length_of(weapon_id))
	cs.shape = box
	add_child(cs)


func _physics_process(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)


func display_name() -> String:
	return {"helmet": "helmet", "plank": "plank", "arming_sword": "sword", "longsword": "longsword", "axe": "axe",
		"mace": "mace", "goblin_blade": "goblin blade", "spear": "spear"}.get(weapon_id, weapon_id)


func interact_kind(p: Node3D) -> String:
	if cooldown > 0.0:
		return ""
	return "take" if global_position.distance_to(p.global_position) < 2.0 else ""


func interact_label(_kind: String) -> String:
	if weapon_id == "helmet":
		return "E   Put on the helmet"
	return "E   Take the %s" % display_name()


## The player takes it: whatever they were holding drops in its place.
func take() -> void:
	var p := get_tree().get_first_node_in_group(&"player")
	var pc: Node = p.get_node_or_null("Combat") if p else null
	if pc == null:
		return
	if weapon_id == "helmet":
		var h: Node = pc.helmet
		if h == null:
			return
		if h.wearing:
			h.take_off(true)
		h.put_on(float(get_meta(&"helmet_hp", h.MAX_HP)))
		queue_free()
		return
	pc.equip(weapon_id)
	queue_free()


## Thrown out of a fighter's hand (or kicked): `at` world position, `push` impulse.
static func spawn(parent: Node, id: String, at: Vector3, push: Vector3) -> RigidBody3D:
	var w: RigidBody3D = load("res://world/world_weapon.gd").new()
	w.weapon_id = id
	w.cooldown = 0.6
	parent.add_child(w)
	w.global_position = at
	w.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.4, 0.4))
	w.apply_central_impulse(push)
	w.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.6)
	return w
