extends RefCounted

const EMOTE_IDS: Array[String] = ["sing", "dance", "charm", "pose"]
const EMOTE_LABELS: Dictionary = {
	"sing": "SINGEN",
	"dance": "TANZEN",
	"charm": "CHARME",
	"pose": "POSIEREN",
}
const EMOTE_PITCH: Dictionary = {
	"sing": 1.0,
	"dance": 1.18,
	"charm": 1.35,
	"pose": 0.88,
}
const EMOTE_ICONS: Dictionary = {
	"sing": "sing",
	"dance": "dance",
	"charm": "charm",
	"pose": "star",
}
const EMOTE_ACCENTS: Dictionary = {
	"sing": Color(0.36, 0.88, 1.0, 1.0),
	"dance": Color(0.36, 0.95, 0.82, 1.0),
	"charm": Color(1.0, 0.56, 0.74, 1.0),
	"pose": Color(0.98, 0.82, 0.38, 1.0),
}

# Sweet spot window along shrinking remaining ratio (1.0 -> 0.0)
# Player sees shrinking bar approaching the glowing target zone on the left!
const PERFECT_MIN: float = 0.22
const PERFECT_MAX: float = 0.42
const GREAT_MIN: float = 0.12
const GREAT_MAX: float = 0.56

# Bioluminescent Deep-Ocean Glass & Aqua-Mint Palette (matches Tribal Concert Panel)
const GLASS_BG: Color = Color(0.032, 0.099, 0.119, 0.86)
const GLASS_BORDER: Color = Color(0.36, 0.95, 0.88, 0.55)
const GLASS_DIVIDER: Color = Color(0.36, 0.95, 0.88, 0.28)
const AQUA_MINT: Color = Color(0.36, 0.95, 0.88, 1.0)
const WARM_AMBER: Color = Color(0.95, 0.78, 0.42, 1.0)
const PEARL_TITLE: Color = Color(0.84, 0.99, 0.97, 1.0)
const MIST_SUBTEXT: Color = Color(0.76, 0.93, 0.99, 0.95)
const TRACK_BG_COL: Color = Color(0.024, 0.088, 0.106, 0.90)
const TRACK_BORDER_COL: Color = Color(0.42, 0.86, 0.96, 0.28)

var active_target: Dictionary = {}
var cue_emote: String = "sing"
var cue_duration: float = 2.8
var cue_remaining: float = 0.0
var pause_timer: float = 0.0
var combo: int = 0
var feedback_text: String = ""
var feedback_color: Color = WARM_AMBER
var feedback_timer: float = 0.0

# UI nodes
var panel: PanelContainer
var title_lbl: Label
var cue_icon: TextureRect
var cue_lbl: Label
var cue_pill: PanelContainer
var _cue_pill_sb: StyleBoxFlat
var _last_cue_icon_name: String = ""
var feedback_lbl: Label
var ally_bar: ProgressBar
var _ally_lbl: Label
var track_bg: Control
var great_zone: Panel
var perfect_zone: Panel
var shrink_bar: Panel

var _beat_cursor: Panel
var _great_sb: StyleBoxFlat
var _perfect_sb: StyleBoxFlat
var _shrink_sb: StyleBoxFlat
var _cursor_sb: StyleBoxFlat
var _last_zone_tier: int = -1


static func _get_layout_manager() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var root: Window = (ml as SceneTree).root
		if root != null and is_instance_valid(root):
			return root.get_node_or_null("LayoutManager")
	return null


func build_panel(parent: Control) -> PanelContainer:
	if parent == null or not is_instance_valid(parent):
		return null
	panel = PanelContainer.new()
	var panel_sb: StyleBoxFlat = UITheme.make_panel_style(GLASS_BG, GLASS_BORDER, 18, 2)
	panel_sb.bg_color = GLASS_BG
	panel_sb.border_color = GLASS_BORDER
	panel_sb.set_border_width_all(2) # border_blend softens to ~1.5px visual weight
	panel_sb.border_blend = true
	UITheme._apply_drop_shape(panel_sb, 18)
	panel_sb.corner_detail = 12
	panel_sb.anti_aliasing = true
	panel_sb.anti_aliasing_size = 1.2
	panel_sb.shadow_color = Color(0.008, 0.066, 0.079, 0.52)
	panel_sb.shadow_size = 16
	panel_sb.shadow_offset = Vector2(0.0, 6.0)
	panel_sb.content_margin_left = 14
	panel_sb.content_margin_right = 14
	panel_sb.content_margin_top = 12
	panel_sb.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", panel_sb)
	_attach_glass_sheen(panel, 18.0, 0.055, 0.28)
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parent.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)

	var top_row: HFlowContainer = HFlowContainer.new()
	top_row.alignment = FlowContainer.ALIGNMENT_CENTER
	top_row.add_theme_constant_override("h_separation", 10)
	top_row.add_theme_constant_override("v_separation", 2)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top_row)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.name = "RhythmTitleRow"
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 6)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(title_row)

	var hdr_ic_tex: Texture2D = AssetLib.icon("diplomacy", 18)
	if hdr_ic_tex != null:
		var hdr_ic: TextureRect = TextureRect.new()
		hdr_ic.name = "RhythmHeaderIcon"
		hdr_ic.texture = hdr_ic_tex
		hdr_ic.custom_minimum_size = Vector2(18.0, 18.0)
		hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_row.add_child(hdr_ic)

	title_lbl = _make_outlined_label("", PEARL_TITLE, 15, true, 2)
	title_row.add_child(title_lbl)

	cue_pill = PanelContainer.new()
	cue_pill.name = "RhythmCuePill"
	cue_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cue_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cue_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cue_pill_sb = _make_pill_style(Color(0.056, 0.176, 0.211, 0.88), Color(WARM_AMBER.r, WARM_AMBER.g, WARM_AMBER.b, 0.65), 11, 1, 10)
	_cue_pill_sb.content_margin_left = 9
	_cue_pill_sb.content_margin_right = 9
	_cue_pill_sb.content_margin_top = 2
	_cue_pill_sb.content_margin_bottom = 2
	cue_pill.add_theme_stylebox_override("panel", _cue_pill_sb)
	top_row.add_child(cue_pill)

	var cue_row: HBoxContainer = HBoxContainer.new()
	cue_row.name = "RhythmCueRow"
	cue_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cue_row.add_theme_constant_override("separation", 5)
	cue_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cue_pill.add_child(cue_row)

	cue_icon = TextureRect.new()
	cue_icon.name = "RhythmCueIcon"
	cue_icon.custom_minimum_size = Vector2(20.0, 20.0)
	cue_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cue_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cue_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cue_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var init_cue_tex: Texture2D = AssetLib.icon("sing", 20)
	if init_cue_tex != null:
		cue_icon.texture = init_cue_tex
		_last_cue_icon_name = "sing"
	cue_row.add_child(cue_icon)

	cue_lbl = _make_outlined_label("", WARM_AMBER, 13, false, 2)
	cue_row.add_child(cue_lbl)

	var header_div: ColorRect = ColorRect.new()
	header_div.custom_minimum_size = Vector2(0.0, 2.0)
	header_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_div.color = GLASS_DIVIDER
	vb.add_child(header_div)

	feedback_lbl = _make_outlined_label("", MIST_SUBTEXT, 12, false, 1)
	feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	vb.add_child(feedback_lbl)

	# Smooth rounded Ocean-Glass rhythm track & pill sweet-spot / cursor controls
	track_bg = Control.new()
	track_bg.custom_minimum_size = Vector2(260.0, 24.0)
	track_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_bg.resized.connect(_layout_track)
	vb.add_child(track_bg)

	var bg_panel: Panel = Panel.new()
	bg_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var track_sb: StyleBoxFlat = _make_pill_style(TRACK_BG_COL, TRACK_BORDER_COL, 12, 1, 10)
	bg_panel.add_theme_stylebox_override("panel", track_sb)
	bg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_bg.add_child(bg_panel)

	great_zone = Panel.new()
	_great_sb = _make_pill_style(Color(0.22, 0.90, 0.82, 0.28), Color(0.36, 0.95, 0.88, 0.62), 9, 1, 10)
	_great_sb.shadow_color = Color(0.24, 0.92, 0.84, 0.24)
	_great_sb.shadow_size = 5
	_great_sb.shadow_offset = Vector2.ZERO
	great_zone.add_theme_stylebox_override("panel", _great_sb)
	great_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_bg.add_child(great_zone)

	perfect_zone = Panel.new()
	_perfect_sb = _make_pill_style(Color(0.95, 0.78, 0.36, 0.48), Color(0.99, 0.90, 0.58, 0.88), 9, 1, 10)
	_perfect_sb.shadow_color = Color(0.96, 0.78, 0.36, 0.42)
	_perfect_sb.shadow_size = 7
	_perfect_sb.shadow_offset = Vector2.ZERO
	perfect_zone.add_theme_stylebox_override("panel", _perfect_sb)
	perfect_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_bg.add_child(perfect_zone)

	shrink_bar = Panel.new()
	_shrink_sb = _make_pill_style(Color(0.18, 0.74, 0.90, 0.72), Color(0.42, 0.92, 0.98, 0.65), 7, 1, 10)
	shrink_bar.add_theme_stylebox_override("panel", _shrink_sb)
	shrink_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_bg.add_child(shrink_bar)

	_beat_cursor = Panel.new()
	_cursor_sb = _make_pill_style(Color(0.98, 0.96, 0.72, 1.0), Color(0.42, 0.98, 0.92, 0.95), 5, 1, 8)
	_cursor_sb.shadow_color = Color(0.98, 0.90, 0.54, 0.65)
	_cursor_sb.shadow_size = 8
	_cursor_sb.shadow_offset = Vector2.ZERO
	_beat_cursor.add_theme_stylebox_override("panel", _cursor_sb)
	_beat_cursor.size = Vector2(10.0, 22.0)
	_beat_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track_bg.add_child(_beat_cursor)

	# Ally progress bar (frosted Ocean-Glass pill track + luminous Aqua-Mint fill)
	ally_bar = ProgressBar.new()
	ally_bar.custom_minimum_size = Vector2(260.0, 18.0)
	ally_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ally_bar.max_value = 100.0
	ally_bar.show_percentage = false
	ally_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ally_bg_sb: StyleBoxFlat = _make_pill_style(TRACK_BG_COL, TRACK_BORDER_COL, 9, 1, 10)
	var ally_fill_sb: StyleBoxFlat = _make_pill_style(Color(0.24, 0.90, 0.82, 0.92), Color(0.56, 1.0, 0.92, 0.68), 9, 1, 10)
	ally_fill_sb.shadow_color = Color(0.24, 0.92, 0.84, 0.30)
	ally_fill_sb.shadow_size = 5
	ally_fill_sb.shadow_offset = Vector2.ZERO
	ally_bar.add_theme_stylebox_override("background", ally_bg_sb)
	ally_bar.add_theme_stylebox_override("fill", ally_fill_sb)
	_ally_lbl = _make_outlined_label("Freundschaft 0%", PEARL_TITLE, 10, false, 1)
	_ally_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ally_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ally_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ally_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	ally_bar.add_child(_ally_lbl)
	vb.add_child(ally_bar)

	_last_zone_tier = -1
	refresh_layout()
	return panel


func refresh_layout() -> void:
	if panel == null or not is_instance_valid(panel):
		return
	var safe_sz: Vector2 = Vector2(340.0, 140.0)
	var lm: Node = _get_layout_manager()
	if lm != null and is_instance_valid(lm) and lm.has_method("get_safe_modal_size"):
		var raw_sz: Variant = lm.call("get_safe_modal_size", Vector2(380.0, 148.0), 16.0)
		if raw_sz is Vector2 and (raw_sz as Vector2).is_finite():
			safe_sz = raw_sz as Vector2
	var panel_w: float = clampf(safe_sz.x if is_finite(safe_sz.x) else 340.0, 196.0, 380.0)
	var bar_w: float = maxf(140.0, panel_w - 32.0)
	panel.custom_minimum_size = Vector2(panel_w, 0.0)
	if track_bg != null and is_instance_valid(track_bg):
		track_bg.custom_minimum_size = Vector2(bar_w, 24.0)
	if ally_bar != null and is_instance_valid(ally_bar):
		ally_bar.custom_minimum_size = Vector2(bar_w, 18.0)
	_layout_track()


func set_target(target: Dictionary) -> void:
	if target.is_empty():
		if not active_target.is_empty():
			active_target = {}
			combo = 0
			cue_remaining = 0.0
			pause_timer = 0.0
		return
	var cur_node: Variant = active_target.get("node", null)
	var new_node: Variant = target.get("node", null)
	if typeof(cur_node) == TYPE_OBJECT and not is_instance_valid(cur_node):
		cur_node = null
	if typeof(new_node) == TYPE_OBJECT and not is_instance_valid(new_node):
		new_node = null
	var same: bool = (not active_target.is_empty()) and (cur_node == new_node)
	if not same:
		active_target = target
		combo = 0
		pause_timer = 0.2
		cue_remaining = 0.0
		_start_next_cue()


func update(delta: float) -> void:
	var safe_delta: float = delta if (is_finite(delta) and delta >= 0.0) else 0.0
	if not is_finite(feedback_timer) or feedback_timer < 0.0:
		feedback_timer = 0.0
	if not is_finite(pause_timer) or pause_timer < 0.0:
		pause_timer = 0.0
	if not is_finite(cue_duration) or cue_duration <= 0.0:
		cue_duration = 2.75
	if not is_finite(cue_remaining) or cue_remaining < 0.0:
		cue_remaining = 0.0

	if feedback_timer > 0.0:
		feedback_timer = maxf(0.0, feedback_timer - safe_delta)

	var target_node: Variant = active_target.get("node", null)
	var node_freed: bool = (typeof(target_node) == TYPE_OBJECT and not is_instance_valid(target_node))
	if active_target.is_empty() or node_freed or bool(active_target.get("allied", false)) or bool(active_target.get("extinct", false)):
		active_target = {}
		if panel != null and is_instance_valid(panel):
			panel.visible = false
		return

	if pause_timer > 0.0:
		pause_timer = maxf(0.0, pause_timer - safe_delta)
		if pause_timer <= 0.0:
			_start_next_cue()
	elif cue_remaining > 0.0:
		cue_remaining = maxf(0.0, cue_remaining - safe_delta)
		if cue_remaining <= 0.0:
			combo = 0
			_show_feedback("Zu spät! Takt verpasst", UITheme.ACCENT_RED)
			pause_timer = 0.55

	_refresh_ui()


func evaluate_input(emote: String, social_power: int, pack_size: int) -> Dictionary:
	if active_target.is_empty():
		return {"hit": false, "grade": "", "ally_gain": 0.0, "dna": 0}

	if not is_finite(cue_duration) or cue_duration <= 0.0:
		cue_duration = 2.75
	if not is_finite(cue_remaining) or cue_remaining < 0.0:
		cue_remaining = 0.0

	var matched: bool = (emote == cue_emote) and (cue_remaining > 0.0)
	if not matched:
		combo = 0
		_show_feedback("Falscher Ruf! (%s)" % str(EMOTE_LABELS.get(cue_emote, cue_emote)), UITheme.ACCENT_RED)
		pause_timer = 0.45
		cue_remaining = 0.0
		return {"hit": false, "grade": "MISS", "ally_gain": 4.0, "dna": 0}

	var raw_ratio: float = cue_remaining / maxf(0.1, cue_duration)
	var ratio: float = clampf(raw_ratio, 0.0, 1.0) if is_finite(raw_ratio) else 0.0
	var grade: String = "GUT!"
	var base_gain: float = 16.0
	var dna_bonus: int = 3
	var fcol: Color = UITheme.ACCENT_CYAN

	if ratio >= PERFECT_MIN and ratio <= PERFECT_MAX:
		grade = "PERFEKT!"
		base_gain = 30.0
		dna_bonus = 10
		fcol = WARM_AMBER
		combo += 1
	elif ratio >= GREAT_MIN and ratio <= GREAT_MAX:
		grade = "SUPER!"
		base_gain = 23.0
		dna_bonus = 6
		fcol = AQUA_MINT
		combo += 1
	else:
		grade = "GUT!"
		base_gain = 16.0
		dna_bonus = 3
		fcol = UITheme.ACCENT_CYAN
		combo = maxi(1, combo)

	var stat_mult: float = 1.0 + clampf(float(social_power) * 0.04, 0.0, 0.6)
	var combo_mult: float = 1.0 + minf(0.6, float(maxi(0, combo - 1)) * 0.15)
	var pack_bonus: float = maxf(0.0, float(pack_size)) * 2.5
	var total_gain: float = (base_gain + pack_bonus) * stat_mult * combo_mult
	if not is_finite(total_gain) or total_gain < 0.0:
		total_gain = base_gain

	_show_feedback("%s  x%d (+%d%%)" % [grade, combo, int(round(total_gain))], fcol)
	cue_remaining = 0.0
	pause_timer = 0.60

	return {
		"hit": true,
		"grade": grade,
		"ally_gain": total_gain,
		"dna": dna_bonus,
		"combo": combo,
	}


func get_desired_emote_index() -> int:
	if active_target.is_empty() or not is_finite(cue_remaining) or cue_remaining <= 0.0:
		return -1
	return EMOTE_IDS.find(cue_emote)


func _start_next_cue() -> void:
	if active_target.is_empty():
		return
	cue_emote = EMOTE_IDS[randi() % EMOTE_IDS.size()]
	var is_boss: bool = bool(active_target.get("is_alpha", false)) or bool(active_target.get("is_rogue", false))
	cue_duration = 2.35 if is_boss else 2.75
	cue_remaining = cue_duration

	var rn: Node3D = active_target.get("node", null) as Node3D
	if rn != null and is_instance_valid(rn):
		var anim: ProceduralAnimator = rn.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if anim != null and is_instance_valid(anim):
			anim.trigger_emote(cue_emote, 0.95)
	var pitch: float = float(EMOTE_PITCH.get(cue_emote, 1.0))
	if not is_finite(pitch) or pitch <= 0.0:
		pitch = 1.0
	AudioSynth.play_sing(pitch * 0.85)


func _show_feedback(msg: String, col: Color) -> void:
	feedback_text = msg
	feedback_color = col
	feedback_timer = 1.35


func _refresh_ui() -> void:
	if panel == null or not is_instance_valid(panel):
		return
	panel.visible = true
	var rname: String = str(active_target.get("name", "Wildling"))
	var ally_p_raw: float = float(active_target.get("ally_progress", 0.0))
	var ally_p: float = clampf(ally_p_raw, 0.0, 100.0) if is_finite(ally_p_raw) else 0.0
	if title_lbl != null and is_instance_valid(title_lbl):
		title_lbl.text = "%s (%d%%)" % [rname, int(ally_p)]
	var lbl_str: String = str(EMOTE_LABELS.get(cue_emote, cue_emote.to_upper()))
	var safe_rem: float = cue_remaining if (is_finite(cue_remaining) and cue_remaining > 0.0) else 0.0
	if cue_icon != null and is_instance_valid(cue_icon):
		var next_ic: String = str(EMOTE_ICONS.get(cue_emote, "sing")) if safe_rem > 0.0 else "diplomacy"
		if next_ic != _last_cue_icon_name:
			var ctex: Texture2D = AssetLib.icon(next_ic, 20)
			if ctex != null:
				cue_icon.texture = ctex
			_last_cue_icon_name = next_ic
	var cue_col: Color = EMOTE_ACCENTS.get(cue_emote, WARM_AMBER) as Color
	if cue_lbl != null and is_instance_valid(cue_lbl):
		if safe_rem > 0.0:
			cue_lbl.text = "Ruf: %s" % lbl_str
			cue_lbl.add_theme_color_override("font_color", cue_col.lerp(Color.WHITE, 0.22))
			if _cue_pill_sb != null:
				_cue_pill_sb.border_color = Color(cue_col.r, cue_col.g, cue_col.b, 0.76)
				_cue_pill_sb.bg_color = Color(
					lerpf(0.05, cue_col.r, 0.15),
					lerpf(0.11, cue_col.g, 0.15),
					lerpf(0.20, cue_col.b, 0.15),
					0.90
				)
		else:
			cue_lbl.text = "Antwort-Chor..."
			cue_lbl.add_theme_color_override("font_color", MIST_SUBTEXT)
			if _cue_pill_sb != null:
				_cue_pill_sb.border_color = Color(0.46, 0.80, 0.94, 0.36)
				_cue_pill_sb.bg_color = Color(0.040, 0.132, 0.158, 0.80)
	if cue_pill != null and is_instance_valid(cue_pill):
		cue_pill.queue_redraw()

	if feedback_lbl != null and is_instance_valid(feedback_lbl):
		if is_finite(feedback_timer) and feedback_timer > 0.0:
			feedback_lbl.text = feedback_text
			feedback_lbl.add_theme_color_override("font_color", feedback_color)
		elif combo > 1:
			feedback_lbl.text = "Kombo x%d" % combo
			feedback_lbl.add_theme_color_override("font_color", WARM_AMBER)
		else:
			feedback_lbl.text = "Triff Gold!"
			feedback_lbl.add_theme_color_override("font_color", MIST_SUBTEXT)

	if ally_bar != null and is_instance_valid(ally_bar):
		ally_bar.value = ally_p
	if _ally_lbl != null and is_instance_valid(_ally_lbl):
		_ally_lbl.text = "Freundschaft %d%%" % int(round(ally_p))
	_layout_track()


func _layout_track() -> void:
	if (
		track_bg == null or not is_instance_valid(track_bg)
		or great_zone == null or not is_instance_valid(great_zone)
		or perfect_zone == null or not is_instance_valid(perfect_zone)
		or shrink_bar == null or not is_instance_valid(shrink_bar)
		or _beat_cursor == null or not is_instance_valid(_beat_cursor)
	):
		return
	var raw_w: float = track_bg.size.x if (is_finite(track_bg.size.x) and track_bg.size.x > 10.0) else track_bg.custom_minimum_size.x
	var w: float = maxf(140.0, raw_w if is_finite(raw_w) else 140.0)
	var raw_h: float = track_bg.size.y if (is_finite(track_bg.size.y) and track_bg.size.y > 10.0) else 24.0
	var h: float = maxf(20.0, raw_h if is_finite(raw_h) else 24.0)
	var pad_x: float = 3.0
	var inner_w: float = maxf(120.0, w - pad_x * 2.0)
	var cursor_w: float = 10.0
	var cursor_h: float = maxf(16.0, h - 2.0)
	var travel_max: float = maxf(0.0, inner_w - cursor_w)
	var range_start: float = pad_x + cursor_w * 0.5

	var g_min: float = clampf(GREAT_MIN, 0.0, 1.0)
	var g_max: float = clampf(GREAT_MAX, g_min, 1.0)
	var p_min: float = clampf(PERFECT_MIN, 0.0, 1.0)
	var p_max: float = clampf(PERFECT_MAX, p_min, 1.0)

	var zone_h: float = maxf(10.0, h - 6.0)
	var zone_y: float = (h - zone_h) * 0.5
	great_zone.position = Vector2(range_start + travel_max * g_min, zone_y)
	great_zone.size = Vector2(maxf(8.0, travel_max * (g_max - g_min)), zone_h)

	perfect_zone.position = Vector2(range_start + travel_max * p_min, zone_y)
	perfect_zone.size = Vector2(maxf(8.0, travel_max * (p_max - p_min)), zone_h)

	var safe_dur: float = maxf(0.1, cue_duration) if is_finite(cue_duration) else 2.75
	var safe_rem: float = cue_remaining if (is_finite(cue_remaining) and cue_remaining > 0.0) else 0.0
	var raw_ratio: float = safe_rem / safe_dur
	var ratio: float = clampf(raw_ratio, 0.0, 1.0) if is_finite(raw_ratio) else 0.0
	var cursor_x: float = pad_x + ratio * travel_max
	_beat_cursor.size = Vector2(cursor_w, cursor_h)
	_beat_cursor.position = Vector2(cursor_x, (h - cursor_h) * 0.5)
	_beat_cursor.visible = safe_rem > 0.0

	var bar_h: float = maxf(8.0, h - 10.0)
	var bar_w_px: float = (cursor_x + cursor_w * 0.5) - pad_x if ratio > 0.005 else 0.0
	shrink_bar.position = Vector2(pad_x, (h - bar_h) * 0.5)
	shrink_bar.size = Vector2(clampf(bar_w_px if is_finite(bar_w_px) else 0.0, 0.0, inner_w), bar_h)
	shrink_bar.visible = ratio > 0.005

	var tier: int = 0
	if ratio >= p_min and ratio <= p_max:
		tier = 2
	elif ratio >= g_min and ratio <= g_max:
		tier = 1
	if tier != _last_zone_tier and _shrink_sb != null and _perfect_sb != null and _cursor_sb != null:
		_last_zone_tier = tier
		if tier == 2:
			_shrink_sb.bg_color = Color(0.96, 0.80, 0.38, 0.88)
			_shrink_sb.border_color = Color(1.0, 0.94, 0.68, 0.95)
			_perfect_sb.bg_color = Color(1.0, 0.86, 0.44, 0.78)
			_perfect_sb.border_color = Color(1.0, 0.96, 0.74, 1.0)
			_perfect_sb.shadow_color = Color(1.0, 0.84, 0.38, 0.68)
			_cursor_sb.bg_color = Color(1.0, 0.95, 0.64, 1.0)
			_cursor_sb.border_color = Color(1.0, 0.98, 0.84, 1.0)
			_cursor_sb.shadow_color = Color(1.0, 0.86, 0.42, 0.85)
		elif tier == 1:
			_shrink_sb.bg_color = Color(0.26, 0.90, 0.82, 0.82)
			_shrink_sb.border_color = Color(0.52, 1.0, 0.94, 0.82)
			_perfect_sb.bg_color = Color(0.96, 0.80, 0.38, 0.58)
			_perfect_sb.border_color = Color(0.99, 0.90, 0.58, 0.92)
			_perfect_sb.shadow_color = Color(0.96, 0.78, 0.36, 0.50)
			_cursor_sb.bg_color = Color(0.94, 0.99, 0.88, 1.0)
			_cursor_sb.border_color = Color(0.36, 0.98, 0.90, 0.98)
			_cursor_sb.shadow_color = Color(0.36, 0.95, 0.88, 0.72)
		else:
			_shrink_sb.bg_color = Color(0.18, 0.74, 0.90, 0.72)
			_shrink_sb.border_color = Color(0.42, 0.92, 0.98, 0.65)
			_perfect_sb.bg_color = Color(0.95, 0.78, 0.36, 0.44)
			_perfect_sb.border_color = Color(0.98, 0.88, 0.56, 0.84)
			_perfect_sb.shadow_color = Color(0.96, 0.78, 0.36, 0.36)
			_cursor_sb.bg_color = Color(0.98, 0.96, 0.72, 1.0)
			_cursor_sb.border_color = Color(0.42, 0.98, 0.92, 0.95)
			_cursor_sb.shadow_color = Color(0.98, 0.90, 0.54, 0.65)
		shrink_bar.queue_redraw()
		perfect_zone.queue_redraw()
		_beat_cursor.queue_redraw()


static func spawn_social_symbol_3d(
	parent: Node3D,
	world_pos: Vector3,
	emote: String,
	count: int = 3,
	is_perfect: bool = false
) -> Array[Dictionary]:
	var spawned: Array[Dictionary] = []
	if parent == null or not is_instance_valid(parent) or count <= 0:
		return spawned
	var safe_origin: Vector3 = world_pos if world_pos.is_finite() else Vector3.ZERO

	var base_col: Color = Color(0.32, 0.95, 1.0)
	if emote == "dance":
		base_col = Color(0.38, 0.96, 0.56)
	elif emote == "charm":
		base_col = Color(1.0, 0.42, 0.68)
	elif emote == "pose":
		base_col = Color(1.0, 0.84, 0.28)
	if is_perfect:
		base_col = base_col.lerp(Color(1.0, 0.94, 0.40), 0.45)

	for i: int in range(count):
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = base_col
		mat.emission_enabled = true
		mat.emission = base_col
		mat.emission_energy_multiplier = 1.65 if is_perfect else 1.15
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

		var root: Node3D = Node3D.new()
		var ang: float = float(i) * (TAU / maxf(1.0, float(count))) + randf_range(-0.35, 0.35)
		var spread_r: float = randf_range(0.28, 0.72)
		root.position = safe_origin + Vector3(cos(ang) * spread_r, randf_range(0.0, 0.32), sin(ang) * spread_r)

		if emote == "charm":
			# Sculpted 3D heart (two lobes + inverted cone tip)
			var l_lobe: MeshInstance3D = MeshInstance3D.new()
			var sm_l: SphereMesh = SphereMesh.new()
			sm_l.radius = 0.14
			sm_l.height = 0.28
			sm_l.radial_segments = 8
			sm_l.rings = 6
			l_lobe.mesh = sm_l
			l_lobe.position = Vector3(-0.095, 0.08, 0.0)
			l_lobe.material_override = mat
			root.add_child(l_lobe)

			var r_lobe: MeshInstance3D = MeshInstance3D.new()
			r_lobe.mesh = sm_l
			r_lobe.position = Vector3(0.095, 0.08, 0.0)
			r_lobe.material_override = mat
			root.add_child(r_lobe)

			var tip: MeshInstance3D = MeshInstance3D.new()
			var cm: CylinderMesh = CylinderMesh.new()
			cm.top_radius = 0.20
			cm.bottom_radius = 0.015
			cm.height = 0.28
			cm.radial_segments = 8
			tip.mesh = cm
			tip.position = Vector3(0.0, -0.06, 0.0)
			tip.material_override = mat
			root.add_child(tip)
		elif emote == "pose":
			# Sparkling 3D star burst (crossed diamonds)
			var b_mesh: BoxMesh = BoxMesh.new()
			b_mesh.size = Vector3(0.32, 0.08, 0.08)
			var bar1: MeshInstance3D = MeshInstance3D.new()
			bar1.mesh = b_mesh
			bar1.material_override = mat
			root.add_child(bar1)
			var bar2: MeshInstance3D = MeshInstance3D.new()
			bar2.mesh = b_mesh
			bar2.rotation.z = PI * 0.5
			bar2.material_override = mat
			root.add_child(bar2)
			var bar3: MeshInstance3D = MeshInstance3D.new()
			bar3.mesh = b_mesh
			bar3.rotation.y = PI * 0.5
			bar3.material_override = mat
			root.add_child(bar3)
		else:
			# Stylized 3D musical eighth note (head + stem + flag)
			var head: MeshInstance3D = MeshInstance3D.new()
			var hm: SphereMesh = SphereMesh.new()
			hm.radius = 0.13
			hm.height = 0.20
			hm.radial_segments = 8
			hm.rings = 6
			head.mesh = hm
			head.scale = Vector3(1.18, 0.85, 0.78)
			head.rotation.z = 0.35
			head.position = Vector3(-0.07, -0.10, 0.0)
			head.material_override = mat
			root.add_child(head)

			var stem: MeshInstance3D = MeshInstance3D.new()
			var st_m: CylinderMesh = CylinderMesh.new()
			st_m.top_radius = 0.032
			st_m.bottom_radius = 0.032
			st_m.height = 0.44
			st_m.radial_segments = 6
			stem.mesh = st_m
			stem.position = Vector3(0.055, 0.12, 0.0)
			stem.material_override = mat
			root.add_child(stem)

			var flag: MeshInstance3D = MeshInstance3D.new()
			var fm: BoxMesh = BoxMesh.new()
			fm.size = Vector3(0.20, 0.08, 0.045)
			flag.mesh = fm
			flag.position = Vector3(0.14, 0.28, 0.0)
			flag.rotation.z = -0.42
			flag.material_override = mat
			root.add_child(flag)

		var base_sc: float = randf_range(0.78, 1.18) * (1.22 if is_perfect else 1.0)
		root.scale = Vector3.ONE * (base_sc * 0.25)
		parent.add_child(root)
		spawned.append({
			"kind": "social",
			"node": root,
			"mat": mat,
			"base_color": base_col,
			"vel": Vector3(cos(ang) * randf_range(0.35, 0.9), randf_range(1.6, 2.5), sin(ang) * randf_range(0.35, 0.9)),
			"age": 0.0,
			"ttl": randf_range(1.05, 1.55),
			"base_scale": base_sc,
			"sway_phase": randf_range(0.0, TAU),
			"spin": randf_range(1.6, 2.8) * (1.0 if (i % 2 == 0) else -1.0),
		})
	return spawned


static func _make_pill_style(
	bg_col: Color,
	border_col: Color,
	corner_r: int,
	border_w: int = 1,
	corner_detail: int = 10
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.border_blend = true
	sb.set_corner_radius_all(corner_r)
	sb.corner_detail = corner_detail
	sb.anti_aliasing = true
	return sb


static func _attach_glass_sheen(target_panel: PanelContainer, corner_r: float, sheen_alpha: float = 0.055, rim_alpha: float = 0.28) -> void:
	if target_panel == null or not is_instance_valid(target_panel):
		return
	var safe_corner_r: float = maxf(0.0, corner_r) if is_finite(corner_r) else 0.0
	var safe_sheen_alpha: float = clampf(sheen_alpha, 0.0, 1.0) if is_finite(sheen_alpha) else 0.055
	var safe_rim_alpha: float = clampf(rim_alpha, 0.0, 1.0) if is_finite(rim_alpha) else 0.28
	var sheen_sb: StyleBoxFlat = StyleBoxFlat.new()
	sheen_sb.bg_color = Color(0.68, 0.95, 1.0, safe_sheen_alpha)
	var top_r: int = maxi(4, int(safe_corner_r) - 2)
	sheen_sb.corner_radius_top_left = top_r
	sheen_sb.corner_radius_top_right = top_r
	sheen_sb.anti_aliasing = true
	sheen_sb.corner_detail = 10
	target_panel.draw.connect(func() -> void:
		if not is_instance_valid(target_panel):
			return
		var sz: Vector2 = target_panel.size
		if not sz.is_finite() or sz.x <= safe_corner_r * 2.0 + 6.0 or sz.y < 18.0:
			return
		var band_h: float = clampf(sz.y * 0.40, 10.0, 96.0)
		var bot_r: int = maxi(4, mini(top_r, int(band_h * 0.45)))
		sheen_sb.corner_radius_bottom_left = bot_r
		sheen_sb.corner_radius_bottom_right = bot_r
		target_panel.draw_style_box(sheen_sb, Rect2(Vector2(2.0, 2.0), Vector2(sz.x - 4.0, band_h)))

		var x0: float = safe_corner_r + 2.0
		var x1: float = sz.x - safe_corner_r - 2.0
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
				Color(0.68, 0.98, 1.0, safe_rim_alpha * 0.72),
				Color(0.92, 1.0, 1.0, safe_rim_alpha),
				Color(0.68, 0.98, 1.0, safe_rim_alpha * 0.72),
				Color(0.56, 0.96, 1.0, 0.0),
			])
			target_panel.draw_polyline_colors(pts, cols, 1.5, true)
	)


static func _make_outlined_label(txt: String, col: Color, font_size: int, is_display: bool = false, outline_sz: int = 2) -> Label:
	var lbl: Label = Label.new()
	lbl.text = txt
	lbl.add_theme_font_override("font", UITheme.get_display_font(650) if is_display else UITheme.get_ui_font(700))
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.06, 0.12, 0.65 if outline_sz >= 2 else 0.55))
	lbl.add_theme_constant_override("outline_size", outline_sz)
	lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	lbl.add_theme_constant_override("shadow_offset_x", 0)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl
