extends SceneTree
## Checks for swim race device book persistence and shared course/track validation.
## Run with:
## HOME=... godot --headless --path . -s res://tests/checks/swim.gd

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] ", label)
	else:
		_failed += 1
		printerr("[FAIL] ", label)


func _cleanup_file(path: String) -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var swm: Node = root.get_node("SharedWorldManager")
	var cell_script: GDScript = load("res://src/stages/cell/cell_stage.gd") as GDScript
	var race_script: GDScript = load("res://src/stages/cell/swim_race.gd") as GDScript

	var orig_book_path: String = SwimRules.book_path
	var orig_online: bool = bool(swm.get("online_enabled"))
	var test_book: String = "user://check_swim_book.json"
	SwimRules.book_path = test_book
	swm.set("online_enabled", false)
	_cleanup_file(test_book)

	# 1. Device book: empty read, safe write, never overwrite better with worse.
	_assert(SwimRules.open_book().is_empty(), "Missing swim book opens cleanly as empty")
	var slow_w1: Dictionary = SwimRules.bot_run(1, 8.2, 5)
	var mid_w1: Dictionary = SwimRules.bot_run(1, 9.8, 5)
	var fast_w1: Dictionary = SwimRules.bot_run(1, 11.4, 5)
	var run_w2: Dictionary = SwimRules.bot_run(2, 9.8, 5)
	var run_w3: Dictionary = SwimRules.bot_run(3, 9.8, 5)
	_assert(int(fast_w1["time"]) < int(mid_w1["time"]) and int(mid_w1["time"]) < int(slow_w1["time"]), "Test runs are ordered fast < mid < slow")

	var wrote_mid: bool = SwimRules.note_best(1, mid_w1)
	_assert(wrote_mid and FileAccess.file_exists(test_book) and not FileAccess.file_exists(test_book + ".tmp"), "note_best writes swim book safely with no leftover tmp file")
	_assert(SwimRules.open_book().get(1) == mid_w1, "open_book reads back stored best run")

	var rejected_slow: bool = not SwimRules.note_best(1, slow_w1)
	SwimRules.save_book({1: slow_w1})
	var after_slow: Dictionary = SwimRules.open_book()
	_assert(rejected_slow and after_slow.get(1) == mid_w1, "Neither note_best nor save_book overwrites a better time with a worse one")

	var merged: Dictionary = SwimRules.merge_book({1: slow_w1, 2: run_w2})
	_assert(merged.get(1) == mid_w1 and merged.get(2) == run_w2 and SwimRules.open_book().get(2) == run_w2, "merge_book keeps better time and adds new water")

	var wrote_fast: bool = SwimRules.note_best(1, fast_w1)
	_assert(wrote_fast and SwimRules.open_book().get(1) == fast_w1, "note_best replaces stored time when strictly faster")

	# 2. Damaged or foreign content does no harm and values are checked on reading.
	var f_bad: FileAccess = FileAccess.open(test_book, FileAccess.WRITE)
	f_bad.store_string("{broken json")
	f_bad.close()
	_assert(SwimRules.open_book().is_empty(), "Corrupt JSON swim book returns empty without harm")

	var f_arr: FileAccess = FileAccess.open(test_book, FileAccess.WRITE)
	f_arr.store_string("[1, 2, 3]")
	f_arr.close()
	_assert(SwimRules.open_book().is_empty(), "Non-dictionary swim book returns empty without harm")

	var cheat_track: Array[int] = []
	for _i: int in range(SwimRules.places_in(5000)):
		cheat_track.append_array([0, 0])
	var mixed: Dictionary = {
		"foreign": "hello",
		"0": {"time": 5000, "track": cheat_track},
		"1": {"time": fast_w1["time"], "track": fast_w1["track"]},
		"2": {"time": -50, "track": "nope"},
		"99": {"time": fast_w1["time"], "track": fast_w1["track"]},
	}
	var f_mix: FileAccess = FileAccess.open(test_book, FileAccess.WRITE)
	f_mix.store_string(JSON.stringify(mixed))
	f_mix.close()
	var cleaned: Dictionary = SwimRules.open_book()
	_assert(cleaned.keys() == [1] and cleaned[1] == fast_w1, "Foreign, cheated, and invalid entries are discarded on read")

	var f_big: FileAccess = FileAccess.open(test_book, FileAccess.WRITE)
	f_big.store_string(" ".repeat(SwimRules.MAX_BOOK_BYTES + 64))
	f_big.close()
	_assert(SwimRules.open_book().is_empty(), "Oversized swim book file is ignored safely")
	_assert(SwimRules.note_best(1, mid_w1) and SwimRules.open_book().get(1) == mid_w1, "Valid write recovers cleanly over a damaged file")

	# 3. Offline new game keeps device best times when opening CellStage.
	gs.reset_new_game()
	var stage_new: Node3D = cell_script.new() as Node3D
	root.add_child(stage_new)
	stage_new.set_process(false)
	var swims_new: Dictionary = stage_new.get("_swims") as Dictionary
	var words_new: String = str(stage_new.call("_race_words", 1))
	var field_new: Array = stage_new.call("_swimmers_for", 1) as Array
	var has_own_ghost: bool = field_new.any(func(s: Dictionary) -> bool: return bool(s.get("own", false)))
	_assert(swims_new.has(1) and swims_new[1]["run"] == mid_w1 and words_new.contains("Bestzeit") and has_own_ghost, "Offline new game loads best times from device book")
	root.remove_child(stage_new)
	stage_new.free()

	# 4. Old savegame takeover: takes over new waters into device book without worsening faster device times.
	SwimRules.note_best(1, fast_w1)
	gs.reset_new_game()
	gs.set_stage_run(gs.Stage.CELL, {
		"growth": 0.3,
		"swims": {
			"1": {"time": slow_w1["time"], "track": SwimRules.to_rows(slow_w1["track"]), "place": 2},
			"3": {"time": run_w3["time"], "track": SwimRules.to_rows(run_w3["track"]), "place": 1},
		},
	})
	var stage_old: Node3D = cell_script.new() as Node3D
	root.add_child(stage_old)
	stage_old.set_process(false)
	var swims_old: Dictionary = stage_old.get("_swims") as Dictionary
	var book_after_old: Dictionary = SwimRules.open_book()
	_assert(
		swims_old.has(1) and swims_old[1]["run"] == fast_w1 and int(swims_old[1]["place"]) == 2
		and swims_old.has(3) and swims_old[3]["run"] == run_w3 and book_after_old.get(3) == run_w3 and book_after_old.get(1) == fast_w1,
		"Old savegame times are taken over into device book without overwriting faster device times",
	)
	root.remove_child(stage_old)
	stage_old.free()

	# Verify both survived into yet another offline new game.
	gs.reset_new_game()
	var stage_again: Node3D = cell_script.new() as Node3D
	root.add_child(stage_again)
	stage_again.set_process(false)
	var swims_again: Dictionary = stage_again.get("_swims") as Dictionary
	_assert(swims_again.has(1) and swims_again[1]["run"] == fast_w1 and swims_again.has(3) and swims_again[3]["run"] == run_w3, "Taken-over savegame times survive a later offline new game")

	# 5. Finishing a race via _on_race_swum updates device book only on improvement.
	var fake_race: Node3D = race_script.new() as Node3D
	root.add_child(fake_race)
	var empty_others: Array[Dictionary] = []
	fake_race.call("begin", stage_again.get("_cam"), stage_again.get("_player"), 2, 1.0, empty_others)
	var slow_w2: Dictionary = SwimRules.bot_run(2, 8.2, 5)
	var fast_w2: Dictionary = SwimRules.bot_run(2, 11.4, 5)
	stage_again.set("_race", fake_race)
	fake_race.set("time", slow_w2["time"])
	fake_race.set("track", (slow_w2["track"] as Array).duplicate())
	fake_race.set("place", 2)
	stage_again.call("_on_race_swum")
	var book_slow: Dictionary = SwimRules.open_book()
	fake_race.set("time", fast_w2["time"])
	fake_race.set("track", (fast_w2["track"] as Array).duplicate())
	fake_race.set("place", 1)
	stage_again.call("_on_race_swum")
	var book_fast: Dictionary = SwimRules.open_book()
	# Now swim slow again and verify device book keeps fast_w2.
	fake_race.set("time", slow_w2["time"])
	fake_race.set("track", (slow_w2["track"] as Array).duplicate())
	fake_race.set("place", 3)
	stage_again.call("_on_race_swum")
	var book_kept: Dictionary = SwimRules.open_book()
	_assert(
		book_slow.get(2) == slow_w2 and book_fast.get(2) == fast_w2 and book_kept.get(2) == fast_w2,
		"Finishing races persists improvements to device book and never overwrites with slower runs",
	)
	stage_again.set("_race", null)
	root.remove_child(fake_race)
	fake_race.free()
	root.remove_child(stage_again)
	stage_again.free()

	# 6. Shared courses & >= 100 honest simulated races match SwimRules and Dockerfile copies swim_course.py.
	var data_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/swim_races.json"))
	_assert(data_raw is Dictionary, "tests/data/swim_races.json exists and parses")
	var data: Dictionary = data_raw as Dictionary if data_raw is Dictionary else {}
	var courses: Array = data.get("courses", []) as Array
	var courses_ok: bool = courses.size() == SwimRules.SHAPES.size()
	for entry_v: Variant in courses:
		var entry: Dictionary = entry_v as Dictionary
		var w: int = int(entry["water"])
		var start_g: Vector3 = SwimRules.start_of(w)
		var start_d: Array = entry["start"] as Array
		courses_ok = courses_ok and Vector2(start_g.x, start_g.z).distance_to(Vector2(float(start_d[0]), float(start_d[1]))) < 0.001
		var gates_g: PackedVector2Array = SwimRules.gates(w)
		var gates_d: Array = entry["gates"] as Array
		courses_ok = courses_ok and gates_g.size() == gates_d.size()
		for i: int in range(mini(gates_g.size(), gates_d.size())):
			var gd: Array = gates_d[i] as Array
			courses_ok = courses_ok and gates_g[i].distance_to(Vector2(float(gd[0]), float(gd[1]))) < 0.001
	_assert(courses_ok, "Shared courses in tests/data/swim_races.json match SwimRules for all 5 waters")

	var races: Array = data.get("races", []) as Array
	var waters_seen: Dictionary = {}
	var styles_seen: Dictionary = {}
	var all_clean: bool = true
	for r_v: Variant in races:
		var r: Dictionary = r_v as Dictionary
		var w: int = int(r["water"])
		waters_seen[w] = true
		styles_seen[str(r.get("style", ""))] = true
		var clean: Dictionary = SwimRules.clean_run(w, r["time"], r["track"])
		if clean.is_empty():
			all_clean = false
	_assert(races.size() >= 100 and waters_seen.size() == 5 and styles_seen.size() >= 8 and all_clean, "At least 100 honest simulated races across all waters and styles pass SwimRules.clean_run")

	var docker_text: String = FileAccess.get_file_as_string("res://server/Dockerfile")
	_assert(FileAccess.file_exists("res://server/swim_course.py") and docker_text.contains("swim_course.py"), "server/swim_course.py exists and is copied by server/Dockerfile")

	# Clean up test state.
	_cleanup_file(test_book)
	SwimRules.book_path = orig_book_path
	swm.set("online_enabled", orig_online)
	gs.reset_new_game()

	print("Swim checks finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
