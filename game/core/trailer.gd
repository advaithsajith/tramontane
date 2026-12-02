extends Node
## Records the trailer: a scripted camera tour of the ward with an arena fight.
## Started by the debug layer (`--do=trailer`) while Godot runs in movie mode:
##   GODOT --path game --write-movie out.avi --fixed-fps 30 --resolution 1280x720 -- --debug-layer --do=trailer

## hour, seconds, camera from/to, look-at from/to, and what happens.
const SHOTS := [
	{"hour": 8.2, "time": 6.0, "from": Vector3(-13, 15.5, 24), "to": Vector3(-4, 9.5, 12), "look": Vector3(0, 7, -14), "look_to": Vector3(0, 6, -14)},
	{"hour": 11.0, "time": 4.5, "from": Vector3(-1.5, 1.5, -6.8), "to": Vector3(-3.6, 1.35, -8.4), "look": Vector3(-6, 0.95, -10.5), "look_to": Vector3(-6.4, 0.95, -10.4)},
	{"hour": 14.5, "time": 5.5, "from": Vector3(2.6, 1.3, 9.2), "to": Vector3(-2.4, 1.6, 9.0), "look": Vector3(0, 1.25, 11.2), "look_to": Vector3(0, 1.3, 11.2), "act": "hero"},
	{"hour": 16.2, "time": 13.0, "from": Vector3(6.5, 2.6, 5.5), "to": Vector3(-5.5, 2.2, 4.0), "act": "fight"},
	{"hour": 18.9, "time": 5.5, "from": Vector3(11, 2.2, 10), "to": Vector3(8.5, 2.6, 6.5), "look": Vector3(-2, 5, -14), "look_to": Vector3(0, 6, -14)},
	{"hour": 22.0, "time": 6.5, "from": Vector3(3.2, 1.55, -8.2), "to": Vector3(1.9, 1.75, -9.8), "look": Vector3(-1.2, 3.0, -13.4), "look_to": Vector3(0, 3.2, -13.4), "act": "title"},
]
const FADE := 0.45

var _cam: Camera3D
var _fade: ColorRect
var _title: Label
var _player: CharacterBody3D
var _shot := -1
var _t := 0.0
var _swing := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 7
	_player = get_tree().get_first_node_in_group(&"player")
	_cam = Camera3D.new()
	_cam.fov = 52.0
	add_child(_cam)
	_cam.make_current()
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)
	_title = Label.new()
	_title.text = "TRAMONTANE"
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 86)
	_title.add_theme_color_override("font_color", Color(0.9, 0.74, 0.36))
	_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_title.add_theme_constant_override("outline_size", 14)
	_title.modulate.a = 0.0
	layer.add_child(_title)
	for n in get_tree().get_nodes_in_group(&"menu"):
		n.show_page("")
	var hud := get_tree().root.find_child("Hud", true, false)
	if hud:
		hud.process_mode = Node.PROCESS_MODE_DISABLED
		hud.visible = false
	Graphics.apply_preset("high")
	Clock.running = false
	_next()


func _next() -> void:
	_shot += 1
	_t = 0.0
	if _shot >= SHOTS.size():
		get_tree().quit()
		return
	var s: Dictionary = SHOTS[_shot]
	Clock.set_hour(s.hour)
	var arena := get_tree().get_first_node_in_group(&"arena")
	match s.get("act", ""):
		"hero":
			_place_player(Vector3(0, 0.1, 11.2), 0.0)
		"fight":
			_place_player(Vector3(0, 0.1, 3.0), 0.0)
			if arena:
				arena.start()
				arena.wave = 3
				for e in arena.enemies():
					e.queue_free()
				arena._enemies.clear()
				arena._next_wave()
		_:
			if arena:
				arena.stop()
			_place_player(Vector3(15.5, 0.1, 12.5), 0.0)  # out of frame


func _place_player(at: Vector3, yaw: float) -> void:
	if _player == null:
		return
	var pc: Node = _player.get_node_or_null("Combat")
	if pc:
		pc.revive()
		pc.lock_target = null
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.set_view("third")
	_player.set_look(yaw, 0.0)
	_player.face_look()


func _process(delta: float) -> void:
	if _shot < 0 or _shot >= SHOTS.size():
		return
	var s: Dictionary = SHOTS[_shot]
	_t += delta
	var k := clampf(_t / s.time, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	_cam.make_current()
	var pos: Vector3 = (s.from as Vector3).lerp(s.to, e)
	var look: Vector3
	if s.get("act", "") == "fight" and _player:
		look = _player.global_position + Vector3(0, 1.2, 0)
		pos = look + (pos - Vector3(0, 0, 3.0)).normalized() * 6.2 + Vector3(0, 0.6, 0)
		_fight(delta)
	else:
		look = (s.look as Vector3).lerp(s.look_to, e)
	_cam.global_position = pos
	_cam.look_at(look, Vector3.UP)
	_fade.color.a = maxf(1.0 - _t / FADE, 1.0 - (s.time - _t) / FADE) if (_t < FADE or s.time - _t < FADE) else 0.0
	if s.get("act", "") == "title":
		_title.modulate.a = clampf((_t - 1.6) / 1.2, 0.0, 1.0) * clampf((s.time - _t) / FADE, 0.0, 1.0)
	if _t >= s.time:
		_next()


## Plays the knight during the fight shot: lock on, close in, strike, guard, roll.
func _fight(delta: float) -> void:
	var pc: Node = _player.get_node_or_null("Combat")
	if pc == null or not pc.fighter.is_alive():
		return
	pc.scripted = true
	if pc.lock_target == null:
		pc.toggle_lock()
	var target: Node = pc.lock_target
	Input.action_release(&"move_forward")
	if target == null:
		return
	var gap: float = (target.body.global_position - _player.global_position).length()
	var foe = target.fighter
	if gap > 1.45:
		Input.action_press(&"move_forward")
	_swing -= delta
	if (foe.state == "windup") and gap < 2.2 and pc.fighter.state == "idle" and _rng.randf() < 0.5:
		pc.block(true, foe.direction)
		_swing = 0.5
	elif pc.fighter.state == "block" and foe.state != "windup" and foe.state != "release":
		pc.block(false)
	elif _swing <= 0.0 and gap < 1.75 and pc.fighter.state == "idle":
		pc.attack(["left", "right", "overhead", "thrust"][_rng.randi() % 4])
		_swing = _rng.randf_range(0.9, 1.4)
