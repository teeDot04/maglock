shader_type spatial;
render_mode cull_back;

uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform sampler2D pebble_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D pebble_nor : hint_normal, filter_linear_mipmap, repeat_enable;

uniform vec3 sand_color : source_color = vec3(0.73, 0.62, 0.46);
uniform vec3 straw_color : source_color = vec3(0.68, 0.59, 0.36);
uniform vec3 gravel_color : source_color = vec3(0.64, 0.61, 0.55);
uniform vec3 rut_color : source_color = vec3(0.47, 0.38, 0.28);
uniform vec3 rock_color : source_color = vec3(0.50, 0.42, 0.33);
uniform vec3 haze_color : source_color = vec3(0.86, 0.77, 0.62);

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Build stable planar terrain tangent frame so close-range normal maps need zero generate_tangents().
	TANGENT = normalize(cross(vec3(0.0, 0.0, 1.0), NORMAL));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

void fragment() {
	vec2 p = v_world_pos.xz;
	vec2 p_rot = vec2(p.x * 0.80 - p.y * 0.60, p.x * 0.60 + p.y * 0.80);
	float dist = length(p);
	float dist_cam = length(v_world_pos - CAMERA_POSITION_WORLD);

	// Terrain3D-style painted RGBA control splat mapped across [-180, 180].
	vec2 splat_uv = clamp((p + 180.0) / 360.0, 0.0, 1.0);
	vec4 splat = texture(splat_map, splat_uv);

	// Dual-scale anti-tiling samples from existing camp textures (0 extra APK bytes).
	vec3 peb_near = texture(pebble_tex, p * 0.30).rgb;
	vec3 peb_mid = texture(pebble_tex, p_rot * 0.078).rgb;
	vec3 snd_near = texture(sand_tex, p_rot * 0.22).rgb;
	vec3 snd_far = texture(pebble_tex, p * 0.022).rgb;

	float l_peb_n = dot(peb_near, vec3(0.30, 0.59, 0.11));
	float l_peb_m = dot(peb_mid, vec3(0.30, 0.59, 0.11));
	float l_snd_n = dot(snd_near, vec3(0.30, 0.59, 0.11));
	float l_far = dot(snd_far, vec3(0.30, 0.59, 0.11));

	// Self-normalizing high-pass breakup averages 0.0 regardless of source JPEG brightness.
	float near_fade = 1.0 - smoothstep(14.0, 52.0, dist_cam);
	float hp_peb = mix(l_peb_m, l_peb_n * 0.68 + l_peb_m * 0.32, near_fade) - l_far;
	float hp_snd = mix(l_peb_m * 0.5 + l_far * 0.5, l_snd_n, near_fade) - l_far;

	// Height-weighted splat blending lets pebbles poke sharply through dirt and straw borders.
	float h_bias = clamp(hp_peb * 4.5, -0.35, 0.35);
	float w_straw = clamp(smoothstep(0.14, 0.68, splat.r - h_bias * 0.35), 0.0, 1.0);
	float w_gravel = clamp(smoothstep(0.18, 0.62, splat.g + h_bias * 0.55), 0.0, 1.0);
	float w_rut = clamp(smoothstep(0.14, 0.58, splat.b + h_bias * 0.30), 0.0, 1.0);

	float slope = clamp((1.0 - clamp(v_world_normal.y, 0.0, 1.0)) * 5.8 + h_bias * 0.45, 0.0, 1.0);
	float w_rock = clamp(max(smoothstep(0.18, 0.56, slope), smoothstep(0.24, 0.66, splat.a + h_bias * 0.40)), 0.0, 1.0);

	vec3 c_sand = sand_color * clamp(1.0 + hp_snd * 2.2, 0.80, 1.22);
	vec3 c_straw = straw_color * clamp(1.0 + hp_snd * 2.5, 0.78, 1.22);
	vec3 c_gravel = gravel_color * clamp(1.0 + hp_peb * 3.4, 0.72, 1.28);
	vec3 c_rut = rut_color * clamp(1.0 + hp_peb * 2.8, 0.74, 1.24);
	float strata = 0.5 + 0.5 * sin(v_world_pos.y * 2.3 + hp_peb * 12.0);
	vec3 c_rock = mix(rock_color * 0.88, rock_color * 1.14, strata) * clamp(1.0 + hp_peb * 2.6, 0.76, 1.24);

	vec3 col = mix(c_sand, c_straw, w_straw * 0.85);
	col = mix(col, c_gravel, w_gravel * 0.88);
	col = mix(col, c_rut, w_rut * 0.72);
	col = mix(col, c_rock, w_rock * 0.92);

	// Warm desert horizon aerial blend matching maglock_sky.gdshader.
	float haze_t = smoothstep(88.0, 192.0, dist);
	col = mix(col, haze_color, haze_t * 0.45);

	// Distance-faded close-range normal map (crisp pebbles at your feet, smooth hills afar).
	float nor_fade = 1.0 - smoothstep(10.0, 26.0, dist_cam);
	vec3 n_sample = texture(pebble_nor, p * 0.30).rgb;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), n_sample, nor_fade);
	NORMAL_MAP_DEPTH = clamp(0.72 * nor_fade * (0.35 + 0.65 * max(max(w_gravel, w_rut), w_rock)), 0.0, 0.75);

	ALBEDO = col;
	ROUGHNESS = mix(0.96, 0.88, clamp(w_rut * 0.8 + w_gravel * 0.25, 0.0, 1.0));
	METALLIC = 0.0;
	SPECULAR = 0.06;
}
