extends "res://combat/boss.gd"
## The Reed King, goblin chieftain of the marsh hills: a hulking goblin with a
## cleaving axe.
##   leap     bounds high and comes down on you: everyone close is thrown back
##   volley   hurls three pots of burning pitch round you
##   summon   shrieks, and goblins pour out of the reeds (once each phase)
##   combo    a flurry of axe blows
const Enemy := preload("res://combat/enemy.gd")

const SLAM_RADIUS := 2.8

var _summoned_in := 0


func _ready() -> void:
	moves = {
		1: {"combo": 3.0, "leap": 2.0, "volley": 1.5, "summon": 1.0, "single": 1.5},
		2: {"combo": 2.5, "leap": 2.5, "volley": 2.5, "summon": 1.0, "single": 0.5},
	}
	super._ready()


func _run_move(delta: float, target: Node, dist: float, reach: float) -> void:
	var f := combat.fighter
	match move:
		"leap":
			if move_step == 0 and is_on_floor():
				_glint(Color(1.0, 0.6, 0.2))
				leap_at(target)
				move_step = 1
			elif move_step == 1 and not _leaping:
				_end()
		"volley":
			if move_step < 3 and _move_timer > 0.35 * (move_step + 1):
				var aim: Vector3 = target.body.global_position + Vector3(randf_range(-2.5, 2.5), 0.2, randf_range(-2.5, 2.5))
				Projectile.launch(get_parent(), global_position + Vector3(0, 2.2, 0), aim, "firepot", combat.team, f)
				move_step += 1
			elif move_step >= 3:
				_end()
		"summon":
			if _summoned_in == phase:
				_end()
				return
			_summoned_in = phase
			for i in 3:
				var g: CharacterBody3D = Enemy.new()
				g.kind = "skirmisher" if i < 2 else "shaman"
				var a := randf() * TAU
				g.position = global_position + Vector3(cos(a), 0.3, sin(a)) * 4.0
				get_parent().add_child(g)
			_end()
		_:
			super._run_move(delta, target, dist, reach)


## Comes down like a falling tree: a heavy blow, and everyone close is thrown back.
func _land() -> void:
	super._land()
	for c in get_tree().get_nodes_in_group(&"combatants"):
		if c.team == combat.team or not c.fighter.is_alive() or not is_instance_valid(c.body):
			continue
		var away: Vector3 = c.body.global_position - global_position
		away.y = 0.0
		if away.length() < SLAM_RADIUS:
			c.fighter.stagger(0.7)
			if c.body.has_method("push"):
				c.body.push(away.normalized() * 4.0)
