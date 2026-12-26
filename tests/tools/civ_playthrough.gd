extends SceneTree

## Headless playthrough bot that drives src/stages/civ/civ_stage.gd like an
## average player on a phone and reports pacing metrics.
##
## Run with:
##   godot --headless --path . -s tests/tools/civ_playthrough.gd -- --runs=1 --skill=0.6 --style=military --max-min=60 --seed=3
## Optional:
##   --money=N   Override starting sporebucks (default: GameState start + tribal completion bonus = 6000)

const STAGE_PATH: String = "res://src/stages/civ/civ_stage.gd"
const RULES_PATH: String = "res://src/stages/civ/civ_rules.gd"
const DIPLOMACY_PATH: String = "res://src/stages/civ/civ_diplomacy.gd"
const PLANNER_PATH: String = "res://src/stages/civ/civ_city_planner.gd"

const FIXED_DT: float = 1.0 / 30.0
const YIELD_EVERY_STEPS: int = 300
const DEFAULT_RUNS: int = 1
const DEFAULT_SKILL: float = 0.6
const DEFAULT_STYLE: String = "military"
const DEFAULT_MAX_MIN: float = 60.0
const DEFAULT_BASE_SEED: int = 3
# From src/stages/tribal/tribal_stage.gd _finish_tribal_stage(): GameState.add_sporebucks(2500)
# on top of GameState.reset_new_game()'s sporebucks = 3500 (total = 6000).
const TRIBAL_COMPLETION_BONUS: int = 2500

const WASTED_DECISION_CHANCE: float = 0.10
const STUCK_TIMEOUT_SEC: float = 6.0 * 60.0
const THREAT_HP_RATIO: float = 0.40
const HAPPY_PARK_THRESHOLD: float = 0.60
const NEARLY_WON_HP_RATIO: float = 0.45
const NEARLY_WON_PROGRESS: float = 55.0
const TARGET_BUILDINGS_CAPITAL: int = 6
const TARGET_BUILDINGS_CITY: int = 5
const INCOME_SAMPLE_MINUTES: Array[int] = [1, 3, 5, 10, 15]
const MAX_WON_SLOTS: int = 6

const FALLBACK_SUPERWEAPON_UNLOCK_CITIES: int = 3
const FALLBACK_DOMAIN_COSTS: Dictionary = {"land": 450, "sea": 550, "air": 750}
const FALLBACK_POWER_COSTS: Dictionary = {"military": 1800, "economic": 3200, "religious": 2400}
const FALLBACK_BUILDING_COSTS: Dictionary = {
	"house": 350,
	"factory": 550,
	"entertainment": 450,
	"turret": 400,
}
const FALLBACK_GIFT_COST: int = 300
const FALLBACK_SLOT_COUNT: int = 8

# Diplomacy thresholds mirrored from src/stages/civ/civ_diplomacy.gd
const TRADE_MIN_RELATION: float = 10.0
const ALLIANCE_MIN_RELATION: float = 55.0
const SURRENDER_MIN_CITIES: int = 3
const SURRENDER_MIN_RELATION: float = 75.0
const SURRENDER_MAX_HP: float = 60.0
const SURRENDER_MIN_PROGRESS: float = 65.0

const VALID_STYLES: Array[String] = ["military", "economic", "religious", "mixed", "diplomat"]
const APPROACH_IDS: Array[String] = ["military", "economic", "religious"]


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
	var money_override: int = int(opts["money"])

	var game_state: Node = root.get_node_or_null("GameState")
	if game_state == null:
		printerr("civ_playthrough: Missing GameState autoload.")
		quit(1)
		return

	var stage_script: Script = load(STAGE_PATH) as Script
	if stage_script == null:
		printerr("civ_playthrough: Could not load %s" % STAGE_PATH)
		quit(1)
		return

	var rules_script: Script = null
	if ResourceLoader.exists(RULES_PATH):
		rules_script = load(RULES_PATH) as Script
	var diplo_script: Script = null
	if ResourceLoader.exists(DIPLOMACY_PATH):
		diplo_script = load(DIPLOMACY_PATH) as Script
	var planner_script: Script = null
	if ResourceLoader.exists(PLANNER_PATH):
		planner_script = load(PLANNER_PATH) as Script

	var swm: Node = root.get_node_or_null("SharedWorldManager")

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

	print("=== Civ Playthrough Bot ===")
	print("runs=%d skill=%.2f style=%s max_min=%.1f dt=%.4f money=%s rules=%s" % [
		runs,
		skill,
		style,
		max_min,
		FIXED_DT,
		str(money_override) if money_override >= 0 else "default",
		"present" if rules_script != null else "missing",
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
			money_override,
			game_state,
			swm,
			stage_script,
			rules_script,
			diplo_script,
			planner_script
		)
		results.append(res)
		_print_run_result(res)

	_print_averages(results)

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
	var money_override: int = -1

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
				money_override = maxi(0, v.to_int())

	return {
		"runs": runs,
		"skill": skill,
		"style": style,
		"max_min": max_min,
		"seed": base_seed,
		"money": money_override,
	}


func _execute_run(
	run_num: int,
	run_seed: int,
	skill: float,
	style: String,
	max_min: float,
	money_override: int,
	game_state: Node,
	swm: Node,
	stage_script: Script,
	rules_script: Script,
	diplo_script: Script,
	planner_script: Script
) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = run_seed

	game_state.call("reset_new_game")
	if _has_prop(game_state, "online_enabled"):
		game_state.set("online_enabled", false)
	if swm != null and _has_prop(swm, "is_online"):
		swm.set("is_online", false)
	if money_override >= 0:
		game_state.set("sporebucks", money_override)
	else:
		if game_state.has_method("add_sporebucks"):
			game_state.call("add_sporebucks", TRIBAL_COMPLETION_BONUS)
		else:
			game_state.set("sporebucks", _get_int(game_state, "sporebucks", 3500) + TRIBAL_COMPLETION_BONUS)

	var noop_stage: Callable = func(_stage: int, _params: Dictionary) -> void:
		pass
	var noop_cutscene: Callable = func(_cutscene_id: String, _next_stage: int) -> void:
		pass
	game_state.set("stage_router", noop_stage)
	game_state.set("story_cutscene_router", noop_cutscene)

	var stage: Node3D = stage_script.new() as Node3D
	root.add_child(stage)
	stage.set_process(false)

	var stage_consts: Dictionary = stage_script.get_script_constant_map()
	var diplo_consts: Dictionary = diplo_script.get_script_constant_map() if diplo_script != null else {}
	var planner_consts: Dictionary = planner_script.get_script_constant_map() if planner_script != null else {}

	var cfg: Dictionary = {
		"unlock_cities": _const_int(stage_consts, "SUPERWEAPON_UNLOCK_CITIES", FALLBACK_SUPERWEAPON_UNLOCK_CITIES),
		"domain_costs": _read_int_dict(stage_consts, "DOMAIN_COSTS", FALLBACK_DOMAIN_COSTS),
		"power_costs": _read_int_dict(stage_consts, "POWER_COSTS", FALLBACK_POWER_COSTS),
		"building_costs": _read_int_dict(planner_consts, "BUILDING_COSTS", FALLBACK_BUILDING_COSTS),
		"gift_cost": _const_int(diplo_consts, "GIFT_COST", FALLBACK_GIFT_COST),
		"slot_count": _const_int(planner_consts, "SLOT_COUNT", FALLBACK_SLOT_COUNT),
		"launch_cost": _get_launch_cost(rules_script),
	}
	var domains_sorted: Array[String] = _sort_domains_by_cost(cfg["domain_costs"] as Dictionary)
	cfg["domains_sorted"] = domains_sorted

	var max_steps: int = int(ceil(max_min * 60.0 / FIXED_DT))
	var cmd_interval: float = 2.5 + (1.0 - skill) * 2.5
	var decision_timer: float = 0.0

	var elapsed_sec: float = 0.0
	var reached_complete: bool = false
	var stuck: bool = false

	# Bot runtime tracking state (mutable dictionary passed to helper functions).
	var bot: Dictionary = {
		"target_city": -1,
		"target_vent": -1,
		"wait_reason": "",
		"councils_held": 0,
		"units_launched": 0,
		"spend_units": 0,
		"spend_buildings": 0,
		"spend_gifts": 0,
		"spend_powers": 0,
		"spend_councils": 0,
		"spend_other": 0,
		"total_income": 0,
		"pending_win_mode": {},
	}

	var won_times: Array[float] = []
	var won_modes: Array[String] = []
	var won_names: Array[String] = []
	var lost_times: Array[float] = []
	var lost_names: Array[String] = []

	var prev_city_owners: Array[String] = _snapshot_city_owners(stage)
	var prev_scores: Array[int] = _snapshot_scores(stage)
	var prev_vent_owners: Array[String] = _snapshot_vent_owners(stage)

	var known_rival_ids: Dictionary = {}
	var known_player_veh_t: Dictionary = {}
	var raids_launched: int = 0
	var units_lost: int = 0

	var income_at_min: Dictionary = {}
	var time_wait_money: float = 0.0
	var time_wait_units: float = 0.0

	var last_progress_sec: float = 0.0
	var baseline_sig: Dictionary = _snapshot_progress_sig(stage, int(bot["councils_held"]))

	for step: int in range(max_steps):
		if not is_instance_valid(stage):
			break

		if _is_stage_finished(stage):
			reached_complete = true
			break

		var cur_min: float = elapsed_sec / 60.0

		# Periodic player command decision.
		decision_timer -= FIXED_DT
		if decision_timer <= 0.0:
			decision_timer = cmd_interval
			if rng.randf() >= WASTED_DECISION_CHANCE:
				_decide_command(stage, game_state, rules_script, rng, style, cfg, bot)

		# Record any synchronous city captures caused by a command (e.g. surrender, superweapon).
		var post_cmd_owners: Array[String] = _snapshot_city_owners(stage)
		var post_cmd_scores: Array[int] = _snapshot_scores(stage)
		_record_city_transitions(
			stage,
			prev_city_owners,
			post_cmd_owners,
			prev_scores,
			post_cmd_scores,
			cur_min,
			bot["pending_win_mode"] as Dictionary,
			won_times,
			won_modes,
			won_names,
			lost_times,
			lost_names
		)
		prev_city_owners = post_cmd_owners
		prev_scores = post_cmd_scores
		(bot["pending_win_mode"] as Dictionary).clear()

		# Stop immediately if _finish_civ_stage() accepted the launch (avoids SaveManager call at end of cutscene).
		if _is_stage_finished(stage):
			reached_complete = true
			break

		var pre_proc_sb: int = _get_int(game_state, "sporebucks", 0)
		stage.call("_process", FIXED_DT)
		var post_proc_sb: int = _get_int(game_state, "sporebucks", 0)
		elapsed_sec += FIXED_DT
		cur_min = elapsed_sec / 60.0

		if post_proc_sb > pre_proc_sb:
			bot["total_income"] = int(bot["total_income"]) + (post_proc_sb - pre_proc_sb)
		elif post_proc_sb < pre_proc_sb:
			bot["spend_other"] = int(bot["spend_other"]) + (pre_proc_sb - post_proc_sb)

		# Track city captures / losses during simulation step.
		var cur_owners: Array[String] = _snapshot_city_owners(stage)
		var cur_scores: Array[int] = _snapshot_scores(stage)
		_record_city_transitions(
			stage,
			prev_city_owners,
			cur_owners,
			prev_scores,
			cur_scores,
			cur_min,
			{},
			won_times,
			won_modes,
			won_names,
			lost_times,
			lost_names
		)
		prev_city_owners = cur_owners
		prev_scores = cur_scores

		# Track newly spawned rival raids and any player vehicles vanishing early.
		var veh_scan: Dictionary = _scan_vehicles(stage, known_rival_ids, known_player_veh_t)
		raids_launched += int(veh_scan["new_raids"])
		units_lost += int(veh_scan["lost_player"])
		var has_player_in_flight: bool = bool(veh_scan["player_in_flight"])

		# Sample income per second at target minutes.
		var inc_now: float = _get_float(stage, "_last_income_per_sec", 0.0)
		for sample_m: int in INCOME_SAMPLE_MINUTES:
			if not income_at_min.has(sample_m) and cur_min >= float(sample_m):
				income_at_min[sample_m] = inc_now

		# Time shares: waiting for money vs waiting for units under way.
		if not _is_stage_finished(stage):
			if str(bot["wait_reason"]) == "money":
				time_wait_money += FIXED_DT
			elif has_player_in_flight:
				time_wait_units += FIXED_DT

		if _is_stage_finished(stage):
			reached_complete = true
			break

		# Progress / stuck check (6 game minutes without player-caused change).
		var cur_sig: Dictionary = _snapshot_progress_sig(stage, int(bot["councils_held"]))
		var cur_vent_owners: Array[String] = _snapshot_vent_owners(stage)
		if _has_progress(baseline_sig, cur_sig, prev_vent_owners, cur_vent_owners):
			last_progress_sec = elapsed_sec
			baseline_sig = cur_sig
			prev_vent_owners = cur_vent_owners
		elif elapsed_sec - last_progress_sec >= STUCK_TIMEOUT_SEC:
			var owned_now: int = _count_owner(cur_owners, "player")
			var goal_txt: String = _call_next_goal(stage)
			print("STUCK [run=%d t=%.2fm money=%d income=%.1f/s cities=%d/%d goal=\"%s\"]" % [
				run_num,
				cur_min,
				post_proc_sb,
				inc_now,
				owned_now,
				cur_owners.size(),
				goal_txt,
			])
			stuck = true
			break

		if step > 0 and step % YIELD_EVERY_STEPS == 0:
			await process_frame

	var end_cities_owned: int = _count_player_cities(stage) if is_instance_valid(stage) else 0
	var end_cities_total: int = _get_array_size(stage, "_cities") if is_instance_valid(stage) else 0
	var end_vents_owned: int = _count_player_vents(stage) if is_instance_valid(stage) else 0
	var end_vents_total: int = _get_array_size(stage, "_geysers") if is_instance_valid(stage) else 0
	var end_money: int = _get_int(game_state, "sporebucks", 0)

	if is_instance_valid(stage):
		stage.queue_free()
	await process_frame

	var denom_sec: float = maxf(0.0001, elapsed_sec)
	return {
		"run": run_num,
		"seed": run_seed,
		"style": style,
		"elapsed_min": elapsed_sec / 60.0,
		"reached_complete": reached_complete,
		"stuck": stuck,
		"cities_owned": end_cities_owned,
		"cities_total": end_cities_total,
		"vents_owned": end_vents_owned,
		"vents_total": end_vents_total,
		"councils_held": int(bot["councils_held"]),
		"won_times": won_times,
		"won_modes": won_modes,
		"won_names": won_names,
		"lost_times": lost_times,
		"lost_names": lost_names,
		"total_income": int(bot["total_income"]),
		"spend_units": int(bot["spend_units"]),
		"spend_buildings": int(bot["spend_buildings"]),
		"spend_gifts": int(bot["spend_gifts"]),
		"spend_powers": int(bot["spend_powers"]),
		"spend_councils": int(bot["spend_councils"]),
		"spend_other": int(bot["spend_other"]),
		"end_money": end_money,
		"units_launched": int(bot["units_launched"]),
		"units_lost": units_lost,
		"raids_launched": raids_launched,
		"income_at_min": income_at_min,
		"share_wait_money": time_wait_money / denom_sec,
		"share_wait_units": time_wait_units / denom_sec,
	}


func _decide_command(
	stage: Node3D,
	game_state: Node,
	rules_script: Script,
	rng: RandomNumberGenerator,
	style: String,
	cfg: Dictionary,
	bot: Dictionary
) -> void:
	bot["wait_reason"] = ""
	var money: int = _get_int(game_state, "sporebucks", 0)
	var cities: Array[Dictionary] = _get_dict_array(stage, "_cities")
	if cities.is_empty():
		return
	var owned_cities: int = _count_owner_dicts(cities, "player")
	var total_cities: int = cities.size()
	var launch_cost: int = int(cfg["launch_cost"])
	var unlock_cities: int = int(cfg["unlock_cities"])
	var domain_costs: Dictionary = cfg["domain_costs"] as Dictionary
	var power_costs: Dictionary = cfg["power_costs"] as Dictionary
	var bld_costs: Dictionary = cfg["building_costs"] as Dictionary
	var gift_cost: int = int(cfg["gift_cost"])
	var slot_count: int = int(cfg["slot_count"])
	var domains_sorted: Array[String] = cfg["domains_sorted"] as Array[String]
	var min_unit_cost: int = _min_dict_int(domain_costs, 450)

	# 0. All cities belong to the player: save up for LAUNCH_COST (if any), then launch.
	if owned_cities >= total_cities:
		if _close_any_modal(stage):
			return
		if launch_cost > 0 and money < launch_cost:
			bot["wait_reason"] = "money"
			return
		if stage.has_method("_finish_civ_stage"):
			var pre_fin_sb: int = _get_int(game_state, "sporebucks", 0)
			stage.call("_finish_civ_stage")
			var post_fin_sb: int = _get_int(game_state, "sporebucks", 0)
			if post_fin_sb < pre_fin_sb:
				bot["spend_other"] = int(bot["spend_other"]) + (pre_fin_sb - post_fin_sb)
			elif post_fin_sb > pre_fin_sb:
				bot["total_income"] = int(bot["total_income"]) + (post_fin_sb - pre_fin_sb)
		return

	# 1. Optional coming API: hold a due council as soon as affordable; save for it before anything else.
	if _has_council_api(stage) and _call_council_due(stage):
		var held_now: int = _get_councils_held_count(stage, int(bot["councils_held"]))
		var c_cost: int = _get_council_cost(rules_script, held_now)
		var park_plan: Dictionary = _find_council_park_plan(stage, cities, rules_script, held_now)
		if not park_plan.is_empty():
			if money >= maxi(0, int(bld_costs.get("entertainment", 450))):
				_step_place_building(stage, game_state, bot, int(park_plan["city_idx"]), int(park_plan["slot_idx"]), "entertainment")
			else:
				bot["wait_reason"] = "money"
			return
		if money < c_cost:
			if _close_any_modal(stage):
				return
			bot["wait_reason"] = "money"
			return
		if _close_any_modal(stage):
			return
		var options: Array[String] = _call_council_options(stage)
		if not options.is_empty():
			var choice: String = _pick_council_option(options, style, rng)
			var pre_c_sb: int = _get_int(game_state, "sporebucks", 0)
			var ok_c: bool = _call_hold_council(stage, choice)
			var post_c_sb: int = _get_int(game_state, "sporebucks", 0)
			_account_money(bot, pre_c_sb, post_c_sb, "spend_councils")
			if ok_c:
				bot["councils_held"] = int(bot["councils_held"]) + 1
		return

	# 2. Answer threats: any player city below 40% HP gets a turret when a slot is free.
	var threat_plan: Dictionary = _find_threat_turret_plan(cities, slot_count)
	if not threat_plan.is_empty():
		var t_cost: int = maxi(0, int(bld_costs.get("turret", 400)))
		if money >= t_cost:
			_step_place_building(stage, game_state, bot, int(threat_plan["city_idx"]), int(threat_plan["slot_idx"]), "turret")
		else:
			if _close_any_modal(stage):
				return
			bot["wait_reason"] = "money"
		return

	# Determine current focus target city (ONE city at a time, nearest reachable first).
	var city_target: Dictionary = _ensure_target_city(stage, cities, domains_sorted, domain_costs, bot)
	var target_ci: int = int(city_target.get("idx", -1))
	var target_nearly_won: bool = false
	var target_unit_cost: int = min_unit_cost
	if target_ci >= 0 and target_ci < cities.size():
		target_nearly_won = _is_city_nearly_won(cities[target_ci], style)
		target_unit_cost = int(city_target.get("cost", min_unit_cost))

	# 3. Neutral vents in reach early (cheapest reachable domain, one vent at a time).
	var vent_target: Dictionary = _find_neutral_vent_target(stage, domains_sorted, domain_costs, bot)
	if not vent_target.is_empty():
		var v_idx: int = int(vent_target["idx"])
		var v_dom: String = str(vent_target["domain"])
		var v_cost: int = int(vent_target["cost"])
		if money >= v_cost:
			if _close_any_modal(stage):
				return
			var v_kind: String = _pick_vent_approach(style)
			_step_launch_unit(stage, game_state, bot, "geyser", v_idx, v_dom, v_kind)
			return
		else:
			# Save for the neutral vent unit before spending on non-essential buildings.
			if _close_any_modal(stage):
				return
			bot["wait_reason"] = "money"
			return

	# 4. Payback buildings (factory next to house, park when happy < 0.6, turrets when at war)
	# until each own city has 5-6 buildings; never spend below next unit cost when target is nearly won.
	var at_war: bool = _is_any_rival_at_war(cities)
	var bld_plan: Dictionary = _find_payback_building_plan(cities, slot_count, at_war, bld_costs)
	if not bld_plan.is_empty():
		var b_kind: String = str(bld_plan["kind"])
		var b_cost: int = int(bld_plan["cost"])
		var reserve_ok: bool = (not target_nearly_won) or (money - b_cost >= target_unit_cost)
		if reserve_ok:
			if money >= b_cost:
				_step_place_building(stage, game_state, bot, int(bld_plan["city_idx"]), int(bld_plan["slot_idx"]), b_kind)
				return
			elif not _is_target_covered_by_units(stage, game_state, target_ci, cities, style):
				# If planner is already open for this city, close it while saving.
				if _close_any_modal(stage):
					return
				bot["wait_reason"] = "money"
				return

	# If planner modal is still open and we're moving on to diplomacy / powers / units, close it (1 cmd).
	if _is_planner_open(stage):
		_close_planner(stage)
		return

	# 5. Superpowers when unlocked, affordable, off cooldown, and useful for the style.
	var power_id: String = _pick_useful_superpower(stage, cities, owned_cities, unlock_cities, money, power_costs, style, target_ci)
	if not power_id.is_empty():
		if _close_any_modal(stage):
			return
		_step_trigger_power(stage, game_state, bot, power_id, target_ci)
		return

	# 6. Diplomat style actions (gifts, trade pacts, alliances, demand surrender).
	if style == "diplomat":
		var diplo_plan: Dictionary = _pick_diplomat_action(cities, owned_cities, money, gift_cost, target_ci)
		if not diplo_plan.is_empty():
			var d_action: String = str(diplo_plan["action"])
			if d_action == "wait_money":
				if _close_any_modal(stage):
					return
				bot["wait_reason"] = "money"
				return
			_step_diplo_action(stage, game_state, bot, int(diplo_plan["city_idx"]), d_action)
			return

	# Close diplomacy modal before launching units.
	if _is_diplo_open(stage):
		_close_diplo(stage)
		return

	# 7. Launch units against the single focused target city.
	if target_ci < 0 or target_ci >= cities.size():
		return

	var approach: String = _pick_city_approach(stage, cities[target_ci], target_ci, style)
	if _is_target_covered_by_units(stage, game_state, target_ci, cities, style):
		# Enough units are already en route to finish this city; wait for them.
		bot["wait_reason"] = "units"
		return

	var c_dom: String = str(city_target["domain"])
	var c_cost: int = int(city_target["cost"])
	if money < c_cost:
		bot["wait_reason"] = "money"
		return

	_step_launch_unit(stage, game_state, bot, "city", target_ci, c_dom, approach)


# ------------------------------------------------------------------------------
# STRATEGY HELPERS
# ------------------------------------------------------------------------------
func _pick_city_approach(stage: Node3D, city: Dictionary, ci: int, style: String) -> String:
	if style == "military":
		return "military"
	if style == "economic":
		return "economic"
	if style == "religious":
		return "religious"
	if style == "diplomat":
		# Fallback convoy when diplomatic pacts are already active or waiting for 3 cities.
		return "economic"

	# Mixed style: prefer optional _city_wants(ci) when provided by the stage.
	if stage.has_method("_city_wants"):
		var want_v: Variant = stage.call("_city_wants", ci)
		var want: String = str(want_v).strip_edges().to_lower() if want_v != null else ""
		if APPROACH_IDS.has(want):
			return want

	var max_hp: float = maxf(1.0, float(city.get("max_hp", 140.0)))
	var hp: float = clampf(float(city.get("hp", max_hp)), 0.0, max_hp)
	var trade_p: float = clampf(float(city.get("trade", 0.0)), 0.0, 100.0)
	var conv_p: float = clampf(float(city.get("convert", 0.0)), 0.0, 100.0)
	var st: String = str(city.get("diplomacy_status", "neutral"))

	# Commit to whichever win meter is already furthest along.
	if trade_p >= 40.0 and trade_p >= conv_p:
		return "economic"
	if conv_p >= 40.0 and conv_p > trade_p:
		return "religious"
	if hp <= max_hp * 0.60:
		return "military"
	if st == "war":
		return "military"
	var c_style: String = str(city.get("style", "military"))
	if APPROACH_IDS.has(c_style):
		return c_style
	return "military"


func _pick_vent_approach(style: String) -> String:
	if style == "economic" or style == "diplomat":
		return "economic"
	if style == "religious":
		return "religious"
	return "military"


func _pick_council_option(options: Array[String], style: String, rng: RandomNumberGenerator) -> String:
	if options.size() == 1:
		return options[0]
	var keywords: PackedStringArray = PackedStringArray()
	if style == "military":
		keywords = PackedStringArray(["mil", "war", "atk", "arm", "turret", "def", "strike", "weapon", "force"])
	elif style == "economic":
		keywords = PackedStringArray(["eco", "trade", "gold", "income", "factory", "tax", "market", "wealth"])
	elif style == "religious":
		keywords = PackedStringArray(["rel", "faith", "convert", "wave", "park", "happy", "spirit", "temple"])
	elif style == "diplomat":
		keywords = PackedStringArray(["dip", "gift", "ally", "peace", "trade", "happy", "relation"])
	else:
		return options[rng.randi_range(0, options.size() - 1)]

	for opt: String in options:
		var low: String = opt.to_lower()
		for kw: String in keywords:
			if low.contains(kw):
				return opt
	return options[0]


## A council wants happy cities: a park in the unhappiest city, over a factory if it is full.
func _find_council_park_plan(stage: Node3D, cities: Array[Dictionary], rules_script: Script, held: int) -> Dictionary:
	if not stage.has_method("_average_happiness") or not _rules_has_method(rules_script, "council_happiness"):
		return {}
	if float(stage.call("_average_happiness")) + 0.0001 >= float(rules_script.call("council_happiness", held)):
		return {}
	var best: Dictionary = {}
	var lowest: float = 0.995
	for ci: int in range(cities.size()):
		if str(cities[ci].get("owner", "")) != "player" or float(cities[ci].get("happiness", 1.0)) >= lowest:
			continue
		var slots: Array[String] = _read_city_slots(cities[ci])
		var free: Array[int] = _get_empty_slot_indices(slots)
		var slot: int = _best_adjacent_slot(slots, free, "house") if not free.is_empty() else slots.find("factory")
		if slot >= 0:
			lowest = float(cities[ci].get("happiness", 1.0))
			best = {"city_idx": ci, "slot_idx": slot}
	return best


func _find_threat_turret_plan(cities: Array[Dictionary], slot_count: int) -> Dictionary:
	for ci: int in range(cities.size()):
		var c: Dictionary = cities[ci]
		if str(c.get("owner", "")) != "player":
			continue
		var max_hp: float = maxf(1.0, float(c.get("max_hp", 140.0)))
		var hp: float = float(c.get("hp", max_hp))
		if hp / max_hp >= THREAT_HP_RATIO:
			continue
		var empty_slot: int = _find_first_empty_slot(c, slot_count)
		if empty_slot >= 0:
			return {"city_idx": ci, "slot_idx": empty_slot}
	return {}


func _find_payback_building_plan(
	cities: Array[Dictionary],
	slot_count: int,
	at_war: bool,
	bld_costs: Dictionary
) -> Dictionary:
	var best_score: float = -1.0
	var best_plan: Dictionary = {}

	for ci: int in range(cities.size()):
		var c: Dictionary = cities[ci]
		if str(c.get("owner", "")) != "player":
			continue
		var slots: Array[String] = _read_city_slots(c)
		var filled: int = _count_filled_slots(slots)
		var target_max: int = TARGET_BUILDINGS_CAPITAL if ci == 0 else TARGET_BUILDINGS_CITY
		if at_war and int(c.get("turrets", 0)) < 2:
			target_max = maxi(target_max, 6)
		if filled >= mini(target_max, slot_count):
			continue
		var empty_indices: Array[int] = _get_empty_slot_indices(slots)
		if empty_indices.is_empty():
			continue

		var happy: float = float(c.get("happiness", 0.65))
		var turrets: int = int(c.get("turrets", 0))

		# 1. Park when happiness < 0.6 (prefer adjacent to a house).
		if happy < HAPPY_PARK_THRESHOLD:
			var p_slot: int = _best_adjacent_slot(slots, empty_indices, "house")
			var p_cost: int = maxi(0, int(bld_costs.get("entertainment", 450)))
			var score_p: float = 90.0 + (HAPPY_PARK_THRESHOLD - happy) * 50.0
			if _slot_touches(slots, p_slot, "house"):
				score_p += 20.0
			if score_p > best_score:
				best_score = score_p
				best_plan = {"city_idx": ci, "slot_idx": p_slot, "kind": "entertainment", "cost": p_cost}

		# 2. Turret when at war (aim for at least 2 turrets per city).
		if at_war and turrets < 2:
			var tu_slot: int = empty_indices[0]
			var tu_cost: int = maxi(0, int(bld_costs.get("turret", 400)))
			var score_tu: float = 80.0 - float(turrets) * 15.0 + (10.0 if ci == 0 else 0.0)
			if score_tu > best_score:
				best_score = score_tu
				best_plan = {"city_idx": ci, "slot_idx": tu_slot, "kind": "turret", "cost": tu_cost}

		# 3. Factory next to house for maximum income payback.
		var f_adj_slot: int = _find_adjacent_slot(slots, empty_indices, "house")
		if f_adj_slot >= 0:
			var f_cost: int = maxi(0, int(bld_costs.get("factory", 550)))
			var score_f: float = 75.0 + (10.0 if ci == 0 else 0.0)
			if score_f > best_score:
				best_score = score_f
				best_plan = {"city_idx": ci, "slot_idx": f_adj_slot, "kind": "factory", "cost": f_cost}

		# 4. House next to factory (cheaper synergy income + happiness).
		var h_adj_slot: int = _find_adjacent_slot(slots, empty_indices, "factory")
		if h_adj_slot >= 0:
			var h_cost: int = maxi(0, int(bld_costs.get("house", 350)))
			var score_h: float = 68.0 + (8.0 if ci == 0 else 0.0)
			if score_h > best_score:
				best_score = score_h
				best_plan = {"city_idx": ci, "slot_idx": h_adj_slot, "kind": "house", "cost": h_cost}

		# 5. Plain factory for base income (+28 LM/s) if no synergy slot exists.
		var any_f_cost: int = maxi(0, int(bld_costs.get("factory", 550)))
		var score_any_f: float = 55.0 - float(filled) * 2.0
		if score_any_f > best_score:
			best_score = score_any_f
			best_plan = {"city_idx": ci, "slot_idx": empty_indices[0], "kind": "factory", "cost": any_f_cost}

	return best_plan


func _ensure_target_city(
	stage: Node3D,
	cities: Array[Dictionary],
	domains_sorted: Array[String],
	domain_costs: Dictionary,
	bot: Dictionary
) -> Dictionary:
	var cur_ci: int = int(bot["target_city"])
	if cur_ci >= 0 and cur_ci < cities.size() and str(cities[cur_ci].get("owner", "")) != "player":
		var cur_route: Dictionary = _find_cheapest_route(stage, "city", cur_ci, domains_sorted, domain_costs)
		if not cur_route.is_empty():
			cur_route["idx"] = cur_ci
			return cur_route

	var best_ci: int = -1
	var best_route: Dictionary = {}
	var best_len: int = 1000000000
	var best_cost: int = 1000000000

	for ci: int in range(cities.size()):
		if str(cities[ci].get("owner", "")) == "player":
			continue
		var route: Dictionary = _find_cheapest_route(stage, "city", ci, domains_sorted, domain_costs)
		if route.is_empty():
			continue
		var r_cost: int = int(route["cost"])
		var r_len: int = int(route["path_len"])
		# Nearest reachable city first; tie-break by cheaper domain cost.
		var dist_val: float = _min_dist_from_player_cities(cities, cities[ci].get("normal", Vector3.UP))
		var metric: int = int(round(dist_val * 1000.0)) + r_len
		if metric < best_len or (metric == best_len and r_cost < best_cost):
			best_len = metric
			best_cost = r_cost
			best_ci = ci
			best_route = route

	bot["target_city"] = best_ci
	if best_ci >= 0:
		best_route["idx"] = best_ci
		return best_route
	return {}


func _find_neutral_vent_target(
	stage: Node3D,
	domains_sorted: Array[String],
	domain_costs: Dictionary,
	bot: Dictionary
) -> Dictionary:
	var geysers: Array[Dictionary] = _get_dict_array(stage, "_geysers")
	if geysers.is_empty():
		return {}
	var cities: Array[Dictionary] = _get_dict_array(stage, "_cities")

	# Keep chasing the previously chosen neutral vent if it still needs units.
	var prev_vi: int = int(bot["target_vent"])
	if prev_vi >= 0 and prev_vi < geysers.size() and str(geysers[prev_vi].get("owner", "")) == "neutral":
		if not _is_geyser_covered_by_units(stage, prev_vi, geysers[prev_vi]):
			var prev_route: Dictionary = _find_cheapest_route(stage, "geyser", prev_vi, domains_sorted, domain_costs)
			if not prev_route.is_empty():
				prev_route["idx"] = prev_vi
				return prev_route

	var best_vi: int = -1
	var best_route: Dictionary = {}
	var best_cost: int = 1000000000
	var best_dist: float = INF

	for gi: int in range(geysers.size()):
		var g: Dictionary = geysers[gi]
		if str(g.get("owner", "")) != "neutral":
			continue
		if _is_geyser_covered_by_units(stage, gi, g):
			continue
		var route: Dictionary = _find_cheapest_route(stage, "geyser", gi, domains_sorted, domain_costs)
		if route.is_empty():
			continue
		var r_cost: int = int(route["cost"])
		var r_dist: float = _min_dist_from_player_cities(cities, g.get("normal", Vector3.UP))
		if r_cost < best_cost or (r_cost == best_cost and r_dist < best_dist):
			best_cost = r_cost
			best_dist = r_dist
			best_vi = gi
			best_route = route

	bot["target_vent"] = best_vi
	if best_vi >= 0:
		best_route["idx"] = best_vi
		return best_route
	return {}


func _find_cheapest_route(
	stage: Node3D,
	target_type: String,
	target_idx: int,
	domains_sorted: Array[String],
	domain_costs: Dictionary
) -> Dictionary:
	if not stage.has_method("_get_launch_plan") or not stage.has_method("_select_domain"):
		return {}
	if target_type == "geyser":
		if _has_prop(stage, "_selected_geyser_idx"):
			stage.set("_selected_geyser_idx", target_idx)
	else:
		if _has_prop(stage, "_selected_geyser_idx"):
			stage.set("_selected_geyser_idx", -1)
		if _has_prop(stage, "_selected_city_idx"):
			stage.set("_selected_city_idx", target_idx)

	for dom: String in domains_sorted:
		stage.call("_select_domain", dom)
		var plan_v: Variant = stage.call("_get_launch_plan")
		if not (plan_v is Dictionary):
			continue
		var plan: Dictionary = plan_v as Dictionary
		if str(plan.get("type", "")) != target_type or int(plan.get("idx", -1)) != target_idx:
			continue
		var path_v: Variant = plan.get("path", [])
		if path_v is Array and (path_v as Array).size() >= 2:
			return {
				"domain": dom,
				"cost": maxi(0, int(domain_costs.get(dom, 450))),
				"path_len": (path_v as Array).size(),
			}
	return {}


func _pick_useful_superpower(
	stage: Node3D,
	cities: Array[Dictionary],
	owned_cities: int,
	unlock_cities: int,
	money: int,
	power_costs: Dictionary,
	style: String,
	target_ci: int
) -> String:
	if owned_cities < unlock_cities:
		return ""
	var cd_mil: float = _get_float(stage, "_cd_orbital", 999.0)
	var cd_eco: float = _get_float(stage, "_cd_buyout", 999.0)
	var cd_rel: float = _get_float(stage, "_cd_wave", 999.0)

	var rival_count: int = 0
	var eco_useful: bool = false
	var rel_useful: bool = false
	for c: Dictionary in cities:
		if str(c.get("owner", "")) == "player":
			continue
		rival_count += 1
		if float(c.get("trade", 0.0)) < 100.0:
			eco_useful = true
		if float(c.get("convert", 0.0)) < 100.0:
			rel_useful = true

	var mil_useful: bool = false
	if target_ci >= 0 and target_ci < cities.size() and str(cities[target_ci].get("owner", "")) != "player":
		mil_useful = float(cities[target_ci].get("hp", 0.0)) > 40.0

	var order: Array[String] = []
	if style == "military":
		order = ["military"]
	elif style == "economic":
		order = ["economic"]
	elif style == "religious":
		order = ["religious"]
	elif style == "diplomat":
		order = ["economic", "religious"]
	else:
		# Mixed: favor worldwide powers when >= 2 rivals remain, else orbital strike.
		if rival_count >= 2:
			order = ["religious", "economic", "military"]
		else:
			order = ["military", "religious", "economic"]

	for pid: String in order:
		var cost: int = maxi(0, int(power_costs.get(pid, 999999)))
		if money < cost:
			continue
		if pid == "military" and cd_mil <= 0.05 and mil_useful:
			return pid
		if pid == "economic" and cd_eco <= 0.05 and eco_useful:
			return pid
		if pid == "religious" and cd_rel <= 0.05 and rel_useful:
			return pid
	return ""


func _pick_diplomat_action(
	cities: Array[Dictionary],
	owned_cities: int,
	money: int,
	gift_cost: int,
	target_ci: int
) -> Dictionary:
	# 1. Guaranteed surrender demand (avoids -28 relation penalty on rejections).
	for ci: int in range(1, cities.size()):
		var c: Dictionary = cities[ci]
		if str(c.get("owner", "")) == "player":
			continue
		if _can_demand_surrender(c, owned_cities):
			return {"city_idx": ci, "action": "surrender"}

	# 2. Free alliance upgrade (only when >= 3 cities so surrender is unlocked; below 3,
	#    staying in "trade" keeps passive +3% trade/3s ticking in civ_stage.gd).
	if owned_cities >= SURRENDER_MIN_CITIES:
		for ci: int in range(1, cities.size()):
			var c: Dictionary = cities[ci]
			if str(c.get("owner", "")) == "player":
				continue
			var st: String = str(c.get("diplomacy_status", "neutral"))
			var rel: float = float(c.get("relation", 0.0))
			if st != "war" and st != "allied" and rel >= ALLIANCE_MIN_RELATION:
				return {"city_idx": ci, "action": "alliance"}

	# 3. Free trade pact for any neutral rival with relation >= +10.
	for ci: int in range(1, cities.size()):
		var c: Dictionary = cities[ci]
		if str(c.get("owner", "")) == "player":
			continue
		var st: String = str(c.get("diplomacy_status", "neutral"))
		var rel: float = float(c.get("relation", 0.0))
		if st == "neutral" and rel >= TRADE_MIN_RELATION:
			return {"city_idx": ci, "action": "trade"}

	# 4. Make peace with any city at war by sending a gift.
	for ci: int in range(1, cities.size()):
		var c: Dictionary = cities[ci]
		if str(c.get("owner", "")) == "player":
			continue
		if str(c.get("diplomacy_status", "neutral")) == "war":
			if money >= gift_cost:
				return {"city_idx": ci, "action": "gift"}
			return {"city_idx": ci, "action": "wait_money"}

	# 5. Gift neutral rivals below +10 relation so they can sign trade pacts.
	var gift_ci: int = -1
	var best_rel: float = -999.0
	for ci: int in range(1, cities.size()):
		var c: Dictionary = cities[ci]
		if str(c.get("owner", "")) == "player":
			continue
		var st: String = str(c.get("diplomacy_status", "neutral"))
		var rel: float = float(c.get("relation", 0.0))
		if st == "neutral" and rel < TRADE_MIN_RELATION and rel > best_rel:
			best_rel = rel
			gift_ci = ci
	if gift_ci >= 0:
		if money >= gift_cost:
			return {"city_idx": gift_ci, "action": "gift"}
		return {"city_idx": gift_ci, "action": "wait_money"}

	# 6. Once >= 3 cities are owned, gift the target city up to alliance/surrender relation.
	if owned_cities >= SURRENDER_MIN_CITIES:
		var ally_ci: int = target_ci if (target_ci >= 1 and target_ci < cities.size() and str(cities[target_ci].get("owner", "")) != "player") else -1
		if ally_ci < 0:
			for ci: int in range(1, cities.size()):
				if str(cities[ci].get("owner", "")) != "player":
					ally_ci = ci
					break
		if ally_ci >= 0:
			var ac: Dictionary = cities[ally_ci]
			var ast: String = str(ac.get("diplomacy_status", "neutral"))
			var arel: float = float(ac.get("relation", 0.0))
			if ast != "allied" and arel < SURRENDER_MIN_RELATION:
				if money >= gift_cost:
					return {"city_idx": ally_ci, "action": "gift"}
				return {"city_idx": ally_ci, "action": "wait_money"}

	return {}


func _can_demand_surrender(city: Dictionary, owned_cities: int) -> bool:
	if owned_cities < SURRENDER_MIN_CITIES:
		return false
	if str(city.get("owner", "")) == "player":
		return false
	var st: String = str(city.get("diplomacy_status", "neutral"))
	var rel: float = float(city.get("relation", 0.0))
	var hp: float = float(city.get("hp", 140.0))
	var trade_p: float = float(city.get("trade", 0.0))
	var conv_p: float = float(city.get("convert", 0.0))
	if st != "war" and (st == "allied" or rel >= SURRENDER_MIN_RELATION):
		return true
	if hp <= SURRENDER_MAX_HP:
		return true
	if trade_p >= SURRENDER_MIN_PROGRESS:
		return true
	if conv_p >= SURRENDER_MIN_PROGRESS:
		return true
	return false


func _is_city_nearly_won(city: Dictionary, style: String) -> bool:
	var max_hp: float = maxf(1.0, float(city.get("max_hp", 140.0)))
	var hp: float = float(city.get("hp", max_hp))
	var trade_p: float = float(city.get("trade", 0.0))
	var conv_p: float = float(city.get("convert", 0.0))
	var rel: float = float(city.get("relation", 0.0))
	var st: String = str(city.get("diplomacy_status", "neutral"))

	if hp / max_hp <= NEARLY_WON_HP_RATIO or hp <= SURRENDER_MAX_HP:
		return true
	if trade_p >= NEARLY_WON_PROGRESS or conv_p >= NEARLY_WON_PROGRESS:
		return true
	if style == "diplomat" and (st == "allied" or rel >= ALLIANCE_MIN_RELATION):
		return true
	return false


func _is_target_covered_by_units(
	stage: Node3D,
	game_state: Node,
	target_ci: int,
	cities: Array[Dictionary],
	style: String
) -> bool:
	if target_ci < 0 or target_ci >= cities.size():
		return false
	var c: Dictionary = cities[target_ci]
	if str(c.get("owner", "")) == "player":
		return true

	var w_mult: float = 1.0
	var s_mult: float = 1.0
	if game_state.has_method("get_consequence_passive_bonuses"):
		var bonus_v: Variant = game_state.call("get_consequence_passive_bonuses")
		if bonus_v is Dictionary:
			var bd: Dictionary = bonus_v as Dictionary
			w_mult = maxf(0.0, float(bd.get("weapon_mult", 1.0)))
			s_mult = maxf(0.0, float(bd.get("social_mult", 1.0)))
	var war_bonus: float = 1.25 if str(c.get("diplomacy_status", "neutral")) == "war" else 1.0

	var in_mil: float = 0.0
	var in_eco: float = 0.0
	var in_rel: float = 0.0
	var vehs: Array[Dictionary] = _get_dict_array(stage, "_vehicles")
	for v: Dictionary in vehs:
		if str(v.get("faction", "")) != "player":
			continue
		if str(v.get("target_type", "")) != "city" or int(v.get("target_idx", -1)) != target_ci:
			continue
		var kind: String = str(v.get("kind", "military"))
		if kind == "military":
			in_mil += 48.0 * w_mult * war_bonus
		elif kind == "economic":
			in_eco += 42.0 * s_mult
		elif kind == "religious":
			in_rel += 46.0 * s_mult

	var hp: float = float(c.get("hp", 140.0))
	var trade_p: float = float(c.get("trade", 0.0))
	var conv_p: float = float(c.get("convert", 0.0))
	if in_mil >= hp and in_mil > 0.0:
		return true
	if trade_p + in_eco >= 100.0 and in_eco > 0.0:
		return true
	if conv_p + in_rel >= 100.0 and in_rel > 0.0:
		return true
	# In diplomat style, don't flood a trade city that's almost done passively.
	if style == "diplomat" and str(c.get("diplomacy_status", "neutral")) == "trade" and trade_p >= 90.0:
		return true
	return false


func _is_geyser_covered_by_units(stage: Node3D, gi: int, geyser: Dictionary) -> bool:
	var hp: float = float(geyser.get("hp", 55.0))
	var in_dmg: float = 0.0
	var vehs: Array[Dictionary] = _get_dict_array(stage, "_vehicles")
	for v: Dictionary in vehs:
		if str(v.get("faction", "")) != "player":
			continue
		if str(v.get("target_type", "")) != "geyser" or int(v.get("target_idx", -1)) != gi:
			continue
		var kind: String = str(v.get("kind", "military"))
		in_dmg += 45.0 if kind == "military" else 35.0
	return in_dmg >= hp and in_dmg > 0.0


# ------------------------------------------------------------------------------
# COMMAND EXECUTION (only button-equivalent methods; modals cost 1 cmd open/close)
# ------------------------------------------------------------------------------
func _step_place_building(
	stage: Node3D,
	game_state: Node,
	bot: Dictionary,
	city_idx: int,
	slot_idx: int,
	kind: String
) -> void:
	if _is_diplo_open(stage):
		_close_diplo(stage)
		return
	if not _is_planner_open(stage):
		if stage.has_method("_open_city_planner"):
			stage.call("_open_city_planner", city_idx)
		return
	var cur_p_ci: int = _get_int(stage, "_planner_city_idx", -1)
	if cur_p_ci != city_idx:
		_close_planner(stage)
		return
	if _has_prop(stage, "_planner_selected_slot"):
		stage.set("_planner_selected_slot", slot_idx)
	if stage.has_method("_place_slot_building"):
		var pre_sb: int = _get_int(game_state, "sporebucks", 0)
		stage.call("_place_slot_building", kind)
		var post_sb: int = _get_int(game_state, "sporebucks", 0)
		_account_money(bot, pre_sb, post_sb, "spend_buildings")


func _step_diplo_action(
	stage: Node3D,
	game_state: Node,
	bot: Dictionary,
	city_idx: int,
	action: String
) -> void:
	if _is_planner_open(stage):
		_close_planner(stage)
		return
	if not _is_diplo_open(stage):
		if stage.has_method("_open_diplomacy_panel"):
			stage.call("_open_diplomacy_panel")
		return
	if not stage.has_method("_on_diplo_action"):
		return
	if action == "surrender":
		var pm: Dictionary = bot["pending_win_mode"] as Dictionary
		pm[city_idx] = "surrender"
	var pre_sb: int = _get_int(game_state, "sporebucks", 0)
	stage.call("_on_diplo_action", city_idx, action)
	var post_sb: int = _get_int(game_state, "sporebucks", 0)
	var bucket: String = "spend_gifts" if action == "gift" else "spend_other"
	_account_money(bot, pre_sb, post_sb, bucket)


func _step_launch_unit(
	stage: Node3D,
	game_state: Node,
	bot: Dictionary,
	target_type: String,
	target_idx: int,
	domain: String,
	approach: String
) -> void:
	if target_type == "geyser":
		if _has_prop(stage, "_selected_geyser_idx"):
			stage.set("_selected_geyser_idx", target_idx)
	else:
		if _has_prop(stage, "_selected_geyser_idx"):
			stage.set("_selected_geyser_idx", -1)
		if _has_prop(stage, "_selected_city_idx"):
			stage.set("_selected_city_idx", target_idx)
	if stage.has_method("_update_selection_ring"):
		stage.call("_update_selection_ring")
	if stage.has_method("_select_domain"):
		stage.call("_select_domain", domain)
	if stage.has_method("_select_approach"):
		stage.call("_select_approach", approach)
	if not stage.has_method("_launch_vehicle"):
		return
	var before_vehs: int = _get_array_size(stage, "_vehicles")
	var pre_sb: int = _get_int(game_state, "sporebucks", 0)
	stage.call("_launch_vehicle", approach)
	var post_sb: int = _get_int(game_state, "sporebucks", 0)
	var after_vehs: int = _get_array_size(stage, "_vehicles")
	_account_money(bot, pre_sb, post_sb, "spend_units")
	if after_vehs > before_vehs:
		bot["units_launched"] = int(bot["units_launched"]) + (after_vehs - before_vehs)


func _step_trigger_power(
	stage: Node3D,
	game_state: Node,
	bot: Dictionary,
	power_id: String,
	target_ci: int
) -> void:
	if not stage.has_method("_trigger_superweapon"):
		return
	if target_ci >= 0:
		if _has_prop(stage, "_selected_geyser_idx"):
			stage.set("_selected_geyser_idx", -1)
		if _has_prop(stage, "_selected_city_idx"):
			stage.set("_selected_city_idx", target_ci)
	var pm: Dictionary = bot["pending_win_mode"] as Dictionary
	if power_id == "military" and target_ci >= 0:
		pm[target_ci] = "power(military)"
	else:
		var cities: Array[Dictionary] = _get_dict_array(stage, "_cities")
		for ci: int in range(cities.size()):
			if str(cities[ci].get("owner", "")) != "player":
				pm[ci] = "power(%s)" % power_id
	var pre_sb: int = _get_int(game_state, "sporebucks", 0)
	stage.call("_trigger_superweapon", power_id)
	var post_sb: int = _get_int(game_state, "sporebucks", 0)
	_account_money(bot, pre_sb, post_sb, "spend_powers")


func _is_planner_open(stage: Node3D) -> bool:
	if not _has_prop(stage, "_planner_overlay"):
		return false
	var ov: Variant = stage.get("_planner_overlay")
	if ov is Control and is_instance_valid(ov):
		return (ov as Control).visible
	return false


func _is_diplo_open(stage: Node3D) -> bool:
	if not _has_prop(stage, "_diplo_overlay"):
		return false
	var ov: Variant = stage.get("_diplo_overlay")
	if ov is Control and is_instance_valid(ov):
		return (ov as Control).visible
	return false


func _close_planner(stage: Node3D) -> void:
	if stage.has_method("_close_city_planner"):
		stage.call("_close_city_planner")


func _close_diplo(stage: Node3D) -> void:
	if stage.has_method("_close_diplomacy_panel"):
		stage.call("_close_diplomacy_panel")


func _close_any_modal(stage: Node3D) -> bool:
	if _is_planner_open(stage):
		_close_planner(stage)
		return true
	if _is_diplo_open(stage):
		_close_diplo(stage)
		return true
	return false


func _account_money(bot: Dictionary, pre_sb: int, post_sb: int, spend_key: String) -> void:
	if post_sb > pre_sb:
		bot["total_income"] = int(bot["total_income"]) + (post_sb - pre_sb)
	elif post_sb < pre_sb:
		bot[spend_key] = int(bot[spend_key]) + (pre_sb - post_sb)


# ------------------------------------------------------------------------------
# TRACKING & SNAPSHOTS
# ------------------------------------------------------------------------------
func _record_city_transitions(
	stage: Node3D,
	prev_owners: Array[String],
	cur_owners: Array[String],
	prev_scores: Array[int],
	cur_scores: Array[int],
	cur_min: float,
	pending_modes: Dictionary,
	won_times: Array[float],
	won_modes: Array[String],
	won_names: Array[String],
	lost_times: Array[float],
	lost_names: Array[String]
) -> void:
	var cities: Array[Dictionary] = _get_dict_array(stage, "_cities")
	var score_mode: String = ""
	if cur_scores.size() == 3 and prev_scores.size() == 3:
		if cur_scores[0] > prev_scores[0]:
			score_mode = "military"
		elif cur_scores[1] > prev_scores[1]:
			score_mode = "economic"
		elif cur_scores[2] > prev_scores[2]:
			score_mode = "religious"

	for ci: int in range(mini(prev_owners.size(), cur_owners.size())):
		if prev_owners[ci] != "player" and cur_owners[ci] == "player":
			var cname: String = str(cities[ci].get("name", "C%d" % ci)) if ci < cities.size() else ("C%d" % ci)
			var mode_str: String = score_mode
			if pending_modes.has(ci):
				var hint: String = str(pending_modes[ci])
				if hint == "surrender" and not score_mode.is_empty():
					mode_str = "surrender/%s" % score_mode
				elif not hint.is_empty():
					mode_str = hint
			if mode_str.is_empty():
				mode_str = "unknown"
			won_times.append(cur_min)
			won_modes.append(mode_str)
			won_names.append(cname)
		elif prev_owners[ci] == "player" and cur_owners[ci] != "player":
			var lname: String = str(cities[ci].get("name", "C%d" % ci)) if ci < cities.size() else ("C%d" % ci)
			lost_times.append(cur_min)
			lost_names.append(lname)


func _scan_vehicles(stage: Node3D, known_rival_ids: Dictionary, known_player_veh_t: Dictionary) -> Dictionary:
	var vehs: Array[Dictionary] = _get_dict_array(stage, "_vehicles")
	var new_raids: int = 0
	var lost_player: int = 0
	var cur_rival_ids: Dictionary = {}
	var cur_player_t: Dictionary = {}

	for v: Dictionary in vehs:
		var vn: Node3D = _valid_node3d(v.get("node", null))
		if vn == null:
			continue
		var vid: int = vn.get_instance_id()
		var fac: String = str(v.get("faction", ""))
		if fac == "rival":
			cur_rival_ids[vid] = true
			if not known_rival_ids.has(vid):
				new_raids += 1
		elif fac == "player":
			cur_player_t[vid] = float(v.get("t", 0.0))

	# Detect player vehicles that disappeared before nearing arrival (t < 0.92).
	for old_id_v: Variant in known_player_veh_t.keys():
		if not cur_player_t.has(old_id_v):
			if float(known_player_veh_t[old_id_v]) < 0.92:
				lost_player += 1

	known_rival_ids.clear()
	for rid_v: Variant in cur_rival_ids.keys():
		known_rival_ids[rid_v] = true
	known_player_veh_t.clear()
	for pid_v: Variant in cur_player_t.keys():
		known_player_veh_t[pid_v] = cur_player_t[pid_v]

	return {
		"new_raids": new_raids,
		"lost_player": lost_player,
		"player_in_flight": not cur_player_t.is_empty(),
	}


func _snapshot_progress_sig(stage: Node3D, councils_held: int) -> Dictionary:
	var cities: Array[Dictionary] = _get_dict_array(stage, "_cities")
	var owners: Array[String] = []
	var buildings: int = 0
	var rels: Array[int] = []
	var trades: Array[int] = []
	var convs: Array[int] = []
	var rival_hps: Array[float] = []
	for c: Dictionary in cities:
		var owner_s: String = str(c.get("owner", "rival"))
		owners.append(owner_s)
		buildings += _count_filled_slots(_read_city_slots(c))
		rels.append(int(round(float(c.get("relation", 0.0)))))
		trades.append(int(round(float(c.get("trade", 0.0)))))
		convs.append(int(round(float(c.get("convert", 0.0)))))
		rival_hps.append(float(c.get("hp", 0.0)) if owner_s != "player" else -1.0)
	return {
		"owners": owners,
		"buildings": buildings,
		"councils": councils_held,
		"rels": rels,
		"trades": trades,
		"convs": convs,
		"rival_hps": rival_hps,
	}


func _has_progress(base: Dictionary, cur: Dictionary, base_vents: Array[String], cur_vents: Array[String]) -> bool:
	if int(cur["buildings"]) != int(base["buildings"]):
		return true
	if int(cur["councils"]) != int(base["councils"]):
		return true
	if base_vents != cur_vents:
		return true
	if (base["owners"] as Array) != (cur["owners"] as Array):
		return true
	if (base["rels"] as Array) != (cur["rels"] as Array):
		return true
	if (base["trades"] as Array) != (cur["trades"] as Array):
		return true
	if (base["convs"] as Array) != (cur["convs"] as Array):
		return true
	var b_hp: Array = base["rival_hps"] as Array
	var c_hp: Array = cur["rival_hps"] as Array
	for i: int in range(mini(b_hp.size(), c_hp.size())):
		var bv: float = float(b_hp[i])
		var cv: float = float(c_hp[i])
		if bv >= 0.0 and cv >= 0.0 and cv < bv - 0.5:
			return true
	return false


# ------------------------------------------------------------------------------
# OPTIONAL API WRAPPERS (coming civ_stage.gd / civ_rules.gd)
# ------------------------------------------------------------------------------
func _has_council_api(stage: Node3D) -> bool:
	return (
		stage.has_method("_council_due")
		and stage.has_method("_council_options")
		and stage.has_method("_hold_council")
	)


func _call_council_due(stage: Node3D) -> bool:
	if not stage.has_method("_council_due"):
		return false
	var res: Variant = stage.call("_council_due")
	return bool(res) if res is bool else false


func _call_council_options(stage: Node3D) -> Array[String]:
	var out: Array[String] = []
	if not stage.has_method("_council_options"):
		return out
	var res: Variant = stage.call("_council_options")
	if res is Array:
		for item_v: Variant in (res as Array):
			var s: String = str(item_v)
			if not s.is_empty():
				out.append(s)
	return out


func _call_hold_council(stage: Node3D, option_id: String) -> bool:
	if not stage.has_method("_hold_council"):
		return false
	var res: Variant = stage.call("_hold_council", option_id)
	return bool(res) if res is bool else false


func _get_councils_held_count(stage: Node3D, fallback_held: int) -> int:
	for prop: String in ["_councils_held", "_council_talents", "_council_decisions", "_councils"]:
		if _has_prop(stage, prop):
			var v: Variant = stage.get(prop)
			if v is Array:
				return (v as Array).size()
			if v is Dictionary:
				return (v as Dictionary).size()
			if v is int:
				return maxi(0, int(v))
	return fallback_held


func _get_council_cost(rules_script: Script, held: int) -> int:
	if _rules_has_method(rules_script, "council_cost"):
		var res: Variant = rules_script.call("council_cost", held)
		if res is int or res is float:
			return maxi(0, int(res))
	return 0


func _get_launch_cost(rules_script: Script) -> int:
	if rules_script == null:
		return 0
	var cmap: Dictionary = rules_script.get_script_constant_map()
	var v: Variant = cmap.get("LAUNCH_COST", 0)
	if v is int or v is float:
		return maxi(0, int(v))
	return 0


func _rules_has_method(rules_script: Script, method_name: String) -> bool:
	if rules_script == null:
		return false
	for info: Dictionary in rules_script.get_script_method_list():
		if str(info.get("name", "")) == method_name:
			return true
	return false


func _call_next_goal(stage: Node3D) -> String:
	if not stage.has_method("_next_goal"):
		return ""
	var res: Variant = stage.call("_next_goal")
	return str(res) if res != null else ""


func _is_stage_finished(stage: Node3D) -> bool:
	return _get_bool(stage, "_run_closed", false) or _get_bool(stage, "_transitioning_to_space", false)


# ------------------------------------------------------------------------------
# SLOT / CITY / GENERIC HELPERS
# ------------------------------------------------------------------------------
func _read_city_slots(city: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = city.get("slots", [])
	if raw is Array:
		for item_v: Variant in (raw as Array):
			out.append(str(item_v))
	return out


func _count_filled_slots(slots: Array[String]) -> int:
	var n: int = 0
	for s: String in slots:
		if s != "empty" and not s.is_empty():
			n += 1
	return n


func _get_empty_slot_indices(slots: Array[String]) -> Array[int]:
	var out: Array[int] = []
	for i: int in range(slots.size()):
		if slots[i] == "empty" or slots[i].is_empty():
			out.append(i)
	return out


func _find_first_empty_slot(city: Dictionary, slot_count: int) -> int:
	var slots: Array[String] = _read_city_slots(city)
	var limit: int = mini(slots.size(), slot_count)
	for i: int in range(limit):
		if slots[i] == "empty" or slots[i].is_empty():
			return i
	return -1


func _slot_touches(slots: Array[String], idx: int, kind: String) -> bool:
	var n: int = slots.size()
	if n < 2 or idx < 0 or idx >= n:
		return false
	var prev_i: int = (idx - 1 + n) % n
	var next_i: int = (idx + 1) % n
	return slots[prev_i] == kind or slots[next_i] == kind


func _find_adjacent_slot(slots: Array[String], empty_indices: Array[int], neighbor_kind: String) -> int:
	for idx: int in empty_indices:
		if _slot_touches(slots, idx, neighbor_kind):
			return idx
	return -1


func _best_adjacent_slot(slots: Array[String], empty_indices: Array[int], neighbor_kind: String) -> int:
	var adj: int = _find_adjacent_slot(slots, empty_indices, neighbor_kind)
	if adj >= 0:
		return adj
	return empty_indices[0]


func _is_any_rival_at_war(cities: Array[Dictionary]) -> bool:
	for c: Dictionary in cities:
		if str(c.get("owner", "")) != "player" and str(c.get("diplomacy_status", "neutral")) == "war":
			return true
	return false


func _min_dist_from_player_cities(cities: Array[Dictionary], target_n_v: Variant) -> float:
	if not (target_n_v is Vector3):
		return INF
	var tn: Vector3 = target_n_v as Vector3
	var best_d: float = INF
	for c: Dictionary in cities:
		if str(c.get("owner", "")) != "player":
			continue
		var cn_v: Variant = c.get("normal", null)
		if cn_v is Vector3:
			var d: float = (cn_v as Vector3).distance_to(tn)
			if is_finite(d) and d < best_d:
				best_d = d
	return best_d


func _snapshot_city_owners(stage: Node3D) -> Array[String]:
	var out: Array[String] = []
	for c: Dictionary in _get_dict_array(stage, "_cities"):
		out.append(str(c.get("owner", "rival")))
	return out


func _snapshot_vent_owners(stage: Node3D) -> Array[String]:
	var out: Array[String] = []
	for g: Dictionary in _get_dict_array(stage, "_geysers"):
		out.append(str(g.get("owner", "neutral")))
	return out


func _snapshot_scores(stage: Node3D) -> Array[int]:
	return [
		_get_int(stage, "_military_score", 0),
		_get_int(stage, "_economic_score", 0),
		_get_int(stage, "_religious_score", 0),
	]


func _count_owner(owners: Array[String], want: String) -> int:
	var n: int = 0
	for o: String in owners:
		if o == want:
			n += 1
	return n


func _count_owner_dicts(arr: Array[Dictionary], want: String) -> int:
	var n: int = 0
	for d: Dictionary in arr:
		if str(d.get("owner", "")) == want:
			n += 1
	return n


func _count_player_cities(stage: Node3D) -> int:
	return _count_owner(_snapshot_city_owners(stage), "player")


func _count_player_vents(stage: Node3D) -> int:
	return _count_owner(_snapshot_vent_owners(stage), "player")


func _sort_domains_by_cost(domain_costs: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k_v: Variant in domain_costs.keys():
		out.append(str(k_v))
	if out.is_empty():
		out = ["land", "sea", "air"]
	# Simple insertion sort by cost ascending.
	for i: int in range(1, out.size()):
		var key_d: String = out[i]
		var key_c: int = int(domain_costs.get(key_d, 450))
		var j: int = i - 1
		while j >= 0 and int(domain_costs.get(out[j], 450)) > key_c:
			out[j + 1] = out[j]
			j -= 1
		out[j + 1] = key_d
	return out


func _min_dict_int(d: Dictionary, fallback: int) -> int:
	var best: int = 1000000000
	var found: bool = false
	for k_v: Variant in d.keys():
		var val: int = int(d[k_v])
		if val < best:
			best = val
			found = true
	return best if found else fallback


func _read_int_dict(constants: Dictionary, key: String, fallback: Dictionary) -> Dictionary:
	var out: Dictionary = fallback.duplicate(true)
	var v: Variant = constants.get(key, null)
	if v is Dictionary:
		var src: Dictionary = v as Dictionary
		for k_v: Variant in src.keys():
			var item_v: Variant = src[k_v]
			if item_v is int or item_v is float:
				out[str(k_v)] = maxi(0, int(item_v))
	return out


func _const_int(constants: Dictionary, key: String, fallback: int) -> int:
	var v: Variant = constants.get(key, null)
	if v is int:
		return int(v)
	if v is float and is_finite(float(v)):
		return int(float(v))
	return fallback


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


func _get_array_size(obj: Object, prop: String) -> int:
	if not _has_prop(obj, prop):
		return 0
	var v: Variant = obj.get(prop)
	if v is Array:
		return (v as Array).size()
	return 0


func _get_dict_array(obj: Object, prop: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _has_prop(obj, prop):
		return out
	var v: Variant = obj.get(prop)
	if v is Array:
		for item_v: Variant in (v as Array):
			if item_v is Dictionary:
				out.append(item_v as Dictionary)
	return out


func _valid_node3d(node_v: Variant) -> Node3D:
	if not (node_v is Node3D):
		return null
	var n: Node3D = node_v as Node3D
	if not is_instance_valid(n) or n.is_queued_for_deletion():
		return null
	return n


# ------------------------------------------------------------------------------
# REPORTING
# ------------------------------------------------------------------------------
func _fmt_min(val: float) -> String:
	if val < 0.0:
		return "-"
	return "%.2fm" % val


func _fmt_won_list(times: Array[float], modes: Array[String], names: Array[String]) -> String:
	if times.is_empty():
		return "-"
	var parts: Array[String] = []
	for i: int in range(times.size()):
		var nm: String = names[i] if i < names.size() else "C%d" % (i + 1)
		var md: String = modes[i] if i < modes.size() else "?"
		parts.append("%s@%.2fm(%s)" % [nm, times[i], md])
	return ",".join(parts)


func _fmt_lost_list(times: Array[float], names: Array[String]) -> String:
	if times.is_empty():
		return "-"
	var parts: Array[String] = []
	for i: int in range(times.size()):
		var nm: String = names[i] if i < names.size() else "?"
		parts.append("%s@%.2fm" % [nm, times[i]])
	return ",".join(parts)


func _fmt_income_samples(samples: Dictionary) -> String:
	var parts: Array[String] = []
	for m: int in INCOME_SAMPLE_MINUTES:
		if samples.has(m):
			parts.append("%dm:%.1f" % [m, float(samples[m])])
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
	elif not bool(res["reached_complete"]):
		status = "TIMEOUT(%d/%d)" % [int(res["cities_owned"]), int(res["cities_total"])]

	var wt: Array[float] = res["won_times"] as Array[float]
	var wm: Array[String] = res["won_modes"] as Array[String]
	var wn: Array[String] = res["won_names"] as Array[String]
	var lt: Array[float] = res["lost_times"] as Array[float]
	var ln: Array[String] = res["lost_names"] as Array[String]
	var extra_spend: String = ""
	if int(res["spend_councils"]) > 0:
		extra_spend += " council=%d" % int(res["spend_councils"])
	if int(res["spend_other"]) > 0:
		extra_spend += " other=%d" % int(res["spend_other"])

	print(
		"Run %d [seed=%d style=%s] %s finish=%.2fm | cities=[%s] lost=[%s] | vents=%d/%d councils=%d | income=%d spend(units=%d bld=%d gifts=%d powers=%d%s) | units=%d lost_u=%d raids=%d | inc/s=[%s] | wait_money=%.0f%% wait_units=%.0f%%" % [
			int(res["run"]),
			int(res["seed"]),
			str(res["style"]),
			status,
			float(res["elapsed_min"]),
			_fmt_won_list(wt, wm, wn),
			_fmt_lost_list(lt, ln),
			int(res["vents_owned"]),
			int(res["vents_total"]),
			int(res["councils_held"]),
			int(res["total_income"]),
			int(res["spend_units"]),
			int(res["spend_buildings"]),
			int(res["spend_gifts"]),
			int(res["spend_powers"]),
			extra_spend,
			int(res["units_launched"]),
			int(res["units_lost"]),
			int(res["raids_launched"]),
			_fmt_income_samples(res["income_at_min"] as Dictionary),
			float(res["share_wait_money"]) * 100.0,
			float(res["share_wait_units"]) * 100.0,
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
	var sum_vents: float = 0.0
	var sum_councils: float = 0.0
	var sum_income: float = 0.0
	var sum_sp_units: float = 0.0
	var sum_sp_bld: float = 0.0
	var sum_sp_gifts: float = 0.0
	var sum_sp_powers: float = 0.0
	var sum_sp_councils: float = 0.0
	var sum_units: float = 0.0
	var sum_lost_u: float = 0.0
	var sum_raids: float = 0.0
	var sum_wait_money: float = 0.0
	var sum_wait_units: float = 0.0
	var sum_cities_lost: float = 0.0
	var c_sums: Array[float] = []
	var c_counts: Array[int] = []
	for _i: int in range(MAX_WON_SLOTS):
		c_sums.append(0.0)
		c_counts.append(0)
	var inc_sums: Dictionary = {}
	var inc_counts: Dictionary = {}
	for m: int in INCOME_SAMPLE_MINUTES:
		inc_sums[m] = 0.0
		inc_counts[m] = 0

	for res: Dictionary in results:
		if bool(res["reached_complete"]):
			finished_n += 1
			sum_finish += float(res["elapsed_min"])
		if bool(res["stuck"]):
			stuck_n += 1
		sum_elapsed += float(res["elapsed_min"])
		sum_vents += float(int(res["vents_owned"]))
		sum_councils += float(int(res["councils_held"]))
		sum_income += float(int(res["total_income"]))
		sum_sp_units += float(int(res["spend_units"]))
		sum_sp_bld += float(int(res["spend_buildings"]))
		sum_sp_gifts += float(int(res["spend_gifts"]))
		sum_sp_powers += float(int(res["spend_powers"]))
		sum_sp_councils += float(int(res["spend_councils"]))
		sum_units += float(int(res["units_launched"]))
		sum_lost_u += float(int(res["units_lost"]))
		sum_raids += float(int(res["raids_launched"]))
		sum_wait_money += float(res["share_wait_money"])
		sum_wait_units += float(res["share_wait_units"])
		sum_cities_lost += float((res["lost_times"] as Array).size())
		var wt: Array[float] = res["won_times"] as Array[float]
		for wi: int in range(mini(MAX_WON_SLOTS, wt.size())):
			c_sums[wi] += wt[wi]
			c_counts[wi] += 1
		var samples: Dictionary = res["income_at_min"] as Dictionary
		for m: int in INCOME_SAMPLE_MINUTES:
			if samples.has(m):
				inc_sums[m] = float(inc_sums[m]) + float(samples[m])
				inc_counts[m] = int(inc_counts[m]) + 1

	var fcount: float = float(count)
	var c_parts: Array[String] = []
	for wi: int in range(MAX_WON_SLOTS):
		c_parts.append("C%d=%s" % [wi + 2, _fmt_avg(c_sums[wi], c_counts[wi], count, "m")])
	var inc_parts: Array[String] = []
	for m: int in INCOME_SAMPLE_MINUTES:
		inc_parts.append("%dm:%s" % [m, _fmt_avg(float(inc_sums[m]), int(inc_counts[m]), count, "")])
	var avg_council_spend: String = (" council=%.0f" % (sum_sp_councils / fcount)) if sum_sp_councils > 0.0 else ""

	print(
		"AVG (%d/%d finished, %d stuck, elapsed=%.2fm, finish=%s) | %s lost=%.1f | vents=%.1f councils=%.2f | income=%.0f spend(units=%.0f bld=%.0f gifts=%.0f powers=%.0f%s) | units=%.1f lost_u=%.1f raids=%.1f | inc/s=[%s] | wait_money=%.0f%% wait_units=%.0f%%" % [
			finished_n,
			count,
			stuck_n,
			sum_elapsed / fcount,
			_fmt_avg(sum_finish, finished_n, count, "m"),
			" ".join(c_parts),
			sum_cities_lost / fcount,
			sum_vents / fcount,
			sum_councils / fcount,
			sum_income / fcount,
			sum_sp_units / fcount,
			sum_sp_bld / fcount,
			sum_sp_gifts / fcount,
			sum_sp_powers / fcount,
			avg_council_spend,
			sum_units / fcount,
			sum_lost_u / fcount,
			sum_raids / fcount,
			" ".join(inc_parts),
			(sum_wait_money / fcount) * 100.0,
			(sum_wait_units / fcount) * 100.0,
		]
	)
