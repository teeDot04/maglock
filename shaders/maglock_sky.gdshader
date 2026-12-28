shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.19, 0.39, 0.60);
uniform vec3 horizon_color : source_color = vec3(0.875, 0.773, 0.616);
uniform vec3 ground_color : source_color = vec3(0.420, 0.325, 0.231);
uniform vec3 sun_glow_color : source_color = vec3(1.0, 0.90, 0.70);
uniform float sun_disc_size : hint_range(0.005, 0.08) = 0.022;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.44;
uniform float cloud_speed : hint_range(0.0, 0.05) = 0.008;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm_cloud(vec2 p) {
	float v = vnoise(p) * 0.56;
	v += vnoise(p * 2.13 + vec2(17.1, 31.7)) * 0.29;
	v += vnoise(p * 4.29 + vec2(5.4, 11.9)) * 0.15;
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float up = clamp(dir.y, 0.0, 1.0);
	float down = clamp(-dir.y, 0.0, 1.0);

	vec3 col = mix(horizon_color, zenith_color, smoothstep(0.0, 0.62, up));
	col = mix(col, ground_color, smoothstep(0.0, 0.25, down));

	float sun_amt = max(dot(dir, sun_dir), 0.0);

	// Lightweight 2D drifting savanna clouds with sunlit rim lighting (zero raymarching).
	float horizon_fade = smoothstep(0.03, 0.24, up);
	if (horizon_fade > 0.001) {
		vec2 dome_uv = dir.xz / max(dir.y + 0.16, 0.18);
		vec2 wind = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);
		float n_base = fbm_cloud(dome_uv * 1.15 + wind);
		float n_sun = fbm_cloud(dome_uv * 1.15 + wind + sun_dir.xz * 0.18);
		float thresh = mix(0.68, 0.42, cloud_coverage);
		float density = smoothstep(thresh, thresh + 0.24, n_base) * horizon_fade;
		float lit = clamp(0.55 + (n_base - n_sun) * 2.8, 0.0, 1.0);
		vec3 cloud_shade = vec3(0.70, 0.68, 0.65);
		vec3 cloud_bright = mix(vec3(0.98, 0.94, 0.86), sun_glow_color, pow(sun_amt, 6.0) * 0.55);
		vec3 cloud_col = mix(cloud_shade, cloud_bright, lit);
		col = mix(col, cloud_col, density * 0.82);
	}

	float glow = pow(sun_amt, 10.0) * 0.35;
	float disc = smoothstep(cos(sun_disc_size), cos(sun_disc_size * 0.65), sun_amt) * 2.1;
	col += sun_glow_color * (glow + disc);

	COLOR = col;
}
