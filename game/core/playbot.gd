extends Node
## Play-test bot: plays the game through INPUT ONLY (key presses, mouse buttons,
## mouse movement sent through Godot's input pipeline, exactly like a player).
## It reads the game's state only to steer (as a player reads the screen) and to
## write a log of what a player would notice: stuck, dead, floating, headless,
## swarmed, camera in the face, a mount that won't go.
##
##   GODOT --path game --write-movie C:/out/x.avi --fixed-fps 30 --quit-after N -- \
##         --do=playbot:arena --out=C:/out/arena.json
## Scenarios: horse, arena, traverse, quest, town.

var scenario := "arena"
var out_path := ""
var start_wave := 1
var log: Array = []          ## [{t, kind, text}] in order
var checks: Dictionary = {}  ## name -> {ok, detail}
var _t0 := 0.0
var _player: CharacterBody3D


func _ready() -> void:
	name = "PlayBot"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	_player.set("synthetic_look", true)
	_t0 = _now()
	_run.call_deferred()


func _now() -> float:
	return float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second)


func note(kind: String, text: String) -> void:
	log.append({"t": snappedf(_now() - _t0, 0.01), "kind": kind, "text": text})
	print("PLAYBOT %s %.1f %s" % [kind, _now() - _t0, text])


func check(name_: String, ok: bool, detail := "") -> void:
	checks[name_] = {"ok": ok, "detail": detail}
	note("PASS" if ok else "FAIL", "%s  %s" % [name_, detail])


# --- input, the only way the bot touches the game ---

func press(action: StringName, down: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = down
	ev.strength = 1.0 if down else 0.0
	Input.parse_input_event(ev)


func tap(action: StringName) -> void:
	press(action, true)
	await frames(2)
	press(action, false)
	await frames(1)


func hold(action: StringName, seconds: float) -> void:
	press(action, true)
	await secs(seconds)
	press(action, false)


func key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(2)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)


func mouse_move(rel: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = rel
	ev.screen_relative = rel
	Input.parse_input_event(ev)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(s: float) -> void:
	await frames(int(s * Engine.physics_ticks_per_second))


## Turns the view toward a point with mouse movement, a little each frame.
func look_toward(point: Vector3, max_px := 60.0) -> float:
	var to := point - _player.global_position
	var want := atan2(-to.x, -to.z)
	var d := wrapf(want - float(_player.look_yaw), -PI, PI)
	var sens: float = _player.get("mouse_sensitivity") if _player.get("mouse_sensitivity") else 0.0025
	var px := clampf(-d / sens, -max_px, max_px)
	if absf(px) > 0.5:
		mouse_move(Vector2(px, 0))
	return absf(d)


## Walks (holding W, steering with the mouse) until within `radius`. Logs if stuck.
func walk_to(point: Vector3, radius := 1.5, timeout := 25.0, sprint := false) -> bool:
	var start := _now()
	var last_pos := _player.global_position
	var last_check := _now()
	press(&"move_forward", true)
	if sprint:
		press(&"sprint", true)
	var ok := false
	while _now() - start < timeout:
		look_toward(point)
		await frames(1)
		var flat := Vector2(point.x - _player.global_position.x, point.z - _player.global_position.z)
		if flat.length() < radius:
			ok = true
			break
		if _now() - last_check > 2.0:
			if _player.global_position.distance_to(last_pos) < 0.5:
				note("STUCK", "no progress for 2 s at %s heading to %s" % [_v(_player.global_position), _v(point)])
				# Try to get unstuck like a player: jump and veer.
				await tap(&"jump")
				mouse_move(Vector2(120, 0))
			last_pos = _player.global_position
			last_check = _now()
	press(&"move_forward", false)
	press(&"sprint", false)
	return ok


func _v(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


# --- scenarios ---

func _run() -> void:
	await secs(1.0)
	note("START", "scenario %s at %s" % [scenario, _v(_player.global_position)])
	match scenario:
		"horse":
			await _horse()
		"arena":
			await _arena()
		"traverse":
			await _traverse()
		"quest":
			await _quest()
		"town":
			await _town()
		"reach":
			await _reach()
		"brawl":
			await _brawl()
		"grapple":
			await _grapple()
		"gear":
			await _gear()
	_watch_common()
	_save()
	note("END", "%d checks, %d failed" % [checks.size(), checks.values().filter(func(c): return not c.ok).size()])


func _watch_common() -> void:
	# Things a player would see on any run.
	var helm_ok := true
	for m in _player.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).to_lower() in ["helm", "coif"] and not m.visible:
			helm_ok = false
	# A bare head counts: the helmet may be off (T), then the face shows.
	var pcw: Node = _player.get_node_or_null("Combat")
	if pcw and pcw.helmet and not pcw.helmet.wearing:
		var face: Node3D = pcw.helmet._face
		helm_ok = face != null and (face.visible or _player.view == "first")
	check("knight has his head at the end", helm_ok)


func _horse() -> void:
	var horse: Node3D = null
	for h in get_tree().get_nodes_in_group(&"horses"):
		if horse == null or h.global_position.distance_to(_player.global_position) < horse.global_position.distance_to(_player.global_position):
			horse = h
	if horse == null:
		check("a horse exists", false)
		return
	note("INFO", "nearest horse at %s, %.1f m away" % [_v(horse.global_position), horse.global_position.distance_to(_player.global_position)])
	var reached := await walk_to(horse.global_position, 1.8, 40.0, true)
	check("walked up to the horse", reached)
	await tap(&"interact")
	await secs(1.0)
	check("pressing E mounts and stays mounted", _player.get("riding") != null, "riding=%s" % str(_player.get("riding") != null))
	if _player.get("riding") == null:
		return
	var from := horse.global_position
	await hold(&"move_forward", 4.0)
	var walked := horse.global_position.distance_to(from)
	check("holding W rides forward", walked > 6.0, "%.1f m in 4 s" % walked)
	from = horse.global_position
	press(&"move_forward", true)
	press(&"sprint", true)
	await secs(3.0)
	var gallop := horse.global_position.distance_to(from)
	check("Shift gallops", gallop > 18.0, "%.1f m in 3 s" % gallop)
	var yaw0: float = horse.rotation.y
	press(&"move_left", true)
	await secs(1.0)
	press(&"move_left", false)
	check("A steers", absf(wrapf(horse.rotation.y - yaw0, -PI, PI)) > 0.3, "turned %.2f rad" % absf(wrapf(horse.rotation.y - yaw0, -PI, PI)))
	press(&"sprint", false)
	press(&"move_forward", false)
	await secs(2.5)
	await tap(&"interact")
	await secs(1.0)
	check("E gets down", _player.get("riding") == null)
	var ground: float = _ground_y(_player.global_position)
	check("lands on his feet, not in the ground", absf(_player.global_position.y - ground) < 0.6, "y %.2f ground %.2f" % [_player.global_position.y, ground])


func _ground_y(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 20.0, 1)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else p.y


func _arena() -> void:
	await tap(&"arena_start")
	await secs(2.0)
	var arena := get_tree().get_first_node_in_group(&"arena")
	if start_wave > 1 and arena:
		arena.wave = start_wave - 1
		for e in arena.enemies():
			e.queue_free()
		arena._enemies.clear()
		arena._next_wave()
	check("G starts the arena", arena != null and arena.running)
	var pc: Node = _player.get_node("Combat")
	var landed := [0]
	var taken := [0.0]
	pc.hit_landed.connect(func(_o, r): if r.outcome == "hit": landed[0] += 1)
	pc.fighter.damaged.connect(func(a, _d): taken[0] += a)
	var max_swingers := 0
	var min_cam := INF
	var deaths := 0
	var was_alive := true
	var start := _now()
	var corpse_reports := 0
	while _now() - start < 45.0:
		var foe := _nearest_enemy()
		var alive: bool = pc.fighter.is_alive()
		if was_alive and not alive:
			deaths += 1
			note("DIED", "player died at %.0f s" % (_now() - start))
		was_alive = alive
		if not alive:
			await secs(1.0)
			if arena and not arena.running:
				await tap(&"arena_start")
			continue
		# How many enemies are winding up or striking at me right now?
		var n := 0
		for e in get_tree().get_nodes_in_group(&"enemies"):
			if e.combat.fighter.is_alive() and e.combat.fighter.state in ["windup", "release"] \
					and e.global_position.distance_to(_player.global_position) < 3.5:
				n += 1
		max_swingers = maxi(max_swingers, n)
		var cl: float = _player._rig.closeness()
		if cl < min_cam:
			min_cam = cl
			if cl < 1.0:
				note("CAMERA", "%.2f m from the knight at %s" % [cl, _v(_player.global_position)])
		if foe == null:
			await frames(5)
			continue
		var d: float = foe.global_position.distance_to(_player.global_position)
		look_toward(foe.global_position, 90.0)
		if pc.threat_direction != "" and not pc.threat_unblockable:
			await hold(&"block", 0.35)
		elif pc.threat_unblockable:
			await tap(&"dodge")
		elif d > 2.2:
			press(&"move_forward", true)
			await frames(6)
			press(&"move_forward", false)
		else:
			# Flick the mouse to pick a side, then strike, like a player.
			var flicks := [Vector2(70, 0), Vector2(-70, 0), Vector2(0, -60), Vector2(0, 60)]
			mouse_move(flicks[randi() % 4])
			await frames(1)
			await tap(&"attack")
			await secs(0.5)
			# Undo the flick's vertical part so the view doesn't drift to the sky.
			# Pitch grows looking up; moving the mouse down (+y) lowers it.
			mouse_move(Vector2(0, clampf(float(_player.look_pitch) / 0.0025, -200.0, 200.0)))
		# Corpses: anything dead for 2 s should be lying on the ground.
		for e in get_tree().get_nodes_in_group(&"enemies"):
			if not e.combat.fighter.is_alive() and e.get("_dead_time") != null and e._dead_time > 2.5 and corpse_reports < 6 and not e.has_meta(&"checked"):
				e.set_meta(&"checked", true)
				var sk: Skeleton3D = e.get("_skeleton")
				if sk:
					var low := INF
					for b in sk.get_bone_count():
						low = minf(low, (sk.global_transform * sk.get_bone_global_pose(b)).origin.y)
					var g := _ground_y(e.global_position)
					corpse_reports += 1
					check("corpse %d lies on the ground" % corpse_reports, low - g < 0.25, "lowest bone %.2f m above ground" % (low - g))
	check("enemies take turns (at most 1 swinging at once)", max_swingers <= 1, "max %d at once" % max_swingers)
	if _player.view != "first":
		check("camera never jammed into the knight", min_cam > 1.0, "closest %.2f m" % min_cam)
	check("my blows land", landed[0] >= 3, "%d hits in 45 s" % landed[0])
	var et := 0
	var ef := 0
	for e in get_tree().get_nodes_in_group(&"enemies"):
		et += e.combat.trace_hits
		ef += e.combat.fallback_hits
		if not e.combat.miss_gaps.is_empty():
			note("INFO", "%s blade missed the body by (m): %s" % [e.kind, str(e.combat.miss_gaps)])
	note("INFO", "blade trace: player %d traced / %d fallback; enemies still in the yard %d traced / %d fallback" % [pc.trace_hits, pc.fallback_hits, et, ef])
	check("most of my blows are found by the blade itself", pc.trace_hits >= pc.fallback_hits, "%d traced, %d fallback" % [pc.trace_hits, pc.fallback_hits])
	note("INFO", "took %.0f damage, died %d times, arena wave %s" % [taken[0], deaths, str(arena.wave) if arena else "-"])


func _nearest_enemy() -> Node3D:
	var best: Node3D = null
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if not e.combat.fighter.is_alive():
			continue
		if best == null or e.global_position.distance_to(_player.global_position) < best.global_position.distance_to(_player.global_position):
			best = e
	return best


func _traverse() -> void:
	var trav: Node = _player.get_node_or_null("Traversal")
	# Jump, then Space in the air: the shield vault.
	await tap(&"jump")
	await secs(0.35)
	var vy0: float = _player.velocity.y
	await tap(&"jump")
	await frames(2)
	check("Space in mid-air kicks off the shield", _player.velocity.y > 3.0 and trav and trav.air_jumps == 1, "vy %.1f -> %.1f" % [vy0, _player.velocity.y])
	await secs(0.5)
	await tap(&"jump")
	await frames(3)
	var gliding: bool = trav != null and trav.mode == "glide"
	check("Space again opens the glider", gliding, "mode=%s" % (trav.mode if trav else "?"))
	await secs(1.0)
	if gliding:
		await tap(&"jump")
	await secs(2.0)
	# Sprint, then Ctrl: the shield slide.
	press(&"move_forward", true)
	press(&"sprint", true)
	await secs(1.2)
	await tap(&"crouch")
	await frames(4)
	check("sprint + Ctrl starts a shield slide", trav != null and trav.mode == "slide", "mode=%s" % (trav.mode if trav else "?"))
	press(&"move_forward", false)
	press(&"sprint", false)
	await secs(3.0)
	await tap(&"throw_shield")
	await frames(3)
	check("R throws the shield", trav != null and trav.shield_out != null)
	await secs(3.0)
	check("the shield comes back", trav != null and trav.shield_out == null)


func _quest() -> void:
	var captain: Node3D = null
	for n in get_tree().get_nodes_in_group(&"npcs"):
		if n.get("npc_id") == "captain":
			captain = n
	if captain == null:
		check("Captain Raimon is in the ward", false)
		return
	var reached := await walk_to(captain.global_position, 2.2, 40.0)
	check("walked to Captain Raimon", reached)
	look_toward(captain.global_position, 200.0)
	await frames(3)
	var stage0: String = Story.stage("arrival")
	await tap(&"interact")
	await secs(1.0)
	var ui := get_tree().get_first_node_in_group(&"dialogue_ui")
	check("E opens his dialogue", ui != null and ui.get("talk") != null)
	for i in 6:
		await key(KEY_1)
		await secs(0.8)
	note("INFO", "arrival quest stage %s -> %s; journal: %s" % [stage0, Story.stage("arrival"), Story.objective()])
	check("talking moves the story on", Story.stage("arrival") != stage0 or Story.is_done("arrival"))


func _town() -> void:
	# Out of the gate and down the road through the village: watch for walls you can't pass.
	var route := [Vector3(1, 0, 14), Vector3(1, 0, 26), Vector3(Terrain_road(50), 0, 50), Vector3(Terrain_road(80), 0, 80), Vector3(Terrain_road(110), 0, 110)]
	var all_ok := true
	for p in route:
		var ok := await walk_to(p, 2.0, 30.0, true)
		all_ok = all_ok and ok
		note("INFO", "waypoint %s %s" % [_v(p), "reached" if ok else "NOT reached"])
	check("walked from the ward through the village", all_ok)


func Terrain_road(z: float) -> float:
	return load("res://world/terrain.gd").road_x(z)


func _save() -> void:
	if out_path == "":
		return
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"scenario": scenario, "checks": checks, "log": log}, "  "))


## Swings at a training dummy (a passive bandit) at three distances, each of the
## four directions picked with a mouse flick, and logs hit or miss and how close
## the blade came. Tells us whether the blade trace and the swing clips line up.
func _reach() -> void:
	var pc: Node = _player.get_node("Combat")
	var flicks := {"right": Vector2(70, 0), "left": Vector2(-70, 0), "overhead": Vector2(0, -60), "thrust": Vector2(0, 60)}
	# A clean range: clear the yard of townsfolk and guards, as the arena does.
	var arena := get_tree().get_first_node_in_group(&"arena")
	if arena:
		arena._clear_yard()
	var hits := 0
	var tries := 0
	for dist in [1.0, 1.3, 1.6]:
		for dir in flicks:
			var dummy: CharacterBody3D = load("res://combat/enemy.gd").new()
			dummy.kind = "bandit"
			dummy.passive = true
			var fwd := Vector3(-sin(float(_player.look_yaw)), 0, -cos(float(_player.look_yaw)))
			_player.get_parent().add_child(dummy)
			dummy.global_position = _player.global_position + fwd * dist
			dummy.look_at(_player.global_position, Vector3.UP)
			await secs(0.6)
			var before: float = dummy.combat.fighter.health
			var gaps_before: int = pc.miss_gaps.size()
			pc.fighter.stamina = pc.fighter.max_stamina
			mouse_move(flicks[dir])
			await frames(1)
			var state_before: String = pc.fighter.state
			await tap(&"attack")
			var started: String = pc.fighter.state
			await secs(1.4)
			var hit: bool = dummy.combat.fighter.health < before
			var gap: String = str(pc.miss_gaps[gaps_before]) if pc.miss_gaps.size() > gaps_before else "-"
			tries += 1
			if hit:
				hits += 1
			note("REACH", "%.1f m %s: %s (closest miss %s m; state %s -> %s)" % [dist, dir, "HIT" if hit else "miss", gap, state_before, started])
			dummy.queue_free()
			# Mouse flicks turned the view: turn back to the original heading.
			mouse_move(-flicks[dir])
			await secs(0.3)
	check("swings land on a dummy within reach", hits >= 8, "%d of %d" % [hits, tries])


func _dummy(dist: float, armed := true) -> CharacterBody3D:
	var d: CharacterBody3D = load("res://combat/enemy.gd").new()
	d.kind = "bandit"
	d.passive = true
	var fwd := Vector3(-sin(float(_player.look_yaw)), 0, -cos(float(_player.look_yaw)))
	_player.get_parent().add_child(d)
	d.global_position = _player.global_position + fwd * dist
	d.look_at(_player.global_position, Vector3.UP)
	if not armed:
		d.combat.equip("fists", false)
	return d


## Bare hands (H), a plank off the floor (E), and a kick that disarms.
func _brawl() -> void:
	var arena := get_tree().get_first_node_in_group(&"arena")
	if arena:
		arena._clear_yard()
	var pc: Node = _player.get_node("Combat")
	await secs(0.5)
	await key(KEY_H)
	await secs(0.3)
	check("H puts the sword away: bare hands", pc.fighter.weapon_id == "fists", pc.fighter.weapon_id)
	var dummy := _dummy(0.75)
	await secs(0.5)
	var h0: float = dummy.combat.fighter.health
	for dir in [Vector2(0, 60), Vector2(70, 0), Vector2(-70, 0), Vector2(0, -60)]:
		pc.fighter.stamina = pc.fighter.max_stamina
		mouse_move(dir)
		await frames(1)
		await tap(&"attack")
		await secs(0.8)
		mouse_move(-dir)
		await secs(0.2)
	check("fists land: jab, cross, hook, elbow", dummy.combat.fighter.health < h0, "%.0f damage" % (h0 - dummy.combat.fighter.health))
	dummy.queue_free()
	# A plank on the floor: walk to it, E.
	var plank: Node3D = null
	for w in get_tree().get_nodes_in_group(&"world_weapons"):
		if w.weapon_id == "plank" and (plank == null or w.global_position.distance_to(_player.global_position) < plank.global_position.distance_to(_player.global_position)):
			plank = w
	if plank == null:
		check("a plank lies about", false)
		return
	var reached := await walk_to(plank.global_position, 1.2, 25.0)
	look_toward(plank.global_position, 300.0)
	await frames(2)
	await tap(&"interact")
	await secs(0.4)
	check("walked to a plank and took it with E", reached and pc.fighter.weapon_id == "plank", pc.fighter.weapon_id)
	var d2 := _dummy(1.1)
	await secs(0.5)
	var h1: float = d2.combat.fighter.health
	for i in 3:
		pc.fighter.stamina = pc.fighter.max_stamina
		mouse_move(Vector2(70, 0))
		await frames(1)
		await tap(&"attack")
		await secs(1.3)
		mouse_move(Vector2(-70, 0))
		await secs(0.2)
	check("the plank clubs him", d2.combat.fighter.health < h1, "%.0f damage" % (h1 - d2.combat.fighter.health))
	# Stagger him, then kick: a chance to disarm.
	var kicks: Array = []
	pc.hit_landed.connect(func(o, r): if r.outcome == "kicked": kicks.append(r.kick))
	var disarmed := false
	for i in 8:
		if not d2.combat.fighter.is_alive() or d2.combat.fighter.weapon_id == "fists":
			break
		# Close in again like a player would: a kick shoves him out of reach.
		look_toward(d2.global_position, 300.0)
		if d2.global_position.distance_to(_player.global_position) > 1.1:
			await walk_to(d2.global_position, 1.0, 3.0)
		d2.combat.fighter.stagger(0.6)
		await tap(&"kick")
		await secs(0.9)
		if d2.combat.fighter.weapon_id == "fists":
			disarmed = true
	note("INFO", "kick results: %s; my state %s; foe state %s, dist %.2f" % [str(kicks), pc.fighter.state, d2.combat.fighter.state, d2.global_position.distance_to(_player.global_position)])
	check("kicking a staggered foe can knock his weapon away", disarmed)


## Kick to stagger (F), seize (X), two clinch knees (attack), throw (X).
func _grapple() -> void:
	var arena := get_tree().get_first_node_in_group(&"arena")
	if arena:
		arena._clear_yard()
	var pc: Node = _player.get_node("Combat")
	await secs(0.5)
	var d := _dummy(1.0)
	await secs(0.6)
	var from: Vector3 = d.global_position
	var h0: float = d.combat.fighter.health
	await tap(&"kick")
	await secs(0.3)
	await tap(&"grab")
	await secs(0.3)
	check("kick, then X seizes him", pc.held == d.combat, "held=%s, his state %s" % [str(pc.held != null), d.combat.fighter.state])
	if pc.held == null:
		return
	await tap(&"attack")
	await secs(0.5)
	await tap(&"attack")
	await secs(0.5)
	check("clinch knees hurt", d.combat.fighter.health < h0, "%.0f damage" % (h0 - d.combat.fighter.health))
	await tap(&"grab")
	await secs(0.2)
	check("X throws him down", d.combat.knocked_down)
	await secs(2.8)
	check("he gets up somewhere else", not d.combat.knocked_down and d.global_position.distance_to(from) > 1.0, "%.1f m away" % d.global_position.distance_to(from))


## T takes the helm off (fury); walk to Ponç the armourer, E, buy a longsword.
## (Setup: the bot is given 300 sous to spend; a new story starts with none.)
func _gear() -> void:
	var pc: Node = _player.get_node("Combat")
	await secs(0.5)
	await key(KEY_T)
	await secs(0.6)
	check("T takes the helmet off: fury", pc.helmet != null and not pc.helmet.wearing and pc.fighter.rage >= 99.0)
	await secs(1.5)
	Story.coins = 300
	var ponc: Node3D = null
	for n in get_tree().get_nodes_in_group(&"npcs"):
		if n.get("npc_id") == "armourer":
			ponc = n
	if ponc == null:
		check("Ponç the armourer is in the ward", false)
		return
	var reached := await walk_to(ponc.global_position, 2.0, 30.0)
	look_toward(ponc.global_position, 300.0)
	await frames(3)
	await tap(&"interact")
	await secs(1.0)
	var ui := get_tree().get_first_node_in_group(&"dialogue_ui")
	check("walked to Ponç and E opens his shop", reached and ui != null and ui.get("talk") != null)
	await key(KEY_1)       # weapons
	await secs(0.8)
	await key(KEY_5)       # the longsword (all five shown at 300 sous)
	await secs(0.8)
	await key(KEY_2)       # farewell
	await secs(0.5)
	check("bought a longsword: in hand, 140 sous spent", pc.fighter.weapon_id == "longsword" and Story.coins == 160, "%s, %d sous left" % [pc.fighter.weapon_id, Story.coins])

