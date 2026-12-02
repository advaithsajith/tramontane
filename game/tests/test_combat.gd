extends RefCounted
## Combat rules and the fighter state machine, with time driven by hand.

const Rules := preload("res://combat/combat_rules.gd")
const Fighter := preload("res://combat/fighter.gd")


func _fighter(weapon := "arming_sword", armour := "mail") -> Node:
	var f: Node = Fighter.new()
	f.weapon_id = weapon
	f.armour_id = armour
	f.auto_process = false
	return f


func run(t) -> void:
	# --- data ---
	t.check(Rules.DIRECTIONS == ["left", "right", "overhead", "thrust"], "four attack directions")
	for w in ["arming_sword", "axe", "mace", "spear", "goblin_blade"]:
		t.check(Rules.WEAPONS.has(w), "weapon %s is defined" % w)
	t.check(Rules.direction_from_motion(Vector2(-30, 2)) == "left", "mouse moving left picks a left swing")
	t.check(Rules.direction_from_motion(Vector2(40, -3)) == "right", "mouse moving right picks a right swing")
	t.check(Rules.direction_from_motion(Vector2(3, -30)) == "overhead", "mouse moving up picks an overhead")
	t.check(Rules.direction_from_motion(Vector2(2, 35)) == "thrust", "mouse moving down picks a thrust")
	t.check(Rules.direction_from_motion(Vector2(0.2, 0.1), "right") == "right", "tiny motion keeps the last direction")

	# --- damage against armour ---
	var cut_mail: float = Rules.damage("arming_sword", "left", "mail")
	var cut_cloth: float = Rules.damage("arming_sword", "left", "cloth")
	var crush_mail: float = Rules.damage("mace", "overhead", "mail")
	t.check(cut_cloth > cut_mail * 1.5, "a sword cut does far more to cloth than to mail")
	t.check(crush_mail > cut_mail, "a mace beats a sword cut against mail")
	t.check(Rules.damage("arming_sword", "thrust", "mail") > cut_mail, "a thrust pierces mail better than a cut")

	# --- resolving a hit ---
	var open: Dictionary = Rules.resolve("arming_sword", "left", "mail", false, "", 0.0)
	t.check(open.outcome == "hit" and open.damage > 0.0, "an unguarded target is hit")
	var wrong: Dictionary = Rules.resolve("arming_sword", "left", "mail", true, "overhead", 0.5)
	t.check(wrong.outcome == "hit", "a block in the wrong direction does not stop the blow")
	var held: Dictionary = Rules.resolve("arming_sword", "left", "mail", true, "left", 0.5)
	t.check(held.outcome == "blocked" and held.damage == 0.0 and held.defender_stamina > 0.0,
		"a matching block stops the blow and costs the defender stamina")
	var parry: Dictionary = Rules.resolve("arming_sword", "left", "mail", true, "left", 0.08)
	t.check(parry.outcome == "parried" and parry.attacker_stagger > 0.0 and parry.defender_stamina == 0.0,
		"a block raised at the last moment parries and staggers the attacker")

	# --- the fighter: attack timing ---
	var a := _fighter()
	t.root.add_child(a)
	var released := [""]
	a.released.connect(func(dir): released[0] = dir)
	t.check(a.state == "idle" and a.health == a.max_health and a.stamina == a.max_stamina, "a fighter starts ready")
	t.check(a.start_attack("left"), "an attack can start from idle")
	t.check(a.state == "windup" and not a.is_striking(), "the attack begins with a wind-up that cannot hit")
	t.check(not a.start_attack("right"), "a second attack cannot start mid-swing")
	var w: Dictionary = Rules.WEAPONS["arming_sword"]
	a.tick(w.windup + 0.01)
	t.check(a.state == "release" and a.is_striking() and released[0] == "left", "after the wind-up the blade is live")
	a.tick(w.release + 0.01)
	t.check(a.state == "recover" and not a.is_striking(), "then it recovers and cannot hit")
	a.tick(w.recover + 0.01)
	t.check(a.state == "idle", "and returns to idle")
	t.check(a.stamina < a.max_stamina, "attacking costs stamina")
	var after_attack: float = a.stamina
	a.tick(3.0)
	t.check(a.stamina > after_attack, "stamina comes back with rest")

	# --- out of stamina ---
	a.stamina = 1.0
	t.check(not a.start_attack("left"), "no attack without the stamina for it")
	a.stamina = a.max_stamina

	# --- taking a hit, blocking, parrying, dying ---
	var d := _fighter()
	t.root.add_child(d)
	var hurt := [0.0]
	d.damaged.connect(func(amount, _dir): hurt[0] += amount)
	var r1: Dictionary = d.receive("arming_sword", "left", a)
	t.check(r1.outcome == "hit" and d.health < d.max_health and hurt[0] > 0.0 and d.state == "stagger",
		"an open fighter is hurt and staggers")
	d.tick(1.0)
	d.set_block(true, "left")
	d.tick(0.5)
	var r2: Dictionary = d.receive("arming_sword", "left", a)
	t.check(r2.outcome == "blocked" and d.state == "block", "a held matching block stops the blow")
	d.set_block(false)
	d.set_block(true, "right")
	a.tick(5.0)
	a.start_attack("right")
	a.tick(w.windup + 0.01)
	var r3: Dictionary = d.receive("arming_sword", "right", a)
	t.check(r3.outcome == "parried" and a.state == "stagger", "a fresh block parries and the attacker staggers")
	d.set_block(false)
	var died := [false]
	d.died.connect(func(): died[0] = true)
	d.health = 1.0
	d.tick(1.0)
	d.receive("mace", "overhead", a)
	t.check(d.state == "dead" and died[0] and d.health == 0.0, "a fatal blow kills")
	t.check(not d.start_attack("left"), "the dead do not attack")
	t.check(d.receive("mace", "overhead", a).outcome == "ignored", "the dead are not hit again")
	# --- heavy, combo, feint, riposte, kick, hitstop ---
	var h := _fighter()
	var k := _fighter()
	t.root.add_child(h)
	t.root.add_child(k)
	var w2: Dictionary = Rules.WEAPONS["arming_sword"]
	t.check(h.start_attack("overhead", true) and h.heavy, "a charged heavy blow can start")
	t.near(h.phase_length(), w2.windup * Rules.HEAVY_WINDUP, 0.001, "a heavy winds up longer")
	h.tick(h.phase_length() + 0.01)
	var heavy_hit: Dictionary = k.receive("arming_sword", "overhead", h)
	var light_dmg: float = Rules.damage("arming_sword", "overhead", "mail")
	t.near(heavy_hit.damage, light_dmg * Rules.HEAVY_DAMAGE * Rules.ZONE_SCALE["head"], 0.01, "and lands harder (an overhead finds the head)")
	h.tick(w2.release + 0.01)
	t.check(h.state == "recover", "the heavy recovers")
	h.tick(0.05)
	t.check(h.start_attack("left") and h.combo, "attacking early in the recovery chains a combo")
	t.near(h.phase_length(), w2.windup * Rules.COMBO_WINDUP, 0.001, "a combo winds up faster")
	var before_charge: float = h.phase_left()
	t.check(h.charge() and h.heavy and h.phase_left() > before_charge, "holding the button turns a blow into a heavy")
	t.check(h.feint() and h.state == "idle", "a wind-up can be feinted")
	h.tick(5.0)
	k.revive()
	k.set_block(true, "right")
	h.start_attack("right")
	h.tick(w2.windup + 0.01)
	var pr: Dictionary = k.receive("arming_sword", "right", h)
	t.check(pr.outcome == "parried" and k.riposte_window > 0.0, "a parry opens a riposte")
	k.set_block(false)
	t.check(k.start_attack("thrust") and k.riposte, "attacking straight after is a riposte")
	t.near(k.phase_length(), w2.windup * Rules.RIPOSTE_WINDUP, 0.001, "and comes fast")
	k.tick(5.0)
	h.revive()
	h.set_block(true, "left")
	h.tick(0.5)
	t.check(k.start_kick(), "a kick can start")
	k.tick(Rules.KICK_WINDUP + 0.01)
	var kicked: String = h.receive_kick(k)
	t.check(kicked == "guard_broken" and h.state == "stagger", "a kick breaks a raised guard")
	h.tick(5.0)
	k.tick(5.0)
	h.start_attack("left")
	h.hitstop = Rules.HITSTOP
	var before_t: float = h.phase_left()
	h.tick(0.05)
	t.near(h.phase_left(), before_t, 0.0001, "during hit-stop the swing holds still")
	h.queue_free()
	k.queue_free()

	# --- dodging ---
	var r := _fighter()
	t.root.add_child(r)
	var before_dodge: float = r.stamina
	t.check(r.start_dodge(), "a ready fighter can dodge")
	t.check(r.state == "dodge" and r.stamina < before_dodge, "dodging costs stamina")
	t.check(r.receive("mace", "overhead", a).outcome == "dodged" and r.health == r.max_health,
		"a blow during the roll misses")
	t.check(not r.start_attack("left") and not r.start_dodge(), "no attack or second dodge mid-roll")
	r.tick(Rules.DODGE_TIME + 0.01)
	t.check(r.state == "idle", "the roll ends")
	t.check(r.receive("arming_sword", "left", a).outcome == "hit", "after the roll a blow lands again")
	r.tick(2.0)
	r.stamina = 2.0
	t.check(not r.start_dodge(), "no dodge without the stamina for it")
	r.queue_free()
	a.queue_free()
	d.queue_free()
