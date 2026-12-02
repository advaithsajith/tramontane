extends Node3D
## Something thrown or shot: an arrow, a throwing knife, a fire-pot. Flies
## under gravity and strikes the first fighter of another team it reaches.
## Arrows and knives are stopped by a raised guard facing them; a fire-pot
## bursts where it lands and burns everyone close.

const Rules := preload("res://combat/combat_rules.gd")
const HitFx := preload("res://combat/hit_fx.gd")

## kind: "arrow", "knife" or "firepot".
var kind := "arrow"
var team := "enemy"
var velocity := Vector3.ZERO
var source: Node = null      ## the thrower's Fighter, for parries and fury
var life := 4.0
var hit := false

const DAMAGE := {"arrow": 18.0, "knife": 14.0, "firepot": 18.0}
const RADIUS := {"arrow": 0.45, "knife": 0.45, "firepot": 0.5}
const BURST := 2.1


func _ready() -> void:
	add_to_group(&"projectiles")
	var mesh := MeshInstance3D.new()
	var m := StandardMaterial3D.new()
	match kind:
		"firepot":
			var s := SphereMesh.new()
			s.radius = 0.11
			s.height = 0.2
			mesh.mesh = s
			m.albedo_color = Color(0.55, 0.3, 0.18)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.4, 0.1)
			m.emission_energy_multiplier = 0.6
		_:
			var c := CylinderMesh.new()
			c.top_radius = 0.008
			c.bottom_radius = 0.008
			c.height = 0.75 if kind == "arrow" else 0.28
			mesh.mesh = c
			mesh.rotation.x = PI / 2.0
			m.albedo_color = Color(0.45, 0.33, 0.2) if kind == "arrow" else Color(0.7, 0.7, 0.72)
	mesh.material_override = m
	add_child(mesh)


func _physics_process(delta: float) -> void:
	if hit:
		return
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	velocity.y -= (9.8 if kind == "firepot" else 3.0) * delta
	var from := global_position
	var to := from + velocity * delta
	if velocity.length() > 0.1:
		look_at(to, Vector3.UP)
	# Ground or wall?
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_bodies = true
	var bodies_hit := get_world_3d().direct_space_state.intersect_ray(q)
	global_position = to
	for c in get_tree().get_nodes_in_group(&"combatants"):
		if c.team == team or c.team == "bystander" or not c.fighter.is_alive() or not is_instance_valid(c.body):
			continue
		var chest: Vector3 = c.body.global_position + Vector3(0, 1.1, 0)
		if chest.distance_to(global_position) < float(RADIUS[kind]) + 0.25:
			_strike(c)
			return
	if not bodies_hit.is_empty():
		if kind == "firepot":
			_burst(bodies_hit.position)
		hit = true
		queue_free()


func _strike(c: Node) -> void:
	hit = true
	if kind == "firepot":
		_burst(global_position)
		queue_free()
		return
	var f: Node = c.fighter
	# A guard raised toward it catches an arrow or a knife.
	var facing: Vector3 = c.facing.call()
	var head_on := facing.dot(-velocity.normalized()) > 0.5
	if f.state == "block" and head_on:
		HitFx.spawn(get_parent(), global_position, "blocked", -velocity)
		f.blocked.emit("thrust")
	else:
		var dmg: float = DAMAGE[kind] * Rules.ARMOUR.get(f.armour_id, Rules.ARMOUR["cloth"]).get("pierce", 1.0)
		f.health = maxf(0.0, f.health - dmg)
		f.damaged.emit(dmg, "thrust")
		HitFx.spawn(get_parent(), global_position, "hit", -velocity)
		if c.gore:
			c.gore.splat(global_position, 0.09)
		if f.health <= 0.0:
			f.state = "dead"
			f.died.emit()
		else:
			f.stagger(0.25)
	queue_free()


## Fire bursts out: everyone close is burned, a guard is no help.
func _burst(at: Vector3) -> void:
	for c in get_tree().get_nodes_in_group(&"combatants"):
		if c.team == team or not c.fighter.is_alive() or not is_instance_valid(c.body):
			continue
		var d: float = c.body.global_position.distance_to(at)
		if d > BURST:
			continue
		var f: Node = c.fighter
		var dmg: float = DAMAGE["firepot"] * (1.0 - d / BURST * 0.6)
		f.health = maxf(0.0, f.health - dmg)
		f.damaged.emit(dmg, "overhead")
		if f.health <= 0.0:
			f.state = "dead"
			f.died.emit()
		else:
			f.stagger(0.5)
	_flames(at)


func _flames(at: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = 60
	p.lifetime = 0.9
	p.explosiveness = 0.9
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 75.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 4.0
	pm.gravity = Vector3(0, 1.5, 0)
	pm.scale_min = 1.0
	pm.scale_max = 3.0
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	grad.colors = PackedColorArray([Color(1, 0.85, 0.4, 1), Color(1, 0.35, 0.05, 0.8), Color(0.15, 0.1, 0.08, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.4, 0.4)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.draw_pass_1 = q
	get_parent().add_child(p)
	p.global_position = at + Vector3(0, 0.2, 0)
	p.emitting = true
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 4.0
	light.omni_range = 6.0
	p.add_child(light)
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		if is_instance_valid(light):
			light.queue_free())
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


## Throws or shoots from `from` toward `at`, choosing a launch that arrives.
static func launch(parent: Node, from: Vector3, at: Vector3, p_kind: String, p_team: String, p_source: Node) -> Node3D:
	var pr: Node3D = load("res://combat/projectile.gd").new()
	pr.kind = p_kind
	pr.team = p_team
	pr.source = p_source
	var flat := Vector3(at.x - from.x, 0, at.z - from.z)
	var dist := flat.length()
	var speed := 26.0 if p_kind == "arrow" else (16.0 if p_kind == "knife" else 11.0)
	var g := 9.8 if p_kind == "firepot" else 3.0
	var t := dist / speed
	var vy := (at.y - from.y + 0.5 * g * t * t) / maxf(t, 0.05)
	pr.velocity = flat.normalized() * speed + Vector3(0, vy, 0)
	parent.add_child(pr)
	pr.global_position = from
	return pr
