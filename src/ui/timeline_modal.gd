class_name TimelineModal
extends ColorRect

var _center: CenterContainer
var _card: PanelContainer
var _card_style: StyleBoxFlat
var _hdr: HBoxContainer
var _title_lbl: Label
var _cards_row: HFlowContainer
var _arch_card: PanelContainer
var _arch_icon: TextureRect
var _arch_title_lbl: Label
var _archetype_lbl: Label
var _ms_card: PanelContainer
var _milestones_hdr: Label
var _milestones_row: HFlowContainer
var _ur_card: PanelContainer
var _mutations_hdr: Label
var _mutations_row: HFlowContainer
var _ev_card: PanelContainer
var _events_hdr: Label
var _events_lbl: Label
var _events_list: VBoxContainer
var _open_tween: Tween

const MILESTONE_DEFS: Array = [
	["cell_complete", "Zelle", "dna", Color(0.92, 0.80, 0.50, 1.0)],
	["creature_complete", "Kreatur", "leaf", Color(0.92, 0.80, 0.50, 1.0)],
	["tribal_complete", "Stamm", "tribe", Color(0.92, 0.80, 0.50, 1.0)],
	["civ_complete", "Zivilisation", "city", Color(0.92, 0.80, 0.50, 1.0)],
	["space_core", "Galaxiekern", "galaxy", Color(0.96, 0.85, 0.52, 1.0)],
]

const UR_MUTATION_DEFS: Array = [
	["ur_biolum", "Biolum.", "star", Color(0.36, 0.95, 0.88, 1.0)],
	["ur_carapace", "Panzer", "shield", Color(0.36, 0.95, 0.88, 1.0)],
	["ur_flagella", "Geißel", "boost", Color(0.36, 0.95, 0.88, 1.0)],
	["ur_keen_eye", "Adlerauge", "radar", Color(0.36, 0.95, 0.88, 1.0)],
	["ur_crystal_coat", "Kristall", "paint", Color(0.36, 0.95, 0.88, 1.0)],
	["ur_apex_roar", "Brüller", "strike", Color(0.36, 0.95, 0.88, 1.0)],
	["ur_tribal_totem", "Totem", "campfire", Color(0.36, 0.95, 0.88, 1.0)],
]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.02, 0.04, 0.09, 0.84)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	if LayoutManager != null and not LayoutManager.layout_changed.is_connected(_on_layout_changed):
		LayoutManager.layout_changed.connect(_on_layout_changed)
	_relayout()
	refresh()
	if visible:
		_play_open_anim()


func _exit_tree() -> void:
	if LayoutManager != null and LayoutManager.layout_changed.is_connected(_on_layout_changed):
		LayoutManager.layout_changed.disconnect(_on_layout_changed)
	_kill_open_tween()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree():
		if visible:
			_relayout()
			_play_open_anim()
		elif _open_tween != null:
			_kill_open_tween()
			modulate = Color.WHITE
			if _card != null and is_instance_valid(_card):
				_card.scale = Vector2.ONE


func _kill_open_tween() -> void:
	if _open_tween != null and is_instance_valid(_open_tween):
		_open_tween.kill()
	_open_tween = null


static func _safe_color(val: Variant, fallback: Color) -> Color:
	if not (val is Color):
		return fallback
	var c: Color = val as Color
	if not is_finite(c.r) or not is_finite(c.g) or not is_finite(c.b) or not is_finite(c.a):
		return fallback
	return Color(clampf(c.r, 0.0, 1.0), clampf(c.g, 0.0, 1.0), clampf(c.b, 0.0, 1.0), clampf(c.a, 0.0, 1.0))


static func _safe_float(val: float, fallback: float, min_val: float, max_val: float) -> float:
	if not is_finite(val):
		return fallback
	return clampf(val, min_val, max_val)


func open_modal() -> void:
	refresh()
	visible = true


func _play_open_anim() -> void:
	if _card == null or not is_instance_valid(_card) or not is_inside_tree():
		return
	_kill_open_tween()
	modulate = Color(1.0, 1.0, 1.0, 0.0)
	var card_sz: Vector2 = _card.size
	if card_sz.is_finite():
		_card.pivot_offset = Vector2(maxf(0.0, card_sz.x), maxf(0.0, card_sz.y)) * 0.5
	else:
		_card.pivot_offset = Vector2.ZERO
	_card.scale = Vector2(0.94, 0.94)
	var tw: Tween = create_tween()
	if tw == null:
		modulate = Color.WHITE
		_card.scale = Vector2.ONE
		return
	_open_tween = tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(self, "modulate:a", 1.0, 0.18)
	_open_tween.tween_property(_card, "scale", Vector2.ONE, 0.18)


func _clear_children(container: Node) -> void:
	if container == null or not is_instance_valid(container):
		return
	var kids: Array[Node] = []
	for ch: Node in container.get_children():
		if ch != null and is_instance_valid(ch):
			kids.append(ch)
	for ch: Node in kids:
		if is_instance_valid(ch):
			container.remove_child(ch)
			ch.queue_free()


func _make_section_card_style(bg: Color, rim: Color, radius: int = 16, pad_h: int = 12, pad_v: int = 10, shadow_sz: int = 6) -> StyleBoxFlat:
	var safe_bg: Color = _safe_color(bg, Color(0.048, 0.154, 0.185, 0.80))
	var safe_rim: Color = _safe_color(rim, Color(0.36, 0.95, 0.88, 0.32))
	var safe_radius: int = maxi(0, radius)
	var safe_pad_h: int = maxi(0, pad_h)
	var safe_pad_v: int = maxi(0, pad_v)
	var safe_shadow: int = maxi(0, shadow_sz)
	var sb: StyleBoxFlat = UITheme.make_panel_style(safe_bg, safe_rim, safe_radius, 1)
	sb.border_blend = true
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	sb.content_margin_left = safe_pad_h
	sb.content_margin_right = safe_pad_h
	sb.content_margin_top = safe_pad_v
	sb.content_margin_bottom = safe_pad_v
	sb.shadow_color = Color(0.01, 0.05, 0.14, 0.30) if safe_shadow > 0 else Color(0.01, 0.05, 0.14, 0.0)
	sb.shadow_size = safe_shadow
	sb.shadow_offset = Vector2(0.0, 2.0)
	return sb


func _attach_glass_sheen(panel: PanelContainer, corner_r: float, sheen_alpha: float = 0.055, rim_alpha: float = 0.28) -> void:
	if panel == null or not is_instance_valid(panel):
		return
	var safe_r: float = _safe_float(corner_r, 16.0, 0.0, 128.0)
	var safe_sheen: float = _safe_float(sheen_alpha, 0.055, 0.0, 1.0)
	var safe_rim: float = _safe_float(rim_alpha, 0.28, 0.0, 1.0)
	var sheen_sb: StyleBoxFlat = StyleBoxFlat.new()
	sheen_sb.bg_color = Color(0.68, 0.95, 1.0, safe_sheen)
	var top_r: int = maxi(4, int(safe_r) - 2)
	sheen_sb.corner_radius_top_left = top_r
	sheen_sb.corner_radius_top_right = top_r
	sheen_sb.anti_aliasing = true
	sheen_sb.anti_aliasing_size = 1.2
	sheen_sb.corner_detail = 12
	panel.draw.connect(func() -> void:
		if not is_instance_valid(panel) or not is_instance_valid(sheen_sb):
			return
		var sz: Vector2 = panel.size
		if not sz.is_finite() or sz.x <= safe_r * 2.0 + 6.0 or sz.y < 18.0:
			return
		var band_h: float = clampf(sz.y * 0.40, 10.0, 120.0)
		var bot_r: int = maxi(4, mini(top_r, int(band_h * 0.45)))
		sheen_sb.corner_radius_bottom_left = bot_r
		sheen_sb.corner_radius_bottom_right = bot_r
		panel.draw_style_box(sheen_sb, Rect2(Vector2(2.0, 2.0), Vector2(sz.x - 4.0, band_h)))

		var x0: float = safe_r + 2.0
		var x1: float = sz.x - safe_r - 2.0
		var span: float = x1 - x0
		if is_finite(span) and span > 16.0:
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
				Color(0.68, 0.98, 1.0, safe_rim * 0.72),
				Color(0.92, 1.0, 1.0, safe_rim),
				Color(0.68, 0.98, 1.0, safe_rim * 0.72),
				Color(0.56, 0.96, 1.0, 0.0),
			])
			panel.draw_polyline_colors(pts, cols, 1.5, true)
	)


func _build_ui() -> void:
	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_center)

	_card = PanelContainer.new()
	_card_style = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.92), Color(0.34, 0.88, 0.94, 0.42), 22, 1)
	_card_style.border_blend = true
	_card_style.corner_detail = 12
	_card_style.anti_aliasing = true
	_card_style.anti_aliasing_size = 1.2
	_card_style.shadow_color = Color(0.008, 0.066, 0.079, 0.56)
	_card_style.shadow_size = 16
	_card_style.shadow_offset = Vector2(0.0, 6.0)
	_card.add_theme_stylebox_override("panel", _card_style)
	_attach_glass_sheen(_card, 22.0, 0.055, 0.28)
	_center.add_child(_card)

	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	_card.add_child(v)

	_hdr = HBoxContainer.new()
	_hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	_hdr.add_theme_constant_override("separation", 8)
	v.add_child(_hdr)

	var hdr_ic_tex: Texture2D = AssetLib.icon("timeline", 24)
	if hdr_ic_tex != null:
		var hdr_ic: TextureRect = TextureRect.new()
		hdr_ic.name = "TimelineHeaderIcon"
		hdr_ic.texture = hdr_ic_tex
		hdr_ic.custom_minimum_size = Vector2(24.0, 24.0)
		hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hdr.add_child(hdr_ic)

	_title_lbl = Label.new()
	_title_lbl.text = "EVOLUTIONS-ZEITLEISTE & KONSEQUENZEN"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	_title_lbl.add_theme_font_size_override("font_size", 19)
	_title_lbl.add_theme_color_override("font_color", Color(0.88, 0.99, 1.0))
	_title_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_title_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_hdr.add_child(_title_lbl)

	var close_b: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	close_b.tooltip_text = "Schließen"
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_b.pressed.connect(func() -> void:
		if is_instance_valid(self):
			visible = false
	)
	_hdr.add_child(close_b)

	# Luminous Aqua-Mint Ocean-Glass hairline divider
	var div: ColorRect = ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 2.0)
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	div.color = Color(0.36, 0.95, 0.88, 0.30)
	v.add_child(div)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)

	var scroll_pad: MarginContainer = MarginContainer.new()
	scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_pad.add_theme_constant_override("margin_right", 10)
	scroll_pad.add_theme_constant_override("margin_bottom", 2)
	scroll.add_child(scroll_pad)

	var scroll_v: VBoxContainer = VBoxContainer.new()
	scroll_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_v.add_theme_constant_override("separation", 10)
	scroll_pad.add_child(scroll_v)

	_cards_row = HFlowContainer.new()
	_cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_row.add_theme_constant_override("h_separation", 8)
	_cards_row.add_theme_constant_override("v_separation", 8)
	scroll_v.add_child(_cards_row)

	# Archetype Ocean-Glass hero banner
	_arch_card = PanelContainer.new()
	_arch_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arch_card.add_theme_stylebox_override("panel", _make_section_card_style(Color(0.048, 0.154, 0.185, 0.82), Color(0.36, 0.95, 0.88, 0.36), 16, 12, 10, 8))
	scroll_v.add_child(_arch_card)

	var arch_hb: HBoxContainer = HBoxContainer.new()
	arch_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	arch_hb.add_theme_constant_override("separation", 10)
	_arch_card.add_child(arch_hb)

	_arch_icon = TextureRect.new()
	_arch_icon.name = "ArchetypeIcon"
	_arch_icon.texture = AssetLib.icon("star", 24)
	_arch_icon.custom_minimum_size = Vector2(24.0, 24.0)
	_arch_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_arch_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_arch_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_arch_icon.modulate = Color.WHITE
	arch_hb.add_child(_arch_icon)

	var arch_v: VBoxContainer = VBoxContainer.new()
	arch_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arch_v.add_theme_constant_override("separation", 2)
	arch_hb.add_child(arch_v)

	_arch_title_lbl = Label.new()
	_arch_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_arch_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arch_title_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	_arch_title_lbl.add_theme_font_size_override("font_size", 15)
	_arch_title_lbl.add_theme_color_override("font_color", Color(0.88, 0.99, 1.0))
	arch_v.add_child(_arch_title_lbl)

	_archetype_lbl = Label.new()
	_archetype_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_archetype_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_archetype_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_archetype_lbl.add_theme_font_size_override("font_size", 13)
	_archetype_lbl.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	arch_v.add_child(_archetype_lbl)

	# Meilensteine jewel badges
	_ms_card = PanelContainer.new()
	_ms_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ms_card.add_theme_stylebox_override("panel", _make_section_card_style(Color(0.048, 0.154, 0.185, 0.78), Color(0.92, 0.80, 0.50, 0.34), 16, 12, 10, 6))
	scroll_v.add_child(_ms_card)

	var ms_v: VBoxContainer = VBoxContainer.new()
	ms_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ms_v.add_theme_constant_override("separation", 7)
	_ms_card.add_child(ms_v)

	var ms_hdr_row: HBoxContainer = HBoxContainer.new()
	ms_hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ms_hdr_row.add_theme_constant_override("separation", 6)
	ms_hdr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ms_v.add_child(ms_hdr_row)
	var ms_ic_tex: Texture2D = AssetLib.icon("star", 16)
	if ms_ic_tex != null:
		var ms_ic: TextureRect = TextureRect.new()
		ms_ic.name = "TimelineMilestonesIcon"
		ms_ic.texture = ms_ic_tex
		ms_ic.custom_minimum_size = Vector2(16.0, 16.0)
		ms_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ms_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ms_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ms_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ms_hdr_row.add_child(ms_ic)
	_milestones_hdr = Label.new()
	_milestones_hdr.text = "MEILENSTEINE"
	_milestones_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_milestones_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_milestones_hdr.add_theme_font_override("font", UITheme.get_display_font(600))
	_milestones_hdr.add_theme_font_size_override("font_size", 13)
	_milestones_hdr.add_theme_color_override("font_color", Color(0.95, 0.84, 0.54))
	ms_hdr_row.add_child(_milestones_hdr)

	_milestones_row = HFlowContainer.new()
	_milestones_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_milestones_row.add_theme_constant_override("h_separation", 6)
	_milestones_row.add_theme_constant_override("v_separation", 6)
	ms_v.add_child(_milestones_row)

	# Ur-Mutationen jewel badges
	_ur_card = PanelContainer.new()
	_ur_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ur_card.add_theme_stylebox_override("panel", _make_section_card_style(Color(0.048, 0.154, 0.185, 0.78), Color(0.36, 0.95, 0.88, 0.34), 16, 12, 10, 6))
	scroll_v.add_child(_ur_card)

	var ur_v: VBoxContainer = VBoxContainer.new()
	ur_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ur_v.add_theme_constant_override("separation", 7)
	_ur_card.add_child(ur_v)

	var ur_hdr_row: HBoxContainer = HBoxContainer.new()
	ur_hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ur_hdr_row.add_theme_constant_override("separation", 6)
	ur_hdr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ur_v.add_child(ur_hdr_row)
	var ur_ic_tex: Texture2D = AssetLib.icon("dna", 16)
	if ur_ic_tex != null:
		var ur_ic: TextureRect = TextureRect.new()
		ur_ic.name = "TimelineMutationsIcon"
		ur_ic.texture = ur_ic_tex
		ur_ic.custom_minimum_size = Vector2(16.0, 16.0)
		ur_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ur_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ur_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ur_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ur_hdr_row.add_child(ur_ic)
	_mutations_hdr = Label.new()
	_mutations_hdr.text = "UR-MUTATIONEN"
	_mutations_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mutations_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mutations_hdr.add_theme_font_override("font", UITheme.get_display_font(600))
	_mutations_hdr.add_theme_font_size_override("font_size", 13)
	_mutations_hdr.add_theme_color_override("font_color", Color(0.36, 0.95, 0.88))
	ur_hdr_row.add_child(_mutations_hdr)

	_mutations_row = HFlowContainer.new()
	_mutations_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mutations_row.add_theme_constant_override("h_separation", 6)
	_mutations_row.add_theme_constant_override("v_separation", 6)
	ur_v.add_child(_mutations_row)

	# Chronicle with Ocean-Glass event cards
	_ev_card = PanelContainer.new()
	_ev_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ev_card.add_theme_stylebox_override("panel", _make_section_card_style(Color(0.048, 0.154, 0.185, 0.74), Color(0.46, 0.82, 0.96, 0.28), 16, 12, 10, 6))
	scroll_v.add_child(_ev_card)

	var ev_v: VBoxContainer = VBoxContainer.new()
	ev_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev_v.add_theme_constant_override("separation", 6)
	_ev_card.add_child(ev_v)

	var ev_hdr_row: HBoxContainer = HBoxContainer.new()
	ev_hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev_hdr_row.add_theme_constant_override("separation", 6)
	ev_hdr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ev_v.add_child(ev_hdr_row)
	var ev_ic_tex: Texture2D = AssetLib.icon("timeline", 16)
	if ev_ic_tex != null:
		var ev_ic: TextureRect = TextureRect.new()
		ev_ic.name = "TimelineChronicleIcon"
		ev_ic.texture = ev_ic_tex
		ev_ic.custom_minimum_size = Vector2(16.0, 16.0)
		ev_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ev_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ev_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ev_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ev_hdr_row.add_child(ev_ic)
	_events_hdr = Label.new()
	_events_hdr.text = "SPEZIES-CHRONIK"
	_events_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_events_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_events_hdr.add_theme_font_override("font", UITheme.get_display_font(600))
	_events_hdr.add_theme_font_size_override("font_size", 13)
	_events_hdr.add_theme_color_override("font_color", Color(0.76, 0.94, 1.0))
	ev_hdr_row.add_child(_events_hdr)

	var sp_row: HBoxContainer = HBoxContainer.new()
	sp_row.name = "TimelineSpeciesRow"
	sp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sp_row.add_theme_constant_override("separation", 6)
	sp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ev_v.add_child(sp_row)
	var sp_ic_tex: Texture2D = AssetLib.icon("planet", 14)
	if sp_ic_tex != null:
		var sp_ic: TextureRect = TextureRect.new()
		sp_ic.name = "TimelineSpeciesIcon"
		sp_ic.texture = sp_ic_tex
		sp_ic.custom_minimum_size = Vector2(14.0, 14.0)
		sp_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sp_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sp_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sp_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sp_row.add_child(sp_ic)

	_events_lbl = Label.new()
	_events_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_events_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_events_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_events_lbl.add_theme_font_size_override("font_size", 12)
	_events_lbl.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	sp_row.add_child(_events_lbl)

	_events_list = VBoxContainer.new()
	_events_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_events_list.add_theme_constant_override("separation", 6)
	ev_v.add_child(_events_list)


func _on_layout_changed(_info: Dictionary) -> void:
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_relayout()
	refresh()


func _relayout() -> void:
	if _card == null or not is_instance_valid(_card):
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _center != null and is_instance_valid(_center):
		_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var is_port: bool = LayoutManager.is_portrait if LayoutManager != null else false
	UITheme.clamp_modal_card(_card, Vector2(720.0, 736.0 if is_port else 576.0), 14.0)
	var narrow: bool = LayoutManager.is_narrow_phone() if LayoutManager != null else false
	var vp_y: float = LayoutManager.viewport_size.y if (LayoutManager != null and is_finite(LayoutManager.viewport_size.y)) else 720.0
	var short_land: bool = (not narrow) and (vp_y < 520.0)
	if _card_style != null and is_instance_valid(_card_style):
		_card_style.content_margin_left = 12 if narrow else (16 if short_land else 18)
		_card_style.content_margin_right = 12 if narrow else (16 if short_land else 18)
		_card_style.content_margin_top = 12 if narrow else (10 if short_land else 14)
		_card_style.content_margin_bottom = 12 if narrow else (10 if short_land else 14)
	if _title_lbl != null and is_instance_valid(_title_lbl):
		_title_lbl.add_theme_font_size_override("font_size", 15 if narrow else (17 if short_land else 19))
	if _arch_title_lbl != null and is_instance_valid(_arch_title_lbl):
		_arch_title_lbl.add_theme_font_size_override("font_size", 14 if narrow else 15)
	if _archetype_lbl != null and is_instance_valid(_archetype_lbl):
		_archetype_lbl.add_theme_font_size_override("font_size", 12 if narrow else 13)
	if _milestones_hdr != null and is_instance_valid(_milestones_hdr):
		_milestones_hdr.add_theme_font_size_override("font_size", 12 if narrow else 13)
	if _mutations_hdr != null and is_instance_valid(_mutations_hdr):
		_mutations_hdr.add_theme_font_size_override("font_size", 12 if narrow else 13)
	if _events_hdr != null and is_instance_valid(_events_hdr):
		_events_hdr.add_theme_font_size_override("font_size", 12 if narrow else 13)
	if _events_lbl != null and is_instance_valid(_events_lbl):
		_events_lbl.add_theme_font_size_override("font_size", 11 if narrow else 12)
	if _arch_icon != null and is_instance_valid(_arch_icon):
		var ic_sz: float = 22.0 if narrow else 26.0
		_arch_icon.custom_minimum_size = Vector2(ic_sz, ic_sz)
	if _center != null and is_instance_valid(_center):
		_center.queue_sort()


func refresh() -> void:
	if _cards_row == null or not is_instance_valid(_cards_row):
		return
	_clear_children(_cards_row)

	var narrow: bool = LayoutManager.is_narrow_phone() if LayoutManager != null else false
	var card_w: float = 124.0 if narrow else 154.0
	var card_h: float = 64.0 if narrow else 72.0
	var raw_hist: Variant = GameState.consequence_history
	var history: Dictionary = raw_hist as Dictionary if raw_hist is Dictionary else {}

	var current_stage_key: String = ""
	match GameState.current_stage:
		GameState.Stage.CELL:
			current_stage_key = "cell"
		GameState.Stage.CREATURE:
			current_stage_key = "creature"
		GameState.Stage.TRIBAL:
			current_stage_key = "tribal"
		GameState.Stage.CIV:
			current_stage_key = "civ"
	var stages: Array[Array] = [
		["cell", "1. Zelle", "dna"],
		["creature", "2. Kreatur", "leaf"],
		["tribal", "3. Stamm", "tribe"],
		["civ", "4. Zivilisation", "city"],
	]
	for s: Array in stages:
		var key: String = str(s[0])
		var st_title: String = str(s[1])
		var st_icon_name: String = str(s[2])
		var is_current: bool = (current_stage_key == key)
		var raw_t: Variant = history.get(key, null)
		var has_t: bool = false
		var t_col: int = -1
		if raw_t is int:
			has_t = true
			t_col = int(raw_t)
		elif raw_t is float and is_finite(float(raw_t)):
			var fv: float = float(raw_t)
			if fv >= -1.0e9 and fv <= 1.0e9 and is_equal_approx(fv, roundf(fv)):
				has_t = true
				t_col = int(roundf(fv))
		var valid_trait: bool = has_t and (
			t_col == GameState.TraitColor.RED
			or t_col == GameState.TraitColor.GREEN
			or t_col == GameState.TraitColor.BLUE
		)
		var accent: Color = Color(0.54, 0.72, 0.84, 0.30)
		var trait_txt: String = "Noch offen"
		if valid_trait:
			trait_txt = GameState.get_trait_label(t_col)
			if t_col == GameState.TraitColor.RED:
				accent = Color(UITheme.ACCENT_RED.r, UITheme.ACCENT_RED.g, UITheme.ACCENT_RED.b, 0.74)
			elif t_col == GameState.TraitColor.GREEN:
				accent = Color(UITheme.ACCENT_GREEN.r, UITheme.ACCENT_GREEN.g, UITheme.ACCENT_GREEN.b, 0.74)
			elif t_col == GameState.TraitColor.BLUE:
				accent = Color(UITheme.ACCENT_CYAN.r, UITheme.ACCENT_CYAN.g, UITheme.ACCENT_CYAN.b, 0.74)
		elif has_t:
			trait_txt = GameState.get_trait_label(t_col)
		elif is_current:
			accent = Color(0.36, 0.95, 0.88, 0.78)
			trait_txt = "Aktiv — läuft"
		var highlight_card: bool = valid_trait or is_current

		var bg_col: Color = Color(
			lerpf(0.05, accent.r, 0.14 if highlight_card else 0.03),
			lerpf(0.12, accent.g, 0.14 if highlight_card else 0.03),
			lerpf(0.22, accent.b, 0.14 if highlight_card else 0.03),
			0.88 if highlight_card else 0.68
		)
		var p: PanelContainer = PanelContainer.new()
		p.name = "StageCard_" + key
		var p_sb: StyleBoxFlat = _make_section_card_style(bg_col, accent, 14, 10, 8, 6 if highlight_card else 3)
		if highlight_card:
			p_sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.22)
		p.add_theme_stylebox_override("panel", p_sb)
		p.custom_minimum_size = Vector2(card_w, card_h)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var pv: VBoxContainer = VBoxContainer.new()
		pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pv.add_theme_constant_override("separation", 4)
		p.add_child(pv)

		var ph: HBoxContainer = HBoxContainer.new()
		ph.alignment = BoxContainer.ALIGNMENT_BEGIN
		ph.add_theme_constant_override("separation", 5)
		pv.add_child(ph)

		var st_ic: TextureRect = TextureRect.new()
		var ic_px: int = 16 if narrow else 18
		st_ic.texture = AssetLib.icon(st_icon_name, ic_px)
		st_ic.custom_minimum_size = Vector2(float(ic_px), float(ic_px))
		st_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		st_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		st_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		st_ic.modulate = Color(accent.r, accent.g, accent.b, 1.0) if highlight_card else Color(0.68, 0.80, 0.90, 0.56)
		ph.add_child(st_ic)

		var st_lbl: Label = Label.new()
		st_lbl.text = st_title
		st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		st_lbl.add_theme_font_override("font", UITheme.get_display_font(600))
		st_lbl.add_theme_font_size_override("font_size", 12 if narrow else 13)
		st_lbl.add_theme_color_override("font_color", Color(0.92, 0.98, 1.0) if highlight_card else Color(0.72, 0.84, 0.92, 0.78))
		ph.add_child(st_lbl)

		if is_current:
			var act_pill: PanelContainer = PanelContainer.new()
			act_pill.name = "ActiveStagePill"
			act_pill.size_flags_horizontal = Control.SIZE_SHRINK_END
			act_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var ap_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.08, 0.30, 0.34, 0.92), Color(0.42, 0.98, 0.92, 0.76), 8, 1)
			ap_sb.border_blend = true
			ap_sb.corner_detail = 10
			ap_sb.anti_aliasing = true
			ap_sb.content_margin_left = 5
			ap_sb.content_margin_right = 5
			ap_sb.content_margin_top = 1
			ap_sb.content_margin_bottom = 1
			act_pill.add_theme_stylebox_override("panel", ap_sb)
			var ap_lbl: Label = Label.new()
			ap_lbl.name = "ActiveStagePillLabel"
			ap_lbl.text = "AKTIV"
			ap_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			ap_lbl.add_theme_font_override("font", UITheme.get_ui_font(800))
			ap_lbl.add_theme_font_size_override("font_size", 9)
			ap_lbl.add_theme_color_override("font_color", Color(0.76, 1.0, 0.96))
			act_pill.add_child(ap_lbl)
			ph.add_child(act_pill)

		var lbl: Label = Label.new()
		lbl.name = "Label"
		lbl.text = trait_txt
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_override("font", UITheme.get_ui_font(700 if highlight_card else 600))
		lbl.add_theme_font_size_override("font_size", 11 if narrow else 12)
		lbl.add_theme_color_override("font_color", Color(lerpf(accent.r, 1.0, 0.45), lerpf(accent.g, 1.0, 0.45), lerpf(accent.b, 1.0, 0.45), 1.0) if highlight_card else Color(0.68, 0.82, 0.90, 0.72))
		pv.add_child(lbl)

		_cards_row.add_child(p)

	var arch: int = GameState.get_current_archetype()
	var info: Dictionary = GameState.get_archetype_info(arch)
	var raw_arch_col: Color = _safe_color(info.get("color", null), UITheme.ACCENT_CYAN)
	var arch_accent: Color = Color(
		lerpf(UITheme.ACCENT_GREEN.r, raw_arch_col.r, 0.45),
		lerpf(UITheme.ACCENT_GREEN.g, raw_arch_col.g, 0.45),
		lerpf(UITheme.ACCENT_GREEN.b, raw_arch_col.b, 0.45),
		0.56
	)
	var arch_name: String = str(info.get("name", "")).strip_edges()
	if arch_name.is_empty():
		arch_name = "Treibgut"
	var sp_name: String = str(info.get("superpower_name", "")).strip_edges()
	if sp_name.is_empty():
		sp_name = "Quellschub"
	var arch_desc: String = str(info.get("description", "")).strip_edges()
	if _arch_card != null and is_instance_valid(_arch_card):
		_arch_card.add_theme_stylebox_override("panel", _make_section_card_style(Color(0.048, 0.154, 0.185, 0.84), arch_accent, 16, 12, 10, 8))
	if _arch_icon != null and is_instance_valid(_arch_icon):
		var arch_ic_name: String = str(info.get("icon", "star")).strip_edges()
		if arch_ic_name.is_empty():
			arch_ic_name = "star"
		var arch_tex: Texture2D = AssetLib.icon(arch_ic_name, 26)
		if arch_tex != null:
			_arch_icon.texture = arch_tex
		_arch_icon.modulate = Color.WHITE
	if _arch_title_lbl != null and is_instance_valid(_arch_title_lbl):
		_arch_title_lbl.text = "Deine Strömung: %s" % arch_name
	if _archetype_lbl != null and is_instance_valid(_archetype_lbl):
		_archetype_lbl.text = ("Kraft: %s\n%s" % [sp_name, arch_desc]) if not arch_desc.is_empty() else ("Kraft: %s" % sp_name)

	_populate_jewel_badges(_milestones_row, _milestones_hdr, "MEILENSTEINE", MILESTONE_DEFS, GameState.unlocked_milestones, narrow)
	_populate_jewel_badges(_mutations_row, _mutations_hdr, "UR-MUTATIONEN", UR_MUTATION_DEFS, GameState.ur_mutations, narrow)

	_populate_event_cards(narrow)


func _populate_event_cards(narrow: bool) -> void:
	if _events_lbl != null and is_instance_valid(_events_lbl):
		var sp_name: String = GameState.species_name.strip_edges()
		if sp_name.is_empty():
			sp_name = "Gloopito"
		var pl_name: String = GameState.planet_name.strip_edges()
		if pl_name.is_empty():
			pl_name = "Gloopia"
		_events_lbl.text = "Spezies '%s' auf '%s'" % [sp_name, pl_name]
	if _events_list == null or not is_instance_valid(_events_list):
		return
	_clear_children(_events_list)

	var evs: Array = GameState.timeline_events
	var entries: Array[String] = []
	for e: Variant in evs:
		if e == null:
			continue
		var ev_txt: String = str(e).strip_edges()
		if not ev_txt.is_empty():
			entries.append(ev_txt)
	if entries.is_empty():
		entries.append("Ein Tropfen des Ersten Leuchtens fällt in den Urozean. Das Leben beginnt!")

	if _events_hdr != null and is_instance_valid(_events_hdr):
		_events_hdr.text = "SPEZIES-CHRONIK (%d)" % entries.size()

	var total: int = entries.size()
	for i: int in range(total):
		var is_latest: bool = (i == total - 1)
		var dot_col: Color = Color(0.36, 0.95, 0.88, 1.0) if is_latest else Color(0.42, 0.80, 0.96, 0.65)
		var ev_bg: Color = Color(0.048, 0.176, 0.211, 0.84) if is_latest else Color(0.040, 0.132, 0.158, 0.68)
		var ev_rim: Color = Color(0.36, 0.95, 0.88, 0.46) if is_latest else Color(0.46, 0.80, 0.96, 0.20)

		var row_card: PanelContainer = PanelContainer.new()
		row_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var r_sb: StyleBoxFlat = _make_section_card_style(ev_bg, ev_rim, 12, 10, 7, 4 if is_latest else 2)
		if is_latest:
			r_sb.shadow_color = Color(0.14, 0.78, 0.80, 0.20)
		row_card.add_theme_stylebox_override("panel", r_sb)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 8)
		row_card.add_child(hb)

		var dot: Panel = Panel.new()
		dot.custom_minimum_size = Vector2(8.0, 8.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dot_sb: StyleBoxFlat = StyleBoxFlat.new()
		dot_sb.bg_color = dot_col
		dot_sb.border_blend = true
		dot_sb.set_corner_radius_all(4)
		dot_sb.corner_detail = 12
		dot_sb.anti_aliasing = true
		if is_latest:
			dot_sb.shadow_color = Color(0.36, 0.95, 0.88, 0.48)
			dot_sb.shadow_size = 4
		dot.add_theme_stylebox_override("panel", dot_sb)
		hb.add_child(dot)

		var txt: Label = Label.new()
		txt.text = entries[i]
		txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt.add_theme_font_override("font", UITheme.get_ui_font(700 if is_latest else 600))
		txt.add_theme_font_size_override("font_size", 12 if narrow else 13)
		txt.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY if is_latest else Color(0.82, 0.92, 0.98, 0.90))
		hb.add_child(txt)

		_events_list.add_child(row_card)


func _populate_jewel_badges(row: HFlowContainer, hdr_lbl: Label, title_prefix: String, defs: Array, unlocked_list: Array, narrow: bool) -> void:
	if row == null or not is_instance_valid(row):
		return
	_clear_children(row)

	var valid_total: int = 0
	var unlocked_count: int = 0
	for def_v: Variant in defs:
		if not (def_v is Array):
			continue
		var def: Array = def_v as Array
		if def.size() < 4:
			continue
		var badge_id: String = str(def[0]).strip_edges()
		if badge_id.is_empty():
			continue
		valid_total += 1
		var badge_lbl: String = str(def[1])
		var icon_name: String = str(def[2])
		var accent: Color = _safe_color(def[3], UITheme.ACCENT_CYAN)
		var is_unlocked: bool = unlocked_list.has(badge_id)
		if is_unlocked:
			unlocked_count += 1

		var badge: PanelContainer = PanelContainer.new()
		badge.name = "Badge_" + badge_id
		var bg_col: Color = Color(
			lerpf(0.06, accent.r, 0.24 if is_unlocked else 0.04),
			lerpf(0.13, accent.g, 0.24 if is_unlocked else 0.04),
			lerpf(0.22, accent.b, 0.24 if is_unlocked else 0.04),
			0.92 if is_unlocked else 0.60
		)
		var border_col: Color = Color(accent.r, accent.g, accent.b, 0.78) if is_unlocked else Color(0.52, 0.68, 0.80, 0.28)
		var sb: StyleBoxFlat = UITheme.make_panel_style(bg_col, border_col, 14, 1)
		sb.border_blend = true
		sb.corner_detail = 12
		sb.anti_aliasing = true
		sb.anti_aliasing_size = 1.2
		sb.content_margin_left = 8
		sb.content_margin_right = 10
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.26 if is_unlocked else 0.0)
		sb.shadow_size = 5 if is_unlocked else 0
		sb.shadow_offset = Vector2(0.0, 2.0)
		badge.add_theme_stylebox_override("panel", sb)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 5)
		badge.add_child(hb)

		var ic: TextureRect = TextureRect.new()
		var ic_px: int = 18 if narrow else 20
		ic.texture = AssetLib.icon(icon_name, ic_px)
		ic.custom_minimum_size = Vector2(float(ic_px), float(ic_px))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.modulate = Color(accent.r, accent.g, accent.b, 1.0) if is_unlocked else Color(0.68, 0.80, 0.88, 0.48)
		hb.add_child(ic)

		var lbl: Label = Label.new()
		lbl.text = badge_lbl
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lbl.add_theme_font_override("font", UITheme.get_ui_font(700 if is_unlocked else 600))
		lbl.add_theme_font_size_override("font_size", 11 if narrow else 12)
		lbl.add_theme_color_override("font_color", Color(0.94, 0.99, 1.0) if is_unlocked else Color(0.72, 0.84, 0.92, 0.78))
		hb.add_child(lbl)

		row.add_child(badge)

	if hdr_lbl != null and is_instance_valid(hdr_lbl):
		hdr_lbl.text = "%s (%d/%d)" % [title_prefix, clampi(unlocked_count, 0, valid_total), valid_total]
