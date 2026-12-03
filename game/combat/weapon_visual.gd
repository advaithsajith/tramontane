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

