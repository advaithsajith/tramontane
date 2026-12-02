extends RefCounted
## The outlaw's life: hold-ups, witnesses running for the guard, the hue and
## cry and losing it, alms buying silence, burglary and the fence.

const Terrain := preload("res://world/terrain.gd")
const Npc := preload("res://world/npc.gd")
const Outlaw := preload("res://world/outlaw.gd")
const Lock := preload("res://world/house_lock.gd")
const Dialogue := preload("res://story/dialogue.gd")


func _wait(t, seconds: float) -> void:
	for i in int(seconds * 60.0):
		await t.physics_frame


func _npc(t, kind: String, role: String, at: Vector3, yaw := 0.0) -> CharacterBody3D:
	var n: CharacterBody3D = Npc.new()
	n.kind = kind
	n.role = role
	n.display_name = role
	n.position = at
	n.rotation.y = yaw
	t.root.add_child(n)
	return n


func run(t) -> void:
	var story = t.root.get_node("Story")
	var real_path: String = story.path
	story.path = "user://test_outlaw.json"
	story.new_game()
	var clock = t.root.get_node("Clock")
	clock.running = false
	clock.set_hour(12.0)
	var land: Node3D = Terrain.new()
	t.root.add_child(land)
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	player.capture_mouse = false
	player.position = Vector3(Terrain.road_x(120.0), Terrain.height_at(Terrain.road_x(120.0), 120.0) + 0.2, 120.0)
	t.root.add_child(player)
	var pc: Node = player.get_node("Combat")
	pc.fighter.max_health = 100000.0
	pc.fighter.health = 100000.0
	var hud := CanvasLayer.new()
	hud.add_to_group("hud")
	hud.set_script(load("res://ui/hud.gd"))
	t.root.add_child(hud)
	var outlaw: Node = Outlaw.new()
	outlaw._caravan_timer = 9999.0
	t.root.add_child(outlaw)
	await _wait(t, 0.3)

	# --- a merchant on the road, held up at sword point ---
	outlaw.spawn_caravan(126.0)
	await _wait(t, 0.4)
	var m: Node = outlaw.caravan[0]
	t.check(outlaw.caravan.size() >= 2 and m.merchant, "a merchant comes up the road with a hired sword")
	m.global_position = player.global_position + Vector3(0, 0, -1.6)
	t.check(m.interact_kind(player) != "holdup", "with sword lowered he is just a traveller")
	pc.fighter.state = "block"
	t.check(m.interact_kind(player) == "holdup", "sword raised: \"your purse or your life\"")
	var purse: int = m.purse
	var cargo: int = m.cargo
	var before: int = story.coins
	var guard_post := _npc(t, "guard", "guard", Vector3(Terrain.road_x(60.0), 0.0, 60.0))
	guard_post.global_position.y = Terrain.height_at(guard_post.global_position.x, 60.0) + 0.1
	var ia: Node = player.get_node_or_null("Interactor")
	if ia == null:
		ia = load("res://player/interactor.gd").new()
		player.add_child(ia)
		await t.physics_frame
	ia.current = m
	ia.kind = "holdup"
	ia.press()
	pc.fighter.state = "idle"
	t.check(story.coins == before + purse and story.goods == cargo, "he hands over purse and goods")
	var sword_turned := false
	for n in outlaw.caravan:
		if n != m and n.force_hostile:
			sword_turned = true
	t.check(sword_turned, "his hired swords draw on you")
	await _wait(t, 0.2)
	t.check(story.heat == 0 and m.report_to == guard_post, "no guard saw: the merchant runs to fetch one")
	# He reaches the guard: the hue and cry is up.
	await _wait(t, 4.5)
	m.global_position = guard_post.global_position + Vector3(0, 0, 1.5)
	await _wait(t, 0.3)
	t.check(story.heat >= 1, "the merchant reports you: hue and cry (%d)" % story.heat)
	for n in outlaw.caravan:
		if is_instance_valid(n):
			n.queue_free()

	# --- a guard sees a crime: straight up; the hunt grows with the heat ---
	story.heat = 0
	var watcher := _npc(t, "guard", "guard", player.global_position + Vector3(0, 0, -5), 0.0)
	watcher.look_at(player.global_position, Vector3.UP)
	await _wait(t, 0.2)
	t.check(watcher.sees(player.global_position), "a guard is watching")
	story.add_bounty(200)
	await _wait(t, 0.1)
	t.check(story.heat >= 3, "a bloody crime in a guard's sight: three diamonds or more (%d)" % story.heat)
	await _wait(t, 0.5)
	t.check(outlaw.hunters.size() >= 3, "a search party comes from the gate (%d)" % outlaw.hunters.size())
	var has_xbow := false
	for h in outlaw.hunters:
		if h.kind == "archer":
			has_xbow = true
	t.check(has_xbow, "crossbowmen among them")

	# --- losing them: out of sight, far from where you were seen ---
	watcher.queue_free()
	for h in outlaw.hunters:
		h.global_position = Vector3(0, 0, 25)
	# Well outside the search (62 m at four diamonds).
	player.global_position = Vector3(Terrain.road_x(150.0) + 75.0, 0, 150.0)
	player.global_position.y = Terrain.height_at(player.global_position.x, 150.0) + 0.3
	var waited := 0.0
	while story.heat > 0 and waited < 60.0:
		await _wait(t, 1.0)
		waited += 1.0
	t.check(story.heat == 0, "unseen and far away, the hue and cry dies down (%.0f s)" % waited)
	t.check(story.bounty > 0, "but the fine stays on your head")
	await _wait(t, 0.2)
	for h in t.root.get_children():
		if h is Npc and h.hunter:
			t.check(false, "hunters are stood down")
			break

	# --- alms: the poor stop reporting you ---
	story.coins = 50
	var d = Dialogue.new("res://story/dialogue/commoner.json")
	d.start()
	d.choose(0)
	t.check(story.renown == 1 and story.coins == 40, "ten sous in alms")
	story.renown = 12
	var gossip := _npc(t, "commoner", "commoner", player.global_position + Vector3(0, 0, -4))
	gossip.look_at(player.global_position, Vector3.UP)
	gossip.rotation.x = 0.0
	var gp := _npc(t, "guard", "guard", player.global_position + Vector3(40, 0, 0), PI)
	await _wait(t, 0.2)
	story.add_bounty(25)
	await _wait(t, 0.1)
	t.check(gossip.report_to == null, "a townsman who loves you saw nothing")
	gossip.queue_free()
	gp.queue_free()

	# --- burglary and the fence ---
	story.picks = 3
	story.goods = 0
	clock.set_hour(1.0)
	var lock: Node3D = Lock.new()
	lock.house_id = "test_house"
	t.root.add_child(lock)
	lock.global_position = player.global_position + Vector3(0, 1.0, -1.0)
	await t.physics_frame
	t.check(lock.interact_kind(player) == "lock", "a door to pick")
	var results := {}
	for i in 30:
		story.flags.erase("looted:test_house")
		lock._rng.seed = i * 7919
		results[lock.burgle()] = true
	t.check(results.has("done") and results.has("broke"), "locks give, and picks snap")
	story.flags["looted:test_house"] = clock.day
	t.check(lock.interact_kind(player) == "", "a robbed house has nothing left tonight")
	t.check(story.goods > 0, "you carry stolen goods")
	var goods: int = story.goods
	var coins: int = story.coins
	var f = Dialogue.new("res://story/dialogue/fence.json")
	f.start()
	t.check(f.node_id == "offer", "the fence wants to see what you have")
	f.choose(0)
	t.check(story.goods == 0 and story.coins == coins + goods, "she buys it all")
	lock.queue_free()

	player.queue_free()
	outlaw.queue_free()
	hud.queue_free()
	land.queue_free()
	await t.process_frame
	clock.running = true
	story.path = real_path
	story.load_file()
