extends Node3D
## A house door that can be picked open (hold E, one lockpick per try).
## Inside: the household's coin and things a fence will buy. By day someone is
## often home; at night they are mostly asleep. Robbed houses restock in two days.

const LOCK_TIME := 2.4
const RESTOCK_DAYS := 2

var house_id := ""
var wealth := 1.0          ## a two-storey house holds more than a hovel
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"house_locks")
	_rng.seed = hash(house_id)


func looted() -> bool:
	var day := int(Story.flags.get("looted:" + house_id, -100))
	return Clock.day - day < RESTOCK_DAYS


func interact_kind(p: Node3D) -> String:
	if looted() or Story.picks <= 0:
		return ""
	return "lock" if global_position.distance_to(p.global_position) < 1.9 else ""


func interact_label(_kind: String) -> String:
	return "Hold E   Pick the lock (%d picks)" % Story.picks


## The lock gives. Returns "done", "broke" (the pick snapped) or "caught" (someone was home).
func burgle() -> String:
	if _rng.randf() < 0.2:
		Story.act("picks:-1")
		_say("Your pick snaps in the lock.")
		return "broke"
	var home_chance := 0.12 if Clock.is_night() else 0.45
	if _rng.randf() < home_chance:
		_say("A shout from inside: \"Thieves! Help! Thieves!\"")
		Story.add_bounty(40)
		for n in get_tree().get_nodes_in_group(&"npcs"):
			if n.role == "commoner" and n.global_position.distance_to(global_position) < 18.0:
				n.alarm()
		return "caught"
	var coin := int(_rng.randf_range(12, 45) * wealth)
	var loot := int(_rng.randf_range(20, 70) * wealth)
	Story.flags["looted:" + house_id] = Clock.day
	Story.add_coins(coin)
	Story.act("goods:+%d" % loot)
	_say("You slip inside and out again: %d sous, and %s worth %d to a fence." % [coin, _thing(), loot])
	return "done"


func _thing() -> String:
	return ["a silver cup", "a bolt of dyed wool", "a pewter plate and spoons", "a carved saint",
		"a pair of good boots", "a string of amber beads"][_rng.randi() % 6]


func _say(text: String) -> void:
	var hud := get_tree().get_first_node_in_group(&"hud")
	if hud:
		hud.say(text, 4.0)
