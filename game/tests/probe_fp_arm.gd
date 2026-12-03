extends SceneTree
## Diagnostic: in first person, where the swing driver asks the right hand to go
## versus where it ends up, in camera space (x right, y up, z forward), plus the
## shoulder and the arm's length.
##   GODOT --headless --path game -s res://tests/probe_fp_arm.gd

func _initialize() -> void:
	_run.call_deferred()


func _cam(cam: Transform3D, world: Vector3) -> Vector3:
	var v := cam.affine_inverse() * world
	return Vector3(snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(-v.z, 0.01))


func _run() -> void:
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	cs.shape = box
	floor_body.add_child(cs)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	player.capture_mouse = false
	root.add_child(player)
	for i in 20:
		await physics_frame
	player.set_view("first")
	player.set_look(0.0, 0.0)
	for i in 20:
		await physics_frame
	var pc: Node = player.get_node("Combat")
	var drv: Node = pc.driver
	var sk: Skeleton3D = player.skeleton()
	var hand := sk.find_bone("DEF-hand.R")
	var ua := sk.find_bone("DEF-upper_arm.R")
	var fa := sk.find_bone("DEF-forearm.R")
	var cam: Transform3D = player.camera.global_transform
	var sh := sk.global_transform * sk.get_bone_global_pose(ua).origin
	var l1 := sk.get_bone_global_pose(ua).origin.distance_to(sk.get_bone_global_pose(fa).origin) * sk.global_transform.basis.get_scale().x
	var l2 := sk.get_bone_global_pose(fa).origin.distance_to(sk.get_bone_global_pose(hand).origin) * sk.global_transform.basis.get_scale().x
	print("ARM shoulder (cam space) ", _cam(cam, sh), "  arm length %.2f (upper %.2f + fore %.2f)" % [l1 + l2, l1, l2])
	print("ARM skeleton scale ", sk.global_transform.basis.get_scale(), " driver active ", drv.active if drv else null)
	pc.attack("right")
	for i in 50:
		await physics_frame
		if i % 5 != 0:
			continue
		cam = player.camera.global_transform
		var want: Vector3 = sk.global_transform * drv.hand_target
		var got: Vector3 = sk.global_transform * sk.get_bone_global_pose(hand).origin
		print("ARM %2d %-7s want %s  got %s  miss %.2f m" % [i, pc.fighter.state, _cam(cam, want), _cam(cam, got), want.distance_to(got)])
	quit()
