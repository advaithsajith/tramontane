shader_type sky;
// Tramontane sky: atmosphere gradient, sun and moon, stars, and a layer of
// drifting clouds lit by the sun. Driven by sky.gd from the game clock.

uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_direction = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.88);
uniform float sun_energy = 1.0;
uniform float night = 0.0;          // 0 by day, 1 in full night
uniform float cloud_coverage = 0.42; // 0 clear, 1 overcast
uniform float cloud_speed = 0.006;
uniform float sky_energy = 1.0;

// Hashes without sine (Dave Hoskins); stable across GPUs.
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash31(vec3 p) {
	vec3 p3 = fract(p * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	for (int i = 0; i < octaves; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.03 + vec2(17.1, 9.3);
		a *= 0.5;
	}
	return v;
}

float cloud_density(vec2 uv, int octaves) {
	// Large masses, warped a little, with a finer layer eating at the edges.
	vec2 warp = vec2(fbm(uv * 0.7 + 3.1, 2), fbm(uv * 0.7 + 11.7, 2)) - 0.5;
	float n = fbm(uv + warp * 0.9, octaves);
	float detail = fbm(uv * 4.3 + 21.0, max(octaves - 2, 2));
	n = n * 1.12 - (1.0 - detail) * 0.13;
	float lo = 1.0 - cloud_coverage;
	return smoothstep(lo - 0.1, lo + 0.16, n);
}

vec3 atmosphere(vec3 dir, vec3 sun, float sun_height) {
	float up = clamp(dir.y, -0.2, 1.0);
	float day = smoothstep(-0.14, 0.12, sun_height);
	float golden = (1.0 - smoothstep(0.0, 0.42, sun_height)) * day;

	vec3 zenith_day = vec3(0.07, 0.21, 0.56);
	vec3 horizon_day = vec3(0.48, 0.66, 0.88);
	vec3 zenith_dusk = vec3(0.08, 0.12, 0.3);
	vec3 horizon_dusk = vec3(0.86, 0.5, 0.3);
	vec3 zenith_night = vec3(0.0025, 0.005, 0.013);
	vec3 horizon_night = vec3(0.012, 0.018, 0.034);

	vec3 zenith = mix(zenith_day, zenith_dusk, golden);
	vec3 horizon = mix(horizon_day, horizon_dusk, golden);
	// The warm band sits toward the sun; the far side stays cooler.
	float toward = pow(max(dot(normalize(dir.xz + vec2(0.0001)), normalize(sun.xz + vec2(0.0001))), 0.0), 2.0);
	horizon = mix(mix(horizon, vec3(0.45, 0.42, 0.5), golden * 0.7), horizon, mix(1.0, toward, golden));

	float t = pow(1.0 - max(up, 0.0), 3.2);
	vec3 col = mix(zenith, horizon, t);
	vec3 col_night = mix(zenith_night, horizon_night, t);
	col = mix(col_night, col, day);
	// Below the horizon: a dim ground haze so reflections are not black.
	col = mix(col, col * 0.35 + vec3(0.02, 0.018, 0.015) * day, smoothstep(0.0, -0.18, dir.y));
	return col;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun = normalize(sun_direction);
	vec3 moon = normalize(moon_direction);
	float sun_height = sun.y;
	float day = smoothstep(-0.14, 0.12, sun_height);
	int octaves = AT_CUBEMAP_PASS ? 3 : 5;

	vec3 col = atmosphere(dir, sun, sun_height);

	// Sun: disk, tight corona, broad forward-scatter glow.
	float sd = max(dot(dir, sun), 0.0);
	vec3 sun_tint = sun_color * sun_energy;
	vec3 sun_part = sun_tint * (pow(sd, 2200.0) * 26.0 + pow(sd, 180.0) * 0.9 + pow(sd, 9.0) * 0.16);
	sun_part *= smoothstep(-0.03, 0.02, dir.y) * smoothstep(-0.08, 0.02, sun_height);

	// Stars: sparse points on a direction grid, twinkling.
	vec3 stars = vec3(0.0);
	if (night > 0.01 && dir.y > -0.05) {
		vec3 sp = dir * 190.0;
		vec3 cell = floor(sp);
		float h = hash31(cell);
		if (h > 0.9965) {
			vec3 c = cell + 0.5 + (vec3(hash31(cell + 1.3), hash31(cell + 2.7), hash31(cell + 4.1)) - 0.5) * 0.6;
			float d = length(sp - c);
			float tw = 0.75 + 0.25 * sin(TIME * (1.5 + h * 40.0) + h * 600.0);
			float mag = pow(hash31(cell + 7.7), 3.0) * 2.4 + 0.25;
			vec3 tint = mix(vec3(0.75, 0.84, 1.0), vec3(1.0, 0.88, 0.72), hash31(cell + 9.1));
			stars = tint * mag * tw * smoothstep(0.42, 0.0, d);
		}
		stars *= night * smoothstep(-0.02, 0.2, dir.y);
	}

	// Moon: soft disk with a faint halo.
	float md = max(dot(dir, moon), 0.0);
	vec3 moon_part = vec3(0.86, 0.9, 1.0) * (smoothstep(0.99955, 0.9998, md) * 1.6 + pow(md, 260.0) * 0.12 + pow(md, 24.0) * 0.02);
	moon_part *= night * smoothstep(-0.02, 0.05, dir.y);

	// Clouds on a flat layer overhead, thinning toward the horizon.
	float cloud = 0.0;
	vec3 cloud_col = vec3(0.0);
	if (dir.y > 0.012 && cloud_coverage > 0.01) {
		vec2 uv = dir.xz / (dir.y + 0.11) * 1.7 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);
		float d0 = cloud_density(uv, octaves);
		if (d0 > 0.001) {
			// Sample again toward the light: thicker there means this point is shaded.
			vec3 light_dir = mix(moon, sun, day);
			float d1 = cloud_density(uv + light_dir.xz * 0.16, max(octaves - 2, 2));
			float shade = clamp(1.0 - d1 * 0.75, 0.15, 1.0);
			float golden = (1.0 - smoothstep(0.0, 0.42, sun_height)) * day;
			vec3 lit = mix(vec3(1.0, 0.98, 0.95), vec3(1.0, 0.62, 0.38), golden) * (0.35 + sun_energy * 0.5);
			vec3 dark = mix(vec3(0.34, 0.39, 0.5), vec3(0.28, 0.22, 0.3), golden);
			cloud_col = mix(dark, lit, shade) * day + vec3(0.016, 0.02, 0.032) * (1.0 - day) * (0.6 + shade);
			// Silver lining where thin cloud crosses the sun or moon.
			cloud_col += sun_tint * pow(sd, 22.0) * (1.0 - d0) * 0.55 * day;
			cloud_col += vec3(0.5, 0.56, 0.7) * pow(md, 40.0) * (1.0 - d0) * 0.2 * night;
			cloud = d0 * smoothstep(0.012, 0.16, dir.y);
		}
	}

	col += sun_part * (1.0 - cloud * 0.92);
	col += (stars + moon_part) * (1.0 - cloud);
	col = mix(col, cloud_col, cloud);
	COLOR = col * sky_energy;
}
