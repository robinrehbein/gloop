extends Node3D

const GameFeel: Script = preload("res://src/visual/game_feel.gd")
const MeshFuse: Script = preload("res://src/visual/mesh_fuse.gd")
## Seconds after arriving until news from the own village come in.
const NEWS_WAIT: float = 2.5
const TribalTerrain: Script = preload("res://src/stages/tribal/tribal_terrain.gd")
const TribalNav: Script = preload("res://src/stages/tribal/tribal_nav.gd")
const TribalProps: Script = preload("res://src/stages/tribal/tribal_props.gd")

const MAX_MEMBERS: int = 12
## Below 0.5: no footprints in the grass, see gloop_foliage.gdshader.
const VEIL_FROM_ABOVE: float = 0.4
const PEN_CENTER: Vector3 = Vector3(-10.5, 0.72, 6.5)
const PEN_RADIUS: float = 3.2
const FOOD_PILE_POS: Vector3 = Vector3(3.4, 0.72, 2.2)
const TOTEM_POS: Vector3 = Vector3(-4.2, 0.72, 2.4)
const CAMPFIRE_POS: Vector3 = Vector3(0.0, 0.72, 3.8)
const GIFT_COST: int = 10
const BEAST_HIGH: Array[float] = [6.4, 5.4, 4.6]
const BEAST_LOW: Array[float] = [3.0, 2.2]
const VILLAGE_HP: float = 390.0

const HUT_CATALOG: Array[Dictionary] = [
	{"id": "axe", "label": "Axt", "cost": 25, "is_weapon": true, "bonus": 6},
	{"id": "spear", "label": "Speer", "cost": 40, "is_weapon": true, "bonus": 8},
	{"id": "torch", "label": "Fackel", "cost": 60, "is_weapon": true, "bonus": 10},
	{"id": "horn", "label": "Horn", "cost": 25, "is_weapon": false, "bonus": 6},
	{"id": "maraca", "label": "Maraca", "cost": 40, "is_weapon": false, "bonus": 8},
	{"id": "drum", "label": "Trommel", "cost": 60, "is_weapon": false, "bonus": 10},
]

var _cam: Camera3D
var _cam_focus: Vector3 = Vector3(0.0, 1.2, 4.4)
var _cam_yaw: float = 0.0
var _cam_dist: float = 14.5

var _nav: RefCounted = TribalNav.new()
var _main_hut: Node3D
var _campfire_flame: MeshInstance3D
var _campfire_light: OmniLight3D
var _embers: CPUParticles3D = null
var _embers_tex: ImageTexture = null
var _food_pile: Node3D
var _totem_root: Node3D
var _totem_segments: Array[Node3D] = []
var _totem_anim_scales: Array[float] = []
var _vfx_root: Node3D
var _hearths: Array[Dictionary] = []
var _village_torches: Array[Dictionary] = []
var _banners: Array[Dictionary] = []
var _boats: Array[Dictionary] = []
var _travel_boat: TravelBoat = null
var _guest: VillageGuest = null
var _guest_wait: float = -1.0 # Until the next guest lands.
var _jumping_fish: Array[Dictionary] = []
var _work: TribeWork = null
var _rival_work: RivalWork = null
var _hunt: TribeHunt = null
var _ride_visit: RideVisit = null
var _rival_chiefs: RivalChief = null
var _dock_splash_rings: Array[Dictionary] = []
var _ephemeral_fx: Array[Dictionary] = []
var _player_tribe_color: Color = Color(0.22, 0.74, 0.98)
var _concert_wave_timer: float = 0.0

var _members: Array[Dictionary] = []
var _selected_indices: Array[int] = []
var _rivals: Array[Dictionary] = []
var _food_nodes: Array[Dictionary] = []
var _wild_animals: Array[Dictionary] = []
var _pen_eggs: Array[Dictionary] = []
var _raiders: Array[Dictionary] = []

var _built_huts: Array[String] = []
var _owned_weapons: Array[String] = []
var _owned_instruments: Array[String] = []
var _feast_talents: Array[String] = []
var _allied_count: int = 0
var _conquered_count: int = 0
var _weapon_bonus: int = 0
var _music_bonus: int = 0

var _selected_rival_idx: int = 0
var _tribe_name_list: Array[String] = ["Rotklauen", "Moossänger", "Sonnenzahn", "Kieselwerk", "Sturmtrommler"]

# Concert rhythm mini-game state
var _concert_active: bool = false
var _concert_rival_idx: int = -1
var _requested_inst: String = "horn"
var _beat_pos: float = 0.0
var _beat_dir: float = 1.0
var _concert_combo: int = 0
var _concert_feedback: String = ""
var _concert_feedback_timer: float = 0.0

# Rival raid timer & time accumulator
var _time: float = 0.0
var _raid_cooldown: float = 45.0
var _inst_hint_time: float = -10.0
var _egg_spawn_timer: float = 0.0
var _tribal_milestone_unlocked: bool = false
var _ur_speed_mult: float = 1.0
var _ur_hp_bonus: float = 0.0
var _last_totem_tooltip: String = ""
var _last_totem_chip_txt: String = ""

# City Hall transition state
var _transitioning: bool = false
var _stage_finished: bool = false
var _shake: float = 0.0
var _status_ms: int = 0
var _transition_timer: float = 0.0
var _city_hall_node: Node3D

# HUD references
var _canvas: CanvasLayer
var _root_margin: MarginContainer
var _top_bar_margin: MarginContainer
var _top_bar: HFlowContainer
var _food_chip: Dictionary = {}
var _tribe_chip: Dictionary = {}
var _totem_chip: Dictionary = {}
var _pen_chip: Dictionary = {}
var _status_lbl: Label
var _evolve_orb: Button
var _evolve_wrap: MarginContainer
var _radar_wrap: MarginContainer
var _radar: GloopHUD.RadarMinimap = null
var _signs: VillageSigns = null
var _asked_village: int = -1 # Waiting for the second tap that sends the tribe there.
var _asked_time: float = 0.0
var _glide: Vector3 = Vector3.INF # Where the camera is on its way to.
var _glide_soft: bool = false
var _step_ear: TribeLife.StepEar = null
var _hut_btns: Dictionary = {}
var _dock_wrap: MarginContainer
var _thumb_dock: Control
var _gift_orb: Button
var _baby_orb: Button
var _build_orb: Button
var _last_gift_orb_txt: String = ""
var _last_baby_orb_txt: String = ""
var _last_evolve_mode: String = ""
var _feast_panel: PanelContainer
var _feast_info_lbl: Label
var _feast_option_btns: Array[Button] = []
var _feast_panel_open: bool = false
var _build_drawer_wrap: MarginContainer
var _build_drawer: PanelContainer
var _build_drawer_scroll: ScrollContainer
var _build_drawer_close_btn: Button
var _hut_grid_margin: MarginContainer
var _hut_grid: GridContainer
var _build_drawer_open: bool = false
var _built_narrow: bool = false
var _built_short_land: bool = false
var _built_drawer_narrow: bool = false
var _status_pill: PanelContainer

# Concert mini-game UI
var _concert_panel: PanelContainer
var _concert_title_lbl: Label
var _concert_prompt_lbl: Label
var _concert_cue_icon: TextureRect
var _last_concert_cue_ic: String = ""
var _concert_cue_pill: PanelContainer
var _concert_cue_pill_sb: StyleBoxFlat
var _concert_progress_bar: ProgressBar
var _concert_progress_lbl: Label
var _concert_feedback_lbl: Label
var _beat_track: Control
var _beat_sweet: Panel
var _beat_cursor: Panel
var _concert_inst_orbs: Dictionary = {}
var _concert_inst_accents: Dictionary = {}
var _last_highlighted_inst: String = ""
var _transition_banner: PanelContainer


static func compute_tribal_trait(allied: int, conquered: int, huts_built: int) -> int:
	if conquered > allied + 1:
		return GameState.TraitColor.RED
	if allied > conquered + 1:
		return GameState.TraitColor.GREEN
	if huts_built >= 3 and allied == conquered:
		return GameState.TraitColor.BLUE
	if conquered > allied:
		return GameState.TraitColor.RED
	if allied > conquered:
		return GameState.TraitColor.GREEN
	return GameState.TraitColor.BLUE


static func _safe_norm(v: Vector3, fallback: Vector3 = Vector3.FORWARD) -> Vector3:
	if not v.is_finite():
		return fallback
	var len_sq: float = v.length_squared()
	if not is_finite(len_sq) or len_sq <= 0.000001:
		return fallback
	return v / sqrt(len_sq)


## Everything is in place; before that nothing may run, see StageBreath.
var built: bool = false


func _ready() -> void:
	GameState.current_stage = GameState.Stage.TRIBAL
	_apply_ur_mutation_bonuses()
	await _build_valley()
	await _spawn_tribe()
	await _spawn_wild_fauna()
	await _spawn_rivals_and_food()
	_work = TribeWork.new()
	_work.setup(self, _food_nodes)
	_rival_work = RivalWork.new()
	add_child(_rival_work)
	await _rival_work.setup(self, _nav)
	await StageBreath.pause()
	_hunt = TribeHunt.new()
	_hunt.setup(self, _nav)
	add_child(_hunt)
	await StageBreath.pause()
	_ride_visit = RideVisit.new()
	_ride_visit.setup(self, _nav, _hunt.friend)
	add_child(_ride_visit)
	await StageBreath.pause()
	_rival_chiefs = RivalChief.new()
	add_child(_rival_chiefs)
	_rival_chiefs.setup(self, _nav)
	await StageBreath.pause()
	_step_ear = TribeLife.StepEar.new()
	_step_ear.setup(AudioSynth.make_step_budget(), Callable(_work, "floor_at"), Callable(self, "_is_on_wood"))
	add_child(_step_ear)
	_sync_step_ear(0.0)
	_build_ui()
	await StageBreath.pause()
	_restore_run()
	await StageBreath.pause()
	add_to_group("stage_run")
	TouchInput.set_gameplay_capture(true)
	TouchInput.pinch_zoom.connect(_on_pinch)
	TouchInput.orbit_drag.connect(_on_orbit)
	TouchInput.world_tap.connect(_on_world_tap)
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_on_layout_changed(LayoutManager.get_layout_info())
	_look_after_village()
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and swm.has_signal("world_event_received"):
		var ev_cb: Callable = Callable(self, "_on_world_event_received")
		if not swm.is_connected("world_event_received", ev_cb):
			swm.connect("world_event_received", ev_cb)
	built = true


func _exit_tree() -> void:
	if _step_ear != null and is_instance_valid(_step_ear):
		_step_ear.clear()
	TribeLife.kept_free = Vector3.INF
	GameFeel.set_view_line(Vector3.ZERO, Vector3.ZERO, 0.0)
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and swm.has_signal("world_event_received"):
		var ev_cb: Callable = Callable(self, "_on_world_event_received")
		if swm.is_connected("world_event_received", ev_cb):
			swm.disconnect("world_event_received", ev_cb)
	if _embers != null and is_instance_valid(_embers):
		_embers.emitting = false
	_embers = null
	_embers_tex = null
	_hearths.clear()
	_village_torches.clear()
	_banners.clear()
	_boats.clear()
	_jumping_fish.clear()
	_dock_splash_rings.clear()
	_ephemeral_fx.clear()
	TouchInput.set_hud_exclusion_rects([])
	TouchInput.set_joystick_bottom_clearance(0.0)
	TouchInput.set_gameplay_capture(false)


func _build_valley() -> void:
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.14, 0.42, 0.78)
	sky_mat.sky_horizon_color = Color(0.42, 0.76, 0.88)
	sky_mat.ground_horizon_color = Color(0.18, 0.56, 0.72)
	sky_mat.ground_bottom_color = Color(0.06, 0.28, 0.48)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.35
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.76, 0.88)
	env.ambient_light_energy = 0.48
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.14
	env.adjustment_brightness = 0.97
	env.fog_enabled = true
	env.fog_light_color = Color(0.32, 0.66, 0.82)
	env.fog_density = 0.0038
	LookKit.apply_environment(env, "valley")
	env_node.environment = env
	add_child(env_node)
	await StageBreath.pause()

	_cam = Camera3D.new()
	add_child(_cam)
	await StageBreath.pause()
	_update_camera()

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 32.0, 0.0)
	LookKit.apply_sun(sun, "valley")
	add_child(sun)
	await StageBreath.pause()
	LookKit.add_rim_light(self, sun, Color(0.46, 0.60, 1.0), 0.30)

	# Sculpted 3D Island Valley Terrain + Water Plane sharing one set of baked maps
	var trails: Array[Vector4] = []
	for to: Vector3 in [FOOD_PILE_POS, TOTEM_POS, PEN_CENTER, Vector3(4.0, 0.0, 38.0)]:
		trails.append(Vector4(CAMPFIRE_POS.x, CAMPFIRE_POS.z, to.x, to.z))
	trails.append(Vector4(PEN_CENTER.x - 1.8, PEN_CENTER.z + 2.5, -26.5, 27.5))
	var maps: Dictionary = await TribalTerrain.bake_maps(trails)
	add_child(await TribalTerrain.build_terrain_mesh(maps))
	await StageBreath.pause()
	add_child(TribalTerrain.build_water_plane(maps))
	await StageBreath.pause()
	ShoreKit.build_islets(self, TribalTerrain.WATER_LEVEL_Y)
	await StageBreath.pause()
	WorldSky.build(self)
	await StageBreath.pause()
	var light: Dictionary = WorldSky.set_light(0.75, sun.transform.basis.z, Vector3.UP)
	env.ambient_light_color = light["ambient"] as Color
	env.ambient_light_energy = float(light["ambient_energy"])

	_vfx_root = Node3D.new()
	_vfx_root.name = "TribalVFX"
	add_child(_vfx_root)
	await StageBreath.pause()

	var village_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	village_rng.seed = 4401

	# Player Main Hut
	var hut_y: float = TribalTerrain.get_surface_height(0.0, 0.0)
	_main_hut = TribalProps.build_hut(Color(0.82, 0.56, 0.30), 2.35, "main")
	_main_hut.position = Vector3(0.0, hut_y, 0.0)
	add_child(_main_hut)
	await StageBreath.pause()
	_nav.add_obstacle(_main_hut.position, 2.3)

	# Player Campfire / Cauldron Hearth Centerpiece
	var cf: Dictionary = TribalProps.build_campfire(1.12, 1.75, 11.5)
	await StageBreath.pause()
	var cf_root: Node3D = cf["root"] as Node3D
	cf_root.position = Vector3(CAMPFIRE_POS.x, TribalTerrain.get_surface_height(CAMPFIRE_POS.x, CAMPFIRE_POS.z), CAMPFIRE_POS.z)
	add_child(cf_root)
	await StageBreath.pause()
	_campfire_flame = cf["flame"] as MeshInstance3D
	_campfire_light = cf["light"] as OmniLight3D
	var hearth_glow_mesh: CylinderMesh = CylinderMesh.new()
	hearth_glow_mesh.top_radius = 1.65
	hearth_glow_mesh.bottom_radius = 1.65
	hearth_glow_mesh.height = 0.03
	hearth_glow_mesh.radial_segments = 28
	hearth_glow_mesh.rings = 1
	var hearth_glow_mat: StandardMaterial3D = StandardMaterial3D.new()
	hearth_glow_mat.albedo_color = Color(1.0, 0.58, 0.16, 0.24)
	hearth_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hearth_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hearth_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hearth_glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	hearth_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var hearth_glow: MeshInstance3D = MeshInstance3D.new()
	hearth_glow.name = "CampfireHearthGlow"
	hearth_glow.mesh = hearth_glow_mesh
	hearth_glow.material_override = hearth_glow_mat
	hearth_glow.position = Vector3(0.0, 0.06, 0.0)
	hearth_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cf_root.add_child(hearth_glow)
	_hearths.append({
		"flame": _campfire_flame,
		"light": _campfire_light,
		"hearth_glow": hearth_glow,
		"smoke": cf["smoke"] as Array,
		"base_energy": float(cf["base_energy"]),
		"active": true,
		"phase": 0.0,
	})
	_nav.add_obstacle(cf_root.position, 1.35)
	_build_campfire_embers(cf_root.position + Vector3(0.0, 0.47, 0.0))

	# 2 flanking village entrance torches
	var torch_post_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.42, 0.28, 0.16), 0.78, 0.04)
	var torch_cup_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.30, 0.22, 0.16), 0.72, 0.12)
	var torch_flame_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(1.0, 0.76, 0.26), 0.18, 0.0, Color(1.0, 0.64, 0.16))
	torch_flame_mat.emission_energy_multiplier = 1.25
	var torch_halo_mat: StandardMaterial3D = StandardMaterial3D.new()
	torch_halo_mat.albedo_color = Color(1.0, 0.56, 0.16, 0.28)
	torch_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	torch_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	torch_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	torch_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	torch_halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var torch_post_mesh: CylinderMesh = CylinderMesh.new()
	torch_post_mesh.top_radius = 0.08
	torch_post_mesh.bottom_radius = 0.11
	torch_post_mesh.height = 1.45
	var torch_cup_mesh: CylinderMesh = CylinderMesh.new()
	torch_cup_mesh.top_radius = 0.16
	torch_cup_mesh.bottom_radius = 0.10
	torch_cup_mesh.height = 0.22
	var torch_flame_mesh: SphereMesh = SphereMesh.new()
	torch_flame_mesh.radius = 0.16
	torch_flame_mesh.height = 0.36
	var torch_halo_mesh: SphereMesh = SphereMesh.new()
	torch_halo_mesh.radius = 0.34
	torch_halo_mesh.height = 0.68
	var torch_coords: Array[Vector3] = [Vector3(-2.15, 0.0, 7.6), Vector3(2.15, 0.0, 7.6)]
	for ti: int in range(torch_coords.size()):
		var tp: Vector3 = torch_coords[ti]
		tp.y = TribalTerrain.get_surface_height(tp.x, tp.z)
		var torch_root: Node3D = Node3D.new()
		torch_root.name = "VillageTorch_%d" % ti
		torch_root.position = tp
		var post: MeshInstance3D = MeshInstance3D.new()
		post.mesh = torch_post_mesh
		post.material_override = torch_post_mat
		post.position.y = 0.72
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		torch_root.add_child(post)
		var cup: MeshInstance3D = MeshInstance3D.new()
		cup.mesh = torch_cup_mesh
		cup.material_override = torch_cup_mat
		cup.position.y = 1.46
		cup.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		torch_root.add_child(cup)
		var flame_orb: MeshInstance3D = MeshInstance3D.new()
		flame_orb.name = "TorchFlame"
		flame_orb.mesh = torch_flame_mesh
		flame_orb.material_override = torch_flame_mat
		flame_orb.position.y = 1.68
		flame_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		torch_root.add_child(flame_orb)
		var torch_halo: MeshInstance3D = MeshInstance3D.new()
		torch_halo.name = "TorchHalo"
		torch_halo.mesh = torch_halo_mesh
		torch_halo.material_override = torch_halo_mat
		torch_halo.position.y = 1.68
		torch_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		torch_root.add_child(torch_halo)
		add_child(torch_root)
		await StageBreath.pause()
		_village_torches.append({
			"root": torch_root,
			"flame": flame_orb,
			"halo": torch_halo,
			"phase": float(ti) * 1.9,
		})

	# Swaying player tribe banners flanking camp entrance
	var banner_offsets: Array[Vector3] = [Vector3(-2.6, 0.0, 0.9), Vector3(2.6, 0.0, 0.9)]
	for bi: int in range(banner_offsets.size()):
		var bpos: Vector3 = banner_offsets[bi]
		bpos.y = TribalTerrain.get_surface_height(bpos.x, bpos.z)
		var banner: Node3D = TribalProps.build_tribal_banner(_player_tribe_color, 0.96)
		await StageBreath.pause()
		banner.position = bpos
		banner.rotation.y = -0.35 if bi == 0 else 0.35
		add_child(banner)
		await StageBreath.pause()
		_banners.append({
			"node": banner,
			"base_rot_y": banner.rotation.y,
			"base_rot_z": 0.0,
			"phase": float(bi) * 1.4,
			"status": "allied",
		})
		_nav.add_obstacle(bpos, 0.45)

	# Player Food Pile + Drying Rack Food Station
	_food_pile = TribalProps.build_food_pile()
	_food_pile.position = Vector3(FOOD_PILE_POS.x, TribalTerrain.get_surface_height(FOOD_PILE_POS.x, FOOD_PILE_POS.z), FOOD_PILE_POS.z)
	add_child(_food_pile)
	await StageBreath.pause()
	_nav.add_obstacle(_food_pile.position, 1.25)

	var rack: Node3D = TribalProps.build_drying_rack(1.0)
	await StageBreath.pause()
	var rack_pos: Vector3 = FOOD_PILE_POS + Vector3(2.3, 0.0, -1.6)
	rack_pos.y = TribalTerrain.get_surface_height(rack_pos.x, rack_pos.z)
	rack.position = rack_pos
	rack.rotation.y = -0.62
	add_child(rack)
	await StageBreath.pause()
	_nav.add_obstacle(rack_pos, 0.85)

	# Totem Pole Base
	_totem_root = Node3D.new()
	_totem_root.name = "TotemPole"
	_totem_root.position = Vector3(TOTEM_POS.x, TribalTerrain.get_surface_height(TOTEM_POS.x, TOTEM_POS.z), TOTEM_POS.z)
	_totem_root.add_child(TribalProps.build_totem_base())
	add_child(_totem_root)
	await StageBreath.pause()
	_nav.add_obstacle(_totem_root.position, 1.15)

	# Animal Pen
	TribalTerrain.build_animal_pen(self, PEN_CENTER, PEN_RADIUS)
	await StageBreath.pause()
	# Register perimeter posts around the pen except the gate so units walk around the fence
	for pi: int in range(1, 10):
		var pa: float = float(pi) * TAU / 10.0
		var post_p: Vector3 = PEN_CENTER + Vector3(cos(pa) * PEN_RADIUS, 0.0, sin(pa) * PEN_RADIUS)
		_nav.add_obstacle(post_p, 0.65)

	# Fishing Docks on southern & southwestern coastlines
	var dock_info: Dictionary = TribalTerrain.build_fishing_dock(self, Vector3(4.0, 0.0, 39.5))
	await StageBreath.pause()
	dock_info["loads"] = TribalRules.GROVE_LOADS
	dock_info["regrow"] = 0.0
	_food_nodes.append(dock_info)
	_register_dock_living_props(dock_info, 0.0)
	await StageBreath.pause()
	var dock2_info: Dictionary = TribalTerrain.build_fishing_dock(self, Vector3(-28.0, 0.0, 29.0))
	await StageBreath.pause()
	dock2_info["loads"] = TribalRules.GROVE_LOADS
	dock2_info["regrow"] = 0.0
	_food_nodes.append(dock2_info)
	_register_dock_living_props(dock2_info, 2.3)
	await StageBreath.pause()

	# Extra bobbing shoreline canoes along the coast & river mouth
	var extra_boats: Array[Dictionary] = [
		{"pos": Vector3(13.5, 0.02, 41.2), "yaw": 0.45, "sc": 1.05},
		{"pos": Vector3(-39.5, 0.02, 11.5), "yaw": -0.8, "sc": 1.0},
	]
	for ebi: int in range(extra_boats.size()):
		var eb: Dictionary = extra_boats[ebi]
		var eboat: Node3D = TribalProps.build_wood_boat(float(eb["sc"]))
		await StageBreath.pause()
		var ep: Vector3 = eb["pos"] as Vector3
		eboat.position = ep
		eboat.rotation.y = float(eb["yaw"])
		add_child(eboat)
		await StageBreath.pause()
		_boats.append({
			"node": eboat,
			"base_y": ep.y,
			"phase": float(ebi) * 2.1 + 0.7,
			"roll_amp": 0.055,
		})

	_travel_boat = TravelBoat.new()
	_travel_boat.setup(_player_tribe_color)
	add_child(_travel_boat)
	await StageBreath.pause()

	# Scenic jumping fish in the meandering river
	var river_fish_spots: Array[Vector3] = [
		Vector3(14.5, 0.04, 18.0),
		Vector3(15.2, 0.04, -4.0),
	]
	for rfi: int in range(river_fish_spots.size()):
		_spawn_jumping_fish(river_fish_spots[rfi], Vector3(0.85, 0.0, 0.52).normalized(), 2.8, 1.45, float(rfi) * 1.9 + 0.8)

	# Worn dirt footpath strips connecting village hub to key landmarks & fishing docks
	TribalTerrain.build_dirt_path(self, CAMPFIRE_POS, Vector3(0.0, 0.0, 0.0), 1.45, 1.1)
	await StageBreath.pause()
	TribalTerrain.build_dirt_path(self, CAMPFIRE_POS, FOOD_PILE_POS, 1.2, 1.15)
	await StageBreath.pause()
	TribalTerrain.build_dirt_path(self, FOOD_PILE_POS, rack_pos, 1.0, 1.1)
	await StageBreath.pause()
	TribalTerrain.build_dirt_path(self, CAMPFIRE_POS, TOTEM_POS, 1.25, 1.15)
	await StageBreath.pause()
	TribalTerrain.build_dirt_path(self, CAMPFIRE_POS, PEN_CENTER + Vector3(PEN_RADIUS * 0.92, 0.0, 0.0), 1.2, 1.35)
	await StageBreath.pause()
	TribalTerrain.build_dirt_path(self, CAMPFIRE_POS, Vector3(4.0, 0.0, 38.0), 1.35, 1.7)
	await StageBreath.pause()
	TribalTerrain.build_dirt_path(self, PEN_CENTER + Vector3(-1.8, 0.0, 2.5), Vector3(-26.5, 0.0, 27.5), 1.25, 1.75)
	await StageBreath.pause()

	# Lush flower_cluster & fern_tuft borders around village, totem, and pen
	var camp_avoid: Array[float] = [1.57, -1.57, 2.65, 0.48]
	TribalTerrain.scatter_flora_border(self, CAMPFIRE_POS, 5.1, 8.2, 16, village_rng, camp_avoid)
	await StageBreath.pause()
	TribalTerrain.scatter_flora_border(self, TOTEM_POS, 1.35, 2.45, 5, village_rng)
	await StageBreath.pause()
	var pen_avoid: Array[float] = [0.0]
	TribalTerrain.scatter_flora_border(self, PEN_CENTER, PEN_RADIUS + 0.5, PEN_RADIUS + 2.0, 8, village_rng, pen_avoid)
	await StageBreath.pause()


## Everything the player has built up in this phase, as plain values.
func store_run() -> void:
	if _stage_finished:
		return
	var rivals: Array = []
	for r: Dictionary in _rivals:
		rivals.append({
			"status": str(r["status"]),
			"hp": float(r["hp"]) / maxf(1.0, float(r["max_hp"])),
			"cheer": float(r["cheer"]),
			"relation": float(r["relation"]),
			"gifts": maxi(0, int(r.get("gifts", 0))),
		})
	var tamed: Array = []
	for wi: int in range(_wild_animals.size()):
		if bool(_wild_animals[wi]["tamed"]):
			tamed.append(wi)
	GameState.set_stage_run(GameState.Stage.TRIBAL, {
		"members": _members.size(),
		"huts": _built_huts.duplicate(),
		"feasts": _feast_talents.duplicate(),
		"rivals": rivals,
		"tamed": tamed,
		"hunts": _hunt.hunts,
		"friend": _hunt.friend.is_here(),
	})


func _restore_run() -> void:
	var run: Dictionary = GameState.get_stage_run(GameState.Stage.TRIBAL)
	if run.is_empty():
		return
	var huts: Variant = run.get("huts", [])
	if huts is Array:
		for hut_info: Dictionary in HUT_CATALOG:
			if (huts as Array).has(str(hut_info["id"])):
				_raise_hut(hut_info)
	for i: int in range(_members.size(), clampi(int(run.get("members", 4)), 4, MAX_MEMBERS)):
		_spawn_member(TribeLife.place(i, CAMPFIRE_POS))
	var saved: Variant = run.get("rivals", [])
	if saved is Array:
		for ri: int in range(mini((saved as Array).size(), _rivals.size())):
			var sr: Variant = (saved as Array)[ri]
			if not (sr is Dictionary):
				continue
			var srd: Dictionary = sr as Dictionary
			var r: Dictionary = _rivals[ri]
			r["hp"] = clampf(float(srd.get("hp", 1.0)), 0.0, 1.0) * float(r["max_hp"])
			r["cheer"] = clampf(float(srd.get("cheer", 0.0)), 0.0, 99.0)
			r["relation"] = clampf(float(srd.get("relation", 0.0)), -100.0, 100.0)
			r["gifts"] = maxi(0, int(srd.get("gifts", 0)))
			_complete_rival(ri, str(srd.get("status", "neutral")), true)
	_rescale_neutral_villages()
	_feast_talents.clear()
	if run.has("feasts"):
		var saved_feasts: Variant = run.get("feasts", [])
		if saved_feasts is Array:
			for fv: Variant in (saved_feasts as Array):
				var fid: String = str(fv)
				if TribalRules.TALENTS.has(fid) and not _feast_talents.has(fid) and _feast_talents.size() < TribalRules.FEASTS:
					_feast_talents.append(fid)
	else:
		# Saves without "feasts" predate fire feasts; grant the first talent of each owed pair.
		var owed: int = mini(_united_count(), TribalRules.FEASTS)
		for fi: int in range(owed):
			if fi < TribalRules.FEAST_PAIRS.size() and not TribalRules.FEAST_PAIRS[fi].is_empty():
				_feast_talents.append(str(TribalRules.FEAST_PAIRS[fi][0]))
	_apply_talents()
	_hunt.hunts = maxi(0, int(run.get("hunts", 0)))
	_hunt.put_up_trophies()
	if run.get("friend") is bool and run["friend"]:
		_hunt.friend.move_in()
	var tamed: Variant = run.get("tamed", [])
	if tamed is Array:
		for wv: Variant in (tamed as Array):
			var wi: int = int(wv)
			if wi >= 0 and wi < _wild_animals.size():
				_wild_animals[wi]["tamed"] = true
				_wild_animals[wi]["tame_progress"] = 100.0
				var pen: Vector3 = Vector3(PEN_CENTER.x, TribalTerrain.get_surface_height(PEN_CENTER.x, PEN_CENTER.z), PEN_CENTER.z)
				_wild_animals[wi]["target"] = pen
				(_wild_animals[wi]["node"] as Node3D).position = pen


func _apply_ur_mutation_bonuses() -> void:
	var ur_b: Dictionary = GameState.get_ur_mutation_bonuses()
	var raw_speed: float = float(ur_b.get("speed_mult", 1.0))
	_ur_speed_mult = clampf(raw_speed, 1.0, 2.0) if is_finite(raw_speed) else 1.0
	var raw_hp: float = float(ur_b.get("hp_bonus", 0.0))
	_ur_hp_bonus = maxf(0.0, raw_hp) if is_finite(raw_hp) else 0.0


func _spawn_tribe() -> void:
	for i: int in range(4):
		_spawn_member(TribeLife.place(i, CAMPFIRE_POS))
		await StageBreath.pause()
		if not _members.is_empty():
			var m: Dictionary = _members[_members.size() - 1]
			m["swing_phase"] = float(i) * 1.45
			m["timer"] = float(i) * 0.22
	_selected_indices = [0, 1, 2, 3]


func _spawn_member(pos: Vector3) -> void:
	if _members.size() >= MAX_MEMBERS:
		return
	var actor: Node3D = PartMeshFactory.build_creature_actor(GameState.outfit_dna)
	MeshFuse.fuse_creature(actor)
	actor.scale = Vector3.ONE * 1.05
	var grounded: Vector3 = Vector3(pos.x, TribalTerrain.get_surface_height(pos.x, pos.z), pos.z)
	actor.position = grounded
	actor.rotation.y = TribeLife.facing(grounded, CAMPFIRE_POS)
	add_child(actor)

	var body_root: Node3D = actor.get_node_or_null("BodyRoot") as Node3D
	var tool_socket: Node3D = Node3D.new()
	tool_socket.name = "ToolSocket"
	tool_socket.position = Vector3(0.58, 0.72, 0.28)
	var carry_socket: Node3D = Node3D.new()
	carry_socket.name = "CarrySocket"
	carry_socket.position = Vector3(0.0, 0.76, 0.56)
	if body_root != null:
		body_root.add_child(tool_socket)
		body_root.add_child(carry_socket)
	else:
		actor.add_child(tool_socket)
		actor.add_child(carry_socket)

	var m_hp: float = _member_max_hp()
	var m: Dictionary = {
		"node": actor,
		"tool_socket": tool_socket,
		"carry_socket": carry_socket,
		"carry_kind": "",
		"carrying": false,
		"gather_source": grounded,
		"gather_node_idx": -1,
		"gather_kind": "berry",
		"gather_trip_timer": 0.0,
		"tool_id": "",
		"target": grounded,
		"path": PackedVector3Array(),
		"path_idx": 0,
		"role": "idle", # idle, gather, tame, gift, music, raid, defend
		"hp": m_hp,
		"max_hp": m_hp,
		"target_idx": -1,
		"timer": 0.0,
		"swing_phase": 0.0,
	}
	_members.append(m)
	_refresh_member_tool(m)


func _spawn_wild_fauna() -> void:
	var spots: Array[Vector3] = [
		Vector3(-15.5, 0.0, 14.0),
		Vector3(-18.5, 0.0, 2.0),
		Vector3(-12.0, 0.0, -11.5),
		Vector3(10.5, 0.0, 15.5),
		Vector3(-6.0, 0.0, 17.5),
	]
	for i: int in range(spots.size()):
		var dna: Dictionary = CreatureDNA.generate_random_species(910 + i * 37, "creature")
		var actor: Node3D = PartMeshFactory.build_creature_actor(dna)
		await StageBreath.pause()
		MeshFuse.fuse_creature(actor)
		await StageBreath.pause()
		actor.scale = Vector3.ONE * 0.78
		var p: Vector3 = spots[i]
		p.y = TribalTerrain.get_surface_height(p.x, p.z)
		actor.position = p
		add_child(actor)
		await StageBreath.pause()
		_wild_animals.append({
			"node": actor,
			"home": p,
			"target": p,
			"tamed": false,
			"tame_progress": 0.0,
			"wander_timer": float(i) * 0.9,
		})


## The nearest place around `wish` where a tree and those who pick its fruit stand on dry land.
func _dry_grove(wish: Vector3) -> Vector3:
	for step: int in range(0, 6):
		for k: int in range(1 if step == 0 else 12):
			var at: Vector3 = wish + Vector3(sin(float(k) * TAU / 12.0), 0.0, cos(float(k) * TAU / 12.0)) * 1.5 * float(step)
			if [Vector3.ZERO, Vector3(0.0, 0.0, 3.4), Vector3(2.8, 0.0, 1.0), Vector3(-2.8, 0.0, 1.0)].all(func(off: Vector3) -> bool: return not TribalTerrain.is_water(at.x + off.x, at.z + off.z)):
				return at
	return wish


func _spawn_rivals_and_food() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3008

	# Fruit Groves (clusters of berry trees + decorative valley trees)
	var grove_centers: Array[Vector3] = [
		Vector3(11.5, 0.0, -6.5),
		Vector3(-13.5, 0.0, -4.5),
		Vector3(6.5, 0.0, 14.5),
		Vector3(-2.5, 0.0, -15.5),
		Vector3(22.0, 0.0, 12.0),
		Vector3(-22.0, 0.0, -13.0),
	]
	for wish: Vector3 in grove_centers:
		var gc: Vector3 = _dry_grove(wish)
		var tree: Node3D = TribalTerrain.build_fruit_tree(self, gc, true, rng)
		await StageBreath.pause()
		_nav.add_obstacle(tree.position, 1.05)
		_food_nodes.append({
			"node": tree,
			"pos": tree.position,
			"kind": "berry",
			"loads": TribalRules.GROVE_LOADS,
			"regrow": 0.0,
		})
		# Companion decorative trees in each grove
		for j: int in range(2):
			var off: Vector3 = Vector3(rng.randf_range(-3.2, 3.2), 0.0, rng.randf_range(-3.2, 3.2))
			if off.length() < 1.8:
				off = _safe_norm(off, Vector3.RIGHT) * 2.1
			# Behind the one with the fruit, so that one sees the tribe at work.
			off.z = -absf(off.z) - 1.6
			var t_pos: Vector3 = gc + off
			var dec_tree: Node3D = TribalTerrain.build_fruit_tree(self, t_pos, j == 0, rng)
			await StageBreath.pause()
			_nav.add_obstacle(dec_tree.position, 0.95)

	# Extra perimeter scenic trees
	for ti: int in range(14):
		var ta: float = float(ti) * TAU / 14.0 + 0.18
		var tr: float = rng.randf_range(34.5, 41.0)
		var tp: Vector3 = Vector3(cos(ta) * tr, 0.0, sin(ta) * tr)
		if TribalTerrain.is_water(tp.x, tp.z):
			continue
		var stree: Node3D = TribalTerrain.build_fruit_tree(self, tp, false, rng)
		await StageBreath.pause()
		_nav.add_obstacle(stree.position, 0.95)

	# Coastal & ridge sculpted boulders
	for rki: int in range(10):
		var rka: float = float(rki) * TAU / 10.0 + 0.34
		var rkr: float = rng.randf_range(33.5, 41.5)
		var rkp: Vector3 = Vector3(cos(rka) * rkr, 0.0, sin(rka) * rkr)
		if TribalTerrain.is_water(rkp.x, rkp.z):
			continue
		var rock: Node3D = TribalTerrain.build_scenic_rock(self, rkp, rng)
		await StageBreath.pause()
		_nav.add_obstacle(rock.position, 1.15)

	# 5 Distinct Rival Villages
	var cols: Array[Color] = [
		Color(0.95, 0.32, 0.30),
		Color(0.32, 0.86, 0.48),
		Color(0.96, 0.78, 0.26),
		Color(0.65, 0.46, 0.96),
		Color(0.32, 0.72, 0.98),
	]
	var init_relations: Array[float] = [-25.0, 18.0, 0.0, -10.0, 8.0]
	var used_names: Dictionary = {}
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	var swm_online: bool = swm != null and bool(swm.get("is_online"))

	for r: int in range(5):
		var tribe_name: String = _tribe_name_list[r]
		var rival_col: Color = cols[r]
		var dna: Dictionary = {}
		var owner_handle: String = ""
		var is_online_peer: bool = false
		var online_id: String = ""
		if swm_online:
			var online_v: Variant = swm.call("pick_stage_rival", "tribal", r)
			if online_v is Dictionary and not (online_v as Dictionary).is_empty():
				var online_pick: Dictionary = online_v as Dictionary
				is_online_peer = true
				online_id = str(online_pick.get("player_id", ""))
				owner_handle = str(online_pick.get("handle", "")).strip_edges()
				var sp_name: String = str(online_pick.get("species_name", "")).strip_edges()
				if not sp_name.is_empty() and not used_names.has(sp_name):
					tribe_name = sp_name
				elif not owner_handle.is_empty() and not used_names.has(owner_handle):
					tribe_name = owner_handle
				var op_dna_v: Variant = online_pick.get("dna", null)
				if op_dna_v is Dictionary and not (op_dna_v as Dictionary).is_empty():
					dna = (op_dna_v as Dictionary).duplicate(true)
				else:
					var bundle_v: Variant = online_pick.get("dna_bundle", null)
					if bundle_v is Dictionary:
						var cr_dna_v: Variant = (bundle_v as Dictionary).get("creature", null)
						if cr_dna_v is Dictionary and not (cr_dna_v as Dictionary).is_empty():
							dna = (cr_dna_v as Dictionary).duplicate(true)
				var op_col_v: Variant = online_pick.get("color", null)
				if op_col_v is Color:
					rival_col = op_col_v as Color
				elif not dna.is_empty():
					var op_colors_v: Variant = dna.get("colors", null)
					if op_colors_v is Dictionary:
						var op_base_hex: String = str((op_colors_v as Dictionary).get("base", ""))
						if not op_base_hex.is_empty():
							rival_col = Color.from_string(op_base_hex, rival_col)
		if not is_online_peer:
			var rival_pick: Dictionary = PollenManager.pick_random_rival("outfit", rng)
			if not rival_pick.is_empty():
				var pick_name: String = str(rival_pick.get("name", "")).strip_edges()
				if not pick_name.is_empty() and not used_names.has(pick_name):
					tribe_name = pick_name
				var pick_dna_v: Variant = rival_pick.get("dna", null)
				if pick_dna_v is Dictionary and not (pick_dna_v as Dictionary).is_empty():
					dna = (pick_dna_v as Dictionary).duplicate(true)
				var pick_col_v: Variant = rival_pick.get("color", null)
				if pick_col_v is Color:
					rival_col = pick_col_v as Color
				elif not dna.is_empty():
					var colors_v: Variant = dna.get("colors", null)
					if colors_v is Dictionary:
						var base_hex: String = str((colors_v as Dictionary).get("base", ""))
						if not base_hex.is_empty():
							rival_col = Color.from_string(base_hex, rival_col)
		if dna.is_empty():
			dna = CreatureDNA.generate_random_species(700 + r * 41, "creature")
		used_names[tribe_name] = true

		var ang: float = float(r) * TAU / 5.0 - 0.5
		var pos: Vector3 = Vector3(cos(ang) * 28.0, 0.0, sin(ang) * 28.0)
		pos = RivalWork.dry_place(pos)
		pos.y = TribalTerrain.get_surface_height(pos.x, pos.z)
		var inward: Vector3 = RivalWork.facing(pos)
		var side_vec: Vector3 = Vector3(-inward.z, 0.0, inward.x)

		# Beaten-earth rival village clearing

		var hut: Node3D = TribalProps.build_hut(rival_col, 2.05, "rival")
		await StageBreath.pause()
		hut.position = pos
		hut.rotation.y = atan2(inward.x, inward.z)
		add_child(hut)
		await StageBreath.pause()
		_nav.add_obstacle(pos, 2.0)

		# Rival Cauldron Hearth centerpiece with flickering light & smoke wisps
		var r_hearth_pos: Vector3 = pos + inward * 3.1 + side_vec * 0.65
		r_hearth_pos.y = TribalTerrain.get_surface_height(r_hearth_pos.x, r_hearth_pos.z)
		var rcf: Dictionary = TribalProps.build_campfire(0.76, 1.05, 6.8)
		await StageBreath.pause()
		var rcf_root: Node3D = rcf["root"] as Node3D
		rcf_root.position = r_hearth_pos
		add_child(rcf_root)
		await StageBreath.pause()
		var hearth_idx: int = _hearths.size()
		_hearths.append({
			"flame": rcf["flame"] as MeshInstance3D,
			"light": rcf["light"] as OmniLight3D,
			"smoke": rcf["smoke"] as Array,
			"base_energy": float(rcf["base_energy"]),
			"active": true,
			"phase": float(r) * 1.25 + 0.4,
		})
		_nav.add_obstacle(r_hearth_pos, 0.9)

		# Rival tribe swaying banner tinted strictly on cloth material
		var b_pos: Vector3 = pos + inward * 1.8 - side_vec * 2.4
		b_pos.y = TribalTerrain.get_surface_height(b_pos.x, b_pos.z)
		var r_banner: Node3D = TribalProps.build_tribal_banner(rival_col, 0.94)
		await StageBreath.pause()
		r_banner.position = b_pos
		r_banner.rotation.y = atan2(inward.x, inward.z)
		add_child(r_banner)
		await StageBreath.pause()
		var banner_idx: int = _banners.size()
		_banners.append({
			"node": r_banner,
			"base_rot_y": r_banner.rotation.y,
			"base_rot_z": 0.0,
			"phase": float(r) * 1.1,
			"status": "neutral",
		})
		_nav.add_obstacle(b_pos, 0.45)

		# Rival food pile + drying rack station
		var r_pile: Node3D = TribalProps.build_food_pile()
		await StageBreath.pause()
		var pile_off: Vector3 = side_vec * 3.1
		r_pile.position = Vector3(pos.x + pile_off.x, TribalTerrain.get_surface_height(pos.x + pile_off.x, pos.z + pile_off.z), pos.z + pile_off.z)
		r_pile.scale = Vector3.ONE * 0.8
		add_child(r_pile)
		await StageBreath.pause()

		var r_rack: Node3D = TribalProps.build_drying_rack(0.84)
		await StageBreath.pause()
		var r_rack_pos: Vector3 = r_pile.position - inward * 1.4 + side_vec * 1.4
		r_rack_pos.y = TribalTerrain.get_surface_height(r_rack_pos.x, r_rack_pos.z)
		r_rack.position = r_rack_pos
		r_rack.rotation.y = atan2(inward.x, inward.z) + 0.4
		add_child(r_rack)
		await StageBreath.pause()

		# Worn footpath linking rival hut to hearth and food pile
		TribalTerrain.build_dirt_path(self, pos, r_hearth_pos, 1.05, 1.05)
		await StageBreath.pause()
		TribalTerrain.build_dirt_path(self, r_hearth_pos, r_pile.position, 0.95, 1.15)
		await StageBreath.pause()

		# Lush flower & fern border around rival village clearing
		TribalTerrain.scatter_flora_border(self, pos + inward * 0.8, 4.4, 6.6, 8, rng)
		await StageBreath.pause()

		var chief: Node3D = PartMeshFactory.build_creature_actor(dna)
		await StageBreath.pause()
		MeshFuse.fuse_creature(chief)
		await StageBreath.pause()
		var chief_pos: Vector3 = pos + inward * 4.4 - side_vec * 0.7
		chief_pos.y = TribalTerrain.get_surface_height(chief_pos.x, chief_pos.z)
		chief.position = chief_pos
		add_child(chief)
		await StageBreath.pause()

		# 2 active rival gatherers per village (carry visible food bundles home!)
		var workers: Array[Dictionary] = []
		for wi: int in range(2):
			var wnode: Node3D = PartMeshFactory.build_creature_actor(dna)
			await StageBreath.pause()
			MeshFuse.fuse_creature(wnode)
			await StageBreath.pause()
			wnode.scale = Vector3.ONE * 0.78
			var wp: Vector3 = pos + Vector3(cos(float(wi) * 2.2) * 3.8, 0.0, sin(float(wi) * 2.2) * 3.8)
			wp.y = TribalTerrain.get_surface_height(wp.x, wp.z)
			wnode.position = wp
			add_child(wnode)
			await StageBreath.pause()
			var wbody: Node3D = wnode.get_node_or_null("BodyRoot") as Node3D
			var wcarry: Node3D = Node3D.new()
			wcarry.name = "CarrySocket"
			wcarry.position = Vector3(0.0, 0.74, 0.56)
			if wbody != null:
				wbody.add_child(wcarry)
			else:
				wnode.add_child(wcarry)
			workers.append({
				"node": wnode,
				"carry_socket": wcarry,
				"carry_kind": "",
				"state": "out",
				"timer": 0.0,
			})

		var init_hp: float = TribalRules.village_hp(0) * GameState.get_difficulty_health_mult()
		_rivals.append({
			"name": tribe_name,
			"owner_handle": owner_handle,
			"is_online_player": is_online_peer,
			"player_id": online_id,
			"pos": pos,
			"hearth_pos": r_hearth_pos,
			"hut": hut,
			"chief": chief,
			"banner_idx": banner_idx,
			"hearth_idx": hearth_idx,
			"workers": workers,
			"dna": dna,
			"color": rival_col,
			"hp": init_hp,
			"max_hp": init_hp,
			"cheer": 0.0,
			"relation": init_relations[r],
			"gifts": 0,
			"status": "neutral", # neutral, allied, conquered
		})


func _process(delta: float) -> void:
	var safe_delta: float = maxf(0.0, delta) if is_finite(delta) else 0.0
	_time += safe_delta

	# Animate hearths, smoke wisps, swaying banners, bobbing boats, leaping fish, and VFX
	_update_living_world(safe_delta)

	# Totem segment pop-in animation
	for ti: int in range(_totem_segments.size()):
		if ti < _totem_anim_scales.size() and _totem_anim_scales[ti] < 1.0:
			_totem_anim_scales[ti] = minf(1.0, _totem_anim_scales[ti] + safe_delta * 3.2)
			var sc_val: float = _totem_anim_scales[ti]
			if is_instance_valid(_totem_segments[ti]):
				_totem_segments[ti].scale = Vector3.ONE * sc_val

	# City Hall -> Civilization transition sequence
	if _transitioning:
		_update_transition(safe_delta)
		return

	# Camera pan from touch drag/joystick
	var mv: Vector2 = TouchInput.move_vector
	var fwd: Vector3 = Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
	var right: Vector3 = Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
	_hunt.friend.tick(safe_delta, right * mv.x - fwd * mv.y if mv.is_finite() else Vector3.ZERO)
	if _hunt.friend.is_ridden():
		# The stick leads the animal, the camera stays with it.
		var seat: Vector3 = _hunt.friend.beast.position + Vector3.UP * 2.2
		_cam_focus = _cam_focus.lerp(seat, 1.0 - exp(-5.0 * safe_delta))
		_glide = Vector3.INF
		_glide_soft = false
	elif mv.is_finite() and mv.length() > 0.05:
		_cam_focus += (right * mv.x - fwd * mv.y) * safe_delta * 18.0
		_cam_focus.x = clampf(_cam_focus.x, -38.0, 38.0)
		_cam_focus.z = clampf(_cam_focus.z, -38.0, 38.0)
		_cam_focus.y = TribalTerrain.get_surface_height(_cam_focus.x, _cam_focus.z)
		_glide = Vector3.INF
		_glide_soft = false
	elif _glide.is_finite():
		var pace: float = 2.0 if _glide_soft else 5.0
		_cam_focus = _cam_focus.lerp(_glide, 1.0 - exp(-pace * safe_delta))
		if _cam_focus.distance_to(_glide) < 0.1:
			_glide = Vector3.INF
			_glide_soft = false
	_update_camera()
	_shake = GameFeel.shake(_cam, _shake, safe_delta)

	_update_food_nodes(safe_delta)
	_work.tick(safe_delta)
	_rival_work.tick(safe_delta)
	_hunt.tick(safe_delta)
	_update_members(safe_delta)
	_ride_visit.tick(safe_delta)
	_rival_chiefs.tick(safe_delta)
	_update_travel_boat(safe_delta)
	_update_guest(safe_delta)
	_update_wild_fauna_and_eggs(safe_delta)
	_update_rivals_and_raiders(safe_delta)
	_sync_step_ear(safe_delta)
	_update_concert_minigame(safe_delta)
	_update_hud_exclusion_rects() # Containers settle late and panels come and go.
	_update_signs(safe_delta)
	_update_hud()


func _update_members(delta: float) -> void:
	var any_concert: bool = false
	var concert_r_idx: int = -1

	for m: Dictionary in _members:
		var node: Node3D = m["node"] as Node3D
		if not is_instance_valid(node):
			continue
		var role: String = str(m["role"])
		if _hunt.holds(m, delta):
			continue
		if role != "raid" and role != "defend" and role != "hunt":
			m["hp"] = minf(float(m["max_hp"]), float(m["hp"]) + delta * (9.0 if role == "rest" else 4.0))
			if role == "rest" and float(m["hp"]) >= float(m["max_hp"]):
				role = "idle"
				m["role"] = "idle"
		var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator

		# Auto-intercept nearby raiders if idle or defending
		if role == "defend" or (role == "idle" and not _raiders.is_empty()):
			var near_r: int = _find_nearest_raider(node.position, 9.5 if role == "idle" else 45.0)
			if near_r >= 0:
				var r_node: Node3D = _raiders[near_r]["node"] as Node3D
				if is_instance_valid(r_node):
					m["target"] = r_node.position
					m["target_idx"] = near_r
					role = "defend"
					m["role"] = "defend"
					_refresh_member_tool(m)

		# Follow A* path waypoints with local obstacle avoidance
		var path: PackedVector3Array = m["path"] as PackedVector3Array
		var p_idx: int = int(m["path_idx"])
		var goal_pt: Vector3 = m["target"] as Vector3
		# The last leg follows the target itself, which moves when a raider is chased.
		if p_idx < path.size() - 1:
			goal_pt = path[p_idx]

		var diff: Vector3 = goal_pt - node.position
		diff.y = 0.0
		var dist_to_goal: float = diff.length()
		var final_diff: Vector3 = (m["target"] as Vector3) - node.position
		final_diff.y = 0.0

		if dist_to_goal <= 1.25 and p_idx < path.size() - 1:
			m["path_idx"] = p_idx + 1
			goal_pt = path[p_idx + 1]
			diff = goal_pt - node.position
			diff.y = 0.0
			dist_to_goal = diff.length()

		var arrived: bool = final_diff.is_finite() and final_diff.length() <= TribeLife.reach(m, delta)
		if not arrived and diff.is_finite() and dist_to_goal > 0.35:
			var steer_in: Vector3 = _safe_norm(diff, Vector3.ZERO)
			var steer_dir: Vector3 = _work.steer(_nav, node.position, steer_in) if steer_in.length_squared() > 0.000001 else Vector3.ZERO
			steer_dir = _safe_norm(Vector3(steer_dir.x, 0.0, steer_dir.z), Vector3.ZERO)
			var base_speed: float = 6.0 if role in ["defend", "raid", "hunt"] else 5.2
			var speed: float = base_speed * _ur_speed_mult * (1.12 if _has_talent("swift") else 1.0)
			if steer_dir.length_squared() > 0.000001:
				node.position.x += steer_dir.x * delta * speed
				node.position.z += steer_dir.z * delta * speed
				node.position.y = _work.floor_at(node.position)
				node.rotation.y = lerp_angle(node.rotation.y, atan2(steer_dir.x, steer_dir.z), delta * 8.0)
				if anim != null:
					anim.move_speed = speed
			elif anim != null:
				anim.move_speed = 0.0
			# Distant dock gatherers briskly deliver food after a visible carry walk inland
			if role == "gather" and bool(m["carrying"]):
				m["gather_trip_timer"] = float(m["gather_trip_timer"]) + delta
				var home_d: float = Vector2(node.position.x - FOOD_PILE_POS.x, node.position.z - FOOD_PILE_POS.z).length()
				if home_d <= 2.2 or float(m["gather_trip_timer"]) >= TribalRules.CARRY_TIME:
					_complete_gather_delivery(m, node.position)
		else:
			if anim != null:
				anim.move_speed = 0.0
			m["timer"] = float(m["timer"]) + delta
			_animate_member_tool(m, delta, role)

			if role == "idle" and _raiders.is_empty():
				var stroll: Vector3 = TribeLife.idle(m, _members.find(m), _members, CAMPFIRE_POS, delta)
				if stroll.is_finite():
					_stroll(m, stroll)
			elif role == "gather":
				if bool(m["carrying"]):
					_complete_gather_delivery(m, node.position)
				else:
					var fi: int = int(m.get("gather_node_idx", -1))
					if fi < 0 or fi >= _food_nodes.size():
						fi = _find_nearest_food_idx(node.position, false)
						m["gather_node_idx"] = fi
					if fi < 0 or int(_food_nodes[fi].get("loads", 0)) <= 0:
						var next_fi: int = _find_nearest_food_idx(node.position, true)
						if next_fi >= 0:
							_assign_gatherer_to_food(m, next_fi)
						else:
							# Wait at the empty source until any grove or dock regrows.
							m["timer"] = 0.0
					elif float(m["timer"]) < TribeWork.WORK_TIME:
						m["timer"] = float(m["timer"]) + _work.work(m, fi, float(m["timer"]), delta)
					else:
						m["timer"] = 0.0
						_work.rest(m)
						_food_nodes[fi]["loads"] = int(_food_nodes[fi]["loads"]) - 1
						var gkind: String = str(_food_nodes[fi].get("kind", str(m["gather_kind"])))
						m["gather_kind"] = gkind
						m["carrying"] = true
						m["gather_trip_timer"] = 0.0
						_set_carry_bundle(m, gkind)
						var dest_home: Vector3 = Vector3(FOOD_PILE_POS.x, TribalTerrain.get_surface_height(FOOD_PILE_POS.x, FOOD_PILE_POS.z), FOOD_PILE_POS.z)
						m["target"] = dest_home
						m["path"] = _work.route(_nav, node.position, dest_home)
						m["path_idx"] = 0
			elif role == "tame":
				var wi: int = int(m["target_idx"])
				if wi >= 0 and wi < _wild_animals.size() and not bool(_wild_animals[wi]["tamed"]) and is_instance_valid(_wild_animals[wi]["node"]):
					if float(m["timer"]) >= 0.7:
						m["timer"] = 0.0
						if anim != null:
							anim.trigger_emote("charm")
						var cur_tame: float = float(_wild_animals[wi]["tame_progress"])
						if not is_finite(cur_tame):
							cur_tame = 0.0
						_wild_animals[wi]["tame_progress"] = clampf(cur_tame + 35.0, 0.0, 100.0)
						AudioSynth.play_sing(1.25)
						if float(_wild_animals[wi]["tame_progress"]) >= 100.0:
							_complete_tame(wi)
							m["role"] = "idle"
				else:
					m["role"] = "idle"
			elif role == "gift":
				var gi: int = int(m["target_idx"])
				if gi >= 0 and gi < _rivals.size():
					_deliver_gift(gi)
				m["role"] = "idle"
				_refresh_member_tool(m)
			elif role == "music":
				var ri: int = int(m["target_idx"])
				if ri >= 0 and ri < _rivals.size() and str(_rivals[ri]["status"]) == "neutral" and not _feast_due():
					any_concert = true
					concert_r_idx = ri
					if float(m["timer"]) >= 1.55:
						m["timer"] = 0.0
						if anim != null:
							anim.trigger_emote("sing" if randf() > 0.4 else "dance")
						_spawn_concert_wave(node.position + Vector3(0.0, 0.9, 0.0))
						_advance_concert(ri, 1.4 + float(_music_bonus) * 0.06, false)
				else:
					m["role"] = "idle"
			elif role == "raid":
				var ri2: int = int(m["target_idx"])
				if ri2 >= 0 and ri2 < _rivals.size() and str(_rivals[ri2]["status"]) == "neutral" and not _feast_due():
					if float(m["timer"]) >= 1.15:
						m["timer"] = 0.0
						if anim != null:
							anim.trigger_emote("strike")
						_spawn_swing_arc(node, Color(1.0, 0.45, 0.25, 0.85))
						_advance_raid(ri2, 9.0 + float(_weapon_bonus) * 0.5)
				else:
					m["role"] = "idle"
			elif role == "hunt":
				if _hunt.can_be_hunted():
					_hunt.strike(m)
				elif not _hunt.is_here():
					m["role"] = "idle"
			elif role == "haul":
				_hunt.haul(m)
			elif role == "serenade":
				_hunt.sway(m)
			elif role == "defend":
				var rdi: int = _find_nearest_raider(node.position, 2.6)
				if rdi >= 0:
					if float(m["timer"]) >= 0.85:
						m["timer"] = 0.0
						if anim != null:
							anim.trigger_emote("strike")
						_spawn_swing_arc(node, Color(1.0, 0.88, 0.36, 0.90))
						_damage_raider(rdi, 26.0 + float(_weapon_bonus))
				elif _raiders.is_empty():
					m["role"] = "idle"

	_concert_active = any_concert
	_concert_rival_idx = concert_r_idx
	if _concert_active and _concert_rival_idx >= 0 and _concert_rival_idx < _rivals.size():
		_concert_wave_timer -= delta
		if _concert_wave_timer <= 0.0:
			_concert_wave_timer = 0.85
			var cr_pos: Vector3 = _rivals[_concert_rival_idx]["pos"] as Vector3
			_spawn_concert_wave(cr_pos + Vector3(0.0, 0.45, 0.0))


func _animate_member_tool(m: Dictionary, delta: float, role: String) -> void:
	var sock: Node3D = m["tool_socket"] as Node3D
	if not is_instance_valid(sock):
		return
	m["swing_phase"] = float(m["swing_phase"]) + delta * 10.0
	var ph: float = float(m["swing_phase"])
	if role == "raid" or role == "defend" or role == "hunt":
		sock.rotation.x = sin(ph * 1.4) * 0.75
		sock.rotation.z = 0.0
	elif role == "music" or role == "serenade":
		sock.rotation.z = sin(ph * 1.6) * 0.45
		sock.rotation.x = cos(ph * 1.2) * 0.25
	else:
		sock.rotation.x = lerpf(sock.rotation.x, 0.0, delta * 8.0)
		sock.rotation.z = lerpf(sock.rotation.z, 0.0, delta * 8.0)


func _refresh_member_tool(m: Dictionary) -> void:
	var sock: Node3D = m["tool_socket"] as Node3D
	if not is_instance_valid(sock):
		return
	var role: String = str(m["role"])
	var desired: String = ""
	if role == "gather":
		# Hands free for fruit, a spear for fish.
		desired = "spear" if str(m["gather_kind"]) == "fish" else ""
	elif role == "haul" or role == "ride" or (role == "serenade" and _owned_instruments.is_empty()):
		desired = ""
	elif role == "hunt" and _owned_weapons.is_empty():
		desired = "spear"
	elif role == "gift":
		desired = "gift"
	elif role in ["raid", "defend", "hunt"] and not _owned_weapons.is_empty():
		desired = _owned_weapons[_owned_weapons.size() - 1]
	elif role in ["music", "serenade"] and not _owned_instruments.is_empty():
		if _owned_instruments.has(_requested_inst):
			desired = _requested_inst
		else:
			desired = _owned_instruments[_owned_instruments.size() - 1]
	elif not _owned_weapons.is_empty():
		desired = _owned_weapons[_owned_weapons.size() - 1]
	elif not _owned_instruments.is_empty():
		desired = _owned_instruments[_owned_instruments.size() - 1]

	if desired == str(m["tool_id"]):
		return
	for ch: Node in sock.get_children():
		ch.queue_free()
	m["tool_id"] = desired
	if desired == "gift":
		sock.add_child(TribalProps.build_gift_basket())
	elif not desired.is_empty():
		sock.add_child(TribalProps.build_tool_mesh(desired))


func _refresh_all_member_tools() -> void:
	for m: Dictionary in _members:
		_refresh_member_tool(m)


func _update_wild_fauna_and_eggs(delta: float) -> void:
	var tamed_count: int = 0
	for wa: Dictionary in _wild_animals:
		var node: Node3D = wa["node"] as Node3D
		if not is_instance_valid(node):
			continue
		var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		var is_tamed: bool = bool(wa["tamed"])
		if is_tamed:
			tamed_count += 1
		wa["wander_timer"] = float(wa["wander_timer"]) - delta
		var tgt: Vector3 = wa["target"] as Vector3
		var diff: Vector3 = tgt - node.position
		diff.y = 0.0

		if diff.is_finite() and diff.length() > 0.6:
			var sp: float = 3.8 if is_tamed else 2.2
			var dir: Vector3 = _safe_norm(diff, Vector3.ZERO)
			if dir.length_squared() > 0.000001:
				node.position.x += dir.x * delta * sp
				node.position.z += dir.z * delta * sp
				node.position.y = TribalTerrain.get_surface_height(node.position.x, node.position.z)
				node.rotation.y = lerp_angle(node.rotation.y, atan2(dir.x, dir.z), delta * 6.0)
				if anim != null:
					anim.move_speed = sp
			elif anim != null:
				anim.move_speed = 0.0
		else:
			if anim != null:
				anim.move_speed = 0.0
			if float(wa["wander_timer"]) <= 0.0:
				wa["wander_timer"] = randf_range(2.2, 4.5)
				if is_tamed:
					var a: float = randf() * TAU
					var r: float = randf_range(0.4, PEN_RADIUS - 0.9)
					var nt: Vector3 = Vector3(PEN_CENTER.x + cos(a) * r, 0.0, PEN_CENTER.z + sin(a) * r)
					nt.y = TribalTerrain.get_surface_height(nt.x, nt.z)
					wa["target"] = nt
				else:
					var home: Vector3 = wa["home"] as Vector3
					var a2: float = randf() * TAU
					var r2: float = randf_range(1.5, 4.5)
					var nt2: Vector3 = Vector3(home.x + cos(a2) * r2, 0.0, home.z + sin(a2) * r2)
					nt2.y = TribalTerrain.get_surface_height(nt2.x, nt2.z)
					wa["target"] = nt2

	# Passive egg laying from tamed animals in pen
	if tamed_count > 0:
		_egg_spawn_timer += delta * float(tamed_count)
		if _egg_spawn_timer >= 6.5 and _pen_eggs.size() < 6:
			_egg_spawn_timer = 0.0
			_spawn_pen_egg()

	# Update eggs (gentle bob + auto-harvest after 4.5s)
	var keep_eggs: Array[Dictionary] = []
	for egg: Dictionary in _pen_eggs:
		var enode: Node3D = egg["node"] as Node3D
		if not is_instance_valid(enode):
			continue
		egg["age"] = float(egg["age"]) + delta
		enode.rotation.y += delta * 1.4
		if float(egg["age"]) >= 4.5:
			var epos: Vector3 = enode.position
			enode.queue_free()
			var egg_food: int = 5 + (3 if _has_talent("herders") else 0)
			GameState.add_food(egg_food)
			AudioSynth.play_eat()
			_spawn_world_text(epos + Vector3(0.0, 1.4, 0.0), "+%d Nahrung" % egg_food, UITheme.ACCENT_AMBER, 16)
		else:
			keep_eggs.append(egg)
	_pen_eggs = keep_eggs


func _spawn_pen_egg() -> void:
	var a: float = randf() * TAU
	var r: float = randf_range(0.5, PEN_RADIUS - 0.95)
	var p: Vector3 = Vector3(PEN_CENTER.x + cos(a) * r, 0.0, PEN_CENTER.z + sin(a) * r)
	p.y = TribalTerrain.get_surface_height(p.x, p.z)
	var egg_node: Node3D = TribalProps.build_egg_mesh()
	egg_node.position = p
	add_child(egg_node)
	_pen_eggs.append({"node": egg_node, "pos": p, "age": 0.0})


func _complete_tame(wi: int) -> void:
	if wi < 0 or wi >= _wild_animals.size():
		return
	var wa: Dictionary = _wild_animals[wi]
	if bool(wa.get("tamed", false)):
		return
	wa["tamed"] = true
	wa["tame_progress"] = 100.0
	wa["target"] = Vector3(PEN_CENTER.x, TribalTerrain.get_surface_height(PEN_CENTER.x, PEN_CENTER.z), PEN_CENTER.z)
	var wnode: Node3D = wa["node"] as Node3D
	if is_instance_valid(wnode):
		_spawn_world_text(wnode.position + Vector3(0.0, 2.2, 0.0), "Gezähmt!", UITheme.ACCENT_CYAN, 19)
	_set_status("Wildtier gezähmt! Es zieht ins Gehege und legt Nahrungs-Eier!")
	AudioSynth.play_evolve()


func _update_rivals_and_raiders(delta: float) -> void:
	# Rival active gathering AI + defence
	for ri: int in range(_rivals.size()):
		var rv: Dictionary = _rivals[ri]
		var rpos: Vector3 = rv["pos"] as Vector3
		if str(rv["status"]) == "conquered":
			_rival_work.work(ri, rv, delta)
			continue
		if str(rv["status"]) == "neutral":
			_defend_village(ri, delta)
		var hut_node: Node3D = rv.get("hut", null) as Node3D
		var hp_left: float = float(rv["hp"]) / maxf(1.0, float(rv["max_hp"]))
		# The open plate of the sign shows the same bar.
		var bar_free: bool = str(rv["status"]) == "neutral" and _signs.signs[ri].grow < 0.5
		GameFeel.update_hp_bar(hut_node, hp_left if bar_free else 0.0, 4.4, 3.2)

		_rival_work.work(ri, rv, delta)

	# Periodic rival food-raiding parties
	_raid_cooldown -= delta
	if _raid_cooldown <= 0.0 and _raiders.is_empty():
		var pause: Vector2 = TribalRules.raid_pause(_united_count())
		_raid_cooldown = randf_range(pause.x, pause.y)
		_maybe_launch_rival_raid()

	# Update active raiders
	var keep_raiders: Array[Dictionary] = []
	for rd: Dictionary in _raiders:
		var rnode: Node3D = rd["node"] as Node3D
		if not is_instance_valid(rnode):
			continue
		var rhp: float = float(rd["hp"])
		if not is_finite(rhp) or rhp <= 0.0:
			rnode.queue_free()
			continue
		var anim: ProceduralAnimator = rnode.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		var home_pos: Vector3 = rd["home"] as Vector3
		var tgt: Vector3 = Vector3(FOOD_PILE_POS.x, TribalTerrain.get_surface_height(FOOD_PILE_POS.x, FOOD_PILE_POS.z), FOOD_PILE_POS.z)
		if bool(rd["returning"]):
			tgt = home_pos
		var diff: Vector3 = tgt - rnode.position
		diff.y = 0.0
		# Home is the middle of a hut that pushes everyone away, so its yard is close enough.
		var reach: float = 4.5 if bool(rd["returning"]) else 1.35
		if diff.is_finite() and diff.length() > reach:
			var sdir_in: Vector3 = _safe_norm(diff, Vector3.ZERO)
			var sdir: Vector3 = _nav.steer_around_obstacles(rnode.position, sdir_in, 0.55) if sdir_in.length_squared() > 0.000001 else Vector3.ZERO
			sdir = _safe_norm(Vector3(sdir.x, 0.0, sdir.z), Vector3.ZERO)
			if sdir.length_squared() > 0.000001:
				rnode.position.x += sdir.x * delta * 4.4
				rnode.position.z += sdir.z * delta * 4.4
				rnode.position.y = TribalTerrain.get_surface_height(rnode.position.x, rnode.position.z)
				rnode.rotation.y = lerp_angle(rnode.rotation.y, atan2(sdir.x, sdir.z), delta * 7.0)
				if anim != null:
					anim.move_speed = 4.4
			elif anim != null:
				anim.move_speed = 0.0
			keep_raiders.append(rd)
		else:
			if not bool(rd["returning"]):
				# Steal food from player's pile and flee!
				var max_theft: int = TribalRules.raid_theft(_united_count())
				if _has_talent("watch"):
					max_theft = maxi(1, floori(float(max_theft) * 0.5))
				var stolen: int = clampi(mini(GameState.food_points, max_theft), 0, max_theft)
				if stolen > 0:
					GameState.add_food(-stolen)
					_set_status("Rivalen haben %d Nahrung gestohlen! Verteidige das Lager!" % stolen)
				else:
					_set_status("Rivalen plündern deinen leeren Vorrat! Verteidige das Lager!")
				rd["returning"] = true
				AudioSynth.play_bite()
				keep_raiders.append(rd)
			else:
				rnode.queue_free()
	_raiders = keep_raiders


## An attacked village strikes back; beaten members limp home and recover at the fire.
func _defend_village(ri: int, delta: float) -> void:
	var rv: Dictionary = _rivals[ri]
	var attackers: Array[Dictionary] = []
	for m: Dictionary in _members:
		if str(m["role"]) == "raid" and int(m["target_idx"]) == ri and is_instance_valid(m["node"]):
			if (m["node"] as Node3D).position.distance_to(rv["pos"] as Vector3) < 7.0:
				attackers.append(m)
	if attackers.is_empty():
		rv["hp"] = minf(float(rv["max_hp"]), float(rv["hp"]) + delta * 2.5)
		return
	rv["strike_cd"] = float(rv.get("strike_cd", 1.2)) - delta
	if float(rv["strike_cd"]) > 0.0:
		return
	rv["strike_cd"] = 0.75
	var victim: Dictionary = attackers[randi() % attackers.size()]
	var vn: Node3D = victim["node"] as Node3D
	var dmg: float = TribalRules.village_strike(_united_count()) * GameState.get_difficulty_damage_mult()
	victim["hp"] = maxf(0.0, float(victim["hp"]) - dmg)
	_spawn_swing_arc(vn, Color(1.0, 0.36, 0.28, 0.9))
	_spawn_world_text(vn.position + Vector3(0.0, 2.0, 0.0), "-%d" % int(round(dmg)), UITheme.ACCENT_RED, 18)
	GameFeel.sound(["play_hurt", "play_bite"])
	_shake = maxf(_shake, 0.14)
	if float(victim["hp"]) > 0.0:
		return
	_send_home(victim)
	if attackers.size() <= 1:
		_set_status("%s hat euren Überfall abgewehrt! Baut Waffenhütten oder kommt mit mehr Leuten." % str(rv["name"]))
	else:
		_set_status("Ein Stammesmitglied ist verletzt und erholt sich am Feuer.")


func _stroll(m: Dictionary, to: Vector3) -> void:
	to.y = TribalTerrain.get_surface_height(to.x, to.z)
	m["target"] = to
	m["path"] = _nav.find_path((m["node"] as Node3D).position, to)
	m["path_idx"] = 0


func _send_home(m: Dictionary) -> void:
	var node: Node3D = m["node"] as Node3D
	var dest: Vector3 = CAMPFIRE_POS + Vector3(randf_range(-2.4, 2.4), 0.0, randf_range(1.4, 2.6))
	dest.y = TribalTerrain.get_surface_height(dest.x, dest.z)
	m["role"] = "rest"
	m["target"] = dest
	m["path"] = _nav.find_path(node.position, dest)
	m["path_idx"] = 0
	_refresh_member_tool(m)


func _maybe_launch_rival_raid() -> void:
	var candidates: Array[int] = []
	for ri: int in range(_rivals.size()):
		var rv: Dictionary = _rivals[ri]
		if str(rv["status"]) == "neutral" and float(rv["relation"]) < 25.0:
			candidates.append(ri)
	if candidates.is_empty():
		return
	var pick: int = candidates[randi() % candidates.size()]
	var rv_pick: Dictionary = _rivals[pick]
	var origin: Vector3 = rv_pick["pos"] as Vector3
	var dna: Dictionary = rv_pick["dna"] as Dictionary
	var united: int = _united_count()
	var party_size: int = TribalRules.raid_party(united)
	var r_hp: float = TribalRules.raider_hp(united) * GameState.get_difficulty_health_mult()
	var half_span: float = float(party_size - 1) * 0.5
	for k: int in range(party_size):
		var rn: Node3D = PartMeshFactory.build_creature_actor(dna)
		MeshFuse.fuse_creature(rn)
		rn.scale = Vector3.ONE * 0.85
		var sp: Vector3 = origin + Vector3((float(k) - half_span) * 1.6, 0.0, 2.2)
		sp.y = TribalTerrain.get_surface_height(sp.x, sp.z)
		rn.position = sp
		# Give raider a visible spear
		var br: Node3D = rn.get_node_or_null("BodyRoot") as Node3D
		if br != null:
			var sp_mesh: Node3D = TribalProps.build_tool_mesh("spear")
			sp_mesh.position = Vector3(0.55, 0.7, 0.25)
			br.add_child(sp_mesh)
		add_child(rn)
		_raiders.append({
			"node": rn,
			"rival_idx": pick,
			"home": origin,
			"hp": r_hp,
			"returning": false,
		})
	_set_status("ALARM: Plünderer von %s greifen deinen Nahrungsvorrat an!" % str(rv_pick["name"]))
	AudioSynth.play_bite()


func _find_nearest_raider(pos: Vector3, max_dist: float) -> int:
	var best: int = -1
	var best_d: float = max_dist
	if not pos.is_finite() or not is_finite(max_dist):
		return best
	for i: int in range(_raiders.size()):
		var rn: Node3D = _raiders[i]["node"] as Node3D
		if not is_instance_valid(rn):
			continue
		var d: float = pos.distance_to(rn.position)
		if d < best_d:
			best_d = d
			best = i
	return best


func _damage_raider(r_idx: int, dmg: float) -> void:
	if r_idx < 0 or r_idx >= _raiders.size():
		return
	if not is_finite(dmg) or dmg <= 0.0:
		return
	var prev_hp: float = float(_raiders[r_idx]["hp"])
	if not is_finite(prev_hp) or prev_hp <= 0.0:
		return
	var dealt: float = dmg * (1.2 if _has_talent("arms") else 1.0)
	var next_hp: float = maxf(0.0, prev_hp - dealt)
	_raiders[r_idx]["hp"] = next_hp
	AudioSynth.play_bite()
	if next_hp <= 0.0:
		var rnode: Node3D = _raiders[r_idx]["node"] as Node3D
		if is_instance_valid(rnode):
			_spawn_world_text(rnode.position + Vector3(0.0, 2.0, 0.0), "+6 Nahrung", UITheme.ACCENT_AMBER, 17)
		GameState.add_food(6)
		_set_status("Plünderer abgewehrt! (+6 Nahrung erbeutet)")


func _layout_beat_track() -> void:
	if not is_instance_valid(_beat_track) or not is_instance_valid(_beat_cursor) or not is_instance_valid(_beat_sweet):
		return
	if not is_finite(_beat_pos):
		_beat_pos = 0.5
	var tw: float = _beat_track.size.x
	if tw <= 1.0:
		tw = maxf(180.0, _beat_track.custom_minimum_size.x)
	var th: float = _beat_track.size.y if _beat_track.size.y > 1.0 else 24.0
	var sweet_w: float = clampf(0.24 + float(_owned_instruments.size()) * 0.05, 0.24, 0.42)
	var pad_x: float = 3.0
	var usable_w: float = maxf(120.0, tw - pad_x * 2.0)
	var sweet_px: float = usable_w * sweet_w
	var sweet_h: float = maxf(12.0, th - 6.0)
	_beat_sweet.position = Vector2(pad_x + (usable_w - sweet_px) * 0.5, (th - sweet_h) * 0.5)
	_beat_sweet.size = Vector2(sweet_px, sweet_h)
	var cursor_w: float = 10.0
	var cursor_h: float = maxf(16.0, th - 2.0)
	_beat_cursor.size = Vector2(cursor_w, cursor_h)
	var travel_max: float = maxf(0.0, usable_w - cursor_w)
	_beat_cursor.position = Vector2(pad_x + clampf(_beat_pos, 0.0, 1.0) * travel_max, (th - cursor_h) * 0.5)


func _sync_concert_orb_highlights() -> void:
	if not is_instance_valid(_concert_panel) or not _concert_panel.is_inside_tree():
		return
	var active_key: String = _requested_inst if _concert_active else ""
	if active_key == _last_highlighted_inst:
		return
	_last_highlighted_inst = active_key
	for iid: String in _concert_inst_orbs.keys():
		var orb: Button = _concert_inst_orbs[iid] as Button
		if not is_instance_valid(orb):
			continue
		var is_req: bool = (active_key != "" and iid == active_key)
		var accent: Color = _concert_inst_accents.get(iid, UITheme.ACCENT_CYAN) as Color
		UITheme.set_orb_active(orb, is_req, accent)
		UITheme.set_orb_pulse(orb, is_req)


func _update_concert_minigame(delta: float) -> void:
	if _concert_feedback_timer > 0.0:
		_concert_feedback_timer = maxf(0.0, _concert_feedback_timer - delta)
	if is_instance_valid(_concert_panel):
		_concert_panel.visible = _concert_active
	_sync_concert_orb_highlights()
	if not _concert_active:
		return
	if not is_finite(_beat_pos):
		_beat_pos = 0.5
	if not is_finite(_beat_dir) or _beat_dir == 0.0:
		_beat_dir = 1.0

	var speed: float = 0.85 + minf(0.45, float(_concert_combo) * 0.06)
	_beat_pos += _beat_dir * delta * speed
	if _beat_pos >= 1.0:
		_beat_pos = 1.0
		_beat_dir = -1.0
	elif _beat_pos <= 0.0:
		_beat_pos = 0.0
		_beat_dir = 1.0

	_layout_beat_track()


func _on_concert_instrument_pressed(inst_id: String) -> void:
	if _transitioning:
		return
	if _feast_due():
		_show_feast_gate_status()
		return
	var target_ri: int = _concert_rival_idx
	if target_ri < 0 or target_ri >= _rivals.size() or str(_rivals[target_ri]["status"]) != "neutral":
		target_ri = _get_active_rival_idx()
	if target_ri < 0:
		return
	if not is_finite(_beat_pos):
		_beat_pos = 0.5

	var sweet_half: float = clampf(0.12 + float(_owned_instruments.size()) * 0.025, 0.12, 0.21)
	var in_sweet: bool = absf(_beat_pos - 0.5) <= sweet_half
	var right_inst: bool = (inst_id == _requested_inst)
	var has_hut: bool = _owned_instruments.has(inst_id)

	var gain: float = 4.0
	var concert_pos: Vector3 = (_rivals[target_ri]["pos"] as Vector3) + Vector3(0.0, 1.8, 0.0)
	var before_cheer: float = float(_rivals[target_ri]["cheer"])
	if right_inst and in_sweet:
		_concert_combo += 1
		gain = 13.0 + float(_music_bonus) * 0.4 + (5.0 if has_hut else 0.0) + float(mini(_concert_combo, 5)) * 2.0
		_spawn_concert_wave(concert_pos, true)
		_spawn_world_text(concert_pos + Vector3(0.0, 1.2, 0.0), "PERFEKT!", UITheme.ACCENT_GREEN, 21)
		AudioSynth.play_sing(1.35)
		_trigger_tribe_emote("dance")
	elif right_inst:
		gain = 6.0 + float(_music_bonus) * 0.2 + (3.0 if has_hut else 0.0)
		_spawn_concert_wave(concert_pos, false)
		_spawn_world_text(concert_pos + Vector3(0.0, 1.2, 0.0), "GUT!", UITheme.ACCENT_CYAN, 18)
		AudioSynth.play_sing(1.1)
		_trigger_tribe_emote("sing")
	else:
		_concert_combo = 0
		gain = 0.0
		var rv: Dictionary = _rivals[target_ri]
		rv["cheer"] = clampf(float(rv["cheer"]) - 6.0, 0.0, 100.0)
		_concert_feedback = "Falscher Ton (-6)! Gewünscht: %s" % _inst_label(_requested_inst)
		AudioSynth.play_click()

	_concert_feedback_timer = 1.6
	_advance_concert(target_ri, gain, true)
	if right_inst:
		var actual_gain: int = int(round(maxf(0.0, float(_rivals[target_ri]["cheer"]) - before_cheer)))
		if in_sweet:
			_concert_feedback = "PERFEKT! Combo x%d (+%d Jubel)" % [_concert_combo, actual_gain]
		else:
			_concert_feedback = "GUT! (+%d Jubel)" % actual_gain

	var pool: Array[String] = ["horn", "maraca", "drum"]
	_requested_inst = pool[randi() % pool.size()]
	_sync_concert_orb_highlights()
	_refresh_all_member_tools()


func _trigger_tribe_emote(emote: String) -> void:
	for m: Dictionary in _members:
		var node: Node3D = m["node"] as Node3D
		if not is_instance_valid(node):
			continue
		var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if anim != null:
			anim.trigger_emote(emote)


func _advance_concert(r_idx: int, amt: float, by_player: bool = false) -> void:
	if _feast_due():
		return
	if r_idx < 0 or r_idx >= _rivals.size():
		return
	if not is_finite(amt) or amt <= 0.0:
		return
	var r: Dictionary = _rivals[r_idx]
	if str(r["status"]) != "neutral":
		return
	var cur_cheer: float = float(r["cheer"])
	if not is_finite(cur_cheer):
		cur_cheer = 0.0
	var cur_rel: float = float(r["relation"])
	if not is_finite(cur_rel):
		cur_rel = 0.0
	var united: int = _united_count()
	var gain: float = amt * TribalRules.cheer_factor(united)
	if _has_talent("voice"):
		gain *= 1.2
	var needed_inst: int = TribalRules.instruments_needed(united)
	var missing_inst: bool = _owned_instruments.size() < needed_inst
	var cap: float = 100.0
	if missing_inst:
		cap = minf(cap, TribalRules.CHEER_WITHOUT_INSTRUMENTS)
	if not by_player:
		cap = minf(cap, TribalRules.CHEER_BY_HUM)
	var raw_next: float = clampf(cur_cheer + gain, 0.0, 100.0)
	# Caps never pull cheer backwards if player notes already lifted it higher.
	var next_cheer: float = maxf(cur_cheer, minf(raw_next, cap))
	if missing_inst and by_player and raw_next >= TribalRules.CHEER_WITHOUT_INSTRUMENTS:
		if _time - _inst_hint_time >= 5.0:
			_inst_hint_time = _time
			_set_status("%s will mehr Instrumente hören: %d von %d Hütten." % [str(r["name"]), _owned_instruments.size(), needed_inst])
	var applied: float = next_cheer - cur_cheer
	r["cheer"] = next_cheer
	r["relation"] = clampf(cur_rel + applied * 0.45, -100.0, 100.0)
	AudioSynth.play_sing(1.1)
	if float(r["cheer"]) >= 100.0:
		_complete_rival(r_idx, "allied")


func _advance_raid(r_idx: int, dmg: float) -> void:
	if _feast_due():
		return
	if r_idx < 0 or r_idx >= _rivals.size():
		return
	if not is_finite(dmg) or dmg <= 0.0:
		return
	var r: Dictionary = _rivals[r_idx]
	if str(r["status"]) != "neutral":
		return
	var cur_hp: float = float(r["hp"])
	if not is_finite(cur_hp):
		cur_hp = float(r["max_hp"])
	var cur_rel: float = float(r["relation"])
	if not is_finite(cur_rel):
		cur_rel = 0.0
	var dealt: float = dmg * (1.2 if _has_talent("arms") else 1.0)
	r["hp"] = clampf(cur_hp - dealt, 0.0, float(r["max_hp"]))
	r["relation"] = clampf(cur_rel - 14.0, -100.0, 100.0)
	AudioSynth.play_bite()
	if float(r["hp"]) <= 0.0:
		_complete_rival(r_idx, "conquered")


func _deliver_gift(r_idx: int) -> void:
	if _feast_due():
		return
	if r_idx < 0 or r_idx >= _rivals.size():
		return
	var r: Dictionary = _rivals[r_idx]
	if str(r["status"]) != "neutral":
		return
	var cur_rel: float = float(r["relation"])
	if not is_finite(cur_rel):
		cur_rel = 0.0
	var cur_cheer: float = float(r["cheer"])
	if not is_finite(cur_cheer):
		cur_cheer = 0.0
	var given: int = maxi(0, int(r.get("gifts", 0)))
	var cheer_gain: float = TribalRules.gift_cheer(given)
	var rel_gain: float = 34.0
	if _has_talent("gifts"):
		cheer_gain *= 1.5
		rel_gain *= 1.5
	r["gifts"] = given + 1
	r["relation"] = clampf(cur_rel + rel_gain, -100.0, 100.0)
	# Gifts cap at CHEER_BY_GIFTS and never reduce higher concert cheer.
	r["cheer"] = clampf(maxf(cur_cheer, minf(cur_cheer + cheer_gain, TribalRules.CHEER_BY_GIFTS)), 0.0, 100.0)
	AudioSynth.play_dna()
	SharedWorldManager.report_encounter(str(r.get("player_id", "")), "gift")
	_set_status("Geschenk an %s überreicht! Stimmung verbessert (%s)." % [str(r["name"]), _mood_text(r)])
	if float(r["cheer"]) >= 100.0:
		_complete_rival(r_idx, "allied")


## With restoring the village only gets its final look and totem, without rewards.
func _complete_rival(r_idx: int, outcome: String, restoring: bool = false) -> void:
	if r_idx < 0 or r_idx >= _rivals.size():
		return
	if outcome != "allied" and outcome != "conquered":
		return
	var r: Dictionary = _rivals[r_idx]
	if str(r.get("status", "neutral")) != "neutral":
		return
	var rpos: Vector3 = r["pos"] as Vector3
	r["status"] = outcome
	if not restoring:
		SharedWorldManager.report_encounter(str(r.get("player_id", "")), "befriended" if outcome == "allied" else "defeated")
	if outcome == "allied":
		_allied_count += 1
		r["relation"] = 100.0
	else:
		_conquered_count += 1
		r["relation"] = -100.0
		var rhut: Node3D = r.get("hut", null) as Node3D
		if is_instance_valid(rhut):
			rhut.scale = Vector3(1.0, 0.35, 1.0)
	if not restoring:
		_rescale_neutral_villages()
	if restoring:
		pass
	elif outcome == "allied":
		GameState.add_food(20)
		_set_status("Stamm %s verbündet! (+20 Nahrung & Friedens-Totem)" % str(r["name"]))
		_spawn_world_text(rpos + Vector3(0.0, 4.2, 0.0), "Stamm verbündet!", Color(0.36, 1.0, 0.62), 24)
		_spawn_world_text(rpos + Vector3(0.0, 3.2, 0.0), "+20 Nahrung", UITheme.ACCENT_AMBER, 18)
	else:
		GameState.add_food(25)
		_set_status("Stamm %s erobert! (+25 Nahrung & Krieger-Totem)" % str(r["name"]))
		_spawn_world_text(rpos + Vector3(0.0, 4.2, 0.0), "Erobert!", Color(1.0, 0.42, 0.32), 24)
		_spawn_world_text(rpos + Vector3(0.0, 3.2, 0.0), "+25 Nahrung", UITheme.ACCENT_AMBER, 18)

	# Update rival banner posture & hearth glow
	var b_idx: int = int(r.get("banner_idx", -1))
	if b_idx >= 0 and b_idx < _banners.size():
		_banners[b_idx]["status"] = outcome
		if outcome == "conquered":
			_banners[b_idx]["base_rot_z"] = 0.28
			var bnode: Node3D = _banners[b_idx]["node"] as Node3D
			if is_instance_valid(bnode):
				bnode.scale = Vector3.ONE * 0.72
	var h_idx: int = int(r.get("hearth_idx", -1))
	if h_idx >= 0 and h_idx < _hearths.size():
		if outcome == "conquered":
			_hearths[h_idx]["active"] = false
		else:
			_hearths[h_idx]["base_energy"] = 1.45


	# Add newly carved totem segment (distinct ally vs conquer design)
	var tier_idx: int = _totem_segments.size()
	if tier_idx < 5 and is_instance_valid(_totem_root):
		var seg: Node3D = TribalProps.build_totem_segment(outcome, r["color"] as Color)
		seg.position = Vector3(0.0, 0.56 + float(tier_idx) * 0.96, 0.0)
		seg.scale = Vector3.ONE * 0.05
		_totem_root.add_child(seg)
		_totem_segments.append(seg)
		_totem_anim_scales.append(0.05)
		if restoring:
			return
		_spawn_totem_upgrade_burst(outcome, r["color"] as Color, seg.position.y + 0.5)
		_spawn_world_text(_totem_root.position + Vector3(0.0, seg.position.y + 1.5, 0.0), "Totem gewachsen!", Color(1.0, 0.92, 0.36), 21)

	var ch_completed: bool = GameState.record_challenge_progress("tribal_revier_ally", 1)
	var total_done: int = _allied_count + _conquered_count
	var played_milestone: bool = false
	if total_done >= 5 and not _tribal_milestone_unlocked:
		_tribal_milestone_unlocked = true
		var unlocked_ms: bool = GameState.unlock_milestone("tribal_complete")
		var unlocked_ur: bool = GameState.unlock_ur_mutation("ur_tribal_totem")
		if unlocked_ms or unlocked_ur:
			AudioSynth.play_milestone()
			played_milestone = true
		if is_instance_valid(_totem_root):
			_spawn_world_text(_totem_root.position + Vector3(0.0, 6.2, 0.0), "Ur-Totem & Meilenstein!", UITheme.ACCENT_AMBER, 22)
		_set_status("Alle 5 Stämme vereint! Meilenstein & Ur-Totem freigeschaltet – baue das Rathaus!")
	elif ch_completed and not played_milestone:
		AudioSynth.play_milestone()
		_spawn_world_text(rpos + Vector3(0.0, 5.2, 0.0), "Revier-Challenge!", UITheme.ACCENT_AMBER, 20)

	AudioSynth.play_evolve()


func _mood_text(r: Dictionary) -> String:
	var st: String = str(r["status"])
	if st == "allied":
		return "Verbündet"
	if st == "conquered":
		return "Erobert"
	var rel: float = float(r["relation"])
	if not is_finite(rel):
		rel = 0.0
	if rel <= -30.0:
		return "Feindlich"
	if rel < 0.0:
		return "Misstrauisch"
	if rel >= 30.0:
		return "Freundlich"
	return "Neutral"


func _rival_mood_icon_name(r: Dictionary) -> String:
	var st: String = str(r.get("status", ""))
	if st == "allied":
		return "diplomacy"
	if st == "conquered":
		return "combat"
	var rel: float = float(r.get("relation", 0.0))
	if not is_finite(rel):
		rel = 0.0
	if rel <= -30.0:
		return "combat"
	if rel < 0.0:
		return "shield"
	if rel >= 30.0:
		return "charm"
	return "tribe"


func _mood_color_from_relation(rel: float, st: String) -> Color:
	if st == "allied":
		return UITheme.ACCENT_GREEN
	if st == "conquered":
		return Color(0.55, 0.55, 0.60)
	if not is_finite(rel):
		rel = 0.0
	if rel <= -30.0:
		return UITheme.ACCENT_RED
	if rel < 0.0:
		return Color(0.98, 0.55, 0.24)
	if rel >= 30.0:
		return UITheme.ACCENT_CYAN
	return UITheme.ACCENT_AMBER


func _on_world_tap(screen_pos: Vector2) -> void:
	if not is_instance_valid(_cam) or _transitioning:
		return
	if _travel_boat.sailing >= 0.0:
		return
	# The signs lie on top of everything in the world, so they come first.
	var sign_idx: int = _signs.hit(screen_pos)
	if sign_idx >= 0:
		_tap_sign(sign_idx)
		return
	if _guest != null and _guest.is_hit(_cam, screen_pos):
		_greet_guest()
		return
	if _travel_boat.is_hit(_cam, screen_pos):
		_board_travel_boat()
		return
	var hit: Vector3 = _raycast_terrain(screen_pos)
	if _hunt.is_hit(_cam, screen_pos, hit):
		_tap_beast()
		return
	if _hunt.friend.is_hit(_cam, screen_pos, hit):
		_set_status(_hunt.friend.tap())
		return
	if not hit.is_finite():
		return

	# 1. Check active raiders (intercept)
	for rdi: int in range(_raiders.size()):
		var rn: Node3D = _raiders[rdi]["node"] as Node3D
		if not is_instance_valid(rn):
			continue
		if rn.position.distance_to(hit) < 3.2:
			_send_selected("defend", rn.position, rdi)
			_set_status("Stamm fängt Plünderer ab!")
			return

	# 2. Check wild untamed animals (tame)
	for wi: int in range(_wild_animals.size()):
		if not bool(_wild_animals[wi]["tamed"]):
			var wn: Node3D = _wild_animals[wi]["node"] as Node3D
			if not is_instance_valid(wn):
				continue
			if wn.position.distance_to(hit) < 3.0:
				_send_selected("tame", wn.position, wi)
				_set_status("Stamm zähmt ein Wildtier...")
				return

	# 3. Check rival villages
	for ri: int in range(_rivals.size()):
		var rpos: Vector3 = _rivals[ri]["pos"] as Vector3
		if rpos.distance_to(hit) < 5.0:
			_tap_village(ri)
			return

	# 4. Check food nodes (berry trees & fishing docks)
	var fi: int = _work.hit(_cam, screen_pos, hit)
	if fi >= 0:
		if _is_working_at(fi):
			_work.help(fi)
		else:
			_send_selected("gather", _food_nodes[fi]["pos"] as Vector3, fi)
			_set_status("Der Stamm geht fischen. Tippe weiter ins Wasser und treib ihm die Fische zu!" if str(_food_nodes[fi]["kind"]) == "fish" else "Der Stamm pflückt Früchte. Tippe weiter auf den Baum und rüttle mit!")
		return

	# 5. Otherwise the ride goes on there, or the chosen ones walk
	if _hunt.friend.is_ridden():
		_hunt.friend.ride_to(hit)
		return
	_send_selected("idle", hit, -1)


## Do all who are chosen already fetch food there? Then a tap helps instead of starting over.
func _is_working_at(fi: int) -> bool:
	for idx: int in _selected_indices:
		if idx >= 0 and idx < _members.size() and str(_members[idx]["role"]) != "rest":
			if str(_members[idx]["role"]) != "gather" or int(_members[idx]["gather_node_idx"]) != fi:
				return false
	return not _selected_indices.is_empty()


func _tap_sign(idx: int) -> void:
	if idx < _rivals.size():
		_tap_village(idx)
		return
	if idx == _rivals.size() + 2:
		_tap_beast()
		return
	if idx > _rivals.size():
		if _guest != null and _signs.signs[idx].way != Vector2.ZERO:
			_glide = Vector3(_guest.actor.position.x, 0.72, _guest.actor.position.z)
			_glide_soft = false
		else:
			_greet_guest()
		return
	_glide = Vector3(TravelBoat.BERTH.x, 0.72, TravelBoat.BERTH.z)
	_glide_soft = false
	_board_travel_boat()


## Jump back while it rears up, otherwise ask what to do with it, or fetch what lies there.
func _tap_beast() -> void:
	if _hunt.jump_back():
		return
	var at: Vector3 = _hunt.spot()
	if not at.is_finite() or _hunt.step in [TribeHunt.Step.FALLING, TribeHunt.Step.LISTENING, TribeHunt.Step.DIGGING]:
		return
	if not _hunt.can_be_hunted():
		_send_selected("haul", at, -1)
		return
	_glide = Vector3(at.x, _cam_focus.y, at.z)
	_glide_soft = false
	if not _hunt.hunters().is_empty():
		_hunt_beast()
	else:
		AudioSynth.play_click()
		_hunt.song.ask()
		_set_status("Das %s lässt euch heran. Jagen oder mit ihm singen?" % TribeHunt.TITLE)


func _sing_to_beast() -> void:
	if not _hunt.can_be_hunted():
		return
	_send_selected("serenade", _hunt.spot(), -1)
	_set_status("Der Stamm geht hin, um mit dem %s zu singen." % TribeHunt.TITLE)


func _hunt_beast() -> void:
	if not _hunt.can_be_hunted() or _selected_indices.all(func(i: int) -> bool: return i < 0 or i >= _members.size() or str(_members[i]["role"]) in ["hunt", "rest"]):
		return
	_send_selected("hunt", _hunt.spot(), -1)
	_set_status("Auf zur Jagd! Tippt, sobald sich das %s aufbäumt, dann springen alle zurück." % TribeHunt.TITLE)


## The first tap looks at a village, a second one shortly after sends the tribe there.
func _tap_village(ri: int) -> void:
	var r: Dictionary = _rivals[ri]
	var rpos: Vector3 = r["pos"] as Vector3
	var with_music: bool = _music_bonus >= _weapon_bonus
	if _asked_village == ri and _asked_time > 0.0 and str(r["status"]) == "neutral":
		_asked_time = 0.0
		if _feast_due():
			_show_feast_gate_status()
			return
		var inward: Vector3 = _safe_norm(Vector3(-rpos.x, 0.0, -rpos.z), Vector3.FORWARD)
		_send_selected("music" if with_music else "raid", rpos + inward * 3.8, ri)
		_set_status("Der Stamm zieht %s %s." % ["zum Konzert zu" if with_music else "in den Kampf gegen", r["name"]])
		return
	AudioSynth.play_click()
	_selected_rival_idx = ri
	_asked_village = ri
	_asked_time = 7.0
	if _signs.signs[ri].way != Vector2.ZERO:
		# Stop a little before the village, so that hut and sign stay below the upper edge.
		_glide = rpos + Vector3(sin(_cam_yaw), 0.0, cos(_cam_yaw)) * (3.5 if LayoutManager.is_portrait else 1.0)
		_glide_soft = false
	if str(r["status"]) == "neutral":
		_set_status("%s: %s. Tipp noch einmal, um %s." % [r["name"], _mood_text(r), "dort zu musizieren" if with_music else "anzugreifen"])
	else:
		_set_status("%s: %s." % [r["name"], _mood_text(r)])


func _update_signs(delta: float) -> void:
	_asked_time = maxf(0.0, _asked_time - delta)
	for ri: int in range(_rivals.size()):
		var r: Dictionary = _rivals[ri]
		var one: VillageSigns.Sign = _signs.signs[ri]
		var neutral: bool = str(r["status"]) == "neutral"
		one.chosen = ri == _selected_rival_idx
		one.mood = _mood_color_from_relation(float(r["relation"]), str(r["status"]))
		one.icon = AssetLib.icon(_rival_mood_icon_name(r), 24)
		one.word = _mood_text(r)
		one.bars = []
		if neutral and float(r["cheer"]) > 0.5:
			one.bars.append([float(r["cheer"]) / 100.0, UITheme.ACCENT_GREEN])
		if neutral and float(r["hp"]) < float(r["max_hp"]) - 0.5:
			one.bars.append([float(r["hp"]) / maxf(1.0, float(r["max_hp"])), UITheme.ACCENT_RED])
	var beast: VillageSigns.Sign = _signs.signs[_rivals.size() + 2]
	beast.hidden = not _hunt.is_here() or _hunt.step in [TribeHunt.Step.FALLING, TribeHunt.Step.DIGGING]
	if not beast.hidden:
		var rears: bool = _hunt.step == TribeHunt.Step.REARING and not _hunt.hunters().is_empty()
		beast.spot = _hunt.spot()
		beast.chosen = _hunt.can_be_hunted() and not _hunt.hunters().is_empty()
		beast.bars = [[_hunt.life / _hunt.full_life, UITheme.ACCENT_RED]]
		beast.mood = UITheme.ACCENT_RED if rears else UITheme.ACCENT_AMBER
		beast.word = "Tippen: Zurück!" if rears else ("Benommen! Drauf!" if _hunt.step == TribeHunt.Step.DAZED else "Gleich bäumt es sich auf")
		beast.above = BEAST_LOW if _hunt.step == TribeHunt.Step.SPOILS else BEAST_HIGH
		if _hunt.step == TribeHunt.Step.LISTENING:
			beast.chosen = true
			beast.bars = [[_hunt.song.trust(), UITheme.ACCENT_GREEN]]
			beast.mood = UITheme.ACCENT_GREEN
			beast.word = _hunt.song.words()
	if _hunt.beast != null:
		_hunt.song.follow(_cam.unproject_position(_hunt.beast.position + Vector3.UP * 1.4), delta)
	else:
		_hunt.song.close()
		_hunt.song.visible = false
	_signs.visible = _travel_boat.sailing < 0.0
	_signs.arrange(_cam, _cam_focus, _cam_yaw, delta)


## Was the village raided while the player was away? Then somebody waits at the boat.
func _look_after_village() -> void:
	await get_tree().create_timer(NEWS_WAIT).timeout
	if not is_inside_tree():
		return
	var book: Dictionary = RaidVillages.open_book()
	if bool(book["shared"]) and SharedWorldManager.online_enabled:
		var answer: Dictionary = await SharedWorldManager.ask_server("/v1/raid/sync", {"village": RaidHome.plan(RaidHome.village(book))})
		if not is_inside_tree():
			return
		if answer.get("ok") == true:
			VillageWatch.take(book, RaidHome.defences(answer.get("raids")))
			VillageGuests.take(book, answer.get("guests"))
			RaidVillages.save_book(book)
	else:
		var raid: Dictionary = VillageWatch.bot_strikes(book, int(Time.get_unix_time_from_system()))
		if not raid.is_empty():
			await VillageWatch.settle(book, raid, get_tree())
			if not is_inside_tree() or _travel_boat.sailing >= 0.0:
				return
			RaidVillages.save_book(book)
	if VillageGuests.bot_comes(book, int(Time.get_unix_time_from_system())):
		RaidVillages.save_book(book)
	_show_village_news(VillageWatch.news(book))
	if not VillageGuests.waiting(book).is_empty():
		_guest_wait = 1.5
	if book.get("invite") is Dictionary:
		_travel_boat.invite(str((book["invite"] as Dictionary).get("handle", "")))


func _show_village_news(news: Array) -> void:
	if news.is_empty() or _travel_boat.sailing >= 0.0 or not _travel_boat.news_by.is_empty():
		return
	var raid: Dictionary = news[0]
	var look: Dictionary = raid["look"] if raid.get("look") is Dictionary else CreatureDNA.generate_random_species(int(raid.get("at", 1)), "creature", "random")
	_travel_boat.bring_news(str(raid["by"]), look, TribalTerrain.get_surface_height(TravelBoat.POST.x, TravelBoat.POST.z))
	var boat: VillageSigns.Sign = _signs.signs[_rivals.size()]
	boat.title = "Überfall!"
	boat.icon = AssetLib.icon("combat", 32)
	boat.mood = UITheme.ACCENT_RED
	_set_status("%s hat dein Dorf überfallen! Am Boot wartet ein Bote." % raid["by"])
	AudioSynth.play_vocal("angry")


## One guest after the other lands, comes to the fire and stays until somebody says hello.
func _update_guest(delta: float) -> void:
	var mark: VillageSigns.Sign = _signs.signs[_rivals.size() + 1]
	if _guest == null:
		mark.hidden = true
		if _guest_wait < 0.0 or _travel_boat.sailing >= 0.0:
			return
		_guest_wait -= delta
		# Nobody comes to a party while the village is being plundered.
		if _guest_wait < 0.0 and not _raiders.is_empty():
			_guest_wait = 4.0
		if _guest_wait < 0.0:
			_land_guest()
		return
	var shown: String = _guest.advance(delta)
	if _guest.step == VillageGuest.Step.GONE:
		_guest.queue_free()
		_guest = null
		TribeLife.kept_free = Vector3.INF
		_guest_wait = 3.0 if not VillageGuests.waiting(RaidVillages.open_book()).is_empty() else -1.0
		return
	if shown == "sing" and _guest.actor.position.distance_to(_cam_focus) < 16.0:
		AudioSynth.play_sing(1.15)
	if not shown.is_empty():
		_spawn_concert_wave(_guest.actor.position + Vector3.UP * 0.1)
	mark.spot = _guest.actor.global_position
	mark.hidden = _guest.step > VillageGuest.Step.STAYING or (_guest.step == VillageGuest.Step.STAYING and not _guest.is_here())
	mark.chosen = _guest.step == VillageGuest.Step.STAYING
	mark.word = "Tippen: Begrüßen"


func _land_guest() -> void:
	var waiting: Array = VillageGuests.waiting(RaidVillages.open_book())
	if waiting.is_empty():
		return
	var who: Dictionary = waiting[0]
	_guest = VillageGuest.new()
	_guest.setup(who, _nav, CAMPFIRE_POS)
	TribeLife.kept_free = CAMPFIRE_POS + VillageGuest.PLACE
	# Whoever sits there already moves over.
	for m: Dictionary in _members:
		if str(m["role"]) == "idle" and (m["target"] as Vector3).distance_to(TribeLife.kept_free) < 2.4:
			var free: Vector3 = TribeLife._free_place(_members, CAMPFIRE_POS)
			if free.is_finite():
				m["stroll_time"] = 5.0
				_stroll(m, free)
	add_child(_guest)
	if (
		LayoutManager.is_portrait
		and not _glide.is_finite()
		and not _transitioning
		and not _concert_active
		and (_hunt == null or not _hunt.friend.is_ridden())
		and not (TouchInput.move_vector.is_finite() and TouchInput.move_vector.length() > 0.05)
	):
		_glide = VillageGuest.landing_focus()
		_glide_soft = true
	var mark: VillageSigns.Sign = _signs.signs[_rivals.size() + 1]
	mark.title = str(who["by"])
	mark.at = Vector2.INF
	_set_status(VillageGuests.words(who))
	AudioSynth.play_vocal("happy")


func _greet_guest() -> void:
	if _guest == null or not _guest.is_here():
		return
	var who: Dictionary = _guest.guest
	var book: Dictionary = RaidVillages.open_book()
	var first: bool = VillageGuests.welcome(book, who)
	RaidVillages.save_book(book)
	var head: Vector3 = _guest.actor.position + Vector3.UP * 2.2
	_guest.say_hello(self)
	for m: Dictionary in _members:
		var node: Node3D = m["node"] as Node3D
		if is_instance_valid(node) and str(m["role"]) == "idle" and node.has_node("ProceduralAnimator"):
			(node.get_node("ProceduralAnimator") as ProceduralAnimator).trigger_emote("dance", 3.0)
	AudioSynth.play_milestone()
	TouchInput.vibrate(18)
	var after: String = ""
	if first and who.get("gift") == true:
		GameState.add_food(VillageGuests.BASKET_FOOD)
		_spawn_world_text(head, "+%d Nahrung" % VillageGuests.BASKET_FOOD, UITheme.ACCENT_AMBER, 18)
	else:
		_spawn_world_text(head, "Willkommen!", UITheme.ACCENT_GREEN, 18)
	if who.get("back") is Dictionary:
		var home: String = str((who["back"] as Dictionary)["handle"])
		_travel_boat.invite(home)
		after = " Das Boot bringt dich zum Gegenbesuch."
	_set_status("%s freut sich über den Empfang.%s" % [who["by"], after])


func _board_travel_boat() -> void:
	if not _raiders.is_empty():
		_set_status("Erst die Plünderer vertreiben, dann legt das Boot ab.")
		return
	AudioSynth.play_click()
	if _travel_boat.tap():
		_set_status("Leinen los!")
	else:
		if _travel_boat.news_by.is_empty() and not _travel_boat.invited_by.is_empty():
			_set_status("Gegenbesuch bei %s? Tipp das Boot noch einmal an." % _travel_boat.invited_by)
			return
		_set_status("Zu fremden Dörfern fahren? Tipp das Boot noch einmal an." if _travel_boat.news_by.is_empty() else "Sehen, wie %s dein Dorf überfallen hat? Tipp noch einmal." % _travel_boat.news_by)


func _update_travel_boat(delta: float) -> void:
	var gone: bool = _travel_boat.advance(delta)
	if _travel_boat.sailing < 0.0:
		return
	_cam_focus = _cam_focus.lerp(Vector3(_travel_boat.position.x, 0.72, _travel_boat.position.z), 1.0 - exp(-3.0 * delta))
	if not _members.is_empty() and is_instance_valid(_members[0]["node"]):
		var chief: Node3D = _members[0]["node"] as Node3D
		chief.global_position = _travel_boat.seat()
		chief.rotation.y = _travel_boat.rotation.y
	if gone and not _travel_boat.is_queued_for_deletion():
		set_process(false)
		GameState.go_to_stage(GameState.Stage.RAID)


func _raycast_terrain(screen_pos: Vector2) -> Vector3:
	if not is_instance_valid(_cam) or not screen_pos.is_finite():
		return Vector3.INF
	var origin: Vector3 = _cam.project_ray_origin(screen_pos)
	var dir: Vector3 = _cam.project_ray_normal(screen_pos)
	if not origin.is_finite() or not dir.is_finite() or absf(dir.y) < 0.001:
		return Vector3.INF
	var t: float = (0.72 - origin.y) / dir.y
	if not is_finite(t) or t <= 0.0:
		return Vector3.INF
	# Refine against sculpted terrain height
	var pt: Vector3 = origin + dir * t
	for _iter: int in range(3):
		var h: float = TribalTerrain.get_surface_height(pt.x, pt.z)
		if not is_finite(h):
			return Vector3.INF
		t = (h - origin.y) / dir.y
		if not is_finite(t) or t <= 0.0:
			return Vector3.INF
		pt = origin + dir * t
	pt.y = TribalTerrain.get_surface_height(pt.x, pt.z)
	if not pt.is_finite():
		return Vector3.INF
	return pt


func _send_selected(role: String, target: Vector3, target_idx: int) -> void:
	if not target.is_finite():
		return
	var gather_kind: String = "berry"
	var gather_idx: int = -1
	if role == "gather":
		gather_idx = target_idx if (target_idx >= 0 and target_idx < _food_nodes.size()) else _find_nearest_food_idx(target, false)
		gather_kind = str(_food_nodes[gather_idx].get("kind", "berry")) if gather_idx >= 0 else _find_nearest_food_kind(target)
	for idx: int in _selected_indices:
		if idx >= 0 and idx < _members.size():
			var m: Dictionary = _members[idx]
			var node: Node3D = m["node"] as Node3D
			if not is_instance_valid(node):
				continue
			# Wounded members keep resting instead of walking into the next blow.
			if str(m["role"]) == "rest" and role in ["raid", "defend", "hunt"]:
				continue
			var off: Vector3 = Vector3(cos(float(idx) * 1.45) * 1.5, 0.0, sin(float(idx) * 1.45) * 1.5)
			var dest: Vector3 = target + off
			dest.y = TribalTerrain.get_surface_height(dest.x, dest.z)
			if role == "gather" and gather_idx >= 0:
				dest = _work.spot(gather_idx, idx)
			_work.rest(m)
			m["target"] = dest
			m["path"] = _work.route(_nav, node.position, dest)
			m["path_idx"] = 0
			m["role"] = role
			m["stroll_time"] = 0.0
			m["target_idx"] = target_idx
			m["timer"] = 0.0
			m["carrying"] = false
			m["gather_trip_timer"] = 0.0
			if role == "gather":
				m["gather_source"] = dest
				m["gather_node_idx"] = gather_idx
				m["gather_kind"] = gather_kind
			_set_carry_bundle(m, "")
			_refresh_member_tool(m)
	AudioSynth.play_click()


func _get_active_rival_idx() -> int:
	if _selected_rival_idx >= 0 and _selected_rival_idx < _rivals.size():
		if str(_rivals[_selected_rival_idx]["status"]) == "neutral":
			return _selected_rival_idx
	for i: int in range(_rivals.size()):
		if str(_rivals[i]["status"]) == "neutral":
			_selected_rival_idx = i
			return i
	return -1


func _buy_hut(hut_info: Dictionary) -> void:
	var hut_id: String = str(hut_info.get("id", ""))
	var label: String = str(hut_info.get("label", hut_id))
	var cost: int = maxi(0, int(hut_info.get("cost", 0)))

	if hut_id.is_empty() or _built_huts.has(hut_id):
		return
	if GameState.food_points < cost:
		_set_status("Nicht genug Nahrung für %s-Hütte (%d benötigt)" % [label, cost])
		return
	GameState.add_food(-cost)
	_raise_hut(hut_info)
	_set_build_drawer_open(false)
	AudioSynth.play_build()
	_set_status("Gebaut: %s-Hütte! Alle Stammesmitglieder ausgerüstet." % label)


## Places a hut and equips the tribe; paying for it is up to the caller.
func _raise_hut(hut_info: Dictionary) -> void:
	var hut_id: String = str(hut_info.get("id", ""))
	var label: String = str(hut_info.get("label", hut_id))
	var is_weapon: bool = bool(hut_info.get("is_weapon", false))
	var bonus: int = maxi(0, int(hut_info.get("bonus", 0)))
	_built_huts.append(hut_id)
	var idx: int = _built_huts.size()
	var angle: float = -0.3 + float(idx) * 0.88
	var hpos: Vector3 = Vector3(cos(angle) * 7.2, 0.0, sin(angle) * 7.2)
	hpos.y = TribalTerrain.get_surface_height(hpos.x, hpos.z)
	var roof_col: Color = Color(0.95, 0.35, 0.32) if is_weapon else Color(0.28, 0.86, 0.56)
	var hut: Node3D = TribalProps.build_hut(roof_col, 1.25, hut_id)
	hut.position = hpos
	hut.rotation.y = atan2(-hpos.x, -hpos.z)
	add_child(hut)
	_nav.add_obstacle(hpos, 1.35)
	TribalTerrain.build_dirt_path(self, CAMPFIRE_POS, hpos, 1.05, 1.2)
	var b_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	b_rng.seed = 6100 + idx * 17
	TribalTerrain.scatter_flora_border(self, hpos, 1.6, 2.5, 3, b_rng)

	if is_weapon:
		_weapon_bonus += bonus
		_owned_weapons.append(hut_id)
	else:
		_music_bonus += bonus
		_owned_instruments.append(hut_id)

	if _hut_btns.has(hut_id):
		var btn: Button = _hut_btns[hut_id] as Button
		_mark_hut_btn_built(btn, label)
	_refresh_all_member_tools()


func _send_diplomatic_gift() -> void:
	if _feast_due():
		_show_feast_gate_status()
		return
	var ri: int = _get_active_rival_idx()
	if ri < 0:
		_set_status("Alle Stämme sind bereits vereint!")
		return
	var given: int = maxi(0, int(_rivals[ri].get("gifts", 0)))
	var cost: int = TribalRules.gift_cost(given)
	if GameState.food_points < cost:
		_set_status("Nicht genug Nahrung für Geschenk (%d benötigt)" % cost)
		return
	GameState.add_food(-cost)
	var rpos: Vector3 = _rivals[ri]["pos"] as Vector3
	var inward: Vector3 = _safe_norm(Vector3(-rpos.x, 0.0, -rpos.z), Vector3.FORWARD)
	# Send first member as diplomatic envoy carrying visible gift basket
	if not _members.is_empty():
		var m: Dictionary = _members[0]
		var node: Node3D = m["node"] as Node3D
		if is_instance_valid(node):
			var dest: Vector3 = rpos + inward * 3.6
			dest.y = TribalTerrain.get_surface_height(dest.x, dest.z)
			m["target"] = dest
			m["path"] = _nav.find_path(node.position, dest)
			m["path_idx"] = 0
			m["role"] = "gift"
			m["target_idx"] = ri
			m["timer"] = 0.0
			_refresh_member_tool(m)
	_set_status("Geschenk-Bote unterwegs zu %s (-%d Nahrung)..." % [str(_rivals[ri]["name"]), cost])
	AudioSynth.play_click()


func _united_count() -> int:
	return _allied_count + _conquered_count


func _rescale_neutral_villages() -> void:
	var target_max: float = TribalRules.village_hp(_united_count()) * GameState.get_difficulty_health_mult()
	for r: Dictionary in _rivals:
		if str(r.get("status", "neutral")) != "neutral":
			continue
		var old_max: float = maxf(1.0, float(r.get("max_hp", target_max)))
		var ratio: float = clampf(float(r.get("hp", old_max)) / old_max, 0.0, 1.0)
		r["max_hp"] = target_max
		r["hp"] = ratio * target_max


func _member_max_hp() -> float:
	return 100.0 + _ur_hp_bonus + (30.0 if _has_talent("hide") else 0.0)


## Syncs stateful talent bonuses to the current tribe without stacking on repeated calls.
func _apply_talents() -> void:
	var target_max: float = _member_max_hp()
	for m: Dictionary in _members:
		var old_max: float = float(m.get("max_hp", target_max))
		if not is_equal_approx(old_max, target_max):
			var delta_hp: float = target_max - old_max
			m["max_hp"] = target_max
			m["hp"] = clampf(float(m.get("hp", target_max)) + maxf(0.0, delta_hp), 0.0, target_max)


func _has_talent(id: String) -> bool:
	return _feast_talents.has(id)


func _feast_due() -> bool:
	return TribalRules.feast_due(_united_count(), _feast_talents.size())


func _feast_options() -> Array[String]:
	var out: Array[String] = []
	if not _feast_due():
		return out
	var idx: int = _feast_talents.size()
	if idx < 0 or idx >= TribalRules.FEAST_PAIRS.size():
		return out
	for id_v: Variant in TribalRules.FEAST_PAIRS[idx]:
		out.append(str(id_v))
	return out


func _show_feast_gate_status() -> void:
	var held: int = _feast_talents.size()
	_set_status("Erst das Feuerfest: %d Nahrung und %d Stammesmitglieder." % [
		TribalRules.feast_cost(held),
		TribalRules.feast_members(held),
	])


func _hold_feast(talent_id: String) -> bool:
	if _transitioning or not _feast_due():
		return false
	var options: Array[String] = _feast_options()
	if not options.has(talent_id):
		return false
	var held: int = _feast_talents.size()
	var cost: int = TribalRules.feast_cost(held)
	var need_members: int = TribalRules.feast_members(held)
	if _members.size() < need_members:
		_set_status("Erst das Feuerfest: %d Nahrung und %d Stammesmitglieder." % [cost, need_members])
		return false
	if GameState.food_points < cost:
		_set_status("Erst das Feuerfest: %d Nahrung und %d Stammesmitglieder." % [cost, need_members])
		return false
	GameState.add_food(-cost)
	_feast_talents.append(talent_id)
	_apply_talents()
	_set_feast_panel_open(false)
	_trigger_tribe_emote("dance")
	var t_info: Dictionary = TribalRules.TALENTS.get(talent_id, {}) as Dictionary
	var t_name: String = str(t_info.get("name", talent_id))
	var t_text: String = str(t_info.get("text", ""))
	_set_status("Feuerfest gefeiert! %s (%s)" % [t_name, t_text])
	AudioSynth.play_evolve()
	return true


func _add_child_member() -> bool:
	if _transitioning:
		return false
	if _members.size() >= MAX_MEMBERS:
		_set_status("Dein Stamm ist bereits voll (%d/%d)." % [_members.size(), MAX_MEMBERS])
		return false
	var cost: int = TribalRules.member_cost(_members.size())
	if GameState.food_points < cost:
		_set_status("Nicht genug Nahrung für ein neues Mitglied (%d benötigt)." % cost)
		return false
	var prev_count: int = _members.size()
	_spawn_member(Vector3(randf_range(-3.0, 3.0), 0.0, 6.2))
	if _members.size() <= prev_count:
		return false
	GameState.add_food(-cost)
	_selected_indices.append(_members.size() - 1)
	AudioSynth.play_build()
	_set_status("Neues Stammesmitglied! (%d/%d)" % [_members.size(), MAX_MEMBERS])
	return true


func _update_food_nodes(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	for f: Dictionary in _food_nodes:
		var loads: int = int(f.get("loads", TribalRules.GROVE_LOADS))
		if loads >= TribalRules.GROVE_LOADS:
			f["regrow"] = 0.0
			continue
		var regrow: float = float(f.get("regrow", 0.0)) + delta
		if regrow >= TribalRules.GROVE_REGROW:
			var added: int = floori(regrow / TribalRules.GROVE_REGROW)
			var next_loads: int = mini(TribalRules.GROVE_LOADS, loads + added)
			f["loads"] = next_loads
			f["regrow"] = 0.0 if next_loads >= TribalRules.GROVE_LOADS else fmod(regrow, TribalRules.GROVE_REGROW)
		else:
			f["regrow"] = regrow


func _find_nearest_food_idx(pos: Vector3, require_loads: bool = false) -> int:
	if _food_nodes.is_empty() or not pos.is_finite():
		return -1
	var best_idx: int = -1
	var best_d: float = 1e9
	for fi: int in range(_food_nodes.size()):
		var f: Dictionary = _food_nodes[fi]
		if require_loads and int(f.get("loads", 0)) <= 0:
			continue
		var fp: Vector3 = f["pos"] as Vector3
		var d: float = pos.distance_to(fp)
		if d < best_d:
			best_d = d
			best_idx = fi
	return best_idx


func _assign_gatherer_to_food(m: Dictionary, fi: int) -> void:
	if fi < 0 or fi >= _food_nodes.size():
		return
	var node: Node3D = m["node"] as Node3D
	if not is_instance_valid(node):
		return
	var dest: Vector3 = _work.spot(fi, maxi(0, _members.find(m)))
	m["gather_node_idx"] = fi
	m["gather_kind"] = str(_food_nodes[fi].get("kind", "berry"))
	_refresh_member_tool(m)
	m["gather_source"] = dest
	m["target"] = dest
	m["path"] = _work.route(_nav, node.position, dest)
	m["path_idx"] = 0
	m["timer"] = 0.0


func _command_tame_nearest() -> void:
	var best_i: int = -1
	var best_d: float = 1e9
	for i: int in range(_wild_animals.size()):
		if not bool(_wild_animals[i]["tamed"]):
			var wn: Node3D = _wild_animals[i]["node"] as Node3D
			if not is_instance_valid(wn):
				continue
			var d: float = wn.position.length()
			if d < best_d:
				best_d = d
				best_i = i
	if best_i < 0:
		_set_status("Alle Wildtiere im Tal sind bereits gezähmt!")
		return
	var best_wn: Node3D = _wild_animals[best_i]["node"] as Node3D
	if not is_instance_valid(best_wn):
		return
	_send_selected("tame", best_wn.position, best_i)
	_set_status("Stamm zieht los, um ein Wildtier zu zähmen!")


func _update_camera() -> void:
	if not is_instance_valid(_cam):
		return
	# Close up the view gets flatter, so faces show; far out it looks down on the valley.
	var rise: float = lerpf(0.52, 0.80, clampf((_cam_dist - 10.0) / 30.0, 0.0, 1.0))
	var back: float = sqrt(1.0 - rise * rise)
	var offset: Vector3 = Vector3(sin(_cam_yaw) * back, rise, cos(_cam_yaw) * back) * _cam_dist
	_cam.look_at_from_position(_cam_focus + offset, _cam_focus)
	# Crowns right in front of the camera turn into a veil.
	GameFeel.set_view_line(_cam_focus + offset, _cam_focus, VEIL_FROM_ABOVE)


func _on_pinch(d: float) -> void:
	if not is_finite(d):
		return
	_cam_dist = clampf(_cam_dist - d * 3.5, 10.0, 44.0)


func _is_on_wood(pos: Vector3) -> bool:
	if _work != null and _work.on_planks(pos):
		return true
	if _guest != null and is_instance_valid(_guest) and _guest.on_wood(pos):
		return true
	if _travel_boat != null and is_instance_valid(_travel_boat) and _travel_boat.on_wood(pos):
		return true
	return false


func _step_listener() -> Vector3:
	var cam_y: float = _cam_focus.y + 8.0
	if is_instance_valid(_cam):
		cam_y = _cam.global_position.y if _cam.is_inside_tree() else _cam.position.y
	return Vector3(_cam_focus.x, cam_y, _cam_focus.z)


func _sync_step_ear(delta: float) -> void:
	if _step_ear == null or not is_instance_valid(_step_ear):
		return
	var actors: Array[Node3D] = []
	for m: Dictionary in _members:
		var m_var: Variant = m.get("node", null)
		if is_instance_valid(m_var) and not (_hunt != null and _hunt.friend.is_ridden() and is_same(m, _hunt.friend.rider)):
			actors.append(m_var as Node3D)
	if _guest != null and is_instance_valid(_guest) and is_instance_valid(_guest.actor) and _guest.step in [VillageGuest.Step.COMING, VillageGuest.Step.GOING]:
		actors.append(_guest.actor)
	for rv: Dictionary in _rivals:
		var chief_var: Variant = rv.get("chief", null)
		if is_instance_valid(chief_var):
			actors.append(chief_var as Node3D)
		for w: Dictionary in rv.get("workers", []):
			var w_var: Variant = w.get("node", null)
			if is_instance_valid(w_var):
				actors.append(w_var as Node3D)
	for rd: Dictionary in _raiders:
		var r_var: Variant = rd.get("node", null)
		if is_instance_valid(r_var):
			actors.append(r_var as Node3D)
	if _ride_visit != null and is_instance_valid(_ride_visit) and is_instance_valid(_ride_visit.child) and _ride_visit.step in [RideVisit.Step.MARVEL, RideVisit.Step.THANKS]:
		actors.append(_ride_visit.child)
	_step_ear.sync(_step_listener(), actors)
	_step_ear.flush(delta)


func _on_orbit(dv: Vector2) -> void:
	if not dv.is_finite():
		return
	_cam_yaw -= dv.x * 0.006
	if _glide_soft and dv.length_squared() > 0.01:
		_glide = Vector3.INF
		_glide_soft = false


func _begin_city_hall_transition() -> void:
	if _transitioning:
		return
	var united: int = _allied_count + _conquered_count
	if united < _rivals.size():
		_set_status("Vereine erst alle Nachbarstämme: %d von %d." % [united, _rivals.size()])
		return
	if GameState.food_points < TribalRules.HALL_COST:
		_set_status("Das Rathaus kostet %d Nahrung. Dir fehlen noch %d." % [TribalRules.HALL_COST, TribalRules.HALL_COST - GameState.food_points])
		return
	GameState.add_food(-TribalRules.HALL_COST)
	_transitioning = true
	_signs.visible = false
	_transition_timer = 0.0
	if is_instance_valid(_concert_panel):
		_concert_panel.visible = false
	_set_build_drawer_open(false)
	_set_feast_panel_open(false)
	if is_instance_valid(_dock_wrap):
		_dock_wrap.visible = false
	if is_instance_valid(_evolve_wrap):
		_evolve_wrap.visible = false
	if is_instance_valid(_transition_banner):
		_transition_banner.visible = true

	# Transform Main Hut into grand City Hall
	if is_instance_valid(_main_hut):
		_main_hut.visible = false
	_city_hall_node = TribalProps.build_city_hall()
	var hy: float = TribalTerrain.get_surface_height(0.0, 0.0)
	_city_hall_node.position = Vector3(0.0, hy, 0.0)
	_city_hall_node.scale = Vector3.ONE * 0.08
	add_child(_city_hall_node)

	_trigger_tribe_emote("dance")
	AudioSynth.play_evolve()


func _update_transition(delta: float) -> void:
	_transition_timer += delta
	var t: float = clampf(_transition_timer / 1.8, 0.0, 1.0)
	var ease_t: float = 1.0 - pow(1.0 - t, 3.0)
	if is_instance_valid(_city_hall_node):
		_city_hall_node.scale = Vector3.ONE * lerpf(0.08, 1.0, ease_t)
		_city_hall_node.rotation.y = (1.0 - ease_t) * 1.2
	_cam_focus = _cam_focus.lerp(Vector3(0.0, 1.8, 0.0), delta * 3.5)
	_cam_dist = lerpf(_cam_dist, 16.0, delta * 2.4)
	_cam_yaw += delta * 0.55
	_update_camera()
	if _transition_timer >= 1.85:
		_finish_tribal_stage()


func _finish_tribal_stage() -> void:
	if _stage_finished:
		return
	_stage_finished = true
	GameState.unlock_milestone("tribal_complete")
	GameState.unlock_ur_mutation("ur_tribal_totem")
	var tc: int = compute_tribal_trait(_allied_count, _conquered_count, _built_huts.size())
	GameState.record_trait("tribal", tc)
	GameState.add_sporebucks(2500)
	GameState.add_timeline_event("Stamm vereint alle 5 Nachbarn! Konsequenz: %s" % GameState.get_trait_label(int(GameState.consequence_history.get("tribal", GameState.TraitColor.BLUE))))
	AudioSynth.play_evolve()
	SaveManager.save_game(0)
	GameState.clear_stage_run(GameState.Stage.TRIBAL)
	GameState.play_story_cutscene("first_city", GameState.Stage.CIV)


func _style_outlined_label(lbl: Label, col: Color = UITheme.TEXT_PRIMARY, font_sz: int = 15) -> void:
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.024, 0.066, 0.079, 0.96))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.add_theme_font_size_override("font_size", font_sz)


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
	_canvas = CanvasLayer.new()
	_canvas.layer = 12
	add_child(_canvas)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_root_margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	_root_margin.add_child(vbox)

	# 1. Top Status Bar (with explicit right clearance for main.gd's top-right Gear orb)
	_top_bar_margin = MarginContainer.new()
	_top_bar_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	vbox.add_child(_top_bar_margin)

	var top_vbox: VBoxContainer = VBoxContainer.new()
	top_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_vbox.add_theme_constant_override("separation", 5)
	_top_bar_margin.add_child(top_vbox)

	_top_bar = HFlowContainer.new()
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_theme_constant_override("h_separation", 6)
	_top_bar.add_theme_constant_override("v_separation", 5)
	top_vbox.add_child(_top_bar)

	_food_chip = GloopHUD.make_compact_stat_chip("meat", "%d" % GameState.food_points, UITheme.ACCENT_AMBER)
	(_food_chip["panel"] as Control).tooltip_text = "Nahrung"
	_top_bar.add_child(_food_chip["panel"] as Control)

	_tribe_chip = GloopHUD.make_compact_stat_chip("tribe", "%d/%d" % [_members.size(), MAX_MEMBERS], UITheme.ACCENT_CYAN)
	(_tribe_chip["panel"] as Control).tooltip_text = "Stammesmitglieder"
	_top_bar.add_child(_tribe_chip["panel"] as Control)

	_totem_chip = GloopHUD.make_compact_stat_chip("star", "0/5", UITheme.ACCENT_GREEN)
	(_totem_chip["panel"] as Control).tooltip_text = "Totem-Fortschritt (Stämme)"
	_top_bar.add_child(_totem_chip["panel"] as Control)

	_pen_chip = GloopHUD.make_compact_stat_chip("egg", "0 · 0", UITheme.ACCENT_BLUE)
	(_pen_chip["panel"] as Control).tooltip_text = "Gehege (Tiere · Eier)"
	_top_bar.add_child(_pen_chip["panel"] as Control)

	# 2. Signs of the villages, below everything else of the HUD
	_signs = VillageSigns.new()
	_canvas.add_child(_signs)
	_canvas.move_child(_signs, 0)
	_canvas.add_child(_hunt.song)
	_canvas.move_child(_hunt.song, 1)
	var faces: Array[Dictionary] = []
	for r: Dictionary in _rivals:
		var owner_handle: String = str(r["owner_handle"])
		var with_owner: bool = not owner_handle.is_empty() and owner_handle != str(r["name"])
		_signs.add_sign(r["pos"], r["color"], "%s · %s" % [r["name"], owner_handle] if with_owner else str(r["name"]))
		faces.append(r["dna"])
	faces.append(TribeHunt.look())
	# The boat has its own bubble; the sign only shows the way when it is out of sight.
	var boat: VillageSigns.Sign = _signs.add_sign(TravelBoat.BERTH - Vector3.UP * 2.9, _player_tribe_color, "Fremde Dörfer")
	boat.only_away = true
	boat.icon = AssetLib.icon("tribe", 32)
	boat.mood = UITheme.ACCENT_AMBER
	var friend: VillageSigns.Sign = _signs.add_sign(Vector3.ZERO, Color(0.24, 0.50, 0.40), "")
	friend.above = [3.9, 3.2, 2.5]
	friend.icon = AssetLib.icon("heart", 32)
	friend.mood = UITheme.ACCENT_GREEN
	friend.hidden = true
	friend.plate_up = true
	var beast: VillageSigns.Sign = _signs.add_sign(Vector3.ZERO, Color(0.66, 0.40, 0.22), TribeHunt.TITLE)
	beast.icon = AssetLib.icon("meat", 24)
	beast.hidden = true
	_signs.show_faces(faces, [0, 1, 2, 3, 4, _rivals.size() + 2])

	# 3. Sleek Compact Frosted Status Pill
	_status_pill = PanelContainer.new()
	_status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var pill_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.024, 0.121, 0.145, 0.74), Color(0.36, 0.95, 0.88, 0.34), 12, 1)
	pill_sb.bg_color = Color(0.024, 0.121, 0.145, 0.74)
	pill_sb.border_color = Color(0.36, 0.95, 0.88, 0.34)
	pill_sb.set_border_width_all(1)
	pill_sb.border_blend = true
	UITheme._apply_drop_shape(pill_sb, 12)
	pill_sb.corner_detail = 12
	pill_sb.anti_aliasing = true
	pill_sb.anti_aliasing_size = 1.2
	pill_sb.content_margin_left = 10
	pill_sb.content_margin_right = 10
	pill_sb.content_margin_top = 3
	pill_sb.content_margin_bottom = 3
	_status_pill.add_theme_stylebox_override("panel", pill_sb)
	vbox.add_child(_status_pill)

	var info_row: HBoxContainer = HBoxContainer.new()
	info_row.name = "InfoPillRow"
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_theme_constant_override("separation", 6)
	_status_pill.add_child(info_row)

	var info_ic_tex: Texture2D = AssetLib.icon("campfire", 16)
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
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_status_lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98, 0.92))
	_status_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.06, 0.10, 0.45))
	_status_lbl.add_theme_constant_override("outline_size", 1)
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.text = "Zähme, baue & vereine 5 Stämme!"
	info_row.add_child(_status_lbl)

	# 4. City Hall Transition Banner (hidden until triggered)
	_transition_banner = PanelContainer.new()
	_transition_banner.visible = false
	_transition_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var trans_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.099, 0.119, 0.88), Color(0.66, 0.87, 0.65, 0.56), 18, 2)
	trans_sb.bg_color = Color(0.032, 0.099, 0.119, 0.88)
	trans_sb.border_color = Color(0.66, 0.87, 0.65, 0.56)
	trans_sb.set_border_width_all(2)
	trans_sb.border_blend = true
	UITheme._apply_drop_shape(trans_sb, 18)
	trans_sb.corner_detail = 12
	trans_sb.anti_aliasing = true
	trans_sb.anti_aliasing_size = 1.2
	trans_sb.shadow_color = Color(0.008, 0.066, 0.079, 0.52)
	trans_sb.shadow_size = 16
	trans_sb.shadow_offset = Vector2(0.0, 6.0)
	trans_sb.content_margin_left = 18
	trans_sb.content_margin_right = 18
	trans_sb.content_margin_top = 12
	trans_sb.content_margin_bottom = 12
	_transition_banner.add_theme_stylebox_override("panel", trans_sb)
	_attach_glass_sheen(_transition_banner, 18.0, 0.05, 0.26)
	var tb_row: HBoxContainer = HBoxContainer.new()
	tb_row.name = "TransitionBannerRow"
	tb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tb_row.add_theme_constant_override("separation", 10)
	tb_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_banner.add_child(tb_row)
	var tb_ic_tex: Texture2D = AssetLib.icon("city", 24)
	if tb_ic_tex != null:
		var tb_ic: TextureRect = TextureRect.new()
		tb_ic.name = "TransitionBannerIcon"
		tb_ic.texture = tb_ic_tex
		tb_ic.custom_minimum_size = Vector2(24.0, 24.0)
		tb_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tb_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tb_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tb_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tb_row.add_child(tb_ic)
	var tb_lbl: Label = Label.new()
	tb_lbl.text = "RATHAUS ERRICHTET! Aufbruch in die Zivilisationsphase..."
	tb_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tb_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tb_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_lbl.custom_minimum_size = Vector2(220.0, 0.0)
	_style_outlined_label(tb_lbl, UITheme.ACCENT_AMBER, 19)
	tb_row.add_child(tb_lbl)
	vbox.add_child(_transition_banner)

	# 5. Musical Concert Rhythm Mini-Game Panel (positioned safely in upper-mid so it clears radar & thumb arc)
	var aqua_mint: Color = Color(0.36, 0.95, 0.88, 1.0)
	var warm_amber: Color = Color(0.95, 0.78, 0.42, 1.0)
	_concert_panel = PanelContainer.new()
	_concert_panel.visible = false
	_concert_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var concert_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.099, 0.119, 0.86), Color(0.36, 0.95, 0.88, 0.55), 18, 2)
	concert_sb.bg_color = Color(0.032, 0.099, 0.119, 0.86)
	concert_sb.border_color = Color(0.36, 0.95, 0.88, 0.55)
	concert_sb.set_border_width_all(2) # StyleBoxFlat uses int px; border_blend softens to ~1.5px visual weight
	concert_sb.border_blend = true
	UITheme._apply_drop_shape(concert_sb, 18)
	concert_sb.corner_detail = 12
	concert_sb.anti_aliasing = true
	concert_sb.anti_aliasing_size = 1.2
	concert_sb.shadow_color = Color(0.008, 0.066, 0.079, 0.52)
	concert_sb.shadow_size = 16
	concert_sb.shadow_offset = Vector2(0.0, 6.0)
	concert_sb.content_margin_left = 14
	concert_sb.content_margin_right = 14
	concert_sb.content_margin_top = 12
	concert_sb.content_margin_bottom = 32
	_concert_panel.add_theme_stylebox_override("panel", concert_sb)
	_attach_glass_sheen(_concert_panel, 18.0, 0.055, 0.28)
	vbox.add_child(_concert_panel)

	var cvbox: VBoxContainer = VBoxContainer.new()
	cvbox.add_theme_constant_override("separation", 8)
	_concert_panel.add_child(cvbox)

	var chead: HFlowContainer = HFlowContainer.new()
	chead.alignment = FlowContainer.ALIGNMENT_CENTER
	chead.add_theme_constant_override("h_separation", 10)
	chead.add_theme_constant_override("v_separation", 2)
	cvbox.add_child(chead)

	var c_title_row: HBoxContainer = HBoxContainer.new()
	c_title_row.name = "ConcertTitleRow"
	c_title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	c_title_row.add_theme_constant_override("separation", 6)
	c_title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chead.add_child(c_title_row)

	var c_icon_tex: Texture2D = AssetLib.icon("drum", 20)
	if c_icon_tex != null:
		var c_icon: TextureRect = TextureRect.new()
		c_icon.name = "ConcertHeaderIcon"
		c_icon.texture = c_icon_tex
		c_icon.custom_minimum_size = Vector2(20.0, 20.0)
		c_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		c_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		c_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c_title_row.add_child(c_icon)

	_concert_title_lbl = Label.new()
	_concert_title_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	_concert_title_lbl.add_theme_color_override("font_color", Color(0.84, 0.99, 0.97, 1.0))
	_concert_title_lbl.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.65))
	_concert_title_lbl.add_theme_constant_override("outline_size", 2)
	_concert_title_lbl.add_theme_font_size_override("font_size", 15)
	c_title_row.add_child(_concert_title_lbl)

	_concert_cue_pill = PanelContainer.new()
	_concert_cue_pill.name = "ConcertCuePill"
	_concert_cue_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_concert_cue_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_concert_cue_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_concert_cue_pill_sb = UITheme.make_panel_style(Color(0.064, 0.176, 0.211, 0.88), Color(warm_amber.r, warm_amber.g, warm_amber.b, 0.65), 11, 1)
	_concert_cue_pill_sb.border_blend = true
	_concert_cue_pill_sb.corner_detail = 10
	_concert_cue_pill_sb.anti_aliasing = true
	_concert_cue_pill_sb.content_margin_left = 8
	_concert_cue_pill_sb.content_margin_right = 8
	_concert_cue_pill_sb.content_margin_top = 2
	_concert_cue_pill_sb.content_margin_bottom = 2
	_concert_cue_pill.add_theme_stylebox_override("panel", _concert_cue_pill_sb)
	chead.add_child(_concert_cue_pill)

	var c_cue_row: HBoxContainer = HBoxContainer.new()
	c_cue_row.name = "ConcertCueRow"
	c_cue_row.alignment = BoxContainer.ALIGNMENT_CENTER
	c_cue_row.add_theme_constant_override("separation", 5)
	c_cue_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_concert_cue_pill.add_child(c_cue_row)

	_concert_cue_icon = TextureRect.new()
	_concert_cue_icon.name = "ConcertCueIcon"
	_concert_cue_icon.custom_minimum_size = Vector2(18.0, 18.0)
	_concert_cue_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_concert_cue_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_concert_cue_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_concert_cue_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var init_cc_tex: Texture2D = AssetLib.icon(_inst_icon_name(_requested_inst), 18)
	if init_cc_tex != null:
		_concert_cue_icon.texture = init_cc_tex
		_last_concert_cue_ic = _inst_icon_name(_requested_inst)
	c_cue_row.add_child(_concert_cue_icon)

	_concert_prompt_lbl = Label.new()
	_concert_prompt_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_concert_prompt_lbl.add_theme_color_override("font_color", warm_amber)
	_concert_prompt_lbl.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.60))
	_concert_prompt_lbl.add_theme_constant_override("outline_size", 2)
	_concert_prompt_lbl.add_theme_font_size_override("font_size", 13)
	c_cue_row.add_child(_concert_prompt_lbl)

	var cdiv: ColorRect = ColorRect.new()
	cdiv.custom_minimum_size = Vector2(0.0, 2.0)
	cdiv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cdiv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cdiv.color = Color(0.36, 0.95, 0.88, 0.28)
	cvbox.add_child(cdiv)

	_concert_feedback_lbl = Label.new()
	_concert_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_concert_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_concert_feedback_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_concert_feedback_lbl.add_theme_color_override("font_color", Color(0.76, 0.93, 0.99, 0.95))
	_concert_feedback_lbl.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.55))
	_concert_feedback_lbl.add_theme_constant_override("outline_size", 1)
	_concert_feedback_lbl.add_theme_font_size_override("font_size", 12)
	cvbox.add_child(_concert_feedback_lbl)

	# Rhythm Bar Track (smooth rounded Ocean-Glass pill panels)
	_beat_track = Control.new()
	_beat_track.custom_minimum_size = Vector2(180.0, 24.0)
	_beat_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_beat_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beat_track.resized.connect(_layout_beat_track)
	cvbox.add_child(_beat_track)

	var track_bg: Panel = Panel.new()
	track_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track_sb: StyleBoxFlat = StyleBoxFlat.new()
	track_sb.bg_color = Color(0.024, 0.088, 0.106, 0.90)
	track_sb.border_color = Color(0.42, 0.86, 0.96, 0.28)
	track_sb.set_border_width_all(1)
	track_sb.border_blend = true
	UITheme._apply_drop_shape(track_sb, 12)
	track_sb.corner_detail = 10
	track_sb.anti_aliasing = true
	track_bg.add_theme_stylebox_override("panel", track_sb)
	_beat_track.add_child(track_bg)

	_beat_sweet = Panel.new()
	_beat_sweet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sweet_sb: StyleBoxFlat = StyleBoxFlat.new()
	sweet_sb.bg_color = Color(0.24, 0.92, 0.84, 0.44)
	sweet_sb.border_color = Color(0.42, 1.0, 0.92, 0.82)
	sweet_sb.set_border_width_all(1)
	sweet_sb.border_blend = true
	sweet_sb.set_corner_radius_all(9)
	sweet_sb.corner_detail = 10
	sweet_sb.anti_aliasing = true
	sweet_sb.shadow_color = Color(0.26, 0.94, 0.86, 0.42)
	sweet_sb.shadow_size = 7
	sweet_sb.shadow_offset = Vector2.ZERO
	_beat_sweet.add_theme_stylebox_override("panel", sweet_sb)
	_beat_track.add_child(_beat_sweet)

	_beat_cursor = Panel.new()
	_beat_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cursor_sb: StyleBoxFlat = StyleBoxFlat.new()
	cursor_sb.bg_color = Color(0.98, 0.96, 0.72, 1.0)
	cursor_sb.border_color = Color(0.42, 0.98, 0.92, 0.95)
	cursor_sb.set_border_width_all(1)
	cursor_sb.border_blend = true
	cursor_sb.set_corner_radius_all(5)
	cursor_sb.corner_detail = 8
	cursor_sb.anti_aliasing = true
	cursor_sb.shadow_color = Color(0.98, 0.90, 0.54, 0.65)
	cursor_sb.shadow_size = 8
	cursor_sb.shadow_offset = Vector2.ZERO
	_beat_cursor.add_theme_stylebox_override("panel", cursor_sb)
	_beat_cursor.size = Vector2(10.0, 22.0)
	_beat_track.add_child(_beat_cursor)
	_layout_beat_track()

	var cbtns: HBoxContainer = HBoxContainer.new()
	cbtns.alignment = BoxContainer.ALIGNMENT_CENTER
	cbtns.add_theme_constant_override("separation", 18)
	cvbox.add_child(cbtns)
	var c_orb_d: float = UITheme.get_orb_diameter(54.0)
	var inst_specs: Array[Array] = [
		["horn", "sing", "Horn", UITheme.ACCENT_CYAN],
		["maraca", "dance", "Maraca", aqua_mint],
		["drum", "drum", "Trommel", warm_amber],
	]
	_concert_inst_orbs.clear()
	_concert_inst_accents.clear()
	for spec: Array in inst_specs:
		var iid: String = str(spec[0])
		var inst_col: Color = spec[3] as Color
		var orb: Button = UITheme.make_action_orb(str(spec[1]), str(spec[2]), inst_col, c_orb_d)
		orb.pressed.connect(func() -> void: _on_concert_instrument_pressed(iid))
		cbtns.add_child(orb)
		_concert_inst_orbs[iid] = orb
		_concert_inst_accents[iid] = inst_col

	_concert_progress_bar = ProgressBar.new()
	_concert_progress_bar.name = "ConcertProgressBar"
	_concert_progress_bar.custom_minimum_size = Vector2(180.0, 16.0)
	_concert_progress_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_concert_progress_bar.max_value = 100.0
	_concert_progress_bar.value = 0.0
	_concert_progress_bar.show_percentage = false
	_concert_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cp_bg: StyleBoxFlat = UITheme.make_panel_style(Color(0.024, 0.088, 0.106, 0.90), Color(0.42, 0.86, 0.96, 0.28), 8, 1)
	cp_bg.border_blend = true
	cp_bg.corner_detail = 10
	cp_bg.anti_aliasing = true
	var cp_fill: StyleBoxFlat = UITheme.make_panel_style(Color(0.24, 0.90, 0.82, 0.92), Color(0.56, 1.0, 0.92, 0.68), 8, 1)
	cp_fill.border_blend = true
	cp_fill.corner_detail = 10
	cp_fill.anti_aliasing = true
	cp_fill.shadow_color = Color(0.24, 0.92, 0.84, 0.30)
	cp_fill.shadow_size = 5
	cp_fill.shadow_offset = Vector2.ZERO
	_concert_progress_bar.add_theme_stylebox_override("background", cp_bg)
	_concert_progress_bar.add_theme_stylebox_override("fill", cp_fill)
	_concert_progress_lbl = Label.new()
	_concert_progress_lbl.name = "ConcertProgressLabel"
	_concert_progress_lbl.text = "Stimmung 0%"
	_concert_progress_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_concert_progress_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_concert_progress_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_concert_progress_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_concert_progress_lbl.add_theme_font_size_override("font_size", 10)
	_concert_progress_lbl.add_theme_color_override("font_color", Color(0.88, 0.99, 0.98))
	_concert_progress_lbl.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.65))
	_concert_progress_lbl.add_theme_constant_override("outline_size", 1)
	_concert_progress_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_concert_progress_bar.add_child(_concert_progress_lbl)
	var cp_pad: MarginContainer = MarginContainer.new()
	cp_pad.name = "ConcertProgressPad"
	cp_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cp_pad.add_theme_constant_override("margin_top", 14)
	cp_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cvbox.add_child(cp_pad)
	cp_pad.add_child(_concert_progress_bar)

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(spacer)

	# 6. Bottom-Left Radar Minimap (coordinated with TouchInput clearance)
	_radar_wrap = MarginContainer.new()
	_radar_wrap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_radar_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_radar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_radar_wrap)
	_radar = GloopHUD.RadarMinimap.new(LayoutManager.get_radar_size(), UITheme.ACCENT_AMBER)
	_radar_wrap.add_child(_radar)

	# 7. Bottom-Right Thumb-Arc RTS Orbs + Outfit / Build Toggle
	_dock_wrap = MarginContainer.new()
	_dock_wrap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_dock_wrap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_dock_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dock_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_dock_wrap)
	_rebuild_thumb_dock()

	# 8. Civ Evolve / Fire Feast Orb (reused for feasts after unions 1..4 and town hall at 5/5)
	_evolve_wrap = MarginContainer.new()
	_evolve_wrap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_evolve_wrap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_evolve_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_evolve_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_evolve_wrap.visible = false
	_canvas.add_child(_evolve_wrap)

	_evolve_orb = UITheme.make_action_orb("city", "Rathaus!", UITheme.ACCENT_AMBER, UITheme.get_orb_diameter(62.0))
	_evolve_orb.pressed.connect(_on_evolve_orb_pressed)
	UITheme.set_orb_active(_evolve_orb, true, UITheme.ACCENT_AMBER)
	_last_evolve_mode = "hall"
	_evolve_wrap.add_child(_evolve_orb)

	# 8b. Fire Feast Choice Panel (centered inside _root_margin, hidden by default)
	_feast_panel = PanelContainer.new()
	_feast_panel.name = "FeastPanel"
	_feast_panel.visible = false
	_feast_panel.z_index = 4
	_feast_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_feast_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var feast_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.099, 0.119, 0.92), Color(0.95, 0.72, 0.22, 0.62), 18, 2)
	feast_sb.bg_color = Color(0.032, 0.099, 0.119, 0.92)
	feast_sb.border_color = Color(0.95, 0.72, 0.22, 0.62)
	feast_sb.set_border_width_all(2)
	feast_sb.border_blend = true
	UITheme._apply_drop_shape(feast_sb, 18)
	feast_sb.corner_detail = 12
	feast_sb.anti_aliasing = true
	feast_sb.anti_aliasing_size = 1.2
	feast_sb.shadow_color = Color(0.008, 0.066, 0.079, 0.56)
	feast_sb.shadow_size = 16
	feast_sb.shadow_offset = Vector2(0.0, 6.0)
	feast_sb.content_margin_left = 12
	feast_sb.content_margin_right = 12
	feast_sb.content_margin_top = 10
	feast_sb.content_margin_bottom = 10
	_feast_panel.add_theme_stylebox_override("panel", feast_sb)
	_attach_glass_sheen(_feast_panel, 18.0, 0.055, 0.28)
	_root_margin.add_child(_feast_panel)

	var feast_v: VBoxContainer = VBoxContainer.new()
	feast_v.add_theme_constant_override("separation", 6)
	_feast_panel.add_child(feast_v)

	var feast_hdr: HBoxContainer = HBoxContainer.new()
	feast_hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	feast_hdr.add_theme_constant_override("separation", 8)
	feast_v.add_child(feast_hdr)

	var feast_icon_tex: Texture2D = AssetLib.icon("campfire", 18)
	if feast_icon_tex != null:
		var feast_ic: TextureRect = TextureRect.new()
		feast_ic.name = "FeastHeaderIcon"
		feast_ic.texture = feast_icon_tex
		feast_ic.custom_minimum_size = Vector2(18.0, 18.0)
		feast_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		feast_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		feast_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		feast_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		feast_hdr.add_child(feast_ic)

	var feast_title: Label = Label.new()
	feast_title.text = "Feuerfest"
	feast_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feast_title.add_theme_font_override("font", UITheme.get_display_font(650))
	feast_title.add_theme_color_override("font_color", UITheme.ACCENT_AMBER)
	feast_title.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.65))
	feast_title.add_theme_constant_override("outline_size", 2)
	feast_title.add_theme_font_size_override("font_size", 15)
	feast_hdr.add_child(feast_title)

	var feast_close: Button = UITheme.make_round_button("", UITheme.ACCENT_RED, 28.0, "close")
	feast_close.pressed.connect(func() -> void: _set_feast_panel_open(false))
	feast_hdr.add_child(feast_close)

	var feast_div: ColorRect = ColorRect.new()
	feast_div.custom_minimum_size = Vector2(0.0, 2.0)
	feast_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feast_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feast_div.color = Color(0.95, 0.72, 0.22, 0.34)
	feast_v.add_child(feast_div)

	_feast_info_lbl = Label.new()
	_feast_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feast_info_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_feast_info_lbl.add_theme_color_override("font_color", Color(0.86, 0.96, 0.99, 0.96))
	_feast_info_lbl.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.55))
	_feast_info_lbl.add_theme_constant_override("outline_size", 1)
	_feast_info_lbl.add_theme_font_size_override("font_size", 12)
	feast_v.add_child(_feast_info_lbl)

	_feast_option_btns.clear()
	for oi: int in range(2):
		var accent_col: Color = UITheme.ACCENT_AMBER if oi == 0 else UITheme.ACCENT_CYAN
		var opt_btn: Button = UITheme.make_button("", accent_col, Vector2(256.0, 50.0), "campfire")
		opt_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt_btn.add_theme_font_override("font", UITheme.get_ui_font(600))
		opt_btn.add_theme_font_size_override("font_size", 12)
		opt_btn.pressed.connect(func() -> void:
			var tid: String = str(opt_btn.get_meta("talent_id", ""))
			if not tid.is_empty():
				_hold_feast(tid)
		)
		feast_v.add_child(opt_btn)
		_feast_option_btns.append(opt_btn)

	# 9. Collapsible Compact 6-Hut Build Drawer
	_build_drawer_wrap = MarginContainer.new()
	_build_drawer_wrap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_build_drawer_wrap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_build_drawer_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_build_drawer_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_drawer_wrap.visible = false
	_canvas.add_child(_build_drawer_wrap)

	_build_drawer = PanelContainer.new()
	var drawer_init_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.099, 0.119, 0.88), Color(0.36, 0.95, 0.88, 0.52), 18, 2)
	drawer_init_sb.bg_color = Color(0.032, 0.099, 0.119, 0.88)
	drawer_init_sb.border_color = Color(0.36, 0.95, 0.88, 0.52)
	drawer_init_sb.set_border_width_all(2)
	drawer_init_sb.border_blend = true
	UITheme._apply_drop_shape(drawer_init_sb, 18)
	drawer_init_sb.corner_detail = 12
	drawer_init_sb.anti_aliasing = true
	drawer_init_sb.anti_aliasing_size = 1.2
	drawer_init_sb.shadow_color = Color(0.008, 0.066, 0.079, 0.52)
	drawer_init_sb.shadow_size = 16
	drawer_init_sb.shadow_offset = Vector2(0.0, 6.0)
	_build_drawer.add_theme_stylebox_override("panel", drawer_init_sb)
	_attach_glass_sheen(_build_drawer, 18.0, 0.055, 0.28)
	_build_drawer_wrap.add_child(_build_drawer)

	var drawer_v: VBoxContainer = VBoxContainer.new()
	drawer_v.add_theme_constant_override("separation", 6)
	_build_drawer.add_child(drawer_v)

	var drawer_hdr: HBoxContainer = HBoxContainer.new()
	drawer_hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	drawer_hdr.add_theme_constant_override("separation", 8)
	drawer_v.add_child(drawer_hdr)

	var drawer_icon_tex: Texture2D = AssetLib.icon("build", 20)
	if drawer_icon_tex != null:
		var drawer_icon: TextureRect = TextureRect.new()
		drawer_icon.name = "HutDrawerHeaderIcon"
		drawer_icon.texture = drawer_icon_tex
		drawer_icon.custom_minimum_size = Vector2(20.0, 20.0)
		drawer_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		drawer_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		drawer_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		drawer_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		drawer_hdr.add_child(drawer_icon)

	var drawer_title: Label = Label.new()
	drawer_title.text = "Hütten bauen"
	drawer_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drawer_title.add_theme_font_override("font", UITheme.get_display_font(650))
	drawer_title.add_theme_color_override("font_color", Color(0.84, 0.99, 0.97, 1.0))
	drawer_title.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.65))
	drawer_title.add_theme_constant_override("outline_size", 2)
	drawer_title.add_theme_font_size_override("font_size", 14)
	drawer_hdr.add_child(drawer_title)

	_build_drawer_close_btn = UITheme.make_round_button("", UITheme.ACCENT_RED, 30.0, "close")
	_build_drawer_close_btn.pressed.connect(func() -> void: _set_build_drawer_open(false))
	drawer_hdr.add_child(_build_drawer_close_btn)

	var drawer_div: ColorRect = ColorRect.new()
	drawer_div.custom_minimum_size = Vector2(0.0, 2.0)
	drawer_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drawer_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drawer_div.color = Color(0.36, 0.95, 0.88, 0.28)
	drawer_v.add_child(drawer_div)

	_build_drawer_scroll = ScrollContainer.new()
	_build_drawer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_build_drawer_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	drawer_v.add_child(_build_drawer_scroll)

	_hut_grid_margin = MarginContainer.new()
	_hut_grid_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hut_grid_margin.add_theme_constant_override("margin_left", 14)
	_hut_grid_margin.add_theme_constant_override("margin_right", 16)
	_hut_grid_margin.add_theme_constant_override("margin_top", 4)
	_hut_grid_margin.add_theme_constant_override("margin_bottom", 26)
	_build_drawer_scroll.add_child(_hut_grid_margin)

	_hut_grid = GridContainer.new()
	_hut_grid.columns = 3
	_hut_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hut_grid_margin.add_child(_hut_grid)

	_rebuild_hut_grid()


func _rebuild_hut_grid() -> void:
	if _hut_grid == null or _build_drawer == null or _build_drawer_scroll == null:
		return
	for ch: Node in _hut_grid.get_children():
		ch.queue_free()
	_hut_btns.clear()

	_built_drawer_narrow = LayoutManager.is_narrow_phone()
	var hut_orb_d: float = 44.0 if _built_drawer_narrow else 50.0
	var h_sep: int = 32 if _built_drawer_narrow else 26
	var v_sep: int = 26 if _built_drawer_narrow else 28
	var pad_b: int = 26
	var pad_t: int = 4

	var drawer_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.099, 0.119, 0.88), Color(0.36, 0.95, 0.88, 0.52), 18, 2)
	drawer_sb.bg_color = Color(0.032, 0.099, 0.119, 0.88)
	drawer_sb.border_color = Color(0.36, 0.95, 0.88, 0.52)
	drawer_sb.set_border_width_all(2)
	drawer_sb.border_blend = true
	UITheme._apply_drop_shape(drawer_sb, 18)
	drawer_sb.corner_detail = 12
	drawer_sb.anti_aliasing = true
	drawer_sb.anti_aliasing_size = 1.2
	drawer_sb.shadow_color = Color(0.008, 0.066, 0.079, 0.52)
	drawer_sb.shadow_size = 16
	drawer_sb.shadow_offset = Vector2(0.0, 6.0)
	drawer_sb.content_margin_left = 12
	drawer_sb.content_margin_right = 12
	drawer_sb.content_margin_top = 8 if _built_drawer_narrow else 10
	drawer_sb.content_margin_bottom = 8 if _built_drawer_narrow else 10
	_build_drawer.add_theme_stylebox_override("panel", drawer_sb)

	if _build_drawer_close_btn != null:
		var csz: float = 28.0 if _built_drawer_narrow else 30.0
		_build_drawer_close_btn.custom_minimum_size = Vector2(csz, csz)

	_hut_grid.columns = 3
	_hut_grid.add_theme_constant_override("h_separation", h_sep)
	_hut_grid.add_theme_constant_override("v_separation", v_sep)
	if _hut_grid_margin != null:
		_hut_grid_margin.add_theme_constant_override("margin_left", 14)
		_hut_grid_margin.add_theme_constant_override("margin_right", 16)
		_hut_grid_margin.add_theme_constant_override("margin_top", pad_t)
		_hut_grid_margin.add_theme_constant_override("margin_bottom", pad_b)

	var rows: int = int(ceilf(float(HUT_CATALOG.size()) / 3.0))
	var exact_h: float = float(pad_t + pad_b) + float(rows) * hut_orb_d + float(maxi(0, rows - 1) * v_sep)
	_build_drawer_scroll.custom_minimum_size = Vector2(0.0, exact_h)

	var hut_icons: Dictionary = {
		"axe": "strike",
		"spear": "combat",
		"torch": "campfire",
		"horn": "sing",
		"maraca": "dance",
		"drum": "drum",
	}
	for hinfo: Dictionary in HUT_CATALOG:
		var hcopy: Dictionary = hinfo
		var hid: String = str(hcopy["id"])
		var hlbl: String = "%s %d" % [str(hcopy["label"]), int(hcopy["cost"])]
		var accent: Color = UITheme.ACCENT_RED if bool(hcopy["is_weapon"]) else UITheme.ACCENT_GREEN
		var ic_name: String = str(hut_icons.get(hid, "build"))
		var hb: Button = UITheme.make_action_orb(ic_name, hlbl, accent, hut_orb_d)
		hb.tooltip_text = "%s-Hütte (%d Nahrung)" % [str(hcopy["label"]), int(hcopy["cost"])]
		if _built_huts.has(hid):
			_mark_hut_btn_built(hb, str(hcopy["label"]))
		hb.pressed.connect(func() -> void: _buy_hut(hcopy))
		_hut_grid.add_child(hb)
		_hut_btns[hid] = hb


func _mark_hut_btn_built(btn: Button, label: String) -> void:
	if not is_instance_valid(btn):
		return
	btn.disabled = true
	var orb_lbl: Label = btn.get_node_or_null("OrbLabel") as Label
	if is_instance_valid(orb_lbl):
		orb_lbl.text = label
	else:
		btn.text = label
	if btn.get_node_or_null("BuiltCheckIcon") == null:
		var chk_tex: Texture2D = AssetLib.icon("check", 18)
		if chk_tex != null:
			var chk: TextureRect = TextureRect.new()
			chk.name = "BuiltCheckIcon"
			chk.texture = chk_tex
			chk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			chk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			chk.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chk.anchor_left = 1.0
			chk.anchor_top = 0.0
			chk.anchor_right = 1.0
			chk.anchor_bottom = 0.0
			chk.offset_left = -16.0
			chk.offset_top = -2.0
			chk.offset_right = 2.0
			chk.offset_bottom = 16.0
			chk.z_index = 2
			btn.add_child(chk)


func _rebuild_thumb_dock() -> void:
	if _dock_wrap == null:
		return
	for ch: Node in _dock_wrap.get_children():
		ch.queue_free()

	_built_narrow = LayoutManager.is_narrow_phone()
	var vp: Vector2 = LayoutManager.viewport_size
	_built_short_land = (not LayoutManager.is_portrait) and vp.y < 520.0

	# Explicit, non-clamped radii & orb diameters per viewport class (1 hub + 3 inner + 5 outer)
	var d_in: float = 46.0
	var d_out: float = 52.0
	var rx_in: float = 126.0
	var ry_in: float = 126.0
	var rx_out: float = 228.0
	var ry_out: float = 228.0
	var in_degs: Array[float] = [-175.0, -132.0, -90.0]
	var out_degs: Array[float] = [-178.0, -153.0, -127.0, -107.0, -90.0]
	if _built_narrow:
		d_in = 44.0
		d_out = 46.0
		rx_in = 106.0
		ry_in = 112.0
		rx_out = 190.0
		ry_out = 226.0
		in_degs = [-174.0, -132.0, -90.0]
	elif _built_short_land:
		d_in = 44.0
		d_out = 50.0
		rx_in = 114.0
		ry_in = 114.0
		rx_out = 208.0
		ry_out = 208.0

	var gather_orb: Button = UITheme.make_action_orb("leaf", "Sammeln", UITheme.ACCENT_AMBER, d_out)
	gather_orb.pressed.connect(func() -> void:
		if not _food_nodes.is_empty():
			var fi: int = _find_nearest_food_idx(Vector3.ZERO, true)
			if fi < 0:
				fi = _find_nearest_food_idx(Vector3.ZERO, false)
			if fi >= 0:
				_send_selected("gather", _food_nodes[fi]["pos"] as Vector3, fi)
	)

	var tame_orb: Button = UITheme.make_action_orb("heart", "Zähmen", UITheme.ACCENT_CYAN, d_in)
	tame_orb.pressed.connect(_command_tame_nearest)

	_gift_orb = UITheme.make_action_orb("diplomacy", "Gabe 10", UITheme.ACCENT_AMBER, d_in)
	_gift_orb.pressed.connect(_send_diplomatic_gift)
	_last_gift_orb_txt = "Gabe 10"

	var concert_orb: Button = UITheme.make_action_orb("sing", "Konzert", UITheme.ACCENT_GREEN, d_in)
	concert_orb.pressed.connect(func() -> void:
		if _feast_due():
			_show_feast_gate_status()
			return
		var ni: int = _get_active_rival_idx()
		if ni >= 0:
			var rpos: Vector3 = _rivals[ni]["pos"] as Vector3
			var inward: Vector3 = _safe_norm(Vector3(-rpos.x, 0.0, -rpos.z), Vector3.FORWARD)
			_send_selected("music", rpos + inward * 3.8, ni)
	)

	var raid_orb: Button = UITheme.make_action_orb("combat", "Überfall", UITheme.ACCENT_RED, d_out)
	raid_orb.pressed.connect(func() -> void:
		if _feast_due():
			_show_feast_gate_status()
			return
		var ni: int = _get_active_rival_idx()
		if ni >= 0:
			var rpos: Vector3 = _rivals[ni]["pos"] as Vector3
			var inward: Vector3 = _safe_norm(Vector3(-rpos.x, 0.0, -rpos.z), Vector3.FORWARD)
			_send_selected("raid", rpos + inward * 3.8, ni)
	)

	var def_orb: Button = UITheme.make_action_orb("shield", "Schutz", UITheme.ACCENT_BLUE, d_out)
	def_orb.pressed.connect(func() -> void:
		var near_ri: int = _find_nearest_raider(CAMPFIRE_POS, 120.0)
		if near_ri >= 0:
			var rnode: Node3D = _raiders[near_ri]["node"] as Node3D
			if is_instance_valid(rnode):
				_send_selected("defend", rnode.position, near_ri)
				return
		_send_selected("idle", Vector3(0.0, 0.72, 5.5), -1)
	)

	var init_baby_txt: String = "+1 (%d)" % TribalRules.member_cost(_members.size())
	_baby_orb = UITheme.make_action_orb("tribe", init_baby_txt, UITheme.ACCENT_CYAN, d_out)
	_baby_orb.pressed.connect(_add_child_member)
	_last_baby_orb_txt = init_baby_txt

	_build_orb = UITheme.make_action_orb("build", "Hütten", UITheme.ACCENT_AMBER, d_out)
	_build_orb.pressed.connect(func() -> void: _set_build_drawer_open(not _build_drawer_open))
	UITheme.set_orb_active(_build_orb, _build_drawer_open, UITheme.ACCENT_AMBER)

	var outfit_orb: Button = UITheme.make_action_orb("paint", "Outfit", UITheme.ACCENT_PURPLE, d_out)
	outfit_orb.pressed.connect(func() -> void: GameState.open_editor("outfit", GameState.Stage.TRIBAL))

	var arc_orbs: Array[Button] = [
		gather_orb,
		tame_orb,
		_gift_orb,
		concert_orb,
		raid_orb,
		def_orb,
		_baby_orb,
		_build_orb,
		outfit_orb,
	]

	_thumb_dock = Control.new()
	_thumb_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumb_dock.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_thumb_dock.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_thumb_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_thumb_dock.clip_contents = false

	var lbl_font: Font = UITheme.get_ui_font(700)
	var placed: Array[Dictionary] = []
	var min_x: float = 1e9
	var max_x: float = -1e9
	var min_y: float = 1e9
	var max_y: float = -1e9

	for oi: int in range(arc_orbs.size()):
		var orb_c: Button = arc_orbs[oi]
		var diam: float = d_out if (oi == 0 or oi >= 4) else d_in
		var center: Vector2 = Vector2.ZERO
		if oi >= 1 and oi <= 3:
			var a_in: float = deg_to_rad(in_degs[oi - 1])
			center = Vector2(cos(a_in) * rx_in, sin(a_in) * ry_in)
		elif oi >= 4:
			var a_out: float = deg_to_rad(out_degs[oi - 4])
			center = Vector2(cos(a_out) * rx_out, sin(a_out) * ry_out)
		var lbl_w: float = diam
		var orb_lbl: Label = orb_c.get_node_or_null("OrbLabel") as Label
		if orb_lbl != null and lbl_font != null:
			var fsz: int = 10 if diam < 54.0 else 11
			lbl_w = maxf(diam, lbl_font.get_string_size(orb_lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 16.0)
		var lbl_ext: float = 21.0 if diam < 54.0 else 22.0
		var half_w: float = maxf(diam, lbl_w) * 0.5
		var half_h: float = diam * 0.5
		min_x = minf(min_x, center.x - half_w)
		max_x = maxf(max_x, center.x + half_w)
		min_y = minf(min_y, center.y - half_h)
		max_y = maxf(max_y, center.y + half_h + lbl_ext)
		placed.append({"orb": orb_c, "center": center, "diam": diam})

	var dock_w: float = ceilf(max_x - min_x)
	var dock_h: float = ceilf(max_y - min_y)
	_thumb_dock.custom_minimum_size = Vector2(dock_w, dock_h)
	_thumb_dock.size = Vector2(dock_w, dock_h)

	for item: Dictionary in placed:
		var orb_node: Button = item["orb"] as Button
		var c: Vector2 = item["center"] as Vector2
		var diam_val: float = float(item["diam"])
		orb_node.mouse_filter = Control.MOUSE_FILTER_STOP
		orb_node.position = Vector2(c.x - min_x - diam_val * 0.5, c.y - min_y - diam_val * 0.5)
		_thumb_dock.add_child(orb_node)

	_dock_wrap.add_child(_thumb_dock)


func _set_build_drawer_open(open: bool) -> void:
	_build_drawer_open = open
	if open:
		_set_feast_panel_open(false)
	if _build_drawer_wrap != null:
		_build_drawer_wrap.visible = open
	if _build_orb != null:
		UITheme.set_orb_active(_build_orb, open, UITheme.ACCENT_AMBER)
	if _status_pill != null:
		var hide_pill: bool = open and LayoutManager.is_narrow_phone() and LayoutManager.viewport_size.y < 700.0
		_status_pill.visible = not hide_pill
	call_deferred("_update_hud_exclusion_rects")


func _set_orb_label(orb: Button, text: String) -> void:
	if not is_instance_valid(orb):
		return
	var orb_lbl: Label = orb.get_node_or_null("OrbLabel") as Label
	if is_instance_valid(orb_lbl):
		orb_lbl.text = text


func _set_evolve_orb_mode(mode: String) -> void:
	if mode == _last_evolve_mode or not is_instance_valid(_evolve_orb):
		return
	_last_evolve_mode = mode
	var is_feast: bool = (mode == "feast")
	_set_orb_label(_evolve_orb, "Feuerfest" if is_feast else "Rathaus!")
	var orb_ic: TextureRect = _evolve_orb.get_node_or_null("OrbIcon") as TextureRect
	if is_instance_valid(orb_ic):
		var ic_tex: Texture2D = AssetLib.icon("campfire" if is_feast else "city", 74)
		if ic_tex != null:
			orb_ic.texture = ic_tex


func _on_evolve_orb_pressed() -> void:
	if _transitioning:
		return
	if _feast_due():
		_set_feast_panel_open(not _feast_panel_open)
		return
	_begin_city_hall_transition()


func _set_feast_panel_open(open: bool) -> void:
	var show: bool = open and _feast_due() and not _transitioning
	if show and _build_drawer_open:
		_set_build_drawer_open(false)
	_feast_panel_open = show
	if is_instance_valid(_feast_panel):
		if show:
			_refresh_feast_panel()
		_feast_panel.visible = show
	call_deferred("_update_hud_exclusion_rects")


func _refresh_feast_panel() -> void:
	if not is_instance_valid(_feast_panel):
		return
	var held: int = _feast_talents.size()
	var cost: int = TribalRules.feast_cost(held)
	var need_members: int = TribalRules.feast_members(held)
	if is_instance_valid(_feast_info_lbl):
		_feast_info_lbl.text = "%d Nahrung · %d Stammesmitglieder" % [cost, need_members]
	var options: Array[String] = _feast_options()
	var talent_icons: Dictionary = {
		"swift": "tribe",
		"baskets": "leaf",
		"voice": "sing",
		"arms": "strike",
		"herders": "egg",
		"hide": "heart",
		"gifts": "diplomacy",
		"watch": "shield",
	}
	for i: int in range(_feast_option_btns.size()):
		var btn: Button = _feast_option_btns[i]
		if not is_instance_valid(btn):
			continue
		if i < options.size():
			var tid: String = options[i]
			var t_info: Dictionary = TribalRules.TALENTS.get(tid, {}) as Dictionary
			btn.text = "%s\n%s" % [str(t_info.get("name", tid)), str(t_info.get("text", ""))]
			btn.set_meta("talent_id", tid)
			var ic_tex: Texture2D = AssetLib.icon(str(talent_icons.get(tid, "campfire")), 22)
			if ic_tex != null:
				btn.icon = ic_tex
			btn.visible = true
		else:
			btn.visible = false


func _inst_label(inst_id: String) -> String:
	match inst_id:
		"horn":
			return "HORN"
		"maraca":
			return "MARACA"
		"drum":
			return "TROMMEL"
		_:
			return inst_id.to_upper()


func _inst_icon_name(inst_id: String) -> String:
	match inst_id:
		"horn":
			return "sing"
		"maraca":
			return "dance"
		"drum":
			return "drum"
		_:
			return "sing"


func _set_status(msg: String) -> void:
	if is_instance_valid(_status_lbl):
		_status_lbl.text = msg
	_status_ms = Time.get_ticks_msec()


## Once a message has been read, the pill names the next concrete step again.
func _refresh_goal() -> void:
	if not is_instance_valid(_status_lbl) or Time.get_ticks_msec() - _status_ms < 5500:
		return
	var goal: String = _next_goal()
	if _status_lbl.text != goal:
		_status_lbl.text = goal


func _next_goal() -> String:
	if _hunt.step == TribeHunt.Step.LISTENING:
		return "Hör gut zu, dann sing dieselben Töne nach. Drei Lieder, und es ist euer Freund."
	if _hunt.friend.is_ridden():
		return _ride_visit.words()
	var united: int = _united_count()
	if united >= _rivals.size():
		if GameState.food_points < TribalRules.HALL_COST:
			return "Ziel: Sammle %d Nahrung für das Rathaus." % TribalRules.HALL_COST
		return "Ziel: Baue das Rathaus (%d Nahrung) und gründe deine erste Stadt." % TribalRules.HALL_COST
	if not _raiders.is_empty():
		return "Ziel: Vertreibe die Plünderer am Nahrungsvorrat."
	if _feast_due():
		var held: int = _feast_talents.size()
		return "Ziel: Feiere das Feuerfest (%d Nahrung, %d Stammesmitglieder)." % [
			TribalRules.feast_cost(held),
			TribalRules.feast_members(held),
		]
	if _built_huts.is_empty():
		var cheapest: int = int(HUT_CATALOG[0]["cost"])
		for h: Dictionary in HUT_CATALOG:
			cheapest = mini(cheapest, int(h["cost"]))
		if GameState.food_points < cheapest:
			return "Ziel: Sammle %d Nahrung für die erste Hütte." % cheapest
		return "Ziel: Baue eine Hütte für Instrumente oder Waffen."
	var ri: int = _get_active_rival_idx()
	var who: String = str(_rivals[ri]["name"]) if ri >= 0 else "einen Nachbarstamm"
	var needed_inst: int = TribalRules.instruments_needed(united)
	if _owned_instruments.size() < needed_inst:
		return "Ziel: Baue mehr Instrumenten-Hütten (%d/%d) für %s oder greife an." % [_owned_instruments.size(), needed_inst, who]
	return "Ziel: Gewinne %s mit Musik, Geschenken oder Kampf (%d/%d)." % [who, united, _rivals.size()]


func _on_world_event_received(event_text: String) -> void:
	var clean: String = event_text.strip_edges()
	if not clean.is_empty():
		_set_status("● %s" % clean)


func _get_challenge_chip_info() -> Dictionary:
	var list: Array[Dictionary] = GameState.get_weekly_challenges("tribal")
	for ch: Dictionary in list:
		if str(ch.get("id", "")) == "tribal_revier_ally":
			var title: String = str(ch.get("title", ch.get("name", "Revier-Bündnis")))
			var prog: int = int(ch.get("progress", ch.get("current", 0)))
			var goal: int = maxi(1, int(ch.get("target", ch.get("goal", 1))))
			var done: bool = bool(ch.get("completed", ch.get("done", prog >= goal)))
			return {
				"done": done,
				"tooltip": "Totem-Fortschritt (Stämme) · %s: %d/%d%s" % [title, mini(prog, goal), goal, " (Fertig)" if done else ""],
			}
	return {"done": false, "tooltip": "Totem-Fortschritt (Stämme)"}


func _update_hud() -> void:
	_refresh_goal()
	GloopHUD.update_stat_chip(_food_chip, "%d" % GameState.food_points)
	GloopHUD.update_stat_chip(_tribe_chip, "%d/%d" % [_members.size(), MAX_MEMBERS])
	var total_done: int = _allied_count + _conquered_count
	var ch_info: Dictionary = _get_challenge_chip_info()
	var totem_txt: String = "%d/5 · OK" % total_done if bool(ch_info["done"]) else "%d/5" % total_done
	if totem_txt != _last_totem_chip_txt:
		_last_totem_chip_txt = totem_txt
		GloopHUD.update_stat_chip(_totem_chip, totem_txt)
	var totem_tip: String = str(ch_info["tooltip"])
	if totem_tip != _last_totem_tooltip:
		_last_totem_tooltip = totem_tip
		var tp: Control = _totem_chip.get("panel", null) as Control
		if tp != null:
			tp.tooltip_text = totem_tip
	var tamed_c: int = 0
	for wa: Dictionary in _wild_animals:
		if bool(wa["tamed"]):
			tamed_c += 1
	GloopHUD.update_stat_chip(_pen_chip, "%d · %d" % [tamed_c, _pen_eggs.size()])

	var feast_due_now: bool = _feast_due()
	if _feast_panel_open and not feast_due_now:
		_set_feast_panel_open(false)
	var active_ri: int = _get_active_rival_idx()
	var gift_price: int = TribalRules.gift_cost(maxi(0, int(_rivals[active_ri].get("gifts", 0)))) if active_ri >= 0 else GIFT_COST
	var next_gift_txt: String = "Gabe %d" % gift_price
	if next_gift_txt != _last_gift_orb_txt:
		_last_gift_orb_txt = next_gift_txt
		_set_orb_label(_gift_orb, next_gift_txt)
	var next_baby_txt: String = "+1 (%d)" % TribalRules.member_cost(_members.size())
	if next_baby_txt != _last_baby_orb_txt:
		_last_baby_orb_txt = next_baby_txt
		_set_orb_label(_baby_orb, next_baby_txt)

	if _evolve_wrap != null:
		var should_show_evolve: bool = (feast_due_now or total_done >= _rivals.size()) and not _transitioning and not _build_drawer_open
		_set_evolve_orb_mode("feast" if feast_due_now else "hall")
		if _evolve_wrap.visible != should_show_evolve:
			_evolve_wrap.visible = should_show_evolve
			call_deferred("_update_hud_exclusion_rects")

	if _radar != null:
		var tblips: Array[Dictionary] = []
		tblips.append({"pos": Vector2.ZERO, "color": UITheme.ACCENT_CYAN, "radius": 4.2})
		for fn: Dictionary in _food_nodes:
			var fp3: Vector3 = fn["pos"] as Vector3
			tblips.append({"pos": Vector2(fp3.x, fp3.z), "color": UITheme.ACCENT_AMBER, "radius": 2.4})
		for rv: Dictionary in _rivals:
			var rp3: Vector3 = rv["pos"] as Vector3
			var rcol: Color = UITheme.ACCENT_GREEN if str(rv["status"]) == "allied" else (Color(0.5, 0.5, 0.5) if str(rv["status"]) == "conquered" else (rv["color"] as Color))
			tblips.append({"pos": Vector2(rp3.x, rp3.z), "color": rcol, "radius": 4.0})
		tblips.append({"pos": Vector2(TravelBoat.BERTH.x, TravelBoat.BERTH.z), "color": Color.WHITE, "radius": 3.4})
		if _hunt.is_here():
			tblips.append({"pos": Vector2(_hunt.spot().x, _hunt.spot().z), "color": UITheme.ACCENT_RED, "radius": 3.8})
		if _hunt.friend.is_here():
			tblips.append({"pos": Vector2(_hunt.friend.beast.position.x, _hunt.friend.beast.position.z), "color": UITheme.ACCENT_GREEN, "radius": 3.8})
		_radar.set_radar_data(Vector2(_cam_focus.x, _cam_focus.z), _cam_yaw, tblips, 46.0)

	# Update Concert Mini-Game HUD
	if _concert_active and _concert_rival_idx >= 0 and _concert_rival_idx < _rivals.size():
		var cr: Dictionary = _rivals[_concert_rival_idx]
		var raw_c: float = float(cr["cheer"])
		var cheer_f: float = clampf(raw_c if is_finite(raw_c) else 0.0, 0.0, 100.0)
		var cheer_i: int = int(round(cheer_f))
		if is_instance_valid(_concert_title_lbl):
			_concert_title_lbl.text = "KONZERT bei %s (%d%%)" % [str(cr["name"]), cheer_i]
		if is_instance_valid(_concert_progress_bar):
			_concert_progress_bar.value = cheer_f
		if is_instance_valid(_concert_progress_lbl):
			_concert_progress_lbl.text = "Stimmung %d%%" % cheer_i
		if is_instance_valid(_concert_cue_icon):
			var next_cc_ic: String = _inst_icon_name(_requested_inst)
			if next_cc_ic != _last_concert_cue_ic:
				var cc_tex: Texture2D = AssetLib.icon(next_cc_ic, 18)
				if cc_tex != null:
					_concert_cue_icon.texture = cc_tex
					_last_concert_cue_ic = next_cc_ic
		var prompt_col: Color = _concert_inst_accents.get(_requested_inst, Color(0.95, 0.78, 0.42, 1.0)) as Color
		if is_instance_valid(_concert_prompt_lbl):
			_concert_prompt_lbl.text = "Spiele: %s" % _inst_label(_requested_inst)
			_concert_prompt_lbl.add_theme_color_override("font_color", prompt_col)
		if is_instance_valid(_concert_cue_pill_sb) and is_instance_valid(_concert_cue_pill):
			_concert_cue_pill_sb.border_color = Color(prompt_col.r, prompt_col.g, prompt_col.b, 0.72)
			_concert_cue_pill_sb.bg_color = Color(
				lerpf(0.05, prompt_col.r, 0.14),
				lerpf(0.11, prompt_col.g, 0.14),
				lerpf(0.20, prompt_col.b, 0.14),
				0.90
			)
			_concert_cue_pill.queue_redraw()
		if is_instance_valid(_concert_feedback_lbl):
			_concert_feedback_lbl.text = _concert_feedback if _concert_feedback_timer > 0.0 else "Triff die Leuchtzone!"
	_sync_concert_orb_highlights()


func _on_layout_changed(_info: Dictionary) -> void:
	if _root_margin != null:
		LayoutManager.apply_safe_margins(_root_margin, 10)
	if _top_bar_margin != null:
		_top_bar_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	var safe_l: int = int(round(float(LayoutManager.safe_area_insets.get("left", 0.0))))
	var safe_r: int = int(round(float(LayoutManager.safe_area_insets.get("right", 0.0))))
	var safe_b: int = int(round(float(LayoutManager.safe_area_insets.get("bottom", 0.0))))
	var vp: Vector2 = LayoutManager.viewport_size
	if _status_lbl != null:
		var is_nar_lbl: bool = LayoutManager.is_narrow_phone()
		_status_lbl.add_theme_font_size_override("font_size", 11 if is_nar_lbl else 12)
		var max_pill_w: float = maxf(160.0, vp.x - float(LayoutManager.get_top_right_gear_clearance()) - 62.0 - float(safe_l + safe_r))
		_status_lbl.custom_minimum_size = Vector2(minf(max_pill_w, 220.0 if is_nar_lbl else 296.0), 0.0)
	if _status_pill != null:
		var hide_pill: bool = _build_drawer_open and LayoutManager.is_narrow_phone() and vp.y < 700.0
		_status_pill.visible = not hide_pill

	var is_short_land_now: bool = (not LayoutManager.is_portrait) and vp.y < 520.0
	if _dock_wrap != null:
		if LayoutManager.is_narrow_phone() != _built_narrow or is_short_land_now != _built_short_land:
			_rebuild_thumb_dock()
		_dock_wrap.add_theme_constant_override("margin_right", 18 + safe_r)
		_dock_wrap.add_theme_constant_override("margin_bottom", 14 + safe_b)

	var dock_sz: Vector2 = _thumb_dock.custom_minimum_size if _thumb_dock != null else Vector2(246.0, 290.0)
	var gear_clear_h: float = float(LayoutManager.get_top_right_gear_clearance())
	var evolve_above_y: float = vp.y - float(int(round(dock_sz.y)) + 42 + safe_b) - 62.0
	if _evolve_wrap != null:
		if vp.y < 520.0 or evolve_above_y < gear_clear_h:
			_evolve_wrap.add_theme_constant_override("margin_right", int(round(dock_sz.x)) + 18 + safe_r)
			_evolve_wrap.add_theme_constant_override("margin_bottom", 26 + safe_b)
		else:
			_evolve_wrap.add_theme_constant_override("margin_right", 12 + safe_r)
			_evolve_wrap.add_theme_constant_override("margin_bottom", int(round(dock_sz.y)) + 42 + safe_b)

	if _hut_grid != null and LayoutManager.is_narrow_phone() != _built_drawer_narrow:
		_rebuild_hut_grid()
	if _build_drawer != null:
		var drawer_w: float = 268.0 if _built_drawer_narrow else 272.0
		UITheme.clamp_modal_card(_build_drawer, Vector2(drawer_w, 0.0), 12.0)
	if _build_drawer_wrap != null:
		var is_short_land: bool = (not LayoutManager.is_portrait) and vp.x >= 560.0 and vp.y < 540.0
		if is_short_land:
			_build_drawer_wrap.add_theme_constant_override("margin_right", int(round(dock_sz.x)) + 20 + safe_r)
			_build_drawer_wrap.add_theme_constant_override("margin_bottom", 12 + safe_b)
		else:
			_build_drawer_wrap.add_theme_constant_override("margin_right", 10 + safe_r)
			_build_drawer_wrap.add_theme_constant_override("margin_bottom", int(round(dock_sz.y)) + 24 + safe_b)

	if _concert_panel != null:
		UITheme.clamp_modal_card(_concert_panel, Vector2(400.0, 0.0), 14.0)
	if _feast_panel != null:
		UITheme.clamp_modal_card(_feast_panel, Vector2(296.0, 0.0), 12.0)
	if _transition_banner != null:
		UITheme.clamp_modal_card(_transition_banner, Vector2(460.0, 0.0), 18.0)

	var rsz: Vector2 = LayoutManager.get_radar_size()
	if _radar != null:
		_radar.custom_minimum_size = rsz
		_radar.size = rsz
		_radar.queue_redraw()
	if _radar_wrap != null:
		_radar_wrap.add_theme_constant_override("margin_left", 12 + safe_l)
		_radar_wrap.add_theme_constant_override("margin_bottom", 12 + safe_b)

	var joy_x: float = (20.0 if LayoutManager.is_narrow_phone() else 36.0) + float(safe_l)
	var joy_right: float = joy_x + 128.0
	var dock_left: float = vp.x - float(10 + safe_r) - dock_sz.x
	var joy_clear: float = rsz.y + 28.0
	if joy_right + 8.0 > dock_left:
		joy_clear = maxf(joy_clear, dock_sz.y + 18.0)
	TouchInput.set_joystick_bottom_clearance(joy_clear)
	call_deferred("_update_hud_exclusion_rects")


func _update_hud_exclusion_rects() -> void:
	if not is_inside_tree():
		return
	var rects: Array[Rect2] = []
	if _radar != null and _radar.visible:
		rects.append(_radar.get_global_rect().grow(6.0))
	if _top_bar != null and _top_bar.visible:
		rects.append(_top_bar.get_global_rect().grow(4.0))
	if _thumb_dock != null and _dock_wrap != null and _dock_wrap.visible:
		for ch: Node in _thumb_dock.get_children():
			if ch is Control and (ch as Control).visible:
				rects.append((ch as Control).get_global_rect().grow(5.0))
	if _evolve_orb != null and _evolve_wrap != null and _evolve_wrap.visible:
		rects.append(_evolve_orb.get_global_rect().grow(5.0))
	if _build_drawer != null and _build_drawer_wrap != null and _build_drawer_wrap.visible:
		rects.append(_build_drawer.get_global_rect().grow(4.0))
	if _concert_panel != null and _concert_panel.visible:
		rects.append(_concert_panel.get_global_rect().grow(4.0))
	if _feast_panel != null and _feast_panel.visible:
		rects.append(_feast_panel.get_global_rect().grow(4.0))
	rects.append_array(_hunt.song.rects())
	TouchInput.set_hud_exclusion_rects(rects)
	# The signs also keep clear of the hint and of the gear, which belongs to the main scene.
	var gear: float = LayoutManager.get_top_right_gear_clearance()
	_signs.blockers = rects + ([Rect2(_signs.get_viewport_rect().size.x - gear, 0.0, gear, gear)] as Array[Rect2])
	if _status_pill != null and _status_pill.visible:
		_signs.blockers.append(_status_pill.get_global_rect())


func _make_soft_ember_texture(size_px: int = 16) -> ImageTexture:
	size_px = maxi(2, size_px)
	var img: Image = Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var center: float = float(size_px - 1) * 0.5
	var inv_r: float = 1.0 / maxf(1.0, center)
	for y: int in range(size_px):
		for x: int in range(size_px):
			var dx: float = (float(x) - center) * inv_r
			var dy: float = (float(y) - center) * inv_r
			var dist: float = sqrt(dx * dx + dy * dy)
			var core: float = pow(clampf(1.0 - dist, 0.0, 1.0), 2.0)
			var halo: float = pow(clampf(1.0 - dist * 0.95, 0.0, 1.0), 3.6)
			var a: float = clampf(core * 0.72 + halo * 0.35, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _build_campfire_embers(hearth_pos: Vector3) -> void:
	_embers_tex = _make_soft_ember_texture(16)
	_embers = CPUParticles3D.new()
	_embers.name = "CampfireEmbers"
	_embers.amount = 18
	_embers.lifetime = 2.6
	_embers.preprocess = 1.5
	_embers.randomness = 0.5
	_embers.local_coords = false
	_embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_embers.emission_sphere_radius = 0.42
	_embers.direction = Vector3(0.0, 1.0, 0.0)
	_embers.spread = 28.0
	_embers.initial_velocity_min = 0.65
	_embers.initial_velocity_max = 1.25
	_embers.gravity = Vector3(0.08, 0.35, -0.05)
	_embers.damping_min = 0.15
	_embers.damping_max = 0.35
	_embers.tangential_accel_min = -0.32
	_embers.tangential_accel_max = 0.32
	_embers.scale_amount_min = 0.72
	_embers.scale_amount_max = 1.28

	var scale_curve: Curve = Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.25))
	scale_curve.add_point(Vector2(0.22, 1.0))
	scale_curve.add_point(Vector2(0.70, 0.85))
	scale_curve.add_point(Vector2(1.0, 0.0))
	_embers.scale_amount_curve = scale_curve

	var ember_quad: QuadMesh = QuadMesh.new()
	ember_quad.size = Vector2(0.18, 0.18)
	var ember_mat: StandardMaterial3D = StandardMaterial3D.new()
	ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ember_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ember_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ember_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	ember_mat.billboard_keep_scale = true
	ember_mat.vertex_color_use_as_albedo = true
	ember_mat.albedo_texture = _embers_tex
	ember_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	ember_quad.material = ember_mat
	_embers.mesh = ember_quad

	var color_ramp: Gradient = Gradient.new()
	color_ramp.set_color(0, Color(1.0, 0.74, 0.28, 0.0))
	color_ramp.add_point(0.20, Color(1.0, 0.82, 0.34, 0.58))
	color_ramp.add_point(0.50, Color(1.0, 0.68, 0.26, 0.64))
	color_ramp.add_point(0.78, Color(0.98, 0.48, 0.28, 0.36))
	color_ramp.set_color(color_ramp.get_point_count() - 1, Color(0.92, 0.36, 0.22, 0.0))
	_embers.color_ramp = color_ramp

	_embers.position = hearth_pos
	add_child(_embers)


func _register_dock_living_props(dock_info: Dictionary, phase_off: float) -> void:
	if dock_info.has("boat"):
		var boat_node: Node3D = dock_info["boat"] as Node3D
		if is_instance_valid(boat_node):
			_boats.append({
				"node": boat_node,
				"base_y": boat_node.position.y,
				"phase": phase_off,
				"roll_amp": 0.05,
			})
	if dock_info.has("splash_ring"):
		var sr: MeshInstance3D = dock_info["splash_ring"] as MeshInstance3D
		if is_instance_valid(sr):
			_dock_splash_rings.append({"node": sr, "phase": phase_off})
	if dock_info.has("splash_pos"):
		var sp: Vector3 = dock_info["splash_pos"] as Vector3
		var yaw: float = float(dock_info.get("dock_yaw", 0.0))
		var side_dir: Vector3 = _safe_norm(Vector3(cos(yaw), 0.0, -sin(yaw)), Vector3.RIGHT)
		_spawn_jumping_fish(sp - side_dir * 1.1, side_dir, 2.4, 1.55, phase_off)


func _spawn_jumping_fish(origin: Vector3, dir: Vector3, dist: float, height: float, phase_off: float) -> void:
	var fish: Node3D = TribalProps.build_jumping_fish(0.95)
	fish.position = origin + Vector3(0.0, -0.6, 0.0)
	fish.visible = false
	add_child(fish)
	_jumping_fish.append({
		"node": fish,
		"origin": origin,
		"dir": _safe_norm(dir, Vector3.RIGHT),
		"dist": maxf(0.1, dist),
		"height": maxf(0.1, height),
		"duration": 0.92,
		"timer": 0.0,
		"active": false,
		"cooldown": 0.6 + fmod(phase_off, 2.4),
	})


func _update_living_world(delta: float) -> void:
	# 1. Cauldron hearths: warm flickering embers + rising gentle smoke wisps
	for hi: int in range(_hearths.size()):
		var h: Dictionary = _hearths[hi]
		var ph: float = float(h["phase"])
		var is_on: bool = bool(h["active"])
		var flame: MeshInstance3D = h["flame"] as MeshInstance3D
		var light: OmniLight3D = h["light"] as OmniLight3D
		var base_e: float = float(h["base_energy"])
		if is_instance_valid(flame):
			flame.visible = is_on
			if is_on:
				var fl: float = 1.0 + sin(_time * 13.5 + ph) * 0.14 + cos(_time * 21.0 + ph) * 0.08
				flame.scale = Vector3(1.0, fl, 1.0)
		if is_instance_valid(light):
			if is_on:
				light.light_energy = base_e + sin(_time * 10.5 + ph) * 0.22
			else:
				light.light_energy = 0.18
		var hglow: MeshInstance3D = h.get("hearth_glow", null) as MeshInstance3D
		if hglow != null and is_instance_valid(hglow):
			hglow.visible = is_on
			if is_on:
				var hg_s: float = 0.96 + 0.08 * sin(_time * 4.5 + ph)
				hglow.scale = Vector3(hg_s, 1.0, hg_s)
		var smoke_arr: Array = h["smoke"] as Array
		for sv: Variant in smoke_arr:
			var sm: Dictionary = sv as Dictionary
			var puff: MeshInstance3D = sm["node"] as MeshInstance3D
			var smat: StandardMaterial3D = sm["mat"] as StandardMaterial3D
			if not is_instance_valid(puff) or smat == null:
				continue
			puff.visible = is_on
			if not is_on:
				continue
			var speed: float = 0.24
			var t: float = fmod(float(sm["phase"]) + _time * speed + ph * 0.1, 1.0)
			var sc_h: float = float(sm["scale"])
			var by: float = float(sm["base_y"])
			puff.position = Vector3(
				sin(_time * 1.4 + t * 4.5 + ph) * 0.28 * t * sc_h,
				by + t * 2.4 * sc_h,
				cos(_time * 1.1 + t * 3.8 + ph) * 0.20 * t * sc_h
			)
			var p_sc: float = lerpf(0.65, 1.95, t)
			puff.scale = Vector3.ONE * p_sc
			smat.albedo_color.a = sin(t * PI) * 0.42

	# 2. Swaying tribal banners (proud wave for active/allied, drooping for conquered)
	for vt: Dictionary in _village_torches:
		var t_ph: float = float(vt.get("phase", 0.0))
		var t_fl: MeshInstance3D = vt.get("flame", null) as MeshInstance3D
		if t_fl != null and is_instance_valid(t_fl):
			var tf_y: float = 0.94 + 0.14 * sin(_time * 11.2 + t_ph)
			t_fl.scale = Vector3(1.0, tf_y, 1.0)
		var t_hl: MeshInstance3D = vt.get("halo", null) as MeshInstance3D
		if t_hl != null and is_instance_valid(t_hl):
			var th_s: float = 0.94 + 0.12 * sin(_time * 7.8 + t_ph)
			t_hl.scale = Vector3.ONE * th_s

	for b: Dictionary in _banners:
		var bnode: Node3D = b["node"] as Node3D
		if not is_instance_valid(bnode):
			continue
		var bp: float = float(b["phase"])
		var b_st: String = str(b["status"])
		var sway_amp: float = 0.025 if b_st == "conquered" else (0.075 if b_st == "allied" else 0.055)
		bnode.rotation.y = float(b["base_rot_y"]) + sin(_time * 1.9 + bp) * sway_amp
		bnode.rotation.z = float(b["base_rot_z"]) + sin(_time * 2.7 + bp * 1.3) * (sway_amp * 0.55)

	# 3. Gently bobbing wooden canoes
	for bt: Dictionary in _boats:
		var boat: Node3D = bt["node"] as Node3D
		if not is_instance_valid(boat):
			continue
		var bp2: float = float(bt["phase"])
		var r_amp: float = float(bt["roll_amp"])
		boat.position.y = float(bt["base_y"]) + sin(_time * 1.65 + bp2) * 0.065
		boat.rotation.z = sin(_time * 1.3 + bp2) * r_amp
		boat.rotation.x = cos(_time * 1.15 + bp2 * 0.7) * (r_amp * 0.65)

	# 4. Pulsing dock water ripples
	for dsr: Dictionary in _dock_splash_rings:
		var ring: MeshInstance3D = dsr["node"] as MeshInstance3D
		if not is_instance_valid(ring):
			continue
		var t_r: float = fmod(_time * 0.55 + float(dsr["phase"]), 1.0)
		var r_sc: float = lerpf(0.7, 2.0, t_r)
		ring.scale = Vector3(r_sc, 1.0, r_sc)
		var rmat: StandardMaterial3D = ring.material_override as StandardMaterial3D
		if rmat != null:
			rmat.albedo_color.a = (1.0 - t_r) * 0.52

	# 5. Parabolic leaping fish + splash rings at launch & entry
	for jf: Dictionary in _jumping_fish:
		var fnode: Node3D = jf["node"] as Node3D
		if not is_instance_valid(fnode):
			continue
		if not bool(jf["active"]):
			jf["cooldown"] = float(jf["cooldown"]) - delta
			if float(jf["cooldown"]) <= 0.0:
				jf["active"] = true
				jf["timer"] = 0.0
				fnode.visible = true
				var launch_pt: Vector3 = jf["origin"] as Vector3
				_spawn_splash_ring(Vector3(launch_pt.x, 0.06, launch_pt.z), 1.9)
		else:
			var dur: float = maxf(0.05, float(jf["duration"]))
			jf["timer"] = float(jf["timer"]) + delta
			var u: float = clampf(float(jf["timer"]) / dur, 0.0, 1.0)
			var origin: Vector3 = jf["origin"] as Vector3
			var dir: Vector3 = jf["dir"] as Vector3
			var dist: float = float(jf["dist"])
			var h_max: float = float(jf["height"])
			var arc_y: float = 4.0 * h_max * u * (1.0 - u) - 0.12
			var fp: Vector3 = origin + dir * (dist * u) + Vector3(0.0, arc_y, 0.0)
			fnode.position = fp
			var yaw: float = atan2(dir.x, dir.z)
			var dy_du: float = 4.0 * h_max * (1.0 - 2.0 * u)
			var pitch: float = -atan2(dy_du, maxf(0.01, dist)) * 0.85
			fnode.rotation = Vector3(pitch, yaw, 0.0)
			if u >= 1.0:
				jf["active"] = false
				jf["cooldown"] = randf_range(2.2, 4.4)
				fnode.visible = false
				var land_pt: Vector3 = origin + dir * dist
				_spawn_splash_ring(Vector3(land_pt.x, 0.06, land_pt.z), 2.3)

	# 6. Ephemeral VFX (splash rings, sound waves, swing arcs, totem celebration motes)
	var keep_fx: Array[Dictionary] = []
	for fx: Dictionary in _ephemeral_fx:
		var node: Node3D = fx["node"] as Node3D
		if not is_instance_valid(node):
			continue
		var age: float = float(fx["age"]) + delta
		var max_age: float = maxf(0.01, float(fx["max_age"]))
		if age >= max_age:
			node.queue_free()
			continue
		fx["age"] = age
		var t: float = clampf(age / max_age, 0.0, 1.0)
		var sc: float = lerpf(float(fx["start_scale"]), float(fx["end_scale"]), 1.0 - pow(1.0 - t, 2.0))
		var kind: String = str(fx["kind"])
		if kind == "ring":
			node.scale = Vector3(sc, 1.0, sc)
		else:
			node.scale = Vector3.ONE * sc
		var vel: Vector3 = fx["vel"] as Vector3
		node.position += vel * delta
		var rot_sp: float = float(fx["rot_speed"])
		if rot_sp != 0.0:
			node.rotation.y += rot_sp * delta
		var mat: StandardMaterial3D = fx["mat"] as StandardMaterial3D
		if mat != null:
			mat.albedo_color.a = (1.0 - t) * float(fx["base_alpha"])
		keep_fx.append(fx)
	_ephemeral_fx = keep_fx


func _spawn_splash_ring(world_pos: Vector3, end_scale: float = 2.2) -> void:
	if not is_instance_valid(_vfx_root) or not world_pos.is_finite():
		return
	var col: Color = Color(0.68, 0.96, 1.0, 0.78)
	var ring: MeshInstance3D = TribalProps.build_effect_ring(col, 0.34, 0.46, 0.55)
	ring.position = world_pos
	ring.scale = Vector3(0.45, 1.0, 0.45)
	_vfx_root.add_child(ring)
	_ephemeral_fx.append({
		"node": ring,
		"mat": ring.material_override as StandardMaterial3D,
		"kind": "ring",
		"age": 0.0,
		"max_age": 0.85,
		"start_scale": 0.45,
		"end_scale": end_scale,
		"vel": Vector3(0.0, 0.02, 0.0),
		"rot_speed": 0.0,
		"base_alpha": 0.78,
	})


func _spawn_concert_wave(world_pos: Vector3, big: bool = false) -> void:
	if not is_instance_valid(_vfx_root) or not world_pos.is_finite():
		return
	var palette: Array[Color] = [
		Color(0.32, 0.96, 0.62, 0.82),
		Color(1.0, 0.84, 0.28, 0.82),
		Color(0.36, 0.84, 1.0, 0.82),
		Color(0.98, 0.48, 0.84, 0.82),
	]
	var ring_count: int = 2 if big else 1
	for i: int in range(ring_count):
		var col: Color = palette[randi() % palette.size()]
		var ring: MeshInstance3D = TribalProps.build_effect_ring(col, 0.52, 0.64, 1.35)
		ring.position = world_pos + Vector3(0.0, 0.25 + float(i) * 0.45, 0.0)
		_vfx_root.add_child(ring)
		_ephemeral_fx.append({
			"node": ring,
			"mat": ring.material_override as StandardMaterial3D,
			"kind": "ring",
			"age": 0.0,
			"max_age": 1.15 if big else 0.9,
			"start_scale": 0.65 + float(i) * 0.25,
			"end_scale": 6.4 if big else 4.2,
			"vel": Vector3(0.0, 1.25 + float(i) * 0.45, 0.0),
			"rot_speed": 0.0,
			"base_alpha": 0.82,
		})


func _spawn_swing_arc(actor: Node3D, col: Color) -> void:
	if not is_instance_valid(_vfx_root) or not is_instance_valid(actor):
		return
	var arc: MeshInstance3D = TribalProps.build_swing_arc(col)
	var fwd: Vector3 = Vector3(sin(actor.rotation.y), 0.0, cos(actor.rotation.y))
	arc.position = actor.position + fwd * 0.55 + Vector3(0.0, 0.95, 0.0)
	arc.rotation = Vector3(0.18, actor.rotation.y, 0.36)
	_vfx_root.add_child(arc)
	_ephemeral_fx.append({
		"node": arc,
		"mat": arc.material_override as StandardMaterial3D,
		"kind": "arc",
		"age": 0.0,
		"max_age": 0.26,
		"start_scale": 0.82,
		"end_scale": 1.38,
		"vel": fwd * 0.9,
		"rot_speed": 6.5,
		"base_alpha": 0.92,
	})


func _spawn_totem_upgrade_burst(outcome: String, tribe_color: Color, height_off: float) -> void:
	if not is_instance_valid(_vfx_root) or not is_instance_valid(_totem_root):
		return
	var burst_col: Color = Color(0.38, 1.0, 0.62, 0.9) if outcome == "allied" else Color(1.0, 0.44, 0.28, 0.9)
	var center: Vector3 = _totem_root.position + Vector3(0.0, height_off, 0.0)

	# Expanding celebratory shockwave ring
	var ring: MeshInstance3D = TribalProps.build_effect_ring(burst_col, 0.58, 0.78, 1.6)
	ring.position = center
	_vfx_root.add_child(ring)
	_ephemeral_fx.append({
		"node": ring,
		"mat": ring.material_override as StandardMaterial3D,
		"kind": "ring",
		"age": 0.0,
		"max_age": 1.15,
		"start_scale": 0.6,
		"end_scale": 6.2,
		"vel": Vector3(0.0, 1.2, 0.0),
		"rot_speed": 0.0,
		"base_alpha": 0.90,
	})

	# Rising golden/tribe-colored confetti spark motes
	for i: int in range(10):
		var ang: float = float(i) * TAU / 10.0
		var mote_col: Color = Color(1.0, 0.92, 0.34, 0.95) if (i % 2 == 0) else Color(tribe_color.r, tribe_color.g, tribe_color.b, 0.95)
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = mote_col
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission = Color(mote_col.r, mote_col.g, mote_col.b)
		mat.emission_energy_multiplier = 1.6
		var mote: MeshInstance3D = PartMeshFactory._sphere(0.16, mat)
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mote.position = center + Vector3(cos(ang) * 0.45, 0.0, sin(ang) * 0.45)
		_vfx_root.add_child(mote)
		_ephemeral_fx.append({
			"node": mote,
			"mat": mat,
			"kind": "mote",
			"age": 0.0,
			"max_age": 1.05,
			"start_scale": 1.0,
			"end_scale": 0.15,
			"vel": Vector3(cos(ang) * 2.8, randf_range(2.2, 4.0), sin(ang) * 2.8),
			"rot_speed": 0.0,
			"base_alpha": 0.95,
		})


## A ring in the colour of a tone.
func _spawn_tone_wave(world_pos: Vector3, tone: Color, wide: float) -> void:
	var ring: MeshInstance3D = TribalProps.build_effect_ring(Color(tone, 0.85), 0.52, 0.66, 1.35)
	ring.position = world_pos
	_vfx_root.add_child(ring)
	_ephemeral_fx.append({
		"node": ring, "mat": ring.material_override as StandardMaterial3D, "kind": "ring", "age": 0.0, "max_age": 0.8,
		"start_scale": 0.6, "end_scale": wide, "vel": Vector3(0.0, 1.0, 0.0), "rot_speed": 0.0, "base_alpha": 0.85,
	})


func _spawn_world_text(world_pos: Vector3, text: String, col: Color, font_size: int = 18) -> void:
	if not is_instance_valid(_cam) or not is_instance_valid(_canvas) or not world_pos.is_finite():
		return
	if _cam.is_position_behind(world_pos):
		return
	var screen_pos: Vector2 = GloopHUD.project_to_screen(_cam, world_pos)
	GloopHUD.spawn_floating_text(_canvas, screen_pos, text, col, font_size)


func _set_carry_bundle(entity: Dictionary, kind: String) -> void:
	var prev: String = str(entity.get("carry_kind", ""))
	if prev == kind:
		return
	entity["carry_kind"] = kind
	var csock: Node3D = entity.get("carry_socket", null) as Node3D
	if not is_instance_valid(csock):
		return
	for ch: Node in csock.get_children():
		ch.queue_free()
	if not kind.is_empty():
		csock.add_child(TribalProps.build_food_bundle(kind))


func _complete_gather_delivery(m: Dictionary, drop_pos: Vector3) -> void:
	m["carrying"] = false
	m["gather_trip_timer"] = 0.0
	m["timer"] = 0.0
	_set_carry_bundle(m, "")
	var load_food: int = 5 + (2 if _has_talent("baskets") else 0)
	GameState.add_food(load_food)
	AudioSynth.play_eat()
	_spawn_world_text(drop_pos + Vector3(0.0, 2.0, 0.0), "+%d Nahrung" % load_food, UITheme.ACCENT_AMBER, 17)
	var node: Node3D = m["node"] as Node3D
	if not is_instance_valid(node):
		return
	var fi: int = int(m.get("gather_node_idx", -1))
	if fi >= 0 and fi < _food_nodes.size() and int(_food_nodes[fi].get("loads", 0)) <= 0:
		var next_fi: int = _find_nearest_food_idx(node.position, true)
		if next_fi >= 0:
			_assign_gatherer_to_food(m, next_fi)
			return
	var src: Vector3 = m["gather_source"] as Vector3
	if not src.is_finite():
		return
	m["target"] = src
	m["path"] = _work.route(_nav, node.position, src)
	m["path_idx"] = 0


func _find_nearest_food_kind(pos: Vector3) -> String:
	if _food_nodes.is_empty():
		return "berry"
	var best_kind: String = str(_food_nodes[0].get("kind", "berry"))
	var best_d: float = pos.distance_to(_food_nodes[0]["pos"] as Vector3)
	for f: Dictionary in _food_nodes:
		var d: float = pos.distance_to(f["pos"] as Vector3)
		if d < best_d:
			best_d = d
			best_kind = str(f.get("kind", "berry"))
	return best_kind
