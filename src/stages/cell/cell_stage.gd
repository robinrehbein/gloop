extends Node3D

const TRACE_DNA: int = 3
const GameFeel: Script = preload("res://src/visual/game_feel.gd")
const MeshFuse: Script = preload("res://src/visual/mesh_fuse.gd")

## The whole world. Food, rivals and eggs are kept close to the player inside a moving box.
const ARENA_RADIUS: float = CellRegions.RADIUS
## Wide enough that no corner shows at the largest zoom from the arena's edge.
const FLOOR_SIZE: float = 620.0

var _cam: Camera3D
var _player: Node3D
var _traces: Traces = null # Others on the ways they once swam.
var _race: SwimRace = null
var _race_marks: Dictionary = {} # water -> the starting sign that stands in it
var _race_near: int = -1
var _race_btn: Button = null
var _race_asked: Dictionary = {}
var _race_rivals: Dictionary = {} # water -> stored swimmers of other players
var _race_news: Dictionary = {} # water -> who has beaten the own time there
var _swims: Dictionary = {} # water -> own best run and best place
var _player_halo: MeshInstance3D = null
var _vfx: CellVFX
var _player_vel: Vector3 = Vector3.ZERO
var _player_hp: float = 100.0
var _player_max_hp: float = 100.0
var _growth_progress: float = 0.0 # 0.0 .. 1.0 -> Landfall
var _growth_level: int = 1
var _guardians_beaten: int = 0
var _safe_timer: float = 0.0
var _layers: CellLayers = null
var _danger_ring_mesh: TorusMesh = null
var _danger_ring_mat: StandardMaterial3D = null
var _resumed: bool = false
var _food_hint_cd: float = 0.0
var _run_closed: bool = false
var _herb_eats: int = 0
var _carn_eats: int = 0
var _boost_cd: float = 0.0
var _special_cd: float = 0.0
var _time: float = 0.0
var _cam_height: float = 13.0
var _cam_fov: float = 68.0
var _stats: Dictionary = {}
var _ur_bonuses: Dictionary = {}
var _swim_speed_mult: float = 1.0
var _dash_cd_mult: float = 1.0
var _vision_tier: int = 0
var _sense_radius: float = 16.0
var _thorns_damage: int = 0
var _dna_mult: float = 1.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Non-forced milestone, Alpha & micro-run state
var _milestone_announced: bool = false
var _alpha_spawn_timer: float = 2.5
var _alpha_alive: bool = false
var _run_elapsed: float = 0.0
var _run_dna_gained: int = 0
var _run_alphas_defeated: int = 0
var _run_sync_accum: float = 0.0
var _radar_refresh_accum: float = 0.0
var _status_fade_timer: float = 0.0
var _ai_spawn_counter: int = 0

# First-drop intro & landfall outro states
var _intro_active: bool = true
var _intro_timer: float = 0.0
var _drop_node: Node3D = null
var _drop_splashed: bool = false
var _landfall_active: bool = false
var _landfall_timer: float = 0.0
var _fade_rect: ColorRect = null

# Ecology & ocean physics
var _foods: Array[Dictionary] = []
var _ai_cells: Array[Dictionary] = []
var _egg_clusters: Array[Dictionary] = []
var _part_drops: Array[Dictionary] = []
var _jellyfish: Array[Dictionary] = []
var _leviathans: Array[Dictionary] = []
var _water: CellWater = null
var _garden: CellGarden = null
var _whirls: Dictionary = {}
var _region: int = -1
var _regions_seen: Array[int] = []
var _box: float = 40.0
var _vent_timer: float = 0.4
## Lean of the swimmer in curves, and the point the camera looks ahead to.
var _bank: float = 0.0
var _lead: Vector3 = Vector3.ZERO
var _cam_zoom: float = 1.0
var _cam_at: Vector3 = Vector3.INF
var _stroke: float = 0.0
## Zoom the player chose with two fingers.
var _pinch: float = 1.0
var _plankton_schools: Array[Dictionary] = []
var _cam_shake_amp: float = 0.0
var _cam_shake_time: float = 0.0
var _player_hurt_popup_cd: float = 0.0
var _player_bite_fx_cd: float = 0.0
var _thorns_fx_cd: float = 0.0
var _player_base_scale: float = 0.82
var _eat_pop: float = 0.0
var _rise: CellRise
var _feast: CellFeast = null
var _food_plant_mat: StandardMaterial3D = null
var _food_meat_mat: StandardMaterial3D = null

# HUD refs
var _canvas: CanvasLayer
var _world_labels_layer: Control
var _root_margin: MarginContainer
var _top_hud_margin: MarginContainer
var _top_bar: HFlowContainer
var _dna_chip: Dictionary = {}
var _diet_chip: Dictionary = {}
var _growth_chip: Dictionary = {}
var _hp_chip: Dictionary = {}
var _run_chip: Dictionary = {}
var _status_pill: PanelContainer
var _status_lbl: Label
var _radar_margin: MarginContainer
var _radar: GloopHUD.RadarMinimap
var _thumb_dock_margin: MarginContainer
var _thumb_dock: Control
var _boost_orb: Button
var _poison_orb: Button
var _shock_orb: Button
var _editor_orb: Button
var _evolve_btn: Button
var _is_narrow: bool = false
var _last_growth_pct: int = -1
var _last_hp_pct: int = -1
var _last_diet_trait: int = -1
var _last_run_sec: int = -1


static func compute_diet_trait(herb_count: int, carn_count: int) -> int:
	var total: int = herb_count + carn_count
	if total <= 0:
		return GameState.TraitColor.BLUE
	var carn_ratio: float = float(carn_count) / float(total)
	if carn_ratio >= 0.65:
		return GameState.TraitColor.RED
	elif carn_ratio <= 0.35:
		return GameState.TraitColor.GREEN
	return GameState.TraitColor.BLUE


static func _safe_norm(v: Vector3, fallback: Vector3 = Vector3.FORWARD) -> Vector3:
	if not v.is_finite() or v.length_squared() < 0.000001:
		return fallback
	return v.normalized()


## Everything is in place; before that nothing may run, see StageBreath.
var built: bool = false


func _ready() -> void:
	_rng.randomize()
	GameState.current_stage = GameState.Stage.CELL
	_milestone_announced = GameState.has_milestone("cell_complete")
	if _milestone_announced:
		_growth_progress = 1.0
	_restore_run()
	_growth_level = CellEcology.level_for(_growth_progress)
	_guardians_beaten = maxi(_guardians_beaten, _growth_level - 1)
	_cam_height = CellEcology.camera_height(_growth_level) + 1.8

	_vfx = CellVFX.new()
	_vfx.name = "CellVFX"
	add_child(_vfx)
	_feast = CellFeast.new()
	add_child(_feast)
	_rise = CellRise.new()
	add_child(_rise)

	await _build_environment()
	if not is_inside_tree():
		return
	_spawn_player()
	await StageBreath.pause()
	if not is_inside_tree():
		return
	await _spawn_initial_soup()
	if not is_inside_tree():
		return
	if _resumed:
		_intro_active = false
		_apply_growth_scale(false)
	else:
		_start_drop_intro()
	_build_ui()
	await StageBreath.pause()
	if not is_inside_tree():
		return
	add_to_group("stage_run")
	GameState.start_micro_run("cell")
	TouchInput.set_gameplay_capture(true)
	TouchInput.pointer_steering = true
	TouchInput.double_tap.connect(_boost)
	TouchInput.pinch_zoom.connect(_on_pinch_zoom)
	AudioSynth.set_ambient_drone(true, 86.0, 0.036)
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_on_layout_changed(LayoutManager.get_layout_info())

	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and swm.has_signal("world_event_received") and not swm.is_connected("world_event_received", _on_world_event):
		swm.connect("world_event_received", _on_world_event)
	_traces = Traces.new()
	_traces.setup("cell", _player, func(_x: float, _z: float) -> float: return 0.0, func(at: Vector2) -> bool: return at.length() < ARENA_RADIUS - 16.0)
	_traces.greeted.connect(_on_trace_greeted)
	add_child(_traces)
	_ask_swim_news()
	built = true


## Growth and eating habits survive a visit to the editor and a saved game.
func store_run() -> void:
	if not built or _run_closed:
		return
	GameState.set_stage_run(GameState.Stage.CELL, {
		"growth": _growth_progress,
		"herb": _herb_eats,
		"carn": _carn_eats,
		"guardians": _guardians_beaten,
		"regions": _regions_seen.duplicate(),
		"swims": _stored_swims(),
	})


func _restore_run() -> void:
	var run: Dictionary = GameState.get_stage_run(GameState.Stage.CELL)
	if run.is_empty():
		return
	_growth_progress = clampf(maxf(_growth_progress, float(run.get("growth", 0.0))), 0.0, 1.0)
	_herb_eats = maxi(0, int(run.get("herb", 0)))
	_carn_eats = maxi(0, int(run.get("carn", 0)))
	_guardians_beaten = clampi(int(run.get("guardians", 0)), 0, CellEcology.LEVELS)
	for kind_v: Variant in run.get("regions", []):
		if int(kind_v) >= 0 and int(kind_v) < CellRegions.NAMES.size() and not _regions_seen.has(int(kind_v)):
			_regions_seen.append(int(kind_v))
	_restore_swims(run.get("swims"))
	_resumed = _growth_progress > 0.0


func _exit_tree() -> void:
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and swm.has_signal("world_event_received") and swm.is_connected("world_event_received", _on_world_event):
		swm.disconnect("world_event_received", _on_world_event)
	for ai: Dictionary in _ai_cells:
		var lbl: Label = ai.get("label", null) as Label
		if lbl != null and is_instance_valid(lbl):
			lbl.queue_free()
		ai["label"] = null
	TouchInput.set_hud_exclusion_rects([])
	TouchInput.set_gameplay_capture(false)
	TouchInput.pointer_steering = false
	AudioSynth.set_ambient_drone(false)


func _build_environment() -> void:
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.025, 0.12, 0.22)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.glow_enabled = true
	env.glow_intensity = 0.20
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.34
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.68, 0.82)
	env.ambient_light_energy = 0.55
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.16
	env.adjustment_brightness = 0.96
	LookKit.apply_environment(env, "cell")
	env_node.environment = env
	add_child(env_node)

	_cam = Camera3D.new()
	_cam.fov = _cam_fov
	add_child(_cam)
	_cam.look_at_from_position(Vector3(0.0, _cam_height, 1.5), Vector3.ZERO)

	# Calibrated warm sunlit key light + deep teal seafloor bounce light
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-68.0, 24.0, 0.0)
	sun.light_color = Color(0.95, 0.92, 0.80)
	LookKit.apply_sun(sun, "cell")
	# The floor lies too deep for shadows to be worth drawing everything twice.
	sun.remove_from_group("gfx_sun")
	sun.shadow_enabled = false
	add_child(sun)

	var bounce_light: DirectionalLight3D = DirectionalLight3D.new()
	bounce_light.rotation_degrees = Vector3(62.0, -145.0, 0.0)
	bounce_light.light_color = Color(0.20, 0.72, 0.86)
	bounce_light.light_energy = 0.28
	add_child(bounce_light)

	# Ocean floor with animated deep bioluminescent teal-sapphire caustics shader
	var floor_mi: MeshInstance3D = MeshInstance3D.new()
	var q: PlaneMesh = PlaneMesh.new()
	q.size = Vector2.ONE * FLOOR_SIZE
	floor_mi.mesh = q
	floor_mi.position = Vector3(0.0, CellGarden.GROUND, 0.0)
	var cmat: ShaderMaterial = ShaderMaterial.new()
	cmat.shader = load("res://src/shaders/cell_deep.gdshader")
	cmat.set_shader_parameter("deep_color", Color(0.02, 0.13, 0.26, 1.0))
	cmat.set_shader_parameter("shallow_color", Color(0.05, 0.32, 0.44, 1.0))
	cmat.set_shader_parameter("caustic_color", Color(0.20, 0.60, 0.70, 1.0))
	cmat.set_shader_parameter("bokeh_color", Color(0.36, 0.74, 0.76, 1.0))
	floor_mi.material_override = cmat
	add_child(floor_mi)

	_layers = CellLayers.new()
	add_child(_layers)
	_layers.setup(env, cmat, sun)
	_layers.set_level(_growth_level, false)
	_layers.set_region(CellRegions.Kind.OPEN, false)

	_water = CellWater.new()
	add_child(_water)
	await _water.setup(_cam, env, cmat)
	if not is_inside_tree():
		return
	_garden = CellGarden.new()
	add_child(_garden)
	await _garden.fill(Vector3.ZERO, 52.0)
	if not is_inside_tree():
		return

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2008
	# Darting Mid-Layer Micro-Plankton Schools (centered, r=0.35, spiral cyan + gold + flagella)
	var school_centers: Array[Vector3] = [
		Vector3(-18.0, -3.2, -14.0),
		Vector3(19.0, -4.1, -12.0),
	]
	for sc_i: int in range(school_centers.size()):
		var center: Vector3 = school_centers[sc_i]
		for mp_j: int in range(7):
			var mp_scale: float = rng.randf_range(0.95, 1.55)
			var mp_node: Node3D = AssetLib.spawn_model("micro_plankton", mp_scale, Color.WHITE)
			if mp_node == null:
				continue
			_polish_micro_plankton_materials(mp_node)
			MeshFuse.fuse_model(mp_node, "plankton")
			var orb_r: float = rng.randf_range(2.2, 6.2)
			var orb_ang: float = float(mp_j) * (TAU / 7.0) + rng.randf_range(-0.3, 0.3)
			var y_off: float = rng.randf_range(-1.1, 1.1)
			mp_node.position = center + Vector3(cos(orb_ang) * orb_r, y_off, sin(orb_ang) * orb_r)
			add_child(mp_node)
			_plankton_schools.append({
				"node": mp_node,
				"center": center,
				"orbit_r": orb_r,
				"angle": orb_ang,
				"orbit_speed": rng.randf_range(0.45, 0.92) * (1.0 if sc_i % 2 == 0 else -1.0),
				"y_base": center.y + y_off,
				"bob_phase": rng.randf_range(0.0, TAU),
				"scale": mp_scale,
			})
			await StageBreath.pause()
			if not is_inside_tree():
				return

	# Graceful Bioluminescent Deep-Sea Jellyfish — jewel-toned translucent layers below ACES threshold
	var jelly_palettes: Array[Dictionary] = [
		{
			"bell": Color(0.08, 0.50, 0.82, 0.40),
			"gonad": Color(0.24, 0.82, 0.96, 0.76),
			"rim": Color(0.18, 0.42, 0.94, 0.58),
			"tentacle": Color(0.16, 0.62, 0.90, 0.42),
		},
		{
			"bell": Color(0.46, 0.22, 0.80, 0.40),
			"gonad": Color(0.86, 0.36, 0.82, 0.76),
			"rim": Color(0.32, 0.34, 0.92, 0.58),
			"tentacle": Color(0.56, 0.30, 0.84, 0.42),
		},
		{
			"bell": Color(0.76, 0.22, 0.52, 0.40),
			"gonad": Color(0.96, 0.48, 0.42, 0.76),
			"rim": Color(0.58, 0.24, 0.74, 0.58),
			"tentacle": Color(0.84, 0.34, 0.58, 0.42),
		},
		{
			"bell": Color(0.08, 0.60, 0.62, 0.40),
			"gonad": Color(0.28, 0.92, 0.74, 0.76),
			"rim": Color(0.14, 0.52, 0.86, 0.58),
			"tentacle": Color(0.18, 0.72, 0.72, 0.42),
		},
	]
	for j_i: int in range(4):
		var base_sc: float = rng.randf_range(1.10, 1.75)
		var jelly_root: Node3D = AssetLib.spawn_model("deep_jellyfish", base_sc)
		if jelly_root == null:
			continue
		var j_palette: Dictionary = jelly_palettes[j_i % jelly_palettes.size()]
		_polish_jellyfish_materials(jelly_root, j_palette)
		MeshFuse.fuse_model(jelly_root, "jelly_%d" % (j_i % jelly_palettes.size()))
		var j_pos: Vector3 = Vector3(
			rng.randf_range(-36.0, 36.0),
			rng.randf_range(-8.4, -4.6),
			rng.randf_range(-34.0, 34.0)
		)
		jelly_root.position = j_pos
		jelly_root.rotation.y = rng.randf_range(0.0, TAU)
		add_child(jelly_root)
		_jellyfish.append({
			"root": jelly_root,
			"base_scale": base_sc,
			"base_y": j_pos.y,
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.55, 1.10),
		})
		await StageBreath.pause()
		if not is_inside_tree():
			return

	# Graceful Translucent Deep-Sea Leviathans (+X forward) on staggered outer lanes framing edges cleanly outside hero center
	var levi_lanes: Array[Dictionary] = [
		{"pos": Vector3(31.0, -11.8, -21.5), "dir": -1.0, "scale": 1.78},
	]
	for lv_i: int in range(levi_lanes.size()):
		var lane: Dictionary = levi_lanes[lv_i]
		var scale_mult: float = float(lane["scale"])
		var levi_root: Node3D = AssetLib.spawn_model("deep_leviathan", scale_mult)
		if levi_root == null:
			continue
		_polish_leviathan_materials(levi_root)
		MeshFuse.fuse_model(levi_root, "leviathan")
		var dir_sign: float = float(lane["dir"])
		var start_pos: Vector3 = lane["pos"] as Vector3
		levi_root.position = start_pos
		levi_root.rotation.y = 0.0 if dir_sign > 0.0 else PI
		add_child(levi_root)
		_leviathans.append({
			"root": levi_root,
			"base_y": start_pos.y,
			"base_z": start_pos.z,
			"dir": dir_sign,
			"speed": rng.randf_range(1.25, 1.85),
			"phase": rng.randf_range(0.0, TAU),
			"scale_mult": scale_mult,
		})
		await StageBreath.pause()
		if not is_inside_tree():
			return


func _polish_leviathan_materials(node: Node) -> void:
	if node == null:
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s_idx: int in range(mi.mesh.get_surface_count()):
				var active_mat: Material = mi.get_surface_override_material(s_idx)
				if active_mat == null:
					active_mat = mi.mesh.surface_get_material(s_idx)
				if active_mat is StandardMaterial3D:
					var smat: StandardMaterial3D = active_mat as StandardMaterial3D
					var dup: StandardMaterial3D = smat.duplicate() as StandardMaterial3D
					dup.albedo_color = Color(
						smat.albedo_color.r * 0.24,
						smat.albedo_color.g * 0.50,
						smat.albedo_color.b * 0.68,
						clampf(smat.albedo_color.a * 0.78, 0.35, 0.85)
					)
					dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					dup.roughness = maxf(smat.roughness, 0.55)
					if dup.emission_enabled:
						dup.emission_energy_multiplier = minf(smat.emission_energy_multiplier, 0.28)
					mi.set_surface_override_material(s_idx, dup)
	for ch: Node in node.get_children():
		_polish_leviathan_materials(ch)


func _polish_micro_plankton_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s_idx: int in range(mi.mesh.get_surface_count()):
				var active_mat: Material = mi.get_surface_override_material(s_idx)
				if active_mat == null:
					active_mat = mi.mesh.surface_get_material(s_idx)
				if active_mat is StandardMaterial3D:
					var smat: StandardMaterial3D = active_mat as StandardMaterial3D
					var m_name: String = smat.resource_name.to_lower()
					if m_name.contains("planktongoldaccent"):
						var dup_g: StandardMaterial3D = smat.duplicate() as StandardMaterial3D
						dup_g.albedo_color = Color(0.98, 0.80, 0.24, 0.92)
						dup_g.emission_enabled = true
						dup_g.emission = Color(0.96, 0.74, 0.22)
						dup_g.emission_energy_multiplier = 0.84
						mi.set_surface_override_material(s_idx, dup_g)
					elif m_name.contains("planktonspiralcore"):
						var dup_c: StandardMaterial3D = smat.duplicate() as StandardMaterial3D
						dup_c.albedo_color = Color(0.18, 0.84, 0.96, 0.78)
						dup_c.emission_enabled = true
						dup_c.emission = Color(0.18, 0.82, 0.94)
						dup_c.emission_energy_multiplier = 0.76
						dup_c.clearcoat = minf(dup_c.clearcoat, 0.35)
						mi.set_surface_override_material(s_idx, dup_c)
					elif m_name.contains("planktonflagella"):
						var dup_f: StandardMaterial3D = smat.duplicate() as StandardMaterial3D
						dup_f.albedo_color = Color(0.34, 0.92, 0.80, 0.62)
						dup_f.emission_enabled = true
						dup_f.emission_energy_multiplier = 0.60
						mi.set_surface_override_material(s_idx, dup_f)
	for child: Node in node.get_children():
		_polish_micro_plankton_materials(child)


func _polish_jellyfish_materials(node: Node, palette: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var bell_col: Color = palette.get("bell", Color(0.08, 0.50, 0.82, 0.40)) as Color
			var gonad_col: Color = palette.get("gonad", Color(0.24, 0.82, 0.96, 0.76)) as Color
			var rim_col: Color = palette.get("rim", Color(0.18, 0.42, 0.94, 0.58)) as Color
			var tent_col: Color = palette.get("tentacle", Color(0.16, 0.62, 0.90, 0.42)) as Color
			for s_idx: int in range(mi.mesh.get_surface_count()):
				var active_mat: Material = mi.get_surface_override_material(s_idx)
				if active_mat == null:
					active_mat = mi.mesh.surface_get_material(s_idx)
				if active_mat is StandardMaterial3D:
					var smat: StandardMaterial3D = active_mat as StandardMaterial3D
					var m_name: String = smat.resource_name.to_lower()
					var dup: StandardMaterial3D = smat.duplicate() as StandardMaterial3D
					dup.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
					dup.clearcoat = minf(dup.clearcoat, 0.28)
					dup.clearcoat_roughness = maxf(dup.clearcoat_roughness, 0.22)
					dup.emission_enabled = true
					if m_name.contains("jellyinnergonad"):
						dup.albedo_color = gonad_col
						dup.emission = Color(gonad_col.r, gonad_col.g, gonad_col.b)
						dup.emission_energy_multiplier = 0.78
						dup.roughness = 0.14
					elif m_name.contains("jellyrimindigo"):
						dup.albedo_color = rim_col
						dup.emission = Color(rim_col.r, rim_col.g, rim_col.b)
						dup.emission_energy_multiplier = 0.62
						dup.roughness = 0.16
						dup.rim_enabled = true
						dup.rim = 0.55
						dup.rim_tint = 0.45
					elif m_name.contains("jellyribbontentacle"):
						dup.albedo_color = tent_col
						dup.emission = Color(tent_col.r, tent_col.g, tent_col.b)
						dup.emission_energy_multiplier = 0.48
						dup.roughness = 0.20
					else:
						dup.albedo_color = bell_col
						dup.emission = Color(bell_col.r, bell_col.g, bell_col.b)
						dup.emission_energy_multiplier = 0.42
						dup.roughness = 0.16
						dup.rim_enabled = true
						dup.rim = 0.62
						dup.rim_tint = 0.52
					mi.set_surface_override_material(s_idx, dup)
	for child: Node in node.get_children():
		_polish_jellyfish_materials(child, palette)


func _make_translucent_mat(albedo: Color, emission: Color, emission_energy: float = 0.6, roughness: float = 0.15, additive: bool = false) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.emission_enabled = not additive
	mat.emission = emission
	mat.emission_energy_multiplier = emission_energy
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	else:
		mat.rim_enabled = true
		mat.rim = 0.65
		mat.rim_tint = 0.5
	return mat


func _sample_ocean_current(pos: Vector3) -> Vector3:
	# Gentle global tidal drift
	var flow: Vector3 = Vector3(sin(_time * 0.35 + pos.z * 0.08) * 0.65, 0.0, cos(_time * 0.28 + pos.x * 0.08) * 0.55)
	var whirl: Dictionary = CellRegions.whirl_at(pos)
	if not whirl.is_empty():
		var diff: Vector3 = pos - (whirl["pos"] as Vector3)
		diff.y = 0.0
		var dist: float = diff.length()
		var rad: float = float(whirl["radius"])
		if dist > 0.25 and dist < rad:
			var tang: Vector3 = Vector3(-diff.z, 0.0, diff.x).normalized() * float(whirl["spin"])
			flow += tang * (1.0 - dist / rad) * float(whirl["strength"])
	return flow


## Moves something that drifted out of the box around the player to the other side of it, so the
## water is never empty and nothing pops up in view.
func _wrapped(pos: Vector3, box: float) -> Vector3:
	var c: Vector3 = _player.position
	var out: Vector3 = pos
	if pos.distance_to(c) > box * 1.6:
		return c + Vector3(_rng.randf_range(-box, box), pos.y, _rng.randf_range(-box, box))
	if absf(pos.x - c.x) > box:
		out.x = c.x - signf(pos.x - c.x) * box * 0.985
		out.z = c.z + _rng.randf_range(-box, box) * 0.95
	elif absf(pos.z - c.z) > box:
		out.z = c.z - signf(pos.z - c.z) * box * 0.985
		out.x = c.x + _rng.randf_range(-box, box) * 0.95
	return out


## Half the box in which everything lives: as before, or a little more than the picture shows.
func _update_box() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16.0, 9.0)
	var wide: float = maxf(1.0, view.x / maxf(1.0, view.y))
	var high: float = _cam.global_position.y if _cam != null else 13.0
	var seen: float = high * tan(deg_to_rad(_cam_fov * 0.5)) * maxf(wide, 1.0)
	_box = maxf(38.0, seen + 6.0)


## A place near the player that the camera does not show.
func _hidden_spot(rng: RandomNumberGenerator) -> Vector3:
	var c: Vector3 = _player.position if _player != null else Vector3.ZERO
	var side: float = 1.0 if rng.randf() < 0.5 else -1.0
	var off: Vector3 = Vector3(side * _box * rng.randf_range(0.80, 0.98), 0.0, rng.randf_range(-_box, _box) * 0.95)
	if rng.randf() < 0.5:
		off = Vector3(off.z, 0.0, off.x)
	return Vector3(c.x + off.x, 0.0, c.z + off.z)


func _update_surroundings(delta: float) -> void:
	_update_box()
	var at: Vector3 = _player.position
	_water.update(delta, at, _player_base_scale, _player_vel.length())
	_garden.follow(at, _cam_height * 1.9 + 24.0)
	_update_traces()
	var here: Vector2i = Vector2i(roundi(at.x / CellRegions.WHIRL_CELL), roundi(at.z / CellRegions.WHIRL_CELL))
	for key: Vector2i in _whirls.keys():
		if maxi(absi(key.x - here.x), absi(key.y - here.y)) > 1:
			if _whirls[key] != null:
				(_whirls[key] as Node).queue_free()
			_whirls.erase(key)
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var key: Vector2i = here + Vector2i(dx, dz)
			if not _whirls.has(key):
				var whirl: Dictionary = CellRegions.whirl_in(key.x, key.y)
				_whirls[key] = null if whirl.is_empty() else _garden.make_whirl(whirl)
			if _whirls[key] != null:
				(_whirls[key] as Node3D).visible = _race == null
	_vent_timer -= delta
	if _vent_timer <= 0.0:
		_vent_timer = 0.16
		if not _garden.mouths.is_empty():
			var mouth: Vector3 = _garden.mouths[_rng.randi_range(0, _garden.mouths.size() - 1)]
			if mouth.distance_to(at) < 34.0:
				_vfx.spawn_rising_bubble(mouth, Color(1.0, 0.72, 0.44, 0.40), _rng.randf_range(0.14, 0.30), _rng.randf_range(2.4, 3.8), 3.4)
	var found: Vector2 = CellRegions.at(at.x, at.z)
	if _race != null:
		return
	if int(found.x) != _region and found.y > 0.25:
		var first: bool = _region < 0
		_region = int(found.x)
		_layers.set_region(_region, not first)
		if not first and not _intro_active:
			_greet_region()
		elif not _regions_seen.has(_region):
			_regions_seen.append(_region)


func _update_traces() -> void:
	_traces.player = _player
	_traces.size = _player_base_scale
	_traces.active = _race == null and not _intro_active and not _landfall_active
	if _traces.active:
		_traces.greet_touching(1.9 * _player_base_scale)


func _on_trace_greeted(who: String, at: Vector3, first: bool) -> void:
	_vfx.spawn_sparkle_burst(at, Color(0.60, 1.0, 0.88), 12, 4.0, 0.8)
	_water.wave(at, 0.9)
	if first:
		AudioSynth.play_sing(1.4)
		_spawn_world_popup(_player.position + Vector3(0.0, 0.8, -1.6 * _player_base_scale), "%s grüßt zurück! +%d DNA" % [who, _grant_dna(TRACE_DNA)], Color(0.62, 1.0, 0.88), 18)


func _greet_region() -> void:
	var title: String = CellRegions.NAMES[_region]
	if _regions_seen.has(_region):
		_set_status("%s. %s" % [title, CellRegions.HINTS[_region]])
		return
	_regions_seen.append(_region)
	var got: int = _grant_dna(8, false)
	AudioSynth.play_dna()
	_spawn_world_popup(_player.position + Vector3(0.0, 1.0, 0.0), "%s entdeckt! +%d DNA" % [title, got], Color(0.62, 1.0, 0.86), 22)
	_set_status("Neu entdeckt: %s. %s" % [title, CellRegions.HINTS[_region]])


func _start_drop_intro() -> void:
	_intro_active = true
	_intro_timer = 0.0
	_drop_splashed = false
	if _player != null:
		_player.visible = false

	_drop_node = Node3D.new()
	var drop: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	drop.mesh = sm
	var drop_mat: ShaderMaterial = ShaderMaterial.new()
	drop_mat.shader = load("res://src/shaders/gloop_menu_droplet.gdshader") as Shader
	drop.material_override = drop_mat
	drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drop_node.add_child(drop)

	_drop_node.position = Vector3(-9.0, 16.0, -7.0)
	# The tip trails behind the fall.
	_drop_node.quaternion = Quaternion(Vector3.UP, _drop_node.position.normalized())
	add_child(_drop_node)


func _spawn_player() -> void:
	if _player != null:
		_player.queue_free()
		_player_halo = null
	var cell_dna: Dictionary = GameState.active_cell_dna if not GameState.active_cell_dna.is_empty() else GameState.active_creature_dna
	_player = PartMeshFactory.build_creature_actor(cell_dna)
	MeshFuse.fuse_creature(_player)
	_player.position = Vector3.ZERO
	_player_halo = _create_hero_halo_disc()
	_player.add_child(_player_halo)
	add_child(_player)
	_recompute_player_stats(true)
	_eat_pop = 0.0
	_apply_growth_scale(false)


func _create_hero_halo_disc() -> MeshInstance3D:
	var halo: MeshInstance3D = MeshInstance3D.new()
	halo.name = "HeroHaloDisc"
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(3.6, 3.6)
	halo.mesh = pm
	halo.position = Vector3(0.0, -0.35, 0.0)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 0.70, 1.0])
	grad.colors = PackedColorArray([
		Color(0.0, 0.05, 0.10, 0.62),
		Color(0.0, 0.06, 0.12, 0.50),
		Color(0.0, 0.08, 0.14, 0.14),
		Color(0.0, 0.10, 0.16, 0.0),
	])
	var gtex: GradientTexture2D = GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	gtex.width = 128
	gtex.height = 128

	# Darker water right below the cell lifts it off every background.
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = -1
	mat.albedo_texture = gtex
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	halo.material_override = mat

	var cell_ring_mesh: TorusMesh = TorusMesh.new()
	cell_ring_mesh.inner_radius = 1.05
	cell_ring_mesh.outer_radius = 1.16
	cell_ring_mesh.rings = 32
	cell_ring_mesh.ring_segments = 10
	var cell_ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	cell_ring_mat.albedo_color = Color(0.32, 0.96, 0.92, 0.10)
	cell_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cell_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cell_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cell_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	cell_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cell_ring: MeshInstance3D = MeshInstance3D.new()
	cell_ring.name = "HeroCellRing"
	cell_ring.mesh = cell_ring_mesh
	cell_ring.material_override = cell_ring_mat
	cell_ring.position = Vector3(0.0, 0.14, 0.0)
	cell_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.add_child(cell_ring)
	return halo


func _recompute_player_stats(reset_hp: bool = false) -> void:
	var cell_dna: Dictionary = GameState.active_cell_dna if not GameState.active_cell_dna.is_empty() else GameState.active_creature_dna
	_stats = CreatureDNA.compute_stats(cell_dna)
	_ur_bonuses = GameState.get_ur_mutation_bonuses()

	var speed_bonus_mult: float = float(_ur_bonuses.get("speed_mult", 1.0))
	var hp_bonus: float = float(_ur_bonuses.get("hp_bonus", 0.0))
	var sense_mult: float = float(_ur_bonuses.get("sense_mult", 1.0))
	var raw_dna_mult: float = float(_ur_bonuses.get("dna_mult", 1.0))
	_dna_mult = maxf(1.0, raw_dna_mult if is_finite(raw_dna_mult) else 1.0)
	var thorns_bonus: int = int(_ur_bonuses.get("thorns_bonus", 0))

	_swim_speed_mult = clampf(float(_stats.get("swim_speed", 1.0)), 1.0, 1.9) * clampf(speed_bonus_mult, 1.0, 2.0)
	_dash_cd_mult = clampf(float(_stats.get("dash_cooldown_mult", 1.0)), 0.55, 1.0)
	_vision_tier = clampi(int(_stats.get("vision_tier", 0)), 0, 5)
	_sense_radius = maxf(12.0, float(_stats.get("sense_radius", 16.0)) * maxf(1.0, sense_mult))
	_thorns_damage = maxi(0, int(_stats.get("thorns_damage", 0)) + thorns_bonus)

	var prev_max: float = maxf(1.0, _player_max_hp)
	_player_max_hp = float(_stats.get("health", 80)) + 20.0 + hp_bonus
	if reset_hp:
		_player_hp = _player_max_hp
	else:
		_player_hp = clampf(_player_hp + maxf(0.0, _player_max_hp - prev_max), 1.0, _player_max_hp)


func _grant_dna(base_amount: int, is_alpha: bool = false) -> int:
	if base_amount <= 0:
		return 0
	var safe_mult: float = _dna_mult if is_finite(_dna_mult) and _dna_mult >= 1.0 else 1.0
	var amount: int = maxi(1, int(round(float(base_amount) * safe_mult)))
	GameState.add_dna(amount)
	_run_dna_gained += amount
	if is_alpha:
		_run_alphas_defeated += 1
	GameState.advance_micro_run(0.0, amount, is_alpha)
	return amount


func _check_cell_milestone() -> void:
	if _growth_progress < 1.0:
		return
	var newly_unlocked: bool = GameState.unlock_milestone("cell_complete")
	if newly_unlocked or not _milestone_announced:
		_milestone_announced = true
		AudioSynth.play_milestone()
		TouchInput.vibrate(45)
		if _player != null:
			_vfx.spawn_shockwave_ring(_player.position, Color(1.0, 0.86, 0.28), 0.6, 6.8, 0.95)
			_vfx.spawn_sparkle_burst(_player.position, Color(0.42, 1.0, 0.86), 14, 5.2, 0.85)
			_spawn_world_popup(_player.position + Vector3(0.0, 1.0, 0.0), "LANDGANG FREI!", Color(1.0, 0.88, 0.30), 23)
		_set_status("Landgang frei! Bleib & jage Alphas!")


func _compute_player_scale_vec() -> Vector3:
	var s: float = _player_base_scale * _rise.swell()
	if _eat_pop <= 0.0005:
		return Vector3.ONE * s
	# Subtle elastic squash-and-stretch peaking at 1.12x then settling smoothly to 1.0x
	var elastic: float = cos((1.0 - _eat_pop) * TAU) * _eat_pop * _eat_pop
	var pop_xz: float = 1.0 + elastic * 0.12
	var pop_y: float = 1.0 - elastic * 0.06
	return Vector3(s * pop_xz, s * pop_y, s * pop_xz)


func _trigger_eat_pop(strength: float = 1.0) -> void:
	_eat_pop = maxf(_eat_pop, clampf(strength, 0.0, 1.0))
	if _player != null:
		_player.scale = _compute_player_scale_vec()


func _apply_growth_scale(celebrate: bool = true) -> void:
	var prev_lvl: int = _growth_level
	var prev_size: float = _player_base_scale
	var lvl: int = CellEcology.level_for(_growth_progress)
	_growth_level = lvl
	_player_base_scale = CellEcology.player_scale(lvl)
	if celebrate and lvl > prev_lvl and _player != null:
		_rise.start(_player.position, prev_size / _player_base_scale, CellEcology.reach(lvl))
	if _player != null:
		_player.scale = _compute_player_scale_vec()
	if celebrate and lvl > prev_lvl and _player != null:
		AudioSynth.play_evolve()
		TouchInput.vibrate(32)
		_vfx.spawn_shockwave_ring(_player.position, Color(0.32, 0.96, 0.85), 0.6, 5.2 * CellEcology.reach(lvl), 0.85)
		_vfx.spawn_sparkle_burst(_player.position, Color(1.0, 0.88, 0.35), 14, 4.8, 0.78)
		_add_camera_shake(0.32)
		_spawn_world_popup(_player.position + Vector3(0.0, 0.8, 0.0), CellLayers.layer_name(lvl), Color(0.42, 1.0, 0.88), 24)
		_enter_layer()
		_set_status("Wachstumsstufe %d/5: %s! Neue Teile treiben hier." % [lvl, CellLayers.layer_name(lvl)])
	_check_cell_milestone()


func _gain_growth(points: float) -> void:
	_growth_progress = CellEcology.grow(_growth_progress, points, _guardians_beaten)


## A new water layer: small fry stays behind, the biggest giants rise in plain view, the rest arrives unseen.
func _enter_layer() -> void:
	_alpha_spawn_timer = 2.5
	_player_hp = _player_max_hp
	_safe_timer = maxf(_safe_timer, CellRise.SAFE)
	if _layers != null:
		_layers.set_level(_growth_level, true)
	var stay: Array[Dictionary] = []
	for ai: Dictionary in _ai_cells:
		if bool(ai.get("is_alpha", false)) or bool(ai.get("gone", false)) or int(ai["tier"]) >= _growth_level:
			stay.append(ai)
		else:
			_discard_cell(ai)
	_ai_cells = stay
	var counts: Dictionary = {}
	for ai: Dictionary in _ai_cells:
		if not bool(ai.get("is_alpha", false)):
			counts[int(ai["tier"])] = int(counts.get(int(ai["tier"]), 0)) + 1
	for slot: int in range(CellEcology.RANK_OFFSETS.size()):
		var rank: int = CellEcology.rank_for_slot(slot, _growth_level)
		if int(counts.get(rank, 0)) > 0:
			counts[rank] = int(counts[rank]) - 1
		else:
			_spawn_ai_cell(_rng, rank, _far_spot(_rng))
			if rank > _growth_level + 1:
				_send_up(_ai_cells[-1])
	_spawn_layer_pods(_rng)


func _discard_cell(ai: Dictionary) -> void:
	var lbl: Label = ai.get("label", null) as Label
	if lbl != null and is_instance_valid(lbl):
		lbl.queue_free()
	ai["label"] = null
	ai["gone"] = true
	var node: Node3D = ai.get("node", null) as Node3D
	if node == null or not is_instance_valid(node):
		return
	var ring: Node3D = ai.get("ring", null) as Node3D
	if ring != null and is_instance_valid(ring):
		ring.visible = false
	if float(ai["hp"]) > 0.0 and node.position.distance_to(_player.position) < _box * 1.5:
		_rise.leave(node, _player.position)
	else:
		node.queue_free()


## Left and right of the player, near the rim of the picture, heading away.
func _send_up(ai: Dictionary) -> void:
	var side: float = -1.0 if _rise.is_any_coming() else 1.0
	var view: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16.0, 9.0)
	var high: float = CellEcology.camera_height(_growth_level)
	# Upright phones show more above and below than beside.
	var off: Vector3 = Vector3(0.82, 0.0, -0.22) * high if view.x > view.y else Vector3(0.16, 0.0, 0.46) * high
	_rise.arrive(ai["node"], _player.position + off * side, 0.7 if side > 0.0 else 1.1)
	ai["vel"] = off.normalized() * side


## A random spot the camera does not show.
func _far_spot(rng: RandomNumberGenerator) -> Vector3:
	return _hidden_spot(rng)


func _spawn_layer_pods(rng: RandomNumberGenerator) -> void:
	var afloat: Array[String] = []
	for d: Dictionary in _part_drops:
		afloat.append(str(d["part_id"]))
	for part_id: String in CellEcology.missing_pods(_growth_level, GameState.unlocked_parts):
		if afloat.size() >= 3:
			return
		if not afloat.has(part_id):
			_spawn_part_drop(_far_spot(rng), part_id)
			afloat.append(part_id)


func _has_part(part_id: String) -> bool:
	for part_v: Variant in GameState.active_cell_dna.get("parts", []):
		if part_v is Dictionary and str((part_v as Dictionary).get("id", "")) == part_id:
			return true
	return false


func _on_player_eaten(eater: Node3D = null) -> void:
	_growth_progress = CellEcology.after_death(_growth_progress)
	_player_hp = _player_max_hp
	_safe_timer = 3.0 + CellFeast.HELD
	_player_vel = Vector3.ZERO
	TouchInput.vibrate(40)
	_add_camera_shake(0.36)
	GameFeel.sound(["play_player_down", "play_splash"])
	GameFeel.hit_stop(self, 0.14)
	_set_status("Gefressen!")
	_eat_pop = 0.0
	_feast.swallow(_player, _player_base_scale, eater, _clear_giants, _on_hatched)


## Out of sight: the giants are somewhere else when the light returns.
func _clear_giants() -> void:
	var home: Vector3 = _player.position
	_cam_at = Vector3.INF
	for ai: Dictionary in _ai_cells:
		var node: Node3D = ai.get("node", null) as Node3D
		if node != null and is_instance_valid(node) and int(ai["tier"]) > _growth_level and node.position.distance_to(home) < 18.0:
			node.position = home + _safe_norm(node.position - home, Vector3.RIGHT) * 24.0
			ai["lunge_state"] = "idle"
		elif node != null and is_instance_valid(node) and node.position.distance_to(home) < 6.0 * _player_base_scale:
			node.position = home + _safe_norm(node.position - home, Vector3.RIGHT) * 9.0 * _player_base_scale


func _on_hatched() -> void:
	var home: Vector3 = _player.position
	_trigger_eat_pop(1.0)
	TouchInput.vibrate(20)
	AudioSynth.play_vocal("happy", 1.5)
	_vfx.spawn_shockwave_ring(home, Color(0.32, 0.92, 0.88), 0.5, 4.5, 0.7)
	_vfx.spawn_sparkle_burst(home, Color(0.75, 1.0, 0.95), 10, 3.6, 0.6)
	_spawn_world_popup(home + _aside(), "Neu geschlüpft!", Color(0.45, 0.96, 1.0), 20)
	_set_status("Du wurdest gefressen und bist etwas geschrumpft. Meide Zellen mit rotem Ring!")


func _add_danger_ring(actor: Node3D) -> MeshInstance3D:
	if _danger_ring_mesh == null:
		_danger_ring_mesh = TorusMesh.new()
		_danger_ring_mesh.inner_radius = 1.30
		_danger_ring_mesh.outer_radius = 1.38
		_danger_ring_mesh.rings = 40
		_danger_ring_mesh.ring_segments = 6
		_danger_ring_mat = _make_translucent_mat(Color(1.0, 0.30, 0.24, 0.55), Color(1.0, 0.28, 0.20), 0.7, 0.4, false)
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.name = "DangerRing"
	ring.mesh = _danger_ring_mesh
	ring.material_override = _danger_ring_mat
	ring.position.y = -0.25
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	actor.add_child(ring)
	return ring


func _spawn_initial_soup() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4201 + _growth_level
	var starter_ring: Array[Array] = [
		[0.55, 3.6, "plant"],
		[2.15, 4.1, "plant"],
		[3.65, 3.8, "meat"],
		[5.10, 4.4, "plant"],
		[1.35, 5.4, "meat"],
		[4.45, 5.1, "plant"],
	]
	for st_item: Array in starter_ring:
		var st_ang: float = float(st_item[0])
		var st_rad: float = float(st_item[1])
		var st_kind: String = str(st_item[2])
		_spawn_food(rng, st_kind, Vector3(cos(st_ang) * st_rad, 0.0, sin(st_ang) * st_rad))
		await StageBreath.pause()
		if not is_inside_tree():
			return
	for i: int in range(24):
		_spawn_food(rng, "plant" if i % 3 != 0 else "meat")
		await StageBreath.pause()
		if not is_inside_tree():
			return

	for slot: int in range(CellEcology.RANK_OFFSETS.size()):
		var rank: int = CellEcology.rank_for_slot(slot, _growth_level)
		_spawn_ai_cell(rng, rank, _far_spot(rng) if rank > _growth_level else null)
		await StageBreath.pause()
		if not is_inside_tree():
			return

	# Floating glowing egg clusters
	for k: int in range(6):
		_spawn_egg_cluster(rng)
		await StageBreath.pause()
		if not is_inside_tree():
			return

	_spawn_layer_pods(rng)
	await StageBreath.pause()


func _ensure_food_visuals() -> void:
	if _food_plant_mat != null:
		return
	_food_plant_mat = _make_food_mat(Color(0.42, 0.80, 0.22))
	_food_meat_mat = _make_food_mat(Color(0.92, 0.30, 0.22))


func _make_food_mat(glow: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color.WHITE, 0.32, 0.0, glow)
	mat.vertex_color_use_as_albedo = true
	mat.rim_enabled = true
	mat.rim = 0.5
	mat.rim_tint = 0.4
	mat.emission_energy_multiplier = 0.2
	return mat


func _spawn_food(rng: RandomNumberGenerator, kind: String, custom_pos: Variant = null) -> void:
	_ensure_food_visuals()
	var mi: MeshInstance3D = MeshInstance3D.new()
	_dress_food(mi, kind, rng)
	if custom_pos is Vector3:
		mi.position = custom_pos as Vector3
	else:
		mi.position = (_player.position if _player != null else Vector3.ZERO) + Vector3(rng.randf_range(-37.0, 37.0), 0.0, rng.randf_range(-37.0, 37.0))
	add_child(mi)
	_foods.append({"node": mi, "kind": kind, "phase": rng.randf_range(0.0, TAU)})


func _dress_food(node: MeshInstance3D, kind: String, rng: RandomNumberGenerator) -> void:
	node.mesh = CellMorsels.mesh(kind == "plant", rng.randi_range(0, CellMorsels.VARIANTS - 1))
	node.material_override = _food_plant_mat if kind == "plant" else _food_meat_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.0, TAU), rng.randf_range(-0.5, 0.5))


## Food that turns up again fits the region it turns up in.
func _suit_region(f: Dictionary) -> void:
	var node: MeshInstance3D = f["node"] as MeshInstance3D
	var kind: String = "plant" if _rng.randf() < CellRegions.PLANT_SHARE[CellRegions.kind_at(node.position)] else "meat"
	if kind != str(f["kind"]):
		f["kind"] = kind
		_dress_food(node, kind, _rng)


func _spawn_egg_cluster(rng: RandomNumberGenerator) -> void:
	var pod: Node3D = Node3D.new()
	var shell_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(
		Color(0.88, 0.95, 1.0, 0.42), 0.15, 0.0, Color(0.35, 0.82, 0.95)
	)
	var yolk_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(
		Color(1.0, 0.82, 0.34), 0.25, 0.0, Color(0.95, 0.65, 0.20)
	)
	var outer: MeshInstance3D = MeshInstance3D.new()
	var osm: SphereMesh = SphereMesh.new()
	osm.radius = 0.72
	osm.height = 1.44
	outer.mesh = osm
	outer.material_override = shell_mat
	pod.add_child(outer)

	for ei: int in range(3):
		var egg: MeshInstance3D = MeshInstance3D.new()
		var esm: SphereMesh = SphereMesh.new()
		esm.radius = 0.24
		esm.height = 0.48
		egg.mesh = esm
		egg.material_override = yolk_mat
		var a: float = float(ei) * (TAU / 3.0)
		egg.position = Vector3(cos(a) * 0.25, 0.0, sin(a) * 0.25)
		pod.add_child(egg)

	var pos: Vector3 = Vector3(rng.randf_range(-34.0, 34.0), 0.0, rng.randf_range(-34.0, 34.0))
	if pos.length() < 9.0:
		pos = _safe_norm(pos, Vector3.RIGHT) * 12.0
	if _player != null:
		pos += _player.position
	pod.position = pos
	add_child(pod)
	_egg_clusters.append({"node": pod, "hp": 25.0, "phase": rng.randf_range(0.0, TAU)})


func _create_floating_tag_label(text: String, accent: Color) -> Label:
	if _world_labels_layer == null:
		return null
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", accent)
	lbl.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.92))
	lbl.add_theme_constant_override("outline_size", 3)
	lbl.visible = false
	_world_labels_layer.add_child(lbl)
	return lbl


func _spawn_ai_cell(rng: RandomNumberGenerator, tier: int, custom_pos: Variant = null, is_alpha: bool = false) -> void:
	var diet: String = CellEcology.diet_for(tier, _growth_level, rng.randf())
	if is_alpha:
		diet = "carnivore"

	var slot_idx: int = _ai_spawn_counter
	_ai_spawn_counter += 1

	var dna: Dictionary = {}
	var creator_tag: String = ""
	var species_label: String = ""
	var is_community: bool = false
	var is_online_player: bool = false
	var online_id: String = ""

	# Prefer online SharedWorldManager players before falling back to Pollen/Bots
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and bool(swm.get("is_online")) and swm.has_method("pick_stage_rival"):
		var online_pick_v: Variant = swm.call("pick_stage_rival", "cell", slot_idx)
		if online_pick_v is Dictionary and not (online_pick_v as Dictionary).is_empty():
			var online_pick: Dictionary = online_pick_v as Dictionary
			is_online_player = true
			online_id = str(online_pick.get("player_id", ""))
			var o_dna_v: Variant = online_pick.get("dna", {})
			if o_dna_v is Dictionary and not (o_dna_v as Dictionary).is_empty():
				dna = o_dna_v as Dictionary
			var o_diet: String = str(online_pick.get("diet", diet))
			if not is_alpha and (o_diet == "herbivore" or o_diet == "omnivore" or o_diet == "carnivore"):
				diet = o_diet
			var o_handle: String = str(online_pick.get("handle", "")).strip_edges()
			species_label = str(online_pick.get("species_name", "")).strip_edges()
			if not o_handle.is_empty():
				creator_tag = "● %s" % o_handle

	# Encounter Pollen community creations for ~40% of rivals (and Alphas) when offline
	if not is_online_player and (is_alpha or rng.randf() < 0.40):
		var rival: Dictionary = PollenManager.pick_random_rival("cell", rng)
		var r_dna_v: Variant = rival.get("dna", {})
		if r_dna_v is Dictionary and not (r_dna_v as Dictionary).is_empty():
			dna = r_dna_v as Dictionary
			var r_diet: String = str(rival.get("diet", diet))
			if not is_alpha and (r_diet == "herbivore" or r_diet == "omnivore" or r_diet == "carnivore"):
				diet = r_diet
		var creator: String = str(rival.get("creator", "")).strip_edges()
		species_label = str(rival.get("species_name", "")).strip_edges()
		is_community = bool(rival.get("is_community", false))
		if not creator.is_empty():
			creator_tag = creator if creator.begins_with("@") else "@" + creator

	if dna.is_empty():
		dna = CreatureDNA.generate_random_species(rng.randi(), "cell", diet)

	var actor: Node3D = PartMeshFactory.build_creature_actor(dna)
	MeshFuse.fuse_creature(actor)
	var stay_tier: int = _alpha_rank()
	var sc: float = CellEcology.cell_scale(tier)
	var hp_val: float = CellEcology.cell_hp(tier)
	var dna_reward: int = 3 + tier
	var halo_node: Node3D = null

	if is_alpha:
		sc = CellEcology.player_scale(_growth_level) * 1.45
		hp_val = 110.0 + float(stay_tier) * 55.0
		dna_reward = 25 + stay_tier * 10
		if _vfx != null:
			halo_node = _vfx.create_alpha_halo(1.18)
			actor.add_child(halo_node)

	var ring_node: MeshInstance3D = null
	if not is_alpha:
		ring_node = _add_danger_ring(actor)
	actor.scale = Vector3.ONE * sc
	if custom_pos is Vector3:
		actor.position = custom_pos as Vector3
	else:
		actor.position = Vector3(rng.randf_range(-36.0, 36.0), 0.0, rng.randf_range(-36.0, 36.0))
		if actor.position.length() < 7.5:
			actor.position = _safe_norm(actor.position, Vector3.RIGHT) * 9.5
		if _player != null:
			actor.position += _player.position
	add_child(actor)

	var anim: ProceduralAnimator = actor.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.is_swimming = true
		anim.move_speed = 2.0

	var tag_text: String = ""
	var tag_col: Color = Color(0.76, 0.94, 1.0)
	if is_alpha:
		tag_text = "WÄCHTER" if _growth_progress < 1.0 else "ALPHA T%d" % (stay_tier + 1)
		if is_online_player and not creator_tag.is_empty():
			tag_text = "%s · %s" % [tag_text, creator_tag]
			tag_col = Color(0.36, 0.98, 0.84)
		elif is_community and not creator_tag.is_empty():
			tag_text = "%s · %s" % [tag_text, creator_tag]
			tag_col = Color(1.0, 0.80, 0.28)
		else:
			tag_col = Color(1.0, 0.80, 0.28)
	elif is_online_player and not creator_tag.is_empty():
		tag_text = creator_tag
		tag_col = Color(0.36, 0.98, 0.84)
	elif is_community and not creator_tag.is_empty():
		tag_text = creator_tag
		tag_col = Color(0.62, 0.96, 1.0)

	var tag_lbl: Label = null
	if not tag_text.is_empty():
		tag_lbl = _create_floating_tag_label(tag_text, tag_col)

	_ai_cells.append({
		"node": actor,
		"halo": halo_node,
		"ring": ring_node,
		"label": tag_lbl,
		"tag_text": tag_text,
		"tag_color": tag_col,
		"is_alpha": is_alpha,
		"uid": slot_idx,
		"is_community": is_community,
		"is_online_player": is_online_player,
		"player_id": online_id,
		"creator_tag": creator_tag,
		"species_name": species_label,
		"tier": _growth_level + 1 if is_alpha else tier,
		"diet": diet,
		"hp": hp_val,
		"max_hp": hp_val,
		"base_scale": sc,
		"alpha_tier": stay_tier,
		"vel": _safe_norm(Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)), Vector3.FORWARD),
		"stun_timer": 0.0,
		"lunge_cd": rng.randf_range(1.2, 2.8) if is_alpha else rng.randf_range(1.5, 4.0),
		"lunge_state": "idle",
		"lunge_timer": 0.0,
		"lunge_dir": Vector3.FORWARD,
		"panic_bubble_cd": rng.randf_range(0.08, 0.28),
		"phase": rng.randf_range(0.0, TAU),
		"dna_reward": dna_reward,
		"tone": Color.from_string(str((dna.get("colors", {}) as Dictionary).get("base", "")), Color(0.92, 0.36, 0.30)),
	})


## Guardians follow the growth stage; alphas hunted after it keep getting tougher.
func _alpha_rank() -> int:
	return _growth_level if _growth_progress < 1.0 else maxi(CellEcology.LEVELS, GameState.cell_stay_tier)


func _spawn_alpha_cell() -> void:
	if _alpha_alive or _player == null:
		return
	var ang: float = _rng.randf_range(0.0, TAU)
	var spawn_dist: float = _rng.randf_range(18.0, 26.0) * CellEcology.reach(_growth_level)
	var pos: Vector3 = _player.position + Vector3(cos(ang) * spawn_dist, 0.0, sin(ang) * spawn_dist)
	_alpha_alive = true
	_spawn_ai_cell(_rng, 3, pos, true)
	AudioSynth.play_alpha_warning()
	TouchInput.vibrate(34)
	_vfx.spawn_alpha_warning_pulse(pos, 4.2)
	_add_camera_shake(0.34)
	var alpha_name: String = "WÄCHTER" if _growth_progress < 1.0 else "ALPHA T%d" % (_alpha_rank() + 1)
	_spawn_world_popup(pos + Vector3(0.0, 1.2, 0.0), "%s!" % alpha_name, Color(1.0, 0.78, 0.26), 24)
	_set_status("%s naht!" % alpha_name)


func _spawn_part_drop(pos: Vector3, part_id: String) -> void:
	var pod: Node3D = Node3D.new()
	pod.position = pos
	pod.scale = Vector3.ONE * CellEcology.reach(_growth_level)
	var shell: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.56
	sm.height = 1.12
	shell.mesh = sm
	shell.material_override = PartMeshFactory.make_solid_material(Color(0.85, 0.94, 1.0, 0.45), 0.15, 0.2, Color(0.45, 0.85, 1.0))
	pod.add_child(shell)

	var core: MeshInstance3D = MeshInstance3D.new()
	var cm: SphereMesh = SphereMesh.new()
	cm.radius = 0.30
	cm.height = 0.60
	core.mesh = cm
	core.material_override = PartMeshFactory.make_solid_material(Color(1.0, 0.86, 0.28), 0.15, 0.3, Color(0.95, 0.72, 0.18))
	pod.add_child(core)

	add_child(pod)
	_part_drops.append({"node": pod, "shell": shell, "part_id": part_id, "cracks": 2, "hit_cd": 0.0})


func _process(delta: float) -> void:
	_time += delta
	_boost_cd = maxf(0.0, _boost_cd - delta)
	_special_cd = maxf(0.0, _special_cd - delta)
	_player_hurt_popup_cd = maxf(0.0, _player_hurt_popup_cd - delta)
	_player_bite_fx_cd = maxf(0.0, _player_bite_fx_cd - delta)
	_thorns_fx_cd = maxf(0.0, _thorns_fx_cd - delta)
	_food_hint_cd = maxf(0.0, _food_hint_cd - delta)
	if _status_fade_timer > 0.0:
		_status_fade_timer = maxf(0.0, _status_fade_timer - delta)
		if _status_fade_timer < 0.8:
			var s_alpha: float = clampf(_status_fade_timer / 0.8, 0.0, 1.0)
			if _status_pill != null:
				_status_pill.modulate.a = s_alpha
				_status_pill.visible = s_alpha > 0.01
			elif _status_lbl != null:
				_status_lbl.modulate.a = s_alpha
	elif not _intro_active and not _landfall_active:
		_show_goal()

	# Swirl mid-layer micro-plankton schools along undulating orbits
	for mps: Dictionary in _plankton_schools:
		var mpn: Node3D = mps["node"] as Node3D
		if mpn != null:
			var ang: float = float(mps["angle"]) + float(mps["orbit_speed"]) * delta
			mps["angle"] = ang
			var ctr: Vector3 = _wrapped(mps["center"] as Vector3, _box + 10.0)
			mps["center"] = ctr
			var orb_r: float = float(mps["orbit_r"])
			var bob_ph: float = float(mps["bob_phase"])
			var wobble_r: float = orb_r + sin(_time * 1.45 + bob_ph) * 0.65
			mpn.position = Vector3(
				ctr.x + cos(ang) * wobble_r,
				float(mps["y_base"]) + sin(_time * 1.9 + bob_ph) * 0.48,
				ctr.z + sin(ang) * wobble_r
			)
			var tangent_yaw: float = ang + (PI * 0.5 if float(mps["orbit_speed"]) > 0.0 else -PI * 0.5)
			mpn.rotation.y = tangent_yaw
			mpn.rotation.z = sin(_time * 3.1 + bob_ph) * 0.16

	# Animate bioluminescent jellyfish (pulsing glide + gentle vertical bob)
	for jf: Dictionary in _jellyfish:
		var j_root: Node3D = jf["root"] as Node3D
		var j_phase: float = float(jf["phase"])
		var j_spd: float = float(jf["speed"])
		var base_sc: float = float(jf.get("base_scale", 1.2))
		if j_root != null:
			var pulse: float = sin(_time * 1.85 + j_phase)
			j_root.scale = Vector3(
				base_sc * (1.0 + pulse * 0.08),
				base_sc * (1.0 - pulse * 0.07),
				base_sc * (1.0 + pulse * 0.08)
			)
			var fwd_dir: Vector3 = Vector3(sin(j_root.rotation.y), 0.0, cos(j_root.rotation.y))
			j_root.position += fwd_dir * (j_spd * (0.65 + 0.35 * maxf(0.0, pulse))) * delta
			j_root.position.y = float(jf.get("base_y", j_root.position.y)) + sin(_time * 1.15 + j_phase) * 0.42
			j_root.rotation.y += sin(_time * 0.25 + j_phase) * 0.06 * delta
			j_root.rotation.z = sin(_time * 1.2 + j_phase) * 0.08
			j_root.position = _wrapped(j_root.position, _box + 10.0)

	# Animate graceful translucent deep-sea leviathan silhouettes along outer patrol lanes
	for lv: Dictionary in _leviathans:
		var lv_root: Node3D = lv["root"] as Node3D
		if lv_root != null:
			var l_dir: float = float(lv["dir"])
			var l_spd: float = float(lv["speed"])
			var l_ph: float = float(lv["phase"])
			var l_y: float = float(lv.get("base_y", -10.5))
			var l_z: float = float(lv.get("base_z", lv_root.position.z))
			lv_root.position.x += delta * l_spd * l_dir
			lv_root.position.y = l_y + sin(_time * 0.65 + l_ph) * 0.35
			lv_root.position.z = l_z + sin(_time * 0.22 + l_ph) * 0.85
			lv_root.rotation.z = sin(_time * 0.95 + l_ph) * 0.05
			if absf(lv_root.position.x - _player.position.x) > _box + 24.0:
				lv_root.position.x = _player.position.x - l_dir * (_box + 23.0)
				lv["base_z"] = _player.position.z + _rng.randf_range(-16.0, 16.0)

	if _player != null and is_instance_valid(_player):
		_update_surroundings(delta)
		_layers.update(delta)

	if _intro_active:
		_update_drop_intro(delta)
		_update_camera(delta)
		_update_hud()
		return

	if _landfall_active:
		_update_landfall_transition(delta)
		return

	_run_elapsed += delta
	_run_sync_accum += delta
	if _run_sync_accum >= 0.25:
		GameState.advance_micro_run(_run_sync_accum, 0, false)
		_run_sync_accum = 0.0

	if _race != null:
		_update_race(delta)
		return
	_update_race_marks()

	_safe_timer = maxf(0.0, _safe_timer - delta)
	if not _alpha_alive and CellEcology.guardian_due(_growth_progress, _guardians_beaten):
		_alpha_spawn_timer -= delta
		if _alpha_spawn_timer <= 0.0:
			_spawn_alpha_cell()

	_update_player(delta)
	_update_foods_and_drops(delta)
	_update_egg_clusters(delta)
	_update_ai_cells(delta)
	_feast.tick(delta)
	_rise.tick(delta)
	_update_camera(delta)
	_update_ai_labels()
	_radar_refresh_accum += delta
	if _radar_refresh_accum >= 0.10:
		_radar_refresh_accum = 0.0
		_update_radar()
	_update_hud()


func _update_drop_intro(delta: float) -> void:
	_intro_timer += delta
	# Allow skipping intro as soon as player moves
	if TouchInput.move_vector.length() > 0.25 and _intro_timer > 0.35:
		_finish_drop_intro()
		return

	var fall_dur: float = 1.15
	if _intro_timer < fall_dur and _drop_node != null:
		var prog: float = _intro_timer / fall_dur
		var ease_p: float = prog * prog
		_drop_node.position = Vector3(-9.0, 16.0, -7.0).lerp(Vector3.ZERO, ease_p)
	elif not _drop_splashed:
		_drop_splashed = true
		if _drop_node != null:
			_drop_node.queue_free()
			_drop_node = null
		AudioSynth.play_splash()
		_water.wave(Vector3.ZERO, 1.6, 14.0, 1.9)
		_vfx.spawn_shockwave_ring(Vector3.ZERO, Color(0.42, 0.96, 1.0), 0.6, 8.5, 0.95)
		_vfx.spawn_sparkle_burst(Vector3.ZERO, Color(0.55, 0.98, 1.0), 14, 5.2, 0.85)
		_add_camera_shake(0.42)
		if _player != null:
			_player.visible = true
			_player.scale = Vector3.ONE * 0.25
		_set_status("Leben erwacht! " + ("Halte den Finger aufs Wasser: Deine Zelle schwimmt hin. Doppeltipp: Schub." if GameState.control_mode == "drag" else "Schwimm und wachse!"))
	else:
		var pop_prog: float = clampf((_intro_timer - fall_dur) / 0.85, 0.0, 1.0)
		var target_sc: float = 0.82
		if _player != null:
			_player.scale = Vector3.ONE * lerpf(0.25, target_sc, pop_prog)
		if pop_prog >= 1.0:
			_finish_drop_intro()


func _finish_drop_intro() -> void:
	_intro_active = false
	if _drop_node != null:
		_drop_node.queue_free()
		_drop_node = null
	if _player != null:
		_player.visible = true
		_apply_growth_scale(false)


func _update_landfall_transition(delta: float) -> void:
	_landfall_timer += delta
	var dur: float = 1.4
	var prog: float = clampf(_landfall_timer / dur, 0.0, 1.0)
	if _player != null:
		_player.position.y = lerpf(0.0, 7.5, prog * prog)
		_player.rotation.y += delta * 2.5
	if _fade_rect != null:
		_fade_rect.visible = true
		_fade_rect.color = Color(0.05, 0.22, 0.34, prog)
	if prog >= 1.0:
		_complete_landfall_now()


func _update_player(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if _feast.is_held():
		_player_vel = Vector3.ZERO
		return
	var speed_stat: float = float(_stats.get("speed", 6))
	var max_spd: float = (5.0 + speed_stat * 0.22) * _swim_speed_mult * CellEcology.reach(_growth_level)
	var mv: Vector2 = TouchInput.move_vector
	var wish: Vector3 = Vector3(mv.x, 0.0, mv.y) if mv.is_finite() else Vector3.ZERO
	# Finger or mouse button held on the water: swim there, slower when close.
	if wish.length() <= 0.05 and TouchInput.pointer_held and _cam != null:
		var ray_o: Vector3 = _cam.project_ray_origin(TouchInput.pointer_pos)
		var ray_d: Vector3 = _cam.project_ray_normal(TouchInput.pointer_pos)
		if ray_d.y < -0.001:
			var to_pt: Vector3 = ray_o + ray_d * (-ray_o.y / ray_d.y) - _player.position
			to_pt.y = 0.0
			var near: float = 0.45 * _player_base_scale
			wish = _safe_norm(to_pt, Vector3.ZERO) * smoothstep(near, near + 2.2 * _player_base_scale, to_pt.length())
	# Still water in a race, so a time does not depend on luck.
	var current_push: Vector3 = _sample_ocean_current(_player.position) if _race == null else Vector3.ZERO
	if not current_push.is_finite():
		current_push = Vector3.ZERO
	if not _player_vel.is_finite():
		_player_vel = Vector3.ZERO

	# A tail beats: every stroke pushes a little, and the cell glides on when it rests.
	var turned: float = 0.0
	if wish.length() > 0.05:
		_stroke += delta * lerpf(5.0, 9.0, minf(1.0, wish.length()))
		var push: float = 1.0 + 0.14 * sin(_stroke)
		var desired_vel: Vector3 = wish.limit_length(1.0) * max_spd * push + current_push * 0.65
		# Quick to answer from rest or in a turn, softer when it only speeds up.
		var against: float = 0.5 - 0.5 * _safe_norm(_player_vel, Vector3.ZERO).dot(wish.normalized())
		_player_vel = _player_vel.lerp(desired_vel, 1.0 - exp(-delta * lerpf(5.5, 9.5, against)))
		var target_yaw: float = atan2(wish.x, wish.z)
		turned = angle_difference(_player.rotation.y, target_yaw)
		_player.rotation.y = lerp_angle(_player.rotation.y, target_yaw, 1.0 - exp(-delta * 11.0))
	else:
		_player_vel = _player_vel.lerp(current_push * 0.75, 1.0 - exp(-delta * 1.7))
	_bank = lerpf(_bank, clampf(-turned * 0.75, -0.55, 0.55), 1.0 - exp(-delta * 7.0))
	_player.rotation.z = _bank

	if not _player_vel.is_finite():
		_player_vel = Vector3.ZERO
	_player_vel = _player_vel.limit_length(max_spd * 3.2)
	_player.position += _player_vel * delta
	# The current at the rim of the world pushes back instead of a hard wall.
	var rim: float = Vector2(_player.position.x, _player.position.z).length() - (ARENA_RADIUS - 12.0)
	if rim > 0.0 and _race == null:
		var inward: Vector3 = -_safe_norm(Vector3(_player.position.x, 0.0, _player.position.z), Vector3.ZERO)
		_player.position += inward * minf(rim, rim * rim * 0.16 * delta)
		if _food_hint_cd <= 0.0:
			_food_hint_cd = 6.0
			_set_status("Hier endet das warme Wasser. Die Strömung trägt dich zurück.")

	var anim: ProceduralAnimator = _player.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.is_swimming = true
		anim.move_speed = _player_vel.length()

	if _player_halo != null and is_instance_valid(_player_halo):
		var spd_boost: float = clampf(_player_vel.length() * 0.014, 0.0, 0.14)
		var halo_pulse: float = 1.0 + spd_boost + sin(_time * 2.4) * 0.045
		_player_halo.scale = Vector3(halo_pulse, 1.0, halo_pulse)
		var cell_ring: Node3D = _player_halo.get_node_or_null("HeroCellRing") as Node3D
		if cell_ring != null and is_instance_valid(cell_ring):
			cell_ring.rotation.y += delta * 0.65

	if _eat_pop > 0.0 or _rise.is_running():
		_eat_pop = maxf(0.0, _eat_pop - delta * 3.1)
		_player.scale = _compute_player_scale_vec()


func _update_foods_and_drops(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _feast.is_held():
		return
	var p_pos: Vector3 = _player.position
	var pickup_r: float = 1.08 * _player_base_scale
	var food_size: float = CellEcology.reach(_growth_level)
	var player_diet: String = str(_stats.get("diet", "omnivore"))

	# A shared, quiet pulse makes food stand out from the plants below.
	if _food_plant_mat != null:
		_food_plant_mat.emission_energy_multiplier = 0.20 + sin(_time * 2.4) * 0.08
		_food_meat_mat.emission_energy_multiplier = 0.22 + sin(_time * 2.9 + 1.2) * 0.08

	for f: Dictionary in _foods:
		var fn: Node3D = f["node"] as Node3D
		if fn == null or not is_instance_valid(fn):
			continue
		var f_ph: float = float(f["phase"])
		var flow: Vector3 = _sample_ocean_current(fn.position)
		if not flow.is_finite():
			flow = Vector3.ZERO
		fn.position += flow * delta * 0.45
		var stays: Vector3 = _wrapped(fn.position, _box)
		if stays != fn.position:
			fn.position = stays
			_suit_region(f)
		fn.position.y = sin(_time * 2.35 + f_ph) * 0.17
		var f_breathe: float = sin(_time * 2.75 + f_ph)
		var f_xz: float = 1.0 + f_breathe * 0.085
		var f_y: float = 1.0 - f_breathe * 0.04
		fn.scale = Vector3(f_xz, f_y, f_xz) * food_size

		var kind: String = str(f["kind"])
		var can_eat: bool = (player_diet == "omnivore") or (player_diet == "herbivore" and kind == "plant") or (player_diet == "carnivore" and kind == "meat")
		if can_eat:
			fn.position += CellFeast.pull(fn.position, _player, _player_base_scale, delta)
		if fn.position.distance_to(p_pos) < pickup_r:
			if can_eat:
				_feast.bite(fn as MeshInstance3D, _player)
				if kind == "plant":
					_herb_eats += 1
				else:
					_carn_eats += 1
				_gain_growth(1.0)
				_player_hp = minf(_player_max_hp, _player_hp + 12.0)
				var gained: int = _grant_dna(2, false)
				GameState.record_challenge_progress("cell_dna_feast", 1)
				AudioSynth.play_eat(kind == "meat")
				TouchInput.vibrate(14)
				var anim: ProceduralAnimator = _player.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
				if anim != null:
					anim.trigger_emote("eat", 0.35)
				var popup_col: Color
				if kind == "plant":
					popup_col = Color(0.36, 1.0, 0.78)
					_vfx.spawn_shockwave_ring(fn.position, Color(0.30, 0.98, 0.80), 0.18, 1.55, 0.34)
					_vfx.spawn_sparkle_burst(fn.position, Color(0.42, 1.0, 0.82), 8, 3.4, 0.44)
					_trigger_eat_pop(0.45)
				else:
					popup_col = Color(1.0, 0.72, 0.36)
					_vfx.spawn_starburst_eat(fn.position, Color(1.0, 0.56, 0.34), 9)
					_vfx.spawn_sparkle_burst(fn.position, Color(1.0, 0.84, 0.38), 6, 3.8, 0.46)
					_trigger_eat_pop(1.0)
				_add_camera_shake(0.10 if kind == "plant" else 0.13)
				_spawn_world_popup(_player.position + _aside(), "+%d DNA" % gained, popup_col, 17)
				_apply_growth_scale(true)
				# Respawn elsewhere
				fn.position = _hidden_spot(_rng)
				_suit_region(f)
			elif _food_hint_cd <= 0.0:
				_food_hint_cd = 5.0
				_set_status("Das kannst du nicht fressen – dein Maul ist für %s gebaut." % ("Pflanzen" if player_diet == "herbivore" else "Fleisch"))

	# Breakable glowing part-drop pods
	var keep_drops: Array[Dictionary] = []
	for d: Dictionary in _part_drops:
		var dn: Node3D = d["node"] as Node3D
		if dn == null or not is_instance_valid(dn):
			continue
		dn.rotation.y += delta * 1.4
		dn.position = _wrapped(dn.position, _box * 1.25)
		d["hit_cd"] = maxf(0.0, float(d["hit_cd"]) - delta)
		if dn.position.distance_to(p_pos) < pickup_r + 0.45 and float(d["hit_cd"]) <= 0.0:
			var cracks: int = int(d["cracks"]) - 1
			d["cracks"] = cracks
			d["hit_cd"] = 0.45
			if cracks > 0:
				AudioSynth.play_bite()
				_vfx.spawn_sparkle_burst(dn.position, Color(0.55, 0.92, 1.0), 8, 3.5, 0.45)
				_add_camera_shake(0.16)
				_spawn_world_popup(dn.position + Vector3(0.0, 0.5, 0.0), "Knack!", Color(0.58, 0.96, 1.0), 17)
				var sh: Node3D = d["shell"] as Node3D
				if sh != null and is_instance_valid(sh):
					sh.scale = Vector3.ONE * 0.72
				_set_status("Kapsel angeknackst! Noch einmal rammen!")
				keep_drops.append(d)
			else:
				var pid: String = str(d["part_id"])
				GameState.unlock_part(pid)
				var pod_dna: int = _grant_dna(18, false)
				AudioSynth.play_dna()
				TouchInput.vibrate(24)
				_vfx.spawn_shockwave_ring(dn.position, Color(1.0, 0.88, 0.32), 0.4, 3.8, 0.65)
				_vfx.spawn_starburst_eat(dn.position, Color(1.0, 0.88, 0.35), 12)
				_add_camera_shake(0.28)
				_spawn_world_popup(dn.position + Vector3(0.0, 0.6, 0.0), "Teil! +%d" % pod_dna, Color(1.0, 0.92, 0.36), 20)
				_set_status("Teil frei: %s! Baue es im Editor an." % str(PartCatalog.get_part(pid).get("name", pid)))
				dn.queue_free()
		else:
			keep_drops.append(d)
	_part_drops = keep_drops


func _update_egg_clusters(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _feast.is_held():
		return
	var p_pos: Vector3 = _player.position
	var p_rad: float = 0.95 * _player.scale.x
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()

	for eg: Dictionary in _egg_clusters:
		var en: Node3D = eg["node"] as Node3D
		if en == null or not is_instance_valid(en):
			continue
		en.rotation.y += delta * 0.65
		en.position = _wrapped(en.position, _box * (1.0 if _region == CellRegions.Kind.NURSERY else 1.7))
		en.position.y = sin(_time * 2.0 + float(eg["phase"])) * 0.16
		if en.position.distance_to(p_pos) < p_rad + 0.85:
			eg["hp"] = float(eg["hp"]) - delta * 35.0
			if float(eg["hp"]) <= 0.0:
				_vfx.spawn_starburst_eat(en.position, Color(1.0, 0.86, 0.35), 11)
				AudioSynth.play_eat(false)
				TouchInput.vibrate(18)
				var egg_dna: int = _grant_dna(5, false)
				GameState.record_challenge_progress("cell_dna_feast", 1)
				_herb_eats += 1
				_carn_eats += 1
				_gain_growth(CellEcology.EGG_POINTS)
				_add_camera_shake(0.20)
				_spawn_world_popup(en.position + Vector3(0.0, 0.5, 0.0), "+%d DNA" % egg_dna, Color(1.0, 0.90, 0.36), 19)
				_apply_growth_scale(true)
				# Hatch a small baby herbivore cell or pop meat
				if _ai_cells.size() < 20:
					_spawn_ai_cell(rng, maxi(1, _growth_level - 1), en.position + Vector3(1.5, 0.0, 0.0))
				_set_status("Ei-Gelege +%d DNA" % egg_dna)
				# Respawn cluster elsewhere
				eg["hp"] = 25.0
				en.position = _hidden_spot(rng)


func _update_ai_cells(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var p_pos: Vector3 = _player.position
	var p_rad: float = 0.95 * _player.scale.x
	var player_bite: float = float(_stats.get("bite", 8)) + float(_stats.get("strike", 5))
	var active_clouds: Array[Dictionary] = _vfx.get_active_poison_clouds()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()

	var reach: float = CellEcology.reach(_growth_level)
	var newborn: Array[Dictionary] = []
	var listed: Dictionary = {}
	for ai: Dictionary in _ai_cells:
		listed[int(ai["uid"])] = true
	var keep_ai: Array[Dictionary] = []
	for ai: Dictionary in _ai_cells:
		if bool(ai.get("gone", false)):
			continue
		var node: Node3D = ai["node"] as Node3D
		if node == null or not is_instance_valid(node):
			var orphan_lbl: Label = ai.get("label", null) as Label
			if orphan_lbl != null and is_instance_valid(orphan_lbl):
				orphan_lbl.queue_free()
			continue

		var is_alpha: bool = bool(ai.get("is_alpha", false))
		var alpha_tier: int = int(ai.get("alpha_tier", 0))
		var tier: int = int(ai["tier"])
		var diet: String = str(ai["diet"])
		var base_sc: float = float(ai.get("base_scale", node.scale.x))
		var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator

		# Animate Alpha crimson-gold halo crown
		var halo: Node3D = ai.get("halo", null) as Node3D
		if halo != null and is_instance_valid(halo):
			halo.rotation.y += delta * 1.65
			var h_pulse: float = 1.0 + sin(_time * 4.2 + float(ai.get("phase", 0.0))) * 0.06
			halo.scale = Vector3(h_pulse, 1.0, h_pulse)

		var ring: Node3D = ai.get("ring", null) as Node3D
		if ring != null and is_instance_valid(ring):
			ring.visible = tier > _growth_level and node.position.y > -0.5

		# Check poison cloud damage & slow
		var slow_mult: float = 1.0
		for pc: Dictionary in active_clouds:
			var pc_pos: Vector3 = pc["pos"]
			var pc_rad: float = float(pc["cur_radius"])
			if node.position.distance_to(pc_pos) < pc_rad:
				ai["hp"] = float(ai["hp"]) - 18.0 * delta
				slow_mult = 0.45

		if float(ai["stun_timer"]) > 0.0:
			ai["stun_timer"] = float(ai["stun_timer"]) - delta
			ai["lunge_state"] = "idle"
			node.scale = node.scale.lerp(Vector3.ONE * base_sc, delta * 8.0)
			node.rotation.z = sin(_time * 28.0 + float(ai.get("phase", 0.0))) * 0.16
			if float(ai["hp"]) > 0.0:
				keep_ai.append(ai)
				continue

		node.rotation.z = lerpf(node.rotation.z, 0.0, delta * 8.0)
		var to_player: Vector3 = p_pos - node.position
		var dist: float = to_player.length()
		var to_player_dir: Vector3 = to_player / maxf(0.001, dist)
		var vel: Vector3 = ai["vel"] as Vector3
		vel.y = 0.0
		vel = _safe_norm(vel, Vector3.FORWARD)
		var spd: float = (3.4 if tier == _growth_level + 1 else 2.8) * slow_mult * reach
		if is_alpha:
			spd *= 1.08 + minf(0.42, float(alpha_tier) * 0.06)
		var target_scale: Vector3 = Vector3.ONE * base_sc
		var lunge_state: String = str(ai.get("lunge_state", "idle"))
		var ai_phase: float = float(ai.get("phase", 0.0))
		var is_panicking: bool = false

		if lunge_state == "telegraph":
			# Coiling telegraph before predator dash
			var lt: float = float(ai.get("lunge_timer", 0.0)) - delta
			ai["lunge_timer"] = lt
			var aim_dir: Vector3 = ai.get("lunge_dir", to_player_dir) as Vector3
			aim_dir.y = 0.0
			aim_dir = _safe_norm(aim_dir.lerp(to_player_dir, clampf(delta * 3.5, 0.0, 1.0)), _safe_norm(to_player_dir, Vector3.FORWARD))
			ai["lunge_dir"] = aim_dir
			vel = aim_dir
			spd = 0.45 * slow_mult
			target_scale = Vector3(base_sc * 1.24, base_sc * 1.10, base_sc * 0.72)
			if lt <= 0.0:
				ai["lunge_state"] = "dash"
				ai["lunge_timer"] = 0.48 if is_alpha else 0.42
				_vfx.spawn_bubble_trail(node.position - aim_dir * 0.5, 4)
				if anim != null:
					anim.trigger_emote("bite", 0.38)
		elif lunge_state == "dash":
			# High-speed predator lunge dash
			var dt_l: float = float(ai.get("lunge_timer", 0.0)) - delta
			ai["lunge_timer"] = dt_l
			var dash_dir: Vector3 = _safe_norm(ai.get("lunge_dir", vel) as Vector3, vel)
			dash_dir.y = 0.0
			dash_dir = _safe_norm(dash_dir, vel)
			vel = dash_dir
			spd *= 2.95 if is_alpha else 2.75
			target_scale = Vector3(base_sc * 0.80, base_sc * 0.88, base_sc * 1.36)
			var p_cd: float = float(ai.get("panic_bubble_cd", 0.0)) - delta
			if p_cd <= 0.0:
				ai["panic_bubble_cd"] = 0.09
				_vfx.spawn_panic_bubbles(node.position, dash_dir, 2)
			else:
				ai["panic_bubble_cd"] = p_cd
			if dt_l <= 0.0:
				ai["lunge_state"] = "idle"
				ai["lunge_cd"] = 2.4 if is_alpha else 3.2
		elif is_alpha:
			# Crowned Alpha relentlessly hunts the player with dramatic telegraphed lunges
			ai["lunge_cd"] = maxf(0.0, float(ai.get("lunge_cd", 1.8)) - delta)
			if dist < 34.0 * reach:
				vel = vel.lerp(to_player_dir, delta * 3.6)
				if float(ai["lunge_cd"]) <= 0.0 and dist < 11.5 * reach:
					ai["lunge_state"] = "telegraph"
					ai["lunge_timer"] = 0.52
					ai["lunge_dir"] = to_player_dir
					_vfx.spawn_alpha_warning_pulse(node.position, 2.0 * base_sc)
					if anim != null:
						anim.trigger_emote("charge", 0.48)
		elif diet == "herbivore":
			# Herbivores panic-dart with zig-zag evasion + bubble trails when player approaches
			if dist < 11.5 * reach and tier <= _growth_level:
				is_panicking = true
				var flee_base: Vector3 = -to_player_dir
				var side_vec: Vector3 = Vector3(-flee_base.z, 0.0, flee_base.x)
				var zig: float = sin(_time * 4.8 + ai_phase) * 0.48
				var flee_dir: Vector3 = _safe_norm(flee_base + side_vec * zig, _safe_norm(flee_base, Vector3.BACK))
				vel = vel.lerp(flee_dir, delta * 4.8)
				var dart_pulse: float = 1.0 + 0.55 * maxf(0.0, sin(_time * 7.5 + ai_phase))
				spd *= 1.35 * dart_pulse
		elif diet == "carnivore":
			# Predators hunt player with clear lunge telegraph + dash animation
			ai["lunge_cd"] = maxf(0.0, float(ai.get("lunge_cd", 2.0)) - delta)
			if dist < 13.0 * reach and tier >= _growth_level and _safe_timer <= 0.0:
				vel = vel.lerp(to_player_dir, delta * 3.2)
				if float(ai["lunge_cd"]) <= 0.0 and dist < 7.6 * reach:
					ai["lunge_state"] = "telegraph"
					ai["lunge_timer"] = 0.48
					ai["lunge_dir"] = to_player_dir
					_vfx.spawn_lunge_telegraph(node.position, 1.35 * base_sc)
					if anim != null:
						anim.trigger_emote("charge", 0.46)
			elif dist < 11.0 * reach and tier < _growth_level:
				is_panicking = true
				vel = vel.lerp(-to_player_dir, delta * 2.8)
				spd *= 1.25
			else:
				vel = _hunt_smaller_cell(ai, node, tier, vel, delta)
		else:
			ai["lunge_cd"] = maxf(0.0, float(ai.get("lunge_cd", 2.0)) - delta)
			if dist < 11.0 * reach:
				if tier > _growth_level and _safe_timer <= 0.0:
					vel = vel.lerp(to_player_dir, delta * 2.6)
					if float(ai["lunge_cd"]) <= 0.0 and dist < 6.8 * reach:
						ai["lunge_state"] = "telegraph"
						ai["lunge_timer"] = 0.46
						ai["lunge_dir"] = to_player_dir
						_vfx.spawn_lunge_telegraph(node.position, 1.25 * base_sc, Color(1.0, 0.55, 0.22))
						if anim != null:
							anim.trigger_emote("charge", 0.44)
				elif tier < _growth_level:
					is_panicking = true
					vel = vel.lerp(-to_player_dir, delta * 2.6)
					spd *= 1.22

		if is_panicking:
			var pb_cd: float = float(ai.get("panic_bubble_cd", 0.0)) - delta
			if pb_cd <= 0.0:
				ai["panic_bubble_cd"] = randf_range(0.16, 0.28)
				_vfx.spawn_panic_bubbles(node.position, vel, 2)
			else:
				ai["panic_bubble_cd"] = pb_cd

		node.scale = node.scale.lerp(target_scale, clampf(delta * 10.0, 0.0, 1.0))
		if anim != null:
			anim.is_swimming = true
			anim.move_speed = spd * (1.8 if is_panicking else 1.0)

		vel.y = 0.0
		var norm_vel: Vector3 = _safe_norm(vel, Vector3.FORWARD)
		ai["vel"] = norm_vel

		var flow: Vector3 = _sample_ocean_current(node.position) * 0.4
		if not flow.is_finite():
			flow = Vector3.ZERO
		node.position += (norm_vel * spd + flow) * delta
		var around: Vector3 = _wrapped(node.position, _box + 3.0)
		if around != node.position:
			node.position = around
			ai["lunge_state"] = "idle"
		node.rotation.y = lerp_angle(node.rotation.y, atan2(norm_vel.x, norm_vel.z), clampf(delta * 6.0, 0.0, 1.0))

		var hit_dist: float = p_rad + 0.72 * base_sc
		if dist < hit_dist and not _feast.is_held() and not (_safe_timer > 0.0 and (is_alpha or tier > _growth_level)):
			if is_alpha:
				# Skill-based Alpha duel: player deals bite damage & Alpha bites back
				ai["hp"] = float(ai["hp"]) - (16.0 + player_bite * 1.1) * delta * 3.0
				var alpha_dmg: float = (18.0 + float(alpha_tier) * 4.5) * delta * 1.8 * GameState.get_difficulty_damage_mult()
				_player_hp -= alpha_dmg
				_player_vel += to_player_dir * 5.8
				if not _player_vel.is_finite():
					_player_vel = Vector3.ZERO
				else:
					_player_vel = _player_vel.limit_length(24.0)
				if _thorns_damage > 0:
					ai["hp"] = float(ai["hp"]) - float(_thorns_damage) * delta * 3.8
					if _thorns_fx_cd <= 0.0:
						_thorns_fx_cd = 0.55
						_vfx.spawn_thorn_burst(node.position.lerp(p_pos, 0.5), 8)
						_spawn_world_popup(node.position + Vector3(0.0, 0.85, 0.0), "Dornen -%d" % _thorns_damage, Color(1.0, 0.54, 0.24), 16)
				if _player_bite_fx_cd <= 0.0:
					_player_bite_fx_cd = 0.28
					_vfx.spawn_sparkle_burst(node.position.lerp(p_pos, 0.5), Color(1.0, 0.80, 0.30), 6, 3.2, 0.30)
					_add_camera_shake(0.18)
				if _player_hurt_popup_cd <= 0.0:
					_player_hurt_popup_cd = 0.55
					TouchInput.vibrate(24)
					_vfx.spawn_meat_burst(p_pos, 4)
					_spawn_world_popup(p_pos + Vector3(0.0, 0.6, 0.0), "-%d" % maxi(1, int(round(alpha_dmg * 7.0))), Color(1.0, 0.34, 0.32), 18)
			elif tier <= _growth_level:
				ai["hp"] = float(ai["hp"]) - (18.0 + player_bite) * delta * 3.2
				if tier == _growth_level and diet == "carnivore":
					_player_hp -= 12.0 * delta * GameState.get_difficulty_damage_mult()
				if _player_bite_fx_cd <= 0.0:
					_player_bite_fx_cd = 0.28
					_vfx.spawn_sparkle_burst(node.position.lerp(p_pos, 0.5), Color(1.0, 0.86, 0.45), 4, 2.8, 0.28)
					_add_camera_shake(0.12)
					var p_anim: ProceduralAnimator = _player.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
					if p_anim != null:
						p_anim.trigger_emote("bite", 0.26)
			else:
				var dmg: float = (20.0 + 8.0 * float(tier - _growth_level)) * delta * GameState.get_difficulty_damage_mult()
				_player_hp -= dmg
				_player_vel += to_player_dir * 6.5
				if not _player_vel.is_finite():
					_player_vel = Vector3.ZERO
				else:
					_player_vel = _player_vel.limit_length(24.0)
				if _thorns_damage > 0:
					ai["hp"] = float(ai["hp"]) - float(_thorns_damage) * delta * 4.2
					if _thorns_fx_cd <= 0.0:
						_thorns_fx_cd = 0.52
						_vfx.spawn_thorn_burst(node.position.lerp(p_pos, 0.5), 7)
						_spawn_world_popup(node.position + Vector3(0.0, 0.65, 0.0), "-%d" % _thorns_damage, Color(1.0, 0.54, 0.24), 16)
				if _player_hurt_popup_cd <= 0.0:
					_player_hurt_popup_cd = 0.55
					TouchInput.vibrate(22)
					_add_camera_shake(0.24)
					_vfx.spawn_meat_burst(p_pos, 4)
					_spawn_world_popup(p_pos + Vector3(0.0, 0.6, 0.0), "-%d" % maxi(1, int(round(dmg * 8.0))), Color(1.0, 0.34, 0.32), 18)

			if _player_hp <= 0.0:
				_on_player_eaten(node)
				p_pos = _player.position

		if float(ai["hp"]) <= 0.0:
			SharedWorldManager.report_encounter(str(ai.get("player_id", "")), "defeated")
			var base_reward: int = int(ai["dna_reward"])
			if is_alpha:
				var defeat_pos: Vector3 = node.position
				GameState.cell_stay_tier = maxi(0, GameState.cell_stay_tier) + 1
				var alpha_dna: int = _grant_dna(base_reward, true)
				GameState.record_challenge_progress("cell_alpha_hunt", 1)
				GameState.record_challenge_progress("cell_dna_feast", 1)
				_carn_eats += 3
				if _growth_progress < 1.0:
					_guardians_beaten = maxi(_guardians_beaten, _growth_level)
				_gain_growth(CellEcology.GUARDIAN_POINTS)

				var unlocked_mut: String = ""
				var mut_order: Array[String] = ["ur_biolum", "ur_carapace", "ur_flagella"]
				for mut_id: String in mut_order:
					if GameState.unlock_ur_mutation(mut_id):
						unlocked_mut = mut_id
						break
				_recompute_player_stats(false)

				AudioSynth.play_milestone()
				AudioSynth.play_eat(true)
				TouchInput.vibrate(55)
				_vfx.spawn_alpha_defeat_burst(defeat_pos)
				_feast.tear(node, ai["tone"], _player)
				_trigger_eat_pop(1.0)
				_add_camera_shake(0.46)
				_spawn_world_popup(defeat_pos + Vector3(0.0, 0.9, 0.0), "ALPHA BESIEGT! +%d" % alpha_dna, Color(1.0, 0.84, 0.28), 23)
				if not unlocked_mut.is_empty():
					_vfx.spawn_ur_mutation_aura(_player.position)
					_spawn_world_popup(_player.position + Vector3(0.0, 1.35, 0.0), "Ur-Mutation!", Color(0.40, 1.0, 0.86), 22)
					_set_status("ALPHA besiegt! Ur-Mutation frei!")
				else:
					_set_status("ALPHA besiegt! +%d DNA" % alpha_dna)
				_apply_growth_scale(true)

				for m_i: int in range(3):
					if _foods.size() < 48:
						_spawn_food(rng, "meat", defeat_pos + Vector3(rng.randf_range(-1.4, 1.4), 0.0, rng.randf_range(-1.4, 1.4)))

				var a_lbl: Label = ai.get("label", null) as Label
				if a_lbl != null and is_instance_valid(a_lbl):
					a_lbl.queue_free()
				ai["label"] = null
				node.queue_free()
				_alpha_alive = false
				_alpha_spawn_timer = 26.0 if _growth_progress >= 1.0 else 2.5
				continue

			var reward: int = _grant_dna(base_reward, false)
			GameState.record_challenge_progress("cell_dna_feast", 1)
			_carn_eats += 2
			_gain_growth(CellEcology.prey_points(tier, _growth_level, str(_stats.get("diet", "omnivore"))))
			AudioSynth.play_eat(true)
			TouchInput.vibrate(25)
			_feast.tear(node, ai["tone"], _player)
			_vfx.spawn_meat_burst(node.position, 7)
			_vfx.spawn_starburst_eat(node.position, Color(1.0, 0.56, 0.34), 10)
			_vfx.spawn_sparkle_burst(node.position, Color(1.0, 0.84, 0.38), 7, 4.2, 0.50)
			_trigger_eat_pop(1.0)
			_add_camera_shake(0.26)
			_cam_zoom = minf(_cam_zoom, 0.86)
			_spawn_world_popup(_player.position + _aside(), "+%d DNA" % reward, Color(1.0, 0.90, 0.34), 20)
			_apply_growth_scale(true)
			# Drop a fresh meat chunk where defeated
			if _foods.size() < 46:
				_spawn_food(rng, "meat", node.position + Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6)))
			# A new layer may have replaced this cell while it was eaten
			if bool(ai.get("gone", false)):
				continue
			# Respawn AI cell away from player
			ai["hp"] = CellEcology.cell_hp(tier)
			ai["lunge_state"] = "idle"
			ai["lunge_cd"] = rng.randf_range(2.0, 4.0)
			node.scale = Vector3.ONE * base_sc
			node.position = _far_spot(rng)

		keep_ai.append(ai)
	# Cells that a new layer or a hatched egg added during the loop
	for ai: Dictionary in _ai_cells:
		if not bool(ai.get("gone", false)) and not listed.has(int(ai["uid"])):
			newborn.append(ai)
	keep_ai.append_array(newborn)
	_ai_cells = keep_ai


## Hunters also chase each other's prey, so the water lives without the player.
func _hunt_smaller_cell(hunter: Dictionary, node: Node3D, tier: int, vel: Vector3, delta: float) -> Vector3:
	var rest: float = maxf(0.0, float(hunter.get("feed_cd", 0.0)) - delta)
	hunter["feed_cd"] = rest
	if rest > 0.0:
		return vel
	var best: Dictionary = {}
	var best_d: float = 9.0 * CellEcology.reach(_growth_level)
	for other: Dictionary in _ai_cells:
		if int(other["tier"]) >= tier or bool(other.get("is_alpha", false)) or bool(other.get("gone", false)):
			continue
		var on: Node3D = other["node"] as Node3D
		if on == null or not is_instance_valid(on):
			continue
		var d: float = on.position.distance_to(node.position)
		if d < best_d:
			best = other
			best_d = d
	if best.is_empty():
		return vel
	var prey: Node3D = best["node"] as Node3D
	if best_d < 0.9 * float(hunter["base_scale"]) + 0.6 * float(best["base_scale"]):
		hunter["feed_cd"] = _rng.randf_range(9.0, 16.0)
		_feast.tear(prey, best["tone"], node)
		CellFeast._snap(node, "bite", 0.4)
		_vfx.spawn_meat_burst(prey.position, 5)
		if _foods.size() < 46:
			_spawn_food(_rng, "meat", prey.position)
		prey.position = _far_spot(_rng)
		best["hp"] = float(best["max_hp"])
		best["lunge_state"] = "idle"
		return vel
	return vel.lerp(_safe_norm(prey.position - node.position), clampf(delta * 2.6, 0.0, 1.0))


func _update_ai_labels() -> void:
	if _cam == null or not is_instance_valid(_cam) or _player == null or not is_instance_valid(_player) or _world_labels_layer == null or not is_instance_valid(_world_labels_layer):
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
	var safe_top: float = float(LayoutManager.safe_area_insets.get("top", 0.0))
	var safe_bottom: float = float(LayoutManager.safe_area_insets.get("bottom", 0.0))
	var top_guard_y: float = maxf(64.0, safe_top + 64.0)
	if _top_bar != null and is_instance_valid(_top_bar):
		var top_rect: Rect2 = _top_bar.get_global_rect()
		if top_rect.size.y > 1.0:
			top_guard_y = maxf(top_guard_y, top_rect.end.y + 8.0)
	var status_rect: Rect2 = Rect2()
	var check_status_rect: bool = false
	if _status_pill != null and is_instance_valid(_status_pill) and _status_pill.visible and _status_pill.modulate.a > 0.1:
		status_rect = _status_pill.get_global_rect()
		if status_rect.size.x > 1.0 and status_rect.size.y > 1.0:
			status_rect = status_rect.grow(4.0)
			check_status_rect = true
	var bottom_guard_y: float = vp.y - 24.0 - safe_bottom
	var p_pos: Vector3 = _player.position
	var rival_range: float = maxf(14.0, _sense_radius * 0.85)
	var alpha_range: float = maxf(26.0, _sense_radius * 1.35)
	for ai: Dictionary in _ai_cells:
		var lbl: Label = ai.get("label", null) as Label
		if lbl == null:
			continue
		if not is_instance_valid(lbl):
			ai["label"] = null
			continue
		var node: Node3D = ai.get("node", null) as Node3D
		if node == null or not is_instance_valid(node):
			lbl.visible = false
			continue
		var is_alpha: bool = bool(ai.get("is_alpha", false))
		var max_r: float = alpha_range if is_alpha else rival_range
		if node.position.distance_to(p_pos) > max_r:
			lbl.visible = false
			continue
		var world_p: Vector3 = node.position + Vector3(0.0, float(ai.get("base_scale", 1.0)) * 0.95 + 0.55, 0.0)
		var sp: Vector2 = GloopHUD.project_to_screen(_cam, world_p)
		if not sp.is_finite() or sp.x < 16.0 or sp.x > vp.x - 16.0 or sp.y < top_guard_y or sp.y > bottom_guard_y:
			lbl.visible = false
			continue
		var min_sz: Vector2 = lbl.get_combined_minimum_size()
		var lbl_pos: Vector2 = sp - min_sz * 0.5
		lbl_pos.x = clampf(lbl_pos.x, 8.0, maxf(8.0, vp.x - min_sz.x - 8.0))
		if lbl_pos.y < top_guard_y or lbl_pos.y + min_sz.y > bottom_guard_y:
			lbl.visible = false
			continue
		if check_status_rect and Rect2(lbl_pos, min_sz).intersects(status_rect):
			lbl.visible = false
			continue
		lbl.size = min_sz
		lbl.position = lbl_pos
		lbl.visible = true


func _update_radar() -> void:
	if _radar == null or _player == null:
		return
	var blips: Array[Dictionary] = []
	var p_pos: Vector3 = _player.position
	var p2: Vector2 = Vector2(p_pos.x, p_pos.z)

	for f: Dictionary in _foods:
		var fn: Node3D = f.get("node", null) as Node3D
		if fn == null or not is_instance_valid(fn):
			continue
		if fn.position.distance_to(p_pos) <= _sense_radius:
			var kind: String = str(f.get("kind", "plant"))
			var col: Color = Color(0.32, 0.96, 0.48, 0.85) if kind == "plant" else Color(1.0, 0.36, 0.38, 0.85)
			blips.append({"pos": Vector2(fn.position.x, fn.position.z), "color": col, "radius": 2.2})

	for ai: Dictionary in _ai_cells:
		var n: Node3D = ai.get("node", null) as Node3D
		if n == null or not is_instance_valid(n):
			continue
		var is_alpha: bool = bool(ai.get("is_alpha", false))
		if is_alpha or n.position.distance_to(p_pos) <= _sense_radius * 1.15:
			var acol: Color = Color(1.0, 0.80, 0.24, 1.0) if is_alpha else (Color(1.0, 0.36, 0.30, 0.90) if int(ai.get("tier", 1)) > _growth_level else Color(0.45, 0.92, 1.0, 0.85))
			var arad: float = 4.6 if (is_alpha and fmod(_time, 0.7) < 0.35) else (3.6 if is_alpha else 2.8)
			blips.append({"pos": Vector2(n.position.x, n.position.z), "color": acol, "radius": arad})

	for water: int in _race_marks:
		var start: Vector3 = SwimRules.start_of(water)
		if start.distance_to(p_pos) <= _sense_radius * 2.0:
			blips.append({"pos": Vector2(start.x, start.z), "color": SwimRace.NEXT, "radius": 3.6})

	for spot: Vector2 in (_traces.places() if _traces != null else []):
		blips.append({"pos": spot, "color": Color(0.56, 1.0, 0.88), "radius": 3.5})
	_radar.set_radar_data(p2, _player.rotation.y, blips, maxf(18.0, _sense_radius * 1.15))


func _add_camera_shake(amount: float) -> void:
	_cam_shake_amp = minf(0.85, maxf(_cam_shake_amp, amount))


## Room for a number beside the player, away from the jaws.
func _aside() -> Vector3:
	return Vector3(1.7 * _player_base_scale, 0.4, -1.5 * _player_base_scale)


func _spawn_world_popup(world_pos: Vector3, text: String, col: Color = Color(1.0, 0.94, 0.45), font_size: int = 18) -> void:
	if _canvas == null or _cam == null:
		return
	var screen_pos: Vector2 = GloopHUD.project_to_screen(_cam, world_pos)
	GloopHUD.spawn_floating_text(_canvas, screen_pos, text, col, font_size)


func _update_camera(delta: float) -> void:
	if _cam == null or _player == null:
		return
	var portrait_view: bool = _is_narrow or LayoutManager.is_portrait
	var portrait_h_boost: float = 4.2 if portrait_view else 0.0
	var portrait_fov_boost: float = 3.0 if portrait_view else 0.0
	var sense_mult: float = float(_ur_bonuses.get("sense_mult", 1.0))
	var target_h: float = CellEcology.camera_height(_growth_level) + float(_vision_tier) * 0.65 + (sense_mult - 1.0) * 5.0 + portrait_h_boost
	if not _rise.is_holding():
		_cam_height = lerpf(_cam_height, target_h * _pinch, 1.0 - exp(-delta * 2.5))
	var target_fov: float = clampf(68.0 + float(_vision_tier) * 2.2 + (sense_mult - 1.0) * 14.0 + portrait_fov_boost, 68.0, 84.0)
	_cam_fov = lerpf(_cam_fov, target_fov, delta * 2.5)
	_cam_zoom = lerpf(_cam_zoom, _feast.closeness() * _rise.closeness(), 1.0 - exp(-delta * (5.0 if _feast.is_held() or _rise.is_running() else 2.6)))
	_cam.fov = minf(92.0, _cam_fov * _cam_zoom)
	# Look ahead in the direction of travel, so there is more to see where the cell is going.
	var ahead: Vector3 = (_player_vel * 0.34).limit_length(_cam_height * 0.24)
	ahead.y = 0.0
	_lead = _lead.lerp(ahead, 1.0 - exp(-delta * 1.9))
	var focus: Vector3 = _player.position + _lead
	var desired: Vector3 = focus + Vector3(0.0, _cam_height, _cam_height * 0.20)
	var shake_off: Vector3 = Vector3.ZERO
	if _cam_shake_amp > 0.005:
		_cam_shake_time += delta * 46.0
		shake_off = Vector3(
			sin(_cam_shake_time * 1.13) * _cam_shake_amp,
			cos(_cam_shake_time * 1.47) * _cam_shake_amp * 0.45,
			sin(_cam_shake_time * 1.71) * _cam_shake_amp
		)
		_cam_shake_amp = lerpf(_cam_shake_amp, 0.0, clampf(delta * 10.5, 0.0, 1.0))
	else:
		_cam_shake_amp = 0.0
	_cam_at = desired if _cam_at == Vector3.INF else _cam_at.lerp(desired, 1.0 - exp(-delta * 7.0))
	_cam.position = _cam_at + shake_off
	# A fixed tilt: only the place moves, so the picture never rocks.
	_cam.rotation = Vector3(-atan2(1.0, 0.20), 0.0, 0.0)


func _on_pinch_zoom(z_delta: float) -> void:
	_pinch = clampf(_pinch - z_delta * 0.16, 0.72, 1.45)


func _build_ui() -> void:
	_canvas = CanvasLayer.new()
	_canvas.layer = 12
	add_child(_canvas)

	_world_labels_layer = Control.new()
	_world_labels_layer.name = "WorldLabelsLayer"
	_world_labels_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_world_labels_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_world_labels_layer)
	for ai: Dictionary in _ai_cells:
		var t_txt: String = str(ai.get("tag_text", ""))
		var existing_lbl: Variant = ai.get("label", null)
		if not t_txt.is_empty() and (existing_lbl == null or not is_instance_valid(existing_lbl)):
			var t_col_v: Variant = ai.get("tag_color", Color(0.76, 0.94, 1.0))
			var t_col: Color = t_col_v as Color if t_col_v is Color else Color(0.76, 0.94, 1.0)
			ai["label"] = _create_floating_tag_label(t_txt, t_col)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_root_margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_margin.add_child(vbox)

	# Top HUD wrapped in a right-padded MarginContainer so it never collides with top-right gear button
	_top_hud_margin = MarginContainer.new()
	_top_hud_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_hud_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_hud_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	vbox.add_child(_top_hud_margin)

	_top_bar = HFlowContainer.new()
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var init_narrow_sep: int = 5 if LayoutManager.is_narrow_phone() else 6
	_top_bar.add_theme_constant_override("h_separation", init_narrow_sep)
	_top_bar.add_theme_constant_override("v_separation", init_narrow_sep)
	_top_hud_margin.add_child(_top_bar)

	_dna_chip = GloopHUD.make_compact_stat_chip("dna", "%d" % GameState.dna_points, UITheme.ACCENT_AMBER)
	_polish_chip_style(_dna_chip)
	_top_bar.add_child(_dna_chip["panel"] as Control)

	_diet_chip = GloopHUD.make_compact_stat_chip("leaf", "Alles 0/0", UITheme.ACCENT_CYAN)
	_polish_chip_style(_diet_chip)
	var d_init_panel: Control = _diet_chip.get("panel", null) as Control
	if d_init_panel != null:
		var d_row: HBoxContainer = d_init_panel.get_child(0) as HBoxContainer
		var meat_ic: Texture2D = AssetLib.icon("meat", 16)
		if d_row != null and meat_ic != null:
			var meat_rect: TextureRect = TextureRect.new()
			meat_rect.name = "OmniMeatIcon"
			meat_rect.texture = meat_ic
			meat_rect.custom_minimum_size = Vector2(16.0, 16.0)
			meat_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			meat_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			meat_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			d_row.add_child(meat_rect)
			d_row.move_child(meat_rect, 1)
		_top_bar.add_child(d_init_panel)

	_growth_chip = GloopHUD.make_compact_progress_chip("egg", "S1 0%" if LayoutManager.is_narrow_phone() else "St.1 · 0%", UITheme.ACCENT_CYAN, 80.0)
	_polish_chip_style(_growth_chip)
	var growth_panel: Control = _growth_chip.get("panel", null) as Control
	if growth_panel != null:
		growth_panel.custom_minimum_size = Vector2(96.0 if LayoutManager.is_narrow_phone() else 120.0, 34.0)
		_top_bar.add_child(growth_panel)

	_hp_chip = GloopHUD.make_compact_progress_chip("heart", "100%", UITheme.ACCENT_GREEN, 72.0)
	_polish_chip_style(_hp_chip)
	_top_bar.add_child(_hp_chip["panel"] as Control)

	_run_chip = GloopHUD.make_compact_stat_chip("star", "0:00", UITheme.ACCENT_PURPLE)
	_polish_chip_style(_run_chip)
	_top_bar.add_child(_run_chip["panel"] as Control)

	_status_pill = PanelContainer.new()
	_status_pill.name = "InfoPill"
	_status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var info_sb: StyleBoxFlat = StyleBoxFlat.new()
	info_sb.bg_color = Color(0.024, 0.088, 0.106, 0.82)
	info_sb.border_color = Color(0.36, 0.95, 0.88, 0.48)
	info_sb.set_border_width_all(1)
	info_sb.border_blend = true
	UITheme._apply_drop_shape(info_sb, 12)
	info_sb.corner_detail = 12
	info_sb.anti_aliasing = true
	info_sb.anti_aliasing_size = 1.2
	info_sb.content_margin_left = 10
	info_sb.content_margin_right = 10
	info_sb.content_margin_top = 5
	info_sb.content_margin_bottom = 5
	info_sb.shadow_color = Color(0.01, 0.04, 0.09, 0.46)
	info_sb.shadow_size = 6
	info_sb.shadow_offset = Vector2(0.0, 2.0)
	_status_pill.add_theme_stylebox_override("panel", info_sb)
	_status_pill.modulate.a = 0.0
	_status_pill.visible = false
	vbox.add_child(_status_pill)

	var info_row: HBoxContainer = HBoxContainer.new()
	info_row.name = "InfoPillRow"
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_theme_constant_override("separation", 6)
	_status_pill.add_child(info_row)

	var info_ic_tex: Texture2D = AssetLib.icon("dna", 16)
	if info_ic_tex != null:
		var info_ic: TextureRect = TextureRect.new()
		info_ic.name = "InfoPillIcon"
		info_ic.texture = info_ic_tex
		info_ic.custom_minimum_size = Vector2(16.0, 16.0)
		info_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		info_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		info_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_row.add_child(info_ic)

	_status_lbl = Label.new()
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", Color(0.90, 0.99, 0.98, 1.0))
	_status_lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.05, 0.12, 0.92))
	_status_lbl.add_theme_constant_override("outline_size", 2)
	_status_lbl.add_theme_color_override("font_shadow_color", Color(0.01, 0.04, 0.09, 0.65))
	_status_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.text = ""
	info_row.add_child(_status_lbl)

	# Bottom-left Biolume Sense Radar (compact & clear of thumb arc on every viewport)
	_radar_margin = MarginContainer.new()
	_radar_margin.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_radar_margin.grow_horizontal = Control.GROW_DIRECTION_END
	_radar_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_radar_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_radar_margin)
	_rebuild_radar()

	# Bottom-right Ergonomic Thumb-Arc Action Orbs
	_thumb_dock_margin = MarginContainer.new()
	_thumb_dock_margin.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_thumb_dock_margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_thumb_dock_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_thumb_dock_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_thumb_dock_margin)
	_rebuild_thumb_dock()

	_race_btn = UITheme.make_primary_button("Wettschwimmen", Vector2(190.0, 52.0), "boost")
	_race_btn.visible = false
	_race_btn.pressed.connect(func() -> void: _start_race(_race_near))
	_canvas.add_child(_race_btn)

	# Smooth fade overlay for Landfall transition
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.82, 0.96, 1.0, 0.0)
	_fade_rect.visible = false
	_canvas.add_child(_fade_rect)


func _rebuild_radar() -> void:
	if _radar_margin == null:
		return
	if _radar != null and is_instance_valid(_radar):
		_radar.queue_free()
		_radar = null
	var r_sz: float = 64.0 if _is_narrow else 82.0
	_radar = GloopHUD.RadarMinimap.new(Vector2(r_sz, r_sz), UITheme.ACCENT_CYAN)
	_radar_margin.add_child(_radar)


func _boost() -> void:
	if _boost_cd > 0.0 or _intro_active or _landfall_active or _player == null or not is_instance_valid(_player):
		return
	if _race != null and not _race.may_swim():
		return
	_boost_cd = 2.4 * _dash_cd_mult
	if not _player_vel.is_finite():
		_player_vel = Vector3.ZERO
	var fwd: Vector3 = Vector3(sin(_player.rotation.y), 0.0, cos(_player.rotation.y))
	_player_vel += fwd * (11.5 * _swim_speed_mult * (1.0 if _race == null else CellEcology.reach(_growth_level)))
	_cam_zoom = 1.10
	_water.wave(_player.position, 1.3, 5.5 * _player_base_scale, 0.9)
	_vfx.spawn_bubble_trail(_player.position - fwd * 0.6, 7)
	AudioSynth.play_dodge()
	TouchInput.vibrate(16)


func _rebuild_thumb_dock() -> void:
	if _thumb_dock_margin == null:
		return
	if _thumb_dock != null and is_instance_valid(_thumb_dock):
		_thumb_dock.queue_free()
		_thumb_dock = null

	var narrow_ui: bool = _is_narrow or LayoutManager.is_portrait or LayoutManager.is_narrow_phone()
	var orb_d: float = 52.0 if narrow_ui else 58.0
	_boost_orb = UITheme.make_action_orb("boost", "Schub", UITheme.ACCENT_CYAN, orb_d)
	_boost_orb.pressed.connect(_boost)

	_poison_orb = UITheme.make_action_orb("poison", "Gift", UITheme.ACCENT_GREEN, orb_d)
	_poison_orb.pressed.connect(func() -> void:
		if not _has_part("cell_poison"):
			AudioSynth.play_click()
			_set_status("Für Gift brauchst du die Gift-Drüse. Knacke Kapseln und baue sie im Editor an.")
			return
		if _special_cd <= 0.0 and not _intro_active and not _landfall_active and _player != null and is_instance_valid(_player):
			_special_cd = 3.8
			AudioSynth.play_poison()
			if _vfx != null and is_instance_valid(_vfx):
				_vfx.spawn_poison_cloud(_player.position, 4.4, 3.8)
			_set_status("Giftwolke freigesetzt!")
	)

	_shock_orb = UITheme.make_action_orb("shock", "Schock", UITheme.ACCENT_BLUE, orb_d)
	_shock_orb.pressed.connect(func() -> void:
		if not _has_part("cell_electric"):
			AudioSynth.play_click()
			_set_status("Für Schock brauchst du das Elektro-Organ. Knacke Kapseln und baue es im Editor an.")
			return
		if _special_cd <= 0.0 and not _intro_active and not _landfall_active and _player != null and is_instance_valid(_player):
			_special_cd = 4.0
			AudioSynth.play_electric()
			if _vfx != null and is_instance_valid(_vfx):
				_vfx.spawn_shockwave_ring(_player.position, Color(0.35, 0.96, 1.0), 0.6, 6.8, 0.55)
			_add_camera_shake(0.28)
			var hits: int = 0
			for ai: Dictionary in _ai_cells:
				var n: Node3D = ai["node"] as Node3D
				if n == null or not is_instance_valid(n):
					continue
				if n.position.distance_to(_player.position) < 7.2:
					ai["stun_timer"] = 3.0
					ai["hp"] = float(ai["hp"]) - 24.0
					if _vfx != null and is_instance_valid(_vfx):
						_vfx.spawn_electric_arc(_player.position, n.position, 0.42)
						_vfx.spawn_electric_shock_burst(n.position, Color(0.42, 0.96, 1.0), 10)
					_spawn_world_popup(n.position + Vector3(0.0, 0.55, 0.0), "Schock!", Color(0.45, 0.96, 1.0), 18)
					hits += 1
			var shock_msg: String = "Elektro-Impuls trifft keine Zelle!" if hits == 0 else ("Elektro-Impuls trifft 1 Zelle!" if hits == 1 else "Elektro-Impuls trifft %d Zellen!" % hits)
			_set_status(shock_msg)
	)

	_poison_orb.modulate.a = 1.0 if _has_part("cell_poison") else 0.42
	_shock_orb.modulate.a = 1.0 if _has_part("cell_electric") else 0.42

	_editor_orb = UITheme.make_action_orb("paint", "Editor", UITheme.ACCENT_AMBER, orb_d)
	_editor_orb.pressed.connect(func() -> void:
		GameState.open_editor("cell", GameState.Stage.CELL)
	)

	var g_pct: int = int(round(_growth_progress * 100.0))
	var land_ready: bool = _is_landfall_ready()
	var lf_lbl: String = "LAND!" if land_ready else "%d%%" % g_pct
	_evolve_btn = UITheme.make_action_orb("play" if land_ready else "egg", lf_lbl, UITheme.ACCENT_GREEN, orb_d)
	_evolve_btn.pressed.connect(_finish_cell_stage)

	var arc_orbs: Array[Button] = [_shock_orb, _boost_orb, _poison_orb, _evolve_btn]
	var arc_r: float = 162.0 if narrow_ui else 176.0
	var arc_start_deg: float = -178.0
	var arc_end_deg: float = -88.0
	_thumb_dock = UITheme.make_thumb_arc_dock(arc_orbs, arc_r, arc_start_deg, arc_end_deg)
	# Enforce exact arc radius (UITheme.make_thumb_arc_dock caps narrow base_r at 114px,
	# which causes the "Schub" pill label to graze the top rim of the "Schock" orb).
	var dock_w: float = arc_r + orb_d + 12.0
	var dock_h: float = arc_r + orb_d + 12.0
	_thumb_dock.custom_minimum_size = Vector2(dock_w, dock_h)
	_thumb_dock.size = Vector2(dock_w, dock_h)
	var dock_origin: Vector2 = Vector2(dock_w - orb_d * 0.5 - 6.0, dock_h - orb_d * 0.5 - 6.0)
	var arc_count: int = arc_orbs.size()
	for i: int in range(arc_count):
		var orb_btn: Button = arc_orbs[i]
		if orb_btn == null:
			continue
		var ow: float = maxf(orb_btn.custom_minimum_size.x, orb_btn.size.x)
		var oh: float = maxf(orb_btn.custom_minimum_size.y, orb_btn.size.y)
		if ow <= 0.0:
			ow = orb_d
		if oh <= 0.0:
			oh = orb_d
		var t_arc: float = 0.5 if arc_count == 1 else float(i) / float(arc_count - 1)
		var ang_arc: float = deg_to_rad(lerpf(arc_start_deg, arc_end_deg, t_arc))
		var orb_center: Vector2 = dock_origin + Vector2(cos(ang_arc), sin(ang_arc)) * arc_r
		orb_btn.position = orb_center - Vector2(ow * 0.5, oh * 0.5)
	var ed_w: float = maxf(_editor_orb.custom_minimum_size.x, _editor_orb.size.x)
	var ed_h: float = maxf(_editor_orb.custom_minimum_size.y, _editor_orb.size.y)
	if ed_w <= 0.0:
		ed_w = orb_d
	if ed_h <= 0.0:
		ed_h = orb_d
	_editor_orb.mouse_filter = Control.MOUSE_FILTER_STOP
	_editor_orb.position = dock_origin - Vector2(ed_w * 0.5, ed_h * 0.5)
	_thumb_dock.add_child(_editor_orb)
	_thumb_dock_margin.add_child(_thumb_dock)
	call_deferred("_refresh_hud_exclusions")


func _refresh_hud_exclusions() -> void:
	if not is_inside_tree():
		return
	var rects: Array[Rect2] = []
	if _thumb_dock != null and is_instance_valid(_thumb_dock):
		var dr: Rect2 = _thumb_dock.get_global_rect()
		if dr.size.x > 1.0 and dr.size.y > 1.0:
			rects.append(dr.grow(6.0))
	if _top_bar != null and is_instance_valid(_top_bar):
		var tr: Rect2 = _top_bar.get_global_rect()
		if tr.size.x > 1.0 and tr.size.y > 1.0:
			rects.append(tr.grow(4.0))
	if _race_btn != null and _race_btn.visible:
		rects.append(_race_btn.get_global_rect().grow(6.0))
	TouchInput.set_hud_exclusion_rects(rects)


## Whenever no message is up, the pill names the next concrete step.
func _show_goal() -> void:
	if _status_lbl == null:
		return
	var goal: String = "Ziel: Tippe auf LAND! und verlasse das Meer"
	if not _is_landfall_ready():
		var diet: String = str(_stats.get("diet", "omnivore"))
		var food: String = "Friss"
		if diet == "herbivore":
			food = "Friss Pflanzen"
		elif diet == "carnivore":
			food = "Friss Fleisch"
		if _alpha_alive:
			goal = "Ziel: Besiege den Wächter – er versperrt den Weg nach oben"
		else:
			goal = "%s %d/5 · %s und wachse (%d %%)" % [CellLayers.layer_name(_growth_level), _growth_level, food, int(floorf(CellEcology.stage_share(_growth_progress) * 100.0))]
	if _status_lbl.text != goal:
		_status_lbl.text = goal
		_fit_status_pill_width()
	_status_lbl.modulate.a = 1.0
	if _status_pill != null:
		_status_pill.visible = true
		_status_pill.modulate.a = 0.82


func _is_landfall_ready() -> bool:
	return _growth_progress >= 1.0 or GameState.has_milestone("cell_complete")


func _finish_cell_stage() -> void:
	if _landfall_active:
		return
	if not _is_landfall_ready():
		AudioSynth.play_click()
		_set_status("Für den Landgang musst du noch wachsen: %d %% von 100 %%." % int(floorf(_growth_progress * 100.0)))
		return
	if DisplayServer.get_name() == "headless":
		_complete_landfall_now()
		return
	_landfall_active = true
	_landfall_timer = 0.0
	AudioSynth.play_evolve()
	if _player != null:
		_vfx.spawn_shockwave_ring(_player.position, Color(1.0, 0.92, 0.45), 0.6, 8.0, 1.2)
	_set_status("Aufstieg an die Wasseroberfläche – Landgang beginnt!")


func _complete_landfall_now() -> void:
	var t_col: int = compute_diet_trait(_herb_eats, _carn_eats)
	GameState.record_trait("cell", t_col)
	GameState.add_dna(40)
	GameState.add_timeline_event("Landgang abgeschlossen! Konsequenz: %s" % GameState.get_trait_label(int(GameState.consequence_history.get("cell", GameState.TraitColor.BLUE))))
	AudioSynth.play_evolve()
	SaveManager.save_game(0)
	_run_closed = true
	GameState.clear_stage_run(GameState.Stage.CELL)
	GameState.play_story_cutscene("landfall", GameState.Stage.CREATURE)


func _polish_chip_style(chip: Dictionary) -> void:
	if chip.is_empty():
		return
	var panel: PanelContainer = chip.get("panel", null) as PanelContainer
	if panel != null:
		var sb: StyleBoxFlat = panel.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.bg_color = Color(0.024, 0.088, 0.106, 0.90)
			sb.border_blend = true
			sb.corner_detail = 12
			sb.anti_aliasing = true
			sb.anti_aliasing_size = 1.2
	var bar: ProgressBar = chip.get("bar", null) as ProgressBar
	if bar != null:
		var bg_sb: StyleBoxFlat = bar.get_theme_stylebox("background") as StyleBoxFlat
		if bg_sb != null:
			bg_sb.border_blend = true
			bg_sb.corner_detail = 12
		var fill_sb: StyleBoxFlat = bar.get_theme_stylebox("fill") as StyleBoxFlat
		if fill_sb != null:
			fill_sb.border_blend = true
			fill_sb.corner_detail = 12


func _fit_status_pill_width() -> void:
	if _status_lbl == null:
		return
	var vp: Vector2 = LayoutManager.viewport_size
	var safe_l: float = float(LayoutManager.safe_area_insets.get("left", 0.0))
	var safe_r: float = float(LayoutManager.safe_area_insets.get("right", 0.0))
	var max_inner_w: float = maxf(160.0, vp.x - safe_l - safe_r - 68.0)
	var fsz: int = 12 if _is_narrow else 13
	var fnt: Font = _status_lbl.get_theme_font("font")
	var txt_w: float = fnt.get_string_size(_status_lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x if fnt != null else 220.0
	_status_lbl.custom_minimum_size = Vector2(minf(max_inner_w, maxf(80.0, ceilf(txt_w) + 4.0)), 0.0)


func _on_world_event(event_text: String) -> void:
	var clean: String = event_text.strip_edges()
	if clean.is_empty() or _intro_active:
		return
	_set_status("● %s" % clean)


func _set_status(msg: String) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.modulate.a = 1.0
		_fit_status_pill_width()
	if _status_pill != null:
		var has_msg: bool = not msg.is_empty()
		_status_pill.visible = has_msg
		_status_pill.modulate.a = 1.0 if has_msg else 0.0
	_status_fade_timer = 3.2 if not msg.is_empty() else 0.0


func _is_micro_run_ready_for_editor() -> bool:
	var mr_v: Variant = GameState.get("micro_run")
	if mr_v is Dictionary:
		var mr: Dictionary = mr_v as Dictionary
		if mr.has("ready_for_editor"):
			return bool(mr.get("ready_for_editor", false))
	return _run_dna_gained >= 35 or _run_elapsed >= 180.0 or _run_alphas_defeated >= 1


func _update_hud() -> void:
	GloopHUD.update_stat_chip(_dna_chip, "%d" % GameState.dna_points, UITheme.ACCENT_AMBER)

	var t: int = compute_diet_trait(_herb_eats, _carn_eats)
	var diet_short: String = "Alles"
	var diet_acc: Color = UITheme.ACCENT_CYAN
	var diet_icon_name: String = "leaf"
	if t == GameState.TraitColor.GREEN:
		diet_short = "Grün"
		diet_acc = UITheme.ACCENT_GREEN
		diet_icon_name = "leaf"
	elif t == GameState.TraitColor.RED:
		diet_short = "Rot"
		diet_acc = UITheme.ACCENT_RED
		diet_icon_name = "meat"
	var diet_txt: String = "%d/%d" % [_herb_eats, _carn_eats] if _is_narrow else "%s %d/%d" % [diet_short, _herb_eats, _carn_eats]
	GloopHUD.update_stat_chip(_diet_chip, diet_txt, diet_acc)
	if t != _last_diet_trait and not _diet_chip.is_empty():
		_last_diet_trait = t
		var dpanel: Control = _diet_chip.get("panel", null) as Control
		if dpanel != null:
			var d_icon: TextureRect = dpanel.find_child("Icon", true, false) as TextureRect
			if d_icon != null:
				d_icon.texture = AssetLib.icon(diet_icon_name, 16 if t == GameState.TraitColor.BLUE else 20)
				d_icon.custom_minimum_size = Vector2(16.0, 16.0) if t == GameState.TraitColor.BLUE else Vector2(20.0, 20.0)
			var omni_meat: TextureRect = dpanel.find_child("OmniMeatIcon", true, false) as TextureRect
			if omni_meat != null:
				omni_meat.visible = (t == GameState.TraitColor.BLUE)

	var g_pct: int = int(round(_growth_progress * 100.0))
	var narrow_growth: bool = _is_narrow or LayoutManager.is_narrow_phone()
	var g_txt: String = "S%d %d%%" % [_growth_level, g_pct] if narrow_growth else "St.%d · %d%%" % [_growth_level, g_pct]
	GloopHUD.update_stat_chip(_growth_chip, g_txt, UITheme.ACCENT_CYAN)
	if g_pct != _last_growth_pct and not _growth_chip.is_empty():
		_last_growth_pct = g_pct
		var g_bar: ProgressBar = _growth_chip.get("bar", null) as ProgressBar
		if g_bar != null:
			g_bar.value = float(g_pct)

	var hp_pct: int = int(round((_player_hp / maxf(1.0, _player_max_hp)) * 100.0))
	var hp_acc: Color = UITheme.ACCENT_RED if hp_pct < 35 else UITheme.ACCENT_GREEN
	GloopHUD.update_stat_chip(_hp_chip, "%d%%" % hp_pct, hp_acc)
	if hp_pct != _last_hp_pct and not _hp_chip.is_empty():
		_last_hp_pct = hp_pct
		var hp_bar: ProgressBar = _hp_chip.get("bar", null) as ProgressBar
		if hp_bar != null:
			hp_bar.value = float(hp_pct)

	# Icon-first 3-5 min micro-run pill
	var run_sec: int = int(floorf(_run_elapsed))
	var ready_editor: bool = _is_micro_run_ready_for_editor()
	if run_sec != _last_run_sec and not _run_chip.is_empty():
		_last_run_sec = run_sec
		var mins: int = run_sec / 60
		var secs: int = run_sec % 60
		var run_txt: String = "%d:%02d" % [mins, secs]
		if _run_alphas_defeated > 0:
			run_txt = "%s · A%d" % [run_txt, _run_alphas_defeated]
		elif ready_editor:
			run_txt = "%s · Evo" % run_txt
		var run_acc: Color = UITheme.ACCENT_AMBER if ready_editor else UITheme.ACCENT_PURPLE
		GloopHUD.update_stat_chip(_run_chip, run_txt, run_acc)

	UITheme.set_orb_cooldown(_boost_orb, _boost_cd)
	UITheme.set_orb_cooldown(_poison_orb, _special_cd)
	UITheme.set_orb_cooldown(_shock_orb, _special_cd)

	if _editor_orb != null:
		UITheme.set_orb_active(_editor_orb, ready_editor, UITheme.ACCENT_AMBER)
		UITheme.set_orb_pulse(_editor_orb, ready_editor)

	if _evolve_btn != null:
		var ready_landfall: bool = _is_landfall_ready()
		var orb_lbl: Label = _evolve_btn.get_node_or_null("OrbLabel") as Label
		var desired_txt: String = "LAND!" if ready_landfall else "%d%%" % g_pct
		if orb_lbl != null and orb_lbl.text != desired_txt:
			orb_lbl.text = desired_txt
		UITheme.set_orb_active(_evolve_btn, ready_landfall, UITheme.ACCENT_AMBER)
		UITheme.set_orb_pulse(_evolve_btn, ready_landfall)


func _on_layout_changed(info: Dictionary) -> void:
	if _root_margin != null:
		LayoutManager.apply_safe_margins(_root_margin, 10)
	var vp: Vector2 = info.get("viewport_size", Vector2(1280.0, 720.0)) as Vector2
	var was_narrow: bool = _is_narrow
	_is_narrow = bool(info.get("is_portrait", false)) or vp.x < 640.0
	if _top_hud_margin != null:
		_top_hud_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	if _top_bar != null:
		var bar_sep: int = 5 if (_is_narrow or LayoutManager.is_narrow_phone()) else 6
		_top_bar.add_theme_constant_override("h_separation", bar_sep)
		_top_bar.add_theme_constant_override("v_separation", bar_sep)
	if _time <= 0.05 and (_is_narrow or LayoutManager.is_portrait):
		var init_sense_mult: float = float(_ur_bonuses.get("sense_mult", 1.0))
		_cam_height = CellEcology.camera_height(_growth_level) + float(_vision_tier) * 0.65 + (init_sense_mult - 1.0) * 5.0 + 4.2
		_cam_fov = clampf(68.0 + float(_vision_tier) * 2.2 + (init_sense_mult - 1.0) * 14.0 + 3.0, 68.0, 84.0)
		if _cam != null and _player != null:
			_cam.fov = _cam_fov
			_cam.position = _player.position + Vector3(0.0, _cam_height, 2.2)
			_cam.look_at(_player.position)
	if _radar_margin != null:
		var safe_l: int = int(round(float(LayoutManager.safe_area_insets.get("left", 0.0))))
		var safe_b_r: int = int(round(float(LayoutManager.safe_area_insets.get("bottom", 0.0))))
		_radar_margin.add_theme_constant_override("margin_left", 12 + safe_l)
		_radar_margin.add_theme_constant_override("margin_bottom", 18 + safe_b_r)
	if _thumb_dock_margin != null:
		var safe_r: int = int(round(float(LayoutManager.safe_area_insets.get("right", 0.0))))
		var safe_b: int = int(round(float(LayoutManager.safe_area_insets.get("bottom", 0.0))))
		_thumb_dock_margin.add_theme_constant_override("margin_right", 12 + safe_r)
		_thumb_dock_margin.add_theme_constant_override("margin_bottom", 28 + safe_b)
	var compact_chips: bool = _is_narrow or LayoutManager.is_narrow_phone()
	if not _growth_chip.is_empty():
		var g_panel: Control = _growth_chip.get("panel", null) as Control
		if g_panel != null:
			g_panel.custom_minimum_size = Vector2(96.0 if compact_chips else 120.0, 34.0)
		var g_bar: ProgressBar = _growth_chip.get("bar", null) as ProgressBar
		if g_bar != null:
			g_bar.custom_minimum_size = Vector2(60.0 if compact_chips else 80.0, 7.0)
	if not _hp_chip.is_empty():
		var hp_bar: ProgressBar = _hp_chip.get("bar", null) as ProgressBar
		if hp_bar != null:
			hp_bar.custom_minimum_size = Vector2(60.0 if compact_chips else 72.0, 7.0)
	if was_narrow != _is_narrow:
		if _radar_margin != null:
			_rebuild_radar()
		if _thumb_dock_margin != null:
			_rebuild_thumb_dock()
	if _status_lbl != null:
		_status_lbl.add_theme_font_size_override("font_size", 12 if _is_narrow else 13)
		_fit_status_pill_width()
	if _race_btn != null:
		_place_race_btn()
	if _race != null:
		_show_soup(false)
	_last_run_sec = -1
	_update_hud()
	_update_radar()
	call_deferred("_refresh_hud_exclusions")


# --- Swim races ---------------------------------------------------------------------------------

func _stored_swims() -> Dictionary:
	var out: Dictionary = {}
	for water: int in _swims:
		out[str(water)] = {"time": _swims[water]["run"]["time"], "track": SwimRules.to_rows(_swims[water]["run"]["track"]), "place": _swims[water]["place"]}
	return out


func _restore_swims(raw: Variant) -> void:
	if not (raw is Dictionary):
		return
	var from_save: Dictionary = {}
	for water: int in range(CellRegions.NAMES.size()):
		var saved: Variant = (raw as Dictionary).get(str(water))
		if saved is Dictionary:
			var run: Dictionary = SwimRules.clean_run(water, (saved as Dictionary).get("time"), SwimRules.from_rows((saved as Dictionary).get("track")))
			if not run.is_empty():
				from_save[water] = run
				var place: int = clampi(int((saved as Dictionary).get("place", 9)), 1, 9)
				if _swims.has(water):
					var old: Dictionary = _swims[water]
					var better: bool = int(run["time"]) < int((old["run"] as Dictionary)["time"])
					_swims[water] = {"run": run if better else old["run"], "place": mini(int(old["place"]), place)}
				else:
					_swims[water] = {"run": run, "place": place}
	if not from_save.is_empty():
		_apply_swim_book(SwimRules.merge_book(from_save))


func _apply_swim_book(book: Dictionary) -> void:
	for water: int in book:
		var run: Dictionary = book[water]
		if _swims.has(water):
			var old: Dictionary = _swims[water]
			if int(run["time"]) < int((old["run"] as Dictionary)["time"]):
				_swims[water] = {"run": run, "place": int(old["place"])}
		else:
			_swims[water] = {"run": run, "place": SwimRules.REWARD.size() + 1}


func _load_swim_book() -> void:
	_apply_swim_book(SwimRules.open_book())


## The starting signs near the player, and the button next to one.
func _update_race_marks() -> void:
	var at: Vector3 = _player.position
	var near: int = -1
	for water: int in range(CellRegions.NAMES.size()):
		var start: Vector3 = SwimRules.start_of(water)
		var away: float = start.distance_to(at)
		if away > _box + 20.0:
			if _race_marks.has(water):
				(_race_marks[water] as Node3D).queue_free()
				_race_marks.erase(water)
			continue
		if not _race_marks.has(water):
			_race_marks[water] = _make_race_mark(start)
		var sign: Node3D = _race_marks[water].get_node("Sign")
		sign.position.y = 1.5 + 0.12 * sin(_time * 2.0)
		(_race_marks[water].get_node("Ring") as Node3D).scale = Vector3.ONE * (1.0 + 0.05 * sin(_time * 2.6))
		if away < 16.0:
			_ask_swimmers(water)
		if away < 4.6 * CellEcology.reach(_growth_level):
			near = water
	if near != _race_near:
		_race_near = near
		_race_btn.visible = near >= 0
		if near >= 0:
			_race_btn.reset_size()
			_place_race_btn()
			AudioSynth.play_snap()
			_set_status(_race_words(near))
		call_deferred("_refresh_hud_exclusions")


func _place_race_btn() -> void:
	var view: Vector2 = LayoutManager.viewport_size
	_race_btn.position = Vector2((view.x - _race_btn.size.x) * 0.5, view.y * (0.68 if view.y > view.x else 0.74))


func _race_words(water: int) -> String:
	if _race_news.has(water):
		return "%s ist hier %s geschwommen, schneller als du! Hol dir den Platz zurück." % [_race_news[water]["by"], SwimRules.clock(_race_news[water]["time"])]
	if _swims.has(water):
		return "%s: Deine Bestzeit ist %s." % [CellRegions.NAMES[water], SwimRules.clock(_swims[water]["run"]["time"])]
	return "Hier starten Wettschwimmen durch %s. Folge den Ringen!" % ["das offene Blau", "den Tangwald", "den Knospengarten", "die Glutschlote", "den Laichgrund"][water]


func _make_race_mark(start: Vector3) -> Node3D:
	var root: Node3D = Node3D.new()
	root.position = start
	root.scale = Vector3.ONE * CellEcology.reach(_growth_level)
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.name = "Ring"
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 2.5
	torus.outer_radius = 2.76
	torus.rings = 48
	torus.ring_segments = 8
	ring.mesh = torus
	ring.material_override = SwimRace.glow(SwimRace.NEXT, 0.85)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var sign: Node3D = RaidVisit.bubble("boost", 0)
	sign.name = "Sign"
	root.add_child(sign)
	add_child(root)
	return root


## Three others to swim against: stored tracks of players first, then the regulars of this water.
func _swimmers_for(water: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in _race_rivals.get(water, []):
		if out.size() < 3:
			out.append({"name": r["by"], "look": r["look"], "run": r["run"]})
	for i: int in range(out.size(), SwimRules.BOTS.size()):
		var look: Dictionary = CreatureDNA.generate_random_species(700 + water * 10 + i, "cell")
		out.append({"name": str(look.get("name", "Zelle")), "look": look, "run": SwimRules.bot_run(water, SwimRules.BOTS[i], 5 + i)})
	if _swims.has(water):
		var mine: Dictionary = GameState.active_cell_dna if not GameState.active_cell_dna.is_empty() else GameState.active_creature_dna
		out.append({"name": "Deine Bestzeit", "look": mine, "run": _swims[water]["run"], "own": true})
	return out


func _start_race(water: int) -> void:
	if water < 0 or _race != null or _intro_active or _landfall_active:
		return
	AudioSynth.play_click()
	_race_near = -1
	_race_btn.visible = false
	for key: int in _race_marks:
		(_race_marks[key] as Node3D).queue_free()
	_race_marks.clear()
	_show_soup(false)
	_player_vel = Vector3.ZERO
	_boost_cd = 0.0
	_race = SwimRace.new()
	add_child(_race)
	_race.begin(_cam, _player, water, CellEcology.reach(_growth_level), _swimmers_for(water))
	_race.finished.connect(_on_race_finished)
	_cam_at = Vector3.INF
	_lead = Vector3.ZERO


## The other life of the water waits while a race is on.
func _show_soup(shown: bool) -> void:
	for list: Array in [_foods, _ai_cells, _egg_clusters, _part_drops]:
		for item: Dictionary in list:
			var node: Variant = item.get("node", null)
			if node != null and is_instance_valid(node):
				(node as Node3D).visible = shown
	_world_labels_layer.visible = shown
	_root_margin.visible = shown
	_radar_margin.visible = shown
	_boost_orb.visible = shown or _race == null or _race.phase != "over"
	for orb: Button in [_poison_orb, _shock_orb, _editor_orb, _evolve_btn]:
		orb.visible = shown
	call_deferred("_refresh_hud_exclusions")


func _update_race(delta: float) -> void:
	var was: String = _race.phase
	if _race.may_swim():
		_update_player(delta)
	elif was == "over":
		_player_vel = _player_vel.lerp(Vector3.ZERO, 1.0 - exp(-delta * 1.8))
		_player.position += _player_vel * delta
	_player_vel *= _race.run(delta)
	if _race == null:
		return
	if was == "swim" and _race.phase == "over":
		_on_race_swum()
	_update_camera(delta)
	_update_hud()


func _on_race_swum() -> void:
	var water: int = _race.water
	var run: Dictionary = SwimRules.clean_run(water, _race.time, _race.track)
	_vfx.spawn_sparkle_burst(_player.position, SwimRace.NEXT, 14, 5.0, 0.85)
	_boost_orb.visible = false
	if run.is_empty():
		return
	_load_swim_book()
	var old: Dictionary = _swims.get(water, {"run": {"time": SwimRules.MAX_TIME + 1}, "place": SwimRules.REWARD.size() + 1})
	# Every place pays once in every water; a better one pays the difference.
	var paid: int = 0 if int(old["place"]) > SwimRules.REWARD.size() else SwimRules.REWARD[int(old["place"]) - 1]
	var worth: int = SwimRules.REWARD[mini(_race.place, SwimRules.REWARD.size()) - 1]
	if worth > paid:
		_race.add_words("+%d DNA" % _grant_dna(worth - paid, false))
	if _race_news.has(water) and int(run["time"]) < int(_race_news[water]["time"]):
		_race_news.erase(water)
	var better: bool = int(run["time"]) < int(old["run"]["time"])
	if better and _swims.has(water):
		_race.add_words("Neue Bestzeit!")
	_swims[water] = {"run": run if better else old["run"], "place": mini(int(old["place"]), _race.place)}
	if better:
		SwimRules.note_best(water, run)
	SaveManager.save_game()
	_race_asked.erase(water)
	_ask_swimmers(water)


func _on_race_finished(result: Dictionary) -> void:
	var water: int = _race.water
	_race.queue_free()
	_race = null
	if bool(result.get("again", false)):
		_start_race(water)
		return
	_player.position = SwimRules.start_of(water) + Vector3(0.0, 0.0, 6.5 * CellEcology.reach(_growth_level))
	_player_vel = Vector3.ZERO
	_cam_at = Vector3.INF
	_safe_timer = 3.0
	_show_soup(true)


## Sends the own best run in this water and fetches others to swim against. The best run is sent
## again every time, so nothing is lost when the server was away.
func _ask_swimmers(water: int) -> void:
	if _race_asked.has(water) or not SharedWorldManager.online_enabled or not SharedWorldManager.has_online_data():
		return
	_race_asked[water] = true
	var message: Dictionary = {"water": water}
	if _swims.has(water):
		message.merge({"time": _swims[water]["run"]["time"], "track": _swims[water]["run"]["track"]})
	var answer: Dictionary = await SharedWorldManager.ask_server("/v1/swim/sync", message)
	if is_inside_tree():
		take_swimmers(water, answer)


func take_swimmers(water: int, answer: Dictionary) -> void:
	if not (answer.get("rivals") is Array):
		_race_asked.erase(water)
		return
	var fresh: Array[Dictionary] = []
	for item: Variant in (answer["rivals"] as Array).slice(0, 3):
		if not (item is Dictionary) or not ((item as Dictionary).get("look") is Dictionary) or ((item as Dictionary)["look"] as Dictionary).is_empty():
			continue
		var run: Dictionary = SwimRules.clean_run(water, (item as Dictionary).get("time"), (item as Dictionary).get("track"))
		if not run.is_empty():
			fresh.append({"by": SharedWorldManager._sanitize_handle((item as Dictionary).get("by")), "look": CreatureDNA.sanitize(((item as Dictionary)["look"] as Dictionary).duplicate(true)), "run": run})
	_race_rivals[water] = fresh
	if _race != null and _race.water == water and _race.phase == "over" and answer.get("rank") is float and answer.get("of") is float:
		_race.add_words("Unter allen Spielern: Platz %d von %d" % [int(answer["rank"]), int(answer["of"])])


## Who was faster than the own best time since it was set.
func _ask_swim_news() -> void:
	_load_swim_book()
	if not SharedWorldManager.online_enabled:
		return
	var answer: Dictionary = await SharedWorldManager.ask_server("/v1/swim/news", {})
	if not is_inside_tree() or not (answer.get("news") is Array):
		return
	for item: Variant in (answer["news"] as Array).slice(0, CellRegions.NAMES.size()):
		if item is Dictionary and item.get("water") is float and item.get("time") is float and int(item["water"]) in range(CellRegions.NAMES.size()):
			_race_news[int(item["water"])] = {"by": SharedWorldManager._sanitize_handle(item.get("by")), "time": clampi(int(item["time"]), SwimRules.MIN_TIME, SwimRules.MAX_TIME)}
	if not _race_news.is_empty() and not _intro_active:
		var water: int = _race_news.keys()[0]
		_set_status("%s war schneller als du! Dein Startzeichen im Gewässer „%s“ wartet." % [_race_news[water]["by"], CellRegions.NAMES[water]])
