extends CharacterBody3D

# Emitted whenever movement stance changes ("IDLE", "WALK", "SPRINT", "CROUCH", "SLIDE", "PRONE", "DIVE", "AIR", "MANTLE").
signal stance_changed(stance_label: String)
# Emitted whenever weapon ammo/reload/ADS state changes.
signal weapon_state_changed(mag: int, reserve: int, reloading: bool, ads_active: bool)
# Emitted with normalized reticle bloom (0.0 = tight, 1.0 = wide) and ADS flag.
signal reticle_updated(bloom: float, ads_active: bool)
# Emitted on every fired round for pooled tracers and impact puffs.
signal shot_fired(start_pos: Vector3, end_pos: Vector3, hit_world: bool, hit_target: bool, is_headshot: bool, is_kill: bool)
# Emitted whenever a round strikes a target hitbox.
signal hit_confirmed(is_headshot: bool, is_kill: bool)

# Movement tuning (meters / seconds) aligned with grounded tactical pacing.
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

# Capsule & camera heights (capsule bottom sits at local y = 0.0 for clean ledge math).
# PRONE_HEIGHT must stay >= 2 * CAPSULE_RADIUS (0.76) so CapsuleShape3D stays valid.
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

# Auto-mantle probe dimensions (feet-relative).
const MANTLE_MIN_HEIGHT: float = 0.45
const MANTLE_MAX_HEIGHT: float = 1.55
const MANTLE_WALL_DIST: float = 0.92
const MANTLE_TOP_OFFSET: float = 0.46
const MANTLE_DURATION: float = 0.26

# Look & stubbed weapon tuning.
@export var touch_look_sensitivity: float = 0.0046
@export var mouse_look_sensitivity: float = 0.0022
@export var ads_sensitivity_scale: float = 0.52

const BASE_FOV: float = 75.0
const SPRINT_FOV: float = 82.0
const MAX_PITCH_RAD: float = 1.38
const SFX_MIX_RATE: int = 22050

const WeaponStatsScript: GDScript = preload("res://scripts/weapon_stats.gd")

# Collision masks: layer 1 = static yard geometry, layer 2 = player, layer 3 (value 4) = targets.
const WORLD_COLLISION_MASK: int = 1
const SHOT_COLLISION_MASK: int = 5

# Scene nodes constructed in code to keep scenes minimal and immune to SubResource errors.
var _collider: CollisionShape3D
var _capsule: CapsuleShape3D
var _head: Node3D
var _camera: Camera3D
var _weapon_pivot: Node3D
var _muzzle_flash: MeshInstance3D
var _sfx_shot_player: AudioStreamPlayer
var _sfx_hit_player: AudioStreamPlayer
var _sfx_shot: AudioStreamWAV
var _sfx_hit: AudioStreamWAV
var _sfx_head: AudioStreamWAV

# Touch & desktop input state.
var _touch_move: Vector2 = Vector2.ZERO
var _touch_sprint: bool = false
var _touch_look_queue: Vector2 = Vector2.ZERO
var _touch_firing: bool = false
var _touch_hip_firing: bool = false
var _touch_ads: bool = false
var _desktop_firing: bool = false
var _desktop_ads: bool = false
var _desktop_enabled: bool = false

# Locomotion state.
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

# Mantle interpolation state.
var _is_mantling: bool = false
var _mantle_timer: float = 0.0
var _mantle_start: Vector3 = Vector3.ZERO
var _mantle_mid: Vector3 = Vector3.ZERO
var _mantle_end: Vector3 = Vector3.ZERO

# Active weapon profile & feedback state.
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
	# Keep desktop mouse capture strictly off on touch devices.
	_desktop_enabled = not DisplayServer.is_touchscreen_available()
	_init_weapons()
	_build_player_rig()
	_build_sfx_bank()
	_emit_weapon_state()


func _init_weapons() -> void:
	_weapons.clear()
	for entry: Variant in WeaponStatsScript.get_roster():
		var w: WeaponStats = entry as WeaponStats
		if w != null:
			_weapons.append(w)
	_weapon_idx = 0
	_active_weapon = _weapons[0]
	_ammo_mag = _active_weapon.mag_size
	_ammo_reserve = 999


func _build_sfx_bank() -> void:
	_sfx_shot = _make_shot_wav(0.09)
	_sfx_hit = _make_ping_wav(0.04, 950.0, 0.0, 70.0, 0.60)
	_sfx_head = _make_ping_wav(0.07, 1650.0, 2475.0, 46.0, 0.72)

	_sfx_shot_player = AudioStreamPlayer.new()
	_sfx_shot_player.max_polyphony = 4
	_sfx_shot_player.volume_db = -6.0
	_sfx_shot_player.stream = _sfx_shot
	add_child(_sfx_shot_player)

	_sfx_hit_player = AudioStreamPlayer.new()
	_sfx_hit_player.max_polyphony = 2
	_sfx_hit_player.volume_db = -4.0
	_sfx_hit_player.stream = _sfx_hit
	add_child(_sfx_hit_player)


func _make_shot_wav(duration: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SFX_MIX_RATE))
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SFX_MIX_RATE)
		var env: float = exp(-t * 42.0)
		var raw_noise: float = randf_range(-1.0, 1.0)
		# Light one-pole low-pass keeps the burst punchy instead of harsh hiss.
		prev = lerpf(prev, raw_noise, 0.42)
		var thump: float = sin(TAU * 135.0 * t) * exp(-t * 32.0) * 0.45
		var sample: float = clampf((prev * 0.90 + thump) * env * 0.92, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SFX_MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _make_ping_wav(duration: float, freq_a: float, freq_b: float, decay: float, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * float(SFX_MIX_RATE))
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	for i: int in range(count):
		var t: float = float(i) / float(SFX_MIX_RATE)
		var env: float = exp(-t * decay)
		var sig: float = sin(TAU * freq_a * t)
		if freq_b > 0.0:
			sig += sin(TAU * freq_b * t) * 0.28
		var sample: float = clampf(sig * env * gain, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SFX_MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


func get_weapon_name() -> String:
	return _active_weapon.display_name if _active_weapon != null else "CARBINE"


func set_active_weapon_index(idx: int) -> void:
	if _weapons.is_empty():
		return
	var wrapped: int = posmod(idx, _weapons.size())
	_weapon_idx = wrapped
	_active_weapon = _weapons[_weapon_idx]
	_ammo_mag = _active_weapon.mag_size
	_ammo_reserve = 999
	_is_reloading = false
	_reload_timer = 0.0
	_fire_cd = 0.0
	_bloom = 0.0
	_last_emitted_bloom = -1.0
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

	# Simple matte greybox weapon block (replaced by real weapon scenes in a later PR).
	_weapon_pivot = Node3D.new()
	_camera.add_child(_weapon_pivot)

	var body_mat: StandardMaterial3D = StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.16, 0.18, 0.20)
	body_mat.roughness = 0.55

	var accent_mat: StandardMaterial3D = StandardMaterial3D.new()
	accent_mat.albedo_color = Color(0.32, 0.34, 0.30)
	accent_mat.roughness = 0.65

	var receiver: MeshInstance3D = MeshInstance3D.new()
	var rec_mesh: BoxMesh = BoxMesh.new()
	rec_mesh.size = Vector3(0.055, 0.070, 0.36)
	receiver.mesh = rec_mesh
	receiver.material_override = body_mat
	receiver.position = Vector3(0.0, 0.0, -0.06)
	receiver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_weapon_pivot.add_child(receiver)

	var barrel: MeshInstance3D = MeshInstance3D.new()
	var bar_mesh: BoxMesh = BoxMesh.new()
	bar_mesh.size = Vector3(0.028, 0.032, 0.26)
	barrel.mesh = bar_mesh
	barrel.material_override = accent_mat
	barrel.position = Vector3(0.0, 0.010, -0.35)
	barrel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_weapon_pivot.add_child(barrel)

	var sight: MeshInstance3D = MeshInstance3D.new()
	var sight_mesh: BoxMesh = BoxMesh.new()
	sight_mesh.size = Vector3(0.036, 0.028, 0.05)
	sight.mesh = sight_mesh
	sight.material_override = body_mat
	sight.position = Vector3(0.0, 0.048, -0.05)
	sight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_weapon_pivot.add_child(sight)

	# Tiny unshaded flash cube for dry-fire visual feedback (no extra OmniLight cost).
	var flash_mat: StandardMaterial3D = StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.albedo_color = Color(1.0, 0.78, 0.35)

	_muzzle_flash = MeshInstance3D.new()
	var flash_mesh: BoxMesh = BoxMesh.new()
	flash_mesh.size = Vector3(0.075, 0.075, 0.14)
	_muzzle_flash.mesh = flash_mesh
	_muzzle_flash.material_override = flash_mat
	_muzzle_flash.position = Vector3(0.0, 0.010, -0.53)
	_muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_muzzle_flash.visible = false
	_weapon_pivot.add_child(_muzzle_flash)


# --- External hooks called by TouchControls signals ---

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


func trigger_jump_or_mantle() -> void:
	if _is_mantling or _is_diving:
		return
	if _is_prone:
		if _dive_recover_timer > 0.0:
			return
		if _has_clearance(STAND_HEIGHT):
			_is_prone = false
			_is_crouching = false
		elif _has_clearance(CROUCH_HEIGHT):
			_is_prone = false
			_is_crouching = true
		return
	# Standing up from crouch/slide takes priority only if blocked from mantling.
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
		if _dive_recover_timer > 0.0:
			return
		if _has_clearance(CROUCH_HEIGHT):
			_is_prone = false
			_is_crouching = true
		return
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var want_forward: bool = _get_move_input().y < -0.45
	if is_on_floor() and not _is_sliding and _slide_cd_timer <= 0.0 and _is_sprinting_intent() and want_forward and horiz_speed > walk_speed * 1.05:
		_start_slide()
		return
	if _is_sliding:
		_is_sliding = false
		_is_crouching = true
		return
	if _is_crouching:
		if _has_clearance(STAND_HEIGHT):
			_is_crouching = false
	else:
		_is_crouching = true


func trigger_prone_or_dive() -> void:
	if _is_mantling or _is_diving:
		return
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var want_forward: bool = _get_move_input().y < -0.45
	if not _is_prone and is_on_floor() and _dive_cd_timer <= 0.0 and _is_sprinting_intent() and want_forward and horiz_speed > walk_speed * 1.05:
		_start_dive()
		return
	if _is_prone:
		if _dive_recover_timer > 0.0:
			return
		if _has_clearance(STAND_HEIGHT):
			_is_prone = false
			_is_crouching = false
		elif _has_clearance(CROUCH_HEIGHT):
			_is_prone = false
			_is_crouching = true
		return
	_is_sliding = false
	_is_crouching = false
	_is_prone = true


func toggle_ads() -> void:
	_touch_ads = not _touch_ads
	_emit_weapon_state()


func trigger_reload() -> void:
	if _active_weapon == null:
		return
	if _is_reloading or _is_diving or _ammo_mag >= _active_weapon.mag_size or _ammo_reserve <= 0:
		return
	_is_reloading = true
	_reload_timer = _active_weapon.reload_duration
	_touch_ads = false
	_desktop_ads = false
	_emit_weapon_state()


# --- Desktop testing fallback (disabled on real touchscreens) ---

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
			_emit_weapon_state()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var sens_scale: float = ads_sensitivity_scale if _is_ads_active() else 1.0
		_apply_look_rad(-mm.relative.x * mouse_look_sensitivity * sens_scale, -mm.relative.y * mouse_look_sensitivity * sens_scale)
	elif event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			match ke.keycode:
				KEY_SPACE:
					trigger_jump_or_mantle()
				KEY_C:
					trigger_crouch_or_slide()
				KEY_Z:
					trigger_prone_or_dive()
				KEY_R:
					trigger_reload()
				KEY_ESCAPE:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	_consume_touch_look()
	if _slide_cd_timer > 0.0:
		_slide_cd_timer = maxf(0.0, _slide_cd_timer - delta)
	if _dive_cd_timer > 0.0:
		_dive_cd_timer = maxf(0.0, _dive_cd_timer - delta)
	if _dive_recover_timer > 0.0:
		_dive_recover_timer = maxf(0.0, _dive_recover_timer - delta)
	if _is_mantling:
		_update_mantle(delta)
	else:
		_update_locomotion(delta)
	_update_capsule_and_camera(delta)
	_update_weapon_stub(delta)
	_emit_stance_if_changed()


func _consume_touch_look() -> void:
	if _touch_look_queue == Vector2.ZERO:
		return
	var sens_scale: float = ads_sensitivity_scale if _is_ads_active() else 1.0
	_apply_look_rad(-_touch_look_queue.x * touch_look_sensitivity * sens_scale, -_touch_look_queue.y * touch_look_sensitivity * sens_scale)
	_touch_look_queue = Vector2.ZERO


func _apply_look_rad(dyaw: float, dpitch: float) -> void:
	_yaw += dyaw
	_pitch = clampf(_pitch + dpitch, -MAX_PITCH_RAD, MAX_PITCH_RAD)
	rotation.y = _yaw


func _get_move_input() -> Vector2:
	var mv: Vector2 = _touch_move
	if _desktop_enabled:
		var key_x: float = 0.0
		var key_y: float = 0.0
		if Input.is_physical_key_pressed(KEY_A):
			key_x -= 1.0
		if Input.is_physical_key_pressed(KEY_D):
			key_x += 1.0
		if Input.is_physical_key_pressed(KEY_W):
			key_y -= 1.0
		if Input.is_physical_key_pressed(KEY_S):
			key_y += 1.0
		var kb: Vector2 = Vector2(key_x, key_y)
		if kb.length() > 0.01:
			mv = kb.normalized()
	if mv.length() > 1.0:
		mv = mv.normalized()
	return mv


func _is_sprinting_intent() -> bool:
	var desktop_shift: bool = _desktop_enabled and Input.is_physical_key_pressed(KEY_SHIFT)
	return (_touch_sprint or desktop_shift) and not _is_ads_active() and not _is_reloading and not _is_prone and not _is_diving


func _is_ads_active() -> bool:
	return (_touch_ads or _desktop_ads) and not _is_reloading and not _is_mantling and not _is_diving


func _start_slide() -> void:
	_is_sliding = true
	_is_crouching = true
	_is_prone = false
	_slide_timer = slide_duration
	_slide_cd_timer = slide_cooldown
	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	_slide_dir = forward.normalized()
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
	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	_dive_dir = forward.normalized()
	velocity.x = _dive_dir.x * dive_speed
	velocity.z = _dive_dir.z * dive_speed
	velocity.y = dive_jump_velocity
	_emit_weapon_state()


func _update_locomotion(delta: float) -> void:
	var move_in: Vector2 = _get_move_input()
	var wish_dir: Vector3 = (global_transform.basis * Vector3(move_in.x, 0.0, move_in.y))
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	# Auto-mantle when pressing forward into a climbable ledge while airborne (disabled while diving/prone).
	if not is_on_floor() and not _is_diving and not _is_prone and move_in.y < -0.5 and velocity.y > -5.0:
		if _try_start_mantle():
			return

	# Gravity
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
		var slide_spd: float = lerpf(slide_start_speed, slide_end_speed, t * t)
		# Small lateral steering so knee-slides feel responsive around cover corners.
		var steer: Vector3 = global_transform.basis.x * (move_in.x * 0.65)
		var slide_vel: Vector3 = (_slide_dir * slide_spd) + steer
		velocity.x = slide_vel.x
		velocity.z = slide_vel.z
		if _slide_timer <= 0.0 or not is_on_floor():
			_is_sliding = false
			if _has_clearance(STAND_HEIGHT) and _is_sprinting_intent():
				_is_crouching = false
	else:
		var target_speed: float = walk_speed
		var rate: float = air_accel if not is_on_floor() else (ground_accel if move_in.length() > 0.05 else ground_friction)
		if _dive_recover_timer > 0.0:
			target_speed = 0.0
			rate = ground_friction * 0.75
		elif _is_prone:
			target_speed = prone_speed
		elif _is_crouching:
			target_speed = crouch_speed
		elif _is_sprinting_intent() and move_in.y < -0.35:
			target_speed = sprint_speed
		if _is_ads_active():
			target_speed *= 0.68
		var horiz: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
		var target_vel: Vector3 = wish_dir * target_speed * move_in.length()
		horiz = horiz.lerp(target_vel, clampf(rate * delta, 0.0, 1.0))
		velocity.x = horiz.x
		velocity.z = horiz.z

	move_and_slide()

	# Exit dive cleanly on touchdown after leaving the ground, or after safety timeout.
	if _is_diving and ((_dive_left_ground and is_on_floor()) or _dive_timer >= DIVE_MAX_DURATION):
		_is_diving = false
		_dive_recover_timer = dive_recover_duration


# Three-ray + headroom ledge probe:
# 1) wall face forward at shin/waist, 2) clear space at max mantle height,
# 3) downward cast onto flat top surface, 4) overhead clearance check at landing spot.
func _try_start_mantle() -> bool:
	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		return false
	forward = forward.normalized()

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude: Array[RID] = [get_rid()]

	# Ray 1: forward wall probe.
	var wall_from: Vector3 = global_position + Vector3(0.0, 0.65, 0.0)
	var wall_to: Vector3 = wall_from + forward * MANTLE_WALL_DIST
	var q_wall: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(wall_from, wall_to, WORLD_COLLISION_MASK, exclude)
	var hit_wall: Dictionary = space.intersect_ray(q_wall)
	if hit_wall.is_empty():
		return false
	var wall_normal: Vector3 = hit_wall["normal"] as Vector3
	if absf(wall_normal.y) > 0.45:
		return false

	# Ray 2: make sure the obstacle is not a tall full wall.
	var high_from: Vector3 = global_position + Vector3(0.0, MANTLE_MAX_HEIGHT + 0.35, 0.0)
	var high_to: Vector3 = high_from + forward * (MANTLE_WALL_DIST + 0.25)
	var q_high: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(high_from, high_to, WORLD_COLLISION_MASK, exclude)
	if not space.intersect_ray(q_high).is_empty():
		return false

	# Ray 3: cast down onto the ledge top just past the wall hit point.
	var wall_pos: Vector3 = hit_wall["position"] as Vector3
	var into_wall: Vector3 = -Vector3(wall_normal.x, 0.0, wall_normal.z).normalized()
	var top_xz: Vector3 = wall_pos + into_wall * MANTLE_TOP_OFFSET
	var top_from: Vector3 = Vector3(top_xz.x, global_position.y + MANTLE_MAX_HEIGHT + 0.30, top_xz.z)
	var top_to: Vector3 = Vector3(top_xz.x, global_position.y + MANTLE_MIN_HEIGHT - 0.10, top_xz.z)
	var q_top: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(top_from, top_to, WORLD_COLLISION_MASK, exclude)
	var hit_top: Dictionary = space.intersect_ray(q_top)
	if hit_top.is_empty():
		return false
	var top_normal: Vector3 = hit_top["normal"] as Vector3
	if top_normal.y < 0.70:
		return false
	var top_pos: Vector3 = hit_top["position"] as Vector3
	var climb_h: float = top_pos.y - global_position.y
	if climb_h < MANTLE_MIN_HEIGHT or climb_h > MANTLE_MAX_HEIGHT:
		return false

	# Ray 4: verify landing point has standing or crouch headroom.
	var land_from: Vector3 = top_pos + Vector3(0.0, 0.15, 0.0)
	var land_to: Vector3 = top_pos + Vector3(0.0, STAND_HEIGHT, 0.0)
	var q_head: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(land_from, land_to, WORLD_COLLISION_MASK, exclude)
	if not space.intersect_ray(q_head).is_empty():
		# Allow mantling into crouch if at least crouch height fits.
		var q_crouch: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(land_from, top_pos + Vector3(0.0, CROUCH_HEIGHT + 0.05, 0.0), WORLD_COLLISION_MASK, exclude)
		if not space.intersect_ray(q_crouch).is_empty():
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
	# Two-phase smoothstep: lift vertically past the lip first, then pull forward onto top.
	if t < 0.55:
		var u: float = smoothstep(0.0, 1.0, t / 0.55)
		global_position = _mantle_start.lerp(_mantle_mid, u)
	else:
		var v: float = smoothstep(0.0, 1.0, (t - 0.55) / 0.45)
		global_position = _mantle_mid.lerp(_mantle_end, v)
	if t >= 1.0:
		_is_mantling = false
		global_position = _mantle_end
		velocity = Vector3.ZERO


func _has_clearance(target_height: float) -> bool:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude: Array[RID] = [get_rid()]
	var from: Vector3 = global_position + Vector3(0.0, PRONE_HEIGHT * 0.65, 0.0)
	var to: Vector3 = global_position + Vector3(0.0, target_height + 0.04, 0.0)
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, WORLD_COLLISION_MASK, exclude)
	return space.intersect_ray(q).is_empty()


func _update_capsule_and_camera(delta: float) -> void:
	var target_h: float = PRONE_HEIGHT if (_is_diving or _is_prone) else (SLIDE_HEIGHT if _is_sliding else (CROUCH_HEIGHT if _is_crouching else STAND_HEIGHT))
	var target_eye: float = DIVE_EYE_Y if _is_diving else (PRONE_EYE_Y if _is_prone else (SLIDE_EYE_Y if _is_sliding else (CROUCH_EYE_Y if _is_crouching else STAND_EYE_Y)))
	_current_height = lerpf(_current_height, target_h, clampf(14.0 * delta, 0.0, 1.0))
	_current_eye_y = lerpf(_current_eye_y, target_eye, clampf(14.0 * delta, 0.0, 1.0))
	_capsule.height = _current_height
	_collider.position.y = _current_height * 0.5
	_head.position.y = _current_eye_y

	# Smooth recoil decay and subtle pitch/roll tilt during slide or dolphin dive.
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, clampf(12.0 * delta, 0.0, 1.0))
	var target_dive_pitch: float = -0.12 if _is_diving else 0.0
	_dive_pitch_offset = lerpf(_dive_pitch_offset, target_dive_pitch, clampf(12.0 * delta, 0.0, 1.0))
	var target_roll: float = deg_to_rad(-4.5) if _is_sliding else (deg_to_rad(3.5) if _is_diving else 0.0)
	_camera.rotation.x = clampf(_pitch + _recoil_pitch + _dive_pitch_offset, -MAX_PITCH_RAD, MAX_PITCH_RAD)
	_camera.rotation.z = lerpf(_camera.rotation.z, target_roll, clampf(10.0 * delta, 0.0, 1.0))

	# FOV blend (ADS zooms in; sprint/slide/dive widen smoothly without snapping on jump).
	var ads_target: float = 1.0 if _is_ads_active() else 0.0
	_ads_blend = lerpf(_ads_blend, ads_target, clampf(14.0 * delta, 0.0, 1.0))
	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	var sprinting_fast: bool = _is_sprinting_intent() and horiz_spd > walk_speed + 0.8
	var target_base_fov: float = SPRINT_FOV if (sprinting_fast or _is_sliding or _is_diving) else BASE_FOV
	_current_base_fov = lerpf(_current_base_fov, target_base_fov, clampf(8.0 * delta, 0.0, 1.0))
	var target_ads_fov: float = _active_weapon.ads_fov if _active_weapon != null else 50.0
	_camera.fov = lerpf(_current_base_fov, target_ads_fov, _ads_blend)


func _update_weapon_stub(delta: float) -> void:
	if _active_weapon == null:
		return
	if _fire_cd > 0.0:
		_fire_cd = maxf(0.0, _fire_cd - delta)
	if _muzzle_timer > 0.0:
		_muzzle_timer = maxf(0.0, _muzzle_timer - delta)
	_muzzle_flash.visible = _muzzle_timer > 0.0

	if _is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			var need: int = _active_weapon.mag_size - _ammo_mag
			var take: int = mini(need, _ammo_reserve)
			_ammo_mag += take
			_ammo_reserve -= take
			_is_reloading = false
			_emit_weapon_state()

	# Hitscan firing loop (recoil kick + muzzle flash + reticle bloom + raycast + pooled FX signals).
	var firing_now: bool = _touch_firing or _touch_hip_firing or _desktop_firing
	if firing_now and not _is_reloading and not _is_mantling and _fire_cd <= 0.0:
		if _ammo_mag > 0:
			var ads_firing: bool = _is_ads_active()
			_ammo_mag -= 1
			_fire_cd = _active_weapon.fire_interval
			_muzzle_timer = 0.045
			_kick_back = 1.0
			_fire_shot(ads_firing)
			_recoil_pitch += _active_weapon.recoil_pitch_ads if ads_firing else _active_weapon.recoil_pitch_hip
			_bloom = minf(1.0, _bloom + (_active_weapon.bloom_per_shot_ads if ads_firing else _active_weapon.bloom_per_shot_hip))
			_emit_weapon_state()
		else:
			trigger_reload()

	_kick_back = lerpf(_kick_back, 0.0, clampf(16.0 * delta, 0.0, 1.0))

	# Reticle bloom reflects movement speed + firing kick; emit only when visibly changed.
	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	var move_bloom: float = clampf(horiz_spd / sprint_speed, 0.0, 1.0) * (0.20 if _is_ads_active() else 0.55)
	_bloom = lerpf(_bloom, move_bloom, clampf(8.0 * delta, 0.0, 1.0))
	var ads_now: bool = _ads_blend > 0.55
	if absf(_bloom - _last_emitted_bloom) > 0.005 or ads_now != _last_emitted_ads:
		_last_emitted_bloom = _bloom
		_last_emitted_ads = ads_now
		reticle_updated.emit(_bloom, ads_now)

	# Simple viewmodel bob + ADS centering + reload dip.
	if is_on_floor() and horiz_spd > 0.5 and not _is_sliding and not _is_diving:
		_bob_phase += delta * (11.0 if horiz_spd > walk_speed + 0.5 else 7.5)
	else:
		_bob_phase = lerpf(_bob_phase, 0.0, clampf(6.0 * delta, 0.0, 1.0))

	var bob_scale: float = 1.0 - (_ads_blend * 0.85)
	var bob_x: float = sin(_bob_phase) * 0.009 * bob_scale
	var bob_y: float = absf(cos(_bob_phase)) * 0.012 * bob_scale
	var hip_pos: Vector3 = Vector3(0.20, -0.17, -0.34)
	var ads_pos: Vector3 = Vector3(0.0, -0.065, -0.22)
	var reload_drop: float = 0.0
	if _is_reloading:
		var rt: float = clampf(1.0 - (_reload_timer / _active_weapon.reload_duration), 0.0, 1.0)
		reload_drop = sin(rt * PI) * 0.16

	_weapon_pivot.position = hip_pos.lerp(ads_pos, _ads_blend) + Vector3(bob_x, -bob_y - reload_drop, _kick_back * 0.04)
	_weapon_pivot.rotation = Vector3(_kick_back * 0.055 - (0.35 if _is_reloading else 0.0), 0.0, -0.18 if _is_sliding else (0.14 if _is_diving else 0.0))


func _fire_shot(ads_active: bool) -> void:
	if _sfx_shot_player != null and _sfx_shot != null:
		_sfx_shot_player.stream = _sfx_shot
		_sfx_shot_player.pitch_scale = randf_range(0.94, 1.06)
		_sfx_shot_player.play()

	var origin: Vector3 = _camera.global_position
	var cam_basis: Basis = _camera.global_transform.basis
	var max_deg: float = _active_weapon.max_spread_deg_ads if ads_active else _active_weapon.max_spread_deg_hip
	var spread_deg: float = max_deg * (0.25 + _bloom * 0.75)
	var spread_rad: float = deg_to_rad(spread_deg) * sqrt(randf())
	var roll_ang: float = randf() * TAU
	var dir: Vector3 = -cam_basis.z
	dir = dir.rotated(cam_basis.x, sin(roll_ang) * spread_rad)
	dir = dir.rotated(cam_basis.y, cos(roll_ang) * spread_rad)
	dir = dir.normalized()

	var end_pos: Vector3 = origin + dir * _active_weapon.range_m
	var start_pos: Vector3 = _muzzle_flash.global_position if _muzzle_flash != null else (origin + dir * 0.45 + cam_basis.x * 0.08 - cam_basis.y * 0.06)

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude: Array[RID] = [get_rid()]
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, end_pos, SHOT_COLLISION_MASK, exclude)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		shot_fired.emit(start_pos, end_pos, false, false, false, false)
		return

	var hit_pos: Vector3 = hit["position"] as Vector3
	var collider: Object = hit["collider"] as Object
	if collider != null and collider.has_meta("target_ref"):
		var target_node: Node = collider.get_meta("target_ref") as Node
		var is_head: bool = bool(collider.get_meta("is_head", false))
		var dmg: float = _active_weapon.damage * (_active_weapon.headshot_mult if is_head else 1.0)
		var is_kill: bool = false
		if target_node != null and target_node.has_method("apply_hit"):
			is_kill = bool(target_node.call("apply_hit", dmg, is_head))
		if _sfx_hit_player != null:
			_sfx_hit_player.stream = _sfx_head if is_head else _sfx_hit
			_sfx_hit_player.pitch_scale = randf_range(0.94, 1.06)
			_sfx_hit_player.play()
		hit_confirmed.emit(is_head, is_kill)
		shot_fired.emit(start_pos, hit_pos, false, true, is_head, is_kill)
		return

	shot_fired.emit(start_pos, hit_pos, true, false, false, false)


func get_stance_label() -> String:
	if _is_mantling:
		return "MANTLE"
	if _is_diving:
		return "DIVE"
	if _is_sliding:
		return "SLIDE"
	if _is_prone:
		return "PRONE"
	if not is_on_floor():
		return "AIR"
	if _is_crouching:
		return "CROUCH"
	var horiz_spd: float = Vector2(velocity.x, velocity.z).length()
	if horiz_spd < 0.25:
		return "IDLE"
	if _is_sprinting_intent() and horiz_spd > walk_speed + 0.5:
		return "SPRINT"
	return "WALK"


func _emit_stance_if_changed() -> void:
	var label: String = get_stance_label()
	if label != _last_stance_label:
		_last_stance_label = label
		stance_changed.emit(label)


func _emit_weapon_state() -> void:
	weapon_state_changed.emit(_ammo_mag, _ammo_reserve, _is_reloading, _is_ads_active())
