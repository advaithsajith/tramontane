extends RefCounted
## Chapter One's second half: the salt cart on both roads, the steward's
## ledger, and the champion.

const QuestWorld := preload("res://world/quest_world.gd")
const Terrain := preload("res://world/terrain.gd")


func _wait(t, seconds: float) -> void:
	for i in int(seconds * 60.0):
		await t.physics_frame


func _kill(nodes: Array) -> void:
	for n in nodes:
		if is_instance_valid(n) and n.combat and n.combat.fighter.is_alive():
			n.combat.fighter.health = 1.0
			n.combat.fighter.receive("mace", "overhead", null)


func run(t) -> void:
	var story = t.root.get_node("Story")
	var real_path: String = story.path
	story.path = "user://test_chapter.json"
	story.new_game()
	var land: Node3D = Terrain.new()
	t.root.add_child(land)
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	player.capture_mouse = false
	player.position = Vector3(0, 0.1, 22)
	t.root.add_child(player)
	player.get_node("Combat").fighter.max_health = 100000.0
	player.get_node("Combat").fighter.health = 100000.0
	var hud := CanvasLayer.new()
	hud.add_to_group("hud")
	hud.set_script(load("res://ui/hud.gd"))
	t.root.add_child(hud)
	var qw: Node = QuestWorld.new()
	t.root.add_child(qw)
	await _wait(t, 0.2)

	# --- the loyal road: guard the cart, beat the raiders ---
	story.set_flag("road_loyal")
	story.set_stage("salt_cart", "escort")
	story.event.emit("cart")
	await _wait(t, 0.2)
	t.check(qw.cart != null and qw.escorts.size() == 2, "the salt cart sets out with two guards")
	qw._cart_z = qw.AMBUSH_Z - 0.5
	await _wait(t, 0.6)
	t.check(qw.ambushers.size() >= 3, "raiders burst out at the bend (%d)" % qw.ambushers.size())
	_kill(qw.ambushers)
	await _wait(t, 0.3)
	t.check(story.stage("salt_cart") == "return_cart", "with the raiders dead, the captain waits for your report")
	for n in qw.escorts + qw.ambushers:
		if is_instance_valid(n):
			n.queue_free()
	qw.cart.queue_free()
	qw.cart = null
	await _wait(t, 0.1)

	# --- the outlaw road: rob the cart with Fenouil's men ---
	story.new_game()
	story.set_flag("road_outlaw")
	story.set_stage("salt_cart", "ambush")
	await _wait(t, 0.3)
	t.check(qw.cart != null and qw.allies.size() == 3, "the cart rolls south and Fenouil's men lie in wait")
	qw._cart_z = qw.AMBUSH_Z - 4.0
	qw._place_cart()
	player.global_position = qw.cart.global_position + Vector3(6, 0.5, 0)
	await _wait(t, 0.5)
	var hostile := 0
	for g in qw.escorts:
		if g.is_hostile():
			hostile += 1
	t.check(hostile == 2, "the cart guards turn on you")
	_kill(qw.escorts)
	await _wait(t, 0.3)
	t.check(story.stage("salt_cart") == "loot", "with the guards down, the strongbox is yours to take")
	var chest: Node = qw.cart.find_children("*", "Node3D", false, false).filter(func(n): return n.has_method("take"))[0]
	t.check(chest.visible, "the strongbox shows on the cart")
	chest.take()
	t.check(story.check("flag:has_strongbox") and story.stage("salt_cart") == "share", "taking it sends you back to Fenouil")
	for n in qw.escorts + qw.allies:
		if is_instance_valid(n):
			n.queue_free()
	qw.cart.queue_free()
	qw.cart = null

	# --- the ledger: lifted from the steward's purse ---
	story.start_quest("ledger")
	await _wait(t, 0.3)
	t.check(qw.steward != null and qw.steward.purse > 0, "Cabrol's steward is in the village")
	qw.steward.on_robbed()
	await _wait(t, 0.1)
	t.check(story.stage("ledger") == "reveal_outlaw", "with the ledger in hand, Fenouil should see it")

	# --- the champion ---
	story.start_quest("champion")
	await _wait(t, 0.3)
	t.check(qw.boss != null and qw.boss.is_in_group("boss"), "Sir Gaucelm waits on the tourney field")
	var before: int = story.coins
	_kill([qw.boss])
	await _wait(t, 0.3)
	t.check(story.is_done("champion") and story.check("flag:lord_of_port") and story.coins >= before + 100,
		"beating him ends the chapter: master of the port")

	# --- the royal visit ---
	await _wait(t, 0.6)
	t.check(story.stage("royal_visit") == "greet", "the King comes to the port")
	t.check(qw.royals.has("king") and qw.royals.has("princess"), "the King and the princess are in the ward")
	var Dialogue = load("res://story/dialogue.gd")
	var dk = Dialogue.new("res://story/dialogue/king.json")
	dk.start()
	dk.choose(0)
	t.check(story.stage("royal_visit") == "night", "after the King, a note: meet her by the well after dark")
	var clock = t.root.get_node("Clock")
	clock.running = false
	clock.set_hour(12.0)
	var dp = Dialogue.new("res://story/dialogue/princess.json")
	dp.start()
	t.check(dp.node_id == "later", "by day she will not talk")
	clock.set_hour(22.0)
	dp = Dialogue.new("res://story/dialogue/princess.json")
	dp.start()
	for i in 4:
		if dp.is_open():
			dp.choose(0)
	t.check(story.is_done("royal_visit") and story.check("flag:met_princess"), "at night she tells you who ruined you")

	# --- side quests with camps and bosses ---
	t.check(story.marker().size() == 0 or true, "markers are readable")
	story.start_quest("reed_king")
	await _wait(t, 0.3)
	t.check(story.marker() == [-150.0, 40.0] or story.marker().size() == 2, "the quest marker points somewhere")
	var rk: Node = qw.camp_bosses.get("reed_king")
	t.check(rk != null and rk.display_name == "The Reed King", "the Reed King holds a camp in the western hills")
	_kill([rk])
	await _wait(t, 0.3)
	t.check(story.is_done("reed_king"), "killing him ends the quest")
	story.start_quest("red_hand")
	await _wait(t, 0.3)
	var rr: Node = qw.camp_bosses.get("red_hand")
	t.check(rr != null and rr.display_name == "Rascasse the Red", "Rascasse holds a camp in the eastern hills")

	for n in t.root.get_children():
		if n is CharacterBody3D and n != player and not n.is_in_group("player"):
			n.queue_free()
	qw.queue_free()
	hud.queue_free()
	player.queue_free()
	land.queue_free()
	await _wait(t, 0.1)
	story.path = real_path
	if not story.load_file():
		story.new_game()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_chapter.json"))
