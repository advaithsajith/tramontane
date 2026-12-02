extends "res://combat/enemy.gd"
## A boss: one named foe with a moveset of its own instead of single swings.
##   combo     three blows chained without a pause
##   delayed   a charged overhead held high a heartbeat too long, to bait an early dodge
##   charge    a red glint, a running lunge across the ground, an unblockable thrust
##   sweep     a red glint, then an unblockable blow that sweeps all the way round
##   kick      boots a raised guard aside
## Below half health it enters a second phase: faster, and fond of red glints.

signal phase_changed(phase: int)
signal defeated

var moves := {
	1: {"combo": 3.0, "delayed": 2.0, "charge": 1.0, "sweep": 0.7, "single": 2.0},
	2: {"combo": 3.0, "delayed": 2.0, "charge": 2.0, "sweep": 2.2, "single": 1.0},
}
## Moves that may begin out of sword's reach.
var RANGED_MOVES := ["charge", "sweep", "leap", "volley", "summon", "knives", "vanish"]
const GLINT_TIME := 0.55
const DELAY_HOLD := 0.65
const CHARGE_SPEED := 9.5

@export var display_name := "Champion"

var phase := 1
## The move under way ("" between moves), and how far into it.
var move := ""
var move_step := 0
## Moves made, by name (tests and balance read it).
var moves_made: Dictionary = {}

var _move_timer := 0.0
var _last_move := ""
var _charge_dir := Vector3.ZERO


func _ready() -> void:
	super._ready()
	add_to_group(&"boss")
	combat.fighter.died.connect(func() -> void: defeated.emit())


func start_move(m: String) -> void:
	move = m
	move_step = 0
	_move_timer = 0.0
	moves_made[m] = int(moves_made.get(m, 0)) + 1
	match m:
		"charge", "sweep":
			_glint(Color(1.0, 0.1, 0.05))
		"delayed":
			_glint(Color(1.0, 0.8, 0.4))


func _think(delta: float, target: Node, dist: float, reach: float) -> void:
	var f := combat.fighter
	if phase == 1 and f.health < f.max_health * 0.5:
		phase = 2
		phase_changed.emit(2)
	_move_timer += delta
	# Nothing lasts for ever: a move cut short (staggered, out of breath) is dropped.
	if move != "" and _move_timer > 5.0 and f.state in ["idle", "block"]:
		_end()
	_run_move(delta, target, dist, reach)


## One frame of the move under way. Bosses with moves of their own extend this.
func _run_move(delta: float, target: Node, dist: float, reach: float) -> void:
	var f := combat.fighter
	match move:
		"":
			# Between moves: pick the next one when ready; a "single" is an
			# ordinary blow, left to the common fighting sense below.
			if f.state == "idle" and _cooldown <= 0.0 and dist <= reach + 2.5:
				var m := _pick()
				var close_enough: bool = dist <= reach + 0.2 or m in RANGED_MOVES
				if m != "single" and close_enough:
					start_move(m)
					return
			super._think(delta, target, dist, reach)
		"combo":
			# Chain each blow straight out of the last one's recovery.
			if move_step < 3 and (f.state == "idle" or f._can_chain()):
				if f.start_attack(Rules.DIRECTIONS[_rng.randi() % 4]):
					move_step += 1
			if move_step >= 3 and f.state == "idle":
				_end()
		"delayed":
			if move_step == 0 and f.state == "idle":
				if f.start_attack("overhead", true):
					f.hold_windup(DELAY_HOLD)
					move_step = 1
			elif move_step == 1 and f.state == "idle":
				_end()
		"charge":
			if move_step == 0 and _move_timer >= GLINT_TIME:
				_charge_dir = target.body.global_position - global_position
				_charge_dir.y = 0.0
				_charge_dir = _charge_dir.normalized()
				move_step = 1
				_move_timer = 0.0
			elif move_step == 1:
				_push = _charge_dir * CHARGE_SPEED
				if dist <= reach * 0.9 or _move_timer > 0.9:
					f.unblockable = true
					f.start_attack("thrust", true)
					move_step = 2
			elif move_step == 2 and f.state == "idle":
				_end()
		"sweep":
			if move_step == 0 and _move_timer >= GLINT_TIME and f.state in ["idle", "block"]:
				if f.state == "block":
					combat.block(false)
				if f.start_attack("left", true):
					f.unblockable = true
					f.sweeping = true
					move_step = 1
			elif move_step == 1 and f.state == "idle":
				_end()


func _end() -> void:
	move = ""
	var f := combat.fighter
	f.unblockable = false
	f.sweeping = false
	_cooldown = _rng.randf_range(0.5, 1.2) / (1.5 if phase == 2 else 1.0)


func _pick() -> String:
	# Never the same signature move twice running.
	for attempt in 3:
		var m := _roll()
		if m == "single" or m != _last_move:
			_last_move = m if m != "single" else _last_move
			return m
	return "single"


func _roll() -> String:
	var table: Dictionary = moves[phase]
	var total := 0.0
	for k in table:
		total += float(table[k])
	var r := _rng.randf() * total
	for k in table:
		r -= float(table[k])
		if r <= 0.0:
			return k
	return "single"


## A flash on the blade: red warns of a blow that cannot be blocked.
func _glint(colour: Color) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = 6
	p.lifetime = 0.35
	p.explosiveness = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.spread = 180.0
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.4
	pm.gravity = Vector3.ZERO
	pm.scale_min = 1.0
	pm.scale_max = 2.4
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.18, 0.18)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(colour.r * 6.0, colour.g * 6.0, colour.b * 6.0)
	q.material = m
	p.draw_pass_1 = q
	add_child(p)
	p.position = Vector3(0.3, 1.9, -0.4)
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)
