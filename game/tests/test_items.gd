extends RefCounted
## Weapons as things: equip, drop, take, sheathe to fists, disarm, and a
## disarmed enemy going back for a weapon.

const Enemy := preload("res://combat/enemy.gd")
const WorldWeapon := preload("res://world/world_weapon.gd")


func _wait(t, seconds: float) -> void:
	for i in int(seconds * 60.0):
		await t.physics_frame


func run(t) -> void:
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	cs.shape = box
	floor_body.add_child(cs)
	floor_body.position.y = -0.5
	t.root.add_child(floor_body)
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	player.capture_mouse = false
	t.root.add_child(player)
	await _wait(t, 0.3)
	var pc: Node = player.get_node("Combat")
	var sk: Skeleton3D = player.skeleton()

	# --- take up a plank: it's in the hand, with a blade line for the trace ---
	pc.equip("plank", false)
	var hold: Node3D = sk.get_node_or_null("WeaponInHand")
	t.check(pc.fighter.weapon_id == "plank" and hold != null, "the knight holds a plank")
	if hold and hold.has_meta(&"blade"):
		var b: Array = hold.get_meta(&"blade")
		t.check(absf((b[1] as Vector3).distance_to(b[0]) - 1.25) < 0.15, "the plank's length is traced (%.2f m)" % (b[1] as Vector3).distance_to(b[0]))

	# --- drop it: it lies in the world and the hands are empty ---
	var before: int = t.get_nodes_in_group("world_weapons").size()
	pc.drop_weapon(Vector3(1, 0, 0))
	await _wait(t, 0.2)
	t.check(pc.fighter.weapon_id == "fists" and sk.get_node_or_null("WeaponInHand") == null, "dropped: bare hands")
	t.check(t.get_nodes_in_group("world_weapons").size() == before + 1, "the plank lies in the world")
	var loose: Node = t.get_nodes_in_group("world_weapons")[-1]
	t.check(loose.interact_kind(player) == "", "not grabbed straight back (a short cooldown)")
	await _wait(t, 0.8)
	loose.global_position = player.global_position + Vector3(0, 0.3, -0.6)
	await t.physics_frame
	t.check(loose.interact_kind(player) == "take", "then E takes it")
	loose.take()
	await t.process_frame
	t.check(pc.fighter.weapon_id == "plank", "and it's back in the hand")

	# --- H: sheathe to fists, draw again ---
	pc.equip("arming_sword", false)
	pc.toggle_fists()
	t.check(pc.fighter.weapon_id == "fists" and pc.sheathed == "arming_sword", "H sheathes the sword: fists")
	pc.toggle_fists()
	t.check(pc.fighter.weapon_id == "arming_sword", "H again draws it")

	# --- disarm an enemy; he goes back for his weapon ---
	var foe: CharacterBody3D = Enemy.new()
	foe.kind = "bandit"
	foe.passive = true
	foe.position = Vector3(3, 0.05, -3)
	t.root.add_child(foe)
	await _wait(t, 0.3)
	var count0: int = t.get_nodes_in_group("world_weapons").size()
	t.check(foe.combat.try_disarm(1.0, Vector3(2, 0, 0)), "a sure disarm knocks the weapon away")
	t.check(foe.combat.fighter.weapon_id == "fists", "the enemy is bare-handed")
	t.check(t.get_nodes_in_group("world_weapons").size() == count0 + 1, "his sword lies on the ground")
	await _wait(t, 5.0)
	var wd := -1.0
	var wy := 0.0
	for w in t.get_nodes_in_group("world_weapons"):
		if w.weapon_id == "arming_sword":
			wd = Vector2(w.global_position.x - foe.global_position.x, w.global_position.z - foe.global_position.z).length()
			wy = w.global_position.y
	t.check(foe.combat.fighter.weapon_id == "arming_sword", "he picks it back up (sword %.2f m away, at height %.2f; foe state %s)" % [wd, wy, foe.combat.fighter.state])

	# --- grapple: a ready, armed foe facing you breaks the grip ---
	# (the first foe goes, or the grab rightly seizes him: he stands near with his back turned)
	foe.queue_free()
	await t.process_frame
	pc.fighter.revive()
	var g: CharacterBody3D = Enemy.new()
	g.kind = "bandit"
	g.passive = true
	t.root.add_child(g)
	g.global_position = player.global_position + Vector3(0, 0, -0.9)
	player.set_look(0.0, 0.0)
	player.face_look()
	await _wait(t, 0.3)
	g.look_at(player.global_position, Vector3.UP)
	g.rotation.x = 0.0
	await t.physics_frame
	t.check(not pc.try_grab() and pc.fighter.state == "stagger", "grabbing a ready swordsman fails: you reel")
	await _wait(t, 0.6)
	# --- staggered: the grab takes; knees hurt; X throws ---
	g.combat.fighter.stagger(1.0)
	t.check(pc.try_grab() and pc.held == g.combat, "a staggered foe is seized")
	var hp: float = g.combat.fighter.health
	pc._knee()
	pc._knee()
	t.check(g.combat.fighter.health <= hp - 2 * pc.KNEE_DAMAGE + 0.01, "clinch knees hurt him")
	var from: Vector3 = g.global_position
	pc.throw_held(Vector3(0, 0, -1))
	t.check(pc.held == null and g.combat.knocked_down, "thrown: knocked down")
	await _wait(t, 2.6)
	t.check(not g.combat.knocked_down and g.combat.fighter.is_alive(), "he gets back up")
	t.check(g.global_position.distance_to(from) > 0.8, "somewhere else (%.1f m from where he was)" % g.global_position.distance_to(from))
	g.queue_free()

	player.queue_free()
	floor_body.queue_free()
	for w in t.get_nodes_in_group("world_weapons"):
		w.queue_free()
	await t.process_frame
