extends RefCounted
## Spring-bone cloth set up from bone names (cloth_<group>_<chain>_<n>).

const Cloth := preload("res://characters/character_cloth.gd")


func _add(skel: Skeleton3D, bone: String, parent: String, offset: Vector3) -> int:
	var idx := skel.add_bone(bone)
	if parent != "":
		skel.set_bone_parent(idx, skel.find_bone(parent))
	skel.set_bone_rest(idx, Transform3D(Basis.IDENTITY, offset))
	skel.set_bone_pose_position(idx, offset)
	return idx


func _make_skeleton(with_cloth: bool) -> Skeleton3D:
	var skel := Skeleton3D.new()
	_add(skel, "root", "", Vector3.ZERO)
	_add(skel, "DEF-hips", "root", Vector3(0, 1.0, 0))
	for side in ["L", "R"]:
		var x := 0.1 if side == "L" else -0.1
		_add(skel, "DEF-thigh." + side, "DEF-hips", Vector3(x, 0, 0))
		_add(skel, "DEF-shin." + side, "DEF-thigh." + side, Vector3(0, 0.45, 0))
		_add(skel, "DEF-foot." + side, "DEF-shin." + side, Vector3(0, 0.42, 0))
	if with_cloth:
		# Deliberately added out of order to prove chains are sorted by number.
		_add(skel, "cloth_skirt_fl_1", "DEF-hips", Vector3(0.12, 0, 0.12))
		_add(skel, "cloth_skirt_fl_2", "cloth_skirt_fl_1", Vector3(0, 0.25, 0))
		_add(skel, "cloth_skirt_fl_3", "cloth_skirt_fl_2", Vector3(0, 0.25, 0))
		_add(skel, "cloth_skirt_br_1", "DEF-hips", Vector3(-0.12, 0, -0.12))
		_add(skel, "cloth_skirt_br_2", "cloth_skirt_br_1", Vector3(0, 0.25, 0))
		_add(skel, "cloth_skirt_br_3", "cloth_skirt_br_2", Vector3(0, 0.25, 0))
	return skel


func run(t) -> void:
	var plain := _make_skeleton(false)
	t.root.add_child(plain)
	t.check(Cloth.find_chains(plain).is_empty(), "a skeleton without cloth bones has no chains")
	t.check(Cloth.setup(plain) == null, "setup does nothing without cloth bones")
	t.check(plain.get_child_count() == 0, "nothing is added to a skeleton without cloth bones")
	plain.queue_free()

	var skel := _make_skeleton(true)
	t.root.add_child(skel)
	var chains: Dictionary = Cloth.find_chains(skel)
	t.check(chains.size() == 2, "two chains are found (got %d)" % chains.size())
	t.check(chains.get("cloth_skirt_fl") == ["cloth_skirt_fl_1", "cloth_skirt_fl_2", "cloth_skirt_fl_3"],
		"a chain lists its bones in order")

	var sim: SpringBoneSimulator3D = Cloth.setup(skel)
	t.check(sim != null and sim.get_parent() == skel, "the simulator is a child of the skeleton")
	if sim == null:
		skel.queue_free()
		return
	t.check(sim.setting_count == 2, "one setting per chain")
	var roots := [sim.get_root_bone_name(0), sim.get_root_bone_name(1)]
	var ends := [sim.get_end_bone_name(0), sim.get_end_bone_name(1)]
	t.check(roots.has("cloth_skirt_fl_1") and roots.has("cloth_skirt_br_1"), "chains start at bone 1")
	t.check(ends.has("cloth_skirt_fl_3") and ends.has("cloth_skirt_br_3"), "chains end at the last bone")
	t.check(sim.are_all_child_collisions_enabled(0), "chains collide with the leg capsules")
	var capsules := sim.find_children("*", "SpringBoneCollisionCapsule3D", true, false)
	t.check(capsules.size() == 4, "thighs and shins each get a capsule (got %d)" % capsules.size())
	var thigh: SpringBoneCollisionCapsule3D = null
	for c in capsules:
		if c.bone_name == "DEF-thigh.L":
			thigh = c
	t.check(thigh != null, "a capsule is bound to the left thigh")
	if thigh:
		t.near(thigh.height, 0.45 + thigh.radius * 2.0, 0.02, "the thigh capsule spans the thigh bone")
	t.check(Cloth.setup(skel) == sim, "setting up twice reuses the simulator")

	# Swing the body sideways: the skirt must lag behind, i.e. its bones rotate.
	# Modifier results only exist while the skeleton is being updated, so they
	# are read from the simulator's own signal.
	var idx := skel.find_bone("cloth_skirt_fl_1")
	var seen := [0.0]
	var probe := func() -> void:
		seen[0] = maxf(seen[0], skel.get_bone_pose_rotation(idx).angle_to(Quaternion.IDENTITY))
	sim.modification_processed.connect(probe)
	for i in 4:
		await t.process_frame
	for i in 12:
		skel.position.x += 0.15
		await t.process_frame
	sim.modification_processed.disconnect(probe)
	var moved: float = seen[0]
	t.check(moved > 0.01, "the skirt swings when the body moves (max %.4f rad)" % moved)
	skel.queue_free()

	# The real player: the knight's six skirt chains are simulated.
	var player: Node = (load("res://player/player.tscn") as PackedScene).instantiate()
	t.root.add_child(player)
	await t.process_frame
	var sims := player.find_children("ClothSim", "SpringBoneSimulator3D", true, false)
	t.check(sims.size() == 1, "the player's knight has a cloth simulator")
	if sims.size() == 1:
		t.check(sims[0].setting_count == 6, "all six skirt chains are simulated (got %d)" % sims[0].setting_count)
	player.queue_free()
	await t.process_frame
