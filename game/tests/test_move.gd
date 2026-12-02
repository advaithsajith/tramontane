extends RefCounted
## Shield slides, the glider and the thrown shield's mid-air bounce.


func _wait(t, seconds: float) -> void:
	for i in int(seconds * 60.0):
		await t.physics_frame


func _box(t, size: Vector3, at: Vector3, tilt_deg := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	body.position = at
	body.rotation_degrees.x = tilt_deg
	t.root.add_child(body)
	return body


func run(t) -> void:
	var flat := _box(t, Vector3(80, 1, 80), Vector3(0, -0.5, 0))
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	player.capture_mouse = false
	player.position = Vector3(0, 0.1, 0)
	t.root.add_child(player)
	await _wait(t, 0.3)
	var trav: Node = player.get_node_or_null("Traversal")
	t.check(trav != null, "the knight can slide, glide and throw his shield")
	if trav == null:
		return

	# --- sliding on the level slows, then stops ---
	player.velocity = Vector3(0, 0, -7)
	await t.physics_frame
	t.check(trav.start_slide() and trav.mode == "slide", "running, he drops onto his shield")
	var start_speed: float = trav.slide_speed
	await _wait(t, 1.0)
	t.check(trav.slide_speed < start_speed and trav.slide_speed > 0.0, "on the level the slide slows")
	await _wait(t, 12.0)
	t.check(trav.mode == "", "and comes to a stop")

	# --- downhill it speeds up ---
	var hill := _box(t, Vector3(10, 1, 80), Vector3(30, 8, 0), 14.0)
	await t.physics_frame
	# Top surface at z=-25 sits near y=14.7 (the -Z end is the high end).
	player.global_position = Vector3(30, 15.6, -25)
	await _wait(t, 1.0)
	# The slope falls toward +Z: rotating about X by +14 degrees lowers the +Z end.
	player.velocity = Vector3(0, 0, 5)
	await t.physics_frame
	var on_hill: bool = trav.start_slide()
	var s0: float = trav.slide_speed
	await _wait(t, 1.0)
	t.check(on_hill and trav.slide_speed > s0 + 2.0, "downhill the slide gathers speed (%.1f to %.1f)" % [s0, trav.slide_speed])
	trav.stop()
	hill.queue_free()

	# --- the glider ---
	player.global_position = Vector3(0, 25, 0)
	player.velocity = Vector3.ZERO
	player.set_look(0.0, 0.0)
	await _wait(t, 0.4)
	t.check(trav.open_glider() and trav.mode == "glide", "in the air the wing opens")
	var from := player.global_position
	await _wait(t, 2.0)
	t.check(player.velocity.y >= -trav.GLIDE_FALL - 0.05, "it holds the fall to a drift (%.2f m/s)" % player.velocity.y)
	var drift := Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length()
	t.check(drift > 10.0, "and carries him forward (%.1f m in 2 s)" % drift)
	trav.stop()

	# --- the thrown shield: a second jump in mid-air ---
	player.global_position = Vector3(0, 0.1, 10)
	player.velocity = Vector3.ZERO
	await _wait(t, 0.6)
	t.check(trav.throw_shield() and trav.shield_out != null, "R throws the shield")
	await _wait(t, 0.5)
	var hover: Vector3 = trav.shield_out.global_position
	player.global_position = hover + Vector3(0, 0.4, 0)
	player.velocity = Vector3(0, -2.0, 0)
	await _wait(t, 0.1)
	t.check(trav.bounces == 1 and player.velocity.y > 4.0, "landing on it in mid-air bounces him up again")
	await _wait(t, 3.0)
	t.check(trav.shield_out == null, "and the shield comes back to him")

	# --- Space in mid-air: the shield vault, once per jump ---
	player.global_position = Vector3(0, 6.0, 10)
	player.velocity = Vector3(0, -1.0, 0)
	await _wait(t, 0.1)
	trav.air_jumps = 0
	t.check(trav.shield_vault() and player.velocity.y > 4.0, "in mid-air he kicks off his shield and rises again")
	t.check(not trav.shield_vault(), "but only once per jump")
	await _wait(t, 3.0)
	t.check(player.is_on_floor() and trav.shield_out == null, "lands, and the shield is back on his arm")
	player.queue_free()
	flat.queue_free()
	await t.process_frame
