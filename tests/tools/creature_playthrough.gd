extends SceneTree

## Headless playthrough bot that drives src/stages/creature/creature_stage.gd like an
## average player on a phone and reports pacing metrics.
##
## Run with:
##   godot --headless --path . -s tests/tools/creature_playthrough.gd -- --runs=1 --skill=0.6 --style=mixed --max-min=60 --seed=3

const STAGE_PATH: String = "res://src/stages/creature/creature_stage.gd"
const ISLAND_PATH: String = "res://src/stages/creature/island_world_builder.gd"
const WONDERS_PATH: String = "res://src/stages/creature/wonders.gd"
const FLIGHT_PATH: String = "res://src/stages/creature/creature_flight.gd"
const DNA_PATH: String = "res://src/creature/creature_dna.gd"
const CATALOG_PATH: String = "res://src/creature/part_catalog.gd"
const HUNTER_PATH: String = "res://src/stages/creature/deep_hunter.gd"
const RULES_PATH: String = "res://src/stages/creature/creature_rules.gd"
const DUEL_RULES_PATH: String = "res://src/stages/creature/duel_rules.gd"
const WILD_LIFE_PATH: String = "res://src/stages/creature/wild_life.gd"
const CONTINENT_PATH: String = "res://src/stages/creature/continent.gd"

const FIXED_DT: float = 1.0 / 30.0
const YIELD_EVERY_STEPS: int = 300
const DEFAULT_RUNS: int = 1
const DEFAULT_SKILL: float = 0.6
const DEFAULT_STYLE: String = "mixed"
const DEFAULT_MAX_MIN: float = 60.0
const DEFAULT_BASE_SEED: int = 3

const WASTED_DECISION_CHANCE: float = 0.10
const EDITOR_VISIT_SEC: float = 45.0
const EDITOR_COOLDOWN_SEC: float = 95.0
const EDITOR_EXTRA_DNA: int = 80
const MAX_EDITOR_VISITS: int = 4
const STUCK_TIMEOUT_SEC: float = 6.0 * 60.0
const DREAM_THINK_SEC: float = 4.0
const TRACE_INTERVAL_SEC: float = 30.0

const HUNGER_EAT_THRESHOLD: float = 48.0
const HUNGER_CRITICAL_THRESHOLD: float = 26.0
const HEAL_START_RATIO: float = 0.30
const HEAL_DONE_RATIO: float = 0.80
const RIVAL_SOCIAL_DIST: float = 6.2
const RIVAL_FIGHT_DIST: float = 4.2
const RIVAL_DUEL_DIST: float = 5.4
const TRACE_GREET_DIST: float = 7.5
const DEEP_WATER_LIMIT: float = -4.2
const WATER_LEVEL_FALLBACK: float = 0.25

const DEFAULT_DREAM_COSTS: Array[int] = [40, 60, 85, 115]
const DUEL_MOVE_IDS: Array[String] = ["bite", "strike", "spit", "charge"]
const DUEL_PAD_BUTTONS: Array[String] = ["x", "y", "lb", "rb"]
const VALID_STYLES: Array[String] = ["social", "hunter", "mixed", "explorer", "rusher"]
const BRAIN_STEPS: Array[float] = [0.20, 0.40, 0.60, 0.80, 0.97, 1.00]
const LESSON_KINDS: Array[String] = ["friend", "hunt", "duel", "fossil", "wonder", "biome", "dance"]
const FEELERS: Array[float] = [0.0, 0.42, -0.42, 0.85, -0.85, 1.35, -1.35, 1.9, -1.9, 2.5, -2.5]

const INSTINCT_PREFS: Dictionary = {
	"social": ["legs", "voice", "calm", "hide", "nose", "pack", "belly", "jaws"],
	"hunter": ["legs", "jaws", "hide", "pack", "nose", "calm", "belly", "voice"],
	"explorer": ["nose", "legs", "belly", "hide", "voice", "calm", "pack", "jaws"],
	"mixed": ["legs", "voice", "hide", "pack", "jaws", "nose", "calm", "belly"],
	"rusher": [],
}

const DEFAULT_UNLOCKED_PARTS: Array[String] = [
	"cell_filter_mouth", "cell_jaw_mouth", "cell_flagellum", "cell_cilia",
	"cell_spike", "cell_eyespot", "cell_bulb_eye",
	"mouth_beak", "mouth_fang", "mouth_omni", "eye_button", "eye_stalk",
	"leg_stubby", "leg_runner", "arm_grasper", "wing_bat", "detail_horn",
	"outfit_feather_crown", "outfit_drum_belt", "outfit_shoulderpads",
	"veh_hull_buggy", "veh_wheels", "veh_turret", "veh_speaker", "veh_cargo",
	"bld_dome", "bld_spire", "bld_factory_pipe",
	"ship_cockpit", "ship_wings", "ship_thruster", "ship_beam",
]

const DNA_SOURCES: Array[String] = [
	"social_rhythm",
	"nest_befriend",
	"nest_defeat",
	"duel",
	"dance",
	"alpha_bonus",
	"bone_pile",
	"berry",
	"meat",
	"migration",
	"wonder",
	"pollen",
	"trace",
	"challenge",
	"other",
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
	var trace: bool = bool(opts["trace"])

	var game_state: Node = root.get_node_or_null("GameState")
	var touch_input: Node = root.get_node_or_null("TouchInput")
	var swm: Node = root.get_node_or_null("SharedWorldManager")
	if game_state == null or touch_input == null:
		printerr("creature_playthrough: Missing GameState or TouchInput autoload.")
		quit(1)
		return

	var stage_script: Script = load(STAGE_PATH) as Script
	var island_script: Script = load(ISLAND_PATH) as Script
	var wonders_script: Script = load(WONDERS_PATH) as Script
	var flight_script: Script = load(FLIGHT_PATH) as Script
	var dna_script: Script = load(DNA_PATH) as Script
	var catalog_script: Script = load(CATALOG_PATH) as Script
	var hunter_script: Script = load(HUNTER_PATH) as Script
	var rules_script: Script = load(RULES_PATH) as Script
	var duel_rules_script: Script = load(DUEL_RULES_PATH) as Script
	var wild_life_script: Script = load(WILD_LIFE_PATH) as Script
	var continent_script: Script = load(CONTINENT_PATH) as Script
	if stage_script == null or island_script == null or dna_script == null or catalog_script == null:
		printerr("creature_playthrough: Failed to load creature stage or core scripts.")
		quit(1)
		return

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
	var saved_online_gs: Variant = game_state.get("online_enabled")
	var saved_online_swm: Variant = swm.get("online_enabled") if swm != null else null
	var saved_is_online_swm: Variant = swm.get("is_online") if swm != null else null

	print("=== Creature Playthrough Bot ===")
	print("runs=%d skill=%.2f style=%s max_min=%.1f dt=%.4f seed=%d trace=%s" % [
		runs,
		skill,
		style,
		max_min,
		FIXED_DT,
		base_seed,
		"on" if trace else "off",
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
			trace,
			game_state,
			touch_input,
			swm,
			stage_script,
			island_script,
			wonders_script,
			flight_script,
			dna_script,
			catalog_script,
			hunter_script,
			rules_script,
			duel_rules_script,
			wild_life_script,
			continent_script
		)
		results.append(res)
		_print_run_result(res)

	_print_averages(results)

	touch_input.set("move_vector", Vector2.ZERO)
	if can_restore:
		game_state.call(restore_method, saved_state)
	if saved_stage_router is Callable:
		game_state.set("stage_router", saved_stage_router)
	if saved_cutscene_router is Callable:
		game_state.set("story_cutscene_router", saved_cutscene_router)
	if saved_online_gs is bool:
		game_state.set("online_enabled", saved_online_gs)
	if swm != null:
		if saved_online_swm is bool:
			swm.set("online_enabled", saved_online_swm)
		if saved_is_online_swm is bool:
			swm.set("is_online", saved_is_online_swm)

	quit(0)


func _parse_args(raw_args: PackedStringArray) -> Dictionary:
	var runs: int = DEFAULT_RUNS
	var skill: float = DEFAULT_SKILL
	var style: String = DEFAULT_STYLE
	var max_min: float = DEFAULT_MAX_MIN
	var base_seed: int = DEFAULT_BASE_SEED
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
		elif arg == "--trace":
			trace = true
		elif arg.begins_with("--trace="):
			var tv: String = arg.substr(8).strip_edges().to_lower()
			trace = (tv == "1" or tv == "true" or tv == "on" or tv == "yes")

	return {
		"runs": runs,
		"skill": skill,
		"style": style,
		"max_min": max_min,
		"seed": base_seed,
		"trace": trace,
	}


func _execute_run(
	run_num: int,
	run_seed: int,
	skill: float,
	style: String,
	max_min: float,
	trace: bool,
	game_state: Node,
	touch_input: Node,
	swm: Node,
	stage_script: Script,
	island_script: Script,
	wonders_script: Script,
	_flight_script: Script,
	dna_script: Script,
	catalog_script: Script,
	hunter_script: Script,
	rules_script: Script,
	duel_rules_script: Script,
	wild_life_script: Script,
	continent_script: Script
) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = run_seed

	game_state.call("reset_new_game")
	_reset_unlocked_parts(game_state)
	game_state.set("online_enabled", false)
	if swm != null:
		swm.set("online_enabled", false)
		swm.set("is_online", false)

	var noop_stage: Callable = func(_stage: int, _params: Dictionary) -> void:
		pass
	var noop_cutscene: Callable = func(_cutscene_id: String, _next_stage: int) -> void:
		pass
	game_state.set("stage_router", noop_stage)
	game_state.set("story_cutscene_router", noop_cutscene)

	var stage: Node3D = stage_script.new() as Node3D
	root.add_child(stage)
	stage.set_process(false)
	touch_input.set("move_vector", Vector2.ZERO)

	var has_dreams: bool = (
		stage.has_method("_dream_due")
		and stage.has_method("_dream_options")
		and stage.has_method("_hold_dream")
		and stage.has_method("_brain_level")
	)

	var stage_consts: Dictionary = stage_script.get_script_constant_map()
	var island_consts: Dictionary = island_script.get_script_constant_map()
	var water_level: float = _const_float(island_consts, "WATER_LEVEL", WATER_LEVEL_FALLBACK)
	var deep_limit: float = DEEP_WATER_LIMIT
	if hunter_script != null:
		deep_limit = _const_float(hunter_script.get_script_constant_map(), "DEEP", -5.5) + 1.2
	var pack_max: int = _const_int(stage_consts, "PACK_MAX_SIZE", 3)
	var mate_cost: int = _const_int(stage_consts, "MATE_COST", 35)
	var nest_range: float = _const_float(stage_consts, "NEST_RANGE", 9.0)
	var attacks_cfg: Array[Dictionary] = _read_dict_array(stage_consts.get("ATTACKS", []))
	var wonder_spots: Array[Vector3] = _read_wonder_spots(wonders_script)
	var proof_cap: float = 0.97
	if rules_script != null:
		proof_cap = _const_float(rules_script.get_script_constant_map(), "PROOF_CAP", 0.97)

	var max_steps: int = int(ceil(max_min * 60.0 / FIXED_DT))
	var cmd_interval: float = 1.2 + (1.0 - skill) * 1.5
	var dodge_reaction: float = 0.35 + (1.0 - skill) * 0.4
	var decision_timer: float = 0.0
	var next_trace_sec: float = TRACE_INTERVAL_SEC

	var elapsed_sec: float = 0.0
	var reached_complete: bool = false
	var stuck: bool = false
	var stuck_goal: String = ""
	var stuck_reason: String = ""

	var brain_step_mins: Dictionary = {}
	for bs: float in BRAIN_STEPS:
		brain_step_mins[bs] = -1.0
	var migration_mins: Array[float] = []
	var nest_events: Array[Dictionary] = []
	var dream_events: Array[Dictionary] = []
	var level_cap_mins: Dictionary = {}
	var level_cap_dna: Dictionary = {}
	var level_dna_wait: Dictionary = {}
	var lessons_by_level: Dictionary = {}
	var alpha_proof_min: float = -1.0
	var alpha_proof_way: String = ""

	var dna_by_source: Dictionary = {}
	for src: String in DNA_SOURCES:
		dna_by_source[src] = 0

	var deaths: int = 0
	var encounters_won: int = 0
	var encounters_lost: int = 0
	var encounters_fled: int = 0
	var distance_walked: float = 0.0
	var editor_visits: int = 0
	var editor_visited_levels: Dictionary = {}
	var last_editor_sec: float = -EDITOR_COOLDOWN_SEC
	var editor_time_sec: float = 0.0

	var time_walk: float = 0.0
	var time_fight: float = 0.0
	var time_social: float = 0.0
	var time_eat: float = 0.0
	var time_wait: float = 0.0
	var wait_reasons: Dictionary = {}

	var current_intent: String = "idle"
	var intent_target_pos: Vector3 = Vector3.ZERO
	var intent_rival_id: int = 0
	var intent_trace_id: String = ""
	var intent_wasted_sec: float = 0.0
	var healing_at_nest: bool = false
	var dream_think_left: float = -1.0
	var aim_rhythm_ratio: float = 0.32
	var aim_rhythm_cue_id: int = -1
	var dodge_pending_id: int = 0
	var dodge_delay_left: float = 0.0
	var dodge_active_id: int = 0
	var duel_action_cd: float = 0.0
	var last_duel_outcome: int = 0
	var last_duel_recorded: bool = false
	var feeler_lean: float = 0.0
	var wander_angle: float = rng.randf_range(0.0, TAU)
	var unblock_timer: float = 0.0
	var unblock_dir: Vector2 = Vector2.RIGHT
	var stall_check_pos: Vector3 = Vector3.INF
	var stall_timer: float = 0.0
	var last_fled_rival_id: int = 0
	var greet_cd: float = 0.0
	var duel_request_cd: float = 0.0

	var prev_player_pos: Vector3 = _get_player_pos(stage)
	var prev_hp: float = _get_float(stage, "_player_hp", 120.0)
	var prev_brain: float = _get_float(stage, "_brain_progress", 0.0)
	var prev_migrating: bool = _get_bool(stage, "_migration_active", false)
	var prev_alpha_proof: bool = _get_bool(stage, "_alpha_proof", false)
	var prev_bones_n: int = _get_array_size(stage, "_bone_piles")
	var prev_meat_n: int = _get_array_size(stage, "_meat_chunks")
	var prev_wonders_n: int = _get_dict_size(stage, "_wonders_found")
	var prev_friends_n: int = _get_array_size(stage, "_friends")
	var prev_berry_cd: int = _count_cooling_berries(stage)
	var prev_pollen_cd: int = _count_cooling_pollen(stage)
	var prev_rival_states: Dictionary = _snapshot_rivals(stage)
	var prev_tier: int = _get_int(game_state, "creature_stay_tier", 1)
	var prev_challenges_n: int = _count_completed_challenges(game_state)
	var prev_social_score: int = _get_int(stage, "_social_score", 0)
	var prev_duel_open: bool = (stage.get("_duel") != null)
	var prev_visit_phase: int = 0

	var last_progress_sec: float = 0.0
	var baseline_brain: float = prev_brain
	var baseline_dna: int = _get_int(game_state, "dna_points", 0)
	var baseline_dreams: int = _get_instincts(stage).size()

	var visit_node: Node = stage.get("_visit") as Node
	var max_editor_visits: int = 0 if (style == "rusher" and not has_dreams) else MAX_EDITOR_VISITS

	for step: int in range(max_steps):
		if not is_instance_valid(stage):
			break

		var player_node: Node3D = _valid_node3d(stage.get("_player"))
		if player_node == null:
			break

		if _get_bool(stage, "_transitioning_to_tribal", false):
			var rem: float = maxf(0.0, _get_float(stage, "_transition_timer", 0.0))
			elapsed_sec += rem
			time_wait += rem
			_add_wait_reason(wait_reasons, "transition", rem)
			reached_complete = true
			if trace:
				print("[TRACE t=%.2fm] Tribal transition finished (stopped before save)" % (elapsed_sec / 60.0))
			break

		var cur_pos: Vector3 = player_node.position
		var cur_brain: float = _get_float(stage, "_brain_progress", 0.0)
		var cur_hp: float = _get_float(stage, "_player_hp", 100.0)
		var cur_max_hp: float = maxf(1.0, _get_float(stage, "_player_max_hp", 120.0))
		var cur_hunger: float = _get_float(stage, "_hunger", 100.0)
		var cur_migrating: bool = _get_bool(stage, "_migration_active", false)
		var cur_diet: String = str(stage.get("_diet"))
		var cur_dna: int = _get_int(game_state, "dna_points", 0)
		var cur_instincts: Array[String] = _get_instincts(stage)
		var cur_dreams_n: int = cur_instincts.size()
		var cur_level: int = _get_brain_level(stage, has_dreams, cur_brain, rules_script)
		var cur_dream_due: bool = _is_dream_due(stage, has_dreams)
		var cur_alpha_proof: bool = _get_bool(stage, "_alpha_proof", false)
		var next_dream_cost: int = _get_dream_cost(rules_script, cur_dreams_n) if (has_dreams and cur_dreams_n < 4) else 0

		_record_lessons_snapshot(stage, has_dreams, cur_level, lessons_by_level)

		greet_cd = maxf(0.0, greet_cd - FIXED_DT)
		duel_request_cd = maxf(0.0, duel_request_cd - FIXED_DT)

		# Fire evolution button as soon as brain reaches 100% and we are ready.
		if cur_brain >= 1.0 or _call_has_milestone(game_state, "creature_complete"):
			if stage.has_method("_on_evolve_pressed"):
				stage.call("_on_evolve_pressed")
			if _get_bool(stage, "_transitioning_to_tribal", false):
				var rem_t: float = maxf(0.0, _get_float(stage, "_transition_timer", 0.0))
				elapsed_sec += rem_t
				time_wait += rem_t
				_add_wait_reason(wait_reasons, "transition", rem_t)
				reached_complete = true
				if trace:
					print("[TRACE t=%.2fm] Ignited campfire -> Tribe unlocked!" % (elapsed_sec / 60.0))
				break

		# Track DNA waiting time while level cap is reached and dream cannot yet be held.
		if has_dreams and cur_dream_due and not cur_migrating and cur_dna < next_dream_cost:
			level_dna_wait[cur_level] = float(level_dna_wait.get(cur_level, 0.0)) + FIXED_DT

		# Active duel handling goes through the same pad/button handler as player input.
		var duel_node: Node = stage.get("_duel") as Node
		if duel_node != null and is_instance_valid(duel_node):
			touch_input.set("move_vector", Vector2.ZERO)
			if not prev_duel_open:
				prev_duel_open = true
				last_duel_recorded = false
				last_duel_outcome = 0
				duel_action_cd = 0.25
			duel_action_cd = maxf(0.0, duel_action_cd - FIXED_DT)
			var d_phase: String = str(duel_node.get("phase"))
			if d_phase == "choose" and duel_action_cd <= 0.0:
				var move_idx: int = _choose_duel_move(duel_node, duel_rules_script, skill, rng)
				var btn_id: String = DUEL_PAD_BUTTONS[clampi(move_idx, 0, DUEL_PAD_BUTTONS.size() - 1)]
				if stage.has_method("_on_pad_button"):
					stage.call("_on_pad_button", btn_id)
				duel_action_cd = 0.35 + (1.0 - skill) * 0.45
			elif d_phase == "over" and duel_action_cd <= 0.0:
				if not last_duel_recorded:
					last_duel_recorded = true
					var log_v: Variant = duel_node.get("log")
					if duel_rules_script != null and log_v is Array:
						last_duel_outcome = int(duel_rules_script.call("outcome", log_v))
					if last_duel_outcome > 0:
						encounters_won += 1
					elif last_duel_outcome < 0:
						encounters_lost += 1
					if has_dreams:
						_bump_local_lesson(lessons_by_level, cur_level, "duel")
				if stage.has_method("_on_pad_button"):
					stage.call("_on_pad_button", "b")
				else:
					duel_node.call("close")
				current_intent = "idle"
				decision_timer = 0.0
				duel_action_cd = 0.2

			var dna_before_duel_step: int = _get_int(game_state, "dna_points", 0)
			stage.call("_process", FIXED_DT)
			elapsed_sec += FIXED_DT
			time_fight += FIXED_DT
			var dna_after_duel_step: int = _get_int(game_state, "dna_points", 0)
			if dna_after_duel_step > dna_before_duel_step:
				_add_dna_src(dna_by_source, "duel", dna_after_duel_step - dna_before_duel_step)
			if trace and stage.get("_duel") == null:
				print("[TRACE t=%.2fm] Duel ended outcome=%d dna=%d" % [elapsed_sec / 60.0, last_duel_outcome, dna_after_duel_step])
			prev_duel_open = (stage.get("_duel") != null)
			if elapsed_sec / 60.0 >= max_min:
				break
			if step > 0 and step % YIELD_EVERY_STEPS == 0:
				await process_frame
			continue
		prev_duel_open = false

		# Periodic editor visit: new part or at least 80 DNA beyond next dream cost, max once per level.
		var in_active_combat: bool = _any_aggro_close(stage, cur_pos, 10.5)
		var in_rhythm: bool = _is_rhythm_active(stage)
		var editor_level_ok: bool = (
			not editor_visited_levels.has(cur_level)
			if has_dreams
			else (editor_visits < max_editor_visits and (elapsed_sec - last_editor_sec) >= EDITOR_COOLDOWN_SEC)
		)
		var editor_trigger: bool = (
			_get_bool(stage, "_has_new_part_for_editor", false)
			or cur_dna >= next_dream_cost + EDITOR_EXTRA_DNA
		)
		var can_visit_editor: bool = (
			editor_level_ok
			and editor_trigger
			and (elapsed_sec - last_editor_sec) >= (12.0 if has_dreams else EDITOR_COOLDOWN_SEC)
			and not cur_migrating
			and not in_active_combat
			and not in_rhythm
			and current_intent != "dream"
			and (not has_dreams or cur_brain < 0.99)
		)
		if can_visit_editor:
			var bought: Array[String] = _apply_editor_upgrade(
				stage,
				game_state,
				dna_script,
				catalog_script,
				style,
				next_dream_cost
			)
			if not bought.is_empty():
				editor_visits += 1
				editor_visited_levels[cur_level] = true
				last_editor_sec = elapsed_sec
				elapsed_sec += EDITOR_VISIT_SEC
				editor_time_sec += EDITOR_VISIT_SEC
				if trace:
					print("[TRACE t=%.2fm] Editor visit #%d (L%d, +45s): bought %s (dna=%d)" % [
						elapsed_sec / 60.0,
						editor_visits,
						cur_level,
						",".join(bought),
						_get_int(game_state, "dna_points", 0),
					])
				if elapsed_sec / 60.0 >= max_min:
					break
				cur_max_hp = maxf(1.0, _get_float(stage, "_player_max_hp", 120.0))
				cur_diet = str(stage.get("_diet"))
				cur_dna = _get_int(game_state, "dna_points", 0)
			else:
				last_editor_sec = elapsed_sec

		# Command decision cadence with 10% wasted decisions.
		decision_timer -= FIXED_DT
		intent_wasted_sec = maxf(0.0, intent_wasted_sec - FIXED_DT)
		if decision_timer <= 0.0:
			decision_timer = cmd_interval
			var must_react: bool = (
				current_intent == "dream"
				or (cur_migrating and (has_dreams or style != "rusher"))
				or (cur_hp / cur_max_hp < HEAL_START_RATIO and not healing_at_nest)
			)
			if not must_react and rng.randf() < WASTED_DECISION_CHANCE:
				intent_wasted_sec = cmd_interval
				if trace and rng.randf() < 0.35:
					print("[TRACE t=%.2fm] Wasted decision" % (elapsed_sec / 60.0))
			else:
				var was_fighting_id: int = intent_rival_id if current_intent == "fight" else 0
				var plan: Dictionary = _choose_plan(
					stage,
					game_state,
					style,
					skill,
					cur_pos,
					cur_hp,
					cur_max_hp,
					cur_hunger,
					cur_diet,
					cur_dna,
					cur_level,
					cur_migrating,
					cur_dream_due,
					next_dream_cost,
					cur_alpha_proof,
					has_dreams,
					healing_at_nest,
					wonder_spots,
					pack_max,
					mate_cost,
					nest_range,
					cur_instincts,
					rules_script,
					wild_life_script,
					continent_script,
					island_script,
					lessons_by_level,
					rng
				)
				var next_intent: String = str(plan["intent"])
				var next_healing: bool = bool(plan["healing"])
				if next_healing and not healing_at_nest and (was_fighting_id != 0 or in_active_combat):
					var fled_id: int = was_fighting_id if was_fighting_id != 0 else _nearest_aggro_id(stage, cur_pos, 14.0)
					if fled_id != 0 and fled_id != last_fled_rival_id:
						encounters_fled += 1
						last_fled_rival_id = fled_id
						if trace:
							print("[TRACE t=%.2fm] Retreating from fight (hp=%.0f%%)" % [
								elapsed_sec / 60.0,
								(cur_hp / cur_max_hp) * 100.0,
							])
				if not next_healing and healing_at_nest:
					last_fled_rival_id = 0

				if next_intent != "dream":
					dream_think_left = -1.0
				current_intent = next_intent
				intent_target_pos = plan["pos"] as Vector3
				intent_rival_id = int(plan["rival_id"])
				intent_trace_id = str(plan.get("trace_id", ""))
				healing_at_nest = next_healing

				if bool(plan.get("call_mate", false)) and stage.has_method("_trigger_mating_call"):
					stage.call("_trigger_mating_call")

		# Track dodge wind-up reaction time.
		var windup_foe: Dictionary = _find_winding_rival(stage, cur_pos)
		if not windup_foe.is_empty():
			var wnode: Node3D = _valid_node3d(windup_foe.get("node"))
			var wid: int = wnode.get_instance_id() if wnode != null else 0
			if wid != dodge_pending_id and wid != dodge_active_id:
				dodge_pending_id = wid
				dodge_delay_left = dodge_reaction
			elif wid == dodge_pending_id:
				dodge_delay_left -= FIXED_DT
				if dodge_delay_left <= 0.0:
					dodge_active_id = wid
					dodge_pending_id = 0
		else:
			dodge_pending_id = 0
			dodge_active_id = 0
			dodge_delay_left = 0.0

		# Compute movement vector via TouchInput.move_vector.
		var activity: String = "wait"
		var wait_key: String = "idle"
		var world_wish: Vector2 = Vector2.ZERO
		var cur_yaw: float = _get_float(stage, "_cam_yaw", 0.0)
		var nest_pos: Vector3 = _get_vec3(stage, "_nest_pos", Vector3.ZERO)

		if dodge_active_id != 0 and not windup_foe.is_empty():
			var fn: Node3D = _valid_node3d(windup_foe.get("node"))
			if fn != null:
				var away2: Vector2 = _dir_2d(fn.position, cur_pos)
				world_wish = away2 if away2.length_squared() > 0.0001 else Vector2.RIGHT
				activity = "fight"
		elif intent_wasted_sec > 0.0:
			world_wish = Vector2.ZERO
			activity = "wait"
			wait_key = "wasted_decision"
		elif unblock_timer > 0.0:
			unblock_timer -= FIXED_DT
			world_wish = unblock_dir
			activity = "walk"
		elif current_intent == "dream":
			if not cur_dream_due or cur_migrating:
				current_intent = "idle"
				dream_think_left = -1.0
				decision_timer = 0.0
			elif _flat_dist(cur_pos, nest_pos) > maxf(3.0, nest_range - 1.2):
				world_wish = _dir_2d(cur_pos, nest_pos)
				activity = "walk"
				dream_think_left = -1.0
			else:
				activity = "wait"
				wait_key = "dream_think"
				if dream_think_left < 0.0:
					dream_think_left = DREAM_THINK_SEC
				dream_think_left -= FIXED_DT
				if dream_think_left <= 0.0:
					var opts_v: Variant = stage.call("_dream_options")
					var opts_arr: Array[String] = _to_string_array(opts_v)
					var picked_instinct: String = _pick_dream_instinct(opts_arr, style)
					if not picked_instinct.is_empty():
						_record_lessons_snapshot(stage, has_dreams, cur_level, lessons_by_level)
						var held_ok: bool = bool(stage.call("_hold_dream", picked_instinct))
						if held_ok:
							var after_dna: int = _get_int(game_state, "dna_points", 0)
							dream_events.append({
								"min": elapsed_sec / 60.0,
								"level": cur_level,
								"instinct": picked_instinct,
								"cost": next_dream_cost,
								"dna_after": after_dna,
							})
							if trace:
								print("[TRACE t=%.2fm] Dream #%d held: %s (L%d->L%d, dna=%d)" % [
									elapsed_sec / 60.0,
									dream_events.size(),
									picked_instinct,
									cur_level,
									cur_level + 1,
									after_dna,
								])
							dream_think_left = -1.0
							current_intent = "idle"
							decision_timer = 0.0
						else:
							# Could not hold dream yet; retry shortly or pick another plan.
							dream_think_left = -1.0
							current_intent = "idle"
							decision_timer = 0.0
		elif current_intent == "dance_visit" and visit_node != null:
			var vphase: int = int(visit_node.get("phase"))
			if vphase == 1:
				var hdict: Variant = visit_node.get("host")
				var hnode: Node3D = _valid_node3d((hdict as Dictionary).get("node")) if hdict is Dictionary else null
				if hnode != null:
					world_wish = _dir_2d(cur_pos, hnode.position)
					activity = "walk"
			elif vphase == 2:
				var mat_v: Variant = visit_node.get("mark_at")
				if mat_v is Vector3:
					var mpos: Vector3 = mat_v as Vector3
					if _flat_dist(cur_pos, mpos) > 1.4:
						world_wish = _dir_2d(cur_pos, mpos)
						activity = "walk"
					else:
						activity = "social"
			else:
				activity = "social"
				if vphase == 4 and _get_float(stage, "_action_cd", 0.0) <= 0.0:
					_ensure_wheel_mode(stage, "social")
					var rno: int = int(visit_node.get("round_no"))
					var sno: int = int(visit_node.get("step_no"))
					var rds: Variant = visit_node.get("rounds")
					if rds is Array and rno < (rds as Array).size():
						var seq: Variant = (rds as Array)[rno]
						if seq is Array and sno < (seq as Array).size():
							var want_k: int = int((seq as Array)[sno])
							if rng.randf() < (1.0 - skill) * 0.14:
								want_k = (want_k + 1) % 4
							stage.call("_trigger_wheel_action", want_k)
		elif current_intent == "dance_greet":
			var trace_pos: Vector3 = _find_trace_pos_by_id(stage, intent_trace_id)
			if not trace_pos.is_finite():
				current_intent = "idle"
				decision_timer = 0.0
			elif _flat_dist(cur_pos, trace_pos) > TRACE_GREET_DIST:
				world_wish = _dir_2d(cur_pos, trace_pos)
				activity = "walk"
			else:
				activity = "social"
				if greet_cd <= 0.0 and _get_float(stage, "_action_cd", 0.0) <= 0.0:
					_ensure_wheel_mode(stage, "social")
					stage.call("_trigger_wheel_action", 0)
					greet_cd = 1.6
		elif current_intent == "heal":
			var close_aggro: Vector3 = _nearest_aggro_pos(stage, cur_pos, 7.5)
			if close_aggro.is_finite() and _flat_dist(cur_pos, nest_pos) > 5.0:
				var away_foe: Vector2 = _dir_2d(close_aggro, cur_pos)
				var to_nest: Vector2 = _dir_2d(cur_pos, nest_pos)
				world_wish = (away_foe * 0.65 + to_nest * 0.35).normalized()
				activity = "walk"
			elif _flat_dist(cur_pos, nest_pos) > 3.2:
				world_wish = _dir_2d(cur_pos, nest_pos)
				activity = "walk"
			else:
				activity = "wait"
				wait_key = "heal_at_nest"
		elif current_intent == "migrate":
			var mig_t: Vector3 = _get_vec3(stage, "_migration_target", nest_pos)
			world_wish = _dir_2d(cur_pos, mig_t)
			activity = "walk"
		elif current_intent == "eat":
			if _flat_dist(cur_pos, intent_target_pos) > 0.6:
				world_wish = _dir_2d(cur_pos, intent_target_pos)
				activity = "eat"
			else:
				activity = "eat"
		elif current_intent == "bone" or current_intent == "wonder" or current_intent == "pollen" or current_intent == "biome" or current_intent == "wild":
			var arrive_d: float = 0.6
			if current_intent == "biome":
				arrive_d = 6.0
			elif current_intent == "wild":
				arrive_d = 12.0
			if _flat_dist(cur_pos, intent_target_pos) > arrive_d:
				world_wish = _dir_2d(cur_pos, intent_target_pos)
				activity = "walk"
			else:
				if current_intent == "biome" or current_intent == "wild":
					current_intent = "idle"
					decision_timer = 0.0
				activity = "wait"
				wait_key = "pickup"
		elif current_intent == "duel":
			var duel_r: Dictionary = _find_rival_by_id(stage, intent_rival_id)
			if duel_r.is_empty() or bool(duel_r.get("duelled", false)) or bool(duel_r.get("is_alpha", false)) or bool(duel_r.get("is_epic", false)):
				current_intent = "idle"
				decision_timer = 0.0
			else:
				var drn: Node3D = _valid_node3d(duel_r.get("node"))
				if drn == null:
					current_intent = "idle"
				else:
					var dist_d: float = _flat_dist(cur_pos, drn.position)
					if dist_d > RIVAL_DUEL_DIST:
						world_wish = _dir_2d(cur_pos, drn.position)
						activity = "walk"
					else:
						activity = "fight"
						wait_key = "duel_start"
						var tap_node: Node = stage.get("_tap") as Node
						if tap_node != null and duel_request_cd <= 0.0:
							tap_node.call("select", duel_r)
							tap_node.call("command", "duel")
							duel_request_cd = 1.5
		elif current_intent == "befriend":
			var target_r: Dictionary = _find_rival_by_id(stage, intent_rival_id)
			if target_r.is_empty():
				current_intent = "idle"
			else:
				var rn: Node3D = _valid_node3d(target_r.get("node"))
				if rn == null:
					current_intent = "idle"
				else:
					var dist_r: float = _flat_dist(cur_pos, rn.position)
					_ensure_wheel_mode(stage, "social")
					if dist_r > RIVAL_SOCIAL_DIST:
						world_wish = _dir_2d(cur_pos, rn.position)
						activity = "walk"
					else:
						activity = "social"
						var social_step: Dictionary = _step_social_action(
							stage,
							target_r,
							skill,
							rng,
							aim_rhythm_ratio,
							aim_rhythm_cue_id,
							dna_by_source,
							game_state,
							nest_events,
							elapsed_sec,
							prev_tier,
							trace
						)
						aim_rhythm_ratio = float(social_step["aim_ratio"])
						aim_rhythm_cue_id = int(social_step["cue_id"])
						prev_tier = int(social_step["tier"])
						if bool(social_step.get("allied_now", false)):
							encounters_won += 1
							var srn: Node3D = _valid_node3d(target_r.get("node"))
							if srn != null and prev_rival_states.has(srn.get_instance_id()):
								(prev_rival_states[srn.get_instance_id()] as Dictionary)["allied"] = true
							if bool(target_r.get("is_alpha", false)) and alpha_proof_way.is_empty():
								alpha_proof_way = "befriend"
							if has_dreams:
								_bump_local_lesson(lessons_by_level, cur_level, "friend")
						if bool(social_step["waiting_cue"]):
							wait_key = "rhythm_cue"
		elif current_intent == "fight":
			var fight_r: Dictionary = _find_rival_by_id(stage, intent_rival_id)
			if fight_r.is_empty():
				current_intent = "idle"
			else:
				var frn: Node3D = _valid_node3d(fight_r.get("node"))
				if frn == null:
					current_intent = "idle"
				else:
					var dist_f: float = _flat_dist(cur_pos, frn.position)
					_ensure_wheel_mode(stage, "combat")
					var is_epic: bool = bool(fight_r.get("is_epic", false))
					var desired_gap: float = 3.9 if is_epic else RIVAL_FIGHT_DIST
					var spit_ready: bool = _is_attack_ready(stage, 2)
					if dist_f > (9.5 if spit_ready else desired_gap):
						world_wish = _dir_2d(cur_pos, frn.position)
						activity = "walk"
					else:
						activity = "fight"
						var acted: bool = _step_combat_action(
							stage,
							fight_r,
							cur_pos,
							dist_f,
							attacks_cfg,
							dna_by_source,
							game_state,
							nest_events,
							elapsed_sec,
							prev_tier,
							trace
						)
						if bool(fight_r.get("extinct", false)):
							encounters_won += 1
							var krn: Node3D = _valid_node3d(fight_r.get("node"))
							if krn != null and prev_rival_states.has(krn.get_instance_id()):
								(prev_rival_states[krn.get_instance_id()] as Dictionary)["extinct"] = true
							if bool(fight_r.get("is_alpha", false)) and alpha_proof_way.is_empty():
								alpha_proof_way = "hunt"
							if has_dreams:
								_bump_local_lesson(lessons_by_level, cur_level, "hunt")
						if not acted and dist_f <= desired_gap:
							if dodge_pending_id != 0:
								wait_key = "dodge_reaction"
							else:
								wait_key = "attack_cd"
						if dist_f > 2.8 and not spit_ready:
							world_wish = _dir_2d(cur_pos, frn.position)
		else:
			wander_angle += rng.randf_range(-0.18, 0.18)
			world_wish = Vector2.from_angle(wander_angle)
			activity = "walk"

		# Obstacle and deep-water avoidance using feelers.
		if world_wish.length_squared() > 0.001:
			var steered: Dictionary = _steer_around_solids(
				stage,
				island_script,
				cur_pos,
				world_wish.normalized(),
				feeler_lean,
				water_level,
				deep_limit
			)
			var steer_dir: Vector2 = steered["dir"] as Vector2
			feeler_lean = float(steered["lean"])
			touch_input.set("move_vector", _world_dir_to_stick(steer_dir, cur_yaw))
		else:
			touch_input.set("move_vector", Vector2.ZERO)

		# Stall recovery when trying to walk but position barely changes.
		if world_wish.length_squared() > 0.1:
			if not stall_check_pos.is_finite():
				stall_check_pos = cur_pos
				stall_timer = 0.0
			elif _flat_dist(cur_pos, stall_check_pos) > 1.2:
				stall_check_pos = cur_pos
				stall_timer = 0.0
			else:
				stall_timer += FIXED_DT
				if stall_timer > 2.8:
					stall_timer = 0.0
					stall_check_pos = cur_pos
					unblock_timer = 1.4
					var perp: Vector2 = Vector2(-world_wish.y, world_wish.x).normalized()
					unblock_dir = perp if rng.randf() < 0.5 else -perp
					_add_wait_reason(wait_reasons, "unblock", FIXED_DT)
		else:
			stall_timer = 0.0
			stall_check_pos = Vector3.INF

		# Step the stage at fixed dt.
		var dna_before_proc: int = _get_int(game_state, "dna_points", 0)
		stage.call("_process", FIXED_DT)
		elapsed_sec += FIXED_DT
		var cur_min: float = elapsed_sec / 60.0

		var post_player: Node3D = _valid_node3d(stage.get("_player"))
		var post_pos: Vector3 = post_player.position if post_player != null else cur_pos
		var step_dist: float = _flat_dist(prev_player_pos, post_pos)
		if step_dist < 15.0:
			distance_walked += step_dist

		# Detect death / fainting.
		var post_hp: float = _get_float(stage, "_player_hp", 100.0)
		var post_hunger: float = _get_float(stage, "_hunger", 100.0)
		if prev_hp < cur_max_hp * 0.65 and absf(post_hp - cur_max_hp * 0.75) < 1.5 and absf(post_hunger - 65.0) < 1.0 and post_hp > prev_hp + 5.0:
			deaths += 1
			encounters_lost += 1
			healing_at_nest = true
			if trace:
				print("[TRACE t=%.2fm] Faint/death #%d" % [cur_min, deaths])
		prev_hp = post_hp
		prev_player_pos = post_pos

		# Track activity time shares.
		match activity:
			"walk":
				time_walk += FIXED_DT
			"fight":
				time_fight += FIXED_DT
			"social":
				time_social += FIXED_DT
				if wait_key == "rhythm_cue":
					_add_wait_reason(wait_reasons, "rhythm_cue", FIXED_DT)
			"eat":
				time_eat += FIXED_DT
			_:
				time_wait += FIXED_DT
				_add_wait_reason(wait_reasons, wait_key, FIXED_DT)

		# Track brain steps and per-level cap reached timestamps.
		var post_brain: float = _get_float(stage, "_brain_progress", 0.0)
		var post_dna: int = _get_int(game_state, "dna_points", 0)
		var post_level: int = _get_brain_level(stage, has_dreams, post_brain, rules_script)
		var post_dream_due: bool = _is_dream_due(stage, has_dreams)
		var post_alpha_proof: bool = _get_bool(stage, "_alpha_proof", false)
		var post_instincts_n: int = _get_instincts(stage).size()

		for bs: float in BRAIN_STEPS:
			if float(brain_step_mins[bs]) < 0.0 and post_brain >= bs - 0.0005:
				brain_step_mins[bs] = cur_min
				if trace:
					print("[TRACE t=%.2fm] Brain reached %.0f%%" % [cur_min, bs * 100.0])

		if has_dreams:
			if post_dream_due and post_level < 4 and not level_cap_mins.has(post_level):
				level_cap_mins[post_level] = cur_min
				level_cap_dna[post_level] = post_dna
				if not level_dna_wait.has(post_level):
					level_dna_wait[post_level] = 0.0
				if trace:
					print("[TRACE t=%.2fm] Level %d cap reached (dna=%d, need=%d)" % [
						cur_min,
						post_level,
						post_dna,
						_get_dream_cost(rules_script, post_instincts_n),
					])
			if post_level >= 4 and post_brain >= proof_cap - 0.0005 and not level_cap_mins.has(4):
				level_cap_mins[4] = cur_min
				level_cap_dna[4] = post_dna
				level_dna_wait[4] = 0.0
				if trace:
					print("[TRACE t=%.2fm] Level 4 proof cap reached (dna=%d)" % [cur_min, post_dna])
			if not prev_alpha_proof and post_alpha_proof:
				alpha_proof_min = cur_min
				if alpha_proof_way.is_empty():
					alpha_proof_way = _infer_alpha_proof_way(nest_events, current_intent)
				if trace:
					print("[TRACE t=%.2fm] Alpha proof achieved (%s)!" % [cur_min, alpha_proof_way])
			_record_lessons_snapshot(stage, has_dreams, post_level, lessons_by_level)
		else:
			for lvl_idx: int in range(5):
				var cap_val: float = 0.2 * float(lvl_idx + 1)
				if not level_cap_mins.has(lvl_idx) and post_brain >= cap_val - 0.0005:
					level_cap_mins[lvl_idx] = cur_min
					level_cap_dna[lvl_idx] = post_dna
					level_dna_wait[lvl_idx] = 0.0

		# Track migration completions & DNA deltas.
		var dna_delta: int = post_dna - dna_before_proc
		var post_migrating: bool = _get_bool(stage, "_migration_active", false)
		var post_bones_n: int = _get_array_size(stage, "_bone_piles")
		var post_meat_n: int = _get_array_size(stage, "_meat_chunks")
		var post_wonders_n: int = _get_dict_size(stage, "_wonders_found")
		var post_friends_n: int = _get_array_size(stage, "_friends")
		var post_berry_cd: int = _count_cooling_berries(stage)
		var post_pollen_cd: int = _count_cooling_pollen(stage)
		var post_tier: int = _get_int(game_state, "creature_stay_tier", 1)
		var post_challenges_n: int = _count_completed_challenges(game_state)
		var post_social_score: int = _get_int(stage, "_social_score", 0)
		var post_visit_phase: int = int(visit_node.get("phase")) if visit_node != null else 0

		var attributed: int = 0
		if prev_migrating and not post_migrating:
			migration_mins.append(cur_min)
			if dna_delta > 0:
				var m_gain: int = mini(dna_delta, 35)
				_add_dna_src(dna_by_source, "migration", m_gain)
				attributed += m_gain
			if trace:
				print("[TRACE t=%.2fm] Migration #%d completed!" % [cur_min, migration_mins.size()])

		# Check dance completion.
		if post_social_score > prev_social_score and (prev_visit_phase >= 3 and prev_visit_phase <= 5 and post_visit_phase != prev_visit_phase):
			encounters_won += 1
			if dna_delta > attributed:
				var d_gain: int = mini(dna_delta - attributed, 45)
				_add_dna_src(dna_by_source, "dance", d_gain)
				attributed += d_gain
			if has_dreams:
				_bump_local_lesson(lessons_by_level, post_level, "dance")
			if trace:
				print("[TRACE t=%.2fm] Dance finished! brain=%.0f%% dna=%d" % [cur_min, post_brain * 100.0, post_dna])

		# Check rivals killed/allied during _process (packmate bites, poison, thorns).
		var post_rival_states: Dictionary = _snapshot_rivals(stage)
		for rid_v: Variant in prev_rival_states.keys():
			var rid_k: int = int(rid_v)
			if not post_rival_states.has(rid_k):
				continue
			var pr: Dictionary = prev_rival_states[rid_k] as Dictionary
			var cr: Dictionary = post_rival_states[rid_k] as Dictionary
			if not bool(pr["extinct"]) and bool(cr["extinct"]):
				var is_alpha: bool = bool(cr["is_alpha"])
				var is_epic: bool = bool(cr["is_epic"])
				var is_rogue: bool = bool(cr["is_rogue"])
				encounters_won += 1
				nest_events.append({
					"min": cur_min,
					"mode": "D",
					"role": str(cr["role"]),
					"name": str(cr["name"]),
				})
				if is_alpha and alpha_proof_way.is_empty():
					alpha_proof_way = "hunt"
				if has_dreams:
					_bump_local_lesson(lessons_by_level, post_level, "hunt")
				if dna_delta > attributed:
					var base_d: int = 75 if is_epic else (55 if (is_alpha or is_rogue) else 40)
					var d_part: int = mini(dna_delta - attributed, base_d)
					_add_dna_src(dna_by_source, "nest_defeat", d_part)
					attributed += d_part
					if is_alpha and post_tier > prev_tier and dna_delta > attributed:
						var ab: int = dna_delta - attributed
						_add_dna_src(dna_by_source, "alpha_bonus", ab)
						attributed += ab
				if trace:
					print("[TRACE t=%.2fm] Defeated %s (%s) brain=%.0f%%" % [
						cur_min, str(cr["name"]), str(cr["role"]), post_brain * 100.0
					])
			elif not bool(pr["allied"]) and bool(cr["allied"]):
				encounters_won += 1
				nest_events.append({
					"min": cur_min,
					"mode": "B",
					"role": str(cr["role"]),
					"name": str(cr["name"]),
				})
				if bool(cr["is_alpha"]) and alpha_proof_way.is_empty():
					alpha_proof_way = "befriend"
				if has_dreams:
					_bump_local_lesson(lessons_by_level, post_level, "friend")
				if trace:
					print("[TRACE t=%.2fm] Befriended %s (%s) brain=%.0f%%" % [
						cur_min, str(cr["name"]), str(cr["role"]), post_brain * 100.0
					])

		if dna_delta > attributed:
			var rem_dna: int = dna_delta - attributed
			if post_bones_n < prev_bones_n:
				var bone_gain: int = mini(rem_dna, 18 * (prev_bones_n - post_bones_n))
				_add_dna_src(dna_by_source, "bone_pile", bone_gain)
				rem_dna -= bone_gain
				if has_dreams:
					_bump_local_lesson(lessons_by_level, post_level, "fossil")
				if trace:
					print("[TRACE t=%.2fm] Found fossil bone pile (%d left) brain=%.0f%%" % [
						cur_min, post_bones_n, post_brain * 100.0
					])
			if rem_dna > 0 and post_wonders_n > prev_wonders_n:
				var w_gain: int = mini(rem_dna, 55 * (post_wonders_n - prev_wonders_n))
				_add_dna_src(dna_by_source, "wonder", w_gain)
				rem_dna -= w_gain
				if has_dreams:
					_bump_local_lesson(lessons_by_level, post_level, "wonder")
			if rem_dna > 0 and post_berry_cd > prev_berry_cd:
				var b_gain: int = mini(rem_dna, 8 * (post_berry_cd - prev_berry_cd))
				_add_dna_src(dna_by_source, "berry", b_gain)
				rem_dna -= b_gain
			if rem_dna > 0 and (post_meat_n < prev_meat_n or (post_hunger > cur_hunger + 38.0 and cur_diet != "herbivore")):
				var mt_gain: int = mini(rem_dna, 12 * maxi(1, prev_meat_n - post_meat_n))
				_add_dna_src(dna_by_source, "meat", mt_gain)
				rem_dna -= mt_gain
			if rem_dna > 0 and post_pollen_cd > prev_pollen_cd:
				var p_gain: int = mini(rem_dna, 12 * (post_pollen_cd - prev_pollen_cd))
				_add_dna_src(dna_by_source, "pollen", p_gain)
				rem_dna -= p_gain
			if rem_dna > 0 and post_friends_n > prev_friends_n:
				_add_dna_src(dna_by_source, "trace", rem_dna)
				rem_dna = 0
			if rem_dna > 0 and post_challenges_n > prev_challenges_n:
				var c_gain: int = mini(rem_dna, 60 * (post_challenges_n - prev_challenges_n))
				_add_dna_src(dna_by_source, "challenge", c_gain)
				rem_dna -= c_gain
			if rem_dna > 0:
				_add_dna_src(dna_by_source, "other", rem_dna)

		prev_brain = post_brain
		prev_migrating = post_migrating
		prev_alpha_proof = post_alpha_proof
		prev_bones_n = post_bones_n
		prev_meat_n = post_meat_n
		prev_wonders_n = post_wonders_n
		prev_friends_n = post_friends_n
		prev_berry_cd = post_berry_cd
		prev_pollen_cd = post_pollen_cd
		prev_rival_states = post_rival_states
		prev_tier = post_tier
		prev_challenges_n = post_challenges_n
		prev_social_score = post_social_score
		prev_visit_phase = post_visit_phase

		if trace and elapsed_sec >= next_trace_sec:
			next_trace_sec += TRACE_INTERVAL_SEC
			print("[TRACE t=%.2fm] L%d brain=%.0f%% dreams=%d dna=%d hp=%.0f%% hunger=%.0f%% intent=%s pos=(%.0f,%.0f) nests=%d bones=%d" % [
				cur_min,
				post_level,
				post_brain * 100.0,
				post_instincts_n,
				post_dna,
				(post_hp / cur_max_hp) * 100.0,
				post_hunger,
				current_intent,
				post_pos.x,
				post_pos.z,
				nest_events.size(),
				post_bones_n,
			])

		# STUCK after 6 minutes without brain progress, dream or DNA gain.
		var progressed: bool = (
			post_brain > baseline_brain + 0.0005
			or post_instincts_n > baseline_dreams
			or post_dna > baseline_dna
		)
		if progressed:
			last_progress_sec = elapsed_sec
			if post_brain > baseline_brain:
				baseline_brain = post_brain
			if post_instincts_n > baseline_dreams:
				baseline_dreams = post_instincts_n
			if post_dna > baseline_dna:
				baseline_dna = post_dna
		elif elapsed_sec - last_progress_sec >= STUCK_TIMEOUT_SEC:
			stuck = true
			stuck_goal = _call_next_goal(stage)
			stuck_reason = "no_brain_dream_or_dna_6m(L%d,intent=%s,dream_due=%s,mig=%s,hp=%.0f%%,hunger=%.0f%%,pos=%.0f,%.0f)" % [
				post_level,
				current_intent,
				str(post_dream_due),
				str(post_migrating),
				(post_hp / cur_max_hp) * 100.0,
				post_hunger,
				post_pos.x,
				post_pos.z,
			]
			print("STUCK [run=%d t=%.2fm L%d brain=%.0f%% dreams=%d dna=%d nests=%d bones=%d intent=%s goal=\"%s\" reason=%s]" % [
				run_num,
				cur_min,
				post_level,
				post_brain * 100.0,
				post_instincts_n,
				post_dna,
				nest_events.size(),
				post_bones_n,
				current_intent,
				stuck_goal,
				stuck_reason,
			])
			break

		if elapsed_sec / 60.0 >= max_min:
			break

		if step > 0 and step % YIELD_EVERY_STEPS == 0:
			await process_frame

	var final_brain: float = _get_float(stage, "_brain_progress", 0.0) if is_instance_valid(stage) else 0.0
	var final_dna: int = _get_int(game_state, "dna_points", 0)
	var final_goal: String = _call_next_goal(stage) if is_instance_valid(stage) else ""
	var final_social: int = _get_int(stage, "_social_score", 0) if is_instance_valid(stage) else 0
	var final_combat: int = _get_int(stage, "_combat_score", 0) if is_instance_valid(stage) else 0
	if is_instance_valid(stage) and has_dreams:
		var end_lvl: int = _get_brain_level(stage, has_dreams, final_brain, rules_script)
		_record_lessons_snapshot(stage, has_dreams, end_lvl, lessons_by_level)

	touch_input.set("move_vector", Vector2.ZERO)
	if is_instance_valid(stage):
		stage.queue_free()
	await process_frame

	var total_time: float = maxf(0.0001, time_walk + time_fight + time_social + time_eat + time_wait + editor_time_sec)
	return {
		"run": run_num,
		"seed": run_seed,
		"style": style,
		"has_dreams": has_dreams,
		"elapsed_min": elapsed_sec / 60.0,
		"reached_complete": reached_complete,
		"stuck": stuck,
		"stuck_goal": stuck_goal if stuck else final_goal,
		"stuck_reason": stuck_reason,
		"final_brain": final_brain,
		"final_dna": final_dna,
		"final_social": final_social,
		"final_combat": final_combat,
		"brain_step_mins": brain_step_mins,
		"migration_mins": migration_mins,
		"nest_events": nest_events,
		"dream_events": dream_events,
		"level_cap_mins": level_cap_mins,
		"level_cap_dna": level_cap_dna,
		"level_dna_wait": level_dna_wait,
		"lessons_by_level": lessons_by_level,
		"alpha_proof_min": alpha_proof_min,
		"alpha_proof_way": alpha_proof_way,
		"dna_by_source": dna_by_source,
		"deaths": deaths,
		"encounters_won": encounters_won,
		"encounters_lost": encounters_lost,
		"encounters_fled": encounters_fled,
		"distance": distance_walked,
		"editor_visits": editor_visits,
		"wait_reasons": wait_reasons,
		"share_walk": time_walk / total_time,
		"share_fight": time_fight / total_time,
		"share_social": time_social / total_time,
		"share_eat": time_eat / total_time,
		"share_wait": time_wait / total_time,
		"share_editor": editor_time_sec / total_time,
	}


func _choose_plan(
	stage: Node3D,
	game_state: Node,
	style: String,
	skill: float,
	pos: Vector3,
	hp: float,
	max_hp: float,
	hunger: float,
	diet: String,
	dna: int,
	cur_level: int,
	migrating: bool,
	dream_due: bool,
	next_dream_cost: int,
	alpha_proof: bool,
	has_dreams: bool,
	was_healing: bool,
	wonder_spots: Array[Vector3],
	pack_max: int,
	mate_cost: int,
	nest_range: float,
	instincts: Array[String],
	rules_script: Script,
	wild_life_script: Script,
	continent_script: Script,
	island_script: Script,
	lessons_by_level: Dictionary,
	rng: RandomNumberGenerator
) -> Dictionary:
	var hp_ratio: float = hp / maxf(1.0, max_hp)
	var nest_pos: Vector3 = _get_vec3(stage, "_nest_pos", Vector3.ZERO)
	var pack_n: int = _get_array_size(stage, "_packmates")
	var need_alpha_proof: bool = has_dreams and cur_level >= 4 and not alpha_proof
	var can_afford_mate: bool = (
		pack_n < pack_max
		and dna >= mate_cost
		and (not dream_due or dna - mate_cost >= next_dream_cost or need_alpha_proof)
		and (style != "rusher" or dna >= mate_cost + 20 or need_alpha_proof)
	)
	var call_mate: bool = can_afford_mate and _flat_dist(pos, nest_pos) <= nest_range

	# Retreat below 30% health and stay healing until strictly above 80%.
	var healing: bool = false
	if was_healing and hp_ratio <= HEAL_DONE_RATIO:
		healing = true
	elif hp_ratio < HEAL_START_RATIO:
		healing = true
	if healing:
		return {"intent": "heal", "pos": nest_pos, "rival_id": 0, "healing": true, "call_mate": call_mate}

	# Priority: critical hunger food.
	if hunger < HUNGER_CRITICAL_THRESHOLD:
		var food_pos: Vector3 = _find_nearest_food(stage, pos, diet)
		if food_pos.is_finite():
			return {"intent": "eat", "pos": food_pos, "rival_id": 0, "healing": false, "call_mate": call_mate}

	# Active NestVisit dance invitation.
	var visit_node: Node = stage.get("_visit") as Node
	if visit_node != null and (style != "hunter"):
		var vp: int = int(visit_node.get("phase"))
		if (style != "rusher" and vp >= 1 and vp <= 5) or (style == "rusher" and vp >= 2 and vp <= 5):
			return {"intent": "dance_visit", "pos": pos, "rival_id": 0, "healing": false, "call_mate": call_mate}

	# Active migration beacon (mandatory before the next dream on the new stage).
	if migrating and (has_dreams or style != "rusher"):
		var mig_t: Vector3 = _get_vec3(stage, "_migration_target", nest_pos)
		return {"intent": "migrate", "pos": mig_t, "rival_id": 0, "healing": false, "call_mate": call_mate}

	# When dream is due and we have enough DNA, walk to the nest to hold it.
	if has_dreams and dream_due and not migrating and dna >= next_dream_cost:
		return {"intent": "dream", "pos": nest_pos, "rival_id": 0, "healing": false, "call_mate": call_mate}

	# Non-critical eating when hungry.
	if hunger < HUNGER_EAT_THRESHOLD and (style != "rusher" or need_alpha_proof):
		var hungry_food: Vector3 = _find_nearest_food(stage, pos, diet)
		if hungry_food.is_finite() and _flat_dist(pos, hungry_food) < 48.0:
			return {"intent": "eat", "pos": hungry_food, "rival_id": 0, "healing": false, "call_mate": call_mate}

	var cur_speed: float = _estimate_speed(stage, instincts)
	var farming_dna: bool = has_dreams and dream_due and not migrating and dna < next_dream_cost

	# In the last level seek an alpha; prepare first if weak.
	if need_alpha_proof:
		var alpha_plan: Dictionary = _choose_alpha_plan(
			stage,
			style,
			pos,
			hp,
			max_hp,
			hp_ratio,
			hunger,
			diet,
			dna,
			pack_n,
			pack_max,
			mate_cost,
			nest_pos,
			cur_speed,
			cur_level,
			instincts,
			rules_script,
			wild_life_script
		)
		if not alpha_plan.is_empty():
			alpha_plan["call_mate"] = call_mate
			return alpha_plan

	var candidates: Array[Dictionary] = []

	# 1. Fossils (bone piles).
	var bone_pos: Vector3 = _find_nearest_bone(stage, pos)
	if bone_pos.is_finite():
		var b_dist: float = _flat_dist(pos, bone_pos)
		var b_time: float = maxf(1.5, b_dist / cur_speed + 2.0)
		var b_val: float = 15.0 if farming_dna else _lesson_value(stage, rules_script, lessons_by_level, cur_level, "fossil", 1.0)
		var b_bonus: float = _style_bonus(style, "fossil", farming_dna)
		candidates.append({
			"intent": "bone",
			"pos": bone_pos,
			"rival_id": 0,
			"score": (b_val / b_time) * b_bonus,
		})

	# 2. Wonders.
	var wonder_pos: Vector3 = _find_nearest_wonder(stage, wonder_spots, pos)
	if wonder_pos.is_finite():
		var w_dist: float = _flat_dist(pos, wonder_pos)
		var w_time: float = maxf(2.0, w_dist / cur_speed + 2.5)
		var w_val: float = 45.0 if farming_dna else _lesson_value(stage, rules_script, lessons_by_level, cur_level, "wonder", 1.0)
		var w_bonus: float = _style_bonus(style, "wonder", farming_dna)
		candidates.append({
			"intent": "wonder",
			"pos": wonder_pos,
			"rival_id": 0,
			"score": (w_val / w_time) * w_bonus,
		})

	# 3. Reachable guest nests / traces for dances.
	if visit_node != null and visit_node.has_method("can_invite") and bool(visit_node.call("can_invite")) and style != "hunter":
		var trace_pick: Dictionary = _find_nearest_invitable_trace(stage, pos, 110.0)
		if not trace_pick.is_empty():
			var tpos: Vector3 = trace_pick["pos"] as Vector3
			var t_dist: float = _flat_dist(pos, tpos)
			var exp_hearts: float = 1.0 + skill * 1.5
			var t_time: float = maxf(4.0, t_dist / cur_speed + 18.0)
			var dance_heart: float = _const_float(rules_script.get_script_constant_map(), "DANCE_HEART", 0.008) if rules_script != null else 0.008
			var t_val: float = (10.0 + 10.0 * exp_hearts) if farming_dna else (_lesson_value(stage, rules_script, lessons_by_level, cur_level, "dance", 1.0) + exp_hearts * dance_heart)
			var t_bonus: float = _style_bonus(style, "dance", farming_dna)
			candidates.append({
				"intent": "dance_greet",
				"pos": tpos,
				"rival_id": 0,
				"trace_id": str(trace_pick["id"]),
				"score": (t_val / t_time) * t_bonus,
			})

	# 4. Island rivals: befriend, hunt, and duel.
	var live_island_rivals: int = 0
	var rivals_v: Variant = stage.get("_rivals")
	if rivals_v is Array:
		for r_v: Variant in (rivals_v as Array):
			if not (r_v is Dictionary):
				continue
			var r: Dictionary = r_v as Dictionary
			if bool(r.get("extinct", false)) or bool(r.get("allied", false)):
				continue
			var rn: Node3D = _valid_node3d(r.get("node"))
			if rn == null:
				continue
			var is_epic: bool = bool(r.get("is_epic", false))
			var is_alpha: bool = bool(r.get("is_alpha", false))
			var is_rogue: bool = bool(r.get("is_rogue", false))
			if not is_epic:
				live_island_rivals += 1
			var r_dist: float = _flat_dist(pos, rn.position)
			var rid: int = rn.get_instance_id()
			var r_diet: String = str(r.get("diet", "herbivore"))
			var factor: float = 1.0
			if rules_script != null:
				var rc: Dictionary = rules_script.get_script_constant_map()
				if is_epic:
					factor = _const_float(rc, "GIANT_LESSON", 2.0)
				elif is_alpha or is_rogue:
					factor = _const_float(rc, "SPECIAL_LESSON", 1.4)
			elif is_epic:
				factor = 2.0
			elif is_alpha or is_rogue:
				factor = 1.4

			# Duel option (only non-alpha, non-epic, not yet duelled).
			var can_duel_r: bool = (not bool(r.get("duelled", false)) and not is_alpha and not is_epic and hp_ratio >= 0.40)
			if can_duel_r and stage.get("_tap") != null:
				var duel_time: float = maxf(4.0, r_dist / cur_speed + 14.0)
				var win_p: float = 0.50 + skill * 0.35
				var duel_val: float = (8.0 + 17.0 * win_p) if farming_dna else _lesson_value(stage, rules_script, lessons_by_level, cur_level, "duel", 1.0)
				var duel_bonus: float = _style_bonus(style, "duel", farming_dna)
				candidates.append({
					"intent": "duel",
					"pos": rn.position,
					"rival_id": rid,
					"score": (duel_val / duel_time) * duel_bonus,
				})

			# Befriend option (skip epics).
			if not is_epic:
				var song_t: float = _estimate_song_time(r, cur_level, stage, rules_script, instincts)
				var b_total_t: float = maxf(4.0, r_dist / cur_speed + song_t)
				var f_dna: float = 60.0 if (is_alpha or is_rogue) else 35.0
				var f_val: float = f_dna if farming_dna else _lesson_value(stage, rules_script, lessons_by_level, cur_level, "friend", factor)
				var f_bonus: float = _style_bonus(style, "friend", farming_dna)
				if r_diet == "carnivore" and style == "social":
					f_bonus *= 0.72
				if float(r.get("ally_progress", 0.0)) > 1.0:
					f_bonus *= 1.25
				if is_alpha and not need_alpha_proof and style != "hunter":
					f_bonus *= 0.65
				candidates.append({
					"intent": "befriend",
					"pos": rn.position,
					"rival_id": rid,
					"score": (f_val / b_total_t) * f_bonus,
				})

			# Hunt option (avoid clearly lost fights).
			var est_fight: Dictionary = _estimate_fight(stage, r, instincts)
			var fight_t: float = float(est_fight["time"])
			var dmg_taken: float = float(est_fight["dmg_taken"])
			var safe_hp: float = hp * (0.72 if is_epic else 0.85)
			if not (is_epic and style != "hunter" and not farming_dna) and dmg_taken <= safe_hp and fight_t < 90.0:
				var h_total_t: float = maxf(4.0, r_dist / cur_speed + fight_t)
				var h_dna: float = 75.0 if is_epic else (55.0 if (is_alpha or is_rogue) else 40.0)
				var h_val: float = h_dna if farming_dna else _lesson_value(stage, rules_script, lessons_by_level, cur_level, "hunt", factor)
				var h_bonus: float = _style_bonus(style, "hunt", farming_dna)
				var health_mult: float = clampf(1.0 - (dmg_taken / maxf(1.0, hp)) * 0.55, 0.35, 1.0)
				if float(r.get("hp", 1.0)) < float(r.get("max_hp", 1.0)) * 0.85:
					h_bonus *= 1.25
				candidates.append({
					"intent": "fight",
					"pos": rn.position,
					"rival_id": rid,
					"score": (h_val / h_total_t) * h_bonus * health_mult,
				})

	# 5. Nearby undiscovered biome as its own goal.
	var near_biome_pos: Vector3 = _find_undiscovered_biome_spot(stage, continent_script, island_script, pos, 180.0)
	if near_biome_pos.is_finite():
		var bm_dist: float = _flat_dist(pos, near_biome_pos)
		var bm_time: float = maxf(2.0, bm_dist / cur_speed + 2.0)
		var bm_val: float = 4.0 if farming_dna else _lesson_value(stage, rules_script, lessons_by_level, cur_level, "biome", 1.0)
		var bm_bonus: float = _style_bonus(style, "biome", farming_dna)
		candidates.append({
			"intent": "biome",
			"pos": near_biome_pos,
			"rival_id": 0,
			"score": (bm_val / bm_time) * bm_bonus,
		})

	# 6. Wild animals of the far land when the island is empty (or options are weak).
	if live_island_rivals == 0 or candidates.is_empty():
		var wild_pick: Dictionary = _find_wild_meeting(stage, wild_life_script, pos, false, 8)
		if not wild_pick.is_empty():
			var wpos: Vector3 = wild_pick["pos"] as Vector3
			var wl_dist: float = _flat_dist(pos, wpos)
			var wl_time: float = maxf(6.0, wl_dist / cur_speed + 16.0)
			var wl_role: String = str(wild_pick["role"])
			var wl_kind: String = "hunt" if style == "hunter" else "friend"
			var wl_val: float = (55.0 if wl_role == "alpha" or wl_role == "rogue" else 38.0) if farming_dna else _lesson_value(stage, rules_script, lessons_by_level, cur_level, wl_kind, 1.4 if (wl_role == "alpha" or wl_role == "rogue") else 1.0)
			candidates.append({
				"intent": "wild",
				"pos": wpos,
				"rival_id": 0,
				"score": (wl_val / wl_time) * _style_bonus(style, wl_kind, farming_dna),
			})

	# Pick highest value-per-time candidate.
	if not candidates.is_empty():
		var best: Dictionary = candidates[0]
		var best_score: float = float(best["score"])
		for cand: Dictionary in candidates:
			var sc: float = float(cand["score"])
			if sc > best_score:
				best_score = sc
				best = cand

		# Detour slightly through an undiscovered biome if one lies right on the way.
		var best_intent: String = str(best["intent"])
		var best_pos: Vector3 = best["pos"] as Vector3
		if best_intent != "biome" and not farming_dna and _flat_dist(pos, best_pos) > 35.0:
			var on_way: Vector3 = _find_biome_on_way(stage, continent_script, island_script, pos, best_pos, 30.0)
			if on_way.is_finite():
				return {"intent": "biome", "pos": on_way, "rival_id": 0, "healing": false, "call_mate": call_mate}

		var out: Dictionary = {
			"intent": best_intent,
			"pos": best_pos,
			"rival_id": int(best["rival_id"]),
			"healing": false,
			"call_mate": call_mate,
		}
		if best.has("trace_id"):
			out["trace_id"] = str(best["trace_id"])
		return out

	# Fallback roam toward far land wild animal if possible.
	var any_wild: Dictionary = _find_wild_meeting(stage, wild_life_script, pos, false, 12)
	if not any_wild.is_empty():
		return {"intent": "wild", "pos": any_wild["pos"] as Vector3, "rival_id": 0, "healing": false, "call_mate": call_mate}

	var fallback_angle: float = rng.randf_range(0.0, TAU)
	var roam: Vector3 = pos + Vector3(cos(fallback_angle) * 20.0, 0.0, sin(fallback_angle) * 20.0)
	return {"intent": "idle", "pos": roam, "rival_id": 0, "healing": false, "call_mate": call_mate}


func _choose_alpha_plan(
	stage: Node3D,
	style: String,
	pos: Vector3,
	hp: float,
	_max_hp: float,
	hp_ratio: float,
	hunger: float,
	diet: String,
	dna: int,
	pack_n: int,
	pack_max: int,
	mate_cost: int,
	nest_pos: Vector3,
	cur_speed: float,
	cur_level: int,
	instincts: Array[String],
	rules_script: Script,
	wild_life_script: Script
) -> Dictionary:
	var prefer_hunt: bool = (style == "hunter" or style == "rusher")
	if style == "mixed":
		prefer_hunt = false

	# If weak, eat, heal to >80%, and grow pack before facing an alpha.
	var need_heal: bool = hp_ratio <= (HEAL_DONE_RATIO if prefer_hunt else 0.60)
	if hunger < 48.0:
		var food_pos: Vector3 = _find_nearest_food(stage, pos, diet)
		if food_pos.is_finite():
			return {"intent": "eat", "pos": food_pos, "rival_id": 0, "healing": false}
	if need_heal:
		return {"intent": "heal", "pos": nest_pos, "rival_id": 0, "healing": true}
	if pack_n < pack_max and dna >= mate_cost:
		return {"intent": "heal", "pos": nest_pos, "rival_id": 0, "healing": false}

	var best_alpha: Dictionary = {}
	var best_dist: float = INF
	var rivals_v: Variant = stage.get("_rivals")
	if rivals_v is Array:
		for r_v: Variant in (rivals_v as Array):
			if not (r_v is Dictionary):
				continue
			var r: Dictionary = r_v as Dictionary
			if bool(r.get("extinct", false)) or bool(r.get("allied", false)) or not bool(r.get("is_alpha", false)):
				continue
			var rn: Node3D = _valid_node3d(r.get("node"))
			if rn == null:
				continue
			var d: float = _flat_dist(pos, rn.position)
			if d < best_dist:
				best_dist = d
				best_alpha = r

	if not best_alpha.is_empty():
		var an: Node3D = _valid_node3d(best_alpha.get("node"))
		if an != null:
			var want_fight: bool = prefer_hunt
			if style == "mixed":
				var est_f: Dictionary = _estimate_fight(stage, best_alpha, instincts)
				var song_t: float = _estimate_song_time(best_alpha, cur_level, stage, rules_script, instincts)
				want_fight = (float(est_f["dmg_taken"]) < hp * 0.72 and float(est_f["time"]) < song_t)
			if want_fight:
				var check_f: Dictionary = _estimate_fight(stage, best_alpha, instincts)
				if float(check_f["dmg_taken"]) > hp * 0.90:
					# Fall back to befriending if the fight looks lost.
					want_fight = false
			return {
				"intent": "fight" if want_fight else "befriend",
				"pos": an.position,
				"rival_id": an.get_instance_id(),
				"healing": false,
			}

	var wild_alpha: Dictionary = _find_wild_meeting(stage, wild_life_script, pos, true, 12)
	if not wild_alpha.is_empty():
		var aw_pos: Vector3 = wild_alpha["pos"] as Vector3
		if _flat_dist(pos, aw_pos) / maxf(4.0, cur_speed) < 260.0:
			return {"intent": "wild", "pos": aw_pos, "rival_id": 0, "healing": false}
	return {}


func _choose_duel_move(duel_node: Node, duel_rules_script: Script, skill: float, rng: RandomNumberGenerator) -> int:
	var tell_v: Variant = duel_node.get("tell")
	if not (tell_v is Array) or (tell_v as Array).is_empty() or duel_rules_script == null:
		return rng.randi_range(0, 3)
	var tell_arr: Array = tell_v as Array
	var primary: String = str(tell_arr[0])
	var secondary: String = str(tell_arr[1]) if tell_arr.size() > 1 else primary
	var target_move: String = primary
	if rng.randf() > 0.60 + skill * 0.25:
		target_move = secondary
	var beats_v: Variant = duel_rules_script.get_script_constant_map().get("BEATS", {})
	if beats_v is Dictionary:
		var beats: Dictionary = beats_v as Dictionary
		for move_id_v: Variant in beats.keys():
			if str(beats[move_id_v]) == target_move:
				var idx: int = DUEL_MOVE_IDS.find(str(move_id_v))
				if idx >= 0:
					return idx
	return rng.randi_range(0, 3)


func _estimate_speed(stage: Node3D, instincts: Array[String]) -> float:
	var stats_v: Variant = stage.get("_stats")
	var speed_stat: float = float((stats_v as Dictionary).get("speed", 1.0)) if stats_v is Dictionary else 1.0
	var spd: float = 8.0 + clampf(speed_stat, 0.0, 8.0) * 0.55
	if instincts.has("legs"):
		spd *= 1.10
	return maxf(5.0, spd)


func _estimate_song_time(r: Dictionary, cur_level: int, stage: Node3D, rules_script: Script, instincts: Array[String]) -> float:
	var rem_prog: float = maxf(0.0, 100.0 - float(r.get("ally_progress", 0.0)))
	if rem_prog <= 0.0:
		return 1.0
	var stats_v: Variant = stage.get("_stats")
	var stats: Dictionary = stats_v as Dictionary if stats_v is Dictionary else {}
	var avg_social: float = (
		float(stats.get("sing", 1))
		+ float(stats.get("dance", 0))
		+ float(stats.get("charm", 0))
		+ float(stats.get("pose", 0))
	) * 0.25
	var gain_per_cue: float = 16.0 + avg_social * 3.5
	if instincts.has("voice"):
		gain_per_cue *= 1.25
	if rules_script != null:
		gain_per_cue *= maxf(0.25, float(rules_script.call("song_gain", cur_level)))
	var cues: float = ceilf(rem_prog / maxf(4.0, gain_per_cue))
	return maxf(3.0, cues * 2.6 + 1.5)


func _estimate_fight(stage: Node3D, r: Dictionary, instincts: Array[String]) -> Dictionary:
	var stats_v: Variant = stage.get("_stats")
	var stats: Dictionary = stats_v as Dictionary if stats_v is Dictionary else {}
	var p_dps: float = (
		(20.0 + float(stats.get("bite", 0)) * 6.0) / 0.50
		+ (13.0 + float(stats.get("strike", 0)) * 6.0) / 0.80
		+ (9.0 + float(stats.get("spit", 0)) * 5.0) / 1.40
		+ (15.0 + float(stats.get("charge", 0)) * 6.0) / 2.40
	) * 0.55
	if instincts.has("jaws"):
		p_dps *= 1.20
	var pack_n: int = _get_array_size(stage, "_packmates")
	var pack_dps: float = float(pack_n) * 7.5 * (1.60 if instincts.has("pack") else 1.0)
	var total_dps: float = maxf(10.0, p_dps + pack_dps)

	var r_hp: float = maxf(1.0, float(r.get("hp", 380.0)))
	var r_dmg: float = maxf(1.0, float(r.get("attack_dmg", 14.0)))
	if instincts.has("calm"):
		r_dmg *= 0.80
	var r_dps: float = r_dmg / 2.6
	var fight_time: float = r_hp / total_dps
	return {"time": fight_time, "dmg_taken": fight_time * r_dps}


func _lesson_value(stage: Node3D, rules_script: Script, lessons_by_level: Dictionary, cur_level: int, kind: String, factor: float) -> float:
	var times: int = 0
	var raw_lessons: Variant = stage.get("_lessons")
	if raw_lessons is Dictionary:
		times = int((raw_lessons as Dictionary).get(kind, 0))
	elif lessons_by_level.has(cur_level):
		times = int((lessons_by_level[cur_level] as Dictionary).get(kind, 0))
	if rules_script != null:
		return maxf(0.002, float(rules_script.call("lesson", kind, times, factor)))
	return 0.05 * factor


func _style_bonus(style: String, kind: String, farming_dna: bool) -> float:
	var bonus: float = 1.0
	match style:
		"social":
			match kind:
				"friend":
					bonus = 1.45
				"dance":
					bonus = 1.40
				"duel":
					bonus = 1.20
				"hunt":
					bonus = 0.55
				"wonder":
					bonus = 1.05
		"hunter":
			match kind:
				"hunt":
					bonus = 1.50
				"duel":
					bonus = 1.15
				"friend":
					bonus = 0.55
				"dance":
					bonus = 0.50
		"explorer":
			match kind:
				"wonder":
					bonus = 1.55
				"fossil":
					bonus = 1.45
				"biome":
					bonus = 1.65
				"dance":
					bonus = 1.20
				"hunt":
					bonus = 0.85
		"rusher":
			match kind:
				"fossil":
					bonus = 1.20
				"friend":
					bonus = 1.10
				"hunt":
					bonus = 1.05
				"biome":
					bonus = 0.90
	if farming_dna and kind == "biome":
		bonus *= 0.25
	return bonus


func _pick_dream_instinct(options: Array[String], style: String) -> String:
	if options.is_empty():
		return ""
	if style == "rusher":
		return options[0]
	var prefs_v: Variant = INSTINCT_PREFS.get(style, [])
	if prefs_v is Array:
		for pref_v: Variant in (prefs_v as Array):
			var pid: String = str(pref_v)
			if options.has(pid):
				return pid
	return options[0]


func _find_nearest_invitable_trace(stage: Node3D, pos: Vector3, max_dist: float) -> Dictionary:
	var traces_v: Variant = stage.get("_traces")
	if traces_v == null or not (traces_v is Node):
		return {}
	var traces: Node = traces_v as Node
	var walkers_v: Variant = traces.get("walkers")
	var away_v: Variant = traces.get("away")
	var away: Dictionary = away_v as Dictionary if away_v is Dictionary else {}
	if not (walkers_v is Array):
		return {}
	var friends_v: Variant = stage.get("_friends")
	var friends: Array = friends_v as Array if friends_v is Array else []
	var today: int = int(Time.get_unix_time_from_system() / 86400.0)

	var best: Dictionary = {}
	var best_d: float = max_dist
	for w_v: Variant in (walkers_v as Array):
		if not (w_v is Dictionary):
			continue
		var w: Dictionary = w_v as Dictionary
		var wid: String = str(w.get("id", ""))
		if wid.is_empty() or away.has(wid):
			continue
		var met_today: bool = false
		for f_v: Variant in friends:
			if f_v is Dictionary and str((f_v as Dictionary).get("id", "")) == wid and int((f_v as Dictionary).get("day", -1)) == today:
				met_today = true
				break
		if met_today:
			continue
		var wn: Node3D = _valid_node3d(w.get("node"))
		if wn == null or not wn.visible:
			continue
		var d: float = _flat_dist(pos, wn.position)
		if d < best_d:
			best_d = d
			best = {"id": wid, "pos": wn.position}
	return best


func _find_trace_pos_by_id(stage: Node3D, trace_id: String) -> Vector3:
	if trace_id.is_empty():
		return Vector3.INF
	var traces_v: Variant = stage.get("_traces")
	if traces_v == null or not (traces_v is Node):
		return Vector3.INF
	var walkers_v: Variant = (traces_v as Node).get("walkers")
	if not (walkers_v is Array):
		return Vector3.INF
	for w_v: Variant in (walkers_v as Array):
		if w_v is Dictionary and str((w_v as Dictionary).get("id", "")) == trace_id:
			var wn: Node3D = _valid_node3d((w_v as Dictionary).get("node"))
			if wn != null:
				return wn.position
	return Vector3.INF


func _find_undiscovered_biome_spot(stage: Node3D, continent_script: Script, island_script: Script, pos: Vector3, max_dist: float) -> Vector3:
	if continent_script == null and island_script == null:
		return Vector3.INF
	var disc_v: Variant = stage.get("_discovered_biomes")
	var disc: Dictionary = disc_v as Dictionary if disc_v is Dictionary else {}
	var best: Vector3 = Vector3.INF
	var best_d: float = max_dist
	for ring: int in range(1, 5):
		var rad: float = float(ring) * (max_dist * 0.25)
		var steps: int = 8 + ring * 4
		for k: int in range(steps):
			var a: float = TAU * float(k) / float(steps)
			var sx: float = pos.x + cos(a) * rad
			var sz: float = pos.z + sin(a) * rad
			var sh: float = float(island_script.call("sample_height", sx, sz)) if island_script != null else 1.5
			if sh < 0.8:
				continue
			var b_id: int = int(island_script.call("sample_biome", sx, sz, sh)) if island_script != null else int(continent_script.call("biome", sx, sz))
			if disc.has(b_id):
				continue
			var d: float = _flat_dist(pos, Vector3(sx, sh, sz))
			if d < best_d:
				best_d = d
				best = Vector3(sx, sh, sz)
	return best


func _find_biome_on_way(stage: Node3D, continent_script: Script, island_script: Script, from_pos: Vector3, to_pos: Vector3, max_detour: float) -> Vector3:
	if continent_script == null and island_script == null:
		return Vector3.INF
	var disc_v: Variant = stage.get("_discovered_biomes")
	var disc: Dictionary = disc_v as Dictionary if disc_v is Dictionary else {}
	var line: Vector2 = Vector2(to_pos.x - from_pos.x, to_pos.z - from_pos.z)
	var line_len: float = line.length()
	if line_len < 25.0:
		return Vector3.INF
	var dir: Vector2 = line / line_len
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	for frac: float in [0.3, 0.5, 0.7]:
		for side: float in [0.0, -max_detour * 0.6, max_detour * 0.6]:
			var sx: float = from_pos.x + dir.x * line_len * frac + perp.x * side
			var sz: float = from_pos.z + dir.y * line_len * frac + perp.y * side
			var sh: float = float(island_script.call("sample_height", sx, sz)) if island_script != null else 1.5
			if sh < 0.8:
				continue
			var b_id: int = int(island_script.call("sample_biome", sx, sz, sh)) if island_script != null else int(continent_script.call("biome", sx, sz))
			if not disc.has(b_id):
				return Vector3(sx, sh, sz)
	return Vector3.INF


func _find_wild_meeting(stage: Node3D, wild_life_script: Script, pos: Vector3, alpha_only: bool, max_rings: int) -> Dictionary:
	if wild_life_script == null:
		return {}
	var cell_size: float = _const_float(wild_life_script.get_script_constant_map(), "CELL", 190.0)
	var life_v: Variant = stage.get("_life")
	var fates: Dictionary = {}
	if life_v != null and life_v is RefCounted:
		var fv: Variant = (life_v as RefCounted).get("fates")
		if fv is Dictionary:
			fates = fv as Dictionary
	var base: Vector2i = Vector2i(floori(pos.x / cell_size), floori(pos.z / cell_size))
	var best: Dictionary = {}
	var best_d: float = INF
	for dz: int in range(-max_rings, max_rings + 1):
		for dx: int in range(-max_rings, max_rings + 1):
			var cell: Vector2i = base + Vector2i(dx, dz)
			var key: String = "%d,%d" % [cell.x, cell.y]
			if int(fates.get(key, 0)) != 0:
				continue
			var m_v: Variant = wild_life_script.call("meeting", cell)
			if not (m_v is Dictionary) or (m_v as Dictionary).is_empty():
				continue
			var m: Dictionary = m_v as Dictionary
			var role: String = str(m.get("role", "normal"))
			if alpha_only and role != "alpha":
				continue
			if not alpha_only and role == "epic":
				continue
			var at_v: Variant = m.get("at")
			if not (at_v is Vector2):
				continue
			var at2: Vector2 = at_v as Vector2
			var at3: Vector3 = Vector3(at2.x, 1.5, at2.y)
			var d: float = _flat_dist(pos, at3)
			if d < best_d:
				best_d = d
				best = {"pos": at3, "role": role, "diet": str(m.get("diet", "herbivore"))}
	return best


func _step_social_action(
	stage: Node3D,
	target_r: Dictionary,
	skill: float,
	rng: RandomNumberGenerator,
	aim_ratio: float,
	cue_id: int,
	dna_by_source: Dictionary,
	game_state: Node,
	nest_events: Array[Dictionary],
	elapsed_sec: float,
	prev_tier: int,
	trace: bool
) -> Dictionary:
	var out: Dictionary = {"aim_ratio": aim_ratio, "cue_id": cue_id, "waiting_cue": false, "tier": prev_tier, "allied_now": false}
	var rhythm_v: Variant = stage.get("_rhythm")
	if rhythm_v == null or not (rhythm_v is RefCounted):
		out["waiting_cue"] = true
		return out
	var rhythm: RefCounted = rhythm_v as RefCounted
	var cue_rem: float = _get_float(rhythm, "cue_remaining", 0.0)
	var cue_dur: float = maxf(0.1, _get_float(rhythm, "cue_duration", 2.75))
	var active_social: Variant = stage.get("_active_social_target")
	if not (active_social is Dictionary) or (active_social as Dictionary).is_empty():
		out["waiting_cue"] = true
		return out
	if cue_rem <= 0.0:
		out["waiting_cue"] = true
		return out

	var desired_idx: int = int(rhythm.call("get_desired_emote_index"))
	if desired_idx < 0:
		out["waiting_cue"] = true
		return out

	var cur_cue_sig: int = int(round(cue_dur * 100.0)) * 10 + desired_idx
	if cur_cue_sig != cue_id or cue_rem / cue_dur > 0.94:
		var sigma: float = (1.0 - skill) * 0.16 + 0.03
		out["aim_ratio"] = clampf(0.32 + rng.randfn(0.0, sigma), 0.04, 0.92)
		out["cue_id"] = cur_cue_sig

	var ratio: float = cue_rem / cue_dur
	if ratio > float(out["aim_ratio"]):
		out["waiting_cue"] = true
		return out
	if _get_float(stage, "_action_cd", 0.0) > 0.0:
		out["waiting_cue"] = true
		return out

	var chosen_idx: int = desired_idx
	var wrong_chance: float = (1.0 - skill) * 0.12
	if rng.randf() < wrong_chance:
		chosen_idx = (desired_idx + rng.randi_range(1, 3)) % 4

	var was_allied: bool = bool(target_r.get("allied", false))
	var dna_before: int = _get_int(game_state, "dna_points", 0)
	stage.call("_trigger_wheel_action", chosen_idx)
	var dna_after: int = _get_int(game_state, "dna_points", 0)
	var tier_after: int = _get_int(game_state, "creature_stay_tier", 1)
	out["tier"] = tier_after

	var now_allied: bool = bool(target_r.get("allied", false))
	var gain: int = dna_after - dna_before
	if not was_allied and now_allied:
		out["allied_now"] = true
		var is_alpha: bool = bool(target_r.get("is_alpha", false))
		var is_rogue: bool = bool(target_r.get("is_rogue", false))
		nest_events.append({
			"min": elapsed_sec / 60.0,
			"mode": "B",
			"role": str(target_r.get("role", "normal")),
			"name": str(target_r.get("name", "?")),
		})
		var base_b: int = 60 if (is_alpha or is_rogue) else 35
		var b_part: int = mini(maxi(0, gain), base_b)
		_add_dna_src(dna_by_source, "nest_befriend", b_part)
		var rem: int = maxi(0, gain - b_part)
		if is_alpha and tier_after > prev_tier and rem > 0:
			var ab: int = mini(rem, 25 + maxi(0, prev_tier) * 15 + 10)
			_add_dna_src(dna_by_source, "alpha_bonus", ab)
			rem -= ab
		if rem > 0:
			_add_dna_src(dna_by_source, "social_rhythm", rem)
		if trace:
			print("[TRACE t=%.2fm] Befriended %s (%s) brain=%.0f%%" % [
				elapsed_sec / 60.0,
				str(target_r.get("name", "?")),
				str(target_r.get("role", "normal")),
				_get_float(stage, "_brain_progress", 0.0) * 100.0,
			])
	elif gain > 0:
		_add_dna_src(dna_by_source, "social_rhythm", gain)

	return out


func _step_combat_action(
	stage: Node3D,
	target_r: Dictionary,
	player_pos: Vector3,
	dist_r: float,
	attacks_cfg: Array[Dictionary],
	dna_by_source: Dictionary,
	game_state: Node,
	nest_events: Array[Dictionary],
	elapsed_sec: float,
	prev_tier: int,
	trace: bool
) -> bool:
	if _get_float(stage, "_action_cd", 0.0) > 0.0:
		return false
	var rn: Node3D = _valid_node3d(target_r.get("node"))
	if rn == null:
		return false
	var player_node: Node3D = _valid_node3d(stage.get("_player"))
	if player_node != null:
		var to_r: Vector3 = rn.position - player_pos
		if absf(to_r.x) + absf(to_r.z) > 0.01:
			player_node.rotation.y = atan2(to_r.x, to_r.z)

	var stats_v: Variant = stage.get("_stats")
	var stats: Dictionary = stats_v as Dictionary if stats_v is Dictionary else {}

	var best_idx: int = -1
	var best_score: float = -1.0
	for i: int in range(mini(4, attacks_cfg.size())):
		if not _is_attack_ready(stage, i):
			continue
		var atk: Dictionary = attacks_cfg[i]
		var reach: float = float(atk.get("reach", 4.2))
		if dist_r > reach:
			continue
		var aid: String = str(atk.get("id", "bite"))
		var dmg: float = float(atk.get("base", 10.0)) + float(int(stats.get(aid, 0))) * float(atk.get("per_stat", 5.0))
		var cd: float = maxf(0.25, float(atk.get("cd", 1.0)))
		var score: float = dmg / cd
		if aid == "spit" and float(target_r.get("poison", 0.0)) <= 0.2:
			score *= 1.4
		if aid == "charge" and float(target_r.get("stun", 0.0)) <= 0.0 and dist_r > 3.2:
			score *= 1.25
		if score > best_score:
			best_score = score
			best_idx = i

	if best_idx < 0:
		return false

	var was_extinct: bool = bool(target_r.get("extinct", false))
	var dna_before: int = _get_int(game_state, "dna_points", 0)
	stage.call("_trigger_wheel_action", best_idx)
	var dna_after: int = _get_int(game_state, "dna_points", 0)
	var tier_after: int = _get_int(game_state, "creature_stay_tier", 1)

	var now_extinct: bool = bool(target_r.get("extinct", false))
	var gain: int = dna_after - dna_before
	if not was_extinct and now_extinct:
		var is_alpha: bool = bool(target_r.get("is_alpha", false))
		var is_epic: bool = bool(target_r.get("is_epic", false))
		var is_rogue: bool = bool(target_r.get("is_rogue", false))
		nest_events.append({
			"min": elapsed_sec / 60.0,
			"mode": "D",
			"role": str(target_r.get("role", "normal")),
			"name": str(target_r.get("name", "?")),
		})
		var base_d: int = 75 if is_epic else (55 if (is_alpha or is_rogue) else 40)
		var d_part: int = mini(maxi(0, gain), base_d)
		_add_dna_src(dna_by_source, "nest_defeat", d_part)
		var rem: int = maxi(0, gain - d_part)
		if is_alpha and tier_after > prev_tier and rem > 0:
			_add_dna_src(dna_by_source, "alpha_bonus", rem)
		elif rem > 0:
			_add_dna_src(dna_by_source, "other", rem)
		if trace:
			print("[TRACE t=%.2fm] Defeated %s (%s) brain=%.0f%%" % [
				elapsed_sec / 60.0,
				str(target_r.get("name", "?")),
				str(target_r.get("role", "normal")),
				_get_float(stage, "_brain_progress", 0.0) * 100.0,
			])
	return true


func _apply_editor_upgrade(
	stage: Node3D,
	game_state: Node,
	dna_script: Script,
	catalog_script: Script,
	style: String,
	reserve_dna: int
) -> Array[String]:
	var bought: Array[String] = []
	var dna_v: Variant = game_state.get("active_creature_dna")
	if not (dna_v is Dictionary):
		return bought
	var dna: Dictionary = (dna_v as Dictionary).duplicate(true)
	var unlocked_v: Variant = game_state.get("unlocked_parts")
	var unlocked: Array[String] = []
	if unlocked_v is Array:
		for u_v: Variant in (unlocked_v as Array):
			unlocked.append(str(u_v))

	var catalog_consts: Dictionary = catalog_script.get_script_constant_map()
	var parts_catalog_v: Variant = catalog_consts.get("PARTS", [])
	if not (parts_catalog_v is Array):
		return bought

	var purse_dna: int = _get_int(game_state, "dna_points", 0)
	var purse_cost: int = _design_cost(dna, catalog_script)
	# Never spend DNA reserved for the next dream.
	var spendable_purse: int = maxi(0, purse_dna - reserve_dna)
	var budget: int = spendable_purse + purse_cost

	var dna_parts_v: Variant = dna.get("parts", [])
	var dna_parts: Array = (dna_parts_v as Array).duplicate(true) if dna_parts_v is Array else []
	var max_parts: int = 10

	var owned_counts: Dictionary = {}
	for entry_v: Variant in dna_parts:
		if entry_v is Dictionary:
			var eid: String = str((entry_v as Dictionary).get("id", ""))
			owned_counts[eid] = int(owned_counts.get(eid, 0)) + 1

	var candidates: Array[Dictionary] = []
	for p_v: Variant in (parts_catalog_v as Array):
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		if str(p.get("mode", "")) != "creature":
			continue
		var pid: String = str(p.get("id", ""))
		if pid.is_empty() or not unlocked.has(pid):
			continue
		var pscore: float = _score_part_for_style(p, style)
		if pscore <= 0.0:
			continue
		candidates.append({"part": p, "score": pscore})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)

	var current_cost: int = purse_cost
	for c: Dictionary in candidates:
		var p: Dictionary = c["part"] as Dictionary
		var pid: String = str(p.get("id", ""))
		var cat: String = str(p.get("category", "detail"))
		var pcost: int = maxi(0, int(p.get("dna_cost", 10)))
		if int(owned_counts.get(pid, 0)) > 0:
			continue

		var replaced: bool = false
		if cat == "mouth" or cat == "eye" or cat == "leg" or cat == "wing":
			var weak_idx: int = -1
			var weak_score: float = float(c["score"])
			for di: int in range(dna_parts.size()):
				var dp: Dictionary = dna_parts[di] as Dictionary
				var dinfo: Dictionary = _get_part_info(catalog_script, str(dp.get("id", "")))
				if str(dinfo.get("category", "")) != cat:
					continue
				var dscore: float = _score_part_for_style(dinfo, style)
				if dscore < weak_score - 0.5:
					weak_score = dscore
					weak_idx = di
			if weak_idx >= 0:
				var old_id: String = str((dna_parts[weak_idx] as Dictionary).get("id", ""))
				var old_cost: int = maxi(0, int(_get_part_info(catalog_script, old_id).get("dna_cost", 10)))
				var next_cost: int = current_cost - old_cost + pcost
				if next_cost <= budget:
					(dna_parts[weak_idx] as Dictionary)["id"] = pid
					owned_counts[old_id] = maxi(0, int(owned_counts.get(old_id, 0)) - 1)
					owned_counts[pid] = int(owned_counts.get(pid, 0)) + 1
					current_cost = next_cost
					bought.append(pid)
					replaced = true

		var singular_cat: bool = (cat == "mouth" or cat == "eye" or cat == "wing")
		var has_cat: bool = false
		if singular_cat:
			for dp_v: Variant in dna_parts:
				if dp_v is Dictionary and str(_get_part_info(catalog_script, str((dp_v as Dictionary).get("id", ""))).get("category", "")) == cat:
					has_cat = true
					break
		if not replaced and not (singular_cat and has_cat) and dna_parts.size() < max_parts and current_cost + pcost <= budget:
			var attach_pos: Array[float] = _default_attach_pos(cat, dna_parts.size())
			var mirror: bool = (cat == "arm" or cat == "wing" or cat == "leg")
			dna_parts.append({
				"id": pid,
				"pos": attach_pos,
				"rot": [0.0, 0.0, 0.0],
				"scale": 1.0,
				"mirrored": mirror,
			})
			owned_counts[pid] = int(owned_counts.get(pid, 0)) + 1
			current_cost += pcost
			bought.append(pid)

	if bought.is_empty():
		return bought

	dna["parts"] = dna_parts
	var final_cost: int = _design_cost(dna, catalog_script)
	var due_dna: int = maxi(reserve_dna, (spendable_purse + purse_cost - final_cost) + reserve_dna)
	var delta_dna: int = due_dna - _get_int(game_state, "dna_points", 0)
	if delta_dna != 0:
		game_state.call("add_dna", delta_dna)
	game_state.call("set_dna_for_mode", "creature", dna)

	var new_stats: Dictionary = dna_script.call("compute_stats", dna) as Dictionary
	stage.set("_stats", new_stats)
	stage.set("_diet", str(new_stats.get("diet", "omnivore")))
	var flight_v: Variant = stage.get("_flight")
	if flight_v != null and flight_v.has_method("set_stats"):
		flight_v.call("set_stats", new_stats)
	if stage.has_method("_refresh_max_hp"):
		stage.call("_refresh_max_hp", false)
	stage.set("_has_new_part_for_editor", false)
	return bought


func _score_part_for_style(part: Dictionary, style: String) -> float:
	var stats_v: Variant = part.get("stats", {})
	if not (stats_v is Dictionary):
		return 0.0
	var s: Dictionary = stats_v as Dictionary
	var cat: String = str(part.get("category", ""))
	var diet: String = str(s.get("diet", ""))
	var health: float = float(s.get("health", 0))
	var speed: float = float(s.get("speed", 0))
	var glide: float = float(s.get("glide", 0))
	var social: float = float(s.get("sing", 0)) + float(s.get("dance", 0)) + float(s.get("charm", 0)) + float(s.get("pose", 0))
	var combat: float = float(s.get("bite", 0)) + float(s.get("strike", 0)) + float(s.get("charge", 0)) + float(s.get("spit", 0))
	var score: float = 0.0
	match style:
		"social":
			score = social * 2.5 + speed * 1.4 + glide * 0.8 + health * 0.05
			if cat == "mouth" and diet == "carnivore":
				score -= 4.0
		"hunter":
			score = combat * 2.6 + health * 0.09 + speed * 1.2 + glide * 0.4
			if cat == "mouth" and diet == "herbivore":
				score -= 3.0
		"explorer":
			score = speed * 3.0 + glide * 3.5 + health * 0.06 + combat * 0.5 + social * 0.5
		"rusher":
			score = speed * 3.2 + glide * 2.8 + social * 1.6 + combat * 0.6
		_:
			score = social * 1.4 + combat * 1.4 + speed * 1.5 + glide * 1.0 + health * 0.06
	return score


func _default_attach_pos(cat: String, idx: int) -> Array[float]:
	match cat:
		"wing":
			return [0.42, 1.02, 0.18]
		"arm":
			return [0.38, 0.80, 0.46]
		"leg":
			return [0.36, 0.56, -0.15]
		"eye":
			return [0.22, 1.14, 0.98]
		"mouth":
			return [0.0, 0.90, 1.28]
		_:
			return [0.0, 1.18, 0.35 - float(idx % 4) * 0.25]


func _design_cost(dna: Dictionary, catalog_script: Script) -> int:
	var total: int = 0
	var parts_v: Variant = dna.get("parts", [])
	if parts_v is Array:
		for p_v: Variant in (parts_v as Array):
			if p_v is Dictionary:
				var info: Dictionary = _get_part_info(catalog_script, str((p_v as Dictionary).get("id", "")))
				total += maxi(0, int(info.get("dna_cost", 10)))
	return total


func _get_part_info(catalog_script: Script, part_id: String) -> Dictionary:
	if part_id.is_empty():
		return {}
	var res: Variant = catalog_script.call("get_part", part_id)
	if res is Dictionary:
		return res as Dictionary
	return {}


func _find_rival_by_id(stage: Node3D, node_id: int) -> Dictionary:
	if node_id == 0:
		return {}
	var rivals_v: Variant = stage.get("_rivals")
	if not (rivals_v is Array):
		return {}
	for r_v: Variant in (rivals_v as Array):
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v as Dictionary
		if bool(r.get("extinct", false)) or bool(r.get("allied", false)):
			continue
		var rn: Node3D = _valid_node3d(r.get("node"))
		if rn != null and rn.get_instance_id() == node_id:
			return r
	return {}


func _find_winding_rival(stage: Node3D, pos: Vector3) -> Dictionary:
	var rivals_v: Variant = stage.get("_rivals")
	if not (rivals_v is Array):
		return {}
	var best: Dictionary = {}
	var best_d: float = INF
	for r_v: Variant in (rivals_v as Array):
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v as Dictionary
		if bool(r.get("extinct", false)) or bool(r.get("allied", false)):
			continue
		if float(r.get("wind", 0.0)) <= 0.0:
			continue
		var rn: Node3D = _valid_node3d(r.get("node"))
		if rn == null:
			continue
		var d: float = _flat_dist(pos, rn.position)
		var reach: float = 5.4 if bool(r.get("is_epic", false)) else 3.8
		if d < reach and d < best_d:
			best_d = d
			best = r
	return best


func _any_aggro_close(stage: Node3D, pos: Vector3, max_d: float) -> bool:
	return _nearest_aggro_pos(stage, pos, max_d).is_finite()


func _nearest_aggro_pos(stage: Node3D, pos: Vector3, max_d: float) -> Vector3:
	var rivals_v: Variant = stage.get("_rivals")
	if not (rivals_v is Array):
		return Vector3.INF
	var best: Vector3 = Vector3.INF
	var best_d: float = max_d
	for r_v: Variant in (rivals_v as Array):
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v as Dictionary
		if bool(r.get("extinct", false)) or bool(r.get("allied", false)):
			continue
		if float(r.get("aggro_timer", 0.0)) <= 0.0 and float(r.get("wind", 0.0)) <= 0.0:
			continue
		var rn: Node3D = _valid_node3d(r.get("node"))
		if rn == null:
			continue
		var d: float = _flat_dist(pos, rn.position)
		if d < best_d:
			best_d = d
			best = rn.position
	return best


func _nearest_aggro_id(stage: Node3D, pos: Vector3, max_d: float) -> int:
	var rivals_v: Variant = stage.get("_rivals")
	if not (rivals_v is Array):
		return 0
	var best_id: int = 0
	var best_d: float = max_d
	for r_v: Variant in (rivals_v as Array):
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v as Dictionary
		if bool(r.get("extinct", false)) or bool(r.get("allied", false)):
			continue
		if float(r.get("aggro_timer", 0.0)) <= 0.0 and float(r.get("wind", 0.0)) <= 0.0:
			continue
		var rn: Node3D = _valid_node3d(r.get("node"))
		if rn == null:
			continue
		var d: float = _flat_dist(pos, rn.position)
		if d < best_d:
			best_d = d
			best_id = rn.get_instance_id()
	return best_id


func _find_nearest_bone(stage: Node3D, pos: Vector3) -> Vector3:
	var bones_v: Variant = stage.get("_bone_piles")
	if not (bones_v is Array):
		return Vector3.INF
	var best: Vector3 = Vector3.INF
	var best_d: float = INF
	for bp_v: Variant in (bones_v as Array):
		if not (bp_v is Dictionary):
			continue
		var bn: Node3D = _valid_node3d((bp_v as Dictionary).get("node"))
		if bn == null:
			continue
		var d: float = _flat_dist(pos, bn.position)
		if d < best_d:
			best_d = d
			best = bn.position
	return best


func _find_nearest_wonder(stage: Node3D, wonder_spots: Array[Vector3], pos: Vector3) -> Vector3:
	if wonder_spots.is_empty():
		return Vector3.INF
	var wonders_script: Script = load(WONDERS_PATH) as Script
	if wonders_script == null:
		return Vector3.INF
	var list_v: Variant = wonders_script.get_script_constant_map().get("LIST", [])
	var found_v: Variant = stage.get("_wonders_found")
	var found: Dictionary = found_v as Dictionary if found_v is Dictionary else {}
	if not (list_v is Array):
		return Vector3.INF
	var best: Vector3 = Vector3.INF
	var best_d: float = INF
	var list: Array = list_v as Array
	for i: int in range(mini(list.size(), wonder_spots.size())):
		var wd: Dictionary = list[i] as Dictionary
		if found.has(str(wd.get("id", ""))):
			continue
		var wp: Vector3 = wonder_spots[i]
		var d: float = _flat_dist(pos, wp)
		if d < best_d:
			best_d = d
			best = wp
	return best


func _find_nearest_food(stage: Node3D, pos: Vector3, diet: String) -> Vector3:
	var can_plants: bool = (diet == "herbivore" or diet == "omnivore")
	var can_meat: bool = (diet == "carnivore" or diet == "omnivore")
	var best: Vector3 = Vector3.INF
	var best_d: float = INF

	if can_meat:
		var meat_v: Variant = stage.get("_meat_chunks")
		if meat_v is Array:
			for m_v: Variant in (meat_v as Array):
				if not (m_v is Dictionary):
					continue
				var mn: Node3D = _valid_node3d((m_v as Dictionary).get("node"))
				if mn == null:
					continue
				var d: float = _flat_dist(pos, mn.position)
				if d < best_d:
					best_d = d
					best = mn.position

	if can_plants:
		var berries_v: Variant = stage.get("_berries")
		if berries_v is Array:
			for b_v: Variant in (berries_v as Array):
				if not (b_v is Dictionary):
					continue
				var bd: Dictionary = b_v as Dictionary
				if float(bd.get("cooldown", 0.0)) > 0.0:
					continue
				var bn: Node3D = _valid_node3d(bd.get("node"))
				if bn == null:
					continue
				var d: float = _flat_dist(pos, bn.position)
				if d < best_d:
					best_d = d
					best = bn.position

	return best


func _steer_around_solids(
	stage: Node3D,
	island_script: Script,
	pos: Vector3,
	dir: Vector2,
	prev_lean: float,
	water_level: float,
	deep_limit: float
) -> Dictionary:
	var solids: Array[Vector4] = []
	if stage.has_method("_solids_around"):
		var raw_v: Variant = stage.call("_solids_around")
		if raw_v is Array:
			for o_v: Variant in (raw_v as Array):
				if o_v is Vector4:
					solids.append(o_v as Vector4)

	var best_turn: float = 0.0
	var best_cost: float = INF
	var here_h: float = maxf(water_level, float(island_script.call("sample_height", pos.x, pos.z)))

	for a: float in FEELERS:
		var cand: Vector2 = dir.rotated(a)
		var cost: float = absf(a) + absf(a - prev_lean) * 0.30
		for o: Vector4 in solids:
			var to: Vector2 = Vector2(o.x - pos.x, o.y - pos.z)
			var along: float = to.dot(cand)
			if along > 0.0 and along < 5.0 + o.z and pos.y <= o.w and absf(to.cross(cand)) < o.z + 0.65:
				cost += 3.2 * (1.0 - 0.55 * along / (5.0 + o.z))
		var h_prev: float = here_h
		for step_d: float in [1.5, 3.2, 5.5]:
			var raw_h: float = float(island_script.call("sample_height", pos.x + cand.x * step_d, pos.z + cand.y * step_d))
			if raw_h < deep_limit:
				cost += 8.0
			var next_h: float = maxf(water_level, raw_h)
			if next_h - h_prev > 1.5 * minf(step_d, 1.8):
				cost += 2.6
			h_prev = next_h
		if cost < best_cost:
			best_cost = cost
			best_turn = a

	return {"dir": dir.rotated(best_turn), "lean": best_turn}


func _world_dir_to_stick(dir: Vector2, cam_yaw: float) -> Vector2:
	var c: float = cos(cam_yaw)
	var s: float = sin(cam_yaw)
	var mv: Vector2 = Vector2(dir.x * c - dir.y * s, dir.x * s + dir.y * c)
	if mv.length_squared() > 1.0:
		return mv.normalized()
	return mv


func _ensure_wheel_mode(stage: Node3D, mode: String) -> void:
	if str(stage.get("_wheel_mode")) != mode:
		stage.set("_wheel_mode", mode)
		if stage.has_method("_refresh_wheel_buttons"):
			stage.call("_refresh_wheel_buttons")


func _is_rhythm_active(stage: Node3D) -> bool:
	var r_v: Variant = stage.get("_rhythm")
	if r_v == null or not (r_v is RefCounted):
		return false
	var at_v: Variant = (r_v as RefCounted).get("active_target")
	return at_v is Dictionary and not (at_v as Dictionary).is_empty()


func _is_attack_ready(stage: Node3D, idx: int) -> bool:
	var cds_v: Variant = stage.get("_attack_cds")
	if cds_v is Array and idx >= 0 and idx < (cds_v as Array).size():
		return float((cds_v as Array)[idx]) <= 0.0
	return false


func _reset_unlocked_parts(game_state: Node) -> void:
	var parts_v: Variant = game_state.get("unlocked_parts")
	if parts_v is Array:
		var arr: Array = parts_v as Array
		arr.clear()
		for pid: String in DEFAULT_UNLOCKED_PARTS:
			arr.append(pid)


func _read_wonder_spots(wonders_script: Script) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if wonders_script == null:
		return out
	var res: Variant = wonders_script.call("spots")
	if res is Array:
		for item_v: Variant in (res as Array):
			if item_v is Vector3:
				out.append(item_v as Vector3)
	return out


func _read_dict_array(raw_v: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw_v is Array:
		for item_v: Variant in (raw_v as Array):
			if item_v is Dictionary:
				out.append(item_v as Dictionary)
	return out


func _to_string_array(raw_v: Variant) -> Array[String]:
	var out: Array[String] = []
	if raw_v is Array:
		for item_v: Variant in (raw_v as Array):
			out.append(str(item_v))
	return out


func _get_instincts(stage: Node3D) -> Array[String]:
	if not is_instance_valid(stage):
		return []
	return _to_string_array(stage.get("_instincts"))


func _get_brain_level(stage: Node3D, has_dreams: bool, cur_brain: float, rules_script: Script) -> int:
	if has_dreams:
		return int(stage.call("_brain_level"))
	if rules_script != null:
		return clampi(floori(cur_brain / 0.2 + 0.001), 0, 4)
	return clampi(floori(cur_brain / 0.2 + 0.001), 0, 4)


func _is_dream_due(stage: Node3D, has_dreams: bool) -> bool:
	if not has_dreams:
		return false
	return bool(stage.call("_dream_due"))


func _get_dream_cost(rules_script: Script, dreams_held: int) -> int:
	if rules_script != null:
		return int(rules_script.call("dream_cost", dreams_held))
	return DEFAULT_DREAM_COSTS[clampi(dreams_held, 0, DEFAULT_DREAM_COSTS.size() - 1)]


func _record_lessons_snapshot(stage: Node3D, has_dreams: bool, level_idx: int, lessons_by_level: Dictionary) -> void:
	if not has_dreams:
		return
	var raw_v: Variant = stage.get("_lessons")
	if not (raw_v is Dictionary):
		return
	var cur_dict: Dictionary = raw_v as Dictionary
	if cur_dict.is_empty():
		return
	var saved: Dictionary = lessons_by_level.get(level_idx, {}) as Dictionary
	for k_v: Variant in cur_dict.keys():
		var k: String = str(k_v)
		var v: int = int(cur_dict[k_v])
		if v > int(saved.get(k, 0)):
			saved[k] = v
	lessons_by_level[level_idx] = saved


func _bump_local_lesson(lessons_by_level: Dictionary, level_idx: int, kind: String) -> void:
	if lessons_by_level.has(level_idx):
		var saved: Dictionary = lessons_by_level[level_idx] as Dictionary
		if saved.has(kind):
			return
		saved[kind] = 1
		lessons_by_level[level_idx] = saved
		return
	lessons_by_level[level_idx] = {kind: 1}


func _infer_alpha_proof_way(nest_events: Array[Dictionary], current_intent: String) -> String:
	for i: int in range(nest_events.size() - 1, -1, -1):
		var ev: Dictionary = nest_events[i]
		if str(ev.get("role", "")) == "alpha":
			return "befriend" if str(ev.get("mode", "")) == "B" else "hunt"
	return "befriend" if current_intent == "befriend" else "hunt"


func _snapshot_rivals(stage: Node3D) -> Dictionary:
	var out: Dictionary = {}
	var rivals_v: Variant = stage.get("_rivals")
	if not (rivals_v is Array):
		return out
	for r_v: Variant in (rivals_v as Array):
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v as Dictionary
		var rn: Node3D = _valid_node3d(r.get("node"))
		if rn == null:
			continue
		out[rn.get_instance_id()] = {
			"allied": bool(r.get("allied", false)),
			"extinct": bool(r.get("extinct", false)),
			"is_alpha": bool(r.get("is_alpha", false)),
			"is_epic": bool(r.get("is_epic", false)),
			"is_rogue": bool(r.get("is_rogue", false)),
			"role": str(r.get("role", "normal")),
			"name": str(r.get("name", "?")),
		}
	return out


func _count_cooling_berries(stage: Node3D) -> int:
	var count: int = 0
	var berries_v: Variant = stage.get("_berries")
	if berries_v is Array:
		for b_v: Variant in (berries_v as Array):
			if b_v is Dictionary and float((b_v as Dictionary).get("cooldown", 0.0)) > 0.0:
				count += 1
	return count


func _count_cooling_pollen(stage: Node3D) -> int:
	var count: int = 0
	var fl_v: Variant = stage.get("_flight")
	if fl_v != null and fl_v is RefCounted:
		var up_v: Variant = (fl_v as RefCounted).get("updrafts")
		if up_v is Array:
			for u_v: Variant in (up_v as Array):
				if u_v is Dictionary and float((u_v as Dictionary).get("cooldown", 0.0)) > 0.0:
					count += 1
	return count


func _count_completed_challenges(game_state: Node) -> int:
	var prog_v: Variant = game_state.get("weekly_challenge_progress")
	if not (prog_v is Dictionary):
		return 0
	var comp_v: Variant = (prog_v as Dictionary).get("_completed", {})
	if comp_v is Dictionary:
		return (comp_v as Dictionary).size()
	return 0


func _add_dna_src(dna_map: Dictionary, key: String, amount: int) -> void:
	if amount <= 0:
		return
	dna_map[key] = int(dna_map.get(key, 0)) + amount


func _add_wait_reason(reasons: Dictionary, key: String, secs: float) -> void:
	if secs <= 0.0:
		return
	reasons[key] = float(reasons.get(key, 0.0)) + secs


func _call_has_milestone(game_state: Node, ms_id: String) -> bool:
	if game_state.has_method("has_milestone"):
		var res: Variant = game_state.call("has_milestone", ms_id)
		return bool(res) if res is bool else false
	return false


func _call_next_goal(stage: Node3D) -> String:
	if stage.has_method("_next_goal"):
		var res: Variant = stage.call("_next_goal")
		return str(res) if res != null else ""
	return ""


func _get_player_pos(stage: Node3D) -> Vector3:
	var pn: Node3D = _valid_node3d(stage.get("_player"))
	return pn.position if pn != null else Vector3.ZERO


func _dir_2d(from: Vector3, to: Vector3) -> Vector2:
	var d: Vector2 = Vector2(to.x - from.x, to.z - from.z)
	if d.length_squared() < 0.0001:
		return Vector2.ZERO
	return d.normalized()


func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return sqrt(dx * dx + dz * dz)


func _valid_node3d(v: Variant) -> Node3D:
	if not (v is Node3D):
		return null
	var n: Node3D = v as Node3D
	if not is_instance_valid(n) or n.is_queued_for_deletion():
		return null
	return n


func _const_int(cmap: Dictionary, key: String, fallback: int) -> int:
	var v: Variant = cmap.get(key, null)
	if v is int:
		return int(v)
	if v is float and is_finite(float(v)):
		return int(float(v))
	return fallback


func _const_float(cmap: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = cmap.get(key, null)
	if v is float and is_finite(float(v)):
		return float(v)
	if v is int:
		return float(int(v))
	return fallback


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


func _get_vec3(obj: Object, prop: String, fallback: Vector3) -> Vector3:
	var v: Variant = obj.get(prop)
	if v is Vector3 and (v as Vector3).is_finite():
		return v as Vector3
	return fallback


func _get_array_size(obj: Object, prop: String) -> int:
	var v: Variant = obj.get(prop)
	if v is Array:
		return (v as Array).size()
	return 0


func _get_dict_size(obj: Object, prop: String) -> int:
	var v: Variant = obj.get(prop)
	if v is Dictionary:
		return (v as Dictionary).size()
	return 0


func _fmt_min(val: float) -> String:
	if val < 0.0:
		return "-"
	return "%.2fm" % val


func _fmt_brain_steps(steps: Dictionary) -> String:
	var parts: Array[String] = []
	for bs: float in BRAIN_STEPS:
		parts.append("%d%%=%s" % [int(round(bs * 100.0)), _fmt_min(float(steps.get(bs, -1.0)))])
	return " ".join(parts)


func _fmt_dreams(events: Array[Dictionary]) -> String:
	if events.is_empty():
		return "-"
	var parts: Array[String] = []
	for i: int in range(events.size()):
		var ev: Dictionary = events[i]
		parts.append("%d:%.2fm(%s)" % [i + 1, float(ev["min"]), str(ev["instinct"])])
	return ",".join(parts)


func _fmt_level_caps(cap_mins: Dictionary, cap_dna: Dictionary, dna_wait: Dictionary) -> String:
	var parts: Array[String] = []
	for lvl: int in range(5):
		if not cap_mins.has(lvl):
			continue
		parts.append("L%d=%s(dna=%d,wait=%.1fs)" % [
			lvl,
			_fmt_min(float(cap_mins[lvl])),
			int(cap_dna.get(lvl, 0)),
			float(dna_wait.get(lvl, 0.0)),
		])
	return " ".join(parts) if not parts.is_empty() else "-"


func _fmt_lessons(lessons_by_level: Dictionary) -> String:
	var parts: Array[String] = []
	for lvl: int in range(5):
		if not lessons_by_level.has(lvl):
			continue
		var d: Dictionary = lessons_by_level[lvl] as Dictionary
		var items: Array[String] = []
		for kind: String in LESSON_KINDS:
			var n: int = int(d.get(kind, 0))
			if n > 0:
				items.append("%s=%d" % [kind, n])
		if not items.is_empty():
			parts.append("L%d(%s)" % [lvl, ",".join(items)])
	return " ".join(parts) if not parts.is_empty() else "-"


func _fmt_nests(events: Array[Dictionary]) -> String:
	if events.is_empty():
		return "-"
	var parts: Array[String] = []
	for ev: Dictionary in events:
		parts.append("%.2fm(%s:%s)" % [float(ev["min"]), str(ev["mode"]), str(ev["role"])])
	return ",".join(parts)


func _fmt_dna(dna_map: Dictionary) -> String:
	var parts: Array[String] = []
	var total: int = 0
	for src: String in DNA_SOURCES:
		var amt: int = int(dna_map.get(src, 0))
		if amt > 0:
			parts.append("%s=%d" % [src, amt])
			total += amt
	return "total=%d [%s]" % [total, ",".join(parts)] if not parts.is_empty() else "total=0"


func _fmt_waits(reasons: Dictionary) -> String:
	if reasons.is_empty():
		return "-"
	var keys: Array = reasons.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool:
		return float(reasons[a]) > float(reasons[b])
	)
	var parts: Array[String] = []
	for k_v: Variant in keys:
		var k: String = str(k_v)
		parts.append("%s=%.1fs" % [k, float(reasons[k])])
	return ",".join(parts)


func _print_run_result(res: Dictionary) -> void:
	var status: String = "DONE"
	if bool(res["stuck"]):
		status = "STUCK"
	elif not bool(res["reached_complete"]):
		status = "TIMEOUT(%.0f%%)" % (float(res["final_brain"]) * 100.0)

	var migs: Array[float] = res["migration_mins"] as Array[float]
	var mig_parts: Array[String] = []
	for m: float in migs:
		mig_parts.append("%.2fm" % m)
	var mig_str: String = ",".join(mig_parts) if not mig_parts.is_empty() else "-"

	var alpha_min: float = float(res["alpha_proof_min"])
	var alpha_way: String = str(res["alpha_proof_way"])
	var alpha_str: String = "%s(%s)" % [_fmt_min(alpha_min), alpha_way] if alpha_min >= 0.0 else "-"

	print("Run %d [seed=%d style=%s rules=%s] %s finish=%s | brain=[%s] mig=[%s] alpha=%s" % [
		int(res["run"]),
		int(res["seed"]),
		str(res["style"]),
		"new" if bool(res["has_dreams"]) else "old",
		status,
		_fmt_min(float(res["elapsed_min"])),
		_fmt_brain_steps(res["brain_step_mins"] as Dictionary),
		mig_str,
		alpha_str,
	])
	print("  dreams=[%s] | caps=[%s]" % [
		_fmt_dreams(res["dream_events"] as Array[Dictionary]),
		_fmt_level_caps(res["level_cap_mins"] as Dictionary, res["level_cap_dna"] as Dictionary, res["level_dna_wait"] as Dictionary),
	])
	print("  lessons=[%s]" % _fmt_lessons(res["lessons_by_level"] as Dictionary))
	print("  nests=[%s] | social=%d combat=%d won=%d lost=%d fled=%d deaths=%d dist=%.0fm editors=%d" % [
		_fmt_nests(res["nest_events"] as Array[Dictionary]),
		int(res["final_social"]),
		int(res["final_combat"]),
		int(res["encounters_won"]),
		int(res["encounters_lost"]),
		int(res["encounters_fled"]),
		int(res["deaths"]),
		float(res["distance"]),
		int(res["editor_visits"]),
	])
	print("  dna %s (end_dna=%d)" % [_fmt_dna(res["dna_by_source"] as Dictionary), int(res["final_dna"])])
	print("  time walk=%.0f%% fight=%.0f%% social=%.0f%% eat=%.0f%% wait=%.0f%% editor=%.0f%% | waits=[%s]" % [
		float(res["share_walk"]) * 100.0,
		float(res["share_fight"]) * 100.0,
		float(res["share_social"]) * 100.0,
		float(res["share_eat"]) * 100.0,
		float(res["share_wait"]) * 100.0,
		float(res["share_editor"]) * 100.0,
		_fmt_waits(res["wait_reasons"] as Dictionary),
	])
	if bool(res["stuck"]) or not bool(res["reached_complete"]):
		print("  goal=\"%s\" %s" % [str(res["stuck_goal"]), str(res["stuck_reason"])])


func _print_averages(results: Array[Dictionary]) -> void:
	var count: int = results.size()
	if count == 0:
		return

	var finished_n: int = 0
	var stuck_n: int = 0
	var finish_sum: float = 0.0
	var brain_sums: Dictionary = {}
	var brain_hits: Dictionary = {}
	for bs: float in BRAIN_STEPS:
		brain_sums[bs] = 0.0
		brain_hits[bs] = 0

	var dna_sums: Dictionary = {}
	for src: String in DNA_SOURCES:
		dna_sums[src] = 0.0

	var deaths_sum: float = 0.0
	var won_sum: float = 0.0
	var lost_sum: float = 0.0
	var fled_sum: float = 0.0
	var end_dna_sum: float = 0.0
	var dream_wait_sum: float = 0.0
	var dist_sum: float = 0.0
	var editors_sum: float = 0.0
	var nests_sum: float = 0.0
	var w_sum: float = 0.0
	var f_sum: float = 0.0
	var s_sum: float = 0.0
	var e_sum: float = 0.0
	var i_sum: float = 0.0
	var ed_sum: float = 0.0
	var wait_totals: Dictionary = {}

	for res: Dictionary in results:
		if bool(res["reached_complete"]):
			finished_n += 1
		if bool(res["stuck"]):
			stuck_n += 1
		finish_sum += float(res["elapsed_min"])
		var bsteps: Dictionary = res["brain_step_mins"] as Dictionary
		for bs: float in BRAIN_STEPS:
			var t: float = float(bsteps.get(bs, -1.0))
			if t >= 0.0:
				brain_sums[bs] = float(brain_sums[bs]) + t
				brain_hits[bs] = int(brain_hits[bs]) + 1
		var dmap: Dictionary = res["dna_by_source"] as Dictionary
		for src: String in DNA_SOURCES:
			dna_sums[src] = float(dna_sums[src]) + float(int(dmap.get(src, 0)))
		var wmap: Dictionary = res["level_dna_wait"] as Dictionary
		for k_v: Variant in wmap.keys():
			dream_wait_sum += float(wmap[k_v])
		deaths_sum += float(int(res["deaths"]))
		won_sum += float(int(res["encounters_won"]))
		lost_sum += float(int(res["encounters_lost"]))
		fled_sum += float(int(res["encounters_fled"]))
		end_dna_sum += float(int(res["final_dna"]))
		dist_sum += float(res["distance"])
		editors_sum += float(int(res["editor_visits"]))
		nests_sum += float((res["nest_events"] as Array).size())
		w_sum += float(res["share_walk"])
		f_sum += float(res["share_fight"])
		s_sum += float(res["share_social"])
		e_sum += float(res["share_eat"])
		i_sum += float(res["share_wait"])
		ed_sum += float(res["share_editor"])
		var wr: Dictionary = res["wait_reasons"] as Dictionary
		for k_v: Variant in wr.keys():
			var k: String = str(k_v)
			wait_totals[k] = float(wait_totals.get(k, 0.0)) + float(wr[k]) / float(count)

	var fcount: float = float(count)
	var b_parts: Array[String] = []
	for bs: float in BRAIN_STEPS:
		var hits: int = int(brain_hits[bs])
		var lbl: String = "%d%%=%s" % [
			int(round(bs * 100.0)),
			_fmt_avg(float(brain_sums[bs]), hits, count),
		]
		b_parts.append(lbl)

	var d_parts: Array[String] = []
	for src: String in DNA_SOURCES:
		var avg_v: float = float(dna_sums[src]) / fcount
		if avg_v > 0.05:
			d_parts.append("%s=%.1f" % [src, avg_v])

	print("AVG (%d/%d finished, %d stuck, elapsed=%.2fm) | brain=[%s]" % [
		finished_n,
		count,
		stuck_n,
		finish_sum / fcount,
		" ".join(b_parts),
	])
	print("  nests=%.1f won=%.1f lost=%.1f fled=%.1f deaths=%.2f dist=%.0fm editors=%.2f end_dna=%.1f dna_wait=%.1fs" % [
		nests_sum / fcount,
		won_sum / fcount,
		lost_sum / fcount,
		fled_sum / fcount,
		deaths_sum / fcount,
		dist_sum / fcount,
		editors_sum / fcount,
		end_dna_sum / fcount,
		dream_wait_sum / fcount,
	])
	print("  dna_avg=[%s]" % ",".join(d_parts))
	print("  time walk=%.0f%% fight=%.0f%% social=%.0f%% eat=%.0f%% wait=%.0f%% editor=%.0f%% | waits_avg=[%s]" % [
		(w_sum / fcount) * 100.0,
		(f_sum / fcount) * 100.0,
		(s_sum / fcount) * 100.0,
		(e_sum / fcount) * 100.0,
		(i_sum / fcount) * 100.0,
		(ed_sum / fcount) * 100.0,
		_fmt_waits(wait_totals),
	])


func _fmt_avg(sum_val: float, hit_count: int, total_runs: int) -> String:
	if hit_count <= 0:
		return "-"
	var avg_txt: String = "%.2fm" % (sum_val / float(hit_count))
	if hit_count < total_runs:
		return "%s(%d/%d)" % [avg_txt, hit_count, total_runs]
	return avg_txt
