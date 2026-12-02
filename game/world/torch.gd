extends Node3D
## A burning torch: a flickering warm light plus the flame itself. Lit at night.

const FlameScript := preload("res://world/flame.gd")

var lit := false

var _light: OmniLight3D
var _flame: Node3D
var _noise := FastNoiseLite.new()
var _t := 0.0
var _base_energy := 2.6


func _ready() -> void:
	add_to_group("torches")
	_noise.seed = get_instance_id() % 10000
	_noise.frequency = 1.3
	_t = randf() * 50.0

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.56, 0.22)
	_light.omni_range = 11.0
	_light.omni_attenuation = 1.4
	_light.light_energy = _base_energy
	_light.light_volumetric_fog_energy = 1.6
	_light.shadow_enabled = true
	_light.shadow_bias = 0.08
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 55.0
	_light.distance_fade_length = 15.0
	_light.distance_fade_shadow = 18.0
	_light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	_light.position = Vector3(0.0, 0.2, 0.0)
	add_child(_light)

	_flame = Node3D.new()
	_flame.name = "Flame"
	_flame.set_script(FlameScript)
	add_child(_flame)

	Clock.hour_changed.connect(_on_hour)
	set_lit(Clock.is_night())


func set_lit(on: bool) -> void:
	lit = on
	_light.visible = on
	_flame.set_lit(on)
	Audio.set_torch_crackle(self, on)


func _on_hour(_h: float) -> void:
	if Clock.is_night() != lit:
		set_lit(Clock.is_night())


func _process(delta: float) -> void:
	if not lit:
		return
	_t += delta
	var n := _noise.get_noise_1d(_t * 6.0) * 0.5 + _noise.get_noise_1d(_t * 17.0) * 0.25
	# Energy only: moving the light would force its shadow map to be redrawn
	# every frame, which costs more than everything else in the ward.
	_light.light_energy = _base_energy * (1.0 + n * 0.45)
