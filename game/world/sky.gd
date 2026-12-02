extends Node
## Day and night. Builds the Environment for the sibling "Env" node and drives
## the sibling "Sun" and "Moon" lights from Clock.hour.
## Compass: north is -Z, east is +X.

const SUNRISE := 6.0
const SUNSET := 19.5
const MAX_ELEVATION := 64.0
const SUN_ENERGY_MAX := 1.9

var env: Environment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var moon: DirectionalLight3D


## Degrees above the horizon; negative at night.
static func sun_elevation_deg(hour: float) -> float:
	var t := (hour - SUNRISE) / (SUNSET - SUNRISE)
	if t >= 0.0 and t <= 1.0:
		return sin(t * PI) * MAX_ELEVATION
	var night := 24.0 - (SUNSET - SUNRISE)
	var n := fposmod(hour - SUNSET, 24.0) / night
	return -sin(n * PI) * 40.0


## Compass bearing of the sun, degrees clockwise from north.
static func sun_azimuth_deg(hour: float) -> float:
	var t := (hour - SUNRISE) / (SUNSET - SUNRISE)
	return lerpf(75.0, 285.0, clampf(t, -0.2, 1.2))


static func sun_energy(hour: float) -> float:
	var el := sun_elevation_deg(hour)
	return SUN_ENERGY_MAX * smoothstep(-1.0, 14.0, el)


static func _dir(azimuth_deg: float, elevation_deg: float) -> Vector3:
	var az := deg_to_rad(azimuth_deg)
	var el := deg_to_rad(elevation_deg)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))


func _ready() -> void:
	sun = get_node("../Sun")
	moon = get_node_or_null("../Moon")
	_build_environment()
	(get_node("../Env") as WorldEnvironment).environment = env
	Graphics.register_environment(env)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 110.0
	sun.directional_shadow_blend_splits = true
	sun.light_angular_distance = Graphics.sun_angular_distance()
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	if moon:
		moon.shadow_enabled = true
		moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		moon.directional_shadow_max_distance = 70.0
		moon.light_color = Color(0.55, 0.68, 1.0)
		moon.light_angular_distance = 0.0
		moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	Clock.hour_changed.connect(_on_hour)
	Graphics.changed.connect(_on_graphics_changed)
	_on_hour(Clock.hour)


func _on_graphics_changed() -> void:
	sun.light_angular_distance = Graphics.sun_angular_distance()


func _build_environment() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://world/sky.gdshader")
	sky_mat.set_shader_parameter("cloud_coverage", 0.42)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0

	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_read_sky_light = true
	env.sdfgi_bounce_feedback = 0.45
	env.sdfgi_min_cell_size = 0.25
	env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
	# Bright southern light bounces off pale stone: shade stays readable.
	env.sdfgi_energy = 1.35

	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.05
	env.ssao_power = 1.25
	env.ssil_radius = 4.0

	env.ssr_enabled = true
	env.ssr_max_steps = 32
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0

	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	env.fog_enabled = true
	env.fog_density = 0.0012
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.12

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_gi_inject = 0.6
	env.volumetric_fog_ambient_inject = 0.2
	env.volumetric_fog_sky_affect = 0.1

	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.04


func _on_hour(hour: float) -> void:
	var el := sun_elevation_deg(hour)
	var az := sun_azimuth_deg(hour)
	var energy := sun_energy(hour)

	# The light shines along its -Z, so its +Z points back at the sun.
	var to_sun := _dir(az, maxf(el, 2.0))
	sun.global_transform = Transform3D(Basis.looking_at(-to_sun, Vector3.UP), Vector3.ZERO)
	sun.light_energy = energy
	sun.visible = energy > 0.01
	# Warm and red near the horizon, near-white overhead.
	var high := smoothstep(0.0, 26.0, el)
	sun.light_color = Color(1.0, 0.6, 0.34).lerp(Color(1.0, 0.955, 0.89), high)

	var night := 1.0 - smoothstep(-8.0, 4.0, el)
	var to_moon := _dir(az + 180.0, 48.0)
	sky_mat.set_shader_parameter("sun_direction", _dir(az, el))
	sky_mat.set_shader_parameter("moon_direction", to_moon)
	sky_mat.set_shader_parameter("sun_color", sun.light_color)
	sky_mat.set_shader_parameter("sun_energy", clampf(energy / SUN_ENERGY_MAX, 0.0, 1.0))
	sky_mat.set_shader_parameter("night", night)
	if moon:
		moon.global_transform = Transform3D(Basis.looking_at(-to_moon, Vector3.UP), Vector3.ZERO)
		moon.light_energy = 0.16 * night
		moon.visible = night > 0.02

	# Keep a little cool sky light at night so shapes stay readable.
	env.background_energy_multiplier = 1.0
	# Evening haze is a little thicker and warmer; night fog is thin and blue.
	var low_sun := (1.0 - high) * (1.0 - night)
	# When the ward is all in shadow the sky alone is too dim to play in, so a
	# cool fill is blended in at dusk and takes over at night.
	var fill := maxf(night, low_sun * 0.6)
	env.ambient_light_sky_contribution = lerpf(1.0, 0.0, night)
	env.ambient_light_color = Color(0.2, 0.26, 0.4)
	env.ambient_light_energy = lerpf(0.0, 0.5, fill)
	env.tonemap_exposure = lerpf(1.0, 1.25, night) + low_sun * 0.55
	env.volumetric_fog_density = lerpf(0.007, 0.014, low_sun)
	env.volumetric_fog_albedo = Color(0.9, 0.9, 0.92).lerp(Color(1.0, 0.9, 0.78), low_sun)
	env.fog_light_color = Color(0.62, 0.72, 0.86).lerp(Color(0.95, 0.62, 0.4), low_sun).lerp(Color(0.04, 0.06, 0.1), night)
	env.fog_sun_scatter = lerpf(0.15, 0.45, low_sun)
