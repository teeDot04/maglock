extends Control

# Emitted continuously with movement vector (x: strafe, y: -1 forward / +1 back) and sprint state.
signal move_updated(move_vec: Vector2, sprint_active: bool)
# Emitted on touch look drag (right zone OR drag-to-aim on the Fire button).
signal look_dragged(delta_px: Vector2)
# Emitted when the Fire button is pressed or released.
signal fire_changed(is_firing: bool)
# Emitted on Jump / Auto-Mantle button press.
signal jump_pressed
# Emitted on Crouch / Tactical Knee-Slide button press.
signal crouch_pressed
# Emitted on Prone / Dolphin Dive / Stand-Up button press.
signal prone_pressed
# Emitted when the dedicated Hip-Fire button is pressed or released.
signal hip_fire_changed(is_firing: bool)
# Emitted on ADS button tap.
signal ads_toggled
# Emitted on Reload button tap.
signal reload_pressed

# CODM / Delta Force Mobile translucent tactical glass palette (zero external textures).
const COL_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.30)
const COL_BG: Color = Color(0.05, 0.07, 0.10, 0.38)
const COL_BG_ACTIVE: Color = Color(0.95, 0.62, 0.08, 0.38)
const COL_FIRE_BG: Color = Color(0.14, 0.08, 0.08, 0.44)
const COL_FIRE_FILL: Color = Color(0.88, 0.24, 0.16, 0.34)
const COL_FIRE_ACTIVE: Color = Color(0.96, 0.34, 0.16, 0.62)
const COL_BORDER: Color = Color(1.0, 1.0, 1.0, 0.40)
const COL_BORDER_DIM: Color = Color(1.0, 1.0, 1.0, 0.18)
const COL_ACCENT: Color = Color(0.98, 0.68, 0.12, 0.96)
const COL_FIRE_RING: Color = Color(1.0, 0.44, 0.28, 0.90)
const COL_ICON: Color = Color(0.97, 0.98, 0.99, 0.94)
const COL_ICON_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.45)

# Safe top HUD strip kept free of joystick/look captures (protects FPS + profiler toggle row + Update button).
const TOP_HUD_GUARD_Y: float = 96.0
const JOY_DEADZONE: float = 0.14
const SPRINT_LOCK_TRIGGER_Y: float = -0.84
const RELOAD_VISUAL_DURATION: float = 1.40

# Dynamic per-finger touch indices so every gesture works simultaneously without clashes.
var _move_idx: int = -1
var _look_idx: int = -1
var _fire_idx: int = -1
var _hip_fire_idx: int = -1

# Joystick state.
var _joy_radius: float = 62.0
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_default_origin: Vector2 = Vector2.ZERO
var _joy_knob_offset: Vector2 = Vector2.ZERO
var _joy_active: bool = false
var _sprint_locked: bool = false
var _in_lock_zone: bool = false
var _move_vec: Vector2 = Vector2.ZERO
var _sprint_active: bool = false

# Visual feedback state.
var _ads_active: bool = false
var _reloading: bool = false
var _reload_elapsed: float = 0.0
var _stance: String = "IDLE"
var _reticle_bloom: float = 0.0
var _reticle_ads: bool = false
var _jump_flash: float = 0.0
var _crouch_flash: float = 0.0
var _prone_flash: float = 0.0
var _reload_flash: float = 0.0
var _hit_marker_timer: float = 0.0
var _hit_marker_head: bool = false
var _hit_marker_kill: bool = false

# Computed button centers & radii (viewport coordinates, safe-area adjusted).
var _ui_unit: float = 1.0
var _btn_fire_pos: Vector2 = Vector2.ZERO
var _btn_fire_r: float = 52.0
var _btn_hip_fire_pos: Vector2 = Vector2.ZERO
var _btn_hip_fire_r: float = 34.0
var _btn_ads_pos: Vector2 = Vector2.ZERO
var _btn_ads_r: float = 36.0
var _btn_reload_pos: Vector2 = Vector2.ZERO
var _btn_reload_r: float = 32.0
var _btn_jump_pos: Vector2 = Vector2.ZERO
var _btn_jump_r: float = 36.0
var _btn_crouch_pos: Vector2 = Vector2.ZERO
var _btn_crouch_r: float = 36.0
var _btn_prone_pos: Vector2 = Vector2.ZERO
var _btn_prone_r: float = 30.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_recompute_layout)
	_recompute_layout()


func set_weapon_visuals(_mag: int, _reserve: int, reloading: bool, ads_active: bool) -> void:
	if reloading == _reloading and ads_active == _ads_active:
		return
	if reloading and not _reloading:
		_reload_elapsed = 0.0
	elif not reloading:
		_reload_elapsed = 0.0
	_reloading = reloading
	_ads_active = ads_active
	queue_redraw()


func set_stance(stance_label: String) -> void:
	set_stance_visual(stance_label)


func set_stance_visual(stance_label: String) -> void:
	if _stance != stance_label:
		_stance = stance_label
		queue_redraw()


func set_reticle_state(bloom: float, ads_active: bool) -> void:
	if absf(bloom - _reticle_bloom) <= 0.0001 and ads_active == _reticle_ads:
		return
	_reticle_bloom = bloom
	_reticle_ads = ads_active
	queue_redraw()


func set_hit_marker(is_headshot: bool, is_kill: bool) -> void:
	_hit_marker_head = is_headshot
	_hit_marker_kill = is_kill
	_hit_marker_timer = 0.22 if (is_headshot or is_kill) else 0.14
	queue_redraw()


func _process(delta: float) -> void:
	var dirty: bool = false
	if _jump_flash > 0.0:
		_jump_flash = maxf(0.0, _jump_flash - delta * 5.0)
		dirty = true
	if _crouch_flash > 0.0:
		_crouch_flash = maxf(0.0, _crouch_flash - delta * 5.0)
		dirty = true
	if _prone_flash > 0.0:
		_prone_flash = maxf(0.0, _prone_flash - delta * 5.0)
		dirty = true
	if _reload_flash > 0.0:
		_reload_flash = maxf(0.0, _reload_flash - delta * 5.0)
		dirty = true
	if _hit_marker_timer > 0.0:
		_hit_marker_timer = maxf(0.0, _hit_marker_timer - delta)
		dirty = true
	if _reloading:
		_reload_elapsed = minf(_reload_elapsed + delta, RELOAD_VISUAL_DURATION)
		dirty = true
	if dirty:
		queue_redraw()


func _recompute_layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return

	# Convert Android safe area to viewport units (fallback to modest corner padding).
	var pad_l: float = 28.0
	var pad_r: float = 28.0
	var pad_b: float = 22.0
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if win_sz.x > 0 and win_sz.y > 0 and safe.size.x > 0 and safe.size.y > 0:
		var sx: float = vp.x / float(win_sz.x)
		var sy: float = vp.y / float(win_sz.y)
		pad_l = clampf(float(safe.position.x) * sx + 12.0, 20.0, vp.x * 0.12)
		pad_r = clampf(float(win_sz.x - safe.end.x) * sx + 12.0, 20.0, vp.x * 0.12)
		pad_b = clampf(float(win_sz.y - safe.end.y) * sy + 12.0, 16.0, vp.y * 0.10)

	# Scale button sizes gently for compact vs tall landscape phones.
	_ui_unit = clampf(minf(vp.x, vp.y) / 480.0, 0.78, 1.35)
	_joy_radius = 60.0 * _ui_unit
	_btn_fire_r = 46.0 * _ui_unit
	_btn_hip_fire_r = 34.0 * _ui_unit
	_btn_ads_r = 32.0 * _ui_unit
	_btn_reload_r = 28.0 * _ui_unit
	_btn_jump_r = 33.0 * _ui_unit
	_btn_crouch_r = 33.0 * _ui_unit
	_btn_prone_r = 30.0 * _ui_unit

	_joy_default_origin = Vector2(pad_l + 115.0 * _ui_unit, vp.y - pad_b - 102.0 * _ui_unit)
	if not _joy_active and not _sprint_locked:
		_joy_origin = _joy_default_origin

	# Right-thumb CODM / Delta Force ergonomic arc around Fire button.
	_btn_fire_pos = Vector2(vp.x - pad_r - 78.0 * _ui_unit, vp.y - pad_b - 116.0 * _ui_unit)
	_btn_jump_pos = Vector2(vp.x - pad_r - 50.0 * _ui_unit, vp.y - pad_b - 224.0 * _ui_unit)
	_btn_crouch_pos = Vector2(vp.x - pad_r - 136.0 * _ui_unit, vp.y - pad_b - 206.0 * _ui_unit)
	_btn_prone_pos = Vector2(vp.x - pad_r - 210.0 * _ui_unit, vp.y - pad_b - 178.0 * _ui_unit)
	_btn_ads_pos = Vector2(vp.x - pad_r - 174.0 * _ui_unit, vp.y - pad_b - 114.0 * _ui_unit)
	_btn_reload_pos = Vector2(vp.x - pad_r - 148.0 * _ui_unit, vp.y - pad_b - 42.0 * _ui_unit)
	# Upper-left claw-friendly second hip-fire button below TOP_HUD_GUARD_Y.
	_btn_hip_fire_pos = Vector2(pad_l + 68.0 * _ui_unit, maxf(TOP_HUD_GUARD_Y + 46.0 * _ui_unit, vp.y * 0.36))
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event as InputEventScreenTouch
		if te.pressed:
			_handle_touch_down(te.index, te.position)
		else:
			_handle_touch_up(te.index)
	elif event is InputEventScreenDrag:
		var de: InputEventScreenDrag = event as InputEventScreenDrag
		_handle_touch_drag(de.index, de.position, de.relative)


func _handle_touch_down(idx: int, pos: Vector2) -> void:
	# Keep top strip free for FPS HUD and Update button taps.
	if pos.y < TOP_HUD_GUARD_Y:
		return

	var hit_pad: float = 6.0 * _ui_unit

	# Dedicated Hip-Fire button checked before left 45% joystick capture.
	if pos.distance_to(_btn_hip_fire_pos) <= _btn_hip_fire_r + hit_pad and _hip_fire_idx == -1:
		_hip_fire_idx = idx
		hip_fire_changed.emit(true)
		queue_redraw()
		return

	# Action buttons on right side (checked first with modest thumb padding).
	if pos.distance_to(_btn_fire_pos) <= _btn_fire_r + hit_pad and _fire_idx == -1:
		_fire_idx = idx
		fire_changed.emit(true)
		queue_redraw()
		return
	if pos.distance_to(_btn_jump_pos) <= _btn_jump_r + hit_pad:
		_jump_flash = 1.0
		jump_pressed.emit()
		queue_redraw()
		return
	if pos.distance_to(_btn_crouch_pos) <= _btn_crouch_r + hit_pad:
		_crouch_flash = 1.0
		crouch_pressed.emit()
		queue_redraw()
		return
	if pos.distance_to(_btn_prone_pos) <= _btn_prone_r + hit_pad:
		_prone_flash = 1.0
		prone_pressed.emit()
		queue_redraw()
		return
	if pos.distance_to(_btn_ads_pos) <= _btn_ads_r + hit_pad:
		ads_toggled.emit()
		queue_redraw()
		return
	if pos.distance_to(_btn_reload_pos) <= _btn_reload_r + hit_pad:
		_reload_flash = 1.0
		reload_pressed.emit()
		queue_redraw()
		return

	# Left 45%: fused dynamic virtual joystick + sprint lock cancellation.
	var vp: Vector2 = get_viewport_rect().size
	if pos.x < vp.x * 0.45 and _move_idx == -1:
		_move_idx = idx
		_joy_active = true
		_sprint_locked = false
		_in_lock_zone = false
		_joy_origin = pos
		_joy_knob_offset = Vector2.ZERO
		_move_vec = Vector2.ZERO
		_sprint_active = false
		move_updated.emit(_move_vec, _sprint_active)
		queue_redraw()
		return

	# Right 55% empty area: free look-drag zone.
	if _look_idx == -1:
		_look_idx = idx


func _handle_touch_drag(idx: int, pos: Vector2, relative: Vector2) -> void:
	if idx == _move_idx:
		var delta: Vector2 = pos - _joy_origin
		var dist: float = delta.length()
		var clamped_dist: float = minf(dist, _joy_radius)
		var dir: Vector2 = delta / dist if dist > 0.001 else Vector2.ZERO
		_joy_knob_offset = dir * clamped_dist
		var norm: Vector2 = _joy_knob_offset / _joy_radius
		if norm.length() < JOY_DEADZONE:
			_move_vec = Vector2.ZERO
		else:
			_move_vec = norm
		# Directly above the joystick sits the sprint-lock detent.
		_in_lock_zone = norm.y <= SPRINT_LOCK_TRIGGER_Y and absf(norm.x) < 0.65
		_sprint_active = norm.y <= SPRINT_LOCK_TRIGGER_Y
		move_updated.emit(_move_vec, _sprint_active)
		queue_redraw()
		return
	if idx == _hip_fire_idx:
		# Do not forward look-drag from hip-fire button so claw taps never jerk aim.
		return
	if idx == _fire_idx:
		# Allow smooth drag-to-aim while holding the Fire button.
		look_dragged.emit(relative)
		return
	if idx == _look_idx:
		look_dragged.emit(relative)


func _handle_touch_up(idx: int) -> void:
	if idx == _move_idx:
		_move_idx = -1
		if _in_lock_zone:
			# Engaging sprint lock frees the left thumb while running forward.
			_sprint_locked = true
			_joy_active = false
			_in_lock_zone = false
			_joy_knob_offset = Vector2(0.0, -_joy_radius)
			_move_vec = Vector2(0.0, -1.0)
			_sprint_active = true
		else:
			_sprint_locked = false
			_joy_active = false
			_in_lock_zone = false
			_joy_origin = _joy_default_origin
			_joy_knob_offset = Vector2.ZERO
			_move_vec = Vector2.ZERO
			_sprint_active = false
		move_updated.emit(_move_vec, _sprint_active)
		queue_redraw()
		return
	if idx == _hip_fire_idx:
		_hip_fire_idx = -1
		hip_fire_changed.emit(false)
		queue_redraw()
		return
	if idx == _fire_idx:
		_fire_idx = -1
		fire_changed.emit(false)
		queue_redraw()
		return
	if idx == _look_idx:
		_look_idx = -1


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	var center: Vector2 = vp * 0.5
	_draw_crosshair(center)
	if _hit_marker_timer > 0.0:
		_draw_hit_marker(center)
	_draw_joystick()

	var fire_active: bool = _fire_idx != -1
	var slide_ready: bool = _stance == "SPRINT" or _stance == "SLIDE" or (_sprint_active and _move_vec.y < -0.45)
	var crouch_active: bool = _crouch_flash > 0.1 or _stance == "CROUCH" or _stance == "SLIDE"
	var reload_prog: float = clampf(_reload_elapsed / RELOAD_VISUAL_DURATION, 0.0, 1.0) if _reloading else 0.0

	# Fire button (largest CODM / Delta Force signature circle + 3-round icon).
	_draw_tactical_btn(_btn_fire_pos, _btn_fire_r, fire_active, true, false)
	_draw_icon_fire(_btn_fire_pos, _btn_fire_r, fire_active)

	# ADS optic button.
	_draw_tactical_btn(_btn_ads_pos, _btn_ads_r, _ads_active, false, false)
	_draw_icon_ads(_btn_ads_pos, _btn_ads_r, _ads_active)

	# Reload button with live radial sweep while reloading.
	_draw_tactical_btn(_btn_reload_pos, _btn_reload_r, _reload_flash > 0.1 or _reloading, false, false)
	_draw_icon_reload(_btn_reload_pos, _btn_reload_r, _reloading, reload_prog)
	if _reloading:
		draw_arc(_btn_reload_pos, _btn_reload_r + 3.0, -PI * 0.5, -PI * 0.5 + TAU * reload_prog, 32, COL_ACCENT, 2.6, true)

	# Jump / Mantle button.
	_draw_tactical_btn(_btn_jump_pos, _btn_jump_r, _jump_flash > 0.1, false, false)
	_draw_icon_jump(_btn_jump_pos, _btn_jump_r)

	# Contextual Crouch / Tactical Knee-Slide button.
	_draw_tactical_btn(_btn_crouch_pos, _btn_crouch_r, crouch_active, false, slide_ready and not crouch_active)
	_draw_icon_crouch_or_slide(_btn_crouch_pos, _btn_crouch_r, slide_ready)

	# Contextual Prone / Dolphin Dive / Stand-Up button.
	var prone_active: bool = _prone_flash > 0.1 or _stance == "PRONE" or _stance == "DIVE"
	var dive_ready: bool = _stance == "SPRINT"
	_draw_tactical_btn(_btn_prone_pos, _btn_prone_r, prone_active, false, dive_ready and not prone_active)
	_draw_icon_prone_or_dive(_btn_prone_pos, _btn_prone_r, _stance)

	# Upper-left dedicated Hip-Fire button.
	var hip_fire_active: bool = _hip_fire_idx != -1
	_draw_tactical_btn(_btn_hip_fire_pos, _btn_hip_fire_r, hip_fire_active, true, false)
	_draw_icon_hip_fire(_btn_hip_fire_pos, _btn_hip_fire_r, hip_fire_active)


func _draw_crosshair(c: Vector2) -> void:
	var gap: float = (4.0 if _reticle_ads else 7.0) + _reticle_bloom * 16.0
	var line_len: float = 5.0 if _reticle_ads else 8.5
	var alpha: float = 0.48 if _reticle_ads else 0.90
	var shadow_col: Color = Color(0.0, 0.0, 0.0, 0.45 * alpha)
	var ret_col: Color = Color(0.98, 0.98, 0.98, alpha)

	# Dark backing outline keeps the reticle razor sharp on bright sky and dark concrete alike.
	var dirs: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
	for d: Vector2 in dirs:
		var a: Vector2 = c + d * gap
		var b: Vector2 = c + d * (gap + line_len)
		draw_line(a, b, shadow_col, 3.4, true)
		draw_line(a, b, ret_col, 1.7, true)

	draw_circle(c, 2.8, shadow_col)
	draw_circle(c, 1.6, COL_ACCENT if _reticle_ads else ret_col)


func _draw_hit_marker(c: Vector2) -> void:
	var max_t: float = 0.22 if (_hit_marker_head or _hit_marker_kill) else 0.14
	var t: float = clampf(_hit_marker_timer / max_t, 0.0, 1.0)
	var col: Color
	if _hit_marker_kill:
		col = Color(0.98, 0.28, 0.22, t)
	elif _hit_marker_head:
		col = Color(COL_ACCENT.r, COL_ACCENT.g, COL_ACCENT.b, t)
	else:
		col = Color(1.0, 1.0, 1.0, t)
	var shadow_col: Color = Color(0.0, 0.0, 0.0, 0.45 * t)
	var inner: float = (6.0 if (_hit_marker_head or _hit_marker_kill) else 5.0) + (1.0 - t) * 3.5
	var seg_len: float = 8.5 if (_hit_marker_head or _hit_marker_kill) else 6.5
	var width: float = 2.6 if (_hit_marker_head or _hit_marker_kill) else 2.1
	var diag: float = 0.70710678
	var dirs: Array[Vector2] = [
		Vector2(-diag, -diag),
		Vector2(diag, -diag),
		Vector2(-diag, diag),
		Vector2(diag, diag),
	]
	for d: Vector2 in dirs:
		var a: Vector2 = c + d * inner
		var b: Vector2 = c + d * (inner + seg_len)
		draw_line(a, b, shadow_col, width + 1.4, true)
		draw_line(a, b, col, width, true)


func _draw_joystick() -> void:
	var show_strong: bool = _joy_active or _sprint_locked
	var alpha_scale: float = 0.92 if show_strong else 0.40
	var origin: Vector2 = _joy_origin if show_strong else _joy_default_origin

	# Subtle backing ring + frosted disc.
	draw_circle(origin, _joy_radius + 2.0, Color(0.0, 0.0, 0.0, 0.14 * alpha_scale))
	draw_circle(origin, _joy_radius, Color(0.05, 0.07, 0.10, 0.24 * alpha_scale + 0.06))
	draw_arc(origin, _joy_radius, 0.0, TAU, 44, Color(1.0, 1.0, 1.0, 0.36 * alpha_scale + 0.10), 1.6, true)
	draw_arc(origin, _joy_radius * 0.56, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.14 * alpha_scale), 1.0, true)

	# 4 compass chevron ticks along the outer ring (CODM / Delta Force feel).
	var tick_col: Color = Color(1.0, 1.0, 1.0, 0.52 * alpha_scale)
	var tick_len: float = 4.5 * _ui_unit
	for angle: float in [-PI * 0.5, 0.0, PI * 0.5, PI]:
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		var tan_v: Vector2 = Vector2(-dir.y, dir.x)
		var tip: Vector2 = origin + dir * (_joy_radius - 3.0 * _ui_unit)
		var l_pt: Vector2 = origin + dir * (_joy_radius - 3.0 * _ui_unit - tick_len) + tan_v * (tick_len * 0.9)
		var r_pt: Vector2 = origin + dir * (_joy_radius - 3.0 * _ui_unit - tick_len) - tan_v * (tick_len * 0.9)
		var col: Color = COL_ACCENT if (angle < -0.5 and (_sprint_active or _sprint_locked)) else tick_col
		draw_polyline(PackedVector2Array([l_pt, tip, r_pt]), col, 1.8, true)

	# Vertical sprint rail + lock detent directly above joystick while active/locked.
	if show_strong:
		var lock_dist: float = _joy_radius + 36.0 * _ui_unit
		var lock_pos: Vector2 = origin + Vector2(0.0, -lock_dist)
		var lock_r: float = 17.5 * _ui_unit
		var lock_hot: bool = _in_lock_zone or _sprint_locked

		# Guide rail connecting ring top to lock badge.
		var rail_bot: Vector2 = origin + Vector2(0.0, -_joy_radius - 2.0)
		var rail_top: Vector2 = lock_pos + Vector2(0.0, lock_r + 2.0)
		draw_line(rail_bot, rail_top, COL_ACCENT if lock_hot else Color(1.0, 1.0, 1.0, 0.28), 2.0, true)

		# Small upward guide chevrons between ring and lock badge.
		var mid_y: float = lerpf(rail_bot.y, rail_top.y, 0.5)
		var cw: float = 4.5 * _ui_unit
		draw_polyline(
			PackedVector2Array([
				Vector2(origin.x - cw, mid_y + 2.5 * _ui_unit),
				Vector2(origin.x, mid_y - 2.0 * _ui_unit),
				Vector2(origin.x + cw, mid_y + 2.5 * _ui_unit),
			]),
			COL_ACCENT if lock_hot else Color(1.0, 1.0, 1.0, 0.50),
			1.6,
			true
		)

		# Sprint-lock circular badge.
		draw_circle(lock_pos + Vector2(0.0, 1.5), lock_r + 1.5, COL_SHADOW)
		draw_circle(lock_pos, lock_r, COL_BG_ACTIVE if lock_hot else COL_BG)
		draw_arc(lock_pos, lock_r, 0.0, TAU, 28, COL_ACCENT if lock_hot else COL_BORDER, 1.8, true)
		_draw_icon_sprint_lock(lock_pos, lock_r, _sprint_locked)

	# Thumb knob with concentric tactical cap.
	var knob_r: float = 22.0 * _ui_unit
	var knob_pos: Vector2 = origin + _joy_knob_offset
	var sprint_lit: bool = _sprint_active or _sprint_locked
	draw_circle(knob_pos + Vector2(0.0, 2.0), knob_r, Color(0.0, 0.0, 0.0, 0.28 * alpha_scale))
	draw_circle(
		knob_pos,
		knob_r,
		Color(0.98, 0.68, 0.12, 0.42) if sprint_lit else Color(1.0, 1.0, 1.0, 0.22 * alpha_scale + 0.06)
	)
	draw_arc(
		knob_pos,
		knob_r,
		0.0,
		TAU,
		28,
		COL_ACCENT if sprint_lit else Color(1.0, 1.0, 1.0, 0.72 * alpha_scale),
		1.8,
		true
	)
	draw_arc(
		knob_pos,
		knob_r * 0.52,
		0.0,
		TAU,
		24,
		Color(1.0, 1.0, 1.0, 0.36 * alpha_scale),
		1.1,
		true
	)


func _draw_tactical_btn(pos: Vector2, radius: float, active: bool, is_fire: bool, accent_hint: bool) -> void:
	# Soft elevation shadow.
	draw_circle(pos + Vector2(0.0, 2.0), radius + 2.0, COL_SHADOW)

	# Translucent tactical glass fill.
	var fill: Color
	if is_fire:
		fill = COL_FIRE_ACTIVE if active else COL_FIRE_FILL
	else:
		fill = COL_BG_ACTIVE if active else COL_BG
	draw_circle(pos, radius, fill)

	# Subtle inner glass bevel ring.
	draw_arc(pos, radius - 4.0 * _ui_unit, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.26 if active else 0.12), 1.1, true)

	# Outer rim.
	var border: Color
	if is_fire:
		border = COL_FIRE_RING if active else Color(1.0, 0.72, 0.62, 0.52)
	elif active or accent_hint:
		border = COL_ACCENT
	else:
		border = COL_BORDER
	draw_arc(pos, radius, 0.0, TAU, 40, border, 1.6, true)

	# Four Delta Force / CODM segmented bracket ticks around the rim.
	var tick_col: Color = border if (active or accent_hint) else COL_BORDER
	var span: float = 0.24
	for base_angle: float in [-PI * 0.75, -PI * 0.25, PI * 0.25, PI * 0.75]:
		draw_arc(pos, radius + 1.5, base_angle - span, base_angle + span, 8, tick_col, 2.4, true)

	# Active outer glow ring.
	if active:
		var glow: Color = Color(1.0, 0.42, 0.24, 0.45) if is_fire else Color(0.98, 0.68, 0.12, 0.45)
		draw_arc(pos, radius + 4.5, 0.0, TAU, 40, glow, 2.2, true)


func _rot_pt(center: Vector2, local: Vector2, angle: float) -> Vector2:
	return center + local.rotated(angle)


func _draw_icon_fire(c: Vector2, r: float, active: bool) -> void:
	# Iconic CODM / Delta Force 3-round diagonal rifle cartridge cluster.
	var ang: float = -0.58
	var s: float = r * 0.56
	var offsets: Array[Vector2] = [Vector2(-0.34 * s, 0.10 * s), Vector2(0.0, -0.06 * s), Vector2(0.34 * s, 0.10 * s)]
	var col: Color = Color(1.0, 0.96, 0.90, 0.98) if active else COL_ICON
	var bw: float = s * 0.12
	var bh: float = s * 0.42

	for off: Vector2 in offsets:
		var tip: Vector2 = _rot_pt(c, off + Vector2(0.0, -bh - s * 0.26), ang)
		var sh_l: Vector2 = _rot_pt(c, off + Vector2(-bw, -bh + s * 0.06), ang)
		var sh_r: Vector2 = _rot_pt(c, off + Vector2(bw, -bh + s * 0.06), ang)
		var bt_l: Vector2 = _rot_pt(c, off + Vector2(-bw, bh), ang)
		var bt_r: Vector2 = _rot_pt(c, off + Vector2(bw, bh), ang)
		var poly: PackedVector2Array = PackedVector2Array([tip, sh_r, bt_r, bt_l, sh_l])
		var sh_poly: PackedVector2Array = PackedVector2Array([
			tip + Vector2(0, 1.5),
			sh_r + Vector2(0, 1.5),
			bt_r + Vector2(0, 1.5),
			bt_l + Vector2(0, 1.5),
			sh_l + Vector2(0, 1.5),
		])
		draw_colored_polygon(sh_poly, COL_ICON_SHADOW)
		draw_colored_polygon(poly, col)

		# Subtle cartridge extractor groove near base.
		var g_l: Vector2 = _rot_pt(c, off + Vector2(-bw - 0.5, bh - s * 0.12), ang)
		var g_r: Vector2 = _rot_pt(c, off + Vector2(bw + 0.5, bh - s * 0.12), ang)
		draw_line(g_l, g_r, Color(0.10, 0.08, 0.08, 0.55), 1.4, true)

	if active:
		# Crisp muzzle spark rays on active trigger press.
		var spark_origin: Vector2 = _rot_pt(c, Vector2(0.0, -bh - s * 0.42), ang)
		for sa: float in [-0.55, 0.0, 0.55]:
			var sdir: Vector2 = Vector2(sin(ang + sa), -cos(ang + sa))
			draw_line(spark_origin + sdir * 2.0, spark_origin + sdir * (s * 0.34), Color(1.0, 0.85, 0.42, 0.92), 2.0, true)


func _draw_icon_ads(c: Vector2, r: float, active: bool) -> void:
	var s: float = r * 0.54
	var col: Color = COL_ACCENT if active else COL_ICON
	draw_arc(c + Vector2(0, 1), s * 0.72, 0.0, TAU, 32, COL_ICON_SHADOW, 2.8, true)
	draw_arc(c, s * 0.72, 0.0, TAU, 32, col, 2.0, true)

	var inner: float = s * 0.34
	var outer: float = s * 1.06
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(c + d * inner + Vector2(0, 1), c + d * outer + Vector2(0, 1), COL_ICON_SHADOW, 2.8, true)
		draw_line(c + d * inner, c + d * outer, col, 2.0, true)

	draw_circle(c + Vector2(0, 1), s * 0.15, COL_ICON_SHADOW)
	draw_circle(c, s * 0.12, COL_ACCENT if active else col)


func _draw_icon_jump(c: Vector2, r: float) -> void:
	var s: float = r * 0.44
	var w: float = s * 0.88
	var stroke: float = maxf(2.2, 2.6 * _ui_unit)

	# Upper upward chevron.
	var up1: PackedVector2Array = PackedVector2Array([
		c + Vector2(-w, -s * 0.02),
		c + Vector2(0.0, -s * 0.78),
		c + Vector2(w, -s * 0.02),
	])
	# Lower upward chevron.
	var up2: PackedVector2Array = PackedVector2Array([
		c + Vector2(-w * 0.82, s * 0.46),
		c + Vector2(0.0, -s * 0.22),
		c + Vector2(w * 0.82, s * 0.46),
	])
	# Subtle base ledge bar suggesting vault/jump.
	var bar_l: Vector2 = c + Vector2(-w * 0.70, s * 0.76)
	var bar_r: Vector2 = c + Vector2(w * 0.70, s * 0.76)

	for pts: PackedVector2Array in [up1, up2]:
		var sh: PackedVector2Array = PackedVector2Array([pts[0] + Vector2(0, 1.5), pts[1] + Vector2(0, 1.5), pts[2] + Vector2(0, 1.5)])
		draw_polyline(sh, COL_ICON_SHADOW, stroke + 1.0, true)
		draw_polyline(pts, COL_ICON, stroke, true)
	draw_line(bar_l + Vector2(0, 1.5), bar_r + Vector2(0, 1.5), COL_ICON_SHADOW, stroke + 0.6, true)
	draw_line(bar_l, bar_r, Color(COL_ICON.r, COL_ICON.g, COL_ICON.b, 0.72), stroke * 0.82, true)


func _draw_icon_crouch_or_slide(c: Vector2, r: float, slide_mode: bool) -> void:
	var s: float = r * 0.48
	var stroke: float = maxf(2.2, 2.5 * _ui_unit)

	if slide_mode:
		# Tactical knee-slide silhouette + twin horizontal speed trails.
		var col: Color = COL_ACCENT if _stance == "SLIDE" else COL_ICON
		var head: Vector2 = c + Vector2(-s * 0.36, -s * 0.48)
		var hip: Vector2 = c + Vector2(-s * 0.14, s * 0.14)
		var front_foot: Vector2 = c + Vector2(s * 0.72, s * 0.40)
		var back_knee: Vector2 = c + Vector2(-s * 0.56, s * 0.48)
		var back_foot: Vector2 = c + Vector2(-s * 0.12, s * 0.56)

		var body: PackedVector2Array = PackedVector2Array([head + Vector2(s * 0.08, s * 0.16), hip, front_foot])
		var leg: PackedVector2Array = PackedVector2Array([hip, back_knee, back_foot])
		draw_circle(head + Vector2(0, 1.5), s * 0.21, COL_ICON_SHADOW)
		draw_polyline(PackedVector2Array([body[0] + Vector2(0, 1.5), body[1] + Vector2(0, 1.5), body[2] + Vector2(0, 1.5)]), COL_ICON_SHADOW, stroke + 1.0, true)
		draw_polyline(PackedVector2Array([leg[0] + Vector2(0, 1.5), leg[1] + Vector2(0, 1.5), leg[2] + Vector2(0, 1.5)]), COL_ICON_SHADOW, stroke + 0.8, true)

		draw_circle(head, s * 0.19, col)
		draw_polyline(body, col, stroke, true)
		draw_polyline(leg, col, stroke * 0.90, true)

		# Speed lines behind the sliding operator.
		draw_line(c + Vector2(-s * 0.92, -s * 0.14), c + Vector2(-s * 0.46, -s * 0.14), Color(col.r, col.g, col.b, 0.75), 1.7, true)
		draw_line(c + Vector2(-s * 0.98, s * 0.12), c + Vector2(-s * 0.58, s * 0.12), Color(col.r, col.g, col.b, 0.55), 1.5, true)
		return

	# Clean tactical crouch / low-stance chevron silhouette.
	var head_c: Vector2 = c + Vector2(0.0, -s * 0.42)
	var torso_b: Vector2 = c + Vector2(-s * 0.12, s * 0.14)
	var knee: Vector2 = c + Vector2(s * 0.36, s * 0.18)
	var foot_f: Vector2 = c + Vector2(s * 0.36, s * 0.58)
	var foot_b: Vector2 = c + Vector2(-s * 0.38, s * 0.58)
	var leg_f: PackedVector2Array = PackedVector2Array([torso_b, knee, foot_f])
	var leg_b: PackedVector2Array = PackedVector2Array([head_c + Vector2(-s * 0.04, s * 0.24), torso_b, foot_b])

	draw_circle(head_c + Vector2(0, 1.5), s * 0.21, COL_ICON_SHADOW)
	draw_polyline(PackedVector2Array([leg_f[0] + Vector2(0, 1.5), leg_f[1] + Vector2(0, 1.5), leg_f[2] + Vector2(0, 1.5)]), COL_ICON_SHADOW, stroke + 1.0, true)
	draw_polyline(PackedVector2Array([leg_b[0] + Vector2(0, 1.5), leg_b[1] + Vector2(0, 1.5), leg_b[2] + Vector2(0, 1.5)]), COL_ICON_SHADOW, stroke + 1.0, true)

	draw_circle(head_c, s * 0.19, COL_ICON)
	draw_polyline(leg_f, COL_ICON, stroke, true)
	draw_polyline(leg_b, COL_ICON, stroke, true)

	# Ground baseline.
	draw_line(c + Vector2(-s * 0.68, s * 0.72), c + Vector2(s * 0.68, s * 0.72), Color(COL_ICON.r, COL_ICON.g, COL_ICON.b, 0.55), 1.6, true)


func _draw_icon_reload(c: Vector2, r: float, reloading: bool, _progress: float) -> void:
	var s: float = r * 0.48
	var stroke: float = maxf(2.0, 2.3 * _ui_unit)
	var col: Color = COL_ACCENT if reloading else COL_ICON

	# Circular arrow arc (open at top-right).
	var start_a: float = -PI * 0.18
	var end_a: float = PI * 1.48
	draw_arc(c + Vector2(0, 1), s * 0.86, start_a, end_a, 28, COL_ICON_SHADOW, stroke + 1.0, true)
	draw_arc(c, s * 0.86, start_a, end_a, 28, col, stroke, true)

	# Arrowhead at the end of the arc.
	var tip_dir: Vector2 = Vector2(cos(end_a), sin(end_a))
	var tip_pos: Vector2 = c + tip_dir * (s * 0.86)
	var tang: Vector2 = Vector2(-tip_dir.y, tip_dir.x)
	var head_sz: float = s * 0.42
	var a_pts: PackedVector2Array = PackedVector2Array([
		tip_pos + tang * (head_sz * 0.82),
		tip_pos - tip_dir * (head_sz * 0.55) - tang * (head_sz * 0.15),
		tip_pos + tip_dir * (head_sz * 0.55) - tang * (head_sz * 0.15),
	])
	draw_colored_polygon(a_pts, col)

	# Tiny angled magazine silhouette inside the reload ring.
	var m_ang: float = 0.25
	var mw: float = s * 0.18
	var mh: float = s * 0.34
	var mag: PackedVector2Array = PackedVector2Array([
		_rot_pt(c, Vector2(-mw, -mh), m_ang),
		_rot_pt(c, Vector2(mw, -mh), m_ang),
		_rot_pt(c, Vector2(mw, mh), m_ang),
		_rot_pt(c, Vector2(-mw, mh), m_ang),
	])
	draw_colored_polygon(mag, Color(col.r, col.g, col.b, 0.85))


func _draw_icon_sprint_lock(c: Vector2, r: float, locked: bool) -> void:
	var s: float = r * 0.52
	var stroke: float = maxf(1.8, 2.0 * _ui_unit)
	var col: Color = COL_ICON

	# Double running chevron pointing upward.
	for y_off: float in [-s * 0.22, s * 0.28]:
		draw_polyline(
			PackedVector2Array([
				c + Vector2(-s * 0.62, y_off + s * 0.30),
				c + Vector2(0.0, y_off - s * 0.24),
				c + Vector2(s * 0.62, y_off + s * 0.30),
			]),
			col,
			stroke,
			true
		)
	# Crisp lock dot at apex when auto-sprint is latched.
	if locked:
		draw_circle(c + Vector2(0.0, -s * 0.72), maxf(2.0, s * 0.20), COL_ACCENT)


func _draw_icon_prone_or_dive(c: Vector2, r: float, stance_label: String) -> void:
	var s: float = r * 0.50
	var stroke: float = maxf(2.0, 2.3 * _ui_unit)

	if stance_label == "SPRINT":
		# Dolphin Dive preview: angled forward-leaping silhouette + motion trails.
		var head_d: Vector2 = c + Vector2(s * 0.46, -s * 0.30)
		var shoulder_d: Vector2 = c + Vector2(s * 0.26, -s * 0.14)
		var hip_d: Vector2 = c + Vector2(-s * 0.22, s * 0.16)
		var foot_d: Vector2 = c + Vector2(-s * 0.72, s * 0.34)
		var arm_d: Vector2 = c + Vector2(s * 0.68, s * 0.04)
		var spine_d: PackedVector2Array = PackedVector2Array([shoulder_d, hip_d, foot_d])
		draw_circle(head_d + Vector2(0.0, 1.5), s * 0.19, COL_ICON_SHADOW)
		draw_polyline(PackedVector2Array([spine_d[0] + Vector2(0.0, 1.5), spine_d[1] + Vector2(0.0, 1.5), spine_d[2] + Vector2(0.0, 1.5)]), COL_ICON_SHADOW, stroke + 1.0, true)
		draw_line(shoulder_d + Vector2(0.0, 1.5), arm_d + Vector2(0.0, 1.5), COL_ICON_SHADOW, stroke + 0.6, true)
		draw_circle(head_d, s * 0.17, COL_ICON)
		draw_polyline(spine_d, COL_ICON, stroke, true)
		draw_line(shoulder_d, arm_d, COL_ICON, stroke * 0.85, true)
		draw_line(c + Vector2(-s * 0.88, -s * 0.16), c + Vector2(-s * 0.42, -s * 0.16), Color(COL_ICON.r, COL_ICON.g, COL_ICON.b, 0.68), 1.6, true)
		draw_line(c + Vector2(-s * 0.74, s * 0.04), c + Vector2(-s * 0.38, s * 0.04), Color(COL_ICON.r, COL_ICON.g, COL_ICON.b, 0.50), 1.4, true)
		return

	if stance_label == "PRONE" or stance_label == "DIVE":
		# Stand-Up icon: crisp upward chevron rising from a flat ground bar.
		var col_up: Color = COL_ACCENT if stance_label == "DIVE" else COL_ICON
		var chev: PackedVector2Array = PackedVector2Array([
			c + Vector2(-s * 0.58, s * 0.08),
			c + Vector2(0.0, -s * 0.52),
			c + Vector2(s * 0.58, s * 0.08),
		])
		draw_polyline(PackedVector2Array([chev[0] + Vector2(0.0, 1.5), chev[1] + Vector2(0.0, 1.5), chev[2] + Vector2(0.0, 1.5)]), COL_ICON_SHADOW, stroke + 1.0, true)
		draw_polyline(chev, col_up, stroke, true)
		draw_line(c + Vector2(0.0, -s * 0.42), c + Vector2(0.0, s * 0.34), col_up, stroke * 0.85, true)
		draw_line(c + Vector2(-s * 0.66, s * 0.54), c + Vector2(s * 0.66, s * 0.54), Color(col_up.r, col_up.g, col_up.b, 0.72), 1.7, true)
		return

	# Default Prone silhouette: operator flat along ground baseline.
	var head_p: Vector2 = c + Vector2(-s * 0.52, -s * 0.06)
	var body_p: PackedVector2Array = PackedVector2Array([
		c + Vector2(-s * 0.32, s * 0.14),
		c + Vector2(s * 0.18, s * 0.16),
		c + Vector2(s * 0.70, s * 0.24),
	])
	draw_circle(head_p + Vector2(0.0, 1.5), s * 0.19, COL_ICON_SHADOW)
	draw_polyline(PackedVector2Array([body_p[0] + Vector2(0.0, 1.5), body_p[1] + Vector2(0.0, 1.5), body_p[2] + Vector2(0.0, 1.5)]), COL_ICON_SHADOW, stroke + 1.0, true)
	draw_circle(head_p, s * 0.17, COL_ICON)
	draw_polyline(body_p, COL_ICON, stroke, true)
	draw_line(c + Vector2(-s * 0.76, s * 0.46), c + Vector2(s * 0.76, s * 0.46), Color(COL_ICON.r, COL_ICON.g, COL_ICON.b, 0.58), 1.6, true)


func _draw_icon_hip_fire(c: Vector2, r: float, active: bool) -> void:
	# Crisp minimalist hip-fire bullet icon (single bold diagonal round + spread ticks).
	var ang: float = 0.58
	var s: float = r * 0.58
	var col: Color = Color(1.0, 0.96, 0.90, 0.98) if active else COL_ICON
	var bw: float = s * 0.16
	var bh: float = s * 0.44
	var tip: Vector2 = _rot_pt(c, Vector2(0.0, -bh - s * 0.24), ang)
	var sh_l: Vector2 = _rot_pt(c, Vector2(-bw, -bh + s * 0.08), ang)
	var sh_r: Vector2 = _rot_pt(c, Vector2(bw, -bh + s * 0.08), ang)
	var bt_l: Vector2 = _rot_pt(c, Vector2(-bw, bh), ang)
	var bt_r: Vector2 = _rot_pt(c, Vector2(bw, bh), ang)
	var poly: PackedVector2Array = PackedVector2Array([tip, sh_r, bt_r, bt_l, sh_l])
	var sh_poly: PackedVector2Array = PackedVector2Array([
		tip + Vector2(0.0, 1.5),
		sh_r + Vector2(0.0, 1.5),
		bt_r + Vector2(0.0, 1.5),
		bt_l + Vector2(0.0, 1.5),
		sh_l + Vector2(0.0, 1.5),
	])
	draw_colored_polygon(sh_poly, COL_ICON_SHADOW)
	draw_colored_polygon(poly, col)

	var g_l: Vector2 = _rot_pt(c, Vector2(-bw - 0.5, bh - s * 0.13), ang)
	var g_r: Vector2 = _rot_pt(c, Vector2(bw + 0.5, bh - s * 0.13), ang)
	draw_line(g_l, g_r, Color(0.10, 0.08, 0.08, 0.55), 1.4, true)

	# Small spread bracket marks distinguishing hip-fire from primary Fire.
	var tick_col: Color = Color(1.0, 0.85, 0.42, 0.92) if active else Color(col.r, col.g, col.b, 0.65)
	var spark_o: Vector2 = _rot_pt(c, Vector2(0.0, -bh - s * 0.34), ang)
	for sa: float in [-0.55, 0.55]:
		var sd: Vector2 = Vector2(sin(ang + sa), -cos(ang + sa))
		draw_line(spark_o + sd * 2.0, spark_o + sd * (s * 0.28), tick_col, 1.8, true)
