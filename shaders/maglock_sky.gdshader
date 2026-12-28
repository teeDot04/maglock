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
	float v = vnoise(p) * 0.66;
	v += vnoise(p * 2.13 + vec2(17.1, 31.7)) * 0.34;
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

	// Lightweight single-sample drifting clouds gated off below up < 0.05.
	if (up >= 0.05) {
		float horizon_fade = smoothstep(0.05, 0.24, up);
		vec2 dome_uv = dir.xz / max(dir.y + 0.16, 0.18);
		vec2 wind = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);
		float n_base = fbm_cloud(dome_uv * 1.15 + wind);
		float thresh = mix(0.68, 0.42, cloud_coverage);
		float density = smoothstep(thresh, thresh + 0.24, n_base) * horizon_fade;
		float sun_s2 = sun_amt * sun_amt;
		float sun_s4 = sun_s2 * sun_s2;
		float lit = clamp((n_base - thresh) * 3.0 + sun_s4 * 0.35, 0.0, 1.0);
		vec3 cloud_shade = vec3(0.70, 0.68, 0.65);
		vec3 cloud_bright = mix(vec3(0.98, 0.94, 0.86), sun_glow_color, sun_s4 * 0.55);
		vec3 cloud_col = mix(cloud_shade, cloud_bright, lit);
		col = mix(col, cloud_col, density * 0.82);
	}

	float glow = pow(sun_amt, 10.0) * 0.35;
	float disc = smoothstep(cos(sun_disc_size), cos(sun_disc_size * 0.65), sun_amt) * 2.1;
	col += sun_glow_color * (glow + disc);

	COLOR = col;
}
