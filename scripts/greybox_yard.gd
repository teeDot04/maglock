extends Node3D

const PlayerControllerScript: GDScript = preload("res://scripts/player_controller.gd")
const TouchControlsScript: GDScript = preload("res://scripts/touch_controls.gd")
const UpdateCheckerScript: GDScript = preload("res://scripts/update_checker.gd")

# Shared neutral matte materials (~6 materials total for an honest 60 FPS Mobile baseline).
var _mat_floor: StandardMaterial3D
var _mat_wall: StandardMaterial3D
var _mat_mantle: StandardMaterial3D
var _mat_slide: StandardMaterial3D
var _mat_ramp: StandardMaterial3D
var _mat_marker: StandardMaterial3D

var _env: Environment
var _sun: DirectionalLight3D
var _player: CharacterBody3D
var _hud_stats: Label
var _hud_weapon: Label
var _btn_shd: Button
var _btn_res: Button
var _btn_sky: Button
var _btn_aa: Button
var _shd_mode: int = 0
var _res_mode: int = 0
var _sky_on: bool = true
var _aa_on: bool = false
var _update_btn: Button
var _update_url: String = ""
var _update_checker: Node
var _hud_timer: float = 0.0
var _stance_label: String = "IDLE"


func _ready() -> void:
	RenderingServer.directional_shadow_atlas_set_size(1024, true)
	_init_materials()
	_build_lighting_and_sky()
	_build_greybox_geometry()
	_spawn_player_and_controls()
	_build_hud()
	_setup_update_checker()


func _process(delta: float) -> void:
	_hud_timer += delta
	if _hud_timer >= 0.25:
		_hud_timer = 0.0
		_refresh_stats_label()


func _init_materials() -> void:
	_mat_floor = _make_matte(Color(0.32, 0.34, 0.35), 0.94)
	_mat_wall = _make_matte(Color(0.55, 0.56, 0.54), 0.90)
	# Subtle amber band on mantle-height obstacles so ledge metrics read clearly while testing.
	_mat_mantle = _make_matte(Color(0.76, 0.56, 0.24), 0.85)
	# Muted slate-blue on low knee-slide beams and overhead tunnels.
	_mat_slide = _make_matte(Color(0.30, 0.46, 0.58), 0.86)
	_mat_ramp = _make_matte(Color(0.42, 0.43, 0.40), 0.88)
	_mat_marker = _make_matte(Color(0.78, 0.78, 0.74), 0.92)


func _make_matte(col: Color, rough: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.metallic = 0.0
	return mat


func _build_lighting_and_sky() -> void:
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.26, 0.39, 0.54)
	sky_mat.sky_horizon_color = Color(0.74, 0.74, 0.72)
	sky_mat.ground_horizon_color = Color(0.52, 0.50, 0.46)
	sky_mat.ground_bottom_color = Color(0.28, 0.27, 0.25)

	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.background_color = Color(0.46, 0.56, 0.66)
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.85
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES

	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	# Single PSSM 2-split directional sun tuned for Mobile Vulkan 1.1 budgets.
	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.92, 0.82)
	_sun.light_energy = 1.65
	_sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 55.0
	add_child(_sun)


func _build_greybox_geometry() -> void:
	# 64m x 64m flat yard floor (top face sits at y = 0.0).
	_add_box(Vector3(0.0, -0.5, 0.0), Vector3(64.0, 1.0, 64.0), _mat_floor, false)

	# Perimeter walls (3.6m high).
	_add_box(Vector3(0.0, 1.8, -32.0), Vector3(64.0, 3.6, 1.0), _mat_wall)
	_add_box(Vector3(0.0, 1.8, 32.0), Vector3(64.0, 3.6, 1.0), _mat_wall)
	_add_box(Vector3(-32.0, 1.8, 0.0), Vector3(1.0, 3.6, 64.0), _mat_wall)
	_add_box(Vector3(32.0, 1.8, 0.0), Vector3(1.0, 3.6, 64.0), _mat_wall)

	# --- Lane 1 (Center-North): Stepped mantle test walls (0.7m, 1.0m, 1.25m, 1.45m) ---
	_add_box(Vector3(-4.5, 0.35, 11.0), Vector3(3.6, 0.70, 0.65), _mat_mantle)
	_add_box(Vector3(0.0, 0.50, 9.5), Vector3(3.6, 1.00, 0.65), _mat_mantle)
	_add_box(Vector3(4.5, 0.625, 8.0), Vector3(3.6, 1.25, 0.65), _mat_mantle)
	_add_box(Vector3(0.0, 0.725, 2.5), Vector3(4.2, 1.45, 0.90), _mat_mantle)
	# Non-mantle tall wall check (2.4m high — auto-mantle must reject this).
	_add_box(Vector3(7.5, 1.20, 2.0), Vector3(3.2, 2.40, 0.80), _mat_wall)

	# --- Lane 2 (West): Knee-slide low beams & crouch tunnel (1.28m clearance) ---
	# Pair 1: single slide barrier bar (slightly wider than piers to prevent Z-fighting).
	_add_box(Vector3(-12.5, 1.20, 8.0), Vector3(0.6, 2.40, 0.6), _mat_wall)
	_add_box(Vector3(-7.5, 1.20, 8.0), Vector3(0.6, 2.40, 0.6), _mat_wall)
	_add_box(Vector3(-10.0, 1.78, 8.0), Vector3(5.66, 1.00, 0.90), _mat_slide)
	# Pair 2: longer low tunnel (slightly proud on X/Z to prevent Z-fighting).
	_add_box(Vector3(-12.5, 1.20, -2.5), Vector3(0.6, 2.40, 5.5), _mat_wall)
	_add_box(Vector3(-7.5, 1.20, -2.5), Vector3(0.6, 2.40, 5.5), _mat_wall)
	_add_box(Vector3(-10.0, 1.66, -2.5), Vector3(5.66, 0.76, 5.56), _mat_slide)

	# --- Lane 3 (East): Ramp + elevated deck (2.4m high) + jump-down cover ---
	_add_ramp(12.0, 9.0, 1.0, 2.40, 3.6, 0.30, _mat_ramp)
	_add_box(Vector3(12.0, 1.20, -3.0), Vector3(8.0, 2.40, 8.0), _mat_wall)
	# Low parapet on West edge of deck to vault/peek over.
	_add_box(Vector3(8.25, 2.85, -3.0), Vector3(0.50, 0.90, 5.6), _mat_mantle)
	# Stepped crate blocks alongside the deck so player can climb up directly too.
	_add_box(Vector3(18.0, 0.55, -2.0), Vector3(2.8, 1.10, 2.8), _mat_mantle)
	_add_box(Vector3(18.0, 1.10, -5.2), Vector3(2.8, 2.20, 2.8), _mat_mantle)

	# --- Neutral real-world-proportioned flanking blocks (car / container footprints) ---
	_add_box(Vector3(-20.0, 1.30, 6.0), Vector3(2.5, 2.60, 6.0), _mat_wall)
	_add_box(Vector3(-20.0, 1.30, -10.0), Vector3(6.0, 2.60, 2.5), _mat_wall)
	_add_box(Vector3(21.0, 1.30, 8.0), Vector3(2.5, 2.60, 6.0), _mat_wall)
	_add_box(Vector3(0.0, 0.65, -14.0), Vector3(4.5, 1.30, 1.8), _mat_mantle)
	_add_box(Vector3(-4.0, 0.55, -19.0), Vector3(2.0, 1.10, 4.4), _mat_mantle)
	_add_box(Vector3(6.0, 0.95, -21.0), Vector3(6.0, 1.90, 2.4), _mat_wall)

	# --- Sightline distance strips (every 10m from spawn at z = 22) ---
	for dist: int in [10, 20, 30, 40, 50]:
		var z_pos: float = 22.0 - float(dist)
		if z_pos > -31.0:
			_add_box(Vector3(0.0, 0.015, z_pos), Vector3(12.0, 0.03, 0.18), _mat_marker, false, false)


func _add_box(center: Vector3, size: Vector3, mat: StandardMaterial3D, cast_shadow: bool = true, collide: bool = true) -> void:
	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	var box_mesh: BoxMesh = BoxMesh.new()
	box_mesh.size = size
	mesh_inst.mesh = box_mesh
	mesh_inst.material_override = mat
	mesh_inst.position = center
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_inst)

	if collide:
		var body: StaticBody3D = StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = center
		var col: CollisionShape3D = CollisionShape3D.new()
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		add_child(body)


# Builds a flush sloped ramp rising from y=0 at z_start to y=rise at z_end (z_end < z_start).
func _add_ramp(x: float, z_start: float, z_end: float, rise: float, width: float, thickness: float, mat: StandardMaterial3D) -> void:
	var run: float = absf(z_start - z_end)
	var hyp: float = sqrt(rise * rise + run * run)
	var pitch: float = atan2(rise, run)
	var center: Vector3 = Vector3(
		x,
		(rise * 0.5) - (thickness * 0.5) * cos(pitch),
		((z_start + z_end) * 0.5) - (thickness * 0.5) * sin(pitch)
	)
	var size: Vector3 = Vector3(width, thickness, hyp)

	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	var box_mesh: BoxMesh = BoxMesh.new()
	box_mesh.size = size
	mesh_inst.mesh = box_mesh
	mesh_inst.material_override = mat
	mesh_inst.position = center
	mesh_inst.rotation.x = pitch
	add_child(mesh_inst)

	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	body.rotation.x = pitch
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)


func _spawn_player_and_controls() -> void:
	_player = PlayerControllerScript.new()
	_player.position = Vector3(0.0, 0.05, 22.0)
	add_child(_player)

	var ui_layer: CanvasLayer = CanvasLayer.new()
	ui_layer.layer = 10
	add_child(ui_layer)

	var touch_ui: Control = TouchControlsScript.new()
	ui_layer.add_child(touch_ui)

	# Wire touch controls directly into player controller (decoupled via signals).
	touch_ui.connect("move_updated", Callable(_player, "set_touch_move"))
	touch_ui.connect("look_dragged", Callable(_player, "add_touch_look"))
	touch_ui.connect("fire_changed", Callable(_player, "set_touch_firing"))
	touch_ui.connect("hip_fire_changed", Callable(_player, "set_touch_hip_firing"))
	touch_ui.connect("jump_pressed", Callable(_player, "trigger_jump_or_mantle"))
	touch_ui.connect("crouch_pressed", Callable(_player, "trigger_crouch_or_slide"))
	touch_ui.connect("prone_pressed", Callable(_player, "trigger_prone_or_dive"))
	touch_ui.connect("ads_toggled", Callable(_player, "toggle_ads"))
	touch_ui.connect("reload_pressed", Callable(_player, "trigger_reload"))

	_player.connect("weapon_state_changed", Callable(touch_ui, "set_weapon_visuals"))
	_player.connect("stance_changed", Callable(touch_ui, "set_stance_visual"))
	_player.connect("reticle_updated", Callable(touch_ui, "set_reticle_state"))
	_player.connect("stance_changed", Callable(self, "_on_stance_changed"))
	_player.connect("weapon_state_changed", Callable(self, "_on_weapon_state_changed"))


func _build_hud() -> void:
	var hud_layer: CanvasLayer = CanvasLayer.new()
	hud_layer.layer = 20
	add_child(hud_layer)

	# Top-left FPS / frame time / CPU / refresh rate / speed / stance telemetry.
	_hud_stats = Label.new()
	_hud_stats.position = Vector2(18.0, 10.0)
	_hud_stats.add_theme_font_size_override("font_size", 13)
	_hud_stats.add_theme_color_override("font_color", Color(0.95, 0.96, 0.94))
	_hud_stats.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	_hud_stats.add_theme_constant_override("shadow_offset_x", 1)
	_hud_stats.add_theme_constant_override("shadow_offset_y", 1)
	hud_layer.add_child(_hud_stats)

	# Compact 4-button GPU profiler toggle row under _hud_stats (inside TOP_HUD_GUARD_Y = 96.0).
	var dbg_row: HBoxContainer = HBoxContainer.new()
	dbg_row.position = Vector2(18.0, 38.0)
	dbg_row.add_theme_constant_override("separation", 6)
	hud_layer.add_child(dbg_row)

	_btn_shd = _make_profiler_btn("SHD: 2S")
	_btn_shd.pressed.connect(_on_cycle_shadows)
	dbg_row.add_child(_btn_shd)

	_btn_res = _make_profiler_btn("RES: 1.0")
	_btn_res.pressed.connect(_on_cycle_res)
	dbg_row.add_child(_btn_res)

	_btn_sky = _make_profiler_btn("SKY: ON")
	_btn_sky.pressed.connect(_on_toggle_sky)
	dbg_row.add_child(_btn_sky)

	_btn_aa = _make_profiler_btn("AA: OFF")
	_btn_aa.pressed.connect(_on_toggle_aa)
	dbg_row.add_child(_btn_aa)

	# Top-right stubbed weapon readout.
	_hud_weapon = Label.new()
	_hud_weapon.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hud_weapon.offset_left = -210.0
	_hud_weapon.offset_right = -18.0
	_hud_weapon.offset_top = 12.0
	_hud_weapon.offset_bottom = 44.0
	_hud_weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_weapon.add_theme_font_size_override("font_size", 14)
	_hud_weapon.add_theme_color_override("font_color", Color(0.96, 0.68, 0.14))
	_hud_weapon.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	_hud_weapon.add_theme_constant_override("shadow_offset_x", 1)
	_hud_weapon.add_theme_constant_override("shadow_offset_y", 1)
	hud_layer.add_child(_hud_weapon)

	# Hidden update pill shown only when version.json reports a newer CI build.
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
	_on_weapon_state_changed(30, 120, false, false)


func _setup_update_checker() -> void:
	_update_checker = UpdateCheckerScript.new()
	add_child(_update_checker)
	_update_checker.connect("update_available", Callable(self, "_on_update_available"))
	# Brief delay so first rendered frame isn't competing with the HTTP request.
	var timer: SceneTreeTimer = get_tree().create_timer(1.5)
	timer.timeout.connect(_run_update_check)


func _run_update_check() -> void:
	if _update_checker != null:
		_update_checker.call("check_for_updates")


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
	if _hud_weapon == null:
		return
	var suffix: String = "  [RELOAD]" if reloading else ("  [ADS]" if ads_active else "")
	_hud_weapon.text = "STUB  %02d / %03d%s" % [mag, reserve, suffix]


func _make_profiler_btn(label_text: String) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(68.0, 32.0)
	btn.add_theme_font_size_override("font_size", 11)
	return btn


func _on_cycle_shadows() -> void:
	_shd_mode = (_shd_mode + 1) % 3
	if _sun == null:
		return
	match _shd_mode:
		0:
			_sun.shadow_enabled = true
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			_btn_shd.text = "SHD: 2S"
		1:
			_sun.shadow_enabled = true
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			_btn_shd.text = "SHD: ORT"
		_:
			_sun.shadow_enabled = false
			_btn_shd.text = "SHD: OFF"


func _on_cycle_res() -> void:
	_res_mode = (_res_mode + 1) % 3
	var vp: Viewport = get_viewport()
	match _res_mode:
		0:
			vp.scaling_3d_scale = 1.0
			_btn_res.text = "RES: 1.0"
		1:
			vp.scaling_3d_scale = 0.85
			_btn_res.text = "RES: .85"
		_:
			vp.scaling_3d_scale = 0.75
			_btn_res.text = "RES: .75"


func _on_toggle_sky() -> void:
	_sky_on = not _sky_on
	if _env == null:
		return
	_env.background_mode = Environment.BG_SKY if _sky_on else Environment.BG_COLOR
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
	var cpu_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var hz: float = DisplayServer.screen_get_refresh_rate()
	var hz_str: String = ("%dHz" % roundi(hz)) if hz > 0.0 else "?Hz"
	var vel: Vector3 = _player.velocity
	var spd: float = Vector2(vel.x, vel.z).length()
	_hud_stats.text = "%d FPS (%.1f ms) | CPU %.1f ms | %s | %s %.1f m/s" % [fps, ms, cpu_ms, hz_str, _stance_label, spd]
