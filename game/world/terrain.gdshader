shader_type spatial;
// Terrain: grass, dry earth, gravel road and rock blended by the vertex colour
// the mesh builder writes (R road, G rock, B dry ground). Textures tile at
// their real size and are broken up by a second, rotated sample far away.

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_m = 2.0;
uniform vec3 grass_tint : source_color = vec3(0.62, 0.8, 0.36);
uniform vec3 far_grass : source_color = vec3(0.24, 0.33, 0.11);

varying vec3 blend;
varying float far;

void vertex() {
	blend = COLOR.rgb;
	far = clamp(length(VERTEX - (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz) / 90.0, 0.0, 1.0);
}

vec4 tri(sampler2D tex, vec2 uv) {
	// Two samples at different scales and angles hide the repeat.
	vec2 uv2 = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * uv * 0.27 + 0.31;
	return mix(texture(tex, uv), texture(tex, uv2), 0.35);
}

void fragment() {
	vec2 uv = UV / tile_m;
	float road = smoothstep(0.15, 0.6, blend.r);
	float rock = blend.g;
	float dirt = blend.b * (1.0 - road);
	vec3 a_grass = tri(grass_albedo, uv).rgb * grass_tint;
	vec3 a = mix(a_grass, tri(dirt_albedo, uv).rgb, dirt);
	a = mix(a, tri(rock_albedo, uv * 0.5).rgb, rock);
	a = mix(a, tri(road_albedo, uv).rgb, road);
	vec3 n = mix(tri(grass_normal, uv).rgb, tri(dirt_normal, uv).rgb, dirt);
	n = mix(n, tri(rock_normal, uv * 0.5).rgb, rock);
	n = mix(n, tri(road_normal, uv).rgb, road);
	vec3 orm = mix(tri(grass_orm, uv).rgb, tri(dirt_orm, uv).rgb, dirt);
	orm = mix(orm, tri(rock_orm, uv * 0.5).rgb, rock);
	orm = mix(orm, tri(road_orm, uv).rgb, road);
	// Far away, fields read as one green rather than a grey average of the texture.
	ALBEDO = mix(a, mix(far_grass, a, max(road, rock)), smoothstep(0.35, 1.0, far) * (1.0 - dirt * 0.5));
	NORMAL_MAP = mix(n, vec3(0.5, 0.5, 1.0), far * 0.6);
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.3;
	// Dry earth, gravel and grass are matte: the road's map read glossy, like a wet street.
	ROUGHNESS = max(orm.g, 0.82);
	SPECULAR = 0.3;
	METALLIC = 0.0;
}
