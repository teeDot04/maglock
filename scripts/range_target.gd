class_name RangeTarget
extends Node3D

signal absorption_changed(current: float, max_value: float, discharged: bool)
signal bullseye_hit(is_dead_center: bool, absorbed_amount: float)

const MAX_HP: float = 100.0
const FLASH_DURATION: float = 0.09
const FALL_DURATION: float = 0.15
const RESPAWN_DELAY: float = 2.5
const HINGE_Y: float = 0.28
const TORSO_LOCAL_Y: float = 0.85 - HINGE_Y

static var _mat_ped: StandardMaterial3D
static var _mat_torso: StandardMaterial3D
static var _mat_head: StandardMaterial3D
static var _mat_flash: StandardMaterial3D
static var _mat_absorb_flash: StandardMaterial3D
static var _mat_bull_rim: StandardMaterial3D
static var _mat_bull_mid: StandardMaterial3D
static var _mat_bull_core: StandardMaterial3D
static var _mat_bar_bg: StandardMaterial3D
static var _mat_bar_fill: StandardMaterial3D
static var _mat_bar_full: StandardMaterial3D
static var _mesh_ped: BoxMesh
static var _mesh_torso: BoxMesh
static var _mesh_head: BoxMesh
static var _mesh_bull_rim: CylinderMesh
static var _mesh_bull_mid: CylinderMesh
static var _mesh_bull_core: CylinderMesh
static var _mesh_bar_bg: BoxMesh
static var _mesh_bar_fill: BoxMesh
static var _shape_torso: BoxShape3D
static var _shape_head: BoxShape3D

var absorber_enabled: bool = false
var absorption_max: float = 100.0
var absorption: float = 0.0
var bullseye_radius: float = 0.14

var _pivot: Node3D
var _torso_mesh: MeshInstance3D
var _head_mesh: MeshInstance3D
var _torso_shape: CollisionShape3D
var _head_shape: CollisionShape3D
var _bull_group: Node3D
var _bull_core_mesh: MeshInstance3D
var _absorb_bar_bg: MeshInstance3D
var _absorb_bar_fill: MeshInstance3D
var _hp: float = MAX_HP
var _downed: bool = false
var _fall_elapsed: float = 0.0
var _respawn_timer: float = 0.0
var _flash_timer: float = 0.0
var _kick_angle: float = 0.0
var _tilt_angle: float = 0.0
var _home_pos: Vector3 = Vector3.ZERO
var _move_axis: Vector3 = Vector3.RIGHT
var _move_range: float = 0.0
var _move_speed: float = 0.0
var _move_phase: float = 0.0
var _move_time: float = 0.0


static func _make_mat(col: Color, rough: float, unshaded: bool = false) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.roughness = rough
		m.metallic = 0.0
	return m


static func _ensure_shared() -> void:
	if _mat_ped != null:
		return
	_mat_ped = _make_mat(Color(0.20, 0.22, 0.24), 0.92)
	_mat_torso = _make_mat(Color(0.66, 0.28, 0.24), 0.86)
	_mat_head = _make_mat(Color(0.84, 0.80, 0.72), 0.82)
	_mat_flash = _make_mat(Color(1.0, 0.86, 0.48), 1.0, true)
	_mat_absorb_flash = _make_mat(Color(0.48, 0.88, 1.0), 1.0, true)
	_mat_bull_rim = _make_mat(Color(0.11, 0.12, 0.13), 0.85)
	_mat_bull_mid = _make_mat(Color(0.92, 0.89, 0.80), 0.78)
	_mat_bull_core = _make_mat(Color(0.98, 0.64, 0.14), 1.0, true)
	_mat_bar_bg = _make_mat(Color(0.08, 0.09, 0.10), 1.0, true)
	_mat_bar_fill = _make_mat(Color(0.32, 0.82, 0.96), 1.0, true)
	_mat_bar_full = _make_mat(Color(0.98, 0.68, 0.14), 1.0, true)
	_mesh_ped = BoxMesh.new()
	_mesh_ped.size = Vector3(0.68, HINGE_Y, 0.34)
	_mesh_torso = BoxMesh.new()
	_mesh_torso.size = Vector3(0.58, 1.15, 0.22)
	_mesh_head = BoxMesh.new()
	_mesh_head.size = Vector3(0.32, 0.32, 0.22)
	_mesh_bull_rim = _make_disc(0.26, 0.012, 16)
	_mesh_bull_mid = _make_disc(0.19, 0.012, 16)
	_mesh_bull_core = _make_disc(0.095, 0.012, 12)
	_mesh_bar_bg = BoxMesh.new()
	_mesh_bar_bg.size = Vector3(0.58, 0.07, 0.04)
	_mesh_bar_fill = BoxMesh.new()
	_mesh_bar_fill.size = Vector3(0.54, 0.045, 0.05)
	_shape_torso = BoxShape3D.new()
	_shape_torso.size = _mesh_torso.size
	_shape_head = BoxShape3D.new()
	_shape_head.size = _mesh_head.size


static func _make_disc(radius: float, thickness: float, segs: int) -> CylinderMesh:
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = thickness
	cm.radial_segments = segs
	cm.rings = 0
	return cm


func _ready() -> void:
	_ensure_shared()
	var ped: MeshInstance3D = MeshInstance3D.new()
	ped.mesh = _mesh_ped
	ped.material_override = _mat_ped
	ped.position = Vector3(0.0, HINGE_Y * 0.5, 0.0)
	ped.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ped)

	_pivot = Node3D.new()
	_pivot.position = Vector3(0.0, HINGE_Y, 0.0)
	add_child(_pivot)

	var t_pair: Array = _add_hit_part(_mesh_torso, _mat_torso, _shape_torso, Vector3(0.0, TORSO_LOCAL_Y, 0.0), false)
	_torso_mesh = t_pair[0] as MeshInstance3D
	_torso_shape = t_pair[1] as CollisionShape3D
	var h_pair: Array = _add_hit_part(_mesh_head, _mat_head, _shape_head, Vector3(0.0, 1.62 - HINGE_Y, 0.0), true)
	_head_mesh = h_pair[0] as MeshInstance3D
	_head_shape = h_pair[1] as CollisionShape3D
	if absorber_enabled:
		_build_absorber_visuals()
	set_physics_process(_move_range > 0.0)


func configure_motion(axis: Vector3, range_m: float, speed: float, phase: float = 0.0) -> void:
	_home_pos = position
	_move_axis = axis.normalized() if axis.length_squared() > 0.0001 else Vector3.RIGHT
	_move_range = maxf(0.0, range_m)
	_move_speed = speed
	_move_phase = phase
	_move_time = 0.0
	set_physics_process(_move_range > 0.0)


func configure_absorber(enabled: bool, max_absorption: float = 100.0, center_radius: float = 0.14) -> void:
	absorber_enabled = enabled
	absorption_max = maxf(1.0, max_absorption)
	absorption = 0.0
	bullseye_radius = maxf(0.04, center_radius)
	if is_inside_tree() and _pivot != null:
		if enabled and _bull_group == null:
			_build_absorber_visuals()
		elif _bull_group != null:
			_bull_group.visible = enabled
			_absorb_bar_bg.visible = enabled
			_absorb_bar_fill.visible = enabled
			_update_absorb_bar()


func _build_absorber_visuals() -> void:
	if _bull_group != null:
		return
	_bull_group = Node3D.new()
	_bull_group.position = Vector3(0.0, TORSO_LOCAL_Y, 0.0)
	_pivot.add_child(_bull_group)
	_add_plate_disc(_mesh_bull_rim, _mat_bull_rim, 0.118)
	_add_plate_disc(_mesh_bull_mid, _mat_bull_mid, 0.125)
	_bull_core_mesh = _add_plate_disc(_mesh_bull_core, _mat_bull_core, 0.132)

	_absorb_bar_bg = MeshInstance3D.new()
	_absorb_bar_bg.mesh = _mesh_bar_bg
	_absorb_bar_bg.material_override = _mat_bar_bg
	_absorb_bar_bg.position = Vector3(0.0, 1.92 - HINGE_Y, 0.0)
	_absorb_bar_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(_absorb_bar_bg)

	_absorb_bar_fill = MeshInstance3D.new()
	_absorb_bar_fill.mesh = _mesh_bar_fill
	_absorb_bar_fill.material_override = _mat_bar_fill
	_absorb_bar_fill.position = Vector3(-0.27, 1.92 - HINGE_Y, 0.008)
	_absorb_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(_absorb_bar_fill)
	_update_absorb_bar()


func _add_plate_disc(mesh: CylinderMesh, mat: StandardMaterial3D, z_off: float) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.0, z_off)
	mi.rotation.x = PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bull_group.add_child(mi)
	return mi


func _update_absorb_bar() -> void:
	if _absorb_bar_fill == null:
		return
	var ratio: float = clampf(absorption / absorption_max, 0.0, 1.0)
	var is_full: bool = ratio >= 0.999
	_absorb_bar_fill.visible = absorber_enabled and ratio > 0.005
	_absorb_bar_fill.scale = Vector3(maxf(0.01, ratio), 1.0, 1.0)
	_absorb_bar_fill.position.x = -0.27 + (0.27 * ratio)
	_absorb_bar_fill.material_override = _mat_bar_full if is_full else _mat_bar_fill


func _physics_process(delta: float) -> void:
	if not _downed and _move_range > 0.0:
		_move_time += delta
		position = _home_pos + _move_axis * (sin(_move_time * _move_speed + _move_phase) * _move_range)


func _add_hit_part(mesh: BoxMesh, mat: StandardMaterial3D, shape: BoxShape3D, local_pos: Vector3, is_head: bool) -> Array:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = local_pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(mi)

	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 0
	body.position = local_pos
	body.set_meta("target_ref", self)
	body.set_meta("is_head", is_head)
	var cs: CollisionShape3D = CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	_pivot.add_child(body)
	return [mi, cs]


func apply_hit(damage: float, is_headshot: bool, hit_world_pos: Vector3 = Vector3.INF) -> bool:
	if _downed:
		return false
	var hp_damage: float = damage
	var flash_mat: StandardMaterial3D = _mat_flash
	var is_dead_center: bool = false

	if absorber_enabled:
		if not is_headshot and hit_world_pos != Vector3.INF:
			var local_hit: Vector3 = _pivot.to_local(hit_world_pos)
			var dist_center: float = Vector2(local_hit.x, local_hit.y - TORSO_LOCAL_Y).length()
			is_dead_center = dist_center <= bullseye_radius
		if absorption < absorption_max:
			var charge_gain: float = damage * (1.5 if is_dead_center else (1.0 if is_headshot else 0.75))
			var prev: float = absorption
			absorption = minf(absorption_max, absorption + charge_gain)
			var absorbed_amount: float = absorption - prev
			var discharged: bool = absorption >= absorption_max
			hp_damage = damage * (0.35 if is_dead_center else (0.55 if is_headshot else 0.25))
			flash_mat = _mat_flash if is_dead_center else _mat_absorb_flash
			_update_absorb_bar()
			absorption_changed.emit(absorption, absorption_max, discharged)
			bullseye_hit.emit(is_dead_center, absorbed_amount)
		else:
			if is_dead_center:
				hp_damage = damage * 1.25
			bullseye_hit.emit(is_dead_center, 0.0)

	_hp = maxf(0.0, _hp - hp_damage)
	_flash_timer = FLASH_DURATION
	var killed: bool = _hp <= 0.0
	_torso_mesh.material_override = flash_mat if (killed or not is_headshot) else _mat_torso
	_head_mesh.material_override = flash_mat if (killed or is_headshot) else _mat_head
	if _bull_core_mesh != null:
		_bull_core_mesh.material_override = _mat_flash if (is_dead_center or killed) else _mat_bull_core
	_kick_angle = 0.26 if is_headshot else (0.20 if is_dead_center else 0.14)
	if killed:
		_downed = true
		_fall_elapsed = 0.0
		_respawn_timer = RESPAWN_DELAY
		_torso_shape.set_deferred("disabled", true)
		_head_shape.set_deferred("disabled", true)
		return true
	return false


func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		if _flash_timer <= 0.0:
			_torso_mesh.material_override = _mat_torso
			_head_mesh.material_override = _mat_head
			if _bull_core_mesh != null:
				_bull_core_mesh.material_override = _mat_bull_core

	if _downed:
		if _fall_elapsed < FALL_DURATION:
			_fall_elapsed = minf(FALL_DURATION, _fall_elapsed + delta)
			var u: float = _fall_elapsed / FALL_DURATION
			_tilt_angle = lerpf(0.0, -PI * 0.5, u * u)
		else:
			_tilt_angle = -PI * 0.5
			_respawn_timer -= delta
			if _respawn_timer <= 0.0:
				_hp = MAX_HP
				if absorber_enabled:
					absorption = 0.0
					_update_absorb_bar()
					absorption_changed.emit(0.0, absorption_max, false)
				_downed = false
				_kick_angle = 0.0
				_torso_shape.set_deferred("disabled", false)
				_head_shape.set_deferred("disabled", false)
		_pivot.rotation.x = _tilt_angle
		return

	if _kick_angle > 0.001 or absf(_tilt_angle) > 0.001:
		_kick_angle = lerpf(_kick_angle, 0.0, clampf(16.0 * delta, 0.0, 1.0))
		_tilt_angle = lerpf(_tilt_angle, 0.0, clampf(12.0 * delta, 0.0, 1.0))
		_pivot.rotation.x = clampf(_tilt_angle - _kick_angle, -PI * 0.5, 0.0)
	elif _pivot.rotation.x != 0.0:
		_kick_angle = 0.0
		_tilt_angle = 0.0
		_pivot.rotation.x = 0.0
