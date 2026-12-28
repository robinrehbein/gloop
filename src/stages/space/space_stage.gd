extends Node3D

enum ZoomTier {
	PLANET,
	SYSTEM,
	GALAXY,
}

const GameFeel: Script = preload("res://src/visual/game_feel.gd")
const SpaceCatalogScript = preload("res://src/stages/space/space_catalog.gd")
const SpaceDiplomacyScript = preload("res://src/stages/space/space_diplomacy_dialog.gd")
const SpaceRulesScript = preload("res://src/stages/space/space_rules.gd")

const SPACE_TOOLS: Array[Dictionary] = SpaceCatalogScript.SPACE_TOOLS

const GALAXY_TOOLS: Array[String] = ["wormhole_key", "return_beacon", "super_drive", "cash_converter"]
## Between the planets only fighting, travel and diplomacy make sense; the rest needs a planet in view.
const SYSTEM_TOOLS: Array[String] = ["pulse_laser", "mega_laser", "proton_missile", "antimatter_bomb", "auto_turret", "energy_shield", "repair_nanites",
	"happy_ray", "embassy", "wormhole_key", "return_beacon", "super_drive", "cash_converter"]

var _zoom_tier: int = ZoomTier.SYSTEM
var _cam: Camera3D
var _ship: Node3D
var _visits: HomeVisits = null
var _bond: StarBond = null
var _fire: SpaceFire = null
var _aim: SpaceAim = null
var _ship_drive_halo: MeshInstance3D = null
var _ship_pos: Vector3 = Vector3(0.0, 2.2, 8.0)
var _ship_hp: float = 180.0
var _ship_max_hp: float = 180.0
var _base_ship_max_hp: float = 180.0
var _ship_shield: float = 100.0
var _ship_vel: Vector3 = Vector3.ZERO
var _ship_max_shield: float = 100.0
var _drive_level: int = 1
var _weapon_level: int = 1
var _spice_cargo: int = 2
var _spice_cargo_cap: int = 12
var _silo_cargo_bonus: int = 0
var _bio_samples: int = 3
const MOST_SAMPLES: int = 12
## Which ones they are, see LifeHold. The number above always counts.
var _bio_hold: String = ""
const FIT_XP: int = 10
## Sparks the player carries away after rekindling the First Glow at the core.
const CORE_SPARK_CHARGES: int = 12
var _staff_charges: int = 0
var _wormhole_unlocked: bool = false
var _auto_turret_timer: float = 0.0
var _speed_boost_timer: float = 0.0
var _superpower_cd: float = 0.0
var _tool_cooldowns: Dictionary = {}
var _core_reached: bool = false

## The swarm guards the core: the captain needs this rank and has to win these waves.
const CORE_RANK: int = 5
const CORE_RANGE: float = 6.5
const STAR_TAGS: int = 14
const MOON_POWER: float = 0.85
const PLANET_TILT: Vector3 = Vector3(-72.0, 0.0, 14.0)
const CORE_WAVES: Array[int] = SpaceRulesScript.CORE_WAVES
var _core_fight: bool = false
var _core_wave: int = 0
var _core_hint_cd: float = 0.0
var _song_notes: Dictionary = {"life": 0, "friends": 0, "reach": 0, "courage": 0}
var _song_pass: bool = false
var _song_version: int = SpaceRulesScript.SONG_VERSION
var _song_check_timer: float = 0.0
var _freed: Dictionary = {}
var _market: Dictionary = {}
var _paid_waves: Dictionary = {}
var _wormholes_paid: Dictionary = {}
var _market_timer: float = 0.0
var _missions_done: int = 0
var _bulwark_fight: bool = false
var _bulwark_wave: int = 0
var _bulwark_waves: Array[int] = []
var _bulwark_wait: float = 0.0
var _favour_cap_hit: bool = false
var _shake: float = 0.0
var _status_ms: int = 0
var _galaxy_blank: Array[int] = []
var _flight: PlanetFlight = PlanetFlight.new()
var _work: PlanetWork = PlanetWork.new()
var _planet_taken: Array[Vector3] = [] # Where things stand on the planet below.
## Follows the ship on the night side of a planet, by day it is off.
var _moon: DirectionalLight3D
var _signs: PlaceSigns = null
var _flagged_stars: Array[int] = []
var _star_wait: float = 0.0

# Captain progression & badges
var _captain_xp: int = 0
var _badges: Dictionary = {}
var _active_mission: Dictionary = {}
var _systems_visited: Dictionary = {}
var _enemies_defeated: int = 0
var _wormholes_used: int = 0
var _event_timer: float = 28.0
var _calm: float = 240.0
var _spice_tick_timer: float = 0.0
var _eco_drift_timer: float = 0.0

# Galaxy & World Data
var _systems: Array[Dictionary] = []
var _wormholes: Array[Dictionary] = []
var _empire_stats: Dictionary = {}
var _home_sys_idx: int = 22
var _current_sys_idx: int = 22
var _current_planet_idx: int = 0

# 3D Scene layers
var _galaxy_group: Node3D
var _system_group: Node3D
var _planet_group: Node3D
var _planet_props_group: Node3D
## Rings and orbital things: they belong to the planet but do not turn with its ground.
var _planet_orbit_group: Node3D
var _combat_group: Node3D
var _vfx_group: Node3D
var _active_planet_mesh: MeshInstance3D
var _active_clouds_mesh: MeshInstance3D
var _active_atmo_mesh: MeshInstance3D
var _jump_range_ring: MeshInstance3D
var _jump_range_ring_r: float = -1.0
var _home_star_inner_ring: MeshInstance3D = null
var _home_star_outer_ring: MeshInstance3D = null
var _beam: LifeBeam
var _radar: GloopHUD.RadarMinimap = null
var _radar_wrap: MarginContainer = null
var _core_patrols: Array[Dictionary] = []
var _enemies: Array[Dictionary] = []
var _allies: Array[Dictionary] = []
var _projectiles: Array[Dictionary] = []
var _vfx: Array[Dictionary] = []
var _warp_trail: Array[Dictionary] = []
var _warp_trail_timer: float = 0.0
var _asteroids: Array[Dictionary] = []
var _shuttles: Array[Dictionary] = []
var _space_station: Node3D = null
var _station_reach: float = 3.0
var _station_planet_idx: int = 0
var _station_orbit_ang: float = 0.0
var _corona_nodes: Array[Node3D] = []
var _sky_dome: MeshInstance3D = null
var _corona_shader: Shader = null
var _star_surface_shader: Shader = null
var _wormhole_vortex_shader: Shader = null
var _core_obsidian_shader: Shader = null
var _core_accretion_shader: Shader = null
var _core_obsidian_mat: ShaderMaterial = null
var _core_halo_mat: ShaderMaterial = null
var _core_accretion_mat: ShaderMaterial = null
var _core_inner_ring_mat: StandardMaterial3D = null
var _core_outer_ring_mat: StandardMaterial3D = null
var _core_tilted_ring: MeshInstance3D = null
var _core_accretion_disc: MeshInstance3D = null
var _planet_beacons: Array[Dictionary] = []
var _planet_buildings: Array[Dictionary] = []
const BUILDING_FADE_MIN: float = 0.25
const BUILDING_FADE_SPEED: float = 3.5
## Way to the sun in the planet view, and whether a gas giant is shown there.
var _sun_way: Vector3 = Vector3.UP
var _giant_shown: bool = false
var _uber_turret_orbit: Node3D = null
var _galaxy_twinkle_stars: Array[Dictionary] = []
var _starlanes_group: Node3D = null
var _starlane_mat: StandardMaterial3D = null
var _anim_time: float = 0.0
var _hud_canvas: CanvasLayer = null

const CONCISE_TOOL_LABELS: Dictionary = {
	"cloud_vacuum": "Wolken",
	"ice_asteroid": "Eis",
	"volcano": "Vulkan",
	"eco_seed": "Säer",
	"staff_of_life": "Urfunke",
	"antimatter_bomb": "Bombe",
	"auto_turret": "Geschütz",
	"planet_buster": "Sprenger",
	"eco_stabilizer": "Klima",
	"bio_protector": "Schutz",
	"wormhole_key": "Wurmloch",
	"monolith": "Weckstein",
}

# UI references
var _root_margin: MarginContainer
var _top_margin: MarginContainer
var _top_stack: VBoxContainer
var _top_bar: HFlowContainer
var _quick_orb_bar: HFlowContainer
var _info_margin: MarginContainer
var _info_pill: PanelContainer
var _eco_margin: MarginContainer
var _dock_main_box: BoxContainer
var _tab_row: HFlowContainer
var _tool_scroll: ScrollContainer
var _chip_sb: Dictionary = {}
var _chip_hull: Dictionary = {}
var _chip_shield: Dictionary = {}
var _chip_spice: Dictionary = {}
var _chip_rank: Dictionary = {}
var _zoom_orbs: Dictionary = {}
var _cat_orbs: Dictionary = {}
var _tool_orbs: Dictionary = {}
var _planet_lbl: Label
var _life_board: LifeBoard
var _status_lbl: Label
var _mission_lbl: Label
var _tool_info_lbl: Label
var _dock_head: HBoxContainer
var _info_more: Label
var _info_open: bool = false
var _orbs_upright: bool = false
var _tool_info_row: HBoxContainer
var _tool_info_icon: TextureRect
var _super_btn: Button
var _eco_bar_panel: PanelContainer
var _next_p_btn: Button
var _bot_panel: PanelContainer
var _tool_scroll_box: HBoxContainer
var _active_tool_cat: String = "terra"
## The group chosen before a view without it, to come back to.
var _tool_cat_waiting: String = ""
var _selected_tool_id: String = "heater"
var _dip_dialog: Control
var _finale_overlay: Control
var _finale_card: PanelContainer
var _last_hud_geom_sig: String = ""
var _current_orb_d: float = -1.0
var _is_short_landscape: bool = false
var _challenge_allied_empires: Dictionary = {}
var _last_space_ch_tip: String = ""
var _last_rank_chip_txt: String = ""


static func _spice_tint(spice_name: String) -> Color:
	match spice_name:
		"Rot-Glimmersalz":
			return Color(0.96, 0.28, 0.24)
		"Gelb-Glimmersalz":
			return Color(0.98, 0.84, 0.26)
		"Blau-Glimmersalz":
			return Color(0.28, 0.72, 1.0)
		"Grün-Glimmersalz":
			return Color(0.28, 0.94, 0.56)
		"Pink-Glimmersalz":
			return Color(1.0, 0.42, 0.84)
		"Violett-Glimmersalz":
			return Color(0.68, 0.36, 1.0)
		_:
			return Color(1.0, 0.48, 0.78)


static func compute_t_score(temp: float, atmo: float) -> int:
	if not is_finite(temp) or not is_finite(atmo):
		return 0
	# Ideal earth-like center is (0.0, 0.0); values span -1.0 .. 1.0
	var d: float = sqrt(temp * temp + atmo * atmo)
	if not is_finite(d):
		return 0
	if d <= 0.25:
		return 3
	elif d <= 0.52:
		return 2
	elif d <= 0.85:
		return 1
	return 0


static func compute_foodweb_tier(planet: Dictionary) -> int:
	var flora_v: Variant = planet.get("flora", {})
	var fauna_v: Variant = planet.get("fauna", {})
	var flora: Dictionary = flora_v as Dictionary if flora_v is Dictionary else {}
	var fauna: Dictionary = fauna_v as Dictionary if fauna_v is Dictionary else {}
	var min_f: int = mini(int(flora.get("small", 0)), mini(int(flora.get("medium", 0)), int(flora.get("large", 0))))
	var min_a: int = mini(int(fauna.get("herbivore_1", 0)), mini(int(fauna.get("herbivore_2", 0)), int(fauna.get("carnivore", 0))))
	return clampi(mini(min_f, min_a), 0, 3)


static func compute_stabilized_t_score(planet: Dictionary) -> int:
	var raw_t: int = compute_t_score(float(planet.get("temp", 1.0)), float(planet.get("atmo", 1.0)))
	return mini(raw_t, compute_foodweb_tier(planet))


## Everything is in place; before that nothing may run, see StageBreath.
var built: bool = false


func _breath() -> bool:
	await StageBreath.pause()
	return is_inside_tree()


func _ready() -> void:
	GameState.current_stage = GameState.Stage.SPACE
	_apply_consequence_bonuses()
	_generate_galaxy()
	for sys: Dictionary in _systems:
		_galaxy_blank.append(_plain_system(sys).hash())
	if not await _breath():
		return
	_visits = HomeVisits.new(self)
	_bond = StarBond.new(self)
	_restore_run()
	if not await _breath():
		return
	await _build_3d_universe()
	if not is_inside_tree():
		return
	await _build_ui()
	if not is_inside_tree():
		return
	add_child(_visits)
	_visits.begin()
	if not await _breath():
		return
	add_child(_bond)
	_bond.begin()
	if not await _breath():
		return
	await _build_initial_planet_visuals()
	if not is_inside_tree():
		return
	_set_zoom_tier(ZoomTier.GALAXY if _is_bulwark(_current_sys_idx) else ZoomTier.SYSTEM)
	if not await _breath():
		return
	add_to_group("stage_run")
	TouchInput.set_gameplay_capture(true)
	TouchInput.pinch_zoom.connect(_on_pinch)
	TouchInput.world_tap.connect(_on_world_tap)
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_on_layout_changed(LayoutManager.get_layout_info())
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and is_instance_valid(swm) and swm.has_signal("world_event_received"):
		var ev_cb: Callable = Callable(self, "_on_shared_world_event")
		if not swm.is_connected("world_event_received", ev_cb):
			swm.connect("world_event_received", ev_cb)
	built = true


const WORLD_TITLES: Dictionary = {"gaia": "Grüne Welt", "gas": "Gasriese", "ice": "Eiswelt", "lava": "Lavawelt", "desert": "Wüstenwelt"}

const RUN_KEYS: Array[String] = [
	"_ship_hp", "_ship_shield", "_drive_level", "_spice_cargo", "_spice_cargo_cap", "_bio_samples", "_bio_hold",
	"_staff_charges", "_wormhole_unlocked", "_core_reached", "_captain_xp", "_badges",
	"_active_mission", "_enemies_defeated", "_wormholes_used", "_empire_stats", "_current_sys_idx",
	"_song_notes", "_song_pass", "_freed", "_market", "_paid_waves", "_wormholes_paid", "_missions_done", "_song_version",
]


## The part of a system that can change while playing, without its scene nodes.
static func _plain_system(sys: Dictionary) -> Dictionary:
	var planets: Array = []
	for p: Dictionary in (sys["planets"] as Array):
		var plain: Dictionary = {}
		for key: Variant in p.keys():
			var val: Variant = p[key]
			if val is Dictionary or val is String or val is bool or val is int or val is float:
				if str(key) != "orbit_ang":
					plain[str(key)] = val
		planets.append(plain)
	return {"relation": int(sys["relation"]), "planets": planets}


## Only systems that differ from the freshly drawn galaxy are stored.
func store_run() -> void:
	if not built or _systems.is_empty():
		return
	var run: Dictionary = {}
	for key: String in RUN_KEYS:
		var val: Variant = get(key)
		run[key] = (val as Dictionary).duplicate(true) if val is Dictionary else val
	run["visited"] = _systems_visited.keys()
	var systems: Dictionary = {}
	for i: int in range(_systems.size()):
		var plain: Dictionary = _plain_system(_systems[i])
		if i >= _galaxy_blank.size() or plain.hash() != _galaxy_blank[i]:
			systems[str(i)] = plain.duplicate(true)
	run["systems"] = systems
	if _visits != null:
		run["visits"] = _visits.store()
		run["bond"] = _bond.store()
	GameState.set_stage_run(GameState.Stage.SPACE, run)


func _restore_run() -> void:
	var run: Dictionary = GameState.get_stage_run(GameState.Stage.SPACE)
	if run.is_empty():
		_active_mission = {
			"type": "spice_delivery",
			"icon": "gold",
			"title": "Erste Ernte",
			"desc": "Flieg auf dem Heimatplaneten über einen Schlot, hol 4 Glimmersalz und verkauf es im System an der Station „Handel“.",
			"target": 4,
			"progress": 0,
			"reward_sb": 1200,
			"reward_xp": 150,
			"giver": "Heimat",
		}
		_apply_song_gifts()
		return
	var is_old_save: bool = not run.has("_song_version")
	var live: Dictionary = {}
	for key: String in RUN_KEYS:
		live[key] = get(key)
	var saved: Dictionary = {}
	for key: String in RUN_KEYS:
		if run.has(key):
			saved[key] = run[key]
	GameState.merge_run(live, saved)
	for key: String in RUN_KEYS:
		set(key, live[key])
	for st_key: String in SpaceRulesScript.STROPHE_ORDER:
		_song_notes[st_key] = clampi(int(_song_notes.get(st_key, 0)), 0, SpaceRulesScript.NOTES_PER_STROPHE)
	var clean_freed: Dictionary = {}
	for fk: Variant in _freed.keys():
		if bool(_freed[fk]):
			clean_freed[str(fk)] = true
	_freed = clean_freed
	var clean_market: Dictionary = {}
	for mk: Variant in _market.keys():
		var m_amt: int = int(_market[mk])
		if m_amt > 0:
			clean_market[str(mk)] = m_amt
	_market = clean_market
	var clean_paid_waves: Dictionary = {}
	for pk: Variant in _paid_waves.keys():
		var pw: int = int(_paid_waves[pk])
		if pw >= 0:
			clean_paid_waves[str(pk)] = pw
	_paid_waves = clean_paid_waves
	var clean_wh_paid: Dictionary = {}
	for wk: Variant in _wormholes_paid.keys():
		if bool(_wormholes_paid[wk]):
			clean_wh_paid[str(wk)] = true
	_wormholes_paid = clean_wh_paid
	if is_old_save:
		_silo_cargo_bonus = maxi(0, _spice_cargo_cap - SpaceRulesScript.BASE_CARGO_CAP)
	else:
		var saved_reach: int = clampi(int(_song_notes.get("reach", 0)), 0, SpaceRulesScript.NOTES_PER_STROPHE)
		_silo_cargo_bonus = maxi(0, _spice_cargo_cap - SpaceRulesScript.BASE_CARGO_CAP - saved_reach * SpaceRulesScript.REACH_CARGO_PER_NOTE)
	var visited: Variant = run.get("visited", [])
	if visited is Array:
		for v: Variant in (visited as Array):
			_systems_visited[int(v)] = true
	if _visits != null:
		_visits.restore(run.get("visits"))
		_bond.restore(run.get("bond"))
	var fresh_stab: Array = []
	if is_old_save:
		for si: int in range(_systems.size()):
			var row: Array = []
			for p: Dictionary in (_systems[si]["planets"] as Array):
				row.append(compute_stabilized_t_score(p))
			fresh_stab.append(row)
	var systems: Variant = run.get("systems", {})
	if systems is Dictionary:
		for key: Variant in (systems as Dictionary).keys():
			var i: int = str(key).to_int()
			var sv: Variant = (systems as Dictionary)[key]
			if i < 0 or i >= _systems.size() or not (sv is Dictionary):
				continue
			_systems[i]["relation"] = clampi(int((sv as Dictionary).get("relation", 50)), 0, 100)
			var saved_planets: Variant = (sv as Dictionary).get("planets", [])
			var planets: Array = _systems[i]["planets"] as Array
			if saved_planets is Array:
				for pi: int in range(mini(planets.size(), (saved_planets as Array).size())):
					if (saved_planets as Array)[pi] is Dictionary:
						var sp_dict: Dictionary = (saved_planets as Array)[pi] as Dictionary
						var had_saved_peak: bool = sp_dict.has("peak_t")
						var fresh: String = str(planets[pi]["name"])
						GameState.merge_run(planets[pi] as Dictionary, sp_dict)
						if StarNames.is_number(str(planets[pi]["name"])):
							planets[pi]["name"] = fresh
						if not had_saved_peak:
							planets[pi]["peak_t"] = compute_stabilized_t_score(planets[pi] as Dictionary)
	for i: int in range(_systems.size()):
		var sys: Dictionary = _systems[i]
		var planets: Array = sys["planets"] as Array
		var has_player_colony: bool = false
		var has_monolith: bool = false
		for p: Dictionary in planets:
			if bool(p.get("colonized", false)) and not bool(p.get("destroyed", false)):
				has_player_colony = true
			if bool(p.get("monolith_placed", false)):
				has_monolith = true
		if is_old_save and str(sys.get("owner", "")) == "Eisenschwarm":
			if has_player_colony or int(sys.get("relation", 50)) >= SpaceRulesScript.ALLY_RELATION:
				_freed[str(i)] = true
		if bool(_freed.get(str(i), false)):
			sys["hostile"] = false
			if str(sys.get("owner", "")) == "Eisenschwarm":
				sys["owner"] = "Unbesiedelt"
				if int(sys.get("relation", 50)) < 50:
					sys["relation"] = 50
		if has_player_colony:
			sys["owner"] = GameState.species_name
			sys["hostile"] = false
		elif has_monolith and (str(sys.get("owner", "")) == "Unbesiedelt" or str(sys.get("owner", "")) == "Eisenschwarm"):
			var mono_emp: String = "Neu-Gloopia-%d" % (i + 1)
			sys["owner"] = mono_emp
			sys["hostile"] = false
			if not _empire_stats.has(mono_emp):
				_empire_stats[mono_emp] = {"gifts": 0, "missions": 0, "embassy": false, "conflict": 0}
		for p: Dictionary in planets:
			p["peak_t"] = maxi(int(p.get("peak_t", 0)), int(p.get("grown", 0)))
		var sys_own: String = str(sys.get("owner", ""))
		if sys_own != GameState.species_name and sys_own != "Unbesiedelt" and sys_own != "Eisenschwarm" and int(sys.get("relation", 50)) >= SpaceRulesScript.ALLY_RELATION:
			var a_est: Dictionary = _empire_stats.get(sys_own, {"gifts": 0, "missions": 0, "embassy": false, "conflict": 0})
			a_est["allied"] = true
			_empire_stats[sys_own] = a_est
	if is_old_save:
		_captain_xp = SpaceRulesScript.convert_old_xp(_captain_xp)
		var rank_after: int = int(SpaceCatalogScript.get_rank_for_xp(_captain_xp).get("rank", 1))
		if rank_after >= CORE_RANK or _core_reached:
			_song_pass = true
		for si: int in range(_systems.size()):
			if _is_player_home_sys(si):
				continue
			var planets: Array = _systems[si]["planets"] as Array
			for pi: int in range(planets.size()):
				if si == _home_sys_idx and pi == 0:
					continue
				var p: Dictionary = planets[pi]
				if bool(p.get("destroyed", false)):
					continue
				var cur_s: int = compute_stabilized_t_score(p)
				p["peak_t"] = maxi(int(p.get("peak_t", 0)), cur_s)
				var base_s: int = int(fresh_stab[si][pi]) if si < fresh_stab.size() and pi < fresh_stab[si].size() else 0
				if bool(p.get("colonized", false)) or cur_s > base_s:
					var grown_val: int = maxi(1, cur_s) if bool(p.get("colonized", false)) else cur_s
					p["grown"] = maxi(int(p.get("grown", 0)), grown_val)
		_check_song(true)
	if not _active_mission.is_empty() and str(_active_mission.get("title", "")) == "Erste Ernte" and str(_active_mission.get("giver", "")).is_empty():
		_active_mission["giver"] = "Heimat"
	_song_version = SpaceRulesScript.SONG_VERSION
	_apply_song_gifts()
	_drive_level = clampi(_drive_level, 1, 5)
	_ship_hp = clampf(_ship_hp, 1.0, _ship_max_hp)
	_ship_shield = clampf(_ship_shield, 0.0, _ship_max_shield)
	_current_sys_idx = clampi(_current_sys_idx, 0, _systems.size() - 1)


func _exit_tree() -> void:
	AudioSynth.set_music_intensity(0.0)
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and is_instance_valid(swm) and swm.has_signal("world_event_received"):
		var ev_cb: Callable = Callable(self, "_on_shared_world_event")
		if swm.is_connected("world_event_received", ev_cb):
			swm.disconnect("world_event_received", ev_cb)
	_asteroids.clear()
	_shuttles.clear()
	_corona_nodes.clear()
	_corona_shader = null
	_star_surface_shader = null
	_wormhole_vortex_shader = null
	_core_obsidian_shader = null
	_core_accretion_shader = null
	_core_obsidian_mat = null
	_core_halo_mat = null
	_core_accretion_mat = null
	_core_inner_ring_mat = null
	_core_outer_ring_mat = null
	_core_tilted_ring = null
	_core_accretion_disc = null
	_sky_dome = null
	_planet_beacons.clear()
	_planet_buildings.clear()
	_galaxy_twinkle_stars.clear()
	_warp_trail.clear()
	_vfx.clear()
	_ship_drive_halo = null
	_uber_turret_orbit = null
	_home_star_inner_ring = null
	_home_star_outer_ring = null
	if _visits != null and is_instance_valid(_visits) and _visits.get_parent() == null:
		_visits.free()
	if _bond != null and is_instance_valid(_bond) and _bond.get_parent() == null:
		_bond.free()
	TouchInput.set_hud_exclusion_rects([])
	TouchInput.set_joystick_bottom_clearance(0.0)
	TouchInput.set_gameplay_capture(false)


func _apply_consequence_bonuses() -> void:
	var bon: Dictionary = GameState.get_consequence_passive_bonuses()
	var h_mult: float = float(bon.get("health_mult", 1.0))
	if not is_finite(h_mult) or h_mult <= 0.0:
		h_mult = 1.0
	_base_ship_max_hp = maxf(1.0, SpaceRulesScript.BASE_SHIP_HP * h_mult)
	_ship_max_hp = _base_ship_max_hp
	_ship_hp = _ship_max_hp
	_ship_max_shield = maxf(1.0, 100.0 * h_mult)
	_ship_shield = _ship_max_shield


func _generate_galaxy() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20080907
	var spice_types: Array[String] = ["Rot-Glimmersalz", "Gelb-Glimmersalz", "Blau-Glimmersalz", "Grün-Glimmersalz", "Pink-Glimmersalz", "Violett-Glimmersalz"]
	var friendly_empires: Array[String] = ["Kristall-Bund", "Blatt-Republik", "Sternen-Gilde", "Vortex-Orden", "Plasmoiden", "Solar-Pakt"]
	var star_palette: Array[Color] = [
		Color(1.0, 0.88, 0.48),
		Color(0.65, 0.88, 1.0),
		Color(1.0, 0.64, 0.34),
		Color(0.95, 0.96, 1.0),
		Color(0.45, 0.95, 0.78),
	]

	for ep: Dictionary in SpaceCatalogScript.EMPIRE_PROFILES:
		var ename: String = str(ep.get("name", ""))
		_empire_stats[ename] = {
			"gifts": 0,
			"missions": 0,
			"embassy": false,
			"conflict": 0,
		}

	var total_systems: int = 64
	_home_sys_idx = 22
	var swarm_reach: Callable = func(i: int) -> bool: return 8.5 + float(i) / float(total_systems) * 54.0 < 17.5
	var star_names: Array[String] = StarNames.all(total_systems, swarm_reach)
	for i: int in range(total_systems):
		var arm: int = i % 4
		var t_arm: float = float(i) / float(total_systems)
		var r: float = 8.5 + t_arm * 54.0
		var ang: float = t_arm * 6.4 + float(arm) * (PI * 0.5) + rng.randf_range(-0.22, 0.22)
		var gpos: Vector3 = Vector3(cos(ang) * r, rng.randf_range(-1.8, 1.8), sin(ang) * r)
		var is_home: bool = (i == _home_sys_idx)
		var is_iron_swarm: bool = (r < 17.5 and not is_home)
		var owner_name: String = "Unbesiedelt"
		if is_home:
			owner_name = GameState.species_name
		elif is_iron_swarm:
			owner_name = "Eisenschwarm"
		elif i % 3 == 0:
			owner_name = friendly_empires[(i / 3) % friendly_empires.size()]

		var relation: int = 100
		if not is_home:
			if is_iron_swarm:
				relation = 5
			elif owner_name != "Unbesiedelt":
				relation = rng.randi_range(42, 74)
			else:
				relation = 50

		var planets: Array[Dictionary] = []
		var p_count: int = rng.randi_range(2, 4)
		for pi: int in range(p_count):
			var is_home_planet: bool = (is_home and pi == 0)
			var temp_v: float = 0.0 if is_home_planet else rng.randf_range(-0.95, 0.95)
			var atmo_v: float = 0.0 if is_home_planet else rng.randf_range(-0.95, 0.95)
			var base_t: int = compute_t_score(temp_v, atmo_v)
			var start_eco: int = 3 if is_home_planet else (maxi(0, base_t - 1) if owner_name != "Unbesiedelt" else 0)
			var p_col_lvl: int = 3 if is_home_planet else (1 if (owner_name != "Unbesiedelt" and pi == 0) else 0)
			var p_kind: String = "gaia"
			if not is_home_planet:
				if pi == p_count - 1 and p_count >= 3:
					p_kind = "gas"
				elif temp_v > 0.35:
					p_kind = "lava" if temp_v > 0.65 else "desert"
				elif temp_v < -0.35:
					p_kind = "ice"
				elif base_t >= 2:
					p_kind = "gaia"
				else:
					var kind_pool: Array[String] = ["desert", "ice", "lava", "gas"]
					p_kind = kind_pool[(i + pi) % kind_pool.size()]
			planets.append({
				"name": (GameState.planet_name if is_home_planet else StarNames.planet(star_names[i], pi)),
				"planet_kind": p_kind,
				"orbit_r": 5.5 + float(pi) * 4.6,
				"orbit_ang": rng.randf_range(0.0, TAU),
				"temp": temp_v,
				"atmo": atmo_v,
				"flora": {"small": start_eco, "medium": start_eco, "large": start_eco},
				"fauna": {"herbivore_1": start_eco, "herbivore_2": start_eco, "carnivore": start_eco},
				"colonized": is_home_planet,
				"colony_level": p_col_lvl,
				"spice": spice_types[(i + pi) % spice_types.size()],
				"spice_stored": 4 if is_home_planet else SpaceRulesScript.WILD_SPICE,
				"spice_cap": 10 if is_home_planet else 6,
				"eco_stabilized": is_home_planet,
				"bio_protected": false,
				"uber_turret": is_home_planet,
				"scanned": is_home_planet,
				"destroyed": false,
				"grown": 0,
				"peak_t": mini(base_t, start_eco),
				"_best_t_score": maxi(base_t, start_eco if is_home_planet else 0),
			})

		var s_col: Color = Color(0.96, 0.25, 0.30) if is_iron_swarm else (Color(0.32, 0.96, 0.62) if is_home else star_palette[i % star_palette.size()])
		var sys_dict: Dictionary = {
			"name": ("Heimatsystem" if is_home else star_names[i]),
			"pos": gpos,
			"star_color": s_col,
			"owner": owner_name,
			"relation": relation,
			"hostile": is_iron_swarm,
			"planets": planets,
			"wormhole_id": -1,
		}
		_systems.append(sys_dict)

	var emp_init_rel: Dictionary = {}
	for sys_i: Dictionary in _systems:
		var own_i: String = str(sys_i.get("owner", ""))
		if friendly_empires.has(own_i):
			if emp_init_rel.has(own_i):
				sys_i["relation"] = int(emp_init_rel[own_i])
			else:
				emp_init_rel[own_i] = int(sys_i["relation"])

	_current_sys_idx = _home_sys_idx
	_systems_visited[_home_sys_idx] = true

	# 4 paired glowing Wormholes connecting distant spiral arms
	var wh_pairs: Array[Array] = [
		[16, 46, Color(0.20, 0.92, 1.0), "Azur-Wurmloch"],
		[25, 55, Color(0.84, 0.36, 1.0), "Vortex-Wurmloch"],
		[30, 60, Color(1.0, 0.78, 0.24), "Solar-Wurmloch"],
		[19, 50, Color(0.28, 0.96, 0.56), "Smaragd-Wurmloch"],
	]
	for wi: int in range(wh_pairs.size()):
		var pair: Array = wh_pairs[wi]
		var a_idx: int = int(pair[0])
		var b_idx: int = int(pair[1])
		var w_col: Color = pair[2] as Color
		var w_name: String = str(pair[3])
		_wormholes.append({
			"id": wi,
			"name": w_name,
			"sys_a": a_idx,
			"sys_b": b_idx,
			"pos_a": (_systems[a_idx]["pos"] as Vector3) + Vector3(2.2, 0.5, 0.0),
			"pos_b": (_systems[b_idx]["pos"] as Vector3) + Vector3(2.2, 0.5, 0.0),
			"color": w_col,
		})
		_systems[a_idx]["wormhole_id"] = wi
		_systems[b_idx]["wormhole_id"] = wi


func _build_3d_universe() -> void:
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.05, 0.11)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.glow_enabled = true
	env.glow_intensity = 0.30
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.34
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.64, 0.90)
	env.ambient_light_energy = 0.42
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	LookKit.apply_environment(env, "space")
	env_node.environment = env
	add_child(env_node)

	_cam = Camera3D.new()
	add_child(_cam)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
	_sun_way = sun.basis.z
	_moon = DirectionalLight3D.new()
	_moon.name = "Moonlight"
	_moon.light_color = Color(0.56, 0.72, 1.0)
	_moon.visible = false
	add_child(_moon)
	sun.light_color = Color(1.0, 0.96, 0.90)
	LookKit.apply_sun(sun, "space", false)
	add_child(sun)

	# Atmospheric cosmic galaxy nebula sky dome (visible in all zoom tiers, no raycast blocking)
	_sky_dome = MeshInstance3D.new()
	var sky_sphere: SphereMesh = SphereMesh.new()
	sky_sphere.radius = 180.0
	sky_sphere.height = 360.0
	sky_sphere.radial_segments = 48
	sky_sphere.rings = 24
	_sky_dome.mesh = sky_sphere
	_sky_dome.material_override = LookKit.make_starfield_material(1.15)
	_sky_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky_dome.rotation_degrees = Vector3(24.0, -28.0, 10.0)
	add_child(_sky_dome)

	# 1. Galaxy layer: a droplet of light with veins instead of spiral arms
	_galaxy_group = Node3D.new()
	add_child(_galaxy_group)

	var bg_quad: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(360.0, 210.0)
	bg_quad.name = "GalaxyBackdrop"
	bg_quad.mesh = pm
	bg_quad.position = Vector3(0.0, -4.5, 0.0)
	bg_quad.material_override = LookKit.make_galaxy_material(pm.size)
	bg_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_galaxy_group.add_child(bg_quad)
	if not await _breath():
		return

	# Iron Swarm Crimson-Ember Fortress Core (Galactic Core stronghold)
	var core_root: Node3D = Node3D.new()
	core_root.name = "IronSwarmFortressCore"
	core_root.position = Vector3(0.0, 0.55, 0.0)
	_galaxy_group.add_child(core_root)

	_core_obsidian_mat = ShaderMaterial.new()
	_core_obsidian_mat.shader = _get_core_obsidian_shader()
	var core: MeshInstance3D = _make_hi_sphere(3.05, _core_obsidian_mat, 64, 32)
	core_root.add_child(core)

	_core_halo_mat = ShaderMaterial.new()
	_core_halo_mat.shader = _get_corona_shader()
	_core_halo_mat.set_shader_parameter("core_color", Color(1.0, 0.38, 0.14, 1.0))
	_core_halo_mat.set_shader_parameter("rim_color", Color(0.72, 0.08, 0.14, 1.0))
	_core_halo_mat.set_shader_parameter("power", 2.8)
	_core_halo_mat.set_shader_parameter("intensity", 0.78)
	var core_halo: MeshInstance3D = _make_hi_sphere(4.75, _core_halo_mat, 48, 24)
	core_root.add_child(core_halo)

	_core_accretion_disc = MeshInstance3D.new()
	var acc_mesh: PlaneMesh = PlaneMesh.new()
	acc_mesh.size = Vector2(14.8, 14.8)
	_core_accretion_disc.mesh = acc_mesh
	_core_accretion_mat = ShaderMaterial.new()
	_core_accretion_mat.shader = _get_core_accretion_shader()
	_core_accretion_disc.material_override = _core_accretion_mat
	_core_accretion_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_root.add_child(_core_accretion_disc)

	var core_inner_ring: MeshInstance3D = _make_halo_ring(4.35, 0.055, Color(1.0, 0.40, 0.16, 0.42), 96)
	_core_inner_ring_mat = core_inner_ring.material_override as StandardMaterial3D
	if _core_inner_ring_mat != null:
		_core_inner_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core_root.add_child(core_inner_ring)

	_core_tilted_ring = _make_halo_ring(5.25, 0.036, Color(1.0, 0.52, 0.20, 0.24), 96)
	var tilted_mat: StandardMaterial3D = _core_tilted_ring.material_override as StandardMaterial3D
	if tilted_mat != null:
		tilted_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_core_tilted_ring.rotation_degrees = Vector3(18.0, 0.0, -12.0)
	core_root.add_child(_core_tilted_ring)

	var core_outer_ring: MeshInstance3D = _make_halo_ring(6.85, 0.058, Color(0.95, 0.20, 0.22, 0.34), 128)
	_core_outer_ring_mat = core_outer_ring.material_override as StandardMaterial3D
	if _core_outer_ring_mat != null:
		_core_outer_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core_root.add_child(core_outer_ring)
	if not await _breath():
		return

	# Twinkling Ambient Galaxy Starfield
	_galaxy_twinkle_stars.clear()
	var g_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	g_rng.seed = 42088
	var twinkle_colors: Array[Color] = [
		Color(0.88, 0.95, 1.0),
		Color(0.68, 0.88, 1.0),
		Color(1.0, 0.94, 0.76),
		Color(0.82, 0.76, 1.0),
	]
	for ti: int in range(64):
		var tc: Color = twinkle_colors[ti % twinkle_colors.size()]
		var tmat: StandardMaterial3D = PartMeshFactory.make_solid_material(tc, 0.1, 0.0, tc)
		var tsphere: MeshInstance3D = PartMeshFactory._sphere(g_rng.randf_range(0.16, 0.36), tmat)
		var ta: float = g_rng.randf_range(0.0, TAU)
		var tr: float = g_rng.randf_range(6.0, 82.0)
		tsphere.position = Vector3(cos(ta) * tr, g_rng.randf_range(-3.2, 4.2), sin(ta) * tr)
		_galaxy_group.add_child(tsphere)
		_galaxy_twinkle_stars.append({
			"node": tsphere,
			"base_scale": 1.0,
			"phase": g_rng.randf_range(0.0, TAU),
			"speed": g_rng.randf_range(1.4, 3.8),
		})
		if ti % 16 == 15 and not await _breath():
			return

	# Allied Starlane Beams Container
	_starlanes_group = Node3D.new()
	_galaxy_group.add_child(_starlanes_group)
	_starlane_mat = StandardMaterial3D.new()
	_starlane_mat.albedo_color = Color(0.26, 0.95, 0.76, 0.55)
	_starlane_mat.emission = Color(0.22, 0.92, 0.78)
	_starlane_mat.emission_energy_multiplier = 1.6
	_starlane_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_starlane_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_starlane_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# 64 Star Systems
	for si: int in range(_systems.size()):
		var sys: Dictionary = _systems[si]
		var s_col: Color = sys["star_color"] as Color
		var rad: float = 1.15 if si == _home_sys_idx else (0.95 if bool(sys["hostile"]) else 0.78)
		var star: MeshInstance3D = PartMeshFactory._sphere(rad, PartMeshFactory.make_solid_material(s_col, 0.2, 0.0, s_col))
		star.position = sys["pos"] as Vector3
		_galaxy_group.add_child(star)
		sys["star_node"] = star

		if si == _home_sys_idx:
			var hring: MeshInstance3D = _make_halo_ring(1.9, 0.065, Color(0.30, 0.96, 0.64, 0.62), 64)
			hring.name = "HomeStarInnerRing"
			hring.position = star.position
			hring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var hr_mat: StandardMaterial3D = hring.material_override as StandardMaterial3D
			if hr_mat != null:
				hr_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_galaxy_group.add_child(hring)
			_home_star_inner_ring = hring

			var outer_hring: MeshInstance3D = _make_halo_ring(2.75, 0.055, Color(0.30, 0.98, 0.72, 0.38), 64)
			outer_hring.name = "HomeStarOuterRing"
			outer_hring.position = star.position
			outer_hring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ohr_mat: StandardMaterial3D = outer_hring.material_override as StandardMaterial3D
			if ohr_mat != null:
				ohr_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_galaxy_group.add_child(outer_hring)
			_home_star_outer_ring = outer_hring
		elif str(sys["owner"]) != "Unbesiedelt":
			# Translucent territory ring in the empire colour
			var terr_col: Color = Color(0.95, 0.32, 0.38, 0.45) if bool(sys["hostile"]) else Color(0.42, 0.78, 1.0, 0.36)
			var terr_tube: float = 0.065 if bool(sys["hostile"]) else 0.055
			var tring: MeshInstance3D = _make_halo_ring(2.55, terr_tube, terr_col, 64)
			tring.position = star.position
			_galaxy_group.add_child(tring)
		if si % 16 == 15 and not await _breath():
			return

	# 1-draw-call radial soft corona halos for all 64 star systems
	var halo_mm: MultiMesh = MultiMesh.new()
	halo_mm.transform_format = MultiMesh.TRANSFORM_3D
	halo_mm.use_colors = true
	halo_mm.instance_count = _systems.size()
	var halo_plane: PlaneMesh = PlaneMesh.new()
	halo_plane.size = Vector2(4.6, 4.6)
	var sg_grad: Gradient = Gradient.new()
	sg_grad.offsets = PackedFloat32Array([0.0, 0.28, 0.68, 1.0])
	sg_grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.72),
		Color(1.0, 1.0, 1.0, 0.34),
		Color(1.0, 1.0, 1.0, 0.08),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var star_glow_tex: GradientTexture2D = GradientTexture2D.new()
	star_glow_tex.gradient = sg_grad
	star_glow_tex.width = 64
	star_glow_tex.height = 64
	star_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	star_glow_tex.fill_from = Vector2(0.5, 0.5)
	star_glow_tex.fill_to = Vector2(1.0, 0.5)
	var halo_mat: StandardMaterial3D = StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	halo_mat.vertex_color_use_as_albedo = true
	halo_mat.albedo_texture = star_glow_tex
	halo_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	halo_plane.material = halo_mat
	halo_mm.mesh = halo_plane
	for si_h: int in range(_systems.size()):
		var sys_h: Dictionary = _systems[si_h]
		var s_pos_h: Vector3 = sys_h["pos"] as Vector3
		var s_col_h: Color = sys_h["star_color"] as Color
		var h_sc: float = 1.38 if si_h == _home_sys_idx else (1.16 if bool(sys_h["hostile"]) else 0.94)
		halo_mm.set_instance_transform(si_h, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * h_sc), s_pos_h + Vector3(0.0, -0.05, 0.0)))
		halo_mm.set_instance_color(si_h, Color(s_col_h.r, s_col_h.g, s_col_h.b, 0.85))
	var star_halos_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	star_halos_mmi.name = "GalaxyStarHalos"
	star_halos_mmi.multimesh = halo_mm
	star_halos_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_galaxy_group.add_child(star_halos_mmi)
	if not await _breath():
		return

	_rebuild_allied_starlanes()
	if not await _breath():
		return

	# Delicate translucent pearl-aqua hairline Jump Range Ring around player's current star
	var init_jump_r: float = 18.0 + float(_drive_level) * 14.0
	_jump_range_ring_r = init_jump_r
	_jump_range_ring = _make_halo_ring(init_jump_r, 0.085, Color(0.45, 0.90, 1.0, 0.34), 128)
	_galaxy_group.add_child(_jump_range_ring)

	# 4 Paired Glowing Wormholes
	for wh: Dictionary in _wormholes:
		var w_col: Color = wh["color"] as Color
		var node_a: Node3D = _make_wormhole_visual(w_col)
		node_a.position = wh["pos_a"] as Vector3
		_galaxy_group.add_child(node_a)
		wh["node_a"] = node_a

		var node_b: Node3D = _make_wormhole_visual(w_col)
		node_b.position = wh["pos_b"] as Vector3
		_galaxy_group.add_child(node_b)
		wh["node_b"] = node_b
		if not await _breath():
			return

	# Iron Swarm Patrols guarding the Galactic Core
	for pi: int in range(6):
		var patrol_ship: Node3D = _make_enemy_ship_mesh(true, pi)
		patrol_ship.scale = Vector3.ONE * 0.58
		_galaxy_group.add_child(patrol_ship)
		_core_patrols.append({
			"node": patrol_ship,
			"radius": 9.5 + float(pi % 3) * 3.0,
			"angle": float(pi) * (TAU / 6.0),
			"speed": 0.42 if pi % 2 == 0 else -0.35,
		})
		if not await _breath():
			return

	# 2. Solar System Layer
	_system_group = Node3D.new()
	add_child(_system_group)

	# 3. Planet Surface Layer
	_planet_group = Node3D.new()
	add_child(_planet_group)

	_active_planet_mesh = _make_hi_sphere(6.5, PartMeshFactory.make_solid_material(Color(0.25, 0.72, 0.42), 0.6), 96, 48)
	_active_planet_mesh.rotation_degrees = PLANET_TILT
	_planet_group.add_child(_active_planet_mesh)

	var clouds: ShaderMaterial = AssetLib.make_clouds_material()
	clouds.set_shader_parameter("cloud_color", Color(0.90, 0.96, 1.0))
	clouds.set_shader_parameter("scatter", Color(0.40, 0.48, 0.56))
	_active_clouds_mesh = _make_hi_sphere(6.72, clouds, 96, 48)
	_active_planet_mesh.add_child(_active_clouds_mesh)
	if not await _breath():
		return

	_planet_props_group = Node3D.new()
	_active_planet_mesh.add_child(_planet_props_group)
	_planet_orbit_group = Node3D.new()
	_planet_group.add_child(_planet_orbit_group)

	_active_atmo_mesh = _make_hi_sphere(7.35, ShaderMaterial.new(), 96, 48)
	var am: ShaderMaterial = ShaderMaterial.new()
	am.shader = load("res://src/shaders/planet_atmosphere.gdshader")
	am.set_shader_parameter("body_share", 6.5 / 7.35)
	_active_atmo_mesh.material_override = am
	_planet_group.add_child(_active_atmo_mesh)
	if not await _breath():
		return

	# 4. Combat & VFX Layers (active in System & Planet views)
	_combat_group = Node3D.new()
	add_child(_combat_group)

	# Glow thread: a petrol light strand the ship lowers to gather life
	_beam = LifeBeam.new()
	add_child(_beam)

	_vfx_group = Node3D.new()
	add_child(_vfx_group)
	_fire = SpaceFire.new()
	add_child(_fire)

	# 5. Player Spaceship (+ escort drone)
	_ship = PartMeshFactory.build_creature_actor(GameState.spaceship_dna)
	_ship.scale = Vector3.ONE * 0.75
	if not await _breath():
		return
	# A small drone in the player's own colours keeps it company.
	var drone: Node3D = _make_fleet_ship("trader", 1, 0.62, GameState.spaceship_dna.get("colors", {}))
	drone.position = Vector3(1.25, 0.42, -0.42)
	_ship.add_child(drone)
	if not await _breath():
		return
	var drive_halo: MeshInstance3D = MeshInstance3D.new()
	drive_halo.name = "ShipDriveHalo"
	var dh_torus: TorusMesh = TorusMesh.new()
	dh_torus.inner_radius = 0.72
	dh_torus.outer_radius = 0.88
	dh_torus.rings = 32
	dh_torus.ring_segments = 12
	drive_halo.mesh = dh_torus
	drive_halo.position = Vector3(0.0, -0.34, 0.0)
	drive_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dh_mat: StandardMaterial3D = StandardMaterial3D.new()
	dh_mat.albedo_color = Color(0.28, 0.94, 1.0, 0.68)
	dh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dh_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	drive_halo.material_override = dh_mat
	_ship.add_child(drive_halo)
	_ship_drive_halo = drive_halo

	var drive_core: MeshInstance3D = MeshInstance3D.new()
	drive_core.name = "ShipDriveCore"
	var dc_sph: SphereMesh = SphereMesh.new()
	dc_sph.radius = 0.30
	dc_sph.height = 0.16
	dc_sph.radial_segments = 16
	dc_sph.rings = 8
	drive_core.mesh = dc_sph
	drive_core.position = Vector3(0.0, -0.30, 0.0)
	drive_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dc_mat: StandardMaterial3D = StandardMaterial3D.new()
	dc_mat.albedo_color = Color(0.54, 0.98, 1.0, 0.80)
	dc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drive_core.material_override = dc_mat
	_ship.add_child(drive_core)
	add_child(_ship)
	if not await _breath():
		return

	await _build_initial_system_view()


func _make_torus(outer_r: float, pipe_r: float, col: Color, emit: Color) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.outer_radius = outer_r
	tm.inner_radius = maxf(0.1, outer_r - pipe_r * 2.0)
	mi.mesh = tm
	mi.material_override = PartMeshFactory.make_solid_material(col, 0.2, 0.1, emit)
	return mi


func _make_halo_ring(radius: float, tube_r: float, col: Color, rings: int = 64) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.outer_radius = radius + tube_r
	tm.inner_radius = maxf(0.1, radius - tube_r)
	tm.rings = rings
	tm.ring_segments = 8
	mi.mesh = tm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _make_orbit_ring(orbit_r: float) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.outer_radius = orbit_r + 0.36
	tm.inner_radius = maxf(0.1, orbit_r - 0.36)
	tm.rings = 128
	# Four sides pressed flat: a ribbon in the plane of the planets.
	tm.ring_segments = 4
	mi.mesh = tm
	mi.scale = Vector3(1.0, 0.001, 1.0)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/orbit_line.gdshader")
	mat.set_shader_parameter("radius", orbit_r)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _make_hi_sphere(radius: float, mat: Material, radial_segs: int = 64, ring_segs: int = 32) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = radial_segs
	sm.rings = ring_segs
	mi.mesh = sm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _apply_space_prop_rim(node: Node, rim_val: float, rim_col_tint: float, emit_cap: float = 0.95) -> void:
	if node == null:
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.material_override is StandardMaterial3D:
			var ov_dup: StandardMaterial3D = (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			ov_dup.rim_enabled = true
			ov_dup.rim = rim_val
			ov_dup.rim_tint = rim_col_tint
			if ov_dup.emission_enabled:
				ov_dup.emission_energy_multiplier = minf(ov_dup.emission_energy_multiplier, emit_cap)
			mi.material_override = ov_dup
		elif mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var smat: Material = mi.get_surface_override_material(s)
				if smat == null:
					smat = mi.mesh.surface_get_material(s)
				if smat is StandardMaterial3D:
					var dup: StandardMaterial3D = (smat as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.rim_enabled = true
					dup.rim = rim_val
					dup.rim_tint = rim_col_tint
					if dup.emission_enabled:
						dup.emission_energy_multiplier = minf(dup.emission_energy_multiplier, emit_cap)
					mi.set_surface_override_material(s, dup)
	for ch: Node in node.get_children():
		_apply_space_prop_rim(ch, rim_val, rim_col_tint, emit_cap)


## Colours of the ground by planet kind: deep, shallow, shore, low, high, rock, peak.
const WORLD_COLORS: Dictionary = {
	"gaia": [Color(0.02, 0.20, 0.44), Color(0.08, 0.60, 0.70), Color(0.90, 0.78, 0.54), Color(0.27, 0.47, 0.20), Color(0.08, 0.29, 0.18), Color(0.48, 0.42, 0.42), Color(0.94, 0.97, 1.0)],
	"desert": [Color(0.34, 0.20, 0.14), Color(0.52, 0.33, 0.20), Color(0.72, 0.54, 0.32), Color(0.72, 0.56, 0.34), Color(0.72, 0.42, 0.22), Color(0.54, 0.28, 0.20), Color(0.72, 0.65, 0.51)],
	"lava": [Color(0.42, 0.05, 0.02), Color(1.0, 0.42, 0.08), Color(0.20, 0.09, 0.08), Color(0.17, 0.13, 0.14), Color(0.27, 0.20, 0.20), Color(0.38, 0.28, 0.26), Color(0.56, 0.44, 0.38)],
	"ice": [Color(0.16, 0.42, 0.62), Color(0.50, 0.80, 0.90), Color(0.54, 0.70, 0.78), Color(0.58, 0.70, 0.80), Color(0.42, 0.57, 0.70), Color(0.28, 0.36, 0.48), Color(0.72, 0.80, 0.88)],
}


func _giant_style(p: Dictionary) -> int:
	var here: Array = _systems[_current_sys_idx]["planets"] if _current_sys_idx < _systems.size() else []
	return GasGiant.style_of(p, here, _current_sys_idx)


## What a planet looks like. Rising T-scores bring water and green before the world turns into a garden.
func _make_planet_look(p: Dictionary, p_kind: String, sun_way: Vector3 = Vector3.ZERO) -> Material:
	if bool(p.get("destroyed", false)):
		return PartMeshFactory.make_solid_material(Color(0.24, 0.20, 0.22), 0.74)
	if not WORLD_COLORS.has(p_kind):
		return GasGiant.look(_giant_style(p), PlanetLand.seed_of(p), sun_way)
	var life: float = clampf(float(compute_t_score(float(p.get("temp", 0.0)), float(p.get("atmo", 0.0)))) / 3.0, 0.0, 1.0)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/planet_world.gdshader")
	var own: Array = WORLD_COLORS[p_kind]
	var garden: Array = WORLD_COLORS["gaia"]
	var names: Array[String] = ["deep_color", "shallow_color", "shore_color", "low_color", "high_color", "rock_color", "peak_color"]
	for i: int in range(names.size()):
		var toward: float = life * 0.75 if p_kind != "lava" or i >= 2 else 0.0
		mat.set_shader_parameter(names[i], (own[i] as Color).lerp(garden[i], toward))
	mat.set_shader_parameter("seed", PlanetLand.seed_of(p))
	mat.set_shader_parameter("sea", {"gaia": 0.50, "desert": 0.16 + life * 0.24, "lava": 0.40, "ice": 0.44}[p_kind])
	mat.set_shader_parameter("cap", {"gaia": 0.90, "desert": 1.10 - life * 0.14, "lava": 1.20, "ice": 0.62 + life * 0.20}[p_kind])
	mat.set_shader_parameter("sea_glow", 1.5 if p_kind == "lava" else 0.0)
	mat.set_shader_parameter("sea_rough", {"gaia": 0.36, "desert": 0.80 - life * 0.4, "lava": 0.70, "ice": 0.30}[p_kind])
	mat.set_shader_parameter("dunes", 1.0 - life if p_kind == "desert" else 0.0)
	mat.set_shader_parameter("frost", {"gaia": 1.0, "desert": life, "lava": 0.0, "ice": 1.0}[p_kind])
	mat.set_shader_parameter("moving", 1.0 if p_kind == "gaia" or p_kind == "lava" else 0.0)
	PlanetWork.paint(mat, p)
	return mat


func _get_corona_shader() -> Shader:
	if _corona_shader == null:
		_corona_shader = Shader.new()
		_corona_shader.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, cull_front;
uniform vec4 core_color : source_color = vec4(1.0, 0.90, 0.56, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.48, 0.16, 1.0);
uniform float power = 2.8;
uniform float intensity = 0.95;
void fragment() {
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float falloff = pow(ndv, power);
	ALBEDO = mix(rim_color.rgb, core_color.rgb, ndv) * falloff * intensity;
	ALPHA = clamp(falloff * intensity, 0.0, 1.0);
}
"""
	return _corona_shader


func _get_star_surface_shader() -> Shader:
	if _star_surface_shader == null:
		_star_surface_shader = load("res://src/shaders/star_surface.gdshader")
	return _star_surface_shader


func _resolve_star_spectral_palette(s_col: Color, is_home: bool, is_iron_swarm: bool) -> Dictionary:
	# Map star spectral class gracefully so home/G-stars glow warm gold/amber (never neon green)
	if is_iron_swarm or (s_col.r > s_col.g * 1.6 and s_col.r > s_col.b * 1.6):
		return {
			"surface_core": Color(1.0, 0.82, 0.62, 1.0),
			"surface_rim": Color(0.98, 0.34, 0.22, 1.0),
			"corona_core": Color(1.0, 0.56, 0.34, 1.0),
			"corona_rim": Color(0.94, 0.18, 0.20, 1.0),
			"light": Color(1.0, 0.78, 0.68),
		}
	if not is_home and s_col.b > s_col.r * 1.08:
		return {
			"surface_core": Color(0.94, 0.98, 1.0, 1.0),
			"surface_rim": Color(0.54, 0.78, 1.0, 1.0),
			"corona_core": Color(0.78, 0.92, 1.0, 1.0),
			"corona_rim": Color(0.32, 0.62, 1.0, 1.0),
			"light": Color(0.84, 0.92, 1.0),
		}
	if not is_home and s_col.r > s_col.g * 1.15 and s_col.g > s_col.b * 1.1:
		return {
			"surface_core": Color(1.0, 0.90, 0.68, 1.0),
			"surface_rim": Color(0.98, 0.50, 0.24, 1.0),
			"corona_core": Color(1.0, 0.76, 0.44, 1.0),
			"corona_rim": Color(1.0, 0.36, 0.16, 1.0),
			"light": Color(1.0, 0.86, 0.72),
		}
	return {
		"surface_core": Color(1.0, 0.90, 0.58, 1.0),
		"surface_rim": Color(0.98, 0.46, 0.14, 1.0),
		"corona_core": Color(1.0, 0.78, 0.36, 1.0),
		"corona_rim": Color(0.98, 0.36, 0.10, 1.0),
		"light": Color(1.0, 0.94, 0.82),
	}


func _get_core_obsidian_shader() -> Shader:
	if _core_obsidian_shader == null:
		_core_obsidian_shader = Shader.new()
		_core_obsidian_shader.code = """shader_type spatial;
render_mode unshaded, cull_back;
uniform vec4 obsidian_color : source_color = vec4(0.055, 0.025, 0.042, 1.0);
uniform vec4 crimson_color : source_color = vec4(0.88, 0.14, 0.14, 1.0);
uniform vec4 ember_color : source_color = vec4(1.0, 0.48, 0.14, 1.0);
uniform float pulse_strength = 1.0;
varying vec3 v_local_dir;
void vertex() {
	v_local_dir = normalize(VERTEX);
}
void fragment() {
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	vec3 p = v_local_dir * 5.2 + vec3(TIME * 0.18, -TIME * 0.11, TIME * 0.14);
	float veins = 0.5 + 0.5 * sin(p.x * 2.4 + sin(p.y * 2.8 + p.z * 2.1)) * cos(p.z * 2.6 - p.y * 1.9);
	float fissure = smoothstep(0.68, 0.94, veins) * (0.35 + 0.65 * (1.0 - ndv));
	float rim = pow(1.0 - ndv, 2.35);
	vec3 rim_col = mix(crimson_color.rgb, ember_color.rgb, pow(1.0 - ndv, 1.1) * 0.65);
	vec3 vein_col = mix(crimson_color.rgb, ember_color.rgb, smoothstep(0.75, 0.98, veins));
	vec3 col = obsidian_color.rgb;
	col = mix(col, vein_col * 0.92, fissure * 0.62 * pulse_strength);
	col += rim_col * rim * 1.05 * pulse_strength;
	ALBEDO = col;
}
"""
	return _core_obsidian_shader


func _get_core_accretion_shader() -> Shader:
	if _core_accretion_shader == null:
		_core_accretion_shader = Shader.new()
		_core_accretion_shader.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, cull_disabled;
uniform vec4 crimson_color : source_color = vec4(0.86, 0.12, 0.16, 1.0);
uniform vec4 amber_color : source_color = vec4(1.0, 0.48, 0.14, 1.0);
uniform float pulse_strength = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x + 0.00001);
	float swirl_a = 0.5 + 0.5 * sin(ang * 3.0 - r * 8.5 + TIME * 1.35);
	float swirl_b = 0.5 + 0.5 * cos(ang * 5.0 + r * 6.0 - TIME * 0.85);
	float band = smoothstep(0.32, 0.47, r) * (1.0 - smoothstep(0.56, 0.95, r));
	float photon_rim = exp(-pow((r - 0.44) * 9.0, 2.0));
	float outer_wisp = exp(-pow((r - 0.72) * 7.5, 2.0)) * (0.28 + 0.72 * swirl_b);
	vec3 grad = mix(crimson_color.rgb, amber_color.rgb, clamp(photon_rim * 0.68 + swirl_a * 0.42, 0.0, 1.0));
	float energy = (band * (0.24 + 0.54 * swirl_a) * 0.56 + photon_rim * 0.42 + outer_wisp * 0.18) * pulse_strength;
	float fade = 1.0 - smoothstep(0.88, 0.99, r);
	ALBEDO = grad * energy * fade;
	ALPHA = clamp(energy * fade, 0.0, 0.68);
}
"""
	return _core_accretion_shader


func _get_wormhole_vortex_shader() -> Shader:
	if _wormhole_vortex_shader == null:
		_wormhole_vortex_shader = Shader.new()
		_wormhole_vortex_shader.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, cull_disabled;
uniform vec4 cyan_color : source_color = vec4(0.28, 0.88, 1.0, 1.0);
uniform vec4 violet_color : source_color = vec4(0.62, 0.36, 1.0, 1.0);
uniform vec4 accent_color : source_color = vec4(0.35, 0.85, 1.0, 1.0);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x + 0.00001);
	float swirl_a = 0.5 + 0.5 * sin(ang * 3.0 + r * 7.2 - TIME * 1.9);
	float swirl_b = 0.5 + 0.5 * cos(ang * 2.0 - r * 5.0 + TIME * 1.2);
	float band = smoothstep(0.14, 0.38, r) * (1.0 - smoothstep(0.54, 0.98, r));
	float inner_rim = exp(-pow((r - 0.31) * 6.8, 2.0));
	vec3 grad = mix(violet_color.rgb, cyan_color.rgb, clamp(swirl_a * 0.62 + swirl_b * 0.38, 0.0, 1.0));
	vec3 col = mix(grad, accent_color.rgb, 0.22);
	float energy = band * (0.34 + 0.66 * swirl_a) * 0.58 + inner_rim * 0.42;
	ALBEDO = col * energy;
	ALPHA = clamp(energy, 0.0, 0.82);
}
"""
	return _wormhole_vortex_shader


func _make_wormhole_visual(col: Color) -> Node3D:
	var root: Node3D = Node3D.new()
	var cyan_col: Color = Color(0.28, 0.88, 1.0).lerp(col, 0.30)
	var violet_col: Color = Color(0.62, 0.36, 1.0).lerp(col, 0.22)

	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.10, 0.08, 0.26, 0.56)
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var core: MeshInstance3D = PartMeshFactory._sphere(0.48, core_mat)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)

	var halo_mat: ShaderMaterial = ShaderMaterial.new()
	halo_mat.shader = _get_corona_shader()
	halo_mat.set_shader_parameter("core_color", cyan_col)
	halo_mat.set_shader_parameter("rim_color", violet_col)
	halo_mat.set_shader_parameter("power", 2.6)
	halo_mat.set_shader_parameter("intensity", 0.38)
	var halo_sphere: MeshInstance3D = PartMeshFactory._sphere(1.15, halo_mat)
	halo_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo_sphere)

	var disc: MeshInstance3D = MeshInstance3D.new()
	var disc_mesh: PlaneMesh = PlaneMesh.new()
	disc_mesh.size = Vector2(3.6, 3.6)
	disc.mesh = disc_mesh
	var vortex_mat: ShaderMaterial = ShaderMaterial.new()
	vortex_mat.shader = _get_wormhole_vortex_shader()
	vortex_mat.set_shader_parameter("cyan_color", cyan_col)
	vortex_mat.set_shader_parameter("violet_color", violet_col)
	vortex_mat.set_shader_parameter("accent_color", col)
	disc.material_override = vortex_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(disc)

	var r1: MeshInstance3D = _make_halo_ring(1.42, 0.065, Color(cyan_col.r, cyan_col.g, cyan_col.b, 0.34), 48)
	var r1_mat: StandardMaterial3D = r1.material_override as StandardMaterial3D
	if r1_mat != null:
		r1_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	root.add_child(r1)

	var r2: MeshInstance3D = _make_halo_ring(1.06, 0.045, Color(violet_col.r, violet_col.g, violet_col.b, 0.46), 48)
	var r2_mat: StandardMaterial3D = r2.material_override as StandardMaterial3D
	if r2_mat != null:
		r2_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	r2.rotation_degrees = Vector3(58.0, 24.0, 0.0)
	root.add_child(r2)
	return root


## Ship types and paint of everyone who flies here: main colour, second colour, trim, glow.
const FLEETS: Dictionary = {
	"pirate": {"types": ["fighter", "scout", "manta"], "paint": ["#d98a3d", "#5a3a2b", "#f6e3bd"], "glow": Color(1.0, 0.66, 0.20)},
	"swarm": {"types": ["cruiser", "saucer", "fighter"], "paint": ["#b3323a", "#33262f", "#c9b8b4"], "glow": Color(1.0, 0.26, 0.18)},
	"trader": {"types": ["freighter", "scout", "freighter"], "paint": ["#f4f1e6", "#2a8f8a", "#ffc93c"], "glow": Color(0.35, 0.95, 1.0)},
	"ally": {"types": ["manta", "fighter", "scout"], "paint": ["#7bc86c", "#2f5d50", "#ffe59a"], "glow": Color.TRANSPARENT},
}


## One ship of a fleet, nose towards +Z, `span` long or wide, welded into a single mesh.
static func _make_fleet_ship(fleet: String, which: int, span: float, paint: Dictionary = {}) -> Node3D:
	var info: Dictionary = FLEETS[fleet]
	var types: Array = info["types"]
	var plan: Dictionary = MachineMaker.roll(3 + which % types.size(), "spaceship", str(types[which % types.size()]))
	var paints: Array = info["paint"]
	plan["colors"] = paint if not paint.is_empty() else {"base": paints[0], "coat": paints[1], "detail": paints[2], "pattern": 0}
	return _fit_machine(plan, span, info["glow"])


static func _fit_machine(plan: Dictionary, span: float, glow: Color = Color.TRANSPARENT) -> Node3D:
	var hull: MeshInstance3D = MachineKit.baked(PartMeshFactory.build_creature_actor(plan), str(plan), glow)
	var box: AABB = hull.get_aabb()
	hull.scale = Vector3.ONE * span / maxf(0.01, maxf(box.size.x, box.size.z))
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var root: Node3D = Node3D.new()
	root.add_child(hull)
	return root


func _make_enemy_ship_mesh(is_iron_swarm: bool, which: int = 0) -> Node3D:
	return _make_fleet_ship("swarm" if is_iron_swarm else "pirate", which, 2.9 if is_iron_swarm else 2.4)


static func _orient_to_normal(node: Node3D, n: Vector3) -> void:
	var up: Vector3 = n.normalized()
	var ref: Vector3 = Vector3.RIGHT if absf(up.dot(Vector3.UP)) > 0.92 else Vector3.UP
	var x_ax: Vector3 = ref.cross(up).normalized()
	node.basis = Basis(x_ax, up, x_ax.cross(up).normalized())


func _get_planet_kind(p: Dictionary) -> String:
	var raw_t: int = compute_t_score(float(p.get("temp", 1.0)), float(p.get("atmo", 1.0)))
	var stab_t: int = compute_stabilized_t_score(p)
	var base_kind: String = str(p.get("planet_kind", ""))
	if base_kind.is_empty():
		var tv: float = float(p.get("temp", 0.0))
		if stab_t >= 2:
			base_kind = "gaia"
		elif tv > 0.55:
			base_kind = "lava"
		elif tv > 0.15:
			base_kind = "desert"
		elif tv < -0.35:
			base_kind = "ice"
		else:
			base_kind = "gas"
	if base_kind != "gas" and (stab_t >= 2 or raw_t >= 3):
		return "gaia"
	return base_kind


func _make_starlane_beam(pos_a: Vector3, pos_b: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var dist: float = pos_a.distance_to(pos_b)
	var mi: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = 0.085
	cm.bottom_radius = 0.085
	cm.height = maxf(0.1, dist)
	cm.radial_segments = 6
	mi.mesh = cm
	mi.material_override = mat
	var mid: Vector3 = (pos_a + pos_b) * 0.5
	mi.position = mid
	var up_dir: Vector3 = (pos_b - pos_a).normalized()
	_orient_to_normal(mi, up_dir)
	return mi


func _rebuild_allied_starlanes() -> void:
	if _starlanes_group == null or _starlane_mat == null:
		return
	for ch: Node in _starlanes_group.get_children():
		ch.queue_free()
	var friendly_indices: Array[int] = []
	for si: int in range(_systems.size()):
		var sys: Dictionary = _systems[si]
		var own: String = str(sys.get("owner", ""))
		if own == GameState.species_name or (own != "Unbesiedelt" and not bool(sys.get("hostile", false)) and int(sys.get("relation", 0)) >= 75):
			friendly_indices.append(si)
	# Connect player/allied stars to nearest neighbor within 28 units
	var drawn: Dictionary = {}
	for i: int in range(friendly_indices.size()):
		var a_idx: int = friendly_indices[i]
		var pa: Vector3 = _systems[a_idx]["pos"] as Vector3
		var closest_b: int = -1
		var closest_d: float = 34.0
		for j: int in range(friendly_indices.size()):
			if i == j:
				continue
			var b_idx: int = friendly_indices[j]
			var pb: Vector3 = _systems[b_idx]["pos"] as Vector3
			var d: float = pa.distance_to(pb)
			if d < 32.0:
				var key: String = "%d_%d" % [mini(a_idx, b_idx), maxi(a_idx, b_idx)]
				if not drawn.has(key) and (a_idx == _home_sys_idx or b_idx == _home_sys_idx or d < 22.0):
					drawn[key] = true
					_starlanes_group.add_child(_make_starlane_beam(pa, pb, _starlane_mat))
			if d < closest_d:
				closest_d = d
				closest_b = b_idx
		if closest_b >= 0:
			var key2: String = "%d_%d" % [mini(a_idx, closest_b), maxi(a_idx, closest_b)]
			if not drawn.has(key2):
				drawn[key2] = true
				_starlanes_group.add_child(_make_starlane_beam(pa, _systems[closest_b]["pos"] as Vector3, _starlane_mat))


func _clear_and_build_system_star(sys: Dictionary) -> void:
	for c: Node in _system_group.get_children():
		c.queue_free()
	_asteroids.clear()
	_shuttles.clear()
	_corona_nodes.clear()
	_space_station = null
	_station_planet_idx = 0
	_clear_combat_entities()

	var s_col: Color = sys["star_color"] as Color
	var is_home_sys: bool = (_current_sys_idx == _home_sys_idx)
	var is_swarm_sys: bool = (str(sys.get("owner", "")) == "Eisenschwarm")
	var pal: Dictionary = _resolve_star_spectral_palette(s_col, is_home_sys, is_swarm_sys)
	var surface_core: Color = pal["surface_core"] as Color
	var surface_rim: Color = pal["surface_rim"] as Color
	var corona_core: Color = pal["corona_core"] as Color
	var corona_rim: Color = pal["corona_rim"] as Color
	var light_col: Color = pal["light"] as Color

	# High-subdivision 64x32 glowing warm photosphere
	var star_mat: ShaderMaterial = ShaderMaterial.new()
	star_mat.shader = _get_star_surface_shader()
	star_mat.set_shader_parameter("core_color", surface_core)
	star_mat.set_shader_parameter("rim_color", surface_rim)
	star_mat.set_shader_parameter("glow_strength", 0.96)
	var star: MeshInstance3D = _make_hi_sphere(2.45, star_mat, 64, 32)
	_system_group.add_child(star)

	# Silky, smooth radial Fresnel plasma Solar Corona (fades cleanly to alpha=0 at outer rim)
	var corona_inner_mat: ShaderMaterial = ShaderMaterial.new()
	corona_inner_mat.shader = _get_corona_shader()
	corona_inner_mat.set_shader_parameter("core_color", corona_core)
	corona_inner_mat.set_shader_parameter("rim_color", corona_rim)
	corona_inner_mat.set_shader_parameter("power", 2.6)
	corona_inner_mat.set_shader_parameter("intensity", 0.72)
	var corona_inner: MeshInstance3D = _make_hi_sphere(3.65, corona_inner_mat, 64, 32)
	_system_group.add_child(corona_inner)
	_corona_nodes.append(corona_inner)

	var corona_outer_mat: ShaderMaterial = ShaderMaterial.new()
	corona_outer_mat.shader = _get_corona_shader()
	corona_outer_mat.set_shader_parameter("core_color", corona_core.lerp(corona_rim, 0.25))
	corona_outer_mat.set_shader_parameter("rim_color", corona_rim)
	corona_outer_mat.set_shader_parameter("power", 3.4)
	corona_outer_mat.set_shader_parameter("intensity", 0.42)
	var corona_outer: MeshInstance3D = _make_hi_sphere(5.25, corona_outer_mat, 64, 32)
	_system_group.add_child(corona_outer)
	_corona_nodes.append(corona_outer)

	var glow_quad: QuadMesh = QuadMesh.new()
	glow_quad.size = Vector2.ONE * 24.0
	var glow_mat: ShaderMaterial = ShaderMaterial.new()
	glow_mat.shader = load("res://src/shaders/star_glow.gdshader")
	glow_mat.set_shader_parameter("inner_color", corona_core)
	glow_mat.set_shader_parameter("outer_color", corona_rim)
	glow_mat.set_shader_parameter("body_share", 2.3 / 12.0)
	var glow: MeshInstance3D = MeshInstance3D.new()
	glow.name = "StarGlow"
	glow.mesh = glow_quad
	glow.material_override = glow_mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_system_group.add_child(glow)

	var dust_plane: PlaneMesh = PlaneMesh.new()
	dust_plane.size = Vector2.ONE * 72.0
	var dust_mat: ShaderMaterial = ShaderMaterial.new()
	dust_mat.shader = load("res://src/shaders/system_dust.gdshader")
	dust_mat.set_shader_parameter("warm_color", corona_rim.lerp(corona_core, 0.4))
	var dust: MeshInstance3D = MeshInstance3D.new()
	dust.name = "SystemDust"
	dust.mesh = dust_plane
	dust.material_override = dust_mat
	dust.position.y = -2.6
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_system_group.add_child(dust)

	var star_light: OmniLight3D = OmniLight3D.new()
	star_light.light_color = light_col
	star_light.light_energy = 1.95
	star_light.omni_range = 44.0
	_system_group.add_child(star_light)


func _build_system_planet(p: Dictionary, pi: int, station_found: bool) -> bool:
	var orb_r: float = float(p["orbit_r"])
	# A golden angle apart, so the planets never bunch up behind the sun or behind each other.
	p["orbit_ang"] = 0.05 - float(_current_sys_idx % 5) * 0.12 + float(pi) * 2.39996
	# Refined translucent pearl-aqua hairline orbital ring
	var orbit_ring: MeshInstance3D = _make_orbit_ring(orb_r)
	_system_group.add_child(orbit_ring)
	orbit_ring.rotation.y = -float(p["orbit_ang"])
	p["sys_ring"] = orbit_ring
	var t_sc: int = compute_stabilized_t_score(p)
	var is_dest: bool = bool(p.get("destroyed", false))
	var p_kind: String = _get_planet_kind(p)
	var p_rad: float = 1.6 * float(GasGiant.STYLES[_giant_style(p)]["size"]) if p_kind == "gas" else (2.1 if p_kind == "gaia" else 1.85)
	var pmat: Material = _make_planet_look(p, p_kind)
	var pm: MeshInstance3D = _make_hi_sphere(p_rad, pmat, 48, 24)
	var ang: float = float(p["orbit_ang"])
	pm.position = Vector3(cos(ang) * orb_r, 0.0, sin(ang) * orb_r)
	_system_group.add_child(pm)
	p["sys_node"] = pm
	pm.set_meta("reach", p_rad * (1.5 if p_kind == "gas" else 1.2))

	if not is_dest and (p_kind == "gaia" or t_sc >= 2):
		var c_shell: MeshInstance3D = PartMeshFactory._sphere(p_rad * 1.045, AssetLib.make_clouds_material())
		c_shell.name = "CloudShell"
		pm.add_child(c_shell)
	if not is_dest and p_kind != "gas" and (p_kind == "gaia" or t_sc >= 1):
		var air_mat: ShaderMaterial = ShaderMaterial.new()
		air_mat.shader = load("res://src/shaders/planet_atmosphere.gdshader")
		air_mat.set_shader_parameter("body_share", 1.0 / 1.16)
		var air: MeshInstance3D = _make_hi_sphere(p_rad * 1.16, air_mat, 40, 20)
		air.name = "Air"
		pm.add_child(air)
	if not is_dest and p_kind == "gas":
		# The whole giant leans; its clouds turn in the shader, so ring and shadow stay put.
		var style: int = _giant_style(p)
		pm.rotation_degrees = GasGiant.STYLES[style]["tilt"]
		var gas_ring: MeshInstance3D = GasGiant.ring(style, p_rad, PlanetLand.seed_of(p))
		if gas_ring != null:
			pm.add_child(gas_ring)

	if bool(p.get("colonized", false)):
		var ring: MeshInstance3D = _make_halo_ring(p_rad + 0.42, 0.048, Color(0.32, 0.94, 0.78, 0.62), 64)
		pm.add_child(ring)
		if not station_found:
			_station_planet_idx = pi
			station_found = true
	if pi == _station_planet_idx:
		_station_reach = p_rad + 2.0
	return station_found


func _build_system_station(sys: Dictionary, planets: Array, station_found: bool) -> bool:
	var sys_owner: String = str(sys.get("owner", "Unbesiedelt"))
	var has_station: bool = station_found or (sys_owner != "Unbesiedelt" and not bool(sys.get("hostile", false)) and planets.size() > 0)
	if has_station:
		var st_glb: Node3D = AssetLib.spawn_model("space_station", 1.15, Color(1.0, 1.0, 1.0))
		if st_glb != null:
			_apply_space_prop_rim(st_glb, 0.38, 0.36, 0.90)
			_space_station = st_glb
			_system_group.add_child(_space_station)
			_station_orbit_ang = 0.4
	return has_station


func _build_system_asteroid(ai: int, belt_count: int, belt_r_min: float, srng: RandomNumberGenerator) -> void:
	var a_ang: float = float(ai) * (TAU / float(belt_count)) + srng.randf_range(-0.18, 0.18)
	var a_rad: float = belt_r_min + srng.randf_range(0.0, 4.4)
	var a_sc: float = srng.randf_range(0.24, 0.58)
	var rock: Node3D = AssetLib.spawn_model("asteroid_rock", a_sc, Color(1.0, 1.0, 1.0))
	if rock != null:
		_apply_space_prop_rim(rock, 0.26, 0.42, 0.85)
		rock.position = Vector3(cos(a_ang) * a_rad, srng.randf_range(-1.1, 1.1), sin(a_ang) * a_rad)
		rock.rotation = Vector3(srng.randf_range(0.0, TAU), srng.randf_range(0.0, TAU), srng.randf_range(0.0, TAU))
		_system_group.add_child(rock)
		_asteroids.append({
			"node": rock,
			"angle": a_ang,
			"radius": a_rad,
			"y": rock.position.y,
			"orbit_speed": srng.randf_range(0.025, 0.065),
			"tumble": Vector3(srng.randf_range(-0.5, 0.5), srng.randf_range(-0.7, 0.7), srng.randf_range(-0.4, 0.4)),
		})


func _build_system_shuttle(shi: int, planets: Array, srng: RandomNumberGenerator) -> void:
	var sh_glb: Node3D = _make_fleet_ship("trader", shi, 1.7)
	if sh_glb != null:
		_system_group.add_child(sh_glb)
		sh_glb.add_child(_make_exhaust())
		var from_i: int = shi % planets.size()
		var to_i: int = (shi + 1) % planets.size()
		_shuttles.append({
			"node": sh_glb,
			"from_idx": from_i,
			"to_idx": to_i,
			"t": srng.randf_range(0.0, 1.0),
			"speed": srng.randf_range(0.11, 0.18),
			"arc_h": srng.randf_range(1.6, 3.0),
		})


func _finish_system_view(sys: Dictionary) -> void:
	# Spawn interceptors when entering non-bulwark hostile systems; standing bulwarks start their own fight.
	if not _is_bulwark(_current_sys_idx) and (bool(sys.get("hostile", false)) or int(sys.get("relation", 50)) < 15):
		_spawn_enemy_wave(2, false)


func _rebuild_system_view() -> void:
	var sys: Dictionary = _systems[_current_sys_idx]
	_clear_and_build_system_star(sys)
	var srng: RandomNumberGenerator = RandomNumberGenerator.new()
	srng.seed = 7700 + _current_sys_idx
	var planets: Array = sys["planets"]
	var max_orbit_r: float = 10.0
	var station_found: bool = false
	for pi: int in range(planets.size()):
		var p: Dictionary = planets[pi]
		max_orbit_r = maxf(max_orbit_r, float(p["orbit_r"]))
		station_found = _build_system_planet(p, pi, station_found)
	var has_station: bool = _build_system_station(sys, planets, station_found)
	var belt_r_min: float = max_orbit_r + 3.2
	var belt_count: int = 18
	for ai: int in range(belt_count):
		_build_system_asteroid(ai, belt_count, belt_r_min, srng)
	if planets.size() >= 2:
		var shuttle_count: int = 3 if has_station else 2
		for shi: int in range(shuttle_count):
			_build_system_shuttle(shi, planets, srng)
	_finish_system_view(sys)


func _build_initial_system_view() -> void:
	var sys: Dictionary = _systems[_current_sys_idx]
	_clear_and_build_system_star(sys)
	if not await _breath():
		return
	var srng: RandomNumberGenerator = RandomNumberGenerator.new()
	srng.seed = 7700 + _current_sys_idx
	var planets: Array = sys["planets"]
	var max_orbit_r: float = 10.0
	var station_found: bool = false
	for pi: int in range(planets.size()):
		var p: Dictionary = planets[pi]
		max_orbit_r = maxf(max_orbit_r, float(p["orbit_r"]))
		station_found = _build_system_planet(p, pi, station_found)
		if not await _breath():
			return
	var has_station: bool = _build_system_station(sys, planets, station_found)
	if not await _breath():
		return
	var belt_r_min: float = max_orbit_r + 3.2
	var belt_count: int = 18
	for ai: int in range(belt_count):
		_build_system_asteroid(ai, belt_count, belt_r_min, srng)
		if not await _breath():
			return
	if planets.size() >= 2:
		var shuttle_count: int = 3 if has_station else 2
		for shi: int in range(shuttle_count):
			_build_system_shuttle(shi, planets, srng)
			if not await _breath():
				return
	_finish_system_view(sys)


func _prepare_planet_visuals() -> Dictionary:
	var planets: Array = _systems[_current_sys_idx]["planets"]
	if _current_planet_idx >= planets.size():
		_current_planet_idx = 0
	var p: Dictionary = planets[_current_planet_idx]
	var raw_t: int = compute_t_score(float(p["temp"]), float(p["atmo"]))
	var stab_t: int = compute_stabilized_t_score(p)
	var is_destroyed: bool = bool(p.get("destroyed", false))
	var p_kind: String = _get_planet_kind(p)
	_active_planet_mesh.material_override = _make_planet_look(p, p_kind, _sun_way)
	_work.dress(_active_planet_mesh.material_override)
	var is_giant: bool = p_kind == "gas" and not is_destroyed
	if is_giant:
		_active_planet_mesh.rotation_degrees = GasGiant.STYLES[_giant_style(p)]["tilt"]
	elif _giant_shown:
		_active_planet_mesh.rotation_degrees = PLANET_TILT
	_giant_shown = is_giant
	if _active_clouds_mesh != null:
		_active_clouds_mesh.visible = (not is_destroyed and p_kind != "gas" and (p_kind == "gaia" or raw_t >= 1))
	_active_atmo_mesh.visible = (not is_destroyed and (raw_t >= 1 or p_kind == "gas" or p_kind == "gaia"))
	if _active_atmo_mesh.visible and _active_atmo_mesh.material_override is ShaderMaterial:
		var amat: ShaderMaterial = _active_atmo_mesh.material_override as ShaderMaterial
		var atmo_col: Color = Color(0.28, 0.80, 1.0, 1.0)
		if p_kind == "lava":
			atmo_col = Color(1.0, 0.42, 0.18, 0.85)
		elif p_kind == "ice":
			atmo_col = Color(0.68, 0.90, 1.0, 0.92)
		elif p_kind == "desert":
			atmo_col = Color(0.96, 0.78, 0.48, 0.82)
		elif p_kind == "gas":
			var tones: Array = GasGiant.STYLES[_giant_style(p)]["colors"]
			atmo_col = Color((tones[1] as Color).lerp(tones[2], 0.35), 0.60)
		elif stab_t >= 2:
			atmo_col = Color(0.28, 0.80, 1.0, 1.0)
		elif raw_t >= 2:
			atmo_col = Color(0.55, 0.85, 0.65, 0.9)
		else:
			atmo_col = Color(0.85, 0.72, 0.45, 0.75)
		amat.set_shader_parameter("atmosphere_color", atmo_col)
		amat.set_shader_parameter("intensity", 1.0 + float(raw_t) * 0.25)

	# Rebuild surface vegetation, colonies, gas ring & orbital turret props
	_planet_beacons.clear()
	_planet_buildings.clear()
	_flight.forget_vents()
	_uber_turret_orbit = null
	for group: Node3D in [_planet_props_group, _planet_orbit_group]:
		for c: Node in group.get_children():
			group.remove_child(c)
			c.queue_free()
	var land_seed: Vector3 = PlanetLand.seed_of(p)
	var to_land: Basis = _to_land()
	var taken: Array[Vector3] = []
	_planet_taken = taken
	if is_destroyed:
		return {"p": p, "p_kind": p_kind, "destroyed": true}
	if _visits != null and _visits.is_inside_tree():
		_visits.dress_planet(taken)

	if p_kind == "gas":
		var style: int = _giant_style(p)
		var gas_ring: MeshInstance3D = GasGiant.ring(style, 6.5, PlanetLand.seed_of(p), _sun_way)
		if gas_ring != null:
			gas_ring.rotation_degrees = GasGiant.STYLES[style]["tilt"]
			_planet_orbit_group.add_child(gas_ring)
	return {"p": p, "p_kind": p_kind, "destroyed": false, "land_seed": land_seed, "to_land": to_land, "taken": taken}


func _build_planet_geysers(p: Dictionary, p_kind: String, land_seed: Vector3, to_land: Basis, taken: Array[Vector3]) -> void:
	if p_kind != "gas":
		var sp_col: Color = _spice_tint(str(p.get("spice", "Pink-Glimmersalz")))
		var vent_mesh: CylinderMesh = CylinderMesh.new()
		vent_mesh.top_radius = 0.14
		vent_mesh.bottom_radius = 0.30
		vent_mesh.height = 0.20
		vent_mesh.radial_segments = 12
		var vent_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.20, 0.19, 0.24), 0.78, 0.08)
		var gring_mesh: TorusMesh = TorusMesh.new()
		gring_mesh.inner_radius = 0.28
		gring_mesh.outer_radius = 0.38
		gring_mesh.rings = 20
		gring_mesh.ring_segments = 8
		var gring_mat: StandardMaterial3D = StandardMaterial3D.new()
		gring_mat.albedo_color = Color(sp_col.r, sp_col.g, sp_col.b, 0.46)
		gring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var plume_mesh: CylinderMesh = CylinderMesh.new()
		plume_mesh.cap_top = false
		plume_mesh.cap_bottom = false
		plume_mesh.top_radius = 0.25
		plume_mesh.bottom_radius = 0.07
		plume_mesh.height = 0.88
		plume_mesh.radial_segments = 16
		plume_mesh.rings = 4
		var plume_grad: Gradient = Gradient.new()
		plume_grad.offsets = PackedFloat32Array([0.0, 0.45, 0.85, 1.0])
		plume_grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 0.0),
			Color(1.0, 1.0, 1.0, 0.52),
			Color(1.0, 1.0, 1.0, 1.0),
			Color(1.0, 1.0, 1.0, 0.20),
		])
		var plume_grad_tex: GradientTexture2D = GradientTexture2D.new()
		plume_grad_tex.gradient = plume_grad
		plume_grad_tex.width = 64
		plume_grad_tex.height = 64
		plume_grad_tex.fill = GradientTexture2D.FILL_LINEAR
		plume_grad_tex.fill_from = Vector2(0.5, 0.0)
		plume_grad_tex.fill_to = Vector2(0.5, 1.0)
		var plume_mat: StandardMaterial3D = StandardMaterial3D.new()
		plume_mat.albedo_texture = plume_grad_tex
		plume_mat.albedo_color = Color(sp_col.r, sp_col.g, sp_col.b, 0.42)
		plume_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		plume_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		plume_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		plume_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		plume_mat.cull_mode = BaseMaterial3D.CULL_BACK
		for gi: int in range(3):
			var g_ang: float = 1.22 + float(gi) * (TAU / 3.0)
			var g_y: float = 0.14 - 0.18 * float(gi % 2)
			var g_dir: Vector3 = Vector3(cos(g_ang) * 0.94, g_y, sin(g_ang) * 0.94).normalized()
			g_dir = PlanetLand.dry_spot(to_land * g_dir, land_seed, taken, 0.35)
			taken.append(g_dir)
			var g_holder: Node3D = Node3D.new()
			g_holder.name = "SpiceGeyser_%d" % gi
			g_holder.position = g_dir * 6.46
			_orient_to_normal(g_holder, g_dir)
			var vent_mi: MeshInstance3D = MeshInstance3D.new()
			vent_mi.name = "SpiceVentMesh"
			vent_mi.mesh = vent_mesh
			vent_mi.material_override = vent_mat
			vent_mi.position.y = 0.08
			vent_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_holder.add_child(vent_mi)
			var gring_mi: MeshInstance3D = MeshInstance3D.new()
			gring_mi.name = "SpiceGeyserRing"
			gring_mi.mesh = gring_mesh
			gring_mi.material_override = gring_mat
			gring_mi.position.y = 0.08
			gring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_holder.add_child(gring_mi)
			var plume_mi: MeshInstance3D = MeshInstance3D.new()
			plume_mi.name = "SpiceGeyserPlume"
			plume_mi.mesh = plume_mesh
			plume_mi.material_override = plume_mat
			plume_mi.position.y = 0.52
			plume_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_holder.add_child(plume_mi)
			_planet_beacons.append({
				"node": plume_mi,
				"ring": gring_mi,
				"phase": float(gi) * 1.9,
				"is_geyser": true,
			})
			_planet_props_group.add_child(g_holder)
			_flight.add_vent(g_holder)

	for kind: String in ["lake", "volcano"]:
		taken.append_array(PlanetWork.directions(p, kind))


func _make_colony_shared() -> Dictionary:
	var col_ring_mesh: TorusMesh = TorusMesh.new()
	col_ring_mesh.inner_radius = 0.56
	col_ring_mesh.outer_radius = 0.68
	col_ring_mesh.rings = 28
	col_ring_mesh.ring_segments = 10
	var col_ring_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.32, 0.90, 0.96), 0.34, 0.25, Color(0.24, 0.86, 0.96))
	col_ring_mat.rim_enabled = true
	col_ring_mat.rim = 0.38
	col_ring_mat.emission_energy_multiplier = 0.28
	var col_shield_mesh: SphereMesh = SphereMesh.new()
	col_shield_mesh.radius = 0.72
	col_shield_mesh.height = 1.12
	col_shield_mesh.radial_segments = 24
	col_shield_mesh.rings = 12
	var col_shield_mat: StandardMaterial3D = StandardMaterial3D.new()
	col_shield_mat.albedo_color = Color(0.26, 0.92, 1.0, 0.16)
	col_shield_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	col_shield_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	col_shield_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	col_shield_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	col_shield_mat.cull_mode = BaseMaterial3D.CULL_BACK
	return {
		"ring_mesh": col_ring_mesh,
		"ring_mat": col_ring_mat,
		"shield_mesh": col_shield_mesh,
		"shield_mat": col_shield_mat,
	}


func _build_planet_colony_hub(ci: int, col_lvl: int, land_seed: Vector3, to_land: Basis, taken: Array[Vector3], shared: Dictionary) -> void:
	var c_ang: float = float(ci) * (TAU / maxf(1.0, float(col_lvl)))
	var c_dir: Vector3 = Vector3(cos(c_ang) * 0.85, 0.52, sin(c_ang) * 0.85).normalized()
	c_dir = PlanetLand.dry_spot(to_land * c_dir, land_seed, taken, 0.42, 0.14)
	taken.append(c_dir)
	var holder: Node3D = Node3D.new()
	holder.name = "ColonyHub_%d" % ci
	holder.position = c_dir * 6.45
	_orient_to_normal(holder, c_dir)
	holder.scale = Vector3.ONE * 1.8
	var base_ring: MeshInstance3D = MeshInstance3D.new()
	base_ring.name = "ColonyBaseRing"
	base_ring.mesh = shared["ring_mesh"] as Mesh
	base_ring.material_override = shared["ring_mat"] as Material
	base_ring.position.y = 0.06
	base_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(base_ring)
	var shield_aura: MeshInstance3D = MeshInstance3D.new()
	shield_aura.name = "ColonyShieldAura"
	shield_aura.mesh = shared["shield_mesh"] as Mesh
	shield_aura.material_override = shared["shield_mat"] as Material
	shield_aura.position.y = 0.22
	shield_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(shield_aura)
	var plan: Dictionary = MachineMaker.roll(ci + 2, "building", ["garden", "observatory", "hall", "wind"][ci % 4])
	if _visits != null:
		plan["colors"] = _visits.ship_here().get("colors", plan["colors"])
		if ci == 0 and not _visits.hall_here().is_empty():
			plan = _visits.hall_here()
	holder.add_child(_fit_machine(plan, 1.35))
	# Animated glowing colony beacon
	var beacon_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(UITheme.ACCENT_CYAN, 0.1, 0.0, UITheme.ACCENT_CYAN)
	beacon_mat.emission_energy_multiplier = 0.95
	var beacon: MeshInstance3D = PartMeshFactory._sphere(0.18, beacon_mat)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.position = Vector3(0.0, 0.88, 0.0)
	holder.add_child(beacon)
	_planet_beacons.append({"node": beacon, "shield": shield_aura, "phase": float(ci) * 1.4})
	_planet_buildings.append({"node": holder, "alpha": 1.0, "slots": []})
	_planet_props_group.add_child(holder)


func _build_planet_monolith(p: Dictionary, land_seed: Vector3, to_land: Basis, taken: Array[Vector3]) -> void:
	if bool(p.get("monolith_placed", false)):
		var m_dir: Vector3 = PlanetLand.dry_spot(to_land * Vector3(0.0, 0.92, 0.38), land_seed, taken, 0.35)
		taken.append(m_dir)
		var m_holder: Node3D = Node3D.new()
		m_holder.position = m_dir * 6.45
		_orient_to_normal(m_holder, m_dir)
		var mono_glb: Node3D = AssetLib.spawn_model("monolith_obelisk", 0.55, Color(0.88, 0.96, 1.0))
		if mono_glb != null:
			_apply_space_prop_rim(mono_glb, 0.50, 0.30, 0.95)
			StoryCutscene._clamp_model_emission(mono_glb, 0.65)
			m_holder.add_child(mono_glb)
		var mono_ring: MeshInstance3D = _make_torus(0.75, 0.06, UITheme.ACCENT_CYAN, UITheme.ACCENT_CYAN)
		mono_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mono_ring.position.y = 0.08
		m_holder.add_child(mono_ring)
		_planet_buildings.append({"node": m_holder, "alpha": 1.0, "slots": []})
		_planet_props_group.add_child(m_holder)


func _build_planet_turret_and_sync(p: Dictionary, p_kind: String) -> void:
	if bool(p.get("uber_turret", false)):
		var orbit_root: Node3D = Node3D.new()
		orbit_root.name = "UberTurretOrbit"
		orbit_root.rotation_degrees = Vector3(22.0, 0.0, 0.0)
		_planet_orbit_group.add_child(orbit_root)
		_uber_turret_orbit = orbit_root

		var turret_ring: MeshInstance3D = _make_halo_ring(8.1, 0.048, Color(0.96, 0.80, 0.36, 0.34), 96)
		turret_ring.name = "UberTurretHalo"
		turret_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tr_mat: StandardMaterial3D = turret_ring.material_override as StandardMaterial3D
		if tr_mat != null:
			tr_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		orbit_root.add_child(turret_ring)

		var sent_mesh: SphereMesh = SphereMesh.new()
		sent_mesh.radius = 0.26
		sent_mesh.height = 0.36
		sent_mesh.radial_segments = 6
		sent_mesh.rings = 3
		var sent_mat: StandardMaterial3D = StandardMaterial3D.new()
		sent_mat.albedo_color = Color(0.94, 0.78, 0.38)
		sent_mat.metallic = 0.72
		sent_mat.roughness = 0.24
		sent_mat.emission_enabled = true
		sent_mat.emission = Color(0.75, 0.56, 0.20)
		sent_mat.emission_energy_multiplier = 0.35
		var sent_mm: MultiMesh = MultiMesh.new()
		sent_mm.transform_format = MultiMesh.TRANSFORM_3D
		sent_mm.mesh = sent_mesh
		sent_mm.instance_count = 6

		var core_mesh: TorusMesh = TorusMesh.new()
		core_mesh.inner_radius = 0.26
		core_mesh.outer_radius = 0.34
		core_mesh.rings = 16
		core_mesh.ring_segments = 8
		var core_mat: StandardMaterial3D = StandardMaterial3D.new()
		core_mat.albedo_color = Color(0.36, 0.96, 1.0, 0.78)
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var core_mm: MultiMesh = MultiMesh.new()
		core_mm.transform_format = MultiMesh.TRANSFORM_3D
		core_mm.mesh = core_mesh
		core_mm.instance_count = 6

		for si: int in range(6):
			var ang: float = float(si) * (TAU / 6.0) + 0.32
			var spos: Vector3 = Vector3(cos(ang) * 8.1, 0.0, sin(ang) * 8.1)
			var sbasis: Basis = Basis(Vector3.UP, -ang)
			sent_mm.set_instance_transform(si, Transform3D(sbasis, spos))
			core_mm.set_instance_transform(si, Transform3D(sbasis, spos))

		var sent_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		sent_mmi.name = "UberTurretSentinels"
		sent_mmi.multimesh = sent_mm
		sent_mmi.material_override = sent_mat
		sent_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		orbit_root.add_child(sent_mmi)

		var core_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		core_mmi.name = "UberTurretCores"
		core_mmi.multimesh = core_mm
		core_mmi.material_override = core_mat
		core_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		orbit_root.add_child(core_mmi)

	# Sync system planet sphere material too
	var sys_node: MeshInstance3D = p.get("sys_node") as MeshInstance3D
	if sys_node != null:
		sys_node.material_override = _make_planet_look(p, p_kind)


func _refresh_planet_visuals() -> void:
	var prep: Dictionary = _prepare_planet_visuals()
	if bool(prep["destroyed"]):
		return
	var p: Dictionary = prep["p"] as Dictionary
	var p_kind: String = str(prep["p_kind"])
	var land_seed: Vector3 = prep["land_seed"] as Vector3
	var to_land: Basis = prep["to_land"] as Basis
	var taken: Array[Vector3] = prep["taken"] as Array[Vector3]
	_build_planet_geysers(p, p_kind, land_seed, to_land, taken)
	var col_lvl: int = int(p.get("colony_level", 0))
	if col_lvl > 0:
		var shared: Dictionary = _make_colony_shared()
		for ci: int in range(col_lvl):
			_build_planet_colony_hub(ci, col_lvl, land_seed, to_land, taken, shared)
	_build_planet_monolith(p, land_seed, to_land, taken)
	var flora_v: Variant = p.get("flora", {})
	var flora: Dictionary = flora_v as Dictionary if flora_v is Dictionary else {}
	var flora_total: int = int(flora.get("small", 0)) + int(flora.get("medium", 0)) + int(flora.get("large", 0))
	if p_kind != "gas":
		var leaf: Color = (WORLD_COLORS[p_kind][3] as Color).lerp(Color(0.24, 0.62, 0.22), 0.7) if WORLD_COLORS.has(p_kind) else Color(0.24, 0.62, 0.22)
		var fauna_v: Variant = p.get("fauna", {})
		var herds: int = 0
		for kind: String in LifeBoard.ANIMALS:
			herds += int((fauna_v as Dictionary).get(kind, 0)) if fauna_v is Dictionary else 0
		var sown: Array[Vector3] = PlanetWork.directions(p, "flora")
		_work.furnish(_planet_props_group, p, land_seed, leaf, taken, clampi(herds, 0, 9))
		if flora_total > sown.size():
			_planet_props_group.add_child(PlanetLand.forest(land_seed, mini(26, (flora_total - sown.size()) * 3), 6.48, leaf, taken + sown))
	_build_planet_turret_and_sync(p, p_kind)


func _build_initial_planet_visuals() -> void:
	var prep: Dictionary = _prepare_planet_visuals()
	if bool(prep["destroyed"]):
		return
	if not await _breath():
		return
	var p: Dictionary = prep["p"] as Dictionary
	var p_kind: String = str(prep["p_kind"])
	var land_seed: Vector3 = prep["land_seed"] as Vector3
	var to_land: Basis = prep["to_land"] as Basis
	var taken: Array[Vector3] = prep["taken"] as Array[Vector3]
	_build_planet_geysers(p, p_kind, land_seed, to_land, taken)
	if not await _breath():
		return
	var col_lvl: int = int(p.get("colony_level", 0))
	if col_lvl > 0:
		var shared: Dictionary = _make_colony_shared()
		for ci: int in range(col_lvl):
			_build_planet_colony_hub(ci, col_lvl, land_seed, to_land, taken, shared)
			if not await _breath():
				return
	_build_planet_monolith(p, land_seed, to_land, taken)
	if not await _breath():
		return
	var flora_v: Variant = p.get("flora", {})
	var flora: Dictionary = flora_v as Dictionary if flora_v is Dictionary else {}
	var flora_total: int = int(flora.get("small", 0)) + int(flora.get("medium", 0)) + int(flora.get("large", 0))
	if p_kind != "gas":
		var leaf: Color = (WORLD_COLORS[p_kind][3] as Color).lerp(Color(0.24, 0.62, 0.22), 0.7) if WORLD_COLORS.has(p_kind) else Color(0.24, 0.62, 0.22)
		var fauna_v: Variant = p.get("fauna", {})
		var herds: int = 0
		for kind: String in LifeBoard.ANIMALS:
			herds += int((fauna_v as Dictionary).get(kind, 0)) if fauna_v is Dictionary else 0
		var sown: Array[Vector3] = PlanetWork.directions(p, "flora")
		_work.furnish(_planet_props_group, p, land_seed, leaf, taken, clampi(herds, 0, 9))
		if not await _breath():
			return
		if flora_total > sown.size():
			_planet_props_group.add_child(PlanetLand.forest(land_seed, mini(26, (flora_total - sown.size()) * 3), 6.48, leaf, taken + sown))
			if not await _breath():
				return
	_build_planet_turret_and_sync(p, p_kind)


## From the world into the space of the planet's own ground.
func _to_land() -> Basis:
	return Basis.from_euler(PLANET_TILT * (PI / 180.0)).inverse()


## A tool works on the planet below: the change starts under the ship, and what it brings stays there.
## `kind` is one of PlanetWork.MOST, or empty if only the climate changes.
func _work_planet(p: Dictionary, glow: Color, kind: String = "", sort: int = 0) -> void:
	if _zoom_tier != ZoomTier.PLANET or _get_planet_kind(p) == "gas" or bool(p.get("destroyed", false)):
		_refresh_planet_visuals()
		return
	# A little below the ship on the screen, where it does not hide what happens.
	var at: Vector3 = (_to_land() * (_flight.up + _flight.beside_frame().z * 0.26)).normalized()
	if kind == "lake" or kind == "volcano":
		at = PlanetWork.free_spot(at, _planet_taken)
	elif not kind.is_empty():
		var busy: Array[Vector3] = _planet_taken.duplicate()
		busy.append_array(PlanetWork.directions(p, kind))
		at = PlanetLand.dry_spot(at, PlanetLand.seed_of(p), busy, 0.19, 0.04)
	if not kind.is_empty():
		PlanetWork.mark(p, kind, at, sort)
	_show_work(p, at, glow, kind)


## Lets the change begin at `at`, in the planet's own space. If something new stands there, it is marked already.
func _show_work(p: Dictionary, at: Vector3, glow: Color, kind: String) -> void:
	var there: Vector3 = _to_land().inverse() * at
	# Over the sea the seeds go to the nearest coast, and the ship takes them there.
	if there.angle_to(_flight.up) > 0.55:
		_flight.go(there)
	_work.start(p, at, glow, _active_planet_mesh.material_override, kind)
	_refresh_planet_visuals()
	if kind == "lake":
		_drop_comet(there)
	else:
		_spawn_vfx_burst(there * 6.7, glow, 3.4 if kind == "volcano" else 2.0, 0.7)
	if kind == "volcano":
		_shake = maxf(_shake, 0.5)


## An ice asteroid comes in from the side and strikes where the lake will be.
func _drop_comet(there: Vector3) -> void:
	var ice: MeshInstance3D = _make_hi_sphere(0.34, PartMeshFactory.make_solid_material(Color(0.70, 0.90, 1.0), 0.2, 0.0, Color(0.25, 0.55, 0.75)), 10, 6)
	_planet_orbit_group.get_parent().add_child(ice)
	var side: Vector3 = there.cross(Vector3.BACK if absf(there.z) < 0.9 else Vector3.UP).normalized()
	var start: Vector3 = there * 13.0 + side * 6.0
	var fall: Tween = ice.create_tween()
	fall.tween_method(func(t: float) -> void:
		ice.position = start.lerp(there * 6.4, t)
		_fire.sparkle(ice.position, UITheme.ACCENT_CYAN, 0.5, 2)
	, 0.0, 1.0, PlanetWork.FALL_SECONDS).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.tween_callback(func() -> void:
		_spawn_vfx_burst(there * 6.7, UITheme.ACCENT_CYAN, 4.5, 0.7)
		_shake = maxf(_shake, 0.6)
		AudioSynth.play_build()
		ice.queue_free())


func _planet_color_for_tscore(t_sc: int) -> Color:
	match t_sc:
		3:
			return Color(0.20, 0.80, 0.48)
		2:
			return Color(0.34, 0.72, 0.58)
		1:
			return Color(0.62, 0.66, 0.42)
		_:
			return Color(0.58, 0.38, 0.32)


func _set_zoom_tier(tier: int) -> void:
	if tier == ZoomTier.PLANET and _is_bulwark(_current_sys_idx):
		_set_status("Erst muss das Bollwerk fallen.")
		return
	if tier != ZoomTier.GALAXY:
		_end_core_fight()
	if tier != ZoomTier.SYSTEM:
		_end_bulwark_fight()
	if tier != _zoom_tier:
		_clear_fire()
		_work.stop()
		_beam.clear()
		if _zoom_tier == ZoomTier.PLANET:
			_reset_building_fades()
	_zoom_tier = tier
	_fire.size = 0.62 if tier == ZoomTier.PLANET else 1.0
	_galaxy_group.visible = (tier == ZoomTier.GALAXY)
	_system_group.visible = (tier == ZoomTier.SYSTEM)
	_planet_group.visible = (tier == ZoomTier.PLANET)
	_combat_group.visible = (tier != ZoomTier.GALAXY)
	if _eco_margin != null:
		_eco_margin.visible = (tier == ZoomTier.PLANET)
	if _eco_bar_panel != null:
		_eco_bar_panel.visible = (tier == ZoomTier.PLANET)
	for z_k: int in _zoom_orbs.keys():
		var zb: Button = _zoom_orbs[z_k] as Button
		if zb != null:
			UITheme.set_orb_active(zb, z_k == tier, UITheme.ACCENT_GREEN)
	if tier == ZoomTier.GALAXY:
		_ship_pos = (_systems[_current_sys_idx]["pos"] as Vector3) + Vector3(0.0, 2.5, 0.0)
	elif tier == ZoomTier.PLANET:
		_flight.arrive()
		_moon.visible = false
		_ship_pos = _flight.height()
	else:
		_ship_pos = Vector3(0.0, 2.5, 9.0)
	if tier != ZoomTier.PLANET and _ship != null:
		_moon.visible = false
		_ship.basis = Basis(Vector3.UP, PI).scaled(Vector3.ONE * 0.75)
	_apply_tier_tools()
	if tier == ZoomTier.SYSTEM and _is_bulwark(_current_sys_idx) and not _bulwark_fight:
		_start_bulwark_fight()
	call_deferred("_sync_hud_geometry")


## Every view offers only the tools that do something there; the others would just cover it.
func _tool_fits_view(tid: String) -> bool:
	if _zoom_tier == ZoomTier.PLANET:
		return true
	return (GALAXY_TOOLS if _zoom_tier == ZoomTier.GALAXY and not _core_fight else SYSTEM_TOOLS).has(tid)


func _category_fits_view(cat: String) -> bool:
	return SpaceCatalogScript.get_tools_by_category(cat).any(func(t: Dictionary) -> bool: return _tool_fits_view(str(t["id"])))


func _apply_tier_tools() -> void:
	for cat_id: String in _cat_orbs.keys():
		var orb: Button = _cat_orbs[cat_id] as Button
		if orb != null:
			orb.visible = _category_fits_view(cat_id)
	var cat: String = _active_tool_cat
	if not _tool_cat_waiting.is_empty() and _category_fits_view(_tool_cat_waiting):
		cat = _tool_cat_waiting
		_tool_cat_waiting = ""
	elif not _category_fits_view(cat):
		if _tool_cat_waiting.is_empty():
			_tool_cat_waiting = cat
		cat = "weapon" if not _enemies.is_empty() and _category_fits_view("weapon") else "explore"
	_apply_dock_shape()
	_select_tool_category(cat)


## Away from a planet there are few tools: one low row, so the view stays open.
func _dock_is_low() -> bool:
	return _zoom_tier != ZoomTier.PLANET and LayoutManager.viewport_size.x >= 860.0


func _apply_dock_shape() -> void:
	var short_land: bool = _is_short_landscape_vp()
	var low: bool = short_land or _dock_is_low()
	var upright: bool = _is_upright_phone()
	if _dock_main_box != null:
		_dock_main_box.vertical = not low
		_dock_main_box.add_theme_constant_override("separation", 10 if short_land else (6 if upright else 22))
	if _tab_row != null:
		var orb_d: float = _get_tab_orb_diameter()
		var cat_sep: int = 6 if short_land or upright else 8
		var tabs: int = 1
		for orb: Button in _cat_orbs.values():
			tabs += int(orb.visible)
		_tab_row.add_theme_constant_override("h_separation", cat_sep)
		_tab_row.custom_minimum_size = Vector2(float(tabs) * orb_d + float(tabs - 1) * float(cat_sep) + 2.0, 0.0) if low or upright else Vector2.ZERO
		_tab_row.size_flags_horizontal = Control.SIZE_FILL if low or upright else Control.SIZE_EXPAND_FILL
	if _tool_info_row != null:
		_tool_info_row.visible = not low
	if _tool_info_lbl != null:
		_tool_info_lbl.visible = not low
	if _tool_info_row != null and _dock_head != null:
		# Upright the description stands beside the small category orbs instead of above them.
		var home: Node = _dock_head if upright else _dock_main_box.get_parent()
		if _tool_info_row.get_parent() != home:
			_tool_info_row.reparent(home, false)
			home.move_child(_tool_info_row, 1 if upright else 0)
		_tool_info_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tool_info_row.mouse_filter = Control.MOUSE_FILTER_STOP if upright else Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not built:
		return
	_anim_time += delta
	if _visits.watching:
		_shake = GameFeel.shake(_cam, 0.0, delta)
		_visits.place_camera(_cam)
		_visits.tick(delta)
		return
	if _bond.fest_active():
		_shake = GameFeel.shake(_cam, 0.0, delta)
		_bond.fest_tick(delta, _cam)
		return
	_superpower_cd = maxf(0.0, _superpower_cd - delta)
	_auto_turret_timer = maxf(0.0, _auto_turret_timer - delta)
	_speed_boost_timer = maxf(0.0, _speed_boost_timer - delta)
	_ship_shield = minf(_ship_max_shield, _ship_shield + delta * 3.5)

	for tid: String in _tool_cooldowns.keys():
		_tool_cooldowns[tid] = maxf(0.0, float(_tool_cooldowns[tid]) - delta)

	# Ship movement & luminous warp-trail spheres
	var mv: Vector2 = TouchInput.move_vector
	var bon: Dictionary = GameState.get_consequence_passive_bonuses()
	var spd_mult: float = float(bon.get("speed_mult", 1.0)) * (1.75 if _speed_boost_timer > 0.0 else 1.0)
	var spd: float = ((20.0 if _zoom_tier == ZoomTier.GALAXY and not _core_fight else 11.5) + float(_drive_level) * 2.5) * spd_mult
	var is_moving: bool = mv.length() > 0.05
	var moved_from: Vector3 = _ship_pos
	if _zoom_tier == ZoomTier.PLANET:
		_flight.fly(mv, spd_mult * (0.92 + 0.08 * float(_drive_level)), delta)
		_ship_pos = _flight.height()
		is_moving = is_moving or _flight.is_flying_to()
	elif is_moving:
		var step: Vector3 = Vector3(mv.x, 0.0, mv.y).normalized() * spd * delta
		_ship_pos += step
		_ship.rotation.y = lerp_angle(_ship.rotation.y, atan2(step.x, step.z), delta * 8.0)
	_ship_vel = (_ship_pos - moved_from).limit_length(40.0 * delta) / maxf(delta, 0.0001)

	if _zoom_tier == ZoomTier.PLANET:
		if is_moving:
			AudioSynth.travel("hover", 0.3 + 0.7 * _flight.pace())
	elif is_moving:
		AudioSynth.travel("drive", 1.0 if _speed_boost_timer > 0.0 else 0.35 + 0.45 * minf(mv.length(), 1.0))

	_warp_trail_timer -= delta
	if is_moving and _warp_trail_timer <= 0.0:
		_warp_trail_timer = 0.045
		var fwd: Vector3 = _ship.basis.z.normalized()
		var trail_col: Color = UITheme.ACCENT_AMBER if _speed_boost_timer > 0.0 else UITheme.ACCENT_CYAN
		_spawn_warp_trail_puff(_ship_pos - fwd * 0.95, trail_col)

	_shake = GameFeel.shake(_cam, _shake, delta)

	# Passive spice production, market recovery, song check & climate drift
	_tick_economy_and_eco(delta)
	_tick_market(delta)
	_tick_song_check(delta)
	if not _is_combat_paused():
		_tick_random_events(delta)
	_tick_vfx(delta)
	_tick_warp_trail(delta)
	if _ship_drive_halo != null and is_instance_valid(_ship_drive_halo):
		var drive_pulse: float = 1.0 + sin(_anim_time * 4.2) * 0.07
		_ship_drive_halo.scale = Vector3(drive_pulse, 1.0, drive_pulse)
		_ship_drive_halo.rotation.y += delta * 1.4

	# On a low wide screen the tools fill the lower left corner, so the ship sits up and to the right.
	# Added on top of the shake, which starts from zero in every frame.
	_cam.fov = 58.0 if _zoom_tier == ZoomTier.PLANET else 75.0
	if _zoom_tier == ZoomTier.PLANET and LayoutManager.viewport_size.x > LayoutManager.viewport_size.y * 1.6:
		_cam.h_offset -= 4.4
	if _zoom_tier == ZoomTier.SYSTEM and LayoutManager.viewport_size.x > LayoutManager.viewport_size.y * 1.6:
		_cam.h_offset -= 4.6
		_cam.v_offset -= 0.4
	if _zoom_tier == ZoomTier.GALAXY:
		_ship.position = _ship_pos
		_cam.look_at_from_position(_ship_pos + (Vector3(0.0, 21.0, 15.0) if _core_fight else Vector3(0.0, 34.0, 20.0)), _ship_pos)
		_tick_galaxy_visuals(delta)
		_tick_core_guard(delta)
	elif _zoom_tier == ZoomTier.SYSTEM:
		var planets: Array = _systems[_current_sys_idx]["planets"]
		for pi: int in range(planets.size()):
			var p: Dictionary = planets[pi]
			p["orbit_ang"] = float(p["orbit_ang"]) + delta * 0.05
			var sn: Node3D = p.get("sys_node") as Node3D
			if sn != null and is_instance_valid(sn):
				sn.position = Vector3(cos(float(p["orbit_ang"])) * float(p["orbit_r"]), 0.0, sin(float(p["orbit_ang"])) * float(p["orbit_r"]))
				if _get_planet_kind(p) != "gas":
					sn.rotation.y += delta * 0.16
			var path: Node3D = p.get("sys_ring") as Node3D
			if path != null and is_instance_valid(path):
				path.rotation.y = -float(p["orbit_ang"])
		_tick_system_landmarks(delta, planets)
		_ship.position = _ship_pos
		_cam.look_at_from_position(_ship_pos + Vector3(0.0, 16.5, 14.5) * (1.3 if LayoutManager.is_portrait else 1.0), _ship_pos)
		_tick_combat(delta)
		if _bulwark_fight:
			_tick_bulwark_fight(delta)
	else:
		if _active_clouds_mesh != null and _active_clouds_mesh.visible:
			_active_clouds_mesh.rotation.y += delta * 0.07
		if _uber_turret_orbit != null and is_instance_valid(_uber_turret_orbit):
			_uber_turret_orbit.rotation.y += delta * 0.28
		for bi: int in range(_planet_beacons.size()):
			var binfo: Dictionary = _planet_beacons[bi]
			var bnode: Node3D = binfo.get("node") as Node3D
			if bnode != null and is_instance_valid(bnode):
				var phase: float = float(binfo.get("phase", 0.0))
				if bool(binfo.get("is_geyser", false)):
					var gx: float = 0.96 + 0.10 * sin(_anim_time * 3.1 + phase)
					var gy: float = 0.88 + 0.24 * sin(_anim_time * 2.6 + phase)
					bnode.scale = Vector3(gx, gy, gx)
					var gr_node: Node3D = binfo.get("ring") as Node3D
					if gr_node != null and is_instance_valid(gr_node):
						var grp: float = 0.94 + 0.12 * sin(_anim_time * 2.4 + phase)
						gr_node.scale = Vector3(grp, 1.0, grp)
				else:
					var pulse: float = 0.72 + 0.45 * sin(_anim_time * 3.8 + phase)
					bnode.scale = Vector3.ONE * pulse
					var snode: Node3D = binfo.get("shield") as Node3D
					if snode != null and is_instance_valid(snode):
						var spulse: float = 0.97 + 0.05 * sin(_anim_time * 2.4 + phase)
						snode.scale = Vector3.ONE * spulse
		_work.tick(delta)
		_flight.place_ship(_ship, _anim_time)
		_flight.watch(_beam.is_worth_a_look(), delta)
		_flight.place_camera(_cam, LayoutManager.is_portrait)
		var night: float = smoothstep(0.75, 0.0, _flight.up.dot(_sun_way))
		_moon.visible = night > 0.02
		_moon.light_energy = MOON_POWER * night
		_moon.basis = _cam.basis * Basis.from_euler(Vector3(-0.55, 0.45, 0.0))
		if _flight.draws(delta) and int(_get_current_planet().get("spice_stored", 0)) > 0 and _spice_cargo < _spice_cargo_cap:
			_harvest(_get_current_planet(), 1)
		_tick_combat(delta)

	# Jump range ring and glow thread updates
	if _jump_range_ring != null and _current_sys_idx >= 0 and _current_sys_idx < _systems.size():
		var jump_r: float = 18.0 + float(_drive_level) * 14.0
		if absf(jump_r - _jump_range_ring_r) > 0.01:
			_jump_range_ring_r = jump_r
			var jtm: TorusMesh = _jump_range_ring.mesh as TorusMesh
			if jtm != null:
				jtm.outer_radius = jump_r + 0.085
				jtm.inner_radius = maxf(0.1, jump_r - 0.085)
		_jump_range_ring.position = (_systems[_current_sys_idx]["pos"] as Vector3) + Vector3(0.0, 0.25, 0.0)
		var j_pulse: float = 1.0 + sin(_anim_time * 1.8) * 0.008
		_jump_range_ring.scale = Vector3(j_pulse, 1.0, j_pulse)
		_jump_range_ring.rotation.y += delta * 0.08
		_jump_range_ring.visible = (_zoom_tier == ZoomTier.GALAXY and not _core_fight)

	if _zoom_tier == ZoomTier.PLANET:
		_tick_beam(delta)
		_tick_building_fades(delta)

	_visits.tick(delta)
	_bond.tick(delta)
	_tick_signs(delta)
	_update_hud()


## The planet other peoples or the player call home, it carries its own name.
func _is_home_world(pi: int) -> bool:
	return pi == 0 and (_current_sys_idx == _home_sys_idx or (_visits != null and _visits.homes.has(_current_sys_idx)))


## A glowing trail behind the traders (nose towards +Z).
static func _make_exhaust() -> MeshInstance3D:
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.20
	cone.height = 2.4
	cone.radial_segments = 10
	cone.rings = 1
	cone.cap_bottom = false
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.76, 0.36, 0.55)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Exhaust"
	mi.mesh = cone
	mi.material_override = mat
	mi.rotation.x = -PI * 0.5
	mi.position.z = -1.9
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _open_trade() -> void:
	if _dip_dialog != null:
		TouchInput.set_gameplay_capture(false)
		_dip_dialog.open_with_state(_build_diplomacy_state(), "diplomacy")


func _tick_system_landmarks(delta: float, planets: Array) -> void:
	# Soft pulsing Solar Corona Fresnel plasma shells
	for ci: int in range(_corona_nodes.size()):
		var cn: Node3D = _corona_nodes[ci]
		if cn != null and is_instance_valid(cn):
			var p_amt: float = 1.0 + 0.045 * sin(_anim_time * (1.8 + float(ci) * 0.6) + float(ci) * 1.1)
			cn.scale = Vector3.ONE * p_amt

	# Rotating Space Station orbiting the home/allied planet
	if _space_station != null and is_instance_valid(_space_station) and planets.size() > 0:
		var host_idx: int = clampi(_station_planet_idx, 0, planets.size() - 1)
		var host_node: Node3D = (planets[host_idx] as Dictionary).get("sys_node") as Node3D
		if host_node != null and is_instance_valid(host_node):
			_station_orbit_ang += delta * 0.22
			_space_station.position = host_node.position + Vector3(cos(_station_orbit_ang) * _station_reach, 0.9, sin(_station_orbit_ang) * _station_reach)
			_space_station.rotation.y += delta * 0.65

	# Tumbling outer Asteroid Belt
	for ai: int in range(_asteroids.size()):
		var ast: Dictionary = _asteroids[ai]
		var anode: Node3D = ast.get("node") as Node3D
		if anode == null or not is_instance_valid(anode):
			continue
		var ang: float = float(ast["angle"]) + float(ast["orbit_speed"]) * delta
		ast["angle"] = ang
		var rad: float = float(ast["radius"])
		anode.position = Vector3(cos(ang) * rad, float(ast["y"]), sin(ang) * rad)
		var tumble: Vector3 = ast["tumble"] as Vector3
		anode.rotation += tumble * delta

	# Ambient Trade Shuttles (nose towards +Z) gracefully arcing between planets
	if planets.size() >= 2:
		for shi: int in range(_shuttles.size()):
			var sh: Dictionary = _shuttles[shi]
			var snode: Node3D = sh.get("node") as Node3D
			if snode == null or not is_instance_valid(snode):
				continue
			var t_val: float = float(sh["t"]) + float(sh["speed"]) * delta
			if t_val >= 1.0:
				t_val -= 1.0
				var old_to: int = int(sh["to_idx"])
				sh["from_idx"] = old_to
				sh["to_idx"] = (old_to + 1 + (shi % maxi(1, planets.size() - 1))) % planets.size()
			sh["t"] = t_val
			var f_idx: int = clampi(int(sh["from_idx"]), 0, planets.size() - 1)
			var t_idx: int = clampi(int(sh["to_idx"]), 0, planets.size() - 1)
			var fn: Node3D = (planets[f_idx] as Dictionary).get("sys_node") as Node3D
			var tn: Node3D = (planets[t_idx] as Dictionary).get("sys_node") as Node3D
			if fn != null and is_instance_valid(fn) and tn != null and is_instance_valid(tn):
				var p_a: Vector3 = fn.position
				var p_b: Vector3 = tn.position
				if f_idx == _station_planet_idx and _space_station != null and is_instance_valid(_space_station):
					p_a = _space_station.position
				var mid: Vector3 = (p_a + p_b) * 0.5 + Vector3(0.0, float(sh["arc_h"]), 0.0)
				var u: float = 1.0 - t_val
				var cur_p: Vector3 = u * u * p_a + 2.0 * u * t_val * mid + t_val * t_val * p_b
				var tang: Vector3 = 2.0 * u * (mid - p_a) + 2.0 * t_val * (p_b - mid)
				snode.position = cur_p
				if tang.length_squared() > 0.001:
					snode.look_at(cur_p + tang.normalized(), Vector3.UP, true)


## Flags at the planets of a system or at the stars around the ship.
func _tick_signs(delta: float) -> void:
	_signs.visible = _zoom_tier != ZoomTier.PLANET and not _core_fight and not (_dip_dialog != null and _dip_dialog.visible) and not (_finale_overlay != null and _finale_overlay.visible)
	if not _signs.visible:
		return
	if _zoom_tier == ZoomTier.SYSTEM:
		_flag_system()
	else:
		_flag_stars(delta)
	_signs.blockers = _hud_rects()
	var gear: float = 76.0
	_signs.blockers.append(Rect2(_signs.get_viewport_rect().size.x - gear, 0.0, gear, gear))
	var ship_at: Vector2 = _cam.unproject_position(_ship_pos)
	_signs.crowd = [Rect2(ship_at, Vector2.ZERO).grow(ship_at.distance_to(_cam.unproject_position(_ship_pos + _cam.global_basis.x * 1.3)))]
	if _combat_group.visible:
		for spot: Array in _aim.spots():
			_signs.crowd.append(Rect2(spot[1], Vector2.ZERO).grow(24.0))
	_signs.arrange(_cam, Vector3.ZERO, delta)


func _flag_system() -> void:
	var sys: Dictionary = _systems[_current_sys_idx]
	for pi: int in range((sys["planets"] as Array).size()):
		var p: Dictionary = sys["planets"][pi]
		var kind: String = _get_planet_kind(p)
		var one: PlaceSigns.Flag = _signs.flag("planet_%d" % pi)
		one.title = str(p["name"])
		one.note = str(WORLD_TITLES.get(kind, ""))
		one.note_tone = Color(0.72, 0.84, 0.88)
		one.icon = AssetLib.icon("planet", 24)
		one.tone = UITheme.ACCENT_RED if bool(sys["hostile"]) else UITheme.TEXT_MUTED
		one.part = 0.0
		if bool(p["destroyed"]):
			one.note = "Trümmer"
			one.icon = AssetLib.icon("close", 24)
		elif bool(p["colonized"]):
			one.icon = AssetLib.icon("city", 24)
			one.tone = UITheme.ACCENT_CYAN if _is_home_world(pi) else UITheme.ACCENT_GREEN
			one.note = "Heimat" if _is_home_world(pi) else "Kolonie"
			var stored: int = int(p["spice_stored"])
			if stored > 0:
				one.note = "%d Glimmersalz" % stored
				one.note_tone = UITheme.ACCENT_AMBER
				one.part = float(stored) / maxf(1.0, float(p["spice_cap"]))
				one.part_tone = UITheme.ACCENT_AMBER
		elif _is_home_world(pi):
			one.icon = AssetLib.icon("city", 24)
			one.tone = UITheme.ACCENT_AMBER
			one.note = str(_visits.homes[_current_sys_idx]["by"])
			one.note_tone = UITheme.ACCENT_AMBER
		one.spot = (p["sys_node"] as Node3D).global_position
		one.reach = float((p["sys_node"] as Node3D).get_meta("reach"))
		one.lean = Vector2.DOWN
		one.points = true
	if is_instance_valid(_space_station):
		var trade: PlaceSigns.Flag = _signs.flag("station")
		trade.title = "Handel"
		trade.icon = AssetLib.icon("gold", 24)
		trade.tone = UITheme.ACCENT_AMBER
		trade.spot = _space_station.global_position
		trade.reach = 1.0
		trade.points = true


## More than the nearest stars at once would only be noise. Homes of others always have a flag.
func _flag_stars(delta: float) -> void:
	_star_wait -= delta
	if _star_wait <= 0.0:
		_star_wait = 0.25
		var near: Array = []
		_flagged_stars = []
		for i: int in range(_systems.size()):
			if _visits.homes.has(i) or i == _home_sys_idx:
				_flagged_stars.append(i)
			else:
				near.append([(_systems[i]["pos"] as Vector3).distance_squared_to(_ship_pos), i])
		near.sort()
		for n: int in range(mini(STAR_TAGS, near.size())):
			_flagged_stars.append(int(near[n][1]))
	for i: int in _flagged_stars:
		var sys: Dictionary = _systems[i]
		var one: PlaceSigns.Flag = _signs.flag("star_%d" % i)
		one.title = str(sys["name"])
		one.icon = AssetLib.icon("star", 24)
		one.tone = UITheme.ACCENT_RED if bool(sys["hostile"]) else (UITheme.ACCENT_CYAN if i == _home_sys_idx else UITheme.TEXT_MUTED)
		one.note = "Heimat" if i == _home_sys_idx else ""
		one.points = i == _home_sys_idx
		one.note_tone = Color(0.72, 0.84, 0.88)
		if _visits.homes.has(i):
			one.title = str(_visits.homes[i]["name"])
			one.note = str(_visits.homes[i]["by"])
			one.note_tone = UITheme.ACCENT_AMBER
			one.tone = UITheme.ACCENT_AMBER
		one.chosen = i == _current_sys_idx
		one.spot = sys["pos"]
		one.reach = 1.8
		one.lean = Vector2.DOWN


func _tick_galaxy_visuals(delta: float) -> void:
	if _home_star_inner_ring != null and is_instance_valid(_home_star_inner_ring):
		_home_star_inner_ring.rotation.y += delta * 0.45
	if _home_star_outer_ring != null and is_instance_valid(_home_star_outer_ring):
		_home_star_outer_ring.rotation.y -= delta * 0.28
		var hs_p: float = 0.96 + 0.08 * sin(_anim_time * 2.1)
		_home_star_outer_ring.scale = Vector3(hs_p, 1.0, hs_p)
	for wh: Dictionary in _wormholes:
		var na: Node3D = wh.get("node_a") as Node3D
		var nb: Node3D = wh.get("node_b") as Node3D
		if na != null:
			na.rotation.y += delta * 1.4
		if nb != null:
			nb.rotation.y -= delta * 1.4

	for cp: Dictionary in _core_patrols:
		var ang: float = float(cp["angle"]) + float(cp["speed"]) * delta
		cp["angle"] = ang
		var rad: float = float(cp["radius"])
		var pn: Node3D = cp.get("node") as Node3D
		if pn != null:
			pn.position = Vector3(cos(ang) * rad, 1.2, sin(ang) * rad)
			pn.rotation.y = -ang + (PI if float(cp["speed"]) < 0.0 else 0.0)

	# Twinkling galaxy stars
	for ti: int in range(_galaxy_twinkle_stars.size()):
		var tw: Dictionary = _galaxy_twinkle_stars[ti]
		var tnode: Node3D = tw.get("node") as Node3D
		if tnode != null and is_instance_valid(tnode):
			var sc: float = 0.65 + 0.55 * sin(_anim_time * float(tw["speed"]) + float(tw["phase"]))
			tnode.scale = Vector3.ONE * maxf(0.25, sc)

	# Subtle breathing pulse on Iron Swarm Fortress Core
	var core_pulse: float = 0.90 + 0.16 * sin(_anim_time * 1.85)
	if _core_obsidian_mat != null:
		_core_obsidian_mat.set_shader_parameter("pulse_strength", core_pulse)
	if _core_halo_mat != null:
		_core_halo_mat.set_shader_parameter("intensity", 0.68 + 0.20 * (0.5 + 0.5 * sin(_anim_time * 1.55)))
	if _core_accretion_mat != null:
		_core_accretion_mat.set_shader_parameter("pulse_strength", 0.88 + 0.18 * sin(_anim_time * 2.1 + 0.6))
	if _core_accretion_disc != null and is_instance_valid(_core_accretion_disc):
		_core_accretion_disc.rotation.y -= delta * 0.22
	if _core_tilted_ring != null and is_instance_valid(_core_tilted_ring):
		_core_tilted_ring.rotation.y += delta * 0.18
	if _core_inner_ring_mat != null:
		_core_inner_ring_mat.albedo_color = Color(1.0, 0.40, 0.16, 0.34 + 0.16 * sin(_anim_time * 2.4))
	if _core_outer_ring_mat != null:
		_core_outer_ring_mat.albedo_color = Color(0.95, 0.20, 0.22, 0.24 + 0.14 * sin(_anim_time * 1.4 + 1.2))

	# Gentle pulse on allied starlane beams
	if _starlane_mat != null:
		var lane_a: float = 0.36 + 0.24 * sin(_anim_time * 2.4)
		_starlane_mat.albedo_color = Color(0.26, 0.95, 0.76, lane_a)
		_starlane_mat.emission_energy_multiplier = 1.2 + 0.65 * sin(_anim_time * 2.4)


func _tick_economy_and_eco(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_spice_tick_timer += delta
	if _spice_tick_timer >= SpaceRulesScript.SPICE_TICK_SEC:
		_spice_tick_timer = 0.0
		for sys: Dictionary in _systems:
			var planets: Array = sys["planets"]
			for p: Dictionary in planets:
				if bool(p.get("colonized", false)) and not bool(p.get("destroyed", false)):
					var prod: int = maxi(0, 1 + maxi(0, int(p.get("colony_level", 1))))
					var cap: int = maxi(0, int(p.get("spice_cap", 10)))
					var cur_stored: int = maxi(0, int(p.get("spice_stored", 0)))
					p["spice_stored"] = mini(cap, cur_stored + prod)

	_eco_drift_timer += delta
	if _eco_drift_timer >= 14.0:
		_eco_drift_timer = 0.0
		var cur_p: Dictionary = _get_current_planet()
		if not bool(cur_p.get("eco_stabilized", false)) and not bool(cur_p.get("destroyed", false)):
			var raw_temp: float = float(cur_p.get("temp", 0.0))
			var raw_atmo: float = float(cur_p.get("atmo", 0.0))
			if is_finite(raw_temp) and is_finite(raw_atmo):
				var raw_t: int = compute_t_score(raw_temp, raw_atmo)
				var fw_t: int = compute_foodweb_tier(cur_p)
				if raw_t > fw_t:
					cur_p["temp"] = clampf(raw_temp + (0.04 if raw_temp >= 0.0 else -0.04), -1.0, 1.0)
					_refresh_planet_visuals()


func _tick_random_events(delta: float) -> void:
	if _bulwark_fight or _core_fight or _is_combat_paused():
		return
	# Whoever is still learning to harvest and sell is left alone, for a few minutes at most.
	if _calm > 0.0 and _missions_done == 0 and str(_active_mission.get("title", "")) == "Erste Ernte":
		_calm -= delta
		return
	# One trouble at a time: The clock runs again once the last enemy is gone.
	if not _enemies.is_empty():
		return
	_event_timer -= delta
	if _event_timer > 0.0:
		return
	_event_timer = SpaceRulesScript.event_pause(str(_active_mission.get("type", "")) == "defend_colony")
	if _zoom_tier == ZoomTier.GALAXY:
		return

	var raid_count: int = SpaceRulesScript.raid_ships(_song_total())
	var roll: int = randi() % 3
	if roll == 0:
		# Pirate Raid
		_spawn_enemy_wave(raid_count, false)
		_set_status("ALARM: Piraten-Überfall im System! Verteidige dein Schiff & Kolonien!")
		AudioSynth.play_laser()
	elif roll == 1:
		# Eco-Disaster on current planet if colonized/terraformed
		var p: Dictionary = _get_current_planet()
		if not bool(p.get("bio_protected", false)) and not bool(p.get("eco_stabilized", false)) and compute_t_score(float(p["temp"]), float(p["atmo"])) >= 1:
			p["temp"] = clampf(float(p["temp"]) + 0.18, -1.0, 1.0)
			_refresh_planet_visuals()
			_set_status("ÖKO-KATASTROPHE auf %s! Stabilisiere das Klima oder nutze den Lebens-Schutz!" % str(p["name"]))
		else:
			_spawn_enemy_wave(raid_count, false)
			_set_status("Piraten-Späher gesichtet! Waffensysteme bereit.")
	else:
		# Iron Swarm Interceptor
		_spawn_enemy_wave(raid_count, true)
		_set_status("WARNUNG: Eisenschwarm-Abfangjäger aus dem Galaxiekern eingetroffen!")
		AudioSynth.play_laser()


func _spawn_enemy_wave(count: int, is_iron_swarm: bool, leader_hp_mult: float = 0.0, wave_key: String = "", wave_idx: int = -1) -> void:
	if _enemies.size() >= 8:
		return
	var threat_mult: float = SpaceRulesScript.threat(_song_total())
	var wave_pays: bool = true
	if not wave_key.is_empty() and wave_idx >= 0:
		wave_pays = wave_idx > int(_paid_waves.get(wave_key, -1))
	for i: int in range(count):
		var ang: float = randf_range(0.0, TAU)
		var dist: float = randf_range(10.0, 15.0)
		var e_node: Node3D = _make_enemy_ship_mesh(is_iron_swarm, i)
		e_node.position = _ship_pos + _ship_frame() * Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		if _zoom_tier == ZoomTier.PLANET:
			e_node.position = e_node.position.normalized() * _ship_pos.length()
			e_node.scale *= 0.62
		var guard_mult: float = SpaceRulesScript.CORE_HP if _core_fight else (SpaceRulesScript.BULWARK_HP if _bulwark_fight else 1.0)
		var is_leader: bool = leader_hp_mult > 0.0 and i == 0
		var max_hp: float = (95.0 if is_iron_swarm else 65.0) * GameState.get_difficulty_health_mult() * threat_mult * guard_mult
		var dmg_mult: float = threat_mult * (SpaceRulesScript.CORE_DMG if _core_fight else (SpaceRulesScript.BULWARK_DMG if _bulwark_fight else 1.0))
		var fire_mult: float = 1.0
		if is_leader:
			max_hp *= leader_hp_mult
			e_node.scale *= SpaceRulesScript.LEADER_SIZE_MULT
			dmg_mult *= SpaceRulesScript.LEADER_DMG_MULT
			fire_mult = SpaceRulesScript.LEADER_FIRE_CD_MULT
		_combat_group.add_child(e_node)
		_enemies.append({
			"node": e_node,
			"hp": max_hp,
			"max_hp": max_hp,
			"is_swarm": is_iron_swarm,
			"is_leader": is_leader,
			"dmg_mult": dmg_mult,
			"fire_mult": fire_mult,
			"fire_cd": randf_range(0.9, 1.8),
			"stasis": 0.0,
			"orbit_dir": 1.0 if (i % 2 == 0) else -1.0,
			"wave_pays": wave_pays,
			"wave_key": wave_key,
			"wave_idx": wave_idx,
		})


func _spawn_ally_wingmen(count: int, duration: float, mini_player: bool) -> void:
	for i: int in range(count):
		var a_node: Node3D = null
		if mini_player:
			a_node = PartMeshFactory.build_creature_actor(GameState.spaceship_dna)
			a_node.scale = Vector3.ONE * 0.42
		else:
			a_node = _make_fleet_ship("ally", i, 1.9)
		a_node.position = _ship_pos + _ship_frame() * Vector3(cos(float(i) * 2.1) * 3.0, 0.5, sin(float(i) * 2.1) * 3.0)
		_combat_group.add_child(a_node)
		_allies.append({
			"node": a_node,
			"life": duration,
			"fire_cd": 0.5,
			"angle": float(i) * (TAU / maxf(1.0, float(count))),
		})


func _clear_combat_entities() -> void:
	for e: Dictionary in _enemies:
		var en: Node3D = e.get("node") as Node3D
		if en != null:
			en.queue_free()
	_enemies.clear()
	if _aim != null:
		_aim.release()
	for a: Dictionary in _allies:
		var an: Node3D = a.get("node") as Node3D
		if an != null:
			an.queue_free()
	_allies.clear()
	_clear_fire()


## Shots and effects belong to one view; in another one they would hang in the wrong place.
func _clear_fire() -> void:
	_fire.clear()
	for v: Dictionary in _vfx:
		var vn: Node3D = v.get("node") as Node3D
		if is_instance_valid(vn):
			vn.queue_free()
	_vfx.clear()
	for pr: Dictionary in _projectiles:
		var pn: Node3D = pr.get("node") as Node3D
		if pn != null:
			pn.queue_free()
	_projectiles.clear()


func _spawn_projectile(from_pos: Vector3, dir: Vector3, from_player: bool, dmg: float, speed: float, col: Color, homing: bool = false, aoe: float = 0.0) -> void:
	var kind: String = SpaceFire.kind_of(homing, aoe, speed)
	var bolt: Node3D = _fire.make_shot(kind, col)
	bolt.position = from_pos
	_combat_group.add_child(bolt)
	_fire.fly(bolt, kind, dir, _ship_frame().y, col, 0.0)
	_fire.muzzle(from_pos, dir.normalized(), col)
	_projectiles.append({
		"node": bolt,
		"kind": kind,
		"vel": dir.normalized() * speed,
		"speed": speed,
		"from_player": from_player,
		"dmg": dmg,
		"life": 3.2,
		"homing": homing,
		"aoe": aoe,
		"color": col,
	})


func _spawn_vfx_burst(pos: Vector3, col: Color, max_scale: float = 3.2, dur: float = 0.55) -> void:
	if _zoom_tier == ZoomTier.PLANET:
		if pos.is_zero_approx():
			# Something for the whole planet: a shell that rises from the ground.
			_fire.ring(pos, col, PlanetFlight.GROUND * 1.02, PlanetFlight.GROUND * 1.32, maxf(0.8, dur))
			return
		max_scale *= 0.45
	_fire.ring(pos, col, 0.2, 0.5 * max_scale, dur)
	_fire.sparkle(pos, col, 0.35 * max_scale, clampi(int(max_scale * 3.0), 6, 26))


func _spawn_terraform_ring(col: Color, start_scale: float = 0.9, end_scale: float = 2.0, dur: float = 0.85) -> void:
	var rmat: StandardMaterial3D = StandardMaterial3D.new()
	rmat.albedo_color = Color(col.r, col.g, col.b, 0.82)
	rmat.emission = col
	rmat.emission_energy_multiplier = 2.2
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.outer_radius = 6.9
	tm.inner_radius = 6.5
	ring.mesh = tm
	ring.material_override = rmat
	var center_pos: Vector3 = Vector3.ZERO
	if _zoom_tier == ZoomTier.SYSTEM:
		var p: Dictionary = _get_current_planet()
		var sn: Node3D = p.get("sys_node") as Node3D
		if sn != null and is_instance_valid(sn):
			center_pos = sn.position
		start_scale *= 0.22
		end_scale *= 0.26
	var from_y: float = 2.2 if _zoom_tier == ZoomTier.PLANET else 0.8
	ring.basis = _ship_frame()
	ring.position = center_pos + ring.basis.y * from_y
	_vfx_group.add_child(ring)
	_vfx.append({
		"node": ring,
		"mat": rmat,
		"base_col": col,
		"t": 0.0,
		"dur": dur,
		"start_scale": start_scale,
		"max_scale": end_scale,
		"center": center_pos,
		"way": ring.basis.y,
		"start_y": from_y,
		"end_y": -1.8 if _zoom_tier == ZoomTier.PLANET else -0.4,
	})


func _spawn_warp_trail_puff(world_pos: Vector3, col: Color) -> void:
	if _vfx_group == null or _warp_trail.size() >= 20:
		return
	var pmat: StandardMaterial3D = StandardMaterial3D.new()
	pmat.albedo_color = Color(col.r, col.g, col.b, 0.72)
	pmat.emission = col
	pmat.emission_energy_multiplier = 1.9
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var puff_r: float = 0.42 if _zoom_tier == ZoomTier.GALAXY else 0.24
	var puff: MeshInstance3D = PartMeshFactory._sphere(puff_r, pmat)
	puff.position = world_pos
	_vfx_group.add_child(puff)
	_warp_trail.append({
		"node": puff,
		"mat": pmat,
		"base_col": col,
		"t": 0.0,
		"dur": 0.52,
	})


func _tick_warp_trail(delta: float) -> void:
	var keep: Array[Dictionary] = []
	for wt: Dictionary in _warp_trail:
		var t: float = float(wt["t"]) + delta
		var dur: float = float(wt["dur"])
		var wn: Node3D = wt.get("node") as Node3D
		if not is_finite(dur) or dur <= 0.0 or t >= dur or wn == null or not is_instance_valid(wn):
			if wn != null and is_instance_valid(wn):
				wn.queue_free()
			continue
		wt["t"] = t
		var prog: float = t / dur
		var inv: float = 1.0 - prog
		wn.scale = Vector3.ONE * maxf(0.08, inv * 1.15)
		var mat: StandardMaterial3D = wt.get("mat") as StandardMaterial3D
		if mat != null:
			var bc: Color = wt["base_col"] as Color
			mat.albedo_color = Color(bc.r, bc.g, bc.b, 0.72 * inv * inv)
		keep.append(wt)
	_warp_trail = keep


func _spawn_world_float(world_pos: Vector3, text: String, col: Color = Color(1.0, 0.94, 0.45), font_size: int = 18) -> void:
	if _hud_canvas == null or _cam == null or not is_inside_tree():
		return
	var spos: Vector2 = GloopHUD.project_to_screen(_cam, world_pos)
	GloopHUD.spawn_floating_text(_hud_canvas, spos, text, col, font_size)


func _tick_vfx(delta: float) -> void:
	_fire.tick(delta)
	var keep: Array[Dictionary] = []
	for v: Dictionary in _vfx:
		var t: float = float(v["t"]) + delta
		var dur: float = float(v["dur"])
		var vn: Node3D = v.get("node") as Node3D
		if not is_finite(dur) or dur <= 0.0 or t >= dur or vn == null or not is_instance_valid(vn):
			if vn != null and is_instance_valid(vn):
				vn.queue_free()
			continue
		v["t"] = t
		var prog: float = t / dur
		var sc_r: float = lerpf(float(v.get("start_scale", 0.9)), float(v["max_scale"]), prog)
		vn.scale = Vector3(sc_r, 1.0, sc_r)
		vn.position = (v["center"] as Vector3) + (v["way"] as Vector3) * lerpf(float(v["start_y"]), float(v["end_y"]), prog)
		var rmat: StandardMaterial3D = v.get("mat") as StandardMaterial3D
		if rmat != null:
			var bc: Color = v["base_col"] as Color
			rmat.albedo_color = Color(bc.r, bc.g, bc.b, 0.85 * (1.0 - prog))
		keep.append(v)
	_vfx = keep


func _is_combat_paused() -> bool:
	if _dip_dialog != null and _dip_dialog.visible:
		return true
	if _bond != null and _bond.is_open():
		return true
	if _finale_overlay != null and _finale_overlay.visible:
		return true
	var p: Node = get_parent()
	if p != null and "_pause_backdrop" in p:
		var pb: Variant = p.get("_pause_backdrop")
		if pb is CanvasItem and (pb as CanvasItem).visible:
			return true
	if get_tree() != null and get_tree().paused:
		return true
	return not TouchInput.is_gameplay_capture_enabled()


func _tick_combat(delta: float) -> void:
	if _is_combat_paused():
		return
	_aim.tick(delta)
	# Auto-turret & Planetary Uber-Turret firing
	var cur_p: Dictionary = _get_current_planet()
	var has_auto: bool = (_auto_turret_timer > 0.0) or (bool(cur_p.get("uber_turret", false)) and _zoom_tier == ZoomTier.PLANET)
	if has_auto and not _enemies.is_empty():
		var auto_cd: float = float(_tool_cooldowns.get("_auto_fire", 0.0))
		if auto_cd <= 0.0:
			_tool_cooldowns["_auto_fire"] = 0.65
			var tn: Node3D = _nearest_enemy(_ship_pos)
			if tn != null:
				_spawn_projectile(_ship_pos, tn.position - _ship_pos, true, 22.0 * _weapon_mult(), 26.0, UITheme.ACCENT_CYAN, false, 0.0)

	# Allies AI
	var keep_allies: Array[Dictionary] = []
	for a: Dictionary in _allies:
		var life: float = float(a["life"]) - delta
		var an: Node3D = a.get("node") as Node3D
		if life <= 0.0 or an == null:
			if an != null:
				an.queue_free()
			continue
		a["life"] = life
		var ang: float = float(a["angle"]) + delta * 1.9
		a["angle"] = ang
		an.position = _ship_pos + _ship_frame() * Vector3(cos(ang) * 3.4, 0.6, sin(ang) * 3.4)
		an.basis = (_ship_frame() * Basis(Vector3.UP, -ang)).scaled_local(an.scale)
		var fcd: float = float(a["fire_cd"]) - delta
		if fcd <= 0.0 and not _enemies.is_empty():
			fcd = 0.8
			var en: Node3D = _nearest_enemy(an.position)
			if en != null:
				_spawn_projectile(an.position, en.position - an.position, true, SpaceRulesScript.WINGMAN_DMG, 26.0, UITheme.ACCENT_AMBER)
		a["fire_cd"] = fcd
		keep_allies.append(a)
	_allies = keep_allies

	# Enemies AI
	var keep_enemies: Array[Dictionary] = []
	for e: Dictionary in _enemies:
		var en: Node3D = e.get("node") as Node3D
		if en == null or float(e["hp"]) <= 0.0:
			if en != null:
				_fire.blast(en.position, Color(0.78, 0.12, 0.14) if bool(e["is_swarm"]) else Color(0.95, 0.55, 0.20))
				en.queue_free()
			var pays: bool = bool(e.get("wave_pays", true))
			var wk: String = str(e.get("wave_key", ""))
			var wi: int = int(e.get("wave_idx", -1))
			if pays and not wk.is_empty() and wi >= 0:
				_paid_waves[wk] = maxi(int(_paid_waves.get(wk, -1)), wi)
			_on_enemy_destroyed(bool(e.get("is_swarm", false)), en.position if en != null else _ship_pos, pays)
			continue
		GameFeel.update_hp_bar(en, float(e["hp"]) / maxf(1.0, float(e["max_hp"])), 1.3, 1.8)
		var stasis: float = maxf(0.0, float(e.get("stasis", 0.0)) - delta)
		e["stasis"] = stasis
		if stasis <= 0.0:
			var to_ship: Vector3 = _ship_pos - en.position
			var dist: float = to_ship.length()
			var move_dir: Vector3 = to_ship.normalized()
			if dist < 6.5:
				move_dir = -_ship_frame().y.cross(move_dir) * float(e["orbit_dir"])
			en.position += move_dir * (6.2 if bool(e["is_swarm"]) else 5.2) * delta
			# Around a planet everybody keeps to the height of the ship.
			if _zoom_tier == ZoomTier.PLANET:
				en.position = en.position.normalized() * _ship_pos.length()
			var seen: Vector3 = _ship_frame().inverse() * to_ship
			en.basis = (_ship_frame() * Basis(Vector3.UP, atan2(seen.x, seen.z))).scaled_local(en.scale)

			var fcd: float = float(e["fire_cd"]) - delta
			if fcd <= 0.0 and dist < (9.0 if _zoom_tier == ZoomTier.PLANET else 24.0):
				fcd = (1.65 if bool(e["is_swarm"]) else 2.2) * float(e.get("fire_mult", 1.0))
				var dmg: float = (14.0 if bool(e["is_swarm"]) else 9.0) * GameState.get_difficulty_damage_mult() * float(e.get("dmg_mult", 1.0))
				if _zoom_tier == ZoomTier.PLANET and bool(cur_p.get("bio_protected", false)):
					dmg *= 0.5
				var lead: float = 1.0 if bool(e.get("is_leader", false)) else randf_range(SpaceRulesScript.AIM_LEAD_MIN, SpaceRulesScript.AIM_LEAD_MAX)
				var lead_off: Vector3 = (_ship_vel * (dist / SpaceRulesScript.ENEMY_SHOT_SPEED) * lead).limit_length(dist * 0.6)
				var aim: Vector3 = to_ship + lead_off
				if aim.length_squared() < 0.0001:
					aim = Vector3.FORWARD
				_spawn_projectile(en.position, aim, false, dmg, SpaceRulesScript.ENEMY_SHOT_SPEED, Color(1.0, 0.20, 0.13))
			e["fire_cd"] = fcd
		keep_enemies.append(e)
	_enemies = keep_enemies

	# Projectiles update & collision
	var keep_proj: Array[Dictionary] = []
	for pr: Dictionary in _projectiles:
		var life: float = float(pr["life"]) - delta
		var pn: Node3D = pr.get("node") as Node3D
		if life <= 0.0 or pn == null:
			if pn != null:
				pn.queue_free()
			continue
		pr["life"] = life

		if bool(pr["homing"]) and bool(pr["from_player"]) and not _enemies.is_empty():
			var tn: Node3D = _wanted_enemy(pn.position)
			if tn != null:
				var desired: Vector3 = (tn.position - pn.position).normalized() * float(pr["speed"])
				pr["vel"] = (pr["vel"] as Vector3).lerp(desired, delta * 5.0)

		var moved: Array = SpaceFire.step(pn.position, pr["vel"], delta, _zoom_tier == ZoomTier.PLANET)
		pn.position = moved[0]
		pr["vel"] = moved[1]
		_fire.fly(pn, pr["kind"], moved[1], pn.position.normalized() if _zoom_tier == ZoomTier.PLANET else Vector3.UP, pr["color"], _anim_time)
		var hit: bool = false

		if bool(pr["from_player"]):
			for e: Dictionary in _enemies:
				var en: Node3D = e.get("node") as Node3D
				if en != null and pn.position.distance_to(en.position) < 1.8:
					var aoe: float = float(pr["aoe"])
					if aoe > 0.0:
						_spawn_vfx_burst(pn.position, pr["color"] as Color, 8.0, 0.7)
						_fire.hit(pn.position, (pr["vel"] as Vector3).normalized(), pr["color"])
						for e2: Dictionary in _enemies:
							var en2: Node3D = e2.get("node") as Node3D
							if en2 != null and pn.position.distance_to(en2.position) <= aoe:
								e2["hp"] = float(e2["hp"]) - float(pr["dmg"])
					else:
						e["hp"] = float(e["hp"]) - float(pr["dmg"])
						_fire.hit(pn.position, (pr["vel"] as Vector3).normalized(), pr["color"])
					hit = true
					break
		else:
			if pn.position.distance_to(_ship_pos) < 1.5:
				if _ship_shield > 0.0:
					_fire.shield(_ship, pn.position, UITheme.ACCENT_CYAN)
				_fire.hit(pn.position, (pr["vel"] as Vector3).normalized(), UITheme.ACCENT_RED)
				_damage_player(float(pr["dmg"]))
				hit = true

		if hit:
			pn.queue_free()
		else:
			keep_proj.append(pr)
	# The last hit may have changed the view, and with it all shots are gone.
	_projectiles = keep_proj.filter(func(p: Dictionary) -> bool: return not (p["node"] as Node).is_queued_for_deletion())


func _damage_player(dmg: float) -> void:
	if not is_finite(dmg) or dmg <= 0.0:
		return
	var safe_dmg: float = dmg
	if _ship_shield > 0.0:
		var absorbed: float = minf(_ship_shield, safe_dmg)
		_ship_shield = maxf(0.0, _ship_shield - absorbed)
		safe_dmg -= absorbed
	_shake = maxf(_shake, 0.18 if safe_dmg <= 0.0 else 0.32)
	if safe_dmg > 0.0:
		GameFeel.sound(["play_hurt", "play_bite"])
		_ship_hp = maxf(0.0, _ship_hp - safe_dmg)
	if _ship_hp <= 0.0:
		GameFeel.sound(["play_player_down", "play_splash"])
		if _dip_dialog != null and _dip_dialog.visible:
			if _dip_dialog.has_method("_on_close"):
				_dip_dialog.call("_on_close")
			else:
				_dip_dialog.visible = false
		_end_bulwark_fight()
		_end_core_fight()
		# Emergency warp back to homeworld with hull restored
		_ship_hp = _ship_max_hp * 0.75
		_ship_shield = _ship_max_shield
		_current_sys_idx = _home_sys_idx
		_current_planet_idx = 0
		_rebuild_system_view()
		_refresh_planet_visuals()
		_set_zoom_tier(ZoomTier.SYSTEM)
		_set_status("Schiff schwer beschädigt! Notfall-Warp zurück ins Heimatsystem.")


func _on_enemy_destroyed(is_swarm: bool, at: Vector3, pays: bool = true) -> void:
	AudioSynth.play_dna()
	_shake = maxf(_shake, 0.2)
	GameFeel.hit_stop(self, 0.07)
	if not pays:
		_set_status("Feind zerstört!")
		return
	_enemies_defeated += 1
	var reward_sb: int = SpaceRulesScript.SWARM_REWARD_SB if is_swarm else SpaceRulesScript.PIRATE_REWARD_SB
	var reward_xp: int = SpaceRulesScript.XP_SWARM_SHIP if is_swarm else SpaceRulesScript.XP_PIRATE
	GameState.add_sporebucks(reward_sb)
	_award_xp(reward_xp)
	_award_badge("Raumjäger", _enemies_defeated)
	_advance_mission("defend_colony", 1)
	_spawn_world_float(at + _ship_frame().y * 1.2, "+%d Lumen" % reward_sb, UITheme.ACCENT_AMBER, 18)
	_set_status("Feind zerstört! +%d LM & +%d XP" % [reward_sb, reward_xp])


func _on_world_tap(screen_pos: Vector2) -> void:
	if _dip_dialog != null and _dip_dialog.visible:
		return
	if _finale_overlay != null and _finale_overlay.visible:
		return
	if _core_fight:
		_aim.tap(screen_pos)
		return

	if _visits.tap(screen_pos) or _bond.tap(screen_pos) or _aim.tap(screen_pos):
		return
	var flag: int = _signs.hit(screen_pos)
	if flag >= 0:
		_follow_flag(_signs.flags[flag].key)
		return

	var origin: Vector3 = _cam.project_ray_origin(screen_pos)
	var dir: Vector3 = _cam.project_ray_normal(screen_pos)

	if _zoom_tier == ZoomTier.GALAXY:
		# First check wormholes
		for wh: Dictionary in _wormholes:
			for end_key: Array in [["pos_a", "sys_b"], ["pos_b", "sys_a"]]:
				var wp: Vector3 = wh[end_key[0]] as Vector3
				var v_w: Vector3 = wp - origin
				var d_w: float = wp.distance_to(origin + dir * maxf(0.0, v_w.dot(dir)))
				if d_w < 2.6:
					_try_use_wormhole(wh, int(wh[end_key[1]]))
					return

		# Check star systems
		var best_i: int = -1
		var best_d: float = 3.2
		for i: int in range(_systems.size()):
			var sp: Vector3 = _systems[i]["pos"] as Vector3
			var v: Vector3 = sp - origin
			var d: float = sp.distance_to(origin + dir * maxf(0.0, v.dot(dir)))
			if d < best_d:
				best_d = d
				best_i = i
		if best_i >= 0:
			_try_jump(best_i)
	elif _zoom_tier == ZoomTier.PLANET:
		if _point_at_herd(screen_pos):
			return
		var way: Vector3 = PlanetFlight.touched(_cam, screen_pos)
		_beam.wants_beast = false
		if way != Vector3.ZERO:
			_flight.go(way)
			_spawn_vfx_burst(way * 6.7, UITheme.ACCENT_CYAN, 0.7, 0.35)
	elif _zoom_tier == ZoomTier.SYSTEM:
		if is_instance_valid(_space_station):
			var to_st: Vector3 = _space_station.position - origin
			if _space_station.position.distance_to(origin + dir * maxf(0.0, to_st.dot(dir))) < 1.5:
				AudioSynth.play_click()
				_open_trade()
				return
		# Tap a planet to zoom into it
		var planets: Array = _systems[_current_sys_idx]["planets"]
		for pi: int in range(planets.size()):
			var p: Dictionary = planets[pi]
			var sn: Node3D = p.get("sys_node") as Node3D
			if sn != null:
				var vp: Vector3 = sn.position - origin
				var dp: float = sn.position.distance_to(origin + dir * maxf(0.0, vp.dot(dir)))
				if dp < 2.9:
					_enter_planet(pi)
					return


func _follow_flag(key: String) -> void:
	if key == "station":
		AudioSynth.play_click()
		_open_trade()
	elif key.begins_with("planet_"):
		_enter_planet(int(key.trim_prefix("planet_")))
	else:
		_try_jump(int(key.trim_prefix("star_")))


func _enter_planet(pi: int) -> void:
	if _is_bulwark(_current_sys_idx):
		_set_status("Erst muss das Bollwerk fallen.")
		return
	_beam.clear()
	_current_planet_idx = pi
	_refresh_planet_visuals()
	_set_zoom_tier(ZoomTier.PLANET)
	AudioSynth.play_click()


func _try_jump(idx: int) -> void:
	var rank_info: Dictionary = SpaceCatalogScript.get_rank_for_xp(_captain_xp)
	var max_jump: float = 20.0 + float(_drive_level) * 14.0 + float(rank_info.get("drive_bonus", 0.0))
	if (_systems[idx]["pos"] as Vector3).distance_to(_systems[_current_sys_idx]["pos"] as Vector3) <= max_jump:
		_jump_to_system(idx)
	else:
		_set_status("Zu weit (Max %.0f LJ)! Verbessere Antrieb oder Kapitäns-Rang." % max_jump)


func _jump_to_system(target_idx: int) -> void:
	_end_bulwark_fight()
	_current_sys_idx = target_idx
	_current_planet_idx = 0
	var is_new_sys: bool = not _systems_visited.has(target_idx)
	if is_new_sys:
		_systems_visited[target_idx] = true
		SharedWorldManager.report_encounter(str(_systems[target_idx].get("player_id", "")), "visited")
		_award_xp(SpaceRulesScript.XP_VISIT_SYSTEM)
		_award_badge("Entdecker", _systems_visited.size())
		_advance_mission("visit_systems", 1)
	_rebuild_system_view()
	_refresh_planet_visuals()
	_set_zoom_tier(ZoomTier.SYSTEM)
	AudioSynth.play_warp()
	if not _bulwark_fight:
		_set_status("Willkommen in %s (%s)" % [str(_systems[target_idx]["name"]), str(_systems[target_idx]["owner"])])
	if is_new_sys:
		_check_song()


func _try_use_wormhole(wh: Dictionary, dest_sys_idx: int) -> void:
	if not _wormhole_unlocked:
		_set_status("Wurmloch gesperrt! Aktiviere den Wurmloch-Schlüssel unter 'Erkund.'.")
		return
	_wormholes_used += 1
	var wh_key: String = str(int(wh.get("id", -1)))
	if not bool(_wormholes_paid.get(wh_key, false)):
		_wormholes_paid[wh_key] = true
		_award_xp(SpaceRulesScript.XP_WORMHOLE)
	_award_badge("Wurmloch-Springer", _wormholes_used)
	_jump_to_system(dest_sys_idx)
	if not _bulwark_fight:
		_set_status("%s durchquert! Sprung nach %s!" % [str(wh["name"]), str(_systems[dest_sys_idx]["name"])])


func _on_pinch(d: float) -> void:
	if d > 0.35 and _zoom_tier > ZoomTier.PLANET:
		_set_zoom_tier(_zoom_tier - 1)
	elif d < -0.35 and _zoom_tier < ZoomTier.GALAXY:
		_set_zoom_tier(_zoom_tier + 1)


func _get_current_planet() -> Dictionary:
	var planets: Array = _systems[_current_sys_idx]["planets"]
	if _current_planet_idx >= planets.size():
		_current_planet_idx = 0
	return planets[_current_planet_idx]


func _use_tool(tool_id: String) -> void:
	var info: Dictionary = SpaceCatalogScript.get_tool(tool_id)
	if info.is_empty():
		return

	var cd_rem: float = float(_tool_cooldowns.get(tool_id, 0.0))
	if not is_finite(cd_rem):
		cd_rem = 0.0
		_tool_cooldowns[tool_id] = 0.0
	if cd_rem > 0.05:
		_set_status("%s lädt noch (%.1fs)." % [str(info["name"]), cd_rem])
		return

	var cur_rank: int = int(SpaceCatalogScript.get_rank_for_xp(_captain_xp).get("rank", 1))
	var min_rank: int = int(info.get("min_rank", 1))
	if tool_id == "staff_of_life" and _staff_charges <= 0 and cur_rank < min_rank:
		_set_status("Urfunke: Erreiche den Galaxiekern oder Rang %d!" % min_rank)
		return
	if cur_rank < min_rank and tool_id != "staff_of_life":
		_set_status("%s benötigt Kapitäns-Rang %d (aktuell Rang %d)." % [str(info["name"]), min_rank, cur_rank])
		return

	if _is_bulwark(_current_sys_idx) and (not SYSTEM_TOOLS.has(tool_id) or tool_id == "happy_ray" or tool_id == "embassy" or tool_id == "cash_converter"):
		_set_status("Erst muss das Bollwerk fallen.")
		return

	var cost: int = _tool_cost(info)
	if cost > 0 and GameState.sporebucks < cost:
		_set_status("Nicht genug Lumen (%d benötigt)." % cost)
		return

	var sys: Dictionary = _systems[_current_sys_idx]
	var p: Dictionary = _get_current_planet()
	var bon: Dictionary = GameState.get_consequence_passive_bonuses()
	var w_mult: float = _weapon_mult()

	var spent: bool = false
	var old_raw_t: int = compute_t_score(float(p["temp"]), float(p["atmo"]))
	var old_stab_t: int = compute_stabilized_t_score(p)
	var float_anchor: Vector3 = _ship_pos + _ship_frame().y * (0.9 if _zoom_tier == ZoomTier.PLANET else 1.8)
	match tool_id:
		# --- TERRAFORMING ---
		"heater", "cooler", "atmo_gen", "atmo_drain", "cloud_vacuum", "ice_asteroid", "volcano":
			if bool(p.get("destroyed", false)):
				_set_status("Dieser Planet ist zerstört.")
			else:
				var prev_t: float = float(p["temp"])
				var prev_a: float = float(p["atmo"])
				_shift_climate(p, info)
				if is_equal_approx(float(p["temp"]), prev_t) and is_equal_approx(float(p["atmo"]), prev_a):
					_set_status("Weiter lässt sich das Klima in diese Richtung nicht ändern.")
				else:
					var work_col: Color = UITheme.ACCENT_AMBER
					var work_mark: String = ""
					var work_msg: String = "Wärmer"
					match tool_id:
						"cooler":
							work_col = UITheme.ACCENT_CYAN
							work_msg = "Kühler"
						"atmo_gen":
							work_col = UITheme.ACCENT_GREEN
							work_msg = "Dichtere Luft"
						"atmo_drain":
							work_col = UITheme.ACCENT_PURPLE
							work_msg = "Dünnere Luft"
						"cloud_vacuum":
							work_col = Color(0.76, 0.90, 1.0)
							work_msg = "Wolken abgesaugt"
						"ice_asteroid":
							work_col = UITheme.ACCENT_CYAN
							work_mark = "lake"
							work_msg = "Eis-Asteroid eingeschlagen"
						"volcano":
							work_col = UITheme.ACCENT_RED
							work_mark = "volcano"
							work_msg = "Vulkan ausgebrochen"
					if work_mark.is_empty():
						_work_planet(p, work_col)
					else:
						_work_planet(p, work_col, work_mark)
					AudioSynth.play_build()
					_set_status("%s: Das Klima trägt Leben der Stufe %d." % [work_msg, compute_t_score(float(p["temp"]), float(p["atmo"]))])
					spent = true
		"eco_seed":
			if bool(p.get("destroyed", false)):
				_set_status("Dieser Planet ist zerstört.")
			else:
				var next: Array = LifeBoard.next_slot(p, old_raw_t)
				if _fill_next_eco_slot(p):
					_sow(p, next)
					_award_xp(SpaceRulesScript.XP_PLANT_SLOT)
					AudioSynth.play_evolve()
					spent = true
				else:
					_set_status("%s ist voller Leben, mehr trägt das Klima nicht (Stufe %d)." % [str(p["name"]), compute_t_score(float(p["temp"]), float(p["atmo"]))])
		"staff_of_life":
			if bool(p.get("destroyed", false)):
				_set_status("Dieser Planet ist zerstört.")
			elif compute_stabilized_t_score(p) >= 3 and bool(p.get("eco_stabilized", false)):
				_set_status("%s ist schon ein Paradies (Leben Stufe 3)." % str(p["name"]))
			else:
				p["temp"] = 0.0
				p["atmo"] = 0.0
				p["flora"] = {"small": 3, "medium": 3, "large": 3}
				p["fauna"] = {"herbivore_1": 3, "herbivore_2": 3, "carnivore": 3}
				p["eco_stabilized"] = true
				if _staff_charges > 0:
					_staff_charges -= 1
				_work_planet(p, UITheme.ACCENT_GREEN)
				_spawn_terraform_ring(UITheme.ACCENT_GREEN, 0.85, 2.15, 1.05)
				_award_xp(120)
				_award_badge("Terraformer", 3)
				AudioSynth.play_superpower()
				_set_status("Der Urfunke macht %s auf einen Schlag zum Paradies!" % str(p["name"]))
				spent = true

		# --- WAFFEN / WEAPONS ---
		"pulse_laser":
			_fire_pulse()
			spent = true
		"mega_laser":
			_fire_player_weapon(78.0 * w_mult, 34.0, UITheme.ACCENT_AMBER, false, 0.0)
			AudioSynth.play_laser()
			spent = true
		"proton_missile":
			_fire_player_weapon(95.0 * w_mult, 22.0, UITheme.ACCENT_GREEN, true, 0.0)
			AudioSynth.play_laser()
			spent = true
		"antimatter_bomb":
			_fire_player_weapon(150.0 * w_mult, 18.0, Color(0.95, 0.35, 1.0), true, 12.0)
			AudioSynth.play_superpower()
			spent = true
		"auto_turret":
			_auto_turret_timer = 20.0
			AudioSynth.play_build()
			_set_status("Auto-Geschütz für 20s aktiviert!")
			spent = true
		"energy_shield":
			if _ship_shield >= _ship_max_shield - 0.01:
				_set_status("Energieschild ist schon voll.")
			else:
				_ship_shield = _ship_max_shield
				_spawn_vfx_burst(_ship_pos, UITheme.ACCENT_CYAN, 3.0, 0.45)
				AudioSynth.play_evolve()
				_set_status("Energieschild auf 100% aufgeladen!")
				spent = true
		"repair_nanites":
			if _ship_hp >= _ship_max_hp - 0.01:
				_set_status("Schiffshülle ist schon heil.")
			else:
				_ship_hp = minf(_ship_max_hp, _ship_hp + 80.0)
				_spawn_vfx_burst(_ship_pos, UITheme.ACCENT_GREEN, 2.8, 0.45)
				AudioSynth.play_evolve()
				_set_status("Reparatur-Naniten: Schiffshülle +80 HP!")
				spent = true
		"planet_buster":
			if not _core_reached:
				_set_status("Der Planeten-Sprenger schläft, bis das Erste Leuchten brennt.")
			elif _current_sys_idx == _home_sys_idx:
				_set_status("Heimatsystem kann nicht gesprengt werden!")
			elif bool(p.get("destroyed", false)):
				_set_status("Dieser Planet ist schon zerstört.")
			else:
				p["destroyed"] = true
				p["colonized"] = false
				p["colony_level"] = 0
				var seen_pb: Dictionary = {}
				for s: Dictionary in _systems:
					var own_pb: String = str(s.get("owner", ""))
					if own_pb != GameState.species_name and own_pb != "Unbesiedelt" and own_pb != "Eisenschwarm" and not seen_pb.has(own_pb):
						seen_pb[own_pb] = true
						_apply_relation_delta(s, -35)
				_clear_combat_entities()
				_refresh_planet_visuals()
				_refresh_colony_tool_cost()
				_spawn_vfx_burst(Vector3.ZERO, UITheme.ACCENT_RED, 12.0, 1.1)
				AudioSynth.play_superpower()
				_set_status("PLANETEN-SPRENGER! %s zerstört! Galaxie-Beziehungen -35!" % str(p["name"]))
				spent = true

		# --- KOLONIE / COLONY ---
		"colony_pack":
			var max_cap: int = 1 + compute_stabilized_t_score(p)
			var cur_lvl: int = int(p.get("colony_level", 0))
			if _is_bulwark(_current_sys_idx):
				_set_status("Erst muss das Bollwerk fallen.")
			elif _is_foreign_sys(_current_sys_idx):
				_set_status("Hier wohnt schon ein Volk.")
			elif bool(p.get("destroyed", false)):
				_set_status("Zerstörter Planet kann nicht kolonisiert werden.")
			elif cur_lvl >= max_cap:
				_set_status("Mehr als %d von %d Kolonien trägt dieser Planet nicht. Mit mehr Leben passen mehr darauf." % [cur_lvl, max_cap])
			else:
				var was_colonized: bool = bool(p.get("colonized", false))
				var outer_before: int = _count_outer_colonies()
				p["colonized"] = true
				p["colony_level"] = cur_lvl + 1
				sys["owner"] = GameState.species_name
				sys["hostile"] = false
				_refresh_planet_visuals()
				_rebuild_allied_starlanes()
				_award_xp(SpaceRulesScript.colony_xp(outer_before))
				if not was_colonized:
					_advance_mission("colonize", 1)
				_award_badge("Kolonisator", _count_player_colonies())
				AudioSynth.play_evolve()
				_spawn_world_float(float_anchor, "Kolonie gegründet!", UITheme.ACCENT_AMBER, 20)
				_set_status("Kolonie Stufe %d/%d auf %s errichtet!" % [int(p["colony_level"]), max_cap, str(p["name"])])
				_refresh_colony_tool_cost()
				_check_song()
				spent = true
		"spice_storage":
			if bool(p.get("destroyed", false)):
				_set_status("Dieser Planet ist zerstört.")
			elif not bool(p.get("colonized", false)):
				_set_status("Salz-Lager geht nur auf einer eigenen Kolonie.")
			else:
				p["spice_cap"] = maxi(0, int(p.get("spice_cap", 10))) + 10
				_silo_cargo_bonus += SpaceRulesScript.SILO_CARGO_BONUS
				_apply_song_gifts()
				AudioSynth.play_build()
				_set_status("Salz-Lager gebaut! Planetenspeicher: %d, Schiffsfracht: %d." % [int(p["spice_cap"]), _spice_cargo_cap])
				spent = true
		"uber_turret":
			if bool(p.get("destroyed", false)):
				_set_status("Dieser Planet ist zerstört.")
			elif bool(p.get("uber_turret", false)):
				_set_status("Auf %s steht schon ein Planeten-Geschütz." % str(p["name"]))
			else:
				p["uber_turret"] = true
				_refresh_planet_visuals()
				AudioSynth.play_build()
				_set_status("Planeten-Geschütz im Orbit von %s installiert!" % str(p["name"]))
				spent = true
		"eco_stabilizer":
			if bool(p.get("destroyed", false)):
				_set_status("Dieser Planet ist zerstört.")
			elif bool(p.get("eco_stabilized", false)):
				_set_status("Das Klima auf %s ist schon gehalten." % str(p["name"]))
			else:
				p["eco_stabilized"] = true
				_refresh_planet_visuals()
				_award_xp(45)
				AudioSynth.play_evolve()
				_set_status("Klima-Halter aktiv: Das Leben auf %s bleibt erhalten." % str(p["name"]))
				spent = true
		"bio_protector":
			if bool(p.get("destroyed", false)):
				_set_status("Dieser Planet ist zerstört.")
			elif bool(p.get("bio_protected", false)):
				_set_status("%s hat schon einen Lebens-Schutz." % str(p["name"]))
			else:
				p["bio_protected"] = true
				AudioSynth.play_build()
				_set_status("Lebens-Schutz bewahrt %s vor Öko-Katastrophen & Piraten!" % str(p["name"]))
				spent = true
		"spice_harvester":
			if _spice_cargo >= _spice_cargo_cap:
				_set_status("Frachtraum voll (%d/%d)! Verkaufe Glimmersalz zuerst." % [_spice_cargo, _spice_cargo_cap])
			elif int(p.get("spice_stored", 0)) <= 0:
				_set_status("Hier ist gerade kein Glimmersalz. In deinen Kolonien wächst es nach.")
			else:
				if _zoom_tier == ZoomTier.PLANET and _flight.nearest_vent() != Vector3.ZERO:
					_flight.go(_flight.nearest_vent())
				_harvest(p, int(p.get("spice_stored", 0)))
				spent = true

		# --- ERKUNDUNG & DIPLOMATIE / EXPLORE ---
		"abduction_beam":
			if bool(p.get("destroyed", false)):
				_set_status("Auf einem zerstörten Planeten gibt es kein Leben.")
			else:
				var stab_t: int = compute_stabilized_t_score(p)
				var flora_var: Variant = p.get("flora", {})
				var flora_small: int = int((flora_var as Dictionary).get("small", 0)) if flora_var is Dictionary else 0
				if _bio_samples > 0 and compute_t_score(float(p["temp"]), float(p["atmo"])) > compute_foodweb_tier(p):
					var free: Array = LifeBoard.next_slot(p, old_raw_t)
					if _fill_next_eco_slot(p):
						_spend_sample(free)
						_sow(p, free)
						AudioSynth.play_evolve()
						spent = true
				elif _bio_samples >= MOST_SAMPLES:
					_set_status("Der Laderaum für Leben ist voll (%d). Setz Tiere und Pflanzen auf einer jungen Welt ab." % _bio_samples)
				else:
					var beast: Dictionary = _work.nearest_beast(_flight.up, _beam.is_taken)
					if not beast.is_empty() and (beast["at"] as Transform3D).origin.angle_to(_flight.up) > LifeBeam.REACH:
						_flight.go((beast["at"] as Transform3D).origin)
						_beam.wants_beast = true
						_beam.wanted_sort = -1
						_set_status("Kurs auf die nächste Herde.")
					else:
						_beam.wanted_sort = -1
						_take_life(not beast.is_empty(), stab_t >= 1 or flora_small > 0)
						spent = true
		"scanner":
			if _is_bulwark(_current_sys_idx):
				_set_status("Erst muss das Bollwerk fallen.")
			elif not bool(p.get("scanned", false)):
				p["scanned"] = true
				var bonus_sb: int = randi_range(SpaceRulesScript.SCANNER_MIN_SB, SpaceRulesScript.SCANNER_MAX_SB)
				GameState.add_sporebucks(bonus_sb)
				_award_xp(SpaceRulesScript.XP_SCAN)
				AudioSynth.play_dna()
				_spawn_world_float(float_anchor, "+%d Lumen" % bonus_sb, UITheme.ACCENT_AMBER, 18)
				_set_status("Scan erfolgreich! Seltene Daten auf %s: +%d LM & +%d XP!" % [str(p["name"]), bonus_sb, SpaceRulesScript.XP_SCAN])
				spent = true
			else:
				_set_status("Planet %s bereits gescannt (%s, Leben Stufe %d)." % [str(p["name"]), str(p["spice"]), compute_stabilized_t_score(p)])
				spent = true
		"happy_ray":
			if _is_bulwark(_current_sys_idx):
				_set_status("Erst muss das Bollwerk fallen.")
			elif str(sys["owner"]) != GameState.species_name and str(sys["owner"]) != "Unbesiedelt":
				var prev_rel_hr: int = clampi(int(sys.get("relation", 50)), 0, 100)
				if prev_rel_hr >= _relation_cap(sys):
					if _needs_favour_for_ally(sys):
						_set_status("Erst ein Gefallen, dann das Bündnis: Schau bei den Missionen.")
					else:
						_set_status("%s mag dich schon voll und ganz (100/100)." % str(sys["owner"]))
				else:
					_favour_cap_hit = false
					var next_rel_hr: int = _apply_relation_delta(sys, 15)
					_award_xp(SpaceRulesScript.XP_GIFT)
					var allied_hr: bool = next_rel_hr >= SpaceRulesScript.ALLY_RELATION and prev_rel_hr < SpaceRulesScript.ALLY_RELATION
					if allied_hr:
						_on_empire_allied(str(sys["owner"]), float_anchor)
					AudioSynth.play_sing(1.2)
					if not _favour_cap_hit:
						_set_status("Glücks-Strahl! Beziehung zu %s jetzt %d/100." % [str(sys["owner"]), next_rel_hr])
					spent = true
			else:
				_set_status("Glücks-Strahl wirkt nur in Systemen fremder Imperien.")
		"monolith":
			if _is_bulwark(_current_sys_idx):
				_set_status("Erst muss das Bollwerk fallen.")
			elif not bool(p.get("destroyed", false)) and str(sys["owner"]) == "Unbesiedelt" and compute_stabilized_t_score(p) >= 1:
				var new_emp: String = "Neu-Gloopia-%d" % (_current_sys_idx + 1)
				sys["owner"] = new_emp
				sys["relation"] = 85
				p["monolith_placed"] = true
				_empire_stats[new_emp] = {"gifts": 0, "missions": 0, "embassy": false, "conflict": 0, "allied": false}
				_refresh_planet_visuals()
				_award_xp(110)
				_on_empire_allied(new_emp, float_anchor)
				AudioSynth.play_superpower()
				_set_status("Weckstein errichtet! %s ist erwacht und dir verbündet (85/100)!" % new_emp)
				spent = true
			else:
				_set_status("Weckstein braucht eine freie Welt ab Leben Stufe 1.")
		"embassy":
			var ename: String = str(sys["owner"])
			if _is_bulwark(_current_sys_idx):
				_set_status("Erst muss das Bollwerk fallen.")
			elif ename != GameState.species_name and ename != "Unbesiedelt":
				var est: Dictionary = _empire_stats.get(ename, {"gifts": 0, "missions": 0, "embassy": false, "conflict": 0})
				var prev_rel_em: int = clampi(int(sys.get("relation", 50)), 0, 100)
				if bool(est.get("embassy", false)):
					_set_status("Bei %s steht schon eine Botschaft." % ename)
				elif prev_rel_em >= _relation_cap(sys):
					if _needs_favour_for_ally(sys):
						_set_status("Erst ein Gefallen, dann das Bündnis: Schau bei den Missionen.")
					else:
						_set_status("%s mag dich schon voll und ganz (100/100)." % ename)
				else:
					est["embassy"] = true
					_empire_stats[ename] = est
					_favour_cap_hit = false
					var next_rel_em: int = _apply_relation_delta(sys, 25)
					_award_xp(SpaceRulesScript.XP_EMBASSY)
					var allied_em: bool = next_rel_em >= SpaceRulesScript.ALLY_RELATION and prev_rel_em < SpaceRulesScript.ALLY_RELATION
					if allied_em:
						_on_empire_allied(ename, float_anchor)
					AudioSynth.play_evolve()
					if not _favour_cap_hit:
						_set_status("Botschaft bei %s eröffnet! Beziehung dauerhaft +25." % ename)
					spent = true
			else:
				_set_status("Botschaft kann nur bei einem fremden Imperium gebaut werden.")
		"wormhole_key":
			if not _wormhole_unlocked:
				_wormhole_unlocked = true
				_award_xp(50)
				AudioSynth.play_evolve()
				_set_status("Wurmloch-Schlüssel aktiviert! Tippe in der Galaxie auf ein Wurmloch!")
				_refresh_tool_orb_cost("wormhole_key")
				spent = true
			else:
				var wh_id: int = int(sys.get("wormhole_id", -1))
				if wh_id >= 0 and wh_id < _wormholes.size():
					var wh: Dictionary = _wormholes[wh_id]
					var dest: int = int(wh["sys_b"]) if int(wh["sys_a"]) == _current_sys_idx else int(wh["sys_a"])
					_try_use_wormhole(wh, dest)
					spent = true
				else:
					_set_status("Wurmloch-Schlüssel bereit! Fliege zu einem leuchtenden Wurmloch in der Galaxie.")
		"return_beacon":
			if _current_sys_idx == _home_sys_idx:
				_set_status("Du bist schon im Heimatsystem.")
			else:
				_jump_to_system(_home_sys_idx)
				_set_status("Heimkehr-Bake gezündet! Zurück im Heimatsystem.")
				spent = true
		"cash_converter":
			_spice_cargo = maxi(0, _spice_cargo)
			if _is_bulwark(_current_sys_idx):
				_set_status("Erst muss das Bollwerk fallen.")
			elif _spice_cargo <= 0:
				_set_status("Kein Glimmersalz in der Fracht zum Verkaufen.")
			else:
				var base_p: float = float(maxi(1, int(SpaceCatalogScript.SPICE_PRICES.get(str(p.get("spice", "")), 500)))) * SpaceRulesScript.PRICE_SCALE
				var raw_inc_mult: float = float(bon.get("income_mult", 1.0))
				if not is_finite(raw_inc_mult) or raw_inc_mult <= 0.0:
					raw_inc_mult = 1.0
				var unit_price: float = base_p * raw_inc_mult * 1.25
				var sold_amt: int = _spice_cargo
				var sale: Dictionary = _sell_spice_here(sold_amt, unit_price)
				var gain: int = int(sale["gain"])
				_spice_cargo = 0
				if gain > 0:
					GameState.add_sporebucks(gain)
				_award_xp(sold_amt * SpaceRulesScript.XP_CONVERTER_PER_UNIT)
				_award_badge("Handelsmogul", sold_amt)
				_advance_mission("spice_delivery", sold_amt)
				AudioSynth.play_dna()
				_spawn_world_float(float_anchor, "+%d Lumen" % gain, UITheme.ACCENT_AMBER, 19)
				var sat_hint: String = " Der Markt hier ist satt, anderswo zahlt man mehr." if bool(sale["saturated"]) else ""
				_set_status("%d Glimmersalz verkauft für %d Lumen (+25%% durch Salz-Verkauf)!%s" % [sold_amt, gain, sat_hint])
				spent = true
		"super_drive":
			if _drive_level >= 5:
				_set_status("Super-Antrieb bereits auf Maximalstufe 5!")
			else:
				_drive_level += 1
				_award_xp(45)
				AudioSynth.play_build()
				_set_status("Super-Antrieb auf Stufe %d verbessert!" % _drive_level)
				spent = true

	if spent:
		if cost > 0:
			GameState.add_sporebucks(-cost)
		var tool_cd: float = float(info.get("cooldown", 0.5))
		_tool_cooldowns[tool_id] = tool_cd if (is_finite(tool_cd) and tool_cd >= 0.0) else 0.5
		var new_raw_t: int = compute_t_score(float(p["temp"]), float(p["atmo"]))
		var new_stab_t: int = compute_stabilized_t_score(p)
		if new_stab_t > old_stab_t and SpaceRulesScript.is_life_work_tool(tool_id):
			_on_planet_life_raised(p, new_stab_t)
		if new_stab_t > old_stab_t or new_raw_t > old_raw_t:
			_spawn_world_float(float_anchor, "Mehr Leben!", UITheme.ACCENT_GREEN, 20)
			_record_space_terra_upgrade(p, new_raw_t, new_stab_t, float_anchor)


static func _shift_climate(p: Dictionary, tool: Dictionary) -> void:
	var push: Vector2 = tool.get("shift", Vector2.ZERO)
	p["temp"] = clampf(float(p["temp"]) + push.x, -1.0, 1.0)
	p["atmo"] = clampf(float(p["atmo"]) + push.y, -1.0, 1.0)


func _sow(p: Dictionary, slot: Array) -> void:
	var kinds: Array[String] = LifeBoard.PLANTS if slot[0] == "flora" else LifeBoard.ANIMALS
	_work_planet(p, UITheme.ACCENT_GREEN, slot[0], maxi(0, kinds.find(slot[1])))
	_beam.shine(1.0)
	if _work.newest_pack != null and slot[0] == "fauna":
		_beam.set_down(_work.newest_pack, _work)


func _fill_next_eco_slot(p: Dictionary) -> bool:
	var raw_t: int = compute_t_score(float(p["temp"]), float(p["atmo"]))
	if raw_t <= 0:
		_set_status("Hier wächst noch nichts: Rück zuerst den Klima-Punkt in den grünen Ring.")
		return false
	var flora: Dictionary = p["flora"]
	var fauna: Dictionary = p["fauna"]
	var flora_labels: Dictionary = {"small": "Gräser", "medium": "Büsche", "large": "Bäume"}
	var fauna_labels: Dictionary = {"herbivore_1": "Kleine Pflanzenfresser", "herbivore_2": "Große Pflanzenfresser", "carnivore": "Fleischfresser"}
	var slot: Array = LifeBoard.next_slot(p, raw_t)
	if slot.is_empty():
		return false
	var kind: String = slot[1]
	if slot[0] == "flora":
		flora[kind] = int(flora.get(kind, 0)) + 1
		_set_status("%s wachsen auf %s. Leben: Stufe %d von 3." % [str(flora_labels.get(kind, kind)), str(p["name"]), compute_stabilized_t_score(p)])
	else:
		fauna[kind] = int(fauna.get(kind, 0)) + 1
		_set_status("%s leben jetzt auf %s. Leben: Stufe %d von 3." % [str(fauna_labels.get(kind, kind)), str(p["name"]), compute_stabilized_t_score(p)])
	if compute_stabilized_t_score(p) >= 1:
		_award_badge("Terraformer", compute_stabilized_t_score(p))
	return true


## Takes the best one out of the hold for this place. If it is just what was missing there, the captain learns more.
func _spend_sample(slot: Array) -> void:
	var hold: String = LifeHold.fit(_bio_hold, _bio_samples)
	var want: String = LifeHold.wanted(slot)
	var at: int = LifeHold.pick(hold, want)
	var fits: bool = at >= 0 and hold[at] == want
	_bio_samples -= 1
	_bio_hold = LifeHold.fit(hold.left(at) + hold.substr(at + 1), _bio_samples)
	if fits:
		_award_xp(FIT_XP)
		_spawn_world_float(_ship_pos + _ship_frame().y * 0.9, "Passt genau! +%d XP" % FIT_XP, UITheme.ACCENT_GREEN, 18)


## A tap on a herd sends the ship there to take two of these animals aboard.
func _point_at_herd(screen: Vector2) -> bool:
	if not _enemies.is_empty():
		return false
	var beast: Dictionary = _work.touched_beast(_cam, screen, _beam.is_taken, 30.0)
	if beast.is_empty():
		return false
	if _bio_samples >= MOST_SAMPLES:
		return false
	var place: Vector3 = (beast["at"] as Transform3D).origin
	_flight.go(place)
	_beam.wants_beast = true
	_beam.wanted_sort = beast["sort"]
	_spawn_vfx_burst(place.normalized() * 6.7, LifeBeam.LIFE, 0.9, 0.45)
	AudioSynth.play_click()
	_set_status("Kurs auf die Herde mit %s." % LifeHold.HERD[beast["sort"]])
	return true


## The thread draws up what is below: two animals of a herd, two plants, or a drop of tiny life.
func _take_life(herd: bool, green: bool) -> void:
	_beam.wants_beast = false
	var count: int = mini(2 if herd or green else 1, MOST_SAMPLES - _bio_samples)
	var hold: String = LifeHold.fit(_bio_hold, _bio_samples)
	var sort: int = -1
	_bio_samples += count
	_beam.shine(1.2)
	AudioSynth.play_dna()
	for i: int in range(count):
		var wait: float = float(i) * 0.3
		# The second animal comes from the same herd as the first one.
		var beast: Dictionary = _work.nearest_beast(_flight.up, _beam.is_taken, _beam.wanted_sort if sort < 0 else sort) if herd else {}
		if not beast.is_empty():
			sort = beast["sort"]
			hold += str(sort)
			_beam.take_beast(beast, wait, _work)
			_work.frighten(beast["sort"])
			continue
		var at: Vector3 = _flight.up.rotated(_flight.beside_frame().z, 0.05 * (float(i) - 0.5)).rotated(_flight.beside_frame().x, 0.06)
		hold += LifeHold.SEEDLING if green else LifeHold.DROP
		if green:
			_beam.take_thing(PlanetLand.standing(at, PlanetWork.GROUND, float(i), Vector3.ONE * 0.42), PlanetLand.tree_mesh(), Color(0.34, 0.78, 0.26), wait, false)
		else:
			_beam.take_thing(PlanetLand.standing(at, PlanetWork.GROUND, 0.0, Vector3.ONE * 0.26), PlanetWork.drop_mesh(), LifeBeam.LIFE, wait, true)
	_bio_hold = hold
	_beam.wanted_sort = -1
	if sort >= 0:
		AudioSynth.play_vocal("curious", 1.7)
		_set_status("%s an Bord (Vorrat: %d)." % [(LifeHold.TWO if hold.ends_with(str(sort).repeat(2)) and count == 2 else LifeHold.ONE)[sort], _bio_samples])
	elif green:
		_set_status("%s an Bord (Vorrat: %d)." % ["Zwei Setzlinge" if count == 2 else "Ein Setzling", _bio_samples])
	else:
		_set_status("Eine Probe winziges Leben an Bord (Vorrat: %d)." % _bio_samples)


func _tick_beam(delta: float) -> void:
	_beam.tick(delta, _ship_pos, _flight.up)
	if not _beam.wants_beast:
		return
	var beast: Dictionary = _work.nearest_beast(_flight.up, _beam.is_taken, _beam.wanted_sort)
	if beast.is_empty() or _bio_samples >= MOST_SAMPLES:
		_beam.wants_beast = false
	elif (beast["at"] as Transform3D).origin.angle_to(_flight.up) <= LifeBeam.REACH * 0.6:
		_take_life(true, true)
		_tool_cooldowns["abduction_beam"] = float(SpaceCatalogScript.get_tool("abduction_beam").get("cooldown", 0.8))
	elif not _flight.is_flying_to():
		# Whoever takes the stick decides where to go.
		_beam.wants_beast = false


func _reset_building_fades() -> void:
	for entry: Dictionary in _planet_buildings:
		_apply_building_fade(entry, 1.0)


func _tick_building_fades(delta: float) -> void:
	if _planet_buildings.is_empty() or _cam == null or not is_instance_valid(_cam):
		return
	var targets: Array[Vector3] = _beam.focus_points(_work, _ship_pos, _flight.up)
	var eye: Vector3 = _cam.global_position
	for entry: Dictionary in _planet_buildings:
		var hub: Node3D = entry["node"] as Node3D
		if not is_instance_valid(hub):
			continue
		var cover: float = _building_cover(hub, eye, targets)
		var want: float = lerpf(1.0, BUILDING_FADE_MIN, cover)
		var cur: float = float(entry["alpha"])
		var next_a: float = move_toward(cur, want, delta * BUILDING_FADE_SPEED) if delta > 0.0 else want
		if absf(next_a - cur) > 0.0005 or (want >= 0.999 and not (entry["slots"] as Array).is_empty() and next_a >= 0.999):
			_apply_building_fade(entry, next_a)


func _building_cover(hub: Node3D, eye: Vector3, targets: Array[Vector3]) -> float:
	if targets.is_empty():
		return 0.0
	var base: Vector3 = hub.global_position
	var up: Vector3 = hub.global_basis.y.normalized()
	var best: float = 0.0
	for target: Vector3 in targets:
		var line: Vector3 = target - eye
		var line_len: float = line.length()
		if line_len < 0.2:
			continue
		var dir: Vector3 = line / line_len
		for h: float in [0.45, 1.15, 1.90]:
			var pt: Vector3 = base + up * h
			var rel: Vector3 = pt - eye
			var proj: float = rel.dot(dir)
			if proj <= 0.1 or proj >= line_len + 0.65:
				continue
			var perp: float = (rel - dir * proj).length()
			var along_w: float = smoothstep(0.1, 0.8, proj) * (1.0 - smoothstep(line_len - 0.15, line_len + 0.65, proj))
			var side_w: float = 1.0 - smoothstep(1.35, 2.25, perp)
			best = maxf(best, along_w * side_w)
	return best


func _apply_building_fade(entry: Dictionary, alpha: float) -> void:
	var hub: Node3D = entry["node"] as Node3D
	if not is_instance_valid(hub):
		return
	var slots: Array = entry["slots"] as Array
	if alpha >= 0.999:
		if not slots.is_empty():
			for sl: Dictionary in slots:
				var mi: MeshInstance3D = sl["mi"] as MeshInstance3D
				if not is_instance_valid(mi):
					continue
				var idx: int = int(sl["slot"])
				if idx < 0:
					mi.material_override = sl["orig"] as Material
				else:
					mi.set_surface_override_material(idx, sl["orig"] as Material)
			slots.clear()
		entry["alpha"] = 1.0
		return
	if slots.is_empty():
		slots = _prepare_building_slots(hub)
		entry["slots"] = slots
	for sl: Dictionary in slots:
		var dup: StandardMaterial3D = sl["dup"] as StandardMaterial3D
		dup.albedo_color.a = float(sl["base_a"]) * alpha
		if dup.emission_enabled:
			dup.emission_energy_multiplier = float(sl["base_emit"]) * alpha
	entry["alpha"] = alpha


func _prepare_building_slots(hub: Node3D) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var stack: Array[Node] = [hub]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.material_override != null:
				var dup: StandardMaterial3D = _fade_copy_of(mi.material_override)
				if dup != null:
					slots.append({
						"mi": mi,
						"slot": -1,
						"orig": mi.material_override,
						"dup": dup,
						"base_a": dup.albedo_color.a,
						"base_emit": dup.emission_energy_multiplier,
					})
					mi.material_override = dup
			elif mi.mesh != null:
				for s: int in range(mi.mesh.get_surface_count()):
					var orig_ov: Material = mi.get_surface_override_material(s)
					var src: Material = orig_ov if orig_ov != null else mi.mesh.surface_get_material(s)
					var dup: StandardMaterial3D = _fade_copy_of(src)
					if dup != null:
						slots.append({
							"mi": mi,
							"slot": s,
							"orig": orig_ov,
							"dup": dup,
							"base_a": dup.albedo_color.a,
							"base_emit": dup.emission_energy_multiplier,
						})
						mi.set_surface_override_material(s, dup)
		for ch: Node in cur.get_children():
			stack.append(ch)
	return slots


static func _fade_copy_of(src: Material) -> StandardMaterial3D:
	if src is StandardMaterial3D:
		var dup: StandardMaterial3D = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
		if dup.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		return dup
	if src is ShaderMaterial:
		var sm: ShaderMaterial = src as ShaderMaterial
		var base_v: Variant = sm.get_shader_parameter("base_color")
		var col: Color = base_v as Color if base_v is Color else Color(0.62, 0.72, 0.76)
		var tint_amt: float = clampf(float(sm.get_shader_parameter("part_tint_amount")), 0.0, 1.0)
		if tint_amt > 0.01:
			var tint_v: Variant = sm.get_shader_parameter("part_tint")
			if tint_v is Color:
				col = col.lerp(tint_v as Color, tint_amt)
		var rough_v: Variant = sm.get_shader_parameter("roughness_val")
		var metal_v: Variant = sm.get_shader_parameter("metallic_val")
		var dup: StandardMaterial3D = PartMeshFactory.make_solid_material(col, float(rough_v) if rough_v != null else 0.72, float(metal_v) if metal_v != null else 0.04)
		dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		return dup
	return null


## Brings Glimmersalz aboard, as much as there is room for.
func _harvest(p: Dictionary, wanted: int) -> void:
	_spice_cargo = maxi(0, _spice_cargo)
	var gained: int = mini(wanted, maxi(0, _spice_cargo_cap - _spice_cargo))
	if gained <= 0:
		return
	_spice_cargo += gained
	p["spice_stored"] = maxi(0, int(p.get("spice_stored", 0)) - gained)
	_beam.shine(0.9, LifeBeam.SALT)
	for i: int in range(mini(gained, 4)):
		var at: Vector3 = _flight.nearest_vent() if _flight.nearest_vent() != Vector3.ZERO else _flight.up
		_beam.take_thing(PlanetLand.standing(at, PlanetWork.GROUND, float(i), Vector3.ONE * 0.26), PlanetWork.drop_mesh(), Color(1.0, 0.66, 0.92), float(i) * 0.12, true)
	AudioSynth.play_dna()
	_spawn_world_float(_ship_pos + _ship_frame().y * 0.9, "+%d Glimmersalz" % gained, Color(1.0, 0.74, 0.96), 18)
	_set_status("%d %s geerntet! Fracht: %d/%d." % [gained, str(p["spice"]), _spice_cargo, _spice_cargo_cap])


## What is up, right and down for the ship: level in open space, turned with the ground around a planet.
func _ship_frame() -> Basis:
	return _flight.beside_frame() if _zoom_tier == ZoomTier.PLANET else Basis.IDENTITY


func _nearest_foe(from: Vector3) -> Dictionary:
	var best: Dictionary = {}
	for e: Dictionary in _enemies:
		var en: Node3D = e.get("node") as Node3D
		if en != null and float(e["hp"]) > 0.0 and (best.is_empty() or from.distance_squared_to(en.position) < from.distance_squared_to((best["node"] as Node3D).position)):
			best = e
	return best


func _nearest_enemy(from: Vector3) -> Node3D:
	return _nearest_foe(from).get("node") as Node3D


## The ship the player has picked, otherwise the nearest one.
func _wanted_enemy(from: Vector3) -> Node3D:
	return _aim.target["node"] if _aim.is_locked() and float(_aim.target["hp"]) > 0.0 else _nearest_enemy(from)


func _weapon_mult() -> float:
	var bonus: float = float(GameState.get_consequence_passive_bonuses().get("weapon_mult", 1.0))
	if not is_finite(bonus) or bonus <= 0.0:
		bonus = 1.0
	return bonus * (1.0 + float(maxi(0, _weapon_level - 1)) * 0.25)


func _fire_pulse() -> void:
	_fire_player_weapon(26.0 * _weapon_mult(), 28.0, UITheme.ACCENT_CYAN, false, 0.0)
	AudioSynth.play_laser()


func _fire_player_weapon(dmg: float, speed: float, col: Color, homing: bool, aoe: float) -> void:
	var dir: Vector3 = _ship.basis.z.normalized()
	if not _enemies.is_empty():
		if not _aim.is_locked():
			_aim.lock(_nearest_foe(_ship_pos), true)
		var best_e: Node3D = _wanted_enemy(_ship_pos)
		if best_e != null:
			dir = (best_e.position - _ship_pos).normalized()
	_spawn_projectile(_ship_pos + dir * 1.2, dir, true, dmg, speed, col, homing, aoe)


func _trigger_superpower() -> void:
	if _superpower_cd > 0.0:
		return
	var arch: int = GameState.get_current_archetype()
	var info: Dictionary = GameState.get_archetype_info(arch)
	_superpower_cd = float(info.get("cooldown", 20.0))
	var sid: String = str(info.get("superpower_id", "wanderer_boost"))
	AudioSynth.play_superpower()
	TouchInput.vibrate(35)

	match sid:
		"raider_rally":
			_spawn_ally_wingmen(3, 18.0, false)
			_spawn_vfx_burst(_ship_pos, UITheme.ACCENT_RED, 4.5, 0.6)
			_set_status("Drei Wogen: Drei Geleitschiffe brechen an deiner Seite hervor!")
		"return_ticket":
			_ship_shield = minf(_ship_max_shield, _ship_shield + _ship_max_shield * 0.5)
			_jump_to_system(_home_sys_idx)
			_set_status("Rückfluss: Du bist zu Hause. Schilde +50 %.")
		"cash_infusion":
			_spice_cargo = maxi(0, _spice_cargo)
			var bonus_cargo: int = _spice_cargo * SpaceRulesScript.CASH_INFUSION_PER_UNIT
			var total_gain: int = maxi(0, SpaceRulesScript.CASH_INFUSION_BASE + bonus_cargo)
			GameState.add_sporebucks(total_gain)
			_spawn_world_float(_ship_pos + Vector3(0.0, 2.0, 0.0), "+%d Lumen" % total_gain, UITheme.ACCENT_AMBER, 20)
			_set_status("Lumenregen: +%d Lumen!" % total_gain)
		"fanatical_frenzy":
			var sys: Dictionary = _systems[_current_sys_idx]
			var p: Dictionary = _get_current_planet()
			if _is_bulwark(_current_sys_idx):
				_superpower_cd = 0.0
				_set_status("Erst muss das Bollwerk fallen.")
			elif _is_foreign_sys(_current_sys_idx):
				_superpower_cd = 0.0
				_set_status("Hier wohnt schon ein Volk.")
			elif bool(p.get("destroyed", false)):
				_superpower_cd = 0.0
				_set_status("Zerstörter Planet kann nicht kolonisiert werden.")
			elif bool(p.get("colonized", false)):
				_superpower_cd = 0.0
				_set_status("%s ist schon kolonisiert." % str(p["name"]))
			else:
				var outer_before: int = _count_outer_colonies()
				sys["owner"] = GameState.species_name
				sys["hostile"] = false
				p["colonized"] = true
				p["colony_level"] = maxi(1, int(p.get("colony_level", 0)))
				_refresh_planet_visuals()
				_rebuild_allied_starlanes()
				_award_xp(SpaceRulesScript.colony_xp(outer_before))
				_advance_mission("colonize", 1)
				_refresh_colony_tool_cost()
				_spawn_world_float(_ship_pos + Vector3(0.0, 2.0, 0.0), "Kolonie gegründet!", UITheme.ACCENT_AMBER, 20)
				_set_status("Mitströmen: %s schließt sich dir an!" % str(sys["name"]))
				_check_song()
		"gravitation_wave":
			if _enemies.is_empty():
				_superpower_cd = 0.0
				_set_status("Hier sind keine Feinde.")
			else:
				var gw_dmg: float = SpaceRulesScript.GRAVITATION_WAVE_DMG * _weapon_mult()
				_spawn_vfx_burst(_ship_pos, Color(0.72, 0.42, 1.0), 14.0, 0.9)
				for e: Dictionary in _enemies:
					e["hp"] = float(e["hp"]) - gw_dmg
				_set_status("Druckstoß! Alle Feindschiffe im Sektor erleiden %d Schaden!" % int(roundf(gw_dmg)))
		"soothing_song":
			var seen_ss: Dictionary = {}
			for s: Dictionary in _systems:
				var own_ss: String = str(s.get("owner", ""))
				if own_ss.is_empty() or own_ss == "Unbesiedelt" or own_ss == GameState.species_name or own_ss == "Eisenschwarm" or seen_ss.has(own_ss):
					continue
				seen_ss[own_ss] = true
				var prev_ss: int = clampi(int(s.get("relation", 50)), 0, 100)
				var next_ss: int = _apply_relation_delta(s, SpaceRulesScript.SOOTHING_SONG_REL)
				if next_ss >= SpaceRulesScript.ALLY_RELATION and prev_ss < SpaceRulesScript.ALLY_RELATION:
					_on_empire_allied(own_ss, _ship_pos + Vector3(0.0, 2.0, 0.0))
			if not _bulwark_fight and not _core_fight:
				_clear_combat_entities()
				_set_status("Ruhige See: Alle Völker +%d Beziehung, Frieden im Sektor!" % SpaceRulesScript.SOOTHING_SONG_REL)
			else:
				_set_status("Ruhige See: Alle Völker +%d Beziehung! Der Eisenschwarm bleibt hart." % SpaceRulesScript.SOOTHING_SONG_REL)
			_spawn_vfx_burst(_ship_pos, UITheme.ACCENT_CYAN, 7.0, 0.7)
		"safari_vacuum":
			var p2: Dictionary = _get_current_planet()
			if _is_bulwark(_current_sys_idx):
				_superpower_cd = 0.0
				_set_status("Erst muss das Bollwerk fallen.")
			elif bool(p2.get("destroyed", false)):
				_superpower_cd = 0.0
				_set_status("Dieser Planet ist zerstört.")
			elif compute_stabilized_t_score(p2) >= 3 and is_equal_approx(float(p2["temp"]), 0.0) and is_equal_approx(float(p2["atmo"]), 0.0):
				_superpower_cd = 0.0
				_set_status("%s ist schon auf voller Lebensstufe." % str(p2["name"]))
			else:
				var sv_old_raw: int = compute_t_score(float(p2["temp"]), float(p2["atmo"]))
				var sv_old_stab: int = compute_stabilized_t_score(p2)
				p2["temp"] = lerpf(float(p2["temp"]), 0.0, 0.55)
				p2["atmo"] = lerpf(float(p2["atmo"]), 0.0, 0.55)
				_fill_next_eco_slot(p2)
				_fill_next_eco_slot(p2)
				var sv_new_raw: int = compute_t_score(float(p2["temp"]), float(p2["atmo"]))
				var sv_new_stab: int = compute_stabilized_t_score(p2)
				_refresh_planet_visuals()
				_set_status("Grüner Regen: Klima und zwei Lebensräume geheilt!")
				if sv_new_stab > sv_old_stab:
					_on_planet_life_raised(p2, sv_new_stab)
				if sv_new_stab > sv_old_stab or sv_new_raw > sv_old_raw:
					_record_space_terra_upgrade(p2, sv_new_raw, sv_new_stab, _ship_pos + Vector3(0.0, 1.8, 0.0))
		"static_cling":
			if _enemies.is_empty():
				_superpower_cd = 0.0
				_set_status("Hier sind keine Feinde.")
			else:
				for e: Dictionary in _enemies:
					e["stasis"] = 12.0
				_spawn_vfx_burst(_ship_pos, UITheme.ACCENT_BLUE, 8.0, 0.65)
				_set_status("Windstille: Alle Feindschiffe treiben 12 s antriebslos!")
		"summon_mini_u":
			_spawn_ally_wingmen(1, 25.0, true)
			_spawn_vfx_burst(_ship_pos, UITheme.ACCENT_AMBER, 3.8, 0.55)
			_set_status("Dein Beiboot kämpft 25 s an deiner Seite!")
		_:
			# wanderer_boost
			_ship_hp = _ship_max_hp
			_ship_shield = _ship_max_shield
			_speed_boost_timer = 12.0
			_spice_cargo = mini(maxi(0, _spice_cargo_cap), maxi(0, _spice_cargo) + 3)
			_spawn_vfx_burst(_ship_pos, UITheme.ACCENT_CYAN, 4.5, 0.55)
			_spawn_world_float(_ship_pos + Vector3(0.0, 2.0, 0.0), "+3 Glimmersalz", UITheme.ACCENT_PURPLE, 18)
			_set_status("Quellschub: Hülle & Schild 100%, Turbo 12s & +3 Glimmersalz!")


func _is_player_home_sys(si: int) -> bool:
	if _visits != null and _visits.homes.has(si):
		return true
	if si >= 0 and si < _systems.size() and not str(_systems[si].get("player_id", "")).is_empty():
		return true
	return false


func _is_foreign_sys(si: int) -> bool:
	if si < 0 or si >= _systems.size():
		return false
	if _is_player_home_sys(si):
		return true
	var owner_n: String = str(_systems[si].get("owner", "Unbesiedelt"))
	return owner_n != "Unbesiedelt" and owner_n != GameState.species_name


func _relation_cap(sys: Dictionary) -> int:
	return SpaceRulesScript.NO_FAVOUR_REL_CAP if _needs_favour_for_ally(sys) else 100


func _sync_empire_systems(ename: String, rel: int, set_hostile: int = -1) -> void:
	if ename.is_empty() or ename == "Unbesiedelt" or ename == GameState.species_name or ename == "Eisenschwarm":
		return
	var clamped: int = clampi(rel, 0, 100)
	for s: Dictionary in _systems:
		if str(s.get("owner", "")) == ename:
			s["relation"] = clamped
			if set_hostile == 0:
				s["hostile"] = false
			elif set_hostile == 1:
				s["hostile"] = true
			elif clamped >= 25:
				s["hostile"] = false


func _on_empire_allied(ename: String, anchor: Vector3, grant_ally_xp: bool = false) -> void:
	if ename.is_empty() or ename == GameState.species_name or ename == "Unbesiedelt" or ename == "Eisenschwarm":
		return
	var est: Dictionary = _empire_stats.get(ename, {"gifts": 0, "missions": 0, "embassy": false, "conflict": 0, "allied": false})
	var first_time: bool = not bool(est.get("allied", false))
	est["allied"] = true
	_empire_stats[ename] = est
	_rebuild_allied_starlanes()
	if first_time:
		if grant_ally_xp:
			_award_xp(SpaceRulesScript.XP_ALLY)
		_award_badge("Galaxie-Diplomat", _count_allies())
		_advance_mission("ally_empire", 1)
		_spawn_world_float(anchor, "Allianz!", UITheme.ACCENT_GREEN, 20)
		_record_space_empire_ally(ename, anchor)
	_check_song()


func _needs_favour_for_ally(sys: Dictionary) -> bool:
	var ename: String = str(sys.get("owner", ""))
	if ename.is_empty() or ename == GameState.species_name or ename == "Unbesiedelt":
		return false
	if clampi(int(sys.get("relation", 50)), 0, 100) >= SpaceRulesScript.ALLY_RELATION:
		return false
	if not str(sys.get("player_id", "")).is_empty():
		return false
	for p: Dictionary in (sys.get("planets", []) as Array):
		if bool(p.get("monolith_placed", false)):
			return false
	var est: Dictionary = _empire_stats.get(ename, {}) as Dictionary
	return int(est.get("missions", 0)) <= 0


func _apply_relation_delta(sys: Dictionary, delta_rel: int) -> int:
	var cur_rel: int = clampi(int(sys.get("relation", 50)), 0, 100)
	var next_rel: int = clampi(cur_rel + delta_rel, 0, 100)
	if delta_rel > 0 and next_rel > SpaceRulesScript.NO_FAVOUR_REL_CAP and _needs_favour_for_ally(sys):
		next_rel = SpaceRulesScript.NO_FAVOUR_REL_CAP
		if _current_sys_idx >= 0 and _current_sys_idx < _systems.size() and is_same(sys, _systems[_current_sys_idx]):
			_favour_cap_hit = true
			_set_status("Erst ein Gefallen, dann das Bündnis: Schau bei den Missionen.")
	sys["relation"] = next_rel
	var ename: String = str(sys.get("owner", ""))
	if next_rel >= 25 and ename != "Eisenschwarm":
		sys["hostile"] = false
	_sync_empire_systems(ename, next_rel)
	return next_rel


func _award_xp(amount: int) -> void:
	if amount <= 0:
		return
	_captain_xp = maxi(0, _captain_xp)
	var old_rank: int = int(SpaceCatalogScript.get_rank_for_xp(_captain_xp).get("rank", 1))
	_captain_xp = mini(1000000000, _captain_xp + amount)
	var new_info: Dictionary = SpaceCatalogScript.get_rank_for_xp(_captain_xp)
	var new_rank: int = int(new_info.get("rank", 1))
	if new_rank > old_rank:
		AudioSynth.play_superpower()
		_set_status("RANG-AUFSTIEG! Rang %d: %s – %s" % [new_rank, str(new_info.get("name", "Neuling")), str(new_info.get("desc", ""))])


func _award_badge(badge_name: String, count_val: int) -> void:
	if badge_name.strip_edges().is_empty() or count_val <= 0:
		return
	var tier: int = 1
	if count_val >= 8:
		tier = 3
	elif count_val >= 4:
		tier = 2
	if int(_badges.get(badge_name, 0)) < tier:
		_badges[badge_name] = tier


func _advance_mission(m_type: String, amount: int) -> void:
	if _active_mission.is_empty() or amount <= 0:
		return
	if str(_active_mission.get("type", "")) != m_type:
		return
	var targ: int = maxi(1, int(_active_mission.get("target", 1)))
	var cur_prog: int = maxi(0, int(_active_mission.get("progress", 0)))
	var prog: int = mini(targ, cur_prog + amount)
	_active_mission["progress"] = prog
	if cur_prog < targ and prog >= targ:
		var giver: String = str(_active_mission.get("giver", "")).strip_edges()
		if not giver.is_empty():
			if giver != "Heimat" and giver != GameState.species_name and not _giver_has_system(giver):
				_set_status("Mission '%s' erfüllt! Hol dir den Dank in der Heimat ab." % str(_active_mission.get("title", "")))
			else:
				_set_status("Mission '%s' erfüllt! Hol dir den Dank bei %s ab." % [str(_active_mission.get("title", "")), giver])
		else:
			_set_status("Mission '%s' erfüllt! Öffne Diplomatie für deine Belohnung!" % str(_active_mission.get("title", "")))


func _count_player_colonies() -> int:
	var total: int = 0
	for sys: Dictionary in _systems:
		var planets: Array = sys["planets"]
		for p: Dictionary in planets:
			if bool(p.get("colonized", false)):
				total += 1
	return total


func _count_outer_colonies() -> int:
	var total: int = 0
	for si: int in range(_systems.size()):
		if _is_player_home_sys(si):
			continue
		var planets: Array = _systems[si]["planets"]
		for pi: int in range(planets.size()):
			if si == _home_sys_idx and pi == 0:
				continue
			var p: Dictionary = planets[pi]
			if bool(p.get("colonized", false)) and not bool(p.get("destroyed", false)):
				total += 1
	return total


func _grown_levels() -> Array[int]:
	var levels: Array[int] = []
	for si: int in range(_systems.size()):
		if _is_player_home_sys(si):
			continue
		var planets: Array = _systems[si]["planets"]
		for pi: int in range(planets.size()):
			if si == _home_sys_idx and pi == 0:
				continue
			var p: Dictionary = planets[pi]
			if bool(p.get("destroyed", false)):
				continue
			var g: int = int(p.get("grown", 0))
			if g > 0:
				levels.append(g)
	return levels


func _on_planet_life_raised(p: Dictionary, new_stab_t: int) -> void:
	if _is_player_home_sys(_current_sys_idx) or bool(p.get("destroyed", false)):
		return
	var peak_t: int = int(p.get("peak_t", 0))
	if new_stab_t <= peak_t:
		return
	p["peak_t"] = new_stab_t
	_advance_mission("terraform_planet", 1)
	if not (_current_sys_idx == _home_sys_idx and _current_planet_idx == 0):
		p["grown"] = maxi(int(p.get("grown", 0)), new_stab_t)
	_check_song()


func _song_total() -> int:
	return SpaceRulesScript.song_total(_song_notes)


func _song_open() -> bool:
	return SpaceRulesScript.song_is_open(_song_notes, _song_pass)


func _song_progress() -> Array[Dictionary]:
	return SpaceRulesScript.song_progress(
		_grown_levels(),
		_count_allies(),
		_systems_visited.size(),
		_count_outer_colonies(),
		_freed.size(),
		_song_notes
	)


func _apply_song_gifts() -> void:
	var life_n: int = clampi(int(_song_notes.get("life", 0)), 0, SpaceRulesScript.NOTES_PER_STROPHE)
	var reach_n: int = clampi(int(_song_notes.get("reach", 0)), 0, SpaceRulesScript.NOTES_PER_STROPHE)
	var courage_n: int = clampi(int(_song_notes.get("courage", 0)), 0, SpaceRulesScript.NOTES_PER_STROPHE)
	_ship_max_hp = _base_ship_max_hp + float(life_n) * SpaceRulesScript.LIFE_HULL_PER_NOTE
	_ship_hp = clampf(_ship_hp, 1.0, _ship_max_hp)
	_spice_cargo_cap = SpaceRulesScript.BASE_CARGO_CAP + _silo_cargo_bonus + reach_n * SpaceRulesScript.REACH_CARGO_PER_NOTE
	_weapon_level = 1 + courage_n


func _tick_song_check(delta: float) -> void:
	_song_check_timer += delta
	if _song_check_timer >= SpaceRulesScript.SONG_CHECK_INTERVAL:
		_song_check_timer = 0.0
		_check_song()


func _check_song(silent: bool = false) -> void:
	var eval: Dictionary = SpaceRulesScript.song_eval(
		_grown_levels(),
		_count_allies(),
		_systems_visited.size(),
		_count_outer_colonies(),
		_freed.size()
	)
	var earned_count: int = 0
	var last_id: String = ""
	var last_note: int = 0
	for st_id: String in SpaceRulesScript.STROPHE_ORDER:
		var prev: int = clampi(int(_song_notes.get(st_id, 0)), 0, SpaceRulesScript.NOTES_PER_STROPHE)
		var now: int = clampi(int(eval.get(st_id, 0)), 0, SpaceRulesScript.NOTES_PER_STROPHE)
		if now > prev:
			_song_notes[st_id] = now
			earned_count += now - prev
			last_id = st_id
			last_note = now
	if earned_count <= 0:
		return
	var old_max_hp: float = _ship_max_hp
	_apply_song_gifts()
	if silent:
		return
	if _ship_max_hp > old_max_hp:
		_ship_hp = minf(_ship_max_hp, _ship_hp + (_ship_max_hp - old_max_hp))
	AudioSynth.play_milestone()
	_spawn_world_float(_ship_pos + _ship_frame().y * 1.4, "Ein neuer Ton!", UITheme.ACCENT_AMBER, 20)
	_award_xp(SpaceRulesScript.XP_SONG_NOTE * earned_count)
	var note_msg: String = SpaceRulesScript.note_status_text(last_id, last_note)
	if _status_lbl != null and _status_lbl.text.begins_with("Bollwerk gefallen!"):
		_set_status("%s %s" % [_status_lbl.text, note_msg])
	else:
		_set_status(note_msg)


func _missing_song_hint() -> String:
	var missing: Array[String] = []
	for st_id: String in SpaceRulesScript.STROPHE_ORDER:
		if int(_song_notes.get(st_id, 0)) < SpaceRulesScript.SONG_OPEN_EACH:
			missing.append(str(SpaceRulesScript.STROPHE_NAMES[st_id]))
	if not missing.is_empty():
		return "Es fehlt mindestens ein Ton in %s (%d/%d Töne)." % [", ".join(missing), _song_total(), SpaceRulesScript.SONG_OPEN_TOTAL]
	return "Dir fehlen noch Töne im Lied des Leuchtens (%d/%d Töne)." % [_song_total(), SpaceRulesScript.SONG_OPEN_TOTAL]


func _is_bulwark(idx: int) -> bool:
	if idx < 0 or idx >= _systems.size():
		return false
	if bool(_freed.get(str(idx), false)):
		return false
	return str(_systems[idx].get("owner", "")) == "Eisenschwarm"


func _start_bulwark_fight() -> void:
	_clear_combat_entities()
	_bulwark_fight = true
	_bulwark_wave = 0
	_bulwark_wait = 0.0
	_bulwark_waves = SpaceRulesScript.bulwark_waves(_freed.size())
	_combat_group.visible = true
	var wingmen: int = mini(int(_song_notes.get("friends", 0)), SpaceRulesScript.MAX_WINGMEN)
	if wingmen > 0:
		_spawn_ally_wingmen(wingmen, SpaceRulesScript.WINGMAN_DURATION, false)
	_spawn_bulwark_wave(0)
	_select_tool_category("weapon")
	AudioSynth.set_music_intensity(0.55)
	AudioSynth.play_alpha_warning()
	_set_status("Bollwerk des Eisenschwarms! Welle 1/%d – besiege alle Schiffe." % _bulwark_waves.size())


func _spawn_bulwark_wave(wave_idx: int) -> void:
	if wave_idx < 0 or wave_idx >= _bulwark_waves.size():
		return
	var count: int = _bulwark_waves[wave_idx]
	var is_last: bool = wave_idx == _bulwark_waves.size() - 1
	_spawn_enemy_wave(count, true, SpaceRulesScript.BULWARK_LEADER_HP_MULT if is_last else 0.0, str(_current_sys_idx), wave_idx)


func _tick_bulwark_fight(delta: float) -> void:
	if _is_combat_paused():
		return
	AudioSynth.set_music_intensity(0.55 + 0.15 * float(_bulwark_wave))
	if _bulwark_wait > 0.0:
		_bulwark_wait = maxf(0.0, _bulwark_wait - delta)
		if _bulwark_wait <= 0.0:
			_spawn_bulwark_wave(_bulwark_wave)
			var is_last: bool = _bulwark_wave == _bulwark_waves.size() - 1
			if is_last:
				_set_status("Anführer des Eisenschwarms greift an! Letzte Welle (%d/%d)!" % [_bulwark_wave + 1, _bulwark_waves.size()])
			else:
				_set_status("Nächste Welle greift an (%d/%d)!" % [_bulwark_wave + 1, _bulwark_waves.size()])
			AudioSynth.play_alpha_warning()
		return
	if not _bulwark_fight or not _enemies.is_empty():
		return
	_bulwark_wave += 1
	if _bulwark_wave < _bulwark_waves.size():
		_ship_shield = minf(_ship_max_shield, _ship_shield + _ship_max_shield * SpaceRulesScript.BULWARK_SHIELD_RESTORE)
		_bulwark_wait = SpaceRulesScript.BULWARK_BREATHER_SEC
		_set_status("Welle abgewehrt! Schild erholt sich – nächste Welle in 3 s.")
		return
	_win_bulwark()


func _win_bulwark() -> void:
	var idx: int = _current_sys_idx
	var sys: Dictionary = _systems[idx]
	_end_bulwark_fight()
	_freed[str(idx)] = true
	sys["hostile"] = false
	sys["owner"] = "Unbesiedelt"
	sys["relation"] = 50
	GameState.add_sporebucks(SpaceRulesScript.BULWARK_REWARD_SB)
	_award_xp(SpaceRulesScript.BULWARK_REWARD_XP)
	AudioSynth.play_milestone()
	_spawn_world_float(_ship_pos + Vector3(0.0, 2.0, 0.0), "+%d Lumen" % SpaceRulesScript.BULWARK_REWARD_SB, UITheme.ACCENT_AMBER, 20)
	_set_status("Bollwerk gefallen! %s ist frei." % str(sys["name"]))
	_rebuild_allied_starlanes()
	_star_wait = 0.0
	if _signs != null and _zoom_tier == ZoomTier.SYSTEM:
		var planets: Array = sys["planets"] as Array
		if not planets.is_empty() and (planets[0] as Dictionary).get("sys_node") != null:
			_flag_system()
	_check_song()
	if _dip_dialog != null and _dip_dialog.visible:
		_dip_dialog.refresh_state(_build_diplomacy_state())


func _end_bulwark_fight() -> void:
	if not _bulwark_fight:
		return
	_bulwark_fight = false
	_bulwark_wave = 0
	_bulwark_waves.clear()
	_bulwark_wait = 0.0
	AudioSynth.set_music_intensity(0.0)
	_clear_combat_entities()


func _tick_market(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if _market.is_empty():
		_market_timer = 0.0
		return
	_market_timer += delta
	if _market_timer < SpaceRulesScript.MARKET_RECOVER_SEC:
		return
	var steps: int = int(floorf(_market_timer / SpaceRulesScript.MARKET_RECOVER_SEC))
	_market_timer -= float(steps) * SpaceRulesScript.MARKET_RECOVER_SEC
	var keys: Array = _market.keys()
	for k: Variant in keys:
		var rem: int = int(_market[k]) - steps
		if rem <= 0:
			_market.erase(k)
		else:
			_market[k] = rem


func _sell_spice_here(units: int, unit_price: float) -> Dictionary:
	var key: String = str(_current_sys_idx)
	var sold_before: int = maxi(0, int(_market.get(key, 0)))
	var res: Dictionary = SpaceRulesScript.sell_value(units, unit_price, sold_before)
	var new_sold: int = int(res.get("new_sold", sold_before + units))
	if new_sold > 0:
		_market[key] = new_sold
	return res


func _tool_cost(info: Dictionary) -> int:
	var tid: String = str(info.get("id", ""))
	if tid == "colony_pack":
		return SpaceRulesScript.colony_cost(_count_outer_colonies())
	if tid == "wormhole_key" and _wormhole_unlocked:
		return 0
	return maxi(0, int(info.get("cost", 0)))


func _refresh_tool_orb_cost(tid: String) -> void:
	if _tool_orbs.has(tid):
		var btn: Button = _tool_orbs[tid] as Button
		var info: Dictionary = SpaceCatalogScript.get_tool(tid)
		if btn != null and not info.is_empty():
			var cost: int = _tool_cost(info)
			var min_r: int = int(info["min_rank"])
			var cost_txt: String = ("%d LM" % cost) if cost > 0 else "Gratis"
			btn.tooltip_text = "%s (%s, ab Rang %d) — %s" % [str(info["name"]), cost_txt, min_r, str(info.get("desc", ""))]
	if _selected_tool_id == tid:
		_set_selected_tool(tid)


func _refresh_colony_tool_cost() -> void:
	_refresh_tool_orb_cost("colony_pack")


func _giver_has_system(giver: String) -> bool:
	var clean: String = giver.strip_edges()
	if clean.is_empty() or clean == "Heimat" or clean == GameState.species_name:
		return true
	for s: Dictionary in _systems:
		if str(s.get("owner", "")) == clean:
			return true
	return false


func _can_fulfill_mission(offer: Dictionary) -> bool:
	var m_type: String = str(offer.get("type", ""))
	var target: int = maxi(1, int(offer.get("target", 1)))
	match m_type:
		"visit_systems":
			var unvisited: int = 0
			for si: int in range(_systems.size()):
				if not _systems_visited.has(si):
					unvisited += 1
			return unvisited >= target
		"colonize":
			var free_planets: int = 0
			for si: int in range(_systems.size()):
				if _is_player_home_sys(si):
					continue
				var own_s: String = str(_systems[si].get("owner", "Unbesiedelt"))
				if own_s != "Unbesiedelt" and own_s != GameState.species_name and own_s != "Eisenschwarm":
					continue
				for p: Dictionary in (_systems[si]["planets"] as Array):
					if not bool(p.get("colonized", false)) and not bool(p.get("destroyed", false)):
						free_planets += 1
						if free_planets >= target:
							return true
			return free_planets >= target
		"ally_empire":
			var unallied: Dictionary = {}
			for si: int in range(_systems.size()):
				var sys_s: Dictionary = _systems[si]
				var own_s: String = str(sys_s.get("owner", "Unbesiedelt"))
				if own_s.is_empty() or own_s == "Unbesiedelt" or own_s == GameState.species_name or own_s == "Eisenschwarm":
					continue
				if clampi(int(sys_s.get("relation", 50)), 0, 100) >= SpaceRulesScript.ALLY_RELATION:
					continue
				var est_s: Dictionary = _empire_stats.get(own_s, {}) as Dictionary
				if bool(est_s.get("allied", false)):
					continue
				unallied[own_s] = true
			return unallied.size() >= target
		"terraform_planet":
			var steps: int = 0
			for si: int in range(_systems.size()):
				if _is_player_home_sys(si):
					continue
				var planets: Array = _systems[si]["planets"] as Array
				for pi: int in range(planets.size()):
					if si == _home_sys_idx and pi == 0:
						continue
					var p: Dictionary = planets[pi]
					if bool(p.get("destroyed", false)):
						continue
					steps += maxi(0, 3 - int(p.get("peak_t", 0)))
					if steps >= target:
						return true
			return steps >= target
		_:
			return true


func _mission_offers() -> Array[Dictionary]:
	var sys: Dictionary = _systems[_current_sys_idx]
	var ename: String = str(sys.get("owner", "Unbesiedelt"))
	if _is_bulwark(_current_sys_idx) or ename == "Unbesiedelt" or ename == "Eisenschwarm":
		return []
	var checker: Callable = Callable(self, "_can_fulfill_mission")
	if _current_sys_idx == _home_sys_idx:
		var home_est: Dictionary = _empire_stats.get(GameState.species_name, {}) as Dictionary
		return SpaceRulesScript.offers("Heimat", int(home_est.get("missions", 0)), _missions_done, checker)
	if ename == GameState.species_name:
		return []
	var est: Dictionary = _empire_stats.get(ename, {}) as Dictionary
	return SpaceRulesScript.offers(ename, int(est.get("missions", 0)), _missions_done, checker)


func _count_allies() -> int:
	var seen: Dictionary = {}
	for sys: Dictionary in _systems:
		var owner_n: String = str(sys["owner"])
		if owner_n != GameState.species_name and owner_n != "Unbesiedelt" and int(sys["relation"]) >= 80:
			seen[owner_n] = true
	return seen.size()


func _build_diplomacy_state() -> Dictionary:
	var sys: Dictionary = _systems[_current_sys_idx]
	var ename: String = str(sys["owner"])
	var est: Dictionary = _empire_stats.get(ename, {"gifts": 0, "missions": 0, "embassy": false, "conflict": 0})
	return {
		"system_name": str(sys["name"]),
		"empire_name": ename,
		"relation": clampi(int(sys.get("relation", 50)), 0, 100),
		"is_own": (ename == GameState.species_name),
		"is_uncolonized": (ename == "Unbesiedelt"),
		"has_embassy": bool(est.get("embassy", false)),
		"gifts_given": int(est.get("gifts", 0)),
		"empire_missions_done": int(est.get("missions", 0)),
		"conflict_penalty": int(est.get("conflict", 0)),
		"spice_cargo": _spice_cargo,
		"colony_count": _count_player_colonies(),
		"ally_count": _count_allies(),
		"active_mission": _active_mission,
		"offers": _mission_offers(),
		"song": _song_progress(),
		"song_total": _song_total(),
		"song_open": _song_open(),
		"captain_xp": _captain_xp,
		"badges": _badges,
	}


func _dip_feedback(msg: String, is_error: bool = true) -> void:
	_set_status(msg)
	if _dip_dialog != null and _dip_dialog.visible and _dip_dialog.has_method("show_notice"):
		_dip_dialog.call("show_notice", msg, is_error)


func _on_diplomacy_action(action_id: String, payload: Dictionary) -> void:
	var sys: Dictionary = _systems[_current_sys_idx]
	var ename: String = str(payload.get("empire", str(sys["owner"])))
	var est: Dictionary = _empire_stats.get(ename, {"gifts": 0, "missions": 0, "embassy": false, "conflict": 0})

	if _is_bulwark(_current_sys_idx) and ["gift", "trade", "embassy", "ally", "peace", "war", "claim_mission"].has(action_id):
		_dip_feedback("Erst muss das Bollwerk fallen.", true)
		return
	match action_id:
		"gift":
			var given_count: int = maxi(0, int(est.get("gifts", 0)))
			var g_cost: int = SpaceRulesScript.gift_cost(given_count)
			var g_rel: int = SpaceRulesScript.gift_relation(given_count)
			var prev_rel_g: int = clampi(int(sys.get("relation", 50)), 0, 100)
			if prev_rel_g >= _relation_cap(sys):
				if _needs_favour_for_ally(sys):
					_dip_feedback("Erst ein Gefallen, dann das Bündnis: Schau bei den Missionen.", true)
				else:
					_dip_feedback("%s mag dich schon voll und ganz (100/100)." % ename, true)
			elif GameState.sporebucks >= g_cost:
				GameState.add_sporebucks(-g_cost)
				est["gifts"] = given_count + 1
				_empire_stats[ename] = est
				_favour_cap_hit = false
				var next_rel_g: int = _apply_relation_delta(sys, g_rel)
				_award_xp(SpaceRulesScript.XP_GIFT)
				SharedWorldManager.report_encounter(str(sys.get("player_id", "")), "gift")
				AudioSynth.play_sing(1.1)
				var allied_g: bool = next_rel_g >= SpaceRulesScript.ALLY_RELATION and prev_rel_g < SpaceRulesScript.ALLY_RELATION
				if allied_g:
					_on_empire_allied(ename, _ship_pos + Vector3(0.0, 2.0, 0.0))
				if _favour_cap_hit:
					_dip_feedback("Erst ein Gefallen, dann das Bündnis: Schau bei den Missionen.", true)
				else:
					_dip_feedback("Geschenk an %s gesendet (+%d Beziehung)!" % [ename, g_rel], false)
			else:
				_dip_feedback("%d Lumen für Geschenk benötigt." % g_cost, true)
		"trade":
			_spice_cargo = maxi(0, _spice_cargo)
			if _spice_cargo > 0:
				var sold: int = _spice_cargo
				var cur_p: Dictionary = _get_current_planet()
				var spice_key: String = str(cur_p.get("spice", ""))
				var base_p: float = float(int(SpaceCatalogScript.SPICE_PRICES[spice_key])) * SpaceRulesScript.PRICE_SCALE if SpaceCatalogScript.SPICE_PRICES.has(spice_key) else float(SpaceRulesScript.TRADE_FLAT_PRICE)
				var sale: Dictionary = _sell_spice_here(sold, base_p)
				var gain: int = int(sale["gain"])
				_spice_cargo = 0
				if gain > 0:
					GameState.add_sporebucks(gain)
				var prev_rel_t: int = clampi(int(sys.get("relation", 50)), 0, 100)
				_favour_cap_hit = false
				var next_rel_t: int = _apply_relation_delta(sys, 8)
				_award_xp(sold * SpaceRulesScript.XP_TRADE_PER_UNIT)
				_advance_mission("spice_delivery", sold)
				var allied_t: bool = next_rel_t >= SpaceRulesScript.ALLY_RELATION and prev_rel_t < SpaceRulesScript.ALLY_RELATION
				if allied_t:
					_on_empire_allied(ename, _ship_pos + Vector3(0.0, 2.0, 0.0))
				AudioSynth.play_dna()
				_spawn_world_float(_ship_pos + Vector3(0.0, 2.0, 0.0), "+%d Lumen" % gain, UITheme.ACCENT_AMBER, 19)
				var sat_hint: String = " Der Markt hier ist satt, anderswo zahlt man mehr." if bool(sale["saturated"]) else ""
				if not _favour_cap_hit:
					_dip_feedback("%d Glimmersalz an %s verkauft (+%d LM, +8 Bez.)!%s" % [sold, ename, gain, sat_hint], false)
				elif bool(sale["saturated"]):
					_dip_feedback("Erst ein Gefallen, dann das Bündnis: Schau bei den Missionen. Der Markt hier ist satt, anderswo zahlt man mehr.", true)
				else:
					_dip_feedback("Erst ein Gefallen, dann das Bündnis: Schau bei den Missionen.", true)
			else:
				_dip_feedback("Kein Glimmersalz an Bord zum Handeln.", true)
		"embassy":
			var emb_info: Dictionary = SpaceCatalogScript.get_tool("embassy")
			var emb_cost: int = maxi(0, int(emb_info.get("cost", 1200)))
			var emb_min_rank: int = maxi(1, int(emb_info.get("min_rank", 3)))
			var cur_rank_e: int = int(SpaceCatalogScript.get_rank_for_xp(_captain_xp).get("rank", 1))
			var prev_rel_d: int = clampi(int(sys.get("relation", 50)), 0, 100)
			if cur_rank_e < emb_min_rank:
				_dip_feedback("Botschaft benötigt Kapitäns-Rang %d (aktuell Rang %d)." % [emb_min_rank, cur_rank_e], true)
			elif bool(est.get("embassy", false)):
				_dip_feedback("Bei %s steht schon eine Botschaft." % ename, true)
			elif prev_rel_d >= _relation_cap(sys):
				if _needs_favour_for_ally(sys):
					_dip_feedback("Erst ein Gefallen, dann das Bündnis: Schau bei den Missionen.", true)
				else:
					_dip_feedback("%s mag dich schon voll und ganz (100/100)." % ename, true)
			elif GameState.sporebucks < emb_cost:
				_dip_feedback("%d Lumen für Botschaft benötigt." % emb_cost, true)
			else:
				GameState.add_sporebucks(-emb_cost)
				est["embassy"] = true
				_empire_stats[ename] = est
				_favour_cap_hit = false
				var next_rel_d: int = _apply_relation_delta(sys, 25)
				var allied_d: bool = next_rel_d >= SpaceRulesScript.ALLY_RELATION and prev_rel_d < SpaceRulesScript.ALLY_RELATION
				if allied_d:
					_on_empire_allied(ename, _ship_pos + Vector3(0.0, 2.0, 0.0))
				_award_xp(SpaceRulesScript.XP_EMBASSY)
				AudioSynth.play_evolve()
				if _favour_cap_hit:
					_dip_feedback("Erst ein Gefallen, dann das Bündnis: Schau bei den Missionen.", true)
				else:
					_dip_feedback("Botschaft bei %s errichtet (+25 Beziehung)!" % ename, false)
		"ally":
			var rel_a: int = clampi(int(sys.get("relation", 0)), 0, 100)
			if rel_a >= SpaceRulesScript.ALLY_RELATION:
				_dip_feedback("Du bist mit %s schon verbündet." % ename, true)
			elif rel_a < SpaceRulesScript.ALLY_ACTION_MIN_REL:
				_dip_feedback("Beziehung zu %s reicht noch nicht für ein Bündnis." % ename, true)
			elif _needs_favour_for_ally(sys):
				_dip_feedback("Erst ein Gefallen, dann das Bündnis: Schau bei den Missionen.", true)
			else:
				sys["relation"] = 100
				sys["hostile"] = false
				_sync_empire_systems(ename, 100, 0)
				_on_empire_allied(ename, _ship_pos + Vector3(0.0, 2.0, 0.0), true)
				AudioSynth.play_superpower()
				_dip_feedback("BÜNDNIS geschlossen mit %s!" % ename, false)
		"peace":
			var rel_p: int = clampi(int(sys.get("relation", 50)), 0, 100)
			if not bool(sys.get("hostile", false)) and rel_p >= 45:
				_dip_feedback("Mit %s herrscht schon Frieden." % ename, true)
			elif GameState.sporebucks < 1000:
				_dip_feedback("1000 Lumen für Frieden benötigt.", true)
			else:
				GameState.add_sporebucks(-1000)
				sys["relation"] = 45
				sys["hostile"] = false
				_sync_empire_systems(ename, 45, 0)
				_rebuild_allied_starlanes()
				_clear_combat_entities()
				AudioSynth.play_sing(1.0)
				_dip_feedback("Friedensvertrag mit %s unterzeichnet!" % ename, false)
		"war":
			if ename == GameState.species_name or ename == "Unbesiedelt":
				_dip_feedback("Hier gibt es kein fremdes Volk.", true)
			elif bool(sys.get("hostile", false)) and int(sys.get("relation", 50)) <= 5:
				_dip_feedback("Du bist mit %s schon im Krieg." % ename, true)
			else:
				sys["relation"] = 5
				sys["hostile"] = true
				_sync_empire_systems(ename, 5, 1)
				_rebuild_allied_starlanes()
				est["conflict"] = int(est.get("conflict", 0)) + 25
				_empire_stats[ename] = est
				_spawn_enemy_wave(2, ename == "Eisenschwarm")
				AudioSynth.play_laser()
				_dip_feedback("KRIEG mit %s erklärt! Feindliche Abfangjäger starten!" % ename, false)
		"accept_mission":
			_active_mission = payload.duplicate(true)
			_active_mission["progress"] = 0
			AudioSynth.play_click()
			_dip_feedback("Mission angenommen: %s" % str(_active_mission["title"]), false)
		"cancel_mission":
			_active_mission = {}
			_dip_feedback("Mission abgebrochen.", false)
		"claim_mission":
			if not _active_mission.is_empty():
				var m_prog: int = maxi(0, int(_active_mission.get("progress", 0)))
				var m_targ: int = maxi(1, int(_active_mission.get("target", 1)))
				var giver: String = str(_active_mission.get("giver", "")).strip_edges()
				var here_owner: String = str(sys.get("owner", ""))
				var giver_exists: bool = _giver_has_system(giver)
				var at_giver: bool = giver.is_empty()
				if not at_giver:
					if giver == "Heimat" or giver == GameState.species_name or not giver_exists:
						at_giver = (_current_sys_idx == _home_sys_idx)
					else:
						at_giver = (here_owner == giver)
				if m_prog < m_targ:
					_dip_feedback("Mission '%s' noch nicht erfüllt (%d/%d)." % [str(_active_mission.get("title", "")), m_prog, m_targ], true)
				elif not at_giver:
					if not giver_exists:
						_dip_feedback("%s gibt es nicht mehr. Hol dir den Dank in der Heimat ab." % giver, true)
					else:
						_dip_feedback("Hol dir den Dank bei %s ab." % giver, true)
				else:
					var r_sb: int = maxi(0, int(_active_mission.get("reward_sb", 1200)))
					var r_xp: int = maxi(0, int(_active_mission.get("reward_xp", 140)))
					if r_sb > 0:
						GameState.add_sporebucks(r_sb)
					if r_xp > 0:
						_award_xp(r_xp)
					_missions_done += 1
					var fav_name: String = giver if not giver.is_empty() else here_owner
					if giver_exists:
						if fav_name == "Heimat" or fav_name == GameState.species_name:
							var hst: Dictionary = _empire_stats.get(GameState.species_name, {"gifts": 0, "missions": 0, "embassy": false, "conflict": 0})
							hst["missions"] = maxi(0, int(hst.get("missions", 0))) + 1
							_empire_stats[GameState.species_name] = hst
						elif not fav_name.is_empty() and fav_name != "Unbesiedelt":
							var gst: Dictionary = _empire_stats.get(fav_name, {"gifts": 0, "missions": 0, "embassy": false, "conflict": 0})
							gst["missions"] = maxi(0, int(gst.get("missions", 0))) + 1
							_empire_stats[fav_name] = gst
							var prev_rel_m: int = clampi(int(sys.get("relation", 50)), 0, 100)
							var next_rel_m: int = _apply_relation_delta(sys, 18)
							if next_rel_m >= SpaceRulesScript.ALLY_RELATION and prev_rel_m < SpaceRulesScript.ALLY_RELATION:
								_on_empire_allied(fav_name, _ship_pos + Vector3(0.0, 2.0, 0.0))
					_active_mission = {}
					AudioSynth.play_superpower()
					_spawn_world_float(_ship_pos + Vector3(0.0, 2.0, 0.0), "+%d Lumen" % r_sb, UITheme.ACCENT_AMBER, 20)
					_dip_feedback("Mission abgeschlossen! +%d LM & +%d XP!" % [r_sb, r_xp], false)

	if _dip_dialog != null and _dip_dialog.visible:
		_dip_dialog.refresh_state(_build_diplomacy_state())


## Entering the core starts the last battle; the First Glow only lights up once it is won.
func _tick_core_guard(delta: float) -> void:
	if _core_reached or _is_combat_paused():
		return
	_core_hint_cd = maxf(0.0, _core_hint_cd - delta)
	if _core_fight:
		AudioSynth.set_music_intensity(0.6 + 0.2 * float(_core_wave))
		_tick_combat(delta)
		if not _core_fight or not _enemies.is_empty():
			return
		_core_wave += 1
		if _core_wave < CORE_WAVES.size():
			# A breather between waves: the shield is back up for the next one.
			_ship_shield = _ship_max_shield
			var last: bool = _core_wave == CORE_WAVES.size() - 1
			_spawn_enemy_wave(CORE_WAVES[_core_wave], true, SpaceRulesScript.CORE_LEADER_HP_MULT if last else 0.0, "core", _core_wave)
			_set_status("Die letzte Wache des Eisenschwarms greift an!" if last else "Eine weitere Welle verlässt den Kern!")
			AudioSynth.play_alpha_warning()
			return
		_end_core_fight()
		_trigger_galactic_core_finale()
		return
	if Vector2(_ship_pos.x, _ship_pos.z).length() >= CORE_RANGE:
		return
	var rank: int = int(SpaceCatalogScript.get_rank_for_xp(_captain_xp).get("rank", 1))
	var song_ready: bool = _song_open()
	if rank < CORE_RANK or not song_ready:
		if _core_hint_cd <= 0.0:
			_core_hint_cd = 6.0
			AudioSynth.play_alpha_warning()
			if rank < CORE_RANK and not song_ready:
				_set_status("Der Kern bleibt zu: Du brauchst Rang %d (jetzt %d) und das Lied des Leuchtens (%d/%d Töne, mind. 1 je Strophe)." % [CORE_RANK, rank, _song_total(), SpaceRulesScript.SONG_OPEN_TOTAL])
			elif rank < CORE_RANK:
				_set_status("Der Eisenschwarm riegelt den Kern ab. Erst ab Rang %d kommst du durch (jetzt Rang %d)." % [CORE_RANK, rank])
			else:
				_set_status("Der Kern antwortet noch nicht: %s" % _missing_song_hint())
		# Push the ship back to the edge so the barrier can be felt.
		var out: Vector3 = Vector3(_ship_pos.x, 0.0, _ship_pos.z)
		out = out.normalized() if out.length_squared() > 0.01 else Vector3.BACK
		_ship_pos = Vector3(out.x * CORE_RANGE, _ship_pos.y, out.z * CORE_RANGE)
		return
	_clear_combat_entities()
	_core_fight = true
	_set_star_map_visible(false)
	_core_wave = 0
	_combat_group.visible = true
	_apply_tier_tools()
	_select_tool_category("weapon")
	var wingmen: int = mini(int(_song_notes.get("friends", 0)), SpaceRulesScript.MAX_WINGMEN)
	if wingmen > 0:
		_spawn_ally_wingmen(wingmen, SpaceRulesScript.WINGMAN_DURATION, false)
	_spawn_enemy_wave(CORE_WAVES[0], true, 0.0, "core", 0)
	AudioSynth.play_alpha_warning()
	_set_status("Die Wächter des Kerns! Besiege den Eisenschwarm, um das Erste Leuchten zu entfachen.")


## The stars around the core would hide the guards, so the battle gets an empty sky.
func _set_star_map_visible(shown: bool) -> void:
	for child: Node in _galaxy_group.get_children():
		var n: Node3D = child as Node3D
		if n == null or n.name == "IronSwarmFortressCore" or n.name == "GalaxyBackdrop":
			continue
		if shown:
			if not n.has_meta("map_visible"):
				continue
			n.visible = bool(n.get_meta("map_visible", n.visible))
			n.remove_meta("map_visible")
		else:
			n.set_meta("map_visible", n.visible)
			n.visible = false


func _end_core_fight() -> void:
	if not _core_fight:
		return
	_core_fight = false
	AudioSynth.set_music_intensity(0.0)
	_set_star_map_visible(true)
	_clear_combat_entities()
	if _zoom_tier == ZoomTier.GALAXY:
		_combat_group.visible = false
	_apply_tier_tools()


func _trigger_galactic_core_finale() -> void:
	_core_reached = true
	_staff_charges = CORE_SPARK_CHARGES
	GameState.add_sporebucks(10000)
	_award_xp(650)
	_award_badge("Kern-Entdecker", 10)
	if GameState.unlock_milestone("space_core"):
		AudioSynth.play_milestone()
	AudioSynth.play_superpower()
	_spawn_vfx_burst(_ship_pos, UITheme.ACCENT_AMBER, 16.0, 1.4)
	_set_status("DAS ERSTE LEUCHTEN IST ENTFACHT! +10.000 LM & %d Urfunken geborgen!" % CORE_SPARK_CHARGES)
	_show_finale_celebration()


func _update_finale_modal_layout() -> void:
	if _finale_card != null and is_instance_valid(_finale_card):
		var finale_h: float = 388.0 if LayoutManager.is_portrait else 292.0
		UITheme.clamp_modal_card(_finale_card, Vector2(540.0, finale_h), 16.0)


func _show_finale_celebration() -> void:
	TouchInput.set_gameplay_capture(false)
	if _finale_overlay != null:
		_update_finale_modal_layout()
		_finale_overlay.visible = true
		return
	var canvas: CanvasLayer = get_node_or_null("SpaceHUDLayer") as CanvasLayer
	if canvas == null:
		return

	_finale_overlay = Control.new()
	_finale_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_finale_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(_finale_overlay)

	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.04, 0.10, 0.82)
	_finale_overlay.add_child(bg)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_finale_overlay.add_child(center)

	_finale_card = PanelContainer.new()
	var finale_rim: Color = Color(
		lerpf(UITheme.ACCENT_AMBER.r, 0.36, 0.34),
		lerpf(UITheme.ACCENT_AMBER.g, 0.95, 0.34),
		lerpf(UITheme.ACCENT_AMBER.b, 0.88, 0.34),
		0.62
	)
	var finale_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.099, 0.119, 0.92), finale_rim, 20, 2)
	finale_sb.border_color = finale_rim
	finale_sb.set_border_width_all(2)
	finale_sb.border_blend = true
	finale_sb.corner_detail = 12
	finale_sb.shadow_color = Color(0.01, 0.05, 0.16, 0.54)
	finale_sb.shadow_size = 18
	finale_sb.shadow_offset = Vector2(0.0, 6.0)
	_finale_card.add_theme_stylebox_override("panel", finale_sb)
	_attach_glass_sheen(_finale_card, 20.0, 0.055, 0.28, 0.20)
	_update_finale_modal_layout()
	center.add_child(_finale_card)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_finale_card.add_child(scroll)

	var finale_scroll_pad: MarginContainer = MarginContainer.new()
	finale_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	finale_scroll_pad.add_theme_constant_override("margin_right", 8)
	scroll.add_child(finale_scroll_pad)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 12)
	finale_scroll_pad.add_child(vb)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 10)
	vb.add_child(title_row)
	var star_tex: Texture2D = AssetLib.icon("star")
	if star_tex != null:
		var sl: TextureRect = TextureRect.new()
		sl.texture = star_tex
		sl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sl.custom_minimum_size = Vector2(22.0, 22.0)
		title_row.add_child(sl)
	var title: Label = Label.new()
	title.text = "DAS ERSTE LEUCHTEN"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.add_theme_font_override("font", UITheme.get_display_font(700))
	title.add_theme_font_size_override("font_size", 17 if LayoutManager.is_narrow_phone() else 22)
	title.add_theme_color_override("font_color", UITheme.ACCENT_AMBER)
	title_row.add_child(title)
	if star_tex != null:
		var sr: TextureRect = TextureRect.new()
		sr.texture = star_tex
		sr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sr.custom_minimum_size = Vector2(22.0, 22.0)
		title_row.add_child(sr)

	var finale_div: ColorRect = ColorRect.new()
	finale_div.custom_minimum_size = Vector2(0.0, 2.0)
	finale_div.color = Color(
		lerpf(UITheme.ACCENT_AMBER.r, 0.36, 0.45),
		lerpf(UITheme.ACCENT_AMBER.g, 0.95, 0.45),
		lerpf(UITheme.ACCENT_AMBER.b, 0.88, 0.45),
		0.52
	)
	finale_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(finale_div)

	var arch_info: Dictionary = GameState.get_archetype_info(GameState.get_current_archetype())
	var rank_info: Dictionary = SpaceCatalogScript.get_rank_for_xp(_captain_xp)

	var lead_lbl: Label = Label.new()
	lead_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lead_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lead_lbl.text = "%s entfacht das Licht, aus dem einst alles Leben tropfte." % GameState.species_name
	lead_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	lead_lbl.add_theme_font_size_override("font_size", 14)
	lead_lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	vb.add_child(lead_lbl)

	var reward_card: PanelContainer = PanelContainer.new()
	reward_card.name = "FinaleRewardCard"
	reward_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var reward_rim: Color = Color(
		lerpf(UITheme.ACCENT_AMBER.r, 0.36, 0.28),
		lerpf(UITheme.ACCENT_AMBER.g, 0.95, 0.28),
		lerpf(UITheme.ACCENT_AMBER.b, 0.88, 0.28),
		0.58
	)
	var reward_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.040, 0.132, 0.158, 0.82), reward_rim, 14, 1)
	reward_sb.content_margin_left = 14
	reward_sb.content_margin_right = 14
	reward_sb.content_margin_top = 12
	reward_sb.content_margin_bottom = 12
	reward_card.add_theme_stylebox_override("panel", reward_sb)
	vb.add_child(reward_card)

	var reward_vb: VBoxContainer = VBoxContainer.new()
	reward_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reward_vb.add_theme_constant_override("separation", 8)
	reward_card.add_child(reward_vb)

	var is_narrow_fin: bool = LayoutManager.is_portrait or LayoutManager.is_narrow_phone()
	var reward_pill: PanelContainer = PanelContainer.new()
	reward_pill.name = "FinaleRewardPill"
	reward_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL if is_narrow_fin else Control.SIZE_SHRINK_CENTER
	var rp_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.14, 0.12, 0.06, 0.86), Color(0.98, 0.84, 0.38, 0.62), 11, 1)
	rp_sb.border_blend = true
	rp_sb.corner_detail = 10
	rp_sb.anti_aliasing = true
	rp_sb.content_margin_left = 10
	rp_sb.content_margin_right = 10
	rp_sb.content_margin_top = 4
	rp_sb.content_margin_bottom = 4
	reward_pill.add_theme_stylebox_override("panel", rp_sb)
	reward_vb.add_child(reward_pill)

	var reward_row: HBoxContainer = HBoxContainer.new()
	reward_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reward_row.alignment = BoxContainer.ALIGNMENT_CENTER
	reward_row.add_theme_constant_override("separation", 8)
	reward_pill.add_child(reward_row)

	var gal_tex: Texture2D = AssetLib.icon("galaxy", 22)
	if gal_tex != null:
		var gal_ic: TextureRect = TextureRect.new()
		gal_ic.texture = gal_tex
		gal_ic.custom_minimum_size = Vector2(22.0, 22.0)
		gal_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gal_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gal_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		gal_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		reward_row.add_child(gal_ic)

	var reward_lbl: Label = Label.new()
	reward_lbl.text = "Geborgen: +10.000 Lumen & %d Urfunken!" % CORE_SPARK_CHARGES
	reward_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reward_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if is_narrow_fin else TextServer.AUTOWRAP_OFF
	reward_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL if is_narrow_fin else Control.SIZE_SHRINK_CENTER
	reward_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	reward_lbl.add_theme_font_size_override("font_size", 14)
	reward_lbl.add_theme_color_override("font_color", UITheme.ACCENT_AMBER)
	reward_row.add_child(reward_lbl)

	var arch_row: HBoxContainer = HBoxContainer.new()
	arch_row.name = "FinaleArchetypeRow"
	arch_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arch_row.alignment = BoxContainer.ALIGNMENT_CENTER
	arch_row.add_theme_constant_override("separation", 6)
	reward_vb.add_child(arch_row)

	var arch_ic_name: String = str(arch_info.get("icon", "star"))
	var arch_tex: Texture2D = AssetLib.icon(arch_ic_name, 16)
	if arch_tex != null:
		var arch_ic: TextureRect = TextureRect.new()
		arch_ic.name = "FinaleArchetypeIcon"
		arch_ic.texture = arch_tex
		arch_ic.custom_minimum_size = Vector2(16.0, 16.0)
		arch_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arch_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		arch_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		arch_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arch_row.add_child(arch_ic)

	var arch_wrap: bool = LayoutManager.viewport_size.x < 340.0
	var arch_lbl: Label = Label.new()
	arch_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arch_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if arch_wrap else TextServer.AUTOWRAP_OFF
	arch_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL if arch_wrap else Control.SIZE_SHRINK_CENTER
	arch_lbl.text = "Strömung: %s · Rang: %s (%d XP)" % [
		str(arch_info.get("name", "Treibgut")),
		str(rank_info.get("name", "Neuling")),
		_captain_xp,
	]
	arch_lbl.add_theme_font_override("font", UITheme.get_ui_font(650))
	arch_lbl.add_theme_font_size_override("font_size", 13)
	arch_lbl.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	arch_row.add_child(arch_lbl)

	var stats_flow: HFlowContainer = HFlowContainer.new()
	stats_flow.name = "FinaleStatsRow"
	stats_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	stats_flow.add_theme_constant_override("h_separation", 8)
	stats_flow.add_theme_constant_override("v_separation", 4)
	reward_vb.add_child(stats_flow)

	var fin_stats: Array = [
		["colonies", "planet", "Kolonien: %d" % _count_player_colonies()],
		["allies", "diplomacy", "Verbündete: %d" % _count_allies()],
		["systems", "radar", "Systeme: %d/%d" % [_systems_visited.size(), _systems.size()]],
	]
	for fs: Array in fin_stats:
		var fk: String = str(fs[0])
		var f_ic_name: String = str(fs[1])
		var f_txt: String = str(fs[2])
		var f_chip: PanelContainer = PanelContainer.new()
		f_chip.name = "FinaleStatChip_" + fk
		var fc_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.121, 0.145, 0.84), Color(0.38, 0.90, 0.96, 0.34), 10, 1)
		fc_sb.border_blend = true
		fc_sb.corner_detail = 10
		fc_sb.anti_aliasing = true
		fc_sb.content_margin_left = 8
		fc_sb.content_margin_right = 8
		fc_sb.content_margin_top = 3
		fc_sb.content_margin_bottom = 3
		f_chip.add_theme_stylebox_override("panel", fc_sb)
		stats_flow.add_child(f_chip)

		var f_row: HBoxContainer = HBoxContainer.new()
		f_row.name = "FinaleStat_" + fk
		f_row.add_theme_constant_override("separation", 5)
		f_chip.add_child(f_row)

		var f_ic: TextureRect = TextureRect.new()
		f_ic.name = "FinaleStatIcon_" + fk
		f_ic.texture = AssetLib.icon(f_ic_name, 14)
		f_ic.custom_minimum_size = Vector2(14.0, 14.0)
		f_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		f_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		f_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		f_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f_row.add_child(f_ic)

		var f_lbl: Label = Label.new()
		f_lbl.text = f_txt
		f_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		f_lbl.add_theme_font_override("font", UITheme.get_ui_font(650))
		f_lbl.add_theme_font_size_override("font_size", 12)
		f_lbl.add_theme_color_override("font_color", Color(0.86, 0.96, 1.0))
		f_row.add_child(f_lbl)

	var row: HFlowContainer = HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 8)
	vb.add_child(row)

	var b_cont: Button = UITheme.make_button("Galaxie weiter erkunden", UITheme.ACCENT_GREEN, Vector2(200.0, 48.0), "play")
	b_cont.pressed.connect(func() -> void:
		_finale_overlay.visible = false
		_on_modal_closed()
	)
	row.add_child(b_cont)

	var b_menu: Button = UITheme.make_button("Hauptmenü", UITheme.ACCENT_BLUE, Vector2(146.0, 48.0), "close")
	b_menu.pressed.connect(func() -> void: GameState.go_to_stage(GameState.Stage.MAIN_MENU))
	row.add_child(b_menu)


func _on_modal_closed() -> void:
	if (_dip_dialog == null or not _dip_dialog.visible) and (_finale_overlay == null or not _finale_overlay.visible):
		TouchInput.set_gameplay_capture(true)
		call_deferred("_sync_hud_geometry")


## A phone held upright: here the panels must leave the middle of the picture open.
func _is_upright_phone() -> bool:
	var vp: Vector2 = LayoutManager.viewport_size
	return vp.y > vp.x and vp.x < 860.0


func _is_short_landscape_vp() -> bool:
	var vp: Vector2 = LayoutManager.viewport_size
	return vp.y < 520.0 and vp.x > vp.y


func _get_tab_orb_diameter() -> float:
	return 44.0 if _is_upright_phone() else _get_space_orb_diameter()


func _get_space_orb_diameter() -> float:
	if _is_short_landscape_vp():
		return 42.0
	return UITheme.get_orb_diameter(54.0)


func _get_space_radar_size() -> Vector2:
	if _is_short_landscape_vp():
		return Vector2(76.0, 76.0)
	return LayoutManager.get_radar_size()


func _format_tool_orb_label(t: Dictionary) -> String:
	var tid: String = str(t.get("id", ""))
	if CONCISE_TOOL_LABELS.has(tid):
		return str(CONCISE_TOOL_LABELS[tid])
	return str(t.get("short", str(t.get("name", ""))))


func _make_dock_panel_style(short_land: bool) -> StyleBoxFlat:
	var radius: int = 14 if short_land else 18
	var aqua_rim: Color = Color(0.36, 0.95, 0.88, 0.44)
	var sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.90), aqua_rim, radius, 1)
	sb.border_color = aqua_rim
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.border_blend = true
	if short_land:
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
	return sb


func _make_eco_bar_style(short_land: bool) -> StyleBoxFlat:
	var radius: int = 12 if short_land else 14
	var aqua_rim: Color = Color(0.36, 0.95, 0.88, 0.45)
	var sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.86), aqua_rim, radius, 1)
	sb.border_color = aqua_rim
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.border_blend = true
	sb.corner_detail = 12
	sb.shadow_color = Color(0.01, 0.04, 0.12, 0.36)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0.0, 3.0)
	if short_land:
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
	return sb


func _attach_glass_sheen(panel: PanelContainer, corner_r: float, sheen_alpha: float = 0.055, rim_alpha: float = 0.28, band_ratio: float = 0.40) -> void:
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
		var band_h: float = clampf(sz.y * band_ratio, 10.0, 120.0)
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


func _attach_dock_glass_sheen(panel: PanelContainer) -> void:
	if panel == null:
		return
	var sheen_sb: StyleBoxFlat = StyleBoxFlat.new()
	sheen_sb.bg_color = Color(0.68, 0.95, 1.0, 0.048)
	sheen_sb.anti_aliasing = true
	sheen_sb.corner_detail = 10
	panel.draw.connect(func() -> void:
		if not is_instance_valid(panel):
			return
		var sz: Vector2 = panel.size
		var corner_r: float = 14.0 if _is_short_landscape else 18.0
		if sz.x <= corner_r * 2.0 + 6.0 or sz.y < 18.0:
			return
		var top_r: int = maxi(4, int(corner_r) - 2)
		var band_h: float = clampf(sz.y * 0.24, 10.0, 34.0)
		var bot_r: int = maxi(4, mini(top_r, int(band_h * 0.45)))
		sheen_sb.corner_radius_top_left = top_r
		sheen_sb.corner_radius_top_right = top_r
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
				Color(0.36, 0.95, 0.88, 0.0),
				Color(0.36, 0.95, 0.88, 0.42),
				Color(0.76, 1.0, 0.97, 0.56),
				Color(0.36, 0.95, 0.88, 0.42),
				Color(0.36, 0.95, 0.88, 0.0),
			])
			panel.draw_polyline_colors(pts, cols, 2.0, true)
	)


func _build_ui() -> void:
	var canvas: CanvasLayer = CanvasLayer.new()
	canvas.name = "SpaceHUDLayer"
	canvas.layer = 12
	add_child(canvas)
	_hud_canvas = canvas
	_signs = PlaceSigns.new()
	canvas.add_child(_signs)
	_aim = SpaceAim.new(self)
	canvas.add_child(_aim)
	canvas.move_child(_aim, 0)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_root_margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	_root_margin.add_child(vbox)

	# Top HUD Chips + Quick Action Orbs (with top-right gear clearance)
	_top_margin = MarginContainer.new()
	_top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	_top_margin.add_theme_constant_override("margin_bottom", 22)
	vbox.add_child(_top_margin)

	_top_stack = VBoxContainer.new()
	_top_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_stack.add_theme_constant_override("separation", 5)
	_top_margin.add_child(_top_stack)

	_top_bar = HFlowContainer.new()
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_theme_constant_override("h_separation", 6)
	_top_bar.add_theme_constant_override("v_separation", 5)
	_top_stack.add_child(_top_bar)

	_chip_sb = GloopHUD.make_compact_stat_chip("gold", "3500 LM", UITheme.ACCENT_AMBER)
	_top_bar.add_child(_chip_sb["panel"] as Control)

	_chip_hull = GloopHUD.make_compact_stat_chip("heart", "180/180", UITheme.ACCENT_GREEN)
	_top_bar.add_child(_chip_hull["panel"] as Control)

	_chip_shield = GloopHUD.make_compact_stat_chip("shield", "100", UITheme.ACCENT_CYAN)
	_top_bar.add_child(_chip_shield["panel"] as Control)

	_chip_spice = GloopHUD.make_compact_stat_chip("planet", "2/12", UITheme.ACCENT_PURPLE)
	_top_bar.add_child(_chip_spice["panel"] as Control)

	_chip_rank = GloopHUD.make_compact_stat_chip("star", "R1 Neuling", UITheme.ACCENT_GREEN)
	_top_bar.add_child(_chip_rank["panel"] as Control)

	_quick_orb_bar = HFlowContainer.new()
	_quick_orb_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quick_orb_bar.add_theme_constant_override("h_separation", 10 if LayoutManager.is_narrow_phone() else 16)
	_quick_orb_bar.add_theme_constant_override("v_separation", 6)
	_top_stack.add_child(_quick_orb_bar)

	# Radar minimap on bottom-right above dock (clear of left joystick)
	_radar_wrap = MarginContainer.new()
	_radar_wrap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_radar_wrap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_radar_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_radar_wrap.add_theme_constant_override("margin_right", 12)
	_radar_wrap.add_theme_constant_override("margin_bottom", 178)
	_radar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_radar_wrap)
	_radar = GloopHUD.RadarMinimap.new(_get_space_radar_size(), UITheme.ACCENT_GREEN)
	_radar_wrap.add_child(_radar)

	_info_margin = MarginContainer.new()
	_info_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	vbox.add_child(_info_margin)

	_info_pill = PanelContainer.new()
	_info_pill.name = "InfoPill"
	_info_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_attach_glass_sheen(_info_pill, 12.0, 0.038, 0.20)
	_info_margin.add_child(_info_pill)

	var info_row: HBoxContainer = HBoxContainer.new()
	info_row.name = "InfoPillRow"
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_theme_constant_override("separation", 7)
	_info_pill.add_child(info_row)

	var info_ic_tex: Texture2D = AssetLib.icon("galaxy", 16)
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

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 2)
	info_row.add_child(info_vb)

	_planet_lbl = Label.new()
	_planet_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_planet_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_planet_lbl.add_theme_color_override("font_color", UITheme.ACCENT_CYAN)
	_planet_lbl.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.90))
	_planet_lbl.add_theme_constant_override("outline_size", 3)
	_planet_lbl.add_theme_font_size_override("font_size", 13)
	info_vb.add_child(_planet_lbl)

	_status_lbl = Label.new()
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_lbl.text = "Erkunde 64 Sternensysteme, 4 Wurmlöcher & bezwinge den Eisenschwarm!"
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	_status_lbl.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.90))
	_status_lbl.add_theme_constant_override("outline_size", 3)
	_status_lbl.add_theme_font_size_override("font_size", 13)
	info_vb.add_child(_status_lbl)

	_mission_lbl = Label.new()
	_mission_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mission_lbl.text = ""
	_mission_lbl.visible = false
	_mission_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mission_lbl.add_theme_color_override("font_color", UITheme.ACCENT_AMBER)
	_mission_lbl.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.90))
	_mission_lbl.add_theme_constant_override("outline_size", 3)
	_mission_lbl.add_theme_font_size_override("font_size", 12)
	info_vb.add_child(_mission_lbl)

	_info_more = Label.new()
	_info_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_more.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_info_more.add_theme_color_override("font_color", UITheme.ACCENT_CYAN)
	_info_more.add_theme_font_size_override("font_size", 15)
	info_row.add_child(_info_more)
	_info_pill.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_info_open = not _info_open
			_update_info_pill_layout()
	)
	_update_info_pill_layout()

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(spacer)

	# Planet T-Score & Food-Web Bar (visible in Planet view)
	_eco_margin = MarginContainer.new()
	_eco_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_eco_margin)

	_eco_bar_panel = PanelContainer.new()
	_eco_bar_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_eco_bar_panel.add_theme_stylebox_override("panel", _make_eco_bar_style(false))
	_attach_glass_sheen(_eco_bar_panel, 14.0, 0.045, 0.22)
	_eco_margin.add_child(_eco_bar_panel)

	var eco_row: HBoxContainer = HBoxContainer.new()
	eco_row.add_theme_constant_override("separation", 12)
	_eco_bar_panel.add_child(eco_row)

	_life_board = LifeBoard.new()
	_life_board.name = "LifeBoard"
	_life_board.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_set_status(_life_board.words())
	)
	eco_row.add_child(_life_board)

	_next_p_btn = UITheme.make_button("Nächster", UITheme.ACCENT_BLUE, Vector2(104.0, 36.0), "planet")
	_next_p_btn.pressed.connect(func() -> void:
		var planets: Array = _systems[_current_sys_idx]["planets"]
		_current_planet_idx = (_current_planet_idx + 1) % maxi(1, planets.size())
		_refresh_planet_visuals()
	)
	_next_p_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eco_row.add_child(_next_p_btn)

	# Sleek Mobile Orb Tool Dock (32 Tools across 4 Categories + Superpower Orb)
	_bot_panel = PanelContainer.new()
	_bot_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bot_panel.add_theme_stylebox_override("panel", _make_dock_panel_style(false))
	_attach_dock_glass_sheen(_bot_panel)
	vbox.add_child(_bot_panel)

	var dock_outer_vb: VBoxContainer = VBoxContainer.new()
	dock_outer_vb.add_theme_constant_override("separation", 4)
	_bot_panel.add_child(dock_outer_vb)

	_tool_info_row = HBoxContainer.new()
	_tool_info_row.name = "ToolInfoRow"
	_tool_info_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_tool_info_row.add_theme_constant_override("separation", 6)
	_tool_info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_outer_vb.add_child(_tool_info_row)
	# Upright only name and price fit here; a tap shows the whole description in the upper pill.
	_tool_info_row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_set_status(str(_tool_info_row.get_meta("full", "")))
	)

	_tool_info_icon = TextureRect.new()
	_tool_info_icon.name = "ToolInfoIcon"
	_tool_info_icon.texture = AssetLib.icon("star", 15)
	_tool_info_icon.custom_minimum_size = Vector2(15.0, 15.0)
	_tool_info_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tool_info_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tool_info_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tool_info_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tool_info_row.add_child(_tool_info_icon)

	_tool_info_lbl = Label.new()
	_tool_info_lbl.text = ""
	_tool_info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tool_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tool_info_lbl.add_theme_font_size_override("font_size", 12)
	_tool_info_lbl.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	_tool_info_row.add_child(_tool_info_lbl)

	_dock_main_box = BoxContainer.new()
	_dock_main_box.vertical = true
	_dock_main_box.add_theme_constant_override("separation", 6)
	dock_outer_vb.add_child(_dock_main_box)

	_dock_head = HBoxContainer.new()
	_dock_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock_head.add_theme_constant_override("separation", 10)
	_dock_main_box.add_child(_dock_head)

	_tab_row = HFlowContainer.new()
	_tab_row.add_theme_constant_override("h_separation", 8)
	_tab_row.add_theme_constant_override("v_separation", 6)
	_dock_head.add_child(_tab_row)

	_tool_scroll = ScrollContainer.new()
	_tool_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tool_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_dock_main_box.add_child(_tool_scroll)

	var scroll_pad: MarginContainer = MarginContainer.new()
	scroll_pad.add_theme_constant_override("margin_left", 6)
	scroll_pad.add_theme_constant_override("margin_right", 6)
	scroll_pad.add_theme_constant_override("margin_top", 4)
	scroll_pad.add_theme_constant_override("margin_bottom", 22)
	_tool_scroll.add_child(scroll_pad)

	_tool_scroll_box = HBoxContainer.new()
	_tool_scroll_box.add_theme_constant_override("separation", 16)
	scroll_pad.add_child(_tool_scroll_box)
	if not await _breath():
		return

	_apply_responsive_hud_layout()
	if not await _breath():
		return

	# Diplomacy, Missions & Rank Modal Dialog
	_dip_dialog = SpaceDiplomacyScript.new()
	_dip_dialog.action_requested.connect(_on_diplomacy_action)
	_dip_dialog.closed.connect(_on_modal_closed)
	canvas.add_child(_dip_dialog)


func _rebuild_responsive_orbs(orb_d: float) -> void:
	_current_orb_d = orb_d
	_orbs_upright = _is_upright_phone()
	if _quick_orb_bar != null:
		for ch: Node in _quick_orb_bar.get_children():
			ch.queue_free()
		_zoom_orbs.clear()

		var z_planet: Button = UITheme.make_action_orb("planet", "Planet", UITheme.ACCENT_GREEN, orb_d)
		z_planet.tooltip_text = "Planetenansicht (Terraforming & Kolonien)"
		z_planet.pressed.connect(func() -> void: _set_zoom_tier(ZoomTier.PLANET))
		_quick_orb_bar.add_child(z_planet)
		_zoom_orbs[ZoomTier.PLANET] = z_planet

		var z_sys: Button = UITheme.make_action_orb("radar", "System", UITheme.ACCENT_CYAN, orb_d)
		z_sys.tooltip_text = "Sternensystem-Ansicht"
		z_sys.pressed.connect(func() -> void: _set_zoom_tier(ZoomTier.SYSTEM))
		_quick_orb_bar.add_child(z_sys)
		_zoom_orbs[ZoomTier.SYSTEM] = z_sys

		var z_gal: Button = UITheme.make_action_orb("galaxy", "Galaxie", UITheme.ACCENT_BLUE, orb_d)
		z_gal.tooltip_text = "Spiralgalaxie-Ansicht (Wurmlöcher & Reisen)"
		z_gal.pressed.connect(func() -> void: _set_zoom_tier(ZoomTier.GALAXY))
		_quick_orb_bar.add_child(z_gal)
		_zoom_orbs[ZoomTier.GALAXY] = z_gal

		var dip_btn: Button = UITheme.make_action_orb("diplomacy", "Bündnis", UITheme.ACCENT_CYAN, orb_d)
		dip_btn.tooltip_text = "Diplomatie, Missionen & Kapitäns-Rang"
		dip_btn.pressed.connect(_open_trade)
		_quick_orb_bar.add_child(dip_btn)

		var ship_ed: Button = UITheme.make_action_orb("ufo", "Schiff", UITheme.ACCENT_AMBER, orb_d)
		ship_ed.tooltip_text = "Raumschiff-Editor öffnen"
		ship_ed.pressed.connect(func() -> void: GameState.open_editor("spaceship", GameState.Stage.SPACE))
		_quick_orb_bar.add_child(ship_ed)

		for z_k: int in _zoom_orbs.keys():
			var zb: Button = _zoom_orbs[z_k] as Button
			if zb != null:
				UITheme.set_orb_active(zb, z_k == _zoom_tier, UITheme.ACCENT_GREEN)

	if _tab_row != null:
		for ch: Node in _tab_row.get_children():
			ch.queue_free()
		_cat_orbs.clear()

		var tab_defs: Array[Array] = [
			["terra", "Terra", "leaf", UITheme.ACCENT_GREEN],
			["weapon", "Waffen", "combat", UITheme.ACCENT_RED],
			["colony", "Kolonie", "city", UITheme.ACCENT_AMBER],
			["explore", "Suche", "radar", UITheme.ACCENT_CYAN],
		]
		for td: Array in tab_defs:
			var cat_id: String = str(td[0])
			var tb: Button = UITheme.make_action_orb(str(td[2]), str(td[1]), td[3] as Color, _get_tab_orb_diameter())
			tb.tooltip_text = "Kategorie: %s" % str(td[1])
			tb.pressed.connect(func() -> void: _select_tool_category(cat_id))
			_tab_row.add_child(tb)
			_cat_orbs[cat_id] = tb

		var arch_info: Dictionary = GameState.get_archetype_info(GameState.get_current_archetype())
		var arch_ic: String = str(arch_info.get("icon", "star")).strip_edges()
		if arch_ic.is_empty():
			arch_ic = "star"
		_super_btn = UITheme.make_action_orb(arch_ic, "Kraft", arch_info["color"] as Color, _get_tab_orb_diameter())
		_super_btn.tooltip_text = str(arch_info["superpower_name"])
		_super_btn.pressed.connect(_trigger_superpower)
		_tab_row.add_child(_super_btn)
		if _is_upright_phone():
			for orb: Button in _cat_orbs.values() + [_super_btn]:
				(orb.get_node("OrbLabel") as Label).visible = false

	_select_tool_category(_active_tool_cat)
	_apply_tier_tools()


func _update_info_pill_layout() -> void:
	if _info_pill == null or _planet_lbl == null or _status_lbl == null:
		return
	var vp: Vector2 = LayoutManager.viewport_size
	var safe_left: float = float(LayoutManager.safe_area_insets.get("left", 0.0))
	var safe_right: float = float(LayoutManager.safe_area_insets.get("right", 0.0))
	var is_narrow: bool = LayoutManager.is_narrow_phone()
	var is_short_land: bool = _is_short_landscape_vp()
	var root_pad: float = 8.0 if is_short_land else 10.0
	var gear_clear: float = float(LayoutManager.get_top_right_gear_clearance())
	var h_pad: int = 8 if is_narrow else 10
	var info_sb: StyleBoxFlat = StyleBoxFlat.new()
	info_sb.bg_color = Color(0.024, 0.121, 0.145, 0.72)
	info_sb.border_color = Color(0.36, 0.95, 0.88, 0.34)
	info_sb.set_border_width_all(1)
	info_sb.border_blend = true
	UITheme._apply_drop_shape(info_sb, 12)
	info_sb.corner_detail = 12
	info_sb.anti_aliasing = true
	info_sb.anti_aliasing_size = 1.2
	info_sb.content_margin_left = float(h_pad)
	info_sb.content_margin_right = float(h_pad)
	info_sb.content_margin_top = 5.0
	info_sb.content_margin_bottom = 5.0
	info_sb.shadow_color = Color(0.01, 0.04, 0.09, 0.42)
	info_sb.shadow_size = 6
	info_sb.shadow_offset = Vector2(0.0, 2.0)
	_info_pill.add_theme_stylebox_override("panel", info_sb)
	_info_pill.queue_redraw()
	# Closed the pill only names the next step, a tap opens the rest.
	# Upright it lies below the gear, so it may take the whole width.
	var upright: bool = _is_upright_phone()
	if upright:
		gear_clear = 18.0
	_info_margin.add_theme_constant_override("margin_right", 0 if upright else int(gear_clear))
	_info_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	if _info_more != null:
		_info_more.text = "–" if _info_open else "+"
	_status_lbl.max_lines_visible = 3 if not _info_open else -1
	_status_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if not _info_open else TextServer.OVERRUN_NO_TRIMMING
	_refresh_info_lines()
	var avail_inner_w: float = maxf(140.0, vp.x - safe_left - safe_right - root_pad * 2.0 - gear_clear - float(h_pad) * 2.0 - 28.0)
	var max_w: float = avail_inner_w if is_narrow else (560.0 if is_short_land else 680.0)
	var target_inner_w: float = minf(avail_inner_w, max_w if upright or _info_open else 330.0)
	_planet_lbl.custom_minimum_size = Vector2(target_inner_w, 0.0)
	_status_lbl.custom_minimum_size = Vector2(target_inner_w, 0.0)
	if _mission_lbl != null:
		_mission_lbl.custom_minimum_size = Vector2(target_inner_w, 0.0)


## The closed pill hides place and mission, but never that enemies are here.
func _refresh_info_lines() -> void:
	var full: bool = _info_open
	_planet_lbl.visible = full or not _enemies.is_empty()
	if not full and not _enemies.is_empty():
		_planet_lbl.text = "FEINDE: %d" % _enemies.size()
	if _mission_lbl != null:
		_mission_lbl.visible = full and not _active_mission.is_empty()


func _apply_responsive_hud_layout() -> void:
	var short_land: bool = _is_short_landscape_vp()
	_is_short_landscape = short_land
	var orb_d: float = _get_space_orb_diameter()
	var radar_sz: Vector2 = _get_space_radar_size()

	if _top_stack != null:
		_top_stack.add_theme_constant_override("separation", 3 if short_land else 6)
	if _quick_orb_bar != null:
		_quick_orb_bar.add_theme_constant_override("h_separation", 10 if LayoutManager.is_narrow_phone() else 16)
	if _planet_lbl != null:
		_planet_lbl.add_theme_font_size_override("font_size", 12 if short_land else 13)
	if _status_lbl != null:
		_status_lbl.add_theme_font_size_override("font_size", 12 if short_land else 13)
	_update_info_pill_layout()

	_apply_dock_shape()
	if _bot_panel != null:
		_bot_panel.add_theme_stylebox_override("panel", _make_dock_panel_style(short_land))
		_bot_panel.queue_redraw()
	_update_tool_dock_width(orb_d)
	if _eco_bar_panel != null:
		var eco_wide_hug: bool = (not short_land) and (LayoutManager.viewport_size.x >= 860.0)
		_eco_bar_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if eco_wide_hug else Control.SIZE_EXPAND_FILL
		_eco_bar_panel.add_theme_stylebox_override("panel", _make_eco_bar_style(short_land))
		_eco_bar_panel.queue_redraw()
	if _life_board != null:
		_life_board.big = 1.0 if short_land or _is_upright_phone() else 1.5
	if _next_p_btn != null:
		_next_p_btn.text = "›" if _is_upright_phone() else "Nächster"
		_next_p_btn.custom_minimum_size = Vector2(58.0, 48.0) if _is_upright_phone() else (Vector2(92.0, 32.0) if short_land else Vector2(104.0, 36.0))
	if _eco_margin != null:
		_eco_margin.add_theme_constant_override("margin_left", 168 if short_land else 0)
		_eco_margin.add_theme_constant_override("margin_right", int(radar_sz.x) + 18 if short_land else 0)
	if _radar != null:
		_radar.custom_minimum_size = radar_sz
		_radar.size = radar_sz

	if absf(orb_d - _current_orb_d) > 0.5 or _orbs_upright != _is_upright_phone():
		_rebuild_responsive_orbs(orb_d)


func _select_tool_category(cat: String) -> void:
	_active_tool_cat = cat
	for c_k: String in _cat_orbs.keys():
		var cb: Button = _cat_orbs[c_k] as Button
		if cb != null:
			UITheme.set_orb_active(cb, c_k == cat, UITheme.ACCENT_GREEN)

	if _tool_scroll_box == null:
		return
	for c: Node in _tool_scroll_box.get_children():
		c.queue_free()
	_tool_orbs.clear()

	var accent: Color = UITheme.ACCENT_GREEN
	if cat == "weapon":
		accent = UITheme.ACCENT_RED
	elif cat == "colony":
		accent = UITheme.ACCENT_AMBER
	elif cat == "explore":
		accent = UITheme.ACCENT_CYAN

	var orb_d: float = _get_space_orb_diameter()
	var tools: Array[Dictionary] = SpaceCatalogScript.get_tools_by_category(cat)
	var first_id: String = ""
	var has_selected: bool = false
	for t: Dictionary in tools:
		var tid: String = str(t["id"])
		if not _tool_fits_view(tid):
			continue
		if first_id.is_empty():
			first_id = tid
		if tid == _selected_tool_id:
			has_selected = true
		var cost: int = _tool_cost(t)
		var min_r: int = int(t["min_rank"])
		var icon_n: String = str(t.get("icon", "star"))
		var short_lbl: String = _format_tool_orb_label(t)

		var btn: Button = UITheme.make_action_orb(icon_n, short_lbl, accent, orb_d)
		var cost_txt: String = ("%d LM" % cost) if cost > 0 else "Gratis"
		btn.tooltip_text = "%s (%s, ab Rang %d) — %s" % [str(t["name"]), cost_txt, min_r, str(t.get("desc", ""))]
		btn.pressed.connect(func() -> void:
			_set_selected_tool(tid)
			_use_tool(tid)
		)
		_tool_scroll_box.add_child(btn)
		_tool_orbs[tid] = btn
		UITheme.set_orb_cooldown(btn, float(_tool_cooldowns.get(tid, 0.0)))

	if not has_selected and not first_id.is_empty():
		_selected_tool_id = first_id
	_set_selected_tool(_selected_tool_id)
	_update_tool_dock_width(orb_d)
	call_deferred("_sync_hud_geometry")


func _update_tool_dock_width(orb_d: float) -> void:
	var short_land: bool = _is_short_landscape_vp()
	var vp_w: float = LayoutManager.viewport_size.x
	var safe_l: float = float(LayoutManager.safe_area_insets.get("left", 0.0))
	var safe_r: float = float(LayoutManager.safe_area_insets.get("right", 0.0))
	var wide_hug: bool = (not short_land) and (vp_w >= 860.0)
	if _bot_panel != null:
		_bot_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if wide_hug else Control.SIZE_EXPAND_FILL
	if _tool_scroll != null:
		if wide_hug:
			var tool_count: int = maxi(1, _tool_orbs.size())
			var needed_tools_w: float = float(tool_count) * (orb_d + 16.0) + 16.0
			var needed_tabs_w: float = 5.0 * (orb_d + 8.0) + 16.0
			var max_dock_w: float = maxf(320.0, vp_w - safe_l - safe_r - 72.0)
			if _dock_is_low():
				max_dock_w -= _tab_row.custom_minimum_size.x + 22.0
				needed_tabs_w = 0.0
			_tool_scroll.custom_minimum_size = Vector2(clampf(maxf(needed_tools_w, needed_tabs_w), 200.0 if _dock_is_low() else 320.0, max_dock_w), orb_d + 28.0)
		else:
			_tool_scroll.custom_minimum_size = Vector2(0.0, orb_d + 28.0)


func _set_selected_tool(tid: String) -> void:
	_selected_tool_id = tid
	for k: String in _tool_orbs.keys():
		var ob: Button = _tool_orbs[k] as Button
		if ob != null:
			UITheme.set_orb_active(ob, k == tid, UITheme.ACCENT_GREEN)
	if _tool_info_lbl != null:
		var info: Dictionary = SpaceCatalogScript.get_tool(tid)
		if not info.is_empty():
			if _tool_info_icon != null:
				var ti_tex: Texture2D = AssetLib.icon(str(info.get("icon", "star")), 15)
				if ti_tex != null:
					_tool_info_icon.texture = ti_tex
			var cost: int = _tool_cost(info)
			var min_r: int = int(info.get("min_rank", 1))
			var cost_s: String = ("%d LM" % cost) if cost > 0 else "Gratis"
			var rank_s: String = (" · Ab Rang %d" % min_r) if min_r > 1 else ""
			var full: String = "%s (%s%s): %s" % [str(info["name"]), cost_s, rank_s, str(info.get("desc", ""))]
			_tool_info_lbl.text = "%s\n%s%s" % [str(info["name"]), cost_s, rank_s] if _is_upright_phone() else full
			_tool_info_row.set_meta("full", full)


func _set_status(msg: String) -> void:
	if _status_lbl != null:
		_status_lbl.text = msg
	_status_ms = Time.get_ticks_msec()


## Once a message has been read, the pill names the next concrete step again.
func _refresh_goal() -> void:
	if _status_lbl == null or Time.get_ticks_msec() - _status_ms < 5500:
		return
	var goal: String = _next_goal()
	if _status_lbl.text != goal:
		_status_lbl.text = goal


func _next_goal() -> String:
	if not _active_mission.is_empty():
		var prog: int = int(_active_mission.get("progress", 0))
		var targ: int = maxi(1, int(_active_mission.get("target", 1)))
		if prog >= targ:
			var giver: String = str(_active_mission.get("giver", "")).strip_edges()
			if not giver.is_empty():
				if giver != "Heimat" and giver != GameState.species_name and not _giver_has_system(giver):
					return "Ziel: Hol dir in der Heimat den Dank für „%s“ ab." % str(_active_mission.get("title", ""))
				return "Ziel: Hol dir bei %s den Dank für „%s“ ab." % [giver, str(_active_mission.get("title", ""))]
			return "Ziel: Hole dir in der Diplomatie die Belohnung für „%s“." % str(_active_mission.get("title", ""))
		return "Ziel: %s (%d/%d)" % [str(_active_mission.get("desc", "")), prog, targ]
	if _core_reached:
		return "Das Erste Leuchten brennt. Besiedle und verbünde die Galaxie."
	if not _song_open():
		var prog_list: Array[Dictionary] = _song_progress()
		var pick: Dictionary = prog_list[0]
		for st: Dictionary in prog_list:
			if int(st["notes"]) < int(pick["notes"]):
				pick = st
		return "Lied des Leuchtens %d/%d · %s: %s" % [mini(_song_total(), SpaceRulesScript.SONG_OPEN_TOTAL), SpaceRulesScript.SONG_OPEN_TOTAL, str(pick["name"]), str(pick["text"])]
	var rank: int = int(SpaceCatalogScript.get_rank_for_xp(_captain_xp).get("rank", 1))
	if rank < CORE_RANK:
		return "Ziel: Rang %d für den Galaxiekern (jetzt %d). Missionen bringen Erfahrung." % [CORE_RANK, rank]
	return "Der Kern ist offen: Öffne die Galaxie und flieg hin."


func _on_shared_world_event(event_text: String) -> void:
	var clean_text: String = event_text.strip_edges()
	if clean_text.is_empty():
		return
	if clean_text.length() > 140:
		clean_text = clean_text.substr(0, 140).strip_edges()
	_set_status("● %s" % clean_text)


func _record_space_terra_upgrade(p: Dictionary, new_raw_t: int, new_stab_t: int, anchor: Vector3) -> void:
	var peak_t: int = maxi(new_raw_t, new_stab_t)
	var prev_best: int = int(p.get("_best_t_score", 0))
	if peak_t <= prev_best:
		return
	p["_best_t_score"] = peak_t
	if GameState.record_challenge_progress("space_terra_boom", 1):
		AudioSynth.play_milestone()
		_spawn_world_float(anchor + Vector3(0.0, 0.7, 0.0), "Challenge!", UITheme.ACCENT_AMBER, 20)


func _record_space_empire_ally(empire_name: String, anchor: Vector3) -> void:
	if empire_name.is_empty() or empire_name == GameState.species_name or empire_name == "Unbesiedelt":
		return
	if _challenge_allied_empires.has(empire_name):
		return
	_challenge_allied_empires[empire_name] = true
	if GameState.record_challenge_progress("space_terra_boom", 1):
		AudioSynth.play_milestone()
		_spawn_world_float(anchor + Vector3(0.0, 0.7, 0.0), "Challenge!", UITheme.ACCENT_AMBER, 20)


func _get_space_challenge_chip_info() -> Dictionary:
	var list: Array[Dictionary] = GameState.get_weekly_challenges("space")
	for ch: Dictionary in list:
		if str(ch.get("id", "")) == "space_terra_boom":
			var title: String = str(ch.get("title", ch.get("name", "Terra-Boom")))
			var prog: int = int(ch.get("progress", ch.get("current", 0)))
			var goal: int = maxi(1, int(ch.get("target", ch.get("goal", 1))))
			var done: bool = bool(ch.get("completed", ch.get("done", prog >= goal)))
			return {
				"done": done,
				"tooltip": "Kapitäns-Rang · %s: %d/%d%s" % [title, mini(prog, goal), goal, " (Fertig)" if done else ""],
			}
	return {"done": false, "tooltip": "Kapitäns-Rang"}


func _update_hud() -> void:
	_refresh_goal()
	GloopHUD.update_stat_chip(_chip_sb, "%d LM" % GameState.sporebucks, UITheme.ACCENT_AMBER)

	var hp_ratio: float = _ship_hp / maxf(1.0, _ship_max_hp)
	var hull_col: Color = UITheme.ACCENT_GREEN if hp_ratio > 0.60 else (UITheme.ACCENT_AMBER if hp_ratio > 0.30 else UITheme.ACCENT_RED)
	GloopHUD.update_stat_chip(_chip_hull, "%d/%d" % [int(_ship_hp), int(_ship_max_hp)], hull_col)

	var sh_col: Color = UITheme.ACCENT_CYAN if _ship_shield >= 25.0 else UITheme.ACCENT_AMBER
	GloopHUD.update_stat_chip(_chip_shield, "%d" % int(_ship_shield), sh_col)
	GloopHUD.update_stat_chip(_chip_spice, "%d/%d" % [_spice_cargo, _spice_cargo_cap], UITheme.ACCENT_PURPLE)

	var rinfo: Dictionary = SpaceCatalogScript.get_rank_for_xp(_captain_xp)
	var ch_info: Dictionary = _get_space_challenge_chip_info()
	var rank_txt: String = "R%d %s · OK" % [int(rinfo["rank"]), str(rinfo["name"])] if bool(ch_info["done"]) else "R%d %s" % [int(rinfo["rank"]), str(rinfo["name"])]
	if rank_txt != _last_rank_chip_txt:
		_last_rank_chip_txt = rank_txt
		GloopHUD.update_stat_chip(_chip_rank, rank_txt, UITheme.ACCENT_GREEN)
	var ch_tip: String = str(ch_info["tooltip"])
	if ch_tip != _last_space_ch_tip:
		_last_space_ch_tip = ch_tip
		var rp: Control = _chip_rank.get("panel", null) as Control
		if rp != null:
			rp.tooltip_text = ch_tip

	var sys: Dictionary = _systems[_current_sys_idx]
	var p: Dictionary = _get_current_planet()
	var raw_t: int = compute_t_score(float(p["temp"]), float(p["atmo"]))
	var stab_t: int = compute_stabilized_t_score(p)

	if _planet_lbl != null:
		var enemy_str: String = (" · FEINDE: %d" % _enemies.size()) if not _enemies.is_empty() else ""
		_planet_lbl.text = "%s (%s, Bez.%d) · %s: Leben %d von 3 (möglich %d) · %s · Antrieb Lv.%d%s" % [
			str(sys["name"]),
			str(sys["owner"]),
			int(sys["relation"]),
			str(p["name"]),
			stab_t,
			raw_t,
			str(p["spice"]),
			_drive_level,
			enemy_str,
		]

	if _life_board != null:
		var chosen: Dictionary = SpaceCatalogScript.get_tool(_selected_tool_id)
		_life_board.show_planet(p, raw_t, stab_t, LifeHold.fit(_bio_hold, _bio_samples), chosen.get("shift", Vector2.ZERO))

	if _mission_lbl != null:
		if _active_mission.is_empty():
			_mission_lbl.text = ""
			_mission_lbl.visible = false
		else:
			_mission_lbl.visible = true
			_mission_lbl.text = "Mission: %s (%d/%d)" % [
				str(_active_mission["title"]),
				int(_active_mission.get("progress", 0)),
				int(_active_mission.get("target", 1)),
			]

	if _planet_lbl != null:
		_refresh_info_lines()

	if _radar != null:
		var sblips: Array[Dictionary] = []
		if _zoom_tier == ZoomTier.GALAXY:
			for s_i: Dictionary in _systems:
				var sp: Vector3 = s_i["pos"] as Vector3
				var col: Color = UITheme.ACCENT_RED if bool(s_i["hostile"]) else (UITheme.ACCENT_GREEN if str(s_i["owner"]) == GameState.species_name else UITheme.ACCENT_AMBER)
				sblips.append({"pos": Vector2(sp.x, sp.z), "color": col, "radius": 2.4})
			_radar.set_radar_data(Vector2(_ship_pos.x, _ship_pos.z), _ship.rotation.y, sblips, 55.0)
		elif _zoom_tier == ZoomTier.PLANET:
			for info: Dictionary in _planet_beacons:
				var place: Vector3 = (info["node"] as Node3D).global_position.normalized()
				sblips.append({"pos": _flight.on_radar(place), "color": UITheme.ACCENT_PURPLE if bool(info.get("is_geyser", false)) else UITheme.ACCENT_CYAN, "radius": 3.0})
			for en: Dictionary in _enemies:
				sblips.append({"pos": _flight.on_radar((en["node"] as Node3D).position.normalized()), "color": UITheme.ACCENT_RED, "radius": 3.5})
			_radar.set_radar_data(Vector2.ZERO, _flight.heading(), sblips, PI)
		else:
			var pls: Array = sys["planets"]
			for pl: Dictionary in pls:
				var pa: float = float(pl["orbit_ang"])
				var pr: float = float(pl["orbit_r"])
				sblips.append({"pos": Vector2(cos(pa) * pr, sin(pa) * pr), "color": UITheme.ACCENT_CYAN, "radius": 3.2})
			for en: Dictionary in _enemies:
				var ep: Vector3 = (en["node"] as Node3D).position
				sblips.append({"pos": Vector2(ep.x, ep.z), "color": UITheme.ACCENT_RED, "radius": 3.5})
			_radar.set_radar_data(Vector2(_ship_pos.x, _ship_pos.z), _ship.rotation.y, sblips, 24.0)

	for tid: String in _tool_orbs.keys():
		var tb: Button = _tool_orbs[tid] as Button
		if tb != null:
			UITheme.set_orb_cooldown(tb, float(_tool_cooldowns.get(tid, 0.0)))

	if _super_btn != null:
		UITheme.set_orb_cooldown(_super_btn, _superpower_cd)

	var geom_sig: String = "%d_%d_%d_%d" % [
		int(_bot_panel.size.y) if _bot_panel != null else 0,
		int(_eco_bar_panel.size.y) if (_eco_bar_panel != null and _eco_bar_panel.visible) else 0,
		int(_top_bar.size.y) if _top_bar != null else 0,
		int(_info_pill.size.y) if _info_pill != null else 0,
	]
	if geom_sig != _last_hud_geom_sig:
		_last_hud_geom_sig = geom_sig
		_sync_hud_geometry()


func _hud_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for c: Control in [_top_bar, _quick_orb_bar, _bot_panel, _eco_bar_panel, _radar, _info_pill, _visits.gift_row() if _visits != null else null, _bond.offer_row() if _bond != null else null]:
		if c != null and c.visible and c.size.x > 1.0 and c.size.y > 1.0:
			rects.append(c.get_global_rect())
	return rects


func _sync_hud_geometry() -> void:
	if not is_inside_tree():
		return
	var short_land: bool = _is_short_landscape_vp()
	var bot_h: float = (72.0 if short_land else 166.0)
	if _bot_panel != null and _bot_panel.size.y > 10.0:
		bot_h = _bot_panel.size.y
	var eco_h: float = 0.0
	if not short_land and _eco_bar_panel != null and _eco_bar_panel.visible:
		eco_h = (_eco_bar_panel.size.y if _eco_bar_panel.size.y > 10.0 else 54.0) + 6.0
	var clearance: float = bot_h + (12.0 if short_land else 14.0) + eco_h
	if not short_land and not _dock_is_low():
		clearance = maxf(168.0, clearance)
	if _radar_wrap != null:
		_radar_wrap.add_theme_constant_override("margin_bottom", int(round(clearance)))
	if TouchInput.is_gameplay_capture_enabled():
		TouchInput.set_joystick_bottom_clearance(clearance)
		TouchInput.set_hud_exclusion_rects(_hud_rects())


func _on_layout_changed(_info: Dictionary) -> void:
	if _root_margin != null:
		LayoutManager.apply_safe_margins(_root_margin, 8 if _is_short_landscape_vp() else 10)
	var gear_clear: int = LayoutManager.get_top_right_gear_clearance()
	if _top_margin != null:
		_top_margin.add_theme_constant_override("margin_right", gear_clear)
	_apply_responsive_hud_layout()
	if _finale_card != null:
		_update_finale_modal_layout()
	call_deferred("_sync_hud_geometry")
