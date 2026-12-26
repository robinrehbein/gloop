extends Node

var _current_scene: Node = null
var _quick_layer: CanvasLayer = null
var _gear_margin: MarginContainer = null
var _pause_backdrop: ColorRect = null
var _pause_card: PanelContainer = null
var _stage_label: Label = null
var _stage_icon: TextureRect = null
var _save_feedback_row: HBoxContainer = null
var _save_feedback_icon: TextureRect = null
var _save_feedback_lbl: Label = null
var _ctrl_btn: Button = null
var _audio_btn: Button = null
var _orient_btn: Button = null
var _pause_stage_btns: Dictionary = {}
var _gloopedia: GloopediaModal = null
var _timeline: TimelineModal = null
var _pause_tween: Tween = null
var _transition_layer: CanvasLayer = null
var _transition_rect: ColorRect = null
var _transition_vignette: TextureRect = null
var _transition_tween: Tween = null
var _has_loaded_first_stage: bool = false
var _prev_capture_state: bool = false
var _is_transitioning: bool = false
var _pending_transition: Dictionary = {}


func _ready() -> void:
	var root: Window = get_tree().root if get_tree() != null else null
	if root != null:
		root.theme = UITheme.build_global_theme()
		# Controls below a CanvasLayer do not inherit the window theme, so the
		# engine's default theme carries our look as well.
		ThemeDB.get_default_theme().merge_with(root.theme)
		ThemeDB.fallback_font = UITheme.get_ui_font(600)
	GameState.stage_router = Callable(self, "_switch_stage")
	GameState.story_cutscene_router = Callable(self, "_play_story_cutscene")
	_build_global_pause_ui()
	_build_transition_overlay()
	if LayoutManager != null and not LayoutManager.layout_changed.is_connected(_on_layout_changed):
		LayoutManager.layout_changed.connect(_on_layout_changed)
	_relayout_pause_ui()

	var initial: int = GameState.Stage.MAIN_MENU
	if not GameState.pending_launch_stage.is_empty():
		initial = GameState.stage_from_slug(GameState.pending_launch_stage)
	GameState.go_to_stage(initial)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		# In the menu nothing is loaded yet; saving then would replace the savegame with defaults.
		if GameState != null and SaveManager != null and SharedWorldManager.is_game_live():
			GameState.last_active_unix = int(Time.get_unix_time_from_system())
			SaveManager.save_game(GameState.active_save_slot)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_action()


func _exit_tree() -> void:
	_is_transitioning = false
	_pending_transition.clear()
	_pause_stage_btns.clear()
	if GameState != null:
		if GameState.stage_router.get_object() == self:
			GameState.stage_router = Callable()
		if GameState.story_cutscene_router.get_object() == self:
			GameState.story_cutscene_router = Callable()
	if LayoutManager != null and LayoutManager.layout_changed.is_connected(_on_layout_changed):
		LayoutManager.layout_changed.disconnect(_on_layout_changed)
	if _pause_tween != null and is_instance_valid(_pause_tween):
		_pause_tween.kill()
	_pause_tween = null
	if _transition_tween != null and is_instance_valid(_transition_tween):
		_transition_tween.kill()
	_transition_tween = null
	_transition_vignette = null
	_transition_rect = null
	_transition_layer = null
	_clear_current_scene()
	_gloopedia = null
	_timeline = null
	_ctrl_btn = null
	_audio_btn = null
	_orient_btn = null
	_save_feedback_row = null
	_save_feedback_icon = null
	_save_feedback_lbl = null
	_stage_label = null
	_pause_card = null
	_pause_backdrop = null
	_gear_margin = null
	_quick_layer = null
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		(ml as SceneTree).root.theme = null
	UITheme.clear_font_caches()


func _clear_current_scene() -> void:
	var old_scene: Node = _current_scene
	_current_scene = null
	if old_scene != null and is_instance_valid(old_scene):
		if old_scene.get_parent() == self:
			remove_child(old_scene)
		old_scene.queue_free()


func _handle_back_action() -> bool:
	if GameState == null or GameState.current_stage == GameState.Stage.MAIN_MENU:
		return false
	if _quick_layer == null or not is_instance_valid(_quick_layer) or not _quick_layer.visible:
		return false
	if _gloopedia != null and is_instance_valid(_gloopedia) and _gloopedia.visible:
		_gloopedia.visible = false
		return true
	if _timeline != null and is_instance_valid(_timeline) and _timeline.visible:
		_timeline.visible = false
		return true
	_toggle_pause_modal()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			if _handle_back_action():
				var vp: Viewport = get_viewport()
				if vp != null:
					vp.set_input_as_handled()


func _hide_submodals() -> void:
	if _gloopedia != null and is_instance_valid(_gloopedia):
		_gloopedia.visible = false
	if _timeline != null and is_instance_valid(_timeline):
		_timeline.visible = false


func _build_transition_overlay() -> void:
	_transition_layer = CanvasLayer.new()
	_transition_layer.layer = 100
	add_child(_transition_layer)

	_transition_rect = ColorRect.new()
	_transition_rect.name = "StageTransitionFade"
	_transition_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition_rect.color = Color(0.03, 0.08, 0.16, 1.0)
	_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_rect.visible = false
	_transition_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_transition_layer.add_child(_transition_rect)

	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(0.24, 0.86, 0.96, 0.0))
	grad.add_point(0.62, Color(0.08, 0.34, 0.56, 0.24))
	grad.set_color(grad.get_point_count() - 1, Color(0.016, 0.066, 0.079, 0.65))
	var rtex: GradientTexture2D = GradientTexture2D.new()
	rtex.gradient = grad
	rtex.fill = GradientTexture2D.FILL_RADIAL
	rtex.fill_from = Vector2(0.5, 0.5)
	rtex.fill_to = Vector2(0.95, 0.5)
	rtex.width = 128
	rtex.height = 128

	_transition_vignette = TextureRect.new()
	_transition_vignette.name = "StageTransitionRadial"
	_transition_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition_vignette.texture = rtex
	_transition_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_transition_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_transition_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_rect.add_child(_transition_vignette)

	var loading: Label = Label.new()
	loading.name = "LoadingLabel"
	loading.text = "Die nächste Welt formt sich …"
	loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading.add_theme_font_override("font", UITheme.get_display_font())
	loading.add_theme_font_size_override("font_size", 30)
	loading.add_theme_color_override("font_color", Color(0.80, 1.0, 0.95))
	loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_rect.add_child(loading)


func _play_stage_transition() -> void:
	if _transition_rect == null or not is_instance_valid(_transition_rect) or not is_inside_tree():
		return
	if _transition_tween != null and is_instance_valid(_transition_tween):
		_transition_tween.kill()
	_transition_tween = null
	_transition_rect.visible = true
	_transition_rect.modulate = Color(1.0, 1.0, 1.0, 0.92)
	var tw: Tween = create_tween()
	if tw == null:
		_transition_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_transition_rect.visible = false
		return
	_transition_tween = tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_transition_tween.tween_property(_transition_rect, "modulate:a", 0.0, 0.20)
	_transition_tween.tween_callback(func() -> void:
		if _transition_tween == tw:
			_transition_tween = null
		if _transition_rect != null and is_instance_valid(_transition_rect):
			_transition_rect.visible = false
	)


## Building a stage blocks the game for seconds on a phone, so the loading screen has to be
## on the display before that starts.
func _show_loading_screen() -> void:
	if _transition_rect == null or not is_instance_valid(_transition_rect):
		return
	if _transition_tween != null and is_instance_valid(_transition_tween):
		_transition_tween.kill()
	_transition_tween = null
	_transition_rect.visible = true
	_transition_rect.modulate = Color.WHITE
	for i: int in range(2):
		await get_tree().process_frame


func _run_transition_queue(initial_request: Dictionary) -> void:
	_is_transitioning = true
	var req: Dictionary = initial_request
	while not req.is_empty():
		_pending_transition.clear()
		if not is_inside_tree():
			break
		if _has_loaded_first_stage and DisplayServer.get_name() != "headless":
			await _show_loading_screen()
			if not is_inside_tree():
				break
			# A newer request that came in meanwhile wins.
			if not _pending_transition.is_empty():
				req = _pending_transition.duplicate()
				continue
		var kind: String = str(req.get("kind", "stage"))
		if kind == "cutscene":
			_execute_story_cutscene(
				str(req.get("cutscene_id", "")),
				int(req.get("next_stage", GameState.Stage.CELL))
			)
		else:
			var raw_params: Variant = req.get("params", {})
			var safe_params: Dictionary = raw_params if raw_params is Dictionary else {}
			_execute_switch_stage(int(req.get("stage", GameState.Stage.MAIN_MENU)), safe_params)
		req = _pending_transition.duplicate()
		_pending_transition.clear()
	_is_transitioning = false


func _play_story_cutscene(cutscene_id: String, next_stage: int) -> void:
	var req: Dictionary = {
		"kind": "cutscene",
		"cutscene_id": cutscene_id,
		"next_stage": next_stage,
	}
	if _is_transitioning:
		_pending_transition = req
		return
	_run_transition_queue(req)


func _execute_story_cutscene(cutscene_id: String, next_stage: int) -> void:
	var safe_next_stage: int = next_stage if GameState.STAGE_NAMES.has(next_stage) else GameState.Stage.CELL
	_hide_submodals()
	_close_pause_modal(false)
	TouchInput.set_gameplay_capture(false)
	_clear_current_scene()
	if not _pending_transition.is_empty() or not is_inside_tree():
		return
	var cs: StoryCutscene = StoryCutscene.new()
	cs.setup_cutscene(cutscene_id, safe_next_stage)
	if not _pending_transition.is_empty() or not is_inside_tree():
		if is_instance_valid(cs):
			if cs.get_parent() == null:
				cs.free()
			else:
				cs.queue_free()
		return
	add_child(cs)
	if is_instance_valid(cs):
		_current_scene = cs
	if not _pending_transition.is_empty() or not is_inside_tree():
		return
	if _quick_layer != null and is_instance_valid(_quick_layer):
		_quick_layer.visible = false
	if _has_loaded_first_stage:
		_play_stage_transition()
	_has_loaded_first_stage = true


func _switch_stage(stage: int, params: Dictionary) -> void:
	var req: Dictionary = {
		"kind": "stage",
		"stage": stage,
		"params": params.duplicate(),
	}
	if _is_transitioning:
		_pending_transition = req
		return
	_run_transition_queue(req)


func _execute_switch_stage(stage: int, params: Dictionary) -> void:
	var resolved_stage: int = stage
	if not GameState.STAGE_NAMES.has(resolved_stage):
		push_warning("Main: invalid stage id %d; falling back to MAIN_MENU." % resolved_stage)
		resolved_stage = GameState.Stage.MAIN_MENU
		GameState.current_stage = resolved_stage
	_hide_submodals()
	_close_pause_modal(false)
	TouchInput.set_gameplay_capture(false)
	_clear_current_scene()
	if not _pending_transition.is_empty() or not is_inside_tree():
		return

	var script_path: String = _get_stage_script_path(resolved_stage)
	var scene_root: Node = null
	if not script_path.is_empty() and ResourceLoader.exists(script_path):
		var res: Resource = load(script_path)
		if res is Script:
			var script_res: Script = res as Script
			if script_res.can_instantiate():
				var inst: Variant = script_res.new()
				if inst is Node:
					scene_root = inst as Node
					if scene_root.has_method("setup_stage"):
						scene_root.call("setup_stage", params)
				elif inst is Object and not (inst is RefCounted):
					(inst as Object).free()
	if not _pending_transition.is_empty() or not is_inside_tree():
		if scene_root != null and is_instance_valid(scene_root):
			if scene_root.get_parent() == null:
				scene_root.free()
			else:
				scene_root.queue_free()
		return
	if scene_root == null:
		scene_root = _build_fallback_notice(resolved_stage)

	add_child(scene_root)
	if is_instance_valid(scene_root):
		_current_scene = scene_root
	if not _pending_transition.is_empty() or not is_inside_tree():
		return
	_update_quick_bar(resolved_stage)
	if _has_loaded_first_stage:
		_play_stage_transition()
	_has_loaded_first_stage = true


func _get_stage_script_path(stage: int) -> String:
	match stage:
		GameState.Stage.MAIN_MENU:
			return "res://src/ui/main_menu.gd"
		GameState.Stage.ORIENTATION_SPIKE:
			return "res://src/spike/orientation_spike.gd"
		GameState.Stage.EDITOR:
			return "res://src/editor/unified_editor.gd"
		GameState.Stage.CELL:
			return "res://src/stages/cell/cell_stage.gd"
		GameState.Stage.CREATURE:
			return "res://src/stages/creature/creature_stage.gd"
		GameState.Stage.TRIBAL:
			return "res://src/stages/tribal/tribal_stage.gd"
		GameState.Stage.CIV:
			return "res://src/stages/civ/civ_stage.gd"
		GameState.Stage.SPACE:
			return "res://src/stages/space/space_stage.gd"
		_:
			return "res://src/ui/main_menu.gd"


func _build_fallback_notice(stage: int) -> Control:
	var c: CenterContainer = CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	var lbl: Label = Label.new()
	lbl.text = "Szene in Entwicklung: %s" % str(GameState.STAGE_NAMES.get(stage, "Unbekannt"))
	c.add_child(lbl)
	return c


func _build_global_pause_ui() -> void:
	_quick_layer = CanvasLayer.new()
	_quick_layer.layer = 60
	add_child(_quick_layer)

	# Compact circular top-right Pause orb (48x48) within safe margins
	_gear_margin = MarginContainer.new()
	_gear_margin.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_gear_margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_gear_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quick_layer.add_child(_gear_margin)

	var menu_btn: Button = UITheme.make_action_orb("gear", "", UITheme.ACCENT_AMBER, 48.0)
	menu_btn.tooltip_text = "Pause & Einstellungen (ESC)"
	menu_btn.pressed.connect(_toggle_pause_modal)
	_gear_margin.add_child(menu_btn)

	# Fullscreen dimmed backdrop for centered Pause & Settings Modal
	_pause_backdrop = ColorRect.new()
	_pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_backdrop.color = Color(0.02, 0.04, 0.08, 0.74)
	_pause_backdrop.visible = false
	_pause_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_quick_layer.add_child(_pause_backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_backdrop.add_child(center)

	_pause_card = PanelContainer.new()
	_pause_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.BG_MODAL, UITheme.ACCENT_CYAN, 22, 2))
	center.add_child(_pause_card)

	var card_v: VBoxContainer = VBoxContainer.new()
	card_v.add_theme_constant_override("separation", 8)
	_pause_card.add_child(card_v)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	card_v.add_child(title_row)

	var p_hdr_tex: Texture2D = AssetLib.icon("gear", 22)
	if p_hdr_tex != null:
		var p_hdr_ic: TextureRect = TextureRect.new()
		p_hdr_ic.name = "PauseHeaderIcon"
		p_hdr_ic.texture = p_hdr_tex
		p_hdr_ic.custom_minimum_size = Vector2(22.0, 22.0)
		p_hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		p_hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		p_hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		p_hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_row.add_child(p_hdr_ic)

	var title: Label = Label.new()
	title.text = "PAUSE & MENÜ"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_override("font", UITheme.get_display_font(650))
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	title_row.add_child(title)

	var close_x: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 40.0)
	close_x.tooltip_text = "Schließen"
	close_x.pressed.connect(func() -> void: _close_pause_modal(true))
	title_row.add_child(close_x)

	var stage_row: HBoxContainer = HBoxContainer.new()
	stage_row.name = "PauseStageRow"
	stage_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_row.add_theme_constant_override("separation", 6)
	card_v.add_child(stage_row)

	_stage_icon = TextureRect.new()
	_stage_icon.name = "PauseStageIcon"
	_stage_icon.texture = AssetLib.icon("planet", 15)
	_stage_icon.custom_minimum_size = Vector2(15.0, 15.0)
	_stage_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_stage_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_stage_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stage_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_row.add_child(_stage_icon)

	_stage_label = Label.new()
	_stage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_label.add_theme_font_size_override("font_size", 13)
	_stage_label.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	_stage_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stage_row.add_child(_stage_label)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_v.add_child(scroll)

	var pause_scroll_pad: MarginContainer = MarginContainer.new()
	pause_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pause_scroll_pad.add_theme_constant_override("margin_left", 2)
	pause_scroll_pad.add_theme_constant_override("margin_right", 8)
	pause_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(pause_scroll_pad)

	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	pause_scroll_pad.add_child(v)

	var resume_btn: Button = UITheme.make_primary_button("Weiter spielen", Vector2(0.0, 48.0), "play")
	resume_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	resume_btn.pressed.connect(func() -> void: _close_pause_modal(true))
	v.add_child(resume_btn)

	# Sleek quick-action orbs row (Save, Gloopedia, Zeitleiste)
	var orb_row_wrap: MarginContainer = MarginContainer.new()
	orb_row_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	orb_row_wrap.add_theme_constant_override("margin_bottom", 14)
	v.add_child(orb_row_wrap)

	var orb_row: HBoxContainer = HBoxContainer.new()
	orb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	orb_row.add_theme_constant_override("separation", 18)
	orb_row_wrap.add_child(orb_row)

	var orb_d: float = UITheme.get_orb_diameter(54.0)
	var save_orb: Button = UITheme.make_action_orb("check", "Speichern", UITheme.ACCENT_CYAN, orb_d)
	save_orb.tooltip_text = "Spielstand speichern"
	save_orb.pressed.connect(func() -> void:
		var ok: bool = SaveManager.save_game(GameState.active_save_slot)
		if ok:
			AudioSynth.play_dna()
		if _save_feedback_lbl != null and is_instance_valid(_save_feedback_lbl):
			_save_feedback_lbl.add_theme_color_override("font_color", UITheme.ACCENT_GREEN if ok else UITheme.ACCENT_RED)
			_save_feedback_lbl.text = "Spielstand gespeichert!" if ok else "Speichern fehlgeschlagen!"
		if _save_feedback_icon != null and is_instance_valid(_save_feedback_icon):
			var fb_tex: Texture2D = AssetLib.icon("check" if ok else "close", 16)
			_save_feedback_icon.texture = fb_tex
			_save_feedback_icon.visible = (fb_tex != null)
		if _save_feedback_row != null and is_instance_valid(_save_feedback_row):
			_save_feedback_row.visible = true
	)
	orb_row.add_child(save_orb)

	var gloop_orb: Button = UITheme.make_action_orb("planet", "Gloopedia", UITheme.ACCENT_BLUE, orb_d)
	gloop_orb.tooltip_text = "Gloopedia-Archiv öffnen"
	gloop_orb.pressed.connect(func() -> void:
		if _quick_layer == null or not is_instance_valid(_quick_layer):
			return
		if _gloopedia == null or not is_instance_valid(_gloopedia):
			_gloopedia = GloopediaModal.new()
			_quick_layer.add_child(_gloopedia)
		_gloopedia.visible = true
	)
	orb_row.add_child(gloop_orb)

	var time_orb: Button = UITheme.make_action_orb("timeline", "Zeitleiste", Color(0.24, 0.88, 0.80), orb_d)
	time_orb.tooltip_text = "Evolutions-Zeitleiste öffnen"
	time_orb.pressed.connect(func() -> void:
		if _quick_layer == null or not is_instance_valid(_quick_layer):
			return
		if _timeline == null or not is_instance_valid(_timeline):
			_timeline = TimelineModal.new()
			_quick_layer.add_child(_timeline)
		_timeline.refresh()
		_timeline.visible = true
	)
	orb_row.add_child(time_orb)

	_save_feedback_row = HBoxContainer.new()
	_save_feedback_row.name = "SaveFeedbackRow"
	_save_feedback_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_save_feedback_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_feedback_row.add_theme_constant_override("separation", 6)
	_save_feedback_row.visible = false
	v.add_child(_save_feedback_row)

	_save_feedback_icon = TextureRect.new()
	_save_feedback_icon.name = "SaveFeedbackIcon"
	_save_feedback_icon.custom_minimum_size = Vector2(16.0, 16.0)
	_save_feedback_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_save_feedback_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_save_feedback_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_save_feedback_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_feedback_row.add_child(_save_feedback_icon)

	_save_feedback_lbl = Label.new()
	_save_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_save_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_save_feedback_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_save_feedback_lbl.add_theme_font_size_override("font_size", 13)
	_save_feedback_lbl.add_theme_color_override("font_color", UITheme.ACCENT_GREEN)
	_save_feedback_row.add_child(_save_feedback_lbl)

	# Quick settings section
	var cfg_hdr_row: HBoxContainer = HBoxContainer.new()
	cfg_hdr_row.name = "PauseControlHintRow"
	cfg_hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cfg_hdr_row.add_theme_constant_override("separation", 6)
	v.add_child(cfg_hdr_row)

	var cfg_hdr_ic: TextureRect = TextureRect.new()
	cfg_hdr_ic.name = "PauseControlHintIcon"
	cfg_hdr_ic.texture = AssetLib.icon("radar", 13)
	cfg_hdr_ic.custom_minimum_size = Vector2(13.0, 13.0)
	cfg_hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cfg_hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cfg_hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cfg_hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cfg_hdr_row.add_child(cfg_hdr_ic)

	var cfg_hdr: Label = Label.new()
	cfg_hdr.text = "Links ziehen: laufen · Rechts ziehen: Kamera · Antippen: hingehen, auswählen · Zwei Finger: Zoom"
	cfg_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cfg_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cfg_hdr.add_theme_font_size_override("font_size", 12)
	cfg_hdr.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	cfg_hdr_row.add_child(cfg_hdr)

	var cfg_flow: HFlowContainer = HFlowContainer.new()
	cfg_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cfg_flow.add_theme_constant_override("h_separation", 8)
	cfg_flow.add_theme_constant_override("v_separation", 8)
	v.add_child(cfg_flow)

	_ctrl_btn = UITheme.make_secondary_button("", Vector2(132.0, 42.0), "radar")
	_ctrl_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ctrl_btn.pressed.connect(func() -> void:
		GameState.control_mode = "joystick" if GameState.control_mode == "drag" else "drag"
		TouchInput.refresh_mode()
		_refresh_modal_labels()
	)
	cfg_flow.add_child(_ctrl_btn)

	_audio_btn = UITheme.make_secondary_button("", Vector2(118.0, 42.0), "sing")
	_audio_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_audio_btn.pressed.connect(func() -> void:
		AudioSynth.muted = not AudioSynth.muted
		_refresh_modal_labels()
	)
	cfg_flow.add_child(_audio_btn)

	_orient_btn = UITheme.make_secondary_button("", Vector2(140.0, 42.0), "planet")
	_orient_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_orient_btn.pressed.connect(func() -> void:
		var next_m: String = "adaptive_landscape"
		if GameState.orientation_mode == "adaptive_landscape":
			next_m = "auto_rotate"
		elif GameState.orientation_mode == "auto_rotate":
			next_m = "portrait"
		LayoutManager.apply_orientation_mode(next_m)
		_refresh_modal_labels()
	)
	cfg_flow.add_child(_orient_btn)
	v.add_child(GraphicsPanel.new())

	# Quick Phase Switcher
	var ph_hdr_row: HBoxContainer = HBoxContainer.new()
	ph_hdr_row.name = "PausePhaseHeaderRow"
	ph_hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph_hdr_row.add_theme_constant_override("separation", 6)
	v.add_child(ph_hdr_row)

	var ph_hdr_ic: TextureRect = TextureRect.new()
	ph_hdr_ic.name = "PausePhaseHeaderIcon"
	ph_hdr_ic.texture = AssetLib.icon("galaxy", 14)
	ph_hdr_ic.custom_minimum_size = Vector2(14.0, 14.0)
	ph_hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ph_hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ph_hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ph_hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph_hdr_row.add_child(ph_hdr_ic)

	var ph_hdr: Label = Label.new()
	ph_hdr.text = "Phase direkt wechseln:"
	ph_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ph_hdr.add_theme_font_size_override("font_size", 13)
	ph_hdr.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	ph_hdr_row.add_child(ph_hdr)

	var ph_flow: GridContainer = GridContainer.new()
	ph_flow.columns = 2
	ph_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph_flow.add_theme_constant_override("h_separation", 6)
	ph_flow.add_theme_constant_override("v_separation", 6)
	v.add_child(ph_flow)

	var jump_items: Array[Array] = [
		["1. Zelle", GameState.Stage.CELL, "dna"],
		["2. Kreatur", GameState.Stage.CREATURE, "leaf"],
		["3. Stamm", GameState.Stage.TRIBAL, "tribe"],
		["4. Zivilisation", GameState.Stage.CIV, "city"],
		["5. Weltraum", GameState.Stage.SPACE, "ufo"],
		["3D-Editor", GameState.Stage.EDITOR, "build"],
	]
	_pause_stage_btns.clear()
	for item: Array in jump_items:
		var lbl: String = str(item[0])
		var st_id: int = int(item[1])
		var ic_name: String = str(item[2])
		var jb: Button = UITheme.make_secondary_button(lbl, Vector2(118.0, 42.0), ic_name)
		jb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pause_stage_btns[st_id] = jb
		jb.pressed.connect(func() -> void:
			_hide_submodals()
			_close_pause_modal(false)
			if st_id == GameState.Stage.EDITOR:
				GameState.open_editor("creature", GameState.current_stage)
			else:
				GameState.go_to_stage(st_id)
		)
		ph_flow.add_child(jb)

	var home_btn: Button = UITheme.make_danger_button("Zurück zum Hauptmenü", Vector2(0.0, 46.0), "close")
	home_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	home_btn.pressed.connect(func() -> void:
		_hide_submodals()
		_close_pause_modal(false)
		GameState.go_to_stage(GameState.Stage.MAIN_MENU)
	)
	v.add_child(home_btn)


func _on_layout_changed(_info: Dictionary) -> void:
	_relayout_pause_ui()


func _relayout_pause_ui() -> void:
	if _gear_margin != null and is_instance_valid(_gear_margin):
		LayoutManager.apply_safe_margins(_gear_margin, 8)
	if _pause_card != null and is_instance_valid(_pause_card):
		UITheme.clamp_modal_card(_pause_card, Vector2(428.0, 642.0), 16.0)


func _toggle_pause_modal() -> void:
	if _pause_backdrop == null or not is_instance_valid(_pause_backdrop):
		return
	if _pause_backdrop.visible:
		_close_pause_modal(true)
	else:
		_open_pause_modal()


func _open_pause_modal() -> void:
	if _pause_backdrop == null or not is_instance_valid(_pause_backdrop):
		return
	if not _pause_backdrop.visible:
		_prev_capture_state = TouchInput.is_gameplay_capture_enabled()
	TouchInput.set_gameplay_capture(false)
	_relayout_pause_ui()
	if _save_feedback_lbl != null and is_instance_valid(_save_feedback_lbl):
		_save_feedback_lbl.text = ""
	if _save_feedback_row != null and is_instance_valid(_save_feedback_row):
		_save_feedback_row.visible = false
	_refresh_modal_labels()
	if _pause_tween != null and is_instance_valid(_pause_tween):
		_pause_tween.kill()
	_pause_tween = null
	_pause_backdrop.visible = true
	if not is_inside_tree():
		_pause_backdrop.modulate = Color.WHITE
		if _pause_card != null and is_instance_valid(_pause_card):
			_pause_card.scale = Vector2.ONE
		return
	_pause_backdrop.modulate = Color(1.0, 1.0, 1.0, 0.0)
	if _pause_card != null and is_instance_valid(_pause_card):
		_pause_card.pivot_offset = _pause_card.size * 0.5
		_pause_card.scale = Vector2(0.94, 0.94)
	var tw: Tween = create_tween()
	if tw == null:
		_pause_backdrop.modulate = Color.WHITE
		if _pause_card != null and is_instance_valid(_pause_card):
			_pause_card.scale = Vector2.ONE
		return
	_pause_tween = tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_pause_tween.tween_property(_pause_backdrop, "modulate:a", 1.0, 0.18)
	if _pause_card != null and is_instance_valid(_pause_card):
		_pause_tween.tween_property(_pause_card, "scale", Vector2.ONE, 0.18)


func _close_pause_modal(restore_capture: bool) -> void:
	if _pause_tween != null and is_instance_valid(_pause_tween):
		_pause_tween.kill()
	_pause_tween = null
	if _pause_backdrop == null or not is_instance_valid(_pause_backdrop) or not _pause_backdrop.visible:
		return
	_pause_backdrop.modulate = Color.WHITE
	if _pause_card != null and is_instance_valid(_pause_card):
		_pause_card.scale = Vector2.ONE
	_pause_backdrop.visible = false
	if restore_capture:
		TouchInput.set_gameplay_capture(_prev_capture_state)


func _refresh_modal_labels() -> void:
	if _ctrl_btn != null and is_instance_valid(_ctrl_btn):
		_ctrl_btn.text = "Stick: " + ("Fest" if GameState.control_mode == "joystick" else "Folgt Finger")
	if _audio_btn != null and is_instance_valid(_audio_btn):
		_audio_btn.text = "Ton: " + ("AUS" if AudioSynth.muted else "AN")
	if _orient_btn != null and is_instance_valid(_orient_btn):
		var om: String = GameState.orientation_mode
		var olbl: String = "Querformat"
		if om == "auto_rotate":
			olbl = "Auto-Rot."
		elif om == "portrait":
			olbl = "Hochformat"
		_orient_btn.text = "Ansicht: " + olbl
	_sync_pause_stage_highlights()


func _sync_pause_stage_highlights() -> void:
	var cur_st: int = GameState.current_stage if GameState != null else -1
	for st_k: Variant in _pause_stage_btns.keys():
		var b: Button = _pause_stage_btns[st_k] as Button
		if b == null or not is_instance_valid(b):
			continue
		var is_cur: bool = (int(st_k) == cur_st)
		# Phases open up by playing; the main menu still offers all of them for practice.
		var locked: bool = int(st_k) <= GameState.Stage.SPACE and int(st_k) > GameState.highest_stage
		b.disabled = locked
		b.modulate.a = 0.45 if locked else 1.0
		b.tooltip_text = "Diese Phase erreichst du im Spiel." if locked else ""
		UITheme.set_gel(b, Color(0.10, 0.80, 0.70) if is_cur else Color(0.20, 0.56, 0.62), 0.92 if is_cur else 0.42)


func _stage_icon_name(stage: int) -> String:
	match stage:
		GameState.Stage.CELL:
			return "dna"
		GameState.Stage.CREATURE:
			return "leaf"
		GameState.Stage.TRIBAL:
			return "campfire"
		GameState.Stage.CIV:
			return "city"
		GameState.Stage.SPACE:
			return "galaxy"
		GameState.Stage.EDITOR:
			return "build"
		_:
			return "planet"


func _update_quick_bar(stage: int) -> void:
	if _quick_layer == null or not is_instance_valid(_quick_layer):
		return
	_quick_layer.visible = (stage != GameState.Stage.MAIN_MENU)
	if _stage_label != null and is_instance_valid(_stage_label):
		_stage_label.text = "Aktuell: " + str(GameState.STAGE_NAMES.get(stage, ""))
	if _stage_icon != null and is_instance_valid(_stage_icon):
		var st_tex: Texture2D = AssetLib.icon(_stage_icon_name(stage), 15)
		_stage_icon.texture = st_tex
		_stage_icon.visible = (st_tex != null)
