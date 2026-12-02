shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, world_vertex_coords;
// A torch flame: a camera-facing upright card whose shape is a noise-warped
// teardrop that licks upward. Bright enough to feed the glow pass.

uniform float seed = 0.0;
uniform vec2 size = vec2(0.26, 0.5);
uniform float brightness = 5.0;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	// Stand upright in the world and turn about the vertical to face the camera.
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - origin;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), vec3(to_cam.x, 0.0, to_cam.z) + vec3(0.0001, 0.0, 0.0)));
	float h = 1.0 - UV.y;
	float lean = sin(TIME * 5.3 + seed) * 0.03 * h * h;
	VERTEX = origin + right * ((UV.x - 0.5) * size.x + lean) + vec3(0.0, h * size.y, 0.0);
}

void fragment() {
	float y = 1.0 - UV.y; // 0 at the wick, 1 at the tip
	float t = TIME * 1.5 + seed;
	float n1 = vnoise(vec2(UV.x * 3.0 + seed, y * 2.4 - t * 2.1));
	float n2 = vnoise(vec2(UV.x * 7.5 - seed, y * 5.5 - t * 3.6));
	float x = (UV.x - 0.5) * 2.0 + (n1 - 0.5) * 0.7 * y;
	float width = mix(0.62, 0.0, pow(y, 1.15)) * (0.8 + 0.4 * n2);
	float body = smoothstep(width, width * 0.2, abs(x));
	body *= smoothstep(0.0, 0.07, y);
	body *= 1.0 - smoothstep(0.62, 1.0, y + (n2 - 0.5) * 0.35);
	float heat = body * (1.0 - y * 0.7) * (0.75 + 0.5 * n1);
	vec3 col = mix(vec3(0.85, 0.1, 0.01), vec3(1.0, 0.45, 0.08), smoothstep(0.08, 0.45, heat));
	col = mix(col, vec3(1.0, 0.88, 0.55), smoothstep(0.45, 0.9, heat));
	ALBEDO = col * brightness;
	ALPHA = clamp(body, 0.0, 1.0);
}
