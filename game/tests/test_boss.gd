extends RefCounted
## The first boss: a moveset, red-glint blows that ignore a block, a second phase.

const Rules := preload("res://combat/combat_rules.gd")
const Boss := preload("res://combat/boss.gd")


func _wait(t, seconds: float) -> void:
	for i in int(seconds * 60.0):
		await t.physics_frame


func run(t) -> void:
	# --- the rule ---
	var through: Dictionary = Rules.resolve("longsword", "left", "mail", true, "left", 0.5, true)
	t.check(through.outcome == "hit", "an unblockable blow goes through a matching guard")
	var held: Dictionary = Rules.resolve("longsword", "left", "mail", true, "left", 0.5, false)
	t.check(held.outcome == "blocked", "an ordinary one is still blocked")

	# --- the fight ---
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	cs.shape = box
	cs.position.y = -0.5
	ground.add_child(cs)
	t.root.add_child(ground)
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	player.capture_mouse = false
	player.position = Vector3(0, 0.05, 0)
	t.root.add_child(player)
	var boss: CharacterBody3D = Boss.new()
	boss.kind = "champion"
	boss.display_name = "Sir Gaucelm the Black"
	boss.position = Vector3(0, 0.05, -6)
	t.root.add_child(boss)
	boss._rng.seed = 7
	await _wait(t, 0.3)
	var pc: Node = player.get_node("Combat")
	pc.fighter.max_health = 100000.0
	pc.fighter.health = 100000.0
	t.check(boss.is_in_group("boss") and boss.combat.fighter.weapon_id == "longsword", "the champion is a boss with a longsword")
	# Stand and take it, guard raised the whole time: only red-glint blows get through.
	pc.fighter.set_block(true, "left")
	var phase_two := [false]
	boss.phase_changed.connect(func(p: int) -> void: phase_two[0] = p == 2)
	await _wait(t, 25.0)
	var used: int = boss.moves_made.size()
	t.check(used >= 3, "he uses several different moves (%s)" % str(boss.moves_made))
	t.check(pc.fighter.health < pc.fighter.max_health, "some of them get through a raised guard")
	boss.combat.fighter.health = boss.combat.fighter.max_health * 0.4
	await _wait(t, 0.5)
	t.check(boss.phase == 2 and phase_two[0], "below half health he enters a second phase")
	var fell := [false]
	boss.defeated.connect(func() -> void: fell[0] = true)
	boss.combat.fighter.health = 1.0
	boss.combat.fighter.receive("mace", "overhead", pc.fighter)
	t.check(fell[0], "and he can be defeated")
	boss.queue_free()
	await _wait(t, 0.2)

	# --- the new foes ---
	var Enemy = load("res://combat/enemy.gd")
	pc.fighter.revive()
	pc.fighter.max_health = 1000.0
	pc.fighter.health = 1000.0
	pc.fighter.set_block(false)
	var archer: CharacterBody3D = Enemy.new()
	archer.kind = "archer"
	archer.position = Vector3(0, 0.05, -11)
	t.root.add_child(archer)
	await _wait(t, 4.0)
	t.check(pc.fighter.health < 1000.0, "an archer shoots you from range")
	t.check(archer.global_position.distance_to(player.global_position) > 6.0, "and keeps its distance")
	archer.queue_free()
	var shaman: CharacterBody3D = Enemy.new()
	shaman.kind = "shaman"
	shaman.position = Vector3(0, 0.05, -8)
	t.root.add_child(shaman)
	var before_pot: float = pc.fighter.health
	await _wait(t, 5.0)
	t.check(pc.fighter.health < before_pot, "a shaman's fire-pot burns you")
	shaman.queue_free()
	var skirm: CharacterBody3D = Enemy.new()
	skirm.kind = "skirmisher"
	skirm.position = Vector3(0, 0.05, -5.5)
	t.root.add_child(skirm)
	var leapt := [false]
	await _wait(t, 0.3)
	for i in 180:
		await t.physics_frame
		if skirm._leaping:
			leapt[0] = true
	t.check(leapt[0], "a skirmisher leaps at you")
	skirm.queue_free()

	# --- the Reed King and Rascasse the Red ---
	for spec in [["res://combat/reed_king.gd", "reed_king", ["leap", "volley", "summon"]],
			["res://combat/rascasse.gd", "rascasse", ["knives", "vanish"]]]:
		var b: CharacterBody3D = load(spec[0]).new()
		b.kind = spec[1]
		b.position = Vector3(0, 0.05, -6)
		t.root.add_child(b)
		b._rng.seed = 11
		pc.fighter.revive()
		pc.fighter.health = 1000.0
		await _wait(t, 12.0)
		t.check(b.moves_made.size() >= 2, "%s fights with a moveset (%s)" % [spec[1], str(b.moves_made)])
		# Each signature move, called up in turn, does what it should.
		for m in spec[2]:
			b._end()
			var foes_before: int = t.get_nodes_in_group("enemies").size()
			var flew := [0]
			var boss_leapt := [false]
			if m == "summon":
				b._summoned_in = 0
			b.start_move(m)
			for i in 200:
				await t.physics_frame
				flew[0] = maxi(flew[0], t.get_nodes_in_group("projectiles").size())
				if b._leaping:
					boss_leapt[0] = true
			var worked := false
			match m:
				"leap":
					worked = boss_leapt[0]
				"volley", "knives":
					worked = flew[0] > 0
				"summon":
					worked = t.get_nodes_in_group("enemies").size() > foes_before
				"vanish":
					worked = b.vanished_behind > 0
			t.check(worked, "%s: %s works" % [spec[1], m])
		b.queue_free()
		for e in t.root.get_children():
			if e is CharacterBody3D and e != player and e.has_method("leap_at"):
				e.queue_free()
		await _wait(t, 0.2)
	player.queue_free()
	ground.queue_free()
	await t.process_frame
