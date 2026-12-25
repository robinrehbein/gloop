extends SceneTree

## Headless playthrough bot that drives src/stages/cell/cell_stage.gd like an
## average player and reports pacing metrics.
##
## Run with:
##   godot --headless --path . -s tests/tools/cell_playthrough.gd -- --runs=3 --skill=0.6 --diet=herbivore --max-min=60

const STAGE_PATH: String = "res://src/stages/cell/cell_stage.gd"
const FIXED_DT: float = 1.0 / 30.0
const YIELD_EVERY_STEPS: int = 300
const VISION_RANGE: float = 15.0
const FLEE_THREAT_DIST: float = 7.0
const BASE_REACTION_SEC: float = 0.35
const IDLE_CHANCE: float = 0.08
const MAX_STEER_ERROR_DEG: float = 35.0
const ALPHA_FIGHT_HP_RATIO: float = 0.55
const ALPHA_FLEE_HP_RATIO: float = 0.35
const WANDER_RADIUS: float = 32.0
const ARENA_SOFT_EDGE: float = 38.0
const DEFAULT_RUNS: int = 3
const DEFAULT_SKILL: float = 0.6
const DEFAULT_MAX_MIN: float = 60.0
const DEFAULT_BASE_SEED: int = 1337


func _initialize() -> void:
	_run_all()


func _run_all() -> void:
	await process_frame

	var opts: Dictionary = _parse_args(OS.get_cmdline_user_args())
	var runs: int = maxi(1, int(opts["runs"]))
	var skill: float = clampf(float(opts["skill"]), 0.0, 1.0)
	var diet: String = str(opts["diet"])
	var max_min: float = maxf(0.1, float(opts["max_min"]))
	var base_seed: int = int(opts["seed"])

	var game_state: Node = root.get_node_or_null("GameState")
	var touch_input: Node = root.get_node_or_null("TouchInput")
	if game_state == null or touch_input == null:
		printerr("cell_playthrough: Missing GameState or TouchInput autoload.")
		quit(1)
		return

	var stage_script: Script = load(STAGE_PATH) as Script
	if stage_script == null:
		printerr("cell_playthrough: Could not load %s" % STAGE_PATH)
		quit(1)
		return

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

	var diet_label: String = diet if not diet.is_empty() else "default"
	print("=== Cell Playthrough Bot ===")
	print("runs=%d skill=%.2f diet=%s max_min=%.1f dt=%.4f" % [runs, skill, diet_label, max_min, FIXED_DT])

	var results: Array[Dictionary] = []
	for run_idx: int in range(runs):
		var run_seed: int = base_seed + run_idx * 1009
		var res: Dictionary = await _execute_run(
			run_idx + 1,
			run_seed,
			skill,
			diet,
			max_min,
			game_state,
			touch_input,
			stage_script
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

	quit(0)


func _parse_args(raw_args: PackedStringArray) -> Dictionary:
	var runs: int = DEFAULT_RUNS
	var skill: float = DEFAULT_SKILL
	var diet: String = ""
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
		elif arg.begins_with("--diet="):
			var v: String = arg.substr(7).strip_edges().to_lower()
			if v == "herbivore" or v == "carnivore" or v == "omnivore":
				diet = v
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
		"diet": diet,
		"max_min": max_min,
		"seed": base_seed,
	}


func _apply_starter_diet(game_state: Node, diet: String) -> void:
	var clean: String = diet.strip_edges().to_lower()
	if clean.is_empty():
		return
	game_state.set("starter_diet", clean)
	var dna_v: Variant = game_state.get("active_cell_dna")
	if not (dna_v is Dictionary):
		return
	var dna: Dictionary = (dna_v as Dictionary).duplicate(true)
	var parts_v: Variant = dna.get("parts", [])
	if not (parts_v is Array):
		return
	var parts: Array = parts_v as Array
	if parts.is_empty() or not (parts[0] is Dictionary):
		return
	var mouth: Dictionary = parts[0] as Dictionary
	if clean == "carnivore":
		mouth["id"] = "cell_jaw_mouth"
	elif clean == "herbivore":
		mouth["id"] = "cell_filter_mouth"
	elif clean == "omnivore":
		mouth["id"] = "cell_filter_mouth"
		var has_jaw: bool = false
		for p_v: Variant in parts:
			if p_v is Dictionary and str((p_v as Dictionary).get("id", "")) == "cell_jaw_mouth":
				has_jaw = true
				break
		if not has_jaw:
			parts.append({
				"id": "cell_jaw_mouth",
				"pos": [0.0, 0.0, -1.02],
				"rot": [0.0, PI, 0.0],
				"scale": 1.0,
				"mirrored": false,
			})
	dna["parts"] = parts
	game_state.set("active_cell_dna", dna)


func _execute_run(
	run_num: int,
	run_seed: int,
	skill: float,
	diet_arg: String,
	max_min: float,
	game_state: Node,
	touch_input: Node,
	stage_script: Script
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
	_apply_starter_diet(game_state, diet_arg)

	var stage: Node3D = stage_script.new() as Node3D
	root.add_child(stage)
	stage.set_process(false)

	touch_input.set("move_vector", Vector2.ZERO)

	var max_steps: int = int(ceil(max_min * 60.0 / FIXED_DT))
	var reaction_sec: float = BASE_REACTION_SEC + (1.0 - skill) * 0.35
	var decision_timer: float = 0.0
	var current_move: Vector2 = Vector2.ZERO
	var alpha_fleeing: bool = false
	var wander_target: Vector2 = _pick_wander_point(rng)
	var wander_timer: float = rng.randf_range(3.0, 6.0)

	var level_times: Dictionary = {2: -1.0, 3: -1.0, 4: -1.0, 5: -1.0}
	var complete_min: float = -1.0
	var deaths: int = 0
	var alphas_defeated: int = 0
	var prev_hp_ratio: float = 1.0
	var prev_level: int = _get_int(stage, "_growth_level", 1)
	var prev_alpha_alive: bool = _has_live_alpha(stage)
	var elapsed_sec: float = 0.0
	var sim_sec: float = 0.0
	var reached_complete: bool = false

	for step: int in range(max_steps):
		if not is_instance_valid(stage):
			break

		var intro_active: bool = _get_bool(stage, "_intro_active", false)
		if intro_active:
			# Holding a small steering vector lets the drop intro end promptly.
			touch_input.set("move_vector", Vector2(0.0, 1.0))
		else:
			decision_timer -= FIXED_DT
			wander_timer -= FIXED_DT
			if decision_timer <= 0.0:
				decision_timer = reaction_sec
				var decision: Dictionary = _decide_move(
					stage,
					rng,
					skill,
					alpha_fleeing,
					wander_target,
					wander_timer
				)
				current_move = decision["move"] as Vector2
				alpha_fleeing = bool(decision["alpha_fleeing"])
				wander_target = decision["wander_target"] as Vector2
				wander_timer = float(decision["wander_timer"])
				var want_boost: bool = bool(decision["want_boost"])
				if want_boost:
					_try_boost(stage)
			touch_input.set("move_vector", current_move)

		stage.call("_process", FIXED_DT)
		elapsed_sec += FIXED_DT
		if not intro_active:
			sim_sec += FIXED_DT

		var cur_min: float = elapsed_sec / 60.0
		var level: int = _get_int(stage, "_growth_level", 1)
		var progress: float = _get_float(stage, "_growth_progress", 0.0)
		var hp: float = _get_float(stage, "_player_hp", 0.0)
		var max_hp: float = maxf(1.0, _get_float(stage, "_player_max_hp", 100.0))
		var hp_ratio: float = hp / max_hp

		# Detect death as HP jumping from below 25 % to full within one step
		# (ignore full heals caused by entering a new growth level).
		if prev_hp_ratio < 0.25 and hp_ratio >= 0.999 and level == prev_level:
			deaths += 1
		prev_hp_ratio = hp_ratio

		for lvl: int in [2, 3, 4, 5]:
			if level >= lvl and float(level_times[lvl]) < 0.0:
				level_times[lvl] = cur_min
		prev_level = level

		var alpha_alive: bool = _has_live_alpha(stage)
		if prev_alpha_alive and not alpha_alive:
			alphas_defeated += 1
		prev_alpha_alive = alpha_alive

		if progress >= 1.0:
			complete_min = cur_min
			reached_complete = true
			break

		if step > 0 and step % YIELD_EVERY_STEPS == 0:
			await process_frame

	var herb_eats: int = _get_int(stage, "_herb_eats", 0)
	var carn_eats: int = _get_int(stage, "_carn_eats", 0)
	var final_progress: float = _get_float(stage, "_growth_progress", 0.0)
	var final_level: int = _get_int(stage, "_growth_level", 1)
	var active_diet: String = _get_player_diet(stage)

	touch_input.set("move_vector", Vector2.ZERO)
	if is_instance_valid(stage):
		stage.queue_free()
	await process_frame

	return {
		"run": run_num,
		"seed": run_seed,
		"diet": active_diet,
		"elapsed_min": elapsed_sec / 60.0,
		"sim_min": sim_sec / 60.0,
		"reached_complete": reached_complete,
		"complete_min": complete_min,
		"final_level": final_level,
		"final_progress": final_progress,
		"level_times": level_times,
		"deaths": deaths,
		"alphas_defeated": alphas_defeated,
		"herb_eats": herb_eats,
		"carn_eats": carn_eats,
	}


func _decide_move(
	stage: Node3D,
	rng: RandomNumberGenerator,
	skill: float,
	prev_alpha_fleeing: bool,
	wander_target: Vector2,
	wander_timer: float
) -> Dictionary:
	var result: Dictionary = {
		"move": Vector2.ZERO,
		"alpha_fleeing": prev_alpha_fleeing,
		"wander_target": wander_target,
		"wander_timer": wander_timer,
		"want_boost": false,
	}

	var player_v: Variant = stage.get("_player")
	if not (player_v is Node3D) or not is_instance_valid(player_v):
		return result
	var player: Node3D = player_v as Node3D
	var p_pos: Vector3 = player.position
	var p2: Vector2 = Vector2(p_pos.x, p_pos.z)

	if rng.randf() < IDLE_CHANCE:
		return result

	var level: int = _get_int(stage, "_growth_level", 1)
	var hp: float = _get_float(stage, "_player_hp", 0.0)
	var max_hp: float = maxf(1.0, _get_float(stage, "_player_max_hp", 100.0))
	var hp_ratio: float = hp / max_hp
	var player_diet: String = _get_player_diet(stage)

	# Scan visible AI cells (within 15 m): threats, alpha, and prey.
	var flee_vec: Vector2 = Vector2.ZERO
	var threat_count: int = 0
	var nearest_threat_dist: float = INF
	var alpha_pos: Vector2 = Vector2.ZERO
	var alpha_dist: float = INF
	var has_alpha: bool = false
	var nearest_prey_pos: Vector2 = Vector2.ZERO
	var nearest_prey_dist: float = INF

	var ai_v: Variant = stage.get("_ai_cells")
	if ai_v is Array:
		for entry_v: Variant in (ai_v as Array):
			if not (entry_v is Dictionary):
				continue
			var entry: Dictionary = entry_v as Dictionary
			var n: Node3D = _valid_node3d(entry.get("node", null))
			if n == null:
				continue
			var pos2: Vector2 = Vector2(n.position.x, n.position.z)
			var to_n: Vector2 = pos2 - p2
			var dist: float = to_n.length()
			if dist > VISION_RANGE:
				continue
			var is_alpha: bool = bool(entry.get("is_alpha", false))
			var tier: int = int(entry.get("tier", 1))
			if is_alpha:
				if dist < alpha_dist:
					has_alpha = true
					alpha_dist = dist
					alpha_pos = pos2
			elif tier > level and dist < FLEE_THREAT_DIST:
				threat_count += 1
				nearest_threat_dist = minf(nearest_threat_dist, dist)
				var away: Vector2 = -to_n
				if away.length_squared() < 0.0001:
					away = Vector2.RIGHT.rotated(rng.randf_range(0.0, TAU))
				else:
					away = away.normalized()
				var weight: float = 1.0 + (FLEE_THREAT_DIST - dist) / FLEE_THREAT_DIST
				flee_vec += away * weight
			elif tier <= level:
				if dist < nearest_prey_dist:
					nearest_prey_dist = dist
					nearest_prey_pos = pos2

	var desired_dir: Vector2 = Vector2.ZERO
	var want_boost: bool = false
	var alpha_fleeing: bool = prev_alpha_fleeing

	# Priority 1: flee from non-alpha higher-tier cells closer than 7 m.
	if threat_count > 0:
		desired_dir = _safe_dir(flee_vec)
		if nearest_threat_dist < 5.0 and rng.randf() < (0.35 + skill * 0.55):
			want_boost = true
	# Priority 2: engage alpha above 55 % HP, flee below 35 % HP (hysteresis in between).
	elif has_alpha:
		if hp_ratio < ALPHA_FLEE_HP_RATIO:
			alpha_fleeing = true
		elif hp_ratio > ALPHA_FIGHT_HP_RATIO:
			alpha_fleeing = false
		if alpha_fleeing:
			desired_dir = _safe_dir(p2 - alpha_pos)
			if alpha_dist < 9.0 and rng.randf() < (0.4 + skill * 0.5):
				want_boost = true
		else:
			desired_dir = _safe_dir(alpha_pos - p2)
			if alpha_dist > 3.5 and alpha_dist < 12.0 and rng.randf() < (0.15 + skill * 0.25):
				want_boost = true
	else:
		# Reset alpha hysteresis when no alpha is visible.
		alpha_fleeing = hp_ratio < ALPHA_FLEE_HP_RATIO

		# Scan visible edible food.
		var nearest_food_pos: Vector2 = Vector2.ZERO
		var nearest_food_dist: float = INF
		var foods_v: Variant = stage.get("_foods")
		if foods_v is Array:
			for entry_v: Variant in (foods_v as Array):
				if not (entry_v is Dictionary):
					continue
				var entry: Dictionary = entry_v as Dictionary
				var kind: String = str(entry.get("kind", ""))
				if not _is_edible(player_diet, kind):
					continue
				var n: Node3D = _valid_node3d(entry.get("node", null))
				if n == null:
					continue
				var pos2: Vector2 = Vector2(n.position.x, n.position.z)
				var dist: float = p2.distance_to(pos2)
				if dist <= VISION_RANGE and dist < nearest_food_dist:
					nearest_food_dist = dist
					nearest_food_pos = pos2

		# Scan visible egg clusters.
		var nearest_egg_pos: Vector2 = Vector2.ZERO
		var nearest_egg_dist: float = INF
		var eggs_v: Variant = stage.get("_egg_clusters")
		if eggs_v is Array:
			for entry_v: Variant in (eggs_v as Array):
				if not (entry_v is Dictionary):
					continue
				var n: Node3D = _valid_node3d((entry_v as Dictionary).get("node", null))
				if n == null:
					continue
				var pos2: Vector2 = Vector2(n.position.x, n.position.z)
				var dist: float = p2.distance_to(pos2)
				if dist <= VISION_RANGE and dist < nearest_egg_dist:
					nearest_egg_dist = dist
					nearest_egg_pos = pos2

		# Scan visible part drops.
		var nearest_drop_pos: Vector2 = Vector2.ZERO
		var nearest_drop_dist: float = INF
		var drops_v: Variant = stage.get("_part_drops")
		if drops_v is Array:
			for entry_v: Variant in (drops_v as Array):
				if not (entry_v is Dictionary):
					continue
				var n: Node3D = _valid_node3d((entry_v as Dictionary).get("node", null))
				if n == null:
					continue
				var pos2: Vector2 = Vector2(n.position.x, n.position.z)
				var dist: float = p2.distance_to(pos2)
				if dist <= VISION_RANGE and dist < nearest_drop_dist:
					nearest_drop_dist = dist
					nearest_drop_pos = pos2

		var has_food: bool = nearest_food_dist < INF
		var has_egg: bool = nearest_egg_dist < INF
		var has_drop: bool = nearest_drop_dist < INF
		var has_prey: bool = nearest_prey_dist < INF

		var chosen_pos: Vector2 = Vector2.ZERO
		var found_target: bool = false

		if has_food or has_egg or has_drop or has_prey:
			var roll: float = rng.randf()
			if roll < 0.65 and has_food:
				chosen_pos = nearest_food_pos
				found_target = true
			elif roll < 0.78 and has_drop:
				chosen_pos = nearest_drop_pos
				found_target = true
			elif roll < 0.90 and has_egg:
				chosen_pos = nearest_egg_pos
				found_target = true
			elif has_prey:
				chosen_pos = nearest_prey_pos
				found_target = true
				if nearest_prey_dist > 3.0 and nearest_prey_dist < 10.0 and rng.randf() < (0.10 + skill * 0.20):
					want_boost = true
			elif has_food:
				chosen_pos = nearest_food_pos
				found_target = true
			elif has_drop:
				chosen_pos = nearest_drop_pos
				found_target = true
			elif has_egg:
				chosen_pos = nearest_egg_pos
				found_target = true

		if found_target:
			desired_dir = _safe_dir(chosen_pos - p2)
		else:
			if wander_timer <= 0.0 or p2.distance_to(wander_target) < 2.5:
				wander_target = _pick_wander_point(rng)
				wander_timer = rng.randf_range(3.0, 6.0)
			desired_dir = _safe_dir(wander_target - p2)
			if rng.randf() < 0.05:
				want_boost = true

	# Soft wall avoidance so wandering/fleeing does not stall on the arena clamp.
	if p2.length() > ARENA_SOFT_EDGE and desired_dir.dot(p2) > 0.0:
		desired_dir = _safe_dir(desired_dir - p2.normalized() * 1.4)

	if desired_dir.length_squared() > 0.0001:
		var max_err_rad: float = deg_to_rad((1.0 - skill) * MAX_STEER_ERROR_DEG)
		desired_dir = desired_dir.rotated(rng.randf_range(-max_err_rad, max_err_rad))

	result["move"] = desired_dir
	result["alpha_fleeing"] = alpha_fleeing
	result["wander_target"] = wander_target
	result["wander_timer"] = wander_timer
	result["want_boost"] = want_boost
	return result


func _try_boost(stage: Node3D) -> void:
	if _get_float(stage, "_boost_cd", 1.0) > 0.0:
		return
	var orb_v: Variant = stage.get("_boost_orb")
	if orb_v is Button and is_instance_valid(orb_v):
		var orb: Button = orb_v as Button
		if not orb.is_queued_for_deletion():
			orb.pressed.emit()


func _has_live_alpha(stage: Node3D) -> bool:
	var ai_v: Variant = stage.get("_ai_cells")
	if not (ai_v is Array):
		return false
	for entry_v: Variant in (ai_v as Array):
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		if not bool(entry.get("is_alpha", false)):
			continue
		if _valid_node3d(entry.get("node", null)) != null:
			return true
	return false


func _is_edible(player_diet: String, kind: String) -> bool:
	if player_diet == "herbivore":
		return kind == "plant"
	if player_diet == "carnivore":
		return kind == "meat"
	return kind == "plant" or kind == "meat"


func _get_player_diet(stage: Node3D) -> String:
	var stats_v: Variant = stage.get("_stats")
	if stats_v is Dictionary:
		return str((stats_v as Dictionary).get("diet", "omnivore"))
	return "omnivore"


func _pick_wander_point(rng: RandomNumberGenerator) -> Vector2:
	var ang: float = rng.randf_range(0.0, TAU)
	var rad: float = sqrt(rng.randf()) * WANDER_RADIUS
	return Vector2(cos(ang) * rad, sin(ang) * rad)


func _safe_dir(v: Vector2) -> Vector2:
	if v.length_squared() < 0.0001:
		return Vector2.ZERO
	return v.normalized()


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


func _fmt_min(val: float) -> String:
	if val < 0.0:
		return "-"
	return "%.2fm" % val


func _print_run_result(res: Dictionary) -> void:
	var lt: Dictionary = res["level_times"] as Dictionary
	var status: String = "DONE" if bool(res["reached_complete"]) else "TIMEOUT(%.0f%%)" % (float(res["final_progress"]) * 100.0)
	print(
		"Run %d [seed=%d diet=%s] %s | L2=%s L3=%s L4=%s L5=%s 100%%=%s | deaths=%d alphas=%d plants=%d meat=%d" % [
			int(res["run"]),
			int(res["seed"]),
			str(res["diet"]),
			status,
			_fmt_min(float(lt[2])),
			_fmt_min(float(lt[3])),
			_fmt_min(float(lt[4])),
			_fmt_min(float(lt[5])),
			_fmt_min(float(res["complete_min"])),
			int(res["deaths"]),
			int(res["alphas_defeated"]),
			int(res["herb_eats"]),
			int(res["carn_eats"]),
		]
	)


func _print_averages(results: Array[Dictionary]) -> void:
	var count: int = results.size()
	if count == 0:
		return

	var total_deaths: float = 0.0
	var total_alphas: float = 0.0
	var total_herb: float = 0.0
	var total_carn: float = 0.0
	var total_elapsed: float = 0.0
	var complete_sum: float = 0.0
	var complete_n: int = 0
	var lvl_sums: Dictionary = {2: 0.0, 3: 0.0, 4: 0.0, 5: 0.0}
	var lvl_counts: Dictionary = {2: 0, 3: 0, 4: 0, 5: 0}

	for res: Dictionary in results:
		total_deaths += float(int(res["deaths"]))
		total_alphas += float(int(res["alphas_defeated"]))
		total_herb += float(int(res["herb_eats"]))
		total_carn += float(int(res["carn_eats"]))
		total_elapsed += float(res["elapsed_min"])
		var cm: float = float(res["complete_min"])
		if cm >= 0.0:
			complete_sum += cm
			complete_n += 1
		var lt: Dictionary = res["level_times"] as Dictionary
		for lvl: int in [2, 3, 4, 5]:
			var t: float = float(lt[lvl])
			if t >= 0.0:
				lvl_sums[lvl] = float(lvl_sums[lvl]) + t
				lvl_counts[lvl] = int(lvl_counts[lvl]) + 1

	var fcount: float = float(count)
	print(
		"AVG (%d/%d finished, elapsed=%.2fm) | L2=%s L3=%s L4=%s L5=%s 100%%=%s | deaths=%.2f alphas=%.2f plants=%.1f meat=%.1f" % [
			complete_n,
			count,
			total_elapsed / fcount,
			_fmt_avg(float(lvl_sums[2]), int(lvl_counts[2]), count),
			_fmt_avg(float(lvl_sums[3]), int(lvl_counts[3]), count),
			_fmt_avg(float(lvl_sums[4]), int(lvl_counts[4]), count),
			_fmt_avg(float(lvl_sums[5]), int(lvl_counts[5]), count),
			_fmt_avg(complete_sum, complete_n, count),
			total_deaths / fcount,
			total_alphas / fcount,
			total_herb / fcount,
			total_carn / fcount,
		]
	)


func _fmt_avg(sum_val: float, hit_count: int, total_runs: int) -> String:
	if hit_count <= 0:
		return "-"
	var avg_txt: String = "%.2fm" % (sum_val / float(hit_count))
	if hit_count < total_runs:
		return "%s(%d/%d)" % [avg_txt, hit_count, total_runs]
	return avg_txt
