extends Node3D

const GameFeel: Script = preload("res://src/visual/game_feel.gd")
const CivGlobeNav = preload("res://src/stages/civ/civ_globe_nav.gd")
const CivCityPlanner = preload("res://src/stages/civ/civ_city_planner.gd")
const CivDiplomacy = preload("res://src/stages/civ/civ_diplomacy.gd")
const CivVfx = preload("res://src/stages/civ/civ_vfx.gd")
const CityKit = preload("res://src/visual/city_kit.gd")

const GLOBE_RADIUS: float = 10.5
const SUPERWEAPON_UNLOCK_CITIES: int = 3
const DOMAIN_COSTS: Dictionary = {"land": 450, "sea": 550, "air": 750}
const DOMAIN_SPEEDS: Dictionary = {"land": 0.11, "sea": 0.10, "air": 0.16}

# Order panel: id, label, icon, accent
const DOMAINS: Array[Array] = [
	["land", "Land", "leaf", UITheme.ACCENT_GREEN],
	["sea", "See", "planet", UITheme.ACCENT_BLUE],
	["air", "Luft", "wing", UITheme.ACCENT_AMBER],
]
const APPROACHES: Array[Array] = [
	["military", "Militär", "combat", UITheme.ACCENT_RED],
	["economic", "Handel", "gold", UITheme.ACCENT_AMBER],
	["religious", "Religion", "charm", UITheme.ACCENT_GREEN],
]
const POWER_COSTS: Dictionary = {"military": 2600, "economic": 3600, "religious": 3000}
const CITY_STATE_KEYS: Array[String] = ["hp", "trade", "convert", "relation", "diplomacy_status", "raid_timer", "gifts", "ally_time"]
# id, label, icon, effect, accent
const SUPERPOWERS: Array[Array] = [
	["military", "Orbital-Schlag", "laser", "260 Schaden · 2600 LM", UITheme.ACCENT_RED],
	["economic", "Welt-Übernahme", "star", "+18 % Handel · 3600 LM", UITheme.ACCENT_AMBER],
	["religious", "Fanatische Welle", "sing", "+20 % Glaube · 3000 LM", UITheme.ACCENT_GREEN],
]
const REST_GEL: Color = Color(0.20, 0.56, 0.62)
const INK_TEXT: Color = Color(0.02, 0.09, 0.11)

var _nav: CivGlobeNav = CivGlobeNav.new()
var _vfx: CivVfx = CivVfx.new()

var _replay: TownReplay = null
var _town_news: Array[Dictionary] = [] # How others won the own capital, oldest first.
var _town_mark: Node3D = null
var _town_wait: float = 0.0 # Seconds until the server is asked again, below zero once it has answered.
var _cam: Camera3D
var _orbit_yaw: float = 0.22
var _orbit_pitch: float = 0.24
var _orbit_dist: float = 20.5
## The own hall is the landmark of the city and stands above all other roofs.
const HALL_SCALE: float = 0.52
var _globe_root: Node3D
var _clouds_mesh: MeshInstance3D = null
var _selection_ring: MeshInstance3D
var _selection_ring_base_scale: float = 1.0

var _selected_city_idx: int = 0
var _selected_geyser_idx: int = -1
var _selected_domain: String = "land"
var _selected_approach: String = "military"
var _launch_plan: Dictionary = {}
var _launch_plan_key: String = ""

var _cities: Array[Dictionary] = []
var _geysers: Array[Dictionary] = []
var _sun_dir: Vector3 = Vector3.UP
const UNIT_SIZE: float = 1.45
var _vehicles: Array[Dictionary] = []
var _ambient_airships: Array[Dictionary] = []
var _ambient_time: float = 0.0
var _popup_accum: float = 0.0

var _military_score: int = 0
var _economic_score: int = 0
var _religious_score: int = 0
var _laws: Array[String] = []
var _income_accum: float = 0.0
var _diplo_accum: float = 0.0
var _border_raid_timer: float = 40.0
var _last_income_per_sec: float = 0.0

# Superweapon cooldowns
var _cd_orbital: float = 0.0
var _cd_buyout: float = 0.0
var _cd_wave: float = 0.0

# Planet Unification -> Space cinematic transition state
var _transitioning_to_space: bool = false
var _run_closed: bool = false
var _shake: float = 0.0
var _status_ms: int = 0
var _transition_t: float = 0.0
var _launch_ship: Node3D = null
var _unification_announced: bool = false

# HUD references
var _hud_canvas: CanvasLayer = null
var _root_margin: MarginContainer
var _top_margin: MarginContainer = null
var _money_chip: Dictionary = {}
var _income_chip: Dictionary = {}
var _cities_chip: Dictionary = {}
var _info_pill: PanelContainer = null
var _top_bar_box: BoxContainer = null
var _city_info_lbl: Label
var _info_badge: PanelContainer = null
var _info_badge_lbl: Label = null
var _info_meters: Array[Dictionary] = []
var _last_card_key: String = ""
var _status_lbl: Label
var _plan_orb: Button = null
var _diplo_orb: Button = null
var _veh_ed_orb: Button = null
var _bld_ed_orb: Button = null
var _space_orb: Button = null
var _top_orbs: Array[Button] = []
var _radar_wrap: MarginContainer = null
var _radar: GloopHUD.RadarMinimap = null
var _dock_wrap: MarginContainer = null
var _command_panel: PanelContainer = null
var _order_box: VBoxContainer = null
var _power_box: VBoxContainer = null
var _powers_open: bool = false
var _domain_btns: Dictionary = {}
var _approach_btns: Dictionary = {}
var _action_btn: Button = null
var _action_icon: TextureRect = null
var _action_title_lbl: Label = null
var _action_sub_lbl: Label = null
var _last_action_key: String = ""
var _power_toggle: Button = null
var _power_state_lbls: Dictionary = {}
var _power_btns: Dictionary = {}
var _last_is_narrow: bool = false
var _last_space_label: String = ""
var _last_cities_chip_txt: String = ""
var _last_civ_ch_tip: String = ""
var _last_income_tip: String = ""
var _last_ur_income_mult: float = 1.0

# Modal overlays
var _modal_layer: CanvasLayer
var _planner_overlay: Control = null
var _planner_card: PanelContainer = null
var _planner_grid: GridContainer = null
var _planner_hall_pill: PanelContainer = null
var _planner_city_idx: int = 0
var _planner_selected_slot: int = 0
var _planner_slot_btns: Array[Button] = []
var _planner_title_lbl: Label = null
var _planner_stats_lbl: Label = null
var _planner_metrics_flow: HFlowContainer = null
var _planner_metric_lbls: Dictionary = {}
var _planner_synergy_lbl: Label = null
var _diplo_overlay: Control = null
var _diplo_card: PanelContainer = null
var _diplo_scroll: ScrollContainer = null
var _diplo_list_box: VBoxContainer = null
var _council_overlay: Control = null
var _council_card: PanelContainer = null
var _council_info_lbl: Label = null
var _council_option_btns: Array[Button] = []
var _transition_banner_wrap: CenterContainer = null
var _transition_banner: PanelContainer = null


static func _sanitize_finite(val: Variant, fallback: float = 0.0) -> float:
	if typeof(val) != TYPE_INT and typeof(val) != TYPE_FLOAT:
		return fallback
	var num: float = float(val)
	if not is_finite(num):
		return fallback
	return num


static func _safe_normalized(v: Vector3, fallback: Vector3 = Vector3.UP) -> Vector3:
	if not v.is_finite():
		return fallback
	var len_sq: float = v.length_squared()
	if not is_finite(len_sq) or len_sq <= 1e-8:
		return fallback
	return v / sqrt(len_sq)


static func _domain_label(domain: String) -> String:
	match domain:
		"land":
			return "Land"
		"sea":
			return "See"
		"air":
			return "Luft"
		_:
			return domain.capitalize()


static func _owner_label(owner_str: String) -> String:
	match owner_str:
		"player":
			return "Spieler"
		"rival":
			return "Rivale"
		_:
			return "Neutral"


static func _turret_label(count: int) -> String:
	return "1 Turm" if count == 1 else "%d Türme" % maxi(0, count)


static func compute_city_income(factories: int, geysers: int, happiness: float, trait_mult: float = 1.0) -> float:
	var safe_factories: int = maxi(0, factories)
	var safe_geysers: int = maxi(0, geysers)
	var safe_happiness: float = clampf(_sanitize_finite(happiness, 0.5), 0.0, 1.0)
	var safe_trait_mult: float = maxf(0.0, _sanitize_finite(trait_mult, 1.0))
	var base: float = 12.0 + float(safe_factories) * 28.0 + float(safe_geysers) * 35.0
	var happy_factor: float = clampf(0.5 + safe_happiness * 0.8, 0.5, 1.5)
	var total: float = base * happy_factor * safe_trait_mult
	return total if (is_finite(total) and total >= 0.0) else 0.0


static func compute_civ_trait(mil: int, eco: int, rel: int) -> int:
	if mil >= eco and mil >= rel and mil > 0:
		return GameState.TraitColor.RED
	if eco >= mil and eco >= rel and eco > 0:
		return GameState.TraitColor.BLUE
	if rel > 0:
		return GameState.TraitColor.GREEN
	return GameState.TraitColor.BLUE


func _ready() -> void:
	GameState.current_stage = GameState.Stage.CIV
	TouchInput.set_gameplay_capture(true)
	TouchInput.pinch_zoom.connect(_on_pinch)
	TouchInput.orbit_drag.connect(_on_orbit)
	TouchInput.world_tap.connect(_on_world_tap)
	_build_planet()
	_spawn_cities_and_geysers()
	var avoid_normals: Array[Vector3] = []
	for c_av: Dictionary in _cities:
		avoid_normals.append(c_av["normal"] as Vector3)
	for g_av: Dictionary in _geysers:
		avoid_normals.append(g_av["normal"] as Vector3)
	CivGlobeNav.decorate_continents(_globe_root, avoid_normals)
	_light_towns()
	_spawn_ambient_airships()
	_recompute_all_city_stats()
	_build_ui()
	_restore_run()
	add_to_group("stage_run")
	_update_selection_ring()
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_on_layout_changed(LayoutManager.get_layout_info())
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and swm.has_signal("world_event_received"):
		var ev_cb: Callable = Callable(self, "_on_world_event_received")
		if not swm.is_connected("world_event_received", ev_cb):
			swm.connect("world_event_received", ev_cb)
	_update_camera()


## Everything the player has built up in this phase, as plain values.
func store_run() -> void:
	if _run_closed or _cities.is_empty():
		return
	var cities: Array = []
	for c: Dictionary in _cities:
		var entry: Dictionary = {"owner": str(c["owner"]), "slots": (c["slots"] as Array).duplicate()}
		for key: String in CITY_STATE_KEYS:
			entry[key] = c[key]
		if not str(c["player_id"]).is_empty():
			entry["guest"] = {"id": c["player_id"], "by": c["owner_handle"], "name": c["name"], "style": c["style"], "hall": c["guest_hall"], "slots": entry["slots"]}
			entry["course"] = (c["course"] as Array).duplicate(true)
		cities.append(entry)
	var vents: Array = []
	for g: Dictionary in _geysers:
		vents.append({"owner": str(g["owner"]), "hp": float(g["hp"])})
	# Orders still on their way are paid back when the phase is built again.
	var refund: int = 0
	for v: Dictionary in _vehicles:
		if str(v.get("faction", "")) == "player":
			refund += maxi(0, int(v.get("paid", _unit_cost(str(v.get("domain", ""))))))
	GameState.set_stage_run(GameState.Stage.CIV, {
		"cities": cities,
		"vents": vents,
		"scores": [_military_score, _economic_score, _religious_score],
		"cooldowns": [_cd_orbital, _cd_buyout, _cd_wave],
		"councils": _laws.duplicate(),
		"refund": refund,
	})


func _restore_run() -> void:
	var run: Dictionary = GameState.get_stage_run(GameState.Stage.CIV)
	if run.is_empty():
		return
	var saved_hps: Dictionary = {}
	var cities: Variant = run.get("cities", [])
	if cities is Array:
		for i: int in range(mini((cities as Array).size(), _cities.size())):
			var sv: Variant = (cities as Array)[i]
			if not (sv is Dictionary):
				continue
			var saved: Dictionary = sv as Dictionary
			var c: Dictionary = _cities[i]
			var guest: Dictionary = TownRules.clean_guest(saved.get("guest"))
			if i > 0 and not guest.is_empty():
				_settle_guest(c, guest)
				c["course"] = TownRules.clean_steps(saved.get("course"))
			var slots: Array = c["slots"] as Array
			var saved_slots: Variant = saved.get("slots", [])
			if saved_slots is Array:
				for si: int in range(mini(slots.size(), (saved_slots as Array).size())):
					var kind: String = str((saved_slots as Array)[si])
					if kind == "empty" or CivCityPlanner.BUILDING_COSTS.has(kind):
						slots[si] = kind
			if i > 0 and str(saved.get("owner", "")) == "player":
				c["owner"] = "player"
				_paint_city(c)
			else:
				CivCityPlanner.rebuild_city_slot_meshes(c)
			var plain: Dictionary = {}
			for key: String in CITY_STATE_KEYS:
				if saved.has(key):
					plain[key] = saved[key]
			GameState.merge_run(c, plain)
			c["gifts"] = maxi(0, int(c.get("gifts", 0)))
			c["ally_time"] = maxf(0.0, _sanitize_finite(c.get("ally_time", 0.0), 0.0))
			c["trade"] = clampf(_sanitize_finite(c.get("trade", 0.0), 0.0), 0.0, 100.0)
			c["convert"] = clampf(_sanitize_finite(c.get("convert", 0.0), 0.0), 0.0, 100.0)
			c["relation"] = clampf(_sanitize_finite(c.get("relation", 0.0), 0.0), -100.0, 100.0)
			if saved.has("hp"):
				saved_hps[i] = saved["hp"]
	var vents: Variant = run.get("vents", [])
	if vents is Array:
		for gi: int in range(mini((vents as Array).size(), _geysers.size())):
			var gv: Variant = (vents as Array)[gi]
			if gv is Dictionary:
				var g: Dictionary = _geysers[gi]
				g["hp"] = clampf(float((gv as Dictionary).get("hp", g["hp"])), 1.0, float(g["max_hp"]))
				if str((gv as Dictionary).get("owner", "")) == "player":
					g["owner"] = "player"
					_paint_geyser(g)
	var scores: Variant = run.get("scores", [])
	if scores is Array and (scores as Array).size() == 3:
		_military_score = maxi(0, int((scores as Array)[0]))
		_economic_score = maxi(0, int((scores as Array)[1]))
		_religious_score = maxi(0, int((scores as Array)[2]))
	var cds: Variant = run.get("cooldowns", [])
	if cds is Array and (cds as Array).size() == 3:
		_cd_orbital = clampf(float((cds as Array)[0]), 0.0, 90.0)
		_cd_buyout = clampf(float((cds as Array)[1]), 0.0, 90.0)
		_cd_wave = clampf(float((cds as Array)[2]), 0.0, 90.0)
	_laws.clear()
	var has_councils: bool = run.has("councils")
	if has_councils:
		var saved_councils: Variant = run.get("councils", [])
		if saved_councils is Array:
			for cv: Variant in (saved_councils as Array):
				var lid: String = str(cv)
				if CivRules.LAWS.has(lid) and not _laws.has(lid) and _laws.size() < CivRules.COUNCILS:
					_laws.append(lid)
	else:
		# Saves without "councils" predate world councils; grant the first law of each owed pair.
		var owed: int = mini(_won_cities(), CivRules.COUNCILS)
		for ci_law: int in range(owed):
			if ci_law < CivRules.LAW_PAIRS.size() and not CivRules.LAW_PAIRS[ci_law].is_empty():
				_laws.append(str(CivRules.LAW_PAIRS[ci_law][0]))
	var refund: int = clampi(int(run.get("refund", 0)), 0, 20000)
	if refund > 0:
		GameState.add_sporebucks(refund)
	run["refund"] = 0
	GameState.set_stage_run(GameState.Stage.CIV, run)
	# Align each city's hp with the scale it was saved in before fortifying and rescaling walls.
	var won: int = _won_cities()
	var diff_hp: float = _difficulty_health_mult()
	for i: int in range(_cities.size()):
		var c: Dictionary = _cities[i]
		var slots_v: Variant = c.get("slots", [])
		var slots: Array = slots_v as Array if slots_v is Array else []
		var st_base: Dictionary = CivCityPlanner.compute_city_stats(slots, 0, 1.0, Callable())
		var base_max: float = maxf(1.0, _sanitize_finite(st_base.get("max_hp", 140.0), 140.0))
		var is_p: bool = (str(c.get("owner", "")) == "player")
		var pre_max: float = base_max
		if has_councils:
			pre_max = base_max * (1.4 if _has_law("walls") else 1.0) if is_p else base_max * CivRules.wall_factor(won) * diff_hp
		c["max_hp"] = pre_max
		if saved_hps.has(i):
			c["hp"] = clampf(_sanitize_finite(saved_hps[i], pre_max), 0.0, pre_max)
		else:
			c["hp"] = pre_max
	_unification_announced = _count_player_cities() >= _cities.size()
	_fortify_rival_cities()
	_recompute_all_city_stats()


func _exit_tree() -> void:
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and swm.has_signal("world_event_received"):
		var ev_cb: Callable = Callable(self, "_on_world_event_received")
		if swm.is_connected("world_event_received", ev_cb):
			swm.disconnect("world_event_received", ev_cb)
	TouchInput.set_hud_exclusion_rects([])
	TouchInput.set_joystick_bottom_clearance(0.0)
	TouchInput.set_gameplay_capture(false)
	_vfx.clear()
	_clouds_mesh = null


func _build_planet() -> void:
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.04, 0.09)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.35
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.64, 0.88)
	env.ambient_light_energy = 0.48
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.14
	env.adjustment_brightness = 0.97
	LookKit.apply_environment(env, "globe")
	env_node.environment = env
	add_child(env_node)

	# Deep-space cosmic nebula sky dome behind the starfield
	var sky_dome: MeshInstance3D = MeshInstance3D.new()
	sky_dome.name = "NebulaSkyDome"
	var sky_sph: SphereMesh = SphereMesh.new()
	sky_sph.radius = 95.0
	sky_sph.height = 190.0
	sky_sph.radial_segments = 48
	sky_sph.rings = 24
	sky_dome.mesh = sky_sph
	sky_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky_dome.material_override = LookKit.make_starfield_material(1.0)
	add_child(sky_dome)

	_cam = Camera3D.new()
	add_child(_cam)
	_update_camera()

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-24.0, 48.0, 0.0)
	sun.light_color = Color(1.0, 0.96, 0.90)
	LookKit.apply_sun(sun, "globe")
	add_child(sun)
	_sun_dir = sun.basis.z

	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(8.0, -96.0, 0.0)
	fill.light_color = Color(0.42, 0.66, 0.98)
	fill.light_energy = 0.34
	add_child(fill)

	# Moonlight from behind, so the night side stays blue and dark but the land can be read.
	var moon: DirectionalLight3D = DirectionalLight3D.new()
	moon.name = "Moonlight"
	moon.rotation_degrees = Vector3(-10.0, 218.0, 0.0)
	moon.light_color = Color(0.60, 0.74, 1.0)
	moon.light_energy = 0.48
	moon.light_specular = 0.15
	add_child(moon)

	_globe_root = Node3D.new()
	add_child(_globe_root)
	CivGlobeNav.build_planet_visuals(_globe_root)

	_clouds_mesh = _globe_root.get_node_or_null("PlanetClouds") as MeshInstance3D
	if _clouds_mesh != null:
		(_clouds_mesh.material_override as ShaderMaterial).set_shader_parameter("open_middle", 0.85)

	# Replace atmosphere shell with a smooth high-subdivision Fresnel limb glow
	var atmo: MeshInstance3D = _globe_root.get_node_or_null("AtmosphereHalo") as MeshInstance3D
	if atmo != null:
		var asph: SphereMesh = SphereMesh.new()
		asph.radius = GLOBE_RADIUS + 0.92
		asph.height = (GLOBE_RADIUS + 0.92) * 2.0
		asph.radial_segments = 64
		asph.rings = 32
		atmo.mesh = asph
		atmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var atmo_mat: ShaderMaterial = ShaderMaterial.new()
		atmo_mat.shader = load("res://src/shaders/planet_atmosphere.gdshader")
		atmo_mat.set_shader_parameter("atmosphere_color", Color(0.28, 0.78, 1.0, 0.88))
		atmo_mat.set_shader_parameter("intensity", 0.72)
		atmo_mat.set_shader_parameter("body_share", GLOBE_RADIUS / (GLOBE_RADIUS + 0.92))
		atmo_mat.set_shader_parameter("power", 3.2)
		atmo.material_override = atmo_mat

	var ring_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(UITheme.ACCENT_AMBER, 0.22, 0.08, UITheme.ACCENT_AMBER)
	ring_mat.emission_energy_multiplier = 0.70
	var ring_torus: TorusMesh = TorusMesh.new()
	ring_torus.inner_radius = 1.30
	ring_torus.outer_radius = 1.35
	ring_torus.rings = 40
	ring_torus.ring_segments = 16
	_selection_ring = MeshInstance3D.new()
	_selection_ring.name = "SelectionHaloRing"
	_selection_ring.mesh = ring_torus
	_selection_ring.material_override = ring_mat
	_selection_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_globe_root.add_child(_selection_ring)


func _light_towns() -> void:
	var land: MeshInstance3D = _globe_root.get_node_or_null("ContinentTerrain") as MeshInstance3D
	var mat: ShaderMaterial = land.material_override as ShaderMaterial if land != null else null
	if mat == null:
		return
	var towns: PackedVector4Array = PackedVector4Array()
	for city: Dictionary in _cities:
		var at: Vector3 = city["normal"] as Vector3
		towns.append(Vector4(at.x, at.y, at.z, 0.42))
	towns.resize(8)
	mat.set_shader_parameter("towns", towns)
	mat.set_shader_parameter("to_sun", _sun_dir)


func _spawn_cities_and_geysers() -> void:
	# 1 Player Capital + 6 Rival Nations = 7 cities across 3 landmasses + ocean channels
	var city_dirs: Array[Vector3] = [
		Vector3(0.0, 0.16, 1.0),
		Vector3(0.54, 0.24, 0.80),
		Vector3(-0.56, 0.18, 0.80),
		Vector3(0.45, -0.34, -0.82),
		Vector3(-0.32, -0.28, -0.90),
		Vector3(0.06, 0.92, -0.38),
		Vector3(-0.18, -0.92, 0.34),
	]
	var city_names: Array[String] = [
		"Gloopopolis",
		"Eisengrad",
		"Goldhafen",
		"Sternenlicht",
		"Küstentor",
		"Nordwacht",
		"Südwall",
	]
	var styles: Array[String] = [
		"player",
		"military",
		"economic",
		"religious",
		"military",
		"religious",
		"economic",
	]
	var trait_b: Dictionary = GameState.get_consequence_passive_bonuses()
	var diplo_bonus: float = float(trait_b.get("diplomacy_bonus", 0.0))
	for i: int in range(city_dirs.size()):
		var n: Vector3 = CivGlobeNav.find_nearest_land_point(city_dirs[i].normalized())
		var surf_r: float = CivGlobeNav.surface_radius_at(n)
		var city_node: Node3D = Node3D.new()
		city_node.position = n * surf_r
		_orient_to_normal(city_node, n)
		_globe_root.add_child(city_node)

		var is_player: bool = (i == 0)
		var city_name: String = city_names[i]
		var city_style: String = styles[i]
		var col: Color = _faction_color(is_player, city_style)
		var ground: MeshInstance3D = CityKit.make_ground(col)
		city_node.add_child(ground)
		var homes: MeshInstance3D = CityKit.make_homes(col)
		city_node.add_child(homes)

		# Raised hall square; the thin collars around it are the only faction rings.
		var plaza_mesh: CylinderMesh = CylinderMesh.new()
		plaza_mesh.top_radius = 0.50
		plaza_mesh.bottom_radius = 0.56
		plaza_mesh.height = 0.10
		plaza_mesh.radial_segments = 32
		var plaza_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.62, 0.60, 0.54), 0.82, 0.0)
		plaza_mat.emission_enabled = false
		var stone_plaza: MeshInstance3D = MeshInstance3D.new()
		stone_plaza.name = "CityStonePlaza"
		stone_plaza.mesh = plaza_mesh
		stone_plaza.material_override = plaza_mat
		stone_plaza.position.y = CityKit.GROUND_TOP + 0.02
		city_node.add_child(stone_plaza)

		var faction_mat: StandardMaterial3D = _make_city_faction_mat(col)
		var base_dome: MeshInstance3D = _make_collar("CityWallRim", 0.545, 0.575, faction_mat)
		base_dome.position.y = CityKit.GROUND_TOP + 0.015
		city_node.add_child(base_dome)
		var inner_ring: MeshInstance3D = _make_collar("CityInnerRing", 0.425, 0.445, faction_mat)
		inner_ring.position.y = CityKit.GROUND_TOP + 0.07
		city_node.add_child(inner_ring)

		var hall_holder: Node3D = Node3D.new()
		hall_holder.position.y = CityKit.GROUND_TOP + 0.07
		city_node.add_child(hall_holder)
		_populate_city_hall(hall_holder, is_player, city_style)

		var slot_ring: Node3D = Node3D.new()
		city_node.add_child(slot_ring)

		var dip: Dictionary = CivDiplomacy.init_relation(city_style, diplo_bonus)
		var slots: Array[String] = CivCityPlanner.make_default_slots(is_player)
		var city_dict: Dictionary = {
			"index": i,
			"name": city_name,
			"owner_handle": "",
			"player_id": "", # Set when this is the city of another player.
			"guest_hall": {},
			"course": [],
			"normal": n,
			"node": city_node,
			"accent": col,
			"ground_mesh": ground,
			"homes_mesh": homes,
			"base_mesh": base_dome,
			"inner_ring_mesh": inner_ring,
			"hall_holder": hall_holder,
			"slot_ring_node": slot_ring,
			"owner": "player" if is_player else "rival",
			"style": city_style,
			"hp": 155.0 if is_player else 140.0,
			"max_hp": 155.0 if is_player else 140.0,
			"trade": 0.0,
			"convert": 0.0,
			"slots": slots,
			"houses": 1,
			"factories": 1,
			"entertainment": 1,
			"turrets": 1,
			"happiness": 0.8,
			"income_per_sec": 40.0,
			"synergy_text": "",
			"relation": 100.0 if is_player else float(dip["relation"]),
			"diplomacy_status": "captured" if is_player else str(dip["diplomacy_status"]),
			"raid_timer": float(dip["raid_timer"]),
			"gifts": 0,
			"ally_time": 0.0,
			"last_hit": CivRules.REPAIR_DELAY,
		}
		CivCityPlanner.rebuild_city_slot_meshes(city_dict)
		_cities.append(city_dict)

	# 6 Spice Geysers placed on land around the globe (contestable in capture battles)
	var geyser_dirs: Array[Vector3] = [
		Vector3(0.24, 0.04, 0.97),
		Vector3(-0.28, 0.36, 0.89),
		Vector3(0.80, 0.12, 0.58),
		Vector3(0.10, -0.45, -0.88),
		Vector3(-0.52, -0.15, -0.84),
		Vector3(0.28, 0.84, -0.46),
	]
	for gi: int in range(geyser_dirs.size()):
		var gn: Vector3 = CivGlobeNav.find_nearest_land_point(geyser_dirs[gi].normalized())
		var g_owner: String = "player" if gi == 0 else ("rival" if gi >= 4 else "neutral")
		var g_col: Color = _geyser_color(g_owner)
		var g_node: Node3D = Node3D.new()
		g_node.position = gn * CivGlobeNav.surface_radius_at(gn)
		_orient_to_normal(g_node, gn)
		_globe_root.add_child(g_node)

		var g_model: MeshInstance3D = CityKit.make_vent()
		g_node.add_child(g_model)

		var plume: MeshInstance3D = CityKit.make_droplet(0.10, _make_steam_mat(1.1))
		plume.position = CityKit.VENT_MOUTH
		g_node.add_child(plume)

		var steam_mat: StandardMaterial3D = _make_steam_mat(0.7)
		var steam_motes: Array[Dictionary] = []
		for mi: int in range(6):
			var mote: MeshInstance3D = CityKit.make_droplet(0.05, steam_mat)
			g_node.add_child(mote)
			steam_motes.append({
				"mesh": mote,
				"phase": float(mi) / 6.0,
				"speed": 0.30 + 0.05 * float(mi % 3),
				"drift_ang": float(mi) * TAU / 6.0,
				"drift_rad": 0.10 + 0.06 * float(mi % 2),
				"max_h": 0.95 + 0.25 * float(mi % 3),
				"base_s": 0.055 + 0.018 * float(mi % 3),
			})

		var owner_ring: MeshInstance3D = _make_collar("GeyserOwnerRing", 0.545, 0.585, _make_city_faction_mat(g_col))
		owner_ring.position.y = 0.05
		g_node.add_child(owner_ring)
		var aura_ring: MeshInstance3D = _make_collar("GeyserAuraHalo", 0.60, 0.70, _make_geyser_aura_mat(g_col))
		aura_ring.position.y = 0.05
		g_node.add_child(aura_ring)

		_geysers.append({
			"index": gi,
			"name": "Glimmersalz-Schlot %d" % (gi + 1),
			"normal": gn,
			"node": g_node,
			"owner_ring": owner_ring,
			"aura_ring": aura_ring,
			"plume_mesh": plume,
			"steam_motes": steam_motes,
			"owner": g_owner,
			"hp": 80.0 if g_owner == "rival" else 55.0,
			"max_hp": 80.0 if g_owner == "rival" else 55.0,
		})


func _populate_city_hall(holder: Node3D, is_player: bool, style: String = "player") -> void:
	for ch: Node in holder.get_children():
		ch.queue_free()
	if is_player:
		var custom_hall: Node3D = MachineKit.baked(PartMeshFactory.build_creature_actor(GameState.building_dna), str(GameState.building_dna))
		custom_hall.scale = Vector3.ONE * HALL_SCALE
		holder.add_child(custom_hall)
	else:
		holder.add_child(CityKit.make_hall(_faction_color(false, style)))


func _make_collar(node_name: String, inner: float, outer: float, mat: Material) -> MeshInstance3D:
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = inner
	torus.outer_radius = outer
	torus.rings = 40
	torus.ring_segments = 8
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = torus
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Opaque amber vapour; transparent motes would sort behind the cloud shell.
func _make_steam_mat(glow: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.92, 0.56, 0.20), 0.45, 0.0, Color(1.0, 0.58, 0.18))
	mat.emission_energy_multiplier = glow
	return mat


func _make_city_faction_mat(col: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = PartMeshFactory.make_solid_material(col, 0.42, 0.12, col)
	mat.rim_enabled = true
	mat.rim = 0.35
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 0.18
	return mat


func _make_geyser_aura_mat(col: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 0.16)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _faction_color(is_player: bool, style: String) -> Color:
	if is_player:
		return Color(0.24, 0.90, 0.82)
	if style == "military":
		return Color(0.95, 0.35, 0.32)
	if style == "economic":
		return Color(0.32, 0.68, 0.98)
	return Color(0.38, 0.90, 0.48)


func _geyser_color(owner_str: String) -> Color:
	if owner_str == "player":
		return Color(0.24, 0.92, 0.82)
	if owner_str == "rival":
		return Color(0.96, 0.34, 0.28)
	return Color(1.0, 0.62, 0.16)


func _orient_to_normal(node: Node3D, n: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var up: Vector3 = _safe_normalized(n, Vector3.UP)
	var ref: Vector3 = Vector3.RIGHT if absf(up.dot(Vector3.UP)) > 0.92 else Vector3.UP
	var x_ax: Vector3 = _safe_normalized(ref.cross(up), Vector3.RIGHT)
	var z_ax: Vector3 = _safe_normalized(x_ax.cross(up), Vector3.BACK)
	node.basis = Basis(x_ax, up, z_ax)


func _orient_vehicle(node: Node3D, up_n: Vector3, fwd: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var up: Vector3 = _safe_normalized(up_n, Vector3.UP)
	if not fwd.is_finite() or fwd.length_squared() < 1e-4:
		_orient_to_normal(node, up)
		return
	var f: Vector3 = _safe_normalized(fwd, Vector3.FORWARD)
	if absf(f.dot(up)) > 0.98:
		_orient_to_normal(node, up)
		return
	var right: Vector3 = _safe_normalized(up.cross(f), Vector3.RIGHT)
	var z_ax: Vector3 = _safe_normalized(right.cross(up), Vector3.BACK)
	node.basis = Basis(right, up, z_ax)


func _orient_forward_neg_z(node: Node3D, up_n: Vector3, fwd: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var up: Vector3 = _safe_normalized(up_n, Vector3.UP)
	if not fwd.is_finite() or fwd.length_squared() < 1e-4:
		_orient_to_normal(node, up)
		return
	var f: Vector3 = _safe_normalized(fwd, Vector3.FORWARD)
	if absf(f.dot(up)) > 0.98:
		_orient_to_normal(node, up)
		return
	var z_ax: Vector3 = -f
	var right: Vector3 = _safe_normalized(up.cross(z_ax), Vector3.RIGHT)
	z_ax = _safe_normalized(right.cross(up), Vector3.BACK)
	node.basis = Basis(right, up, z_ax)


func _spawn_ambient_airships() -> void:
	if _globe_root == null or _cities.size() < 2:
		return
	var fleet_root: Node3D = Node3D.new()
	fleet_root.name = "AmbientAirships"
	_globe_root.add_child(fleet_root)

	var routes: Array[Array] = [
		[0, 1],
		[1, 3],
		[3, 4],
		[2, 5],
		[4, 6],
	]
	var glow_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.32, 0.92, 1.0, 0.85), 0.1, 0.0, Color(0.28, 0.90, 1.0))
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.emission_energy_multiplier = 1.4

	for ri: int in range(routes.size()):
		var pair: Array = routes[ri]
		var idx_a: int = int(pair[0]) % _cities.size()
		var idx_b: int = int(pair[1]) % _cities.size()
		var from_n: Vector3 = _cities[idx_a]["normal"] as Vector3
		var to_n: Vector3 = _cities[idx_b]["normal"] as Vector3

		var ship_wrap: Node3D = Node3D.new()
		var model: Node3D = AssetLib.spawn_model("civ_airship", 0.26)
		if model != null:
			ship_wrap.add_child(model)
		else:
			var hull: MeshInstance3D = PartMeshFactory._box(Vector3(0.23, 0.13, 0.50), PartMeshFactory.make_solid_material(Color(0.92, 0.95, 0.98), 0.25, 0.25))
			ship_wrap.add_child(hull)

		# Subtle cyan thruster glow positioned behind the -Z nose
		var thruster: MeshInstance3D = PartMeshFactory._sphere(0.05, glow_mat)
		thruster.position = Vector3(0.0, 0.01, 0.30)
		ship_wrap.add_child(thruster)

		fleet_root.add_child(ship_wrap)
		_ambient_airships.append({
			"node": ship_wrap,
			"from_idx": idx_a,
			"to_idx": idx_b,
			"from_n": from_n,
			"to_n": to_n,
			"t": fmod(float(ri) * 0.23, 0.92),
			"speed": 0.068 + 0.014 * float(ri % 3),
			"base_alt": 2.15 + 0.24 * float(ri % 3),
			"arc_boost": 0.85 + 0.22 * float((ri + 1) % 3),
			"bob_phase": float(ri) * 1.35,
			"bob_amp": 0.14,
		})

	# Single-draw-call 3D dotted spherical trade/flight route arcs
	const BEADS_PER_ROUTE: int = 14
	var arc_mm: MultiMesh = MultiMesh.new()
	arc_mm.transform_format = MultiMesh.TRANSFORM_3D
	arc_mm.instance_count = routes.size() * BEADS_PER_ROUTE
	var bead_mesh: SphereMesh = SphereMesh.new()
	bead_mesh.radius = 0.040
	bead_mesh.height = 0.080
	bead_mesh.radial_segments = 10
	bead_mesh.rings = 6
	var bead_mat: StandardMaterial3D = StandardMaterial3D.new()
	bead_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bead_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bead_mat.albedo_color = Color(0.42, 0.92, 1.0, 0.48)
	bead_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	bead_mesh.material = bead_mat
	arc_mm.mesh = bead_mesh

	for ri_arc: int in range(routes.size()):
		var pair_arc: Array = routes[ri_arc]
		var ia: int = int(pair_arc[0]) % _cities.size()
		var ib: int = int(pair_arc[1]) % _cities.size()
		var fn_arc: Vector3 = _cities[ia]["normal"] as Vector3
		var tn_arc: Vector3 = _cities[ib]["normal"] as Vector3
		var b_alt: float = 2.15 + 0.24 * float(ri_arc % 3)
		var a_boost: float = 0.85 + 0.22 * float((ri_arc + 1) % 3)
		for bi: int in range(BEADS_PER_ROUTE):
			var t_arc: float = float(bi + 1) / 15.0
			var cur_n_arc: Vector3 = _safe_normalized(fn_arc.slerp(tn_arc, t_arc), fn_arc)
			var alt_arc: float = CivGlobeNav.GLOBE_RADIUS + b_alt + sin(t_arc * PI) * a_boost
			var s_arc: float = 0.55 + 0.55 * sin(t_arc * PI)
			arc_mm.set_instance_transform(
				ri_arc * BEADS_PER_ROUTE + bi,
				Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s_arc), cur_n_arc * alt_arc)
			)

	var arc_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	arc_mmi.name = "CivRouteArcs"
	arc_mmi.multimesh = arc_mm
	arc_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_globe_root.add_child(arc_mmi)


func _update_ambient_airships(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _cities.is_empty():
		return
	var city_count: int = _cities.size()
	for ship: Dictionary in _ambient_airships:
		var node: Node3D = ship.get("node") as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var speed: float = maxf(0.0, _sanitize_finite(ship.get("speed", 0.07), 0.07))
		var t: float = _sanitize_finite(ship.get("t", 0.0), 0.0) + delta * speed
		if t >= 1.0 or t < 0.0:
			# Arrive and smoothly depart to a new destination city (ping-pong or cycle)
			t = fposmod(t, 1.0)
			var old_to: int = clampi(int(ship.get("to_idx", 0)), 0, city_count - 1)
			var old_from: int = clampi(int(ship.get("from_idx", 0)), 0, city_count - 1)
			var next_idx: int = (old_to + 2) % city_count
			if next_idx == old_to:
				next_idx = old_from
			ship["from_idx"] = old_to
			ship["to_idx"] = next_idx
			ship["from_n"] = _cities[old_to]["normal"] as Vector3
			ship["to_n"] = _cities[next_idx]["normal"] as Vector3
		ship["t"] = t

		var from_n: Vector3 = _safe_normalized(ship.get("from_n", Vector3.FORWARD) as Vector3, Vector3.FORWARD)
		var to_n: Vector3 = _safe_normalized(ship.get("to_n", Vector3.BACK) as Vector3, Vector3.BACK)
		var cur_n: Vector3 = _safe_normalized(from_n.slerp(to_n, t), from_n)
		var fwd_raw: Vector3 = Vector3.ZERO
		if t < 0.97:
			var next_n: Vector3 = _safe_normalized(from_n.slerp(to_n, minf(1.0, t + 0.03)), cur_n)
			fwd_raw = next_n - cur_n
		else:
			var prev_n: Vector3 = _safe_normalized(from_n.slerp(to_n, maxf(0.0, t - 0.03)), cur_n)
			fwd_raw = cur_n - prev_n
		var fwd: Vector3 = _safe_normalized(fwd_raw - cur_n * fwd_raw.dot(cur_n), Vector3.ZERO)

		var base_alt: float = _sanitize_finite(ship.get("base_alt", 2.15), 2.15)
		var arc_boost: float = _sanitize_finite(ship.get("arc_boost", 0.85), 0.85)
		var bob_phase: float = _sanitize_finite(ship.get("bob_phase", 0.0), 0.0)
		var bob_amp: float = _sanitize_finite(ship.get("bob_amp", 0.14), 0.14)
		var alt: float = CivGlobeNav.GLOBE_RADIUS + base_alt + sin(t * PI) * arc_boost + sin(_ambient_time * 1.9 + bob_phase) * bob_amp
		node.position = cur_n * alt
		_orient_forward_neg_z(node, cur_n, fwd)


func _update_geyser_steam(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	for gi: int in range(_geysers.size()):
		var g: Dictionary = _geysers[gi]
		var pm: MeshInstance3D = g.get("plume_mesh") as MeshInstance3D
		if pm != null and is_instance_valid(pm):
			var p_pulse: float = 0.09 + 0.012 * sin(_ambient_time * 3.1 + float(gi) * 1.2)
			pm.scale = Vector3(p_pulse, 0.10 + 0.025 * sin(_ambient_time * 2.4 + float(gi)), p_pulse)
		var ar: MeshInstance3D = g.get("aura_ring") as MeshInstance3D
		if ar != null and is_instance_valid(ar):
			var a_pulse: float = 0.96 + 0.08 * sin(_ambient_time * 2.6 + float(gi) * 1.1)
			ar.scale = Vector3(a_pulse, 1.0, a_pulse)
		var motes_v: Variant = g.get("steam_motes")
		if not (motes_v is Array):
			continue
		var motes: Array = motes_v as Array
		for mv: Variant in motes:
			if not (mv is Dictionary):
				continue
			var md: Dictionary = mv as Dictionary
			var mesh: MeshInstance3D = md.get("mesh") as MeshInstance3D
			if mesh == null or not is_instance_valid(mesh):
				continue
			var phase_raw: float = _sanitize_finite(md.get("phase", 0.0), 0.0)
			var speed: float = maxf(0.0, _sanitize_finite(md.get("speed", 0.4), 0.4))
			var phase: float = fposmod(phase_raw + delta * speed, 1.0)
			md["phase"] = phase
			var ang: float = _sanitize_finite(md.get("drift_ang", 0.0), 0.0) + phase * 1.8
			var rad: float = _sanitize_finite(md.get("drift_rad", 0.18), 0.18) * (0.2 + phase * 0.95)
			var rise: float = phase * _sanitize_finite(md.get("max_h", 1.0), 1.0)
			mesh.position = CityKit.VENT_MOUTH + Vector3(cos(ang) * rad, rise, sin(ang) * rad + rise * 0.25)
			var env_s: float = sin(phase * PI)
			var sc: float = maxf(0.004, _sanitize_finite(md.get("base_s", 0.06), 0.06) * env_s * (0.72 + 0.65 * phase))
			mesh.scale = Vector3.ONE * sc


func _spawn_world_floating_text(world_pos: Vector3, text: String, col: Color = Color(1.0, 0.94, 0.45), font_size: int = 18, fallback_center: bool = false) -> void:
	if _hud_canvas == null or not is_instance_valid(_hud_canvas) or _cam == null or not is_instance_valid(_cam) or not is_inside_tree():
		return
	if not world_pos.is_finite():
		return
	var on_far_side: bool = false
	var cam_pos: Vector3 = _cam.global_position
	if world_pos.length_squared() > 0.01 and cam_pos.is_finite() and cam_pos.length_squared() > 0.01:
		on_far_side = _safe_normalized(world_pos).dot(_safe_normalized(cam_pos)) < -0.15
	if _cam.is_position_behind(world_pos) or on_far_side:
		if not fallback_center:
			return
		var vp: Viewport = get_viewport()
		if vp == null:
			return
		var vp_sz: Vector2 = vp.get_visible_rect().size
		GloopHUD.spawn_floating_text(_hud_canvas, Vector2(vp_sz.x * 0.5, vp_sz.y * 0.28), text, col, font_size)
		return
	var screen_pos: Vector2 = GloopHUD.project_to_screen(_cam, world_pos)
	GloopHUD.spawn_floating_text(_hud_canvas, screen_pos, text, col, font_size)


func _won_cities() -> int:
	return clampi(_count_player_cities() - 1, 0, 6)


func _difficulty_health_mult() -> float:
	if GameState.has_method("get_difficulty_health_mult"):
		return maxf(0.1, _sanitize_finite(GameState.get_difficulty_health_mult(), 1.0))
	return 1.0


func _has_law(id: String) -> bool:
	return _laws.has(id)


func _unit_cost(domain: String) -> int:
	var base: int = maxi(0, int(DOMAIN_COSTS.get(domain, 450)))
	var cost: int = CivRules.unit_cost(base, _won_cities())
	if _has_law("yards"):
		cost = int(round(float(cost) * 0.8 / 10.0)) * 10
	return maxi(0, cost)


func _city_wants(ci: int) -> String:
	if ci < 0 or ci >= _cities.size():
		return ""
	var c: Dictionary = _cities[ci]
	if str(c.get("owner", "")) == "player":
		return ""
	return CivRules.best_approach(str(c.get("style", "")))


func _player_vehicles_active() -> int:
	var count: int = 0
	for v: Dictionary in _vehicles:
		if str(v.get("faction", "")) == "player":
			count += 1
	return count


func _average_happiness() -> float:
	var total: float = 0.0
	var count: int = 0
	for c: Dictionary in _cities:
		if str(c.get("owner", "")) == "player":
			total += clampf(_sanitize_finite(c.get("happiness", 0.5), 0.5), 0.0, 1.0)
			count += 1
	return total / float(count) if count > 0 else 0.0


func _council_due() -> bool:
	return CivRules.council_due(_won_cities(), _laws.size())


func _council_options() -> Array[String]:
	var out: Array[String] = []
	if not _council_due():
		return out
	var idx: int = _laws.size()
	if idx < 0 or idx >= CivRules.LAW_PAIRS.size():
		return out
	for id_v: Variant in CivRules.LAW_PAIRS[idx]:
		out.append(str(id_v))
	return out


func _show_council_gate_status() -> void:
	var held: int = _laws.size()
	_set_status("Erst der Weltrat: %d Lumen und %d %% Glück." % [
		CivRules.council_cost(held),
		int(round(CivRules.council_happiness(held) * 100.0)),
	])


func _hold_council(id: String) -> bool:
	if _transitioning_to_space or not _council_due():
		return false
	var options: Array[String] = _council_options()
	if not options.has(id):
		return false
	var held: int = _laws.size()
	var cost: int = CivRules.council_cost(held)
	var need_happy: float = CivRules.council_happiness(held)
	var cur_happy: float = _average_happiness()
	var need_pct: int = int(round(need_happy * 100.0))
	var cur_pct: int = int(round(cur_happy * 100.0))
	var lack_money: bool = GameState.sporebucks < cost
	var lack_happy: bool = cur_happy + 0.0001 < need_happy
	if lack_money and lack_happy:
		_set_status("Für den Weltrat fehlen %d Lumen und %d %% Glück (aktuell %d %%). Baue Parks neben Häuser." % [cost - GameState.sporebucks, need_pct, cur_pct])
		return false
	if lack_happy:
		_set_status("Für den Weltrat brauchst du %d %% Glück (aktuell %d %%). Baue Parks neben Häuser." % [need_pct, cur_pct])
		return false
	if lack_money:
		_set_status("Für den Weltrat fehlen dir %d Lumen (%d benötigt)." % [cost - GameState.sporebucks, cost])
		return false
	GameState.add_sporebucks(-cost)
	_laws.append(id)
	_recompute_all_city_stats()
	_set_council_panel_open(false)
	var info: Dictionary = CivRules.LAWS.get(id, {}) as Dictionary
	var law_name: String = str(info.get("name", id))
	var law_text: String = str(info.get("text", ""))
	_set_status("Weltrat beschlossen! %s (%s)" % [law_name, law_text])
	AudioSynth.play_evolve()
	return true


func _fortify_rival_cities() -> void:
	var target_turrets: int = 1 + CivRules.extra_turrets(_won_cities())
	for c: Dictionary in _cities:
		if str(c.get("owner", "")) == "player":
			continue
		var slots_v: Variant = c.get("slots", [])
		if not (slots_v is Array):
			continue
		var slots: Array = slots_v as Array
		var turrets: int = 0
		for s: Variant in slots:
			if str(s) == "turret":
				turrets += 1
		var changed: bool = false
		for si: int in range(slots.size()):
			if turrets >= target_turrets:
				break
			if str(slots[si]) == "empty":
				slots[si] = "turret"
				turrets += 1
				changed = true
		if changed:
			CivCityPlanner.rebuild_city_slot_meshes(c)


func _recompute_all_city_stats() -> void:
	var trait_b: Dictionary = GameState.get_consequence_passive_bonuses()
	var ur_b: Dictionary = GameState.get_ur_mutation_bonuses()
	var ur_dna_mult: float = _sanitize_finite(ur_b.get("dna_mult", 1.0), 1.0)
	var ur_inc_mult: float = clampf(1.0 + (ur_dna_mult - 1.0) * 0.5, 1.0, 1.35)
	_last_ur_income_mult = ur_inc_mult
	var trait_mult: float = maxf(0.0, _sanitize_finite(trait_b.get("income_mult", 1.0), 1.0)) * ur_inc_mult
	var g_owned: int = _count_player_geysers()
	var won: int = _won_cities()
	var diff_hp: float = _difficulty_health_mult()
	var wall_mult: float = CivRules.wall_factor(won) * diff_hp
	var own_wall_mult: float = 1.4 if _has_law("walls") else 1.0
	var stores_mult: float = 1.12 if _has_law("stores") else 1.0
	var has_festivals: bool = _has_law("festivals")
	var total_inc: float = 0.0

	for i: int in range(_cities.size()):
		var c: Dictionary = _cities[i]
		var slots_v: Variant = c.get("slots", [])
		var slots: Array = slots_v as Array if slots_v is Array else []
		var is_p: bool = (str(c.get("owner", "")) == "player")
		# Vents feed only the capital so income scales steadily instead of exploding per city.
		var vent_count: int = g_owned if (is_p and i == 0) else 0
		var st: Dictionary = CivCityPlanner.compute_city_stats(
			slots,
			vent_count,
			trait_mult if is_p else 1.0,
			Callable(self, "compute_city_income")
		)
		var base_max_hp: float = maxf(1.0, _sanitize_finite(st.get("max_hp", 140.0), 140.0))
		var target_max_hp: float = base_max_hp * own_wall_mult if is_p else base_max_hp * wall_mult
		var old_max_hp: float = maxf(1.0, _sanitize_finite(c.get("max_hp", target_max_hp), target_max_hp))
		var old_hp: float = clampf(_sanitize_finite(c.get("hp", old_max_hp), old_max_hp), 0.0, old_max_hp)
		var cur_hp: float = old_hp
		if not is_equal_approx(old_max_hp, target_max_hp):
			cur_hp = clampf(old_hp / old_max_hp, 0.0, 1.0) * target_max_hp
		else:
			cur_hp = clampf(old_hp, 0.0, target_max_hp)
		var happy: float = clampf(_sanitize_finite(st.get("happiness", 0.5), 0.5), 0.0, 1.0)
		var city_inc: float = maxf(0.0, _sanitize_finite(st.get("income_per_sec", 0.0), 0.0))
		if is_p and has_festivals:
			happy = clampf(happy + 0.10, 0.0, 1.0)
			var boosted_base: float = compute_city_income(maxi(0, int(st.get("factories", 0))), vent_count, happy, trait_mult)
			var syn_inc: float = maxf(0.0, _sanitize_finite(st.get("synergy_income", 0.0), 0.0))
			city_inc = boosted_base + syn_inc
		if is_p:
			city_inc = city_inc * CivRules.INCOME_SCALE * stores_mult
		c["houses"] = maxi(0, int(st.get("houses", 0)))
		c["factories"] = maxi(0, int(st.get("factories", 0)))
		c["entertainment"] = maxi(0, int(st.get("entertainment", 0)))
		c["turrets"] = maxi(0, int(st.get("turrets", 0)))
		c["happiness"] = happy
		c["income_per_sec"] = city_inc
		c["max_hp"] = target_max_hp
		c["hp"] = cur_hp
		c["he_pairs"] = maxi(0, int(st.get("he_pairs", 0)))
		c["fh_pairs"] = maxi(0, int(st.get("fh_pairs", 0)))
		# The planner speaks of raw income, the player should read what really arrives.
		var raw_syn: float = maxf(0.0, _sanitize_finite(st.get("synergy_income", 0.0), 0.0))
		var real_syn: float = raw_syn * CivRules.INCOME_SCALE * (stores_mult if is_p else 1.0)
		c["synergy_text"] = str(st.get("synergy_text", "")).replace("(+%d LM/s" % int(round(raw_syn)), "(+%d LM/s" % int(round(real_syn)))
		if is_p:
			total_inc += city_inc
		else:
			var d_st: String = str(c.get("diplomacy_status", "neutral"))
			if d_st == "trade":
				total_inc += CivRules.PACT_INCOME * trait_mult * stores_mult
			elif d_st == "allied":
				total_inc += CivRules.ALLY_INCOME * trait_mult * stores_mult

	_last_income_per_sec = total_inc if (is_finite(total_inc) and total_inc >= 0.0) else 0.0


func _count_player_cities() -> int:
	var owned: int = 0
	for c: Dictionary in _cities:
		if str(c["owner"]) == "player":
			owned += 1
	return owned


func _count_player_geysers() -> int:
	var owned: int = 0
	for g: Dictionary in _geysers:
		if str(g["owner"]) == "player":
			owned += 1
	return owned


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_ambient_time += delta
	if not is_finite(_ambient_time) or absf(_ambient_time) > 1e6:
		_ambient_time = 0.0
	_vfx.update(delta)
	_update_ambient_airships(delta)
	_update_geyser_steam(delta)
	if _clouds_mesh != null and is_instance_valid(_clouds_mesh):
		_clouds_mesh.rotate_y(delta * 0.018)
	if _selection_ring != null and is_instance_valid(_selection_ring):
		var pulse_s: float = _selection_ring_base_scale * (1.0 + sin(_ambient_time * 3.0) * 0.045)
		_selection_ring.scale = Vector3(pulse_s, 1.0, pulse_s)

	if _transitioning_to_space:
		_process_space_transition(delta)
		return
	_update_town_news(delta)
	if _replay != null:
		_replay.run(delta)
		return

	# Rotate globe with virtual joystick / move vector
	var mv: Vector2 = TouchInput.move_vector
	if mv.is_finite() and mv.length() > 0.05 and not _is_modal_open():
		_orbit_yaw -= mv.x * delta * 1.8
		_orbit_pitch = clampf(_orbit_pitch + mv.y * delta * 1.4, -1.25, 1.25)
		_update_camera()

	_shake = GameFeel.shake(_cam, _shake, delta)

	# Superweapon cooldown timers
	_cd_orbital = maxf(0.0, _sanitize_finite(_cd_orbital, 0.0) - delta)
	_cd_buyout = maxf(0.0, _sanitize_finite(_cd_buyout, 0.0) - delta)
	_cd_wave = maxf(0.0, _sanitize_finite(_cd_wave, 0.0) - delta)

	# Economy tick (1s)
	_income_accum += delta
	if _income_accum >= 1.0:
		_income_accum = 0.0
		_recompute_all_city_stats()
		var income_add: int = maxi(0, int(round(_last_income_per_sec))) if is_finite(_last_income_per_sec) else 0
		if income_add > 0:
			GameState.add_sporebucks(income_add)
		# Gentle repair of player cities
		for c: Dictionary in _cities:
			if str(c.get("owner", "")) == "player":
				var max_hp: float = maxf(1.0, _sanitize_finite(c.get("max_hp", 140.0), 140.0))
				var cur_hp: float = clampf(_sanitize_finite(c.get("hp", max_hp), max_hp), 0.0, max_hp)
				var turrets: int = maxi(0, int(c.get("turrets", 0)))
				c["hp"] = minf(max_hp, cur_hp + 0.8 + float(turrets) * 0.4)

	# Ambient economy floating popups (gentle cadence every 4.5s)
	_popup_accum += delta
	if _popup_accum >= 4.5 and not _is_modal_open():
		_popup_accum = 0.0
		if not _cities.is_empty() and str(_cities[0].get("owner", "")) == "player":
			var cap_n: Vector3 = _cities[0]["normal"] as Vector3
			var cap_pos: Vector3 = cap_n * (CivGlobeNav.surface_radius_at(cap_n) + 1.45)
			_spawn_world_floating_text(cap_pos, "+Lumen", Color(1.0, 0.92, 0.36), 15)
		for g_pop: Dictionary in _geysers:
			if str(g_pop.get("owner", "")) == "player":
				var gp_n: Vector3 = g_pop["normal"] as Vector3
				var gp_pos: Vector3 = gp_n * (CivGlobeNav.surface_radius_at(gp_n) + 1.65)
				_spawn_world_floating_text(gp_pos, "+Glimmersalz", Color(1.0, 0.78, 0.22), 15)
				break

	# Rival cities mend their walls once attacks pause long enough.
	for c_rep: Dictionary in _cities:
		if str(c_rep.get("owner", "")) == "player":
			continue
		var lh: float = maxf(0.0, _sanitize_finite(c_rep.get("last_hit", CivRules.REPAIR_DELAY), CivRules.REPAIR_DELAY)) + delta
		c_rep["last_hit"] = lh
		if lh >= CivRules.REPAIR_DELAY:
			var r_max: float = maxf(1.0, _sanitize_finite(c_rep.get("max_hp", 140.0), 140.0))
			var r_hp: float = clampf(_sanitize_finite(c_rep.get("hp", r_max), r_max), 0.0, r_max)
			if r_hp < r_max:
				var rep_dt: float = minf(delta, lh - CivRules.REPAIR_DELAY)
				c_rep["hp"] = minf(r_max, r_hp + CivRules.RIVAL_REPAIR * rep_dt)

	# Diplomacy & Rival AI tick (every 3s)
	_diplo_accum += delta
	if _diplo_accum >= 3.0:
		_diplo_accum = 0.0
		_tick_diplomacy_and_rivals(3.0)

	# Move all active vehicles along their true Land/Sea/Air waypoint paths
	var keep_v: Array[Dictionary] = []
	for v: Dictionary in _vehicles:
		var vn: Node3D = v.get("node") as Node3D
		if vn == null or not is_instance_valid(vn):
			continue
		var path_v: Variant = v.get("path", null)
		var path: Array[Vector3] = []
		if path_v is Array:
			for wp_v: Variant in (path_v as Array):
				if wp_v is Vector3:
					var wp: Vector3 = wp_v as Vector3
					if wp.is_finite():
						path.append(wp)
		if path.is_empty():
			vn.queue_free()
			continue
		var domain: String = str(v.get("domain", "land"))
		var speed: float = maxf(0.0, _sanitize_finite(DOMAIN_SPEEDS.get(domain, 0.11), 0.11))
		if str(v.get("faction", "")) == "player" and _has_law("roads"):
			speed *= 1.25
		var t: float = clampf(_sanitize_finite(v.get("t", 0.0), 0.0) + delta * speed, 0.0, 1.0)
		v["t"] = t
		var st: Dictionary = CivGlobeNav.sample_path_state(path, t, domain)
		var pos: Vector3 = st["pos"] as Vector3
		var up_n: Vector3 = st["normal"] as Vector3
		var fwd: Vector3 = st["forward"] as Vector3
		if pos.is_finite():
			vn.position = pos
		_orient_vehicle(vn, up_n, fwd)
		_sway_unit(v, vn, domain, up_n, fwd, delta)

		# Mid-approach animated combat/trade/conversion beam VFX
		if not bool(v.get("beam_fired", false)) and t >= 0.78 and is_instance_valid(_globe_root):
			v["beam_fired"] = true
			var target_pos: Vector3 = _get_vehicle_target_pos(v)
			_vfx.spawn_beam(_globe_root, pos, target_pos, str(v.get("kind", "military")), 0.75)
			# If this is a rival raid approaching a player city with turrets, turrets fire back!
			if str(v.get("faction", "")) == "rival" and str(v.get("target_type", "")) == "city":
				var tci: int = int(v.get("target_idx", -1))
				if tci >= 0 and tci < _cities.size() and maxi(0, int(_cities[tci].get("turrets", 0))) > 0:
					_vfx.spawn_beam(_globe_root, target_pos, pos, "turret", 0.65)
					AudioSynth.play_laser()

		if t >= 1.0:
			_resolve_vehicle_arrival(v)
			if is_instance_valid(vn):
				vn.queue_free()
		else:
			keep_v.append(v)
	_vehicles = keep_v

	# Check planet unification celebration
	if not _unification_announced and not _cities.is_empty() and _count_player_cities() >= _cities.size():
		_unification_announced = true
		if GameState.unlock_milestone("civ_complete"):
			AudioSynth.play_milestone()
		AudioSynth.play_evolve()
		_set_status("PLANET VEREINT! Alle %d Städte gehören dir – starte dein Raumschiff (%d Lumen)!" % [_cities.size(), CivRules.LAUNCH_COST])

	_update_hud()


func _pick_border_raider() -> int:
	var best_ci: int = -1
	var lowest_rel: float = INF
	for i: int in range(1, _cities.size()):
		var c: Dictionary = _cities[i]
		if str(c.get("owner", "")) == "player":
			continue
		var st: String = str(c.get("diplomacy_status", "neutral"))
		if st == "war" or st == "trade" or st == "allied":
			continue
		var rel: float = _sanitize_finite(c.get("relation", 0.0), 0.0)
		if rel < lowest_rel:
			lowest_rel = rel
			best_ci = i
	return best_ci


func _tick_diplomacy_and_rivals(dt: float) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return
	var won: int = _won_cities()
	for i: int in range(1, _cities.size()):
		var c: Dictionary = _cities[i]
		if str(c.get("owner", "")) == "player":
			continue
		var st: String = str(c.get("diplomacy_status", "neutral"))
		if st == "trade":
			var cur_trade: float = clampf(_sanitize_finite(c.get("trade", 0.0), 0.0), 0.0, 100.0)
			if cur_trade < CivRules.PACT_TRADE_CAP:
				c["trade"] = minf(CivRules.PACT_TRADE_CAP, cur_trade + CivRules.PACT_TRADE_STEP)
		elif st == "allied":
			c["ally_time"] = maxf(0.0, _sanitize_finite(c.get("ally_time", 0.0), 0.0)) + dt
		elif st == "war":
			var pause: float = CivRules.raid_pause(won)
			var rt: float = _sanitize_finite(c.get("raid_timer", pause), pause) - dt
			if rt <= 0.0:
				c["raid_timer"] = pause
				_launch_rival_raid(i)
			else:
				c["raid_timer"] = rt
	# Unprotected neutral rivals probe player borders once expansion picks up.
	# The countdown only starts with the second won city, so its celebration is not cut short.
	_border_raid_timer = maxf(0.0, _border_raid_timer - dt) if won >= CivRules.BORDER_RAID_FROM else 40.0
	if won >= CivRules.BORDER_RAID_FROM and _border_raid_timer <= 0.0:
		var raider_ci: int = _pick_border_raider()
		_border_raid_timer = CivRules.border_raid_pause(won)
		if raider_ci >= 0:
			var r_name: String = str(_cities[raider_ci].get("name", "Rivale"))
			_launch_rival_raid(raider_ci, "Grenzstreit: %s schickt eine Einheit. Ein Handelspakt schützt dich." % r_name)


func _launch_rival_raid(rival_ci: int, custom_status: String = "") -> void:
	if rival_ci < 0 or rival_ci >= _cities.size() or not is_instance_valid(_globe_root):
		return
	var rival_c: Dictionary = _cities[rival_ci]
	var target_ci: int = -1
	var best_d: float = INF
	for i: int in range(_cities.size()):
		if str(_cities[i].get("owner", "")) == "player":
			var d: float = (rival_c["normal"] as Vector3).distance_to(_cities[i]["normal"] as Vector3)
			if is_finite(d) and d < best_d:
				best_d = d
				target_ci = i
	if target_ci < 0:
		return
	var from_n: Vector3 = rival_c["normal"] as Vector3
	var to_n: Vector3 = _cities[target_ci]["normal"] as Vector3
	var dom: String = "land"
	var path: Array[Vector3] = _nav.compute_domain_path(from_n, to_n, "land")
	if path.size() < 2:
		dom = "sea"
		path = _nav.compute_domain_path(from_n, to_n, "sea")
	if path.size() < 2:
		dom = "air"
		path = _nav.compute_domain_path(from_n, to_n, "air")
	if path.size() < 2:
		return

	var v_node: Node3D = _build_vehicle_mesh(dom, "military", true)
	_globe_root.add_child(v_node)
	_vehicles.append({
		"node": v_node,
		"faction": "rival",
		"kind": "military",
		"domain": dom,
		"path": path,
		"t": 0.0,
		"target_type": "city",
		"target_idx": target_ci,
		"beam_fired": false,
	})
	if not custom_status.is_empty():
		_set_status(custom_status)
	else:
		_set_status("Warnung: %s sendet %s-Angriff auf %s!" % [str(rival_c.get("name", "Unbekannt")), _domain_label(dom), str(_cities[target_ci].get("name", "Unbekannt"))])


func _get_vehicle_target_pos(v: Dictionary) -> Vector3:
	var tt: String = str(v.get("target_type", "city"))
	var idx: int = int(v.get("target_idx", -1))
	if tt == "geyser" and idx >= 0 and idx < _geysers.size():
		var g_node: Node3D = _geysers[idx].get("node") as Node3D
		if g_node != null and is_instance_valid(g_node):
			return g_node.position + (_geysers[idx]["normal"] as Vector3) * 0.65
		return Vector3.ZERO
	if idx >= 0 and idx < _cities.size():
		var c_node: Node3D = _cities[idx].get("node") as Node3D
		if c_node != null and is_instance_valid(c_node):
			return c_node.position + (_cities[idx]["normal"] as Vector3) * 0.75
	return Vector3.ZERO


func _resolve_vehicle_arrival(v: Dictionary) -> void:
	var faction: String = str(v.get("faction", ""))
	var kind: String = str(v.get("kind", "military"))
	var tt: String = str(v.get("target_type", "city"))
	var idx: int = int(v.get("target_idx", -1))

	if faction == "rival":
		if tt == "city" and idx >= 0 and idx < _cities.size():
			var pc: Dictionary = _cities[idx]
			if str(pc.get("owner", "")) != "player":
				return
			var turrets: int = maxi(0, int(pc.get("turrets", 0)))
			var dmg: float = maxf(8.0, CivRules.raid_damage(_won_cities()) - float(turrets) * 14.0) * GameState.get_difficulty_damage_mult()
			var pc_max_hp: float = maxf(25.0, _sanitize_finite(pc.get("max_hp", 140.0), 140.0))
			var pc_hp: float = clampf(_sanitize_finite(pc.get("hp", pc_max_hp), pc_max_hp), 0.0, pc_max_hp)
			# The capital always holds out, so a run can never be lost for good.
			pc["hp"] = maxf(25.0 if idx == 0 else 0.0, pc_hp - dmg)
			if is_instance_valid(_globe_root):
				_vfx.spawn_spark_burst(_globe_root, pc["normal"] as Vector3, Color(1.0, 0.52, 0.16), 8)
			GameFeel.sound(["play_hurt", "play_bite"])
			_shake = maxf(_shake, 0.18)
			if float(pc["hp"]) <= 0.0:
				_lose_city(idx)
				return
			_set_status("%s wehrt Angriff ab (-%d HP, %s aktiv)!" % [str(pc.get("name", "Stadt")), int(round(dmg)), _turret_label(turrets)])
		return

	# Player vehicle arrival
	if tt == "geyser":
		_resolve_geyser_battle(idx, kind)
		return

	if idx < 0 or idx >= _cities.size():
		return
	var c: Dictionary = _cities[idx]
	if str(c.get("owner", "")) == "player":
		return
	if _council_due():
		var paid: int = maxi(0, int(v.get("paid", _unit_cost(str(v.get("domain", ""))))))
		if paid > 0:
			GameState.add_sporebucks(paid)
		_show_council_gate_status()
		return

	var trait_b: Dictionary = GameState.get_consequence_passive_bonuses()
	var w_mult: float = maxf(0.0, _sanitize_finite(trait_b.get("weapon_mult", 1.0), 1.0))
	var s_mult: float = maxf(0.0, _sanitize_finite(trait_b.get("social_mult", 1.0), 1.0))
	var war_bonus: float = 1.25 if str(c.get("diplomacy_status", "neutral")) == "war" else 1.0
	var won: int = _won_cities()
	var open_mult: float = CivRules.openness(str(c.get("style", "")), kind)
	var open_note: String = " (besonders offen)" if open_mult > 1.05 else (" (wenig beeindruckt)" if open_mult < 0.95 else "")
	var c_n: Vector3 = c["normal"] as Vector3
	var c_top: Vector3 = c_n * (CivGlobeNav.surface_radius_at(c_n) + 1.45)

	if kind == "military":
		var blades_mult: float = 1.20 if _has_law("blades") else 1.0
		var dmg: float = CivRules.UNIT_DAMAGE * w_mult * war_bonus * open_mult * blades_mult
		var c_max_hp: float = maxf(1.0, _sanitize_finite(c.get("max_hp", 140.0), 140.0))
		var new_hp: float = maxf(0.0, _sanitize_finite(c.get("hp", c_max_hp), c_max_hp) - dmg)
		c["hp"] = new_hp
		c["last_hit"] = 0.0
		c["relation"] = clampf(_sanitize_finite(c.get("relation", 0.0), 0.0) - 22.0, -100.0, 100.0)
		if float(c["relation"]) <= -40.0:
			c["diplomacy_status"] = "war"
		if is_instance_valid(_globe_root):
			_vfx.spawn_spark_burst(_globe_root, c_n, Color(1.0, 0.30, 0.22), 10)
		AudioSynth.play_bite()
		_note_step(c, "military", str(v["domain"]))
		if new_hp <= 0.0:
			_capture_city(idx, "military")
		else:
			_set_status("Treffer auf %s! Verbleibende HP: %d%s" % [str(c.get("name", "Stadt")), int(round(new_hp)), open_note])
	elif kind == "economic":
		var markets_mult: float = 1.20 if _has_law("markets") else 1.0
		var gain: float = CivRules.trade_gain(won) * s_mult * open_mult * markets_mult
		var new_trade: float = clampf(_sanitize_finite(c.get("trade", 0.0), 0.0) + gain, 0.0, 100.0)
		c["trade"] = new_trade
		c["relation"] = clampf(_sanitize_finite(c.get("relation", 0.0), 0.0) + 10.0, -100.0, 100.0)
		GameState.add_sporebucks(CivRules.CONVOY_PAY)
		if is_instance_valid(_globe_root):
			_vfx.spawn_spark_burst(_globe_root, c_n, Color(1.0, 0.86, 0.24), 10)
		_spawn_world_floating_text(c_top, "+Lumen", Color(1.0, 0.94, 0.42), 20, true)
		AudioSynth.play_dna()
		_note_step(c, "economic", str(v["domain"]))
		if new_trade >= 100.0:
			_capture_city(idx, "economic")
		else:
			_set_status("Handelskonvoi in %s (+%d LM, Handel %d%%)%s" % [str(c.get("name", "Stadt")), CivRules.CONVOY_PAY, int(round(new_trade)), open_note])
	elif kind == "religious":
		var markets_mult: float = 1.20 if _has_law("markets") else 1.0
		var conv: float = CivRules.faith_gain(won) * s_mult * open_mult * markets_mult
		var new_conv: float = clampf(_sanitize_finite(c.get("convert", 0.0), 0.0) + conv, 0.0, 100.0)
		c["convert"] = new_conv
		if is_instance_valid(_globe_root):
			_vfx.spawn_spark_burst(_globe_root, c_n, Color(0.32, 0.98, 0.66), 10)
		AudioSynth.play_sing(1.2)
		_note_step(c, "religious", str(v["domain"]))
		if new_conv >= 100.0:
			_capture_city(idx, "religious")
		else:
			_set_status("Bekehrungswelle in %s (Bekehrung %d%%)%s" % [str(c.get("name", "Stadt")), int(round(new_conv)), open_note])

	if _diplo_overlay != null and is_instance_valid(_diplo_overlay) and _diplo_overlay.visible:
		_refresh_diplomacy_list()


func _resolve_geyser_battle(gi: int, kind: String) -> void:
	if gi < 0 or gi >= _geysers.size():
		return
	var g: Dictionary = _geysers[gi]
	if str(g.get("owner", "")) == "player":
		return
	var dmg: float = 45.0 if kind == "military" else 35.0
	var g_max_hp: float = maxf(1.0, _sanitize_finite(g.get("max_hp", 55.0), 55.0))
	var new_hp: float = maxf(0.0, _sanitize_finite(g.get("hp", g_max_hp), g_max_hp) - dmg)
	g["hp"] = new_hp
	AudioSynth.play_laser()
	if new_hp <= 0.0:
		g["owner"] = "player"
		g["max_hp"] = g_max_hp
		g["hp"] = g_max_hp
		var pc: Color = _geyser_color("player")
		_paint_geyser(g)
		var gn: Vector3 = g["normal"] as Vector3
		if is_instance_valid(_globe_root):
			_vfx.spawn_capture_burst(_globe_root, gn, pc)
		_spawn_world_floating_text(gn * (CivGlobeNav.surface_radius_at(gn) + 1.65), "+Glimmersalz", Color(1.0, 0.82, 0.24), 21, true)
		_recompute_all_city_stats()
		AudioSynth.play_dna()
		var vent_inc: int = int(round(35.0 * CivRules.INCOME_SCALE))
		_set_status("%s erobert! +%d LM/s Basis!" % [str(g.get("name", "Glimmersalz-Schlot")), vent_inc])
	else:
		_set_status("Gefecht um %s! Verteidigung: %d HP" % [str(g.get("name", "Glimmersalz-Schlot")), int(round(new_hp))])


## Gives a city the colours and hall of whoever owns it now.
func _paint_city(c: Dictionary) -> void:
	var is_player: bool = str(c.get("owner", "")) == "player"
	var own_col: Color = _faction_color(is_player, "player" if is_player else str(c.get("style", "military")))
	c["accent"] = own_col
	var captured_mat: StandardMaterial3D = _make_city_faction_mat(own_col)
	var gm: MeshInstance3D = c.get("ground_mesh") as MeshInstance3D
	if gm != null and is_instance_valid(gm):
		gm.material_override = CityKit.make_ground_material(own_col)
	var hm: MeshInstance3D = c.get("homes_mesh") as MeshInstance3D
	if hm != null and is_instance_valid(hm):
		hm.material_override = CityKit.make_tower_material(own_col)
	CivCityPlanner.rebuild_city_slot_meshes(c)
	var bm: MeshInstance3D = c.get("base_mesh") as MeshInstance3D
	if bm != null and is_instance_valid(bm):
		bm.material_override = captured_mat
	var ir: MeshInstance3D = c.get("inner_ring_mesh") as MeshInstance3D
	if ir != null and is_instance_valid(ir):
		ir.material_override = captured_mat
	var hall_holder: Node3D = c.get("hall_holder") as Node3D
	if hall_holder != null and is_instance_valid(hall_holder):
		var guest_hall: Dictionary = c.get("guest_hall", {}) as Dictionary
		if guest_hall.is_empty():
			_populate_city_hall(hall_holder, is_player, str(c.get("style", "military")))
		else:
			for old: Node in hall_holder.get_children():
				old.queue_free()
			var hall: Node3D = MachineKit.baked(PartMeshFactory.build_creature_actor(guest_hall), str(guest_hall))
			hall.scale = Vector3.ONE * HALL_SCALE
			hall_holder.add_child(hall)


func _paint_geyser(g: Dictionary) -> void:
	var pc: Color = _geyser_color("player")
	var oring: MeshInstance3D = g.get("owner_ring") as MeshInstance3D
	if oring != null and is_instance_valid(oring):
		oring.material_override = _make_city_faction_mat(pc)
	var aring: MeshInstance3D = g.get("aura_ring") as MeshInstance3D
	if aring != null and is_instance_valid(aring):
		aring.material_override = _make_geyser_aura_mat(pc)


## A city that runs out of defence falls to the attacker and has to be won back.
func _lose_city(ci: int) -> void:
	var c: Dictionary = _cities[ci]
	c["owner"] = "rival"
	c["diplomacy_status"] = "war"
	c["relation"] = -60.0
	c["trade"] = 0.0
	c["convert"] = 0.0
	c["ally_time"] = 0.0
	c["last_hit"] = CivRules.REPAIR_DELAY
	c["raid_timer"] = CivRules.raid_pause(_won_cities())
	c["hp"] = float(c["max_hp"]) * 0.6
	_paint_city(c)
	_recompute_all_city_stats()
	_unification_announced = false
	var cn: Vector3 = c["normal"] as Vector3
	if is_instance_valid(_globe_root):
		_vfx.spawn_capture_burst(_globe_root, cn, UITheme.ACCENT_RED)
	_spawn_world_floating_text(cn * (CivGlobeNav.surface_radius_at(cn) + 1.7), "Stadt verloren!", UITheme.ACCENT_RED, 22, true)
	_shake = 0.4
	GameFeel.sound(["play_player_down", "play_bite"])
	_set_status("%s ist gefallen! Erobere die Stadt zurück und baue Türme." % str(c.get("name", "Stadt")))


# ------------------------------------------------------------------------------
# CITIES OF OTHER PLAYERS
# ------------------------------------------------------------------------------
## Tells the server how the own capital is built and asks for cities of others and for visits to the own one.
func _ask_towns() -> void:
	_town_wait = 12.0
	var answer: Dictionary = await SharedWorldManager.ask_server("/v1/town/sync", {"slots": _cities[0]["slots"]})
	if not is_inside_tree() or not bool(answer.get("ok", false)):
		return
	_town_wait = -1.0
	if answer.get("towns") is Array:
		take_guests(answer["towns"])
	if answer.get("courses") is Array:
		_town_news = SharedWorldManager.fresh_courses(answer["courses"])
		if not _town_news.is_empty():
			_set_status("%s war bei deiner Hauptstadt! Tipp auf die Blase über ihr." % _town_news[0]["by"])


## Cities of others move into places the player has not dealt with yet.
func take_guests(raw: Array) -> void:
	var settled: Array = _cities.map(func(c: Dictionary) -> String: return str(c["player_id"]))
	var free: Array = TownRules.PLACES.filter(_is_untouched)
	for item: Variant in raw:
		var guest: Dictionary = TownRules.clean_guest(item)
		if guest.is_empty() or settled.has(guest["id"]):
			continue
		if free.is_empty():
			break
		_settle_guest(_cities[free.pop_front()], guest)
		settled.append(guest["id"])
	_fortify_rival_cities()
	_recompute_all_city_stats()


func _is_untouched(ci: int) -> bool:
	var c: Dictionary = _cities[ci]
	if str(c["owner"]) == "player" or not str(c["player_id"]).is_empty() or int(c["gifts"]) > 0 or str(c["diplomacy_status"]) in ["war", "trade", "allied"]:
		return false
	for path: String in TownRules.PATHS:
		if TownRules.progress(c, path) > 0:
			return false
	return not _vehicles.any(func(v: Dictionary) -> bool: return str(v.get("target_type", "")) == "city" and int(v.get("target_idx", -1)) == ci)


func _settle_guest(c: Dictionary, guest: Dictionary) -> void:
	c["player_id"] = guest["id"]
	c["owner_handle"] = guest["by"]
	c["name"] = guest["name"]
	c["style"] = guest["style"]
	c["slots"] = guest["slots"]
	c["guest_hall"] = guest["hall"]
	c["course"] = []
	_paint_city(c)
	var tag: Label3D = Label3D.new()
	tag.text = guest["by"]
	tag.font = UITheme.get_ui_font(700)
	tag.font_size = 58
	tag.outline_size = 14
	tag.pixel_size = 0.0085
	tag.modulate = Color(1.0, 0.95, 0.75)
	tag.outline_modulate = Color(0.02, 0.08, 0.11, 0.9)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position.y = 0.6
	tag.offset.y = 124.0
	tag.no_depth_test = true
	tag.render_priority = 6
	tag.outline_render_priority = 5
	c["tag"] = tag
	(c["node"] as Node3D).add_child(tag)


func _note_step(c: Dictionary, path: String, route: String) -> void:
	if not str(c["player_id"]).is_empty():
		TownRules.note(c["course"], path, route, TownRules.progress(c, path))


## Names and bubbles are drawn over everything, so they have to go behind the edge of the planet.
func _faces_camera(n: Vector3) -> bool:
	return n.dot(_globe_root.to_local(_cam.global_position).normalized()) > 0.42


func _update_town_news(delta: float) -> void:
	for c: Dictionary in _cities:
		if c.has("tag"):
			(c["tag"] as Label3D).visible = _faces_camera(c["normal"])
	if _town_wait >= 0.0 and SharedWorldManager.online_enabled:
		_town_wait -= delta
		if _town_wait < 0.0:
			_ask_towns()
	if _town_news.is_empty() or _replay != null:
		if _town_mark != null:
			_town_mark.queue_free()
			_town_mark = null
		return
	if _town_mark == null:
		_town_mark = RaidVisit.bubble(TownRules.ICONS[_town_news[0]["steps"][-1][0]], 0)
		_town_mark.scale = Vector3.ONE * 0.85
		_globe_root.add_child(_town_mark)
	var n: Vector3 = _cities[0]["normal"]
	_town_mark.position = n * (CivGlobeNav.surface_radius_at(n) + 0.8) + _globe_root.global_basis.inverse() * _cam.global_basis.y * (1.75 + 0.08 * sin(_ambient_time * 2.4))
	_town_mark.visible = _faces_camera(n)


func _is_town_news_at(screen_pos: Vector2) -> bool:
	return _town_mark != null and _town_mark.visible and _cam.unproject_position(_town_mark.global_position).distance_to(screen_pos) < 46.0


func _watch_town_news() -> void:
	_replay = TownReplay.new()
	add_child(_replay)
	_replay.finished.connect(_on_replay_finished)
	_replay.begin(self, _town_news[0])
	_hud_canvas.visible = false
	_selection_ring.visible = false
	TouchInput.set_gameplay_capture(false)


func _on_replay_finished() -> void:
	SharedWorldManager.mark_course_seen(int(_town_news[0]["at"]))
	_set_status("%s lässt %d Lumen für deine Stadt da." % [_town_news[0]["by"], TownRules.THANKS])
	_town_news.pop_front()
	_replay.queue_free()
	_replay = null
	GameState.add_sporebucks(TownRules.THANKS)
	_hud_canvas.visible = true
	_selection_ring.visible = true
	TouchInput.set_gameplay_capture(true)
	_sync_touch_input_layout()


func _capture_city(ci: int, path_used: String) -> void:
	if ci < 0 or ci >= _cities.size():
		return
	var c: Dictionary = _cities[ci]
	if str(c.get("owner", "")) == "player":
		return
	c["owner"] = "player"
	if not str(c["player_id"]).is_empty():
		SharedWorldManager.report_encounter(str(c["player_id"]), "defeated" if path_used == "military" else "befriended")
		SharedWorldManager.send_report("/v1/town/report", {"target_id": c["player_id"], "steps": TownRules.finish(c["course"], path_used)})
		c["course"] = []
	c["diplomacy_status"] = "captured"
	c["relation"] = 100.0
	c["ally_time"] = 0.0
	c["last_hit"] = CivRules.REPAIR_DELAY
	_paint_city(c)
	var cn: Vector3 = c["normal"] as Vector3
	if is_instance_valid(_globe_root):
		_vfx.spawn_capture_burst(_globe_root, cn, Color(0.24, 0.90, 0.82))
	_spawn_world_floating_text(cn * (CivGlobeNav.surface_radius_at(cn) + 1.7), "Stadt eingenommen!", Color(0.32, 1.0, 0.88), 22, true)
	if path_used == "military":
		_military_score += 1
	elif path_used == "economic":
		_economic_score += 1
	else:
		_religious_score += 1
	_fortify_rival_cities()
	_recompute_all_city_stats()
	c["hp"] = float(c["max_hp"])
	var ch_done_cap: bool = GameState.record_challenge_progress("civ_trade_empire", 1)
	if ch_done_cap:
		AudioSynth.play_milestone()
		_spawn_world_floating_text(cn * (CivGlobeNav.surface_radius_at(cn) + 2.3), "Challenge!", UITheme.ACCENT_AMBER, 20, true)
	AudioSynth.play_evolve()
	var owned: int = _count_player_cities()
	var unlock_note: String = " · Superkräfte freigeschaltet!" if owned == SUPERWEAPON_UNLOCK_CITIES else ""
	if not str(c["player_id"]).is_empty():
		unlock_note += " %s behält die Stadt zu Hause und sieht, wie du es gemacht hast." % c["owner_handle"]
	_set_status("Stadt %s übernommen (%s)!%s" % [str(c.get("name", "Stadt")), CivDiplomacy.style_label(path_used), unlock_note])
	if _diplo_overlay != null and is_instance_valid(_diplo_overlay) and _diplo_overlay.visible:
		_refresh_diplomacy_list()


## Target and route of the next order. The action button and the launch both read this,
## so the button always announces exactly what will happen. Routes are only searched
## again when target, domain or owned cities change.
func _get_launch_plan() -> Dictionary:
	var target_type: String = "city"
	var target_idx: int = _selected_city_idx
	if _selected_geyser_idx >= 0 and _selected_geyser_idx < _geysers.size() and str(_geysers[_selected_geyser_idx].get("owner", "")) != "player":
		target_type = "geyser"
		target_idx = _selected_geyser_idx
	elif target_idx < 0 or target_idx >= _cities.size() or str(_cities[target_idx].get("owner", "")) == "player":
		target_idx = _find_next_rival_city()
	var key: String = "%s|%d|%s|%d" % [target_type, target_idx, _selected_domain, _count_player_cities()]
	if key == _launch_plan_key:
		return _launch_plan
	_launch_plan_key = key
	_launch_plan = {"key": key, "type": target_type, "idx": target_idx, "name": "", "origin": "", "path": [] as Array[Vector3]}
	if target_idx < 0:
		return _launch_plan
	var target: Dictionary = _geysers[target_idx] if target_type == "geyser" else _cities[target_idx]
	_launch_plan["name"] = str(target.get("name", "Ziel"))
	var best_path: Array[Vector3] = []
	for c: Dictionary in _cities:
		if str(c.get("owner", "")) != "player":
			continue
		var p: Array[Vector3] = _nav.compute_domain_path(c["normal"] as Vector3, target["normal"] as Vector3, _selected_domain)
		if p.size() >= 2 and (best_path.is_empty() or p.size() < best_path.size()):
			best_path = p
			_launch_plan["origin"] = str(c.get("name", "Stadt"))
	_launch_plan["path"] = best_path
	return _launch_plan


func _launch_vehicle(kind: String) -> void:
	if not is_instance_valid(_globe_root) or _cities.is_empty():
		return
	var plan: Dictionary = _get_launch_plan()
	var target_type: String = str(plan["type"])
	var target_idx: int = int(plan["idx"])
	var target_name: String = str(plan["name"])
	var origin_name: String = str(plan["origin"])
	if target_idx < 0:
		_set_status("Alle Städte gehören bereits dir! Starte das Raumschiff!")
		return
	if target_type == "city" and _council_due():
		_show_council_gate_status()
		return
	var max_fleet: int = CivRules.fleet_limit(_count_player_cities())
	if _player_vehicles_active() >= max_fleet:
		_set_status("Alle %d Einheiten sind unterwegs. Mehr Städte erlauben mehr Einheiten." % max_fleet)
		return
	var cost: int = _unit_cost(_selected_domain)
	if GameState.sporebucks < cost:
		_set_status("%d Lumen für %s-Einheit benötigt!" % [cost, _domain_label(_selected_domain)])
		return
	var best_path: Array[Vector3] = (plan["path"] as Array[Vector3]).duplicate()
	if best_path.size() < 2:
		if _selected_domain == "land":
			_set_status("Kein Landweg nach %s (Ozean dazwischen)! Wähle See oder Luft." % target_name)
		else:
			_set_status("Keine %s-Route nach %s gefunden! Versuche Luft." % [_domain_label(_selected_domain), target_name])
		return
	var target_n: Vector3 = (_geysers[target_idx] if target_type == "geyser" else _cities[target_idx])["normal"] as Vector3

	GameState.add_sporebucks(-cost)
	var v_node: Node3D = _build_vehicle_mesh(_selected_domain, kind, false)
	_globe_root.add_child(v_node)
	var start_st: Dictionary = CivGlobeNav.sample_path_state(best_path, 0.0, _selected_domain)
	v_node.position = start_st["pos"] as Vector3
	_orient_vehicle(v_node, start_st["normal"] as Vector3, start_st["forward"] as Vector3)

	var trail_col: Color = UITheme.ACCENT_GREEN if _selected_domain == "land" else (UITheme.ACCENT_BLUE if _selected_domain == "sea" else UITheme.ACCENT_AMBER)
	_vfx.spawn_path_trail(_globe_root, best_path, _selected_domain, trail_col)
	if kind == "economic":
		_spawn_world_floating_text(target_n * (CivGlobeNav.surface_radius_at(target_n) + 1.5), "Handelsroute!", Color(1.0, 0.88, 0.32), 19, true)

	_vehicles.append({
		"node": v_node,
		"faction": "player",
		"kind": kind,
		"domain": _selected_domain,
		"path": best_path,
		"t": 0.0,
		"target_type": target_type,
		"target_idx": target_idx,
		"beam_fired": false,
		"paid": cost,
	})
	AudioSynth.play_build()
	_set_status("%s-%s von %s unterwegs nach %s!" % [_domain_label(_selected_domain), CivDiplomacy.style_label(kind), origin_name, target_name])


func _build_vehicle_mesh(domain: String, kind: String, is_rival: bool, look: Dictionary = {}) -> Node3D:
	# The outer node is turned along the path every frame, so the size sits on an inner one.
	var unit: Node3D = Node3D.new()
	var root: Node3D = Node3D.new()
	root.name = "UnitBody"
	root.scale = Vector3.ONE * UNIT_SIZE * (0.8 if domain == "air" else 1.0)
	unit.add_child(root)
	unit.add_child(_make_wake(domain, 0.80 if is_rival and domain == "sea" else 0.30))
	var dna: Dictionary = GameState.vehicle_dna if look.is_empty() else look
	if is_rival:
		dna = MachineMaker.roll(_vehicles.size() * 31 + 7, "vehicle", {"sea": "sailer", "air": "hover"}.get(domain, "tank"))
		dna["colors"] = {"base": "#e2473b", "coat": "#3a2230", "detail": "#ffc7a8", "pattern": 0}
		if domain == "sea":
			dna["parts"] = (dna["parts"] as Array).filter(func(part: Dictionary) -> bool: return not str(part["id"]).contains("wheel") and not str(part["id"]).contains("track"))
	var body: Node3D = MachineKit.baked(PartMeshFactory.build_creature_actor(dna), str(dna))
	body.scale = Vector3.ONE * 0.45
	root.add_child(body)

	var badge_col: Color = UITheme.ACCENT_RED if kind == "military" else (UITheme.ACCENT_AMBER if kind == "economic" else UITheme.ACCENT_GREEN)
	var badge: MeshInstance3D = PartMeshFactory._sphere(0.10, PartMeshFactory.make_solid_material(badge_col, 0.15, 0.1, badge_col))
	badge.position = Vector3(0.0, 0.72, 0.0)
	root.add_child(badge)
	if is_rival:
		return unit

	# The player's own car goes to sea on a boat's hull and into the air on wings.
	var paint: Variant = dna.get("colors", {})
	var colors: Dictionary = paint as Dictionary if paint is Dictionary else {}
	var skin: ShaderMaterial = PartMeshFactory.make_skin_material(colors)
	if domain == "sea":
		var hull: Node3D = MachineKit.baked(PartMeshFactory.create_part_node("veh_hull_ship", skin, colors), "boat" + str(colors))
		hull.position = Vector3(0.0, -0.04, 0.0)
		hull.scale = Vector3(1.05, 0.70, 0.92)
		root.add_child(hull)
	elif domain == "air":
		for side: float in [1.0, -1.0]:
			var wing: Node3D = MachineKit.baked(PartMeshFactory.create_part_node("ship_wings", skin, colors), "wing" + str(colors))
			wing.position = Vector3(0.18 * side, 0.20, 0.0)
			wing.scale = Vector3(0.75 * side, 0.75, 0.75)
			root.add_child(wing)
	return unit


## Foam, dust or vapour behind a unit, bent along the curve of the globe.
static func _make_wake(domain: String, stern: float) -> MeshInstance3D:
	var length: float = {"sea": 1.7, "land": 1.1, "air": 1.6}.get(domain, 1.2)
	var half: float = {"sea": 0.62, "land": 0.34, "air": 0.64}.get(domain, 0.4)
	var lift: float = {"sea": 0.05, "land": 0.10, "air": 0.30}.get(domain, 0.1)
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in range(9):
		var along: float = float(i) / 8.0
		var z: float = -stern - along * length
		for side: float in [-1.0, 1.0]:
			tool.set_uv(Vector2(side * 0.5 + 0.5, along))
			tool.add_vertex(Vector3(side * half, lift - z * z * 0.045, z))
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/unit_wake.gdshader")
	mat.set_shader_parameter("kind", {"sea": 0, "land": 1, "air": 2}.get(domain, 1))
	mat.set_shader_parameter("tint", Color(0.86, 0.72, 0.52) if domain == "land" else Color(0.95, 0.99, 1.0))
	var wake: MeshInstance3D = MeshInstance3D.new()
	wake.name = "UnitWake"
	wake.mesh = tool.commit()
	wake.material_override = mat
	wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return wake


## Boats rock, cars shake a little, flyers lean into their curves.
func _sway_unit(v: Dictionary, node: Node3D, domain: String, up_n: Vector3, fwd: Vector3, delta: float) -> void:
	var body: Node3D = node.get_node_or_null("UnitBody") as Node3D
	if body == null:
		return
	var clock: float = float(v.get("clock", 0.0)) + delta
	v["clock"] = clock
	var turn: float = (v.get("last_fwd", fwd) as Vector3).cross(fwd).dot(up_n) / maxf(delta, 0.001)
	v["last_fwd"] = fwd
	var lean: float = lerpf(float(v.get("lean", 0.0)), clampf(-turn * 0.9, -0.55, 0.55), minf(1.0, delta * 4.0))
	v["lean"] = lean
	match domain:
		"sea":
			body.rotation = Vector3(sin(clock * 2.3) * 0.07, 0.0, sin(clock * 1.7) * 0.09)
			body.position.y = sin(clock * 2.0) * 0.025
		"air":
			body.rotation = Vector3(0.0, 0.0, lean)
			body.position.y = sin(clock * 1.6) * 0.05
		_:
			body.rotation = Vector3(sin(clock * 17.0) * 0.012, 0.0, sin(clock * 13.0) * 0.014)
			body.position.y = absf(sin(clock * 11.0)) * 0.012


func _find_next_rival_city() -> int:
	for i: int in range(_cities.size()):
		if str(_cities[i]["owner"]) != "player":
			return i
	return -1


# ------------------------------------------------------------------------------
# 3 PATH SUPERWEAPONS (unlocked at >= 3 player cities)
# ------------------------------------------------------------------------------
func _trigger_superweapon(path: String) -> void:
	if _cities.is_empty() or not is_instance_valid(_globe_root):
		return
	var owned: int = _count_player_cities()
	if owned < SUPERWEAPON_UNLOCK_CITIES:
		_set_status("Superkräfte erst ab %d Städten (%d/%d)!" % [SUPERWEAPON_UNLOCK_CITIES, owned, SUPERWEAPON_UNLOCK_CITIES])
		return
	if _council_due():
		_show_council_gate_status()
		return

	var power_cost: int = int(POWER_COSTS.get(path, 0))
	if GameState.sporebucks < power_cost:
		_set_status("Dafür brauchst du %d Lumen." % power_cost)
		return

	if path == "military":
		if _cd_orbital > 0.0:
			_set_status("Orbital-Schlag lädt nach (%ds)..." % maxi(1, int(ceil(_cd_orbital))))
			return
		var target_ci: int = _selected_city_idx
		if target_ci < 0 or target_ci >= _cities.size() or str(_cities[target_ci].get("owner", "")) == "player":
			target_ci = _find_next_rival_city()
		if target_ci < 0:
			_set_status("Kein feindliches Ziel mehr vorhanden!")
			return
		_cd_orbital = 60.0
		GameState.add_sporebucks(-power_cost)
		var c: Dictionary = _cities[target_ci]
		_vfx.spawn_orbital_strike(_globe_root, c["normal"] as Vector3)
		AudioSynth.play_superpower()
		var c_max_hp: float = maxf(1.0, _sanitize_finite(c.get("max_hp", 140.0), 140.0))
		var new_hp: float = maxf(0.0, _sanitize_finite(c.get("hp", c_max_hp), c_max_hp) - CivRules.POWER_DAMAGE)
		c["hp"] = new_hp
		c["last_hit"] = 0.0
		c["relation"] = -100.0
		c["diplomacy_status"] = "war"
		_note_step(c, "military", "power")
		if new_hp <= 0.0:
			_capture_city(target_ci, "military")
		else:
			_set_status("ORBITAL-SCHLAG auf %s! (-%d HP, Rest: %d)" % [str(c.get("name", "Stadt")), int(round(CivRules.POWER_DAMAGE)), int(round(new_hp))])

	elif path == "economic":
		if _cd_buyout > 0.0:
			_set_status("Welt-Übernahme lädt nach (%ds)..." % maxi(1, int(ceil(_cd_buyout))))
			return
		_cd_buyout = 75.0
		GameState.add_sporebucks(-power_cost)
		var rival_norms: Array[Vector3] = []
		var captured_any: int = 0
		for i: int in range(_cities.size()):
			var c: Dictionary = _cities[i]
			if str(c.get("owner", "")) == "player":
				continue
			rival_norms.append(c["normal"] as Vector3)
			var new_trade: float = clampf(_sanitize_finite(c.get("trade", 0.0), 0.0) + CivRules.POWER_TRADE, 0.0, 100.0)
			c["trade"] = new_trade
			_note_step(c, "economic", "power")
			if new_trade >= 100.0:
				_capture_city(i, "economic")
				captured_any += 1
		var cap_n_bo: Vector3 = _cities[0]["normal"] as Vector3
		_vfx.spawn_global_buyout(_globe_root, cap_n_bo, rival_norms)
		AudioSynth.play_superpower()
		_set_status("WELT-ÜBERNAHME! +%d%% Handel weltweit (%d übernommen)!" % [int(round(CivRules.POWER_TRADE)), captured_any])

	elif path == "religious":
		if _cd_wave > 0.0:
			_set_status("Fanatische Welle lädt nach (%ds)..." % maxi(1, int(ceil(_cd_wave))))
			return
		_cd_wave = 75.0
		GameState.add_sporebucks(-power_cost)
		_vfx.spawn_fanatical_wave(_globe_root, _cities[0]["normal"] as Vector3)
		AudioSynth.play_superpower()
		var captured_any: int = 0
		for i: int in range(_cities.size()):
			var c: Dictionary = _cities[i]
			if str(c.get("owner", "")) == "player":
				continue
			var new_conv: float = clampf(_sanitize_finite(c.get("convert", 0.0), 0.0) + CivRules.POWER_FAITH, 0.0, 100.0)
			c["convert"] = new_conv
			_note_step(c, "religious", "power")
			if new_conv >= 100.0:
				_capture_city(i, "religious")
				captured_any += 1
		var cap_lbl: String = "1 Stadt bekehrt" if captured_any == 1 else "%d Städte bekehrt" % captured_any
		_set_status("FANATISCHE WELLE! +%d%% Bekehrung weltweit (%s)!" % [int(round(CivRules.POWER_FAITH)), cap_lbl])


# ------------------------------------------------------------------------------
# INPUT & SELECTION
# ------------------------------------------------------------------------------
func _is_modal_open() -> bool:
	if _planner_overlay != null and is_instance_valid(_planner_overlay) and _planner_overlay.visible:
		return true
	if _diplo_overlay != null and is_instance_valid(_diplo_overlay) and _diplo_overlay.visible:
		return true
	if _council_overlay != null and is_instance_valid(_council_overlay) and _council_overlay.visible:
		return true
	return false


func _on_world_tap(screen_pos: Vector2) -> void:
	if _cam == null or not is_instance_valid(_cam) or not screen_pos.is_finite() or _is_modal_open() or _transitioning_to_space or _replay != null:
		return
	if _is_town_news_at(screen_pos):
		_watch_town_news()
		return
	var origin: Vector3 = _cam.project_ray_origin(screen_pos)
	var dir: Vector3 = _cam.project_ray_normal(screen_pos)

	var best_city: int = -1
	var best_city_d: float = 2.6
	for i: int in range(_cities.size()):
		var c_node: Node3D = _cities[i].get("node") as Node3D
		if c_node == null or not is_instance_valid(c_node):
			continue
		var p: Vector3 = c_node.global_position
		var v: Vector3 = p - origin
		var proj: float = maxf(0.0, v.dot(dir))
		var d: float = p.distance_to(origin + dir * proj)
		if d < best_city_d:
			best_city_d = d
			best_city = i

	var best_geyser: int = -1
	var best_geyser_d: float = 2.1
	for gi: int in range(_geysers.size()):
		var g_node: Node3D = _geysers[gi].get("node") as Node3D
		if g_node == null or not is_instance_valid(g_node):
			continue
		var gp: Vector3 = g_node.global_position
		var gv: Vector3 = gp - origin
		var gproj: float = maxf(0.0, gv.dot(dir))
		var gd: float = gp.distance_to(origin + dir * gproj)
		if gd < best_geyser_d:
			best_geyser_d = gd
			best_geyser = gi

	if best_city >= 0 and (best_geyser < 0 or best_city_d <= best_geyser_d):
		_selected_city_idx = best_city
		_selected_geyser_idx = -1
		_update_selection_ring()
		AudioSynth.play_click()
		if str(_cities[best_city].get("owner", "")) == "player":
			_open_city_planner(best_city)
		else:
			_set_status("Ziel gewählt: %s (%s). Wähle unten rechts Weg und Vorgehen." % [
				str(_cities[best_city].get("name", "Stadt")),
				CivDiplomacy.status_label(str(_cities[best_city].get("diplomacy_status", "neutral"))),
			])
	elif best_geyser >= 0:
		_selected_geyser_idx = best_geyser
		_update_selection_ring()
		AudioSynth.play_click()
		var g: Dictionary = _geysers[best_geyser]
		_set_status("Gewählt: %s (%s, HP %d). Sende eine Einheit zum Erobern!" % [
			str(g.get("name", "Glimmersalz-Schlot")),
			_owner_label(str(g.get("owner", "neutral"))),
			int(round(maxf(0.0, _sanitize_finite(g.get("hp", 0.0), 0.0)))),
		])


func _update_selection_ring() -> void:
	if _selection_ring == null or not is_instance_valid(_selection_ring):
		return
	if _selected_geyser_idx >= 0 and _selected_geyser_idx < _geysers.size():
		var gn: Vector3 = _geysers[_selected_geyser_idx]["normal"] as Vector3
		_selection_ring_base_scale = 0.72
		_selection_ring.position = gn * (CivGlobeNav.surface_radius_at(gn) + 0.14)
		_orient_to_normal(_selection_ring, gn)
		_selection_ring.scale = Vector3(0.72, 1.0, 0.72)
		return
	if _selected_city_idx >= 0 and _selected_city_idx < _cities.size():
		var cn: Vector3 = _cities[_selected_city_idx]["normal"] as Vector3
		_selection_ring_base_scale = 1.0
		_selection_ring.position = cn * (CivGlobeNav.surface_radius_at(cn) + 0.18)
		_orient_to_normal(_selection_ring, cn)
		_selection_ring.scale = Vector3.ONE


func _update_camera() -> void:
	if _cam == null or not is_instance_valid(_cam):
		return
	_orbit_yaw = _sanitize_finite(_orbit_yaw, 0.22)
	_orbit_pitch = clampf(_sanitize_finite(_orbit_pitch, 0.24), -1.25, 1.25)
	_orbit_dist = clampf(_sanitize_finite(_orbit_dist, 20.5), 14.5, 34.0)
	var horiz: float = cos(_orbit_pitch) * _orbit_dist
	var pos: Vector3 = Vector3(sin(_orbit_yaw) * horiz, sin(_orbit_pitch) * _orbit_dist, cos(_orbit_yaw) * horiz)
	_cam.look_at_from_position(pos, Vector3.ZERO)


func _on_pinch(d: float) -> void:
	if _is_modal_open() or _transitioning_to_space or _replay != null or not is_finite(d):
		return
	_orbit_dist = clampf(_orbit_dist - d * 3.5, 14.5, 34.0)
	_update_camera()


func _on_orbit(dv: Vector2) -> void:
	if _is_modal_open() or _transitioning_to_space or _replay != null or not dv.is_finite():
		return
	_orbit_yaw -= dv.x * 0.006
	_orbit_pitch = clampf(_orbit_pitch + dv.y * 0.006, -1.25, 1.25)
	_update_camera()


# ------------------------------------------------------------------------------
# UI CONSTRUCTION
# ------------------------------------------------------------------------------
func _style_hud_label(lbl: Label, col: Color = UITheme.TEXT_PRIMARY, font_sz: int = 13) -> void:
	lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.04, 0.10, 0.90))
	lbl.add_theme_constant_override("outline_size", 2)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.02, 0.06, 0.72))
	lbl.add_theme_constant_override("shadow_offset_x", 0)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.add_theme_font_size_override("font_size", font_sz)


func _set_orb_label_text(btn: Button, text: String) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var lbl: Label = btn.get_node_or_null("OrbLabel") as Label
	if lbl != null and is_instance_valid(lbl) and lbl.text != text:
		lbl.text = text


func _build_ui() -> void:
	_hud_canvas = CanvasLayer.new()
	_hud_canvas.layer = 12
	add_child(_hud_canvas)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_canvas.add_child(_root_margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	_root_margin.add_child(vbox)

	# Top Bar (clears top-right gear orb via LayoutManager.get_top_right_gear_clearance())
	_top_margin = MarginContainer.new()
	_top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	_top_margin.add_theme_constant_override("margin_bottom", 22)
	vbox.add_child(_top_margin)

	_top_bar_box = BoxContainer.new()
	_top_bar_box.vertical = LayoutManager.is_narrow_phone() or LayoutManager.is_portrait
	_top_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar_box.add_theme_constant_override("separation", 10 if _top_bar_box.vertical else 8)
	_top_margin.add_child(_top_bar_box)

	var stat_row: HBoxContainer = HBoxContainer.new()
	stat_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stat_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_row.add_theme_constant_override("separation", 6)
	_top_bar_box.add_child(stat_row)

	var top_bar: HFlowContainer = HFlowContainer.new()
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_constant_override("h_separation", 11 if LayoutManager.is_narrow_phone() else 16)
	top_bar.add_theme_constant_override("v_separation", 10)
	_top_bar_box.add_child(top_bar)

	_money_chip = GloopHUD.make_compact_stat_chip("gold", "3500", UITheme.ACCENT_AMBER)
	stat_row.add_child(_money_chip["panel"] as Control)

	_income_chip = GloopHUD.make_compact_stat_chip("gear", "+0/s", UITheme.ACCENT_GREEN)
	stat_row.add_child(_income_chip["panel"] as Control)

	_cities_chip = GloopHUD.make_compact_stat_chip("city", "1/7", UITheme.ACCENT_CYAN)
	stat_row.add_child(_cities_chip["panel"] as Control)

	var top_orb_d: float = 46.0 if LayoutManager.is_narrow_phone() else 52.0
	_top_orbs.clear()

	_plan_orb = UITheme.make_action_orb("city", "Stadt", UITheme.ACCENT_CYAN, top_orb_d)
	_plan_orb.pressed.connect(func() -> void:
		if _cities.is_empty():
			return
		var idx: int = _selected_city_idx if (_selected_city_idx >= 0 and _selected_city_idx < _cities.size() and str(_cities[_selected_city_idx].get("owner", "")) == "player") else 0
		_open_city_planner(idx)
	)
	top_bar.add_child(_plan_orb)
	_top_orbs.append(_plan_orb)

	_diplo_orb = UITheme.make_action_orb("diplomacy", "Bündnis", UITheme.ACCENT_BLUE, top_orb_d)
	_diplo_orb.pressed.connect(_open_diplomacy_panel)
	top_bar.add_child(_diplo_orb)
	_top_orbs.append(_diplo_orb)

	_veh_ed_orb = UITheme.make_action_orb("vehicle", "Flotte", UITheme.ACCENT_BLUE, top_orb_d)
	_veh_ed_orb.pressed.connect(func() -> void: GameState.open_editor("vehicle", GameState.Stage.CIV))
	top_bar.add_child(_veh_ed_orb)
	_top_orbs.append(_veh_ed_orb)

	_bld_ed_orb = UITheme.make_action_orb("build", "Gebäude", UITheme.ACCENT_CYAN, top_orb_d)
	_bld_ed_orb.pressed.connect(func() -> void: GameState.open_editor("building", GameState.Stage.CIV))
	top_bar.add_child(_bld_ed_orb)
	_top_orbs.append(_bld_ed_orb)

	_space_orb = UITheme.make_action_orb("ufo", "Start 1/7", UITheme.ACCENT_GREEN, top_orb_d)
	_space_orb.pressed.connect(_on_space_orb_pressed)
	top_bar.add_child(_space_orb)
	_top_orbs.append(_space_orb)
	_last_space_label = "Start 1/7"

	_info_pill = PanelContainer.new()
	_info_pill.name = "InfoPill"
	_info_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var info_sb: StyleBoxFlat = StyleBoxFlat.new()
	info_sb.bg_color = Color(0.024, 0.088, 0.106, 0.80)
	info_sb.border_color = Color(0.36, 0.95, 0.88, 0.44)
	info_sb.set_border_width_all(1)
	info_sb.border_blend = true
	info_sb.set_corner_radius_all(12)
	info_sb.corner_detail = 12
	info_sb.anti_aliasing = true
	info_sb.anti_aliasing_size = 1.2
	info_sb.content_margin_left = 10
	info_sb.content_margin_right = 10
	info_sb.content_margin_top = 8
	info_sb.content_margin_bottom = 8
	info_sb.shadow_color = Color(0.01, 0.04, 0.09, 0.44)
	info_sb.shadow_size = 6
	info_sb.shadow_offset = Vector2(0.0, 2.0)
	_info_pill.add_theme_stylebox_override("panel", info_sb)
	vbox.add_child(_info_pill)

	var card_vb: VBoxContainer = VBoxContainer.new()
	card_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vb.add_theme_constant_override("separation", 6)
	_info_pill.add_child(card_vb)

	# Name and relation of the selected place
	var info_row: HBoxContainer = HBoxContainer.new()
	info_row.name = "InfoPillRow"
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_theme_constant_override("separation", 7)
	card_vb.add_child(info_row)

	var info_ic: TextureRect = _make_icon_rect(AssetLib.icon("city", 16), 16.0)
	info_ic.name = "InfoPillIcon"
	info_row.add_child(info_ic)

	_city_info_lbl = Label.new()
	_city_info_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_city_info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_city_info_lbl.clip_text = true
	_city_info_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	CivCityPlanner.apply_header_font(_city_info_lbl, 16)
	info_row.add_child(_city_info_lbl)

	_info_badge = PanelContainer.new()
	_info_badge.name = "InfoStatusBadge"
	_info_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_info_badge.add_theme_stylebox_override("panel", _make_flat_style(UITheme.ACCENT_CYAN, 9, 8, 1))
	info_row.add_child(_info_badge)
	_info_badge_lbl = Label.new()
	_info_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	CivCityPlanner.apply_body_font(_info_badge_lbl, 12, 800, INK_TEXT)
	_info_badge_lbl.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	_info_badge.add_child(_info_badge_lbl)

	# Three gauges: for rivals they mirror the three approaches
	var meter_row: HBoxContainer = HBoxContainer.new()
	meter_row.name = "InfoMeterRow"
	meter_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter_row.add_theme_constant_override("separation", 12)
	card_vb.add_child(meter_row)
	_info_meters.clear()
	for _mi: int in range(3):
		_info_meters.append(_make_meter(meter_row))

	_status_lbl = Label.new()
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_lbl.text = "Tippe auf Stadt oder Schlot."
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_hud_label(_status_lbl, UITheme.TEXT_MUTED, 12)
	card_vb.add_child(_status_lbl)
	_update_info_pill_layout()

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(spacer)

	# Bottom-left Planetary Radar Minimap
	_radar_wrap = MarginContainer.new()
	_radar_wrap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_radar_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_radar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_canvas.add_child(_radar_wrap)
	_radar = GloopHUD.RadarMinimap.new(LayoutManager.get_radar_size(), UITheme.ACCENT_BLUE)
	_radar_wrap.add_child(_radar)

	# Bottom-right order panel
	_dock_wrap = MarginContainer.new()
	_dock_wrap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_dock_wrap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_dock_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dock_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_canvas.add_child(_dock_wrap)

	_last_is_narrow = LayoutManager.is_narrow_phone()
	_build_command_panel()

	# Modal Layer for City Slot Planner, Diplomacy Panel, and Space Transition Banner
	_modal_layer = CanvasLayer.new()
	_modal_layer.layer = 20
	add_child(_modal_layer)
	_build_city_planner_modal()
	_build_diplomacy_modal()
	_build_council_modal()
	_build_transition_banner()
	_sync_touch_input_layout()


func _make_icon_rect(tex: Texture2D, px: float) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.texture = tex
	rect.custom_minimum_size = Vector2(px, px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _make_flat_style(col: Color, radius: int, pad_h: float, pad_v: float, rim: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = col
	UITheme._apply_drop_shape(sb, radius)
	sb.corner_detail = 10
	sb.anti_aliasing = true
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	if rim.a > 0.0:
		sb.border_color = rim
		sb.set_border_width_all(1)
	return sb


func _make_meter(parent: Control) -> Dictionary:
	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = 1.0
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)
	var cap: Label = Label.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.clip_text = true
	CivCityPlanner.apply_body_font(cap, 11, 700, UITheme.TEXT_MUTED)
	box.add_child(cap)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	box.add_child(row)
	var ic: TextureRect = _make_icon_rect(null, 16.0)
	row.add_child(ic)
	var val: Label = Label.new()
	val.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val.clip_text = true
	val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CivCityPlanner.apply_body_font(val, 15, 800, UITheme.TEXT_PRIMARY)
	row.add_child(val)
	var bar: ProgressBar = ProgressBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.001
	bar.custom_minimum_size = Vector2(0.0, 6.0)
	bar.add_theme_stylebox_override("background", _make_flat_style(Color(0.10, 0.22, 0.25, 0.95), 3, 0, 0))
	var fill: StyleBoxFlat = _make_flat_style(UITheme.ACCENT_CYAN, 3, 0, 0)
	bar.add_theme_stylebox_override("fill", fill)
	box.add_child(bar)
	return {"box": box, "cap": cap, "icon": ic, "val": val, "bar": bar, "fill": fill}


## A negative ratio shows the value without a gauge.
func _set_meter(i: int, icon_name: String, caption: String, value: String, ratio: float, col: Color) -> void:
	var m: Dictionary = _info_meters[i]
	(m["box"] as Control).visible = not caption.is_empty()
	(m["cap"] as Label).text = caption
	(m["icon"] as TextureRect).texture = AssetLib.icon(icon_name, 16)
	(m["val"] as Label).text = value
	var bar: ProgressBar = m["bar"] as ProgressBar
	bar.modulate.a = 1.0 if ratio >= 0.0 else 0.0
	bar.value = clampf(ratio, 0.0, 1.0)
	(m["fill"] as StyleBoxFlat).bg_color = col


func _update_target_card() -> void:
	if _city_info_lbl == null or not is_instance_valid(_city_info_lbl) or _info_meters.is_empty():
		return
	var is_geyser: bool = _selected_geyser_idx >= 0 and _selected_geyser_idx < _geysers.size()
	if not is_geyser and (_selected_city_idx < 0 or _selected_city_idx >= _cities.size()):
		return
	var t: Dictionary = _geysers[_selected_geyser_idx] if is_geyser else _cities[_selected_city_idx]
	var max_hp: float = maxf(1.0, _sanitize_finite(t.get("max_hp", 140.0), 140.0))
	var hp: float = clampf(_sanitize_finite(t.get("hp", max_hp), max_hp), 0.0, max_hp)
	var owner_str: String = str(t.get("owner", "neutral"))
	var status: String = str(t.get("diplomacy_status", "neutral"))
	var trade: float = clampf(_sanitize_finite(t.get("trade", 0.0), 0.0), 0.0, 100.0)
	var conv: float = clampf(_sanitize_finite(t.get("convert", 0.0), 0.0), 0.0, 100.0)
	var happy: float = clampf(_sanitize_finite(t.get("happiness", 0.0), 0.0), 0.0, 1.0)
	var income: int = int(round(maxf(0.0, _sanitize_finite(t.get("income_per_sec", 0.0), 0.0))))
	var key: String = str([is_geyser, t.get("index", 0), int(round(hp)), int(max_hp), owner_str, status, int(trade), int(conv), int(happy * 100.0), income])
	if key == _last_card_key:
		return
	_last_card_key = key

	var title: String = str(t.get("name", "Stadt"))
	var handle: String = str(t.get("owner_handle", "")).strip_edges()
	if not handle.is_empty():
		title += " · %s" % handle
	_city_info_lbl.text = title

	var badge: String = CivDiplomacy.status_label(status)
	var badge_col: Color = UITheme.TEXT_MUTED
	if owner_str == "player":
		badge = "Dein Schlot" if is_geyser else "Deine Stadt"
		badge_col = UITheme.ACCENT_CYAN
	elif is_geyser:
		badge = _owner_label(owner_str)
		badge_col = UITheme.ACCENT_RED if owner_str == "rival" else UITheme.TEXT_MUTED
	elif status == "war":
		badge_col = UITheme.ACCENT_RED
	elif status == "trade":
		badge_col = UITheme.ACCENT_AMBER
	elif status == "allied":
		badge_col = UITheme.ACCENT_GREEN
	_info_badge_lbl.text = badge
	(_info_badge.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = badge_col

	var hp_txt: String = "%d/%d" % [int(round(hp)), int(round(max_hp))]
	var hp_col: Color = UITheme.ACCENT_CYAN if owner_str == "player" and hp > max_hp * 0.35 else UITheme.ACCENT_RED
	_set_meter(0, "shield", "Abwehr", hp_txt, hp / max_hp, hp_col)
	if is_geyser:
		_set_meter(1, "gold", "Ertrag", "+%d/s" % int(round(35.0 * CivRules.INCOME_SCALE)), -1.0, UITheme.ACCENT_AMBER)
		_set_meter(2, "", "", "", -1.0, UITheme.ACCENT_AMBER)
	elif owner_str == "player":
		_set_meter(1, "charm", "Glück", "%d %%" % int(round(happy * 100.0)), happy, UITheme.ACCENT_GREEN if happy >= 0.5 else UITheme.ACCENT_RED)
		_set_meter(2, "gold", "Einnahmen", "+%d/s" % income, -1.0, UITheme.ACCENT_AMBER)
	else:
		_set_meter(1, "gold", "Handel", "%d %%" % int(round(trade)), trade / 100.0, UITheme.ACCENT_AMBER)
		_set_meter(2, "charm", "Bekehrung", "%d %%" % int(round(conv)), conv / 100.0, UITheme.ACCENT_GREEN)


func _update_info_pill_layout() -> void:
	if not is_instance_valid(_info_pill) or not is_instance_valid(_status_lbl):
		return
	var vp: Vector2 = LayoutManager.viewport_size
	var safe_left: float = float(LayoutManager.safe_area_insets.get("left", 0.0))
	var safe_right: float = float(LayoutManager.safe_area_insets.get("right", 0.0))
	# Root margins (10 left + 10 right) + pill content margins (10 left + 10 right) = 40px
	var avail_inner_w: float = maxf(180.0, vp.x - safe_left - safe_right - 66.0)
	_status_lbl.custom_minimum_size = Vector2(minf(avail_inner_w, 340.0), 0.0)


# ------------------------------------------------------------------------------
# ORDER PANEL (way + approach -> one action; superpowers fold out in its place)
# ------------------------------------------------------------------------------
func _build_command_panel() -> void:
	if _dock_wrap == null:
		return
	if _command_panel != null and is_instance_valid(_command_panel):
		_dock_wrap.remove_child(_command_panel)
		_command_panel.queue_free()
	_domain_btns.clear()
	_approach_btns.clear()
	_power_btns.clear()
	_power_state_lbls.clear()
	_last_action_key = ""
	var compact: bool = _last_is_narrow

	_command_panel = PanelContainer.new()
	_command_panel.name = "CommandPanel"
	_command_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_sb: StyleBoxFlat = _make_flat_style(Color(0.024, 0.088, 0.106, 0.88), 20, 8, 8, Color(0.36, 0.95, 0.88, 0.40))
	panel_sb.shadow_color = Color(0.01, 0.04, 0.09, 0.44)
	panel_sb.shadow_size = 6
	_command_panel.add_theme_stylebox_override("panel", panel_sb)
	_command_panel.resized.connect(func() -> void: call_deferred("_refresh_hud_exclusion_rects"))
	_dock_wrap.add_child(_command_panel)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vb.add_theme_constant_override("separation", 6)
	_command_panel.add_child(root_vb)

	_power_toggle = Button.new()
	_power_toggle.name = "PowerToggle"
	_power_toggle.custom_minimum_size = Vector2(0.0, 44.0)
	_power_toggle.clip_text = true
	_power_toggle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_power_toggle.add_theme_font_override("font", UITheme.get_display_font(600))
	UITheme._set_bare_styles(_power_toggle, 14.0, 5.0)
	UITheme.set_gel(_power_toggle, REST_GEL, 0.42, 20.0)
	UITheme._attach_tactile_feedback(_power_toggle, 0.97, 8)
	_power_toggle.add_theme_font_size_override("font_size", 13)
	_power_toggle.pressed.connect(func() -> void:
		AudioSynth.play_click()
		_set_powers_open(not _powers_open)
	)
	root_vb.add_child(_power_toggle)

	var body_h: float = 172.0
	_order_box = VBoxContainer.new()
	_order_box.name = "OrderBox"
	_order_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order_box.custom_minimum_size = Vector2(0.0, body_h)
	_order_box.add_theme_constant_override("separation", 6)
	root_vb.add_child(_order_box)
	_add_segment_row(_order_box, DOMAINS, _domain_btns, _select_domain, compact)
	_add_segment_row(_order_box, APPROACHES, _approach_btns, _select_approach, compact)
	_build_action_button(compact)

	_power_box = VBoxContainer.new()
	_power_box.name = "PowerBox"
	_power_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_power_box.custom_minimum_size = Vector2(0.0, body_h)
	_power_box.add_theme_constant_override("separation", 6)
	root_vb.add_child(_power_box)
	for sp: Array in SUPERPOWERS:
		_add_power_row(sp, compact)

	_update_command_layout()
	_select_domain(_selected_domain)
	_select_approach(_selected_approach)
	_set_powers_open(_powers_open)


func _add_segment_row(parent: Control, entries: Array[Array], store: Dictionary, on_pick: Callable, compact: bool) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	for e: Array in entries:
		var id: String = str(e[0])
		var btn: Button = Button.new()
		btn.name = "Segment_" + id
		btn.custom_minimum_size = Vector2(0.0, 50.0)
		UITheme._set_bare_styles(btn, 4.0, 4.0)
		UITheme.set_gel(btn, REST_GEL, 0.18, 18.0)
		UITheme._attach_tactile_feedback(btn, 0.95, 8)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var col: VBoxContainer = VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 0)
		btn.add_child(col)
		var ic: TextureRect = _make_icon_rect(AssetLib.icon(str(e[2]), 20), 20.0)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(ic)
		var lbl: Label = Label.new()
		lbl.name = "SegmentLabel"
		lbl.text = str(e[1])
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.clip_text = true
		lbl.add_theme_font_size_override("font_size", 12 if compact else 14)
		col.add_child(lbl)
		btn.pressed.connect(func() -> void:
			AudioSynth.play_click()
			on_pick.call(id)
		)
		row.add_child(btn)
		store[id] = btn


func _style_segments(entries: Array[Array], store: Dictionary, active_id: String) -> void:
	for e: Array in entries:
		var btn: Button = store.get(str(e[0])) as Button
		if btn == null or not is_instance_valid(btn):
			continue
		var on: bool = str(e[0]) == active_id
		UITheme.set_gel(btn, e[3] as Color if on else Color(0.14, 0.30, 0.36), 1.0 if on else 0.18)
		var lbl: Label = btn.find_child("SegmentLabel", true, false) as Label
		lbl.add_theme_font_override("font", UITheme.get_display_font(700 if on else 550))
		lbl.add_theme_color_override("font_color", Color.WHITE if on else UITheme.TEXT_MUTED)


func _build_action_button(compact: bool) -> void:
	_action_btn = Button.new()
	_action_btn.name = "ActionButton"
	_action_btn.custom_minimum_size = Vector2(0.0, 60.0)
	UITheme._set_bare_styles(_action_btn, 8.0, 4.0)
	_action_btn.pressed.connect(func() -> void: _launch_vehicle(_selected_approach))
	UITheme._attach_tactile_feedback(_action_btn, 0.96, 10)
	_order_box.add_child(_action_btn)
	var parts: Dictionary = _fill_two_line_button(_action_btn, 0.0 if compact else 26.0, 13 if compact else 15)
	_action_icon = parts["icon"] as TextureRect
	_action_title_lbl = parts["title"] as Label
	_action_sub_lbl = parts["sub"] as Label


## Puts an optional icon, a title and a second line inside a button.
func _fill_two_line_button(btn: Button, icon_px: float, title_px: int) -> Dictionary:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10.0
	row.offset_right = -10.0
	row.add_theme_constant_override("separation", 9)
	btn.add_child(row)
	var ic: TextureRect = _make_icon_rect(null, icon_px)
	ic.visible = icon_px > 0.0
	row.add_child(ic)
	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 0)
	row.add_child(vb)
	var title: Label = Label.new()
	CivCityPlanner.apply_header_font(title, title_px)
	title.add_theme_color_override("font_color", Color.WHITE)
	var sub: Label = Label.new()
	CivCityPlanner.apply_body_font(sub, 12, 700, UITheme.TEXT_MUTED)
	for lbl: Label in [title, sub]:
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		vb.add_child(lbl)
	return {"row": row, "icon": ic, "title": title, "sub": sub}


func _add_power_row(sp: Array, compact: bool) -> void:
	var id: String = str(sp[0])
	var btn: Button = Button.new()
	btn.name = "Power_" + id
	btn.custom_minimum_size = Vector2(0.0, 52.0)
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var accent: Color = sp[4] as Color
	UITheme._set_bare_styles(btn, 8.0, 4.0)
	UITheme.set_gel(btn, accent, 0.62, 20.0)
	# Stays tappable while locked or charging, the status line then explains why.
	btn.pressed.connect(func() -> void: _trigger_superweapon(id))
	UITheme._attach_tactile_feedback(btn, 0.96, 10)
	_power_box.add_child(btn)
	var parts: Dictionary = _fill_two_line_button(btn, 0.0 if compact else 24.0, 13 if compact else 14)
	(parts["icon"] as TextureRect).texture = AssetLib.icon(str(sp[2]), 24)
	(parts["title"] as Label).text = str(sp[1])
	(parts["sub"] as Label).text = str(sp[3])
	if compact:
		(parts["sub"] as Label).add_theme_font_size_override("font_size", 11)
	var state: Label = Label.new()
	state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	CivCityPlanner.apply_body_font(state, 12 if compact else 13, 800, Color.WHITE)
	(parts["row"] as HBoxContainer).add_child(state)
	_power_btns[id] = btn
	_power_state_lbls[id] = state


func _select_domain(did: String) -> void:
	_selected_domain = did
	_style_segments(DOMAINS, _domain_btns, did)
	_update_action_button()


func _select_approach(aid: String) -> void:
	_selected_approach = aid
	_style_segments(APPROACHES, _approach_btns, aid)
	_update_action_button()


func _set_powers_open(open: bool) -> void:
	_powers_open = open
	if _order_box == null or not is_instance_valid(_order_box):
		return
	_order_box.visible = not open
	_power_box.visible = open
	_update_power_rows()


func _update_command_layout() -> void:
	if _command_panel == null or not is_instance_valid(_command_panel):
		return
	var insets: Dictionary = LayoutManager.safe_area_insets
	var avail: float = LayoutManager.viewport_size.x - float(insets.get("left", 0.0)) - float(insets.get("right", 0.0))
	# Leaves the joystick and radar on the left free on narrow phones.
	_command_panel.custom_minimum_size.x = clampf(avail - 158.0, 196.0, 300.0)
	# Zero offsets let the wrap shrink back to its content.
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		_dock_wrap.set_offset(side, 0.0)


func _update_action_button() -> void:
	if _action_btn == null or not is_instance_valid(_action_btn) or _cities.is_empty():
		return
	var plan: Dictionary = _get_launch_plan()
	var target_type: String = str(plan["type"])
	var target_idx: int = int(plan["idx"])
	var cost: int = _unit_cost(_selected_domain)
	var missing: int = maxi(0, cost - GameState.sporebucks)
	var fleet_full: bool = _player_vehicles_active() >= CivRules.fleet_limit(_count_player_cities())
	var council_block: bool = target_type == "city" and _council_due()
	var open_mult: float = 1.0
	if target_type == "city" and target_idx >= 0 and target_idx < _cities.size():
		open_mult = CivRules.openness(str(_cities[target_idx].get("style", "")), _selected_approach)
	var open_tag: String = " · stark" if open_mult > 1.05 else (" · schwach" if open_mult < 0.95 else "")
	var key: String = "%s|%s|%d|%d|%s|%s|%s" % [str(plan["key"]), _selected_approach, cost, missing, str(fleet_full), str(council_block), open_tag]
	if key == _last_action_key:
		return
	_last_action_key = key

	var target_name: String = str(plan["name"])
	var title: String = "%s angreifen" % target_name
	if target_type == "geyser":
		title = "%s erobern" % target_name.trim_prefix("Glimmersalz-")
	elif _selected_approach == "economic":
		title = "Handel mit %s" % target_name
	elif _selected_approach == "religious":
		title = "%s bekehren" % target_name
	var sub: String = "%s-Einheit · %d Lumen%s" % [_domain_label(_selected_domain), cost, open_tag]
	var ready: bool = true
	if target_idx < 0:
		title = "Planet vereint"
		sub = "Starte dein Raumschiff"
		ready = false
	elif council_block:
		sub = "Erst der Weltrat"
		ready = false
	elif fleet_full:
		sub = "Alle Einheiten unterwegs"
		ready = false
	elif (plan["path"] as Array).size() < 2:
		sub = "Kein Landweg: See oder Luft" if _selected_domain == "land" else "Keine Route: nimm Luft"
		ready = false
	elif missing > 0:
		sub = "Es fehlen %d Lumen" % missing
		ready = false

	var accent: Color = UITheme.ACCENT_AMBER
	for e: Array in APPROACHES:
		if str(e[0]) == _selected_approach:
			accent = e[3] as Color
			_action_icon.texture = AssetLib.icon(str(e[2]), 26)
	_action_title_lbl.text = title
	_action_sub_lbl.text = sub
	UITheme.set_gel(_action_btn, accent if ready else REST_GEL, 0.95 if ready else 0.30, 24.0)
	_action_sub_lbl.add_theme_color_override("font_color", Color.WHITE if ready else UITheme.ACCENT_AMBER)


func _update_power_rows() -> void:
	if _power_toggle == null or not is_instance_valid(_power_toggle):
		return
	var owned: int = _count_player_cities()
	var unlocked: bool = owned >= SUPERWEAPON_UNLOCK_CITIES
	var cooldowns: Dictionary = {"military": _cd_orbital, "economic": _cd_buyout, "religious": _cd_wave}
	var ready_count: int = 0
	var next_ready: float = INF
	for id: String in cooldowns.keys():
		var cd: float = maxf(0.0, _sanitize_finite(cooldowns[id], 0.0))
		var state: String = "Bereit"
		if not unlocked:
			state = "%d/%d" % [owned, SUPERWEAPON_UNLOCK_CITIES]
		elif cd > 0.05:
			state = "%d s" % int(ceilf(cd))
			next_ready = minf(next_ready, cd)
		else:
			ready_count += 1
		var lbl: Label = _power_state_lbls.get(id) as Label
		if lbl != null and is_instance_valid(lbl) and lbl.text != state:
			lbl.text = state
			for sp: Array in SUPERPOWERS:
				if str(sp[0]) == id:
					UITheme.set_gel(_power_btns[id] as Button, sp[4] as Color if state == "Bereit" else REST_GEL, 0.74 if state == "Bereit" else 0.22)

	var txt: String = "Superkräfte ab %d Städten" % SUPERWEAPON_UNLOCK_CITIES
	if _powers_open:
		txt = "Zurück zu den Einheiten"
	elif ready_count > 0:
		txt = "Superkräfte · %d bereit" % ready_count
	elif unlocked:
		txt = "Superkräfte · %d s" % int(ceilf(next_ready))
	if txt == _power_toggle.text:
		return
	_power_toggle.text = txt
	var hot: bool = ready_count > 0 and not _powers_open
	_power_toggle.icon = AssetLib.icon("undo" if _powers_open else "star", 18)
	UITheme.set_gel(_power_toggle, UITheme.ACCENT_AMBER if hot else REST_GEL, 0.74 if hot else 0.42)
	_power_toggle.add_theme_color_override("font_color", Color.WHITE)


func _sync_touch_input_layout() -> void:
	if _is_modal_open() or _transitioning_to_space:
		return
	var radar_sz: Vector2 = LayoutManager.get_radar_size()
	var clearance: float = maxf(radar_sz.y + 28.0, 148.0 if LayoutManager.is_narrow_phone() else 124.0)
	TouchInput.set_joystick_bottom_clearance(clearance)
	call_deferred("_refresh_hud_exclusion_rects")


func _refresh_hud_exclusion_rects() -> void:
	if not is_inside_tree() or _is_modal_open() or _transitioning_to_space:
		return
	var rects: Array[Rect2] = []
	for chip: Dictionary in [_money_chip, _income_chip, _cities_chip]:
		var cp: Control = chip.get("panel", null) as Control
		if cp != null and is_instance_valid(cp) and cp.visible:
			rects.append(cp.get_global_rect().grow(4.0))
	for orb: Button in _top_orbs:
		if orb != null and is_instance_valid(orb) and orb.visible:
			rects.append(orb.get_global_rect().grow(6.0))
	if _radar != null and is_instance_valid(_radar) and _radar.visible:
		rects.append(_radar.get_global_rect().grow(6.0))
	if _command_panel != null and is_instance_valid(_command_panel) and _command_panel.visible:
		rects.append(_command_panel.get_global_rect().grow(6.0))
	TouchInput.set_hud_exclusion_rects(rects)


# ------------------------------------------------------------------------------
# CITY SLOT PLANNER MODAL (8-Slot Ring with Adjacency Synergies)
# ------------------------------------------------------------------------------
func _build_city_planner_modal() -> void:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.05, 0.10, 0.74)
	backdrop.visible = false
	_modal_layer.add_child(backdrop)
	_planner_overlay = backdrop

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)

	_planner_card = PanelContainer.new()
	_planner_card.add_theme_stylebox_override("panel", CivCityPlanner.make_modal_panel_style())
	UITheme.clamp_modal_card(_planner_card, Vector2(560.0, 600.0 if LayoutManager.is_portrait else 480.0), 16.0)
	center.add_child(_planner_card)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_theme_constant_override("separation", 8)
	_planner_card.add_child(root_vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	root_vb.add_child(hdr)

	var hdr_ic_tex: Texture2D = AssetLib.icon("city", 22)
	if hdr_ic_tex != null:
		var hdr_ic: TextureRect = TextureRect.new()
		hdr_ic.name = "PlannerHeaderIcon"
		hdr_ic.texture = hdr_ic_tex
		hdr_ic.custom_minimum_size = Vector2(22.0, 22.0)
		hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(hdr_ic)

	_planner_title_lbl = Label.new()
	_planner_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planner_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_planner_title_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	_planner_title_lbl.add_theme_font_size_override("font_size", 19)
	_planner_title_lbl.add_theme_color_override("font_color", Color(0.84, 0.98, 1.0))
	hdr.add_child(_planner_title_lbl)

	var hdr_close_btn: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	hdr_close_btn.tooltip_text = "Schließen"
	hdr_close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_close_btn.pressed.connect(_close_city_planner)
	hdr.add_child(hdr_close_btn)

	root_vb.add_child(CivCityPlanner.make_header_divider())

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	root_vb.add_child(scroll)

	var planner_scroll_pad: MarginContainer = MarginContainer.new()
	planner_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	planner_scroll_pad.add_theme_constant_override("margin_left", 2)
	planner_scroll_pad.add_theme_constant_override("margin_right", 8)
	planner_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(planner_scroll_pad)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	planner_scroll_pad.add_child(vb)

	_planner_stats_lbl = Label.new()
	_planner_stats_lbl.visible = false
	_planner_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_planner_stats_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_planner_stats_lbl.add_theme_font_size_override("font_size", 13)
	_planner_stats_lbl.add_theme_color_override("font_color", Color(0.80, 0.93, 0.99))
	vb.add_child(_planner_stats_lbl)

	var metrics_card: PanelContainer = PanelContainer.new()
	metrics_card.name = "PlannerMetricsCard"
	metrics_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mc_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.024, 0.099, 0.119, 0.74), Color(0.36, 0.88, 0.94, 0.26), 11, 1)
	mc_sb.border_blend = true
	mc_sb.corner_detail = 10
	mc_sb.anti_aliasing = true
	mc_sb.content_margin_left = 10
	mc_sb.content_margin_right = 10
	mc_sb.content_margin_top = 5
	mc_sb.content_margin_bottom = 5
	metrics_card.add_theme_stylebox_override("panel", mc_sb)
	vb.add_child(metrics_card)

	_planner_metrics_flow = HFlowContainer.new()
	_planner_metrics_flow.name = "PlannerMetricsRow"
	_planner_metrics_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planner_metrics_flow.add_theme_constant_override("h_separation", 12)
	_planner_metrics_flow.add_theme_constant_override("v_separation", 4)
	metrics_card.add_child(_planner_metrics_flow)

	_planner_metric_lbls.clear()
	var metric_specs: Array = [
		["income", "gear", "+0 LM/s"],
		["happy", "charm", "0% Glück"],
		["def", "shield", "0 HP"],
		["sb", "gold", "0 LM"],
	]
	for ms: Array in metric_specs:
		var mk: String = str(ms[0])
		var m_ic_name: String = str(ms[1])
		var m_def: String = str(ms[2])
		var m_row: HBoxContainer = HBoxContainer.new()
		m_row.name = "PlannerMetric_" + mk
		m_row.add_theme_constant_override("separation", 5)
		_planner_metrics_flow.add_child(m_row)

		var m_ic: TextureRect = TextureRect.new()
		m_ic.name = "PlannerMetricIcon_" + mk
		m_ic.texture = AssetLib.icon(m_ic_name, 14)
		m_ic.custom_minimum_size = Vector2(14.0, 14.0)
		m_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		m_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		m_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		m_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m_row.add_child(m_ic)

		var m_lbl: Label = Label.new()
		m_lbl.name = "PlannerMetricLabel_" + mk
		m_lbl.text = m_def
		m_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		m_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		m_lbl.add_theme_font_size_override("font_size", 13)
		m_lbl.add_theme_color_override("font_color", Color(0.84, 0.95, 1.0))
		m_row.add_child(m_lbl)
		_planner_metric_lbls[mk] = m_lbl

	var syn_pill: PanelContainer = PanelContainer.new()
	syn_pill.name = "PlannerSynergyPill"
	syn_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sp_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.056, 0.154, 0.185, 0.78), Color(0.95, 0.78, 0.36, 0.34), 10, 1)
	sp_sb.border_blend = true
	sp_sb.corner_detail = 10
	sp_sb.anti_aliasing = true
	sp_sb.content_margin_left = 9
	sp_sb.content_margin_right = 9
	sp_sb.content_margin_top = 4
	sp_sb.content_margin_bottom = 4
	syn_pill.add_theme_stylebox_override("panel", sp_sb)
	vb.add_child(syn_pill)

	var syn_row: HBoxContainer = HBoxContainer.new()
	syn_row.name = "PlannerSynergyRow"
	syn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	syn_row.add_theme_constant_override("separation", 6)
	syn_pill.add_child(syn_row)

	var syn_ic: TextureRect = TextureRect.new()
	syn_ic.name = "PlannerSynergyIcon"
	syn_ic.texture = AssetLib.icon("star", 14)
	syn_ic.custom_minimum_size = Vector2(14.0, 14.0)
	syn_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	syn_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	syn_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	syn_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	syn_row.add_child(syn_ic)

	_planner_synergy_lbl = Label.new()
	_planner_synergy_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planner_synergy_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_planner_synergy_lbl.add_theme_font_size_override("font_size", 12)
	_planner_synergy_lbl.add_theme_color_override("font_color", Color(0.46, 0.92, 0.84))
	_planner_synergy_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	syn_row.add_child(_planner_synergy_lbl)

	# 3x3 ring grid around City Hall:
	# [0] [1] [2]
	# [7] [H] [3]
	# [6] [5] [4]
	_planner_grid = GridContainer.new()
	_planner_grid.columns = 3
	_planner_grid.add_theme_constant_override("h_separation", 6)
	_planner_grid.add_theme_constant_override("v_separation", 6)
	_planner_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(_planner_grid)

	_planner_slot_btns.clear()
	for _k: int in range(CivCityPlanner.SLOT_COUNT):
		_planner_slot_btns.append(null)

	var cell_sz: Vector2 = CivCityPlanner.compute_slot_cell_size(_planner_card.custom_minimum_size.x)
	var ring_map: Array[int] = [0, 1, 2, 7, -1, 3, 6, 5, 4]
	for cell_slot: int in ring_map:
		if cell_slot == -1:
			_planner_hall_pill = PanelContainer.new()
			_planner_hall_pill.name = "PlannerHallPill"
			_planner_hall_pill.custom_minimum_size = cell_sz
			var hall_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.048, 0.154, 0.185, 0.92), Color(0.42, 0.88, 0.96, 0.50), 14, 1)
			var hall_pad_h: int = 6 if cell_sz.x < 105.0 else 8
			hall_sb.content_margin_left = hall_pad_h
			hall_sb.content_margin_right = hall_pad_h
			hall_sb.content_margin_top = 4
			hall_sb.content_margin_bottom = 4
			_planner_hall_pill.add_theme_stylebox_override("panel", hall_sb)
			var hall_vb: VBoxContainer = VBoxContainer.new()
			hall_vb.name = "PlannerHallBox"
			hall_vb.alignment = BoxContainer.ALIGNMENT_CENTER
			hall_vb.add_theme_constant_override("separation", 2)
			hall_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_planner_hall_pill.add_child(hall_vb)
			var hall_ic_tex: Texture2D = AssetLib.icon("star", 18)
			if hall_ic_tex != null:
				var hall_ic: TextureRect = TextureRect.new()
				hall_ic.name = "PlannerHallIcon"
				hall_ic.texture = hall_ic_tex
				hall_ic.custom_minimum_size = Vector2(18.0, 18.0)
				hall_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				hall_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				hall_ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				hall_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hall_vb.add_child(hall_ic)
			var h_lbl: Label = Label.new()
			h_lbl.name = "Label"
			h_lbl.text = "RATHAUS"
			h_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
			h_lbl.add_theme_font_size_override("font_size", 12 if cell_sz.x < 105.0 else 14)
			h_lbl.add_theme_color_override("font_color", Color(0.84, 0.98, 1.0))
			h_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			h_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			h_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hall_vb.add_child(h_lbl)
			_planner_grid.add_child(_planner_hall_pill)
		else:
			var sb: Button = UITheme.make_button("Slot %d" % (cell_slot + 1), UITheme.ACCENT_CYAN, cell_sz)
			sb.clip_text = true
			CivCityPlanner.apply_glass_button_style(sb, "empty", false, 8, 6)
			var captured_idx: int = cell_slot
			sb.pressed.connect(func() -> void:
				_planner_selected_slot = captured_idx
				_refresh_city_planner()
			)
			_planner_grid.add_child(sb)
			_planner_slot_btns[cell_slot] = sb

	# Building Palette Row
	var pal_row: HFlowContainer = HFlowContainer.new()
	pal_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pal_row.add_theme_constant_override("h_separation", 5)
	pal_row.add_theme_constant_override("v_separation", 6)
	vb.add_child(pal_row)

	var pal_specs: Array[Array] = [
		["Haus (350)", "house", "city", Vector2(92.0, 44.0)],
		["Fabrik (550)", "factory", "gear", Vector2(98.0, 44.0)],
		["Park (450)", "entertainment", "leaf", Vector2(90.0, 44.0)],
		["Turm (400)", "turret", "shield", Vector2(90.0, 44.0)],
		["Abriss (+150)", "empty", "close", Vector2(100.0, 44.0)],
	]
	for spec: Array in pal_specs:
		var p_txt: String = str(spec[0])
		var p_kind: String = str(spec[1])
		var p_icon: String = str(spec[2])
		var p_sz: Vector2 = spec[3] as Vector2
		var p_style_key: String = "demolish" if p_kind == "empty" else p_kind
		var pb: Button = UITheme.make_secondary_button(p_txt, p_sz, p_icon)
		pb.add_theme_font_override("font", UITheme.get_ui_font(700))
		pb.add_theme_font_size_override("font_size", 12)
		pb.add_theme_constant_override("h_separation", 4)
		CivCityPlanner.apply_glass_button_style(pb, p_style_key, false, 7, 5)
		pb.pressed.connect(func() -> void: _place_slot_building(p_kind))
		pal_row.add_child(pb)

	# Footer
	var foot: HFlowContainer = HFlowContainer.new()
	foot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_theme_constant_override("h_separation", 8)
	foot.add_theme_constant_override("v_separation", 6)
	vb.add_child(foot)

	var ed_btn: Button = UITheme.make_primary_button("Gebäude-Editor", Vector2(150.0, 44.0), "build")
	ed_btn.add_theme_font_override("font", UITheme.get_ui_font(700))
	ed_btn.add_theme_font_size_override("font_size", 14)
	ed_btn.pressed.connect(func() -> void: GameState.open_editor("building", GameState.Stage.CIV))
	foot.add_child(ed_btn)

	var close_btn: Button = UITheme.make_secondary_button("Schließen", Vector2(120.0, 44.0), "close")
	close_btn.add_theme_font_override("font", UITheme.get_ui_font(700))
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.pressed.connect(_close_city_planner)
	foot.add_child(close_btn)

	_update_planner_modal_layout()


func _update_planner_modal_layout() -> void:
	if _planner_card == null or not is_instance_valid(_planner_card):
		return
	UITheme.clamp_modal_card(_planner_card, Vector2(560.0, 600.0 if LayoutManager.is_portrait else 480.0), 16.0)
	var cell_sz: Vector2 = CivCityPlanner.compute_slot_cell_size(_planner_card.custom_minimum_size.x)
	var slot_font_sz: int = 12 if cell_sz.x < 105.0 else 14
	if _planner_hall_pill != null and is_instance_valid(_planner_hall_pill):
		_planner_hall_pill.custom_minimum_size = cell_sz
		var hall_sb: StyleBoxFlat = _planner_hall_pill.get_theme_stylebox("panel") as StyleBoxFlat
		if hall_sb != null:
			var hall_pad_h: int = 6 if cell_sz.x < 105.0 else 8
			hall_sb.content_margin_left = hall_pad_h
			hall_sb.content_margin_right = hall_pad_h
		var h_lbl: Label = _planner_hall_pill.find_child("Label", true, false) as Label
		if h_lbl != null and is_instance_valid(h_lbl):
			h_lbl.add_theme_font_size_override("font_size", slot_font_sz)
	for sb: Button in _planner_slot_btns:
		if sb != null and is_instance_valid(sb):
			sb.custom_minimum_size = cell_sz
			sb.add_theme_font_size_override("font_size", slot_font_sz)


func _open_city_planner(city_idx: int) -> void:
	if city_idx < 0 or city_idx >= _cities.size() or not is_instance_valid(_planner_overlay):
		return
	if _diplo_overlay != null and is_instance_valid(_diplo_overlay):
		_diplo_overlay.visible = false
	if _council_overlay != null and is_instance_valid(_council_overlay):
		_council_overlay.visible = false
	_planner_city_idx = city_idx
	_planner_selected_slot = 0
	_planner_overlay.visible = true
	TouchInput.set_gameplay_capture(false)
	_update_planner_modal_layout()
	_refresh_city_planner()


func _close_city_planner() -> void:
	if _planner_overlay != null and is_instance_valid(_planner_overlay):
		if _planner_overlay.visible and _planner_city_idx == 0 and SharedWorldManager.online_enabled and _town_wait < 0.0:
			SharedWorldManager.ask_server("/v1/town/sync", {"slots": _cities[0]["slots"]})
		_planner_overlay.visible = false
	if not _is_modal_open() and not _transitioning_to_space:
		TouchInput.set_gameplay_capture(true)
		_sync_touch_input_layout()


func _refresh_city_planner() -> void:
	if _planner_city_idx < 0 or _planner_city_idx >= _cities.size():
		return
	if not is_instance_valid(_planner_title_lbl) or not is_instance_valid(_planner_stats_lbl) or not is_instance_valid(_planner_synergy_lbl):
		return
	_recompute_all_city_stats()
	var c: Dictionary = _cities[_planner_city_idx]
	var slots_v: Variant = c.get("slots", [])
	var slots: Array = slots_v as Array if slots_v is Array else []
	_planner_selected_slot = clampi(_planner_selected_slot, 0, maxi(0, CivCityPlanner.SLOT_COUNT - 1))
	var turrets: int = maxi(0, int(c.get("turrets", 0)))
	_planner_title_lbl.text = "Stadtplaner: %s (Slot %d)" % [str(c.get("name", "Stadt")), _planner_selected_slot + 1]
	var inc_i: int = int(round(maxf(0.0, _sanitize_finite(c.get("income_per_sec", 0.0), 0.0))))
	var hap_i: int = int(round(clampf(_sanitize_finite(c.get("happiness", 0.0), 0.0), 0.0, 1.0) * 100.0))
	var hp_i: int = int(round(maxf(0.0, _sanitize_finite(c.get("max_hp", 0.0), 0.0))))
	var t_lbl: String = _turret_label(turrets)
	_planner_stats_lbl.text = "Einkommen: +%d LM/s · Glück: %d%% · Abwehr: %d HP (%s) · LM: %d" % [
		inc_i, hap_i, hp_i, t_lbl, GameState.sporebucks
	]
	var is_narrow_m: bool = LayoutManager.is_narrow_phone()
	var m_vals: Dictionary = {
		"income": "+%d LM/s" % inc_i,
		"happy": "%d%% Glück" % hap_i,
		"def": "%d HP (%s)" % [hp_i, t_lbl],
		"sb": "%d LM" % GameState.sporebucks,
	}
	for mk: String in m_vals.keys():
		var ml: Label = _planner_metric_lbls.get(mk, null) as Label
		if ml != null and is_instance_valid(ml):
			ml.text = str(m_vals[mk])
			ml.add_theme_font_size_override("font_size", 12 if is_narrow_m else 13)
	_planner_synergy_lbl.text = "Synergien: %s" % str(c.get("synergy_text", ""))
	_planner_synergy_lbl.add_theme_color_override("font_color", CivCityPlanner.get_synergy_color(c))

	var slot_icons: Dictionary = {
		"house": "city",
		"factory": "gear",
		"entertainment": "leaf",
		"turret": "shield",
	}
	var is_narrow: bool = LayoutManager.is_narrow_phone()
	var ic_sz: int = 14 if is_narrow else 16
	for i: int in range(CivCityPlanner.SLOT_COUNT):
		if i >= _planner_slot_btns.size() or i >= slots.size():
			break
		var btn: Button = _planner_slot_btns[i]
		if btn == null or not is_instance_valid(btn):
			continue
		var kind: String = str(slots[i])
		var lbl: String = str(CivCityPlanner.BUILDING_LABELS.get(kind, "Frei"))
		var ic_name: String = str(slot_icons.get(kind, ""))
		btn.text = "%d: %s" % [i + 1, lbl]
		btn.icon = AssetLib.icon(ic_name, ic_sz) if not ic_name.is_empty() else null
		btn.expand_icon = false
		btn.add_theme_constant_override("h_separation", 4)
		btn.add_theme_font_size_override("font_size", 11 if is_narrow else 13)
		btn.modulate = Color.WHITE
		CivCityPlanner.apply_glass_button_style(btn, kind, i == _planner_selected_slot, 5 if is_narrow else 8, 6)


func _place_slot_building(kind: String) -> void:
	if _planner_city_idx < 0 or _planner_city_idx >= _cities.size():
		return
	var c: Dictionary = _cities[_planner_city_idx]
	var slots_v: Variant = c.get("slots", [])
	if not (slots_v is Array):
		return
	var slots: Array = slots_v as Array
	if _planner_selected_slot < 0 or _planner_selected_slot >= slots.size():
		return
	var cur: String = str(slots[_planner_selected_slot])
	if cur == kind:
		return
	if kind == "empty":
		if cur != "empty":
			slots[_planner_selected_slot] = "empty"
			GameState.add_sporebucks(150)
			AudioSynth.play_click()
	else:
		var cost: int = maxi(0, int(CivCityPlanner.BUILDING_COSTS.get(kind, 400)))
		if GameState.sporebucks < cost:
			_set_status("Nicht genug Lumen (%d benötigt)!" % cost)
			return
		GameState.add_sporebucks(-cost)
		slots[_planner_selected_slot] = kind
		AudioSynth.play_build()
		var b_col: Color = CivCityPlanner.BUILDING_COLORS.get(kind, UITheme.ACCENT_CYAN) as Color
		if is_instance_valid(_globe_root):
			_vfx.spawn_spark_burst(_globe_root, c["normal"] as Vector3, b_col, 8)
	CivCityPlanner.rebuild_city_slot_meshes(c, _planner_selected_slot)
	if _planner_selected_slot >= 0 and _planner_selected_slot < _planner_slot_btns.size():
		var sbtn: Button = _planner_slot_btns[_planner_selected_slot]
		if sbtn != null and is_instance_valid(sbtn) and sbtn.is_inside_tree():
			sbtn.pivot_offset = sbtn.size * 0.5
			var btw: Tween = sbtn.create_tween()
			sbtn.scale = Vector2(0.86, 0.86)
			btw.tween_property(sbtn, "scale", Vector2(1.09, 1.09), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			btw.tween_property(sbtn, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_recompute_all_city_stats()
	_refresh_city_planner()


# ------------------------------------------------------------------------------
# OCEAN-GLASS SPECULAR SHEEN HELPER
# ------------------------------------------------------------------------------
func _attach_glass_sheen(panel: PanelContainer, corner_r: float, sheen_alpha: float = 0.055, rim_alpha: float = 0.28) -> void:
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


# ------------------------------------------------------------------------------
# DIPLOMACY PANEL MODAL (All 6 Rival Nations)
# ------------------------------------------------------------------------------
func _build_diplomacy_modal() -> void:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.05, 0.10, 0.76)
	backdrop.visible = false
	_modal_layer.add_child(backdrop)
	_diplo_overlay = backdrop

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)

	_diplo_card = PanelContainer.new()
	var diplo_sb: StyleBoxFlat = StyleBoxFlat.new()
	diplo_sb.bg_color = Color(0.032, 0.110, 0.132, 0.90)
	diplo_sb.border_color = Color(0.36, 0.95, 0.88, 0.55)
	diplo_sb.set_border_width_all(2)
	diplo_sb.border_blend = true
	diplo_sb.set_corner_radius_all(18)
	diplo_sb.corner_detail = 12
	diplo_sb.anti_aliasing = true
	diplo_sb.anti_aliasing_size = 1.2
	diplo_sb.shadow_color = Color(0.008, 0.066, 0.079, 0.56)
	diplo_sb.shadow_size = 16
	diplo_sb.shadow_offset = Vector2(0.0, 6.0)
	diplo_sb.content_margin_left = 14
	diplo_sb.content_margin_right = 14
	diplo_sb.content_margin_top = 10
	diplo_sb.content_margin_bottom = 10
	_diplo_card.add_theme_stylebox_override("panel", diplo_sb)
	_attach_glass_sheen(_diplo_card, 18.0, 0.055, 0.28)
	var diplo_h: float = 520.0 if LayoutManager.is_portrait else 716.0
	UITheme.clamp_modal_card(_diplo_card, Vector2(720.0, diplo_h), 16.0)
	center.add_child(_diplo_card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	_diplo_card.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vb.add_child(hdr)
	var dip_hdr_tex: Texture2D = AssetLib.icon("diplomacy", 22)
	if dip_hdr_tex != null:
		var dip_hdr_ic: TextureRect = TextureRect.new()
		dip_hdr_ic.name = "DiploHeaderIcon"
		dip_hdr_ic.texture = dip_hdr_tex
		dip_hdr_ic.custom_minimum_size = Vector2(22.0, 22.0)
		dip_hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		dip_hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		dip_hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dip_hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(dip_hdr_ic)
	var title: Label = Label.new()
	title.text = "Diplomatie – 6 Rivalen-Nationen"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UITheme.get_display_font(650))
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color(0.84, 0.98, 1.0))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(title)

	var close_btn: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	close_btn.tooltip_text = "Schließen"
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(_close_diplomacy_panel)
	hdr.add_child(close_btn)

	var hdr_div: ColorRect = ColorRect.new()
	hdr_div.custom_minimum_size = Vector2(0.0, 2.0)
	hdr_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_div.color = Color(0.36, 0.95, 0.88, 0.30)
	vb.add_child(hdr_div)

	_diplo_scroll = ScrollContainer.new()
	_diplo_scroll.custom_minimum_size = Vector2(0.0, 160.0)
	_diplo_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diplo_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_diplo_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_diplo_scroll)

	var diplo_scroll_pad: MarginContainer = MarginContainer.new()
	diplo_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diplo_scroll_pad.add_theme_constant_override("margin_left", 2)
	diplo_scroll_pad.add_theme_constant_override("margin_right", 8)
	diplo_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	_diplo_scroll.add_child(diplo_scroll_pad)

	_diplo_list_box = VBoxContainer.new()
	_diplo_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diplo_list_box.add_theme_constant_override("separation", 8)
	diplo_scroll_pad.add_child(_diplo_list_box)


func _update_diplo_modal_layout() -> void:
	if _diplo_card != null and is_instance_valid(_diplo_card):
		var diplo_h: float = 520.0 if LayoutManager.is_portrait else 716.0
		UITheme.clamp_modal_card(_diplo_card, Vector2(720.0, diplo_h), 16.0)


func _open_diplomacy_panel() -> void:
	if not is_instance_valid(_diplo_overlay):
		return
	if _planner_overlay != null and is_instance_valid(_planner_overlay):
		_planner_overlay.visible = false
	if _council_overlay != null and is_instance_valid(_council_overlay):
		_council_overlay.visible = false
	_diplo_overlay.visible = true
	TouchInput.set_gameplay_capture(false)
	_update_diplo_modal_layout()
	_refresh_diplomacy_list()


func _close_diplomacy_panel() -> void:
	if _diplo_overlay != null and is_instance_valid(_diplo_overlay):
		_diplo_overlay.visible = false
	if not _is_modal_open() and not _transitioning_to_space:
		TouchInput.set_gameplay_capture(true)
		_sync_touch_input_layout()


func _refresh_diplomacy_list() -> void:
	if _diplo_list_box == null or not is_instance_valid(_diplo_list_box):
		return
	for ch: Node in _diplo_list_box.get_children():
		ch.queue_free()

	for i: int in range(1, _cities.size()):
		var c: Dictionary = _cities[i]
		var row_card: PanelContainer = PanelContainer.new()
		row_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st_str: String = str(c["diplomacy_status"])
		var st_col: Color = CivDiplomacy.status_color(st_str)
		var row_border_a: float = 0.38 if st_col == UITheme.TEXT_MUTED else 0.58
		var row_sb: StyleBoxFlat = StyleBoxFlat.new()
		row_sb.bg_color = Color(0.032, 0.099, 0.119, 0.86)
		row_sb.border_color = Color(st_col.r, st_col.g, st_col.b, minf(st_col.a, row_border_a))
		row_sb.set_border_width_all(2)
		row_sb.border_blend = true
		row_sb.set_corner_radius_all(12)
		row_sb.corner_detail = 12
		row_sb.anti_aliasing = true
		row_sb.anti_aliasing_size = 1.2
		row_sb.shadow_color = Color(0.01, 0.05, 0.11, 0.36)
		row_sb.shadow_size = 8
		row_sb.shadow_offset = Vector2(0.0, 3.0)
		row_sb.content_margin_left = 12
		row_sb.content_margin_right = 12
		row_sb.content_margin_top = 8
		row_sb.content_margin_bottom = 8
		row_card.add_theme_stylebox_override("panel", row_sb)
		_diplo_list_box.add_child(row_card)

		var rvb: VBoxContainer = VBoxContainer.new()
		rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rvb.add_theme_constant_override("separation", 6)
		row_card.add_child(rvb)

		var top: HBoxContainer = HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		rvb.add_child(top)
		var style_key: String = str(c.get("style", ""))
		var style_ic: String = "combat" if style_key == "military" else ("gold" if style_key == "economic" else ("charm" if style_key == "religious" else "planet"))
		var style_tex: Texture2D = AssetLib.icon(style_ic, 16)
		if style_tex != null:
			var n_ic: TextureRect = TextureRect.new()
			n_ic.name = "NationStyleIcon"
			n_ic.texture = style_tex
			n_ic.custom_minimum_size = Vector2(16.0, 16.0)
			n_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			n_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			n_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			n_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top.add_child(n_ic)
		var name_lbl: Label = Label.new()
		var owner_handle: String = str(c.get("owner_handle", "")).strip_edges()
		var owner_badge: String = " · %s" % owner_handle if not owner_handle.is_empty() else ""
		name_lbl.text = "%s (%s)%s" % [str(c["name"]), CivDiplomacy.style_label(str(c["style"])), owner_badge]
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name_lbl)

		var badge: PanelContainer = PanelContainer.new()
		badge.name = "DiploStatusBadge"
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge_sb: StyleBoxFlat = StyleBoxFlat.new()
		badge_sb.bg_color = Color(st_col.r * 0.22, st_col.g * 0.22, st_col.b * 0.22, 0.88)
		badge_sb.border_color = Color(st_col.r, st_col.g, st_col.b, 0.62)
		badge_sb.set_border_width_all(1)
		badge_sb.border_blend = true
		badge_sb.set_corner_radius_all(9)
		badge_sb.corner_detail = 8
		badge_sb.anti_aliasing = true
		badge_sb.content_margin_left = 8.0
		badge_sb.content_margin_right = 8.0
		badge_sb.content_margin_top = 1.0
		badge_sb.content_margin_bottom = 1.0
		badge.add_theme_stylebox_override("panel", badge_sb)
		var badge_lbl: Label = Label.new()
		badge_lbl.name = "DiploStatusLabel"
		badge_lbl.text = CivDiplomacy.status_label(st_str)
		badge_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		badge_lbl.add_theme_font_size_override("font_size", 11)
		badge_lbl.add_theme_color_override("font_color", st_col.lerp(Color.WHITE, 0.35))
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(badge_lbl)
		top.add_child(badge)

		var rel_val: float = clampf(_sanitize_finite(c.get("relation", 0.0), 0.0), -100.0, 100.0)
		var rel_lbl: Label = Label.new()
		rel_lbl.text = "%+d" % int(round(rel_val))
		rel_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		rel_lbl.add_theme_font_size_override("font_size", 14)
		rel_lbl.add_theme_color_override("font_color", CivDiplomacy.relation_color(rel_val))
		top.add_child(rel_lbl)

		# Ocean-Glass Relation Bar (-100..+100)
		var bar: ProgressBar = ProgressBar.new()
		bar.min_value = -100.0
		bar.max_value = 100.0
		bar.value = rel_val
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0.0, 10.0)
		var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
		bar_bg.bg_color = Color(0.040, 0.121, 0.145, 0.90)
		bar_bg.border_color = Color(0.46, 0.80, 0.96, 0.24)
		bar_bg.set_border_width_all(1)
		bar_bg.border_blend = true
		bar_bg.set_corner_radius_all(5)
		bar_bg.corner_detail = 8
		bar_bg.anti_aliasing = true
		bar_bg.set_content_margin_all(0.0)
		bar.add_theme_stylebox_override("background", bar_bg)
		var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
		bar_fill.bg_color = Color(0.86, 0.38, 0.42, 0.92) if rel_val < 0.0 else Color(UITheme.ACCENT_GREEN.r, UITheme.ACCENT_GREEN.g, UITheme.ACCENT_GREEN.b, 0.92)
		bar_fill.set_corner_radius_all(5)
		bar_fill.corner_detail = 8
		bar_fill.anti_aliasing = true
		bar_fill.set_content_margin_all(0.0)
		bar.add_theme_stylebox_override("fill", bar_fill)
		rvb.add_child(bar)

		if str(c["owner"]) != "player":
			var act_row: HFlowContainer = HFlowContainer.new()
			act_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			act_row.add_theme_constant_override("h_separation", 6)
			act_row.add_theme_constant_override("v_separation", 6)
			rvb.add_child(act_row)

			var ci: int = i
			var c_stat: String = str(c.get("diplomacy_status", "neutral"))
			var gift_price: int = CivRules.gift_cost(maxi(0, int(c.get("gifts", 0))))
			var b_gift: Button = UITheme.make_secondary_button("Geschenk (%d)" % gift_price, Vector2(0.0, 44.0), "charm")
			_style_compact_diplo_button(b_gift)
			b_gift.pressed.connect(func() -> void: _on_diplo_action(ci, "gift"))
			act_row.add_child(b_gift)

			var trade_ready: bool = c_stat == "neutral" and rel_val >= 10.0
			var trade_txt: String = "Handelspakt" if c_stat == "trade" else ("Handel" if trade_ready else "Handel (10+)")
			var b_trade: Button = UITheme.make_secondary_button(trade_txt, Vector2(0.0, 44.0), "gold")
			_style_compact_diplo_button(b_trade)
			b_trade.tooltip_text = "Aktiver Handelspakt" if c_stat == "trade" else "Benötigt Beziehung ≥ +10"
			if c_stat == "neutral" and not trade_ready:
				b_trade.modulate = Color(0.76, 0.82, 0.88, 0.85)
			b_trade.pressed.connect(func() -> void: _on_diplo_action(ci, "trade"))
			act_row.add_child(b_trade)

			var ally_ready: bool = c_stat != "allied" and rel_val >= 55.0
			var ally_txt: String = "Verbündet" if c_stat == "allied" else ("Allianz" if ally_ready else "Allianz (55+)")
			var b_ally: Button = UITheme.make_primary_button(ally_txt, Vector2(0.0, 44.0), "diplomacy") if ally_ready else UITheme.make_secondary_button(ally_txt, Vector2(0.0, 44.0), "diplomacy")
			_style_compact_diplo_button(b_ally)
			b_ally.tooltip_text = "Bereits verbündet" if c_stat == "allied" else "Benötigt Beziehung ≥ +55"
			if c_stat != "allied" and not ally_ready:
				b_ally.modulate = Color(0.76, 0.82, 0.88, 0.85)
			b_ally.pressed.connect(func() -> void: _on_diplo_action(ci, "alliance"))
			act_row.add_child(b_ally)

			var b_sur: Button = UITheme.make_secondary_button("Kapitulation", Vector2(0.0, 44.0), "shield")
			_style_compact_diplo_button(b_sur)
			b_sur.pressed.connect(func() -> void: _on_diplo_action(ci, "surrender"))
			act_row.add_child(b_sur)

			var b_war: Button = UITheme.make_danger_button("Krieg", Vector2(0.0, 44.0), "combat")
			_style_compact_diplo_button(b_war)
			b_war.pressed.connect(func() -> void: _on_diplo_action(ci, "war"))
			act_row.add_child(b_war)


func _style_compact_diplo_button(btn: Button) -> void:
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_constant_override("h_separation", 5)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme._set_bare_styles(btn, 10.0, 5.0)


func _on_diplo_action(ci: int, action: String) -> void:
	if ci < 1 or ci >= _cities.size():
		return
	var c: Dictionary = _cities[ci]
	var res: Dictionary = {}
	if action == "gift":
		var given: int = maxi(0, int(c.get("gifts", 0)))
		var gift_price: int = CivRules.gift_cost(given)
		if GameState.sporebucks < gift_price:
			_set_status("%d Lumen für ein Geschenk benötigt!" % gift_price)
			return
		var trait_b: Dictionary = GameState.get_consequence_passive_bonuses()
		var envoy_mult: float = 1.5 if _has_law("envoys") else 1.0
		res = CivDiplomacy.apply_gift(c, _sanitize_finite(trait_b.get("diplomacy_bonus", 0.0), 0.0), envoy_mult)
		if bool(res.get("ok", false)):
			c["gifts"] = given + 1
			GameState.add_sporebucks(-gift_price)
			SharedWorldManager.report_encounter(str(c.get("player_id", "")), "gift")
			AudioSynth.play_dna()
	elif action == "trade":
		res = CivDiplomacy.apply_trade_pact(c)
		if bool(res.get("ok", false)):
			var tn: Vector3 = c["normal"] as Vector3
			if is_instance_valid(_globe_root) and not _cities.is_empty():
				_vfx.spawn_trade_route_fx(_globe_root, _cities[0]["normal"] as Vector3, tn)
			_spawn_world_floating_text(tn * (CivGlobeNav.surface_radius_at(tn) + 1.55), "Handelsroute!", Color(1.0, 0.88, 0.34), 21, true)
			var ch_done_tr: bool = GameState.record_challenge_progress("civ_trade_empire", 1)
			if ch_done_tr:
				AudioSynth.play_milestone()
				_spawn_world_floating_text(tn * (CivGlobeNav.surface_radius_at(tn) + 2.2), "Challenge!", UITheme.ACCENT_AMBER, 20, true)
			AudioSynth.play_dna()
	elif action == "alliance":
		res = CivDiplomacy.apply_alliance(c)
		if bool(res.get("ok", false)):
			SharedWorldManager.report_encounter(str(c.get("player_id", "")), "befriended")
			if is_instance_valid(_globe_root) and not _cities.is_empty():
				_vfx.spawn_trade_route_fx(_globe_root, _cities[0]["normal"] as Vector3, c["normal"] as Vector3)
			AudioSynth.play_evolve()
	elif action == "surrender":
		if _council_due():
			_show_council_gate_status()
			return
		var before_owned: int = _count_player_cities()
		var c_st: String = str(c.get("diplomacy_status", "neutral"))
		var c_rel: float = clampf(_sanitize_finite(c.get("relation", 0.0), 0.0), -100.0, 100.0)
		var c_max_hp: float = maxf(1.0, _sanitize_finite(c.get("max_hp", 140.0), 140.0))
		var c_hp: float = maxf(0.0, _sanitize_finite(c.get("hp", c_max_hp), c_max_hp))
		var c_trade: float = clampf(_sanitize_finite(c.get("trade", 0.0), 0.0), 0.0, 100.0)
		var c_conv: float = clampf(_sanitize_finite(c.get("convert", 0.0), 0.0), 0.0, 100.0)
		var by_pressure: bool = (c_hp <= maxf(60.0, c_max_hp * 0.20)) or (c_trade >= 85.0) or (c_conv >= 85.0)
		# Peaceful surrender requires a lasting alliance, without punishing early asks.
		if not by_pressure and before_owned >= 3 and c_st != "war" and (c_st == "allied" or c_rel >= 75.0):
			var c_name: String = str(c.get("name", "Stadt"))
			if c_st != "allied":
				_set_status("%s schließt sich nur Verbündeten an." % c_name)
				return
			var need_sec: float = CivRules.friend_seconds(_won_cities())
			var ally_t: float = maxf(0.0, _sanitize_finite(c.get("ally_time", 0.0), 0.0))
			if ally_t < need_sec:
				var rem: int = maxi(1, int(ceil(need_sec - ally_t)))
				_set_status("%s will das Bündnis erst kennenlernen: noch %d Sekunden." % [c_name, rem])
				return
		res = CivDiplomacy.apply_demand_surrender(c, before_owned)
		if bool(res.get("ok", false)) and bool(res.get("captured", false)):
			_capture_city(ci, str(res.get("path", "economic")))
			if before_owned < SUPERWEAPON_UNLOCK_CITIES and _count_player_cities() == SUPERWEAPON_UNLOCK_CITIES:
				res["msg"] = "%s · Superkräfte freigeschaltet!" % str(res.get("msg", ""))
	elif action == "war":
		res = CivDiplomacy.apply_declare_war(c)
		if bool(res.get("ok", false)):
			AudioSynth.play_bite()

	var msg: String = str(res.get("msg", "")).strip_edges()
	if not msg.is_empty():
		_set_status(msg)
	_recompute_all_city_stats()
	_refresh_diplomacy_list()


# ------------------------------------------------------------------------------
# WORLD COUNCIL MODAL (Law Choice after Cities 1..4)
# ------------------------------------------------------------------------------
func _build_council_modal() -> void:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.05, 0.10, 0.74)
	backdrop.visible = false
	_modal_layer.add_child(backdrop)
	_council_overlay = backdrop

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)

	_council_card = PanelContainer.new()
	_council_card.name = "CouncilPanel"
	_council_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_council_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var council_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.099, 0.119, 0.92), Color(0.95, 0.72, 0.22, 0.62), 18, 2)
	council_sb.bg_color = Color(0.032, 0.099, 0.119, 0.92)
	council_sb.border_color = Color(0.95, 0.72, 0.22, 0.62)
	council_sb.set_border_width_all(2)
	council_sb.border_blend = true
	UITheme._apply_drop_shape(council_sb, 18)
	council_sb.corner_detail = 12
	council_sb.anti_aliasing = true
	council_sb.anti_aliasing_size = 1.2
	council_sb.shadow_color = Color(0.008, 0.066, 0.079, 0.56)
	council_sb.shadow_size = 16
	council_sb.shadow_offset = Vector2(0.0, 6.0)
	council_sb.content_margin_left = 12
	council_sb.content_margin_right = 12
	council_sb.content_margin_top = 8
	council_sb.content_margin_bottom = 8
	_council_card.add_theme_stylebox_override("panel", council_sb)
	_attach_glass_sheen(_council_card, 18.0, 0.055, 0.28)
	center.add_child(_council_card)

	var council_v: VBoxContainer = VBoxContainer.new()
	council_v.add_theme_constant_override("separation", 6)
	_council_card.add_child(council_v)

	var council_hdr: HBoxContainer = HBoxContainer.new()
	council_hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	council_hdr.add_theme_constant_override("separation", 8)
	council_v.add_child(council_hdr)

	var council_ic_tex: Texture2D = AssetLib.icon("star", 18)
	if council_ic_tex != null:
		var council_ic: TextureRect = TextureRect.new()
		council_ic.name = "CouncilHeaderIcon"
		council_ic.texture = council_ic_tex
		council_ic.custom_minimum_size = Vector2(18.0, 18.0)
		council_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		council_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		council_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		council_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		council_hdr.add_child(council_ic)

	var council_title: Label = Label.new()
	council_title.text = "Weltrat"
	council_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	council_title.add_theme_font_override("font", UITheme.get_display_font(650))
	council_title.add_theme_color_override("font_color", UITheme.ACCENT_AMBER)
	council_title.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.65))
	council_title.add_theme_constant_override("outline_size", 2)
	council_title.add_theme_font_size_override("font_size", 15)
	council_hdr.add_child(council_title)

	var council_close: Button = UITheme.make_round_button("", UITheme.ACCENT_RED, 28.0, "close")
	council_close.pressed.connect(func() -> void: _set_council_panel_open(false))
	council_hdr.add_child(council_close)

	var council_div: ColorRect = ColorRect.new()
	council_div.custom_minimum_size = Vector2(0.0, 2.0)
	council_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	council_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	council_div.color = Color(0.95, 0.72, 0.22, 0.34)
	council_v.add_child(council_div)

	_council_info_lbl = Label.new()
	_council_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_council_info_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_council_info_lbl.add_theme_color_override("font_color", Color(0.86, 0.96, 0.99, 0.96))
	_council_info_lbl.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.55))
	_council_info_lbl.add_theme_constant_override("outline_size", 1)
	_council_info_lbl.add_theme_font_size_override("font_size", 12)
	council_v.add_child(_council_info_lbl)

	_council_option_btns.clear()
	for oi: int in range(2):
		var accent_col: Color = UITheme.ACCENT_AMBER if oi == 0 else UITheme.ACCENT_CYAN
		var opt_btn: Button = UITheme.make_button("", accent_col, Vector2(264.0, 48.0), "star")
		opt_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt_btn.clip_text = true
		opt_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UITheme._set_bare_styles(opt_btn, 10.0, 5.0)
		opt_btn.add_theme_font_override("font", UITheme.get_ui_font(600))
		opt_btn.add_theme_font_size_override("font_size", 12)
		opt_btn.pressed.connect(func() -> void:
			var lid: String = str(opt_btn.get_meta("law_id", ""))
			if not lid.is_empty():
				_hold_council(lid)
		)
		council_v.add_child(opt_btn)
		_council_option_btns.append(opt_btn)

	_update_council_modal_layout()


func _update_council_modal_layout() -> void:
	if _council_card != null and is_instance_valid(_council_card):
		UITheme.clamp_modal_card(_council_card, Vector2(296.0, 0.0), 12.0)


func _is_council_open() -> bool:
	return _council_overlay != null and is_instance_valid(_council_overlay) and _council_overlay.visible


func _on_space_orb_pressed() -> void:
	if _transitioning_to_space:
		return
	if _council_due():
		_set_council_panel_open(not _is_council_open())
		return
	_finish_civ_stage()


func _set_council_panel_open(open: bool) -> void:
	var show: bool = open and _council_due() and not _transitioning_to_space
	if _council_overlay != null and is_instance_valid(_council_overlay):
		if show:
			if _planner_overlay != null and is_instance_valid(_planner_overlay):
				_planner_overlay.visible = false
			if _diplo_overlay != null and is_instance_valid(_diplo_overlay):
				_diplo_overlay.visible = false
			_update_council_modal_layout()
			_refresh_council_panel()
		_council_overlay.visible = show
	if show:
		TouchInput.set_gameplay_capture(false)
	elif not _is_modal_open() and not _transitioning_to_space:
		TouchInput.set_gameplay_capture(true)
		_sync_touch_input_layout()


func _refresh_council_panel() -> void:
	if _council_card == null or not is_instance_valid(_council_card):
		return
	var held: int = _laws.size()
	var cost: int = CivRules.council_cost(held)
	var need_pct: int = int(round(CivRules.council_happiness(held) * 100.0))
	var cur_pct: int = int(round(_average_happiness() * 100.0))
	if _council_info_lbl != null and is_instance_valid(_council_info_lbl):
		_council_info_lbl.text = "%d Lumen · Glück %d %% (nötig %d %%)" % [cost, cur_pct, need_pct]
		# The status line lies behind the panel, so a missing condition has to show here.
		var ready: bool = GameState.sporebucks >= cost and _average_happiness() + 0.0001 >= CivRules.council_happiness(held)
		_council_info_lbl.add_theme_color_override("font_color", Color(0.86, 0.96, 0.99, 0.96) if ready else UITheme.ACCENT_AMBER)
	var options: Array[String] = _council_options()
	var law_icons: Dictionary = {
		"roads": "vehicle",
		"stores": "gold",
		"blades": "combat",
		"markets": "diplomacy",
		"walls": "shield",
		"envoys": "charm",
		"yards": "build",
		"festivals": "star",
	}
	for i: int in range(_council_option_btns.size()):
		var btn: Button = _council_option_btns[i]
		if btn == null or not is_instance_valid(btn):
			continue
		if i < options.size():
			var lid: String = options[i]
			var info: Dictionary = CivRules.LAWS.get(lid, {}) as Dictionary
			btn.text = "%s\n%s" % [str(info.get("name", lid)), str(info.get("text", ""))]
			btn.set_meta("law_id", lid)
			var ic_tex: Texture2D = AssetLib.icon(str(law_icons.get(lid, "star")), 20)
			if ic_tex != null:
				btn.icon = ic_tex
			btn.visible = true
		else:
			btn.visible = false


# ------------------------------------------------------------------------------
# SMOOTH PLANET UNIFICATION -> SPACE STAGE TRANSITION
# ------------------------------------------------------------------------------
func _build_transition_banner() -> void:
	_transition_banner_wrap = CenterContainer.new()
	_transition_banner_wrap.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_transition_banner_wrap.offset_top = 152.0
	_transition_banner_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_banner_wrap.visible = false
	_modal_layer.add_child(_transition_banner_wrap)

	_transition_banner = PanelContainer.new()
	var banner_sb: StyleBoxFlat = StyleBoxFlat.new()
	banner_sb.bg_color = Color(0.032, 0.110, 0.132, 0.92)
	banner_sb.border_color = Color(0.36, 0.95, 0.88, 0.62)
	banner_sb.set_border_width_all(2)
	banner_sb.border_blend = true
	banner_sb.set_corner_radius_all(18)
	banner_sb.corner_detail = 12
	banner_sb.anti_aliasing = true
	banner_sb.anti_aliasing_size = 1.2
	banner_sb.shadow_color = Color(0.008, 0.066, 0.079, 0.56)
	banner_sb.shadow_size = 14
	banner_sb.shadow_offset = Vector2(0.0, 5.0)
	banner_sb.content_margin_left = 16
	banner_sb.content_margin_right = 16
	banner_sb.content_margin_top = 10
	banner_sb.content_margin_bottom = 10
	_transition_banner.add_theme_stylebox_override("panel", banner_sb)
	_attach_glass_sheen(_transition_banner, 18.0, 0.055, 0.28)
	_transition_banner.visible = false
	UITheme.clamp_modal_card(_transition_banner, Vector2(580.0, 56.0), 16.0)
	var is_nar_tb: bool = LayoutManager.is_narrow_phone()
	var tb_row: HBoxContainer = HBoxContainer.new()
	tb_row.name = "TransitionBannerRow"
	tb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tb_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL if is_nar_tb else Control.SIZE_SHRINK_CENTER
	tb_row.add_theme_constant_override("separation", 10)
	tb_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_banner.add_child(tb_row)
	var tb_ic_tex: Texture2D = AssetLib.icon("ufo", 24)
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
	var lbl: Label = Label.new()
	lbl.name = "BannerLabel"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if is_nar_tb else TextServer.AUTOWRAP_OFF
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL if is_nar_tb else Control.SIZE_SHRINK_CENTER
	lbl.custom_minimum_size = Vector2(120.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 18 if is_nar_tb else 21)
	lbl.add_theme_color_override("font_color", UITheme.ACCENT_GREEN)
	lbl.text = "PLANET VEREINT! Start in die Weltraumphase..."
	tb_row.add_child(lbl)
	_transition_banner_wrap.add_child(_transition_banner)


func _update_transition_banner_layout() -> void:
	if _transition_banner != null and is_instance_valid(_transition_banner):
		UITheme.clamp_modal_card(_transition_banner, Vector2(580.0, 56.0), 16.0)


func _finish_civ_stage() -> void:
	if _transitioning_to_space or _cities.is_empty() or not is_instance_valid(_globe_root):
		return
	var missing: int = _cities.size() - _count_player_cities()
	if missing > 0:
		AudioSynth.play_click()
		_set_status("Das Raumschiff braucht einen vereinten Planeten: Noch %s." % ("1 Stadt" if missing == 1 else "%d Städte" % missing))
		return
	if GameState.sporebucks < CivRules.LAUNCH_COST:
		AudioSynth.play_click()
		_set_status("Der Start kostet %d Lumen. Dir fehlen noch %d." % [CivRules.LAUNCH_COST, CivRules.LAUNCH_COST - GameState.sporebucks])
		return
	GameState.add_sporebucks(-CivRules.LAUNCH_COST)
	if _planner_overlay != null and is_instance_valid(_planner_overlay):
		_planner_overlay.visible = false
	if _diplo_overlay != null and is_instance_valid(_diplo_overlay):
		_diplo_overlay.visible = false
	if _council_overlay != null and is_instance_valid(_council_overlay):
		_council_overlay.visible = false
	if _info_pill != null and is_instance_valid(_info_pill):
		_info_pill.visible = false

	_transitioning_to_space = true
	_transition_t = 0.0
	TouchInput.set_gameplay_capture(false)
	if _transition_banner_wrap != null and is_instance_valid(_transition_banner_wrap):
		_transition_banner_wrap.visible = true
	if _transition_banner != null and is_instance_valid(_transition_banner):
		_update_transition_banner_layout()
		_transition_banner.visible = true

	# The ship the player designed ascends from Gloopopolis
	var home_n: Vector3 = _cities[0]["normal"] as Vector3
	_launch_ship = PartMeshFactory.build_creature_actor(GameState.spaceship_dna)
	_launch_ship.scale = Vector3.ONE * 0.72
	_launch_ship.position = home_n * (CivGlobeNav.surface_radius_at(home_n) + 0.95)
	_orient_to_normal(_launch_ship, home_n)
	_globe_root.add_child(_launch_ship)

	var plume: MeshInstance3D = PartMeshFactory._cone(0.35, 1.4, PartMeshFactory.make_solid_material(UITheme.ACCENT_CYAN, 0.1, 0.0, UITheme.ACCENT_CYAN))
	plume.position = Vector3(0.0, -0.85, 0.0)
	plume.rotation_degrees = Vector3(180.0, 0.0, 0.0)
	_launch_ship.add_child(plume)

	_vfx.spawn_fanatical_wave(_globe_root, home_n)
	AudioSynth.play_evolve()
	AudioSynth.play_superpower()


func _process_space_transition(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _cities.is_empty():
		return
	_transition_t += delta
	var p: float = clampf(_sanitize_finite(_transition_t, 0.0) / 2.0, 0.0, 1.0)
	var home_n: Vector3 = _cities[0]["normal"] as Vector3
	if _launch_ship != null and is_instance_valid(_launch_ship):
		var alt: float = CivGlobeNav.surface_radius_at(home_n) + 0.95 + p * p * 16.0
		_launch_ship.position = home_n * alt
		_launch_ship.rotate_y(delta * 2.2)

	_orbit_yaw += delta * 0.65
	_orbit_dist = lerpf(20.5, 31.0, p)
	_update_camera()

	if _transition_t >= 2.0:
		if GameState.unlock_milestone("civ_complete"):
			AudioSynth.play_milestone()
		var tc: int = compute_civ_trait(_military_score, _economic_score, _religious_score)
		GameState.record_trait("civ", tc)
		GameState.add_sporebucks(5000)
		GameState.add_timeline_event("Planet %s vereint! Archetyp: %s" % [GameState.planet_name, str(GameState.get_archetype_info(GameState.get_current_archetype()).get("name", "Wanderer"))])
		SaveManager.save_game(0)
		_run_closed = true
		GameState.clear_stage_run(GameState.Stage.CIV)
		GameState.play_story_cutscene("space_launch", GameState.Stage.SPACE)


func _set_status(msg: String) -> void:
	if _status_lbl != null and is_instance_valid(_status_lbl):
		_status_lbl.text = msg
	_status_ms = Time.get_ticks_msec()


## Once a message has been read, the card names the next concrete step again.
func _refresh_goal() -> void:
	if _status_lbl == null or not is_instance_valid(_status_lbl) or Time.get_ticks_msec() - _status_ms < 5500:
		return
	var goal: String = _next_goal()
	if _status_lbl.text != goal:
		_status_lbl.text = goal


func _next_goal() -> String:
	var owned: int = _count_player_cities()
	if owned >= _cities.size():
		if GameState.sporebucks < CivRules.LAUNCH_COST:
			return "Ziel: Sammle %d Lumen für den Raumschiff-Start." % CivRules.LAUNCH_COST
		return "Ziel: Starte das Raumschiff (%d Lumen)!" % CivRules.LAUNCH_COST
	if _council_due():
		var held: int = _laws.size()
		return "Ziel: Halte den Weltrat (%d Lumen, %d %% Glück)." % [
			CivRules.council_cost(held),
			int(round(CivRules.council_happiness(held) * 100.0)),
		]
	var min_unit: int = _unit_cost("land")
	if GameState.sporebucks < min_unit:
		return "Ziel: Sammle %d Lumen für die nächste Einheit." % min_unit
	if _count_player_geysers() <= 1:
		return "Ziel: Erobere einen Glimmersalz-Schlot für mehr Einkommen."
	var ci: int = _selected_city_idx
	if ci < 0 or ci >= _cities.size() or str(_cities[ci].get("owner", "")) == "player":
		ci = _find_next_rival_city()
	if ci >= 0:
		var wants: String = _city_wants(ci)
		var wants_lbl: String = CivDiplomacy.style_label(wants) if not wants.is_empty() else "Militär, Handel oder Religion"
		return "Ziel: %s ist offen für %s (%d/%d)." % [str(_cities[ci].get("name", "Stadt")), wants_lbl, owned, _cities.size()]
	return "Ziel: Vereine alle Städte (%d/%d)." % [owned, _cities.size()]


func _on_world_event_received(event_text: String) -> void:
	var clean: String = event_text.strip_edges()
	if not clean.is_empty():
		_set_status("● %s" % clean)


func _get_civ_challenge_chip_info() -> Dictionary:
	var list: Array[Dictionary] = GameState.get_weekly_challenges("civ")
	for ch: Dictionary in list:
		if str(ch.get("id", "")) == "civ_trade_empire":
			var title: String = str(ch.get("title", ch.get("name", "Handelsimperium")))
			var prog: int = int(ch.get("progress", ch.get("current", 0)))
			var goal: int = maxi(1, int(ch.get("target", ch.get("goal", 1))))
			var done: bool = bool(ch.get("completed", ch.get("done", prog >= goal)))
			return {
				"done": done,
				"tooltip": "Städte · %s: %d/%d%s" % [title, mini(prog, goal), goal, " (Fertig)" if done else ""],
			}
	return {"done": false, "tooltip": "Städte"}


func _update_hud() -> void:
	_refresh_goal()
	var owned: int = _count_player_cities()
	var safe_inc: float = maxf(0.0, _sanitize_finite(_last_income_per_sec, 0.0))
	var safe_ur_mult: float = maxf(1.0, _sanitize_finite(_last_ur_income_mult, 1.0))
	GloopHUD.update_stat_chip(_money_chip, "%d" % GameState.sporebucks)
	GloopHUD.update_stat_chip(_income_chip, "+%d/s" % int(round(safe_inc)))
	var next_inc_tip: String = "Einkommen (+%d%% Ur-Bonus)" % int(round((safe_ur_mult - 1.0) * 100.0)) if safe_ur_mult > 1.005 else "Einkommen pro Sekunde"
	if next_inc_tip != _last_income_tip:
		_last_income_tip = next_inc_tip
		var ip: Control = _income_chip.get("panel", null) as Control
		if ip != null and is_instance_valid(ip):
			ip.tooltip_text = next_inc_tip

	var ch_info: Dictionary = _get_civ_challenge_chip_info()
	var cities_txt: String = "%d/%d · OK" % [owned, _cities.size()] if bool(ch_info["done"]) else "%d/%d" % [owned, _cities.size()]
	if cities_txt != _last_cities_chip_txt:
		_last_cities_chip_txt = cities_txt
		GloopHUD.update_stat_chip(_cities_chip, cities_txt)
	var cities_tip: String = str(ch_info["tooltip"])
	if cities_tip != _last_civ_ch_tip:
		_last_civ_ch_tip = cities_tip
		var cp: Control = _cities_chip.get("panel", null) as Control
		if cp != null and is_instance_valid(cp):
			cp.tooltip_text = cities_tip

	var council_now: bool = _council_due()
	if _is_council_open() and not council_now:
		_set_council_panel_open(false)
	var next_space_lbl: String = "Weltrat" if council_now else ("START!" if (not _cities.is_empty() and owned >= _cities.size()) else "Start %d/%d" % [owned, _cities.size()])
	if next_space_lbl != _last_space_label:
		_last_space_label = next_space_lbl
		if _space_orb != null and is_instance_valid(_space_orb):
			_set_orb_label_text(_space_orb, next_space_lbl)
			UITheme.set_orb_active(_space_orb, council_now, UITheme.ACCENT_AMBER)

	if _radar != null and is_instance_valid(_radar):
		var cblips: Array[Dictionary] = []
		for ci: Dictionary in _cities:
			var cn: Vector3 = ci["normal"] as Vector3
			var ccol: Color = UITheme.ACCENT_CYAN if str(ci.get("owner", "")) == "player" else UITheme.ACCENT_RED
			cblips.append({"pos": Vector2(cn.x, cn.z) * 20.0, "color": ccol, "radius": 4.2})
		for gi: Dictionary in _geysers:
			var gn: Vector3 = gi["normal"] as Vector3
			cblips.append({"pos": Vector2(gn.x, gn.z) * 20.0, "color": UITheme.ACCENT_AMBER, "radius": 2.6})
		_radar.set_radar_data(Vector2.ZERO, _orbit_yaw, cblips, 24.0)

	_update_action_button()
	_update_power_rows()
	_update_target_card()


func _on_layout_changed(_info: Dictionary) -> void:
	if _root_margin != null and is_instance_valid(_root_margin):
		LayoutManager.apply_safe_margins(_root_margin, 10)
	if _top_margin != null and is_instance_valid(_top_margin):
		_top_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	var safe_left: int = int(round(float(LayoutManager.safe_area_insets.get("left", 0.0))))
	var safe_right: int = int(round(float(LayoutManager.safe_area_insets.get("right", 0.0))))
	var safe_bottom: int = int(round(float(LayoutManager.safe_area_insets.get("bottom", 0.0))))
	if _radar_wrap != null and is_instance_valid(_radar_wrap):
		_radar_wrap.add_theme_constant_override("margin_left", 12 + safe_left)
		_radar_wrap.add_theme_constant_override("margin_bottom", 12 + safe_bottom)
	if _radar != null and is_instance_valid(_radar):
		var rsz: Vector2 = LayoutManager.get_radar_size()
		_radar.custom_minimum_size = rsz
		_radar.size = rsz
		_radar.queue_redraw()
	if _dock_wrap != null and is_instance_valid(_dock_wrap):
		_dock_wrap.add_theme_constant_override("margin_right", 10 + safe_right)
		_dock_wrap.add_theme_constant_override("margin_bottom", 12 + safe_bottom)
	var cur_narrow: bool = LayoutManager.is_narrow_phone()
	if _top_bar_box != null and is_instance_valid(_top_bar_box):
		var stack_top: bool = cur_narrow or LayoutManager.is_portrait
		_top_bar_box.vertical = stack_top
		_top_bar_box.add_theme_constant_override("separation", 10 if stack_top else 8)
	if cur_narrow != _last_is_narrow:
		_last_is_narrow = cur_narrow
		_build_command_panel()
	_update_command_layout()
	_update_info_pill_layout()
	_update_planner_modal_layout()
	_update_diplo_modal_layout()
	_update_council_modal_layout()
	_update_transition_banner_layout()
	_sync_touch_input_layout()
