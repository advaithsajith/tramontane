extends RefCounted
## Cloth that swings: builds a SpringBoneSimulator3D from bones the character
## artist named cloth_<group>_<chain>_<n> (for example cloth_skirt_fl_1..3),
## with capsules on the legs so a skirt drapes over a striding thigh instead of
## passing through it.

const PREFIX := "cloth_"
const SIM_NAME := "ClothSim"

## Leg bones that push cloth away, with capsule radius in metres.
const LEG_COLLIDERS := {
	"DEF-thigh.L": 0.095, "DEF-thigh.R": 0.095,
	"DEF-shin.L": 0.07, "DEF-shin.R": 0.07,
}

## Feel of the cloth. Heavy wool: slow to follow, quick to settle.
const STIFFNESS := 0.35
const DRAG := 0.45
const GRAVITY := 1.4
const JOINT_RADIUS := 0.035


## Returns { "cloth_skirt_fl": ["cloth_skirt_fl_1", "cloth_skirt_fl_2", ...] }.
static func find_chains(skeleton: Skeleton3D) -> Dictionary:
	var numbered := {}
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		if not bone.begins_with(PREFIX):
			continue
		var cut := bone.rfind("_")
		var number := bone.substr(cut + 1)
		if cut <= PREFIX.length() or not number.is_valid_int():
			continue
		var chain := bone.substr(0, cut)
		if not numbered.has(chain):
			numbered[chain] = []
		numbered[chain].append([number.to_int(), bone])
	var chains := {}
	for chain in numbered:
		var entries: Array = numbered[chain]
		entries.sort_custom(func(a, b): return a[0] < b[0])
		var names: Array = []
		for e in entries:
			names.append(e[1])
		if names.size() >= 2:
			chains[chain] = names
	return chains


## Adds (or returns the existing) simulator under the skeleton. Null when the
## skeleton has no cloth bones.
static func setup(skeleton: Skeleton3D) -> SpringBoneSimulator3D:
	var existing := skeleton.get_node_or_null(SIM_NAME) as SpringBoneSimulator3D
	if existing:
		return existing
	var chains := find_chains(skeleton)
	if chains.is_empty():
		return null
	var sim := SpringBoneSimulator3D.new()
	sim.name = SIM_NAME
	skeleton.add_child(sim)

	for bone in LEG_COLLIDERS:
		var idx := skeleton.find_bone(bone)
		if idx < 0:
			continue
		var length := _bone_length(skeleton, idx)
		if length <= 0.0:
			continue
		var radius: float = LEG_COLLIDERS[bone]
		var capsule := SpringBoneCollisionCapsule3D.new()
		capsule.name = "Col_" + bone.replace(".", "_").replace("-", "_")
		sim.add_child(capsule)
		capsule.bone_name = bone
		capsule.radius = radius
		capsule.height = length + radius * 2.0
		# Bones run along their own +Y; centre the capsule on the bone.
		capsule.position_offset = Vector3(0.0, length * 0.5, 0.0)

	var keys := chains.keys()
	keys.sort()
	sim.setting_count = keys.size()
	for i in keys.size():
		var names: Array = chains[keys[i]]
		sim.set_root_bone_name(i, names[0])
		sim.set_end_bone_name(i, names[names.size() - 1])
		# Let the last bone swing too, as if the cloth carried on below it.
		sim.set_extend_end_bone(i, true)
		sim.set_end_bone_length(i, 0.2)
		sim.set_radius(i, JOINT_RADIUS)
		sim.set_stiffness(i, STIFFNESS)
		sim.set_drag(i, DRAG)
		sim.set_gravity(i, GRAVITY)
		sim.set_enable_all_child_collisions(i, true)
	return sim


## Distance from a bone to its first child, in the bone's rest pose.
static func _bone_length(skeleton: Skeleton3D, idx: int) -> float:
	var children := skeleton.get_bone_children(idx)
	if children.is_empty():
		return 0.0
	return skeleton.get_bone_rest(children[0]).origin.length()
