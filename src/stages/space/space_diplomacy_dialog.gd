class_name SpaceDiplomacyDialog
extends Control

const SpaceCatalogScript = preload("res://src/stages/space/space_catalog.gd")
const SpaceRulesScript = preload("res://src/stages/space/space_rules.gd")
const AQUA_MINT_BORDER: Color = Color(0.36, 0.95, 0.88, 0.55)
const AQUA_MINT_DIVIDER: Color = Color(0.36, 0.95, 0.88, 0.30)
const AQUA_MINT_CARD_RIM: Color = Color(0.36, 0.95, 0.88, 0.34)

signal action_requested(action_id: String, payload: Dictionary)
signal closed()

var _panel: PanelContainer
var _center: CenterContainer
var _outer_vb: VBoxContainer
var _close_btn: Button
var _header_icon: TextureRect
var _title_lbl: Label
var _sub_lbl: Label
var _rel_lbl: Label
var _rel_icon: TextureRect
var _breakdown_lbl: Label
var _breakdown_box: VBoxContainer
var _body_box: BoxContainer
var _holo_panel: PanelContainer
var _holo_inner_box: BoxContainer
var _vp_frame: PanelContainer
var _vp_cont: SubViewportContainer
var _holo_vp: SubViewport
var _holo_root: Node3D
var _holo_captain: Node3D
var _holo_light: OmniLight3D
var _holo_spin: float = 0.0

var _tabs_flow: HFlowContainer = null
var _tab_dip_btn: Button
var _tab_mis_btn: Button
var _tab_rank_btn: Button
var _notice_lbl: Label = null
var _dip_box: VBoxContainer
var _mis_box: VBoxContainer
var _rank_box: VBoxContainer

var _active_tab: String = "diplomacy"
var _last_seed: int = -1
var _open_tween: Tween = null
var _dim_bg: ColorRect = null
var _scroll_area: ScrollContainer = null
var _holo_meta_vb: VBoxContainer = null
var _holo_ticks: Node3D = null
var _holo_back_halo: MeshInstance3D = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_dialog()
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_apply_responsive_layout()


func _exit_tree() -> void:
	_kill_open_tween()


func _kill_open_tween() -> void:
	if _open_tween != null and is_instance_valid(_open_tween):
		_open_tween.kill()
	_open_tween = null


static func _safe_int(val: Variant, fallback: int = 0) -> int:
	if val is bool:
		return 1 if val else 0
	if val is int:
		return int(val)
	if val is float:
		var f: float = float(val)
		if not is_finite(f):
			return fallback
		return int(roundf(clampf(f, -1000000000.0, 1000000000.0)))
	if val is String:
		var s: String = (val as String).strip_edges()
		if s.is_valid_int():
			return s.to_int()
		if s.is_valid_float():
			var sf: float = s.to_float()
			if is_finite(sf):
				return int(roundf(clampf(sf, -1000000000.0, 1000000000.0)))
	return fallback


static func _safe_float(val: Variant, fallback: float = 0.0) -> float:
	if val is float:
		var f: float = float(val)
		return f if is_finite(f) else fallback
	if val is int:
		return float(val)
	if val is String:
		var s: String = (val as String).strip_edges()
		if s.is_valid_float():
			var sf: float = s.to_float()
			if is_finite(sf):
				return sf
	return fallback


static func _safe_str(val: Variant, fallback: String = "") -> String:
	if val == null:
		return fallback
	return str(val)


static func _normalize_tab(tab: String) -> String:
	var clean: String = tab.strip_edges()
	if clean == "missions" or clean == "rank":
		return clean
	return "diplomacy"


func _make_jewel_glass_style(bg: Color, rim: Color, radius: int = 20, border_w: int = 2, pad_h: int = 16, pad_v: int = 12) -> StyleBoxFlat:
	var sb: StyleBoxFlat = UITheme.make_panel_style(bg, rim, radius, border_w)
	sb.bg_color = bg
	var rim_a: float = clampf(rim.a, 0.24, 0.58) if rim.a < 0.85 else 0.56
	sb.border_color = Color(
		lerpf(rim.r, 0.36, 0.34),
		lerpf(rim.g, 0.95, 0.34),
		lerpf(rim.b, 0.88, 0.34),
		rim_a
	)
	sb.set_border_width_all(maxi(1, border_w))
	sb.border_blend = true
	UITheme._apply_drop_shape(sb, radius)
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	if radius >= 18:
		sb.shadow_color = Color(0.01, 0.06, 0.16, 0.48)
		sb.shadow_size = 16
		sb.shadow_offset = Vector2(0.0, 6.0)
	else:
		sb.shadow_color = Color(0.01, 0.05, 0.14, 0.28)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0.0, 2.0)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _attach_glass_sheen(panel: PanelContainer, corner_r: float, sheen_alpha: float = 0.055, rim_alpha: float = 0.28) -> void:
	if panel == null or not is_instance_valid(panel):
		return
	var sheen_sb: StyleBoxFlat = StyleBoxFlat.new()
	sheen_sb.bg_color = Color(0.68, 0.95, 1.0, sheen_alpha)
	var top_r: int = maxi(4, int(corner_r) - 2)
	sheen_sb.corner_radius_top_left = top_r
	sheen_sb.corner_radius_top_right = top_r
	sheen_sb.anti_aliasing = true
	sheen_sb.corner_detail = 10
	panel.draw.connect(func() -> void:
		if not is_instance_valid(panel):
			return
		var sz: Vector2 = panel.size
		if not is_finite(sz.x) or not is_finite(sz.y):
			return
		if sz.x <= corner_r * 2.0 + 6.0 or sz.y < 18.0:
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


func _process(delta: float) -> void:
	if not visible or not is_finite(delta) or delta <= 0.0:
		return
	if not is_finite(_holo_spin):
		_holo_spin = 0.0
	_holo_spin += delta
	if _holo_captain != null and is_instance_valid(_holo_captain):
		_holo_captain.rotation.y = sin(_holo_spin * 0.9) * 0.65
		_holo_captain.position.y = -0.35 + sin(_holo_spin * 2.4) * 0.05
	if _holo_light != null and is_instance_valid(_holo_light):
		_holo_light.light_energy = 0.82 + sin(_holo_spin * 5.0) * 0.14
	if _holo_ticks != null and is_instance_valid(_holo_ticks):
		_holo_ticks.rotation.y = wrapf(_holo_ticks.rotation.y - delta * 0.22, -PI, PI)
	if _holo_back_halo != null and is_instance_valid(_holo_back_halo):
		var bh_p: float = 1.0 + sin(_holo_spin * 1.8) * 0.025
		if is_finite(bh_p) and bh_p > 0.5:
			_holo_back_halo.scale = Vector3.ONE * bh_p


func _build_dialog() -> void:
	_dim_bg = ColorRect.new()
	_dim_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim_bg.color = Color(0.01, 0.04, 0.10, 0.76)
	add_child(_dim_bg)

	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_center)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _make_jewel_glass_style(Color(0.032, 0.121, 0.145, 0.89), AQUA_MINT_BORDER, 20, 2, 16, 12))
	_attach_glass_sheen(_panel, 20.0, 0.055, 0.28)
	UITheme.clamp_modal_card(_panel, Vector2(720.0, 490.0), 16.0)
	_center.add_child(_panel)

	_outer_vb = VBoxContainer.new()
	_outer_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outer_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_outer_vb.add_theme_constant_override("separation", 8)
	_panel.add_child(_outer_vb)

	# Header bar
	var header: HBoxContainer = HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 8)
	_outer_vb.add_child(header)

	_header_icon = TextureRect.new()
	_header_icon.name = "SpaceDiploHeaderIcon"
	_header_icon.texture = AssetLib.icon("galaxy", 24)
	_header_icon.custom_minimum_size = Vector2(24.0, 24.0)
	_header_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_header_icon)

	var title_col: VBoxContainer = VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 1)
	header.add_child(title_col)

	_title_lbl = Label.new()
	_title_lbl.text = "Galaktische Kommunikation"
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	_title_lbl.add_theme_font_size_override("font_size", 19)
	_title_lbl.add_theme_color_override("font_color", UITheme.ACCENT_CYAN)
	_title_lbl.add_theme_color_override("font_outline_color", Color(0.008, 0.066, 0.079, 0.8))
	_title_lbl.add_theme_constant_override("outline_size", 2)
	title_col.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.text = "Hologramm-Verbindung aktiv"
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_sub_lbl.add_theme_font_size_override("font_size", 12)
	_sub_lbl.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	title_col.add_child(_sub_lbl)

	_close_btn = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	_close_btn.tooltip_text = "Schließen"
	_close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close_btn.pressed.connect(_on_close)
	header.add_child(_close_btn)

	# Bioluminescent Aqua-Mint hairline divider
	var div: ColorRect = ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 2.0)
	div.color = AQUA_MINT_DIVIDER
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outer_vb.add_child(div)

	# Tab selector (wraps cleanly on narrow phones)
	_tabs_flow = HFlowContainer.new()
	_tabs_flow.add_theme_constant_override("h_separation", 6)
	_tabs_flow.add_theme_constant_override("v_separation", 6)
	_outer_vb.add_child(_tabs_flow)

	_tab_dip_btn = UITheme.make_secondary_button("Diplomatie", Vector2(106.0, 38.0), "diplomacy")
	_tab_dip_btn.pressed.connect(func() -> void: _switch_tab("diplomacy"))
	_tabs_flow.add_child(_tab_dip_btn)

	_tab_mis_btn = UITheme.make_secondary_button("Missionen", Vector2(106.0, 38.0), "radar")
	_tab_mis_btn.pressed.connect(func() -> void: _switch_tab("missions"))
	_tabs_flow.add_child(_tab_mis_btn)

	_tab_rank_btn = UITheme.make_secondary_button("Rang & Orden", Vector2(130.0, 38.0), "star")
	_tab_rank_btn.pressed.connect(func() -> void: _switch_tab("rank"))
	_tabs_flow.add_child(_tab_rank_btn)

	_notice_lbl = Label.new()
	_notice_lbl.name = "DialogNoticeLabel"
	_notice_lbl.visible = false
	_notice_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_notice_lbl.add_theme_font_size_override("font_size", 12)
	_notice_lbl.add_theme_color_override("font_color", UITheme.ACCENT_AMBER)
	_outer_vb.add_child(_notice_lbl)

	# Main split: Hologram left/top + Scrollable Tab Content right/bottom
	_body_box = BoxContainer.new()
	_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_box.add_theme_constant_override("separation", 10)
	_outer_vb.add_child(_body_box)

	# Hologram Frame
	_holo_panel = PanelContainer.new()
	_holo_panel.custom_minimum_size = Vector2(204.0, 260.0)
	_holo_panel.add_theme_stylebox_override("panel", _make_jewel_glass_style(Color(0.024, 0.110, 0.132, 0.86), Color(0.36, 0.95, 0.88, 0.38), 16, 1, 10, 10))
	_body_box.add_child(_holo_panel)

	_holo_inner_box = BoxContainer.new()
	_holo_inner_box.vertical = true
	_holo_inner_box.add_theme_constant_override("separation", 6)
	_holo_panel.add_child(_holo_inner_box)

	_vp_frame = PanelContainer.new()
	_vp_frame.custom_minimum_size = Vector2(176.0, 172.0)
	var vp_back_sb: StyleBoxFlat = StyleBoxFlat.new()
	vp_back_sb.bg_color = Color(0.016, 0.077, 0.092, 0.96)
	UITheme._apply_drop_shape(vp_back_sb, 12)
	vp_back_sb.corner_detail = 12
	vp_back_sb.anti_aliasing = true
	vp_back_sb.anti_aliasing_size = 1.2
	vp_back_sb.content_margin_left = 0
	vp_back_sb.content_margin_right = 0
	vp_back_sb.content_margin_top = 0
	vp_back_sb.content_margin_bottom = 0
	_vp_frame.add_theme_stylebox_override("panel", vp_back_sb)
	_holo_inner_box.add_child(_vp_frame)

	_vp_cont = SubViewportContainer.new()
	_vp_cont.custom_minimum_size = Vector2(176.0, 172.0)
	_vp_cont.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vp_cont.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vp_cont.stretch = true
	var vp_shader: Shader = Shader.new()
	vp_shader.code = """shader_type canvas_item;
uniform float radius_px = 12.0;
uniform vec2 rect_size = vec2(180.0, 176.0);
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
	vp_mat.set_shader_parameter("rect_size", Vector2(180.0, 176.0))
	_vp_cont.material = vp_mat
	_vp_cont.resized.connect(_update_vp_shader_size)
	_vp_frame.add_child(_vp_cont)

	var vp_rim: Panel = Panel.new()
	vp_rim.name = "PortraitRim"
	vp_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp_rim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vp_rim.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vp_rim_sb: StyleBoxFlat = StyleBoxFlat.new()
	vp_rim_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	vp_rim_sb.border_color = Color(0.46, 0.88, 1.0, 0.42)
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

	_holo_vp = SubViewport.new()
	_holo_vp.own_world_3d = true
	_holo_vp.transparent_bg = false
	_holo_vp.msaa_3d = Viewport.MSAA_4X
	_holo_vp.size = Vector2i(220, 220)
	_holo_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_vp_cont.add_child(_holo_vp)

	_holo_root = Node3D.new()
	_holo_vp.add_child(_holo_root)

	# Clean deep-ocean hologram environment backdrop (prevents black garbage on mobile GPU drivers)
	var holo_env_node: WorldEnvironment = WorldEnvironment.new()
	var holo_env: Environment = Environment.new()
	holo_env.background_mode = Environment.BG_COLOR
	holo_env.background_color = Color(0.02, 0.07, 0.14, 1.0)
	holo_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	holo_env.ambient_light_color = Color(0.32, 0.62, 0.78)
	holo_env.ambient_light_energy = 0.62
	holo_env_node.environment = holo_env
	_holo_root.add_child(holo_env_node)

	var hcam: Camera3D = Camera3D.new()
	hcam.fov = 38.0
	_holo_root.add_child(hcam)
	hcam.look_at_from_position(Vector3(0.0, 1.05, 3.25), Vector3(0.0, 0.65, 0.0))
	hcam.current = true

	var hkey: DirectionalLight3D = DirectionalLight3D.new()
	hkey.light_color = Color(0.82, 0.94, 1.0)
	hkey.light_energy = 1.18
	hkey.rotation_degrees = Vector3(-25.0, 35.0, 0.0)
	_holo_root.add_child(hkey)

	var hrim: DirectionalLight3D = DirectionalLight3D.new()
	hrim.name = "DiploCommsRimLight"
	hrim.light_color = Color(0.42, 0.90, 1.0)
	hrim.light_energy = 0.62
	hrim.rotation_degrees = Vector3(-16.0, -145.0, 0.0)
	_holo_root.add_child(hrim)

	_holo_light = OmniLight3D.new()
	_holo_light.light_color = Color(0.18, 0.68, 0.84)
	_holo_light.light_energy = 0.82
	_holo_light.omni_range = 4.5
	_holo_light.position = Vector3(0.0, 0.35, 1.4)
	_holo_root.add_child(_holo_light)

	# Creation Lab Comms Hologram Turntable (matches UnifiedEditor & GloopediaModal)
	var pad_mat: StandardMaterial3D = StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.07, 0.16, 0.26, 0.88)
	pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pad_mat.roughness = 0.34
	pad_mat.metallic = 0.26
	pad_mat.emission_enabled = true
	pad_mat.emission = Color(0.06, 0.28, 0.40)
	pad_mat.emission_energy_multiplier = 0.24
	var pad: MeshInstance3D = MeshInstance3D.new()
	pad.name = "DiploTurntableDisc"
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.92
	cyl.bottom_radius = 1.02
	cyl.height = 0.08
	cyl.radial_segments = 36
	pad.mesh = cyl
	pad.material_override = pad_mat
	pad.position = Vector3(0.0, -0.40, 0.0)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo_root.add_child(pad)

	var rim_mat: StandardMaterial3D = StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.36, 0.94, 0.96, 0.92)
	rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rim_mat.roughness = 0.22
	rim_mat.emission_enabled = true
	rim_mat.emission = Color(0.34, 0.92, 0.96)
	rim_mat.emission_energy_multiplier = 0.95
	var pad_rim: MeshInstance3D = MeshInstance3D.new()
	pad_rim.name = "DiploTurntableOuterRing"
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.88
	torus.outer_radius = 0.94
	torus.rings = 36
	torus.ring_segments = 12
	pad_rim.mesh = torus
	pad_rim.material_override = rim_mat
	pad_rim.scale = Vector3(1.0, 0.32, 1.0)
	pad_rim.position = Vector3(0.0, -0.355, 0.0)
	pad_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo_root.add_child(pad_rim)

	var inner_mat: StandardMaterial3D = StandardMaterial3D.new()
	inner_mat.albedo_color = Color(0.32, 0.88, 0.84, 0.86)
	inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inner_mat.roughness = 0.26
	inner_mat.emission_enabled = true
	inner_mat.emission = Color(0.28, 0.84, 0.80)
	inner_mat.emission_energy_multiplier = 0.68
	var pad_inner: MeshInstance3D = MeshInstance3D.new()
	pad_inner.name = "DiploTurntableInnerRing"
	var inner_torus: TorusMesh = TorusMesh.new()
	inner_torus.inner_radius = 0.54
	inner_torus.outer_radius = 0.58
	inner_torus.rings = 28
	inner_torus.ring_segments = 10
	pad_inner.mesh = inner_torus
	pad_inner.material_override = inner_mat
	pad_inner.scale = Vector3(1.0, 0.30, 1.0)
	pad_inner.position = Vector3(0.0, -0.352, 0.0)
	pad_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo_root.add_child(pad_inner)

	_holo_ticks = Node3D.new()
	_holo_ticks.name = "DiploCompassTicks"
	_holo_ticks.position = Vector3(0.0, -0.348, 0.0)
	_holo_root.add_child(_holo_ticks)
	var d_tick_mesh: BoxMesh = BoxMesh.new()
	d_tick_mesh.size = Vector3(0.026, 0.010, 0.11)
	var d_tick_mat: StandardMaterial3D = StandardMaterial3D.new()
	d_tick_mat.albedo_color = Color(0.38, 0.96, 0.94, 0.48)
	d_tick_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d_tick_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d_tick_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	d_tick_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for ti: int in range(8):
		var ang: float = float(ti) * TAU / 8.0
		var tick_mi: MeshInstance3D = MeshInstance3D.new()
		tick_mi.name = "Tick_%d" % ti
		tick_mi.mesh = d_tick_mesh
		tick_mi.material_override = d_tick_mat
		tick_mi.position = Vector3(sin(ang) * 0.78, 0.0, cos(ang) * 0.78)
		tick_mi.rotation = Vector3(0.0, ang, 0.0)
		tick_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holo_ticks.add_child(tick_mi)

	var back_halo: MeshInstance3D = MeshInstance3D.new()
	back_halo.name = "DiploCommsBackHalo"
	var bh_torus: TorusMesh = TorusMesh.new()
	bh_torus.inner_radius = 0.92
	bh_torus.outer_radius = 0.96
	bh_torus.rings = 32
	bh_torus.ring_segments = 10
	back_halo.mesh = bh_torus
	var bh_mat: StandardMaterial3D = StandardMaterial3D.new()
	bh_mat.albedo_color = Color(0.28, 0.88, 0.98, 0.34)
	bh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bh_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bh_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	back_halo.material_override = bh_mat
	back_halo.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	back_halo.position = Vector3(0.0, 0.45, -0.82)
	back_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo_root.add_child(back_halo)
	_holo_back_halo = back_halo

	_holo_meta_vb = VBoxContainer.new()
	_holo_meta_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_holo_meta_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_holo_meta_vb.add_theme_constant_override("separation", 4)
	_holo_inner_box.add_child(_holo_meta_vb)

	var rel_row: HBoxContainer = HBoxContainer.new()
	rel_row.name = "RelationStatusRow"
	rel_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rel_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rel_row.add_theme_constant_override("separation", 5)
	rel_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holo_meta_vb.add_child(rel_row)

	_rel_icon = TextureRect.new()
	_rel_icon.name = "RelationStatusIcon"
	_rel_icon.texture = AssetLib.icon("diplomacy", 14)
	_rel_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_rel_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rel_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_rel_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rel_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rel_row.add_child(_rel_icon)

	_rel_lbl = Label.new()
	_rel_lbl.text = "Status: Neutral (50)"
	_rel_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rel_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rel_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_rel_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_rel_lbl.add_theme_font_size_override("font_size", 13)
	_rel_lbl.add_theme_color_override("font_color", UITheme.ACCENT_AMBER)
	rel_row.add_child(_rel_lbl)

	_breakdown_lbl = Label.new()
	_breakdown_lbl.visible = false
	_breakdown_lbl.text = ""
	_breakdown_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_breakdown_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_breakdown_lbl.add_theme_font_size_override("font_size", 12)
	_breakdown_lbl.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	_holo_meta_vb.add_child(_breakdown_lbl)

	_breakdown_box = VBoxContainer.new()
	_breakdown_box.name = "BreakdownRows"
	_breakdown_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_breakdown_box.add_theme_constant_override("separation", 3)
	_holo_meta_vb.add_child(_breakdown_box)

	# Scrollable tab panels
	_scroll_area = ScrollContainer.new()
	_scroll_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll_area.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body_box.add_child(_scroll_area)

	var space_scroll_pad: MarginContainer = MarginContainer.new()
	space_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space_scroll_pad.add_theme_constant_override("margin_left", 2)
	space_scroll_pad.add_theme_constant_override("margin_right", 8)
	space_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	_scroll_area.add_child(space_scroll_pad)

	var content_holder: VBoxContainer = VBoxContainer.new()
	content_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_holder.add_theme_constant_override("separation", 8)
	space_scroll_pad.add_child(content_holder)

	_dip_box = VBoxContainer.new()
	_dip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dip_box.add_theme_constant_override("separation", 8)
	content_holder.add_child(_dip_box)

	_mis_box = VBoxContainer.new()
	_mis_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mis_box.add_theme_constant_override("separation", 8)
	content_holder.add_child(_mis_box)

	_rank_box = VBoxContainer.new()
	_rank_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rank_box.add_theme_constant_override("separation", 8)
	content_holder.add_child(_rank_box)

	_switch_tab("diplomacy")


func _update_vp_shader_size() -> void:
	if _vp_cont == null or not is_instance_valid(_vp_cont):
		return
	var mat: Material = _vp_cont.material
	if mat is ShaderMaterial:
		var sm: ShaderMaterial = mat as ShaderMaterial
		var sz: Vector2 = _vp_cont.size
		if not is_finite(sz.x) or not is_finite(sz.y) or sz.x <= 1.0 or sz.y <= 1.0:
			sz = _vp_cont.custom_minimum_size
		if not is_finite(sz.x) or not is_finite(sz.y) or sz.x <= 1.0 or sz.y <= 1.0:
			sz = Vector2(176.0, 172.0)
		sm.set_shader_parameter("rect_size", sz)


func _on_layout_changed(_info: Dictionary) -> void:
	if not is_instance_valid(self) or is_queued_for_deletion() or not is_inside_tree():
		return
	_apply_responsive_layout()


func _apply_responsive_layout() -> void:
	if not is_instance_valid(self) or is_queued_for_deletion():
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _center != null and is_instance_valid(_center):
		_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stacked: bool = LayoutManager.is_narrow_phone() or LayoutManager.is_portrait
	if _panel != null and is_instance_valid(_panel):
		UITheme.clamp_modal_card(_panel, Vector2(720.0, 680.0 if stacked else 490.0), 16.0)
	var vp_h: float = LayoutManager.viewport_size.y
	if not is_finite(vp_h) or vp_h <= 1.0:
		vp_h = 720.0
	var short_land: bool = (not stacked) and (vp_h < 520.0)
	if _outer_vb != null and is_instance_valid(_outer_vb):
		_outer_vb.add_theme_constant_override("separation", 5 if short_land else 8)
	if _title_lbl != null and is_instance_valid(_title_lbl):
		_title_lbl.add_theme_font_size_override("font_size", 17 if stacked else 19)
	if _tabs_flow != null and is_instance_valid(_tabs_flow):
		_tabs_flow.add_theme_constant_override("h_separation", 4 if stacked else 6)
		_tabs_flow.add_theme_constant_override("v_separation", 4 if stacked else 6)
	var tab_pad_h: int = 6 if stacked else 14
	var tab_pad_v: int = 5 if (stacked or short_land) else 7
	var tab_font_sz: int = 12 if stacked else 15
	var tab_h_sep: int = 3 if stacked else 8
	var tab_icon_max: int = 14 if stacked else 24
	for tb: Button in [_tab_dip_btn, _tab_mis_btn, _tab_rank_btn]:
		if tb != null and is_instance_valid(tb):
			tb.add_theme_font_size_override("font_size", tab_font_sz)
			tb.add_theme_constant_override("h_separation", tab_h_sep)
			tb.add_theme_constant_override("icon_max_width", tab_icon_max)
			for st_name: String in ["normal", "hover", "pressed", "focus", "disabled"]:
				var st_sb: StyleBox = tb.get_theme_stylebox(st_name)
				if st_sb is StyleBoxFlat:
					var flat: StyleBoxFlat = st_sb as StyleBoxFlat
					flat.content_margin_left = tab_pad_h
					flat.content_margin_right = tab_pad_h
					flat.content_margin_top = tab_pad_v
					flat.content_margin_bottom = tab_pad_v
			var w: float = 122.0 if tb == _tab_rank_btn else 100.0
			if stacked:
				w = 88.0 if tb == _tab_rank_btn else 78.0
			tb.custom_minimum_size = Vector2(w, 32.0 if short_land else (34.0 if stacked else 38.0))
	if _body_box != null and is_instance_valid(_body_box):
		_body_box.vertical = stacked
	if _holo_inner_box != null and is_instance_valid(_holo_inner_box):
		_holo_inner_box.vertical = not stacked
		_holo_inner_box.add_theme_constant_override("separation", 8 if stacked else (3 if short_land else 6))
	if _holo_panel != null and is_instance_valid(_holo_panel):
		if stacked:
			_holo_panel.custom_minimum_size = Vector2(0.0, 122.0)
		elif short_land:
			_holo_panel.custom_minimum_size = Vector2(172.0, 174.0)
		else:
			_holo_panel.custom_minimum_size = Vector2(210.0, 264.0)
	var vp_sz: Vector2 = Vector2(180.0, 176.0)
	if stacked:
		vp_sz = Vector2(98.0, 98.0)
	elif short_land:
		vp_sz = Vector2(142.0, 110.0)
	if _vp_frame != null and is_instance_valid(_vp_frame):
		_vp_frame.custom_minimum_size = vp_sz
		_vp_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if stacked else Control.SIZE_EXPAND_FILL
		_vp_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER if stacked else Control.SIZE_FILL
	if _vp_cont != null and is_instance_valid(_vp_cont):
		_vp_cont.custom_minimum_size = vp_sz
	_update_vp_shader_size()
	if _scroll_area != null and is_instance_valid(_scroll_area):
		_scroll_area.custom_minimum_size = Vector2(0.0, 140.0) if stacked else Vector2.ZERO
	if _rel_lbl != null and is_instance_valid(_rel_lbl):
		_rel_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if stacked else HORIZONTAL_ALIGNMENT_CENTER
	if _center != null and is_instance_valid(_center):
		_center.queue_sort()
	call_deferred("_recenter_panel")
	call_deferred("_update_vp_shader_size")


func _recenter_panel() -> void:
	if not is_instance_valid(self) or is_queued_for_deletion() or not is_inside_tree():
		return
	if _center == null or not is_instance_valid(_center) or _panel == null or not is_instance_valid(_panel):
		return
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.queue_sort()
	var csize: Vector2 = _center.size
	if not is_finite(csize.x) or not is_finite(csize.y) or csize.x <= 1.0 or csize.y <= 1.0:
		csize = LayoutManager.viewport_size
	if not is_finite(csize.x) or not is_finite(csize.y) or csize.x <= 1.0 or csize.y <= 1.0:
		return
	var psize: Vector2 = _panel.size
	if not is_finite(psize.x) or not is_finite(psize.y):
		return
	_panel.position = (csize - psize) * 0.5
	_panel.pivot_offset = psize * 0.5


func open_with_state(state: Dictionary, initial_tab: String = "diplomacy") -> void:
	if not is_instance_valid(self) or is_queued_for_deletion():
		return
	_kill_open_tween()
	show_notice("")
	_apply_responsive_layout()
	_switch_tab(initial_tab)
	refresh_state(state)
	visible = true
	if _holo_vp != null and is_instance_valid(_holo_vp):
		_holo_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	if _panel != null and is_instance_valid(_panel) and is_inside_tree():
		_recenter_panel()
		_panel.scale = Vector2(0.90, 0.90)
		if _dim_bg != null and is_instance_valid(_dim_bg):
			_dim_bg.modulate.a = 0.0
		_panel.modulate.a = 0.0
		_open_tween = create_tween().set_parallel(true)
		_open_tween.tween_property(_panel, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_open_tween.tween_property(_panel, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if _dim_bg != null and is_instance_valid(_dim_bg):
			_open_tween.tween_property(_dim_bg, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	call_deferred("_recenter_panel")


func show_notice(msg: String, is_error: bool = true) -> void:
	if _notice_lbl == null or not is_instance_valid(_notice_lbl):
		return
	var clean: String = msg.strip_edges()
	_notice_lbl.text = clean
	_notice_lbl.visible = not clean.is_empty()
	_notice_lbl.add_theme_color_override("font_color", UITheme.ACCENT_AMBER if is_error else UITheme.ACCENT_GREEN)


func _set_header_icon(icon_name: String) -> void:
	if _header_icon == null or not is_instance_valid(_header_icon):
		return
	var tex: Texture2D = AssetLib.icon(icon_name, 24)
	_header_icon.texture = tex
	_header_icon.visible = (tex != null)


func _set_relation_icon(icon_name: String) -> void:
	if _rel_icon == null or not is_instance_valid(_rel_icon):
		return
	var tex: Texture2D = AssetLib.icon(icon_name, 14)
	_rel_icon.texture = tex
	_rel_icon.visible = (tex != null)


func refresh_state(state: Dictionary) -> void:
	if not is_instance_valid(self) or is_queued_for_deletion():
		return
	var empire_name: String = _safe_str(state.get("empire_name", "Unbesiedelt"), "Unbesiedelt").strip_edges()
	if empire_name.is_empty():
		empire_name = "Unbesiedelt"
	var rel: int = clampi(_safe_int(state.get("relation", 50), 50), 0, 100)
	var is_own: bool = bool(state.get("is_own", false))
	var is_uncolonized: bool = bool(state.get("is_uncolonized", false))
	var has_embassy: bool = bool(state.get("has_embassy", false))
	var gifts_given: int = maxi(0, _safe_int(state.get("gifts_given", 0), 0))
	var missions_done: int = maxi(0, _safe_int(state.get("empire_missions_done", 0), 0))
	var hostiles_penalty: int = maxi(0, _safe_int(state.get("conflict_penalty", 0), 0))
	var spice_cargo: int = maxi(0, _safe_int(state.get("spice_cargo", 0), 0))
	var colony_count: int = maxi(0, _safe_int(state.get("colony_count", 1), 1))
	var ally_count: int = maxi(0, _safe_int(state.get("ally_count", 0), 0))

	var prof: Dictionary = SpaceCatalogScript.get_empire_profile(empire_name)
	var captain_seed: int = maxi(0, _safe_int(prof.get("seed", 1101), 1101))
	var trait_str: String = _safe_str(prof.get("trait", "Treibgut"), "Treibgut").strip_edges()
	if trait_str.is_empty():
		trait_str = "Treibgut"
	var species_label: String = GameState.species_name.strip_edges()
	if species_label.is_empty():
		species_label = "Spezies"
	var sys_name: String = _safe_str(state.get("system_name", ""), "").strip_edges()

	if is_own:
		_set_header_icon("galaxy")
		_set_relation_icon("shield")
		if _title_lbl != null and is_instance_valid(_title_lbl):
			_title_lbl.text = "Heimat-Kommando: %s" % species_label
		if _sub_lbl != null and is_instance_valid(_sub_lbl):
			_sub_lbl.text = "Dein eigenes Sternenreich"
		if _rel_lbl != null and is_instance_valid(_rel_lbl):
			_rel_lbl.text = "Loyalität: 100%"
			_rel_lbl.add_theme_color_override("font_color", UITheme.ACCENT_GREEN)
		if _breakdown_lbl != null and is_instance_valid(_breakdown_lbl):
			var sw_txt: String = "Offline · Bots"
			var swm: Node = get_node_or_null("/root/SharedWorldManager")
			if swm != null and is_instance_valid(swm) and swm.has_method("get_status_badge"):
				var bd_v: Variant = swm.call("get_status_badge")
				if bd_v is Dictionary:
					sw_txt = str((bd_v as Dictionary).get("label", sw_txt))
			_breakdown_lbl.text = "Kolonien: %d\nVerbündete: %d\nWelt: %s" % [colony_count, ally_count, sw_txt]
			_set_breakdown_rows([
				["planet", "Kolonien: %d" % colony_count],
				["diplomacy", "Verbündete: %d" % ally_count],
				["galaxy", "Welt: %s" % sw_txt],
			])
		_rebuild_hologram(0, true)
	elif is_uncolonized:
		_set_header_icon("planet")
		_set_relation_icon("planet")
		if _title_lbl != null and is_instance_valid(_title_lbl):
			_title_lbl.text = "Unbesiedelter Sektor"
		if _sub_lbl != null and is_instance_valid(_sub_lbl):
			_sub_lbl.text = "Kein aktives Imperium im System"
		if _rel_lbl != null and is_instance_valid(_rel_lbl):
			_rel_lbl.text = "Status: Frei"
			_rel_lbl.add_theme_color_override("font_color", UITheme.ACCENT_CYAN)
		if _breakdown_lbl != null and is_instance_valid(_breakdown_lbl):
			_breakdown_lbl.text = "Nutze Kolonie-Paket oder Weckstein zur Besiedlung."
		_set_breakdown_rows([
			["planet", "Nutze Kolonie-Paket oder Weckstein zur Besiedlung."],
		])
		_rebuild_hologram(777, false)
	else:
		_set_header_icon("combat" if (rel <= 25 or empire_name == "Eisenschwarm") else ("diplomacy" if rel >= 70 else "ufo"))
		_set_relation_icon("combat" if (rel <= 25 or empire_name == "Eisenschwarm") else ("heart" if rel >= 70 else "diplomacy"))
		if _title_lbl != null and is_instance_valid(_title_lbl):
			_title_lbl.text = "%s (%s)" % [empire_name, trait_str]
		if _sub_lbl != null and is_instance_valid(_sub_lbl):
			_sub_lbl.text = "System: %s" % sys_name
		if _rel_lbl != null and is_instance_valid(_rel_lbl):
			_rel_lbl.text = "%s (%d/100)" % [SpaceCatalogScript.get_relation_label(rel), rel]
			_rel_lbl.add_theme_color_override("font_color", SpaceCatalogScript.get_relation_color(rel))
		var gift_rel_sum: int = SpaceRulesScript.gift_relation_total(gifts_given)
		var b_lines: Array[String] = [
			"Geschenke: +%d" % gift_rel_sum,
			"Missionen: +%d" % (missions_done * 18),
			"Botschaft: %s" % ("+25" if has_embassy else "Keine"),
		]
		var b_rows: Array = [
			["gold", "Geschenke: +%d" % gift_rel_sum],
			["radar", "Missionen: +%d" % (missions_done * 18)],
			["city", "Botschaft: %s" % ("+25" if has_embassy else "Keine")],
		]
		if hostiles_penalty > 0:
			b_lines.append("Konflikte: -%d" % hostiles_penalty)
			b_rows.append(["combat", "Konflikte: -%d" % hostiles_penalty])
		if _breakdown_lbl != null and is_instance_valid(_breakdown_lbl):
			_breakdown_lbl.text = "\n".join(b_lines)
		_set_breakdown_rows(b_rows)
		_rebuild_hologram(captain_seed, false)

	var cap_xp: int = maxi(0, _safe_int(state.get("captain_xp", 0), 0))
	var cur_rank: int = maxi(1, _safe_int(SpaceCatalogScript.get_rank_for_xp(cap_xp).get("rank", 1), 1))
	_rebuild_diplomacy_tab(empire_name, rel, is_own, is_uncolonized, has_embassy, spice_cargo, gifts_given, cur_rank)
	_rebuild_missions_tab(state)
	_rebuild_rank_tab(state)


func _set_breakdown_rows(rows: Array) -> void:
	if _breakdown_box == null or not is_instance_valid(_breakdown_box):
		return
	for ch: Node in _breakdown_box.get_children():
		_breakdown_box.remove_child(ch)
		ch.free()
	for idx: int in range(rows.size()):
		var pair: Array = rows[idx] as Array
		if pair.size() < 2:
			continue
		var ic_name: String = str(pair[0])
		var txt: String = str(pair[1])
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "BreakdownRow_%d" % idx
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 5)
		_breakdown_box.add_child(row)

		var ic: TextureRect = TextureRect.new()
		ic.name = "BreakdownIcon_%d" % idx
		ic.texture = AssetLib.icon(ic_name, 13)
		ic.custom_minimum_size = Vector2(13.0, 13.0)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)

		var lbl: Label = Label.new()
		lbl.text = txt
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
		row.add_child(lbl)


func _make_section_header(row_name: String, icon_name: String, icon_node_name: String, text: String, col: Color, font_px: int = 15) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = row_name
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 7)

	var ic: TextureRect = TextureRect.new()
	ic.name = icon_node_name
	ic.texture = AssetLib.icon(icon_name, 16)
	ic.custom_minimum_size = Vector2(16.0, 16.0)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)

	var lbl: Label = Label.new()
	lbl.text = text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	lbl.add_theme_font_size_override("font_size", font_px)
	lbl.add_theme_color_override("font_color", col)
	row.add_child(lbl)
	return row


func _rebuild_hologram(seed_val: int, use_player: bool) -> void:
	if _holo_root == null or not is_instance_valid(_holo_root):
		return
	var safe_seed: int = maxi(0, seed_val)
	var key_seed: int = -999 if use_player else safe_seed
	if _last_seed == key_seed and _holo_captain != null and is_instance_valid(_holo_captain):
		return
	_last_seed = key_seed
	if _holo_captain != null:
		if is_instance_valid(_holo_captain):
			_holo_captain.queue_free()
		_holo_captain = null
	var dna: Dictionary = GameState.active_creature_dna if (use_player and not GameState.active_creature_dna.is_empty()) else CreatureDNA.generate_random_species(safe_seed, "creature")
	var built: Node3D = PartMeshFactory.build_creature_actor(dna)
	if built == null or not is_instance_valid(built):
		return
	_holo_captain = built
	_holo_captain.position = Vector3(0.0, -0.35, 0.0)
	_holo_captain.scale = Vector3.ONE * 0.95
	_holo_root.add_child(_holo_captain)


func _rebuild_diplomacy_tab(empire_name: String, rel: int, is_own: bool, is_uncolonized: bool, has_embassy: bool, spice_cargo: int, gifts_given: int = 0, cur_rank: int = 1) -> void:
	if _dip_box == null or not is_instance_valid(_dip_box):
		return
	for c: Node in _dip_box.get_children():
		if is_instance_valid(c):
			c.queue_free()

	var safe_empire: String = empire_name.strip_edges()
	var safe_rel: int = clampi(rel, 0, 100)
	var safe_spice: int = maxi(0, spice_cargo)

	if is_own or is_uncolonized or safe_empire.is_empty() or safe_empire == "Unbesiedelt":
		var make_home_card := func(card_name: String, icon_name: String, title_txt: String, title_col: Color, body_txt: String, body_col: Color, body_sz: int) -> PanelContainer:
			var pc: PanelContainer = PanelContainer.new()
			pc.name = card_name
			pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.040, 0.132, 0.158, 0.78), Color(0.36, 0.90, 0.96, 0.28), 14, 1)
			sb.content_margin_left = 12
			sb.content_margin_right = 12
			sb.content_margin_top = 10
			sb.content_margin_bottom = 10
			pc.add_theme_stylebox_override("panel", sb)
			var vb: VBoxContainer = VBoxContainer.new()
			vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vb.add_theme_constant_override("separation", 5)
			pc.add_child(vb)
			var hb: HBoxContainer = HBoxContainer.new()
			hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hb.add_theme_constant_override("separation", 7)
			vb.add_child(hb)
			var ic_tex: Texture2D = AssetLib.icon(icon_name, 20)
			if ic_tex != null:
				var ic: TextureRect = TextureRect.new()
				ic.texture = ic_tex
				ic.custom_minimum_size = Vector2(20.0, 20.0)
				ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hb.add_child(ic)
			var tlbl: Label = Label.new()
			tlbl.text = title_txt
			tlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tlbl.add_theme_font_override("font", UITheme.get_display_font(650))
			tlbl.add_theme_font_size_override("font_size", 12)
			tlbl.add_theme_color_override("font_color", title_col)
			hb.add_child(tlbl)
			var blbl: Label = Label.new()
			blbl.text = body_txt
			blbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			blbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			blbl.add_theme_font_override("font", UITheme.get_ui_font(650))
			blbl.add_theme_font_size_override("font_size", body_sz)
			blbl.add_theme_color_override("font_color", body_col)
			vb.add_child(blbl)
			return pc

		var brief_card: PanelContainer = make_home_card.call(
			"HomeBriefCard",
			"galaxy",
			"KOMMANDOBRÜCKE",
			Color(0.36, 0.95, 0.88),
			"Fliege in ein fremdes Sternensystem, um mit Alien-Kapitänen zu verhandeln, Geschenke zu senden oder Bündnisse zu schließen.",
			UITheme.TEXT_PRIMARY,
			13
		) as PanelContainer
		_dip_box.add_child(brief_card)

		var arch_name: String = "Treibgut"
		var arch_power: String = "Quellschub"
		var arch_ic_name: String = "star"
		if GameState != null:
			var arch_info: Dictionary = GameState.get_archetype_info(GameState.get_current_archetype())
			arch_name = str(arch_info.get("name", "Treibgut"))
			arch_power = str(arch_info.get("superpower_name", "Quellschub"))
			arch_ic_name = str(arch_info.get("icon", "star")).strip_edges()
			if arch_ic_name.is_empty():
				arch_ic_name = "star"
		var arch_card: PanelContainer = make_home_card.call(
			"HomeArchCard",
			arch_ic_name,
			"STRÖMUNG · %s" % arch_name.to_upper(),
			Color(0.95, 0.82, 0.44),
			"Kraft: %s" % arch_power,
			UITheme.TEXT_PRIMARY,
			13
		) as PanelContainer
		_dip_box.add_child(arch_card)

		var cargo_card: PanelContainer = make_home_card.call(
			"HomeCargoCard",
			"gold",
			"GLIMMERSALZFRACHT · %d" % safe_spice,
			Color(0.54, 0.92, 1.0),
			"Verkaufe seltenes Glimmersalz (Rosa/Lila) auf fremden Welten für hohe Lumen-Erträge.",
			UITheme.TEXT_MUTED,
			12
		) as PanelContainer
		_dip_box.add_child(cargo_card)
		return

	var greet: Label = Label.new()
	greet.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if safe_empire == "Eisenschwarm":
		greet.text = "\"Euer Leuchten verglimmt. Am Kern der Galaxie duldet der Eisenschwarm kein Licht!\""
	elif safe_rel >= 80:
		greet.text = "\"Willkommen, treuer Verbündeter! Unsere Flotten und Handelswege stehen Euch offen.\""
	elif safe_rel >= 45:
		greet.text = "\"Seid gegrüßt, Reisender der Sterne. Handelt mit uns oder beweist Euch in Missionen.\""
	else:
		greet.text = "\"Eure Schiffe dringen in unseren Sektor ein. Zahlt Tribut oder rechnet mit Feuer!\""
	greet.add_theme_font_override("font", UITheme.get_ui_font(700))
	greet.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	_dip_box.add_child(greet)

	var actions: HFlowContainer = HFlowContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 8)
	_dip_box.add_child(actions)

	var btn_w_gift: float = 160.0 if (LayoutManager.is_narrow_phone() or LayoutManager.is_portrait) else 182.0
	var gift_cost_val: int = SpaceRulesScript.gift_cost(gifts_given)
	var gift_rel_val: int = SpaceRulesScript.gift_relation(gifts_given)
	var b_gift: Button = UITheme.make_button("Geschenk (-%d LM, +%d)" % [gift_cost_val, gift_rel_val], UITheme.ACCENT_GREEN, Vector2(btn_w_gift, 42.0), "charm")
	b_gift.pressed.connect(func() -> void:
		if is_instance_valid(self) and not safe_empire.is_empty():
			action_requested.emit("gift", {"empire": safe_empire})
	)
	actions.add_child(b_gift)

	var b_trade: Button = UITheme.make_button("Glimmersalz handeln (%d)" % safe_spice, UITheme.ACCENT_AMBER, Vector2(156.0, 42.0), "gold")
	b_trade.pressed.connect(func() -> void:
		if is_instance_valid(self) and not safe_empire.is_empty():
			action_requested.emit("trade", {"empire": safe_empire})
	)
	actions.add_child(b_trade)

	if not has_embassy:
		var emb_info: Dictionary = SpaceCatalogScript.get_tool("embassy")
		var emb_min_rank: int = maxi(1, int(emb_info.get("min_rank", 3)))
		var b_emb: Button = UITheme.make_button("Botschaft (-1200 LM, +25)", UITheme.ACCENT_CYAN, Vector2(btn_w_gift + 6.0, 42.0), "city")
		if cur_rank < emb_min_rank:
			b_emb.tooltip_text = "Benötigt Kapitäns-Rang %d" % emb_min_rank
		b_emb.pressed.connect(func() -> void:
			if is_instance_valid(self) and not safe_empire.is_empty():
				action_requested.emit("embassy", {"empire": safe_empire})
		)
		actions.add_child(b_emb)

	if safe_rel >= SpaceRulesScript.ALLY_ACTION_MIN_REL and safe_rel < SpaceRulesScript.ALLY_RELATION:
		var b_ally: Button = UITheme.make_button("Bündnis schließen!", UITheme.ACCENT_GREEN, Vector2(160.0, 42.0), "diplomacy")
		b_ally.pressed.connect(func() -> void:
			if is_instance_valid(self) and not safe_empire.is_empty():
				action_requested.emit("ally", {"empire": safe_empire})
		)
		actions.add_child(b_ally)

	if safe_rel < 25:
		var b_peace: Button = UITheme.make_button("Frieden (-1000 LM)", UITheme.ACCENT_BLUE, Vector2(156.0, 42.0), "shield")
		b_peace.pressed.connect(func() -> void:
			if is_instance_valid(self) and not safe_empire.is_empty():
				action_requested.emit("peace", {"empire": safe_empire})
		)
		actions.add_child(b_peace)
	else:
		var b_war: Button = UITheme.make_button("Krieg erklären", UITheme.ACCENT_RED, Vector2(142.0, 42.0), "combat")
		b_war.pressed.connect(func() -> void:
			if is_instance_valid(self) and not safe_empire.is_empty():
				action_requested.emit("war", {"empire": safe_empire})
		)
		actions.add_child(b_war)


static func _mission_icon_for_type(m_type: String) -> String:
	match m_type:
		"spice_delivery":
			return "gold"
		"defend_colony":
			return "combat"
		"terraform_planet":
			return "leaf"
		"visit_systems":
			return "galaxy"
		"colonize":
			return "city"
		"ally_empire":
			return "diplomacy"
		_:
			return "star"


func _rebuild_missions_tab(state: Dictionary) -> void:
	if _mis_box == null or not is_instance_valid(_mis_box):
		return
	for c: Node in _mis_box.get_children():
		if is_instance_valid(c):
			c.queue_free()

	var active_m_raw: Variant = state.get("active_mission", {})
	var active_m: Dictionary = active_m_raw if active_m_raw is Dictionary else {}
	if not active_m.is_empty():
		var card: PanelContainer = PanelContainer.new()
		card.name = "ActiveMissionCard"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_jewel_glass_style(Color(0.048, 0.154, 0.185, 0.84), Color(UITheme.ACCENT_AMBER.r, UITheme.ACCENT_AMBER.g, UITheme.ACCENT_AMBER.b, 0.48), 14, 2, 12, 10))
		_mis_box.add_child(card)
		var cv: VBoxContainer = VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var m_title: String = _safe_str(active_m.get("title", ""), "Mission")
		var m_desc: String = _safe_str(active_m.get("desc", ""), "")
		var m_prog: int = maxi(0, _safe_int(active_m.get("progress", 0), 0))
		var m_target: int = maxi(1, _safe_int(active_m.get("target", 1), 1))
		var m_reward_sb: int = maxi(0, _safe_int(active_m.get("reward_sb", 1000), 1000))
		var m_reward_xp: int = maxi(0, _safe_int(active_m.get("reward_xp", 120), 120))
		var display_prog: int = mini(m_prog, m_target)
		var done_ready: bool = m_prog >= m_target

		var title_row: HBoxContainer = HBoxContainer.new()
		title_row.name = "ActiveMissionHeader"
		title_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_row.add_theme_constant_override("separation", 7)
		cv.add_child(title_row)

		var m_ic_name: String = _safe_str(active_m.get("icon", ""), "")
		if m_ic_name.is_empty():
			m_ic_name = _mission_icon_for_type(_safe_str(active_m.get("type", ""), ""))
		var m_ic_tex: Texture2D = AssetLib.icon(m_ic_name, 20)
		if m_ic_tex != null:
			var m_ic: TextureRect = TextureRect.new()
			m_ic.texture = m_ic_tex
			m_ic.custom_minimum_size = Vector2(20.0, 20.0)
			m_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			m_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			m_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			m_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			title_row.add_child(m_ic)

		var ml: Label = Label.new()
		ml.text = "Aktive Mission: %s" % m_title
		ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ml.add_theme_font_override("font", UITheme.get_display_font(650))
		ml.add_theme_font_size_override("font_size", 15)
		ml.add_theme_color_override("font_color", UITheme.ACCENT_AMBER)
		title_row.add_child(ml)

		var prog_lbl: Label = Label.new()
		prog_lbl.text = "%d / %d" % [display_prog, m_target]
		prog_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		prog_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
		prog_lbl.add_theme_font_size_override("font_size", 13)
		prog_lbl.add_theme_color_override("font_color", UITheme.ACCENT_GREEN if done_ready else Color(0.36, 0.95, 0.88))
		title_row.add_child(prog_lbl)

		var m_bar: ProgressBar = ProgressBar.new()
		m_bar.name = "ActiveMissionBar"
		m_bar.custom_minimum_size = Vector2(0.0, 10.0)
		m_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m_bar.show_percentage = false
		m_bar.min_value = 0.0
		m_bar.max_value = 100.0
		m_bar.value = clampf(float(display_prog) / float(m_target) * 100.0, 0.0, 100.0)
		var mb_bg: StyleBoxFlat = StyleBoxFlat.new()
		mb_bg.bg_color = Color(0.024, 0.088, 0.106, 0.90)
		mb_bg.set_corner_radius_all(5)
		var mb_fill: StyleBoxFlat = StyleBoxFlat.new()
		mb_fill.bg_color = UITheme.ACCENT_GREEN if done_ready else Color(0.24, 0.88, 0.80, 0.95)
		mb_fill.set_corner_radius_all(5)
		m_bar.add_theme_stylebox_override("background", mb_bg)
		m_bar.add_theme_stylebox_override("fill", mb_fill)
		cv.add_child(m_bar)

		var md: Label = Label.new()
		md.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var m_giver: String = _safe_str(active_m.get("giver", ""), "").strip_edges()
		var giver_line: String = ("\nAuftraggeber: %s" % m_giver) if not m_giver.is_empty() else ""
		md.text = "%s%s\nBelohnung: +%d LM & +%d XP" % [
			m_desc,
			giver_line,
			m_reward_sb,
			m_reward_xp,
		]
		md.add_theme_font_override("font", UITheme.get_ui_font(700))
		md.add_theme_font_size_override("font_size", 12)
		md.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
		cv.add_child(md)

		var row: HFlowContainer = HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 6)
		cv.add_child(row)

		if done_ready:
			var b_claim: Button = UITheme.make_button("Belohnung abholen!", UITheme.ACCENT_GREEN, Vector2(182.0, 42.0), "check")
			b_claim.pressed.connect(func() -> void:
				if is_instance_valid(self) and done_ready:
					action_requested.emit("claim_mission", {})
			)
			row.add_child(b_claim)

		var b_cancel: Button = UITheme.make_button("Abbrechen", UITheme.ACCENT_RED, Vector2(124.0, 42.0), "close")
		b_cancel.pressed.connect(func() -> void:
			if is_instance_valid(self):
				action_requested.emit("cancel_mission", {})
		)
		row.add_child(b_cancel)
		return

	var offers_raw: Variant = state.get("offers", [])
	var offers: Array[Dictionary] = []
	if offers_raw is Array:
		for item: Variant in (offers_raw as Array):
			if item is Dictionary:
				offers.append(item as Dictionary)

	if offers.is_empty():
		var none_lbl: Label = Label.new()
		none_lbl.name = "NoOffersLabel"
		none_lbl.text = "Hier braucht gerade niemand Hilfe."
		none_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		none_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		none_lbl.add_theme_font_size_override("font_size", 13)
		none_lbl.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
		_mis_box.add_child(none_lbl)
		return

	_mis_box.add_child(_make_section_header(
		"MissionsSectionHeader", "radar", "MissionsSectionIcon",
		"Hier wird Hilfe gebraucht:", UITheme.ACCENT_AMBER, 16
	))

	for off: Dictionary in offers:
		var oc: PanelContainer = PanelContainer.new()
		oc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		oc.add_theme_stylebox_override("panel", _make_jewel_glass_style(Color(0.040, 0.143, 0.172, 0.80), AQUA_MINT_CARD_RIM, 14, 1, 12, 10))
		_mis_box.add_child(oc)
		var oh: BoxContainer = BoxContainer.new()
		oh.vertical = LayoutManager.is_narrow_phone()
		oh.add_theme_constant_override("separation", 8)
		oc.add_child(oh)

		var ov: VBoxContainer = VBoxContainer.new()
		ov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		oh.add_child(ov)

		var title_row: HBoxContainer = HBoxContainer.new()
		title_row.name = "MissionTitleRow"
		title_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_row.add_theme_constant_override("separation", 7)
		ov.add_child(title_row)

		var m_ic_name: String = _safe_str(off.get("icon", "star"), "star")
		var m_ic_tex: Texture2D = AssetLib.icon(m_ic_name, 20)
		if m_ic_tex != null:
			var m_ic: TextureRect = TextureRect.new()
			m_ic.texture = m_ic_tex
			m_ic.custom_minimum_size = Vector2(20.0, 20.0)
			m_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			m_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			m_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			m_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			title_row.add_child(m_ic)

		var ot: Label = Label.new()
		ot.text = "%s (+%d LM, +%d XP)" % [
			_safe_str(off.get("title", ""), "Mission"),
			maxi(0, _safe_int(off.get("reward_sb", 0), 0)),
			maxi(0, _safe_int(off.get("reward_xp", 0), 0)),
		]
		ot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ot.add_theme_font_override("font", UITheme.get_display_font(650))
		ot.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
		title_row.add_child(ot)

		var od: Label = Label.new()
		od.text = _safe_str(off.get("desc", ""), "")
		od.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		od.add_theme_font_override("font", UITheme.get_ui_font(700))
		od.add_theme_font_size_override("font_size", 12)
		od.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
		ov.add_child(od)

		var off_copy: Dictionary = off.duplicate(true)
		var b_acc: Button = UITheme.make_button("Annehmen", UITheme.ACCENT_CYAN, Vector2(118.0, 40.0), "play")
		b_acc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b_acc.pressed.connect(func() -> void:
			if is_instance_valid(self) and not off_copy.is_empty():
				action_requested.emit("accept_mission", off_copy)
		)
		oh.add_child(b_acc)


static func _badge_icon_name(badge_name: String) -> String:
	var b: String = badge_name.to_lower()
	if b.contains("kolon") or b.contains("stadt"):
		return "city"
	if b.contains("öko") or b.contains("oeko") or b.contains("terra") or b.contains("bio"):
		return "leaf"
	if b.contains("händl") or b.contains("haendl") or b.contains("handel") or b.contains("glimmersalz") or b.contains("reich"):
		return "gold"
	if b.contains("kampf") or b.contains("erober") or b.contains("pirat") or b.contains("verteid") or b.contains("krieger"):
		return "combat"
	if b.contains("diplo") or b.contains("verbünd") or b.contains("allianz"):
		return "diplomacy"
	if b.contains("entdeck") or b.contains("galax") or b.contains("stern") or b.contains("kern"):
		return "galaxy"
	return "star"


func _rebuild_rank_tab(state: Dictionary) -> void:
	if _rank_box == null or not is_instance_valid(_rank_box):
		return
	for c: Node in _rank_box.get_children():
		if is_instance_valid(c):
			c.queue_free()

	var xp: int = maxi(0, _safe_int(state.get("captain_xp", 0), 0))
	var rank_info: Dictionary = SpaceCatalogScript.get_rank_for_xp(xp)
	var cur_rank: int = maxi(1, _safe_int(rank_info.get("rank", 1), 1))
	var total_ranks: int = maxi(1, SpaceCatalogScript.CAPTAIN_RANKS.size())
	var next_r: Dictionary = SpaceCatalogScript.get_next_rank(cur_rank)
	var cur_rank_name: String = _safe_str(rank_info.get("name", "Neuling"), "Neuling")
	var cur_rank_xp: int = maxi(0, _safe_int(rank_info.get("xp", 0), 0))
	var next_rank_name: String = _safe_str(next_r.get("name", ""), "")
	var next_rank_xp: int = maxi(0, _safe_int(next_r.get("xp", 0), 0))
	var drive_bonus: float = maxf(0.0, _safe_float(rank_info.get("drive_bonus", 0.0), 0.0))

	var next_str: String = "MAX RANG" if next_r.is_empty() else ("%d / %d XP bis %s" % [xp, next_rank_xp, next_rank_name])
	var rank_card: PanelContainer = PanelContainer.new()
	rank_card.name = "CaptainRankCard"
	rank_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rank_card.add_theme_stylebox_override("panel", _make_jewel_glass_style(Color(0.040, 0.154, 0.185, 0.86), Color(0.95, 0.80, 0.36, 0.56), 14, 1, 12, 10))
	_rank_box.add_child(rank_card)

	var rank_vb: VBoxContainer = VBoxContainer.new()
	rank_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rank_vb.add_theme_constant_override("separation", 6)
	rank_card.add_child(rank_vb)

	var rank_hdr: HBoxContainer = HBoxContainer.new()
	rank_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rank_hdr.add_theme_constant_override("separation", 7)
	rank_vb.add_child(rank_hdr)

	var rank_ic_tex: Texture2D = AssetLib.icon("star", 20)
	if rank_ic_tex != null:
		var rank_ic: TextureRect = TextureRect.new()
		rank_ic.texture = rank_ic_tex
		rank_ic.custom_minimum_size = Vector2(20.0, 20.0)
		rank_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rank_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rank_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rank_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rank_hdr.add_child(rank_ic)

	var rank_title: Label = Label.new()
	rank_title.text = "Rang %d / %d: %s" % [cur_rank, total_ranks, cur_rank_name]
	rank_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rank_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rank_title.add_theme_font_override("font", UITheme.get_display_font(650))
	rank_title.add_theme_font_size_override("font_size", 15)
	rank_title.add_theme_color_override("font_color", UITheme.ACCENT_AMBER)
	rank_hdr.add_child(rank_title)

	var drive_lbl: Label = Label.new()
	drive_lbl.text = "+%.0f Lj" % drive_bonus
	drive_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	drive_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	drive_lbl.add_theme_font_size_override("font_size", 12)
	drive_lbl.add_theme_color_override("font_color", Color(0.36, 0.95, 0.88))
	rank_hdr.add_child(drive_lbl)

	var xp_bar: ProgressBar = ProgressBar.new()
	xp_bar.name = "RankXpBar"
	xp_bar.custom_minimum_size = Vector2(0.0, 10.0)
	xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_bar.show_percentage = false
	xp_bar.min_value = 0.0
	xp_bar.max_value = 100.0
	if next_r.is_empty() or next_rank_xp <= cur_rank_xp:
		xp_bar.value = 100.0
	else:
		xp_bar.value = clampf(float(xp - cur_rank_xp) / float(next_rank_xp - cur_rank_xp) * 100.0, 0.0, 100.0)
	var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.024, 0.088, 0.106, 0.90)
	bar_bg.set_corner_radius_all(5)
	var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.24, 0.88, 0.80, 0.95)
	bar_fill.set_corner_radius_all(5)
	xp_bar.add_theme_stylebox_override("background", bar_bg)
	xp_bar.add_theme_stylebox_override("fill", bar_fill)
	rank_vb.add_child(xp_bar)

	var sub_lbl: Label = Label.new()
	sub_lbl.text = "%s · Antriebs-Bonus: +%.0f Lichtjahre" % [next_str, drive_bonus]
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_lbl.add_theme_font_override("font", UITheme.get_ui_font(650))
	sub_lbl.add_theme_font_size_override("font_size", 12)
	sub_lbl.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	rank_vb.add_child(sub_lbl)

	var song_raw: Variant = state.get("song", [])
	var song_list: Array[Dictionary] = []
	if song_raw is Array:
		for item: Variant in (song_raw as Array):
			if item is Dictionary:
				song_list.append(item as Dictionary)
	if not song_list.is_empty():
		var song_total: int = 0
		for st_sum: Dictionary in song_list:
			song_total += clampi(_safe_int(st_sum.get("notes", 0), 0), 0, SpaceRulesScript.NOTES_PER_STROPHE)
		var song_open: bool = bool(state.get("song_open", false))

		var song_card: PanelContainer = PanelContainer.new()
		song_card.name = "SongOfGlowCard"
		song_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		song_card.add_theme_stylebox_override("panel", _make_jewel_glass_style(Color(0.040, 0.154, 0.185, 0.86), AQUA_MINT_CARD_RIM, 14, 1, 12, 10))
		_rank_box.add_child(song_card)

		var song_vb: VBoxContainer = VBoxContainer.new()
		song_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		song_vb.add_theme_constant_override("separation", 7)
		song_card.add_child(song_vb)

		var song_hdr: HBoxContainer = HBoxContainer.new()
		song_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		song_hdr.add_theme_constant_override("separation", 7)
		song_vb.add_child(song_hdr)

		var song_ic_tex: Texture2D = AssetLib.icon("star", 18)
		if song_ic_tex != null:
			var song_ic: TextureRect = TextureRect.new()
			song_ic.texture = song_ic_tex
			song_ic.custom_minimum_size = Vector2(18.0, 18.0)
			song_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			song_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			song_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			song_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			song_hdr.add_child(song_ic)

		var song_title: Label = Label.new()
		song_title.text = "Lied des Leuchtens"
		song_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		song_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		song_title.add_theme_font_override("font", UITheme.get_display_font(650))
		song_title.add_theme_font_size_override("font_size", 15)
		song_title.add_theme_color_override("font_color", UITheme.ACCENT_CYAN)
		song_hdr.add_child(song_title)

		var song_cnt: Label = Label.new()
		song_cnt.text = ("%d / %d · Offen" % [song_total, SpaceRulesScript.SONG_OPEN_TOTAL]) if song_open else ("%d / %d" % [song_total, SpaceRulesScript.SONG_OPEN_TOTAL])
		song_cnt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		song_cnt.add_theme_font_override("font", UITheme.get_display_font(650))
		song_cnt.add_theme_font_size_override("font_size", 12)
		song_cnt.add_theme_color_override("font_color", UITheme.ACCENT_GREEN if song_open else UITheme.ACCENT_AMBER)
		song_hdr.add_child(song_cnt)

		var dot_on_sb: StyleBoxFlat = StyleBoxFlat.new()
		dot_on_sb.bg_color = UITheme.ACCENT_AMBER
		dot_on_sb.set_corner_radius_all(5)
		dot_on_sb.anti_aliasing = true

		var dot_off_sb: StyleBoxFlat = StyleBoxFlat.new()
		dot_off_sb.bg_color = Color(0.06, 0.18, 0.22, 0.90)
		dot_off_sb.border_color = Color(0.36, 0.95, 0.88, 0.35)
		dot_off_sb.set_border_width_all(1)
		dot_off_sb.set_corner_radius_all(5)
		dot_off_sb.anti_aliasing = true

		for st: Dictionary in song_list:
			var st_id: String = _safe_str(st.get("id", ""), "")
			var st_name: String = _safe_str(st.get("name", st_id), st_id)
			var st_notes: int = clampi(_safe_int(st.get("notes", 0), 0), 0, SpaceRulesScript.NOTES_PER_STROPHE)
			var st_text: String = _safe_str(st.get("text", ""), "")
			var st_icon_name: String = str(SpaceRulesScript.STROPHE_ICONS.get(st_id, "star"))

			var st_box: VBoxContainer = VBoxContainer.new()
			st_box.name = "SongStrophe_" + st_id
			st_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			st_box.add_theme_constant_override("separation", 2)
			song_vb.add_child(st_box)

			var top_row: HBoxContainer = HBoxContainer.new()
			top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			top_row.alignment = BoxContainer.ALIGNMENT_CENTER
			top_row.add_theme_constant_override("separation", 6)
			st_box.add_child(top_row)

			var st_tex: Texture2D = AssetLib.icon(st_icon_name, 16)
			if st_tex != null:
				var st_ic: TextureRect = TextureRect.new()
				st_ic.texture = st_tex
				st_ic.custom_minimum_size = Vector2(16.0, 16.0)
				st_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				st_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				st_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				st_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				top_row.add_child(st_ic)

			var st_name_lbl: Label = Label.new()
			st_name_lbl.text = st_name
			st_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			st_name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			st_name_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
			st_name_lbl.add_theme_font_size_override("font_size", 13)
			st_name_lbl.add_theme_color_override("font_color", UITheme.ACCENT_GREEN if st_notes >= SpaceRulesScript.NOTES_PER_STROPHE else UITheme.TEXT_PRIMARY)
			top_row.add_child(st_name_lbl)

			var dots_row: HBoxContainer = HBoxContainer.new()
			dots_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dots_row.add_theme_constant_override("separation", 4)
			top_row.add_child(dots_row)

			for di: int in range(SpaceRulesScript.NOTES_PER_STROPHE):
				var dot: Panel = Panel.new()
				dot.custom_minimum_size = Vector2(9.0, 9.0)
				dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
				dot.add_theme_stylebox_override("panel", dot_on_sb if di < st_notes else dot_off_sb)
				dots_row.add_child(dot)

			var st_desc_lbl: Label = Label.new()
			st_desc_lbl.text = st_text
			st_desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			st_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			st_desc_lbl.add_theme_font_override("font", UITheme.get_ui_font(650))
			st_desc_lbl.add_theme_font_size_override("font_size", 12)
			st_desc_lbl.add_theme_color_override("font_color", UITheme.ACCENT_GREEN if st_notes >= SpaceRulesScript.NOTES_PER_STROPHE else UITheme.TEXT_MUTED)
			st_box.add_child(st_desc_lbl)

	var badges_raw: Variant = state.get("badges", {})
	var badges: Dictionary = badges_raw if badges_raw is Dictionary else {}
	var badge_entries: Array[Dictionary] = []
	for bk_raw: Variant in badges.keys():
		var bk: String = _safe_str(bk_raw, "").strip_edges()
		if bk.is_empty():
			continue
		badge_entries.append({
			"name": bk,
			"level": maxi(0, _safe_int(badges[bk_raw], 0)),
		})

	_rank_box.add_child(_make_section_header(
		"BadgesSectionHeader", "star", "BadgesSectionIcon",
		"Orden & Abzeichen (%d errungen):" % badge_entries.size(), UITheme.ACCENT_AMBER, 15
	))

	if badge_entries.is_empty():
		var b_lbl: Label = Label.new()
		b_lbl.text = "Noch keine Orden — kolonisiere, terraforme, handle oder verteidige Systeme!"
		b_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		b_lbl.add_theme_font_size_override("font_size", 13)
		_rank_box.add_child(b_lbl)
	else:
		var badges_flow: HFlowContainer = HFlowContainer.new()
		badges_flow.name = "BadgesFlow"
		badges_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		badges_flow.add_theme_constant_override("h_separation", 8)
		badges_flow.add_theme_constant_override("v_separation", 6)
		_rank_box.add_child(badges_flow)
		for entry: Dictionary in badge_entries:
			var chip: PanelContainer = PanelContainer.new()
			var chip_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.056, 0.176, 0.211, 0.84), Color(0.95, 0.80, 0.36, 0.46), 12, 1)
			chip_sb.content_margin_left = 10
			chip_sb.content_margin_right = 10
			chip_sb.content_margin_top = 4
			chip_sb.content_margin_bottom = 4
			chip.add_theme_stylebox_override("panel", chip_sb)
			var row: HBoxContainer = HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 6)
			chip.add_child(row)
			var star_ic: TextureRect = TextureRect.new()
			var b_ic_name: String = _badge_icon_name(str(entry["name"]))
			var b_tex: Texture2D = AssetLib.icon(b_ic_name, 16)
			if b_tex == null:
				b_tex = AssetLib.icon("star", 16)
			star_ic.texture = b_tex
			star_ic.custom_minimum_size = Vector2(16.0, 16.0)
			star_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			star_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(star_ic)
			var chip_lbl: Label = Label.new()
			chip_lbl.text = "%s · Stufe %d" % [str(entry["name"]), int(entry["level"])]
			chip_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
			chip_lbl.add_theme_font_size_override("font_size", 12)
			chip_lbl.add_theme_color_override("font_color", Color(0.92, 0.98, 1.0))
			row.add_child(chip_lbl)
			badges_flow.add_child(chip)

	_rank_box.add_child(_make_section_header(
		"RanksSectionHeader", "ufo", "RanksSectionIcon",
		"Alle %d Kapitäns-Ränge:" % total_ranks, UITheme.ACCENT_CYAN, 15
	))

	for r: Dictionary in SpaceCatalogScript.CAPTAIN_RANKS:
		var rk: int = maxi(1, _safe_int(r.get("rank", 1), 1))
		var earned: bool = rk <= cur_rank
		var is_current_rank: bool = (rk == cur_rank)
		var r_row: HBoxContainer = HBoxContainer.new()
		r_row.name = "RankLadderRow"
		r_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_row.add_theme_constant_override("separation", 7)
		if is_current_rank:
			var cur_card: PanelContainer = PanelContainer.new()
			cur_card.name = "CurrentRankCard"
			cur_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var cc_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.06, 0.22, 0.29, 0.90), Color(0.38, 0.96, 0.90, 0.72), 10, 1)
			cc_sb.border_blend = true
			cc_sb.corner_detail = 12
			cc_sb.anti_aliasing = true
			cc_sb.anti_aliasing_size = 1.2
			cc_sb.content_margin_left = 8
			cc_sb.content_margin_right = 8
			cc_sb.content_margin_top = 5
			cc_sb.content_margin_bottom = 5
			cc_sb.shadow_color = Color(0.20, 0.88, 0.84, 0.20)
			cc_sb.shadow_size = 4
			cc_sb.shadow_offset = Vector2(0.0, 2.0)
			cur_card.add_theme_stylebox_override("panel", cc_sb)
			cur_card.add_child(r_row)
			_rank_box.add_child(cur_card)
		else:
			_rank_box.add_child(r_row)

		var rk_tex: Texture2D = AssetLib.icon("check" if earned else "star", 15)
		if rk_tex != null:
			var rk_ic: TextureRect = TextureRect.new()
			rk_ic.name = "RankStatusIcon"
			rk_ic.texture = rk_tex
			rk_ic.custom_minimum_size = Vector2(15.0, 15.0)
			rk_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rk_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			rk_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			rk_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rk_ic.modulate = Color.WHITE if earned else Color(0.55, 0.70, 0.84, 0.34)
			r_row.add_child(rk_ic)

		var rl: Label = Label.new()
		rl.text = "Rang %d: %s (%d XP) – %s" % [
			rk,
			_safe_str(r.get("name", ""), ""),
			maxi(0, _safe_int(r.get("xp", 0), 0)),
			_safe_str(r.get("desc", ""), ""),
		]
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.add_theme_font_override("font", UITheme.get_ui_font(700))
		rl.add_theme_font_size_override("font_size", 12)
		rl.add_theme_color_override("font_color", Color(0.84, 1.0, 0.96) if is_current_rank else (UITheme.ACCENT_GREEN if earned else UITheme.TEXT_MUTED))
		r_row.add_child(rl)

		if is_current_rank:
			var rk_pill: PanelContainer = PanelContainer.new()
			rk_pill.name = "ActiveRankPill"
			rk_pill.size_flags_horizontal = Control.SIZE_SHRINK_END
			rk_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var rp_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.08, 0.30, 0.34, 0.92), Color(0.42, 0.98, 0.92, 0.76), 8, 1)
			rp_sb.border_blend = true
			rp_sb.corner_detail = 10
			rp_sb.anti_aliasing = true
			rp_sb.content_margin_left = 5
			rp_sb.content_margin_right = 5
			rp_sb.content_margin_top = 1
			rp_sb.content_margin_bottom = 1
			rk_pill.add_theme_stylebox_override("panel", rp_sb)
			var rp_lbl: Label = Label.new()
			rp_lbl.name = "ActiveRankPillLabel"
			rp_lbl.text = "AKTIV"
			rp_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			rp_lbl.add_theme_font_override("font", UITheme.get_ui_font(800))
			rp_lbl.add_theme_font_size_override("font_size", 9)
			rp_lbl.add_theme_color_override("font_color", Color(0.76, 1.0, 0.96))
			rk_pill.add_child(rp_lbl)
			r_row.add_child(rk_pill)


func _apply_tab_style(btn: Button, is_active: bool) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var bg: Color = Color(0.06, 0.38, 0.44, 0.96) if is_active else Color(0.048, 0.154, 0.185, 0.88)
	var bg_h: Color = Color(0.08, 0.44, 0.50, 0.98) if is_active else Color(0.072, 0.220, 0.264, 0.94)
	var rim: Color = Color(0.42, 0.96, 0.90, 0.92) if is_active else Color(0.36, 0.86, 0.94, 0.28)
	var bw: int = 2 if is_active else 1
	for state_name: String in ["normal", "hover", "pressed", "focus"]:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = bg_h if state_name == "hover" else bg
		sb.border_color = rim
		sb.set_border_width_all(bw)
		sb.border_blend = true
		UITheme._apply_drop_shape(sb, 18)
		sb.corner_detail = 12
		sb.anti_aliasing = true
		sb.anti_aliasing_size = 1.2
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		if is_active:
			sb.shadow_color = Color(0.16, 0.88, 0.84, 0.38)
			sb.shadow_size = 10
			sb.shadow_offset = Vector2(0.0, 2.0)
		btn.add_theme_stylebox_override(state_name, sb)
	var fg: Color = Color(0.97, 1.0, 1.0) if is_active else Color(0.84, 0.92, 0.98)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", Color(0.99, 1.0, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.99, 1.0, 1.0))
	btn.add_theme_color_override("font_focus_color", fg)
	btn.modulate = Color.WHITE


func _switch_tab(tab: String) -> void:
	var safe_tab: String = _normalize_tab(tab)
	_active_tab = safe_tab
	show_notice("")
	if _dip_box != null and is_instance_valid(_dip_box):
		_dip_box.visible = (safe_tab == "diplomacy")
	if _mis_box != null and is_instance_valid(_mis_box):
		_mis_box.visible = (safe_tab == "missions")
	if _rank_box != null and is_instance_valid(_rank_box):
		_rank_box.visible = (safe_tab == "rank")
	_apply_tab_style(_tab_dip_btn, safe_tab == "diplomacy")
	_apply_tab_style(_tab_mis_btn, safe_tab == "missions")
	_apply_tab_style(_tab_rank_btn, safe_tab == "rank")


func _on_close() -> void:
	_kill_open_tween()
	if _panel != null and is_instance_valid(_panel):
		_panel.scale = Vector2.ONE
		_panel.modulate.a = 1.0
	if _dim_bg != null and is_instance_valid(_dim_bg):
		_dim_bg.modulate.a = 1.0
	visible = false
	closed.emit()
