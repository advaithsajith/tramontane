extends RefCounted
## Realistic blows: where they land, cuts glancing off armour, leg wounds,
## blades clashing, and drag and accel.

const Rules := preload("res://combat/combat_rules.gd")
const Fighter := preload("res://combat/fighter.gd")


func _fighter(t, armour := "mail") -> Node:
	var f: Node = Fighter.new()
	f.armour_id = armour
	t.root.add_child(f)
	return f


func run(t) -> void:
	# --- bare hands are their own weapon (they used to fall back to the sword) ---
	t.check(Rules.WEAPONS.has("fists") and Rules.WEAPONS["fists"].damage < Rules.WEAPONS["arming_sword"].damage * 0.5,
		"fists are a weapon of their own, far weaker than a sword")
	t.check(Rules.WEAPONS["fists"].reach < 1.0, "and short")

	# --- zones ---
	t.check(Rules.zone("overhead") == "head" and Rules.zone("left") == "torso" and Rules.zone("right", true) == "legs",
		"overheads find the head, cuts the body, low cuts the legs")
	var head: Dictionary = Rules.resolve("arming_sword", "overhead", "cloth", false, "", 0.0, false, "head")
	var body: Dictionary = Rules.resolve("arming_sword", "overhead", "cloth", false, "", 0.0, false, "torso")
	t.check(head.damage > body.damage and head.defender_stagger > body.defender_stagger, "a blow to the head hurts more and rings longer")

	# --- glancing ---
	var skid: Dictionary = Rules.resolve("arming_sword", "left", "plate", false, "", 0.0, false, "torso", 0.1)
	t.check(skid.outcome == "glanced" and skid.damage < Rules.damage("arming_sword", "left", "plate"), "a cut skids off plate")
	var bite: Dictionary = Rules.resolve("arming_sword", "left", "plate", false, "", 0.0, false, "torso", 0.1, true)
	t.check(bite.outcome == "hit", "a heavy blow bites through")
	var poke: Dictionary = Rules.resolve("arming_sword", "thrust", "plate", false, "", 0.0, false, "torso", 0.1)
	t.check(poke.outcome == "hit", "a thrust finds the gaps; it never glances")
	var cloth: Dictionary = Rules.resolve("arming_sword", "left", "cloth", false, "", 0.0, false, "torso", 0.0)
	t.check(cloth.outcome == "hit", "nothing skids off cloth")
	Fighter.glancing = true
	var a: Node = _fighter(t)
	var plate: Node = _fighter(t, "plate")
	var glances := [0]
	plate.glanced.connect(func(_d): glances[0] += 1)
	var thrown := [0]
	a.staggered.connect(func(_s): thrown[0] += 1)
	for i in 60:
		plate.state = "idle"
		plate.health = plate.max_health
		a.state = "idle"
		plate.receive("arming_sword", "left", a)
	Fighter.glancing = false
	t.check(glances[0] > 8 and glances[0] < 45, "against plate some cuts glance and some land (%d of 60)" % glances[0])
	t.check(thrown[0] == glances[0], "every glancing blow throws the attacker's blade wide")

	# --- leg wounds ---
	var crouched: Node = _fighter(t)
	crouched.low = true
	var victim: Node = _fighter(t, "padded")
	victim.receive("arming_sword", "right", crouched)
	t.check(victim.last_zone == "legs" and victim.limp > 0.0 and victim.gait() < 1.0, "a low cut hamstrings: he limps")
	victim.tick(Rules.LIMP_TIME + 0.1)
	t.check(victim.gait() == 1.0, "and walks it off")

	# --- drag and accel ---
	var s: Node = _fighter(t)
	s.start_attack("right")
	var len0: float = s.phase_left()
	var sped: float = s.bend(-1.0)
	t.check(sped < 0.0 and s.phase_left() < len0, "accel: turning with the blow lands it sooner")
	t.near(-sped, Rules.WEAPONS["arming_sword"].windup * Rules.BEND_ACCEL, 0.001, "but only so much")
	var held: float = s.bend(5.0)
	t.check(held > 0.0 and s.phase_left() > len0, "drag: turning against it holds it back")
	s.tick(5.0)
	t.check(s.bend(1.0) == 0.0, "nothing to bend once the blow is spent")

	for f in [a, plate, crouched, victim, s]:
		f.queue_free()

	# --- blades meet: a clash ---
	var Knight := load("res://combat/enemy.gd")
	var e1: CharacterBody3D = Knight.new()
	e1.kind = "bandit"
	e1.position = Vector3(0, 0, 0)
	var e2: CharacterBody3D = Knight.new()
	e2.kind = "goblin"
	e2.position = Vector3(0, 0, -1.2)
	e2.rotation.y = PI
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	cs.shape = box
	floor_body.add_child(cs)
	floor_body.position.y = -0.5
	t.root.add_child(floor_body)
	t.root.add_child(e1)
	t.root.add_child(e2)
	await t.physics_frame
	await t.physics_frame
	e1.set_physics_process(false)
	e2.set_physics_process(false)
	var c1: Node = e1.combat
	var c2: Node = e2.combat
	c1.team = "town"
	c2.fighter.start_attack("left")
	c2.fighter._timer = 0.05
	c1.fighter.start_attack("right")
	c1._strike("right")
	t.check(c1.fighter.state == "stagger" and c2.fighter.state == "stagger" and c2.fighter.health == c2.fighter.max_health,
		"two blows meeting face to face clash: both bounce, nobody bleeds")
	e1.queue_free()
	e2.queue_free()
	floor_body.queue_free()
	await t.process_frame
