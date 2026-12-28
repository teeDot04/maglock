extends Node3D

const PlayerControllerScript: GDScript = preload("res://scripts/player_controller.gd")
const TouchControlsScript: GDScript = preload("res://scripts/touch_controls.gd")
const UpdateCheckerScript: GDScript = preload("res://scripts/update_checker.gd")
const RangeTargetScript: GDScript = preload("res://scripts/range_target.gd")

const TRACER_POOL_SIZE: int = 6
const TRACER_LIFETIME: float = 0.065
const PUFF_POOL_SIZE: int = 6
const PUFF_LIFETIME: float = 0.14
const BEACON_INTERVAL: float = 0.9
const PAD_CENTER_Y: float = 0.010
const PAD_THICKNESS: float = 0.020
const STRIPE_CENTER_Y: float = 0.032
const STRIPE_THICKNESS: float = 0.010
const TEX_TILE_M: float = 3.5
const TEX_TILE_DIRT_M: float = 9.0

# Terrain bounds covering Zone A (west camp), Zone B (200 m east corridor), and exterior backdrop past z = -220.
const TERRAIN_MIN_X: float = -110.0
const TERRAIN_MAX_X: float = 110.0
const TERRAIN_MIN_Z: float = -245.0
const TERRAIN_MAX_Z: float = 75.0

var _mat_plain: StandardMaterial3D
var _mat_terrain: Material
var _mat_apron: StandardMaterial3D
var _mat_berm: StandardMaterial3D
var _mat_tan: StandardMaterial3D
var _mat_tent: StandardMaterial3D
var _mat_steel: StandardMaterial3D
var _mat_roof: StandardMaterial3D
var _mat_rubber: StandardMaterial3D
var _mat_olive: StandardMaterial3D
var _mat_glass: StandardMaterial3D
var _mat_solar: StandardMaterial3D
var _mat_white: StandardMaterial3D
var _mat_yellow: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_cork: StandardMaterial3D
var _mat_sign_bg: StandardMaterial3D
var _mat_rust: StandardMaterial3D
var _mat_hill_far: StandardMaterial3D
var _mat_foliage: StandardMaterial3D
var _mat_pine: StandardMaterial3D
var _mat_rock_light: StandardMaterial3D
var _mat_rock_dark: StandardMaterial3D
var _mat_grass: StandardMaterial3D
var _mat_steel_galv: StandardMaterial3D
var _mat_wire_strand: StandardMaterial3D
var _mat_sandbag: StandardMaterial3D
var _mat_beacon: StandardMaterial3D
var _mat_tracer: StandardMaterial3D
var _mat_puff_world: StandardMaterial3D
var _mat_puff_target: StandardMaterial3D

var _unit_box: BoxMesh
var _box_verts: PackedVector3Array = PackedVector3Array()
var _box_norms: PackedVector3Array = PackedVector3Array()
var _box_indices: PackedInt32Array = PackedInt32Array()
var _cyl_drum: CylinderMesh
var _cyl_wheel: CylinderMesh
var _cyl_tank: CylinderMesh
var _rock_mesh: ArrayMesh
var _grass_mesh: ArrayMesh
var _rock_light_xfs: Array[Transform3D] = []
var _rock_dark_xfs: Array[Transform3D] = []
var _grass_xfs: Array[Transform3D] = []
var _static_world: StaticBody3D
var _batch_map: Dictionary = {}
var _batch_sts: Array[SurfaceTool] = []
var _batch_mats: Array[StandardMaterial3D] = []
var _batch_shadows: Array[bool] = []

var _moving_targets: Array[Node3D] = []
var _moving_min_x: float = 4.2
var _moving_max_x: float = 19.8
var _moving_speeds: Array[float] = []
var _moving_phases: Array[float] = []

var _env: Environment
var _sun: DirectionalLight3D
var _beacon_mesh: MeshInstance3D
var _beacon_timer: float = 0.0
var _player: CharacterBody3D
var _touch_ui: Control
var _hud_stats: Label
var _btn_weapon: Button
var _dbg_row: HBoxContainer
var _btn_dbg: Button
var _btn_shd: Button
var _btn_res: Button
var _btn_sky: Button
var _btn_aa: Button
var _shd_mode: int = 0
var _res_mode: int = 1
var _sky_on: bool = true
var _aa_on: bool = false
var _update_btn: Button
var _update_url: String = ""
var _update_checker: Node
var _hud_timer: float = 0.0
var _stance_label: String = "IDLE"
var _kills: int = 0
var _last_mag: int = 30
var _last_reserve: int = 999
var _last_reloading: bool = false
var _last_ads: bool = false

var _tracer_nodes: Array[MeshInstance3D] = []
var _tracer_timers: Array[float] = []
var _tracer_cursor: int = 0
var _puff_nodes: Array[MeshInstance3D] = []
var _puff_timers: Array[float] = []
var _puff_cursor: int = 0
var _warmup_frames: int = 2
var _fx_active: bool = false


func _ready() -> void:
	RenderingServer.directional_shadow_atlas_set_size(1024, true)
	_init_materials()
	_build_lighting_and_sky()
	_build_savanna_hills()
	_build_greybox_geometry()
	_build_range_targets()
	_build_fx_pools()
	_spawn_player_and_controls()
	_build_hud()
	_setup_update_checker()


func _process(delta: float) -> void:
	if _warmup_frames > 0:
		_warmup_frames -= 1
		if _warmup_frames == 0:
			_tracer_nodes[0].visible = false
			_puff_nodes[0].visible = false
			_puff_nodes[1].visible = false
	elif _fx_active:
		_update_fx_pools(delta)
	_update_moving_targets(delta)
	if _beacon_mesh != null:
		_beacon_timer += delta
		if _beacon_timer >= BEACON_INTERVAL:
			_beacon_timer -= BEACON_INTERVAL
			_beacon_mesh.visible = not _beacon_mesh.visible
	_hud_timer += delta
	if _hud_timer >= 0.25:
		_hud_timer = 0.0
		_refresh_stats_label()


func _update_moving_targets(delta: float) -> void:
	var span: float = _moving_max_x - _moving_min_x
	if span <= 0.1:
		return
	var mid_x: float = (_moving_min_x + _moving_max_x) * 0.5
	var half_span: float = span * 0.5
	for i: int in range(_moving_targets.size()):
		var target: Node3D = _moving_targets[i]
		if target == null:
			continue
		var phase: float = _moving_phases[i] + delta * _moving_speeds[i]
		_moving_phases[i] = phase
		# Smooth ping-pong traversal using triangle wave so speed stays linear along the rail.
		var t: float = pingpong(phase, 2.0) - 1.0
		target.position.x = mid_x + t * half_span


func _init_materials() -> void:
	_mat_plain = _make_mat(Color(0.70, 0.59, 0.44), 0.96)
	_mat_apron = _make_mat(Color(0.62, 0.60, 0.55), 0.95)
	_mat_berm = _make_mat(Color(0.68, 0.58, 0.44), 0.96)
	_mat_tan = _make_mat(Color(0.761, 0.671, 0.518), 0.88)
	_mat_tent = _make_mat(Color(0.46, 0.49, 0.36), 0.92)
	_mat_steel = _make_mat(Color(0.24, 0.26, 0.28), 0.62)
	_mat_steel.metallic = 0.35
	_mat_roof = _make_mat(Color(0.46, 0.48, 0.45), 0.72)
	_mat_rubber = _make_mat(Color(0.11, 0.115, 0.12), 0.92)
	_mat_olive = _make_mat(Color(0.310, 0.341, 0.231), 0.86)
	_mat_glass = _make_mat(Color(0.102, 0.141, 0.180), 0.25)
	_mat_solar = _make_mat(Color(0.110, 0.180, 0.298), 0.30)
	_mat_solar.metallic = 0.55
	_mat_white = _make_mat(Color(0.90, 0.89, 0.85), 0.90)
	_mat_yellow = _make_mat(Color(0.88, 0.72, 0.20), 0.82)
	_mat_wood = _make_mat(Color(0.46, 0.35, 0.23), 0.90)
	_mat_cork = _make_mat(Color(0.62, 0.45, 0.28), 0.95)
	_mat_sign_bg = _make_mat(Color(0.16, 0.17, 0.16), 0.85)
	_mat_rust = _make_mat(Color(0.659, 0.251, 0.180), 0.82)
	_mat_hill_far = _make_mat(Color(0.64, 0.61, 0.52), 1.0)
	_mat_hill_far.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_foliage = _make_mat(Color(0.32, 0.36, 0.22), 0.95)
	_mat_pine = _make_mat(Color(0.20, 0.27, 0.17), 0.96)
	_mat_rock_light = _make_mat(Color(0.56, 0.50, 0.42), 0.94)
	_mat_rock_dark = _make_mat(Color(0.39, 0.34, 0.28), 0.96)
	_mat_grass = _make_mat(Color(0.58, 0.52, 0.32), 0.98)
	_mat_grass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_steel_galv = _make_mat(Color(0.584, 0.576, 0.553), 0.72)
	_mat_steel_galv.metallic = 0.35
	_mat_wire_strand = _make_mat(Color(0.353, 0.345, 0.329), 0.85)
	_mat_sandbag = _make_mat(Color(0.68, 0.59, 0.45), 0.96)
	var sb_diff: String = "res://assets/textures/sandbag_diff.jpg"
	var sb_nor: String = "res://assets/textures/sandbag_nor.jpg"
	if ResourceLoader.exists(sb_diff):
		var sb_dtex: Texture2D = load(sb_diff) as Texture2D
		if sb_dtex != null:
			_mat_sandbag.albedo_texture = sb_dtex
	if ResourceLoader.exists(sb_nor):
		var sb_ntex: Texture2D = load(sb_nor) as Texture2D
		if sb_ntex != null:
			_mat_sandbag.normal_enabled = true
			_mat_sandbag.normal_texture = sb_ntex
			_mat_sandbag.normal_scale = 0.9
	_mat_sandbag.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mat_sandbag.uv1_scale = Vector3(2.2, 2.2, 2.2)
	_mat_beacon = _make_mat(Color(1.0, 0.18, 0.12), 1.0, true)
	_mat_tracer = _make_mat(Color(1.0, 0.90, 0.58), 1.0, true)
	_mat_puff_world = _make_mat(Color(0.84, 0.80, 0.72), 1.0, true)
	_mat_puff_target = _make_mat(Color(1.0, 0.74, 0.24), 1.0, true)

	_mat_terrain = _mat_plain
	if ResourceLoader.exists("res://shaders/maglock_terrain.gdshader"):
		var t_shader: Shader = load("res://shaders/maglock_terrain.gdshader") as Shader
		if t_shader != null:
			var t_mat: ShaderMaterial = ShaderMaterial.new()
			t_mat.shader = t_shader
			t_mat.set_shader_parameter("splat_map", _build_terrain_splat_texture())
			if ResourceLoader.exists("res://assets/textures/murram_dirt_diff.jpg"):
				var p_tex: Texture2D = load("res://assets/textures/murram_dirt_diff.jpg") as Texture2D
				if p_tex != null:
					t_mat.set_shader_parameter("pebble_tex", p_tex)
			if ResourceLoader.exists("res://assets/textures/camp_wall_diff.jpg"):
				var s_tex: Texture2D = load("res://assets/textures/camp_wall_diff.jpg") as Texture2D
				if s_tex != null:
					t_mat.set_shader_parameter("sand_tex", s_tex)
			if ResourceLoader.exists("res://assets/textures/murram_dirt_nor.jpg"):
				var n_tex: Texture2D = load("res://assets/textures/murram_dirt_nor.jpg") as Texture2D
				if n_tex != null:
					t_mat.set_shader_parameter("pebble_nor", n_tex)
			_mat_terrain = t_mat

	_apply_pbr(_mat_apron, "res://assets/textures/concrete_worn", false, true, Color(0.88, 0.87, 0.83))
	_apply_pbr(_mat_tan, "res://assets/textures/camp_wall", false, true, Color(0.98, 0.93, 0.85))
	_apply_pbr(_mat_tent, "res://assets/textures/tent_fabric", false, true, Color(0.84, 0.86, 0.72))
	_apply_pbr(_mat_roof, "res://assets/textures/metal_roof", true, true, Color(0.46, 0.48, 0.45))

	_unit_box = BoxMesh.new()
	_unit_box.size = Vector3.ONE
	var box_arr: Array = _unit_box.get_mesh_arrays()
	_box_verts = box_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	_box_norms = box_arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
	_box_indices = box_arr[Mesh.ARRAY_INDEX] as PackedInt32Array
	_cyl_drum = CylinderMesh.new()
	_cyl_drum.top_radius = 0.30
	_cyl_drum.bottom_radius = 0.30
	_cyl_drum.height = 0.94
	_cyl_drum.radial_segments = 10
	_cyl_wheel = CylinderMesh.new()
	_cyl_wheel.top_radius = 0.48
	_cyl_wheel.bottom_radius = 0.48
	_cyl_wheel.height = 0.34
	_cyl_wheel.radial_segments = 10
	_cyl_tank = CylinderMesh.new()
	_cyl_tank.top_radius = 0.96
	_cyl_tank.bottom_radius = 0.96
	_cyl_tank.height = 4.5
	_cyl_tank.radial_segments = 12
	_rock_mesh = _build_rock_mesh()
	_grass_mesh = _build_grass_mesh()


func _make_mat(col: Color, rough: float, unshaded: bool = false) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		mat.roughness = rough
		mat.metallic = 0.0
	return mat


func _apply_pbr(mat: StandardMaterial3D, prefix: String, use_metal_channel: bool = false, use_normal: bool = true, tint: Color = Color.WHITE) -> void:
	var diff_path: String = prefix + "_diff.jpg"
	var arm_path: String = prefix + "_arm.jpg"
	var nor_path: String = prefix + "_nor.jpg"
	if not ResourceLoader.exists(diff_path):
		return
	var diff_tex: Texture2D = load(diff_path) as Texture2D
	if diff_tex == null:
		return
	mat.albedo_texture = diff_tex
	mat.albedo_color = tint
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if ResourceLoader.exists(arm_path):
		var arm_tex: Texture2D = load(arm_path) as Texture2D
		if arm_tex != null:
			mat.ao_enabled = true
			mat.ao_texture = arm_tex
			mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			mat.roughness = 1.0
			mat.roughness_texture = arm_tex
			mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			if use_metal_channel:
				mat.metallic = 1.0
				mat.metallic_texture = arm_tex
				mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
			else:
				mat.metallic = 0.0
	if use_normal and ResourceLoader.exists(nor_path):
		var nor_tex: Texture2D = load(nor_path) as Texture2D
		if nor_tex != null:
			mat.normal_enabled = true
			mat.normal_scale = 0.55
			mat.normal_texture = nor_tex


func _build_lighting_and_sky() -> void:
	var sky: Sky = Sky.new()
	var sky_shader: Shader = load("res://shaders/maglock_sky.gdshader") as Shader if ResourceLoader.exists("res://shaders/maglock_sky.gdshader") else null
	if sky_shader != null:
		var sm: ShaderMaterial = ShaderMaterial.new()
		sm.shader = sky_shader
		sky.sky_material = sm
	else:
		var fallback: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		fallback.sky_top_color = Color(0.176, 0.357, 0.541)
		fallback.sky_horizon_color = Color(0.875, 0.773, 0.616)
		fallback.ground_bottom_color = Color(0.420, 0.325, 0.231)
		sky.sky_material = fallback

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.background_color = Color(0.58, 0.60, 0.54)
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.78
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.0
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.fog_density = 0.0028
	_env.fog_aerial_perspective = 1.0
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.90, 0.74)
	_sun.light_energy = 2.4
	_sun.light_angular_distance = 0.8
	_sun.rotation_degrees = Vector3(-28.0, -48.0, 0.0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 50.0
	add_child(_sun)


func _smoothstep01(t: float) -> float:
	var c: float = clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


func _build_terrain_splat_texture() -> ImageTexture:
	# 128x128 RGBA8 splat (64 KB, zero .import sidecars):
	# R = dry grass, G = camp/apron gravel, B = curving dirt road & corridor lane, A = hill rock scree.
	const RES: int = 128
	var img: Image = Image.create(RES, RES, false, Image.FORMAT_RGBA8)
	for py: int in range(RES):
		var wz: float = lerpf(TERRAIN_MIN_Z, TERRAIN_MAX_Z, (float(py) + 0.5) / float(RES))
		for px: int in range(RES):
			var wx: float = lerpf(TERRAIN_MIN_X, TERRAIN_MAX_X, (float(px) + 0.5) / float(RES))
			var in_camp: bool = (wx >= -34.5 and wx <= 0.0 and wz >= -28.5 and wz <= 22.5)
			var in_range: bool = (wx >= 0.0 and wx <= 24.5 and wz >= -196.0 and wz <= 20.0)
			var n1: float = 0.5 + 0.5 * sin(wx * 0.065 + 0.4) * cos(wz * 0.058 - 0.3)
			var macro: float = clampf(n1, 0.0, 1.0)

			var r_grass: float = 0.0
			if not in_camp and not in_range:
				r_grass = clampf(0.42 + macro * 0.48, 0.0, 0.92)
			elif in_camp:
				r_grass = 0.08 * macro

			# Lighter gravel in camp yard & helipad apron.
			var g_gravel: float = 0.52 if in_camp else (0.35 if in_range else 0.08)

			# Curving dirt road connecting Operations doorway -> Humvee -> tanker/helipad -> shooting canopy.
			var road_d: float = 99.0
			road_d = minf(road_d, _dist_to_seg_2d(Vector2(wx, wz), Vector2(-21.0, 12.0), Vector2(-15.0, 10.5)))
			road_d = minf(road_d, _dist_to_seg_2d(Vector2(wx, wz), Vector2(-15.0, 10.5), Vector2(-12.5, 4.0)))
			road_d = minf(road_d, _dist_to_seg_2d(Vector2(wx, wz), Vector2(-12.5, 4.0), Vector2(-18.5, -5.0)))
			road_d = minf(road_d, _dist_to_seg_2d(Vector2(wx, wz), Vector2(-15.0, 10.5), Vector2(-3.5, 16.0)))
			road_d = minf(road_d, _dist_to_seg_2d(Vector2(wx, wz), Vector2(-3.5, 16.0), Vector2(12.0, 18.0)))
			road_d = minf(road_d, _dist_to_seg_2d(Vector2(wx, wz), Vector2(-28.5, 22.0), Vector2(-22.0, 15.0)))
			var b_road: float = (1.0 - _smoothstep01((road_d - 1.8) / 2.2)) * 0.85
			if in_range and wz <= 10.0 and wz >= -188.0:
				var lane_c: float = 1.0 - _smoothstep01((absf(wx - 12.0) - 6.8) / 3.0)
				b_road = maxf(b_road, lane_c * 0.48)

			var a_rock: float = clampf((_sample_hill_y(wx, wz) / 14.0) * 0.72, 0.0, 1.0)
			img.set_pixel(px, py, Color(r_grass, g_gravel, b_road, a_rock))
	return ImageTexture.create_from_image(img)


func _dist_to_seg_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq < 0.0001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _sample_hill_y(x: float, z: float) -> float:
	# Keep flat playable ground inside Zone A camp + Zone B 200 m corridor + immediate fence buffer.
	var dx_flat: float = maxf(maxf(-36.5 - x, x - 27.5), 0.0)
	var dz_flat: float = maxf(maxf(-202.0 - z, z - 27.0), 0.0)
	var pad_d: float = maxf(dx_flat, dz_flat)
	if pad_d <= 0.0:
		return 0.0
	var ramp: float = _smoothstep01(pad_d / 28.0)
	var rolling: float = 3.2 + 2.4 * sin(x * 0.045 + 0.5) * cos(z * 0.036 - 0.3) + 1.8 * sin((x + z) * 0.028)
	return maxf(0.0, rolling * ramp)


func _build_savanna_hills() -> void:
	const SEGS: int = 40
	var center: Vector3 = Vector3(-5.0, 0.0, -85.0)
	var st_far: SurfaceTool = SurfaceTool.new()
	st_far.begin(Mesh.PRIMITIVE_TRIANGLES)
	var f_base: Array[Vector3] = []
	var f_peak: Array[Vector3] = []
	var f_norms: Array[Vector3] = []
	for i: int in range(SEGS):
		var a: float = TAU * float(i) / float(SEGS)
		var rf: float = 200.0 + 18.0 * sin(a * 3.0 + 0.9) + 9.0 * cos(a * 5.0 - 0.4)
		var hf: float = 16.0 + 9.0 * sin(a * 4.0 - 0.5) + 4.0 * cos(a * 7.0 + 0.8)
		f_base.append(center + Vector3(cos(a) * (rf - 26.0), -2.5, sin(a) * (rf - 26.0)))
		f_peak.append(center + Vector3(cos(a) * rf, clampf(hf, 8.0, 28.0), sin(a) * rf))
	for i: int in range(SEGS):
		var prev_i: int = (i - 1 + SEGS) % SEGS
		var next_i: int = (i + 1) % SEGS
		var tang: Vector3 = (f_peak[next_i] - f_peak[prev_i]).normalized()
		var slope_up: Vector3 = (f_peak[i] - f_base[i]).normalized()
		var sn: Vector3 = tang.cross(slope_up).normalized()
		if sn.dot(center - f_base[i]) < 0.0:
			sn = -sn
		f_norms.append((sn + Vector3(0.0, 0.85, 0.0)).normalized())
	for i: int in range(SEGS):
		var j: int = (i + 1) % SEGS
		st_far.set_normal(f_norms[i])
		st_far.add_vertex(f_base[i])
		st_far.set_normal(f_norms[i])
		st_far.add_vertex(f_peak[i])
		st_far.set_normal(f_norms[j])
		st_far.add_vertex(f_peak[j])
		st_far.set_normal(f_norms[i])
		st_far.add_vertex(f_base[i])
		st_far.set_normal(f_norms[j])
		st_far.add_vertex(f_peak[j])
		st_far.set_normal(f_norms[j])
		st_far.add_vertex(f_base[j])
	var far_hills: MeshInstance3D = MeshInstance3D.new()
	far_hills.mesh = st_far.commit()
	far_hills.material_override = _mat_hill_far
	far_hills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far_hills)


func _build_greybox_geometry() -> void:
	_static_world = StaticBody3D.new()
	_static_world.collision_layer = 1
	_static_world.collision_mask = 0
	add_child(_static_world)

	_build_unified_terrain()
	_build_perimeter_fences()
	_build_zone_a_camp()
	_build_zone_b_range()
	_build_exterior_pines()
	_build_rocks_and_grass()
	_flush_static_batches()


func _build_unified_terrain() -> void:
	var xs: Array[float] = [-110.0, -76.0, -52.0, -36.5, -24.0, -12.0, 0.0, 12.0, 24.5, 42.0, 72.0, 110.0]
	var zs: Array[float] = [-245.0, -212.0, -196.0, -150.0, -100.0, -50.0, -28.0, -14.0, 0.0, 12.0, 24.0, 44.0, 75.0]
	var nx: int = xs.size()
	var nz: int = zs.size()
	var pts: Array[Vector3] = []
	var norms: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for iz: int in range(nz):
		var pz: float = zs[iz]
		for ix: int in range(nx):
			var px: float = xs[ix]
			var py: float = _sample_hill_y(px, pz)
			pts.append(Vector3(px, py, pz))
			var hx: float = _sample_hill_y(px + 2.5, pz) - _sample_hill_y(px - 2.5, pz)
			var hz: float = _sample_hill_y(px, pz + 2.5) - _sample_hill_y(px, pz - 2.5)
			norms.append(Vector3(-hx, 5.0, -hz).normalized())
			uvs.append(Vector2(px / TEX_TILE_DIRT_M, pz / TEX_TILE_DIRT_M))
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz: int in range(nz - 1):
		var row0: int = iz * nx
		var row1: int = (iz + 1) * nx
		for ix: int in range(nx - 1):
			var i00: int = row0 + ix
			var i10: int = row0 + ix + 1
			var i01: int = row1 + ix
			var i11: int = row1 + ix + 1
			for idx: int in [i00, i10, i11, i00, i11, i01]:
				st.set_normal(norms[idx])
				st.set_uv(uvs[idx])
				st.add_vertex(pts[idx])
	var ground_mi: MeshInstance3D = MeshInstance3D.new()
	ground_mi.mesh = st.commit()
	ground_mi.material_override = _mat_terrain
	ground_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground_mi)
	var mid_x: float = (TERRAIN_MIN_X + TERRAIN_MAX_X) * 0.5
	var mid_z: float = (TERRAIN_MIN_Z + TERRAIN_MAX_Z) * 0.5
	_add_collider_only(Vector3(mid_x, -0.5, mid_z), Vector3(TERRAIN_MAX_X - TERRAIN_MIN_X, 1.0, TERRAIN_MAX_Z - TERRAIN_MIN_Z), Vector3.ZERO)


func _build_perimeter_fences() -> void:
	const POST_H: float = 2.15
	const OUT_LEN: float = 0.45
	const OUT_TILT: float = 0.58

	# Zone A Camp perimeter: West (x=-34), North (z=-28), South (z=22 with SW gate x=-30.5..-26.5).
	_add_fence_run(Vector3(-34.0, 0.0, -28.0), Vector3(-34.0, 0.0, 22.0), POST_H, OUT_LEN, OUT_TILT, Vector3.LEFT)
	_add_fence_run(Vector3(-34.0, 0.0, -28.0), Vector3(-0.6, 0.0, -28.0), POST_H, OUT_LEN, OUT_TILT, Vector3.FORWARD)
	_add_fence_run(Vector3(-34.0, 0.0, 22.0), Vector3(-30.5, 0.0, 22.0), POST_H, OUT_LEN, OUT_TILT, Vector3.BACK)
	_add_fence_run(Vector3(-26.5, 0.0, 22.0), Vector3(-0.6, 0.0, 22.0), POST_H, OUT_LEN, OUT_TILT, Vector3.BACK)
	# SW Gate visual posts + drop bar.
	_add_box(Vector3(-30.5, POST_H * 0.5, 22.0), Vector3(0.24, POST_H + 0.1, 0.24), _mat_apron, false, true)
	_add_box(Vector3(-26.5, POST_H * 0.5, 22.0), Vector3(0.24, POST_H + 0.1, 0.24), _mat_apron, false, true)
	for s: int in range(6):
		var seg_w: float = 4.0 / 6.0
		_add_box(Vector3(-30.5 + seg_w * (float(s) + 0.5), 1.05, 22.0), Vector3(seg_w, 0.09, 0.09), _mat_rust if (s % 2 == 0) else _mat_white, false, false)

	# Divider fence along x = -0.6 separating vehicles/helipad from firing line (z = 12..22 left open for player).
	_add_fence_run(Vector3(-0.6, 0.0, -28.0), Vector3(-0.6, 0.0, 12.0), POST_H, OUT_LEN, OUT_TILT, Vector3.RIGHT)

	# Zone B corridor outer perimeter fences extending to far 200 m backstop.
	_add_fence_run(Vector3(-0.6, 0.0, -196.0), Vector3(-0.6, 0.0, -28.0), POST_H, OUT_LEN, OUT_TILT, Vector3.LEFT)
	_add_fence_run(Vector3(24.8, 0.0, -196.0), Vector3(24.8, 0.0, 18.0), POST_H, OUT_LEN, OUT_TILT, Vector3.RIGHT)
	_add_fence_run(Vector3(-0.6, 0.0, -196.0), Vector3(24.8, 0.0, -196.0), POST_H, OUT_LEN, OUT_TILT, Vector3.FORWARD)

	# Concrete corner posts for crisp architectural framing.
	for corner: Vector3 in [
		Vector3(-34.0, 1.15, -28.0), Vector3(-34.0, 1.15, 22.0),
		Vector3(-0.6, 1.15, -28.0), Vector3(-0.6, 1.15, 12.0),
		Vector3(-0.6, 1.15, 22.0), Vector3(-0.6, 1.15, -196.0),
		Vector3(24.8, 1.15, -196.0), Vector3(24.8, 1.15, 18.0),
	]:
		_add_box(corner, Vector3(0.32, 2.30, 0.32), _mat_apron, false, false)


func _add_fence_run(start_p: Vector3, end_p: Vector3, post_h: float, out_len: float, out_tilt: float, out_dir: Vector3) -> void:
	var run_vec: Vector3 = end_p - start_p
	var total_len: float = run_vec.length()
	if total_len < 0.2:
		return
	var dir: Vector3 = run_vec / total_len
	var mid: Vector3 = (start_p + end_p) * 0.5
	var along_x: bool = absf(dir.x) > absf(dir.z)
	var col_size: Vector3 = Vector3(total_len, post_h, 0.14) if along_x else Vector3(0.14, post_h, total_len)
	_add_collider_only(Vector3(mid.x, post_h * 0.5, mid.z), col_size, Vector3.ZERO)
	var curb_sz: Vector3 = Vector3(total_len, 0.18, 0.20) if along_x else Vector3(0.20, 0.18, total_len)
	_add_box(Vector3(mid.x, 0.09, mid.z), curb_sz, _mat_apron, false, false)
	for ry: float in [0.18, 1.08, 2.08]:
		var rail_sz: Vector3 = Vector3(total_len, 0.045, 0.045) if along_x else Vector3(0.045, 0.045, total_len)
		_add_box(Vector3(mid.x, ry, mid.z), rail_sz, _mat_steel_galv, false, false)
	for wy: float in [0.60, 1.58]:
		var wire_sz: Vector3 = Vector3(total_len, 0.018, 0.018) if along_x else Vector3(0.018, 0.018, total_len)
		_add_box(Vector3(mid.x, wy, mid.z), wire_sz, _mat_wire_strand, false, false)
	for i: int in range(2):
		var t: float = 0.55 if i == 0 else 0.95
		var barb_pos: Vector3 = Vector3(mid.x, post_h + sin(out_tilt) * out_len * t, mid.z) + out_dir * (cos(out_tilt) * out_len * t)
		var barb_sz: Vector3 = Vector3(total_len, 0.016, 0.016) if along_x else Vector3(0.016, 0.016, total_len)
		_add_box(barb_pos, barb_sz, _mat_wire_strand, false, false)
	var step_dist: float = 8.0 if total_len > 60.0 else 4.5
	var steps: int = maxi(1, int(ceilf(total_len / step_dist)))
	for i: int in range(steps + 1):
		var p: Vector3 = start_p.lerp(end_p, float(i) / float(steps))
		_add_box(Vector3(p.x, post_h * 0.5, p.z), Vector3(0.065, post_h, 0.065), _mat_steel_galv, false, false)
		var arm_center: Vector3 = Vector3(p.x, post_h + sin(out_tilt) * out_len * 0.5, p.z) + out_dir * (cos(out_tilt) * out_len * 0.5)
		var arm_sz: Vector3 = Vector3(0.045, 0.045, out_len) if along_x else Vector3(out_len, 0.045, 0.045)
		_add_box_rot(arm_center, arm_sz, _mat_steel_galv, Vector3(-out_tilt * out_dir.z, 0.0, out_tilt * out_dir.x), false, false)


func _add_sandbag_wing(center: Vector3, width: float, height: float, depth: float, yaw_rad: float = 0.0) -> void:
	const ROWS: int = 3
	var row_h: float = height / float(ROWS)
	var basis: Basis = Basis(Vector3.UP, yaw_rad)
	for r: int in range(ROWS):
		var y: float = row_h * (float(r) + 0.5)
		var cols: int = maxi(2, int(roundf(width / 0.58)))
		var bag_w: float = width / float(cols)
		var stagger: float = 0.12 if (r % 2 == 1) else 0.0
		for c: int in range(cols):
			var lx: float = -width * 0.5 + bag_w * (float(c) + 0.5) + stagger * 0.35
			var lz: float = 0.03 if ((c + r) % 2 == 0) else -0.03
			var bp: Vector3 = center + basis * Vector3(lx, y, lz)
			_add_box_rot(bp, Vector3(bag_w * 0.94, row_h * 0.92, depth * (1.0 - float(r) * 0.06)), _mat_sandbag, Vector3(0.0, yaw_rad, 0.0), r == 0, false)
	_add_collider_only(Vector3(center.x, height * 0.5, center.z), Vector3(width, height, depth), Vector3(0.0, yaw_rad, 0.0))


func _build_zone_a_camp() -> void:
	_build_operations_house(Vector3(-26.0, 0.0, 12.0))

	# Field Tent (jungle_tent.glb) at (-23.0, 0.0, 0.0) facing East/SE toward yard road.
	_place_glb("res://assets/models/jungle_tent.glb", Vector3(-23.0, 0.0, 0.0), 70.0, 3.2, true, true)

	# Helipad 18m x 18m weathered concrete pad at (-14.0, 0.02, -14.0).
	_build_helipad(Vector3(-14.0, 0.0, -14.0))

	# Future .glb swap slots: low-poly placeholders strictly under tri budget (no heavy GLBs loaded).
	_build_chinook_placeholder(Vector3(-14.0, 0.02, -14.0))
	_build_humvee_placeholder(Vector3(-16.0, 0.0, 7.0), -42.0)
	_build_tanker_placeholder(Vector3(-24.0, 0.0, -8.5), 135.0)

	# Watchtower strictly inside NE corner of camp yard fence, facing West/SW.
	_place_glb("res://assets/models/watch_tower_remastered_wide.glb", Vector3(-4.5, 0.0, -23.5), -135.0, 6.2, true, true)

	# Camp crate clusters tucked cleanly along fence corners & helipad edge.
	_add_crate_cluster(Vector3(-31.2, 0.0, 19.6))
	_add_crate_cluster(Vector3(-31.0, 0.0, -25.2))
	_add_crate_cluster(Vector3(-6.2, 0.0, -6.2))


func _build_operations_house(origin: Vector3) -> void:
	# Concrete bunker/house ~9m x 7m x 3.8m high, doorway facing East (+X).
	const W: float = 9.0
	const D: float = 7.0
	const H: float = 3.8
	_add_box(origin + Vector3(0.0, H * 0.5, 0.0), Vector3(W, H, D), _mat_apron, true, true)
	# Flat roof parapet lip.
	_add_box(origin + Vector3(0.0, H + 0.14, D * 0.5 - 0.15), Vector3(W + 0.16, 0.28, 0.30), _mat_apron, false, false)
	_add_box(origin + Vector3(0.0, H + 0.14, -D * 0.5 + 0.15), Vector3(W + 0.16, 0.28, 0.30), _mat_apron, false, false)
	_add_box(origin + Vector3(W * 0.5 - 0.15, H + 0.14, 0.0), Vector3(0.30, 0.28, D + 0.16), _mat_apron, false, false)
	_add_box(origin + Vector3(-W * 0.5 + 0.15, H + 0.14, 0.0), Vector3(0.30, 0.28, D + 0.16), _mat_apron, false, false)

	# Recessed firing-slit bunker alcove on South (+Z) wall.
	_add_box(origin + Vector3(-1.8, 1.35, D * 0.5 + 0.35), Vector3(3.1, 2.7, 0.70), _mat_apron, false, true)
	_add_box(origin + Vector3(-1.8, 1.55, D * 0.5 + 0.71), Vector3(1.6, 0.36, 0.08), _mat_rubber, false, false)

	# East (+X) doorway + concrete stoop + dark doorway recess.
	var east_x: float = origin.x + W * 0.5
	_add_box(Vector3(east_x + 0.65, 0.09, origin.z), Vector3(1.3, 0.18, 2.4), _mat_apron, false, false)
	_add_box(Vector3(east_x + 0.03, 1.15, origin.z), Vector3(0.08, 2.25, 1.45), _mat_rubber, false, false)
	_add_box(Vector3(east_x + 0.06, 2.30, origin.z), Vector3(0.14, 0.12, 1.65), _mat_steel, false, false)
	_add_box(Vector3(east_x + 0.06, 1.15, origin.z - 0.76), Vector3(0.14, 2.28, 0.12), _mat_steel, false, false)
	_add_box(Vector3(east_x + 0.06, 1.15, origin.z + 0.76), Vector3(0.14, 2.28, 0.12), _mat_steel, false, false)

	# Cork / bulletin board right of doorway (towards -Z when facing doorway from East).
	_add_box(Vector3(east_x + 0.05, 1.55, origin.z - 1.95), Vector3(0.08, 1.10, 1.55), _mat_wood, false, false)
	_add_box(Vector3(east_x + 0.09, 1.55, origin.z - 1.95), Vector3(0.04, 0.96, 1.40), _mat_cork, false, false)
	for px_off: float in [-0.35, 0.10, 0.42]:
		_add_box(Vector3(east_x + 0.12, 1.62 if px_off != 0.10 else 1.40, origin.z - 1.95 + px_off), Vector3(0.02, 0.28, 0.22), _mat_white, false, false)

	# Crisp overhead sign: OPERATIONS / STORY  |  EXTRACTION  |  WARFIGHT.
	_add_box(Vector3(east_x + 0.06, 3.02, origin.z), Vector3(0.08, 0.82, 3.60), _mat_sign_bg, false, false)
	var sign_title: Label3D = Label3D.new()
	sign_title.text = "OPERATIONS"
	sign_title.font_size = 64
	sign_title.pixel_size = 0.0055
	sign_title.modulate = Color(0.96, 0.95, 0.90)
	sign_title.outline_size = 4
	sign_title.outline_modulate = Color(0.06, 0.06, 0.06)
	sign_title.position = Vector3(east_x + 0.12, 3.16, origin.z)
	sign_title.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(sign_title)

	var sign_sub: Label3D = Label3D.new()
	sign_sub.text = "STORY  |  EXTRACTION  |  WARFIGHT"
	sign_sub.font_size = 32
	sign_sub.pixel_size = 0.0042
	sign_sub.modulate = Color(0.92, 0.78, 0.38)
	sign_sub.outline_size = 3
	sign_sub.outline_modulate = Color(0.06, 0.06, 0.06)
	sign_sub.position = Vector3(east_x + 0.12, 2.82, origin.z)
	sign_sub.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(sign_sub)

	# Low sandbag stacks on roof edge & flanking East doorway.
	_add_sandbag_wing(origin + Vector3(3.4, H, 2.5), 1.8, 0.45, 0.50, 0.0)
	_add_sandbag_wing(origin + Vector3(3.4, H, -2.5), 1.8, 0.45, 0.50, 0.0)
	_add_sandbag_wing(Vector3(east_x + 1.0, 0.0, origin.z + 2.1), 2.1, 0.85, 0.60, PI * 0.5)
	_add_sandbag_wing(Vector3(east_x + 1.0, 0.0, origin.z - 2.1), 2.1, 0.85, 0.60, PI * 0.5)

	# Roof antenna mast + blinking red beacon.
	var mast_base: Vector3 = origin + Vector3(-1.4, H, 0.8)
	for sx: float in [-0.45, 0.45]:
		for sz: float in [-0.45, 0.45]:
			_add_box_rot(mast_base + Vector3(sx * 0.6, 2.4, sz * 0.6), Vector3(0.07, 4.9, 0.07), _mat_steel, Vector3(sz * 0.08, 0.0, -sx * 0.08), false, false)
	_add_box(mast_base + Vector3(0.0, 4.9, 0.0), Vector3(0.06, 2.4, 0.06), _mat_steel, false, false)
	_beacon_mesh = _add_dynamic_box(mast_base + Vector3(0.0, 6.2, 0.0), Vector3(0.24, 0.24, 0.24), _mat_beacon)


func _build_helipad(center: Vector3) -> void:
	# 18m x 18m weathered concrete pad top flush at y = 0.02.
	_add_box(Vector3(center.x, PAD_CENTER_Y, center.z), Vector3(18.0, PAD_THICKNESS, 18.0), _mat_apron, false, false)

	# Painted yellow outer ring (segmented annulus, 24 quads, zero Z-fighting).
	var st_ring: SurfaceTool = SurfaceTool.new()
	st_ring.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS: int = 24
	const R_IN: float = 5.4
	const R_OUT: float = 6.1
	var y_ring: float = 0.031
	for i: int in range(SEGS):
		var a0: float = TAU * float(i) / float(SEGS)
		var a1: float = TAU * float(i + 1) / float(SEGS)
		var p0: Vector3 = Vector3(center.x + cos(a0) * R_IN, y_ring, center.z + sin(a0) * R_IN)
		var p1: Vector3 = Vector3(center.x + cos(a0) * R_OUT, y_ring, center.z + sin(a0) * R_OUT)
		var p2: Vector3 = Vector3(center.x + cos(a1) * R_OUT, y_ring, center.z + sin(a1) * R_OUT)
		var p3: Vector3 = Vector3(center.x + cos(a1) * R_IN, y_ring, center.z + sin(a1) * R_IN)
		for v: Vector3 in [p0, p1, p2, p0, p2, p3]:
			st_ring.set_normal(Vector3.UP)
			st_ring.add_vertex(v)
	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.mesh = st_ring.commit()
	ring_mi.material_override = _mat_yellow
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring_mi)

	# Crisp white H inside ring.
	_add_stripe(Vector3(center.x - 1.9, STRIPE_CENTER_Y, center.z), Vector3(0.65, STRIPE_THICKNESS, 5.4), _mat_white)
	_add_stripe(Vector3(center.x + 1.9, STRIPE_CENTER_Y, center.z), Vector3(0.65, STRIPE_THICKNESS, 5.4), _mat_white)
	_add_stripe(Vector3(center.x, STRIPE_CENTER_Y, center.z), Vector3(3.4, STRIPE_THICKNESS, 0.65), _mat_white)


func _build_chinook_placeholder(pos: Vector3) -> void:
	# Future .glb swap slot: low-poly Chinook tandem-rotor helicopter (<= 2k tris), angled NE with rear ramp toward SW/camp road.
	var root: Node3D = Node3D.new()
	root.name = "ChinookPlaceholder_SwapSlot"
	root.position = pos
	root.rotation_degrees = Vector3(0.0, -40.0, 0.0)
	add_child(root)

	# Fuselage body + tapered nose + rear tail section.
	_add_child_box(root, Vector3(0.0, 1.85, 0.0), Vector3(3.1, 2.35, 9.8), _mat_olive, true)
	_add_child_box(root, Vector3(0.0, 1.55, -5.65), Vector3(2.45, 1.75, 1.9), _mat_olive, true)
	_add_child_box(root, Vector3(0.0, 2.10, -6.58), Vector3(2.1, 0.85, 0.14), _mat_glass, false, Vector3(-0.32, 0.0, 0.0))
	# Side sponsons + 4 landing wheels.
	for sx: float in [-1.82, 1.82]:
		_add_child_box(root, Vector3(sx, 1.00, -0.4), Vector3(0.58, 0.68, 7.2), _mat_olive, false)
		for wz: float in [-3.1, 2.2]:
			var wmi: MeshInstance3D = MeshInstance3D.new()
			wmi.mesh = _cyl_wheel
			wmi.material_override = _mat_rubber
			wmi.position = Vector3(sx * 0.96, 0.48, wz)
			wmi.rotation = Vector3(0.0, 0.0, PI * 0.5)
			wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(wmi)
	# Twin rotor pylons + static rotor blade bars.
	for pz: float in [-4.4, 4.4]:
		_add_child_box(root, Vector3(0.0, 3.65, pz), Vector3(1.15, 1.35, 1.65), _mat_olive, true)
		_add_child_box(root, Vector3(0.0, 4.45, pz), Vector3(11.6, 0.08, 0.34), _mat_steel, false, Vector3(0.0, 0.35, 0.0))
		_add_child_box(root, Vector3(0.0, 4.45, pz), Vector3(0.34, 0.08, 11.6), _mat_steel, false, Vector3(0.0, 0.35, 0.0))
	# Lowered rear loading ramp angled toward SW/camp road.
	_add_child_box(root, Vector3(0.0, 0.42, 6.25), Vector3(2.45, 0.14, 3.1), _mat_olive, false, Vector3(-0.24, 0.0, 0.0))

	# Simple bounding collider for hull.
	_add_collider_only(pos + Vector3(0.0, 1.85, 0.0), Vector3(3.6, 3.4, 10.6), Vector3(0.0, deg_to_rad(-40.0), 0.0))


func _build_humvee_placeholder(pos: Vector3, yaw_deg: float) -> void:
	# Future .glb swap slot for gaz_tiger.glb (currently ~96k tris). Low-poly placeholder (<= 1.5k tris).
	var root: Node3D = Node3D.new()
	root.name = "HumveePlaceholder_SwapSlot"
	root.position = pos
	root.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	add_child(root)

	_add_child_box(root, Vector3(0.0, 0.92, 0.0), Vector3(2.20, 0.80, 4.60), _mat_olive, true)
	_add_child_box(root, Vector3(0.0, 1.66, 0.30), Vector3(2.05, 0.78, 2.40), _mat_olive, true)
	_add_child_box(root, Vector3(0.0, 1.68, -0.94), Vector3(1.82, 0.56, 0.10), _mat_glass, false, Vector3(-0.24, 0.0, 0.0))
	_add_child_box(root, Vector3(0.0, 1.68, 0.32), Vector3(2.12, 0.44, 1.75), _mat_glass, false)
	# Roof turret ring + gun barrel.
	_add_child_box(root, Vector3(0.0, 2.24, 0.25), Vector3(0.76, 0.42, 0.76), _mat_olive, false)
	_add_child_box(root, Vector3(0.0, 2.28, -0.45), Vector3(0.10, 0.10, 0.95), _mat_steel, false)
	for wx: float in [-1.12, 1.12]:
		for wz: float in [-1.52, 1.52]:
			var wmi: MeshInstance3D = MeshInstance3D.new()
			wmi.mesh = _cyl_wheel
			wmi.material_override = _mat_rubber
			wmi.position = Vector3(wx, 0.48, wz)
			wmi.rotation = Vector3(0.0, 0.0, PI * 0.5)
			wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(wmi)
	_add_collider_only(pos + Vector3(0.0, 1.15, 0.0), Vector3(2.3, 2.2, 4.7), Vector3(0.0, deg_to_rad(yaw_deg), 0.0))


func _build_tanker_placeholder(pos: Vector3, yaw_deg: float) -> void:
	# Future .glb swap slot for zil157_bort_platforma.glb (currently ~123k tris). Low-poly placeholder (<= 1.5k tris).
	var root: Node3D = Node3D.new()
	root.name = "TankerPlaceholder_SwapSlot"
	root.position = pos
	root.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	add_child(root)

	# Chassis bed + forward cab.
	_add_child_box(root, Vector3(0.0, 0.85, 0.0), Vector3(2.25, 0.42, 6.9), _mat_steel, true)
	_add_child_box(root, Vector3(0.0, 1.55, -2.55), Vector3(2.15, 1.25, 1.75), _mat_olive, true)
	_add_child_box(root, Vector3(0.0, 1.80, -3.45), Vector3(1.85, 0.58, 0.08), _mat_glass, false)
	# Cylindrical fuel tank.
	var tank_mi: MeshInstance3D = MeshInstance3D.new()
	tank_mi.mesh = _cyl_tank
	tank_mi.material_override = _mat_olive
	tank_mi.position = Vector3(0.0, 1.98, 1.05)
	tank_mi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	tank_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(tank_mi)
	for wx: float in [-1.15, 1.15]:
		for wz: float in [-2.45, 0.85, 2.25]:
			var wmi: MeshInstance3D = MeshInstance3D.new()
			wmi.mesh = _cyl_wheel
			wmi.material_override = _mat_rubber
			wmi.position = Vector3(wx, 0.48, wz)
			wmi.rotation = Vector3(0.0, 0.0, PI * 0.5)
			wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(wmi)
	_add_collider_only(pos + Vector3(0.0, 1.45, 0.0), Vector3(2.4, 2.8, 7.0), Vector3(0.0, deg_to_rad(yaw_deg), 0.0))


func _add_child_box(parent: Node3D, local_pos: Vector3, sz: Vector3, mat: StandardMaterial3D, cast_shadow: bool, local_rot: Vector3 = Vector3.ZERO) -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = local_pos
	mi.rotation = local_rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _add_crate_cluster(origin: Vector3) -> void:
	_add_box(origin + Vector3(0.0, 0.46, 0.0), Vector3(1.2, 0.92, 0.96), _mat_olive, false, true)
	_add_box(origin + Vector3(0.3, 1.18, 0.0), Vector3(0.8, 0.52, 0.78), _mat_olive, false, true)
	_add_mesh(_cyl_drum, origin + Vector3(-1.05, 0.47, 0.25), _mat_olive, Vector3.ZERO, false, true)


func _build_zone_b_range() -> void:
	# Open-ended Range Canopy (decimated military_tent_hangar.glb) centered at (12.0, 0.0, 14.5).
	# add_box_collider = false so player walks straight inside freely.
	_place_glb("res://assets/models/military_tent_hangar.glb", Vector3(12.0, 0.0, 14.5), 0.0, 4.2, true, false)
	_style_hangar_tent()

	# 3 wooden firing tables along z = 12.5 with sandbag rests and thin static collision.
	for tx: float in [8.0, 12.0, 16.0]:
		_add_box(Vector3(tx, 0.86, 12.5), Vector3(2.2, 0.10, 0.95), _mat_wood, false, true)
		for lx: float in [-0.95, 0.95]:
			_add_box(Vector3(tx + lx, 0.42, 12.5), Vector3(0.12, 0.84, 0.78), _mat_wood, false, false)
		_add_box(Vector3(tx, 0.98, 12.22), Vector3(0.55, 0.16, 0.28), _mat_sandbag, false, false)

	# 2 wooden rear benches at z = 16.5.
	for bx: float in [9.0, 15.0]:
		_add_box(Vector3(bx, 0.46, 16.5), Vector3(2.6, 0.08, 0.55), _mat_wood, false, true)
		for lx: float in [-1.05, 1.05]:
			_add_box(Vector3(bx + lx, 0.22, 16.5), Vector3(0.10, 0.44, 0.45), _mat_wood, false, false)

	# Vertical rifle rack on inner left edge (5.8, 0.0, 13.5).
	_add_box(Vector3(5.8, 0.06, 13.5), Vector3(0.45, 0.12, 1.75), _mat_wood, false, true)
	_add_box(Vector3(5.8, 1.08, 13.5), Vector3(0.18, 0.10, 1.75), _mat_wood, false, false)
	for rz: float in [-0.55, -0.20, 0.15, 0.50]:
		_add_box(Vector3(5.8, 0.62, 13.5 + rz), Vector3(0.08, 1.10, 0.06), _mat_steel, false, false)

	# Canopy props: cooler near front-right corner + 2 military crates tucked by wings.
	_place_glb("res://assets/models/military_cooler.glb", Vector3(17.5, 0.0, 12.2), 0.0, 0.6, false, false)
	_place_glb("res://assets/models/simple_military_box.glb", Vector3(6.4, 0.0, 11.4), 0.0, 0.75, false, true)
	_place_glb("res://assets/models/simple_military_box.glb", Vector3(17.6, 0.0, 15.2), 0.0, 0.75, false, true)

	# Low sandbag wings flanking outer left/right canopy openings.
	_add_sandbag_wing(Vector3(3.8, 0.0, 14.2), 2.4, 0.85, 0.62, PI * 0.5)
	_add_sandbag_wing(Vector3(20.2, 0.0, 14.2), 2.4, 0.85, 0.62, PI * 0.5)

	# 200 m sloped dirt berms running z = 12.0 to -188.0.
	_add_sloped_berm(Vector3(1.0, 0.0, -88.0), 3.0, 1.8, 200.0, true)
	_add_sloped_berm(Vector3(23.0, 0.0, -88.0), 3.0, 1.8, 200.0, true)
	# Tall sloped 200 m backstop berm capping z = -190.0 to -196.0 (~26m wide, ~5.5m high).
	_add_sloped_berm(Vector3(12.0, 0.0, -193.0), 26.0, 5.5, 6.0, false)

	# Accurate distance marker posts along left berm inside edge (x = 2.6, facing +Z South).
	var markers: Array[Array] = [
		["10m", 2.0], ["20m", -8.0], ["25m", -13.0], ["45m", -33.0],
		["50m", -38.0], ["100m", -88.0], ["150m", -138.0], ["200m", -186.0],
	]
	for m: Array in markers:
		var label_txt: String = String(m[0])
		var mz: float = float(m[1])
		_add_box(Vector3(2.6, 0.65, mz), Vector3(0.08, 1.30, 0.08), _mat_wood, false, false)
		_add_box(Vector3(2.6, 1.32, mz), Vector3(0.95, 0.42, 0.06), _mat_white, false, false)
		var lbl: Label3D = Label3D.new()
		lbl.text = label_txt
		lbl.font_size = 56
		lbl.pixel_size = 0.0052
		lbl.modulate = Color(0.10, 0.10, 0.10)
		lbl.outline_size = 0
		lbl.position = Vector3(2.6, 1.32, mz + 0.04)
		add_child(lbl)

	# Two lateral floor rails spanning x = 3.5..20.5 at 20m (z = -8.0) and 45m (z = -33.0).
	for rail_z: float in [-8.0, -33.0]:
		_add_box(Vector3(12.0, 0.08, rail_z - 0.18), Vector3(17.0, 0.10, 0.10), _mat_steel, false, false)
		_add_box(Vector3(12.0, 0.08, rail_z + 0.18), Vector3(17.0, 0.10, 0.10), _mat_steel, false, false)
		for ex: float in [3.5, 20.5]:
			_add_box(Vector3(ex, 0.22, rail_z), Vector3(0.45, 0.44, 0.72), _mat_steel, false, false)

	# Static standard_firing_target.glb props flanking 10m–25m (center sightline wide open).
	for tp: Vector3 in [
		Vector3(5.0, 0.0, 2.0), Vector3(19.0, 0.0, 2.0),
		Vector3(4.6, 0.0, -13.0), Vector3(19.4, 0.0, -13.0),
	]:
		_place_glb("res://assets/models/standard_firing_target.glb", tp, 0.0, 1.6, false, false)


func _add_sloped_berm(center: Vector3, width: float, height: float, length: float, along_z: bool) -> void:
	# Batched trapezoid prism for clean low-poly dirt berms with sloped inner/outer banks.
	var hw: float = width * 0.5
	var hl: float = length * 0.5
	var top_hw: float = hw * 0.46
	var top_hl: float = hl * (0.985 if along_z else 0.46)
	var st: SurfaceTool = _get_batch_st(_mat_berm, false)
	var b0: Vector3 = center + Vector3(-hw, 0.0, -hl)
	var b1: Vector3 = center + Vector3(hw, 0.0, -hl)
	var b2: Vector3 = center + Vector3(hw, 0.0, hl)
	var b3: Vector3 = center + Vector3(-hw, 0.0, hl)
	var t0: Vector3 = center + Vector3(-top_hw, height, -top_hl)
	var t1: Vector3 = center + Vector3(top_hw, height, -top_hl)
	var t2: Vector3 = center + Vector3(top_hw, height, top_hl)
	var t3: Vector3 = center + Vector3(-top_hw, height, top_hl)
	# Top + 4 sloped faces.
	_push_uv_quad(st, t0, t1, t2, t3)
	_push_uv_quad(st, b0, b1, t1, t0)
	_push_uv_quad(st, b1, b2, t2, t1)
	_push_uv_quad(st, b2, b3, t3, t2)
	_push_uv_quad(st, b3, b0, t0, t3)
	_add_collider_only(center + Vector3(0.0, height * 0.5, 0.0), Vector3(width * 0.82, height, length * 0.96), Vector3.ZERO)


func _push_uv_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n: Vector3 = (c - a).cross(b - a).normalized()
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.set_uv(Vector2(v.x / TEX_TILE_DIRT_M, v.z / TEX_TILE_DIRT_M))
		st.add_vertex(v)


func _build_exterior_pines() -> void:
	# Sparse low-poly pine tree silhouettes outside perimeter fence (zero shadow casting, 2 batched draw calls).
	var pine_spots: Array[Vector3] = [
		Vector3(-44.0, 0.0, 18.0), Vector3(-48.0, 0.0, -4.0), Vector3(-43.0, 0.0, -28.0),
		Vector3(-39.0, 0.0, -52.0), Vector3(-28.0, 0.0, -46.0), Vector3(-12.0, 0.0, -50.0),
		Vector3(-18.0, 0.0, -90.0), Vector3(-22.0, 0.0, -145.0), Vector3(-16.0, 0.0, -198.0),
		Vector3(34.0, 0.0, 12.0), Vector3(36.0, 0.0, -18.0), Vector3(38.0, 0.0, -56.0),
		Vector3(36.0, 0.0, -108.0), Vector3(38.0, 0.0, -158.0), Vector3(34.0, 0.0, -202.0),
		Vector3(12.0, 0.0, -214.0), Vector3(-8.0, 0.0, -218.0), Vector3(26.0, 0.0, -216.0),
	]
	for idx: int in range(pine_spots.size()):
		var p_raw: Vector3 = pine_spots[idx]
		var gy: float = _sample_hill_y(p_raw.x, p_raw.z)
		var sc: float = 0.85 + float(idx % 4) * 0.16
		var base: Vector3 = Vector3(p_raw.x, gy, p_raw.z)
		_add_box(base + Vector3(0.0, 1.8 * sc, 0.0), Vector3(0.45 * sc, 3.6 * sc, 0.45 * sc), _mat_wood, false, false)
		_add_pine_tier(base + Vector3(0.0, 3.0 * sc, 0.0), 2.5 * sc, 4.2 * sc)
		_add_pine_tier(base + Vector3(0.0, 5.5 * sc, 0.0), 1.9 * sc, 3.6 * sc)


func _add_pine_tier(base: Vector3, radius: float, height: float) -> void:
	var st: SurfaceTool = _get_batch_st(_mat_pine, false)
	var tip: Vector3 = base + Vector3(0.0, height, 0.0)
	const SEGS: int = 6
	for i: int in range(SEGS):
		var a0: float = TAU * float(i) / float(SEGS)
		var a1: float = TAU * float(i + 1) / float(SEGS)
		var p0: Vector3 = base + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1: Vector3 = base + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		var n: Vector3 = (p1 - tip).cross(p0 - tip).normalized()
		for v: Vector3 in [p0, p1, tip]:
			st.set_normal(n)
			st.add_vertex(v)


func _build_rock_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS: int = 7
	var bot_c: Vector3 = Vector3(0.0, 0.0, 0.0)
	var top_c: Vector3 = Vector3(0.08, 1.05, -0.05)
	var lower: Array[Vector3] = []
	var upper: Array[Vector3] = []
	var radii_l: Array[float] = [1.02, 0.88, 1.12, 0.94, 1.08, 0.85, 0.98]
	var radii_u: Array[float] = [0.72, 0.62, 0.78, 0.66, 0.74, 0.58, 0.68]
	var heights_u: Array[float] = [0.72, 0.64, 0.84, 0.60, 0.78, 0.68, 0.74]
	for i: int in range(SEGS):
		var a: float = TAU * float(i) / float(SEGS)
		lower.append(Vector3(cos(a) * radii_l[i], 0.0, sin(a) * radii_l[i]))
		upper.append(Vector3(cos(a + 0.22) * radii_u[i], heights_u[i], sin(a + 0.22) * radii_u[i]))
	for i: int in range(SEGS):
		var j: int = (i + 1) % SEGS
		_push_flat_tri(st, bot_c, lower[j], lower[i])
		_push_flat_tri(st, lower[i], lower[j], upper[j])
		_push_flat_tri(st, lower[i], upper[j], upper[i])
		_push_flat_tri(st, upper[i], upper[j], top_c)
	return st.commit()


func _push_flat_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n: Vector3 = (c - a).cross(b - a).normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)


func _build_grass_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k: int in range(3):
		var b: Basis = Basis(Vector3.UP, PI * float(k) / 3.0)
		for blade: Array in [[-0.14, 0.36, -0.26, 0.08], [0.0, 0.48, 0.02, 0.09], [0.14, 0.34, 0.25, 0.075]]:
			var bx: float = float(blade[0])
			var h: float = float(blade[1])
			var lean: float = float(blade[2])
			var hw: float = float(blade[3])
			st.set_normal(Vector3.UP)
			st.add_vertex(b * Vector3(bx - hw, 0.0, 0.0))
			st.set_normal(Vector3.UP)
			st.add_vertex(b * Vector3(bx + hw, 0.0, 0.0))
			st.set_normal(Vector3.UP)
			st.add_vertex(b * Vector3(bx + lean, h, lean * 0.18))
	return st.commit()


func _add_rock(pos: Vector3, scale_v: Vector3, yaw: float, dark: bool) -> void:
	var gy: float = _sample_hill_y(pos.x, pos.z)
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw).scaled(scale_v), Vector3(pos.x, gy - 0.10, pos.z))
	if dark:
		_rock_dark_xfs.append(xf)
	else:
		_rock_light_xfs.append(xf)


func _add_grass_tuft(pos: Vector3, sc: float, yaw: float) -> void:
	var seated: Vector3 = Vector3(pos.x, _sample_hill_y(pos.x, pos.z), pos.z)
	_grass_xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * 0.95, sc)), seated))


func _commit_multimesh(mesh: Mesh, mat: Material, xfs: Array[Transform3D]) -> void:
	if xfs.is_empty():
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i: int in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _build_rocks_and_grass() -> void:
	_rock_light_xfs.clear()
	_rock_dark_xfs.clear()
	_grass_xfs.clear()

	for rz: float in [-180.0, -130.0, -80.0, -30.0, 4.0]:
		_add_grass_tuft(Vector3(-35.2, 0.0, maxf(rz, -26.0)), 1.1, rz * 0.4)
		_add_grass_tuft(Vector3(26.0, 0.0, rz), 1.05, rz * 0.7)
		_add_rock(Vector3(26.4, 0.0, rz + 2.0), Vector3(0.45, 0.28, 0.42), rz, int(absf(rz)) % 20 == 0)
	for gx: float in [-32.0, -22.0, -12.0, -4.0]:
		_add_rock(Vector3(gx, 0.0, -29.2), Vector3(0.50, 0.30, 0.45), gx * 0.5, gx < -18.0)

	_commit_multimesh(_rock_mesh, _mat_rock_light, _rock_light_xfs)
	_commit_multimesh(_rock_mesh, _mat_rock_dark, _rock_dark_xfs)
	_commit_multimesh(_grass_mesh, _mat_grass, _grass_xfs)
	_rock_light_xfs.clear()
	_rock_dark_xfs.clear()
	_grass_xfs.clear()


func _build_range_targets() -> void:
	_moving_targets.clear()
	_moving_speeds.clear()
	_moving_phases.clear()

	# 2 lateral moving targets on floor rails at 20m (z = -8.0, ~3.0 m/s) and 45m (z = -33.0, ~4.2 m/s, opposite phase).
	var span: float = _moving_max_x - _moving_min_x
	var rail_specs: Array[Array] = [
		[Vector3(12.0, 0.0, -8.0), 3.0 * 2.0 / span, 0.0, true],
		[Vector3(12.0, 0.0, -33.0), 4.2 * 2.0 / span, 2.0, false],
	]
	for spec: Array in rail_specs:
		var mover: Node3D = RangeTargetScript.new()
		mover.position = spec[0] as Vector3
		add_child(mover)
		_moving_targets.append(mover)
		_moving_speeds.append(float(spec[1]))
		_moving_phases.append(float(spec[2]))
		if not bool(spec[3]):
			_set_subtree_shadow(mover, false)

	# Mid/long-range static RangeTarget silhouettes inside the corridor facing South (+Z).
	var static_specs: Array[Array] = [
		[Vector3(7.2, 0.0, -13.0), 1.0, false],
		[Vector3(16.8, 0.0, -13.0), 1.0, false],
		[Vector3(6.5, 0.0, -38.0), 1.05, true],
		[Vector3(17.5, 0.0, -38.0), 1.05, true],
		[Vector3(8.0, 0.0, -88.0), 1.25, true],
		[Vector3(16.0, 0.0, -88.0), 1.25, true],
		[Vector3(7.0, 0.0, -138.0), 1.45, true],
		[Vector3(17.0, 0.0, -138.0), 1.45, true],
		[Vector3(6.5, 0.0, -186.0), 1.65, true],
		[Vector3(12.0, 0.0, -186.0), 1.65, true],
		[Vector3(17.5, 0.0, -186.0), 1.65, true],
	]
	for idx: int in range(static_specs.size()):
		var cfg: Array = static_specs[idx]
		var target: Node3D = RangeTargetScript.new()
		target.position = cfg[0] as Vector3
		var sc: float = float(cfg[1])
		target.scale = Vector3.ONE * sc
		add_child(target)
		if bool(cfg[2]):
			_set_subtree_shadow(target, false)
		if idx == static_specs.size() - 2:
			target.call("configure_absorber", true, 100.0, 0.14)
			target.connect("absorption_changed", Callable(self, "_on_target_absorption_changed"))
			target.connect("bullseye_hit", Callable(self, "_on_target_bullseye_hit"))


func _set_subtree_shadow(node: Node, cast_shadow: bool) -> void:
	var mode: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = mode
	for child: Node in node.get_children():
		_set_subtree_shadow(child, cast_shadow)


func _place_glb(path: String, pos: Vector3, yaw_deg: float, target_height: float, cast_shadow: bool, add_box_collider: bool) -> Node3D:
	if not ResourceLoader.exists(path):
		push_warning("Missing GLB resource: %s" % path)
		return null
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		push_warning("Failed to load GLB PackedScene: %s" % path)
		return null
	var instance: Node3D = packed.instantiate() as Node3D
	if instance == null:
		push_warning("GLB root is not Node3D: %s" % path)
		return null

	var wrapper: Node3D = Node3D.new()
	wrapper.add_child(instance)
	add_child(wrapper)
	_set_subtree_shadow(instance, cast_shadow)

	var local_bounds: AABB = _compute_local_aabb(instance, Transform3D.IDENTITY, false, AABB())
	var has_bounds: bool = local_bounds.size.length_squared() > 0.000001
	var scale_factor: float = 1.0
	if has_bounds and target_height > 0.001 and local_bounds.size.y > 0.001:
		scale_factor = target_height / local_bounds.size.y

	wrapper.scale = Vector3.ONE * scale_factor
	wrapper.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)

	if has_bounds:
		var xf_basis: Basis = Basis.from_euler(Vector3(0.0, deg_to_rad(yaw_deg), 0.0)) * Basis.from_scale(Vector3.ONE * scale_factor)
		var world_bounds: AABB = _transform_aabb_full(local_bounds, Transform3D(xf_basis, Vector3.ZERO))
		wrapper.position = Vector3(pos.x, pos.y - world_bounds.position.y, pos.z)
		if add_box_collider and _static_world != null:
			_add_collider_only(wrapper.position + world_bounds.get_center(), world_bounds.size, Vector3.ZERO)
	else:
		wrapper.position = pos

	return wrapper


func _compute_local_aabb(node: Node, parent_xf: Transform3D, has_any: bool, acc: AABB) -> AABB:
	var cur_xf: Transform3D = parent_xf
	if node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var mi_aabb: AABB = _transform_aabb_full(mi.get_aabb(), cur_xf)
			if not has_any:
				acc = mi_aabb
				has_any = true
			else:
				acc = acc.merge(mi_aabb)
	for child: Node in node.get_children():
		var child_acc: AABB = _compute_local_aabb(child, cur_xf, has_any, acc)
		if child_acc.size.length_squared() > 0.000001:
			acc = child_acc
			has_any = true
	return acc


func _transform_aabb_full(aabb: AABB, xf: Transform3D) -> AABB:
	var first: Vector3 = xf * aabb.position
	var out: AABB = AABB(first, Vector3.ZERO)
	for i: int in range(1, 8):
		out = out.expand(xf * aabb.get_endpoint(i))
	return out


func _build_fx_pools() -> void:
	var t_mesh: BoxMesh = BoxMesh.new()
	t_mesh.size = Vector3(0.016, 0.016, 1.0)
	var p_mesh: BoxMesh = BoxMesh.new()
	p_mesh.size = Vector3(0.11, 0.11, 0.11)
	for _i: int in range(TRACER_POOL_SIZE):
		_tracer_nodes.append(_make_fx_node(t_mesh, _mat_tracer))
		_tracer_timers.append(0.0)
	for _i: int in range(PUFF_POOL_SIZE):
		_puff_nodes.append(_make_fx_node(p_mesh, _mat_puff_world))
		_puff_timers.append(0.0)

	# Pre-warm all 3 unshaded FX materials in front of spawn camera for 2 frames so first shot never stalls.
	var warm_pos: Vector3 = Vector3(12.0, 1.4, 13.5)
	_tracer_nodes[0].position = warm_pos
	_tracer_nodes[0].scale = Vector3.ONE * 0.01
	_tracer_nodes[0].visible = true
	_puff_nodes[0].position = warm_pos
	_puff_nodes[0].scale = Vector3.ONE * 0.01
	_puff_nodes[0].material_override = _mat_puff_world
	_puff_nodes[0].visible = true
	_puff_nodes[1].position = warm_pos
	_puff_nodes[1].scale = Vector3.ONE * 0.01
	_puff_nodes[1].material_override = _mat_puff_target
	_puff_nodes[1].visible = true


func _make_fx_node(mesh: BoxMesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


func _update_fx_pools(delta: float) -> void:
	var any_active: bool = false
	for i: int in range(_tracer_timers.size()):
		if _tracer_timers[i] > 0.0:
			_tracer_timers[i] = maxf(0.0, _tracer_timers[i] - delta)
			if _tracer_timers[i] <= 0.0:
				_tracer_nodes[i].visible = false
			else:
				any_active = true
	for i: int in range(_puff_timers.size()):
		if _puff_timers[i] > 0.0:
			_puff_timers[i] = maxf(0.0, _puff_timers[i] - delta)
			if _puff_timers[i] <= 0.0:
				_puff_nodes[i].visible = false
			else:
				var s: float = lerpf(0.25, 1.0, _puff_timers[i] / PUFF_LIFETIME)
				_puff_nodes[i].scale = Vector3(s, s, s)
				any_active = true
	_fx_active = any_active


func _get_batch_st(mat: StandardMaterial3D, cast_shadow: bool) -> SurfaceTool:
	var key: String = "%d_%d" % [mat.get_instance_id(), 1 if cast_shadow else 0]
	var idx: int = int(_batch_map.get(key, -1))
	if idx == -1:
		idx = _batch_sts.size()
		_batch_map[key] = idx
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_batch_sts.append(st)
		_batch_mats.append(mat)
		_batch_shadows.append(cast_shadow)
	return _batch_sts[idx]


func _queue_mesh(mesh: Mesh, xform: Transform3D, mat: StandardMaterial3D, cast_shadow: bool) -> void:
	var st: SurfaceTool = _get_batch_st(mat, cast_shadow)
	var arr: Array = mesh.surface_get_arrays(0)
	if arr.is_empty():
		return
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array
	var normal_basis: Basis = xform.basis.inverse().transposed()
	var tri_count: int = indices.size() if indices.size() > 0 else verts.size()
	for k: int in range(tri_count):
		var vi: int = indices[k] if indices.size() > 0 else k
		if vi < norms.size():
			st.set_normal((normal_basis * norms[vi]).normalized())
		if vi < uvs.size():
			st.set_uv(uvs[vi])
		st.add_vertex(xform * verts[vi])


func _queue_box(center: Vector3, size: Vector3, rot: Vector3, mat: StandardMaterial3D, cast_shadow: bool) -> void:
	var st: SurfaceTool = _get_batch_st(mat, cast_shadow)
	var rot_basis: Basis = Basis.from_euler(rot)
	var abs_size: Vector3 = size.abs()
	var tile_m: float = TEX_TILE_DIRT_M if (mat == _mat_plain or mat == _mat_berm) else TEX_TILE_M
	var tri_count: int = _box_indices.size() if _box_indices.size() > 0 else _box_verts.size()
	for k: int in range(tri_count):
		var vi: int = _box_indices[k] if _box_indices.size() > 0 else k
		var lv: Vector3 = _box_verts[vi]
		var ln: Vector3 = _box_norms[vi]
		var u: float = 0.0
		var v: float = 0.0
		if absf(ln.x) > 0.5:
			u = ((0.5 - lv.z) if ln.x > 0.0 else (lv.z + 0.5)) * abs_size.z / tile_m
			v = (0.5 - lv.y) * abs_size.y / tile_m
		elif absf(ln.y) > 0.5:
			u = (lv.x + 0.5) * abs_size.x / tile_m
			v = ((lv.z + 0.5) if ln.y > 0.0 else (0.5 - lv.z)) * abs_size.z / tile_m
		else:
			u = ((lv.x + 0.5) if ln.z > 0.0 else (0.5 - lv.x)) * abs_size.x / tile_m
			v = (0.5 - lv.y) * abs_size.y / tile_m
		st.set_normal((rot_basis * ln).normalized())
		st.set_uv(Vector2(u, v))
		st.add_vertex(center + rot_basis * (lv * abs_size))


func _flush_static_batches() -> void:
	for i: int in range(_batch_sts.size()):
		if _batch_mats[i].normal_enabled:
			_batch_sts[i].generate_tangents()
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _batch_sts[i].commit()
		mi.material_override = _batch_mats[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _batch_shadows[i] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_batch_map.clear()
	_batch_sts.clear()
	_batch_mats.clear()
	_batch_shadows.clear()


func _add_dynamic_box(center: Vector3, size: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _add_stripe(center: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	_add_box(center, size, mat, false, false)


func _add_box(center: Vector3, size: Vector3, mat: StandardMaterial3D, cast_shadow: bool = true, collide: bool = true) -> void:
	_add_box_rot(center, size, mat, Vector3.ZERO, cast_shadow, collide)


func _add_box_rot(center: Vector3, size: Vector3, mat: StandardMaterial3D, rot: Vector3, cast_shadow: bool = true, collide: bool = true) -> void:
	_queue_box(center, size, rot, mat, cast_shadow)
	if collide:
		_add_collider_only(center, size, rot)


func _add_collider_only(center: Vector3, size: Vector3, rot: Vector3) -> void:
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = center
	col.rotation = rot
	_static_world.add_child(col)


func _add_mesh(mesh: Mesh, center: Vector3, mat: StandardMaterial3D, rot: Vector3, cast_shadow: bool, collide: bool = false) -> void:
	_queue_mesh(mesh, Transform3D(Basis.from_euler(rot), center), mat, cast_shadow)
	if collide:
		_add_collider_only(center, Vector3(0.60, 0.94, 0.60), rot)


func _find_camera(node: Node) -> Camera3D:
	if node is Camera3D:
		return node as Camera3D
	for child: Node in node.get_children():
		var found: Camera3D = _find_camera(child)
		if found != null:
			return found
	return null


func _spawn_player_and_controls() -> void:
	_player = PlayerControllerScript.new()
	# Spawn inside/just south of firing canopy facing North (-Z) down the 200 m lane.
	_player.position = Vector3(12.0, 0.05, 17.5)
	add_child(_player)

	# Ensure far clip plane >= 320.0 so the 200 m backstop berm never clips (player_controller.gd untouched).
	var active_cam: Camera3D = _find_camera(_player)
	if active_cam != null and active_cam.far < 360.0:
		active_cam.far = 360.0

	var ui_layer: CanvasLayer = CanvasLayer.new()
	ui_layer.layer = 10
	add_child(ui_layer)
	_touch_ui = TouchControlsScript.new()
	ui_layer.add_child(_touch_ui)

	_touch_ui.connect("move_updated", Callable(_player, "set_touch_move"))
	_touch_ui.connect("look_dragged", Callable(_player, "add_touch_look"))
	_touch_ui.connect("fire_changed", Callable(_player, "set_touch_firing"))
	_touch_ui.connect("hip_fire_changed", Callable(_player, "set_touch_hip_firing"))
	_touch_ui.connect("jump_pressed", Callable(_player, "trigger_jump_or_mantle"))
	_touch_ui.connect("crouch_pressed", Callable(_player, "trigger_crouch_or_slide"))
	_touch_ui.connect("prone_pressed", Callable(_player, "trigger_prone_or_dive"))
	_touch_ui.connect("ads_toggled", Callable(_player, "toggle_ads"))
	_touch_ui.connect("reload_pressed", Callable(_player, "trigger_reload"))
	_player.connect("weapon_state_changed", Callable(_touch_ui, "set_weapon_visuals"))
	_player.connect("stance_changed", Callable(_touch_ui, "set_stance_visual"))
	_player.connect("reticle_updated", Callable(_touch_ui, "set_reticle_state"))
	_player.connect("stance_changed", Callable(self, "_on_stance_changed"))
	_player.connect("weapon_state_changed", Callable(self, "_on_weapon_state_changed"))
	_player.connect("shot_fired", Callable(self, "_on_shot_fired"))
	_player.connect("hit_confirmed", Callable(self, "_on_hit_confirmed"))


func _make_hud_label(font_size: int, col: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	return lbl


func _make_pill_style(border_col: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.10, 0.68)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


func _build_hud() -> void:
	var hud_layer: CanvasLayer = CanvasLayer.new()
	hud_layer.layer = 20
	add_child(hud_layer)

	var top_left: HBoxContainer = HBoxContainer.new()
	top_left.position = Vector2(14.0, 10.0)
	top_left.add_theme_constant_override("separation", 6)
	hud_layer.add_child(top_left)

	var stats_pill: PanelContainer = PanelContainer.new()
	stats_pill.add_theme_stylebox_override("panel", _make_pill_style(Color(1.0, 1.0, 1.0, 0.22)))
	stats_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(stats_pill)

	_hud_stats = _make_hud_label(13, Color(0.95, 0.96, 0.94))
	stats_pill.add_child(_hud_stats)

	_btn_dbg = Button.new()
	_btn_dbg.text = "DBG"
	_btn_dbg.focus_mode = Control.FOCUS_NONE
	_btn_dbg.custom_minimum_size = Vector2(48.0, 30.0)
	_btn_dbg.add_theme_font_size_override("font_size", 11)
	_btn_dbg.add_theme_stylebox_override("normal", _make_pill_style(Color(1.0, 1.0, 1.0, 0.28)))
	_btn_dbg.add_theme_stylebox_override("pressed", _make_pill_style(Color(0.96, 0.68, 0.14, 0.85)))
	_btn_dbg.pressed.connect(_on_toggle_dbg)
	top_left.add_child(_btn_dbg)

	_dbg_row = HBoxContainer.new()
	_dbg_row.position = Vector2(14.0, 46.0)
	_dbg_row.visible = false
	_dbg_row.add_theme_constant_override("separation", 6)
	hud_layer.add_child(_dbg_row)
	_btn_shd = _add_dbg_btn(_dbg_row, "SHD: 2S", _on_cycle_shadows)
	_btn_res = _add_dbg_btn(_dbg_row, "RES: .85", _on_cycle_res)
	_btn_sky = _add_dbg_btn(_dbg_row, "SKY: ON", _on_toggle_sky)
	_btn_aa = _add_dbg_btn(_dbg_row, "AA: OFF", _on_toggle_aa)

	_btn_weapon = Button.new()
	_btn_weapon.focus_mode = Control.FOCUS_NONE
	_btn_weapon.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_btn_weapon.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_btn_weapon.offset_right = -14.0
	_btn_weapon.offset_top = 10.0
	_btn_weapon.custom_minimum_size = Vector2(210.0, 36.0)
	_btn_weapon.add_theme_font_size_override("font_size", 13)
	_btn_weapon.add_theme_color_override("font_color", Color(0.96, 0.68, 0.14))
	var w_style: StyleBoxFlat = _make_pill_style(Color(0.96, 0.68, 0.14, 0.72))
	_btn_weapon.add_theme_stylebox_override("normal", w_style)
	_btn_weapon.add_theme_stylebox_override("hover", w_style)
	_btn_weapon.add_theme_stylebox_override("pressed", _make_pill_style(Color(1.0, 0.85, 0.42, 0.95)))
	_btn_weapon.pressed.connect(func() -> void:
		if _player != null:
			_player.call("cycle_weapon")
	)
	hud_layer.add_child(_btn_weapon)

	_update_btn = Button.new()
	_update_btn.visible = false
	_update_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_update_btn.offset_left = -95.0
	_update_btn.offset_right = 95.0
	_update_btn.offset_top = 10.0
	_update_btn.offset_bottom = 44.0
	_update_btn.pressed.connect(_on_update_button_pressed)
	hud_layer.add_child(_update_btn)

	_refresh_stats_label()
	_on_weapon_state_changed(30, 999, false, false)


func _add_dbg_btn(row: HBoxContainer, label_text: String, cb: Callable) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(68.0, 32.0)
	btn.add_theme_font_size_override("font_size", 11)
	btn.pressed.connect(cb)
	row.add_child(btn)
	return btn


func _setup_update_checker() -> void:
	_update_checker = UpdateCheckerScript.new()
	add_child(_update_checker)
	_update_checker.connect("update_available", Callable(self, "_on_update_available"))
	get_tree().create_timer(1.5).timeout.connect(func() -> void:
		if _update_checker != null:
			_update_checker.call("check_for_updates")
	)


func _on_update_available(remote_version_code: int, _commit_sha: String, apk_url: String) -> void:
	_update_url = apk_url
	_update_btn.text = "UPDATE #%d — TAP" % remote_version_code
	_update_btn.visible = true


func _on_update_button_pressed() -> void:
	if _update_checker != null and not _update_url.is_empty():
		_update_checker.call("open_update_url", _update_url)


func _on_stance_changed(stance_label: String) -> void:
	_stance_label = stance_label
	_refresh_stats_label()


func _on_weapon_state_changed(mag: int, reserve: int, reloading: bool, ads_active: bool) -> void:
	_last_mag = mag
	_last_reserve = reserve
	_last_reloading = reloading
	_last_ads = ads_active
	_refresh_weapon_label()


func _refresh_weapon_label() -> void:
	if _btn_weapon == null:
		return
	var w_name: String = String(_player.call("get_weapon_name")) if _player != null else "CARBINE"
	var suffix: String = "  [RELOAD]" if _last_reloading else ("  [ADS]" if _last_ads else "")
	_btn_weapon.text = "%s  %02d/%03d  |  K:%d%s" % [w_name, _last_mag, _last_reserve, _kills, suffix]


func _on_shot_fired(start_pos: Vector3, end_pos: Vector3, hit_world: bool, hit_target: bool, _is_headshot: bool, _is_kill: bool) -> void:
	var diff: Vector3 = end_pos - start_pos
	var dist: float = diff.length()
	if dist > 0.15:
		var beam: MeshInstance3D = _tracer_nodes[_tracer_cursor]
		_tracer_timers[_tracer_cursor] = TRACER_LIFETIME
		_tracer_cursor = (_tracer_cursor + 1) % TRACER_POOL_SIZE
		var dir: Vector3 = diff / dist
		beam.position = (start_pos + end_pos) * 0.5
		beam.look_at(end_pos, Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.98 else Vector3.UP)
		beam.scale = Vector3(1.0, 1.0, dist)
		beam.visible = true
		_fx_active = true
	if hit_world or hit_target:
		var puff: MeshInstance3D = _puff_nodes[_puff_cursor]
		_puff_timers[_puff_cursor] = PUFF_LIFETIME
		_puff_cursor = (_puff_cursor + 1) % PUFF_POOL_SIZE
		puff.material_override = _mat_puff_target if hit_target else _mat_puff_world
		puff.position = end_pos
		puff.scale = Vector3.ONE * (1.25 if hit_target else 1.0)
		puff.visible = true
		_fx_active = true


func _on_hit_confirmed(is_headshot: bool, is_kill: bool) -> void:
	if _touch_ui != null:
		_touch_ui.call("set_hit_marker", is_headshot, is_kill)
	if is_kill:
		_kills += 1
		_refresh_weapon_label()


func _on_target_absorption_changed(_current: float, _max_value: float, discharged: bool) -> void:
	if discharged and _touch_ui != null:
		_touch_ui.call("set_hit_marker", true, true)


func _on_target_bullseye_hit(is_dead_center: bool, _absorbed_amount: float) -> void:
	if is_dead_center and _touch_ui != null:
		_touch_ui.call("set_hit_marker", true, false)


func _on_cycle_shadows() -> void:
	_shd_mode = (_shd_mode + 1) % 3
	_sun.shadow_enabled = _shd_mode != 2
	if _shd_mode == 0:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_btn_shd.text = "SHD: 2S"
	elif _shd_mode == 1:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		_btn_shd.text = "SHD: ORT"
	else:
		_btn_shd.text = "SHD: OFF"


func _on_cycle_res() -> void:
	_res_mode = (_res_mode + 1) % 3
	var scales: Array[float] = [1.0, 0.85, 0.75]
	var labels: Array[String] = ["RES: 1.0", "RES: .85", "RES: .75"]
	get_viewport().scaling_3d_scale = scales[_res_mode]
	_btn_res.text = labels[_res_mode]


func _on_toggle_dbg() -> void:
	_dbg_row.visible = not _dbg_row.visible
	_btn_dbg.add_theme_color_override("font_color", Color(0.96, 0.68, 0.14) if _dbg_row.visible else Color(0.95, 0.96, 0.94))
	_refresh_stats_label()


func _on_toggle_sky() -> void:
	_sky_on = not _sky_on
	_env.background_mode = Environment.BG_SKY if _sky_on else Environment.BG_COLOR
	_env.fog_enabled = _sky_on
	_btn_sky.text = "SKY: ON" if _sky_on else "SKY: FLAT"


func _on_toggle_aa() -> void:
	_aa_on = not _aa_on
	get_viewport().msaa_3d = Viewport.MSAA_2X if _aa_on else Viewport.MSAA_DISABLED
	_btn_aa.text = "AA: 2X" if _aa_on else "AA: OFF"


func _refresh_stats_label() -> void:
	if _hud_stats == null or _player == null:
		return
	var fps: int = roundi(Engine.get_frames_per_second())
	var ms: float = (1000.0 / float(fps)) if fps > 0 else 0.0
	var hz: float = DisplayServer.screen_get_refresh_rate()
	var hz_s: String = ("%dHz" % roundi(hz)) if hz > 0.0 else "?Hz"
	var spd: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	if _dbg_row != null and _dbg_row.visible:
		var cpu_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_hud_stats.text = "%d FPS (%.1f ms) | CPU %.1f ms | %s %.1f m/s | %s" % [fps, ms, cpu_ms, _stance_label, spd, hz_s]
	else:
		_hud_stats.text = "%d FPS (%.1f ms) | %s %.1f m/s | %s" % [fps, ms, _stance_label, spd, hz_s]


func _style_hangar_tent() -> void:
	for n: Node in find_children("*", "Node3D", true, false):
		if not n.scene_file_path.ends_with("military_tent_hangar.glb"):
			continue
		var meshes: Array[Node] = n.find_children("*", "MeshInstance3D", true, false)
		if n is MeshInstance3D:
			meshes.append(n)
		for child: Node in meshes:
			var mi: MeshInstance3D = child as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var scount: int = mi.mesh.get_surface_count()
			var has_structure: bool = false
			var has_tent: bool = false
			var mat_list: Array[Material] = []
			var is_rib: Array[bool] = []
			for s: int in range(scount):
				var mat: Material = mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var mname: String = mat.resource_name.to_lower()
					var dup: StandardMaterial3D = mat.duplicate() as StandardMaterial3D
					dup.metallic = 0.0
					dup.metallic_texture = null
					dup.roughness_texture = null
					if "tent" in mname:
						has_tent = true
						dup.albedo_color = Color(0.82, 0.93, 0.86, 1.0)
						dup.roughness = 0.92
						mat_list.append(dup)
						is_rib.append(false)
					elif "structure" in mname:
						has_structure = true
						dup.albedo_color = Color(0.28, 0.29, 0.24, 1.0)
						dup.roughness = 0.88
						dup.normal_enabled = false
						mat_list.append(dup)
						is_rib.append(true)
					else:
						mat_list.append(mat)
						is_rib.append(false)
				else:
					mat_list.append(mat)
					is_rib.append(false)
			if has_structure and has_tent and mi.mesh is ArrayMesh and mi.get_parent() != null:
				var src: ArrayMesh = mi.mesh as ArrayMesh
				var tent_mesh: ArrayMesh = ArrayMesh.new()
				var rib_mesh: ArrayMesh = ArrayMesh.new()
				for s: int in range(scount):
					var arr: Array = src.surface_get_arrays(s)
					var ptype: Mesh.PrimitiveType = src.surface_get_primitive_type(s)
					if is_rib[s]:
						rib_mesh.add_surface_from_arrays(ptype, arr)
						rib_mesh.surface_set_material(rib_mesh.get_surface_count() - 1, mat_list[s])
					else:
						tent_mesh.add_surface_from_arrays(ptype, arr)
						tent_mesh.surface_set_material(tent_mesh.get_surface_count() - 1, mat_list[s])
				for s: int in range(scount):
					mi.set_surface_override_material(s, null)
				var rib_mi: MeshInstance3D = MeshInstance3D.new()
				rib_mi.mesh = rib_mesh
				rib_mi.transform = mi.transform
				rib_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.get_parent().add_child(rib_mi)
				mi.mesh = tent_mesh
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			else:
				for s: int in range(scount):
					if mat_list[s] != null:
						mi.set_surface_override_material(s, mat_list[s])
				if has_structure and not has_tent:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
