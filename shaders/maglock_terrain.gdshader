shader_type spatial;
render_mode cull_back;

uniform sampler2D detail_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sand_color : source_color = vec3(0.72, 0.61, 0.46);
uniform vec3 straw_color : source_color = vec3(0.67, 0.58, 0.37);
uniform vec3 gravel_color : source_color = vec3(0.64, 0.61, 0.56);
uniform vec3 rut_color : source_color = vec3(0.46, 0.38, 0.29);
uniform vec3 rock_color : source_color = vec3(0.49, 0.42, 0.34);
uniform vec3 haze_color : source_color = vec3(0.84, 0.76, 0.62);

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = v_world_pos.xz;
	vec2 p_rot = vec2(p.x * 0.80 - p.y * 0.60, p.x * 0.60 + p.y * 0.80);

	// Dual-scale rotated sampling eliminates visible square tiling across the plain.
	vec3 tex_near = texture(detail_tex, p * 0.26).rgb;
	vec3 tex_mid = texture(detail_tex, p_rot * 0.072).rgb;
	vec3 tex_far = texture(detail_tex, p_rot * 0.021).rgb;

	float lum_near = dot(tex_near, vec3(0.30, 0.59, 0.11));
	float lum_mid = dot(tex_mid, vec3(0.30, 0.59, 0.11));
	float lum_far = dot(tex_far, vec3(0.30, 0.59, 0.11));

	// High-pass pebble breakup averages strictly 1.0 regardless of JPEG brightness.
	float dist = length(p);
	float near_fade = 1.0 - smoothstep(14.0, 58.0, dist);
	float combined_lum = mix(lum_mid, lum_near * 0.65 + lum_mid * 0.35, near_fade);
	float hp_detail = combined_lum - lum_far;
	float hp_mid = lum_mid - lum_far;
	float grain = clamp(1.0 + hp_detail * 3.1, 0.74, 1.26);

	// Organic low-frequency savanna patch noise for sunlit sand vs dry golden straw.
	float wave = 0.5 + 0.5 * sin(p.x * 0.044 + 0.4) * cos(p.y * 0.039 - 0.3);
	float wave2 = 0.5 + 0.5 * sin((p.x - p.y) * 0.027 + 1.2);
	float macro = clamp(wave * 0.60 + wave2 * 0.40 + hp_mid * 2.2, 0.0, 1.0);
	float straw_mask = smoothstep(0.36, 0.72, macro);

	// Keep bare earth inside the camp footprint, push golden straw out onto plains and hills.
	float out_of_camp = smoothstep(22.0, 36.0, max(abs(p.x), abs(p.y)));
	straw_mask *= mix(0.22, 0.88, out_of_camp);
	vec3 col = mix(sand_color, straw_color, straw_mask);

	// Soft dusty grey gravel wash inside camp & spilled patch outside the south gate.
	float wobble = hp_mid * 30.0 + sin(p.x * 0.09) * 2.4;
	float gravel_x = 1.0 - smoothstep(18.0, 31.0, abs(p.x) + wobble * 0.35);
	float gravel_z = 1.0 - smoothstep(21.0, 33.0, abs(p.y) - wobble * 0.28);
	float gate_spill = exp(-((p.x - 1.5) * (p.x - 1.5) / 56.0 + (p.y - 35.5) * (p.y - 35.5) / 42.0));
	float gravel_mask = clamp(gravel_x * gravel_z * 0.48 + gate_spill * 0.62 * smoothstep(-0.02, 0.05, hp_mid), 0.0, 0.72);
	col = mix(col, gravel_color, gravel_mask);

	// Weathered darker edge tone softly grounding the perimeter fence line.
	float fence_d = min(abs(abs(p.x) - 30.0), abs(abs(p.y) - 32.0));
	float in_fence_box = 1.0 - smoothstep(32.0, 38.0, max(abs(p.x), abs(p.y)));
	float fence_band = (1.0 - smoothstep(0.0, 3.8, fence_d)) * in_fence_box;
	col = mix(col, rut_color, fence_band * 0.22);

	// Curving south exit dirt road with twin compacted tire ruts.
	float road_c = 1.0 + sin(max(p.y - 30.0, 0.0) * 0.052) * 4.4;
	float road_z = smoothstep(21.0, 30.0, p.y) * (1.0 - smoothstep(115.0, 145.0, p.y));
	float road_d = abs(p.x - road_c);
	float road_bed = (1.0 - smoothstep(2.4, 7.2, road_d)) * road_z;
	float rut_mask = (1.0 - smoothstep(0.22, 0.92, abs(road_d - 1.48))) * road_z;
	col = mix(col, sand_color * 0.93, road_bed * 0.65);
	col = mix(col, rut_color, rut_mask * 0.52);

	// Steep hillside slopes blend into layered warm sandstone bluff rock.
	float strata = 0.5 + 0.5 * sin(v_world_pos.y * 2.1 + hp_mid * 18.0);
	float slope = clamp((1.0 - clamp(v_world_normal.y, 0.0, 1.0)) * 5.6 + hp_mid * 1.8, 0.0, 1.0);
	float rock_mask = smoothstep(0.20, 0.56, slope);
	vec3 stratified_rock = mix(rock_color * 0.90, rock_color * 1.12, strata);
	col = mix(col, stratified_rock, rock_mask * 0.88);

	// Multiply neutral pebble detail and softly blend distant slopes into warm desert haze.
	col *= grain;
	float haze_t = smoothstep(92.0, 195.0, dist);
	col = mix(col, haze_color, haze_t * 0.42);

	ALBEDO = col;
	ROUGHNESS = mix(0.96, 0.89, clamp(rut_mask + road_bed * 0.25, 0.0, 1.0));
	METALLIC = 0.0;
	SPECULAR = 0.08;
}
