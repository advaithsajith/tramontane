extends Node
## Blood that lasts: splats on a body's armour and cloth, pools on the
## ground, and the finishers (beheading, the blade through the eye-slit, the
## knee). One Gore node sits under each fighting body.

const SHADER := preload("res://combat/blood.gdshader")
const MAX_SPLATS := 16
## Meshes that make up a head, by the names our models use.
const HEAD_MESHES := ["helm", "coif", "hood", "mask", "ears"]

var splat_count := 0

var _model: Node3D
var _skeleton: Skeleton3D
var _mat: ShaderMaterial
var _splats: Array = []
var _ages: Array = []
var _next := 0

static var _pool_tex: Texture2D


func setup(model: Node3D, skeleton: Skeleton3D) -> void:
	name = "Gore"
	_model = model
	_skeleton = skeleton
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_splats.resize(MAX_SPLATS)
	_ages.resize(MAX_SPLATS)
	for i in MAX_SPLATS:
		_splats[i] = Vector4.ZERO
		_ages[i] = 99.0
	_push()
	for m in model.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_overlay = _mat


func _process(delta: float) -> void:
	if _skeleton == null or _mat == null:
		return
	for i in MAX_SPLATS:
		_ages[i] = float(_ages[i]) + delta
	_mat.set_shader_parameter("body_inv", _skeleton.global_transform.affine_inverse())
	_mat.set_shader_parameter("ages", PackedFloat32Array(_ages))


## Blood lands on this body at a world point.
func splat(world: Vector3, radius := 0.12) -> void:
	if _skeleton == null:
		return
	var local: Vector3 = _skeleton.global_transform.affine_inverse() * world
	_splats[_next] = Vector4(local.x, local.y, local.z, radius)
	_ages[_next] = 0.0
	_next = (_next + 1) % MAX_SPLATS
	splat_count += 1
	_push()


func _push() -> void:
	var packed := PackedVector4Array()
	for s in _splats:
		packed.append(s)
	_mat.set_shader_parameter("splats", packed)
	_mat.set_shader_parameter("ages", PackedFloat32Array(_ages))


## A dark pool on the ground below a point.
static func pool(parent: Node, at: Vector3, size := 1.2) -> Decal:
	if _pool_tex == null:
		var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		var n := FastNoiseLite.new()
		n.frequency = 0.06
		for y in 128:
			for x in 128:
				var d := Vector2(x - 64, y - 64).length() / 64.0
				var a := clampf(1.0 - smoothstep(0.35, 0.95, d + n.get_noise_2d(x, y) * 0.45), 0.0, 1.0)
				img.set_pixel(x, y, Color(0.22, 0.01, 0.01, a))
		_pool_tex = ImageTexture.create_from_image(img)
	var dec := Decal.new()
	dec.texture_albedo = _pool_tex
	dec.size = Vector3(size, 0.6, size)
	dec.upper_fade = 0.2
	dec.lower_fade = 0.2
	dec.modulate = Color(1, 1, 1, 0.92)
	parent.add_child(dec)
	dec.global_position = at + Vector3(0, 0.05, 0)
	dec.rotation.y = randf() * TAU
	parent.get_tree().create_timer(90.0).timeout.connect(dec.queue_free)
	return dec


## The head comes off: its meshes fly as one body, blood jets from the neck.
## Returns the flying head, or null if this body has no head meshes.
## Puts the head back after a beheading (on revive or respawn): the helm, coif
## and hood meshes were hidden when the severed copy flew off.
func restore_head() -> void:
	if _model == null:
		return
	for m in _model.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).to_lower() in HEAD_MESHES:
			m.visible = true


func behead(push: Vector3) -> RigidBody3D:
	var head_bone := _skeleton.find_bone("DEF-head")
	if head_bone < 0:
		return null
	var parts: Array[MeshInstance3D] = []
	for m in _model.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).to_lower() in HEAD_MESHES:
			parts.append(m)
	if parts.is_empty():
		return null
	var pose := _skeleton.global_transform * _skeleton.get_bone_global_pose(head_bone)
	var rest := _skeleton.get_bone_global_rest(head_bone)
	var body := RigidBody3D.new()
	body.name = "Head"
	body.mass = 5.0
	var world := get_tree().current_scene if get_tree().current_scene else _model.get_parent()
	world.add_child(body)
	# Copies of the head meshes, unskinned, placed where the head was.
	body.global_transform = pose * rest.affine_inverse()
	for m in parts:
		var copy := MeshInstance3D.new()
		copy.mesh = m.mesh
		copy.transform = _skeleton.global_transform.affine_inverse() * m.global_transform
		for i in m.mesh.get_surface_count():
			copy.set_surface_override_material(i, m.get_active_material(i))
		copy.material_overlay = _mat
		body.add_child(copy)
		m.visible = false
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.14
	shape.shape = ball
	shape.position = rest.origin + Vector3(0, 0.08, 0)
	body.add_child(shape)
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = shape.position
	body.apply_central_impulse(push * body.mass + Vector3(0, 9.0, 0))
	body.apply_torque_impulse(Vector3(randf_range(-2, 2), randf_range(-1, 1), randf_range(-2, 2)))
	get_tree().create_timer(60.0).timeout.connect(body.queue_free)
	jet((_skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone("DEF-neck"))).origin, 1.6)
	return body


## A spurting jet of blood from a point for a while.
func jet(at: Vector3, seconds: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 0.9
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 22.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.0, 0.0)
	m.roughness = 0.2
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m
	p.draw_pass_1 = q
	var world := get_tree().current_scene if get_tree().current_scene else _model.get_parent()
	world.add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(seconds).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.emitting = false)
	get_tree().create_timer(seconds + 1.5).timeout.connect(p.queue_free)
