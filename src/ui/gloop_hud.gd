class_name GloopHUD
extends RefCounted


## Redrawing round shapes is dear, so the radar draws them once: glass and rim stand still, the view
## cone and the player only turn, and the blips share one small picture.
class RadarMinimap extends Control:
	var radar_color: Color = Color(0.22, 0.88, 0.78, 1.0)
	var bg_color: Color = Color(0.032, 0.121, 0.145, 0.84)
	var world_radius: float = 55.0
	var player_pos: Vector2 = Vector2.ZERO
	var player_yaw: float = 0.0
	var blips: Array[Dictionary] = []

	static var _dot: Texture2D = null

	var _glass: Control
	var _cone: Node2D
	var _dots: Control
	var _rim: Control
	var _arrow: Node2D

	static func _safe_color(c: Color, fallback: Color) -> Color:
		if is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a):
			return c
		return fallback

	static func dot_picture() -> Texture2D:
		if _dot == null:
			var img: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
			for y: int in range(64):
				for x: int in range(64):
					var d: float = Vector2(float(x) - 31.5, float(y) - 31.5).length()
					img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(30.0 - d, 0.0, 1.0)))
			img.generate_mipmaps()
			_dot = ImageTexture.create_from_image(img)
		return _dot

	func _init(sz: Vector2 = Vector2(124.0, 124.0), accent: Color = Color(0.22, 0.88, 0.78, 1.0)) -> void:
		var safe_sz: Vector2 = sz if (sz.is_finite() and sz.x > 0.0 and sz.y > 0.0) else Vector2(124.0, 124.0)
		custom_minimum_size = safe_sz
		radar_color = _safe_color(accent, Color(0.22, 0.88, 0.78, 1.0))
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_glass = _add_layer("Glass", _draw_glass)
		_cone = _add_turning("Cone", _draw_cone)
		_dots = _add_layer("Dots", _draw_dots)
		_dots.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_rim = _add_layer("Rim", _draw_rim)
		_arrow = _add_turning("Arrow", _draw_arrow)
		resized.connect(_fit)
		size = safe_sz
		_fit()

	func _add_layer(title: String, painter: Callable) -> Control:
		var layer: Control = Control.new()
		layer.name = title
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.draw.connect(painter)
		add_child(layer)
		return layer

	## A Control is drawn again whenever it turns, a Node2D is not. Painted around its own origin.
	func _add_turning(title: String, painter: Callable) -> Node2D:
		var layer: Node2D = Node2D.new()
		layer.name = title
		layer.draw.connect(painter)
		add_child(layer)
		return layer

	func _fit() -> void:
		for layer: Control in [_glass, _dots, _rim]:
			layer.size = size
			layer.queue_redraw()
		for layer: Node2D in [_cone, _arrow]:
			layer.position = _middle()
			layer.queue_redraw()

	func set_radar_data(p_pos: Vector2, p_yaw: float, new_blips: Array[Dictionary], w_radius: float = 55.0) -> void:
		player_pos = p_pos if p_pos.is_finite() else Vector2.ZERO
		player_yaw = p_yaw if is_finite(p_yaw) else 0.0
		blips = new_blips
		world_radius = maxf(1.0, w_radius) if is_finite(w_radius) else 55.0
		# Both are drawn for a view along the lower edge, which is yaw 0.
		_cone.rotation = -player_yaw
		_arrow.rotation = -player_yaw
		_dots.queue_redraw()

	func _middle() -> Vector2:
		return size * 0.5

	func _reach() -> float:
		var r: float = minf(size.x, size.y) * 0.47
		return r if is_finite(r) and r > 6.0 else 0.0

	## Bioluminescent aqua-mint, tinted toward the stage accent.
	func _rim_color(alpha: float) -> Color:
		var tone: Color = _safe_color(radar_color, Color(0.22, 0.88, 0.78, 1.0))
		return Color(lerpf(0.32, tone.r, 0.34), lerpf(0.92, tone.g, 0.34), lerpf(0.88, tone.b, 0.34), alpha)

	func _draw_glass() -> void:
		var c: Vector2 = _middle()
		var r: float = _reach()
		if r <= 0.0:
			return
		# Drop shadow and soft outer halo stay within the control even at 84 px.
		_glass.draw_circle(c + Vector2(0.0, 1.0), r + 1.4, Color(0.01, 0.04, 0.09, 0.42), true, -1.0, true)
		_glass.draw_arc(c, r + 0.9, 0.0, TAU, 72, _rim_color(0.16), 2.8, true)
		_glass.draw_circle(c, r, _safe_color(bg_color, Color(0.032, 0.121, 0.145, 0.84)), true, -1.0, true)
		_glass.draw_circle(c, r * 0.96, Color(0.03, 0.08, 0.15, 0.30), true, -1.0, true)
		_glass.draw_circle(c + Vector2(0.0, -r * 0.18), r * 0.62, _rim_color(0.055), true, -1.0, true)
		_glass.draw_arc(c, r * 0.55, 0.0, TAU, 56, _rim_color(0.16), 1.6, true)

	func _draw_cone() -> void:
		var r: float = _reach()
		if r <= 0.0:
			return
		var far: float = maxf(1.0, r - 2.0)
		_draw_wedge(0.44, far, _rim_color(0.085))
		_draw_wedge(0.21, far * 0.96, Color(0.68, 0.98, 0.96, 0.095))
		_cone.draw_arc(Vector2.ZERO, far, PI * 0.5 - 0.44, PI * 0.5 + 0.44, 16, _rim_color(0.28), 1.4, true)

	func _draw_wedge(half: float, far: float, tone: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array([Vector2.ZERO])
		for i: int in range(13):
			pts.append(Vector2.from_angle(PI * 0.5 + lerpf(-half, half, float(i) / 12.0)) * far)
		_cone.draw_colored_polygon(pts, tone)

	func _draw_dots() -> void:
		var r: float = _reach()
		if r <= 0.0:
			return
		var dot: Texture2D = dot_picture()
		for b: Dictionary in blips:
			var at: Variant = b.get("pos", Vector2.ZERO)
			if not (at is Vector2) or not (at as Vector2).is_finite():
				continue
			# Far things sit on the rim.
			var rel: Vector2 = (((at as Vector2) - player_pos) / world_radius).limit_length(0.92)
			var raw_col: Variant = b.get("color", Color.WHITE)
			var tone: Color = _safe_color(raw_col as Color, Color.WHITE) if raw_col is Color else Color.WHITE
			var raw_rad: Variant = b.get("radius", 3.5)
			var rad: float = float(raw_rad) if (raw_rad is float or raw_rad is int) else 3.5
			if not rel.is_finite() or not is_finite(rad) or rad <= 0.0:
				continue
			rad = clampf(rad, 0.5, maxf(0.5, r * 0.35))
			var p: Vector2 = _middle() + rel * maxf(0.5, r - 5.0)
			_put_dot(dot, p, rad + 1.4, Color(tone, 0.24))
			_put_dot(dot, p, rad, tone)

	func _put_dot(dot: Texture2D, p: Vector2, rad: float, tone: Color) -> void:
		# The disc fills 30 of the 32 pixels from the middle to the edge of the picture.
		var half: Vector2 = Vector2.ONE * rad * 32.0 / 29.5
		_dots.draw_texture_rect(dot, Rect2(p - half, half * 2.0), false, tone)

	## Membrane: dark skin with light gathered along the lower edge. A small drop marks north.
	func _draw_rim() -> void:
		var c: Vector2 = _middle()
		var r: float = _reach()
		if r <= 0.0:
			return
		_rim.draw_arc(c, r - 1.2, 0.0, TAU, 72, Color(0.012, 0.070, 0.090, 0.95), 4.0, true)
		_rim.draw_arc(c, r - 4.2, PI * 0.08, PI * 0.92, 44, _rim_color(0.80), 2.4, true)
		_rim.draw_arc(c, r - 4.2, PI * 0.92, PI * 2.08, 44, _rim_color(0.26), 1.3, true)
		_rim.draw_circle(c + Vector2(-r * 0.56, -r * 0.60), maxf(1.4, r * 0.05), Color(0.95, 1.0, 0.98, 0.70), true, -1.0, true)
		_rim.draw_colored_polygon(UITheme.drop_points(c + Vector2(0.0, -r + 9.0), 3.0, Vector2.UP), Color(1.0, 0.72, 0.29, 0.95))

	## The player is a drop whose tip shows the heading.
	func _draw_arrow() -> void:
		var r: float = _reach()
		if r <= 0.0:
			return
		var drop_r: float = clampf(r / 52.0, 0.78, 1.05) * 4.6
		_arrow.draw_colored_polygon(UITheme.drop_points(Vector2.ZERO, drop_r + 1.6, Vector2.DOWN), Color(0.012, 0.070, 0.090, 0.95))
		_arrow.draw_colored_polygon(UITheme.drop_points(Vector2.ZERO, drop_r, Vector2.DOWN), Color(0.96, 1.0, 0.97, 1.0))


static func _sanitize_color(c: Color, fallback: Color) -> Color:
	if is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a):
		return c
	return fallback


static func _get_layout_manager() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var root: Window = (ml as SceneTree).root
		if root != null and is_instance_valid(root):
			var lm: Node = root.get_node_or_null("LayoutManager")
			if lm != null and is_instance_valid(lm):
				return lm
	return null


static func _get_layout_viewport(lm: Node) -> Vector2:
	if lm != null and is_instance_valid(lm):
		var raw_vp: Variant = lm.get("viewport_size")
		if raw_vp is Vector2:
			var vp: Vector2 = raw_vp as Vector2
			if vp.is_finite() and vp.x > 0.0 and vp.y > 0.0:
				return vp
	return Vector2(1280.0, 720.0)


static func make_quest_card(title: String, body: String, accent: Color = UITheme.ACCENT_CYAN, icon_name: String = "") -> PanelContainer:
	var safe_accent: Color = _sanitize_color(accent, UITheme.ACCENT_CYAN)
	var card_w: float = 240.0
	var lm: Node = _get_layout_manager()
	if lm != null and is_instance_valid(lm):
		var vp: Vector2 = _get_layout_viewport(lm)
		var max_fit_w: float = maxf(120.0, vp.x - 24.0)
		if lm.has_method("is_narrow_phone") and bool(lm.call("is_narrow_phone")):
			card_w = minf(clampf(vp.x * 0.50, 156.0, 196.0), max_fit_w)
		elif lm.has_method("is_compact") and bool(lm.call("is_compact")):
			card_w = minf(216.0, max_fit_w)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(card_w, 0.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var qc_sb: StyleBoxFlat = UITheme.make_panel_style(UITheme.BG_PANEL, safe_accent, 14, 1)
	qc_sb.border_blend = true
	qc_sb.corner_detail = 12
	qc_sb.anti_aliasing = true
	qc_sb.anti_aliasing_size = 1.2
	panel.add_theme_stylebox_override("panel", qc_sb)

	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	panel.add_child(v)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_row.add_theme_constant_override("separation", 6)
	v.add_child(hdr_row)

	var q_ic_name: String = icon_name.strip_edges()
	if not q_ic_name.is_empty():
		var qtex: Texture2D = AssetLib.icon(q_ic_name, 16)
		if qtex != null:
			var qic: TextureRect = TextureRect.new()
			qic.name = "QuestCardIcon"
			qic.texture = qtex
			qic.custom_minimum_size = Vector2(16.0, 16.0)
			qic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			qic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			qic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			qic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hdr_row.add_child(qic)

	var t_lbl: Label = Label.new()
	t_lbl.name = "TitleLabel"
	t_lbl.text = title
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", Color(lerpf(safe_accent.r, 0.90, 0.40), lerpf(safe_accent.g, 0.96, 0.40), lerpf(safe_accent.b, 1.0, 0.40), 1.0))
	hdr_row.add_child(t_lbl)

	var body_lbl: Label = Label.new()
	body_lbl.name = "BodyLabel"
	body_lbl.text = body
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.custom_minimum_size = Vector2(maxf(96.0, card_w - 22.0), 0.0)
	body_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	body_lbl.add_theme_font_size_override("font_size", 12)
	body_lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	v.add_child(body_lbl)

	var toggle_btn: Button = Button.new()
	toggle_btn.text = "−"
	toggle_btn.flat = true
	toggle_btn.custom_minimum_size = Vector2(24.0, 22.0)
	toggle_btn.pressed.connect(func() -> void:
		if not is_instance_valid(body_lbl) or not is_instance_valid(toggle_btn):
			return
		body_lbl.visible = not body_lbl.visible
		toggle_btn.text = "−" if body_lbl.visible else "+"
	)
	hdr_row.add_child(toggle_btn)

	return panel


static func make_evolution_bar(label_text: String, fill_col: Color = UITheme.ACCENT_GREEN, min_w: float = 300.0) -> PanelContainer:
	var safe_fill: Color = _sanitize_color(fill_col, UITheme.ACCENT_GREEN)
	var safe_min_w: float = maxf(64.0, min_w) if is_finite(min_w) else 300.0
	var bar_w: float = safe_min_w
	var lm: Node = _get_layout_manager()
	if lm != null and is_instance_valid(lm):
		var vp: Vector2 = _get_layout_viewport(lm)
		var max_fit_w: float = maxf(64.0, vp.x - 32.0)
		if lm.has_method("is_narrow_phone") and bool(lm.call("is_narrow_phone")):
			bar_w = minf(safe_min_w, minf(clampf(vp.x * 0.54, 140.0, 210.0), max_fit_w))
		elif lm.has_method("is_compact") and bool(lm.call("is_compact")):
			bar_w = minf(safe_min_w, minf(maxf(180.0, vp.x - 160.0), max_fit_w))

	var panel: PanelContainer = PanelContainer.new()
	var panel_sb: StyleBoxFlat = UITheme.make_panel_style(UITheme.BG_PANEL, safe_fill, 14, 1)
	panel_sb.border_blend = true
	panel_sb.corner_detail = 12
	panel_sb.anti_aliasing = true
	panel_sb.anti_aliasing_size = 1.2
	panel.add_theme_stylebox_override("panel", panel_sb)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	panel.add_child(v)

	var lbl: Label = Label.new()
	lbl.name = "Label"
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	v.add_child(lbl)

	var bar: ProgressBar = ProgressBar.new()
	bar.name = "Bar"
	bar.custom_minimum_size = Vector2(bar_w, 16.0)
	bar.max_value = 100.0
	bar.show_percentage = false
	var bg_sb: StyleBoxFlat = StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.080, 0.176, 0.211, 0.9)
	bg_sb.border_blend = true
	bg_sb.set_corner_radius_all(8)
	bg_sb.corner_detail = 12
	bg_sb.anti_aliasing = true
	bg_sb.anti_aliasing_size = 1.2
	var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_sb.bg_color = safe_fill
	fill_sb.border_blend = true
	fill_sb.set_corner_radius_all(8)
	fill_sb.corner_detail = 12
	fill_sb.anti_aliasing = true
	fill_sb.anti_aliasing_size = 1.2
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)
	v.add_child(bar)

	return panel


static func make_compact_stat_chip(icon_name: String, initial_text: String, accent: Color = UITheme.ACCENT_CYAN) -> Dictionary:
	var safe_accent: Color = _sanitize_color(accent, UITheme.ACCENT_CYAN)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(0.0, 34.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = UITheme.BG_PANEL
	sb.border_color = Color(
		lerpf(UITheme.ICE_CYAN_RIM.r, safe_accent.r, 0.32),
		lerpf(UITheme.ICE_CYAN_RIM.g, safe_accent.g, 0.32),
		lerpf(UITheme.ICE_CYAN_RIM.b, safe_accent.b, 0.32),
		0.40
	)
	sb.set_border_width_all(1)
	sb.border_blend = true
	UITheme._apply_drop_shape(sb, 17)
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	sb.shadow_color = Color(0.01, 0.04, 0.09, 0.40)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0.0, 2.0)
	sb.content_margin_left = 8
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_meta("_chip_accent", safe_accent)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 5)
	panel.add_child(hbox)

	if not icon_name.is_empty():
		var ic: Texture2D = AssetLib.icon(icon_name, 20)
		if ic != null:
			var icon_rect: TextureRect = TextureRect.new()
			icon_rect.name = "Icon"
			icon_rect.texture = ic
			icon_rect.custom_minimum_size = Vector2(20.0, 20.0)
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hbox.add_child(icon_rect)

	var lbl: Label = Label.new()
	lbl.name = "ValueLabel"
	lbl.text = initial_text
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	hbox.add_child(lbl)

	return {"panel": panel, "label": lbl}


static func update_stat_chip(chip: Dictionary, text: String, accent: Color = Color(-1, -1, -1)) -> void:
	if chip.is_empty():
		return
	var lbl: Label = chip.get("label", null) as Label
	if lbl != null and is_instance_valid(lbl) and lbl.text != text:
		lbl.text = text
	if is_finite(accent.r) and accent.r >= 0.0 and is_finite(accent.g) and is_finite(accent.b) and is_finite(accent.a):
		var panel: PanelContainer = chip.get("panel", null) as PanelContainer
		if panel != null and is_instance_valid(panel):
			if panel.has_meta("_chip_accent"):
				var prev_acc: Variant = panel.get_meta("_chip_accent")
				if prev_acc is Color and (prev_acc as Color).is_equal_approx(accent):
					return
			panel.set_meta("_chip_accent", accent)
			var sb: StyleBoxFlat = panel.get_theme_stylebox("panel") as StyleBoxFlat
			if sb != null:
				sb.border_color = Color(
					lerpf(UITheme.ICE_CYAN_RIM.r, accent.r, 0.32),
					lerpf(UITheme.ICE_CYAN_RIM.g, accent.g, 0.32),
					lerpf(UITheme.ICE_CYAN_RIM.b, accent.b, 0.32),
					0.40
				)


static func make_compact_progress_chip(icon_name: String, initial_text: String, fill_col: Color, bar_w: float = 76.0) -> Dictionary:
	var safe_fill: Color = _sanitize_color(fill_col, UITheme.ACCENT_CYAN)
	var actual_bar_w: float = maxf(24.0, bar_w) if is_finite(bar_w) else 76.0
	var lm: Node = _get_layout_manager()
	if lm != null and is_instance_valid(lm):
		var vp: Vector2 = _get_layout_viewport(lm)
		if lm.has_method("is_narrow_phone") and bool(lm.call("is_narrow_phone")):
			actual_bar_w = minf(actual_bar_w, minf(60.0, maxf(32.0, vp.x * 0.25)))

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(0.0, 34.0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = UITheme.BG_PANEL
	sb.border_color = Color(
		lerpf(UITheme.ICE_CYAN_RIM.r, safe_fill.r, 0.32),
		lerpf(UITheme.ICE_CYAN_RIM.g, safe_fill.g, 0.32),
		lerpf(UITheme.ICE_CYAN_RIM.b, safe_fill.b, 0.32),
		0.40
	)
	sb.set_border_width_all(1)
	sb.border_blend = true
	UITheme._apply_drop_shape(sb, 17)
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	sb.shadow_color = Color(0.01, 0.04, 0.09, 0.40)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0.0, 2.0)
	sb.content_margin_left = 8
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_meta("_chip_accent", safe_fill)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 6)
	panel.add_child(hbox)

	if not icon_name.is_empty():
		var ic: Texture2D = AssetLib.icon(icon_name, 18)
		if ic != null:
			var icon_rect: TextureRect = TextureRect.new()
			icon_rect.name = "Icon"
			icon_rect.texture = ic
			icon_rect.custom_minimum_size = Vector2(18.0, 18.0)
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hbox.add_child(icon_rect)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 2)
	hbox.add_child(vbox)

	var lbl: Label = Label.new()
	lbl.name = "ValueLabel"
	lbl.text = initial_text
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	vbox.add_child(lbl)

	var bar: ProgressBar = ProgressBar.new()
	bar.name = "Bar"
	bar.custom_minimum_size = Vector2(actual_bar_w, 7.0)
	bar.max_value = 100.0
	bar.value = 100.0
	bar.show_percentage = false
	var bg_sb: StyleBoxFlat = StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.024, 0.088, 0.106, 0.92)
	bg_sb.border_color = Color(0.46, 0.80, 0.96, 0.22)
	bg_sb.set_border_width_all(1)
	bg_sb.border_blend = true
	bg_sb.set_corner_radius_all(4)
	bg_sb.corner_detail = 12
	bg_sb.anti_aliasing = true
	bg_sb.anti_aliasing_size = 1.2
	var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_sb.bg_color = safe_fill
	fill_sb.border_color = Color(
		clampf(safe_fill.r + 0.22, 0.0, 1.0),
		clampf(safe_fill.g + 0.22, 0.0, 1.0),
		clampf(safe_fill.b + 0.22, 0.0, 1.0),
		0.45
	)
	fill_sb.border_width_top = 1
	fill_sb.border_blend = true
	fill_sb.set_corner_radius_all(4)
	fill_sb.corner_detail = 12
	fill_sb.anti_aliasing = true
	fill_sb.anti_aliasing_size = 1.2
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)
	vbox.add_child(bar)

	return {"panel": panel, "label": lbl, "bar": bar}


static func project_to_screen(cam: Camera3D, world_pos: Vector3) -> Vector2:
	if cam == null or not is_instance_valid(cam) or cam.is_position_behind(world_pos):
		return Vector2(-9999.0, -9999.0)
	return cam.unproject_position(world_pos)


static func spawn_floating_text(parent_layer: Node, screen_pos: Vector2, text: String, col: Color = Color(1.0, 0.94, 0.45), font_size: int = 18) -> void:
	if parent_layer == null or not is_instance_valid(parent_layer) or not parent_layer.is_inside_tree():
		return
	if screen_pos.x < -1000.0 or screen_pos.y < -1000.0:
		return
	if text.is_empty():
		return
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.04, 0.10, 0.96))
	lbl.add_theme_constant_override("outline_size", maxi(4, int(round(float(font_size) * 0.24))))
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.02, 0.06, 0.60))
	lbl.add_theme_constant_override("shadow_offset_x", 0)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	lbl.add_theme_constant_override("shadow_outline_size", 2)
	parent_layer.add_child(lbl)

	var min_sz: Vector2 = lbl.get_combined_minimum_size()
	lbl.size = min_sz
	lbl.position = screen_pos - min_sz * 0.5
	lbl.pivot_offset = min_sz * 0.5
	lbl.scale = Vector2(0.65, 0.65)
	lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)

	var drift_tw: Tween = lbl.create_tween()
	drift_tw.tween_property(lbl, "position:y", lbl.position.y - 52.0, 1.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	drift_tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.42).set_delay(0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drift_tw.chain().tween_callback(lbl.queue_free)

	# Juicy elastic pop-in: 0.65 -> 1.18 -> 1.0
	var pop_tw: Tween = lbl.create_tween()
	pop_tw.tween_property(lbl, "scale", Vector2(1.18, 1.18), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop_tw.tween_property(lbl, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
