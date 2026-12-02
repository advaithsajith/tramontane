extends RefCounted
## Fighting in the world: clips, the player's attacks, an enemy's AI, the arena.

const Enemy := preload("res://combat/enemy.gd")
const Arena := preload("res://arena/arena.gd")


func _floor(t) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)
	t.root.add_child(body)
	return body


func _wait(t, seconds: float) -> void:
	var frames := int(seconds * 60.0)
	for i in frames:
		await t.physics_frame


func run(t) -> void:
	var ground := _floor(t)
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	player.capture_mouse = false
	t.root.add_child(player)
	player.global_position = Vector3(0, 0.05, 0)
	await _wait(t, 0.3)

	# --- clips ---
	var ap: AnimationPlayer = player.find_children("*", "AnimationPlayer", true, false)[0]
	for clip in ["atk_left", "atk_right", "atk_overhead", "atk_thrust", "block", "knockback"]:
		t.check(ap.has_animation(clip), "the knight has the %s clip" % clip)
	# A clip that exists but holds only the rest pose plays as a T-pose.
	var skel: Skeleton3D = player.skeleton()
	for clip in ["atk_left", "atk_overhead", "block"]:
		var a: Animation = ap.get_animation(clip)
		var moved := 0
		for i in a.get_track_count():
			if a.track_get_type(i) != Animation.TYPE_ROTATION_3D:
				continue
			var bone := skel.find_bone(String(a.track_get_path(i)).get_slice(":", 1))
			if bone < 0:
				continue
			var q: Quaternion = a.rotation_track_interpolate(i, a.length * 0.4)
			if q.angle_to(skel.get_bone_rest(bone).basis.get_rotation_quaternion()) > 0.05:
				moved += 1
		t.check(moved >= 15, "%s really moves the body (%d bones away from rest)" % [clip, moved])
	var combat: Node = player.get_node_or_null("Combat")
	t.check(combat != null and combat.fighter != null, "the player has a combat node with a fighter")
	if combat == null:
		return
	t.check(player.find_children("WeaponInHand", "", true, false).size() == 1, "the player holds a drawn sword")

	# --- attacking: hits what is in front, not what is behind ---
	var front: CharacterBody3D = Enemy.new()
	front.kind = "bandit"
	front.passive = true
	front.position = Vector3(0, 0.05, -1.3)   # the player faces -Z
	t.root.add_child(front)
	var behind: CharacterBody3D = Enemy.new()
	behind.kind = "bandit"
	behind.passive = true
	behind.position = Vector3(0, 0.05, 1.3)
	t.root.add_child(behind)
	await _wait(t, 0.2)
	t.check(combat.attack("left"), "the player can attack")
	t.check(combat.fighter.state == "windup", "the attack winds up")
	await _wait(t, 1.3)
	t.check(front.combat.fighter.health < front.combat.fighter.max_health, "the enemy in front is hurt")
	t.check(behind.combat.fighter.health == behind.combat.fighter.max_health, "the enemy behind is untouched")
	t.check(combat.fighter.state == "idle", "the player is ready again after the swing")

	# --- a struck enemy is shoved a little, not thrown ---
	var shoved := absf(front.global_position.z - (-1.3))
	t.check(shoved < 0.6, "a hit shoves the enemy less than 0.6 m (moved %.2f)" % shoved)
	# --- staggers and swings stay on the spot: no clip slides the body away ---
	for clip in ["knockback", "hit_chest", "atk_thrust", "death"]:
		var ca: Animation = ap.get_animation(clip)
		var drift := 0.0
		for i in ca.get_track_count():
			if ca.track_get_type(i) != Animation.TYPE_POSITION_3D:
				continue
			var first: Vector3 = ca.track_get_key_value(i, 0)
			for k in ca.track_get_key_count(i):
				var v: Vector3 = ca.track_get_key_value(i, k)
				drift = maxf(drift, Vector2(v.x - first.x, v.z - first.z).length())
		t.check(drift < 0.02, "%s does not slide the body sideways (%.2f m)" % [clip, drift])
	# --- reach and arc are believable: too far or well off to the side is a miss ---
	var far: CharacterBody3D = Enemy.new()
	far.kind = "bandit"
	far.passive = true
	far.position = Vector3(0.2, 0.05, -2.35)
	t.root.add_child(far)
	var side: CharacterBody3D = Enemy.new()
	side.kind = "bandit"
	side.passive = true
	side.position = Vector3(1.25, 0.05, -0.55)
	t.root.add_child(side)
	await _wait(t, 0.2)
	player.set_look(0.0, 0.0)
	player.face_look()
	combat.fighter.revive()
	combat.attack("right")
	await _wait(t, 1.3)
	t.check(far.combat.fighter.health == far.combat.fighter.max_health, "an enemy 2.35 m away is out of a sword's reach")
	t.check(side.combat.fighter.health == side.combat.fighter.max_health, "an enemy well off to the side is not hit")
	far.queue_free()
	side.queue_free()
	await _wait(t, 0.1)

	# --- a landed blow is felt: a burst at the point of impact ---
	t.check(t.get_nodes_in_group("hit_fx").size() >= 1 or combat.hits_shown >= 1, "a hit throws up an impact effect")
	# --- lock-on picks the enemy in front and turns the camera to it ---
	player.set_look(0.9, 0.0)
	# (the struck enemy was shoved back, so the one behind is now the nearer)
	t.check(combat.toggle_lock() and combat.lock_target == behind.combat, "lock-on takes the nearest enemy")
	await _wait(t, 0.6)
	var to_front: Vector3 = (behind.global_position - player.global_position).normalized()
	var look: Vector3 = -player.camera.global_transform.basis.z
	t.check(Vector2(look.x, look.z).normalized().dot(Vector2(to_front.x, to_front.z).normalized()) > 0.95,
		"the camera swings round to the locked enemy")
	combat.toggle_lock()
	t.check(combat.lock_target == null, "lock-on toggles off")
	# --- dodge ---
	Input.action_press(&"dodge")
	await _wait(t, 0.05)
	Input.action_release(&"dodge")
	t.check(combat.fighter.state == "dodge", "the dodge button rolls")
	await _wait(t, 1.0)

	# --- blood stays on armour, and fury builds ---
	t.check(front.combat.gore != null and front.combat.gore.splat_count > 0, "a wound leaves blood on the victim")
	t.check(combat.fighter.rage > 0.0, "landing a blow builds fury")

	# --- a killing blow in full fury is a finisher: off comes the head ---
	var doomed: CharacterBody3D = Enemy.new()
	doomed.kind = "bandit"
	doomed.passive = true
	# Clear of the others: the knight steps aside and the doomed man faces him.
	player.global_position = Vector3(6, 0.05, 6)
	player.velocity = Vector3.ZERO
	doomed.position = Vector3(6, 0.05, 4.7)
	t.root.add_child(doomed)
	await _wait(t, 0.3)
	combat.fighter.revive()
	combat.fighter.rage = 100.0
	doomed.combat.fighter.health = 1.0
	player.set_look(0.0, 0.0)
	player.face_look()
	combat.attack("overhead")
	await _wait(t, 1.4)
	t.check(not doomed.combat.fighter.is_alive(), "the blow kills")
	t.check(combat.last_finisher == "behead", "it is a beheading (%s)" % combat.last_finisher)
	var heads: Array = t.root.find_children("Head", "RigidBody3D", true, false)
	t.check(heads.size() >= 1, "the head flies free")
	var hood_hidden := true
	for m in doomed.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).to_lower() in ["hood", "helm", "mask"] and m.visible:
			hood_hidden = false
	t.check(hood_hidden, "and is gone from the body")
	t.check(combat.fighter.rage == 0.0, "the finisher spends the fury")
	for hd in heads:
		hd.queue_free()
	doomed.queue_free()

	# --- every blow its own arc: a left slash travels right to left across the body ---
	t.check(combat.driver != null, "the knight's arm is driven through each blow")
	if combat.driver:
		var drv: SkeletonModifier3D = combat.driver
		var skel2: Skeleton3D = player.skeleton()
		var hand_bone := skel2.find_bone("DEF-hand.R")
		var seen: Array = []
		var probe := func() -> void:
			seen.append([combat.fighter.state, skel2.get_bone_global_pose(hand_bone).origin, drv.hand_target])
		drv.modification_processed.connect(probe)
		combat.fighter.revive()
		# The code-driven arcs are the first-person view's; third person plays authored swings.
		player.set_view("first")
		player.set_look(0.0, 0.0)
		player.face_look()
		await _wait(t, 0.2)
		combat.attack("left")
		await _wait(t, 1.4)
		drv.modification_processed.disconnect(probe)
		player.set_view("third")
		var f: Dictionary = drv._frame()
		var first_x := INF
		var last_x := -INF
		var reached := INF
		for s in seen:
			if s[0] == "windup" and first_x == INF:
				first_x = 0.0
			if s[0] == "release":
				var x: float = (s[1] as Vector3).dot(f.r)
				if last_x == -INF:
					first_x = x
				last_x = x
				reached = minf(reached, (s[1] as Vector3).distance_to(s[2]))
		t.check(first_x - last_x > 0.4, "the left slash sweeps the hand leftward (%.2f m)" % (first_x - last_x))
		t.check(reached < 0.15, "the hand really reaches the arc (closest %.2f m)" % reached)

	# --- beheaded, then back on his feet: the head comes back ---
	var helm_meshes: Array = []
	for m in player.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).to_lower() in ["helm", "coif"]:
			helm_meshes.append(m)
	if not helm_meshes.is_empty() and combat.gore:
		combat.gore.behead(Vector3.FORWARD)
		t.check(not helm_meshes[0].visible, "a beheading takes the knight's helm and head")
		combat.revive()
		var all_back := true
		for m in helm_meshes:
			all_back = all_back and m.visible
		t.check(all_back, "reviving gives the knight his head back (no more headless knight)")

	# --- input ---
	Input.action_press(&"attack")
	await _wait(t, 0.1)
	Input.action_release(&"attack")
	t.check(combat.fighter.state == "windup", "the attack button starts a swing")
	await _wait(t, 1.3)
	Input.action_press(&"block")
	await _wait(t, 0.15)
	t.check(combat.fighter.state == "block", "holding block raises the guard")
	Input.action_release(&"block")
	await _wait(t, 0.15)
	t.check(combat.fighter.state == "idle", "releasing block lowers it")
	front.queue_free()
	behind.queue_free()
	await _wait(t, 0.1)

	# --- an enemy closes in and hurts a player who does nothing ---
	var foe: CharacterBody3D = Enemy.new()
	foe.kind = "bandit"
	foe.position = Vector3(0, 0.05, -7.0)
	t.root.add_child(foe)
	var start_health: float = combat.fighter.health
	await _wait(t, 7.0)
	var gap := (foe.global_position - player.global_position).length()
	t.check(gap < 2.6, "the enemy walks up to the player (gap %.2f m)" % gap)
	# While it winds up at you, the screen shows which side to guard.
	var saw_threat := [false]
	for i in 240:
		await t.physics_frame
		if combat.threat_direction != "":
			saw_threat[0] = true
	t.check(saw_threat[0], "an incoming blow is shown before it lands")
	t.check(combat.fighter.health < start_health, "and lands at least one blow")

	# --- killing it ---
	foe.combat.fighter.health = 1.0
	foe.combat.fighter.receive("mace", "overhead", combat.fighter)
	t.check(not foe.combat.fighter.is_alive(), "an enemy can be killed")
	await _wait(t, 0.2)
	t.check(not foe.is_in_group("combatants_alive"), "the dead leave the fight")
	foe.queue_free()

	# --- the arena ---
	var arena: Node = Arena.new()
	t.root.add_child(arena)
	arena.spawn_points = [Vector3(6, 0.05, -6), Vector3(-6, 0.05, -6), Vector3(0, 0.05, -9)]
	t.check(arena.wave == 0 and not arena.running, "the arena starts idle")
	arena.start()
	await _wait(t, 0.2)
	t.check(arena.running and arena.wave == 1, "starting begins wave 1")
	var alive: int = arena.enemies_alive()
	t.check(alive >= 2, "wave 1 spawns enemies (got %d)" % alive)
	for e in arena.enemies():
		e.combat.fighter.health = 1.0
		e.combat.fighter.receive("mace", "overhead", combat.fighter)
	await _wait(t, arena.wave_pause + 0.5)
	t.check(arena.wave == 2, "clearing a wave starts the next")
	t.check(arena.enemies_alive() > alive - 1, "wave 2 is at least as large")
	# The player dies: the arena stops and can be restarted.
	combat.fighter.health = 1.0
	combat.fighter.receive("mace", "overhead", null)
	await _wait(t, 0.3)
	t.check(not arena.running, "the arena stops when the player falls")
	# The dead do not walk.
	var died_at: Vector3 = player.global_position
	Input.action_press(&"move_forward")
	Input.action_press(&"jump")
	await _wait(t, 1.0)
	Input.action_release(&"move_forward")
	Input.action_release(&"jump")
	t.check(player.global_position.distance_to(died_at) < 0.2, "a dead player cannot move (moved %.2f m)" % player.global_position.distance_to(died_at))
	arena.start()
	await _wait(t, 0.2)
	t.check(arena.running and arena.wave == 1 and combat.fighter.is_alive() and combat.fighter.health == combat.fighter.max_health,
		"restarting revives the player at wave 1")
	arena.stop()
	arena.queue_free()
	player.queue_free()
	ground.queue_free()
	await _wait(t, 0.1)
