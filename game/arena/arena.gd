extends Node
## The battle arena: waves of enemies with no story. Start it with G (or
## start()); it ends when the player falls and can be started again.

const Enemy := preload("res://combat/enemy.gd")

signal wave_started(number: int)
signal finished(waves_cleared: int)
signal wave_cleared(number: int)

## The first waves are fixed; after them each wave adds one more enemy.
const WAVES := [
	["goblin", "goblin"],
	["goblin", "skirmisher", "goblin"],
	["bandit", "goblin", "shaman"],
	["bandit", "archer", "skirmisher"],
	["brute", "goblin", "goblin", "shaman"],
	["knight", "archer", "bandit"],
	["knight", "brute", "skirmisher", "archer"],
	["knight", "knight", "shaman", "skirmisher", "skirmisher"],
]
const LATE_MIX := ["skirmisher", "bandit", "archer", "knight", "brute", "shaman"]

var spawn_points: Array = [Vector3(0, 0.1, -9)]
var wave_pause := 2.5
var wave := 0
var running := false
var best := 0

var _enemies: Array = []
var _pause_left := 0.0
var _waiting := false


func _ready() -> void:
	name = "Arena"
	add_to_group(&"arena")
	if not InputMap.has_action(&"arena_start"):
		InputMap.add_action(&"arena_start")
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_G
		InputMap.action_add_event(&"arena_start", ev)


func enemies() -> Array:
	var out: Array = []
	for e in _enemies:
		if is_instance_valid(e):
			out.append(e)
	return out


func enemies_alive() -> int:
	var n := 0
	for e in enemies():
		if e.combat and e.combat.fighter.is_alive():
			n += 1
	return n


func _player_combat() -> Node:
	var p := get_tree().get_first_node_in_group(&"player")
	return p.get_node_or_null("Combat") if p else null


func start() -> void:
	stop()
	var pc := _player_combat()
	if pc:
		pc.revive()
	wave = 0
	running = true
	_next_wave()


func stop() -> void:
	running = false
	_waiting = false
	for e in enemies():
		e.queue_free()
	_enemies.clear()


func _next_wave() -> void:
	wave += 1
	_waiting = false
	var roster: Array
	if wave <= WAVES.size():
		roster = WAVES[wave - 1]
	else:
		roster = WAVES[WAVES.size() - 1].duplicate()
		for i in wave - WAVES.size():
			roster.append(LATE_MIX[i % LATE_MIX.size()])
	for i in roster.size():
		var e: CharacterBody3D = Enemy.new()
		e.kind = roster[i]
		var base: Vector3 = spawn_points[i % spawn_points.size()]
		# Several at one point fan out so they do not spawn inside each other.
		var ring := float(i / spawn_points.size())
		e.position = base + Vector3(ring * 1.3, 0.0, ring * 0.9)
		get_parent().add_child(e)
		_enemies.append(e)
	wave_started.emit(wave)


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed(&"arena_start"):
		start()
		return
	if not running:
		return
	var pc := _player_combat()
	if pc and not pc.fighter.is_alive():
		best = maxi(best, wave - 1)
		running = false
		finished.emit(wave - 1)
		return
	if enemies_alive() == 0:
		if not _waiting:
			_waiting = true
			wave_cleared.emit(wave)
			_pause_left = wave_pause
		_pause_left -= delta
		if _pause_left <= 0.0:
			for e in enemies():
				e.queue_free()
			_enemies.clear()
			_next_wave()
