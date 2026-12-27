class_name RangeTarget
extends Node3D

const MAX_HP: float = 100.0
const FLASH_DURATION: float = 0.09
const FALL_DURATION: float = 0.15
const RESPAWN_DELAY: float = 2.5
const HINGE_Y: float = 0.28

# Shared across all targets to keep Mobile Vulkan draw state minimal.
static var _mat_pedestal: StandardMaterial3D
static var _mat_torso: StandardMaterial3D
static var _mat_head: StandardMaterial3D
static var _mat_flash: StandardMaterial3D

var _pivot: Node3D
var _torso_mesh: MeshInstance3D
var _head_mesh: MeshInstance3D
var _torso_shape: CollisionShape3D
var _head_shape: CollisionShape3D

var _hp: float = MAX_HP
var _downed: bool = false
var _fall_elapsed: float = 0.0
var _respawn_timer: float = 0.0
var _flash_timer: float = 0.0
var _flash_torso: bool = false
var _flash_head: bool = false
var _kick_angle: float = 0.0
var _tilt_angle: float = 0.0


static func _ensure_materials() -> void:
	if _mat_pedestal != null:
		return
	_mat_pedestal = StandardMaterial3D.new()
	_mat_pedestal.albedo_color = Color(0.20, 0.22, 0.24)
	_mat_pedestal.roughness = 0.92
	_mat_pedestal.metallic = 0.0

	_mat_torso = StandardMaterial3D.new()
	_mat_torso.albedo_color = Color(0.66, 0.28, 0.24)
	_mat_torso.roughness = 0.86
	_mat_torso.metallic = 0.0

	_mat_head = StandardMaterial3D.new()
	_mat_head.albedo_color = Color(0.84, 0.80, 0.72)
	_mat_head.roughness = 0.82
	_mat_head.metallic = 0.0

	_mat_flash = StandardMaterial3D.new()
	_mat_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_flash.albedo_color = Color(1.0, 0.86, 0.48)


func _ready() -> void:
	_ensure_materials()
	_build_silhouette()


func _build_silhouette() -> void:
	# Non-damage grounded pedestal base (0.28m tall).
	var pedestal: MeshInstance3D = MeshInstance3D.new()
	var ped_box: BoxMesh = BoxMesh.new()
	ped_box.size = Vector3(0.68, HINGE_Y, 0.34)
	pedestal.mesh = ped_box
	pedestal.material_override = _mat_pedestal
	pedestal.position = Vector3(0.0, HINGE_Y * 0.5, 0.0)
	pedestal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pedestal)

	# Pivot sits at the top edge of the pedestal so knockdowns fold cleanly backward (-Z).
	_pivot = Node3D.new()
	_pivot.position = Vector3(0.0, HINGE_Y, 0.0)
	add_child(_pivot)

	# Torso hit part: world center y = 0.85, size (0.58, 1.15, 0.22).
	var torso_size: Vector3 = Vector3(0.58, 1.15, 0.22)
	var torso_local_pos: Vector3 = Vector3(0.0, 0.85 - HINGE_Y, 0.0)

	_torso_mesh = MeshInstance3D.new()
	var torso_box: BoxMesh = BoxMesh.new()
	torso_box.size = torso_size
	_torso_mesh.mesh = torso_box
	_torso_mesh.material_override = _mat_torso
	_torso_mesh.position = torso_local_pos
	_torso_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_pivot.add_child(_torso_mesh)

	var torso_body: StaticBody3D = StaticBody3D.new()
	torso_body.collision_layer = 4
	torso_body.collision_mask = 0
	torso_body.position = torso_local_pos
	torso_body.set_meta("target_ref", self)
	torso_body.set_meta("is_head", false)
	_torso_shape = CollisionShape3D.new()
	var torso_col: BoxShape3D = BoxShape3D.new()
	torso_col.size = torso_size
	_torso_shape.shape = torso_col
	torso_body.add_child(_torso_shape)
	_pivot.add_child(torso_body)

	# Head hit part: world center y = 1.62, size (0.32, 0.32, 0.22).
	var head_size: Vector3 = Vector3(0.32, 0.32, 0.22)
	var head_local_pos: Vector3 = Vector3(0.0, 1.62 - HINGE_Y, 0.0)

	_head_mesh = MeshInstance3D.new()
	var head_box: BoxMesh = BoxMesh.new()
	head_box.size = head_size
	_head_mesh.mesh = head_box
	_head_mesh.material_override = _mat_head
	_head_mesh.position = head_local_pos
	_head_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(_head_mesh)

	var head_body: StaticBody3D = StaticBody3D.new()
	head_body.collision_layer = 4
	head_body.collision_mask = 0
	head_body.position = head_local_pos
	head_body.set_meta("target_ref", self)
	head_body.set_meta("is_head", true)
	_head_shape = CollisionShape3D.new()
	var head_col: BoxShape3D = BoxShape3D.new()
	head_col.size = head_size
	_head_shape.shape = head_col
	head_body.add_child(_head_shape)
	_pivot.add_child(head_body)


func apply_hit(damage: float, is_headshot: bool) -> bool:
	if _downed:
		return false
	_hp = maxf(0.0, _hp - damage)
	_flash_timer = FLASH_DURATION
	var killed: bool = _hp <= 0.0
	_flash_torso = killed or not is_headshot
	_flash_head = killed or is_headshot
	_torso_mesh.material_override = _mat_flash if _flash_torso else _mat_torso
	_head_mesh.material_override = _mat_flash if _flash_head else _mat_head
	_kick_angle = 0.26 if is_headshot else 0.15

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
			_flash_torso = false
			_flash_head = false
			_torso_mesh.material_override = _mat_torso
			_head_mesh.material_override = _mat_head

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
				_downed = false
				_kick_angle = 0.0
				_torso_shape.set_deferred("disabled", false)
				_head_shape.set_deferred("disabled", false)
		_pivot.rotation.x = _tilt_angle
		return

	_kick_angle = lerpf(_kick_angle, 0.0, clampf(16.0 * delta, 0.0, 1.0))
	if absf(_tilt_angle) > 0.001:
		_tilt_angle = lerpf(_tilt_angle, 0.0, clampf(12.0 * delta, 0.0, 1.0))
	else:
		_tilt_angle = 0.0
	_pivot.rotation.x = clampf(_tilt_angle - _kick_angle, -PI * 0.5, 0.0)
