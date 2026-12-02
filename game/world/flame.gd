extends Node3D
## The visible part of a torch: a shader-drawn flame and a few rising sparks.

const FLAME_SHADER := preload("res://world/flame.gdshader")

var _quad: MeshInstance3D
var _sparks: GPUParticles3D

static var _spark_process: ParticleProcessMaterial
static var _spark_material: StandardMaterial3D


func _ready() -> void:
	_quad = MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.26, 0.5)
	_quad.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = FLAME_SHADER
	mat.set_shader_parameter("seed", randf() * 100.0)
	_quad.material_override = mat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves the card, so give culling a box that always contains it.
	_quad.custom_aabb = AABB(Vector3(-0.4, -0.1, -0.4), Vector3(0.8, 0.8, 0.8))
	add_child(_quad)

	_sparks = GPUParticles3D.new()
	_sparks.amount = 7
	_sparks.lifetime = 1.3
	_sparks.randomness = 1.0
	_sparks.local_coords = false
	_sparks.process_material = _get_spark_process()
	var dot := QuadMesh.new()
	dot.size = Vector2(0.014, 0.014)
	dot.material = _get_spark_material()
	_sparks.draw_pass_1 = dot
	_sparks.visibility_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 3, 2))
	_sparks.position = Vector3(0.0, 0.12, 0.0)
	add_child(_sparks)


func set_lit(on: bool) -> void:
	visible = on
	_sparks.emitting = on


static func _get_spark_process() -> ParticleProcessMaterial:
	if _spark_process:
		return _spark_process
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.04
	p.direction = Vector3.UP
	p.spread = 28.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.3
	p.gravity = Vector3(0.0, 0.35, 0.0)
	p.turbulence_enabled = true
	p.turbulence_noise_strength = 0.6
	p.turbulence_noise_scale = 2.0
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	grad.colors = PackedColorArray([Color(1.0, 0.8, 0.4, 1.0), Color(1.0, 0.4, 0.1, 0.8), Color(0.6, 0.1, 0.0, 0.0)])
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	p.color_ramp = gt
	_spark_process = p
	return p


static func _get_spark_material() -> StandardMaterial3D:
	if _spark_material:
		return _spark_material
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(4.0, 2.4, 1.0)
	_spark_material = m
	return m
