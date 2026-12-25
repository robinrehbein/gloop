extends Node

signal layout_changed(info: Dictionary)

const DEFAULT_VIEWPORT_SIZE: Vector2 = Vector2(1280.0, 720.0)
const PORTRAIT_SCALE_SIZE: Vector2i = Vector2i(420, 780)
const LANDSCAPE_SCALE_SIZE: Vector2i = Vector2i(1280, 720)
const DEFAULT_DPI: float = 160.0
const MIN_DPI: float = 96.0
const MAX_DPI: float = 1200.0
const DEFAULT_DIAGONAL_INCHES: float = 6.2
const TABLET_MIN_DIAGONAL_INCHES: float = 6.8
const TABLET_MIN_SCREEN_LONG_EDGE: int = 1000
const TABLET_MAX_ASPECT: float = 1.65
const TABLET_MIN_VIEWPORT_EDGE: float = 700.0
const COMPACT_WIDTH_THRESHOLD: float = 700.0
const NARROW_WIDTH_THRESHOLD: float = 520.0
const NARROW_PORTRAIT_WIDTH_THRESHOLD: float = 600.0
const NARROW_PORTRAIT_DP_THRESHOLD: float = 480.0
const SPLIT_VIEW_WIDTH_RATIO: float = 0.65
const ORIENTATION_MISMATCH_RATIO: float = 1.15
const MAX_OS_INSET_EDGE_RATIO: float = 0.25
const MAX_INSET_SANITIZE_RATIO: float = 0.45
const MAX_INSET_PAIR_RATIO: float = 0.45
const ZERO_INSETS: Dictionary = {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}

var is_headless: bool = false
var is_tablet: bool = false
var is_portrait: bool = false
var viewport_size: Vector2 = DEFAULT_VIEWPORT_SIZE
var safe_area_insets: Dictionary = ZERO_INSETS.duplicate()
var screen_dpi: float = DEFAULT_DPI
var diagonal_inches: float = DEFAULT_DIAGONAL_INCHES

var _recomputing: bool = false
var _recompute_queued: bool = false
var _last_emitted_info: Dictionary = {}


func _ready() -> void:
	is_headless = DisplayServer.get_name() == "headless"
	if not is_headless:
		var tree: SceneTree = get_tree()
		var root_vp: Viewport = tree.root if tree != null else null
		if root_vp != null and not root_vp.size_changed.is_connected(_recompute_layout):
			root_vp.size_changed.connect(_recompute_layout)
		call_deferred("_apply_initial_orientation")
	_recompute_layout()


func _apply_initial_orientation() -> void:
	apply_orientation_mode(GameState.orientation_mode)
	_recompute_layout()


func apply_orientation_mode(mode: String) -> void:
	var normalized: String = mode.strip_edges().to_lower()
	if normalized != "portrait" and normalized != "auto_rotate" and normalized != "adaptive_landscape":
		normalized = "adaptive_landscape"
	GameState.orientation_mode = normalized
	if is_headless:
		return
	if not OS.has_feature("mobile"):
		return
	match normalized:
		"portrait":
			DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)
		"auto_rotate":
			DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR)
		_:
			# Adaptive landscape: allows either landscape orientation on mobile
			DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	call_deferred("_recompute_layout")


func _recompute_layout() -> void:
	if is_headless:
		viewport_size = DEFAULT_VIEWPORT_SIZE
		is_portrait = false
		is_tablet = false
		safe_area_insets = ZERO_INSETS.duplicate()
		return

	if _recomputing:
		_recompute_queued = true
		return
	_recomputing = true

	var tree: SceneTree = get_tree()
	var root_vp: Viewport = tree.root if tree != null else null
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var has_valid_win: bool = win_sz.x > 0 and win_sz.y > 0

	# Ignore transient zero/negative window sizes (e.g. minimized or backgrounded) once initialized.
	if not has_valid_win and not _last_emitted_info.is_empty():
		_finish_recompute()
		return

	if root_vp != null and has_valid_win:
		var want_scale: Vector2i = PORTRAIT_SCALE_SIZE if win_sz.y > win_sz.x else LANDSCAPE_SCALE_SIZE
		if root_vp.content_scale_size != want_scale:
			root_vp.content_scale_size = want_scale

	var raw_vp: Vector2 = root_vp.get_visible_rect().size if root_vp != null else DEFAULT_VIEWPORT_SIZE
	if _is_valid_viewport(raw_vp):
		viewport_size = raw_vp
	elif not _is_valid_viewport(viewport_size):
		viewport_size = DEFAULT_VIEWPORT_SIZE

	is_portrait = viewport_size.y > viewport_size.x

	var screen_size: Vector2i = DisplayServer.screen_get_size()
	var has_valid_screen: bool = screen_size.x > 0 and screen_size.y > 0
	screen_dpi = _sanitize_dpi(float(DisplayServer.screen_get_dpi()))
	if has_valid_screen:
		var w_in: float = float(screen_size.x) / screen_dpi
		var h_in: float = float(screen_size.y) / screen_dpi
		var diag: float = sqrt(w_in * w_in + h_in * h_in)
		if is_finite(diag) and diag > 0.0:
			diagonal_inches = diag
		elif not (is_finite(diagonal_inches) and diagonal_inches > 0.0):
			diagonal_inches = DEFAULT_DIAGONAL_INCHES
	elif not (is_finite(diagonal_inches) and diagonal_inches > 0.0):
		diagonal_inches = DEFAULT_DIAGONAL_INCHES

	var min_edge: float = minf(viewport_size.x, viewport_size.y)
	var max_edge: float = maxf(viewport_size.x, viewport_size.y)
	var aspect: float = max_edge / maxf(1.0, min_edge)
	# Treat narrow split-screen / desktop-resized windows on large displays as non-tablets.
	var is_split_narrow: bool = (
		has_valid_screen
		and has_valid_win
		and float(win_sz.x) < float(screen_size.x) * SPLIT_VIEW_WIDTH_RATIO
		and viewport_size.x < NARROW_PORTRAIT_WIDTH_THRESHOLD
	)
	var long_screen_edge: int = maxi(screen_size.x, screen_size.y)
	# Tablet detection: large physical diagonal (>= 6.8") OR boxy aspect ratio (<= 1.65) with high min-edge
	is_tablet = (
		has_valid_screen
		and diagonal_inches >= TABLET_MIN_DIAGONAL_INCHES
		and long_screen_edge >= TABLET_MIN_SCREEN_LONG_EDGE
		and not is_split_narrow
	) or (
		is_finite(aspect)
		and aspect <= TABLET_MAX_ASPECT
		and min_edge >= TABLET_MIN_VIEWPORT_EDGE
	)

	safe_area_insets = _compute_safe_area_insets(win_sz, viewport_size)

	var next_info: Dictionary = get_layout_info()
	if _should_emit_layout(next_info):
		_last_emitted_info = next_info.duplicate(true)
		layout_changed.emit(next_info)

	_finish_recompute()


func _finish_recompute() -> void:
	_recomputing = false
	if _recompute_queued:
		_recompute_queued = false
		call_deferred("_recompute_layout")


func _compute_safe_area_insets(win_sz: Vector2i, vp: Vector2) -> Dictionary:
	if win_sz.x <= 0 or win_sz.y <= 0:
		return ZERO_INSETS.duplicate()
	# Desktop reports the screen's usable area (menu bar, dock), not a window inset.
	if not OS.has_feature("mobile"):
		return ZERO_INSETS.duplicate()
	var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
	if safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
		return ZERO_INSETS.duplicate()

	# Guard against stale safe-area rects reported mid-rotation on Android/iOS.
	var win_wide: bool = float(win_sz.x) > float(win_sz.y) * ORIENTATION_MISMATCH_RATIO
	var win_tall: bool = float(win_sz.y) > float(win_sz.x) * ORIENTATION_MISMATCH_RATIO
	var safe_wide: bool = float(safe_rect.size.x) > float(safe_rect.size.y) * ORIENTATION_MISMATCH_RATIO
	var safe_tall: bool = float(safe_rect.size.y) > float(safe_rect.size.x) * ORIENTATION_MISMATCH_RATIO
	if (win_wide and safe_tall) or (win_tall and safe_wide):
		return ZERO_INSETS.duplicate()

	var win_rect: Rect2i = Rect2i(Vector2i.ZERO, win_sz)
	var inter: Rect2i = win_rect.intersection(safe_rect)
	if inter.size.x <= 0 or inter.size.y <= 0:
		return ZERO_INSETS.duplicate()

	var scale_x: float = vp.x / float(win_sz.x)
	var scale_y: float = vp.y / float(win_sz.y)
	if not is_finite(scale_x) or not is_finite(scale_y) or scale_x <= 0.0 or scale_y <= 0.0:
		return ZERO_INSETS.duplicate()

	var raw_insets: Dictionary = {
		"left": maxf(0.0, float(inter.position.x) * scale_x),
		"top": maxf(0.0, float(inter.position.y) * scale_y),
		"right": maxf(0.0, float(win_sz.x - inter.end.x) * scale_x),
		"bottom": maxf(0.0, float(win_sz.y - inter.end.y) * scale_y),
	}
	return _sanitize_safe_insets(raw_insets, vp, MAX_OS_INSET_EDGE_RATIO)


func _should_emit_layout(next_info: Dictionary) -> bool:
	if _last_emitted_info.is_empty():
		return true
	if bool(_last_emitted_info.get("is_tablet", false)) != bool(next_info["is_tablet"]):
		return true
	if bool(_last_emitted_info.get("is_portrait", false)) != bool(next_info["is_portrait"]):
		return true
	if bool(_last_emitted_info.get("is_compact", false)) != bool(next_info["is_compact"]):
		return true
	if bool(_last_emitted_info.get("is_narrow_phone", false)) != bool(next_info["is_narrow_phone"]):
		return true
	if str(_last_emitted_info.get("orientation_mode", "")) != str(next_info["orientation_mode"]):
		return true
	var prev_vp_var: Variant = _last_emitted_info.get("viewport_size", Vector2.ZERO)
	var prev_vp: Vector2 = prev_vp_var as Vector2 if prev_vp_var is Vector2 else Vector2.ZERO
	var next_vp_var: Variant = next_info.get("viewport_size", Vector2.ZERO)
	var next_vp: Vector2 = next_vp_var as Vector2 if next_vp_var is Vector2 else Vector2.ZERO
	if absf(prev_vp.x - next_vp.x) > 0.01 or absf(prev_vp.y - next_vp.y) > 0.01:
		return true
	if absf(float(_last_emitted_info.get("dpi", 0.0)) - float(next_info.get("dpi", 0.0))) > 0.5:
		return true
	if absf(float(_last_emitted_info.get("diagonal_inches", 0.0)) - float(next_info.get("diagonal_inches", 0.0))) > 0.01:
		return true
	var prev_safe_var: Variant = _last_emitted_info.get("safe_area", ZERO_INSETS)
	var prev_safe: Dictionary = prev_safe_var as Dictionary if prev_safe_var is Dictionary else ZERO_INSETS
	var next_safe_var: Variant = next_info.get("safe_area", ZERO_INSETS)
	var next_safe: Dictionary = next_safe_var as Dictionary if next_safe_var is Dictionary else ZERO_INSETS
	for k: String in ["left", "top", "right", "bottom"]:
		if absf(float(prev_safe.get(k, 0.0)) - float(next_safe.get(k, 0.0))) > 0.01:
			return true
	return false


func _is_valid_viewport(vp: Vector2) -> bool:
	return is_finite(vp.x) and is_finite(vp.y) and vp.x > 0.0 and vp.y > 0.0


func _sanitize_viewport_size(vp: Vector2) -> Vector2:
	return vp if _is_valid_viewport(vp) else DEFAULT_VIEWPORT_SIZE


func _sanitize_dpi(dpi: float) -> float:
	if not is_finite(dpi):
		return DEFAULT_DPI
	return clampf(dpi, MIN_DPI, MAX_DPI)


func _sanitize_inset_val(val: Variant) -> float:
	if typeof(val) != TYPE_FLOAT and typeof(val) != TYPE_INT:
		return 0.0
	var f: float = float(val)
	return f if (is_finite(f) and f > 0.0) else 0.0


func _sanitize_safe_insets(raw: Dictionary, vp: Vector2, max_edge_ratio: float = MAX_INSET_SANITIZE_RATIO) -> Dictionary:
	var left: float = _sanitize_inset_val(raw.get("left", 0.0))
	var top: float = _sanitize_inset_val(raw.get("top", 0.0))
	var right: float = _sanitize_inset_val(raw.get("right", 0.0))
	var bottom: float = _sanitize_inset_val(raw.get("bottom", 0.0))
	var max_edge_x: float = maxf(0.0, vp.x * max_edge_ratio)
	var max_edge_y: float = maxf(0.0, vp.y * max_edge_ratio)
	left = clampf(left, 0.0, max_edge_x)
	right = clampf(right, 0.0, max_edge_x)
	top = clampf(top, 0.0, max_edge_y)
	bottom = clampf(bottom, 0.0, max_edge_y)
	var max_pair_x: float = maxf(0.0, vp.x * MAX_INSET_PAIR_RATIO)
	var sum_x: float = left + right
	if sum_x > max_pair_x and sum_x > 0.0:
		var k_x: float = max_pair_x / sum_x
		left *= k_x
		right *= k_x
	var max_pair_y: float = maxf(0.0, vp.y * MAX_INSET_PAIR_RATIO)
	var sum_y: float = top + bottom
	if sum_y > max_pair_y and sum_y > 0.0:
		var k_y: float = max_pair_y / sum_y
		top *= k_y
		bottom *= k_y
	return {"left": left, "top": top, "right": right, "bottom": bottom}


func is_compact() -> bool:
	return _sanitize_viewport_size(viewport_size).x < COMPACT_WIDTH_THRESHOLD


func is_narrow_phone() -> bool:
	var vp: Vector2 = _sanitize_viewport_size(viewport_size)
	if vp.x < NARROW_WIDTH_THRESHOLD:
		return true
	if is_portrait:
		if vp.x < NARROW_PORTRAIT_WIDTH_THRESHOLD:
			return true
		if not is_headless:
			var screen_size: Vector2i = DisplayServer.screen_get_size()
			if screen_size.x > 0 and screen_size.y > 0:
				var phys_w_px: float = float(mini(screen_size.x, screen_size.y))
				var phys_w_dp: float = phys_w_px * (DEFAULT_DPI / _sanitize_dpi(screen_dpi))
				if is_finite(phys_w_dp) and phys_w_dp < NARROW_PORTRAIT_DP_THRESHOLD:
					return true
	return false


func get_safe_modal_size(desired: Vector2, pad: float = 24.0) -> Vector2:
	var vp: Vector2 = _sanitize_viewport_size(viewport_size)
	var insets: Dictionary = _sanitize_safe_insets(safe_area_insets, vp)
	var safe_pad: float = maxf(0.0, pad) if is_finite(pad) else 24.0
	var max_avail_w: float = maxf(1.0, vp.x)
	var max_avail_h: float = maxf(1.0, vp.y)
	var avail_w: float = clampf(
		vp.x - float(insets["left"]) - float(insets["right"]) - safe_pad * 2.0,
		minf(160.0, max_avail_w),
		max_avail_w
	)
	var avail_h: float = clampf(
		vp.y - float(insets["top"]) - float(insets["bottom"]) - safe_pad * 2.0,
		minf(160.0, max_avail_h),
		max_avail_h
	)
	var des_x: float = maxf(0.0, desired.x) if is_finite(desired.x) else (avail_w if desired.x > 0.0 else 0.0)
	var des_y: float = maxf(0.0, desired.y) if is_finite(desired.y) else (avail_h if desired.y > 0.0 else 0.0)
	return Vector2(minf(des_x, avail_w), minf(des_y, avail_h))


func get_top_right_gear_clearance() -> int:
	return 68 if is_tablet else 64


func get_radar_size() -> Vector2:
	if is_tablet:
		return Vector2(118.0, 118.0)
	if is_portrait or is_narrow_phone():
		return Vector2(84.0, 84.0)
	return Vector2(104.0, 104.0)


func get_layout_info() -> Dictionary:
	var vp: Vector2 = _sanitize_viewport_size(viewport_size)
	var safe_dpi: float = _sanitize_dpi(screen_dpi)
	var safe_diag: float = diagonal_inches if (is_finite(diagonal_inches) and diagonal_inches > 0.0) else DEFAULT_DIAGONAL_INCHES
	return {
		"viewport_size": vp,
		"is_tablet": is_tablet,
		"is_portrait": is_portrait,
		"is_compact": is_compact(),
		"is_narrow_phone": is_narrow_phone(),
		"safe_area": _sanitize_safe_insets(safe_area_insets, vp),
		"dpi": safe_dpi,
		"diagonal_inches": safe_diag,
		"orientation_mode": GameState.orientation_mode,
	}


func apply_safe_margins(margin_container: MarginContainer, base_pad: int = 12) -> void:
	if margin_container == null:
		return
	var vp: Vector2 = _sanitize_viewport_size(viewport_size)
	var insets: Dictionary = _sanitize_safe_insets(safe_area_insets, vp)
	var safe_base: int = maxi(0, base_pad)
	var safe_left: int = int(round(float(insets["left"])))
	var safe_top: int = int(round(float(insets["top"])))
	var safe_right: int = int(round(float(insets["right"])))
	var safe_bottom: int = int(round(float(insets["bottom"])))
	var top_margin: int = maxi(safe_base, 10) + safe_top
	if OS.has_feature("mobile") and safe_top == 0:
		top_margin = maxi(top_margin, 16)
	margin_container.add_theme_constant_override("margin_left", safe_base + safe_left)
	margin_container.add_theme_constant_override("margin_top", top_margin)
	margin_container.add_theme_constant_override("margin_right", safe_base + safe_right)
	margin_container.add_theme_constant_override("margin_bottom", safe_base + safe_bottom)
