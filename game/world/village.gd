extends Node3D
## The faubourg outside the gate: houses along the road south, villagers on
## the road and at their work, and trees across the hills. Placement is worked
## out from the terrain and the road, so it holds wherever they wander.

const Terrain := preload("res://world/terrain.gd")
const Npc := preload("res://world/npc.gd")
const DIR := "res://assets/village/"
const KIT := "res://assets/village/village_kit.json"

## Building plots along the road: distance south of the gate, side (-1 west,
## +1 east), how far from the road's centre line, which piece.
const PLOTS := [
	[34.0, -1, 11.0, "house_two_storey"], [38.0, 1, 10.5, "house_small"],
	[48.0, -1, 12.0, "workshop"], [51.0, 1, 11.0, "house_timber"],
	[60.0, -1, 11.5, "house_small"], [64.0, 1, 12.5, "house_two_storey"],
	[75.0, -1, 12.0, "house_timber"], [79.0, 1, 10.5, "house_small"],
	[90.0, -1, 11.0, "house_small"], [94.0, 1, 13.0, "workshop"],
	[104.0, -1, 12.5, "house_two_storey"], [108.0, 1, 11.5, "house_timber"],
]
## Smaller things set beside houses: [plot index, piece, along, out].
const EXTRAS := [
	[1, "bread_oven", 5.0, 3.0], [4, "well_village", -4.0, -5.0], [7, "bread_oven", -5.5, 2.5],
	[9, "well_village", 5.0, -5.5],
]
const TREE_KINDS := ["stone_pine", "holm_oak", "cypress", "olive"]
const TREE_COUNT := 170
const TREE_FAR := 70.0  ## beyond this a tree shows its simple far model

## Villagers: [name, tint, from-z, to-z] walking the road, and [name, tint,
## plot index] working near a house.
const WALKERS := [
	["a carter", Color(0.5, 0.42, 0.3), 24.0, 112.0], ["a salt worker", Color(0.72, 0.7, 0.62), 30.0, 100.0],
	["a pilgrim", Color(0.3, 0.28, 0.24), 112.0, 26.0], ["a goodwife", Color(0.6, 0.3, 0.22), 40.0, 90.0],
]
const WORKERS := [["the smith", Color(0.35, 0.3, 0.26), 2], ["a baker", Color(0.85, 0.8, 0.7), 1],
	["an old man", Color(0.5, 0.48, 0.4), 6], ["a girl with geese", Color(0.6, 0.5, 0.35), 8]]

var houses: Array = []   ## [{piece, position, yaw, half: Vector2}]
var trees: Array = []    ## [{kind, position, yaw, scale}]
var walkers: Array = []  ## the NPC nodes on the road

var _door_sign := 1.0  ## +1 if a piece's door faces +Z in Godot after export


func _ready() -> void:
	name = "Village"
	var kit: Dictionary = {}
	if FileAccess.file_exists(KIT):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(KIT))
		if parsed is Dictionary:
			kit = parsed
	var door: String = String(kit.get("door_faces", "+Z"))
	_door_sign = -1.0 if door.begins_with("-") else 1.0
	plan()
	_place_buildings(kit)
	_place_trees()
	_add_people.call_deferred()


## Works out every house and tree position. Pure: no nodes, so tests can check it.
func plan() -> void:
	houses.clear()
	trees.clear()
	for p in PLOTS:
		var z: float = p[0]
		var side: int = p[1]
		var cx := Terrain.road_x(z)
		# The road's direction here, to set houses square to it.
		var ahead := Vector2(Terrain.road_x(z + 2.0) - Terrain.road_x(z - 2.0), 4.0).normalized()
		var out := Vector2(ahead.y, -ahead.x) * side  # perpendicular, toward this side
		var at := Vector2(cx, z) + out * float(p[2])
		# Face the road: the door looks back along -out.
		var face := -out
		var yaw := atan2(face.x, face.y) if _door_sign > 0.0 else atan2(-face.x, -face.y)
		houses.append({"piece": p[3], "position": Vector3(at.x, Terrain.height_at(at.x, at.y), at.y),
			"yaw": yaw, "half": Vector2(4.5, 4.0), "out": out})
	for e in EXTRAS:
		var h: Dictionary = houses[e[0]]
		var o: Vector2 = h.out
		var along := Vector2(-o.y, o.x)
		var at2 := Vector2(h.position.x, h.position.z) + along * float(e[2]) + o * float(e[3])
		houses.append({"piece": e[1], "position": Vector3(at2.x, Terrain.height_at(at2.x, at2.y), at2.y),
			"yaw": h.yaw, "half": Vector2(1.8, 1.8), "out": o})
	var rng := RandomNumberGenerator.new()
	rng.seed = 1291
	var tries := 0
	while trees.size() < TREE_COUNT and tries < TREE_COUNT * 30:
		tries += 1
		var x := rng.randf_range(-Terrain.SIZE * 0.45, Terrain.SIZE * 0.45)
		var z2 := rng.randf_range(-Terrain.SIZE * 0.45, Terrain.SIZE * 0.45)
		if not _tree_ground(x, z2):
			continue
		var kind: String = TREE_KINDS[rng.randi() % TREE_KINDS.size()]
		# Pines on the hills, olives and oaks lower down, cypress by the houses.
		var h2 := Terrain.height_at(x, z2)
		if kind == "olive" and h2 > 14.0:
			kind = "stone_pine"
		trees.append({"kind": kind, "position": Vector3(x, h2 - 0.05, z2), "yaw": rng.randf() * TAU,
			"scale": rng.randf_range(0.8, 1.2)})


## True where a tree may stand: open country, off the road, clear of houses and of each other.
func _tree_ground(x: float, z: float) -> bool:
	if Terrain.wildness(x, z) < 0.6 or Terrain.road_mask(x, z) > 0.0:
		return false
	if absf(x - Terrain.road_x(z)) < 9.0 and z > 10.0:
		return false
	if Terrain.slope_at(x, z) > 0.55:
		return false
	for h in houses:
		if Vector2(h.position.x - x, h.position.z - z).length() < 9.0:
			return false
	for t in trees:
		if Vector2(t.position.x - x, t.position.z - z).length() < 4.5:
			return false
	return true


func _place_buildings(_kit: Dictionary) -> void:
	var cache := {}
	for h in houses:
		var path: String = DIR + String(h.piece) + ".glb"
		if not cache.has(path):
			cache[path] = load(path) if ResourceLoader.exists(path) else null
		if cache[path] == null:
			continue
		var node: Node3D = (cache[path] as PackedScene).instantiate()
		node.position = h.position
		node.rotation.y = h.yaw
		add_child(node)
		preload("res://world/materials.gd").apply_to(node)
		for m in node.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).create_trimesh_collision()


func _place_trees() -> void:
	var near_cache := {}
	var far_cache := {}
	for t in trees:
		var kind: String = t.kind
		var near_path := DIR + "trees/" + kind + ".glb"
		var far_path := DIR + "trees/" + kind + "_far.glb"
		if not near_cache.has(kind):
			near_cache[kind] = load(near_path) if ResourceLoader.exists(near_path) else null
			far_cache[kind] = load(far_path) if ResourceLoader.exists(far_path) else null
		if near_cache[kind] == null:
			continue
		var holder := Node3D.new()
		holder.position = t.position
		holder.rotation.y = t.yaw
		holder.scale = Vector3.ONE * t.scale
		add_child(holder)
		var near: Node3D = (near_cache[kind] as PackedScene).instantiate()
		holder.add_child(near)
		_fade(near, 0.0, TREE_FAR if far_cache[kind] else 400.0)
		if far_cache[kind]:
			var far: Node3D = (far_cache[kind] as PackedScene).instantiate()
			holder.add_child(far)
			_fade(far, TREE_FAR, 600.0)
		preload("res://world/materials.gd").apply_to(near)
		# The trunk stops you; the canopy does not.
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.35
		cyl.height = 4.0
		cs.shape = cyl
		cs.position.y = 2.0
		body.add_child(cs)
		holder.add_child(body)


func _fade(root: Node, begin: float, end: float) -> void:
	for m in root.find_children("*", "GeometryInstance3D", true, false):
		var g := m as GeometryInstance3D
		g.visibility_range_begin = begin
		g.visibility_range_end = end
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		g.visibility_range_begin_margin = 4.0 if begin > 0.0 else 0.0
		g.visibility_range_end_margin = 4.0


func _add_people() -> void:
	var parent := get_parent()
	# Horses: one tied outside the gate, one by the first houses, one in the ward stable.
	var Horse := load("res://world/horse.gd")
	for spot in [[Vector3(6.0, 0.0, 25.0), PI * 0.5], [Vector3(Terrain.road_x(44.0) + 5.0, 0.0, 44.0), 0.3],
			[Vector3(15.2, 0.05, -6.2), PI * 0.5]]:
		var horse: CharacterBody3D = Horse.new()
		var p: Vector3 = spot[0]
		if p.z > 20.0:
			p.y = Terrain.height_at(p.x, p.z) + 0.05
		horse.position = p
		horse.rotation.y = spot[1]
		parent.add_child(horse)
	var lines := ["villager_a", "villager_b", "villager_c"]
	var i := 0
	for w in WALKERS:
		var route: Array = []
		var z: float = w[2]
		var step := 12.0 if w[3] > w[2] else -12.0
		while (step > 0.0 and z <= w[3]) or (step < 0.0 and z >= w[3]):
			var x := Terrain.road_x(z) + (0.9 if step > 0.0 else -0.9)
			route.append(Vector3(x, Terrain.height_at(x, z) + 0.05, z))
			z += step
		# Walk there and back.
		var back := route.duplicate()
		back.reverse()
		route.append_array(back.slice(1, back.size() - 1))
		var n := _person(w[0], w[1], route[0], lines[i % lines.size()], route)
		walkers.append(n)
		parent.add_child(n)
		i += 1
	for w in WORKERS:
		var h: Dictionary = houses[w[2]]
		var o: Vector2 = h.out
		var spot := Vector2(h.position.x, h.position.z) - o * 4.5
		var at := Vector3(spot.x, Terrain.height_at(spot.x, spot.y) + 0.05, spot.y)
		var round_trip := [at, at + Vector3(o.y, 0, -o.x) * 3.0]
		for k in round_trip.size():
			round_trip[k].y = Terrain.height_at(round_trip[k].x, round_trip[k].z) + 0.05
		var n2 := _person(w[0], w[1], at, lines[i % lines.size()], round_trip)
		parent.add_child(n2)
		i += 1


func _person(who: String, tint: Color, at: Vector3, talk: String, route: Array) -> CharacterBody3D:
	var n: CharacterBody3D = Npc.new()
	n.kind = "commoner"
	n.role = "commoner"
	n.display_name = who
	n.dialogue = "res://story/dialogue/%s.json" % talk
	n.purse = 2 + (hash(who) % 7 + 7) % 7
	n.tint = tint
	n.route = route
	n.position = at
	return n
