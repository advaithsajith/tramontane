extends RefCounted


func run(t) -> void:
	var clock = t.root.get_node("Clock")
	clock.running = false

	# --- materials bound by slot name ---
	var wm = load("res://world/materials.gd")
	t.check(wm != null, "materials.gd loads")
	if wm == null:
		return
	var stone: Material = wm.get_material("castle_wall_slates")
	t.check(stone is ORMMaterial3D, "a texture id gives an ORM material")
	if stone is ORMMaterial3D:
		t.check(stone.albedo_texture != null and stone.normal_texture != null and stone.orm_texture != null,
			"stone material has albedo, normal and orm maps")
		t.check(stone.vertex_color_use_as_albedo, "vertex-colour grime multiplies albedo")
	t.check(wm.get_material("castle_wall_slates") == stone, "materials are cached")
	# Models are unwrapped at 1 UV unit = 2 m; a scan that covers 3 m must be stretched to match.
	var ashlar: Material = wm.get_material("large_sandstone_blocks_01")
	t.check(ashlar is ORMMaterial3D, "the sandstone ashlar texture set is present")
	if ashlar is ORMMaterial3D:
		t.near(ashlar.uv1_scale.x, 2.0 / 3.0, 0.001, "a 3 m scan is scaled to its real size")
	if stone is ORMMaterial3D:
		t.near(stone.uv1_scale.x, 1.0, 0.001, "a 2 m scan is left at scale 1")
	var iron: Material = wm.get_material("iron")
	t.check(iron is BaseMaterial3D and iron.metallic > 0.9, "iron is a flat metallic material")
	t.check(wm.get_material("no_such_slot") == null, "unknown slot gives null")
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	var named := StandardMaterial3D.new()
	named.resource_name = "old_stone_wall"
	box.material = named
	mi.mesh = box
	t.check(wm.apply_to(mi) == 1 and mi.get_surface_override_material(0) is ORMMaterial3D,
		"apply_to overrides a surface whose material is named after a texture id")
	mi.free()

	# --- sun follows the clock ---
	var sky_script = load("res://world/sky.gd")
	t.check(sky_script.sun_energy(12.0) > 1.0, "sun energy above 1.0 at noon")
	t.check(sky_script.sun_energy(0.0) < 0.05, "sun energy below 0.05 at midnight")
	t.check(sky_script.sun_elevation_deg(12.75) > 50.0, "sun is high at midday")
	t.check(sky_script.sun_elevation_deg(2.0) < 0.0, "sun is below the horizon at night")

	# --- the scene ---
	var packed: PackedScene = load("res://world/courtyard.tscn")
	t.check(packed != null, "courtyard.tscn loads")
	if packed == null:
		return
	var scene: Node3D = packed.instantiate()
	t.root.add_child(scene)
	await t.process_frame
	await t.process_frame
	t.check(scene.get_node_or_null("SpawnPoint") is Marker3D, "SpawnPoint exists")
	t.check(scene.get_node_or_null("Env") is WorldEnvironment, "Env exists")
	t.check(scene.get_node_or_null("Sun") is DirectionalLight3D, "Sun exists")
	var env_node: WorldEnvironment = scene.get_node("Env")
	t.check(env_node.environment != null and env_node.environment.sky != null, "environment has a sky")
	var sun: DirectionalLight3D = scene.get_node("Sun")
	clock.set_hour(12.0)
	await t.process_frame
	t.check(sun.light_energy > 1.0 and sun.visible, "scene sun is bright at noon")
	t.check(sun.global_transform.basis.z.y > 0.5, "noon sun shines steeply downward")
	var sky_mat: Material = env_node.environment.sky.sky_material
	t.check(sky_mat is ShaderMaterial, "the sky is the game's own shader (clouds, stars, moon)")
	if sky_mat is ShaderMaterial:
		var sd: Vector3 = sky_mat.get_shader_parameter("sun_direction")
		t.check(sd.y > 0.8 and absf(sd.length() - 1.0) < 0.001, "sky shader is told the noon sun is high")
		t.near(float(sky_mat.get_shader_parameter("night")), 0.0, 0.001, "sky shader shows no stars at noon")
		t.check(sky_mat.get_shader_parameter("cloud_coverage") != null, "sky shader has a cloud coverage control")
	clock.set_hour(0.0)
	await t.process_frame
	t.check(sun.light_energy < 0.05 or not sun.visible, "scene sun is off at midnight")
	if sky_mat is ShaderMaterial:
		t.near(float(sky_mat.get_shader_parameter("night")), 1.0, 0.001, "sky shader shows full stars at midnight")
		var md: Vector3 = sky_mat.get_shader_parameter("moon_direction")
		t.check(md.y > 0.3, "the moon is up at midnight")
	var gfx = t.root.get_node("Graphics")
	gfx.apply_preset("high")
	t.check(sun.light_angular_distance > 0.0, "the scene sun takes contact-hardening shadows from the high preset")
	gfx.apply_preset("medium")
	t.check(sun.light_angular_distance == 0.0, "the scene sun drops them on medium")

	# --- the kit is placed and solid ---
	var pieces: Node = scene.get_node_or_null("Pieces")
	t.check(pieces != null and pieces.get_child_count() >= 20, "at least 20 kit pieces are placed")
	var statics := scene.find_children("*", "StaticBody3D", true, false)
	t.check(statics.size() >= 10, "kit pieces have collision")
	var spawn: Marker3D = scene.get_node("SpawnPoint")
	var space := scene.get_world_3d().direct_space_state
	await t.physics_frame
	await t.physics_frame
	var q := PhysicsRayQueryParameters3D.create(spawn.global_position + Vector3.UP * 2.0, spawn.global_position + Vector3.DOWN * 5.0)
	t.check(not space.intersect_ray(q).is_empty(), "there is solid ground under the spawn point")

	# --- scanned props are placed from data ---
	var props_before: int = scene.get_node("Props").get_child_count() if scene.has_node("Props") else 0
	var placed: int = scene.place_props([
		{"file": "res://assets/courtyard/well.glb", "position": [5.0, 0.0, 6.0], "rotation_deg": [0.0, 90.0, 0.0], "scale": 2.0, "collision": "convex"},
		{"file": "res://assets/courtyard/banner.glb", "position": [1.0, 2.0, 3.0], "collision": "none"},
		{"file": "res://assets/props/no_such_prop.gltf", "position": [0.0, 0.0, 0.0]},
		"not a dictionary",
	])
	t.check(placed == 2, "place_props places the valid entries and skips the bad ones (got %d)" % placed)
	var props_node: Node = scene.get_node_or_null("Props")
	t.check(props_node != null and props_node.get_child_count() == props_before + 2, "props live under a Props node")
	if props_node != null and props_node.get_child_count() == props_before + 2:
		var a: Node3D = props_node.get_child(props_before)
		t.check(a.position.is_equal_approx(Vector3(5.0, 0.0, 6.0)), "prop position is applied")
		t.near(a.rotation_degrees.y, 90.0, 0.01, "prop rotation is applied")
		t.near(a.scale.x, 2.0, 0.0001, "prop scale is applied")
		var shapes := a.find_children("*", "CollisionShape3D", true, false)
		t.check(shapes.size() > 0 and shapes[0].shape is ConvexPolygonShape3D, "convex collision is built")
		var b: Node3D = props_node.get_child(props_before + 1)
		t.check(b.find_children("*", "CollisionShape3D", true, false).is_empty(), "collision none builds no shape")
		t.near(b.scale.x, 1.0, 0.0001, "scale defaults to 1")

	# --- torches follow the clock ---
	var torches: Array = t.get_nodes_in_group("torches")
	t.check(torches.size() >= 8, "at least 8 torches are placed")
	clock.set_hour(22.0)
	await t.process_frame
	var lit_night := 0
	for torch in torches:
		if torch.lit:
			lit_night += 1
	t.check(torches.size() > 0 and lit_night == torches.size(), "all torches are lit at 22:00")
	clock.set_hour(12.0)
	await t.process_frame
	var lit_day := 0
	var glowing_day := 0
	for torch in torches:
		if torch.lit:
			lit_day += 1
		for light in torch.find_children("*", "OmniLight3D", true, false):
			if light.visible:
				glowing_day += 1
		for flame in torch.find_children("*", "GPUParticles3D", true, false):
			if flame.emitting:
				glowing_day += 1
	t.check(lit_day == 0, "no torch is lit at noon")
	t.check(glowing_day == 0, "no torch light or flame is showing at noon")
	# A torch created in daylight must start dark, not just report lit == false.
	var fresh: Node3D = load("res://world/torch.tscn").instantiate()
	t.root.add_child(fresh)
	await t.process_frame
	var fresh_light: OmniLight3D = fresh.find_children("*", "OmniLight3D", true, false)[0]
	t.check(not fresh_light.visible, "a torch made at noon starts with its light off")
	var flame: Node3D = fresh.get_node_or_null("Flame")
	t.check(flame != null, "a torch has a Flame node")
	if flame != null:
		var quads := flame.find_children("*", "MeshInstance3D", true, false)
		t.check(quads.size() > 0 and quads[0].material_override is ShaderMaterial, "the flame is drawn by the flame shader")
		t.check(not flame.visible, "the flame is hidden while the torch is out")
		fresh.set_lit(true)
		t.check(flame.visible, "the flame shows when the torch is lit")
		var sparks := flame.find_children("*", "GPUParticles3D", true, false)
		t.check(sparks.size() > 0 and sparks[0].emitting, "a lit torch throws sparks")
		fresh.set_lit(false)
		t.check(not flame.visible and (sparks.is_empty() or not sparks[0].emitting), "putting it out stops flame and sparks")
	fresh.queue_free()
	scene.queue_free()
	await t.process_frame
