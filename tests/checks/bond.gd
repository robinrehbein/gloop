extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	call_deferred("_run")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] ", label)
	else:
		_failed += 1
		printerr("[FAIL] ", label)


func _run() -> void:
	print("=== Bond Festplanet Check ===")
	_test_fest_rules()
	_test_bond_rules_old_save_and_offline()
	await _test_scene_models_and_ui()
	await process_frame
	AssetLib.clear_caches()
	await process_frame
	print("=== Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_fest_rules() -> void:
	_check(FestRules.KINDS.size() == 6, "FestRules has exactly 6 kinds")
	_check(FestRules.MAX_THINGS == 40, "FestRules keeps at most 40 things")

	# clean() rejects invalid entries and keeps only valid capped data
	var dirty: Dictionary = {
		"sites": 99999,
		"today": -5,
		"placed_today": "yes",
		"items": [
			{"id": 1, "author": "a", "by": "Anna", "kind": "bomb", "spot": [0, 60, 80], "tint": "5ce0c8", "day": 1, "at": 100},
			{"id": 2, "author": "b", "by": "Ben", "kind": "grove", "spot": [0, 0, 0], "tint": "5ce0c8", "day": 1, "at": 100},
			{"id": 3, "author": "c", "by": "Cleo", "kind": "fountain", "spot": [0, 60, 80], "tint": "BAD!", "day": 1, "at": 100},
			{"id": 4, "author": "d", "by": "Dora", "kind": "statue", "spot": [0, 60, 80], "tint": "ffca58", "look": {"mode": "creature", "name": "D"}, "day": 1, "at": 100},
		],
	}
	var cleaned: Dictionary = FestRules.clean(dirty)
	_check(int(cleaned["sites"]) == FestRules.MAX_SITES, "clean clamps sites")
	_check(not bool(cleaned["placed_today"]), "clean rejects non-bool placed_today")
	_check((cleaned["items"] as Array).size() == 2, "clean filters invalid kind/spot items")
	_check(str(cleaned["items"][0]["tint"]) == "5ce0c8", "clean replaces invalid hex tint")
	_check(int(cleaned["next_id"]) == 5, "clean advances next_id past max item id")

	# Beacon step earning (no double-award in same week, new week awards again)
	var f: Dictionary = FestRules.fresh()
	_check(FestRules.award_steps(f, 100, 39) == 0, "no site below step 1 (40)")
	_check(FestRules.award_steps(f, 100, 40) == 1, "1 site at step 1 (40)")
	_check(FestRules.award_steps(f, 100, 45) == 0, "no duplicate site at step 1 same week")
	_check(FestRules.award_steps(f, 100, 200) == 2, "2 more sites at steps 2 and 3")
	_check(int(f["sites"]) == 3, "total 3 sites after week reaches 200")
	_check(FestRules.award_steps(f, 101, 40) == 1, "new week grants step 1 again")

	# One item per member per UTC day
	var day0: int = 18000 * 86400
	_check(FestRules.place_item(f, "p1", "Anna", "grove", Vector3(0, 0.6, 0.8), {}, "5ce0c8", day0), "member can place first thing today")
	_check(not FestRules.place_item(f, "p1", "Anna", "arch", Vector3(0.6, 0, 0.8), {}, "5ce0c8", day0 + 3600), "same member blocked same UTC day")
	_check(FestRules.place_item(f, "p2", "Ben", "lantern", Vector3(0.6, 0, 0.8), {}, "ffca58", day0 + 3600), "other member allowed same UTC day")
	_check(FestRules.place_item(f, "p1", "Anna", "stage", Vector3(0.8, 0.6, 0), {}, "f28466", day0 + 86400), "same member allowed next UTC day")

	# At most 40 items; oldest is replaced
	var cap_f: Dictionary = FestRules.fresh()
	cap_f["sites"] = 50
	for i: int in range(45):
		FestRules.place_item(cap_f, "p1", "Anna", "grove" if i == 0 else "arch", Vector3(0, 0.6, 0.8), {}, "5ce0c8", day0 + i * 86400)
	_check((cap_f["items"] as Array).size() == 40, "cap holds 40 items after 45 placements")
	_check(int(cap_f["items"][0]["id"]) == 6, "oldest 5 items were replaced")
	_check(FestRules.new_since(cap_f["items"], 43).size() == 2, "new_since returns only unseen items")

	# Offline deterministic simulation for galaxy peoples
	var off_a: Dictionary = FestRules.fresh()
	var off_b: Dictionary = FestRules.fresh()
	var names: Array = ["Heimat", "Alpha", "Beta", "Gamma"]
	FestRules.sync_offline(off_a, [1, 2], names, 100, 100, day0, 42, "me", false)
	FestRules.sync_offline(off_b, [1, 2], names, 100, 100, day0, 42, "me", false)
	_check((off_a["items"] as Array).size() == 2, "offline peoples place at most 1 each per day")
	_check(off_a["items"] == off_b["items"], "offline placement is deterministic from date and seed")
	var again: int = FestRules.sync_offline(off_a, [1, 2], names, 100, 200, day0, 42, "me", false)
	_check(again == 0, "offline peoples do not place twice on same day")


func _test_bond_rules_old_save_and_offline() -> void:
	# Old savegame without "fest" key stays readable (BondRules stays pure {members, week, given})
	var old_home: Dictionary = BondRules.clean_home({"members": [1, 2], "week": 5, "given": 10}, 12)
	_check(old_home == {"members": [1, 2], "week": 5, "given": 10}, "old save keeps BondRules shape")
	var old_fest: Dictionary = FestRules.clean(null)
	_check(old_fest.has("items") and (old_fest["items"] as Array).is_empty(), "old save gets fresh fest state")

	# Leaving offline preserves placed items
	var now: int = 20000 * 86400
	var names: Array = ["Heimat", "Kora", "Milo", "Zara"]
	var home: Dictionary = BondRules.fresh_home()
	var fest_d: Dictionary = FestRules.fresh()
	BondRules.home_deed(home, "ask", {"target_id": "volk1"}, now, fest_d)
	BondRules.home_deed(home, "feed", {"amount": 40}, now, fest_d)
	var st: Dictionary = BondRules.home_state(home, names, "me", now, 77, fest_d)
	_check(int(st["fest"]["sites"]) >= 1, "offline bond state awards site at step 1")
	_check(BondRules.home_deed(home, "fest", {"author": "me", "by": "Du", "kind": "fountain", "spot": [0, 60, 80], "tint": "5ce0c8"}, now, fest_d), "offline player can place item")
	_check(BondRules.home_deed(home, "leave", {}, now, fest_d), "offline leave succeeds")
	_check((fest_d["items"] as Array).size() == 1, "leaving bond keeps festival items")


func _test_scene_models_and_ui() -> void:
	var gs: Node = root.get_node("GameState")
	var lm: Node = root.get_node("LayoutManager")
	var swm: Node = root.get_node("SharedWorldManager")
	gs.call("reset_new_game")
	swm.call("set_online_enabled", false)

	# Build all 6 festival item models using existing makers only
	var fest_script: Script = load("res://src/stages/space/fest_planet.gd")
	for kind: String in FestRules.KINDS:
		var look: Dictionary = gs.get("active_creature_dna") if kind == "statue" else {}
		var item: Dictionary = FestRules.make_item(1, "p1", "Anna", kind, Vector3(0, 0.6, 0.8), look, "5ce0c8", 1, 1)
		var node: Node3D = fest_script.call("make_thing", item) as Node3D
		_check(node != null and node.get_child_count() > 0, "FestPlanet.make_thing builds '%s'" % kind)
		if node != null:
			node.free()
	var statue_no_dna: Node3D = fest_script.call("make_thing", FestRules.make_item(2, "volk1", "Kora", "statue", Vector3(0, 0.6, 0.8), {}, "ffca58", 1, 1)) as Node3D
	_check(statue_no_dna != null and statue_no_dna.get_child_count() > 0, "statue fallback builds without DNA")
	if statue_no_dna != null:
		statue_no_dna.free()

	# Open SpaceStage, create offline bond, verify button, galaxy marker, rising queue, and UI bounds
	var space_script: Script = load("res://src/stages/space/space_stage.gd")
	var sp: Node = space_script.new()
	root.add_child(sp)
	await process_frame
	await process_frame

	var bond: Node = sp.get("_bond") as Node
	var now: int = int(Time.get_unix_time_from_system())
	var home: Dictionary = BondRules.fresh_home()
	var fest_home: Dictionary = FestRules.fresh()
	BondRules.home_deed(home, "ask", {"target_id": "volk1"}, now, fest_home)
	BondRules.home_deed(home, "feed", {"amount": 40}, now, fest_home)
	bond.set("home", home)
	bond.set("fest_home", fest_home)
	var st: Dictionary = BondRules.home_state(home, (sp.get("_systems") as Array).map(func(s: Dictionary) -> String: return str(s["name"])), str(swm.get("player_id")), now, int(bond.call("_world_seed")), fest_home)
	# Add two unseen items to verify sequential rising
	FestRules.place_item(fest_home, "volk1", "Kora", "grove", Vector3(0, 0.6, 0.8), {}, "5ce0c8", now - 86400)
	fest_home["sites"] = 2
	FestRules.place_item(fest_home, "volk2", "Milo", "lantern", Vector3(0.6, 0.6, 0.5), {}, "ffca58", now)
	st["fest"] = fest_home.duplicate(true)
	bond.call("take", st)

	var marks: Node3D = bond.get("_marks") as Node3D
	_check(marks.get_node_or_null("Beacon") != null, "galaxy beacon marker exists")
	_check(marks.get_child_count() == 2, "StarBond._marks keeps beacon + lane only (R248)")
	_check((sp.get("_galaxy_group") as Node3D).get_node_or_null("FestPlanetMark") != null, "FestPlanetMark exists in galaxy near beacon")

	bond.call("_open", {})
	var fest_btn: Button = bond.get("_fest_btn") as Button
	_check(fest_btn != null and fest_btn.visible and fest_btn.text == "Festplanet besuchen", "bond card shows 'Festplanet besuchen' button")

	# Check bond card & fest planet UI at 360x640 and 640x360
	var fest: Node = bond.get("_fest") as Node
	fest.call("open")
	await process_frame
	_check(bool(fest.get("active")), "FestPlanet opens")
	_check(not (fest.get("_current") as Dictionary).is_empty(), "new item starts rising on open")
	_check((fest.get("_queue") as Array).size() == 1, "remaining unseen item waits in queue")
	fest.call("_finish_rising")
	await process_frame
	_check(int((bond.get("fest_home") as Dictionary)["seen"]) == FestRules.max_id(fest_home["items"]), "what was seen is kept in the savegame")
	_check(int(FestRules.clean(bond.get("fest_home"))["seen"]) > 0, "clean keeps what was seen")
	# One drag counts once, although the project makes mouse events from touch.
	var before: Quaternion = (fest.get("_planet") as Node3D).quaternion
	var down: InputEventScreenTouch = InputEventScreenTouch.new()
	down.pressed = true
	fest.call("_input", down)
	var pull: InputEventScreenDrag = InputEventScreenDrag.new()
	pull.relative = Vector2(40.0, 0.0)
	fest.call("_input", pull)
	var copy: InputEventMouseMotion = InputEventMouseMotion.new()
	copy.relative = Vector2(40.0, 0.0)
	fest.call("_input", copy)
	_check(absf(before.angle_to((fest.get("_planet") as Node3D).quaternion) - 0.3) < 0.01, "a drag turns the planet once, not twice")
	fest.set("_dragging", false)

	for size: Vector2 in [Vector2(360.0, 640.0), Vector2(640.0, 360.0)]:
		var old_vp: Vector2 = lm.get("viewport_size")
		var old_port: bool = bool(lm.get("is_portrait"))
		lm.set("viewport_size", size)
		lm.set("is_portrait", size.y > size.x)
		fest.call("_place_ui")
		await process_frame
		var row_panel: Control = fest.get("_row_panel") as Control
		var top_card: Control = fest.get("_top_card") as Control
		var row_rect: Rect2 = row_panel.get_global_rect()
		var top_rect: Rect2 = top_card.get_global_rect()
		var fits_row: bool = row_rect.position.x >= -1.0 and row_rect.end.x <= size.x + 1.0 and row_rect.end.y <= size.y + 1.0
		var fits_top: bool = top_rect.position.x >= -1.0 and top_rect.end.x <= size.x + 1.0 and top_rect.position.y >= -1.0
		_check(fits_row and fits_top, "FestPlanet UI fits %.0fx%.0f (row=%s top=%s)" % [size.x, size.y, row_rect, top_rect])
		var all_big: bool = true
		for orb: Button in (fest.get("_orbs") as Dictionary).values():
			if orb.custom_minimum_size.x < 44.0 or orb.custom_minimum_size.y < 44.0:
				all_big = false
		_check(all_big, "all 6 fest buttons >= 44px at %.0fx%.0f" % [size.x, size.y])
		lm.set("viewport_size", old_vp)
		lm.set("is_portrait", old_port)

	# Close fest planet and test bond card fit at 640x360 and 360x640
	fest.call("close")
	_check((sp.get("_hud_canvas") as CanvasLayer).visible, "after a visit from the card the controls are back")
	bond.call("_open", {})
	for size: Vector2 in [Vector2(360.0, 640.0), Vector2(640.0, 360.0)]:
		var old_vp: Vector2 = lm.get("viewport_size")
		var old_port: bool = bool(lm.get("is_portrait"))
		lm.set("viewport_size", size)
		lm.set("is_portrait", size.y > size.x)
		bond.call("_place_card")
		await process_frame
		var card: Control = bond.get("_card") as Control
		var r: Rect2 = card.get_global_rect()
		_check(r.position.x >= -1.0 and r.end.x <= size.x + 1.0 and r.position.y >= -1.0 and r.end.y <= size.y + 1.0,
			"BondCard fits %.0fx%.0f (%s)" % [size.x, size.y, r])
		lm.set("viewport_size", old_vp)
		lm.set("is_portrait", old_port)
	bond.call("close")

	sp.queue_free()
	await process_frame
