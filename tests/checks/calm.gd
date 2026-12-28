extends SceneTree
## Space: a beginner is left alone at first, and there is only one trouble at a time.

var _failed: int = 0


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, label: String) -> void:
	print("[PASS] " if cond else "[FAIL] ", label)
	_failed += 0 if cond else 1


## Lets `seconds` pass and returns how many waves came.
func _waves(stage: Node, seconds: int, clear: bool) -> int:
	var waves: int = 0
	for _i: int in range(seconds):
		var before: int = stage._enemies.size()
		stage._tick_random_events(1.0)
		if stage._enemies.size() > before:
			waves += 1
		if clear:
			for e: Dictionary in stage._enemies:
				(e["node"] as Node).queue_free()
			stage._enemies.clear()
	return waves


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	gs.reset_new_game()
	gs.set_stage_run(gs.Stage.SPACE, {})
	var stage: Node = load("res://src/stages/space/space_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	_assert(str(stage._active_mission.get("title", "")) == "Erste Ernte", "A new captain starts with the first harvest")
	_assert(_waves(stage, 230, true) == 0, "Nobody attacks during the first harvest")
	_assert(_waves(stage, 400, true) > 0, "Whoever never harvests is not safe for ever")
	stage._missions_done = 1
	stage._active_mission = {}
	stage._event_timer = 1.0
	var many: int = _waves(stage, 1300, true)
	_assert(many >= 8 and many <= 26, "Trouble comes about once a minute (%d in 1300 s)" % many)
	stage._event_timer = 1.0
	_waves(stage, 200, false)
	var there: int = stage._enemies.size()
	_assert(there > 0 and _waves(stage, 600, false) == 0, "No new wave while enemies are left (%d)" % there)
	var fight: float = 0.0
	for _i: int in range(50):
		fight = maxf(fight, SpaceRules.event_pause(true))
	_assert(fight <= 28.0, "Who has promised to fight waits less")
	stage.queue_free()
	await process_frame
	await process_frame
	AssetLib.clear_caches()
	print("=== Summary: %s ===" % ("6 passed, 0 failed" if _failed == 0 else "%d failed" % _failed))
	quit(0 if _failed == 0 else 1)
