extends Node3D

const PlayerControllerScript: GDScript = preload("res://scripts/player_controller.gd")
const TouchControlsScript: GDScript = preload("res://scripts/touch_controls.gd")
const UpdateCheckerScript: GDScript = preload("res://scripts/update_checker.gd")
const RangeTargetScript: GDScript = preload("res://scripts/range_target.gd")

const TRACER_POOL_SIZE: int = 6
const TRACER_LIFETIME: float = 0.065
const PUFF_POOL_SIZE: int = 6
const PUFF_LIFETIME: float = 0.14

var _mat_floor: StandardMaterial3D
var _mat_wall: StandardMaterial3D
var _mat_mantle: StandardMaterial3D
var _mat_slide: StandardMaterial3D
var _mat_ramp: StandardMaterial3D
var _mat_marker: StandardMaterial3D
var _mat_mountain: StandardMaterial3D
var _mat_track: StandardMaterial3D
var _mat_tracer: StandardMaterial3D
var _mat_puff_world: StandardMaterial3D
var _mat_puff_target: StandardMaterial3D

var _env: Environment
var _sun: DirectionalLight3D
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
	_build_mountain_ring()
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
	_hud_timer += delta
	if _hud_timer >= 0.25:
		_hud_timer = 0.0
		_refresh_stats_label()


func _init_materials() -> void:
	_mat_floor = _make_mat(Color(0.29, 0.30, 0.28), 0.94)
	_mat_wall = _make_mat(Color(0.50, 0.50, 0.47), 0.90)
	_mat_mantle = _make_mat(Color(0.76, 0.56, 0.24), 0.85)
	_mat_slide = _make_mat(Color(0.30, 0.46, 0.58), 0.86)
	_mat_ramp = _make_mat(Color(0.39, 0.39, 0.36), 0.88)
	_mat_marker = _make_mat(Color(0.78, 0.78, 0.74), 0.92)
	_mat_mountain = _make_mat(Color(0.28, 0.29, 0.32), 0.96)
	_mat_mountain.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_track = _make_mat(Color(0.16, 0.17, 0.18), 0.90)
	_mat_tracer = _make_mat(Color(1.0, 0.90, 0.58), 1.0, true)
	_mat_puff_world = _make_mat(Color(0.84, 0.82, 0.76), 1.0, true)
	_mat_puff_target = _make_mat(Color(1.0, 0.74, 0.24), 1.0, true)


func _make_mat(col: Color, rough: float, unshaded: bool = false) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		mat.roughness = rough
		mat.metallic = 0.0
	return mat


func _build_lighting_and_sky() -> void:
	var sky: Sky = Sky.new()
	var sky_shader: Shader = load("res://shaders/maglock_sky.gdshader") as Shader if ResourceLoader.exists("res://shaders/maglock_sky.gdshader") else null
	if sky_shader != null:
		var sm: ShaderMaterial = ShaderMaterial.new()
		sm.shader = sky_shader
		sky.sky_material = sm
	else:
		var fallback: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		fallback.sky_top_color = Color(0.18, 0.31, 0.45)
		fallback.sky_horizon_color = Color(0.91, 0.74, 0.52)
		fallback.ground_bottom_color = Color(0.28, 0.25, 0.21)
		sky.sky_material = fallback

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.background_color = Color(0.46, 0.56, 0.66)
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.72
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.02
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.fog_density = 0.0065
	_env.fog_aerial_perspective = 1.0
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = _env
	add_child(world_env)

	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.85, 0.68)
	_sun.light_energy = 2.3
	_sun.light_angular_distance = 0.8
	_sun.rotation_degrees = Vector3(-26.0, -52.0, 0.0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 55.0
	add_child(_sun)


func _build_mountain_ring() -> void:
	const SEGS: int = 44
	const BASE_Y: float = -6.0
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var base_pts: Array[Vector3] = []
	var peak_pts: Array[Vector3] = []
	for i: int in range(SEGS):
		var a: float = TAU * float(i) / float(SEGS)
		var r: float = 114.0 + 11.0 * sin(a * 5.0 + 0.4) + 7.0 * cos(a * 11.0 - 0.8)
		var h: float = 28.0 + 10.0 * sin(a * 7.0 + 1.1) + 5.0 * absf(cos(a * 13.0))
		base_pts.append(Vector3(cos(a) * r, BASE_Y, sin(a) * r))
		peak_pts.append(Vector3(cos(a) * r, h, sin(a) * r))
	for i: int in range(SEGS):
		var j: int = (i + 1) % SEGS
		st.add_vertex(base_pts[i])
		st.add_vertex(peak_pts[i])
		st.add_vertex(peak_pts[j])
		st.add_vertex(base_pts[i])
		st.add_vertex(peak_pts[j])
		st.add_vertex(base_pts[j])
	st.generate_normals()
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.mesh = st.commit()
	ring.material_override = _mat_mountain
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)


func _build_greybox_geometry() -> void:
	_add_box(Vector3(0.0, -0.5, 0.0), Vector3(64.0, 1.0, 64.0), _mat_floor, false)
	_add_box(Vector3(0.0, 1.8, -32.0), Vector3(64.0, 3.6, 1.0), _mat_wall)
	_add_box(Vector3(0.0, 1.8, 32.0), Vector3(64.0, 3.6, 1.0), _mat_wall)
	_add_box(Vector3(-32.0, 1.8, 0.0), Vector3(1.0, 3.6, 64.0), _mat_wall)
	_add_box(Vector3(32.0, 1.8, 0.0), Vector3(1.0, 3.6, 64.0), _mat_wall)

	_add_box(Vector3(-4.5, 0.35, 11.0), Vector3(3.6, 0.70, 0.65), _mat_mantle)
	_add_box(Vector3(0.0, 0.50, 9.5), Vector3(3.6, 1.00, 0.65), _mat_mantle)
	_add_box(Vector3(4.5, 0.625, 8.0), Vector3(3.6, 1.25, 0.65), _mat_mantle)
	_add_box(Vector3(0.0, 0.725, 2.5), Vector3(4.2, 1.45, 0.90), _mat_mantle)
	_add_box(Vector3(7.5, 1.20, 2.0), Vector3(3.2, 2.40, 0.80), _mat_wall)

	_add_box(Vector3(-12.5, 1.20, 8.0), Vector3(0.6, 2.40, 0.6), _mat_wall)
	_add_box(Vector3(-7.5, 1.20, 8.0), Vector3(0.6, 2.40, 0.6), _mat_wall)
	_add_box(Vector3(-10.0, 1.78, 8.0), Vector3(5.66, 1.00, 0.90), _mat_slide)
	_add_box(Vector3(-12.5, 1.20, -2.5), Vector3(0.6, 2.40, 5.5), _mat_wall)
	_add_box(Vector3(-7.5, 1.20, -2.5), Vector3(0.6, 2.40, 5.5), _mat_wall)
	_add_box(Vector3(-10.0, 1.66, -2.5), Vector3(5.66, 0.76, 5.56), _mat_slide)

	_add_ramp(12.0, 9.0, 1.0, 2.40, 3.6, 0.30, _mat_ramp)
	_add_box(Vector3(12.0, 1.20, -3.0), Vector3(8.0, 2.40, 8.0), _mat_wall)
	_add_box(Vector3(8.25, 2.85, -3.0), Vector3(0.50, 0.90, 5.6), _mat_mantle)
	_add_box(Vector3(18.0, 0.55, -2.0), Vector3(2.8, 1.10, 2.8), _mat_mantle)
	_add_box(Vector3(18.0, 1.10, -5.2), Vector3(2.8, 2.20, 2.8), _mat_mantle)

	_add_box(Vector3(-20.0, 1.30, 6.0), Vector3(2.5, 2.60, 6.0), _mat_wall)
	_add_box(Vector3(-20.0, 1.30, -10.0), Vector3(6.0, 2.60, 2.5), _mat_wall)
	_add_box(Vector3(21.0, 1.30, 8.0), Vector3(2.5, 2.60, 6.0), _mat_wall)
	_add_box(Vector3(0.0, 0.65, -14.0), Vector3(4.5, 1.30, 1.8), _mat_mantle)
	_add_box(Vector3(-4.0, 0.55, -19.0), Vector3(2.0, 1.10, 4.4), _mat_mantle)
	_add_box(Vector3(6.0, 0.95, -21.0), Vector3(6.0, 1.90, 2.4), _mat_wall)

	for dist: int in [10, 20, 30, 40, 50]:
		var z_pos: float = 22.0 - float(dist)
		if z_pos > -31.0:
			_add_box(Vector3(0.0, 0.015, z_pos), Vector3(12.0, 0.03, 0.18), _mat_marker, false, false)


func _build_range_targets() -> void:
	for pos: Vector3 in [Vector3(-2.4, 0.0, 12.0), Vector3(2.8, 0.0, 2.0), Vector3(-5.0, 0.0, -8.0), Vector3(3.5, 0.0, -18.0), Vector3(0.0, 0.0, -15.4), Vector3(10.2, 2.4, -3.0)]:
		var target: Node3D = RangeTargetScript.new()
		target.position = pos
		add_child(target)

	var movers: Array[Array] = [
		[Vector3(-5.0, 0.0, 4.8), 1.7, 1.1, 0.0],
		[Vector3(0.0, 0.0, -5.5), 3.0, 1.45, 1.1],
		[Vector3(-9.5, 0.0, -16.0), 3.2, 1.75, 2.2],
	]
	for cfg: Array in movers:
		var pos: Vector3 = cfg[0] as Vector3
		var r_m: float = float(cfg[1])
		_add_box(Vector3(pos.x, 0.0175, pos.z), Vector3(r_m * 2.0 + 0.7, 0.035, 0.16), _mat_track, false, false)
		var mover: Node3D = RangeTargetScript.new()
		mover.position = pos
		add_child(mover)
		mover.call("configure_motion", Vector3.RIGHT, r_m, float(cfg[2]), float(cfg[3]))


func _build_fx_pools() -> void:
	var t_mesh: BoxMesh = BoxMesh.new()
	t_mesh.size = Vector3(0.016, 0.016, 1.0)
	var p_mesh: BoxMesh = BoxMesh.new()
	p_mesh.size = Vector3(0.11, 0.11, 0.11)
	for _i: int in range(TRACER_POOL_SIZE):
		var beam: MeshInstance3D = _make_fx_node(t_mesh, _mat_tracer)
		_tracer_nodes.append(beam)
		_tracer_timers.append(0.0)
	for _i: int in range(PUFF_POOL_SIZE):
		var puff: MeshInstance3D = _make_fx_node(p_mesh, _mat_puff_world)
		_puff_nodes.append(puff)
		_puff_timers.append(0.0)

	# Pre-warm all 3 unshaded FX materials in front of spawn camera for 2 frames so first shot never stalls.
	var warm_pos: Vector3 = Vector3(0.0, 1.4, 18.0)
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


func _add_box(center: Vector3, size: Vector3, mat: StandardMaterial3D, cast_shadow: bool = true, collide: bool = true, pitch: float = 0.0) -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	mi.rotation.x = pitch
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if collide:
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


func _add_ramp(x: float, z_start: float, z_end: float, rise: float, width: float, thickness: float, mat: StandardMaterial3D) -> void:
	var run: float = absf(z_start - z_end)
	var pitch: float = atan2(rise, run)
	var center: Vector3 = Vector3(x, (rise * 0.5) - (thickness * 0.5) * cos(pitch), ((z_start + z_end) * 0.5) - (thickness * 0.5) * sin(pitch))
	_add_box(center, Vector3(width, thickness, sqrt(rise * rise + run * run)), mat, true, true, pitch)


func _spawn_player_and_controls() -> void:
	_player = PlayerControllerScript.new()
	_player.position = Vector3(0.0, 0.05, 22.0)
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
