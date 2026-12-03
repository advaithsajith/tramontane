extends Node
## The player's hands: E talks, takes and yields; held E, crouched behind
## someone, lifts their purse. Anything in group "interactable" with
## interact_kind(player) and interact_label(kind) can be used.

signal picked(npc: Node, coins: int)
signal caught(npc: Node)

const PICK_TIME := 1.2

var player: CharacterBody3D
var current: Node = null
var kind := ""
## 0..1 while a purse is being lifted.
var progress := 0.0


func _ready() -> void:
	name = "Interactor"
	player = get_parent() as CharacterBody3D
	if not InputMap.has_action(&"interact"):
		InputMap.add_action(&"interact")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		InputMap.action_add_event(&"interact", key)


## Finds the nearest usable thing in front of the player.
func scan() -> void:
	current = null
	kind = ""
	if player == null or player.frozen:
		return
	var look := Basis(Vector3.UP, player.look_yaw) * Vector3.FORWARD
	var best_d := INF
	for n in get_tree().get_nodes_in_group(&"interactable"):
		if not is_instance_valid(n) or not n.is_inside_tree():
			continue
		var k: String = n.interact_kind(player)
		if k == "":
			continue
		var to: Vector3 = n.global_position - player.global_position
		to.y = 0.0
		var d := to.length()
		if d > 0.3 and look.dot(to / d) < 0.25:
			continue
		if d < best_d:
			best_d = d
			current = n
			kind = k


func label() -> String:
	return current.interact_label(kind) if current and is_instance_valid(current) else ""


func _physics_process(delta: float) -> void:
	if kind == "pick" and current and Input.is_action_pressed(&"interact"):
		hold(delta)
		return
	if kind == "lock" and current and Input.is_action_pressed(&"interact"):
		pick_lock(delta)
		return
	progress = 0.0
	scan()
	if current and Input.is_action_just_pressed(&"interact"):
		press()


func press() -> void:
	if current == null:
		return
	match kind:
		"talk":
			var ui := get_tree().get_first_node_in_group(&"dialogue_ui")
			if ui:
				ui.open(current)
		"take":
			current.take()
		"steal":
			current.steal()
		"mount":
			current.mount(player)
			_say("W / S  change pace    A / D  steer    Shift  gallop    E  get down")
		"yield":
			var paid := Story.pay_fine()
			Story.heat = 0
			_say("You yield. The guard takes %d sous and lets you go." % paid)
		"holdup":
			var mark := current
			var got: int = mark.hold_up()
			_say("%s hands over %d sous' worth." % [mark.display_name, got])
			var outlaw := get_tree().get_first_node_in_group(&"outlaw")
			if outlaw:
				outlaw.robbery(mark)
	scan()


## One step of lifting a purse. Returns "done", "caught" or "" (still at it).
func hold(delta: float) -> String:
	if current == null or not is_instance_valid(current):
		progress = 0.0
		return ""
	if _witnessed():
		var victim := current
		Story.add_bounty(30 + int(victim.purse))
		victim.alarm()
		progress = 0.0
		caught.emit(victim)
		scan()
		return "caught"
	if current.interact_kind(player) != "pick":
		progress = 0.0
		scan()
		return ""
	progress += delta / PICK_TIME
	if progress >= 1.0:
		var mark := current
		var got := int(mark.purse)
		Story.add_coins(got)
		mark.on_robbed()
		progress = 0.0
		picked.emit(mark, got)
		_say("You lift %d sous from %s." % [got, mark.display_name])
		scan()
		return "done"
	return ""


## One step of picking a door lock. Returns "done", "caught", "broke" or "".
func pick_lock(delta: float) -> String:
	if current == null or not is_instance_valid(current) or current.interact_kind(player) != "lock":
		progress = 0.0
		scan()
		return ""
	var door := current
	if _witnessed(true):
		progress = 0.0
		Story.add_bounty(40)
		for n in get_tree().get_nodes_in_group(&"npcs"):
			if n.sees(player.global_position, true):
				n.alarm()
		caught.emit(door)
		scan()
		return "caught"
	progress += delta / float(door.LOCK_TIME)
	if progress >= 1.0:
		progress = 0.0
		var r: String = door.burgle()
		scan()
		return r
	return ""


## The mark turned round, or someone else is watching.
func _witnessed(any_eyes := false) -> bool:
	for n in get_tree().get_nodes_in_group(&"npcs"):
		if not is_instance_valid(n):
			continue
		if n == current and not any_eyes:
			if not n.is_behind(player.global_position):
				return true
			continue
		if n.sees(player.global_position, true):
			return true
	return false


func _say(text: String) -> void:
	var hud := get_tree().get_first_node_in_group(&"hud")
	if hud:
		hud.say(text, 3.5)
