extends RefCounted
## Puts a drawn weapon in a character's right hand and hides the sheathed one.

const HAND_BONE := "DEF-hand.R"
const NODE_NAME := "WeaponInHand"

## Scanned weapon models and how each sits in the grip: offset (m) and
## rotation (degrees) relative to the hand bone, and scale.
const MODELS := {
	"arming_sword": {"file": "res://assets/props/antique_estoc/antique_estoc_2k.gltf",
		"offset": Vector3(0.0, 0.09, 0.02), "rotation": Vector3(-90.0, 0.0, 0.0), "scale": 0.82},
	"mace": {"file": "res://assets/props/ornate_medieval_mace/mace.gltf",
		"offset": Vector3(0.0, 0.09, 0.02), "rotation": Vector3(0.0, 0.0, 0.0), "scale": 1.0},
	"axe": {"file": "res://assets/props/wooden_axe_02/axe_lean.gltf",
		"offset": Vector3(0.0, 0.09, 0.02), "rotation": Vector3(0.0, 0.0, 0.0), "scale": 1.0},
}
const FALLBACK := {"goblin_blade": "arming_sword", "spear": "arming_sword", "longsword": "arming_sword"}


static func attach(skeleton: Skeleton3D, weapon_id: String) -> Node3D:
	var old := skeleton.get_node_or_null(NODE_NAME)
	if old:
		old.free()
	if weapon_id == "fists":
		return null
	if weapon_id == "plank":
		var h := BoneAttachment3D.new()
		h.name = NODE_NAME
		skeleton.add_child(h)
		h.bone_name = HAND_BONE
		var plank := _plank()
		plank.position = Vector3(0.0, 0.05, 0.02)
		plank.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		h.add_child(plank)
		_measure_blade(h, plank)
		for mesh in skeleton.find_children("sword", "MeshInstance3D", true, false):
			mesh.visible = false
		return h
	var id: String = FALLBACK.get(weapon_id, weapon_id)
	if not MODELS.has(id) or skeleton.find_bone(HAND_BONE) < 0:
		return null
	var cfg: Dictionary = MODELS[id]
	if not ResourceLoader.exists(cfg.file):
		return null
	var hold := BoneAttachment3D.new()
	hold.name = NODE_NAME
	skeleton.add_child(hold)
	hold.bone_name = HAND_BONE
	var model: Node3D = (load(cfg.file) as PackedScene).instantiate()
	hold.add_child(model)
	model.position = cfg.offset
	model.rotation_degrees = cfg.rotation
	var k: float = cfg.scale * (0.7 if weapon_id == "goblin_blade" else (1.3 if weapon_id == "longsword" else 1.0))
	model.scale = Vector3.ONE * k
	_measure_blade(hold, model)
	# The sheathed sword at the hip is the same weapon; it is now in the hand.
	for mesh in skeleton.find_children("sword", "MeshInstance3D", true, false):
		mesh.visible = false
	return hold


## Finds the weapon's long axis from its meshes and stores the hilt and tip as
## points in the hand attachment's space (meta "blade" = [hilt, tip]), for the
## blade trace. The hilt is the end nearer the hand.
static func _measure_blade(hold: Node3D, model: Node3D) -> void:
	var box := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		# Transform from the mesh into the hold's space, through the local chain.
		var xf := Transform3D.IDENTITY
		var n: Node = m
		while n != hold and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var b := xf * m.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return
	var axis := box.get_longest_axis_index()
	var c := box.get_center()
	var a := c
	var z := c
	a[axis] = box.position[axis]
	z[axis] = box.end[axis]
	if a.length() > z.length():
		var t := a
		a = z
		z = t
	hold.set_meta(&"blade", [a, z])


## A rough board for the plank weapon: about 1.2 m, nailed-together look.
static func _plank() -> Node3D:
	var holder := Node3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.09, 0.035, 1.25)
	mi.mesh = box
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.3, 0.19)
	m.roughness = 0.9
	mi.material_override = m
	mi.position = Vector3(0, 0, 0.55)
	holder.add_child(mi)
	return holder


## A model of the weapon as a loose object (lying on the ground).
static func loose_model(weapon_id: String) -> Node3D:
	if weapon_id == "helmet":
		return _loose_helmet()
	if weapon_id == "plank":
		var p := _plank()
		p.position = Vector3(0, 0, -0.55)
		return p
	var id: String = FALLBACK.get(weapon_id, weapon_id)
	if not MODELS.has(id) or not ResourceLoader.exists(MODELS[id].file):
		return null
	var cfg: Dictionary = MODELS[id]
	var holder := Node3D.new()
	var model: Node3D = (load(cfg.file) as PackedScene).instantiate()
	model.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	model.position = Vector3(0, 0, -0.4)
	model.scale = Vector3.ONE * float(cfg.scale) * (0.7 if weapon_id == "goblin_blade" else 1.0)
	holder.add_child(model)
	return holder


static func length_of(weapon_id: String) -> float:
	return {"helmet": 0.3, "plank": 1.25, "longsword": 1.3, "spear": 1.9, "goblin_blade": 0.75, "mace": 0.8, "axe": 0.85}.get(weapon_id, 1.05)


## A great helm lying on the ground: a steel pot with a dark eye slit.
static func _loose_helmet() -> Node3D:
	var holder := Node3D.new()
	var pot := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.135
	cyl.height = 0.3
	pot.mesh = cyl
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.55, 0.56, 0.58)
	steel.metallic = 0.9
	steel.roughness = 0.35
	pot.material_override = steel
	pot.rotation_degrees = Vector3(90, 0, 0)
	holder.add_child(pot)
	var slit := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.2, 0.02, 0.03)
	slit.mesh = box
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.02, 0.02)
	slit.material_override = dark
	slit.position = Vector3(0, 0.13, 0.05)
	holder.add_child(slit)
	return holder

