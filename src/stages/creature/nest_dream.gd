class_name NestDream
extends Control

signal chosen(instinct_id: String)
signal closed

const OPEN_DURATION: float = 0.18
const CLOSE_DURATION: float = 0.14
const DREAM_DURATION: float = 3.0

const _DREAM_SHADER_CODE: String = """
shader_type canvas_item;

uniform float u_time = 0.0;
uniform float u_aspect = 1.777;
uniform float u_night = 0.0;
uniform float u_spores = 0.0;
uniform float u_morning = 0.0;
uniform float u_alpha = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float spore_layer(vec2 uv, float scale, float speed, float seed) {
	vec2 p = uv * scale;
	p.y += u_time * speed;
	p.x += sin(u_time * 0.6 + p.y * 0.7 + seed) * 0.18;
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash21(cell + seed);
	if (h < 0.68) {
		return 0.0;
	}
	vec2 off = (vec2(hash21(cell + seed + 5.3), hash21(cell + seed + 11.7)) - 0.5) * 0.55;
	float d = length(f - off);
	float pulse = 0.65 + 0.35 * sin(u_time * 2.6 + h * 18.0);
	float core = smoothstep(0.11, 0.0, d);
	float halo = exp(-d * 9.0) * 0.45;
	return (core + halo) * pulse;
}

void fragment() {
	vec2 centered = (UV - 0.5) * vec2(u_aspect, 1.0);
	float dist = length(centered);
	float vig = smoothstep(0.22, 1.05, dist);

	vec3 deep_center = vec3(0.03, 0.08, 0.22);
	vec3 deep_edge = vec3(0.01, 0.02, 0.08);
	vec3 col = mix(deep_center, deep_edge, vig) * u_night;

	float glow = 0.0;
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		glow += spore_layer(centered, 3.2 + fi * 2.1, 0.22 + fi * 0.10, 3.7 + fi * 13.1) * (0.75 - fi * 0.18);
	}
	vec3 spore_col = mix(vec3(0.32, 0.88, 0.98), vec3(0.96, 0.86, 0.52), clamp(UV.y, 0.0, 1.0));
	col += spore_col * glow * u_spores;

	float sun_wash = exp(-length((UV - vec2(0.5, 0.32)) * vec2(u_aspect * 0.7, 1.0)) * 1.4);
	vec3 morning_col = mix(vec3(0.95, 0.76, 0.46), vec3(1.0, 0.95, 0.82), sun_wash);
	col = mix(col, morning_col, u_morning * (0.55 + 0.45 * sun_wash));

	float base_a = mix(0.68, 0.92, vig) * u_night;
	float out_a = clamp(max(base_a, u_morning * 0.78) + glow * u_spores * 0.45, 0.0, 0.96) * u_alpha;
	COLOR = vec4(col, out_a);
}
"""

var _margin: MarginContainer
var _panel: PanelContainer
var _title_lbl: Label
var _info_lbl: Label
var _prompt_lbl: Label
var _close_btn: Button
var _options_box: BoxContainer
var _option_btns: Array[Button] = []
var _option_ids: Array[String] = ["", ""]

var _open: bool = false
var _closing: bool = false
var _picked: bool = false
var _can_afford: bool = true
var _panel_tween: Tween = null
var _dream_layer: CanvasLayer = null
var _dream_shader: Shader = null


func _init() -> void:
	name = "NestDream"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func _ready() -> void:
	resized.connect(_apply_layout)
	var lm: Node = _get_layout_manager()
	if lm != null and lm.has_signal("layout_changed"):
		var cb: Callable = Callable(self, "_on_layout_changed")
		if not lm.is_connected("layout_changed", cb):
			lm.connect("layout_changed", cb)
	_apply_layout()


func _exit_tree() -> void:
	_kill_panel_tween()
	_clear_dream()


func open(held: int, cost: int, dna: int, options: Array[String]) -> void:
	_kill_panel_tween()
	_open = true
	_closing = false
	_picked = false
	_can_afford = dna >= cost

	var dream_num: int = clampi(held + 1, 1, CreatureRules.DREAMS)
	if _can_afford:
		_info_lbl.text = "Traum %d von %d · %d DNA" % [dream_num, CreatureRules.DREAMS, cost]
		_info_lbl.add_theme_color_override("font_color", Color(0.86, 0.96, 0.99, 0.96))
	else:
		var missing: int = maxi(1, cost - dna)
		_info_lbl.text = "Traum %d von %d · %d DNA (%d fehlen)" % [dream_num, CreatureRules.DREAMS, cost, missing]
		_info_lbl.add_theme_color_override("font_color", UITheme.ACCENT_RED)

	for i: int in range(_option_btns.size()):
		var btn: Button = _option_btns[i]
		if i < options.size():
			var instinct_id: String = options[i]
			var info: Dictionary = CreatureRules.INSTINCTS.get(instinct_id, {}) as Dictionary
			var inst_name: String = str(info.get("name", instinct_id))
			var inst_text: String = str(info.get("text", ""))
			var icon_name: String = str(info.get("icon", "star"))
			_option_ids[i] = instinct_id
			btn.text = "%s\n%s" % [inst_name, inst_text] if not inst_text.is_empty() else inst_name
			var ic_tex: Texture2D = _load_instinct_icon(icon_name, 26)
			if ic_tex != null:
				btn.icon = ic_tex
			btn.disabled = not _can_afford
			btn.mouse_filter = Control.MOUSE_FILTER_STOP
			btn.visible = true
		else:
			_option_ids[i] = ""
			btn.disabled = true
			btn.visible = false

	_close_btn.disabled = false
	_close_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.visible = true
	_apply_layout()
	_panel.pivot_offset = _panel.size * 0.5

	if not is_inside_tree():
		_panel.scale = Vector2.ONE
		_panel.modulate.a = 1.0
		return

	_panel.scale = Vector2(0.90, 0.90)
	_panel.modulate.a = 0.0
	var tw: Tween = create_tween()
	if tw == null:
		_panel.scale = Vector2.ONE
		_panel.modulate.a = 1.0
		return
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(_panel, "scale", Vector2.ONE, OPEN_DURATION).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, OPEN_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_panel_tween = tw


func close() -> void:
	if not _open:
		return
	_open = false
	_closing = true
	_set_panel_input_enabled(false)
	closed.emit()
	_kill_panel_tween()

	if not is_inside_tree():
		_finish_close()
		return

	_panel.pivot_offset = _panel.size * 0.5
	var tw: Tween = create_tween()
	if tw == null:
		_finish_close()
		return
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(_panel, "scale", Vector2(0.92, 0.92), CLOSE_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_panel, "modulate:a", 0.0, CLOSE_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(_finish_close)
	_panel_tween = tw


func is_open() -> bool:
	return _open


func panel_rect() -> Rect2:
	if not _open or not is_instance_valid(_panel) or not _panel.visible:
		return Rect2()
	return _panel.get_global_rect()


func play_dream(instinct_id: String) -> void:
	_clear_dream()
	if _dream_shader == null:
		_dream_shader = Shader.new()
		_dream_shader.code = _DREAM_SHADER_CODE

	var info: Dictionary = CreatureRules.INSTINCTS.get(instinct_id, {}) as Dictionary
	var inst_name: String = str(info.get("name", instinct_id))
	var icon_name: String = str(info.get("icon", "star"))
	var icon_tex: Texture2D = _load_instinct_icon(icon_name, 56)

	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "DreamOverlayLayer"
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(layer)
	_dream_layer = layer

	var overlay: _DreamOverlay = _DreamOverlay.new()
	overlay.setup(layer, _dream_shader, inst_name, icon_tex, DREAM_DURATION, func() -> void:
		if _dream_layer == layer:
			_dream_layer = null
	)
	layer.add_child(overlay)


func _build_ui() -> void:
	_margin = MarginContainer.new()
	_margin.name = "DreamMargin"
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)

	_panel = PanelContainer.new()
	_panel.name = "DreamPanel"
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.099, 0.135, 0.94), Color(0.36, 0.80, 0.98, 0.62), 18, 2)
	sb.shadow_color = Color(0.008, 0.045, 0.095, 0.58)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0.0, 6.0)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.resized.connect(func() -> void:
		if is_instance_valid(_panel) and _panel.size.is_finite():
			_panel.pivot_offset = _panel.size * 0.5
	)
	_margin.add_child(_panel)

	var root_v: VBoxContainer = VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	_panel.add_child(root_v)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 8)
	root_v.add_child(hdr)

	var hdr_tex: Texture2D = AssetLib.icon("star", 20)
	if hdr_tex != null:
		var hdr_ic: TextureRect = TextureRect.new()
		hdr_ic.texture = hdr_tex
		hdr_ic.custom_minimum_size = Vector2(20.0, 20.0)
		hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(hdr_ic)

	var title_lbl: Label = Label.new()
	_title_lbl = title_lbl
	title_lbl.text = "Traum am Nest"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", UITheme.ACCENT_CYAN)
	title_lbl.add_theme_color_override("font_outline_color", Color(0.012, 0.055, 0.090, 0.72))
	title_lbl.add_theme_constant_override("outline_size", 2)
	hdr.add_child(title_lbl)

	_close_btn = UITheme.make_round_button("", UITheme.ACCENT_RED, 44.0, "close")
	_close_btn.custom_minimum_size = Vector2(44.0, 44.0)
	_close_btn.pressed.connect(func() -> void:
		if _open and not _closing:
			close()
	)
	hdr.add_child(_close_btn)

	var divider: ColorRect = ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 2.0)
	divider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.color = Color(0.36, 0.80, 0.98, 0.34)
	root_v.add_child(divider)

	_info_lbl = Label.new()
	_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_lbl.add_theme_font_override("font", UITheme.get_ui_font(650))
	_info_lbl.add_theme_font_size_override("font_size", 13)
	_info_lbl.add_theme_color_override("font_color", Color(0.86, 0.96, 0.99, 0.96))
	_info_lbl.add_theme_color_override("font_outline_color", Color(0.012, 0.055, 0.090, 0.55))
	_info_lbl.add_theme_constant_override("outline_size", 1)
	root_v.add_child(_info_lbl)

	_prompt_lbl = Label.new()
	_prompt_lbl.text = "Wovon träumst du?"
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	_prompt_lbl.add_theme_font_size_override("font_size", 15)
	_prompt_lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	root_v.add_child(_prompt_lbl)

	_options_box = BoxContainer.new()
	_options_box.add_theme_constant_override("separation", 10)
	_options_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_child(_options_box)

	_option_btns.clear()
	for i: int in range(2):
		var accent_col: Color = UITheme.ACCENT_CYAN if i == 0 else UITheme.ACCENT_AMBER
		var btn: Button = UITheme.make_button("", accent_col, Vector2(0.0, 64.0), "star")
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_override("font", UITheme.get_ui_font(650))
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_constant_override("h_separation", 10)
		var idx: int = i
		btn.pressed.connect(func() -> void:
			_on_option_pressed(idx)
		)
		_options_box.add_child(btn)
		_option_btns.append(btn)


func _on_option_pressed(idx: int) -> void:
	if not _open or _closing or _picked or not _can_afford:
		return
	if idx < 0 or idx >= _option_ids.size():
		return
	var instinct_id: String = _option_ids[idx]
	if instinct_id.is_empty():
		return
	_picked = true
	chosen.emit(instinct_id)
	if _open:
		close()


func _set_panel_input_enabled(enabled: bool) -> void:
	var mf: Control.MouseFilter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_panel):
		_panel.mouse_filter = mf
	if is_instance_valid(_close_btn):
		_close_btn.disabled = not enabled
		_close_btn.mouse_filter = mf
	for btn: Button in _option_btns:
		if is_instance_valid(btn):
			btn.disabled = (not enabled) or (not _can_afford)
			btn.mouse_filter = mf


func _finish_close() -> void:
	_closing = false
	if not _open and is_instance_valid(_panel):
		_panel.visible = false
		_panel.scale = Vector2.ONE
		_panel.modulate.a = 1.0


func _kill_panel_tween() -> void:
	if _panel_tween != null and is_instance_valid(_panel_tween):
		_panel_tween.kill()
	_panel_tween = null


func _clear_dream() -> void:
	if _dream_layer != null and is_instance_valid(_dream_layer):
		var old_layer: CanvasLayer = _dream_layer
		_dream_layer = null
		if old_layer.get_parent() != null:
			old_layer.get_parent().remove_child(old_layer)
		old_layer.queue_free()


func _on_layout_changed(_info: Dictionary) -> void:
	_apply_layout()


func _apply_layout() -> void:
	if not is_instance_valid(_panel) or not is_instance_valid(_margin):
		return
	var lm: Node = _get_layout_manager()
	if lm != null and lm.has_method("apply_safe_margins"):
		lm.call("apply_safe_margins", _margin, 12)
	else:
		_margin.add_theme_constant_override("margin_left", 12)
		_margin.add_theme_constant_override("margin_top", 12)
		_margin.add_theme_constant_override("margin_right", 12)
		_margin.add_theme_constant_override("margin_bottom", 12)

	var vp: Vector2 = _current_viewport_size()
	var is_portrait: bool = vp.y > vp.x
	if lm != null and bool(lm.get("is_portrait")) and vp.x >= vp.y and size.x <= 1.0:
		is_portrait = true

	_options_box.vertical = is_portrait
	_options_box.add_theme_constant_override("separation", 8 if is_portrait else 10)

	# A wide screen shows more units, so everything has to be bigger to look the same on a phone.
	var big: float = 1.0 if is_portrait else clampf(vp.y / 440.0, 1.0, 1.6)
	_title_lbl.add_theme_font_size_override("font_size", roundi(18.0 * big))
	_info_lbl.add_theme_font_size_override("font_size", roundi(13.0 * big))
	_prompt_lbl.add_theme_font_size_override("font_size", roundi(15.0 * big))
	_close_btn.custom_minimum_size = Vector2.ONE * roundf(44.0 * big)
	for btn: Button in _option_btns:
		btn.add_theme_font_size_override("font_size", roundi(13.0 * big))
		btn.custom_minimum_size.y = roundf(64.0 * big)
	var desired_w: float = 336.0 if is_portrait else minf(540.0 * big, 800.0)
	UITheme.clamp_modal_card(_panel, Vector2(desired_w, 0.0), 12.0)

	# Also clamp to this control's actual rect when viewport/control is resized in headless tests.
	var margin_l: int = _margin.get_theme_constant("margin_left")
	var margin_r: int = _margin.get_theme_constant("margin_right")
	var avail_w: float = maxf(160.0, vp.x - float(margin_l + margin_r))
	if _panel.custom_minimum_size.x > avail_w:
		_panel.custom_minimum_size.x = avail_w
		_panel.size.x = avail_w
	_panel.reset_size()


func _current_viewport_size() -> Vector2:
	if size.is_finite() and size.x > 1.0 and size.y > 1.0:
		return size
	if is_inside_tree():
		var vr: Vector2 = get_viewport_rect().size
		if vr.is_finite() and vr.x > 1.0 and vr.y > 1.0:
			return vr
	var lm: Node = _get_layout_manager()
	if lm != null:
		var lm_vp: Variant = lm.get("viewport_size")
		if lm_vp is Vector2 and (lm_vp as Vector2).x > 1.0 and (lm_vp as Vector2).y > 1.0:
			return lm_vp as Vector2
	return Vector2(1280.0, 720.0)


func _get_layout_manager() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var root: Window = (ml as SceneTree).root
		if root != null and is_instance_valid(root):
			var lm: Node = root.get_node_or_null("LayoutManager")
			if lm != null and is_instance_valid(lm):
				return lm
	return null


static func _load_instinct_icon(icon_name: String, size_px: int) -> Texture2D:
	var tex: Texture2D = AssetLib.icon(icon_name, size_px)
	if tex != null:
		return tex
	if icon_name == "search":
		tex = AssetLib.icon("radar", size_px)
		if tex != null:
			return tex
	return AssetLib.icon("star", size_px)


class _DreamOverlay:
	extends Control

	var _elapsed: float = 0.0
	var _duration: float = 3.0
	var _owner_layer: CanvasLayer = null
	var _on_done: Callable
	var _mat: ShaderMaterial = null
	var _badge: VBoxContainer = null


	func setup(
		owner_layer: CanvasLayer,
		shader: Shader,
		instinct_name: String,
		icon_tex: Texture2D,
		duration: float,
		on_done: Callable
	) -> void:
		_owner_layer = owner_layer
		_duration = maxf(0.5, duration)
		_on_done = on_done

		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

		var bg: ColorRect = ColorRect.new()
		bg.name = "DreamBackdrop"
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.color = Color.WHITE
		_mat = ShaderMaterial.new()
		_mat.shader = shader
		bg.material = _mat
		add_child(bg)

		var center: CenterContainer = CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(center)

		_badge = VBoxContainer.new()
		_badge.name = "DreamBadge"
		_badge.alignment = BoxContainer.ALIGNMENT_CENTER
		_badge.add_theme_constant_override("separation", 8)
		_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badge.modulate.a = 0.0
		center.add_child(_badge)

		var sub_lbl: Label = Label.new()
		sub_lbl.text = "Neuer Instinkt"
		sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sub_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		sub_lbl.add_theme_font_size_override("font_size", 15)
		sub_lbl.add_theme_color_override("font_color", UITheme.ACCENT_AMBER)
		sub_lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.03, 0.08, 0.85))
		sub_lbl.add_theme_constant_override("outline_size", 3)
		_badge.add_child(sub_lbl)

		if icon_tex != null:
			var ic: TextureRect = TextureRect.new()
			ic.texture = icon_tex
			ic.custom_minimum_size = Vector2(56.0, 56.0)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_badge.add_child(ic)

		var name_lbl: Label = Label.new()
		name_lbl.text = instinct_name
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_override("font", UITheme.get_display_font(700))
		name_lbl.add_theme_font_size_override("font_size", 30)
		name_lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
		name_lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.03, 0.09, 0.90))
		name_lbl.add_theme_constant_override("outline_size", 5)
		_badge.add_child(name_lbl)

		_apply_frame()


	func _process(delta: float) -> void:
		_elapsed += delta
		_apply_frame()
		if _elapsed >= _duration:
			set_process(false)
			if _on_done.is_valid():
				_on_done.call()
			if is_instance_valid(_owner_layer):
				_owner_layer.queue_free()


	func _apply_frame() -> void:
		var t: float = _elapsed
		var vp: Vector2 = size if (size.x > 1.0 and size.y > 1.0) else Vector2(1280.0, 720.0)
		var night: float = _smooth(0.0, 0.45, t) * (1.0 - _smooth(2.00, 2.55, t))
		var spores: float = _smooth(0.15, 0.60, t) * (1.0 - _smooth(2.05, 2.45, t))
		var morning: float = _smooth(1.95, 2.50, t) * (1.0 - _smooth(2.55, 3.00, t))
		var alpha: float = _smooth(0.0, 0.40, t) * (1.0 - _smooth(2.50, 3.00, t))

		if _mat != null:
			_mat.set_shader_parameter("u_time", t)
			_mat.set_shader_parameter("u_aspect", vp.x / maxf(vp.y, 1.0))
			_mat.set_shader_parameter("u_night", night)
			_mat.set_shader_parameter("u_spores", spores)
			_mat.set_shader_parameter("u_morning", morning)
			_mat.set_shader_parameter("u_alpha", alpha)

		if is_instance_valid(_badge):
			var badge_in: float = _smooth(0.40, 0.65, t)
			var badge_out: float = 1.0 - _smooth(1.75, 2.00, t)
			var badge_a: float = badge_in * badge_out
			_badge.modulate.a = badge_a
			if _badge.size.is_finite():
				_badge.pivot_offset = _badge.size * 0.5
			var sc: float = lerpf(0.90, 1.0, badge_in) + (1.0 - badge_out) * 0.04
			_badge.scale = Vector2(sc, sc)


	static func _smooth(edge0: float, edge1: float, x: float) -> float:
		var u: float = clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
		return u * u * (3.0 - 2.0 * u)
