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
	# The sheathed sword at the hip is the same weapon; it is now in the hand.
	for mesh in skeleton.find_children("sword", "MeshInstance3D", true, false):
		mesh.visible = false
	return hold
