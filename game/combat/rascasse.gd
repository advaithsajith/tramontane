extends "res://combat/boss.gd"
## Rascasse the Red, a bandit chief who robs the poor as gladly as the rich:
## quick, cunning and fond of dirty tricks.
##   knives   flings three throwing knives in a fan
##   vanish   a puff of smoke, and he steps out behind you with a red-glint blow
##   combo    a fast chain of blows, feinting the first now and then
##   kick     boots your guard aside

var vanished_behind := 0


func _ready() -> void:
	moves = {
		1: {"combo": 3.0, "knives": 2.0, "vanish": 1.0, "single": 2.0},
		2: {"combo": 2.5, "knives": 2.0, "vanish": 2.5, "single": 1.0},
	}
	super._ready()


func _run_move(delta: float, target: Node, dist: float, reach: float) -> void:
	var f := combat.fighter
	match move:
		"knives":
			if move_step < 3 and _move_timer > 0.2 + 0.18 * move_step:
				var side: Vector3 = (target.body.global_position - global_position).cross(Vector3.UP).normalized()
				var aim: Vector3 = target.body.global_position + Vector3(0, 1.1, 0) + side * (float(move_step) - 1.0) * 0.9
				Projectile.launch(get_parent(), global_position + Vector3(0, 1.5, 0), aim, "knife", combat.team, f)
				move_step += 1
			elif move_step >= 3:
				_end()
		"vanish":
			if move_step == 0:
				_smoke(global_position)
				visible = false
				move_step = 1
				_move_timer = 0.0
			elif move_step == 1 and _move_timer > 0.6:
				# Out of the smoke, behind you.
				var behind: Vector3 = target.body.global_position - (target.facing.call() as Vector3) * 1.6
				behind.y = target.body.global_position.y + 0.1
				global_position = behind
				look_at(Vector3(target.body.global_position.x, global_position.y, target.body.global_position.z), Vector3.UP)
				visible = true
				_smoke(global_position)
				vanished_behind += 1
				_glint(Color(1.0, 0.1, 0.05))
				f.unblockable = true
				f.start_attack(Rules.DIRECTIONS[_rng.randi() % 3], true)
				move_step = 2
			elif move_step == 2 and f.state == "idle":
				_end()
		"combo":
			# Now and then the first blow of a chain is a feint.
			if move_step == 0 and f.state == "windup" and _rng.randf() < 0.3:
				f.feint()
			super._run_move(delta, target, dist, reach)
		_:
			super._run_move(delta, target, dist, reach)


func _smoke(at: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = 40
	p.lifetime = 1.4
	p.explosiveness = 0.85
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 90.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0, 0.4, 0)
	pm.scale_min = 2.0
	pm.scale_max = 4.5
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.55, 0.53, 0.5, 0.55)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	p.draw_pass_1 = q
	get_parent().add_child(p)
	p.global_position = at + Vector3(0, 1.0, 0)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)
