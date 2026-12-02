extends RefCounted
## Short bursts at the point of impact: blood for a wound, sparks for steel on steel.

const KINDS := {
	"hit": {"colour": Color(0.28, 0.01, 0.01), "amount": 12, "speed": 1.8, "gravity": -9.8, "size": 0.018, "life": 0.45, "glow": 1.0},
	"blocked": {"colour": Color(1.0, 0.7, 0.3), "amount": 6, "speed": 3.0, "gravity": -7.0, "size": 0.008, "life": 0.22, "glow": 3.0},
	"parried": {"colour": Color(1.0, 0.85, 0.5), "amount": 12, "speed": 4.0, "gravity": -6.0, "size": 0.009, "life": 0.28, "glow": 4.0},
}

static var _materials: Dictionary = {}


## Adds a one-shot burst to `parent` at a world position; it frees itself.
static func spawn(parent: Node, at: Vector3, kind: String, away: Vector3 = Vector3.UP) -> Node3D:
	if not KINDS.has(kind) or not parent.is_inside_tree():
		return null
	var cfg: Dictionary = KINDS[kind]
	var p := GPUParticles3D.new()
	p.add_to_group(&"hit_fx")
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = cfg.amount
	p.lifetime = cfg.life
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = away.normalized() + Vector3.UP * 0.4
	pm.spread = 55.0
	pm.initial_velocity_min = cfg.speed * 0.4
	pm.initial_velocity_max = cfg.speed
	pm.gravity = Vector3(0.0, cfg.gravity, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * cfg.size
	quad.material = _material(kind, cfg)
	p.draw_pass_1 = quad
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	parent.get_tree().create_timer(cfg.life + 0.3).timeout.connect(p.queue_free)
	return p


static func _material(kind: String, cfg: Dictionary) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind]
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var c: Color = cfg.colour
	if cfg.glow > 1.0:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(c.r * cfg.glow, c.g * cfg.glow, c.b * cfg.glow)
	else:
		m.albedo_color = c
		m.roughness = 0.35
	_materials[kind] = m
	return m
