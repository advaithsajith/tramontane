extends RefCounted
## Death ragdolls: when a fighter dies the body goes limp from the pose it was in
## and is knocked along the killing blow, then falls under physics onto whatever
## is there.
##
## Adapted from RagdollBuilder / RagdollProfile in DanilKhmyrov/godot-active-ragdoll
## (MIT, Copyright (c) 2026 Danil Khmyrov; see CREDITS.md): capsules from each bone
## to the next, cone joints at the hips/spine/shoulders/neck, hinges at knees and
## elbows. Here the bone names are the knight rig's (Rigify DEF-*) and only the
## dead go limp (no muscles). Follows Godot's PhysicalBoneSimulator3D docs.

const LAYER := 8          ## ragdoll bodies: collide with the world (1) and props (4)
const MASK := 1 | 4

## bone -> [to (bone or length), radius, mass, joint, limits]
const PROFILE := {
	"DEF-hips": ["DEF-spine.001", 0.12, 11.0, "", []],
	"DEF-spine.001": ["DEF-spine.002", 0.11, 7.0, "cone", [15, 12]],
	"DEF-spine.002": ["DEF-spine.003", 0.12, 7.0, "cone", [10, 8]],
	"DEF-spine.003": ["DEF-neck", 0.13, 9.0, "cone", [10, 8]],
	"DEF-head": [0.2, 0.1, 5.0, "cone", [40, 45]],
	"DEF-upper_arm.L": ["DEF-forearm.L", 0.05, 2.5, "cone", [95, 40]],
	"DEF-forearm.L": ["DEF-hand.L", 0.045, 1.6, "hinge", [0, 140]],
	"DEF-upper_arm.R": ["DEF-forearm.R", 0.05, 2.5, "cone", [95, 40]],
	"DEF-forearm.R": ["DEF-hand.R", 0.045, 1.6, "hinge", [0, 140]],
	"DEF-thigh.L": ["DEF-shin.L", 0.075, 9.0, "cone", [55, 20]],
	"DEF-shin.L": ["DEF-foot.L", 0.055, 4.0, "hinge", [0, 140]],
	"DEF-foot.L": ["DEF-toe.L", 0.045, 1.0, "cone", [25, 10]],
	"DEF-thigh.R": ["DEF-shin.R", 0.075, 9.0, "cone", [55, 20]],
	"DEF-shin.R": ["DEF-foot.R", 0.055, 4.0, "hinge", [0, 140]],
	"DEF-foot.R": ["DEF-toe.R", 0.045, 1.0, "cone", [25, 10]],
}
const KNEE_SIGN := 1.0
const ELBOW_SIGN := -1.0


## Builds the ragdoll on `skeleton` (once) and lets it fall, pushed by `push`
## (world-space impulse on the chest). Returns the simulator, or null.
static func start(skeleton: Skeleton3D, push: Vector3) -> PhysicalBoneSimulator3D:
	if skeleton == null or skeleton.find_bone("DEF-hips") < 0:
		return null
	# Godot's physics can't simulate bodies under a scaled parent: a goblin
	# (scale 0.72) blew apart. Scaled characters keep their death clip.
	var s := skeleton.global_transform.basis.get_scale()
	if absf(s.x - 1.0) > 0.06 or absf(s.y - 1.0) > 0.06:
		return null
	var sim: PhysicalBoneSimulator3D = skeleton.get_node_or_null("DeathRagdoll")
	if sim == null:
		sim = _build(skeleton)
	for pb in sim.get_children():
		if pb is PhysicalBone3D:
			pb.collision_layer = LAYER
			pb.collision_mask = MASK
	sim.active = true
	sim.physical_bones_start_simulation()
	# The bones only become live bodies on the next physics step: an impulse given
	# now is lost (a thrown man fell where he stood). Give every bone the blow's
	# velocity a step later, so the whole body flies together.
	var total := 0.0
	for pb in sim.get_children():
		if pb is PhysicalBone3D:
			total += pb.mass
	var vel := push / maxf(total, 1.0) * 6.0
	if OS.get_cmdline_user_args().has("--trace-ragdoll"):
		print("RAGDOLL push %.1f total mass %.1f vel %.2f" % [push.length(), total, vel.length()])
		var tr := skeleton.get_tree().create_timer(0.3)
		tr.timeout.connect(func() -> void:
			if is_instance_valid(sim):
				var hb: PhysicalBone3D = sim.get_node_or_null("PB_DEF-hips")
				if hb:
					print("RAGDOLL hips speed after 0.3 s %.1f m/s" % hb.linear_velocity.length()))
		for k in range(1, 10):
			var tk := skeleton.get_tree().create_timer(0.2 * k)
			tk.timeout.connect(func() -> void:
				if is_instance_valid(sim):
					var hb2: PhysicalBone3D = sim.get_node_or_null("PB_DEF-hips")
					if hb2:
						print("RAGDOLL t=%.1f hips %s v %.1f layer %d mask %d sim_active %s" % [0.2 * k, hb2.global_position, hb2.linear_velocity.length(), hb2.collision_layer, hb2.collision_mask, sim.active]))
	skeleton.get_tree().physics_frame.connect(func() -> void:
		if not is_instance_valid(sim):
			return
		for pb in sim.get_children():
			if pb is PhysicalBone3D:
				(pb as PhysicalBone3D).linear_velocity = vel, CONNECT_ONE_SHOT)
	_cap_speed(sim, 4.0)
	return sim


## Safety net: no ragdoll bone may move faster than a thrown man (15 m/s) for
## the first seconds, so a solver hiccup can never fling a body across the map.
static func _cap_speed(sim: PhysicalBoneSimulator3D, seconds: float) -> void:
	var tree := sim.get_tree()
	var until := Engine.get_physics_frames() + int(seconds * Engine.physics_ticks_per_second)
	var cap := func() -> void:
		if not is_instance_valid(sim):
			return
		for pb in sim.get_children():
			if pb is PhysicalBone3D:
				var b := pb as PhysicalBone3D
				if b.linear_velocity.length() > 15.0:
					b.linear_velocity = b.linear_velocity.normalized() * 15.0
				if b.angular_velocity.length() > 25.0:
					b.angular_velocity = b.angular_velocity.normalized() * 25.0
	var tick := func() -> void:
		pass
	var conn := Callable()
	conn = func() -> void:
		cap.call()
		if Engine.get_physics_frames() > until and tree.physics_frame.is_connected(conn):
			tree.physics_frame.disconnect(conn)
	tree.physics_frame.connect(conn)


static func _build(skeleton: Skeleton3D) -> PhysicalBoneSimulator3D:
	var sim := PhysicalBoneSimulator3D.new()
	sim.name = "DeathRagdoll"
	sim.active = false
	skeleton.add_child(sim)
	for bone_name: String in PROFILE:
		var spec: Array = PROFILE[bone_name]
		var i := skeleton.find_bone(bone_name)
		if i < 0:
			continue
		var rest := skeleton.get_bone_global_rest(i)
		var dir: Vector3
		var length: float
		var to: Variant = spec[0]
		if to is String and skeleton.find_bone(to) >= 0:
			var d := skeleton.get_bone_global_rest(skeleton.find_bone(to)).origin - rest.origin
			length = d.length()
			dir = d / maxf(length, 0.001)
		else:
			length = float(to) if not (to is String) else 0.15
			dir = rest.basis.y.normalized()
		var radius: float = spec[1]
		var up := Vector3.BACK if absf(dir.dot(Vector3.BACK)) < 0.8 else Vector3.UP
		var frame := Basis.looking_at(dir, up)
		var half := length * 0.5
		var body_w := Transform3D(frame, rest.origin + dir * half)
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + bone_name
		pb.set("bone_name", bone_name)
		pb.mass = spec[2]
		pb.friction = 0.8
		pb.linear_damp = 0.3
		pb.angular_damp = 3.0
		pb.collision_layer = 0
		pb.collision_mask = 0
		pb.body_offset = rest.affine_inverse() * body_w
		pb.joint_offset = Transform3D(Basis.IDENTITY, Vector3(0, 0, half))
		pb.joint_rotation = Vector3(0, PI * 0.5, 0)
		var lim: Array = spec[4]
		match String(spec[3]):
			"cone":
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
				pb.set("joint_constraints/swing_span", float(lim[0]))
				pb.set("joint_constraints/twist_span", float(lim[1]))
			"hinge":
				# Measured: hinges on this rig fought the solver and the body blew
				# apart on landing (100-480 m/s). A cone keeps knees and elbows loose
				# but stable.
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
				pb.set("joint_constraints/swing_span", 70.0)
				pb.set("joint_constraints/twist_span", 10.0)
			_:
				pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = radius
		cap.height = maxf(length + radius * 0.5, radius * 2.0 + 0.01)
		cs.shape = cap
		cs.rotation = Vector3(PI * 0.5, 0, 0)
		pb.add_child(cs)
		sim.add_child(pb)
	return sim
