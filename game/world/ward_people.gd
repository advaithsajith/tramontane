extends Node
## The people of the castle ward and the story that runs through them: places
## the townsfolk and guards, hands the player their hands (the Interactor),
## and answers story events such as opening the pens.

const Npc := preload("res://world/npc.gd")
const Pickup := preload("res://world/pickup.gd")
const Interactor := preload("res://player/interactor.gd")
const DialogueUi := preload("res://ui/dialogue_ui.gd")
const DIALOGUE := "res://story/dialogue/%s.json"

## Godot axes: +X east, +Z south. yaw 0 faces north, PI faces south,
## PI/2 faces west, -PI/2 faces east.
const PEOPLE := [
	{"id": "captain", "name": "Captain Raimon", "kind": "guard", "role": "guard", "talk": "captain",
		"essential": true, "purse": 30, "pos": Vector3(2.6, 0.05, -11.4), "yaw": PI},
	{"id": "guard_gate", "name": "Gate guard", "kind": "guard", "role": "guard", "talk": "guard",
		"purse": 6, "pos": Vector3(3.6, 0.05, 12.3), "yaw": 0.0},
	{"id": "guard_patrol", "name": "Patrolling guard", "kind": "guard", "role": "guard", "talk": "guard",
		"purse": 5, "pos": Vector3(-9.0, 0.05, 6.0), "yaw": 0.0,
		"route": [Vector3(-9.0, 0.05, 6.0), Vector3(-9.0, 0.05, -5.5), Vector3(5.0, 0.05, -5.5), Vector3(4.0, 0.05, 3.0)]},
	{"id": "bertrand", "name": "Bertrand the quartermaster", "kind": "commoner", "role": "commoner", "talk": "bertrand",
		"essential": true, "purse": 18, "pos": Vector3(12.7, 0.05, -9.4), "yaw": PI / 2.0, "tint": Color(0.5, 0.56, 0.38),
		"robbed": [{"if": ["stage:two_masters=ledger"], "do": ["flag:has_roster"]}]},
	{"id": "cook", "name": "Esclarmonda the cook", "kind": "commoner", "role": "commoner", "talk": "cook",
		"essential": true, "purse": 6, "pos": Vector3(-8.3, 0.05, -9.6), "yaw": -PI / 2.0, "tint": Color(0.85, 0.74, 0.6)},
	{"id": "armourer", "name": "Ponç the armourer", "kind": "commoner", "role": "commoner", "talk": "armourer",
		"essential": true, "purse": 60, "pos": Vector3(6.0, 0.05, -3.0), "yaw": PI / 2.0, "tint": Color(0.3, 0.22, 0.16)},
	{"id": "fenouil", "name": "Fenouil", "kind": "bandit", "role": "commoner", "talk": "fenouil",
		"essential": true, "purse": 9, "pos": Vector3(15.6, 0.05, -2.6), "yaw": PI / 2.0},
	{"id": "stablehand", "name": "the stable lad", "kind": "commoner", "role": "commoner", "talk": "commoner",
		"purse": 3, "pos": Vector3(11.0, 0.05, -1.0), "yaw": 0.0, "tint": Color(0.62, 0.5, 0.36),
		"route": [Vector3(11.0, 0.05, -1.0), Vector3(11.0, 0.05, -7.0), Vector3(8.5, 0.05, -4.0)]},
]

var _hud: Node
var _arena: Node
var _player: CharacterBody3D


func _ready() -> void:
	name = "Town"
	_setup.call_deferred()


func _setup() -> void:
	_player = get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	_arena = get_tree().get_first_node_in_group(&"arena")
	_hud = get_tree().get_first_node_in_group(&"hud")
	for p in PEOPLE:
		if p.id == "fenouil" and Story.has_flag("road_loyal"):
			continue  # whipped out of the ward
		_spawn(p)
	var salt: Node3D = Pickup.new()
	salt.item_name = "basket of salt"
	salt.model = "res://assets/props/wicker_basket_02/basket_base.gltf"
	salt.show_if = ["stage:cooks_salt=fetch", "!flag:has_salt"]
	salt.on_take = ["flag:has_salt"]
	salt.position = Vector3(12.9, 0.0, -11.3)
	salt.scale = Vector3.ONE * 1.6
	get_parent().add_child(salt)
	add_child(DialogueUi.new())
	if _player:
		_player.add_child(Interactor.new())
		var pc: Node = _player.get_node_or_null("Combat")
		if pc:
			pc.fighter.died.connect(_on_player_died)
	Story.event.connect(_on_event)
	Story.quest_updated.connect(_on_quest)
	if _arena:
		_arena.wave_cleared.connect(Story.on_wave_cleared)


func _spawn(p: Dictionary) -> void:
	var n: CharacterBody3D = Npc.new()
	n.name = p.id
	n.npc_id = p.id
	n.display_name = p.name
	n.kind = p.kind
	n.role = p.role
	n.dialogue = DIALOGUE % p.talk
	n.essential = p.get("essential", false)
	n.purse = p.get("purse", 0)
	n.route = p.get("route", [])
	n.robbed_actions = p.get("robbed", [])
	n.tint = p.get("tint", Color(0, 0, 0, 0))
	n.position = p.pos
	n.rotation.y = p.yaw
	get_parent().add_child(n)
	n.shouted.connect(_say.bind(3.0))


func _say(text: String, seconds: float = 4.0) -> void:
	if _hud:
		_hud.say(text, seconds)


func _on_event(e: String) -> void:
	if e == "arena" and _arena:
		_arena.start()
	elif e.begins_with("leave:"):
		var who := get_parent().get_node_or_null(e.substr(6))
		if who:
			_say("%s slips out of the ward." % who.display_name)
			who.queue_free()


func _on_quest(id: String) -> void:
	var data: Dictionary = Story.quest_data.get(id, {})
	if Story.is_done(id):
		_say("Quest complete: %s" % data.get("title", id), 5.0)
	else:
		_say("Journal: %s. %s" % [data.get("title", id), Story.objective()], 6.0)
	# The trial ends when the captain is satisfied, not when the pens run dry.
	if id == "arrival" and Story.stage("arrival") == "return" and _arena and _arena.running:
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			if _arena.running:
				_arena.stop()
				_say("Captain Raimon: \"Enough! Come here, {name}.\"".replace("{name}", Story.format("{name}")), 5.0))


## Killed outside the arena: the guards drag you to the gatehouse cell.
func _on_player_died() -> void:
	if _arena and _arena.running:
		return
	await get_tree().create_timer(3.0).timeout
	if not is_instance_valid(_player):
		return
	var pc: Node = _player.get_node_or_null("Combat")
	if pc == null or pc.fighter.is_alive():
		return
	Story.jailed()
	pc.revive()
	_player.respawn()
	_say("You wake in the gatehouse cell, your purse lighter. The bounty is settled.", 6.0)
