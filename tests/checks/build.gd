extends SceneTree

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


func _is_built(stage: Node) -> bool:
	return "built" in stage and bool(stage.get("built"))


func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame


func _cell_signature(stage: Node) -> Dictionary:
	var foods: Array[Vector3] = []
	for f: Dictionary in stage.get("_foods"):
		foods.append((f["node"] as Node3D).position)
	var jellies: Array[Vector3] = []
	for j: Dictionary in stage.get("_jellyfish"):
		jellies.append((j["root"] as Node3D).position)
	var plankton: Array[Vector3] = []
	for p: Dictionary in stage.get("_plankton_schools"):
		plankton.append((p["node"] as Node3D).position)
	var eggs: Array[Vector3] = []
	for e: Dictionary in stage.get("_egg_clusters"):
		eggs.append((e["node"] as Node3D).position)
	return {"foods": foods, "jellies": jellies, "plankton": plankton, "eggs": eggs}


func _run() -> void:
	print("=== Build Breath Check ===")
	var gs: Node = root.get_node("GameState")
	var ti: Node = root.get_node("TouchInput")
	gs.call("reset_new_game")
	var cell_script: GDScript = load("res://src/stages/cell/cell_stage.gd")
	var raid_script: GDScript = load("res://src/stages/raid/raid_stage.gd")

	# 0. On a slow device (100 ms per frame) the building must not consist of pauses alone.
	var slow: Callable = func() -> void: OS.delay_msec(100)
	process_frame.connect(slow)
	StageBreath.open(func(_part: float) -> void: pass)
	var frame_from: int = Engine.get_process_frames()
	for _i: int in range(60):
		OS.delay_msec(10)
		await StageBreath.pause()
	var pauses: int = Engine.get_process_frames() - frame_from
	StageBreath.close()
	process_frame.disconnect(slow)
	_assert(pauses >= 2 and pauses <= 10, "600 ms of work take few pauses when frames are slow (%d)" % pauses)
	_assert(StageBreath.stretch_after(16) == StageBreath.STRETCH_MS and StageBreath.stretch_after(5000) == StageBreath.STRETCH_MAX_MS, "Fast frames keep short stretches, very slow ones have a limit")

	# 1. Synchronous build without StageBreath (cell)
	var t0: int = Time.get_ticks_msec()
	var cell_sync: Node3D = cell_script.new()
	root.add_child(cell_sync)
	var cell_sync_ms: int = Time.get_ticks_msec() - t0
	var cell_sig_sync: Dictionary = _cell_signature(cell_sync)
	var cell_sync_built: bool = _is_built(cell_sync)
	_assert(cell_sync_built and cell_sync.is_in_group("stage_run"), "Cell builds synchronously without StageBreath (%d ms)" % cell_sync_ms)
	root.remove_child(cell_sync)
	cell_sync.free()
	gs.call("clear_stage_run", gs.Stage.CELL)

	# 2. Synchronous build without StageBreath (raid)
	var r0: int = Time.get_ticks_msec()
	var raid_sync: Node3D = raid_script.new()
	root.add_child(raid_sync)
	var raid_sync_ms: int = Time.get_ticks_msec() - r0
	_assert(_is_built(raid_sync) and raid_sync.get("battle") != null and raid_sync.get("_land") != null, "Raid builds synchronously without StageBreath (%d ms)" % raid_sync_ms)
	root.remove_child(raid_sync)
	raid_sync.free()

	# 3. Chunked build with StageBreath open (cell)
	gs.call("clear_stage_run", gs.Stage.CELL)
	ti.call("set_gameplay_capture", false)
	var cell_shares: Array[float] = []
	var c_start: int = Time.get_ticks_msec()
	StageBreath.open(func(part: float) -> void: cell_shares.append(part))
	var cell_stage: Node3D = cell_script.new()
	cell_stage.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(cell_stage)
	var cell_max_step: int = Time.get_ticks_msec() - c_start
	var cell_paused_mid: bool = ("built" in cell_stage) and (not bool(cell_stage.get("built")))
	var cell_no_group_mid: bool = not cell_stage.is_in_group("stage_run")
	var cell_no_capture_mid: bool = not bool(ti.call("is_gameplay_capture_enabled"))
	gs.call("capture_stage_run")
	var cell_no_save_mid: bool = (gs.call("get_stage_run", gs.Stage.CELL) as Dictionary).is_empty()
	_assert(cell_paused_mid, "Cell pauses mid-build with StageBreath open")
	_assert(cell_no_group_mid and cell_no_save_mid, "Cell does not register in stage_run or write save while half-built")
	_assert(cell_no_capture_mid, "Cell does not capture input while half-built")

	var cell_frames: int = 0
	for _step: int in range(3000):
		if not is_instance_valid(cell_stage) or _is_built(cell_stage):
			break
		var s0: int = Time.get_ticks_msec()
		process_frame.emit()
		cell_max_step = maxi(cell_max_step, Time.get_ticks_msec() - s0)
		cell_frames += 1
	var cell_longest: int = StageBreath.longest
	var cell_total_ms: int = Time.get_ticks_msec() - c_start
	StageBreath.close()
	print("[MEASURE] cell: total=%dms max_step=%dms StageBreath.longest=%dms frames=%d shares=%d" % [cell_total_ms, cell_max_step, cell_longest, cell_frames, cell_shares.size()])
	var cell_sig_chunked: Dictionary = _cell_signature(cell_stage)
	var cell_rng_same: bool = cell_sync_built and _is_built(cell_stage) and cell_frames > 0 and (cell_sig_sync == cell_sig_chunked)
	_assert(_is_built(cell_stage) and cell_stage.is_in_group("stage_run") and cell_stage.get("_water") != null and cell_stage.get("_garden") != null, "Cell finishes complete when stepped")
	_assert(cell_rng_same, "Cell keeps identical random placement order when chunked")
	root.remove_child(cell_stage)
	cell_stage.free()
	gs.call("clear_stage_run", gs.Stage.CELL)

	# 4. Chunked build with StageBreath open (raid)
	var raid_shares: Array[float] = []
	var r_start: int = Time.get_ticks_msec()
	StageBreath.open(func(part: float) -> void: raid_shares.append(part))
	var raid_stage: Node3D = raid_script.new()
	raid_stage.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(raid_stage)
	var raid_max_step: int = Time.get_ticks_msec() - r_start
	var raid_paused_mid: bool = ("built" in raid_stage) and (not bool(raid_stage.get("built")))
	_assert(raid_paused_mid, "Raid pauses mid-build with StageBreath open")
	var raid_frames: int = 0
	for _step: int in range(3000):
		if not is_instance_valid(raid_stage) or _is_built(raid_stage):
			break
		var s0: int = Time.get_ticks_msec()
		process_frame.emit()
		raid_max_step = maxi(raid_max_step, Time.get_ticks_msec() - s0)
		raid_frames += 1
	var raid_longest: int = StageBreath.longest
	var raid_total_ms: int = Time.get_ticks_msec() - r_start
	StageBreath.close()
	print("[MEASURE] raid: total=%dms max_step=%dms StageBreath.longest=%dms frames=%d shares=%d" % [raid_total_ms, raid_max_step, raid_longest, raid_frames, raid_shares.size()])
	var r_battle: RefCounted = raid_stage.get("battle")
	var r_houses: Array = raid_stage.get("_houses")
	_assert(_is_built(raid_stage) and r_battle != null and raid_stage.get("_land") != null and r_houses.size() == r_battle.get("buildings").size() and raid_stage.get("_border") != null and raid_stage.get("_pole") != null and str(raid_stage.get("mode")) == "choose", "Raid finishes complete with land, houses, border, pole and choose mode")
	root.remove_child(raid_stage)
	raid_stage.free()

	# 5. Leaving cell mid-build does not crash or leak stage_run
	ti.call("set_gameplay_capture", false)
	StageBreath.open(func(_part: float) -> void: pass)
	var cell_abort: Node3D = cell_script.new()
	cell_abort.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(cell_abort)
	var cell_abort_started: bool = ("built" in cell_abort) and (not bool(cell_abort.get("built")))
	root.remove_child(cell_abort)
	cell_abort.queue_free()
	await _wait_frames(3)
	StageBreath.close()
	_assert(cell_abort_started and not is_instance_valid(cell_abort) and get_nodes_in_group("stage_run").is_empty() and not bool(ti.call("is_gameplay_capture_enabled")), "Leaving cell mid-build cleans up without crash or leftover stage")

	# 6. Leaving raid mid-build does not crash or leave stage behind
	StageBreath.open(func(_part: float) -> void: pass)
	var raid_abort: Node3D = raid_script.new()
	raid_abort.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(raid_abort)
	var raid_abort_started: bool = ("built" in raid_abort) and (not bool(raid_abort.get("built")))
	root.remove_child(raid_abort)
	raid_abort.queue_free()
	await _wait_frames(3)
	StageBreath.close()
	_assert(raid_abort_started and not is_instance_valid(raid_abort), "Leaving raid mid-build cleans up without crash")

	await _wait_frames(2)
	AssetLib.clear_caches()
	await process_frame

	print("=== Build Check Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
