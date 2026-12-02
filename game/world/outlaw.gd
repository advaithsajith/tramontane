extends Node
## The outlaw's life: the hue and cry (a wanted level of 0-5), witnesses who
## run to fetch a guard, search parties sent to where you were last seen,
## merchants on the south road to hold up, house locks to pick, and a fence.
##
##   1  the guards who saw you give chase
##   2  a search party of two guards comes from the gate
##   3  crossbowmen join it
##   4  mailed sergeants
##   5  the castellan's knights
## Break line of sight and get clear of where you were last seen; once no one
## has seen you for long enough the hue and cry dies down. Crouching in the
## long grass or the dark helps. The fine stays on your head until it is paid,
## so a guard who sees you later can still start it again.
## Robin Hood: give alms to the poor (talk to townsfolk) and they stop reporting you.

const Npc := preload("res://world/npc.gd")
const Lock := preload("res://world/house_lock.gd")
const Terrain := preload("res://world/terrain.gd")
const HUNTERS := [0, 0, 2, 3, 4, 6]
const SPAWN := Vector3(1.0, 0.05, 20.0)   ## out of the gate
const CARAVAN_EVERY := 150.0              ## seconds between merchants on the road
const ROAD_FAR := 168.0                   ## where the south road leaves the map

var last_seen := Vector3.ZERO
var unseen := 0.0
var hunters: Array = []
var caravan: Array = []                   ## merchant first, then hired swords
var _crime_at := Vector3.ZERO
var _tick := 0.0
var _caravan_timer := 40.0
var _rng := RandomNumberGenerator.new()
var fence: Node = null


func _ready() -> void:
	name = "Outlaw"
	add_to_group(&"outlaw")
	_rng.randomize()
	Story.crime.connect(_on_crime)
	call_deferred("_setup")


func _player() -> CharacterBody3D:
	return get_tree().get_first_node_in_group(&"player") as CharacterBody3D


func _world() -> Node:
	return get_parent()


func _setup() -> void:
	_place_locks()
	_place_fence()
	# Bertrand keeps the ward's stores: a shopkeeper worth holding up.
	for n in get_tree().get_nodes_in_group(&"npcs"):
		if n.npc_id == "bertrand":
			n.merchant = true
			n.cargo = 60


# --- the hue and cry ---

## How long, unseen, before the hue and cry dies down.
func cool_time() -> float:
	return 8.0 + 4.0 * Story.heat


## How far from where you were last seen you must be.
func search_radius() -> float:
	return 22.0 + 10.0 * Story.heat


func raise(amount: int, at: Vector3) -> void:
	var before := Story.heat
	Story.heat = clampi(Story.heat + 1 + amount / 80, 1, 5)
	last_seen = at
	unseen = 0.0
	if Story.heat != before:
		_say("Hue and cry! %s" % ["", "The guards are after you.", "A search party is out.",
			"Crossbowmen on the walls.", "Sergeants in mail are hunting you.", "The castellan's knights ride for you."][Story.heat], 3.0)


## A witness reached a guard.
func reported(amount: int, _by: Node) -> void:
	raise(amount, _crime_at)


func _on_crime(amount: int) -> void:
	var p := _player()
	if p == null:
		return
	_crime_at = p.global_position
	# Wait a frame: the victim's cry and the flight of bystanders happen first.
	_judge.call_deferred(amount)


func _judge(amount: int) -> void:
	var p := _player()
	if p == null:
		return
	var crouched := bool(p.get("is_crouching"))
	for n in get_tree().get_nodes_in_group(&"npcs"):
		if n.role == "guard" and n.combat.fighter.is_alive() and not n.force_hostile and n.sees(p.global_position, crouched):
			raise(amount, p.global_position)
			return
	# No guard saw. The nearest frightened or watching townsperson runs to fetch one,
	# unless they owe you for your alms.
	var witness: Node = null
	var best := 26.0
	for n in get_tree().get_nodes_in_group(&"npcs"):
		if n.role != "commoner" or not n.combat.fighter.is_alive() or n.report_to != null:
			continue
		var d: float = n.global_position.distance_to(p.global_position)
		if d < best and (n._flee > 0.0 or n.held_up > 0.0 or n.sees(p.global_position, crouched)):
			best = d
			witness = n
	if witness == null:
		return
	if Story.renown >= 3 and _rng.randf() < minf(0.9, Story.renown * 0.12):
		witness._shout("I saw nothing, friend. Nothing at all.")
		return
	var guard := _nearest_guard(witness.global_position)
	if guard:
		witness.report_to = guard
		witness.report_amount = amount


func _nearest_guard(at: Vector3) -> Node:
	var best: Node = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group(&"npcs"):
		if n.role != "guard" or n.force_hostile or not n.combat.fighter.is_alive():
			continue
		var d: float = n.global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = n
	return best


## Someone held up at sword point: their hired swords draw, and the crime is judged.
func robbery(mark: Node) -> void:
	for n in caravan:
		if is_instance_valid(n) and n != mark and n.role == "guard":
			n.force_hostile = true
	Story.add_bounty(50)


func _physics_process(delta: float) -> void:
	_tick += delta
	_drive_caravan(delta)
	if _tick < 0.25:
		return
	var dt := _tick
	_tick = 0.0
	var p := _player()
	if p == null:
		return
	if Story.bounty <= 0 and Story.heat > 0:
		_calm()
		return
	if Story.heat <= 0:
		return
	# Is anyone who hunts you looking at you?
	var crouched := bool(p.get("is_crouching"))
	var seen := false
	for n in get_tree().get_nodes_in_group(&"npcs"):
		if n.role == "guard" and n.combat.fighter.is_alive() and n._aggro and n.sees(p.global_position, crouched):
			seen = true
			break
	if seen:
		last_seen = p.global_position
		unseen = 0.0
	else:
		var rate := 1.0
		if crouched and (Clock.is_night() or Terrain.wildness(p.global_position.x, p.global_position.z) > 0.4):
			rate = 1.7
		if p.global_position.distance_to(last_seen) > search_radius():
			unseen += dt * rate
		else:
			unseen += dt * rate * 0.35
		if unseen >= cool_time():
			_calm()
			_say("The hue and cry dies down. You have lost them... for now.", 3.5)
			return
	_keep_hunters()


## The hue and cry ends; the fine does not.
func _calm() -> void:
	Story.heat = 0
	unseen = 0.0
	for n in get_tree().get_nodes_in_group(&"npcs"):
		if n.role == "guard" and not n.force_hostile:
			n._aggro = false
		n.report_to = null
	for h in hunters:
		if is_instance_valid(h):
			h.route = [SPAWN, SPAWN + Vector3(0, 0, 2)]
			h.hunter = false
			get_tree().create_timer(25.0).timeout.connect(func() -> void:
				if is_instance_valid(h):
					h.queue_free())
	hunters.clear()


func _keep_hunters() -> void:
	hunters = hunters.filter(func(h: Node) -> bool: return is_instance_valid(h) and h.combat.fighter.is_alive())
	var want: int = HUNTERS[Story.heat]
	while hunters.size() < want:
		var i := hunters.size()
		var kind := "guard"
		var tint := Color(0, 0, 0, 0)
		if Story.heat >= 3 and i % 3 == 2:
			kind = "archer"
			tint = Color(0.16, 0.22, 0.45)
		elif Story.heat >= 5 and i >= 3:
			kind = "knight"
		var h: CharacterBody3D = Npc.new()
		h.kind = kind
		h.role = "guard"
		h.hunter = true
		h.tint = tint
		h.display_name = {"guard": "Sergeant", "archer": "Crossbowman", "knight": "Castellan's knight"}[kind]
		h.position = SPAWN + Vector3(_rng.randf_range(-2, 2), 0, _rng.randf_range(0, 3))
		_world().add_child(h)
		hunters.append(h)
	# Search: each hunter sweeps round where you were last seen.
	for i in hunters.size():
		var h: Node = hunters[i]
		var a := TAU * float(i) / float(maxi(1, hunters.size())) + Time.get_ticks_msec() * 0.0002
		var r := 4.0 + 3.0 * float(i % 3)
		var spot := last_seen + Vector3(cos(a) * r, 0, sin(a) * r)
		spot.y = Terrain.height_at(spot.x, spot.z) if spot.z > 18.0 else spot.y
		h.route = [spot, last_seen]


# --- merchants on the south road ---

func _road(z: float, side := 0.0) -> Vector3:
	var x: float = Terrain.road_x(z) + side
	return Vector3(x, Terrain.height_at(x, z) + 0.05, z)


func _drive_caravan(delta: float) -> void:
	caravan = caravan.filter(func(n: Node) -> bool: return is_instance_valid(n))
	if caravan.is_empty():
		_caravan_timer -= delta
		if _caravan_timer <= 0.0:
			_caravan_timer = CARAVAN_EVERY
			spawn_caravan()
		return
	var lead: Node = caravan[0]
	if not lead.merchant or lead.report_to != null or lead._flee > 0.0 or lead.held_up > 0.0:
		return
	# Walk on toward the gate; at the gate the merchant goes in to trade.
	var z: float = lead.global_position.z - 6.0
	if z < 24.0:
		for n in caravan:
			if is_instance_valid(n) and not n.force_hostile:
				n.queue_free()
		caravan.clear()
		return
	for i in caravan.size():
		var n: Node = caravan[i]
		if n.force_hostile:
			continue
		var side := 0.0 if i == 0 else (1.4 if i == 1 else -1.4)
		var back := 0.0 if i == 0 else 1.6
		n.route = [_road(z + back, side), _road(z + back - 1.0, side)]
		n.travelling = true


func spawn_caravan(z := ROAD_FAR) -> void:
	var who: String = ["Guilhem the wool merchant", "Bernadeta the spice seller", "Peire the salt factor",
		"Ramon of Narbonne, cloth merchant", "Azalais the silversmith"][_rng.randi() % 5]
	var m: CharacterBody3D = Npc.new()
	m.kind = "commoner"
	m.role = "commoner"
	m.display_name = who
	m.dialogue = "res://story/dialogue/merchant.json"
	m.merchant = true
	m.purse = _rng.randi_range(50, 120)
	m.cargo = _rng.randi_range(60, 160)
	m.tint = Color(0.42, 0.24, 0.34)
	m.position = _road(z)
	m.travelling = true
	_world().add_child(m)
	caravan = [m]
	for i in _rng.randi_range(1, 2):
		var g: CharacterBody3D = Npc.new()
		g.kind = "bandit"
		g.role = "guard"
		g.display_name = "Hired sword"
		g.tint = Color(0.3, 0.3, 0.32)
		g.position = _road(z + 1.6, 1.4 if i == 0 else -1.4)
		g.travelling = true
		_world().add_child(g)
		caravan.append(g)


# --- houses and the fence ---

func _village() -> Node:
	for c in _world().get_children():
		if c.get("houses") != null:
			return c
	return null


func _place_locks() -> void:
	var v := _village()
	if v == null:
		return
	for i in v.houses.size():
		var h: Dictionary = v.houses[i]
		var piece := String(h.piece)
		if not (piece.begins_with("house") or piece == "workshop"):
			continue
		var at: Vector3 = h.position
		var to_road := _road(at.z) - at
		to_road.y = 0.0
		var half: Vector2 = h.get("half", Vector2(3, 3))
		var lock: Node3D = Lock.new()
		lock.house_id = "house_%d" % i
		lock.wealth = 1.6 if piece == "house_two_storey" else (1.2 if piece == "workshop" else 1.0)
		lock.position = at + to_road.normalized() * (minf(half.x, half.y) + 0.5) + Vector3(0, 1.0, 0)
		_world().add_child(lock)


func _place_fence() -> void:
	var v := _village()
	var at := _road(70.0, 5.5)
	if v and v.houses.size() > 4:
		var h: Dictionary = v.houses[4]
		at = h.position + (_road(h.position.z) - h.position).normalized() * 6.5
	var f: CharacterBody3D = Npc.new()
	f.kind = "bandit"
	f.role = "commoner"
	f.npc_id = "fence"
	f.display_name = "Mirelle the fence"
	f.dialogue = "res://story/dialogue/fence.json"
	f.essential = true
	f.purse = 40
	f.tint = Color(0.2, 0.16, 0.2)
	f.position = at
	_world().add_child(f)
	fence = f


func _say(text: String, seconds := 3.5) -> void:
	var hud := get_tree().get_first_node_in_group(&"hud")
	if hud:
		hud.say(text, seconds)
