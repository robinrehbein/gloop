extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] ", label)
	else:
		_failed += 1
		printerr("[FAIL] ", label)


func _run_all() -> void:
	print("=== Gloop Footsteps Checks ===")
	_test_audio_synth_priority_and_budget()
	_test_creature_pack_steps()
	_test_tribal_steps_and_grounds()
	_test_tribal_portrait_guest_glide()

	await process_frame
	await process_frame
	AssetLib.clear_caches()
	await process_frame

	print("=== Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_audio_synth_priority_and_budget() -> void:
	var audio: Node = root.get_node("AudioSynth")

	# 1. Steps (priority -1) must never steal AudioStreamPlayers from priority >= 0 sounds.
	var saved_players: Array = (audio.get("_players") as Array).duplicate()
	var saved_prio: Array = (audio.get("_player_priority") as Array).duplicate()
	var saved_started: Array = (audio.get("_player_started") as Array).duplicate()

	var fake_stream: AudioStreamGenerator = AudioStreamGenerator.new()
	var mocks: Array[AudioStreamPlayer] = []
	var prios: Array[int] = []
	var starts: Array[float] = []
	for i: int in range(4):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.stream = fake_stream
		root.add_child(p)
		p.play()
		mocks.append(p)
		prios.append(1) # All occupied by voices (priority 1)
		starts.append(float(i))
	audio.set("_players", mocks)
	audio.set("_player_priority", prios)
	audio.set("_player_started", starts)

	var stolen_idx: int = int(audio.call("_pick_player", -1))

	# If one slot holds a step (-1), a higher-priority sound (1) picks that step slot first.
	prios[2] = -1
	audio.set("_player_priority", prios)
	var preempt_idx: int = int(audio.call("_pick_player", 1))
	_assert(
		stolen_idx == -1 and preempt_idx == 2,
		"Steps never steal higher-priority players, while higher-priority sounds preempt steps"
	)

	for p: AudioStreamPlayer in mocks:
		p.stop()
		root.remove_child(p)
		p.free()
	audio.set("_players", saved_players)
	audio.set("_player_priority", saved_prio)
	audio.set("_player_started", saved_started)

	# 2. Global step cap on AudioSynth.play_step: <= 8 steps/sec.
	audio.set("_step_times", [])
	for _i: int in range(20):
		audio.call("play_step", "grass", 0.5, false, -6.0)
	var global_count: int = (audio.get("_step_times") as Array).size()
	_assert(global_count == 8, "AudioSynth global step cap stops a burst at 8 steps/sec (got %d)" % global_count)
	audio.set("_step_times", [])

	# 3. Per-phase StepBudget: <= 8 steps/sec and nearest-first selection.
	var budget: RefCounted = audio.call("make_step_budget")
	var emitted: Array[Dictionary] = []
	var sink: Callable = func(ground: String, force: float, other: bool, gain_db: float) -> void:
		emitted.append({"ground": ground, "force": force, "other": other, "gain_db": gain_db})

	budget.call("offer", 14.0, "sand", 0.4, false, -14.0, false)
	budget.call("offer", 3.0, "grass", 0.4, false, -6.0, false)
	budget.call("offer", 9.0, "wade", 0.4, false, -10.0, false)
	var picked: Dictionary = budget.call("flush", 0.016, sink)
	_assert(picked.get("ground", "") == "grass" and is_equal_approx(float(picked.get("dist", -1.0)), 3.0), "StepBudget picks the nearest figure first")

	# Simulate 1.0 second of heavy crowd stepping (12 figures every frame).
	budget.call("clear")
	emitted.clear()
	for _f: int in range(60):
		for k: int in range(12):
			budget.call("offer", 2.0 + float(k) * 1.5, "grass", 0.5, k % 2 == 0, -8.0, false)
		budget.call("flush", 1.0 / 60.0, sink)
	_assert(emitted.size() >= 6 and emitted.size() <= 8, "StepBudget caps a 12-figure crowd to <= 8 steps/sec (got %d)" % emitted.size())


func _test_creature_pack_steps() -> void:
	var cr_script: GDScript = load("res://src/stages/creature/creature_stage.gd")
	var audio_script: GDScript = load("res://src/autoload/audio_synth.gd")

	# Falloff and quieter-than-player loudness check.
	var db_near: float = float(cr_script.call("pack_step_db", 4.0))
	var db_mid: float = float(cr_script.call("pack_step_db", 14.0))
	var db_far: float = float(cr_script.call("pack_step_db", 24.0))
	var db_out: float = float(cr_script.call("pack_step_db", 32.0))
	var player_vol: float = float(audio_script.call("step_volume_db", "grass", 0.55, false, 0.0))
	var pack_vol_near: float = float(audio_script.call("step_volume_db", "grass", 0.35, false, db_near))
	_assert(
		is_finite(db_near) and db_near > db_mid and db_mid > db_far and not is_finite(db_out) and pack_vol_near < player_vol - 5.0,
		"Creature pack steps fall off with camera distance and stay clearly quieter than player (%.1f vs %.1f dB)" % [pack_vol_near, player_vol]
	)

	var stage: Node3D = cr_script.new()
	root.add_child(stage)
	stage.set_process(false)

	var packmates: Array = stage.get("_packmates")
	var mate: Node3D = (packmates[0] as Dictionary)["node"] as Node3D
	var anim: ProceduralAnimator = mate.get_node("ProceduralAnimator") as ProceduralAnimator
	anim.set_process(false)
	var cam: Camera3D = stage.get("_cam") as Camera3D

	# Move mate near camera -> connected & heard.
	mate.position = cam.global_position + Vector3(0.0, 0.0, -6.0)
	stage.call("_sync_pack_step", packmates[0])
	var near_conns: int = anim.stepped.get_connections().size()

	var budget: RefCounted = stage.get("_step_budget")
	budget.call("clear")
	var before_count: int = int(budget.get("played_count"))
	anim.move_speed = 4.2
	for _i: int in range(60):
		anim._process(1.0 / 60.0)
		budget.call("flush", 1.0 / 60.0)
	var pack_steps: int = int(budget.get("played_count")) - before_count
	var last_pack: Dictionary = budget.get("last_played") as Dictionary
	_assert(
		pack_steps >= 1 and float(last_pack.get("gain_db", 0.0)) < -4.0,
		"Walking packmate produces quiet steps (%d in 1s, gain %.1f dB)" % [pack_steps, float(last_pack.get("gain_db", 0.0))]
	)

	# Move mate far from camera -> disconnected and silent.
	mate.position = cam.global_position + Vector3(0.0, 0.0, -50.0)
	stage.call("_sync_pack_step", packmates[0])
	var far_conns: int = anim.stepped.get_connections().size()
	_assert(
		packmates.size() >= 2 and near_conns == 1 and far_conns == 0,
		"Packmate connects when near camera (%d) and disconnects beyond hearing range (%d)" % [near_conns, far_conns]
	)

	# Player + full pack walking together stays <= 8 steps/sec.
	var player: Node3D = stage.get("_player") as Node3D
	var p_anim: ProceduralAnimator = player.get_node("ProceduralAnimator") as ProceduralAnimator
	p_anim.set_process(false)
	stage.set("_is_grounded", true)
	stage.set("_player_vel", Vector3(0.0, 0.0, 7.0))
	p_anim.move_speed = 7.0
	for i: int in range(packmates.size()):
		var pm: Node3D = (packmates[i] as Dictionary)["node"] as Node3D
		var pa: ProceduralAnimator = pm.get_node("ProceduralAnimator") as ProceduralAnimator
		pa.set_process(false)
		pm.position = cam.global_position + Vector3(float(i - 1) * 2.0, 0.0, -6.0)
		pa.move_speed = 4.2
		stage.call("_sync_pack_step", packmates[i])
	budget.call("clear")
	var combo_before: int = int(budget.get("played_count"))
	for _i: int in range(60):
		p_anim._process(1.0 / 60.0)
		for pd: Dictionary in packmates:
			((pd["node"] as Node3D).get_node("ProceduralAnimator") as ProceduralAnimator)._process(1.0 / 60.0)
		budget.call("flush", 1.0 / 60.0)
	var combo_steps: int = int(budget.get("played_count")) - combo_before
	_assert(combo_steps >= 3 and combo_steps <= 8, "Player + pack stay within 8 steps/sec cap (got %d)" % combo_steps)

	root.remove_child(stage)
	stage.free()


func _test_tribal_steps_and_grounds() -> void:
	var terrain: Script = load("res://src/stages/tribal/tribal_terrain.gd")
	var life_script: GDScript = load("res://src/stages/tribal/tribe_life.gd")
	var guest_script: GDScript = load("res://src/stages/tribal/village_guest.gd")
	var audio_script: GDScript = load("res://src/autoload/audio_synth.gd")

	# 1. All three valley grounds are recognized from TribalTerrain.
	var grass_pt: Vector2 = Vector2.INF
	var sand_pt: Vector2 = Vector2.INF
	var wade_pt: Vector2 = Vector2.INF
	for ix: int in range(-45, 46):
		for iz: int in range(-45, 46):
			var g: String = str(life_script.call("ground_sound", float(ix), float(iz)))
			if g == "grass" and not grass_pt.is_finite():
				grass_pt = Vector2(float(ix), float(iz))
			elif g == "sand" and not sand_pt.is_finite():
				sand_pt = Vector2(float(ix), float(iz))
			elif g == "wade" and not wade_pt.is_finite():
				wade_pt = Vector2(float(ix), float(iz))
	_assert(grass_pt.is_finite() and sand_pt.is_finite() and wade_pt.is_finite(), "TribeLife.ground_sound maps TribalTerrain to grass, sand and wade")

	# 2. Tribal step volume falls off with distance and stays clearly quieter than voices (0 dB).
	var t_near: float = float(life_script.call("step_db", 6.0))
	var t_far: float = float(life_script.call("step_db", 20.0))
	var t_out: float = float(life_script.call("step_db", 30.0))
	var max_tribal_vol: float = float(audio_script.call("step_volume_db", "grass", 0.65, false, float(life_script.call("step_db", 0.0))))
	_assert(
		is_finite(t_near) and t_near > t_far and not is_finite(t_out) and max_tribal_vol < -8.0,
		"Tribal step volume falls off with distance and stays quieter than voices (max %.1f dB vs 0.0 dB)" % max_tribal_vol
	)

	var stage: Node3D = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)

	var members: Array = stage.get("_members")
	var rivals: Array = stage.get("_rivals")
	var ear: Node = stage.get("_step_ear") as Node
	var budget: RefCounted = ear.get("budget") as RefCounted

	# 3. At home view: nearby members connected, far rival chiefs NOT connected.
	stage.call("_sync_step_ear", 0.0)
	var m0_node: Node3D = (members[0] as Dictionary)["node"] as Node3D
	var m0_anim: ProceduralAnimator = m0_node.get_node("ProceduralAnimator") as ProceduralAnimator
	m0_anim.set_process(false)
	var c0_node: Node3D = (rivals[0] as Dictionary)["chief"] as Node3D
	var c0_anim: ProceduralAnimator = c0_node.get_node("ProceduralAnimator") as ProceduralAnimator
	c0_anim.set_process(false)
	_assert(
		m0_anim.stepped.get_connections().size() == 1 and c0_anim.stepped.get_connections().size() == 0,
		"Home view connects nearby member and leaves far rival chief disconnected"
	)

	# 4. Member walking on grass, sand and water plays matching ground sounds.
	var heard_grounds: Dictionary = {}
	for pt: Vector2 in [grass_pt, sand_pt, wade_pt]:
		stage.set("_cam_focus", Vector3(pt.x, float(terrain.call("get_surface_height", pt.x, pt.y)), pt.y))
		stage.call("_update_camera")
		m0_node.position = Vector3(pt.x, float(terrain.call("get_surface_height", pt.x, pt.y)), pt.y)
		stage.call("_sync_step_ear", 0.0)
		budget.call("clear")
		m0_anim.move_speed = 5.0
		for _i: int in range(45):
			m0_anim._process(1.0 / 60.0)
			ear.call("flush", 1.0 / 60.0)
		var last: Dictionary = budget.get("last_played") as Dictionary
		if not last.is_empty():
			heard_grounds[str(last.get("ground", ""))] = true
	m0_anim.move_speed = 0.0
	_assert(heard_grounds.has("grass") and heard_grounds.has("sand") and heard_grounds.has("wade"), "Tribe member steps match grass, sand and wade grounds (%s)" % str(heard_grounds.keys()))

	# 5. Pan camera to rival village: rival chief connects and is heard while walking.
	var rpos: Vector3 = (rivals[0] as Dictionary)["pos"] as Vector3
	stage.set("_cam_focus", rpos)
	stage.call("_update_camera")
	stage.call("_sync_step_ear", 0.0)
	_assert(c0_anim.stepped.get_connections().size() == 1 and m0_anim.stepped.get_connections().size() == 0, "Panning to rival village connects rival chief and disconnects far home member")
	budget.call("clear")
	var chief_before: int = int(budget.get("played_count"))
	c0_anim.move_speed = 2.9
	for _i: int in range(60):
		c0_anim._process(1.0 / 60.0)
		ear.call("flush", 1.0 / 60.0)
	c0_anim.move_speed = 0.0
	_assert(int(budget.get("played_count")) - chief_before >= 1, "Walking rival chief is heard when near the camera")

	# 6. Walking village guest is heard when near the camera.
	var guest: Node3D = guest_script.new()
	guest.call("setup", {"id": 1, "by": "@Gast", "look": {}, "gift": false, "at": 1}, null, Vector3(0.0, 0.72, 3.8))
	stage.add_child(guest)
	stage.set("_guest", guest)
	guest.set("step", guest_script.Step.COMING)
	var gpos: Vector3 = Vector3(grass_pt.x, float(terrain.call("get_surface_height", grass_pt.x, grass_pt.y)), grass_pt.y)
	var g_actor: Node3D = guest.get("actor") as Node3D
	g_actor.position = gpos
	var g_anim: ProceduralAnimator = g_actor.get_node("ProceduralAnimator") as ProceduralAnimator
	g_anim.set_process(false)
	stage.set("_cam_focus", gpos)
	stage.call("_update_camera")
	stage.call("_sync_step_ear", 0.0)
	budget.call("clear")
	var guest_before: int = int(budget.get("played_count"))
	g_anim.move_speed = float(guest_script.SPEED)
	for _i: int in range(60):
		g_anim._process(1.0 / 60.0)
		ear.call("flush", 1.0 / 60.0)
	_assert(int(budget.get("played_count")) - guest_before >= 1, "Walking village guest is heard when near the camera")
	stage.set("_guest", null)
	guest.free()

	# 7. Crowd of members walking together stays <= 8 steps/sec.
	stage.set("_cam_focus", Vector3(0.0, 1.2, 4.4))
	stage.call("_update_camera")
	while (stage.get("_members") as Array).size() < 12:
		stage.call("_spawn_member", Vector3(0.0, 0.72, 4.4))
	members = stage.get("_members")
	for i: int in range(members.size()):
		var mn: Node3D = (members[i] as Dictionary)["node"] as Node3D
		var ma: ProceduralAnimator = mn.get_node("ProceduralAnimator") as ProceduralAnimator
		ma.set_process(false)
		mn.position = Vector3(float(i % 4) - 1.5, float(terrain.call("get_surface_height", 0.0, 4.4)), 4.4 + float(i / 4))
		ma.move_speed = 5.2
	stage.call("_sync_step_ear", 0.0)
	budget.call("clear")
	var crowd_before: int = int(budget.get("played_count"))
	for _i: int in range(60):
		for m: Dictionary in members:
			((m["node"] as Node3D).get_node("ProceduralAnimator") as ProceduralAnimator)._process(1.0 / 60.0)
		ear.call("flush", 1.0 / 60.0)
	var crowd_steps: int = int(budget.get("played_count")) - crowd_before
	_assert(crowd_steps >= 4 and crowd_steps <= 8, "12 walking tribe members stay within 8 steps/sec (got %d)" % crowd_steps)

	root.remove_child(stage)
	stage.free()


func _test_tribal_portrait_guest_glide() -> void:
	var lm: Node = root.get_node("LayoutManager")
	var ti: Node = root.get_node("TouchInput")
	var villages: GDScript = load("res://src/stages/raid/raid_villages.gd")
	var guests: GDScript = load("res://src/stages/raid/village_guests.gd")
	var guest_script: GDScript = load("res://src/stages/tribal/village_guest.gd")

	var old_portrait: bool = bool(lm.get("is_portrait"))
	var old_mv: Vector2 = ti.get("move_vector") as Vector2
	var old_book: String = str(villages.book_path)

	villages.book_path = "user://steps_check_guests.json"
	var book: Dictionary = {"level": 3, "pick": 0, "raids": [], "defences": [], "shared": false}
	guests.take(book, [{"id": 99, "by": "@Ufer", "look": {}, "friends": 1, "gift": false, "at": 1}])
	villages.save_book(book)

	var stage: Node3D = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)

	# 1. Landscape: no auto glide on guest arrival.
	lm.set("is_portrait", false)
	ti.set("move_vector", Vector2.ZERO)
	stage.set("_glide", Vector3.INF)
	stage.call("_land_guest")
	var landscape_glided: bool = (stage.get("_glide") as Vector3).is_finite()
	var g1: Node = stage.get("_guest")
	if g1 != null:
		stage.set("_guest", null)
		g1.free()

	# 2. Portrait while player is steering: no auto glide.
	lm.set("is_portrait", true)
	ti.set("move_vector", Vector2(1.0, 0.0))
	stage.set("_glide", Vector3.INF)
	stage.call("_land_guest")
	var steered_glided: bool = (stage.get("_glide") as Vector3).is_finite()
	var g2: Node = stage.get("_guest")
	if g2 != null:
		stage.set("_guest", null)
		g2.free()

	# 3. Portrait when idle: glides gently once so landing berth is inside portrait horizontal view.
	ti.set("move_vector", Vector2.ZERO)
	stage.set("_cam_focus", Vector3(0.0, 1.2, 4.4))
	stage.call("_update_camera")
	var cam: Camera3D = stage.get("_cam") as Camera3D
	var berth: Vector3 = guest_script.BERTH
	var berth_before_local: Vector3 = cam.global_transform.affine_inverse() * berth
	var half_w_before: float = absf(berth_before_local.z) * tan(deg_to_rad(cam.fov * 0.5)) * (420.0 / 780.0)
	var outside_before: bool = berth_before_local.x < -half_w_before

	stage.set("_glide", Vector3.INF)
	stage.call("_land_guest")
	var glide_goal: Vector3 = stage.get("_glide") as Vector3
	var started_soft: bool = glide_goal.is_finite() and bool(stage.get("_glide_soft"))

	# Step camera glide until it finishes (should stop by itself once).
	for _i: int in range(180):
		stage._process(0.05)
	var settled: bool = not (stage.get("_glide") as Vector3).is_finite()
	var berth_after_local: Vector3 = cam.global_transform.affine_inverse() * berth
	var half_w_after: float = absf(berth_after_local.z) * tan(deg_to_rad(cam.fov * 0.5)) * (420.0 / 780.0)
	var inside_after: bool = absf(berth_after_local.x) < half_w_after
	_assert(
		not landscape_glided and not steered_glided and outside_before and started_soft and settled and inside_after,
		"Portrait guest arrival glides gently once to bring landing berth into view (not in landscape or while steering)"
	)

	# 4. Steering mid-glide cancels it immediately and does not restart it.
	stage.set("_cam_focus", Vector3(0.0, 1.2, 4.4))
	stage.set("_glide", guest_script.call("landing_focus"))
	stage.set("_glide_soft", true)
	ti.set("move_vector", Vector2(0.8, 0.0))
	stage._process(0.05)
	var cancelled_by_steer: bool = not (stage.get("_glide") as Vector3).is_finite()
	ti.set("move_vector", Vector2.ZERO)
	stage._process(0.05)
	var stayed_cancelled: bool = not (stage.get("_glide") as Vector3).is_finite()
	_assert(started_soft and cancelled_by_steer and stayed_cancelled, "Player steering cancels portrait guest glide and it stays cancelled")

	root.remove_child(stage)
	stage.free()
	lm.set("is_portrait", old_portrait)
	ti.set("move_vector", old_mv)
	villages.book_path = old_book
