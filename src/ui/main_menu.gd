extends Node3D

var _root_margin: MarginContainer
var _canvas: CanvasLayer
var _cam: Camera3D
var _drop_pivot: Node3D
var _drop_world: MeshInstance3D
var _drop_mat: ShaderMaterial
var _halo_mat: ShaderMaterial
var _drop_home: Vector3 = Vector3.ZERO
var _rising_drops: Array[Dictionary] = []
var _motes: CPUParticles3D
var _drop_hovered: bool = false
var _hover_amount: float = 0.0
var _tap_age: float = -1.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
const GEL_REST: Color = Color(0.20, 0.56, 0.62)
const CAM_DISTANCE: float = 9.0
const DROP_TILT: float = -0.30
const TAP_WAVE_SEC: float = 0.9
const RISING_DROP_COUNT: int = 16
const JOINING_DROP_COUNT: int = 7
var _last_tap_ms: int = -1000
var _active_modal_tweens: Dictionary = {}
var _time: float = 0.0

var _title_block: VBoxContainer
var _title_gap: Control
var _menu_card: PanelContainer
var _menu_card_style: StyleBoxFlat
var _menu_cv: VBoxContainer
var _menu_cta_v: VBoxContainer
var _menu_eyebrow_lbl: Label
var _align_v: VBoxContainer
var _title_lbl: Label
var _sub_lbl: Label
var _dock_pad: MarginContainer
var _dock_row: HFlowContainer
var _last_dock_diam: float = -1.0

var _idle_banner: PanelContainer
var _idle_title_lbl: Label
var _idle_amounts_lbl: Label
var _idle_claim_btn: Button
var _idle_toast: PanelContainer
var _idle_toast_lbl: Label
var _idle_tween: Tween
var _weekly_pill: PanelContainer
var _weekly_style: StyleBoxFlat
var _weekly_icon: TextureRect
var _weekly_lbl: Label
var _weekly_bar_track: ColorRect
var _weekly_bar_fill: ColorRect
var _sw_status_chip: Button
var _sw_status_dot: Panel
var _sw_dot_style: StyleBoxFlat
var _sw_status_lbl: Label
var _sw_poll_timer: float = 0.5
var _sw_attempt_seen: bool = false
var _sw_attempt_failed: bool = false

var _continue_btn: Button
var _new_planet_modal: ColorRect
var _new_planet_card: PanelContainer
var _phases_modal: ColorRect
var _phases_card: PanelContainer
var _settings_modal: ColorRect
var _consent: OnlineConsent
var _forget_btn: Button
var _forget_armed: bool = false
var _settings_card: PanelContainer
var _gloopedia_modal: GloopediaModal
var _timeline_modal: TimelineModal

var _species_edit: LineEdit
var _planet_edit: LineEdit
var _chosen_diet: String = "herbivore"
var _chosen_diff: String = "normal"
var _chosen_start_stage: int = GameState.Stage.CELL
var _diet_herb_btn: Button
var _diet_carn_btn: Button
var _diff_btn: Button
var _control_btn: Button
var _orient_btn: Button
var _audio_btn: Button
var _world_mode_btn: Button
var _handle_edit: LineEdit
var _server_url_edit: LineEdit
var _access_code_edit: LineEdit
var _connect_btn: Button
var _sw_url_feedback_lbl: Label


func _ready() -> void:
	_rng.seed = 20080907
	TouchInput.set_gameplay_capture(false)
	_build_drop_backdrop()
	_build_ui()
	LayoutManager.layout_changed.connect(_on_layout_changed)
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and is_instance_valid(swm) and swm.has_signal("connection_changed"):
		if not swm.is_connected("connection_changed", _on_shared_world_connection_changed):
			swm.connect("connection_changed", _on_shared_world_connection_changed)
	SharedWorldManager.inbox_received.connect(_on_inbox_received)
	_refresh_shared_world_status()
	_on_layout_changed(LayoutManager.get_layout_info())


func _exit_tree() -> void:
	if is_instance_valid(LayoutManager) and LayoutManager.layout_changed.is_connected(_on_layout_changed):
		LayoutManager.layout_changed.disconnect(_on_layout_changed)
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and is_instance_valid(swm) and swm.has_signal("connection_changed"):
		if swm.is_connected("connection_changed", _on_shared_world_connection_changed):
			swm.disconnect("connection_changed", _on_shared_world_connection_changed)
	if SharedWorldManager.inbox_received.is_connected(_on_inbox_received):
		SharedWorldManager.inbox_received.disconnect(_on_inbox_received)
	for key: Variant in _active_modal_tweens.keys():
		var tw: Variant = _active_modal_tweens[key]
		if tw is Tween and is_instance_valid(tw):
			(tw as Tween).kill()
	_active_modal_tweens.clear()
	if _idle_tween != null and is_instance_valid(_idle_tween):
		_idle_tween.kill()
		_idle_tween = null
	if _motes != null and is_instance_valid(_motes):
		_motes.emitting = false
	_rising_drops.clear()


func _make_soft_dot_texture(size_px: int = 32) -> ImageTexture:
	var img: Image = Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var center: float = (float(size_px) - 1.0) * 0.5
	var inv_r: float = 1.0 / maxf(1.0, center)
	for y: int in range(size_px):
		for x: int in range(size_px):
			var dist: float = Vector2((float(x) - center) * inv_r, (float(y) - center) * inv_r).length()
			var a: float = pow(clampf(1.0 - dist, 0.0, 1.0), 2.4)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _safe_nonneg_int(val: Variant) -> int:
	if val is float and not is_finite(float(val)):
		return 0
	if val is int or val is float:
		return maxi(0, int(val))
	return 0


func _make_shader_material(path: String) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(path) as Shader
	return mat


func _make_drop_mesh(segments: int, rings: int) -> SphereMesh:
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = segments
	sm.rings = rings
	return sm


## One huge drop of Gloop in dark ink, a small world adrift inside it, and little drops rising to join it.
func _build_drop_backdrop() -> void:
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.035, 0.050)
	LookKit.apply_environment(env, "space")
	# The scene is almost all ink, so the preset's contrast would crush it to black.
	env.adjustment_contrast = 1.04
	env_node.environment = env
	add_child(env_node)

	_cam = Camera3D.new()
	_cam.fov = 45.0
	_cam.position = Vector3(0.0, 0.0, CAM_DISTANCE)
	add_child(_cam)

	var ink: MeshInstance3D = MeshInstance3D.new()
	ink.name = "MenuInkDome"
	var ink_mesh: SphereMesh = SphereMesh.new()
	ink_mesh.radius = 90.0
	ink_mesh.height = 180.0
	ink_mesh.radial_segments = 48
	ink_mesh.rings = 24
	ink.mesh = ink_mesh
	var ink_mat: ShaderMaterial = LookKit.make_starfield_material(0.8)
	ink_mat.set_shader_parameter("star_strength", 0.55)
	ink_mat.set_shader_parameter("void_color", Color(0.030, 0.095, 0.125))
	ink.material_override = ink_mat
	ink.rotation_degrees = Vector3(12.0, 64.0, 0.0)
	ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ink)

	_drop_pivot = Node3D.new()
	_drop_pivot.name = "MenuDropPivot"
	add_child(_drop_pivot)

	var halo: MeshInstance3D = MeshInstance3D.new()
	halo.name = "MenuDropHalo"
	var halo_quad: QuadMesh = QuadMesh.new()
	halo_quad.size = Vector2.ONE * 5.6
	halo.mesh = halo_quad
	_halo_mat = _make_shader_material("res://src/shaders/gloop_menu_halo.gdshader")
	_halo_mat.set_shader_parameter("body_radius", 0.36)
	halo.material_override = _halo_mat
	halo.position = Vector3(0.0, 0.0, -0.9)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drop_pivot.add_child(halo)

	_drop_world = MeshInstance3D.new()
	_drop_world.name = "MenuDropWorld"
	_drop_world.mesh = _make_drop_mesh(112, 72)
	_drop_mat = _make_shader_material("res://src/shaders/gloop_menu_dropworld.gdshader")
	_drop_world.material_override = _drop_mat
	_drop_world.rotation = Vector3(0.10, 0.0, DROP_TILT)
	_drop_world.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drop_pivot.add_child(_drop_world)

	_build_rising_drops()
	_build_motes()


func _build_rising_drops() -> void:
	_rising_drops.clear()
	var mesh: SphereMesh = _make_drop_mesh(28, 20)
	for i: int in range(RISING_DROP_COUNT):
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "MenuRisingDrop_%d" % i
		node.mesh = mesh
		var mat: ShaderMaterial = _make_shader_material("res://src/shaders/gloop_menu_droplet.gdshader")
		mat.set_shader_parameter("phase", float(i) * 1.7)
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_drop_pivot.add_child(node)
		var drop: Dictionary = {"node": node, "mat": mat, "joins": i < JOINING_DROP_COUNT}
		_rising_drops.append(drop)
		_respawn_drop(drop)
		# Spread the first generation over the whole path.
		drop["pos"] = (drop["pos"] as Vector3) + Vector3(0.0, _rng.randf_range(0.0, 0.8 if bool(drop["joins"]) else 3.2), 0.0)


## Positions are in pivot space, where the big drop has radius 1.
func _respawn_drop(drop: Dictionary) -> void:
	var joins: bool = bool(drop["joins"])
	var side: float = -1.0 if _rng.randf() < 0.5 else 1.0
	if joins:
		drop["pos"] = Vector3(side * _rng.randf_range(0.10, 1.05), _rng.randf_range(-2.7, -1.9), _rng.randf_range(0.05, 0.45))
		drop["radius"] = _rng.randf_range(0.045, 0.105)
	else:
		drop["pos"] = Vector3(side * _rng.randf_range(1.15, 2.6), _rng.randf_range(-2.6, -1.9), _rng.randf_range(-1.6, 0.5))
		drop["radius"] = _rng.randf_range(0.018, 0.060)
	drop["speed"] = _rng.randf_range(0.10, 0.20)
	drop["phase"] = _rng.randf_range(0.0, TAU)
	drop["merge_age"] = -1.0
	drop["bump"] = 0.0


func _build_motes() -> void:
	_motes = CPUParticles3D.new()
	_motes.name = "MenuLightMotes"
	_motes.position = Vector3(0.0, -0.5, -2.0)
	_motes.amount = 40
	_motes.lifetime = 10.0
	_motes.preprocess = 9.0
	_motes.randomness = 0.6
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(8.0, 4.5, 3.0)
	_motes.direction = Vector3.UP
	_motes.spread = 25.0
	_motes.gravity = Vector3.ZERO
	_motes.initial_velocity_min = 0.08
	_motes.initial_velocity_max = 0.26
	_motes.scale_amount_min = 0.4
	_motes.scale_amount_max = 1.3
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _make_soft_dot_texture(32)
	quad.material = mat
	_motes.mesh = quad
	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(0.45, 0.92, 0.90, 0.0))
	grad.add_point(0.3, Color(0.50, 0.95, 0.92, 0.55))
	grad.add_point(0.7, Color(1.0, 0.80, 0.46, 0.45))
	grad.set_color(grad.get_point_count() - 1, Color(1.0, 0.78, 0.40, 0.0))
	_motes.color_ramp = grad
	add_child(_motes)


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.25)
	_time += dt

	_sw_poll_timer -= dt
	if _sw_poll_timer <= 0.0:
		# The manager emits no signal when the very first attempt fails, so look regularly.
		_sw_poll_timer = 0.5
		_refresh_shared_world_status()

	if _drop_pivot == null or not is_instance_valid(_drop_pivot):
		return
	_drop_pivot.position = _drop_home + Vector3(0.0, sin(_time * 0.55) * 0.07, 0.0)
	_drop_world.rotation.z = DROP_TILT + sin(_time * 0.40) * 0.045
	# Slow, volume-preserving swell.
	var swell: float = sin(_time * 0.85) * 0.014
	_drop_world.scale = Vector3(1.0 - swell, 1.0 + swell * 2.0, 1.0 - swell)

	_hover_amount = move_toward(_hover_amount, 1.0 if (_drop_hovered and not _any_modal_open()) else 0.0, dt * 4.0)
	_drop_mat.set_shader_parameter("hover", _hover_amount)
	if _tap_age >= 0.0:
		_tap_age += dt / TAP_WAVE_SEC
		if _tap_age >= 1.0:
			_tap_age = -1.0
		_drop_mat.set_shader_parameter("tap_wave", _tap_age)
	_halo_mat.set_shader_parameter("strength", 1.0 + sin(_time * 0.7) * 0.06 + _hover_amount * 0.25 + (0.5 * (1.0 - _tap_age) if _tap_age >= 0.0 else 0.0))
	_update_rising_drops(dt)


func _update_rising_drops(dt: float) -> void:
	for drop: Dictionary in _rising_drops:
		var node: MeshInstance3D = drop["node"] as MeshInstance3D
		var pos: Vector3 = drop["pos"] as Vector3
		var rad: float = float(drop["radius"])
		var merge_age: float = float(drop["merge_age"])
		var size: float = rad
		if merge_age >= 0.0:
			# Swallowed: the droplet sinks in while the skin rebounds.
			merge_age += dt
			drop["merge_age"] = merge_age
			pos = pos.lerp(pos.normalized() * 0.86, clampf(dt * 5.0, 0.0, 1.0))
			size = rad * (1.0 - smoothstep(0.0, 0.40, merge_age))
			drop["bump"] = rad * 0.95 * exp(-merge_age * 2.6) * cos(merge_age * 7.0)
			if merge_age > 1.8:
				_respawn_drop(drop)
				pos = drop["pos"] as Vector3
				size = 0.0
		else:
			var vel: Vector3 = Vector3(sin(_time * 0.6 + float(drop["phase"])) * 0.05, float(drop["speed"]), 0.0)
			if bool(drop["joins"]):
				var dist: float = pos.length()
				vel += -pos.normalized() * 0.16 * smoothstep(2.0, 1.1, dist)
				var gap: float = dist - 1.0 - rad
				drop["bump"] = rad * 0.95 * clampf(1.0 - gap / (rad * 1.6), 0.0, 1.0)
				if gap <= 0.0:
					drop["merge_age"] = 0.0
			pos += vel * dt
			if pos.y > 2.5:
				_respawn_drop(drop)
				pos = drop["pos"] as Vector3
		drop["pos"] = pos
		node.position = pos
		node.visible = size > 0.001
		node.scale = Vector3.ONE * maxf(size, 0.001)
		var fade: float = smoothstep(-2.7, -1.9, pos.y) * (1.0 - smoothstep(1.7, 2.4, pos.y))
		(drop["mat"] as ShaderMaterial).set_shader_parameter("opacity", fade)

	# The skin can reach towards four droplets at once; the strongest win.
	var ranked: Array[Dictionary] = _rising_drops.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(float(a["bump"])) > absf(float(b["bump"])))
	var bumps: Array[Vector4] = []
	var to_local_basis: Basis = _drop_world.basis.orthonormalized().inverse()
	for i: int in range(4):
		var dir: Vector3 = to_local_basis * (ranked[i]["pos"] as Vector3).normalized()
		bumps.append(Vector4(dir.x, dir.y, dir.z, float(ranked[i]["bump"])))
	_drop_mat.set_shader_parameter("bumps", bumps)


func _any_modal_open() -> bool:
	for modal: Control in [_consent, _new_planet_modal, _phases_modal, _settings_modal, _gloopedia_modal, _timeline_modal]:
		if modal != null and is_instance_valid(modal) and modal.visible:
			return true
	return false


## Returns the touched point on the big drop in pivot space, or Vector3.INF when it was missed.
func _hit_test_drop(screen_pos: Vector2) -> Vector3:
	if _cam == null or not is_instance_valid(_cam) or not _cam.is_inside_tree() or not screen_pos.is_finite():
		return Vector3.INF
	var inv: Transform3D = _drop_pivot.global_transform.affine_inverse()
	var origin: Vector3 = inv * _cam.project_ray_origin(screen_pos)
	var dir: Vector3 = (inv.basis * _cam.project_ray_normal(screen_pos)).normalized()
	var closest: float = -origin.dot(dir)
	var miss: float = (origin + dir * closest).length()
	if not is_finite(miss) or closest <= 0.0 or miss > 1.08:
		return Vector3.INF
	return origin + dir * (closest - sqrt(maxf(0.0, 1.0 - miss * miss)))


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		for modal: Control in [_consent, _new_planet_modal, _phases_modal, _settings_modal]:
			if modal != null and is_instance_valid(modal) and modal.visible:
				_close_modal(modal)
		for sheet: Control in [_gloopedia_modal, _timeline_modal]:
			if sheet != null and is_instance_valid(sheet):
				sheet.visible = false
	if _any_modal_open():
		_drop_hovered = false
		return
	if event is InputEventMouseMotion:
		_drop_hovered = _hit_test_drop((event as InputEventMouseMotion).position).is_finite()
	elif event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event
		if te.pressed:
			_check_drop_tap(te.position)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_check_drop_tap(mb.position)


func _check_drop_tap(screen_pos: Vector2) -> void:
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_tap_ms < 220:
		return
	var hit: Vector3 = _hit_test_drop(screen_pos)
	if not hit.is_finite():
		return
	_last_tap_ms = now_ms
	_tap_age = 0.0
	_drop_mat.set_shader_parameter("tap_dir", _drop_world.basis.orthonormalized().inverse() * hit.normalized())
	AudioSynth.play_dna()
	_open_new_planet_modal()


func _open_modal(backdrop: Control, card: Control) -> void:
	if backdrop == null or not is_instance_valid(backdrop) or card == null or not is_instance_valid(card):
		return
	_relayout_modals()
	var key: int = backdrop.get_instance_id()
	if _active_modal_tweens.has(key):
		var prev: Variant = _active_modal_tweens[key]
		if prev is Tween and is_instance_valid(prev):
			(prev as Tween).kill()
	backdrop.visible = true
	if not is_inside_tree():
		backdrop.modulate = Color.WHITE
		card.scale = Vector2.ONE
		return
	backdrop.modulate = Color(1.0, 1.0, 1.0, 0.0)
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2(0.94, 0.94)
	var tw: Tween = create_tween()
	if tw == null:
		backdrop.modulate = Color.WHITE
		card.scale = Vector2.ONE
		return
	tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(backdrop, "modulate:a", 1.0, 0.18)
	tw.tween_property(card, "scale", Vector2.ONE, 0.18)
	_active_modal_tweens[key] = tw


func _close_modal(backdrop: Control) -> void:
	if backdrop == null or not is_instance_valid(backdrop):
		return
	var key: int = backdrop.get_instance_id()
	if _active_modal_tweens.has(key):
		var prev: Variant = _active_modal_tweens[key]
		if prev is Tween and is_instance_valid(prev):
			(prev as Tween).kill()
		_active_modal_tweens.erase(key)
	backdrop.modulate = Color.WHITE
	backdrop.visible = false


func _apply_glass_finish(
	sb: StyleBoxFlat,
	shadow_col: Color = Color(0.01, 0.04, 0.10, 0.56),
	shadow_sz: int = 18,
	shadow_off: Vector2 = Vector2(0.0, 6.0)
) -> void:
	if sb == null:
		return
	sb.border_blend = true
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	sb.shadow_color = shadow_col
	sb.shadow_size = shadow_sz
	sb.shadow_offset = shadow_off


func _make_modal_divider() -> ColorRect:
	var div: ColorRect = ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 2.0)
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	div.color = Color(0.36, 0.95, 0.88, 0.30)
	return div


func _build_ui() -> void:
	_canvas = CanvasLayer.new()
	add_child(_canvas)

	_root_margin = MarginContainer.new()
	_root_margin.theme = UITheme.build_global_theme()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_root_margin)

	var outer_v: VBoxContainer = VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 10)
	outer_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_margin.add_child(outer_v)

	# Scroll-safe area for Title & Play Card (prevents vertical clipping on short landscape phones)
	var mid_scroll: ScrollContainer = ScrollContainer.new()
	mid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	outer_v.add_child(mid_scroll)

	_align_v = VBoxContainer.new()
	_align_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_align_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_align_v.alignment = BoxContainer.ALIGNMENT_CENTER
	_align_v.add_theme_constant_override("separation", 12)
	_align_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_scroll.add_child(_align_v)

	# The name stands free in the ink; the card below holds only actions.
	_title_block = VBoxContainer.new()
	_title_block.name = "MenuTitleBlock"
	_title_block.add_theme_constant_override("separation", -2)
	_title_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_align_v.add_child(_title_block)

	# Leaves the drop visible between name and card in portrait.
	_title_gap = Control.new()
	_title_gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_title_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_align_v.add_child(_title_gap)

	_build_idle_banner(_align_v)
	_idle_banner.visibility_changed.connect(func() -> void: _fit_title(LayoutManager.viewport_size, LayoutManager.is_portrait))

	_menu_card = PanelContainer.new()
	_menu_card.name = "MainMenuCard"
	_menu_card_style = UITheme.make_panel_style(Color(0.022, 0.078, 0.096, 0.78), Color(0.36, 0.88, 0.90, 0.22), 28, 1)
	# The scroll area would cut a shadow off at its edge.
	_menu_card_style.shadow_size = 0
	_menu_card.add_theme_stylebox_override("panel", _menu_card_style)
	_align_v.add_child(_menu_card)

	_menu_cv = VBoxContainer.new()
	_menu_cv.add_theme_constant_override("separation", 12)
	_menu_card.add_child(_menu_cv)

	_menu_eyebrow_lbl = Label.new()
	_menu_eyebrow_lbl.text = "LEBEN AUS LICHT"
	var eb_base: Font = UITheme.get_ui_font(800)
	var eb_font: Font = eb_base
	if eb_base is FontVariation:
		var eb_var: FontVariation = (eb_base as FontVariation).duplicate() as FontVariation
		if eb_var != null:
			eb_var.spacing_glyph = 2
			eb_font = eb_var
	_menu_eyebrow_lbl.add_theme_font_override("font", eb_font)
	_menu_eyebrow_lbl.add_theme_font_size_override("font_size", 11)
	_menu_eyebrow_lbl.add_theme_color_override("font_color", Color(0.98, 0.80, 0.48, 0.92))
	_menu_eyebrow_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_menu_eyebrow_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_title_block.add_child(_menu_eyebrow_lbl)

	_title_lbl = Label.new()
	_title_lbl.text = "GLOOP"
	_title_lbl.add_theme_font_override("font", UITheme.get_display_font(700))
	_title_lbl.add_theme_font_size_override("font_size", 46)
	_title_lbl.add_theme_color_override("font_color", Color(0.90, 0.99, 1.0))
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.22, 0.34, 0.72))
	_title_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	_title_lbl.add_theme_constant_override("shadow_outline_size", 8)
	_title_block.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.text = "Tippe auf den Tropfen, um neu zu beginnen"
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_sub_lbl.add_theme_font_size_override("font_size", 14)
	_sub_lbl.add_theme_color_override("font_color", Color(0.76, 0.91, 0.97, 0.88))
	_title_block.add_child(_sub_lbl)

	_menu_cta_v = VBoxContainer.new()
	_menu_cta_v.add_theme_constant_override("separation", 9)
	_menu_cv.add_child(_menu_cta_v)

	var has_save: bool = SaveManager.has_save(0)
	if has_save:
		var summary: Dictionary = SaveManager.get_save_summary(0)
		if summary.is_empty():
			has_save = false
			_continue_btn = UITheme.make_secondary_button("Fortsetzen", Vector2(0.0, 52.0), "play")
		else:
			_continue_btn = UITheme.make_primary_button("Fortsetzen", Vector2(0.0, 52.0), "play")
			var raw_stage: int = _safe_nonneg_int(summary.get("current_stage", GameState.Stage.CELL))
			var short_stage: String
			match raw_stage:
				GameState.Stage.CELL:
					short_stage = "Zelle"
				GameState.Stage.CREATURE:
					short_stage = "Kreatur"
				GameState.Stage.TRIBAL:
					short_stage = "Stamm"
				GameState.Stage.CIV:
					short_stage = "Zivilisation"
				GameState.Stage.SPACE:
					short_stage = "Weltraum"
				_:
					# Saves made outside a phase continue in the first one, see below.
					short_stage = "Zelle"
			var sp_name: String = str(summary.get("species_name", "Gloopito")).strip_edges()
			if sp_name.is_empty():
				sp_name = "Gloopito"
			_continue_btn.text = "Fortsetzen: %s · %s" % [sp_name, short_stage]
	else:
		_continue_btn = UITheme.make_secondary_button("Fortsetzen", Vector2(0.0, 52.0), "play")
	_continue_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_continue_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_continue_btn.visible = has_save
	_continue_btn.pressed.connect(func() -> void:
		if not SaveManager.has_save(0):
			if _continue_btn != null and is_instance_valid(_continue_btn):
				_continue_btn.visible = false
			return
		if SaveManager.load_game(0):
			if SharedWorldManager.apply_inbox_credit() > 0:
				SaveManager.save_game(0)
			var target: int = GameState.current_stage
			if target < GameState.Stage.CELL or target > GameState.Stage.SPACE:
				target = GameState.Stage.CELL
			GameState.go_to_stage(target)
	)
	_menu_cta_v.add_child(_continue_btn)

	var new_planet_btn: Button
	if has_save:
		new_planet_btn = UITheme.make_secondary_button("Neues Spiel", Vector2(0.0, 50.0), "planet")
	else:
		new_planet_btn = UITheme.make_primary_button("Neues Spiel", Vector2(0.0, 54.0), "play")
	new_planet_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_planet_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	new_planet_btn.pressed.connect(_open_new_planet_modal)
	_menu_cta_v.add_child(new_planet_btn)

	var editor_btn: Button = UITheme.make_secondary_button("3D-Kreaturen-Studio", Vector2(0.0, 48.0), "dna")
	editor_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	editor_btn.pressed.connect(func() -> void:
		_load_savegame_once()
		GameState.open_editor("creature", GameState.Stage.MAIN_MENU)
	)
	_quiet_menu_button(editor_btn)
	_menu_cta_v.add_child(editor_btn)

	var raid_btn: Button = UITheme.make_secondary_button("Dorf überfallen", Vector2(0.0, 48.0), "combat")
	raid_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	raid_btn.pressed.connect(func() -> void:
		if _load_savegame_once():
			SharedWorldManager.mark_game_live()
		GameState.go_to_stage(GameState.Stage.RAID)
	)
	_quiet_menu_button(raid_btn)
	_menu_cta_v.add_child(raid_btn)

	var phases_btn: Button = UITheme.make_secondary_button("Direkt in Phase 1–5 springen", Vector2(0.0, 48.0), "galaxy")
	phases_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phases_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	phases_btn.pressed.connect(func() -> void:
		_open_modal(_phases_modal, _phases_card)
	)
	_quiet_menu_button(phases_btn)
	_menu_cta_v.add_child(phases_btn)

	var info_div: ColorRect = _make_modal_divider()
	info_div.custom_minimum_size = Vector2(0.0, 1.0)
	info_div.color = Color(0.46, 0.86, 0.88, 0.16)
	_menu_cv.add_child(info_div)

	_build_weekly_challenge_pill(_menu_cv)
	_build_shared_world_chip(_menu_cv)
	_build_idle_toast(_canvas)

	# Bottom Sleek Glossy Action Orb Utility Dock (Gloopedia, Zeitleiste, Einstellungen)
	_dock_pad = MarginContainer.new()
	_dock_pad.add_theme_constant_override("margin_top", 6)
	_dock_pad.add_theme_constant_override("margin_bottom", 16)
	_dock_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_v.add_child(_dock_pad)

	_dock_row = HFlowContainer.new()
	_dock_row.add_theme_constant_override("h_separation", 26)
	_dock_row.add_theme_constant_override("v_separation", 24)
	_dock_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock_pad.add_child(_dock_row)
	_rebuild_dock_orbs()

	_build_new_planet_modal(_canvas)
	_build_phases_modal(_canvas)
	_build_settings_modal(_canvas)
	_consent = OnlineConsent.new()
	_consent.answered.connect(_on_consent_answered)
	_canvas.add_child(_consent)
	SharedWorldManager.online_data_deleted.connect(_on_online_data_deleted)
	_refresh_toggles()
	refresh_idle_and_challenges()


## Quiet buttons are thinner gel, so one action leads.
func _quiet_menu_button(btn: Button) -> void:
	btn.custom_minimum_size.y = 44.0
	btn.add_theme_color_override("font_color", Color(0.80, 0.92, 0.94))
	UITheme.set_gel(btn, GEL_REST, 0.20)


func _format_elapsed_short(elapsed_sec: int) -> String:
	if elapsed_sec <= 0:
		return ""
	var hrs: int = int(elapsed_sec / 3600)
	var mins: int = int((elapsed_sec % 3600) / 60)
	if hrs > 0:
		return "%dh %dm" % [hrs, mins]
	if mins > 0:
		return "%dm" % mins
	return "%ds" % elapsed_sec


func _build_idle_banner(parent: Node) -> void:
	_idle_banner = PanelContainer.new()
	_idle_banner.name = "IdleRewardBanner"
	_idle_banner.visible = false
	var idle_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.040, 0.154, 0.185, 0.88), Color(0.36, 0.95, 0.88, 0.48), 20, 1)
	idle_sb.content_margin_left = 16
	idle_sb.content_margin_right = 16
	idle_sb.content_margin_top = 12
	idle_sb.content_margin_bottom = 12
	idle_sb.shadow_color = Color(0.008, 0.066, 0.079, 0.50)
	idle_sb.shadow_size = 14
	idle_sb.shadow_offset = Vector2(0.0, 4.0)
	_idle_banner.add_theme_stylebox_override("panel", idle_sb)
	parent.add_child(_idle_banner)

	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_idle_banner.add_child(v)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(top_row)

	var star_ic: TextureRect = TextureRect.new()
	star_ic.texture = AssetLib.icon("star", 20)
	star_ic.custom_minimum_size = Vector2(20.0, 20.0)
	star_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	star_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_row.add_child(star_ic)

	_idle_title_lbl = Label.new()
	_idle_title_lbl.text = "Willkommen zurück!"
	_idle_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_idle_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_idle_title_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	_idle_title_lbl.add_theme_font_size_override("font_size", 15)
	_idle_title_lbl.add_theme_color_override("font_color", Color(0.68, 0.98, 0.93))
	_idle_title_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_idle_title_lbl.add_theme_constant_override("shadow_offset_y", 1)
	top_row.add_child(_idle_title_lbl)

	var action_row: HBoxContainer = HBoxContainer.new()
	action_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 10)
	v.add_child(action_row)

	_idle_amounts_lbl = Label.new()
	_idle_amounts_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_idle_amounts_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_idle_amounts_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_idle_amounts_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_idle_amounts_lbl.add_theme_font_size_override("font_size", 13)
	_idle_amounts_lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	action_row.add_child(_idle_amounts_lbl)

	_idle_claim_btn = UITheme.make_primary_button("Einsammeln", Vector2(128.0, 42.0), "check")
	_idle_claim_btn.add_theme_font_size_override("font_size", 13)
	_idle_claim_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_idle_claim_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_idle_claim_btn.pressed.connect(_on_claim_idle_pressed)
	action_row.add_child(_idle_claim_btn)


func _build_idle_toast(canvas: CanvasLayer) -> void:
	_idle_toast = PanelContainer.new()
	_idle_toast.name = "IdleClaimToast"
	_idle_toast.visible = false
	_idle_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_idle_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_idle_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_idle_toast.offset_top = 18.0
	var toast_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.154, 0.185, 0.94), Color(0.36, 0.95, 0.88, 0.56), 18, 1)
	toast_sb.content_margin_left = 18
	toast_sb.content_margin_right = 18
	toast_sb.content_margin_top = 9
	toast_sb.content_margin_bottom = 9
	toast_sb.shadow_color = Color(0.008, 0.088, 0.106, 0.52)
	toast_sb.shadow_size = 12
	toast_sb.shadow_offset = Vector2(0.0, 4.0)
	_idle_toast.add_theme_stylebox_override("panel", toast_sb)
	canvas.add_child(_idle_toast)

	var it_row: HBoxContainer = HBoxContainer.new()
	it_row.name = "IdleToastRow"
	it_row.alignment = BoxContainer.ALIGNMENT_CENTER
	it_row.add_theme_constant_override("separation", 6)
	it_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_idle_toast.add_child(it_row)

	var it_tex: Texture2D = AssetLib.icon("check", 16)
	if it_tex != null:
		var it_ic: TextureRect = TextureRect.new()
		it_ic.name = "IdleToastIcon"
		it_ic.texture = it_tex
		it_ic.custom_minimum_size = Vector2(16.0, 16.0)
		it_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		it_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		it_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		it_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		it_row.add_child(it_ic)

	_idle_toast_lbl = Label.new()
	_idle_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_idle_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_idle_toast_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_idle_toast_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_idle_toast_lbl.add_theme_font_size_override("font_size", 13)
	_idle_toast_lbl.add_theme_color_override("font_color", Color(0.86, 0.99, 0.98))
	_idle_toast_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_idle_toast_lbl.add_theme_constant_override("shadow_offset_y", 1)
	it_row.add_child(_idle_toast_lbl)


func _build_weekly_challenge_pill(parent: Node) -> void:
	_weekly_pill = PanelContainer.new()
	_weekly_pill.name = "WeeklyChallengePill"
	_weekly_pill.visible = false
	_weekly_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weekly_style = UITheme.make_panel_style(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0, 1)
	_weekly_style.set_border_width_all(0)
	_weekly_style.content_margin_left = 4
	_weekly_style.content_margin_right = 4
	_weekly_style.content_margin_top = 2
	_weekly_style.content_margin_bottom = 2
	_weekly_style.shadow_size = 0
	_weekly_pill.add_theme_stylebox_override("panel", _weekly_style)
	parent.add_child(_weekly_pill)

	var wp_v: VBoxContainer = VBoxContainer.new()
	wp_v.add_theme_constant_override("separation", 5)
	_weekly_pill.add_child(wp_v)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	wp_v.add_child(row)

	_weekly_icon = TextureRect.new()
	_weekly_icon.texture = AssetLib.icon("star", 16)
	_weekly_icon.custom_minimum_size = Vector2(16.0, 16.0)
	_weekly_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_weekly_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weekly_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_weekly_icon)

	_weekly_lbl = Label.new()
	_weekly_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weekly_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weekly_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_weekly_lbl.add_theme_font_size_override("font_size", 12)
	_weekly_lbl.add_theme_color_override("font_color", Color(0.82, 0.96, 0.98, 0.96))
	_weekly_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_weekly_lbl.add_theme_constant_override("shadow_offset_y", 1)
	row.add_child(_weekly_lbl)

	var bar_holder: Control = Control.new()
	bar_holder.custom_minimum_size = Vector2(0.0, 3.0)
	bar_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wp_v.add_child(bar_holder)

	_weekly_bar_track = ColorRect.new()
	_weekly_bar_track.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weekly_bar_track.color = Color(0.36, 0.72, 0.88, 0.18)
	_weekly_bar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_holder.add_child(_weekly_bar_track)

	_weekly_bar_fill = ColorRect.new()
	_weekly_bar_fill.anchor_left = 0.0
	_weekly_bar_fill.anchor_top = 0.0
	_weekly_bar_fill.anchor_bottom = 1.0
	_weekly_bar_fill.anchor_right = 0.0
	_weekly_bar_fill.color = Color(0.36, 0.95, 0.88, 0.86)
	_weekly_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_holder.add_child(_weekly_bar_fill)


func _build_shared_world_chip(parent: Node) -> void:
	_sw_status_chip = Button.new()
	_sw_status_chip.name = "SharedWorldStatusChip"
	_sw_status_chip.custom_minimum_size = Vector2(0.0, 32.0)
	_sw_status_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sw_status_chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_sw_status_chip.tooltip_text = "Shared-World-Einstellungen öffnen"

	UITheme._set_bare_styles(_sw_status_chip, 10.0, 4.0)
	UITheme.set_gel(_sw_status_chip, GEL_REST, 0.30, 16.0)
	_sw_status_chip.pressed.connect(func() -> void:
		_refresh_toggles()
		_open_modal(_settings_modal, _settings_card)
	)
	parent.add_child(_sw_status_chip)

	var inner: MarginContainer = MarginContainer.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("margin_left", 10)
	inner.add_theme_constant_override("margin_right", 10)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sw_status_chip.add_child(inner)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(row)

	_sw_status_dot = Panel.new()
	_sw_status_dot.name = "SwStatusDot"
	_sw_status_dot.custom_minimum_size = Vector2(8.0, 8.0)
	_sw_status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sw_status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sw_dot_style = StyleBoxFlat.new()
	_sw_dot_style.bg_color = UITheme.TEXT_MUTED
	_sw_dot_style.set_corner_radius_all(4)
	_sw_dot_style.anti_aliasing = true
	_sw_dot_style.shadow_color = Color(0.56, 0.70, 0.80, 0.35)
	_sw_dot_style.shadow_size = 3
	_sw_status_dot.add_theme_stylebox_override("panel", _sw_dot_style)
	row.add_child(_sw_status_dot)

	_sw_status_lbl = Label.new()
	_sw_status_lbl.text = "Offline · Bots"
	_sw_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sw_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sw_status_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_sw_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sw_status_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_sw_status_lbl.add_theme_font_size_override("font_size", 12)
	_sw_status_lbl.add_theme_color_override("font_color", Color(0.80, 0.92, 0.97, 0.94))
	_sw_status_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_sw_status_lbl.add_theme_constant_override("shadow_offset_y", 1)
	row.add_child(_sw_status_lbl)

	var gear_ic: TextureRect = TextureRect.new()
	gear_ic.texture = AssetLib.icon("gear", 12)
	gear_ic.custom_minimum_size = Vector2(12.0, 12.0)
	gear_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gear_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gear_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gear_ic)

	_refresh_shared_world_status()


func _on_shared_world_connection_changed(_arg0: Variant = null, _arg1: Variant = null, _arg2: Variant = null) -> void:
	_refresh_shared_world_status()


func _on_inbox_received(_summary: Dictionary) -> void:
	refresh_idle_and_challenges()


func _refresh_shared_world_status() -> void:
	if _sw_status_chip == null or not is_instance_valid(_sw_status_chip):
		return
	var enabled: bool = GameState.online_enabled
	var is_online: bool = false
	var is_connecting: bool = false
	var code_needed: bool = false
	var peer_count: int = 0
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if enabled and swm != null and is_instance_valid(swm):
		if swm.has_method("get_status_badge"):
			var badge_v: Variant = swm.call("get_status_badge")
			if badge_v is Dictionary:
				var bd: Dictionary = badge_v
				is_online = bool(bd.get("online", false))
				is_connecting = bool(bd.get("connecting", false))
				code_needed = bool(bd.get("code_needed", false))
				# Background retries stay silent once an attempt has failed.
				if is_online:
					_sw_attempt_failed = false
				elif is_connecting:
					_sw_attempt_seen = true
					is_connecting = not _sw_attempt_failed
				elif _sw_attempt_seen:
					_sw_attempt_failed = true
				peer_count = maxi(0, int(bd.get("count", 0)) + (1 if is_online else 0))
		else:
			if swm.get("is_online") != null:
				is_online = bool(swm.get("is_online"))
			if swm.has_method("get_online_count"):
				peer_count = maxi(0, int(swm.call("get_online_count")))

	var status_txt: String = "Nur Bots"
	var dot_col: Color = Color(0.56, 0.70, 0.80, 0.82)
	var lbl_col: Color = Color(0.76, 0.88, 0.95, 0.88)

	if enabled:
		if is_online:
			status_txt = ("Online (%d)" % peer_count) if peer_count > 0 else "Online"
			dot_col = Color(0.24, 0.96, 0.72, 1.0)
			lbl_col = Color(0.84, 0.99, 0.95, 0.98)
		elif is_connecting:
			status_txt = "Verbinde…"
			dot_col = Color(0.36, 0.90, 0.98, 0.95)
			lbl_col = Color(0.82, 0.95, 1.0, 0.94)
		else:
			status_txt = "Zugangscode nötig" if code_needed else "Offline · Bots"
			dot_col = UITheme.ACCENT_AMBER

	if _sw_dot_style != null:
		_sw_dot_style.bg_color = dot_col
		_sw_dot_style.shadow_color = Color(dot_col.r, dot_col.g, dot_col.b, 0.48)
		if _sw_status_dot != null and is_instance_valid(_sw_status_dot):
			_sw_status_dot.queue_redraw()
	if _sw_status_lbl != null and is_instance_valid(_sw_status_lbl):
		_sw_status_lbl.text = status_txt
		_sw_status_lbl.add_theme_color_override("font_color", lbl_col)
	UITheme.set_gel(_sw_status_chip, GEL_REST.lerp(dot_col, 0.45), 0.34 if is_online else 0.24, 16.0)


func refresh_idle_and_challenges() -> void:
	if _idle_banner != null and is_instance_valid(_idle_banner):
		var rew: Dictionary = GameState.pending_idle_reward
		var has_idle: bool = (not rew.is_empty()) and (not bool(rew.get("claimed", false)))
		var inbox: Dictionary = SharedWorldManager.get_inbox()
		var has_reward: bool = has_idle or not inbox.is_empty()
		_idle_banner.visible = has_reward
		if _idle_claim_btn != null and is_instance_valid(_idle_claim_btn):
			_idle_claim_btn.disabled = not has_reward
		if has_reward:
			var dna_r: int = _safe_nonneg_int(rew.get("dna", 0))
			var food_r: int = _safe_nonneg_int(rew.get("food", 0))
			var sb_r: int = _safe_nonneg_int(rew.get("sporebucks", 0))
			var el_s: String = _format_elapsed_short(_safe_nonneg_int(rew.get("elapsed_sec", 0)))
			if _idle_title_lbl != null and is_instance_valid(_idle_title_lbl):
				_idle_title_lbl.text = "Willkommen zurück!" + (" · " + el_s if not el_s.is_empty() else "")
			var parts: PackedStringArray = PackedStringArray()
			if dna_r > 0:
				parts.append("+%d DNA" % dna_r)
			if food_r > 0:
				parts.append("+%d Nahrung" % food_r)
			if sb_r > 0:
				parts.append("+%d LM" % sb_r)
			if has_idle and parts.is_empty():
				parts.append("Evolutions-Bonus bereit")
			var lines: PackedStringArray = PackedStringArray()
			if not inbox.is_empty():
				var news: String = SharedWorldManager.inbox_text(inbox)
				var inbox_dna: int = _safe_nonneg_int(inbox.get("dna", 0))
				lines.append(news + (" · +%d DNA" % inbox_dna if inbox_dna > 0 else ""))
			if not parts.is_empty():
				lines.append(" · ".join(parts))
			if _idle_amounts_lbl != null and is_instance_valid(_idle_amounts_lbl):
				_idle_amounts_lbl.text = "\n".join(lines)

	if _weekly_pill != null and is_instance_valid(_weekly_pill) and _weekly_lbl != null and is_instance_valid(_weekly_lbl):
		var chs: Array[Dictionary] = GameState.get_weekly_challenges("")
		if chs.is_empty():
			_weekly_pill.visible = false
		else:
			var done_count: int = 0
			var active_item: Dictionary = {}
			for c: Dictionary in chs:
				var is_done: bool = bool(c.get("done", c.get("completed", c.get("claimed", false))))
				if is_done:
					done_count += 1
				elif active_item.is_empty():
					active_item = c
			var all_done: bool = active_item.is_empty()
			var ratio: float = 1.0
			if all_done:
				_weekly_lbl.text = "Wochen-Challenge: Alle %d erledigt" % chs.size()
				_weekly_lbl.add_theme_color_override("font_color", Color(0.68, 0.99, 0.92, 0.98))
				if _weekly_icon != null and is_instance_valid(_weekly_icon):
					_weekly_icon.texture = AssetLib.icon("check", 16)
			else:
				var c_title: String = str(active_item.get("title", active_item.get("name", active_item.get("label", "Aktive Aufgabe")))).strip_edges()
				if c_title.is_empty():
					c_title = "Aktive Aufgabe"
				var cur_p: int = _safe_nonneg_int(active_item.get("progress", active_item.get("current", 0)))
				var tgt_p: int = maxi(1, _safe_nonneg_int(active_item.get("target", active_item.get("goal", 1))))
				ratio = clampf(float(cur_p) / float(tgt_p), 0.0, 1.0)
				_weekly_lbl.text = "Woche %d/%d · %s (%d/%d)" % [done_count, chs.size(), c_title, cur_p, tgt_p]
				_weekly_lbl.add_theme_color_override("font_color", Color(0.82, 0.96, 0.98, 0.96))
				if _weekly_icon != null and is_instance_valid(_weekly_icon):
					var ch_ic_name: String = str(active_item.get("icon", "star")).strip_edges()
					var ch_tex: Texture2D = AssetLib.icon(ch_ic_name, 16)
					_weekly_icon.texture = ch_tex if ch_tex != null else AssetLib.icon("star", 16)
					_weekly_icon.modulate = Color.WHITE
			if _weekly_bar_fill != null and is_instance_valid(_weekly_bar_fill):
				_weekly_bar_fill.anchor_right = ratio
				_weekly_bar_fill.color = Color(0.36, 0.95, 0.88, 0.94 if all_done else 0.78)
			_weekly_pill.visible = true


func _on_claim_idle_pressed() -> void:
	var claimed: Dictionary = GameState.claim_idle_reward()
	var inbox: Dictionary = SharedWorldManager.claim_inbox()
	if claimed.is_empty() and inbox.is_empty():
		if _idle_banner != null and is_instance_valid(_idle_banner):
			_idle_banner.visible = false
		return
	if _idle_claim_btn != null and is_instance_valid(_idle_claim_btn):
		_idle_claim_btn.disabled = true
	AudioSynth.play_idle_claim()
	TouchInput.vibrate(18)

	var parts: PackedStringArray = PackedStringArray()
	var dna_r: int = _safe_nonneg_int(claimed.get("dna", 0)) + _safe_nonneg_int(inbox.get("dna", 0))
	var food_r: int = _safe_nonneg_int(claimed.get("food", 0))
	var sb_r: int = _safe_nonneg_int(claimed.get("sporebucks", 0))
	if dna_r > 0:
		parts.append("+%d DNA" % dna_r)
	if food_r > 0:
		parts.append("+%d Nahrung" % food_r)
	if sb_r > 0:
		parts.append("+%d LM" % sb_r)
	var toast_txt: String = (" · ".join(parts)) if not parts.is_empty() else "Eingesammelt!"

	if _idle_tween != null and is_instance_valid(_idle_tween):
		_idle_tween.kill()
		_idle_tween = null

	if not is_inside_tree():
		if _idle_banner != null and is_instance_valid(_idle_banner):
			_idle_banner.visible = false
		return
	_idle_tween = create_tween()
	if _idle_tween == null:
		if _idle_banner != null and is_instance_valid(_idle_banner):
			_idle_banner.visible = false
		return
	_idle_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	if _idle_banner != null and is_instance_valid(_idle_banner) and _idle_banner.visible:
		_idle_banner.pivot_offset = _idle_banner.size * 0.5
		_idle_tween.tween_property(_idle_banner, "modulate:a", 0.0, 0.22)
		_idle_tween.parallel().tween_property(_idle_banner, "scale", Vector2(0.92, 0.92), 0.22)
		_idle_tween.tween_callback(func() -> void:
			if _idle_banner != null and is_instance_valid(_idle_banner):
				_idle_banner.visible = false
				_idle_banner.modulate = Color.WHITE
				_idle_banner.scale = Vector2.ONE
				# Something new may have arrived during the animation.
				refresh_idle_and_challenges()
		)

	if _idle_toast != null and is_instance_valid(_idle_toast) and _idle_toast_lbl != null and is_instance_valid(_idle_toast_lbl):
		_idle_toast_lbl.text = toast_txt
		_idle_toast.visible = true
		_idle_toast.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_idle_tween.parallel().tween_property(_idle_toast, "modulate:a", 1.0, 0.16)
		_idle_tween.tween_interval(1.6)
		_idle_tween.tween_property(_idle_toast, "modulate:a", 0.0, 0.28)
		_idle_tween.tween_callback(func() -> void:
			if _idle_toast != null and is_instance_valid(_idle_toast):
				_idle_toast.visible = false
				_idle_toast.modulate = Color.WHITE
		)


func _rebuild_dock_orbs() -> void:
	if _dock_row == null or not is_instance_valid(_dock_row):
		return
	var orb_d: float = UITheme.get_orb_diameter(58.0)
	if not is_finite(orb_d) or orb_d <= 0.0:
		orb_d = 58.0
	if absf(orb_d - _last_dock_diam) < 0.5 and _dock_row.get_child_count() > 0:
		return
	_last_dock_diam = orb_d
	for ch: Node in _dock_row.get_children():
		ch.queue_free()

	var gloop_orb: Button = UITheme.make_action_orb("planet", "Gloopedia", Color(0.22, 0.80, 0.94), orb_d)
	gloop_orb.tooltip_text = "Gloopedia-Archiv öffnen"
	gloop_orb.pressed.connect(func() -> void:
		if _canvas == null or not is_instance_valid(_canvas):
			return
		if _gloopedia_modal == null or not is_instance_valid(_gloopedia_modal):
			_gloopedia_modal = GloopediaModal.new()
			_canvas.add_child(_gloopedia_modal)
		_gloopedia_modal.visible = true
	)
	_dock_row.add_child(gloop_orb)

	var time_orb: Button = UITheme.make_action_orb("timeline", "Zeitleiste", Color(0.24, 0.88, 0.80), orb_d)
	time_orb.tooltip_text = "Evolutions-Zeitleiste öffnen"
	time_orb.pressed.connect(func() -> void:
		if _canvas == null or not is_instance_valid(_canvas):
			return
		if _timeline_modal == null or not is_instance_valid(_timeline_modal):
			_timeline_modal = TimelineModal.new()
			_canvas.add_child(_timeline_modal)
		_timeline_modal.refresh()
		_timeline_modal.visible = true
	)
	_dock_row.add_child(time_orb)

	var set_orb: Button = UITheme.make_action_orb("gear", "Optionen", Color(0.36, 0.68, 0.92), orb_d)
	set_orb.tooltip_text = "Einstellungen öffnen"
	set_orb.pressed.connect(func() -> void:
		_refresh_toggles()
		_open_modal(_settings_modal, _settings_card)
	)
	_dock_row.add_child(set_orb)


func _open_new_planet_modal() -> void:
	_chosen_diet = "herbivore"
	_chosen_diff = "normal"
	_chosen_start_stage = GameState.Stage.CELL
	_refresh_new_planet_ui()
	_open_modal(_new_planet_modal, _new_planet_card)


func _make_modal_header_icon(node_name: String, icon_name: String) -> TextureRect:
	var tex: Texture2D = AssetLib.icon(icon_name, 22)
	if tex == null:
		return null
	var ic: TextureRect = TextureRect.new()
	ic.name = node_name
	ic.texture = tex
	ic.custom_minimum_size = Vector2(22.0, 22.0)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


func _make_field_label_row(row_name: String, icon_name: String, icon_node_name: String, text: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = row_name
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 5)

	var ic: TextureRect = TextureRect.new()
	ic.name = icon_node_name
	ic.texture = AssetLib.icon(icon_name, 13)
	ic.custom_minimum_size = Vector2(13.0, 13.0)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)

	var lbl: Label = Label.new()
	lbl.text = text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	row.add_child(lbl)
	return row


func _build_new_planet_modal(canvas: CanvasLayer) -> void:
	_new_planet_modal = ColorRect.new()
	_new_planet_modal.theme = UITheme.build_global_theme()
	_new_planet_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_new_planet_modal.color = Color(0.02, 0.04, 0.09, 0.84)
	_new_planet_modal.visible = false
	_new_planet_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(_new_planet_modal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_new_planet_modal.add_child(center)

	_new_planet_card = PanelContainer.new()
	var np_style: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.92), Color(0.34, 0.88, 0.94, 0.42), 22, 1)
	np_style.content_margin_left = 18
	np_style.content_margin_right = 18
	np_style.content_margin_top = 14
	np_style.content_margin_bottom = 14
	_apply_glass_finish(np_style, Color(0.01, 0.04, 0.10, 0.56), 18, Vector2(0.0, 6.0))
	_new_planet_card.add_theme_stylebox_override("panel", np_style)
	center.add_child(_new_planet_card)

	var outer_v: VBoxContainer = VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 10)
	_new_planet_card.add_child(outer_v)

	var hdr_r: HBoxContainer = HBoxContainer.new()
	hdr_r.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_r.add_theme_constant_override("separation", 8)
	outer_v.add_child(hdr_r)
	var np_ic: TextureRect = _make_modal_header_icon("NewPlanetHeaderIcon", "planet")
	if np_ic != null:
		hdr_r.add_child(np_ic)
	var hdr: Label = Label.new()
	hdr.text = "NEUEN PLANETEN BESIEDELN"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_theme_font_override("font", UITheme.get_display_font(650))
	hdr.add_theme_font_size_override("font_size", 19)
	hdr.add_theme_color_override("font_color", Color(0.88, 0.99, 1.0))
	hdr.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	hdr.add_theme_constant_override("shadow_offset_y", 1)
	hdr_r.add_child(hdr)

	var close_b: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	close_b.tooltip_text = "Schließen"
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_b.pressed.connect(func() -> void: _close_modal(_new_planet_modal))
	hdr_r.add_child(close_b)

	outer_v.add_child(_make_modal_divider())

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_v.add_child(scroll)

	var np_scroll_pad: MarginContainer = MarginContainer.new()
	np_scroll_pad.name = "NewPlanetScrollPad"
	np_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	np_scroll_pad.add_theme_constant_override("margin_left", 2)
	np_scroll_pad.add_theme_constant_override("margin_right", 10)
	np_scroll_pad.add_theme_constant_override("margin_top", 2)
	np_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(np_scroll_pad)

	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	np_scroll_pad.add_child(v)

	var name_row: HBoxContainer = HBoxContainer.new()
	name_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_theme_constant_override("separation", 10)
	v.add_child(name_row)

	var sp_col: VBoxContainer = VBoxContainer.new()
	sp_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_col.custom_minimum_size = Vector2(130.0, 0.0)
	sp_col.add_theme_constant_override("separation", 4)
	name_row.add_child(sp_col)

	sp_col.add_child(_make_field_label_row("NewPlanetSpeciesRow", "dna", "NewPlanetSpeciesIcon", "Spezies"))

	_species_edit = LineEdit.new()
	_species_edit.text = "Gloopito"
	_species_edit.placeholder_text = "Speziesname"
	_species_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_species_edit.custom_minimum_size = Vector2(0.0, 44.0)
	_species_edit.add_theme_constant_override("minimum_character_width", 0)
	_species_edit.add_theme_font_override("font", UITheme.get_ui_font(650))
	_species_edit.add_theme_font_size_override("font_size", 15)
	sp_col.add_child(_species_edit)

	var pl_col: VBoxContainer = VBoxContainer.new()
	pl_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pl_col.custom_minimum_size = Vector2(130.0, 0.0)
	pl_col.add_theme_constant_override("separation", 4)
	name_row.add_child(pl_col)

	pl_col.add_child(_make_field_label_row("NewPlanetWorldRow", "planet", "NewPlanetWorldIcon", "Planet"))

	_planet_edit = LineEdit.new()
	_planet_edit.text = "Gloopia"
	_planet_edit.placeholder_text = "Planetenname"
	_planet_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planet_edit.custom_minimum_size = Vector2(0.0, 44.0)
	_planet_edit.add_theme_constant_override("minimum_character_width", 0)
	_planet_edit.add_theme_font_override("font", UITheme.get_ui_font(650))
	_planet_edit.add_theme_font_size_override("font_size", 15)
	pl_col.add_child(_planet_edit)

	v.add_child(_make_field_label_row("NewPlanetDietRow", "leaf", "NewPlanetDietIcon", "Ernährung"))

	var diet_row: HFlowContainer = HFlowContainer.new()
	diet_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diet_row.add_theme_constant_override("h_separation", 8)
	diet_row.add_theme_constant_override("v_separation", 8)
	v.add_child(diet_row)

	_diet_herb_btn = UITheme.make_secondary_button("Pflanzenfresser (Grün)", Vector2(204.0, 46.0), "leaf")
	_diet_herb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diet_herb_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diet_herb_btn.add_theme_font_size_override("font_size", 14)
	_diet_herb_btn.tooltip_text = "Als Pflanzenfresser starten"
	_diet_herb_btn.pressed.connect(func() -> void:
		_chosen_diet = "herbivore"
		_refresh_new_planet_ui()
	)
	diet_row.add_child(_diet_herb_btn)

	_diet_carn_btn = UITheme.make_secondary_button("Fleischfresser (Rot)", Vector2(204.0, 46.0), "meat")
	_diet_carn_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diet_carn_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diet_carn_btn.add_theme_font_size_override("font_size", 14)
	_diet_carn_btn.tooltip_text = "Als Fleischfresser starten"
	_diet_carn_btn.pressed.connect(func() -> void:
		_chosen_diet = "carnivore"
		_refresh_new_planet_ui()
	)
	diet_row.add_child(_diet_carn_btn)

	_diff_btn = UITheme.make_secondary_button("Schwierigkeit: Normal", Vector2(0.0, 46.0), "star")
	_diff_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diff_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diff_btn.pressed.connect(func() -> void:
		if _chosen_diff == "easy":
			_chosen_diff = "normal"
		elif _chosen_diff == "normal":
			_chosen_diff = "hard"
		else:
			_chosen_diff = "easy"
		_refresh_new_planet_ui()
	)
	v.add_child(_diff_btn)

	var start_btn: Button = UITheme.make_primary_button("Tropfen fallen lassen", Vector2(0.0, 54.0), "play")
	start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	start_btn.pressed.connect(func() -> void:
		_close_modal(_new_planet_modal)
		var sp_txt: String = _species_edit.text.strip_edges() if (_species_edit != null and is_instance_valid(_species_edit)) else "Gloopito"
		var pl_txt: String = _planet_edit.text.strip_edges() if (_planet_edit != null and is_instance_valid(_planet_edit)) else "Gloopia"
		if sp_txt.is_empty():
			sp_txt = "Gloopito"
		if pl_txt.is_empty():
			pl_txt = "Gloopia"
		var start_stage: int = _chosen_start_stage
		if start_stage < GameState.Stage.CELL or start_stage > GameState.Stage.SPACE:
			start_stage = GameState.Stage.CELL
		GameState.configure_new_planet_game(sp_txt, pl_txt, _chosen_diet, _chosen_diff)
		SharedWorldManager.apply_inbox_credit()
		GameState.play_story_cutscene("meteor_intro", start_stage)
	)
	v.add_child(start_btn)
	_refresh_new_planet_ui()


func _apply_diet_pill_style(btn: Button, selected: bool, is_carn: bool) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var accent: Color = Color(0.94, 0.34, 0.30) if is_carn else Color(0.10, 0.80, 0.70)
	UITheme.set_gel(btn, accent if selected else GEL_REST, 0.92 if selected else 0.42)


func _refresh_new_planet_ui() -> void:
	if _diet_herb_btn != null and is_instance_valid(_diet_herb_btn):
		var herb_sel: bool = _chosen_diet == "herbivore"
		_diet_herb_btn.text = "Pflanzenfresser (Grün)"
		_apply_diet_pill_style(_diet_herb_btn, herb_sel, false)
	if _diet_carn_btn != null and is_instance_valid(_diet_carn_btn):
		var carn_sel: bool = _chosen_diet == "carnivore"
		_diet_carn_btn.text = "Fleischfresser (Rot)"
		_apply_diet_pill_style(_diet_carn_btn, carn_sel, true)
	if _diff_btn != null and is_instance_valid(_diff_btn):
		var dl: String = "Leicht" if _chosen_diff == "easy" else ("Schwer" if _chosen_diff == "hard" else "Normal")
		_diff_btn.text = "Schwierigkeit: " + dl
		var diff_ic: String = "shield" if _chosen_diff == "easy" else ("combat" if _chosen_diff == "hard" else "star")
		var diff_tex: Texture2D = AssetLib.icon(diff_ic, 22)
		if diff_tex != null:
			_diff_btn.icon = diff_tex


func _build_phases_modal(canvas: CanvasLayer) -> void:
	_phases_modal = ColorRect.new()
	_phases_modal.theme = UITheme.build_global_theme()
	_phases_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_phases_modal.color = Color(0.02, 0.04, 0.09, 0.84)
	_phases_modal.visible = false
	_phases_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(_phases_modal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_phases_modal.add_child(center)

	_phases_card = PanelContainer.new()
	var ph_style: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.92), Color(0.34, 0.88, 0.94, 0.42), 22, 1)
	ph_style.content_margin_left = 18
	ph_style.content_margin_right = 18
	ph_style.content_margin_top = 14
	ph_style.content_margin_bottom = 14
	_apply_glass_finish(ph_style, Color(0.01, 0.04, 0.10, 0.56), 18, Vector2(0.0, 6.0))
	_phases_card.add_theme_stylebox_override("panel", ph_style)
	center.add_child(_phases_card)

	var outer_v: VBoxContainer = VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 10)
	_phases_card.add_child(outer_v)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_row.add_theme_constant_override("separation", 8)
	outer_v.add_child(hdr_row)
	var ph_ic: TextureRect = _make_modal_header_icon("PhasesHeaderIcon", "galaxy")
	if ph_ic != null:
		hdr_row.add_child(ph_ic)
	var hdr: Label = Label.new()
	hdr.text = "EVOLUTIONSPHASE WÄHLEN"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_theme_font_override("font", UITheme.get_display_font(650))
	hdr.add_theme_font_size_override("font_size", 19)
	hdr.add_theme_color_override("font_color", Color(0.88, 0.99, 1.0))
	hdr.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	hdr.add_theme_constant_override("shadow_offset_y", 1)
	hdr_row.add_child(hdr)

	var close_b: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	close_b.tooltip_text = "Schließen"
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_b.pressed.connect(func() -> void: _close_modal(_phases_modal))
	hdr_row.add_child(close_b)

	outer_v.add_child(_make_modal_divider())

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_v.add_child(scroll)

	var phases_scroll_pad: MarginContainer = MarginContainer.new()
	phases_scroll_pad.name = "PhasesScrollPad"
	phases_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phases_scroll_pad.add_theme_constant_override("margin_left", 2)
	phases_scroll_pad.add_theme_constant_override("margin_right", 10)
	phases_scroll_pad.add_theme_constant_override("margin_top", 2)
	phases_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(phases_scroll_pad)

	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	phases_scroll_pad.add_child(v)

	var stages: Array[Array] = [
		["1. Zelle", "Urozean & DNA", GameState.Stage.CELL, "dna"],
		["2. Kreatur", "Biom, Fossilien & Rudel", GameState.Stage.CREATURE, "leaf"],
		["3. Stamm", "Dorf, Konzerte & Raids", GameState.Stage.TRIBAL, "tribe"],
		["4. Zivilisation", "Globus, Städte & Diplomatie", GameState.Stage.CIV, "city"],
		["5. Weltraum", "Sterne, Terraforming & Kern", GameState.Stage.SPACE, "ufo"],
	]
	for entry: Array in stages:
		var title_t: String = str(entry[0])
		var desc_t: String = str(entry[1])
		var target_stage: int = int(entry[2])
		var ic_name: String = str(entry[3])
		var b: Button
		if GameState.current_stage == target_stage:
			b = UITheme.make_primary_button("%s — %s" % [title_t, desc_t], Vector2(0.0, 52.0), ic_name)
		else:
			b = UITheme.make_secondary_button("%s — %s" % [title_t, desc_t], Vector2(0.0, 52.0), ic_name)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void:
			_close_modal(_phases_modal)
			if target_stage >= GameState.Stage.CELL and target_stage <= GameState.Stage.SPACE:
				_load_savegame_once()
				GameState.go_to_stage(target_stage)
		)
		v.add_child(b)


func _build_settings_modal(canvas: CanvasLayer) -> void:
	_settings_modal = ColorRect.new()
	_settings_modal.theme = UITheme.build_global_theme()
	_settings_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_modal.color = Color(0.02, 0.04, 0.09, 0.84)
	_settings_modal.visible = false
	_settings_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(_settings_modal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_modal.add_child(center)

	_settings_card = PanelContainer.new()
	var st_style: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.92), Color(0.34, 0.88, 0.94, 0.42), 22, 1)
	st_style.content_margin_left = 18
	st_style.content_margin_right = 18
	st_style.content_margin_top = 14
	st_style.content_margin_bottom = 14
	_apply_glass_finish(st_style, Color(0.01, 0.04, 0.10, 0.56), 18, Vector2(0.0, 6.0))
	_settings_card.add_theme_stylebox_override("panel", st_style)
	center.add_child(_settings_card)

	var outer_v: VBoxContainer = VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 10)
	_settings_card.add_child(outer_v)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_row.add_theme_constant_override("separation", 8)
	outer_v.add_child(hdr_row)
	var st_ic: TextureRect = _make_modal_header_icon("SettingsHeaderIcon", "gear")
	if st_ic != null:
		hdr_row.add_child(st_ic)
	var hdr: Label = Label.new()
	hdr.text = "EINSTELLUNGEN"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_theme_font_override("font", UITheme.get_display_font(650))
	hdr.add_theme_font_size_override("font_size", 19)
	hdr.add_theme_color_override("font_color", Color(0.88, 0.99, 1.0))
	hdr.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	hdr.add_theme_constant_override("shadow_offset_y", 1)
	hdr_row.add_child(hdr)

	var close_b: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	close_b.tooltip_text = "Schließen"
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_b.pressed.connect(func() -> void: _close_modal(_settings_modal))
	hdr_row.add_child(close_b)

	outer_v.add_child(_make_modal_divider())

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_v.add_child(scroll)

	var settings_scroll_pad: MarginContainer = MarginContainer.new()
	settings_scroll_pad.name = "SettingsScrollPad"
	settings_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_scroll_pad.add_theme_constant_override("margin_left", 2)
	settings_scroll_pad.add_theme_constant_override("margin_right", 10)
	settings_scroll_pad.add_theme_constant_override("margin_top", 2)
	settings_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(settings_scroll_pad)

	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	settings_scroll_pad.add_child(v)

	_control_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "radar")
	_control_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_control_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_control_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_control_btn.pressed.connect(func() -> void:
		GameState.control_mode = "joystick" if GameState.control_mode == "drag" else "drag"
		TouchInput.refresh_mode()
		_refresh_toggles()
	)
	v.add_child(_control_btn)

	_orient_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "planet")
	_orient_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_orient_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_orient_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_orient_btn.pressed.connect(func() -> void:
		var next_mode: String = "adaptive_landscape"
		if GameState.orientation_mode == "adaptive_landscape":
			next_mode = "auto_rotate"
		elif GameState.orientation_mode == "auto_rotate":
			next_mode = "portrait"
		LayoutManager.apply_orientation_mode(next_mode)
		_refresh_toggles()
	)
	v.add_child(_orient_btn)

	_audio_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "sing")
	_audio_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_audio_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_audio_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_audio_btn.pressed.connect(func() -> void:
		AudioSynth.muted = not AudioSynth.muted
		_refresh_toggles()
	)
	v.add_child(_audio_btn)
	v.add_child(GraphicsPanel.new())

	v.add_child(_make_modal_divider())

	var sw_hdr_row: HBoxContainer = HBoxContainer.new()
	sw_hdr_row.name = "SettingsSharedWorldRow"
	sw_hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw_hdr_row.add_theme_constant_override("separation", 6)
	v.add_child(sw_hdr_row)

	var sw_hdr_ic: TextureRect = TextureRect.new()
	sw_hdr_ic.name = "SettingsSharedWorldIcon"
	sw_hdr_ic.texture = AssetLib.icon("galaxy", 14)
	sw_hdr_ic.custom_minimum_size = Vector2(14.0, 14.0)
	sw_hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sw_hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sw_hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw_hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw_hdr_row.add_child(sw_hdr_ic)

	var sw_hdr: Label = Label.new()
	sw_hdr.text = "MIT ANDEREN SPIELEN"
	sw_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw_hdr.add_theme_font_override("font", UITheme.get_display_font(650))
	sw_hdr.add_theme_font_size_override("font_size", 12)
	sw_hdr.add_theme_color_override("font_color", Color(0.36, 0.95, 0.88, 0.92))
	sw_hdr_row.add_child(sw_hdr)

	_world_mode_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "galaxy")
	_world_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_world_mode_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_world_mode_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_world_mode_btn.pressed.connect(func() -> void:
		if GameState.online_enabled:
			_set_online(false)
		else:
			_consent.ask(SharedWorldManager.server_url)
	)
	v.add_child(_world_mode_btn)

	v.add_child(_make_field_label_row("SettingsHandleRow", "tribe", "SettingsHandleIcon", "Spielername (@Handle)"))

	_handle_edit = LineEdit.new()
	_handle_edit.text = GameState.player_handle
	_handle_edit.placeholder_text = "@Spieler"
	_handle_edit.max_length = GameState.MAX_PLAYER_HANDLE_LEN
	_handle_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_handle_edit.custom_minimum_size = Vector2(0.0, 40.0)
	_handle_edit.add_theme_constant_override("minimum_character_width", 0)
	_handle_edit.add_theme_font_override("font", UITheme.get_ui_font(650))
	_handle_edit.add_theme_font_size_override("font_size", 14)
	v.add_child(_handle_edit)

	v.add_child(_make_field_label_row("SettingsServerUrlRow", "radar", "SettingsServerUrlIcon", "Server-URL"))

	_server_url_edit = LineEdit.new()
	_server_url_edit.text = GameState.server_url
	_server_url_edit.placeholder_text = "https://..."
	_server_url_edit.max_length = GameState.MAX_SERVER_URL_LEN
	_server_url_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_server_url_edit.custom_minimum_size = Vector2(0.0, 40.0)
	_server_url_edit.add_theme_constant_override("minimum_character_width", 0)
	_server_url_edit.add_theme_font_override("font", UITheme.get_ui_font(650))
	_server_url_edit.add_theme_font_size_override("font_size", 14)
	v.add_child(_server_url_edit)

	v.add_child(_make_field_label_row("SettingsAccessCodeRow", "shield", "SettingsAccessCodeIcon", "Zugangscode (nur für private Server)"))
	_access_code_edit = LineEdit.new()
	_access_code_edit.text = SharedWorldManager.get_access_code()
	_access_code_edit.placeholder_text = "Leer lassen, wenn keiner nötig ist"
	_access_code_edit.secret = true
	_access_code_edit.max_length = SharedWorldManager.MAX_ACCESS_CODE_LENGTH
	_access_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_access_code_edit.custom_minimum_size = Vector2(0.0, 40.0)
	_access_code_edit.add_theme_constant_override("minimum_character_width", 0)
	_access_code_edit.add_theme_font_override("font", UITheme.get_ui_font(650))
	_access_code_edit.add_theme_font_size_override("font_size", 14)
	v.add_child(_access_code_edit)

	_connect_btn = UITheme.make_primary_button("Verbinden", Vector2(0.0, 44.0), "play")
	_connect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_connect_btn.pressed.connect(_on_shared_world_connect_pressed)
	v.add_child(_connect_btn)

	_sw_url_feedback_lbl = Label.new()
	_sw_url_feedback_lbl.name = "SwUrlFeedbackLabel"
	_sw_url_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sw_url_feedback_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_sw_url_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_sw_url_feedback_lbl.visible = false
	v.add_child(_sw_url_feedback_lbl)

	_forget_btn = UITheme.make_secondary_button("Meine Online-Daten löschen", Vector2(0.0, 46.0), "close")
	_forget_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_forget_btn.pressed.connect(_on_forget_pressed)
	v.add_child(_forget_btn)

	v.add_child(_make_modal_divider())

	var spike_btn: Button = UITheme.make_secondary_button("Entwickler: Orientierungs-Spike", Vector2(0.0, 46.0), "build")
	spike_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spike_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spike_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	spike_btn.pressed.connect(func() -> void:
		_close_modal(_settings_modal)
		GameState.go_to_stage(GameState.Stage.ORIENTATION_SPIKE)
	)
	spike_btn.visible = OS.is_debug_build()
	v.add_child(spike_btn)


func _refresh_toggles() -> void:
	if _control_btn != null and is_instance_valid(_control_btn):
		_control_btn.text = "Steuerung: " + ("Fester Joystick (Links)" if GameState.control_mode == "joystick" else "Finger führt / dynamischer Stick (Empfohlen)")
	if _audio_btn != null and is_instance_valid(_audio_btn):
		_audio_btn.text = "Audio: " + ("Stumm" if AudioSynth.muted else "Aktiv")
	if _orient_btn != null and is_instance_valid(_orient_btn):
		var om: String = GameState.orientation_mode
		var label: String = "Querformat (Standard)"
		if om == "auto_rotate":
			label = "Auto-Rotation"
		elif om == "portrait":
			label = "Hochformat"
		_orient_btn.text = "Ausrichtung: " + label
	if _world_mode_btn != null and is_instance_valid(_world_mode_btn):
		_world_mode_btn.text = "Online spielen: " + ("An" if GameState.online_enabled else "Aus (nur Bots)")
	if _handle_edit != null and is_instance_valid(_handle_edit) and not _handle_edit.has_focus():
		_handle_edit.text = GameState.player_handle
	if _server_url_edit != null and is_instance_valid(_server_url_edit) and not _server_url_edit.has_focus():
		_server_url_edit.text = GameState.server_url
	if _forget_btn != null and is_instance_valid(_forget_btn):
		_forget_armed = false
		_forget_btn.text = "Meine Online-Daten löschen"
		_forget_btn.visible = SharedWorldManager.has_online_data()
	_refresh_shared_world_status()


func _set_online(enabled: bool) -> void:
	SharedWorldManager.set_online_enabled(enabled)
	_save_connection_settings()
	_refresh_toggles()


func _on_consent_answered(agreed: bool) -> void:
	if agreed:
		_set_online(true)
		_on_shared_world_connect_pressed()


## The first press asks, the second deletes.
func _on_forget_pressed() -> void:
	if not _forget_armed:
		_forget_armed = true
		_forget_btn.text = "Wirklich löschen? Nochmal tippen"
		return
	_forget_btn.text = "Wird gelöscht …"
	SharedWorldManager.delete_online_data()


func _on_online_data_deleted(done: bool) -> void:
	_save_connection_settings()
	_refresh_toggles()
	if _sw_url_feedback_lbl != null and is_instance_valid(_sw_url_feedback_lbl):
		_sw_url_feedback_lbl.text = "Deine Online-Daten sind gelöscht." if done else "Server nicht erreichbar, bitte später nochmal löschen."
		_sw_url_feedback_lbl.add_theme_color_override("font_color", UITheme.ACCENT_CYAN if done else UITheme.ACCENT_RED)
		_sw_url_feedback_lbl.visible = true


## SharedWorldManager remembers the settings itself. Before a game is loaded,
## saving would replace the savegame with a default creature.
func _save_connection_settings() -> void:
	if SharedWorldManager.is_game_live() and SaveManager.has_save(GameState.active_save_slot):
		SaveManager.save_game(GameState.active_save_slot)


## Studio and phase jump work on the existing game instead of replacing it with a new one.
## True if GameState holds the saved game now.
func _load_savegame_once() -> bool:
	if SharedWorldManager.is_game_live():
		return true
	if not SaveManager.has_save(0) or not SaveManager.load_game(0):
		return false
	if SharedWorldManager.apply_inbox_credit() > 0:
		SaveManager.save_game(0)
	GameState.current_stage = GameState.Stage.MAIN_MENU
	return true


func _on_shared_world_connect_pressed() -> void:
	if not GameState.online_enabled:
		_consent.ask(SharedWorldManager.server_url)
		return
	var handle_txt: String = _handle_edit.text.strip_edges() if (_handle_edit != null and is_instance_valid(_handle_edit)) else GameState.player_handle
	if handle_txt.is_empty():
		handle_txt = GameState.DEFAULT_PLAYER_HANDLE
	if handle_txt.length() > GameState.MAX_PLAYER_HANDLE_LEN:
		handle_txt = handle_txt.substr(0, GameState.MAX_PLAYER_HANDLE_LEN).strip_edges()
	if handle_txt.is_empty():
		handle_txt = GameState.DEFAULT_PLAYER_HANDLE

	var url_txt: String = _server_url_edit.text.strip_edges() if (_server_url_edit != null and is_instance_valid(_server_url_edit)) else GameState.server_url
	if url_txt.length() > GameState.MAX_SERVER_URL_LEN:
		url_txt = url_txt.substr(0, GameState.MAX_SERVER_URL_LEN).strip_edges()

	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	var clean_url: String = url_txt
	if not url_txt.is_empty() and swm != null and is_instance_valid(swm) and swm.has_method("_sanitize_server_url"):
		clean_url = str(swm.call("_sanitize_server_url", url_txt))
		if clean_url.is_empty():
			if _sw_url_feedback_lbl != null and is_instance_valid(_sw_url_feedback_lbl):
				_sw_url_feedback_lbl.text = "Ungültige URL (nur http:// oder https:// ohne ? # @)."
				_sw_url_feedback_lbl.add_theme_color_override("font_color", UITheme.ACCENT_RED)
				_sw_url_feedback_lbl.visible = true
			return

	GameState.player_handle = handle_txt
	GameState.server_url = clean_url
	if swm != null and is_instance_valid(swm):
		if swm.has_method("set_player_handle"):
			swm.call("set_player_handle", handle_txt)
		if swm.has_method("set_server_url"):
			swm.call("set_server_url", clean_url)
		if _access_code_edit != null and is_instance_valid(_access_code_edit):
			SharedWorldManager.set_access_code(_access_code_edit.text)
		if swm.has_method("sync_now"):
			_sw_attempt_seen = false
			_sw_attempt_failed = false
			swm.call("sync_now")
	if _sw_url_feedback_lbl != null and is_instance_valid(_sw_url_feedback_lbl):
		_sw_url_feedback_lbl.text = "Standard-Server wird genutzt." if clean_url.is_empty() else "Verbindung wird geprüft …"
		_sw_url_feedback_lbl.add_theme_color_override("font_color", UITheme.ACCENT_CYAN)
		_sw_url_feedback_lbl.visible = true
	_save_connection_settings()
	if _handle_edit != null and is_instance_valid(_handle_edit):
		_handle_edit.text = GameState.player_handle
	if _server_url_edit != null and is_instance_valid(_server_url_edit):
		_server_url_edit.text = GameState.server_url
	_refresh_shared_world_status()


func _relayout_modals() -> void:
	var is_narrow_port: bool = LayoutManager.is_portrait or LayoutManager.is_narrow_phone()
	if _new_planet_card != null and is_instance_valid(_new_planet_card):
		UITheme.clamp_modal_card(_new_planet_card, Vector2(552.0, 434.0 if is_narrow_port else 364.0), 14.0)
	if _phases_card != null and is_instance_valid(_phases_card):
		UITheme.clamp_modal_card(_phases_card, Vector2(496.0, 430.0 if is_narrow_port else 424.0), 14.0)
	if _settings_card != null and is_instance_valid(_settings_card):
		UITheme.clamp_modal_card(_settings_card, Vector2(468.0, 684.0), 14.0)


func _on_layout_changed(info: Dictionary) -> void:
	var narrow: bool = bool(info.get("is_narrow_phone", LayoutManager.is_narrow_phone()))
	var is_port: bool = bool(info.get("is_portrait", LayoutManager.is_portrait))
	var is_tab: bool = bool(info.get("is_tablet", LayoutManager.is_tablet))
	var raw_vp: Variant = info.get("viewport_size", LayoutManager.viewport_size)
	var vp_size: Vector2 = raw_vp as Vector2 if raw_vp is Vector2 else LayoutManager.viewport_size
	if not vp_size.is_finite() or vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = LayoutManager.viewport_size
	var pad: int = 12 if narrow else (24 if is_tab else 20)
	if _root_margin != null and is_instance_valid(_root_margin):
		LayoutManager.apply_safe_margins(_root_margin, pad)

	if _align_v != null and is_instance_valid(_align_v):
		_align_v.alignment = BoxContainer.ALIGNMENT_END if is_port else BoxContainer.ALIGNMENT_CENTER

	if _menu_card != null and is_instance_valid(_menu_card):
		var max_w: float = 376.0
		if not is_port and vp_size.x < 820.0:
			max_w = clampf(vp_size.x * 0.48, 260.0, 376.0)
		elif is_tab and not is_port:
			max_w = 412.0
		var safe_card_w: float = LayoutManager.get_safe_modal_size(Vector2(max_w, 9999.0), float(pad)).x
		if not is_finite(safe_card_w) or safe_card_w <= 0.0:
			safe_card_w = max_w
		_menu_card.custom_minimum_size = Vector2(safe_card_w, 0.0)
		_menu_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if is_port else Control.SIZE_SHRINK_BEGIN
		if _menu_card_style != null:
			var pad_h: int = 16 if narrow else (22 if is_tab else 20)
			var pad_v: int = 14 if narrow else (20 if is_tab else 18)
			_menu_card_style.content_margin_left = pad_h
			_menu_card_style.content_margin_right = pad_h
			_menu_card_style.content_margin_top = pad_v
			_menu_card_style.content_margin_bottom = pad_v
		if _menu_cv != null and is_instance_valid(_menu_cv):
			_menu_cv.add_theme_constant_override("separation", 9 if narrow else (13 if is_tab else 12))
		if _menu_cta_v != null and is_instance_valid(_menu_cta_v):
			_menu_cta_v.add_theme_constant_override("separation", 7 if narrow else (10 if is_tab else 9))
		if _idle_banner != null and is_instance_valid(_idle_banner):
			_idle_banner.custom_minimum_size = Vector2(safe_card_w, 0.0)
			_idle_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if is_port else Control.SIZE_SHRINK_BEGIN

	if _title_block != null and is_instance_valid(_title_block):
		_title_gap.visible = is_port
		var h_align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER if is_port else HORIZONTAL_ALIGNMENT_LEFT
		for lbl: Label in [_menu_eyebrow_lbl, _title_lbl, _sub_lbl]:
			lbl.horizontal_alignment = h_align

	if _menu_eyebrow_lbl != null and is_instance_valid(_menu_eyebrow_lbl):
		_menu_eyebrow_lbl.add_theme_font_size_override("font_size", 11 if narrow else 13)

	if _sub_lbl != null and is_instance_valid(_sub_lbl):
		_sub_lbl.visible = vp_size.y >= 430.0

	_fit_title(vp_size, is_port)

	if _idle_toast != null and is_instance_valid(_idle_toast):
		var safe_top: float = float(_root_margin.get_theme_constant("margin_top")) if (_root_margin != null and is_instance_valid(_root_margin)) else 18.0
		_idle_toast.offset_top = maxf(18.0, safe_top + 2.0)

	if _dock_pad != null and is_instance_valid(_dock_pad):
		_dock_pad.add_theme_constant_override("margin_top", 6 if not is_tab else 8)
		_dock_pad.add_theme_constant_override("margin_bottom", 18 if narrow else (14 if is_tab else 12))

	if _dock_row != null and is_instance_valid(_dock_row):
		_dock_row.alignment = FlowContainer.ALIGNMENT_CENTER if is_port else FlowContainer.ALIGNMENT_BEGIN
		_dock_row.add_theme_constant_override("h_separation", 26 if is_port else (28 if is_tab else 24))
		_rebuild_dock_orbs()

	_relayout_modals()
	_frame_drop(vp_size, is_port)


## The welcome banner needs the height that the title otherwise enjoys.
func _fit_title(vp_size: Vector2, is_port: bool) -> void:
	if _title_lbl == null or not is_instance_valid(_title_lbl):
		return
	var tight: bool = not is_port and _idle_banner != null and is_instance_valid(_idle_banner) and _idle_banner.visible
	var px: int = 60 if tight else 84
	if is_port:
		px = 64 if vp_size.y >= 700.0 else 44
	elif vp_size.y < 430.0:
		px = 44
	_title_lbl.add_theme_font_size_override("font_size", px)
	_menu_eyebrow_lbl.visible = not tight
	_align_v.add_theme_constant_override("separation", 8 if tight else 12)


## Keeps the big drop in the part of the screen the menu leaves free.
func _frame_drop(vp_size: Vector2, is_port: bool) -> void:
	if _drop_pivot == null or not is_instance_valid(_drop_pivot):
		return
	var view_h: float = 2.0 * CAM_DISTANCE * tan(deg_to_rad(_cam.fov * 0.5))
	var view_w: float = view_h * vp_size.x / vp_size.y
	var radius: float
	if is_port:
		radius = minf(view_w * 0.37, view_h * 0.155)
		_drop_home = Vector3(0.0, view_h * 0.105, 0.0)
	else:
		radius = minf(view_h * 0.315, view_w * 0.21)
		_drop_home = Vector3(view_w * 0.185, -view_h * 0.045, 0.0)
	_drop_pivot.scale = Vector3.ONE * radius
	_drop_pivot.position = _drop_home
