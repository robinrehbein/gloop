extends Node

signal stage_changed(new_stage: int, params: Dictionary)
signal resources_changed()
signal trait_recorded(stage_key: String, trait_color: int)

enum Stage {
	MAIN_MENU,
	ORIENTATION_SPIKE,
	CELL,
	CREATURE,
	TRIBAL,
	CIV,
	SPACE,
	EDITOR,
	RAID,
}

enum TraitColor {
	RED,
	GREEN,
	BLUE,
}

enum Archetype {
	WANDERER,
	WARRIOR,
	SHAMAN,
	TRADER,
	ZEALOT,
	SCIENTIST,
	BARD,
	ECOLOGIST,
	DIPLOMAT,
	KNIGHT,
}

const STAGE_NAMES: Dictionary = {
	Stage.MAIN_MENU: "Hauptmenü",
	Stage.ORIENTATION_SPIKE: "Orientierungs-Spike",
	Stage.CELL: "Phase 1: Zellphase",
	Stage.CREATURE: "Phase 2: Kreaturenphase",
	Stage.TRIBAL: "Phase 3: Stammesphase",
	Stage.CIV: "Phase 4: Zivilisation",
	Stage.SPACE: "Phase 5: Weltraumphase",
	Stage.EDITOR: "3D-Editor",
	Stage.RAID: "Überfall",
}

const MAX_IDLE_ELAPSED_SEC: int = 86400
const MIN_IDLE_ELAPSED_SEC: int = 60
const MAX_IDLE_DNA: int = 240
const MAX_IDLE_FOOD: int = 120
const MAX_IDLE_SPOREBUCKS: int = 3500
const MAX_RESOURCE_VALUE: int = 1000000000
const MAX_UNIX_TIMESTAMP: int = 4102444800 # 2100-01-01 UTC
const SECONDS_PER_WEEK: float = 604800.0
const MAX_WEEK_INDEX: int = 100000
const MAX_TIMELINE_EVENTS: int = 30
const DEFAULT_PLAYER_HANDLE: String = "@Spieler"
const MAX_PLAYER_HANDLE_LEN: int = 24
const MAX_PLAYER_ID_LEN: int = 64
const MAX_SERVER_URL_LEN: int = 256

var species_name: String = "Gloopito"
var planet_name: String = "Gloopia"
var current_stage: int = Stage.MAIN_MENU
var previous_stage: int = Stage.MAIN_MENU
var editor_mode: String = "creature"
var editor_return_stage: int = Stage.MAIN_MENU

var dna_points: int = 120
var food_points: int = 40
var sporebucks: int = 3500
var stage_progress: float = 0.0
var unlocked_parts: Array[String] = [
	"cell_filter_mouth", "cell_jaw_mouth", "cell_flagellum", "cell_cilia",
	"cell_spike", "cell_eyespot", "cell_bulb_eye",
	"mouth_beak", "mouth_fang", "mouth_omni", "eye_button", "eye_stalk",
	"leg_stubby", "leg_runner", "arm_grasper", "wing_bat", "detail_horn",
	"outfit_feather_crown", "outfit_drum_belt", "outfit_shoulderpads",
	"veh_hull_buggy", "veh_wheels", "veh_turret", "veh_speaker", "veh_cargo",
	"bld_dome", "bld_spire", "bld_factory_pipe",
	"ship_cockpit", "ship_wings", "ship_thruster", "ship_beam",
]

# Keys: "cell", "creature", "tribal", "civ" -> TraitColor
var consequence_history: Dictionary = {}
var timeline_events: Array[String] = []
var difficulty: String = "normal" # "easy", "normal", "hard"
var starter_diet: String = "herbivore" # "herbivore" or "carnivore"
var story_cutscene_router: Callable = Callable()

var active_cell_dna: Dictionary = {}
var active_creature_dna: Dictionary = {}
var outfit_dna: Dictionary = {}
var vehicle_dna: Dictionary = {}
var building_dna: Dictionary = {}
var spaceship_dna: Dictionary = {}

var control_mode: String = "drag" # "drag" or "joystick"
var orientation_mode: String = "adaptive_landscape" # "adaptive_landscape", "auto_rotate", "portrait"
## Off until the player agrees, see OnlineConsent.
var online_enabled: bool = false
var player_handle: String = DEFAULT_PLAYER_HANDLE
var player_id: String = ""
var server_url: String = ""
var active_save_slot: int = 0
var pending_launch_stage: String = ""

var unlocked_milestones: Array[String] = []
var ur_mutations: Array[String] = []
var cell_stay_tier: int = 1
var creature_stay_tier: int = 1
var last_active_unix: int = 0
var pending_idle_reward: Dictionary = {}
var weekly_challenge_progress: Dictionary = {}
var run_stats: Dictionary = {
	"run_active": false,
	"run_elapsed": 0.0,
	"dna_earned": 0,
	"alphas_defeated": 0,
	"parts_found": 0,
	"goal_target": 3,
	"goal_progress": 0,
	"goal_label": "",
	"ready_for_editor": false,
}

var stage_router: Callable = Callable()

## Progress inside a running phase, keyed by the stage number as text. A phase writes
## its entry before the player leaves it or saves, and reads it when it is built again.
var stage_runs: Dictionary = {}
## Furthest phase the player has entered; the pause menu only offers phases up to here.
var highest_stage: int = Stage.CELL
## Last played phase; "Fortsetzen" returns here even when the game was saved in menu or studio.
var resume_stage: int = Stage.CELL


func _ready() -> void:
	_init_default_dnas()
	_parse_launch_args()


func _init_default_dnas() -> void:
	active_cell_dna = _make_default_cell_dna()
	active_creature_dna = _make_default_creature_dna()
	outfit_dna = _make_default_outfit_dna()
	vehicle_dna = _make_default_vehicle_dna()
	building_dna = _make_default_building_dna()
	spaceship_dna = _make_default_spaceship_dna()


func reset_new_game() -> void:
	species_name = "Gloopito"
	planet_name = "Gloopia"
	dna_points = 120
	food_points = 40
	sporebucks = 3500
	stage_progress = 0.0
	difficulty = "normal"
	starter_diet = "herbivore"
	consequence_history.clear()
	timeline_events.clear()
	unlocked_milestones.clear()
	ur_mutations.clear()
	cell_stay_tier = 1
	creature_stay_tier = 1
	last_active_unix = 0
	pending_idle_reward = {}
	weekly_challenge_progress = {}
	run_stats = _make_default_run_stats()
	stage_runs.clear()
	highest_stage = Stage.CELL
	resume_stage = Stage.CELL
	_init_default_dnas()
	add_timeline_event("Der erste Tropfen fällt auf %s: Erste Zelle '%s' erwacht!" % [planet_name, species_name])
	resources_changed.emit()


func configure_new_planet_game(p_species: String, p_planet: String, p_diet: String, p_diff: String) -> void:
	reset_new_game()
	if not p_species.strip_edges().is_empty():
		species_name = p_species.strip_edges()
	if not p_planet.strip_edges().is_empty():
		planet_name = p_planet.strip_edges()
	starter_diet = p_diet
	difficulty = p_diff
	# Apply herbivore (Green Filter Mouth) vs Carnivore (Red Jaw Mouth) starter cell
	active_cell_dna["name"] = species_name
	active_creature_dna["name"] = species_name
	var parts: Array = active_cell_dna["parts"]
	if not parts.is_empty():
		(parts[0] as Dictionary)["id"] = "cell_jaw_mouth" if p_diet == "carnivore" else "cell_filter_mouth"
	var cols: Dictionary = active_cell_dna["colors"]
	if p_diet == "carnivore":
		cols["base"] = "#f25c54"
		cols["coat"] = "#9e2a2b"
		cols["detail"] = "#ffd166"
	else:
		cols["base"] = "#2ed9b8"
		cols["coat"] = "#167a8c"
		cols["detail"] = "#ffe680"
	timeline_events.clear()
	add_timeline_event("Der erste Tropfen fällt auf %s: %s (%s) beginnt die Evolution!" % [
		planet_name, species_name, "Fleischfresser" if p_diet == "carnivore" else "Pflanzenfresser"
	])
	resources_changed.emit()


func add_timeline_event(text: String) -> void:
	timeline_events.append(text)
	while timeline_events.size() > MAX_TIMELINE_EVENTS:
		timeline_events.pop_front()


func play_story_cutscene(cutscene_id: String, next_stage: int) -> void:
	if story_cutscene_router.is_valid():
		story_cutscene_router.call(cutscene_id, next_stage)
	else:
		go_to_stage(next_stage)


func _parse_launch_args() -> void:
	var all_args: PackedStringArray = OS.get_cmdline_args()
	all_args.append_array(OS.get_cmdline_user_args())
	for arg: String in all_args:
		if arg.begins_with("--stage="):
			pending_launch_stage = arg.substr(8).strip_edges().to_lower()
		elif arg.begins_with("--orientation="):
			orientation_mode = arg.substr(14).strip_edges().to_lower()
		elif arg.begins_with("--control="):
			control_mode = arg.substr(10).strip_edges().to_lower()


func stage_from_slug(slug: String) -> int:
	match slug:
		"menu", "main_menu":
			return Stage.MAIN_MENU
		"spike", "orientation_spike":
			return Stage.ORIENTATION_SPIKE
		"cell":
			return Stage.CELL
		"creature":
			return Stage.CREATURE
		"tribal":
			return Stage.TRIBAL
		"civ", "civilization":
			return Stage.CIV
		"space":
			return Stage.SPACE
		"editor":
			return Stage.EDITOR
		"raid":
			return Stage.RAID
		_:
			return Stage.MAIN_MENU


## Asks the running phase to write its progress into stage_runs.
func capture_stage_run() -> void:
	if is_inside_tree():
		get_tree().call_group("stage_run", "store_run")


func set_stage_run(stage: int, run: Dictionary) -> void:
	stage_runs[str(stage)] = run


func get_stage_run(stage: int) -> Dictionary:
	var run: Variant = stage_runs.get(str(stage), null)
	return (run as Dictionary).duplicate(true) if run is Dictionary else {}


func clear_stage_run(stage: int) -> void:
	stage_runs.erase(str(stage))


## Copies saved values into a live dictionary. JSON turns every number into a float,
## so each value takes the type it already has in the target.
static func merge_run(target: Dictionary, saved: Dictionary) -> void:
	for key: Variant in saved.keys():
		var val: Variant = saved[key]
		var old: Variant = target.get(key, null)
		if old is Dictionary and val is Dictionary:
			merge_run(old as Dictionary, val as Dictionary)
		elif old is bool:
			target[key] = bool(val) if (val is bool or val is float or val is int) else old
		elif old is int:
			target[key] = int(val) if (val is float or val is int) else old
		elif old is float:
			target[key] = float(val) if (val is float or val is int) else old
		elif old is String:
			target[key] = str(val)
		elif old == null:
			target[key] = int(val) if (val is float and val == floorf(val) and absf(val) < 1e9) else val


func get_difficulty_damage_mult() -> float:
	match difficulty:
		"easy":
			return 0.6
		"hard":
			return 1.45
	return 1.0


func get_difficulty_health_mult() -> float:
	match difficulty:
		"easy":
			return 0.8
		"hard":
			return 1.3
	return 1.0


## The tribe wears its clothes on the creature the player built, not on a stock body.
func dress_creature_for_tribe() -> void:
	var dressed: Dictionary = active_creature_dna.duplicate(true)
	var parts: Array = []
	var raw_parts: Variant = dressed.get("parts", [])
	if raw_parts is Array:
		for p: Variant in (raw_parts as Array):
			if p is Dictionary and not str((p as Dictionary).get("id", "")).begins_with("outfit_"):
				parts.append(p)
	var worn: Variant = outfit_dna.get("parts", [])
	if worn is Array:
		for p: Variant in (worn as Array):
			if p is Dictionary and str((p as Dictionary).get("id", "")).begins_with("outfit_"):
				parts.append((p as Dictionary).duplicate(true))
	dressed["parts"] = parts
	dressed["mode"] = str(outfit_dna.get("mode", "outfit"))
	outfit_dna = dressed


func go_to_stage(stage: int, params: Dictionary = {}) -> void:
	capture_stage_run()
	if stage >= Stage.CELL and stage <= Stage.SPACE:
		highest_stage = maxi(highest_stage, stage)
		resume_stage = stage
	previous_stage = current_stage
	current_stage = stage
	if stage_router.is_valid():
		stage_router.call(stage, params)
	stage_changed.emit(stage, params)
	if stage != Stage.ORIENTATION_SPIKE:
		var swm: Node = get_node_or_null("/root/SharedWorldManager")
		if swm != null and is_instance_valid(swm) and swm.has_method("sync_now"):
			swm.call("sync_now")


func open_editor(mode: String, return_stage: int) -> void:
	editor_mode = mode
	editor_return_stage = return_stage
	go_to_stage(Stage.EDITOR, {"mode": mode, "return_stage": return_stage})


func get_dna_for_mode(mode: String) -> Dictionary:
	match mode:
		"cell":
			return active_cell_dna
		"creature":
			return active_creature_dna
		"outfit":
			return outfit_dna
		"vehicle":
			return vehicle_dna
		"building":
			return building_dna
		"spaceship":
			return spaceship_dna
		_:
			return active_creature_dna


func set_dna_for_mode(mode: String, dna: Dictionary) -> void:
	match mode:
		"cell":
			active_cell_dna = dna.duplicate(true)
		"creature":
			active_creature_dna = dna.duplicate(true)
		"outfit":
			outfit_dna = dna.duplicate(true)
		"vehicle":
			vehicle_dna = dna.duplicate(true)
		"building":
			building_dna = dna.duplicate(true)
		"spaceship":
			spaceship_dna = dna.duplicate(true)
	resources_changed.emit()


func unlock_part(part_id: String) -> bool:
	if unlocked_parts.has(part_id):
		return false
	unlocked_parts.append(part_id)
	resources_changed.emit()
	return true


func add_dna(amount: int) -> void:
	dna_points = _safe_add_resource(dna_points, amount)
	resources_changed.emit()


func spend_dna(amount: int) -> bool:
	if amount < 0:
		return false
	dna_points = _safe_resource(dna_points, 0)
	if dna_points < amount:
		return false
	dna_points -= amount
	resources_changed.emit()
	return true


func add_food(amount: int) -> void:
	food_points = _safe_add_resource(food_points, amount)
	resources_changed.emit()


func add_sporebucks(amount: int) -> void:
	sporebucks = _safe_add_resource(sporebucks, amount)
	resources_changed.emit()


func record_trait(stage_key: String, trait_color: int) -> void:
	var clean_key: String = stage_key.strip_edges().to_lower()
	if clean_key not in ["cell", "creature", "tribal", "civ"]:
		return
	var safe_color: int = trait_color if (trait_color == TraitColor.RED or trait_color == TraitColor.GREEN or trait_color == TraitColor.BLUE) else TraitColor.BLUE
	consequence_history[clean_key] = safe_color
	trait_recorded.emit(clean_key, safe_color)
	resources_changed.emit()


func unlock_milestone(milestone_id: String) -> bool:
	var clean_id: String = milestone_id.strip_edges()
	if clean_id.is_empty() or unlocked_milestones.has(clean_id):
		return false
	unlocked_milestones.append(clean_id)
	resources_changed.emit()
	if online_enabled and (
		clean_id == "cell_complete"
		or clean_id == "creature_complete"
		or clean_id == "tribal_complete"
		or clean_id == "civ_complete"
	):
		var swm: Node = get_node_or_null("/root/SharedWorldManager")
		if swm != null and is_instance_valid(swm) and swm.has_method("announce_graduation"):
			var stage_key: String = clean_id.trim_suffix("_complete")
			var trait_val: int = int(consequence_history.get(stage_key, TraitColor.BLUE))
			swm.call("announce_graduation", stage_key, trait_val)
	return true


func has_milestone(milestone_id: String) -> bool:
	return unlocked_milestones.has(milestone_id.strip_edges())


func unlock_ur_mutation(mut_id: String) -> bool:
	var clean_id: String = mut_id.strip_edges()
	if clean_id.is_empty() or ur_mutations.has(clean_id):
		return false
	ur_mutations.append(clean_id)
	resources_changed.emit()
	return true


func has_ur_mutation(mut_id: String) -> bool:
	return ur_mutations.has(mut_id.strip_edges())


func get_ur_mutation_bonuses() -> Dictionary:
	var bonuses: Dictionary = {
		"speed_mult": 1.0,
		"hp_bonus": 0,
		"sense_mult": 1.0,
		"dna_mult": 1.0,
		"thorns_bonus": 0,
	}
	var seen: Dictionary = {}
	for mut_id: String in ur_mutations:
		var clean_id: String = mut_id.strip_edges()
		if clean_id.is_empty() or seen.has(clean_id):
			continue
		seen[clean_id] = true
		match clean_id:
			"ur_biolum":
				bonuses["dna_mult"] = float(bonuses["dna_mult"]) + 0.15
				bonuses["sense_mult"] = float(bonuses["sense_mult"]) + 0.12
			"ur_carapace":
				bonuses["hp_bonus"] = int(bonuses["hp_bonus"]) + 25
				bonuses["thorns_bonus"] = int(bonuses["thorns_bonus"]) + 4
			"ur_flagella":
				bonuses["speed_mult"] = float(bonuses["speed_mult"]) + 0.14
			"ur_keen_eye":
				bonuses["sense_mult"] = float(bonuses["sense_mult"]) + 0.25
			"ur_crystal_coat":
				bonuses["hp_bonus"] = int(bonuses["hp_bonus"]) + 35
				bonuses["thorns_bonus"] = int(bonuses["thorns_bonus"]) + 6
			"ur_apex_roar":
				bonuses["dna_mult"] = float(bonuses["dna_mult"]) + 0.20
				bonuses["speed_mult"] = float(bonuses["speed_mult"]) + 0.08
			"ur_tribal_totem":
				bonuses["hp_bonus"] = int(bonuses["hp_bonus"]) + 20
				bonuses["dna_mult"] = float(bonuses["dna_mult"]) + 0.15
	return bonuses


func compute_idle_reward(now_unix: int = -1) -> Dictionary:
	var now: int = _safe_unix(now_unix, 0) if now_unix > 0 else _get_now_unix()
	var last_t: int = _safe_unix(last_active_unix, 0)
	if last_t <= 0 or now <= 0 or now <= last_t:
		pending_idle_reward = {}
		return {}
	var raw_elapsed: int = now - last_t
	if raw_elapsed < MIN_IDLE_ELAPSED_SEC:
		pending_idle_reward = {}
		return {}
	var elapsed: int = mini(raw_elapsed, MAX_IDLE_ELAPSED_SEC)
	var mins: float = float(elapsed) / 60.0
	var bonuses: Dictionary = get_ur_mutation_bonuses()
	var dna_mult: float = clampf(_safe_float(bonuses.get("dna_mult", 1.0), 1.0), 0.0, 100.0)
	var raw_dna: float = mins * 0.45 * dna_mult
	var raw_food: float = mins * 0.2
	var raw_sb: float = mins * 6.0
	var dna_amt: int = clampi(int(round(raw_dna)) if is_finite(raw_dna) else 0, 5, MAX_IDLE_DNA)
	var food_amt: int = clampi(int(round(raw_food)) if is_finite(raw_food) else 0, 0, MAX_IDLE_FOOD)
	var sb_amt: int = clampi(int(round(raw_sb)) if is_finite(raw_sb) else 0, 0, MAX_IDLE_SPOREBUCKS)
	pending_idle_reward = {
		"dna": dna_amt,
		"food": food_amt,
		"sporebucks": sb_amt,
		"elapsed_sec": elapsed,
		"claimed": false,
	}
	return pending_idle_reward.duplicate(true)


func claim_idle_reward() -> Dictionary:
	if pending_idle_reward.is_empty() or bool(pending_idle_reward.get("claimed", false)):
		pending_idle_reward = {}
		return {}
	var dna_amt: int = clampi(_safe_int(pending_idle_reward.get("dna", 0), 0), 0, MAX_IDLE_DNA)
	var food_amt: int = clampi(_safe_int(pending_idle_reward.get("food", 0), 0), 0, MAX_IDLE_FOOD)
	var sb_amt: int = clampi(_safe_int(pending_idle_reward.get("sporebucks", 0), 0), 0, MAX_IDLE_SPOREBUCKS)
	var elapsed_sec: int = clampi(_safe_int(pending_idle_reward.get("elapsed_sec", 0), 0), 0, MAX_IDLE_ELAPSED_SEC)
	if dna_amt <= 0 and food_amt <= 0 and sb_amt <= 0:
		pending_idle_reward = {}
		return {}
	var claimed: Dictionary = {
		"dna": dna_amt,
		"food": food_amt,
		"sporebucks": sb_amt,
		"elapsed_sec": elapsed_sec,
		"claimed": true,
	}
	# Clear pending state before emitting resources_changed to prevent re-entrant double claims.
	pending_idle_reward = {}
	last_active_unix = maxi(_safe_unix(last_active_unix, 0), _get_now_unix())
	dna_points = _safe_add_resource(dna_points, dna_amt)
	food_points = _safe_add_resource(food_points, food_amt)
	sporebucks = _safe_add_resource(sporebucks, sb_amt)
	add_timeline_event("Rückkehr-Bonus abgeholt: +%d DNA, +%d Nahrung, +%d Lumen" % [
		dna_amt,
		food_amt,
		sb_amt,
	])
	resources_changed.emit()
	return claimed


static func _get_challenge_defs(week_idx: int) -> Array[Dictionary]:
	var week_bonus: int = maxi(0, week_idx) % 2
	return [
		{
			"id": "cell_alpha_hunt",
			"stage": "cell",
			"title": "Besiege %d Alpha-Zellen" % (2 + week_bonus),
			"icon": "strike",
			"target": 2 + week_bonus,
			"reward_dna": 45,
			"reward_mut": "ur_carapace",
		},
		{
			"id": "cell_dna_feast",
			"stage": "cell",
			"title": "Sammle %d Zell-Bissen" % (8 + week_bonus * 2),
			"icon": "dna",
			"target": 8 + week_bonus * 2,
			"reward_dna": 35,
			"reward_mut": "ur_biolum",
		},
		{
			"id": "creature_alpha_pack",
			"stage": "creature",
			"title": "Bezwinge %d Rudel-Alphas" % (2 + week_bonus),
			"icon": "star",
			"target": 2 + week_bonus,
			"reward_dna": 60,
			"reward_mut": "ur_apex_roar",
		},
		{
			"id": "creature_biome_scout",
			"stage": "creature",
			"title": "Entdecke %d Fossilien/Nester" % (3 + week_bonus),
			"icon": "fossil",
			"target": 3 + week_bonus,
			"reward_dna": 50,
			"reward_mut": "ur_keen_eye",
		},
		{
			"id": "tribal_revier_ally",
			"stage": "tribal",
			"title": "Überzeuge %d Nachbarstämme" % 2,
			"icon": "dance",
			"target": 2,
			"reward_dna": 75,
			"reward_mut": "ur_tribal_totem",
		},
		{
			"id": "civ_trade_empire",
			"stage": "civ",
			"title": "Gewinne %d Städte durch Handel/Kraft" % 2,
			"icon": "city",
			"target": 2,
			"reward_dna": 90,
			"reward_mut": "ur_crystal_coat",
		},
		{
			"id": "space_terra_boom",
			"stage": "space",
			"title": "Bringe %d Planeten auf T3" % 2,
			"icon": "planet",
			"target": 2,
			"reward_dna": 120,
			"reward_mut": "ur_flagella",
		},
	]


func get_weekly_challenges(stage_key: String = "") -> Array[Dictionary]:
	var week_idx: int = _get_current_week_index()
	var saved_week: int = _safe_int(weekly_challenge_progress.get("_week", week_idx), week_idx)
	if saved_week < week_idx:
		weekly_challenge_progress = {"_week": week_idx, "_completed": {}}
	var completed_var: Variant = weekly_challenge_progress.get("_completed", {})
	var completed_map: Dictionary = completed_var as Dictionary if completed_var is Dictionary else {}
	var defs: Array[Dictionary] = _get_challenge_defs(week_idx)

	var result: Array[Dictionary] = []
	var filter_stage: String = stage_key.strip_edges().to_lower()
	for d: Dictionary in defs:
		var cid: String = str(d["id"])
		var stg: String = str(d["stage"])
		if not filter_stage.is_empty() and stg != filter_stage:
			continue
		var tgt: int = maxi(1, _safe_int(d["target"], 1))
		var prog: int = clampi(_safe_int(weekly_challenge_progress.get(cid, 0), 0), 0, tgt)
		var is_done: bool = bool(completed_map.get(cid, false)) or prog >= tgt
		result.append({
			"id": cid,
			"stage": stg,
			"title": str(d["title"]),
			"icon": str(d["icon"]),
			"target": tgt,
			"progress": prog,
			"reward_dna": maxi(0, _safe_int(d["reward_dna"], 0)),
			"reward_mut": str(d["reward_mut"]),
			"completed": is_done,
		})
	return result


func record_challenge_progress(challenge_id: String, delta: int = 1) -> bool:
	var clean_id: String = challenge_id.strip_edges()
	if clean_id.is_empty() or delta <= 0:
		return false
	var week_idx: int = _get_current_week_index()
	var saved_week: int = _safe_int(weekly_challenge_progress.get("_week", week_idx), week_idx)
	if saved_week < week_idx:
		weekly_challenge_progress = {"_week": week_idx, "_completed": {}}
	elif not weekly_challenge_progress.has("_week"):
		weekly_challenge_progress["_week"] = week_idx
	var completed_var: Variant = weekly_challenge_progress.get("_completed", {})
	var completed_map: Dictionary = completed_var as Dictionary if completed_var is Dictionary else {}
	weekly_challenge_progress["_completed"] = completed_map

	var matched: Dictionary = {}
	for ch: Dictionary in _get_challenge_defs(week_idx):
		if str(ch.get("id", "")) == clean_id:
			matched = ch
			break
	if matched.is_empty():
		return false

	if bool(completed_map.get(clean_id, false)):
		return false

	var tgt: int = maxi(1, _safe_int(matched.get("target", 1), 1))
	var cur_prog: int = clampi(_safe_int(weekly_challenge_progress.get(clean_id, 0), 0), 0, tgt)
	if cur_prog >= tgt:
		completed_map[clean_id] = true
		weekly_challenge_progress[clean_id] = tgt
		return false

	var remaining: int = tgt - cur_prog
	var new_prog: int = cur_prog + mini(delta, remaining)
	weekly_challenge_progress[clean_id] = new_prog

	if new_prog >= tgt:
		completed_map[clean_id] = true
		var reward_dna: int = clampi(_safe_int(matched.get("reward_dna", 0), 0), 0, MAX_RESOURCE_VALUE)
		if reward_dna > 0:
			dna_points = _safe_add_resource(dna_points, reward_dna)
		var reward_mut: String = str(matched.get("reward_mut", "")).strip_edges()
		if not reward_mut.is_empty() and not ur_mutations.has(reward_mut):
			ur_mutations.append(reward_mut)
		add_timeline_event("Wochen-Challenge abgeschlossen: %s (+%d DNA)" % [str(matched.get("title", clean_id)), reward_dna])
		resources_changed.emit()
		return true

	resources_changed.emit()
	return false


func start_micro_run(stage_key: String) -> Dictionary:
	var key: String = stage_key.strip_edges().to_lower()
	var target: int = 2
	var label: String = "2 Ziele"
	match key:
		"cell":
			target = 3
			label = "3 DNA-Ziele"
		"creature":
			target = 2
			label = "2 Rivalen/Fossilien"
		"tribal":
			target = 2
			label = "2 Stämme überzeugen"
		"civ":
			target = 2
			label = "2 Städte gewinnen"
		"space":
			target = 2
			label = "2 Planeten erkunden"
	run_stats = {
		"run_active": true,
		"run_elapsed": 0.0,
		"dna_earned": 0,
		"alphas_defeated": 0,
		"parts_found": 0,
		"goal_target": target,
		"goal_progress": 0,
		"goal_label": label,
		"ready_for_editor": false,
	}
	resources_changed.emit()
	return run_stats.duplicate(true)


func advance_micro_run(delta: int = 1, dna_delta: int = 0, is_alpha: bool = false) -> Dictionary:
	var prog: int = _safe_add_resource(_safe_resource(run_stats.get("goal_progress", 0), 0), maxi(0, delta))
	var earned: int = _safe_add_resource(_safe_resource(run_stats.get("dna_earned", 0), 0), maxi(0, dna_delta))
	var alphas: int = _safe_resource(run_stats.get("alphas_defeated", 0), 0)
	if is_alpha:
		alphas = _safe_add_resource(alphas, 1)
	var target: int = maxi(1, _safe_resource(run_stats.get("goal_target", 3), 3))
	var ready: bool = bool(run_stats.get("ready_for_editor", false))
	if prog >= target or earned >= 40:
		ready = true
	run_stats["goal_progress"] = prog
	run_stats["dna_earned"] = earned
	run_stats["alphas_defeated"] = alphas
	run_stats["ready_for_editor"] = ready
	resources_changed.emit()
	return run_stats.duplicate(true)


static func _make_default_run_stats() -> Dictionary:
	return {
		"run_active": false,
		"run_elapsed": 0.0,
		"dna_earned": 0,
		"alphas_defeated": 0,
		"parts_found": 0,
		"goal_target": 3,
		"goal_progress": 0,
		"goal_label": "",
		"ready_for_editor": false,
	}


func get_trait_label(trait_color: int) -> String:
	match trait_color:
		TraitColor.RED:
			return "Rot (Aggressiv)"
		TraitColor.GREEN:
			return "Grün (Harmonisch)"
		TraitColor.BLUE:
			return "Blau (Ausgewogen/Wirtschaft)"
		_:
			return "Unbekannt"


static func compute_archetype(history: Dictionary) -> int:
	var required: Array[String] = ["cell", "creature", "tribal", "civ"]
	for key: String in required:
		if not history.has(key):
			return Archetype.WANDERER

	var r: int = 0
	var g: int = 0
	var b: int = 0
	for key: String in required:
		var c: int = int(history[key])
		if c == TraitColor.RED:
			r += 1
		elif c == TraitColor.GREEN:
			g += 1
		elif c == TraitColor.BLUE:
			b += 1

	if r >= 3:
		return Archetype.WARRIOR
	if g >= 3:
		return Archetype.SHAMAN
	if b >= 3:
		return Archetype.TRADER
	if r == 2 and g == 2:
		return Archetype.ZEALOT
	if r == 2 and b == 2:
		return Archetype.SCIENTIST
	if g == 2 and b == 2:
		return Archetype.BARD
	if g == 2 and r == 1 and b == 1:
		return Archetype.ECOLOGIST
	if b == 2 and g == 1 and r == 1:
		return Archetype.DIPLOMAT
	if r == 2 and g == 1 and b == 1:
		return Archetype.KNIGHT
	return Archetype.WANDERER


func get_current_archetype() -> int:
	return compute_archetype(consequence_history)


static func get_archetype_info(arch: int) -> Dictionary:
	match arch:
		Archetype.WARRIOR:
			return {
				"id": "warrior",
				"name": "Brandung",
				"icon": "combat",
				"color": Color(0.95, 0.32, 0.28),
				"description": "Kommt mit Wucht und nie allein. Drei Wogen brechen als Geleitschiffe an deiner Seite hervor.",
				"superpower_name": "Drei Wogen",
				"superpower_id": "raider_rally",
				"cooldown": 25.0,
			}
		Archetype.SHAMAN:
			return {
				"id": "shaman",
				"name": "Quellkind",
				"icon": "planet",
				"color": Color(0.32, 0.88, 0.48),
				"description": "Spürt den ersten Tropfen, egal wie fern. Der Rückfluss trägt dich sofort zur Heimatwelt.",
				"superpower_name": "Rückfluss",
				"superpower_id": "return_ticket",
				"cooldown": 15.0,
			}
		Archetype.TRADER:
			return {
				"id": "trader",
				"name": "Goldader",
				"icon": "gold",
				"color": Color(0.32, 0.68, 0.98),
				"description": "Wo andere Leere sehen, sammelt sich Licht. Ein Regen aus Lumen füllt deine Speicher.",
				"superpower_name": "Lumenregen",
				"superpower_id": "cash_infusion",
				"cooldown": 22.0,
			}
		Archetype.ZEALOT:
			return {
				"id": "zealot",
				"name": "Tiefensog",
				"icon": "charm",
				"color": Color(0.95, 0.62, 0.25),
				"description": "Zieht Welten an, bis sie freiwillig mitströmen. Eine fremde Kolonie im System schließt sich an.",
				"superpower_name": "Mitströmen",
				"superpower_id": "fanatical_frenzy",
				"cooldown": 35.0,
			}
		Archetype.SCIENTIST:
			return {
				"id": "scientist",
				"name": "Lotgänger",
				"icon": "dna",
				"color": Color(0.68, 0.45, 0.98),
				"description": "Misst, was unter allem liegt. Ein Druckstoß aus der Tiefe wirft feindliche Flotten zurück.",
				"superpower_name": "Druckstoß",
				"superpower_id": "gravitation_wave",
				"cooldown": 30.0,
			}
		Archetype.BARD:
			return {
				"id": "bard",
				"name": "Nachhall",
				"icon": "sing",
				"color": Color(0.45, 0.92, 0.84),
				"description": "Jeder Ton zieht Kreise. Die Stille danach beruhigt alle Reiche im Sektor.",
				"superpower_name": "Ruhige See",
				"superpower_id": "soothing_song",
				"cooldown": 25.0,
			}
		Archetype.ECOLOGIST:
			return {
				"id": "ecologist",
				"name": "Moorhüter",
				"icon": "leaf",
				"color": Color(0.42, 0.90, 0.36),
				"description": "Kennt jede Wurzel und jeden Tümpel. Grüner Regen heilt Klima und Leben eines Planeten.",
				"superpower_name": "Grüner Regen",
				"superpower_id": "safari_vacuum",
				"cooldown": 20.0,
			}
		Archetype.DIPLOMAT:
			return {
				"id": "diplomat",
				"name": "Mündung",
				"icon": "diplomacy",
				"color": Color(0.46, 0.78, 0.96),
				"description": "Wo Flüsse sich treffen, ruht der Streit. Windstille legt feindliche Schiffe und Geschütze lahm.",
				"superpower_name": "Windstille",
				"superpower_id": "static_cling",
				"cooldown": 20.0,
			}
		Archetype.KNIGHT:
			return {
				"id": "knight",
				"name": "Dammwacht",
				"icon": "shield",
				"color": Color(0.98, 0.82, 0.34),
				"description": "Steht, wenn andere weichen. Ein treues Beiboot kämpft an deiner Seite.",
				"superpower_name": "Beiboot",
				"superpower_id": "summon_mini_u",
				"cooldown": 25.0,
			}
		_:
			return {
				"id": "wanderer",
				"name": "Treibgut",
				"icon": "boost",
				"color": Color(0.75, 0.82, 0.90),
				"description": "Gehört nirgendwohin und kommt überall an. Ein Quellschub lädt Schiff und Schilde auf.",
				"superpower_name": "Quellschub",
				"superpower_id": "wanderer_boost",
				"cooldown": 12.0,
			}


func get_consequence_passive_bonuses() -> Dictionary:
	var bonuses: Dictionary = {
		"weapon_mult": 1.0,
		"health_mult": 1.0,
		"speed_mult": 1.0,
		"social_mult": 1.0,
		"income_mult": 1.0,
		"diplomacy_bonus": 0.0,
	}
	var cell_t: int = int(consequence_history.get("cell", -1))
	if cell_t == TraitColor.RED:
		bonuses["weapon_mult"] = float(bonuses["weapon_mult"]) + 0.25
	elif cell_t == TraitColor.GREEN:
		bonuses["social_mult"] = float(bonuses["social_mult"]) + 0.25
	elif cell_t == TraitColor.BLUE:
		bonuses["speed_mult"] = float(bonuses["speed_mult"]) + 0.15

	var creature_t: int = int(consequence_history.get("creature", -1))
	if creature_t == TraitColor.RED:
		bonuses["health_mult"] = float(bonuses["health_mult"]) + 0.25
	elif creature_t == TraitColor.GREEN:
		bonuses["social_mult"] = float(bonuses["social_mult"]) + 0.25
	elif creature_t == TraitColor.BLUE:
		bonuses["speed_mult"] = float(bonuses["speed_mult"]) + 0.25

	var tribal_t: int = int(consequence_history.get("tribal", -1))
	if tribal_t == TraitColor.RED:
		bonuses["weapon_mult"] = float(bonuses["weapon_mult"]) + 0.25
	elif tribal_t == TraitColor.GREEN:
		bonuses["diplomacy_bonus"] = float(bonuses["diplomacy_bonus"]) + 15.0
	elif tribal_t == TraitColor.BLUE:
		bonuses["income_mult"] = float(bonuses["income_mult"]) + 0.20

	var civ_t: int = int(consequence_history.get("civ", -1))
	if civ_t == TraitColor.RED:
		bonuses["weapon_mult"] = float(bonuses["weapon_mult"]) + 0.25
	elif civ_t == TraitColor.GREEN:
		bonuses["diplomacy_bonus"] = float(bonuses["diplomacy_bonus"]) + 20.0
	elif civ_t == TraitColor.BLUE:
		bonuses["income_mult"] = float(bonuses["income_mult"]) + 0.50

	return bonuses


func serialize_state() -> Dictionary:
	return {
		"version": 1,
		"species_name": species_name,
		"planet_name": planet_name,
		"current_stage": current_stage if current_stage >= Stage.CELL and current_stage <= Stage.SPACE else resume_stage,
		"dna_points": _safe_resource(dna_points, 0),
		"food_points": _safe_resource(food_points, 0),
		"sporebucks": _safe_resource(sporebucks, 0),
		"stage_progress": maxf(0.0, _safe_float(stage_progress, 0.0)),
		"unlocked_parts": unlocked_parts.duplicate(),
		"consequence_history": consequence_history.duplicate(true),
		"active_cell_dna": active_cell_dna.duplicate(true),
		"active_creature_dna": active_creature_dna.duplicate(true),
		"outfit_dna": outfit_dna.duplicate(true),
		"vehicle_dna": vehicle_dna.duplicate(true),
		"building_dna": building_dna.duplicate(true),
		"spaceship_dna": spaceship_dna.duplicate(true),
		"control_mode": control_mode,
		"orientation_mode": orientation_mode,
		"online_enabled": online_enabled,
		"player_handle": _sanitize_trimmed_string(player_handle, DEFAULT_PLAYER_HANDLE, MAX_PLAYER_HANDLE_LEN),
		"player_id": _sanitize_trimmed_string(player_id, "", MAX_PLAYER_ID_LEN),
		"server_url": _sanitize_trimmed_string(server_url, "", MAX_SERVER_URL_LEN),
		"starter_diet": starter_diet,
		"difficulty": difficulty,
		"timeline_events": timeline_events.duplicate(),
		"unlocked_milestones": unlocked_milestones.duplicate(),
		"ur_mutations": ur_mutations.duplicate(),
		"cell_stay_tier": clampi(cell_stay_tier, 1, MAX_RESOURCE_VALUE),
		"creature_stay_tier": clampi(creature_stay_tier, 1, MAX_RESOURCE_VALUE),
		"last_active_unix": _safe_unix(last_active_unix, 0),
		"pending_idle_reward": _sanitize_idle_reward(pending_idle_reward),
		"weekly_challenge_progress": _sanitize_weekly_challenge_progress(weekly_challenge_progress),
		"run_stats": _sanitize_run_stats(run_stats),
		"stage_runs": stage_runs.duplicate(true),
		"highest_stage": clampi(highest_stage, Stage.CELL, Stage.SPACE),
	}


func deserialize_state(data: Dictionary) -> void:
	var s_name: String = str(data.get("species_name", "Gloopito")).strip_edges()
	species_name = s_name if not s_name.is_empty() else "Gloopito"
	var p_name: String = str(data.get("planet_name", "Gloopia")).strip_edges()
	planet_name = p_name if not p_name.is_empty() else "Gloopia"
	current_stage = clampi(_safe_int(data.get("current_stage", Stage.CELL), Stage.CELL), Stage.MAIN_MENU, Stage.EDITOR)
	dna_points = _safe_resource(data.get("dna_points", 120), 120)
	food_points = _safe_resource(data.get("food_points", 40), 40)
	sporebucks = _safe_resource(data.get("sporebucks", 3500), 3500)
	stage_progress = maxf(0.0, _safe_float(data.get("stage_progress", 0.0), 0.0))

	unlocked_parts.clear()
	var parts_raw: Variant = data.get("unlocked_parts", [])
	if parts_raw is Array:
		for p: Variant in (parts_raw as Array):
			var p_str: String = str(p).strip_edges()
			if not p_str.is_empty() and not unlocked_parts.has(p_str):
				unlocked_parts.append(p_str)

	consequence_history = {}
	var ch: Variant = data.get("consequence_history", {})
	if ch is Dictionary:
		var ch_dict: Dictionary = ch as Dictionary
		for key_var: Variant in ch_dict.keys():
			var key_str: String = str(key_var).strip_edges()
			if key_str.is_empty():
				continue
			var trait_val: int = _safe_int(ch_dict[key_var], -1)
			if trait_val >= TraitColor.RED and trait_val <= TraitColor.BLUE:
				consequence_history[key_str] = trait_val

	active_cell_dna = _safe_dict_or_default(data.get("active_cell_dna", null), _make_default_cell_dna())
	active_creature_dna = _safe_dict_or_default(data.get("active_creature_dna", null), _make_default_creature_dna())
	outfit_dna = _safe_dict_or_default(data.get("outfit_dna", null), _make_default_outfit_dna())
	vehicle_dna = _safe_dict_or_default(data.get("vehicle_dna", null), _make_default_vehicle_dna())
	building_dna = _safe_dict_or_default(data.get("building_dna", null), _make_default_building_dna())
	spaceship_dna = _safe_dict_or_default(data.get("spaceship_dna", null), _make_default_spaceship_dna())
	control_mode = str(data.get("control_mode", "drag"))
	orientation_mode = str(data.get("orientation_mode", "adaptive_landscape"))
	if data.has("online_enabled"):
		online_enabled = _sanitize_bool(data.get("online_enabled", false), false)
	if data.has("player_handle"):
		var clean_handle: String = _sanitize_trimmed_string(data.get("player_handle", DEFAULT_PLAYER_HANDLE), DEFAULT_PLAYER_HANDLE, MAX_PLAYER_HANDLE_LEN)
		player_handle = clean_handle if not clean_handle.is_empty() else DEFAULT_PLAYER_HANDLE
	if data.has("player_id"):
		player_id = _sanitize_trimmed_string(data.get("player_id", ""), "", MAX_PLAYER_ID_LEN)
	if data.has("server_url"):
		server_url = _sanitize_trimmed_string(data.get("server_url", ""), "", MAX_SERVER_URL_LEN)
	starter_diet = str(data.get("starter_diet", "herbivore"))
	difficulty = str(data.get("difficulty", "normal"))
	timeline_events.clear()
	var tl_raw: Variant = data.get("timeline_events", [])
	if tl_raw is Array:
		for ev: Variant in (tl_raw as Array):
			timeline_events.append(str(ev))
		while timeline_events.size() > MAX_TIMELINE_EVENTS:
			timeline_events.pop_front()

	unlocked_milestones.clear()
	var ms_raw: Variant = data.get("unlocked_milestones", [])
	if ms_raw is Array:
		for ms: Variant in (ms_raw as Array):
			var ms_str: String = str(ms).strip_edges()
			if not ms_str.is_empty() and not unlocked_milestones.has(ms_str):
				unlocked_milestones.append(ms_str)

	ur_mutations.clear()
	var mut_raw: Variant = data.get("ur_mutations", [])
	if mut_raw is Array:
		for m: Variant in (mut_raw as Array):
			var m_str: String = str(m).strip_edges()
			if not m_str.is_empty() and not ur_mutations.has(m_str):
				ur_mutations.append(m_str)

	cell_stay_tier = clampi(_safe_int(data.get("cell_stay_tier", 1), 1), 1, MAX_RESOURCE_VALUE)
	creature_stay_tier = clampi(_safe_int(data.get("creature_stay_tier", 1), 1), 1, MAX_RESOURCE_VALUE)
	last_active_unix = _safe_unix(data.get("last_active_unix", 0), 0)
	pending_idle_reward = _sanitize_idle_reward(data.get("pending_idle_reward", null))
	weekly_challenge_progress = _sanitize_weekly_challenge_progress(data.get("weekly_challenge_progress", null))
	run_stats = _sanitize_run_stats(data.get("run_stats", null))
	var runs_raw: Variant = data.get("stage_runs", null)
	stage_runs = (runs_raw as Dictionary).duplicate(true) if runs_raw is Dictionary else {}
	highest_stage = clampi(_safe_int(data.get("highest_stage", current_stage), current_stage), Stage.CELL, Stage.SPACE)
	# Older saves could hold the menu or the studio as phase.
	if current_stage < Stage.CELL or current_stage > Stage.SPACE:
		current_stage = highest_stage
	resume_stage = current_stage

	resources_changed.emit()


static func _safe_int(value: Variant, fallback: int = 0) -> int:
	if value is int:
		return int(value)
	if value is float:
		var fv: float = float(value)
		if not is_finite(fv):
			return fallback
		return int(clampf(fv, float(-MAX_RESOURCE_VALUE), float(MAX_RESOURCE_VALUE)))
	if value is bool:
		return 1 if bool(value) else 0
	if value is String:
		var s: String = (value as String).strip_edges()
		if s.is_valid_int():
			return s.to_int()
		if s.is_valid_float():
			var sv: float = s.to_float()
			if is_finite(sv):
				return int(clampf(sv, float(-MAX_RESOURCE_VALUE), float(MAX_RESOURCE_VALUE)))
	return fallback


static func _safe_float(value: Variant, fallback: float = 0.0) -> float:
	if value is float:
		var fv: float = float(value)
		return fv if is_finite(fv) else fallback
	if value is int:
		return float(int(value))
	if value is String:
		var s: String = (value as String).strip_edges()
		if s.is_valid_float():
			var sv: float = s.to_float()
			return sv if is_finite(sv) else fallback
	return fallback


static func _safe_resource(value: Variant, fallback: int = 0) -> int:
	return clampi(_safe_int(value, fallback), 0, MAX_RESOURCE_VALUE)


static func _safe_add_resource(current: int, delta: int) -> int:
	var cur: int = clampi(current, 0, MAX_RESOURCE_VALUE)
	if delta >= 0:
		if delta >= MAX_RESOURCE_VALUE - cur:
			return MAX_RESOURCE_VALUE
		return cur + delta
	if delta <= -cur:
		return 0
	return cur + delta


static func _safe_unix(value: Variant, fallback: int = 0) -> int:
	var n: int = fallback
	if value is int:
		n = int(value)
	elif value is float:
		var fv: float = float(value)
		if is_finite(fv):
			n = int(clampf(fv, 0.0, float(MAX_UNIX_TIMESTAMP)))
		else:
			return clampi(fallback, 0, MAX_UNIX_TIMESTAMP)
	elif value is String:
		var s: String = (value as String).strip_edges()
		if s.is_valid_int():
			n = s.to_int()
		elif s.is_valid_float():
			var sv: float = s.to_float()
			if is_finite(sv):
				n = int(clampf(sv, 0.0, float(MAX_UNIX_TIMESTAMP)))
			else:
				return clampi(fallback, 0, MAX_UNIX_TIMESTAMP)
	return clampi(n, 0, MAX_UNIX_TIMESTAMP)


static func _get_now_unix() -> int:
	var sys_t: float = Time.get_unix_time_from_system()
	if not is_finite(sys_t) or sys_t <= 0.0:
		return 0
	return _safe_unix(floor(sys_t), 0)


static func _get_current_week_index() -> int:
	var now_t: int = _get_now_unix()
	if now_t <= 0:
		return 0
	return clampi(int(floor(float(now_t) / SECONDS_PER_WEEK)), 0, MAX_WEEK_INDEX)


static func _sanitize_bool(value: Variant, fallback: bool = false) -> bool:
	if value is bool:
		return bool(value)
	if value is int:
		return int(value) != 0
	if value is float:
		var fv: float = float(value)
		return (fv != 0.0) if is_finite(fv) else fallback
	if value is String:
		var s: String = (value as String).strip_edges().to_lower()
		if s == "true" or s == "1":
			return true
		if s == "false" or s == "0":
			return false
	return fallback


static func _sanitize_trimmed_string(value: Variant, fallback: String, max_len: int) -> String:
	if value is String:
		var s: String = (value as String).strip_edges()
		if max_len > 0 and s.length() > max_len:
			s = s.substr(0, max_len).strip_edges()
		return s
	return fallback


static func _safe_dict_or_default(value: Variant, fallback: Dictionary) -> Dictionary:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	return fallback.duplicate(true)


static func _sanitize_idle_reward(raw_var: Variant) -> Dictionary:
	if not (raw_var is Dictionary):
		return {}
	var d: Dictionary = raw_var as Dictionary
	if d.is_empty() or bool(d.get("claimed", false)):
		return {}
	var dna_amt: int = clampi(_safe_int(d.get("dna", 0), 0), 0, MAX_IDLE_DNA)
	var food_amt: int = clampi(_safe_int(d.get("food", 0), 0), 0, MAX_IDLE_FOOD)
	var sb_amt: int = clampi(_safe_int(d.get("sporebucks", 0), 0), 0, MAX_IDLE_SPOREBUCKS)
	var elapsed_sec: int = clampi(_safe_int(d.get("elapsed_sec", 0), 0), 0, MAX_IDLE_ELAPSED_SEC)
	if dna_amt <= 0 and food_amt <= 0 and sb_amt <= 0:
		return {}
	return {
		"dna": dna_amt,
		"food": food_amt,
		"sporebucks": sb_amt,
		"elapsed_sec": elapsed_sec,
		"claimed": false,
	}


static func _sanitize_weekly_challenge_progress(raw_var: Variant) -> Dictionary:
	if not (raw_var is Dictionary):
		return {}
	var raw_d: Dictionary = raw_var as Dictionary
	if raw_d.is_empty():
		return {}
	var out: Dictionary = {}
	if raw_d.has("_week"):
		out["_week"] = clampi(_safe_int(raw_d["_week"], 0), 0, MAX_WEEK_INDEX)
	var completed_out: Dictionary = {}
	var completed_raw: Variant = raw_d.get("_completed", null)
	if completed_raw is Dictionary:
		var comp_d: Dictionary = completed_raw as Dictionary
		for cid_var: Variant in comp_d.keys():
			var cid: String = str(cid_var).strip_edges()
			if not cid.is_empty() and bool(comp_d[cid_var]):
				completed_out[cid] = true
	out["_completed"] = completed_out
	for key_var: Variant in raw_d.keys():
		var key: String = str(key_var).strip_edges()
		if key.is_empty() or key == "_week" or key == "_completed":
			continue
		out[key] = _safe_resource(raw_d[key_var], 0)
	return out


static func _sanitize_run_stats(raw_var: Variant) -> Dictionary:
	var out: Dictionary = _make_default_run_stats()
	if not (raw_var is Dictionary):
		return out
	var d: Dictionary = raw_var as Dictionary
	out["run_active"] = bool(d.get("run_active", false))
	out["run_elapsed"] = maxf(0.0, _safe_float(d.get("run_elapsed", 0.0), 0.0))
	out["dna_earned"] = _safe_resource(d.get("dna_earned", 0), 0)
	out["alphas_defeated"] = _safe_resource(d.get("alphas_defeated", 0), 0)
	out["parts_found"] = _safe_resource(d.get("parts_found", 0), 0)
	out["goal_target"] = maxi(1, _safe_resource(d.get("goal_target", 3), 3))
	out["goal_progress"] = _safe_resource(d.get("goal_progress", 0), 0)
	out["goal_label"] = str(d.get("goal_label", ""))
	out["ready_for_editor"] = bool(d.get("ready_for_editor", false))
	return out


static func _make_default_cell_dna() -> Dictionary:
	return {
		"mode": "cell",
		"name": "Gloopito",
		"spine_nodes": [
			{"pos": [0.0, 0.0, 0.75], "radius": 0.42},
			{"pos": [0.0, 0.0, 0.25], "radius": 0.54},
			{"pos": [0.0, 0.0, -0.25], "radius": 0.50},
			{"pos": [0.0, 0.0, -0.75], "radius": 0.34},
		],
		"parts": [
			{"id": "cell_filter_mouth", "pos": [0.0, 0.0, 1.05], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "cell_bulb_eye", "pos": [0.28, 0.30, 0.52], "rot": [0.0, 0.3, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "cell_flagellum", "pos": [0.0, 0.0, -1.02], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
		],
		"colors": {
			"base": "#2ed9b8",
			"coat": "#167a8c",
			"detail": "#ffd166",
			"pattern": 1,
		},
	}


static func _make_default_creature_dna() -> Dictionary:
	return {
		"mode": "creature",
		"name": "Gloopito",
		"spine_nodes": [
			{"pos": [0.0, 0.92, 0.90], "radius": 0.40},
			{"pos": [0.0, 0.84, 0.32], "radius": 0.52},
			{"pos": [0.0, 0.78, -0.28], "radius": 0.48},
			{"pos": [0.0, 0.68, -0.90], "radius": 0.22},
		],
		"parts": [
			{"id": "mouth_omni", "pos": [0.0, 0.90, 1.28], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "eye_button", "pos": [0.24, 1.12, 1.02], "rot": [0.0, 0.25, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "detail_horn", "pos": [0.22, 1.28, 0.78], "rot": [-0.3, 0.0, -0.25], "scale": 0.9, "mirrored": true},
			{"id": "leg_stubby", "pos": [0.36, 0.58, 0.20], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "leg_stubby", "pos": [0.34, 0.55, -0.45], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
		],
		"colors": {
			"base": "#32d4b0",
			"coat": "#f77f54",
			"detail": "#ffe680",
			"pattern": 1,
		},
	}


static func _make_default_outfit_dna() -> Dictionary:
	var dna: Dictionary = _make_default_creature_dna()
	dna["mode"] = "outfit"
	var parts: Array = dna["parts"]
	parts.append({"id": "outfit_feather_crown", "pos": [0.0, 1.38, 0.82], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false})
	parts.append({"id": "outfit_shoulderpads", "pos": [0.45, 0.95, 0.35], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true})
	return dna


static func _make_default_vehicle_dna() -> Dictionary:
	return {
		"mode": "vehicle",
		"name": "Gloop-Mobil",
		"spine_nodes": [
			{"pos": [0.0, 0.36, 0.52], "radius": 0.22},
			{"pos": [0.0, 0.38, 0.0], "radius": 0.28},
			{"pos": [0.0, 0.38, -0.58], "radius": 0.24},
		],
		"parts": [
			{"id": "veh_hull_buggy", "pos": [0.0, 0.44, 0.04], "rot": [0.0, 0.0, 0.0], "scale": 1.12, "mirrored": false},
			{"id": "veh_wheels", "pos": [0.58, 0.26, 0.46], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": true},
			{"id": "veh_wheels", "pos": [0.58, 0.26, -0.44], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": true},
			{"id": "veh_turret", "pos": [0.0, 0.64, -0.34], "rot": [0.0, 0.0, 0.0], "scale": 1.10, "mirrored": false},
		],
		"colors": {
			"base": "#44a6ff",
			"coat": "#1f497d",
			"detail": "#ffd166",
			"pattern": 2,
		},
	}


static func _make_default_building_dna() -> Dictionary:
	return {
		"mode": "building",
		"name": "Rathaus Gloop",
		"spine_nodes": [
			{"pos": [0.0, 0.42, 0.0], "radius": 0.92},
			{"pos": [0.0, 1.10, 0.0], "radius": 0.72},
			{"pos": [0.0, 1.68, 0.0], "radius": 0.44},
		],
		"parts": [
			{"id": "bld_dome", "pos": [0.0, 1.88, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 1.12, "mirrored": false},
			{"id": "bld_spire", "pos": [0.74, 0.88, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 0.94, "mirrored": true},
			{"id": "bld_arch", "pos": [0.0, 0.08, 0.84], "rot": [0.0, 0.0, 0.0], "scale": 1.04, "mirrored": false},
			{"id": "bld_balcony", "pos": [0.0, 1.02, 0.70], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": false},
		],
		"colors": {
			"base": "#ffd166",
			"coat": "#2ec4b6",
			"detail": "#4ecdc4",
			"pattern": 3,
		},
	}


static func _make_default_spaceship_dna() -> Dictionary:
	# A drop on its way back up: pointed bow, the weight at the stern.
	return {
		"mode": "spaceship",
		"name": "Erster Tropfen",
		"spine_nodes": [
			{"pos": [0.0, 0.56, 1.02], "radius": 0.14},
			{"pos": [0.0, 0.53, 0.52], "radius": 0.24},
			{"pos": [0.0, 0.50, 0.0], "radius": 0.38},
			{"pos": [0.0, 0.50, -0.50], "radius": 0.42},
		],
		"parts": [
			{"id": "ship_cockpit", "pos": [0.0, 0.80, 0.16], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": false},
			{"id": "ship_wings", "pos": [0.46, 0.50, -0.34], "rot": [0.0, 0.0, 0.0], "scale": 1.02, "mirrored": true},
			{"id": "ship_thruster", "pos": [0.0, 0.50, -0.96], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "ship_beam", "pos": [0.0, 0.14, -0.20], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
		],
		"colors": {
			"base": "#5ce1e6",
			"coat": "#3a506b",
			"detail": "#ffbe0b",
			"pattern": 2,
		},
	}
