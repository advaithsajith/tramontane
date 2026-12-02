shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;
// Blood that stays where it struck: drawn over a body's own materials. Up to
// 16 splats, kept in the body's own space so they travel with it.

uniform mat4 body_inv;
uniform vec4 splats[16];      // xyz: centre in body space; w: radius (0 = unused)
uniform float ages[16];       // seconds since it landed: wet and bright, then dark and dry

varying vec3 body_pos;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	body_pos = (body_inv * (MODEL_MATRIX * vec4(VERTEX, 1.0))).xyz;
}

void fragment() {
	float cover = 0.0;
	float wet = 0.0;
	for (int i = 0; i < 16; i++) {
		vec4 s = splats[i];
		if (s.w <= 0.0) {
			continue;
		}
		vec3 d = body_pos - s.xyz;
		// Ragged edges, and runs that drip downward.
		float ragged = noise(body_pos * 38.0) * 0.45 + noise(body_pos * 9.0) * 0.35;
		float drip = smoothstep(0.0, -s.w * 2.2, d.y) * smoothstep(s.w * 0.25, 0.0, abs(d.x + d.z * 0.3) - noise(body_pos * 60.0) * 0.02);
		float r = length(d * vec3(1.0, 0.8, 1.0)) / s.w;
		float c = max(1.0 - smoothstep(0.35, 0.95, r + ragged * 0.55 - 0.2), drip * 0.85);
		cover = max(cover, c);
		wet = max(wet, c * (1.0 - smoothstep(4.0, 25.0, ages[i])));
	}
	if (cover < 0.02) {
		discard;
	}
	vec3 fresh = vec3(0.32, 0.005, 0.005);
	vec3 dried = vec3(0.12, 0.02, 0.015);
	ALBEDO = mix(dried, fresh, wet);
	ROUGHNESS = mix(0.7, 0.12, wet);
	SPECULAR = 0.6;
	ALPHA = clamp(cover * 0.95, 0.0, 0.95);
}
