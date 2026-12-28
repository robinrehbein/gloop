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


static func _node_local_aabb(node: Node3D, root_node: Node3D) -> AABB:
	var result: AABB = AABB()
	var has: bool = false
	var inv: Transform3D = root_node.global_transform.affine_inverse()
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null:
				var xa: AABB = (inv * mi.global_transform) * mi.mesh.get_aabb()
				result = xa if not has else result.merge(xa)
				has = true
		for ch: Node in cur.get_children():
			stack.append(ch)
	return result


static func _seg_hits_cylinder(a: Vector3, b: Vector3, base: Vector3, r: float, h: float) -> bool:
	var d: Vector3 = b - a
	var f: Vector2 = Vector2(a.x - base.x, a.z - base.z)
	var v: Vector2 = Vector2(d.x, d.z)
	var qa: float = v.dot(v)
	var t0: float = 0.0
	var t1: float = 1.0
	if qa < 0.00001:
		if f.length_squared() > r * r:
			return false
	else:
		var qb: float = 2.0 * f.dot(v)
		var disc: float = qb * qb - 4.0 * qa * (f.dot(f) - r * r)
		if disc < 0.0:
			return false
		t0 = maxf(0.0, (-qb - sqrt(disc)) / (2.0 * qa))
		t1 = minf(1.0, (-qb + sqrt(disc)) / (2.0 * qa))
		if t0 > t1:
			return false
	return maxf(a.y + d.y * t0, a.y + d.y * t1) >= base.y and minf(a.y + d.y * t0, a.y + d.y * t1) <= base.y + h


func _run_all() -> void:
	print("=== Gloop Pier & RideVisit Checks ===")
	_test_wood_step_synth()
	await _test_pier_and_guest_wood_steps()
	await _test_ride_visit_visibility()

	await process_frame
	await process_frame
	AssetLib.clear_caches()
	await process_frame

	print("=== Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_wood_step_synth() -> void:
	var audio: Node = root.get_node("AudioSynth")
	var consts: Dictionary = (audio.get_script() as Script).get_script_constant_map()
	var synth_sfx: Dictionary = consts.get("_SYNTH_SFX", {}) as Dictionary
	var file_sfx: Dictionary = consts.get("_SFX", {}) as Dictionary
	var spec: Array = synth_sfx.get("step_wood", file_sfx.get("step_wood", [])) as Array
	var has_wood: bool = not spec.is_empty() and int(spec[2]) == -1
	audio.set("_step_times", [])
	audio.call("play_step", "wood", 0.5, false, -6.0)
	var played: bool = (audio.get("_step_times") as Array).size() == 1
	audio.set("_step_times", [])
	_assert(has_wood and played, "AudioSynth registers step_wood at step priority and accepts play_step('wood')")

	var synth_ok: bool = audio.has_method("_make_wood_step")
	var dur_ok: bool = false
	var rms_ok: bool = false
	var diff_ok: bool = false
	var no_file: bool = not FileAccess.file_exists("res://assets/audio/sfx/step_wood_1.wav")
	if synth_ok:
		var s0: AudioStreamWAV = audio.call("_make_wood_step", 0) as AudioStreamWAV
		var s1: AudioStreamWAV = audio.call("_make_wood_step", 1) as AudioStreamWAV
		if s0 != null and s1 != null and s0.format == AudioStreamWAV.FORMAT_16_BITS and not s0.stereo:
			var n: int = s0.data.size() / 2
			var dur: float = float(n) / float(maxi(1, s0.mix_rate))
			dur_ok = dur >= 0.04 and dur <= 0.14
			var sum_sq: float = 0.0
			var peak: float = 0.0
			for i: int in range(n):
				var v: float = float(s0.data.decode_s16(i * 2)) / 32768.0
				sum_sq += v * v
				peak = maxf(peak, absf(v))
			var rms: float = sqrt(sum_sq / float(maxi(1, n)))
			rms_ok = rms >= 0.025 and rms <= 0.15 and peak < 0.85
			diff_ok = s0.data != s1.data
	_assert(synth_ok and dur_ok and rms_ok and diff_ok and no_file, "AudioSynth synthesises short dull hollow step_wood variants without sound files")


func _test_pier_and_guest_wood_steps() -> void:
	var terrain: Script = load("res://src/stages/tribal/tribal_terrain.gd")
	var guest_script: GDScript = load("res://src/stages/tribal/village_guest.gd")
	var work_script: GDScript = load("res://src/stages/tribal/tribe_work.gd")

	var stage: Node3D = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)

	var members: Array = stage.get("_members")
	var m0_node: Node3D = (members[0] as Dictionary)["node"] as Node3D
	var m0_anim: ProceduralAnimator = m0_node.get_node("ProceduralAnimator") as ProceduralAnimator
	m0_anim.set_process(false)
	var ear: Node = stage.get("_step_ear") as Node
	var budget: RefCounted = ear.get("budget") as RefCounted
	var food: Array = stage.get("_food_nodes")

	var docks: Array[Node3D] = []
	for f: Dictionary in food:
		if str(f.get("kind", "")) == "fish":
			docks.append(f["node"] as Node3D)

	# 1. Both fishing piers over water sound like wood; water beside the planks still sounds like wade.
	var piers_wood: bool = docks.size() >= 2
	var beside_wade: bool = true
	for dock: Node3D in docks:
		var on_plank: Vector3 = dock.to_global(Vector3(0.0, 0.33, 5.8))
		if not bool(terrain.call("is_water", on_plank.x, on_plank.z)):
			piers_wood = false
		var g_pier: String = _step_ground_at(stage, ear, budget, m0_node, m0_anim, on_plank)
		if g_pier != "wood":
			piers_wood = false
		var off_plank: Vector3 = dock.to_global(Vector3(float(work_script.get("DECK_WIDTH")) * 0.5 + 1.4, 0.0, 5.8))
		off_plank.y = float(terrain.call("get_surface_height", off_plank.x, off_plank.z))
		var g_water: String = _step_ground_at(stage, ear, budget, m0_node, m0_anim, off_plank)
		if g_water != "wade":
			beside_wade = false
	_assert(piers_wood and beside_wade, "Both fishing piers sound like wood over water while adjacent water still wades")

	# 2. Moving a fishing dock shifts the wood zone with the real planks (not a copied coordinate).
	var moved_ok: bool = false
	if not docks.is_empty():
		var d0: Node3D = docks[0]
		var orig_pos: Vector3 = d0.position
		var old_pt: Vector3 = d0.to_global(Vector3(0.0, 0.33, 5.8))
		d0.position = orig_pos + Vector3(6.0, 0.0, 0.0)
		var new_pt: Vector3 = d0.to_global(Vector3(0.0, 0.33, 5.8))
		old_pt.y = float(terrain.call("get_surface_height", old_pt.x, old_pt.z))
		var g_old: String = _step_ground_at(stage, ear, budget, m0_node, m0_anim, old_pt)
		var g_new: String = _step_ground_at(stage, ear, budget, m0_node, m0_anim, new_pt)
		moved_ok = g_old == "wade" and g_new == "wood"
		d0.position = orig_pos
	_assert(moved_ok, "Wood footsteps follow the real position and size of the pier planks")

	# 3. Guest stepping off at the guest's landing over water sounds like wood, not wade.
	var guest: Node3D = guest_script.new()
	guest.call("setup", {"id": 7, "by": "@Steg", "look": {}, "gift": false, "at": 1}, stage.get("_nav"), stage.get("CAMPFIRE_POS"))
	stage.add_child(guest)
	stage.set("_guest", guest)
	guest.call("_float", 1.0)
	guest.set("step", guest_script.Step.COMING)
	var g_actor: Node3D = guest.get("actor") as Node3D
	var g_anim: ProceduralAnimator = g_actor.get_node("ProceduralAnimator") as ProceduralAnimator
	g_anim.set_process(false)
	var berth_is_water: bool = bool(terrain.call("is_water", g_actor.position.x, g_actor.position.z))
	var g_landing: String = _step_ground_at(stage, ear, budget, g_actor, g_anim, g_actor.position)
	_assert(berth_is_water and g_landing == "wood", "Guest stepping off at the landing sounds like wood instead of wade (got '%s')" % g_landing)

	stage.set("_guest", null)
	guest.free()
	root.remove_child(stage)
	stage.free()
	await process_frame


func _step_ground_at(stage: Node3D, ear: Node, budget: RefCounted, actor: Node3D, anim: ProceduralAnimator, pos: Vector3) -> String:
	stage.set("_cam_focus", pos)
	stage.call("_update_camera")
	actor.position = pos
	stage.call("_sync_step_ear", 0.0)
	budget.call("clear")
	budget.set("last_played", {})
	anim.move_speed = 4.6
	for _i: int in range(50):
		anim._process(1.0 / 60.0)
		ear.call("flush", 1.0 / 60.0)
	anim.move_speed = 0.0
	var last: Dictionary = budget.get("last_played") as Dictionary
	return str(last.get("ground", ""))


func _test_ride_visit_visibility() -> void:
	var terrain: Script = load("res://src/stages/tribal/tribal_terrain.gd")
	var rival_work_script: Script = load("res://src/stages/tribal/rival_work.gd")
	var lm: Node = root.get_node("LayoutManager")
	var old_root_size: Vector2i = root.size
	var old_vp: Vector2 = lm.get("viewport_size")
	var old_port: bool = bool(lm.get("is_portrait"))

	var stage: Node3D = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)

	var hunt: Node3D = stage.get("_hunt") as Node3D
	var friend: Node3D = hunt.get("friend") as Node3D
	friend.call("move_in")
	friend.call("tap")
	var beast: Node3D = friend.get("beast") as Node3D
	var visit: Node3D = stage.get("_ride_visit") as Node3D
	var rivals: Array = stage.get("_rivals")
	var cam: Camera3D = stage.get("_cam") as Camera3D

	var beast_aabb: AABB = _node_local_aabb(beast, beast)

	# Test all 5 villages including Rival 1 & 2 (fire north of hut) and Rival 3 (near shore), multiple stopping places near the fire.
	var scenarios: Array[Dictionary] = [
		{"ri": 2, "off": Vector3(0.0, 0.0, -2.0), "yaw": 0.0, "label": "Rival2 north of fire"},
		{"ri": 2, "off": Vector3(2.2, 0.0, 0.2), "yaw": 0.0, "label": "Rival2 east of fire"},
		{"ri": 1, "off": Vector3(2.0, 0.0, -0.8), "yaw": 0.0, "label": "Rival1 beside fire"},
		{"ri": 1, "off": Vector3(-0.6, 0.0, -2.1), "yaw": 0.65, "label": "Rival1 rotated view"},
		{"ri": 0, "off": Vector3(-2.1, 0.0, 0.4), "yaw": 0.0, "label": "Rival0 beside fire"},
		{"ri": 3, "off": Vector3(0.4, 0.0, 2.2), "yaw": 0.0, "label": "Rival3 south of fire"},
		{"ri": 4, "off": Vector3(2.0, 0.0, 0.6), "yaw": -0.9, "label": "Rival4 rotated view"},
	]

	for orient: Array in [["landscape", Vector2(1280.0, 720.0), false], ["portrait", Vector2(360.0, 780.0), true]]:
		var oname: String = str(orient[0])
		var vp: Vector2 = orient[1] as Vector2
		var is_port: bool = bool(orient[2])
		root.size = Vector2i(int(vp.x), int(vp.y))
		lm.set("viewport_size", vp)
		lm.set("is_portrait", is_port)
		await process_frame

		var all_ok: bool = true
		var fail_detail: String = ""
		for sc: Dictionary in scenarios:
			var ri: int = int(sc["ri"])
			var r: Dictionary = rivals[ri] as Dictionary
			var hut: Node3D = r["hut"] as Node3D
			var hut_aabb: AABB = _node_local_aabb(hut, hut)
			var pos: Vector3 = r["pos"] as Vector3
			var inward: Vector3 = rival_work_script.call("facing", pos) as Vector3
			var side: Vector3 = Vector3(-inward.z, 0.0, inward.x)
			var hearth: Vector3 = pos + inward * 3.1 + side * 0.65
			hearth.y = float(terrain.call("get_surface_height", hearth.x, hearth.z))

			var stop: Vector3 = hearth + (sc["off"] as Vector3)
			stop.y = float(terrain.call("get_surface_height", stop.x, stop.z))
			beast.position = stop
			beast.rotation.y = atan2(hearth.x - stop.x, hearth.z - stop.z)
			stage.set("_cam_yaw", float(sc["yaw"]))
			stage.set("_cam_dist", 14.5)
			stage.set("_cam_focus", beast.position + Vector3.UP * 2.2)
			stage.call("_update_camera")

			if int(visit.get("step")) != 0:
				visit.call("_end")
			visit.set("_sulk", 0.0)
			visit.call("_begin", ri)

			var crowd: Array[Node3D] = [r["chief"] as Node3D]
			for w: Dictionary in r["workers"]:
				crowd.append(w["node"] as Node3D)
			crowd.append(visit.get("child") as Node3D)

			# Let every neighbour walk on foot to their chosen spot.
			var walked_dry: bool = true
			for _f: int in range(220):
				visit.call("_gather", 0.05)
				for n: Node3D in crowd:
					if bool(terrain.call("is_water", n.position.x, n.position.z)):
						walked_dry = false
				if int(visit.get("_there")) >= crowd.size():
					break

			var arrived_all: bool = int(visit.get("_there")) >= crowd.size()
			var cam_pos: Vector3 = cam.global_position
			var hut_r: float = maxf(hut_aabb.size.x, hut_aabb.size.z) * 0.5
			var hut_h: float = hut_aabb.size.y
			var beast_inv: Transform3D = beast.global_transform.affine_inverse()
			var screen_rect: Rect2 = cam.get_viewport().get_visible_rect()

			for idx: int in range(crowd.size()):
				var n: Node3D = crowd[idx]
				var p: Vector3 = n.position
				var is_child: bool = idx == crowd.size() - 1
				var heights: Array[float] = [0.40, 0.78]
				if not is_child:
					heights = [0.55, 1.25]
				var in_water: bool = bool(terrain.call("is_water", p.x, p.z))
				var in_fire: bool = Vector2(p.x - hearth.x, p.z - hearth.z).length() < 1.45
				var on_screen: bool = true
				var hut_blocked: bool = false
				var beast_blocked: bool = false
				for h: float in heights:
					var pt: Vector3 = p + Vector3.UP * h
					if cam.is_position_behind(pt) or not screen_rect.has_point(cam.unproject_position(pt)):
						on_screen = false
					if _seg_hits_cylinder(cam_pos, pt, pos, hut_r, hut_h):
						hut_blocked = true
					if beast_aabb.intersects_segment(beast_inv * cam_pos, beast_inv * pt):
						beast_blocked = true
				var overlap: bool = false
				for j: int in range(idx + 1, crowd.size()):
					if Vector2(p.x - crowd[j].position.x, p.z - crowd[j].position.z).length() < 1.0:
						overlap = true
				if not walked_dry or not arrived_all or in_water or in_fire or not on_screen or hut_blocked or beast_blocked or overlap:
					all_ok = false
					if fail_detail.is_empty():
						fail_detail = "%s n=%d (arr=%s dry=%s water=%s fire=%s scr=%s hut=%s beast=%s ov=%s)" % [
							str(sc["label"]), idx, str(arrived_all), str(walked_dry), str(in_water),
							str(in_fire), str(on_screen), str(hut_blocked), str(beast_blocked), str(overlap),
						]
			visit.call("_end")

		_assert(all_ok, "RideVisit neighbours all visible, clear of hut/beast/fire/water and reachable in %s%s" % [oname, "" if all_ok else (" — " + fail_detail)])

	# Turning the camera slightly (0.3 rad) must not make settled neighbours run about.
	root.size = Vector2i(1280, 720)
	lm.set("viewport_size", Vector2(1280.0, 720.0))
	lm.set("is_portrait", false)
	await process_frame
	var r0: Dictionary = rivals[0] as Dictionary
	var p0: Vector3 = r0["pos"] as Vector3
	var in0: Vector3 = rival_work_script.call("facing", p0) as Vector3
	var hearth0: Vector3 = p0 + in0 * 3.1 + Vector3(-in0.z, 0.0, in0.x) * 0.65
	var stop0: Vector3 = hearth0 + Vector3(-2.1, 0.0, 0.4)
	stop0.y = float(terrain.call("get_surface_height", stop0.x, stop0.z))
	beast.position = stop0
	beast.rotation.y = atan2(hearth0.x - stop0.x, hearth0.z - stop0.z)
	stage.set("_cam_yaw", 0.0)
	stage.set("_cam_dist", 14.5)
	stage.set("_cam_focus", beast.position + Vector3.UP * 2.2)
	stage.call("_update_camera")
	visit.set("_sulk", 0.0)
	visit.call("_begin", 0)
	var crowd0: Array[Node3D] = [r0["chief"] as Node3D]
	for w: Dictionary in r0["workers"]:
		crowd0.append(w["node"] as Node3D)
	crowd0.append(visit.get("child") as Node3D)
	for _f: int in range(220):
		visit.call("_gather", 0.05)
		if int(visit.get("_there")) >= crowd0.size():
			break
	var settled_pos: Array[Vector3] = []
	for n: Node3D in crowd0:
		settled_pos.append(n.position)
	stage.set("_cam_yaw", 0.3)
	stage.call("_update_camera")
	for _f: int in range(40):
		visit.call("_gather", 0.05)
	var stayed_put: bool = true
	for i: int in range(crowd0.size()):
		if crowd0[i].position.distance_to(settled_pos[i]) > 0.01:
			stayed_put = false
	visit.call("_end")
	_assert(stayed_put, "Turning the camera by 0.3 rad moves no settled neighbour")

	root.size = old_root_size
	lm.set("viewport_size", old_vp)
	lm.set("is_portrait", old_port)
	root.remove_child(stage)
	stage.free()
	await process_frame
