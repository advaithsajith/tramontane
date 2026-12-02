shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
// Grass and wildflowers: sway with gusting wind and part round the player.
// UV.y is height up the blade (0 root, 1 tip). INSTANCE_CUSTOM: for grass
// r = colour variation, g = dryness; for flowers rgb = petal colour, a = 1.
// Vertex colour red marks a flower head.

global uniform vec3 player_pos;
uniform vec3 root_col : source_color = vec3(0.08, 0.16, 0.035);
uniform vec3 tip_col : source_color = vec3(0.36, 0.56, 0.12);
uniform vec3 dry_col : source_color = vec3(0.76, 0.64, 0.28);
uniform vec3 stem_col : source_color = vec3(0.2, 0.34, 0.1);
uniform vec2 wind_dir = vec2(0.9, 0.42);
uniform float wind_strength = 0.22;

varying float h;
varying vec4 inst;
varying float head;

void vertex() {
	h = UV.y;
	inst = INSTANCE_CUSTOM;
	head = COLOR.r;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 origin = MODEL_MATRIX[3].xyz;
	// Gusts roll across the field as broad waves, with a quick flutter on top.
	float t = TIME;
	float wave = sin(dot(origin.xz, wind_dir) * 0.11 - t * 1.6) * 0.5 + 0.5;
	float gust = wave * wave + 0.25;
	float flutter = sin(t * 4.3 + origin.x * 1.7 + origin.z * 1.3) * 0.12;
	vec2 sway = normalize(wind_dir) * wind_strength * (gust + flutter);
	// Part round the player: push away, and press the tips down.
	vec2 away = origin.xz - player_pos.xz;
	float d = length(away);
	float push = (1.0 - smoothstep(0.25, 1.4, d)) * step(abs(origin.y - player_pos.y), 2.5);
	vec2 parted = d > 0.001 ? away / d * push * 0.75 : vec2(0.0);
	// Bow down out of the camera's way, so a third-person view is never a wall of blades.
	vec2 from_cam = origin.xz - CAMERA_POSITION_WORLD.xz;
	float near_cam = 1.0 - smoothstep(1.2, 3.4, length(from_cam));
	push = max(push, near_cam * 0.9);
	parted += length(from_cam) > 0.001 ? normalize(from_cam) * near_cam * 0.5 : vec2(0.0);
	float bend = h * h;
	vec3 offset = vec3(sway.x + parted.x, -push * 0.45 - length(sway) * 0.25, sway.y + parted.y) * bend;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * offset;
}

void fragment() {
	vec3 col;
	if (inst.a > 0.5) {
		col = head > 0.5 ? inst.rgb : mix(stem_col * 0.6, stem_col, h);
	} else {
		vec3 tip = mix(tip_col, dry_col, clamp(inst.g, 0.0, 1.0));
		tip *= 0.85 + inst.r * 0.3;
		col = mix(root_col, tip, smoothstep(0.0, 0.9, h));
	}
	ALBEDO = col;
	ROUGHNESS = 0.7;
	SPECULAR = 0.25;
	// Light shines through thin blades when the sun is behind them.
	BACKLIGHT = col * 0.6 * h;
	// Soften the shading of thin cards toward the sky so fields read as a mass.
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.55));
	AO = mix(0.55, 1.0, h);
	AO_LIGHT_AFFECT = 0.6;
}
