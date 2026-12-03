extends SceneTree
## Diagnostic (not part of the suite): plays each attack and records where the
## sword tip travels in the knight's own frame (x right, y up, z forward), and
## how close it comes to a body standing 1.0 / 1.3 / 1.6 m straight ahead.
##   GODOT --headless --path game -s res://tests/probe_swing_paths.gd

func _initialize() -> void:
	_run.call_deferred()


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
	var pc: Node = player.get_node("Combat")
	player.set_view("third")
	for dir in ["right", "left", "overhead", "thrust"]:
		pc.fighter.revive()
		player.set_look(0.0, 0.0)
		player.face_look()
		for i in 10:
			await physics_frame
		pc.attack(dir)
		var path: Array = []
		var states: Array = []
		for i in 90:
			await physics_frame
			var pts: Array = pc._blade_points()
			if pts.is_empty():
				continue
			var inv: Transform3D = player.global_transform.affine_inverse()
			var tip: Vector3 = inv * (pts[1] as Vector3)
			var hilt: Vector3 = inv * (pts[0] as Vector3)
			path.append([pc.fighter.state, hilt, tip])
		var report := "%s:" % dir
		for d in [1.0, 1.3, 1.6]:
			var axis_lo := Vector3(0, 0.25, -d)
			var axis_hi := Vector3(0, 1.72, -d)
			var best := INF
			var best_state := ""
			for p in path:
				for k in 6:
					var q: Vector3 = (p[1] as Vector3).lerp(p[2], 0.15 + 0.85 * k / 5.0)
					var g := q.distance_to(Geometry3D.get_closest_point_to_segment(q, axis_lo, axis_hi)) - 0.3
					if g < best:
						best = g
						best_state = p[0]
			report += "  %.1fm gap %.2f (%s)" % [d, best, best_state]
		var xs: Array = path.map(func(p): return snappedf((p[2] as Vector3).x, 0.01))
		var zs: Array = path.map(func(p): return snappedf((p[2] as Vector3).z, 0.01))
		print("SWING ", report)
		print("SWING   tip x (right +): min %.2f max %.2f ; tip z (forward -): min %.2f max %.2f" % [xs.min(), xs.max(), zs.min(), zs.max()])
		var by_state := {}
		for p in path:
			by_state[p[0]] = by_state.get(p[0], 0) + 1
		print("SWING   frames per state: ", by_state)
		# Frame (from the attack's start) where the tip is furthest forward, and the clip fraction.
		var best_i := 0
		for i in path.size():
			if (path[i][2] as Vector3).z < (path[best_i][2] as Vector3).z:
				best_i = i
		var clip_frames: float = (pc.fighter.weapon().windup + pc.fighter.weapon().release + pc.fighter.weapon().recover) * 1.15 * 60.0
		print("SWING   furthest forward at frame %d (%s), clip fraction %.2f of %.0f frames" % [best_i, path[best_i][0], best_i / clip_frames, clip_frames])
	quit()
