shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.176, 0.357, 0.541);
uniform vec3 horizon_color : source_color = vec3(0.875, 0.773, 0.616);
uniform vec3 ground_color : source_color = vec3(0.420, 0.325, 0.231);
uniform vec3 sun_glow_color : source_color = vec3(1.0, 0.90, 0.70);
uniform float sun_disc_size : hint_range(0.005, 0.08) = 0.022;

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);
	float down = clamp(-dir.y, 0.0, 1.0);

	vec3 col = mix(horizon_color, zenith_color, smoothstep(0.0, 0.65, up));
	col = mix(col, ground_color, smoothstep(0.0, 0.25, down));

	float sun_amt = max(dot(dir, normalize(LIGHT0_DIRECTION)), 0.0);
	float glow = pow(sun_amt, 10.0) * 0.38;
	float disc = smoothstep(cos(sun_disc_size), cos(sun_disc_size * 0.65), sun_amt) * 2.2;
	col += sun_glow_color * (glow + disc);

	COLOR = col;
}
