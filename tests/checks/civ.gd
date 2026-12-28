extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	call_deferred("_run")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		print("[FAIL] %s" % label)


func _run() -> void:
	var empty: Array[String] = ["empty", "empty", "empty", "empty", "empty", "empty", "empty", "empty"]
	var all_fac: Array[String] = ["factory", "factory", "factory", "factory", "factory", "factory", "factory", "factory"]
	var all_park: Array[String] = ["entertainment", "entertainment", "entertainment", "entertainment", "entertainment", "entertainment", "entertainment", "entertainment"]
	var all_tur: Array[String] = ["turret", "turret", "turret", "turret", "turret", "turret", "turret", "turret"]

	# 1. Pure deterministic rule in TownRules
	_check(
		is_equal_approx(TownRules.guard_mult(empty, "economic"), 1.0)
		and is_equal_approx(TownRules.guard_mult(empty, "religious"), 1.0)
		and is_equal_approx(TownRules.guard_mult(empty, "military"), 1.0),
		"empty city plan leaves all three paths at 1.0"
	)
	var eco_full: float = TownRules.guard_mult(all_fac, "economic")
	var rel_full: float = TownRules.guard_mult(all_park, "religious")
	_check(
		eco_full > 0.0 and absf((1.0 / eco_full) - 1.5) < 0.001
		and is_equal_approx(TownRules.guard_mult(all_fac, "religious"), 1.0)
		and is_equal_approx(TownRules.guard_mult(all_fac, "military"), 1.0),
		"8 factories make trade 50% slower without affecting faith or military"
	)
	_check(
		rel_full > 0.0 and absf((1.0 / rel_full) - 1.5) < 0.001
		and is_equal_approx(TownRules.guard_mult(all_park, "economic"), 1.0)
		and is_equal_approx(TownRules.guard_mult(all_park, "military"), 1.0),
		"8 parks make faith 50% slower without affecting trade or military"
	)
	_check(
		is_equal_approx(TownRules.guard_mult(all_tur, "military"), 1.0)
		and is_equal_approx(TownRules.guard_mult(all_tur, "economic"), 1.0)
		and is_equal_approx(TownRules.guard_mult(all_tur, "religious"), 1.0),
		"guard_mult keeps military at 1.0 (turrets act via max_hp)"
	)
	var over: Array = []
	for _i: int in range(20):
		over.append("factory")
	_check(
		TownRules.guard_count(over, "economic") == 8 and is_equal_approx(TownRules.guard_mult(over, "economic"), eco_full),
		"guard count is clamped to 8 so takeovers are never impossible"
	)
	_check(
		TownRules.guard_note(empty, "economic").is_empty()
		and TownRules.guard_note(["factory"], "economic") == "1 Fabrik bremst deinen Handel"
		and TownRules.guard_note(all_fac, "economic") == "8 Fabriken bremsen deinen Handel"
		and TownRules.guard_note(["entertainment"], "religious") == "1 Park bremst deinen Glauben"
		and TownRules.guard_note(all_park, "religious") == "8 Parks bremsen deinen Glauben"
		and TownRules.guard_note(["turret"], "military") == "1 Turm bremst deinen Angriff"
		and TownRules.guard_note(all_tur, "military") == "8 Türme bremsen deinen Angriff",
		"guard_note returns correct German singular/plural texts"
	)
	_check(
		TownRules.guard_hint("factory") == "Schützt gegen Handel"
		and TownRules.guard_hint("entertainment") == "Schützt gegen Glauben"
		and TownRules.guard_hint("turret") == "Schützt gegen Angriff"
		and TownRules.guard_hint("house").is_empty(),
		"guard_hint names what each building protects against"
	)

	# 2. CivCityPlanner exposes guard multipliers
	var planner: GDScript = load("res://src/stages/civ/civ_city_planner.gd") as GDScript
	var st_fac: Dictionary = planner.compute_city_stats(all_fac, 0, 1.0, Callable())
	var st_park: Dictionary = planner.compute_city_stats(all_park, 0, 1.0, Callable())
	var st_tur: Dictionary = planner.compute_city_stats(all_tur, 0, 1.0, Callable())
	var st_empty: Dictionary = planner.compute_city_stats(empty, 0, 1.0, Callable())
	_check(
		is_equal_approx(float(st_fac.get("trade_guard", -1.0)), eco_full)
		and is_equal_approx(float(st_park.get("faith_guard", -1.0)), rel_full)
		and float(st_tur.get("max_hp", 0.0)) > float(st_empty.get("max_hp", 0.0)),
		"CivCityPlanner exposes trade_guard, faith_guard and keeps turret HP defence"
	)

	# 3. CivStage arrival, status texts, superpowers
	var gs: Node = root.get_node("GameState")
	var saved_run: Dictionary = (gs.call("get_stage_run", gs.Stage.CIV) as Dictionary).duplicate(true)
	var saved_bucks: int = int(gs.sporebucks)
	gs.call("reset_new_game")
	gs.sporebucks = 10000
	var stage: Node3D = (load("res://src/stages/civ/civ_stage.gd") as GDScript).new() as Node3D
	root.add_child(stage)
	stage.set_process(false)

	var cities: Array = stage.get("_cities") as Array
	for ci: int in [1, 2]:
		var c: Dictionary = cities[ci] as Dictionary
		c["owner"] = "rival"
		c["style"] = "military"
		c["diplomacy_status"] = "neutral"
		c["relation"] = 0.0
		c["trade"] = 0.0
		c["convert"] = 0.0

	(cities[1] as Dictionary)["slots"] = empty.duplicate()
	(cities[2] as Dictionary)["slots"] = all_fac.duplicate()
	stage.call("_recompute_all_city_stats")
	stage.call("_resolve_vehicle_arrival", {"faction": "player", "kind": "economic", "domain": "air", "target_type": "city", "target_idx": 1, "paid": 0})
	stage.call("_resolve_vehicle_arrival", {"faction": "player", "kind": "economic", "domain": "air", "target_type": "city", "target_idx": 2, "paid": 0})
	var t_empty: float = float((cities[1] as Dictionary)["trade"])
	var t_fac: float = float((cities[2] as Dictionary)["trade"])
	var status_eco: String = str((stage.get("_status_lbl") as Label).text)
	_check(
		t_fac > 0.0 and absf((t_empty / t_fac) - 1.5) < 0.01 and status_eco.contains("Fabriken bremsen deinen Handel"),
		"economic arrival slowed 50% by 8 factories and status explains why"
	)

	(cities[1] as Dictionary)["slots"] = empty.duplicate()
	(cities[2] as Dictionary)["slots"] = all_park.duplicate()
	(cities[1] as Dictionary)["convert"] = 0.0
	(cities[2] as Dictionary)["convert"] = 0.0
	stage.call("_recompute_all_city_stats")
	stage.call("_resolve_vehicle_arrival", {"faction": "player", "kind": "religious", "domain": "air", "target_type": "city", "target_idx": 1, "paid": 0})
	stage.call("_resolve_vehicle_arrival", {"faction": "player", "kind": "religious", "domain": "air", "target_type": "city", "target_idx": 2, "paid": 0})
	var f_empty: float = float((cities[1] as Dictionary)["convert"])
	var f_park: float = float((cities[2] as Dictionary)["convert"])
	var status_rel: String = str((stage.get("_status_lbl") as Label).text)
	_check(
		f_park > 0.0 and absf((f_empty / f_park) - 1.5) < 0.01 and status_rel.contains("Parks bremsen deinen Glauben"),
		"religious arrival slowed 50% by 8 parks and status explains why"
	)

	# Superpowers also respect trade/faith defence
	(cities[1] as Dictionary)["slots"] = empty.duplicate()
	(cities[2] as Dictionary)["slots"] = all_fac.duplicate()
	(cities[1] as Dictionary)["trade"] = 0.0
	(cities[2] as Dictionary)["trade"] = 0.0
	(cities[1] as Dictionary)["convert"] = 0.0
	(cities[2] as Dictionary)["convert"] = 0.0
	(cities[3] as Dictionary)["owner"] = "player" # Unlock superpowers (3 cities)
	(cities[4] as Dictionary)["owner"] = "player"
	var laws_arr: Array[String] = stage.get("_laws") as Array[String]
	laws_arr.assign(["roads", "blades", "walls", "yards"])
	stage.set("_cd_buyout", 0.0)
	stage.set("_cd_wave", 0.0)
	gs.sporebucks = 20000
	stage.call("_trigger_superweapon", "economic")
	var sp_eco_ratio: float = float((cities[1] as Dictionary)["trade"]) / maxf(0.001, float((cities[2] as Dictionary)["trade"]))
	(cities[2] as Dictionary)["slots"] = all_park.duplicate()
	stage.call("_trigger_superweapon", "religious")
	var sp_rel_ratio: float = float((cities[1] as Dictionary)["convert"]) / maxf(0.001, float((cities[2] as Dictionary)["convert"]))
	_check(
		absf(sp_eco_ratio - 1.5) < 0.01 and absf(sp_rel_ratio - 1.5) < 0.01,
		"economic and religious superpowers respect factory and park defence (%.3f, %.3f)" % [sp_eco_ratio, sp_rel_ratio]
	)
	(cities[3] as Dictionary)["owner"] = "rival"
	(cities[4] as Dictionary)["owner"] = "rival"
	laws_arr.clear()

	# Launch status also explains why it takes longer
	stage.set("_selected_city_idx", 2)
	stage.set("_selected_domain", "air")
	(cities[2] as Dictionary)["slots"] = all_fac.duplicate()
	gs.sporebucks = 10000
	stage.call("_launch_vehicle", "economic")
	var launch_status: String = str((stage.get("_status_lbl") as Label).text)
	_check(
		launch_status.contains("8 Fabriken bremsen deinen Handel"),
		"launch status tells why trade against a factory city takes longer"
	)

	# 4. CityOrders shows guard hints on orbs and tooltips
	var orders: Control = stage.get("_orders") as Control
	stage.set("_selected_city_idx", 2)
	(cities[2] as Dictionary)["slots"] = ["turret", "factory", "factory", "entertainment", "entertainment", "entertainment", "empty", "empty"]
	orders.call("open")
	var hints: Dictionary = orders.get("_hints") as Dictionary
	var orbs: Dictionary = orders.get("_orbs") as Dictionary
	_check(
		(hints["economic"] as Label).text == "wirkt schwach"
		and (orbs["economic"] as Button).tooltip_text == "2 Fabriken bremsen deinen Handel",
		"CityOrders displays guard hints and tooltips for guarded city"
	)
	(cities[2] as Dictionary)["slots"] = empty.duplicate()
	orders.call("refresh")
	_check(
		(hints["economic"] as Label).text != "wirkt schwach"
		and (orbs["economic"] as Button).tooltip_text.is_empty(),
		"CityOrders clears guard hints for empty city"
	)

	# 5. CityBuilder cards and selection status show protection hints
	var builder: Control = stage.get("_builder") as Control
	var cards: Dictionary = builder.get("_cards") as Dictionary
	_check(
		(cards["factory"] as Button).tooltip_text == "Schützt gegen Handel"
		and (cards["entertainment"] as Button).tooltip_text == "Schützt gegen Glauben"
		and (cards["turret"] as Button).tooltip_text == "Schützt gegen Angriff"
		and (cards["house"] as Button).tooltip_text.is_empty(),
		"CityBuilder cards carry protection tooltips"
	)
	builder.call("open", 0)
	builder.call("_on_card", "factory")
	var cb_fac_status: String = str((stage.get("_status_lbl") as Label).text)
	builder.call("_on_card", "entertainment")
	var cb_park_status: String = str((stage.get("_status_lbl") as Label).text)
	builder.call("_on_card", "house")
	var cb_house_status: String = str((stage.get("_status_lbl") as Label).text)
	_check(
		cb_fac_status.contains("Schützt gegen Handel")
		and cb_park_status.contains("Schützt gegen Glauben")
		and not cb_house_status.contains("Schützt gegen"),
		"CityBuilder status text tells what the chosen building protects against"
	)
	builder.call("close")

	# 6. Old report plays back with its recorded percentages even if capital has 8 factories now
	(cities[0] as Dictionary)["slots"] = all_fac.duplicate()
	var old_steps: Array = [["economic", "land", 30], ["economic", "land", 60], ["economic", "land", 100]]
	var replay: Node = (load("res://src/stages/civ/town_replay.gd") as GDScript).new() as Node
	root.add_child(replay)
	replay.call("begin", stage, {"by": "@Alt", "look": {}, "steps": old_steps})
	replay.call("_next")
	replay.call("_arrive")
	var old_txt: String = str((replay.get("_text") as Label).text)
	_check(
		old_txt == "Handel 30 %",
		"old report replays exact recorded percentage despite capital's current 8 factories"
	)
	replay.queue_free()

	root.remove_child(stage)
	stage.free()
	gs.call("set_stage_run", gs.Stage.CIV, saved_run)
	gs.sporebucks = saved_bucks

	print("Result: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
