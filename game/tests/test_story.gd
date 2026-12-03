extends RefCounted
## The story: coins, bounty, quests, dialogue, the people of the ward,
## pickpocketing and guards.

const Dialogue := preload("res://story/dialogue.gd")
const Npc := preload("res://world/npc.gd")
const Interactor := preload("res://player/interactor.gd")


func _wait(t, seconds: float) -> void:
	for i in int(seconds * 60.0):
		await t.physics_frame


func _npc(t, role: String, kind: String, at: Vector3, yaw: float, purse := 0) -> CharacterBody3D:
	var n: CharacterBody3D = Npc.new()
	n.role = role
	n.kind = kind
	n.display_name = "Test " + role
	n.purse = purse
	n.position = at
	n.rotation.y = yaw
	t.root.add_child(n)
	return n


func run(t) -> void:
	var story = t.root.get_node_or_null("Story")
	t.check(story != null, "Story autoload exists")
	if story == null:
		return
	var real_path: String = story.path
	story.path = "user://test_save.json"
	story.new_game()

	# --- state ---
	t.check(story.coins == 0 and story.bounty == 0, "a new story starts poor and innocent")
	t.check(story.stage("arrival") == "report", "the first quest starts at once")
	t.check(story.objective().contains("Captain"), "the objective names the captain")
	story.add_coins(12)
	t.check(not story.spend(20) and story.coins == 12, "you cannot spend what you lack")
	t.check(story.spend(2) and story.coins == 10, "spending takes coins")
	story.add_bounty(30)
	t.check(story.pay_fine() == 10 and story.bounty == 0 and story.coins == 0, "a fine takes what you have and clears the bounty")
	t.check(story.check("stage:arrival=report") and not story.check("!stage:arrival=report"), "stage conditions")
	story.act("flag:test")
	t.check(story.check("flag:test") and story.check_all(["flag:test", "!done:arrival"]), "flag conditions")
	story.act("unflag:test")
	t.check(not story.check("flag:test"), "flags can be cleared")
	story.act("coins:+7")
	t.check(story.check("coins>=7") and not story.check("coins>=8"), "coin conditions")
	t.check(story.save(), "the story saves")
	story.coins = 0
	story.quests = {}
	t.check(story.load_file() and story.coins == 7 and story.stage("arrival") == "report", "and loads")
	story.new_game()

	# --- dialogue: the captain sets the trial ---
	var events: Array = []
	var on_event := func(e: String) -> void: events.append(e)
	story.event.connect(on_event)
	var d = Dialogue.new("res://story/dialogue/captain.json")
	t.check(d.start() and d.text().length() > 40, "the captain has something to say")
	var guard := 0
	while d.is_open() and story.stage("arrival") == "report" and guard < 8:
		var picks: Array = d.choices()
		var chosen := 0
		for i in picks.size():
			if String(picks[i].text).to_lower().contains("open"):
				chosen = i
		d.choose(chosen)
		guard += 1
	t.check(story.stage("arrival") == "trial", "talking it through sets the trial")
	t.check(events.has("arena"), "and opens the pens")
	story.on_wave_cleared(2)
	t.check(story.stage("arrival") == "trial", "two waves are not enough")
	story.on_wave_cleared(3)
	t.check(story.stage("arrival") == "return", "three waves cleared sends you back to the captain")
	d = Dialogue.new("res://story/dialogue/captain.json")
	d.start()
	t.check(story.is_done("arrival") and story.coins == 10 and story.stage("two_masters") == "listen",
		"the captain pays you and the next quest begins")

	# --- the outlaw's road: buy the roster ---
	d = Dialogue.new("res://story/dialogue/fenouil.json")
	d.start()
	var steps := 0
	while d.is_open() and story.stage("two_masters") == "listen" and steps < 8:
		var picks2: Array = d.choices()
		var chosen2 := 0
		for i in picks2.size():
			var text := String(picks2[i].text).to_lower()
			if text.contains("roster") or text.contains("want"):
				chosen2 = i
		d.choose(chosen2)
		steps += 1
	t.check(story.stage("two_masters") == "ledger", "agreeing to help Fenouil sends you for the roster")
	story.add_coins(10)
	d = Dialogue.new("res://story/dialogue/bertrand.json")
	d.start()
	var bought := false
	for s in 6:
		if not d.is_open():
			break
		var picks3: Array = d.choices()
		var chosen3 := 0
		for i in picks3.size():
			var text3 := String(picks3[i].text).to_lower()
			if text3.contains("roster") or text3.contains("fifteen"):
				chosen3 = i
		d.choose(chosen3)
		bought = story.check("flag:has_roster")
	t.check(bought and story.coins == 5, "Bertrand sells the roster for fifteen sous")
	d = Dialogue.new("res://story/dialogue/fenouil.json")
	d.start()
	t.check(story.is_done("two_masters") and story.check("flag:road_outlaw") and story.coins == 25,
		"handing it over finishes the quest on the outlaw road")
	story.event.disconnect(on_event)

	# --- people: sight ---
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	t.root.add_child(ground)
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	player.capture_mouse = false
	player.position = Vector3(0, 0.05, -5)
	t.root.add_child(player)
	var it: Node = Interactor.new()
	player.add_child(it)
	var cook := _npc(t, "commoner", "commoner", Vector3.ZERO, 0.0, 12)
	await _wait(t, 0.3)
	t.check(cook.sees(player.global_position), "someone sees a player in front of them")
	player.global_position = Vector3(0, 0.05, 5)
	await _wait(t, 0.1)
	t.check(not cook.sees(player.global_position), "but not one behind them")

	# --- pickpocketing from behind, unseen ---
	story.new_game()
	player.global_position = Vector3(0, 0.05, 1.0)
	player.set_look(0.0, 0.0)
	player._set_crouching(true)
	await _wait(t, 0.4)
	it.scan()
	t.check(it.current == cook and it.kind == "pick", "crouched behind someone, E offers their purse")
	var result := ""
	for i in 120:
		result = it.hold(1.0 / 60.0)
		if result != "":
			break
	t.check(result == "done" and story.coins == 12 and cook.purse == 0 and story.bounty == 0,
		"holding E lifts the purse unseen")

	# --- caught by a guard who is watching ---
	var miller := _npc(t, "commoner", "commoner", Vector3(4, 0.05, 0), 0.0, 8)
	# Off to one side, so the victim's own body does not hide the theft.
	var guard_npc := _npc(t, "guard", "guard", Vector3(6.5, 0.05, -3), atan2(2.5, -4.0), 0)
	player.global_position = Vector3(4, 0.05, 1.0)
	await _wait(t, 0.4)
	it.scan()
	t.check(it.current == miller and it.kind == "pick", "a second purse is in reach")
	for i in 120:
		result = it.hold(1.0 / 60.0)
		if result != "":
			break
	t.check(result == "caught" and story.bounty > 0, "a guard watching catches the thief and a bounty is set")
	await _wait(t, 0.5)
	t.check(guard_npc.is_hostile(), "the guard turns on the player")
	t.check(miller.interact_kind(player) == "", "the victim runs instead of talking")

	# --- yielding to the guard ---
	player._set_crouching(false)
	story.add_coins(100)
	player.global_position = guard_npc.global_position + Vector3(0, 0, 1.5)
	player.set_look(0.0, 0.0)
	await _wait(t, 0.1)
	it.scan()
	t.check(it.current == guard_npc and it.kind == "yield", "near an angry guard, E offers to yield")
	var owed: int = story.bounty
	var before: int = story.coins
	it.press()
	t.check(story.bounty == 0 and story.coins == before - owed, "yielding pays the fine")
	await _wait(t, 0.4)
	t.check(not guard_npc.is_hostile(), "and the guard stands down")

	# --- striking a bystander is a crime ---
	var pc: Node = player.get_node("Combat")
	player.global_position = cook.global_position + Vector3(0, 0, 1.2)
	player.set_look(0.0, 0.0)
	player.face_look()
	await _wait(t, 0.3)
	pc.fighter.revive()
	pc.attack("right")
	await _wait(t, 1.3)
	print("PROBE gaps=", pc.miss_gaps, " traced=", pc.trace_hits, " fb=", pc.fallback_hits, " reach=", pc.blade_reach(), " dist=", player.global_position.distance_to(cook.global_position))
	t.check(story.bounty > 0, "hitting a townsperson sets a bounty")

	for n in [cook, miller, guard_npc, player, ground]:
		n.queue_free()
	await _wait(t, 0.1)
	story.path = real_path
	if not story.load_file():
		story.new_game()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_save.json"))
