extends SceneTree

## Headless playthrough bot that drives src/stages/tribal/tribal_stage.gd like an
## average player on a phone and reports pacing metrics.
##
## Run with:
##   godot --headless --path . -s tests/tools/tribal_playthrough.gd -- --runs=1 --skill=0.6 --style=music --max-min=60 --seed=3

const STAGE_PATH: String = "res://src/stages/tribal/tribal_stage.gd"
const RULES_PATH: String = "res://src/stages/tribal/tribal_rules.gd"

const FIXED_DT: float = 1.0 / 30.0
const YIELD_EVERY_STEPS: int = 300
const DEFAULT_RUNS: int = 1
const DEFAULT_SKILL: float = 0.6
const DEFAULT_STYLE: String = "music"
const DEFAULT_MAX_MIN: float = 60.0
const DEFAULT_BASE_SEED: int = 3

const WASTED_DECISION_CHANCE: float = 0.10
const WRONG_INST_CHANCE: float = 0.08
const MIN_NOTE_INTERVAL_SEC: float = 0.9
const TARGET_MEMBERS: int = 8
const EARLY_TAME_TARGET: int = 2
const RAID_HEALTH_THRESHOLD: float = 0.70
const STUCK_TIMEOUT_SEC: float = 6.0 * 60.0
const STUCK_FOOD_GAIN: int = 20

const FALLBACK_GIFT_COST: int = 10
const FALLBACK_MAX_MEMBERS: int = 12
const FALLBACK_MEMBER_COST: int = 15
const FALLBACK_CAMPFIRE_POS: Vector3 = Vector3(0.0, 0.72, 3.8)
const FALLBACK_INSTRUMENTS: Array[String] = ["horn", "maraca", "drum"]
const FALLBACK_HUT_CATALOG: Array[Dictionary] = [
	{"id": "axe", "label": "Axt", "cost": 12, "is_weapon": true, "bonus": 6},
	{"id": "spear", "label": "Speer", "cost": 16, "is_weapon": true, "bonus": 8},
	{"id": "torch", "label": "Fackel", "cost": 20, "is_weapon": true, "bonus": 10},
	{"id": "horn", "label": "Horn", "cost": 12, "is_weapon": false, "bonus": 6},
	{"id": "maraca", "label": "Maraca", "cost": 16, "is_weapon": false, "bonus": 8},
	{"id": "drum", "label": "Trommel", "cost": 20, "is_weapon": false, "bonus": 10},
]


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

	var game_state: Node = root.get_node_or_null("GameState")
	if game_state == null:
		printerr("tribal_playthrough: Missing GameState autoload.")
		quit(1)
		return

	var stage_script: Script = load(STAGE_PATH) as Script
	if stage_script == null:
		printerr("tribal_playthrough: Could not load %s" % STAGE_PATH)
		quit(1)
		return

	var rules_script: Script = null
	if ResourceLoader.exists(RULES_PATH):
		rules_script = load(RULES_PATH) as Script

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

	print("=== Tribal Playthrough Bot ===")
	print("runs=%d skill=%.2f style=%s max_min=%.1f dt=%.4f rules=%s" % [
		runs,
		skill,
		style,
		max_min,
		FIXED_DT,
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
			game_state,
			stage_script,
			rules_script
		)
		results.append(res)
		_print_run_result(res)

	_print_averages(results)

	if can_restore:
		game_state.call(restore_method, saved_state)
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
			if v == "music" or v == "raid" or v == "mixed":
				style = v
		elif arg.begins_with("--max-min="):
			var v: String = arg.substr(10).strip_edges()
			if v.is_valid_float():
				max_min = maxf(0.1, v.to_float())
		elif arg.begins_with("--seed="):
			var v: String = arg.substr(7).strip_edges()
			if v.is_valid_int():
				base_seed = v.to_int()

	return {
		"runs": runs,
		"skill": skill,
		"style": style,
		"max_min": max_min,
		"seed": base_seed,
	}


func _execute_run(
	run_num: int,
	run_seed: int,
	skill: float,
	style: String,
	max_min: float,
	game_state: Node,
	stage_script: Script,
	rules_script: Script
) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = run_seed

	game_state.call("reset_new_game")
	var noop_stage: Callable = func(_stage: int, _params: Dictionary) -> void:
		pass
	var noop_cutscene: Callable = func(_cutscene_id: String, _next_stage: int) -> void:
		pass
	game_state.set("stage_router", noop_stage)
	game_state.set("story_cutscene_router", noop_cutscene)

	var stage: Node3D = stage_script.new() as Node3D
	root.add_child(stage)
	stage.set_process(false)

	var constants: Dictionary = stage_script.get_script_constant_map()
	var hut_catalog: Array[Dictionary] = _read_hut_catalog(constants)
	var gift_cost: int = _const_int(constants, "GIFT_COST", FALLBACK_GIFT_COST)
	var max_members: int = _const_int(constants, "MAX_MEMBERS", FALLBACK_MAX_MEMBERS)
	var campfire_pos: Vector3 = _const_vec3(constants, "CAMPFIRE_POS", FALLBACK_CAMPFIRE_POS)

	var max_steps: int = int(ceil(max_min * 60.0 / FIXED_DT))
	var cmd_interval: float = 2.5 + (1.0 - skill) * 2.5
	var decision_timer: float = 0.0
	var note_cooldown: float = 0.0
	var has_aim_target: bool = false
	var aim_beat_target: float = 0.5
	var prev_beat_pos: float = _get_float(stage, "_beat_pos", 0.0)

	var elapsed_sec: float = 0.0
	var reached_complete: bool = false
	var stuck: bool = false
	var hall_min: float = -1.0
	var united_times: Array[float] = []
	var united_modes: Array[String] = []
	var feast_times: Array[float] = []
	var food_earned: int = 0
	var food_stolen: int = 0
	var raids_suffered: int = 0
	var failed_attacks: int = 0

	var time_gather: float = 0.0
	var time_concert: float = 0.0
	var time_fight: float = 0.0
	var time_idle: float = 0.0

	var gifted_rivals: Dictionary = {}
	var known_raider_ids: Dictionary = {}
	var raider_returning: Dictionary = {}
	var current_raid_noticed: bool = false
	var attack_rival_idx: int = -1
	var rival_prev_statuses: Array[String] = _snapshot_rival_statuses(stage)
	var prev_feasts: int = _get_feast_held(stage)
	var prev_transitioning: bool = _get_bool(stage, "_transitioning", false)

	var start_food: int = _get_int(game_state, "food_points", 0)
	var start_members: int = _get_array_size(stage, "_members")
	var start_huts: int = _get_array_size(stage, "_built_huts")
	var start_united: int = _count_united(stage)
	var last_progress_sec: float = 0.0
	var baseline_food: int = start_food
	var baseline_members: int = start_members
	var baseline_huts: int = start_huts
	var baseline_united: int = start_united
	var baseline_feasts: int = prev_feasts

	for step: int in range(max_steps):
		if not is_instance_valid(stage):
			break

		var transitioning_now: bool = _get_bool(stage, "_transitioning", false)

		if not transitioning_now:
			# 1. Concert rhythm mini-game inputs (independent of RTS command interval).
			note_cooldown = maxf(0.0, note_cooldown - FIXED_DT)
			var concert_active: bool = _get_bool(stage, "_concert_active", false)
			var cur_beat_pos: float = _get_float(stage, "_beat_pos", 0.5)
			if concert_active:
				if not has_aim_target:
					aim_beat_target = _sample_beat_target(rng, skill)
					has_aim_target = true
				var crossed: bool = (
					(prev_beat_pos <= aim_beat_target and cur_beat_pos >= aim_beat_target)
					or (prev_beat_pos >= aim_beat_target and cur_beat_pos <= aim_beat_target)
					or absf(cur_beat_pos - aim_beat_target) <= 0.03
				)
				if note_cooldown <= 0.0 and crossed:
					var pre_note_food: int = _get_int(game_state, "food_points", 0)
					_play_concert_note(stage, rng)
					var post_note_food: int = _get_int(game_state, "food_points", 0)
					if post_note_food > pre_note_food:
						food_earned += post_note_food - pre_note_food
					note_cooldown = MIN_NOTE_INTERVAL_SEC
					aim_beat_target = _sample_beat_target(rng, skill)
			else:
				has_aim_target = false
			prev_beat_pos = cur_beat_pos

			# 2. Periodic player command decision.
			decision_timer -= FIXED_DT
			if decision_timer <= 0.0:
				decision_timer = cmd_interval
				if rng.randf() >= WASTED_DECISION_CHANCE:
					_decide_command(
						stage,
						game_state,
						rules_script,
						rng,
						style,
						hut_catalog,
						gift_cost,
						max_members,
						campfire_pos,
						current_raid_noticed,
						gifted_rivals
					)

		var pre_proc_food: int = _get_int(game_state, "food_points", 0)
		stage.call("_process", FIXED_DT)
		var post_proc_food: int = _get_int(game_state, "food_points", 0)
		elapsed_sec += FIXED_DT
		var cur_min: float = elapsed_sec / 60.0

		# Track town hall start.
		var post_transitioning: bool = _get_bool(stage, "_transitioning", false)
		if not prev_transitioning and post_transitioning and hall_min < 0.0:
			hall_min = cur_min
		prev_transitioning = post_transitioning

		# Track raids suffered, notice roll (once per raid party), and food stolen.
		var raid_scan: Dictionary = _scan_raiders(
			stage,
			rng,
			skill,
			known_raider_ids,
			raider_returning,
			current_raid_noticed
		)
		raids_suffered += int(raid_scan["new_parties"])
		current_raid_noticed = bool(raid_scan["noticed"])
		var new_thefts: int = int(raid_scan["new_thefts"])

		if post_proc_food > pre_proc_food:
			food_earned += post_proc_food - pre_proc_food
		elif post_proc_food < pre_proc_food and new_thefts > 0:
			food_stolen += pre_proc_food - post_proc_food

		# Track united villages.
		var cur_statuses: Array[String] = _snapshot_rival_statuses(stage)
		for ri: int in range(mini(cur_statuses.size(), rival_prev_statuses.size())):
			if rival_prev_statuses[ri] == "neutral" and (cur_statuses[ri] == "allied" or cur_statuses[ri] == "conquered"):
				united_times.append(cur_min)
				united_modes.append("A" if cur_statuses[ri] == "allied" else "C")
		rival_prev_statuses = cur_statuses

		# Track feasts held.
		var cur_feasts: int = _get_feast_held(stage)
		if cur_feasts > prev_feasts:
			for _fi: int in range(cur_feasts - prev_feasts):
				feast_times.append(cur_min)
		prev_feasts = cur_feasts

		# Track failed attacks on neutral villages.
		attack_rival_idx = _update_attack_tracker(stage, attack_rival_idx)
		if attack_rival_idx == -2:
			failed_attacks += 1
			attack_rival_idx = -1

		# Track time shares while actively playing.
		if not post_transitioning:
			var shares: Vector4 = _sample_activity_shares(stage)
			time_gather += shares.x * FIXED_DT
			time_concert += shares.y * FIXED_DT
			time_fight += shares.z * FIXED_DT
			time_idle += shares.w * FIXED_DT

		# Check stage completion.
		if _get_bool(stage, "_stage_finished", false):
			reached_complete = true
			break

		# Progress / stuck check (6 game minutes without union, hut, member, feast, or +20 food).
		var cur_food: int = post_proc_food
		var cur_members: int = _get_array_size(stage, "_members")
		var cur_huts: int = _get_array_size(stage, "_built_huts")
		var cur_united: int = _count_united(stage)
		var progressed: bool = (
			cur_united > baseline_united
			or cur_huts > baseline_huts
			or cur_members > baseline_members
			or cur_feasts > baseline_feasts
			or cur_food >= baseline_food + STUCK_FOOD_GAIN
		)
		if progressed:
			last_progress_sec = elapsed_sec
			baseline_food = cur_food
			baseline_members = cur_members
			baseline_huts = cur_huts
			baseline_united = cur_united
			baseline_feasts = cur_feasts
		elif elapsed_sec - last_progress_sec >= STUCK_TIMEOUT_SEC:
			var feast_due_now: bool = _call_feast_due(stage)
			var goal_txt: String = _call_next_goal(stage)
			var total_rivals: int = _get_array_size(stage, "_rivals")
			print("STUCK [run=%d t=%.2fm food=%d members=%d united=%d/%d feast_due=%s goal=\"%s\"]" % [
				run_num,
				cur_min,
				cur_food,
				cur_members,
				cur_united,
				total_rivals,
				"true" if feast_due_now else "false",
				goal_txt,
			])
			stuck = true
			break

		if step > 0 and step % YIELD_EVERY_STEPS == 0:
			await process_frame

	var final_members: int = _get_array_size(stage, "_members") if is_instance_valid(stage) else 0
	var final_huts: int = _get_array_size(stage, "_built_huts") if is_instance_valid(stage) else 0
	var final_united: int = _count_united(stage) if is_instance_valid(stage) else 0
	var total_rivals_end: int = _get_array_size(stage, "_rivals") if is_instance_valid(stage) else 5

	if is_instance_valid(stage):
		stage.queue_free()
	await process_frame

	var total_activity: float = maxf(0.0001, time_gather + time_concert + time_fight + time_idle)
	return {
		"run": run_num,
		"seed": run_seed,
		"style": style,
		"elapsed_min": elapsed_sec / 60.0,
		"reached_complete": reached_complete,
		"stuck": stuck,
		"united_times": united_times,
		"united_modes": united_modes,
		"feast_times": feast_times,
		"hall_min": hall_min,
		"food_earned": food_earned,
		"final_members": final_members,
		"final_huts": final_huts,
		"final_united": final_united,
		"total_rivals": total_rivals_end,
		"raids_suffered": raids_suffered,
		"food_stolen": food_stolen,
		"failed_attacks": failed_attacks,
		"share_gather": time_gather / total_activity,
		"share_concert": time_concert / total_activity,
		"share_fight": time_fight / total_activity,
		"share_idle": time_idle / total_activity,
	}


func _decide_command(
	stage: Node3D,
	game_state: Node,
	rules_script: Script,
	rng: RandomNumberGenerator,
	style: String,
	hut_catalog: Array[Dictionary],
	gift_cost: int,
	max_members: int,
	campfire_pos: Vector3,
	raid_noticed: bool,
	gifted_rivals: Dictionary
) -> void:
	var food: int = _get_int(game_state, "food_points", 0)
	var united: int = _count_united(stage)
	var total_rivals: int = _get_array_size(stage, "_rivals")

	# After all 5 villages are united: gather until the city hall transition is accepted.
	if total_rivals > 0 and united >= total_rivals:
		if not _get_bool(stage, "_transitioning", false):
			var hall_cost: int = _get_hall_cost(rules_script)
			if hall_cost <= 0 or food >= hall_cost:
				if stage.has_method("_begin_city_hall_transition"):
					stage.call("_begin_city_hall_transition")
			if not _get_bool(stage, "_transitioning", false):
				_ensure_gathering(stage)
		return

	# Priority 1: Defend against raiders (if this raid party was noticed).
	var raiders_v: Variant = stage.get("_raiders")
	if raiders_v is Array and not (raiders_v as Array).is_empty() and raid_noticed:
		var near_ri: int = _find_nearest_raider_idx(stage, campfire_pos)
		if near_ri >= 0:
			var r_arr: Array = raiders_v as Array
			if near_ri < r_arr.size() and r_arr[near_ri] is Dictionary:
				var rd: Dictionary = r_arr[near_ri] as Dictionary
				var r_node: Node3D = _valid_node3d(rd.get("node", null))
				if r_node != null and not _mostly_in_role(stage, "defend"):
					_call_send_selected(stage, "defend", r_node.position, near_ri)
		return

	var feast_held: int = _get_feast_held(stage)
	var members_count: int = _get_array_size(stage, "_members")

	# Priority 2: Hold a due feast (optional API).
	if _has_feast_api(stage) and _call_feast_due(stage):
		var need_feast_members: int = _get_feast_members(rules_script, feast_held)
		if members_count < need_feast_members and members_count < max_members:
			var fm_cost: int = _get_member_cost(rules_script, members_count)
			if food >= fm_cost:
				_try_add_member(stage)
			else:
				_ensure_gathering(stage)
			return
		var f_cost: int = _get_feast_cost(rules_script, feast_held)
		if food >= f_cost:
			var options: Array[String] = _call_feast_options(stage)
			if not options.is_empty():
				var choice: String = _pick_feast_option(options, style, rng)
				if _call_hold_feast(stage, choice):
					return
		else:
			_ensure_gathering(stage)
			return

	# Priority 3: Build huts that fit the style, cheapest first.
	var built_huts: Array[String] = _get_string_array(stage, "_built_huts")
	var next_hut: Dictionary = _pick_next_hut(hut_catalog, built_huts, style)
	if not next_hut.is_empty():
		var h_cost: int = maxi(0, int(next_hut.get("cost", 0)))
		if food >= h_cost:
			if stage.has_method("_buy_hut"):
				stage.call("_buy_hut", next_hut)
		else:
			_ensure_gathering(stage)
		return

	# Let an in-flight diplomatic gift envoy finish delivering before issuing other commands.
	if _any_member_has_role(stage, "gift"):
		return

	# Priority 4: Tame wild animals early for passive egg food income.
	if _count_tamed_animals(stage) < EARLY_TAME_TARGET and _has_untamed_animal(stage):
		if not _mostly_in_role(stage, "tame"):
			if stage.has_method("_command_tame_nearest"):
				stage.call("_command_tame_nearest")
		return

	# Priority 5: Grow tribe until 8 members (or what the next feast needs).
	var target_members: int = mini(max_members, maxi(TARGET_MEMBERS, _get_feast_members(rules_script, feast_held)))
	if members_count < target_members:
		var m_cost: int = _get_member_cost(rules_script, members_count)
		if food >= m_cost:
			_try_add_member(stage)
		else:
			_ensure_gathering(stage)
		return

	# Priority 6: Concert or raid at the selected village (music sends one gift per village first).
	var ri: int = _get_active_rival_idx(stage)
	if ri < 0:
		_ensure_gathering(stage)
		return
	if stage.get("_selected_rival_idx") != null:
		stage.set("_selected_rival_idx", ri)

	var rivals_v: Variant = stage.get("_rivals")
	if not (rivals_v is Array) or ri >= (rivals_v as Array).size():
		return
	var rv_v: Variant = (rivals_v as Array)[ri]
	if not (rv_v is Dictionary):
		return
	var rv: Dictionary = rv_v as Dictionary
	var rpos_v: Variant = rv.get("pos", null)
	if not (rpos_v is Vector3):
		return
	var rpos: Vector3 = rpos_v as Vector3
	var inward: Vector3 = _safe_norm(Vector3(-rpos.x, 0.0, -rpos.z), Vector3.FORWARD)
	var target_pos: Vector3 = rpos + inward * 3.8

	var mode: String = "music"
	if style == "raid":
		mode = "raid"
	elif style == "mixed":
		mode = "music" if float(rv.get("relation", 0.0)) >= 0.0 else "raid"

	if mode == "music":
		if style == "music" and not gifted_rivals.has(ri):
			if food >= gift_cost:
				var before_food: int = _get_int(game_state, "food_points", 0)
				if stage.has_method("_send_diplomatic_gift"):
					stage.call("_send_diplomatic_gift")
				var after_food: int = _get_int(game_state, "food_points", 0)
				if after_food < before_food or _any_member_has_role(stage, "gift"):
					gifted_rivals[ri] = true
			else:
				_ensure_gathering(stage)
			return

		var owned_insts: Array[String] = _get_string_array(stage, "_owned_instruments")
		var inst_needed: int = _get_instruments_needed(rules_script, united)
		if owned_insts.size() < inst_needed:
			var inst_hut: Dictionary = _pick_next_hut(hut_catalog, built_huts, "music")
			if not inst_hut.is_empty():
				var icost: int = maxi(0, int(inst_hut.get("cost", 0)))
				if food >= icost:
					if stage.has_method("_buy_hut"):
						stage.call("_buy_hut", inst_hut)
				else:
					_ensure_gathering(stage)
				return

		if not _mostly_in_role_at(stage, "music", ri):
			_call_send_selected(stage, "music", target_pos, ri)
	else:
		if not _mostly_in_role_at(stage, "raid", ri):
			if not _most_members_healthy(stage, RAID_HEALTH_THRESHOLD):
				_wait_at_fire(stage, campfire_pos)
				return
			_call_send_selected(stage, "raid", target_pos, ri)


func _sample_beat_target(rng: RandomNumberGenerator, skill: float) -> float:
	var sigma: float = (1.0 - skill) * 0.25 + 0.04
	return clampf(0.5 + rng.randfn(0.0, sigma), 0.0, 1.0)


func _play_concert_note(stage: Node3D, rng: RandomNumberGenerator) -> void:
	if not stage.has_method("_on_concert_instrument_pressed"):
		return
	var req_v: Variant = stage.get("_requested_inst")
	var req: String = str(req_v) if req_v != null else "horn"
	var chosen: String = req
	if rng.randf() < WRONG_INST_CHANCE:
		var wrong_pool: Array[String] = []
		for iid: String in FALLBACK_INSTRUMENTS:
			if iid != req:
				wrong_pool.append(iid)
		if not wrong_pool.is_empty():
			chosen = wrong_pool[rng.randi_range(0, wrong_pool.size() - 1)]
	stage.call("_on_concert_instrument_pressed", chosen)


func _ensure_gathering(stage: Node3D) -> void:
	if _any_member_has_role(stage, "gift"):
		return
	if _mostly_in_role(stage, "gather"):
		return
	var food_v: Variant = stage.get("_food_nodes")
	if not (food_v is Array) or (food_v as Array).is_empty():
		return
	var food_pt: Vector3 = Vector3.ZERO
	if stage.has_method("_find_nearest_food_pos"):
		var pt_v: Variant = stage.call("_find_nearest_food_pos", Vector3.ZERO)
		if pt_v is Vector3:
			food_pt = pt_v as Vector3
		else:
			food_pt = _nearest_food_pos_fallback(food_v as Array, Vector3.ZERO)
	else:
		food_pt = _nearest_food_pos_fallback(food_v as Array, Vector3.ZERO)
	_call_send_selected(stage, "gather", food_pt, -1)


func _wait_at_fire(stage: Node3D, campfire_pos: Vector3) -> void:
	if _any_member_has_role(stage, "rest"):
		return
	if _mostly_in_role(stage, "idle"):
		return
	_call_send_selected(stage, "idle", campfire_pos, -1)


func _nearest_food_pos_fallback(food_nodes: Array, origin: Vector3) -> Vector3:
	var best_p: Vector3 = origin
	var best_d: float = INF
	for entry_v: Variant in food_nodes:
		if not (entry_v is Dictionary):
			continue
		var p_v: Variant = (entry_v as Dictionary).get("pos", null)
		if not (p_v is Vector3):
			continue
		var p: Vector3 = p_v as Vector3
		var d: float = origin.distance_to(p)
		if d < best_d:
			best_d = d
			best_p = p
	return best_p


func _call_send_selected(stage: Node3D, role: String, target: Vector3, idx: int) -> void:
	if stage.has_method("_send_selected"):
		stage.call("_send_selected", role, target, idx)


func _try_add_member(stage: Node3D) -> bool:
	var before: int = _get_array_size(stage, "_members")
	if stage.has_method("_add_child_member"):
		stage.call("_add_child_member")
		return _get_array_size(stage, "_members") > before
	var dock_v: Variant = stage.get("_thumb_dock")
	if dock_v is Node and is_instance_valid(dock_v):
		var btn: Button = _find_add_member_button(dock_v as Node)
		if btn != null:
			btn.pressed.emit()
			return _get_array_size(stage, "_members") > before
	return false


func _find_add_member_button(dock: Node) -> Button:
	for ch: Node in dock.get_children():
		if ch is Button and is_instance_valid(ch):
			var lbl: Label = ch.get_node_or_null("OrbLabel") as Label
			if lbl != null and lbl.text.begins_with("+1"):
				return ch as Button
	return null


func _pick_next_hut(hut_catalog: Array[Dictionary], built_huts: Array[String], style: String) -> Dictionary:
	var best: Dictionary = {}
	var best_cost: int = 1000000000
	for h: Dictionary in hut_catalog:
		var hid: String = str(h.get("id", ""))
		if hid.is_empty() or built_huts.has(hid):
			continue
		var is_weapon: bool = bool(h.get("is_weapon", false))
		if style == "music" and is_weapon:
			continue
		if style == "raid" and not is_weapon:
			continue
		var cost: int = int(h.get("cost", 0))
		if cost < best_cost:
			best_cost = cost
			best = h
	return best


func _pick_feast_option(options: Array[String], style: String, rng: RandomNumberGenerator) -> String:
	if options.size() == 1:
		return options[0]
	if style == "mixed":
		return options[rng.randi_range(0, options.size() - 1)]
	var keywords: PackedStringArray = PackedStringArray(["voice", "gifts", "baskets", "herders"])
	if style == "raid":
		keywords = PackedStringArray(["arms", "hide", "swift", "watch"])
	for opt: String in options:
		var low: String = opt.to_lower()
		for kw: String in keywords:
			if low.contains(kw):
				return opt
	return options[0]


func _scan_raiders(
	stage: Node3D,
	rng: RandomNumberGenerator,
	skill: float,
	known_raider_ids: Dictionary,
	raider_returning: Dictionary,
	prev_noticed: bool
) -> Dictionary:
	var raiders_v: Variant = stage.get("_raiders")
	var new_parties: int = 0
	var new_thefts: int = 0
	var noticed: bool = prev_noticed
	var alive_ids: Dictionary = {}
	var saw_brand_new: bool = false
	var had_prev_alive: bool = not known_raider_ids.is_empty()

	if raiders_v is Array:
		for entry_v: Variant in (raiders_v as Array):
			if not (entry_v is Dictionary):
				continue
			var rd: Dictionary = entry_v as Dictionary
			var r_node: Node3D = _valid_node3d(rd.get("node", null))
			if r_node == null:
				continue
			var rid: int = r_node.get_instance_id()
			alive_ids[rid] = true
			if not known_raider_ids.has(rid):
				saw_brand_new = true
			var is_ret: bool = bool(rd.get("returning", false))
			var was_ret: bool = bool(raider_returning.get(rid, false))
			if is_ret and not was_ret:
				new_thefts += 1
			raider_returning[rid] = is_ret

	if alive_ids.is_empty():
		known_raider_ids.clear()
		raider_returning.clear()
		noticed = false
	else:
		if saw_brand_new and not had_prev_alive:
			new_parties += 1
			var notice_chance: float = clampf(0.35 + skill * 0.60, 0.0, 1.0)
			noticed = rng.randf() < notice_chance
		known_raider_ids.clear()
		for rid_v: Variant in alive_ids.keys():
			known_raider_ids[rid_v] = true
		var stale_ret: Array[int] = []
		for rid_v: Variant in raider_returning.keys():
			var rid_key: int = int(rid_v)
			if not alive_ids.has(rid_key):
				stale_ret.append(rid_key)
		for rid_key: int in stale_ret:
			raider_returning.erase(rid_key)

	return {
		"new_parties": new_parties,
		"new_thefts": new_thefts,
		"noticed": noticed,
	}


func _update_attack_tracker(stage: Node3D, prev_attack_rival: int) -> int:
	var members_v: Variant = stage.get("_members")
	var rivals_v: Variant = stage.get("_rivals")
	if not (members_v is Array) or not (rivals_v is Array):
		return -1
	var members: Array = members_v as Array
	var rivals: Array = rivals_v as Array

	var raiding_idx: int = -1
	var any_resting: bool = false
	var any_defending: bool = false
	for m_v: Variant in members:
		if not (m_v is Dictionary):
			continue
		var m: Dictionary = m_v as Dictionary
		var role: String = str(m.get("role", ""))
		if role == "raid":
			raiding_idx = int(m.get("target_idx", -1))
		elif role == "rest":
			any_resting = true
		elif role == "defend":
			any_defending = true

	if raiding_idx >= 0 and raiding_idx < rivals.size():
		var rv_v: Variant = rivals[raiding_idx]
		if rv_v is Dictionary and str((rv_v as Dictionary).get("status", "neutral")) == "neutral":
			return raiding_idx

	if prev_attack_rival >= 0 and prev_attack_rival < rivals.size():
		var prv_v: Variant = rivals[prev_attack_rival]
		if prv_v is Dictionary and str((prv_v as Dictionary).get("status", "neutral")) == "neutral":
			if any_resting and not any_defending:
				return -2
	return -1


func _sample_activity_shares(stage: Node3D) -> Vector4:
	var members_v: Variant = stage.get("_members")
	if not (members_v is Array) or (members_v as Array).is_empty():
		return Vector4(0.0, 0.0, 0.0, 1.0)
	var members: Array = members_v as Array
	var rivals_v: Variant = stage.get("_rivals")
	var rivals: Array = rivals_v as Array if rivals_v is Array else []
	var raiders_v: Variant = stage.get("_raiders")
	var raiders: Array = raiders_v as Array if raiders_v is Array else []
	var concert_active: bool = _get_bool(stage, "_concert_active", false)
	var concert_ri: int = _get_int(stage, "_concert_rival_idx", -1)

	var g: float = 0.0
	var c: float = 0.0
	var f: float = 0.0
	var w: float = 0.0
	var counted: float = 0.0

	for m_v: Variant in members:
		if not (m_v is Dictionary):
			continue
		var m: Dictionary = m_v as Dictionary
		var node: Node3D = _valid_node3d(m.get("node", null))
		if node == null:
			continue
		counted += 1.0
		var role: String = str(m.get("role", "idle"))
		if role == "gather":
			g += 1.0
		elif role == "music" and concert_active and int(m.get("target_idx", -1)) == concert_ri:
			c += 1.0
		elif role == "raid":
			var ri: int = int(m.get("target_idx", -1))
			if ri >= 0 and ri < rivals.size() and rivals[ri] is Dictionary:
				var rp_v: Variant = (rivals[ri] as Dictionary).get("pos", null)
				if rp_v is Vector3 and node.position.distance_to(rp_v as Vector3) <= 8.0:
					f += 1.0
				else:
					w += 1.0
			else:
				w += 1.0
		elif role == "defend":
			var engaged: bool = false
			for rd_v: Variant in raiders:
				if rd_v is Dictionary:
					var rn: Node3D = _valid_node3d((rd_v as Dictionary).get("node", null))
					if rn != null and node.position.distance_to(rn.position) <= 5.5:
						engaged = true
						break
			if engaged:
				f += 1.0
			else:
				w += 1.0
		else:
			w += 1.0

	if counted <= 0.0:
		return Vector4(0.0, 0.0, 0.0, 1.0)
	return Vector4(g / counted, c / counted, f / counted, w / counted)


func _find_nearest_raider_idx(stage: Node3D, origin: Vector3) -> int:
	if stage.has_method("_find_nearest_raider"):
		var res: Variant = stage.call("_find_nearest_raider", origin, 120.0)
		if res is int:
			return int(res)
	var raiders_v: Variant = stage.get("_raiders")
	if not (raiders_v is Array):
		return -1
	var best_i: int = -1
	var best_d: float = INF
	var raiders: Array = raiders_v as Array
	for i: int in range(raiders.size()):
		if not (raiders[i] is Dictionary):
			continue
		var rn: Node3D = _valid_node3d((raiders[i] as Dictionary).get("node", null))
		if rn == null:
			continue
		var d: float = origin.distance_to(rn.position)
		if d < best_d:
			best_d = d
			best_i = i
	return best_i


func _get_active_rival_idx(stage: Node3D) -> int:
	if stage.has_method("_get_active_rival_idx"):
		var res: Variant = stage.call("_get_active_rival_idx")
		if res is int:
			return int(res)
	var rivals_v: Variant = stage.get("_rivals")
	if not (rivals_v is Array):
		return -1
	var rivals: Array = rivals_v as Array
	var sel: int = _get_int(stage, "_selected_rival_idx", 0)
	if sel >= 0 and sel < rivals.size() and rivals[sel] is Dictionary:
		if str((rivals[sel] as Dictionary).get("status", "")) == "neutral":
			return sel
	for i: int in range(rivals.size()):
		if rivals[i] is Dictionary and str((rivals[i] as Dictionary).get("status", "")) == "neutral":
			return i
	return -1


func _snapshot_rival_statuses(stage: Node3D) -> Array[String]:
	var out: Array[String] = []
	var rivals_v: Variant = stage.get("_rivals")
	if not (rivals_v is Array):
		return out
	for rv_v: Variant in (rivals_v as Array):
		if rv_v is Dictionary:
			out.append(str((rv_v as Dictionary).get("status", "neutral")))
		else:
			out.append("neutral")
	return out


func _count_united(stage: Node3D) -> int:
	var allied_v: Variant = stage.get("_allied_count")
	var conq_v: Variant = stage.get("_conquered_count")
	if allied_v != null and conq_v != null:
		return int(allied_v) + int(conq_v)
	var count: int = 0
	for st: String in _snapshot_rival_statuses(stage):
		if st == "allied" or st == "conquered":
			count += 1
	return count


func _count_tamed_animals(stage: Node3D) -> int:
	var arr_v: Variant = stage.get("_wild_animals")
	if not (arr_v is Array):
		return 0
	var count: int = 0
	for entry_v: Variant in (arr_v as Array):
		if entry_v is Dictionary and bool((entry_v as Dictionary).get("tamed", false)):
			count += 1
	return count


func _has_untamed_animal(stage: Node3D) -> bool:
	var arr_v: Variant = stage.get("_wild_animals")
	if not (arr_v is Array):
		return false
	for entry_v: Variant in (arr_v as Array):
		if entry_v is Dictionary and not bool((entry_v as Dictionary).get("tamed", false)):
			if _valid_node3d((entry_v as Dictionary).get("node", null)) != null:
				return true
	return false


func _any_member_has_role(stage: Node3D, target_role: String) -> bool:
	var arr_v: Variant = stage.get("_members")
	if not (arr_v is Array):
		return false
	for entry_v: Variant in (arr_v as Array):
		if entry_v is Dictionary and str((entry_v as Dictionary).get("role", "")) == target_role:
			return true
	return false


func _mostly_in_role(stage: Node3D, target_role: String) -> bool:
	return _mostly_in_role_at(stage, target_role, -999)


func _mostly_in_role_at(stage: Node3D, target_role: String, target_idx: int) -> bool:
	var arr_v: Variant = stage.get("_members")
	if not (arr_v is Array):
		return false
	var eligible: int = 0
	var matching: int = 0
	for entry_v: Variant in (arr_v as Array):
		if not (entry_v is Dictionary):
			continue
		var m: Dictionary = entry_v as Dictionary
		var role: String = str(m.get("role", ""))
		if role == "rest":
			continue
		eligible += 1
		if role == target_role and (target_idx == -999 or int(m.get("target_idx", -1)) == target_idx):
			matching += 1
	return eligible > 0 and matching * 2 > eligible


func _most_members_healthy(stage: Node3D, threshold: float) -> bool:
	var arr_v: Variant = stage.get("_members")
	if not (arr_v is Array) or (arr_v as Array).is_empty():
		return false
	var total: int = 0
	var healthy: int = 0
	for entry_v: Variant in (arr_v as Array):
		if not (entry_v is Dictionary):
			continue
		var m: Dictionary = entry_v as Dictionary
		total += 1
		var role: String = str(m.get("role", ""))
		var hp: float = float(m.get("hp", 0.0))
		var max_hp: float = maxf(1.0, float(m.get("max_hp", 100.0)))
		if role != "rest" and (hp / max_hp) > threshold:
			healthy += 1
	return total > 0 and healthy * 2 > total


func _has_feast_api(stage: Node3D) -> bool:
	return (
		stage.has_method("_feast_due")
		and stage.has_method("_feast_options")
		and stage.has_method("_hold_feast")
	)


func _call_feast_due(stage: Node3D) -> bool:
	if not stage.has_method("_feast_due"):
		return false
	var res: Variant = stage.call("_feast_due")
	return bool(res) if res is bool else false


func _call_feast_options(stage: Node3D) -> Array[String]:
	var out: Array[String] = []
	if not stage.has_method("_feast_options"):
		return out
	var res: Variant = stage.call("_feast_options")
	if res is Array:
		for item_v: Variant in (res as Array):
			var s: String = str(item_v)
			if not s.is_empty():
				out.append(s)
	return out


func _call_hold_feast(stage: Node3D, option_id: String) -> bool:
	if not stage.has_method("_hold_feast"):
		return false
	var res: Variant = stage.call("_hold_feast", option_id)
	return bool(res) if res is bool else false


func _call_next_goal(stage: Node3D) -> String:
	if not stage.has_method("_next_goal"):
		return ""
	var res: Variant = stage.call("_next_goal")
	return str(res) if res != null else ""


func _get_feast_held(stage: Node3D) -> int:
	var v: Variant = stage.get("_feast_talents")
	if v is Array:
		return (v as Array).size()
	if v is Dictionary:
		return (v as Dictionary).size()
	if v is int:
		return maxi(0, int(v))
	return 0


func _rules_has_method(rules_script: Script, method_name: String) -> bool:
	if rules_script == null:
		return false
	for info: Dictionary in rules_script.get_script_method_list():
		if str(info.get("name", "")) == method_name:
			return true
	return false


func _get_feast_cost(rules_script: Script, held: int) -> int:
	if _rules_has_method(rules_script, "feast_cost"):
		var res: Variant = rules_script.call("feast_cost", held)
		if res is int or res is float:
			return maxi(0, int(res))
	return 0


func _get_feast_members(rules_script: Script, held: int) -> int:
	if _rules_has_method(rules_script, "feast_members"):
		var res: Variant = rules_script.call("feast_members", held)
		if res is int or res is float:
			return maxi(0, int(res))
	return 0


func _get_member_cost(rules_script: Script, members: int) -> int:
	if _rules_has_method(rules_script, "member_cost"):
		var res: Variant = rules_script.call("member_cost", members)
		if res is int or res is float:
			return maxi(0, int(res))
	return FALLBACK_MEMBER_COST


func _get_instruments_needed(rules_script: Script, united: int) -> int:
	if _rules_has_method(rules_script, "instruments_needed"):
		var res: Variant = rules_script.call("instruments_needed", united)
		if res is int or res is float:
			return maxi(0, int(res))
	return 0


func _get_hall_cost(rules_script: Script) -> int:
	if rules_script == null:
		return 0
	var cmap: Dictionary = rules_script.get_script_constant_map()
	var v: Variant = cmap.get("HALL_COST", 0)
	if v is int or v is float:
		return maxi(0, int(v))
	return 0


func _read_hut_catalog(constants: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw_v: Variant = constants.get("HUT_CATALOG", null)
	if raw_v is Array:
		for item_v: Variant in (raw_v as Array):
			if item_v is Dictionary:
				out.append(item_v as Dictionary)
	if out.is_empty():
		return FALLBACK_HUT_CATALOG.duplicate(true)
	return out


func _const_int(constants: Dictionary, key: String, fallback: int) -> int:
	var v: Variant = constants.get(key, null)
	if v is int:
		return int(v)
	if v is float and is_finite(float(v)):
		return int(float(v))
	return fallback


func _const_vec3(constants: Dictionary, key: String, fallback: Vector3) -> Vector3:
	var v: Variant = constants.get(key, null)
	if v is Vector3 and (v as Vector3).is_finite():
		return v as Vector3
	return fallback


func _safe_norm(v: Vector3, fallback: Vector3) -> Vector3:
	if not v.is_finite():
		return fallback
	var len_sq: float = v.length_squared()
	if not is_finite(len_sq) or len_sq <= 0.000001:
		return fallback
	return v / sqrt(len_sq)


func _valid_node3d(node_v: Variant) -> Node3D:
	if not (node_v is Node3D):
		return null
	var n: Node3D = node_v as Node3D
	if not is_instance_valid(n) or n.is_queued_for_deletion():
		return null
	return n


func _get_int(obj: Object, prop: String, fallback: int) -> int:
	var v: Variant = obj.get(prop)
	if v is int:
		return int(v)
	if v is float and is_finite(float(v)):
		return int(float(v))
	return fallback


func _get_float(obj: Object, prop: String, fallback: float) -> float:
	var v: Variant = obj.get(prop)
	if v is float and is_finite(float(v)):
		return float(v)
	if v is int:
		return float(int(v))
	return fallback


func _get_bool(obj: Object, prop: String, fallback: bool) -> bool:
	var v: Variant = obj.get(prop)
	if v is bool:
		return bool(v)
	return fallback


func _get_array_size(obj: Object, prop: String) -> int:
	var v: Variant = obj.get(prop)
	if v is Array:
		return (v as Array).size()
	return 0


func _get_string_array(obj: Object, prop: String) -> Array[String]:
	var out: Array[String] = []
	var v: Variant = obj.get(prop)
	if v is Array:
		for item_v: Variant in (v as Array):
			out.append(str(item_v))
	return out


func _fmt_min(val: float) -> String:
	if val < 0.0:
		return "-"
	return "%.2fm" % val


func _fmt_time_list(times: Array[float], modes: Array[String] = []) -> String:
	if times.is_empty():
		return "-"
	var parts: Array[String] = []
	for i: int in range(times.size()):
		if i < modes.size():
			parts.append("%.2fm(%s)" % [times[i], modes[i]])
		else:
			parts.append("%.2fm" % times[i])
	return ",".join(parts)


func _print_run_result(res: Dictionary) -> void:
	var status: String = "DONE"
	if bool(res["stuck"]):
		status = "STUCK"
	elif not bool(res["reached_complete"]):
		status = "TIMEOUT(%d/%d)" % [int(res["final_united"]), int(res["total_rivals"])]

	var ut: Array[float] = res["united_times"] as Array[float]
	var um: Array[String] = res["united_modes"] as Array[String]
	var ft: Array[float] = res["feast_times"] as Array[float]

	print(
		"Run %d [seed=%d style=%s] %s | villages=[%s] feasts=[%s] hall=%s | food_earned=%d members=%d huts=%d | raids=%d stolen=%d failed_atk=%d | time gather=%.0f%% concert=%.0f%% fight=%.0f%% walk_idle=%.0f%%" % [
			int(res["run"]),
			int(res["seed"]),
			str(res["style"]),
			status,
			_fmt_time_list(ut, um),
			_fmt_time_list(ft),
			_fmt_min(float(res["hall_min"])),
			int(res["food_earned"]),
			int(res["final_members"]),
			int(res["final_huts"]),
			int(res["raids_suffered"]),
			int(res["food_stolen"]),
			int(res["failed_attacks"]),
			float(res["share_gather"]) * 100.0,
			float(res["share_concert"]) * 100.0,
			float(res["share_fight"]) * 100.0,
			float(res["share_idle"]) * 100.0,
		]
	)


func _print_averages(results: Array[Dictionary]) -> void:
	var count: int = results.size()
	if count == 0:
		return

	var finished_n: int = 0
	var stuck_n: int = 0
	var total_elapsed: float = 0.0
	var hall_sum: float = 0.0
	var hall_n: int = 0
	var total_feasts: float = 0.0
	var total_food: float = 0.0
	var total_members: float = 0.0
	var total_huts: float = 0.0
	var total_raids: float = 0.0
	var total_stolen: float = 0.0
	var total_failed: float = 0.0
	var sum_g: float = 0.0
	var sum_c: float = 0.0
	var sum_f: float = 0.0
	var sum_i: float = 0.0
	var v_sums: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	var v_counts: Array[int] = [0, 0, 0, 0, 0]

	for res: Dictionary in results:
		if bool(res["reached_complete"]):
			finished_n += 1
		if bool(res["stuck"]):
			stuck_n += 1
		total_elapsed += float(res["elapsed_min"])
		var hm: float = float(res["hall_min"])
		if hm >= 0.0:
			hall_sum += hm
			hall_n += 1
		total_feasts += float((res["feast_times"] as Array).size())
		total_food += float(int(res["food_earned"]))
		total_members += float(int(res["final_members"]))
		total_huts += float(int(res["final_huts"]))
		total_raids += float(int(res["raids_suffered"]))
		total_stolen += float(int(res["food_stolen"]))
		total_failed += float(int(res["failed_attacks"]))
		sum_g += float(res["share_gather"])
		sum_c += float(res["share_concert"])
		sum_f += float(res["share_fight"])
		sum_i += float(res["share_idle"])
		var ut: Array[float] = res["united_times"] as Array[float]
		for vi: int in range(mini(5, ut.size())):
			v_sums[vi] += ut[vi]
			v_counts[vi] += 1

	var fcount: float = float(count)
	print(
		"AVG (%d/%d finished, %d stuck, elapsed=%.2fm) | V1=%s V2=%s V3=%s V4=%s V5=%s hall=%s | feasts=%.2f food_earned=%.1f members=%.1f huts=%.1f | raids=%.1f stolen=%.1f failed_atk=%.1f | time gather=%.0f%% concert=%.0f%% fight=%.0f%% walk_idle=%.0f%%" % [
			finished_n,
			count,
			stuck_n,
			total_elapsed / fcount,
			_fmt_avg(v_sums[0], v_counts[0], count),
			_fmt_avg(v_sums[1], v_counts[1], count),
			_fmt_avg(v_sums[2], v_counts[2], count),
			_fmt_avg(v_sums[3], v_counts[3], count),
			_fmt_avg(v_sums[4], v_counts[4], count),
			_fmt_avg(hall_sum, hall_n, count),
			total_feasts / fcount,
			total_food / fcount,
			total_members / fcount,
			total_huts / fcount,
			total_raids / fcount,
			total_stolen / fcount,
			total_failed / fcount,
			(sum_g / fcount) * 100.0,
			(sum_c / fcount) * 100.0,
			(sum_f / fcount) * 100.0,
			(sum_i / fcount) * 100.0,
		]
	)


func _fmt_avg(sum_val: float, hit_count: int, total_runs: int) -> String:
	if hit_count <= 0:
		return "-"
	var avg_txt: String = "%.2fm" % (sum_val / float(hit_count))
	if hit_count < total_runs:
		return "%s(%d/%d)" % [avg_txt, hit_count, total_runs]
	return avg_txt
