extends Node

signal pinch_zoom(delta: float)
signal orbit_drag(delta: Vector2)
signal world_tap(screen_pos: Vector2)
signal action_primary()
## Two quick taps, while pointer_steering is on.
signal double_tap()

var move_vector: Vector2 = Vector2.ZERO
var joystick_active: bool = false
## A game controller is in use, see pad_input.gd. It sets move_vector and needs no stick on screen.
var pad_active: bool = false
var drag_steering_active: bool = false
## A stage that sets this gets the place of the finger instead of a stick, in "drag" mode.
var pointer_steering: bool = false
var pointer_held: bool = false
var pointer_pos: Vector2 = Vector2.ZERO
var _pointer_id: int = -1
var _pointer_since: int = 0
var _pointer_from: Vector2 = Vector2.ZERO
var _last_tap_ms: int = -10000
var _pinching: bool = false

var _touches: Dictionary = {}
var _prev_pinch_dist: float = 0.0
var _prev_two_center: Vector2 = Vector2.ZERO
var _drag_origin: Vector2 = Vector2.ZERO
var _tap_candidate_pos: Vector2 = Vector2.ZERO
var _tap_candidate_time: int = 0
var _orbit_touch_id: int = -1
var _last_orbit_pos: Vector2 = Vector2.ZERO
var _rmb_down: bool = false
var _last_mouse_pos: Vector2 = Vector2.ZERO
var _gameplay_capture_enabled: bool = false

class TapRipple extends Control:
	var progress: float = 0.0:
		set(v):
			var clamped_v: float = clampf(v, 0.0, 1.0)
			if absf(progress - clamped_v) > 0.0005 or (clamped_v == 1.0 and progress != 1.0) or (clamped_v == 0.0 and progress != 0.0):
				progress = clamped_v
				queue_redraw()
	var ring_color: Color = Color(0.32, 0.90, 0.94, 1.0):
		set(v):
			ring_color = v
			_crisp_color = ring_color.lerp(Color(0.86, 0.99, 0.98, 1.0), 0.45)
			queue_redraw()

	var _crisp_color: Color = Color(0.32, 0.90, 0.94, 1.0).lerp(Color(0.86, 0.99, 0.98, 1.0), 0.45)
	var _center: Vector2 = Vector2(48.0, 48.0)

	func _init() -> void:
		custom_minimum_size = Vector2(96.0, 96.0)
		size = Vector2(96.0, 96.0)
		_center = size * 0.5
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = _center
		var t: float = clampf(progress, 0.0, 1.0)
		var inv_t: float = 1.0 - t
		var outer_fade: float = inv_t * inv_t * inv_t
		var ease_t: float = 1.0 - outer_fade
		var outer_r: float = lerpf(7.0, 41.0, ease_t)

		# Brief luminous core flash right at contact
		var dot_t: float = clampf(t * 2.4, 0.0, 1.0)
		if dot_t < 1.0:
			var inv_dot: float = 1.0 - dot_t
			var dot_fade: float = inv_dot * inv_dot * inv_dot
			draw_circle(c, lerpf(6.0, 1.6, dot_t), Color(0.54, 0.97, 0.96, 0.32 * dot_fade), true, -1.0, true)

		# Outer expanding Aqua-Mint ring: soft halo + crisp hairline + top specular glint
		if outer_fade > 0.002:
			draw_arc(c, outer_r, 0.0, TAU, 64, Color(ring_color.r, ring_color.g, ring_color.b, outer_fade * 0.34), lerpf(7.0, 1.8, ease_t), true)
			draw_arc(c, outer_r, 0.0, TAU, 64, Color(_crisp_color.r, _crisp_color.g, _crisp_color.b, outer_fade * 0.92), lerpf(2.4, 1.0, ease_t), true)
			draw_arc(c, outer_r - 0.8, PI * 1.16, PI * 1.84, 28, Color(0.92, 1.0, 1.0, outer_fade * 0.55), lerpf(1.4, 0.8, ease_t), true)

		# Staggered inner concentric Aqua-Mint echo ring with cubic ease-out fade
		var inner_t: float = clampf((t - 0.08) / 0.92, 0.0, 1.0)
		if inner_t > 0.0:
			var inv_inner: float = 1.0 - inner_t
			var inner_fade: float = inv_inner * inv_inner * inv_inner
			if inner_fade > 0.002:
				var inner_ease: float = 1.0 - inner_fade
				var inner_r: float = lerpf(4.0, 27.0, inner_ease)
				draw_arc(c, inner_r, 0.0, TAU, 48, Color(ring_color.r, ring_color.g, ring_color.b, inner_fade * 0.28), lerpf(4.2, 1.2, inner_ease), true)
				draw_arc(c, inner_r, 0.0, TAU, 48, Color(0.72, 0.98, 0.98, inner_fade * 0.78), lerpf(1.7, 0.85, inner_ease), true)


class JoystickRingVisual extends Control:
	const _WEDGE_STEPS: int = 14
	const _OUTER_SPAN: float = 0.54
	const _ARC_SPAN: float = 0.56

	var direction: Vector2 = Vector2.ZERO

	var _center: Vector2 = Vector2.ZERO
	var _radius: float = 0.0
	var _wedge_pts: PackedVector2Array = PackedVector2Array()
	var _wedge_cols: PackedColorArray = PackedColorArray()
	var _wedge_rel_cos: PackedFloat32Array = PackedFloat32Array()
	var _wedge_rel_sin: PackedFloat32Array = PackedFloat32Array()
	var _wedge_edge_fade: PackedFloat32Array = PackedFloat32Array()
	var _tick_dirs: PackedVector2Array = PackedVector2Array()

	func _init(diameter: float) -> void:
		custom_minimum_size = Vector2(diameter, diameter)
		size = Vector2(diameter, diameter)
		_radius = diameter * 0.5
		_center = Vector2(_radius, _radius)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

		# Preallocate wedge buffers once to guarantee zero per-frame allocations in _draw()
		var vert_count: int = _WEDGE_STEPS + 2
		_wedge_pts.resize(vert_count)
		_wedge_cols.resize(vert_count)
		_wedge_pts[0] = _center
		_wedge_cols[0] = Color(0.32, 0.90, 0.94, 0.0)

		var step_count: int = _WEDGE_STEPS + 1
		_wedge_rel_cos.resize(step_count)
		_wedge_rel_sin.resize(step_count)
		_wedge_edge_fade.resize(step_count)
		for s: int in range(step_count):
			var frac: float = float(s) / float(_WEDGE_STEPS)
			var rel_a: float = -_OUTER_SPAN + frac * (_OUTER_SPAN * 2.0)
			_wedge_rel_cos[s] = cos(rel_a)
			_wedge_rel_sin[s] = sin(rel_a)
			_wedge_edge_fade[s] = sin(frac * PI)

		_tick_dirs.resize(4)
		_tick_dirs[0] = Vector2(1.0, 0.0)
		_tick_dirs[1] = Vector2(0.0, 1.0)
		_tick_dirs[2] = Vector2(-1.0, 0.0)
		_tick_dirs[3] = Vector2(0.0, -1.0)

	func set_direction(dir: Vector2) -> void:
		if direction.distance_squared_to(dir) > 0.0001 or (dir == Vector2.ZERO and direction != Vector2.ZERO):
			direction = dir
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = _center
		var r: float = _radius
		# Membrane: heavy below, thin above, like the gel buttons
		draw_arc(c, r - 2.5, 0.0, TAU, 64, Color(0.012, 0.070, 0.090, 0.62), 5.0, true)
		draw_arc(c, r - 4.6, PI * 0.08, PI * 0.92, 40, Color(0.25, 0.88, 0.77, 0.50), 2.6, true)
		draw_arc(c, r - 4.6, PI * 0.92, PI * 2.08, 40, Color(0.25, 0.88, 0.77, 0.20), 1.4, true)

		var mag: float = clampf(direction.length(), 0.0, 1.0)
		var dir_norm: Vector2 = Vector2.ZERO
		if mag > 0.001:
			dir_norm = direction / mag

		# Subtle directional glow wedge (radial Aqua-Mint fan) & rim arc
		if mag > 0.03:
			var ang: float = direction.angle()
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			var wedge_r: float = r - 1.5
			var base_alpha: float = 0.22 * mag
			for s: int in range(_WEDGE_STEPS + 1):
				var rc: float = _wedge_rel_cos[s]
				var rs: float = _wedge_rel_sin[s]
				_wedge_pts[s + 1] = Vector2(
					c.x + (ca * rc - sa * rs) * wedge_r,
					c.y + (sa * rc + ca * rs) * wedge_r
				)
				_wedge_cols[s + 1] = Color(0.32, 0.90, 0.94, base_alpha * _wedge_edge_fade[s])
			draw_polygon(_wedge_pts, _wedge_cols)

			draw_arc(c, r - 3.4, ang - _ARC_SPAN * 0.72, ang + _ARC_SPAN * 0.72, 18, Color(0.72, 1.0, 0.92, 0.85 * mag), 3.2, true)

		# Four small drops point outwards and light up when steered towards them
		for i: int in range(4):
			var dir_v: Vector2 = _tick_dirs[i]
			var align: float = maxf(0.0, dir_norm.dot(dir_v)) * mag
			var pts: PackedVector2Array = UITheme.drop_points(c + dir_v * (r - 14.0), lerpf(2.8, 4.2, align), dir_v)
			draw_colored_polygon(pts, Color(0.72, 1.0, 0.92, lerpf(0.34, 0.95, align)))


class JoystickKnobVisual extends Control:
	var deflection: float = 0.0
	var heading: Vector2 = Vector2.UP
	var _center: Vector2 = Vector2.ZERO
	var _radius: float = 0.0

	func _init(diameter: float) -> void:
		custom_minimum_size = Vector2(diameter, diameter)
		size = Vector2(diameter, diameter)
		_radius = diameter * 0.5
		_center = Vector2(_radius, _radius)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_deflection(mag: float) -> void:
		var clamped_m: float = clampf(mag, 0.0, 1.0)
		if absf(deflection - clamped_m) > 0.002 or (clamped_m == 0.0 and deflection != 0.0):
			deflection = clamped_m
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = _center
		var r: float = _radius
		var m: float = clampf(deflection, 0.0, 1.0)

		# A drop of gel; the tip leans into the movement
		var stretch: float = lerpf(1.18, 1.62, m)
		draw_circle(c + Vector2(0.0, 3.0), r + 2.0, Color(0.0, 0.03, 0.04, 0.34), true, -1.0, true)
		draw_colored_polygon(UITheme.drop_points(c, r, heading, stretch), Color(0.012, 0.070, 0.090, 0.94))
		draw_colored_polygon(UITheme.drop_points(c, r - 2.6, heading, stretch), Color(0.05, 0.36, 0.36).lerp(Color(0.10, 0.62, 0.55), m))
		draw_circle(c + Vector2(0.0, r * 0.22), r * 0.58, Color(0.25, 0.88, 0.77, lerpf(0.34, 0.62, m)), true, -1.0, true)
		draw_arc(c, r - 5.0, PI * 0.18, PI * 0.82, 24, Color(0.72, 1.0, 0.92, lerpf(0.55, 0.9, m)), 2.4, true)
		draw_circle(c + Vector2(-r * 0.36, -r * 0.40), r * 0.13, Color(0.95, 1.0, 0.98, 0.85), true, -1.0, true)


const _JOY_DEADZONE_PX: float = 6.0
## Share of the stick travel that already gives full speed, so the thumb can stay relaxed.
const _JOY_FULL_AT: float = 0.78
## Two fingers put down this quickly mean a pinch, not steering plus looking around.
const _PINCH_GRACE_MS: int = 220
const _JOY_SPRING_STIFFNESS: float = 420.0
const _JOY_SPRING_DAMPING: float = 28.0

var _hud_layer: CanvasLayer = null
var _joy_base: Panel = null
var _joy_ring: JoystickRingVisual = null
var _joy_knob: Panel = null
var _joy_knob_visual: JoystickKnobVisual = null
var _joy_center: Vector2 = Vector2(130.0, 560.0)
var _joy_radius: float = 76.0
var _joy_knob_radius: float = 28.0
var _joy_touch_id: int = -1
var _joy_pressed_ms: int = 0
var _joy_target_offset: Vector2 = Vector2.ZERO
var _joy_visual_offset: Vector2 = Vector2.ZERO
var _joy_visual_vel: Vector2 = Vector2.ZERO
var _joy_visual_dir: Vector2 = Vector2.ZERO
var _joy_bottom_clearance: float = 0.0
var _hud_exclusion_rects: Array[Rect2] = []
## Buttons that move with something in the world, on top of the fixed ones.
var _popup_rect: Rect2 = Rect2()
var _joy_pressed_at: Vector2 = Vector2.ZERO
var _suppress_tap: bool = false
var _pinch_p0: Vector2 = Vector2.ZERO
var _pinch_p1: Vector2 = Vector2.ZERO


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_build_joystick_overlay()
	world_tap.connect(_on_world_tap)
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_update_joystick_visibility()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT \
		or what == NOTIFICATION_APPLICATION_PAUSED \
		or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		reset_input()


func _on_world_tap(screen_pos: Vector2) -> void:
	_spawn_tap_ripple(screen_pos)


func _spawn_tap_ripple(screen_pos: Vector2) -> void:
	if _hud_layer == null or not is_instance_valid(_hud_layer) or not _hud_layer.is_inside_tree():
		return
	var ripple: TapRipple = TapRipple.new()
	ripple.position = screen_pos - ripple.size * 0.5
	_hud_layer.add_child(ripple)
	var tw: Tween = ripple.create_tween()
	tw.tween_property(ripple, "progress", 1.0, 0.42)
	tw.tween_callback(ripple.queue_free)


func set_gameplay_capture(enabled: bool) -> void:
	_gameplay_capture_enabled = enabled
	if not enabled:
		reset_input()
	_update_joystick_visibility()


func set_joystick_bottom_clearance(px: float) -> void:
	_joy_bottom_clearance = maxf(0.0, px if is_finite(px) else 0.0)
	if not drag_steering_active:
		_reposition_joystick()


func set_hud_exclusion_rects(rects: Array[Rect2]) -> void:
	_hud_exclusion_rects = rects.duplicate()


func set_popup_rect(rect: Rect2) -> void:
	_popup_rect = rect


func _is_in_hud_exclusion(pos: Vector2) -> bool:
	if _popup_rect.has_point(pos):
		return true
	for r: Rect2 in _hud_exclusion_rects:
		if r.has_point(pos):
			return true
	return false


func is_gameplay_capture_enabled() -> bool:
	return _gameplay_capture_enabled


func reset_input() -> void:
	pointer_held = false
	_pointer_id = -1
	_pinching = false
	move_vector = Vector2.ZERO
	joystick_active = false
	drag_steering_active = false
	_touches.clear()
	_joy_touch_id = -1
	_orbit_touch_id = -1
	_rmb_down = false
	_suppress_tap = false
	_prev_pinch_dist = 0.0
	_prev_two_center = Vector2.ZERO
	_last_orbit_pos = Vector2.ZERO
	_tap_candidate_time = 0
	_joy_target_offset = Vector2.ZERO
	_joy_visual_offset = Vector2.ZERO
	_joy_visual_vel = Vector2.ZERO
	_joy_visual_dir = Vector2.ZERO
	_reposition_joystick()
	if _joy_knob != null and is_instance_valid(_joy_knob):
		_joy_knob.position = Vector2(_joy_radius - _joy_knob_radius, _joy_radius - _joy_knob_radius)
		_joy_knob.scale = Vector2.ONE
	if _joy_ring != null and is_instance_valid(_joy_ring):
		_joy_ring.set_direction(Vector2.ZERO)
	if _joy_knob_visual != null and is_instance_valid(_joy_knob_visual):
		_joy_knob_visual.set_deflection(0.0)
	_update_joystick_visibility()


func vibrate(ms: int = 18) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if pad_active:
		Input.start_joy_vibration(PadInput.device, 0.35, clampf(float(ms) / 60.0, 0.2, 0.8), maxf(0.06, float(ms) / 400.0))
	elif OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


func _build_joystick_overlay() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 10
	add_child(_hud_layer)

	var diameter: float = _joy_radius * 2.0
	_joy_base = Panel.new()
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.custom_minimum_size = Vector2(diameter, diameter)
	_joy_base.size = Vector2(diameter, diameter)
	var style_base: StyleBoxFlat = StyleBoxFlat.new()
	style_base.bg_color = Color(0.012, 0.070, 0.090, 0.36)
	style_base.border_color = Color(0.32, 0.90, 0.94, 0.56)
	style_base.set_border_width_all(0)
	style_base.set_corner_radius_all(int(_joy_radius))
	style_base.corner_detail = 20
	style_base.anti_aliasing = true
	style_base.anti_aliasing_size = 1.5
	style_base.shadow_color = Color(0.0, 0.03, 0.04, 0.26)
	style_base.shadow_size = 14
	style_base.shadow_offset = Vector2(0.0, 2.0)
	_joy_base.add_theme_stylebox_override("panel", style_base)
	_hud_layer.add_child(_joy_base)

	_joy_ring = JoystickRingVisual.new(diameter)
	_joy_base.add_child(_joy_ring)

	var knob_diam: float = _joy_knob_radius * 2.0
	_joy_knob = Panel.new()
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_knob.size = Vector2(knob_diam, knob_diam)
	_joy_knob.pivot_offset = Vector2(_joy_knob_radius, _joy_knob_radius)
	var style_knob: StyleBoxEmpty = StyleBoxEmpty.new()
	_joy_knob.add_theme_stylebox_override("panel", style_knob)
	_joy_knob.position = Vector2(_joy_radius - _joy_knob_radius, _joy_radius - _joy_knob_radius)
	_joy_base.add_child(_joy_knob)

	_joy_knob_visual = JoystickKnobVisual.new(knob_diam)
	_joy_knob.add_child(_joy_knob_visual)

	_reposition_joystick()


func _on_layout_changed(_info: Dictionary) -> void:
	if not drag_steering_active:
		_reposition_joystick()


func _reposition_joystick() -> void:
	if _joy_base == null:
		return
	var vp: Vector2 = LayoutManager.viewport_size
	var left_safe: float = float(LayoutManager.safe_area_insets.get("left", 0.0))
	var bottom_safe: float = float(LayoutManager.safe_area_insets.get("bottom", 0.0))
	var bx: float = (20.0 if LayoutManager.is_narrow_phone() else 36.0) + left_safe
	var clearance: float = _joy_bottom_clearance if _joy_bottom_clearance > 0.0 else 96.0
	var min_y: float = 72.0 if _joy_bottom_clearance > 0.0 else 120.0
	var by: float = vp.y - (_joy_radius * 2.0) - clearance - bottom_safe
	_joy_base.position = Vector2(bx, maxf(min_y, by))
	_joy_center = _joy_base.position + Vector2(_joy_radius, _joy_radius)


func _place_floating_joystick(center_pos: Vector2) -> void:
	var vp: Vector2 = LayoutManager.viewport_size
	var cx: float = clampf(center_pos.x, _joy_radius + 10.0, vp.x - _joy_radius - 10.0)
	var cy: float = clampf(center_pos.y, _joy_radius + 10.0, vp.y - _joy_radius - 10.0)
	_joy_center = Vector2(cx, cy)
	if _joy_base == null:
		return
	_joy_base.position = _joy_center - Vector2(_joy_radius, _joy_radius)
	_joy_visual_offset = Vector2.ZERO
	_joy_visual_vel = Vector2.ZERO
	_joy_visual_dir = Vector2.ZERO
	_joy_target_offset = Vector2.ZERO
	if _joy_knob != null and is_instance_valid(_joy_knob):
		_joy_knob.position = Vector2(_joy_radius - _joy_knob_radius, _joy_radius - _joy_knob_radius)
		_joy_knob.scale = Vector2.ONE
	if _joy_ring != null and is_instance_valid(_joy_ring):
		_joy_ring.set_direction(Vector2.ZERO)
	if _joy_knob_visual != null and is_instance_valid(_joy_knob_visual):
		_joy_knob_visual.set_deflection(0.0)
	_joy_base.modulate.a = 0.25
	_joy_base.visible = true


func _update_joystick_visibility() -> void:
	if _joy_base == null:
		return
	if not _gameplay_capture_enabled or pad_active:
		_joy_base.visible = false
		return
	if GameState.control_mode == "joystick":
		_joy_base.visible = true
		_reposition_joystick()
	else:
		# Dynamic floating thumbstick appears smoothly when dragging on the left side
		_joy_base.visible = drag_steering_active


func refresh_mode() -> void:
	reset_input()
	_update_joystick_visibility()


func _process(delta: float) -> void:
	if not _gameplay_capture_enabled:
		return
	# Keyboard WASD / Arrow movement
	var kb: Vector2 = Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		kb.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		kb.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		kb.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		kb.y += 1.0
	if kb.length_squared() > 0.01:
		move_vector = kb.normalized()
	elif not joystick_active and not drag_steering_active and not pad_active:
		move_vector = Vector2.ZERO

	# Keyboard Q / E smooth camera orbit
	if Input.is_key_pressed(KEY_Q):
		orbit_drag.emit(Vector2(240.0 * delta, 0.0))
	elif Input.is_key_pressed(KEY_E):
		orbit_drag.emit(Vector2(-240.0 * delta, 0.0))

	# Smoothly interpolate thumbstick knob (elastic damped return) & directional ring glow
	if _joy_base != null and _joy_base.visible:
		var dt: float = minf(delta, 0.05)
		var is_steered: bool = joystick_active or drag_steering_active
		if is_steered:
			_joy_visual_vel = Vector2.ZERO
			var follow_t: float = 1.0 - exp(-30.0 * dt)
			_joy_visual_offset = _joy_visual_offset.lerp(_joy_target_offset, follow_t)
			var dir_t: float = 1.0 - exp(-22.0 * dt)
			_joy_visual_dir = _joy_visual_dir.lerp(move_vector, dir_t)
		else:
			# Substepped underdamped spring for crisp tactile puck rebound across all refresh rates
			var sub_steps: int = 2 if dt > 0.025 else 1
			var sub_dt: float = dt / float(sub_steps)
			for _s: int in range(sub_steps):
				var accel: Vector2 = -_joy_visual_offset * _JOY_SPRING_STIFFNESS - _joy_visual_vel * _JOY_SPRING_DAMPING
				_joy_visual_vel += accel * sub_dt
				_joy_visual_offset += _joy_visual_vel * sub_dt
			if _joy_visual_offset.length_squared() < 0.04 and _joy_visual_vel.length_squared() < 1.0:
				_joy_visual_offset = Vector2.ZERO
				_joy_visual_vel = Vector2.ZERO
			var fade_t: float = 1.0 - exp(-14.0 * dt)
			_joy_visual_dir = _joy_visual_dir.lerp(Vector2.ZERO, fade_t)
			if _joy_visual_dir.length_squared() < 0.0001:
				_joy_visual_dir = Vector2.ZERO

		if _joy_knob != null:
			var rest_pos: float = _joy_radius - _joy_knob_radius
			var target_knob_pos: Vector2 = Vector2(rest_pos, rest_pos) + _joy_visual_offset
			if _joy_knob.position.distance_squared_to(target_knob_pos) > 0.001:
				_joy_knob.position = target_knob_pos
			var target_scale: float = 1.07 if is_steered else 1.0
			var cur_scale: float = _joy_knob.scale.x
			if absf(cur_scale - target_scale) > 0.001:
				var next_scale: float = lerpf(cur_scale, target_scale, 1.0 - exp(-18.0 * dt))
				if absf(next_scale - target_scale) <= 0.001:
					next_scale = target_scale
				_joy_knob.scale = Vector2(next_scale, next_scale)

		if _joy_ring != null:
			_joy_ring.set_direction(_joy_visual_dir)
		if _joy_knob_visual != null:
			var max_r: float = maxf(1.0, _joy_radius - 14.0)
			var defl: float = clampf(_joy_visual_offset.length() / max_r, 0.0, 1.0)
			if _joy_visual_offset == Vector2.ZERO:
				defl = 0.0
			if _joy_visual_dir.length_squared() > 0.0004:
				_joy_knob_visual.heading = _joy_visual_dir.normalized()
			_joy_knob_visual.set_deflection(defl)

		var target_alpha: float = 0.96 if is_steered else 0.56
		var cur_alpha: float = _joy_base.modulate.a
		if absf(cur_alpha - target_alpha) > 0.002:
			var next_alpha: float = lerpf(cur_alpha, target_alpha, 1.0 - exp(-14.0 * dt))
			if absf(next_alpha - target_alpha) <= 0.002:
				next_alpha = target_alpha
			_joy_base.modulate.a = next_alpha


func _unhandled_input(event: InputEvent) -> void:
	if not _gameplay_capture_enabled:
		return

	if event is InputEventKey:
		var ke: InputEventKey = event
		if ke.pressed and not ke.echo and ke.keycode == KEY_SPACE:
			action_primary.emit()
		return

	if pointer_steering and GameState.control_mode == "drag" and _steer_by_pointer(event):
		return

	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event
		var vp_w: float = maxf(1.0, LayoutManager.viewport_size.x)
		if te.pressed:
			if _is_in_hud_exclusion(te.position):
				return
			_touches[te.index] = te.position
			var on_stick: bool = false
			if _joy_touch_id == -1 and _free_touch_count() == 1:
				if GameState.control_mode == "joystick":
					on_stick = te.position.distance_to(_joy_center) <= _joy_radius * 2.1
				else:
					on_stick = te.position.x < vp_w * 0.48
			if on_stick:
				_joy_touch_id = te.index
				_joy_pressed_ms = Time.get_ticks_msec()
				_joy_pressed_at = te.position
				if GameState.control_mode == "joystick":
					joystick_active = true
				else:
					drag_steering_active = true
					_drag_origin = te.position
					_place_floating_joystick(te.position)
				_update_joystick_knob(te.position)
				return
			if _joy_touch_id != -1 and move_vector == Vector2.ZERO and Time.get_ticks_msec() - _joy_pressed_ms < _PINCH_GRACE_MS:
				_release_stick()
			if _free_touch_count() == 1:
				# One free finger looks around or taps, also while the other thumb steers.
				_orbit_touch_id = te.index
				_last_orbit_pos = te.position
				_tap_candidate_pos = te.position
				_tap_candidate_time = Time.get_ticks_msec()
				_suppress_tap = false
			else:
				_suppress_tap = true
				_orbit_touch_id = -1
				if _get_first_two_touches():
					_prev_pinch_dist = _pinch_p0.distance_to(_pinch_p1)
					_prev_two_center = (_pinch_p0 + _pinch_p1) * 0.5
		else:
			if te.canceled and not _touches.has(te.index):
				if te.index < 0:
					reset_input()
				return
			if not _touches.has(te.index):
				return
			_touches.erase(te.index)
			if te.index == _joy_touch_id:
				# The floating stick starts anywhere on the left, so a quick touch there is still a tap.
				var tapped: bool = (
					drag_steering_active and not te.canceled
					and Time.get_ticks_msec() - _joy_pressed_ms < 280
					and te.position.distance_to(_joy_pressed_at) < 18.0
				)
				_release_stick()
				if tapped:
					world_tap.emit(te.position)
				return
			if te.index == _orbit_touch_id:
				_orbit_touch_id = -1
			var free: int = _free_touch_count()
			if free == 0:
				if not te.canceled and not _suppress_tap and not _is_in_hud_exclusion(te.position):
					var dt: int = Time.get_ticks_msec() - _tap_candidate_time
					if dt < 280 and te.position.distance_to(_tap_candidate_pos) < 26.0:
						world_tap.emit(te.position)
				_suppress_tap = false
			elif free == 1:
				# The finger left over from a pinch goes on looking around.
				for id: int in _touches:
					if id != _joy_touch_id:
						_orbit_touch_id = id
						_last_orbit_pos = _touches[id]
			if free < 2:
				_prev_pinch_dist = 0.0

	elif event is InputEventScreenDrag:
		var de: InputEventScreenDrag = event
		if not _touches.has(de.index):
			return
		_touches[de.index] = de.position
		if de.index == _joy_touch_id:
			_update_joystick_knob(de.position)
		elif _free_touch_count() >= 2:
			if _get_first_two_touches():
				var dist: float = _pinch_p0.distance_to(_pinch_p1)
				var center: Vector2 = (_pinch_p0 + _pinch_p1) * 0.5
				if _prev_pinch_dist > 1.0:
					pinch_zoom.emit((dist - _prev_pinch_dist) * 0.015)
					orbit_drag.emit(center - _prev_two_center)
				_prev_pinch_dist = dist
				_prev_two_center = center
		elif de.index == _orbit_touch_id:
			var delta_orb: Vector2 = de.position - _last_orbit_pos
			_last_orbit_pos = de.position
			orbit_drag.emit(delta_orb)

	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			pinch_zoom.emit(0.45)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			pinch_zoom.emit(-0.45)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_rmb_down = mb.pressed
			_last_mouse_pos = mb.position

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _rmb_down:
			var d: Vector2 = mm.position - _last_mouse_pos
			_last_mouse_pos = mm.position
			orbit_drag.emit(d)


## The newest finger leads the way. Two fingers put down together zoom instead.
func _steer_by_pointer(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event
		if te.pressed:
			if _is_in_hud_exclusion(te.position):
				return true
			_touches[te.index] = te.position
			var now: int = Time.get_ticks_msec()
			if pointer_held and now - _pointer_since < _PINCH_GRACE_MS and _touches.size() == 2:
				_pinching = true
				pointer_held = false
				if _get_first_two_touches():
					_prev_pinch_dist = _pinch_p0.distance_to(_pinch_p1)
				return true
			_pointer_id = te.index
			_pointer_since = now
			_pointer_from = te.position
			pointer_pos = te.position
			pointer_held = not _pinching
			return true
		if not _touches.has(te.index):
			return true
		_touches.erase(te.index)
		if _pinching:
			_pinching = not _touches.is_empty()
		elif te.index == _pointer_id:
			var at: int = Time.get_ticks_msec()
			if not te.canceled and at - _pointer_since < 240 and te.position.distance_to(_pointer_from) < 26.0:
				world_tap.emit(te.position)
				if at - _last_tap_ms < 420:
					double_tap.emit()
					at = -10000
				_last_tap_ms = at
			pointer_held = false
			for id: int in _touches:
				_pointer_id = id
				pointer_pos = _touches[id]
				pointer_held = true
		return true
	if event is InputEventScreenDrag:
		var de: InputEventScreenDrag = event
		if not _touches.has(de.index):
			return true
		_touches[de.index] = de.position
		if _pinching:
			if _get_first_two_touches():
				var dist: float = _pinch_p0.distance_to(_pinch_p1)
				if _prev_pinch_dist > 1.0:
					pinch_zoom.emit((dist - _prev_pinch_dist) * 0.015)
				_prev_pinch_dist = dist
		elif de.index == _pointer_id:
			pointer_pos = de.position
		return true
	return false


## Fingers on the world, without the one that steers.
func _free_touch_count() -> int:
	return _touches.size() - (1 if _joy_touch_id != -1 and _touches.has(_joy_touch_id) else 0)


func _release_stick() -> void:
	_joy_touch_id = -1
	joystick_active = false
	drag_steering_active = false
	move_vector = Vector2.ZERO
	_joy_target_offset = Vector2.ZERO
	_update_joystick_visibility()


func _get_first_two_touches() -> bool:
	var count: int = 0
	for k: Variant in _touches:
		if int(k) == _joy_touch_id:
			continue
		var p: Vector2 = _touches[k]
		if count == 0:
			_pinch_p0 = p
		else:
			_pinch_p1 = p
			return true
		count += 1
	return false


func _update_joystick_knob(touch_pos: Vector2) -> void:
	var offset: Vector2 = touch_pos - _joy_center
	var max_r: float = maxf(_JOY_DEADZONE_PX + 1.0, _joy_radius - 14.0)
	if drag_steering_active and offset.length() > max_r * 1.2:
		# The floating stick trails the thumb, so turning around never needs a long way back.
		_joy_center += offset - offset.limit_length(max_r * 1.2)
		if _joy_base != null:
			_joy_base.position = _joy_center - Vector2(_joy_radius, _joy_radius)
		offset = touch_pos - _joy_center
	var clamped: Vector2 = offset.limit_length(max_r)
	var mag_px: float = clamped.length()
	if mag_px < _JOY_DEADZONE_PX:
		move_vector = Vector2.ZERO
	else:
		var norm_mag: float = (mag_px - _JOY_DEADZONE_PX) / maxf(1.0, max_r * _JOY_FULL_AT - _JOY_DEADZONE_PX)
		move_vector = (clamped / mag_px) * clampf(norm_mag, 0.0, 1.0)
	_joy_target_offset = clamped
