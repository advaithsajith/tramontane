extends Node
## Graphics presets and global-illumination mode. Scenes hand their Environment
## to register_environment(); VoxelGI nodes join the "voxel_gi" group.

signal changed

const PRESETS := {
	"low": {
		"scale": 0.67, "scale_mode": Viewport.SCALING_3D_MODE_FSR, "taa": false, "fxaa": true,
		"shadow_size": 2048, "shadow_quality": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"ssao": false, "ssil": false, "ssr": false, "ssr_steps": 16, "fog": false, "glow": true,
		"gi_half": true, "sdfgi_cascades": 3, "sdfgi_rays": RenderingServer.ENV_SDFGI_RAY_COUNT_4,
		"lod_threshold": 3.0, "sun_angular": 0.0,
	},
	"medium": {
		"scale": 0.77, "scale_mode": Viewport.SCALING_3D_MODE_FSR, "taa": false, "fxaa": true,
		"shadow_size": 4096, "shadow_quality": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"ssao": true, "ssil": false, "ssr": false, "ssr_steps": 32, "fog": true, "glow": true,
		"gi_half": true, "sdfgi_cascades": 4, "sdfgi_rays": RenderingServer.ENV_SDFGI_RAY_COUNT_8,
		"lod_threshold": 1.5, "sun_angular": 0.0,
	},
	"high": {
		"scale": 1.0, "scale_mode": Viewport.SCALING_3D_MODE_BILINEAR, "taa": true, "fxaa": false,
		"shadow_size": 4096, "shadow_quality": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		"ssao": true, "ssil": true, "ssr": true, "ssr_steps": 64, "fog": true, "glow": true,
		"gi_half": false, "sdfgi_cascades": 4, "sdfgi_rays": RenderingServer.ENV_SDFGI_RAY_COUNT_16,
		"lod_threshold": 1.0, "sun_angular": 0.6,
	},
}
const GI_MODES := ["sdfgi", "voxel", "none"]

var current_preset := "medium"
var current_gi := "sdfgi"
var _env: Environment


func register_environment(env: Environment) -> void:
	_env = env
	_apply()


func apply_preset(preset: String) -> bool:
	if not PRESETS.has(preset):
		return false
	current_preset = preset
	_apply()
	return true


func set_gi(mode: String) -> bool:
	if not GI_MODES.has(mode):
		return false
	current_gi = mode
	_apply()
	return true


## Angular size of the sun for shadow softening; above zero switches on
## contact-hardening shadows, which cost about 6 fps on an RTX 3050 Ti.
func sun_angular_distance() -> float:
	return PRESETS[current_preset].sun_angular


func _apply() -> void:
	var p: Dictionary = PRESETS[current_preset]
	var vp := get_viewport()
	if vp:
		vp.scaling_3d_mode = p.scale_mode
		vp.scaling_3d_scale = p.scale
		vp.use_taa = p.taa
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if p.fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
		vp.mesh_lod_threshold = p.lod_threshold
	RenderingServer.directional_shadow_atlas_set_size(p.shadow_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p.shadow_quality)
	RenderingServer.positional_soft_shadow_filter_set_quality(p.shadow_quality)
	RenderingServer.gi_set_use_half_resolution(p.gi_half)
	RenderingServer.environment_set_sdfgi_ray_count(p.sdfgi_rays)
	if _env:
		_env.ssao_enabled = p.ssao
		_env.ssil_enabled = p.ssil
		_env.ssr_enabled = p.ssr
		_env.ssr_max_steps = p.ssr_steps
		_env.volumetric_fog_enabled = p.fog
		_env.glow_enabled = p.glow
		_env.sdfgi_enabled = current_gi == "sdfgi"
		_env.sdfgi_cascades = p.sdfgi_cascades
	if is_inside_tree():
		for n in get_tree().get_nodes_in_group("voxel_gi"):
			n.visible = current_gi == "voxel"
	changed.emit()
