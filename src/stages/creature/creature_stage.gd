extends Node3D

const MAX_FRIENDS: int = 12
## Seconds until a regular returns a visit.
const RETURN_VISIT: float = 100.0
const GameFeel: Script = preload("res://src/visual/game_feel.gd")
const MeshFuse: Script = preload("res://src/visual/mesh_fuse.gd")

const IslandBuilder = preload("res://src/stages/creature/island_world_builder.gd")
const Flight: Script = preload("res://src/stages/creature/creature_flight.gd")
const RhythmSocial = preload("res://src/stages/creature/rhythm_social_ui.gd")
const DreamPanel = preload("res://src/stages/creature/nest_dream.gd")

const ISLAND_RADIUS: float = IslandBuilder.ISLAND_RADIUS
const WORLD_SCALE: float = IslandBuilder.WORLD_SCALE
const GRAVITY: float = -23.0
const JUMP_IMPULSE: float = 9.8
const PACK_MAX_SIZE: int = 3
const UR_MUTATION_ORDER: Array[String] = ["ur_keen_eye", "ur_crystal_coat", "ur_apex_roar"]
const UR_MUTATION_LABELS: Dictionary = {
	"ur_keen_eye": "Adlerblick",
	"ur_crystal_coat": "Kristallpanzer",
	"ur_apex_roar": "Apex-Brüllen",
}
const ALL_BIOME_COUNT: int = 12
const UPGRADE_READY_DNA: int = 25
## Half the edge of the sea around the lands.
const EDGE: float = 1580.0

var _cam: Camera3D
var _cam_yaw: float = 0.0
var _cam_pitch: float = 0.33
var _cam_dist: float = 7.6
var _cam_lean: Vector3 = Vector3.ZERO
var _cam_focus: Vector3 = Vector3.INF
var _cam_yaw_now: float = 0.0
var _cam_pitch_now: float = 0.33
var _cam_dist_now: float = 7.6
var _look_idle: float = 10.0
var _run_time: float = 0.0
var _jump_buffer: float = 0.0
var _obstacles: Array[Vector4] = []

# The wide world
## Falls slower than this end without a sound, like stepping off a stone.
const LAND_HEARD: float = -3.0
## How deep a swimming creature lies in the water.
const SWIM_DRAFT: float = 0.62
const GIANT_HEARD: float = 42.0
const PACK_STEP_RANGE: float = 28.0
const PACK_STEP_NEAR_DB: float = -6.0
const PACK_STEP_FAR_DB: float = -20.0
const TRACE_DNA: int = 3
const POLLEN_SHARE: float = 0.35
var _world: WildWorld = null
var _life: WildLife = WildLife.new()
var _hunter: DeepHunter = null
var _wonders_found: Dictionary = {}
var _last_shore: Vector3 = Vector3.INF
var _map_view: WorldMapView = null
var _tap: TapWalk = null

# Environment & Day/Night
var _env: Environment
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _water_mat: Material
var _glow_mats: Array[StandardMaterial3D] = []
var _time_of_day: float = 0.30 # Start in bright morning
var _day_phase_name: String = "Morgen"

# Player physics & survival
var _player: Node3D
var _visit: NestVisit = null # At the nest of somebody met on the way.
var _help: FriendHelp
var _strike_marks: Array[StrikeMark] = []
var _hit_side: float = 1.0
var _friends: Array[Dictionary] = [] # {id, by, day, look} of everybody danced with; each has flowers at the own nest.
var _garland: Node3D = null
var _dance_news: Array[Dictionary] = [] # Dances others had with the own creature, not watched yet.
var _dance_mark: Node3D = null
var _dance_back: Array[Dictionary] = [] # Regulars who will return the visit: {id, by, wait}.
var _traces: Traces = null # Others on the ways they once took.
var _player_vel: Vector3 = Vector3.ZERO
var _player_vy: float = 0.0
var _is_grounded: bool = true
var _coyote_timer: float = 0.0
var _is_gliding: bool = false
var _jump_held: bool = false
var _flight: RefCounted = Flight.new()
var _flight_hint_shown: bool = false
var _player_hp: float = 120.0
var _player_max_hp: float = 120.0
var _hunger: float = 100.0
var _diet: String = "omnivore"
var _stats: Dictionary = {}
var _food_hint_cd: float = 0.0
var _damage_cd: float = 0.0
var _since_attack: float = 99.0

# Progression & modes
var _brain_progress: float = 0.0
var _instincts: Array[String] = []
var _lessons: Dictionary = {}
var _alpha_proof: bool = false
var _cap_hint_level: int = -1
var _run_closed: bool = false
var _social_score: int = 0
var _combat_score: int = 0
var _wheel_mode: String = "social" # "social" or "combat"
var _action_cd: float = 0.0

# Social Rhythm Mini-Game
var _rhythm: RefCounted = null
var _active_social_target: Dictionary = {}

# Nest & Migrations (35% and 70% Brain progress)
var _duel: CreatureDuel = null
var _duel_news: Array[Dictionary] = [] # Fights of others against the own creature, oldest first.
var _duel_mark: Node3D = null
var _nest_pos: Vector3 = Vector3.ZERO
var _nest_ring: Node3D
var _nest_aura_ring: MeshInstance3D = null
var _nest_fireflies: Array[Dictionary] = []
var _migration_stage: int = 0 # 0 = start, 1 = 35% triggered, 2 = 70% triggered
var _migration_active: bool = false
var _migration_target: Vector3 = Vector3.ZERO
var _migration_beacon: Node3D
var _nest_sites: Array[Vector2] = [
	Vector2(0.0, 0.0),
	Vector2(-15.0, -9.0) * WORLD_SCALE,
	Vector2(14.0, 5.0) * WORLD_SCALE,
]

# Living wildlife, atmosphere & tactile VFX
var _bird_flock: Array[Dictionary] = []
var _hatchlings: Array[Dictionary] = []
var _ambient_motes: Dictionary = {}
var _pollen_motes: CPUParticles3D = null
var _pollen_tex: ImageTexture = null
var _vfx_items: Array[Dictionary] = []
var _dust_timer: float = 0.0
var _splash_timer: float = 0.0
var _world_time: float = 0.0

# Campfire -> Tribal transition
var _campfire_node: Node3D
var _transitioning_to_tribal: bool = false
var _transition_timer: float = 0.0

# Herzstück endless loop, Alpha scaling, micro-run & mutations
var _micro_run_elapsed: float = 0.0
var _alpha_warn_cd: float = 0.0
var _alpha_was_near: bool = false
var _alpha_respawn_timer: float = 0.0
var _alphas_handled: int = 0
var _discovered_biomes: Dictionary = {}
var _has_new_part_for_editor: bool = false
var _last_rhythm_cue_rem: float = 0.0
var _rival_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _alpha_sites: Array[Vector2] = [
	Vector2(-15.0, 22.0) * WORLD_SCALE,
	Vector2(20.0, -18.0) * WORLD_SCALE,
	Vector2(-24.0, -16.0) * WORLD_SCALE,
]
var _alpha_spawn_idx: int = 0
var _rival_spawn_counter: int = 0

# Pack, Rivals, Collectibles
var _packmates: Array[Dictionary] = []
var _pack_combat_target: Dictionary = {}
var _pack_combat_timer: float = 0.0
var _step_budget: RefCounted = null
var _rivals: Array[Dictionary] = []
var _bone_piles: Array[Dictionary] = []
var _radar: GloopHUD.RadarMinimap = null
var _berries: Array[Dictionary] = []
var _meat_chunks: Array[Dictionary] = []

# HUD Controls
var _canvas: CanvasLayer
var _root_margin: MarginContainer
var _top_hud_margin: MarginContainer
var _top_bar: HFlowContainer
var _radar_anchor: MarginContainer
var _thumb_dock_margin: MarginContainer
var _thumb_dock: Control
var _dna_chip: Dictionary = {}
var _pack_chip: Dictionary = {}
var _biome_chip: Dictionary = {}
var _tally_chip: Dictionary = {}
var _run_chip: Dictionary = {}
var _hp_chip: Dictionary = {}
var _brain_chip: Dictionary = {}
var _hunger_chip: Dictionary = {}
var _quest_card: PanelContainer
var _status_lbl: Label
var _migration_panel: PanelContainer
var _migration_lbl: Label
var _threat: ThreatPill
var _boss_bar: BossBar
var _mate_btn: Button
var _editor_btn: Button
var _evolve_btn: Button
var _dream_btn: Button
var _dream: DreamPanel = null
var _wheel_toggle_btn: Button
var _jump_btn: Button
var _wheel_buttons: Array[Button] = []
var _tribal_unlocked_in_dock: bool = false
var _dream_in_dock: bool = false
var _last_is_narrow: bool = false
var _last_short_land: bool = false
var _last_hp_pct: int = -1
var _last_brain_pct: int = -1
var _last_hunger_pct: int = -1
var _last_run_sec: int = -1
var _last_stay_tier: int = -1
var _last_editor_pulse: bool = false
var _last_mate_pulse: bool = false
var _last_dream_near: int = -1


static func island_height(x: float, z: float) -> float:
	return IslandBuilder.sample_height(x, z)


static func compute_creature_trait(social_pts: int, combat_pts: int) -> int:
	var total: int = social_pts + combat_pts
	if total <= 0:
		return GameState.TraitColor.BLUE
	var ratio: float = float(combat_pts) / float(total)
	if ratio >= 0.62:
		return GameState.TraitColor.RED
	elif ratio <= 0.38:
		return GameState.TraitColor.GREEN
	return GameState.TraitColor.BLUE


## Everything is in place; before that nothing may run, see StageBreath.
var built: bool = false


func _ready() -> void:
	GameState.current_stage = GameState.Stage.CREATURE
	GameState.start_micro_run("creature")

	_rival_rng.seed = 2026 + maxi(0, GameState.creature_stay_tier) * 17
	_rhythm = RhythmSocial.new()
	_step_budget = AudioSynth.make_step_budget()
	await _build_island_world()
	await _spawn_player_and_pack()
	await _spawn_ecosystem()
	_build_ui()
	await StageBreath.pause()
	_tap = TapWalk.new()
	add_child(_tap)
	_tap.setup(_canvas)
	_tap.bite_wanted.connect(_on_bite_wanted)
	_tap.sing_wanted.connect(func() -> void:
		_wheel_mode = "social"
		_refresh_wheel_buttons()
	)
	_tap.duel_wanted.connect(_start_duel)
	_restore_run()
	await StageBreath.pause()

	if GameState.has_milestone("creature_complete"):
		_tribal_unlocked_in_dock = true
		if _campfire_node == null:
			_spawn_tribal_campfire(true)
		_rebuild_thumb_dock()
	elif _dream_due():
		_dream_in_dock = true
		_rebuild_thumb_dock()

	_check_biome_discovery(true)

	LayoutManager.layout_changed.connect(_on_layout_changed)
	_on_layout_changed(LayoutManager.get_layout_info())

	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and swm.has_signal("world_event_received") and not swm.is_connected("world_event_received", _on_world_event):
		swm.connect("world_event_received", _on_world_event)
	_traces = Traces.new()
	_traces.setup("creature", _player, func(x: float, z: float) -> float: return _footing(island_height(x, z)), _can_stand)
	_traces.greeted.connect(_on_trace_greeted)
	_traces.called.connect(func(kind: String, at: Vector3) -> void: _spawn_social_vfx(at + Vector3(0.0, 1.9, 0.0), kind, 2, false))
	add_child(_traces)
	_visit = NestVisit.new()
	_visit.setup(_player, func(x: float, z: float) -> float: return _footing(island_height(x, z)), _can_stand, _is_room_for_nest, _canvas)
	_visit.said.connect(_set_status)
	_visit.danced.connect(func(kind: String, at: Vector3, strong: bool) -> void: _spawn_social_vfx(at + Vector3(0.0, 1.9, 0.0), kind, 4 if strong else 2, strong))
	_visit.finished.connect(_on_dance_finished)
	_visit.film_over.connect(_on_dance_film_over)
	add_child(_visit)
	_traces.met.connect(_on_trace_met)
	_help = FriendHelp.new()
	_help.setup(_player, func(x: float, z: float) -> float: return _footing(island_height(x, z)), _can_stand)
	_help.said.connect(_on_help_said)
	_help.struck.connect(_on_help_struck)
	_help.cheered.connect(_on_help_cheered)
	add_child(_help)
	_strike_marks.clear()
	for i: int in range(3):
		_strike_marks.append(StrikeMark.new())
		add_child(_strike_marks[i])
	_show_garland()
	_ask_duels()
	add_to_group("stage_run")
	TouchInput.set_gameplay_capture(true)
	TouchInput.pinch_zoom.connect(_on_pinch)
	TouchInput.orbit_drag.connect(_on_orbit)
	TouchInput.world_tap.connect(_on_world_tap)
	PadInput.pad_button.connect(_on_pad_button)
	built = true


## Everything the player has built up in this phase, as plain values.
func store_run() -> void:
	if _run_closed or _player == null or not is_instance_valid(_player):
		return
	var rivals: Array = []
	for i: int in range(mini(_rivals.size(), START_RIVALS)):
		var r: Dictionary = _rivals[i]
		rivals.append({
			"allied": bool(r["allied"]),
			"extinct": bool(r["extinct"]),
			"in_pack": bool(r.get("in_pack", false)),
			"hp": float(r["hp"]) / maxf(1.0, float(r["max_hp"])),
			"ally": float(r["ally_progress"]),
			"duel": bool(r.get("duelled", false)),
		})
	var bones: Array = []
	for bp: Dictionary in _bone_piles:
		bones.append(str(bp.get("part_id", "")))
	var own_mates: int = 0
	for pd: Dictionary in _packmates:
		if bool(pd.get("own", false)):
			own_mates += 1
	GameState.set_stage_run(GameState.Stage.CREATURE, {
		"brain": _brain_progress,
		"instincts": _instincts.duplicate(),
		"lessons": _lessons.duplicate(),
		"proof": _alpha_proof,
		"social": _social_score,
		"combat": _combat_score,
		"migration": _migration_stage,
		"migrating": _migration_active,
		"alphas": _alphas_handled,
		"pos": [_player.position.x, _player.position.z],
		"hp": _player_hp / maxf(1.0, _player_max_hp),
		"hunger": _hunger,
		"mode": _wheel_mode,
		"new_part": _has_new_part_for_editor,
		"own_mates": own_mates,
		"rivals": rivals,
		"bones": bones,
		"wonders": _wonders_found.keys(),
		"herds": _life.fates.duplicate(),
		"biomes": _discovered_biomes.keys(),
		"friends": _friends.map(func(f: Dictionary) -> Array: return [f["id"], f["by"], f["day"], f["look"]]),
		"dance_back": _dance_back.map(func(b: Dictionary) -> Array: return [b["id"], b["by"]]),
	})


func _restore_run() -> void:
	var run: Dictionary = GameState.get_stage_run(GameState.Stage.CREATURE)
	if run.is_empty():
		return
	_brain_progress = clampf(float(run.get("brain", 0.0)), 0.0, 1.0)
	_instincts.clear()
	_lessons.clear()
	_alpha_proof = false
	_cap_hint_level = -1
	if run.has("instincts"):
		var raw_inst: Variant = run.get("instincts", [])
		if raw_inst is Array:
			for item: Variant in raw_inst as Array:
				var iid: String = str(item)
				if CreatureRules.INSTINCTS.has(iid) and not _instincts.has(iid) and _instincts.size() < CreatureRules.DREAMS:
					_instincts.append(iid)
		var raw_lessons: Variant = run.get("lessons", {})
		if raw_lessons is Dictionary:
			for lk: Variant in (raw_lessons as Dictionary):
				var lkey: String = str(lk)
				var times: Variant = (raw_lessons as Dictionary)[lk]
				if CreatureRules.LESSONS.has(lkey) and (times is int or times is float):
					_lessons[lkey] = maxi(0, int(times))
		var raw_proof: Variant = run.get("proof", false)
		_alpha_proof = raw_proof is bool and bool(raw_proof)
	else:
		# Legacy save from before dreams existed.
		var owed: int = CreatureRules.dreams_owed(_brain_progress)
		for di: int in range(mini(owed, CreatureRules.DREAM_PAIRS.size())):
			var pair: Array = CreatureRules.DREAM_PAIRS[di]
			if not pair.is_empty():
				_instincts.append(str(pair[0]))
		if GameState.has_milestone("creature_complete") or _brain_progress >= 1.0:
			_alpha_proof = true
	if GameState.has_milestone("creature_complete"):
		_alpha_proof = true
	_social_score = maxi(0, int(run.get("social", 0)))
	_combat_score = maxi(0, int(run.get("combat", 0)))
	_alphas_handled = maxi(0, int(run.get("alphas", 0)))
	_hunger = clampf(float(run.get("hunger", 100.0)), 10.0, 100.0)
	_refresh_max_hp(false)
	_player_hp = clampf(float(run.get("hp", 1.0)), 0.2, 1.0) * _player_max_hp
	_has_new_part_for_editor = bool(run.get("new_part", false))

	var stage_idx: int = clampi(int(run.get("migration", 0)), 0, _nest_sites.size() - 1)
	var migrating: bool = bool(run.get("migrating", false)) and stage_idx > 0
	var nest_idx: int = stage_idx - 1 if migrating else stage_idx
	if nest_idx > 0:
		var site: Vector2 = _nest_sites[nest_idx]
		_settle_nest(Vector3(site.x, maxf(0.8, island_height(site.x, site.y)), site.y))
	_migration_stage = stage_idx
	if migrating:
		_start_migration(stage_idx)

	for _i: int in range(clampi(int(run.get("own_mates", 2)), 2, PACK_MAX_SIZE) - 2):
		_spawn_packmate(GameState.active_creature_dna, _nest_pos + Vector3(0.0, 0.0, -2.4))
	var saved_rivals: Variant = run.get("rivals", [])
	if saved_rivals is Array:
		for i: int in range(mini((saved_rivals as Array).size(), _rivals.size())):
			var sr: Variant = (saved_rivals as Array)[i]
			var r: Dictionary = _rivals[i]
			# A tamed or beaten alpha is always followed by a stronger one, so it stays fresh.
			if not (sr is Dictionary) or bool(r["is_alpha"]):
				continue
			var srd: Dictionary = sr as Dictionary
			r["hp"] = clampf(float(srd.get("hp", 1.0)), 0.0, 1.0) * float(r["max_hp"])
			r["ally_progress"] = clampf(float(srd.get("ally", 0.0)), 0.0, 100.0)
			r["duelled"] = bool(srd.get("duel", false))
			var rn: Node3D = r["node"] as Node3D
			if bool(srd.get("extinct", false)):
				r["extinct"] = true
				rn.visible = false
			elif bool(srd.get("allied", false)):
				r["allied"] = true
				_show_rival_as_friend(r)
				if bool(srd.get("in_pack", false)):
					r["in_pack"] = true
					_spawn_packmate(r["dna"] as Dictionary, _nest_pos + Vector3(1.5, 0.0, -2.0), false)
	_scale_all_rivals()

	var bones_left: Variant = run.get("bones", null)
	if bones_left is Array:
		var keep: Array[Dictionary] = []
		for bp: Dictionary in _bone_piles:
			if (bones_left as Array).has(str(bp.get("part_id", ""))):
				keep.append(bp)
			else:
				(bp["node"] as Node3D).queue_free()
		_bone_piles = keep

	var seen_wonders: Variant = run.get("wonders", [])
	if seen_wonders is Array:
		for w: Dictionary in Wonders.LIST:
			if (seen_wonders as Array).has(w["id"]):
				_wonders_found[w["id"]] = true
	var herds: Variant = run.get("herds", {})
	if herds is Dictionary:
		for key: Variant in herds as Dictionary:
			_life.fates[str(key)] = clampi(int((herds as Dictionary)[key]), 0, 2)
	var seen_biomes: Variant = run.get("biomes", [])
	if seen_biomes is Array:
		for b: Variant in seen_biomes as Array:
			_discovered_biomes[int(b)] = true

	_restore_friends(run)
	var pos: Variant = run.get("pos", null)
	if pos is Array and (pos as Array).size() == 2:
		var px: float = clampf(float((pos as Array)[0]), Continent.CENTER.x - EDGE, Continent.CENTER.x + EDGE)
		var pz: float = clampf(float((pos as Array)[1]), Continent.CENTER.y - EDGE, Continent.CENTER.y + EDGE)
		if not is_finite(px) or not is_finite(pz) or island_height(px, pz) < DeepHunter.DEEP:
			px = _nest_pos.x
			pz = _nest_pos.z + 2.4
		_player.position = Vector3(px, maxf(IslandBuilder.WATER_LEVEL, island_height(px, pz)), pz)
		_cam.look_at_from_position(_player.position + Vector3(0.0, 6.0, 10.5), _player.position + Vector3(0.0, 1.0, 0.0))
		for pd: Dictionary in _packmates:
			var mn: Node3D = pd["node"] as Node3D
			mn.position = _player.position + Vector3(randf_range(-2.4, 2.4), 0.0, -2.2)
	if str(run.get("mode", "social")) == "combat":
		_wheel_mode = "combat"
		_refresh_wheel_buttons()


func _exit_tree() -> void:
	Continent.release_maps()
	FloraKit.set_land({})
	GameFeel.set_view_line(Vector3.ZERO, Vector3.ZERO, 0.0)
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and swm.has_signal("world_event_received") and swm.is_connected("world_event_received", _on_world_event):
		swm.disconnect("world_event_received", _on_world_event)
	if _pollen_motes != null and is_instance_valid(_pollen_motes):
		_pollen_motes.emitting = false
	_pollen_motes = null
	_pollen_tex = null
	_nest_aura_ring = null
	_nest_fireflies.clear()
	TouchInput.set_hud_exclusion_rects([])
	TouchInput.set_joystick_bottom_clearance(0.0)
	TouchInput.set_gameplay_capture(false)


func _build_island_world() -> void:
	var keep_clear: Array[Vector2] = []
	keep_clear.append_array(_nest_sites)
	keep_clear.append_array(_alpha_sites)
	for e: Dictionary in ENCOUNTERS:
		keep_clear.append((e["pos"] as Vector2) * WORLD_SCALE)
	for spot: Vector2 in BONE_SPOTS + Flight.UPDRAFT_SITES:
		keep_clear.append(spot * WORLD_SCALE)
	var world_data: Dictionary = await IslandBuilder.build_world(self, keep_clear)
	_env = world_data.get("env", null) as Environment
	_world = world_data.get("world", null) as WildWorld
	_sun = world_data.get("sun", null) as DirectionalLight3D
	_moon = world_data.get("moon", null) as DirectionalLight3D
	_water_mat = world_data.get("water_mat", null) as Material

	var raw_glow: Variant = world_data.get("glow_mats", [])
	if raw_glow is Array:
		for gm: Variant in raw_glow:
			if gm is StandardMaterial3D:
				_glow_mats.append(gm as StandardMaterial3D)

	var raw_berries: Variant = world_data.get("berries", [])
	if raw_berries is Array:
		for b: Variant in raw_berries:
			if b is Dictionary:
				_berries.append(b as Dictionary)

	_obstacles.assign(world_data.get("obstacles", []))

	_hunter = DeepHunter.new()
	add_child(_hunter)
	await StageBreath.pause()

	_cam = Camera3D.new()
	_cam.fov = 58.0
	_cam.far = 5200.0
	_cam.near = 0.15
	add_child(_cam)

	# Initial home nest at center plateau
	var start_site: Vector2 = _nest_sites[0]
	_nest_pos = Vector3(start_site.x, island_height(start_site.x, start_site.y), start_site.y)
	_nest_ring = IslandBuilder.make_creature_nest(_nest_pos, 1.15, Color(0.55, 0.38, 0.20), false, _glow_mats)
	add_child(_nest_ring)
	_attach_home_nest_aura(_nest_ring)
	await StageBreath.pause()

	_flight.build(self, func(x: float, z: float) -> float: return maxf(IslandBuilder.WATER_LEVEL, island_height(x, z)))
	await StageBreath.pause()

	# Living sky flock & day/night ambient motes
	_bird_flock = IslandBuilder.spawn_bird_flock(self, 7)
	_ambient_motes = IslandBuilder.build_ambient_motes(self)

	_day_phase_name = IslandBuilder.update_day_night(_time_of_day, _env, _sun, _moon, _water_mat, _glow_mats)


func _spawn_player_and_pack() -> void:
	_player = PartMeshFactory.build_creature_actor(GameState.active_creature_dna)
	MeshFuse.fuse_creature(_player)
	_player.position = _nest_pos + Vector3(0.0, 0.0, 2.4)
	_player.position.y = maxf(IslandBuilder.WATER_LEVEL, island_height(_player.position.x, _player.position.z))
	add_child(_player)
	(_player.get_node("ProceduralAnimator") as ProceduralAnimator).stepped.connect(_on_step)
	await StageBreath.pause()

	_stats = CreatureDNA.compute_stats(GameState.active_creature_dna)
	_flight.set_stats(_stats)
	_diet = str(_stats.get("diet", "omnivore"))
	_refresh_max_hp(true)
	_hunger = 100.0

	# Position camera cleanly after adding it to the tree
	_cam.look_at_from_position(_player.position + Vector3(0.0, 6.0, 10.5), _player.position + Vector3(0.0, 1.0, 0.0))

	# 2 friendly starting packmates
	for i: int in range(2):
		_spawn_packmate(GameState.active_creature_dna, _nest_pos + Vector3(-2.0 + float(i) * 4.0, 0.0, -1.4))
		await StageBreath.pause()

	# 3 playful hopping baby hatchlings near the home nest
	_spawn_hatchlings()
	await StageBreath.pause()

	# Lightweight ambient pollen & sunbeam mote field around player
	_build_ambient_pollen_field()


## Relatives have the same body in another shade, so the own creature stands out among them.
static func kin_dna(dna: Dictionary, i: int) -> Dictionary:
	var out: Dictionary = dna.duplicate(true)
	if out.get("colors") is Dictionary:
		var colors: Dictionary = out["colors"]
		for key: String in ["base", "coat"]:
			var tone: Color = Color.from_string(str(colors.get(key, "")), Color.TRANSPARENT)
			if tone.a <= 0.0:
				continue
			# A light coat gets darker, a dark one lighter.
			var turn: float = [0.055, 0.12, -0.055][i % 3]
			var value: float = tone.v * (0.68 - 0.06 * float(i % 3)) if tone.v > 0.45 else tone.v + 0.25
			colors[key] = "#" + Color.from_hsv(fposmod(tone.h + turn, 1.0), minf(1.0, tone.s * 1.05), value).to_html(false)
	return out


func _spawn_packmate(dna: Dictionary, pos: Vector3, own: bool = true) -> void:
	if _packmates.size() >= PACK_MAX_SIZE:
		return
	var mate: Node3D = PartMeshFactory.build_creature_actor(kin_dna(dna, _packmates.size()) if own else dna)
	MeshFuse.fuse_creature(mate)
	if mate == null or not is_instance_valid(mate):
		return
	mate.scale = Vector3.ONE * (0.78 - 0.05 * float(_packmates.size() % 3) if own else 0.85)
	var safe_pos: Vector3 = pos if pos.is_finite() else _nest_pos
	var my: float = maxf(IslandBuilder.WATER_LEVEL, island_height(safe_pos.x, safe_pos.z))
	mate.position = Vector3(safe_pos.x, my, safe_pos.z)
	add_child(mate)
	var pd: Dictionary = {
		"node": mate,
		"attack_cd": 0.0,
		"vy": 0.0,
		"own": own,
		"step_cb": Callable(),
	}
	_packmates.append(pd)
	_sync_pack_step(pd)


func _refresh_max_hp(fill_full: bool = false) -> void:
	var prev_max: float = _player_max_hp if is_finite(_player_max_hp) else 120.0
	var bonuses: Dictionary = GameState.get_consequence_passive_bonuses()
	var ur_bonuses: Dictionary = GameState.get_ur_mutation_bonuses()
	var hp_mult_raw: float = float(bonuses.get("health_mult", 1.0))
	var hp_mult: float = maxf(0.1, hp_mult_raw) if is_finite(hp_mult_raw) else 1.0
	if _has_instinct("hide"):
		hp_mult *= 1.25
	var hp_bonus_raw: float = float(ur_bonuses.get("hp_bonus", 0.0))
	var hp_bonus: float = hp_bonus_raw if is_finite(hp_bonus_raw) else 0.0
	var base_hp_raw: float = float(_stats.get("health", 80))
	var base_hp: float = maxf(1.0, base_hp_raw) if is_finite(base_hp_raw) else 80.0
	_player_max_hp = maxf(1.0, (base_hp + 45.0 + hp_bonus) * hp_mult)
	if fill_full or not is_finite(_player_hp):
		_player_hp = _player_max_hp
	elif _player_max_hp > prev_max:
		_player_hp = minf(_player_max_hp, _player_hp + (_player_max_hp - prev_max))
	else:
		_player_hp = clampf(_player_hp, 0.0, _player_max_hp)


func _grant_dna(base_amount: int, is_alpha: bool = false) -> int:
	if base_amount <= 0:
		return 0
	var ur_bonuses: Dictionary = GameState.get_ur_mutation_bonuses()
	var dna_mult_raw: float = float(ur_bonuses.get("dna_mult", 1.0))
	var dna_mult: float = maxf(0.1, dna_mult_raw) if is_finite(dna_mult_raw) else 1.0
	var amount: int = maxi(1, int(round(float(base_amount) * dna_mult)))
	GameState.add_dna(amount)
	GameState.advance_micro_run(0.0, amount, is_alpha)
	return amount


func _get_sense_radius() -> float:
	var bonuses: Dictionary = GameState.get_consequence_passive_bonuses()
	var ur_bonuses: Dictionary = GameState.get_ur_mutation_bonuses()
	var sense_mult: float = float(bonuses.get("sense_mult", 1.0)) * float(ur_bonuses.get("sense_mult", 1.0))
	var base_sense: float = float(_stats.get("sense_radius", 46.0))
	var rad: float = clampf(maxf(38.0, base_sense) * sense_mult, 42.0, 96.0)
	if _has_instinct("nose"):
		rad *= 1.4
	return rad


func _get_vision_tier() -> int:
	return maxi(0, int(_stats.get("vision_tier", 1)))


func _format_creator_tag(creator: String) -> String:
	var c: String = creator.strip_edges()
	if c.is_empty():
		return ""
	return c if c.begins_with("@") else ("@" + c)


func _spawn_rival_entry(p2: Vector2, role: String, diet_hint: String, seed_idx: int) -> Dictionary:
	var rx: float = p2.x
	var rz: float = p2.y
	var ry: float = maxf(0.85, island_height(rx, rz))

	var is_epic: bool = (role == "epic")
	var is_alpha: bool = (role == "alpha")
	var is_rogue: bool = (role == "rogue")
	var stay_tier: int = maxi(0, GameState.creature_stay_tier)

	var diet: String = diet_hint
	var dna: Dictionary = {}
	var creator: String = ""
	var online_handle: String = ""
	var is_community: bool = false
	var is_online_player: bool = false
	var online_id: String = ""
	var base_name: String = ""

	if not is_epic:
		var slot_idx: int = _rival_spawn_counter
		_rival_spawn_counter += 1
		var swm: Node = get_node_or_null("/root/SharedWorldManager")
		if swm != null and bool(swm.get("is_online")) and swm.has_method("pick_stage_rival"):
			var online_pick_v: Variant = swm.call("pick_stage_rival", "creature", slot_idx)
			if online_pick_v is Dictionary and not (online_pick_v as Dictionary).is_empty():
				var online_pick: Dictionary = online_pick_v as Dictionary
				is_online_player = true
				online_id = str(online_pick.get("player_id", ""))
				var o_dna_v: Variant = online_pick.get("dna", {})
				if o_dna_v is Dictionary and not (o_dna_v as Dictionary).is_empty():
					dna = (o_dna_v as Dictionary).duplicate(true)
				var o_diet: String = str(online_pick.get("diet", ""))
				if not o_diet.is_empty():
					diet = o_diet
				online_handle = str(online_pick.get("handle", "")).strip_edges()
				creator = online_handle
				base_name = str(online_pick.get("species_name", "")).strip_edges()
		# Most nests hold a species of their own, the rest come from the Gloopedia.
		if not is_online_player and _rival_rng.randf() < POLLEN_SHARE:
			var pick: Dictionary = PollenManager.pick_random_rival("creature", _rival_rng)
			var pick_dna_v: Variant = pick.get("dna", {})
			if pick_dna_v is Dictionary and not (pick_dna_v as Dictionary).is_empty():
				dna = (pick_dna_v as Dictionary).duplicate(true)
			var pick_diet: String = str(pick.get("diet", ""))
			if not pick_diet.is_empty():
				diet = pick_diet
			creator = str(pick.get("creator", ""))
			is_community = bool(pick.get("is_community", false))
			base_name = str(pick.get("species_name", ""))

	if dna.is_empty():
		dna = CreatureDNA.generate_random_species(500 + seed_idx * 41, "creature", diet)
	if base_name.is_empty():
		base_name = str(dna.get("name", "Wildling"))

	var actor: Node3D = PartMeshFactory.build_creature_actor(dna)
	MeshFuse.fuse_creature(actor)
	var sc: float = 1.0
	if is_epic:
		sc = 2.75
	elif is_rogue:
		sc = 1.52
	elif is_alpha:
		sc = 1.38 + minf(0.45, float(stay_tier) * 0.08)
	actor.scale = Vector3.ONE * sc
	actor.position = Vector3(rx, ry, rz)
	add_child(actor)

	# Crown & aura on Alpha-Räuber
	var crown_node: Node3D = null
	if is_alpha:
		crown_node = IslandBuilder.make_alpha_crown()
		# On top of the head, wherever this body plan carries it.
		var nose: Dictionary = (dna.get("spine_nodes", [{}]) as Array)[0]
		var nose_at: Array = nose.get("pos", [0.0, 1.2, 0.25])
		var brow: Vector3 = Vector3(0.0, float(nose_at[1]) + float(nose.get("radius", 0.4)) + 0.10, float(nose_at[2]))
		var body: Node3D = actor.get_node("BodyRoot")
		var eyes: Array[Node] = body.get_children().filter(func(n: Node) -> bool: return n is Node3D and str(n.get_meta("part_id", "")).contains("eye"))
		if not eyes.is_empty():
			var top_eye: Vector3 = (eyes[0] as Node3D).position
			for eye: Node3D in eyes:
				top_eye = eye.position if eye.position.y > top_eye.y else top_eye
			brow = Vector3(0.0, top_eye.y + 0.24, top_eye.z - 0.10)
		crown_node.position = brow
		# On the moving body, so that it goes along with a bite.
		body.add_child(crown_node)

	var top: float = IslandBuilder.top_of(actor)

	# Nest / Aura ring
	var nring: Node3D = null
	var sp_aura: MeshInstance3D = null
	var sp_aura_mat: StandardMaterial3D = null
	if not is_epic and not is_rogue:
		var ncol: Color = Color(0.95, 0.35, 0.32) if diet == "carnivore" else Color(0.96, 0.82, 0.32)
		var n_sc: float = 0.85
		if is_alpha:
			ncol = Color(1.0, 0.62, 0.16)
			n_sc = 1.08
		nring = IslandBuilder.make_creature_nest(Vector3(rx, ry, rz), n_sc, ncol, true, _glow_mats)
		add_child(nring)
		var aura_col: Color = Color(1.0, 0.62, 0.18, 0.38) if is_alpha else (Color(0.96, 0.34, 0.34, 0.34) if diet == "carnivore" else Color(0.96, 0.84, 0.34, 0.30))
		var sp_mesh: TorusMesh = TorusMesh.new()
		sp_mesh.inner_radius = 2.10 * n_sc
		sp_mesh.outer_radius = 2.15 * n_sc
		sp_mesh.rings = 28
		sp_mesh.ring_segments = 8
		sp_aura_mat = StandardMaterial3D.new()
		sp_aura_mat.albedo_color = aura_col
		sp_aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sp_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sp_aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sp_aura_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		sp_aura_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		sp_aura = MeshInstance3D.new()
		sp_aura.name = "SpeciesNestAuraRing"
		sp_aura.mesh = sp_mesh
		sp_aura.material_override = sp_aura_mat
		sp_aura.position = Vector3(0.0, 0.36, 0.0)
		sp_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nring.add_child(sp_aura)
	elif is_rogue:
		# Floating violet aura ring on the Rogue
		var r_aura: MeshInstance3D = IslandBuilder.make_nest_ring(Vector3(0.0, 0.15, 0.0), Color(0.75, 0.35, 0.98), 0.9, 1.15)
		actor.add_child(r_aura)

	var creator_tag: String = ""
	if is_online_player:
		creator_tag = ("● %s" % online_handle) if not online_handle.is_empty() else ""
	elif is_community:
		creator_tag = _format_creator_tag(creator)
	var display_name: String = base_name
	if is_epic:
		display_name = "Epischer " + base_name
	elif is_alpha:
		display_name = "Alpha-" + base_name + " T%d" % (stay_tier + 1)
	elif is_rogue:
		display_name = "Einzelgänger " + base_name
	if not creator_tag.is_empty():
		display_name += (" · " + creator_tag) if is_online_player else (" " + creator_tag)

	# World nametag for online players, community rivals & crowned Alphas
	var name_tag: Label3D = null
	if is_alpha or is_online_player or not creator_tag.is_empty():
		var tag_col: Color = Color(0.36, 0.98, 0.84) if is_online_player else (UITheme.ACCENT_AMBER if is_alpha else UITheme.ACCENT_CYAN)
		name_tag = IslandBuilder.make_world_name_tag(display_name, tag_col)
		name_tag.position = Vector3(0.0, top + 0.22, 0.0)
		name_tag.visible = false
		actor.add_child(name_tag)

	var base_hp: float = 380.0
	var base_dmg: float = 14.0
	if is_epic:
		base_hp = 1500.0
		base_dmg = 34.0
	elif is_rogue:
		base_hp = 540.0
		base_dmg = 19.0
	elif is_alpha:
		base_hp = 520.0 * (1.0 + float(stay_tier) * 0.35)
		base_dmg = 20.0 * (1.0 + float(stay_tier) * 0.22)
	base_hp *= GameState.get_difficulty_health_mult()
	base_dmg *= GameState.get_difficulty_damage_mult()
	var lvl: int = _brain_level()
	var max_hp: float = base_hp * CreatureRules.rival_hp(lvl)
	var atk_dmg: float = base_dmg * CreatureRules.rival_damage(lvl)

	var entry: Dictionary = {
		"node": actor,
		"dna": dna,
		"ring": nring,
		"nest_aura": sp_aura,
		"nest_aura_mat": sp_aura_mat,
		"crown": crown_node,
		"name_tag": name_tag,
		"top": top,
		"wind": 0.0,
		"home": Vector3(rx, ry, rz),
		"name": display_name,
		"creator": creator_tag,
		"is_community": is_community,
		"is_online_player": is_online_player,
		"player_id": online_id,
		"role": role,
		"diet": diet,
		"is_epic": is_epic,
		"is_alpha": is_alpha,
		"is_rogue": is_rogue,
		"stay_tier_spawned": stay_tier,
		"base_hp": base_hp,
		"base_dmg": base_dmg,
		"hp": max_hp,
		"max_hp": max_hp,
		"attack_dmg": atk_dmg,
		"ally_progress": 0.0,
		"allied": false,
		"extinct": false,
		"wander_ang": _rival_rng.randf_range(0.0, TAU),
		"attack_cd": 0.0,
		"aggro_timer": 0.0,
	}
	if is_epic:
		(actor.get_node("ProceduralAnimator") as ProceduralAnimator).stepped.connect(_on_giant_step.bind(actor))
	else:
		FloraKit.limit_range(actor, 80.0)
		if nring != null:
			FloraKit.limit_range(nring, 100.0)
	_rivals.append(entry)
	return entry


## Each attack leans on its own body stat: damage = base + stat * per_stat.
const ATTACKS: Array[Dictionary] = [
	{"id": "bite", "reach": 4.2, "base": 20.0, "per_stat": 6.0, "cd": 0.50},
	{"id": "strike", "reach": 4.9, "base": 13.0, "per_stat": 6.0, "cd": 0.80},
	{"id": "spit", "reach": 11.0, "base": 9.0, "per_stat": 5.0, "cd": 1.40},
	{"id": "charge", "reach": 6.6, "base": 15.0, "per_stat": 6.0, "cd": 2.40},
]
const MATE_COST: int = 35
const NEST_RANGE: float = 9.0

var _attack_cds: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _shake: float = 0.0
var _status_ms: int = 0

## Encounters placed at the start; later alphas are appended behind them.
const START_RIVALS: int = 11


# 8 normal nests, 1 alpha, 1 wandering rogue and 1 giant. New ones go to the end: saves count on the order.
const ENCOUNTERS: Array[Dictionary] = [
	{"pos": Vector2(18.0, -12.0), "role": "normal", "diet": "herbivore"},
	{"pos": Vector2(-22.0, -12.0), "role": "normal", "diet": "herbivore"},
	{"pos": Vector2(22.0, 22.0), "role": "normal", "diet": "carnivore"},
	{"pos": Vector2(-4.0, -24.0), "role": "normal", "diet": "carnivore"},
	{"pos": Vector2(-15.0, 22.0), "role": "alpha", "diet": "carnivore"},
	{"pos": Vector2(-26.0, 5.0), "role": "rogue", "diet": "omnivore"},
	{"pos": Vector2(34.0, -4.0), "role": "epic", "diet": "carnivore"},
	{"pos": Vector2(5.0, 36.0), "role": "normal", "diet": "herbivore"},
	{"pos": Vector2(-36.0, -4.0), "role": "normal", "diet": "omnivore"},
	{"pos": Vector2(10.0, -30.0), "role": "normal", "diet": "herbivore"},
	{"pos": Vector2(-30.0, 26.0), "role": "normal", "diet": "carnivore"},
]

## Bone piles unlocking parts across biomes, in the order of the unlock pool.
const BONE_SPOTS: Array[Vector2] = [
	Vector2(12.5, 9.8),
	Vector2(-19.0, -16.0),
	Vector2(-12.0, 18.0),
	Vector2(24.0, -4.0),
	Vector2(-20.0, 7.5),
	Vector2(6.0, -20.0),
]


func _spawn_ecosystem() -> void:
	for i: int in range(ENCOUNTERS.size()):
		var sp: Dictionary = ENCOUNTERS[i]
		var role: String = str(sp["role"])
		var diet: String = str(sp["diet"])
		var p2: Vector2 = (sp["pos"] as Vector2) * WORLD_SCALE
		_spawn_rival_entry(p2, role, diet, i)
		await StageBreath.pause()

	# Bone piles unlocking parts across biomes
	var unlock_pool: Array[String] = [
		"leg_hopper", "arm_claw", "wing_insect",
		"detail_spitter", "detail_crest", "detail_tailclub",
	]
	var ray_shader: Shader = load("res://src/shaders/volumetric_godray.gdshader")
	var beam_mat: Material
	if ray_shader != null:
		var rmat: ShaderMaterial = ShaderMaterial.new()
		rmat.shader = ray_shader
		rmat.set_shader_parameter("ray_color", Color(1.0, 0.80, 0.22, 0.16))
		rmat.set_shader_parameter("intensity", 0.78)
		rmat.set_shader_parameter("sway_speed", 0.45)
		beam_mat = rmat
	else:
		var sm_beam: StandardMaterial3D = StandardMaterial3D.new()
		sm_beam.albedo_color = Color(1.0, 0.86, 0.30, 0.34)
		sm_beam.emission = Color(1.0, 0.84, 0.28)
		sm_beam.emission_energy_multiplier = 1.15
		sm_beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm_beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam_mat = sm_beam
	var halo_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(1.0, 0.82, 0.26), 0.24, 0.08, Color(1.0, 0.80, 0.22))
	halo_mat.emission_energy_multiplier = 1.05
	var halo_torus: TorusMesh = TorusMesh.new()
	halo_torus.inner_radius = 0.78
	halo_torus.outer_radius = 0.82
	halo_torus.rings = 28
	halo_torus.ring_segments = 10
	for bi: int in range(unlock_pool.size()):
		var b2: Vector2 = BONE_SPOTS[bi] * WORLD_SCALE
		var by: float = maxf(0.75, island_height(b2.x, b2.y))
		var bone: Node3D = Node3D.new()
		bone.position = Vector3(b2.x, by - 0.04, b2.y)
		bone.add_child(FloraKit.make_fossil(bi, 0.54))
		var beam: MeshInstance3D = MeshInstance3D.new()
		beam.name = "BoneAuraBeam"
		var bm: CylinderMesh = CylinderMesh.new()
		bm.top_radius = 0.46
		bm.bottom_radius = 0.66
		bm.height = 4.4
		bm.cap_top = false
		bm.cap_bottom = false
		beam.mesh = bm
		beam.position = Vector3(0.0, 2.2, 0.0)
		beam.material_override = beam_mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bone.add_child(beam)
		var halo_ring: MeshInstance3D = MeshInstance3D.new()
		halo_ring.name = "BoneHaloRing"
		halo_ring.mesh = halo_torus
		halo_ring.material_override = halo_mat
		halo_ring.position = Vector3(0.0, 0.12, 0.0)
		halo_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bone.add_child(halo_ring)
		add_child(bone)
		_bone_piles.append({"node": bone, "beam": beam, "ring": halo_ring, "part_id": unlock_pool[bi]})
		await StageBreath.pause()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.keycode == KEY_SPACE and not ke.echo:
			if ke.pressed:
				_on_jump_pressed()
			else:
				_on_jump_released()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	delta = minf(delta, 0.1)
	if _transitioning_to_tribal:
		_update_tribal_transition(delta)
		return
	if _duel != null:
		_duel.run(delta)
		return
	if _visit != null and _visit.phase == NestVisit.Phase.FILM:
		_visit.run(delta)
		_update_vfx(delta)
		return

	_world_time += delta
	_micro_run_elapsed += delta
	_action_cd = maxf(0.0, _action_cd - delta)
	for ai: int in range(_attack_cds.size()):
		_attack_cds[ai] = maxf(0.0, _attack_cds[ai] - delta)
	_food_hint_cd = maxf(0.0, _food_hint_cd - delta)
	_damage_cd = maxf(0.0, _damage_cd - delta)
	_alpha_warn_cd = maxf(0.0, _alpha_warn_cd - delta)
	GameState.advance_micro_run(delta, 0, false)

	if _alpha_respawn_timer <= 0.0 and not _has_active_alpha():
		_alpha_respawn_timer = 14.0
	if _alpha_respawn_timer > 0.0:
		_alpha_respawn_timer = maxf(0.0, _alpha_respawn_timer - delta)
		if _alpha_respawn_timer <= 0.0:
			_alpha_spawn_idx = (_alpha_spawn_idx + 1) % _alpha_sites.size()
			var next_site: Vector2 = _alpha_sites[_alpha_spawn_idx]
			var new_alpha: Dictionary = _spawn_rival_entry(next_site, "alpha", "carnivore", 100 + _alphas_handled)
			AudioSynth.play_alpha_warning()
			_set_status("Neuer Alpha-Räuber gesichtet: %s!" % str(new_alpha.get("name", "Alpha")))

	# Smooth Day/Night cycle (~110s per full cycle)
	_time_of_day = fmod(_time_of_day + delta / 110.0, 1.0)
	_day_phase_name = IslandBuilder.update_day_night(_time_of_day, _env, _sun, _moon, _water_mat, _glow_mats)
	if _env != null and _world != null:
		_env.fog_density = _world.density
		_env.fog_light_color *= _world.tint

	_update_player(delta)
	_check_biome_discovery(false)
	_update_wide_world(delta)
	_update_hunger_and_survival(delta)
	_update_pack(delta)
	_update_rivals(delta)
	_update_collectibles(delta)
	_update_flight(delta)
	_update_migrations(delta)
	_update_campfire(delta)
	_update_birds(delta)
	_update_ambient_motes(delta)
	_update_nest_aura(delta)
	_update_duel_news()
	_update_dance_news(delta)
	_help.watch(_worst_fight(), _friends, "" if _visit.phase == NestVisit.Phase.IDLE else str(_visit.host.get("id", "")), delta)
	_help.run(delta)
	_visit.run(delta)
	if _visit.is_dancing():
		_close_dream_dialog()
		# Turns to the host, unless somebody is looking around.
		_active_social_target = {}
		if _wheel_mode != "social":
			_toggle_wheel()
		if _look_idle > 0.9:
			var back: Vector3 = _player.position - _visit.nest_at
			_cam_yaw = lerp_angle(_cam_yaw, atan2(back.x, back.z) + lerpf(1.0, 0.42, _upright(get_viewport().get_visible_rect().size)), 1.0 - exp(-delta * 2.5))
	_update_hatchlings(delta)
	_update_vfx(delta)

	if _rhythm != null:
		_rhythm.set_target(_active_social_target if _wheel_mode == "social" else {})
		_rhythm.update(delta)
		_apply_sense_rhythm_assist()

	if _dream != null and is_instance_valid(_dream) and _dream.is_open():
		if not _dream_due() or not _at_home_nest() or _migration_active:
			_close_dream_dialog()

	_update_camera(delta)
	if _step_budget != null:
		_step_budget.call("flush", delta)
	if _tap != null:
		_tap.show_state(_cam, _player.position, delta)
	_update_hud()


func _apply_sense_rhythm_assist() -> void:
	if _rhythm == null:
		return
	var cur_rem: float = float(_rhythm.cue_remaining)
	var cur_dur: float = float(_rhythm.cue_duration)
	if cur_rem > _last_rhythm_cue_rem + 0.4 and cur_dur > 0.1:
		var bonuses: Dictionary = GameState.get_consequence_passive_bonuses()
		var ur_bonuses: Dictionary = GameState.get_ur_mutation_bonuses()
		var sense_mult: float = float(bonuses.get("sense_mult", 1.0)) * float(ur_bonuses.get("sense_mult", 1.0))
		var v_tier: int = _get_vision_tier()
		var stretch: float = 1.0 + clampf(float(maxi(0, v_tier - 1)) * 0.09 + (sense_mult - 1.0) * 0.35, 0.0, 0.35)
		if stretch > 1.01:
			_rhythm.cue_duration = cur_dur * stretch
			_rhythm.cue_remaining = cur_rem * stretch
	_last_rhythm_cue_rem = float(_rhythm.cue_remaining)


func _check_biome_discovery(silent: bool) -> void:
	if _player == null:
		return
	var b_id: int = IslandBuilder.sample_biome(_player.position.x, _player.position.z, _player.position.y)
	if _discovered_biomes.has(b_id):
		return
	_discovered_biomes[b_id] = true
	var done_chal: bool = GameState.record_challenge_progress("creature_biome_scout", 1)
	if not silent:
		var b_name: String = IslandBuilder.get_biome_name(b_id)
		_spawn_world_float(_player.position + Vector3(0.0, 2.7, 0.0), "Biom: %s" % b_name, UITheme.ACCENT_GREEN, 19)
		if done_chal:
			AudioSynth.play_milestone()
			_set_status("Biom-Entdecker (%d/%d)! Challenge abgeschlossen!" % [_discovered_biomes.size(), ALL_BIOME_COUNT])
		else:
			AudioSynth.play_dna()
			_set_status("Neues Biom entdeckt: %s (%d/%d)" % [b_name, _discovered_biomes.size(), ALL_BIOME_COUNT])
		_learn("biome")


func _update_player(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if not _player_vel.is_finite():
		_player_vel = Vector3.ZERO
	if not is_finite(_player_vy):
		_player_vy = 0.0
	if not is_finite(_cam_yaw):
		_cam_yaw = 0.0
	if not _player.position.is_finite():
		_player.position = _nest_pos + Vector3(0.0, 0.5, 2.2)
	var bonuses: Dictionary = GameState.get_consequence_passive_bonuses()
	var ur_bonuses: Dictionary = GameState.get_ur_mutation_bonuses()
	var spd_mult_raw: float = float(bonuses.get("speed_mult", 1.0)) * float(ur_bonuses.get("speed_mult", 1.0))
	var spd_mult: float = maxf(0.2, spd_mult_raw) if is_finite(spd_mult_raw) else 1.0
	if _has_instinct("legs"):
		spd_mult *= 1.10
	var stat_spd_raw: float = float(_stats.get("speed", 4))
	var stat_spd: float = maxf(0.0, stat_spd_raw) if is_finite(stat_spd_raw) else 4.0
	var base_spd: float = (6.6 + stat_spd * 0.45) * spd_mult
	var cur_raw_h: float = island_height(_player.position.x, _player.position.z)
	if cur_raw_h < IslandBuilder.WATER_LEVEL + 0.08:
		var swim_raw: float = float(_stats.get("swim_speed", 1.0))
		if not is_finite(swim_raw):
			swim_raw = 1.0
		var swim_mult: float = clampf(swim_raw, 0.85, 1.65) if (swim_raw > 0.7 and swim_raw < 1.9) else clampf(1.0 + maxf(0.0, swim_raw) * 0.08, 1.0, 1.65)
		base_spd *= swim_mult

	var mv: Vector2 = TouchInput.move_vector
	if not mv.is_finite():
		mv = Vector2.ZERO
	var cam_fwd: Vector3 = Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
	var cam_right: Vector3 = Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
	var wish: Vector3 = cam_right * mv.x - cam_fwd * mv.y
	if _tap != null:
		if mv.length_squared() > 0.0025:
			_tap.stop()
		wish += _tap.steer(_player.position, _solids_around(), delta)

	var has_wings: bool = bool(_stats.get("has_wings", false)) or int(_stats.get("glide", 0)) > 0
	var glide_raw: float = float(_stats.get("glide", 0))
	var glide_stat: float = maxf(0.0, glide_raw) if is_finite(glide_raw) else 0.0
	var jump_pow_raw: float = float(_stats.get("jump_power", 1.0))
	if not is_finite(jump_pow_raw):
		jump_pow_raw = 1.0
	var jump_mult: float = clampf(jump_pow_raw, 0.85, 1.45) if (jump_pow_raw > 0.7 and jump_pow_raw < 1.9) else clampf(1.0 + maxf(0.0, jump_pow_raw) * 0.08, 1.0, 1.50)

	# Wing-Glide physics when airborne & holding jump
	var riding: bool = (not _is_grounded) and _jump_held and has_wings and bool(_flight.updraft_at(_player.position))
	_is_gliding = riding or ((not _is_grounded) and _jump_held and has_wings and (_player_vy < 1.0))
	_flight.tick(delta, _is_grounded, riding)
	var move_spd: float = base_spd * (1.28 if _is_gliding else 1.0)
	if not is_finite(move_spd) or move_spd < 0.0:
		move_spd = 5.6

	var wish_len: float = minf(wish.length(), 1.0)
	if wish_len > 0.05 and wish.is_finite():
		# Steady running builds up extra speed for the long ways across the island.
		var turning: bool = _player_vel.length_squared() > 1.0 and _player_vel.normalized().dot(wish.normalized()) < 0.3
		_run_time = 0.0 if wish_len < 0.9 or turning else minf(_run_time + delta, 2.0)
		var run: float = 1.0 + 0.35 * smoothstep(0.6, 2.0, _run_time)
		# The stick is analog: a light push walks, a full one runs.
		var target_vel: Vector3 = wish.normalized() * (move_spd * run * wish_len)
		_player_vel = _player_vel.lerp(target_vel, 1.0 - exp(-delta * (13.0 if _is_grounded else 5.0)))
		if _player_vel.length_squared() > 0.0001:
			var target_yaw: float = atan2(wish.x, wish.z)
			_player.rotation.y = lerp_angle(_player.rotation.y, target_yaw, 1.0 - exp(-delta * 14.0))
	else:
		_run_time = 0.0
		_player_vel = _player_vel.lerp(Vector3.ZERO, 1.0 - exp(-delta * (15.0 if _is_grounded else 2.5)))

	# Climbing costs speed, and nobody runs up a cliff.
	var step: Vector2 = Vector2(_player_vel.x, _player_vel.z) * delta
	if _is_grounded and step.length_squared() > 1e-8:
		var ahead: Vector2 = Vector2(_player.position.x, _player.position.z) + step.normalized() * 1.2
		var rise: float = (island_height(ahead.x, ahead.y) - maxf(cur_raw_h, IslandBuilder.WATER_LEVEL)) / 1.2
		step *= clampf(1.0 - (rise - 0.35) * 0.62, 0.0, 1.0)
		if rise > 1.5:
			# Slide along the foot of the wall.
			var wall: Vector3 = IslandBuilder.sample_normal(ahead.x, ahead.y)
			var out: Vector2 = Vector2(wall.x, wall.z).normalized()
			var along: Vector2 = Vector2(_player_vel.x, _player_vel.z) * delta
			step = (along - out * along.dot(out)) * 0.6
	_player.position.x += step.x
	_player.position.z += step.y
	_player.position.x = clampf(_player.position.x, Continent.CENTER.x - EDGE, Continent.CENTER.x + EDGE)
	_player.position.z = clampf(_player.position.z, Continent.CENTER.y - EDGE, Continent.CENTER.y + EDGE)
	_push_out_of_obstacles()

	# Vertical velocity, gravity & wing-glide lift
	var ground_raw: float = island_height(_player.position.x, _player.position.z)
	var ground_y: float = _footing(ground_raw)
	if _is_grounded:
		_coyote_timer = 0.14
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	if riding:
		# Warm air carries up to the ceiling and holds there.
		var room: float = Flight.CEILING - (_player.position.y - ground_y)
		_player_vy = lerpf(_player_vy, Flight.UPDRAFT_SPEED * clampf(room / 3.0, -0.4, 1.0), clampf(delta * 3.0, 0.0, 1.0))
	elif _is_gliding:
		var glide_lift_bonus: float = (jump_mult - 1.0) * 1.4
		var max_fall: float = -3.4 + minf(1.4, glide_stat * 0.22 + glide_lift_bonus)
		_player_vy = maxf(max_fall, _player_vy + GRAVITY * 0.28 * delta)
	else:
		_player_vy += GRAVITY * delta
	if not is_finite(_player_vy):
		_player_vy = 0.0

	_player.position.y += _player_vy * delta
	if not is_finite(_player.position.y) or _player.position.y <= ground_y:
		_player.position.y = ground_y
		if not _is_grounded and _player_vy < LAND_HEARD:
			if ground_raw < IslandBuilder.WATER_LEVEL + 0.08:
				AudioSynth.play_splash()
			else:
				AudioSynth.play_land((LAND_HEARD - _player_vy) / 12.0)
		_player_vy = 0.0
		_is_grounded = true
		_is_gliding = false
		if _jump_buffer > 0.0:
			_jump()
	else:
		_is_grounded = false
	_jump_buffer = maxf(0.0, _jump_buffer - delta)

	if _is_gliding:
		AudioSynth.travel("wind", clampf(0.25 + Vector3(_player_vel.x, _player_vy, _player_vel.z).length() * 0.042, 0.0, 1.0))

	# Ground-Contact IK & Terrain Slope Alignment
	_apply_terrain_ik(_player, delta, _is_grounded, _player_vy, _is_gliding)

	# Heal at home nest
	if _player.position.distance_to(_nest_pos) < 3.8:
		_player_hp = minf(_player_max_hp, _player_hp + 18.0 * delta)

	var raw_h: float = island_height(_player.position.x, _player.position.z)
	var in_shallow_water: bool = _is_grounded and (raw_h < IslandBuilder.WATER_LEVEL + 0.08)
	var cur_spd: float = _player_vel.length()

	# Tactile Sprint Dust Puffs & Water Wade Splash Rings
	if _is_grounded and cur_spd > 0.85:
		if in_shallow_water:
			# Every step makes a ring, see _on_step; without steps the water still parts.
			_splash_timer -= delta
			if _splash_timer <= 0.0:
				_splash_timer = 0.5
				_spawn_splash_ring(Vector3(_player.position.x, IslandBuilder.WATER_LEVEL + 0.04, _player.position.z))
		elif cur_spd > 3.6:
			_dust_timer -= delta
			if _dust_timer <= 0.0:
				_dust_timer = clampf(0.24 - cur_spd * 0.015, 0.10, 0.22)
				var behind_dir: Vector3 = -_player_vel.normalized()
				_spawn_dust_puff(Vector3(_player.position.x + behind_dir.x * 0.55, raw_h + 0.10, _player.position.z + behind_dir.z * 0.55))

	var anim: ProceduralAnimator = _player.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.move_speed = cur_spd if _is_grounded else (cur_spd * 0.35)
		anim.is_gliding = _is_gliding
		anim.is_jumping = has_wings and not _is_grounded and not _is_gliding
		anim.is_swimming = _is_grounded and (raw_h < IslandBuilder.WATER_LEVEL + 0.05)


## What a foot meets at a place, see AudioSynth.play_step.
static func ground_sound(x: float, z: float) -> String:
	var h: float = island_height(x, z)
	if h < IslandBuilder.WATER_LEVEL - SWIM_DRAFT:
		return "swim"
	if h < IslandBuilder.WATER_LEVEL + 0.08:
		return "wade"
	if h < IslandBuilder.SAND_TOP:
		return "sand"
	match IslandBuilder.sample_biome(x, z, h):
		IslandBuilder.Biome.SNOW:
			return "snow"
		IslandBuilder.Biome.ROCKY_RIDGE, IslandBuilder.Biome.CANYON, IslandBuilder.Biome.CRYSTAL:
			return "stone"
		IslandBuilder.Biome.BEACH, IslandBuilder.Biome.ASH:
			return "sand"
	return "grass"


func _on_step(other: bool) -> void:
	var pace: float = Vector2(_player_vel.x, _player_vel.z).length()
	# Running downhill the feet leave the ground for a frame now and then.
	if not _is_grounded and (_coyote_timer <= 0.0 or _player_vy > 0.0) or pace < 0.85:
		return
	var ground: String = ground_sound(_player.position.x, _player.position.z)
	if ground in ["swim", "wade"]:
		_splash_timer = 0.5
		_spawn_splash_ring(Vector3(_player.position.x, IslandBuilder.WATER_LEVEL + 0.04, _player.position.z))
	# A stroke takes as long as two steps.
	if ground != "swim" or other:
		var force: float = (pace - 1.5) / 8.5
		if _step_budget != null:
			_step_budget.call("offer", 0.0, ground, force, other, 0.0, true)
		else:
			AudioSynth.play_step(ground, force, other)


## Volume offset in dB for a packmate at `dist` metres from the camera, or -INF beyond hearing range.
static func pack_step_db(dist: float) -> float:
	if not is_finite(dist) or dist < 0.0 or dist >= PACK_STEP_RANGE:
		return -INF
	return lerpf(PACK_STEP_NEAR_DB, PACK_STEP_FAR_DB, dist / PACK_STEP_RANGE)


func _cam_point() -> Vector3:
	if _cam == null or not is_instance_valid(_cam):
		return Vector3.INF
	return _cam.global_position if _cam.is_inside_tree() else _cam.position


func _sync_pack_step(pd: Dictionary) -> void:
	var mate_var: Variant = pd.get("node", null)
	if not is_instance_valid(mate_var):
		return
	var mate: Node3D = mate_var as Node3D
	var anim: ProceduralAnimator = mate.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim == null:
		return
	var cam_at: Vector3 = _cam_point()
	var mate_at: Vector3 = mate.global_position if mate.is_inside_tree() else mate.position
	var near: bool = cam_at.is_finite() and cam_at.distance_squared_to(mate_at) < PACK_STEP_RANGE * PACK_STEP_RANGE
	var cb: Callable = pd.get("step_cb", Callable()) as Callable
	if near:
		if not cb.is_valid():
			cb = _on_pack_step.bind(mate)
			pd["step_cb"] = cb
		if not anim.stepped.is_connected(cb):
			anim.stepped.connect(cb)
	elif cb.is_valid() and anim.stepped.is_connected(cb):
		anim.stepped.disconnect(cb)


func _on_pack_step(other: bool, mate: Node3D) -> void:
	if not is_instance_valid(mate):
		return
	var anim: ProceduralAnimator = mate.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim == null or anim.move_speed < 0.85:
		return
	var cam_at: Vector3 = _cam_point()
	if not cam_at.is_finite():
		return
	var mate_at: Vector3 = mate.global_position if mate.is_inside_tree() else mate.position
	var dist: float = cam_at.distance_to(mate_at)
	var gain_db: float = pack_step_db(dist)
	if not is_finite(gain_db):
		return
	var ground: String = ground_sound(mate.position.x, mate.position.z)
	if ground == "swim" and not other:
		return
	var force: float = (anim.move_speed - 1.5) / 8.5
	if _step_budget != null:
		_step_budget.call("offer", dist, ground, force, other, gain_db, false)
	else:
		AudioSynth.play_step(ground, force, other, gain_db)


## Behind the camera nobody moves the legs, but the giant still has to be heard.
var _giant_rest: float = 0.0
var _giant_other: bool = false


## The ancient giant can be heard before one stands at its feet.
func _on_giant_step(other: bool, giant: Node3D) -> void:
	_giant_rest = 0.0
	_giant_other = other
	if _player == null or not is_instance_valid(giant):
		return
	var near: float = 1.0 - _player.position.distance_to(giant.position) / GIANT_HEARD
	if near > 0.0:
		AudioSynth.play_step("giant", near, other)


## Where feet end up: on the ground, or hanging in the water with the back above it.
static func _footing(ground: float) -> float:
	var afloat: float = IslandBuilder.WATER_LEVEL - SWIM_DRAFT
	return maxf(afloat, ground) if is_finite(ground) else afloat


## Trunks and boulders are solid. The player slides around them instead of getting stuck.
func _push_out_of_obstacles() -> void:
	for o: Vector4 in _solids_around():
		_push_out_of(o)


func _solids_around() -> Array[Vector4]:
	var out: Array[Vector4] = []
	var at: Vector3 = _player.position
	for o: Vector4 in _obstacles:
		if absf(o.x - at.x) < o.z + 6.0 and absf(o.y - at.z) < o.z + 6.0:
			out.append(o)
	if _world != null:
		out.append_array(_world.flora.solids_near(at.x, at.z))
	return out


func _toggle_wheel() -> void:
	_wheel_mode = "combat" if _wheel_mode == "social" else "social"
	_refresh_wheel_buttons()


## Controller: four actions, B walks to the nearest food, the right stick pressed changes the mood.
func _on_pad_button(id: String) -> void:
	if _player == null or not is_instance_valid(_player) or _map_view != null or _transitioning_to_tribal:
		return
	if _visit.phase == NestVisit.Phase.FILM:
		_visit.stop_film()
		return
	if _duel != null:
		if id == "b":
			_duel.close()
		else:
			_duel.choose(["x", "y", "lb", "rb"].find(id))
		return
	match id:
		"x", "y", "lb", "rb":
			_trigger_wheel_action(["x", "y", "lb", "rb"].find(id))
		"r3":
			_toggle_wheel()
			AudioSynth.play_click()
		"b":
			var near: Dictionary = {}
			var reach: float = 24.0
			for f: Dictionary in _open_foods():
				var d: float = (f["node"] as Node3D).position.distance_to(_player.position)
				if d < reach:
					reach = d
					near = f
			if near.is_empty():
				_set_status("Kein Futter in der Nähe.")
			else:
				_tap.go_eat(near)


func _open_foods() -> Array[Dictionary]:
	var foods: Array[Dictionary] = []
	for b: Dictionary in _berries:
		if is_instance_valid(b.get("node")) and float(b["cooldown"]) <= 0.0:
			foods.append(b)
	for group: Array[Dictionary] in [_meat_chunks, _bone_piles]:
		for f: Dictionary in group:
			if is_instance_valid(f.get("node")):
				foods.append(f)
	return foods


func _on_world_tap(screen_pos: Vector2) -> void:
	if _tap == null or _cam == null or _player == null or _map_view != null or _transitioning_to_tribal or _duel != null:
		return
	if _visit.phase == NestVisit.Phase.FILM:
		_visit.stop_film()
		return
	if _is_news_at(_dance_mark, screen_pos):
		_watch_dance_news()
		return
	if _is_duel_news_at(screen_pos):
		_watch_duel_news()
		return
	var hit: Dictionary = _tap.pick(_cam, screen_pos, _rivals, _open_foods())
	if hit.has("rival"):
		_tap.select(hit["rival"])
		AudioSynth.play_click()
	elif hit.has("food"):
		_tap.go_eat(hit["food"])
	elif hit.has("at"):
		_tap.go_to(hit["at"])
	else:
		_tap.deselect()


## The creature has reached the animal it was sent to bite.
func _on_bite_wanted(r: Dictionary) -> void:
	var to: Vector3 = (r["node"] as Node3D).position - _player.position
	_player.rotation.y = atan2(to.x, to.z)
	_wheel_mode = "combat"
	_refresh_wheel_buttons()
	_trigger_wheel_action(0)


## The creature stands in front of another one and challenges it, often one that somebody else has made.
func _start_duel(r: Dictionary) -> void:
	var rival: Dictionary = {"node": r["node"], "stats": CreatureDNA.compute_stats(r["dna"]), "name": str(r["name"]).get_slice(" · ", 0)}
	_open_duel(rival, (r["node"] as Node3D).position, [])
	_duel.finished.connect(_on_duel_finished.bind(r))


func _open_duel(rival: Dictionary, near: Vector3, rounds: Array) -> void:
	_close_dream_dialog()
	var solids: Array[Vector4] = []
	for o: Vector4 in _obstacles:
		if Vector2(o.x - near.x, o.y - near.z).length() < 30.0:
			solids.append(o)
	if _world != null:
		var known: Dictionary = {}
		for step: int in range(9):
			for o: Vector4 in _world.flora.solids_near(near.x + float(step % 3 - 1) * 14.0, near.z + float(step / 3 - 1) * 14.0):
				known[o] = true
		solids.append_array(known.keys())
	# Nobody fights on the eggs.
	for nest: Vector3 in [_nest_pos] + _rivals.map(func(d: Dictionary) -> Vector3: return d["home"]):
		if nest.distance_to(near) < 30.0:
			solids.append(Vector4(nest.x, nest.z, 2.2, nest.y + 1.0))
	var others: Array[Node3D] = []
	for group: Array in [_rivals, _packmates, _hatchlings, _berries]:
		for d: Dictionary in group:
			if is_instance_valid(d.get("node")) and not is_same(d["node"], rival["node"]):
				others.append(d["node"])
			for k: Variant in d.get("kin", []):
				if k is Dictionary and is_instance_valid((k as Dictionary).get("node")):
					others.append((k as Dictionary)["node"])
	TouchInput.set_popup_rect(Rect2())
	TouchInput.set_gameplay_capture(false)
	_canvas.visible = false
	_tap.visible = false
	_traces.active = false
	_visit.visible = false
	_player_vel = Vector3.ZERO
	_duel = CreatureDuel.new()
	add_child(_duel)
	_duel.begin(_cam, {"node": _player, "stats": _stats, "name": str(GameState.active_creature_dna.get("name", "Du"))}, rival,
		DuelRules.find_place(near, _duel_ground, solids, IslandBuilder.WATER_LEVEL), _duel_ground, others, rounds)


func _duel_ground(x: float, z: float) -> float:
	return maxf(IslandBuilder.WATER_LEVEL, island_height(x, z))


func _close_duel() -> void:
	_duel.queue_free()
	_duel = null
	_traces.active = true
	_visit.visible = true
	_canvas.visible = true
	_tap.visible = true
	_tap.deselect()
	TouchInput.set_gameplay_capture(true)


## Dry ground without a trunk or boulder on it.
func _can_stand(at: Vector2) -> bool:
	if island_height(at.x, at.y) < IslandBuilder.WATER_LEVEL + 0.35 or at.distance_to(Vector2(_nest_pos.x, _nest_pos.z)) < 4.0:
		return false
	var solids: Array[Vector4] = _obstacles.duplicate()
	if _world != null:
		solids.append_array(_world.flora.solids_near(at.x, at.y))
	return not solids.any(func(o: Vector4) -> bool: return Vector2(o.x, o.y).distance_to(at) < o.z + 0.7)


func _on_trace_greeted(who: String, at: Vector3, first: bool) -> void:
	_spawn_social_vfx(at + Vector3(0.0, 1.9, 0.0), "charm", 4, true)
	AudioSynth.play_sing(1.3)
	if first:
		_spawn_world_float(at + Vector3(0.0, 2.8, 0.0), "%s grüßt zurück! +%d DNA" % [who, _grant_dna(TRACE_DNA)], Color(0.62, 1.0, 0.88), 18)


func _on_duel_finished(result: Dictionary, r: Dictionary) -> void:
	_close_duel()
	var won: bool = int(result["won"]) > 0
	r["aggro_timer"] = 0.0
	r["calm"] = 12.0
	if bool(r.get("duelled", false)):
		_set_status("Gut gekämpft! Belohnung gibt es bei jedem nur einmal.")
		return
	r["duelled"] = true
	# Whoever fought well is respected, so singing together goes faster afterwards.
	r["ally_progress"] = maxf(float(r["ally_progress"]), 60.0 if won else 30.0)
	var gain: int = _grant_dna(25 if won else 8)
	_set_status(("Gewonnen! +%d DNA, und %s respektiert dich. Sing jetzt mit!" if won else "Tapfer gekämpft! +%d DNA, und %s mag dich ein Stück mehr.") % [gain, str(r["name"]).get_slice(" · ", 0)])
	if won:
		_learn("duel")
	if bool(r.get("is_online_player", false)):
		SharedWorldManager.send_report("/v1/duel/report", {"target_id": str(r.get("player_id", "")), "log": result["log"]})


## Duels that others fought against the own creature in the meantime.
func _ask_duels() -> void:
	if not SharedWorldManager.online_enabled:
		return
	var answer: Dictionary = await SharedWorldManager.ask_server("/v1/duel/list", {})
	if is_inside_tree() and answer.get("duels") is Array:
		take_duels(answer["duels"])
	answer = await SharedWorldManager.ask_server("/v1/dance/list", {})
	if is_inside_tree() and answer.get("dances") is Array:
		_dance_news = SharedWorldManager.fresh_dances(answer["dances"])


func take_duels(raw: Array) -> void:
	_duel_news = SharedWorldManager.fresh_duels(raw)


func _update_duel_news() -> void:
	if _duel_news.is_empty():
		if _duel_mark != null:
			_duel_mark.queue_free()
			_duel_mark = null
		return
	if _duel_mark == null:
		_duel_mark = RaidVisit.bubble("combat", 0)
		add_child(_duel_mark)
		_set_status("%s hat deine Kreatur zum Duell gefordert! Tipp am Nest auf die Blase." % str(_duel_news[0]["by"]))
	_duel_mark.position = _nest_pos + Vector3.UP * (2.6 + 0.12 * sin(_world_time * 2.2))
	_duel_mark.visible = _nest_pos.distance_to(_player.position) < 60.0


func _is_duel_news_at(screen: Vector2) -> bool:
	return _is_news_at(_duel_mark, screen)


func _is_news_at(mark: Node3D, screen: Vector2) -> bool:
	return (
		mark != null and mark.visible and not _cam.is_position_behind(mark.position)
		and _cam.unproject_position(mark.position).distance_to(screen) < 46.0
	)


# --- At the nests of others ------------------------------------------------------------------------

func _is_room_for_nest(at: Vector2) -> bool:
	if at.distance_to(Vector2(_nest_pos.x, _nest_pos.z)) < 15.0:
		return false
	return not _rivals.any(func(r: Dictionary) -> bool:
		var home: Vector3 = r["home"]
		return not bool(r["extinct"]) and Vector2(home.x, home.z).distance_to(at) < 17.0
	)


static func _today() -> int:
	return int(Time.get_unix_time_from_system() / 86400.0)


## Everybody invites once a day; a nest is only left alone while a dance is going on there.
func _on_trace_met(w: Dictionary) -> void:
	if not _visit.can_invite() or _duel != null or _friends.any(func(f: Dictionary) -> bool: return f["id"] == w["id"] and int(f["day"]) == _today()):
		return
	var from: Vector3 = (w["node"] as Node3D).position
	var before: String = str(_visit.host.get("id", ""))
	if not _visit.plan_from(Vector2(from.x, from.z), str(w["id"])):
		return
	_close_dream_dialog()
	_traces.hand_over(w)
	_traces.away.erase(before)
	_visit.lead(w)
	_refresh_away()


## Regulars who are friends already make room for new faces.
func _refresh_away() -> void:
	for f: Dictionary in _friends:
		if str(f["id"]).begins_with("regular_") or int(f["day"]) == _today():
			_traces.away[f["id"]] = true


func _on_dance_finished(result: Dictionary) -> void:
	var hearts: int = DanceRules.hearts(result["rounds"])
	var gain: int = _grant_dna(10 + 10 * hearts)
	_social_score += 1
	AudioSynth.play_evolve()
	TouchInput.vibrate(25)
	_spawn_world_float(_player.position + Vector3(0.0, 2.6, 0.0), "+%d DNA" % gain, Color(1.0, 0.94, 0.45), 20)
	_set_status("%s %s schickt dir Blumen ans Nest und hilft dir, wenn ein Kampf ernst wird. (+%d DNA)" % [["Ihr habt viel gelacht!", "Schön getanzt!", "Was für ein Tanz!", "Perfekt getanzt!"][hearts], result["by"], gain])
	_learn("dance", 1.0, CreatureRules.DANCE_HEART * float(hearts))
	_friends = _friends.filter(func(f: Dictionary) -> bool: return f["id"] != result["id"])
	_friends.append({"id": result["id"], "by": result["by"], "day": _today(), "look": {} if bool(result["regular"]) else result["look"]})
	_friends = _friends.slice(-MAX_FRIENDS)
	_refresh_away()
	_show_garland()
	if bool(result["regular"]):
		_dance_back.append({"id": result["id"], "by": result["by"], "wait": RETURN_VISIT})
	else:
		SharedWorldManager.report_encounter(str(result["id"]), "befriended")
		SharedWorldManager.send_report("/v1/dance/report", {"target_id": result["id"], "rounds": result["rounds"]})


## The enemy that is worth calling a friend for: a strong one, or anybody once the own life runs low.
func _worst_fight() -> Dictionary:
	var out: Dictionary = {}
	if _visit.is_dancing():
		return out
	var weak: bool = _player_hp < _player_max_hp * 0.45
	for r: Dictionary in _rivals:
		if bool(r["extinct"]) or bool(r["allied"]) or not is_instance_valid(r["node"]):
			continue
		var gap: float = _player.position.distance_to((r["node"] as Node3D).position)
		if gap > 11.0 or float(r["aggro_timer"]) <= 0.0 and not (bool(r["is_epic"]) and gap < 9.5):
			continue
		if (weak or bool(r["is_alpha"]) or bool(r["is_rogue"]) or bool(r["is_epic"])) and (out.is_empty() or float(r["max_hp"]) > float(out["max_hp"])):
			out = r
	return out


func _on_help_said(text: String) -> void:
	_set_status(text)
	if _help.phase == FriendHelp.Phase.COME:
		AudioSynth.play_vocal("happy", 1.15)
		TouchInput.vibrate(20)


func _on_help_struck(foe: Dictionary, damage: float, stun: float) -> void:
	if stun > 0.0:
		foe["stun"] = maxf(float(foe.get("stun", 0.0)), stun)
		_shake = maxf(_shake, 0.25)
		GameFeel.sound(["play_bite"])
		_spawn_dust_puff((foe["node"] as Node3D).position)
	_apply_damage_to_rival(foe, damage, true)


func _on_help_cheered(friend: Dictionary, at: Vector3) -> void:
	var heal: float = minf(_player_max_hp * 0.3, _player_max_hp - _player_hp)
	_player_hp += heal
	_hunger = minf(100.0, _hunger + 15.0)
	_spawn_social_vfx(at + Vector3(0.0, 1.9, 0.0), "charm", 5, true)
	AudioSynth.play_sing(1.3)
	if heal >= 1.0:
		_spawn_world_float(_player.position + Vector3(0.0, 2.4, 0.0), "+%d LP" % int(heal), UITheme.ACCENT_GREEN, 20)
	_set_status("Gemeinsam geschafft! %s teilt noch Beeren mit dir." % friend["by"])
	SharedWorldManager.report_encounter(str(friend["id"]) if not str(friend["id"]).begins_with("regular_") else "", "helped")


## Flowers around the own nest, one bunch for every friend.
func _show_garland() -> void:
	if _garland != null:
		_garland.queue_free()
	_garland = Node3D.new()
	_garland.name = "FriendFlowers"
	_nest_ring.add_child(_garland)
	for i: int in range(_friends.size()):
		var bunch: MeshInstance3D = FloraKit.make_flowers(absi(hash(_friends[i]["id"])) % FloraKit.FLOWER_VARIANTS, 1.25)
		var at: Vector2 = Vector2.from_angle(float(i) * TAU / float(MAX_FRIENDS) + 0.9) * 3.5
		bunch.position = Vector3(at.x, island_height(_nest_pos.x + at.x, _nest_pos.z + at.y) - _nest_pos.y, at.y)
		_garland.add_child(bunch)


func _restore_friends(run: Dictionary) -> void:
	for row: Variant in (run.get("friends") if run.get("friends") is Array else []):
		# Older saves have no look.
		if row is Array and row.size() in [3, 4] and _friends.size() < MAX_FRIENDS:
			_friends.append({"id": str(row[0]), "by": str(row[1]), "day": int(row[2]), "look": row[3] if row.size() == 4 and row[3] is Dictionary else {}})
	for row: Variant in (run.get("dance_back") if run.get("dance_back") is Array else []):
		if row is Array and row.size() == 2:
			_dance_back.append({"id": str(row[0]), "by": str(row[1]), "wait": RETURN_VISIT * 0.25})


func _update_dance_news(delta: float) -> void:
	for b: Dictionary in _dance_back.duplicate():
		b["wait"] = float(b["wait"]) - delta
		if float(b["wait"]) <= 0.0:
			_dance_back.erase(b)
			var steps: Array = DanceRules.make(absi(hash(b["id"])))
			var rounds: Array = []
			for i: int in range(steps.size()):
				rounds.append([steps[i], int(i < 2 or hash(b["id"]) % 2 == 0)])
			_dance_news.append({"at": 0, "by": b["by"], "look": Traces.regular_look(int(str(b["id"]).get_slice("_", 1)), "creature"), "rounds": rounds})
	# A challenge comes first, both would cover each other.
	if _dance_news.is_empty() or not _duel_news.is_empty():
		if _dance_mark != null:
			_dance_mark.queue_free()
			_dance_mark = null
		return
	if _dance_mark == null:
		_dance_mark = RaidVisit.bubble("dance", 1)
		add_child(_dance_mark)
		_set_status("%s war an deinem Nest und hat getanzt! Tipp dort auf die Blase." % str(_dance_news[0]["by"]))
	_dance_mark.position = _nest_pos + Vector3.UP * (2.6 + 0.12 * sin(_world_time * 2.2))
	_dance_mark.visible = _nest_pos.distance_to(_player.position) < 60.0


func _watch_dance_news() -> void:
	if not _visit.can_invite():
		_set_status("Erst der Besuch, dann der Rückblick.")
		return
	_close_dream_dialog()
	var news: Dictionary = _dance_news.pop_front()
	AudioSynth.play_click()
	if int(news["at"]) > 0:
		SharedWorldManager.mark_dance_seen(int(news["at"]))
	_dance_mark.queue_free()
	_dance_mark = null
	_traces.away.erase(str(_visit.host.get("id", "")))
	_refresh_away()
	_set_stage_quiet(true)
	_player_vel = Vector3.ZERO
	_visit.play(news, _nest_pos, _cam)


## Films have the picture to themselves.
func _set_stage_quiet(quiet: bool) -> void:
	_canvas.visible = not quiet
	_tap.visible = not quiet
	_traces.active = not quiet
	_traces.visible = not quiet
	_tap.deselect()
	for pd: Dictionary in _packmates + _hatchlings:
		(pd["node"] as Node3D).visible = not quiet


func _on_dance_film_over(by: String, hearts: int) -> void:
	_set_stage_quiet(false)
	_cam_focus = Vector3.INF
	var gain: int = _grant_dna(8)
	_set_status("%s hat mit deiner Kreatur getanzt und %d von %d Runden geschafft. (+%d DNA)" % [by, hearts, DanceRules.ROUNDS.size(), gain])


## The own creature stands at its nest and the visitor comes again, blow by blow.
func _watch_duel_news() -> void:
	var news: Dictionary = _duel_news.pop_front()
	_duel_mark.queue_free()
	_duel_mark = null
	AudioSynth.play_click()
	SharedWorldManager.mark_duel_seen(int(news["at"]))
	var guest: Node3D = PartMeshFactory.build_creature_actor(news["look"])
	MeshFuse.fuse_creature(guest)
	add_child(guest)
	_open_duel({"node": guest, "stats": CreatureDNA.compute_stats(news["look"]), "name": str(news["by"])}, _nest_pos + Vector3(0.0, 0.0, 5.0), DuelRules.flipped(news["log"]))
	_duel.finished.connect(func(result: Dictionary) -> void:
		guest.queue_free()
		_close_duel()
		_set_status("Deine Kreatur hat sich gut geschlagen!" if int(result["won"]) >= 0 else "%s war diesmal stärker." % str(news["by"]))
	)


func _push_out_of(o: Vector4) -> void:
	var dx: float = _player.position.x - o.x
	var dz: float = _player.position.z - o.y
	var reach: float = o.z + 0.45
	var d2: float = dx * dx + dz * dz
	if d2 >= reach * reach or _player.position.y > o.w:
		return
	var d: float = sqrt(d2)
	var out: Vector2 = Vector2(dx, dz) / d if d > 0.01 else Vector2.RIGHT
	_player.position.x = o.x + out.x * reach
	_player.position.z = o.y + out.y * reach
	var into: float = _player_vel.x * out.x + _player_vel.z * out.y
	if into < 0.0:
		_player_vel -= Vector3(out.x, 0.0, out.y) * into


func _apply_terrain_ik(actor: Node3D, delta: float, grounded: bool, vy: float, gliding: bool) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var target_pitch: float = 0.0
	var target_roll: float = 0.0
	var normal: Vector3 = IslandBuilder.sample_normal(actor.position.x, actor.position.z)
	if not normal.is_finite() or normal.length_squared() < 0.0001:
		normal = Vector3.UP
	var safe_vy: float = vy if is_finite(vy) else 0.0

	if grounded:
		# Project surface normal into actor's local yaw basis
		var local_n: Vector3 = normal.rotated(Vector3.UP, -actor.rotation.y)
		target_pitch = clampf(atan2(local_n.z, local_n.y), -0.45, 0.45)
		target_roll = clampf(-atan2(local_n.x, local_n.y), -0.35, 0.35)
	elif gliding:
		target_pitch = clampf(-safe_vy * 0.04, -0.22, 0.24)
		target_roll = 0.0
	else:
		target_pitch = clampf(-safe_vy * 0.032, -0.32, 0.32)
		target_roll = 0.0

	var ik_w: float = clampf(delta * 9.0, 0.0, 1.0)
	actor.rotation.x = lerpf(actor.rotation.x, target_pitch, ik_w)
	actor.rotation.z = lerpf(actor.rotation.z, target_roll, ik_w)

	# Subtle per-leg ground contact offset on slopes
	var legs_raw: Variant = actor.get_meta("legs", [])
	if grounded and legs_raw is Array and not (legs_raw as Array).is_empty():
		var local_n2: Vector3 = normal.rotated(Vector3.UP, -actor.rotation.y)
		var slope_z: float = clampf(local_n2.z / maxf(0.35, local_n2.y), -0.4, 0.4)
		var leg_w: float = clampf(delta * 10.0, 0.0, 1.0)
		for leg_v: Variant in (legs_raw as Array):
			var leg: Node3D = leg_v as Node3D
			if leg != null and is_instance_valid(leg):
				var rest_p: Vector3 = leg.get_meta("rest_pos", leg.position)
				var ik_off: float = clampf(-rest_p.z * slope_z * 0.22, -0.14, 0.14)
				leg.position.y = lerpf(leg.position.y, rest_p.y + ik_off, leg_w)


func _on_jump_pressed() -> void:
	_jump_held = true
	if _player == null or not is_instance_valid(_player) or _transitioning_to_tribal:
		return
	if _is_grounded or _coyote_timer > 0.0:
		_jump()
	elif _flight.capacity > 0.0:
		var before: float = _flight.energy
		var below: float = maxf(IslandBuilder.WATER_LEVEL, island_height(_player.position.x, _player.position.z))
		_player_vy = _flight.flap(_player_vy, _player.position.y - below)
		if _flight.energy < before:
			AudioSynth.play_flap()
			TouchInput.vibrate(10)
			_spawn_dust_puff(_player.position + Vector3(0.0, 0.2, 0.0))
	else:
		# Pressed just before landing: jump as soon as the feet touch the ground.
		_jump_buffer = 0.14


func _jump() -> void:
	_jump_buffer = 0.0
	var glide_raw: float = float(_stats.get("glide", 0))
	var spd_raw: float = float(_stats.get("speed", 2))
	var leg_bonus: float = minf(2.4, (maxf(0.0, glide_raw) if is_finite(glide_raw) else 0.0) * 0.55 + (maxf(0.0, spd_raw) if is_finite(spd_raw) else 0.0) * 0.12)
	var jump_pow_raw: float = float(_stats.get("jump_power", 1.0))
	if not is_finite(jump_pow_raw):
		jump_pow_raw = 1.0
	var jump_mult: float = clampf(jump_pow_raw, 0.85, 1.45) if (jump_pow_raw > 0.7 and jump_pow_raw < 1.9) else clampf(1.0 + maxf(0.0, jump_pow_raw) * 0.08, 1.0, 1.50)
	_player_vy = (JUMP_IMPULSE + leg_bonus) * jump_mult
	_is_grounded = false
	_coyote_timer = 0.0
	AudioSynth.play_hop()
	TouchInput.vibrate(14)
	if _flight.capacity > 0.0 and not _flight_hint_shown:
		_flight_hint_shown = true
		_set_status("Tippe in der Luft für einen Flügelschlag, halte zum Gleiten. Aufwinde tragen dich hoch.")


func _update_flight(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var full: float = _flight.capacity
	GameFeel.update_hp_bar(_player, maxf(0.02, _flight.energy / full) if full > 0.0 else 1.0, 2.5, 1.5, UITheme.ACCENT_CYAN)
	if _is_grounded and full <= 0.0 and not _flight_hint_shown and bool(_flight.updraft_at(_player.position)):
		_flight_hint_shown = true
		_set_status("Ein Aufwind! Mit Flügeln aus dem Editor trägt er dich in die Höhe.")
	var pollen: Variant = _flight.collect(delta, _world_time, _player.position)
	if pollen is Vector3:
		var dna: int = _grant_dna(Flight.POLLEN_DNA, false)
		AudioSynth.play_dna()
		TouchInput.vibrate(16)
		_spawn_world_float(pollen as Vector3, "+%d DNA" % dna, UITheme.ACCENT_AMBER, 20)
		_set_status("Lichtpollen gefangen! (+%d DNA)" % dna)


func _on_jump_released() -> void:
	_jump_held = false
	_is_gliding = false


## The player chews.
func _chew() -> void:
	var anim: ProceduralAnimator = _player.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.trigger_emote("eat", 1.05)


func _update_hunger_and_survival(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if not is_finite(_hunger):
		_hunger = 100.0
	if not is_finite(_player_hp):
		_player_hp = _player_max_hp
	var moving: bool = _player_vel.length() > 1.0
	var drain: float = 0.72 if not moving else (1.28 if _is_gliding else 1.05)
	if _has_instinct("belly"):
		drain *= 0.6
	_hunger = maxf(0.0, _hunger - drain * delta)

	if _hunger < 20.0:
		_player_hp = maxf(0.0, _player_hp - 3.4 * delta)

	if _player_hp <= 0.0:
		_player_hp = _player_max_hp * 0.75
		_hunger = 65.0
		_player.position = _rest_place()
		_player_vel = Vector3.ZERO
		_player_vy = 0.0
		for r: Dictionary in _rivals:
			r["aggro_timer"] = 0.0
			r["hunt"] = 0.0
		_shake = 0.4
		GameFeel.sound(["play_player_down", "play_splash"])
		GameFeel.hit_stop(self, 0.16)
		_set_status("Ohnmächtig! Dein Rudel hat dich an einen sicheren Ort getragen.")


## Side and front offset of a packmate. They run beside the player, straight behind they would block the view.
static func pack_place(i: int) -> Vector2:
	var row: float = float(i / 2)
	return Vector2((-1.0 if i % 2 == 0 else 1.0) * (2.3 + row * 1.2), -0.3 + row * 1.5)


func _update_pack(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if _pack_combat_timer > 0.0:
		_pack_combat_timer = maxf(0.0, _pack_combat_timer - delta)
		if _pack_combat_timer <= 0.0:
			_pack_combat_target = {}

	var combat_valid: bool = (
		not _pack_combat_target.is_empty()
		and not bool(_pack_combat_target.get("extinct", false))
		and not bool(_pack_combat_target.get("allied", false))
	)

	for i: int in range(_packmates.size()):
		var pd: Dictionary = _packmates[i]
		var m: Node3D = pd.get("node", null) as Node3D
		if m == null or not is_instance_valid(m):
			continue
		pd["attack_cd"] = maxf(0.0, float(pd.get("attack_cd", 0.0)) - delta)

		var target_pos: Vector3
		var speed_lerp: float = 3.8

		if combat_valid:
			var enemy_node: Node3D = _pack_combat_target.get("node", null) as Node3D
			if enemy_node != null and is_instance_valid(enemy_node):
				var side_ang: float = float(i) * 2.1 + 0.6
				target_pos = enemy_node.position + Vector3(cos(side_ang) * 1.9, 0.0, sin(side_ang) * 1.9)
				speed_lerp = 5.2
				if m.position.distance_to(enemy_node.position) < 3.0 and float(pd["attack_cd"]) <= 0.0:
					pd["attack_cd"] = 1.25
					var m_anim: ProceduralAnimator = m.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
					if m_anim != null:
						m_anim.trigger_emote("bite", 0.6)
					var pack_dmg: float = 12.0 * (1.6 if _has_instinct("pack") else 1.0)
					_apply_damage_to_rival(_pack_combat_target, pack_dmg, true)
			else:
				target_pos = _player.position
		elif _migration_active:
			# Escort formation slightly closer & eager toward beacon
			var to_b_raw: Vector3 = _migration_target - _player.position
			var to_b: Vector3 = to_b_raw.normalized() if to_b_raw.length_squared() > 0.0001 else Vector3.FORWARD
			var side_v: Vector3 = Vector3(-to_b.z, 0.0, to_b.x)
			var place: Vector2 = pack_place(i)
			target_pos = _player.position + side_v * place.x + to_b * place.y
			speed_lerp = 4.4
		else:
			var place: Vector2 = pack_place(i)
			target_pos = _player.position + Vector3(place.x, 0.0, place.y).rotated(Vector3.UP, _player.rotation.y)

		target_pos.y = _footing(island_height(target_pos.x, target_pos.z))
		var diff: Vector3 = target_pos - m.position
		var anim: ProceduralAnimator = m.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if diff.is_finite() and diff.length() > 0.55:
			m.position = m.position.lerp(target_pos, clampf(delta * speed_lerp, 0.0, 1.0))
			m.position.y = _footing(island_height(m.position.x, m.position.z))
			m.rotation.y = lerp_angle(m.rotation.y, atan2(diff.x, diff.z), clampf(delta * 6.5, 0.0, 1.0))
			if anim != null:
				anim.move_speed = 4.2
		elif anim != null:
			anim.move_speed = 0.0
		if anim != null:
			anim.is_swimming = island_height(m.position.x, m.position.z) < IslandBuilder.WATER_LEVEL + 0.05
		_sync_pack_step(pd)

		_apply_terrain_ik(m, delta, true, 0.0, false)


func _get_floating_label_guard_state() -> Dictionary:
	var vp: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else LayoutManager.viewport_size
	var safe_top: float = float(LayoutManager.safe_area_insets.get("top", 0.0))
	var safe_bottom: float = float(LayoutManager.safe_area_insets.get("bottom", 0.0))
	var top_guard_y: float = maxf(64.0, safe_top + 64.0)
	if _top_bar != null and is_instance_valid(_top_bar):
		var top_rect: Rect2 = _top_bar.get_global_rect()
		if top_rect.size.y > 1.0:
			top_guard_y = maxf(top_guard_y, top_rect.end.y + 8.0)
	var bottom_guard_y: float = maxf(top_guard_y + 24.0, vp.y - 24.0 - safe_bottom)
	var block_rects: Array[Rect2] = []
	var candidates: Array[Control] = [_quest_card, _threat, _migration_panel, _boss_bar]
	if _rhythm != null:
		var rp: Control = _rhythm.get("panel") as Control
		if rp != null:
			candidates.append(rp)
	for ctrl: Control in candidates:
		if ctrl != null and is_instance_valid(ctrl) and ctrl.visible and ctrl.modulate.a > 0.1:
			var r: Rect2 = ctrl.get_global_rect()
			if r.size.x > 1.0 and r.size.y > 1.0:
				block_rects.append(r.grow(4.0))
	if _dream != null and is_instance_valid(_dream) and _dream.is_open():
		var dr: Rect2 = _dream.panel_rect()
		if dr.size.x > 1.0 and dr.size.y > 1.0:
			block_rects.append(dr.grow(4.0))
	return {
		"vp": vp,
		"top_y": top_guard_y,
		"bottom_y": bottom_guard_y,
		"blocks": block_rects,
	}


## Sea hunter, landmarks and the animals of the far land.
func _update_wide_world(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var here: Vector3 = _player.position
	var ground: float = island_height(here.x, here.z)
	if ground > 0.5:
		_last_shore = here
	if _hunter != null:
		match _hunter.update(delta, here, _is_grounded, ground):
			"warn":
				AudioSynth.play_alpha_warning()
				TouchInput.vibrate(30)
				_set_status("Dunkles Wasser! Etwas Großes kreist unter dir. Zurück ins Türkise!")
			"strike":
				_shake = 0.7
				GameFeel.sound(["play_player_down", "play_splash"])
				for k: int in range(9):
					var around: Vector2 = Vector2.from_angle(float(k) * TAU / 9.0) * 3.6
					_spawn_splash_ring(Vector3(here.x + around.x, IslandBuilder.WATER_LEVEL + 0.3, here.z + around.y))
			"eaten":
				_player.position = (_last_shore if _last_shore.is_finite() else _nest_pos) + Vector3(0.0, 0.6, 0.0)
				_player_vel = Vector3.ZERO
				_player_vy = 0.0
				_player_hp = maxf(_player_max_hp * 0.25, _player_hp - _player_max_hp * 0.5)
				_shake = 0.5
				TouchInput.vibrate(60)
				_set_status("Der Tiefenschlund hat dich verschluckt und wieder ausgespuckt. Bleib auf den Sandbänken!")
	for i: int in range(Wonders.LIST.size()):
		var w: Dictionary = Wonders.LIST[i]
		var at: Vector3 = Wonders.spots()[i]
		var d: float = Vector2(at.x - here.x, at.z - here.z).length()
		if d > Wonders.FIND_RANGE:
			continue
		if _wonders_found.has(w["id"]):
			_player_hp = minf(_player_max_hp, _player_hp + 10.0 * delta)
			continue
		_wonders_found[w["id"]] = true
		var dna: int = _grant_dna(Wonders.DNA, false)
		AudioSynth.play_milestone()
		TouchInput.vibrate(30)
		_spawn_world_float(here + Vector3(0.0, 2.7, 0.0), str(w["name"]), UITheme.ACCENT_AMBER, 24)
		_set_status("Wunder entdeckt: %s! (+%d DNA, %d von %d)" % [w["name"], dna, _wonders_found.size(), Wonders.LIST.size()])
		_learn("wonder")
	_life.update(delta, Vector2(here.x, here.z), _spawn_wild, _drop_wild)


func _spawn_wild(at: Vector2, role: String, diet: String, seed_idx: int) -> Dictionary:
	var lamps: int = _glow_mats.size()
	var r: Dictionary = _spawn_rival_entry(at, role, diet, seed_idx)
	# These come and go, so the day cycle must not keep hold of their materials.
	_glow_mats.resize(lamps)
	return r


func _drop_wild(r: Dictionary) -> void:
	_drop_kin(r)
	_rivals.erase(r)
	if is_same(_active_social_target, r):
		_active_social_target = {}
	if is_same(_pack_combat_target, r):
		_pack_combat_target = {}
	for key: String in ["node", "ring"]:
		var n: Node3D = r.get(key, null) as Node3D
		if n != null and is_instance_valid(n):
			n.queue_free()


## A nest is a family: a few relatives potter about it and leave when their leader falls.
func _update_kin(r: Dictionary, rn: Node3D, delta: float) -> void:
	if str(r["role"]) != "normal" and str(r["role"]) != "alpha":
		return
	var kin: Array = r.get("kin", [])
	var home: Vector3 = r["home"] as Vector3
	var d: float = home.distance_to(_player.position)
	if d > WildLife.KIN_SLEEP:
		_drop_kin(r)
		return
	if d < WildLife.KIN_WAKE and kin.size() < WildLife.KIN_PER_NEST and Engine.get_process_frames() % 7 == 0:
		var actor: Node3D = PartMeshFactory.build_creature_actor(r["dna"] as Dictionary)
		MeshFuse.fuse_creature(actor)
		actor.scale = Vector3.ONE * (0.86 if kin.is_empty() else 0.55)
		var a: float = float(kin.size()) * 2.6 + home.x
		actor.position = home + Vector3(cos(a), 0.0, sin(a)) * 3.4
		add_child(actor)
		FloraKit.limit_range(actor, 80.0)
		kin.append({"node": actor, "goal": actor.position, "wait": 1.0 + float(kin.size())})
		r["kin"] = kin
	var angry: bool = float(r.get("aggro_timer", 0.0)) > 0.0 and not bool(r["allied"])
	for k: Dictionary in kin:
		var n: Node3D = k["node"] as Node3D
		k["wait"] = float(k["wait"]) - delta
		if float(k["wait"]) <= 0.0:
			k["wait"] = randf_range(2.0, 6.0)
			var off: Vector2 = Vector2.from_angle(randf_range(0.0, TAU)) * randf_range(2.6, 7.5)
			k["goal"] = home + Vector3(off.x, 0.0, off.y)
		if angry:
			# The young hide behind the leader.
			k["goal"] = rn.position + (rn.position - _player.position).normalized() * 3.5
		var to: Vector3 = (k["goal"] as Vector3) - n.position
		to.y = 0.0
		var walks: bool = to.length() > 0.5
		if walks:
			n.position += to.normalized() * minf(to.length(), delta * (5.0 if angry else 1.9))
			n.rotation.y = lerp_angle(n.rotation.y, atan2(to.x, to.z), clampf(delta * 5.0, 0.0, 1.0))
		n.position.y = _footing(island_height(n.position.x, n.position.z))
		var anim: ProceduralAnimator = n.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if anim != null:
			anim.move_speed = 1.8 if walks else 0.0


func _drop_kin(r: Dictionary) -> void:
	for k: Dictionary in r.get("kin", []):
		var n: Node3D = k["node"] as Node3D
		if n != null and is_instance_valid(n):
			n.queue_free()
	r["kin"] = []


## The nearest place that is known and safe: the nest or a landmark.
func _rest_place() -> Vector3:
	var best: Vector3 = _nest_pos + Vector3(0.0, 0.5, 2.2)
	for i: int in range(Wonders.LIST.size()):
		if _wonders_found.has(Wonders.LIST[i]["id"]):
			var at: Vector3 = _beside_wonder(i)
			if at.distance_to(_player.position) < best.distance_to(_player.position):
				best = at
	return best


func _beside_wonder(i: int) -> Vector3:
	var at: Vector3 = Wonders.spots()[i] + Vector3(0.0, 0.0, 13.0)
	at.y = maxf(IslandBuilder.WATER_LEVEL, island_height(at.x, at.z)) + 0.5
	return at


func _open_world_map() -> void:
	if _map_view != null or _player == null:
		return
	_close_dream_dialog()
	AudioSynth.play_click()
	_map_view = WorldMapView.new()
	_map_view.nest = _nest_pos
	_map_view.player = _player.position
	_map_view.yaw = _player.rotation.y
	_map_view.found = _wonders_found
	for r: Dictionary in _rivals:
		if not bool(r["extinct"]):
			_map_view.marks.append({"at": r["home"], "color": UITheme.ACCENT_GREEN if bool(r["allied"]) else UITheme.ACCENT_AMBER})
	_map_view.closed.connect(_close_world_map)
	_map_view.travel.connect(_travel_to)
	_canvas.add_child(_map_view)
	TouchInput.set_gameplay_capture(false)


func _close_world_map() -> void:
	if _map_view != null:
		_map_view.queue_free()
		_map_view = null
	TouchInput.set_gameplay_capture(true)


func _travel_to(to: Vector3) -> void:
	_close_world_map()
	var goal: Vector3 = to + Vector3(0.0, 0.0, 2.4 if to.is_equal_approx(_nest_pos) else 13.0)
	goal.y = maxf(IslandBuilder.WATER_LEVEL, island_height(goal.x, goal.z)) + 0.4
	_player.position = goal
	_player_vel = Vector3.ZERO
	_player_vy = 0.0
	_cam_focus = Vector3.INF
	for pd: Dictionary in _packmates:
		(pd["node"] as Node3D).position = goal + Vector3(randf_range(-2.4, 2.4), 0.0, -2.2)
	AudioSynth.play_evolve()


func _update_rivals(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_active_social_target = {}
	var best_dist: float = 8.2
	var alpha_near: bool = false
	var alpha_near_tier: int = 1
	var sense_rad: float = _get_sense_radius()
	# Whoever flees to the own nest is safe there, otherwise wounds and healing cancel out for ever.
	_since_attack += delta
	var is_safe: bool = _at_home_nest() and _since_attack > 3.0
	if is_safe:
		_pack_combat_timer = 0.0

	var guard_state: Dictionary = _get_floating_label_guard_state()
	var guard_vp: Vector2 = guard_state["vp"] as Vector2
	var top_guard_y: float = float(guard_state["top_y"])
	var bottom_guard_y: float = float(guard_state["bottom_y"])
	var block_rects: Array = guard_state["blocks"] as Array
	var vp_ok: bool = guard_vp.x > 1.0 and guard_vp.y > 1.0

	for r: Dictionary in _rivals:
		if bool(r.get("extinct", false)):
			continue
		var rn: Node3D = r.get("node", null) as Node3D
		if rn == null or not is_instance_valid(rn):
			continue

		var far_off: bool = absf(rn.position.x - _player.position.x) + absf(rn.position.z - _player.position.z) > 170.0
		rn.visible = not far_off
		if far_off:
			continue
		_update_kin(r, rn, delta)

		r["attack_cd"] = maxf(0.0, float(r.get("attack_cd", 0.0)) - delta)
		r["aggro_timer"] = maxf(0.0, float(r.get("aggro_timer", 0.0)) - delta)

		_tick_poison(r, delta)
		if bool(r.get("extinct", false)):
			continue

		var is_epic: bool = bool(r["is_epic"])
		var is_alpha: bool = bool(r["is_alpha"])
		var is_rogue: bool = bool(r["is_rogue"])
		var is_allied: bool = bool(r["allied"])
		var d_player: float = rn.position.distance_to(_player.position)

		if is_epic:
			_giant_rest += delta
			if _giant_rest > 0.85 and (rn.get_node("ProceduralAnimator") as ProceduralAnimator).move_speed > 0.5:
				_on_giant_step(not _giant_other, rn)

		# Toggle floating name tag cleanly by proximity & HUD exclusion rects (360×780 portrait safe)
		var name_tag: Label3D = r.get("name_tag", null) as Label3D
		if name_tag != null and is_instance_valid(name_tag):
			_keep_on_screen(r, rn, top_guard_y, block_rects)
			var tag_vis: bool = d_player < (26.0 if not is_alpha else maxf(26.0, sense_rad * 0.65))
			if tag_vis and vp_ok and _cam != null and is_instance_valid(_cam) and name_tag.is_inside_tree():
				var tag_sp: Vector2 = GloopHUD.project_to_screen(_cam, name_tag.global_position)
				var tag_half: Vector2 = Vector2(56.0, 14.0) if is_alpha else Vector2(46.0, 12.0)
				if (
					not tag_sp.is_finite()
					or tag_sp.x < 16.0
					or tag_sp.x > guard_vp.x - 16.0
					or tag_sp.y - tag_half.y < top_guard_y
					or tag_sp.y + tag_half.y > bottom_guard_y
				):
					tag_vis = false
				else:
					var tag_rect: Rect2 = Rect2(tag_sp - tag_half, tag_half * 2.0)
					tag_rect.position.x = clampf(tag_rect.position.x, 8.0, maxf(8.0, guard_vp.x - tag_rect.size.x - 8.0))
					for br_v: Variant in block_rects:
						if tag_rect.intersects(br_v as Rect2):
							tag_vis = false
							break
			name_tag.visible = tag_vis
			# With a life bar both share one spot, the name always sits right above the bar.
			var hurt: bool = float(r["hp"]) < float(r["max_hp"]) * 0.995
			name_tag.offset.y = (0.13 * rn.scale.y + 0.13) / name_tag.pixel_size if hurt else 0.0
			name_tag.no_depth_test = hurt
			name_tag.render_priority = 22 if hurt else 0
			name_tag.outline_render_priority = 21 if hurt else -1

		# Pulse Alpha Crown & aura highlight
		if is_alpha and not is_allied:
			var crown: Node3D = r.get("crown", null) as Node3D
			if crown != null and is_instance_valid(crown):
				crown.rotation.y += delta * 1.4
				var c_pulse: float = 1.0 + sin(_world_time * 4.5) * (0.10 if d_player < sense_rad else 0.04)
				crown.scale = Vector3.ONE * c_pulse
			if d_player < 13.5:
				alpha_near = true
				alpha_near_tier = maxi(1, int(r.get("stay_tier_spawned", 0)) + 1)

		var target: Vector3
		var move_spd: float = 1.35
		var bait: Node3D = _help.decoy(r)

		if is_epic:
			_show_giant_life(r, d_player)
		else:
			GameFeel.update_hp_bar(rn, float(r["hp"]) / maxf(1.0, float(r["max_hp"])), float(r["top"]) + 0.22)
			var bar: Node3D = rn.get_node_or_null("HpBar") as Node3D
			if bar != null and name_tag != null:
				bar.position.y = name_tag.position.y
		_tick_hunting_instinct(r, d_player, delta)
		if is_safe and not is_allied and (float(r["aggro_timer"]) > 0.0 or float(r["wind"]) > 0.0):
			r["aggro_timer"] = 0.0
			r["wind"] = 0.0
			r["calm"] = 8.0
			_set_status("Am Nest bist du sicher. %s gibt auf." % str(r["name"]))
		r["stun"] = maxf(0.0, float(r.get("stun", 0.0)) - delta)
		if float(r["stun"]) > 0.0:
			target = rn.position
			r["wind"] = 0.0
		elif float(r["wind"]) > 0.0:
			target = rn.position
			_wind_up(r, rn, bait, delta)
		elif is_epic:
			# Giant Epic patrols wide loop around outer island; lunges if player gets close
			r["wander_ang"] = float(r["wander_ang"]) + delta * 0.14 / WORLD_SCALE
			var ang: float = float(r["wander_ang"])
			if d_player < 9.5 and not is_safe or bait != null:
				target = bait.position if bait != null else _player.position
				move_spd = 2.6
				_start_strike(r, rn, target)
			else:
				target = Vector3(cos(ang) * 34.0 * WORLD_SCALE, 0.0, sin(ang) * 34.0 * WORLD_SCALE)
				if bool(r.get("wild", false)):
					target = (r["home"] as Vector3) + Vector3(cos(ang * 4.0), 0.0, sin(ang * 4.0)) * 26.0
				move_spd = 1.8
		elif float(r["aggro_timer"]) > 0.0 and not is_allied:
			# Retaliates when attacked
			target = bait.position if bait != null else _player.position
			move_spd = 2.8 if is_alpha or is_rogue else 2.2
			_start_strike(r, rn, target)
		elif is_rogue:
			# Rogue roams widely between Mushroom Grove and Forest
			r["wander_ang"] = float(r["wander_ang"]) + delta * 0.25
			var rang: float = float(r["wander_ang"])
			var home_r: Vector3 = r["home"] as Vector3
			target = home_r + Vector3(cos(rang) * 11.0, 0.0, sin(rang * 1.3) * 10.0)
			move_spd = 1.65
		else:
			r["wander_ang"] = float(r["wander_ang"]) + delta * 0.42
			var home: Vector3 = r["home"] as Vector3
			target = home + Vector3(cos(float(r["wander_ang"])) * 3.8, 0.0, sin(float(r["wander_ang"])) * 3.8)

		# Whoever attacks stops in front of its prey, not inside of it.
		var keep: float = 0.0
		if target == _player.position or bait != null and target == bait.position:
			keep = 3.0 if is_epic else 2.1
		target.y = _footing(island_height(target.x, target.z))
		var diff: Vector3 = target - rn.position
		if not diff.is_finite():
			diff = Vector3.ZERO
		var diff_len: float = diff.length()
		var max_step: float = move_spd * delta * 2.2
		var step_v: Vector3 = (diff / diff_len) * minf(maxf(0.0, diff_len - keep), max_step) if (diff_len > 0.001 and is_finite(max_step) and max_step > 0.0) else Vector3.ZERO
		rn.position += step_v
		rn.position.y = _footing(island_height(rn.position.x, rn.position.z))
		if diff_len > 0.15:
			rn.rotation.y = lerp_angle(rn.rotation.y, atan2(diff.x, diff.z), clampf(delta * 4.5, 0.0, 1.0))
		_apply_terrain_ik(rn, delta, true, 0.0, false)

		var anim: ProceduralAnimator = rn.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if anim != null:
			anim.move_speed = 1.8 if step_v.length() > 0.01 else 0.0

		if d_player < best_dist and not is_epic and not is_allied:
			best_dist = -1.0 if _tap != null and is_same(_tap.selected, r) else d_player
			_active_social_target = r

	if alpha_near and not _alpha_was_near and _alpha_warn_cd <= 0.0:
		AudioSynth.play_alpha_warning()
		TouchInput.vibrate(24)
		_alpha_warn_cd = 10.0
	_alpha_was_near = alpha_near

	_show_threat(alpha_near_tier)


## Close up the space above a tall enemy ends under the top bar: name and life bar slide down with it.
func _keep_on_screen(r: Dictionary, rn: Node3D, top_y: float, blocks: Array) -> void:
	var tag: Label3D = r["name_tag"] as Label3D
	var high: float = float(r["top"]) + 0.22
	var at: Vector3 = rn.position + Vector3(0.0, high * rn.scale.y, 0.0)
	if float(r["hp"]) < float(r["max_hp"]) * 0.995 and _cam != null and _cam.is_inside_tree() and not _cam.is_position_behind(at):
		var spot: Vector2 = _cam.unproject_position(at)
		var on: float = spot.y
		var unit: float = _cam.unproject_position(at - Vector3(0.0, 0.5, 0.0)).y - on
		var wide: float = unit * 2.0 * 1.2 * rn.scale.x
		for b: Rect2 in blocks:
			if b.position.y < get_viewport().get_visible_rect().size.y * 0.35 and spot.x + wide > b.position.x and spot.x - wide < b.end.x:
				top_y = maxf(top_y, b.end.y)
		# The name above the bar needs room as well.
		var missing: float = top_y + unit * 1.1 - on
		if missing > 0.0 and unit > 1.0:
			high = maxf(high * 0.45, high - missing / unit * 0.5 / rn.scale.y)
	tag.position.y = lerpf(tag.position.y, high, 0.18)


static func strike_reach(r: Dictionary) -> float:
	return 4.6 if bool(r["is_epic"]) else 3.0


static func strike_time(r: Dictionary) -> float:
	return 0.9 if bool(r["is_epic"]) else 0.6


## The enemy stops, opens its jaw and marks its reach on the ground. The jaw snaps shut when the time is up.
func _start_strike(r: Dictionary, rn: Node3D, prey: Vector3) -> void:
	if float(r["attack_cd"]) > 0.0 or rn.position.distance_to(prey) >= strike_reach(r):
		return
	var secs: float = strike_time(r)
	r["wind"] = secs
	var anim: ProceduralAnimator = rn.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.trigger_emote("bite", secs / 0.52)
	for m: StrikeMark in _strike_marks:
		if not m.visible:
			m.lay(rn.position, strike_reach(r), func(x: float, z: float) -> float: return _footing(island_height(x, z)))
			r["mark"] = m
			break


func _wind_up(r: Dictionary, rn: Node3D, bait: Node3D, delta: float) -> void:
	r["wind"] = float(r["wind"]) - delta
	var mark: StrikeMark = r.get("mark") as StrikeMark
	if mark != null:
		mark.grow(1.0 - float(r["wind"]) / strike_time(r))
	if float(r["wind"]) > 0.0:
		return
	r["wind"] = 0.0
	r["mark"] = null
	r["attack_cd"] = 0.9
	var reach: float = strike_reach(r)
	if bait != null and rn.position.distance_to(bait.position) < reach:
		_help.take_hit()
	elif rn.position.distance_to(_player.position) < reach:
		var dmg: float = float(r.get("attack_dmg", 10.0))
		var shown_dmg: float = dmg * (0.8 if _has_instinct("calm") else 1.0)
		_damage_player(dmg, "%s! (-%d LP)" % ["Urgigant" if bool(r["is_epic"]) else str(r["name"]), int(round(shown_dmg))], r)
	elif bait == null:
		# A bite into thin air leaves the enemy open for a moment.
		r["attack_cd"] = 1.7
		_spawn_world_float(_player.position + Vector3(0.0, 2.1, 0.0), "Ausgewichen!", UITheme.ACCENT_GREEN, 20)
		GameFeel.sound(["play_dodge"])


## Names the worst danger nearby and points at it. The corners belong to goals and buttons, so it stands in the middle.
## A bar over the head of a giant would cover half the screen, so its life stands at the upper edge.
func _show_giant_life(r: Dictionary, gap: float) -> void:
	var ratio: float = float(r["hp"]) / maxf(1.0, float(r["max_hp"]))
	if _boss_bar == null or bool(r["allied"]) or ratio <= 0.0 or gap > (28.0 if ratio < 0.995 else 16.0):
		return
	_boss_bar.watch((r["node"] as Node3D).get_instance_id(), str(r["name"]), ratio)
	var row: Rect2 = _top_bar.get_global_rect()
	var row_end: float = row.position.x
	var chips: Array[Rect2] = []
	for chip: Control in _top_bar.get_children():
		if chip.visible:
			chips.append(chip.get_global_rect())
			row_end = maxf(row_end, chips.back().end.x)
	if _quest_card != null and _quest_card.is_visible_in_tree():
		chips.append(_quest_card.get_global_rect())
	# The round menu button sits in the upper right corner.
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var room: Rect2 = Rect2(row.position, Vector2(minf(row.end.x, screen.x - 66.0) - row.position.x, screen.y))
	_boss_bar.settle(room, row_end + 10.0, chips)


func _show_threat(alpha_tier: int) -> void:
	if _threat == null or _cam == null or not _cam.is_inside_tree():
		return
	var worst: int = 0
	var who: Dictionary = {}
	for r: Dictionary in _rivals:
		if bool(r.get("extinct", false)) or bool(r.get("allied", false)) or not is_instance_valid(r["node"]):
			continue
		var gap: float = _player.position.distance_to((r["node"] as Node3D).position)
		var rank: int = 0
		if bool(r.get("is_epic", false)):
			rank = 4 if gap < 11.5 else 0
		elif float(r.get("aggro_timer", 0.0)) > 0.0 and gap < 16.0:
			rank = 3
		elif float(r.get("hunt", 0.0)) > 0.0:
			rank = 2
		elif bool(r.get("is_alpha", false)) and gap < 13.5:
			rank = 1
		if rank > worst:
			worst = rank
			who = r
	if _help.phase == FriendHelp.Phase.COME:
		var from: Vector3 = _cam.global_transform.basis.inverse() * (_help.where() - _player.position)
		_threat.warn("%s kommt dir zu Hilfe!" % _help.friend["by"], UITheme.ACCENT_GREEN, Vector2(from.x, from.z))
		return
	if worst == 0:
		_threat.calm_down()
		return
	var line: String = [
		"", "Alpha-Räuber, Stufe %d" % alpha_tier, "%s wittert dich: sing oder flieh" % str(who.get("name", "Etwas")),
		"%s greift an!" % str(who.get("name", "Etwas")), "Urgigant! Geh auf Abstand",
	][worst]
	var way: Vector3 = _cam.global_transform.basis.inverse() * ((who["node"] as Node3D).position - _player.position)
	_threat.warn(line, UITheme.ACCENT_AMBER if worst <= 2 else UITheme.ACCENT_RED, Vector2(way.x, way.z))


## Meat eaters and loners stalk whoever comes close. A song or dance keeps them calm.
func _tick_hunting_instinct(r: Dictionary, d_player: float, delta: float) -> void:
	r["calm"] = maxf(0.0, float(r.get("calm", 0.0)) - delta)
	var predator: bool = str(r["diet"]) == "carnivore" or bool(r["is_rogue"])
	if not predator or bool(r["allied"]) or bool(r["is_epic"]) or float(r["aggro_timer"]) > 0.0:
		return
	var stalking: bool = d_player < 7.5 and float(r["calm"]) <= 0.0 and _player.position.distance_to(_nest_pos) > NEST_RANGE
	if not stalking:
		r["hunt"] = maxf(0.0, float(r.get("hunt", 0.0)) - delta)
		return
	var before: float = float(r.get("hunt", 0.0))
	r["hunt"] = before + delta
	if before <= 0.0:
		var rn: Node3D = r["node"] as Node3D
		_spawn_world_float(rn.position + Vector3(0.0, 2.3, 0.0), "!", UITheme.ACCENT_RED, 30)
		AudioSynth.play_vocal("angry", 0.8)
		_set_status("%s wittert dich! Sing schnell, weiche aus oder kämpfe." % str(r["name"]))
	elif float(r["hunt"]) > 1.7:
		r["hunt"] = 0.0
		r["aggro_timer"] = 6.0


func _tick_poison(r: Dictionary, delta: float) -> void:
	var left: float = float(r.get("poison", 0.0))
	if left <= 0.0:
		return
	r["poison"] = left - delta
	r["poison_tick"] = float(r.get("poison_tick", 0.0)) + delta
	if float(r["poison_tick"]) >= 0.8:
		r["poison_tick"] = 0.0
		_apply_damage_to_rival(r, float(r.get("poison_dmg", 3.0)), false)


func _damage_player(amount: float, msg: String, attacker: Dictionary = {}) -> void:
	if _damage_cd > 0.0 or not is_finite(amount) or amount <= 0.0:
		return
	if _has_instinct("calm"):
		amount *= 0.8
	_damage_cd = 0.55
	_player_hp = maxf(0.0, _player_hp - amount)
	GameFeel.sound(["play_hurt", "play_bite"])
	_shake = maxf(_shake, 0.16 + minf(0.24, amount * 0.007))
	GameFeel.hit_stop(self, 0.06)
	_spawn_world_float(_player.position + Vector3(0.0, 2.1, 0.0), "-%d" % int(round(amount)), UITheme.ACCENT_RED, 22)
	TouchInput.vibrate(28)
	_set_status(msg)

	# Thorns mutation reflects real contact damage onto attacking predator
	var bonuses: Dictionary = GameState.get_consequence_passive_bonuses()
	var ur_bonuses: Dictionary = GameState.get_ur_mutation_bonuses()
	var thorns_dmg: float = float(_stats.get("thorns_damage", 0.0)) + float(bonuses.get("thorns_bonus", 0.0)) + float(ur_bonuses.get("thorns_bonus", 0.0))
	if is_finite(thorns_dmg) and thorns_dmg > 0.0 and not attacker.is_empty() and not bool(attacker.get("extinct", false)):
		_apply_damage_to_rival(attacker, thorns_dmg, false, true)


func _update_collectibles(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	# 1. Berry bushes (herbivore / omnivore)
	var can_eat_plants: bool = (_diet == "herbivore" or _diet == "omnivore")
	for b: Dictionary in _berries:
		var bn: Node3D = b.get("node", null) as Node3D
		if bn == null or not is_instance_valid(bn):
			continue
		if float(b["cooldown"]) > 0.0:
			b["cooldown"] = float(b["cooldown"]) - delta
			bn.visible = false
			continue
		bn.visible = true
		if bn.position.distance_to(_player.position) < 2.0:
			if can_eat_plants:
				b["cooldown"] = 18.0
				_hunger = minf(100.0, _hunger + 34.0)
				_player_hp = minf(_player_max_hp, _player_hp + 20.0)
				var berry_dna: int = _grant_dna(5, false)
				AudioSynth.play_eat(false)
				_chew()
				TouchInput.vibrate(14)
				_spawn_world_float(bn.position + Vector3(0.0, 1.5, 0.0), "+%d DNA" % berry_dna, Color(1.0, 0.94, 0.45), 18)
				_set_status("Beeren gefressen! (+34 Hunger, +%d DNA)" % berry_dna)
			elif _food_hint_cd <= 0.0:
				_food_hint_cd = 4.0
				_set_status("Fleischfresser können keine Beeren essen – jage Beute für Fleisch!")

	# 2. Dropped meat chunks (carnivore / omnivore)
	var can_eat_meat: bool = (_diet == "carnivore" or _diet == "omnivore")
	var keep_meat: Array[Dictionary] = []
	for mc: Dictionary in _meat_chunks:
		var mn: Node3D = mc["node"] as Node3D
		if mn == null or not is_instance_valid(mn):
			continue
		mc["ttl"] = float(mc["ttl"]) - delta
		mn.rotation.y += delta * 1.8
		if float(mc["ttl"]) <= 0.0:
			mn.queue_free()
			continue
		if mn.position.distance_to(_player.position) < 2.2:
			if can_eat_meat:
				_hunger = minf(100.0, _hunger + 48.0)
				_player_hp = minf(_player_max_hp, _player_hp + 28.0)
				var meat_dna: int = _grant_dna(8, false)
				AudioSynth.play_eat(true)
				_chew()
				TouchInput.vibrate(18)
				_spawn_world_float(mn.position + Vector3(0.0, 1.4, 0.0), "+%d DNA" % meat_dna, Color(1.0, 0.86, 0.42), 18)
				_set_status("Fleisch gefressen! (+48 Hunger, +%d DNA)" % meat_dna)
				mn.queue_free()
				continue
			elif _food_hint_cd <= 0.0:
				_food_hint_cd = 4.0
				_set_status("Pflanzenfresser essen nur Beeren & Früchte!")
		keep_meat.append(mc)
	_meat_chunks = keep_meat

	# 3. Bone piles unlocking parts (highlighted by sense_radius / vision_tier)
	var sense_rad: float = _get_sense_radius()
	var v_tier: int = _get_vision_tier()
	var keep_bones: Array[Dictionary] = []
	for bp: Dictionary in _bone_piles:
		var n: Node3D = bp["node"] as Node3D
		if n == null or not is_instance_valid(n):
			continue
		n.rotation.y += delta * 1.6
		var d_bone: float = n.position.distance_to(_player.position)
		var beam: MeshInstance3D = bp.get("beam", null) as MeshInstance3D
		if beam != null and is_instance_valid(beam):
			var highlight: float = 1.0
			if d_bone < sense_rad:
				highlight = 1.0 + clampf(0.18 + float(v_tier) * 0.12, 0.18, 0.55) * (0.85 + 0.15 * sin(_world_time * 5.0))
			beam.scale = Vector3(highlight, 1.0, highlight)
		if d_bone < 2.4:
			var pid: String = str(bp.get("part_id", ""))
			if not pid.is_empty():
				GameState.unlock_part(pid)
				_has_new_part_for_editor = true
			var bone_dna: int = _grant_dna(15, false)
			AudioSynth.play_dna()
			TouchInput.vibrate(20)
			_spawn_world_float(n.position + Vector3(0.0, 1.9, 0.0), "Knochen gefunden!", Color(0.55, 0.96, 1.0), 20)
			_spawn_world_float(n.position + Vector3(0.0, 2.55, 0.0), "+%d DNA" % bone_dna, Color(1.0, 0.94, 0.45), 18)
			_set_status("Fossil entdeckt! Teil: " + str(PartCatalog.get_part(pid).get("name", pid)))
			_learn("fossil")
			n.queue_free()
		else:
			keep_bones.append(bp)
	_bone_piles = keep_bones


func _brain_level() -> int:
	return CreatureRules.level(_instincts.size())


func _has_instinct(id: String) -> bool:
	return _instincts.has(id)


func _dream_due() -> bool:
	if GameState.has_milestone("creature_complete"):
		return false
	return CreatureRules.dream_due(_brain_progress, _instincts.size())


func _dream_options() -> Array[String]:
	if not _dream_due():
		return []
	var held: int = _instincts.size()
	if held < 0 or held >= CreatureRules.DREAM_PAIRS.size():
		return []
	var out: Array[String] = []
	for opt: Variant in CreatureRules.DREAM_PAIRS[held]:
		out.append(str(opt))
	return out


func _at_home_nest() -> bool:
	return _player != null and is_instance_valid(_player) and _player.position.distance_to(_nest_pos) <= NEST_RANGE


func _has_active_alpha() -> bool:
	for r: Dictionary in _rivals:
		if bool(r.get("is_alpha", false)) and not bool(r.get("extinct", false)) and not bool(r.get("allied", false)):
			var rn: Node3D = r.get("node", null) as Node3D
			if rn != null and is_instance_valid(rn):
				return true
	return false


func _scale_all_rivals() -> void:
	var lvl: int = _brain_level()
	var hp_mult: float = CreatureRules.rival_hp(lvl)
	var dmg_mult: float = CreatureRules.rival_damage(lvl)
	for r: Dictionary in _rivals:
		if bool(r.get("extinct", false)) or bool(r.get("allied", false)):
			continue
		var old_max: float = maxf(1.0, float(r.get("max_hp", 1.0)))
		var ratio: float = clampf(float(r.get("hp", old_max)) / old_max, 0.0, 1.0)
		var base_hp: float = float(r.get("base_hp", old_max))
		var base_dmg: float = float(r.get("base_dmg", float(r.get("attack_dmg", 14.0))))
		var new_max: float = base_hp * hp_mult
		r["max_hp"] = new_max
		r["hp"] = new_max * ratio
		r["attack_dmg"] = base_dmg * dmg_mult


func _sync_dream_dock() -> void:
	var want_dream: bool = _dream_due() and not _tribal_unlocked_in_dock
	if want_dream != _dream_in_dock:
		_dream_in_dock = want_dream
		_rebuild_thumb_dock()


func _close_dream_dialog() -> void:
	if _dream != null and is_instance_valid(_dream) and _dream.is_open():
		_dream.close()
		call_deferred("_refresh_hud_exclusions")


func _on_dream_btn_pressed() -> void:
	if not _dream_due():
		return
	if _migration_active:
		_set_status("Bring dein Rudel erst zum neuen Nest.")
		return
	if not _at_home_nest():
		_set_status("Geträumt wird am Nest – der blaue Punkt auf dem Radar.")
		return
	if _dream == null or not is_instance_valid(_dream):
		return
	if _dream.is_open():
		_close_dream_dialog()
		return
	var held: int = _instincts.size()
	_dream.open(held, CreatureRules.dream_cost(held), GameState.dna_points, _dream_options())
	AudioSynth.play_click()
	call_deferred("_refresh_hud_exclusions")


func _on_dream_chosen(instinct_id: String) -> void:
	_hold_dream(instinct_id)


func _on_dream_closed() -> void:
	call_deferred("_refresh_hud_exclusions")


func _hold_dream(id: String) -> bool:
	if _migration_active:
		_set_status("Bring dein Rudel erst zum neuen Nest.")
		return false
	if not _dream_due():
		_set_status("Noch kein Traum fällig.")
		return false
	var options: Array[String] = _dream_options()
	if not options.has(id):
		_set_status("Diesen Instinkt kannst du jetzt nicht träumen.")
		return false
	if not _at_home_nest():
		_set_status("Geträumt wird am Nest – der blaue Punkt auf dem Radar.")
		return false
	var held: int = _instincts.size()
	var cost: int = CreatureRules.dream_cost(held)
	if not GameState.spend_dna(cost):
		var missing: int = maxi(1, cost - GameState.dna_points)
		_set_status("Der Traum braucht %d DNA. Dir fehlen noch %d." % [cost, missing])
		return false

	_close_dream_dialog()
	_instincts.append(id)
	_lessons.clear()
	_cap_hint_level = -1
	_refresh_max_hp(false)
	_player_hp = _player_max_hp
	_scale_all_rivals()
	if _dream != null and is_instance_valid(_dream):
		_dream.play_dream(id)
	_time_of_day = 0.30
	_day_phase_name = IslandBuilder.update_day_night(_time_of_day, _env, _sun, _moon, _water_mat, _glow_mats)

	var started_mig: bool = false
	if _instincts.size() == 1 and _migration_stage < 1:
		_start_migration(1)
		started_mig = true
	elif _instincts.size() == 3 and _migration_stage < 2:
		_start_migration(2)
		started_mig = true
	if not started_mig:
		AudioSynth.play_evolve()

	var info: Dictionary = CreatureRules.INSTINCTS.get(id, {}) as Dictionary
	_set_status("Du hast geträumt: %s – %s." % [str(info.get("name", id)), str(info.get("text", ""))])
	_sync_dream_dock()
	return true


func _learn(kind: String, factor: float = 1.0, extra: float = 0.0) -> void:
	var times: int = int(_lessons.get(kind, 0))
	var gain: float = CreatureRules.lesson(kind, times, factor) + maxf(0.0, extra)
	_lessons[kind] = times + 1
	_add_brain_progress(gain)


func _add_brain_progress(amount: float) -> void:
	if not is_finite(amount) or amount <= 0.0:
		return
	var prev: float = _brain_progress
	var cap: float = 1.0 if GameState.has_milestone("creature_complete") else CreatureRules.brain_cap(_instincts.size(), _alpha_proof)
	_brain_progress = maxf(_brain_progress, minf(cap, _brain_progress + amount))
	var upgraded: bool = false
	if _brain_progress >= 1.0:
		if _campfire_node == null:
			_spawn_tribal_campfire(false)
			upgraded = true
		var newly_complete: bool = GameState.unlock_milestone("creature_complete")
		if newly_complete:
			AudioSynth.play_milestone()
			TouchInput.vibrate(32)
			if _player != null and is_instance_valid(_player):
				_spawn_world_float(_player.position + Vector3(0.0, 3.35, 0.0), "Lagerfeuer frei!", UITheme.ACCENT_AMBER, 22)
			_set_status("Lagerfeuer bereit! Bleib frei, jage Alphas oder starte den Stamm.")
		if not _tribal_unlocked_in_dock:
			_tribal_unlocked_in_dock = true
			_dream_in_dock = false
			_rebuild_thumb_dock()
	elif not GameState.has_milestone("creature_complete") and _brain_progress >= cap - 0.0005:
		var lvl: int = _brain_level()
		if _cap_hint_level != lvl:
			_cap_hint_level = lvl
			if _instincts.size() < CreatureRules.DREAMS:
				_set_status("Dein Kopf ist voll. Träum am Nest, um weiter zu lernen.")
			elif not _alpha_proof:
				_set_status("Fast geschafft! Miss dich mit einem Alpha oder gewinne sein Herz.")
		_sync_dream_dock()
	elif prev < 0.50 and _brain_progress >= 0.50:
		upgraded = true
	if upgraded and _player != null and is_instance_valid(_player):
		_spawn_world_float(_player.position + Vector3(0.0, 2.85, 0.0), "Gehirn-Upgrade!", Color(0.42, 0.94, 1.0), 22)


func _start_migration(stage_idx: int) -> void:
	_migration_stage = stage_idx
	var site2: Vector2 = _nest_sites[mini(stage_idx, _nest_sites.size() - 1)]
	var sy: float = maxf(0.8, island_height(site2.x, site2.y))
	_migration_target = Vector3(site2.x, sy, site2.y)
	_migration_active = true

	if _migration_beacon != null and is_instance_valid(_migration_beacon):
		_migration_beacon.queue_free()
	_migration_beacon = IslandBuilder.make_migration_beacon(_migration_target)
	add_child(_migration_beacon)
	AudioSynth.play_evolve()
	_set_status("NEST-WANDERUNG! Führe dein Rudel zum grünen Leuchtfeuer!")


## Moves the home nest with everything that belongs to it.
func _settle_nest(pos: Vector3) -> void:
	_nest_pos = pos
	if _nest_ring != null and is_instance_valid(_nest_ring):
		_nest_ring.position = _nest_pos + Vector3(0.0, -0.02, 0.0)
	for hi: int in range(_hatchlings.size()):
		var hd: Dictionary = _hatchlings[hi]
		var hnode: Node3D = hd["node"] as Node3D
		var h_ang: float = float(hi) * (TAU / maxf(1.0, float(_hatchlings.size())))
		var h_pos: Vector3 = _nest_pos + Vector3(cos(h_ang) * 2.5, 0.0, sin(h_ang) * 2.5)
		h_pos.y = maxf(IslandBuilder.WATER_LEVEL, island_height(h_pos.x, h_pos.z))
		hd["home"] = _nest_pos
		if hnode != null and is_instance_valid(hnode):
			hnode.position = h_pos
	if _migration_beacon != null and is_instance_valid(_migration_beacon):
		_migration_beacon.queue_free()
		_migration_beacon = null
	if _campfire_node != null and is_instance_valid(_campfire_node):
		_campfire_node.position = _nest_pos + Vector3(0.0, 0.05, 0.0)


func _update_migrations(delta: float) -> void:
	if not _migration_active:
		return
	if _migration_beacon != null and is_instance_valid(_migration_beacon):
		_migration_beacon.rotation.y += delta * 1.4
	if _player != null and is_instance_valid(_player) and _player.position.distance_to(_migration_target) < 4.5:
		_migration_active = false
		_settle_nest(_migration_target)
		_player_hp = _player_max_hp
		_hunger = minf(100.0, _hunger + 35.0)
		var mig_dna: int = _grant_dna(25, false)
		AudioSynth.play_evolve()
		TouchInput.vibrate(24)
		_spawn_world_float(_player.position + Vector3(0.0, 2.2, 0.0), "+%d DNA" % mig_dna, Color(1.0, 0.94, 0.45), 20)
		_set_status("Neues Nest bezogen! Rudel geheilt & +%d DNA!" % mig_dna)


func _attach_home_nest_aura(nest_root: Node3D) -> void:
	_nest_fireflies.clear()
	_nest_aura_ring = null
	if nest_root == null or not is_instance_valid(nest_root):
		return
	var aura_mesh: TorusMesh = TorusMesh.new()
	aura_mesh.inner_radius = 2.80
	aura_mesh.outer_radius = 2.85
	aura_mesh.rings = 36
	aura_mesh.ring_segments = 10
	var aura_mat: StandardMaterial3D = StandardMaterial3D.new()
	aura_mat.albedo_color = Color(0.32, 0.94, 0.80, 0.20)
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	aura_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	aura_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var aura: MeshInstance3D = MeshInstance3D.new()
	aura.name = "HomeNestAuraRing"
	aura.mesh = aura_mesh
	aura.material_override = aura_mat
	aura.position = Vector3(0.0, 0.30, 0.0)
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nest_root.add_child(aura)
	_nest_aura_ring = aura

	var ff_root: Node3D = Node3D.new()
	ff_root.name = "NestFireflies"
	nest_root.add_child(ff_root)
	var ff_mesh: SphereMesh = SphereMesh.new()
	ff_mesh.radius = 0.055
	ff_mesh.height = 0.11
	ff_mesh.radial_segments = 10
	ff_mesh.rings = 6
	var ff_mat: StandardMaterial3D = StandardMaterial3D.new()
	ff_mat.albedo_color = Color(0.72, 1.0, 0.68, 0.78)
	ff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ff_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ff_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for fi: int in range(4):
		var ang: float = float(fi) * TAU / 4.0
		var mote: MeshInstance3D = MeshInstance3D.new()
		mote.name = "Firefly_%d" % fi
		mote.mesh = ff_mesh
		mote.material_override = ff_mat
		mote.position = Vector3(cos(ang) * 2.55, 0.62, sin(ang) * 2.55)
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ff_root.add_child(mote)
		_nest_fireflies.append({
			"node": mote,
			"phase": ang,
			"radius": 2.45 + 0.25 * float(fi % 2),
			"speed": 0.48 + 0.10 * float(fi % 2),
		})


func _update_nest_aura(delta: float) -> void:
	if _nest_aura_ring != null and is_instance_valid(_nest_aura_ring):
		var np: float = 0.98 + 0.04 * sin(_world_time * 2.2)
		_nest_aura_ring.scale = Vector3(np, 1.0, np)
		_nest_aura_ring.rotation.y += delta * 0.25
	for ff: Dictionary in _nest_fireflies:
		var fn: MeshInstance3D = ff.get("node", null) as MeshInstance3D
		if fn == null or not is_instance_valid(fn):
			continue
		var ph: float = float(ff.get("phase", 0.0))
		var rad: float = float(ff.get("radius", 2.5))
		var spd: float = float(ff.get("speed", 0.5))
		var ang: float = ph + _world_time * spd
		fn.position = Vector3(
			cos(ang) * rad,
			0.58 + 0.26 * sin(_world_time * 2.4 + ph),
			sin(ang) * rad
		)
		var sc: float = 0.85 + 0.25 * sin(_world_time * 4.2 + ph)
		fn.scale = Vector3.ONE * sc
	for ri: int in range(_rivals.size()):
		var r: Dictionary = _rivals[ri]
		var ra: MeshInstance3D = r.get("nest_aura", null) as MeshInstance3D
		if ra == null or not is_instance_valid(ra):
			continue
		if bool(r.get("extinct", false)):
			ra.visible = false
			continue
		ra.visible = true
		var rp: float = 0.98 + 0.035 * sin(_world_time * 1.9 + float(ri) * 1.1)
		ra.scale = Vector3(rp, 1.0, rp)
		ra.rotation.y -= delta * 0.18
		if bool(r.get("allied", false)):
			var rm: StandardMaterial3D = r.get("nest_aura_mat", null) as StandardMaterial3D
			if rm != null:
				rm.albedo_color = Color(0.32, 0.96, 0.72, 0.38)


func _spawn_tribal_campfire(silent: bool = false) -> void:
	_campfire_node = IslandBuilder.make_campfire(_nest_pos + Vector3(0.0, 0.05, 0.0))
	add_child(_campfire_node)
	if not silent:
		AudioSynth.play_evolve()
		_set_status("Lagerfeuer bereit! Optionaler Aufbruch in die Stammesphase.")


func _update_campfire(delta: float) -> void:
	if _campfire_node == null or not is_instance_valid(_campfire_node):
		return
	var flame: Node3D = _campfire_node.get_node_or_null("Flame") as Node3D
	if flame != null:
		var flicker: float = 1.0 + sin(float(Time.get_ticks_msec()) * 0.015) * 0.16
		flame.scale = Vector3(1.0, flicker, 1.0)
	var _u: float = delta


func _spawn_hatchlings() -> void:
	var baby_scales: Array[float] = [0.42, 0.36, 0.45]
	for hi: int in range(baby_scales.size()):
		var baby: Node3D = PartMeshFactory.build_creature_actor(GameState.active_creature_dna)
		MeshFuse.fuse_creature(baby)
		if baby == null:
			continue
		var sc: float = baby_scales[hi]
		baby.scale = Vector3.ONE * sc
		var ang: float = float(hi) * (TAU / float(baby_scales.size())) + 0.5
		var rad: float = 2.65
		var bx: float = _nest_pos.x + cos(ang) * rad
		var bz: float = _nest_pos.z + sin(ang) * rad
		var by: float = maxf(IslandBuilder.WATER_LEVEL, island_height(bx, bz))
		baby.position = Vector3(bx, by, bz)
		add_child(baby)
		_hatchlings.append({
			"node": baby,
			"home": _nest_pos,
			"angle": ang,
			"radius": rad + float(hi) * 0.25,
			"orbit_spd": 0.45 + float(hi) * 0.14,
			"hop_phase": float(hi) * 2.1,
			"hop_freq": 3.4 + float(hi) * 0.55,
			"hop_amp": 0.42 + float(hi % 2) * 0.18,
			"base_scale": sc,
		})


func _update_hatchlings(delta: float) -> void:
	for hd: Dictionary in _hatchlings:
		var hnode: Node3D = hd["node"] as Node3D
		if hnode == null or not is_instance_valid(hnode):
			continue
		var home: Vector3 = hd["home"] as Vector3
		var ang: float = float(hd["angle"]) + float(hd["orbit_spd"]) * delta
		hd["angle"] = ang
		var rad: float = float(hd["radius"]) + sin(_world_time * 1.1 + float(hd["hop_phase"])) * 0.45
		var tx: float = home.x + cos(ang) * rad
		var tz: float = home.z + sin(ang) * rad
		var gy: float = maxf(IslandBuilder.WATER_LEVEL, island_height(tx, tz))

		var hp: float = float(hd["hop_phase"]) + float(hd["hop_freq"]) * delta
		hd["hop_phase"] = hp
		var s_hop: float = sin(hp)
		var hop_y: float = maxf(0.0, s_hop) * float(hd["hop_amp"])
		var b_sc: float = float(hd["base_scale"])
		var squash: float = 1.0 + (0.10 if hop_y > 0.12 else -0.06)
		hnode.scale = Vector3(b_sc / sqrt(squash), b_sc * squash, b_sc / sqrt(squash))

		var diff_x: float = tx - hnode.position.x
		var diff_z: float = tz - hnode.position.z
		hnode.position = Vector3(tx, gy + hop_y, tz)
		if absf(diff_x) + absf(diff_z) > 0.002:
			hnode.rotation.y = lerp_angle(hnode.rotation.y, atan2(diff_x, diff_z), clampf(delta * 6.0, 0.0, 1.0))
		var anim: ProceduralAnimator = hnode.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if anim != null:
			anim.move_speed = 2.6


func _update_birds(delta: float) -> void:
	for bd: Dictionary in _bird_flock:
		var bnode: Node3D = bd["node"] as Node3D
		if bnode == null or not is_instance_valid(bnode):
			continue
		var c: Vector2 = bd["center"] as Vector2
		var rx: float = float(bd["radius"])
		var rz: float = float(bd["radius_z"])
		var spd: float = float(bd["speed"])
		var dir_v: float = float(bd["dir"])
		var phase: float = float(bd["phase"]) + spd * dir_v * delta
		bd["phase"] = phase

		var base_alt: float = float(bd["base_alt"])
		var bob_amp: float = float(bd["bob_amp"])
		var bob_freq: float = float(bd["bob_freq"])
		var tilt_seed: float = float(bd["tilt_seed"])

		var nx: float = c.x + cos(phase) * rx
		var nz: float = c.y + sin(phase) * rz
		var ny: float = base_alt + sin(_world_time * bob_freq + tilt_seed) * bob_amp

		# Analytic velocity tangent along ellipse (+Z forward in Godot)
		var vx: float = -sin(phase) * rx * spd * dir_v
		var vz: float = cos(phase) * rz * spd * dir_v
		var vy: float = cos(_world_time * bob_freq + tilt_seed) * bob_amp * bob_freq

		bnode.position = Vector3(nx, ny, nz)
		var horiz_spd: float = maxf(0.01, sqrt(vx * vx + vz * vz))
		bnode.rotation.y = atan2(vx, vz)
		bnode.rotation.x = clampf(-atan2(vy, horiz_spd), -0.35, 0.35)
		var target_bank: float = -0.36 * dir_v + sin(_world_time * 2.2 + tilt_seed) * 0.14
		bnode.rotation.z = lerpf(bnode.rotation.z, target_bank, clampf(delta * 3.5, 0.0, 1.0))


func _make_pollen_dot_texture(size_px: int = 16) -> ImageTexture:
	var img: Image = Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var center: float = (float(size_px) - 1.0) * 0.5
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


func _build_ambient_pollen_field() -> void:
	_pollen_tex = _make_pollen_dot_texture(16)
	_pollen_motes = CPUParticles3D.new()
	_pollen_motes.name = "SunbeamPollenMotes"
	_pollen_motes.amount = 28
	_pollen_motes.lifetime = 5.5
	_pollen_motes.preprocess = 3.0
	_pollen_motes.randomness = 0.55
	_pollen_motes.local_coords = false
	_pollen_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pollen_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_pollen_motes.emission_box_extents = Vector3(13.5, 4.2, 13.5)
	_pollen_motes.direction = Vector3(0.45, 0.85, 0.25)
	_pollen_motes.spread = 110.0
	_pollen_motes.initial_velocity_min = 0.22
	_pollen_motes.initial_velocity_max = 0.56
	_pollen_motes.gravity = Vector3(0.0, 0.08, 0.0)
	_pollen_motes.damping_min = 0.18
	_pollen_motes.damping_max = 0.36
	_pollen_motes.tangential_accel_min = -0.18
	_pollen_motes.tangential_accel_max = 0.18
	_pollen_motes.scale_amount_min = 0.65
	_pollen_motes.scale_amount_max = 1.35

	var scale_curve: Curve = Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.0))
	scale_curve.add_point(Vector2(0.22, 1.0))
	scale_curve.add_point(Vector2(0.78, 0.92))
	scale_curve.add_point(Vector2(1.0, 0.0))
	_pollen_motes.scale_amount_curve = scale_curve

	var mote_quad: QuadMesh = QuadMesh.new()
	mote_quad.size = Vector2(0.24, 0.24)
	var mote_mat: StandardMaterial3D = StandardMaterial3D.new()
	mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mote_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mote_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mote_mat.billboard_keep_scale = true
	mote_mat.vertex_color_use_as_albedo = true
	mote_mat.albedo_texture = _pollen_tex
	mote_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mote_quad.material = mote_mat
	_pollen_motes.mesh = mote_quad

	var color_ramp: Gradient = Gradient.new()
	color_ramp.set_color(0, Color(1.0, 0.90, 0.56, 0.0))
	color_ramp.add_point(0.25, Color(1.0, 0.92, 0.62, 0.48))
	color_ramp.add_point(0.62, Color(0.66, 0.96, 0.88, 0.40))
	color_ramp.set_color(color_ramp.get_point_count() - 1, Color(0.58, 0.92, 0.90, 0.0))
	_pollen_motes.color_ramp = color_ramp

	if _player != null:
		_pollen_motes.position = _player.position + Vector3(0.0, 2.4, 0.0)
	add_child(_pollen_motes)


func _update_ambient_motes(delta: float) -> void:
	if _pollen_motes != null and is_instance_valid(_pollen_motes) and _player != null:
		var mote_target: Vector3 = _player.position + Vector3(0.0, 2.4, 0.0)
		_pollen_motes.position = _pollen_motes.position.lerp(mote_target, clampf(delta * 3.5, 0.0, 1.0))
	if _ambient_motes.is_empty():
		return
	var root: Node3D = _ambient_motes.get("root", null) as Node3D
	if root != null and is_instance_valid(root) and _player != null:
		var target_p: Vector3 = _player.position + Vector3(0.0, 2.2, 0.0)
		root.position = root.position.lerp(target_p, clampf(delta * 4.0, 0.0, 1.0))
	var sun_ang: float = (_time_of_day - 0.25) * TAU
	var sun_elev: float = sin(sun_ang)
	var day_factor: float = clampf((sun_elev + 0.18) / 0.72, 0.0, 1.0)
	var pollen: CPUParticles3D = _ambient_motes.get("pollen", null) as CPUParticles3D
	var fireflies: CPUParticles3D = _ambient_motes.get("fireflies", null) as CPUParticles3D
	if pollen != null and is_instance_valid(pollen):
		pollen.emitting = day_factor > 0.35
	if fireflies != null and is_instance_valid(fireflies):
		fireflies.emitting = day_factor < 0.62


func _spawn_dust_puff(pos: Vector3) -> void:
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = randf_range(0.16, 0.26)
	sm.height = sm.radius * 1.6
	sm.radial_segments = 6
	sm.rings = 4
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	var base_col: Color = Color(0.92, 0.86, 0.72, 0.52)
	mat.albedo_color = base_col
	mat.roughness = 0.95
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = mat
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = sm
	mi.position = pos + Vector3(randf_range(-0.22, 0.22), 0.0, randf_range(-0.22, 0.22))
	add_child(mi)
	_vfx_items.append({
		"kind": "dust",
		"node": mi,
		"mat": mat,
		"base_color": base_col,
		"vel": Vector3(randf_range(-0.45, 0.45), randf_range(0.45, 0.95), randf_range(-0.45, 0.45)),
		"age": 0.0,
		"ttl": randf_range(0.42, 0.62),
	})


func _spawn_splash_ring(pos: Vector3) -> void:
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = 0.26
	tm.outer_radius = 0.34
	tm.rings = 20
	tm.ring_segments = 8
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	var base_col: Color = Color(0.84, 0.96, 1.0, 0.78)
	mat.albedo_color = base_col
	mat.emission = Color(0.55, 0.88, 1.0)
	mat.emission_energy_multiplier = 0.8
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.material = mat
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = tm
	mi.position = pos
	mi.scale = Vector3(0.55, 0.35, 0.55)
	add_child(mi)
	_vfx_items.append({
		"kind": "splash",
		"node": mi,
		"mat": mat,
		"base_color": base_col,
		"vel": Vector3.ZERO,
		"age": 0.0,
		"ttl": 0.65,
	})


func _spawn_social_vfx(world_pos: Vector3, emote: String, count: int, is_perfect: bool) -> void:
	var items: Array[Dictionary] = RhythmSocial.spawn_social_symbol_3d(self, world_pos, emote, count, is_perfect)
	for it: Dictionary in items:
		_vfx_items.append(it)


func _update_vfx(delta: float) -> void:
	if _vfx_items.is_empty():
		return
	var keep: Array[Dictionary] = []
	for item: Dictionary in _vfx_items:
		var node: Node3D = item.get("node", null) as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var age: float = float(item.get("age", 0.0)) + delta
		var ttl: float = float(item.get("ttl", 0.0))
		if not is_finite(age) or not is_finite(ttl) or ttl <= 0.0 or age >= ttl:
			node.queue_free()
			continue
		item["age"] = age
		var t: float = age / maxf(0.01, ttl)
		var kind: String = str(item.get("kind", ""))
		var mat: StandardMaterial3D = item.get("mat", null) as StandardMaterial3D
		var bcol: Color = item.get("base_color", Color.WHITE) as Color

		if kind == "dust":
			var vel: Vector3 = item.get("vel", Vector3.ZERO) as Vector3
			if not vel.is_finite():
				vel = Vector3.ZERO
			node.position += vel * delta
			item["vel"] = vel * maxf(0.0, 1.0 - delta * 2.8)
			var sc: float = lerpf(0.65, 1.85, t)
			node.scale = Vector3.ONE * sc
			if mat != null:
				mat.albedo_color = Color(bcol.r, bcol.g, bcol.b, bcol.a * (1.0 - t))
		elif kind == "splash":
			var r_sc: float = lerpf(0.55, 2.75, t)
			node.scale = Vector3(r_sc, 0.35, r_sc)
			if mat != null:
				mat.albedo_color = Color(bcol.r, bcol.g, bcol.b, bcol.a * (1.0 - t))
		elif kind == "social":
			var svel: Vector3 = item.get("vel", Vector3.ZERO) as Vector3
			if not svel.is_finite():
				svel = Vector3.ZERO
			var sway: float = sin(age * 4.5 + float(item.get("sway_phase", 0.0))) * 0.65
			node.position += Vector3(svel.x + sway, svel.y, svel.z) * delta
			node.rotation.y += float(item.get("spin", 1.8)) * delta
			var bs: float = float(item.get("base_scale", 1.0))
			var pop: float = minf(1.0, age / 0.16)
			var fade_sc: float = 1.0 - maxf(0.0, (t - 0.65) / 0.35) * 0.45
			node.scale = Vector3.ONE * (bs * lerpf(0.25, 1.0, pop) * fade_sc)
			if mat != null:
				var alpha: float = clampf(1.0 - maxf(0.0, (t - 0.45) / 0.55), 0.0, 1.0)
				mat.albedo_color = Color(bcol.r, bcol.g, bcol.b, alpha)
		keep.append(item)
	_vfx_items = keep


func _spawn_world_float(world_pos: Vector3, text: String, col: Color = Color(1.0, 0.94, 0.45), font_size: int = 18) -> void:
	if _canvas == null or not is_instance_valid(_canvas) or _cam == null or not is_instance_valid(_cam) or not is_inside_tree():
		return
	if not world_pos.is_finite() or _cam.is_position_behind(world_pos):
		return
	var screen_pos: Vector2 = GloopHUD.project_to_screen(_cam, world_pos)
	if not screen_pos.is_finite():
		return
	var guard_state: Dictionary = _get_floating_label_guard_state()
	var guard_vp: Vector2 = guard_state["vp"] as Vector2
	if guard_vp.x > 1.0 and guard_vp.y > 1.0:
		var min_x: float = 36.0
		var max_x: float = maxf(min_x, guard_vp.x - 36.0)
		var min_y: float = float(guard_state["top_y"]) + 12.0
		var max_y: float = maxf(min_y, float(guard_state["bottom_y"]) - 12.0)
		screen_pos.x = clampf(screen_pos.x, min_x, max_x)
		screen_pos.y = clampf(screen_pos.y, min_y, max_y)
	GloopHUD.spawn_floating_text(_canvas, screen_pos, text, col, font_size)


## The closest giant beast that is still alive, or null.
func _nearest_giant() -> Node3D:
	var best: Node3D = null
	var nearest: float = INF
	for r: Dictionary in _rivals:
		if bool(r.get("is_epic", false)) and not bool(r.get("extinct", false)):
			var beast: Node3D = r.get("node", null) as Node3D
			if beast != null and is_instance_valid(beast):
				var gap: float = beast.position.distance_to(_player.position)
				if gap < nearest:
					nearest = gap
					best = beast
	return best


## 1 right beside a giant beast, 0 from 16 m on.
func _giant_nearness(beast: Node3D) -> float:
	return 0.0 if beast == null else 1.0 - smoothstep(8.0, 16.0, beast.position.distance_to(_player.position))


## How upright the screen is: 0 for landscape up to square, 1 for a phone held upright.
static func _upright(screen: Vector2) -> float:
	return clampf((1.0 - screen.x / maxf(1.0, screen.y)) * 2.0, 0.0, 1.0)


func _update_camera(delta: float) -> void:
	if _cam == null or not is_instance_valid(_cam) or _player == null or not is_instance_valid(_player):
		return
	if not is_finite(_cam_pitch):
		_cam_pitch = 0.33
	if not is_finite(_cam_yaw):
		_cam_yaw = 0.0
	if not is_finite(_cam_dist):
		_cam_dist = 7.6
	_look_idle += delta
	var speed: float = Vector2(_player_vel.x, _player_vel.z).length()
	if _look_idle > 0.9 and speed > 2.0:
		# Swings slowly behind a running player. Running towards the camera leaves it alone.
		var behind: float = angle_difference(_cam_yaw, atan2(-_player_vel.x, -_player_vel.z))
		_cam_yaw += sin(behind) * 0.85 * delta * minf(speed / 8.0, 1.0)

	if not _cam_focus.is_finite() or _cam_focus.distance_to(_player.position) > 12.0:
		_cam_focus = _player.position
	# Close behind on the ground plane, softer up and down so hills and jumps do not jolt.
	var flat: float = 1.0 - exp(-delta * 16.0)
	_cam_focus.x = lerpf(_cam_focus.x, _player.position.x, flat)
	_cam_focus.z = lerpf(_cam_focus.z, _player.position.z, flat)
	_cam_focus.y = lerpf(_cam_focus.y, _player.position.y, 1.0 - exp(-delta * 8.0))
	_cam_yaw_now = lerp_angle(_cam_yaw_now, _cam_yaw, 1.0 - exp(-delta * 22.0))
	_cam_pitch_now = lerpf(_cam_pitch_now, _cam_pitch, 1.0 - exp(-delta * 22.0))

	# Close to the creature at rest, a little further back at full speed to see what is coming.
	# Beside a giant the camera steps back so that its head fits in the picture, further on a narrow screen.
	var giant: Node3D = _nearest_giant()
	var near: float = _giant_nearness(giant)
	var upright: float = _upright(get_viewport().get_visible_rect().size)
	var room: float = 1.0 + maxf(0.22 * clampf(speed / 11.0, 0.0, 1.0), lerpf(0.55, 1.5, upright) * near)
	_cam.fov = lerpf(58.0, 66.0, upright)
	_cam_dist_now = lerpf(_cam_dist_now, _cam_dist * room, 1.0 - exp(-delta * 3.0))
	var horiz: float = cos(_cam_pitch_now) * _cam_dist_now
	var offset: Vector3 = Vector3(sin(_cam_yaw_now) * horiz, sin(_cam_pitch_now) * _cam_dist_now + 1.0, cos(_cam_yaw_now) * horiz)
	# On a narrow screen the picture also moves sideways, so that player and giant share the middle.
	var lean: Vector3 = Vector3.ZERO
	if giant != null:
		var side: Vector3 = Vector3(cos(_cam_yaw_now), 0.0, -sin(_cam_yaw_now))
		lean = side * clampf(side.dot(giant.position - _player.position) * 0.5, -3.5, 3.5) * near * upright
	if _visit != null and _visit.is_dancing():
		# Both dancers share the picture.
		lean = ((_visit.host["node"] as Node3D).position - _player.position) * 0.5
	_cam_lean = _cam_lean.lerp(lean, 1.0 - exp(-delta * 3.0))
	var look_target: Vector3 = _cam_focus + _cam_lean + Vector3(0.0, 1.05, 0.0)
	var eye: Vector3 = _cam_focus + _cam_lean + offset
	eye.y = maxf(eye.y, maxf(IslandBuilder.WATER_LEVEL, island_height(eye.x, eye.z)) + 0.9)
	_cam.position = eye
	if not _cam.position.is_equal_approx(look_target):
		_cam.look_at(look_target)
	_shake = GameFeel.shake(_cam, _shake, delta)
	GameFeel.set_view_line(_cam.global_position, _player.global_position + Vector3(0.0, 0.9, 0.0), 1.0)


func _on_pinch(d: float) -> void:
	if not is_finite(d):
		return
	_cam_dist = clampf(_cam_dist - d * 3.0, 4.5, 22.0)


func _on_orbit(delta_v: Vector2) -> void:
	if not delta_v.is_finite():
		return
	_look_idle = 0.0
	_cam_yaw -= delta_v.x * 0.0065
	_cam_pitch = clampf(_cam_pitch + delta_v.y * 0.0045, 0.10, 1.15)


func _trigger_wheel_action(idx: int) -> void:
	if _action_cd > 0.0 or _player == null or not is_instance_valid(_player) or idx < 0 or idx >= 4:
		return
	var dash_cd_raw: float = float(_stats.get("dash_cooldown_mult", 1.0))
	var dash_cd_mult: float = clampf(dash_cd_raw if is_finite(dash_cd_raw) else 1.0, 0.45, 1.5)
	_action_cd = 0.42
	var anim: ProceduralAnimator = _player.get_node_or_null("ProceduralAnimator") as ProceduralAnimator

	if _wheel_mode == "social":
		var acts: Array[String] = ["sing", "dance", "charm", "pose"]
		var act: String = acts[idx]
		if anim != null:
			anim.trigger_emote(act, 0.85)
		if _traces != null:
			if _visit.is_dancing():
				_visit.step(idx)
			else:
				_traces.call_out(idx)
		AudioSynth.play_sing(1.0 + float(idx) * 0.15)
		_spawn_social_vfx(_player.position + Vector3(0.0, 1.9, 0.0), act, 3, false)

		if (
			not _active_social_target.is_empty()
			and not bool(_active_social_target.get("extinct", false))
			and not bool(_active_social_target.get("allied", false))
			and _rhythm != null
		):
			_active_social_target["calm"] = maxf(float(_active_social_target.get("calm", 0.0)), 3.0)
			var social_pow: int = maxi(0, int(_stats.get("social_power", 2)))
			var eval: Dictionary = _rhythm.evaluate_input(act, social_pow, _packmates.size())
			var gain_raw: float = float(eval.get("ally_gain", 0.0))
			var gain: float = maxf(0.0, gain_raw) if is_finite(gain_raw) else 0.0
			gain *= CreatureRules.song_gain(_brain_level())
			if _has_instinct("voice"):
				gain *= 1.25
			var dna_bonus_base: int = int(eval.get("dna", 0))
			var grade: String = str(eval.get("grade", ""))
			var is_perf: bool = (grade == "PERFEKT!")
			if dna_bonus_base > 0:
				var dna_bonus: int = _grant_dna(dna_bonus_base, false)
				_spawn_world_float(_player.position + Vector3(0.0, 2.5, 0.0), "+%d DNA" % dna_bonus, Color(1.0, 0.94, 0.45), 18)

			# Packmate chorus animation on successful rhythm match!
			if bool(eval.get("hit", false)):
				TouchInput.vibrate(16)
				_active_social_target["calm"] = 9.0
				_active_social_target["hunt"] = 0.0
				if not grade.is_empty():
					var g_col: Color = UITheme.ACCENT_AMBER if is_perf else UITheme.ACCENT_GREEN
					_spawn_world_float(_player.position + Vector3(0.0, 3.0, 0.0), grade, g_col, 20 if is_perf else 18)
				if is_perf:
					_spawn_social_vfx(_player.position + Vector3(0.0, 2.15, 0.0), act, 4, true)
				for pd: Dictionary in _packmates:
					var mn: Node3D = pd.get("node", null) as Node3D
					if mn != null and is_instance_valid(mn):
						var ma: ProceduralAnimator = mn.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
						if ma != null:
							ma.trigger_emote(act, 0.85)
						_spawn_social_vfx(mn.position + Vector3(0.0, 1.5, 0.0), act, 2, is_perf)
				var r_node: Node3D = _active_social_target.get("node", null) as Node3D
				if r_node != null and is_instance_valid(r_node):
					var r_anim: ProceduralAnimator = r_node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
					if r_anim != null:
						r_anim.trigger_emote(act, 0.75)
					_spawn_social_vfx(r_node.position + Vector3(0.0, 1.85, 0.0), act, 3, is_perf)

			var prev_prog: float = float(_active_social_target.get("ally_progress", 0.0))
			if not is_finite(prev_prog):
				prev_prog = 0.0
			_active_social_target["ally_progress"] = clampf(prev_prog + gain, 0.0, 100.0)
			if float(_active_social_target["ally_progress"]) >= 100.0:
				_on_rival_allied(_active_social_target)
	else:
		_perform_attack(idx, anim, dash_cd_mult)


## Bite: hard hit on one target. Strike: hits everyone around and pushes them back.
## Spit: long range with poison. Charge: dash that stuns.
func _perform_attack(idx: int, anim: ProceduralAnimator, dash_cd_mult: float) -> void:
	var atk: Dictionary = ATTACKS[idx]
	var act: String = str(atk["id"])
	if _attack_cds[idx] > 0.0:
		return
	_action_cd = 0.24
	_since_attack = 0.0
	_attack_cds[idx] = float(atk["cd"]) * (dash_cd_mult if act == "charge" else 1.0)

	var fwd: Vector3 = Vector3(sin(_player.rotation.y), 0.0, cos(_player.rotation.y))
	match act:
		"charge":
			if not _player_vel.is_finite():
				_player_vel = Vector3.ZERO
			_player_vel += fwd * 9.0
			AudioSynth.play_dodge()
		"spit":
			AudioSynth.play_poison()
		_:
			AudioSynth.play_bite()
	if anim != null:
		anim.trigger_emote(act, 0.75)
	TouchInput.vibrate(22)

	var bonuses: Dictionary = GameState.get_consequence_passive_bonuses()
	var ur_bonuses: Dictionary = GameState.get_ur_mutation_bonuses()
	var w_mult_raw: float = float(bonuses.get("weapon_mult", 1.0)) * float(ur_bonuses.get("weapon_mult", 1.0))
	var w_mult: float = maxf(0.1, w_mult_raw) if is_finite(w_mult_raw) else 1.0
	if _has_instinct("jaws"):
		w_mult *= 1.20
	var stat: float = maxf(0.0, float(int(_stats.get(act, 0))))
	var dmg: float = maxf(1.0, (float(atk["base"]) + stat * float(atk["per_stat"])) * w_mult)

	var hits: Array[Dictionary] = []
	var best_d: float = float(atk["reach"])
	for r: Dictionary in _rivals:
		if bool(r.get("extinct", false)) or bool(r.get("allied", false)):
			continue
		var rn: Node3D = r.get("node", null) as Node3D
		if rn == null or not is_instance_valid(rn):
			continue
		var d: float = rn.position.distance_to(_player.position)
		if act == "strike":
			if d < float(atk["reach"]):
				hits.append(r)
		elif d < best_d:
			best_d = d
			hits = [r]
			# The chosen animal is the one to hit, even if another stands closer.
			if _tap != null and is_same(_tap.selected, r):
				best_d = -1.0
	if hits.is_empty():
		return

	_pack_combat_target = hits[0]
	_pack_combat_timer = 5.5
	_shake = maxf(_shake, 0.10)
	GameFeel.hit_stop(self, 0.045)
	for r: Dictionary in hits:
		var rn: Node3D = r["node"] as Node3D
		var away: Vector3 = rn.position - _player.position
		away.y = 0.0
		away = away.normalized() if away.length_squared() > 0.0001 else fwd
		var push: float = 0.0 if bool(r["is_epic"]) else 1.0
		match act:
			"strike":
				rn.position += away * 1.7 * push
				r["stun"] = 0.35 * push
			"spit":
				r["poison"] = 4.0
				r["poison_dmg"] = (3.0 + stat * 1.5) * w_mult
			"charge":
				rn.position += away * 0.9 * push
				r["stun"] = 1.3 if push > 0.0 else 0.4
			_:
				rn.position += away * 0.35 * push
		_apply_damage_to_rival(r, dmg, false)


func _handle_alpha_mastered(world_pos: Vector3) -> String:
	var prev_tier: int = maxi(0, GameState.creature_stay_tier)
	GameState.creature_stay_tier = prev_tier + 1
	_alphas_handled += 1
	GameState.record_challenge_progress("creature_alpha_pack", 1)
	var bonus_dna: int = _grant_dna(25 + prev_tier * 15, true)
	_alpha_respawn_timer = 14.0

	var mut_msg: String = ""
	for mut_id: String in UR_MUTATION_ORDER:
		if GameState.unlock_ur_mutation(mut_id):
			var mut_lbl: String = str(UR_MUTATION_LABELS.get(mut_id, mut_id))
			AudioSynth.play_milestone()
			_refresh_max_hp(false)
			_spawn_world_float(world_pos + Vector3(0.0, 3.6, 0.0), "Ur-Mutation: %s!" % mut_lbl, UITheme.ACCENT_PURPLE, 21)
			mut_msg = " · Ur-Mutation: %s!" % mut_lbl
			break

	_spawn_world_float(world_pos + Vector3(0.0, 2.95, 0.0), "Alpha-Bonus +%d DNA" % bonus_dna, UITheme.ACCENT_AMBER, 19)
	return " (Stufe %d%s)" % [GameState.creature_stay_tier + 1, mut_msg]


func _show_rival_as_friend(r: Dictionary) -> void:
	var ring_node: Node3D = r.get("ring", null) as Node3D
	if ring_node != null and is_instance_valid(ring_node):
		var status_mi: MeshInstance3D = ring_node as MeshInstance3D
		if status_mi == null:
			status_mi = ring_node.get_node_or_null("StatusRing") as MeshInstance3D
		if status_mi != null:
			var gmat: StandardMaterial3D = PartMeshFactory.make_solid_material(UITheme.ACCENT_GREEN, 0.35, 0.0, Color(0.18, 0.85, 0.36))
			gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gmat.albedo_color = Color(UITheme.ACCENT_GREEN.r, UITheme.ACCENT_GREEN.g, UITheme.ACCENT_GREEN.b, 0.84)
			status_mi.material_override = gmat

	var crown_node: Node3D = r.get("crown", null) as Node3D
	if crown_node != null and is_instance_valid(crown_node):
		crown_node.visible = false

	var name_tag: Label3D = r.get("name_tag", null) as Label3D
	if name_tag != null and is_instance_valid(name_tag):
		name_tag.modulate = UITheme.ACCENT_GREEN


func _on_rival_allied(r: Dictionary) -> void:
	if bool(r.get("allied", false)) or bool(r.get("extinct", false)):
		return
	r["allied"] = true
	SharedWorldManager.report_encounter(str(r.get("player_id", "")), "befriended")
	_social_score += 1
	var is_alpha: bool = bool(r["is_alpha"])
	var is_special: bool = is_alpha or bool(r["is_rogue"])
	var dna_base: int = 60 if is_special else 35
	var dna_reward: int = _grant_dna(dna_base, is_alpha)
	AudioSynth.play_evolve()
	TouchInput.vibrate(25)

	_show_rival_as_friend(r)

	var alpha_suffix: String = ""
	var rn: Node3D = r.get("node", null) as Node3D
	if rn != null and is_instance_valid(rn):
		_spawn_social_vfx(rn.position + Vector3(0.0, 2.1, 0.0), "charm", 6, true)
		_spawn_world_float(rn.position + Vector3(0.0, 2.4, 0.0), "Verbündet!", Color(0.42, 1.0, 0.62), 22)
		_spawn_world_float(rn.position + Vector3(0.0, 3.05, 0.0), "+%d DNA" % dna_reward, Color(1.0, 0.94, 0.45), 19)
		if is_alpha:
			alpha_suffix = _handle_alpha_mastered(rn.position)
	elif is_alpha and _player != null and is_instance_valid(_player):
		alpha_suffix = _handle_alpha_mastered(_player.position)

	if _packmates.size() < PACK_MAX_SIZE and rn != null and is_instance_valid(rn):
		var r_dna_v: Variant = r.get("dna", GameState.active_creature_dna)
		var r_dna: Dictionary = r_dna_v as Dictionary if r_dna_v is Dictionary else GameState.active_creature_dna
		_spawn_packmate(r_dna, rn.position + Vector3(1.5, 0.0, 1.5), false)
		r["in_pack"] = true
		_set_status("Verbündet mit %s! (+%d DNA, Rudel +1)%s" % [str(r["name"]), dna_reward, alpha_suffix])
	else:
		_set_status("Verbündet mit %s! (+%d DNA)%s" % [str(r["name"]), dna_reward, alpha_suffix])
	if is_alpha and _brain_level() == 4:
		_alpha_proof = true
	_learn("friend", CreatureRules.SPECIAL_LESSON if is_special else 1.0)


func _apply_damage_to_rival(r: Dictionary, dmg: float, from_pack: bool, from_thorns: bool = false) -> void:
	if bool(r.get("extinct", false)) or not is_finite(dmg) or dmg <= 0.0:
		return
	r["hp"] = float(r.get("hp", 0.0)) - dmg
	r["aggro_timer"] = 6.0
	var rn: Node3D = r.get("node", null) as Node3D
	if rn != null and is_instance_valid(rn) and float(r["hp"]) > 0.0:
		var lbl: String = ("-%d Dornen" % int(round(dmg))) if from_thorns else ("-%d" % int(round(dmg)))
		var fcol: Color = UITheme.ACCENT_PURPLE if from_thorns else Color(1.0, 0.48, 0.36)
		# Hits alternate between both sides of the body, so that numbers neither pile up nor cover the face.
		_hit_side = -_hit_side
		var aside: Vector3 = _cam.global_basis.x * _hit_side * (0.75 * rn.scale.x + randf() * 0.35) if _cam != null else Vector3.ZERO
		var high: float = float(r.get("top", 1.8)) * rn.scale.y * randf_range(0.55, 0.75)
		_spawn_world_float(rn.position + aside + Vector3(0.0, high, 0.0), lbl, fcol, 16 if from_pack or from_thorns else 22)
	if float(r["hp"]) <= 0.0:
		r["extinct"] = true
		_drop_kin(r)
		SharedWorldManager.report_encounter(str(r.get("player_id", "")), "defeated")
		_shake = maxf(_shake, 0.22)
		GameFeel.hit_stop(self, 0.11)
		var is_alpha: bool = bool(r["is_alpha"])
		var is_special: bool = is_alpha or bool(r["is_rogue"]) or bool(r["is_epic"])
		if rn != null and is_instance_valid(rn):
			rn.visible = false
			# Drop edible meat chunks!
			var drops: int = 2 if is_special else 1
			for di: int in range(drops):
				var off: Vector3 = Vector3(float(di) * 1.4 - 0.5, 0.35, 0.4)
				var chunk: Node3D = IslandBuilder.make_meat_chunk(rn.position + off)
				add_child(chunk)
				_meat_chunks.append({"node": chunk, "ttl": 55.0})

		_combat_score += 1
		var dna_base: int = 75 if bool(r["is_epic"]) else (55 if is_special else 40)
		var dna_reward: int = _grant_dna(dna_base, is_alpha)
		AudioSynth.play_evolve()
		var alpha_suffix: String = ""
		if rn != null and is_instance_valid(rn):
			_spawn_world_float(rn.position + Vector3(0.0, 2.25, 0.0), "Besiegt!", Color(1.0, 0.52, 0.36), 22)
			_spawn_world_float(rn.position + Vector3(0.0, 2.9, 0.0), "+%d DNA" % dna_reward, Color(1.0, 0.94, 0.45), 19)
			if is_alpha:
				alpha_suffix = _handle_alpha_mastered(rn.position)
		elif is_alpha and _player != null and is_instance_valid(_player):
			alpha_suffix = _handle_alpha_mastered(_player.position)
		var by_txt: String = " (Dornen)" if from_thorns else (" (Rudel)" if from_pack else "")
		_set_status("%s gejagt%s! (+%d DNA)%s" % [str(r["name"]), by_txt, dna_reward, alpha_suffix])
		if is_alpha and _brain_level() == 4:
			_alpha_proof = true
		var hunt_factor: float = CreatureRules.GIANT_LESSON if bool(r["is_epic"]) else (CreatureRules.SPECIAL_LESSON if (is_alpha or bool(r["is_rogue"])) else 1.0)
		_learn("hunt", hunt_factor)


func _open_creature_editor() -> void:
	_close_dream_dialog()
	_has_new_part_for_editor = false
	GameState.open_editor("creature", GameState.Stage.CREATURE)


## A new pack member hatches at the nest.
func _trigger_mating_call() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if _packmates.size() >= PACK_MAX_SIZE:
		_set_status("Dein Rudel ist vollzählig (%d)." % PACK_MAX_SIZE)
		return
	if _player.position.distance_to(_nest_pos) > NEST_RANGE:
		_set_status("Nachwuchs schlüpft nur am Nest – der blaue Punkt auf dem Radar.")
		return
	if not GameState.spend_dna(MATE_COST):
		_set_status("Für Nachwuchs brauchst du %d DNA." % MATE_COST)
		return
	var anim: ProceduralAnimator = _player.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.trigger_emote("charm", 0.8)
	AudioSynth.play_sing(1.3)
	var at: Vector3 = _nest_pos + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	_spawn_packmate(GameState.active_creature_dna, at)
	_spawn_social_vfx(at + Vector3(0.0, 1.4, 0.0), "charm", 6, true)
	_spawn_world_float(at + Vector3(0.0, 2.2, 0.0), "Rudel +1", UITheme.ACCENT_GREEN, 22)
	_set_status("Nachwuchs geschlüpft! Dein Rudel zählt jetzt %d." % _packmates.size())


func _on_evolve_pressed() -> void:
	_close_dream_dialog()
	if _brain_progress < 1.0 and not GameState.has_milestone("creature_complete"):
		_set_status("Dein Gehirn ist noch nicht so weit: %d %% von 100 %%." % int(floorf(_brain_progress * 100.0)))
		return
	if _campfire_node == null:
		_spawn_tribal_campfire()
	_transitioning_to_tribal = true
	_transition_timer = 0.85
	AudioSynth.play_evolve()
	_set_status("Dein Rudel versammelt sich am Lagerfeuer… Aufbruch in die Stammesphase!")


func _update_tribal_transition(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	delta = minf(delta, 0.1)
	_transition_timer -= delta
	if _cam != null and is_instance_valid(_cam) and _campfire_node != null and is_instance_valid(_campfire_node):
		var target_cam: Vector3 = _campfire_node.position + Vector3(0.0, 4.2, 6.2)
		var look_t: Vector3 = _campfire_node.position + Vector3(0.0, 0.8, 0.0)
		_cam.position = _cam.position.lerp(target_cam, clampf(delta * 3.8, 0.0, 1.0))
		if not _cam.position.is_equal_approx(look_t):
			_cam.look_at(look_t)
	if _transition_timer <= 0.0:
		_transitioning_to_tribal = false
		_finish_creature_stage()


func _finish_creature_stage() -> void:
	var t_col: int = compute_creature_trait(_social_score, _combat_score)
	GameState.record_trait("creature", t_col)
	GameState.add_food(50)
	GameState.add_timeline_event("Das erste Feuer entzündet! Konsequenz: %s" % GameState.get_trait_label(int(GameState.consequence_history.get("creature", GameState.TraitColor.BLUE))))
	AudioSynth.play_evolve()
	GameState.dress_creature_for_tribe()
	SaveManager.save_game(0)
	_run_closed = true
	GameState.clear_stage_run(GameState.Stage.CREATURE)
	GameState.play_story_cutscene("first_fire", GameState.Stage.TRIBAL)


func _build_ui() -> void:
	_canvas = CanvasLayer.new()
	_canvas.layer = 12
	add_child(_canvas)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_root_margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_margin.add_child(vbox)

	# 1. Top HUD Bar (right-padded by gear clearance so it never overlaps top-right gear orb!)
	_top_hud_margin = MarginContainer.new()
	_top_hud_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_hud_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	vbox.add_child(_top_hud_margin)

	_top_bar = HFlowContainer.new()
	_top_bar.add_theme_constant_override("h_separation", 6)
	_top_bar.add_theme_constant_override("v_separation", 6)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_hud_margin.add_child(_top_bar)

	_dna_chip = GloopHUD.make_compact_stat_chip("dna", "%d" % GameState.dna_points, UITheme.ACCENT_AMBER)
	_polish_chip_style(_dna_chip)
	_top_bar.add_child(_dna_chip["panel"] as Control)

	_pack_chip = GloopHUD.make_compact_stat_chip("tribe", "%d/%d" % [_packmates.size(), PACK_MAX_SIZE], UITheme.ACCENT_CYAN)
	_polish_chip_style(_pack_chip)
	_top_bar.add_child(_pack_chip["panel"] as Control)

	_biome_chip = GloopHUD.make_compact_stat_chip("leaf", "Urwald · %s" % _day_phase_name, UITheme.ACCENT_GREEN)
	_polish_chip_style(_biome_chip)
	_top_bar.add_child(_biome_chip["panel"] as Control)

	_tally_chip = GloopHUD.make_compact_stat_chip("star", "Freunde 0 · Siege 0", UITheme.ACCENT_PURPLE)
	_polish_chip_style(_tally_chip)
	_top_bar.add_child(_tally_chip["panel"] as Control)

	_run_chip = GloopHUD.make_compact_stat_chip("campfire", "0:00 · Stufe %d" % (maxi(0, GameState.creature_stay_tier) + 1), UITheme.ACCENT_AMBER)
	_polish_chip_style(_run_chip)
	_top_bar.add_child(_run_chip["panel"] as Control)

	_hp_chip = GloopHUD.make_compact_progress_chip("heart", "100%", UITheme.ACCENT_GREEN, 68.0)
	_polish_chip_style(_hp_chip)
	_top_bar.add_child(_hp_chip["panel"] as Control)

	_brain_chip = GloopHUD.make_compact_progress_chip("brain", "0%", UITheme.ACCENT_CYAN, 68.0)
	_polish_chip_style(_brain_chip)
	_top_bar.add_child(_brain_chip["panel"] as Control)

	var hunger_icon: String = "meat" if _diet == "carnivore" else "leaf"
	_hunger_chip = GloopHUD.make_compact_progress_chip(hunger_icon, "100%", UITheme.ACCENT_AMBER, 68.0)
	_polish_chip_style(_hunger_chip)
	_top_bar.add_child(_hunger_chip["panel"] as Control)

	# Bottom-Left Radar Minimap sized dynamically via LayoutManager
	_radar_anchor = MarginContainer.new()
	_radar_anchor.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_radar_anchor.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_radar_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_radar_anchor)
	var radar_sz: Vector2 = LayoutManager.get_radar_size()
	_radar = GloopHUD.RadarMinimap.new(radar_sz, UITheme.ACCENT_GREEN)
	_radar_anchor.add_child(_radar)
	var open_map: Button = Button.new()
	open_map.flat = true
	open_map.focus_mode = Control.FOCUS_NONE
	open_map.tooltip_text = "Weltkarte"
	open_map.pressed.connect(_open_world_map)
	_radar_anchor.add_child(open_map)
	TouchInput.set_joystick_bottom_clearance(radar_sz.y + 24.0)

	# 2. Ultra-compact Ocean-Glass InfoPill (collapsible quest/status strip)
	_quest_card = GloopHUD.make_quest_card("Kreaturen", "Rhythmus · Jagen · Knochen", UITheme.ACCENT_CYAN, "leaf")
	_quest_card.name = "InfoPill"
	_quest_card.custom_minimum_size = Vector2(0.0, 0.0)
	var qc_sb: StyleBoxFlat = StyleBoxFlat.new()
	qc_sb.bg_color = Color(0.024, 0.088, 0.106, 0.80)
	qc_sb.border_color = Color(0.36, 0.95, 0.88, 0.42)
	qc_sb.set_border_width_all(1)
	qc_sb.border_blend = true
	UITheme._apply_drop_shape(qc_sb, 12)
	qc_sb.corner_detail = 12
	qc_sb.anti_aliasing = true
	qc_sb.anti_aliasing_size = 1.2
	qc_sb.content_margin_left = 10
	qc_sb.content_margin_right = 8
	qc_sb.content_margin_top = 4
	qc_sb.content_margin_bottom = 4
	qc_sb.shadow_color = Color(0.01, 0.04, 0.09, 0.46)
	qc_sb.shadow_size = 6
	qc_sb.shadow_offset = Vector2(0.0, 2.0)
	_quest_card.add_theme_stylebox_override("panel", qc_sb)
	var qc_v: VBoxContainer = _quest_card.get_child(0) as VBoxContainer
	if qc_v != null:
		qc_v.add_theme_constant_override("separation", 1)
	var qc_title: Label = _quest_card.find_child("TitleLabel", true, false) as Label
	if qc_title != null:
		qc_title.add_theme_font_size_override("font_size", 11)
		qc_title.add_theme_color_override("font_color", Color(0.84, 0.99, 0.97, 1.0))
		qc_title.add_theme_color_override("font_outline_color", Color(0.01, 0.05, 0.12, 0.92))
		qc_title.add_theme_constant_override("outline_size", 2)
		qc_title.add_theme_color_override("font_shadow_color", Color(0.01, 0.04, 0.09, 0.65))
		qc_title.add_theme_constant_override("shadow_offset_y", 1)
	if qc_v != null and qc_v.get_child_count() > 0:
		for qch: Node in qc_v.get_child(0).get_children():
			if qch is Button:
				var qc_toggle: Button = qch as Button
				qc_toggle.custom_minimum_size = Vector2(20.0, 18.0)
				qc_toggle.add_theme_font_size_override("font_size", 11)
				qc_toggle.add_theme_color_override("font_color", Color(0.84, 0.99, 0.97, 0.95))
	_status_lbl = _quest_card.find_child("BodyLabel", true, false) as Label
	if _status_lbl != null:
		_status_lbl.add_theme_font_size_override("font_size", 11)
		_status_lbl.add_theme_color_override("font_color", Color(0.90, 0.99, 0.98, 1.0))
		_status_lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.05, 0.12, 0.92))
		_status_lbl.add_theme_constant_override("outline_size", 2)
		_status_lbl.add_theme_color_override("font_shadow_color", Color(0.01, 0.04, 0.09, 0.65))
		_status_lbl.add_theme_constant_override("shadow_offset_y", 1)
		_status_lbl.custom_minimum_size = Vector2(150.0, 0.0)
	vbox.add_child(_quest_card)

	_threat = ThreatPill.new()
	_canvas.add_child(_threat)
	_boss_bar = BossBar.new()
	_canvas.add_child(_boss_bar)

	# Migration banner
	_migration_panel = PanelContainer.new()
	_migration_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color(0.06, 0.20, 0.16, 0.90), UITheme.ACCENT_GREEN, 14, 2))
	_migration_panel.visible = false
	_migration_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_migration_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_migration_lbl = Label.new()
	_migration_lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	_migration_lbl.add_theme_font_size_override("font_size", 14)
	_style_outlined(_migration_lbl)
	_migration_panel.add_child(_migration_lbl)
	vbox.add_child(_migration_panel)

	# Rhythm Call-and-Response Social Panel
	if _rhythm != null:
		_rhythm.build_panel(vbox)

	# Bottom-Right Ergonomic Thumb-Arc Action Orbs
	_thumb_dock_margin = MarginContainer.new()
	_thumb_dock_margin.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_thumb_dock_margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_thumb_dock_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_thumb_dock_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_thumb_dock_margin)
	_rebuild_thumb_dock()

	_dream = DreamPanel.new()
	_dream.chosen.connect(_on_dream_chosen)
	_dream.closed.connect(_on_dream_closed)
	_canvas.add_child(_dream)


func _rebuild_thumb_dock() -> void:
	if _thumb_dock_margin == null:
		return
	if _thumb_dock != null and is_instance_valid(_thumb_dock):
		_thumb_dock.queue_free()
		_thumb_dock = null
	_wheel_buttons.clear()

	var vp: Vector2 = LayoutManager.viewport_size
	var is_narrow: bool = LayoutManager.is_narrow_phone() or LayoutManager.is_portrait
	var is_short_land: bool = (not LayoutManager.is_portrait) and vp.y < 520.0
	_last_is_narrow = is_narrow
	_last_short_land = is_short_land

	# Explicit, non-clamped radii & orb diameters per viewport class (1 hub + 3 inner + 4/5 outer)
	# Mirrors tribal_stage.gd R6-A layout to guarantee >= 6px orb/OrbLabel gaps across all viewports.
	var d_in: float = 48.0
	var d_out: float = 54.0
	var rx_in: float = 128.0
	var ry_in: float = 128.0
	var rx_out: float = 232.0
	var ry_out: float = 232.0
	var has_extra_orb: bool = _tribal_unlocked_in_dock or _dream_in_dock
	var in_degs: Array[float] = [-175.0, -132.0, -90.0]
	var out_degs: Array[float] = [-176.0, -148.0, -119.0, -90.0]
	if has_extra_orb:
		out_degs = [-178.0, -153.0, -127.0, -107.0, -90.0]
	if is_narrow:
		d_in = 44.0
		d_out = 46.0
		rx_in = 106.0
		ry_in = 114.0
		rx_out = 192.0
		ry_out = 228.0
		in_degs = [-175.0, -131.0, -90.0]
		if has_extra_orb:
			out_degs = [-178.0, -153.0, -128.0, -107.0, -90.0]
		else:
			out_degs = [-176.0, -149.0, -120.0, -90.0]
	elif is_short_land:
		d_in = 44.0
		d_out = 50.0
		rx_in = 114.0
		ry_in = 114.0
		rx_out = 208.0
		ry_out = 208.0
		in_degs = [-175.0, -132.0, -90.0]
		if has_extra_orb:
			out_degs = [-178.0, -153.0, -127.0, -107.0, -90.0]
		else:
			out_degs = [-176.0, -148.0, -119.0, -90.0]

	var is_soc: bool = (_wheel_mode == "social")
	var has_wings: bool = bool(_stats.get("has_wings", false)) or int(_stats.get("glide", 0)) > 0

	# Bottom-right hub orb: Editor
	_editor_btn = UITheme.make_action_orb("paint", "Umbau", UITheme.ACCENT_CYAN, d_out)
	_editor_btn.pressed.connect(_open_creature_editor)

	# Inner arc (3 orbs): Mode Toggle, Jump/Glide, Mate
	_wheel_toggle_btn = UITheme.make_action_orb(
		"diplomacy" if is_soc else "combat",
		"Sozial" if is_soc else "Kampf",
		UITheme.ACCENT_GREEN if is_soc else UITheme.ACCENT_RED,
		d_in
	)
	_wheel_toggle_btn.pressed.connect(_toggle_wheel)

	_jump_btn = UITheme.make_action_orb("wing", "Flug" if has_wings else "Sprung", UITheme.ACCENT_BLUE, d_in)
	_jump_btn.button_down.connect(_on_jump_pressed)
	_jump_btn.button_up.connect(_on_jump_released)

	_mate_btn = UITheme.make_action_orb("egg", "Paar", UITheme.ACCENT_AMBER, d_in)
	_mate_btn.pressed.connect(_trigger_mating_call)

	var arc_orbs: Array[Button] = [_editor_btn, _wheel_toggle_btn, _jump_btn, _mate_btn]
	# Track worst-case label strings per orb so toggling Social/Combat or Sprung/Flug never overflows
	var label_variants: Array = [
		["Umbau"],
		["Sozial", "Kampf"],
		["Sprung", "Flug"],
		["Paar"],
		["Sing", "Biss"],
		["Tanz", "Hieb"],
		["Charm", "Spucke"],
		["Pose", "Sturm"],
	]

	# Outer arc: 4 context-aware emote/combat orbs (+ optional Lagerfeuer orb when Brain hits 100%)
	for wi: int in range(4):
		var idx: int = wi
		var wb: Button = UITheme.make_action_orb("sing", "Sing", UITheme.ACCENT_CYAN, d_out)
		wb.pressed.connect(func() -> void: _trigger_wheel_action(idx))
		_wheel_buttons.append(wb)
		arc_orbs.append(wb)

	if _tribal_unlocked_in_dock:
		_evolve_btn = UITheme.make_action_orb("campfire", "Feuer", UITheme.ACCENT_AMBER, d_out)
		_evolve_btn.pressed.connect(_on_evolve_pressed)
		UITheme.set_orb_active(_evolve_btn, true, UITheme.ACCENT_AMBER)
		arc_orbs.append(_evolve_btn)
		label_variants.append(["Feuer"])
		_dream_btn = null
	elif _dream_in_dock:
		var dream_icon: String = "moon" if AssetLib.icon("moon", 24) != null else "brain"
		_dream_btn = UITheme.make_action_orb(dream_icon, "Traum", UITheme.ACCENT_PURPLE, d_out)
		_dream_btn.pressed.connect(_on_dream_btn_pressed)
		arc_orbs.append(_dream_btn)
		label_variants.append(["Traum"])
		_evolve_btn = null
	else:
		_evolve_btn = null
		_dream_btn = null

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
		if lbl_font != null and oi < label_variants.size():
			var fsz: int = 10 if diam < 54.0 else 11
			var variants: Array = label_variants[oi] as Array
			for lv: Variant in variants:
				var txt: String = str(lv)
				lbl_w = maxf(lbl_w, lbl_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 16.0)
		var lbl_ext: float = 22.0 if diam < 54.0 else 23.0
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

	_thumb_dock_margin.add_child(_thumb_dock)
	_last_editor_pulse = false
	_last_mate_pulse = false
	_last_dream_near = -1
	_refresh_wheel_buttons()
	call_deferred("_sync_orb_pulses")
	call_deferred("_refresh_hud_exclusions")


func _sync_orb_pulses() -> void:
	if not is_inside_tree():
		return
	if _evolve_btn != null and is_instance_valid(_evolve_btn):
		UITheme.set_orb_pulse(_evolve_btn, _tribal_unlocked_in_dock)
	var editor_ready: bool = (GameState.dna_points >= UPGRADE_READY_DNA) or _has_new_part_for_editor
	if _editor_btn != null and is_instance_valid(_editor_btn) and editor_ready != _last_editor_pulse:
		_last_editor_pulse = editor_ready
		UITheme.set_orb_pulse(_editor_btn, editor_ready)
	var mate_ready: bool = (
		GameState.dna_points >= MATE_COST
		and _packmates.size() < PACK_MAX_SIZE
		and _player != null and is_instance_valid(_player)
		and _player.position.distance_to(_nest_pos) <= NEST_RANGE
	)
	if _mate_btn != null and is_instance_valid(_mate_btn) and mate_ready != _last_mate_pulse:
		_last_mate_pulse = mate_ready
		UITheme.set_orb_pulse(_mate_btn, mate_ready)
	if _dream_btn != null and is_instance_valid(_dream_btn):
		var near_nest: bool = _at_home_nest() and not _migration_active
		var dream_state: int = 1 if near_nest else 0
		if dream_state != _last_dream_near:
			_last_dream_near = dream_state
			if near_nest:
				_dream_btn.modulate = Color.WHITE
			UITheme.set_orb_pulse(_dream_btn, near_nest)
			if not near_nest:
				_dream_btn.modulate = Color(0.65, 0.70, 0.80, 0.62)


func _refresh_hud_exclusions() -> void:
	if not is_inside_tree():
		return
	var rects: Array[Rect2] = []
	if _radar != null and is_instance_valid(_radar):
		var rr: Rect2 = _radar.get_global_rect()
		if rr.size.x > 1.0 and rr.size.y > 1.0:
			rects.append(rr.grow(8.0))
	if _thumb_dock != null and is_instance_valid(_thumb_dock):
		for ch: Node in _thumb_dock.get_children():
			if ch is Control and is_instance_valid(ch) and (ch as Control).visible:
				var cr: Rect2 = (ch as Control).get_global_rect()
				if cr.size.x > 1.0 and cr.size.y > 1.0:
					var ex_r: Rect2 = cr.grow(5.0)
					var lbl_node: Label = ch.get_node_or_null("OrbLabel") as Label
					if lbl_node != null and lbl_node.visible:
						var lr: Rect2 = lbl_node.get_global_rect()
						if lr.size.x > 1.0 and lr.size.y > 1.0:
							ex_r = ex_r.merge(lr.grow(3.0))
					rects.append(ex_r)
	if _top_bar != null and is_instance_valid(_top_bar):
		var tr: Rect2 = _top_bar.get_global_rect()
		if tr.size.x > 1.0 and tr.size.y > 1.0:
			rects.append(tr.grow(4.0))
	if _dream != null and is_instance_valid(_dream) and _dream.is_open():
		var dr: Rect2 = _dream.panel_rect()
		if dr.size.x > 1.0 and dr.size.y > 1.0:
			rects.append(dr.grow(4.0))
	TouchInput.set_hud_exclusion_rects(rects)


func _apply_orb_visual(btn: Button, icon_name: String, short_lbl: String, accent: Color) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var diam: float = float(btn.get_meta("_orb_diameter")) if btn.has_meta("_orb_diameter") else maxf(btn.custom_minimum_size.x, 48.0)
	var icon_px: int = int(clampf(diam * 0.48, 22.0, 32.0))
	var icon_rect: TextureRect = btn.get_node_or_null("OrbIcon") as TextureRect
	if icon_rect != null and not icon_name.is_empty():
		icon_rect.texture = AssetLib.icon(icon_name, icon_px)
	var lbl: Label = btn.get_node_or_null("OrbLabel") as Label
	if lbl != null and lbl.text != short_lbl:
		lbl.text = short_lbl
	UITheme.set_gel(btn, accent, 0.62)


func _style_outlined(lbl: Label) -> void:
	if lbl == null:
		return
	lbl.add_theme_color_override("font_outline_color", Color(0.024, 0.066, 0.079, 0.95))
	lbl.add_theme_constant_override("outline_size", 4)


func _refresh_wheel_buttons() -> void:
	var social_icons: Array[String] = ["sing", "dance", "charm", "star"]
	var social_names: Array[String] = ["Sing", "Tanz", "Charm", "Pose"]
	var social_accents: Array[Color] = [UITheme.ACCENT_CYAN, UITheme.ACCENT_GREEN, UITheme.ACCENT_AMBER, UITheme.ACCENT_PURPLE]

	var combat_icons: Array[String] = ["bite", "strike", "spit", "boost"]
	var combat_names: Array[String] = ["Biss", "Hieb", "Spucke", "Sturm"]
	var combat_accents: Array[Color] = [UITheme.ACCENT_RED, UITheme.ACCENT_RED, UITheme.ACCENT_GREEN, UITheme.ACCENT_AMBER]

	var is_soc: bool = (_wheel_mode == "social")
	if _wheel_toggle_btn != null and is_instance_valid(_wheel_toggle_btn):
		_apply_orb_visual(
			_wheel_toggle_btn,
			"diplomacy" if is_soc else "combat",
			"Sozial" if is_soc else "Kampf",
			UITheme.ACCENT_GREEN if is_soc else UITheme.ACCENT_RED
		)
	for i: int in range(mini(4, _wheel_buttons.size())):
		if is_soc:
			_apply_orb_visual(_wheel_buttons[i], social_icons[i], social_names[i], social_accents[i])
		else:
			_apply_orb_visual(_wheel_buttons[i], combat_icons[i], combat_names[i], combat_accents[i])


func _on_world_event(event_text: String) -> void:
	var clean: String = event_text.strip_edges()
	if clean.is_empty():
		return
	_set_status("● %s" % clean)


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


func _best_lesson_hint() -> String:
	var f_times: int = int(_lessons.get("friend", 0))
	var h_times: int = int(_lessons.get("hunt", 0))
	if h_times >= 2 and f_times == 0:
		return "Singen lehrt gerade mehr als Jagen."
	if f_times >= 2 and h_times == 0:
		return "Jagen lehrt gerade mehr als Singen."
	var f_gain: float = CreatureRules.lesson("friend", f_times)
	var h_gain: float = CreatureRules.lesson("hunt", h_times)
	var best_kind: String = "both"
	var best_gain: float = maxf(f_gain, h_gain)
	if f_gain > h_gain + 0.001:
		best_kind = "friend"
	elif h_gain > f_gain + 0.001:
		best_kind = "hunt"
	if _wonders_found.size() < Wonders.LIST.size():
		var w_gain: float = CreatureRules.lesson("wonder", int(_lessons.get("wonder", 0)))
		if w_gain > best_gain + 0.001:
			best_gain = w_gain
			best_kind = "wonder"
	var d_gain: float = CreatureRules.lesson("duel", int(_lessons.get("duel", 0)))
	if d_gain > best_gain + 0.001:
		best_gain = d_gain
		best_kind = "duel"
	if not _bone_piles.is_empty():
		var b_gain: float = CreatureRules.lesson("fossil", int(_lessons.get("fossil", 0)))
		if b_gain > best_gain + 0.001:
			best_gain = b_gain
			best_kind = "fossil"
	match best_kind:
		"friend":
			return "Singen lehrt gerade mehr als Jagen."
		"hunt":
			return "Jagen lehrt gerade mehr als Singen."
		"wonder":
			return "Wunder lehren gerade am meisten."
		"duel":
			return "Duelle lehren gerade am meisten."
		"fossil":
			return "Fossilien lehren gerade am meisten."
		_:
			return "Singen oder Jagen lehrt gerade am meisten."


func _next_goal() -> String:
	var brain_pct: int = int(floorf(_brain_progress * 100.0))
	if _hunger < 25.0:
		return "Ziel: Friss etwas, bevor der Hunger dich schwächt."
	if _visit != null and not _visit.goal().is_empty():
		return _visit.goal()
	if _migration_active:
		return "Ziel: Führe dein Rudel zum grünen Leuchtfeuer."
	if _brain_progress >= 1.0 or GameState.has_milestone("creature_complete"):
		return "Ziel: Entzünde mit „Feuer“ das erste Lagerfeuer."
	if _dream_due():
		var cost: int = CreatureRules.dream_cost(_instincts.size())
		if GameState.dna_points >= cost:
			return "Ziel: Träum am Nest (%d DNA)." % cost
		return "Ziel: Für den Traum am Nest fehlen noch %d DNA." % (cost - GameState.dna_points)
	if _brain_level() == 4 and not _alpha_proof:
		return "Ziel: Miss dich mit einem Alpha oder freunde dich mit ihm an."
	if _social_score + _combat_score == 0:
		return "Ziel: Freunde dich mit einer Art an oder jage sie (orange Punkte)."
	return "Ziel: Lerne Neues, Gehirn %d %%. %s" % [brain_pct, _best_lesson_hint()]


func _update_hud() -> void:
	_refresh_goal()
	GloopHUD.update_stat_chip(_dna_chip, "%d" % GameState.dna_points, UITheme.ACCENT_AMBER)
	GloopHUD.update_stat_chip(_pack_chip, "%d/%d" % [_packmates.size(), PACK_MAX_SIZE], UITheme.ACCENT_CYAN)
	GloopHUD.update_stat_chip(_tally_chip, "Freunde %d · Siege %d" % [_social_score, _combat_score], UITheme.ACCENT_PURPLE)

	var cur_sec: int = int(_micro_run_elapsed) if is_finite(_micro_run_elapsed) else 0
	var stay_tier_disp: int = maxi(0, GameState.creature_stay_tier) + 1
	if cur_sec != _last_run_sec or stay_tier_disp != _last_stay_tier:
		_last_run_sec = cur_sec
		_last_stay_tier = stay_tier_disp
		var mins: int = cur_sec / 60
		var secs: int = cur_sec % 60
		GloopHUD.update_stat_chip(_run_chip, "%d:%02d · Stufe %d" % [mins, secs, stay_tier_disp], UITheme.ACCENT_AMBER)

	var player_ok: bool = _player != null and is_instance_valid(_player)
	if player_ok:
		var b_id: int = IslandBuilder.sample_biome(_player.position.x, _player.position.z, _player.position.y)
		GloopHUD.update_stat_chip(_biome_chip, "%s · %s" % [IslandBuilder.get_biome_name(b_id), _day_phase_name], UITheme.ACCENT_GREEN)

	var hp_ratio: float = (_player_hp / maxf(1.0, _player_max_hp)) if (is_finite(_player_hp) and is_finite(_player_max_hp)) else 1.0
	var hp_pct: int = clampi(int(round(hp_ratio * 100.0)), 0, 100)
	var hp_col: Color = UITheme.ACCENT_RED if hp_pct < 35 else UITheme.ACCENT_GREEN
	GloopHUD.update_stat_chip(_hp_chip, "%d%%" % hp_pct, hp_col)
	if hp_pct != _last_hp_pct and not _hp_chip.is_empty():
		_last_hp_pct = hp_pct
		var hp_b: ProgressBar = _hp_chip.get("bar", null) as ProgressBar
		if hp_b != null and is_instance_valid(hp_b):
			hp_b.value = float(hp_pct)

	var brain_pct: int = clampi(int(round(_brain_progress * 100.0)), 0, 100) if is_finite(_brain_progress) else 0
	GloopHUD.update_stat_chip(_brain_chip, "%d%%" % brain_pct, UITheme.ACCENT_CYAN)
	if brain_pct != _last_brain_pct and not _brain_chip.is_empty():
		_last_brain_pct = brain_pct
		var br_b: ProgressBar = _brain_chip.get("bar", null) as ProgressBar
		if br_b != null and is_instance_valid(br_b):
			br_b.value = float(brain_pct)

	var hunger_pct: int = clampi(int(round(_hunger)), 0, 100) if is_finite(_hunger) else 100
	var hunger_col: Color = UITheme.ACCENT_RED if hunger_pct < 25 else UITheme.ACCENT_AMBER
	GloopHUD.update_stat_chip(_hunger_chip, "%d%%" % hunger_pct, hunger_col)
	if hunger_pct != _last_hunger_pct and not _hunger_chip.is_empty():
		_last_hunger_pct = hunger_pct
		var hu_b: ProgressBar = _hunger_chip.get("bar", null) as ProgressBar
		if hu_b != null and is_instance_valid(hu_b):
			hu_b.value = float(hunger_pct)

	# Unlock optional Lagerfeuer-Orb inside thumb-arc dock when brain hits 100%
	if _brain_progress >= 1.0 and not _tribal_unlocked_in_dock:
		_tribal_unlocked_in_dock = true
		_dream_in_dock = false
		_rebuild_thumb_dock()
	else:
		_sync_dream_dock()

	_sync_orb_pulses()

	if _radar != null and is_instance_valid(_radar) and player_ok:
		var sense_rad: float = _get_sense_radius()
		var v_tier: int = _get_vision_tier()
		var blip_pulse: float = 0.8 + 0.3 * sin(_world_time * 5.2)
		var blips: Array[Dictionary] = []
		blips.append({"pos": Vector2(_nest_pos.x, _nest_pos.z), "color": UITheme.ACCENT_CYAN, "radius": 4.5})
		for r: Dictionary in _rivals:
			if bool(r.get("extinct", false)):
				continue
			var rn: Node3D = r.get("node", null) as Node3D
			if rn == null or not is_instance_valid(rn):
				continue
			var is_alpha_r: bool = bool(r.get("is_alpha", false))
			var is_epic_r: bool = bool(r.get("is_epic", false))
			var is_allied_r: bool = bool(r.get("allied", false))
			var d_r: float = rn.position.distance_to(_player.position)
			var rcol: Color = UITheme.ACCENT_GREEN if is_allied_r else (UITheme.ACCENT_RED if is_epic_r else (Color(1.0, 0.58, 0.14) if is_alpha_r else UITheme.ACCENT_AMBER))
			var r_rad: float = 3.2
			if is_epic_r:
				r_rad = 4.8
			elif is_alpha_r and not is_allied_r:
				r_rad = 4.4 * (blip_pulse if (d_r < sense_rad or v_tier >= 2) else 1.0)
			blips.append({"pos": Vector2(rn.position.x, rn.position.z), "color": rcol, "radius": r_rad})
		for bp: Dictionary in _bone_piles:
			var bn: Node3D = bp.get("node", null) as Node3D
			if bn == null or not is_instance_valid(bn):
				continue
			var d_b: float = bn.position.distance_to(_player.position)
			var b_rad: float = 2.6
			var b_col: Color = Color(1.0, 0.90, 0.35)
			if d_b < sense_rad or v_tier >= 2:
				b_rad = 3.6 * blip_pulse
				b_col = Color(0.55, 1.0, 1.0)
			blips.append({"pos": Vector2(bn.position.x, bn.position.z), "color": b_col, "radius": b_rad})
		for spot: Vector2 in (_traces.places() if _traces != null else []):
			blips.append({"pos": spot, "color": Color(0.56, 1.0, 0.88), "radius": 3.5})
		if _visit != null and _visit.place().is_finite():
			blips.append({"pos": _visit.place(), "color": Color(1.0, 0.84, 0.40), "radius": 4.5})
		_radar.set_radar_data(Vector2(_player.position.x, _player.position.z), _player.rotation.y, blips, sense_rad)

	if _migration_panel != null and is_instance_valid(_migration_panel):
		_migration_panel.visible = _migration_active
		if _migration_active and player_ok and _migration_lbl != null and is_instance_valid(_migration_lbl):
			var dist_m: int = int(round(_player.position.distance_to(_migration_target)))
			_migration_lbl.text = "NEST-WANDERUNG! Folge dem Leuchtfeuer (%dm)" % dist_m

	# Highlight requested rhythm emote orb via UITheme.set_orb_active
	var desired_idx: int = -1
	if _wheel_mode == "social" and _rhythm != null:
		desired_idx = _visit.shown() if _visit != null and _visit.is_dancing() else _rhythm.get_desired_emote_index()
	for i: int in range(_wheel_buttons.size()):
		if is_instance_valid(_wheel_buttons[i]):
			UITheme.set_orb_active(_wheel_buttons[i], i == desired_idx, UITheme.ACCENT_AMBER)
			UITheme.set_orb_cooldown(_wheel_buttons[i], _attack_cds[i] if _wheel_mode == "combat" and i < _attack_cds.size() else 0.0)


func _on_layout_changed(info: Dictionary) -> void:
	if _root_margin != null and is_instance_valid(_root_margin):
		LayoutManager.apply_safe_margins(_root_margin, 12)
	if _top_hud_margin != null and is_instance_valid(_top_hud_margin):
		_top_hud_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	if _status_lbl != null and is_instance_valid(_status_lbl):
		var max_q_w: float = maxf(140.0, LayoutManager.viewport_size.x - float(LayoutManager.get_top_right_gear_clearance()) - 42.0)
		_status_lbl.custom_minimum_size = Vector2(minf(max_q_w, 178.0 if LayoutManager.is_narrow_phone() else 230.0), 0.0)
	var safe_l: int = int(round(float(LayoutManager.safe_area_insets.get("left", 0.0))))
	var safe_r: int = int(round(float(LayoutManager.safe_area_insets.get("right", 0.0))))
	var safe_b: int = int(round(float(LayoutManager.safe_area_insets.get("bottom", 0.0))))
	var vp: Vector2 = LayoutManager.viewport_size
	var radar_sz: Vector2 = LayoutManager.get_radar_size()
	if _radar != null and is_instance_valid(_radar):
		_radar.custom_minimum_size = radar_sz
		_radar.size = radar_sz
		_radar.queue_redraw()
	if _radar_anchor != null and is_instance_valid(_radar_anchor):
		_radar_anchor.add_theme_constant_override("margin_left", 12 + safe_l)
		_radar_anchor.add_theme_constant_override("margin_bottom", 12 + safe_b)

	if _thumb_dock_margin != null and is_instance_valid(_thumb_dock_margin):
		_thumb_dock_margin.add_theme_constant_override("margin_right", 12 + safe_r)
		_thumb_dock_margin.add_theme_constant_override("margin_bottom", 12 + safe_b)

	var is_narrow: bool = bool(info.get("is_narrow_phone", false)) or bool(info.get("is_portrait", false))
	var is_short_land: bool = (not bool(info.get("is_portrait", false))) and vp.y < 520.0
	if (is_narrow != _last_is_narrow or is_short_land != _last_short_land) and _thumb_dock_margin != null:
		_rebuild_thumb_dock()

	var dock_sz: Vector2 = _thumb_dock.custom_minimum_size if (_thumb_dock != null and is_instance_valid(_thumb_dock)) else Vector2(238.0, 296.0)
	var joy_x: float = (20.0 if LayoutManager.is_narrow_phone() else 36.0) + float(safe_l)
	var joy_right: float = joy_x + 128.0
	var dock_left: float = vp.x - float(12 + safe_r) - dock_sz.x
	var joy_clear: float = radar_sz.y + 24.0
	if joy_right + 8.0 > dock_left:
		joy_clear = maxf(joy_clear, dock_sz.y + 18.0)
	TouchInput.set_joystick_bottom_clearance(joy_clear)

	if _rhythm != null and _rhythm.has_method("refresh_layout"):
		_rhythm.refresh_layout()
	_update_hud()
	call_deferred("_refresh_hud_exclusions")


func _polish_chip_style(chip: Dictionary) -> void:
	if chip.is_empty():
		return
	var panel: PanelContainer = chip.get("panel", null) as PanelContainer
	if panel != null:
		var sb: StyleBoxFlat = panel.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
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
			bg_sb.anti_aliasing = true
			bg_sb.anti_aliasing_size = 1.2
		var fill_sb: StyleBoxFlat = bar.get_theme_stylebox("fill") as StyleBoxFlat
		if fill_sb != null:
			fill_sb.border_blend = true
			fill_sb.corner_detail = 12
			fill_sb.anti_aliasing = true
			fill_sb.anti_aliasing_size = 1.2
