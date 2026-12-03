extends Node3D
## The castle ward. Places the kit pieces listed in
## res://assets/courtyard/layout.json, binds their materials, gives them
## collision, lights the torches and spawns the player.

const KIT_DIR := "res://assets/courtyard/"
const LAYOUT_PATH := "res://assets/courtyard/layout.json"
const PROPS_LAYOUT_PATH := "res://assets/courtyard/props_layout.json"
const PLAYER_SCENE := "res://player/player.tscn"
const TORCH_SCENE := preload("res://world/torch.tscn")
const WorldMaterials := preload("res://world/materials.gd")

## Pieces too small or thin to be worth collision.
const NO_COLLISION := ["torch_sconce", "banner"]

var player: Node3D
var _voxel: VoxelGI
var _voxel_baked := false


func _ready() -> void:
	var layout := _read_json(LAYOUT_PATH)
	_place_pieces(layout.get("placements", []))
	place_props(_read_json(PROPS_LAYOUT_PATH).get("props", []))
	var spawn: Marker3D = $SpawnPoint
	var sp: Dictionary = layout.get("spawn", {})
	if sp.has("position"):
		spawn.position = _vec(sp.position)
		spawn.rotation_degrees.y = float(sp.get("rotation_y_deg", 0.0))
	_add_voxel_gi()
	Audio.add_world_audio(self)
	Graphics.changed.connect(_on_graphics_changed)
	_on_graphics_changed()
	if ResourceLoader.exists(PLAYER_SCENE):
		player = (load(PLAYER_SCENE) as PackedScene).instantiate()
		add_child(player)
		player.global_position = spawn.global_position
		player.global_rotation.y = spawn.global_rotation.y
		player.set("spawn_position", spawn.global_position)
		if player.has_method("set_look"):
			player.set_look(spawn.global_rotation.y, 0.0)
	# The battle arena: enemies come from the keep steps and the far corners.
	var arena: Node = preload("res://arena/arena.gd").new()
	arena.spawn_points = [Vector3(0, 0.1, -9.0), Vector3(-11, 0.1, -6), Vector3(11, 0.1, 2), Vector3(-10, 0.1, 9)]
	add_child(arena)
	add_child(preload("res://ui/hud.gd").new())
	var menu: CanvasLayer = preload("res://ui/menu.gd").new()
	# Scripted runs (tests, screenshots, benchmarks) go straight into play.
	menu.auto_open = DisplayServer.get_name() != "headless" and Debug.args.size() <= 1
	add_child(menu)
	add_child(preload("res://world/ward_people.gd").new())
	# The countryside beyond the gate.
	add_child(preload("res://world/terrain.gd").new())
	add_child(preload("res://world/grass.gd").new())
	add_child(preload("res://world/village.gd").new())
	add_child(preload("res://world/quest_world.gd").new())
	add_child(preload("res://world/outlaw.gd").new())
	_scatter_planks.call_deferred()


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("courtyard: %s is missing" % path)
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		return data
	push_error("courtyard: %s is not a JSON object" % path)
	return {}


static func _vec(a) -> Vector3:
	if a is Array and a.size() == 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


func _place_pieces(pieces: Array) -> void:
	var holder: Node3D = $Pieces
	var cache := {}
	for entry in pieces:
		if not (entry is Dictionary) or not entry.has("piece"):
			continue
		var piece_name: String = entry.piece
		if not cache.has(piece_name):
			var path := KIT_DIR + piece_name + ".glb"
			cache[piece_name] = load(path) if ResourceLoader.exists(path) else null
			if cache[piece_name] == null:
				push_error("courtyard: kit piece '%s' is missing" % piece_name)
		var packed: PackedScene = cache[piece_name]
		if packed == null:
			continue
		var node: Node3D = packed.instantiate()
		node.name = "%s_%d" % [piece_name, holder.get_child_count()]
		holder.add_child(node)
		node.position = _vec(entry.get("position", [0, 0, 0]))
		node.rotation_degrees.y = float(entry.get("rotation_y_deg", 0.0))
		WorldMaterials.apply_to(node)
		if piece_name not in NO_COLLISION:
			_add_collision(node)
		_light_torches(node)


## Places scanned props. Each entry: file, position [x,y,z], optional
## rotation_deg [x,y,z], scale, collision ("convex", "trimesh" or "none").
## Returns how many were placed; bad entries are skipped with a warning.
func place_props(entries: Array) -> int:
	var holder: Node3D = get_node_or_null("Props")
	if holder == null:
		holder = Node3D.new()
		holder.name = "Props"
		add_child(holder)
	var cache := {}
	var placed := 0
	for entry in entries:
		if not (entry is Dictionary) or not entry.has("file"):
			push_warning("courtyard: skipping a malformed prop entry")
			continue
		var path: String = entry.file
		if not cache.has(path):
			cache[path] = load(path) if ResourceLoader.exists(path) else null
			if cache[path] == null:
				push_warning("courtyard: prop '%s' is missing" % path)
		var packed: PackedScene = cache[path]
		if packed == null:
			continue
		var node: Node3D = packed.instantiate()
		node.name = "%s_%d" % [path.get_file().get_basename(), holder.get_child_count()]
		holder.add_child(node)
		node.position = _vec(entry.get("position", [0, 0, 0]))
		node.rotation_degrees = _vec(entry.get("rotation_deg", [0, 0, 0]))
		node.scale = Vector3.ONE * float(entry.get("scale", 1.0))
		match str(entry.get("collision", "none")):
			"convex":
				for m in _meshes(node):
					m.create_convex_collision(true, true)
					# Small props (barrels, the well, carts) live on layer 4: people
					# bump into them, the camera passes through (walls stop it).
					for b in m.find_children("*", "StaticBody3D", true, false):
						(b as StaticBody3D).collision_layer = 4
			"trimesh":
				_add_collision(node)
		placed += 1
	return placed


static func _meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D and node.mesh:
		out.append(node)
	for m in node.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).mesh:
			out.append(m)
	return out


func _add_collision(node: Node3D) -> void:
	var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh:
			mi.create_trimesh_collision()


func _light_torches(node: Node3D) -> void:
	var marks: Array[Node] = node.find_children("flame*", "Node3D", true, false)
	for mark in marks:
		var torch: Node3D = TORCH_SCENE.instantiate()
		mark.add_child(torch)


func _add_voxel_gi() -> void:
	_voxel = VoxelGI.new()
	_voxel.name = "VoxelGI"
	_voxel.size = Vector3(48.0, 24.0, 44.0)
	_voxel.position = Vector3(0.0, 10.0, 0.0)
	_voxel.subdiv = VoxelGI.SUBDIV_128
	_voxel.add_to_group("voxel_gi")
	_voxel.visible = false
	add_child(_voxel)


func _on_graphics_changed() -> void:
	if Graphics.current_gi == "voxel" and not _voxel_baked and DisplayServer.get_name() != "headless":
		_voxel_baked = true
		_voxel.visible = true
		_voxel.bake($Pieces)


## Loose boards about the yard and the village: anyone can fight with them.
const PLANKS := [Vector3(6.5, 0.4, 3.5), Vector3(-3.0, 0.4, 8.5), Vector3(9.5, 0.4, -5.5), Vector3(-11.0, 0.4, 2.0)]
const VILLAGE_PLANK_Z := [48.0, 76.0, 104.0]


func _scatter_planks() -> void:
	var WW := preload("res://world/world_weapon.gd")
	for at in PLANKS:
		WW.spawn(self, "plank", at, Vector3.ZERO)
	if find_child("Terrain", true, false):
		var T = load("res://world/terrain.gd")
		for z in VILLAGE_PLANK_Z:
			var x: float = T.road_x(z) + 4.5
			WW.spawn(self, "plank", Vector3(x, T.height_at(x, z) + 0.4, z), Vector3.ZERO)

