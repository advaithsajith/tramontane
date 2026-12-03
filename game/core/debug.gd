extends Node
## Debug layer: drives the game from command-line arguments so checks can be
## scripted. Active only in debug builds or with --debug-layer.
##   GODOT --path game -- --hour=13 --pos=0,0,5 --yaw=180 --shot=C:/x.png
##   GODOT --path game -- --bench=20 --out=C:/bench.json --preset=medium --gi=sdfgi

const FLOAT_KEYS := ["yaw", "pitch", "hour", "walk", "bench", "wave", "heat"]
const STRING_KEYS := ["shot", "out", "scene", "do"]
const ENUM_KEYS := {
	"view": ["first", "third"],
	"preset": ["low", "medium", "high"],
	"gi": ["sdfgi", "voxel", "none"],
}

var args: Dictionary = {}


func parse_args(raw: PackedStringArray) -> Dictionary:
	var out := {"frames": 90}
	for a in raw:
		if not a.begins_with("--") or not a.contains("="):
			continue
		var key := a.substr(2, a.find("=") - 2)
		var val := a.substr(a.find("=") + 1)
		if key == "pos":
			var parts := val.split(",")
			if parts.size() == 3 and parts[0].is_valid_float() and parts[1].is_valid_float() and parts[2].is_valid_float():
				out.pos = Vector3(parts[0].to_float(), parts[1].to_float(), parts[2].to_float())
		elif key == "res":
			var wh := val.split("x")
			if wh.size() == 2 and wh[0].is_valid_int() and wh[1].is_valid_int():
				out.res = Vector2i(wh[0].to_int(), wh[1].to_int())
		elif key == "off":
			out.off = Array(val.split(",", false))
		elif key == "frames":
			if val.is_valid_int():
				out.frames = val.to_int()
		elif key in FLOAT_KEYS:
			if val.is_valid_float():
				out[key] = val.to_float()
		elif key in STRING_KEYS:
			out[key] = val
		elif ENUM_KEYS.has(key):
			if val in ENUM_KEYS[key]:
				out[key] = val
	return out


func is_active() -> bool:
	return OS.is_debug_build() or OS.get_cmdline_user_args().has("--debug-layer")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not is_active() or DisplayServer.get_name() == "headless":
		return
	args = parse_args(OS.get_cmdline_user_args())
	if args.size() > 1:
		_run_script.call_deferred()


func _player() -> Node:
	return get_tree().get_first_node_in_group("player")


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _run_script() -> void:
	if args.has("res"):
		# Exact render size for benchmarks: a borderless window at the screen origin.
		var w := get_window()
		w.mode = Window.MODE_WINDOWED
		w.borderless = true
		w.size = args.res
		w.position = Vector2i.ZERO
	if args.has("scene"):
		get_tree().change_scene_to_file(args.scene)
	await _wait(3)
	if args.has("preset"):
		Graphics.apply_preset(args.preset)
	if args.has("gi"):
		Graphics.set_gi(args.gi)
	for feature in args.get("off", []):
		_switch_off(feature)
	if args.has("hour"):
		Clock.running = false
		Clock.set_hour(args.hour)
	var p := _player()
	if p:
		if args.has("pos"):
			var at: Vector3 = args.pos
			# Outdoors, stand on the ground rather than inside a hill.
			if get_tree().current_scene.find_child("Terrain", true, false):
				var T = load("res://world/terrain.gd")
				at.y = maxf(at.y, T.height_at(at.x, at.z) + 0.1)
			p.global_position = at
			p.velocity = Vector3.ZERO
		if args.has("view"):
			p.set_view(args.view)
		if args.has("yaw") or args.has("pitch"):
			p.set_look(deg_to_rad(args.get("yaw", 0.0)), deg_to_rad(args.get("pitch", 0.0)))
	await _wait(args.frames)
	var todo: String = args.get("do", "")
	if todo.begins_with("swing:") or todo == "guard":
		# Start a blow (or raise the guard) and photograph it part-way through.
		var pc: Node = p.get_node_or_null("Combat") if p else null
		if pc:
			if todo == "guard":
				Input.action_press("block")
			else:
				pc.attack(todo.get_slice(":", 1))
			await get_tree().create_timer(float(args.get("walk", 0.3))).timeout
			args.erase("walk")
	if todo == "swings":
		# For recording: one blow in each direction, a second and a half apart.
		var pc2: Node = p.get_node_or_null("Combat") if p else null
		for d in ["right", "left", "overhead", "thrust"]:
			if pc2:
				pc2.attack(d)
			await get_tree().create_timer(1.5).timeout
	if todo.begins_with("playbot:") and p:
		var bot: Node = load("res://core/playbot.gd").new()
		bot.scenario = todo.get_slice(":", 1)
		bot.out_path = String(args.get("out", ""))
		bot.start_wave = int(args.get("wave", 1))
		get_tree().current_scene.add_child(bot)
		return
	if todo == "trailer":
		var trailer: Node = load("res://core/trailer.gd").new()
		get_tree().current_scene.add_child(trailer)
		return
	if todo.begins_with("talk:"):
		await _wait(30)
		var who := get_tree().current_scene.find_child(todo.substr(5), true, false)
		var ui := get_tree().get_first_node_in_group("dialogue_ui")
		if who and ui:
			ui.open(who)
		await get_tree().create_timer(float(args.get("walk", 0.6))).timeout
		args.erase("walk")
	if todo == "holdup" and p:
		# A merchant on the road, the knight's sword up: "your purse or your life".
		var ol := get_tree().get_first_node_in_group(&"outlaw")
		if ol:
			ol.spawn_caravan(p.global_position.z - 9.0)
			await _wait(10)
			var mk: Node = ol.caravan[0]
			mk.global_position = p.global_position + Vector3(-sin(p.look_yaw), 0, -cos(p.look_yaw)) * 2.2
			mk.look_at(p.global_position, Vector3.UP)
			mk.rotation.x = 0.0
			for i in range(1, ol.caravan.size()):
				ol.caravan[i].global_position = mk.global_position + Vector3(1.6 * (1 if i == 1 else -1), 0, -1.2)
			p.get_node("Combat").fighter.state = "block"
			if args.get("heat", 0) > 0:
				Story.add_bounty(60)
				ol.raise(int(args.heat) * 80 - 80, p.global_position)
			await _wait(30)
	if (todo == "glide" or todo == "slide") and p:
		await _wait(20)
		var trav: Node = p.get_node_or_null("Traversal")
		if trav and todo == "glide":
			p.global_position += Vector3(0, 12, 0)
			await _wait(4)
			trav.open_glider()
			await _wait(25)
		elif trav:
			p.velocity = Vector3(-sin(p.look_yaw), 0, -cos(p.look_yaw)) * 7.0
			await get_tree().physics_frame
			trav.start_slide()
			await _wait(10)
	if todo == "ride" and p:
		await _wait(20)
		var horse: Node3D = null
		for h in get_tree().get_nodes_in_group("horses"):
			if horse == null or h.global_position.distance_to(p.global_position) < horse.global_position.distance_to(p.global_position):
				horse = h
		if horse:
			horse.global_position = p.global_position + Vector3(0, 0.3, 0)
			horse.rotation.y = p.look_yaw
			horse.auto_input = false
			horse.mount(p)
			horse.ride_input(1, 0.0, false, 0.016)
			horse.ride_input(1, 0.0, false, 0.016)
			var left := float(args.get("walk", 2.5))
			while left > 0.0:
				horse.ride_input(0, 0.15, true, 0.016)
				await get_tree().physics_frame
				left -= get_physics_process_delta_time()
			args.erase("walk")
	if todo.begins_with("finish:") and p:
		# A doomed bandit in front, full fury, and the killing blow.
		var Enemy = load("res://combat/enemy.gd")
		var foe: CharacterBody3D = Enemy.new()
		foe.kind = "bandit"
		foe.passive = true
		var fwd := Vector3(-sin(p.look_yaw), 0, -cos(p.look_yaw))
		foe.position = p.global_position + fwd * 1.3
		foe.rotation.y = p.look_yaw + PI
		get_tree().current_scene.add_child(foe)
		await _wait(20)
		var pc: Node = p.get_node("Combat")
		pc.fighter.rage = 100.0
		foe.combat.fighter.health = 1.0
		for i in 3:
			foe.combat.gore.splat(foe.global_position + Vector3(randf_range(-0.2, 0.2), randf_range(0.9, 1.5), 0.1), 0.15)
		pc.attack(todo.get_slice(":", 1))
		await get_tree().create_timer(float(args.get("walk", 0.6)), true, false, true).timeout
		args.erase("walk")
	if todo.begins_with("story:"):
		# --do=story:quest=stage, to stand in any part of the story.
		var parts := todo.substr(6).split("=")
		if parts.size() == 2:
			Story.set_stage(parts[0], parts[1])
		await _wait(30)
	if todo.begins_with("menu:"):
		var menu := get_tree().get_first_node_in_group("menu")
		if menu:
			for step in todo.get_slice(":", 1).split(">"):
				if Profile.CHOICES.get("surcoat", {}).has(step):
					Profile.set_value("surcoat", step)
					Profile.set_value("charge", "or")
				else:
					menu.show_page(step)
			await get_tree().create_timer(float(args.get("walk", 0.5))).timeout
			args.erase("walk")
	if args.get("do", "") == "arena":
		var arena := get_tree().get_first_node_in_group("arena")
		if arena:
			arena.start()
			if args.has("wave"):
				# Jump to a later wave to see its enemy kinds.
				arena.wave = int(args.wave) - 1
				for e in arena.enemies():
					e.queue_free()
				arena._enemies.clear()
				arena._next_wave()
	if args.has("walk"):
		Input.action_press("move_forward")
		await get_tree().create_timer(args.walk).timeout
		if args.has("shot"):
			screenshot(args.shot.get_basename() + "_walk." + args.shot.get_extension())
		Input.action_release("move_forward")
		await _wait(30)
	if args.has("shot"):
		screenshot(args.shot)
	var code := 0
	if args.has("bench"):
		var r: Dictionary = await benchmark(args.bench)
		print("BENCH ", JSON.stringify(r))
		if args.has("out"):
			var f := FileAccess.open(args.out, FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify(r, "  "))
		if not str(r.adapter).contains("NVIDIA"):
			printerr("BENCH INVALID: running on '%s', not the NVIDIA GPU" % r.adapter)
			code = 3
	if args.has("shot") or args.has("bench"):
		get_tree().quit(code)


## Turns one costly effect off, to find what a frame is spent on.
func _switch_off(feature: String) -> void:
	var vp := get_viewport()
	var env: Environment = vp.world_3d.environment
	match feature:
		"fog":
			env.volumetric_fog_enabled = false
		"ssr":
			env.ssr_enabled = false
		"ssao":
			env.ssao_enabled = false
		"glow":
			env.glow_enabled = false
		"upscale":
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		"sunshadow":
			for l in get_tree().current_scene.find_children("*", "DirectionalLight3D", true, false):
				l.shadow_enabled = false
		"torchshadow":
			for l in get_tree().current_scene.find_children("*", "OmniLight3D", true, false):
				l.shadow_enabled = false
		"pcss":
			for l in get_tree().current_scene.find_children("*", "Light3D", true, false):
				if l is DirectionalLight3D:
					l.light_angular_distance = 0.0
				else:
					l.light_size = 0.0
		"grass", "terrain":
			var n := get_tree().current_scene.find_child(feature.capitalize(), true, false)
			if n:
				n.visible = false
				n.process_mode = Node.PROCESS_MODE_DISABLED
		"torches":
			for l in get_tree().current_scene.find_children("*", "OmniLight3D", true, false):
				l.visible = false
		_:
			push_warning("debug: unknown feature '%s'" % feature)


func screenshot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("SHOT ", path, " ", "ok" if err == OK else "error %d" % err)


func benchmark(seconds: float) -> Dictionary:
	var prev_vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp_rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	await _wait(30)
	var times: Array[float] = []
	var start := Time.get_ticks_usec()
	var last := start
	while (Time.get_ticks_usec() - start) < int(seconds * 1e6):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1e6)
		last = now
	DisplayServer.window_set_vsync_mode(prev_vsync)
	var total := 0.0
	for t in times:
		total += t
	times.sort()
	var worst_n: int = max(1, int(times.size() / 100.0))
	var worst := 0.0
	for i in worst_n:
		worst += times[times.size() - 1 - i]
	return {
		"avg_fps": snappedf(times.size() / total, 0.1),
		"low1_fps": snappedf(worst_n / worst, 0.1),
		"frames": times.size(),
		"vram_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 1.0),
		"texture_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 1.0),
		"ram_mb": snappedf(OS.get_static_memory_usage() / 1048576.0, 1.0),
		"gpu_ms": snappedf(RenderingServer.viewport_get_measured_render_time_gpu(vp_rid), 0.01),
		"cpu_ms": snappedf(RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.get_frame_setup_time_cpu(), 0.01),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"adapter": RenderingServer.get_video_adapter_name(),
		"preset": Graphics.current_preset,
		"gi": Graphics.current_gi,
		"hour": Clock.hour,
		"window": str(get_viewport().get_visible_rect().size),
	}
