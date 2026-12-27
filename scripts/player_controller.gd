extends CharacterBody3D

signal stance_changed(stance_label: String)
signal weapon_state_changed(mag: int, reserve: int, reloading: bool, ads_active: bool)
signal reticle_updated(bloom: float, ads_active: bool)
signal shot_fired(start_pos: Vector3, end_pos: Vector3, hit_world: bool, hit_target: bool, is_headshot: bool, is_kill: bool)
signal hit_confirmed(is_headshot: bool, is_kill: bool)

@export var walk_speed: float = 5.0
@export var sprint_speed: float = 7.6
@export var crouch_speed: float = 2.8
@export var slide_start_speed: float = 9.8
@export var slide_end_speed: float = 3.0
@export var slide_duration: float = 0.60
@export var slide_cooldown: float = 0.25
@export var prone_speed: float = 1.55
@export var dive_speed: float = 8.8
@export var dive_jump_velocity: float = 3.8
@export var dive_cooldown: float = 0.45
@export var dive_recover_duration: float = 0.28
@export var ground_accel: float = 16.0
@export var ground_friction: float = 14.0
@export var air_accel: float = 4.2
@export var jump_velocity: float = 6.2
@export var gravity: float = 19.6
@export var touch_look_sensitivity: float = 0.0046
@export var mouse_look_sensitivity: float = 0.0022
@export var ads_sensitivity_scale: float = 0.52

# PRONE_HEIGHT must stay >= 2 * CAPSULE_RADIUS (0.76).
const CAPSULE_RADIUS: float = 0.38
const STAND_HEIGHT: float = 1.80
const CROUCH_HEIGHT: float = 1.05
const SLIDE_HEIGHT: float = 0.92
const PRONE_HEIGHT: float = 0.78
const STAND_EYE_Y: float = 1.62
const CROUCH_EYE_Y: float = 0.96
const SLIDE_EYE_Y: float = 0.72
const DIVE_EYE_Y: float = 0.56
const PRONE_EYE_Y: float = 0.45
const DIVE_MAX_DURATION: float = 0.75
const MANTLE_MIN_HEIGHT: float = 0.45
const MANTLE_MAX_HEIGHT: float = 1.55
const MANTLE_WALL_DIST: float = 0.92
const MANTLE_TOP_OFFSET: float = 0.46
const MANTLE_DURATION: float = 0.26
const BASE_FOV: float = 75.0
const SPRINT_FOV: float = 82.0
const MAX_PITCH_RAD: float = 1.38
const WORLD_COLLISION_MASK: int = 1
const SHOT_COLLISION_MASK: int = 5
const WeaponStatsScript: GDScript = preload("res://scripts/weapon_stats.gd")

var _collider: CollisionShape3D
var _capsule: CapsuleShape3D
var _head: Node3D
var _camera: Camera3D
var _weapon_pivot: Node3D
var _muzzle_flash: MeshInstance3D

var _touch_move: Vector2 = Vector2.ZERO
var _touch_sprint: bool = false
var _touch_look_queue: Vector2 = Vector2.ZERO
var _touch_firing: bool = false
var _touch_hip_firing: bool = false
var _touch_ads: bool = false
var _desktop_firing: bool = false
var _desktop_ads: bool = false
var _desktop_enabled: bool = false

var _yaw: float = 0.0
var _pitch: float = 0.0
var _is_crouching: bool = false
var _is_sliding: bool = false
var _is_prone: bool = false
var _is_diving: bool = false
var _dive_left_ground: bool = false
var _dive_timer: float = 0.0
var _dive_cd_timer: float = 0.0
var _dive_recover_timer: float = 0.0
var _dive_dir: Vector3 = Vector3.FORWARD
var _dive_pitch_offset: float = 0.0
var _slide_timer: float = 0.0
var _slide_cd_timer: float = 0.0
var _slide_dir: Vector3 = Vector3.FORWARD
var _current_height: float = STAND_HEIGHT
var _current_eye_y: float = STAND_EYE_Y
var _last_stance_label: String = ""

var _is_mantling: bool = false
var _mantle_timer: float = 0.0
var _mantle_start: Vector3 = Vector3.ZERO
var _mantle_mid: Vector3 = Vector3.ZERO
var _mantle_end: Vector3 = Vector3.ZERO

var _weapons: Array[WeaponStats] = []
var _weapon_idx: int = 0
var _active_weapon: WeaponStats
var _ammo_mag: int = 30
var _ammo_reserve: int = 999
var _is_reloading: bool = false
var _reload_timer: float = 0.0
var _fire_cd: float = 0.0
var _recoil_pitch: float = 0.0
var _kick_back: float = 0.0
var _muzzle_timer: float = 0.0
var _ads_blend: float = 0.0
var _current_base_fov: float = BASE_FOV
var _bob_phase: float = 0.0
var _bloom: float = 0.0
var _last_emitted_bloom: float = -1.0
var _last_emitted_ads: bool = false


func _ready() -> void:
	collision_layer = 2
	collision_mask = WORLD_COLLISION_MASK
	floor_snap_length = 0.25
	floor_max_angle = deg_to_rad(46.0)
	up_direction = Vector3.UP
	_desktop_enabled = not DisplayServer.is_touchscreen_available()
	for entry: Variant in WeaponStatsScript.get_roster():
		var w: WeaponStats = entry as WeaponStats
		if w != null:
			_weapons.append(w)
	_active_weapon = _weapons[0]
	_ammo_mag = _active_weapon.mag_size
	_build_player_rig()
	_emit_weapon_state()


func get_weapon_name() -> String:
	return _active_weapon.display_name if _active_weapon != null else "CARBINE"


func cycle_weapon() -> void:
	set_active_weapon_index(_weapon_idx + 1)


func set_active_weapon_index(idx: int) -> void:
	if _weapons.is_empty():
		return
	_weapon_idx = posmod(idx, _weapons.size())
	_active_weapon = _weapons[_weapon_idx]
	_ammo_mag = _active_weapon.mag_size
	_ammo_reserve = 999
	_is_reloading = false
	_reload_timer = 0.0
	_fire_cd = 0.0
	_bloom = 0.0
	_emit_reticle(true)
	_emit_weapon_state()


func _build_player_rig() -> void:
	_capsule = CapsuleShape3D.new()
	_capsule.radius = CAPSULE_RADIUS
	_capsule.height = STAND_HEIGHT
	_collider = CollisionShape3D.new()
	_collider.shape = _capsule
	_collider.position = Vector3(0.0, STAND_HEIGHT * 0.5, 0.0)
	add_child(_collider)

	_head = Node3D.new()
	_head.position = Vector3(0.0, STAND_EYE_Y, 0.0)
	add_child(_head)

	_camera = Camera3D.new()
	_camera.fov = BASE_FOV
	_camera.near = 0.06
	_camera.far = 220.0
	_camera.current = true
	_head.add_child(_camera)

	_weapon_pivot = Node3D.new()
	_camera.add_child(_weapon_pivot)

	var body_mat: StandardMaterial3D = StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.16, 0.18, 0.20)
	body_mat.roughness = 0.55
	var accent_mat: StandardMaterial3D = StandardMaterial3D.new()
	accent_mat.albedo_color = Color(0.32, 0.34, 0.30)
	accent_mat.roughness = 0.65
	var flash_mat: StandardMaterial3D = StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.albedo_color = Color(1.0, 0.78, 0.35)

	_add_rig_box(Vector3(0.055, 0.070, 0.36), Vector3(0.0, 0.0, -0.06), body_mat)
	_add_rig_box(Vector3(0.028, 0.032, 0.26), Vector3(0.0, 0.010, -0.35), accent_mat)
	_add_rig_box(Vector3(0.036, 0.028, 0.05), Vector3(0.0, 0.048, -0.05), body_mat)
	_muzzle_flash = _add_rig_box(Vector3(0.075, 0.075, 0.14), Vector3(0.0, 0.010, -0.53), flash_mat)
	_muzzle_flash.visible = false


func _add_rig_box(size: Vector3, pos: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_weapon_pivot.add_child(mi)
	return mi


func set_touch_move(move_vec: Vector2, sprint_active: bool) -> void:
	_touch_move = move_vec
	_touch_sprint = sprint_active


func add_touch_look(delta_px: Vector2) -> void:
	_touch_look_queue += delta_px


func set_touch_firing(is_firing: bool) -> void:
	_touch_firing = is_firing


func set_touch_hip_firing(is_firing: bool) -> void:
	if _touch_hip_firing == is_firing:
		return
	_touch_hip_firing = is_firing
	_emit_weapon_state()


func _stand_from_prone() -> void:
	if _dive_recover_timer > 0.0:
		return
	if _has_clearance(STAND_HEIGHT):
		_is_prone = false
		_is_crouching = false
	elif _has_clearance(CROUCH_HEIGHT):
		_is_prone = false
		_is_crouching = true


func trigger_jump_or_mantle() -> void:
	if _is_mantling or _is_diving:
		return
	if _is_prone:
		_stand_from_prone()
		return
	if _try_start_mantle():
		return
	if _is_sliding:
		if _has_clearance(STAND_HEIGHT):
			_is_sliding = false
			_is_crouching = false
			if is_on_floor():
				velocity.y = jump_velocity
		return
	if _is_crouching:
		if _has_clearance(STAND_HEIGHT):
			_is_crouching = false
		return
	if is_on_floor():
		velocity.y = jump_velocity


func trigger_crouch_or_slide() -> void:
	if _is_mantling or _is_diving:
		return
	if _is_prone:
		if _dive_recover_timer <= 0.0 and _has_clearance(CROUCH_HEIGHT):
			_is_prone = false
			_is_crouching = true
		return
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and not _is_sliding and _slide_cd_timer <= 0.0 and _is_sprinting_intent() and _get_move_input().y < -0.45 and horiz_speed > walk_speed * 1.05:
		_start_slide()
		return
	if _is_sliding:
		_is_sliding = false
		_is_crouching = true
	elif _is_crouching:
		if _has_clearance(STAND_HEIGHT):
			_is_crouching = false
	else:
		_is_crouching = true


func trigger_prone_or_dive() -> void:
	if _is_mantling or _is_diving:
		return
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if not _is_prone and is_on_floor() and _dive_cd_timer <= 0.0 and _is_sprinting_intent() and _get_move_input().y < -0.45 and horiz_speed > walk_speed * 1.05:
		_start_dive()
		return
	if _is_prone:
		_stand_from_prone()
		return
	_is_sliding = false
	_is_crouching = false
	_is_prone = true


func toggle_ads() -> void:
	_touch_ads = not _touch_ads
	_emit_reticle(true)
	_emit_weapon_state()


func trigger_reload() -> void:
	if _active_weapon == null or _is_reloading or _is_diving or _ammo_mag >= _active_weapon.mag_size or _ammo_reserve <= 0:
		return
	_is_reloading = true
	_reload_timer = _active_weapon.reload_duration
	_touch_ads = false
	_desktop_ads = false
	_emit_reticle(true)
	_emit_weapon_state()


func _unhandled_input(event: InputEvent) -> void:
	if not _desktop_enabled:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_desktop_firing = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_desktop_ads = mb.pressed
			_emit_reticle(true)
			_emit_weapon_state()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var sens_scale: float = ads_sensitivity_scale if _is_ads_active() else 1.0
		_apply_look_rad(-mm.relative.x * mouse_look_sensitivity * sens_scale, -mm.relative.y * mouse_look_sensitivity * sens_scale)
	elif event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			match ke.keycode:
				KEY_SPACE: trigger_jump_or_mantle()
				KEY_C: trigger_crouch_or_slide()
				KEY_Z: trigger_prone_or_dive()
				KEY_R: trigger_reload()
				KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if _touch_look_queue != Vector2.ZERO:
		var sens_scale: float = ads_sensitivity_scale if _is_ads_active() else 1.0
		_apply_look_rad(-_touch_look_queue.x * touch_look_sensitivity * sens_scale, -_touch_look_queue.y * touch_look_sensitivity * sens_scale)
		_touch_look_queue = Vector2.ZERO
	_slide_cd_timer = maxf(0.0, _slide_cd_timer - delta)
	_dive_cd_timer = maxf(0.0, _dive_cd_timer - delta)
	_dive_recover_timer = maxf(0.0, _dive_recover_timer - delta)
	if _is_mantling:
		_update_mantle(delta)
	else:
		_update_locomotion(delta)
	_update_capsule_and_camera(delta)
	_update_weapon(delta)
	_emit_stance_if_changed()


func _apply_look_rad(dyaw: float, dpitch: float) -> void:
	_yaw += dyaw
	_pitch = clampf(_pitch + dpitch, -MAX_PITCH_RAD, MAX_PITCH_RAD)
	rotation.y = _yaw


func _get_move_input() -> Vector2:
	var mv: Vector2 = _touch_move
	if _desktop_enabled:
		var kb: Vector2 = Vector2(
			float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
		)
		if kb.length_squared() > 0.01:
			mv = kb.normalized()
	return mv.normalized() if mv.length_squared() > 1.0 else mv


func _flat_forward() -> Vector3:
	var f: Vector3 = -global_transform.basis.z
	f.y = 0.0
	return Vector3.FORWARD if f.length_squared() < 0.001 else f.normalized()


func _is_sprinting_intent() -> bool:
	var shift: bool = _desktop_enabled and Input.is_physical_key_pressed(KEY_SHIFT)
	return (_touch_sprint or shift) and not _is_ads_active() and not _is_reloading and not _is_prone and not _is_diving


func _is_ads_active() -> bool:
	return (_touch_ads or _desktop_ads) and not _is_reloading and not _is_mantling and not _is_diving


func _start_slide() -> void:
	_is_sliding = true
	_is_crouching = true
	_is_prone = false
	_slide_timer = slide_duration
	_slide_cd_timer = slide_cooldown
	_slide_dir = _flat_forward()
	velocity.x = _slide_dir.x * slide_start_speed
	velocity.z = _slide_dir.z * slide_start_speed


func _start_dive() -> void:
	_is_sliding = false
	_is_crouching = false
	_is_prone = true
	_is_diving = true
	_dive_left_ground = false
	_dive_timer = 0.0
	_dive_cd_timer = dive_cooldown
	_dive_recover_timer = 0.0
	_touch_ads = false
	_desktop_ads = false
	_is_reloading = false
	_dive_dir = _flat_forward()
	velocity = Vector3(_dive_dir.x * dive_speed, dive_jump_velocity, _dive_dir.z * dive_speed)
	_emit_reticle(true)
	_emit_weapon_state()


func _update_locomotion(delta: float) -> void:
	var move_in: Vector2 = _get_move_input()
	var wish_dir: Vector3 = global_transform.basis * Vector3(move_in.x, 0.0, move_in.y)
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	if not is_on_floor() and not _is_diving and not _is_prone and move_in.y < -0.5 and velocity.y > -5.0 and _try_start_mantle():
		return

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	if _is_diving:
		_dive_timer += delta
		if not is_on_floor():
			_dive_left_ground = true
		velocity.x = _dive_dir.x * dive_speed
		velocity.z = _dive_dir.z * dive_speed
	elif _is_sliding:
		_slide_timer -= delta
		var t: float = clampf(1.0 - (_slide_timer / slide_duration), 0.0, 1.0)
		var slide_vel: Vector3 = _slide_dir * lerpf(slide_start_speed, slide_end_speed, t * t) + global_transform.basis.x * (move_in.x * 0.65)
		velocity.x = slide_vel.x
		velocity.z = slide_vel.z
		if _slide_timer <= 0.0 or not is_on_floor():
			_is_sliding = false
			if _has_clearance(STAND_HEIGHT) and _is_sprinting_intent():
				_is_crouching = false
	else:
		var spd: float = walk_speed
		var rate: float = air_accel if not is_on_floor() else (ground_accel if move_in.length() > 0.05 else ground_friction)
		if _dive_recover_timer > 0.0:
			spd = 0.0
			rate = ground_friction * 0.75
		elif _is_prone:
			spd = prone_speed
		elif _is_crouching:
			spd = crouch_speed
		elif _is_sprinting_intent() and move_in.y < -0.35:
			spd = sprint_speed
		if _is_ads_active():
			spd *= 0.68
		var horiz: Vector3 = Vector3(velocity.x, 0.0, velocity.z).lerp(wish_dir * spd * move_in.length(), clampf(rate * delta, 0.0, 1.0))
		velocity.x = horiz.x
		velocity.z = horiz.z

	move_and_slide()
	if _is_diving and ((_dive_left_ground and is_on_floor()) or _dive_timer >= DIVE_MAX_DURATION):
		_is_diving = false
		_dive_recover_timer = dive_recover_duration


func _ray_hit(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)


func _has_clearance(target_height: float) -> bool:
	return _ray_hit(global_position + Vector3(0.0, PRONE_HEIGHT * 0.65, 0.0), global_position + Vector3(0.0, target_height + 0.04, 0.0), WORLD_COLLISION_MASK).is_empty()


func _try_start_mantle() -> bool:
	var forward: Vector3 = _flat_forward()
	var wall_from: Vector3 = global_position + Vector3(0.0, 0.65, 0.0)
	var hit_wall: Dictionary = _ray_hit(wall_from, wall_from + forward * MANTLE_WALL_DIST, WORLD_COLLISION_MASK)
	if hit_wall.is_empty() or absf((hit_wall["normal"] as Vector3).y) > 0.45:
		return false
	var high_from: Vector3 = global_position + Vector3(0.0, MANTLE_MAX_HEIGHT + 0.35, 0.0)
	if not _ray_hit(high_from, high_from + forward * (MANTLE_WALL_DIST + 0.25), WORLD_COLLISION_MASK).is_empty():
		return false
	var wn: Vector3 = hit_wall["normal"] as Vector3
	var top_xz: Vector3 = (hit_wall["position"] as Vector3) - Vector3(wn.x, 0.0, wn.z).normalized() * MANTLE_TOP_OFFSET
	var hit_top: Dictionary = _ray_hit(
		Vector3(top_xz.x, global_position.y + MANTLE_MAX_HEIGHT + 0.30, top_xz.z),
		Vector3(top_xz.x, global_position.y + MANTLE_MIN_HEIGHT - 0.10, top_xz.z),
		WORLD_COLLISION_MASK
	)
	if hit_top.is_empty() or (hit_top["normal"] as Vector3).y < 0.70:
		return false
	var top_pos: Vector3 = hit_top["position"] as Vector3
	var climb_h: float = top_pos.y - global_position.y
	if climb_h < MANTLE_MIN_HEIGHT or climb_h > MANTLE_MAX_HEIGHT:
		return false
	var land_from: Vector3 = top_pos + Vector3(0.0, 0.15, 0.0)
	if not _ray_hit(land_from, top_pos + Vector3(0.0, STAND_HEIGHT, 0.0), WORLD_COLLISION_MASK).is_empty():
		if not _ray_hit(land_from, top_pos + Vector3(0.0, CROUCH_HEIGHT + 0.05, 0.0), WORLD_COLLISION_MASK).is_empty():
			return false
		_is_crouching = true
	else:
		_is_crouching = false
	_is_sliding = false
	_is_mantling = true
	_mantle_timer = 0.0
	_mantle_start = global_position
	_mantle_mid = Vector3(global_position.x, top_pos.y + 0.08, global_position.z)
	_mantle_end = top_pos + Vector3(0.0, 0.02, 0.0)
	velocity = Vector3.ZERO
	return true


func _update_mantle(delta: float) -> void:
	_mantle_timer += delta
	var t: float = clampf(_mantle_timer / MANTLE_DURATION, 0.0, 1.0)
	global_position = _mantle_start.lerp(_mantle_mid, smoothstep(0.0, 1.0, t / 0.55)) if t < 0.55 else _mantle_mid.lerp(_mantle_end, smoothstep(0.0, 1.0, (t - 0.55) / 0.45))
	if t >= 1.0:
		_is_mantling = false
		global_position = _mantle_end
		velocity = Vector3.ZERO


func _update_capsule_and_camera(delta: float) -> void:
	var target_h: float = PRONE_HEIGHT if (_is_diving or _is_prone) else (SLIDE_HEIGHT if _is_sliding else (CROUCH_HEIGHT if _is_crouching else STAND_HEIGHT))
	var target_eye: float = DIVE_EYE_Y if _is_diving else (PRONE_EYE_Y if _is_prone else (SLIDE_EYE_Y if _is_sliding else (CROUCH_EYE_Y if _is_crouching else STAND_EYE_Y)))
	_current_height = lerpf(_current_height, target_h, clampf(14.0 * delta, 0.0, 1.0))
	_current_eye_y = lerpf(_current_eye_y, target_eye, clampf(14.0 * delta, 0.0, 1.0))
	_capsule.height = _current_height
	_collider.position.y = _current_height * 0.5
	_head.position.y = _current_eye_y

	_recoil_pitch = lerpf(_recoil_pitch, 0.0, clampf(12.0 * delta, 0.0, 1.0))
	_dive_pitch_offset = lerpf(_dive_pitch_offset, -0.12 if _is_diving else 0.0, clampf(12.0 * delta, 0.0, 1.0))
	var target_roll: float = deg_to_rad(-4.5) if _is_sliding else (deg_to_rad(3.5) if _is_diving else 0.0)
	_camera.rotation.x = clampf(_pitch + _recoil_pitch + _dive_pitch_offset, -MAX_PITCH_RAD, MAX_PITCH_RAD)
	_camera.rotation.z = lerpf(_camera.rotation.z, target_roll, clampf(10.0 * delta, 0.0, 1.0))

	_ads_blend = lerpf(_ads_blend, 1.0 if _is_ads_active() else 0.0, clampf(14.0 * delta, 0.0, 1.0))
	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	var sprinting_fast: bool = _is_sprinting_intent() and horiz_spd > walk_speed + 0.8
	_current_base_fov = lerpf(_current_base_fov, SPRINT_FOV if (sprinting_fast or _is_sliding or _is_diving) else BASE_FOV, clampf(8.0 * delta, 0.0, 1.0))
	_camera.fov = lerpf(_current_base_fov, _active_weapon.ads_fov if _active_weapon != null else 50.0, _ads_blend)


func _update_weapon(delta: float) -> void:
	if _active_weapon == null:
		return
	_fire_cd = maxf(0.0, _fire_cd - delta)
	_muzzle_timer = maxf(0.0, _muzzle_timer - delta)
	_muzzle_flash.visible = _muzzle_timer > 0.0

	if _is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			var take: int = mini(_active_weapon.mag_size - _ammo_mag, _ammo_reserve)
			_ammo_mag += take
			_ammo_reserve -= take
			_is_reloading = false
			_emit_reticle(true)
			_emit_weapon_state()

	var fired_this_tick: bool = false
	if (_touch_firing or _touch_hip_firing or _desktop_firing) and not _is_reloading and not _is_mantling and _fire_cd <= 0.0:
		if _ammo_mag > 0:
			var ads_firing: bool = _is_ads_active()
			_ammo_mag -= 1
			_fire_cd = _active_weapon.fire_interval
			_muzzle_timer = 0.045
			_kick_back = 1.0
			_fire_shot(ads_firing)
			_recoil_pitch += _active_weapon.recoil_pitch_ads if ads_firing else _active_weapon.recoil_pitch_hip
			_bloom = minf(1.0, _bloom + (_active_weapon.bloom_per_shot_ads if ads_firing else _active_weapon.bloom_per_shot_hip))
			fired_this_tick = true
			_emit_weapon_state()
		else:
			trigger_reload()

	_kick_back = lerpf(_kick_back, 0.0, clampf(16.0 * delta, 0.0, 1.0))
	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	var move_bloom: float = clampf(horiz_spd / sprint_speed, 0.0, 1.0) * (0.20 if _is_ads_active() else 0.55)
	_bloom = lerpf(_bloom, move_bloom, clampf(8.0 * delta, 0.0, 1.0))
	if move_bloom <= 0.001 and _bloom < 0.01:
		_bloom = 0.0
	_emit_reticle(fired_this_tick)

	if is_on_floor() and horiz_spd > 0.5 and not _is_sliding and not _is_diving:
		_bob_phase += delta * (11.0 if horiz_spd > walk_speed + 0.5 else 7.5)
	else:
		_bob_phase = lerpf(_bob_phase, 0.0, clampf(6.0 * delta, 0.0, 1.0))

	var bob_s: float = 1.0 - (_ads_blend * 0.85)
	var reload_drop: float = sin(clampf(1.0 - (_reload_timer / _active_weapon.reload_duration), 0.0, 1.0) * PI) * 0.16 if _is_reloading else 0.0
	var ads_pos: Vector3 = Vector3(0.0, -0.065, -0.22)
	_weapon_pivot.position = Vector3(0.20, -0.17, -0.34).lerp(ads_pos, _ads_blend) + Vector3(sin(_bob_phase) * 0.009 * bob_s, -absf(cos(_bob_phase)) * 0.012 * bob_s - reload_drop, _kick_back * 0.04)
	_weapon_pivot.rotation = Vector3(_kick_back * 0.055 - (0.35 if _is_reloading else 0.0), 0.0, -0.18 if _is_sliding else (0.14 if _is_diving else 0.0))


func _fire_shot(ads_active: bool) -> void:
	var origin: Vector3 = _camera.global_position
	var cam_basis: Basis = _camera.global_transform.basis
	var max_deg: float = _active_weapon.max_spread_deg_ads if ads_active else _active_weapon.max_spread_deg_hip
	var spread_rad: float = deg_to_rad(max_deg * (0.25 + _bloom * 0.75)) * sqrt(randf())
	var roll_ang: float = randf() * TAU
	var dir: Vector3 = (-cam_basis.z).rotated(cam_basis.x, sin(roll_ang) * spread_rad).rotated(cam_basis.y, cos(roll_ang) * spread_rad).normalized()
	var end_pos: Vector3 = origin + dir * _active_weapon.range_m
	var start_pos: Vector3 = _muzzle_flash.global_position if _muzzle_flash != null else (origin + dir * 0.45)

	var hit: Dictionary = _ray_hit(origin, end_pos, SHOT_COLLISION_MASK)
	if hit.is_empty():
		shot_fired.emit(start_pos, end_pos, false, false, false, false)
		return
	var hit_pos: Vector3 = hit["position"] as Vector3
	var collider: Object = hit["collider"] as Object
	if collider != null and collider.has_meta("target_ref"):
		var target_node: Node = collider.get_meta("target_ref") as Node
		var is_head: bool = bool(collider.get_meta("is_head", false))
		var dmg: float = _active_weapon.damage * (_active_weapon.headshot_mult if is_head else 1.0)
		var is_kill: bool = bool(target_node.call("apply_hit", dmg, is_head, hit_pos)) if (target_node != null and target_node.has_method("apply_hit")) else false
		hit_confirmed.emit(is_head, is_kill)
		shot_fired.emit(start_pos, hit_pos, false, true, is_head, is_kill)
		return
	shot_fired.emit(start_pos, hit_pos, true, false, false, false)


func _emit_reticle(force: bool) -> void:
	var ads_now: bool = _ads_blend > 0.55
	var settled_zero: bool = _bloom == 0.0 and _last_emitted_bloom > 0.0
	if force or ads_now != _last_emitted_ads or settled_zero or absf(_bloom - _last_emitted_bloom) > 0.06:
		_last_emitted_bloom = _bloom
		_last_emitted_ads = ads_now
		reticle_updated.emit(_bloom, ads_now)


func get_stance_label() -> String:
	if _is_mantling: return "MANTLE"
	if _is_diving: return "DIVE"
	if _is_sliding: return "SLIDE"
	if _is_prone: return "PRONE"
	if not is_on_floor(): return "AIR"
	if _is_crouching: return "CROUCH"
	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	if horiz_spd < 0.25: return "IDLE"
	if _is_sprinting_intent() and horiz_spd > walk_speed + 0.5: return "SPRINT"
	return "WALK"


func _emit_stance_if_changed() -> void:
	var label: String = get_stance_label()
	if label != _last_stance_label:
		_last_stance_label = label
		stance_changed.emit(label)


func _emit_weapon_state() -> void:
	weapon_state_changed.emit(_ammo_mag, _ammo_reserve, _is_reloading, _is_ads_active())
