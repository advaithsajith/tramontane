extends RefCounted
## Helmets (guard, shatter, off in a fury, put back on, taken from the dead) and
## buying gear from Ponç the armourer.

const Enemy := preload("res://combat/enemy.gd")
const Dialogue := preload("res://story/dialogue.gd")


func _wait(t, seconds: float) -> void:
	for i in int(seconds * 60.0):
		await t.physics_frame


func run(t) -> void:
	var story = t.root.get_node("Story")
	var real_path: String = story.path
	story.path = "user://test_gear.json"
	story.new_game()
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
	var h: Node = pc.helmet

	# --- the helmet guards the head until it shatters ---
	t.check(h != null and h.wearing and pc.fighter.head_armour == "plate", "the knight wears a helm that guards his head")
	var broke := false
	for i in 10:
		if h.batter(14.0):
			broke = true
			break
	t.check(broke and not h.wearing and pc.fighter.head_armour == "cloth", "head blows batter it until it shatters")
	h.put_on()

	# --- T: off in a fury; it lies on the ground; E puts it back on ---
	pc.fighter.rage = 0.0
	var items0: int = t.get_nodes_in_group("world_weapons").size()
	t.check(pc.helm_off() and not h.wearing and pc.fighter.rage >= 100.0, "T: helm off, full fury")
	await _wait(t, 0.3)
	t.check(t.get_nodes_in_group("world_weapons").size() == items0 + 1, "the helmet lies on the ground")
	var item: Node = t.get_nodes_in_group("world_weapons")[-1]
	await _wait(t, 0.8)
	item.take()
	t.check(h.wearing, "E puts it back on")

	# --- a dead knight's helmet can be taken ---
	var k: CharacterBody3D = Enemy.new()
	k.kind = "knight"
	k.passive = true
	t.root.add_child(k)
	k.global_position = player.global_position + Vector3(0, 0, -1.2)
	await _wait(t, 0.3)
	var kh: Node = k.combat.helmet
	t.check(kh != null and kh.wearing, "an enemy knight wears a helm")
	h.take_off(false)
	k.combat.fighter.health = 0.0
	k.combat.fighter.state = "dead"
	k.combat.fighter.died.emit()
	await _wait(t, 0.3)
	t.check(kh.interact_kind(player) == "steal", "E on the dead knight: take his helmet")
	kh.steal()
	t.check(h.wearing and not kh.wearing, "his helm is yours now")

	# --- buying from Ponç the armourer ---
	story.coins = 200
	var d = Dialogue.new("res://story/dialogue/armourer.json")
	d.start()
	d.choose(0)   # weapons
	var texts: Array = []
	for c in d.choices():
		texts.append(String(c.text))
	t.check(texts.size() == 6, "he shows his weapons (%d choices)" % texts.size())
	story.act("buy:weapon:longsword:140")
	await _wait(t, 0.1)
	t.check(story.coins == 60 and pc.fighter.weapon_id == "longsword", "a longsword for 140 sous, in hand")
	var d2 = Dialogue.new("res://story/dialogue/armourer.json")
	d2.start()
	d2.choose(1)  # armour
	var afford: Array = []
	for c in d2.choices():
		afford.append(String(c.text))
	t.check(afford.size() == 2, "with 60 sous only the gambeson is offered (plus Back): %s" % str(afford))
	story.act("buy:armour:padded:40")
	await _wait(t, 0.1)
	t.check(pc.fighter.armour_id == "padded" and story.flags.get("gear_armour") == "padded", "the gambeson is worn, and kept in the save")

	k.queue_free()
	player.queue_free()
	floor_body.queue_free()
	for w in t.get_nodes_in_group("world_weapons"):
		w.queue_free()
	await t.process_frame
	story.path = real_path
	story.load_file()
