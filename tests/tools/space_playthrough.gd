extends SceneTree

## Headless playthrough bot that drives src/stages/space/space_stage.gd like an
## average player on a phone and reports pacing metrics until _core_reached.
##
## Run with:
##   godot --headless --path . -s tests/tools/space_playthrough.gd -- --runs=1 --skill=0.6 --style=mixed --max-min=60 --seed=3
## Optional:
##   --money=N   Override starting sporebucks (default: 5000, handed over by the civilisation stage)

const STAGE_PATH: String = "res://src/stages/space/space_stage.gd"
const CATALOG_PATH: String = "res://src/stages/space/space_catalog.gd"
const RULES_PATH: String = "res://src/stages/space/space_rules.gd"
const LIFE_BOARD_PATH: String = "res://src/stages/space/life_board.gd"

const FIXED_DT: float = 1.0 / 30.0
const YIELD_EVERY_STEPS: int = 300
const DEFAULT_RUNS: int = 1
const DEFAULT_SKILL: float = 0.6
const DEFAULT_STYLE: String = "mixed"
const DEFAULT_MAX_MIN: float = 60.0
const DEFAULT_BASE_SEED: int = 3
const DEFAULT_START_MONEY: int = 5000

const WASTED_DECISION_CHANCE: float = 0.10
const DIALOG_READ_EXTRA_SEC: float = 2.0
const STUCK_TIMEOUT_SEC: float = 6.0 * 60.0
const MISSION_CANCEL_TIMEOUT_SEC: float = 4.0 * 60.0
const STROPHE_COMMIT_TIMEOUT_SEC: float = 5.0 * 60.0
const STROPHE_EXCLUDE_SEC: float = 2.0 * 60.0
const BULWARK_RETRY_WAIT_SEC: float = 60.0
const TRACE_INTERVAL_SEC: float = 30.0
const LOW_UNVISITED_THRESHOLD: int = 10
const MONEY_SAMPLE_MINUTES: Array[int] = [1, 3, 5, 10, 15, 20, 30]
const TRACKED_RANKS: Array[int] = [2, 3, 4, 5]
const SONG_STROPHES: Array[String] = ["life", "friends", "reach", "courage"]
const VALID_STYLES: Array[String] = ["mixed", "trader", "diplomat", "warrior", "gardener", "rusher"]

const FALLBACK_SONG_OPEN_TOTAL: int = 10
const FALLBACK_REACH_SYSTEM_NEEDS: Array[int] = [6, 12, 18]
const FALLBACK_REACH_COLONY_NEEDS: Array[int] = [1, 4, 6]
const FALLBACK_FRIENDS_NEEDS: Array[int] = [1, 3, 5]
const FALLBACK_COURAGE_NEEDS: Array[int] = [1, 3, 5]
const FALLBACK_PRICE_SCALE: float = 0.40
const FALLBACK_TRADE_FLAT_PRICE: int = 250
const FALLBACK_MARKET_MIN_FACTOR: float = 0.20
const FALLBACK_MARKET_STEP: float = 0.05
const FALLBACK_MARKET_SAT_WARN: float = 0.70
const FALLBACK_NO_FAVOUR_REL_CAP: int = 79
const FALLBACK_ALLY_ACTION_MIN_REL: int = 75
const FALLBACK_ALLY_RELATION: int = 80

# Fallback enum values matching src/stages/space/space_stage.gd ZoomTier
const DEFAULT_TIER_PLANET: int = 0
const DEFAULT_TIER_SYSTEM: int = 1
const DEFAULT_TIER_GALAXY: int = 2
const DEFAULT_CORE_RANK: int = 5
const DEFAULT_CORE_RANGE: float = 6.5

const FALLBACK_MOST_SAMPLES: int = 12
const FALLBACK_COLONY_COST: int = 1500
const FALLBACK_GIFT_COST: int = 500
const FALLBACK_EMBASSY_COST: int = 1200
const FALLBACK_SUPER_DRIVE_COST: int = 1200
const FALLBACK_SPICE_STORAGE_COST: int = 700
const FALLBACK_ECO_SEED_COST: int = 200
const FALLBACK_ECO_STAB_COST: int = 850
const FALLBACK_PEACE_COST: int = 1000
const FALLBACK_WORMHOLE_KEY_COST: int = 900
const FALLBACK_MONOLITH_COST: int = 1600
const FALLBACK_MIN_CORE_CASH: int = 600
const FALLBACK_MIN_BULWARK_CASH: int = 400
const FALLBACK_MAX_DRIVE_LEVEL: int = 5

const FIXED_MISSION_OFFERS: Array[Dictionary] = [
	{
		"type": "spice_delivery",
		"icon": "gold",
		"title": "Glimmersalz-Lieferung",
		"desc": "Ernte & liefere 4 Einheiten Glimmersalz an ein Imperium.",
		"target": 4,
		"reward_sb": 1400,
		"reward_xp": 140,
	},
	{
		"type": "defend_colony",
		"icon": "combat",
		"title": "Kolonie verteidigen",
		"desc": "Zerstöre 2 Piraten- oder Eisenschwarm-Schiffe im Gefecht.",
		"target": 2,
		"reward_sb": 1800,
		"reward_xp": 180,
	},
	{
		"type": "terraform_planet",
		"icon": "leaf",
		"title": "Planet terraformen",
		"desc": "Stabilisiere einen Planeten auf T1+ mit Flora & Fauna.",
		"target": 1,
		"reward_sb": 1600,
		"reward_xp": 170,
	},
	{
		"type": "ally_empire",
		"icon": "diplomacy",
		"title": "Imperium verbünden",
		"desc": "Erreiche Verbündeten-Status (>= 80) bei einem fremden Reich.",
		"target": 1,
		"reward_sb": 2200,
		"reward_xp": 220,
	},
]

const FALLBACK_CLIMATE_SHIFTS: Dictionary = {
	"heater": Vector2(0.22, 0.0),
	"cooler": Vector2(-0.22, 0.0),
	"atmo_gen": Vector2(0.0, 0.22),
	"atmo_drain": Vector2(0.0, -0.22),
}

const FALLBACK_SPICE_PRICES: Dictionary = {
	"Rot-Glimmersalz": 380,
	"Gelb-Glimmersalz": 480,
	"Blau-Glimmersalz": 620,
	"Grün-Glimmersalz": 780,
	"Pink-Glimmersalz": 980,
	"Violett-Glimmersalz": 1350,
}

const FALLBACK_PLANTS: Array[String] = ["small", "medium", "large"]
const FALLBACK_ANIMALS: Array[String] = ["herbivore_1", "herbivore_2", "carnivore"]


func _initialize() -> void:
	_run_all()


func _run_all() -> void:
	await process_frame

	var opts: Dictionary = _parse_args(OS.get_cmdline_user_args())
	var runs: int = maxi(1, int(opts["runs"]))
	var skill: float = clampf(float(opts["skill"]), 0.0, 1.0)
	var style: String = str(opts["style"])
	var max_min: float = maxf(0.1, float(opts["max_min"]))
	var base_seed: int = int(opts["seed"])
	var start_money: int = int(opts["money"])
	var trace_enabled: bool = bool(opts["trace"])

	var game_state: Node = root.get_node_or_null("GameState")
	if game_state == null:
		printerr("space_playthrough: Missing GameState autoload.")
		quit(1)
		return

	var touch_input: Node = root.get_node_or_null("TouchInput")
	var swm: Node = root.get_node_or_null("SharedWorldManager")

	var stage_script: Script = load(STAGE_PATH) as Script
	if stage_script == null:
		printerr("space_playthrough: Could not load %s" % STAGE_PATH)
		quit(1)
		return

	var catalog_script: Script = null
	if ResourceLoader.exists(CATALOG_PATH):
		catalog_script = load(CATALOG_PATH) as Script
	var rules_script: Script = null
	if ResourceLoader.exists(RULES_PATH):
		rules_script = load(RULES_PATH) as Script
	var life_board_present: bool = ResourceLoader.exists(LIFE_BOARD_PATH)

	# Snapshot GameState so the script leaves it untouched after finishing.
	var has_serialize: bool = game_state.has_method("serialize_state")
	var restore_method: String = ""
	if game_state.has_method("deserialize_state"):
		restore_method = "deserialize_state"
	elif game_state.has_method("deserialize"):
		restore_method = "deserialize"
	var can_restore: bool = has_serialize and not restore_method.is_empty()
	var saved_state: Dictionary = {}
	if can_restore:
		var raw_state: Variant = game_state.call("serialize_state")
		if raw_state is Dictionary:
			saved_state = (raw_state as Dictionary).duplicate(true)
	var saved_stage_router: Variant = game_state.get("stage_router")
	var saved_cutscene_router: Variant = game_state.get("story_cutscene_router")
	var saved_online_enabled: bool = _get_bool(game_state, "online_enabled", true)
	var saved_swm_online: bool = _get_bool(swm, "is_online", false) if swm != null else false

	print("=== Space Playthrough Bot ===")
	print("runs=%d skill=%.2f style=%s max_min=%.1f dt=%.4f money=%d trace=%s catalog=%s rules=%s life_board=%s" % [
		runs,
		skill,
		style,
		max_min,
		FIXED_DT,
		start_money,
		"1" if trace_enabled else "0",
		"present" if catalog_script != null else "missing",
		"present" if rules_script != null else "missing",
		"present" if life_board_present else "missing",
	])

	var results: Array[Dictionary] = []
	for run_idx: int in range(runs):
		var run_seed: int = base_seed + run_idx * 1009
		var res: Dictionary = await _execute_run(
			run_idx + 1,
			run_seed,
			skill,
			style,
			max_min,
			start_money,
			trace_enabled,
			game_state,
			touch_input,
			swm,
			stage_script,
			catalog_script,
			rules_script
		)
		results.append(res)
		_print_run_result(res)

	_print_averages(results)

	if touch_input != null and _has_prop(touch_input, "move_vector"):
		touch_input.set("move_vector", Vector2.ZERO)
	if can_restore:
		game_state.call(restore_method, saved_state)
	if _has_prop(game_state, "online_enabled"):
		game_state.set("online_enabled", saved_online_enabled)
	if swm != null and _has_prop(swm, "is_online"):
		swm.set("is_online", saved_swm_online)
	if saved_stage_router is Callable:
		game_state.set("stage_router", saved_stage_router)
	if saved_cutscene_router is Callable:
		game_state.set("story_cutscene_router", saved_cutscene_router)

	quit(0)


func _parse_args(raw_args: PackedStringArray) -> Dictionary:
	var runs: int = DEFAULT_RUNS
	var skill: float = DEFAULT_SKILL
	var style: String = DEFAULT_STYLE
	var max_min: float = DEFAULT_MAX_MIN
	var base_seed: int = DEFAULT_BASE_SEED
	var start_money: int = DEFAULT_START_MONEY
	var trace: bool = false

	for arg: String in raw_args:
		if arg.begins_with("--runs="):
			var v: String = arg.substr(7).strip_edges()
			if v.is_valid_int():
				runs = maxi(1, v.to_int())
		elif arg.begins_with("--skill="):
			var v: String = arg.substr(8).strip_edges()
			if v.is_valid_float():
				skill = clampf(v.to_float(), 0.0, 1.0)
		elif arg.begins_with("--style="):
			var v: String = arg.substr(8).strip_edges().to_lower()
			if VALID_STYLES.has(v):
				style = v
		elif arg.begins_with("--max-min="):
			var v: String = arg.substr(10).strip_edges()
			if v.is_valid_float():
				max_min = maxf(0.1, v.to_float())
		elif arg.begins_with("--seed="):
			var v: String = arg.substr(7).strip_edges()
			if v.is_valid_int():
				base_seed = v.to_int()
		elif arg.begins_with("--money="):
			var v: String = arg.substr(8).strip_edges()
			if v.is_valid_int():
				start_money = maxi(0, v.to_int())
		elif arg.begins_with("--trace="):
			var v: String = arg.substr(8).strip_edges().to_lower()
			trace = (v == "1" or v == "true" or v == "yes")

	return {
		"runs": runs,
		"skill": skill,
		"style": style,
		"max_min": max_min,
		"seed": base_seed,
		"money": start_money,
		"trace": trace,
	}


func _execute_run(
	run_num: int,
	run_seed: int,
	skill: float,
	style: String,
	max_min: float,
	start_money: int,
	trace_enabled: bool,
	game_state: Node,
	touch_input: Node,
	swm: Node,
	stage_script: Script,
	catalog_script: Script,
	rules_script: Script
) -> Dictionary:
	seed(run_seed)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = run_seed

	game_state.call("reset_new_game")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--difficulty="):
			game_state.set("difficulty", arg.trim_prefix("--difficulty="))
	if _has_prop(game_state, "online_enabled"):
		game_state.set("online_enabled", false)
	if swm != null and _has_prop(swm, "is_online"):
		swm.set("is_online", false)
	game_state.set("sporebucks", start_money)

	var noop_stage: Callable = func(_stage: int, _params: Dictionary) -> void:
		pass
	var noop_cutscene: Callable = func(_cutscene_id: String, _next_stage: int) -> void:
		pass
	game_state.set("stage_router", noop_stage)
	game_state.set("story_cutscene_router", noop_cutscene)

	if touch_input != null and _has_prop(touch_input, "move_vector"):
		touch_input.set("move_vector", Vector2.ZERO)

	var stage: Node3D = stage_script.new() as Node3D
	root.add_child(stage)
	stage.set_process(false)

	var stage_consts: Dictionary = stage_script.get_script_constant_map()
	var rules_consts: Dictionary = rules_script.get_script_constant_map() if rules_script != null else {}
	var tiers: Dictionary = _read_zoom_tiers(stage_consts)
	var cfg: Dictionary = {
		"tier_planet": int(tiers["PLANET"]),
		"tier_system": int(tiers["SYSTEM"]),
		"tier_galaxy": int(tiers["GALAXY"]),
		"core_rank": _const_int(stage_consts, "CORE_RANK", DEFAULT_CORE_RANK),
		"core_range": _const_float(stage_consts, "CORE_RANGE", DEFAULT_CORE_RANGE),
		"most_samples": _const_int(stage_consts, "MOST_SAMPLES", FALLBACK_MOST_SAMPLES),
		"home_sys_idx": _get_int(stage, "_home_sys_idx", 22),
		"spice_prices": _read_spice_prices(catalog_script),
		"climate_tools": _read_free_climate_tools(catalog_script),
		"has_song_api": stage.has_method("_song_progress"),
		"has_song_open": stage.has_method("_song_open"),
		"has_tool_cost": stage.has_method("_tool_cost"),
		"has_mission_offers": stage.has_method("_mission_offers"),
		"has_bulwark_fn": stage.has_method("_is_bulwark"),
		"has_needs_favour_fn": stage.has_method("_needs_favour_for_ally"),
		"reach_system_needs": _const_int_array(rules_consts, "REACH_SYSTEM_NEEDS", FALLBACK_REACH_SYSTEM_NEEDS),
		"reach_colony_needs": _const_int_array(rules_consts, "REACH_COLONY_NEEDS", FALLBACK_REACH_COLONY_NEEDS),
		"friends_needs": _const_int_array(rules_consts, "FRIENDS_NEEDS", FALLBACK_FRIENDS_NEEDS),
		"courage_needs": _const_int_array(rules_consts, "COURAGE_NEEDS", FALLBACK_COURAGE_NEEDS),
		"song_open_total": _const_int(rules_consts, "SONG_OPEN_TOTAL", FALLBACK_SONG_OPEN_TOTAL),
		"price_scale": _const_float(rules_consts, "PRICE_SCALE", FALLBACK_PRICE_SCALE),
		"trade_flat_price": _const_int(rules_consts, "TRADE_FLAT_PRICE", FALLBACK_TRADE_FLAT_PRICE),
		"market_sat_warn": _const_float(rules_consts, "MARKET_SATURATED_WARN", FALLBACK_MARKET_SAT_WARN),
		"no_favour_rel_cap": _const_int(rules_consts, "NO_FAVOUR_REL_CAP", FALLBACK_NO_FAVOUR_REL_CAP),
		"ally_action_min_rel": _const_int(rules_consts, "ALLY_ACTION_MIN_REL", FALLBACK_ALLY_ACTION_MIN_REL),
		"ally_relation": _const_int(rules_consts, "ALLY_RELATION", FALLBACK_ALLY_RELATION),
		"catalog_script": catalog_script,
		"rules_script": rules_script,
		"species_name": _get_str(game_state, "species_name", ""),
	}

	var max_steps: int = int(ceil(max_min * 60.0 / FIXED_DT))
	var cmd_interval: float = 2.0 + (1.0 - skill) * 2.0
	var laser_interval: float = 0.35 / (0.5 + 0.5 * skill)
	var decision_timer: float = 0.0
	var laser_timer: float = 0.0

	var elapsed_sec: float = 0.0
	var reached_core: bool = false
	var stuck: bool = false

	# Snapshot initial counts so first_* tracks newly gained milestones.
	var start_colonies: int = _count_player_colonies(stage)
	var start_allies: int = _count_allies(stage)
	var start_terra_map: Dictionary = _snapshot_planet_stab_t(stage)

	var bot: Dictionary = {
		"wait_reason": "",
		"chosen_goal": "",
		"elapsed_sec": 0.0,
		"dialog_read_timer": 0.0,
		"pending_dip_actions": [],
		"dip_reason": "",
		"ally_attempts": {},
		"favour_empire": "",
		"mission_sig": "",
		"mission_last_prog": -1,
		"mission_last_prog_sec": 0.0,
		"committed_strophe": "",
		"committed_strophe_notes": -1,
		"committed_strophe_have": -1,
		"committed_strophe_spend": 0,
		"committed_strophe_last_spend": 0,
		"committed_strophe_m_sig": "",
		"committed_strophe_m_prog": -1,
		"committed_strophe_last_prog_sec": 0.0,
		"strophe_excluded_until": {},
		"target_terra_sys": -1,
		"target_terra_planet": -1,
		"target_terra_goal_t": 0,
		"target_colony_sys": -1,
		"target_colony_planet": -1,
		"target_colony_only_new": true,
		"target_friends_sys": -1,
		"target_friends_empire": "",
		"travel_dest_sys": -1,
		"travel_allow_bulwark": false,
		"travel_reason": "",
		"bulwark_need_repair": false,
		"bulwark_retry_after_sec": 0.0,
		"bulwark_retry_min_notes": 0,
		"heading_to_core": false,
		"target_sys": -1,
		"target_planet": -1,
		"orbit_sign": 1.0,
		"inc_sale": 0,
		"inc_scan": 0,
		"inc_enemies": 0,
		"inc_mission": 0,
		"inc_superpower": 0,
		"inc_other": 0,
		"spend_colony": 0,
		"spend_terra": 0,
		"spend_weapons": 0,
		"spend_diplo": 0,
		"spend_travel": 0,
		"spend_other": 0,
		"xp_sale": 0,
		"xp_scan": 0,
		"xp_enemies": 0,
		"xp_mission": 0,
		"xp_terra": 0,
		"xp_colony": 0,
		"xp_diplo": 0,
		"xp_explore": 0,
		"xp_travel": 0,
		"xp_other": 0,
		"missions_by_type": {},
		"last_command_step": false,
		"ship_losses": 0,
		"min_hull": 1.0,
		"last_status_text": _get_status_text(stage),
		"last_loss_step": -999,
		"has_song_notes_prev": {},
		"song_note_events": [],
		"rank_minutes": {},
		"first_colony_min": -1.0,
		"first_ally_min": -1.0,
		"first_terra_min": -1.0,
		"core_fight_start_min": -1.0,
		"core_fight_sec": 0.0,
		"core_attempts": 0,
		"was_core_fight": false,
		"money_at_min": {},
		"time_fighting": 0.0,
		"time_flying": 0.0,
		"time_wait_money": 0.0,
		"time_commands": 0.0,
		"did_first_sell_home": false,
		"avoid_bulwarks": true,
	}

	if bool(cfg["has_song_api"]):
		var init_notes: Dictionary = _snapshot_song_notes(stage)
		bot["has_song_notes_prev"] = init_notes

	var last_progress_sec: float = 0.0
	var next_trace_sec: float = TRACE_INTERVAL_SEC
	var baseline_sig: Dictionary = _snapshot_progress_sig(stage, game_state, cfg)

	for step: int in range(max_steps):
		if not is_instance_valid(stage):
			break

		if _get_bool(stage, "_core_reached", false):
			reached_core = true
			break

		var cur_min: float = elapsed_sec / 60.0
		bot["elapsed_sec"] = elapsed_sec
		bot["last_command_step"] = false

		# Pause commands while a visit cutscene controls the camera.
		var visits_watching: bool = _is_visits_watching(stage)
		var in_combat: bool = _is_in_combat(stage, cfg)
		var reading_dialog: bool = float(bot["dialog_read_timer"]) > 0.0
		if reading_dialog:
			bot["dialog_read_timer"] = maxf(0.0, float(bot["dialog_read_timer"]) - FIXED_DT)

		# Fast firing loop during combat (independent of slower command timer).
		if in_combat and not visits_watching:
			laser_timer -= FIXED_DT
			if laser_timer <= 0.0:
				laser_timer = laser_interval
				_exec_use_tool(stage, game_state, bot, "pulse_laser")
		else:
			laser_timer = 0.0

		# Update TouchInput.move_vector for combat circling or flying to the core.
		var steer: Vector2 = _compute_move_vector(stage, cfg, bot, in_combat, visits_watching)
		if touch_input != null and _has_prop(touch_input, "move_vector"):
			touch_input.set("move_vector", steer)

		# Player command timer (at most one command every 2.0 + (1 - skill) * 2.0 s).
		decision_timer -= FIXED_DT
		if decision_timer <= 0.0 and not visits_watching and not reading_dialog:
			decision_timer = cmd_interval
			bot["last_command_step"] = true
			if rng.randf() >= WASTED_DECISION_CHANCE:
				_decide_command(stage, game_state, rng, style, cfg, bot, in_combat)

		if _get_bool(stage, "_core_reached", false):
			reached_core = true
			break

		# Track state before simulation tick for accurate attribution.
		var pre_sb: int = _get_int(game_state, "sporebucks", 0)
		var pre_xp: int = _get_int(stage, "_captain_xp", 0)
		var pre_kills: int = _get_int(stage, "_enemies_defeated", 0)
		var pre_hp: float = _get_float(stage, "_ship_hp", 180.0)
		var pre_sys: int = _get_int(stage, "_current_sys_idx", -1)
		var pre_core_fight: bool = _get_bool(stage, "_core_fight", false)
		var pre_bulwark_fight: bool = _get_bool(stage, "_bulwark_fight", false)
		var pre_core_reached: bool = _get_bool(stage, "_core_reached", false)

		stage.call("_process", FIXED_DT)
		elapsed_sec += FIXED_DT
		cur_min = elapsed_sec / 60.0
		bot["elapsed_sec"] = elapsed_sec

		var post_sb: int = _get_int(game_state, "sporebucks", 0)
		var post_xp: int = _get_int(stage, "_captain_xp", 0)
		var post_kills: int = _get_int(stage, "_enemies_defeated", 0)
		var post_hp: float = _get_float(stage, "_ship_hp", 180.0)
		var post_max_hp: float = maxf(1.0, _get_float(stage, "_ship_max_hp", 180.0))
		var post_sys: int = _get_int(stage, "_current_sys_idx", -1)
		var post_core_fight: bool = _get_bool(stage, "_core_fight", false)
		var post_core_reached: bool = _get_bool(stage, "_core_reached", false)

		bot["min_hull"] = minf(float(bot["min_hull"]), post_hp / maxf(1.0, post_max_hp))
		# Detect ship loss (emergency warp back to homeworld).
		var status_now: String = _get_status_text(stage)
		var home_sys: int = _get_int(stage, "_home_sys_idx", 22)
		var status_changed: bool = (status_now != str(bot["last_status_text"]))
		bot["last_status_text"] = status_now
		var emergency_by_status: bool = status_changed and status_now.contains("Notfall-Warp")
		var emergency_by_state: bool = (
			step - int(bot["last_loss_step"]) > 5
			and post_sys == home_sys
			and (pre_sys != home_sys or pre_core_fight)
			and not post_core_reached
			and not post_core_fight
			and pre_hp < post_max_hp * 0.70
			and absf(post_hp - post_max_hp * 0.75) < 2.0
		)
		if (emergency_by_status or emergency_by_state) and step - int(bot["last_loss_step"]) > 5:
			bot["ship_losses"] = int(bot["ship_losses"]) + 1
			bot["last_loss_step"] = step
			bot["heading_to_core"] = false
			bot["target_sys"] = -1
			_clear_travel(bot)
			if pre_bulwark_fight:
				var cur_notes_loss: int = _count_song_notes_total(stage) if bool(cfg["has_song_api"]) else 0
				bot["bulwark_need_repair"] = true
				bot["bulwark_retry_after_sec"] = elapsed_sec + BULWARK_RETRY_WAIT_SEC
				bot["bulwark_retry_min_notes"] = cur_notes_loss + 1

		# Track core fight start, attempts, and duration.
		if post_core_fight and not bool(bot["was_core_fight"]):
			bot["core_attempts"] = int(bot["core_attempts"]) + 1
			bot["heading_to_core"] = false
			if float(bot["core_fight_start_min"]) < 0.0:
				bot["core_fight_start_min"] = cur_min
		if post_core_fight or pre_core_fight:
			bot["core_fight_sec"] = float(bot["core_fight_sec"]) + FIXED_DT
		bot["was_core_fight"] = post_core_fight

		# Attribute income/XP gained during _process.
		var dsb: int = post_sb - pre_sb
		var dxp: int = post_xp - pre_xp
		var just_finished_core: bool = post_core_reached and not pre_core_reached
		if just_finished_core:
			if dsb >= 10000:
				bot["inc_other"] = int(bot["inc_other"]) + 10000
				dsb -= 10000
			if dxp >= 650:
				bot["xp_other"] = int(bot["xp_other"]) + 650
				dxp -= 650
		if post_kills > pre_kills:
			if dsb > 0:
				bot["inc_enemies"] = int(bot["inc_enemies"]) + dsb
			if dxp > 0:
				bot["xp_enemies"] = int(bot["xp_enemies"]) + dxp
		else:
			if dsb > 0:
				bot["inc_other"] = int(bot["inc_other"]) + dsb
			elif dsb < 0:
				bot["spend_other"] = int(bot["spend_other"]) + (-dsb)
			if dxp > 0:
				bot["xp_other"] = int(bot["xp_other"]) + dxp

		# Record milestones (ranks, song notes, first colony, first ally, first terraform).
		_update_milestones(stage, catalog_script, cfg, bot, cur_min, start_colonies, start_allies, start_terra_map)

		# Sample money at target minutes.
		var money_samples: Dictionary = bot["money_at_min"] as Dictionary
		for sample_m: int in MONEY_SAMPLE_MINUTES:
			if not money_samples.has(sample_m) and cur_min >= float(sample_m):
				money_samples[sample_m] = post_sb

		# Time share accounting.
		var flight_busy: bool = _is_planet_flight_busy(stage, cfg)
		var dip_open: bool = _is_dip_open(stage)
		if post_core_fight or _is_in_combat(stage, cfg):
			bot["time_fighting"] = float(bot["time_fighting"]) + FIXED_DT
		elif reading_dialog or dip_open or bool(bot["last_command_step"]):
			bot["time_commands"] = float(bot["time_commands"]) + FIXED_DT
		elif str(bot["wait_reason"]) == "money":
			bot["time_wait_money"] = float(bot["time_wait_money"]) + FIXED_DT
		elif steer.length() > 0.05 or flight_busy or bool(bot["heading_to_core"]):
			bot["time_flying"] = float(bot["time_flying"]) + FIXED_DT

		if post_core_reached:
			reached_core = true
			break

		# Periodic trace output (--trace=1).
		if trace_enabled and elapsed_sec >= next_trace_sec:
			next_trace_sec += TRACE_INTERVAL_SEC
			_print_trace_line(stage, game_state, cfg, bot, cur_min, post_sys, post_sb, status_now)

		# Progress / stuck check (6 game minutes without note, XP, money or life change).
		var cur_sig: Dictionary = _snapshot_progress_sig(stage, game_state, cfg)
		if _has_progress(baseline_sig, cur_sig):
			last_progress_sec = elapsed_sec
			baseline_sig = cur_sig
		elif elapsed_sec - last_progress_sec >= STUCK_TIMEOUT_SEC:
			var r_info: Dictionary = _get_rank_info(catalog_script, post_xp)
			var notes_total: int = _count_song_notes_total(stage) if bool(cfg["has_song_api"]) else -1
			var goal_txt: String = _call_next_goal(stage)
			print(
				"STUCK [run=%d t=%.2fm sys=%d tier=%d money=%d xp=%d rank=%d notes=%d colonies=%d allies=%d cargo=%d/%d hp=%d/%d fight=%s goal=\"%s\"]" % [
					run_num,
					cur_min,
					post_sys,
					_get_int(stage, "_zoom_tier", 1),
					post_sb,
					post_xp,
					int(r_info.get("rank", 1)),
					notes_total,
					_count_player_colonies(stage),
					_count_allies(stage),
					_get_int(stage, "_spice_cargo", 0),
					_get_int(stage, "_spice_cargo_cap", 12),
					int(post_hp),
					int(post_max_hp),
					str(_is_in_combat(stage, cfg)),
					goal_txt,
				]
			)
			stuck = true
			break

		if step > 0 and step % YIELD_EVERY_STEPS == 0:
			await process_frame

	if touch_input != null and _has_prop(touch_input, "move_vector"):
		touch_input.set("move_vector", Vector2.ZERO)

	var end_sys_visited: int = _get_dict_size(stage, "_systems_visited") if is_instance_valid(stage) else 0
	var end_colonies: int = _count_player_colonies(stage) if is_instance_valid(stage) else 0
	var end_allies: int = _count_allies(stage) if is_instance_valid(stage) else 0
	var end_enemies: int = _get_int(stage, "_enemies_defeated", 0) if is_instance_valid(stage) else 0
	var end_xp: int = _get_int(stage, "_captain_xp", 0) if is_instance_valid(stage) else 0
	var end_money: int = _get_int(game_state, "sporebucks", 0)
	var end_rank: int = int(_get_rank_info(catalog_script, end_xp).get("rank", 1))
	var end_notes: int = _count_song_notes_total(stage) if (is_instance_valid(stage) and bool(cfg["has_song_api"])) else -1

	if is_instance_valid(stage):
		stage.queue_free()
	await process_frame

	var denom_sec: float = maxf(0.0001, elapsed_sec)
	return {
		"run": run_num,
		"seed": run_seed,
		"style": style,
		"elapsed_min": elapsed_sec / 60.0,
		"reached_core": reached_core,
		"stuck": stuck,
		"has_song_api": bool(cfg["has_song_api"]),
		"rank_minutes": (bot["rank_minutes"] as Dictionary).duplicate(true),
		"song_note_events": (bot["song_note_events"] as Array).duplicate(true),
		"end_notes": end_notes,
		"end_rank": end_rank,
		"end_xp": end_xp,
		"end_money": end_money,
		"first_colony_min": float(bot["first_colony_min"]),
		"first_ally_min": float(bot["first_ally_min"]),
		"first_terra_min": float(bot["first_terra_min"]),
		"systems_visited": end_sys_visited,
		"colonies": end_colonies,
		"allies": end_allies,
		"enemies_defeated": end_enemies,
		"ship_losses": int(bot["ship_losses"]),
		"min_hull": float(bot["min_hull"]),
		"missions_by_type": (bot["missions_by_type"] as Dictionary).duplicate(true),
		"inc_sale": int(bot["inc_sale"]),
		"inc_scan": int(bot["inc_scan"]),
		"inc_enemies": int(bot["inc_enemies"]),
		"inc_mission": int(bot["inc_mission"]),
		"inc_superpower": int(bot["inc_superpower"]),
		"inc_other": int(bot["inc_other"]),
		"spend_colony": int(bot["spend_colony"]),
		"spend_terra": int(bot["spend_terra"]),
		"spend_weapons": int(bot["spend_weapons"]),
		"spend_diplo": int(bot["spend_diplo"]),
		"spend_travel": int(bot["spend_travel"]),
		"spend_other": int(bot["spend_other"]),
		"xp_sale": int(bot["xp_sale"]),
		"xp_scan": int(bot["xp_scan"]),
		"xp_enemies": int(bot["xp_enemies"]),
		"xp_mission": int(bot["xp_mission"]),
		"xp_terra": int(bot["xp_terra"]),
		"xp_colony": int(bot["xp_colony"]),
		"xp_diplo": int(bot["xp_diplo"]),
		"xp_explore": int(bot["xp_explore"]),
		"xp_travel": int(bot["xp_travel"]),
		"xp_other": int(bot["xp_other"]),
		"share_fighting": float(bot["time_fighting"]) / denom_sec,
		"share_flying": float(bot["time_flying"]) / denom_sec,
		"share_wait_money": float(bot["time_wait_money"]) / denom_sec,
		"share_commands": float(bot["time_commands"]) / denom_sec,
		"money_at_min": (bot["money_at_min"] as Dictionary).duplicate(true),
		"core_fight_start_min": float(bot["core_fight_start_min"]),
		"core_fight_min": float(bot["core_fight_sec"]) / 60.0,
		"core_attempts": int(bot["core_attempts"]),
	}


# ------------------------------------------------------------------------------
# DECISION ENGINE
# ------------------------------------------------------------------------------
func _decide_command(
	stage: Node3D,
	game_state: Node,
	rng: RandomNumberGenerator,
	style: String,
	cfg: Dictionary,
	bot: Dictionary,
	in_combat: bool
) -> void:
	bot["wait_reason"] = ""
	bot["chosen_goal"] = ""
	var money: int = _get_int(game_state, "sporebucks", 0)
	var xp: int = _get_int(stage, "_captain_xp", 0)
	var rank: int = int(_get_rank_info(cfg["catalog_script"] as Script, xp).get("rank", 1))
	var tier: int = _get_int(stage, "_zoom_tier", int(cfg["tier_system"]))
	var tier_planet: int = int(cfg["tier_planet"])
	var tier_galaxy: int = int(cfg["tier_galaxy"])
	var core_rank: int = int(cfg["core_rank"])
	var cur_sys_idx: int = _get_int(stage, "_current_sys_idx", 0)
	var home_sys_idx: int = _get_int(stage, "_home_sys_idx", int(cfg["home_sys_idx"]))
	var elapsed_sec: float = float(bot["elapsed_sec"])
	var systems: Array[Dictionary] = _get_dict_array(stage, "_systems")
	if systems.is_empty() or cur_sys_idx < 0 or cur_sys_idx >= systems.size():
		return
	var cur_sys: Dictionary = systems[cur_sys_idx]

	# 1. Diplomacy dialog open: execute pending action(s) or close.
	if _is_dip_open(stage):
		if in_combat:
			_close_dip_dialog(stage)
			bot["chosen_goal"] = "close_dip_combat"
			return
		var pending: Array = bot["pending_dip_actions"] as Array
		if not pending.is_empty():
			var act: Dictionary = pending.pop_front() as Dictionary
			var act_id: String = str(act["id"])
			bot["chosen_goal"] = "dip:%s" % act_id
			_exec_diplomacy_action(stage, game_state, bot, act_id, act["payload"] as Dictionary)
			# After claiming a favour mission from a foreign empire, ally immediately if eligible.
			if act_id == "claim_mission":
				var sys_after: Dictionary = systems[cur_sys_idx]
				var ename_after: String = str(sys_after.get("owner", ""))
				var species_after: String = str(cfg["species_name"])
				var allied_after: Dictionary = _allied_empires_set(systems, species_after, int(cfg["ally_relation"]))
				if (
					not ename_after.is_empty()
					and ename_after != "Unbesiedelt"
					and ename_after != species_after
					and ename_after != "Eisenschwarm"
					and not allied_after.has(ename_after)
					and int(sys_after.get("relation", 0)) >= int(cfg["ally_action_min_rel"])
					and not _needs_favour_for_ally(stage, sys_after, _get_empire_stats_entry(stage, ename_after), cfg)
				):
					pending.push_front({"id": "ally", "payload": {"empire": ename_after}})
			return
		_close_dip_dialog(stage)
		bot["chosen_goal"] = "close_dip"
		return

	# 2. Combat commands (weapons, shield, repair, auto turret, combat superpower).
	if in_combat:
		bot["heading_to_core"] = false
		bot["chosen_goal"] = "combat"
		_decide_combat_command(stage, game_state, bot, money, rank)
		return

	# 2b. After losing the ship in a bulwark, repair to full hull before trying again.
	if bool(bot["bulwark_need_repair"]):
		var rec_hp: float = _get_float(stage, "_ship_hp", 180.0)
		var rec_max_hp: float = maxf(1.0, _get_float(stage, "_ship_max_hp", 180.0))
		if rec_hp < rec_max_hp - 0.5:
			if money >= 220 and _is_tool_ready(stage, "repair_nanites"):
				bot["chosen_goal"] = "repair_after_bulwark"
				_exec_use_tool(stage, game_state, bot, "repair_nanites")
				return
			if money < 220:
				bot["wait_reason"] = "money"
				bot["chosen_goal"] = "repair_earn_money"
				_try_earn_money_step(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true)
				return
		else:
			_can_try_bulwark(stage, bot, cfg, elapsed_sec)

	# 2c. Finish any active inter-system travel without changing destination (fights handled in step 2).
	var active_travel_dest: int = int(bot["travel_dest_sys"])
	if active_travel_dest >= 0:
		if cur_sys_idx == active_travel_dest or not _is_travel_still_valid(stage, cfg, bot, systems, cur_sys_idx):
			_clear_travel(bot)
		else:
			var t_reason: String = str(bot["travel_reason"])
			bot["chosen_goal"] = t_reason if not t_reason.is_empty() else ("travel:%d" % active_travel_dest)
			_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, active_travel_dest, money, bool(bot["travel_allow_bulwark"]))
			if str(bot["wait_reason"]) != "money":
				return

	# 3. Track active mission progress; claim completed mission or cancel if impossible / stalled 4 min.
	var active_m: Dictionary = _get_dict(stage, "_active_mission")
	if not active_m.is_empty():
		var m_type: String = str(active_m.get("type", ""))
		var m_prog: int = int(active_m.get("progress", 0))
		var m_targ: int = maxi(1, int(active_m.get("target", 1)))
		var m_giver: String = str(active_m.get("giver", "")).strip_edges()
		var m_sig: String = "%s|%s|%s|%d" % [m_type, str(active_m.get("title", "")), m_giver, m_targ]
		if m_sig != str(bot["mission_sig"]) or m_prog > int(bot["mission_last_prog"]):
			bot["mission_sig"] = m_sig
			bot["mission_last_prog"] = m_prog
			bot["mission_last_prog_sec"] = elapsed_sec

		if m_prog >= m_targ:
			var species: String = str(cfg["species_name"])
			var at_giver: bool = m_giver.is_empty()
			var target_giver_sys: int = -1
			if not at_giver:
				if m_giver == "Heimat" or m_giver == species:
					at_giver = (cur_sys_idx == home_sys_idx)
					target_giver_sys = home_sys_idx
				else:
					at_giver = (str(cur_sys.get("owner", "")) == m_giver)
					var pref_sys: int = int(bot["target_friends_sys"])
					if m_giver == str(bot["target_friends_empire"]) and pref_sys >= 0 and pref_sys < systems.size() and str(systems[pref_sys].get("owner", "")) == m_giver and not _is_bulwark(stage, cfg, pref_sys):
						target_giver_sys = pref_sys
					else:
						target_giver_sys = _find_best_giver_system(stage, systems, cur_sys_idx, m_giver, cfg)
			if not at_giver:
				if target_giver_sys >= 0:
					bot["chosen_goal"] = "claim_travel:%s" % m_giver
					_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, target_giver_sys, money, false)
					return
				bot["chosen_goal"] = "cancel_unreachable_giver"
				_step_open_dip_with(stage, bot, [{"id": "cancel_mission", "payload": {}}], "cancel")
				return
			bot["chosen_goal"] = "claim_mission:%s" % m_type
			_step_open_dip_with(stage, bot, [{"id": "claim_mission", "payload": {}}], "claim")
			return

		var unvisited_safe: int = _count_unvisited_safe_systems(stage, cfg, systems)
		var visit_impossible: bool = (m_type == "visit_systems" and (m_targ - m_prog) > unvisited_safe)
		var mission_stalled: bool = (elapsed_sec - float(bot["mission_last_prog_sec"]) >= MISSION_CANCEL_TIMEOUT_SEC)
		if visit_impossible or mission_stalled:
			bot["chosen_goal"] = "cancel_mission:%s" % ("impossible" if visit_impossible else "timeout")
			_step_open_dip_with(stage, bot, [{"id": "cancel_mission", "payload": {}}], "cancel")
			return
	else:
		bot["mission_sig"] = ""
		bot["mission_last_prog"] = -1

	# 4. If core is open: get rank 5 if missing (missions, fights), otherwise fly into the core!
	var song_open: bool = true
	if bool(cfg["has_song_open"]):
		song_open = _call_song_open(stage)
	elif bool(cfg["has_song_api"]):
		song_open = _is_song_threshold_met(stage)
	if song_open:
		if rank >= core_rank:
			var hp: float = _get_float(stage, "_ship_hp", 180.0)
			var max_hp: float = maxf(1.0, _get_float(stage, "_ship_max_hp", 180.0))
			if hp < max_hp * 0.85 and money >= 220 and _is_tool_ready(stage, "repair_nanites"):
				bot["chosen_goal"] = "core_repair"
				_exec_use_tool(stage, game_state, bot, "repair_nanites")
				return
			# Earn a small combat reserve before triggering the final core waves.
			if money < FALLBACK_MIN_CORE_CASH:
				bot["wait_reason"] = "money"
				if _try_earn_money_step(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true):
					return
			if tier != tier_galaxy:
				bot["heading_to_core"] = true
				bot["chosen_goal"] = "core_zoom_galaxy"
				stage.call("_set_zoom_tier", tier_galaxy)
				return
			bot["heading_to_core"] = true
			bot["chosen_goal"] = "core_fly"
			return
		bot["heading_to_core"] = false
	else:
		bot["heading_to_core"] = false

	# 5. Helpful non-combat superpower when ready.
	if _try_use_helpful_superpower(stage, game_state, cfg, bot, cur_sys, money):
		bot["chosen_goal"] = "superpower"
		return

	# 6. Opportunistic free scan of current planet when un-scanned (not in a bulwark).
	if not _is_bulwark(stage, cfg, cur_sys_idx):
		var cur_pi: int = _get_int(stage, "_current_planet_idx", 0)
		var cur_planets: Array[Dictionary] = _dict_array_from_variant(cur_sys.get("planets", []))
		if cur_pi >= 0 and cur_pi < cur_planets.size():
			var cur_p: Dictionary = cur_planets[cur_pi]
			if not bool(cur_p.get("scanned", false)) and not bool(cur_p.get("destroyed", false)):
				if tier == tier_planet and _is_tool_ready(stage, "scanner"):
					bot["chosen_goal"] = "scan_here"
					_exec_use_tool(stage, game_state, bot, "scanner")
					return

	# 7. Make sure we have a useful active mission (when not blocking a favour mission).
	if active_m.is_empty():
		var top_strophe: String = _pick_next_song_strophe(stage, cfg, systems, cur_sys_idx, money, bot, style) if (bool(cfg["has_song_api"]) and not song_open) else ""
		var should_take_now: bool = (not bool(cfg["has_song_api"])) or song_open or (style == "rusher" and top_strophe != "friends")
		if should_take_now:
			var want_types: Array[String] = _preferred_mission_types(style, cfg, stage, systems, cur_sys_idx, money, bot)
			var offer: Dictionary = _pick_mission_offer(stage, cfg, systems, want_types, rng, false)
			if not offer.is_empty():
				bot["chosen_goal"] = "accept_mission:%s" % str(offer.get("type", ""))
				_step_open_dip_with(stage, bot, [{"id": "accept_mission", "payload": offer}], "mission")
				return

	# 8. If song is open but rank < core_rank: focus on rank 5 (missions, fights, etc.).
	if song_open and rank < core_rank:
		if _do_rank_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, active_m, rng):
			return
		_try_earn_money_step(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true)
		return

	# 9. If new song version is present and song is not yet open, commit to one strophe until done/blocked/timed out.
	if bool(cfg["has_song_api"]) and not song_open:
		var prog_now: Array[Dictionary] = _call_song_progress(stage)
		var entry_by_id: Dictionary = {}
		for pe: Dictionary in prog_now:
			entry_by_id[str(pe.get("id", ""))] = pe
		var excluded: Dictionary = bot["strophe_excluded_until"] as Dictionary
		var committed: String = str(bot["committed_strophe"])
		if not committed.is_empty():
			var c_entry: Dictionary = _dict_from_variant(entry_by_id.get(committed, {}))
			var c_notes: int = int(c_entry.get("notes", 0))
			if c_entry.is_empty() or c_notes >= 3 or c_notes > int(bot["committed_strophe_notes"]):
				_clear_strophe_commitment(bot)
				committed = ""
			else:
				_refresh_strophe_progress(bot, committed, c_entry, active_m, elapsed_sec)
				if elapsed_sec - float(bot["committed_strophe_last_prog_sec"]) >= STROPHE_COMMIT_TIMEOUT_SEC:
					excluded[committed] = elapsed_sec + STROPHE_EXCLUDE_SEC
					_clear_strophe_commitment(bot)
					committed = ""

		if not committed.is_empty():
			bot["wait_reason"] = ""
			bot["chosen_goal"] = "song:%s" % committed
			if _execute_strophe_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, committed, rng):
				return
			if str(bot["wait_reason"]) == "money":
				_try_earn_money_step(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true)
				return
			excluded[committed] = elapsed_sec + STROPHE_EXCLUDE_SEC
			_clear_strophe_commitment(bot)

		var strophe_candidates: Array[String] = _filtered_strophe_candidates(stage, cfg, systems, cur_sys_idx, money, bot, style, excluded, elapsed_sec)
		for strophe_goal: String in strophe_candidates:
			var s_entry: Dictionary = _dict_from_variant(entry_by_id.get(strophe_goal, {}))
			_commit_strophe(bot, strophe_goal, s_entry, active_m, elapsed_sec)
			bot["wait_reason"] = ""
			bot["chosen_goal"] = "song:%s" % strophe_goal
			if _execute_strophe_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, strophe_goal, rng):
				return
			if str(bot["wait_reason"]) == "money":
				_try_earn_money_step(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true)
				return
			# If this strophe is blocked (e.g. bulwark cooldown), exclude for 2 min and try the next candidate.
			excluded[strophe_goal] = elapsed_sec + STROPHE_EXCLUDE_SEC
			_clear_strophe_commitment(bot)

	# 10. If an active mission is in progress, work directly on completing it.
	if not active_m.is_empty():
		var m_type_now: String = str(active_m.get("type", ""))
		bot["wait_reason"] = ""
		bot["chosen_goal"] = "mission:%s" % m_type_now
		if _execute_mission_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, m_type_now, rng):
			return
		if str(bot["wait_reason"]) == "money":
			_try_earn_money_step(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true)
			return

	# 11. Style-driven progression (for classic version goals or spare XP/money).
	bot["wait_reason"] = ""
	bot["chosen_goal"] = "style:%s" % style
	if _execute_style_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, style, rng, song_open):
		return
	if str(bot["wait_reason"]) == "money":
		_try_earn_money_step(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true)
		return

	# 12. Fallback: earn money / harvest / sell / scan / wait.
	_try_earn_money_step(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true)


func _decide_combat_command(
	stage: Node3D,
	game_state: Node,
	bot: Dictionary,
	money: int,
	rank: int
) -> void:
	var hp: float = _get_float(stage, "_ship_hp", 180.0)
	var max_hp: float = maxf(1.0, _get_float(stage, "_ship_max_hp", 180.0))
	var sh: float = _get_float(stage, "_ship_shield", 100.0)
	var max_sh: float = maxf(1.0, _get_float(stage, "_ship_max_shield", 100.0))
	var enemy_count: int = _get_array_size(stage, "_enemies")
	var auto_t: float = _get_float(stage, "_auto_turret_timer", 0.0)

	if hp / max_hp < 0.65 and money >= 220 and _is_tool_ready(stage, "repair_nanites"):
		_exec_use_tool(stage, game_state, bot, "repair_nanites")
		return
	if sh / max_sh < 0.35 and hp / max_hp < 0.85 and rank >= 2 and money >= 300 and _is_tool_ready(stage, "energy_shield"):
		_exec_use_tool(stage, game_state, bot, "energy_shield")
		return
	if auto_t <= 0.0 and enemy_count >= 2 and rank >= 2 and money >= 400 and _is_tool_ready(stage, "auto_turret"):
		_exec_use_tool(stage, game_state, bot, "auto_turret")
		return

	# Combat superpowers (avoid soothing_song during core/bulwark wave fights).
	if _get_float(stage, "_superpower_cd", 99.0) <= 0.0:
		var sid: String = _get_superpower_id(game_state)
		var is_wave_boss: bool = _get_bool(stage, "_core_fight", false) or _get_bool(stage, "_bulwark_fight", false)
		var useful_combat: bool = (
			sid == "raider_rally"
			or sid == "gravitation_wave"
			or sid == "static_cling"
			or sid == "summon_mini_u"
			or (sid == "wanderer_boost" and hp / max_hp < 0.70)
			or (sid == "soothing_song" and not is_wave_boss and hp / max_hp < 0.45)
		)
		if useful_combat:
			_exec_superpower(stage, game_state, bot)
			return

	if enemy_count >= 3 and rank >= 6 and money >= 650 and _is_tool_ready(stage, "antimatter_bomb"):
		_exec_use_tool(stage, game_state, bot, "antimatter_bomb")
		return
	if rank >= 4 and money >= 260 and _is_tool_ready(stage, "proton_missile"):
		_exec_use_tool(stage, game_state, bot, "proton_missile")
		return
	if rank >= 3 and money >= 180 and _is_tool_ready(stage, "mega_laser"):
		_exec_use_tool(stage, game_state, bot, "mega_laser")
		return


func _try_use_helpful_superpower(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	cur_sys: Dictionary,
	money: int
) -> bool:
	if _get_float(stage, "_superpower_cd", 99.0) > 0.0:
		return false
	var sid: String = _get_superpower_id(game_state)
	var cargo: int = _get_int(stage, "_spice_cargo", 0)
	var cargo_cap: int = maxi(1, _get_int(stage, "_spice_cargo_cap", 12))
	var tier: int = _get_int(stage, "_zoom_tier", int(cfg["tier_system"]))
	var cur_p: Dictionary = _get_current_planet(stage)
	var species: String = str(cfg["species_name"])

	if sid == "cash_infusion":
		if cargo <= 2 and money < 1200:
			_exec_superpower(stage, game_state, bot)
			return true
	elif sid == "wanderer_boost":
		var hp: float = _get_float(stage, "_ship_hp", 180.0)
		var max_hp: float = maxf(1.0, _get_float(stage, "_ship_max_hp", 180.0))
		if cargo < cargo_cap or hp < max_hp * 0.85:
			_exec_superpower(stage, game_state, bot)
			return true
	elif sid == "safari_vacuum":
		if not cur_p.is_empty() and str(cur_p.get("planet_kind", "")) != "gas" and _compute_stab_t(cur_p) < 3:
			_exec_superpower(stage, game_state, bot)
			return true
	elif sid == "fanatical_frenzy":
		if str(cur_sys.get("owner", "")) == "Unbesiedelt" and not cur_p.is_empty() and str(cur_p.get("planet_kind", "")) != "gas":
			_exec_superpower(stage, game_state, bot)
			return true
	elif sid == "soothing_song":
		var owner_n: String = str(cur_sys.get("owner", ""))
		if owner_n != "Unbesiedelt" and owner_n != species and int(cur_sys.get("relation", 50)) < 75 and tier != int(cfg["tier_galaxy"]):
			_exec_superpower(stage, game_state, bot)
			return true
	return false


# ------------------------------------------------------------------------------
# SONG & STYLE GOALS
# ------------------------------------------------------------------------------
func _pick_next_song_strophe(
	stage: Node3D,
	cfg: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	bot: Dictionary,
	style: String
) -> String:
	var committed: String = str(bot.get("committed_strophe", ""))
	if not committed.is_empty():
		return committed
	var excluded: Dictionary = bot.get("strophe_excluded_until", {}) as Dictionary
	var ranked: Array[String] = _filtered_strophe_candidates(stage, cfg, systems, cur_sys_idx, money, bot, style, excluded, float(bot.get("elapsed_sec", 0.0)))
	return ranked[0] if not ranked.is_empty() else ""


func _filtered_strophe_candidates(
	stage: Node3D,
	cfg: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	bot: Dictionary,
	style: String,
	excluded: Dictionary,
	elapsed_sec: float
) -> Array[String]:
	var ranked: Array[String] = _ranked_incomplete_strophes(stage, cfg, systems, cur_sys_idx, money, bot, style)
	var allowed: Array[String] = []
	for sid: String in ranked:
		if float(excluded.get(sid, 0.0)) <= elapsed_sec:
			allowed.append(sid)
	if not allowed.is_empty():
		return allowed
	# If every incomplete strophe is excluded, pick the one whose exclusion expires soonest.
	var soonest: Array[String] = ranked.duplicate()
	soonest.sort_custom(func(a: String, b: String) -> bool:
		return float(excluded.get(a, 0.0)) < float(excluded.get(b, 0.0))
	)
	return soonest


func _commit_strophe(bot: Dictionary, strophe_id: String, entry: Dictionary, active_m: Dictionary, elapsed_sec: float) -> void:
	bot["committed_strophe"] = strophe_id
	bot["committed_strophe_notes"] = int(entry.get("notes", 0))
	bot["committed_strophe_have"] = int(entry.get("have", 0))
	bot["committed_strophe_spend"] = 0
	bot["committed_strophe_last_spend"] = 0
	bot["committed_strophe_m_sig"] = str(bot.get("mission_sig", "")) if not active_m.is_empty() else ""
	bot["committed_strophe_m_prog"] = int(bot.get("mission_last_prog", -1)) if not active_m.is_empty() else -1
	bot["committed_strophe_last_prog_sec"] = elapsed_sec


func _clear_strophe_commitment(bot: Dictionary) -> void:
	bot["committed_strophe"] = ""
	bot["committed_strophe_notes"] = -1
	bot["committed_strophe_have"] = -1
	bot["committed_strophe_spend"] = 0
	bot["committed_strophe_last_spend"] = 0
	bot["committed_strophe_m_sig"] = ""
	bot["committed_strophe_m_prog"] = -1
	bot["committed_strophe_last_prog_sec"] = 0.0


func _refresh_strophe_progress(bot: Dictionary, strophe_id: String, entry: Dictionary, active_m: Dictionary, elapsed_sec: float) -> void:
	var cur_have: int = int(entry.get("have", 0))
	var cur_notes: int = int(entry.get("notes", 0))
	var cur_spend: int = int(bot.get("committed_strophe_spend", 0))
	var progressed: bool = (
		cur_have != int(bot.get("committed_strophe_have", -1))
		or cur_notes != int(bot.get("committed_strophe_notes", -1))
		or cur_spend != int(bot.get("committed_strophe_last_spend", 0))
	)
	var m_relevant: bool = false
	if not active_m.is_empty():
		var m_type: String = str(active_m.get("type", ""))
		var m_giver: String = str(active_m.get("giver", "")).strip_edges()
		match strophe_id:
			"friends":
				m_relevant = (not m_giver.is_empty() and m_giver == str(bot.get("target_friends_empire", "")))
			"life":
				m_relevant = (m_type == "terraform_planet")
			"reach":
				m_relevant = (m_type == "colonize" or m_type == "visit_systems")
			"courage":
				m_relevant = (m_type == "defend_colony")
	if m_relevant:
		var cur_m_sig: String = str(bot.get("mission_sig", ""))
		var cur_m_prog: int = int(bot.get("mission_last_prog", -1))
		var saved_m_sig: String = str(bot.get("committed_strophe_m_sig", ""))
		var saved_m_prog: int = int(bot.get("committed_strophe_m_prog", -1))
		if cur_m_sig != saved_m_sig or cur_m_prog > saved_m_prog:
			progressed = true
			bot["committed_strophe_m_sig"] = cur_m_sig
			bot["committed_strophe_m_prog"] = cur_m_prog
	if progressed:
		bot["committed_strophe_have"] = cur_have
		bot["committed_strophe_notes"] = cur_notes
		bot["committed_strophe_last_spend"] = cur_spend
		bot["committed_strophe_last_prog_sec"] = elapsed_sec


func _record_strophe_spend(bot: Dictionary, category: String, spent: int) -> void:
	if spent <= 0:
		return
	var st: String = str(bot.get("committed_strophe", ""))
	if st.is_empty():
		return
	var match_cat: bool = false
	match st:
		"life":
			match_cat = (category == "terra")
		"friends":
			match_cat = (category == "diplo" or category == "terra" or category == "colony")
		"reach":
			match_cat = (category == "colony" or category == "travel")
		"courage":
			match_cat = (category == "weapons")
	if match_cat:
		bot["committed_strophe_spend"] = int(bot.get("committed_strophe_spend", 0)) + spent


func _clear_travel(bot: Dictionary) -> void:
	bot["travel_dest_sys"] = -1
	bot["travel_allow_bulwark"] = false
	bot["travel_reason"] = ""


func _is_travel_still_valid(stage: Node3D, cfg: Dictionary, bot: Dictionary, systems: Array[Dictionary], cur_sys_idx: int) -> bool:
	var dest: int = int(bot["travel_dest_sys"])
	if dest < 0 or dest >= systems.size() or dest == cur_sys_idx:
		return false
	if not bool(bot["travel_allow_bulwark"]) and _is_bulwark(stage, cfg, dest):
		return false
	var reason: String = str(bot["travel_reason"])
	if reason.begins_with("terra_travel"):
		return _is_terra_target_valid(stage, systems, cfg, dest, int(bot["target_terra_planet"]), int(bot["target_terra_goal_t"]))
	if reason.begins_with("colony_travel"):
		return _is_colony_target_valid(stage, systems, cfg, dest, int(bot["target_colony_planet"]), bool(bot["target_colony_only_new"]))
	if reason.begins_with("dip_travel"):
		var allied_set: Dictionary = _allied_empires_set(systems, str(cfg["species_name"]), int(cfg["ally_relation"]))
		return _is_friends_target_valid(stage, systems, cfg, dest, bot, allied_set)
	if reason.begins_with("claim_travel"):
		return not _get_dict(stage, "_active_mission").is_empty()
	return true


func _ranked_incomplete_strophes(
	stage: Node3D,
	cfg: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	bot: Dictionary,
	style: String
) -> Array[String]:
	if stage.has_method("_song_open") and _call_song_open(stage):
		return []
	var prog: Array[Dictionary] = _call_song_progress(stage)
	if prog.is_empty():
		return []
	var total_notes: int = 0
	var zero_count: int = 0
	var incomplete: Array[Dictionary] = []
	for entry: Dictionary in prog:
		var n: int = int(entry.get("notes", 0))
		total_notes += n
		if n < 1:
			zero_count += 1
		if n < 3:
			incomplete.append(entry)
	if total_notes >= int(cfg["song_open_total"]) and zero_count == 0:
		return []
	if incomplete.is_empty():
		return []

	var style_order: Array[String] = _style_strophe_order(style, prog)
	var style_rank: Dictionary = {}
	for i: int in range(style_order.size()):
		style_rank[style_order[i]] = i

	var scored: Array[Dictionary] = []
	for entry: Dictionary in incomplete:
		var sid: String = str(entry.get("id", ""))
		var n: int = int(entry.get("notes", 0))
		var effort: float = _estimate_strophe_effort(stage, cfg, entry, systems, cur_sys_idx, money, bot)
		var bias: float = float(int(style_rank.get(sid, 3))) * 0.25
		scored.append({
			"id": sid,
			"notes": n,
			"effort": effort + bias,
		})

	# Always get at least 1 note in every strophe first; for the last notes pick the quickest.
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_zero: bool = int(a["notes"]) < 1
		var b_zero: bool = int(b["notes"]) < 1
		if a_zero != b_zero:
			return a_zero
		if a_zero and style != "rusher":
			var ra: int = int(style_rank.get(str(a["id"]), 3))
			var rb: int = int(style_rank.get(str(b["id"]), 3))
			if ra != rb:
				return ra < rb
		return float(a["effort"]) < float(b["effort"])
	)
	var out: Array[String] = []
	for item: Dictionary in scored:
		out.append(str(item["id"]))
	return out


func _estimate_strophe_effort(
	stage: Node3D,
	cfg: Dictionary,
	entry: Dictionary,
	systems: Array[Dictionary],
	_cur_sys_idx: int,
	money: int,
	bot: Dictionary
) -> float:
	var sid: String = str(entry.get("id", ""))
	var notes: int = int(entry.get("notes", 0))
	var species: String = str(cfg["species_name"])
	match sid:
		"life":
			if notes == 0:
				return 2.0
			if notes == 1:
				return 3.5
			var have_t2: int = int(entry.get("have", 0))
			return 4.5 + float(maxi(0, 3 - have_t2)) * 2.0
		"reach":
			var sys_needs: Array[int] = cfg["reach_system_needs"] as Array[int]
			var col_needs: Array[int] = cfg["reach_colony_needs"] as Array[int]
			var idx: int = clampi(notes, 0, mini(sys_needs.size(), col_needs.size()) - 1)
			var visited: int = _get_dict_size(stage, "_systems_visited")
			var outer_cols: int = _count_outer_colonies(stage)
			var miss_sys: int = maxi(0, sys_needs[idx] - visited)
			var miss_col: int = maxi(0, col_needs[idx] - outer_cols)
			var col_cost: int = _get_colony_cost(stage, cfg)
			var money_gap: float = maxf(0.0, float(col_cost * miss_col - money))
			return float(miss_sys) * 0.45 + float(miss_col) * 2.6 + money_gap / 900.0
		"friends":
			var f_needs: Array[int] = cfg["friends_needs"] as Array[int]
			var f_idx: int = clampi(notes, 0, f_needs.size() - 1)
			var allies: int = _count_allies(stage)
			var miss_ally: int = maxi(0, f_needs[f_idx] - allies)
			var allied_set: Dictionary = _allied_empires_set(systems, species, int(cfg["ally_relation"]))
			var avail_empires: Dictionary = {}
			var best_rel: int = 0
			for si: int in range(systems.size()):
				var s: Dictionary = systems[si]
				var en: String = str(s.get("owner", ""))
				if en.is_empty() or en == "Unbesiedelt" or en == species or en == "Eisenschwarm" or allied_set.has(en):
					continue
				if _is_bulwark(stage, cfg, si):
					continue
				avail_empires[en] = true
				best_rel = maxi(best_rel, int(s.get("relation", 0)))
			if avail_empires.size() < miss_ally:
				return 999.0
			var head_start: float = 1.2 if best_rel >= 70 else 0.0
			return maxf(0.8, float(miss_ally) * 3.8 - head_start)
		"courage":
			var c_needs: Array[int] = cfg["courage_needs"] as Array[int]
			var c_idx: int = clampi(notes, 0, c_needs.size() - 1)
			var freed: int = _get_dict_size(stage, "_freed")
			var miss_bw: int = maxi(0, c_needs[c_idx] - freed)
			var penalty: float = 0.0
			if bool(bot["bulwark_need_repair"]) and not _can_try_bulwark(stage, bot, cfg, float(bot["elapsed_sec"])):
				penalty += 50.0
			var hp: float = _get_float(stage, "_ship_hp", 180.0)
			var max_hp: float = maxf(1.0, _get_float(stage, "_ship_max_hp", 180.0))
			if hp < max_hp * 0.85:
				penalty += 2.5
			return float(miss_bw) * (4.0 + float(freed) * 1.1) + penalty
	return 10.0


func _do_rank_goal(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	rank: int,
	active_m: Dictionary,
	rng: RandomNumberGenerator
) -> bool:
	# 1. If we have an active mission, complete it (big XP + cash).
	if not active_m.is_empty():
		var m_type: String = str(active_m.get("type", ""))
		bot["chosen_goal"] = "rank:mission:%s" % m_type
		if _execute_mission_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, m_type, rng):
			return true
		if str(bot["wait_reason"]) == "money":
			return false

	# 2. If no active mission, fly to nearest mission giver (home or non-bulwark empire).
	if active_m.is_empty():
		var offer: Dictionary = _pick_mission_offer(stage, cfg, systems, ["defend_colony", "spice_delivery", "terraform_planet", "colonize", "visit_systems", "ally_empire"], rng, true)
		if not offer.is_empty():
			bot["chosen_goal"] = "rank:accept:%s" % str(offer.get("type", ""))
			_step_open_dip_with(stage, bot, [{"id": "accept_mission", "payload": offer}], "mission")
			return true
		var giver_sys: int = _find_nearest_mission_giver_system(stage, cfg, systems, cur_sys_idx)
		if giver_sys >= 0 and giver_sys != cur_sys_idx:
			bot["chosen_goal"] = "rank:travel_giver"
			_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, giver_sys, money, false)
			return true

	# 3. Fights (bulwark if ready & healthy, else hostile ships) give fast XP + cash.
	bot["chosen_goal"] = "rank:fight"
	if _do_courage_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank):
		return true
	if str(bot["wait_reason"]) == "money":
		return false

	# 4. Otherwise trade / colonize / terraform for extra XP.
	bot["chosen_goal"] = "rank:trade"
	if _do_spice_trade_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, false):
		return true
	if _do_colony_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, false):
		return true
	if _do_terraform_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, 2):
		return true
	return _do_visit_unvisited_system(stage, game_state, cfg, bot, systems, cur_sys_idx, money)


func _style_strophe_order(style: String, prog: Array[Dictionary]) -> Array[String]:
	if style == "gardener":
		return ["life", "friends", "reach", "courage"]
	if style == "diplomat":
		return ["friends", "life", "reach", "courage"]
	if style == "trader":
		return ["reach", "friends", "life", "courage"]
	if style == "warrior":
		return ["courage", "reach", "friends", "life"]
	if style == "rusher":
		var ranked: Array[Dictionary] = []
		for entry: Dictionary in prog:
			var sid: String = str(entry.get("id", ""))
			var have: float = float(entry.get("have", 0))
			var need: float = maxf(1.0, float(entry.get("need", 1)))
			var notes: int = int(entry.get("notes", 0))
			if notes >= 3:
				continue
			ranked.append({"id": sid, "ratio": have / need, "notes": notes})
		ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["notes"]) == 0 and int(b["notes"]) > 0:
				return true
			if int(b["notes"]) == 0 and int(a["notes"]) > 0:
				return false
			return float(a["ratio"]) > float(b["ratio"])
		)
		var out: Array[String] = []
		for r: Dictionary in ranked:
			out.append(str(r["id"]))
		for sid: String in SONG_STROPHES:
			if not out.has(sid):
				out.append(sid)
		return out
	return ["life", "friends", "reach", "courage"]


func _execute_strophe_goal(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	rank: int,
	strophe: String,
	rng: RandomNumberGenerator
) -> bool:
	match strophe:
		"life":
			var life_target_t: int = _next_life_target_t(stage)
			return _do_terraform_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, life_target_t)
		"friends":
			return _do_diplomacy_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, rng)
		"reach":
			return _do_reach_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, true)
		"courage":
			return _do_courage_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank)
	return false


func _execute_mission_goal(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	rank: int,
	m_type: String,
	rng: RandomNumberGenerator
) -> bool:
	match m_type:
		"spice_delivery":
			return _do_spice_trade_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, false)
		"defend_colony":
			return _do_courage_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank)
		"terraform_planet":
			return _do_terraform_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, 1, true)
		"ally_empire":
			return _do_diplomacy_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, rng)
		"visit_systems":
			return _do_visit_unvisited_system(stage, game_state, cfg, bot, systems, cur_sys_idx, money)
		"colonize":
			return _do_colony_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true)
	return false


func _execute_style_goal(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	rank: int,
	style: String,
	rng: RandomNumberGenerator,
	song_open: bool
) -> bool:
	var friends_done: bool = (not bool(cfg["has_song_api"])) or song_open or int(_snapshot_song_notes(stage).get("friends", 0)) >= 3
	if style == "trader":
		if _do_spice_trade_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true):
			return true
		if _do_colony_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true):
			return true
		if friends_done:
			return _do_reach_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, false)
		return false
	if style == "diplomat":
		if _do_diplomacy_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, rng):
			return true
		return _do_spice_trade_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, false)
	if style == "warrior":
		if _do_courage_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank):
			return true
		return _do_spice_trade_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, false)
	if style == "gardener":
		if _do_terraform_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, _next_life_target_t(stage)):
			return true
		return _do_spice_trade_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, false)
	if style == "rusher":
		if _do_colony_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true):
			return true
		if _do_spice_trade_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, false):
			return true
		if friends_done:
			return _do_reach_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, false)
		return false

	# mixed style
	var cargo: int = _get_int(stage, "_spice_cargo", 0)
	if cargo >= 4:
		return _sell_cargo_best_market(stage, game_state, cfg, bot, systems, cur_sys_idx, money)
	var col_cost: int = _get_colony_cost(stage, cfg)
	if money >= col_cost + 400 and _do_colony_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true):
		return true
	if _do_diplomacy_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, rng):
		return true
	if _do_terraform_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, 1):
		return true
	return _do_spice_trade_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, false)


# ------------------------------------------------------------------------------
# DOMAIN ACTION HELPERS
# ------------------------------------------------------------------------------
func _do_spice_trade_goal(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	prefer_storage: bool
) -> bool:
	var cargo: int = _get_int(stage, "_spice_cargo", 0)
	var cargo_cap: int = maxi(1, _get_int(stage, "_spice_cargo_cap", 12))
	var cur_sys: Dictionary = systems[cur_sys_idx]

	# Upgrade cargo storage once trader has spare cash.
	if prefer_storage and cargo_cap < 18 and money >= FALLBACK_SPICE_STORAGE_COST + 1200 and _get_int(stage, "_drive_level", 1) >= 2:
		var rank: int = int(_get_rank_info(cfg["catalog_script"] as Script, _get_int(stage, "_captain_xp", 0)).get("rank", 1))
		if rank >= 2 and _is_tool_ready(stage, "spice_storage"):
			if _get_int(stage, "_zoom_tier", 1) != int(cfg["tier_planet"]):
				stage.call("_set_zoom_tier", int(cfg["tier_planet"]))
				return true
			_exec_use_tool(stage, game_state, bot, "spice_storage")
			return true

	# Sell cargo when full or enough for a good payout / delivery mission.
	var active_m: Dictionary = _get_dict(stage, "_active_mission")
	var need_delivery: bool = (not active_m.is_empty() and str(active_m.get("type", "")) == "spice_delivery")
	if cargo >= cargo_cap or (cargo >= 4 and (need_delivery or not prefer_storage)) or (cargo > 0 and money < 300):
		if _sell_cargo_best_market(stage, game_state, cfg, bot, systems, cur_sys_idx, money):
			return true

	# Harvest from the best colonized or wild planet with worthwhile stored spice.
	if cargo < cargo_cap:
		var harvest_target: Dictionary = _find_best_spice_planet(stage, cfg, systems, cur_sys_idx)
		if not harvest_target.is_empty():
			var t_sys: int = int(harvest_target["sys_idx"])
			var t_pi: int = int(harvest_target["planet_idx"])
			if t_sys != cur_sys_idx:
				bot["chosen_goal"] = "harvest_travel:%d" % t_sys
				_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, t_sys, money, false)
				return true
			if _get_int(stage, "_zoom_tier", 1) != int(cfg["tier_planet"]) or _get_int(stage, "_current_planet_idx", 0) != t_pi:
				bot["chosen_goal"] = "harvest_enter:%d" % t_pi
				stage.call("_enter_planet", t_pi)
				return true
			if _step_harvest_planet(stage, game_state, bot):
				bot["chosen_goal"] = "harvest"
				return true

	# Sell whatever we have if no planet has stored spice right now.
	if cargo > 0:
		return _sell_cargo_best_market(stage, game_state, cfg, bot, systems, cur_sys_idx, money)

	return false


func _step_harvest_planet(stage: Node3D, game_state: Node, bot: Dictionary) -> bool:
	var cur_p: Dictionary = _get_current_planet(stage)
	if cur_p.is_empty() or int(cur_p.get("spice_stored", 0)) <= 0:
		return false
	if _get_int(stage, "_spice_cargo", 0) >= _get_int(stage, "_spice_cargo_cap", 12):
		return false
	if _is_tool_ready(stage, "spice_harvester"):
		_exec_use_tool(stage, game_state, bot, "spice_harvester")
		return true
	return true


func _eval_sell_gain(rules: Script, units: int, unit_price: float, sold_before: int) -> Dictionary:
	if rules != null and _script_has_method(rules, "sell_value"):
		var res: Variant = rules.call("sell_value", units, unit_price, sold_before)
		if res is Dictionary:
			return res as Dictionary
	var total: float = 0.0
	var f_sum: float = 0.0
	for i: int in range(maxi(0, units)):
		var f: float = maxf(FALLBACK_MARKET_MIN_FACTOR, 1.0 - FALLBACK_MARKET_STEP * float(maxi(0, sold_before) + i))
		total += unit_price * f
		f_sum += f
	var avg_f: float = (f_sum / float(units)) if units > 0 else 1.0
	return {"gain": maxi(0, int(round(total))), "avg_factor": avg_f}


func _market_factor_at(rules: Script, sold_before: int) -> float:
	if rules != null and _script_has_method(rules, "market_factor"):
		var res: Variant = rules.call("market_factor", sold_before)
		if res is float or res is int:
			return float(res)
	return maxf(FALLBACK_MARKET_MIN_FACTOR, 1.0 - FALLBACK_MARKET_STEP * float(maxi(0, sold_before)))


func _get_income_mult(game_state: Node) -> float:
	if game_state.has_method("get_consequence_passive_bonuses"):
		var bon_v: Variant = game_state.call("get_consequence_passive_bonuses")
		if bon_v is Dictionary:
			var m: float = float((bon_v as Dictionary).get("income_mult", 1.0))
			if is_finite(m) and m > 0.0:
				return m
	return 1.0


func _best_sale_in_system(
	stage: Node3D,
	cfg: Dictionary,
	systems: Array[Dictionary],
	si: int,
	cargo: int,
	market: Dictionary,
	income_mult: float
) -> Dictionary:
	if si < 0 or si >= systems.size():
		return {}
	if _is_bulwark(stage, cfg, si):
		return {}
	var sys: Dictionary = systems[si]
	if bool(sys.get("hostile", false)):
		return {}
	var prices: Dictionary = cfg["spice_prices"] as Dictionary
	var price_scale: float = float(cfg["price_scale"])
	var trade_flat: float = float(cfg["trade_flat_price"])
	var rules: Script = cfg.get("rules_script", null) as Script
	var planets: Array[Dictionary] = _dict_array_from_variant(sys.get("planets", []))
	var best_pi: int = -1
	var best_raw_price: float = 0.0
	var best_has_spice_key: bool = false
	for pi: int in range(planets.size()):
		var p: Dictionary = planets[pi]
		if bool(p.get("destroyed", false)):
			continue
		var sk: String = str(p.get("spice", ""))
		var pr: float = float(prices.get(sk, 500))
		if pr > best_raw_price or best_pi < 0:
			best_raw_price = pr
			best_pi = pi
			best_has_spice_key = prices.has(sk)
	if best_pi < 0:
		return {}

	var sold_before: int = maxi(0, int(market.get(str(si), 0)))
	var cur_factor: float = _market_factor_at(rules, sold_before)
	var cash_unit: float = maxf(1.0, best_raw_price) * price_scale * income_mult * 1.25
	var cash_eval: Dictionary = _eval_sell_gain(rules, cargo, cash_unit, sold_before)
	var best_mode: String = "cash_converter"
	var best_gain: int = int(cash_eval.get("gain", 0))
	var best_avg_f: float = float(cash_eval.get("avg_factor", cur_factor))

	var owner_n: String = str(sys.get("owner", ""))
	var species: String = str(cfg["species_name"])
	var is_foreign: bool = (not owner_n.is_empty() and owner_n != "Unbesiedelt" and owner_n != species and owner_n != "Eisenschwarm")
	if is_foreign:
		var trade_unit: float = (best_raw_price * price_scale) if best_has_spice_key else trade_flat
		var trade_eval: Dictionary = _eval_sell_gain(rules, cargo, trade_unit, sold_before)
		var trade_gain: int = int(trade_eval.get("gain", 0))
		var allied_set: Dictionary = _allied_empires_set(systems, species, int(cfg["ally_relation"]))
		var wants_rel: bool = (not allied_set.has(owner_n)) and int(sys.get("relation", 50)) < int(cfg["no_favour_rel_cap"])
		if trade_gain > best_gain or (wants_rel and trade_gain >= int(round(float(best_gain) * 0.78))):
			best_mode = "trade"
			best_gain = trade_gain
			best_avg_f = float(trade_eval.get("avg_factor", cur_factor))

	return {
		"sys_idx": si,
		"planet_idx": best_pi,
		"raw_price": best_raw_price,
		"mode": best_mode,
		"gain": best_gain,
		"factor": cur_factor,
		"avg_factor": best_avg_f,
		"owner": owner_n,
	}


func _sell_cargo_best_market(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int
) -> bool:
	var cargo: int = _get_int(stage, "_spice_cargo", 0)
	if cargo <= 0:
		return false
	var market: Dictionary = _get_dict(stage, "_market")
	var income_mult: float = _get_income_mult(game_state)
	var cur_sale: Dictionary = _best_sale_in_system(stage, cfg, systems, cur_sys_idx, cargo, market, income_mult)
	var cur_gain: int = int(cur_sale.get("gain", 0))
	var cur_factor: float = float(cur_sale.get("factor", 0.0))
	var sat_warn: float = float(cfg["market_sat_warn"])
	var visited: Dictionary = _get_dict(stage, "_systems_visited")
	var max_jump: float = _max_jump_distance(stage, cfg)
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3

	var best_sale: Dictionary = cur_sale
	var best_score: float = float(cur_gain)
	var avoid_new_sys: bool = bool(cfg["has_song_api"]) and (not _call_song_open(stage)) and int(_snapshot_song_notes(stage).get("friends", 0)) < 3
	for si: int in range(systems.size()):
		if si == cur_sys_idx:
			continue
		if cur_pos.distance_to(systems[si]["pos"] as Vector3) > max_jump:
			continue
		var cand: Dictionary = _best_sale_in_system(stage, cfg, systems, si, cargo, market, income_mult)
		if cand.is_empty():
			continue
		var cand_gain: int = int(cand.get("gain", 0))
		var is_vis: bool = visited.has(si)
		# Only jump to another system if it pays noticeably better (or current market is blocked/saturated).
		var worth_jump: bool = (
			cur_sale.is_empty()
			or (cand_gain > int(round(float(cur_gain) * 1.15)) and (cand_gain - cur_gain) >= 80)
			or (cur_factor < sat_warn and cand_gain > cur_gain + 60)
		)
		if not worth_jump:
			continue
		if avoid_new_sys and not is_vis and not cur_sale.is_empty() and cur_factor >= 0.50 and cand_gain < int(round(float(cur_gain) * 1.35)):
			continue
		var score: float = float(cand_gain) + (120.0 if is_vis else 0.0)
		if score > best_score:
			best_score = score
			best_sale = cand

	if best_sale.is_empty():
		return false
	var target_sys: int = int(best_sale["sys_idx"])
	if target_sys != cur_sys_idx:
		bot["chosen_goal"] = "sell_travel:%d" % target_sys
		_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, target_sys, money, false)
		return true

	# Switch to the best-priced planet in the current system before selling.
	var planets: Array[Dictionary] = _dict_array_from_variant(systems[cur_sys_idx].get("planets", []))
	var cur_pi: int = clampi(_get_int(stage, "_current_planet_idx", 0), 0, maxi(0, planets.size() - 1))
	var prices: Dictionary = cfg["spice_prices"] as Dictionary
	var cur_p_price: float = float(prices.get(str(planets[cur_pi].get("spice", "")), 500)) if cur_pi < planets.size() else 0.0
	var best_pi: int = int(best_sale["planet_idx"])
	var best_p_price: float = float(best_sale["raw_price"])
	if best_pi != cur_pi and best_p_price > cur_p_price * 1.05:
		bot["chosen_goal"] = "sell_planet:%d" % best_pi
		stage.call("_enter_planet", best_pi)
		return true

	if str(best_sale["mode"]) == "trade":
		bot["chosen_goal"] = "sell:trade"
		_step_open_dip_with(stage, bot, [{"id": "trade", "payload": {"empire": str(best_sale["owner"])}}], "trade")
		return true

	bot["chosen_goal"] = "sell:conv"
	if _is_tool_ready(stage, "cash_converter"):
		_exec_use_tool(stage, game_state, bot, "cash_converter")
		return true
	return true


func _do_colony_goal(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	only_new_planet: bool = true
) -> bool:
	var col_cost: int = _get_colony_cost(stage, cfg)
	if money < col_cost:
		bot["wait_reason"] = "money"
		return false

	var target: Dictionary = _get_or_pick_colony_target(stage, systems, cur_sys_idx, cfg, bot, only_new_planet)
	if target.is_empty():
		return false
	var t_sys: int = int(target["sys_idx"])
	var t_pi: int = int(target["planet_idx"])
	if t_sys != cur_sys_idx:
		bot["chosen_goal"] = "colony_travel:%d" % t_sys
		_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, t_sys, money, false)
		return true
	if _get_int(stage, "_zoom_tier", 1) != int(cfg["tier_planet"]) or _get_int(stage, "_current_planet_idx", 0) != t_pi:
		bot["chosen_goal"] = "colony_enter:%d" % t_pi
		stage.call("_enter_planet", t_pi)
		return true
	if _is_tool_ready(stage, "colony_pack"):
		bot["chosen_goal"] = "colony_found"
		_exec_use_tool(stage, game_state, bot, "colony_pack")
		if not _is_colony_target_valid(stage, systems, cfg, t_sys, t_pi, only_new_planet):
			_clear_colony_target(bot)
		return true
	return true


func _do_terraform_goal(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	rank: int,
	goal_t: int,
	for_mission: bool = false
) -> bool:
	var safe_goal_t: int = clampi(goal_t, 1, 3)
	var target: Dictionary = _get_or_pick_terraform_target(stage, systems, cur_sys_idx, cfg, bot, safe_goal_t, for_mission)
	if target.is_empty():
		return false
	var t_sys: int = int(target["sys_idx"])
	var t_pi: int = int(target["planet_idx"])
	var desire_t: int = clampi(int(target["goal_t"]), 1, 3)
	var t_p: Dictionary = (systems[t_sys]["planets"] as Array)[t_pi] as Dictionary
	var raw_t: int = _compute_t_score(float(t_p.get("temp", 1.0)), float(t_p.get("atmo", 1.0)))
	var stab_t: int = _compute_stab_t(t_p)
	var fw_t: int = _compute_foodweb_tier(t_p)
	var is_eco_stab: bool = bool(t_p.get("eco_stabilized", false))
	var bio: int = _get_int(stage, "_bio_samples", 0)
	var needs_bio: bool = (not is_eco_stab) and (fw_t < desire_t)

	# If climate is ready (or we'll need seeds soon) and we have no bio samples and can't afford eco_seed, pick up free samples first.
	if raw_t >= desire_t and needs_bio and bio <= 0 and money < FALLBACK_ECO_SEED_COST:
		var donor: Dictionary = _find_bio_donor_planet(systems, cur_sys_idx)
		if not donor.is_empty():
			var d_sys: int = int(donor["sys_idx"])
			var d_pi: int = int(donor["planet_idx"])
			if d_sys != cur_sys_idx:
				bot["chosen_goal"] = "terra_donor:%d" % d_sys
				_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, d_sys, money, false)
				return true
			if _get_int(stage, "_zoom_tier", 1) != int(cfg["tier_planet"]) or _get_int(stage, "_current_planet_idx", 0) != d_pi:
				bot["chosen_goal"] = "terra_donor_enter:%d" % d_pi
				stage.call("_enter_planet", d_pi)
				return true
			if _is_tool_ready(stage, "abduction_beam"):
				bot["chosen_goal"] = "terra_abduct"
				_exec_use_tool(stage, game_state, bot, "abduction_beam")
				return true
			bot["chosen_goal"] = "terra_wait_cd:abduction_beam"
			return true
		bot["wait_reason"] = "money"
		return false

	if t_sys != cur_sys_idx:
		bot["chosen_goal"] = "terra_travel:%d" % t_sys
		_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, t_sys, money, false)
		return true
	if _get_int(stage, "_zoom_tier", 1) != int(cfg["tier_planet"]) or _get_int(stage, "_current_planet_idx", 0) != t_pi:
		bot["chosen_goal"] = "terra_enter:%d" % t_pi
		stage.call("_enter_planet", t_pi)
		return true

	# Step A: If staff of life has charges, use it for an instant T3 paradise!
	if _get_int(stage, "_staff_charges", 0) > 0 and stab_t < 3 and _is_tool_ready(stage, "staff_of_life"):
		bot["chosen_goal"] = "terra_staff"
		_exec_use_tool(stage, game_state, bot, "staff_of_life")
		if _compute_stab_t(t_p) >= desire_t:
			_clear_terra_target(bot)
		return true

	# Step B: Move climate point toward (0, 0) using free climate tools until raw_t >= desire_t.
	var temp_v: float = float(t_p.get("temp", 0.0))
	var atmo_v: float = float(t_p.get("atmo", 0.0))
	if raw_t < desire_t:
		var best_tool: String = _pick_best_climate_tool(cfg["climate_tools"] as Array, Vector2(temp_v, atmo_v))
		if best_tool.is_empty():
			_clear_terra_target(bot)
			return false
		if not _is_tool_ready(stage, best_tool):
			bot["chosen_goal"] = "terra_wait_cd:%s" % best_tool
			return true
		bot["chosen_goal"] = "terra:%s" % best_tool
		_exec_use_tool(stage, game_state, bot, best_tool)
		if _compute_stab_t(t_p) >= desire_t:
			_clear_terra_target(bot)
		return true

	# Step C: Fill all six flora/fauna slots of desire_t using stored bio (free) or eco_seed (200 LM).
	if needs_bio:
		if bio > 0:
			if not _is_tool_ready(stage, "abduction_beam"):
				bot["chosen_goal"] = "terra_wait_cd:abduction_beam"
				return true
			bot["chosen_goal"] = "terra_seed_bio"
			_exec_use_tool(stage, game_state, bot, "abduction_beam")
			if _compute_stab_t(t_p) >= desire_t:
				_clear_terra_target(bot)
			return true
		if money >= FALLBACK_ECO_SEED_COST:
			if not _is_tool_ready(stage, "eco_seed"):
				bot["chosen_goal"] = "terra_wait_cd:eco_seed"
				return true
			bot["chosen_goal"] = "terra_eco_seed"
			_exec_use_tool(stage, game_state, bot, "eco_seed")
			if _compute_stab_t(t_p) >= desire_t:
				_clear_terra_target(bot)
			return true
		bot["wait_reason"] = "money"
		return false

	# Step D: Stabilize if rank >= 3 and affordable.
	if not is_eco_stab and stab_t >= 1 and rank >= 3 and money >= FALLBACK_ECO_STAB_COST and _is_tool_ready(stage, "eco_stabilizer"):
		bot["chosen_goal"] = "terra_stabilize"
		_exec_use_tool(stage, game_state, bot, "eco_stabilizer")
		if _compute_stab_t(t_p) >= desire_t:
			_clear_terra_target(bot)
		return true

	if _compute_stab_t(t_p) >= desire_t:
		_clear_terra_target(bot)
	return false


func _do_diplomacy_goal(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	rank: int,
	rng: RandomNumberGenerator
) -> bool:
	var species: String = str(cfg["species_name"])
	var ally_rel: int = int(cfg["ally_relation"])
	var ally_min_rel: int = int(cfg["ally_action_min_rel"])
	var no_fav_cap: int = int(cfg["no_favour_rel_cap"])
	var allied_set: Dictionary = _allied_empires_set(systems, species, ally_rel)

	var target_sys: int = _get_or_pick_friends_target(stage, systems, cur_sys_idx, cfg, bot, allied_set)
	if target_sys < 0:
		# No non-allied friendly empire left: raise a monolith if possible.
		if rank >= 5 and money >= FALLBACK_MONOLITH_COST:
			var m_sys: Dictionary = systems[cur_sys_idx]
			if str(m_sys.get("owner", "")) == "Unbesiedelt" and not _is_bulwark(stage, cfg, cur_sys_idx):
				var cur_p: Dictionary = _get_current_planet(stage)
				if _compute_t_score(float(cur_p.get("temp", 1.0)), float(cur_p.get("atmo", 1.0))) >= 1:
					if _get_int(stage, "_zoom_tier", 1) != int(cfg["tier_planet"]):
						stage.call("_set_zoom_tier", int(cfg["tier_planet"]))
						return true
					bot["chosen_goal"] = "dip_monolith"
					_exec_use_tool(stage, game_state, bot, "monolith")
					return true
		return false

	var sys: Dictionary = systems[target_sys]
	var ename: String = str(sys.get("owner", ""))
	if ename.is_empty() or ename == "Unbesiedelt" or ename == species or ename == "Eisenschwarm" or allied_set.has(ename):
		_clear_friends_target(bot)
		return false

	var at_target: bool = (cur_sys_idx == target_sys)
	var rel: int = int(sys.get("relation", 50))
	var est: Dictionary = _get_empire_stats_entry(stage, ename)
	var has_embassy: bool = bool(est.get("embassy", false))
	var gift_cost: int = _get_gift_cost(stage, cfg, ename)
	var active_m: Dictionary = _get_dict(stage, "_active_mission")
	var m_type: String = str(active_m.get("type", ""))
	var m_giver: String = str(active_m.get("giver", "")).strip_edges()
	var m_prog: int = int(active_m.get("progress", 0))
	var m_targ: int = maxi(1, int(active_m.get("target", 1)))
	var cargo: int = _get_int(stage, "_spice_cargo", 0)
	var needs_fav: bool = _needs_favour_for_ally(stage, sys, est, cfg)
	var market: Dictionary = _get_dict(stage, "_market")
	var sold_here: int = maxi(0, int(market.get(str(target_sys), 0)))
	var rules: Script = cfg.get("rules_script", null) as Script

	# 1. If hostile with this empire, travel to talk peace (or earn money).
	if rel < 25:
		if money < FALLBACK_PEACE_COST:
			bot["wait_reason"] = "money"
			return false
		if not at_target:
			bot["chosen_goal"] = "dip_travel:%s" % ename
			_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, target_sys, money, false)
			return true
		bot["chosen_goal"] = "dip_peace:%s" % ename
		_step_open_dip_with(stage, bot, [{"id": "peace", "payload": {"empire": ename}}], "peace")
		return true

	# 2. If relation >= ally_min_rel and no favour is needed, travel to ally immediately!
	if rel >= ally_min_rel and not needs_fav:
		if not at_target:
			bot["chosen_goal"] = "dip_travel:%s" % ename
			_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, target_sys, money, false)
			return true
		bot["chosen_goal"] = "dip_ally:%s" % ename
		_step_open_dip_with(stage, bot, [{"id": "ally", "payload": {"empire": ename}}], "ally")
		return true

	# 3. Active mission given by THIS people: work on it instead of travelling to them!
	if not active_m.is_empty() and m_giver == ename and m_prog < m_targ:
		if m_type == "ally_empire" and needs_fav:
			bot["chosen_goal"] = "cancel_ally_for_favour:%s" % ename
			_step_open_dip_with(stage, bot, [{"id": "cancel_mission", "payload": {}}], "cancel")
			return true
		bot["chosen_goal"] = "favour_work:%s" % m_type
		if _execute_mission_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, m_type, rng):
			return true
		if str(bot["wait_reason"]) == "money":
			return false
		if str(bot["wait_reason"]) == "bulwark_cd":
			return true
		bot["chosen_goal"] = "cancel_blocked_favour:%s" % ename
		_step_open_dip_with(stage, bot, [{"id": "cancel_mission", "payload": {}}], "cancel")
		return true

	# 4. Active mission belongs to SOMEBODY ELSE while a favour for the committed people is needed:
	# cancel it if it is far from done; otherwise finish it quickly first.
	if not active_m.is_empty() and m_giver != ename and needs_fav:
		if m_type == "ally_empire" or m_prog * 2 < m_targ:
			bot["chosen_goal"] = "cancel_other_for_favour:%s" % ename
			_step_open_dip_with(stage, bot, [{"id": "cancel_mission", "payload": {}}], "cancel")
			return true
		bot["chosen_goal"] = "finish_other_mission:%s" % m_type
		if _execute_mission_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, m_type, rng):
			return true
		if str(bot["wait_reason"]) == "money":
			return false
		if str(bot["wait_reason"]) == "bulwark_cd":
			return true
		bot["chosen_goal"] = "cancel_other_for_favour:%s" % ename
		_step_open_dip_with(stage, bot, [{"id": "cancel_mission", "payload": {}}], "cancel")
		return true

	# 5. Determine whether we actually have something to talk about with this people right now.
	var can_accept_favour: bool = needs_fav and active_m.is_empty()
	var skip_rel_spend: bool = needs_fav and rel >= (ally_rel - 18)
	var can_trade_rel: bool = cargo > 0 and rel < no_fav_cap and _market_factor_at(rules, sold_here) >= 0.55 and not skip_rel_spend
	var can_embassy: bool = (not has_embassy) and rel <= (no_fav_cap - 10) and money >= FALLBACK_EMBASSY_COST and not skip_rel_spend
	var can_gift: bool = rel < (no_fav_cap if needs_fav else ally_min_rel) and money >= gift_cost and not skip_rel_spend
	var has_talk_action: bool = can_accept_favour or can_embassy or can_gift or can_trade_rel

	if not at_target:
		if has_talk_action:
			bot["chosen_goal"] = "dip_travel:%s" % ename
			_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, target_sys, money, false)
			return true
		if not active_m.is_empty() and m_type != "ally_empire":
			if _execute_mission_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, m_type, rng):
				return true
			if str(bot["wait_reason"]) == "money":
				return false
		if rel < (no_fav_cap if needs_fav else ally_min_rel) and money < gift_cost:
			bot["wait_reason"] = "money"
		return false

	# At target system: execute dialog talk actions in one visit.
	var actions: Array[Dictionary] = []
	if can_accept_favour:
		var want_f: Array[String] = ["spice_delivery", "terraform_planet", "defend_colony", "colonize", "visit_systems"]
		var off: Dictionary = _pick_mission_offer(stage, cfg, systems, want_f, rng, true)
		if not off.is_empty():
			actions.append({"id": "accept_mission", "payload": off})
			bot["favour_empire"] = ename
	if can_trade_rel:
		actions.append({"id": "trade", "payload": {"empire": ename}})
	if can_embassy:
		actions.append({"id": "embassy", "payload": {"empire": ename}})
		money -= FALLBACK_EMBASSY_COST
	if can_gift and money >= gift_cost:
		actions.append({"id": "gift", "payload": {"empire": ename}})
	if active_m.is_empty() and not can_accept_favour:
		var want_m: Array[String] = ["spice_delivery", "terraform_planet", "defend_colony", "colonize", "visit_systems"]
		var off2: Dictionary = _pick_mission_offer(stage, cfg, systems, want_m, rng, true)
		if not off2.is_empty():
			actions.append({"id": "accept_mission", "payload": off2})

	if not actions.is_empty():
		var first_id: String = str(actions[0]["id"])
		if can_accept_favour and first_id == "accept_mission":
			bot["chosen_goal"] = "dip_favour:%s:%s" % [ename, str((actions[0]["payload"] as Dictionary).get("type", ""))]
			_step_open_dip_with(stage, bot, actions, "favour")
		else:
			bot["chosen_goal"] = "dip:%s:%s" % [ename, first_id]
			_step_open_dip_with(stage, bot, actions, "diplo")
		return true

	if not active_m.is_empty() and m_type != "ally_empire":
		if _execute_mission_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, rank, m_type, rng):
			return true
		if str(bot["wait_reason"]) == "money":
			return false

	if rel < (no_fav_cap if needs_fav else ally_min_rel) and money < gift_cost:
		bot["wait_reason"] = "money"
	return false


func _do_reach_goal(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	_rank: int,
	for_strophe: bool
) -> bool:
	var visited_count: int = _get_dict_size(stage, "_systems_visited")
	var outer_cols: int = _count_outer_colonies(stage)
	var col_cost: int = _get_colony_cost(stage, cfg)
	var sys_needs: Array[int] = cfg["reach_system_needs"] as Array[int]
	var col_needs: Array[int] = cfg["reach_colony_needs"] as Array[int]

	var r_note: int = int(_snapshot_song_notes(stage).get("reach", 0))
	var r_idx: int = clampi(r_note, 0, mini(sys_needs.size(), col_needs.size()) - 1)
	var sys_need: int = sys_needs[r_idx]
	var col_need: int = col_needs[r_idx]
	var need_colonies: bool = for_strophe and (outer_cols < col_need)
	var need_systems: bool = (not for_strophe) or (visited_count < sys_need)

	# Upgrade super_drive only when we have spare cash beyond colony cost (or don't need colonies).
	var drive_lvl: int = _get_int(stage, "_drive_level", 1)
	var can_buy_drive: bool = drive_lvl < FALLBACK_MAX_DRIVE_LEVEL and money >= FALLBACK_SUPER_DRIVE_COST and (not need_colonies or money >= col_cost + FALLBACK_SUPER_DRIVE_COST)
	if can_buy_drive and _is_tool_ready(stage, "super_drive"):
		bot["chosen_goal"] = "reach_drive"
		_exec_use_tool(stage, game_state, bot, "super_drive")
		return true

	# Opportunistic colony on the current system only when no other colony target is committed.
	if need_colonies and money >= col_cost and int(bot["target_colony_sys"]) < 0:
		var local_col: Dictionary = _find_best_colony_planet_in_sys(stage, systems, cur_sys_idx, cfg, true)
		if not local_col.is_empty():
			bot["target_colony_sys"] = cur_sys_idx
			bot["target_colony_planet"] = int(local_col["planet_idx"])
			bot["target_colony_only_new"] = true
			if _do_colony_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true):
				return true

	# Visit only as many systems as the next reach note needs.
	if need_systems:
		# If we also need colonies and can afford one right now, prefer founding a colony on an unvisited world!
		if need_colonies and money >= col_cost:
			if _do_colony_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true):
				return true
		# Otherwise visit nearest unvisited safe system (preferring good colony/spice worlds on the way).
		var visited: Dictionary = _get_dict(stage, "_systems_visited")
		var best_sys: int = _find_best_unvisited_system(stage, cfg, systems, cur_sys_idx, visited, need_colonies)
		if best_sys >= 0 and (not need_colonies or money >= col_cost):
			bot["chosen_goal"] = "reach_visit:%d" % best_sys
			_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, best_sys, money, false)
			return true

	# When outer colonies are fewer than the next note needs, found one (or earn money for it).
	if need_colonies:
		if _do_colony_goal(stage, game_state, cfg, bot, systems, cur_sys_idx, money, true):
			return true
		if str(bot["wait_reason"]) == "money":
			return false

	# Still need systems (colonies already sufficient for this note).
	if need_systems:
		if _do_visit_unvisited_system(stage, game_state, cfg, bot, systems, cur_sys_idx, money):
			return true

	# Fallback only outside the strophe cap: unlock wormhole key for exploration/XP.
	if not for_strophe and not _get_bool(stage, "_wormhole_unlocked", false) and _get_int(stage, "_captain_xp", 0) >= 250 and money >= FALLBACK_WORMHOLE_KEY_COST:
		if _is_tool_ready(stage, "wormhole_key"):
			bot["chosen_goal"] = "reach_wormhole_key"
			_exec_use_tool(stage, game_state, bot, "wormhole_key")
			return true
	return false


func _do_visit_unvisited_system(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int
) -> bool:
	var visited: Dictionary = _get_dict(stage, "_systems_visited")
	var best_sys: int = _find_best_unvisited_system(stage, cfg, systems, cur_sys_idx, visited, false)
	if best_sys >= 0:
		bot["chosen_goal"] = "visit:%d" % best_sys
		_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, best_sys, money, false)
		return true
	return false


func _do_courage_goal(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	_rank: int
) -> bool:
	var hp: float = _get_float(stage, "_ship_hp", 180.0)
	var max_hp: float = maxf(1.0, _get_float(stage, "_ship_max_hp", 180.0))
	var need_full: bool = bool(bot["bulwark_need_repair"])
	var hp_target: float = max_hp - 0.5 if need_full else max_hp * 0.80
	if hp < hp_target:
		if money >= 220 and _is_tool_ready(stage, "repair_nanites"):
			bot["chosen_goal"] = "courage_repair"
			_exec_use_tool(stage, game_state, bot, "repair_nanites")
			return true
		if money < 220:
			bot["wait_reason"] = "money"
			return false
		return true

	# After losing in a bulwark, only retry with full hull AND (+1 note or 60 s later).
	var bulwark_ready: bool = _can_try_bulwark(stage, bot, cfg, float(bot["elapsed_sec"]))
	var active_m: Dictionary = _get_dict(stage, "_active_mission")
	var need_defend_mission: bool = (not active_m.is_empty() and str(active_m.get("type", "")) == "defend_colony")
	if bulwark_ready and not (need_defend_mission and _find_nearest_hostile_non_bulwark(stage, cfg, systems, cur_sys_idx) >= 0):
		var target_bulwark: int = _find_nearest_bulwark(stage, cfg, systems, cur_sys_idx)
		if target_bulwark >= 0:
			if money < FALLBACK_MIN_BULWARK_CASH:
				bot["wait_reason"] = "money"
				return false
			bot["chosen_goal"] = "courage_bulwark:%d" % target_bulwark
			_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, target_bulwark, money, true)
			return true

	# Otherwise fight in the nearest hostile non-bulwark system (or wait out bulwark recovery).
	var hostile_sys: int = _find_nearest_hostile_non_bulwark(stage, cfg, systems, cur_sys_idx)
	if hostile_sys >= 0:
		bot["chosen_goal"] = "courage_hostile:%d" % hostile_sys
		_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, hostile_sys, money, false)
		return true

	if not bulwark_ready:
		bot["wait_reason"] = "bulwark_cd"
	return false


func _try_earn_money_step(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	mark_wait: bool
) -> bool:
	var cargo: int = _get_int(stage, "_spice_cargo", 0)
	if cargo > 0:
		if _sell_cargo_best_market(stage, game_state, cfg, bot, systems, cur_sys_idx, money):
			return true

	var harvest_target: Dictionary = _find_best_spice_planet(stage, cfg, systems, cur_sys_idx)
	if not harvest_target.is_empty():
		var t_sys: int = int(harvest_target["sys_idx"])
		var t_pi: int = int(harvest_target["planet_idx"])
		if t_sys != cur_sys_idx:
			bot["chosen_goal"] = "earn_harvest_travel:%d" % t_sys
			_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, t_sys, money, false)
			return true
		if _get_int(stage, "_zoom_tier", 1) != int(cfg["tier_planet"]) or _get_int(stage, "_current_planet_idx", 0) != t_pi:
			bot["chosen_goal"] = "earn_harvest_enter:%d" % t_pi
			stage.call("_enter_planet", t_pi)
			return true
		if _step_harvest_planet(stage, game_state, bot):
			bot["chosen_goal"] = "earn_harvest"
			return true

	# Scan any un-scanned planet in the current system for free Lumen + XP (skip bulwark).
	if not _is_bulwark(stage, cfg, cur_sys_idx):
		var planets: Array[Dictionary] = _dict_array_from_variant(systems[cur_sys_idx].get("planets", []))
		for pi: int in range(planets.size()):
			if not bool(planets[pi].get("scanned", false)) and not bool(planets[pi].get("destroyed", false)):
				if _get_int(stage, "_zoom_tier", 1) != int(cfg["tier_planet"]) or _get_int(stage, "_current_planet_idx", 0) != pi:
					bot["chosen_goal"] = "earn_scan_enter:%d" % pi
					stage.call("_enter_planet", pi)
					return true
				if _is_tool_ready(stage, "scanner"):
					bot["chosen_goal"] = "earn_scan"
					_exec_use_tool(stage, game_state, bot, "scanner")
					return true

	# If stuck in a bulwark while broke, leave to a safe neighbour.
	if _is_bulwark(stage, cfg, cur_sys_idx):
		var safe_sys: int = _find_nearest_safe_system(stage, cfg, systems, cur_sys_idx)
		if safe_sys >= 0:
			bot["chosen_goal"] = "earn_escape_bulwark:%d" % safe_sys
			_step_travel_toward(stage, game_state, cfg, bot, systems, cur_sys_idx, safe_sys, money, false)
			return true

	if mark_wait:
		bot["wait_reason"] = "money"
		bot["chosen_goal"] = "earn_wait"
	return false


# ------------------------------------------------------------------------------
# NAVIGATION / PATHFINDING
# ------------------------------------------------------------------------------
func _max_jump_distance(stage: Node3D, cfg: Dictionary) -> float:
	var drive_lvl: int = _get_int(stage, "_drive_level", 1)
	var xp: int = _get_int(stage, "_captain_xp", 0)
	var rinfo: Dictionary = _get_rank_info(cfg["catalog_script"] as Script, xp)
	return 20.0 + float(drive_lvl) * 14.0 + float(rinfo.get("drive_bonus", 0.0))


func _step_travel_toward(
	stage: Node3D,
	game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	dest_sys_idx: int,
	money: int,
	allow_bulwark: bool
) -> void:
	if cur_sys_idx == dest_sys_idx:
		_clear_travel(bot)
		return
	var prev_dest: int = int(bot["travel_dest_sys"])
	bot["travel_dest_sys"] = dest_sys_idx
	bot["travel_allow_bulwark"] = allow_bulwark
	if prev_dest != dest_sys_idx or str(bot["travel_reason"]).is_empty():
		bot["travel_reason"] = str(bot["chosen_goal"])
	var tier_galaxy: int = int(cfg["tier_galaxy"])
	if _get_int(stage, "_zoom_tier", 1) != tier_galaxy:
		stage.call("_set_zoom_tier", tier_galaxy)
		return

	var max_jump: float = _max_jump_distance(stage, cfg)
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	var dest_pos: Vector3 = systems[dest_sys_idx]["pos"] as Vector3
	if cur_pos.distance_to(dest_pos) <= max_jump:
		_exec_try_jump(stage, game_state, bot, dest_sys_idx)
		if _get_int(stage, "_current_sys_idx", -1) == dest_sys_idx:
			_clear_travel(bot)
		return

	var next_hop: int = _bfs_next_hop(stage, cfg, systems, cur_sys_idx, dest_sys_idx, max_jump, allow_bulwark)
	if next_hop >= 0:
		_exec_try_jump(stage, game_state, bot, next_hop)
		if _get_int(stage, "_current_sys_idx", -1) == dest_sys_idx:
			_clear_travel(bot)
		return

	# Retry allowing hostile/bulwark transit if no safe path exists.
	if not allow_bulwark:
		var any_hop: int = _bfs_next_hop(stage, cfg, systems, cur_sys_idx, dest_sys_idx, max_jump, true)
		if any_hop >= 0:
			_exec_try_jump(stage, game_state, bot, any_hop)
			if _get_int(stage, "_current_sys_idx", -1) == dest_sys_idx:
				_clear_travel(bot)
			return

	# No hop in range -> upgrade super_drive if possible.
	if _get_int(stage, "_drive_level", 1) < FALLBACK_MAX_DRIVE_LEVEL and money >= FALLBACK_SUPER_DRIVE_COST and _is_tool_ready(stage, "super_drive"):
		_exec_use_tool(stage, game_state, bot, "super_drive")
	else:
		_clear_travel(bot)
		bot["wait_reason"] = "money"


func _bfs_next_hop(
	stage: Node3D,
	cfg: Dictionary,
	systems: Array[Dictionary],
	start_idx: int,
	goal_idx: int,
	max_jump: float,
	allow_danger: bool
) -> int:
	var n: int = systems.size()
	if start_idx < 0 or start_idx >= n or goal_idx < 0 or goal_idx >= n:
		return -1
	var parent: Array[int] = []
	parent.resize(n)
	for i: int in range(n):
		parent[i] = -1
	parent[start_idx] = start_idx

	var queue: Array[int] = [start_idx]
	var head: int = 0
	var found: bool = false
	while head < queue.size():
		var u: int = queue[head]
		head += 1
		if u == goal_idx:
			found = true
			break
		var pu: Vector3 = systems[u]["pos"] as Vector3
		for v: int in range(n):
			if parent[v] != -1:
				continue
			if v != goal_idx and not allow_danger:
				if bool(systems[v].get("hostile", false)) or _is_bulwark(stage, cfg, v):
					continue
			var pv: Vector3 = systems[v]["pos"] as Vector3
			if pu.distance_to(pv) <= max_jump:
				parent[v] = u
				queue.append(v)

	if not found:
		return -1
	var step_idx: int = goal_idx
	while parent[step_idx] != start_idx and parent[step_idx] != step_idx:
		step_idx = parent[step_idx]
	return step_idx if step_idx != start_idx else -1


func _compute_move_vector(
	stage: Node3D,
	cfg: Dictionary,
	bot: Dictionary,
	in_combat: bool,
	visits_watching: bool
) -> Vector2:
	if visits_watching:
		return Vector2.ZERO
	if in_combat:
		var enemies: Array[Dictionary] = _get_dict_array(stage, "_enemies")
		var ship_pos: Vector3 = _get_vec3(stage, "_ship_pos", Vector3.ZERO)
		var best_d: float = INF
		var best_pos: Vector3 = Vector3.ZERO
		for e: Dictionary in enemies:
			var en: Node3D = e.get("node", null) as Node3D
			if en == null or not is_instance_valid(en):
				continue
			var d: float = ship_pos.distance_to(en.position)
			if d < best_d:
				best_d = d
				best_pos = en.position
		if best_d < INF:
			var to_e: Vector2 = Vector2(best_pos.x - ship_pos.x, best_pos.z - ship_pos.z)
			if to_e.length() < 0.05:
				return Vector2(1.0, 0.0)
			var tangent: Vector2 = Vector2(-to_e.y, to_e.x).normalized() * float(bot["orbit_sign"])
			# Gently keep medium combat distance.
			var radial: Vector2 = to_e.normalized()
			if best_d > 11.0:
				return (tangent * 0.7 + radial * 0.6).normalized()
			elif best_d < 5.5:
				return (tangent * 0.7 - radial * 0.6).normalized()
			return tangent
		return Vector2(1.0, 0.0)

	if bool(bot["heading_to_core"]) and _get_int(stage, "_zoom_tier", 1) == int(cfg["tier_galaxy"]):
		var sp: Vector3 = _get_vec3(stage, "_ship_pos", Vector3.ZERO)
		var to_core: Vector2 = Vector2(-sp.x, -sp.z)
		if to_core.length() > 0.25:
			return to_core.normalized()
	return Vector2.ZERO


# ------------------------------------------------------------------------------
# TARGET FINDERS
# ------------------------------------------------------------------------------
func _find_best_spice_planet(
	stage: Node3D,
	cfg: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int
) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = -100000.0
	var fallback_single: Dictionary = {}
	var fallback_score: float = -100000.0
	var prices: Dictionary = cfg["spice_prices"] as Dictionary
	var visited: Dictionary = _get_dict(stage, "_systems_visited")
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	for si: int in range(systems.size()):
		var sys: Dictionary = systems[si]
		if bool(sys.get("hostile", false)) or _is_bulwark(stage, cfg, si):
			continue
		var owner_n: String = str(sys.get("owner", ""))
		var is_vis: bool = visited.has(si)
		var planets: Array[Dictionary] = _dict_array_from_variant(sys.get("planets", []))
		var dist: float = 0.0 if si == cur_sys_idx else cur_pos.distance_to(sys["pos"] as Vector3)
		for pi: int in range(planets.size()):
			var p: Dictionary = planets[pi]
			if bool(p.get("destroyed", false)) or str(p.get("planet_kind", "")) == "gas":
				continue
			var stored: int = int(p.get("spice_stored", 0))
			if stored <= 0:
				continue
			var is_own_col: bool = bool(p.get("colonized", false))
			# Only consider own colonies or uninhabited wild planets (not foreign empires' planets).
			if not is_own_col and owner_n != "Unbesiedelt" and owner_n != str(cfg["species_name"]):
				continue
			var price_val: float = float(prices.get(str(p.get("spice", "")), 500)) / 500.0
			var score: float = float(stored) * 14.0 * price_val - dist * 0.8 + (40.0 if si == cur_sys_idx else 0.0) + (28.0 if is_own_col else 0.0) + (24.0 if is_vis else -18.0)
			if stored >= 2 or si == cur_sys_idx:
				if score > best_score:
					best_score = score
					best = {"sys_idx": si, "planet_idx": pi}
			elif score > fallback_score:
				fallback_score = score
				fallback_single = {"sys_idx": si, "planet_idx": pi}
	return best if not best.is_empty() else fallback_single


func _find_best_colony_planet_in_sys(
	stage: Node3D,
	systems: Array[Dictionary],
	si: int,
	cfg: Dictionary,
	only_new_planet: bool
) -> Dictionary:
	if si < 0 or si >= systems.size():
		return {}
	var sys: Dictionary = systems[si]
	var owner_n: String = str(sys.get("owner", ""))
	var species: String = str(cfg["species_name"])
	if owner_n != "Unbesiedelt" and owner_n != species:
		return {}
	if bool(sys.get("hostile", false)) or _is_bulwark(stage, cfg, si):
		return {}
	var home_sys_idx: int = _get_int(stage, "_home_sys_idx", int(cfg["home_sys_idx"]))
	var prices: Dictionary = cfg["spice_prices"] as Dictionary
	var best: Dictionary = {}
	var best_score: float = -100000.0
	var planets: Array[Dictionary] = _dict_array_from_variant(sys.get("planets", []))
	for pi: int in range(planets.size()):
		if si == home_sys_idx and pi == 0:
			continue
		var p: Dictionary = planets[pi]
		if bool(p.get("destroyed", false)) or str(p.get("planet_kind", "")) == "gas":
			continue
		var is_col: bool = bool(p.get("colonized", false))
		if only_new_planet and is_col:
			continue
		var max_cap: int = 1 + _compute_stab_t(p)
		var cur_lvl: int = int(p.get("colony_level", 0))
		if cur_lvl >= max_cap:
			continue
		var sp_price: float = float(prices.get(str(p.get("spice", "")), 500))
		var stored_bonus: float = float(int(p.get("spice_stored", 0))) * 35.0
		var new_bonus: float = 800.0 if not is_col else 0.0
		var score: float = new_bonus + sp_price * 0.5 + stored_bonus
		if score > best_score:
			best_score = score
			best = {"sys_idx": si, "planet_idx": pi, "score": score}
	return best


func _find_best_colony_planet(
	stage: Node3D,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	cfg: Dictionary,
	only_new_planet: bool
) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = -100000.0
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	var visited: Dictionary = _get_dict(stage, "_systems_visited")
	for si: int in range(systems.size()):
		var local: Dictionary = _find_best_colony_planet_in_sys(stage, systems, si, cfg, only_new_planet)
		if local.is_empty():
			continue
		var dist: float = 0.0 if si == cur_sys_idx else cur_pos.distance_to(systems[si]["pos"] as Vector3)
		var vis_bonus: float = 100.0 if visited.has(si) else 0.0
		var score: float = float(local["score"]) + vis_bonus - dist * 4.5 + (140.0 if si == cur_sys_idx else 0.0)
		if score > best_score:
			best_score = score
			best = {"sys_idx": si, "planet_idx": int(local["planet_idx"])}
	return best


func _find_best_unvisited_system(
	stage: Node3D,
	cfg: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	visited: Dictionary,
	prefer_colony: bool
) -> int:
	var best_sys: int = -1
	var best_score: float = -100000.0
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	for i: int in range(systems.size()):
		if i == cur_sys_idx or visited.has(i):
			continue
		if bool(systems[i].get("hostile", false)) or _is_bulwark(stage, cfg, i):
			continue
		var d: float = cur_pos.distance_to(systems[i]["pos"] as Vector3)
		var bonus: float = 0.0
		if prefer_colony and not _find_best_colony_planet_in_sys(stage, systems, i, cfg, true).is_empty():
			bonus = 18.0
		var score: float = bonus - d
		if score > best_score:
			best_score = score
			best_sys = i
	return best_sys


func _clear_colony_target(bot: Dictionary) -> void:
	bot["target_colony_sys"] = -1
	bot["target_colony_planet"] = -1
	bot["target_colony_only_new"] = true


func _is_colony_target_valid(
	stage: Node3D,
	systems: Array[Dictionary],
	cfg: Dictionary,
	si: int,
	pi: int,
	only_new_planet: bool
) -> bool:
	if si < 0 or si >= systems.size():
		return false
	var sys: Dictionary = systems[si]
	var owner_n: String = str(sys.get("owner", ""))
	var species: String = str(cfg["species_name"])
	if owner_n != "Unbesiedelt" and owner_n != species:
		return false
	if bool(sys.get("hostile", false)) or _is_bulwark(stage, cfg, si):
		return false
	var home_sys_idx: int = _get_int(stage, "_home_sys_idx", int(cfg["home_sys_idx"]))
	if si == home_sys_idx and pi == 0:
		return false
	var planets: Array[Dictionary] = _dict_array_from_variant(sys.get("planets", []))
	if pi < 0 or pi >= planets.size():
		return false
	var p: Dictionary = planets[pi]
	if bool(p.get("destroyed", false)) or str(p.get("planet_kind", "")) == "gas":
		return false
	if only_new_planet and bool(p.get("colonized", false)):
		return false
	var max_cap: int = 1 + _compute_stab_t(p)
	if int(p.get("colony_level", 0)) >= max_cap:
		return false
	return true


func _get_or_pick_colony_target(
	stage: Node3D,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	cfg: Dictionary,
	bot: Dictionary,
	only_new_planet: bool
) -> Dictionary:
	var saved_sys: int = int(bot["target_colony_sys"])
	var saved_pi: int = int(bot["target_colony_planet"])
	if saved_sys >= 0 and _is_colony_target_valid(stage, systems, cfg, saved_sys, saved_pi, only_new_planet):
		bot["target_colony_only_new"] = only_new_planet
		return {"sys_idx": saved_sys, "planet_idx": saved_pi}
	_clear_colony_target(bot)
	var picked: Dictionary = _find_best_colony_planet(stage, systems, cur_sys_idx, cfg, only_new_planet)
	if not picked.is_empty():
		bot["target_colony_sys"] = int(picked["sys_idx"])
		bot["target_colony_planet"] = int(picked["planet_idx"])
		bot["target_colony_only_new"] = only_new_planet
	return picked


func _clear_terra_target(bot: Dictionary) -> void:
	bot["target_terra_sys"] = -1
	bot["target_terra_planet"] = -1
	bot["target_terra_goal_t"] = 0


func _is_terra_target_valid(
	stage: Node3D,
	systems: Array[Dictionary],
	cfg: Dictionary,
	si: int,
	pi: int,
	target_goal_t: int
) -> bool:
	if si < 0 or si >= systems.size() or target_goal_t < 1 or target_goal_t > 3:
		return false
	var sys: Dictionary = systems[si]
	if bool(sys.get("hostile", false)) or _is_bulwark(stage, cfg, si):
		return false
	var home_sys_idx: int = _get_int(stage, "_home_sys_idx", int(cfg["home_sys_idx"]))
	if si == home_sys_idx and pi == 0:
		return false
	var planets: Array[Dictionary] = _dict_array_from_variant(sys.get("planets", []))
	if pi < 0 or pi >= planets.size():
		return false
	var p: Dictionary = planets[pi]
	if bool(p.get("destroyed", false)) or str(p.get("planet_kind", "")) == "gas":
		return false
	var stab_t: int = _compute_stab_t(p)
	return stab_t < target_goal_t and stab_t < 3


func _get_or_pick_terraform_target(
	stage: Node3D,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	cfg: Dictionary,
	bot: Dictionary,
	safe_goal_t: int,
	for_mission: bool
) -> Dictionary:
	var saved_sys: int = int(bot["target_terra_sys"])
	var saved_pi: int = int(bot["target_terra_planet"])
	var saved_goal_t: int = int(bot["target_terra_goal_t"])
	if saved_sys >= 0:
		var effective_goal_t: int = saved_goal_t if for_mission else maxi(saved_goal_t, safe_goal_t)
		if effective_goal_t < 1:
			effective_goal_t = safe_goal_t
		if _is_terra_target_valid(stage, systems, cfg, saved_sys, saved_pi, effective_goal_t):
			bot["target_terra_goal_t"] = effective_goal_t
			return {"sys_idx": saved_sys, "planet_idx": saved_pi, "goal_t": effective_goal_t}
	_clear_terra_target(bot)
	var picked: Dictionary = _find_best_terraform_planet(stage, systems, cur_sys_idx, cfg, safe_goal_t, for_mission)
	if not picked.is_empty():
		var p_sys: int = int(picked["sys_idx"])
		var p_pi: int = int(picked["planet_idx"])
		var p_dict: Dictionary = (systems[p_sys]["planets"] as Array)[p_pi] as Dictionary
		var p_stab_t: int = _compute_stab_t(p_dict)
		var next_goal_t: int = mini(3, p_stab_t + 1) if for_mission else safe_goal_t
		bot["target_terra_sys"] = p_sys
		bot["target_terra_planet"] = p_pi
		bot["target_terra_goal_t"] = next_goal_t
		return {"sys_idx": p_sys, "planet_idx": p_pi, "goal_t": next_goal_t}
	return {}


func _clear_friends_target(bot: Dictionary) -> void:
	bot["target_friends_sys"] = -1
	bot["target_friends_empire"] = ""


func _is_friends_target_valid(
	stage: Node3D,
	systems: Array[Dictionary],
	cfg: Dictionary,
	si: int,
	bot: Dictionary,
	allied_set: Dictionary
) -> bool:
	if si < 0 or si >= systems.size():
		return false
	var sys: Dictionary = systems[si]
	var ename: String = str(sys.get("owner", ""))
	var species: String = str(cfg["species_name"])
	if ename.is_empty() or ename == "Unbesiedelt" or ename == species or ename == "Eisenschwarm":
		return false
	var saved_emp: String = str(bot["target_friends_empire"])
	if not saved_emp.is_empty() and ename != saved_emp:
		return false
	if _is_bulwark(stage, cfg, si):
		return false
	if allied_set.has(ename):
		return false
	return true


func _get_or_pick_friends_target(
	stage: Node3D,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	cfg: Dictionary,
	bot: Dictionary,
	allied_set: Dictionary
) -> int:
	var saved_sys: int = int(bot["target_friends_sys"])
	if saved_sys >= 0 and _is_friends_target_valid(stage, systems, cfg, saved_sys, bot, allied_set):
		return saved_sys
	_clear_friends_target(bot)
	var picked: int = _find_best_diplomacy_system(stage, systems, cur_sys_idx, cfg, allied_set)
	if picked >= 0:
		bot["target_friends_sys"] = picked
		bot["target_friends_empire"] = str(systems[picked].get("owner", ""))
	return picked


func _find_best_terraform_planet(
	stage: Node3D,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	cfg: Dictionary,
	goal_t: int,
	for_mission: bool = false
) -> Dictionary:
	var species: String = str(cfg["species_name"])
	var home_sys_idx: int = _get_int(stage, "_home_sys_idx", int(cfg["home_sys_idx"]))
	var max_cur_t: int = 3 if for_mission else goal_t
	var best: Dictionary = {}
	var best_score: float = -100000.0
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	for si: int in range(systems.size()):
		var sys: Dictionary = systems[si]
		if bool(sys.get("hostile", false)) or _is_bulwark(stage, cfg, si):
			continue
		var owner_n: String = str(sys.get("owner", ""))
		var dist: float = 0.0 if si == cur_sys_idx else cur_pos.distance_to(sys["pos"] as Vector3)
		var planets: Array[Dictionary] = _dict_array_from_variant(sys.get("planets", []))
		for pi: int in range(planets.size()):
			if si == home_sys_idx and pi == 0:
				continue
			var p: Dictionary = planets[pi]
			if bool(p.get("destroyed", false)) or str(p.get("planet_kind", "")) == "gas":
				continue
			var stab_t: int = _compute_stab_t(p)
			if stab_t >= max_cur_t:
				continue
			var raw_t: int = _compute_t_score(float(p.get("temp", 1.0)), float(p.get("atmo", 1.0)))
			var own_bonus: float = 120.0 if owner_n == species else (60.0 if owner_n == "Unbesiedelt" else 0.0)
			var score: float = own_bonus + float(raw_t) * 45.0 + float(stab_t) * 35.0 - dist * 2.5 + (80.0 if si == cur_sys_idx else 0.0)
			if score > best_score:
				best_score = score
				best = {"sys_idx": si, "planet_idx": pi}
	return best


func _find_bio_donor_planet(systems: Array[Dictionary], cur_sys_idx: int) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = INF
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	for si: int in range(systems.size()):
		var planets: Array[Dictionary] = _dict_array_from_variant(systems[si].get("planets", []))
		var dist: float = 0.0 if si == cur_sys_idx else cur_pos.distance_to(systems[si]["pos"] as Vector3)
		for pi: int in range(planets.size()):
			var p: Dictionary = planets[pi]
			if bool(p.get("destroyed", false)) or str(p.get("planet_kind", "")) == "gas":
				continue
			var raw_t: int = _compute_t_score(float(p.get("temp", 1.0)), float(p.get("atmo", 1.0)))
			var fw_t: int = _compute_foodweb_tier(p)
			# Pick a planet where raw_t <= fw_t so abduction_beam collects instead of dropping.
			if fw_t >= 1 and raw_t <= fw_t and dist < best_d:
				best_d = dist
				best = {"sys_idx": si, "planet_idx": pi}
	return best


func _find_best_diplomacy_system(
	stage: Node3D,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	cfg: Dictionary,
	allied_set: Dictionary
) -> int:
	var species: String = str(cfg["species_name"])
	var empire_stats: Dictionary = _get_dict(stage, "_empire_stats")
	var best_idx: int = -1
	var best_score: float = -100000.0
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	var seen_empires: Dictionary = {}
	for si: int in range(systems.size()):
		var sys: Dictionary = systems[si]
		var ename: String = str(sys.get("owner", ""))
		if ename.is_empty() or ename == "Unbesiedelt" or ename == species or ename == "Eisenschwarm":
			continue
		if _is_bulwark(stage, cfg, si):
			continue
		if allied_set.has(ename):
			continue
		var est: Dictionary = _dict_from_variant(empire_stats.get(ename, {}))
		var rel: int = int(sys.get("relation", 50))
		var fav_bonus: float = 55.0 if int(est.get("missions", 0)) > 0 else 0.0
		var dist: float = 0.0 if si == cur_sys_idx else cur_pos.distance_to(sys["pos"] as Vector3)
		var score: float = float(rel) * 2.4 + fav_bonus - dist * 1.6 + (35.0 if si == cur_sys_idx else 0.0)
		if seen_empires.has(ename) and score <= float(seen_empires[ename]):
			continue
		seen_empires[ename] = score
		if score > best_score:
			best_score = score
			best_idx = si
	return best_idx


func _find_best_giver_system(
	stage: Node3D,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	empire_name: String,
	cfg: Dictionary
) -> int:
	# Prefer the highest-relation non-bulwark system of the giver so +18 from claiming pushes it closest to 80.
	var best_idx: int = -1
	var best_score: float = -100000.0
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	for si: int in range(systems.size()):
		if str(systems[si].get("owner", "")) != empire_name:
			continue
		if _is_bulwark(stage, cfg, si):
			continue
		var rel: int = int(systems[si].get("relation", 50))
		var d: float = 0.0 if si == cur_sys_idx else cur_pos.distance_to(systems[si]["pos"] as Vector3)
		var score: float = float(rel) * 2.0 - d
		if score > best_score:
			best_score = score
			best_idx = si
	return best_idx


func _find_nearest_mission_giver_system(
	stage: Node3D,
	cfg: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int
) -> int:
	var home_sys_idx: int = _get_int(stage, "_home_sys_idx", int(cfg["home_sys_idx"]))
	var species: String = str(cfg["species_name"])
	var best_idx: int = -1
	var best_d: float = INF
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	for si: int in range(systems.size()):
		if _is_bulwark(stage, cfg, si):
			continue
		var owner_n: String = str(systems[si].get("owner", ""))
		var gives_missions: bool = (si == home_sys_idx) or (owner_n != "Unbesiedelt" and owner_n != species and owner_n != "Eisenschwarm")
		if not gives_missions:
			continue
		var d: float = 0.0 if si == cur_sys_idx else cur_pos.distance_to(systems[si]["pos"] as Vector3)
		if d < best_d:
			best_d = d
			best_idx = si
	return best_idx


func _find_nearest_safe_system(
	stage: Node3D,
	cfg: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int
) -> int:
	var best_idx: int = -1
	var best_d: float = INF
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	for si: int in range(systems.size()):
		if si == cur_sys_idx:
			continue
		if bool(systems[si].get("hostile", false)) or _is_bulwark(stage, cfg, si):
			continue
		var d: float = cur_pos.distance_to(systems[si]["pos"] as Vector3)
		if d < best_d:
			best_d = d
			best_idx = si
	return best_idx


func _find_nearest_bulwark(stage: Node3D, cfg: Dictionary, systems: Array[Dictionary], cur_sys_idx: int) -> int:
	if not bool(cfg["has_bulwark_fn"]):
		return -1
	var best_idx: int = -1
	var best_d: float = INF
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	for si: int in range(systems.size()):
		if not _is_bulwark(stage, cfg, si):
			continue
		var d: float = cur_pos.distance_to(systems[si]["pos"] as Vector3)
		if d < best_d:
			best_d = d
			best_idx = si
	return best_idx


func _find_nearest_hostile_non_bulwark(
	stage: Node3D,
	cfg: Dictionary,
	systems: Array[Dictionary],
	cur_sys_idx: int
) -> int:
	var best_idx: int = -1
	var best_d: float = INF
	var cur_pos: Vector3 = systems[cur_sys_idx]["pos"] as Vector3
	for si: int in range(systems.size()):
		if si == cur_sys_idx or _is_bulwark(stage, cfg, si):
			continue
		if not bool(systems[si].get("hostile", false)) and int(systems[si].get("relation", 50)) >= 15:
			continue
		var d: float = cur_pos.distance_to(systems[si]["pos"] as Vector3)
		if d < best_d:
			best_d = d
			best_idx = si
	return best_idx


func _pick_best_climate_tool(climate_tools: Array, climate: Vector2) -> String:
	var cur_dist: float = climate.length()
	var best_id: String = ""
	var best_dist: float = cur_dist - 0.001
	for item_v: Variant in climate_tools:
		var t: Dictionary = item_v as Dictionary
		var shift: Vector2 = t.get("shift", Vector2.ZERO) as Vector2
		var nxt: Vector2 = (climate + shift).clamp(-Vector2.ONE, Vector2.ONE)
		var d: float = nxt.length()
		if d < best_dist:
			best_dist = d
			best_id = str(t["id"])
	return best_id


func _preferred_mission_types(
	style: String,
	cfg: Dictionary,
	stage: Node3D,
	systems: Array[Dictionary],
	cur_sys_idx: int,
	money: int,
	bot: Dictionary
) -> Array[String]:
	if style == "rusher":
		return ["spice_delivery", "defend_colony", "terraform_planet", "colonize", "visit_systems", "ally_empire"]
	if style == "trader":
		return ["spice_delivery", "colonize", "terraform_planet", "ally_empire", "defend_colony", "visit_systems"]
	if style == "diplomat":
		return ["ally_empire", "spice_delivery", "terraform_planet", "colonize", "defend_colony", "visit_systems"]
	if style == "warrior":
		return ["defend_colony", "spice_delivery", "colonize", "ally_empire", "terraform_planet", "visit_systems"]
	if style == "gardener":
		return ["terraform_planet", "spice_delivery", "colonize", "ally_empire", "defend_colony", "visit_systems"]
	if bool(cfg["has_song_api"]):
		var st: String = _pick_next_song_strophe(stage, cfg, systems, cur_sys_idx, money, bot, style)
		if st == "life":
			return ["terraform_planet", "spice_delivery", "colonize", "ally_empire", "defend_colony", "visit_systems"]
		if st == "friends":
			return ["ally_empire", "spice_delivery", "terraform_planet", "colonize", "defend_colony", "visit_systems"]
		if st == "courage":
			return ["defend_colony", "spice_delivery", "terraform_planet", "colonize", "ally_empire", "visit_systems"]
	return ["spice_delivery", "terraform_planet", "colonize", "defend_colony", "ally_empire", "visit_systems"]


func _pick_mission_offer(
	stage: Node3D,
	cfg: Dictionary,
	systems: Array[Dictionary],
	want_types: Array[String],
	rng: RandomNumberGenerator,
	allow_any_fallback: bool
) -> Dictionary:
	var offers: Array[Dictionary] = _get_mission_offers(stage, cfg)
	if offers.is_empty():
		return {}
	var unvisited_safe: int = _count_unvisited_safe_systems(stage, cfg, systems)
	var feasible: Array[Dictionary] = []
	var preferred_non_visit: Array[Dictionary] = []
	for off: Dictionary in offers:
		var mt: String = str(off.get("type", ""))
		var targ: int = maxi(1, int(off.get("target", 1)))
		if mt == "visit_systems" and unvisited_safe < targ:
			continue
		feasible.append(off)
		if mt != "visit_systems":
			preferred_non_visit.append(off)
	if feasible.is_empty():
		return {}

	var pool: Array[Dictionary] = preferred_non_visit if (unvisited_safe <= LOW_UNVISITED_THRESHOLD and not preferred_non_visit.is_empty()) else feasible
	for wt: String in want_types:
		for off: Dictionary in pool:
			if str(off.get("type", "")) == wt:
				return off.duplicate(true)
	if not allow_any_fallback and unvisited_safe <= LOW_UNVISITED_THRESHOLD and not preferred_non_visit.is_empty():
		pool = preferred_non_visit
	var pick_idx: int = rng.randi_range(0, pool.size() - 1)
	return pool[pick_idx].duplicate(true)


# ------------------------------------------------------------------------------
# ACTION WRAPPERS WITH ACCOUNTING
# ------------------------------------------------------------------------------
func _step_open_dip_with(stage: Node3D, bot: Dictionary, actions: Array[Dictionary], reason: String) -> void:
	if _is_dip_open(stage):
		bot["pending_dip_actions"] = actions
		bot["dip_reason"] = reason
		return
	if stage.has_method("_open_trade"):
		stage.call("_open_trade")
		bot["dialog_read_timer"] = DIALOG_READ_EXTRA_SEC
		bot["pending_dip_actions"] = actions
		bot["dip_reason"] = reason


func _close_dip_dialog(stage: Node3D) -> void:
	var dlg: Control = stage.get("_dip_dialog") as Control
	if dlg != null and is_instance_valid(dlg) and dlg.visible:
		if dlg.has_method("_on_close"):
			dlg.call("_on_close")
		else:
			dlg.visible = false


func _exec_use_tool(stage: Node3D, game_state: Node, bot: Dictionary, tool_id: String) -> void:
	if not stage.has_method("_use_tool"):
		return
	var pre_sb: int = _get_int(game_state, "sporebucks", 0)
	var pre_xp: int = _get_int(stage, "_captain_xp", 0)
	stage.call("_use_tool", tool_id)
	var post_sb: int = _get_int(game_state, "sporebucks", 0)
	var post_xp: int = _get_int(stage, "_captain_xp", 0)
	var dsb: int = post_sb - pre_sb
	var dxp: int = post_xp - pre_xp

	if dsb > 0:
		if tool_id == "cash_converter":
			bot["inc_sale"] = int(bot["inc_sale"]) + dsb
		elif tool_id == "scanner":
			bot["inc_scan"] = int(bot["inc_scan"]) + dsb
		else:
			bot["inc_other"] = int(bot["inc_other"]) + dsb
	elif dsb < 0:
		var spent: int = -dsb
		if tool_id in ["colony_pack", "spice_storage", "uber_turret"]:
			bot["spend_colony"] = int(bot["spend_colony"]) + spent
			_record_strophe_spend(bot, "colony", spent)
		elif tool_id in ["heater", "cooler", "atmo_gen", "atmo_drain", "cloud_vacuum", "ice_asteroid", "volcano", "eco_seed", "staff_of_life", "eco_stabilizer", "bio_protector"]:
			bot["spend_terra"] = int(bot["spend_terra"]) + spent
			_record_strophe_spend(bot, "terra", spent)
		elif tool_id in ["pulse_laser", "mega_laser", "proton_missile", "antimatter_bomb", "auto_turret", "energy_shield", "repair_nanites", "planet_buster"]:
			bot["spend_weapons"] = int(bot["spend_weapons"]) + spent
			_record_strophe_spend(bot, "weapons", spent)
		elif tool_id in ["happy_ray", "embassy", "monolith"]:
			bot["spend_diplo"] = int(bot["spend_diplo"]) + spent
			_record_strophe_spend(bot, "diplo", spent)
		elif tool_id in ["super_drive", "wormhole_key", "return_beacon"]:
			bot["spend_travel"] = int(bot["spend_travel"]) + spent
			_record_strophe_spend(bot, "travel", spent)
		else:
			bot["spend_other"] = int(bot["spend_other"]) + spent

	if dxp > 0:
		if tool_id == "cash_converter":
			bot["xp_sale"] = int(bot["xp_sale"]) + dxp
		elif tool_id == "scanner":
			bot["xp_scan"] = int(bot["xp_scan"]) + dxp
		elif tool_id in ["colony_pack", "spice_storage", "uber_turret"]:
			bot["xp_colony"] = int(bot["xp_colony"]) + dxp
		elif tool_id in ["heater", "cooler", "atmo_gen", "atmo_drain", "cloud_vacuum", "ice_asteroid", "volcano", "eco_seed", "staff_of_life", "eco_stabilizer", "bio_protector"]:
			bot["xp_terra"] = int(bot["xp_terra"]) + dxp
		elif tool_id in ["happy_ray", "embassy", "monolith"]:
			bot["xp_diplo"] = int(bot["xp_diplo"]) + dxp
		elif tool_id in ["super_drive", "wormhole_key", "return_beacon"]:
			bot["xp_travel"] = int(bot["xp_travel"]) + dxp
		else:
			bot["xp_other"] = int(bot["xp_other"]) + dxp


func _exec_diplomacy_action(stage: Node3D, game_state: Node, bot: Dictionary, action_id: String, payload: Dictionary) -> void:
	if not stage.has_method("_on_diplomacy_action"):
		return
	var pre_m: Dictionary = _get_dict(stage, "_active_mission")
	var pre_m_type: String = str(pre_m.get("type", "unknown"))
	var pre_sb: int = _get_int(game_state, "sporebucks", 0)
	var pre_xp: int = _get_int(stage, "_captain_xp", 0)
	stage.call("_on_diplomacy_action", action_id, payload)
	var post_sb: int = _get_int(game_state, "sporebucks", 0)
	var post_xp: int = _get_int(stage, "_captain_xp", 0)
	var dsb: int = post_sb - pre_sb
	var dxp: int = post_xp - pre_xp

	if dsb > 0:
		if action_id == "trade":
			bot["inc_sale"] = int(bot["inc_sale"]) + dsb
		elif action_id == "claim_mission":
			bot["inc_mission"] = int(bot["inc_mission"]) + dsb
		else:
			bot["inc_other"] = int(bot["inc_other"]) + dsb
	elif dsb < 0:
		var spent: int = -dsb
		if action_id in ["gift", "embassy", "peace"]:
			bot["spend_diplo"] = int(bot["spend_diplo"]) + spent
			_record_strophe_spend(bot, "diplo", spent)
		else:
			bot["spend_other"] = int(bot["spend_other"]) + spent

	if dxp > 0:
		if action_id == "trade":
			bot["xp_sale"] = int(bot["xp_sale"]) + dxp
		elif action_id == "claim_mission":
			bot["xp_mission"] = int(bot["xp_mission"]) + dxp
		elif action_id in ["gift", "embassy", "ally"]:
			bot["xp_diplo"] = int(bot["xp_diplo"]) + dxp
		else:
			bot["xp_other"] = int(bot["xp_other"]) + dxp

	if action_id == "claim_mission" and not pre_m.is_empty() and _get_dict(stage, "_active_mission").is_empty():
		var m_counts: Dictionary = bot["missions_by_type"] as Dictionary
		m_counts[pre_m_type] = int(m_counts.get(pre_m_type, 0)) + 1


func _exec_superpower(stage: Node3D, game_state: Node, bot: Dictionary) -> void:
	if not stage.has_method("_trigger_superpower"):
		return
	var pre_sb: int = _get_int(game_state, "sporebucks", 0)
	var pre_xp: int = _get_int(stage, "_captain_xp", 0)
	stage.call("_trigger_superpower")
	var post_sb: int = _get_int(game_state, "sporebucks", 0)
	var post_xp: int = _get_int(stage, "_captain_xp", 0)
	if post_sb > pre_sb:
		bot["inc_superpower"] = int(bot["inc_superpower"]) + (post_sb - pre_sb)
	if post_xp > pre_xp:
		bot["xp_other"] = int(bot["xp_other"]) + (post_xp - pre_xp)


func _exec_try_jump(stage: Node3D, _game_state: Node, bot: Dictionary, dest_idx: int) -> void:
	if not stage.has_method("_try_jump"):
		return
	var pre_xp: int = _get_int(stage, "_captain_xp", 0)
	stage.call("_try_jump", dest_idx)
	var post_xp: int = _get_int(stage, "_captain_xp", 0)
	if post_xp > pre_xp:
		bot["xp_explore"] = int(bot["xp_explore"]) + (post_xp - pre_xp)


# ------------------------------------------------------------------------------
# MILESTONES & PROGRESS SIGNATURES
# ------------------------------------------------------------------------------
func _update_milestones(
	stage: Node3D,
	catalog_script: Script,
	cfg: Dictionary,
	bot: Dictionary,
	cur_min: float,
	start_colonies: int,
	start_allies: int,
	start_terra_map: Dictionary
) -> void:
	var xp: int = _get_int(stage, "_captain_xp", 0)
	var cur_rank: int = int(_get_rank_info(catalog_script, xp).get("rank", 1))
	var rank_mins: Dictionary = bot["rank_minutes"] as Dictionary
	for r: int in TRACKED_RANKS:
		if cur_rank >= r and not rank_mins.has(r):
			rank_mins[r] = cur_min

	if float(bot["first_colony_min"]) < 0.0 and _count_player_colonies(stage) > start_colonies:
		bot["first_colony_min"] = cur_min
	if float(bot["first_ally_min"]) < 0.0 and _count_allies(stage) > start_allies:
		bot["first_ally_min"] = cur_min
	if float(bot["first_terra_min"]) < 0.0:
		var cur_terra_map: Dictionary = _snapshot_planet_stab_t(stage)
		for key_v: Variant in cur_terra_map.keys():
			var prev_t: int = int(start_terra_map.get(key_v, 0))
			var now_t: int = int(cur_terra_map[key_v])
			if prev_t < 1 and now_t >= 1:
				bot["first_terra_min"] = cur_min
				break

	if bool(cfg["has_song_api"]):
		var prev_notes: Dictionary = bot["has_song_notes_prev"] as Dictionary
		var cur_notes: Dictionary = _snapshot_song_notes(stage)
		var events: Array = bot["song_note_events"] as Array
		for sid_v: Variant in cur_notes.keys():
			var sid: String = str(sid_v)
			var old_n: int = int(prev_notes.get(sid, 0))
			var new_n: int = int(cur_notes[sid])
			if new_n > old_n:
				for n_i: int in range(old_n + 1, new_n + 1):
					events.append({"id": sid, "note": n_i, "min": cur_min})
		bot["has_song_notes_prev"] = cur_notes


func _snapshot_progress_sig(stage: Node3D, game_state: Node, cfg: Dictionary) -> Dictionary:
	return {
		"notes": _count_song_notes_total(stage) if bool(cfg["has_song_api"]) else 0,
		"xp": _get_int(stage, "_captain_xp", 0),
		"money": _get_int(game_state, "sporebucks", 0),
		"life": _sum_planet_life(stage),
	}


func _has_progress(base: Dictionary, cur: Dictionary) -> bool:
	return (
		int(cur["notes"]) != int(base["notes"])
		or int(cur["xp"]) != int(base["xp"])
		or int(cur["money"]) != int(base["money"])
		or int(cur["life"]) != int(base["life"])
	)


func _sum_planet_life(stage: Node3D) -> int:
	var total: int = 0
	var systems: Array[Dictionary] = _get_dict_array(stage, "_systems")
	for sys: Dictionary in systems:
		var planets: Array[Dictionary] = _dict_array_from_variant(sys.get("planets", []))
		for p: Dictionary in planets:
			total += _compute_stab_t(p)
			var flora: Dictionary = _dict_from_variant(p.get("flora", {}))
			var fauna: Dictionary = _dict_from_variant(p.get("fauna", {}))
			for k: String in FALLBACK_PLANTS:
				total += int(flora.get(k, 0))
			for k: String in FALLBACK_ANIMALS:
				total += int(fauna.get(k, 0))
	return total


func _snapshot_planet_stab_t(stage: Node3D) -> Dictionary:
	var out: Dictionary = {}
	var systems: Array[Dictionary] = _get_dict_array(stage, "_systems")
	for si: int in range(systems.size()):
		var planets: Array[Dictionary] = _dict_array_from_variant(systems[si].get("planets", []))
		for pi: int in range(planets.size()):
			out["%d_%d" % [si, pi]] = _compute_stab_t(planets[pi])
	return out


# ------------------------------------------------------------------------------
# OPTIONAL COMING-VERSION API WRAPPERS
# ------------------------------------------------------------------------------
func _call_song_progress(stage: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not stage.has_method("_song_progress"):
		return out
	var res: Variant = stage.call("_song_progress")
	if res is Array:
		for item_v: Variant in (res as Array):
			if item_v is Dictionary:
				out.append(item_v as Dictionary)
	return out


func _snapshot_song_notes(stage: Node3D) -> Dictionary:
	var out: Dictionary = {}
	for entry: Dictionary in _call_song_progress(stage):
		out[str(entry.get("id", ""))] = int(entry.get("notes", 0))
	return out


func _count_song_notes_total(stage: Node3D) -> int:
	var total: int = 0
	for entry: Dictionary in _call_song_progress(stage):
		total += int(entry.get("notes", 0))
	return total


func _is_song_threshold_met(stage: Node3D) -> bool:
	var prog: Array[Dictionary] = _call_song_progress(stage)
	if prog.is_empty():
		return true
	var total: int = 0
	for entry: Dictionary in prog:
		var n: int = int(entry.get("notes", 0))
		if n < 1:
			return false
		total += n
	return total >= 9


func _call_song_open(stage: Node3D) -> bool:
	if not stage.has_method("_song_open"):
		return true
	var res: Variant = stage.call("_song_open")
	return bool(res) if res is bool else false


func _get_colony_cost(stage: Node3D, cfg: Dictionary) -> int:
	if bool(cfg["has_tool_cost"]):
		var res: Variant = stage.call("_tool_cost", {"id": "colony_pack"})
		if res is int or res is float:
			return maxi(0, int(res))
	var rules: Script = cfg.get("rules_script", null) as Script
	if rules != null and _script_has_method(rules, "colony_cost"):
		var res2: Variant = rules.call("colony_cost", _count_outer_colonies(stage))
		if res2 is int or res2 is float:
			return maxi(0, int(res2))
	return FALLBACK_COLONY_COST


func _get_gift_cost(stage: Node3D, cfg: Dictionary, empire_name: String) -> int:
	var rules: Script = cfg.get("rules_script", null) as Script
	if rules != null and _script_has_method(rules, "gift_cost"):
		var est: Dictionary = _get_empire_stats_entry(stage, empire_name)
		var given_count: int = maxi(0, int(est.get("gifts", 0)))
		var res: Variant = rules.call("gift_cost", given_count)
		if res is int or res is float:
			return maxi(0, int(res))
	return FALLBACK_GIFT_COST


func _get_empire_stats_entry(stage: Node3D, empire_name: String) -> Dictionary:
	var empire_stats: Dictionary = _get_dict(stage, "_empire_stats")
	return _dict_from_variant(empire_stats.get(empire_name, {}))


func _allied_empires_set(systems: Array[Dictionary], species: String, ally_rel: int) -> Dictionary:
	var seen: Dictionary = {}
	for sys: Dictionary in systems:
		var owner_n: String = str(sys.get("owner", ""))
		if owner_n.is_empty() or owner_n == species or owner_n == "Unbesiedelt" or owner_n == "Eisenschwarm":
			continue
		if int(sys.get("relation", 0)) >= ally_rel:
			seen[owner_n] = true
	return seen


func _needs_favour_for_ally(stage: Node3D, sys: Dictionary, est: Dictionary, cfg: Dictionary) -> bool:
	if bool(cfg["has_needs_favour_fn"]):
		var res: Variant = stage.call("_needs_favour_for_ally", sys)
		if res is bool:
			return bool(res)
	var ename: String = str(sys.get("owner", ""))
	if ename.is_empty() or ename == str(cfg["species_name"]) or ename == "Unbesiedelt":
		return false
	if int(sys.get("relation", 50)) >= int(cfg["ally_relation"]):
		return false
	return int(est.get("missions", 0)) <= 0


func _count_outer_colonies(stage: Node3D) -> int:
	if stage.has_method("_count_outer_colonies"):
		return int(stage.call("_count_outer_colonies"))
	var home_sys_idx: int = _get_int(stage, "_home_sys_idx", 22)
	var systems: Array[Dictionary] = _get_dict_array(stage, "_systems")
	var total: int = 0
	for si: int in range(systems.size()):
		var planets: Array[Dictionary] = _dict_array_from_variant(systems[si].get("planets", []))
		for pi: int in range(planets.size()):
			if si == home_sys_idx and pi == 0:
				continue
			var p: Dictionary = planets[pi]
			if bool(p.get("colonized", false)) and not bool(p.get("destroyed", false)):
				total += 1
	return total


func _count_unvisited_safe_systems(stage: Node3D, cfg: Dictionary, systems: Array[Dictionary]) -> int:
	var visited: Dictionary = _get_dict(stage, "_systems_visited")
	var count: int = 0
	for si: int in range(systems.size()):
		if visited.has(si):
			continue
		if bool(systems[si].get("hostile", false)) or _is_bulwark(stage, cfg, si):
			continue
		count += 1
	return count


func _can_try_bulwark(stage: Node3D, bot: Dictionary, cfg: Dictionary, elapsed_sec: float) -> bool:
	if not bool(bot["bulwark_need_repair"]):
		return true
	var hp: float = _get_float(stage, "_ship_hp", 180.0)
	var max_hp: float = maxf(1.0, _get_float(stage, "_ship_max_hp", 180.0))
	if hp < max_hp - 0.5:
		return false
	var cur_notes: int = _count_song_notes_total(stage) if bool(cfg["has_song_api"]) else 0
	var note_ok: bool = bool(cfg["has_song_api"]) and cur_notes >= int(bot["bulwark_retry_min_notes"])
	var time_ok: bool = elapsed_sec >= float(bot["bulwark_retry_after_sec"])
	if note_ok or time_ok:
		bot["bulwark_need_repair"] = false
		return true
	return false


func _next_life_target_t(stage: Node3D) -> int:
	var prog: Array[Dictionary] = _call_song_progress(stage)
	for entry: Dictionary in prog:
		if str(entry.get("id", "")) == "life":
			var ln: int = int(entry.get("notes", 0))
			if ln == 0:
				return 1
			if ln == 1:
				return 2
			var txt: String = str(entry.get("text", ""))
			return 3 if txt.contains("Stufe 3") else 2
	return 2


func _get_mission_offers(stage: Node3D, cfg: Dictionary) -> Array[Dictionary]:
	if bool(cfg["has_mission_offers"]):
		var res: Variant = stage.call("_mission_offers")
		var out: Array[Dictionary] = []
		if res is Array:
			for item_v: Variant in (res as Array):
				if item_v is Dictionary:
					out.append((item_v as Dictionary).duplicate(true))
		return out
	var fallback_out: Array[Dictionary] = []
	for off: Dictionary in FIXED_MISSION_OFFERS:
		fallback_out.append(off.duplicate(true))
	return fallback_out


func _is_bulwark(stage: Node3D, cfg: Dictionary, sys_idx: int) -> bool:
	if not bool(cfg["has_bulwark_fn"]):
		return false
	var res: Variant = stage.call("_is_bulwark", sys_idx)
	return bool(res) if res is bool else false


# ------------------------------------------------------------------------------
# CATALOG & ECO MATH HELPERS (no class_name references)
# ------------------------------------------------------------------------------
func _compute_t_score(temp: float, atmo: float) -> int:
	if not is_finite(temp) or not is_finite(atmo):
		return 0
	var d: float = sqrt(temp * temp + atmo * atmo)
	if not is_finite(d):
		return 0
	if d <= 0.25:
		return 3
	if d <= 0.52:
		return 2
	if d <= 0.85:
		return 1
	return 0


func _compute_foodweb_tier(planet: Dictionary) -> int:
	var flora: Dictionary = _dict_from_variant(planet.get("flora", {}))
	var fauna: Dictionary = _dict_from_variant(planet.get("fauna", {}))
	var min_f: int = mini(int(flora.get("small", 0)), mini(int(flora.get("medium", 0)), int(flora.get("large", 0))))
	var min_a: int = mini(int(fauna.get("herbivore_1", 0)), mini(int(fauna.get("herbivore_2", 0)), int(fauna.get("carnivore", 0))))
	return clampi(mini(min_f, min_a), 0, 3)


func _compute_stab_t(planet: Dictionary) -> int:
	var raw_t: int = _compute_t_score(float(planet.get("temp", 1.0)), float(planet.get("atmo", 1.0)))
	if bool(planet.get("eco_stabilized", false)):
		return raw_t
	return mini(raw_t, _compute_foodweb_tier(planet))


func _read_zoom_tiers(stage_consts: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"PLANET": DEFAULT_TIER_PLANET,
		"SYSTEM": DEFAULT_TIER_SYSTEM,
		"GALAXY": DEFAULT_TIER_GALAXY,
	}
	var zt_v: Variant = stage_consts.get("ZoomTier", null)
	if zt_v is Dictionary:
		var zt: Dictionary = zt_v as Dictionary
		if zt.has("PLANET"):
			out["PLANET"] = int(zt["PLANET"])
		if zt.has("SYSTEM"):
			out["SYSTEM"] = int(zt["SYSTEM"])
		if zt.has("GALAXY"):
			out["GALAXY"] = int(zt["GALAXY"])
	return out


func _read_spice_prices(catalog_script: Script) -> Dictionary:
	var out: Dictionary = FALLBACK_SPICE_PRICES.duplicate(true)
	if catalog_script == null:
		return out
	var cmap: Dictionary = catalog_script.get_script_constant_map()
	var sp_v: Variant = cmap.get("SPICE_PRICES", null)
	if sp_v is Dictionary:
		for k_v: Variant in (sp_v as Dictionary).keys():
			out[str(k_v)] = int((sp_v as Dictionary)[k_v])
	return out


func _read_free_climate_tools(catalog_script: Script) -> Array:
	var out: Array = []
	if catalog_script != null:
		var cmap: Dictionary = catalog_script.get_script_constant_map()
		var tools_v: Variant = cmap.get("SPACE_TOOLS", null)
		if tools_v is Array:
			for item_v: Variant in (tools_v as Array):
				if not (item_v is Dictionary):
					continue
				var t: Dictionary = item_v as Dictionary
				if t.has("shift") and int(t.get("cost", 0)) == 0 and int(t.get("min_rank", 1)) <= 1:
					out.append({"id": str(t["id"]), "shift": t["shift"]})
	if out.is_empty():
		for tid_v: Variant in FALLBACK_CLIMATE_SHIFTS.keys():
			out.append({"id": str(tid_v), "shift": FALLBACK_CLIMATE_SHIFTS[tid_v]})
	return out


func _get_rank_info(catalog_script: Script, xp: int) -> Dictionary:
	if catalog_script != null and _script_has_method(catalog_script, "get_rank_for_xp"):
		var res: Variant = catalog_script.call("get_rank_for_xp", xp)
		if res is Dictionary:
			return res as Dictionary
	var thresholds: Array[int] = [0, 150, 380, 700, 1100, 1600, 2200, 2900, 3700, 4600]
	var r: int = 1
	for i: int in range(thresholds.size()):
		if xp >= thresholds[i]:
			r = i + 1
	return {"rank": r, "drive_bonus": 0.0}


func _get_superpower_id(game_state: Node) -> String:
	if game_state.has_method("get_current_archetype") and game_state.has_method("get_archetype_info"):
		var arch_v: Variant = game_state.call("get_current_archetype")
		var info_v: Variant = game_state.call("get_archetype_info", arch_v)
		if info_v is Dictionary:
			return str((info_v as Dictionary).get("superpower_id", "wanderer_boost"))
	return "wanderer_boost"


# ------------------------------------------------------------------------------
# GENERIC OBJECT / STATE HELPERS
# ------------------------------------------------------------------------------
func _is_in_combat(stage: Node3D, cfg: Dictionary) -> bool:
	if _get_bool(stage, "_core_fight", false):
		return true
	if _get_bool(stage, "_bulwark_fight", false):
		return true
	if _get_int(stage, "_zoom_tier", 1) == int(cfg["tier_galaxy"]):
		return false
	return _get_array_size(stage, "_enemies") > 0


func _is_dip_open(stage: Node3D) -> bool:
	if not _has_prop(stage, "_dip_dialog"):
		return false
	var dlg: Variant = stage.get("_dip_dialog")
	if dlg is Control and is_instance_valid(dlg):
		return (dlg as Control).visible
	return false


func _is_visits_watching(stage: Node3D) -> bool:
	if not _has_prop(stage, "_visits"):
		return false
	var vis: Variant = stage.get("_visits")
	if vis is Object and is_instance_valid(vis) and _has_prop(vis as Object, "watching"):
		return _get_bool(vis as Object, "watching", false)
	return false


func _is_planet_flight_busy(stage: Node3D, cfg: Dictionary) -> bool:
	if _get_int(stage, "_zoom_tier", 1) != int(cfg["tier_planet"]):
		return false
	if not _has_prop(stage, "_flight"):
		return false
	var fl: Variant = stage.get("_flight")
	if fl is Object and (fl as Object).has_method("is_flying_to"):
		var res: Variant = (fl as Object).call("is_flying_to")
		return bool(res) if res is bool else false
	return false


func _is_tool_ready(stage: Node3D, tool_id: String) -> bool:
	var cds: Dictionary = _get_dict(stage, "_tool_cooldowns")
	return float(cds.get(tool_id, 0.0)) <= 0.05


func _get_current_planet(stage: Node3D) -> Dictionary:
	var systems: Array[Dictionary] = _get_dict_array(stage, "_systems")
	var si: int = _get_int(stage, "_current_sys_idx", 0)
	if si < 0 or si >= systems.size():
		return {}
	var planets: Array[Dictionary] = _dict_array_from_variant(systems[si].get("planets", []))
	var pi: int = clampi(_get_int(stage, "_current_planet_idx", 0), 0, maxi(0, planets.size() - 1))
	return planets[pi] if pi < planets.size() else {}


func _count_player_colonies(stage: Node3D) -> int:
	if stage.has_method("_count_player_colonies"):
		return int(stage.call("_count_player_colonies"))
	var n: int = 0
	for sys: Dictionary in _get_dict_array(stage, "_systems"):
		for p: Dictionary in _dict_array_from_variant(sys.get("planets", [])):
			if bool(p.get("colonized", false)):
				n += 1
	return n


func _count_allies(stage: Node3D) -> int:
	if stage.has_method("_count_allies"):
		return int(stage.call("_count_allies"))
	return 0


func _get_status_text(stage: Node3D) -> String:
	if not _has_prop(stage, "_status_lbl"):
		return ""
	var lbl: Variant = stage.get("_status_lbl")
	if lbl is Object and is_instance_valid(lbl) and _has_prop(lbl as Object, "text"):
		return str((lbl as Object).get("text"))
	return ""


func _call_next_goal(stage: Node3D) -> String:
	if not stage.has_method("_next_goal"):
		return ""
	var res: Variant = stage.call("_next_goal")
	return str(res) if res != null else ""


func _script_has_method(script_obj: Script, method_name: String) -> bool:
	if script_obj == null:
		return false
	for info: Dictionary in script_obj.get_script_method_list():
		if str(info.get("name", "")) == method_name:
			return true
	return false


func _const_int(constants: Dictionary, key: String, fallback: int) -> int:
	var v: Variant = constants.get(key, null)
	if v is int:
		return int(v)
	if v is float and is_finite(float(v)):
		return int(float(v))
	return fallback


func _const_float(constants: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = constants.get(key, null)
	if v is float and is_finite(float(v)):
		return float(v)
	if v is int:
		return float(int(v))
	return fallback


func _const_int_array(constants: Dictionary, key: String, fallback: Array[int]) -> Array[int]:
	var v: Variant = constants.get(key, null)
	if v is Array and not (v as Array).is_empty():
		var out: Array[int] = []
		for item_v: Variant in (v as Array):
			out.append(int(item_v))
		return out
	return fallback.duplicate()


func _format_commitment_tag(bot: Dictionary) -> String:
	var parts: Array[String] = []
	var st: String = str(bot.get("committed_strophe", ""))
	if not st.is_empty():
		parts.append("st=%s" % st)
	var t_dip: int = int(bot.get("target_friends_sys", -1))
	if t_dip >= 0:
		var emp: String = str(bot.get("target_friends_empire", ""))
		parts.append("t_dip=%d(%s)" % [t_dip, emp] if not emp.is_empty() else "t_dip=%d" % t_dip)
	var t_terra: int = int(bot.get("target_terra_sys", -1))
	if t_terra >= 0:
		parts.append("t_terra=%d.%d->T%d" % [t_terra, int(bot.get("target_terra_planet", -1)), int(bot.get("target_terra_goal_t", 0))])
	var t_col: int = int(bot.get("target_colony_sys", -1))
	if t_col >= 0:
		parts.append("t_col=%d.%d" % [t_col, int(bot.get("target_colony_planet", -1))])
	var nav: int = int(bot.get("travel_dest_sys", -1))
	if nav >= 0:
		parts.append("nav=%d" % nav)
	return ",".join(parts)


func _print_trace_line(
	stage: Node3D,
	_game_state: Node,
	cfg: Dictionary,
	bot: Dictionary,
	cur_min: float,
	sys_idx: int,
	money: int,
	status_text: String
) -> void:
	var systems: Array[Dictionary] = _get_dict_array(stage, "_systems")
	var sys_name: String = "?"
	var owner_name: String = "?"
	if sys_idx >= 0 and sys_idx < systems.size():
		sys_name = str(systems[sys_idx].get("name", "?"))
		owner_name = str(systems[sys_idx].get("owner", "?"))
	var tier: int = _get_int(stage, "_zoom_tier", int(cfg["tier_system"]))
	var view_name: String = "system"
	if tier == int(cfg["tier_planet"]):
		view_name = "planet"
	elif tier == int(cfg["tier_galaxy"]):
		view_name = "galaxy"
	var cargo: int = _get_int(stage, "_spice_cargo", 0)
	var cargo_cap: int = _get_int(stage, "_spice_cargo_cap", 12)
	var active_m: Dictionary = _get_dict(stage, "_active_mission")
	var mission_str: String = "none"
	if not active_m.is_empty():
		var m_type: String = str(active_m.get("type", "?"))
		var m_prog: int = int(active_m.get("progress", 0))
		var m_targ: int = int(active_m.get("target", 1))
		var m_giver: String = str(active_m.get("giver", "")).strip_edges()
		if m_giver.is_empty():
			mission_str = "%s(%d/%d)" % [m_type, m_prog, m_targ]
		else:
			mission_str = "%s(%d/%d->%s)" % [m_type, m_prog, m_targ, m_giver]
	var goal_str: String = str(bot.get("chosen_goal", ""))
	if goal_str.is_empty():
		goal_str = "-"
	var commit_str: String = _format_commitment_tag(bot)
	if not commit_str.is_empty():
		goal_str = "%s[%s]" % [goal_str, commit_str]
	var wait_str: String = str(bot.get("wait_reason", ""))
	if wait_str.is_empty():
		wait_str = "-"
	var clean_status: String = status_text.replace("\n", " ").strip_edges()
	print(
		"TRACE t=%.2fm sys=%d(%s) owner=\"%s\" view=%s money=%d cargo=%d/%d mission=%s goal=%s wait=%s status=\"%s\"" % [
			cur_min,
			sys_idx,
			sys_name,
			owner_name,
			view_name,
			money,
			cargo,
			cargo_cap,
			mission_str,
			goal_str,
			wait_str,
			clean_status,
		]
	)


func _has_prop(obj: Object, prop: String) -> bool:
	if obj == null:
		return false
	return prop in obj


func _get_int(obj: Object, prop: String, fallback: int) -> int:
	if not _has_prop(obj, prop):
		return fallback
	var v: Variant = obj.get(prop)
	if v is int:
		return int(v)
	if v is float and is_finite(float(v)):
		return int(float(v))
	return fallback


func _get_float(obj: Object, prop: String, fallback: float) -> float:
	if not _has_prop(obj, prop):
		return fallback
	var v: Variant = obj.get(prop)
	if v is float and is_finite(float(v)):
		return float(v)
	if v is int:
		return float(int(v))
	return fallback


func _get_bool(obj: Object, prop: String, fallback: bool) -> bool:
	if not _has_prop(obj, prop):
		return fallback
	var v: Variant = obj.get(prop)
	if v is bool:
		return bool(v)
	return fallback


func _get_str(obj: Object, prop: String, fallback: String) -> String:
	if not _has_prop(obj, prop):
		return fallback
	var v: Variant = obj.get(prop)
	return str(v) if v != null else fallback


func _get_vec3(obj: Object, prop: String, fallback: Vector3) -> Vector3:
	if not _has_prop(obj, prop):
		return fallback
	var v: Variant = obj.get(prop)
	if v is Vector3:
		return v as Vector3
	return fallback


func _get_dict(obj: Object, prop: String) -> Dictionary:
	if not _has_prop(obj, prop):
		return {}
	var v: Variant = obj.get(prop)
	return (v as Dictionary) if v is Dictionary else {}


func _get_dict_size(obj: Object, prop: String) -> int:
	return _get_dict(obj, prop).size()


func _get_array_size(obj: Object, prop: String) -> int:
	if not _has_prop(obj, prop):
		return 0
	var v: Variant = obj.get(prop)
	return (v as Array).size() if v is Array else 0


func _get_dict_array(obj: Object, prop: String) -> Array[Dictionary]:
	if not _has_prop(obj, prop):
		return []
	return _dict_array_from_variant(obj.get(prop))


func _dict_array_from_variant(v: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if v is Array:
		for item_v: Variant in (v as Array):
			if item_v is Dictionary:
				out.append(item_v as Dictionary)
	return out


func _dict_from_variant(v: Variant) -> Dictionary:
	return (v as Dictionary) if v is Dictionary else {}


# ------------------------------------------------------------------------------
# REPORTING
# ------------------------------------------------------------------------------
func _fmt_min(val: float) -> String:
	if val < 0.0:
		return "-"
	return "%.2fm" % val


func _fmt_rank_minutes(rank_mins: Dictionary) -> String:
	var parts: Array[String] = []
	for r: int in TRACKED_RANKS:
		if rank_mins.has(r):
			parts.append("R%d=%.2fm" % [r, float(rank_mins[r])])
		else:
			parts.append("R%d=-" % r)
	return " ".join(parts)


func _fmt_song_notes(events: Array) -> String:
	if events.is_empty():
		return "-"
	var parts: Array[String] = []
	for ev_v: Variant in events:
		if ev_v is Dictionary:
			var ev: Dictionary = ev_v as Dictionary
			parts.append("%s#%d@%.2fm" % [str(ev["id"]), int(ev["note"]), float(ev["min"])])
	return ",".join(parts)


func _fmt_missions(m_counts: Dictionary) -> String:
	if m_counts.is_empty():
		return "-"
	var parts: Array[String] = []
	for k_v: Variant in m_counts.keys():
		parts.append("%s:%d" % [str(k_v), int(m_counts[k_v])])
	return ",".join(parts)


func _fmt_money_samples(samples: Dictionary) -> String:
	var parts: Array[String] = []
	for m: int in MONEY_SAMPLE_MINUTES:
		if samples.has(m):
			parts.append("%dm:%d" % [m, int(samples[m])])
		else:
			parts.append("%dm:-" % m)
	return " ".join(parts)


func _fmt_avg(sum_val: float, hit_count: int, total_runs: int, suffix: String = "m") -> String:
	if hit_count <= 0:
		return "-"
	var avg_txt: String = ("%.2f%s" if suffix == "m" else "%.1f%s") % [sum_val / float(hit_count), suffix]
	if hit_count < total_runs:
		return "%s(%d/%d)" % [avg_txt, hit_count, total_runs]
	return avg_txt


func _print_run_result(res: Dictionary) -> void:
	var status: String = "DONE"
	if bool(res["stuck"]):
		status = "STUCK"
	elif not bool(res["reached_core"]):
		status = "TIMEOUT(R%d)" % int(res["end_rank"])

	var song_txt: String = ""
	if bool(res["has_song_api"]):
		song_txt = " | notes(%d)=[%s]" % [int(res["end_notes"]), _fmt_song_notes(res["song_note_events"] as Array)]

	print(
		"Run %d [seed=%d style=%s] %s finish=%.2fm | ranks=[%s]%s | first(col=%s ally=%s terra=%s) | sys=%d col=%d ally=%d kills=%d losses=%d min_hull=%d%% missions=[%s]" % [
			int(res["run"]),
			int(res["seed"]),
			str(res["style"]),
			status,
			float(res["elapsed_min"]),
			_fmt_rank_minutes(res["rank_minutes"] as Dictionary),
			song_txt,
			_fmt_min(float(res["first_colony_min"])),
			_fmt_min(float(res["first_ally_min"])),
			_fmt_min(float(res["first_terra_min"])),
			int(res["systems_visited"]),
			int(res["colonies"]),
			int(res["allies"]),
			int(res["enemies_defeated"]),
			int(res["ship_losses"]),
			int(100.0 * float(res["min_hull"])),
			_fmt_missions(res["missions_by_type"] as Dictionary),
		]
	)
	print(
		"  inc(sale=%d scan=%d enemies=%d mission=%d super=%d other=%d) | spend(col=%d terra=%d weap=%d dip=%d travel=%d other=%d) | xp(sale=%d scan=%d enemies=%d mission=%d terra=%d col=%d dip=%d exp=%d travel=%d other=%d)" % [
			int(res["inc_sale"]),
			int(res["inc_scan"]),
			int(res["inc_enemies"]),
			int(res["inc_mission"]),
			int(res["inc_superpower"]),
			int(res["inc_other"]),
			int(res["spend_colony"]),
			int(res["spend_terra"]),
			int(res["spend_weapons"]),
			int(res["spend_diplo"]),
			int(res["spend_travel"]),
			int(res["spend_other"]),
			int(res["xp_sale"]),
			int(res["xp_scan"]),
			int(res["xp_enemies"]),
			int(res["xp_mission"]),
			int(res["xp_terra"]),
			int(res["xp_colony"]),
			int(res["xp_diplo"]),
			int(res["xp_explore"]),
			int(res["xp_travel"]),
			int(res["xp_other"]),
		]
	)
	print(
		"  time(fight=%.0f%% fly=%.0f%% wait_money=%.0f%% cmd=%.0f%%) | money=[%s] | core(start=%s len=%.2fm attempts=%d) | end(money=%d xp=%d rank=%d)" % [
			float(res["share_fighting"]) * 100.0,
			float(res["share_flying"]) * 100.0,
			float(res["share_wait_money"]) * 100.0,
			float(res["share_commands"]) * 100.0,
			_fmt_money_samples(res["money_at_min"] as Dictionary),
			_fmt_min(float(res["core_fight_start_min"])),
			float(res["core_fight_min"]),
			int(res["core_attempts"]),
			int(res["end_money"]),
			int(res["end_xp"]),
			int(res["end_rank"]),
		]
	)


func _print_averages(results: Array[Dictionary]) -> void:
	var count: int = results.size()
	if count == 0:
		return

	var finished_n: int = 0
	var stuck_n: int = 0
	var sum_elapsed: float = 0.0
	var sum_finish: float = 0.0
	var rank_sums: Dictionary = {}
	var rank_counts: Dictionary = {}
	for r: int in TRACKED_RANKS:
		rank_sums[r] = 0.0
		rank_counts[r] = 0

	var first_col_sum: float = 0.0
	var first_col_n: int = 0
	var first_ally_sum: float = 0.0
	var first_ally_n: int = 0
	var first_terra_sum: float = 0.0
	var first_terra_n: int = 0

	var core_start_sum: float = 0.0
	var core_start_n: int = 0
	var core_len_sum: float = 0.0
	var core_att_sum: float = 0.0

	var sum_sys: float = 0.0
	var sum_col: float = 0.0
	var sum_ally: float = 0.0
	var sum_kills: float = 0.0
	var sum_losses: float = 0.0
	var sum_fight: float = 0.0
	var sum_fly: float = 0.0
	var sum_wait: float = 0.0
	var sum_cmd: float = 0.0
	var sum_notes: float = 0.0
	var any_song_api: bool = false

	var money_sums: Dictionary = {}
	var money_counts: Dictionary = {}
	for m: int in MONEY_SAMPLE_MINUTES:
		money_sums[m] = 0.0
		money_counts[m] = 0

	var sum_inc_sale: float = 0.0
	var sum_inc_scan: float = 0.0
	var sum_inc_en: float = 0.0
	var sum_inc_mis: float = 0.0
	var sum_inc_sup: float = 0.0
	var sum_sp_col: float = 0.0
	var sum_sp_ter: float = 0.0
	var sum_sp_wpn: float = 0.0
	var sum_sp_dip: float = 0.0
	var sum_sp_trv: float = 0.0

	for res: Dictionary in results:
		if bool(res["reached_core"]):
			finished_n += 1
			sum_finish += float(res["elapsed_min"])
		if bool(res["stuck"]):
			stuck_n += 1
		sum_elapsed += float(res["elapsed_min"])
		if bool(res["has_song_api"]):
			any_song_api = true
			sum_notes += float(maxi(0, int(res["end_notes"])))

		var rmins: Dictionary = res["rank_minutes"] as Dictionary
		for r: int in TRACKED_RANKS:
			if rmins.has(r):
				rank_sums[r] = float(rank_sums[r]) + float(rmins[r])
				rank_counts[r] = int(rank_counts[r]) + 1

		if float(res["first_colony_min"]) >= 0.0:
			first_col_sum += float(res["first_colony_min"])
			first_col_n += 1
		if float(res["first_ally_min"]) >= 0.0:
			first_ally_sum += float(res["first_ally_min"])
			first_ally_n += 1
		if float(res["first_terra_min"]) >= 0.0:
			first_terra_sum += float(res["first_terra_min"])
			first_terra_n += 1
		if float(res["core_fight_start_min"]) >= 0.0:
			core_start_sum += float(res["core_fight_start_min"])
			core_start_n += 1
		core_len_sum += float(res["core_fight_min"])
		core_att_sum += float(int(res["core_attempts"]))

		sum_sys += float(int(res["systems_visited"]))
		sum_col += float(int(res["colonies"]))
		sum_ally += float(int(res["allies"]))
		sum_kills += float(int(res["enemies_defeated"]))
		sum_losses += float(int(res["ship_losses"]))
		sum_fight += float(res["share_fighting"])
		sum_fly += float(res["share_flying"])
		sum_wait += float(res["share_wait_money"])
		sum_cmd += float(res["share_commands"])

		sum_inc_sale += float(int(res["inc_sale"]))
		sum_inc_scan += float(int(res["inc_scan"]))
		sum_inc_en += float(int(res["inc_enemies"]))
		sum_inc_mis += float(int(res["inc_mission"]))
		sum_inc_sup += float(int(res["inc_superpower"]))
		sum_sp_col += float(int(res["spend_colony"]))
		sum_sp_ter += float(int(res["spend_terra"]))
		sum_sp_wpn += float(int(res["spend_weapons"]))
		sum_sp_dip += float(int(res["spend_diplo"]))
		sum_sp_trv += float(int(res["spend_travel"]))

		var ms: Dictionary = res["money_at_min"] as Dictionary
		for m: int in MONEY_SAMPLE_MINUTES:
			if ms.has(m):
				money_sums[m] = float(money_sums[m]) + float(ms[m])
				money_counts[m] = int(money_counts[m]) + 1

	var fcount: float = float(count)
	var rank_parts: Array[String] = []
	for r: int in TRACKED_RANKS:
		rank_parts.append("R%d=%s" % [r, _fmt_avg(float(rank_sums[r]), int(rank_counts[r]), count, "m")])
	var money_parts: Array[String] = []
	for m: int in MONEY_SAMPLE_MINUTES:
		money_parts.append("%dm:%s" % [m, _fmt_avg(float(money_sums[m]), int(money_counts[m]), count, "")])
	var notes_avg_txt: String = (" notes=%.1f" % (sum_notes / fcount)) if any_song_api else ""

	print(
		"AVG (%d/%d finished, %d stuck, elapsed=%.2fm, finish=%s) | ranks=[%s]%s | first(col=%s ally=%s terra=%s) | sys=%.1f col=%.1f ally=%.1f kills=%.1f losses=%.1f" % [
			finished_n,
			count,
			stuck_n,
			sum_elapsed / fcount,
			_fmt_avg(sum_finish, finished_n, count, "m"),
			" ".join(rank_parts),
			notes_avg_txt,
			_fmt_avg(first_col_sum, first_col_n, count, "m"),
			_fmt_avg(first_ally_sum, first_ally_n, count, "m"),
			_fmt_avg(first_terra_sum, first_terra_n, count, "m"),
			sum_sys / fcount,
			sum_col / fcount,
			sum_ally / fcount,
			sum_kills / fcount,
			sum_losses / fcount,
		]
	)
	print(
		"  AVG inc(sale=%.0f scan=%.0f enemies=%.0f mission=%.0f super=%.0f) | spend(col=%.0f terra=%.0f weap=%.0f dip=%.0f travel=%.0f)" % [
			sum_inc_sale / fcount,
			sum_inc_scan / fcount,
			sum_inc_en / fcount,
			sum_inc_mis / fcount,
			sum_inc_sup / fcount,
			sum_sp_col / fcount,
			sum_sp_ter / fcount,
			sum_sp_wpn / fcount,
			sum_sp_dip / fcount,
			sum_sp_trv / fcount,
		]
	)
	print(
		"  AVG time(fight=%.0f%% fly=%.0f%% wait_money=%.0f%% cmd=%.0f%%) | money=[%s] | core(start=%s len=%.2fm attempts=%.1f)" % [
			(sum_fight / fcount) * 100.0,
			(sum_fly / fcount) * 100.0,
			(sum_wait / fcount) * 100.0,
			(sum_cmd / fcount) * 100.0,
			" ".join(money_parts),
			_fmt_avg(core_start_sum, core_start_n, count, "m"),
			core_len_sum / fcount,
			core_att_sum / fcount,
		]
	)
