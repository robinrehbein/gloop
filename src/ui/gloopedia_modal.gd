class_name GloopediaModal
extends ColorRect

const _VALID_MODES: Array[String] = ["cell", "creature", "outfit", "vehicle", "building", "spaceship"]
const _VALID_TABS: Array[String] = ["cell", "creature", "outfit", "vehicle", "building", "spaceship", "pollen"]

var _card: PanelContainer
var _card_style: StyleBoxFlat
var _main_v: VBoxContainer
var _title_lbl: Label
var _tabs_flow: HFlowContainer
var _body_scroll: ScrollContainer
var _body_scroll_pad: MarginContainer
var _body_box: BoxContainer
var _list_scroll: ScrollContainer
var _list_scroll_pad: MarginContainer
var _right_panel: PanelContainer
var _vp_frame: PanelContainer
var _vp_box: SubViewportContainer
var _svp: SubViewport
var _grid: HFlowContainer
var _preview_root: Node3D
var _preview_actor: Node3D
var _preview_cam: Camera3D
var _preview_pedestal: Node3D
var _preview_back_halo: MeshInstance3D
var _preview_back_halo_base_scale: float = 1.0
var _detail_title: Label
var _stats_card: PanelContainer
var _detail_stats: Label
var _stat_grid: GridContainer
var _stat_val_labels: Dictionary = {}
var _stat_icon_rects: Dictionary = {}
var _badge_row: HFlowContainer
var _creator_badge: PanelContainer
var _creator_lbl: Label
var _mode_diet_badge: PanelContainer
var _mode_diet_lbl: Label
var _creator_icon: TextureRect
var _mode_diet_icon: TextureRect
var _pollen_bar: PanelContainer
var _pollen_share_btn: Button
var _pollen_import_edit: LineEdit
var _pollen_import_btn: Button
var _pollen_toast: PanelContainer
var _pollen_toast_icon: TextureRect
var _pollen_toast_lbl: Label
var _toast_tween: Tween
var _edit_btn: Button
var _active_tab: String = "creature"
var _selected_dna: Dictionary = {}
var _selected_mode: String = "creature"
var _tab_buttons: Dictionary = {}
var _entry_buttons: Array[Button] = []
var _photos: CreaturePhotos
var _entry_codes: Array[String] = []
var _primary_btn_styles: Dictionary = {}
var _secondary_btn_styles: Dictionary = {}
var _tab_primary_styles: Dictionary = {}
var _tab_secondary_styles: Dictionary = {}
var _entry_primary_styles: Dictionary = {}
var _entry_secondary_styles: Dictionary = {}
var _open_tween: Tween
var _time: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.02, 0.04, 0.09, 0.84)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UITheme.build_global_theme()
	_build_ui()
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_relayout()
	_populate_tab("creature")
	if visible:
		_play_open_anim()


func _exit_tree() -> void:
	if LayoutManager.layout_changed.is_connected(_on_layout_changed):
		LayoutManager.layout_changed.disconnect(_on_layout_changed)
	if _open_tween != null and is_instance_valid(_open_tween):
		_open_tween.kill()
		_open_tween = null
	if _toast_tween != null and is_instance_valid(_toast_tween):
		_toast_tween.kill()
		_toast_tween = null
	_tab_buttons.clear()
	_entry_buttons.clear()
	_entry_codes.clear()
	_primary_btn_styles.clear()
	_secondary_btn_styles.clear()
	_tab_primary_styles.clear()
	_tab_secondary_styles.clear()
	_entry_primary_styles.clear()
	_entry_secondary_styles.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree():
		if visible:
			_relayout()
			_play_open_anim()
			call_deferred("_update_vp_shader_size")
		elif not visible:
			if _open_tween != null and is_instance_valid(_open_tween):
				_open_tween.kill()
				_open_tween = null
			if _toast_tween != null and is_instance_valid(_toast_tween):
				_toast_tween.kill()
				_toast_tween = null
			modulate = Color.WHITE
			if _card != null and is_instance_valid(_card):
				_card.scale = Vector2.ONE
			if _pollen_toast != null and is_instance_valid(_pollen_toast):
				_pollen_toast.visible = false
				_pollen_toast.modulate = Color.WHITE


func open_modal() -> void:
	visible = true


func _play_open_anim() -> void:
	if _card == null or not is_instance_valid(_card) or not is_inside_tree():
		return
	if _open_tween != null and is_instance_valid(_open_tween):
		_open_tween.kill()
		_open_tween = null
	modulate = Color(1.0, 1.0, 1.0, 0.0)
	if _card.size.is_finite():
		_card.pivot_offset = _card.size * 0.5
	_card.scale = Vector2(0.94, 0.94)
	var tw: Tween = create_tween()
	if tw == null:
		modulate = Color.WHITE
		_card.scale = Vector2.ONE
		return
	_open_tween = tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(self, "modulate:a", 1.0, 0.18)
	_open_tween.tween_property(_card, "scale", Vector2.ONE, 0.18)


func _process(delta: float) -> void:
	if not visible:
		return
	if not is_finite(delta) or delta <= 0.0:
		return
	var safe_dt: float = clampf(delta, 0.0, 0.1)
	_time = fmod(_time + safe_dt, 3600.0) if is_finite(_time) else safe_dt
	if _preview_actor != null and is_instance_valid(_preview_actor):
		var rot_y: float = _preview_actor.rotation.y
		if not is_finite(rot_y):
			rot_y = 0.0
		var next_y: float = rot_y + safe_dt * 0.75
		_preview_actor.rotation.y = wrapf(next_y, -PI, PI) if is_finite(next_y) else 0.0
	if _preview_pedestal != null and is_instance_valid(_preview_pedestal):
		var ped_y: float = _preview_pedestal.rotation.y
		if not is_finite(ped_y):
			ped_y = 0.0
		var next_py: float = ped_y - safe_dt * 0.18
		_preview_pedestal.rotation.y = wrapf(next_py, -PI, PI) if is_finite(next_py) else 0.0
	if _preview_back_halo != null and is_instance_valid(_preview_back_halo):
		var bh_pulse: float = _preview_back_halo_base_scale * (1.0 + sin(_time * 1.8) * 0.025)
		if is_finite(bh_pulse) and bh_pulse > 0.1:
			_preview_back_halo.scale = Vector3.ONE * bh_pulse


func _capture_button_styles(sample: Button) -> Dictionary:
	var out: Dictionary = {}
	if sample == null or not is_instance_valid(sample):
		return out
	for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		if sample.has_theme_stylebox_override(st):
			out[st] = sample.get_theme_stylebox(st)
	for col_k: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		if sample.has_theme_color_override(col_k):
			out["c_" + col_k] = sample.get_theme_color(col_k)
	return out


func _apply_button_styles(btn: Button, styles: Dictionary) -> void:
	if btn == null or not is_instance_valid(btn) or styles.is_empty():
		return
	for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		if styles.has(st):
			var sb_v: Variant = styles[st]
			if sb_v is StyleBox:
				btn.add_theme_stylebox_override(st, sb_v as StyleBox)
	for col_k: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		var ck: String = "c_" + col_k
		if styles.has(ck):
			var col_v: Variant = styles[ck]
			if col_v is Color:
				btn.add_theme_color_override(col_k, col_v as Color)


func _attach_glass_sheen(panel: PanelContainer, corner_r: float, sheen_alpha: float = 0.055, rim_alpha: float = 0.28) -> void:
	if panel == null or not is_instance_valid(panel):
		return
	var sheen_sb: StyleBoxFlat = StyleBoxFlat.new()
	sheen_sb.bg_color = Color(0.68, 0.95, 1.0, sheen_alpha)
	var top_r: int = maxi(4, int(corner_r) - 2)
	sheen_sb.corner_radius_top_left = top_r
	sheen_sb.corner_radius_top_right = top_r
	sheen_sb.border_blend = true
	sheen_sb.corner_detail = 12
	sheen_sb.anti_aliasing = true
	sheen_sb.anti_aliasing_size = 1.2
	panel.draw.connect(func() -> void:
		if not is_instance_valid(panel) or not is_finite(corner_r) or corner_r < 0.0:
			return
		var sz: Vector2 = panel.size
		if not sz.is_finite() or sz.x <= corner_r * 2.0 + 6.0 or sz.y < 18.0:
			return
		var band_h: float = clampf(sz.y * 0.40, 10.0, 120.0)
		var bot_r: int = maxi(4, mini(top_r, int(band_h * 0.45)))
		sheen_sb.corner_radius_bottom_left = bot_r
		sheen_sb.corner_radius_bottom_right = bot_r
		panel.draw_style_box(sheen_sb, Rect2(Vector2(2.0, 2.0), Vector2(sz.x - 4.0, band_h)))

		var x0: float = corner_r + 2.0
		var x1: float = sz.x - corner_r - 2.0
		var span: float = x1 - x0
		if span > 16.0:
			var y: float = 1.5
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(x0, y),
				Vector2(x0 + span * 0.22, y),
				Vector2(x0 + span * 0.50, y),
				Vector2(x0 + span * 0.78, y),
				Vector2(x1, y),
			])
			var cols: PackedColorArray = PackedColorArray([
				Color(0.56, 0.96, 1.0, 0.0),
				Color(0.68, 0.98, 1.0, rim_alpha * 0.72),
				Color(0.92, 1.0, 1.0, rim_alpha),
				Color(0.68, 0.98, 1.0, rim_alpha * 0.72),
				Color(0.56, 0.96, 1.0, 0.0),
			])
			panel.draw_polyline_colors(pts, cols, 1.5, true)
	)


func _apply_glass_finish(sb: StyleBoxFlat, shadow_col: Color = Color(0.01, 0.04, 0.10, 0.46), shadow_sz: int = 10, shadow_off: Vector2 = Vector2(0.0, 3.0)) -> void:
	if sb == null:
		return
	sb.border_blend = true
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	sb.shadow_color = shadow_col
	sb.shadow_size = shadow_sz
	sb.shadow_offset = shadow_off


func _clone_styles_with_margins(src: Dictionary, ml: int, mr: int, mt: int, mb: int, radius: int = -1) -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in src.keys():
		var ks: String = str(k)
		var val: Variant = src[k]
		if val is StyleBoxFlat:
			var sb: StyleBoxFlat = (val as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.content_margin_left = ml
			sb.content_margin_right = mr
			sb.content_margin_top = mt
			sb.content_margin_bottom = mb
			sb.border_blend = true
			sb.corner_detail = 12
			sb.anti_aliasing = true
			sb.anti_aliasing_size = 1.2
			if radius >= 0:
				UITheme._apply_drop_shape(sb, radius)
			out[ks] = sb
		else:
			out[ks] = val
	return out


func _make_compact_badge_style(rim_col: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.056, 0.176, 0.211, 0.78), rim_col, 12, 1)
	_apply_glass_finish(sb, Color(0.01, 0.04, 0.10, 0.36), 3, Vector2(0.0, 1.0))
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb


func _build_ui() -> void:
	var p_sample: Button = UITheme.make_primary_button("", Vector2(0.0, 36.0))
	_primary_btn_styles = _capture_button_styles(p_sample)
	p_sample.free()
	var s_sample: Button = UITheme.make_secondary_button("", Vector2(0.0, 36.0))
	_secondary_btn_styles = _capture_button_styles(s_sample)
	s_sample.free()
	_tab_primary_styles = _clone_styles_with_margins(_primary_btn_styles, 8, 8, 4, 4, 12)
	_tab_secondary_styles = _clone_styles_with_margins(_secondary_btn_styles, 8, 8, 4, 4, 12)
	_entry_primary_styles = _clone_styles_with_margins(_primary_btn_styles, 10, 10, 6, 6, 13)
	_entry_secondary_styles = _clone_styles_with_margins(_secondary_btn_styles, 10, 10, 6, 6, 13)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_card = PanelContainer.new()
	_card_style = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.92), Color(0.34, 0.88, 0.94, 0.42), 22, 1)
	_apply_glass_finish(_card_style, Color(0.01, 0.04, 0.10, 0.56), 18, Vector2(0.0, 6.0))
	_card.add_theme_stylebox_override("panel", _card_style)
	_attach_glass_sheen(_card, 22.0, 0.055, 0.28)
	center.add_child(_card)

	_main_v = VBoxContainer.new()
	_main_v.add_theme_constant_override("separation", 8)
	_card.add_child(_main_v)

	# Header
	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 8)
	_main_v.add_child(hdr)
	var gp_hdr_tex: Texture2D = AssetLib.icon("planet", 24)
	if gp_hdr_tex != null:
		var gp_hdr_ic: TextureRect = TextureRect.new()
		gp_hdr_ic.name = "GloopediaHeaderIcon"
		gp_hdr_ic.texture = gp_hdr_tex
		gp_hdr_ic.custom_minimum_size = Vector2(24.0, 24.0)
		gp_hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gp_hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gp_hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		gp_hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(gp_hdr_ic)
	_title_lbl = Label.new()
	_title_lbl.text = "GLOOPEDIA — Kreaturen- & Welten-Archiv"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	_title_lbl.add_theme_font_size_override("font_size", 19)
	_title_lbl.add_theme_color_override("font_color", Color(0.88, 0.99, 1.0))
	_title_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_title_lbl.add_theme_constant_override("shadow_offset_y", 1)
	hdr.add_child(_title_lbl)

	var close_b: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	close_b.tooltip_text = "Schließen"
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_b.pressed.connect(func() -> void: visible = false)
	hdr.add_child(close_b)

	# Luminous Aqua-Mint Ocean-Glass hairline divider
	var div: ColorRect = ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 2.0)
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	div.color = Color(0.36, 0.95, 0.88, 0.30)
	_main_v.add_child(div)

	# Category tabs (unified frosted ocean-slate glass, active tab highlighted in Aqua-Mint)
	_tabs_flow = HFlowContainer.new()
	_tabs_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs_flow.add_theme_constant_override("h_separation", 5)
	_tabs_flow.add_theme_constant_override("v_separation", 5)
	_main_v.add_child(_tabs_flow)
	for tp: Array in [
		["Zellen", "cell", "dna"],
		["Kreaturen", "creature", "leaf"],
		["Stamm", "outfit", "tribe"],
		["Fahrzeuge", "vehicle", "vehicle"],
		["Gebäude", "building", "city"],
		["Raumschiffe", "spaceship", "ufo"],
		["Pollen", "pollen", "star"],
	]:
		var t_lbl: String = str(tp[0])
		var t_mode: String = str(tp[1])
		var t_ic: String = str(tp[2])
		var tb: Button = UITheme.make_secondary_button(t_lbl, Vector2(0.0, 32.0), t_ic)
		tb.add_theme_constant_override("icon_max_width", 16)
		tb.add_theme_constant_override("h_separation", 5)
		tb.add_theme_font_override("font", UITheme.get_ui_font(700))
		tb.add_theme_font_size_override("font_size", 11)
		tb.autowrap_mode = TextServer.AUTOWRAP_OFF
		_apply_button_styles(tb, _tab_secondary_styles)
		tb.pressed.connect(func() -> void: _populate_tab(t_mode))
		_tabs_flow.add_child(tb)
		_tab_buttons[t_mode] = tb

	# Compact asynchronous Pollen Share / Import bar (visible on Pollen tab)
	_pollen_bar = PanelContainer.new()
	_pollen_bar.name = "PollenBar"
	_pollen_bar.visible = false
	_pollen_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pb_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.048, 0.154, 0.185, 0.80), Color(0.36, 0.95, 0.88, 0.34), 14, 1)
	_apply_glass_finish(pb_sb, Color(0.01, 0.04, 0.10, 0.42), 6, Vector2(0.0, 2.0))
	pb_sb.content_margin_left = 10
	pb_sb.content_margin_right = 10
	pb_sb.content_margin_top = 6
	pb_sb.content_margin_bottom = 6
	_pollen_bar.add_theme_stylebox_override("panel", pb_sb)
	_main_v.add_child(_pollen_bar)

	var pb_flow: HFlowContainer = HFlowContainer.new()
	pb_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb_flow.add_theme_constant_override("h_separation", 8)
	pb_flow.add_theme_constant_override("v_separation", 6)
	_pollen_bar.add_child(pb_flow)

	_pollen_share_btn = UITheme.make_secondary_button("Teilen / Code kopieren", Vector2(148.0, 34.0), "dna")
	_pollen_share_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pollen_share_btn.add_theme_font_size_override("font_size", 11)
	_pollen_share_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pollen_share_btn.pressed.connect(_on_pollen_share_pressed)
	pb_flow.add_child(_pollen_share_btn)

	var imp_row: HBoxContainer = HBoxContainer.new()
	imp_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	imp_row.add_theme_constant_override("separation", 6)
	pb_flow.add_child(imp_row)

	_pollen_import_edit = LineEdit.new()
	_pollen_import_edit.placeholder_text = "GLOOP1-…"
	_pollen_import_edit.max_length = PollenManager.MAX_CODE_LENGTH + 256
	_pollen_import_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pollen_import_edit.custom_minimum_size = Vector2(100.0, 34.0)
	_pollen_import_edit.add_theme_font_override("font", UITheme.get_ui_font(600))
	_pollen_import_edit.add_theme_font_size_override("font_size", 12)
	_pollen_import_edit.text_submitted.connect(func(_txt: String) -> void: _on_pollen_import_pressed())
	imp_row.add_child(_pollen_import_edit)

	_pollen_import_btn = UITheme.make_primary_button("Import", Vector2(82.0, 34.0), "check")
	_pollen_import_btn.add_theme_font_size_override("font_size", 11)
	_pollen_import_btn.pressed.connect(_on_pollen_import_pressed)
	imp_row.add_child(_pollen_import_btn)

	_pollen_toast = PanelContainer.new()
	_pollen_toast.name = "PollenToast"
	_pollen_toast.visible = false
	_pollen_toast.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pt_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.040, 0.176, 0.211, 0.92), Color(0.38, 0.88, 0.96, 0.50), 12, 1)
	_apply_glass_finish(pt_sb, Color(0.01, 0.05, 0.12, 0.48), 8, Vector2(0.0, 2.0))
	_pollen_toast.add_theme_stylebox_override("panel", pt_sb)
	_main_v.add_child(_pollen_toast)

	var pt_row: HBoxContainer = HBoxContainer.new()
	pt_row.name = "PollenToastRow"
	pt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pt_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pt_row.add_theme_constant_override("separation", 6)
	pt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pollen_toast.add_child(pt_row)

	_pollen_toast_icon = TextureRect.new()
	_pollen_toast_icon.name = "PollenToastIcon"
	_pollen_toast_icon.custom_minimum_size = Vector2(16.0, 16.0)
	_pollen_toast_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pollen_toast_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pollen_toast_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pollen_toast_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pt_row.add_child(_pollen_toast_icon)

	_pollen_toast_lbl = Label.new()
	_pollen_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_pollen_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pollen_toast_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pollen_toast_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pollen_toast_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_pollen_toast_lbl.add_theme_font_size_override("font_size", 12)
	_pollen_toast_lbl.add_theme_color_override("font_color", Color(0.86, 0.98, 1.0))
	pt_row.add_child(_pollen_toast_lbl)

	# Scrollable responsive body (switches between side-by-side & vertical stack)
	_body_scroll = ScrollContainer.new()
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main_v.add_child(_body_scroll)

	_body_scroll_pad = MarginContainer.new()
	_body_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll_pad.add_theme_constant_override("margin_right", 0)
	_body_scroll.add_child(_body_scroll_pad)

	_body_box = BoxContainer.new()
	_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_box.add_theme_constant_override("separation", 10)
	_body_scroll_pad.add_child(_body_box)

	_list_scroll = ScrollContainer.new()
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_box.add_child(_list_scroll)

	_list_scroll_pad = MarginContainer.new()
	_list_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_scroll_pad.add_theme_constant_override("margin_right", 8)
	_list_scroll.add_child(_list_scroll_pad)

	_grid = HFlowContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_list_scroll_pad.add_child(_grid)

	# 3D Turntable preview card
	_right_panel = PanelContainer.new()
	_right_panel.custom_minimum_size = Vector2(280.0, 0.0)
	var rp_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.048, 0.154, 0.185, 0.82), Color(0.36, 0.88, 0.94, 0.36), 16, 1)
	_apply_glass_finish(rp_sb, Color(0.01, 0.04, 0.10, 0.46), 10, Vector2(0.0, 3.0))
	rp_sb.content_margin_left = 12
	rp_sb.content_margin_right = 12
	rp_sb.content_margin_top = 10
	rp_sb.content_margin_bottom = 10
	_right_panel.add_theme_stylebox_override("panel", rp_sb)
	_body_box.add_child(_right_panel)

	var rv: VBoxContainer = VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	_right_panel.add_child(rv)

	# Rounded Ocean-Glass 3D Preview frame matching SpaceDiplomacyDialog
	_vp_frame = PanelContainer.new()
	_vp_frame.name = "PreviewFrame"
	_vp_frame.custom_minimum_size = Vector2(252.0, 165.0)
	_vp_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vp_back_sb: StyleBoxFlat = StyleBoxFlat.new()
	vp_back_sb.bg_color = Color(0.016, 0.077, 0.092, 0.96)
	vp_back_sb.border_blend = true
	UITheme._apply_drop_shape(vp_back_sb, 12)
	vp_back_sb.corner_detail = 12
	vp_back_sb.anti_aliasing = true
	vp_back_sb.anti_aliasing_size = 1.2
	vp_back_sb.content_margin_left = 0
	vp_back_sb.content_margin_right = 0
	vp_back_sb.content_margin_top = 0
	vp_back_sb.content_margin_bottom = 0
	_vp_frame.add_theme_stylebox_override("panel", vp_back_sb)
	rv.add_child(_vp_frame)

	_vp_box = SubViewportContainer.new()
	_vp_box.stretch = true
	_vp_box.custom_minimum_size = Vector2(252.0, 165.0)
	_vp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vp_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vp_shader: Shader = Shader.new()
	vp_shader.code = """shader_type canvas_item;
uniform float radius_px = 12.0;
uniform vec2 rect_size = vec2(252.0, 148.0);
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (rect_size.x > 2.0 && rect_size.y > 2.0) {
		float r = clamp(radius_px, 0.0, min(rect_size.x, rect_size.y) * 0.5);
		vec2 p = (UV - 0.5) * rect_size;
		vec2 b = rect_size * 0.5 - vec2(r);
		vec2 q = abs(p) - b;
		float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
		float a = 1.0 - smoothstep(-0.75, 0.75, d);
		COLOR = vec4(c.rgb, c.a * a);
	} else {
		COLOR = c;
	}
}
"""
	var vp_mat: ShaderMaterial = ShaderMaterial.new()
	vp_mat.shader = vp_shader
	vp_mat.set_shader_parameter("radius_px", 12.0)
	vp_mat.set_shader_parameter("rect_size", Vector2(252.0, 165.0))
	_vp_box.material = vp_mat
	_vp_box.resized.connect(_update_vp_shader_size)
	_vp_frame.add_child(_vp_box)

	var vp_rim: Panel = Panel.new()
	vp_rim.name = "PreviewRim"
	vp_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp_rim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vp_rim.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vp_rim_sb: StyleBoxFlat = StyleBoxFlat.new()
	vp_rim_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	vp_rim_sb.border_color = Color(0.42, 0.90, 0.98, 0.44)
	vp_rim_sb.set_border_width_all(1)
	vp_rim_sb.border_width_top = 2
	vp_rim_sb.border_blend = true
	UITheme._apply_drop_shape(vp_rim_sb, 12)
	vp_rim_sb.corner_detail = 12
	vp_rim_sb.anti_aliasing = true
	vp_rim_sb.anti_aliasing_size = 1.2
	vp_rim_sb.content_margin_left = 0
	vp_rim_sb.content_margin_right = 0
	vp_rim_sb.content_margin_top = 0
	vp_rim_sb.content_margin_bottom = 0
	vp_rim.add_theme_stylebox_override("panel", vp_rim_sb)
	_vp_frame.add_child(vp_rim)

	_svp = SubViewport.new()
	_svp.size = Vector2i(252, 148)
	_svp.own_world_3d = true
	_svp.transparent_bg = false
	_svp.msaa_3d = Viewport.MSAA_4X
	_svp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_vp_box.add_child(_svp)

	var env_n: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.09, 0.17)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.65, 0.78, 0.90)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.38
	env_n.environment = env
	_svp.add_child(env_n)

	_preview_cam = Camera3D.new()
	_preview_cam.fov = 48.0
	_svp.add_child(_preview_cam)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 35.0, 0.0)
	sun.light_energy = 0.86
	_svp.add_child(sun)

	var rim: DirectionalLight3D = DirectionalLight3D.new()
	rim.name = "GloopediaRimLight"
	rim.rotation_degrees = Vector3(-18.0, -142.0, 0.0)
	rim.light_color = Color(0.46, 0.88, 1.0)
	rim.light_energy = 0.56
	_svp.add_child(rim)

	_preview_root = Node3D.new()
	_svp.add_child(_preview_root)

	_preview_pedestal = Node3D.new()
	_preview_pedestal.name = "GloopediaPedestal"
	_svp.add_child(_preview_pedestal)

	var disc_m: CylinderMesh = CylinderMesh.new()
	disc_m.top_radius = 1.18
	disc_m.bottom_radius = 1.26
	disc_m.height = 0.08
	disc_m.radial_segments = 36
	var disc_mat: StandardMaterial3D = StandardMaterial3D.new()
	disc_mat.albedo_color = Color(0.08, 0.16, 0.26)
	disc_mat.roughness = 0.34
	disc_mat.metallic = 0.28
	var disc_mi: MeshInstance3D = MeshInstance3D.new()
	disc_mi.name = "GloopediaTurntableDisc"
	disc_mi.mesh = disc_m
	disc_mi.material_override = disc_mat
	disc_mi.position = Vector3(0.0, -0.05, 0.0)
	disc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview_pedestal.add_child(disc_mi)

	var outer_m: TorusMesh = TorusMesh.new()
	outer_m.inner_radius = 1.13
	outer_m.outer_radius = 1.20
	outer_m.rings = 32
	outer_m.ring_segments = 12
	var outer_mat: StandardMaterial3D = StandardMaterial3D.new()
	outer_mat.albedo_color = Color(0.36, 0.94, 0.96)
	outer_mat.emission_enabled = true
	outer_mat.emission = Color(0.34, 0.92, 0.96)
	outer_mat.emission_energy_multiplier = 0.95
	outer_mat.roughness = 0.22
	var outer_mi: MeshInstance3D = MeshInstance3D.new()
	outer_mi.name = "GloopediaTurntableOuterRing"
	outer_mi.mesh = outer_m
	outer_mi.material_override = outer_mat
	outer_mi.position = Vector3(0.0, -0.008, 0.0)
	outer_mi.scale = Vector3(1.0, 0.32, 1.0)
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview_pedestal.add_child(outer_mi)

	var inner_m: TorusMesh = TorusMesh.new()
	inner_m.inner_radius = 0.68
	inner_m.outer_radius = 0.72
	inner_m.rings = 28
	inner_m.ring_segments = 10
	var inner_mat: StandardMaterial3D = StandardMaterial3D.new()
	inner_mat.albedo_color = Color(0.32, 0.88, 0.84)
	inner_mat.emission_enabled = true
	inner_mat.emission = Color(0.28, 0.84, 0.80)
	inner_mat.emission_energy_multiplier = 0.65
	inner_mat.roughness = 0.26
	var inner_mi: MeshInstance3D = MeshInstance3D.new()
	inner_mi.name = "GloopediaTurntableInnerRing"
	inner_mi.mesh = inner_m
	inner_mi.material_override = inner_mat
	inner_mi.position = Vector3(0.0, -0.005, 0.0)
	inner_mi.scale = Vector3(1.0, 0.30, 1.0)
	inner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview_pedestal.add_child(inner_mi)

	var ticks_root: Node3D = Node3D.new()
	ticks_root.name = "GloopediaCompassTicks"
	_preview_pedestal.add_child(ticks_root)
	var tick_mesh: BoxMesh = BoxMesh.new()
	tick_mesh.size = Vector3(0.032, 0.012, 0.14)
	var tick_mat: StandardMaterial3D = StandardMaterial3D.new()
	tick_mat.albedo_color = Color(0.38, 0.96, 0.94, 0.46)
	tick_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tick_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tick_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tick_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for ti: int in range(8):
		var ang: float = float(ti) * TAU / 8.0
		var tick_mi: MeshInstance3D = MeshInstance3D.new()
		tick_mi.name = "Tick_%d" % ti
		tick_mi.mesh = tick_mesh
		tick_mi.material_override = tick_mat
		tick_mi.position = Vector3(sin(ang) * 1.00, 0.002, cos(ang) * 1.00)
		tick_mi.rotation = Vector3(0.0, ang, 0.0)
		tick_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ticks_root.add_child(tick_mi)

	_preview_back_halo = MeshInstance3D.new()
	_preview_back_halo.name = "GloopediaBackHalo"
	var bh_torus: TorusMesh = TorusMesh.new()
	bh_torus.inner_radius = 1.18
	bh_torus.outer_radius = 1.24
	bh_torus.rings = 36
	bh_torus.ring_segments = 10
	_preview_back_halo.mesh = bh_torus
	var bh_mat: StandardMaterial3D = StandardMaterial3D.new()
	bh_mat.albedo_color = Color(0.28, 0.88, 0.98, 0.30)
	bh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bh_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bh_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_preview_back_halo.material_override = bh_mat
	_preview_back_halo.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_preview_back_halo.position = Vector3(0.0, 0.80, -1.28)
	_preview_back_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_svp.add_child(_preview_back_halo)

	_frame_preview_camera("creature")

	_detail_title = Label.new()
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title.add_theme_font_override("font", UITheme.get_display_font(650))
	_detail_title.add_theme_font_size_override("font_size", 16)
	_detail_title.add_theme_color_override("font_color", Color(0.88, 0.99, 1.0))
	_detail_title.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_detail_title.add_theme_constant_override("shadow_offset_y", 1)
	rv.add_child(_detail_title)

	_badge_row = HFlowContainer.new()
	_badge_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_badge_row.add_theme_constant_override("h_separation", 5)
	_badge_row.add_theme_constant_override("v_separation", 3)
	rv.add_child(_badge_row)

	_creator_badge = PanelContainer.new()
	_creator_badge.name = "CreatorBadge"
	_creator_badge.add_theme_stylebox_override("panel", _make_compact_badge_style(Color(0.46, 0.88, 0.98, 0.42)))
	var c_row: HBoxContainer = HBoxContainer.new()
	c_row.name = "CreatorBadgeRow"
	c_row.alignment = BoxContainer.ALIGNMENT_CENTER
	c_row.add_theme_constant_override("separation", 4)
	_creator_badge.add_child(c_row)
	_creator_icon = TextureRect.new()
	_creator_icon.name = "CreatorBadgeIcon"
	_creator_icon.texture = AssetLib.icon("tribe", 12)
	_creator_icon.custom_minimum_size = Vector2(12.0, 12.0)
	_creator_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_creator_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_creator_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_creator_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_row.add_child(_creator_icon)
	_creator_lbl = Label.new()
	_creator_lbl.name = "Label"
	_creator_lbl.text = "@Du"
	_creator_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_creator_lbl.add_theme_font_size_override("font_size", 11)
	_creator_lbl.add_theme_color_override("font_color", Color(0.76, 0.94, 0.98))
	c_row.add_child(_creator_lbl)
	_badge_row.add_child(_creator_badge)

	_mode_diet_badge = PanelContainer.new()
	_mode_diet_badge.name = "ModeDietBadge"
	_mode_diet_badge.add_theme_stylebox_override("panel", _make_compact_badge_style(Color(0.84, 0.80, 0.62, 0.42)))
	var m_row: HBoxContainer = HBoxContainer.new()
	m_row.name = "ModeDietBadgeRow"
	m_row.alignment = BoxContainer.ALIGNMENT_CENTER
	m_row.add_theme_constant_override("separation", 4)
	_mode_diet_badge.add_child(m_row)
	_mode_diet_icon = TextureRect.new()
	_mode_diet_icon.name = "ModeDietBadgeIcon"
	_mode_diet_icon.texture = AssetLib.icon("leaf", 12)
	_mode_diet_icon.custom_minimum_size = Vector2(12.0, 12.0)
	_mode_diet_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mode_diet_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mode_diet_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mode_diet_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m_row.add_child(_mode_diet_icon)
	_mode_diet_lbl = Label.new()
	_mode_diet_lbl.name = "Label"
	_mode_diet_lbl.text = "KREATUR"
	_mode_diet_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_mode_diet_lbl.add_theme_font_size_override("font_size", 11)
	_mode_diet_lbl.add_theme_color_override("font_color", Color(0.92, 0.90, 0.80))
	m_row.add_child(_mode_diet_lbl)
	_badge_row.add_child(_mode_diet_badge)

	_stats_card = PanelContainer.new()
	_stats_card.name = "StatsCard"
	_stats_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.024, 0.088, 0.106, 0.68), Color(0.36, 0.88, 0.94, 0.24), 12, 1)
	_apply_glass_finish(st_sb, Color(0.01, 0.04, 0.10, 0.40), 4, Vector2(0.0, 2.0))
	st_sb.content_margin_left = 10
	st_sb.content_margin_right = 10
	st_sb.content_margin_top = 6
	st_sb.content_margin_bottom = 6
	_stats_card.add_theme_stylebox_override("panel", st_sb)
	rv.add_child(_stats_card)

	var stats_body: VBoxContainer = VBoxContainer.new()
	stats_body.name = "StatsCardBody"
	stats_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_body.add_theme_constant_override("separation", 0)
	_stats_card.add_child(stats_body)

	_stat_grid = GridContainer.new()
	_stat_grid.name = "GloopediaStatGrid"
	_stat_grid.columns = 3
	_stat_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stat_grid.add_theme_constant_override("h_separation", 8)
	_stat_grid.add_theme_constant_override("v_separation", 5)
	stats_body.add_child(_stat_grid)

	var stat_specs: Array = [
		["hp", "heart", "HP 0"],
		["speed", "boost", "Tempo 0"],
		["dna", "dna", "DNA 0"],
		["combat", "combat", "Kampf 0"],
		["social", "diplomacy", "Sozial 0"],
		["last", "build", "Beine 0"],
	]
	for sp: Array in stat_specs:
		var sk: String = str(sp[0])
		var ic_name: String = str(sp[1])
		var def_txt: String = str(sp[2])
		var cell: HBoxContainer = HBoxContainer.new()
		cell.name = "StatCell_" + sk
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 4)
		_stat_grid.add_child(cell)

		var ic: TextureRect = TextureRect.new()
		ic.name = "StatIcon_" + sk
		ic.texture = AssetLib.icon(ic_name, 14)
		ic.custom_minimum_size = Vector2(14.0, 14.0)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(ic)
		_stat_icon_rects[sk] = ic

		var lbl: Label = Label.new()
		lbl.name = "StatLabel_" + sk
		lbl.text = def_txt
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.88, 0.96, 0.99))
		cell.add_child(lbl)
		_stat_val_labels[sk] = lbl

	_detail_stats = Label.new()
	_detail_stats.visible = false
	_detail_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_stats.add_theme_font_override("font", UITheme.get_ui_font(600))
	_detail_stats.add_theme_font_size_override("font_size", 12)
	_detail_stats.add_theme_constant_override("line_spacing", 3)
	_detail_stats.add_theme_color_override("font_color", Color(0.88, 0.96, 0.99))
	stats_body.add_child(_detail_stats)

	_edit_btn = UITheme.make_primary_button("Im 3D-Editor bearbeiten", Vector2(0.0, 38.0), "build")
	_edit_btn.add_theme_font_size_override("font_size", 12)
	_edit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_edit_btn.pressed.connect(func() -> void:
		var edit_mode: String = _normalize_mode(_selected_mode)
		if _selected_dna.is_empty():
			if _active_tab == "pollen":
				return
		else:
			GameState.set_dna_for_mode(edit_mode, _selected_dna)
		visible = false
		GameState.open_editor(edit_mode, GameState.current_stage)
	)
	rv.add_child(_edit_btn)


func _update_vp_shader_size() -> void:
	if _vp_box == null or not is_instance_valid(_vp_box):
		return
	var mat: Material = _vp_box.material
	if mat is ShaderMaterial:
		var sm: ShaderMaterial = mat as ShaderMaterial
		var sz: Vector2 = _vp_box.size
		if not sz.is_finite() or sz.x <= 1.0 or sz.y <= 1.0:
			sz = _vp_box.custom_minimum_size
		if not sz.is_finite() or sz.x <= 1.0 or sz.y <= 1.0:
			sz = Vector2(252.0, 165.0)
		sm.set_shader_parameter("rect_size", sz)


func _on_layout_changed(_info: Dictionary) -> void:
	_relayout()


func _relayout() -> void:
	if _card == null or not is_instance_valid(_card):
		return
	var stacked: bool = LayoutManager.is_narrow_phone() or LayoutManager.is_portrait
	UITheme.clamp_modal_card(_card, Vector2(804.0, 724.0) if stacked else Vector2(1180.0, 640.0), 14.0)
	var vp_h: float = LayoutManager.viewport_size.y
	var short_land: bool = (not stacked) and is_finite(vp_h) and (vp_h < 520.0)
	if _card_style != null:
		_card_style.content_margin_left = 12 if stacked else (16 if short_land else 18)
		_card_style.content_margin_right = 12 if stacked else (16 if short_land else 18)
		_card_style.content_margin_top = 12 if stacked else (10 if short_land else 14)
		_card_style.content_margin_bottom = 12 if stacked else (10 if short_land else 14)
	if _main_v != null and is_instance_valid(_main_v):
		_main_v.add_theme_constant_override("separation", 6 if short_land else 8)
	if _tabs_flow != null and is_instance_valid(_tabs_flow):
		_tabs_flow.add_theme_constant_override("h_separation", 4 if stacked else 5)
		_tabs_flow.add_theme_constant_override("v_separation", 4 if stacked else 5)
	for key: Variant in _tab_buttons.keys():
		var tb: Button = _tab_buttons[key] as Button
		if tb != null and is_instance_valid(tb):
			tb.add_theme_font_size_override("font_size", 11 if (stacked or short_land) else 12)
			tb.custom_minimum_size = Vector2(0.0, 32.0 if (stacked or short_land) else 34.0)
	if _title_lbl != null and is_instance_valid(_title_lbl):
		_title_lbl.add_theme_font_size_override("font_size", 16 if stacked else (17 if short_land else 19))
	var compact_stats: bool = stacked or short_land
	if _detail_stats != null and is_instance_valid(_detail_stats):
		_detail_stats.add_theme_font_size_override("font_size", 11 if compact_stats else 12)
	if _stat_grid != null and is_instance_valid(_stat_grid):
		_stat_grid.add_theme_constant_override("h_separation", 4 if compact_stats else 8)
		_stat_grid.add_theme_constant_override("v_separation", 4 if compact_stats else 5)
	for sk_v: Variant in _stat_val_labels.keys():
		var sl: Label = _stat_val_labels[sk_v] as Label
		if sl != null and is_instance_valid(sl):
			sl.add_theme_font_size_override("font_size", 11 if compact_stats else 12)
	for sk_i: Variant in _stat_icon_rects.keys():
		var sr: TextureRect = _stat_icon_rects[sk_i] as TextureRect
		if sr != null and is_instance_valid(sr):
			sr.custom_minimum_size = Vector2(12.0, 12.0) if compact_stats else Vector2(14.0, 14.0)
	if _edit_btn != null and is_instance_valid(_edit_btn):
		_edit_btn.custom_minimum_size = Vector2(0.0, 34.0 if short_land else 38.0)
	if _body_box != null and is_instance_valid(_body_box):
		_body_box.vertical = stacked
		if _right_panel != null and is_instance_valid(_right_panel) and _right_panel.get_parent() == _body_box:
			_body_box.move_child(_right_panel, 0 if stacked else _body_box.get_child_count() - 1)
	if _body_scroll_pad != null and is_instance_valid(_body_scroll_pad):
		_body_scroll_pad.add_theme_constant_override("margin_right", 6 if stacked else 0)
	if _list_scroll_pad != null and is_instance_valid(_list_scroll_pad):
		_list_scroll_pad.add_theme_constant_override("margin_right", 0 if stacked else 8)
	if _list_scroll != null and is_instance_valid(_list_scroll):
		if stacked:
			_list_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			_list_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		else:
			_list_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
			_list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if _right_panel != null and is_instance_valid(_right_panel) and _vp_box != null and is_instance_valid(_vp_box):
		var frame_valid: bool = _vp_frame != null and is_instance_valid(_vp_frame)
		if stacked:
			_right_panel.custom_minimum_size = Vector2(0.0, 0.0)
			_right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if frame_valid:
				_vp_frame.custom_minimum_size = Vector2(0.0, 112.0)
			_vp_box.custom_minimum_size = Vector2(0.0, 112.0)
		elif short_land:
			_right_panel.custom_minimum_size = Vector2(280.0, 0.0)
			_right_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
			if frame_valid:
				_vp_frame.custom_minimum_size = Vector2(252.0, 108.0)
			_vp_box.custom_minimum_size = Vector2(252.0, 108.0)
		else:
			_right_panel.custom_minimum_size = Vector2(280.0, 0.0)
			_right_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
			if frame_valid:
				_vp_frame.custom_minimum_size = Vector2(252.0, 165.0)
			_vp_box.custom_minimum_size = Vector2(252.0, 165.0)
	call_deferred("_update_vp_shader_size")


func _show_toast(msg: String, accent: Color = UITheme.ACCENT_GREEN, icon_name: String = "") -> void:
	if _pollen_toast == null or not is_instance_valid(_pollen_toast) or _pollen_toast_lbl == null or not is_instance_valid(_pollen_toast_lbl):
		return
	var resolved_ic: String = icon_name.strip_edges()
	if resolved_ic.is_empty():
		if accent == UITheme.ACCENT_RED:
			resolved_ic = "close"
		elif accent == UITheme.ACCENT_AMBER:
			resolved_ic = "star"
		else:
			resolved_ic = "check"
	if _pollen_toast_icon != null and is_instance_valid(_pollen_toast_icon):
		var t_tex: Texture2D = AssetLib.icon(resolved_ic, 16)
		_pollen_toast_icon.texture = t_tex
		_pollen_toast_icon.visible = (t_tex != null)
	_pollen_toast_lbl.text = msg
	var pt_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.06, 0.19, 0.24, 0.94), accent, 12, 1)
	_apply_glass_finish(pt_sb, Color(0.01, 0.05, 0.12, 0.48), 8, Vector2(0.0, 2.0))
	_pollen_toast.add_theme_stylebox_override("panel", pt_sb)
	_pollen_toast.visible = true
	_pollen_toast.modulate = Color(1.0, 1.0, 1.0, 1.0)
	if not is_inside_tree():
		return
	if _toast_tween != null and is_instance_valid(_toast_tween):
		_toast_tween.kill()
		_toast_tween = null
	var tw: Tween = create_tween()
	if tw == null:
		return
	_toast_tween = tw
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(_pollen_toast, "modulate:a", 0.0, 0.30)
	_toast_tween.tween_callback(func() -> void:
		if _pollen_toast != null and is_instance_valid(_pollen_toast):
			_pollen_toast.visible = false
			_pollen_toast.modulate = Color.WHITE
	)


func _on_pollen_share_pressed() -> void:
	var code: String = PollenManager.publish_local_pollen(GameState.active_creature_dna, "@Du", GameState.species_name).strip_edges()
	if code.is_empty():
		_show_toast("Kein Code erzeugt", UITheme.ACCENT_RED)
		return
	var copied: bool = false
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(code)
		copied = true
	AudioSynth.play_dna()
	TouchInput.vibrate(14)
	var preview: String = code.substr(0, 22) + ("…" if code.length() > 22 else "")
	if copied:
		_show_toast("Code kopiert: %s" % preview, UITheme.ACCENT_GREEN)
	else:
		_show_toast("Pollen gespeichert: %s" % preview, UITheme.ACCENT_GREEN)
	if _active_tab == "pollen":
		_populate_tab("pollen")


func _on_pollen_import_pressed() -> void:
	if _pollen_import_edit == null or not is_instance_valid(_pollen_import_edit):
		return
	var raw_code: String = _pollen_import_edit.text.strip_edges()
	if raw_code.is_empty():
		_show_toast("Bitte einen GLOOP1-Code einfügen", UITheme.ACCENT_AMBER)
		return
	if raw_code.length() > PollenManager.MAX_CODE_LENGTH + 256:
		_show_toast("Ungültiger Pollen-Code", UITheme.ACCENT_RED)
		return
	var res: Dictionary = PollenManager.import_pollen_code(raw_code)
	var dna_v: Variant = res.get("dna", {})
	if res.is_empty() or res.has("error") or not (dna_v is Dictionary) or (dna_v as Dictionary).is_empty():
		_show_toast("Ungültiger Pollen-Code", UITheme.ACCENT_RED)
		return
	_pollen_import_edit.text = ""
	AudioSynth.play_dna()
	TouchInput.vibrate(16)
	var imp_dna: Dictionary = dna_v as Dictionary
	var imp_name: String = str(res.get("species_name", res.get("name", imp_dna.get("name", "Pollen-Wesen")))).strip_edges()
	if imp_name.is_empty():
		imp_name = "Pollen-Wesen"
	var imp_creator: String = _sanitize_creator(res.get("creator", "@Entdecker"), "@Entdecker")
	var imp_mode: String = _normalize_mode(str(res.get("mode", imp_dna.get("mode", "creature"))))
	var imp_code: String = str(res.get("code", "")).strip_edges()
	var imp_item: Dictionary = {
		"title": imp_name,
		"dna": imp_dna,
		"mode": imp_mode,
		"creator": imp_creator,
		"accent": _diet_accent(imp_dna),
		"code": imp_code,
		"is_pollen": true,
	}
	_populate_tab("pollen")
	var match_idx: int = _entry_codes.find(imp_code) if not imp_code.is_empty() else -1
	_highlight_entry_button(match_idx)
	_select_entry(imp_item)
	_show_toast("Importiert: %s (%s)" % [imp_name, imp_creator], UITheme.ACCENT_GREEN)


func _normalize_mode(mode: String) -> String:
	var clean: String = mode.strip_edges().to_lower()
	return clean if _VALID_MODES.has(clean) else "creature"


func _normalize_tab(mode: String) -> String:
	var clean: String = mode.strip_edges().to_lower()
	return clean if _VALID_TABS.has(clean) else "creature"


func _sanitize_creator(raw: Variant, fallback: String = "@Du") -> String:
	var s: String = str(raw).strip_edges()
	if s.is_empty():
		return fallback
	return s if s.begins_with("@") else "@" + s


func _safe_stat_int(val: Variant, fallback: int = 0) -> int:
	if val is int:
		return val
	if val is float:
		var f: float = val as float
		if not is_finite(f):
			return fallback
		return int(round(clampf(f, -999999.0, 999999.0)))
	return fallback


func _diet_accent(dna: Dictionary) -> Color:
	var st: Dictionary = CreatureDNA.compute_stats(dna)
	var diet: String = str(st.get("diet", "omnivore"))
	if diet == "herbivore":
		return UITheme.ACCENT_GREEN
	if diet == "carnivore":
		return UITheme.ACCENT_RED
	return UITheme.ACCENT_BLUE


func _diet_label_de(diet: String) -> String:
	if diet == "herbivore":
		return "Pflanzenfresser"
	if diet == "carnivore":
		return "Fleischfresser"
	return "Allesfresser"


func _mode_label_de(mode: String) -> String:
	match mode:
		"cell":
			return "ZELLE"
		"creature":
			return "KREATUR"
		"outfit":
			return "STAMM"
		"vehicle":
			return "FAHRZEUG"
		"building":
			return "GEBÄUDE"
		"spaceship":
			return "RAUMSCHIFF"
		_:
			var fallback: String = mode.strip_edges().to_upper()
			return fallback if not fallback.is_empty() else "KREATUR"


func _mode_icon_name(mode: String) -> String:
	match _normalize_mode(mode):
		"cell":
			return "dna"
		"creature":
			return "leaf"
		"outfit":
			return "tribe"
		"vehicle":
			return "vehicle"
		"building":
			return "city"
		"spaceship":
			return "ufo"
		_:
			return "star"


func _entry_icon_name(mode: String, dna: Dictionary) -> String:
	var safe_mode: String = _normalize_mode(mode)
	if safe_mode == "cell" or safe_mode == "creature":
		var st: Dictionary = CreatureDNA.compute_stats(dna)
		var diet: String = str(st.get("diet", "omnivore"))
		if diet == "carnivore":
			return "meat"
		if diet == "herbivore":
			return "leaf"
		return "dna" if safe_mode == "cell" else "star"
	return _mode_icon_name(safe_mode)


func _populate_tab(mode: String) -> void:
	var safe_tab: String = _normalize_tab(mode)
	_active_tab = safe_tab
	if _pollen_bar != null and is_instance_valid(_pollen_bar):
		_pollen_bar.visible = (safe_tab == "pollen")
	if _pollen_toast != null and is_instance_valid(_pollen_toast) and safe_tab != "pollen":
		if _toast_tween != null and is_instance_valid(_toast_tween):
			_toast_tween.kill()
			_toast_tween = null
		_pollen_toast.visible = false
		_pollen_toast.modulate = Color.WHITE
	for key: Variant in _tab_buttons.keys():
		var tb: Button = _tab_buttons[key] as Button
		if tb != null and is_instance_valid(tb):
			var is_active: bool = str(key) == safe_tab
			_apply_button_styles(tb, _tab_primary_styles if is_active else _tab_secondary_styles)
			tb.modulate = Color.WHITE if is_active else Color(0.92, 0.97, 1.0, 0.92)
	_entry_buttons.clear()
	_entry_codes.clear()
	if _grid == null or not is_instance_valid(_grid):
		return
	for c: Node in _grid.get_children():
		if is_instance_valid(c):
			_grid.remove_child(c)
			c.queue_free()

	var entries: Array[Dictionary] = []
	if safe_tab == "pollen":
		var raw_pollen: Array[Dictionary] = PollenManager.get_pollen_entries("", true)
		for p: Dictionary in raw_pollen:
			var p_dna_v: Variant = p.get("dna", {})
			if not (p_dna_v is Dictionary) or (p_dna_v as Dictionary).is_empty():
				continue
			var p_dna: Dictionary = p_dna_v as Dictionary
			var p_name: String = str(p.get("species_name", p.get("name", p.get("title", p_dna.get("name", "Pollen-Wesen"))))).strip_edges()
			if p_name.is_empty():
				p_name = "Pollen-Wesen"
			var p_creator: String = _sanitize_creator(p.get("creator", p.get("author", "@Gloop")), "@Gloop")
			var p_mode: String = _normalize_mode(str(p.get("mode", p_dna.get("mode", "creature"))))
			entries.append({
				"title": p_name,
				"dna": p_dna,
				"mode": p_mode,
				"creator": p_creator,
				"accent": _diet_accent(p_dna),
				"code": str(p.get("code", "")).strip_edges(),
				"is_pollen": true,
			})
	else:
		var player_dna: Dictionary = GameState.get_dna_for_mode(safe_tab)
		var player_title: String = str(player_dna.get("name", "")).strip_edges()
		if player_title.is_empty():
			player_title = "Eigene Kreation"
		entries.append({
			"title": player_title,
			"dna": player_dna,
			"mode": safe_tab,
			"creator": "@Du",
			"accent": UITheme.ACCENT_GREEN,
		})

		# Add curated procedural Gloopedia species/blueprints for discovery
		var diets: Array[String] = ["herbivore", "omnivore", "carnivore", "herbivore", "carnivore", "omnivore"]
		for i: int in range(14):
			var sp_dna: Dictionary = CreatureDNA.generate_random_species(8100 + i * 73 + 1000 * [1, 0, 2, 3, 4, 5][_VALID_MODES.find(safe_tab)], safe_tab, diets[i % diets.size()])
			var sp_title: String = str(sp_dna.get("name", "")).strip_edges()
			if sp_title.is_empty():
				sp_title = "Spezies"
			var col: Color = UITheme.ACCENT_GREEN if diets[i % diets.size()] == "herbivore" else (UITheme.ACCENT_RED if diets[i % diets.size()] == "carnivore" else UITheme.ACCENT_BLUE)
			entries.append({
				"title": sp_title,
				"dna": sp_dna,
				"mode": safe_tab,
				"creator": "@Gloopedia",
				"accent": col,
			})

	if _photos == null:
		_photos = CreaturePhotos.new()
		add_child(_photos)
	var portraits: Array[Dictionary] = []
	for entry: Dictionary in entries:
		var shown: Dictionary = (entry["dna"] as Dictionary).duplicate()
		shown["mode"] = _normalize_mode(str(entry.get("mode", safe_tab)))
		portraits.append(shown)
	_photos.show_creatures(portraits)

	for idx: int in range(entries.size()):
		var item: Dictionary = entries[idx]
		var item_mode: String = _normalize_mode(str(item.get("mode", safe_tab)))
		var item_dna_v: Variant = item.get("dna", {})
		if not (item_dna_v is Dictionary):
			continue
		var item_dna: Dictionary = item_dna_v as Dictionary
		var item_creator: String = _sanitize_creator(item.get("creator", "@Du"), "@Du")
		var sub_txt: String = item_creator
		if not bool(item.get("is_pollen", false)):
			if item_mode == "cell" or item_mode == "creature":
				var item_stats: Dictionary = CreatureDNA.compute_stats(item_dna)
				sub_txt = "%s · %s" % [item_creator, _diet_label_de(str(item_stats.get("diet", "omnivore")))]
			else:
				sub_txt = "%s · %s" % [item_creator, _mode_label_de(item_mode)]
		var b: Button = _make_entry_card(str(item.get("title", "Eintrag")), sub_txt, _entry_icon_name(item_mode, item_dna), _photos.picture(str(idx)))
		_apply_button_styles(b, _entry_secondary_styles)
		var captured_idx: int = _entry_buttons.size()
		b.pressed.connect(func() -> void:
			if captured_idx < 0 or captured_idx >= _entry_buttons.size():
				return
			_highlight_entry_button(captured_idx)
			_select_entry(item)
		)
		_grid.add_child(b)
		_entry_buttons.append(b)
		_entry_codes.append(str(item.get("code", "")).strip_edges())

	if not entries.is_empty():
		if _edit_btn != null and is_instance_valid(_edit_btn):
			_edit_btn.disabled = false
		_highlight_entry_button(0)
		_select_entry(entries[0])
	else:
		_apply_empty_state(safe_tab)


## A collector's card: portrait, name, and who made it.
func _make_entry_card(title: String, sub: String, icon_name: String, portrait: Texture2D) -> Button:
	var stacked: bool = LayoutManager.is_narrow_phone() or LayoutManager.is_portrait
	var b: Button = UITheme.make_secondary_button("", Vector2(142.0 if stacked else 160.0, 150.0))
	b.icon = null
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.tooltip_text = title
	var box: VBoxContainer = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 7.0
	box.offset_right = -7.0
	box.offset_top = 5.0
	box.offset_bottom = -7.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	b.add_child(box)
	var pic: TextureRect = TextureRect.new()
	pic.name = "EntryPortrait"
	pic.texture = portrait
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(pic)
	for line: Array in [[title, 13, UITheme.TEXT_PRIMARY], [sub, 10, Color(0.70, 0.86, 0.92, 0.9)]]:
		var lbl: Label = Label.new()
		lbl.text = line[0]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		lbl.add_theme_font_size_override("font_size", line[1])
		lbl.add_theme_color_override("font_color", line[2])
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(lbl)
	var badge: TextureRect = TextureRect.new()
	badge.texture = AssetLib.icon(icon_name, 18)
	badge.position = Vector2(9.0, 8.0)
	badge.size = Vector2(18.0, 18.0)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(badge)
	return b


func _apply_empty_state(tab: String) -> void:
	_selected_dna = {}
	_selected_mode = "creature" if tab == "pollen" else _normalize_mode(tab)
	if _preview_actor != null and is_instance_valid(_preview_actor):
		_preview_actor.queue_free()
		_preview_actor = null
	if _edit_btn != null and is_instance_valid(_edit_btn):
		_edit_btn.disabled = true
	if _detail_title != null and is_instance_valid(_detail_title):
		_detail_title.text = "Keine Pollen-Einträge" if tab == "pollen" else "Keine Einträge"
	if _creator_lbl != null and is_instance_valid(_creator_lbl):
		_creator_lbl.text = "@Gloopedia"
	if _mode_diet_badge != null and is_instance_valid(_mode_diet_badge) and _mode_diet_lbl != null and is_instance_valid(_mode_diet_lbl):
		_mode_diet_lbl.text = "LEER"
		_mode_diet_badge.add_theme_stylebox_override("panel", _make_compact_badge_style(Color(0.54, 0.72, 0.80, 0.44)))
	if _mode_diet_icon != null and is_instance_valid(_mode_diet_icon):
		_mode_diet_icon.texture = AssetLib.icon("star", 12)
	if _stat_grid != null and is_instance_valid(_stat_grid):
		_stat_grid.visible = false
	if _detail_stats != null and is_instance_valid(_detail_stats):
		_detail_stats.visible = true
		_detail_stats.text = (
			"Teile eine Kreation oder füge einen\nGLOOP1-Code ein."
			if tab == "pollen"
			else "Keine gültigen Daten verfügbar."
		)
	if _grid != null and is_instance_valid(_grid):
		var empty_lbl: Label = Label.new()
		empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", Color(0.70, 0.86, 0.94, 0.88))
		empty_lbl.text = (
			"Noch keine Pollen-Kreationen gespeichert.\nNutze „Teilen / Code kopieren“ oder füge einen GLOOP1-Code ein."
			if tab == "pollen"
			else "Keine Einträge in dieser Kategorie."
		)
		_grid.add_child(empty_lbl)


func _frame_preview_camera(mode_name: String) -> void:
	if _preview_cam == null or not is_instance_valid(_preview_cam):
		return
	match mode_name:
		"cell":
			_preview_cam.look_at_from_position(Vector3(0.0, 2.48, 2.15), Vector3(0.0, 0.02, 0.0))
		"building":
			_preview_cam.look_at_from_position(Vector3(0.0, 2.15, 4.70), Vector3(0.0, 1.30, 0.0))
		"spaceship":
			_preview_cam.look_at_from_position(Vector3(0.0, 1.50, 3.90), Vector3(0.0, 0.65, 0.0))
		"vehicle":
			_preview_cam.look_at_from_position(Vector3(0.0, 1.30, 3.40), Vector3(0.0, 0.55, 0.0))
		_:
			_preview_cam.look_at_from_position(Vector3(0.0, 1.30, 3.10), Vector3(0.0, 0.72, 0.0))
	if _preview_pedestal != null and is_instance_valid(_preview_pedestal):
		match mode_name:
			"cell":
				_preview_pedestal.position = Vector3(0.0, -0.78, 0.0)
				_preview_pedestal.scale = Vector3(1.18, 1.0, 1.18)
			"building":
				_preview_pedestal.position = Vector3(0.0, -0.02, 0.0)
				_preview_pedestal.scale = Vector3(1.22, 1.0, 1.22)
			"spaceship":
				_preview_pedestal.position = Vector3(0.0, -0.10, 0.0)
				_preview_pedestal.scale = Vector3(1.12, 1.0, 1.12)
			"vehicle":
				_preview_pedestal.position = Vector3(0.0, -0.02, 0.0)
				_preview_pedestal.scale = Vector3(1.08, 1.0, 1.08)
			_:
				_preview_pedestal.position = Vector3(0.0, -0.02, 0.0)
				_preview_pedestal.scale = Vector3.ONE
	if _preview_back_halo != null and is_instance_valid(_preview_back_halo):
		match mode_name:
			"cell":
				_preview_back_halo.position = Vector3(0.0, -0.77, 0.0)
				_preview_back_halo.rotation_degrees = Vector3.ZERO
				_preview_back_halo_base_scale = 1.18
			"building":
				_preview_back_halo.position = Vector3(0.0, 1.35, -1.65)
				_preview_back_halo.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				_preview_back_halo_base_scale = 1.32
			"spaceship":
				_preview_back_halo.position = Vector3(0.0, 0.85, -1.45)
				_preview_back_halo.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				_preview_back_halo_base_scale = 1.16
			_:
				_preview_back_halo.position = Vector3(0.0, 0.80, -1.28)
				_preview_back_halo.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				_preview_back_halo_base_scale = 1.02
		_preview_back_halo.scale = Vector3.ONE * _preview_back_halo_base_scale


func _highlight_entry_button(active_idx: int) -> void:
	for i: int in range(_entry_buttons.size()):
		var b: Button = _entry_buttons[i]
		if b != null and is_instance_valid(b):
			var is_sel: bool = (i == active_idx)
			_apply_button_styles(b, _entry_primary_styles if is_sel else _entry_secondary_styles)
			b.modulate = Color.WHITE if is_sel else Color(0.92, 0.97, 1.0, 0.94)


func _select_entry(item: Dictionary) -> void:
	var dna_v: Variant = item.get("dna", {})
	if not (dna_v is Dictionary):
		return
	_selected_dna = (dna_v as Dictionary).duplicate(true)
	_selected_mode = _normalize_mode(str(item.get("mode", _active_tab)))
	if _preview_actor != null and is_instance_valid(_preview_actor):
		_preview_actor.queue_free()
		_preview_actor = null
	if _preview_root != null and is_instance_valid(_preview_root):
		var built: Node3D = PartMeshFactory.build_creature_actor(_selected_dna)
		if built != null and is_instance_valid(built):
			if not built.position.is_finite():
				built.position = Vector3.ZERO
			if not built.rotation.is_finite():
				built.rotation = Vector3.ZERO
			if not built.scale.is_finite():
				built.scale = Vector3.ONE
			_preview_actor = built
			_preview_root.add_child(_preview_actor)
			StoryCutscene._clamp_model_emission(_preview_actor, 0.65)
	_frame_preview_camera(_selected_mode)

	var st: Dictionary = CreatureDNA.compute_stats(_selected_dna)
	var diet_str: String = str(st.get("diet", "omnivore"))
	var diet_col: Color = _diet_accent(_selected_dna)
	var creator_str: String = _sanitize_creator(item.get("creator", "@Du"), "@Du")
	var title_str: String = str(item.get("title", "Eintrag")).strip_edges()
	if title_str.is_empty():
		title_str = "Eintrag"

	if _detail_title != null and is_instance_valid(_detail_title):
		_detail_title.text = title_str
	if _creator_lbl != null and is_instance_valid(_creator_lbl):
		_creator_lbl.text = creator_str
	if _mode_diet_badge != null and is_instance_valid(_mode_diet_badge) and _mode_diet_lbl != null and is_instance_valid(_mode_diet_lbl):
		var eats: bool = _selected_mode == "cell" or _selected_mode == "creature"
		_mode_diet_lbl.text = "%s · %s" % [_mode_label_de(_selected_mode), _diet_label_de(diet_str)] if eats else _mode_label_de(_selected_mode)
		var muted_rim: Color = Color(
			lerpf(diet_col.r, 0.72, 0.45),
			lerpf(diet_col.g, 0.88, 0.45),
			lerpf(diet_col.b, 0.96, 0.45),
			0.48
		)
		_mode_diet_badge.add_theme_stylebox_override("panel", _make_compact_badge_style(muted_rim))
	if _mode_diet_icon != null and is_instance_valid(_mode_diet_icon):
		_mode_diet_icon.texture = AssetLib.icon(_mode_icon_name(_selected_mode), 12)

	var last_label: String = "Beine"
	var last_val: int = _safe_stat_int(st.get("leg_count", 0))
	if _selected_mode != "creature":
		last_label = "Teile"
		var parts_v: Variant = _selected_dna.get("parts", [])
		last_val = (parts_v as Array).size() if parts_v is Array else 0

	var hp_v: int = _safe_stat_int(st.get("health", 0))
	var spd_v: int = _safe_stat_int(st.get("speed", 0))
	var dna_cost_v: int = _safe_stat_int(st.get("dna_cost", 0))
	var cmb_v: int = _safe_stat_int(st.get("combat_power", 0))
	var soc_v: int = _safe_stat_int(st.get("social_power", 0))
	if _stat_grid != null and is_instance_valid(_stat_grid):
		_stat_grid.visible = true
	var stat_texts: Dictionary = {
		"hp": "HP %d" % hp_v,
		"speed": "Tempo %d" % spd_v,
		"dna": "DNA %d" % dna_cost_v,
		"combat": "Kampf %d" % cmb_v,
		"social": "Sozial %d" % soc_v,
		"last": "%s %d" % [last_label, last_val],
	}
	for st_k: String in stat_texts.keys():
		var st_lbl: Label = _stat_val_labels.get(st_k, null) as Label
		if st_lbl != null and is_instance_valid(st_lbl):
			st_lbl.text = str(stat_texts[st_k])
	if _detail_stats != null and is_instance_valid(_detail_stats):
		_detail_stats.visible = false
		_detail_stats.text = (
			"HP: %d  ·  Tempo: %d  ·  DNA: %d\n" +
			"Kampf: %d  ·  Sozial: %d  ·  %s: %d"
		) % [
			hp_v,
			spd_v,
			dna_cost_v,
			cmb_v,
			soc_v,
			last_label,
			last_val,
		]
