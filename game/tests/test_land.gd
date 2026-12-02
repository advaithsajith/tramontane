extends RefCounted
## The countryside: terrain shape, collision, the road, grass and flowers.

const Terrain := preload("res://world/terrain.gd")
const Grass := preload("res://world/grass.gd")


func run(t) -> void:
	# --- shape ---
	t.near(Terrain.height_at(0.0, 0.0), Terrain.BASE, 0.01, "the castle sits on level ground")
	t.near(Terrain.height_at(0.0, 24.0), Terrain.BASE, 0.05, "the ground is level in front of the gate")
	t.near(Terrain.height_at(25.0, -22.0), Terrain.BASE, 0.05, "and all round the walls")
	var highest := -INF
	for i in 400:
		var a := float(i) * 2.399
		var r := 80.0 + float(i % 20) * 10.0
		highest = maxf(highest, Terrain.height_at(cos(a) * r, sin(a) * r))
	t.check(highest > 12.0, "there are real hills further out (highest %.1f m)" % highest)
	t.check(Terrain.road_mask(0.0, 20.0) > 0.8 and Terrain.road_mask(Terrain.road_x(60.0), 60.0) > 0.8,
		"a road runs south from the gate")
	t.check(Terrain.road_mask(Terrain.road_x(60.0) + 40.0, 60.0) < 0.1, "fields lie either side of the road")
	var on_road := absf(Terrain.height_at(Terrain.road_x(120.0), 120.0) - Terrain.height_at(Terrain.road_x(120.0) + 1.5, 120.0))
	t.check(on_road < 0.3, "the road is level across its width (%.2f m)" % on_road)

	# --- the built land ---
	var land: Node3D = Terrain.new()
	t.root.add_child(land)
	await t.physics_frame
	await t.physics_frame
	t.check(land.find_children("*", "MeshInstance3D", true, false).size() >= 16, "the terrain is built in chunks")
	var space: PhysicsDirectSpaceState3D = land.get_world_3d().direct_space_state
	for p in [Vector2(70, 90), Vector2(-150, 40), Vector2(10, -200)]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 200, p.y), Vector3(p.x, -200, p.y))
		var hit := space.intersect_ray(q)
		t.check(not hit.is_empty() and absf(hit.position.y - Terrain.height_at(p.x, p.y)) < 0.35,
			"you can stand on the ground at (%d, %d)" % [p.x, p.y])

	# --- grass ---
	var grass: Node3D = Grass.new()
	t.root.add_child(grass)
	grass.focus = Vector3(40, 0, 60)
	grass.refresh()
	t.check(grass.chunk_count() > 10, "grass grows round the player (%d chunks)" % grass.chunk_count())
	t.check(grass.blades_near(Vector3(40, 0, 60), 6.0) > 40, "the fields are thick with it")
	t.check(grass.blades_near(Vector3(Terrain.road_x(60.0), 0, 60), 1.2) == 0, "none grows on the road")
	grass.focus = Vector3(0, 0, 0)
	grass.refresh()
	t.check(grass.blades_near(Vector3(0, 0, -5), 6.0) == 0, "none grows on the cobbles inside the walls")
	t.check(grass.flowers_total() > 0, "wildflowers grow among it")
	grass.focus = Vector3(40, 0, 60)
	grass.refresh()
	var before: int = grass.chunk_count()
	grass.focus = Vector3(40, 0, 260)
	grass.refresh()
	t.check(grass.chunk_count() <= before + 4, "chunks far behind are let go as you move")
	t.check(grass._material.shader.code.contains("global uniform vec3 player_pos"),
		"the grass knows where the player is, to bend away")

	# --- the village ---
	var village: Node3D = load("res://world/village.gd").new()
	village.plan()
	t.check(village.houses.size() >= 12, "a dozen houses and more line the road (%d)" % village.houses.size())
	var clear := true
	for h in village.houses:
		var p: Vector3 = h.position
		if Terrain.road_mask(p.x, p.z) > 0.0 or grass.CASTLE.has_point(Vector2(p.x, p.z)):
			clear = false
	t.check(clear, "no house stands on the road or inside the walls")
	var apart := true
	for i in village.houses.size():
		for j in range(i + 1, village.houses.size()):
			var a: Vector3 = village.houses[i].position
			var b: Vector3 = village.houses[j].position
			if Vector2(a.x - b.x, a.z - b.z).length() < 3.0:
				apart = false
	t.check(apart, "houses do not stand inside each other")
	t.check(village.trees.size() >= 120, "the hills are wooded (%d trees)" % village.trees.size())
	var trees_ok := true
	for tr in village.trees:
		var q: Vector3 = tr.position
		if Terrain.road_mask(q.x, q.z) > 0.0 or Terrain.wildness(q.x, q.z) < 0.6:
			trees_ok = false
	t.check(trees_ok, "no tree stands on the road or by the castle")
	village.free()

	# --- riding ---
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	player.capture_mouse = false
	player.position = Vector3(60, Terrain.height_at(60, 120) + 0.2, 120)
	t.root.add_child(player)
	var horse: CharacterBody3D = load("res://world/horse.gd").new()
	horse.position = Vector3(61.5, Terrain.height_at(61.5, 120) + 0.1, 120)
	t.root.add_child(horse)
	for i in 20:
		await t.physics_frame
	t.check(horse.interact_kind(player) == "mount", "standing by a horse, E offers to mount it")
	horse.auto_input = false
	horse.mount(player)
	for i in 10:
		await t.physics_frame
	t.check(player.riding == horse and player.frozen, "the knight is in the saddle")
	t.check(player.global_position.distance_to(horse.global_position) < 2.0 and player.global_position.y > horse.global_position.y + 0.3,
		"he sits up on the horse's back")
	var start: Vector3 = horse.global_position
	horse.ride_input(1, 0.0, false, 1.0 / 60.0)
	horse.ride_input(1, 0.0, false, 1.0 / 60.0)
	for i in 180:
		horse.ride_input(0, 0.0, true, 1.0 / 60.0)
		await t.physics_frame
	var gallop_dist: float = Vector2(horse.global_position.x - start.x, horse.global_position.z - start.z).length()
	t.check(gallop_dist > 18.0, "a gallop covers far more ground than running (%.1f m in 3 s)" % gallop_dist)
	t.check(player.global_position.distance_to(horse.global_position) < 2.0, "and the rider stays aboard")
	var yaw_before: float = horse.rotation.y
	for i in 60:
		horse.ride_input(0, 1.0, false, 1.0 / 60.0)
		await t.physics_frame
	t.check(absf(angle_difference(horse.rotation.y, yaw_before)) > 0.5, "steering turns the horse")
	horse.dismount()
	for i in 5:
		await t.physics_frame
	t.check(player.riding == null and not player.frozen, "getting down gives the knight back his feet")
	t.check(player.global_position.distance_to(horse.global_position) > 0.8, "and he steps down beside the horse")
	horse.queue_free()

	# --- you cannot walk through houses, trees or horses ---
	var vil: Node3D = load("res://world/village.gd").new()
	t.root.add_child(vil)
	for i in 30:
		await t.physics_frame
	var blocked := func(target: Vector3, label: String) -> void:
		var to: Vector3 = target - player.global_position
		to.y = 0.0
		player.set_look(atan2(-to.x, -to.z), 0.0)
		Input.action_press(&"move_forward")
		for i in 150:
			await t.physics_frame
		Input.action_release(&"move_forward")
		var gap := Vector2(player.global_position.x - target.x, player.global_position.z - target.z).length()
		t.check(gap > 0.5, "the knight is stopped by %s (ended %.2f m from its centre)" % [label, gap])
	var house: Dictionary = vil.houses[0]
	var hp: Vector3 = house.position
	var front: Vector2 = Vector2(hp.x, hp.z) - Vector2(house.out) * 8.0
	player.global_position = Vector3(front.x, Terrain.height_at(front.x, front.y) + 0.2, front.y)
	await blocked.call(hp, "a house")
	var tr: Dictionary = vil.trees[0]
	var tp: Vector3 = tr.position
	player.global_position = tp + Vector3(5, 0.3, 0)
	player.global_position.y = Terrain.height_at(player.global_position.x, player.global_position.z) + 0.2
	await blocked.call(tp, "a tree trunk")
	var wall_out := Vector3(0, Terrain.BASE + 0.2, -26.0)
	player.global_position = wall_out
	await blocked.call(Vector3(0, 0, -14.0), "the castle's north wall from outside")
	t.check(player.global_position.z < -16.0, "he stays outside the wall (z %.1f)" % player.global_position.z)
	vil.queue_free()
	player.queue_free()
	grass.queue_free()
	land.queue_free()
	await t.process_frame
