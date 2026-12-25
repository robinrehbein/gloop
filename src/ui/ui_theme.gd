class_name UITheme
extends RefCounted

# Bioluminescent Deep-Ocean Glass Palette (cohesive frosted midnight ocean & pearl-aqua)
const BG_PANEL: Color = Color(0.035, 0.105, 0.125, 0.88)
const BG_PANEL_LIGHT: Color = Color(0.07, 0.19, 0.21, 0.90)
const BG_MODAL: Color = Color(0.03, 0.09, 0.11, 0.95)
const GLASS_RIM: Color = Color(0.48, 0.84, 0.98, 0.30)
const ICE_CYAN_RIM: Color = Color(0.46, 0.80, 0.96, 0.38)
const ACCENT_CYAN: Color = Color(0.22, 0.82, 0.94, 1.0)
const ACCENT_AMBER: Color = Color(0.95, 0.72, 0.22, 1.0)
const ACCENT_RED: Color = Color(0.96, 0.42, 0.36, 1.0)
const ACCENT_GREEN: Color = Color(0.20, 0.84, 0.74, 1.0)
const ACCENT_BLUE: Color = Color(0.28, 0.66, 0.96, 1.0)
const ACCENT_PURPLE: Color = Color(0.58, 0.48, 0.92, 1.0)
const TEXT_PRIMARY: Color = Color(0.96, 0.99, 1.0, 1.0)
const TEXT_MUTED: Color = Color(0.72, 0.85, 0.94, 1.0)
const TEXT_SHADOW: Color = Color(0.01, 0.04, 0.09, 0.55)

const _DISPLAY_FONT_PATH: String = "res://assets/fonts/Fredoka.ttf"
const _UI_FONT_PATH: String = "res://assets/fonts/Nunito.ttf"
const _WGHT_AXIS_TAG: int = 0x77676874

static var _display_base_font: Font = null
static var _ui_base_font: Font = null
static var _display_font_cache: Dictionary = {}
static var _ui_font_cache: Dictionary = {}
static var _global_theme: Theme = null


static func _finite_float(v: float, fallback: float) -> float:
	return v if is_finite(v) else fallback


static func _sanitize_color(c: Color, fallback: Color = Color.WHITE) -> Color:
	var r: float = clampf(c.r, 0.0, 1.0) if is_finite(c.r) else fallback.r
	var g: float = clampf(c.g, 0.0, 1.0) if is_finite(c.g) else fallback.g
	var b: float = clampf(c.b, 0.0, 1.0) if is_finite(c.b) else fallback.b
	var a: float = clampf(c.a, 0.0, 1.0) if is_finite(c.a) else fallback.a
	return Color(r, g, b, a)


static func _load_variable_font(path: String, weight: int, cache: Dictionary, is_display: bool) -> Font:
	var safe_weight: int = clampi(weight, 1, 1000)
	if cache.has(safe_weight):
		var cached: Font = cache.get(safe_weight, null) as Font
		if cached != null and is_instance_valid(cached):
			return cached
		cache.erase(safe_weight)
	var base: Font = _display_base_font if is_display else _ui_base_font
	if (base == null or not is_instance_valid(base)) and ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Font and is_instance_valid(res):
			base = res as Font
			if is_display:
				_display_base_font = base
			else:
				_ui_base_font = base
	if base == null or not is_instance_valid(base):
		return ThemeDB.fallback_font
	var fv: FontVariation = FontVariation.new()
	fv.base_font = base
	fv.variation_opentype = {_WGHT_AXIS_TAG: safe_weight}
	cache[safe_weight] = fv
	return fv


static func get_display_font(weight: int = 650) -> Font:
	return _load_variable_font(_DISPLAY_FONT_PATH, weight, _display_font_cache, true)


static func get_ui_font(weight: int = 700) -> Font:
	return _load_variable_font(_UI_FONT_PATH, weight, _ui_font_cache, false)


static func clear_font_caches() -> void:
	_display_font_cache.clear()
	_ui_font_cache.clear()
	_display_base_font = null
	_ui_base_font = null
	_global_theme = null


static func _make_slider_grabber_texture(diam: int, inner_col: Color, rim_col: Color) -> GradientTexture2D:
	var safe_diam: int = maxi(4, diam)
	var safe_inner: Color = _sanitize_color(inner_col, Color.WHITE)
	var safe_rim: Color = _sanitize_color(rim_col, ACCENT_CYAN)
	var grad: Gradient = Gradient.new()
	grad.set_color(0, safe_inner)
	grad.set_offset(0, 0.0)
	grad.add_point(0.62, safe_inner)
	grad.add_point(0.76, safe_rim)
	grad.set_color(grad.get_point_count() - 1, Color(safe_rim.r, safe_rim.g, safe_rim.b, 0.0))
	grad.set_offset(grad.get_point_count() - 1, 0.98)
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = safe_diam
	tex.height = safe_diam
	return tex


static func build_global_theme() -> Theme:
	if _global_theme != null and is_instance_valid(_global_theme):
		return _global_theme
	var theme: Theme = Theme.new()
	var ui_font: Font = get_ui_font(700)
	var ui_font_semi: Font = get_ui_font(600)
	theme.default_font = ui_font
	theme.default_font_size = 14

	# Crisp pearl-white default typography colors across common controls
	theme.set_color("font_color", "Label", TEXT_PRIMARY)
	theme.set_color("font_shadow_color", "Label", Color(0.01, 0.04, 0.09, 0.42))
	theme.set_constant("shadow_offset_x", "Label", 0)
	theme.set_constant("shadow_offset_y", "Label", 1)

	theme.set_color("font_color", "Button", TEXT_PRIMARY)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(0.64, 0.76, 0.86, 0.58))

	theme.set_color("default_color", "RichTextLabel", TEXT_PRIMARY)
	theme.set_font("normal_font", "RichTextLabel", ui_font_semi)
	theme.set_font("bold_font", "RichTextLabel", get_ui_font(800))

	# Refined dark ocean-glass LineEdit
	var le_normal: StyleBoxFlat = StyleBoxFlat.new()
	le_normal.bg_color = Color(0.040, 0.121, 0.145, 0.88)
	le_normal.border_color = Color(0.46, 0.80, 0.96, 0.34)
	le_normal.set_border_width_all(1)
	le_normal.border_blend = true
	le_normal.set_corner_radius_all(12)
	le_normal.corner_detail = 12
	le_normal.anti_aliasing = true
	le_normal.anti_aliasing_size = 1.2
	le_normal.content_margin_left = 12
	le_normal.content_margin_right = 12
	le_normal.content_margin_top = 8
	le_normal.content_margin_bottom = 8

	var le_focus: StyleBoxFlat = le_normal.duplicate()
	le_focus.bg_color = Color(0.048, 0.154, 0.185, 0.94)
	le_focus.border_color = Color(0.36, 0.95, 0.88, 0.82)
	le_focus.set_border_width_all(2)
	le_focus.shadow_color = Color(0.14, 0.78, 0.80, 0.24)
	le_focus.shadow_size = 6

	var le_ro: StyleBoxFlat = le_normal.duplicate()
	le_ro.bg_color = Color(0.032, 0.088, 0.106, 0.65)
	le_ro.border_color = Color(0.46, 0.80, 0.96, 0.18)

	theme.set_stylebox("normal", "LineEdit", le_normal)
	theme.set_stylebox("focus", "LineEdit", le_focus)
	theme.set_stylebox("read_only", "LineEdit", le_ro)
	theme.set_color("font_color", "LineEdit", TEXT_PRIMARY)
	theme.set_color("font_placeholder_color", "LineEdit", Color(0.62, 0.76, 0.88, 0.62))
	theme.set_color("caret_color", "LineEdit", Color(0.36, 0.95, 0.88, 1.0))
	theme.set_color("selection_color", "LineEdit", Color(0.18, 0.62, 0.74, 0.45))

	# Sleek rounded thin HSlider
	var sl_track: StyleBoxFlat = StyleBoxFlat.new()
	sl_track.bg_color = Color(0.048, 0.143, 0.172, 0.88)
	sl_track.border_color = Color(0.46, 0.80, 0.96, 0.22)
	sl_track.set_border_width_all(1)
	sl_track.border_blend = true
	sl_track.set_corner_radius_all(4)
	sl_track.corner_detail = 12
	sl_track.content_margin_top = 3
	sl_track.content_margin_bottom = 3
	sl_track.anti_aliasing = true
	sl_track.anti_aliasing_size = 1.2

	var sl_fill: StyleBoxFlat = StyleBoxFlat.new()
	sl_fill.bg_color = Color(0.16, 0.78, 0.80, 0.92)
	sl_fill.border_blend = true
	sl_fill.set_corner_radius_all(4)
	sl_fill.corner_detail = 12
	sl_fill.content_margin_top = 3
	sl_fill.content_margin_bottom = 3
	sl_fill.anti_aliasing = true
	sl_fill.anti_aliasing_size = 1.2

	var sl_fill_hl: StyleBoxFlat = sl_fill.duplicate()
	sl_fill_hl.bg_color = Color(0.36, 0.95, 0.88, 0.98)

	theme.set_stylebox("slider", "HSlider", sl_track)
	theme.set_stylebox("grabber_area", "HSlider", sl_fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", sl_fill_hl)
	theme.set_icon("grabber", "HSlider", _make_slider_grabber_texture(18, Color(0.94, 0.99, 1.0, 1.0), Color(0.36, 0.95, 0.88, 0.92)))
	theme.set_icon("grabber_highlight", "HSlider", _make_slider_grabber_texture(20, Color.WHITE, Color(0.52, 1.0, 0.95, 1.0)))
	theme.set_icon("grabber_disabled", "HSlider", _make_slider_grabber_texture(16, Color(0.55, 0.65, 0.75, 0.75), Color(0.46, 0.60, 0.72, 0.50)))

	# Rounded translucent VScrollBar & HScrollBar
	var sb_track: StyleBoxFlat = StyleBoxFlat.new()
	sb_track.bg_color = Color(0.03, 0.08, 0.15, 0.28)
	sb_track.border_blend = true
	sb_track.set_corner_radius_all(4)
	sb_track.corner_detail = 12
	sb_track.anti_aliasing = true
	sb_track.anti_aliasing_size = 1.2
	sb_track.content_margin_left = 3
	sb_track.content_margin_right = 3
	sb_track.content_margin_top = 3
	sb_track.content_margin_bottom = 3

	var sb_grab: StyleBoxFlat = StyleBoxFlat.new()
	sb_grab.bg_color = Color(0.46, 0.80, 0.96, 0.34)
	sb_grab.border_blend = true
	sb_grab.set_corner_radius_all(4)
	sb_grab.corner_detail = 12
	sb_grab.anti_aliasing = true
	sb_grab.anti_aliasing_size = 1.2

	var sb_grab_hl: StyleBoxFlat = sb_grab.duplicate()
	sb_grab_hl.bg_color = Color(0.54, 0.88, 1.0, 0.56)

	var sb_grab_pr: StyleBoxFlat = sb_grab.duplicate()
	sb_grab_pr.bg_color = Color(0.36, 0.95, 0.88, 0.74)

	theme.set_stylebox("scroll", "VScrollBar", sb_track)
	theme.set_stylebox("grabber", "VScrollBar", sb_grab)
	theme.set_stylebox("grabber_highlight", "VScrollBar", sb_grab_hl)
	theme.set_stylebox("grabber_pressed", "VScrollBar", sb_grab_pr)
	theme.set_stylebox("scroll", "HScrollBar", sb_track)
	theme.set_stylebox("grabber", "HScrollBar", sb_grab)
	theme.set_stylebox("grabber_highlight", "HScrollBar", sb_grab_hl)
	theme.set_stylebox("grabber_pressed", "HScrollBar", sb_grab_pr)

	# Matching ocean-glass TooltipPanel
	var tt_sb: StyleBoxFlat = make_panel_style(Color(0.032, 0.099, 0.119, 0.94), GLASS_RIM, 10, 1)
	tt_sb.content_margin_left = 10
	tt_sb.content_margin_right = 10
	tt_sb.content_margin_top = 6
	tt_sb.content_margin_bottom = 6
	tt_sb.shadow_size = 6
	theme.set_stylebox("panel", "TooltipPanel", tt_sb)
	theme.set_color("font_color", "TooltipLabel", TEXT_PRIMARY)
	theme.set_font("font", "TooltipLabel", ui_font_semi)

	_global_theme = theme
	return _global_theme


static func make_panel_style(bg: Color = BG_PANEL, _border: Color = GLASS_RIM, radius: int = 20, border_w: int = 1) -> StyleBoxFlat:
	var safe_bg: Color = _sanitize_color(bg, BG_PANEL)
	var safe_border: Color = _sanitize_color(_border, GLASS_RIM)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = safe_bg
	# Delicate ice-cyan hairline rim subtly tinted toward the accent border
	var rim_a: float = clampf(safe_border.a * 0.42, 0.28, 0.42) if safe_border.a > 0.45 else safe_border.a
	sb.border_color = Color(
		lerpf(GLASS_RIM.r, safe_border.r, 0.30),
		lerpf(GLASS_RIM.g, safe_border.g, 0.30),
		lerpf(GLASS_RIM.b, safe_border.b, 0.30),
		rim_a
	)
	sb.set_border_width_all(maxi(1, border_w))
	sb.border_blend = true
	sb.set_corner_radius_all(maxi(0, radius))
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	sb.shadow_color = Color(0.01, 0.04, 0.09, 0.46)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0.0, 4.0)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


static func _attach_tactile_feedback(btn: Button, press_scale: float = 0.93, haptic_ms: int = 8) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var safe_scale: float = clampf(_finite_float(press_scale, 0.93), 0.5, 1.0)
	var safe_haptic_ms: int = maxi(0, haptic_ms)
	btn.resized.connect(func() -> void:
		if not is_instance_valid(btn):
			return
		if btn.size.is_finite():
			btn.pivot_offset = btn.size * 0.5
	)
	btn.button_down.connect(func() -> void:
		if not is_instance_valid(btn):
			return
		if btn.size.is_finite():
			btn.pivot_offset = btn.size * 0.5
		if safe_haptic_ms > 0 and OS.has_feature("mobile"):
			Input.vibrate_handheld(safe_haptic_ms)
		if not btn.is_inside_tree():
			return
		if btn.has_meta("_tactile_tween"):
			var prev: Variant = btn.get_meta("_tactile_tween")
			if prev is Tween and is_instance_valid(prev):
				(prev as Tween).kill()
		var tw: Tween = btn.create_tween()
		if tw == null:
			return
		tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "scale", Vector2(safe_scale, safe_scale), 0.065)
		btn.set_meta("_tactile_tween", tw)
	)
	btn.button_up.connect(func() -> void:
		if not is_instance_valid(btn):
			return
		if btn.size.is_finite():
			btn.pivot_offset = btn.size * 0.5
		if btn.has_meta("_tactile_tween"):
			var prev: Variant = btn.get_meta("_tactile_tween")
			if prev is Tween and is_instance_valid(prev):
				(prev as Tween).kill()
			btn.remove_meta("_tactile_tween")
		if not btn.is_inside_tree():
			btn.scale = Vector2.ONE
			return
		var tw: Tween = btn.create_tween()
		if tw == null:
			btn.scale = Vector2.ONE
			return
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.16)
		btn.set_meta("_tactile_tween", tw)
	)
	btn.pressed.connect(func() -> void:
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree:
			var root: Window = (ml as SceneTree).root
			if root != null and is_instance_valid(root):
				var synth: Node = root.get_node_or_null("AudioSynth")
				if synth != null and is_instance_valid(synth) and synth.has_method("play_click"):
					synth.call("play_click")
	)


static func _get_layout_manager() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var root: Window = (ml as SceneTree).root
		if root != null and is_instance_valid(root):
			var lm: Node = root.get_node_or_null("LayoutManager")
			if lm != null and is_instance_valid(lm):
				return lm
	return null


static func _infer_icon_name(text: String) -> String:
	var low: String = text.to_lower()
	if low.contains("↶") or low.contains("rückgängig") or low.contains("undo"):
		return "undo"
	if low.contains("↷") or low.contains("wiederholen") or low.contains("redo"):
		return "redo"
	if low.contains("✕") or low.contains("schließen") or low.contains("abbrechen") or low.contains("entfernen") or low.contains("close"):
		return "close"
	if low.contains("✓") or low.contains("fertig") or low.contains("bestätig") or low.contains("check") or low == "ok":
		return "check"
	if low.contains("▶") or low.contains("fortsetzen") or low.contains("start") or low.contains("weiter") or low.contains("testlauf") or low.contains("play"):
		return "play"
	if low.contains("singen") or low.contains("konzert") or low.contains("horn") or low.contains("trommel") or low.contains("maraca"):
		return "sing"
	if low.contains("tanzen") or low.contains("posieren"):
		return "dance"
	if low.contains("charme") or low.contains("paarung") or low.contains("geschenk") or low.contains("zähmen") or low.contains("sozial"):
		return "charm"
	if low.contains("diplomatie") or low.contains("bündnis") or low.contains("allianz") or low.contains("frieden") or low.contains("diplomacy"):
		return "diplomacy"
	if low.contains("beißen") or low.contains("fleisch") or low.contains("jagen"):
		return "bite"
	if low.contains("schlag") or low.contains("ansturm") or low.contains("überfall") or low.contains("kampf") or low.contains("militär") or low.contains("waffen") or low.contains("axt") or low.contains("speer"):
		return "strike"
	if low.contains("gift") or low.contains("toxin") or low.contains("poison") or low.contains("säure"):
		return "poison"
	if low.contains("spucken") or low.contains("spit"):
		return "spit"
	if low.contains("schock") or low.contains("blitz") or low.contains("strom") or low.contains("stasis") or low.contains("shock") or low.contains("elektr"):
		return "shock"
	if low.contains("laser") or low.contains("strahl") or low.contains("plasma") or low.contains("abduktion"):
		return "laser"
	if low.contains("sprung") or low.contains("gleit") or low.contains("luft") or low.contains("flügel") or low.contains("wing"):
		return "wing"
	if low.contains("boost") or low.contains("tempo") or low.contains("impuls") or low.contains("schub") or low.contains("sprint"):
		return "boost"
	if low.contains("leben") or low.contains("heilen") or low.contains("gesundheit") or low.contains("herz") or low.contains("heart"):
		return "heart"
	if low.contains("schild") or low.contains("schutz") or low.contains("rüstung") or low.contains("verteidig") or low.contains("turret") or low.contains("geschütz") or low.contains("shield"):
		return "shield"
	if low.contains("radar") or low.contains("scan") or low.contains("karte") or low.contains("ortung"):
		return "radar"
	if low.contains("pflanz") or low.contains("sammeln") or low.contains("terra") or low.contains("öko") or low.contains("leaf"):
		return "leaf"
	if low.contains("dna") or low.contains("zelle") or low.contains("kreatur") or low.contains("studio") or low.contains("evolution") or low.contains("editor"):
		return "dna"
	if low.contains("malen") or low.contains("bemalen") or low.contains("farbe") or low.contains("muster") or low.contains("paint"):
		return "paint"
	if low.contains("spiegel") or low.contains("sym") or low.contains("mirror"):
		return "mirror"
	if low.contains("bauen") or low.contains("planer") or low.contains("werkstatt") or low.contains("build"):
		return "build"
	if low.contains("eier") or low.contains("nest") or low.contains("brut") or low.contains("egg") or low == "ei":
		return "egg"
	if low.contains("stamm") or low.contains("häuptling") or low.contains("hütte") or low.contains("tribe"):
		return "tribe"
	if low.contains("fackel") or low.contains("lagerfeuer") or low.contains("feuer"):
		return "campfire"
	if low.contains("fahrzeug") or low.contains("mobil") or low.contains("vehicle") or low.contains("wheels") or low.contains("buggy"):
		return "vehicle"
	if low.contains("zivilisation") or low.contains("stadt") or low.contains("gebäude") or low.contains("kolonie") or low.contains("haus"):
		return "city"
	if low.contains("planet"):
		return "planet"
	if low.contains("weltraum") or low.contains("schiff") or low.contains("galaxie") or low.contains("system") or low.contains("meteor") or low.contains("ufo"):
		return "ufo"
	if low.contains("stern") or low.contains("rang") or low.contains("star") or low.contains("zeitleiste") or low.contains("erfolg"):
		return "star"
	if low.contains("gehirn") or low.contains("schlau") or low.contains("werte") or low.contains("intelligenz") or low.contains("brain") or low.contains("wissenschaft"):
		return "brain"
	if low.contains("gold") or low.contains("handel") or low.contains("sb:") or low.contains("glimmersalz") or low.contains("kaufen") or low.contains("preis"):
		return "gold"
	if low.contains("fossil") or low.contains("teile") or low.contains("gloopedia") or low.contains("knochen"):
		return "fossil"
	if low.contains("einstellung") or low.contains("menü") or low == "☰" or low.contains("pause") or low.contains("gear"):
		return "gear"
	return ""


static func _build_styled_button(
	text: String,
	min_size: Vector2,
	icon_name: String,
	normal_bg: Color,
	normal_border: Color,
	hover_bg: Color,
	hover_border: Color,
	pressed_bg: Color,
	pressed_border: Color,
	shadow_col: Color,
	shadow_sz: int
) -> Button:
	var safe_min_size: Vector2 = Vector2(
		maxf(0.0, _finite_float(min_size.x, 116.0)),
		maxf(0.0, _finite_float(min_size.y, 44.0))
	)
	var safe_normal_bg: Color = _sanitize_color(normal_bg, BG_PANEL_LIGHT)
	var safe_normal_border: Color = _sanitize_color(normal_border, GLASS_RIM)
	var safe_hover_bg: Color = _sanitize_color(hover_bg, BG_PANEL_LIGHT)
	var safe_hover_border: Color = _sanitize_color(hover_border, GLASS_RIM)
	var safe_pressed_bg: Color = _sanitize_color(pressed_bg, BG_PANEL)
	var safe_pressed_border: Color = _sanitize_color(pressed_border, GLASS_RIM)
	var safe_shadow_col: Color = _sanitize_color(shadow_col, TEXT_SHADOW)
	var safe_shadow_sz: int = maxi(0, shadow_sz)

	var btn: Button = Button.new()
	btn.text = text
	btn.custom_minimum_size = safe_min_size
	btn.add_theme_font_override("font", get_ui_font(700))
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.66, 0.78, 0.88, 0.58))
	btn.add_theme_color_override("font_shadow_color", TEXT_SHADOW)
	btn.add_theme_constant_override("shadow_offset_x", 0)
	btn.add_theme_constant_override("shadow_offset_y", 1)

	var resolved_icon: String = icon_name if not icon_name.is_empty() else _infer_icon_name(text)
	if not resolved_icon.is_empty():
		var ic_px: int = int(clampf(safe_min_size.y * 0.48, 18.0, 24.0))
		var ic: Texture2D = AssetLib.icon(resolved_icon, ic_px)
		if ic != null and is_instance_valid(ic):
			btn.icon = ic
			btn.expand_icon = false
			btn.add_theme_constant_override("h_separation", 8)

	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = safe_normal_bg
	normal.border_color = safe_normal_border
	normal.set_border_width_all(1)
	normal.border_blend = true
	normal.set_corner_radius_all(16)
	normal.corner_detail = 12
	normal.anti_aliasing = true
	normal.anti_aliasing_size = 1.2
	normal.shadow_color = safe_shadow_col
	normal.shadow_size = safe_shadow_sz
	normal.shadow_offset = Vector2(0.0, 3.0)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	normal.content_margin_top = 7
	normal.content_margin_bottom = 7

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = safe_hover_bg
	hover.border_color = safe_hover_border
	hover.shadow_size = safe_shadow_sz + 3

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = safe_pressed_bg
	pressed.border_color = safe_pressed_border
	pressed.shadow_size = 2
	pressed.shadow_offset = Vector2(0.0, 1.0)

	var disabled_sb: StyleBoxFlat = normal.duplicate()
	disabled_sb.bg_color = Color(0.064, 0.154, 0.185, 0.50)
	disabled_sb.border_color = Color(0.46, 0.68, 0.84, 0.20)
	disabled_sb.shadow_size = 2

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled_sb)
	_attach_tactile_feedback(btn, 0.94, 8)
	return btn


static func make_primary_button(text: String, min_size: Vector2 = Vector2(124.0, 48.0), icon_name: String = "") -> Button:
	return _build_styled_button(
		text,
		min_size,
		icon_name,
		Color(0.07, 0.44, 0.48, 0.94),
		Color(0.36, 0.95, 0.88, 0.82),
		Color(0.10, 0.54, 0.58, 0.98),
		Color(0.60, 1.0, 0.94, 0.96),
		Color(0.05, 0.35, 0.40, 1.0),
		Color(0.48, 0.98, 0.92, 0.90),
		Color(0.08, 0.72, 0.72, 0.36),
		10
	)


static func make_secondary_button(text: String, min_size: Vector2 = Vector2(116.0, 44.0), icon_name: String = "") -> Button:
	return _build_styled_button(
		text,
		min_size,
		icon_name,
		Color(0.072, 0.187, 0.224, 0.88),
		Color(0.46, 0.80, 0.96, 0.36),
		Color(0.13, 0.24, 0.38, 0.94),
		Color(0.62, 0.89, 1.0, 0.68),
		Color(0.056, 0.154, 0.185, 0.98),
		Color(0.50, 0.84, 0.98, 0.56),
		Color(0.01, 0.04, 0.09, 0.40),
		6
	)


static func make_danger_button(text: String, min_size: Vector2 = Vector2(116.0, 44.0), icon_name: String = "") -> Button:
	return _build_styled_button(
		text,
		min_size,
		icon_name,
		Color(0.38, 0.12, 0.18, 0.90),
		Color(0.95, 0.46, 0.50, 0.65),
		Color(0.48, 0.16, 0.23, 0.96),
		Color(1.0, 0.64, 0.66, 0.86),
		Color(0.30, 0.09, 0.14, 1.0),
		Color(0.95, 0.54, 0.58, 0.76),
		Color(0.28, 0.04, 0.08, 0.38),
		8
	)


static func make_button(text: String, accent: Color = ACCENT_CYAN, min_size: Vector2 = Vector2(116.0, 48.0), icon_name: String = "") -> Button:
	var safe_accent: Color = _sanitize_color(accent, ACCENT_CYAN)
	# Route all legacy rainbow accents into the cohesive Bioluminescent Deep-Ocean Glass palette
	if safe_accent.r > 0.72 and safe_accent.g < 0.45:
		return make_danger_button(text, min_size, icon_name)
	if safe_accent.g > 0.68 and safe_accent.r < 0.55 and safe_accent.b > 0.35:
		return make_primary_button(text, min_size, icon_name)

	var subtle_rim: Color = Color(
		lerpf(ICE_CYAN_RIM.r, safe_accent.r, 0.30),
		lerpf(ICE_CYAN_RIM.g, safe_accent.g, 0.30),
		lerpf(ICE_CYAN_RIM.b, safe_accent.b, 0.30),
		0.40
	)
	var hover_rim: Color = Color(
		minf(1.0, subtle_rim.r + 0.18),
		minf(1.0, subtle_rim.g + 0.18),
		minf(1.0, subtle_rim.b + 0.18),
		0.72
	)
	return _build_styled_button(
		text,
		min_size,
		icon_name,
		Color(0.072, 0.187, 0.224, 0.88),
		subtle_rim,
		Color(0.13, 0.24, 0.38, 0.94),
		hover_rim,
		Color(0.056, 0.154, 0.185, 0.98),
		subtle_rim,
		Color(0.01, 0.04, 0.09, 0.40),
		6
	)


class _OrbGlossOverlay extends Control:
	var accent: Color = Color(0.22, 0.78, 0.92, 1.0)
	var _bounce_col: Color = Color(0.36, 0.82, 0.95, 0.24)
	var _last_size: Vector2 = Vector2(-1.0, -1.0)
	var _cached_pts: PackedVector2Array = PackedVector2Array()
	var _cached_center: Vector2 = Vector2.ZERO
	var _cached_radius: float = 0.0

	func _init(orb_accent: Color) -> void:
		accent = Color(
			clampf(orb_accent.r, 0.0, 1.0) if is_finite(orb_accent.r) else 0.22,
			clampf(orb_accent.g, 0.0, 1.0) if is_finite(orb_accent.g) else 0.82,
			clampf(orb_accent.b, 0.0, 1.0) if is_finite(orb_accent.b) else 0.94,
			clampf(orb_accent.a, 0.0, 1.0) if is_finite(orb_accent.a) else 1.0
		)
		_bounce_col = Color(
			lerpf(0.42, accent.r, 0.32),
			lerpf(0.84, accent.g, 0.32),
			lerpf(0.96, accent.b, 0.32),
			0.24
		)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _rebuild_geometry(w: float, h: float) -> void:
		_last_size = Vector2(w, h)
		_cached_center = Vector2(w * 0.5, h * 0.5)
		_cached_radius = minf(w, h) * 0.5
		_cached_pts.clear()
		var segs: int = 20
		var rx: float = _cached_radius * 0.66
		var ry_top: float = _cached_radius * 0.68
		var ry_bot: float = _cached_radius * 0.24
		var top_cy: float = _cached_center.y - _cached_radius * 0.13
		for i: int in range(segs + 1):
			var t: float = float(i) / float(segs)
			var ang: float = lerpf(PI * 1.12, PI * 1.88, t)
			_cached_pts.append(Vector2(_cached_center.x + cos(ang) * rx, top_cy + sin(ang) * ry_top))
		for i: int in range(segs, -1, -1):
			var t: float = float(i) / float(segs)
			var ang: float = lerpf(PI * 1.12, PI * 1.88, t)
			_cached_pts.append(Vector2(_cached_center.x + cos(ang) * (rx * 0.96), (_cached_center.y - _cached_radius * 0.26) + sin(ang) * ry_bot))

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if not is_finite(w) or not is_finite(h) or w <= 2.0 or h <= 2.0:
			return
		if _last_size.x != w or _last_size.y != h or _cached_pts.is_empty():
			_rebuild_geometry(w, h)
		var c: Vector2 = _cached_center
		var r: float = _cached_radius
		# Subtle lower internal caustic bounce glow (deep ocean-glass depth)
		if r > 5.5:
			draw_arc(c, r - 5.0, PI * 0.16, PI * 0.84, 24, _bounce_col, maxf(1.6, r * 0.08), true)
		# Crisp translucent upper specular dome crescent
		draw_colored_polygon(_cached_pts, Color(1.0, 1.0, 1.0, 0.22))
		# Small bright pearl specular glint near top-left
		draw_circle(Vector2(c.x - r * 0.30, c.y - r * 0.44), maxf(1.6, r * 0.075), Color(1.0, 1.0, 1.0, 0.48))


## Gloop's signature shape: a droplet with one drawn-in corner.
static func _apply_drop_shape(sb: StyleBoxFlat, radius: int) -> void:
	sb.set_corner_radius_all(radius)
	sb.corner_radius_top_right = maxi(3, int(round(float(radius) * 0.28)))


static func make_action_orb(icon_name: String, short_label: String = "", accent: Color = ACCENT_CYAN, diameter: float = 62.0) -> Button:
	var safe_accent: Color = _sanitize_color(accent, ACCENT_CYAN)
	var safe_diameter: float = maxf(16.0, _finite_float(diameter, 62.0))
	var btn: Button = Button.new()
	btn.custom_minimum_size = Vector2(safe_diameter, safe_diameter)
	btn.size = Vector2(safe_diameter, safe_diameter)
	btn.pivot_offset = Vector2(safe_diameter * 0.5, safe_diameter * 0.5)
	btn.clip_contents = false
	btn.text = ""
	btn.set_meta("_orb_accent", safe_accent)
	btn.set_meta("_orb_diameter", safe_diameter)

	var r: int = maxi(4, int(round(safe_diameter * 0.5)))
	# Refined crisp thin luminous outer ring (toned away from raw neon rainbow)
	var bright_rim: Color = Color(
		lerpf(0.48, safe_accent.r, 0.38),
		lerpf(0.84, safe_accent.g, 0.38),
		lerpf(0.98, safe_accent.b, 0.38),
		0.76
	)
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	# Deep sapphire-ocean glass dome base softly blended ~18% with accent
	normal.bg_color = Color(
		lerpf(0.03, safe_accent.r, 0.26),
		lerpf(0.10, safe_accent.g, 0.26),
		lerpf(0.12, safe_accent.b, 0.26),
		0.94
	)
	normal.border_color = bright_rim
	normal.set_border_width_all(2)
	normal.border_blend = true
	_apply_drop_shape(normal, r)
	normal.corner_detail = 16
	normal.anti_aliasing = true
	normal.anti_aliasing_size = 1.5
	normal.shadow_color = Color(
		lerpf(0.01, safe_accent.r, 0.16),
		lerpf(0.04, safe_accent.g, 0.16),
		lerpf(0.10, safe_accent.b, 0.16),
		0.52
	)
	normal.shadow_size = 10
	normal.shadow_offset = Vector2(0.0, 3.0)
	normal.content_margin_left = 0
	normal.content_margin_right = 0
	normal.content_margin_top = 0
	normal.content_margin_bottom = 0

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(
		minf(1.0, normal.bg_color.r + 0.08),
		minf(1.0, normal.bg_color.g + 0.10),
		minf(1.0, normal.bg_color.b + 0.12),
		0.95
	)
	hover.border_color = Color(
		lerpf(bright_rim.r, 1.0, 0.50),
		lerpf(bright_rim.g, 1.0, 0.50),
		lerpf(bright_rim.b, 1.0, 0.50),
		0.96
	)
	hover.shadow_size = 13

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(
		minf(1.0, normal.bg_color.r + 0.14),
		minf(1.0, normal.bg_color.g + 0.16),
		minf(1.0, normal.bg_color.b + 0.18),
		1.0
	)
	pressed.border_color = Color(1.0, 1.0, 1.0, 1.0)
	pressed.shadow_size = 3
	pressed.shadow_offset = Vector2(0.0, 1.0)

	var disabled_sb: StyleBoxFlat = normal.duplicate()
	disabled_sb.bg_color = Color(0.048, 0.121, 0.145, 0.56)
	disabled_sb.border_color = Color(0.46, 0.68, 0.84, 0.24)
	disabled_sb.shadow_size = 3

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled_sb)

	# Luminous jewel inner rim highlight
	var inner_rim: Panel = Panel.new()
	inner_rim.name = "InnerRim"
	inner_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner_rim.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner_rim.offset_left = 3.0
	inner_rim.offset_top = 3.0
	inner_rim.offset_right = -3.0
	inner_rim.offset_bottom = -3.0
	var inner_sb: StyleBoxFlat = StyleBoxFlat.new()
	inner_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	inner_sb.border_color = Color(1.0, 1.0, 1.0, 0.22)
	inner_sb.set_border_width_all(1)
	inner_sb.border_blend = true
	_apply_drop_shape(inner_sb, maxi(4, r - 3))
	inner_sb.corner_detail = 14
	inner_sb.anti_aliasing = true
	inner_sb.anti_aliasing_size = 1.2
	inner_rim.add_theme_stylebox_override("panel", inner_sb)
	btn.add_child(inner_rim)

	# Glossy pearl-white upper highlight crescent & lower caustic bounce
	var gloss: Panel = Panel.new()
	gloss.name = "TopGloss"
	gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
	var gloss_inset: float = safe_diameter * 0.17
	gloss.offset_left = gloss_inset
	gloss.offset_right = -gloss_inset
	gloss.offset_top = 4.0
	gloss.offset_bottom = 4.0 + safe_diameter * 0.30
	var gloss_sb: StyleBoxFlat = StyleBoxFlat.new()
	gloss_sb.bg_color = Color(1.0, 1.0, 1.0, 0.05)
	gloss_sb.border_blend = true
	gloss_sb.set_corner_radius_all(maxi(1, int(safe_diameter * 0.22)))
	gloss_sb.corner_detail = 12
	gloss_sb.anti_aliasing = true
	gloss_sb.anti_aliasing_size = 1.2
	gloss.add_theme_stylebox_override("panel", gloss_sb)
	btn.add_child(gloss)

	var gloss_arc: _OrbGlossOverlay = _OrbGlossOverlay.new(safe_accent)
	gloss_arc.name = "GlossArc"
	gloss_arc.visible = false
	btn.add_child(gloss_arc)

	# Pure crisp white centered icon (zero muddy dimming)
	var icon_px: int = int(clampf(safe_diameter * 0.54, 22.0, 36.0))
	if not icon_name.is_empty():
		var ic: Texture2D = AssetLib.icon(icon_name, icon_px)
		if ic != null and is_instance_valid(ic):
			var icon_rect: TextureRect = TextureRect.new()
			icon_rect.name = "OrbIcon"
			icon_rect.texture = ic
			icon_rect.modulate = Color.WHITE
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var pad: float = maxf(6.0, safe_diameter * 0.21)
			icon_rect.offset_left = pad
			icon_rect.offset_top = pad
			icon_rect.offset_right = -pad
			icon_rect.offset_bottom = -pad
			btn.add_child(icon_rect)

	# Optional compact frosted dark pill label cleanly BELOW the circular orb rim
	# Kept directly named "OrbLabel" on btn so existing callers using get_node_or_null("OrbLabel") work cleanly
	if not short_label.is_empty():
		var pill_sb: StyleBoxFlat = StyleBoxFlat.new()
		pill_sb.bg_color = Color(0.032, 0.099, 0.119, 0.90)
		pill_sb.border_color = Color(
			lerpf(0.46, safe_accent.r, 0.28),
			lerpf(0.80, safe_accent.g, 0.28),
			lerpf(0.96, safe_accent.b, 0.28),
			0.40
		)
		pill_sb.set_border_width_all(1)
		pill_sb.border_blend = true
		pill_sb.set_corner_radius_all(9)
		pill_sb.corner_detail = 12
		pill_sb.anti_aliasing = true
		pill_sb.anti_aliasing_size = 1.2
		pill_sb.content_margin_left = 7
		pill_sb.content_margin_right = 7
		pill_sb.content_margin_top = 1
		pill_sb.content_margin_bottom = 1
		pill_sb.shadow_color = Color(0.01, 0.04, 0.09, 0.48)
		pill_sb.shadow_size = 4
		pill_sb.shadow_offset = Vector2(0.0, 1.0)

		var lbl: Label = Label.new()
		lbl.name = "OrbLabel"
		lbl.text = short_label
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.anchor_left = 0.5
		lbl.anchor_right = 0.5
		lbl.anchor_top = 1.0
		lbl.anchor_bottom = 1.0
		lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
		lbl.offset_left = 0.0
		lbl.offset_right = 0.0
		lbl.offset_top = 3.0
		lbl.offset_bottom = 19.0
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_stylebox_override("normal", pill_sb)
		lbl.add_theme_font_override("font", get_ui_font(700))
		lbl.add_theme_font_size_override("font_size", 10 if safe_diameter < 54.0 else 11)
		lbl.add_theme_color_override("font_color", TEXT_PRIMARY)
		lbl.add_theme_color_override("font_shadow_color", TEXT_SHADOW)
		lbl.add_theme_constant_override("shadow_offset_y", 1)
		btn.add_child(lbl)

	_attach_tactile_feedback(btn, 0.90, 10)
	return btn


static func set_orb_pulse(btn: Button, enabled: bool) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var use_size: bool = btn.size.is_finite() and btn.size.x > 0.0 and btn.size.y > 0.0
	var base_sz: Vector2 = btn.size if use_size else btn.custom_minimum_size
	if base_sz.is_finite():
		btn.pivot_offset = base_sz * 0.5
	if enabled:
		if btn.has_meta("_pulse_tween"):
			var existing: Variant = btn.get_meta("_pulse_tween")
			if existing is Tween and is_instance_valid(existing) and (existing as Tween).is_running():
				return
		if not btn.is_inside_tree():
			return
		var tw: Tween = btn.create_tween()
		if tw == null:
			return
		tw.set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(btn, "scale", Vector2(1.06, 1.06), 0.52)
		tw.parallel().tween_property(btn, "modulate", Color(1.14, 1.14, 1.14, 1.0), 0.52)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.52)
		tw.parallel().tween_property(btn, "modulate", Color.WHITE, 0.52)
		btn.set_meta("_pulse_tween", tw)
	else:
		if btn.has_meta("_pulse_tween"):
			var prev: Variant = btn.get_meta("_pulse_tween")
			if prev is Tween and is_instance_valid(prev):
				(prev as Tween).kill()
			btn.remove_meta("_pulse_tween")
		btn.scale = Vector2.ONE
		btn.modulate = Color.WHITE


static func get_orb_diameter(base_diameter: float = 60.0) -> float:
	var safe_base: float = _finite_float(base_diameter, 60.0)
	var lm: Node = _get_layout_manager()
	if lm != null and lm.has_method("is_narrow_phone") and bool(lm.call("is_narrow_phone")):
		return clampf(safe_base * 0.80, 46.0, 52.0)
	return clampf(safe_base, 56.0, 62.0)


static func set_orb_cooldown(btn: Button, remaining_sec: float) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var safe_sec: float = clampf(_finite_float(remaining_sec, 0.0), 0.0, 99999.0)
	var cd_active: bool = safe_sec > 0.05
	var display_sec: int = int(ceilf(safe_sec)) if cd_active else 0
	var has_prev_active: bool = btn.has_meta("_last_cd_active")
	var prev_active: bool = bool(btn.get_meta("_last_cd_active")) if has_prev_active else false
	var prev_sec: int = int(btn.get_meta("_last_cd_sec")) if btn.has_meta("_last_cd_sec") else -1
	if has_prev_active and prev_active == cd_active and prev_sec == display_sec:
		return
	btn.set_meta("_last_cd_active", cd_active)
	btn.set_meta("_last_cd_sec", display_sec)

	var cd_overlay: Control = btn.get_node_or_null("CooldownOverlay") as Control
	var cd_lbl: Label = btn.get_node_or_null("CooldownLabel") as Label
	if not has_prev_active or prev_active != cd_active:
		btn.disabled = cd_active
		var icon_node: CanvasItem = btn.get_node_or_null("OrbIcon") as CanvasItem
		if icon_node != null:
			icon_node.modulate = Color(0.65, 0.72, 0.80, 0.52) if cd_active else Color.WHITE
		if cd_active:
			if cd_overlay == null:
				var raw_diam: float = float(btn.get_meta("_orb_diameter")) if btn.has_meta("_orb_diameter") else btn.custom_minimum_size.x
				var diam: float = maxf(48.0, _finite_float(raw_diam, 48.0))
				var panel_ov: Panel = Panel.new()
				panel_ov.name = "CooldownOverlay"
				panel_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
				panel_ov.set_anchors_preset(Control.PRESET_FULL_RECT)
				var ov_sb: StyleBoxFlat = StyleBoxFlat.new()
				ov_sb.bg_color = Color(0.024, 0.077, 0.092, 0.60)
				ov_sb.border_blend = true
				ov_sb.set_corner_radius_all(int(round(diam * 0.5)))
				ov_sb.corner_detail = 12
				ov_sb.anti_aliasing = true
				ov_sb.anti_aliasing_size = 1.2
				panel_ov.add_theme_stylebox_override("panel", ov_sb)
				btn.add_child(panel_ov)
				cd_overlay = panel_ov
			cd_overlay.visible = true
			if cd_lbl == null:
				var lbl: Label = Label.new()
				lbl.name = "CooldownLabel"
				lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
				lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				lbl.add_theme_font_override("font", get_ui_font(800))
				lbl.add_theme_font_size_override("font_size", 17)
				lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84, 1.0))
				lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.12, 0.96))
				lbl.add_theme_constant_override("outline_size", 4)
				btn.add_child(lbl)
				cd_lbl = lbl
			cd_lbl.visible = true
		else:
			if cd_overlay != null:
				cd_overlay.visible = false
			if cd_lbl != null:
				cd_lbl.visible = false

	if cd_active and cd_lbl != null:
		cd_lbl.text = "%d" % display_sec


static func set_orb_active(btn: Button, active: bool, active_accent: Color = ACCENT_AMBER) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var safe_accent: Color = _sanitize_color(active_accent, ACCENT_AMBER)
	var has_prev_active: bool = btn.has_meta("_last_active_state")
	var has_prev_accent: bool = btn.has_meta("_last_active_accent")
	if has_prev_active and has_prev_accent:
		var prev_active: bool = bool(btn.get_meta("_last_active_state"))
		var prev_accent: Variant = btn.get_meta("_last_active_accent")
		if prev_active == active and prev_accent is Color and (prev_accent as Color).is_equal_approx(safe_accent):
			return
	btn.set_meta("_last_active_state", active)
	btn.set_meta("_last_active_accent", safe_accent)

	var ring: Panel = btn.get_node_or_null("ActiveRing") as Panel
	if active:
		if ring == null:
			var raw_diam: float = float(btn.get_meta("_orb_diameter")) if btn.has_meta("_orb_diameter") else btn.custom_minimum_size.x
			var diam: float = maxf(48.0, _finite_float(raw_diam, 48.0))
			ring = Panel.new()
			ring.name = "ActiveRing"
			ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ring.show_behind_parent = true
			ring.set_anchors_preset(Control.PRESET_FULL_RECT)
			ring.offset_left = -3.0
			ring.offset_top = -3.0
			ring.offset_right = 3.0
			ring.offset_bottom = 3.0
			var ring_sb: StyleBoxFlat = StyleBoxFlat.new()
			ring_sb.draw_center = false
			ring_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
			ring_sb.border_color = Color(safe_accent.r, safe_accent.g, safe_accent.b, 0.96)
			ring_sb.set_border_width_all(3)
			ring_sb.border_blend = true
			_apply_drop_shape(ring_sb, int(round(diam * 0.5)) + 3)
			ring_sb.corner_detail = 14
			ring_sb.anti_aliasing = true
			ring_sb.anti_aliasing_size = 1.2
			ring_sb.shadow_color = Color(safe_accent.r, safe_accent.g, safe_accent.b, 0.52)
			ring_sb.shadow_size = 8
			ring.add_theme_stylebox_override("panel", ring_sb)
			btn.add_child(ring)
		else:
			var existing_sb: StyleBoxFlat = ring.get_theme_stylebox("panel") as StyleBoxFlat
			if existing_sb != null:
				existing_sb.border_color = Color(safe_accent.r, safe_accent.g, safe_accent.b, 0.96)
				existing_sb.shadow_color = Color(safe_accent.r, safe_accent.g, safe_accent.b, 0.58)
		ring.visible = true
	elif ring != null:
		ring.visible = false


static func make_thumb_arc_dock(orbs: Array[Button], radius: float = 132.0, start_deg: float = -175.0, end_deg: float = -92.0) -> Control:
	var dock: Control = Control.new()
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	dock.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.clip_contents = false

	var valid_orbs: Array[Button] = []
	for orb: Button in orbs:
		if orb != null and is_instance_valid(orb):
			valid_orbs.append(orb)
	var n: int = valid_orbs.size()
	if n == 0:
		return dock

	var safe_radius: float = maxf(0.0, _finite_float(radius, 132.0))
	var safe_start_deg: float = _finite_float(start_deg, -175.0)
	var safe_end_deg: float = _finite_float(end_deg, -92.0)
	if not is_finite(safe_end_deg - safe_start_deg):
		safe_start_deg = -175.0
		safe_end_deg = -92.0

	var lm: Node = _get_layout_manager()
	var is_narrow: bool = lm != null and lm.has_method("is_narrow_phone") and bool(lm.call("is_narrow_phone"))

	var max_orb_d: float = get_orb_diameter(60.0)
	for orb: Button in valid_orbs:
		var ox: float = maxf(0.0, _finite_float(orb.custom_minimum_size.x, 0.0))
		var os: float = maxf(0.0, _finite_float(orb.size.x, 0.0))
		max_orb_d = maxf(max_orb_d, maxf(ox, os))

	var min_chord: float = max_orb_d + 6.0
	var base_r: float = minf(safe_radius, 114.0) if is_narrow else safe_radius
	var span_rad: float = maxf(0.25, absf(deg_to_rad(safe_end_deg - safe_start_deg)))

	var placements: Array[Dictionary] = []
	var outer_r: float = base_r

	if n <= 4:
		var r_single: float = base_r
		if n >= 2:
			var step_rad: float = span_rad / float(n - 1)
			var req_r: float = min_chord / maxf(0.05, 2.0 * sin(step_rad * 0.5))
			r_single = maxf(base_r, req_r)
		else:
			r_single = minf(base_r, 96.0)
		outer_r = r_single
		for i: int in range(n):
			var t: float = 0.5 if n == 1 else float(i) / float(n - 1)
			var ang: float = deg_to_rad(lerpf(safe_start_deg, safe_end_deg, t))
			placements.append({"orb": valid_orbs[i], "r": r_single, "ang": ang})
	else:
		var inner_count: int = mini(4, int(n / 2))
		var outer_count: int = n - inner_count
		var inner_start: float = safe_start_deg + (6.0 if inner_count <= 3 else 0.0)
		var inner_end: float = safe_end_deg - (6.0 if inner_count <= 3 else 0.0)
		var inner_span: float = maxf(0.25, absf(deg_to_rad(inner_end - inner_start)))

		var req_inner: float = max_orb_d * 1.35
		if inner_count >= 2:
			var inner_step: float = inner_span / float(inner_count - 1)
			req_inner = min_chord / maxf(0.05, 2.0 * sin(inner_step * 0.5))
		var inner_base: float = 84.0 if is_narrow else safe_radius * 0.72
		var inner_r: float = maxf(inner_base, req_inner)

		var req_outer: float = inner_r + max_orb_d + 10.0
		if outer_count >= 2:
			var outer_step: float = span_rad / float(outer_count - 1)
			req_outer = maxf(req_outer, min_chord / maxf(0.05, 2.0 * sin(outer_step * 0.5)))
		outer_r = maxf(base_r, req_outer)

		for i: int in range(inner_count):
			var t_in: float = 0.5 if inner_count == 1 else float(i) / float(inner_count - 1)
			var ang_in: float = deg_to_rad(lerpf(inner_start, inner_end, t_in))
			placements.append({"orb": valid_orbs[i], "r": inner_r, "ang": ang_in})
		for j: int in range(outer_count):
			var t_out: float = 0.5 if outer_count == 1 else float(j) / float(outer_count - 1)
			var ang_out: float = deg_to_rad(lerpf(safe_start_deg, safe_end_deg, t_out))
			placements.append({"orb": valid_orbs[inner_count + j], "r": outer_r, "ang": ang_out})

	var dock_w: float = outer_r + max_orb_d + 12.0
	var dock_h: float = outer_r + max_orb_d + 12.0
	dock.custom_minimum_size = Vector2(dock_w, dock_h)
	dock.size = Vector2(dock_w, dock_h)

	var origin: Vector2 = Vector2(dock_w - max_orb_d * 0.5 - 6.0, dock_h - max_orb_d * 0.5 - 6.0)
	for p: Dictionary in placements:
		var orb: Button = p["orb"] as Button
		if orb == null or not is_instance_valid(orb):
			continue
		orb.mouse_filter = Control.MOUSE_FILTER_STOP
		var orb_w: float = maxf(_finite_float(orb.custom_minimum_size.x, 0.0), _finite_float(orb.size.x, 0.0))
		var orb_h: float = maxf(_finite_float(orb.custom_minimum_size.y, 0.0), _finite_float(orb.size.y, 0.0))
		if orb_w <= 0.0:
			orb_w = max_orb_d
		if orb_h <= 0.0:
			orb_h = max_orb_d
		var r_val: float = float(p["r"])
		var ang_val: float = float(p["ang"])
		var center: Vector2 = origin + Vector2(cos(ang_val), sin(ang_val)) * r_val
		orb.position = center - Vector2(orb_w * 0.5, orb_h * 0.5)
		dock.add_child(orb)

	return dock


static func clamp_modal_card(card: Control, desired_size: Vector2, pad: float = 20.0) -> void:
	if card == null or not is_instance_valid(card):
		return
	var safe_pad: float = maxf(0.0, _finite_float(pad, 20.0))
	var safe_desired: Vector2 = Vector2(
		maxf(0.0, _finite_float(desired_size.x, 0.0)),
		maxf(0.0, _finite_float(desired_size.y, 0.0))
	)
	var clamped: Vector2 = safe_desired
	var lm: Node = _get_layout_manager()
	if lm != null and lm.has_method("get_safe_modal_size"):
		var lm_res: Variant = lm.call("get_safe_modal_size", safe_desired, safe_pad)
		if lm_res is Vector2:
			var v: Vector2 = lm_res as Vector2
			if v.is_finite():
				clamped = Vector2(maxf(0.0, v.x), maxf(0.0, v.y))
	else:
		var vp_size: Vector2 = Vector2(1280.0, 720.0)
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree:
			var root: Window = (ml as SceneTree).root
			if root != null and is_instance_valid(root):
				var rsize: Vector2 = root.get_visible_rect().size
				if rsize.is_finite() and rsize.x > 1.0 and rsize.y > 1.0:
					vp_size = rsize
		clamped = Vector2(
			minf(safe_desired.x, maxf(160.0, vp_size.x - safe_pad * 2.0)),
			minf(safe_desired.y, maxf(160.0, vp_size.y - safe_pad * 2.0))
		)
	card.custom_minimum_size = clamped
	if clamped.y > 0.0:
		card.size = clamped
	else:
		card.size.x = clamped.x


static func make_round_button(text: String, accent: Color = ACCENT_CYAN, diameter: float = 54.0, icon_name: String = "") -> Button:
	var safe_diameter: float = maxf(16.0, _finite_float(diameter, 54.0))
	var btn: Button = make_button(text, accent, Vector2(safe_diameter, safe_diameter), icon_name)
	var r: int = maxi(1, int(safe_diameter * 0.5))
	var hover_sb: StyleBoxFlat = null
	for st_name: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		if st_name == "focus" and hover_sb != null:
			btn.add_theme_stylebox_override("focus", hover_sb)
			continue
		var base_sb: StyleBoxFlat = btn.get_theme_stylebox(st_name) as StyleBoxFlat
		if base_sb == null:
			continue
		var sb: StyleBoxFlat = base_sb.duplicate()
		sb.set_corner_radius_all(r)
		sb.corner_detail = 16
		sb.border_blend = true
		sb.anti_aliasing = true
		sb.anti_aliasing_size = 1.2
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		btn.add_theme_stylebox_override(st_name, sb)
		if st_name == "hover":
			hover_sb = sb
	return btn


static func make_pill_label(text: String, accent: Color = ACCENT_CYAN) -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	pc.add_theme_stylebox_override("panel", make_panel_style(BG_PANEL, accent, 18, 1))
	var lbl: Label = Label.new()
	lbl.name = "Label"
	lbl.text = text
	lbl.add_theme_font_override("font", get_ui_font(700))
	lbl.add_theme_color_override("font_color", TEXT_PRIMARY)
	lbl.add_theme_color_override("font_shadow_color", TEXT_SHADOW)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.add_theme_font_size_override("font_size", 14)
	pc.add_child(lbl)
	return pc
