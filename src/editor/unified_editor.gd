extends Node3D

const CityKit: GDScript = preload("res://src/visual/city_kit.gd")
const PULL_DROP_SIZE: float = 0.08
const PULL_DROP_SHAPE: Vector3 = Vector3(0.9, 1.6, 0.9)
const MAX_UNDO_HISTORY: int = 20
const OFF_BODY_DELETE_DIST: float = 0.75
const CENTERLINE_SNAP_X: float = 0.12
const MIN_SPINE_NODES: int = 2
const MAX_SPINE_NODES: int = 8
const MIN_SPINE_RADIUS: float = 0.16
const MAX_SPINE_RADIUS: float = 1.25

# Bioluminescent Deep-Ocean Glass & Aqua-Mint Editor Palette
const GLASS_CAPSULE_BG: Color = Color(0.032, 0.099, 0.119, 0.88)
const GLASS_PANEL_BG: Color = Color(0.040, 0.132, 0.158, 0.86)
const GLASS_TILE_BG: Color = Color(0.064, 0.176, 0.211, 0.88)
const GLASS_TILE_HOVER: Color = Color(0.11, 0.26, 0.36, 0.94)
const GLASS_TILE_PRESSED: Color = Color(0.09, 0.38, 0.44, 0.96)
const GLASS_TILE_DISABLED: Color = Color(0.048, 0.121, 0.145, 0.54)
const GLASS_INACTIVE_BG: Color = Color(0.056, 0.165, 0.198, 0.78)
const GLASS_INACTIVE_HOVER: Color = Color(0.11, 0.23, 0.36, 0.88)
const GLASS_ACTIVE_TEAL: Color = Color(0.07, 0.44, 0.48, 0.94)
const GLASS_ACTIVE_TEAL_HOVER: Color = Color(0.10, 0.54, 0.58, 0.98)
const GLASS_CORAL_BG: Color = Color(0.24, 0.11, 0.16, 0.92)
const GLASS_CORAL_HOVER: Color = Color(0.34, 0.14, 0.20, 0.96)
const RIM_ICE_HAIRLINE: Color = Color(0.45, 0.80, 0.96, 0.30)
const RIM_ICE_SOFT: Color = Color(0.54, 0.86, 0.98, 0.42)
const RIM_AQUA_ACCENT: Color = Color(0.36, 0.95, 0.88, 0.45)
const RIM_AQUA_BRIGHT: Color = Color(0.36, 0.95, 0.88, 0.90)
const AQUA_MINT: Color = Color(0.24, 0.88, 0.84, 1.0)
const AQUA_CYAN: Color = Color(0.32, 0.84, 0.96, 1.0)
const PEARL_WHITE: Color = Color(0.95, 0.99, 1.0, 1.0)
const SLATE_TEXT: Color = Color(0.74, 0.85, 0.94, 0.92)
const CHAMPAGNE_GOLD: Color = Color(0.97, 0.87, 0.56, 1.0)
const ORB_SAPPHIRE: Color = Color(0.064, 0.198, 0.238, 0.92)
const ORB_SAPPHIRE_ALT: Color = Color(0.10, 0.21, 0.35, 0.92)
const ORB_RIM_ICE: Color = Color(0.58, 0.86, 0.98, 0.68)
const ORB_RIM_AQUA: Color = Color(0.34, 0.96, 0.88, 0.88)
const ORB_RIM_CORAL: Color = Color(0.94, 0.50, 0.56, 0.78)
const ORB_RIM_GOLD: Color = Color(0.96, 0.84, 0.52, 0.76)

var _mode: String = "creature"
var _return_stage: int = GameState.Stage.MAIN_MENU
var _dna: Dictionary = {}
var _mirror_enabled: bool = true
var _test_drive: bool = false
var _active_tab: String = "build" # "build", "paint", "stats"
var _active_category: String = "all"
var _selected_spine_idx: int = -1
var _selected_part_idx: int = -1

var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []

var _cam: Camera3D
var _world_env: WorldEnvironment
var _studio_env_root: Node3D
var _pedestal_mesh: MeshInstance3D
var _pedestal_ring: MeshInstance3D
var _turntable_halo: MeshInstance3D = null
var _turntable_ticks: MultiMeshInstance3D = null
var _studio_orbit_ring: MeshInstance3D = null
var _ship_hover_halo: MeshInstance3D = null
var _pedestal_mat: StandardMaterial3D
var _orbit_yaw: float = 0.55
var _orbit_pitch: float = 0.25
var _orbit_dist: float = 4.2
var _cam_target_y: float = 0.75
## Distance of the current mode without any zoom, and what the size of the body makes of it.
var _mode_dist: float = 4.2
var _fit: float = 1.0
var _fit_goal: float = 1.0
var _look: Vector3 = Vector3(0.0, 0.75, 0.0)
var _look_goal: Vector3 = Vector3(0.0, 0.75, 0.0)
var _middle: float = 0.0
var _middle_goal: float = 0.0
var _fit_at_once: bool = true
const FIT_SHARE: float = 0.92
const FIT_LEAST: float = 0.85
const FIT_MOST: float = 3.2
var _turntable: Node3D
var _actor: Node3D
var _handles_root: Node3D
var _spine_handle_nodes: Array[MeshInstance3D] = []
var _part_halo: MeshInstance3D
var _front_arrow: MeshInstance3D
var _back_arrow: MeshInstance3D
var _front_arrow_pos: Vector3 = Vector3.ZERO
var _back_arrow_pos: Vector3 = Vector3.ZERO
var _front_arrow_dir: Vector3 = Vector3.BACK
var _back_arrow_dir: Vector3 = Vector3.FORWARD
var _socket_ring: MeshInstance3D
var _socket_ring_mat: StandardMaterial3D
var _symmetry_plane: MeshInstance3D
var _symmetry_plane_mat: StandardMaterial3D
var _sym_plane_timer: float = 0.0
var _target_ring: MeshInstance3D
var _drag_preview_node: Node3D
var _trash_ghost_mat: StandardMaterial3D
var _orig_part_mats: Dictionary = {} # MeshInstance3D instance_id -> Material

var _anim_time: float = 0.0
var _attach_bounce_timer: float = 0.0
var _dirty: bool = false

var _test_pos: Vector3 = Vector3.ZERO
var _test_target: Vector3 = Vector3.ZERO
var _has_test_target: bool = false
var _test_jump_vel: float = 0.0
var _test_y: float = 0.0
var _test_gliding: bool = false

# Touch / 3D Drag state
var _touches: Dictionary = {}
var _prev_pinch: float = 0.0
var _dragging_bg: bool = false
var _dragging_part_idx: int = -1
var _dragging_spine_idx: int = -1
var _dragging_arrow_end: String = "" # "front", "back", or ""
var _arrow_drag_start_pt: Vector3 = Vector3.ZERO
var _arrow_drag_triggered: bool = false
var _dragging_catalog_part_id: String = ""
var _pending_catalog_part_id: String = ""
var _pending_catalog_start_pos: Vector2 = Vector2.ZERO
var _drag_off_body: bool = false
var _drag_undo_pushed: bool = false
var _drag_orig_mirrored: bool = true
var _drag_snapped_center: bool = false
var _drag_moved: float = 0.0
var _last_drag_pos: Vector2 = Vector2.ZERO
var _mouse_down: bool = false
var _slider_undo_pushed: bool = false

# UI refs
var _ui_canvas: CanvasLayer
var _root_margin: MarginContainer
var _outer_vbox: VBoxContainer
var _top_margin: MarginContainer
var _top_row: HFlowContainer
var _orb_pair_margin: MarginContainer
var _top_pill_panel: PanelContainer
var _pill_build_btn: Button
var _pill_paint_btn: Button
var _pill_test_btn: Button
var _mode_bar: HFlowContainer
var _mode_btns: Dictionary = {}
var _layout_box: BoxContainer
var _left_panel: PanelContainer
var _right_panel: PanelContainer
var _category_scroll: ScrollContainer
var _category_row: HFlowContainer
var _catalog_scroll: ScrollContainer
var _catalog_flow: HFlowContainer
var _photos: PartPhotos
var _coat_photos: CreaturePhotos

## Name, main colour, pattern colour, belly colour, pattern.
const READY_LOOKS: Array[Array] = [
	["Dschungel", "#e8a33d", "#3b2418", "#fff1cf", 4],
	["Savanne", "#f0d9a0", "#a5572b", "#fff6e0", 5],
	["Tiefsee", "#2a6fb0", "#12284f", "#7ff2e6", 6],
	["Giftfrosch", "#ffd21f", "#1d1f2b", "#46c8ff", 1],
	["Koralle", "#ff7b6b", "#fff0e2", "#ffd9c2", 7],
	["Nachtblüte", "#5b3a8e", "#e86fc4", "#ffd3f1", 8],
]
var _inspector_box: VBoxContainer
var _inspector_scroll: ScrollContainer
var _bottom_dock_panel: PanelContainer
var _bottom_dock: HBoxContainer
var _dna_chip: Dictionary = {}
var _dna_label: Label
var _stats_header_row: HBoxContainer
var _stats_header_icon: TextureRect
var _stats_label: Label
var _hint_label: Label
var _name_edit: LineEdit
var _sym_btn: Button
var _rand_btn: Button
var _save_btn: Button
var _cancel_btn: Button
var _drawer_btn: Button
var _inspector_btn: Button
var _undo_btn: Button
var _redo_btn: Button
var _drawer_open: bool = true
var _inspector_open: bool = true
var _was_portrait_layout: bool = false
var _test_emote_bar: HFlowContainer
var _test_emote_margin: MarginContainer
var _delete_pill: PanelContainer
var _spine_radius_slider: HSlider
var _spine_radius_val_lbl: Label
var _slider_grabber_tex: ImageTexture


func setup_stage(params: Dictionary) -> void:
	_mode = str(params.get("mode", GameState.editor_mode))
	_return_stage = int(params.get("return_stage", GameState.editor_return_stage))


func _ready() -> void:
	TouchInput.set_gameplay_capture(false)
	TouchInput.orbit_drag.connect(_on_pad_orbit)
	_dna = CreatureDNA.sanitize(GameState.get_dna_for_mode(_mode))
	SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
	_open_purse()
	_build_shared_materials()
	_build_studio_3d()
	_build_ui()
	_rebuild_actor()
	_update_undo_buttons()
	_update_top_pill_highlights()
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_on_layout_changed(LayoutManager.get_layout_info())


func _exit_tree() -> void:
	_cancel_3d_drag()
	_orig_part_mats.clear()
	_spine_handle_nodes.clear()
	_slider_grabber_tex = null
	_turntable_halo = null
	_turntable_ticks = null
	_studio_orbit_ring = null
	_ship_hover_halo = null
	if LayoutManager != null and LayoutManager.layout_changed.is_connected(_on_layout_changed):
		LayoutManager.layout_changed.disconnect(_on_layout_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_touches.clear()
		_prev_pinch = 0.0
		_mouse_down = false
		_slider_undo_pushed = false
		_cancel_3d_drag()


static func _is_finite_vec2(v: Vector2) -> bool:
	return is_finite(v.x) and is_finite(v.y)


static func _is_finite_vec3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _mode_display_title() -> String:
	match _mode:
		"cell": return "ZELLE"
		"creature": return "KREATUR"
		"outfit": return "STAMM"
		"vehicle": return "FAHRZEUG"
		"building": return "GEBÄUDE"
		"spaceship": return "RAUMSCHIFF"
		_: return _mode.to_upper()


static func _diet_display_name(diet_raw: String) -> String:
	match diet_raw.to_lower():
		"herbivore": return "Pflanzenfresser"
		"carnivore": return "Fleischfresser"
		_: return "Allesfresser"


func _build_shared_materials() -> void:
	_trash_ghost_mat = StandardMaterial3D.new()
	_trash_ghost_mat.albedo_color = Color(1.0, 0.22, 0.26, 0.48)
	_trash_ghost_mat.emission = Color(1.0, 0.16, 0.20)
	_trash_ghost_mat.emission_energy_multiplier = 1.4
	_trash_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trash_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trash_ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_socket_ring_mat = StandardMaterial3D.new()
	_socket_ring_mat.albedo_color = Color(0.24, 0.96, 1.0, 0.92)
	_socket_ring_mat.emission = Color(0.18, 0.95, 1.0)
	_socket_ring_mat.emission_energy_multiplier = 2.2
	_socket_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_socket_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_socket_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_socket_ring_mat.no_depth_test = true

	_symmetry_plane_mat = StandardMaterial3D.new()
	_symmetry_plane_mat.albedo_color = Color(0.22, 0.94, 1.0, 0.0)
	_symmetry_plane_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_symmetry_plane_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_symmetry_plane_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_symmetry_plane_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED


## DNA the player owned when this design was opened, and what the design was worth then.
## Everything the editor books follows from these two, so undo, redo, random designs and
## cancel can never create or swallow DNA.
var _purse_dna: int = 0
var _purse_cost: int = 0


func _open_purse() -> void:
	_purse_dna = GameState.dna_points
	_purse_cost = _design_cost(_dna)


static func _design_cost(dna: Dictionary) -> int:
	var total: int = 0
	var parts: Variant = dna.get("parts", [])
	if parts is Array:
		for p: Variant in (parts as Array):
			if p is Dictionary:
				var info: Dictionary = PartCatalog.get_part(str((p as Dictionary).get("id", "")))
				total += maxi(0, int(info.get("dna_cost", 10)))
	return total


func _can_afford(dna: Dictionary) -> bool:
	return _return_stage == GameState.Stage.MAIN_MENU or _purse_dna + _purse_cost >= _design_cost(dna)


func _settle_purse() -> void:
	if _return_stage == GameState.Stage.MAIN_MENU:
		return
	var due: int = maxi(0, _purse_dna + _purse_cost - _design_cost(_dna))
	if due != GameState.dna_points:
		GameState.add_dna(due - GameState.dna_points)


func _on_cancel() -> void:
	if _return_stage != GameState.Stage.MAIN_MENU:
		GameState.add_dna(_purse_dna - GameState.dna_points)
	GameState.go_to_stage(_return_stage)


func _push_undo() -> void:
	_undo_stack.append(_dna.duplicate(true))
	while _undo_stack.size() > MAX_UNDO_HISTORY:
		_undo_stack.pop_front()
	_redo_stack.clear()
	_dirty = true
	_update_undo_buttons()
	if _save_btn != null and is_instance_valid(_save_btn):
		UITheme.set_orb_pulse(_save_btn, true)


func _do_undo() -> void:
	if _undo_stack.is_empty():
		return
	_cancel_3d_drag()
	_redo_stack.append(_dna.duplicate(true))
	while _redo_stack.size() > MAX_UNDO_HISTORY:
		_redo_stack.pop_front()
	var prev: Dictionary = _undo_stack.pop_back()
	_dna = CreatureDNA.sanitize(prev)
	var parts_arr: Array = _dna.get("parts", [])
	var spine_arr: Array = _dna.get("spine_nodes", [])
	_selected_part_idx = clampi(_selected_part_idx, -1, parts_arr.size() - 1)
	_selected_spine_idx = clampi(_selected_spine_idx, -1, spine_arr.size() - 1)
	AudioSynth.play_undo()
	_settle_purse()
	_rebuild_actor()
	_update_undo_buttons()


func _do_redo() -> void:
	if _redo_stack.is_empty():
		return
	_cancel_3d_drag()
	_undo_stack.append(_dna.duplicate(true))
	while _undo_stack.size() > MAX_UNDO_HISTORY:
		_undo_stack.pop_front()
	var nxt: Dictionary = _redo_stack.pop_back()
	_dna = CreatureDNA.sanitize(nxt)
	var parts_arr: Array = _dna.get("parts", [])
	var spine_arr: Array = _dna.get("spine_nodes", [])
	_selected_part_idx = clampi(_selected_part_idx, -1, parts_arr.size() - 1)
	_selected_spine_idx = clampi(_selected_spine_idx, -1, spine_arr.size() - 1)
	AudioSynth.play_click()
	_settle_purse()
	_rebuild_actor()
	_update_undo_buttons()


func _update_undo_buttons() -> void:
	if _undo_btn != null and is_instance_valid(_undo_btn):
		_undo_btn.disabled = _undo_stack.is_empty()
		var ulbl: Label = _undo_btn.get_node_or_null("OrbLabel") as Label
		if ulbl != null:
			ulbl.text = str(_undo_stack.size()) if not _undo_stack.is_empty() else "Undo"
		var uicon: CanvasItem = _undo_btn.get_node_or_null("OrbIcon") as CanvasItem
		if uicon != null:
			uicon.modulate = Color(0.58, 0.70, 0.82, 0.40) if _undo_btn.disabled else PEARL_WHITE
	if _redo_btn != null and is_instance_valid(_redo_btn):
		_redo_btn.disabled = _redo_stack.is_empty()
		var rlbl: Label = _redo_btn.get_node_or_null("OrbLabel") as Label
		if rlbl != null:
			rlbl.text = str(_redo_stack.size()) if not _redo_stack.is_empty() else "Redo"
		var ricon: CanvasItem = _redo_btn.get_node_or_null("OrbIcon") as CanvasItem
		if ricon != null:
			ricon.modulate = Color(0.58, 0.70, 0.82, 0.40) if _redo_btn.disabled else PEARL_WHITE


func _apply_mode_camera_defaults() -> void:
	match _mode:
		"cell":
			_orbit_yaw = 0.35
			_orbit_pitch = 0.78
			_orbit_dist = 3.8
			_cam_target_y = 0.3
		"building":
			_orbit_yaw = 0.58
			_orbit_pitch = 0.28
			_orbit_dist = 6.9
			_cam_target_y = 1.50
		"vehicle":
			_orbit_yaw = 0.55
			_orbit_pitch = 0.26
			_orbit_dist = 4.7
			_cam_target_y = 0.65
		"spaceship":
			_orbit_yaw = 0.55
			_orbit_pitch = 0.26
			_orbit_dist = 5.5
			_cam_target_y = 0.80
		"outfit":
			_orbit_yaw = 0.55
			_orbit_pitch = 0.24
			_orbit_dist = 4.45
			_cam_target_y = 0.76
		_:
			_orbit_yaw = 0.55
			_orbit_pitch = 0.25
			_orbit_dist = 3.6
			_cam_target_y = 0.72
	_mode_dist = _orbit_dist
	_look = Vector3(0.0, _cam_target_y, 0.0)
	_look_goal = _look
	_fit_at_once = true
	_update_camera()
	if LayoutManager.is_portrait:
		call_deferred("_update_camera")


func _build_studio_3d() -> void:
	_world_env = WorldEnvironment.new()
	add_child(_world_env)

	_cam = Camera3D.new()
	add_child(_cam)
	_apply_mode_camera_defaults()

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	key_light.light_energy = 0.90
	key_light.light_color = Color(1.0, 0.96, 0.90)
	key_light.shadow_enabled = true
	add_child(key_light)

	var rim_light: DirectionalLight3D = DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-20.0, -145.0, 0.0)
	rim_light.light_color = Color(0.58, 0.88, 1.0)
	rim_light.light_energy = 0.42
	add_child(rim_light)

	_studio_env_root = Node3D.new()
	add_child(_studio_env_root)

	_turntable = Node3D.new()
	add_child(_turntable)

	_pedestal_mesh = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 2.05
	cyl.bottom_radius = 2.25
	cyl.height = 0.24
	_pedestal_mesh.mesh = cyl
	_pedestal_mesh.position = Vector3(0.0, -0.12, 0.0)
	_pedestal_mat = StandardMaterial3D.new()
	_pedestal_mat.albedo_color = Color(0.22, 0.34, 0.46)
	_pedestal_mat.metallic = 0.05
	_pedestal_mat.roughness = 0.72
	_pedestal_mesh.material_override = _pedestal_mat
	_turntable.add_child(_pedestal_mesh)

	_pedestal_ring = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = 1.94
	tm.outer_radius = 2.04
	_pedestal_ring.mesh = tm
	_pedestal_ring.position = Vector3(0.0, 0.01, 0.0)
	var ring_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.20, 0.72, 0.70), 0.38, 0.12, Color(0.12, 0.46, 0.46))
	_pedestal_ring.material_override = ring_mat
	_turntable.add_child(_pedestal_ring)

	# Creation Lab concentric calibration rings & radial compass ticks (attached to _pedestal_ring to follow ped_y)
	var inner_ring: MeshInstance3D = MeshInstance3D.new()
	inner_ring.name = "TurntableInnerRing"
	var ir_torus: TorusMesh = TorusMesh.new()
	ir_torus.inner_radius = 1.18
	ir_torus.outer_radius = 1.24
	ir_torus.rings = 48
	ir_torus.ring_segments = 10
	inner_ring.mesh = ir_torus
	inner_ring.position = Vector3(0.0, -0.002, 0.0)
	inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ir_mat: StandardMaterial3D = StandardMaterial3D.new()
	ir_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ir_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ir_mat.albedo_color = Color(0.32, 0.86, 0.94, 0.44)
	ir_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	inner_ring.material_override = ir_mat
	_pedestal_ring.add_child(inner_ring)

	var center_crest: MeshInstance3D = MeshInstance3D.new()
	center_crest.name = "TurntableCenterCrest"
	var cc_torus: TorusMesh = TorusMesh.new()
	cc_torus.inner_radius = 0.46
	cc_torus.outer_radius = 0.51
	cc_torus.rings = 36
	cc_torus.ring_segments = 10
	center_crest.mesh = cc_torus
	center_crest.position = Vector3(0.0, -0.002, 0.0)
	center_crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cc_mat: StandardMaterial3D = StandardMaterial3D.new()
	cc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cc_mat.albedo_color = Color(0.28, 0.78, 0.84, 0.36)
	cc_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	center_crest.material_override = cc_mat
	_pedestal_ring.add_child(center_crest)

	var ticks_mm: MultiMesh = MultiMesh.new()
	ticks_mm.transform_format = MultiMesh.TRANSFORM_3D
	ticks_mm.instance_count = 8
	var tick_box: BoxMesh = BoxMesh.new()
	tick_box.size = Vector3(0.045, 0.014, 0.24)
	var tick_mat: StandardMaterial3D = StandardMaterial3D.new()
	tick_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tick_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tick_mat.albedo_color = Color(0.38, 0.90, 0.96, 0.42)
	tick_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	tick_box.material = tick_mat
	ticks_mm.mesh = tick_box
	for ti: int in range(8):
		var t_ang: float = float(ti) * TAU / 8.0
		var t_pos: Vector3 = Vector3(sin(t_ang) * 1.58, -0.002, cos(t_ang) * 1.58)
		var t_sc: Vector3 = Vector3(1.0, 1.0, 1.35 if ti % 2 == 0 else 0.85)
		ticks_mm.set_instance_transform(ti, Transform3D(Basis(Vector3.UP, t_ang).scaled(t_sc), t_pos))
	var ticks_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	ticks_mmi.name = "TurntableCompassTicks"
	ticks_mmi.multimesh = ticks_mm
	ticks_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pedestal_ring.add_child(ticks_mmi)
	_turntable_ticks = ticks_mmi

	var tt_halo_mesh: TorusMesh = TorusMesh.new()
	tt_halo_mesh.inner_radius = 2.02
	tt_halo_mesh.outer_radius = 2.12
	tt_halo_mesh.rings = 48
	tt_halo_mesh.ring_segments = 10
	var tt_halo_mat: StandardMaterial3D = StandardMaterial3D.new()
	tt_halo_mat.albedo_color = Color(0.32, 0.96, 1.0, 0.28)
	tt_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tt_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tt_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tt_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	tt_halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tt_halo: MeshInstance3D = MeshInstance3D.new()
	tt_halo.name = "TurntableHologramHalo"
	tt_halo.mesh = tt_halo_mesh
	tt_halo.material_override = tt_halo_mat
	tt_halo.position = Vector3(0.0, 0.035, 0.0)
	tt_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pedestal_ring.add_child(tt_halo)
	_turntable_halo = tt_halo

	# Glowing cyan Socket Snap Ring (shown during drag snap onto body)
	_socket_ring = MeshInstance3D.new()
	var sr_torus: TorusMesh = TorusMesh.new()
	sr_torus.inner_radius = 0.14
	sr_torus.outer_radius = 0.185
	sr_torus.rings = 24
	sr_torus.ring_segments = 12
	_socket_ring.mesh = sr_torus
	_socket_ring.material_override = _socket_ring_mat
	_socket_ring.visible = false
	_turntable.add_child(_socket_ring)

	# Translucent cyan Symmetry Plane along x = 0
	_symmetry_plane = MeshInstance3D.new()
	var sp_quad: QuadMesh = QuadMesh.new()
	sp_quad.size = Vector2(3.6, 2.6)
	_symmetry_plane.mesh = sp_quad
	_symmetry_plane.rotation = Vector3(0.0, PI * 0.5, 0.0)
	_symmetry_plane.position = Vector3(0.0, 0.85, 0.0)
	_symmetry_plane.material_override = _symmetry_plane_mat
	_symmetry_plane.visible = false
	_turntable.add_child(_symmetry_plane)

	# Test-drive tap target ring
	_target_ring = MeshInstance3D.new()
	var t_torus: TorusMesh = TorusMesh.new()
	t_torus.inner_radius = 0.18
	t_torus.outer_radius = 0.26
	_target_ring.mesh = t_torus
	_target_ring.material_override = PartMeshFactory.make_solid_material(Color(1.0, 0.85, 0.30), 0.2, 0.1, Color(0.95, 0.72, 0.20))
	_target_ring.visible = false
	_turntable.add_child(_target_ring)

	_handles_root = Node3D.new()
	_turntable.add_child(_handles_root)

	_rebuild_studio_environment()


func _rebuild_studio_environment() -> void:
	_studio_orbit_ring = null
	_ship_hover_halo = null
	if _studio_env_root != null:
		for ch: Node in _studio_env_root.get_children():
			ch.queue_free()

	if _pedestal_mat != null:
		_pedestal_mat.albedo_color = Color(0.22, 0.34, 0.46) if (_mode != "cell" and _mode != "spaceship") else Color(0.10, 0.22, 0.34)
		_pedestal_mat.metallic = 0.05
		_pedestal_mat.roughness = 0.72 if (_mode != "cell" and _mode != "spaceship") else 0.70
	if _pedestal_mesh != null and _pedestal_ring != null:
		var ped_y: float = -0.72 if _mode == "cell" else 0.0
		_pedestal_mesh.position = Vector3(0.0, ped_y - 0.12, 0.0)
		_pedestal_ring.position = Vector3(0.0, ped_y + 0.01, 0.0)
	if _symmetry_plane != null:
		_symmetry_plane.position = Vector3(0.0, 0.15 if _mode == "cell" else 0.85, 0.0)

	if _world_env != null:
		var env: Environment = Environment.new()
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 0.88
		env.glow_enabled = true
		env.glow_intensity = 0.12
		env.glow_bloom = 0.03
		env.glow_hdr_threshold = 1.35
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.08
		env.adjustment_saturation = 1.14
		env.adjustment_brightness = 0.96
		if _mode == "cell":
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0.03, 0.18, 0.28)
		elif _mode == "spaceship":
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0.02, 0.04, 0.10)
		else:
			var sky: Sky = Sky.new()
			var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
			sky_mat.sky_top_color = Color(0.16, 0.44, 0.76)
			sky_mat.sky_horizon_color = Color(0.46, 0.66, 0.80)
			sky_mat.ground_horizon_color = Color(0.32, 0.56, 0.38)
			sky_mat.ground_bottom_color = Color(0.16, 0.36, 0.20)
			sky_mat.sun_angle_max = 18.0
			sky.sky_material = sky_mat
			env.background_mode = Environment.BG_SKY
			env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.68, 0.78, 0.88) if _mode != "cell" else Color(0.38, 0.72, 0.84)
		env.ambient_light_energy = 0.48
		_world_env.environment = env

	if _studio_env_root == null:
		return

	FloraKit.set_water_level()
	if _mode != "cell" and _mode != "spaceship":
		WorldSky.build(_studio_env_root)
		WorldSky.set_light(0.75, Vector3(0.4, 0.75, 0.5), Vector3.UP)
		var meadow_mat: StandardMaterial3D = AssetLib.make_grass_material(0.24)
		var meadow: MeshInstance3D = PartMeshFactory._cylinder(38.0, 0.4, meadow_mat)
		meadow.position = Vector3(0.0, -0.42, 0.0)
		_studio_env_root.add_child(meadow)

		var hill_m: StandardMaterial3D = AssetLib.make_grass_material(0.18, Color(0.86, 0.96, 0.88))
		for hi: int in range(6):
			var hang: float = float(hi) * TAU / 6.0 + 0.5
			var hill: MeshInstance3D = PartMeshFactory._sphere(7.5, hill_m)
			hill.scale = Vector3(1.6, 0.32, 1.2)
			hill.position = Vector3(cos(hang) * 24.0, -1.2, sin(hang) * 24.0)
			_studio_env_root.add_child(hill)

		for ti: int in range(10):
			var ang: float = float(ti) * TAU / 10.0 + 0.3
			var tree: MeshInstance3D = FloraKit.make_tree(ti, 1.48 + float(ti % 3) * 0.16)
			tree.position = Vector3(cos(ang) * 21.5, -0.24, sin(ang) * 21.5)
			tree.rotation.y = ang * 1.7
			_studio_env_root.add_child(tree)

		for ri: int in range(7):
			var rang: float = float(ri) * TAU / 7.0 + 0.22
			var rdist: float = 5.4 + float(ri % 3) * 1.8
			var rscale: float = 0.72 + float(ri % 3) * 0.26
			var rock: MeshInstance3D = FloraKit.make_rock(ri, rscale)
			rock.position = Vector3(cos(rang) * rdist, -0.22, sin(rang) * rdist)
			rock.rotation.y = rang * 1.9
			_studio_env_root.add_child(rock)

		for mi: int in range(6):
			var mang: float = float(mi) * TAU / 6.0 + 0.65
			var mdist: float = 4.6 + float(mi % 2) * 2.1
			var mscale: float = 0.42 + float(mi % 3) * 0.14
			var mush: MeshInstance3D = FloraKit.make_mushroom(mi, mscale)
			mush.position = Vector3(cos(mang) * mdist, -0.22, sin(mang) * mdist)
			mush.rotation.y = mang * 2.1
			_studio_env_root.add_child(mush)

		for fi: int in range(18):
			var fang: float = float(fi) * TAU / 18.0 + 0.15
			var fdist: float = 3.2 + float(fi % 3) * 1.4
			var fl: MeshInstance3D = MeshInstance3D.new()
			fl.mesh = FloraKit.blossom_mesh()
			fl.material_override = FloraKit.foliage_material()
			fl.rotation.y = fang * 3.1
			fl.position = Vector3(cos(fang) * fdist, -0.22, sin(fang) * fdist)
			_studio_env_root.add_child(fl)

		var cloud_m: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.84, 0.88, 0.92), 0.95)
		for ci: int in range(5):
			var cang: float = float(ci) * TAU / 5.0 + 0.4
			var croot: Node3D = Node3D.new()
			croot.position = Vector3(cos(cang) * 22.0, 9.5 + float(ci % 2) * 1.4, sin(cang) * 22.0)
			for puff: Vector3 in [Vector3(0, 0, 0), Vector3(1.1, -0.2, 0.3), Vector3(-1.0, -0.15, -0.2)]:
				var p: MeshInstance3D = PartMeshFactory._sphere(1.25, cloud_m)
				p.scale = Vector3(1.3, 0.65, 1.0)
				p.position = puff
				croot.add_child(p)
			_studio_env_root.add_child(croot)

	elif _mode == "cell":
		var floor_mi: MeshInstance3D = PartMeshFactory._cylinder(26.0, 0.25, PartMeshFactory.make_solid_material(Color(0.05, 0.26, 0.38), 0.55))
		floor_mi.position = Vector3(0.0, -1.20, 0.0)
		_studio_env_root.add_child(floor_mi)
		var jelly_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.32, 0.92, 0.98, 0.42), 0.15, 0.0, Color(0.22, 0.78, 0.92))
		for ci: int in range(6):
			var cang: float = float(ci) * TAU / 6.0 + 0.35
			var coral: Node3D = AssetLib.spawn_model("coral_fan", 0.85, Color(1.0, 1.0, 1.0))
			if coral != null:
				_style_coral_fan(coral, ci)
				coral.position = Vector3(cos(cang) * 6.8, -1.05, sin(cang) * 6.8)
				coral.rotation.y = cang
				_studio_env_root.add_child(coral)
		for ji: int in range(4):
			var jang: float = float(ji) * TAU / 4.0 + 0.5
			var jell: Node3D = AssetLib.spawn_model("deep_jellyfish", 0.75, Color.WHITE, jelly_mat)
			if jell != null:
				jell.position = Vector3(cos(jang) * 11.8, 1.6 + float(ji % 2) * 1.1, sin(jang) * 11.8)
				_studio_env_root.add_child(jell)

	elif _mode == "spaceship":
		var sky_dome: MeshInstance3D = MeshInstance3D.new()
		var sky_sphere: SphereMesh = SphereMesh.new()
		sky_sphere.radius = 65.0
		sky_sphere.height = 130.0
		sky_sphere.radial_segments = 48
		sky_sphere.rings = 24
		sky_dome.mesh = sky_sphere
		sky_dome.material_override = LookKit.make_starfield_material(1.0)
		sky_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_studio_env_root.add_child(sky_dome)

		var smat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.95, 0.98, 1.0), 0.1, 0.0, Color(0.95, 0.98, 1.0))
		var rng_s: RandomNumberGenerator = RandomNumberGenerator.new()
		rng_s.seed = 9191
		for si: int in range(65):
			var st: MeshInstance3D = PartMeshFactory._sphere(rng_s.randf_range(0.05, 0.12), smat)
			var sa: float = rng_s.randf_range(0.0, TAU)
			var sr: float = rng_s.randf_range(12.0, 22.0)
			st.position = Vector3(cos(sa) * sr, rng_s.randf_range(-2.0, 14.0), sin(sa) * sr)
			_studio_env_root.add_child(st)
		var planet_orb: MeshInstance3D = PartMeshFactory._sphere(2.6, AssetLib.make_planet_material(Color(0.75, 0.90, 1.0)))
		planet_orb.name = "StudioOrbitPlanet"
		planet_orb.position = Vector3(-9.5, 4.2, -13.5)
		_studio_env_root.add_child(planet_orb)

		var orb_ring_m: TorusMesh = TorusMesh.new()
		orb_ring_m.inner_radius = 3.15
		orb_ring_m.outer_radius = 3.24
		orb_ring_m.rings = 40
		orb_ring_m.ring_segments = 10
		var orb_ring_mat: StandardMaterial3D = StandardMaterial3D.new()
		orb_ring_mat.albedo_color = Color(0.32, 0.90, 1.0, 0.40)
		orb_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		orb_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		orb_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		orb_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		orb_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var orb_ring: MeshInstance3D = MeshInstance3D.new()
		orb_ring.name = "StudioPlanetOrbitRing"
		orb_ring.mesh = orb_ring_m
		orb_ring.material_override = orb_ring_mat
		orb_ring.rotation_degrees = Vector3(22.0, 0.0, -14.0)
		orb_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		planet_orb.add_child(orb_ring)
		_studio_orbit_ring = orb_ring

		var hover_m: TorusMesh = TorusMesh.new()
		hover_m.inner_radius = 0.82
		hover_m.outer_radius = 0.94
		hover_m.rings = 32
		hover_m.ring_segments = 10
		var hover_mat: StandardMaterial3D = StandardMaterial3D.new()
		hover_mat.albedo_color = Color(0.34, 0.96, 1.0, 0.42)
		hover_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hover_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hover_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hover_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		hover_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var hover_mi: MeshInstance3D = MeshInstance3D.new()
		hover_mi.name = "ShipHoverHalo"
		hover_mi.mesh = hover_m
		hover_mi.material_override = hover_mat
		hover_mi.position = Vector3(0.0, 0.05, 0.0)
		hover_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_studio_env_root.add_child(hover_mi)
		_ship_hover_halo = hover_mi


static func _style_coral_fan(node: Node, variant_idx: int) -> void:
	var warm_tints: Array[Color] = [
		Color(1.0, 0.84, 0.76),
		Color(1.0, 0.78, 0.86),
		Color(1.0, 0.90, 0.76),
	]
	var warm_emissions: Array[Color] = [
		Color(0.94, 0.56, 0.44),
		Color(0.92, 0.48, 0.64),
		Color(0.94, 0.68, 0.42),
	]
	var tint_col: Color = warm_tints[variant_idx % warm_tints.size()]
	var em_col: Color = warm_emissions[variant_idx % warm_emissions.size()]
	_apply_coral_fan_mats(node, tint_col, em_col)


static func _apply_coral_fan_mats(node: Node, tint_col: Color, em_col: Color) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var node_key: String = mi.name.to_lower()
			var mesh_key: String = mi.mesh.resource_name.to_lower()
			for s: int in range(mi.mesh.get_surface_count()):
				var active_mat: Material = mi.get_surface_override_material(s)
				if active_mat == null:
					active_mat = mi.mesh.surface_get_material(s)
				if not (active_mat is StandardMaterial3D):
					continue
				var base_sm: StandardMaterial3D = active_mat as StandardMaterial3D
				var mat_key: String = base_sm.resource_name.to_lower()
				var key: String = "%s %s %s" % [mat_key, node_key, mesh_key]
				var dup: StandardMaterial3D = base_sm.duplicate() as StandardMaterial3D
				if key.contains("rock") or key.contains("reef"):
					dup.emission_enabled = false
				else:
					dup.albedo_color = dup.albedo_color * tint_col
					if dup.emission_enabled:
						dup.emission = dup.emission.lerp(em_col, 0.45)
						dup.emission_energy_multiplier = minf(dup.emission_energy_multiplier, 0.44)
					else:
						dup.emission_enabled = true
						dup.emission = em_col
						dup.emission_energy_multiplier = 0.28
					dup.rim_enabled = true
					dup.rim = 0.36
					dup.rim_tint = 0.24
				mi.set_surface_override_material(s, dup)
	for ch: Node in node.get_children():
		_apply_coral_fan_mats(ch, tint_col, em_col)


func _get_portrait_drawer_bottom_y(vp: Vector2) -> float:
	var active_panel: PanelContainer = null
	if _drawer_open and _left_panel != null and _left_panel.visible:
		active_panel = _left_panel
	elif _inspector_open and _right_panel != null and _right_panel.visible:
		active_panel = _right_panel
	if active_panel != null:
		var prect: Rect2 = active_panel.get_global_rect()
		if prect.size.y >= 40.0 and prect.size.x > vp.x * 0.5 and prect.end.y < vp.y * 0.75:
			return prect.end.y
		var est_chrome: float = 138.0 if _mode_bar != null else 104.0
		var est_dh: float = active_panel.custom_minimum_size.y
		return clampf(est_chrome + est_dh, 0.0, vp.y * 0.60)
	return 0.0


func _get_portrait_dock_top_y(vp: Vector2) -> float:
	if _bottom_dock_panel != null and _bottom_dock_panel.visible:
		var drect: Rect2 = _bottom_dock_panel.get_global_rect()
		if drect.size.y >= 20.0 and drect.size.y < vp.y * 0.25 and drect.position.y > vp.y * 0.65:
			return drect.position.y
	return vp.y - 80.0


func _update_camera() -> void:
	if _cam == null or not is_instance_valid(_cam):
		return
	if not is_finite(_orbit_dist):
		_orbit_dist = 4.2
	if not is_finite(_orbit_yaw):
		_orbit_yaw = 0.55
	if not is_finite(_orbit_pitch):
		_orbit_pitch = 0.25
	_orbit_dist = clampf(_orbit_dist, 2.2, 8.5)
	_orbit_pitch = clampf(_orbit_pitch, -0.15, 1.32)
	var vp: Vector2 = LayoutManager.viewport_size
	if (not _is_finite_vec2(vp) or vp.x <= 1.0 or vp.y <= 1.0) and get_viewport() != null:
		vp = get_viewport().get_visible_rect().size
	if not _is_finite_vec2(vp) or vp.x <= 1.0 or vp.y <= 1.0:
		return
	var is_port: bool = LayoutManager.is_portrait
	var eff_dist: float = _orbit_dist
	if is_port:
		# Compensate Godot's vertical-locked FOV so narrow portrait screens keep full subject width
		var aspect: float = maxf(0.35, vp.x / maxf(1.0, vp.y))
		var port_dist_mult: float = clampf(1.18 / aspect, 1.55, 2.35)
		eff_dist = _orbit_dist * port_dist_mult

	eff_dist *= _fit
	var target: Vector3 = _look
	var horiz: float = cos(_orbit_pitch) * eff_dist
	var cam_pos: Vector3 = target + Vector3(sin(_orbit_yaw) * horiz, sin(_orbit_pitch) * eff_dist, cos(_orbit_yaw) * horiz)
	_cam.look_at_from_position(cam_pos, target)

	# The subject stands in the middle of what the panels leave free.
	var vp_h: float = maxf(vp.y, 1.0)
	var world_per_px: float = (2.0 * eff_dist * tan(deg_to_rad(_cam.fov * 0.5))) / vp_h
	var off: Vector2 = _open_window(vp).get_center() - vp * 0.5
	_cam.h_offset = -off.x * world_per_px
	# Positive v_offset shifts frustum up, moving the world subject down on screen
	_cam.v_offset = off.y * world_per_px + _middle * eff_dist


## The part of the screen between the bars and panels.
func _open_window(vp: Vector2) -> Rect2:
	if _test_drive:
		return Rect2(Vector2.ZERO, vp)
	var left: float = 0.0
	var right: float = vp.x
	var top: float = 0.0
	if _mode_bar != null and is_instance_valid(_mode_bar) and _mode_bar.is_visible_in_tree():
		top = _mode_bar.get_global_rect().end.y
	elif _top_row != null and is_instance_valid(_top_row) and _top_row.is_visible_in_tree():
		top = _top_row.get_global_rect().end.y
	if LayoutManager.is_portrait:
		top = maxf(top, _get_portrait_drawer_bottom_y(vp))
	else:
		if _left_panel != null and _drawer_open:
			left = _left_panel.custom_minimum_size.x
		if _right_panel != null and _inspector_open:
			right = vp.x - _right_panel.custom_minimum_size.x
	var bottom: float = _get_portrait_dock_top_y(vp)
	if right < left + 60.0 or bottom < top + 60.0:
		return Rect2(Vector2.ZERO, vp)
	return Rect2(left, top, right - left, bottom - top)


## How far away the camera has to be from `look` so that all `points` are inside a window
## that reaches `reach` (tangents of the angles) to each side of the middle. The second number is how
## much higher than `look` the middle of the picture is: seen from above, the near end is the larger one.
static func distance_to_fit(points: PackedVector3Array, look: Vector3, yaw: float, pitch: float, reach: Vector2) -> Vector2:
	var toward: Vector3 = Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var side: Vector3 = Vector3(cos(yaw), 0.0, -sin(yaw))
	var up: Vector3 = toward.cross(side)
	var need: float = 0.0
	var mid: float = 0.0
	for turn: int in range(4):
		need = 0.0
		for p: Vector3 in points:
			var q: Vector3 = p - look
			var high: float = q.dot(up)
			var room: float = reach.y + mid if high > 0.0 else reach.y - mid
			need = maxf(need, q.dot(toward) + maxf(absf(q.dot(side)) / reach.x, absf(high) / room))
		var top: float = -INF
		var low: float = INF
		for p: Vector3 in points:
			var q: Vector3 = p - look
			var tall: float = q.dot(up) / maxf(0.1, need - q.dot(toward))
			top = maxf(top, tall)
			low = minf(low, tall)
		mid = clampf((top + low) * 0.5, -reach.y * 0.5, reach.y * 0.5)
	return Vector2(need, mid)


## Corners of everything that is part of the body.
func _body_corners() -> PackedVector3Array:
	var out: PackedVector3Array = []
	if _actor == null or not is_instance_valid(_actor) or not _actor.is_inside_tree():
		return out
	var home: Transform3D = _actor.global_transform.affine_inverse()
	for node: Node in _actor.find_children("*", "MeshInstance3D", true, false):
		var piece: MeshInstance3D = node as MeshInstance3D
		if piece.mesh == null or not piece.is_visible_in_tree():
			continue
		var at: Transform3D = home * piece.global_transform
		var box: AABB = piece.get_aabb()
		for i: int in range(8):
			var corner: Vector3 = at * box.get_endpoint(i)
			if _is_finite_vec3(corner):
				out.append(corner)
	return out


## Looks at the whole body: whatever grows stays in the picture. The zoom of the player counts on top.
func _refit() -> void:
	if _cam == null or _test_drive or _dragging_part_idx >= 0 or _dragging_spine_idx >= 0:
		return
	var points: PackedVector3Array = _body_corners()
	var vp: Vector2 = LayoutManager.viewport_size
	if points.is_empty() or not _is_finite_vec2(vp) or vp.x <= 1.0 or vp.y <= 1.0:
		return
	var box: AABB = AABB(points[0], Vector3.ZERO)
	for p: Vector3 in points:
		box = box.expand(p)
	_look_goal = Vector3(0.0, box.get_center().y, box.get_center().z)
	if _front_arrow != null and is_instance_valid(_front_arrow) and _front_arrow.visible:
		points.append(_front_arrow_pos + _front_arrow_dir * 0.25)
		points.append(_back_arrow_pos + _back_arrow_dir * 0.25)
	var window: Rect2 = _open_window(vp)
	var reach: Vector2 = window.size / vp.y * tan(deg_to_rad(_cam.fov * 0.5)) * FIT_SHARE
	var usual: float = _mode_dist
	if LayoutManager.is_portrait:
		usual *= clampf(1.18 / maxf(0.35, vp.x / vp.y), 1.55, 2.35)
	var found: Vector2 = distance_to_fit(points, _look_goal, _orbit_yaw, _orbit_pitch, reach)
	_fit_goal = clampf(found.x / usual, FIT_LEAST, FIT_MOST)
	_middle_goal = found.y
	if _fit_at_once:
		_fit_at_once = false
		_fit = _fit_goal
		_look = _look_goal
		_middle = _middle_goal
	_update_camera()


func _glide_camera(delta: float) -> void:
	if absf(_fit - _fit_goal) < 0.002 and absf(_middle - _middle_goal) < 0.001 and _look.distance_squared_to(_look_goal) < 0.00001:
		return
	var step: float = 1.0 - exp(-delta * 6.0)
	_fit = lerpf(_fit, _fit_goal, step)
	_middle = lerpf(_middle, _middle_goal, step)
	_look = _look.lerp(_look_goal, step)
	_update_camera()


func _rebuild_actor() -> void:
	_orig_part_mats.clear()
	if _actor != null:
		if is_instance_valid(_actor):
			_actor.queue_free()
		_actor = null
	_dna = CreatureDNA.sanitize(_dna)
	SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
	_actor = PartMeshFactory.build_creature_actor(_dna)
	if _mode in ["vehicle", "building", "spaceship"]:
		var body_root: Node3D = _actor.get_node_or_null("BodyRoot") as Node3D
		if body_root != null:
			var spine_body: MeshInstance3D = body_root.get_node_or_null("SpineBody") as MeshInstance3D
			if spine_body != null:
				var cols: Dictionary = _dna.get("colors", {})
				var base_col: Color = Color.from_string(str(cols.get("base", "#44a6ff")), Color(0.27, 0.65, 1.0))
				var shell_mat: StandardMaterial3D = StandardMaterial3D.new()
				shell_mat.albedo_color = base_col
				if _mode == "building":
					shell_mat.roughness = 0.42
					shell_mat.metallic = 0.12
					shell_mat.clearcoat_enabled = true
					shell_mat.clearcoat = 0.28
					shell_mat.clearcoat_roughness = 0.36
				else:
					shell_mat.roughness = 0.24
					shell_mat.metallic = 0.38
					shell_mat.clearcoat_enabled = true
					shell_mat.clearcoat = 0.62
					shell_mat.clearcoat_roughness = 0.18
				spine_body.material_override = shell_mat
	if _turntable != null and is_instance_valid(_turntable):
		_turntable.add_child(_actor)
	_actor.position = Vector3(_test_pos.x, _test_y, _test_pos.z) if _test_drive else Vector3.ZERO
	_rebuild_handles()
	_refresh_stats_and_inspector()
	_refit()


func _sync_actor_in_place() -> void:
	if _actor == null or not is_instance_valid(_actor):
		_rebuild_actor()
		return
	var body_root: Node3D = _actor.get_node_or_null("BodyRoot") as Node3D
	if body_root == null:
		_rebuild_actor()
		return
	var spine_nodes: Array = _dna.get("spine_nodes", [])
	var spine_body: MeshInstance3D = body_root.get_node_or_null("SpineBody") as MeshInstance3D
	if spine_body != null and is_instance_valid(spine_body) and not spine_nodes.is_empty():
		spine_body.mesh = PartMeshFactory.build_closed_spine_mesh(spine_nodes)
	if _mode == "cell" and not spine_nodes.is_empty():
		var nuc: MeshInstance3D = body_root.get_node_or_null("CellNucleus") as MeshInstance3D
		if nuc != null and is_instance_valid(nuc):
			var mid_idx: int = spine_nodes.size() / 2
			var mid_node: Dictionary = spine_nodes[mid_idx]
			var nuc_pos: Vector3 = CreatureDNA._to_vec3(mid_node.get("pos", [0.0, 0.0, 0.0]))
			if _is_finite_vec3(nuc_pos):
				nuc.position = nuc_pos
	var parts: Array = _dna.get("parts", [])
	for ch: Node in body_root.get_children():
		if not (ch is Node3D) or not ch.has_meta("part_index"):
			continue
		var pnode: Node3D = ch as Node3D
		var pidx: int = int(pnode.get_meta("part_index"))
		if pidx < 0 or pidx >= parts.size():
			pnode.visible = false
			continue
		var pd: Dictionary = parts[pidx]
		var side: float = float(pnode.get_meta("side", 1.0))
		var p_pos: Vector3 = CreatureDNA._to_vec3(pd.get("pos", [0.0, 0.8, 0.0]))
		var p_rot: Vector3 = CreatureDNA._to_vec3(pd.get("rot", [0.0, 0.0, 0.0]))
		if not _is_finite_vec3(p_pos):
			p_pos = Vector3(0.0, 0.0 if _mode == "cell" else 0.8, 0.0)
		if not _is_finite_vec3(p_rot):
			p_rot = Vector3.ZERO
		var p_scale: float = float(pd.get("scale", 1.0))
		if not is_finite(p_scale) or p_scale <= 0.01:
			p_scale = 1.0
		p_scale = clampf(p_scale, 0.1, 4.0)
		var mirrored: bool = bool(pd.get("mirrored", false)) and absf(p_pos.x) > 0.04
		if side < 0.0:
			pnode.visible = mirrored
		else:
			pnode.visible = true
		pnode.position = Vector3(p_pos.x * side, p_pos.y, p_pos.z)
		pnode.rotation = Vector3(p_rot.x, p_rot.y * side, p_rot.z * side)
		pnode.scale = Vector3(p_scale * side, p_scale, p_scale)
		pnode.set_meta("rest_pos", pnode.position)
		pnode.set_meta("rest_rot", pnode.rotation)
		var show_trash: bool = (_drag_off_body and pidx == _dragging_part_idx)
		_set_subtree_trash_tint(pnode, show_trash)

	_sync_handles_in_place()


func _should_show_spine_handles() -> bool:
	var is_rigid_mode: bool = (_mode in ["vehicle", "building", "spaceship"])
	if not is_rigid_mode:
		return true
	return (_selected_spine_idx >= 0) or (_dragging_spine_idx >= 0) or (not _dragging_arrow_end.is_empty())


func _sync_handles_in_place() -> void:
	var spine_nodes: Array = _dna.get("spine_nodes", [])
	if _spine_handle_nodes.size() != spine_nodes.size():
		_rebuild_handles()
		return
	var show_sp: bool = _should_show_spine_handles()
	for i: int in range(spine_nodes.size()):
		var sn: Dictionary = spine_nodes[i]
		var hnode: MeshInstance3D = _spine_handle_nodes[i]
		if is_instance_valid(hnode):
			hnode.position = CreatureDNA._to_vec3(sn.get("pos", [0.0, 0.8, 0.0]))
			hnode.visible = show_sp
	_update_extension_arrows()
	var parts: Array = _dna.get("parts", [])
	if _part_halo != null and is_instance_valid(_part_halo):
		if _selected_part_idx >= 0 and _selected_part_idx < parts.size():
			var pd: Dictionary = parts[_selected_part_idx]
			_part_halo.visible = not (_drag_off_body and _dragging_part_idx == _selected_part_idx)
			_part_halo.position = CreatureDNA._to_vec3(pd.get("pos", [0.0, 0.8, 0.0]))
		else:
			_part_halo.visible = false


func _set_subtree_trash_tint(root_node: Node, enabled: bool) -> void:
	if root_node == null or not is_instance_valid(root_node):
		return
	if root_node is MeshInstance3D:
		var mi: MeshInstance3D = root_node as MeshInstance3D
		var iid: int = mi.get_instance_id()
		if enabled:
			if not _orig_part_mats.has(iid):
				_orig_part_mats[iid] = mi.material_override
			mi.material_override = _trash_ghost_mat
		else:
			if _orig_part_mats.has(iid):
				mi.material_override = _orig_part_mats[iid] as Material
				_orig_part_mats.erase(iid)
	for ch: Node in root_node.get_children():
		_set_subtree_trash_tint(ch, enabled)


func _orient_node_to_normal(node: Node3D, normal: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var n: Vector3 = normal.normalized() if (_is_finite_vec3(normal) and normal.length_squared() > 0.0001) else Vector3.UP
	var up_ref: Vector3 = Vector3.FORWARD if absf(n.dot(Vector3.UP)) > 0.96 else Vector3.UP
	var right: Vector3 = up_ref.cross(n).normalized()
	var fwd: Vector3 = n.cross(right).normalized()
	node.basis = Basis(right, n, fwd)


func _update_socket_ring(world_pos: Vector3, normal: Vector3, show: bool, scale_f: float = 1.0) -> void:
	if _socket_ring == null or not is_instance_valid(_socket_ring):
		return
	if show and (not _is_finite_vec3(world_pos) or not _is_finite_vec3(normal) or not is_finite(scale_f)):
		_socket_ring.visible = false
		return
	_socket_ring.visible = show
	if show:
		var n: Vector3 = normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
		_socket_ring.position = world_pos + n * 0.02
		_orient_node_to_normal(_socket_ring, n)
		_socket_ring.scale = Vector3.ONE * clampf(scale_f, 0.25, 4.0)


func _play_snap_juice(snapped_center: bool) -> void:
	TouchInput.vibrate(14)
	if AudioSynth.has_method("play_snap"):
		AudioSynth.call("play_snap", snapped_center)
	else:
		AudioSynth.play_click()


func _play_delete_juice() -> void:
	TouchInput.vibrate(18)
	if AudioSynth.has_method("play_delete_whoosh"):
		AudioSynth.call("play_delete_whoosh")
	else:
		AudioSynth.play_undo()


func _trigger_attach_juice() -> void:
	_attach_bounce_timer = 0.42
	if _actor != null and is_instance_valid(_actor):
		var anim: ProceduralAnimator = _actor.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if anim != null:
			anim.trigger_emote("charm", 0.55)


func _flash_symmetry_plane(duration: float = 0.55) -> void:
	_sym_plane_timer = maxf(_sym_plane_timer, duration)
	if _symmetry_plane != null and is_instance_valid(_symmetry_plane):
		_symmetry_plane.visible = true
	if _symmetry_plane_mat != null:
		_symmetry_plane_mat.albedo_color = Color(0.22, 0.94, 1.0, 0.20)


func _rebuild_handles() -> void:
	_spine_handle_nodes.clear()
	_part_halo = null
	_front_arrow = null
	_back_arrow = null
	if _handles_root == null or not is_instance_valid(_handles_root):
		return
	for c: Node in _handles_root.get_children():
		c.queue_free()
	if _test_drive or _active_tab != "build":
		return

	var spine_nodes: Array = _dna.get("spine_nodes", [])
	var show_sp: bool = _should_show_spine_handles()
	for i: int in range(spine_nodes.size()):
		var sn: Dictionary = spine_nodes[i]
		var pos: Vector3 = CreatureDNA._to_vec3(sn.get("pos", [0.0, 0.8, 0.0]))
		var mi: MeshInstance3D = MeshInstance3D.new()
		var sm: SphereMesh = SphereMesh.new()
		var is_sel: bool = (i == _selected_spine_idx)
		sm.radius = 0.135 if is_sel else 0.095
		sm.height = sm.radius * 2.0
		mi.mesh = sm
		mi.position = pos
		mi.visible = show_sp
		var col: Color = Color(1.0, 0.82, 0.25) if is_sel else Color(0.32, 0.95, 0.92)
		var hmat: StandardMaterial3D = PartMeshFactory.make_solid_material(col, 0.2, 0.1, col)
		hmat.albedo_color.a = 0.90
		hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = hmat
		_handles_root.add_child(mi)
		_spine_handle_nodes.append(mi)

	# Glowing amber spine extension arrow handles (front snout & back tail)
	if _mode != "building" and spine_nodes.size() >= MIN_SPINE_NODES:
		_front_arrow = _make_pull_drop()
		_handles_root.add_child(_front_arrow)
		_back_arrow = _make_pull_drop()
		_handles_root.add_child(_back_arrow)
		_update_extension_arrows()

	# Selected part highlight halo
	var parts: Array = _dna.get("parts", [])
	if _selected_part_idx >= 0 and _selected_part_idx < parts.size():
		var pd: Dictionary = parts[_selected_part_idx]
		var pp: Vector3 = CreatureDNA._to_vec3(pd.get("pos", [0.0, 0.8, 0.0]))
		_part_halo = MeshInstance3D.new()
		var hm: TorusMesh = TorusMesh.new()
		hm.inner_radius = 0.165
		hm.outer_radius = 0.21
		_part_halo.mesh = hm
		_part_halo.position = pp
		_part_halo.material_override = PartMeshFactory.make_solid_material(Color(1.0, 0.84, 0.26), 0.15, 0.1, Color(1.0, 0.76, 0.18))
		_handles_root.add_child(_part_halo)


## A drop of light to pull the body longer, its tip pointing the way.
func _make_pull_drop() -> MeshInstance3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.80, 0.38)
	mat.roughness = 0.12
	mat.rim_enabled = true
	mat.rim = 0.9
	mat.rim_tint = 0.2
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.58, 0.16)
	mat.emission_energy_multiplier = 0.35
	var drop: MeshInstance3D = CityKit.make_droplet(PULL_DROP_SIZE, mat)
	drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return drop


## Size of a pull drop: about the same on screen, near or far.
func _pull_drop_scale(at: Node3D) -> float:
	if _cam == null or not is_instance_valid(_cam) or not at.is_inside_tree() or not _cam.is_inside_tree():
		return PULL_DROP_SIZE
	return PULL_DROP_SIZE * clampf(_cam.global_position.distance_to(at.global_position) / 5.0, 0.35, 2.4)


## Beside the creature the card ends where its content ends, so more of the scene stays visible.
## Runs after the box has placed its children, so it never pushes the layout apart.
func _fit_inspector() -> void:
	if _right_panel == null or _inspector_box == null or _layout_box == null or _layout_box.vertical:
		return
	var frame: float = _right_panel.get_theme_stylebox("panel").get_minimum_size().y
	_right_panel.size.y = minf(_layout_box.size.y, _inspector_box.get_combined_minimum_size().y + frame)


func _update_extension_arrows() -> void:
	var spine_nodes: Array = _dna.get("spine_nodes", [])
	if spine_nodes.size() < 2:
		return
	var p0: Vector3 = CreatureDNA._to_vec3(spine_nodes[0].get("pos", [0.0, 0.8, 0.6]))
	var p1: Vector3 = CreatureDNA._to_vec3(spine_nodes[1].get("pos", [0.0, 0.8, 0.0]))
	var r0: float = float(spine_nodes[0].get("radius", 0.35))
	if not is_finite(r0) or r0 < 0.0:
		r0 = 0.35
	var fdir: Vector3 = p0 - p1 if (_is_finite_vec3(p0) and _is_finite_vec3(p1)) else Vector3.BACK
	if not _is_finite_vec3(fdir) or fdir.length_squared() < 0.0001:
		fdir = Vector3.BACK
	_front_arrow_dir = fdir.normalized()
	_front_arrow_pos = (p0 if _is_finite_vec3(p0) else Vector3(0.0, 0.8, 0.6)) + _front_arrow_dir * (r0 + 0.60)

	var pn: Vector3 = CreatureDNA._to_vec3(spine_nodes[spine_nodes.size() - 1].get("pos", [0.0, 0.8, -0.6]))
	var pm: Vector3 = CreatureDNA._to_vec3(spine_nodes[spine_nodes.size() - 2].get("pos", [0.0, 0.8, 0.0]))
	var rn: float = float(spine_nodes[spine_nodes.size() - 1].get("radius", 0.30))
	if not is_finite(rn) or rn < 0.0:
		rn = 0.30
	var bdir: Vector3 = pn - pm if (_is_finite_vec3(pn) and _is_finite_vec3(pm)) else Vector3.FORWARD
	if not _is_finite_vec3(bdir) or bdir.length_squared() < 0.0001:
		bdir = Vector3.FORWARD
	_back_arrow_dir = bdir.normalized()
	_back_arrow_pos = (pn if _is_finite_vec3(pn) else Vector3(0.0, 0.8, -0.6)) + _back_arrow_dir * (rn + 0.60)

	var show_arrows: bool = _should_show_spine_handles() and _mode != "building" and spine_nodes.size() < MAX_SPINE_NODES
	if _front_arrow != null and is_instance_valid(_front_arrow):
		_front_arrow.position = _front_arrow_pos
		_orient_node_to_normal(_front_arrow, _front_arrow_dir)
		_front_arrow.scale = PULL_DROP_SHAPE * _pull_drop_scale(_front_arrow)
		_front_arrow.visible = show_arrows
	if _back_arrow != null and is_instance_valid(_back_arrow):
		_back_arrow.position = _back_arrow_pos
		_orient_node_to_normal(_back_arrow, _back_arrow_dir)
		_back_arrow.scale = PULL_DROP_SHAPE * _pull_drop_scale(_back_arrow)
		_back_arrow.visible = show_arrows


func _process(delta: float) -> void:
	_anim_time += delta
	_glide_camera(delta)

	# Fade symmetry plane flash smoothly
	if _sym_plane_timer > 0.0:
		_sym_plane_timer = maxf(0.0, _sym_plane_timer - delta)
		if _symmetry_plane_mat != null:
			var a: float = clampf(_sym_plane_timer / 0.55, 0.0, 1.0) * 0.22
			_symmetry_plane_mat.albedo_color = Color(0.22, 0.94, 1.0, a)
		if _sym_plane_timer <= 0.0 and _symmetry_plane != null and is_instance_valid(_symmetry_plane):
			_symmetry_plane.visible = false

	# Pulse cyan Socket Snap Ring when active
	if _socket_ring != null and is_instance_valid(_socket_ring) and _socket_ring.visible:
		var ps: float = 1.0 + sin(_anim_time * 8.0) * 0.12
		_socket_ring.scale = Vector3.ONE * ps

	# Gentle pulse on amber extension arrows
	if _front_arrow != null and is_instance_valid(_front_arrow) and _front_arrow.visible:
		var ap: float = 1.0 + sin(_anim_time * 4.5) * 0.09
		_front_arrow.scale = PULL_DROP_SHAPE * ap * _pull_drop_scale(_front_arrow)
	if _back_arrow != null and is_instance_valid(_back_arrow) and _back_arrow.visible:
		var bp: float = 1.0 + sin(_anim_time * 4.5 + 1.2) * 0.09
		_back_arrow.scale = PULL_DROP_SHAPE * bp * _pull_drop_scale(_back_arrow)
	if _turntable_halo != null and is_instance_valid(_turntable_halo):
		var th_s: float = 1.0 + sin(_anim_time * 2.2) * 0.018
		_turntable_halo.scale = Vector3(th_s, 1.0, th_s)
	if _turntable_ticks != null and is_instance_valid(_turntable_ticks):
		_turntable_ticks.rotation.y += delta * 0.12
	if _studio_orbit_ring != null and is_instance_valid(_studio_orbit_ring):
		_studio_orbit_ring.rotation.y += delta * 0.22
	if _ship_hover_halo != null and is_instance_valid(_ship_hover_halo):
		var sh_s: float = 0.96 + sin(_anim_time * 3.0) * 0.06
		_ship_hover_halo.scale = Vector3(sh_s, 1.0, sh_s)

	if _test_drive and _actor != null and is_instance_valid(_actor):
		var anim: ProceduralAnimator = _actor.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if _test_y > 0.0 or _test_jump_vel > 0.0:
			var grav: float = -4.5 if _test_gliding else -15.0
			_test_jump_vel += grav * delta
			_test_y += _test_jump_vel * delta
			if _test_y <= 0.0:
				_test_y = 0.0
				_test_jump_vel = 0.0
				_test_gliding = false

		if _has_test_target and _is_finite_vec3(_test_target) and _is_finite_vec3(_test_pos):
			var diff: Vector3 = _test_target - Vector3(_test_pos.x, 0.0, _test_pos.z)
			diff.y = 0.0
			if diff.length() > 0.08:
				var dir: Vector3 = diff.normalized()
				var spd: float = 2.8 if not _test_gliding else 3.4
				_test_pos += dir * delta * spd
				_actor.rotation.y = lerpf(_actor.rotation.y, atan2(dir.x, dir.z), delta * 8.0)
				if anim != null:
					anim.move_speed = spd
			else:
				_has_test_target = false
				if _target_ring != null and is_instance_valid(_target_ring):
					_target_ring.visible = false
				if anim != null:
					anim.move_speed = 0.0
		else:
			if anim != null:
				anim.move_speed = 0.0

		if not _is_finite_vec3(_test_pos):
			_test_pos = Vector3.ZERO
		if not is_finite(_test_y):
			_test_y = 0.0
		_actor.position = Vector3(_test_pos.x, _test_y, _test_pos.z)
		if anim != null:
			anim.is_swimming = (_mode == "cell")
			anim.is_jumping = (_test_y > 0.05 and not _test_gliding)
			anim.is_gliding = _test_gliding
			anim.vertical_vel = _test_jump_vel

		if _target_ring != null and is_instance_valid(_target_ring) and _target_ring.visible:
			_target_ring.rotation.y += delta * 2.5
	elif _actor != null and is_instance_valid(_actor) and not _test_drive:
		_actor.rotation.y = 0.0
		var build_anim: ProceduralAnimator = _actor.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if build_anim != null:
			build_anim.move_speed = 0.0
			build_anim.is_swimming = (_mode == "cell")
			build_anim.is_jumping = false
			build_anim.is_gliding = false
			build_anim.set_process(_dragging_spine_idx < 0)
		if _attach_bounce_timer > 0.0:
			_attach_bounce_timer = maxf(0.0, _attach_bounce_timer - delta)
			var bp_t: float = 1.0 - (_attach_bounce_timer / 0.42)
			var wave: float = sin(bp_t * PI * 3.0) * (1.0 - bp_t) * 0.14
			_actor.scale = Vector3(1.0 + wave, 1.0 - wave * 0.72, 1.0 + wave)
		else:
			_actor.scale = Vector3.ONE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event
		if ke.pressed and not ke.echo and (ke.ctrl_pressed or ke.meta_pressed):
			if ke.keycode == KEY_Z:
				if ke.shift_pressed:
					_do_redo()
				else:
					_do_undo()
				var vp_k: Viewport = get_viewport()
				if vp_k != null:
					vp_k.set_input_as_handled()
				return
			elif ke.keycode == KEY_Y:
				_do_redo()
				var vp_y: Viewport = get_viewport()
				if vp_y != null:
					vp_y.set_input_as_handled()
				return

	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event
		if not _is_finite_vec2(te.position):
			return
		if te.pressed:
			_touches[te.index] = te.position
			if _touches.size() == 1:
				_begin_pointer_down(te.position)
			elif _touches.size() == 2:
				_cancel_3d_drag()
				var keys: Array = _touches.keys()
				_prev_pinch = (_touches[keys[0]] as Vector2).distance_to(_touches[keys[1]] as Vector2)
		else:
			_touches.erase(te.index)
			if _touches.is_empty():
				_end_pointer_up(te.position)
				_prev_pinch = 0.0

	elif event is InputEventScreenDrag:
		var de: InputEventScreenDrag = event
		if not _is_finite_vec2(de.position):
			return
		_touches[de.index] = de.position
		if _touches.size() >= 2:
			var keys: Array = _touches.keys()
			var dist: float = (_touches[keys[0]] as Vector2).distance_to(_touches[keys[1]] as Vector2)
			if is_finite(dist) and is_finite(_prev_pinch) and _prev_pinch > 1.0:
				_orbit_dist = clampf(_orbit_dist - (dist - _prev_pinch) * 0.012, 2.2, 8.5)
				_update_camera()
			_prev_pinch = dist if is_finite(dist) else 0.0
		else:
			_handle_pointer_drag(de.position)

	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if _selected_spine_idx >= 0 and not _test_drive and _active_tab == "build":
				_scale_selected_spine_radius(0.05)
			else:
				_orbit_dist = clampf(_orbit_dist - 0.35, 2.2, 8.5)
				_update_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if _selected_spine_idx >= 0 and not _test_drive and _active_tab == "build":
				_scale_selected_spine_radius(-0.05)
			else:
				_orbit_dist = clampf(_orbit_dist + 0.35, 2.2, 8.5)
				_update_camera()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not _is_finite_vec2(mb.position):
					return
				_mouse_down = true
				_begin_pointer_down(mb.position)
			else:
				_mouse_down = false
				if _is_finite_vec2(mb.position):
					_end_pointer_up(mb.position)
				else:
					_cancel_3d_drag()

	elif event is InputEventMouseMotion and _mouse_down:
		var mm: InputEventMouseMotion = event
		if _is_finite_vec2(mm.position):
			_handle_pointer_drag(mm.position)


## Right stick of a controller.
func _on_pad_orbit(delta_v: Vector2) -> void:
	_orbit_yaw -= delta_v.x * 0.0065
	_orbit_pitch = clampf(_orbit_pitch + delta_v.y * 0.0045, -0.15, 1.32)
	_refit()


func _scale_selected_spine_radius(delta_r: float) -> void:
	if not is_finite(delta_r):
		return
	var spine: Array = _dna.get("spine_nodes", [])
	if _selected_spine_idx < 0 or _selected_spine_idx >= spine.size():
		return
	var sn: Dictionary = spine[_selected_spine_idx]
	var cur_r: float = float(sn.get("radius", 0.4))
	if not is_finite(cur_r):
		cur_r = 0.4
	var new_r: float = clampf(cur_r + delta_r, MIN_SPINE_RADIUS, MAX_SPINE_RADIUS)
	if is_equal_approx(cur_r, new_r):
		return
	_push_undo()
	sn["radius"] = new_r
	SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
	_sync_actor_in_place()
	if _spine_radius_slider != null and is_instance_valid(_spine_radius_slider):
		_spine_radius_slider.set_value_no_signal(new_r)
	if _spine_radius_val_lbl != null and is_instance_valid(_spine_radius_val_lbl):
		_spine_radius_val_lbl.text = "%.2f" % new_r


func _begin_pointer_down(screen_pos: Vector2) -> void:
	_drag_moved = 0.0
	_last_drag_pos = screen_pos
	_drag_undo_pushed = false
	_drag_off_body = false
	_drag_snapped_center = false
	_dragging_bg = false
	_dragging_part_idx = -1
	_dragging_spine_idx = -1
	_dragging_arrow_end = ""
	_arrow_drag_triggered = false

	if _test_drive or _active_tab != "build" or _cam == null or not is_instance_valid(_cam) or not _is_finite_vec2(screen_pos):
		_dragging_bg = true
		return

	var origin: Vector3 = _cam.project_ray_origin(screen_pos)
	var dir: Vector3 = _cam.project_ray_normal(screen_pos)
	if not _is_finite_vec3(origin) or not _is_finite_vec3(dir):
		_dragging_bg = true
		return

	# 1. Spine extension arrow handles (snout & tail)
	var arrow_end: String = _pick_extension_arrow(origin, dir, 0.25)
	if not arrow_end.is_empty():
		_dragging_arrow_end = arrow_end
		_arrow_drag_start_pt = _project_ray_to_sagittal(origin, dir, _get_body_center())
		return

	# 2. Spine vertebra handles
	var picked_sp: int = _pick_spine_handle(origin, dir, 0.24)
	if picked_sp >= 0:
		_dragging_spine_idx = picked_sp
		_selected_spine_idx = picked_sp
		_selected_part_idx = -1
		_open_inspector_for_selection()
		_rebuild_handles()
		_refresh_stats_and_inspector()
		return

	# 3. Attached part hit for direct 3D surface drag
	var picked_part: int = _pick_part(origin, dir, 0.32)
	if picked_part >= 0:
		_dragging_part_idx = picked_part
		_selected_part_idx = picked_part
		_selected_spine_idx = -1
		var parts: Array = _dna.get("parts", [])
		if picked_part < parts.size():
			_drag_orig_mirrored = bool((parts[picked_part] as Dictionary).get("mirrored", false))
		_open_inspector_for_selection()
		_rebuild_handles()
		_refresh_stats_and_inspector()
		return

	_dragging_bg = true


func _handle_pointer_drag(screen_pos: Vector2) -> void:
	if not _is_finite_vec2(screen_pos):
		return
	var delta_v: Vector2 = screen_pos - _last_drag_pos
	_drag_moved += delta_v.length()
	_last_drag_pos = screen_pos

	if not _dragging_catalog_part_id.is_empty():
		_update_catalog_drag_preview(screen_pos)
		return

	if not _dragging_arrow_end.is_empty() and _drag_moved > 8.0 and not _arrow_drag_triggered:
		_handle_extension_arrow_drag(screen_pos)
		return

	if _dragging_part_idx >= 0 and _drag_moved > 6.0:
		var parts_d: Array = _dna.get("parts", [])
		if _cam == null or not is_instance_valid(_cam) or _dragging_part_idx >= parts_d.size():
			_cancel_3d_drag()
			return
		if not _drag_undo_pushed:
			_push_undo()
			_drag_undo_pushed = true
		_drag_part_on_surface(_dragging_part_idx, screen_pos)
		return

	if _dragging_spine_idx >= 0 and _drag_moved > 6.0:
		var spine_d: Array = _dna.get("spine_nodes", [])
		if _cam == null or not is_instance_valid(_cam) or _dragging_spine_idx >= spine_d.size():
			_cancel_3d_drag()
			return
		if not _drag_undo_pushed:
			_push_undo()
			_drag_undo_pushed = true
		_drag_spine_handle(_dragging_spine_idx, screen_pos)
		return

	if _dragging_bg:
		_orbit_yaw -= delta_v.x * 0.008
		_orbit_pitch = clampf(_orbit_pitch + delta_v.y * 0.006, -0.15, 1.32)
		_update_camera()


func _end_pointer_up(screen_pos: Vector2) -> void:
	if not _dragging_catalog_part_id.is_empty():
		_finish_catalog_drag_drop(screen_pos)
		_dragging_bg = false
		_drag_undo_pushed = false
		_drag_snapped_center = false
		return

	if not _dragging_arrow_end.is_empty():
		var end_id: String = _dragging_arrow_end
		var triggered: bool = _arrow_drag_triggered
		_dragging_arrow_end = ""
		_arrow_drag_triggered = false
		_dragging_bg = false
		if not triggered and _drag_moved < 18.0:
			_extend_spine_at_end(end_id)
		return

	if _dragging_part_idx >= 0:
		var pd_idx: int = _dragging_part_idx
		var was_off: bool = _drag_off_body
		var was_moved: bool = _drag_moved >= 6.0
		_dragging_part_idx = -1
		_drag_off_body = false
		_set_delete_pill_visible(false)
		_update_socket_ring(Vector3.ZERO, Vector3.UP, false)
		if was_off and was_moved:
			_delete_part_with_refund(pd_idx, screen_pos)
			_drag_undo_pushed = false
		elif was_moved:
			var was_center_snap: bool = _drag_snapped_center
			_drag_snapped_center = false
			_drag_undo_pushed = false
			_play_snap_juice(was_center_snap)
			_rebuild_actor()
			_trigger_attach_juice()
		else:
			_drag_undo_pushed = false
			_drag_snapped_center = false
		_dragging_bg = false
		return

	if _dragging_spine_idx >= 0:
		var sp_moved: bool = _drag_moved >= 6.0
		_dragging_spine_idx = -1
		_drag_undo_pushed = false
		_dragging_bg = false
		if sp_moved:
			SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
			AudioSynth.play_click()
			_rebuild_actor()
		return

	if _dragging_bg and _drag_moved < 16.0:
		_handle_3d_tap(screen_pos)
	elif _dragging_bg:
		# Turned: a long body needs another distance from here.
		_refit()

	_dragging_bg = false
	_drag_undo_pushed = false


func _cancel_3d_drag() -> void:
	var need_restore_tint: bool = _drag_off_body and _dragging_part_idx >= 0
	_dragging_bg = false
	_dragging_part_idx = -1
	_dragging_spine_idx = -1
	_dragging_arrow_end = ""
	_arrow_drag_triggered = false
	_drag_off_body = false
	_drag_undo_pushed = false
	_drag_snapped_center = false
	_set_delete_pill_visible(false)
	_update_socket_ring(Vector3.ZERO, Vector3.UP, false)
	_cancel_catalog_drag()
	if need_restore_tint and is_inside_tree() and _actor != null and is_instance_valid(_actor):
		_sync_actor_in_place()


func _cancel_catalog_drag() -> void:
	_pending_catalog_part_id = ""
	_dragging_catalog_part_id = ""
	_drag_off_body = false
	_set_delete_pill_visible(false)
	_update_socket_ring(Vector3.ZERO, Vector3.UP, false)
	if _drag_preview_node != null:
		if is_instance_valid(_drag_preview_node):
			_drag_preview_node.queue_free()
		_drag_preview_node = null
	if _dragging_part_idx < 0:
		_orig_part_mats.clear()
	if _hint_label != null and is_instance_valid(_hint_label):
		_hint_label.visible = (_selected_part_idx >= 0 or _selected_spine_idx >= 0)


func _set_delete_pill_visible(show: bool) -> void:
	if _delete_pill != null and is_instance_valid(_delete_pill):
		_delete_pill.visible = show


func _get_body_center() -> Vector3:
	var spine_nodes: Array = _dna.get("spine_nodes", [])
	if spine_nodes.is_empty():
		return Vector3(0.0, 0.0 if _mode == "cell" else 0.75, 0.0)
	var acc: Vector3 = Vector3.ZERO
	for sn: Dictionary in spine_nodes:
		acc += CreatureDNA._to_vec3(sn.get("pos", [0.0, 0.0, 0.0]))
	return acc / float(spine_nodes.size())


func _project_ray_to_sagittal(origin: Vector3, dir: Vector3, fallback_pt: Vector3) -> Vector3:
	if not _is_finite_vec3(origin) or not _is_finite_vec3(dir):
		return fallback_pt
	if absf(dir.x) > 0.15:
		var t: float = -origin.x / dir.x
		if is_finite(t) and t > 0.1 and t < 20.0:
			var pt_x: Vector3 = origin + dir * t
			if _is_finite_vec3(pt_x):
				return pt_x
	if absf(dir.z) > 0.15:
		var tz: float = (fallback_pt.z - origin.z) / dir.z
		if is_finite(tz) and tz > 0.1 and tz < 20.0:
			var pt_z: Vector3 = origin + dir * tz
			if _is_finite_vec3(pt_z):
				return pt_z
	var to_fb: Vector3 = fallback_pt - origin
	var pt_fb: Vector3 = origin + dir * maxf(0.5, to_fb.dot(dir))
	return pt_fb if _is_finite_vec3(pt_fb) else fallback_pt


func _compute_ray_surface_probe(origin: Vector3, dir: Vector3) -> Dictionary:
	var spine_nodes: Array = _dna.get("spine_nodes", [])
	var hit_info: Dictionary = SpineMeshBuilder.get_closest_surface_point(spine_nodes, origin, dir)
	if bool(hit_info.get("hit", false)):
		var hpos: Vector3 = hit_info["pos"]
		var proj: Dictionary = SpineMeshBuilder.project_point_to_surface(spine_nodes, hpos, _mode)
		return {
			"hit": true,
			"off_body": false,
			"surface_dist": 0.0,
			"world_pos": proj.get("pos", hpos),
			"normal": proj.get("normal", hit_info.get("normal", Vector3.UP)),
			"spine_t": float(proj.get("spine_t", 0.5)),
			"local_dir": proj.get("local_dir", Vector3.RIGHT),
			"embed": float(proj.get("embed", 0.045)),
		}

	# Ray missed: compute closest point on ray to body plane facing camera
	var center: Vector3 = _get_body_center()
	var cam_fwd: Vector3 = -_cam.global_transform.basis.z if (_cam != null and is_instance_valid(_cam)) else Vector3.FORWARD
	var denom: float = dir.dot(cam_fwd)
	var ray_pt: Vector3 = center
	if absf(denom) > 0.01:
		var t_plane: float = (center - origin).dot(cam_fwd) / denom
		if t_plane > 0.2:
			ray_pt = origin + dir * t_plane
	else:
		ray_pt = origin + dir * maxf(0.5, (center - origin).dot(dir))

	var proj_miss: Dictionary = SpineMeshBuilder.project_point_to_surface(spine_nodes, ray_pt, _mode)
	var surf_dist: float = float(proj_miss.get("surface_dist", ray_pt.distance_to(proj_miss.get("pos", center))))
	var min_node_gap: float = surf_dist
	for sn: Dictionary in spine_nodes:
		var sp: Vector3 = CreatureDNA._to_vec3(sn.get("pos", [0.0, 0.0, 0.0]))
		var sr: float = float(sn.get("radius", 0.35))
		min_node_gap = minf(min_node_gap, _point_to_ray_dist(sp, origin, dir) - sr)
	var effective_dist: float = maxf(0.0, minf(surf_dist, min_node_gap))
	return {
		"hit": false,
		"off_body": effective_dist > OFF_BODY_DELETE_DIST,
		"surface_dist": effective_dist,
		"world_pos": ray_pt,
		"snap_pos": proj_miss.get("pos", center),
		"normal": proj_miss.get("normal", Vector3.UP),
		"spine_t": float(proj_miss.get("spine_t", 0.5)),
		"local_dir": proj_miss.get("local_dir", Vector3.RIGHT),
		"embed": float(proj_miss.get("embed", 0.045)),
	}


func _apply_socket_to_part_dict(pd: Dictionary, sock: Dictionary, want_mirror: bool, allow_center_snap: bool = true) -> void:
	var pos: Vector3 = sock.get("pos", sock.get("world_pos", Vector3.ZERO))
	var local_dir: Vector3 = sock.get("local_dir", Vector3.RIGHT)
	var spine_t: float = float(sock.get("spine_t", 0.5))
	var embed: float = float(sock.get("embed", 0.045))
	if not _is_finite_vec3(pos):
		pos = Vector3(0.0, 0.0 if _mode == "cell" else 0.8, 0.0)
	if not _is_finite_vec3(local_dir):
		local_dir = Vector3.RIGHT
	if not is_finite(spine_t):
		spine_t = 0.5
	if not is_finite(embed):
		embed = 0.045
	var is_mir: bool = want_mirror

	if allow_center_snap and absf(pos.x) < CENTERLINE_SNAP_X:
		pos.x = 0.0
		local_dir.x = 0.0
		if local_dir.length_squared() < 0.0001:
			local_dir = Vector3.FORWARD if _mode == "cell" else Vector3.UP
		else:
			local_dir = local_dir.normalized()
		is_mir = false
		if not _drag_snapped_center:
			_drag_snapped_center = true
			_flash_symmetry_plane(0.45)
			_play_snap_juice(true)
	else:
		_drag_snapped_center = false
		if is_mir:
			pos.x = absf(pos.x)
			local_dir.x = absf(local_dir.x)

	pd["pos"] = [pos.x, pos.y, pos.z]
	pd["spine_t"] = clampf(spine_t, 0.0, 1.0)
	pd["local_dir"] = [local_dir.x, local_dir.y, local_dir.z]
	pd["embed"] = clampf(embed, 0.0, 0.5)
	pd.erase("offset")
	pd["mirrored"] = is_mir


func _drag_part_on_surface(part_idx: int, screen_pos: Vector2) -> void:
	if _cam == null or not is_instance_valid(_cam) or not _is_finite_vec2(screen_pos):
		return
	var parts: Array = _dna.get("parts", [])
	if part_idx < 0 or part_idx >= parts.size():
		return
	var origin: Vector3 = _cam.project_ray_origin(screen_pos)
	var dir: Vector3 = _cam.project_ray_normal(screen_pos)
	if not _is_finite_vec3(origin) or not _is_finite_vec3(dir):
		return
	var probe: Dictionary = _compute_ray_surface_probe(origin, dir)
	var pd: Dictionary = parts[part_idx]

	if bool(probe.get("off_body", false)):
		_drag_off_body = true
		var wpos: Vector3 = probe["world_pos"]
		if _is_finite_vec3(wpos):
			pd["pos"] = [wpos.x, wpos.y, wpos.z]
		_update_socket_ring(Vector3.ZERO, Vector3.UP, false)
		_set_delete_pill_visible(true)
		_sync_actor_in_place()
		return

	_drag_off_body = false
	_set_delete_pill_visible(false)
	var snap_p: Vector3 = probe["world_pos"] if bool(probe.get("hit", false)) else probe.get("snap_pos", probe["world_pos"])
	var sock: Dictionary = {
		"pos": snap_p,
		"normal": probe.get("normal", Vector3.UP),
		"spine_t": float(probe.get("spine_t", 0.5)),
		"local_dir": probe.get("local_dir", Vector3.RIGHT),
		"embed": float(probe.get("embed", 0.045)),
	}
	_apply_socket_to_part_dict(pd, sock, _drag_orig_mirrored, true)
	var ring_pos: Vector3 = CreatureDNA._to_vec3(pd["pos"])
	_update_socket_ring(ring_pos, probe.get("normal", Vector3.UP), true)
	_sync_actor_in_place()


func _drag_spine_handle(spine_idx: int, screen_pos: Vector2) -> void:
	if _cam == null or not is_instance_valid(_cam) or not _is_finite_vec2(screen_pos):
		return
	var spine_nodes: Array = _dna.get("spine_nodes", [])
	if spine_idx < 0 or spine_idx >= spine_nodes.size():
		return
	var origin: Vector3 = _cam.project_ray_origin(screen_pos)
	var dir: Vector3 = _cam.project_ray_normal(screen_pos)
	if not _is_finite_vec3(origin) or not _is_finite_vec3(dir):
		return
	var sn: Dictionary = spine_nodes[spine_idx]
	var cur_p: Vector3 = CreatureDNA._to_vec3(sn.get("pos", [0.0, 0.8, 0.0]))
	if not _is_finite_vec3(cur_p):
		cur_p = Vector3(0.0, 0.0 if _mode == "cell" else 0.8, 0.0)
	var new_p: Vector3 = cur_p

	if _mode == "cell" and absf(dir.y) > 0.12:
		var ty: float = -origin.y / dir.y
		if is_finite(ty) and ty > 0.1 and ty < 20.0:
			var hit_py: Vector3 = origin + dir * ty
			if _is_finite_vec3(hit_py):
				new_p = Vector3(0.0, 0.0, clampf(hit_py.z, -1.75, 1.75))
	else:
		var hit_p: Vector3 = _project_ray_to_sagittal(origin, dir, cur_p)
		if _is_finite_vec3(hit_p):
			new_p = Vector3(0.0, clampf(hit_p.y, 0.22, 1.95), clampf(hit_p.z, -1.75, 1.75))

	if not _is_finite_vec3(new_p):
		return
	sn["pos"] = [new_p.x, new_p.y, new_p.z]
	SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
	_sync_actor_in_place()


func _handle_extension_arrow_drag(screen_pos: Vector2) -> void:
	if _cam == null or not is_instance_valid(_cam) or not _is_finite_vec2(screen_pos):
		return
	var origin: Vector3 = _cam.project_ray_origin(screen_pos)
	var dir: Vector3 = _cam.project_ray_normal(screen_pos)
	if not _is_finite_vec3(origin) or not _is_finite_vec3(dir):
		return
	var cur_pt: Vector3 = _project_ray_to_sagittal(origin, dir, _get_body_center())
	var axis: Vector3 = _front_arrow_dir if _dragging_arrow_end == "front" else _back_arrow_dir
	var drag_along: float = (cur_pt - _arrow_drag_start_pt).dot(axis)
	if not is_finite(drag_along):
		return
	if drag_along > 0.34:
		_arrow_drag_triggered = true
		_extend_spine_at_end(_dragging_arrow_end)
	elif drag_along < -0.32:
		_arrow_drag_triggered = true
		_remove_spine_at_end(_dragging_arrow_end)


func _start_catalog_drag(part_id: String) -> void:
	if _turntable == null or not is_instance_valid(_turntable):
		return
	_pending_catalog_part_id = ""
	_dragging_catalog_part_id = part_id
	_drag_off_body = false
	_drag_snapped_center = false
	if _drag_preview_node != null:
		if is_instance_valid(_drag_preview_node):
			_drag_preview_node.queue_free()
		_drag_preview_node = null
	var colors: Dictionary = _dna.get("colors", {})
	var skin: Material = PartMeshFactory.make_membrane_material(colors) if _mode == "cell" else PartMeshFactory.make_skin_material(colors)
	_drag_preview_node = PartMeshFactory.create_part_node(part_id, skin, colors)
	_drag_preview_node.visible = false
	_turntable.add_child(_drag_preview_node)
	if _hint_label != null and is_instance_valid(_hint_label):
		_hint_label.text = "Auf Körper ziehen"
		_hint_label.visible = true


func _update_catalog_drag_preview(screen_pos: Vector2) -> void:
	if _cam == null or not is_instance_valid(_cam) or _drag_preview_node == null or not is_instance_valid(_drag_preview_node) or not _is_finite_vec2(screen_pos):
		return
	var origin: Vector3 = _cam.project_ray_origin(screen_pos)
	var dir: Vector3 = _cam.project_ray_normal(screen_pos)
	if not _is_finite_vec3(origin) or not _is_finite_vec3(dir):
		return
	var probe: Dictionary = _compute_ray_surface_probe(origin, dir)
	if bool(probe.get("off_body", false)):
		_drag_off_body = true
		_drag_preview_node.visible = true
		var off_p: Vector3 = probe["world_pos"]
		if _is_finite_vec3(off_p):
			_drag_preview_node.position = off_p
		_set_subtree_trash_tint(_drag_preview_node, true)
		_update_socket_ring(Vector3.ZERO, Vector3.UP, false)
		_set_delete_pill_visible(true)
		return

	_drag_off_body = false
	_set_delete_pill_visible(false)
	_set_subtree_trash_tint(_drag_preview_node, false)
	var snap_p: Vector3 = probe["world_pos"] if bool(probe.get("hit", false)) else probe.get("snap_pos", probe["world_pos"])
	if not _is_finite_vec3(snap_p):
		return
	if absf(snap_p.x) < CENTERLINE_SNAP_X:
		snap_p.x = 0.0
		if not _drag_snapped_center:
			_drag_snapped_center = true
			_flash_symmetry_plane(0.42)
			_play_snap_juice(true)
	else:
		_drag_snapped_center = false
	_drag_preview_node.visible = true
	_drag_preview_node.position = snap_p
	_update_socket_ring(snap_p, probe.get("normal", Vector3.UP), true)


func _finish_catalog_drag_drop(screen_pos: Vector2) -> void:
	var pid: String = _dragging_catalog_part_id
	_dragging_catalog_part_id = ""
	_drag_off_body = false
	_set_delete_pill_visible(false)
	_update_socket_ring(Vector3.ZERO, Vector3.UP, false)
	if _drag_preview_node != null:
		if is_instance_valid(_drag_preview_node):
			_drag_preview_node.queue_free()
		_drag_preview_node = null
	if _dragging_part_idx < 0:
		_orig_part_mats.clear()
	if _hint_label != null and is_instance_valid(_hint_label):
		_hint_label.visible = (_selected_part_idx >= 0 or _selected_spine_idx >= 0)

	if _cam != null and is_instance_valid(_cam) and _is_finite_vec2(screen_pos):
		var origin: Vector3 = _cam.project_ray_origin(screen_pos)
		var dir: Vector3 = _cam.project_ray_normal(screen_pos)
		if _is_finite_vec3(origin) and _is_finite_vec3(dir):
			var probe: Dictionary = _compute_ray_surface_probe(origin, dir)
			if bool(probe.get("off_body", false)):
				_play_delete_juice()
				return
			var snap_p: Vector3 = probe["world_pos"] if bool(probe.get("hit", false)) else probe.get("snap_pos", probe["world_pos"])
			_attach_part(pid, snap_p if _is_finite_vec3(snap_p) else null)
			return
	_attach_part(pid)


func _delete_part_with_refund(part_idx: int, screen_pos: Vector2) -> void:
	var parts: Array = _dna.get("parts", [])
	if part_idx < 0 or part_idx >= parts.size():
		return
	if not _drag_undo_pushed:
		_push_undo()
	var pd: Dictionary = parts[part_idx]
	var info: Dictionary = PartCatalog.get_part(str(pd.get("id", "")))
	var refund: int = maxi(0, int(info.get("dna_cost", 10)))
	parts.remove_at(part_idx)
	_selected_part_idx = -1
	_settle_purse()
	if _ui_canvas != null and is_instance_valid(_ui_canvas) and _is_finite_vec2(screen_pos):
		GloopHUD.spawn_floating_text(_ui_canvas, screen_pos, "+%d DNA" % refund, Color(1.0, 0.90, 0.35), 18)
	_play_delete_juice()
	_rebuild_actor()


func _pick_part(origin: Vector3, dir: Vector3, max_dist: float) -> int:
	var best_dist: float = max_dist
	var picked: int = -1
	var parts: Array = _dna.get("parts", [])
	for i: int in range(parts.size()):
		var p: Dictionary = parts[i]
		var pp: Vector3 = CreatureDNA._to_vec3(p.get("pos", [0.0, 0.0, 0.0]))
		var d_ray: float = _point_to_ray_dist(pp, origin, dir)
		if d_ray < best_dist:
			best_dist = d_ray
			picked = i
		elif bool(p.get("mirrored", false)):
			var mp: Vector3 = Vector3(-pp.x, pp.y, pp.z)
			var dm: float = _point_to_ray_dist(mp, origin, dir)
			if dm < best_dist:
				best_dist = dm
				picked = i
	return picked


func _pick_spine_handle(origin: Vector3, dir: Vector3, max_dist: float) -> int:
	var best_dist: float = max_dist
	var picked: int = -1
	var spine_nodes: Array = _dna.get("spine_nodes", [])
	for j: int in range(spine_nodes.size()):
		var sp: Vector3 = CreatureDNA._to_vec3(spine_nodes[j].get("pos", [0.0, 0.0, 0.0]))
		var ds: float = _point_to_ray_dist(sp, origin, dir)
		if ds < best_dist:
			best_dist = ds
			picked = j
	return picked


func _pick_extension_arrow(origin: Vector3, dir: Vector3, max_dist: float) -> String:
	if _mode == "building" or not _should_show_spine_handles():
		return ""
	var spine_nodes: Array = _dna.get("spine_nodes", [])
	if spine_nodes.size() < MIN_SPINE_NODES:
		return ""
	var best_d: float = max_dist
	var best_end: String = ""
	if spine_nodes.size() < MAX_SPINE_NODES:
		var df: float = _point_to_ray_dist(_front_arrow_pos, origin, dir)
		if df < best_d:
			best_d = df
			best_end = "front"
		var db: float = _point_to_ray_dist(_back_arrow_pos, origin, dir)
		if db < best_d:
			best_end = "back"
	return best_end


func _handle_3d_tap(screen_pos: Vector2) -> void:
	if _cam == null or not is_instance_valid(_cam) or not _is_finite_vec2(screen_pos):
		return
	var origin: Vector3 = _cam.project_ray_origin(screen_pos)
	var dir: Vector3 = _cam.project_ray_normal(screen_pos)
	if not _is_finite_vec3(origin) or not _is_finite_vec3(dir):
		return

	if _test_drive:
		if absf(dir.y) > 0.001:
			var t: float = -origin.y / dir.y
			if is_finite(t) and t > 0.0:
				var hit_p: Vector3 = origin + dir * t
				if _is_finite_vec3(hit_p) and hit_p.length() <= 1.95:
					_test_target = Vector3(hit_p.x, 0.0, hit_p.z)
					_has_test_target = true
					if _target_ring != null and is_instance_valid(_target_ring):
						_target_ring.position = Vector3(hit_p.x, 0.03, hit_p.z)
						_target_ring.visible = true
					AudioSynth.play_click()
		return

	var picked_part: int = _pick_part(origin, dir, 0.38)
	if picked_part >= 0:
		_selected_part_idx = picked_part
		_selected_spine_idx = -1
		AudioSynth.play_click()
		_open_inspector_for_selection()
		_rebuild_handles()
		_refresh_stats_and_inspector()
		return

	var picked_sp: int = _pick_spine_handle(origin, dir, 0.42)
	if picked_sp >= 0:
		_selected_spine_idx = picked_sp
		_selected_part_idx = -1
		AudioSynth.play_click()
		_open_inspector_for_selection()
		_rebuild_handles()
		_refresh_stats_and_inspector()


func _point_to_ray_dist(pt: Vector3, origin: Vector3, dir: Vector3) -> float:
	var v: Vector3 = pt - origin
	var proj: float = maxf(0.0, v.dot(dir))
	return pt.distance_to(origin + dir * proj)


func _part_icon_name(part_id: String, category: String) -> String:
	if part_id == "cell_filter_mouth" or part_id == "cell_siphon" or part_id == "mouth_beak" or part_id.contains("greenhouse") or part_id.contains("leaf"):
		return "leaf"
	if part_id == "ship_wings_ring":
		return "galaxy"
	if part_id == "veh_hull_ship":
		return "planet"
	if part_id == "veh_treads":
		return "gear"
	if part_id == "veh_hover":
		return "wing"
	if part_id == "veh_cannon_heavy":
		return "combat"
	if part_id == "bld_clock_tower":
		return "timeline"
	if part_id == "bld_balcony":
		return "charm"
	if part_id == "bld_spire":
		return "build"
	if part_id == "bld_arch":
		return "diplomacy"
	if part_id == "ship_hull_needle":
		return "combat"
	if part_id == "ship_thruster_ion":
		return "shock"
	if part_id == "ship_beam":
		return "dna"
	if part_id == "arm_percussion":
		return "drum"
	if part_id == "arm_hammer" or part_id == "detail_tailclub":
		return "combat"
	if part_id == "leg_hopper":
		return "wing"
	if part_id == "detail_frill":
		return "dance"
	if part_id == "detail_crest":
		return "charm"
	if part_id == "cell_proboscis" or part_id == "mouth_omni":
		return "dna"
	if part_id == "cell_pincer_mouth":
		return "combat"
	if part_id == "cell_cilia":
		return "dance"
	if part_id.contains("wing") or part_id.contains("jet") or part_id.contains("sail") or part_id.contains("fin"):
		return "wing"
	if part_id.contains("poison") or part_id.contains("spit"):
		return "poison"
	if part_id.contains("electric") or part_id.contains("shock"):
		return "shock"
	if part_id.contains("spike") or part_id.contains("horn") or part_id.contains("claw") or part_id.contains("bracer"):
		return "strike"
	if part_id.contains("jaw") or part_id.contains("mandible") or part_id.contains("pincer") or part_id.contains("tusk") or part_id.contains("fang"):
		return "bite"
	if part_id.contains("sing") or part_id.contains("song") or part_id.contains("melod") or part_id.contains("duckbill") or part_id.contains("filter") or part_id.contains("beak") or part_id.contains("speaker") or part_id.contains("shaman"):
		return "sing"
	if part_id.contains("laser") or part_id.contains("turret") or part_id.contains("cannon"):
		return "laser"
	if part_id.contains("shield") or part_id.contains("plate") or part_id.contains("armor") or part_id.contains("shell") or part_id.contains("carapace") or part_id.contains("helm") or part_id.contains("shoulderpads"):
		return "shield"
	if part_id.contains("radar"):
		return "radar"
	if part_id.contains("turbine"):
		return "gear"
	if part_id.contains("monolith"):
		return "star"
	if part_id.contains("drum"):
		return "drum"
	if part_id.contains("feather") or part_id.contains("bead") or part_id.contains("necklace"):
		return "charm"
	if part_id.contains("bone"):
		return "fossil"
	if part_id.contains("factory"):
		return "gear"
	match category:
		"mouth": return "bite"
		"eye": return "radar"
		"leg", "wheel": return "boost"
		"arm": return "strike"
		"wing": return "wing"
		"limb": return "boost"
		"weapon": return "bite"
		"outfit": return "tribe"
		"hull": return "vehicle"
		"social": return "charm"
		"economy": return "gold"
		"building": return "city"
		"cockpit": return "ufo"
		"engine": return "boost"
		"utility": return "gear"
		_: return "star"


func _make_glass_style(bg: Color, border: Color, radius: int, border_w: int = 1, border_top_w: int = -1, margin_h: int = 10, margin_v: int = 6, shadow_sz: int = 8) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(maxi(0, border_w))
	if border_top_w >= 0:
		sb.border_width_top = border_top_w
	elif border_w > 0:
		sb.border_width_top = border_w + 1
	sb.border_blend = true
	UITheme._apply_drop_shape(sb, radius)
	sb.corner_detail = 10
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	sb.shadow_color = Color(0.01, 0.04, 0.10, 0.42)
	sb.shadow_size = shadow_sz
	sb.shadow_offset = Vector2(0.0, 3.0 if shadow_sz > 0 else 0.0)
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	return sb


func _apply_glass_button_state(btn: Button, normal_bg: Color, normal_border: Color, hover_bg: Color, hover_border: Color, pressed_bg: Color, pressed_border: Color, radius: int = 14, border_w: int = 1, margin_h: int = 10, margin_v: int = 4, font_col: Color = PEARL_WHITE, font_sz: int = 11) -> void:
	# The gel body draws every state; brighter requested backgrounds carry more light.
	UITheme._set_bare_styles(btn, float(margin_h), float(margin_v))
	var glow: float = maxf(normal_bg.r, maxf(normal_bg.g, normal_bg.b))
	UITheme.set_gel(btn, Color(normal_border, 1.0), clampf(glow * 1.7, 0.22, 0.95), float(radius) + 2.0)
	btn.add_theme_font_override("font", UITheme.get_display_font(650))
	btn.add_theme_font_size_override("font_size", font_sz + 1)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", PEARL_WHITE)
	btn.add_theme_color_override("font_pressed_color", PEARL_WHITE)
	btn.add_theme_color_override("font_focus_color", PEARL_WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.62, 0.74, 0.84, 0.52))
	btn.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.55))
	btn.add_theme_constant_override("outline_size", 1)


func _style_ocean_orb(btn: Button, fill_col: Color, rim_col: Color, icon_tint: Color = PEARL_WHITE) -> void:
	if btn == null:
		return
	btn.set_meta("_orb_accent", rim_col)
	var glow: float = maxf(fill_col.r, maxf(fill_col.g, fill_col.b))
	UITheme.set_gel(btn, Color(rim_col, 1.0), clampf(glow * 1.7, 0.30, 0.95))

	var icon_node: CanvasItem = btn.get_node_or_null("OrbIcon") as CanvasItem
	if icon_node != null:
		icon_node.modulate = icon_tint


func _get_slider_grabber_texture() -> ImageTexture:
	if _slider_grabber_tex != null:
		return _slider_grabber_tex
	var sz: int = 16
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c: Vector2 = Vector2(float(sz - 1) * 0.5, float(sz - 1) * 0.5)
	for y: int in range(sz):
		for x: int in range(sz):
			var d: float = Vector2(float(x), float(y)).distance_to(c)
			if d <= 5.2:
				img.set_pixel(x, y, PEARL_WHITE)
			elif d <= 6.8:
				var a: float = clampf((6.8 - d) / 1.6, 0.0, 1.0)
				img.set_pixel(x, y, Color(AQUA_MINT.r, AQUA_MINT.g, AQUA_MINT.b, a))
			elif d <= 7.6:
				var ao: float = clampf((7.6 - d) / 0.8, 0.0, 1.0) * 0.45
				img.set_pixel(x, y, Color(0.02, 0.08, 0.14, ao))
			else:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
	_slider_grabber_tex = ImageTexture.create_from_image(img)
	return _slider_grabber_tex


func _style_aqua_slider(sl: HSlider) -> void:
	var track_bg: StyleBoxFlat = StyleBoxFlat.new()
	track_bg.bg_color = Color(0.024, 0.088, 0.106, 0.92)
	track_bg.border_color = Color(0.45, 0.80, 0.96, 0.22)
	track_bg.set_border_width_all(1)
	track_bg.set_corner_radius_all(4)
	track_bg.content_margin_top = 3
	track_bg.content_margin_bottom = 3

	var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_sb.bg_color = AQUA_MINT
	fill_sb.set_corner_radius_all(4)
	fill_sb.content_margin_top = 3
	fill_sb.content_margin_bottom = 3

	var fill_hi: StyleBoxFlat = fill_sb.duplicate()
	fill_hi.bg_color = Color(0.38, 0.96, 0.92, 1.0)

	var grabber: ImageTexture = _get_slider_grabber_texture()
	sl.add_theme_stylebox_override("slider", track_bg)
	sl.add_theme_stylebox_override("grabber_area", fill_sb)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
	sl.add_theme_icon_override("grabber", grabber)
	sl.add_theme_icon_override("grabber_highlight", grabber)


func _attach_glass_sheen(panel: PanelContainer, corner_r: float, sheen_alpha: float = 0.055, rim_alpha: float = 0.26) -> void:
	if panel == null:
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
		if sz.x <= corner_r * 2.0 + 6.0 or sz.y < 18.0:
			return
		var band_h: float = clampf(sz.y * 0.40, 10.0, 96.0)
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


func _build_ui() -> void:
	_ui_canvas = CanvasLayer.new()
	_ui_canvas.layer = 12
	add_child(_ui_canvas)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_canvas.add_child(_root_margin)

	_outer_vbox = VBoxContainer.new()
	_outer_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outer_vbox.add_theme_constant_override("separation", 6)
	_root_margin.add_child(_outer_vbox)

	var is_narrow: bool = LayoutManager.is_narrow_phone()
	var is_short_land: bool = (not LayoutManager.is_portrait) and LayoutManager.viewport_size.y < 520.0

	var is_port: bool = LayoutManager.is_portrait
	# --- TOP BAR: Sleek Pill Tabs (Bauen | Malen | Testlauf) + DNA/Name + Drawer Toggles ---
	_top_margin = MarginContainer.new()
	_top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	_top_margin.add_theme_constant_override("margin_bottom", 2 if is_port else 18)
	_outer_vbox.add_child(_top_margin)

	_top_row = HFlowContainer.new()
	_top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_row.alignment = FlowContainer.ALIGNMENT_CENTER
	_top_row.add_theme_constant_override("h_separation", 6)
	_top_row.add_theme_constant_override("v_separation", 4 if is_port else 18)
	_top_margin.add_child(_top_row)

	var top_orb_d: float = 38.0 if (is_narrow or is_short_land) else 44.0

	# Pair drawer toggle orbs inside a margin container so their hanging OrbLabel pills
	# reserve space ONLY for the orb row when wrapped on Portrait Phone (keeping Bauen/Gloopito tight)
	_orb_pair_margin = MarginContainer.new()
	_orb_pair_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_orb_pair_margin.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_orb_pair_margin.add_theme_constant_override("margin_bottom", 18 if is_port else 0)
	_top_row.add_child(_orb_pair_margin)

	var orb_pair: HBoxContainer = HBoxContainer.new()
	orb_pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	orb_pair.add_theme_constant_override("separation", 4 if (is_narrow or is_short_land) else 6)
	_orb_pair_margin.add_child(orb_pair)

	# Compact drawer toggles (left)
	_drawer_btn = UITheme.make_action_orb("fossil", "Teile", AQUA_MINT, top_orb_d)
	_style_ocean_orb(_drawer_btn, ORB_SAPPHIRE, ORB_RIM_AQUA)
	_drawer_btn.tooltip_text = "Teilekatalog ein/aus"
	_drawer_btn.pressed.connect(func() -> void:
		_drawer_open = not _drawer_open
		if _drawer_open and LayoutManager.is_portrait:
			_inspector_open = false
		_apply_drawer_visibility()
	)
	orb_pair.add_child(_drawer_btn)

	_inspector_btn = UITheme.make_action_orb("brain", "Info", AQUA_CYAN, top_orb_d)
	_style_ocean_orb(_inspector_btn, ORB_SAPPHIRE, ORB_RIM_ICE)
	_inspector_btn.tooltip_text = "Inspektor ein/aus"
	_inspector_btn.pressed.connect(func() -> void:
		_inspector_open = not _inspector_open
		if _inspector_open and LayoutManager.is_portrait:
			_drawer_open = false
		_apply_drawer_visibility()
	)
	orb_pair.add_child(_inspector_btn)

	# Sleek top-center frosted ocean capsule: Bauen | Malen | Testlauf
	_top_pill_panel = PanelContainer.new()
	_top_pill_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pill_sb: StyleBoxFlat = _make_glass_style(GLASS_CAPSULE_BG, RIM_AQUA_ACCENT, 20, 1, 2, 4, 3, 10)
	_top_pill_panel.add_theme_stylebox_override("panel", pill_sb)
	_attach_glass_sheen(_top_pill_panel, 20.0, 0.055, 0.28)
	_top_row.add_child(_top_pill_panel)

	var pill_hbox: HBoxContainer = HBoxContainer.new()
	pill_hbox.add_theme_constant_override("separation", 4)
	_top_pill_panel.add_child(pill_hbox)

	var pill_h: float = 30.0 if (is_narrow or is_short_land) else 34.0
	var pill_w: float = 70.0 if (is_narrow or is_short_land) else 88.0
	_pill_build_btn = _make_tab_pill("Bauen", "build", AQUA_MINT, Vector2(pill_w, pill_h))
	_pill_build_btn.pressed.connect(func() -> void:
		if _test_drive:
			_toggle_test_drive()
		_set_tab("build")
	)
	pill_hbox.add_child(_pill_build_btn)

	_pill_paint_btn = _make_tab_pill("Malen", "paint", AQUA_MINT, Vector2(pill_w, pill_h))
	_pill_paint_btn.pressed.connect(func() -> void:
		if _test_drive:
			_toggle_test_drive()
		_set_tab("paint")
	)
	pill_hbox.add_child(_pill_paint_btn)

	_pill_test_btn = _make_tab_pill("Testlauf", "play", AQUA_MINT, Vector2(pill_w + 10.0, pill_h))
	_pill_test_btn.pressed.connect(_toggle_test_drive)
	pill_hbox.add_child(_pill_test_btn)

	_dna_chip = GloopHUD.make_compact_stat_chip("dna", "120", CHAMPAGNE_GOLD)
	_dna_label = _dna_chip["label"] as Label
	var dna_panel: PanelContainer = _dna_chip["panel"] as PanelContainer
	if dna_panel != null:
		dna_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dna_panel.add_theme_stylebox_override("panel", _make_glass_style(GLASS_CAPSULE_BG, Color(0.96, 0.84, 0.52, 0.42), 18, 1, 2, 10, 4, 8))
		_attach_glass_sheen(dna_panel, 18.0, 0.045, 0.24)
	if _dna_label != null:
		_dna_label.add_theme_font_override("font", UITheme.get_display_font(650))
		_dna_label.add_theme_color_override("font_color", CHAMPAGNE_GOLD)
	_top_row.add_child(dna_panel)

	_name_edit = LineEdit.new()
	_name_edit.text = str(_dna.get("name", GameState.species_name))
	_name_edit.placeholder_text = "Name..."
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER if is_port else HORIZONTAL_ALIGNMENT_LEFT
	_name_edit.custom_minimum_size = Vector2(196.0 if is_port else 148.0, 30.0 if is_short_land else 32.0)
	_name_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ne_sb: StyleBoxFlat = _make_glass_style(GLASS_TILE_BG, RIM_ICE_HAIRLINE, 14, 1, 1, 10, 3, 4)
	var ne_focus_sb: StyleBoxFlat = _make_glass_style(GLASS_TILE_HOVER, RIM_AQUA_BRIGHT, 14, 1, 2, 10, 3, 6)
	_name_edit.add_theme_stylebox_override("normal", ne_sb)
	_name_edit.add_theme_stylebox_override("focus", ne_focus_sb)
	_name_edit.add_theme_font_override("font", UITheme.get_ui_font(700))
	_name_edit.add_theme_font_size_override("font_size", 13)
	_name_edit.add_theme_constant_override("minimum_character_width", 0)
	_name_edit.add_theme_color_override("font_color", PEARL_WHITE)
	_name_edit.add_theme_color_override("font_placeholder_color", Color(0.62, 0.76, 0.88, 0.65))
	_name_edit.text_changed.connect(func(nt: String) -> void:
		_dna["name"] = nt
	)
	_top_row.add_child(_name_edit)

	# Compact 6-mode studio switcher when launched from Main Menu
	if _return_stage == GameState.Stage.MAIN_MENU:
		_mode_bar = HFlowContainer.new()
		_mode_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mode_bar.z_index = 2
		_mode_bar.alignment = FlowContainer.ALIGNMENT_CENTER
		_mode_bar.add_theme_constant_override("h_separation", 4)
		_mode_bar.add_theme_constant_override("v_separation", 4)
		_outer_vbox.add_child(_mode_bar)
		for m_pair: Array in [
			["Zelle", "cell", "dna"],
			["Kreatur", "creature", "leaf"],
			["Stamm", "outfit", "tribe"],
			["Mobil", "vehicle", "vehicle"],
			["Stadt", "building", "city"],
			["Schiff", "spaceship", "ufo"],
		]:
			var mlbl: String = str(m_pair[0])
			var mval: String = str(m_pair[1])
			var m_ic_name: String = str(m_pair[2])
			var m_ic_sz: int = 13 if (is_narrow or is_short_land) else 14
			var mb: Button = UITheme.make_secondary_button(mlbl, Vector2(70.0 if (is_narrow or is_short_land) else 88.0, 28.0))
			mb.icon = AssetLib.icon(m_ic_name, m_ic_sz)
			mb.expand_icon = false
			mb.add_theme_constant_override("h_separation", 4)
			mb.mouse_filter = Control.MOUSE_FILTER_STOP
			mb.focus_mode = Control.FOCUS_ALL
			mb.pressed.connect(func() -> void:
				AudioSynth.play_click()
				_switch_editor_mode(mval)
			)
			_mode_btns[mval] = mb
			_mode_bar.add_child(mb)
		_update_mode_orb_highlights()

	# --- MAIN SPLIT AREA ---
	_layout_box = BoxContainer.new()
	_layout_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_layout_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layout_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout_box.add_theme_constant_override("separation", 8)
	_outer_vbox.add_child(_layout_box)

	# Left Panel: Frosted Deep-Ocean Part Catalog / Paint Swatches
	_left_panel = PanelContainer.new()
	var lp_sb: StyleBoxFlat = _make_glass_style(GLASS_PANEL_BG, RIM_AQUA_ACCENT, 18, 1, 2, 6, 8, 12)
	_left_panel.add_theme_stylebox_override("panel", lp_sb)
	_attach_glass_sheen(_left_panel, 18.0, 0.042, 0.24)
	_layout_box.add_child(_left_panel)

	var left_v: VBoxContainer = VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 6)
	_left_panel.add_child(left_v)

	_category_scroll = ScrollContainer.new()
	_category_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_category_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_category_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if (is_short_land or is_port) else ScrollContainer.SCROLL_MODE_DISABLED
	_category_scroll.custom_minimum_size = Vector2(0.0, 30.0) if (is_short_land or is_port) else Vector2.ZERO
	left_v.add_child(_category_scroll)

	_category_row = HFlowContainer.new()
	_category_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_category_row.add_theme_constant_override("h_separation", 4)
	_category_row.add_theme_constant_override("v_separation", 4)
	_category_scroll.add_child(_category_row)

	_catalog_scroll = ScrollContainer.new()
	_catalog_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_catalog_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_child(_catalog_scroll)

	_catalog_flow = HFlowContainer.new()
	_catalog_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_catalog_flow.add_theme_constant_override("h_separation", 5)
	_catalog_flow.add_theme_constant_override("v_separation", 6)
	_catalog_scroll.add_child(_catalog_flow)

	# Center touchable 3D viewport spacer
	var center: Control = Control.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout_box.add_child(center)

	# Right Panel: Unified Frosted Ocean-Slate Inspector Card
	_right_panel = PanelContainer.new()
	var rp_sb: StyleBoxFlat = _make_glass_style(GLASS_PANEL_BG, RIM_AQUA_ACCENT, 18, 1, 2, 10, 10, 12)
	rp_sb.content_margin_bottom = 22
	_right_panel.add_theme_stylebox_override("panel", rp_sb)
	_attach_glass_sheen(_right_panel, 18.0, 0.042, 0.24)
	_layout_box.add_child(_right_panel)

	_inspector_scroll = ScrollContainer.new()
	_inspector_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inspector_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_panel.add_child(_inspector_scroll)

	_inspector_box = VBoxContainer.new()
	_inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_box.add_theme_constant_override("separation", 7)
	_inspector_scroll.add_child(_inspector_box)
	_inspector_box.minimum_size_changed.connect(_fit_inspector)
	_layout_box.sort_children.connect(_fit_inspector)

	_stats_header_row = HBoxContainer.new()
	_stats_header_row.name = "StatsHeaderRow"
	_stats_header_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_stats_header_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_header_row.add_theme_constant_override("separation", 6)
	_inspector_box.add_child(_stats_header_row)

	_stats_header_icon = TextureRect.new()
	_stats_header_icon.name = "EditorStatsHeaderIcon"
	_stats_header_icon.custom_minimum_size = Vector2(20.0, 20.0)
	_stats_header_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_stats_header_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_stats_header_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stats_header_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats_header_row.add_child(_stats_header_icon)

	_stats_label = Label.new()
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stats_label.add_theme_font_override("font", UITheme.get_display_font(650))
	_stats_label.add_theme_font_size_override("font_size", 15)
	_stats_label.add_theme_color_override("font_color", PEARL_WHITE)
	_stats_header_row.add_child(_stats_label)

	_hint_label = Label.new()
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_override("font", UITheme.get_ui_font(700))
	_hint_label.add_theme_font_size_override("font_size", 10)
	_hint_label.add_theme_color_override("font_color", Color(0.68, 0.82, 0.92, 0.82))
	_hint_label.visible = false
	_inspector_box.add_child(_hint_label)

	# --- BOTTOM-CENTER MIDNIGHT-OCEAN FROSTED ACTION DOCK ---
	var dock_center: CenterContainer = CenterContainer.new()
	dock_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outer_vbox.add_child(dock_center)

	_bottom_dock_panel = PanelContainer.new()
	var dock_sb: StyleBoxFlat = _make_glass_style(GLASS_CAPSULE_BG, RIM_AQUA_ACCENT, 28, 1, 2, 12, 6, 12)
	dock_sb.content_margin_bottom = 20
	_bottom_dock_panel.add_theme_stylebox_override("panel", dock_sb)
	_attach_glass_sheen(_bottom_dock_panel, 28.0, 0.050, 0.26)
	dock_center.add_child(_bottom_dock_panel)

	_bottom_dock = HBoxContainer.new()
	_bottom_dock.alignment = BoxContainer.ALIGNMENT_CENTER
	_bottom_dock.add_theme_constant_override("separation", 6 if is_narrow else 10)
	_bottom_dock_panel.add_child(_bottom_dock)

	var dock_orb_d: float = 42.0 if (is_narrow or is_short_land) else UITheme.get_orb_diameter(48.0)

	_undo_btn = UITheme.make_action_orb("undo", "Undo", AQUA_CYAN, dock_orb_d)
	_style_ocean_orb(_undo_btn, ORB_SAPPHIRE, ORB_RIM_ICE)
	_undo_btn.tooltip_text = "Rückgängig (Strg+Z)"
	_undo_btn.pressed.connect(_do_undo)
	_bottom_dock.add_child(_undo_btn)

	_redo_btn = UITheme.make_action_orb("redo", "Redo", AQUA_CYAN, dock_orb_d)
	_style_ocean_orb(_redo_btn, ORB_SAPPHIRE, ORB_RIM_ICE)
	_redo_btn.tooltip_text = "Wiederholen (Strg+Y)"
	_redo_btn.pressed.connect(_do_redo)
	_bottom_dock.add_child(_redo_btn)

	_sym_btn = UITheme.make_action_orb("mirror", "Sym", AQUA_MINT, dock_orb_d)
	_style_ocean_orb(_sym_btn, GLASS_ACTIVE_TEAL, ORB_RIM_AQUA)
	_sym_btn.tooltip_text = "Symmetrie umschalten"
	UITheme.set_orb_active(_sym_btn, _mirror_enabled, AQUA_MINT)
	_sym_btn.pressed.connect(func() -> void:
		_mirror_enabled = not _mirror_enabled
		_style_ocean_orb(_sym_btn, GLASS_ACTIVE_TEAL if _mirror_enabled else ORB_SAPPHIRE, ORB_RIM_AQUA if _mirror_enabled else ORB_RIM_ICE)
		UITheme.set_orb_active(_sym_btn, _mirror_enabled, AQUA_MINT)
		var slbl: Label = _sym_btn.get_node_or_null("OrbLabel") as Label
		if slbl != null:
			slbl.text = "Sym" if _mirror_enabled else "Aus"
		_flash_symmetry_plane(0.65)
		AudioSynth.play_click()
	)
	_bottom_dock.add_child(_sym_btn)

	_rand_btn = UITheme.make_action_orb("star", "Zufall", AQUA_CYAN, dock_orb_d)
	_style_ocean_orb(_rand_btn, ORB_SAPPHIRE_ALT, ORB_RIM_ICE)
	_rand_btn.tooltip_text = "Zufälliges Design"
	_rand_btn.pressed.connect(func() -> void:
		var budget: int = -1 if _return_stage == GameState.Stage.MAIN_MENU else _purse_dna + _purse_cost
		var rolled: Dictionary = CreatureDNA.generate_random_species(randi(), _mode, "random", budget)
		for _try: int in range(24):
			if _can_afford(rolled):
				break
			rolled = CreatureDNA.generate_random_species(randi(), _mode, "random", budget)
		if not _can_afford(rolled):
			AudioSynth.play_bite()
			GloopHUD.spawn_floating_text(_ui_canvas, get_viewport().get_visible_rect().size * 0.5, "Zu wenig DNA für ein Zufallsdesign", Color(1.0, 0.62, 0.52), 18)
			return
		_push_undo()
		_dna = rolled
		_settle_purse()
		SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
		_selected_part_idx = -1
		_selected_spine_idx = -1
		AudioSynth.play_vocal("curious")
		_rebuild_actor()
	)
	_bottom_dock.add_child(_rand_btn)

	_cancel_btn = UITheme.make_action_orb("close", "Abbruch", ORB_RIM_CORAL, dock_orb_d)
	_style_ocean_orb(_cancel_btn, GLASS_CORAL_BG, ORB_RIM_CORAL, Color(1.0, 0.86, 0.88))
	_cancel_btn.tooltip_text = "Abbrechen & zurück"
	_cancel_btn.pressed.connect(_on_cancel)
	_bottom_dock.add_child(_cancel_btn)

	_save_btn = UITheme.make_action_orb("check", "Fertig", AQUA_MINT, dock_orb_d)
	_style_ocean_orb(_save_btn, GLASS_ACTIVE_TEAL, ORB_RIM_AQUA)
	_save_btn.tooltip_text = "Speichern & weiter"
	_save_btn.pressed.connect(_on_save_and_exit)
	_bottom_dock.add_child(_save_btn)

	# --- TEST-DRIVE EMOTE ORB BAR ---
	_test_emote_bar = HFlowContainer.new()
	_test_emote_bar.visible = false
	_test_emote_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_test_emote_bar.alignment = FlowContainer.ALIGNMENT_CENTER
	_test_emote_bar.add_theme_constant_override("h_separation", 8)
	_test_emote_bar.add_theme_constant_override("v_separation", 20)
	_test_emote_margin = MarginContainer.new()
	_test_emote_margin.visible = false
	_test_emote_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_test_emote_margin.add_theme_constant_override("margin_bottom", 18)
	_test_emote_margin.add_child(_test_emote_bar)
	_outer_vbox.add_child(_test_emote_margin)

	var emote_orb_d: float = 42.0 if (is_narrow or is_short_land) else UITheme.get_orb_diameter(52.0)
	var jump_btn: Button = UITheme.make_action_orb("wing", "Sprung", AQUA_MINT, emote_orb_d)
	_style_ocean_orb(jump_btn, GLASS_ACTIVE_TEAL, ORB_RIM_AQUA)
	jump_btn.pressed.connect(func() -> void:
		if _test_y <= 0.05:
			_test_jump_vel = 6.2
			AudioSynth.play_click()
		else:
			_test_gliding = not _test_gliding
	)
	_test_emote_bar.add_child(jump_btn)

	for em: Array in [
		["Singen", "sing", "sing", ORB_SAPPHIRE, ORB_RIM_GOLD],
		["Tanzen", "dance", "dance", ORB_SAPPHIRE, ORB_RIM_GOLD],
		["Charme", "charm", "charm", ORB_SAPPHIRE_ALT, ORB_RIM_AQUA],
		["Pose", "pose", "star", ORB_SAPPHIRE_ALT, ORB_RIM_ICE],
		["Angriff", "bite", "combat", GLASS_CORAL_BG, ORB_RIM_CORAL],
		["Spucken", "spit", "spit", ORB_SAPPHIRE, ORB_RIM_AQUA],
	]:
		var em_lbl: String = str(em[0])
		var em_id: String = str(em[1])
		var em_icon: String = str(em[2])
		var em_fill: Color = em[3] as Color
		var em_rim: Color = em[4] as Color
		var eb: Button = UITheme.make_action_orb(em_icon, em_lbl, em_rim, emote_orb_d)
		_style_ocean_orb(eb, em_fill, em_rim)
		eb.pressed.connect(func() -> void:
			if _actor != null and is_instance_valid(_actor):
				var anim: ProceduralAnimator = _actor.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
				if anim != null:
					anim.trigger_emote(em_id, 0.95)
				if em_id == "sing":
					AudioSynth.play_sing()
				elif em_id == "bite":
					AudioSynth.play_bite()
				elif em_id == "spit":
					AudioSynth.play_poison()
				elif em_id == "charm":
					AudioSynth.play_vocal("charm")
				else:
					AudioSynth.play_vocal("celebrate")
		)
		_test_emote_bar.add_child(eb)

	var exit_test_btn: Button = UITheme.make_action_orb("close", "Zurück", ORB_RIM_ICE, emote_orb_d)
	_style_ocean_orb(exit_test_btn, ORB_SAPPHIRE, ORB_RIM_ICE)
	exit_test_btn.pressed.connect(func() -> void:
		if _test_drive:
			_toggle_test_drive()
	)
	_test_emote_bar.add_child(exit_test_btn)

	# --- FLOATING OFF-BODY DELETE PILL ---
	_delete_pill = PanelContainer.new()
	_delete_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_delete_pill.visible = false
	var dp_sb: StyleBoxFlat = _make_glass_style(Color(0.24, 0.07, 0.11, 0.92), ORB_RIM_CORAL, 20, 2, 2, 18, 8, 12)
	_delete_pill.add_theme_stylebox_override("panel", dp_sb)
	_attach_glass_sheen(_delete_pill, 20.0, 0.045, 0.22)
	var dp_lbl: Label = Label.new()
	dp_lbl.text = "Loslassen zum Entfernen"
	dp_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	dp_lbl.add_theme_font_size_override("font_size", 14)
	dp_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.90))
	dp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_delete_pill.add_child(dp_lbl)
	_delete_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_delete_pill.offset_left = -115.0
	_delete_pill.offset_right = 115.0
	_delete_pill.offset_top = 86.0
	_delete_pill.offset_bottom = 122.0
	_ui_canvas.add_child(_delete_pill)

	_populate_left_panel()
	_apply_drawer_visibility()


func _make_tab_pill(label_text: String, icon_name: String, _accent: Color, min_sz: Vector2) -> Button:
	var btn: Button = UITheme.make_secondary_button(label_text, min_sz, icon_name)
	_apply_glass_button_state(
		btn,
		Color(0.06, 0.14, 0.24, 0.36),
		Color(0.45, 0.80, 0.96, 0.14),
		GLASS_INACTIVE_HOVER,
		RIM_ICE_SOFT,
		GLASS_ACTIVE_TEAL,
		RIM_AQUA_BRIGHT,
		16,
		1,
		10,
		3,
		SLATE_TEXT,
		12
	)
	return btn


func _update_top_pill_highlights() -> void:
	var specs: Array[Array] = [
		[_pill_build_btn, (not _test_drive) and _active_tab == "build"],
		[_pill_paint_btn, (not _test_drive) and _active_tab == "paint"],
		[_pill_test_btn, _test_drive],
	]
	for sp: Array in specs:
		var btn: Button = sp[0] as Button
		var active: bool = bool(sp[1])
		if btn == null:
			continue
		if active:
			_apply_glass_button_state(
				btn,
				GLASS_ACTIVE_TEAL,
				RIM_AQUA_BRIGHT,
				GLASS_ACTIVE_TEAL_HOVER,
				Color(0.68, 1.0, 0.96, 0.98),
				GLASS_ACTIVE_TEAL_HOVER,
				PEARL_WHITE,
				16,
				2,
				10,
				3,
				PEARL_WHITE,
				12
			)
		else:
			_apply_glass_button_state(
				btn,
				Color(0.06, 0.14, 0.24, 0.34),
				Color(0.45, 0.80, 0.96, 0.14),
				GLASS_INACTIVE_HOVER,
				RIM_ICE_SOFT,
				GLASS_TILE_HOVER,
				RIM_AQUA_BRIGHT,
				16,
				1,
				10,
				3,
				SLATE_TEXT,
				12
			)


func _update_mode_orb_highlights() -> void:
	for mval: String in _mode_btns.keys():
		var mb: Button = _mode_btns[mval] as Button
		if mb != null:
			var is_act: bool = (mval == _mode)
			if is_act:
				_apply_glass_button_state(
					mb,
					GLASS_ACTIVE_TEAL,
					RIM_AQUA_BRIGHT,
					GLASS_ACTIVE_TEAL_HOVER,
					Color(0.68, 1.0, 0.96, 0.98),
					GLASS_ACTIVE_TEAL_HOVER,
					PEARL_WHITE,
					14,
					1,
					8,
					3,
					PEARL_WHITE,
					11
				)
			else:
				_apply_glass_button_state(
					mb,
					GLASS_INACTIVE_BG,
					RIM_ICE_HAIRLINE,
					GLASS_INACTIVE_HOVER,
					RIM_ICE_SOFT,
					GLASS_TILE_PRESSED,
					RIM_AQUA_BRIGHT,
					14,
					1,
					8,
					3,
					SLATE_TEXT,
					11
				)


func _apply_drawer_visibility() -> void:
	if _left_panel != null:
		_left_panel.visible = (not _test_drive) and _drawer_open
	if _right_panel != null:
		_right_panel.visible = (not _test_drive) and _inspector_open
	if _bottom_dock_panel != null:
		_bottom_dock_panel.visible = not _test_drive
	if _drawer_btn != null:
		UITheme.set_orb_active(_drawer_btn, (not _test_drive) and _drawer_open, AQUA_MINT)
	if _inspector_btn != null:
		UITheme.set_orb_active(_inspector_btn, (not _test_drive) and _inspector_open, AQUA_CYAN)
	_update_camera()
	# Once the bars have found their places.
	call_deferred("_refit")


func _open_inspector_for_selection() -> void:
	if LayoutManager.is_portrait:
		_inspector_open = true
		_drawer_open = false
		_apply_drawer_visibility()


func _switch_editor_mode(new_mode: String) -> void:
	_cancel_3d_drag()
	GameState.set_dna_for_mode(_mode, _dna)
	_mode = new_mode
	_active_category = "all"
	_undo_stack.clear()
	_redo_stack.clear()
	_update_undo_buttons()
	_dna = CreatureDNA.sanitize(GameState.get_dna_for_mode(_mode))
	SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
	_open_purse()
	if _name_edit != null and is_instance_valid(_name_edit):
		_name_edit.text = str(_dna.get("name", "Gloop"))
	_selected_part_idx = -1
	_selected_spine_idx = -1
	_update_mode_orb_highlights()
	_rebuild_studio_environment()
	_apply_mode_camera_defaults()
	_populate_left_panel()
	_rebuild_actor()


func _set_tab(tab_name: String) -> void:
	_cancel_3d_drag()
	_active_tab = tab_name
	_update_top_pill_highlights()
	_populate_left_panel()
	if _layout_box != null and is_instance_valid(_layout_box):
		_on_layout_changed({
			"viewport_size": LayoutManager.viewport_size,
			"is_portrait": LayoutManager.is_portrait,
			"is_tablet": LayoutManager.is_tablet,
			"is_narrow_phone": LayoutManager.is_narrow_phone(),
		})
	_rebuild_handles()
	if LayoutManager.is_portrait:
		call_deferred("_update_camera")


func _cat_display_name(cat: String) -> String:
	match cat:
		"all": return "Alle"
		"mouth": return "Mund"
		"eye": return "Augen"
		"leg": return "Beine"
		"arm": return "Arme"
		"wing": return "Flügel"
		"limb": return "Flossen"
		"weapon": return "Waffen"
		"detail": return "Details"
		"outfit": return "Stamm"
		"hull": return "Rumpf"
		"wheel": return "Antrieb"
		"social": return "Sozial"
		"economy": return "Handel"
		"building": return "Bauten"
		"cockpit": return "Cockpit"
		"engine": return "Motor"
		"utility": return "Technik"
		_: return cat.capitalize()


func _make_coat_grid(grid_name: String) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.name = grid_name
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	return grid


## One's own creature as it would look with these colours; a tap puts them on.
func _make_coat_card(title: String, slot: int, coat: Dictionary, worn: bool) -> Button:
	var b: Button = UITheme.make_secondary_button("", Vector2(72.0, 72.0))
	b.icon = null
	b.tooltip_text = title
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if worn:
		_apply_glass_button_state(b, GLASS_ACTIVE_TEAL, RIM_AQUA_BRIGHT, GLASS_ACTIVE_TEAL_HOVER, PEARL_WHITE, GLASS_ACTIVE_TEAL_HOVER, PEARL_WHITE, 14, 2, 4, 4, PEARL_WHITE, 11)
	else:
		_apply_glass_button_state(b, GLASS_TILE_BG, RIM_ICE_HAIRLINE, GLASS_TILE_HOVER, RIM_ICE_SOFT, GLASS_TILE_PRESSED, RIM_AQUA_BRIGHT, 14, 1, 4, 4, SLATE_TEXT, 11)
	var pic: TextureRect = TextureRect.new()
	pic.name = "CoatPicture"
	pic.texture = _coat_photos.picture(str(slot))
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	pic.offset_bottom = -15.0
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pic)
	var lbl: Label = Label.new()
	lbl.text = title
	lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	lbl.offset_top = -19.0
	lbl.offset_bottom = -2.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", PEARL_WHITE)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lbl)
	b.pressed.connect(func() -> void:
		_push_undo()
		_dna["colors"] = coat.duplicate()
		AudioSynth.play_click()
		_populate_left_panel()
		_rebuild_actor()
	)
	return b


func _make_part_catalog_button(p: Dictionary, unlocked: bool) -> Button:
	var pid: String = str(p.get("id", ""))
	var pname: String = str(p.get("name", pid))
	var pcat: String = str(p.get("category", "detail"))
	var cost: int = maxi(0, int(p.get("dna_cost", 10)))
	var ic_name: String = _part_icon_name(pid, pcat)
	var b: Button = UITheme.make_secondary_button("", Vector2(124.0 if LayoutManager.is_portrait else 136.0, 92.0))
	b.icon = null
	b.disabled = not unlocked
	b.tooltip_text = pname if unlocked else "Gesperrt: %s" % pname
	_apply_glass_button_state(
		b,
		GLASS_TILE_BG,
		RIM_ICE_HAIRLINE,
		GLASS_TILE_HOVER,
		Color(0.36, 0.95, 0.88, 0.80),
		GLASS_TILE_PRESSED,
		RIM_AQUA_BRIGHT,
		14,
		1,
		4,
		4,
		PEARL_WHITE,
		11
	)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 5.0
	vb.offset_right = -5.0
	vb.offset_top = 4.0
	vb.offset_bottom = -4.0
	vb.clip_contents = true
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 0)
	b.add_child(vb)

	# The part itself, as it will look on this creature.
	var tr: TextureRect = TextureRect.new()
	tr.name = "PartPicture"
	tr.texture = _photos.picture(pid) if _photos != null else null
	if tr.texture == null:
		tr.texture = AssetLib.icon(ic_name, 32)
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.modulate = Color.WHITE if unlocked else Color(0.10, 0.20, 0.26, 0.85)
	vb.add_child(tr)

	var name_lbl: Label = Label.new()
	name_lbl.text = pname
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	name_lbl.add_theme_font_size_override("font_size", 11)
	name_lbl.add_theme_color_override("font_color", PEARL_WHITE if unlocked else Color(0.62, 0.74, 0.84, 0.65))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(name_lbl)

	var cost_lbl: Label = Label.new()
	cost_lbl.text = ("%d DNA" % cost) if unlocked else "Gesperrt"
	cost_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cost_lbl.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	cost_lbl.offset_right = -7.0
	cost_lbl.offset_top = 4.0
	cost_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	cost_lbl.add_theme_font_size_override("font_size", 10)
	cost_lbl.add_theme_color_override("font_color", CHAMPAGNE_GOLD if unlocked else Color(0.56, 0.68, 0.78, 0.68))
	cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cost_lbl)

	return b


func _populate_left_panel() -> void:
	_cancel_catalog_drag()
	for c: Node in _catalog_flow.get_children():
		c.queue_free()
	for c2: Node in _category_row.get_children():
		c2.queue_free()

	if _category_scroll != null:
		_category_scroll.visible = (_active_tab == "build")
	_category_row.visible = (_active_tab == "build")

	if _active_tab == "build":
		var cats: Array[String] = ["all"]
		cats.append_array(PartCatalog.get_categories_for_mode(_mode))
		for cat_id: String in cats:
			var is_act: bool = (_active_category == cat_id)
			var cb: Button = UITheme.make_secondary_button(_cat_display_name(cat_id), Vector2(56.0, 26.0))
			cb.icon = null
			if is_act:
				_apply_glass_button_state(cb, GLASS_ACTIVE_TEAL, RIM_AQUA_BRIGHT, GLASS_ACTIVE_TEAL_HOVER, PEARL_WHITE, GLASS_ACTIVE_TEAL_HOVER, PEARL_WHITE, 12, 1, 8, 2, PEARL_WHITE, 11)
			else:
				_apply_glass_button_state(cb, GLASS_INACTIVE_BG, RIM_ICE_HAIRLINE, GLASS_INACTIVE_HOVER, RIM_ICE_SOFT, GLASS_TILE_PRESSED, RIM_AQUA_BRIGHT, 12, 1, 8, 2, SLATE_TEXT, 11)
			cb.pressed.connect(func() -> void:
				_active_category = cat_id
				_populate_left_panel()
			)
			_category_row.add_child(cb)

		if _photos == null:
			_photos = PartPhotos.new()
			add_child(_photos)
		var tint: Variant = _dna.get("colors", {})
		_photos.show_parts(_mode, tint as Dictionary if tint is Dictionary else {})
		var parts: Array[Dictionary] = PartCatalog.get_parts_for_mode(_mode)
		for p: Dictionary in parts:
			var pcat: String = str(p.get("category", "detail"))
			if _active_category != "all" and pcat != _active_category:
				continue
			var pid: String = str(p.get("id", ""))
			var unlocked: bool = GameState.unlocked_parts.has(pid) or _return_stage == GameState.Stage.MAIN_MENU
			var b: Button = _make_part_catalog_button(p, unlocked)
			b.pressed.connect(func() -> void:
				_attach_part(pid)
			)
			if unlocked:
				b.button_down.connect(func() -> void:
					var vp_bd: Viewport = get_viewport()
					if vp_bd == null:
						return
					_pending_catalog_part_id = pid
					_pending_catalog_start_pos = vp_bd.get_mouse_position()
				)
				b.gui_input.connect(func(ev: InputEvent) -> void:
					if ev is InputEventMouseMotion or ev is InputEventScreenDrag:
						var vp_gi: Viewport = get_viewport()
						if vp_gi == null or not is_instance_valid(b):
							return
						var pos: Vector2 = vp_gi.get_mouse_position()
						if not _is_finite_vec2(pos):
							return
						if _pending_catalog_part_id == pid and _dragging_catalog_part_id.is_empty():
							if pos.distance_to(_pending_catalog_start_pos) > 12.0 or not b.get_global_rect().has_point(pos):
								_start_catalog_drag(pid)
						if _dragging_catalog_part_id == pid:
							_update_catalog_drag_preview(pos)
				)
				b.button_up.connect(func() -> void:
					var vp_bu: Viewport = get_viewport()
					var rel_pos: Vector2 = vp_bu.get_mouse_position() if vp_bu != null else Vector2.ZERO
					_pending_catalog_part_id = ""
					if _dragging_catalog_part_id == pid:
						if _left_panel != null and is_instance_valid(_left_panel) and vp_bu != null and _left_panel.get_global_rect().has_point(rel_pos):
							_cancel_catalog_drag()
						else:
							_finish_catalog_drag_drop(rel_pos)
				)
			_catalog_flow.add_child(b)

	elif _active_tab == "paint":
		var paint_v: VBoxContainer = VBoxContainer.new()
		paint_v.name = "PaintSections"
		paint_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		paint_v.custom_minimum_size = Vector2(236.0, 0.0)
		paint_v.add_theme_constant_override("separation", 10)
		_catalog_flow.add_child(paint_v)

		var pat_sec: VBoxContainer = VBoxContainer.new()
		pat_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pat_sec.add_theme_constant_override("separation", 5)
		paint_v.add_child(pat_sec)

		var pat_row: HBoxContainer = HBoxContainer.new()
		pat_row.name = "PaintSectionHeader_pattern"
		pat_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pat_row.add_theme_constant_override("separation", 6)
		pat_sec.add_child(pat_row)

		var pat_ic_tex: Texture2D = AssetLib.icon("star", 14)
		if pat_ic_tex != null:
			var pat_ic: TextureRect = TextureRect.new()
			pat_ic.name = "PaintSectionIcon"
			pat_ic.texture = pat_ic_tex
			pat_ic.custom_minimum_size = Vector2(14.0, 14.0)
			pat_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pat_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pat_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pat_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pat_row.add_child(pat_ic)

		var pat_hdr: Label = Label.new()
		pat_hdr.text = "Muster"
		pat_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pat_hdr.add_theme_font_override("font", UITheme.get_display_font(650))
		pat_hdr.add_theme_font_size_override("font_size", 13)
		pat_hdr.add_theme_color_override("font_color", PEARL_WHITE)
		pat_row.add_child(pat_hdr)

		var cols_var: Variant = _dna.get("colors", {})
		var own: Dictionary = cols_var as Dictionary if cols_var is Dictionary else {}
		if _coat_photos == null:
			_coat_photos = CreaturePhotos.new()
			add_child(_coat_photos)
		var coats: Array[Dictionary] = []
		for pi: int in range(CreatureDNA.PATTERNS.size()):
			var coat: Dictionary = own.duplicate()
			coat["pattern"] = pi
			coats.append(coat)
		for look: Array in READY_LOOKS:
			coats.append({"base": look[1], "coat": look[2], "detail": look[3], "pattern": look[4]})
		var sitter: Dictionary = _dna.duplicate()
		sitter["mode"] = _mode
		_coat_photos.show_coats(sitter, coats)

		var pat_grid: GridContainer = _make_coat_grid("PatternGrid")
		pat_sec.add_child(pat_grid)
		for pi: int in range(CreatureDNA.PATTERNS.size()):
			pat_grid.add_child(_make_coat_card(CreatureDNA.PATTERNS[pi], pi, coats[pi], pi == int(own.get("pattern", 1))))

		var look_hdr: Label = pat_hdr.duplicate() as Label
		look_hdr.text = "Fertige Looks"
		pat_sec.add_child(look_hdr)
		var look_grid: GridContainer = _make_coat_grid("LookGrid")
		pat_sec.add_child(look_grid)
		for li: int in range(READY_LOOKS.size()):
			var slot: int = CreatureDNA.PATTERNS.size() + li
			look_grid.add_child(_make_coat_card(READY_LOOKS[li][0], slot, coats[slot], coats[slot] == own))

		var swatches: Array[String] = [
			"#2ed9b8", "#f77f54", "#ffe680", "#44a6ff",
			"#ff5d73", "#9b6bff", "#69db7c", "#ffffff",
			"#2b2d42", "#e09f3e", "#38b000", "#ff006e",
		]
		var cols_dict: Dictionary = cols_var as Dictionary if cols_var is Dictionary else {}
		for slot_info: Array in [["Hauptfarbe", "base"], ["Musterfarbe", "coat"], ["Bauchfarbe", "detail"]]:
			var slot_key: String = str(slot_info[1])
			var slot_sec: VBoxContainer = VBoxContainer.new()
			slot_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slot_sec.add_theme_constant_override("separation", 5)
			paint_v.add_child(slot_sec)

			var cur_hex: String = str(cols_dict.get(slot_key, "")).strip_edges().to_lower()
			var sl_row: HBoxContainer = HBoxContainer.new()
			sl_row.name = "PaintSectionHeader_" + slot_key
			sl_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sl_row.add_theme_constant_override("separation", 6)
			slot_sec.add_child(sl_row)

			var sl_ic_tex: Texture2D = AssetLib.icon("paint", 14)
			if sl_ic_tex != null:
				var sl_ic: TextureRect = TextureRect.new()
				sl_ic.name = "PaintSectionIcon"
				sl_ic.texture = sl_ic_tex
				sl_ic.custom_minimum_size = Vector2(14.0, 14.0)
				sl_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				sl_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				sl_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sl_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				sl_row.add_child(sl_ic)

			var sl_lbl: Label = Label.new()
			sl_lbl.text = str(slot_info[0])
			sl_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sl_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
			sl_lbl.add_theme_font_size_override("font_size", 13)
			sl_lbl.add_theme_color_override("font_color", PEARL_WHITE)
			sl_row.add_child(sl_lbl)

			var chip_col: Color = Color.from_string(cur_hex, Color(0.18, 0.85, 0.72)) if not cur_hex.is_empty() else Color(0.18, 0.85, 0.72)
			var color_chip: PanelContainer = PanelContainer.new()
			color_chip.name = "ActiveColorChip_" + slot_key
			color_chip.custom_minimum_size = Vector2(14.0, 14.0)
			color_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			color_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var chip_sb: StyleBoxFlat = StyleBoxFlat.new()
			chip_sb.bg_color = chip_col
			chip_sb.border_color = Color(0.92, 0.99, 1.0, 0.72)
			chip_sb.set_border_width_all(1)
			chip_sb.set_corner_radius_all(5)
			chip_sb.anti_aliasing = true
			color_chip.add_theme_stylebox_override("panel", chip_sb)
			sl_row.add_child(color_chip)

			var sw_grid: GridContainer = GridContainer.new()
			sw_grid.name = "SwatchGrid_" + slot_key
			sw_grid.columns = 6
			sw_grid.add_theme_constant_override("h_separation", 6)
			sw_grid.add_theme_constant_override("v_separation", 6)
			slot_sec.add_child(sw_grid)
			for hex: String in swatches:
				var is_act: bool = (cur_hex == hex.to_lower())
				var sb: Button = _make_swatch_btn(hex, 34.0, is_act)
				sb.pressed.connect(func() -> void:
					_push_undo()
					if not (_dna.get("colors") is Dictionary):
						_dna["colors"] = {}
					(_dna["colors"] as Dictionary)[slot_key] = hex
					AudioSynth.play_click()
					_populate_left_panel()
					_rebuild_actor()
				)
				sw_grid.add_child(sb)

	else:
		var st: Dictionary = CreatureDNA.compute_stats(_dna)
		var info_lbl: Label = Label.new()
		info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_lbl.custom_minimum_size = Vector2(220.0, 120.0)
		info_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		info_lbl.add_theme_font_size_override("font_size", 12)
		info_lbl.add_theme_color_override("font_color", PEARL_WHITE)
		info_lbl.text = (
			"Modus: %s\nKatalogteile: %d\nErnährung: %s\nGesundheit: %d\nTempo: %d  ·  Gleiten: %d\n" +
			"Kampf: %d (Biss %d, Schlag %d, Sturm %d, Gift %d)\n" +
			"Sozial: %d (Gesang %d, Tanz %d, Charme %d, Pose %d)\n" +
			"Wirtschaft: %d  ·  Beine: %d"
		) % [
			_mode_display_title(), PartCatalog.get_part_count(), _diet_display_name(str(st.get("diet", "omnivore"))), int(st.get("health", 0)), int(st.get("speed", 0)), int(st.get("glide", 0)),
			int(st.get("combat_power", 0)), int(st.get("bite", 0)), int(st.get("strike", 0)), int(st.get("charge", 0)), int(st.get("spit", 0)),
			int(st.get("social_power", 0)), int(st.get("sing", 0)), int(st.get("dance", 0)), int(st.get("charm", 0)), int(st.get("pose", 0)),
			int(st.get("economic_power", 0)), int(st.get("leg_count", 0)),
		]
		_catalog_flow.add_child(info_lbl)


func _make_swatch_btn(hex: String, btn_size: float = 34.0, is_active: bool = false) -> Button:
	var sb: Button = Button.new()
	sb.custom_minimum_size = Vector2(btn_size, btn_size)
	var col: Color = Color.from_string(hex, Color.WHITE)
	var st: StyleBoxFlat = _make_glass_style(col, Color(0.82, 0.96, 1.0, 0.55), 10, 1, 2, 0, 0, 4)
	var st_hi: StyleBoxFlat = _make_glass_style(col, RIM_AQUA_BRIGHT, 10, 2, 2, 0, 0, 6)
	st_hi.shadow_color = Color(0.36, 0.95, 0.88, 0.45)
	st_hi.shadow_size = 6
	sb.add_theme_stylebox_override("normal", st_hi if is_active else st)
	sb.add_theme_stylebox_override("hover", st_hi)
	sb.add_theme_stylebox_override("pressed", st_hi)
	sb.add_theme_stylebox_override("focus", st_hi)
	return sb


func _attach_part(part_id: String, custom_pos: Variant = null) -> void:
	_cancel_catalog_drag()
	var info: Dictionary = PartCatalog.get_part(part_id)
	if info.is_empty():
		return
	var spine_nodes: Array = _dna.get("spine_nodes", [])
	if spine_nodes.is_empty():
		return
	var cost: int = maxi(0, int(info.get("dna_cost", 10)))
	if _return_stage != GameState.Stage.MAIN_MENU:
		if cost > 0 and not GameState.spend_dna(cost):
			AudioSynth.play_bite()
			return

	_push_undo()

	var cat: String = str(info.get("category", "detail"))
	var head_pos: Vector3 = CreatureDNA._to_vec3(spine_nodes[0].get("pos", [0.0, 0.8, 0.7]))
	var mid_pos: Vector3 = CreatureDNA._to_vec3(spine_nodes[spine_nodes.size() / 2].get("pos", [0.0, 0.8, 0.0]))
	var tail_pos: Vector3 = CreatureDNA._to_vec3(spine_nodes[spine_nodes.size() - 1].get("pos", [0.0, 0.7, -0.7]))

	var target_pt: Vector3 = mid_pos + Vector3(0.45, 0.0 if _mode == "cell" else 0.28, 0.0)
	var mir: bool = _mirror_enabled
	var allow_center: bool = true

	if custom_pos is Vector3 and _is_finite_vec3(custom_pos as Vector3):
		target_pt = custom_pos as Vector3
		if absf(target_pt.x) < CENTERLINE_SNAP_X:
			target_pt.x = 0.0
			mir = false
	else:
		match cat:
			"mouth", "cockpit":
				target_pt = head_pos + Vector3(0.0, 0.02, 0.65)
				mir = false
			"eye":
				target_pt = head_pos + Vector3(0.32, 0.14 if _mode == "cell" else 0.30, 0.30)
			"leg", "wheel":
				target_pt = mid_pos + Vector3(0.46, 0.0 if _mode == "cell" else -0.32, 0.0)
			"arm", "wing", "limb":
				target_pt = mid_pos + Vector3(0.55, 0.0 if _mode == "cell" else 0.18, 0.15)
			"engine", "utility":
				target_pt = tail_pos + Vector3(0.0, 0.0, -0.60)
				mir = false
			"building":
				target_pt = mid_pos + Vector3(0.0, 0.68, 0.0)
				mir = false
			"weapon", "detail":
				if _mode == "cell":
					target_pt = mid_pos + Vector3(0.55, 0.0, 0.0)
				else:
					target_pt = mid_pos + Vector3(0.0, 0.55, 0.0)
					mir = false

	# Zero Floating Parts Invariant: ALWAYS project onto spine surface & store socket
	var sock: Dictionary = SpineMeshBuilder.project_point_to_surface(spine_nodes, target_pt, _mode)
	var pd: Dictionary = {
		"id": part_id,
		"pos": [0.0, 0.0, 0.0],
		"rot": [0.0, 0.0, 0.0],
		"scale": 1.0,
		"mirrored": mir,
		"spine_t": 0.5,
		"local_dir": [0.0, 1.0, 0.0],
		"embed": 0.045,
	}
	_apply_socket_to_part_dict(pd, sock, mir, allow_center)

	var parts: Array = _dna.get("parts", [])
	if not _dna.has("parts"):
		_dna["parts"] = parts
	parts.append(pd)
	_selected_part_idx = parts.size() - 1
	_selected_spine_idx = -1
	var pd_pos_var: Variant = pd.get("pos", [])
	var snapped_center: bool = (pd_pos_var is Array and not (pd_pos_var as Array).is_empty() and absf(float((pd_pos_var as Array)[0])) < 0.001)
	_play_snap_juice(snapped_center)
	_rebuild_actor()
	_trigger_attach_juice()


func _add_spine_node() -> void:
	_extend_spine_at_end("back")


func _extend_spine_at_end(end_id: String) -> void:
	var spine: Array = _dna.get("spine_nodes", [])
	if spine.is_empty() or spine.size() >= MAX_SPINE_NODES:
		return
	_push_undo()
	if end_id == "front" and spine.size() >= 2:
		var p0: Vector3 = CreatureDNA._to_vec3(spine[0].get("pos", [0.0, 0.8, 0.6]))
		var p1: Vector3 = CreatureDNA._to_vec3(spine[1].get("pos", [0.0, 0.8, 0.0]))
		if not _is_finite_vec3(p0):
			p0 = Vector3(0.0, 0.0 if _mode == "cell" else 0.8, 0.6)
		if not _is_finite_vec3(p1):
			p1 = Vector3(0.0, 0.0 if _mode == "cell" else 0.8, 0.0)
		var dvec_f: Vector3 = p0 - p1
		var step: Vector3 = dvec_f.normalized() * 0.42 if dvec_f.length_squared() > 0.001 else Vector3(0.0, 0.0, 0.42)
		var np: Vector3 = p0 + step
		if _mode == "cell":
			np.y = 0.0
		spine.insert(0, {"pos": [clampf(np.x, -1.75, 1.75), clampf(np.y, 0.0 if _mode == "cell" else 0.22, 1.95), clampf(np.z, -1.75, 1.75)], "radius": 0.30})
		_selected_spine_idx = 0
	else:
		var last: Dictionary = spine[spine.size() - 1]
		var lp: Vector3 = CreatureDNA._to_vec3(last.get("pos", [0.0, 0.8, -0.6]))
		if not _is_finite_vec3(lp):
			lp = Vector3(0.0, 0.0 if _mode == "cell" else 0.8, -0.6)
		var step_b: Vector3 = Vector3(0.0, 0.0, -0.42)
		if spine.size() >= 2:
			var prev: Vector3 = CreatureDNA._to_vec3(spine[spine.size() - 2].get("pos", [0.0, 0.8, 0.0]))
			if _is_finite_vec3(prev):
				var dvec: Vector3 = lp - prev
				if dvec.length_squared() > 0.001:
					step_b = dvec.normalized() * 0.42
		var npb: Vector3 = lp + step_b
		if _mode == "cell":
			npb.y = 0.0
		spine.append({"pos": [clampf(npb.x, -1.75, 1.75), clampf(npb.y, 0.0 if _mode == "cell" else 0.22, 1.95), clampf(npb.z, -1.75, 1.75)], "radius": 0.28})
		_selected_spine_idx = spine.size() - 1
	_selected_part_idx = -1
	SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
	AudioSynth.play_build()
	_rebuild_actor()


func _remove_spine_at_end(end_id: String) -> void:
	var spine: Array = _dna.get("spine_nodes", [])
	if spine.size() <= MIN_SPINE_NODES:
		return
	_push_undo()
	if end_id == "front":
		spine.remove_at(0)
	else:
		spine.remove_at(spine.size() - 1)
	_selected_spine_idx = clampi(_selected_spine_idx, -1, spine.size() - 1)
	SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
	AudioSynth.play_click()
	_rebuild_actor()


func _make_inspector_slider(label_text: String, min_v: float, max_v: float, step_v: float, cur_v: float, fmt: String, on_change: Callable) -> HBoxContainer:
	var wrap: HBoxContainer = HBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 6)

	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(54.0, 0.0)
	lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", SLATE_TEXT)
	wrap.add_child(lbl)

	var sl: HSlider = HSlider.new()
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = clampf(cur_v if is_finite(cur_v) else min_v, min_v, max_v)
	_style_aqua_slider(sl)
	wrap.add_child(sl)

	var val_lbl: Label = Label.new()
	val_lbl.text = fmt % sl.value
	val_lbl.custom_minimum_size = Vector2(36.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	val_lbl.add_theme_font_size_override("font_size", 11)
	val_lbl.add_theme_color_override("font_color", AQUA_MINT)
	wrap.add_child(val_lbl)

	sl.drag_started.connect(func() -> void:
		_slider_undo_pushed = false
	)
	sl.value_changed.connect(func(nv: float) -> void:
		if not is_finite(nv):
			return
		var clamped_v: float = clampf(nv, min_v, max_v)
		if not _slider_undo_pushed:
			_push_undo()
			_slider_undo_pushed = true
		if is_instance_valid(val_lbl):
			val_lbl.text = fmt % clamped_v
		on_change.call(clamped_v)
	)
	sl.drag_ended.connect(func(_changed: bool) -> void:
		_slider_undo_pushed = false
	)

	wrap.set_meta("slider", sl)
	wrap.set_meta("val_label", val_lbl)
	return wrap


func _set_stats_header_icon(icon_name: String) -> void:
	if _stats_header_icon == null or not is_instance_valid(_stats_header_icon):
		return
	var tex: Texture2D = AssetLib.icon(icon_name, 20)
	_stats_header_icon.texture = tex
	_stats_header_icon.visible = (tex != null)


func _refresh_stats_and_inspector() -> void:
	_spine_radius_slider = null
	_spine_radius_val_lbl = null

	var budget_txt: String = "∞" if _return_stage == GameState.Stage.MAIN_MENU else str(maxi(0, GameState.dna_points))
	if not _dna_chip.is_empty():
		GloopHUD.update_stat_chip(_dna_chip, "%s" % budget_txt, CHAMPAGNE_GOLD)
		if _dna_label != null and is_instance_valid(_dna_label):
			_dna_label.add_theme_color_override("font_color", CHAMPAGNE_GOLD)
	elif _dna_label != null and is_instance_valid(_dna_label):
		_dna_label.text = budget_txt

	if _inspector_box == null or not is_instance_valid(_inspector_box):
		return
	for c: Node in _inspector_box.get_children():
		if c != _stats_header_row and c != _stats_label and c != _hint_label:
			c.queue_free()

	var st: Dictionary = CreatureDNA.compute_stats(_dna)
	var parts: Array = _dna.get("parts", [])

	if _selected_part_idx >= 0 and _selected_part_idx < parts.size():
		var pd: Dictionary = parts[_selected_part_idx]
		var info: Dictionary = PartCatalog.get_part(str(pd.get("id", "")))
		_set_stats_header_icon(_part_icon_name(str(pd.get("id", "")), str(info.get("category", ""))))
		_stats_label.text = str(info.get("name", "Teil"))
		_stats_label.add_theme_font_override("font", UITheme.get_display_font(650))
		_stats_label.add_theme_color_override("font_color", CHAMPAGNE_GOLD)
		_hint_label.text = "Wegziehen = Löschen"
		_hint_label.visible = true

		var s_row: HBoxContainer = _make_inspector_slider("Größe", 0.35, 2.5, 0.05, float(pd.get("scale", 1.0)), "%.2f", func(nv: float) -> void:
			pd["scale"] = clampf(nv, 0.35, 2.5)
			_sync_actor_in_place()
		)
		_inspector_box.add_child(s_row)

		var yaw_row: HBoxContainer = _make_inspector_slider("Drehen", -PI, PI, 0.05, CreatureDNA._to_vec3(pd.get("rot", [0, 0, 0])).y, "%.1f", func(nv: float) -> void:
			var r: Vector3 = CreatureDNA._to_vec3(pd.get("rot", [0, 0, 0]))
			if not _is_finite_vec3(r):
				r = Vector3.ZERO
			pd["rot"] = [r.x, clampf(nv, -PI, PI), r.z]
			_sync_actor_in_place()
		)
		_inspector_box.add_child(yaw_row)

		var pitch_row: HBoxContainer = _make_inspector_slider("Kippen", -PI, PI, 0.05, CreatureDNA._to_vec3(pd.get("rot", [0, 0, 0])).x, "%.1f", func(nv: float) -> void:
			var r: Vector3 = CreatureDNA._to_vec3(pd.get("rot", [0, 0, 0]))
			if not _is_finite_vec3(r):
				r = Vector3.ZERO
			pd["rot"] = [clampf(nv, -PI, PI), r.y, r.z]
			_sync_actor_in_place()
		)
		_inspector_box.add_child(pitch_row)

		var roll_row: HBoxContainer = _make_inspector_slider("Rollen", -PI, PI, 0.05, CreatureDNA._to_vec3(pd.get("rot", [0, 0, 0])).z, "%.1f", func(nv: float) -> void:
			var r: Vector3 = CreatureDNA._to_vec3(pd.get("rot", [0, 0, 0]))
			if not _is_finite_vec3(r):
				r = Vector3.ZERO
			pd["rot"] = [r.x, r.y, clampf(nv, -PI, PI)]
			_sync_actor_in_place()
		)
		_inspector_box.add_child(roll_row)

		# Compact color swatch row
		var col_row: HFlowContainer = HFlowContainer.new()
		col_row.add_theme_constant_override("h_separation", 4)
		col_row.add_theme_constant_override("v_separation", 4)
		_inspector_box.add_child(col_row)

		var auto_col: Button = UITheme.make_secondary_button("Auto", Vector2(66.0, 28.0), "paint")
		auto_col.add_theme_constant_override("icon_max_width", 14)
		auto_col.add_theme_constant_override("h_separation", 4)
		_apply_glass_button_state(auto_col, GLASS_INACTIVE_BG, RIM_ICE_HAIRLINE, GLASS_INACTIVE_HOVER, RIM_AQUA_BRIGHT, GLASS_TILE_PRESSED, RIM_AQUA_BRIGHT, 10, 1, 8, 2, PEARL_WHITE, 10)
		auto_col.pressed.connect(func() -> void:
			_push_undo()
			pd.erase("color")
			_rebuild_actor()
		)
		col_row.add_child(auto_col)

		for phex: String in ["#ff5d73", "#ffe680", "#2ed9b8", "#44a6ff", "#9b6bff", "#f77f54", "#ffffff", "#2b2d42"]:
			var psb: Button = _make_swatch_btn(phex, 26.0)
			psb.pressed.connect(func() -> void:
				_push_undo()
				pd["color"] = phex
				AudioSynth.play_click()
				_rebuild_actor()
			)
			col_row.add_child(psb)

		# Action row: Mirror toggle + Muted coral-rose delete orb
		var act_row: HBoxContainer = HBoxContainer.new()
		act_row.add_theme_constant_override("separation", 8)
		act_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_inspector_box.add_child(act_row)

		var is_mir: bool = bool(pd.get("mirrored", false))
		var mir_btn: Button = UITheme.make_secondary_button("Spiegeln: " + ("AN" if is_mir else "AUS"), Vector2(138.0, 34.0), "mirror")
		mir_btn.add_theme_constant_override("icon_max_width", 16)
		mir_btn.add_theme_constant_override("h_separation", 5)
		if is_mir:
			_apply_glass_button_state(mir_btn, GLASS_ACTIVE_TEAL, RIM_AQUA_BRIGHT, GLASS_ACTIVE_TEAL_HOVER, PEARL_WHITE, GLASS_ACTIVE_TEAL_HOVER, PEARL_WHITE, 14, 1, 10, 4, PEARL_WHITE, 12)
		else:
			_apply_glass_button_state(mir_btn, GLASS_INACTIVE_BG, RIM_ICE_HAIRLINE, GLASS_INACTIVE_HOVER, RIM_ICE_SOFT, GLASS_TILE_PRESSED, RIM_AQUA_BRIGHT, 14, 1, 10, 4, SLATE_TEXT, 12)
		mir_btn.pressed.connect(func() -> void:
			_push_undo()
			pd["mirrored"] = not bool(pd.get("mirrored", false))
			_flash_symmetry_plane(0.45)
			_rebuild_actor()
		)
		act_row.add_child(mir_btn)

		var del_orb: Button = UITheme.make_action_orb("close", "Löschen", ORB_RIM_CORAL, 40.0)
		_style_ocean_orb(del_orb, GLASS_CORAL_BG, ORB_RIM_CORAL, Color(1.0, 0.84, 0.86))
		del_orb.tooltip_text = "Teil entfernen"
		del_orb.pressed.connect(func() -> void:
			var vp_del: Viewport = get_viewport()
			var sc_pos: Vector2 = vp_del.get_visible_rect().size * 0.5 if vp_del != null else Vector2.ZERO
			if _cam != null and is_instance_valid(_cam):
				var p_pos_d: Vector3 = CreatureDNA._to_vec3(pd.get("pos", [0.0, 0.8, 0.0]))
				if _is_finite_vec3(p_pos_d):
					sc_pos = _cam.unproject_position(p_pos_d)
			_delete_part_with_refund(_selected_part_idx, sc_pos)
		)
		act_row.add_child(del_orb)
		return

	if _selected_spine_idx >= 0:
		var spine: Array = _dna.get("spine_nodes", [])
		if _selected_spine_idx < spine.size():
			var sn: Dictionary = spine[_selected_spine_idx]
			_set_stats_header_icon("dna")
			_stats_label.text = "Wirbel #%d" % (_selected_spine_idx + 1)
			_stats_label.add_theme_font_override("font", UITheme.get_display_font(650))
			_stats_label.add_theme_color_override("font_color", AQUA_MINT)
			_hint_label.text = "Ziehen = Form · Rad = Dicke"
			_hint_label.visible = true

			var d_row: HBoxContainer = _make_inspector_slider("Dicke", MIN_SPINE_RADIUS, MAX_SPINE_RADIUS, 0.02, float(sn.get("radius", 0.4)), "%.2f", func(nv: float) -> void:
				sn["radius"] = clampf(nv, MIN_SPINE_RADIUS, MAX_SPINE_RADIUS)
				SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
				_sync_actor_in_place()
			)
			_spine_radius_slider = d_row.get_meta("slider") as HSlider
			_spine_radius_val_lbl = d_row.get_meta("val_label") as Label
			_inspector_box.add_child(d_row)

			var sp_acts: HFlowContainer = HFlowContainer.new()
			sp_acts.add_theme_constant_override("h_separation", 6)
			sp_acts.add_theme_constant_override("v_separation", 6)
			_inspector_box.add_child(sp_acts)

			var add_sp: Button = UITheme.make_primary_button("+ Wirbel", Vector2(102.0, 32.0), "dna")
			add_sp.add_theme_constant_override("icon_max_width", 16)
			add_sp.add_theme_constant_override("h_separation", 5)
			_apply_glass_button_state(add_sp, GLASS_ACTIVE_TEAL, RIM_AQUA_BRIGHT, GLASS_ACTIVE_TEAL_HOVER, PEARL_WHITE, GLASS_ACTIVE_TEAL_HOVER, PEARL_WHITE, 12, 1, 10, 3, PEARL_WHITE, 11)
			add_sp.disabled = spine.size() >= MAX_SPINE_NODES
			add_sp.pressed.connect(_add_spine_node)
			sp_acts.add_child(add_sp)

			if spine.size() > MIN_SPINE_NODES:
				var del_sp: Button = UITheme.make_danger_button("Entfernen", Vector2(104.0, 32.0), "close")
				del_sp.add_theme_constant_override("icon_max_width", 14)
				del_sp.add_theme_constant_override("h_separation", 5)
				_apply_glass_button_state(del_sp, GLASS_CORAL_BG, ORB_RIM_CORAL, GLASS_CORAL_HOVER, Color(1.0, 0.68, 0.72, 0.96), GLASS_CORAL_HOVER, PEARL_WHITE, 12, 1, 10, 3, Color(1.0, 0.88, 0.90), 11)
				del_sp.pressed.connect(func() -> void:
					var cur_spine: Array = _dna.get("spine_nodes", [])
					if _selected_spine_idx < 0 or _selected_spine_idx >= cur_spine.size() or cur_spine.size() <= MIN_SPINE_NODES:
						return
					_push_undo()
					cur_spine.remove_at(_selected_spine_idx)
					_selected_spine_idx = -1
					SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
					AudioSynth.play_click()
					_rebuild_actor()
				)
				sp_acts.add_child(del_sp)
			return

	# Default: Harmonious aqua-cyan stat preview bars
	var mode_title: String = _mode_display_title()
	var diet_raw: String = str(st.get("diet", "omnivore"))
	var hdr_ic: String = "dna"
	match _mode:
		"cell":
			hdr_ic = "dna"
		"creature":
			hdr_ic = "leaf" if diet_raw == "herbivore" else ("meat" if diet_raw == "carnivore" else "dna")
		"outfit":
			hdr_ic = "tribe"
		"vehicle":
			hdr_ic = "vehicle"
		"building":
			hdr_ic = "city"
		"spaceship":
			hdr_ic = "ufo"
	_set_stats_header_icon(hdr_ic)
	if _mode == "cell" or _mode == "creature" or _mode == "outfit":
		var diet_de: String = _diet_display_name(diet_raw)
		_stats_label.text = "%s · %s" % [mode_title, diet_de]
	else:
		_stats_label.text = mode_title
	_stats_label.add_theme_font_override("font", UITheme.get_display_font(650))
	_stats_label.add_theme_color_override("font_color", PEARL_WHITE)
	_hint_label.visible = false

	var spd_val: int = int(roundf(float(st.get("speed", 2))))
	var swim_val: int = int(roundf(float(st.get("swim_speed", spd_val))))
	var jump_val: int = int(roundf(float(st.get("jump_power", int(st.get("glide", 0)) + int(st.get("leg_count", 0))))))
	var combat_val: int = int(roundf(float(st.get("combat_power", 1))))
	var thorns_val: int = int(roundf(float(st.get("thorns_damage", 0))))
	var sense_val: int = int(roundf(float(st.get("sense_radius", int(st.get("vision_tier", 1)) * 6))))
	var vision_tier: int = int(st.get("vision_tier", 1))
	var social_val: int = int(roundf(float(st.get("social_power", 1))))

	var stat_specs: Array[Array] = [
		["boost", "Tempo", spd_val, 15, Color(0.24, 0.90, 0.86, 1.0), str(spd_val)],
	]
	if _mode == "cell":
		stat_specs.append(["wing", "Schwimmen", swim_val, 16, Color(0.28, 0.84, 0.95, 1.0), str(swim_val)])
	elif not (_mode in ["vehicle", "building", "spaceship"]):
		stat_specs.append(["wing", "Sprung", jump_val, 16, Color(0.28, 0.86, 0.84, 1.0), str(jump_val)])
	stat_specs.append(["combat", "Kampf", combat_val, 25, Color(0.32, 0.74, 0.94, 1.0), str(combat_val)])
	if thorns_val > 0:
		stat_specs.append(["shield", "Dornen", thorns_val, 12, Color(0.42, 0.80, 0.90, 1.0), str(thorns_val)])
	var sense_txt: String = "T%d" % vision_tier if vision_tier > 0 else str(sense_val)
	stat_specs.append(["radar", "Sinne", sense_val, 30, Color(0.50, 0.86, 0.96, 1.0), sense_txt])
	stat_specs.append(["charm", "Sozial", social_val, 25, Color(0.44, 0.92, 0.82, 1.0), str(social_val)])

	for sp: Array in stat_specs:
		var bar_col: Color = sp[4] as Color
		var s_hb: HBoxContainer = HBoxContainer.new()
		s_hb.add_theme_constant_override("separation", 5)
		var ic_tex: Texture2D = AssetLib.icon(str(sp[0]), 16)
		if ic_tex != null:
			var ic_rect: TextureRect = TextureRect.new()
			ic_rect.texture = ic_tex
			ic_rect.custom_minimum_size = Vector2(16.0, 16.0)
			ic_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic_rect.modulate = bar_col
			ic_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			s_hb.add_child(ic_rect)
		var s_lbl: Label = Label.new()
		s_lbl.text = str(sp[1])
		s_lbl.custom_minimum_size = Vector2(72.0, 0.0)
		s_lbl.clip_text = true
		s_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		s_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		s_lbl.add_theme_font_size_override("font_size", 11)
		s_lbl.add_theme_color_override("font_color", PEARL_WHITE)
		s_hb.add_child(s_lbl)
		var bar: ProgressBar = ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0.0, 8.0)
		bar.max_value = float(sp[3])
		bar.value = clampf(float(sp[2]), 0.0, float(sp[3]))
		bar.show_percentage = false
		var b_bg: StyleBoxFlat = StyleBoxFlat.new()
		b_bg.bg_color = Color(0.024, 0.088, 0.106, 0.90)
		b_bg.border_color = Color(0.45, 0.80, 0.96, 0.18)
		b_bg.set_border_width_all(1)
		b_bg.set_corner_radius_all(4)
		var b_fill: StyleBoxFlat = StyleBoxFlat.new()
		b_fill.bg_color = bar_col
		b_fill.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", b_bg)
		bar.add_theme_stylebox_override("fill", b_fill)
		s_hb.add_child(bar)
		var v_lbl: Label = Label.new()
		v_lbl.text = str(sp[5])
		v_lbl.custom_minimum_size = Vector2(24.0, 0.0)
		v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		v_lbl.add_theme_font_size_override("font_size", 11)
		v_lbl.add_theme_color_override("font_color", bar_col)
		s_hb.add_child(v_lbl)
		_inspector_box.add_child(s_hb)

	var parts_arr_v: Variant = _dna.get("parts", [])
	var parts_cnt: int = (parts_arr_v as Array).size() if parts_arr_v is Array else 0
	var spine_arr_v: Variant = _dna.get("spine", [])
	var spine_cnt: int = (spine_arr_v as Array).size() if spine_arr_v is Array else 0
	var dna_cost_val: int = int(roundf(float(st.get("dna_cost", 0))))
	var comp_pct: int = int(clampf(roundf((float(parts_cnt) * 4.5 + float(spine_cnt) * 3.0) / 0.85), 5.0, 100.0))

	var sum_div: ColorRect = ColorRect.new()
	sum_div.custom_minimum_size = Vector2(0.0, 1.0)
	sum_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sum_div.color = Color(0.36, 0.95, 0.88, 0.22)
	_inspector_box.add_child(sum_div)

	var sum_box: VBoxContainer = VBoxContainer.new()
	sum_box.name = "EditorBuildSummary"
	sum_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_box.add_theme_constant_override("separation", 5)
	_inspector_box.add_child(sum_box)

	var meta_row: HBoxContainer = HBoxContainer.new()
	meta_row.name = "EditorMetaRow"
	meta_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_row.add_theme_constant_override("separation", 6)
	sum_box.add_child(meta_row)

	for chip_spec: Array in [
		["EditorPartsChip", "build", "%d Teile" % parts_cnt, Color(0.46, 0.90, 0.98, 0.42)],
		["EditorDnaCostChip", "dna", "%d DNA" % dna_cost_val, Color(0.36, 0.95, 0.84, 0.42)],
	]:
		var chip: PanelContainer = PanelContainer.new()
		chip.name = str(chip_spec[0])
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.121, 0.145, 0.82), chip_spec[3] as Color, 9, 1)
		c_sb.border_blend = true
		c_sb.corner_detail = 10
		c_sb.anti_aliasing = true
		c_sb.content_margin_left = 6
		c_sb.content_margin_right = 6
		c_sb.content_margin_top = 3
		c_sb.content_margin_bottom = 3
		chip.add_theme_stylebox_override("panel", c_sb)
		var c_hb: HBoxContainer = HBoxContainer.new()
		c_hb.alignment = BoxContainer.ALIGNMENT_CENTER
		c_hb.add_theme_constant_override("separation", 4)
		chip.add_child(c_hb)
		var c_tex: Texture2D = AssetLib.icon(str(chip_spec[1]), 12)
		if c_tex != null:
			var c_ic: TextureRect = TextureRect.new()
			c_ic.texture = c_tex
			c_ic.custom_minimum_size = Vector2(12.0, 12.0)
			c_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			c_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			c_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			c_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c_hb.add_child(c_ic)
		var c_lbl: Label = Label.new()
		c_lbl.name = "Label"
		c_lbl.text = str(chip_spec[2])
		c_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		c_lbl.add_theme_font_size_override("font_size", 10)
		c_lbl.add_theme_color_override("font_color", PEARL_WHITE)
		c_hb.add_child(c_lbl)
		meta_row.add_child(chip)

	var comp_hdr: HBoxContainer = HBoxContainer.new()
	comp_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_box.add_child(comp_hdr)
	var comp_title: Label = Label.new()
	comp_title.text = "Komplexität"
	comp_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	comp_title.add_theme_font_override("font", UITheme.get_ui_font(700))
	comp_title.add_theme_font_size_override("font_size", 10)
	comp_title.add_theme_color_override("font_color", Color(0.76, 0.92, 0.98, 0.90))
	comp_hdr.add_child(comp_title)
	var comp_col: Color = Color(0.95, 0.42, 0.42) if comp_pct >= 90 else (Color(0.96, 0.78, 0.36) if comp_pct >= 70 else Color(0.32, 0.94, 0.84))
	var comp_val_lbl: Label = Label.new()
	comp_val_lbl.name = "ComplexityValueLabel"
	comp_val_lbl.text = "%d%%" % comp_pct
	comp_val_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	comp_val_lbl.add_theme_font_size_override("font_size", 10)
	comp_val_lbl.add_theme_color_override("font_color", comp_col)
	comp_hdr.add_child(comp_val_lbl)

	var comp_bar: ProgressBar = ProgressBar.new()
	comp_bar.name = "ComplexityBar"
	comp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	comp_bar.custom_minimum_size = Vector2(0.0, 7.0)
	comp_bar.max_value = 100.0
	comp_bar.value = float(comp_pct)
	comp_bar.show_percentage = false
	var cb_bg: StyleBoxFlat = StyleBoxFlat.new()
	cb_bg.bg_color = Color(0.024, 0.088, 0.106, 0.90)
	cb_bg.border_color = Color(0.45, 0.80, 0.96, 0.22)
	cb_bg.set_border_width_all(1)
	cb_bg.set_corner_radius_all(4)
	var cb_fill: StyleBoxFlat = StyleBoxFlat.new()
	cb_fill.bg_color = comp_col
	cb_fill.set_corner_radius_all(4)
	comp_bar.add_theme_stylebox_override("background", cb_bg)
	comp_bar.add_theme_stylebox_override("fill", cb_fill)
	sum_box.add_child(comp_bar)

	if not (_mode in ["vehicle", "building", "spaceship"]):
		var quick_sp: Button = UITheme.make_primary_button("+ Wirbel", Vector2(114.0, 32.0), "dna")
		quick_sp.add_theme_constant_override("icon_max_width", 16)
		quick_sp.add_theme_constant_override("h_separation", 5)
		_apply_glass_button_state(quick_sp, GLASS_ACTIVE_TEAL, RIM_AQUA_BRIGHT, GLASS_ACTIVE_TEAL_HOVER, PEARL_WHITE, GLASS_ACTIVE_TEAL_HOVER, PEARL_WHITE, 14, 1, 12, 4, PEARL_WHITE, 12)
		quick_sp.pressed.connect(_add_spine_node)
		_inspector_box.add_child(quick_sp)


func _toggle_test_drive() -> void:
	_cancel_3d_drag()
	_test_drive = not _test_drive
	_update_top_pill_highlights()
	if _test_emote_margin != null and is_instance_valid(_test_emote_margin):
		_test_emote_margin.visible = _test_drive
	if _test_emote_bar != null and is_instance_valid(_test_emote_bar):
		_test_emote_bar.visible = _test_drive
	_test_pos = Vector3.ZERO
	_test_y = 0.0
	_test_jump_vel = 0.0
	_test_gliding = false
	_has_test_target = false
	if _target_ring != null and is_instance_valid(_target_ring):
		_target_ring.visible = false
	if _actor != null and is_instance_valid(_actor):
		_actor.position = Vector3.ZERO
	_apply_drawer_visibility()
	_rebuild_handles()


func _on_save_and_exit() -> void:
	if _name_edit != null and not _name_edit.text.strip_edges().is_empty():
		_dna["name"] = _name_edit.text.strip_edges()
		if _mode == "cell" or _mode == "creature":
			GameState.species_name = str(_dna["name"])
	SpineMeshBuilder.rebind_all_parts_to_spine(_dna)
	GameState.set_dna_for_mode(_mode, _dna)
	if _mode == "creature" or _mode == "cell" or _mode == "outfit":
		var pollen_mgr: Node = get_node_or_null("/root/PollenManager")
		if pollen_mgr != null and pollen_mgr.has_method("publish_local_pollen"):
			pollen_mgr.call("publish_local_pollen", _dna, "@Du", str(_dna.get("name", GameState.species_name)))
	SaveManager.save_game(0)
	_dirty = false
	if _save_btn != null:
		UITheme.set_orb_pulse(_save_btn, false)
	AudioSynth.play_evolve()
	GameState.go_to_stage(_return_stage)


func _resize_orb_button(btn: Button, d: float) -> void:
	if btn == null:
		return
	btn.custom_minimum_size = Vector2(d, d)
	btn.size = Vector2(d, d)
	btn.pivot_offset = Vector2(d * 0.5, d * 0.5)
	var gloss: Panel = btn.get_node_or_null("TopGloss") as Panel
	if gloss != null:
		var inset: float = d * 0.17
		gloss.offset_left = inset
		gloss.offset_right = -inset
		gloss.offset_bottom = 4.0 + d * 0.30


func _on_layout_changed(info: Dictionary) -> void:
	if _root_margin == null or _layout_box == null:
		return
	var is_port: bool = bool(info.get("is_portrait", false))
	var is_tab: bool = bool(info.get("is_tablet", false))
	var is_narrow: bool = bool(info.get("is_narrow_phone", LayoutManager.is_narrow_phone()))
	var vp: Vector2 = info.get("viewport_size", LayoutManager.viewport_size)
	var is_short_land: bool = (not is_port) and vp.y < 520.0

	LayoutManager.apply_safe_margins(_root_margin, 5 if is_short_land else (8 if is_narrow else 10))
	if _outer_vbox != null:
		_outer_vbox.add_theme_constant_override("separation", 4 if is_short_land else 6)
	if _top_margin != null:
		_top_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
		_top_margin.add_theme_constant_override("margin_bottom", 2 if is_port else 18)
	if _top_row != null:
		_top_row.add_theme_constant_override("h_separation", 4 if (is_narrow or is_short_land) else 6)
		_top_row.add_theme_constant_override("v_separation", 4 if is_port else 18)
	if _orb_pair_margin != null:
		_orb_pair_margin.add_theme_constant_override("margin_bottom", 18 if is_port else 0)

	var top_orb_d: float = 36.0 if (is_narrow or is_short_land) else 44.0
	_resize_orb_button(_drawer_btn, top_orb_d)
	_resize_orb_button(_inspector_btn, top_orb_d)

	var dock_orb_d: float = 40.0 if (is_narrow or is_short_land) else UITheme.get_orb_diameter(48.0)
	for db: Button in [_undo_btn, _redo_btn, _sym_btn, _rand_btn, _cancel_btn, _save_btn]:
		_resize_orb_button(db, dock_orb_d)
	if _bottom_dock != null:
		_bottom_dock.add_theme_constant_override("separation", 5 if is_narrow else (8 if is_short_land else 10))

	if _name_edit != null:
		_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER if is_port else HORIZONTAL_ALIGNMENT_LEFT
		_name_edit.custom_minimum_size = Vector2(196.0 if is_port else 148.0, 30.0 if is_short_land else 32.0)

	var mode_w: float = 52.0 if (is_narrow or is_short_land) else 74.0
	for mb_v: Variant in _mode_btns.values():
		var mb: Button = mb_v as Button
		if mb != null and is_instance_valid(mb):
			mb.custom_minimum_size = Vector2(mode_w, 28.0)

	if _category_scroll != null:
		_category_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if (is_short_land or is_port) else ScrollContainer.SCROLL_MODE_DISABLED
		_category_scroll.custom_minimum_size = Vector2(0.0, 30.0) if (is_short_land or is_port) else Vector2.ZERO

	if _cam != null:
		_cam.fov = 50.0 if is_port else 44.0

	_layout_box.vertical = is_port
	if is_port:
		var drawer_h: float = 148.0 if is_narrow else 172.0
		if _active_tab == "paint" and vp.y >= 700.0:
			drawer_h = 224.0
		elif vp.y < 820.0:
			drawer_h = minf(drawer_h, 132.0)
		_left_panel.custom_minimum_size = Vector2(0.0, drawer_h)
		_right_panel.custom_minimum_size = Vector2(0.0, minf(drawer_h, 152.0))
		if not _was_portrait_layout and _drawer_open and _inspector_open:
			_inspector_open = false
	elif is_tab:
		_left_panel.custom_minimum_size = Vector2(318.0, 0.0)
		_right_panel.custom_minimum_size = Vector2(246.0, 0.0)
		if _was_portrait_layout:
			_drawer_open = true
			_inspector_open = true
	else:
		var side_l: float = 258.0 if is_short_land else 308.0
		var side_r: float = 210.0 if is_short_land else 232.0
		_left_panel.custom_minimum_size = Vector2(side_l, 0.0)
		_right_panel.custom_minimum_size = Vector2(side_r, 0.0)
		if _was_portrait_layout:
			_drawer_open = true
			_inspector_open = true

	_was_portrait_layout = is_port
	_apply_drawer_visibility()
