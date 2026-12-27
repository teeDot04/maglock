extends Control

signal move_updated(move_vec: Vector2, sprint_active: bool)
signal look_dragged(delta_px: Vector2)
signal fire_changed(is_firing: bool)
signal jump_pressed
signal crouch_pressed
signal prone_pressed
signal hip_fire_changed(is_firing: bool)
signal ads_toggled
signal reload_pressed

const COL_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.30)
const COL_BG: Color = Color(0.05, 0.07, 0.10, 0.38)
const COL_BG_ACTIVE: Color = Color(0.95, 0.62, 0.08, 0.38)
const COL_FIRE_FILL: Color = Color(0.88, 0.24, 0.16, 0.34)
const COL_FIRE_ACTIVE: Color = Color(0.96, 0.34, 0.16, 0.62)
const COL_BORDER: Color = Color(1.0, 1.0, 1.0, 0.40)
const COL_ACCENT: Color = Color(0.98, 0.68, 0.12, 0.96)
const COL_FIRE_RING: Color = Color(1.0, 0.44, 0.28, 0.90)
const COL_ICON: Color = Color(0.97, 0.98, 0.99, 0.94)
const COL_ICON_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.45)

const TOP_HUD_GUARD_Y: float = 96.0
const JOY_DEADZONE: float = 0.14
const SPRINT_LOCK_TRIGGER_Y: float = -0.84
const RELOAD_VISUAL_DURATION: float = 1.40

# Isolated child Control so crosshair/hit-marker redraws never repaint joystick or buttons.
class ReticleOverlay extends Control:
	var bloom: float = 0.0
	var ads: bool = false
	var hit_timer: float = 0.0
	var hit_head: bool = false
	var hit_kill: bool = false

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if hit_timer > 0.0:
			hit_timer -= delta
			if hit_timer <= 0.0:
				hit_timer = 0.0
				queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var gap: float = (4.0 if ads else 7.0) + bloom * 16.0
		var line_len: float = 5.0 if ads else 8.5
		var alpha: float = 0.48 if ads else 0.90
		var sh: Color = Color(0.0, 0.0, 0.0, 0.45 * alpha)
		var rc: Color = Color(0.98, 0.98, 0.98, alpha)
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var a: Vector2 = c + d * gap
			var b: Vector2 = c + d * (gap + line_len)
			draw_line(a, b, sh, 3.4, true)
			draw_line(a, b, rc, 1.7, true)
		draw_circle(c, 2.8, sh)
		draw_circle(c, 1.6, COL_ACCENT if ads else rc)

		if hit_timer > 0.0:
			var heavy: bool = hit_head or hit_kill
			var col: Color = Color(0.98, 0.28, 0.22, 0.98) if hit_kill else (COL_ACCENT if hit_head else Color(1.0, 1.0, 1.0, 0.96))
			var inner: float = 6.0 if heavy else 5.0
			var seg_len: float = 8.5 if heavy else 6.5
			var w: float = 2.6 if heavy else 2.1
			var k: float = 0.70710678
			for d: Vector2 in [Vector2(-k, -k), Vector2(k, -k), Vector2(-k, k), Vector2(k, k)]:
				var a: Vector2 = c + d * inner
				var b: Vector2 = c + d * (inner + seg_len)
				draw_line(a, b, Color(0.0, 0.0, 0.0, 0.55), w + 1.4, true)
				draw_line(a, b, col, w, true)


var _reticle: ReticleOverlay
var _move_idx: int = -1
var _look_idx: int = -1
var _fire_idx: int = -1
var _hip_fire_idx: int = -1

var _joy_radius: float = 62.0
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_default_origin: Vector2 = Vector2.ZERO
var _joy_knob_offset: Vector2 = Vector2.ZERO
var _joy_active: bool = false
var _sprint_locked: bool = false
var _in_lock_zone: bool = false
var _move_vec: Vector2 = Vector2.ZERO
var _sprint_active: bool = false

var _ads_active: bool = false
var _reloading: bool = false
var _reload_elapsed: float = 0.0
var _stance: String = "IDLE"
var _jump_flash: float = 0.0
var _crouch_flash: float = 0.0
var _prone_flash: float = 0.0
var _reload_flash: float = 0.0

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
	_reticle = ReticleOverlay.new()
	add_child(_reticle)
	get_viewport().size_changed.connect(_recompute_layout)
	_recompute_layout()


func set_weapon_visuals(_mag: int, _reserve: int, reloading: bool, ads_active: bool) -> void:
	if reloading == _reloading and ads_active == _ads_active:
		return
	_reload_elapsed = 0.0
	_reloading = reloading
	_ads_active = ads_active
	queue_redraw()


func set_stance_visual(stance_label: String) -> void:
	if _stance != stance_label:
		_stance = stance_label
		queue_redraw()


func set_reticle_state(bloom: float, ads_active: bool) -> void:
	if _reticle == null or (absf(bloom - _reticle.bloom) <= 0.0001 and ads_active == _reticle.ads):
		return
	_reticle.bloom = bloom
	_reticle.ads = ads_active
	_reticle.queue_redraw()


func set_hit_marker(is_headshot: bool, is_kill: bool) -> void:
	if _reticle == null:
		return
	_reticle.hit_head = is_headshot
	_reticle.hit_kill = is_kill
	_reticle.hit_timer = 0.18 if (is_headshot or is_kill) else 0.12
	_reticle.queue_redraw()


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
	if _reloading:
		_reload_elapsed = minf(_reload_elapsed + delta, RELOAD_VISUAL_DURATION)
		dirty = true
	if dirty:
		queue_redraw()


func _recompute_layout() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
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

	_btn_fire_pos = Vector2(vp.x - pad_r - 78.0 * _ui_unit, vp.y - pad_b - 116.0 * _ui_unit)
	_btn_jump_pos = Vector2(vp.x - pad_r - 50.0 * _ui_unit, vp.y - pad_b - 224.0 * _ui_unit)
	_btn_crouch_pos = Vector2(vp.x - pad_r - 136.0 * _ui_unit, vp.y - pad_b - 206.0 * _ui_unit)
	_btn_prone_pos = Vector2(vp.x - pad_r - 210.0 * _ui_unit, vp.y - pad_b - 178.0 * _ui_unit)
	_btn_ads_pos = Vector2(vp.x - pad_r - 174.0 * _ui_unit, vp.y - pad_b - 114.0 * _ui_unit)
	_btn_reload_pos = Vector2(vp.x - pad_r - 148.0 * _ui_unit, vp.y - pad_b - 42.0 * _ui_unit)
	_btn_hip_fire_pos = Vector2(pad_l + 68.0 * _ui_unit, maxf(TOP_HUD_GUARD_Y + 46.0 * _ui_unit, vp.y * 0.36))
	queue_redraw()
	if _reticle != null:
		_reticle.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_reset_all_touches()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event as InputEventScreenTouch
		if te.canceled or not te.pressed:
			_handle_touch_up(te.index, te.canceled)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event as InputEventScreenTouch
		if te.pressed and not te.canceled:
			_handle_touch_down(te.index, te.position)
	elif event is InputEventScreenDrag:
		var de: InputEventScreenDrag = event as InputEventScreenDrag
		_handle_touch_drag(de.index, de.position, de.relative)


func _reset_all_touches() -> void:
	var dirty: bool = false
	if _move_idx != -1 or _joy_active or _sprint_locked or _in_lock_zone or _move_vec != Vector2.ZERO or _sprint_active:
		_move_idx = -1
		_joy_active = false
		_sprint_locked = false
		_in_lock_zone = false
		_joy_origin = _joy_default_origin
		_joy_knob_offset = Vector2.ZERO
		_move_vec = Vector2.ZERO
		_sprint_active = false
		move_updated.emit(Vector2.ZERO, false)
		dirty = true
	if _fire_idx != -1:
		_fire_idx = -1
		fire_changed.emit(false)
		dirty = true
	if _hip_fire_idx != -1:
		_hip_fire_idx = -1
		hip_fire_changed.emit(false)
		dirty = true
	_look_idx = -1
	if dirty:
		queue_redraw()


func _handle_touch_down(idx: int, pos: Vector2) -> void:
	if idx < 0 or pos.y < TOP_HUD_GUARD_Y:
		return
	var pad: float = 6.0 * _ui_unit
	if pos.distance_to(_btn_hip_fire_pos) <= _btn_hip_fire_r + pad and _hip_fire_idx == -1:
		_hip_fire_idx = idx
		hip_fire_changed.emit(true)
		queue_redraw()
		return
	if pos.distance_to(_btn_fire_pos) <= _btn_fire_r + pad and _fire_idx == -1:
		_fire_idx = idx
		fire_changed.emit(true)
		queue_redraw()
		return
	if pos.distance_to(_btn_jump_pos) <= _btn_jump_r + pad:
		_jump_flash = 1.0
		jump_pressed.emit()
		queue_redraw()
		return
	if pos.distance_to(_btn_crouch_pos) <= _btn_crouch_r + pad:
		_crouch_flash = 1.0
		crouch_pressed.emit()
		queue_redraw()
		return
	if pos.distance_to(_btn_prone_pos) <= _btn_prone_r + pad:
		_prone_flash = 1.0
		prone_pressed.emit()
		queue_redraw()
		return
	if pos.distance_to(_btn_ads_pos) <= _btn_ads_r + pad:
		ads_toggled.emit()
		queue_redraw()
		return
	if pos.distance_to(_btn_reload_pos) <= _btn_reload_r + pad:
		_reload_flash = 1.0
		reload_pressed.emit()
		queue_redraw()
		return
	if pos.x < get_viewport_rect().size.x * 0.45 and _move_idx == -1:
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
	if _look_idx == -1:
		_look_idx = idx


func _handle_touch_drag(idx: int, pos: Vector2, relative: Vector2) -> void:
	if _move_idx != -1 and idx == _move_idx:
		var delta: Vector2 = pos - _joy_origin
		var dist: float = delta.length()
		_joy_knob_offset = (delta / dist if dist > 0.001 else Vector2.ZERO) * minf(dist, _joy_radius)
		var norm: Vector2 = _joy_knob_offset / _joy_radius
		_move_vec = Vector2.ZERO if norm.length() < JOY_DEADZONE else norm
		_in_lock_zone = norm.y <= SPRINT_LOCK_TRIGGER_Y and absf(norm.x) < 0.65
		_sprint_active = norm.y <= SPRINT_LOCK_TRIGGER_Y
		move_updated.emit(_move_vec, _sprint_active)
		queue_redraw()
		return
	if (_fire_idx != -1 and idx == _fire_idx) or (_look_idx != -1 and idx == _look_idx):
		look_dragged.emit(relative)


func _handle_touch_up(idx: int, canceled: bool = false) -> void:
	if canceled or idx < 0:
		_reset_all_touches()
		return
	if _move_idx != -1 and idx == _move_idx:
		_move_idx = -1
		_sprint_locked = _in_lock_zone
		_joy_active = false
		_in_lock_zone = false
		_joy_knob_offset = Vector2(0.0, -_joy_radius) if _sprint_locked else Vector2.ZERO
		_move_vec = Vector2(0.0, -1.0) if _sprint_locked else Vector2.ZERO
		_sprint_active = _sprint_locked
		if not _sprint_locked:
			_joy_origin = _joy_default_origin
		move_updated.emit(_move_vec, _sprint_active)
		queue_redraw()
	elif _hip_fire_idx != -1 and idx == _hip_fire_idx:
		_hip_fire_idx = -1
		hip_fire_changed.emit(false)
		queue_redraw()
	elif _fire_idx != -1 and idx == _fire_idx:
		_fire_idx = -1
		fire_changed.emit(false)
		queue_redraw()
	elif _look_idx != -1 and idx == _look_idx:
		_look_idx = -1


func _draw() -> void:
	_draw_joystick()
	var fire_active: bool = _fire_idx != -1
	var hip_active: bool = _hip_fire_idx != -1
	var slide_ready: bool = _stance == "SPRINT" or _stance == "SLIDE" or (_sprint_active and _move_vec.y < -0.45)
	var crouch_active: bool = _crouch_flash > 0.1 or _stance == "CROUCH" or _stance == "SLIDE"
	var prone_active: bool = _prone_flash > 0.1 or _stance == "PRONE" or _stance == "DIVE"
	var reload_prog: float = clampf(_reload_elapsed / RELOAD_VISUAL_DURATION, 0.0, 1.0) if _reloading else 0.0

	_draw_tactical_btn(_btn_fire_pos, _btn_fire_r, fire_active, true, false)
	_draw_icon_fire(_btn_fire_pos, _btn_fire_r, fire_active)
	_draw_tactical_btn(_btn_ads_pos, _btn_ads_r, _ads_active, false, false)
	_draw_icon_ads(_btn_ads_pos, _btn_ads_r, _ads_active)
	_draw_tactical_btn(_btn_reload_pos, _btn_reload_r, _reload_flash > 0.1 or _reloading, false, false)
	_draw_icon_reload(_btn_reload_pos, _btn_reload_r, _reloading)
	if _reloading:
		draw_arc(_btn_reload_pos, _btn_reload_r + 3.0, -PI * 0.5, -PI * 0.5 + TAU * reload_prog, 32, COL_ACCENT, 2.6, true)
	_draw_tactical_btn(_btn_jump_pos, _btn_jump_r, _jump_flash > 0.1, false, false)
	_draw_icon_jump(_btn_jump_pos, _btn_jump_r)
	_draw_tactical_btn(_btn_crouch_pos, _btn_crouch_r, crouch_active, false, slide_ready and not crouch_active)
	_draw_icon_crouch_or_slide(_btn_crouch_pos, _btn_crouch_r, slide_ready)
	_draw_tactical_btn(_btn_prone_pos, _btn_prone_r, prone_active, false, _stance == "SPRINT" and not prone_active)
	_draw_icon_prone_or_dive(_btn_prone_pos, _btn_prone_r, _stance)
	_draw_tactical_btn(_btn_hip_fire_pos, _btn_hip_fire_r, hip_active, true, false)
	_draw_icon_hip_fire(_btn_hip_fire_pos, _btn_hip_fire_r, hip_active)


func _offset_pts(pts: PackedVector2Array, dy: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(pts.size())
	for i: int in range(pts.size()):
		out[i] = pts[i] + Vector2(0.0, dy)
	return out


func _draw_shadow_poly(pts: PackedVector2Array, col: Color, width: float) -> void:
	draw_polyline(_offset_pts(pts, 1.5), COL_ICON_SHADOW, width + 1.0, true)
	draw_polyline(pts, col, width, true)


func _draw_cartridge(c: Vector2, off: Vector2, ang: float, s: float, bw: float, bh: float, col: Color) -> void:
	var poly: PackedVector2Array = PackedVector2Array([
		_rot_pt(c, off + Vector2(0.0, -bh - s * 0.24), ang),
		_rot_pt(c, off + Vector2(bw, -bh + s * 0.08), ang),
		_rot_pt(c, off + Vector2(bw, bh), ang),
		_rot_pt(c, off + Vector2(-bw, bh), ang),
		_rot_pt(c, off + Vector2(-bw, -bh + s * 0.08), ang),
	])
	draw_colored_polygon(_offset_pts(poly, 1.5), COL_ICON_SHADOW)
	draw_colored_polygon(poly, col)
	draw_line(_rot_pt(c, off + Vector2(-bw - 0.5, bh - s * 0.12), ang), _rot_pt(c, off + Vector2(bw + 0.5, bh - s * 0.12), ang), Color(0.10, 0.08, 0.08, 0.55), 1.4, true)


func _draw_joystick() -> void:
	var show_strong: bool = _joy_active or _sprint_locked
	var a: float = 0.92 if show_strong else 0.40
	var origin: Vector2 = _joy_origin if show_strong else _joy_default_origin
	draw_circle(origin, _joy_radius + 2.0, Color(0.0, 0.0, 0.0, 0.14 * a))
	draw_circle(origin, _joy_radius, Color(0.05, 0.07, 0.10, 0.24 * a + 0.06))
	draw_arc(origin, _joy_radius, 0.0, TAU, 44, Color(1.0, 1.0, 1.0, 0.36 * a + 0.10), 1.6, true)
	draw_arc(origin, _joy_radius * 0.56, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.14 * a), 1.0, true)

	var tick_col: Color = Color(1.0, 1.0, 1.0, 0.52 * a)
	var tick_len: float = 4.5 * _ui_unit
	for angle: float in [-PI * 0.5, 0.0, PI * 0.5, PI]:
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		var tan_v: Vector2 = Vector2(-dir.y, dir.x)
		var base: Vector2 = origin + dir * (_joy_radius - 3.0 * _ui_unit - tick_len)
		draw_polyline(PackedVector2Array([base + tan_v * (tick_len * 0.9), origin + dir * (_joy_radius - 3.0 * _ui_unit), base - tan_v * (tick_len * 0.9)]), COL_ACCENT if (angle < -0.5 and (_sprint_active or _sprint_locked)) else tick_col, 1.8, true)

	if show_strong:
		var lock_pos: Vector2 = origin + Vector2(0.0, -(_joy_radius + 36.0 * _ui_unit))
		var lock_r: float = 17.5 * _ui_unit
		var hot: bool = _in_lock_zone or _sprint_locked
		var rail_bot: Vector2 = origin + Vector2(0.0, -_joy_radius - 2.0)
		var rail_top: Vector2 = lock_pos + Vector2(0.0, lock_r + 2.0)
		draw_line(rail_bot, rail_top, COL_ACCENT if hot else Color(1.0, 1.0, 1.0, 0.28), 2.0, true)
		var mid_y: float = lerpf(rail_bot.y, rail_top.y, 0.5)
		var cw: float = 4.5 * _ui_unit
		draw_polyline(PackedVector2Array([Vector2(origin.x - cw, mid_y + 2.5 * _ui_unit), Vector2(origin.x, mid_y - 2.0 * _ui_unit), Vector2(origin.x + cw, mid_y + 2.5 * _ui_unit)]), COL_ACCENT if hot else Color(1.0, 1.0, 1.0, 0.50), 1.6, true)
		draw_circle(lock_pos + Vector2(0.0, 1.5), lock_r + 1.5, COL_SHADOW)
		draw_circle(lock_pos, lock_r, COL_BG_ACTIVE if hot else COL_BG)
		draw_arc(lock_pos, lock_r, 0.0, TAU, 28, COL_ACCENT if hot else COL_BORDER, 1.8, true)
		_draw_icon_sprint_lock(lock_pos, lock_r, _sprint_locked)

	var knob_r: float = 22.0 * _ui_unit
	var knob_pos: Vector2 = origin + _joy_knob_offset
	var lit: bool = _sprint_active or _sprint_locked
	draw_circle(knob_pos + Vector2(0.0, 2.0), knob_r, Color(0.0, 0.0, 0.0, 0.28 * a))
	draw_circle(knob_pos, knob_r, Color(0.98, 0.68, 0.12, 0.42) if lit else Color(1.0, 1.0, 1.0, 0.22 * a + 0.06))
	draw_arc(knob_pos, knob_r, 0.0, TAU, 28, COL_ACCENT if lit else Color(1.0, 1.0, 1.0, 0.72 * a), 1.8, true)
	draw_arc(knob_pos, knob_r * 0.52, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.36 * a), 1.1, true)


func _draw_tactical_btn(pos: Vector2, radius: float, active: bool, is_fire: bool, accent_hint: bool) -> void:
	draw_circle(pos + Vector2(0.0, 2.0), radius + 2.0, COL_SHADOW)
	draw_circle(pos, radius, (COL_FIRE_ACTIVE if active else COL_FIRE_FILL) if is_fire else (COL_BG_ACTIVE if active else COL_BG))
	draw_arc(pos, radius - 4.0 * _ui_unit, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.26 if active else 0.12), 1.1, true)
	var border: Color = (COL_FIRE_RING if active else Color(1.0, 0.72, 0.62, 0.52)) if is_fire else (COL_ACCENT if (active or accent_hint) else COL_BORDER)
	draw_arc(pos, radius, 0.0, TAU, 40, border, 1.6, true)
	for base_angle: float in [-PI * 0.75, -PI * 0.25, PI * 0.25, PI * 0.75]:
		draw_arc(pos, radius + 1.5, base_angle - 0.24, base_angle + 0.24, 8, border if (active or accent_hint) else COL_BORDER, 2.4, true)
	if active:
		draw_arc(pos, radius + 4.5, 0.0, TAU, 40, Color(1.0, 0.42, 0.24, 0.45) if is_fire else Color(0.98, 0.68, 0.12, 0.45), 2.2, true)


func _rot_pt(center: Vector2, local: Vector2, angle: float) -> Vector2:
	return center + local.rotated(angle)


func _draw_icon_fire(c: Vector2, r: float, active: bool) -> void:
	var ang: float = -0.58
	var s: float = r * 0.56
	var col: Color = Color(1.0, 0.96, 0.90, 0.98) if active else COL_ICON
	for off: Vector2 in [Vector2(-0.34 * s, 0.10 * s), Vector2(0.0, -0.06 * s), Vector2(0.34 * s, 0.10 * s)]:
		_draw_cartridge(c, off, ang, s, s * 0.12, s * 0.42, col)
	if active:
		var spark_origin: Vector2 = _rot_pt(c, Vector2(0.0, -s * 0.84), ang)
		for sa: float in [-0.55, 0.0, 0.55]:
			var sdir: Vector2 = Vector2(sin(ang + sa), -cos(ang + sa))
			draw_line(spark_origin + sdir * 2.0, spark_origin + sdir * (s * 0.34), Color(1.0, 0.85, 0.42, 0.92), 2.0, true)


func _draw_icon_hip_fire(c: Vector2, r: float, active: bool) -> void:
	var ang: float = 0.58
	var s: float = r * 0.58
	var col: Color = Color(1.0, 0.96, 0.90, 0.98) if active else COL_ICON
	_draw_cartridge(c, Vector2.ZERO, ang, s, s * 0.16, s * 0.44, col)
	var tick_col: Color = Color(1.0, 0.85, 0.42, 0.92) if active else Color(col.r, col.g, col.b, 0.65)
	var spark_o: Vector2 = _rot_pt(c, Vector2(0.0, -s * 0.78), ang)
	for sa: float in [-0.55, 0.55]:
		var sd: Vector2 = Vector2(sin(ang + sa), -cos(ang + sa))
		draw_line(spark_o + sd * 2.0, spark_o + sd * (s * 0.28), tick_col, 1.8, true)


func _draw_icon_ads(c: Vector2, r: float, active: bool) -> void:
	var s: float = r * 0.54
	var col: Color = COL_ACCENT if active else COL_ICON
	draw_arc(c + Vector2(0, 1), s * 0.72, 0.0, TAU, 32, COL_ICON_SHADOW, 2.8, true)
	draw_arc(c, s * 0.72, 0.0, TAU, 32, col, 2.0, true)
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(c + d * (s * 0.34) + Vector2(0, 1), c + d * (s * 1.06) + Vector2(0, 1), COL_ICON_SHADOW, 2.8, true)
		draw_line(c + d * (s * 0.34), c + d * (s * 1.06), col, 2.0, true)
	draw_circle(c + Vector2(0, 1), s * 0.15, COL_ICON_SHADOW)
	draw_circle(c, s * 0.12, COL_ACCENT if active else col)


func _draw_icon_jump(c: Vector2, r: float) -> void:
	var s: float = r * 0.44
	var w: float = s * 0.88
	var stroke: float = maxf(2.2, 2.6 * _ui_unit)
	_draw_shadow_poly(PackedVector2Array([c + Vector2(-w, -s * 0.02), c + Vector2(0.0, -s * 0.78), c + Vector2(w, -s * 0.02)]), COL_ICON, stroke)
	_draw_shadow_poly(PackedVector2Array([c + Vector2(-w * 0.82, s * 0.46), c + Vector2(0.0, -s * 0.22), c + Vector2(w * 0.82, s * 0.46)]), COL_ICON, stroke)
	var bar_l: Vector2 = c + Vector2(-w * 0.70, s * 0.76)
	var bar_r: Vector2 = c + Vector2(w * 0.70, s * 0.76)
	draw_line(bar_l + Vector2(0, 1.5), bar_r + Vector2(0, 1.5), COL_ICON_SHADOW, stroke + 0.6, true)
	draw_line(bar_l, bar_r, Color(COL_ICON.r, COL_ICON.g, COL_ICON.b, 0.72), stroke * 0.82, true)


func _draw_icon_crouch_or_slide(c: Vector2, r: float, slide_mode: bool) -> void:
	var s: float = r * 0.48
	var stroke: float = maxf(2.2, 2.5 * _ui_unit)
	if slide_mode:
		var col: Color = COL_ACCENT if _stance == "SLIDE" else COL_ICON
		var head: Vector2 = c + Vector2(-s * 0.36, -s * 0.48)
		var hip: Vector2 = c + Vector2(-s * 0.14, s * 0.14)
		draw_circle(head + Vector2(0, 1.5), s * 0.21, COL_ICON_SHADOW)
		_draw_shadow_poly(PackedVector2Array([head + Vector2(s * 0.08, s * 0.16), hip, c + Vector2(s * 0.72, s * 0.40)]), col, stroke)
		_draw_shadow_poly(PackedVector2Array([hip, c + Vector2(-s * 0.56, s * 0.48), c + Vector2(-s * 0.12, s * 0.56)]), col, stroke * 0.90)
		draw_circle(head, s * 0.19, col)
		draw_line(c + Vector2(-s * 0.92, -s * 0.14), c + Vector2(-s * 0.46, -s * 0.14), Color(col.r, col.g, col.b, 0.75), 1.7, true)
		draw_line(c + Vector2(-s * 0.98, s * 0.12), c + Vector2(-s * 0.58, s * 0.12), Color(col.r, col.g, col.b, 0.55), 1.5, true)
		return
	var head_c: Vector2 = c + Vector2(0.0, -s * 0.42)
	var torso_b: Vector2 = c + Vector2(-s * 0.12, s * 0.14)
	draw_circle(head_c + Vector2(0, 1.5), s * 0.21, COL_ICON_SHADOW)
	_draw_shadow_poly(PackedVector2Array([torso_b, c + Vector2(s * 0.36, s * 0.18), c + Vector2(s * 0.36, s * 0.58)]), COL_ICON, stroke)
	_draw_shadow_poly(PackedVector2Array([head_c + Vector2(-s * 0.04, s * 0.24), torso_b, c + Vector2(-s * 0.38, s * 0.58)]), COL_ICON, stroke)
	draw_circle(head_c, s * 0.19, COL_ICON)
	draw_line(c + Vector2(-s * 0.68, s * 0.72), c + Vector2(s * 0.68, s * 0.72), Color(COL_ICON.r, COL_ICON.g, COL_ICON.b, 0.55), 1.6, true)


func _draw_icon_reload(c: Vector2, r: float, reloading: bool) -> void:
	var s: float = r * 0.48
	var stroke: float = maxf(2.0, 2.3 * _ui_unit)
	var col: Color = COL_ACCENT if reloading else COL_ICON
	var end_a: float = PI * 1.48
	draw_arc(c + Vector2(0, 1), s * 0.86, -PI * 0.18, end_a, 28, COL_ICON_SHADOW, stroke + 1.0, true)
	draw_arc(c, s * 0.86, -PI * 0.18, end_a, 28, col, stroke, true)
	var td: Vector2 = Vector2(cos(end_a), sin(end_a))
	var tp: Vector2 = c + td * (s * 0.86)
	var tn: Vector2 = Vector2(-td.y, td.x)
	var hs: float = s * 0.42
	draw_colored_polygon(PackedVector2Array([tp + tn * (hs * 0.82), tp - td * (hs * 0.55) - tn * (hs * 0.15), tp + td * (hs * 0.55) - tn * (hs * 0.15)]), col)
	var mw: float = s * 0.18
	var mh: float = s * 0.34
	draw_colored_polygon(PackedVector2Array([_rot_pt(c, Vector2(-mw, -mh), 0.25), _rot_pt(c, Vector2(mw, -mh), 0.25), _rot_pt(c, Vector2(mw, mh), 0.25), _rot_pt(c, Vector2(-mw, mh), 0.25)]), Color(col.r, col.g, col.b, 0.85))


func _draw_icon_sprint_lock(c: Vector2, r: float, locked: bool) -> void:
	var s: float = r * 0.52
	for y_off: float in [-s * 0.22, s * 0.28]:
		draw_polyline(PackedVector2Array([c + Vector2(-s * 0.62, y_off + s * 0.30), c + Vector2(0.0, y_off - s * 0.24), c + Vector2(s * 0.62, y_off + s * 0.30)]), COL_ICON, maxf(1.8, 2.0 * _ui_unit), true)
	if locked:
		draw_circle(c + Vector2(0.0, -s * 0.72), maxf(2.0, s * 0.20), COL_ACCENT)


func _draw_icon_prone_or_dive(c: Vector2, r: float, stance_label: String) -> void:
	var s: float = r * 0.50
	var stroke: float = maxf(2.0, 2.3 * _ui_unit)
	if stance_label == "SPRINT":
		var head_d: Vector2 = c + Vector2(s * 0.46, -s * 0.30)
		var sh_d: Vector2 = c + Vector2(s * 0.26, -s * 0.14)
		var arm_d: Vector2 = c + Vector2(s * 0.68, s * 0.04)
		draw_circle(head_d + Vector2(0.0, 1.5), s * 0.19, COL_ICON_SHADOW)
		_draw_shadow_poly(PackedVector2Array([sh_d, c + Vector2(-s * 0.22, s * 0.16), c + Vector2(-s * 0.72, s * 0.34)]), COL_ICON, stroke)
		draw_line(sh_d + Vector2(0.0, 1.5), arm_d + Vector2(0.0, 1.5), COL_ICON_SHADOW, stroke + 0.6, true)
		draw_circle(head_d, s * 0.17, COL_ICON)
		draw_line(sh_d, arm_d, COL_ICON, stroke * 0.85, true)
		draw_line(c + Vector2(-s * 0.88, -s * 0.16), c + Vector2(-s * 0.42, -s * 0.16), Color(COL_ICON.r, COL_ICON.g, COL_ICON.b, 0.68), 1.6, true)
		draw_line(c + Vector2(-s * 0.74, s * 0.04), c + Vector2(-s * 0.38, s * 0.04), Color(COL_ICON.r, COL_ICON.g, COL_ICON.b, 0.50), 1.4, true)
		return
	if stance_label == "PRONE" or stance_label == "DIVE":
		var col_up: Color = COL_ACCENT if stance_label == "DIVE" else COL_ICON
		_draw_shadow_poly(PackedVector2Array([c + Vector2(-s * 0.58, s * 0.08), c + Vector2(0.0, -s * 0.52), c + Vector2(s * 0.58, s * 0.08)]), col_up, stroke)
		draw_line(c + Vector2(0.0, -s * 0.42), c + Vector2(0.0, s * 0.34), col_up, stroke * 0.85, true)
		draw_line(c + Vector2(-s * 0.66, s * 0.54), c + Vector2(s * 0.66, s * 0.54), Color(col_up.r, col_up.g, col_up.b, 0.72), 1.7, true)
		return
	var head_p: Vector2 = c + Vector2(-s * 0.52, -s * 0.06)
	draw_circle(head_p + Vector2(0.0, 1.5), s * 0.19, COL_ICON_SHADOW)
	_draw_shadow_poly(PackedVector2Array([c + Vector2(-s * 0.32, s * 0.14), c + Vector2(s * 0.18, s * 0.16), c + Vector2(s * 0.70, s * 0.24)]), COL_ICON, stroke)
	draw_circle(head_p, s * 0.17, COL_ICON)
	draw_line(c + Vector2(-s * 0.76, s * 0.46), c + Vector2(s * 0.76, s * 0.46), Color(COL_ICON.r, COL_ICON.g, COL_ICON.b, 0.58), 1.6, true)
