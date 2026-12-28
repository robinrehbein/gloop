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


func _run() -> void:
	print("=== Space Flaws Check ===")
	await _test_1_stage_breath()
	await _test_2_visit_tags()
	await _test_3_building_fade()
	await process_frame
	await process_frame
	AssetLib.clear_caches()
	await process_frame
	print("=== Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_1_stage_breath() -> void:
	var gs: Node = root.get_node("GameState")
	var ti: Node = root.get_node("TouchInput")
	var SpaceStage: GDScript = load("res://src/stages/space/space_stage.gd")

	# 1a: Without an open StageBreath, SpaceStage finishes synchronously in _ready.
	gs.set_stage_run(gs.Stage.SPACE, {})
	var sync_stage: Node3D = SpaceStage.new()
	var has_built: bool = "built" in sync_stage
	root.add_child(sync_stage)
	var sync_ok: bool = has_built and bool(sync_stage.get("built")) and sync_stage.is_in_group("stage_run")
	_assert(sync_ok, "1a: Without StageBreath, SpaceStage finishes synchronously with built=true and stage_run")
	root.remove_child(sync_stage)
	sync_stage.free()

	# 1b: With an open StageBreath, building pauses across frames, saves nothing half-built, and reduces longest stretch.
	var sentinel_run: Dictionary = {"_captain_xp": 4321}
	gs.set_stage_run(gs.Stage.SPACE, sentinel_run.duplicate(true))
	var shares: Array[float] = []
	StageBreath.open(func(part: float) -> void: shares.append(part))
	var slow: Node3D = SpaceStage.new()
	slow.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(slow)
	var paused_mid: bool = ("built" in slow) and (not bool(slow.get("built"))) and (not slow.is_in_group("stage_run"))
	# Calling store_run while half-built must not overwrite saved progress.
	slow.call("store_run")
	var saved_untouched: bool = int((gs.get_stage_run(gs.Stage.SPACE) as Dictionary).get("_captain_xp", 0)) == 4321
	_assert(paused_mid and saved_untouched, "1b: Behind StageBreath building pauses, is not in stage_run, and refuses half-built save")

	var steps: int = 0
	if "built" in slow:
		while steps < 3000 and not bool(slow.get("built")):
			process_frame.emit()
			steps += 1
	# Capture final stretch if pause() was never triggered (e.g., old code).
	var stretch_ms: int = StageBreath.longest
	if stretch_ms == 0:
		stretch_ms = Time.get_ticks_msec() - StageBreath._start
	StageBreath.close()
	print("[INFO] StageBreath.longest = %d ms, steps = %d, shares = %d" % [stretch_ms, steps, shares.size()])

	var rising: bool = shares.size() >= 2 and shares[0] >= StageBreath.LOADED and shares[-1] < 1.0
	for i: int in range(1, shares.size()):
		rising = rising and shares[i] >= shares[i - 1]
	var finished_ok: bool = ("built" in slow) and bool(slow.get("built")) and slow.is_in_group("stage_run") and (slow.get("_systems") as Array).size() == 64 and slow.get("_visits") != null and slow.get("_bond") != null and slow.get("_hud_canvas") != null
	_assert(finished_ok and rising and steps >= 2, "1b: SpaceStage finishes completely across multiple frames with rising progress (%d steps)" % steps)
	root.remove_child(slow)
	slow.free()

	# 1c: Leaving during building must not crash or leave stage_run / gameplay_capture polluted.
	gs.set_stage_run(gs.Stage.SPACE, sentinel_run.duplicate(true))
	ti.call("set_gameplay_capture", false)
	StageBreath.open(func(_part: float) -> void: pass)
	var aborted: Node3D = SpaceStage.new()
	aborted.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(aborted)
	var started_paused: bool = ("built" in aborted) and (not bool(aborted.get("built")))
	root.remove_child(aborted)
	aborted.queue_free()
	for _i: int in range(12):
		process_frame.emit()
	StageBreath.close()
	await process_frame
	var aborted_clean: bool = started_paused and (not is_instance_valid(aborted)) and (not bool(ti.call("is_gameplay_capture_enabled"))) and int((gs.get_stage_run(gs.Stage.SPACE) as Dictionary).get("_captain_xp", 0)) == 4321
	_assert(aborted_clean, "1c: Leaving SpaceStage mid-build aborts cleanly without crash or stray state")
	gs.set_stage_run(gs.Stage.SPACE, {})


func _point_in_front_of_screen(cam: Camera3D, screen: Vector2, dist: float) -> Vector3:
	return cam.project_ray_origin(screen) + cam.project_ray_normal(screen) * dist


func _test_2_visit_tags() -> void:
	var gs: Node = root.get_node("GameState")
	gs.set_stage_run(gs.Stage.SPACE, {})
	var SpaceStage: GDScript = load("res://src/stages/space/space_stage.gd")
	var stage: Node3D = SpaceStage.new()
	root.add_child(stage)
	stage.set_process(false)

	var lm: Node = root.get_node("LayoutManager")
	var visits: Node3D = stage.get("_visits") as Node3D
	var cam: Camera3D = stage.get("_cam") as Camera3D
	var raw_home: Dictionary = {
		"id": "p_vis",
		"by": "@Lina",
		"name": "Solaria",
		"species": "Solari",
		"ship": gs.spaceship_dna.duplicate(true),
		"hall": {},
		"garden": [{"by": "@Timo", "kind": "tree", "spot": [0, 100, 0], "tint": "5ce0c8", "at": 100.0}],
		"planet": {"temp": 0, "atmo": 0, "flora": [3, 3, 3], "fauna": [3, 3, 3], "colonies": 1},
	}
	visits.take([raw_home], [])
	var idx: int = visits.homes.keys()[0]
	stage.call("_jump_to_system", idx)
	stage.call("_enter_planet", 0)
	stage.get("_flight").place_camera(cam, bool(lm.get("is_portrait")))
	await process_frame

	# Tick once so _row becomes visible and placed.
	visits.tick(0.05)
	await process_frame
	visits.tick(0.05)

	var row: Control = visits.gift_row()
	var row_rect: Rect2 = row.get_global_rect()
	var guest_ship: Node3D = visits.get("_guest_ship") as Node3D
	var guest_tag: Label3D = null
	if guest_ship != null:
		for ch: Node in guest_ship.get_children():
			if ch is Label3D:
				guest_tag = ch as Label3D
				break

	# 2a: Place guest ship tag directly behind _row, then in clear center of viewport.
	var hidden_under_row: bool = false
	var shown_in_clear: bool = false
	var no_edge_flicker: bool = false
	if guest_ship != null and guest_tag != null and row.visible and row_rect.size.x > 10.0:
		stage.set("_anim_time", 0.0)
		visits.tick(0.05)
		cam.look_at_from_position(guest_tag.global_position + Vector3(0.0, 0.0, 12.0), guest_tag.global_position)
		var target_n: Vector3 = cam.project_ray_normal(row_rect.get_center())
		var from_n: Vector3 = (guest_tag.global_position - cam.global_position).normalized()
		cam.global_basis = Basis(Quaternion(target_n, from_n)) * cam.global_basis
		for _f: int in range(30):
			visits.tick(0.05)
		hidden_under_row = (not guest_tag.visible) or guest_tag.modulate.a < 0.08

		cam.look_at_from_position(guest_tag.global_position + Vector3(0.0, 0.0, 12.0), guest_tag.global_position)
		for _f: int in range(30):
			visits.tick(0.05)
		shown_in_clear = guest_tag.visible and guest_tag.modulate.a > 0.90

		# Edge jitter check: oscillate camera slightly around _row's left border.
		var edge_pt: Vector2 = Vector2(row_rect.position.x, row_rect.get_center().y)
		var alphas: Array[float] = []
		var toggles: int = 0
		var prev_vis: bool = guest_tag.visible
		for f: int in range(24):
			var jitter: float = 2.0 if (f % 2 == 0) else -2.0
			cam.look_at_from_position(guest_tag.global_position + Vector3(0.0, 0.0, 12.0), guest_tag.global_position)
			var want_n: Vector3 = cam.project_ray_normal(edge_pt + Vector2(jitter, 0.0))
			var cur_n: Vector3 = (guest_tag.global_position - cam.global_position).normalized()
			cam.global_basis = Basis(Quaternion(want_n, cur_n)) * cam.global_basis
			visits.tick(1.0 / 60.0)
			alphas.append(guest_tag.modulate.a if guest_tag.visible else 0.0)
			if f > 0 and guest_tag.visible != prev_vis:
				toggles += 1
			prev_vis = guest_tag.visible
		var max_jump: float = 0.0
		for i: int in range(1, alphas.size()):
			max_jump = maxf(max_jump, absf(alphas[i] - alphas[i - 1]))
		no_edge_flicker = hidden_under_row and max_jump < 0.25 and toggles <= 2

	_assert(hidden_under_row and shown_in_clear, "2a: Guest ship tag fades out behind _row and returns in clear space")
	_assert(no_edge_flicker, "2b: Tag at _row edge does not flicker under small jitter")

	# 2c: Gift tag on home planet fades out behind HUD (_bot_panel) and behind _card during film.
	var things: Array = visits.get("_things") as Array
	var gift_hidden_hud: bool = false
	var gift_shown_clear: bool = false
	if not things.is_empty():
		var thing: Dictionary = things[0]
		var gnode: Node3D = thing["node"] as Node3D
		var gtag: Label3D = thing["tag"] as Label3D
		var bot: Control = stage.get("_bot_panel") as Control
		var bot_rect: Rect2 = bot.get_global_rect()
		var out_dir: Vector3 = gnode.global_position.normalized()
		# Place camera looking directly at gift from above, then tilt so gift tag falls under _bot_panel.
		cam.look_at_from_position(out_dir * 16.0, gtag.global_position, Vector3.RIGHT if absf(out_dir.y) > 0.9 else Vector3.UP)
		var bot_n: Vector3 = cam.project_ray_normal(bot_rect.get_center())
		var g_n: Vector3 = (gtag.global_position - cam.global_position).normalized()
		cam.global_basis = Basis(Quaternion(bot_n, g_n)) * cam.global_basis
		for _f: int in range(30):
			visits.tick(0.05)
		gift_hidden_hud = (not gtag.visible) or gtag.modulate.a < 0.08
		# Now center it cleanly in open viewport.
		cam.look_at_from_position(out_dir * 16.0, gtag.global_position, Vector3.RIGHT if absf(out_dir.y) > 0.9 else Vector3.UP)
		for _f: int in range(30):
			visits.tick(0.05)
		gift_shown_clear = gtag.visible and gtag.modulate.a > 0.90
	_assert(gift_hidden_hud and gift_shown_clear, "2c: Home gift tag fades out behind HUD and returns in clear space")

	# 2d: Film card (_card) hides a gift tag that projects under it.
	var gift_hidden_card: bool = false
	var film_gift: Dictionary = {"by": "@Nora", "kind": "stone", "spot": [0, 100, 0], "tint": "ffaa44", "at": 999999.0}
	stage.call("_jump_to_system", stage.get("_home_sys_idx"))
	visits.take([], [film_gift])
	visits.call("_watch")
	await process_frame
	# Advance film past FLIGHT + BEAM so _film_thing["named"] is true and _card is placed.
	var hv_script: GDScript = load("res://src/stages/space/home_visits.gd")
	visits.set("_clock", float(hv_script.FLIGHT) + float(hv_script.BEAM) + 0.5)
	visits.tick(0.05)
	var card: Control = visits.get("_card") as Control
	var film_thing: Dictionary = visits.get("_film_thing") as Dictionary
	if card != null and card.visible and not film_thing.is_empty():
		var fnode: Node3D = film_thing["node"] as Node3D
		var ftag: Label3D = film_thing["tag"] as Label3D
		var fout: Vector3 = fnode.global_position.normalized()
		cam.look_at_from_position(fout * 15.0, ftag.global_position, Vector3.RIGHT if absf(fout.y) > 0.9 else Vector3.UP)
		var card_n: Vector3 = cam.project_ray_normal(card.get_global_rect().get_center())
		var ft_n: Vector3 = (ftag.global_position - cam.global_position).normalized()
		cam.global_basis = Basis(Quaternion(card_n, ft_n)) * cam.global_basis
		for _f: int in range(30):
			visits.tick(0.05)
		gift_hidden_card = (not ftag.visible) or ftag.modulate.a < 0.08
	_assert(gift_hidden_card, "2d: Gift tag behind _card fades out during visit film")

	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.SPACE, {})


func _building_alpha(hub: Node3D) -> float:
	var sum: float = 0.0
	var cnt: int = 0
	var stack: Array[Node] = [hub]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.name == "ColonyShieldAura":
				continue
			if mi.material_override != null:
				if mi.material_override is StandardMaterial3D:
					sum += (mi.material_override as StandardMaterial3D).albedo_color.a
				else:
					sum += 1.0
				cnt += 1
			elif mi.mesh != null:
				for s: int in range(mi.mesh.get_surface_count()):
					var mat: Material = mi.get_surface_override_material(s)
					if mat == null:
						mat = mi.mesh.surface_get_material(s)
					if mat is StandardMaterial3D:
						sum += (mat as StandardMaterial3D).albedo_color.a
					else:
						sum += 1.0
					cnt += 1
		for ch: Node in cur.get_children():
			stack.append(ch)
	return sum / float(cnt) if cnt > 0 else 1.0


func _first_baked_mesh(hub: Node3D) -> MeshInstance3D:
	var stack: Array[Node] = [hub]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and cur.name == "BakedMachine":
			return cur as MeshInstance3D
		for ch: Node in cur.get_children():
			stack.append(ch)
	return null


func _test_3_building_fade() -> void:
	var gs: Node = root.get_node("GameState")
	gs.set_stage_run(gs.Stage.SPACE, {})
	var SpaceStage: GDScript = load("res://src/stages/space/space_stage.gd")
	var stage: Node3D = SpaceStage.new()
	root.add_child(stage)
	stage.set_process(false)
	stage.call("_enter_planet", 0)
	await process_frame

	var props: Node3D = stage.get("_planet_props_group") as Node3D
	var hub0: Node3D = props.get_node_or_null("ColonyHub_0") as Node3D
	var hub1: Node3D = props.get_node_or_null("ColonyHub_1") as Node3D
	var cam: Camera3D = stage.get("_cam") as Camera3D
	var beam: Node3D = stage.get("_beam") as Node3D
	var flight: RefCounted = stage.get("_flight") as RefCounted
	var work: RefCounted = stage.get("_work") as RefCounted

	var shared_ring_mat: StandardMaterial3D = (hub0.get_node("ColonyBaseRing") as MeshInstance3D).material_override as StandardMaterial3D
	var shared_ring_a0: float = shared_ring_mat.albedo_color.a
	var baked0: MeshInstance3D = _first_baked_mesh(hub0)
	var shared_baked_std: StandardMaterial3D = null
	var shared_baked_a0: float = 1.0
	for s: int in range(baked0.mesh.get_surface_count()):
		var sm: Material = baked0.mesh.surface_get_material(s)
		if sm is StandardMaterial3D:
			shared_baked_std = sm as StandardMaterial3D
			shared_baked_a0 = shared_baked_std.albedo_color.a
			break

	# Place ship/beam right behind hub0 relative to camera so hub0 stands directly between camera and beam.
	var b_up: Vector3 = hub0.global_basis.y.normalized()
	var b_mid: Vector3 = hub0.global_position + b_up * 1.0
	# Pick a side tangent direction perpendicular to b_up and put beam slightly behind hub0 from camera's view.
	var tangent: Vector3 = b_up.cross(Vector3.RIGHT if absf(b_up.x) < 0.8 else Vector3.UP).normalized()
	var beam_dir: Vector3 = (b_up - tangent * 0.20).normalized()
	# Position flight frame over beam_dir with camera looking from the +tangent side right through hub0!
	var side_x: Vector3 = beam_dir.cross(tangent).normalized()
	var z_axis: Vector3 = side_x.cross(beam_dir).normalized()
	# Ensure z_axis points towards hub0 so camera (at +z_axis * sin(lean)) looks straight through hub0 toward beam_dir!
	if z_axis.dot(tangent) < 0.0:
		z_axis = -z_axis
		side_x = -side_x
	flight.set("_frame", Basis(side_x, beam_dir, z_axis).orthonormalized())
	flight.set("_seen_from", flight.get("_frame"))
	flight.closeness = 1.0
	flight.place_ship(stage.get("_ship"), 0.0)
	stage.set("_ship_pos", (stage.get("_ship") as Node3D).position)
	flight.place_camera(cam, false)

	# 3a: Active beam behind hub0 fades hub0 smoothly to ~25%, leaves hub1 and shared materials untouched.
	beam.shine(3.0)
	var saw_mid: bool = false
	for _i: int in range(30):
		stage.call("_process", 1.0 / 30.0)
		var a_now: float = _building_alpha(hub0)
		if a_now > 0.32 and a_now < 0.92:
			saw_mid = true
	var a_faded: float = _building_alpha(hub0)
	var a_other: float = _building_alpha(hub1)
	var shared_ok: bool = is_equal_approx(shared_ring_mat.albedo_color.a, shared_ring_a0) and (shared_baked_std == null or is_equal_approx(shared_baked_std.albedo_color.a, shared_baked_a0))
	_assert(saw_mid and a_faded >= 0.20 and a_faded <= 0.30, "3a: Blocking building fades smoothly to ~25%% (got %.2f, smooth=%s)" % [a_faded, str(saw_mid)])
	_assert(a_faded < 0.35 and a_other > 0.98 and shared_ok, "3b: Other building stays opaque (%.2f) and shared materials are untouched" % a_other)

	# 3c: Stopping beam lets hub0 smoothly return to 100%.
	beam.clear()
	var saw_return_mid: bool = false
	for _i: int in range(30):
		stage.call("_process", 1.0 / 30.0)
		var a_now: float = _building_alpha(hub0)
		if a_now > 0.32 and a_now < 0.92:
			saw_return_mid = true
	var a_back: float = _building_alpha(hub0)
	_assert(saw_return_mid and a_back > 0.98, "3c: Building smoothly fades back to full opacity after beam ends (got %.2f)" % a_back)

	# 3d: Herd pickup approach (wants_beast=true, before beam shines) also fades a building between camera and that herd.
	var beast: Dictionary = work.nearest_beast(beam_dir)
	var herd_faded: bool = false
	if not beast.is_empty():
		var herd_dir: Vector3 = (beast["at"] as Transform3D).origin.normalized()
		# Place hub0 directly between camera and herd_dir!
		var h_tan: Vector3 = herd_dir.cross(Vector3.RIGHT if absf(herd_dir.x) < 0.8 else Vector3.UP).normalized()
		var h_side: Vector3 = herd_dir.cross(h_tan).normalized()
		var h_z: Vector3 = h_side.cross(herd_dir).normalized()
		if h_z.dot(h_tan) < 0.0:
			h_z = -h_z
			h_side = -h_side
		var place_dir: Vector3 = (herd_dir + h_z * 0.20).normalized()
		var to_land: Basis = stage.call("_to_land")
		var local_dir: Vector3 = (to_land * place_dir).normalized()
		hub0.position = local_dir * 6.45
		stage.call("_orient_to_normal", hub0, local_dir)
		flight.set("_frame", Basis(h_side, herd_dir, h_z).orthonormalized())
		flight.set("_seen_from", flight.get("_frame"))
		flight.go(herd_dir)
		flight.closeness = 1.0
		beam.wants_beast = true
		beam.wanted_sort = int(beast["sort"])
		for _i: int in range(30):
			# Keep ship just outside pickup reach so wants_beast stays active while approaching.
			var wait_dir: Vector3 = (herd_dir - h_z * 0.25).normalized()
			flight.set("_frame", Basis(h_side, wait_dir, h_z).orthonormalized())
			flight.set("_seen_from", flight.get("_frame"))
			flight.go(herd_dir)
			stage.call("_process", 1.0 / 30.0)
		herd_faded = _building_alpha(hub0) <= 0.32 and _building_alpha(hub0) >= 0.20
		beam.wants_beast = false
	_assert(herd_faded, "3d: Building between camera and herd being picked up fades to ~25%% (got %.2f)" % _building_alpha(hub0))

	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.SPACE, {})
