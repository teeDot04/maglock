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
const PAD_CENTER_Y: float = 0.009
const PAD_THICKNESS: float = 0.018
const STRIPE_CENTER_Y: float = 0.030
const STRIPE_THICKNESS: float = 0.012
const TEX_TILE_M: float = 3.5
const TEX_TILE_DIRT_M: float = 9.0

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
var _mat_rust: StandardMaterial3D
var _mat_hill_far: StandardMaterial3D
var _mat_foliage: StandardMaterial3D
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
var _cyl_dish: CylinderMesh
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
	if _beacon_mesh != null:
		_beacon_timer += delta
		if _beacon_timer >= BEACON_INTERVAL:
			_beacon_timer -= BEACON_INTERVAL
			_beacon_mesh.visible = not _beacon_mesh.visible
	_hud_timer += delta
	if _hud_timer >= 0.25:
		_hud_timer = 0.0
		_refresh_stats_label()


func _init_materials() -> void:
	_mat_plain = _make_mat(Color(0.70, 0.59, 0.44), 0.96)
	_mat_apron = _make_mat(Color(0.62, 0.60, 0.55), 0.96)
	_mat_berm = _make_mat(Color(0.68, 0.58, 0.44), 0.96)
	_mat_tan = _make_mat(Color(0.761, 0.671, 0.518), 0.88)
	_mat_tent = _make_mat(Color(0.824, 0.773, 0.659), 0.92)
	_mat_steel = _make_mat(Color(0.24, 0.26, 0.28), 0.62)
	_mat_steel.metallic = 0.35
	_mat_roof = _make_mat(Color(0.46, 0.48, 0.45), 0.72)
	_mat_rubber = _make_mat(Color(0.11, 0.115, 0.12), 0.92)
	_mat_olive = _make_mat(Color(0.310, 0.341, 0.231), 0.86)
	_mat_glass = _make_mat(Color(0.102, 0.141, 0.180), 0.25)
	_mat_solar = _make_mat(Color(0.110, 0.180, 0.298), 0.30)
	_mat_solar.metallic = 0.55
	_mat_white = _make_mat(Color(0.878, 0.871, 0.831), 0.90)
	_mat_rust = _make_mat(Color(0.659, 0.251, 0.180), 0.82)
	_mat_hill_far = _make_mat(Color(0.76, 0.71, 0.62), 1.0)
	_mat_hill_far.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_foliage = _make_mat(Color(0.369, 0.376, 0.235), 0.95)
	_mat_rock_light = _make_mat(Color(0.56, 0.50, 0.42), 0.94)
	_mat_rock_dark = _make_mat(Color(0.39, 0.34, 0.28), 0.96)
	_mat_grass = _make_mat(Color(0.64, 0.56, 0.35), 0.98)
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
	_cyl_dish = CylinderMesh.new()
	_cyl_dish.top_radius = 1.45
	_cyl_dish.bottom_radius = 0.26
	_cyl_dish.height = 0.48
	_cyl_dish.radial_segments = 8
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
	_env.fog_density = 0.0048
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


func _sample_road_center_x(z: float) -> float:
	if z <= 22.0:
		return 0.5
	return 0.5 + sin((z - 22.0) * 0.088) * 3.4


func _smoothstep01(t: float) -> float:
	var c: float = clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


func _build_terrain_splat_texture() -> ImageTexture:
	# 128x128 RGBA8 splat (64 KB, ~1 ms build, zero .import sidecars):
	# R = golden straw grass, G = camp gravel, B = road/ruts/fence dirt, A = bluff rock scree.
	const RES: int = 128
	var img: Image = Image.create(RES, RES, false, Image.FORMAT_RGBA8)
	for py: int in range(RES):
		var wz: float = lerpf(-95.0, 95.0, (float(py) + 0.5) / float(RES))
		for px: int in range(RES):
			var wx: float = lerpf(-95.0, 95.0, (float(px) + 0.5) / float(RES))
			var n1: float = 0.5 + 0.5 * sin(wx * 0.072 + 0.4) * cos(wz * 0.064 - 0.3)
			var n2: float = 0.5 + 0.5 * sin((wx - wz) * 0.052 + 1.2)
			var macro: float = clampf(n1 * 0.62 + n2 * 0.38, 0.0, 1.0)

			var out_camp: float = _smoothstep01((maxf(absf(wx), absf(wz)) - 17.0) / 9.0)
			var r_straw: float = _smoothstep01((macro - 0.32) / 0.40) * lerpf(0.18, 0.92, out_camp)

			var wob: float = sin(wx * 0.14) * 1.8 + cos(wz * 0.13) * 1.5
			var gx: float = 1.0 - _smoothstep01((absf(wx) + wob * 0.35 - 15.0) / 8.0)
			var gz: float = 1.0 - _smoothstep01((absf(wz) - wob * 0.25 - 16.0) / 8.0)
			var spill: float = exp(-(((wx - 0.5) * (wx - 0.5)) / 36.0 + ((wz - 25.5) * (wz - 25.5)) / 26.0))
			var g_gravel: float = clampf(gx * gz * 0.58 + spill * 0.68, 0.0, 0.85)

			var rc: float = _sample_road_center_x(wz)
			var rd: float = absf(wx - rc)
			var rz: float = _smoothstep01((wz - 16.0) / 6.0) * (1.0 - _smoothstep01((wz - 68.0) / 18.0))
			var road_bed: float = (1.0 - _smoothstep01((rd - 2.2) / 3.6)) * rz * 0.48
			var rut: float = (1.0 - _smoothstep01((absf(rd - 1.35) - 0.22) / 0.62)) * rz * 0.92
			var fence_d: float = minf(absf(absf(wx) - 22.0), absf(absf(wz) - 23.0))
			var in_fence: float = 1.0 - _smoothstep01((maxf(absf(wx), absf(wz)) - 23.0) / 4.5)
			var fence_band: float = (1.0 - _smoothstep01(fence_d / 2.8)) * in_fence * 0.46
			var b_rut: float = clampf(maxf(maxf(rut, road_bed), fence_band), 0.0, 1.0)
			# Clear golden straw off the compacted roadbed and central gravel lane.
			r_straw *= (1.0 - clampf(road_bed * 1.45 + rut, 0.0, 0.95))

			var dx_b: float = wx + 14.0
			var dz_b: float = wz + 40.0
			var bluff_m: float = exp(-((dx_b * dx_b) / 560.0 + (dz_b * dz_b) / 180.0))
			var a_rock: float = clampf(bluff_m * 0.92 + (_sample_hill_y(wx, wz) / 16.0) * 0.35, 0.0, 1.0)

			img.set_pixel(px, py, Color(r_straw, g_gravel, b_rut, a_rock))
	return ImageTexture.create_from_image(img)


func _sample_hill_y(x: float, z: float) -> float:
	var r: float = sqrt(x * x + z * z)
	if r <= 24.0:
		return 0.0
	var fence_pad: float = _smoothstep01(maxf(maxf(absf(x) - 22.2, absf(z) - 23.2), 0.0) / 6.0)
	if fence_pad <= 0.0:
		return 0.0
	var t_in: float = _smoothstep01((r - 24.0) / 32.0) * fence_pad
	var t_out: float = _smoothstep01((96.0 - r) / 20.0)
	var ang: float = atan2(z, x)
	var rolling: float = 4.6 + 2.8 * sin(x * 0.056 + 0.6) * cos(z * 0.050 - 0.3) + 2.1 * sin(ang * 3.0 - 0.8) + 1.5 * cos(ang * 6.0 + 0.4)
	# Elevated rocky bluff rising right behind the north/west fence (-Z/-X) with terraced ledge relief.
	var dx_b: float = x + 14.0
	var dz_b: float = z + 42.0
	var bluff_raw: float = 11.5 * exp(-((dx_b * dx_b) / 720.0 + (dz_b * dz_b) / 240.0))
	var bluff: float = bluff_raw + (1.05 * sin(bluff_raw * 0.60) if bluff_raw > 2.0 else 0.0)
	var dx_e: float = x - 52.0
	var dz_e: float = z + 10.0
	var east_ridge: float = 6.2 * exp(-((dx_e * dx_e) / 800.0 + (dz_e * dz_e) / 1100.0))
	# Keep a gentle open corridor along the curving south exit road.
	var road_clear: float = 1.0
	if z > 23.0:
		var road_d: float = absf(x - _sample_road_center_x(z))
		var rt: float = _smoothstep01((road_d - 4.5) / 10.0)
		road_clear = 0.08 + 0.92 * rt
	return maxf(0.0, (rolling + bluff + east_ridge) * t_in * t_out * road_clear)


func _build_savanna_hills() -> void:
	# Distant hazy horizon ridge layer fading smoothly into warm desert sky haze.
	const SEGS: int = 48
	var st_far: SurfaceTool = SurfaceTool.new()
	st_far.begin(Mesh.PRIMITIVE_TRIANGLES)
	var f_base: Array[Vector3] = []
	var f_peak: Array[Vector3] = []
	var f_norms: Array[Vector3] = []
	for i: int in range(SEGS):
		var a: float = TAU * float(i) / float(SEGS)
		var rf: float = 112.0 + 11.0 * sin(a * 3.0 + 0.9) + 6.0 * cos(a * 5.0 - 0.4)
		var hf: float = 11.0 + 6.5 * sin(a * 4.0 - 0.5) + 3.5 * cos(a * 7.0 + 0.8)
		f_base.append(Vector3(cos(a) * (rf - 20.0), -2.5, sin(a) * (rf - 20.0)))
		f_peak.append(Vector3(cos(a) * rf, clampf(hf, 6.0, 20.0), sin(a) * rf))
	for i: int in range(SEGS):
		var prev_i: int = (i - 1 + SEGS) % SEGS
		var next_i: int = (i + 1) % SEGS
		var tang: Vector3 = (f_peak[next_i] - f_peak[prev_i]).normalized()
		var slope_up: Vector3 = (f_peak[i] - f_base[i]).normalized()
		var sn: Vector3 = tang.cross(slope_up).normalized()
		if sn.dot(Vector3(-f_base[i].x, 0.0, -f_base[i].z)) < 0.0:
			sn = -sn
		f_norms.append((sn + Vector3(0.0, 0.80, 0.0)).normalized())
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
	_build_ground_and_markings()
	_build_perimeter_fence()
	_build_range_lane()
	_build_ops_zone()
	_build_helipad_and_chopper()
	_build_south_gate_and_trucks()
	_build_watchtower()
	_build_glb_props()
	_build_plains_vegetation()
	_build_rocks_and_grass()
	_build_range_tracks()
	_flush_static_batches()


func _build_unified_terrain() -> void:
	# Single seamless ground-to-hills mesh with tighter detail around camp and the rocky bluff.
	var coords: Array[float] = [-95.0, -76.0, -61.0, -49.0, -39.0, -31.0, -25.0, -20.0, -15.0, -10.0, -5.0, 0.0, 5.0, 10.0, 15.0, 20.0, 25.0, 31.0, 39.0, 49.0, 61.0, 76.0, 95.0]
	var n: int = coords.size()
	var pts: Array[Vector3] = []
	var norms: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for iz: int in range(n):
		var pz: float = coords[iz]
		for ix: int in range(n):
			var px: float = coords[ix]
			var py: float = _sample_hill_y(px, pz)
			pts.append(Vector3(px, py, pz))
			var hx: float = _sample_hill_y(px + 2.5, pz) - _sample_hill_y(px - 2.5, pz)
			var hz: float = _sample_hill_y(px, pz + 2.5) - _sample_hill_y(px, pz - 2.5)
			norms.append(Vector3(-hx, 5.0, -hz).normalized())
			uvs.append(Vector2(px / TEX_TILE_DIRT_M, pz / TEX_TILE_DIRT_M))
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz: int in range(n - 1):
		var row0: int = iz * n
		var row1: int = (iz + 1) * n
		for ix: int in range(n - 1):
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
	_add_collider_only(Vector3(0.0, -0.5, 0.0), Vector3(190.0, 1.0, 190.0), Vector3.ZERO)


func _build_ground_and_markings() -> void:
	# Continuous seamless sandy plain + gravel yard + winding road + rolling hills (1 draw call).
	_build_unified_terrain()

	# Clean sun-bleached matte concrete slab strictly under the Helipad (white H stays crisp & grounded).
	_add_box(Vector3(13.5, PAD_CENTER_Y, -4.5), Vector3(12.6, PAD_THICKNESS, 18.4), _mat_apron, false, false)

	# Level 2 painted markings (top y = 0.036, strictly above pads and worn overlays).
	for dist_z: float in [8.0, 1.5, -5.0, -11.5]:
		_add_stripe(Vector3(-0.8, STRIPE_CENTER_Y, dist_z), Vector3(8.0, STRIPE_THICKNESS, 0.16), _mat_white)
	# Helipad white border + H.
	_add_stripe(Vector3(13.5, STRIPE_CENTER_Y, -13.1), Vector3(11.6, STRIPE_THICKNESS, 0.24), _mat_white)
	_add_stripe(Vector3(13.5, STRIPE_CENTER_Y, 4.1), Vector3(11.6, STRIPE_THICKNESS, 0.24), _mat_white)
	_add_stripe(Vector3(7.8, STRIPE_CENTER_Y, -4.5), Vector3(0.24, STRIPE_THICKNESS, 17.2), _mat_white)
	_add_stripe(Vector3(19.2, STRIPE_CENTER_Y, -4.5), Vector3(0.24, STRIPE_THICKNESS, 17.2), _mat_white)
	_add_stripe(Vector3(11.8, STRIPE_CENTER_Y, -4.5), Vector3(0.50, STRIPE_THICKNESS, 4.6), _mat_white)
	_add_stripe(Vector3(15.2, STRIPE_CENTER_Y, -4.5), Vector3(0.50, STRIPE_THICKNESS, 4.6), _mat_white)
	_add_stripe(Vector3(13.5, STRIPE_CENTER_Y, -4.5), Vector3(2.85, STRIPE_THICKNESS, 0.50), _mat_white)
	# West parking bay stripes (2 truck bays) + East empty reserved bay.
	for bx: float in [-17.85, -13.15, -8.45, 6.0, 10.6]:
		_add_stripe(Vector3(bx, STRIPE_CENTER_Y, 18.2), Vector3(0.18, STRIPE_THICKNESS, 6.0), _mat_white)
	_add_stripe(Vector3(-13.15, STRIPE_CENTER_Y, 15.1), Vector3(9.58, STRIPE_THICKNESS, 0.18), _mat_white)
	_add_stripe(Vector3(8.3, STRIPE_CENTER_Y, 15.1), Vector3(4.78, STRIPE_THICKNESS, 0.18), _mat_white)


func _build_perimeter_fence() -> void:
	const FENCE_X: float = 22.0
	const FENCE_Z: float = 23.0
	const POST_H: float = 2.10
	const OUTRIGGER_LEN: float = 0.48
	const OUTRIGGER_TILT: float = 0.58
	const PED_LEFT: float = -4.6
	const PED_RIGHT: float = -3.5
	const GATE_LEFT: float = -3.5
	const GATE_RIGHT: float = 2.1
	# North, West, East full runs.
	_add_fence_run(Vector3(-FENCE_X, 0.0, -FENCE_Z), Vector3(FENCE_X, 0.0, -FENCE_Z), POST_H, OUTRIGGER_LEN, OUTRIGGER_TILT, Vector3.FORWARD)
	_add_fence_run(Vector3(-FENCE_X, 0.0, -FENCE_Z), Vector3(-FENCE_X, 0.0, FENCE_Z), POST_H, OUTRIGGER_LEN, OUTRIGGER_TILT, Vector3.LEFT)
	_add_fence_run(Vector3(FENCE_X, 0.0, -FENCE_Z), Vector3(FENCE_X, 0.0, FENCE_Z), POST_H, OUTRIGGER_LEN, OUTRIGGER_TILT, Vector3.RIGHT)
	# South run split around the pedestrian + vehicle gate opening.
	_add_fence_run(Vector3(-FENCE_X, 0.0, FENCE_Z), Vector3(PED_LEFT, 0.0, FENCE_Z), POST_H, OUTRIGGER_LEN, OUTRIGGER_TILT, Vector3.BACK)
	_add_fence_run(Vector3(GATE_RIGHT, 0.0, FENCE_Z), Vector3(FENCE_X, 0.0, FENCE_Z), POST_H, OUTRIGGER_LEN, OUTRIGGER_TILT, Vector3.BACK)
	# Batched diagonal corner braces matching the Kitengela outpost silhouette.
	_add_fence_brace(Vector3(-FENCE_X, 1.55, FENCE_Z), Vector3(-FENCE_X + 2.2, 0.08, FENCE_Z))
	_add_fence_brace(Vector3(-FENCE_X, 1.55, FENCE_Z), Vector3(-FENCE_X, 0.08, FENCE_Z - 2.2))
	_add_fence_brace(Vector3(FENCE_X, 1.55, FENCE_Z), Vector3(FENCE_X - 2.2, 0.08, FENCE_Z))
	_add_fence_brace(Vector3(FENCE_X, 1.55, FENCE_Z), Vector3(FENCE_X, 0.08, FENCE_Z - 2.2))
	# Gate steel frame posts & 1.1 m pedestrian wire gate.
	_add_box(Vector3(PED_LEFT, POST_H * 0.5, FENCE_Z), Vector3(0.09, POST_H, 0.09), _mat_steel_galv, false, true)
	_add_box(Vector3(PED_RIGHT, POST_H * 0.5, FENCE_Z), Vector3(0.09, POST_H, 0.09), _mat_steel_galv, false, true)
	_add_box(Vector3(GATE_RIGHT, POST_H * 0.5, FENCE_Z), Vector3(0.11, POST_H, 0.11), _mat_steel_galv, false, true)
	var ped_mid_x: float = (PED_LEFT + PED_RIGHT) * 0.5
	var ped_w: float = PED_RIGHT - PED_LEFT
	_add_box(Vector3(ped_mid_x, 1.98, FENCE_Z), Vector3(ped_w, 0.05, 0.05), _mat_steel_galv, false, false)
	_add_box(Vector3(ped_mid_x, 0.16, FENCE_Z), Vector3(ped_w, 0.05, 0.05), _mat_steel_galv, false, false)
	_add_box(Vector3(ped_mid_x, 1.07, FENCE_Z), Vector3(ped_w, 0.04, 0.04), _mat_steel_galv, false, false)
	for i: int in range(4):
		var wx: float = PED_LEFT + (ped_w / 4.0) * (float(i) + 0.5)
		_add_box(Vector3(wx, 1.07, FENCE_Z), Vector3(0.025, 1.80, 0.025), _mat_wire_strand, false, false)
	# Vehicle drop-bar housing + striped red/white arm across the vehicle lane.
	var lane_w: float = GATE_RIGHT - GATE_LEFT
	_add_box(Vector3(GATE_RIGHT + 0.22, 0.58, FENCE_Z), Vector3(0.32, 1.16, 0.34), _mat_steel_galv, true, true)
	const STRIPES: int = 8
	var seg_w: float = lane_w / float(STRIPES)
	for s: int in range(STRIPES):
		var sx: float = GATE_RIGHT - seg_w * (float(s) + 0.5)
		var bar_mat: StandardMaterial3D = _mat_rust if (s % 2 == 0) else _mat_white
		_add_box(Vector3(sx, 1.02, FENCE_Z), Vector3(seg_w, 0.09, 0.09), bar_mat, false, false)
	# Low stacked 4-row burlap sandbag wings flanking the gate (right wing clears drop-bar housing).
	_add_sandbag_wing(Vector3(PED_LEFT - 1.35, 0.0, FENCE_Z + 0.32), 2.55, 0.96, 0.65)
	_add_sandbag_wing(Vector3(GATE_RIGHT + 1.85, 0.0, FENCE_Z + 0.32), 2.65, 0.96, 0.65)


func _add_fence_run(start_p: Vector3, end_p: Vector3, post_h: float, out_len: float, out_tilt: float, out_dir: Vector3) -> void:
	var run_vec: Vector3 = end_p - start_p
	var total_len: float = run_vec.length()
	if total_len < 0.2:
		return
	var dir: Vector3 = run_vec / total_len
	var mid: Vector3 = (start_p + end_p) * 0.5
	var along_x: bool = absf(dir.x) > absf(dir.z)
	# Single invisible collision wall on layer 1 for the entire fence run.
	var col_size: Vector3 = Vector3(total_len, post_h, 0.14) if along_x else Vector3(0.14, post_h, total_len)
	_add_collider_only(Vector3(mid.x, post_h * 0.5, mid.z), col_size, Vector3.ZERO)
	# Concrete curb base + thin horizontal steel rails + wire strands (no alpha-cutout cost).
	var curb_sz: Vector3 = Vector3(total_len, 0.20, 0.20) if along_x else Vector3(0.20, 0.20, total_len)
	_add_box(Vector3(mid.x, 0.10, mid.z), curb_sz, _mat_apron, false, false)
	for ry: float in [0.18, 1.08, 2.04]:
		var rail_sz: Vector3 = Vector3(total_len, 0.045, 0.045) if along_x else Vector3(0.045, 0.045, total_len)
		_add_box(Vector3(mid.x, ry, mid.z), rail_sz, _mat_steel_galv, false, false)
	for wy: float in [0.58, 1.56]:
		var wire_sz: Vector3 = Vector3(total_len, 0.018, 0.018) if along_x else Vector3(0.018, 0.018, total_len)
		_add_box(Vector3(mid.x, wy, mid.z), wire_sz, _mat_wire_strand, false, false)
	# Top barbed-wire strands along the angled outrigger.
	for i: int in range(2):
		var t: float = 0.55 if i == 0 else 0.95
		var barb_pos: Vector3 = Vector3(mid.x, post_h + sin(out_tilt) * out_len * t, mid.z) + out_dir * (cos(out_tilt) * out_len * t)
		var barb_sz: Vector3 = Vector3(total_len, 0.016, 0.016) if along_x else Vector3(0.016, 0.016, total_len)
		_add_box(barb_pos, barb_sz, _mat_wire_strand, false, false)
	# Galvanized steel posts every ~3.8 m + batched angled Y-outrigger arm.
	var steps: int = maxi(1, int(ceilf(total_len / 3.8)))
	for i: int in range(steps + 1):
		var p: Vector3 = start_p.lerp(end_p, float(i) / float(steps))
		_add_box(Vector3(p.x, post_h * 0.5, p.z), Vector3(0.065, post_h, 0.065), _mat_steel_galv, false, false)
		var arm_center: Vector3 = Vector3(p.x, post_h + sin(out_tilt) * out_len * 0.5, p.z) + out_dir * (cos(out_tilt) * out_len * 0.5)
		var arm_sz: Vector3 = Vector3(0.045, 0.045, out_len) if along_x else Vector3(out_len, 0.045, 0.045)
		_add_box_rot(arm_center, arm_sz, _mat_steel_galv, Vector3(-out_tilt * out_dir.z, 0.0, out_tilt * out_dir.x), false, false)


func _add_fence_brace(top_p: Vector3, bot_p: Vector3) -> void:
	var vec: Vector3 = bot_p - top_p
	var length: float = vec.length()
	var mid: Vector3 = (top_p + bot_p) * 0.5
	var basis: Basis = Basis.looking_at(vec.normalized(), Vector3.UP)
	var xf: Transform3D = Transform3D(basis * Basis.from_scale(Vector3(0.048, 0.048, length)), mid)
	_queue_mesh(_unit_box, xf, _mat_steel_galv, false)


func _add_sandbag_wing(center: Vector3, width: float, height: float, depth: float) -> void:
	const ROWS: int = 4
	var row_h: float = height / float(ROWS)
	for r: int in range(ROWS):
		var y: float = row_h * (float(r) + 0.5)
		var cols: int = maxi(2, int(roundf(width / 0.52)))
		var bag_w: float = width / float(cols)
		var stagger: float = 0.14 if (r % 2 == 1) else 0.0
		for c: int in range(cols):
			var bx: float = center.x - width * 0.5 + bag_w * (float(c) + 0.5) + stagger * 0.35
			var bz: float = center.z + (0.04 if ((c + r) % 2 == 0) else -0.04)
			_add_box(Vector3(bx, y, bz), Vector3(bag_w * 0.94, row_h * 0.92, depth * (1.0 - float(r) * 0.06)), _mat_sandbag, r == 0, false)
	_add_collider_only(Vector3(center.x, height * 0.5, center.z), Vector3(width, height, depth), Vector3.ZERO)


func _build_range_lane() -> void:
	# Open-ended arched Shooting Tent at (-0.8, 0.0, 11.8); clear center walkway x in [-1.9, 1.3].
	var cx: float = -0.8
	var cz: float = 11.8
	for sx: float in [-4.8, 3.2]:
		for sz: float in [9.8, 11.8, 13.8]:
			_add_box(Vector3(sx, 1.28, sz), Vector3(0.14, 2.56, 0.14), _mat_steel, false, true)
	const SEGS: int = 6
	for i: int in range(SEGS):
		var u0: float = float(i) / float(SEGS)
		var u1: float = float(i + 1) / float(SEGS)
		var x0: float = lerpf(-5.0, 3.4, u0)
		var x1: float = lerpf(-5.0, 3.4, u1)
		var y0: float = 2.55 + sin(u0 * PI) * 0.95
		var y1: float = 2.55 + sin(u1 * PI) * 0.95
		var dx: float = x1 - x0
		var dy: float = y1 - y0
		var seg_w: float = sqrt(dx * dx + dy * dy) + 0.06
		var roll: float = atan2(dy, dx)
		_add_box_rot(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, cz), Vector3(seg_w, 0.10, 4.4), _mat_tent, Vector3(0.0, 0.0, roll), true, false)
	for rz: float in [9.8, 11.8, 13.8]:
		_add_box(Vector3(cx, 3.38, rz), Vector3(8.0, 0.10, 0.10), _mat_steel, false, false)
	# Sandbag shooting benches (0.95 m tall, mantleable) on left/right edges only.
	_add_box(Vector3(-3.2, 0.475, 11.8), Vector3(2.6, 0.95, 0.95), _mat_berm, false, true)
	_add_box(Vector3(2.2, 0.475, 11.8), Vector3(1.8, 0.95, 0.95), _mat_berm, false, true)

	# Tall dirt bullet backstop berm tucked against north fence at z ≈ -20.5.
	_add_box(Vector3(-2.0, 2.0, -21.2), Vector3(16.0, 4.0, 2.2), _mat_berm, true, true)
	_add_ramp(-2.0, -17.8, -20.1, 4.0, 16.0, 0.45, _mat_berm, true)

	# Tactical duck-under slide rack along west lane edge at (-7.8, 0.0, 4.5): 1.28 m clearance.
	_add_box(Vector3(-9.4, 1.02, 4.5), Vector3(0.32, 2.04, 0.44), _mat_steel, false, true)
	_add_box(Vector3(-6.2, 1.02, 4.5), Vector3(0.32, 2.04, 0.44), _mat_steel, false, true)
	_add_box(Vector3(-7.8, 1.66, 4.5), Vector3(3.60, 0.76, 0.90), _mat_steel, false, true)

	# Low sandbag cover wall in front of static target (1.2, 0.0, -11.0).
	_add_box(Vector3(1.2, 0.525, -9.8), Vector3(2.6, 1.05, 0.50), _mat_berm, true, true)
	# 2.0 m stacked ammo/supply container supporting elevated target at (3.8, 2.0, -14.2).
	_add_box(Vector3(3.8, 1.0, -14.2), Vector3(2.8, 2.0, 2.0), _mat_olive, true, true)
	_add_box(Vector3(3.8, 1.92, -14.2), Vector3(2.88, 0.16, 2.08), _mat_roof, false, false)


func _build_ops_zone() -> void:
	_build_solar_building(Vector3(-15.5, 0.0, -7.5), Vector3(6.8, 3.0, 8.2))
	_build_solar_building(Vector3(-15.5, 0.0, 3.8), Vector3(6.8, 3.0, 7.6))

	# AI / Comms Array at (-15.5, 0.0, -15.5): 13 m tapered mast + blinking red beacon.
	var base: Vector3 = Vector3(-15.5, 0.0, -15.5)
	_add_box(base + Vector3(0.0, 0.15, 0.0), Vector3(2.8, 0.30, 2.8), _mat_apron, false, true)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var tilt_x: float = sz * 0.048
			var tilt_z: float = -sx * 0.048
			_add_box_rot(base + Vector3(sx * 0.58, 6.8, sz * 0.58), Vector3(0.11, 13.1, 0.11), _mat_steel, Vector3(tilt_x, 0.0, tilt_z), false, false)
	for tier: int in range(4):
		var ty: float = 3.0 + float(tier) * 2.9
		var w: float = lerpf(1.56, 0.64, float(tier) / 3.0)
		_add_box(base + Vector3(0.0, ty, w * 0.5), Vector3(w, 0.08, 0.08), _mat_steel, false, false)
		_add_box(base + Vector3(0.0, ty, -w * 0.5), Vector3(w, 0.08, 0.08), _mat_steel, false, false)
		_add_box(base + Vector3(w * 0.5, ty, 0.0), Vector3(0.08, 0.08, w), _mat_steel, false, false)
		_add_box(base + Vector3(-w * 0.5, ty, 0.0), Vector3(0.08, 0.08, w), _mat_steel, false, false)
	_beacon_mesh = _add_dynamic_box(base + Vector3(0.0, 13.55, 0.0), Vector3(0.28, 0.28, 0.28), _mat_beacon)

	# White low-poly satellite dish on tripod at (-18.6, 0.0, -15.0).
	var dish_pos: Vector3 = Vector3(-18.6, 0.0, -15.0)
	for k: int in range(3):
		var a: float = TAU * float(k) / 3.0
		_add_box_rot(dish_pos + Vector3(cos(a) * 0.45, 0.90, sin(a) * 0.45), Vector3(0.09, 1.90, 0.09), _mat_steel, Vector3(sin(a) * 0.28, 0.0, -cos(a) * 0.28), false, false)
	_add_mesh(_cyl_dish, dish_pos + Vector3(0.0, 2.00, 0.0), _mat_white, Vector3(-0.62, 0.45, 0.0), false)

	# Olive-green AI uplink cabinet + 3 thin whip antennas at (-13.0, 0.0, -15.0).
	_add_box(Vector3(-13.0, 0.90, -15.0), Vector3(1.3, 1.80, 0.85), _mat_olive, false, true)
	for ax: float in [-0.38, 0.0, 0.38]:
		_add_box(Vector3(-13.0 + ax, 3.0, -15.0), Vector3(0.04, 2.40, 0.04), _mat_steel, false, false)

	# Jungle tent replacing the primitive field gear tent, facing east (+X).
	_place_glb("res://assets/models/jungle_tent.glb", Vector3(-21.5, 0.0, 19.0), 90.0, 3.2, true, true)


func _build_solar_building(origin: Vector3, sz: Vector3) -> void:
	var c: Vector3 = origin + Vector3(0.0, sz.y * 0.5, 0.0)
	_add_box(c, sz, _mat_tan, true, true)
	_add_box(origin + Vector3(0.0, sz.y + 0.10, 0.0), Vector3(sz.x + 0.16, 0.20, sz.z + 0.16), _mat_tan, false, false)
	# Tinted window strips proud of walls (no Z-fighting).
	_add_box(origin + Vector3(sz.x * 0.5 + 0.04, 1.95, -sz.z * 0.24), Vector3(0.08, 0.85, 2.8), _mat_glass, false, false)
	_add_box(origin + Vector3(sz.x * 0.5 + 0.04, 1.95, sz.z * 0.28), Vector3(0.08, 0.85, 2.4), _mat_glass, false, false)
	_add_box(origin + Vector3(0.0, 1.95, sz.z * 0.5 + 0.04), Vector3(3.8, 0.85, 0.08), _mat_glass, false, false)
	_add_box(origin + Vector3(0.0, 1.95, -sz.z * 0.5 - 0.04), Vector3(3.8, 0.85, 0.08), _mat_glass, false, false)
	# East entry stoop + overhead awning + side AC units.
	_add_box(origin + Vector3(sz.x * 0.5 + 0.80, 0.18, 0.2), Vector3(1.6, 0.36, 2.4), _mat_apron, false, true)
	_add_box(origin + Vector3(sz.x * 0.5 + 0.72, 2.62, 0.2), Vector3(1.45, 0.10, 2.5), _mat_roof, false, false)
	for az: float in [-2.4, 2.4]:
		_add_box(origin + Vector3(-sz.x * 0.5 - 0.32, 1.50, az), Vector3(0.64, 0.85, 1.1), _mat_steel, false, false)
	# Angled roof solar panel arrays (2 rows, cast_shadow = OFF).
	for sx: float in [-1.85, 1.85]:
		_add_box_rot(origin + Vector3(sx, sz.y + 0.56, 0.0), Vector3(2.8, 0.08, sz.z - 2.0), _mat_solar, Vector3(0.0, 0.0, -0.26), false, false)


func _build_helipad_and_chopper() -> void:
	# Walkable Twin-Rotor Transport Helicopter (Chinook silhouette) facing North (-Z).
	var cx: float = 13.5
	var cz: float = -5.0
	# Hollow walkable cargo bay: floor top = 0.72, clear height = 2.50, width = 3.2, length = 10.5.
	_add_box(Vector3(cx, 0.60, cz), Vector3(3.2, 0.24, 10.5), _mat_olive, true, true)
	_add_box(Vector3(cx - 1.51, 1.97, cz), Vector3(0.18, 2.50, 10.5), _mat_olive, true, true)
	_add_box(Vector3(cx + 1.51, 1.97, cz), Vector3(0.18, 2.50, 10.5), _mat_olive, true, true)
	_add_box(Vector3(cx, 3.31, cz), Vector3(3.2, 0.18, 10.5), _mat_olive, true, true)
	_add_box(Vector3(cx, 1.97, cz - 5.16), Vector3(3.2, 2.50, 0.18), _mat_olive, true, true)
	# Nose cockpit + dark windshield.
	_add_box(Vector3(cx, 1.48, cz - 6.20), Vector3(2.6, 1.96, 1.90), _mat_olive, true, true)
	_add_box_rot(Vector3(cx, 2.15, cz - 7.22), Vector3(2.2, 0.90, 0.16), _mat_glass, Vector3(-0.38, 0.0, 0.0), false, false)
	# Side sponsons + landing wheels.
	for sx: float in [-1.85, 1.85]:
		_add_box(Vector3(cx + sx, 0.88, cz - 0.8), Vector3(0.60, 0.64, 7.6), _mat_olive, false, true)
		for wz: float in [-3.4, 2.2]:
			_add_mesh(_cyl_wheel, Vector3(cx + sx * 0.96, 0.48, cz + wz), _mat_rubber, Vector3(0.0, 0.0, PI * 0.5), false)
	# Twin rotor pylons + flat overhead rotor blades (cast_shadow = OFF).
	for pz: float in [-5.1, 4.6]:
		_add_box(Vector3(cx, 3.92, cz + pz), Vector3(1.15, 1.16, 1.75), _mat_olive, true, false)
		for ry: float in [0.0, PI * 0.5]:
			_add_box_rot(Vector3(cx, 4.60, cz + pz), Vector3(11.4, 0.07, 0.36), _mat_steel, Vector3(0.0, ry + 0.32, 0.0), false, false)
	# Flush walkable open rear cargo ramp: (13.5, 0.0, 4.2) -> (13.5, 0.72, 0.25).
	_add_ramp(cx, 4.2, 0.25, 0.72, 2.84, 0.16, _mat_olive, true)

	# Stacked olive ammo crates + matte olive fuel drums (cast_shadow = OFF).
	for group_pos: Vector3 in [Vector3(6.4, 0.0, -9.8), Vector3(6.4, 0.0, 2.2)]:
		_add_box(group_pos + Vector3(0.0, 0.48, 0.0), Vector3(1.3, 0.96, 1.0), _mat_olive, false, true)
		_add_box(group_pos + Vector3(0.25, 1.24, 0.0), Vector3(0.85, 0.56, 0.80), _mat_olive, false, true)
		for dz: float in [-1.15, 1.15]:
			_add_mesh(_cyl_drum, group_pos + Vector3(-0.30, 0.47, dz), _mat_olive, Vector3.ZERO, false, true)


func _build_south_gate_and_trucks() -> void:
	# Guard booth positioned just inside the pedestrian gate & left sandbag wing.
	_add_box(Vector3(-5.0, 1.25, 21.5), Vector3(2.2, 2.5, 2.2), _mat_tan, true, true)
	_add_box(Vector3(-5.0, 2.58, 21.5), Vector3(2.55, 0.18, 2.55), _mat_roof, false, false)
	_add_box(Vector3(-3.86, 1.65, 21.5), Vector3(0.08, 0.80, 1.4), _mat_glass, false, false)

	# 2 armored trucks in west striped bays (facing North -Z).
	_build_armored_truck(Vector3(-15.5, 0.0, 18.2))
	_build_armored_truck(Vector3(-10.8, 0.0, 18.2))


func _build_armored_truck(pos: Vector3) -> void:
	_add_box(pos + Vector3(0.0, 0.90, 0.0), Vector3(2.30, 0.86, 4.90), _mat_tan, true, true)
	_add_box(pos + Vector3(0.0, 1.72, 0.35), Vector3(2.12, 0.82, 2.55), _mat_tan, true, true)
	_add_box_rot(pos + Vector3(0.0, 1.72, -0.96), Vector3(1.88, 0.62, 0.10), _mat_glass, Vector3(-0.24, 0.0, 0.0), false, false)
	_add_box(pos + Vector3(0.0, 1.72, 0.35), Vector3(2.18, 0.44, 1.85), _mat_glass, false, false)
	_add_box(pos + Vector3(0.0, 2.34, 0.25), Vector3(0.76, 0.42, 0.76), _mat_olive, false, false)
	_add_box(pos + Vector3(0.0, 2.38, -0.45), Vector3(0.10, 0.10, 0.95), _mat_steel, false, false)
	for wx: float in [-1.18, 1.18]:
		for wz: float in [-1.62, 1.62]:
			_add_mesh(_cyl_wheel, pos + Vector3(wx, 0.48, wz), _mat_rubber, Vector3(0.0, 0.0, PI * 0.5), false)


func _build_watchtower() -> void:
	_place_glb("res://assets/models/watch_tower_remastered_wide.glb", Vector3(24.5, 0.0, 24.0), 0.0, 6.2, true, true)


func _build_glb_props() -> void:
	_place_glb("res://assets/models/military_cooler.glb", Vector3(-4.8, 0.0, 16.5), 0.0, 0.6, false, false)
	_place_glb("res://assets/models/simple_military_box.glb", Vector3(10.5, 0.0, 4.0), 0.0, 0.75, false, true)
	_place_glb("res://assets/models/simple_military_box.glb", Vector3(-14.5, 0.0, 17.5), 0.0, 0.75, false, true)
	_place_glb("res://assets/models/standard_firing_target.glb", Vector3(2.5, 0.0, -24.5), 0.0, 1.6, false, false)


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

	add_child(instance)

	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(instance, meshes)
	var shadow_mode: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	for mi: MeshInstance3D in meshes:
		mi.cast_shadow = shadow_mode

	var local_bounds: AABB = _compute_local_aabb(instance, instance, Transform3D.IDENTITY, false, AABB())
	var has_bounds: bool = local_bounds.size.length_squared() > 0.000001
	var scale_factor: float = 1.0
	if has_bounds and target_height > 0.001 and local_bounds.size.y > 0.001:
		scale_factor = target_height / local_bounds.size.y

	instance.scale = Vector3.ONE * scale_factor
	instance.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)

	if has_bounds:
		var xf_basis: Basis = Basis.from_euler(Vector3(0.0, deg_to_rad(yaw_deg), 0.0)) * Basis.from_scale(Vector3.ONE * scale_factor)
		var world_bounds: AABB = _transform_aabb(local_bounds, xf_basis)
		instance.position = Vector3(pos.x, pos.y - world_bounds.position.y, pos.z)
		if add_box_collider and _static_world != null:
			_add_collider_only(instance.position + world_bounds.get_center(), world_bounds.size, Vector3.ZERO)
	else:
		instance.position = pos

	return instance


func _collect_mesh_instances(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_mesh_instances(child, out)


func _compute_local_aabb(node: Node, root: Node, parent_xf: Transform3D, has_any: bool, acc: AABB) -> AABB:
	var cur_xf: Transform3D = parent_xf
	if node != root and node is Node3D:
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
		var child_acc: AABB = _compute_local_aabb(child, root, cur_xf, has_any, acc)
		if child_acc.size.length_squared() > 0.000001:
			acc = child_acc
			has_any = true
	return acc


func _transform_aabb(aabb: AABB, basis: Basis) -> AABB:
	return _transform_aabb_full(aabb, Transform3D(basis, Vector3.ZERO))


func _transform_aabb_full(aabb: AABB, xf: Transform3D) -> AABB:
	var first: Vector3 = xf * aabb.position
	var out: AABB = AABB(first, Vector3.ZERO)
	for i: int in range(1, 8):
		out = out.expand(xf * aabb.get_endpoint(i))
	return out


func _build_plains_vegetation() -> void:
	# 8 flat-topped acacia trees strictly outside fence (26–52 m), seated on rolling terrain height.
	var trees: Array[Vector3] = [
		Vector3(-30.0, 0.0, -18.0), Vector3(-34.0, 0.0, 6.0),
		Vector3(-28.0, 0.0, 30.0), Vector3(30.0, 0.0, -14.0),
		Vector3(36.0, 0.0, 10.0), Vector3(29.0, 0.0, 32.0),
		Vector3(-12.0, 0.0, -36.0), Vector3(18.0, 0.0, -38.0),
	]
	for p_raw: Vector3 in trees:
		var p: Vector3 = Vector3(p_raw.x, _sample_hill_y(p_raw.x, p_raw.z), p_raw.z)
		_add_box_rot(p + Vector3(0.18, 2.3, 0.0), Vector3(0.42, 4.8, 0.42), _mat_berm, Vector3(0.06, 0.0, -0.09), false, false)
		_add_box(p + Vector3(0.35, 4.7, 0.15), Vector3(6.8, 0.65, 5.2), _mat_foliage, false, false)
		_add_box(p + Vector3(-1.4, 5.25, -0.8), Vector3(4.2, 0.50, 3.4), _mat_foliage, false, false)

	# 14 low dry scrub bush clusters outside fence (25–48 m), seated flush on rolling terrain height.
	var shrubs: Array[Vector3] = [
		Vector3(-25.0, 0.0, -10.0), Vector3(-29.0, 0.0, 16.0), Vector3(-20.0, 0.0, 30.0),
		Vector3(-9.0, 0.0, 32.0), Vector3(10.0, 0.0, 30.0), Vector3(25.0, 0.0, 26.0),
		Vector3(28.0, 0.0, 2.0), Vector3(27.0, 0.0, -24.0), Vector3(12.0, 0.0, -30.0),
		Vector3(-4.0, 0.0, -29.0), Vector3(-25.0, 0.0, -26.0), Vector3(-42.0, 0.0, -8.0),
		Vector3(40.0, 0.0, -24.0), Vector3(44.0, 0.0, 18.0),
	]
	for idx: int in range(shrubs.size()):
		var p_raw: Vector3 = shrubs[idx]
		var p: Vector3 = Vector3(p_raw.x, _sample_hill_y(p_raw.x, p_raw.z), p_raw.z)
		var mat_b: StandardMaterial3D = _mat_foliage if (idx % 3 != 0) else _mat_berm
		_add_box(p + Vector3(0.0, 0.42, 0.0), Vector3(1.8, 0.84, 1.5), mat_b, false, false)
		_add_box(p + Vector3(0.85, 0.30, 0.45), Vector3(1.1, 0.60, 1.0), _mat_foliage, false, false)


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
		var rl: float = radii_l[i]
		var ru: float = radii_u[i]
		lower.append(Vector3(cos(a) * rl, 0.0, sin(a) * rl))
		upper.append(Vector3(cos(a + 0.22) * ru, heights_u[i], sin(a + 0.22) * ru))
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
	var up_n: Vector3 = Vector3.UP
	for k: int in range(3):
		var ang: float = PI * float(k) / 3.0
		var b: Basis = Basis(Vector3.UP, ang)
		for blade: Array in [[-0.14, 0.36, -0.26, 0.08], [0.0, 0.48, 0.02, 0.09], [0.14, 0.34, 0.25, 0.075]]:
			var bx: float = float(blade[0])
			var h: float = float(blade[1])
			var lean: float = float(blade[2])
			var hw: float = float(blade[3])
			var p0: Vector3 = b * Vector3(bx - hw, 0.0, 0.0)
			var p1: Vector3 = b * Vector3(bx + hw, 0.0, 0.0)
			var tip: Vector3 = b * Vector3(bx + lean, h, lean * 0.18)
			st.set_normal(up_n)
			st.add_vertex(p0)
			st.set_normal(up_n)
			st.add_vertex(p1)
			st.set_normal(up_n)
			st.add_vertex(tip)
	return st.commit()


func _add_rock(pos: Vector3, scale_v: Vector3, yaw: float, dark: bool, _cast_shadow: bool) -> void:
	var gy: float = _sample_hill_y(pos.x, pos.z)
	var seated: Vector3 = Vector3(pos.x, gy - 0.10, pos.z)
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw).scaled(scale_v), seated)
	if dark:
		_rock_dark_xfs.append(xf)
	else:
		_rock_light_xfs.append(xf)
	# Collision rule: only boulders taller than 1.2 m receive a simple BoxShape3D collider.
	if scale_v.y * 1.05 > 1.2:
		var col_sz: Vector3 = Vector3(scale_v.x * 1.55, scale_v.y * 0.95, scale_v.z * 1.55)
		_add_collider_only(Vector3(pos.x, gy + col_sz.y * 0.5, pos.z), col_sz, Vector3(0.0, yaw, 0.0))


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


func _add_rock_cluster(center: Vector3, base_scale: float, count: int, seed_ang: float, with_grass: bool, allow_shadow: bool) -> void:
	for i: int in range(count):
		var a: float = seed_ang + float(i) * 2.15
		var dist: float = 0.0 if i == 0 else (base_scale * (0.95 + float(i % 3) * 0.35))
		var sc: float = base_scale * (1.0 if i == 0 else (0.48 + 0.22 * float((i + 1) % 3)))
		var sv: Vector3 = Vector3(sc * (1.0 + 0.18 * sin(a)), sc * (0.58 + 0.20 * cos(a * 1.7)), sc * (0.92 + 0.15 * cos(a)))
		var p: Vector3 = center + Vector3(cos(a) * dist, 0.0, sin(a) * dist)
		_add_rock(p, sv, a * 0.7, (i % 2 == 1), allow_shadow and i == 0 and sv.y > 0.45)
	if with_grass:
		for g: int in range(3 + (count % 2)):
			var ga: float = seed_ang + 0.8 + float(g) * 1.95
			var gd: float = base_scale * (1.02 + 0.32 * float(g))
			_add_grass_tuft(center + Vector3(cos(ga) * gd, 0.0, sin(ga) * gd), clampf(0.82 + base_scale * 0.24, 0.82, 1.55), ga)


func _build_rocks_and_grass() -> void:
	_rock_light_xfs.clear()
	_rock_dark_xfs.clear()
	_grass_xfs.clear()

	# South Gate & Sandbags (z = 23..24, clear of pedestrian gate x = -4.6..-3.5) + road rut edges.
	_add_rock_cluster(Vector3(-7.6, 0.0, 23.6), 0.40, 4, 0.4, true, false)
	_add_rock_cluster(Vector3(-8.4, 0.0, 24.1), 0.26, 3, 1.3, true, false)
	_add_rock_cluster(Vector3(5.8, 0.0, 23.5), 0.42, 4, 2.2, true, false)
	_add_rock_cluster(Vector3(8.5, 0.0, 23.4), 0.32, 3, 0.9, true, false)
	for rz: float in [25.5, 28.5, 32.0, 36.0, 41.0, 46.5]:
		var rc: float = _sample_road_center_x(rz)
		_add_grass_tuft(Vector3(rc - 3.9 - fmod(rz, 1.4), 0.0, rz), 1.0 + fmod(rz, 0.35), rz * 0.5)
		_add_grass_tuft(Vector3(rc + 3.8 + fmod(rz, 1.2), 0.0, rz + 0.9), 0.95 + fmod(rz, 0.30), rz * 0.8)
		_add_rock(Vector3(rc - 3.2 + fmod(rz, 0.8), 0.0, rz + 0.3), Vector3(0.20, 0.12, 0.18), rz, fmod(rz, 2.0) < 1.0, false)
		_add_rock(Vector3(rc + 3.0 - fmod(rz, 0.7), 0.0, rz - 0.5), Vector3(0.18, 0.11, 0.22), rz * 1.3, fmod(rz, 2.0) >= 1.0, false)

	# Fence Line Anchors (2-3 irregular clusters per side hugging ±22/±23 perimeter posts).
	var fence_clusters: Array[Array] = [
		[Vector3(-23.0, 0.0, -15.5), 0.44, 3, 0.5],
		[Vector3(-22.9, 0.0, -1.0), 0.38, 3, 1.9],
		[Vector3(-23.1, 0.0, 14.5), 0.42, 3, 2.7],
		[Vector3(23.0, 0.0, -16.0), 0.44, 3, 1.1],
		[Vector3(23.2, 0.0, 1.5), 0.40, 3, 2.4],
		[Vector3(22.9, 0.0, 15.0), 0.46, 3, 0.3],
		[Vector3(-14.5, 0.0, -24.1), 0.48, 3, 0.8],
		[Vector3(3.5, 0.0, -24.0), 0.42, 3, 2.1],
		[Vector3(16.0, 0.0, -24.2), 0.46, 3, 1.4],
		[Vector3(-16.0, 0.0, 24.1), 0.40, 3, 0.6],
		[Vector3(14.5, 0.0, 24.0), 0.44, 3, 2.9],
	]
	for cfg: Array in fence_clusters:
		_add_rock_cluster(cfg[0] as Vector3, float(cfg[1]), int(cfg[2]), float(cfg[3]), true, false)

	# Outer flanks of the dirt bullet backstop berm (sightlines kept clean).
	_add_rock_cluster(Vector3(-10.8, 0.0, -21.2), 0.42, 3, 0.2, true, false)
	_add_rock_cluster(Vector3(6.8, 0.0, -21.2), 0.46, 3, 1.6, true, false)
	for gx: float in [-8.5, -4.0, 1.0, 4.8]:
		_add_grass_tuft(Vector3(gx, 0.0, -22.5), 1.0, gx * 0.4)

	# Scattered small surface pebbles near gate mouth & gravel apron border (visual-only).
	for pi: int in range(36):
		var a: float = float(pi) * 2.39996
		var pr: float = 2.6 + float(pi % 7) * 1.15
		var px: float = 0.5 + cos(a) * pr
		var pz: float = 26.5 + sin(a) * (pr * 0.68)
		var ps: float = 0.09 + float(pi % 4) * 0.035
		_add_rock(Vector3(px, 0.0, pz), Vector3(ps * 1.2, ps * 0.55, ps), a, (pi % 3 == 0), false)

	# Ridge / Hill Base boulder clusters + closer 24-55 m bluff outcrop behind camp ops (-Z/-X).
	var ridge_clusters: Array[Array] = [
		[Vector3(-26.0, 0.0, -34.0), 2.10, 4, 0.3],
		[Vector3(-14.0, 0.0, -37.0), 2.40, 5, 1.1],
		[Vector3(-3.0, 0.0, -40.0), 2.05, 4, 2.2],
		[Vector3(-20.0, 0.0, -44.0), 1.85, 4, 0.7],
		[Vector3(8.0, 0.0, -46.0), 2.10, 5, 1.9],
		[Vector3(24.0, 0.0, -42.0), 1.75, 4, 2.6],
		[Vector3(38.0, 0.0, -16.0), 1.95, 4, 0.4],
		[Vector3(44.0, 0.0, 8.0), 1.80, 4, 1.5],
		[Vector3(36.0, 0.0, 28.0), 1.65, 3, 2.8],
		[Vector3(-40.0, 0.0, -14.0), 1.90, 4, 1.2],
		[Vector3(-35.0, 0.0, 26.0), 1.70, 3, 0.9],
	]
	for rcfg: Array in ridge_clusters:
		_add_rock_cluster(rcfg[0] as Vector3, float(rcfg[1]), int(rcfg[2]), float(rcfg[3]), true, false)

	# Commit instanced rocks & dry straw grass tufts as 3 frustum-culled MultiMesh draw calls.
	_commit_multimesh(_rock_mesh, _mat_rock_light, _rock_light_xfs)
	_commit_multimesh(_rock_mesh, _mat_rock_dark, _rock_dark_xfs)
	_commit_multimesh(_grass_mesh, _mat_grass, _grass_xfs)
	_rock_light_xfs.clear()
	_rock_dark_xfs.clear()
	_grass_xfs.clear()


func _build_range_tracks() -> void:
	for cfg: Array in [[Vector3(-3.2, 0.0, 2.5), 1.8], [Vector3(-2.0, 0.0, -4.0), 2.6], [Vector3(-4.8, 0.0, -13.5), 2.4]]:
		var pos: Vector3 = cfg[0] as Vector3
		var r_m: float = float(cfg[1])
		_add_stripe(Vector3(pos.x, STRIPE_CENTER_Y, pos.z), Vector3(r_m * 2.0 + 0.7, STRIPE_THICKNESS, 0.16), _mat_steel)


func _build_range_targets() -> void:
	var statics: Array[Vector3] = [
		Vector3(-3.2, 0.0, 5.5), Vector3(2.2, 0.0, 0.5), Vector3(-5.0, 0.0, -6.5),
		Vector3(1.2, 0.0, -11.0), Vector3(-2.2, 0.0, -16.0), Vector3(3.8, 2.0, -14.2),
	]
	for pos: Vector3 in statics:
		var target: Node3D = RangeTargetScript.new()
		target.position = pos
		add_child(target)

	var movers: Array[Array] = [
		[Vector3(-3.2, 0.0, 2.5), 1.8, 1.1, 0.0, false],
		[Vector3(-2.0, 0.0, -4.0), 2.6, 1.45, 1.1, false],
		[Vector3(-4.8, 0.0, -13.5), 2.4, 1.75, 2.2, true],
	]
	for cfg: Array in movers:
		var mover: Node3D = RangeTargetScript.new()
		mover.position = cfg[0] as Vector3
		add_child(mover)
		mover.call("configure_motion", Vector3.RIGHT, float(cfg[1]), float(cfg[2]), float(cfg[3]))
		if bool(cfg[4]):
			mover.call("configure_absorber", true, 100.0, 0.14)
			mover.connect("absorption_changed", Callable(self, "_on_target_absorption_changed"))
			mover.connect("bullseye_hit", Callable(self, "_on_target_bullseye_hit"))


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
	var warm_pos: Vector3 = Vector3(0.0, 1.4, 12.5)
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


func _add_pad(center: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	_add_box(center, size, mat, false, false)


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


func _add_ramp(x: float, z_start: float, z_end: float, rise: float, width: float, thickness: float, mat: StandardMaterial3D, cast_shadow: bool = true) -> void:
	var run: float = z_start - z_end
	var pitch: float = atan2(rise, absf(run)) * (1.0 if run >= 0.0 else -1.0)
	var abs_p: float = absf(pitch)
	var sgn: float = 1.0 if run >= 0.0 else -1.0
	var center: Vector3 = Vector3(x, (rise * 0.5) - (thickness * 0.5) * cos(abs_p), ((z_start + z_end) * 0.5) - (thickness * 0.5) * sin(abs_p) * sgn)
	_add_box_rot(center, Vector3(width, thickness, sqrt(rise * rise + run * run)), mat, Vector3(pitch, 0.0, 0.0), cast_shadow, true)


func _spawn_player_and_controls() -> void:
	_player = PlayerControllerScript.new()
	_player.position = Vector3(0.0, 0.05, 16.5)
	add_child(_player)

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
