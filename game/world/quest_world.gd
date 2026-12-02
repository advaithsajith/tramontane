extends Node
## Puts the story's set pieces into the world as the quests reach them:
## the salt cart and its ambush, Cabrol's steward with the ledger, and the
## champion on the tourney field. Reloading a save restores whatever the
## current stage needs.

const Terrain := preload("res://world/terrain.gd")
const Npc := preload("res://world/npc.gd")
const Enemy := preload("res://combat/enemy.gd")
const Boss := preload("res://combat/boss.gd")
const Pickup := preload("res://world/pickup.gd")

const CART_MODEL := "res://assets/courtyard/cart.glb"
const CHEST_MODEL := "res://assets/props/wooden_crate_01/crate_chest.gltf"
const CART_SPEED := 1.6
const CART_END_Z := 150.0
const AMBUSH_Z := 112.0
const FIELD := Vector3(33.0, 0.0, 0.0)
## Side-quest camps: [quest, boss script, boss kind, boss name, centre x/z, followers].
const CAMPS := [
	["reed_king", "res://combat/reed_king.gd", "reed_king", "The Reed King", Vector2(-150, 40),
		["skirmisher", "skirmisher", "skirmisher", "shaman", "shaman", "goblin", "goblin"], 80],
	["red_hand", "res://combat/rascasse.gd", "rascasse", "Rascasse the Red", Vector2(160, 150),
		["archer", "archer", "brute", "brute", "bandit", "bandit"], 90],
]
## Turn the cart model so its shafts lead (the kit builds it along X).
const CART_YAW_OFFSET := -PI / 2.0

var cart: Node3D = null
var escorts: Array = []
var allies: Array = []
var ambushers: Array = []
var steward: Node = null
var boss: Node = null
var camp_bosses: Dictionary = {}  # quest -> boss node
var royals: Dictionary = {}  # "king", "princess", guards -> node

var _cart_z := 0.0
var _cart_moving := false
var _ambushed := false
var _timer := 0.0


func _ready() -> void:
	name = "QuestWorld"
	_sync.call_deferred()
	Story.changed.connect(_sync)
	Story.event.connect(_on_event)


func _player() -> CharacterBody3D:
	return get_tree().get_first_node_in_group(&"player") as CharacterBody3D


func _world() -> Node:
	return get_parent()


## Makes sure what the current stages need is there.
func _sync() -> void:
	if not is_inside_tree():
		return
	var cart_stage := Story.stage("salt_cart")
	if cart_stage == "ambush" and cart == null:
		_spawn_cart(60.0, true)
	elif cart_stage == "loot" and cart == null:
		_spawn_cart(AMBUSH_Z + 6.0, false)
		_cart_moving = false
	if Story.stage("ledger") == "find" and steward == null:
		_spawn_steward()
	if Story.stage("ledger") == "find" and Story.has_flag("has_ledger"):
		Story.set_stage("ledger", "reveal_loyal" if Story.has_flag("road_loyal") else "reveal_outlaw")
	if Story.stage("champion") == "field" and boss == null:
		_spawn_champion()
	for camp in CAMPS:
		if Story.stage(camp[0]) == "camp" and not camp_bosses.has(camp[0]):
			_spawn_camp(camp)
	_royals()


func _on_event(e: String) -> void:
	if e == "cart" and cart == null:
		_spawn_cart(22.0, false)


# --- the salt cart ---

func _road_point(z: float, side := 0.0) -> Vector3:
	var x := Terrain.road_x(z) + side
	return Vector3(x, Terrain.height_at(x, z) + 0.05, z)


func _spawn_cart(z: float, outlaw: bool) -> void:
	_cart_z = z
	_cart_moving = true
	_ambushed = false
	cart = Node3D.new()
	cart.name = "SaltCart"
	_world().add_child(cart)
	if ResourceLoader.exists(CART_MODEL):
		var m: Node3D = (load(CART_MODEL) as PackedScene).instantiate()
		m.rotation.y = CART_YAW_OFFSET
		cart.add_child(m)
		preload("res://world/materials.gd").apply_to(m)
	var chest: Node3D = Pickup.new()
	chest.item_name = "strongbox"
	chest.model = CHEST_MODEL
	chest.show_if = ["stage:salt_cart=loot"]
	chest.on_take = ["flag:has_strongbox", "stage:salt_cart=share"]
	chest.position = Vector3(0, 0.75, 0)
	cart.add_child(chest)
	_place_cart()
	escorts.clear()
	for side in [-1.6, 1.6]:
		var g: CharacterBody3D = Npc.new()
		g.kind = "guard"
		g.role = "guard"
		g.display_name = "Cabrol's cart guard"
		g.dialogue = "res://story/dialogue/guard.json"
		g.purse = 8
		g.position = _road_point(z - 2.5, side)
		_world().add_child(g)
		escorts.append(g)
	allies.clear()
	if outlaw:
		# Fenouil's men, lying in the grass by the bend.
		for side in [-7.0, 6.5, -5.0]:
			var a: CharacterBody3D = Enemy.new()
			a.kind = "bandit"
			a.team = "player"
			a.passive = true
			a.position = _road_point(AMBUSH_Z + 4.0 + absf(side) * 0.3, side)
			_world().add_child(a)
			allies.append(a)


func _place_cart() -> void:
	var here := _road_point(_cart_z)
	var ahead := _road_point(_cart_z + 2.0)
	cart.global_position = here
	var dir := ahead - here
	cart.rotation.y = atan2(-dir.x, -dir.z) + PI


func _physics_process(delta: float) -> void:
	_timer += delta
	if int(_timer * 2.0) != int((_timer - delta) * 2.0):
		_royals()
	if cart and is_instance_valid(cart):
		_drive_cart(delta)
	if boss and is_instance_valid(boss) and not boss.combat.fighter.is_alive() and Story.stage("champion") == "field":
		_champion_down()
	for camp in CAMPS:
		var b: Node = camp_bosses.get(camp[0])
		if b and is_instance_valid(b) and not b.combat.fighter.is_alive() and Story.stage(camp[0]) == "camp":
			Story.complete(camp[0])
			Story.add_coins(int(camp[6]))
			_say("%s is dead. (+%d sous)" % [camp[3], int(camp[6])], 6.0)


func _drive_cart(delta: float) -> void:
	var outlaw := Story.stage("salt_cart") == "ambush"
	var escort := Story.stage("salt_cart") == "escort"
	if _cart_moving and _cart_z < CART_END_Z:
		_cart_z += CART_SPEED * delta
		_place_cart()
		# The guards walk beside it.
		for i in escorts.size():
			var g: Node = escorts[i]
			if is_instance_valid(g) and g.combat.fighter.is_alive() and not g.is_hostile() and g._target() == null:
				g.route = [_road_point(_cart_z - 2.0, -1.6 if i == 0 else 1.6), _road_point(_cart_z - 1.0, -1.6 if i == 0 else 1.6)]
	var p := _player()
	if p == null:
		return
	if escort and not _ambushed and _cart_z >= AMBUSH_Z:
		_ambushed = true
		_cart_moving = false
		_spawn_raiders()
		_say("Raiders! Out of the grass!")
	if escort and _ambushed and _all_dead(ambushers):
		_cart_moving = true
		Story.set_stage("salt_cart", "return_cart")
	if outlaw and not _ambushed and _cart_z >= AMBUSH_Z - 14.0 and p.global_position.distance_to(cart.global_position) < 26.0:
		_ambushed = true
		_cart_moving = false
		for g in escorts:
			if is_instance_valid(g):
				g.force_hostile = true
		for a in allies:
			if is_instance_valid(a):
				a.passive = false
		_say("Fenouil's men rise out of the grass!")
	if outlaw and _ambushed and _all_dead(escorts):
		Story.set_stage("salt_cart", "loot")


func _spawn_raiders() -> void:
	ambushers.clear()
	for spec in [["goblin", -6.0, 6.0], ["goblin", 7.0, 4.0], ["bandit", -5.0, 9.0], ["bandit", 6.0, 10.0]]:
		var e: CharacterBody3D = Enemy.new()
		e.kind = spec[0]
		e.position = _road_point(_cart_z + float(spec[2]), float(spec[1]))
		_world().add_child(e)
		ambushers.append(e)


func _all_dead(group: Array) -> bool:
	for n in group:
		if is_instance_valid(n) and n.combat and n.combat.fighter.is_alive():
			return false
	return true


# --- the steward ---

func _spawn_steward() -> void:
	var at := _road_point(70.0, -4.0)
	steward = Npc.new()
	steward.kind = "commoner"
	steward.role = "commoner"
	steward.npc_id = "steward"
	steward.display_name = "Maitre Rostanh"
	steward.dialogue = "res://story/dialogue/steward.json"
	steward.essential = true
	steward.purse = 25
	steward.tint = Color(0.35, 0.12, 0.3)
	steward.robbed_actions = [{"if": ["stage:ledger=find"], "do": ["flag:has_ledger"]}]
	steward.position = at
	steward.rotation.y = -PI / 2.0
	_world().add_child(steward)
	# Two hired swords, watching the road either way.
	for spec in [[Vector3(2.5, 0, -2.0), PI], [Vector3(2.5, 0, 2.0), 0.0]]:
		var b: CharacterBody3D = Npc.new()
		b.kind = "guard"
		b.role = "guard"
		b.display_name = "Cabrol's bodyguard"
		b.dialogue = "res://story/dialogue/guard.json"
		b.purse = 6
		var pos: Vector3 = at + spec[0]
		pos.y = Terrain.height_at(pos.x, pos.z) + 0.05
		b.position = pos
		b.rotation.y = spec[1]
		_world().add_child(b)


# --- the champion ---

func _spawn_champion() -> void:
	boss = Boss.new()
	boss.kind = "champion"
	boss.display_name = "Sir Gaucelm the Black"
	boss.position = FIELD + Vector3(0, 0.05, -4.0)
	_world().add_child(boss)
	var cabrol: CharacterBody3D = Npc.new()
	cabrol.kind = "commoner"
	cabrol.role = "commoner"
	cabrol.npc_id = "cabrol"
	cabrol.display_name = "Peire Cabrol"
	cabrol.dialogue = "res://story/dialogue/cabrol.json"
	cabrol.essential = true
	cabrol.purse = 60
	cabrol.tint = Color(0.55, 0.08, 0.1)
	cabrol.position = FIELD + Vector3(0, 0.05, 11.0)
	cabrol.rotation.y = 0.0
	_world().add_child(cabrol)
	# A ring of wattle fence round the field.
	var fence := "res://assets/village/fence.glb"
	if ResourceLoader.exists(fence):
		for i in 14:
			var a := float(i) / 14.0 * TAU
			if absf(a - PI) < 0.3:
				continue  # the way in, from the castle side
			var f: Node3D = (load(fence) as PackedScene).instantiate()
			f.position = FIELD + Vector3(cos(a), 0, sin(a)) * 12.5
			f.rotation.y = -a + PI / 2.0
			_world().add_child(f)
			preload("res://world/materials.gd").apply_to(f)


## A camp in the hills: a fire, stores, the boss and his followers round him.
func _spawn_camp(camp: Array) -> void:
	var c: Vector2 = camp[4]
	var centre := Vector3(c.x, Terrain.height_at(c.x, c.y), c.y)
	for prop in [["res://assets/props/stone_fire_pit/fire_pit.gltf", Vector3(0, 0, 0)],
			["res://assets/props/wooden_crate_02/crate_long.gltf", Vector3(4, 0, 2)],
			["res://assets/props/wooden_barrels_01/barrel_a.gltf", Vector3(-3.5, 0, 3)],
			["res://assets/props/wooden_barrels_01/barrel_b.gltf", Vector3(-4.2, 0, 2.2)],
			["res://assets/props/treasure_chest/chest.gltf", Vector3(0, 0, -5)]]:
		if ResourceLoader.exists(prop[0]):
			var n: Node3D = (load(prop[0]) as PackedScene).instantiate()
			var at: Vector3 = centre + prop[1]
			at.y = Terrain.height_at(at.x, at.z)
			n.position = at
			_world().add_child(n)
	var torch: Node3D = preload("res://world/torch.tscn").instantiate()
	torch.position = centre + Vector3(0, 0.6, 0)
	_world().add_child(torch)
	var b: CharacterBody3D = load(camp[1]).new()
	b.kind = camp[2]
	b.display_name = camp[3]
	b.position = centre + Vector3(0, 0.3, -2.5)
	b.aggro_range = 14.0
	_world().add_child(b)
	camp_bosses[camp[0]] = b
	var kinds: Array = camp[5]
	for i in kinds.size():
		var e: CharacterBody3D = Enemy.new()
		e.kind = kinds[i]
		var a := float(i) / kinds.size() * TAU
		var at2 := centre + Vector3(cos(a), 0, sin(a)) * 7.0
		at2.y = Terrain.height_at(at2.x, at2.z) + 0.3
		e.position = at2
		# The camp wakes by degrees: sentries first, the rest as you close in.
		e.aggro_range = 22.0 if i % 3 == 0 else 11.0
		_world().add_child(e)


## The King holds court on the keep steps by day; at night the princess waits by the well.
func _royals() -> void:
	var stage := Story.stage("royal_visit")
	var visiting := stage == "greet" or stage == "night"
	if visiting and not royals.has("king"):
		royals["king"] = _royal("king", "King Aimeric", "king", Vector3(0.0, 0.05, -9.0), PI)
		royals["princess"] = _royal("princess", "Princess Elisenda", "princess", Vector3(-2.2, 0.05, -9.6), PI)
		for spec in [[Vector3(2.4, 0.05, -9.4), "royal guard"], [Vector3(-4.4, 0.05, -9.4), "royal guard"]]:
			var g: CharacterBody3D = Npc.new()
			g.kind = "guard"
			g.role = "guard"
			g.display_name = "Royal guard"
			g.dialogue = "res://story/dialogue/guard.json"
			g.position = spec[0]
			g.rotation.y = PI
			_world().add_child(g)
	if visiting and royals.has("princess") and is_instance_valid(royals["princess"]):
		# After dark she slips away to the well.
		var p: Node = royals["princess"]
		var spot := Vector3(-5.6, 0.05, -2.4) if Clock.is_night() else Vector3(-2.2, 0.05, -9.6)
		if p._home.distance_to(spot) > 0.5:
			p._home = spot


func _royal(id: String, who: String, kind: String, at: Vector3, yaw: float) -> CharacterBody3D:
	var n: CharacterBody3D = Npc.new()
	n.kind = kind
	n.role = "commoner"
	n.npc_id = id
	n.display_name = who
	n.dialogue = "res://story/dialogue/%s.json" % id
	n.essential = true
	n.purse = 0
	n.position = at
	n.rotation.y = yaw
	_world().add_child(n)
	return n


func _champion_down() -> void:
	Story.complete("champion")
	Story.start_quest("royal_visit")
	Story.set_flag("lord_of_port")
	Story.add_coins(100)
	_say("Sir Gaucelm falls. Cabrol flees the field. The port is yours.", 7.0)


func _say(text: String, seconds := 4.0) -> void:
	var hud := get_tree().get_first_node_in_group(&"hud")
	if hud:
		hud.say(text, seconds)
