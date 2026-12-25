extends Node3D

var _creature_pivot: Node3D
var _cam: Camera3D
var _time: float = 0.0
var _metrics_label: Label
var _root_margin: MarginContainer
var _layout_root: BoxContainer
var _left_panel: PanelContainer
var _right_panel: PanelContainer
var _mode_btn: Button
var _fps_accum: float = 0.0
var _fps_frames: int = 0
var _current_fps: int = 60


func _ready() -> void:
	if TouchInput != null and is_instance_valid(TouchInput):
		TouchInput.set_gameplay_capture(true)
	_build_3d_stage()
	_build_ui()
	if LayoutManager != null and is_instance_valid(LayoutManager):
		if not LayoutManager.layout_changed.is_connected(_on_layout_changed):
			LayoutManager.layout_changed.connect(_on_layout_changed)
		_on_layout_changed(LayoutManager.get_layout_info())


func _exit_tree() -> void:
	if LayoutManager != null and is_instance_valid(LayoutManager) and LayoutManager.layout_changed.is_connected(_on_layout_changed):
		LayoutManager.layout_changed.disconnect(_on_layout_changed)
	if TouchInput != null and is_instance_valid(TouchInput):
		TouchInput.set_gameplay_capture(false)


func _build_3d_stage() -> void:
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.13, 0.21)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.72, 0.88)
	env.ambient_light_energy = 0.9
	env_node.environment = env
	add_child(env_node)

	_cam = Camera3D.new()
	add_child(_cam)
	_cam.look_at_from_position(Vector3(0.0, 2.2, 4.6), Vector3(0.0, 0.7, 0.0))

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 34.0, 0.0)
	sun.light_energy = 1.35
	add_child(sun)

	# Turntable pedestal
	var ped: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 1.65
	cyl.bottom_radius = 1.85
	cyl.height = 0.26
	ped.mesh = cyl
	ped.position = Vector3(0.0, -0.13, 0.0)
	var ped_mat: StandardMaterial3D = StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.16, 0.26, 0.36)
	ped_mat.metallic = 0.25
	ped_mat.roughness = 0.35
	ped.material_override = ped_mat
	add_child(ped)

	# Prototype clay-shaded 3D Gloop creature
	_creature_pivot = Node3D.new()
	add_child(_creature_pivot)

	var skin_mat: ShaderMaterial = ShaderMaterial.new()
	var skin_shader: Resource = load("res://src/shaders/clay_skin.gdshader")
	if skin_shader is Shader and is_instance_valid(skin_shader):
		skin_mat.shader = skin_shader
	skin_mat.set_shader_parameter("base_color", Color(0.20, 0.84, 0.70))
	skin_mat.set_shader_parameter("coat_color", Color(0.96, 0.50, 0.33))
	skin_mat.set_shader_parameter("detail_color", Color(1.0, 0.88, 0.48))
	skin_mat.set_shader_parameter("pattern_type", 1)

	var body: MeshInstance3D = MeshInstance3D.new()
	var cap: CapsuleMesh = CapsuleMesh.new()
	cap.radius = 0.56
	cap.height = 1.7
	body.mesh = cap
	body.rotation_degrees = Vector3(82.0, 0.0, 0.0)
	body.position = Vector3(0.0, 0.88, 0.0)
	body.material_override = skin_mat
	_creature_pivot.add_child(body)

	# Eyes
	var eye_white: StandardMaterial3D = StandardMaterial3D.new()
	eye_white.albedo_color = Color.WHITE
	var eye_pupil: StandardMaterial3D = StandardMaterial3D.new()
	eye_pupil.albedo_color = Color(0.06, 0.12, 0.18)

	for side: float in [-1.0, 1.0]:
		var eye: MeshInstance3D = MeshInstance3D.new()
		var es: SphereMesh = SphereMesh.new()
		es.radius = 0.17
		es.height = 0.34
		eye.mesh = es
		eye.position = Vector3(side * 0.28, 1.15, 0.62)
		eye.material_override = eye_white
		_creature_pivot.add_child(eye)

		var pup: MeshInstance3D = MeshInstance3D.new()
		var ps: SphereMesh = SphereMesh.new()
		ps.radius = 0.085
		ps.height = 0.17
		pup.mesh = ps
		pup.position = Vector3(side * 0.28, 1.15, 0.75)
		pup.material_override = eye_pupil
		_creature_pivot.add_child(pup)

		var leg: MeshInstance3D = MeshInstance3D.new()
		var lm: CapsuleMesh = CapsuleMesh.new()
		lm.radius = 0.14
		lm.height = 0.55
		leg.mesh = lm
		leg.position = Vector3(side * 0.38, 0.32, 0.12)
		leg.material_override = skin_mat
		_creature_pivot.add_child(leg)


func _process(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	_time += delta
	_fps_accum += delta
	_fps_frames += 1
	if _fps_accum >= 0.5:
		var raw_fps: float = float(_fps_frames) / _fps_accum
		if is_finite(raw_fps):
			_current_fps = int(round(raw_fps))
		_fps_accum = 0.0
		_fps_frames = 0
		_update_metrics()

	if _creature_pivot != null and is_instance_valid(_creature_pivot):
		var mv: Vector2 = TouchInput.move_vector if (TouchInput != null and is_instance_valid(TouchInput)) else Vector2.ZERO
		if not is_finite(mv.x) or not is_finite(mv.y):
			mv = Vector2.ZERO
		if mv.length() > 0.05:
			_creature_pivot.rotation.y = lerpf(_creature_pivot.rotation.y, atan2(mv.x, mv.y), clampf(delta * 8.0, 0.0, 1.0))
			_creature_pivot.position.y = absf(sin(_time * 10.0)) * 0.16
		else:
			_creature_pivot.rotation.y += delta * 0.65
			_creature_pivot.position.y = sin(_time * 2.2) * 0.05


func _build_ui() -> void:
	var canvas: CanvasLayer = CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_root_margin)

	var outer_vbox: VBoxContainer = VBoxContainer.new()
	outer_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_vbox.add_theme_constant_override("separation", 8)
	_root_margin.add_child(outer_vbox)

	# Top simulated DNA bar
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_constant_override("separation", 8)
	outer_vbox.add_child(top_bar)

	var title_pill: PanelContainer = UITheme.make_pill_label("ORIENTATION & TOUCH SPIKE", UITheme.ACCENT_CYAN)
	top_bar.add_child(title_pill)

	var dna_pill: PanelContainer = UITheme.make_pill_label("DNA: 120   |   Hit-Targets >= 48dp", UITheme.ACCENT_AMBER)
	top_bar.add_child(dna_pill)

	# Main split area (HBox in Landscape, VBox in Portrait)
	_layout_root = BoxContainer.new()
	_layout_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layout_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_layout_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout_root.add_theme_constant_override("separation", 10)
	outer_vbox.add_child(_layout_root)

	# Left Panel: Simulated Editor Catalog
	_left_panel = PanelContainer.new()
	_left_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.BG_PANEL, UITheme.ACCENT_CYAN, 16, 2))
	_layout_root.add_child(_left_panel)

	var lv: VBoxContainer = VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	_left_panel.add_child(lv)

	var l_hdr: Label = Label.new()
	l_hdr.text = "Editor-Teile (Vorschau)"
	l_hdr.add_theme_font_size_override("font_size", 14)
	l_hdr.add_theme_color_override("font_color", UITheme.ACCENT_CYAN)
	lv.add_child(l_hdr)

	var part_grid: HFlowContainer = HFlowContainer.new()
	part_grid.add_theme_constant_override("h_separation", 6)
	part_grid.add_theme_constant_override("v_separation", 6)
	lv.add_child(part_grid)
	for p_spec: Array in [
		["Auge", "radar"],
		["Schnabel", "bite"],
		["Bein", "boost"],
		["Flügel", "wing"],
		["Horn", "combat"],
		["Flosse", "dance"],
	]:
		var pb: Button = UITheme.make_button(str(p_spec[0]), UITheme.ACCENT_GREEN, Vector2(104.0, 48.0), str(p_spec[1]))
		part_grid.add_child(pb)

	# Center spacer so 3D viewport stays open and touchable
	var center_spacer: Control = Control.new()
	center_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout_root.add_child(center_spacer)

	# Right / Bottom Panel: Metrics & Orientation Toggles
	_right_panel = PanelContainer.new()
	_right_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.BG_PANEL, UITheme.ACCENT_AMBER, 16, 2))
	_layout_root.add_child(_right_panel)

	var rv: VBoxContainer = VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	_right_panel.add_child(rv)

	_metrics_label = Label.new()
	_metrics_label.add_theme_font_size_override("font_size", 14)
	_metrics_label.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	rv.add_child(_metrics_label)

	var row_btns: HFlowContainer = HFlowContainer.new()
	row_btns.add_theme_constant_override("h_separation", 6)
	row_btns.add_theme_constant_override("v_separation", 6)
	rv.add_child(row_btns)

	var b_land: Button = UITheme.make_button("Querformat", UITheme.ACCENT_CYAN, Vector2(132.0, 48.0), "planet")
	b_land.pressed.connect(func() -> void:
		if LayoutManager != null and is_instance_valid(LayoutManager):
			LayoutManager.apply_orientation_mode("adaptive_landscape")
	)
	row_btns.add_child(b_land)

	var b_port: Button = UITheme.make_button("Hochformat", UITheme.ACCENT_AMBER, Vector2(132.0, 48.0), "timeline")
	b_port.pressed.connect(func() -> void:
		if LayoutManager != null and is_instance_valid(LayoutManager):
			LayoutManager.apply_orientation_mode("portrait")
	)
	row_btns.add_child(b_port)

	var b_auto: Button = UITheme.make_button("Auto-Rotate", UITheme.ACCENT_BLUE, Vector2(136.0, 48.0), "gear")
	b_auto.pressed.connect(func() -> void:
		if LayoutManager != null and is_instance_valid(LayoutManager):
			LayoutManager.apply_orientation_mode("auto_rotate")
	)
	row_btns.add_child(b_auto)

	_mode_btn = UITheme.make_button("", UITheme.ACCENT_GREEN, Vector2(174.0, 48.0), "play")
	_mode_btn.pressed.connect(func() -> void:
		if GameState != null and is_instance_valid(GameState):
			GameState.control_mode = "joystick" if GameState.control_mode == "drag" else "drag"
		if TouchInput != null and is_instance_valid(TouchInput):
			TouchInput.refresh_mode()
		_update_metrics()
	)
	row_btns.add_child(_mode_btn)

	_update_metrics()


func _on_layout_changed(info: Dictionary) -> void:
	if _root_margin == null or not is_instance_valid(_root_margin):
		return
	if _layout_root == null or not is_instance_valid(_layout_root):
		return
	if LayoutManager != null and is_instance_valid(LayoutManager):
		LayoutManager.apply_safe_margins(_root_margin, 12)
	var is_port: bool = bool(info.get("is_portrait", false))
	var is_tab: bool = bool(info.get("is_tablet", false))

	_layout_root.vertical = is_port
	if is_port:
		if _left_panel != null and is_instance_valid(_left_panel):
			_left_panel.custom_minimum_size = Vector2(0.0, 125.0)
		if _right_panel != null and is_instance_valid(_right_panel):
			_right_panel.custom_minimum_size = Vector2(0.0, 210.0)
		if _cam != null and is_instance_valid(_cam):
			_cam.position = Vector3(0.0, 2.3, 5.8)
	elif is_tab:
		if _left_panel != null and is_instance_valid(_left_panel):
			_left_panel.custom_minimum_size = Vector2(240.0, 0.0)
		if _right_panel != null and is_instance_valid(_right_panel):
			_right_panel.custom_minimum_size = Vector2(310.0, 0.0)
		if _cam != null and is_instance_valid(_cam):
			_cam.position = Vector3(0.0, 2.1, 4.4)
	else:
		if _left_panel != null and is_instance_valid(_left_panel):
			_left_panel.custom_minimum_size = Vector2(215.0, 0.0)
		if _right_panel != null and is_instance_valid(_right_panel):
			_right_panel.custom_minimum_size = Vector2(270.0, 0.0)
		if _cam != null and is_instance_valid(_cam):
			_cam.position = Vector3(0.0, 2.1, 4.8)

	if _cam != null and is_instance_valid(_cam) and _cam.is_inside_tree():
		_cam.look_at(Vector3(0.0, 0.75, 0.0))
	_update_metrics()


static func _safe_finite_float(val: Variant, fallback: float = 0.0) -> float:
	if val is int or val is float:
		var f: float = float(val)
		if is_finite(f):
			return f
	return fallback


func _update_metrics() -> void:
	if _metrics_label == null or not is_instance_valid(_metrics_label):
		return
	var info: Dictionary = LayoutManager.get_layout_info() if (LayoutManager != null and is_instance_valid(LayoutManager)) else {}
	var raw_vp: Variant = info.get("viewport_size", Vector2.ZERO)
	var vp: Vector2 = raw_vp if raw_vp is Vector2 else Vector2.ZERO
	if not is_finite(vp.x) or not is_finite(vp.y):
		vp = Vector2.ZERO
	var raw_sa: Variant = info.get("safe_area", {})
	var sa: Dictionary = raw_sa if raw_sa is Dictionary else {}
	var mv: Vector2 = TouchInput.move_vector if (TouchInput != null and is_instance_valid(TouchInput)) else Vector2.ZERO
	if not is_finite(mv.x) or not is_finite(mv.y):
		mv = Vector2.ZERO
	var dev: String = "TABLET" if bool(info.get("is_tablet", false)) else "PHONE"
	var ori: String = "PORTRAIT" if bool(info.get("is_portrait", false)) else "LANDSCAPE"
	_metrics_label.text = (
		"Gerät: %s (%.1f\", %d DPI)\n" +
		"Ausrichtung: %s (%s)\n" +
		"Viewport: %dx%d  |  FPS: %d\n" +
		"SafeArea L/T/R/B: %d / %d / %d / %d\n" +
		"Touch-Vektor: (%.2f, %.2f)"
	) % [
		dev,
		_safe_finite_float(info.get("diagonal_inches", 0.0), 0.0),
		int(_safe_finite_float(info.get("dpi", 160.0), 160.0)),
		ori,
		str(info.get("orientation_mode", "adaptive_landscape")),
		int(vp.x),
		int(vp.y),
		_current_fps,
		int(_safe_finite_float(sa.get("left", 0.0), 0.0)),
		int(_safe_finite_float(sa.get("top", 0.0), 0.0)),
		int(_safe_finite_float(sa.get("right", 0.0), 0.0)),
		int(_safe_finite_float(sa.get("bottom", 0.0), 0.0)),
		mv.x,
		mv.y,
	]
	if _mode_btn != null and is_instance_valid(_mode_btn):
		var ctrl_mode: String = GameState.control_mode if (GameState != null and is_instance_valid(GameState)) else "drag"
		_mode_btn.text = "Input: " + ("Joystick" if ctrl_mode == "joystick" else "Touch-Drag")
