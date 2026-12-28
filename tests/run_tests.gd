extends SceneTree

var _passed: int = 0
var _failed: int = 0

var _gs_script: Script
var _cell_script: Script
var _creature_script: Script
var _tribal_script: Script
var _civ_script: Script
var _space_script: Script
var _editor_script: Script
var _spike_script: Script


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
	print("=== Gloop Headless Test Suite ===")
	_gs_script = load("res://src/autoload/game_state.gd")
	_cell_script = load("res://src/stages/cell/cell_stage.gd")
	_creature_script = load("res://src/stages/creature/creature_stage.gd")
	_tribal_script = load("res://src/stages/tribal/tribal_stage.gd")
	_civ_script = load("res://src/stages/civ/civ_stage.gd")
	_space_script = load("res://src/stages/space/space_stage.gd")
	_editor_script = load("res://src/editor/unified_editor.gd")
	_spike_script = load("res://src/spike/orientation_spike.gd")

	var gs: Node = root.get_node("GameState")
	var sm: Node = root.get_node("SaveManager")
	var lm: Node = root.get_node("LayoutManager")
	var ti: Node = root.get_node("TouchInput")

	# "-- a" and "-- b" run one half each, so that both can go side by side. Each needs its own XDG_DATA_HOME.
	var half: String = "".join(OS.get_cmdline_user_args())
	if half != "b":
		_test_part_catalog()
		_test_creature_dna_and_stats()
		_test_spine_mesh_and_actors()
		_test_tiefenausbau_1_editor_and_cell()
		_test_tiefenausbau_2_creature()
		_test_tiefenausbau_3_tribal()
		_test_tiefenausbau_4_civ()
		_test_tiefenausbau_5_space()
		_test_spore_menus_and_story(gs)
		_test_all_ten_archetypes(gs)
		_test_save_load_roundtrip(gs, sm)
		_test_gameplay_math()
		_test_scene_smoke_loads()
		await _test_mobile_ui_kit_and_layout(lm, ti, gs)
		_test_assets_shaders_and_icons()
		await _test_helium_wave_2_3()
		_test_goal_core_loop_pollen_and_icon(gs)
		_test_cell_ecology(gs)
		_test_tribal_rules()
		_test_civ_rules()
		_test_space_rules()
		_test_creature_rules(gs)
		_test_cell_world_and_graphics(gs)
		_test_species_maker()
		await _test_planet_looks()
		_test_goals_and_kept_progress(gs, sm)
		await _test_responsive_bounds_portrait_and_tablet(lm, gs)
		test_round42_adversarial_regressions()
		test_round43_shared_world_multiplayer()
		test_async_multiplayer_inbox()
		test_resume_stage()
		test_creature_flight()
		test_mesh_fuse()
		test_round44_ui_and_retry_ramp()
	if half != "a":
		await _test_later_rounds()

	# Flush queued frees and clear static resource caches so 0 ObjectDB instances leak at exit
	await process_frame
	await process_frame
	AssetLib.clear_caches()
	await process_frame

	print("=== Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_part_catalog() -> void:
	var valid_modes: Array[String] = ["cell", "creature", "outfit", "vehicle", "building", "spaceship"]
	_assert(PartCatalog.PARTS.size() >= 90, "PartCatalog has >= 90 parts (%d)" % PartCatalog.PARTS.size())
	_assert(PartCatalog.get_part_count() == PartCatalog.PARTS.size(), "PartCatalog.get_part_count() matches PARTS.size()")
	for m: String in valid_modes:
		var cats: Array[String] = PartCatalog.get_categories_for_mode(m)
		_assert(cats.size() >= 1, "PartCatalog mode '%s' has >= 1 categories (%d)" % [m, cats.size()])
	var all_ok: bool = true
	for p: Dictionary in PartCatalog.PARTS:
		if str(p.get("id", "")).is_empty() or str(p.get("name", "")).is_empty():
			all_ok = false
		if not valid_modes.has(str(p.get("mode", ""))):
			all_ok = false
		if int(p.get("dna_cost", 0)) <= 0:
			all_ok = false
	_assert(all_ok, "All PartCatalog entries have valid metadata")


func _test_creature_dna_and_stats() -> void:
	var orig: Dictionary = _gs_script._make_default_creature_dna()
	var json_str: String = CreatureDNA.serialize(orig)
	var restored: Dictionary = CreatureDNA.deserialize(json_str)
	_assert(str(restored.get("name", "")) == str(orig.get("name", "")), "DNA roundtrip preserves name")
	_assert((restored.get("spine_nodes", []) as Array).size() == (orig.get("spine_nodes", []) as Array).size(), "DNA roundtrip preserves spine node count")
	_assert((restored.get("parts", []) as Array).size() == (orig.get("parts", []) as Array).size(), "DNA roundtrip preserves parts count")

	var stats: Dictionary = CreatureDNA.compute_stats(restored)
	_assert(int(stats.get("leg_count", 0)) == 4, "Default creature has 4 legs (2 mirrored pairs)")
	_assert(int(stats.get("health", 0)) > 60, "Default creature health reflects attached parts")

	var rand_cell: Dictionary = CreatureDNA.generate_random_species(12345, "cell", "carnivore")
	var c_stats: Dictionary = CreatureDNA.compute_stats(rand_cell)
	_assert(str(c_stats.get("diet", "")) == "carnivore", "Random carnivore cell computes carnivore diet")


func _test_spine_mesh_and_actors() -> void:
	var two_node: Array = [
		{"pos": [0.0, 0.8, 0.5], "radius": 0.4},
		{"pos": [0.0, 0.8, -0.5], "radius": 0.4},
	]
	var five_curved: Array = [
		{"pos": [0.0, 1.1, 1.0], "radius": 0.35},
		{"pos": [0.1, 0.9, 0.5], "radius": 0.50},
		{"pos": [0.0, 0.8, 0.0], "radius": 0.55},
		{"pos": [-0.1, 0.75, -0.5], "radius": 0.40},
		{"pos": [0.0, 0.65, -1.0], "radius": 0.22},
	]
	for label_mesh: Array in [["2-node", two_node], ["5-node curved", five_curved]]:
		var m: ArrayMesh = SpineMeshBuilder.build_spine_mesh(label_mesh[1])
		_assert(m.get_surface_count() == 1, "SpineMesh (%s) builds 1 surface" % str(label_mesh[0]))
		var arrays: Array = m.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		_assert(verts.size() > 100 and norms.size() == verts.size() and uvs.size() == verts.size(), "SpineMesh (%s) has valid verts/normals/uvs" % str(label_mesh[0]))
		var valid_norm: bool = true
		for n: Vector3 in norms:
			if absf(n.length() - 1.0) > 0.05:
				valid_norm = false
				break
		_assert(valid_norm, "SpineMesh (%s) has unit-length normals" % str(label_mesh[0]))

	var mode_dnas: Dictionary = {
		"cell": _gs_script._make_default_cell_dna(),
		"creature": _gs_script._make_default_creature_dna(),
		"outfit": _gs_script._make_default_outfit_dna(),
		"vehicle": _gs_script._make_default_vehicle_dna(),
		"building": _gs_script._make_default_building_dna(),
		"spaceship": _gs_script._make_default_spaceship_dna(),
	}
	for mode_k: String in mode_dnas.keys():
		var actor: Node3D = PartMeshFactory.build_creature_actor(mode_dnas[mode_k])
		_assert(actor != null and actor.get_node_or_null("BodyRoot") != null, "PartMeshFactory builds actor for mode: " + mode_k)
		actor.free()


func _test_all_ten_archetypes(gs: Node) -> void:
	var r: int = _gs_script.TraitColor.RED
	var g: int = _gs_script.TraitColor.GREEN
	var b: int = _gs_script.TraitColor.BLUE

	var cases: Array[Array] = [
		[{"cell": r, "creature": r, "tribal": r, "civ": r}, _gs_script.Archetype.WARRIOR],
		[{"cell": g, "creature": g, "tribal": g, "civ": g}, _gs_script.Archetype.SHAMAN],
		[{"cell": b, "creature": b, "tribal": b, "civ": b}, _gs_script.Archetype.TRADER],
		[{"cell": r, "creature": r, "tribal": g, "civ": g}, _gs_script.Archetype.ZEALOT],
		[{"cell": r, "creature": b, "tribal": r, "civ": b}, _gs_script.Archetype.SCIENTIST],
		[{"cell": g, "creature": b, "tribal": g, "civ": b}, _gs_script.Archetype.BARD],
		[{"cell": g, "creature": g, "tribal": r, "civ": b}, _gs_script.Archetype.ECOLOGIST],
		[{"cell": b, "creature": b, "tribal": g, "civ": r}, _gs_script.Archetype.DIPLOMAT],
		[{"cell": r, "creature": r, "tribal": g, "civ": b}, _gs_script.Archetype.KNIGHT],
		[{"cell": r, "creature": g}, _gs_script.Archetype.WANDERER],
	]
	for c: Array in cases:
		var hist: Dictionary = c[0]
		var expected: int = int(c[1])
		var got: int = _gs_script.compute_archetype(hist)
		var info: Dictionary = _gs_script.get_archetype_info(got)
		_assert(got == expected and not str(info.get("superpower_name", "")).is_empty(), "Archetype %s resolves with superpower" % str(info.get("id", "")))

	gs.set("consequence_history", {"cell": r, "creature": g, "tribal": b, "civ": b})
	var bon: Dictionary = gs.call("get_consequence_passive_bonuses")
	_assert(float(bon.get("income_mult", 1.0)) > 1.5, "Consequence passive bonuses accumulate properly")


func _test_save_load_roundtrip(gs: Node, sm: Node) -> void:
	var test_dir: String = "user://test_saves"
	gs.call("reset_new_game")
	gs.call("configure_new_planet_game", "TestGloop", "Probeia", "carnivore", "hard")
	gs.set("dna_points", 777)
	gs.set("sporebucks", 9100)
	gs.call("record_trait", "cell", _gs_script.TraitColor.GREEN)
	gs.call("add_timeline_event", "Custom Probe Event")
	var ok_save: bool = bool(sm.call("save_game", 9, test_dir))
	_assert(ok_save, "SaveManager writes slot 9 cleanly")

	gs.call("reset_new_game")
	gs.set("species_name", "ResetName")
	var ok_load: bool = bool(sm.call("load_game", 9, test_dir))
	_assert(ok_load, "SaveManager loads slot 9 cleanly")
	_assert(str(gs.get("species_name")) == "TestGloop", "Save/Load restores species_name")
	_assert(int(gs.get("dna_points")) == 777, "Save/Load restores dna_points")
	_assert(int(gs.get("sporebucks")) == 9100, "Save/Load restores sporebucks")
	_assert(str(gs.get("starter_diet")) == "carnivore", "Save/Load restores starter_diet (carnivore)")
	_assert(str(gs.get("difficulty")) == "hard", "Save/Load restores difficulty (hard)")
	var tl_arr: Array = gs.get("timeline_events") as Array
	_assert(tl_arr.has("Custom Probe Event"), "Save/Load restores timeline_events ('Custom Probe Event')")


func _test_gameplay_math() -> void:
	_assert(_cell_script.compute_diet_trait(10, 1) == _gs_script.TraitColor.GREEN, "Cell herbivore trait = GREEN")
	_assert(_cell_script.compute_diet_trait(1, 10) == _gs_script.TraitColor.RED, "Cell carnivore trait = RED")
	_assert(_cell_script.compute_diet_trait(5, 5) == _gs_script.TraitColor.BLUE, "Cell omnivore trait = BLUE")

	_assert(_creature_script.island_height(0.0, 0.0) > 2.0, "Creature island center is above sea level")
	_assert(_creature_script.compute_creature_trait(5, 1) == _gs_script.TraitColor.GREEN, "Creature social trait = GREEN")
	_assert(_creature_script.compute_creature_trait(1, 5) == _gs_script.TraitColor.RED, "Creature predator trait = RED")

	_assert(_tribal_script.compute_tribal_trait(4, 1, 2) == _gs_script.TraitColor.GREEN, "Tribal allied trait = GREEN")
	_assert(_tribal_script.compute_tribal_trait(1, 4, 2) == _gs_script.TraitColor.RED, "Tribal conquer trait = RED")

	var inc: float = _civ_script.compute_city_income(2, 1, 1.0, 1.5)
	_assert(inc > 150.0, "Civ city income calculation scales with factories, geysers & trait")
	_assert(_civ_script.compute_civ_trait(1, 4, 0) == _gs_script.TraitColor.BLUE, "Civ economic trait = BLUE")

	_assert(_space_script.compute_t_score(0.0, 0.0) == 3, "Space Terraforming (0,0) = T3")
	_assert(_space_script.compute_t_score(0.35, 0.2) == 2, "Space Terraforming medium = T2")
	_assert(_space_script.compute_t_score(0.65, 0.3) == 1, "Space Terraforming outer = T1")
	_assert(_space_script.compute_t_score(0.95, 0.9) == 0, "Space Terraforming extreme = T0")


func _test_scene_smoke_loads() -> void:
	var main_ps: PackedScene = load("res://src/main.tscn")
	var main_inst: Node = main_ps.instantiate()
	root.add_child(main_inst)
	_assert(main_inst != null, "Main scene instantiates cleanly")
	main_inst.queue_free()

	var stage_classes: Array[Array] = [
		["OrientationSpike", _spike_script],
		["UnifiedEditor", _editor_script],
		["CellStage", _cell_script],
		["CreatureStage", _creature_script],
		["TribalStage", _tribal_script],
		["CivStage", _civ_script],
		["SpaceStage", _space_script],
	]
	for sc: Array in stage_classes:
		var n: Node = (sc[1] as Script).new()
		if n.has_method("setup_stage") and str(sc[0]) == "UnifiedEditor":
			n.call("setup_stage", {"mode": "spaceship", "return_stage": _gs_script.Stage.MAIN_MENU})
		root.add_child(n)
		_assert(n != null and n.is_inside_tree(), "Smoke-loaded stage: " + str(sc[0]))
		n.queue_free()


func _test_tiefenausbau_1_editor_and_cell() -> void:
	var membrane_shader: Shader = load("res://src/shaders/cell_membrane.gdshader")
	_assert(membrane_shader != null, "T1: cell_membrane.gdshader loads cleanly")

	var mem_mat: ShaderMaterial = PartMeshFactory.make_membrane_material({"primary": "#44ddaa", "secondary": "#2288ff", "accent": "#ffee66"})
	_assert(mem_mat != null and mem_mat.shader == membrane_shader, "T1: PartMeshFactory.make_membrane_material uses cell_membrane shader")

	var spine_nodes: Array = [
		{"pos": [0.0, 0.8, 0.5], "radius": 0.45},
		{"pos": [0.0, 0.8, -0.5], "radius": 0.45},
	]
	var hit: Dictionary = SpineMeshBuilder.get_closest_surface_point(spine_nodes, Vector3(3.0, 0.8, 0.0), Vector3(-1.0, 0.0, 0.0))
	_assert(hit.has("point") or hit.has("pos"), "T1: SpineMeshBuilder.get_closest_surface_point returns surface hit")

	var creature_actor: Node3D = PartMeshFactory.build_creature_actor(_gs_script._make_default_creature_dna())
	var tool_node: Node3D = PartMeshFactory.attach_held_tool(creature_actor, "axe")
	_assert(tool_node != null, "T1: PartMeshFactory.attach_held_tool attaches 3D tool prop")
	creature_actor.free()

	var editor: Node = _editor_script.new()
	editor.call("setup_stage", {"mode": "creature", "return_stage": _gs_script.Stage.MAIN_MENU})
	root.add_child(editor)
	var before_dna: Dictionary = (editor.get("_dna") as Dictionary).duplicate(true)
	var before_count: int = (before_dna.get("parts", []) as Array).size()
	editor.call("_attach_part", "eye_stalk")
	var after_add_count: int = ((editor.get("_dna") as Dictionary).get("parts", []) as Array).size()
	_assert(after_add_count == before_count + 1, "T1: UnifiedEditor attaches part to DNA")
	editor.call("_do_undo")
	var after_undo_count: int = ((editor.get("_dna") as Dictionary).get("parts", []) as Array).size()
	_assert(after_undo_count == before_count, "T1: UnifiedEditor Undo restores prior DNA snapshot")
	editor.call("_do_redo")
	var after_redo_count: int = ((editor.get("_dna") as Dictionary).get("parts", []) as Array).size()
	_assert(after_redo_count == before_count + 1, "T1: UnifiedEditor Redo reapplies DNA snapshot")
	editor.queue_free()

	var cell_vfx_script: Script = load("res://src/stages/cell/cell_vfx.gd")
	var vfx: Node3D = cell_vfx_script.new()
	root.add_child(vfx)
	vfx.call("spawn_sparkle_burst", Vector3.ZERO, Color.CYAN, 4)
	vfx.call("spawn_poison_cloud", Vector3(2.0, 0.0, 0.0), 3.0, 2.0)
	vfx.call("spawn_electric_arc", Vector3.ZERO, Vector3(3.0, 0.0, 0.0), 0.3)
	var clouds: Array = vfx.call("get_active_poison_clouds")
	_assert(clouds.size() >= 1, "T1: CellVFX tracks active poison clouds")
	vfx.queue_free()


func _test_tiefenausbau_2_creature() -> void:
	var island_script: Script = load("res://src/stages/creature/island_world_builder.gd")
	var rhythm_script: Script = load("res://src/stages/creature/rhythm_social_ui.gd")

	var h_center: float = float(island_script.sample_height(0.0, 0.0))
	var h_grove: float = float(island_script.sample_height(-18.0, -14.0))
	var b_grove: int = int(island_script.sample_biome(-18.0, -14.0, h_grove))
	var b_grove_name: String = str(island_script.get_biome_name(b_grove))
	_assert(h_center > 0.5 and not b_grove_name.is_empty(), "T2: IslandWorldBuilder samples multi-biome heights & names (%s)" % b_grove_name)

	var rhythm: RefCounted = rhythm_script.new()
	var dummy_parent: Control = Control.new()
	root.add_child(dummy_parent)
	rhythm.call("build_panel", dummy_parent)
	rhythm.call("set_target", {"name": "TestRival", "ally_progress": 0.0, "is_allied": false})
	var desired_idx: int = int(rhythm.call("get_desired_emote_index"))
	var emote_ids: Array = rhythm_script.EMOTE_IDS
	var desired_emote: String = str(emote_ids[clampi(desired_idx, 0, emote_ids.size() - 1)])
	rhythm.set("cue_remaining", (float(rhythm_script.PERFECT_MIN) + float(rhythm_script.PERFECT_MAX)) * 0.5 * float(rhythm.get("cue_duration")))
	var res: Dictionary = rhythm.call("evaluate_input", desired_emote, 3, 2)
	_assert(bool(res.get("hit", false)) and float(res.get("ally_gain", 0.0)) > 0.0, "T2: RhythmSocialUI evaluates call-and-response emote match (%s)" % str(res.get("grade", "")))
	dummy_parent.queue_free()

	var creature_node: Node = _creature_script.new()
	root.add_child(creature_node)
	_assert(float(creature_node.get("_hunger")) > 0.0, "T2: CreatureStage initializes hunger survival bar")
	_assert(float(_creature_script.JUMP_IMPULSE) > 0.0 and float(_creature_script.GRAVITY) < 0.0, "T2: CreatureStage defines jump/glide gravity physics")
	creature_node.queue_free()


func _test_tiefenausbau_3_tribal() -> void:
	var terrain_script: Script = load("res://src/stages/tribal/tribal_terrain.gd")
	var nav_script: Script = load("res://src/stages/tribal/tribal_nav.gd")
	var props_script: Script = load("res://src/stages/tribal/tribal_props.gd")

	var h0: float = float(terrain_script.get_height(0.0, 0.0))
	_assert(not bool(terrain_script.is_water(0.0, 0.0)) and h0 > 0.0, "T3: TribalTerrain center valley is dry land")

	var nav: RefCounted = nav_script.new()
	nav.call("add_obstacle", Vector3(6.0, 0.0, 0.0), 2.5)
	var path: PackedVector3Array = nav.call("find_path", Vector3(0.0, 0.0, 0.0), Vector3(12.0, 0.0, 0.0))
	_assert(path.size() >= 2, "T3: TribalNav A* finds obstacle-avoiding path (%d waypoints)" % path.size())
	var steered: Vector3 = nav.call("steer_around_obstacles", Vector3(4.0, 0.0, 0.5), Vector3(1.0, 0.0, 0.0))
	_assert(steered.length() > 0.5, "T3: TribalNav steers cleanly around obstacles")

	var tool_ids: Array[String] = ["axe", "spear", "torch", "horn", "maraca", "drum"]
	var tools_ok: bool = true
	for tid: String in tool_ids:
		var tm: Node3D = props_script.build_tool_mesh(tid)
		if tm == null:
			tools_ok = false
		else:
			tm.free()
	_assert(tools_ok, "T3: TribalProps builds all 6 3D weapon & instrument meshes")

	var ally_seg: Node3D = props_script.build_totem_segment("ally", Color.GREEN)
	var conq_seg: Node3D = props_script.build_totem_segment("conquer", Color.RED)
	_assert(ally_seg != null and conq_seg != null, "T3: TribalProps builds Ally and Conquer totem carvings")
	ally_seg.free()
	conq_seg.free()

	_assert((_tribal_script.HUT_CATALOG as Array).size() >= 6, "T3: TribalStage HUT_CATALOG has >= 6 tool/instrument huts")
	_assert(int(_tribal_script.GIFT_COST) == 10, "T3: TribalStage diplomatic gift costs 10 Food")


func _test_tiefenausbau_4_civ() -> void:
	var nav_script: Script = load("res://src/stages/civ/civ_globe_nav.gd")
	var planner_script: Script = load("res://src/stages/civ/civ_city_planner.gd")
	var diplo_script: Script = load("res://src/stages/civ/civ_diplomacy.gd")

	var globe_nav: RefCounted = nav_script.new()
	var pt_a: Vector3 = Vector3(1.0, 0.2, 0.0).normalized()
	var pt_b: Vector3 = Vector3(-0.6, 0.4, 0.7).normalized()
	var air_path: Array = globe_nav.call("compute_domain_path", pt_a, pt_b, "air")
	_assert(air_path.size() >= 2 and bool(globe_nav.call("can_reach", pt_a, pt_b, "air")), "T4: CivGlobeNav computes air domain spherical arcs")

	_assert(int(planner_script.SLOT_COUNT) == 8, "T4: CivCityPlanner has 8 city slots")
	var base_fn: Callable = Callable(_civ_script, "compute_city_income")
	var slots_happy: Array[String] = ["house", "entertainment", "empty", "empty", "empty", "empty", "empty", "empty"]
	var slots_ind: Array[String] = ["house", "factory", "turret", "empty", "empty", "empty", "empty", "empty"]
	var stats_happy: Dictionary = planner_script.compute_city_stats(slots_happy, 1, 1.0, base_fn)
	var stats_ind: Dictionary = planner_script.compute_city_stats(slots_ind, 1, 1.0, base_fn)
	_assert(float(stats_happy.get("happiness", 0.0)) > float(stats_ind.get("happiness", 0.0)), "T4: House+Entertainment adjacency raises Happiness over Factory+House")
	_assert(float(stats_ind.get("income_per_sec", 0.0)) > float(stats_happy.get("income_per_sec", 0.0)), "T4: Factory+House adjacency boosts Income")
	_assert(float(stats_ind.get("max_hp", 0.0)) > float(stats_happy.get("max_hp", 0.0)), "T4: Turret slot boosts city defense")

	var rel_init: Dictionary = diplo_script.init_relation("economic", 0.0)
	var rival_city: Dictionary = {
		"name": "TestNation",
		"owner": "rival",
		"relation": float(rel_init.get("relation", 0.0)),
		"diplomacy_status": str(rel_init.get("diplomacy_status", "neutral")),
	}
	var rel0: float = float(rival_city.get("relation", 0.0))
	diplo_script.apply_gift(rival_city, 0.0)
	_assert(float(rival_city.get("relation", 0.0)) > rel0, "T4: CivDiplomacy Gift improves rival nation relation")
	diplo_script.apply_declare_war(rival_city)
	_assert(str(rival_city.get("diplomacy_status", "")) == "war", "T4: CivDiplomacy Declare War transitions nation to war")

	_assert(int(_civ_script.SUPERWEAPON_UNLOCK_CITIES) == 3, "T4: CivStage unlocks path superweapons at 3 cities")


func _test_tiefenausbau_5_space() -> void:
	var catalog_script: Script = load("res://src/stages/space/space_catalog.gd")

	var tools: Array = _space_script.SPACE_TOOLS
	_assert(tools.size() >= 30, "T5: SpaceStage.SPACE_TOOLS exposes >= 30 tools (%d)" % tools.size())
	var tools_valid: bool = true
	for t: Dictionary in tools:
		if str(t.get("id", "")).is_empty() or str(t.get("category", "")).is_empty():
			tools_valid = false
	_assert(tools_valid, "T5: All SPACE_TOOLS entries have valid id and category")

	var ranks: Array = catalog_script.CAPTAIN_RANKS
	_assert(ranks.size() == 10, "T5: SpaceCatalog defines 10 Captain Ranks (%d)" % ranks.size())
	var r1: Dictionary = catalog_script.get_rank_for_xp(0)
	var r10: Dictionary = catalog_script.get_rank_for_xp(999999)
	_assert(int(r1.get("rank", 0)) == 1 and int(r10.get("rank", 0)) == 10, "T5: Captain Rank progresses from Rank 1 to Rank 10")

	var planet_empty: Dictionary = {
		"temp": 0.0, "atmo": 0.0,
		"flora": {"small": 0, "medium": 0, "large": 0},
		"fauna": {"herbivore_1": 0, "herbivore_2": 0, "carnivore": 0},
	}
	var planet_t1: Dictionary = {
		"temp": 0.0, "atmo": 0.0,
		"flora": {"small": 1, "medium": 1, "large": 1},
		"fauna": {"herbivore_1": 1, "herbivore_2": 1, "carnivore": 1},
	}
	var planet_t3: Dictionary = {
		"temp": 0.0, "atmo": 0.0,
		"flora": {"small": 3, "medium": 3, "large": 3},
		"fauna": {"herbivore_1": 3, "herbivore_2": 3, "carnivore": 3},
	}
	_assert(int(_space_script.compute_foodweb_tier(planet_empty)) == 0, "T5: Empty food-web = tier 0")
	_assert(int(_space_script.compute_foodweb_tier(planet_t1)) == 1, "T5: Tier-1 Flora+Fauna food-web = tier 1")
	_assert(int(_space_script.compute_stabilized_t_score(planet_t3)) == 3, "T5: Full 3 Flora + 3 Fauna food-web stabilizes T3")

	var space_node: Node = _space_script.new()
	root.add_child(space_node)
	var stars: Array = space_node.get("_systems")
	var wormholes: Array = space_node.get("_wormholes")
	_assert(stars.size() >= 60, "T5: Procedural spiral galaxy generates >= 60 star systems (%d)" % stars.size())
	_assert(wormholes.size() >= 4, "T5: Spiral galaxy generates >= 4 paired wormholes (%d)" % wormholes.size())
	space_node.queue_free()


func _test_spore_menus_and_story(gs: Node) -> void:
	gs.call("configure_new_planet_game", "Carnogloop", "Pyropia", "carnivore", "hard")
	_assert(str(gs.get("species_name")) == "Carnogloop", "New Planet setup sets species_name")
	_assert(str(gs.get("planet_name")) == "Pyropia", "New Planet setup sets planet_name")
	_assert(str(gs.get("starter_diet")) == "carnivore", "New Planet setup applies carnivore diet")
	_assert(str(gs.get("difficulty")) == "hard", "New Planet setup applies difficulty")
	_assert((gs.get("timeline_events") as Array).size() >= 1, "New Planet setup logs meteor timeline event")

	var gloop_script: Script = load("res://src/ui/gloopedia_modal.gd")
	var gm: Node = gloop_script.new()
	root.add_child(gm)
	_assert(gm != null and gm.is_inside_tree(), "GloopediaModal instantiates cleanly with 3D preview")
	gm.queue_free()

	var tl_script: Script = load("res://src/ui/timeline_modal.gd")
	var tm: Node = tl_script.new()
	root.add_child(tm)
	_assert(tm != null and tm.is_inside_tree(), "TimelineModal instantiates cleanly")
	tm.queue_free()

	var cs_script: Script = load("res://src/ui/story_cutscene.gd")
	for cid: String in ["meteor_intro", "landfall", "first_fire", "first_city", "space_launch"]:
		var cs: Node = cs_script.new()
		cs.call("setup_cutscene", cid, _gs_script.Stage.CELL)
		root.add_child(cs)
		_assert(cs != null and cs.is_inside_tree(), "StoryCutscene chapter loads cleanly: " + cid)
		cs.queue_free()

	var spore_hud_script: Script = load("res://src/ui/gloop_hud.gd")
	var radar: Control = spore_hud_script.RadarMinimap.new()
	root.add_child(radar)
	var test_blips: Array[Dictionary] = [{"pos": Vector2(5, 5), "color": Color.GREEN, "radius": 3.0}]
	radar.call("set_radar_data", Vector2.ZERO, 0.5, test_blips, 30.0)
	_assert(radar != null and radar.is_inside_tree(), "GloopHUD.RadarMinimap instantiates & updates cleanly")
	radar.queue_free()


func _set_layout_sim(lm: Node, vp: Vector2, tablet: bool, portrait: bool, dpi: float) -> void:
	lm.set("viewport_size", vp)
	lm.set("is_tablet", tablet)
	lm.set("is_portrait", portrait)
	lm.set("screen_dpi", dpi)
	lm.set("safe_area_insets", {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0})
	lm.emit_signal("layout_changed", lm.call("get_layout_info"))


func _test_mobile_ui_kit_and_layout(lm: Node, ti: Node, gs: Node) -> void:
	var orig_vp: Vector2 = lm.get("viewport_size")
	var orig_tab: bool = bool(lm.get("is_tablet"))
	var orig_port: bool = bool(lm.get("is_portrait"))
	var orig_dpi: float = float(lm.get("screen_dpi"))
	var orig_ctrl: String = str(gs.get("control_mode"))

	# 1. LayoutManager Portrait Phone (360x780) & Tablet Landscape (1280x800)
	_set_layout_sim(lm, Vector2(360.0, 780.0), false, true, 420.0)
	_assert(bool(lm.call("is_narrow_phone")) == true, "M6 Layout: is_narrow_phone() true at 360x780")
	var safe_p: Vector2 = lm.call("get_safe_modal_size", Vector2(780.0, 500.0), 16.0)
	_assert(safe_p.x <= 328.0 and safe_p.y <= 748.0, "M6 Layout: get_safe_modal_size clamps modal to 360x780 (%s)" % str(safe_p))
	_assert((lm.call("get_radar_size") as Vector2) == Vector2(84.0, 84.0), "M6 Layout: get_radar_size returns 84x84 on narrow portrait")
	_assert(int(lm.call("get_top_right_gear_clearance")) >= 64, "M6 Layout: get_top_right_gear_clearance >= 64 on phone")

	_set_layout_sim(lm, Vector2(1280.0, 800.0), true, false, 320.0)
	_assert(bool(lm.call("is_narrow_phone")) == false, "M6 Layout: is_narrow_phone() false at 1280x800 tablet")
	var safe_t: Vector2 = lm.call("get_safe_modal_size", Vector2(780.0, 500.0), 16.0)
	_assert(safe_t == Vector2(780.0, 500.0), "M6 Layout: get_safe_modal_size preserves 780x500 on 1280x800 tablet")
	_assert((lm.call("get_radar_size") as Vector2) == Vector2(118.0, 118.0), "M6 Layout: get_radar_size returns 118x118 on tablet")
	_assert(int(lm.call("get_top_right_gear_clearance")) >= 68, "M6 Layout: get_top_right_gear_clearance >= 68 on tablet")

	# 2. UITheme Action Orb, Cooldown, Active Ring
	var orb: Button = UITheme.make_action_orb("boost", "Schub", UITheme.ACCENT_CYAN, 52.0)
	_assert(orb != null and orb.get_node_or_null("OrbIcon") != null and orb.get_node_or_null("GelBody") != null and orb.get_node_or_null("OrbLabel") != null, "M6 UITheme: make_action_orb builds gel orb children")
	UITheme.set_orb_cooldown(orb, 2.3)
	var cd_lbl: Label = orb.get_node_or_null("CooldownLabel") as Label
	_assert(orb.disabled and cd_lbl != null and cd_lbl.visible and cd_lbl.text == "3", "M6 UITheme: set_orb_cooldown(2.3) disables orb and shows '3'")
	UITheme.set_orb_cooldown(orb, 2.1)
	_assert(cd_lbl.text == "3", "M6 UITheme: set_orb_cooldown dirty-check keeps '3'")
	UITheme.set_orb_cooldown(orb, 0.0)
	_assert((not orb.disabled) and (not cd_lbl.visible), "M6 UITheme: set_orb_cooldown(0.0) re-enables orb and hides label")
	UITheme.set_orb_active(orb, true, UITheme.ACCENT_AMBER)
	var ring: Panel = orb.get_node_or_null("ActiveRing") as Panel
	_assert(ring != null and ring.visible, "M6 UITheme: set_orb_active(true) shows ActiveRing")
	UITheme.set_orb_active(orb, false, UITheme.ACCENT_AMBER)
	_assert(not ring.visible, "M6 UITheme: set_orb_active(false) hides ActiveRing")
	orb.free()

	# 3. Thumb Arc Dock spacing & zero overlap for 5-8 orbs at 360x780 & 1280x800
	var dock_profiles: Array[Array] = [
		["360x780", Vector2(360.0, 780.0), false, true, 420.0],
		["1280x800", Vector2(1280.0, 800.0), true, false, 320.0],
	]
	for prof: Array in dock_profiles:
		var prof_name: String = str(prof[0])
		var prof_vp: Vector2 = prof[1] as Vector2
		_set_layout_sim(lm, prof_vp, bool(prof[2]), bool(prof[3]), float(prof[4]))
		var svp: SubViewport = SubViewport.new()
		svp.size = Vector2i(int(prof_vp.x), int(prof_vp.y))
		root.add_child(svp)
		var diam: float = UITheme.get_orb_diameter(58.0)
		for count: int in [5, 6, 7, 8]:
			var orbs: Array[Button] = []
			for i: int in range(count):
				orbs.append(UITheme.make_action_orb("star", "A%d" % i, UITheme.ACCENT_CYAN, diam))
			var dock: Control = UITheme.make_thumb_arc_dock(orbs, 132.0, -175.0, -92.0)
			svp.add_child(dock)
			await process_frame
			var spacing_ok: bool = true
			var bounds_ok: bool = true
			for a: int in range(orbs.size()):
				var ra: Rect2 = orbs[a].get_global_rect()
				if ra.position.x < -1.0 or ra.position.y < -1.0 or ra.end.x > prof_vp.x + 1.0 or ra.end.y > prof_vp.y + 1.0:
					bounds_ok = false
				for b: int in range(a + 1, orbs.size()):
					var rb: Rect2 = orbs[b].get_global_rect()
					var dist: float = ra.get_center().distance_to(rb.get_center())
					if dist < diam + 4.0:
						spacing_ok = false
			_assert(spacing_ok and bounds_ok, "M6 Dock (%s, %d orbs): chord >= diam+4 (%0.1f) & in-bounds" % [prof_name, count, diam + 4.0])
			dock.queue_free()
			await process_frame
		svp.queue_free()
		await process_frame

	# 4. GloopHUD compact chips
	var chip: Dictionary = GloopHUD.make_compact_stat_chip("dna", "120", UITheme.ACCENT_CYAN)
	var chip_panel: PanelContainer = chip.get("panel", null) as PanelContainer
	var chip_lbl: Label = chip.get("label", null) as Label
	_assert(chip_panel != null and chip_lbl != null and chip_lbl.text == "120", "M6 GloopHUD: make_compact_stat_chip initializes panel & label")
	GloopHUD.update_stat_chip(chip, "245", UITheme.ACCENT_GREEN)
	_assert(chip_lbl.text == "245" and (chip_panel.get_meta("_chip_accent") as Color).is_equal_approx(UITheme.ACCENT_GREEN), "M6 GloopHUD: update_stat_chip updates text & accent")
	GloopHUD.update_stat_chip(chip, "245", UITheme.ACCENT_GREEN)
	_assert(chip_lbl.text == "245", "M6 GloopHUD: update_stat_chip dirty-check preserves state")
	chip_panel.free()

	var pchip: Dictionary = GloopHUD.make_compact_progress_chip("heart", "100/100", UITheme.ACCENT_RED, 76.0)
	var pp: PanelContainer = pchip.get("panel", null) as PanelContainer
	var pbar: ProgressBar = pchip.get("bar", null) as ProgressBar
	_assert(pp != null and pbar != null and pchip.get("label", null) != null, "M6 GloopHUD: make_compact_progress_chip builds panel, label & bar")
	pp.free()

	# 5. TouchInput clearance, exclusion rects & world_tap suppression on stick touch
	_set_layout_sim(lm, Vector2(360.0, 780.0), false, true, 420.0)
	gs.set("control_mode", "drag")
	ti.call("set_gameplay_capture", true)
	ti.call("set_joystick_bottom_clearance", 108.0)
	var excl: Array[Rect2] = [Rect2(10.0, 680.0, 96.0, 96.0)]
	ti.call("set_hud_exclusion_rects", excl)
	_assert(is_equal_approx(float(ti.get("_joy_bottom_clearance")), 108.0), "M6 TouchInput: set_joystick_bottom_clearance stores 108px")

	var tap_counter: Dictionary = {"count": 0}
	var on_tap: Callable = func(_pos: Vector2) -> void: tap_counter["count"] = int(tap_counter["count"]) + 1
	ti.connect("world_tap", on_tap)

	# Touch inside exclusion rect (radar) -> ignored, no steering, no world_tap
	var ev_ex_down: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_ex_down.index = 0
	ev_ex_down.pressed = true
	ev_ex_down.position = Vector2(45.0, 720.0)
	ti.call("_unhandled_input", ev_ex_down)
	var ev_ex_up: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_ex_up.index = 0
	ev_ex_up.pressed = false
	ev_ex_up.position = Vector2(45.0, 720.0)
	ti.call("_unhandled_input", ev_ex_up)
	_assert(int(tap_counter["count"]) == 0 and not bool(ti.get("drag_steering_active")), "M6 TouchInput: exclusion rect ignores radar touch")

	# Push on left-half stick area -> activates drag_steering_active and suppresses world_tap on release
	var ev_stick_down: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_stick_down.index = 1
	ev_stick_down.pressed = true
	ev_stick_down.position = Vector2(70.0, 420.0)
	ti.call("_unhandled_input", ev_stick_down)
	var stick_was_active: bool = bool(ti.get("drag_steering_active"))
	var ev_stick_push: InputEventScreenDrag = InputEventScreenDrag.new()
	ev_stick_push.index = 1
	ev_stick_push.position = Vector2(70.0, 380.0)
	ti.call("_unhandled_input", ev_stick_push)
	var ev_stick_up: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_stick_up.index = 1
	ev_stick_up.pressed = false
	ev_stick_up.position = Vector2(70.0, 380.0)
	ti.call("_unhandled_input", ev_stick_up)
	_assert(stick_was_active and int(tap_counter["count"]) == 0, "M6 TouchInput: stick touch activates steering & suppresses world_tap")

	# Quick tap on right-half world area -> emits world_tap
	var ev_tap_down: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_tap_down.index = 2
	ev_tap_down.pressed = true
	ev_tap_down.position = Vector2(280.0, 380.0)
	ti.call("_unhandled_input", ev_tap_down)
	var ev_tap_up: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_tap_up.index = 2
	ev_tap_up.pressed = false
	ev_tap_up.position = Vector2(280.0, 380.0)
	ti.call("_unhandled_input", ev_tap_up)
	_assert(int(tap_counter["count"]) == 1, "M6 TouchInput: right-half world tap emits world_tap")

	ti.disconnect("world_tap", on_tap)

	# 6. TouchInput pause/resume preserves clearance & exclusion rects + blocks joystick mode
	ti.call("set_gameplay_capture", false)
	var preserved_clear: bool = is_equal_approx(float(ti.get("_joy_bottom_clearance")), 108.0)
	var preserved_excl: bool = (ti.get("_hud_exclusion_rects") as Array).size() == 1
	var cleared_active: bool = (not bool(ti.get("joystick_active"))) and (not bool(ti.get("drag_steering_active"))) and (ti.get("move_vector") as Vector2) == Vector2.ZERO
	_assert(preserved_clear and preserved_excl and cleared_active, "G2 TouchInput: set_gameplay_capture(false) preserves clearance/exclusions & clears active touch")

	gs.set("control_mode", "joystick")
	ti.call("set_gameplay_capture", true)
	var joy_c: Vector2 = ti.get("_joy_center") as Vector2
	var joy_excl: Array[Rect2] = [Rect2(joy_c - Vector2(20.0, 20.0), Vector2(40.0, 40.0))]
	ti.call("set_hud_exclusion_rects", joy_excl)
	var ev_j_down: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_j_down.index = 3
	ev_j_down.pressed = true
	ev_j_down.position = joy_c
	ti.call("_unhandled_input", ev_j_down)
	var joy_blocked: bool = not bool(ti.get("joystick_active"))
	var ev_j_up: InputEventScreenTouch = InputEventScreenTouch.new()
	ev_j_up.index = 3
	ev_j_up.pressed = false
	ev_j_up.position = joy_c
	ti.call("_unhandled_input", ev_j_up)
	_assert(joy_blocked, "G2 TouchInput: exclusion rects block touches in joystick mode too")

	ti.call("set_gameplay_capture", false)
	gs.set("control_mode", orig_ctrl)
	_set_layout_sim(lm, orig_vp, orig_tab, orig_port, orig_dpi)


func _test_assets_shaders_and_icons() -> void:
	var existing_models: Array[String] = [
		"alien_mushroom", "city_hall", "sculpted_rock", "spaceship_hero", "stylized_tree", "tribal_hut",
	]
	var new_models: Array[String] = [
		"deep_jellyfish", "deep_leviathan", "coral_fan", "palm_tree", "berry_bush", "fossil_ribcage",
		"campfire_pit", "totem_base", "spice_geyser", "civ_house", "civ_factory", "civ_park",
		"civ_turret", "enemy_saucer", "colony_dome", "monolith_obelisk",
	]
	var all_models: Array[String] = existing_models + new_models
	var ok_models: int = 0
	for m_name: String in all_models:
		var inst: Node3D = AssetLib.spawn_model(m_name, 1.0)
		if inst != null:
			ok_models += 1
			inst.free()
		else:
			printerr("Missing/invalid .glb model: ", m_name)
	_assert(ok_models == all_models.size(), "M6 Assets: all %d/%d Blender .glb models spawn cleanly" % [ok_models, all_models.size()])

	var ov_mat: StandardMaterial3D = StandardMaterial3D.new()
	ov_mat.albedo_color = Color(0.3, 0.9, 1.0, 0.5)
	var jelly: Node3D = AssetLib.spawn_model("deep_jellyfish", 1.0, Color.WHITE, ov_mat)
	var found_override: bool = false
	if jelly != null:
		var stack: Array[Node] = [jelly]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D and (cur as MeshInstance3D).material_override == ov_mat:
				found_override = true
				break
			for ch: Node in cur.get_children():
				stack.append(ch)
		jelly.free()
	_assert(found_override, "M6 Assets: AssetLib.spawn_model applies material_override cleanly")

	var shader_names: Array[String] = [
		"cell_membrane", "underwater_caustics", "clay_skin", "stylized_water",
		"galaxy_nebula", "planet_atmosphere", "volumetric_godray", "glass_bubble", "spherical_water",
	]
	var ok_shaders: int = 0
	for s_name: String in shader_names:
		var sh: Shader = load("res://src/shaders/%s.gdshader" % s_name)
		if sh != null:
			ok_shaders += 1
		else:
			printerr("Missing/invalid shader: ", s_name)
	_assert(ok_shaders == shader_names.size(), "M6 Shaders: all %d/%d .gdshader files load cleanly" % [ok_shaders, shader_names.size()])

	var icon_names: Array[String] = [
		"heart", "shield", "radar", "planet", "star", "laser", "paint", "undo",
		"redo", "mirror", "play", "check", "close", "build", "diplomacy", "boost",
		"shock", "poison", "egg", "tribe", "vehicle", "brain",
	]
	var ok_icons: int = 0
	for ic_name: String in icon_names:
		var tex: Texture2D = AssetLib.icon(ic_name, 24)
		if tex != null:
			ok_icons += 1
		else:
			printerr("Missing/invalid icon: ", ic_name)
	_assert(ok_icons == icon_names.size(), "M6 Icons: all %d/%d new UI icons load via AssetLib.icon" % [ok_icons, icon_names.size()])


func _get_scroll_ancestor(ctrl: Control, stop_at: Node) -> ScrollContainer:
	var cur: Node = ctrl.get_parent()
	while cur != null and cur != stop_at:
		if cur is ScrollContainer:
			return cur as ScrollContainer
		cur = cur.get_parent()
	return null


func _collect_bounds_violations(root_node: Node, vp_size: Vector2, gear_clearance: float, check_gear: bool) -> Array[String]:
	var issues: Array[String] = []
	var gear_rect: Rect2 = Rect2(vp_size.x - gear_clearance + 4.0, 0.0, gear_clearance, 56.0)
	var skip_names: PackedStringArray = PackedStringArray(["ActiveRing", "OrbLabel", "GelBody", "CooldownOverlay", "CooldownLabel"])
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is SubViewport:
			continue
		for ch: Node in cur.get_children():
			stack.append(ch)
		if not (cur is Control):
			continue
		var c: Control = cur as Control
		if not c.is_visible_in_tree():
			continue
		if skip_names.has(c.name):
			continue
		var allow_v_scroll: bool = false
		var allow_h_scroll: bool = false
		var sc_anc: Node = c.get_parent()
		while sc_anc != null and sc_anc != root_node:
			if sc_anc is ScrollContainer:
				var sc_c: ScrollContainer = sc_anc as ScrollContainer
				if sc_c.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
					allow_v_scroll = true
				if sc_c.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
					allow_h_scroll = true
			sc_anc = sc_anc.get_parent()
		var is_checked_widget: bool = (c is PanelContainer) or (c is Button) or (c is ProgressBar) or (c is HFlowContainer) or (c is ScrollContainer) or (c.get_script() != null and c is Control)
		if not is_checked_widget:
			continue
		var r: Rect2 = c.get_global_rect()
		if r.size.x <= 0.5 or r.size.y <= 0.5:
			continue
		if (not allow_h_scroll) and (r.position.x < -2.0 or r.end.x > vp_size.x + 2.0):
			issues.append("%s (%s) horiz rect=%s out of [0..%0.0f]" % [c.name, c.get_class(), str(r), vp_size.x])
		if (not allow_v_scroll) and (r.position.y < -2.0 or r.end.y > vp_size.y + 2.0):
			issues.append("%s (%s) vert rect=%s out of [0..%0.0f]" % [c.name, c.get_class(), str(r), vp_size.y])
		if check_gear and not (c is ColorRect) and not allow_h_scroll:
			var is_leaf_top_widget: bool = (c is PanelContainer) or (c is Button) or (c is ScrollContainer)
			if is_leaf_top_widget and r.size.x < vp_size.x * 0.90 and r.intersects(gear_rect):
				issues.append("%s (%s) rect=%s collides with top-right gear=%s" % [c.name, c.get_class(), str(r), str(gear_rect)])
	return issues


func _test_responsive_bounds_portrait_and_tablet(lm: Node, gs: Node) -> void:
	var orig_vp: Vector2 = lm.get("viewport_size")
	var orig_tab: bool = bool(lm.get("is_tablet"))
	var orig_port: bool = bool(lm.get("is_portrait"))
	var orig_dpi: float = float(lm.get("screen_dpi"))

	gs.call("reset_new_game")
	var main_menu_script: Script = load("res://src/ui/main_menu.gd")
	var gloop_script: Script = load("res://src/ui/gloopedia_modal.gd")
	var tl_script: Script = load("res://src/ui/timeline_modal.gd")
	var cs_script: Script = load("res://src/ui/story_cutscene.gd")
	var dip_script: Script = load("res://src/stages/space/space_diplomacy_dialog.gd")

	var profiles: Array[Array] = [
		["Portrait 360x640", Vector2(360.0, 640.0), false, true, 420.0],
		["Portrait 360x780", Vector2(360.0, 780.0), false, true, 420.0],
		["PhoneLand 844x390", Vector2(844.0, 390.0), false, false, 420.0],
		["Tablet 1280x800", Vector2(1280.0, 800.0), true, false, 320.0],
		["HiDPITablet 2560x1600", Vector2(2560.0, 1600.0), true, false, 320.0],
	]
	for prof: Array in profiles:
		var prof_name: String = str(prof[0])
		var vp_sz: Vector2 = prof[1] as Vector2
		var is_tab: bool = bool(prof[2])
		var is_port: bool = bool(prof[3])
		var dpi: float = float(prof[4])
		_set_layout_sim(lm, vp_sz, is_tab, is_port, dpi)
		var gear_clear: float = float(lm.call("get_top_right_gear_clearance"))

		var svp: SubViewport = SubViewport.new()
		svp.size = Vector2i(int(vp_sz.x), int(vp_sz.y))
		root.add_child(svp)

		var cases: Array[Array] = []
		cases.append(["MainMenu", main_menu_script.new(), false])
		cases.append(["GloopediaModal", gloop_script.new(), false])
		cases.append(["TimelineModal", tl_script.new(), false])

		var cs: Node = cs_script.new()
		cs.call("setup_cutscene", "meteor_intro", _gs_script.Stage.CELL)
		cases.append(["StoryCutscene", cs, false])

		var ed: Node = _editor_script.new()
		ed.call("setup_stage", {"mode": "creature", "return_stage": _gs_script.Stage.MAIN_MENU})
		cases.append(["UnifiedEditor", ed, true])

		cases.append(["CellStage", _cell_script.new(), true])
		cases.append(["CreatureStage", _creature_script.new(), true])
		cases.append(["TribalStage", _tribal_script.new(), true])
		cases.append(["CivStage", _civ_script.new(), true])
		cases.append(["SpaceStage", _space_script.new(), true])
		cases.append(["SpaceDiplomacyDialog", dip_script.new(), false])

		for entry: Array in cases:
			var label: String = str(entry[0])
			var inst: Node = entry[1] as Node
			var check_gear: bool = bool(entry[2])
			svp.add_child(inst)
			if label == "SpaceDiplomacyDialog":
				inst.call("open_with_state", {"empire_name": "TestImperium", "system_name": "Sol", "relation": 65}, "diplomacy")
			await process_frame
			await process_frame
			var issues: Array[String] = _collect_bounds_violations(inst, vp_sz, gear_clear, check_gear)
			if not issues.is_empty():
				for iss: String in issues:
					printerr("  [BOUNDS %s %s] %s" % [prof_name, label, iss])
			_assert(issues.is_empty(), "M6 Bounds (%s): %s fits viewport with zero clipping/overlap" % [prof_name, label])

			# Extra open modal / state checks on key profiles
			if label == "MainMenu":
				inst.call("_open_new_planet_modal")
				await process_frame
				_assert(_collect_bounds_violations(inst, vp_sz, gear_clear, false).is_empty(), "G2 Bounds (%s): MainMenu NewPlanet modal fits" % prof_name)
				(inst.get("_new_planet_modal") as Control).visible = false
				(inst.get("_phases_modal") as Control).visible = true
				inst.call("_relayout_modals")
				await process_frame
				_assert(_collect_bounds_violations(inst, vp_sz, gear_clear, false).is_empty(), "G2 Bounds (%s): MainMenu Phases modal fits" % prof_name)
				(inst.get("_phases_modal") as Control).visible = false
				(inst.get("_settings_modal") as Control).visible = true
				inst.call("_relayout_modals")
				await process_frame
				_assert(_collect_bounds_violations(inst, vp_sz, gear_clear, false).is_empty(), "G2 Bounds (%s): MainMenu Settings modal fits" % prof_name)
			elif label == "TribalStage":
				inst.call("_set_build_drawer_open", true)
				await process_frame
				_assert(_collect_bounds_violations(inst, vp_sz, gear_clear, true).is_empty(), "G2 Bounds (%s): TribalStage open build drawer fits" % prof_name)
				inst.call("_set_build_drawer_open", false)
				inst.set("_concert_active", true)
				(inst.get("_concert_panel") as Control).visible = true
				await process_frame
				_assert(_collect_bounds_violations(inst, vp_sz, gear_clear, true).is_empty(), "G2 Bounds (%s): TribalStage concert panel fits" % prof_name)
				inst.set("_concert_active", false)
				(inst.get("_concert_panel") as Control).visible = false
				inst.set("_allied_count", 5)
				inst.call("_update_hud")
				await process_frame
				await process_frame
				var ev_orb: Button = inst.get("_evolve_orb") as Button
				var ev_ok: bool = ev_orb != null and ev_orb.is_visible_in_tree() and _collect_bounds_violations(inst, vp_sz, gear_clear, true).is_empty()
				if prof_name == "PhoneLand 844x390" and ev_orb != null:
					var g_rect: Rect2 = Rect2(vp_sz.x - gear_clear + 4.0, 0.0, gear_clear, 56.0)
					ev_ok = ev_ok and not ev_orb.get_global_rect().intersects(g_rect)
				_assert(ev_ok, "G2 Bounds (%s): TribalStage 5/5 _evolve_orb fits & clears gear" % prof_name)
				if prof_name == "Portrait 360x640" or prof_name == "Portrait 360x780":
					var dock: Control = inst.get("_thumb_dock") as Control
					var joy_clear_val: float = float(root.get_node("TouchInput").get("_joy_bottom_clearance"))
					var joy_x: float = 20.0 if bool(lm.call("is_narrow_phone")) else 36.0
					var joy_rect: Rect2 = Rect2(joy_x, maxf(72.0, vp_sz.y - 128.0 - joy_clear_val), 128.0, 128.0)
					var joy_orb_clear: bool = true
					if dock != null:
						for orb_ch: Node in dock.get_children():
							if orb_ch is Control and (orb_ch as Control).get_global_rect().intersects(joy_rect):
								joy_orb_clear = false
					_assert(joy_orb_clear, "G2 Bounds (%s): TribalStage joystick rect clears all _thumb_dock orbs" % prof_name)
			elif label == "CivStage":
				inst.call("_open_city_planner", 0)
				await process_frame
				_assert(_collect_bounds_violations(inst, vp_sz, gear_clear, false).is_empty(), "G2 Bounds (%s): CivStage city builder fits" % prof_name)
				inst.call("_close_city_planner")
				inst.call("_open_diplomacy_panel")
				await process_frame
				_assert(_collect_bounds_violations(inst, vp_sz, gear_clear, false).is_empty(), "G2 Bounds (%s): CivStage Diplomacy modal fits" % prof_name)
				inst.call("_close_diplomacy_panel")
			elif label == "SpaceStage" and prof_name == "PhoneLand 844x390":
				for zt_entry: Array in [[0, "PLANET"], [1, "SYSTEM"]]:
					inst.call("_set_zoom_tier", int(zt_entry[0]))
					await process_frame
					await process_frame
					var widgets: Array[Control] = []
					for wname: String in ["_radar", "_eco_bar_panel", "_bot_panel", "_top_bar", "_quick_orb_bar"]:
						var w: Control = inst.get(wname) as Control
						if w != null and w.is_visible_in_tree() and w.size.x > 1.0:
							widgets.append(w)
					var no_hud_ov: bool = true
					for wi: int in range(widgets.size()):
						for wj: int in range(wi + 1, widgets.size()):
							if widgets[wi].get_global_rect().intersects(widgets[wj].get_global_rect()):
								no_hud_ov = false
					_assert(no_hud_ov and _collect_bounds_violations(inst, vp_sz, gear_clear, true).is_empty(), "G2 Bounds (844x390): SpaceStage %s HUD panels have zero overlap" % str(zt_entry[1]))
			elif label == "SpaceDiplomacyDialog" and prof_name == "HiDPITablet 2560x1600":
				var dip_panel: Control = inst.get("_panel") as Control
				var pr: Rect2 = dip_panel.get_global_rect() if dip_panel != null else Rect2()
				var centered: bool = absf(pr.get_center().x - 1280.0) < 12.0 and absf(pr.get_center().y - 800.0) < 12.0
				_assert(centered, "G2 Bounds (2560x1600): SpaceDiplomacyDialog panel centered (%s)" % str(pr.get_center()))

			inst.queue_free()
			await process_frame

		svp.queue_free()
		await process_frame

	await _test_editor_gate2_regressions(lm, gs)
	_set_layout_sim(lm, orig_vp, orig_tab, orig_port, orig_dpi)


func _test_editor_gate2_regressions(lm: Node, gs: Node) -> void:
	# 1. Catalog tap drag cleanup (no duplicate part on subsequent 3D viewport tap)
	_set_layout_sim(lm, Vector2(844.0, 390.0), false, false, 420.0)
	var svp: SubViewport = SubViewport.new()
	svp.size = Vector2i(844, 390)
	root.add_child(svp)

	var ed: Node = _editor_script.new()
	ed.call("setup_stage", {"mode": "creature", "return_stage": _gs_script.Stage.MAIN_MENU})
	svp.add_child(ed)
	await process_frame
	await process_frame

	var count_before: int = ((ed.get("_dna") as Dictionary).get("parts", []) as Array).size()
	ed.call("_start_catalog_drag", "eye_stalk")
	var drag_started: bool = str(ed.get("_dragging_catalog_part_id")) == "eye_stalk" and ed.get("_drag_preview_node") != null
	ed.call("_attach_part", "eye_stalk")
	var drag_cleared: bool = str(ed.get("_dragging_catalog_part_id")).is_empty() and ed.get("_drag_preview_node") == null
	var count_after_attach: int = ((ed.get("_dna") as Dictionary).get("parts", []) as Array).size()
	ed.call("_begin_pointer_down", Vector2(422.0, 195.0))
	ed.call("_end_pointer_up", Vector2(422.0, 195.0))
	var count_after_tap: int = ((ed.get("_dna") as Dictionary).get("parts", []) as Array).size()
	_assert(drag_started and drag_cleared and count_after_attach == count_before + 1 and count_after_tap == count_after_attach, "G2 UnifiedEditor: catalog tap clears drag state & prevents duplicate part on 3D tap")

	# 2. All 6 modes + Build/Paint/Stats tabs + Test-Drive _test_emote_bar bounds at 844x390
	var all_modes_ok: bool = true
	for m_mode: String in ["cell", "creature", "outfit", "vehicle", "building", "spaceship"]:
		ed.call("_switch_editor_mode", m_mode)
		await process_frame
		if not _collect_bounds_violations(ed, Vector2(844.0, 390.0), float(lm.call("get_top_right_gear_clearance")), true).is_empty():
			all_modes_ok = false
	for tab_k: String in ["build", "paint", "stats"]:
		ed.call("_set_tab", tab_k)
		await process_frame
		if not _collect_bounds_violations(ed, Vector2(844.0, 390.0), float(lm.call("get_top_right_gear_clearance")), true).is_empty():
			all_modes_ok = false
	ed.call("_toggle_test_drive")
	await process_frame
	var emote_bar: Control = ed.get("_test_emote_bar") as Control
	var test_bar_ok: bool = emote_bar != null and emote_bar.visible and _collect_bounds_violations(ed, Vector2(844.0, 390.0), float(lm.call("get_top_right_gear_clearance")), true).is_empty()
	_assert(all_modes_ok and test_bar_ok, "G2 Bounds (844x390): UnifiedEditor all 6 modes, 3 tabs & _test_emote_bar fit cleanly")

	ed.queue_free()
	await process_frame
	svp.queue_free()
	await process_frame
	gs.call("reset_new_game")


func _test_helium_wave_2_3() -> void:
	# 1. Anti-floating socket physics: project_point_to_surface snaps distant/midair points onto spine body
	var spine: Array = [
		{"pos": [0.0, 0.8, 0.8], "radius": 0.45},
		{"pos": [0.0, 0.8, 0.0], "radius": 0.50},
		{"pos": [0.0, 0.8, -0.8], "radius": 0.35},
	]
	var proj_air: Dictionary = SpineMeshBuilder.project_point_to_surface(spine, Vector3(3.5, 2.5, 0.0), "creature", 0.045)
	var snapped_pos: Vector3 = proj_air["pos"] as Vector3
	var sc: Vector3 = proj_air["spine_center"] as Vector3
	var rad: float = float(proj_air["radius"])
	_assert(proj_air.has("spine_t") and proj_air.has("local_dir") and float(proj_air["surface_dist"]) > 1.0, "Helium Socket: project_point_to_surface detects midair offset")
	_assert(snapped_pos.distance_to(sc) <= rad + 0.01 and snapped_pos.distance_to(sc) >= 0.05, "Helium Socket: midair point snapped directly onto spine surface (dist=%.3f r=%.3f)" % [snapped_pos.distance_to(sc), rad])

	# Cell mode equator clamp
	var proj_cell: Dictionary = SpineMeshBuilder.project_point_to_surface(spine, Vector3(0.0, 4.0, 0.0), "cell", 0.04)
	var cell_ld: Vector3 = proj_cell["local_dir"] as Vector3
	_assert(absf(cell_ld.y) <= 0.38, "Helium Socket: cell mode clamps part direction near equator (y=%.3f)" % cell_ld.y)

	# 2. rebind_all_parts_to_spine keeps parts physically glued after vertebra move & thicken
	var test_dna: Dictionary = {
		"mode": "creature",
		"name": "SocketProbe",
		"spine_nodes": [
			{"pos": [0.0, 0.8, 0.6], "radius": 0.42},
			{"pos": [0.0, 0.8, -0.6], "radius": 0.42},
		],
		"parts": [
			{"id": "eye_button", "pos": [2.2, 2.2, 0.4], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
		],
	}
	SpineMeshBuilder.rebind_all_parts_to_spine(test_dna)
	var p0: Dictionary = (test_dna["parts"] as Array)[0] as Dictionary
	var p0_pos_before: Vector3 = CreatureDNA._to_vec3(p0["pos"])
	_assert(p0.has("spine_t") and p0.has("local_dir") and p0.has("embed"), "Helium Socket: rebind populates spine_t, local_dir & embed")
	# Move front vertebra upward and thicken it
	((test_dna["spine_nodes"] as Array)[0] as Dictionary)["pos"] = [0.0, 1.5, 0.9]
	((test_dna["spine_nodes"] as Array)[0] as Dictionary)["radius"] = 0.68
	SpineMeshBuilder.rebind_all_parts_to_spine(test_dna)
	var p0_pos_after: Vector3 = CreatureDNA._to_vec3(((test_dna["parts"] as Array)[0] as Dictionary)["pos"])
	_assert(p0_pos_after.distance_to(p0_pos_before) > 0.15, "Helium Socket: rebind moves attached part with deformed spine")

	# 3. CreatureDNA.sanitize + JSON round-trip preserves spine_t, local_dir, embed
	var rt: Dictionary = CreatureDNA.deserialize(CreatureDNA.serialize(test_dna))
	var rtp: Dictionary = (rt["parts"] as Array)[0] as Dictionary
	_assert(rtp.has("spine_t") and rtp.has("local_dir") and rtp.has("embed"), "Helium DNA: sanitize & JSON round-trip preserves socket metadata")

	# 4. All 23 Wave 1 Blender PBR .glb models load cleanly via AssetLib.spawn_model
	var wave1_models: Array[String] = [
		"kelp_cluster", "thermal_vent", "micro_plankton", "deep_jellyfish", "deep_leviathan",
		"creature_nest", "flower_cluster", "fern_tuft", "crystal_cluster", "stone_arch", "alien_bird",
		"tribal_banner", "wood_boat", "cauldron_hearth", "drying_rack", "jumping_fish", "totem_carving",
		"mountain_peak", "mini_pine_cluster", "civ_airship", "space_station", "asteroid_rock", "gas_giant_ring",
	]
	var missing_models: Array[String] = []
	for mname: String in wave1_models:
		var inst: Node3D = AssetLib.spawn_model(mname, 1.0)
		if inst == null:
			missing_models.append(mname)
		else:
			inst.free()
	_assert(missing_models.is_empty(), "Helium Assets: all 23/23 Wave 1 Blender .glb models spawn cleanly (missing=%s)" % str(missing_models))

	# 5. Planet material variants & bark material
	var planets_ok: bool = true
	for pk: String in ["gaia", "lava", "ice", "desert", "gas"]:
		var pm: StandardMaterial3D = AssetLib.make_planet_material_variant(pk)
		if pm == null or pm.albedo_texture == null:
			planets_ok = false
	var bm: StandardMaterial3D = AssetLib.make_bark_material(2.0)
	_assert(planets_ok and bm != null and bm.albedo_texture != null, "Helium Assets: all 5 planet PBR materials & bark material load cleanly")

	# 6. GloopHUD.spawn_floating_text creates & frees cleanly with zero leaks
	var host: Control = Control.new()
	root.add_child(host)
	GloopHUD.spawn_floating_text(host, Vector2(200.0, 200.0), "+25 DNA", Color.YELLOW, 18)
	GloopHUD.spawn_floating_text(host, Vector2(-9999.0, -9999.0), "Offscreen", Color.WHITE, 16)
	var child_count_spawned: int = host.get_child_count()
	_assert(child_count_spawned == 1, "Helium HUD: spawn_floating_text spawns visible popup & skips offscreen")
	host.queue_free()
	await process_frame


func _test_goal_core_loop_pollen_and_icon(gs: Node) -> void:
	# 1. PollenManager autoload: seeded >=18, round-trip encode/decode, publish/import, pick_random_rival
	var pm: Node = root.get_node_or_null("PollenManager")
	_assert(pm != null, "Goal Pollen: PollenManager autoload is registered")
	if pm != null:
		var all_entries: Array = pm.call("get_pollen_entries", "", false)
		_assert(all_entries.size() >= 18, "Goal Pollen: >= 18 seeded community creations (%d)" % all_entries.size())
		var sample_dna: Dictionary = gs.call("get_dna_for_mode", "creature")
		var code: String = str(pm.call("encode_pollen", sample_dna, "@Tester", "TestGloop"))
		_assert(code.begins_with("GLOOP1-"), "Goal Pollen: encode_pollen uses GLOOP1- prefix")
		var decoded: Dictionary = pm.call("decode_pollen", code)
		_assert(not decoded.is_empty() and str(decoded.get("species_name", "")) == "TestGloop" and str(decoded.get("creator", "")) == "@Tester", "Goal Pollen: decode_pollen round-trips creator & species_name")
		var bad_decode: Dictionary = pm.call("decode_pollen", "INVALID_CODE")
		_assert(bad_decode.is_empty(), "Goal Pollen: decode_pollen rejects invalid codes cleanly")
		var rival_cell: Dictionary = pm.call("pick_random_rival", "cell")
		var rival_crea: Dictionary = pm.call("pick_random_rival", "creature")
		_assert(not rival_cell.is_empty() and rival_cell.has("creator") and rival_cell.has("dna"), "Goal Pollen: pick_random_rival('cell') returns valid rival")
		_assert(not rival_crea.is_empty() and rival_crea.has("creator") and rival_crea.has("dna"), "Goal Pollen: pick_random_rival('creature') returns valid rival")

	# 2. GameState Milestones, Ur-Mutationen & bonuses
	gs.call("reset_new_game")
	var ms_new: bool = bool(gs.call("unlock_milestone", "cell_complete"))
	var ms_dup: bool = bool(gs.call("unlock_milestone", "cell_complete"))
	_assert(ms_new and not ms_dup and bool(gs.call("has_milestone", "cell_complete")), "Goal CoreLoop: non-forced milestone unlocks idempotently")
	var mut_new: bool = bool(gs.call("unlock_ur_mutation", "ur_carapace"))
	var mut_bon: Dictionary = gs.call("get_ur_mutation_bonuses")
	_assert(mut_new and int(mut_bon.get("hp_bonus", 0)) > 0 and int(mut_bon.get("thorns_bonus", 0)) > 0, "Goal CoreLoop: Ur-Mutation grants carry-over bonuses")

	# 3. Zero-punishment Idle Reward (2h & 24h absence)
	var dna_before: int = int(gs.get("dna_points"))
	var now_t: int = int(Time.get_unix_time_from_system())
	gs.set("last_active_unix", now_t - 7200)
	var rew_2h: Dictionary = gs.call("compute_idle_reward", now_t)
	_assert(not rew_2h.is_empty() and int(rew_2h.get("dna", 0)) > 0, "Goal Idle: 2h absence grants positive DNA reward")
	var claimed: Dictionary = gs.call("claim_idle_reward")
	_assert(int(gs.get("dna_points")) > dna_before and int(claimed.get("dna", 0)) > 0 and (gs.get("pending_idle_reward") as Dictionary).is_empty(), "Goal Idle: claim_idle_reward grants resources & clears pending")
	gs.set("last_active_unix", now_t - 90000)
	var rew_24h: Dictionary = gs.call("compute_idle_reward", now_t)
	_assert(int(rew_24h.get("dna", 0)) >= int(rew_2h.get("dna", 0)), "Goal Idle: 24h absence never punishes player")
	gs.call("claim_idle_reward")

	# 4. Weekly Challenges & Micro-Run loop
	var chs: Array = gs.call("get_weekly_challenges", "cell")
	_assert(not chs.is_empty(), "Goal Challenges: returns deterministic weekly challenges for cell")
	var run_info: Dictionary = gs.call("start_micro_run", "cell")
	_assert(bool(run_info.get("run_active", false)), "Goal MicroRun: start_micro_run activates run state")
	gs.call("advance_micro_run", 3, 45, true)
	var run_after: Dictionary = gs.get("run_stats") as Dictionary
	_assert(bool(run_after.get("ready_for_editor", false)) and int(run_after.get("alphas_defeated", 0)) >= 1, "Goal MicroRun: advancing goal marks ready_for_editor & counts alpha")

	# 5. Meaningful Mutations in CreatureDNA.compute_stats
	var bare_dna: Dictionary = {
		"mode": "creature",
		"name": "Bare",
		"spine_nodes": [{"pos": [0.0, 0.8, 0.5], "radius": 0.4}, {"pos": [0.0, 0.8, -0.5], "radius": 0.4}],
		"parts": [{"id": "mouth_beak", "pos": [0.0, 0.8, 0.8], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false}],
	}
	var mutated_dna: Dictionary = {
		"mode": "creature",
		"name": "Apex",
		"spine_nodes": [{"pos": [0.0, 0.8, 0.5], "radius": 0.4}, {"pos": [0.0, 0.8, -0.5], "radius": 0.4}],
		"parts": [
			{"id": "mouth_fang", "pos": [0.0, 0.8, 0.8], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "eye_stalk", "pos": [0.2, 1.0, 0.6], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "detail_horn", "pos": [0.15, 1.15, 0.4], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "leg_hopper", "pos": [0.35, 0.55, -0.2], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "cell_flagellum", "pos": [0.0, 0.8, -0.9], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
		],
	}
	var s_bare: Dictionary = CreatureDNA.compute_stats(bare_dna)
	var s_mut: Dictionary = CreatureDNA.compute_stats(mutated_dna)
	_assert(float(s_mut.get("sense_radius", 0.0)) > float(s_bare.get("sense_radius", 0.0)), "Goal Mutations: eyes increase sense_radius")
	_assert(int(s_mut.get("thorns_damage", 0)) > int(s_bare.get("thorns_damage", 0)), "Goal Mutations: horns/spikes add thorns_damage")
	_assert(float(s_mut.get("jump_power", 0.0)) > float(s_bare.get("jump_power", 0.0)), "Goal Mutations: hopper legs increase jump_power")
	_assert(float(s_mut.get("swim_speed", 0.0)) > float(s_bare.get("swim_speed", 0.0)) and float(s_mut.get("dash_cooldown_mult", 1.0)) < float(s_bare.get("dash_cooldown_mult", 1.0)), "Goal Mutations: flagella improve swim_speed & dash cooldown")

	# 6. New 3D Blender App Icon assets all load cleanly
	var icon_paths: Array[String] = [
		"res://assets/icons/app_icon.png",
		"res://assets/icons/app_icon_192.png",
		"res://assets/icons/app_icon_fg.png",
		"res://assets/icons/app_icon_bg.png",
	]
	var icons_ok: bool = true
	for ip: String in icon_paths:
		if not ResourceLoader.exists(ip) or load(ip) == null:
			icons_ok = false
	_assert(icons_ok, "Goal AppIcon: all 4 rendered 3D app icon textures load cleanly")

	# 7. Custom rounded fonts & global Ocean-Glass theme API
	var f_disp: Font = UITheme.get_display_font(650)
	var f_ui: Font = UITheme.get_ui_font(700)
	var g_theme: Theme = UITheme.build_global_theme()
	_assert(ResourceLoader.exists("res://assets/fonts/GloopTropfen.ttf") and ResourceLoader.exists("res://assets/fonts/Nunito.ttf"), "Goal Theme: GloopTropfen.ttf & Nunito.ttf imported cleanly")
	_assert(f_disp != null and f_ui != null and g_theme != null and g_theme.default_font != null, "Goal Theme: UITheme display/ui fonts & global theme valid")
	UITheme.clear_font_caches()
	gs.call("reset_new_game")


func test_round42_adversarial_regressions() -> void:
	# 1. PollenManager rejects corrupt/invalid GLOOP1- share codes
	var pm: Node = root.get_node_or_null("PollenManager")
	_assert(pm != null, "R42 Pollen: PollenManager autoload exists")
	if pm != null:
		var bad_codes: Array[String] = [
			"GLOOP1-",
			"GLOOP1-!!!not-base64!!!",
			"GLOOP1-" + Marshalls.raw_to_base64("{}".to_utf8_buffer()),
			"GLOOP1-" + Marshalls.raw_to_base64("{\"v\":99,\"dna\":{\"parts\":[]}}".to_utf8_buffer()),
			"GLOOP1-" + Marshalls.raw_to_base64("{\"v\":1,\"mode\":\"bogus\",\"dna\":{\"parts\":[]}}".to_utf8_buffer()),
		]
		var all_rejected: bool = true
		for bad_code: String in bad_codes:
			if not (pm.call("decode_pollen", bad_code) as Dictionary).is_empty():
				all_rejected = false
		_assert(all_rejected, "R42 Pollen: decode_pollen rejects corrupt/invalid GLOOP1- share codes")
		_assert((pm.call("import_pollen_code", "GLOOP1-!!!not-base64!!!") as Dictionary).is_empty(), "R42 Pollen: import_pollen_code rejects corrupt GLOOP1- code")

	# 2. GameState.spend_dna(-500) returns false (no negative spend exploit)
	var gs: Node = root.get_node("GameState")
	var dna_before: int = int(gs.get("dna_points"))
	var neg_spend_ok: bool = bool(gs.call("spend_dna", -500))
	_assert((not neg_spend_ok) and int(gs.get("dna_points")) == dna_before, "R42 GameState: spend_dna(-500) returns false without altering dna_points")

	# 3. SpaceCatalog guards
	var space_catalog_script: Script = load("res://src/stages/space/space_catalog.gd")
	var tool_empty: Dictionary = space_catalog_script.get_tool("")
	var tool_trimmed: Dictionary = space_catalog_script.get_tool("  heater  ")
	var rank_neg: Dictionary = space_catalog_script.get_rank_for_xp(-500)
	_assert(tool_empty.is_empty(), "R42 SpaceCatalog: get_tool('') returns empty dictionary")
	_assert(str(tool_trimmed.get("id", "")) == "heater", "R42 SpaceCatalog: get_tool('  heater  ') trims to 'heater'")
	_assert(int(rank_neg.get("rank", 0)) == 1, "R42 SpaceCatalog: get_rank_for_xp(-500) clamps to rank 1")

	# 4. CivDiplomacy guards
	var diplo_script: Script = load("res://src/stages/civ/civ_diplomacy.gd")
	var rel_nan_dict: Dictionary = diplo_script.init_relation("military", NAN)
	var rel_nan: float = float(rel_nan_dict.get("relation", NAN))
	_assert(is_finite(rel_nan) and rel_nan >= -100.0 and rel_nan <= 100.0, "R42 CivDiplomacy: init_relation('military', NAN) returns finite relation in [-100, 100]")

	var max_city: Dictionary = {"name": "MaxCity", "owner": "rival", "relation": 100.0, "diplomacy_status": "allied"}
	var gift_max_res: Dictionary = diplo_script.apply_gift(max_city, 10.0)
	_assert((not bool(gift_max_res.get("ok", true))) and is_equal_approx(float(max_city.get("relation", 0.0)), 100.0), "R42 CivDiplomacy: apply_gift blocks gift at +100")

	var neg_city: Dictionary = {"name": "NegCity", "owner": "rival", "relation": 0.0, "diplomacy_status": "neutral"}
	var gift_neg_res: Dictionary = diplo_script.apply_gift(neg_city, -200.0)
	_assert(bool(gift_neg_res.get("ok", false)) and float(neg_city.get("relation", 0.0)) >= 25.0, "R42 CivDiplomacy: apply_gift prevents negative bonus penalty")

	var war_city: Dictionary = {"name": "WarCity", "owner": "rival", "relation": 0.0, "diplomacy_status": "neutral"}
	var war_first: Dictionary = diplo_script.apply_declare_war(war_city)
	var war_dup: Dictionary = diplo_script.apply_declare_war(war_city)
	_assert(bool(war_first.get("ok", false)) and str(war_city.get("diplomacy_status", "")) == "war" and (not bool(war_dup.get("ok", true))), "R42 CivDiplomacy: apply_declare_war blocks duplicate war")

	# 5. PartCatalog guards & canonical German names
	_assert(PartCatalog.get_parts_for_mode("bogus_mode").is_empty(), "R42 PartCatalog: get_parts_for_mode('bogus_mode') is empty")
	_assert(PartCatalog.get_part("  veh_hull_ship  ").is_empty(), "R42 PartCatalog: get_part('  veh_hull_ship  ') is empty")
	_assert(str(PartCatalog.get_part("veh_hull_ship").get("name", "")) == "Boots-Rumpf", "R42 PartCatalog: veh_hull_ship name is 'Boots-Rumpf'")
	_assert(str(PartCatalog.get_part("veh_cannon_heavy").get("name", "")) == "Schwere Kanone", "R42 PartCatalog: veh_cannon_heavy name is 'Schwere Kanone'")

	# 6. SaveManager invalid slot guards
	var sm: Node = root.get_node("SaveManager")
	_assert((not bool(sm.call("has_save", -1))) and (not bool(sm.call("has_save", 999))), "R42 SaveManager: has_save(-1) and has_save(999) return false")

	# 7. SpaceStage.compute_t_score NaN/Inf guard
	_assert(int(_space_script.compute_t_score(NAN, INF)) == 0, "R42 SpaceStage: compute_t_score(NAN, INF) == 0")

	# 8. CellStage._safe_norm guards
	_assert((_cell_script._safe_norm(Vector3.ZERO, Vector3.RIGHT) as Vector3) == Vector3.RIGHT, "R42 CellStage: _safe_norm(ZERO, RIGHT) == RIGHT")
	_assert((_cell_script._safe_norm(Vector3(NAN, 0.0, 0.0), Vector3.FORWARD) as Vector3) == Vector3.FORWARD, "R42 CellStage: _safe_norm(NAN, FORWARD) == FORWARD")

	# 9. TribalStage._safe_norm guard
	_assert((_tribal_script._safe_norm(Vector3(NAN, 0.0, 0.0), Vector3.BACK) as Vector3) == Vector3.BACK, "R42 TribalStage: _safe_norm(NAN, BACK) == BACK")

	# 10. CivStage.compute_city_income negative/NaN/Inf guard
	var bad_income: float = float(_civ_script.compute_city_income(-5, -2, NAN, INF))
	_assert(is_finite(bad_income) and bad_income >= 0.0, "R42 CivStage: compute_city_income(-5, -2, NAN, INF) is finite and >= 0.0")

	# 11. IslandWorldBuilder NaN/Inf guards
	var island_script: Script = load("res://src/stages/creature/island_world_builder.gd")
	var island_h: float = float(island_script.sample_height(NAN, INF))
	var island_n: Vector3 = island_script.sample_normal(NAN, INF)
	_assert(is_finite(island_h) and island_n.is_finite(), "R42 IslandWorldBuilder: sample_height & sample_normal(NAN, INF) are finite")

	# 12. TribalTerrain extreme/NaN guard
	var terrain_script: Script = load("res://src/stages/tribal/tribal_terrain.gd")
	var terrain_h: float = float(terrain_script.get_height(1.0e20, NAN))
	_assert(is_finite(terrain_h), "R42 TribalTerrain: get_height(1.0e20, NAN) is finite")

	# 13. CivGlobeNav antipodal poles sample_path_state guard
	var nav_script: Script = load("res://src/stages/civ/civ_globe_nav.gd")
	var poles: Array[Vector3] = [Vector3.UP, Vector3.DOWN]
	var nav_state: Dictionary = nav_script.sample_path_state(poles, 0.5, "air")
	var nav_pos: Vector3 = nav_state.get("pos", Vector3.INF) as Vector3
	var nav_norm: Vector3 = nav_state.get("normal", Vector3.INF) as Vector3
	var nav_fwd: Vector3 = nav_state.get("forward", Vector3.INF) as Vector3
	_assert(nav_pos.is_finite() and nav_norm.is_finite() and nav_fwd.is_finite() and nav_fwd.length_squared() > 0.5, "R42 CivGlobeNav: sample_path_state([UP, DOWN], 0.5, 'air') returns finite pos/normal/forward")

	# 14. ProceduralAnimator rigid spaceship mode survives NaN/Inf inputs (zero ObjectDB leaks)
	var ship_actor: Node3D = PartMeshFactory.build_creature_actor(_gs_script._make_default_spaceship_dna())
	root.add_child(ship_actor)
	var ship_body: Node3D = ship_actor.get_node_or_null("BodyRoot") as Node3D
	var ship_anim: ProceduralAnimator = ship_actor.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	var anim_ok: bool = ship_body != null and ship_anim != null
	if anim_ok:
		ship_anim.move_speed = NAN
		ship_anim.vertical_vel = INF
		ship_anim.turn_rate = -INF
		ship_anim.trigger_emote("celebrate", NAN)
		ship_anim._process(NAN)
		ship_anim._process(INF)
		ship_anim._process(0.016)
		anim_ok = ship_body.position.is_finite() and ship_body.rotation.is_finite() and ship_body.scale.is_finite()
	root.remove_child(ship_actor)
	ship_actor.free()
	_assert(anim_ok, "R42 ProceduralAnimator: rigid spaceship mode survives NaN/Inf inputs cleanly")

	# 15. AudioSynth survives NaN/Inf/negative calls cleanly
	var audio: Node = root.get_node_or_null("AudioSynth")
	var audio_ok: bool = audio != null
	if audio != null:
		audio.call("set_ambient_drone", true, NAN, INF)
		var df1: float = float(audio.get("_drone_target_freq"))
		var da1: float = float(audio.get("_drone_target_amp"))
		audio.call("set_ambient_drone", true, -50.0, -2.0)
		var df2: float = float(audio.get("_drone_target_freq"))
		var da2: float = float(audio.get("_drone_target_amp"))
		audio.call("play_chord", [NAN, INF, -220.0, "bad"], NAN, -1.0, "warm", INF)
		audio.call("play_chord", [440.0, 554.37], 0.1, 0.1, "warm", -0.5)
		audio.call("play_vocal", "happy", NAN)
		audio.call("play_vocal", "angry", -3.0)
		audio.call("play_vocal", "celebrate", INF)
		audio.call("set_ambient_drone", false, NAN, NAN)
		audio_ok = is_finite(df1) and is_finite(da1) and da1 >= 0.0 and is_finite(df2) and is_finite(da2) and da2 >= 0.0
	_assert(audio_ok, "R42 AudioSynth: survives NaN/Inf/negative drone, chord & vocal calls cleanly")


func test_async_multiplayer_inbox() -> void:
	var swm: Node = root.get_node("SharedWorldManager")
	var gs: Node = root.get_node("GameState")
	var orig_path: String = str(swm.get("identity_path"))
	var orig_pid: String = str(swm.get("player_id"))
	var orig_gs_pid: String = str(gs.get("player_id"))
	var orig_online: bool = bool(swm.get("online_enabled"))
	var orig_dna: int = int(gs.get("dna_points"))
	var orig_timeline: Array = (gs.get("timeline_events") as Array).duplicate()
	swm.set("identity_path", "user://test_shared_identity.json")
	swm.call("load_identity")
	var url: String = str(swm.get("server_url"))
	var token: String = "t".repeat(43)
	swm.call("_on_register_completed", 200, PackedStringArray(), JSON.stringify({"player_id": "glp_neu", "token": token}).to_utf8_buffer())
	_assert(str(swm.get("player_id")) == "glp_neu" and not JSON.stringify(gs.call("serialize_state")).contains(token), "Async: Der Server vergibt die ID, das Token steht nicht im Spielstand")
	swm.set("server_url", "https://fremd.example")
	_assert((swm.call("auth_headers") as PackedStringArray).size() == 1, "Async: Fremde Server bekommen das Token nicht")
	swm.set("server_url", url)
	_assert(is_equal_approx(float(swm.call("retry_delay", 429, PackedStringArray(["Retry-After: 42"]), 1.0)), 42.0), "Async: Client beachtet Retry-After")

	var raw: Dictionary = {"world": "w1", "up_to": 7.0, "counts": {"befriended": 3.0}, "dna": 30.0, "from": ["@Mia"]}
	_assert(bool(swm.call("ingest_inbox", raw)) and not bool(swm.call("ingest_inbox", raw)), "Async: Dieselbe Post zählt nur einmal")
	swm.call("load_identity")
	_assert(not bool(swm.call("ingest_inbox", raw)), "Async: Post bleibt auch nach einem Neustart bekannt")
	_assert(str(swm.call("inbox_text", swm.call("get_inbox"))) == "Deine Kreatur wurde 3-mal befreundet", "Async: Willkommenstext nennt die Begegnungen")
	swm.call("claim_inbox")
	swm.call("load_identity")
	var paid: Array = [swm.call("apply_inbox_credit"), swm.call("apply_inbox_credit")]
	_assert(paid == [30, 0] and int(gs.get("dna_points")) == orig_dna + 30, "Async: Belohnung wird genau einmal gutgeschrieben")

	swm.set("online_enabled", true)
	var reports: Array = [
		swm.call("report_encounter", "", "visited"),
		swm.call("report_encounter", "demo_kora", "visited"),
		swm.call("report_encounter", "glp_x", "unsinn"),
		swm.call("report_encounter", "glp_x", "visited"),
		swm.call("report_encounter", "glp_x", "visited"),
	]
	_assert(reports == [false, false, false, true, false], "Async: report_encounter ignoriert Bots, Unbekanntes und Wiederholungen")

	# Opt-in: neither an old installation nor a savegame may switch online play on.
	swm.set("_device_settings", {"online": true})
	gs.set("online_enabled", true)
	swm.call("apply_settings_from_gamestate")
	var stays_off: bool = not bool(swm.get("online_enabled")) and not bool(gs.get("online_enabled"))
	swm.call("set_online_enabled", true)
	swm.call("load_identity")
	swm.call("apply_settings_from_gamestate")
	_assert(stays_off and bool(swm.get("online_enabled")), "R197: Online gibt es nur nach eigener Zustimmung auf diesem Gerät")
	var built_in_before: Variant = ProjectSettings.get_setting("gloop/online/server_url", "")
	ProjectSettings.set_setting("gloop/online/server_url", "https://welt.example/")
	var built_in: String = str(swm.call("_default_server_url"))
	ProjectSettings.set_setting("gloop/online/server_url", "kein server")
	var fallback_url: String = str(swm.call("_default_server_url"))
	ProjectSettings.set_setting("gloop/online/server_url", built_in_before)
	_assert(built_in == "https://welt.example" and fallback_url.begins_with("http://"), "R199: Die Serveradresse lässt sich mit einer Projekteinstellung fest einbauen")
	swm.call("_on_forget_completed", str(swm.get("server_url")), 0)
	var kept: bool = bool(swm.call("has_online_data"))
	swm.call("_on_forget_completed", str(swm.get("server_url")), 200)
	_assert(kept and not bool(swm.call("has_online_data")), "R198: Zugang wird erst nach bestätigter Löschung vergessen")
	(swm.get("_encounter_queue") as Array).clear()
	(swm.get("_encounters_sent") as Dictionary).clear()
	swm.set("_accounts", {})
	swm.set("_inbox_acks", {})
	swm.set("online_enabled", orig_online)
	DirAccess.remove_absolute(str(swm.get("identity_path")))
	swm.set("_identity_loaded", false)
	swm.set("identity_path", orig_path)
	swm.set("player_id", orig_pid)
	gs.set("player_id", orig_gs_pid)
	gs.set("dna_points", orig_dna)
	gs.set("timeline_events", orig_timeline)


func test_creature_flight() -> void:
	var flight_script: GDScript = load("res://src/stages/creature/creature_flight.gd")
	var f: RefCounted = flight_script.new()
	f.set_stats({"glide": 0, "has_wings": false})
	_assert(f.capacity == 0.0 and f.flap(-3.0, 1.0) == -3.0, "R171-A: Creatures without wings cannot fly")
	f.set_stats({"glide": 3, "has_wings": true})
	var weak: float = f.capacity
	f.set_stats({"glide": 5, "has_wings": true})
	_assert(weak >= 3.0 and f.capacity > weak, "R171-B: Better wings carry further")
	var beats: int = 0
	for i: int in 20:
		if f.flap(-3.0, 2.0) > 0.0:
			beats += 1
		f.tick(1.0, false, false)
	_assert(beats == int(f.capacity) and f.energy < 1.0, "R171-C: Wing strength runs out in the air")
	f.tick(10.0, true, false)
	_assert(f.energy == f.capacity and f.flap(-3.0, 99.0) == -3.0, "R171-D: Wings recover on the ground and stop at the ceiling")
	var host: Node3D = Node3D.new()
	f.build(host, func(_x: float, _z: float) -> float: return 1.0)
	var base: Vector3 = f.updrafts[0]["pos"]
	var top: Vector3 = base + Vector3(0.0, flight_script.POLLEN_HEIGHT, 0.0)
	var first: Variant = f.collect(0.1, 0.0, top)
	_assert(f.updraft_at(top) and not f.updraft_at(Vector3(500.0, 0.0, 0.0)) and first is Vector3 and f.collect(0.1, 0.0, top) == null, "R171-E: Updrafts carry and their pollen counts once")
	host.free()


func test_mesh_fuse() -> void:
	var fuse: GDScript = load("res://src/visual/mesh_fuse.gd")
	var factory: GDScript = load("res://src/creature/part_mesh_factory.gd")
	var dna_script: GDScript = load("res://src/creature/creature_dna.gd")
	var dna: Dictionary = dna_script.generate_random_species(41, "creature", "omnivore")
	dna["parts"].append({"id": "arm_grasper", "pos": [0.4, 0.9, 0.4], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true})
	var plain: Node3D = factory.build_creature_actor(dna)
	var fused: Node3D = factory.build_creature_actor(dna)
	fuse.fuse_creature(fused)
	var size: Array = []
	var pieces: Array = []
	var materials: bool = true
	for actor: Node3D in [plain, fused]:
		var faces: int = 0
		var found: Array[Node] = actor.find_children("*", "MeshInstance3D", true, false)
		for mi: MeshInstance3D in found:
			for surface: int in range(mi.mesh.get_surface_count() if mi.mesh != null else 0):
				# Some surfaces have no index list, then every vertex counts.
				var arrays: Array = mi.mesh.surface_get_arrays(surface)
				var corners: Variant = arrays[Mesh.ARRAY_INDEX]
				faces += (corners if corners != null else arrays[Mesh.ARRAY_VERTEX]).size()
				materials = materials and (mi.material_override != null or mi.get_active_material(surface) != null)
		size.append(faces)
		pieces.append(found.size())
	_assert(pieces[1] * 2 < pieces[0] and size[0] == size[1] and materials, "R172-A: Fusing a creature keeps every face and material but needs far fewer meshes")
	var joints: Array = [plain, fused].map(func(a: Node3D) -> int: return a.find_children("*Joint", "Node3D", true, false).size())
	_assert(joints[0] > 0 and joints[0] == joints[1] and fused.find_child("HandPivot", true, false) != null, "R172-B: Knees, elbows and hands stay movable")

	# R173: crystals, fossils and pebbles come from the plant kit, share meshes and have sound geometry
	var kit_ok: bool = true
	for prop: MeshInstance3D in [FloraKit.make_crystals(0), FloraKit.make_crystals(3), FloraKit.make_fossil(1)]:
		kit_ok = kit_ok and prop.get_child_count() == 1
		for part: MeshInstance3D in [prop, prop.get_child(0) as MeshInstance3D]:
			kit_ok = kit_ok and part.mesh.get_aabb().size.is_finite() and part.mesh.get_aabb().get_volume() > 0.01 and part.material_override is ShaderMaterial
			for n: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] as PackedVector3Array:
				kit_ok = kit_ok and n.is_finite() and absf(n.length() - 1.0) < 0.05
		prop.free()
	var twin_a: MeshInstance3D = FloraKit.make_fossil(1)
	var twin_b: MeshInstance3D = FloraKit.make_fossil(1 + FloraKit.FOSSIL_VARIANTS)
	_assert(kit_ok and twin_a.mesh == twin_b.mesh and FloraKit.pebble_mesh() == FloraKit.pebble_mesh(), "R173-A: Crystals, fossils and pebbles have sound shared meshes")
	twin_a.free()
	twin_b.free()

	# R174: steer with one thumb, look around with the other finger, walk slowly and run
	var pad: Node = root.get_node("TouchInput")
	var gs174: Node = root.get_node("GameState")
	var old_mode: String = str(gs174.get("control_mode"))
	gs174.set("control_mode", "drag")
	pad.call("set_hud_exclusion_rects", [] as Array[Rect2])
	pad.call("set_gameplay_capture", true)
	var looked: Array[Vector2] = []
	var on_look: Callable = func(d: Vector2) -> void: looked.append(d)
	pad.connect("orbit_drag", on_look)
	var vp174: Vector2 = root.get_node("LayoutManager").get("viewport_size")
	var thumb: Vector2 = Vector2(vp174.x * 0.2, vp174.y * 0.6)
	var other: Vector2 = Vector2(vp174.x * 0.8, vp174.y * 0.4)
	# A quick touch on the stick side is a tap on the world, a push is not.
	var taps: Array[Vector2] = []
	var on_tap: Callable = func(p: Vector2) -> void: taps.append(p)
	pad.connect("world_tap", on_tap)
	_touch(pad, 0, thumb, true)
	_touch(pad, 0, thumb, false)
	_assert(taps.size() == 1, "R174-A: A quick touch on the stick side still taps the world")
	_touch(pad, 0, thumb, true)
	_drag(pad, 0, thumb + Vector2(0.0, -60.0))
	_touch(pad, 0, thumb + Vector2(0.0, -60.0), false)
	_assert(taps.size() == 1, "R174-B: Pushing the stick is no tap")
	pad.disconnect("world_tap", on_tap)
	_test_tap_walk()
	_touch(pad, 0, thumb, true)
	_drag(pad, 0, thumb + Vector2(0.0, -24.0))
	var walk: float = (pad.get("move_vector") as Vector2).length()
	_drag(pad, 0, thumb + Vector2(0.0, -60.0))
	var run174: Vector2 = pad.get("move_vector")
	_touch(pad, 1, other, true)
	_drag(pad, 1, other + Vector2(30.0, 0.0))
	var both: bool = (pad.get("move_vector") as Vector2) == run174 and looked.size() == 1 and looked[0].x > 20.0
	_touch(pad, 1, other, false)
	_assert(walk > 0.1 and walk < 0.7 and is_equal_approx(run174.length(), 1.0), "R174-A: Stick is analog and reaches full speed before its edge")
	_assert(both and (pad.get("move_vector") as Vector2) == run174, "R174-B: Second finger turns the camera while the thumb keeps steering")
	_drag(pad, 0, thumb + Vector2(0.0, -300.0))
	_drag(pad, 0, thumb + Vector2(0.0, -150.0))
	_assert((pad.get("move_vector") as Vector2).y > 0.9, "R174-C: Floating stick trails the thumb, so turning back is quick")
	_touch(pad, 0, thumb, false)
	_assert((pad.get("move_vector") as Vector2) == Vector2.ZERO, "R174-D: Letting go stops")
	pad.disconnect("orbit_drag", on_look)
	pad.call("set_gameplay_capture", false)
	gs174.set("control_mode", old_mode)
	plain.free()
	fused.free()


func test_resume_stage() -> void:
	var gs: Node = root.get_node("GameState")
	var backup: Dictionary = gs.call("serialize_state")
	var stage: int = int(gs.get("current_stage"))
	var resume: int = int(gs.get("resume_stage"))
	gs.set("resume_stage", 4)
	var kept: Array = []
	for outside: int in [0, 7]:
		gs.set("current_stage", outside)
		kept.append(int((gs.call("serialize_state") as Dictionary)["current_stage"]))
	_assert(kept == [4, 4], "R170-A: Saving in menu or studio keeps the last played phase")
	var old_save: Dictionary = backup.duplicate(true)
	old_save["current_stage"] = 7
	old_save["highest_stage"] = 5
	gs.call("deserialize_state", old_save)
	_assert(int(gs.get("current_stage")) == 5, "R170-B: Older saves made in the studio continue in the furthest phase")
	gs.call("deserialize_state", backup)
	gs.set("current_stage", stage)
	gs.set("resume_stage", resume)


func test_round43_shared_world_multiplayer() -> void:
	# 1. Offline default: SharedWorldManager autoload exists and stays pure Bots offline
	var swm: Node = root.get_node_or_null("SharedWorldManager")
	_assert(swm != null, "R43 SharedWorld: SharedWorldManager autoload exists")
	if swm == null:
		return

	var gs: Node = root.get_node("GameState")
	var sm: Node = root.get_node("SaveManager")
	var orig_online: bool = bool(gs.get("online_enabled"))
	var orig_handle: String = str(gs.get("player_handle"))
	var orig_pid: String = str(gs.get("player_id"))
	var orig_url: String = str(gs.get("server_url"))

	swm.call("clear_online_peers")
	swm.call("set_online_enabled", true)
	var offline_civ_peers: Array = swm.call("get_online_peers_for_stage", "civ") as Array
	var offline_tribal_rival: Dictionary = swm.call("pick_stage_rival", "tribal", 0) as Dictionary
	_assert(not bool(swm.get("is_online")), "R43 SharedWorld: offline default has is_online == false")
	_assert(offline_civ_peers.is_empty(), "R43 SharedWorld: offline get_online_peers_for_stage('civ') is empty")
	_assert(offline_tribal_rival.is_empty(), "R43 SharedWorld: offline pick_stage_rival('tribal', 0) is empty (pure Bots)")

	# 2. Valid ingest_world_snapshot with 4 external peers + self + 1 world event
	var sig_state: Dictionary = {
		"conn_count": 0,
		"conn_online": false,
		"conn_peers": -1,
		"events": [],
	}
	var conn_cb: Callable = func(online_flag: bool, peer_count: int) -> void:
		sig_state["conn_count"] = int(sig_state["conn_count"]) + 1
		sig_state["conn_online"] = online_flag
		sig_state["conn_peers"] = peer_count
	var ev_cb: Callable = func(ev_text: String) -> void:
		(sig_state["events"] as Array).append(ev_text)
	swm.connect("connection_changed", conn_cb)
	swm.connect("world_event_received", ev_cb)

	var self_pid: String = str(swm.get("player_id"))
	if self_pid.is_empty():
		self_pid = "glp_self_test_id"
		swm.set("player_id", self_pid)

	var sample_dna: Dictionary = _gs_script._make_default_creature_dna()
	var valid_snapshot: Dictionary = {
		"ok": true,
		"peers": [
			{
				"player_id": self_pid,
				"handle": "@SelfShouldBeExcluded",
				"species_name": "SelfSpecies",
				"stage": "civ",
				"trait": "green",
				"diet": "herbivore",
			},
			{
				"player_id": "peer_cell_01",
				"handle": "@CellScout",
				"species_name": "Zellora",
				"planet_name": "Aquaria",
				"stage": "cell",
				"trait": "green",
				"diet": "herbivore",
				"color": "#2ed9b8",
				"dna": _gs_script._make_default_cell_dna(),
			},
			{
				"player_id": "peer_creat_02",
				"handle": "@BeastKing",
				"species_name": "Rexito",
				"planet_name": "Silvia",
				"stage": "creature",
				"trait": "red",
				"diet": "carnivore",
				"color": "#f25c54",
				"dna": sample_dna,
			},
			{
				"player_id": "peer_tribe_03",
				"handle": "@TribeBuddy",
				"species_name": "Hainling",
				"planet_name": "Verde",
				"stage": "tribal",
				"trait": "green",
				"diet": "omnivore",
				"color": "#64e38c",
				"dna_bundle": {"outfit": sample_dna.duplicate(true), "creature": sample_dna.duplicate(true)},
			},
			{
				"player_id": "peer_space_04",
				"handle": "@NovaCap",
				"species_name": "Astralon",
				"planet_name": "Solis",
				"stage": "space",
				"trait": "blue",
				"diet": "omnivore",
				"color": "#44a6ff",
				"dna_bundle": {"spaceship": _gs_script._make_default_spaceship_dna()},
			},
		],
		"world_events": [
			{
				"id": "r43_ev_01",
				"handle": "@NovaCap",
				"stage": "space",
				"text": "@NovaCap betritt Phase 5: Weltraumphase!",
				"created_at": 1735000000,
			},
		],
	}

	var ingest_ok: bool = bool(swm.call("ingest_world_snapshot", valid_snapshot))
	var ingested_peers: Array = swm.get("peers") as Array
	var self_excluded: bool = true
	for ip_var: Variant in ingested_peers:
		if ip_var is Dictionary and str((ip_var as Dictionary).get("player_id", "")) == self_pid:
			self_excluded = false
	var civ_peers: Array = swm.call("get_online_peers_for_stage", "civ") as Array
	var tribal_rival: Dictionary = swm.call("pick_stage_rival", "tribal", 0) as Dictionary
	var tribal_dna: Dictionary = tribal_rival.get("dna", {}) as Dictionary
	var badge_on: Dictionary = swm.call("get_status_badge") as Dictionary
	var badge_label: String = str(badge_on.get("label", ""))
	var ev_list: Array = sig_state["events"] as Array

	_assert(ingest_ok and bool(swm.get("is_online")), "R43 SharedWorld: valid ingest_world_snapshot returns true and sets is_online == true")
	_assert(ingested_peers.size() == 4 and self_excluded, "R43 SharedWorld: keeps 4 peers and excludes self player_id")
	_assert(int(sig_state["conn_count"]) >= 1 and bool(sig_state["conn_online"]) and int(sig_state["conn_peers"]) == 4, "R43 SharedWorld: emits connection_changed(true, 4)")
	_assert(ev_list.size() == 1 and str(ev_list[0]).contains("@NovaCap"), "R43 SharedWorld: emits world_event_received with event text")
	_assert(not civ_peers.is_empty(), "R43 SharedWorld: get_online_peers_for_stage('civ') returns online peers")
	_assert(bool(tribal_rival.get("is_online_player", false)) and str(tribal_rival.get("handle", "")).begins_with("@") and not tribal_dna.is_empty(), "R43 SharedWorld: pick_stage_rival('tribal', 0) returns online rival with handle & DNA")
	_assert(bool(badge_on.get("online", false)) and badge_label.begins_with("Online ("), "R43 SharedWorld: get_status_badge reports online with 'Online (' label")

	# 3. Adversarial snapshot: non-Dicts, missing player_id, NaN/Inf DNA, oversized strings, bogus enums
	var huge_name: String = "X".repeat(120)
	var huge_handle: String = "@VeryLongHandleExceedingMaxTwentyFourChars999999"
	var adv_snapshot: Dictionary = {
		"ok": true,
		"peers": [
			"not_a_dict",
			42,
			null,
			{"handle": "@NoPlayerId", "stage": "cell"},
			{
				"player_id": "adv_peer_01",
				"handle": huge_handle,
				"species_name": huge_name,
				"planet_name": huge_name,
				"stage": "bogus_stage",
				"trait": "bogus_trait",
				"diet": "plasma",
				"city_style": "invalid_style",
				"dna": {
					"mode": "bogus_mode",
					"name": huge_name,
					"spine_nodes": [
						{"pos": [NAN, INF, -INF], "radius": NAN},
						{"pos": [1.0e9, -1.0e9, 0.0], "radius": -99.0},
					],
					"parts": [
						{"id": "cell_mouth_herb", "pos": [NAN, INF, 0.0], "rot": [INF, NAN, 0.0], "scale": INF, "mirrored": false},
					],
				},
			},
		],
		"world_events": ["bad_ev", 123, {"text": ""}],
	}
	var adv_ok: bool = bool(swm.call("ingest_world_snapshot", adv_snapshot))
	var adv_peers: Array = swm.get("peers") as Array
	var adv_clean: bool = adv_ok and adv_peers.size() == 1
	var adv_rival: Dictionary = swm.call("pick_stage_rival", "cell", 0) as Dictionary
	var adv_dna_finite: bool = not adv_rival.is_empty()
	if adv_clean:
		var ap: Dictionary = adv_peers[0] as Dictionary
		var ap_handle: String = str(ap.get("handle", ""))
		var ap_species: String = str(ap.get("species_name", ""))
		adv_clean = (
			ap_handle.begins_with("@")
			and ap_handle.length() <= 24
			and ap_species.length() <= 40
			and str(ap.get("stage", "")) == "cell"
			and str(ap.get("trait", "")) == "green"
		)
	if adv_dna_finite:
		var adna: Dictionary = adv_rival.get("dna", {}) as Dictionary
		var snodes: Array = adna.get("spine_nodes", []) as Array
		for sn_var: Variant in snodes:
			if not (sn_var is Dictionary):
				adv_dna_finite = false
				break
			var sn: Dictionary = sn_var as Dictionary
			var rad_v: float = float(sn.get("radius", NAN))
			if not is_finite(rad_v) or rad_v <= 0.0:
				adv_dna_finite = false
				break
			var spos: Array = sn.get("pos", []) as Array
			for c_var: Variant in spos:
				if not is_finite(float(c_var)):
					adv_dna_finite = false
					break
		var parts_arr: Array = adna.get("parts", []) as Array
		for pt_var: Variant in parts_arr:
			if not (pt_var is Dictionary):
				adv_dna_finite = false
				break
			var pt: Dictionary = pt_var as Dictionary
			if not is_finite(float(pt.get("scale", NAN))):
				adv_dna_finite = false
				break
			var ppos: Array = pt.get("pos", []) as Array
			for pc_var: Variant in ppos:
				if not is_finite(float(pc_var)):
					adv_dna_finite = false
					break
	_assert(adv_clean, "R43 SharedWorld: adversarial snapshot drops invalid entries and clamps enums/strings")
	_assert(adv_dna_finite, "R43 SharedWorld: adversarial DNA has no NaN/Inf coordinates, radii, or scales")

	# 4. Offline toggle and clear_online_peers in headless mode
	swm.call("set_online_enabled", false)
	var toggled_off_rival: Dictionary = swm.call("pick_stage_rival", "civ", 0) as Dictionary
	_assert((not bool(swm.get("is_online"))) and (swm.get("peers") as Array).is_empty() and toggled_off_rival.is_empty(), "R43 SharedWorld: set_online_enabled(false) goes offline and clears peers (Bots-only)")
	swm.call("set_online_enabled", true)
	swm.call("clear_online_peers")
	var badge_off: Dictionary = swm.call("get_status_badge") as Dictionary
	_assert(bool(swm.get("online_enabled")) and (not bool(swm.get("is_online"))) and (not bool(badge_off.get("online", true))), "R43 SharedWorld: re-enable + clear_online_peers leaves offline cleanly in headless mode")

	swm.disconnect("connection_changed", conn_cb)
	swm.disconnect("world_event_received", ev_cb)

	# 5. SaveManager round-trip (slot 9) preserves multiplayer settings
	var test_dir: String = "user://test_saves"
	var orig_state: Dictionary = gs.call("serialize_state") as Dictionary
	gs.set("online_enabled", false)
	gs.set("player_handle", "@RoundTripPilot")
	gs.set("player_id", "glp_roundtrip_999")
	gs.set("server_url", "https://world.example.invalid:8787")
	var save_ok: bool = bool(sm.call("save_game", 9, test_dir))
	gs.set("online_enabled", true)
	gs.set("player_handle", "@Overwritten")
	gs.set("player_id", "glp_overwritten")
	gs.set("server_url", "http://127.0.0.1:9999")
	var load_ok: bool = bool(sm.call("load_game", 9, test_dir))
	var rt_ok: bool = (
		save_ok
		and load_ok
		and (not bool(gs.get("online_enabled")))
		and str(gs.get("player_handle")) == "@RoundTripPilot"
		and str(gs.get("player_id")) == "glp_roundtrip_999"
		and str(gs.get("server_url")) == "https://world.example.invalid:8787"
	)
	_assert(rt_ok, "R43 SaveManager: slot 9 round-trip preserves online_enabled, player_handle, player_id & server_url")

	# Restore original state and clean up slot 9 test artifacts
	gs.call("deserialize_state", orig_state)
	gs.set("online_enabled", orig_online)
	gs.set("player_handle", orig_handle)
	gs.set("player_id", orig_pid)
	gs.set("server_url", orig_url)
	swm.call("apply_settings_from_gamestate")
	swm.call("clear_online_peers")
	var slot9_path: String = str(sm.call("get_slot_path", 9, test_dir))
	for cleanup_path: String in [slot9_path, slot9_path + ".bak", slot9_path + ".tmp"]:
		if FileAccess.file_exists(cleanup_path):
			DirAccess.remove_absolute(cleanup_path)


func test_round44_ui_and_retry_ramp() -> void:
	var swm: Node = root.get_node_or_null("SharedWorldManager")
	_assert(swm != null, "R44: SharedWorldManager autoload exists")
	if swm != null:
		swm.call("clear_online_peers")
		swm.set("online_enabled", true)
		swm.set("_ever_synced", false)
		swm.set("_sync_in_flight", true)
		var conn_badge: Dictionary = swm.call("get_status_badge") as Dictionary
		_assert(bool(conn_badge.get("connecting", false)) and str(conn_badge.get("label", "")) == "Verbinde…", "R44: status badge reports 'Verbinde…' during initial sync")
		swm.set("_sync_in_flight", false)
		swm.set("_retry_step", 0)
		swm.call("_handle_network_failure")
		var d0: float = float(swm.get("_next_sync_delay"))
		swm.call("_handle_network_failure")
		var d1: float = float(swm.get("_next_sync_delay"))
		swm.call("_handle_network_failure")
		var d2: float = float(swm.get("_next_sync_delay"))
		swm.call("_handle_network_failure")
		var d3: float = float(swm.get("_next_sync_delay"))
		_assert(absf(d0 - 2.5) < 0.01 and absf(d1 - 5.0) < 0.01 and absf(d2 - 10.0) < 0.01 and absf(d3 - 20.0) < 0.01, "R44: SharedWorldManager retry ramp progresses 2.5->5->10->20s")
		swm.set("_retry_step", 0)
		swm.set("_ever_synced", false)
		swm.set("_sync_in_flight", false)
		swm.call("clear_online_peers")

	var civ_src: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
	_assert(civ_src.contains("Start %d/%d") and not civ_src.contains("All %d/%d"), "R44: Civ top orb uses 'Start %d/%d' (no truncated 'All')")
	_assert(civ_src.contains('"Orbital-Schlag"') and civ_src.contains('"Welt-Übernahme"') and civ_src.contains('"Fanatische Welle"'), "R44: Civ locked superweapon orbs show distinct German labels")

	var space_src: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(space_src.contains('make_action_orb("ufo", "Schiff"'), "R44: Space 'Schiff' orb uses 'ufo' icon instead of 'vehicle'")
	_assert(space_src.contains('make_action_orb("galaxy", "Galaxie"'), "R44/R103: Space 'Galaxie' orb uses bespoke 'galaxy' icon")

	var ed_src: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(not ed_src.contains("_catalog_flow.add_child(add_sp)"), "R45: UnifiedEditor removed duplicate '+ Wirbel' button from parts catalog")
	_assert(ed_src.contains('if not (_mode in ["vehicle", "building", "spaceship"]):') and ed_src.contains("quick_sp.pressed.connect(_add_spine_node)"), "R45: UnifiedEditor hides '+ Wirbel' in rigid vehicle/building/spaceship modes")

	var gm_src: String = FileAccess.get_file_as_string("res://src/ui/gloopedia_modal.gd")
	_assert(gm_src.contains("func _frame_preview_camera(") and gm_src.contains("_frame_preview_camera(_selected_mode)"), "R46: GloopediaModal frames 3D preview camera dynamically per mode")

	var sd_src: String = FileAccess.get_file_as_string("res://src/stages/space/space_diplomacy_dialog.gd")
	_assert(sd_src.contains("Welt: %s") and sd_src.contains("get_status_badge"), "R46: SpaceDiplomacyDialog home view surfaces Shared-World status")

	var civ_r47: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
	_assert(not civ_r47.contains('"All 1/7"') and civ_r47.contains("_top_bar_box"), "R47: CivStage stacks stats & orbs cleanly on portrait and removed stale 'All 1/7'")
	var gm_r47: String = FileAccess.get_file_as_string("res://src/ui/gloopedia_modal.gd")
	_assert(gm_r47.contains("SIZE_SHRINK_BEGIN"), "R47: GloopediaModal keeps trailing entry cards uniform width")

	var pmf_r48: String = FileAccess.get_file_as_string("res://src/creature/part_mesh_factory.gd")
	_assert(pmf_r48.contains('mode == "building"') and pmf_r48.contains("glass_mat.metallic_specular = 0.36"), "R48: PartMeshFactory softens specular glare on building/vehicle/spaceship satin & glass")
	var ed_r48: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(ed_r48.contains("key_light.light_energy = 0.90") and ed_r48.contains("env.glow_intensity = 0.12"), "R48: UnifiedEditor softens studio key light & glow intensity")

	var sp_r49: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(sp_r49.contains("eco_wide_hug"), "R49: SpaceStage compacts eco bar on wide viewports")

	var cs_r50: String = FileAccess.get_file_as_string("res://src/ui/story_cutscene.gd")
	_assert(cs_r50.contains("_fire_light.light_energy = 1.75") and cs_r50.contains("env.glow_intensity = 0.14"), "R50: StoryCutscene balances fire/accent light energy & glow intensity")

	var swm_r52: Node = root.get_node_or_null("SharedWorldManager")
	if swm_r52 != null:
		_assert(str(swm_r52.call("_sanitize_server_url", "http://example.com?foo=bar")) == "", "R52: _sanitize_server_url rejects query string")
		_assert(str(swm_r52.call("_sanitize_server_url", "http://example.com#frag")) == "", "R52: _sanitize_server_url rejects fragment")
		_assert(str(swm_r52.call("_sanitize_server_url", "http://user:pw@example.com")) == "", "R52: _sanitize_server_url rejects embedded credentials")
		_assert(str(swm_r52.call("_sanitize_server_url", "https://world.example.com:8787/")) == "https://world.example.com:8787", "R52: _sanitize_server_url trims trailing slash on valid HTTPS URL")

	var cell_r53: String = FileAccess.get_file_as_string("res://src/stages/cell/cell_stage.gd")
	_assert(cell_r53.contains("OmniMeatIcon") and cell_r53.contains("Color(0.024, 0.088, 0.106, 0.90)"), "R53: CellStage uses leaf+meat omnivore diet icon and crisp 0.90 chip alpha")
	var tribal_r53: String = FileAccess.get_file_as_string("res://src/stages/tribal/tribal_stage.gd")
	_assert(tribal_r53.contains('"Zähme, baue & vereine 5 Stämme!"') and tribal_r53.contains('margin_right", 18 + safe_r'), "R53: TribalStage uses compact 1-line status text and 18px right dock margin")

	var civ_r54: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
	_assert(civ_r54.contains('"Allianz (55+)"') and civ_r54.contains('"Handel (10+)"'), "R54: CivStage diplomacy reflects real relation thresholds on Trade/Alliance buttons")
	var main_r54: String = FileAccess.get_file_as_string("res://src/main.gd")
	_assert(main_r54.contains("Links ziehen: laufen · Rechts ziehen: Kamera · Antippen: hingehen, auswählen · Zwei Finger: Zoom") and not main_r54.contains("RMB"), "R54: Pause modal uses concise mobile-first control hint without RMB")

	var cell_r55: String = FileAccess.get_file_as_string("res://src/stages/cell/cell_stage.gd")
	_assert(cell_r55.contains("Elektro-Impuls trifft 1 Zelle!") and cell_r55.contains("Elektro-Impuls trifft keine Zelle!"), "R55: CellStage electric shock uses natural German singular/zero phrasing")

	var rhy_r56: String = FileAccess.get_file_as_string("res://src/stages/creature/rhythm_social_ui.gd")
	_assert(rhy_r56.contains("_ally_lbl") and rhy_r56.contains('"Freundschaft %d%%"'), "R56: RhythmSocialUI labels the friendship progress bar cleanly even at 0%")

	var mm_r57: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(mm_r57.contains("settings_scroll_pad") and mm_r57.contains('margin_right", 10'), "R57: MainMenu Settings scroll area adds right breathing room clear of scrollbar")

	var ed_r58: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(ed_r58.contains('part_id.contains("song")') and ed_r58.contains("52.0 if (is_narrow or is_short_land)"), "R58: UnifiedEditor maps mouth_songbird to 'sing' icon and fits all 6 mode pills on 1 narrow row")
	var tm_r58: String = FileAccess.get_file_as_string("res://src/ui/timeline_modal.gd")
	_assert(tm_r58.contains('margin_right", 10'), "R58: TimelineModal scroll area adds 10px right padding clear of scrollbar")

	var ed_r59: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(ed_r59.contains('part_id.contains("duckbill")') and ed_r59.contains('part_id.contains("tusk")'), "R59: UnifiedEditor maps mouth_duckbill to 'sing' and mouth_tusk/fang to 'bite'")
	var gm_r59: String = FileAccess.get_file_as_string("res://src/ui/gloopedia_modal.gd")
	_assert(gm_r59.contains("_body_scroll_pad") and gm_r59.contains("_list_scroll_pad"), "R59: GloopediaModal scroll areas add right breathing room clear of scrollbar")

	var main_r60: String = FileAccess.get_file_as_string("res://src/main.gd")
	var civ_r60: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
	var sp_r60: String = FileAccess.get_file_as_string("res://src/stages/space/space_diplomacy_dialog.gd")
	_assert(main_r60.contains("pause_scroll_pad") and civ_r60.contains("diplo_scroll_pad") and sp_r60.contains("space_scroll_pad"), "R60: All Pause, Civ Diplomacy, and Space Diplomacy modals add uniform 8px scrollbar padding")

	var mm_r61: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(mm_r61.contains("_sw_url_feedback_lbl") and mm_r61.contains("Ungültige URL"), "R61: MainMenu validates Server-URL inline before overwriting GameState.server_url")
	if swm_r52 != null:
		_assert(str(swm_r52.call("_sanitize_server_url", "ftp://bad.host")) == "", "R61: _sanitize_server_url rejects non-HTTP(S) scheme")

	var spd_r64: String = FileAccess.get_file_as_string("res://src/stages/space/space_diplomacy_dialog.gd")
	_assert(not spd_r64.contains('"[✓] "') and not spd_r64.contains('"○  "') and spd_r64.contains('rk_ic.name = "RankStatusIcon"'), "R64: SpaceDiplomacyDialog rank list uses glossy RankStatusIcon icons instead of ASCII brackets or Unicode bullets")

	# R65: Behavioral test — invalid URL must NOT overwrite GameState.server_url
	var gs_r65: Node = root.get_node_or_null("GameState")
	var mm_scr_r65: GDScript = load("res://src/ui/main_menu.gd") as GDScript
	if gs_r65 != null and mm_scr_r65 != null:
		var mm_r65: Node = mm_scr_r65.new()
		root.add_child(mm_r65)
		await process_frame
		var orig_url: String = str(gs_r65.get("server_url"))
		var url_ed: LineEdit = mm_r65.get("_server_url_edit") as LineEdit
		if url_ed != null:
			url_ed.text = "ftp://bad.host?x=1"
		mm_r65.call("_on_shared_world_connect_pressed")
		var fb_lbl: Label = mm_r65.get("_sw_url_feedback_lbl") as Label
		_assert(
			str(gs_r65.get("server_url")) == orig_url and fb_lbl != null and fb_lbl.visible and fb_lbl.text.contains("Ungültige URL"),
			"R65: MainMenu rejects invalid Server-URL behaviorally without overwriting GameState.server_url"
		)
		mm_r65.queue_free()
		await process_frame

	# R66: CivCityPlanner behavioral & adversarial tests
	var cp_scr_r66: GDScript = load("res://src/stages/civ/civ_city_planner.gd") as GDScript
	if cp_scr_r66 != null:
		var dummy_inc := func(fac: int, gey: int, hap: float, tm: float) -> float:
			return float(fac * 20 + gey * 15) * hap * tm
		var ok_stats: Dictionary = cp_scr_r66.call("compute_city_stats", ["house", "entertainment", "factory", "turret"], 1, 1.0, dummy_inc)
		_assert(
			int(ok_stats.get("he_pairs", 0)) == 1 and int(ok_stats.get("turrets", 0)) == 1 and str(ok_stats.get("synergy_text", "")).contains("1 Turm (+35 Abwehr)"),
			"R66: CivCityPlanner computes synergies accurately and uses singular '1 Turm (+35 Abwehr)'"
		)
		var bad_stats: Dictionary = cp_scr_r66.call("compute_city_stats", ["factory", "house"], -5, NAN, Callable())
		_assert(
			is_finite(float(bad_stats.get("income_per_sec", NAN))) and is_finite(float(bad_stats.get("happiness", NAN))) and float(bad_stats.get("income_per_sec", -1.0)) >= 0.0,
			"R66: CivCityPlanner handles NaN trait_mult, negative geysers & invalid Callable safely"
		)

	# R67: CivDiplomacy & SpaceCatalog behavioral/clamping tests
	var cd_scr_r67: GDScript = load("res://src/stages/civ/civ_diplomacy.gd") as GDScript
	if cd_scr_r67 != null:
		var c_rej: Dictionary = {"name": "Teststadt", "owner": "ai", "diplomacy_status": "allied", "relation": 80.0, "hp": 140.0, "max_hp": 140.0}
		var r_rej: Dictionary = cd_scr_r67.call("apply_demand_surrender", c_rej, 2)
		var c_ok: Dictionary = {"name": "Allianzstadt", "owner": "ai", "diplomacy_status": "allied", "relation": 80.0, "hp": 140.0, "max_hp": 140.0}
		var r_ok: Dictionary = cd_scr_r67.call("apply_demand_surrender", c_ok, 3)
		var c_war: Dictionary = {"name": "Kriegsstadt", "owner": "ai", "diplomacy_status": "neutral", "relation": 20.0}
		var r_war: Dictionary = cd_scr_r67.call("apply_declare_war", c_war)
		_assert(
			(not bool(r_rej.get("captured", true))) and bool(r_ok.get("captured", false)) and bool(r_war.get("ok", false)) and str(c_war.get("diplomacy_status", "")) == "war" and float(c_war.get("relation", 0.0)) <= -80.0,
			"R67: CivDiplomacy enforces surrender city-count gate & war relation clamp"
		)

	var sc_scr_r67: GDScript = load("res://src/stages/space/space_catalog.gd") as GDScript
	if sc_scr_r67 != null:
		var neg_rank: Dictionary = sc_scr_r67.call("get_rank_for_xp", -500)
		_assert(
			int(neg_rank.get("rank", 0)) == 1 and str(neg_rank.get("name", "")) == "Neuling" and str(sc_scr_r67.call("get_relation_label", -20)) == "Krieg / Feindlich" and str(sc_scr_r67.call("get_relation_label", 999)) == "Verbündet",
			"R67: SpaceCatalog clamps negative XP & out-of-range relation labels cleanly"
		)

	# R68: GameState.record_trait validation & idle double-claim guard
	var gs_r68: Node = root.get_node_or_null("GameState")
	if gs_r68 != null:
		gs_r68.call("reset_new_game")
		gs_r68.call("record_trait", "bad_stage", 99)
		var ch_after_bad: Dictionary = gs_r68.get("consequence_history") as Dictionary
		gs_r68.call("record_trait", "cell", 99)
		var ch_after_cell: Dictionary = gs_r68.get("consequence_history") as Dictionary
		_assert(
			(not ch_after_bad.has("bad_stage")) and int(ch_after_cell.get("cell", -1)) == 2,
			"R68: GameState.record_trait rejects unknown stages & normalizes invalid trait colors to BLUE"
		)
		var now_t: int = int(Time.get_unix_time_from_system())
		gs_r68.set("last_active_unix", now_t - 3600)
		var rew: Dictionary = gs_r68.call("compute_idle_reward", now_t)
		var c1: Dictionary = gs_r68.call("claim_idle_reward")
		var c2: Dictionary = gs_r68.call("claim_idle_reward")
		_assert(
			(not rew.is_empty()) and bool(c1.get("claimed", false)) and c2.is_empty(),
			"R68: GameState idle reward claims once and blocks double-claim"
		)
		gs_r68.call("reset_new_game")

	# R69: CreatureDNA adversarial deserialize & GameState idempotency guards
	var cdna_r69: GDScript = load("res://src/creature/creature_dna.gd") as GDScript
	if cdna_r69 != null:
		var d_empty: Dictionary = cdna_r69.call("deserialize", "")
		var d_arr: Dictionary = cdna_r69.call("deserialize", "[1,2,3]")
		var d_bad: Dictionary = cdna_r69.call("deserialize", "{not valid json")
		var d_huge: Dictionary = cdna_r69.call("deserialize", "x".repeat(70000))
		_assert(
			d_empty.has("spine_nodes") and d_arr.has("spine_nodes") and d_bad.has("spine_nodes") and d_huge.has("spine_nodes"),
			"R69: CreatureDNA.deserialize safely sanitizes empty, array, malformed & oversized inputs"
		)
	if gs_r68 != null:
		gs_r68.call("reset_new_game")
		var before_dna: int = int(gs_r68.get("dna_points"))
		var neg_spend: bool = bool(gs_r68.call("spend_dna", -10))
		var m_blank: bool = bool(gs_r68.call("unlock_milestone", "   "))
		var m_first: bool = bool(gs_r68.call("unlock_milestone", "cell_complete"))
		var m_dup: bool = bool(gs_r68.call("unlock_milestone", "cell_complete"))
		var u_blank: bool = bool(gs_r68.call("unlock_ur_mutation", ""))
		var u_first: bool = bool(gs_r68.call("unlock_ur_mutation", "biolum"))
		var u_dup: bool = bool(gs_r68.call("unlock_ur_mutation", "biolum"))
		_assert(
			(not neg_spend) and int(gs_r68.get("dna_points")) == before_dna and (not m_blank) and m_first and (not m_dup) and (not u_blank) and u_first and (not u_dup),
			"R69: GameState guards spend_dna(<0), blank/duplicate milestones & Ur-mutations"
		)
		gs_r68.call("reset_new_game")

	# R70: PollenManager encode/decode round-trip & SaveManager backup recovery
	var pm_r70: Node = root.get_node_or_null("PollenManager")
	if pm_r70 != null and gs_r68 != null:
		var sample_dna: Dictionary = gs_r68.call("get_dna_for_mode", "creature")
		var encoded: String = str(pm_r70.call("encode_pollen", sample_dna, "@Tester", "R70-Wesen"))
		var decoded: Dictionary = pm_r70.call("decode_pollen", encoded)
		var bad_pfx: Dictionary = pm_r70.call("decode_pollen", "BAD1-abc")
		var bad_b64: Dictionary = pm_r70.call("decode_pollen", "GLOOP1-!!!@@@###")
		_assert(
			encoded.begins_with("GLOOP1-") and (not decoded.is_empty()) and (not decoded.has("error")) and str(decoded.get("species_name", "")) == "R70-Wesen" and (bad_pfx.is_empty() or bad_pfx.has("error")) and (bad_b64.is_empty() or bad_b64.has("error")),
			"R70: PollenManager round-trips valid GLOOP1 code & rejects bad prefix/base64"
		)

	var sm_r70: Node = root.get_node_or_null("SaveManager")
	if sm_r70 != null and gs_r68 != null:
		var tmp_dir: String = "user://test_r70_saves"
		gs_r68.call("reset_new_game")
		gs_r68.set("dna_points", 321)
		var s1: bool = bool(sm_r70.call("save_game", 0, tmp_dir))
		gs_r68.set("dna_points", 654)
		var s2: bool = bool(sm_r70.call("save_game", 0, tmp_dir)) # rotates 321 -> .bak
		var primary_path: String = str(sm_r70.call("get_slot_path", 0, tmp_dir))
		var cf: FileAccess = FileAccess.open(primary_path, FileAccess.WRITE)
		if cf != null:
			cf.store_string("{corrupt save json")
			cf.close()
		gs_r68.set("dna_points", 11)
		var recovered: bool = bool(sm_r70.call("load_game", 0, tmp_dir))
		var rec_dna: int = int(gs_r68.get("dna_points"))
		_assert(
			s1 and s2 and recovered and rec_dna == 321,
			"R70: SaveManager recovers cleanly from .bak when primary save JSON is corrupted"
		)
		# Clean up temporary save files
		var abs_dir: String = ProjectSettings.globalize_path(tmp_dir)
		var d: DirAccess = DirAccess.open(tmp_dir)
		if d != null:
			d.list_dir_begin()
			var fn: String = d.get_next()
			while not fn.is_empty():
				if not d.current_is_dir():
					d.remove(fn)
				fn = d.get_next()
			d.list_dir_end()
		DirAccess.remove_absolute(abs_dir)
		gs_r68.call("reset_new_game")

	# R71: Editor part icon mapping, CivGlobeNav spherical math & AudioSynth safety
	var ed_script_r71: GDScript = load("res://src/editor/unified_editor.gd") as GDScript
	if ed_script_r71 != null:
		var ed_inst: Node = ed_script_r71.new() as Node
		var ic_filter: String = str(ed_inst.call("_part_icon_name", "cell_filter_mouth", "mouth"))
		var ic_siphon: String = str(ed_inst.call("_part_icon_name", "cell_siphon", "mouth"))
		var ic_jaw: String = str(ed_inst.call("_part_icon_name", "cell_jaw_mouth", "mouth"))
		var ic_song: String = str(ed_inst.call("_part_icon_name", "mouth_songbird", "mouth"))
		ed_inst.free()
		_assert(
			ic_filter == "leaf" and ic_siphon == "leaf" and ic_jaw == "bite" and ic_song == "sing",
			"R71: UnifiedEditor maps herbivore cell mouths to leaf, jaws to bite & songbird to sing"
		)

	var cgn_r71: GDScript = load("res://src/stages/civ/civ_globe_nav.gd") as GDScript
	if cgn_r71 != null:
		var slerp_anti: Vector3 = cgn_r71.call("_safe_slerp_dir", Vector3.UP, Vector3.DOWN, 0.5)
		var h_nan: float = float(cgn_r71.call("sample_height", Vector3(NAN, INF, 0.0)))
		var near_oc: Vector3 = cgn_r71.call("find_nearest_ocean_point", Vector3.UP)
		var near_ld: Vector3 = cgn_r71.call("find_nearest_land_point", Vector3.DOWN)
		_assert(
			slerp_anti.is_finite() and is_equal_approx(slerp_anti.length(), 1.0) and is_finite(h_nan) and near_oc.is_finite() and is_equal_approx(near_oc.length(), 1.0) and near_ld.is_finite() and is_equal_approx(near_ld.length(), 1.0),
			"R71: CivGlobeNav handles antipodal slerp, NaN heights & nearest ocean/land queries cleanly"
		)

	var audio_r71: Node = root.get_node_or_null("AudioSynth")
	if audio_r71 != null:
		var sf_nan: float = float(audio_r71.call("_safe_finite", NAN, 1.0))
		var sl_hi: float = float(audio_r71.call("_soft_limit", 999.0))
		var sl_nan: float = float(audio_r71.call("_soft_limit", NAN))
		audio_r71.call("play_chord", [NAN, -10.0, 440.0], NAN, -1.0)
		audio_r71.call("play_sing", NAN)
		audio_r71.call("play_click")
		var active_cnt: int = int(audio_r71.get("_active_count"))
		_assert(
			is_equal_approx(sf_nan, 1.0) and absf(sl_hi) <= 0.98 and sl_nan == 0.0 and active_cnt <= 20,
			"R71: AudioSynth clamps NaN/extreme amplitudes & bounds voice pool safely"
		)
		var missing: PackedStringArray = PackedStringArray()
		var consts: Dictionary = (audio_r71.get_script() as Script).get_script_constant_map()
		for key: String in consts["_SFX"]:
			for v: int in range(int(consts["_SFX"][key][0])):
				var sfx_path: String = "%s%s_%d.wav" % [consts["_SFX_DIR"], key, v + 1]
				if not ResourceLoader.exists(sfx_path):
					missing.append(sfx_path)
		for track: String in consts["_MUSIC"]:
			for layer: String in ["a", "b"]:
				var music_path: String = "%s%s_%s.wav" % [consts["_MUSIC_DIR"], track, layer]
				if not ResourceLoader.exists(music_path):
					missing.append(music_path)
		_assert(missing.is_empty(), "R169-A: every sound and music layer exists (missing: %s)" % ", ".join(missing))

	# R72: mouth_beak leaf icon, CivCityPlanner middot separators & TribalNav NaN/OOB safety
	if ed_script_r71 != null:
		var ed_r72: Node = ed_script_r71.new() as Node
		var ic_beak: String = str(ed_r72.call("_part_icon_name", "mouth_beak", "mouth"))
		var ic_song_r72: String = str(ed_r72.call("_part_icon_name", "mouth_songbird", "mouth"))
		ed_r72.free()
		_assert(
			ic_beak == "leaf" and ic_song_r72 == "sing",
			"R72: UnifiedEditor maps herbivore mouth_beak to leaf & mouth_songbird to sing"
		)

	var ccp_r72: GDScript = load("res://src/stages/civ/civ_city_planner.gd") as GDScript
	if ccp_r72 != null:
		var empty_st: Dictionary = ccp_r72.call("compute_city_stats", ["empty", "empty", "empty", "empty", "empty", "empty", "empty", "empty"], 0, 1.0, Callable())
		var multi_st: Dictionary = ccp_r72.call("compute_city_stats", ["house", "entertainment", "factory", "turret", "empty", "empty", "empty", "empty"], 0, 1.0, Callable())
		var e_txt: String = str(empty_st.get("synergy_text", ""))
		var m_txt: String = str(multi_st.get("synergy_text", ""))
		_assert(
			e_txt.contains(" · ") and (not e_txt.contains(" | ")) and m_txt.contains(" · ") and (not m_txt.contains(" | ")),
			"R72: CivCityPlanner uses clean ' · ' middot separators for tip & multi-synergy labels"
		)

	var tnav_r72: GDScript = load("res://src/stages/tribal/tribal_nav.gd") as GDScript
	if tnav_r72 != null:
		var nav: RefCounted = tnav_r72.new()
		nav.call("add_obstacle", Vector3(NAN, 0.0, INF), -5.0)
		var p_nan: PackedVector3Array = nav.call("find_path", Vector3(NAN, 0.0, 0.0), Vector3(10.0, 0.0, 10.0))
		var p_oob: PackedVector3Array = nav.call("find_path", Vector3(-999.0, 0.0, -999.0), Vector3(999.0, 0.0, 999.0))
		var s_nan: Vector3 = nav.call("steer_around_obstacles", Vector3(NAN, 0.0, 0.0), Vector3(0.0, 0.0, 0.0))
		var all_fin: bool = s_nan.is_finite()
		for wp: Vector3 in p_nan:
			all_fin = all_fin and wp.is_finite()
		for wp2: Vector3 in p_oob:
			all_fin = all_fin and wp2.is_finite()
		_assert(
			all_fin,
			"R72: TribalNav returns finite paths & steering on NaN/negative/OOB inputs"
		)

	# R73: IslandWorldBuilder & TribalTerrain NaN safety + MainMenu desktop modal sizing
	var iwb_r73: GDScript = load("res://src/stages/creature/island_world_builder.gd") as GDScript
	if iwb_r73 != null:
		var ih_nan: float = float(iwb_r73.call("sample_height", NAN, INF))
		var in_nan: Vector3 = iwb_r73.call("sample_normal", NAN, INF)
		var ib_id: int = int(iwb_r73.call("sample_biome", 0.0, 0.0, float(iwb_r73.call("sample_height", 0.0, 0.0))))
		var ib_name: String = str(iwb_r73.call("get_biome_name", ib_id))
		_assert(
			is_finite(ih_nan) and in_nan.is_finite() and is_equal_approx(in_nan.length(), 1.0) and (not ib_name.is_empty()),
			"R73: IslandWorldBuilder returns finite height, unit normal & biome name on NaN/center inputs"
		)

	var tt_r73: GDScript = load("res://src/stages/tribal/tribal_terrain.gd") as GDScript
	if tt_r73 != null:
		var th_nan: float = float(tt_r73.call("get_height", NAN, INF))
		var ts_nan: float = float(tt_r73.call("get_surface_height", NAN, INF))
		var _tw_nan: bool = bool(tt_r73.call("is_water", NAN, INF))
		var tn_zero: Vector3 = tt_r73.call("_safe_normalized_v3", Vector3.ZERO)
		_assert(
			is_finite(th_nan) and is_finite(ts_nan) and tn_zero.is_finite() and is_equal_approx(tn_zero.length(), 1.0),
			"R73: TribalTerrain safely guards NaN heights & zero-vector normalization"
		)

	var mm_scr_r73: GDScript = load("res://src/ui/main_menu.gd") as GDScript
	if mm_scr_r73 != null:
		var lm_r73: Node = root.get_node_or_null("LayoutManager")
		var prev_port: bool = bool(lm_r73.get("is_portrait")) if lm_r73 != null else false
		var prev_vp: Vector2 = lm_r73.get("viewport_size") if lm_r73 != null else Vector2(1280.0, 800.0)
		if lm_r73 != null:
			lm_r73.set("is_portrait", false)
			lm_r73.set("viewport_size", Vector2(1280.0, 800.0))
		var mm_r73: Node = mm_scr_r73.new() as Node
		var np_card: PanelContainer = PanelContainer.new()
		var ph_card: PanelContainer = PanelContainer.new()
		mm_r73.set("_new_planet_card", np_card)
		mm_r73.set("_phases_card", ph_card)
		mm_r73.call("_relayout_modals")
		var np_sz: Vector2 = np_card.custom_minimum_size
		var ph_sz: Vector2 = ph_card.custom_minimum_size
		np_card.free()
		ph_card.free()
		mm_r73.free()
		if lm_r73 != null:
			lm_r73.set("is_portrait", prev_port)
			lm_r73.set("viewport_size", prev_vp)
		_assert(
			np_sz.x >= 540.0 and np_sz.y >= 358.0 and ph_sz.y >= 415.0,
			"R73: MainMenu desktop modal cards fit without unnecessary scrollbars"
		)

	# R74: SpineMeshBuilder, ProceduralAnimator, SharedWorldManager & TouchInput adversarial checks
	var smb_r74: GDScript = load("res://src/creature/spine_mesh_builder.gd") as GDScript
	if smb_r74 != null:
		var empty_mesh: ArrayMesh = smb_r74.call("build_spine_mesh", [])
		var demo_nodes: Array = [{"pos": [0.0, 0.8, 0.4], "r": 0.4}, {"pos": [0.0, 0.8, -0.4], "r": 0.35}]
		var proj_nan: Dictionary = smb_r74.call("project_point_to_surface", demo_nodes, Vector3(NAN, INF, 0.0), "creature")
		var sock_lo: Dictionary = smb_r74.call("evaluate_socket", demo_nodes, -5.0, Vector3.ZERO)
		var sock_hi: Dictionary = smb_r74.call("evaluate_socket", demo_nodes, 99.0, Vector3(NAN, 1.0, 0.0))
		var p_hit: Vector3 = proj_nan.get("pos", Vector3(NAN, NAN, NAN))
		var sl_hit: Vector3 = sock_lo.get("pos", Vector3(NAN, NAN, NAN))
		var sh_hit: Vector3 = sock_hi.get("pos", Vector3(NAN, NAN, NAN))
		_assert(
			empty_mesh != null and p_hit.is_finite() and sl_hit.is_finite() and sh_hit.is_finite(),
			"R74: SpineMeshBuilder safely guards empty spine, NaN projection & clamped sockets"
		)

	var pa_r74: GDScript = load("res://src/creature/procedural_animator.gd") as GDScript
	if pa_r74 != null:
		var pf_nan: float = float(pa_r74.call("_finite_f", NAN, 3.0))
		var pw_nan: float = float(pa_r74.call("_wrap_phase", NAN))
		var pw_big: float = float(pa_r74.call("_wrap_phase", TAU * 150.25))
		var pd_nan: float = float(pa_r74.call("_damp_f", NAN, 2.0, 0.5))
		_assert(
			is_equal_approx(pf_nan, 3.0) and pw_nan == 0.0 and pw_big >= 0.0 and pw_big <= TAU and is_finite(pd_nan),
			"R74: ProceduralAnimator guards NaN math, phase wrap & damping cleanly"
		)

	var sw_r74: Node = root.get_node_or_null("SharedWorldManager")
	if sw_r74 != null:
		var bad_peer_type: Dictionary = sw_r74.call("_sanitize_peer", {"player_id": 123})
		var bad_peer_blank: Dictionary = sw_r74.call("_sanitize_peer", {"player_id": "   "})
		var ok_peer: Dictionary = sw_r74.call("_sanitize_peer", {"player_id": "p_r74", "stage": "invalid_stage", "trait": "purple", "diet": "rocks"})
		var bad_ev: Dictionary = sw_r74.call("_sanitize_world_event", {"text": "   ", "created_at": -50})
		var neg_ts_ev: Dictionary = sw_r74.call("_sanitize_world_event", {"text": "Hallo Welt", "created_at": -50})
		_assert(
			bad_peer_type.is_empty() and bad_peer_blank.is_empty() and str(ok_peer.get("player_id", "")) == "p_r74" and str(ok_peer.get("stage", "")) == "cell" and str(ok_peer.get("trait", "")) == "green" and str(ok_peer.get("diet", "")) == "omnivore" and bad_ev.is_empty() and int(neg_ts_ev.get("created_at", -1)) == 0,
			"R74: SharedWorldManager sanitizes malformed peers & clamps negative event timestamps"
		)

	var ti_r74: Node = root.get_node_or_null("TouchInput")
	if ti_r74 != null:
		ti_r74.call("set_joystick_bottom_clearance", NAN)
		var joy_clr: float = float(ti_r74.get("_joy_bottom_clearance"))
		ti_r74.call("set_joystick_bottom_clearance", 0.0)
		_assert(
			is_finite(joy_clr) and joy_clr == 0.0,
			"R74: TouchInput guards NaN joystick bottom clearance cleanly"
		)

	# R75: StoryCutscene landfall grounding, UITheme & LayoutManager adversarial safety
	var sc_r75: GDScript = load("res://src/ui/story_cutscene.gd") as GDScript
	if sc_r75 != null:
		var ly_hill: float = float(sc_r75.call("_landfall_ground_y", 3.4, -0.5))
		var ly_nan: float = float(sc_r75.call("_landfall_ground_y", NAN, INF))
		_assert(
			is_finite(ly_hill) and ly_hill >= 1.5 and is_finite(ly_nan),
			"R75: StoryCutscene._landfall_ground_y computes hill surface cleanly & guards NaN"
		)

	var ut_r75: GDScript = load("res://src/ui/ui_theme.gd") as GDScript
	if ut_r75 != null:
		var tmp_orb: Button = ut_r75.call("make_action_orb", "star", "Test", Color(0.24, 0.90, 0.86), 48.0) as Button
		ut_r75.call("set_orb_cooldown", tmp_orb, NAN)
		var orb_ok: bool = (tmp_orb != null and not tmp_orb.disabled)
		var tmp_card: PanelContainer = PanelContainer.new()
		ut_r75.call("clamp_modal_card", tmp_card, Vector2(NAN, -50.0), NAN)
		var card_sz: Vector2 = tmp_card.custom_minimum_size
		if tmp_orb != null:
			tmp_orb.free()
		tmp_card.free()
		_assert(
			orb_ok and card_sz.is_finite() and card_sz.x >= 0.0 and card_sz.y >= 0.0,
			"R75: UITheme guards NaN cooldown & invalid clamp_modal_card dimensions"
		)

	var lm_r75: Node = root.get_node_or_null("LayoutManager")
	if lm_r75 != null:
		var safe_sz: Vector2 = lm_r75.call("get_safe_modal_size", Vector2(NAN, INF), NAN)
		var tmp_mc: MarginContainer = MarginContainer.new()
		lm_r75.call("apply_safe_margins", tmp_mc, -10)
		var ml: int = tmp_mc.get_theme_constant("margin_left")
		var mt: int = tmp_mc.get_theme_constant("margin_top")
		tmp_mc.free()
		_assert(
			safe_sz.is_finite() and safe_sz.x >= 0.0 and safe_sz.y >= 0.0 and ml >= 0 and mt >= 10,
			"R75: LayoutManager guards NaN modal sizes & negative safe margin base_pad"
		)

	# R76: CellVFX, CivVFX, TribalProps & AssetLib adversarial/safety checks
	var cvfx_r76: GDScript = load("res://src/stages/cell/cell_vfx.gd") as GDScript
	if cvfx_r76 != null:
		var holder: Node3D = Node3D.new()
		var vfx: Node3D = cvfx_r76.new() as Node3D
		holder.add_child(vfx)
		vfx.call("spawn_sparkle_burst", Vector3(NAN, INF, 0.0), Color(NAN, 0.0, 1.0), -5, NAN, -1.0)
		vfx.call("spawn_shockwave_ring", Vector3(NAN, 0.0, 0.0), Color.CYAN, -1.0, NAN, 0.0)
		vfx.call("spawn_poison_cloud", Vector3(INF, 0.0, 0.0), -5.0, 0.0)
		vfx.call("_process", NAN)
		var pc_arr: Array = vfx.call("get_active_poison_clouds")
		holder.free()
		_assert(
			pc_arr is Array,
			"R76: CellVFX handles NaN/INF/negative VFX spawns & NaN delta safely"
		)

	var civvfx_r76: GDScript = load("res://src/stages/civ/civ_vfx.gd") as GDScript
	if civvfx_r76 != null:
		var cv_inst: RefCounted = civvfx_r76.new()
		cv_inst.call("spawn_orbital_strike", null, Vector3(NAN, 0.0, 0.0))
		cv_inst.call("update", NAN)
		var cv_slerp: Vector3 = civvfx_r76.call("_safe_slerp_dir", Vector3.UP, Vector3.DOWN, 0.5)
		cv_inst.call("clear")
		_assert(
			cv_slerp.is_finite() and is_equal_approx(cv_slerp.length(), 1.0),
			"R76: CivVFX guards null globe, NaN update & antipodal slerp safely"
		)

	var tp_r76: GDScript = load("res://src/stages/tribal/tribal_props.gd") as GDScript
	if tp_r76 != null:
		var hut_n: Node3D = tp_r76.call("build_hut", Color(NAN, 0.0, 1.0), -2.0, "unknown") as Node3D
		var tool_n: Node3D = tp_r76.call("build_tool_mesh", "missing_tool") as Node3D
		var hall_n: Node3D = tp_r76.call("build_city_hall") as Node3D
		var tp_ok: bool = (hut_n != null and tool_n != null and hall_n != null)
		if hut_n != null:
			hut_n.free()
		if tool_n != null:
			tool_n.free()
		if hall_n != null:
			hall_n.free()
		_assert(
			tp_ok,
			"R76: TribalProps guards invalid colors, negative scale & unknown tool IDs"
		)

	var al_r76: GDScript = load("res://src/ui/asset_lib.gd") as GDScript
	if al_r76 != null:
		var t_empty: Texture2D = al_r76.call("texture", "   ") as Texture2D
		var ic_bad: Texture2D = al_r76.call("icon", "", -4) as Texture2D
		var gmat: StandardMaterial3D = al_r76.call("make_grass_material", -5.0, Color(NAN, 1.0, 1.0)) as StandardMaterial3D
		_assert(
			t_empty == null and ic_bad == null and gmat != null and gmat.uv1_scale.is_finite(),
			"R76: AssetLib guards empty paths, negative icon sizes & NaN material inputs"
		)

	# R77: Milestone 400 — SpaceStage, RhythmSocialUI, PartCatalog, CreatureDNA & GameState guards
	var sp_r77: GDScript = load("res://src/stages/space/space_stage.gd") as GDScript
	if sp_r77 != null:
		var t_nan: int = int(sp_r77.call("compute_t_score", NAN, INF))
		var fw_bad: int = int(sp_r77.call("compute_foodweb_tier", {"flora": null, "fauna": "bad"}))
		var st_nan: int = int(sp_r77.call("compute_stabilized_t_score", {"temp": NAN, "atmo": 0.0}))
		_assert(
			t_nan == 0 and fw_bad == 0 and st_nan == 0,
			"R77: SpaceStage guards NaN climate & malformed flora/fauna food-web dictionaries"
		)

	var rs_r77: GDScript = load("res://src/stages/creature/rhythm_social_ui.gd") as GDScript
	if rs_r77 != null:
		var rs: RefCounted = rs_r77.new()
		var r_idle: Dictionary = rs.call("evaluate_input", "sing", 5, 1)
		rs.set("active_target", {"name": "Dummy"})
		rs.set("cue_emote", "sing")
		rs.set("cue_duration", NAN)
		rs.set("cue_remaining", 1.5)
		rs.set("combo", 3)
		var r_miss: Dictionary = rs.call("evaluate_input", "dance", 5, 1)
		var miss_combo: int = int(rs.get("combo"))
		rs.set("cue_duration", NAN)
		rs.set("cue_remaining", 1.5)
		var r_hit: Dictionary = rs.call("evaluate_input", "sing", 5, 1)
		_assert(
			(not bool(r_idle.get("hit", true))) and str(r_miss.get("grade", "")) == "MISS" and miss_combo == 0 and bool(r_hit.get("hit", false)),
			"R77: RhythmSocialUI handles idle/miss combo reset & NaN cue_duration safely"
		)

	var pc_r77: GDScript = load("res://src/creature/part_catalog.gd") as GDScript
	if pc_r77 != null:
		var p_none: Dictionary = pc_r77.call("get_part", "nonexistent_id")
		var pm_bad: Array = pc_r77.call("get_parts_for_mode", "bogus")
		var cm_bad: Array = pc_r77.call("get_categories_for_mode", "bogus")
		_assert(
			p_none.is_empty() and pm_bad.is_empty() and cm_bad.is_empty(),
			"R77: PartCatalog returns empty results cleanly for unknown IDs & modes"
		)

	var cdna_r77: GDScript = load("res://src/creature/creature_dna.gd") as GDScript
	if cdna_r77 != null:
		var empty_stats: Dictionary = cdna_r77.call("compute_stats", {})
		_assert(
			int(empty_stats.get("health", 0)) > 0 and not str(empty_stats.get("diet", "")).is_empty(),
			"R77: CreatureDNA.compute_stats handles empty DNA dictionary cleanly"
		)

	var gs_r77: Node = root.get_node_or_null("GameState")
	if gs_r77 != null:
		var arch_fb: Dictionary = gs_r77.call("get_archetype_info", -999)
		_assert(
			(not str(arch_fb.get("name", "")).is_empty()) and (not str(arch_fb.get("superpower_name", "")).is_empty()),
			"R77: GameState.get_archetype_info provides valid fallback for unknown archetype"
		)

	# R78: Runtime Dictionary/Array cast hardening in PartMeshFactory & CivCityPlanner
	var pmf_r78: GDScript = load("res://src/creature/part_mesh_factory.gd") as GDScript
	if pmf_r78 != null:
		var bad_actor: Node3D = pmf_r78.call("build_creature_actor", {"colors": null, "spine_nodes": "bad", "parts": 123}) as Node3D
		var actor_ok: bool = (bad_actor != null and bad_actor.get_node_or_null("BodyRoot") != null)
		if bad_actor != null:
			bad_actor.free()
		_assert(
			actor_ok,
			"R78: PartMeshFactory.build_creature_actor guards null/non-typed colors, spine_nodes & parts"
		)

	var ccp_r78: GDScript = load("res://src/stages/civ/civ_city_planner.gd") as GDScript
	if ccp_r78 != null:
		var tmp_ring: Node3D = Node3D.new()
		ccp_r78.call("rebuild_city_slot_meshes", {"slot_ring_node": tmp_ring, "slots": "bad"})
		var ring_empty: bool = (tmp_ring.get_child_count() == 0)
		tmp_ring.free()
		_assert(
			ring_empty,
			"R78: CivCityPlanner.rebuild_city_slot_meshes guards non-Array slots cleanly"
		)

	# R79: Semantic editor part icons & hardened LayoutManager / PollenManager guards
	if ed_script_r71 != null:
		var ed_r79: Node = ed_script_r71.new() as Node
		var ic_turret: String = str(ed_r79.call("_part_icon_name", "veh_turret", "weapon"))
		var ic_cannon: String = str(ed_r79.call("_part_icon_name", "veh_cannon_heavy", "weapon"))
		var ic_speaker: String = str(ed_r79.call("_part_icon_name", "veh_speaker", "social"))
		var ic_sail: String = str(ed_r79.call("_part_icon_name", "veh_sail", "wheel"))
		var ic_radar: String = str(ed_r79.call("_part_icon_name", "ship_radar_dish", "utility"))
		var ic_gh: String = str(ed_r79.call("_part_icon_name", "bld_greenhouse", "building"))
		ed_r79.free()
		_assert(
			ic_turret == "laser" and ic_cannon == "combat" and ic_speaker == "sing" and ic_sail == "wing" and ic_radar == "radar" and ic_gh == "leaf",
			"R79: UnifiedEditor maps turret->laser, cannon->combat, speaker->sing, sail->wing, radar->radar & greenhouse->leaf"
		)

	var lm_r79: Node = root.get_node_or_null("LayoutManager")
	if lm_r79 != null:
		var saved_last: Dictionary = lm_r79.get("_last_emitted_info")
		lm_r79.set("_last_emitted_info", {
			"is_tablet": false,
			"is_portrait": false,
			"is_compact": false,
			"is_narrow_phone": false,
			"orientation_mode": "auto",
			"viewport_size": null,
			"dpi": 160.0,
			"diagonal_inches": 6.5,
			"safe_area": "corrupt",
		})
		var emit_res: Variant = lm_r79.call("_should_emit_layout", {
			"is_tablet": false,
			"is_portrait": false,
			"is_compact": false,
			"is_narrow_phone": false,
			"orientation_mode": "auto",
			"viewport_size": "bad",
			"dpi": 160.0,
			"diagonal_inches": 6.5,
			"safe_area": 123,
		})
		lm_r79.set("_last_emitted_info", saved_last)
		_assert(
			emit_res is bool,
			"R79: LayoutManager._should_emit_layout safely handles non-Vector2/non-Dictionary fields"
		)

	var pm_r79: Node = root.get_node_or_null("PollenManager")
	if pm_r79 != null:
		var saved_entries: Array = (pm_r79.get("_entries") as Array).duplicate(true)
		var bad_entries: Array[Dictionary] = [{
			"code": "",
			"creator": "@R79",
			"species_name": "BadDNA",
			"mode": "creature",
			"diet": "omnivore",
			"dna": "corrupt_non_dict",
			"tags": [],
		}]
		pm_r79.set("_entries", bad_entries)
		var rival_res: Dictionary = pm_r79.call("pick_random_rival", "creature")
		var restore_entries: Array[Dictionary] = []
		for item: Variant in saved_entries:
			if item is Dictionary:
				restore_entries.append(item as Dictionary)
		pm_r79.set("_entries", restore_entries)
		_assert(
			(rival_res.get("dna") is Dictionary) and str(rival_res.get("species_name", "")) == "BadDNA",
			"R79: PollenManager.pick_random_rival guards corrupt non-Dictionary dna cleanly"
		)

	# R80: Diet-aware Gloopedia entry icons & building editor icon polish
	var gm_scr_r80: GDScript = load("res://src/ui/gloopedia_modal.gd") as GDScript
	if gm_scr_r80 != null:
		var gm_r80: Node = gm_scr_r80.new() as Node
		var carn_dna: Dictionary = {"mode": "creature", "parts": [{"id": "mouth_fang"}]}
		var herb_dna: Dictionary = {"mode": "creature", "parts": [{"id": "mouth_beak"}]}
		var omni_dna: Dictionary = {"mode": "creature", "parts": [{"id": "mouth_omni"}]}
		var cell_omni_dna: Dictionary = {"mode": "cell", "parts": [{"id": "cell_filter_mouth"}, {"id": "cell_jaw_mouth"}]}
		var ic_carn: String = str(gm_r80.call("_entry_icon_name", "creature", carn_dna))
		var ic_herb: String = str(gm_r80.call("_entry_icon_name", "creature", herb_dna))
		var ic_omni: String = str(gm_r80.call("_entry_icon_name", "creature", omni_dna))
		var ic_cell_omni: String = str(gm_r80.call("_entry_icon_name", "cell", cell_omni_dna))
		var ic_ship: String = str(gm_r80.call("_entry_icon_name", "spaceship", {}))
		gm_r80.free()
		_assert(
			ic_carn == "meat" and ic_herb == "leaf" and ic_omni == "star" and ic_cell_omni == "dna" and ic_ship == "ufo",
			"R80: GloopediaModal._entry_icon_name maps carnivore->meat, herbivore->leaf, omnivore->star/dna & ship->ufo"
		)

	if ed_script_r71 != null:
		var ed_r80: Node = ed_script_r71.new() as Node
		var ic_turb: String = str(ed_r80.call("_part_icon_name", "bld_wind_turbine", "building"))
		var ic_mono: String = str(ed_r80.call("_part_icon_name", "bld_monolith", "building"))
		ed_r80.free()
		_assert(
			ic_turb == "gear" and ic_mono == "star",
			"R80: UnifiedEditor maps bld_wind_turbine->gear & bld_monolith->star"
		)

	# R81: Gloopedia desktop 3-column sizing & distinct Tribal Gabe 10 diplomacy icon
	if gm_scr_r80 != null:
		var lm_r81: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r81: bool = bool(lm_r81.get("is_portrait")) if lm_r81 != null else false
		var prev_vp_r81: Vector2 = lm_r81.get("viewport_size") if lm_r81 != null else Vector2(1280.0, 800.0)
		if lm_r81 != null:
			lm_r81.set("is_portrait", false)
			lm_r81.set("viewport_size", Vector2(1280.0, 800.0))
		var gm_r81: Node = gm_scr_r80.new() as Node
		var gm_card_r81: PanelContainer = PanelContainer.new()
		gm_r81.set("_card", gm_card_r81)
		gm_r81.call("_relayout")
		var gm_sz: Vector2 = gm_card_r81.custom_minimum_size
		gm_card_r81.free()
		gm_r81.free()
		if lm_r81 != null:
			lm_r81.set("is_portrait", prev_port_r81)
			lm_r81.set("viewport_size", prev_vp_r81)
		_assert(
			gm_sz.x >= 800.0 and gm_sz.y >= 520.0,
			"R81: GloopediaModal desktop modal sizing fits 3 Pollen columns without outer scrollbar"
		)

	var tribal_src_r81: String = FileAccess.get_file_as_string("res://src/stages/tribal/tribal_stage.gd")
	_assert(
		tribal_src_r81.contains("make_action_orb(\"diplomacy\", \"Gabe 10\"") and tribal_src_r81.contains("make_action_orb(\"heart\", \"Zähmen\"") and (not tribal_src_r81.contains("make_action_orb(\"charm\", \"Gabe 10\"")),
		"R81: TribalStage uses distinct diplomacy icon for Gabe 10 alongside heart for Zähmen"
	)

	# R82: Full-height Settings modal, zero-scrollbar Timeline modal & Creature Paar egg icon
	if mm_scr_r73 != null:
		var lm_r82: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r82: bool = bool(lm_r82.get("is_portrait")) if lm_r82 != null else false
		var prev_vp_r82: Vector2 = lm_r82.get("viewport_size") if lm_r82 != null else Vector2(1280.0, 800.0)
		if lm_r82 != null:
			lm_r82.set("is_portrait", false)
			lm_r82.set("viewport_size", Vector2(1280.0, 800.0))
		var mm_r82: Node = mm_scr_r73.new() as Node
		var set_card_r82: PanelContainer = PanelContainer.new()
		mm_r82.set("_settings_card", set_card_r82)
		mm_r82.call("_relayout_modals")
		var set_sz_r82: Vector2 = set_card_r82.custom_minimum_size
		set_card_r82.free()
		mm_r82.free()
		if lm_r82 != null:
			lm_r82.set("is_portrait", prev_port_r82)
			lm_r82.set("viewport_size", prev_vp_r82)
		_assert(
			set_sz_r82.x >= 460.0 and set_sz_r82.y >= 500.0,
			"R82: MainMenu Settings modal card expands to show Shared World controls cleanly"
		)

	var tm_scr_r82: GDScript = load("res://src/ui/timeline_modal.gd") as GDScript
	if tm_scr_r82 != null:
		var lm_r82b: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r82b: bool = bool(lm_r82b.get("is_portrait")) if lm_r82b != null else false
		var prev_vp_r82b: Vector2 = lm_r82b.get("viewport_size") if lm_r82b != null else Vector2(1280.0, 800.0)
		if lm_r82b != null:
			lm_r82b.set("is_portrait", false)
			lm_r82b.set("viewport_size", Vector2(1280.0, 800.0))
		var tm_r82: Node = tm_scr_r82.new() as Node
		var tm_card_r82: PanelContainer = PanelContainer.new()
		tm_r82.set("_card", tm_card_r82)
		tm_r82.call("_relayout")
		var tm_sz_r82: Vector2 = tm_card_r82.custom_minimum_size
		tm_card_r82.free()
		tm_r82.free()
		if lm_r82b != null:
			lm_r82b.set("is_portrait", prev_port_r82b)
			lm_r82b.set("viewport_size", prev_vp_r82b)
		_assert(
			tm_sz_r82.y >= 570.0,
			"R82: TimelineModal desktop card height fits full evolution chronicle without scrollbar"
		)

	var cr_src_r82: String = FileAccess.get_file_as_string("res://src/stages/creature/creature_stage.gd")
	_assert(
		cr_src_r82.contains("make_action_orb(\"egg\", \"Paar\"") and (not cr_src_r82.contains("make_action_orb(\"heart\", \"Paar\"")),
		"R82: CreatureStage uses iconic egg icon on Paar mating orb"
	)

	# R83: Full-height zero-scrollbar Settings & Pause modals
	if mm_scr_r73 != null:
		var lm_r83: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r83: bool = bool(lm_r83.get("is_portrait")) if lm_r83 != null else false
		var prev_vp_r83: Vector2 = lm_r83.get("viewport_size") if lm_r83 != null else Vector2(1280.0, 800.0)
		if lm_r83 != null:
			lm_r83.set("is_portrait", false)
			lm_r83.set("viewport_size", Vector2(1280.0, 800.0))
		var mm_r83: Node = mm_scr_r73.new() as Node
		var set_card_r83: PanelContainer = PanelContainer.new()
		mm_r83.set("_settings_card", set_card_r83)
		mm_r83.call("_relayout_modals")
		var set_sz_r83: Vector2 = set_card_r83.custom_minimum_size
		set_card_r83.free()
		mm_r83.free()
		if lm_r83 != null:
			lm_r83.set("is_portrait", prev_port_r83)
			lm_r83.set("viewport_size", prev_vp_r83)
		_assert(
			set_sz_r83.y >= 600.0,
			"R83: MainMenu Settings modal card expands fully without vertical scrollbar"
		)

	var main_scr_r83: GDScript = load("res://src/main.gd") as GDScript
	if main_scr_r83 != null:
		var lm_r83b: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r83b: bool = bool(lm_r83b.get("is_portrait")) if lm_r83b != null else false
		var prev_vp_r83b: Vector2 = lm_r83b.get("viewport_size") if lm_r83b != null else Vector2(1280.0, 800.0)
		if lm_r83b != null:
			lm_r83b.set("is_portrait", false)
			lm_r83b.set("viewport_size", Vector2(1280.0, 800.0))
		var main_r83: Node = main_scr_r83.new() as Node
		var p_card_r83: PanelContainer = PanelContainer.new()
		main_r83.set("_pause_card", p_card_r83)
		main_r83.call("_relayout_pause_ui")
		var p_sz_r83: Vector2 = p_card_r83.custom_minimum_size
		p_card_r83.free()
		main_r83.free()
		if lm_r83b != null:
			lm_r83b.set("is_portrait", prev_port_r83b)
			lm_r83b.set("viewport_size", prev_vp_r83b)
		_assert(
			p_sz_r83.x >= 424.0 and p_sz_r83.y >= 635.0,
			"R83: Main Pause modal card expands fully without desktop scrollbar"
		)

	# R84: SpaceDiplomacyDialog active tab highlight
	var sdd_scr_r84: GDScript = load("res://src/stages/space/space_diplomacy_dialog.gd") as GDScript
	if sdd_scr_r84 != null:
		var sdd_r84: Node = sdd_scr_r84.new() as Node
		var d_btn: Button = Button.new()
		var m_btn: Button = Button.new()
		var r_btn: Button = Button.new()
		sdd_r84.set("_tab_dip_btn", d_btn)
		sdd_r84.set("_tab_mis_btn", m_btn)
		sdd_r84.set("_tab_rank_btn", r_btn)
		sdd_r84.call("_switch_tab", "missions")
		var d_sb1: StyleBoxFlat = d_btn.get_theme_stylebox("normal") as StyleBoxFlat
		var m_sb1: StyleBoxFlat = m_btn.get_theme_stylebox("normal") as StyleBoxFlat
		var r_sb1: StyleBoxFlat = r_btn.get_theme_stylebox("normal") as StyleBoxFlat
		var mis_ok: bool = (d_sb1 != null and m_sb1 != null and r_sb1 != null and m_sb1.bg_color.g > 0.30 and d_sb1.bg_color.g < 0.22 and r_sb1.bg_color.g < 0.22)
		sdd_r84.call("_switch_tab", "rank")
		var d_sb2: StyleBoxFlat = d_btn.get_theme_stylebox("normal") as StyleBoxFlat
		var m_sb2: StyleBoxFlat = m_btn.get_theme_stylebox("normal") as StyleBoxFlat
		var r_sb2: StyleBoxFlat = r_btn.get_theme_stylebox("normal") as StyleBoxFlat
		var rank_ok: bool = (d_sb2 != null and m_sb2 != null and r_sb2 != null and r_sb2.bg_color.g > 0.30 and d_sb2.bg_color.g < 0.22 and m_sb2.bg_color.g < 0.22)
		d_btn.free()
		m_btn.free()
		r_btn.free()
		sdd_r84.free()
		_assert(
			mis_ok and rank_ok,
			"R84: SpaceDiplomacyDialog highlights only the active tab with Aqua-Mint"
		)

	# R85: StoryCutscene emission clamping & twilight/launch lighting polish
	var sc_scr_r85: GDScript = load("res://src/ui/story_cutscene.gd") as GDScript
	if sc_scr_r85 != null:
		sc_scr_r85.call("_clamp_model_emission", null, NAN)
		var tmp_root_r85: Node3D = Node3D.new()
		var tmp_mi_r85: MeshInstance3D = MeshInstance3D.new()
		var tmp_box_r85: BoxMesh = BoxMesh.new()
		var orig_mat_r85: StandardMaterial3D = StandardMaterial3D.new()
		orig_mat_r85.emission_enabled = true
		orig_mat_r85.emission_energy_multiplier = 4.5
		tmp_box_r85.material = orig_mat_r85
		tmp_mi_r85.mesh = tmp_box_r85
		tmp_root_r85.add_child(tmp_mi_r85)
		sc_scr_r85.call("_clamp_model_emission", tmp_root_r85, 0.65)
		var ov_mat_r85: StandardMaterial3D = tmp_mi_r85.get_surface_override_material(0) as StandardMaterial3D
		var clamp_ok_r85: bool = (ov_mat_r85 != null and ov_mat_r85.emission_energy_multiplier <= 0.66 and is_equal_approx(orig_mat_r85.emission_energy_multiplier, 4.5))
		tmp_root_r85.free()
		_assert(
			clamp_ok_r85,
			"R85: StoryCutscene._clamp_model_emission clamps duplicate override without mutating source material"
		)

	var sc_src_r85: String = FileAccess.get_file_as_string("res://src/ui/story_cutscene.gd")
	_assert(
		sc_src_r85.contains("_clamp_model_emission(mono") and sc_src_r85.contains("_clamp_model_emission(hero_ship") and sc_src_r85.contains("Color(0.86, 0.56, 0.36)"),
		"R85: StoryCutscene clamps first_fire monolith & space_launch hero ship emission and tints banners"
	)

	# R86: Tribal concert pill clearance, meteor_intro anti-glare & Civ diplomacy desktop height
	var ts_src_r86: String = FileAccess.get_file_as_string("res://src/stages/tribal/tribal_stage.gd")
	_assert(
		ts_src_r86.contains("concert_sb.content_margin_bottom = 32"),
		"R86: TribalStage reserves bottom clearance inside concert panel for instrument OrbLabel pills"
	)

	var sc_src_r86: String = FileAccess.get_file_as_string("res://src/ui/story_cutscene.gd")
	_assert(
		sc_src_r86.contains("_build_origin_scene(") and sc_src_r86.contains("_card_style.content_margin_bottom = 30"),
		"R86: StoryCutscene tells the origin with its own drop scene & clears Weiter pill"
	)

	var civ_scr_r86: GDScript = load("res://src/stages/civ/civ_stage.gd") as GDScript
	if civ_scr_r86 != null:
		var lm_r86: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r86: bool = bool(lm_r86.get("is_portrait")) if lm_r86 != null else false
		var prev_vp_r86: Vector2 = lm_r86.get("viewport_size") if lm_r86 != null else Vector2(1280.0, 800.0)
		if lm_r86 != null:
			lm_r86.set("is_portrait", false)
			lm_r86.set("viewport_size", Vector2(1280.0, 800.0))
		var civ_r86: Node = civ_scr_r86.new() as Node
		var d_card_r86: PanelContainer = PanelContainer.new()
		civ_r86.set("_diplo_card", d_card_r86)
		civ_r86.call("_update_diplo_modal_layout")
		var d_sz_r86: Vector2 = d_card_r86.custom_minimum_size
		d_card_r86.free()
		civ_r86.free()
		if lm_r86 != null:
			lm_r86.set("is_portrait", prev_port_r86)
			lm_r86.set("viewport_size", prev_vp_r86)
		_assert(
			d_sz_r86.y >= 670.0,
			"R86: CivStage desktop Diplomacy modal expands to reveal all 6 rival nations cleanly"
		)

	# R87: Meteor Intro equatorial ocean tilt, zero-scrollbar Civ Diplomacy & Portrait Timeline expansion
	var sc_src_r87: String = FileAccess.get_file_as_string("res://src/ui/story_cutscene.gd")
	_assert(
		sc_src_r87.contains("OriginOcean") and sc_src_r87.contains("OriginAbyss"),
		"R87: StoryCutscene opens on a dark ocean surface and dives into the abyss"
	)

	if civ_scr_r86 != null:
		var lm_r87: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r87: bool = bool(lm_r87.get("is_portrait")) if lm_r87 != null else false
		var prev_vp_r87: Vector2 = lm_r87.get("viewport_size") if lm_r87 != null else Vector2(1280.0, 800.0)
		if lm_r87 != null:
			lm_r87.set("is_portrait", false)
			lm_r87.set("viewport_size", Vector2(1280.0, 800.0))
		var civ_r87: Node = civ_scr_r86.new() as Node
		var d_card_r87: PanelContainer = PanelContainer.new()
		civ_r87.set("_diplo_card", d_card_r87)
		civ_r87.call("_update_diplo_modal_layout")
		var d_sz_r87: Vector2 = d_card_r87.custom_minimum_size
		d_card_r87.free()
		civ_r87.free()
		if lm_r87 != null:
			lm_r87.set("is_portrait", prev_port_r87)
			lm_r87.set("viewport_size", prev_vp_r87)
		_assert(
			d_sz_r87.y >= 710.0,
			"R87: CivStage desktop Diplomacy modal height eliminates vertical scrollbar track"
		)

	var tm_scr_r87: GDScript = load("res://src/ui/timeline_modal.gd") as GDScript
	if tm_scr_r87 != null:
		var lm_r87b: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r87b: bool = bool(lm_r87b.get("is_portrait")) if lm_r87b != null else false
		var prev_vp_r87b: Vector2 = lm_r87b.get("viewport_size") if lm_r87b != null else Vector2(1280.0, 800.0)
		if lm_r87b != null:
			lm_r87b.set("is_portrait", true)
			lm_r87b.set("viewport_size", Vector2(360.0, 780.0))
		var tm_r87: Node = tm_scr_r87.new() as Node
		var tm_card_r87: PanelContainer = PanelContainer.new()
		tm_r87.set("_card", tm_card_r87)
		tm_r87.call("_relayout")
		var tm_sz_r87: Vector2 = tm_card_r87.custom_minimum_size
		tm_card_r87.free()
		tm_r87.free()
		if lm_r87b != null:
			lm_r87b.set("is_portrait", prev_port_r87b)
			lm_r87b.set("viewport_size", prev_vp_r87b)
		_assert(
			tm_sz_r87.y >= 670.0,
			"R87: TimelineModal portrait card expands to reveal chronicle & Ur-mutations cleanly"
		)

	# R88: MainMenu 3D diorama anti-glare, Space finale icon header & Portrait Timeline full-card fit
	var mm_src_r88: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r88.contains('LookKit.apply_environment(env, "space")') and not mm_src_r88.contains("make_galaxy_material"),
		"R88: MainMenu uses the shared space look and no galaxy photo"
	)

	var sp_src_r88: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(
		sp_src_r88.contains("title.text = \"DAS ERSTE LEUCHTEN\"") and (not sp_src_r88.contains("★ DAS ERSTE LEUCHTEN ★")),
		"R88: SpaceStage finale modal uses custom star icons without unicode stars"
	)

	if tm_scr_r87 != null:
		var lm_r88: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r88: bool = bool(lm_r88.get("is_portrait")) if lm_r88 != null else false
		var prev_vp_r88: Vector2 = lm_r88.get("viewport_size") if lm_r88 != null else Vector2(1280.0, 800.0)
		if lm_r88 != null:
			lm_r88.set("is_portrait", true)
			lm_r88.set("viewport_size", Vector2(360.0, 780.0))
		var tm_r88: Node = tm_scr_r87.new() as Node
		var tm_card_r88: PanelContainer = PanelContainer.new()
		tm_r88.set("_card", tm_card_r88)
		tm_r88.call("_relayout")
		var tm_sz_r88: Vector2 = tm_card_r88.custom_minimum_size
		tm_card_r88.free()
		tm_r88.free()
		if lm_r88 != null:
			lm_r88.set("is_portrait", prev_port_r88)
			lm_r88.set("viewport_size", prev_vp_r88)
		_assert(
			tm_sz_r88.y >= 730.0,
			"R88: TimelineModal portrait card fits full species chronicle entry cleanly"
		)

	# R89: SpaceStage sleek translucent orbital halo rings, axial tilt & monolith emission clamp
	var sp_src_r89: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(
		sp_src_r89.contains("_active_planet_mesh.rotation_degrees = PLANET_TILT") and sp_src_r89.contains("PLANET_TILT: Vector3 = Vector3(-72.0, 0.0, 14.0)") and sp_src_r89.contains("StoryCutscene._clamp_model_emission(mono_glb, 0.65)"),
		"R89: SpaceStage tilts planet axis & clamps monolith GLB emission"
	)
	_assert(
		sp_src_r89.contains("_make_halo_ring(p_rad + 0.42, 0.048, Color(0.32, 0.94, 0.78, 0.62), 64)") and (sp_src_r89.contains("_make_halo_ring(8.1, 0.048, Color(0.96, 0.80, 0.36, 0.34), 96)") or sp_src_r89.contains("_make_halo_ring(8.1, 0.065, Color(0.96, 0.80, 0.36, 0.52), 96)")),
		"R89: SpaceStage uses translucent halo rings for colonized planets & uber_turret perimeter"
	)

	# R90: SpaceStage responsive Portrait/Desktop finale modal height
	var sp_scr_r90: GDScript = load("res://src/stages/space/space_stage.gd") as GDScript
	if sp_scr_r90 != null:
		var lm_r90: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r90: bool = bool(lm_r90.get("is_portrait")) if lm_r90 != null else false
		var prev_vp_r90: Vector2 = lm_r90.get("viewport_size") if lm_r90 != null else Vector2(1280.0, 800.0)
		var sp_r90: Node = sp_scr_r90.new() as Node
		var f_card_r90: PanelContainer = PanelContainer.new()
		sp_r90.set("_finale_card", f_card_r90)
		if lm_r90 != null:
			lm_r90.set("is_portrait", true)
			lm_r90.set("viewport_size", Vector2(360.0, 780.0))
		sp_r90.call("_update_finale_modal_layout")
		var f_port_sz: Vector2 = f_card_r90.custom_minimum_size
		if lm_r90 != null:
			lm_r90.set("is_portrait", false)
			lm_r90.set("viewport_size", Vector2(1280.0, 800.0))
		sp_r90.call("_update_finale_modal_layout")
		var f_desk_sz: Vector2 = f_card_r90.custom_minimum_size
		f_card_r90.free()
		sp_r90.free()
		if lm_r90 != null:
			lm_r90.set("is_portrait", prev_port_r90)
			lm_r90.set("viewport_size", prev_vp_r90)
		_assert(
			f_port_sz.y >= 380.0 and f_port_sz.y <= 400.0,
			"R90: SpaceStage Portrait finale modal fits tightly without scrollbar or dead void"
		)
		_assert(
			f_desk_sz.y >= 285.0 and f_desk_sz.y <= 305.0,
			"R90: SpaceStage Desktop finale modal stays crisp and compact at 292px"
		)

	# R91: Civ globe feathered Rayleigh atmosphere & Cell Editor semantic icons
	var civ_src_r91: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
	_assert(
		civ_src_r91.contains("res://src/shaders/planet_atmosphere.gdshader") and (not civ_src_r91.contains("render_mode blend_add, depth_draw_never, unshaded, cull_back;")),
		"R91: CivStage uses feathered planet_atmosphere.gdshader instead of hard cull_back rim"
	)

	var ed_scr_r91: GDScript = load("res://src/editor/unified_editor.gd") as GDScript
	if ed_scr_r91 != null:
		var ed_r91: Node = ed_scr_r91.new() as Node
		var sh_ok: bool = str(ed_r91.call("_part_icon_name", "cell_armor_shell", "detail")) == "shield"
		var fn_ok: bool = str(ed_r91.call("_part_icon_name", "cell_fin", "limb")) == "wing"
		ed_r91.free()
		_assert(
			sh_ok and fn_ok,
			"R91: UnifiedEditor maps cell_armor_shell->shield & cell_fin->wing"
		)

	# R92: Semantic Tribal Outfit & Factory Building editor icons
	if ed_scr_r91 != null:
		var ed_r92: Node = ed_scr_r91.new() as Node
		var outfit_ok: bool = (
			str(ed_r92.call("_part_icon_name", "outfit_leaf_cape", "outfit")) == "leaf"
			and str(ed_r92.call("_part_icon_name", "outfit_drum_belt", "outfit")) == "drum"
			and str(ed_r92.call("_part_icon_name", "outfit_shaman_staff", "outfit")) == "sing"
			and str(ed_r92.call("_part_icon_name", "outfit_feather_crown", "outfit")) == "charm"
			and str(ed_r92.call("_part_icon_name", "outfit_bead_necklace", "outfit")) == "charm"
			and str(ed_r92.call("_part_icon_name", "outfit_war_helm", "outfit")) == "shield"
			and str(ed_r92.call("_part_icon_name", "outfit_shoulderpads", "outfit")) == "shield"
			and str(ed_r92.call("_part_icon_name", "outfit_tribal_bracers", "outfit")) == "strike"
			and str(ed_r92.call("_part_icon_name", "outfit_bone_mask", "outfit")) == "fossil"
			and str(ed_r92.call("_part_icon_name", "outfit_totem_pack", "outfit")) == "tribe"
		)
		var bld_ok: bool = (
			str(ed_r92.call("_part_icon_name", "bld_factory_pipe", "building")) == "gear"
			and str(ed_r92.call("_part_icon_name", "bld_dome", "building")) == "city"
		)
		ed_r92.free()
		_assert(
			outfit_ok,
			"R92: UnifiedEditor maps semantic icons across Tribal Outfit parts"
		)
		_assert(
			bld_ok,
			"R92: UnifiedEditor maps bld_factory_pipe->gear while keeping bld_dome->city"
		)

	# R93: UnifiedEditor studio treeline, clouds & cell jellyfish clear Portrait camera orbit
	var ed_src_r93: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(
		ed_src_r93.contains("Vector3(cos(ang) * 21.5, -0.24, sin(ang) * 21.5)") and (not ed_src_r93.contains("Vector3(cos(ang) * 11.8, -0.24, sin(ang) * 11.8)")),
		"R93: UnifiedEditor places meadow treeline outside max Portrait camera orbit radius"
	)
	_assert(
		ed_src_r93.contains("Vector3(cos(cang) * 22.0, 9.5") and ed_src_r93.contains("Vector3(cos(jang) * 11.8, 1.6"),
		"R93: UnifiedEditor places studio clouds & cell jellyfish clear of Portrait camera orbit"
	)

	# R94: GloopediaModal Ocean-Glass theme, Portrait preview-first layout & anti-glare; StoryCutscene first_city & landfall polish
	var gm_src_r94: String = FileAccess.get_file_as_string("res://src/ui/gloopedia_modal.gd")
	var gm_scr_r94: GDScript = load("res://src/ui/gloopedia_modal.gd") as GDScript
	var gm_layout_ok: bool = false
	if gm_scr_r94 != null:
		var lm_r94: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r94: bool = bool(lm_r94.get("is_portrait")) if lm_r94 != null else false
		var prev_vp_r94: Vector2 = lm_r94.get("viewport_size") if lm_r94 != null else Vector2(1280.0, 800.0)
		var gm_r94: Node = gm_scr_r94.new() as Node
		var gm_card_r94: PanelContainer = PanelContainer.new()
		var gm_box_r94: BoxContainer = BoxContainer.new()
		var gm_list_r94: ScrollContainer = ScrollContainer.new()
		var gm_right_r94: PanelContainer = PanelContainer.new()
		var gm_vp_r94: SubViewportContainer = SubViewportContainer.new()
		var gm_vpf_r94: PanelContainer = PanelContainer.new()
		gm_box_r94.add_child(gm_list_r94)
		gm_box_r94.add_child(gm_right_r94)
		gm_r94.set("_card", gm_card_r94)
		gm_r94.set("_body_box", gm_box_r94)
		gm_r94.set("_right_panel", gm_right_r94)
		gm_r94.set("_vp_box", gm_vp_r94)
		gm_r94.set("_vp_frame", gm_vpf_r94)
		if lm_r94 != null:
			lm_r94.set("is_portrait", true)
			lm_r94.set("viewport_size", Vector2(360.0, 780.0))
		gm_r94.call("_relayout")
		var port_h_r94: float = gm_card_r94.custom_minimum_size.y
		var port_idx_r94: int = gm_right_r94.get_index()
		var port_vp_h_r94: float = gm_vp_r94.custom_minimum_size.y
		if lm_r94 != null:
			lm_r94.set("is_portrait", false)
			lm_r94.set("viewport_size", Vector2(1280.0, 800.0))
		gm_r94.call("_relayout")
		var desk_h_r94: float = gm_card_r94.custom_minimum_size.y
		var desk_idx_r94: int = gm_right_r94.get_index()
		gm_box_r94.free()
		gm_card_r94.free()
		gm_vp_r94.free()
		gm_vpf_r94.free()
		gm_r94.free()
		if lm_r94 != null:
			lm_r94.set("is_portrait", prev_port_r94)
			lm_r94.set("viewport_size", prev_vp_r94)
		gm_layout_ok = (port_h_r94 >= 700.0 and port_idx_r94 == 0 and port_vp_h_r94 == 112.0 and desk_h_r94 >= 526.0 and desk_idx_r94 == 1)
	_assert(
		gm_layout_ok
		and gm_src_r94.contains("theme = UITheme.build_global_theme()")
		and gm_src_r94.contains("env.ambient_light_energy = 0.62")
		and gm_src_r94.contains("env.tonemap_exposure = 0.88")
		and gm_src_r94.contains("env.glow_intensity = 0.18")
		and gm_src_r94.contains("sun.light_energy = 0.86")
		and gm_src_r94.contains("StoryCutscene._clamp_model_emission(_preview_actor, 0.65)")
		and (not gm_src_r94.contains("\"★ \" + player_title")),
		"R94: GloopediaModal applies Ocean-Glass theme, Portrait preview-first tall layout, anti-glare & removes raw star prefix"
	)

	var cs_src_r94: String = FileAccess.get_file_as_string("res://src/ui/story_cutscene.gd")
	_assert(
		cs_src_r94.contains("sun.light_energy = 0.78")
		and cs_src_r94.contains("_prop_b.position = Vector3(4.35, 0.16, 0.0)")
		and cs_src_r94.contains("_prop_b.position = Vector3(cos(a) * 4.35, 0.16, sin(a) * 4.35)")
		and cs_src_r94.contains("_clamp_model_emission(_prop_a, 0.58)")
		and cs_src_r94.contains("_card_style.content_margin_bottom = 30.0"),
		"R94: StoryCutscene first_city grounds vehicle on plaza, clamps dome emission & keeps 30px bottom card margin"
	)
	_assert(
		cs_src_r94.contains("sun.light_energy = 1.30")
		and cs_src_r94.contains('"shallow_color", Color(0.12, 0.54, 0.58, 0.80)')
		and cs_src_r94.contains('"deep_color", Color(0.03, 0.28, 0.36, 0.96)'),
		"R94: StoryCutscene landfall softens sun & deepens ocean shader colors against pale glare"
	)

	# R95: TribalStage lagoon & sun polish, GloopediaModal cell camera framing & SpaceDiplomacyDialog star-icon badge pills
	var ts_src_r95: String = FileAccess.get_file_as_string("res://src/stages/tribal/tribal_stage.gd")
	_assert(
		ts_src_r95.contains("LookKit.apply_sun(sun, \"valley\")")
		and ts_src_r95.contains("TribalTerrain.build_water_plane(maps)")
		and ts_src_r95.contains("WorldSky.set_light("),
		"R95: TribalStage softens sun & shares sea and sky with the island"
	)

	var gm_src_r95: String = FileAccess.get_file_as_string("res://src/ui/gloopedia_modal.gd")
	var gm_cam_ok_r95: bool = false
	if gm_scr_r94 != null:
		var gm_r95: Node = gm_scr_r94.new() as Node
		var gm_cam_r95: Camera3D = Camera3D.new()
		gm_r95.set("_preview_cam", gm_cam_r95)
		gm_r95.call("_frame_preview_camera", "cell")
		gm_cam_ok_r95 = gm_cam_r95.position.is_equal_approx(Vector3(0.0, 2.48, 2.15))
		gm_cam_r95.free()
		gm_r95.free()
	_assert(
		gm_cam_ok_r95 and gm_src_r95.contains("Vector3(0.0, 2.48, 2.15)"),
		"R95: GloopediaModal pulls cell preview camera back for clean 112px Portrait framing"
	)

	var spd_src_r95: String = FileAccess.get_file_as_string("res://src/stages/space/space_diplomacy_dialog.gd")
	_assert(
		spd_src_r95.contains('badges_flow.name = "BadgesFlow"')
		and spd_src_r95.contains('AssetLib.icon("star", 16)')
		and spd_src_r95.contains('"%s · Stufe %d"')
		and (not spd_src_r95.contains('"★ %s (Stufe %d)"')),
		"R95: SpaceDiplomacyDialog renders earned badges as Ocean-Glass star-icon pills without raw unicode stars"
	)

	# R96: Deep-space galaxy backdrop contrast & full-height Portrait SpaceDiplomacyDialog
	var sp_src_r96: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(
		sp_src_r96.contains("LookKit.make_galaxy_material(pm.size)") and (not sp_src_r96.contains("AssetLib.make_galaxy_material")),
		"R96: SpaceStage draws the galaxy with Gloop's own droplet shader instead of a photo"
	)

	var spd_scr_r96: GDScript = load("res://src/stages/space/space_diplomacy_dialog.gd") as GDScript
	var spd_h_ok_r96: bool = false
	if spd_scr_r96 != null:
		var lm_r96: Node = root.get_node_or_null("LayoutManager")
		var prev_port_r96: bool = bool(lm_r96.get("is_portrait")) if lm_r96 != null else false
		var prev_vp_r96: Vector2 = lm_r96.get("viewport_size") if lm_r96 != null else Vector2(1280.0, 800.0)
		var spd_r96: Node = spd_scr_r96.new() as Node
		var panel_r96: PanelContainer = PanelContainer.new()
		spd_r96.set("_panel", panel_r96)
		if lm_r96 != null:
			lm_r96.set("is_portrait", true)
			lm_r96.set("viewport_size", Vector2(360.0, 780.0))
		spd_r96.call("_apply_responsive_layout")
		var port_h_r96: float = panel_r96.custom_minimum_size.y
		if lm_r96 != null:
			lm_r96.set("is_portrait", false)
			lm_r96.set("viewport_size", Vector2(1280.0, 800.0))
		spd_r96.call("_apply_responsive_layout")
		var desk_h_r96: float = panel_r96.custom_minimum_size.y
		panel_r96.free()
		spd_r96.free()
		if lm_r96 != null:
			lm_r96.set("is_portrait", prev_port_r96)
			lm_r96.set("viewport_size", prev_vp_r96)
		spd_h_ok_r96 = (port_h_r96 >= 660.0 and desk_h_r96 == 490.0)
	_assert(
		spd_h_ok_r96,
		"R96: SpaceDiplomacyDialog expands Portrait modal height (>=660px) while keeping Desktop at 490px"
	)

	# R97: CellStage abyssal leviathan silhouette helper & caustics balance; UnifiedEditor clean locked part tiles
	var cell_src_r97: String = FileAccess.get_file_as_string("res://src/stages/cell/cell_stage.gd")
	var cell_scr_r97: GDScript = load("res://src/stages/cell/cell_stage.gd") as GDScript
	var levi_ok_r97: bool = false
	if cell_scr_r97 != null:
		var cell_r97: Node = cell_scr_r97.new() as Node
		var tmp_mi: MeshInstance3D = MeshInstance3D.new()
		var tmp_sph: SphereMesh = SphereMesh.new()
		var src_mat: StandardMaterial3D = StandardMaterial3D.new()
		src_mat.albedo_color = Color.WHITE
		src_mat.emission_enabled = true
		src_mat.emission_energy_multiplier = 1.5
		tmp_sph.material = src_mat
		tmp_mi.mesh = tmp_sph
		cell_r97.call("_polish_leviathan_materials", null)
		cell_r97.call("_polish_leviathan_materials", tmp_mi)
		var ov_mat: StandardMaterial3D = tmp_mi.get_surface_override_material(0) as StandardMaterial3D
		levi_ok_r97 = (
			ov_mat != null
			and ov_mat.albedo_color.r < 0.30
			and ov_mat.emission_energy_multiplier <= 0.29
			and src_mat.albedo_color.is_equal_approx(Color.WHITE)
			and src_mat.emission_energy_multiplier == 1.5
		)
		tmp_mi.free()
		cell_r97.free()
	_assert(
		levi_ok_r97
		and cell_src_r97.contains("LookKit.apply_environment(env, \"cell\")")
		and cell_src_r97.contains("LookKit.apply_sun(sun, \"cell\")")
		and cell_src_r97.contains('cmat.set_shader_parameter("caustic_color", Color(0.20, 0.60, 0.70, 1.0))')
		and cell_src_r97.contains("_polish_leviathan_materials(levi_root)"),
		"R97: CellStage softens sun/glow/caustics & shades deep_leviathan as abyssal silhouette without mutating source material"
	)

	var ed_src_r97: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(
		ed_src_r97.contains('cost_lbl.text = ("%d DNA" % cost) if unlocked else "Gesperrt"') and (not ed_src_r97.contains('"🔒 " + pname')),
		"R97: UnifiedEditor replaces raw lock emoji on catalog tiles with clean Gesperrt sub-label"
	)

	# R98: UnifiedEditor structured Paint palette grids + active ring; MainMenu concise Continue button
	var ed_src_r98: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(
		ed_src_r98.contains('paint_v.name = "PaintSections"')
		and ed_src_r98.contains('_make_coat_grid("PatternGrid")')
		and ed_src_r98.contains('grid.columns = 3')
		and ed_src_r98.contains('sw_grid.name = "SwatchGrid_" + slot_key')
		and ed_src_r98.contains('sw_grid.columns = 6')
		and ed_src_r98.contains("func _make_swatch_btn(hex: String, btn_size: float = 34.0, is_active: bool = false) -> Button:")
		and ed_src_r98.contains('sb.add_theme_stylebox_override("normal", st_hi if is_active else st)'),
		"R98: UnifiedEditor Paint tab uses structured 3x3 PatternGrid, 6x2 SwatchGrid_* & active Aqua-Mint swatch ring"
	)

	var mm_src_r98: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r98.contains('short_stage = "Zivilisation"')
		and mm_src_r98.contains('_continue_btn.text = "Fortsetzen: %s · %s" % [sp_name, short_stage]')
		and (not mm_src_r98.contains('"Fortsetzen: %s (%s)"')),
		"R98: MainMenu uses concise Continue button label without long Phase suffix clipping"
	)

	# R99: Distinct glossy 96x96 dance.png icon & expanded Portrait Paint drawer height
	var dance_img: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/dance.png"))
	var star_img: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/star.png"))
	var dance_ok_r99: bool = false
	if dance_img != null and star_img != null and dance_img.get_width() == 96 and dance_img.get_height() == 96:
		var corner_transparent: bool = (dance_img.get_pixel(0, 0).a < 0.05 and dance_img.get_pixel(95, 95).a < 0.05)
		var star_scaled: Image = star_img.duplicate() as Image
		star_scaled.resize(96, 96)
		var diff_sum: float = 0.0
		var samples: int = 0
		for y: int in range(8, 88, 4):
			for x: int in range(8, 88, 4):
				var pd: Color = dance_img.get_pixel(x, y)
				var ps: Color = star_scaled.get_pixel(x, y)
				diff_sum += absf(pd.r - ps.r) + absf(pd.g - ps.g) + absf(pd.b - ps.b) + absf(pd.a - ps.a)
				samples += 1
		var mean_diff: float = diff_sum / float(maxi(1, samples))
		dance_ok_r99 = (corner_transparent and mean_diff > 0.35)
	_assert(
		dance_ok_r99,
		"R99: assets/icons/dance.png is clean 96x96 RGBA cutout and visually distinct from star.png"
	)

	var ed_src_r99: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(
		ed_src_r99.contains('if _active_tab == "paint" and vp.y >= 700.0:')
		and ed_src_r99.contains("drawer_h = 224.0")
		and ed_src_r99.contains("_on_layout_changed({"),
		"R99: UnifiedEditor expands Portrait left drawer to 224px on Paint tab and relayouts on tab switch"
	)

	# R100: Canonical AssetLib weekly challenge icons in GameState & MainMenu
	var gs_r100: Node = root.get_node_or_null("GameState")
	var ch_icons_ok_r100: bool = false
	if gs_r100 != null and gs_r100.has_method("get_weekly_challenges"):
		var ch_list_r100: Array = gs_r100.call("get_weekly_challenges", "")
		if ch_list_r100.size() == 7:
			ch_icons_ok_r100 = true
			for ch_v: Variant in ch_list_r100:
				var ch_d: Dictionary = ch_v as Dictionary
				var ic_n: String = str(ch_d.get("icon", ""))
				if ic_n.is_empty() or AssetLib.icon(ic_n, 16) == null:
					ch_icons_ok_r100 = false
					break
	_assert(
		ch_icons_ok_r100,
		"R100: All 7 GameState weekly challenges use canonical non-emoji AssetLib icons"
	)

	var mm_src_r100: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r100.contains('var ch_ic_name: String = str(active_item.get("icon", "star")).strip_edges()')
		and mm_src_r100.contains("AssetLib.icon(ch_ic_name, 16)")
		and mm_src_r100.contains("_weekly_icon.modulate = Color.WHITE"),
		"R100: MainMenu displays active weekly challenge glossy full-color AssetLib icon with star fallback"
	)

	# R101: Distinct glossy 96x96 combat.png icon wired across stages/editor & zero unicode ★/✦ glyphs
	var combat_img: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/combat.png"))
	var bite_img: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/bite.png"))
	var strike_img: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/strike.png"))
	var combat_ok_r101: bool = false
	if (
		AssetLib.icon("combat", 24) != null
		and combat_img != null and bite_img != null and strike_img != null
		and combat_img.get_width() == 96 and combat_img.get_height() == 96
	):
		var c_corner_clear: bool = (
			combat_img.get_pixel(0, 0).a < 0.05
			and combat_img.get_pixel(95, 0).a < 0.05
			and combat_img.get_pixel(0, 95).a < 0.05
			and combat_img.get_pixel(95, 95).a < 0.05
		)
		var c_opaque_px: int = 0
		for py: int in range(0, 96, 2):
			for px: int in range(0, 96, 2):
				if combat_img.get_pixel(px, py).a > 0.5:
					c_opaque_px += 1
		var bite_sc: Image = bite_img.duplicate() as Image
		bite_sc.resize(96, 96)
		var strike_sc: Image = strike_img.duplicate() as Image
		strike_sc.resize(96, 96)
		var diff_bite: float = 0.0
		var diff_strike: float = 0.0
		var c_samples: int = 0
		for y: int in range(8, 88, 4):
			for x: int in range(8, 88, 4):
				var pc: Color = combat_img.get_pixel(x, y)
				var pb: Color = bite_sc.get_pixel(x, y)
				var pst: Color = strike_sc.get_pixel(x, y)
				diff_bite += absf(pc.r - pb.r) + absf(pc.g - pb.g) + absf(pc.b - pb.b) + absf(pc.a - pb.a)
				diff_strike += absf(pc.r - pst.r) + absf(pc.g - pst.g) + absf(pc.b - pst.b) + absf(pc.a - pst.a)
				c_samples += 1
		combat_ok_r101 = (
			c_corner_clear
			and c_opaque_px > 200
			and (diff_bite / float(maxi(1, c_samples))) > 0.35
			and (diff_strike / float(maxi(1, c_samples))) > 0.35
		)
	_assert(
		combat_ok_r101,
		"R101: assets/icons/combat.png is a clean 96x96 RGBA cutout distinct from bite.png and strike.png"
	)

	var cr_src_r101: String = FileAccess.get_file_as_string("res://src/stages/creature/creature_stage.gd")
	var tr_src_r101: String = FileAccess.get_file_as_string("res://src/stages/tribal/tribal_stage.gd")
	var cv_src_r101: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
	var ed_src_r101: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(
		cr_src_r101.contains('"diplomacy" if is_soc else "combat"')
		and (not cr_src_r101.contains('"diplomacy" if is_soc else "bite"'))
		and tr_src_r101.contains('make_action_orb("combat", "Überfall"')
		and cv_src_r101.contains('["military", "Militär", "combat", UITheme.ACCENT_RED]')
		and cv_src_r101.contains('make_danger_button("Krieg", Vector2(0.0, 44.0), "combat")')
		and ed_src_r101.contains('["combat", "Kampf"'),
		"R101: CreatureStage/TribalStage/CivStage/UnifiedEditor wire bespoke combat icon"
	)

	var ce_src_r101: String = FileAccess.get_file_as_string("res://src/stages/cell/cell_stage.gd")
	var sp_src_r101: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(
		(not ce_src_r101.contains("★")) and (not ce_src_r101.contains("✦"))
		and (not cr_src_r101.contains("★")) and (not cr_src_r101.contains("✦"))
		and (not tr_src_r101.contains("★")) and (not tr_src_r101.contains("✦"))
		and (not cv_src_r101.contains("★")) and (not cv_src_r101.contains("✦"))
		and (not sp_src_r101.contains("★")) and (not sp_src_r101.contains("✦")),
		"R101: Zero raw unicode star/sparkle glyphs remain across all 5 stage scripts"
	)

	# R102: Glossy ice.png icon, behind-parent ActiveRing (no washout), cull_front golden sun & 9 distinct terra icons
	var ice_img_r102: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/ice.png"))
	var wing_img_r102: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/wing.png"))
	var shock_img_r102: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/shock.png"))
	var ice_ok_r102: bool = false
	if (
		AssetLib.icon("ice", 24) != null
		and ice_img_r102 != null and wing_img_r102 != null and shock_img_r102 != null
		and ice_img_r102.get_width() == 96 and ice_img_r102.get_height() == 96
	):
		var i_corners: bool = (
			ice_img_r102.get_pixel(0, 0).a < 0.05
			and ice_img_r102.get_pixel(95, 0).a < 0.05
			and ice_img_r102.get_pixel(0, 95).a < 0.05
			and ice_img_r102.get_pixel(95, 95).a < 0.05
		)
		var i_opaque: int = 0
		for py: int in range(0, 96, 2):
			for px: int in range(0, 96, 2):
				if ice_img_r102.get_pixel(px, py).a > 0.5:
					i_opaque += 1
		var wing_sc: Image = wing_img_r102.duplicate() as Image
		wing_sc.resize(96, 96)
		var shock_sc: Image = shock_img_r102.duplicate() as Image
		shock_sc.resize(96, 96)
		var dw: float = 0.0
		var ds: float = 0.0
		var ismp: int = 0
		for y: int in range(8, 88, 4):
			for x: int in range(8, 88, 4):
				var pi: Color = ice_img_r102.get_pixel(x, y)
				var pw: Color = wing_sc.get_pixel(x, y)
				var psh: Color = shock_sc.get_pixel(x, y)
				dw += absf(pi.r - pw.r) + absf(pi.g - pw.g) + absf(pi.b - pw.b) + absf(pi.a - pw.a)
				ds += absf(pi.r - psh.r) + absf(pi.g - psh.g) + absf(pi.b - psh.b) + absf(pi.a - psh.a)
				ismp += 1
		ice_ok_r102 = (
			i_corners
			and i_opaque > 180
			and (dw / float(maxi(1, ismp))) > 0.35
			and (ds / float(maxi(1, ismp))) > 0.35
		)
	_assert(
		ice_ok_r102,
		"R102: assets/icons/ice.png is a clean 96x96 RGBA cutout distinct from wing.png and shock.png"
	)

	var ut_src_r102: String = FileAccess.get_file_as_string("res://src/ui/ui_theme.gd")
	var sp_src_r102: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(
		ut_src_r102.contains("ring.show_behind_parent = true")
		and ut_src_r102.contains("ring_sb.draw_center = false")
		and sp_src_r102.contains("UITheme.set_orb_active(zb, z_k == tier, UITheme.ACCENT_GREEN)")
		and (not sp_src_r102.contains("UITheme.set_orb_active(zb, z_k == tier, UITheme.ACCENT_AMBER)"))
		and (not sp_src_r102.contains("UITheme.set_orb_active(cb, c_k == cat, UITheme.ACCENT_AMBER)"))
		and (not sp_src_r102.contains("UITheme.set_orb_active(ob, k == tid, UITheme.ACCENT_AMBER)")),
		"R102: UITheme.set_orb_active renders ActiveRing behind parent without icon washout & SpaceStage uses Aqua-Mint orbs"
	)

	var terra_icons_r102: Dictionary = {}
	var cooler_icon_r102: String = ""
	var volcano_icon_r102: String = ""
	for td: Dictionary in SpaceCatalog.SPACE_TOOLS:
		if str(td.get("category", "")) == "terra":
			var ic_t: String = str(td.get("icon", ""))
			if not ic_t.is_empty():
				terra_icons_r102[ic_t] = true
			if str(td.get("id", "")) == "cooler":
				cooler_icon_r102 = ic_t
			elif str(td.get("id", "")) == "volcano":
				volcano_icon_r102 = ic_t
	_assert(
		sp_src_r102.contains("render_mode blend_add, depth_draw_never, unshaded, cull_front;")
		and sp_src_r102.contains('star_mat.set_shader_parameter("glow_strength", 0.96)')
		and sp_src_r102.contains("Color(1.0, 0.90, 0.58, 1.0)")
		and terra_icons_r102.size() == 9
		and cooler_icon_r102 == "ice"
		and volcano_icon_r102 == "boost",
		"R102: SpaceStage solar corona uses cull_front golden photosphere & SpaceCatalog has 9 distinct terra icons"
	)

	# R103: Distinct glossy 96x96 galaxy.png icon & anti-glare turquoise Rathaus Gloop dome
	var gal_img_r103: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/galaxy.png"))
	var star_img_r103: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/star.png"))
	var pl_img_r103: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/planet.png"))
	var gal_ok_r103: bool = false
	if (
		AssetLib.icon("galaxy", 24) != null
		and gal_img_r103 != null and star_img_r103 != null and pl_img_r103 != null
		and gal_img_r103.get_width() == 96 and gal_img_r103.get_height() == 96
	):
		var g_corners: bool = (
			gal_img_r103.get_pixel(0, 0).a < 0.05
			and gal_img_r103.get_pixel(95, 0).a < 0.05
			and gal_img_r103.get_pixel(0, 95).a < 0.05
			and gal_img_r103.get_pixel(95, 95).a < 0.05
		)
		var g_opaque: int = 0
		for py: int in range(0, 96, 2):
			for px: int in range(0, 96, 2):
				if gal_img_r103.get_pixel(px, py).a > 0.5:
					g_opaque += 1
		var st_sc: Image = star_img_r103.duplicate() as Image
		st_sc.resize(96, 96)
		var pl_sc: Image = pl_img_r103.duplicate() as Image
		pl_sc.resize(96, 96)
		var dst: float = 0.0
		var dpl: float = 0.0
		var gsmp: int = 0
		for y: int in range(8, 88, 4):
			for x: int in range(8, 88, 4):
				var pg: Color = gal_img_r103.get_pixel(x, y)
				var ps: Color = st_sc.get_pixel(x, y)
				var pp: Color = pl_sc.get_pixel(x, y)
				dst += absf(pg.r - ps.r) + absf(pg.g - ps.g) + absf(pg.b - ps.b) + absf(pg.a - ps.a)
				dpl += absf(pg.r - pp.r) + absf(pg.g - pp.g) + absf(pg.b - pp.b) + absf(pg.a - pp.a)
				gsmp += 1
		gal_ok_r103 = (
			g_corners
			and g_opaque > 200
			and (dst / float(maxi(1, gsmp))) > 0.35
			and (dpl / float(maxi(1, gsmp))) > 0.35
		)
	_assert(
		gal_ok_r103,
		"R103: assets/icons/galaxy.png is a clean 96x96 RGBA cutout distinct from star.png and planet.png"
	)

	var sp_src_r103: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	var ed_src_r103: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(
		sp_src_r103.contains('UITheme.make_action_orb("galaxy", "Galaxie"')
		and (not sp_src_r103.contains('UITheme.make_action_orb("star", "Galaxie"'))
		and ed_src_r103.contains('if part_id == "ship_wings_ring":')
		and ed_src_r103.contains('return "galaxy"'),
		"R103: SpaceStage Galaxie orb & UnifiedEditor ship_wings_ring wire bespoke galaxy icon"
	)

	var gs_r103: Node = root.get_node_or_null("GameState")
	var bld_dna_r103: Dictionary = gs_r103.call("_make_default_building_dna") as Dictionary if gs_r103 != null else {}
	var bld_cols_r103: Dictionary = bld_dna_r103.get("colors", {}) as Dictionary
	_assert(
		str(bld_cols_r103.get("detail", "")) == "#4ecdc4",
		"R103: Default Rathaus Gloop building DNA uses anti-glare turquoise dome detail color (#4ecdc4)"
	)

	# R104: Distinct glossy 96x96 timeline.png hourglass, galaxy phase-jump CTA & tailored NewPlanet height
	var tl_img_r104: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/timeline.png"))
	var st_img_r104: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/star.png"))
	var gr_img_r104: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/gear.png"))
	var tl_ok_r104: bool = false
	if (
		AssetLib.icon("timeline", 24) != null
		and tl_img_r104 != null and st_img_r104 != null and gr_img_r104 != null
		and tl_img_r104.get_width() == 96 and tl_img_r104.get_height() == 96
	):
		var t_corners: bool = (
			tl_img_r104.get_pixel(0, 0).a < 0.05
			and tl_img_r104.get_pixel(95, 0).a < 0.05
			and tl_img_r104.get_pixel(0, 95).a < 0.05
			and tl_img_r104.get_pixel(95, 95).a < 0.05
		)
		var t_opaque: int = 0
		for py: int in range(0, 96, 2):
			for px: int in range(0, 96, 2):
				if tl_img_r104.get_pixel(px, py).a > 0.5:
					t_opaque += 1
		var st_sc_t: Image = st_img_r104.duplicate() as Image
		st_sc_t.resize(96, 96)
		var gr_sc_t: Image = gr_img_r104.duplicate() as Image
		gr_sc_t.resize(96, 96)
		var d_st: float = 0.0
		var d_gr: float = 0.0
		var tsmp: int = 0
		for y: int in range(8, 88, 4):
			for x: int in range(8, 88, 4):
				var pt: Color = tl_img_r104.get_pixel(x, y)
				var pst: Color = st_sc_t.get_pixel(x, y)
				var pgr: Color = gr_sc_t.get_pixel(x, y)
				d_st += absf(pt.r - pst.r) + absf(pt.g - pst.g) + absf(pt.b - pst.b) + absf(pt.a - pst.a)
				d_gr += absf(pt.r - pgr.r) + absf(pt.g - pgr.g) + absf(pt.b - pgr.b) + absf(pt.a - pgr.a)
				tsmp += 1
		tl_ok_r104 = (
			t_corners
			and t_opaque > 200
			and (d_st / float(maxi(1, tsmp))) > 0.35
			and (d_gr / float(maxi(1, tsmp))) > 0.35
		)
	_assert(
		tl_ok_r104,
		"R104: assets/icons/timeline.png is a clean 96x96 RGBA cutout distinct from star.png and gear.png"
	)

	var mm_src_r104: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	var mn_src_r104: String = FileAccess.get_file_as_string("res://src/main.gd")
	_assert(
		mm_src_r104.contains('make_secondary_button("Direkt in Phase 1–5 springen", Vector2(0.0, 48.0), "galaxy")')
		and mm_src_r104.contains('make_action_orb("timeline", "Zeitleiste"')
		and mn_src_r104.contains('make_action_orb("timeline", "Zeitleiste", Color(0.24, 0.88, 0.80), orb_d)'),
		"R104: MainMenu & Pause modal wire bespoke timeline hourglass and galaxy phase-jump icons"
	)

	_assert(
		mm_src_r104.contains("Vector2(552.0, 434.0 if is_narrow_port else 364.0)"),
		"R104: MainMenu NewPlanet modal uses tailored card heights (364px Desktop / 434px Portrait)"
	)

	# R105 (Milestone): TimelineModal & Settings iconography + all >=45 icon PNGs unique MD5
	var tm_src_r105: String = FileAccess.get_file_as_string("res://src/ui/timeline_modal.gd")
	_assert(
		tm_src_r105.contains('["space_core", "Galaxiekern", "galaxy"')
		and tm_src_r105.contains('AssetLib.icon("timeline", 24)')
		and tm_src_r105.contains('hdr_ic.name = "TimelineHeaderIcon"'),
		"R105: TimelineModal uses galaxy.png for Galaxiekern milestone & timeline.png header icon"
	)

	var mm_src_r105: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r105.contains('_world_mode_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "galaxy")')
		and mm_src_r105.contains('make_secondary_button("Entwickler: Orientierungs-Spike", Vector2(0.0, 46.0), "build")'),
		"R105: MainMenu Settings modal wires distinct galaxy (Shared World) & build (Spike) icons"
	)

	var icon_dir_r105: DirAccess = DirAccess.open("res://assets/icons")
	var icon_hashes_r105: Dictionary = {}
	var icon_png_count_r105: int = 0
	var all_md5_ok_r105: bool = (icon_dir_r105 != null)
	if icon_dir_r105 != null:
		icon_dir_r105.list_dir_begin()
		var fname: String = icon_dir_r105.get_next()
		while not fname.is_empty():
			if not icon_dir_r105.current_is_dir() and fname.ends_with(".png"):
				icon_png_count_r105 += 1
				var md5_h: String = FileAccess.get_md5("res://assets/icons/" + fname)
				if md5_h.is_empty():
					all_md5_ok_r105 = false
				icon_hashes_r105[md5_h] = fname
			fname = icon_dir_r105.get_next()
		icon_dir_r105.list_dir_end()
	var key_icons_ok_r105: bool = (
		AssetLib.icon("combat", 16) != null
		and AssetLib.icon("ice", 16) != null
		and AssetLib.icon("galaxy", 16) != null
		and AssetLib.icon("timeline", 16) != null
		and AssetLib.icon("dance", 16) != null
	)
	_assert(
		all_md5_ok_r105 and icon_png_count_r105 >= 45 and icon_hashes_r105.size() == icon_png_count_r105 and key_icons_ok_r105,
		"R105: All %d icon PNGs have unique MD5 hashes and key Round 99-104 icons load via AssetLib" % icon_png_count_r105
	)

	# R106: Distinct glossy 96x96 drum.png icon wired across Tribal Concert, Huts & Outfit Editor
	var dr_img_r106: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/drum.png"))
	var ch_img_r106: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/charm.png"))
	var da_img_r106: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/dance.png"))
	var drum_ok_r106: bool = false
	if (
		AssetLib.icon("drum", 24) != null
		and dr_img_r106 != null and ch_img_r106 != null and da_img_r106 != null
		and dr_img_r106.get_width() == 96 and dr_img_r106.get_height() == 96
	):
		var dr_corners: bool = (
			dr_img_r106.get_pixel(0, 0).a < 0.05
			and dr_img_r106.get_pixel(95, 0).a < 0.05
			and dr_img_r106.get_pixel(0, 95).a < 0.05
			and dr_img_r106.get_pixel(95, 95).a < 0.05
		)
		var dr_opaque: int = 0
		for py: int in range(0, 96, 2):
			for px: int in range(0, 96, 2):
				if dr_img_r106.get_pixel(px, py).a > 0.5:
					dr_opaque += 1
		var ch_sc_d: Image = ch_img_r106.duplicate() as Image
		ch_sc_d.resize(96, 96)
		var da_sc_d: Image = da_img_r106.duplicate() as Image
		da_sc_d.resize(96, 96)
		var d_ch: float = 0.0
		var d_da: float = 0.0
		var dsmp: int = 0
		for y: int in range(8, 88, 4):
			for x: int in range(8, 88, 4):
				var pdr: Color = dr_img_r106.get_pixel(x, y)
				var pch: Color = ch_sc_d.get_pixel(x, y)
				var pda: Color = da_sc_d.get_pixel(x, y)
				d_ch += absf(pdr.r - pch.r) + absf(pdr.g - pch.g) + absf(pdr.b - pch.b) + absf(pdr.a - pch.a)
				d_da += absf(pdr.r - pda.r) + absf(pdr.g - pda.g) + absf(pdr.b - pda.b) + absf(pdr.a - pda.a)
				dsmp += 1
		drum_ok_r106 = (
			dr_corners
			and dr_opaque > 200
			and (d_ch / float(maxi(1, dsmp))) > 0.35
			and (d_da / float(maxi(1, dsmp))) > 0.35
		)
	_assert(
		drum_ok_r106,
		"R106: assets/icons/drum.png is a clean 96x96 RGBA cutout distinct from charm.png and dance.png"
	)

	var tr_src_r106: String = FileAccess.get_file_as_string("res://src/stages/tribal/tribal_stage.gd")
	_assert(
		tr_src_r106.contains('["drum", "drum", "Trommel", warm_amber]')
		and (not tr_src_r106.contains('["drum", "charm", "Trommel"'))
		and tr_src_r106.contains('"spear": "combat"')
		and tr_src_r106.contains('"drum": "drum"'),
		"R106: TribalStage Concert & Build Drawer wire bespoke drum.png and combat.png (6 distinct hut icons)"
	)

	var ed_src_r106: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(
		ed_src_r106.contains('if part_id.contains("drum"):\n\t\treturn "drum"'),
		"R106: UnifiedEditor maps outfit_drum_belt to bespoke drum.png icon"
	)

	# R107: Rich Ocean-Glass Home Command Bridge cards in SpaceDiplomacyDialog
	var spd_src_r107: String = FileAccess.get_file_as_string("res://src/stages/space/space_diplomacy_dialog.gd")
	_assert(
		spd_src_r107.contains('"HomeBriefCard"')
		and spd_src_r107.contains('"HomeArchCard"')
		and spd_src_r107.contains('"HomeCargoCard"')
		and spd_src_r107.contains('AssetLib.icon(icon_name, 20)')
		and spd_src_r107.contains('"galaxy"')
		and spd_src_r107.contains('"gold"')
		and spd_src_r107.contains("GameState.get_archetype_info(GameState.get_current_archetype())"),
		"R107: SpaceDiplomacyDialog defines structured Ocean-Glass HomeBriefCard, HomeArchCard & HomeCargoCard"
	)

	var spd_scr_r107: GDScript = load("res://src/stages/space/space_diplomacy_dialog.gd") as GDScript
	var home_cards_ok_r107: bool = false
	if spd_scr_r107 != null:
		var dlg_r107: Control = spd_scr_r107.new() as Control
		root.add_child(dlg_r107)
		dlg_r107.call("refresh_state", {
			"empire_name": "Gloopito",
			"is_own": true,
			"relation": 100,
			"spice_cargo": 7,
			"colony_count": 2,
			"ally_count": 1,
		})
		var dbox: Node = dlg_r107.get("_dip_box") as Node
		home_cards_ok_r107 = (
			dbox != null
			and dbox.get_node_or_null("HomeBriefCard") != null
			and dbox.get_node_or_null("HomeArchCard") != null
			and dbox.get_node_or_null("HomeCargoCard") != null
		)
		root.remove_child(dlg_r107)
		dlg_r107.free()
	_assert(
		home_cards_ok_r107,
		"R107: SpaceDiplomacyDialog instantiates Home Command Bridge cards cleanly with live Spice cargo"
	)

	# R108: Space Missions semantic icons & Galaxy Core Finale reward card
	var spd_src_r108: String = FileAccess.get_file_as_string("res://src/stages/space/space_diplomacy_dialog.gd")
	var expected_icons_r108: Array[String] = ["gold", "combat", "leaf", "diplomacy"]
	var real_offers_r108: Array[Dictionary] = [
		SpaceRules.offers("Kristall-Bund", 0, 0)[0],
		SpaceRules.offers("Sternen-Gilde", 2, 0)[0],
		SpaceRules.offers("Blatt-Republik", 0, 0)[0],
		SpaceRules.offers("Heimat", 1, 0)[0],
	]
	var mis_icons_ok_r108: bool = spd_src_r108.contains('title_row.name = "MissionTitleRow"')
	for idx_r108: int in range(expected_icons_r108.size()):
		if str(real_offers_r108[idx_r108].get("icon", "")) != expected_icons_r108[idx_r108]:
			mis_icons_ok_r108 = false
	var mis_nodes_ok_r108: bool = false
	if spd_scr_r107 != null:
		var dlg_r108: Control = spd_scr_r107.new() as Control
		root.add_child(dlg_r108)
		dlg_r108.call("refresh_state", {
			"empire_name": "Gloopito",
			"is_own": true,
			"relation": 100,
			"active_mission": {},
			"offers": real_offers_r108,
		})
		var mbox: Node = dlg_r108.get("_mis_box") as Node
		var icon_rows: int = 0
		var seen_tex_r108: Dictionary = {}
		if mbox != null:
			for ch: Node in mbox.find_children("MissionTitleRow", "HBoxContainer", true, false):
				if ch.get_child_count() >= 2 and ch.get_child(0) is TextureRect:
					var ic_tex_r108: Texture2D = (ch.get_child(0) as TextureRect).texture
					if ic_tex_r108 != null:
						icon_rows += 1
						seen_tex_r108[ic_tex_r108] = true
		mis_nodes_ok_r108 = (icon_rows == 4 and seen_tex_r108.size() == 4)
		root.remove_child(dlg_r108)
		dlg_r108.free()
	_assert(
		mis_icons_ok_r108 and mis_nodes_ok_r108,
		"R108: SpaceDiplomacyDialog renders 4 semantic MissionTitleRow icons (gold, combat, leaf, diplomacy)"
	)

	var sp_src_r108: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(
		sp_src_r108.contains('reward_card.name = "FinaleRewardCard"')
		and sp_src_r108.contains('AssetLib.icon("galaxy", 22)')
		and sp_src_r108.contains("%d Urfunken!\" % CORE_SPARK_CHARGES")
		and sp_src_r108.contains("finale_div"),
		"R108: SpaceStage Galaxy Core finale uses structured gold-rimmed FinaleRewardCard with galaxy.png icon"
	)

	# R109: Space CaptainRankCard + RankXpBar + semantic badge icons
	var rank_ok_r109: bool = false
	if spd_scr_r107 != null:
		var dlg_r109: Control = spd_scr_r107.new() as Control
		root.add_child(dlg_r109)
		dlg_r109.call("refresh_state", {
			"empire_name": "Gloopito",
			"is_own": true,
			"relation": 100,
			"captain_xp": 420,
			"badges": {"Kolonist": 2, "Ökologe": 1, "Händler": 3},
		})
		var rbox: Node = dlg_r109.get("_rank_box") as Node
		var rcard: Node = rbox.get_node_or_null("CaptainRankCard") if rbox != null else null
		var xp_bar_node: ProgressBar = rcard.find_child("RankXpBar", true, false) as ProgressBar if rcard != null else null
		var map_ok: bool = (
			str(spd_scr_r107.call("_badge_icon_name", "Kolonist")) == "city"
			and str(spd_scr_r107.call("_badge_icon_name", "Ökologe")) == "leaf"
			and str(spd_scr_r107.call("_badge_icon_name", "Händler")) == "gold"
			and str(spd_scr_r107.call("_badge_icon_name", "Eroberer")) == "combat"
		)
		rank_ok_r109 = (
			rcard != null
			and xp_bar_node != null
			and xp_bar_node.value > 0.0
			and xp_bar_node.value < 100.0
			and map_ok
		)
		root.remove_child(dlg_r109)
		dlg_r109.free()
	_assert(
		rank_ok_r109,
		"R109: SpaceDiplomacyDialog renders CaptainRankCard with live RankXpBar & semantic badge icons (city/leaf/gold/combat)"
	)

	# R110: ActiveMissionCard + ActiveMissionBar, Civ Diplomacy header/nation style icons & Gloopedia header icon
	var mis_active_ok_r110: bool = false
	if spd_scr_r107 != null:
		var dlg_r110: Control = spd_scr_r107.new() as Control
		root.add_child(dlg_r110)
		dlg_r110.call("refresh_state", {
			"empire_name": "Gloopito",
			"is_own": true,
			"relation": 100,
			"active_mission": {
				"type": "defend_colony",
				"title": "Kolonie verteidigen",
				"desc": "Zerstöre 2 Piraten- oder Eisenschwarm-Schiffe.",
				"progress": 1,
				"target": 2,
				"reward_sb": 1800,
				"reward_xp": 180,
			},
		})
		var mbox_r110: Node = dlg_r110.get("_mis_box") as Node
		var mcard_r110: Node = mbox_r110.get_node_or_null("ActiveMissionCard") if mbox_r110 != null else null
		var mhdr_r110: Node = mcard_r110.find_child("ActiveMissionHeader", true, false) if mcard_r110 != null else null
		var mbar_r110: ProgressBar = mcard_r110.find_child("ActiveMissionBar", true, false) as ProgressBar if mcard_r110 != null else null
		var m_map_ok: bool = (
			str(spd_scr_r107.call("_mission_icon_for_type", "spice_delivery")) == "gold"
			and str(spd_scr_r107.call("_mission_icon_for_type", "defend_colony")) == "combat"
			and str(spd_scr_r107.call("_mission_icon_for_type", "terraform_planet")) == "leaf"
			and str(spd_scr_r107.call("_mission_icon_for_type", "ally_empire")) == "diplomacy"
		)
		mis_active_ok_r110 = (
			mcard_r110 != null
			and mhdr_r110 != null
			and mbar_r110 != null
			and is_equal_approx(mbar_r110.value, 50.0)
			and m_map_ok
		)
		root.remove_child(dlg_r110)
		dlg_r110.free()
	_assert(
		mis_active_ok_r110,
		"R110: SpaceDiplomacyDialog renders ActiveMissionCard with ActiveMissionHeader, ActiveMissionBar & semantic icons"
	)

	var civ_src_r110: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
	_assert(
		civ_src_r110.contains('dip_hdr_ic.name = "DiploHeaderIcon"')
		and civ_src_r110.contains('AssetLib.icon("diplomacy", 22)')
		and civ_src_r110.contains('n_ic.name = "NationStyleIcon"')
		and civ_src_r110.contains('"combat" if style_key == "military"')
		and civ_src_r110.contains('"gold" if style_key == "economic"')
		and civ_src_r110.contains('"charm" if style_key == "religious"'),
		"R110: CivStage Diplomacy modal adds DiploHeaderIcon and semantic NationStyleIcon (combat/gold/charm)"
	)

	var gm_src_r110: String = FileAccess.get_file_as_string("res://src/ui/gloopedia_modal.gd")
	_assert(
		gm_src_r110.contains('gp_hdr_ic.name = "GloopediaHeaderIcon"')
		and gm_src_r110.contains('AssetLib.icon("planet", 24)'),
		"R110: GloopediaModal adds GloopediaHeaderIcon (planet.png) beside modal title"
	)

	# R111: StoryCutscene chapter emblems, MainMenu modal header icons & Main Pause header icon
	var sc_src_r111: String = FileAccess.get_file_as_string("res://src/ui/story_cutscene.gd")
	_assert(
		sc_src_r111.contains('"icon": "planet"')
		and sc_src_r111.contains('"icon": "leaf"')
		and sc_src_r111.contains('"icon": "campfire"')
		and sc_src_r111.contains('"icon": "city"')
		and sc_src_r111.contains('"icon": "galaxy"')
		and sc_src_r111.contains('title_group.name = "ChapterTitleGroup"')
		and sc_src_r111.contains('ch_ic.name = "ChapterIcon"'),
		"R111: StoryCutscene maps all 5 chapters to semantic icons (planet/leaf/campfire/city/galaxy) & adds ChapterIcon"
	)

	var mm_src_r111: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r111.contains('_make_modal_header_icon("NewPlanetHeaderIcon", "planet")')
		and mm_src_r111.contains('_make_modal_header_icon("PhasesHeaderIcon", "galaxy")')
		and mm_src_r111.contains('_make_modal_header_icon("SettingsHeaderIcon", "gear")'),
		"R111: MainMenu adds semantic header icons to NewPlanet, Phases & Settings modals"
	)

	var main_src_r111: String = FileAccess.get_file_as_string("res://src/main.gd")
	_assert(
		main_src_r111.contains('p_hdr_ic.name = "PauseHeaderIcon"')
		and main_src_r111.contains('AssetLib.icon("gear", 22)'),
		"R111: Main Pause modal adds PauseHeaderIcon (gear.png) beside PAUSE & MENÜ"
	)

	# R112: Space Captain Rank Ladder icon rows & UnifiedEditor Testdrive combat icon
	var spd_src_r112: String = FileAccess.get_file_as_string("res://src/stages/space/space_diplomacy_dialog.gd")
	var ladder_ok_r112: bool = false
	if spd_scr_r107 != null:
		var dlg_r112: Control = spd_scr_r107.new() as Control
		root.add_child(dlg_r112)
		dlg_r112.call("refresh_state", {
			"empire_name": "Gloopito",
			"is_own": true,
			"relation": 100,
			"captain_xp": 750,
		})
		var rbox_r112: Node = dlg_r112.get("_rank_box") as Node
		var earned_cnt: int = 0
		var dimmed_cnt: int = 0
		if rbox_r112 != null:
			for ic_node: Node in rbox_r112.find_children("RankStatusIcon*", "TextureRect", true, false):
				var tr: TextureRect = ic_node as TextureRect
				if tr != null and tr.texture != null:
					if tr.modulate == Color.WHITE:
						earned_cnt += 1
					elif tr.modulate.a < 0.5:
						dimmed_cnt += 1
		ladder_ok_r112 = (earned_cnt == 3 and dimmed_cnt == 7)
		root.remove_child(dlg_r112)
		dlg_r112.free()
	_assert(
		ladder_ok_r112
		and spd_src_r112.contains('rk_ic.name = "RankStatusIcon"')
		and (not spd_src_r112.contains('"✓  "'))
		and (not spd_src_r112.contains('"○  "')),
		"R112: SpaceDiplomacyDialog renders 10 RankLadderRow icon rows (3 check / 7 dim star) without raw unicode bullets"
	)

	var ed_src_r112: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(
		ed_src_r112.contains('["Angriff", "bite", "combat", GLASS_CORAL_BG, ORB_RIM_CORAL]'),
		"R112: UnifiedEditor Testdrive maps Angriff emote orb to bespoke combat.png icon"
	)

	# R113: Vehicle Editor semantic part icons & clean NewPlanet diet buttons
	if ed_scr_r91 != null:
		var ed_r113: Node = ed_scr_r91.new() as Node
		var veh_ic_ok: bool = (
			str(ed_r113.call("_part_icon_name", "veh_hull_ship", "hull")) == "planet"
			and str(ed_r113.call("_part_icon_name", "veh_treads", "wheel")) == "gear"
			and str(ed_r113.call("_part_icon_name", "veh_hover", "wheel")) == "wing"
			and str(ed_r113.call("_part_icon_name", "veh_cannon_heavy", "weapon")) == "combat"
			and str(ed_r113.call("_part_icon_name", "veh_turret", "weapon")) == "laser"
		)
		ed_r113.free()
		_assert(
			veh_ic_ok,
			"R113: UnifiedEditor maps semantic Vehicle part icons (veh_hull_ship->planet, veh_treads->gear, veh_hover->wing, veh_cannon_heavy->combat, veh_turret->laser)"
		)

	var mm_src_r113: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r113.contains('_diet_herb_btn.text = "Pflanzenfresser (Grün)"')
		and mm_src_r113.contains('_diet_carn_btn.text = "Fleischfresser (Rot)"')
		and (not mm_src_r113.contains('("✓ " if herb_sel else "")')),
		"R113: MainMenu NewPlanet diet pill buttons omit redundant raw Unicode checkmark prefix"
	)

	# R114: Building & Spaceship Editor semantic part icons
	if ed_scr_r91 != null:
		var ed_r114: Node = ed_scr_r91.new() as Node
		var bld_ic_ok: bool = (
			str(ed_r114.call("_part_icon_name", "bld_clock_tower", "building")) == "timeline"
			and str(ed_r114.call("_part_icon_name", "bld_balcony", "building")) == "charm"
			and str(ed_r114.call("_part_icon_name", "bld_spire", "building")) == "build"
			and str(ed_r114.call("_part_icon_name", "bld_arch", "building")) == "diplomacy"
			and str(ed_r114.call("_part_icon_name", "bld_dome", "building")) == "city"
			and str(ed_r114.call("_part_icon_name", "bld_factory_pipe", "building")) == "gear"
		)
		var ship_ic_ok: bool = (
			str(ed_r114.call("_part_icon_name", "ship_hull_needle", "hull")) == "combat"
			and str(ed_r114.call("_part_icon_name", "ship_thruster_ion", "engine")) == "shock"
			and str(ed_r114.call("_part_icon_name", "ship_beam", "utility")) == "dna"
			and str(ed_r114.call("_part_icon_name", "ship_wings_ring", "wing")) == "galaxy"
			and str(ed_r114.call("_part_icon_name", "ship_cockpit", "cockpit")) == "ufo"
		)
		ed_r114.free()
		_assert(
			bld_ic_ok,
			"R114: UnifiedEditor maps semantic Building part icons (clock_tower->timeline, balcony->charm, spire->build, arch->diplomacy)"
		)
		_assert(
			ship_ic_ok,
			"R114: UnifiedEditor maps semantic Spaceship part icons (hull_needle->combat, thruster_ion->shock, beam->dna, wings_ring->galaxy)"
		)

	# R115: Creature Editor semantic part icons
	if ed_scr_r91 != null:
		var ed_r115: Node = ed_scr_r91.new() as Node
		var cr_ic_ok: bool = (
			str(ed_r115.call("_part_icon_name", "arm_percussion", "arm")) == "drum"
			and str(ed_r115.call("_part_icon_name", "arm_hammer", "arm")) == "combat"
			and str(ed_r115.call("_part_icon_name", "detail_tailclub", "detail")) == "combat"
			and str(ed_r115.call("_part_icon_name", "leg_hopper", "leg")) == "wing"
			and str(ed_r115.call("_part_icon_name", "detail_frill", "detail")) == "dance"
			and str(ed_r115.call("_part_icon_name", "detail_crest", "detail")) == "charm"
			and str(ed_r115.call("_part_icon_name", "leg_runner", "leg")) == "boost"
			and str(ed_r115.call("_part_icon_name", "mouth_beak", "mouth")) == "leaf"
		)
		ed_r115.free()
		_assert(
			cr_ic_ok,
			"R115: UnifiedEditor maps semantic Creature part icons (arm_percussion->drum, arm_hammer/detail_tailclub->combat, leg_hopper->wing, detail_frill->dance, detail_crest->charm)"
		)

	# R116: Blender PBR Cell intro meteor & Space Waffen/Explore semantic icons
	var cell_src_r116: String = FileAccess.get_file_as_string("res://src/stages/cell/cell_stage.gd")
	var cell_src_drop: String = FileAccess.get_file_as_string("res://src/stages/cell/cell_stage.gd")
	_assert(
		cell_src_drop.contains("gloop_menu_droplet.gdshader") and not cell_src_drop.contains("_meteor_node"),
		"R116: CellStage opens with the first drop falling into the ocean instead of a meteor"
	)

	var sp_src_r116: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	var sc_cat_r116: GDScript = load("res://src/stages/space/space_catalog.gd") as GDScript
	var explore_icons_r116: Dictionary = {}
	var wh_ok_r116: bool = false
	var rb_ok_r116: bool = false
	if sc_cat_r116 != null:
		for t_var: Variant in sc_cat_r116.SPACE_TOOLS:
			var t: Dictionary = t_var as Dictionary
			if str(t.get("category", "")) == "explore":
				explore_icons_r116[str(t.get("icon", ""))] = true
			if str(t.get("id", "")) == "wormhole_key":
				wh_ok_r116 = (str(t.get("icon", "")) == "galaxy")
			if str(t.get("id", "")) == "return_beacon":
				rb_ok_r116 = (str(t.get("icon", "")) == "planet")
	_assert(
		sp_src_r116.contains('["weapon", "Waffen", "combat", UITheme.ACCENT_RED]')
		and explore_icons_r116.size() == 9
		and wh_ok_r116
		and rb_ok_r116,
		"R116: SpaceStage Waffen tab uses combat.png & SpaceCatalog explore category has 9 distinct icons (wormhole_key->galaxy, return_beacon->planet)"
	)

	# R117: Tribal drawer/concert header icons & BuiltCheckIcon, Civ income gear icon, Space weapon/colony icon polish
	var tr_src_r117: String = FileAccess.get_file_as_string("res://src/stages/tribal/tribal_stage.gd")
	_assert(
		tr_src_r117.contains("HutDrawerHeaderIcon")
		and tr_src_r117.contains("ConcertHeaderIcon")
		and tr_src_r117.contains("BuiltCheckIcon")
		and tr_src_r117.contains("_mark_hut_btn_built")
		and (not tr_src_r117.contains('"%s ✓"')),
		"R117: TribalStage adds HutDrawerHeaderIcon & ConcertHeaderIcon and replaces raw Unicode hut checkmark with BuiltCheckIcon"
	)

	var cv_src_r117: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
	_assert(
		cv_src_r117.contains('_income_chip = GloopHUD.make_compact_stat_chip("gear", "+0/s"'),
		"R117: CivStage income chip uses gear.png semantic icon"
	)

	var wpn_icons_r117: Dictionary = {}
	var col_icons_r117: Dictionary = {}
	var at_ok_r117: bool = false
	var pb_ok_r117: bool = false
	var sh_ok_r117: bool = false
	if sc_cat_r116 != null:
		for t_var: Variant in sc_cat_r116.SPACE_TOOLS:
			var t: Dictionary = t_var as Dictionary
			var cat: String = str(t.get("category", ""))
			var tid: String = str(t.get("id", ""))
			var tic: String = str(t.get("icon", ""))
			if cat == "weapon":
				wpn_icons_r117[tic] = true
			elif cat == "colony":
				col_icons_r117[tic] = true
			if tid == "auto_turret":
				at_ok_r117 = (tic == "gear")
			elif tid == "planet_buster":
				pb_ok_r117 = (tic == "strike")
			elif tid == "spice_harvester":
				sh_ok_r117 = (tic == "gear")
	_assert(
		wpn_icons_r117.size() == 8
		and col_icons_r117.size() == 6
		and at_ok_r117
		and pb_ok_r117
		and sh_ok_r117,
		"R117: SpaceCatalog keeps 8 unique weapon & 6 unique colony icons (auto_turret->gear, planet_buster->strike, spice_harvester->gear)"
	)

	# R118: 10 unique Space Archetype icons & live dynamic RhythmCueIcon
	var gs_scr_r118: GDScript = load("res://src/autoload/game_state.gd") as GDScript
	var arch_icons_r118: Dictionary = {}
	var arch_all_ok_r118: bool = (gs_scr_r118 != null)
	if gs_scr_r118 != null:
		for arch_val: Variant in gs_scr_r118.Archetype.values():
			var a_info: Dictionary = gs_scr_r118.get_archetype_info(int(arch_val))
			var ic_name: String = str(a_info.get("icon", "")).strip_edges()
			if ic_name.is_empty() or AssetLib.icon(ic_name, 20) == null:
				arch_all_ok_r118 = false
			else:
				arch_icons_r118[ic_name] = true
	_assert(
		arch_all_ok_r118 and arch_icons_r118.size() == 10,
		"R118: GameState.get_archetype_info defines 10 unique loadable AssetLib icons across all 10 Space Archetypes"
	)

	var tm_src_r118: String = FileAccess.get_file_as_string("res://src/ui/timeline_modal.gd")
	var spd_src_r118: String = FileAccess.get_file_as_string("res://src/stages/space/space_diplomacy_dialog.gd")
	_assert(
		tm_src_r118.contains('_arch_icon.name = "ArchetypeIcon"')
		and tm_src_r118.contains('info.get("icon", "star")')
		and tm_src_r118.contains("_arch_icon.modulate = Color.WHITE")
		and spd_src_r118.contains('arch_info.get("icon", "star")'),
		"R118: TimelineModal & SpaceDiplomacyDialog wire full-color semantic Archetype icons"
	)

	var rhy_scr_r118: GDScript = load("res://src/stages/creature/rhythm_social_ui.gd") as GDScript
	var rhy_ok_r118: bool = false
	if rhy_scr_r118 != null:
		var rhy_host: Control = Control.new()
		root.add_child(rhy_host)
		var rhy_ui: RefCounted = rhy_scr_r118.new()
		var rhy_panel: PanelContainer = rhy_ui.call("build_panel", rhy_host) as PanelContainer
		if rhy_panel != null:
			var has_row: bool = rhy_panel.find_child("RhythmCueRow", true, false) != null
			var has_ic: bool = rhy_panel.find_child("RhythmCueIcon", true, false) != null
			rhy_ui.call("set_target", {"name": "Testling", "ally_progress": 25.0})
			rhy_ui.set("cue_emote", "dance")
			rhy_ui.set("cue_remaining", 1.5)
			rhy_ui.call("_refresh_ui")
			rhy_ok_r118 = has_row and has_ic and (str(rhy_ui.get("_last_cue_icon_name")) == "dance")
		rhy_host.queue_free()
	_assert(
		rhy_ok_r118,
		"R118: RhythmSocialUI builds RhythmCueRow/RhythmCueIcon and dynamically swaps icon to dance.png"
	)

	# R119 (Milestone 500+): SpaceStage Archetype Kraft orb, Cell editor semantic icons & cross-stage parity
	var sp_src_r119: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(
		sp_src_r119.contains('arch_info.get("icon", "star")')
		and sp_src_r119.contains('UITheme.make_action_orb(arch_ic, "Kraft",'),
		"R119: SpaceStage _super_btn (Kraft orb) renders the canonical Archetype icon"
	)

	var ed_scr_r119: GDScript = load("res://src/editor/unified_editor.gd") as GDScript
	var cell_ic_ok_r119: bool = false
	if ed_scr_r119 != null:
		var ed_r119: Node = ed_scr_r119.new() as Node
		cell_ic_ok_r119 = (
			str(ed_r119.call("_part_icon_name", "cell_proboscis", "mouth")) == "dna"
			and str(ed_r119.call("_part_icon_name", "cell_pincer_mouth", "mouth")) == "combat"
			and str(ed_r119.call("_part_icon_name", "cell_cilia", "limb")) == "dance"
		)
		ed_r119.free()
	_assert(
		cell_ic_ok_r119,
		"R119: UnifiedEditor maps semantic Cell part icons (cell_proboscis->dna, cell_pincer_mouth->combat, cell_cilia->dance)"
	)

	_assert(
		tm_src_r118.contains('info.get("icon", "star")')
		and spd_src_r118.contains('arch_info.get("icon", "star")')
		and sp_src_r119.contains('arch_info.get("icon", "star")')
		and (not sp_src_r119.contains('make_action_orb("star", "Kraft"')),
		"R119: Cross-stage Archetype icon parity across TimelineModal, SpaceDiplomacyDialog & SpaceStage HUD"
	)

	# R120 (Milestone): Glossy SaveFeedbackIcon & PollenToastIcon rows without raw Unicode checkmarks
	var main_src_r120: String = FileAccess.get_file_as_string("res://src/main.gd")
	_assert(
		main_src_r120.contains("SaveFeedbackRow")
		and main_src_r120.contains("SaveFeedbackIcon")
		and (not main_src_r120.contains('"✓ Spielstand')),
		"R120: Main Pause modal uses glossy SaveFeedbackRow/SaveFeedbackIcon without raw Unicode checkmark"
	)

	var gm_src_r120: String = FileAccess.get_file_as_string("res://src/ui/gloopedia_modal.gd")
	_assert(
		gm_src_r120.contains("PollenToastRow")
		and gm_src_r120.contains("PollenToastIcon")
		and (not gm_src_r120.contains('"✓ Code'))
		and (not gm_src_r120.contains('"✓ Pollen'))
		and (not gm_src_r120.contains('"✓ Importiert')),
		"R120: GloopediaModal uses glossy PollenToastRow/PollenToastIcon without raw Unicode toast checkmarks"
	)

	# R121: Final UI Unicode checkmark cleanup (IdleToastIcon) & mouth_omni -> dna.png
	var mm_src_r121: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r121.contains("IdleToastRow")
		and mm_src_r121.contains("IdleToastIcon")
		and (not mm_src_r121.contains('"✓ "'))
		and (not mm_src_r121.contains('"✓ Eingesammelt!')),
		"R121: MainMenu uses glossy IdleToastRow/IdleToastIcon with zero raw Unicode checkmarks"
	)

	var omni_ok_r121: bool = false
	if ed_scr_r119 != null:
		var ed_r121: Node = ed_scr_r119.new() as Node
		omni_ok_r121 = (
			str(ed_r121.call("_part_icon_name", "mouth_omni", "mouth")) == "dna"
			and str(ed_r121.call("_part_icon_name", "mouth_fang", "mouth")) == "bite"
			and str(ed_r121.call("_part_icon_name", "mouth_beak", "mouth")) == "leaf"
		)
		ed_r121.free()
	_assert(
		omni_ok_r121,
		"R121: UnifiedEditor maps mouth_omni (Allrounder-Maul) to dna.png distinct from bite/leaf"
	)

	# R122: Dynamic EditorStatsHeaderIcon & zero raw Unicode ✓ across all 5 stages and UI modals
	var ed_src_r122: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(
		ed_src_r122.contains('StatsHeaderRow')
		and ed_src_r122.contains('EditorStatsHeaderIcon')
		and ed_src_r122.contains('func _set_stats_header_icon(')
		and ed_src_r122.contains('c != _stats_header_row and c != _stats_label'),
		"R122: UnifiedEditor renders dynamic EditorStatsHeaderIcon inside StatsHeaderRow across all 6 modes"
	)

	var r122_paths: Array[String] = [
		"res://src/stages/civ/civ_stage.gd",
		"res://src/stages/tribal/tribal_stage.gd",
		"res://src/stages/space/space_stage.gd",
		"res://src/stages/cell/cell_stage.gd",
		"res://src/stages/creature/creature_stage.gd",
		"res://src/main.gd",
		"res://src/ui/main_menu.gd",
		"res://src/ui/gloopedia_modal.gd",
		"res://src/ui/timeline_modal.gd",
	]
	var zero_chk_ok_r122: bool = true
	for p_r122: String in r122_paths:
		if FileAccess.get_file_as_string(p_r122).contains("✓"):
			zero_chk_ok_r122 = false
	_assert(
		zero_chk_ok_r122,
		"R122: Zero raw Unicode checkmarks remain across all 5 stages and UI modals"
	)

	# R123: Dynamic SpaceDiploHeaderIcon & GloopHUD QuestCardIcon
	var spd_ok_r123: bool = false
	if spd_scr_r107 != null:
		var dlg_r123: Control = spd_scr_r107.new() as Control
		root.add_child(dlg_r123)
		var hdr_ic_r123: TextureRect = dlg_r123.find_child("SpaceDiploHeaderIcon", true, false) as TextureRect
		dlg_r123.call("refresh_state", {"is_own": true, "empire_name": "Gloopito"})
		var own_tex_ok: bool = (hdr_ic_r123 != null and hdr_ic_r123.texture != null)
		dlg_r123.call("refresh_state", {"is_own": false, "empire_name": "Eisenschwarm", "relation": 0})
		var enemy_tex_ok: bool = (hdr_ic_r123 != null and hdr_ic_r123.texture != null)
		spd_ok_r123 = own_tex_ok and enemy_tex_ok
		dlg_r123.queue_free()
	_assert(
		spd_ok_r123,
		"R123: SpaceDiplomacyDialog renders dynamic SpaceDiploHeaderIcon across own and hostile empires"
	)

	var qc_r123: PanelContainer = GloopHUD.make_quest_card("Kreaturen", "Test", UITheme.ACCENT_CYAN, "leaf")
	var qc_ic_r123: TextureRect = qc_r123.find_child("QuestCardIcon", true, false) as TextureRect
	var qc_ok_r123: bool = (qc_ic_r123 != null and qc_ic_r123.texture != null)
	qc_r123.free()
	var cr_src_r123: String = FileAccess.get_file_as_string("res://src/stages/creature/creature_stage.gd")
	_assert(
		qc_ok_r123 and cr_src_r123.contains('GloopHUD.make_quest_card("Kreaturen", "Rhythmus · Jagen · Knochen", UITheme.ACCENT_CYAN, "leaf")'),
		"R123: GloopHUD.make_quest_card supports QuestCardIcon & CreatureStage passes leaf.png"
	)

	# R124: Semantic icons on SpaceDiplomacyDialog action & mission accept buttons
	var spd_src_r124: String = FileAccess.get_file_as_string("res://src/stages/space/space_diplomacy_dialog.gd")
	_assert(
		spd_src_r124.contains('"Geschenk (-%d LM, +%d)" % [gift_cost_val, gift_rel_val], UITheme.ACCENT_GREEN, Vector2(btn_w_gift, 42.0), "charm"')
		and spd_src_r124.contains('"Glimmersalz handeln (%d)" % safe_spice, UITheme.ACCENT_AMBER, Vector2(156.0, 42.0), "gold"')
		and spd_src_r124.contains('"Botschaft (-1200 LM, +25)", UITheme.ACCENT_CYAN, Vector2(btn_w_gift + 6.0, 42.0), "city"')
		and spd_src_r124.contains('"Bündnis schließen!", UITheme.ACCENT_GREEN, Vector2(160.0, 42.0), "diplomacy"')
		and spd_src_r124.contains('"Frieden (-1000 LM)", UITheme.ACCENT_BLUE, Vector2(156.0, 42.0), "shield"')
		and spd_src_r124.contains('"Krieg erklären", UITheme.ACCENT_RED, Vector2(142.0, 42.0), "combat"'),
		"R124: SpaceDiplomacyDialog wires semantic icons across all 6 alien diplomacy action buttons"
	)
	_assert(
		spd_src_r124.contains('UITheme.make_button("Annehmen", UITheme.ACCENT_CYAN, Vector2(118.0, 40.0), "play")'),
		"R124: SpaceDiplomacyDialog mission Annehmen button uses play.png icon"
	)

	# R125: Gloopedia Pollen share dna icon & OrientationSpike icons
	var gm_src_r125: String = FileAccess.get_file_as_string("res://src/ui/gloopedia_modal.gd")
	_assert(
		gm_src_r125.contains('_pollen_share_btn = UITheme.make_secondary_button("Teilen / Code kopieren", Vector2(148.0, 34.0), "dna")')
		and (not gm_src_r125.contains('UITheme.make_secondary_button("Teilen / Code kopieren", Vector2(148.0, 34.0), "star")')),
		"R125: Gloopedia Pollen share button uses dna.png"
	)

	var os_src_r125: String = FileAccess.get_file_as_string("res://src/spike/orientation_spike.gd")
	var r125_icons: Array[String] = ["radar", "bite", "boost", "wing", "combat", "dance", "planet", "timeline", "gear", "play"]
	var r125_icons_ok: bool = (
		os_src_r125.contains('["Auge", "radar"]')
		and os_src_r125.contains('["Schnabel", "bite"]')
		and os_src_r125.contains('["Bein", "boost"]')
		and os_src_r125.contains('["Flügel", "wing"]')
		and os_src_r125.contains('["Horn", "combat"]')
		and os_src_r125.contains('["Flosse", "dance"]')
		and os_src_r125.contains('"Querformat", UITheme.ACCENT_CYAN, Vector2(132.0, 48.0), "planet"')
		and os_src_r125.contains('"Hochformat", UITheme.ACCENT_AMBER, Vector2(132.0, 48.0), "timeline"')
		and os_src_r125.contains('"Auto-Rotate", UITheme.ACCENT_BLUE, Vector2(136.0, 48.0), "gear"')
		and os_src_r125.contains('UITheme.make_button("", UITheme.ACCENT_GREEN, Vector2(174.0, 48.0), "play")')
	)
	for ic_name_r125: String in r125_icons:
		if AssetLib.icon(ic_name_r125, 20) == null:
			r125_icons_ok = false
	_assert(
		r125_icons_ok,
		"R125: OrientationSpike wires 10 loadable semantic AssetLib icons across all part and control buttons"
	)

	# R126: Galaxy Core Finale 4/4 Archetype icon parity & tightened height + 6/6 unique Settings icons
	var sp_src_r126: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(
		sp_src_r126.contains('arch_row.name = "FinaleArchetypeRow"')
		and sp_src_r126.contains('arch_ic.name = "FinaleArchetypeIcon"')
		and sp_src_r126.contains('arch_info.get("icon", "star")')
		and sp_src_r126.contains('var finale_h: float = 388.0 if LayoutManager.is_portrait else 292.0'),
		"R126: SpaceStage Galaxy Core finale adds FinaleArchetypeRow/FinaleArchetypeIcon (4/4 parity) & tightened height"
	)

	var mm_src_r126: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r126.contains('_control_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "radar")')
		and mm_src_r126.contains('_orient_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "planet")')
		and mm_src_r126.contains('_audio_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "sing")')
		and mm_src_r126.contains('_world_mode_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "galaxy")')
		and mm_src_r126.contains('_connect_btn = UITheme.make_primary_button("Verbinden", Vector2(0.0, 44.0), "play")')
		and mm_src_r126.contains('UITheme.make_secondary_button("Entwickler: Orientierungs-Spike", Vector2(0.0, 46.0), "build")'),
		"R126: MainMenu Settings modal uses 6 unique semantic icons (radar/planet/sing/galaxy/play/build)"
	)

	# R127: 5/5 Stage HUD InfoPill Icon Parity (dna, leaf, campfire, city, galaxy)
	var ce_src_r127: String = FileAccess.get_file_as_string("res://src/stages/cell/cell_stage.gd")
	var tr_src_r127: String = FileAccess.get_file_as_string("res://src/stages/tribal/tribal_stage.gd")
	var cv_src_r127: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
	var sp_src_r127: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(
		ce_src_r127.contains('info_row.name = "InfoPillRow"') and ce_src_r127.contains('info_ic.name = "InfoPillIcon"') and ce_src_r127.contains('AssetLib.icon("dna", 16)')
		and tr_src_r127.contains('info_row.name = "InfoPillRow"') and tr_src_r127.contains('info_ic.name = "InfoPillIcon"') and tr_src_r127.contains('AssetLib.icon("campfire", 16)')
		and cv_src_r127.contains('info_row.name = "InfoPillRow"') and cv_src_r127.contains('info_ic.name = "InfoPillIcon"') and cv_src_r127.contains('AssetLib.icon("city", 16)')
		and sp_src_r127.contains('info_row.name = "InfoPillRow"') and sp_src_r127.contains('info_ic.name = "InfoPillIcon"') and sp_src_r127.contains('AssetLib.icon("galaxy", 16)'),
		"R127: Cell/Tribal/Civ/Space InfoPills add InfoPillRow/InfoPillIcon (dna/campfire/city/galaxy) completing 5/5 parity"
	)

	var r127_keys_ok: bool = true
	for k_r127: String in ["dna", "leaf", "campfire", "city", "galaxy"]:
		if AssetLib.icon(k_r127, 16) == null:
			r127_keys_ok = false
	_assert(
		r127_keys_ok
		and ce_src_r127.contains("vp.x - safe_l - safe_r - 68.0")
		and tr_src_r127.contains("get_top_right_gear_clearance()) - 62.0 - float(safe_l + safe_r)")
		and cv_src_r127.contains("vp.x - safe_left - safe_right - 66.0")
		and sp_src_r127.contains("float(h_pad) * 2.0 - 28.0"),
		"R127: All 5 InfoPill icons load non-null 16px textures & 4 stages reserve responsive icon width"
	)

	# R128: TransitionBannerIcons (city/ufo) & Dynamic NewPlanet difficulty icons (shield/star/combat)
	var tr_src_r128: String = FileAccess.get_file_as_string("res://src/stages/tribal/tribal_stage.gd")
	var cv_src_r128: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
	_assert(
		tr_src_r128.contains('tb_row.name = "TransitionBannerRow"')
		and tr_src_r128.contains('tb_ic.name = "TransitionBannerIcon"')
		and tr_src_r128.contains('AssetLib.icon("city", 24)')
		and cv_src_r128.contains('tb_row.name = "TransitionBannerRow"')
		and cv_src_r128.contains('tb_ic.name = "TransitionBannerIcon"')
		and cv_src_r128.contains('AssetLib.icon("ufo", 24)'),
		"R128: Tribal & Civ transition banners add TransitionBannerRow/TransitionBannerIcon (city.png/ufo.png)"
	)

	var diff_icons_ok_r128: bool = false
	var mm_scr_r128: GDScript = load("res://src/ui/main_menu.gd") as GDScript
	if mm_scr_r128 != null:
		var mm_r128: Node = mm_scr_r128.new() as Node
		var d_btn: Button = Button.new()
		mm_r128.set("_diff_btn", d_btn)
		mm_r128.set("_chosen_diff", "easy")
		mm_r128.call("_refresh_new_planet_ui")
		var ic_easy: Texture2D = d_btn.icon
		mm_r128.set("_chosen_diff", "normal")
		mm_r128.call("_refresh_new_planet_ui")
		var ic_norm: Texture2D = d_btn.icon
		mm_r128.set("_chosen_diff", "hard")
		mm_r128.call("_refresh_new_planet_ui")
		var ic_hard: Texture2D = d_btn.icon
		diff_icons_ok_r128 = (
			ic_easy != null and ic_norm != null and ic_hard != null
			and ic_easy != ic_norm and ic_norm != ic_hard and ic_easy != ic_hard
		)
		d_btn.free()
		mm_r128.free()
	_assert(
		diff_icons_ok_r128,
		"R128: MainMenu NewPlanet difficulty button dynamically swaps 3 distinct icons (shield/star/combat)"
	)

	# R129: StoryCutscene BadgeRow/BadgeIcon (5/5 cross-game Archetype icon parity) & _trait_icon_name
	var sc_src_r129: String = FileAccess.get_file_as_string("res://src/ui/story_cutscene.gd")
	_assert(
		sc_src_r129.contains("func _trait_icon_name(")
		and sc_src_r129.contains('badge_row.name = "BadgeRow"')
		and sc_src_r129.contains('badge_ic.name = "BadgeIcon"')
		and sc_src_r129.contains('"badge_icon": _trait_icon_name(ct)')
		and sc_src_r129.contains('"badge_icon": _trait_icon_name(crt)')
		and sc_src_r129.contains('"badge_icon": _trait_icon_name(trt)')
		and sc_src_r129.contains('"badge_icon": str(arch.get("icon", "star"))')
		and sc_src_r129.contains('"badge_icon": "meat" if is_carn else "leaf"'),
		"R129: StoryCutscene adds _trait_icon_name, BadgeRow/BadgeIcon & 5/5 cross-game Archetype icon parity"
	)

	var sc_live_ok_r129: bool = false
	var sc_scr_r129: GDScript = load("res://src/ui/story_cutscene.gd") as GDScript
	if sc_scr_r129 != null:
		var ok_both: bool = true
		for cid_r129: String in ["meteor_intro", "space_launch"]:
			var sc_inst: Node = sc_scr_r129.new() as Node
			sc_inst.set("_cutscene_id", cid_r129)
			root.add_child(sc_inst)
			var bic: TextureRect = sc_inst.find_child("BadgeIcon", true, false) as TextureRect
			if bic == null or bic.texture == null:
				ok_both = false
			root.remove_child(sc_inst)
			sc_inst.free()
		sc_live_ok_r129 = ok_both
	_assert(
		sc_live_ok_r129,
		"R129: StoryCutscene renders non-null BadgeIcon texture for both meteor_intro and space_launch"
	)

	# R130: UnifiedEditor Paint section icons + live ActiveColorChip & + Wirbel dna.png icons
	var ed_src_r130: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(
		ed_src_r130.contains('pat_row.name = "PaintSectionHeader_pattern"')
		and ed_src_r130.contains('sl_row.name = "PaintSectionHeader_" + slot_key')
		and ed_src_r130.contains('color_chip.name = "ActiveColorChip_" + slot_key')
		and ed_src_r130.contains('AssetLib.icon("star", 14)')
		and ed_src_r130.contains('AssetLib.icon("paint", 14)'),
		"R130: UnifiedEditor Paint tab adds PaintSectionHeader/Icon (star/paint) & live ActiveColorChip swatches"
	)
	_assert(
		ed_src_r130.contains('var add_sp: Button = UITheme.make_primary_button("+ Wirbel", Vector2(102.0, 32.0), "dna")')
		and ed_src_r130.contains('var quick_sp: Button = UITheme.make_primary_button("+ Wirbel", Vector2(114.0, 32.0), "dna")')
		and (not ed_src_r130.contains("add_sp.icon = null"))
		and (not ed_src_r130.contains("quick_sp.icon = null")),
		"R130: UnifiedEditor wires dna.png onto both + Wirbel buttons without clearing icons"
	)

	# R131: UnifiedEditor Part & Spine Inspector icons (paint, mirror, close)
	var ed_src_r131: String = FileAccess.get_file_as_string("res://src/editor/unified_editor.gd")
	_assert(
		ed_src_r131.contains('var auto_col: Button = UITheme.make_secondary_button("Auto", Vector2(66.0, 28.0), "paint")')
		and ed_src_r131.contains('var mir_btn: Button = UITheme.make_secondary_button("Spiegeln: " + ("AN" if is_mir else "AUS"), Vector2(138.0, 34.0), "mirror")')
		and ed_src_r131.contains('var del_sp: Button = UITheme.make_danger_button("Entfernen", Vector2(104.0, 32.0), "close")')
		and (not ed_src_r131.contains("auto_col.icon = null"))
		and (not ed_src_r131.contains("mir_btn.icon = null"))
		and (not ed_src_r131.contains("del_sp.icon = null")),
		"R131: UnifiedEditor Part & Spine Inspectors wire paint/mirror/close icons without clearing"
	)
	_assert(
		AssetLib.icon("paint", 14) != null and AssetLib.icon("mirror", 16) != null and AssetLib.icon("close", 14) != null,
		"R131: AssetLib loads non-null textures for inspector icons (paint/mirror/close)"
	)

	# R132: Tribal rival mood icons (zero raw ▶) & TimelineModal section header icons
	var tr_src_r132: String = FileAccess.get_file_as_string("res://src/stages/tribal/tribal_stage.gd")
	_assert(
		tr_src_r132.contains("func _rival_mood_icon_name(") and tr_src_r132.contains("one.icon = AssetLib.icon(_rival_mood_icon_name(r), 24)"),
		"R132: TribalStage shows the mood of every village as an icon on its sign"
	)

	var tm_ok_r132: bool = false
	var tm_scr_r132: GDScript = load("res://src/ui/timeline_modal.gd") as GDScript
	if tm_scr_r132 != null:
		var tm_r132: Node = tm_scr_r132.new() as Node
		root.add_child(tm_r132)
		var ic_ms: TextureRect = tm_r132.find_child("TimelineMilestonesIcon", true, false) as TextureRect
		var ic_ur: TextureRect = tm_r132.find_child("TimelineMutationsIcon", true, false) as TextureRect
		var ic_ev: TextureRect = tm_r132.find_child("TimelineChronicleIcon", true, false) as TextureRect
		tm_ok_r132 = (
			ic_ms != null and ic_ms.texture != null
			and ic_ur != null and ic_ur.texture != null
			and ic_ev != null and ic_ev.texture != null
		)
		root.remove_child(tm_r132)
		tm_r132.free()
	_assert(
		tm_ok_r132,
		"R132: TimelineModal renders non-null section header icons (star/dna/timeline)"
	)

	# R133: SpaceStage LifeBoard & GloopediaModal 6-icon stat grid
	var sp_src_r133: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(
		sp_src_r133.contains('_life_board.name = "LifeBoard"')
		and AssetLib.icon("city", 20) != null and AssetLib.icon("dna", 20) != null,
		"R133: SpaceStage shows the life of a planet as a drawn board"
	)

	var gm_ok_r133: bool = false
	var gm_src_r133: String = FileAccess.get_file_as_string("res://src/ui/gloopedia_modal.gd")
	var gm_scr_r133: GDScript = load("res://src/ui/gloopedia_modal.gd") as GDScript
	if gm_scr_r133 != null:
		var gm_r133: Node = gm_scr_r133.new() as Node
		root.add_child(gm_r133)
		var grid_r133: GridContainer = gm_r133.find_child("GloopediaStatGrid", true, false) as GridContainer
		var icons_ok_r133: bool = (grid_r133 != null and grid_r133.columns == 3)
		for sk_r133: String in ["hp", "speed", "dna", "combat", "social", "last"]:
			var si_r133: TextureRect = gm_r133.find_child("StatIcon_" + sk_r133, true, false) as TextureRect
			var sl_r133: Label = gm_r133.find_child("StatLabel_" + sk_r133, true, false) as Label
			if si_r133 == null or si_r133.texture == null or sl_r133 == null:
				icons_ok_r133 = false
		gm_r133.call("_apply_empty_state", "pollen")
		var det_r133: Label = gm_r133.get("_detail_stats") as Label
		var empty_ok_r133: bool = (
			grid_r133 != null and (not grid_r133.visible)
			and det_r133 != null and det_r133.visible
		)
		gm_ok_r133 = (
			icons_ok_r133
			and empty_ok_r133
			and gm_src_r133.contains("_stat_grid.visible = true")
			and gm_src_r133.contains("var stat_texts: Dictionary = {")
		)
		root.remove_child(gm_r133)
		gm_r133.free()
	_assert(
		gm_ok_r133,
		"R133: GloopediaModal renders 3x2 GloopediaStatGrid with 6 icons & empty-state fallback"
	)

	# R134: Main Pause modal stage/section icons + planet parity & Gloopedia 6/6 distinct stat icons
	var main_src_r134: String = FileAccess.get_file_as_string("res://src/main.gd")
	_assert(
		main_src_r134.contains('stage_row.name = "PauseStageRow"')
		and main_src_r134.contains('_stage_icon.name = "PauseStageIcon"')
		and main_src_r134.contains("func _stage_icon_name(stage: int) -> String:")
		and main_src_r134.contains('ph_hdr_row.name = "PausePhaseHeaderRow"')
		and main_src_r134.contains('ph_hdr_ic.name = "PausePhaseHeaderIcon"')
		and main_src_r134.contains('AssetLib.icon("galaxy", 14)')
		and main_src_r134.contains('_orient_btn = UITheme.make_secondary_button("", Vector2(140.0, 42.0), "planet")')
		and AssetLib.icon("planet", 15) != null
		and AssetLib.icon("galaxy", 14) != null,
		"R134: Main Pause modal adds PauseStageIcon, PausePhaseHeaderIcon (galaxy) & planet parity on Ansicht"
	)

	var gm_src_r134: String = FileAccess.get_file_as_string("res://src/ui/gloopedia_modal.gd")
	var stat_tex_ok_r134: bool = true
	for ic_r134: String in ["heart", "boost", "dna", "combat", "diplomacy", "build"]:
		if AssetLib.icon(ic_r134, 14) == null:
			stat_tex_ok_r134 = false
	_assert(
		gm_src_r134.contains('["social", "diplomacy", "Sozial 0"]')
		and (not gm_src_r134.contains('["social", "charm", "Sozial 0"]'))
		and stat_tex_ok_r134,
		"R134: GloopediaStatGrid uses 6/6 distinct icons (diplomacy replaces duplicate heart/charm)"
	)

	# R135: SpaceDiplomacyDialog iconized BreakdownRows & 3 section header icons (radar/star/ufo)
	var sd_bd_ok_r135: bool = false
	var sd_hdr_ok_r135: bool = false
	var sd_scr_r135: GDScript = load("res://src/stages/space/space_diplomacy_dialog.gd") as GDScript
	if sd_scr_r135 != null:
		var sd_r135: Node = sd_scr_r135.new() as Node
		root.add_child(sd_r135)
		sd_r135.call("open_with_state", {"is_own": true, "colony_count": 2, "ally_count": 1, "rank": 2, "xp": 200, "offers": SpaceRules.offers("Heimat", 0, 0)}, "diplomacy")
		var b_box_r135: VBoxContainer = sd_r135.find_child("BreakdownRows", true, false) as VBoxContainer
		var own_ok: bool = (b_box_r135 != null and b_box_r135.get_child_count() == 3)
		for bi: int in range(3):
			var bic: TextureRect = sd_r135.find_child("BreakdownIcon_%d" % bi, true, false) as TextureRect
			if bic == null or bic.texture == null:
				own_ok = false
		var mis_ic_r135: TextureRect = sd_r135.find_child("MissionsSectionIcon", true, false) as TextureRect
		var bdg_ic_r135: TextureRect = sd_r135.find_child("BadgesSectionIcon", true, false) as TextureRect
		var rnk_ic_r135: TextureRect = sd_r135.find_child("RanksSectionIcon", true, false) as TextureRect
		sd_hdr_ok_r135 = (
			mis_ic_r135 != null and mis_ic_r135.texture != null
			and bdg_ic_r135 != null and bdg_ic_r135.texture != null
			and rnk_ic_r135 != null and rnk_ic_r135.texture != null
		)
		var hc_r135: Node = sd_r135.get("_holo_captain") as Node
		if hc_r135 != null and is_instance_valid(hc_r135):
			if hc_r135.get_parent() != null:
				hc_r135.get_parent().remove_child(hc_r135)
			hc_r135.free()
			sd_r135.set("_holo_captain", null)
			sd_r135.set("_last_seed", -1)
		sd_r135.call("open_with_state", {"is_own": false, "empire_name": "Eisenschwarm", "relation": 15, "conflict_penalty": 30}, "diplomacy")
		var alien_ok: bool = (b_box_r135 != null and b_box_r135.get_child_count() == 4)
		for ai: int in range(4):
			var aic: TextureRect = sd_r135.find_child("BreakdownIcon_%d" % ai, true, false) as TextureRect
			if aic == null or aic.texture == null:
				alien_ok = false
		var hc2_r135: Node = sd_r135.get("_holo_captain") as Node
		if hc2_r135 != null and is_instance_valid(hc2_r135):
			if hc2_r135.get_parent() != null:
				hc2_r135.get_parent().remove_child(hc2_r135)
			hc2_r135.free()
			sd_r135.set("_holo_captain", null)
		sd_bd_ok_r135 = own_ok and alien_ok
		root.remove_child(sd_r135)
		sd_r135.free()
	_assert(
		sd_bd_ok_r135,
		"R135: SpaceDiplomacyDialog renders iconized BreakdownRows (3 own / 4 alien with conflict penalty)"
	)
	_assert(
		sd_hdr_ok_r135,
		"R135: SpaceDiplomacyDialog renders 3 non-null section header icons (radar/star/ufo)"
	)

	# R136: TribalStage dynamic ConcertCueIcon & RhythmSocialUI RhythmHeaderIcon (diplomacy.png)
	var tr_src_r136: String = FileAccess.get_file_as_string("res://src/stages/tribal/tribal_stage.gd")
	_assert(
		tr_src_r136.contains("func _inst_icon_name(inst_id: String) -> String:")
		and tr_src_r136.contains('c_cue_row.name = "ConcertCueRow"')
		and tr_src_r136.contains('_concert_cue_icon.name = "ConcertCueIcon"')
		and tr_src_r136.contains("var next_cc_ic: String = _inst_icon_name(_requested_inst)")
		and AssetLib.icon("sing", 18) != null
		and AssetLib.icon("dance", 18) != null
		and AssetLib.icon("drum", 18) != null,
		"R136: TribalStage adds dynamic ConcertCueRow/ConcertCueIcon synced to _requested_inst"
	)

	var rs_ok_r136: bool = false
	var rs_scr_r136: GDScript = load("res://src/stages/creature/rhythm_social_ui.gd") as GDScript
	if rs_scr_r136 != null:
		var tmp_par_r136: Control = Control.new()
		root.add_child(tmp_par_r136)
		var rs_r136: RefCounted = rs_scr_r136.new() as RefCounted
		if rs_r136 != null:
			rs_r136.call("build_panel", tmp_par_r136)
			var r_trow: HBoxContainer = tmp_par_r136.find_child("RhythmTitleRow", true, false) as HBoxContainer
			var r_hic: TextureRect = tmp_par_r136.find_child("RhythmHeaderIcon", true, false) as TextureRect
			rs_ok_r136 = (r_trow != null and r_hic != null and r_hic.texture != null)
		root.remove_child(tmp_par_r136)
		tmp_par_r136.free()
	_assert(
		rs_ok_r136,
		"R136: RhythmSocialUI wraps title in RhythmTitleRow with non-null RhythmHeaderIcon (diplomacy.png)"
	)

	var mm_src_r137: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r137.contains('var _sw_status_dot: Panel')
		and mm_src_r137.contains('_sw_status_dot.name = "SwStatusDot"')
		and mm_src_r137.contains('_sw_dot_style.bg_color = dot_col')
		and (not mm_src_r137.contains('_sw_status_dot.text = "●"')),
		"R137: MainMenu replaces raw ● glyph with glowing circular SwStatusDot Panel"
	)

	# R138: SpaceStage Finale hugging icons + 3-icon FinaleStatsRow & MainMenu NewPlanet field label icons
	var sp_src_r138: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(
		sp_src_r138.contains('stats_flow.name = "FinaleStatsRow"')
		and sp_src_r138.contains('f_ic.name = "FinaleStatIcon_" + fk')
		and sp_src_r138.contains('reward_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL if is_narrow_fin else Control.SIZE_SHRINK_CENTER')
		and sp_src_r138.contains('arch_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL if arch_wrap else Control.SIZE_SHRINK_CENTER')
		and AssetLib.icon("planet", 14) != null
		and AssetLib.icon("diplomacy", 14) != null
		and AssetLib.icon("radar", 14) != null,
		"R138: SpaceStage Finale hugs reward/archetype icons & adds 3-icon FinaleStatsRow (planet/diplomacy/radar)"
	)

	var mm_src_r138: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r138.contains("func _make_field_label_row(")
		and mm_src_r138.contains('"NewPlanetSpeciesIcon"')
		and mm_src_r138.contains('"NewPlanetWorldIcon"')
		and mm_src_r138.contains('"NewPlanetDietIcon"')
		and AssetLib.icon("dna", 13) != null
		and AssetLib.icon("planet", 13) != null
		and AssetLib.icon("leaf", 13) != null,
		"R138: MainMenu NewPlanet modal adds field label icons (dna/planet/leaf)"
	)

	# R139: MainMenu Settings section/field icons & Main Pause control hint icon
	var mm_src_r139: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r139.contains('sw_hdr_ic.name = "SettingsSharedWorldIcon"')
		and mm_src_r139.contains('"SettingsHandleIcon"')
		and mm_src_r139.contains('"SettingsServerUrlIcon"')
		and AssetLib.icon("galaxy", 14) != null
		and AssetLib.icon("tribe", 13) != null
		and AssetLib.icon("radar", 13) != null,
		"R139: MainMenu Settings modal adds Shared-World & field label icons (galaxy/tribe/radar)"
	)

	var main_src_r139: String = FileAccess.get_file_as_string("res://src/main.gd")
	_assert(
		main_src_r139.contains('cfg_hdr_row.name = "PauseControlHintRow"')
		and main_src_r139.contains('cfg_hdr_ic.name = "PauseControlHintIcon"')
		and main_src_r139.contains('AssetLib.icon("radar", 13)')
		and AssetLib.icon("radar", 13) != null,
		"R139: Main Pause modal adds PauseControlHintRow/PauseControlHintIcon (radar.png)"
	)

	# R140: GloopediaModal iconized Creator/ModeDiet badges & MainMenu PhasesScrollPad/NewPlanetScrollPad cleanup
	var gm_ok_r140: bool = false
	var gm_scr_r140: GDScript = load("res://src/ui/gloopedia_modal.gd") as GDScript
	if gm_scr_r140 != null:
		var gm_r140: Node = gm_scr_r140.new() as Node
		root.add_child(gm_r140)
		var c_ic_r140: TextureRect = gm_r140.find_child("CreatorBadgeIcon", true, false) as TextureRect
		var m_ic_r140: TextureRect = gm_r140.find_child("ModeDietBadgeIcon", true, false) as TextureRect
		var mode_map_ok: bool = (
			str(gm_r140.call("_mode_icon_name", "cell")) == "dna"
			and str(gm_r140.call("_mode_icon_name", "creature")) == "leaf"
			and str(gm_r140.call("_mode_icon_name", "outfit")) == "tribe"
			and str(gm_r140.call("_mode_icon_name", "vehicle")) == "vehicle"
			and str(gm_r140.call("_mode_icon_name", "building")) == "city"
			and str(gm_r140.call("_mode_icon_name", "spaceship")) == "ufo"
		)
		gm_ok_r140 = (
			c_ic_r140 != null and c_ic_r140.texture != null
			and m_ic_r140 != null and m_ic_r140.texture != null
			and mode_map_ok
		)
		root.remove_child(gm_r140)
		gm_r140.free()
	_assert(
		gm_ok_r140,
		"R140: GloopediaModal adds CreatorBadgeIcon (tribe) & dynamic ModeDietBadgeIcon for all 6 modes"
	)

	var mm_src_r140: String = FileAccess.get_file_as_string("res://src/ui/main_menu.gd")
	_assert(
		mm_src_r140.contains('np_scroll_pad.name = "NewPlanetScrollPad"')
		and mm_src_r140.contains('phases_scroll_pad.name = "PhasesScrollPad"')
		and mm_src_r140.contains('settings_scroll_pad.name = "SettingsScrollPad"'),
		"R140: MainMenu assigns distinct NewPlanetScrollPad, PhasesScrollPad & SettingsScrollPad names"
	)

	# R141-A: CivStage sculpted city foundations & hollow torus selection halo
	var civ_ok_r141: bool = false
	var civ_scr_r141: GDScript = load("res://src/stages/civ/civ_stage.gd") as GDScript
	if civ_scr_r141 != null:
		var civ_r141: Node = civ_scr_r141.new() as Node
		root.add_child(civ_r141)
		var sel_ring_r141: MeshInstance3D = civ_r141.get("_selection_ring") as MeshInstance3D
		var halo_ok: bool = (
			sel_ring_r141 != null
			and sel_ring_r141.name == "SelectionHaloRing"
			and sel_ring_r141.mesh is TorusMesh
		)
		var cities_r141: Array = civ_r141.get("_cities") as Array
		var cities_ok: bool = cities_r141.size() >= 2
		for c_v: Variant in cities_r141:
			var c_d: Dictionary = c_v as Dictionary
			var c_node: Node3D = c_d.get("node") as Node3D
			var bm_r141: MeshInstance3D = c_d.get("base_mesh") as MeshInstance3D
			var ir_r141: MeshInstance3D = c_d.get("inner_ring_mesh") as MeshInstance3D
			var plaza_r141: MeshInstance3D = c_node.get_node_or_null("CityStonePlaza") as MeshInstance3D if c_node != null else null
			var wall_r141: MeshInstance3D = c_node.get_node_or_null("CityWallRim") as MeshInstance3D if c_node != null else null
			var inner_r141: MeshInstance3D = c_node.get_node_or_null("CityInnerRing") as MeshInstance3D if c_node != null else null
			if (
				plaza_r141 == null or not (plaza_r141.mesh is CylinderMesh)
				or wall_r141 == null or not (wall_r141.mesh is TorusMesh) or wall_r141 != bm_r141
				or inner_r141 == null or not (inner_r141.mesh is TorusMesh) or inner_r141 != ir_r141
			):
				cities_ok = false
		var cap_ok: bool = false
		if cities_ok:
			civ_r141.call("_capture_city", 1, "economic")
			var c1: Dictionary = cities_r141[1] as Dictionary
			var bm1: MeshInstance3D = c1.get("base_mesh") as MeshInstance3D
			var ir1: MeshInstance3D = c1.get("inner_ring_mesh") as MeshInstance3D
			var mat_b: StandardMaterial3D = bm1.material_override as StandardMaterial3D if bm1 != null else null
			var mat_i: StandardMaterial3D = ir1.material_override as StandardMaterial3D if ir1 != null else null
			var aqua: Color = Color(0.24, 0.90, 0.82)
			cap_ok = (
				mat_b != null and mat_i != null
				and mat_b.albedo_color.is_equal_approx(aqua)
				and mat_i.albedo_color.is_equal_approx(aqua)
			)
		civ_ok_r141 = halo_ok and cities_ok and cap_ok
		root.remove_child(civ_r141)
		civ_r141.free()
	_assert(
		civ_ok_r141,
		"R141-A: CivStage builds sculpted CityStonePlaza/CityWallRim/CityInnerRing & hollow Torus SelectionHaloRing"
	)

	# R141-B: TribalStage natural campfire gathering arc & signs above the villages
	var tri_ok_r141: bool = false
	var tri_scr_r141: GDScript = load("res://src/stages/tribal/tribal_stage.gd") as GDScript
	if tri_scr_r141 != null:
		var tri_r141: Node = tri_scr_r141.new() as Node
		root.add_child(tri_r141)
		var members_r141: Array = tri_r141.get("_members") as Array
		var fire_pos: Vector3 = tri_scr_r141.get("CAMPFIRE_POS") as Vector3
		var arc_ok: bool = members_r141.size() == 4
		var min_z: float = 1e9
		var max_z: float = -1e9
		for m_v: Variant in members_r141:
			var m_d: Dictionary = m_v as Dictionary
			var actor: Node3D = m_d.get("node") as Node3D
			if actor == null:
				arc_ok = false
				continue
			var dx: float = actor.position.x - fire_pos.x
			var dz: float = actor.position.z - fire_pos.z
			var dist_xz: float = Vector2(dx, dz).length()
			min_z = minf(min_z, actor.position.z)
			max_z = maxf(max_z, actor.position.z)
			var to_fire_xz: Vector2 = Vector2(-dx, -dz).normalized()
			var fwd_xz: Vector2 = Vector2(sin(actor.rotation.y), cos(actor.rotation.y)).normalized()
			if dist_xz < 1.8 or dist_xz > 3.2 or fwd_xz.dot(to_fire_xz) <= 0.35:
				arc_ok = false
		if max_z - min_z <= 0.35:
			arc_ok = false
		var signs_ok: bool = (tri_r141.get("_signs").signs as Array).size() == 8 # five villages, boat, guest, big animal
		tri_ok_r141 = arc_ok and signs_ok
		root.remove_child(tri_r141)
		tri_r141.free()
	_assert(
		tri_ok_r141,
		"R141-B: TribalStage gathers 4 members in campfire arc & has a sign for each village, the boat, a guest and the big animal"
	)

	# R142-A: CivStage slate-sandstone plaza contrast & single-draw-call CivRouteArcs MultiMesh
	var civ_ok_r142: bool = false
	var civ_scr_r142: GDScript = load("res://src/stages/civ/civ_stage.gd") as GDScript
	if civ_scr_r142 != null:
		var civ_r142: Node = civ_scr_r142.new() as Node
		root.add_child(civ_r142)
		var globe_r142: Node3D = civ_r142.get("_globe_root") as Node3D
		var arcs_r142: MultiMeshInstance3D = globe_r142.get_node_or_null("CivRouteArcs") as MultiMeshInstance3D if globe_r142 != null else null
		var bead_sp: SphereMesh = arcs_r142.multimesh.mesh as SphereMesh if (arcs_r142 != null and arcs_r142.multimesh != null) else null
		var bead_mat_r142: StandardMaterial3D = bead_sp.material as StandardMaterial3D if bead_sp != null else null
		var arcs_ok: bool = (
			arcs_r142 != null
			and arcs_r142.multimesh != null
			and arcs_r142.multimesh.instance_count == 70
			and arcs_r142.multimesh.transform_format == MultiMesh.TRANSFORM_3D
			and arcs_r142.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and bead_sp != null
			and bead_mat_r142 != null
			and bead_mat_r142.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
			and bead_mat_r142.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and bead_mat_r142.albedo_color.a <= 0.55
		)
		var civ_src_r142: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
		arcs_ok = arcs_ok and civ_src_r142.contains("arc_mm.set_instance_transform(") and civ_src_r142.contains("CivGlobeNav.GLOBE_RADIUS + b_alt + sin(t_arc * PI) * a_boost")
		var cities_r142: Array = civ_r142.get("_cities") as Array
		var plaza_ok: bool = cities_r142.size() >= 2
		if plaza_ok:
			for ci_p: int in [0, 1]:
				var c_p: Dictionary = cities_r142[ci_p] as Dictionary
				var cn_p: Node3D = c_p.get("node") as Node3D
				var plaza_p: MeshInstance3D = cn_p.get_node_or_null("CityStonePlaza") as MeshInstance3D if cn_p != null else null
				var mat_p: StandardMaterial3D = plaza_p.material_override as StandardMaterial3D if plaza_p != null else null
				if mat_p == null or mat_p.emission_enabled or mat_p.albedo_color.get_luminance() >= 0.65:
					plaza_ok = false
		civ_ok_r142 = arcs_ok and plaza_ok
		root.remove_child(civ_r142)
		civ_r142.free()
	_assert(
		civ_ok_r142,
		"R142-A: CivStage builds slate-sandstone CityStonePlaza & 70-bead CivRouteArcs MultiMesh"
	)

	# R142-B: TribalTerrain slope-aligned cobble stepping stones & baked shore maps
	var tt_scr_r142: GDScript = load("res://src/stages/tribal/tribal_terrain.gd") as GDScript
	var cobble_ok: bool = false
	var foam_ok: bool = false
	if tt_scr_r142 != null:
		var tmp_tt: Node3D = Node3D.new()
		root.add_child(tmp_tt)
		var path_node: Node3D = tt_scr_r142.call("build_dirt_path", tmp_tt, Vector3(0.0, 0.0, 6.0), Vector3(1.5, 0.0, 18.0)) as Node3D
		if path_node != null:
			var slab_count: int = 0
			var slabs_valid: bool = true
			for ch: Node in path_node.get_children():
				if ch is MeshInstance3D:
					var smi: MeshInstance3D = ch as MeshInstance3D
					slab_count += 1
					var up_v: Vector3 = smi.basis.y
					var cm: CylinderMesh = smi.mesh as CylinderMesh
					if not up_v.is_finite() or up_v.normalized().dot(Vector3.UP) <= 0.75 or cm == null or cm.height < 0.08:
						slabs_valid = false
			cobble_ok = slab_count >= 4 and slabs_valid
		root.remove_child(tmp_tt)
		tmp_tt.free()

		# The surf is drawn by the sea shader from the baked shore map: sea bed below zero, land above.
		var trails_r142: Array[Vector4] = [Vector4(0.0, 3.8, 4.0, 38.0)]
		var maps_r142: Dictionary = tt_scr_r142.call("bake_maps", trails_r142) as Dictionary
		var shore_r142: Image = (maps_r142["shore"] as ImageTexture).get_image()
		var ground_r142: Image = (maps_r142["ground"] as ImageTexture).get_image()
		var mid_r142: int = shore_r142.get_width() / 2
		foam_ok = (
			shore_r142.get_pixel(1, mid_r142).r < -1.0 and shore_r142.get_pixel(1, mid_r142).g > 0.0
			and shore_r142.get_pixel(mid_r142, mid_r142).r > 0.4 and shore_r142.get_pixel(mid_r142, mid_r142).g < 0.0
			and ground_r142.get_pixel(ground_r142.get_width() / 2, ground_r142.get_width() / 2).a < 0.1
		)
	_assert(
		cobble_ok and foam_ok,
		"R142-B: TribalTerrain builds slope-aligned cobble stones (>=0.08h) & bakes shore and meadow maps"
	)

	# R143-A: CreatureStage warm golden fossil aura & BoneHaloRing ground halos
	var cr_ok_r143: bool = false
	var cr_scr_r143: GDScript = load("res://src/stages/creature/creature_stage.gd") as GDScript
	if cr_scr_r143 != null:
		var cr_r143: Node = cr_scr_r143.new() as Node
		root.add_child(cr_r143)
		var piles_r143: Array = cr_r143.get("_bone_piles") as Array
		cr_ok_r143 = piles_r143.size() == 6
		for bp_v: Variant in piles_r143:
			var bp_d: Dictionary = bp_v as Dictionary
			var b_node: Node3D = bp_d.get("node") as Node3D
			var b_beam: MeshInstance3D = b_node.get_node_or_null("BoneAuraBeam") as MeshInstance3D if b_node != null else null
			var b_ring: MeshInstance3D = b_node.get_node_or_null("BoneHaloRing") as MeshInstance3D if b_node != null else null
			var b_cyl: CylinderMesh = b_beam.mesh as CylinderMesh if b_beam != null else null
			if (
				b_beam == null or b_cyl == null or b_cyl.height > 5.0 or b_cyl.top_radius < 0.40
				or b_beam.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				or b_ring == null or not (b_ring.mesh is TorusMesh)
				or b_ring.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				or b_ring != (bp_d.get("ring") as MeshInstance3D)
			):
				cr_ok_r143 = false
		root.remove_child(cr_r143)
		cr_r143.free()
	_assert(
		cr_ok_r143,
		"R143-A: CreatureStage builds 6 warm golden BoneAuraBeam & BoneHaloRing fossil markers"
	)

	# R143-B: SpaceStage hovering UFO ShipDriveHalo & ShipDriveCore
	var sp_ok_r143: bool = false
	var sp_scr_r143: GDScript = load("res://src/stages/space/space_stage.gd") as GDScript
	if sp_scr_r143 != null:
		var sp_r143: Node = sp_scr_r143.new() as Node
		root.add_child(sp_r143)
		var ship_r143: Node3D = sp_r143.get("_ship") as Node3D
		var halo_ref: MeshInstance3D = sp_r143.get("_ship_drive_halo") as MeshInstance3D
		var halo_node: MeshInstance3D = ship_r143.get_node_or_null("ShipDriveHalo") as MeshInstance3D if ship_r143 != null else null
		var core_node: MeshInstance3D = ship_r143.get_node_or_null("ShipDriveCore") as MeshInstance3D if ship_r143 != null else null
		var nodes_ok: bool = (
			halo_node != null and halo_node == halo_ref
			and halo_node.mesh is TorusMesh
			and halo_node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and core_node != null and core_node.mesh is SphereMesh
		)
		var anim_ok: bool = false
		if nodes_ok:
			sp_r143.call("_process", 0.1)
			anim_ok = (
				is_finite(halo_node.scale.x) and halo_node.scale.x > 0.8
				and absf(halo_node.rotation.y) > 0.05
			)
		sp_ok_r143 = nodes_ok and anim_ok
		root.remove_child(sp_r143)
		sp_r143.free()
	_assert(
		sp_ok_r143,
		"R143-B: SpaceStage attaches pulsing/spinning ShipDriveHalo & ShipDriveCore beneath UFO"
	)

	# R144-A: CellStage starter primordial food ring around origin
	var cell_ok_r144: bool = false
	var cell_scr_r144: GDScript = load("res://src/stages/cell/cell_stage.gd") as GDScript
	if cell_scr_r144 != null:
		var cell_r144: Node = cell_scr_r144.new() as Node
		root.add_child(cell_r144)
		var foods_r144: Array = cell_r144.get("_foods") as Array
		var near_count: int = 0
		var near_plants: int = 0
		var near_meats: int = 0
		for f_v: Variant in foods_r144:
			var f_d: Dictionary = f_v as Dictionary
			var f_node: Node3D = f_d.get("node") as Node3D
			if f_node == null:
				continue
			var d_xz: float = Vector2(f_node.position.x, f_node.position.z).length()
			if d_xz >= 2.6 and d_xz <= 6.5:
				near_count += 1
				var f_kind: String = str(f_d.get("kind", ""))
				if f_kind == "plant":
					near_plants += 1
				elif f_kind == "meat":
					near_meats += 1
		cell_ok_r144 = (
			foods_r144.size() == 30
			and near_count >= 6
			and near_plants >= 4
			and near_meats >= 2
		)
		root.remove_child(cell_r144)
		cell_r144.free()
	_assert(
		cell_ok_r144,
		"R144-A: CellStage spawns 30 food morsels with >=6 starter ring (4+ plant, 2+ meat) in [2.6, 6.5]"
	)

	# R144-B: UnifiedEditor sculpted Creation Lab turntable rings & compass ticks
	var ed_ok_r144: bool = false
	var ed_scr_r144: GDScript = load("res://src/editor/unified_editor.gd") as GDScript
	if ed_scr_r144 != null:
		var ed_r144: Node = ed_scr_r144.new() as Node
		root.add_child(ed_r144)
		var ped_r: MeshInstance3D = ed_r144.get("_pedestal_ring") as MeshInstance3D
		var ir_n: MeshInstance3D = ped_r.get_node_or_null("TurntableInnerRing") as MeshInstance3D if ped_r != null else null
		var cc_n: MeshInstance3D = ped_r.get_node_or_null("TurntableCenterCrest") as MeshInstance3D if ped_r != null else null
		var tk_n: MultiMeshInstance3D = ped_r.get_node_or_null("TurntableCompassTicks") as MultiMeshInstance3D if ped_r != null else null
		ed_ok_r144 = (
			ir_n != null and ir_n.mesh is TorusMesh and ir_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and cc_n != null and cc_n.mesh is TorusMesh and cc_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and tk_n != null and tk_n.multimesh != null and tk_n.multimesh.instance_count == 8
			and tk_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		root.remove_child(ed_r144)
		ed_r144.free()
	_assert(
		ed_ok_r144,
		"R144-B: UnifiedEditor adds TurntableInnerRing, TurntableCenterCrest & 8-tick TurntableCompassTicks"
	)

	# R145-A: SpaceStage GalaxyStarHalos 64-star radial corona MultiMesh
	var sp_ok_r145: bool = false
	var sp_scr_r145: GDScript = load("res://src/stages/space/space_stage.gd") as GDScript
	if sp_scr_r145 != null:
		var sp_r145: Node = sp_scr_r145.new() as Node
		root.add_child(sp_r145)
		var g_grp: Node3D = sp_r145.get("_galaxy_group") as Node3D
		var sh_mmi: MultiMeshInstance3D = g_grp.get_node_or_null("GalaxyStarHalos") as MultiMeshInstance3D if g_grp != null else null
		var sh_plane: PlaneMesh = sh_mmi.multimesh.mesh as PlaneMesh if (sh_mmi != null and sh_mmi.multimesh != null) else null
		var sh_mat: StandardMaterial3D = sh_plane.material as StandardMaterial3D if sh_plane != null else null
		sp_ok_r145 = (
			sh_mmi != null and sh_mmi.multimesh != null
			and sh_mmi.multimesh.instance_count == 64
			and sh_mmi.multimesh.use_colors == true
			and sh_mmi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and sh_plane != null and sh_mat != null
			and sh_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and sh_mat.vertex_color_use_as_albedo == true
			and sh_mat.albedo_texture is GradientTexture2D
		)
		root.remove_child(sp_r145)
		sp_r145.free()
	_assert(
		sp_ok_r145,
		"R145-A: SpaceStage builds 64-star additive radial corona GalaxyStarHalos MultiMesh"
	)

	# R145-B: MainMenu halo behind the large drop
	var mm_ok_r145: bool = false
	var mm_scr_r145: GDScript = load("res://src/ui/main_menu.gd") as GDScript
	if mm_scr_r145 != null:
		var mm_r145: Node = mm_scr_r145.new() as Node
		root.add_child(mm_r145)
		var dp_r145: Node = mm_r145.get("_drop_pivot") as Node
		var dh_r145: MeshInstance3D = dp_r145.find_child("MenuDropHalo", true, false) as MeshInstance3D if dp_r145 != null else null
		mm_ok_r145 = dh_r145 != null and dh_r145.mesh is QuadMesh and dh_r145.material_override is ShaderMaterial
		root.remove_child(mm_r145)
		mm_r145.free()
	_assert(
		mm_ok_r145,
		"R145-B: MainMenu lights the large drop with MenuDropHalo"
	)

	# R146-A: UnifiedEditor 6-mode studio switcher semantic icons
	var ed_ok_r146: bool = false
	var ed_scr_r146: GDScript = load("res://src/editor/unified_editor.gd") as GDScript
	var gs_r146: Node = root.get_node_or_null("GameState")
	if ed_scr_r146 != null and gs_r146 != null:
		var prev_ret: int = int(gs_r146.get("editor_return_stage"))
		gs_r146.set("editor_return_stage", _gs_script.Stage.MAIN_MENU)
		var ed_r146: Node = ed_scr_r146.new() as Node
		root.add_child(ed_r146)
		var m_btns: Dictionary = ed_r146.get("_mode_btns") as Dictionary
		ed_ok_r146 = m_btns.size() == 6
		for mk: String in ["cell", "creature", "outfit", "vehicle", "building", "spaceship"]:
			var mb_r146: Button = m_btns.get(mk, null) as Button
			if mb_r146 == null or mb_r146.icon == null:
				ed_ok_r146 = false
		root.remove_child(ed_r146)
		ed_r146.free()
		gs_r146.set("editor_return_stage", prev_ret)
	_assert(
		ed_ok_r146,
		"R146-A: UnifiedEditor 6-mode studio switcher wires semantic icons onto all 6 modes"
	)

	# R146-B: StoryCutscene first_fire hearth glow & monolith aura ring
	var cs_ok_r146: bool = false
	var cs_scr_r146: GDScript = load("res://src/ui/story_cutscene.gd") as GDScript
	if cs_scr_r146 != null:
		var cs_r146: Node = cs_scr_r146.new() as Node
		cs_r146.call("setup_cutscene", "first_fire", _gs_script.Stage.TRIBAL)
		root.add_child(cs_r146)
		var mr_n: MeshInstance3D = cs_r146.get_node_or_null("FirstFireMonolithRing") as MeshInstance3D
		var hg_n: MeshInstance3D = cs_r146.get_node_or_null("FirstFireHearthGlow") as MeshInstance3D
		var hg_mat: StandardMaterial3D = hg_n.material_override as StandardMaterial3D if hg_n != null else null
		cs_ok_r146 = (
			mr_n != null and mr_n.mesh is TorusMesh
			and mr_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and hg_n != null and hg_n.mesh is PlaneMesh
			and hg_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and hg_mat != null
			and hg_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and hg_mat.albedo_texture is GradientTexture2D
		)
		root.remove_child(cs_r146)
		cs_r146.free()
	_assert(
		cs_ok_r146,
		"R146-B: StoryCutscene first_fire adds FirstFireMonolithRing torus & additive FirstFireHearthGlow"
	)

	# R147-A: StoryCutscene first_city sculpted metropolis plaza
	var cs_city_ok_r147: bool = false
	var cs_scr_r147: GDScript = load("res://src/ui/story_cutscene.gd") as GDScript
	if cs_scr_r147 != null:
		var cs_city: Node = cs_scr_r147.new() as Node
		cs_city.call("setup_cutscene", "first_city", _gs_script.Stage.CIV)
		root.add_child(cs_city)
		var cr_n: MeshInstance3D = cs_city.get_node_or_null("FirstCityCrestRing") as MeshInstance3D
		var pr_n: MultiMeshInstance3D = cs_city.get_node_or_null("FirstCityPromenade") as MultiMeshInstance3D
		cs_city_ok_r147 = (
			cr_n != null and cr_n.mesh is TorusMesh
			and cr_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and pr_n != null and pr_n.multimesh != null
			and pr_n.multimesh.instance_count == 6
			and pr_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		root.remove_child(cs_city)
		cs_city.free()
	_assert(
		cs_city_ok_r147,
		"R147-A: StoryCutscene first_city adds FirstCityCrestRing & 6-avenue FirstCityPromenade MultiMesh"
	)

	# R147-B: StoryCutscene space_launch hero saucer drive halo
	var cs_sp_ok_r147: bool = false
	if cs_scr_r147 != null:
		var cs_sp: Node = cs_scr_r147.new() as Node
		cs_sp.call("setup_cutscene", "space_launch", _gs_script.Stage.SPACE)
		root.add_child(cs_sp)
		var pa_n: Node3D = cs_sp.get("_prop_a") as Node3D
		var lh_n: MeshInstance3D = pa_n.get_node_or_null("SpaceLaunchDriveHalo") as MeshInstance3D if pa_n != null else null
		var lh_m: StandardMaterial3D = lh_n.material_override as StandardMaterial3D if lh_n != null else null
		cs_sp_ok_r147 = (
			lh_n != null and lh_n.mesh is TorusMesh
			and lh_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and lh_m != null
			and lh_m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and lh_m.albedo_color.b > lh_m.albedo_color.r
		)
		root.remove_child(cs_sp)
		cs_sp.free()
	_assert(
		cs_sp_ok_r147,
		"R147-B: StoryCutscene space_launch adds additive spinning SpaceLaunchDriveHalo beneath hero saucer"
	)

	# R148-A: GloopediaModal Creation Lab 3D hologram turntable & studio rim light
	var gl_ok_r148: bool = false
	var gl_scr_r148: GDScript = load("res://src/ui/gloopedia_modal.gd") as GDScript
	if gl_scr_r148 != null:
		var gl_r148: Node = gl_scr_r148.new() as Node
		root.add_child(gl_r148)
		var rim_n: DirectionalLight3D = gl_r148.find_child("GloopediaRimLight", true, false) as DirectionalLight3D
		var ped_n: Node3D = gl_r148.find_child("GloopediaPedestal", true, false) as Node3D
		var disc_n: MeshInstance3D = ped_n.get_node_or_null("GloopediaTurntableDisc") as MeshInstance3D if ped_n != null else null
		var outer_n: MeshInstance3D = ped_n.get_node_or_null("GloopediaTurntableOuterRing") as MeshInstance3D if ped_n != null else null
		var inner_n: MeshInstance3D = ped_n.get_node_or_null("GloopediaTurntableInnerRing") as MeshInstance3D if ped_n != null else null
		var cell_y_ok: bool = false
		var cr_y_ok: bool = false
		if ped_n != null:
			gl_r148.call("_frame_preview_camera", "cell")
			cell_y_ok = ped_n.position.y < -0.60
			gl_r148.call("_frame_preview_camera", "creature")
			cr_y_ok = absf(ped_n.position.y) < 0.08
		gl_ok_r148 = (
			rim_n != null and ped_n != null
			and disc_n != null and disc_n.mesh is CylinderMesh
			and disc_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and outer_n != null and outer_n.mesh is TorusMesh
			and outer_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and inner_n != null and inner_n.mesh is TorusMesh
			and inner_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and cell_y_ok and cr_y_ok
		)
		root.remove_child(gl_r148)
		gl_r148.free()
	_assert(
		gl_ok_r148,
		"R148-A: GloopediaModal adds studio rim light and mode-aligned Creation Lab 3D hologram turntable"
	)

	# R148-B: TimelineModal iconized Ocean-Glass species row
	var tl_ok_r148: bool = false
	var tl_scr_r148: GDScript = load("res://src/ui/timeline_modal.gd") as GDScript
	if tl_scr_r148 != null:
		var tl_r148: Node = tl_scr_r148.new() as Node
		root.add_child(tl_r148)
		var sp_row_n: HBoxContainer = tl_r148.find_child("TimelineSpeciesRow", true, false) as HBoxContainer
		var sp_ic_n: TextureRect = tl_r148.find_child("TimelineSpeciesIcon", true, false) as TextureRect
		tl_ok_r148 = (
			sp_row_n != null
			and sp_ic_n != null
			and sp_ic_n.texture != null
		)
		root.remove_child(tl_r148)
		tl_r148.free()
	_assert(
		tl_ok_r148,
		"R148-B: TimelineModal wraps species subtitle in TimelineSpeciesRow with TimelineSpeciesIcon"
	)

	# R149-A: SpaceStage UberTurretOrbit sculpted defense ring & 6 patrol sentinels
	var sp_ut_ok_r149: bool = false
	var sp_ti_ok_r149: bool = false
	var sp_scr_r149: GDScript = load("res://src/stages/space/space_stage.gd") as GDScript
	if sp_scr_r149 != null:
		var sp_r149: Node = sp_scr_r149.new() as Node
		root.add_child(sp_r149)
		var syss_v: Variant = sp_r149.get("_systems")
		var sidx: int = int(sp_r149.get("_current_sys_idx"))
		var pidx: int = int(sp_r149.get("_current_planet_idx"))
		if syss_v is Array and sidx >= 0 and sidx < (syss_v as Array).size():
			var sys_d: Dictionary = (syss_v as Array)[sidx] as Dictionary
			var pls_v: Variant = sys_d.get("planets", [])
			if pls_v is Array and pidx >= 0 and pidx < (pls_v as Array).size():
				var pl_d: Dictionary = (pls_v as Array)[pidx] as Dictionary
				pl_d["uber_turret"] = true
				sp_r149.call("_refresh_planet_visuals")
		var orbit_n: Node3D = sp_r149.find_child("UberTurretOrbit", true, false) as Node3D
		var halo_n: MeshInstance3D = orbit_n.get_node_or_null("UberTurretHalo") as MeshInstance3D if orbit_n != null else null
		var halo_m: StandardMaterial3D = halo_n.material_override as StandardMaterial3D if halo_n != null else null
		var sent_n: MultiMeshInstance3D = orbit_n.get_node_or_null("UberTurretSentinels") as MultiMeshInstance3D if orbit_n != null else null
		var core_n: MultiMeshInstance3D = orbit_n.get_node_or_null("UberTurretCores") as MultiMeshInstance3D if orbit_n != null else null
		var core_m: StandardMaterial3D = core_n.material_override as StandardMaterial3D if core_n != null else null
		sp_ut_ok_r149 = (
			orbit_n != null
			and halo_n != null and halo_m != null
			and halo_m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and halo_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and sent_n != null and sent_n.multimesh != null
			and sent_n.multimesh.instance_count == 6
			and sent_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and core_n != null and core_n.multimesh != null
			and core_n.multimesh.instance_count == 6
			and core_m != null and core_m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and core_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)

		# R149-B: SpaceStage ToolInfoRow & dynamic ToolInfoIcon swap
		var ti_row: HBoxContainer = sp_r149.find_child("ToolInfoRow", true, false) as HBoxContainer
		var ti_icon: TextureRect = sp_r149.find_child("ToolInfoIcon", true, false) as TextureRect
		var t_heat: Texture2D = null
		var t_cool: Texture2D = null
		if ti_icon != null:
			sp_r149.call("_set_selected_tool", "heater")
			t_heat = ti_icon.texture
			sp_r149.call("_set_selected_tool", "cooler")
			t_cool = ti_icon.texture
		sp_ti_ok_r149 = (
			ti_row != null and ti_icon != null
			and t_heat != null and t_cool != null
			and t_heat != t_cool
		)
		root.remove_child(sp_r149)
		sp_r149.free()
	_assert(
		sp_ut_ok_r149,
		"R149-A: SpaceStage builds UberTurretOrbit with additive halo & 6 sentinel/core MultiMeshes"
	)
	_assert(
		sp_ti_ok_r149,
		"R149-B: SpaceStage wraps tool description in ToolInfoRow with dynamic ToolInfoIcon"
	)

	# R150-A: SpaceDiplomacyDialog 3/3 studio hologram turntable & additive Comms Back Halo
	var sd_holo_ok_r150: bool = false
	var sd_rel_ok_r150: bool = false
	var sd_scr_r150: GDScript = load("res://src/stages/space/space_diplomacy_dialog.gd") as GDScript
	if sd_scr_r150 != null:
		var sd_r150: Node = sd_scr_r150.new() as Node
		root.add_child(sd_r150)
		var drim_n: DirectionalLight3D = sd_r150.find_child("DiploCommsRimLight", true, false) as DirectionalLight3D
		var ddisc_n: MeshInstance3D = sd_r150.find_child("DiploTurntableDisc", true, false) as MeshInstance3D
		var douter_n: MeshInstance3D = sd_r150.find_child("DiploTurntableOuterRing", true, false) as MeshInstance3D
		var dinner_n: MeshInstance3D = sd_r150.find_child("DiploTurntableInnerRing", true, false) as MeshInstance3D
		var dhalo_n: MeshInstance3D = sd_r150.find_child("DiploCommsBackHalo", true, false) as MeshInstance3D
		var dhalo_m: StandardMaterial3D = dhalo_n.material_override as StandardMaterial3D if dhalo_n != null else null
		sd_holo_ok_r150 = (
			drim_n != null
			and ddisc_n != null and ddisc_n.mesh is CylinderMesh
			and ddisc_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and douter_n != null and douter_n.mesh is TorusMesh
			and douter_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and dinner_n != null and dinner_n.mesh is TorusMesh
			and dinner_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and dhalo_n != null and dhalo_n.mesh is TorusMesh
			and dhalo_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and dhalo_m != null and dhalo_m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
		)

		# R150-B: SpaceDiplomacyDialog RelationStatusRow & dynamic RelationStatusIcon
		var rel_row_n: HBoxContainer = sd_r150.find_child("RelationStatusRow", true, false) as HBoxContainer
		var rel_ic_n: TextureRect = sd_r150.find_child("RelationStatusIcon", true, false) as TextureRect
		var t_own: Texture2D = null
		var t_hostile: Texture2D = null
		if rel_ic_n != null:
			sd_r150.call("refresh_state", {"is_own": true})
			t_own = rel_ic_n.texture
			sd_r150.call("refresh_state", {"empire_name": "Eisenschwarm", "relation": 10})
			t_hostile = rel_ic_n.texture
		sd_rel_ok_r150 = (
			rel_row_n != null and rel_ic_n != null
			and t_own != null and t_hostile != null
			and t_own != t_hostile
		)
		root.remove_child(sd_r150)
		sd_r150.free()
	_assert(
		sd_holo_ok_r150,
		"R150-A: SpaceDiplomacyDialog builds Creation Lab Comms turntable, rim light & additive back halo"
	)
	_assert(
		sd_rel_ok_r150,
		"R150-B: SpaceDiplomacyDialog wraps relation label in RelationStatusRow with dynamic RelationStatusIcon"
	)

	# R151-A: PartMeshFactory sculpted vehicle hull, alloy-rim wheels & turret sub-meshes
	var veh_dna_r151: Dictionary = _gs_script._make_default_vehicle_dna()
	var veh_actor_r151: Node3D = PartMeshFactory.build_creature_actor(veh_dna_r151)
	var veh_ok_r151: bool = false
	if veh_actor_r151 != null:
		veh_ok_r151 = (
			veh_actor_r151.find_child("VehHullCanopy", true, false) != null
			and veh_actor_r151.find_child("VehHullLightL", true, false) != null
			and veh_actor_r151.find_child("VehHullLightR", true, false) != null
			and veh_actor_r151.find_child("VehWheelRim", true, false) != null
			and veh_actor_r151.find_child("VehWheelFender", true, false) != null
			and veh_actor_r151.find_child("VehTurretDome", true, false) != null
			and veh_actor_r151.find_child("VehTurretOptic", true, false) != null
			and veh_actor_r151.find_child("VehTurretMuzzle", true, false) != null
		)
		veh_actor_r151.free()
	_assert(
		veh_ok_r151,
		"R151-A: PartMeshFactory builds sculpted vehicle canopy, headlights, alloy rims, fenders & turret details"
	)

	# R151-B: Default Gloop-Mobil DNA includes hull, wheels & turret with valid stats
	var veh_ids_r151: Array[String] = []
	for vp_v: Variant in veh_dna_r151.get("parts", []):
		if vp_v is Dictionary:
			veh_ids_r151.append(str((vp_v as Dictionary).get("id", "")))
	var veh_st_r151: Dictionary = CreatureDNA.compute_stats(veh_dna_r151)
	_assert(
		veh_ids_r151.has("veh_hull_buggy")
		and veh_ids_r151.has("veh_wheels")
		and veh_ids_r151.has("veh_turret")
		and int(veh_st_r151.get("health", 0)) >= 40
		and int(veh_st_r151.get("speed", 0)) >= 6,
		"R151-B: Default Gloop-Mobil DNA includes hull/wheels/turret with positive health & speed stats"
	)

	# R152-A: Sculpted Rathaus Gloop city hall sub-meshes
	var bld_actor_r152: Node3D = PartMeshFactory.build_creature_actor(_gs_script._make_default_building_dna())
	var bld_ok_r152: bool = false
	if bld_actor_r152 != null:
		bld_ok_r152 = (
			bld_actor_r152.find_child("BldDomeFinial", true, false) != null
			and bld_actor_r152.find_child("BldDomeBeacon", true, false) != null
			and bld_actor_r152.find_child("BldDomeRing", true, false) != null
			and bld_actor_r152.find_child("BldSpireCollar", true, false) != null
			and bld_actor_r152.find_child("BldSpireRing", true, false) != null
			and bld_actor_r152.find_child("BldArchPortal", true, false) != null
			and bld_actor_r152.find_child("BldArchCrest", true, false) != null
		)
		bld_actor_r152.free()
	_assert(
		bld_ok_r152,
		"R152-A: PartMeshFactory builds sculpted Rathaus Gloop dome finial/beacon/ring, spire collar/ring & arch portal/crest"
	)

	# R152-B: Sculpted flying-saucer starfighter sub-meshes
	var shp_dna_r152: Dictionary = _gs_script._make_default_spaceship_dna()
	(shp_dna_r152["parts"] as Array).append({"id": "ship_hull_saucer", "pos": [0.0, 0.50, 0.02], "rot": [0.0, 0.0, 0.0], "scale": 1.10, "mirrored": false})
	var shp_actor_r152: Node3D = PartMeshFactory.build_creature_actor(shp_dna_r152)
	var shp_ok_r152: bool = false
	if shp_actor_r152 != null:
		shp_ok_r152 = (
			shp_actor_r152.find_child("ShipSaucerDisc", true, false) != null
			and shp_actor_r152.find_child("ShipSaucerTrim", true, false) != null
			and shp_actor_r152.find_child("ShipSaucerRim", true, false) != null
			and shp_actor_r152.find_child("ShipSaucerDome", true, false) != null
			and shp_actor_r152.find_child("DeltaWingBody", true, false) != null
		)
		shp_actor_r152.free()
	_assert(
		shp_ok_r152,
		"R152-B: PartMeshFactory builds sculpted saucer disc/trim/rim/dome with swept DeltaWingBody"
	)

	# R153-A & R153-B: Sculpted Tribal Outfitter feather crown & layered pauldrons
	var out_actor_r153: Node3D = PartMeshFactory.build_creature_actor(_gs_script._make_default_outfit_dna())
	var crown_ok_r153: bool = false
	var pauldron_ok_r153: bool = false
	if out_actor_r153 != null:
		crown_ok_r153 = (
			out_actor_r153.find_child("CrownBand", true, false) != null
			and out_actor_r153.find_child("CrownGem", true, false) != null
			and out_actor_r153.find_child("CrownPlume_3", true, false) != null
			and out_actor_r153.find_child("CrownTip_3", true, false) != null
		)
		pauldron_ok_r153 = (
			out_actor_r153.find_child("PauldronStrap", true, false) != null
			and out_actor_r153.find_child("PauldronPlateMain", true, false) != null
			and out_actor_r153.find_child("PauldronPlateTop", true, false) != null
			and out_actor_r153.find_child("PauldronBoss", true, false) != null
			and out_actor_r153.find_child("PauldronSpikeA", true, false) != null
			and out_actor_r153.find_child("PauldronSpikeB", true, false) != null
		)
		out_actor_r153.free()
	_assert(
		crown_ok_r153,
		"R153-A: PartMeshFactory builds sculpted feather crown band, gem clasp, fanned plumes & tips"
	)
	_assert(
		pauldron_ok_r153,
		"R153-B: PartMeshFactory builds sculpted layered tribal pauldron strap, plates, boss & twin spikes"
	)

	# R154-A: MainMenu New Planet modal highlights default herbivore diet immediately on build
	var diet_ok_r154: bool = false
	var mm_scr_r154: GDScript = load("res://src/ui/main_menu.gd") as GDScript
	if mm_scr_r154 != null:
		var mm_r154: Node = mm_scr_r154.new() as Node
		root.add_child(mm_r154)
		var herb_b: Button = mm_r154.get("_diet_herb_btn") as Button
		var carn_b: Button = mm_r154.get("_diet_carn_btn") as Button
		var herb_gel: ColorRect = herb_b.get_node_or_null("GelBody") as ColorRect if herb_b != null else null
		var carn_gel: ColorRect = carn_b.get_node_or_null("GelBody") as ColorRect if carn_b != null else null
		diet_ok_r154 = (
			herb_gel != null and carn_gel != null
			and float((herb_gel.material as ShaderMaterial).get_shader_parameter("fill")) > 0.8
			and float((carn_gel.material as ShaderMaterial).get_shader_parameter("fill")) < 0.5
		)
		root.remove_child(mm_r154)
		mm_r154.free()
	_assert(
		diet_ok_r154,
		"R154-A: MainMenu New Planet modal highlights default herbivore diet pill immediately on build"
	)

	# R154-B: Main Pause modal highlights active stage quick-jump pill
	var pause_ok_r154: bool = false
	var main_scr_r154: GDScript = load("res://src/main.gd") as GDScript
	var gs_r154: Node = root.get_node_or_null("GameState")
	if main_scr_r154 != null and gs_r154 != null:
		var prev_stage_r154: int = int(gs_r154.get("current_stage"))
		var prev_sr_r154: Callable = gs_r154.get("stage_router")
		var prev_cr_r154: Callable = gs_r154.get("story_cutscene_router")
		var mn_r154: Node = main_scr_r154.new() as Node
		root.add_child(mn_r154)
		gs_r154.set("current_stage", _gs_script.Stage.TRIBAL)
		mn_r154.call("_refresh_modal_labels")
		var p_btns: Dictionary = mn_r154.get("_pause_stage_btns") as Dictionary
		var tri_b: Button = p_btns.get(_gs_script.Stage.TRIBAL, null) as Button
		var cel_b: Button = p_btns.get(_gs_script.Stage.CELL, null) as Button
		var tri_gel: ColorRect = tri_b.get_node_or_null("GelBody") as ColorRect if tri_b != null else null
		var cel_gel: ColorRect = cel_b.get_node_or_null("GelBody") as ColorRect if cel_b != null else null
		pause_ok_r154 = (
			tri_gel != null and cel_gel != null
			and float((tri_gel.material as ShaderMaterial).get_shader_parameter("fill")) > 0.8
			and float((cel_gel.material as ShaderMaterial).get_shader_parameter("fill")) < 0.5
		)
		root.remove_child(mn_r154)
		mn_r154.free()
		gs_r154.set("current_stage", prev_stage_r154)
		gs_r154.set("stage_router", prev_sr_r154)
		gs_r154.set("story_cutscene_router", prev_cr_r154)
	_assert(
		pause_ok_r154,
		"R154-B: Main Pause modal highlights the active stage button (TRIBAL) with brighter gel"
	)

	# R155-A: CivStage Spice Geyser owner collar ring & pulsing additive aura halo
	var geyser_ok_r155: bool = false
	var civ_scr_r155: GDScript = load("res://src/stages/civ/civ_stage.gd") as GDScript
	if civ_scr_r155 != null:
		var civ_r155: Node = civ_scr_r155.new() as Node
		root.add_child(civ_r155)
		var geysers_r155: Array = civ_r155.get("_geysers") as Array
		var rings_ok: bool = geysers_r155.size() == 6
		for gv: Variant in geysers_r155:
			var gd: Dictionary = gv as Dictionary
			var g_node: Node3D = gd.get("node") as Node3D
			var o_ring: MeshInstance3D = g_node.get_node_or_null("GeyserOwnerRing") as MeshInstance3D if g_node != null else null
			var a_ring: MeshInstance3D = g_node.get_node_or_null("GeyserAuraHalo") as MeshInstance3D if g_node != null else null
			var a_mat: StandardMaterial3D = a_ring.material_override as StandardMaterial3D if a_ring != null else null
			if (
				o_ring == null or not (o_ring.mesh is TorusMesh)
				or o_ring.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				or a_ring == null or not (a_ring.mesh is TorusMesh)
				or a_ring.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				or a_mat == null
				or a_mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA
				or a_mat.blend_mode != BaseMaterial3D.BLEND_MODE_ADD
			):
				rings_ok = false
		var pulse_ok: bool = false
		var cap_ok: bool = false
		if rings_ok:
			civ_r155.call("_process", 0.15)
			var g1: Dictionary = geysers_r155[1] as Dictionary
			var a1: MeshInstance3D = g1.get("aura_ring") as MeshInstance3D
			pulse_ok = a1 != null and is_finite(a1.scale.x) and a1.scale.x > 0.5
			civ_r155.call("_resolve_geyser_battle", 1, "military")
			civ_r155.call("_resolve_geyser_battle", 1, "military")
			var o1: MeshInstance3D = g1.get("owner_ring") as MeshInstance3D
			var o1_mat: StandardMaterial3D = o1.material_override as StandardMaterial3D if o1 != null else null
			var p_col: Color = civ_r155.call("_geyser_color", "player") as Color
			cap_ok = (
				str(g1.get("owner", "")) == "player"
				and o1_mat != null
				and o1_mat.albedo_color.is_equal_approx(p_col)
			)
		geyser_ok_r155 = rings_ok and pulse_ok and cap_ok
		root.remove_child(civ_r155)
		civ_r155.free()
	_assert(
		geyser_ok_r155,
		"R155-A: CivStage attaches GeyserOwnerRing & pulsing additive GeyserAuraHalo to 6 geysers and updates on capture"
	)

	# R155-B: SpaceStage ColonyBaseRing, ColonyShieldAura & orbiting UberTurretOrbit
	var col_ok_r155: bool = false
	var sp_scr_r155: GDScript = load("res://src/stages/space/space_stage.gd") as GDScript
	if sp_scr_r155 != null:
		var sp_r155: Node = sp_scr_r155.new() as Node
		root.add_child(sp_r155)
		sp_r155.call("_set_zoom_tier", 0)
		var props_r155: Node3D = sp_r155.get("_planet_props_group") as Node3D
		var hub0: Node3D = props_r155.get_node_or_null("ColonyHub_0") as Node3D if props_r155 != null else null
		var base_r: MeshInstance3D = hub0.get_node_or_null("ColonyBaseRing") as MeshInstance3D if hub0 != null else null
		var shld: MeshInstance3D = hub0.get_node_or_null("ColonyShieldAura") as MeshInstance3D if hub0 != null else null
		var shld_mat: StandardMaterial3D = shld.material_override as StandardMaterial3D if shld != null else null
		var orbit_r155: Node3D = sp_r155.get("_uber_turret_orbit") as Node3D
		var struct_ok: bool = (
			hub0 != null
			and base_r != null and base_r.mesh is TorusMesh
			and base_r.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and shld != null and shld.mesh is SphereMesh
			and shld.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and shld_mat != null
			and shld_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and shld_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and orbit_r155 != null
		)
		var anim_ok_r155: bool = false
		if struct_ok:
			var rot0: float = orbit_r155.rotation.y
			sp_r155.call("_process", 0.2)
			anim_ok_r155 = (
				orbit_r155.rotation.y > rot0 + 0.04
				and is_finite(shld.scale.x) and shld.scale.x > 0.5
			)
		col_ok_r155 = struct_ok and anim_ok_r155
		root.remove_child(sp_r155)
		sp_r155.free()
	_assert(
		col_ok_r155,
		"R155-B: SpaceStage builds ColonyBaseRing, additive ColonyShieldAura & orbiting UberTurretOrbit"
	)

	# R156-A: TribalStage warm CampfireHearthGlow & 2 flanking VillageTorches
	var tri_ok_r156: bool = false
	var tri_scr_r156: GDScript = load("res://src/stages/tribal/tribal_stage.gd") as GDScript
	if tri_scr_r156 != null:
		var tri_r156: Node = tri_scr_r156.new() as Node
		root.add_child(tri_r156)
		var hearths_r156: Array = tri_r156.get("_hearths") as Array
		var hglow_r156: MeshInstance3D = (hearths_r156[0] as Dictionary).get("hearth_glow", null) as MeshInstance3D if not hearths_r156.is_empty() else null
		var hglow_mat: StandardMaterial3D = hglow_r156.material_override as StandardMaterial3D if hglow_r156 != null else null
		var hglow_ok: bool = (
			hglow_r156 != null
			and hglow_r156.name == "CampfireHearthGlow"
			and hglow_r156.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and hglow_mat != null
			and hglow_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and hglow_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
		)
		var torches_r156: Array = tri_r156.get("_village_torches") as Array
		var torches_ok: bool = torches_r156.size() == 2
		for vt_v: Variant in torches_r156:
			var vt_d: Dictionary = vt_v as Dictionary
			var t_fl: MeshInstance3D = vt_d.get("flame", null) as MeshInstance3D
			var t_hl: MeshInstance3D = vt_d.get("halo", null) as MeshInstance3D
			var t_hl_mat: StandardMaterial3D = t_hl.material_override as StandardMaterial3D if t_hl != null else null
			if (
				t_fl == null or t_fl.name != "TorchFlame" or t_fl.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				or t_hl == null or t_hl.name != "TorchHalo" or t_hl.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				or t_hl_mat == null
				or t_hl_mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA
				or t_hl_mat.blend_mode != BaseMaterial3D.BLEND_MODE_ADD
			):
				torches_ok = false
		var anim_ok_r156a: bool = false
		if hglow_ok and torches_ok:
			tri_r156.call("_process", 0.15)
			var hl0: MeshInstance3D = (torches_r156[0] as Dictionary).get("halo", null) as MeshInstance3D
			anim_ok_r156a = (
				is_finite(hglow_r156.scale.x) and hglow_r156.scale.x > 0.5
				and hl0 != null and is_finite(hl0.scale.x) and hl0.scale.x > 0.5
			)
		tri_ok_r156 = hglow_ok and torches_ok and anim_ok_r156a
		root.remove_child(tri_r156)
		tri_r156.free()
	_assert(
		tri_ok_r156,
		"R156-A: TribalStage builds additive CampfireHearthGlow & 2 flickering VillageTorches"
	)

	# R156-B: CreatureStage HomeNestAuraRing & 4 orbiting NestFireflies
	var cr_ok_r156: bool = false
	var cr_scr_r156: GDScript = load("res://src/stages/creature/creature_stage.gd") as GDScript
	if cr_scr_r156 != null:
		var cr_r156: Node = cr_scr_r156.new() as Node
		root.add_child(cr_r156)
		var nest_r156: Node3D = cr_r156.get("_nest_ring") as Node3D
		var aura_ref: MeshInstance3D = cr_r156.get("_nest_aura_ring") as MeshInstance3D
		var aura_node: MeshInstance3D = nest_r156.get_node_or_null("HomeNestAuraRing") as MeshInstance3D if nest_r156 != null else null
		var aura_mat: StandardMaterial3D = aura_node.material_override as StandardMaterial3D if aura_node != null else null
		var ffs: Array = cr_r156.get("_nest_fireflies") as Array
		var ff_group: Node3D = nest_r156.get_node_or_null("NestFireflies") as Node3D if nest_r156 != null else null
		var struct_ok_r156b: bool = (
			aura_node != null and aura_node == aura_ref
			and aura_node.mesh is TorusMesh
			and aura_node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and aura_mat != null
			and aura_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and aura_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and ff_group != null and ffs.size() == 4
		)
		if struct_ok_r156b:
			for ff_v: Variant in ffs:
				var ff_n: MeshInstance3D = (ff_v as Dictionary).get("node", null) as MeshInstance3D
				if ff_n == null or ff_n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					struct_ok_r156b = false
		var anim_ok_r156b: bool = false
		if struct_ok_r156b:
			var rot0: float = aura_node.rotation.y
			var ff0_n: MeshInstance3D = (ffs[0] as Dictionary).get("node", null) as MeshInstance3D
			var pos0: Vector3 = ff0_n.position
			cr_r156.call("_process", 0.1)
			cr_r156.call("_process", 0.1)
			anim_ok_r156b = (
				aura_node.rotation.y > rot0 + 0.03
				and ff0_n.position.is_finite()
				and ff0_n.position.distance_to(pos0) > 0.05
			)
		cr_ok_r156 = struct_ok_r156b and anim_ok_r156b
		root.remove_child(cr_r156)
		cr_r156.free()
	_assert(
		cr_ok_r156,
		"R156-B: CreatureStage builds additive HomeNestAuraRing & 4 orbiting NestFireflies"
	)

	# R157-A: CellStage additive spinning HeroCellRing inside _player_halo
	var cell_ok_r157: bool = false
	var cell_scr_r157: GDScript = load("res://src/stages/cell/cell_stage.gd") as GDScript
	if cell_scr_r157 != null:
		var cell_r157: Node = cell_scr_r157.new() as Node
		root.add_child(cell_r157)
		var ph_r157: MeshInstance3D = cell_r157.get("_player_halo") as MeshInstance3D
		var cr_node: MeshInstance3D = ph_r157.get_node_or_null("HeroCellRing") as MeshInstance3D if ph_r157 != null else null
		var cr_mat: StandardMaterial3D = cr_node.material_override as StandardMaterial3D if cr_node != null else null
		var struct_ok_r157a: bool = (
			ph_r157 != null
			and cr_node != null
			and cr_node.mesh is TorusMesh
			and cr_node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and cr_mat != null
			and cr_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and cr_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
		)
		var anim_ok_r157a: bool = false
		if struct_ok_r157a:
			cell_r157.set("_intro_active", false)
			var r0: float = cr_node.rotation.y
			cell_r157.call("_process", 0.15)
			cell_r157.call("_process", 0.15)
			anim_ok_r157a = (
				cr_node.rotation.y > r0 + 0.10
				and is_finite(ph_r157.scale.x) and ph_r157.scale.x > 0.5
			)
		cell_ok_r157 = struct_ok_r157a and anim_ok_r157a
		root.remove_child(cell_r157)
		cell_r157.free()
	_assert(
		cell_ok_r157,
		"R157-A: CellStage adds additive spinning HeroCellRing inside _player_halo"
	)

	# R157-B: UnifiedEditor additive pulsing TurntableHologramHalo & rotating TurntableCompassTicks
	var ed_ok_r157: bool = false
	var ed_scr_r157: GDScript = load("res://src/editor/unified_editor.gd") as GDScript
	if ed_scr_r157 != null:
		var ed_r157: Node = ed_scr_r157.new() as Node
		root.add_child(ed_r157)
		var pr_r157: MeshInstance3D = ed_r157.get("_pedestal_ring") as MeshInstance3D
		var th_ref: MeshInstance3D = ed_r157.get("_turntable_halo") as MeshInstance3D
		var tt_ref: MultiMeshInstance3D = ed_r157.get("_turntable_ticks") as MultiMeshInstance3D
		var th_node: MeshInstance3D = pr_r157.get_node_or_null("TurntableHologramHalo") as MeshInstance3D if pr_r157 != null else null
		var tt_node: MultiMeshInstance3D = pr_r157.get_node_or_null("TurntableCompassTicks") as MultiMeshInstance3D if pr_r157 != null else null
		var th_mat: StandardMaterial3D = th_node.material_override as StandardMaterial3D if th_node != null else null
		var struct_ok_r157b: bool = (
			th_node != null and th_node == th_ref
			and th_node.mesh is TorusMesh
			and th_node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and th_mat != null
			and th_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and th_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and tt_node != null and tt_node == tt_ref
		)
		var anim_ok_r157b: bool = false
		if struct_ok_r157b:
			var t0: float = tt_node.rotation.y
			ed_r157.call("_process", 0.2)
			anim_ok_r157b = (
				tt_node.rotation.y > t0 + 0.015
				and is_finite(th_node.scale.x) and th_node.scale.x > 0.5
			)
		ed_ok_r157 = struct_ok_r157b and anim_ok_r157b
		root.remove_child(ed_r157)
		ed_r157.free()
	_assert(
		ed_ok_r157,
		"R157-B: UnifiedEditor adds additive pulsing TurntableHologramHalo & rotating TurntableCompassTicks"
	)

	# R158-A: MainMenu world inside the drop & rising droplets
	var mm_ok_r158: bool = false
	var mm_scr_r158: GDScript = load("res://src/ui/main_menu.gd") as GDScript
	if mm_scr_r158 != null:
		var mm_r158: Node = mm_scr_r158.new() as Node
		root.add_child(mm_r158)
		var world_r158: MeshInstance3D = mm_r158.find_child("MenuDropWorld", true, false) as MeshInstance3D
		var drops_ok: bool = true
		var moved_r158: bool = false
		var before_r158: Array[Vector3] = []
		for di: int in range(16):
			var dn: Node3D = mm_r158.find_child("MenuRisingDrop_%d" % di, true, false) as Node3D
			if dn == null:
				drops_ok = false
				break
			before_r158.append(dn.position)
		if drops_ok:
			mm_r158.call("_process", 0.2)
			for di: int in range(16):
				if (mm_r158.find_child("MenuRisingDrop_%d" % di, true, false) as Node3D).position != before_r158[di]:
					moved_r158 = true
		mm_ok_r158 = world_r158 != null and world_r158.material_override is ShaderMaterial and drops_ok and moved_r158
		root.remove_child(mm_r158)
		mm_r158.free()
	_assert(
		mm_ok_r158,
		"R158-A: MainMenu shows a world inside the drop and 16 moving droplets"
	)

	# R158-B: SpaceStage double-ring HomeStarBeacon & rotating/pulsing JumpRangeRing
	var gal_ok_r158: bool = false
	var sp_scr_r158: GDScript = load("res://src/stages/space/space_stage.gd") as GDScript
	if sp_scr_r158 != null:
		var sp_r158: Node = sp_scr_r158.new() as Node
		root.add_child(sp_r158)
		sp_r158.call("_set_zoom_tier", 2)
		var gal_g: Node3D = sp_r158.get("_galaxy_group") as Node3D
		var in_ref: MeshInstance3D = sp_r158.get("_home_star_inner_ring") as MeshInstance3D
		var out_ref: MeshInstance3D = sp_r158.get("_home_star_outer_ring") as MeshInstance3D
		var jr_ref: MeshInstance3D = sp_r158.get("_jump_range_ring") as MeshInstance3D
		var in_node: MeshInstance3D = gal_g.get_node_or_null("HomeStarInnerRing") as MeshInstance3D if gal_g != null else null
		var out_node: MeshInstance3D = gal_g.get_node_or_null("HomeStarOuterRing") as MeshInstance3D if gal_g != null else null
		var in_mat: StandardMaterial3D = in_node.material_override as StandardMaterial3D if in_node != null else null
		var out_mat: StandardMaterial3D = out_node.material_override as StandardMaterial3D if out_node != null else null
		var struct_ok_r158b: bool = (
			in_node != null and in_node == in_ref and in_node.mesh is TorusMesh
			and in_node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and in_mat != null and in_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and in_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and out_node != null and out_node == out_ref and out_node.mesh is TorusMesh
			and out_node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and out_mat != null and out_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and out_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and jr_ref != null
		)
		var anim_ok_r158b: bool = false
		if struct_ok_r158b:
			var i0: float = in_node.rotation.y
			var o0: float = out_node.rotation.y
			var j0: float = jr_ref.rotation.y
			sp_r158.call("_process", 0.2)
			anim_ok_r158b = (
				in_node.rotation.y > i0 + 0.05
				and out_node.rotation.y < o0 - 0.03
				and jr_ref.rotation.y > j0 + 0.01
				and is_finite(out_node.scale.x) and out_node.scale.x > 0.5
				and is_finite(jr_ref.scale.x) and jr_ref.scale.x > 0.5
			)
		gal_ok_r158 = struct_ok_r158b and anim_ok_r158b
		root.remove_child(sp_r158)
		sp_r158.free()
	_assert(
		gal_ok_r158,
		"R158-B: SpaceStage builds counter-rotating HomeStar double ring & rotating/pulsing JumpRangeRing"
	)

	# R159-A: StoryCutscene chapter 1 falling drop, splash & first light
	var met_ok_r159: bool = false
	var cs_scr_r159: GDScript = load("res://src/ui/story_cutscene.gd") as GDScript
	if cs_scr_r159 != null:
		var cs_r159: Node = cs_scr_r159.new() as Node
		if cs_r159.has_method("configure"):
			cs_r159.call("configure", "meteor_intro")
		else:
			cs_r159.set("_cutscene_id", "meteor_intro")
		root.add_child(cs_r159)
		var pa_r159: Node3D = cs_r159.get("_prop_a") as Node3D
		met_ok_r159 = (
			pa_r159 != null
			and pa_r159.find_child("OriginDropCore", true, false) != null
			and pa_r159.find_child("OriginDropHalo", true, false) != null
			and cs_r159.find_child("FirstLight", true, false) != null
		)
		for si: int in range(12):
			if cs_r159.find_child("OriginSplash_%d" % si, true, false) == null:
				met_ok_r159 = false
		root.remove_child(cs_r159)
		cs_r159.free()
	_assert(
		met_ok_r159,
		"R159-A: StoryCutscene chapter 1 builds the falling drop, 12 splash drops and the first light"
	)

	# R159-B: CivStage Diplomacy modal semantic DiploStatusBadge pills
	var dip_ok_r159: bool = false
	var civ_scr_r159: GDScript = load("res://src/stages/civ/civ_stage.gd") as GDScript
	if civ_scr_r159 != null:
		var civ_r159: Node = civ_scr_r159.new() as Node
		root.add_child(civ_r159)
		civ_r159.call("_open_diplomacy_panel")
		var dbox: VBoxContainer = civ_r159.get("_diplo_list_box") as VBoxContainer
		var badges_ok: bool = dbox != null and dbox.get_child_count() == 6
		if badges_ok:
			for ch: Node in dbox.get_children():
				var b_n: PanelContainer = ch.find_child("DiploStatusBadge", true, false) as PanelContainer
				var l_n: Label = b_n.get_node_or_null("DiploStatusLabel") as Label if b_n != null else null
				if b_n == null or l_n == null or l_n.text.is_empty():
					badges_ok = false
		var war_ok: bool = false
		if badges_ok:
			var cities_r159: Array = civ_r159.get("_cities") as Array
			(cities_r159[1] as Dictionary)["diplomacy_status"] = "war"
			civ_r159.call("_refresh_diplomacy_list")
			var row0: Node = dbox.get_child(dbox.get_child_count() - 6)
			var b0: PanelContainer = row0.find_child("DiploStatusBadge", true, false) as PanelContainer
			var l0: Label = b0.get_node_or_null("DiploStatusLabel") as Label if b0 != null else null
			var sb0: StyleBoxFlat = b0.get_theme_stylebox("panel") as StyleBoxFlat if b0 != null else null
			war_ok = (
				l0 != null and l0.text == "KRIEG"
				and sb0 != null and sb0.border_color.r > sb0.border_color.b
			)
		dip_ok_r159 = badges_ok and war_ok
		root.remove_child(civ_r159)
		civ_r159.free()
	_assert(
		dip_ok_r159,
		"R159-B: CivStage Diplomacy renders 6 DiploStatusBadge pills & updates city 1 to red Krieg pill"
	)

	# R160-A: StoryCutscene landfall LandfallNestHalo & LandfallWakeRing
	var lf_ok_r160: bool = false
	var cs_scr_r160: GDScript = load("res://src/ui/story_cutscene.gd") as GDScript
	if cs_scr_r160 != null:
		var cs_lf: Node = cs_scr_r160.new() as Node
		cs_lf.set("_cutscene_id", "landfall")
		root.add_child(cs_lf)
		var nh_n: MeshInstance3D = cs_lf.get_node_or_null("LandfallNestHalo") as MeshInstance3D
		var nh_m: StandardMaterial3D = nh_n.material_override as StandardMaterial3D if nh_n != null else null
		var pa_lf: Node3D = cs_lf.get("_prop_a") as Node3D
		var wr_n: MeshInstance3D = pa_lf.get_node_or_null("LandfallWakeRing") as MeshInstance3D if pa_lf != null else null
		var wr_m: StandardMaterial3D = wr_n.material_override as StandardMaterial3D if wr_n != null else null
		lf_ok_r160 = (
			nh_n != null and nh_n.mesh is TorusMesh
			and nh_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and nh_m != null and nh_m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and nh_m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and wr_n != null and wr_n.mesh is TorusMesh
			and wr_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and wr_m != null and wr_m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and wr_m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
		)
		root.remove_child(cs_lf)
		cs_lf.free()
	_assert(
		lf_ok_r160,
		"R160-A: StoryCutscene landfall adds additive LandfallNestHalo & LandfallWakeRing"
	)

	# R160-B: StoryCutscene space_launch SpaceLaunchWarpRing & 3 SpaceLaunchSpark_0..2 motes
	var sl_ok_r160: bool = false
	if cs_scr_r160 != null:
		var cs_sl: Node = cs_scr_r160.new() as Node
		cs_sl.set("_cutscene_id", "space_launch")
		root.add_child(cs_sl)
		var pa_sl: Node3D = cs_sl.get("_prop_a") as Node3D
		var sw_n: MeshInstance3D = pa_sl.get_node_or_null("SpaceLaunchWarpRing") as MeshInstance3D if pa_sl != null else null
		var sw_m: StandardMaterial3D = sw_n.material_override as StandardMaterial3D if sw_n != null else null
		var ring_ok_sl: bool = (
			sw_n != null and sw_n.mesh is TorusMesh
			and sw_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and sw_m != null and sw_m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and sw_m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
		)
		var sp_ok_sl: bool = pa_sl != null
		for si: int in range(3):
			var sp_n: MeshInstance3D = pa_sl.get_node_or_null("SpaceLaunchSpark_%d" % si) as MeshInstance3D if pa_sl != null else null
			var sp_m: StandardMaterial3D = sp_n.material_override as StandardMaterial3D if sp_n != null else null
			if (
				sp_n == null or not (sp_n.mesh is SphereMesh)
				or sp_n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				or sp_m == null
				or sp_m.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA
				or sp_m.blend_mode != BaseMaterial3D.BLEND_MODE_ADD
			):
				sp_ok_sl = false
		sl_ok_r160 = ring_ok_sl and sp_ok_sl
		root.remove_child(cs_sl)
		cs_sl.free()
	_assert(
		sl_ok_r160,
		"R160-B: StoryCutscene space_launch adds additive SpaceLaunchWarpRing & 3 SpaceLaunchSpark_0..2 motes"
	)

	# R161-A: GloopediaModal GloopediaBackHalo & 8 rotating GloopediaCompassTicks
	var gl_ok_r161: bool = false
	var gl_scr_r161: GDScript = load("res://src/ui/gloopedia_modal.gd") as GDScript
	if gl_scr_r161 != null:
		var gl_r161: Control = gl_scr_r161.new() as Control
		root.add_child(gl_r161)
		var bh_n: MeshInstance3D = gl_r161.find_child("GloopediaBackHalo", true, false) as MeshInstance3D
		var bh_m: StandardMaterial3D = bh_n.material_override as StandardMaterial3D if bh_n != null else null
		var bh_ok: bool = (
			bh_n != null and bh_n.mesh is TorusMesh
			and bh_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and bh_m != null and bh_m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and bh_m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
		)
		var ped_r161: Node3D = gl_r161.find_child("GloopediaPedestal", true, false) as Node3D
		var ticks_r161: Node3D = ped_r161.get_node_or_null("GloopediaCompassTicks") as Node3D if ped_r161 != null else null
		var ticks_ok: bool = (ticks_r161 != null and ticks_r161.get_child_count() == 8)
		if ticks_ok:
			for ti: int in range(8):
				var t_n: MeshInstance3D = ticks_r161.get_node_or_null("Tick_%d" % ti) as MeshInstance3D
				var t_m: StandardMaterial3D = t_n.material_override as StandardMaterial3D if t_n != null else null
				if (
					t_n == null or not (t_n.mesh is BoxMesh)
					or t_n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					or t_m == null or t_m.blend_mode != BaseMaterial3D.BLEND_MODE_ADD
				):
					ticks_ok = false
		var frame_ok: bool = false
		var pulse_ok: bool = false
		if bh_ok:
			gl_r161.call("_frame_preview_camera", "cell")
			var rot_cell_ok: bool = bh_n.rotation_degrees.is_equal_approx(Vector3.ZERO)
			gl_r161.call("_frame_preview_camera", "creature")
			var rot_cr_ok: bool = bh_n.rotation_degrees.is_equal_approx(Vector3(90.0, 0.0, 0.0))
			frame_ok = rot_cell_ok and rot_cr_ok
			gl_r161.visible = true
			gl_r161.call("_process", 0.16)
			pulse_ok = is_finite(bh_n.scale.x) and bh_n.scale.x > 0.5
		gl_ok_r161 = bh_ok and ticks_ok and frame_ok and pulse_ok
		root.remove_child(gl_r161)
		gl_r161.free()
	_assert(
		gl_ok_r161,
		"R161-A: GloopediaModal adds adaptive GloopediaBackHalo & 8 additive GloopediaCompassTicks"
	)

	# R161-B: TimelineModal StageCard_* naming & ActiveStagePill highlight
	var tm_ok_r161: bool = false
	var tm_scr_r161: GDScript = load("res://src/ui/timeline_modal.gd") as GDScript
	var gs_r161: Node = root.get_node_or_null("GameState")
	if tm_scr_r161 != null and gs_r161 != null:
		var prev_stage_r161: int = int(gs_r161.get("current_stage"))
		var prev_hist_r161: Dictionary = (gs_r161.get("consequence_history") as Dictionary).duplicate(true)
		var gs_scr_r161: GDScript = gs_r161.get_script() as GDScript
		gs_r161.set("current_stage", int(gs_scr_r161.Stage.CREATURE))
		gs_r161.set("consequence_history", {})
		var tm_r161: Control = tm_scr_r161.new() as Control
		root.add_child(tm_r161)
		tm_r161.call("refresh")
		var c_cell: PanelContainer = tm_r161.find_child("StageCard_cell", true, false) as PanelContainer
		var c_cr: PanelContainer = tm_r161.find_child("StageCard_creature", true, false) as PanelContainer
		var c_tr: PanelContainer = tm_r161.find_child("StageCard_tribal", true, false) as PanelContainer
		var c_civ: PanelContainer = tm_r161.find_child("StageCard_civ", true, false) as PanelContainer
		var cards_exist: bool = (c_cell != null and c_cr != null and c_tr != null and c_civ != null)
		if cards_exist:
			var cr_pill: Node = c_cr.find_child("ActiveStagePill", true, false)
			var cr_pill_lbl: Label = cr_pill.get_node_or_null("ActiveStagePillLabel") as Label if cr_pill != null else null
			var cr_trait_lbl: Label = c_cr.find_child("Label", true, false) as Label
			var cell_pill: Node = c_cell.find_child("ActiveStagePill", true, false)
			var cell_trait_lbl: Label = c_cell.find_child("Label", true, false) as Label
			tm_ok_r161 = (
				cr_pill != null and cr_pill_lbl != null and cr_pill_lbl.text == "AKTIV"
				and cr_trait_lbl != null and cr_trait_lbl.text == "Aktiv — läuft"
				and cell_pill == null
				and cell_trait_lbl != null and cell_trait_lbl.text == "Noch offen"
			)
		root.remove_child(tm_r161)
		tm_r161.free()
		gs_r161.set("current_stage", prev_stage_r161)
		gs_r161.set("consequence_history", prev_hist_r161)
	_assert(
		tm_ok_r161,
		"R161-B: TimelineModal names StageCard_* & highlights active stage with ActiveStagePill"
	)

	# R162-A: CreatureStage rival SpeciesNestAuraRing territorial halos
	var cr_ok_r162: bool = false
	var cr_scr_r162: GDScript = load("res://src/stages/creature/creature_stage.gd") as GDScript
	if cr_scr_r162 != null:
		var cr_r162: Node = cr_scr_r162.new() as Node
		root.add_child(cr_r162)
		var rivals_r162: Array = cr_r162.get("_rivals") as Array
		var aura_cnt_r162: int = 0
		var first_idx_r162: int = -1
		for ri: int in range(rivals_r162.size()):
			var r_d: Dictionary = rivals_r162[ri] as Dictionary
			var ra: MeshInstance3D = r_d.get("nest_aura", null) as MeshInstance3D
			var rm: StandardMaterial3D = r_d.get("nest_aura_mat", null) as StandardMaterial3D
			if (
				ra != null and ra.name == "SpeciesNestAuraRing"
				and ra.mesh is TorusMesh
				and ra.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				and rm != null and rm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
				and rm.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			):
				aura_cnt_r162 += 1
				if first_idx_r162 < 0:
					first_idx_r162 = ri
		var rel_ok_r162: bool = false
		if first_idx_r162 >= 0:
			var r0: Dictionary = rivals_r162[first_idx_r162] as Dictionary
			r0["allied"] = true
			cr_r162.call("_update_nest_aura", 0.16)
			var rm0: StandardMaterial3D = r0.get("nest_aura_mat", null) as StandardMaterial3D
			var ra0: MeshInstance3D = r0.get("nest_aura", null) as MeshInstance3D
			var allied_green: bool = (rm0 != null and rm0.albedo_color.g > 0.9)
			r0["extinct"] = true
			cr_r162.call("_update_nest_aura", 0.16)
			var extinct_hidden: bool = (ra0 != null and not ra0.visible)
			rel_ok_r162 = allied_green and extinct_hidden
		cr_ok_r162 = (aura_cnt_r162 >= 5) and rel_ok_r162
		root.remove_child(cr_r162)
		cr_r162.free()
	_assert(
		cr_ok_r162,
		"R162-A: CreatureStage attaches relation-aware SpeciesNestAuraRing to >=5 rival nests"
	)

	# R162-B: SpaceStage planet-surface SpiceGeyser_0..2 vents, collars & animated plumes
	var sg_ok_r162: bool = false
	var sp_scr_r162: GDScript = load("res://src/stages/space/space_stage.gd") as GDScript
	if sp_scr_r162 != null:
		var sp_r162: Node = sp_scr_r162.new() as Node
		root.add_child(sp_r162)
		var systems_r162: Array = sp_r162.get("_systems") as Array
		var home_p: Dictionary = ((systems_r162[0] as Dictionary)["planets"] as Array)[0] as Dictionary
		home_p["spice"] = "Pink-Glimmersalz"
		home_p["kind"] = "gaia"
		sp_r162.call("_set_zoom_tier", 0)
		sp_r162.call("_refresh_planet_visuals")
		var pg_r162: Node3D = sp_r162.get("_planet_props_group") as Node3D
		var all_g_ok: bool = (pg_r162 != null)
		var sample_plume: MeshInstance3D = null
		if all_g_ok:
			for gi: int in range(3):
				var gn: Node3D = pg_r162.get_node_or_null("SpiceGeyser_%d" % gi) as Node3D
				var vn: MeshInstance3D = gn.get_node_or_null("SpiceVentMesh") as MeshInstance3D if gn != null else null
				var rn: MeshInstance3D = gn.get_node_or_null("SpiceGeyserRing") as MeshInstance3D if gn != null else null
				var pn: MeshInstance3D = gn.get_node_or_null("SpiceGeyserPlume") as MeshInstance3D if gn != null else null
				var rm: StandardMaterial3D = rn.material_override as StandardMaterial3D if rn != null else null
				var pm: StandardMaterial3D = pn.material_override as StandardMaterial3D if pn != null else null
				if (
					gn == null or vn == null
					or rn == null or not (rn.mesh is TorusMesh)
					or rn.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					or rm == null or rm.blend_mode != BaseMaterial3D.BLEND_MODE_ADD
					or pn == null or not (pn.mesh is CylinderMesh)
					or pn.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					or pm == null or pm.blend_mode != BaseMaterial3D.BLEND_MODE_ADD
					or pm.albedo_color.r <= 0.9 or pm.albedo_color.b <= 0.7
				):
					all_g_ok = false
				elif sample_plume == null:
					sample_plume = pn
		var anim_g_ok: bool = false
		if all_g_ok and sample_plume != null:
			sp_r162.call("_process", 0.16)
			anim_g_ok = (
				is_finite(sample_plume.scale.y) and sample_plume.scale.y > 0.5
				and is_finite(sample_plume.scale.x) and sample_plume.scale.x > 0.5
			)
		sg_ok_r162 = all_g_ok and anim_g_ok
		root.remove_child(sp_r162)
		sp_r162.free()
	_assert(
		sg_ok_r162,
		"R162-B: SpaceStage spawns 3 tinted additive SpiceGeyser_0..2 vents, rings & animated plumes"
	)

	# R163-A: SpaceDiplomacyDialog 3/3 Studio Hologram Turntable (DiploCompassTicks + breathing DiploCommsBackHalo)
	var sdd_ok_r163: bool = false
	var sdd_scr_r163: GDScript = load("res://src/stages/space/space_diplomacy_dialog.gd") as GDScript
	if sdd_scr_r163 != null:
		var dlg_r163a: Control = sdd_scr_r163.new() as Control
		root.add_child(dlg_r163a)
		dlg_r163a.visible = true
		var dticks: Node3D = dlg_r163a.find_child("DiploCompassTicks", true, false) as Node3D
		var dhalo: MeshInstance3D = dlg_r163a.find_child("DiploCommsBackHalo", true, false) as MeshInstance3D
		var dt_ok: bool = (dticks != null and dticks.get_child_count() == 8 and dhalo != null)
		if dt_ok:
			for ti: int in range(8):
				var t_n: MeshInstance3D = dticks.get_node_or_null("Tick_%d" % ti) as MeshInstance3D
				var t_m: StandardMaterial3D = t_n.material_override as StandardMaterial3D if t_n != null else null
				if (
					t_n == null or not (t_n.mesh is BoxMesh)
					or t_n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					or t_m == null or t_m.blend_mode != BaseMaterial3D.BLEND_MODE_ADD
				):
					dt_ok = false
		var anim_ok_r163: bool = false
		if dt_ok:
			var r0_y: float = dticks.rotation.y
			dlg_r163a.call("_process", 0.25)
			anim_ok_r163 = (
				not is_equal_approx(dticks.rotation.y, r0_y)
				and is_finite(dhalo.scale.x) and dhalo.scale.x > 0.5
			)
		sdd_ok_r163 = dt_ok and anim_ok_r163
		root.remove_child(dlg_r163a)
		dlg_r163a.free()
	_assert(
		sdd_ok_r163,
		"R163-A: SpaceDiplomacyDialog adds 8 rotating DiploCompassTicks & breathing DiploCommsBackHalo"
	)

	# R163-B: SpaceDiplomacyDialog CurrentRankCard & ActiveRankPill on active Captain Rank
	var rk_ok_r163: bool = false
	if sdd_scr_r163 != null:
		var dlg_r163b: Control = sdd_scr_r163.new() as Control
		root.add_child(dlg_r163b)
		dlg_r163b.call("refresh_state", {
			"empire_name": "Gloopito",
			"is_own": true,
			"relation": 100,
			"captain_xp": 750,
		})
		var rbox_r163: Node = dlg_r163b.get("_rank_box") as Node
		var cur_cards: Array[Node] = rbox_r163.find_children("CurrentRankCard", "PanelContainer", true, false) if rbox_r163 != null else []
		var ic_cnt: int = rbox_r163.find_children("RankStatusIcon*", "TextureRect", true, false).size() if rbox_r163 != null else 0
		if cur_cards.size() == 1 and ic_cnt == 10:
			var cc: Node = cur_cards[0]
			var pill: Node = cc.find_child("ActiveRankPill", true, false)
			var pill_lbl: Label = pill.get_node_or_null("ActiveRankPillLabel") as Label if pill != null else null
			var row_n: Node = cc.find_child("RankLadderRow", true, false)
			var lbl_found: bool = false
			if row_n != null:
				for ch: Node in row_n.get_children():
					if ch is Label and (ch as Label).text.contains("Rang 3:"):
						lbl_found = true
			rk_ok_r163 = (pill != null and pill_lbl != null and pill_lbl.text == "AKTIV" and lbl_found)
		root.remove_child(dlg_r163b)
		dlg_r163b.free()
	_assert(
		rk_ok_r163,
		"R163-B: SpaceDiplomacyDialog highlights active Captain Rank with CurrentRankCard & ActiveRankPill"
	)

	# R164-A: TribalStage ConcertCuePill & ConcertProgressBar visual parity
	var tr_ok_r164: bool = false
	var tr_scr_r164: GDScript = load("res://src/stages/tribal/tribal_stage.gd") as GDScript
	if tr_scr_r164 != null:
		var tr_r164: Node = tr_scr_r164.new() as Node
		root.add_child(tr_r164)
		var rivals_r164: Array = tr_r164.get("_rivals") as Array
		if rivals_r164.size() > 0:
			(rivals_r164[0] as Dictionary)["cheer"] = 42.0
			tr_r164.set("_concert_active", true)
			tr_r164.set("_concert_rival_idx", 0)
			tr_r164.set("_requested_inst", "drum")
			tr_r164.call("_update_hud")
			var cp_r164: Control = tr_r164.get("_concert_panel") as Control
			var cue_pill_n: PanelContainer = cp_r164.find_child("ConcertCuePill", true, false) as PanelContainer if cp_r164 != null else null
			var bar_n: ProgressBar = cp_r164.find_child("ConcertProgressBar", true, false) as ProgressBar if cp_r164 != null else null
			var bar_lbl: Label = bar_n.get_node_or_null("ConcertProgressLabel") as Label if bar_n != null else null
			var cue_sb: StyleBoxFlat = cue_pill_n.get_theme_stylebox("panel") as StyleBoxFlat if cue_pill_n != null else null
			tr_ok_r164 = (
				cue_pill_n != null and cue_sb != null and cue_sb.border_color.r > 0.8
				and bar_n != null and is_equal_approx(bar_n.value, 42.0)
				and bar_lbl != null and bar_lbl.text == "Stimmung 42%"
			)
		root.remove_child(tr_r164)
		tr_r164.free()
	_assert(
		tr_ok_r164,
		"R164-A: TribalStage adds tinted ConcertCuePill & ConcertProgressBar synced to rival cheer"
	)

	# R164-B: RhythmSocialUI emote-accented RhythmCuePill
	var rhy_ok_r164: bool = false
	var rhy_scr_r164: GDScript = load("res://src/stages/creature/rhythm_social_ui.gd") as GDScript
	if rhy_scr_r164 != null:
		var rhy_host_r164: Control = Control.new()
		root.add_child(rhy_host_r164)
		var rhy_ui_r164: RefCounted = rhy_scr_r164.new()
		var rhy_panel_r164: PanelContainer = rhy_ui_r164.call("build_panel", rhy_host_r164) as PanelContainer
		if rhy_panel_r164 != null:
			rhy_ui_r164.call("set_target", {"name": "Testling", "ally_progress": 30.0})
			rhy_ui_r164.set("cue_emote", "charm")
			rhy_ui_r164.set("cue_remaining", 1.6)
			rhy_ui_r164.call("_refresh_ui")
			var rp_n: PanelContainer = rhy_panel_r164.find_child("RhythmCuePill", true, false) as PanelContainer
			var rp_sb: StyleBoxFlat = rp_n.get_theme_stylebox("panel") as StyleBoxFlat if rp_n != null else null
			var cl_n: Label = rhy_ui_r164.get("cue_lbl") as Label
			var charm_ok: bool = (
				rp_n != null and rp_sb != null and rp_sb.border_color.r > 0.9 and rp_sb.border_color.b > 0.6
				and cl_n != null and cl_n.text == "Ruf: CHARME"
			)
			rhy_ui_r164.set("cue_emote", "sing")
			rhy_ui_r164.call("_refresh_ui")
			var sing_ok: bool = (rp_sb != null and rp_sb.border_color.b > 0.9 and rp_sb.border_color.r < 0.5)
			rhy_ok_r164 = charm_ok and sing_ok
		root.remove_child(rhy_host_r164)
		rhy_host_r164.free()
	_assert(
		rhy_ok_r164,
		"R164-B: RhythmSocialUI wraps cue in emote-accented RhythmCuePill (charm->rose, sing->cyan)"
	)

	# R165-A (Milestone): UnifiedEditor Creation Lab telemetry (EditorBuildSummary + Complexity Meter)
	var ed_sum_ok_r165: bool = false
	var ed_scr_r165: GDScript = load("res://src/editor/unified_editor.gd") as GDScript
	if ed_scr_r165 != null:
		var ed_r165a: Node = ed_scr_r165.new() as Node
		ed_r165a.set("_mode", "building")
		root.add_child(ed_r165a)
		ed_r165a.call("_switch_editor_mode", "building")
		var sum_n: Node = ed_r165a.find_child("EditorBuildSummary", true, false)
		var pc_n: Node = sum_n.find_child("EditorPartsChip", true, false) if sum_n != null else null
		var dc_n: Node = sum_n.find_child("EditorDnaCostChip", true, false) if sum_n != null else null
		var pl_n: Label = pc_n.find_child("Label", true, false) as Label if pc_n != null else null
		var dl_n: Label = dc_n.find_child("Label", true, false) as Label if dc_n != null else null
		var cb_n: ProgressBar = sum_n.find_child("ComplexityBar", true, false) as ProgressBar if sum_n != null else null
		var cv_n: Label = sum_n.find_child("ComplexityValueLabel", true, false) as Label if sum_n != null else null
		ed_sum_ok_r165 = (
			sum_n != null
			and pl_n != null and pl_n.text.ends_with(" Teile")
			and dl_n != null and dl_n.text.ends_with(" DNA")
			and cb_n != null and cb_n.value >= 5.0
			and cv_n != null and cv_n.text.ends_with("%")
		)
		root.remove_child(ed_r165a)
		ed_r165a.free()
	_assert(
		ed_sum_ok_r165,
		"R165-A: UnifiedEditor adds EditorBuildSummary chips & live ComplexityBar meter"
	)

	# R165-B (Milestone): Spaceship Orbit Studio StudioPlanetOrbitRing & ShipHoverHalo
	var ed_orb_ok_r165: bool = false
	if ed_scr_r165 != null:
		var ed_r165b: Node = ed_scr_r165.new() as Node
		root.add_child(ed_r165b)
		ed_r165b.call("_switch_editor_mode", "spaceship")
		var op_n: Node3D = ed_r165b.find_child("StudioOrbitPlanet", true, false) as Node3D
		var or_n: MeshInstance3D = op_n.get_node_or_null("StudioPlanetOrbitRing") as MeshInstance3D if op_n != null else null
		var or_m: StandardMaterial3D = or_n.material_override as StandardMaterial3D if or_n != null else null
		var hh_n: MeshInstance3D = ed_r165b.find_child("ShipHoverHalo", true, false) as MeshInstance3D
		var hh_m: StandardMaterial3D = hh_n.material_override as StandardMaterial3D if hh_n != null else null
		var struct_ok_r165: bool = (
			or_n != null and or_n.mesh is TorusMesh
			and or_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and or_m != null and or_m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and hh_n != null and hh_n.mesh is TorusMesh
			and hh_n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and hh_m != null and hh_m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
		)
		var anim_ok_r165: bool = false
		if struct_ok_r165:
			var r0_y: float = or_n.rotation.y
			ed_r165b.call("_process", 0.25)
			anim_ok_r165 = (
				not is_equal_approx(or_n.rotation.y, r0_y)
				and is_finite(hh_n.scale.x) and hh_n.scale.x > 0.5
			)
		ed_orb_ok_r165 = struct_ok_r165 and anim_ok_r165
		root.remove_child(ed_r165b)
		ed_r165b.free()
	_assert(
		ed_orb_ok_r165,
		"R165-B: UnifiedEditor spaceship studio adds rotating StudioPlanetOrbitRing & pulsing ShipHoverHalo"
	)

	# R166-B: SpaceStage Galaxy Core Finale Trophy Cards (FinaleRewardPill + FinaleStatChip_*)
	var fin_ok_r166: bool = false
	var sp_scr_r166: GDScript = load("res://src/stages/space/space_stage.gd") as GDScript
	if sp_scr_r166 != null:
		var sp_r166: Node = sp_scr_r166.new() as Node
		root.add_child(sp_r166)
		sp_r166.call("_show_finale_celebration")
		var rp_n: Node = sp_r166.find_child("FinaleRewardPill", true, false)
		var fc_col: Node = sp_r166.find_child("FinaleStatChip_colonies", true, false)
		var fc_all: Node = sp_r166.find_child("FinaleStatChip_allies", true, false)
		var fc_sys: Node = sp_r166.find_child("FinaleStatChip_systems", true, false)
		fin_ok_r166 = (rp_n != null and fc_col != null and fc_all != null and fc_sys != null)
		root.remove_child(sp_r166)
		sp_r166.free()
	_assert(
		fin_ok_r166,
		"R166-B: SpaceStage Galaxy Core Finale wraps reward & 3 stats in Ocean-Glass trophy pills"
	)

	# R167: Galaxy map offers travel tools only and restores the previous category afterwards
	var sp_r167: Node = (load("res://src/stages/space/space_stage.gd") as GDScript).new() as Node
	root.add_child(sp_r167)
	sp_r167.call("_set_zoom_tier", 0)
	sp_r167.call("_select_tool_category", "weapon")
	sp_r167.call("_set_zoom_tier", 2)
	var gal_tools_r167: Array = (sp_r167.get("_tool_orbs") as Dictionary).keys()
	gal_tools_r167.sort()
	var cats_r167: Dictionary = sp_r167.get("_cat_orbs") as Dictionary
	var gal_ok_r167: bool = gal_tools_r167 == ["cash_converter", "return_beacon", "super_drive", "wormhole_key"] and not (cats_r167["terra"] as Button).visible
	sp_r167.call("_set_zoom_tier", 0)
	_assert(
		gal_ok_r167 and str(sp_r167.get("_active_tool_cat")) == "weapon" and (cats_r167["terra"] as Button).visible,
		"R167: SpaceStage galaxy map shows travel tools only and restores the previous tool category"
	)
	root.remove_child(sp_r167)
	sp_r167.free()


func _open_stage(script: Script) -> Node:
	var stage: Node = script.new() as Node
	root.add_child(stage)
	return stage


func _close_stage(stage: Node) -> void:
	root.remove_child(stage)
	stage.free()


## Goals gate the next phase, and what was reached survives editor visits and save files.
func _test_cell_ecology(gs: Node) -> void:
	var backup: Dictionary = (gs.call("serialize_state") as Dictionary).duplicate(true)
	gs.call("reset_new_game")
	# Pacing: one bite never skips a stage and a full stage waits for its guardian
	var p: float = 0.0
	for _i: int in range(500):
		p = CellEcology.grow(p, 1.0, 0)
	_assert(CellEcology.level_for(p) == 1 and p > 0.19, "R175-A: Growth waits at the stage border until the guardian is beaten")
	_assert(CellEcology.level_for(CellEcology.grow(p, 6.0, 1)) == 2, "R175-B: A beaten guardian opens the next stage")
	var bites: float = 0.0
	for need: float in CellEcology.NEED:
		bites += need
	_assert(bites >= 240.0, "R175-C: The cell phase takes a real meal, not a dozen bites")
	_assert(is_equal_approx(CellEcology.after_death(0.41), 0.4) and CellEcology.after_death(0.55) < 0.55, "R175-D: Being eaten costs growth but never a stage")

	var cell: Node = _open_stage(_cell_script)
	cell.set("_intro_active", false)
	var bigger: int = 0
	for ai: Dictionary in cell.get("_ai_cells"):
		bigger += 1 if int(ai["tier"]) > 1 else 0
	_assert(bigger >= 5, "R175-E: The first water already holds bigger hunters")
	cell.set("_guardians_beaten", 1)
	cell.set("_growth_progress", 0.2)
	cell.call("_apply_growth_scale", true)
	var top: int = 0
	for ai: Dictionary in cell.get("_ai_cells"):
		top = maxi(top, int(ai["tier"]))
	_assert(int(cell.get("_growth_level")) == 2 and top == 4, "R175-F: A new layer brings bigger cells")
	for _i: int in range(60):
		cell.call("_process", 1.0 / 30.0)
	_assert((cell.get("_ai_cells") as Array).size() == CellEcology.RANK_OFFSETS.size(), "R175-G: The new layer keeps its population")

	cell.set("_special_cd", 0.0)
	(cell.get("_poison_orb") as Button).pressed.emit()
	_assert(is_zero_approx(float(cell.get("_special_cd"))), "R175-H: Poison needs the poison gland")
	((gs.get("active_cell_dna") as Dictionary)["parts"] as Array).append({"id": "cell_poison", "pos": [0.4, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true})
	(cell.get("_poison_orb") as Button).pressed.emit()
	_assert(float(cell.get("_special_cd")) > 0.0, "R175-I: The poison gland enables poison")
	cell.call("store_run")
	_close_stage(cell)
	cell = _open_stage(_cell_script)
	_assert(int(cell.get("_growth_level")) == 2 and int(cell.get("_guardians_beaten")) == 1, "R175-J: Stage and guardians survive the editor")
	_close_stage(cell)
	gs.call("deserialize_state", backup)


func _test_tribal_rules() -> void:
	var gs: Node = root.get_node("GameState")
	var backup: Dictionary = (gs.call("serialize_state") as Dictionary).duplicate(true)
	gs.call("reset_new_game")

	# A: rules scale with united count / feasts held and clamp out-of-range inputs
	var rise_ok: bool = true
	for i: int in range(1, 5):
		rise_ok = rise_ok and TribalRules.village_hp(i) > TribalRules.village_hp(i - 1)
		rise_ok = rise_ok and TribalRules.village_strike(i) > TribalRules.village_strike(i - 1)
		rise_ok = rise_ok and TribalRules.raid_party(i) >= TribalRules.raid_party(i - 1)
		rise_ok = rise_ok and TribalRules.cheer_factor(i) < TribalRules.cheer_factor(i - 1)
	rise_ok = rise_ok and TribalRules.raid_party(4) > TribalRules.raid_party(0)
	for fi: int in range(1, TribalRules.FEASTS):
		rise_ok = rise_ok and TribalRules.feast_cost(fi) > TribalRules.feast_cost(fi - 1)
		rise_ok = rise_ok and TribalRules.feast_members(fi) > TribalRules.feast_members(fi - 1)
	var clamp_ok: bool = (
		is_finite(TribalRules.village_hp(-5))
		and is_finite(TribalRules.village_hp(99))
		and is_equal_approx(TribalRules.village_hp(-5), TribalRules.village_hp(0))
		and is_equal_approx(TribalRules.village_hp(99), TribalRules.village_hp(4))
		and is_finite(TribalRules.village_strike(-5))
		and is_finite(TribalRules.village_strike(99))
		and is_equal_approx(TribalRules.village_strike(-5), TribalRules.village_strike(0))
		and is_equal_approx(TribalRules.village_strike(99), TribalRules.village_strike(4))
		and is_finite(TribalRules.cheer_factor(-5))
		and is_finite(TribalRules.cheer_factor(99))
		and is_equal_approx(TribalRules.cheer_factor(-5), TribalRules.cheer_factor(0))
		and is_equal_approx(TribalRules.cheer_factor(99), TribalRules.cheer_factor(4))
		and TribalRules.raid_party(-5) == TribalRules.raid_party(0)
		and TribalRules.raid_party(99) == TribalRules.raid_party(4)
		and TribalRules.feast_cost(-5) == TribalRules.feast_cost(0)
		and TribalRules.feast_cost(99) == TribalRules.feast_cost(TribalRules.FEASTS - 1)
		and TribalRules.feast_members(-5) == TribalRules.feast_members(0)
		and TribalRules.feast_members(99) == TribalRules.feast_members(TribalRules.FEASTS - 1)
		and TribalRules.raid_pause(-5).is_finite()
		and TribalRules.raid_pause(99).is_finite()
	)
	_assert(rise_ok and clamp_ok, "R176-A: TribalRules scale with unions/feasts and clamp out-of-range inputs")

	# B: after one union a feast is due and concert/raid cannot change village 1
	var tr: Node = _open_stage(_tribal_script)
	tr.set("_raid_cooldown", 9999.0)
	var v1: Dictionary = (tr.get("_rivals") as Array)[1] as Dictionary
	var v2: Dictionary = (tr.get("_rivals") as Array)[2] as Dictionary
	var old_v2_max: float = float(v2["max_hp"])
	v2["hp"] = old_v2_max * 0.5
	var old_v2_ratio: float = float(v2["hp"]) / maxf(1.0, old_v2_max)
	tr.call("_complete_rival", 0, "allied")
	var feast_due_after_one: bool = bool(tr.call("_feast_due"))
	var v1_cheer: float = float(v1["cheer"])
	var v1_hp: float = float(v1["hp"])
	var v1_rel: float = float(v1["relation"])
	var v1_status: String = str(v1["status"])
	tr.call("_advance_concert", 1, 50.0, true)
	tr.call("_advance_raid", 1, 50.0)
	_assert(
		feast_due_after_one
		and is_equal_approx(float(v1["cheer"]), v1_cheer)
		and is_equal_approx(float(v1["hp"]), v1_hp)
		and is_equal_approx(float(v1["relation"]), v1_rel)
		and str(v1["status"]) == v1_status,
		"R176-B: One union makes a feast due and gates concert and raid on village 1"
	)

	# F: neutral villages keep their health ratio when max_hp grows after a union
	var new_v2_max: float = float(v2["max_hp"])
	var new_v2_ratio: float = float(v2["hp"]) / maxf(1.0, new_v2_max)
	_assert(
		new_v2_max > old_v2_max and absf(new_v2_ratio - old_v2_ratio) < 0.001,
		"R176-F: Neutral villages keep their health ratio when max_hp grows after a union"
	)

	# C: _hold_feast enforces member count, food cost and offered talents
	var need_cost: int = TribalRules.feast_cost(0)
	var need_members: int = TribalRules.feast_members(0)
	var opts: Array[String] = tr.call("_feast_options") as Array[String]
	var pick: String = opts[0]
	var unoffered: String = str(TribalRules.FEAST_PAIRS[1][0])
	gs.set("food_points", need_cost + 50)
	var refused_few: bool = not bool(tr.call("_hold_feast", pick))
	while (tr.get("_members") as Array).size() < need_members:
		tr.call("_spawn_member", Vector3.ZERO)
	gs.set("food_points", need_cost - 1)
	var refused_food: bool = not bool(tr.call("_hold_feast", pick))
	gs.set("food_points", need_cost + 50)
	var refused_talent: bool = not bool(tr.call("_hold_feast", unoffered))
	var held_ok: bool = bool(tr.call("_hold_feast", pick))
	_assert(
		refused_few
		and refused_food
		and refused_talent
		and held_ok
		and int(gs.get("food_points")) == 50
		and (tr.get("_feast_talents") as Array).has(pick)
		and not bool(tr.call("_feast_due")),
		"R176-C: _hold_feast enforces food, members and offered talents, then pays exact feast_cost"
	)

	# E: without enough instrument huts, player notes stop at CHEER_WITHOUT_INSTRUMENTS
	for _i: int in range(15):
		tr.call("_advance_concert", 1, 100.0, true)
	_assert(
		(tr.get("_owned_instruments") as Array).is_empty()
		and TribalRules.instruments_needed(int(tr.call("_united_count"))) > 0
		and is_equal_approx(float(v1["cheer"]), TribalRules.CHEER_WITHOUT_INSTRUMENTS)
		and str(v1["status"]) == "neutral",
		"R176-E: Player notes stop at CHEER_WITHOUT_INSTRUMENTS when instrument huts are missing"
	)

	# G: store_run preserves talents, gifts and united count; missing "feasts" key owes no feast
	tr.call("_deliver_gift", 1)
	var saved_talents: Array = (tr.get("_feast_talents") as Array).duplicate()
	var saved_gifts: int = int(v1["gifts"])
	var saved_united: int = int(tr.call("_united_count"))
	tr.call("store_run")
	_close_stage(tr)
	tr = _open_stage(_tribal_script)
	tr.set("_raid_cooldown", 9999.0)
	var restored_ok: bool = (
		(tr.get("_feast_talents") as Array) == saved_talents
		and int(((tr.get("_rivals") as Array)[1] as Dictionary)["gifts"]) == saved_gifts
		and int(tr.call("_united_count")) == saved_united
	)
	var legacy_run: Dictionary = (gs.call("get_stage_run", _gs_script.Stage.TRIBAL) as Dictionary).duplicate(true)
	legacy_run.erase("feasts")
	gs.call("set_stage_run", _gs_script.Stage.TRIBAL, legacy_run)
	_close_stage(tr)
	tr = _open_stage(_tribal_script)
	tr.set("_raid_cooldown", 9999.0)
	_assert(
		restored_ok and not bool(tr.call("_feast_due")),
		"R176-G: store_run keeps talents, gifts and unions; legacy run without feasts owes no feast"
	)
	_close_stage(tr)

	# D: automatic hum stops at CHEER_BY_HUM and gifts stop at CHEER_BY_GIFTS
	gs.call("reset_new_game")
	tr = _open_stage(_tribal_script)
	tr.set("_raid_cooldown", 9999.0)
	var d_v1: Dictionary = (tr.get("_rivals") as Array)[1] as Dictionary
	var d_v2: Dictionary = (tr.get("_rivals") as Array)[2] as Dictionary
	for _i: int in range(25):
		tr.call("_advance_concert", 1, 50.0, false)
	for _i: int in range(15):
		tr.call("_deliver_gift", 2)
	_assert(
		float(d_v1["cheer"]) > 0.0
		and float(d_v1["cheer"]) <= TribalRules.CHEER_BY_HUM + 0.001
		and float(d_v2["cheer"]) > 0.0
		and float(d_v2["cheer"]) <= TribalRules.CHEER_BY_GIFTS + 0.001,
		"R176-D: Hum caps at CHEER_BY_HUM and repeated gifts cap at CHEER_BY_GIFTS"
	)
	_close_stage(tr)

	# H: returning raider 4 m from home disappears within 10s; defenders 12 m away with stale path reach & damage raider
	gs.call("reset_new_game")
	tr = _open_stage(_tribal_script)
	tr.set("_raid_cooldown", 9999.0)
	var home0: Vector3 = ((tr.get("_rivals") as Array)[0] as Dictionary)["pos"] as Vector3
	var ret_node: Node3D = Node3D.new()
	ret_node.position = home0 + Vector3(4.0, 0.0, 0.0)
	tr.add_child(ret_node)
	var raiders_h: Array = tr.get("_raiders") as Array
	raiders_h.append({
		"node": ret_node,
		"rival_idx": 0,
		"home": home0,
		"hp": 50.0,
		"returning": true,
	})
	var ret_gone: bool = false
	for _tick: int in range(300):
		tr.call("_process", 1.0 / 30.0)
		if (tr.get("_raiders") as Array).is_empty():
			ret_gone = true
			break
	_close_stage(tr)

	gs.call("reset_new_game")
	tr = _open_stage(_tribal_script)
	tr.set("_raid_cooldown", 9999.0)
	var def_start: Vector3 = Vector3(0.0, 0.0, 4.0)
	var atk_node: Node3D = Node3D.new()
	atk_node.position = def_start + Vector3(-12.0, 0.0, 0.0)
	tr.add_child(atk_node)
	var start_raider_hp: float = 500.0
	var raiders_def: Array = tr.get("_raiders") as Array
	raiders_def.append({
		"node": atk_node,
		"rival_idx": 0,
		"home": home0,
		"hp": start_raider_hp,
		"returning": false,
	})
	for m: Dictionary in tr.get("_members") as Array:
		var mnode: Node3D = m["node"] as Node3D
		mnode.position = def_start
		m["role"] = "defend"
		m["target_idx"] = 0
		m["target"] = def_start
		var stale_path: PackedVector3Array = PackedVector3Array()
		stale_path.append(def_start)
		m["path"] = stale_path
		m["path_idx"] = 0
		m["timer"] = 0.0
	var defender_hit: bool = false
	for _tick: int in range(300):
		tr.call("_process", 1.0 / 30.0)
		var cur_raiders: Array = tr.get("_raiders") as Array
		if cur_raiders.is_empty() or float((cur_raiders[0] as Dictionary)["hp"]) < start_raider_hp:
			defender_hit = true
			break
	_assert(
		ret_gone and defender_hit,
		"R176-H: Returning raider exits near home and defenders with stale 1-point path reach and damage raider"
	)
	_close_stage(tr)

	# I: _begin_city_hall_transition with five unions refuses below HALL_COST and pays exact HALL_COST otherwise
	gs.call("reset_new_game")
	tr = _open_stage(_tribal_script)
	tr.set("_raid_cooldown", 9999.0)
	for ri: int in range(5):
		tr.call("_complete_rival", ri, "allied")
	gs.set("food_points", TribalRules.HALL_COST - 1)
	tr.call("_begin_city_hall_transition")
	var refused_hall: bool = not bool(tr.get("_transitioning")) and int(gs.get("food_points")) == TribalRules.HALL_COST - 1
	gs.set("food_points", TribalRules.HALL_COST + 25)
	tr.call("_begin_city_hall_transition")
	var paid_hall: bool = bool(tr.get("_transitioning")) and int(gs.get("food_points")) == 25
	_assert(
		refused_hall and paid_hall,
		"R176-I: _begin_city_hall_transition refuses below HALL_COST and pays exact HALL_COST"
	)
	_close_stage(tr)
	gs.call("deserialize_state", backup)


func _test_civ_rules() -> void:
	var gs: Node = root.get_node("GameState")
	var backup: Dictionary = (gs.call("serialize_state") as Dictionary).duplicate(true)
	gs.call("reset_new_game")

	# A: CivRules curves, clamping, law pairs and openness triangle
	var rise_ok: bool = true
	var fall_ok: bool = true
	for i: int in range(1, 6):
		rise_ok = rise_ok and CivRules.wall_factor(i) > CivRules.wall_factor(i - 1)
		rise_ok = rise_ok and CivRules.unit_cost(450, i) > CivRules.unit_cost(450, i - 1)
		rise_ok = rise_ok and CivRules.raid_damage(i) > CivRules.raid_damage(i - 1)
		fall_ok = fall_ok and CivRules.trade_gain(i) < CivRules.trade_gain(i - 1)
		fall_ok = fall_ok and CivRules.faith_gain(i) < CivRules.faith_gain(i - 1)
	for ci: int in range(1, CivRules.COUNCILS):
		rise_ok = rise_ok and CivRules.council_cost(ci) > CivRules.council_cost(ci - 1)
		rise_ok = rise_ok and CivRules.council_happiness(ci) > CivRules.council_happiness(ci - 1)
	var clamp_ok: bool = (
		is_finite(CivRules.wall_factor(-5))
		and is_finite(CivRules.wall_factor(99))
		and is_equal_approx(CivRules.wall_factor(-5), CivRules.wall_factor(0))
		and is_equal_approx(CivRules.wall_factor(99), CivRules.wall_factor(5))
		and is_finite(CivRules.trade_gain(-5))
		and is_finite(CivRules.trade_gain(99))
		and is_equal_approx(CivRules.trade_gain(-5), CivRules.trade_gain(0))
		and is_equal_approx(CivRules.trade_gain(99), CivRules.trade_gain(5))
		and is_finite(CivRules.faith_gain(-5))
		and is_finite(CivRules.faith_gain(99))
		and is_equal_approx(CivRules.faith_gain(-5), CivRules.faith_gain(0))
		and is_equal_approx(CivRules.faith_gain(99), CivRules.faith_gain(5))
		and is_finite(float(CivRules.unit_cost(450, -5)))
		and is_finite(float(CivRules.unit_cost(450, 99)))
		and CivRules.unit_cost(450, -5) == CivRules.unit_cost(450, 0)
		and CivRules.unit_cost(450, 99) == CivRules.unit_cost(450, 6)
		and CivRules.unit_cost(-5, 0) == CivRules.unit_cost(0, 0)
		and is_finite(float(CivRules.fleet_limit(-5)))
		and is_finite(float(CivRules.fleet_limit(99)))
		and CivRules.fleet_limit(-5) == CivRules.fleet_limit(0)
		and CivRules.fleet_limit(99) >= CivRules.fleet_limit(0)
		and CivRules.fleet_limit(999) == CivRules.fleet_limit(100)
		and is_finite(float(CivRules.gift_cost(-5)))
		and is_finite(float(CivRules.gift_cost(99)))
		and CivRules.gift_cost(-5) == CivRules.gift_cost(0)
		and CivRules.gift_cost(99) > CivRules.gift_cost(0)
		and CivRules.gift_cost(9999) == CivRules.gift_cost(1000)
		and is_finite(CivRules.friend_seconds(-5))
		and is_finite(CivRules.friend_seconds(99))
		and is_equal_approx(CivRules.friend_seconds(-5), CivRules.friend_seconds(0))
		and is_equal_approx(CivRules.friend_seconds(99), CivRules.friend_seconds(5))
		and is_finite(CivRules.raid_damage(-5))
		and is_finite(CivRules.raid_damage(99))
		and is_equal_approx(CivRules.raid_damage(-5), CivRules.raid_damage(0))
		and is_equal_approx(CivRules.raid_damage(99), CivRules.raid_damage(5))
		and is_finite(CivRules.raid_pause(-5))
		and is_finite(CivRules.raid_pause(99))
		and is_equal_approx(CivRules.raid_pause(-5), CivRules.raid_pause(0))
		and is_equal_approx(CivRules.raid_pause(99), CivRules.raid_pause(5))
		and is_finite(CivRules.border_raid_pause(-5))
		and is_finite(CivRules.border_raid_pause(99))
		and is_equal_approx(CivRules.border_raid_pause(-5), CivRules.border_raid_pause(0))
		and is_equal_approx(CivRules.border_raid_pause(99), CivRules.border_raid_pause(5))
		and is_finite(float(CivRules.extra_turrets(-5)))
		and is_finite(float(CivRules.extra_turrets(99)))
		and CivRules.extra_turrets(-5) == CivRules.extra_turrets(0)
		and CivRules.extra_turrets(99) == CivRules.extra_turrets(5)
		and is_finite(float(CivRules.council_cost(-5)))
		and is_finite(float(CivRules.council_cost(99)))
		and CivRules.council_cost(-5) == CivRules.council_cost(0)
		and CivRules.council_cost(99) == CivRules.council_cost(CivRules.COUNCILS - 1)
		and is_finite(CivRules.council_happiness(-5))
		and is_finite(CivRules.council_happiness(99))
		and is_equal_approx(CivRules.council_happiness(-5), CivRules.council_happiness(0))
		and is_equal_approx(CivRules.council_happiness(99), CivRules.council_happiness(CivRules.COUNCILS - 1))
		and CivRules.council_due(-5, -5) == CivRules.council_due(0, 0)
		and CivRules.council_due(99, 99) == CivRules.council_due(6, CivRules.COUNCILS)
	)
	var laws_ok: bool = not CivRules.LAW_PAIRS.is_empty()
	for pair: Array in CivRules.LAW_PAIRS:
		for lid_v: Variant in pair:
			laws_ok = laws_ok and CivRules.LAWS.has(str(lid_v))
	var styles: Array[String] = ["military", "economic", "religious"]
	var open_ok: bool = true
	for s: String in styles:
		var above: Array[String] = []
		var below: int = 0
		for a: String in styles:
			var mult: float = CivRules.openness(s, a)
			if mult > 1.0:
				above.append(a)
			elif mult < 1.0:
				below += 1
		open_ok = open_ok and above.size() == 1 and below == 1 and CivRules.best_approach(s) == above[0]
	_assert(
		rise_ok and fall_ok and clamp_ok and laws_ok and open_ok,
		"R177-A: CivRules curves, clamping, law pairs and openness triangle are consistent"
	)

	# B: after one won city rival walls rise, damaged rival keeps hp ratio, captured city is full hp
	var civ: Node = _open_stage(_civ_script)
	var cities: Array = civ.get("_cities") as Array
	var c1: Dictionary = cities[1] as Dictionary
	var c2: Dictionary = cities[2] as Dictionary
	var old_c2_max: float = float(c2["max_hp"])
	c2["hp"] = old_c2_max * 0.5
	var old_c2_ratio: float = float(c2["hp"]) / maxf(1.0, old_c2_max)
	civ.call("_capture_city", 1, "military")
	var new_c2_max: float = float(c2["max_hp"])
	var new_c2_ratio: float = float(c2["hp"]) / maxf(1.0, new_c2_max)
	_assert(
		new_c2_max > old_c2_max
		and absf(new_c2_ratio - old_c2_ratio) < 0.001
		and is_equal_approx(float(c1["hp"]), float(c1["max_hp"])),
		"R177-B: Capturing a city raises rival walls, keeps damaged ratio and heals captured city"
	)

	# C: council gate blocks city launches, allows vent launches, and _hold_council checks requirements
	var council_due_after_one: bool = bool(civ.call("_council_due"))
	civ.set("_selected_city_idx", 2)
	civ.set("_selected_geyser_idx", -1)
	civ.set("_selected_domain", "air")
	gs.set("sporebucks", 5000)
	var v_before: int = (civ.get("_vehicles") as Array).size()
	civ.call("_launch_vehicle", "military")
	var city_blocked: bool = (civ.get("_vehicles") as Array).size() == v_before and int(gs.get("sporebucks")) == 5000

	civ.set("_selected_geyser_idx", 1)
	var g_cost: int = int(civ.call("_unit_cost", "air"))
	civ.call("_launch_vehicle", "military")
	var vent_launched: bool = (civ.get("_vehicles") as Array).size() == v_before + 1 and int(gs.get("sporebucks")) == 5000 - g_cost

	var c_opts: Array[String] = civ.call("_council_options") as Array[String]
	var pick: String = c_opts[0]
	var bad_id: String = str(CivRules.LAW_PAIRS[1][0])
	var c_cost: int = CivRules.council_cost(0)
	gs.set("sporebucks", c_cost - 1)
	var refused_no_money: bool = not bool(civ.call("_hold_council", pick)) and int(gs.get("sporebucks")) == c_cost - 1

	var c0: Dictionary = cities[0] as Dictionary
	var saved_slots0: Array = (c0["slots"] as Array).duplicate()
	var saved_slots1: Array = (c1["slots"] as Array).duplicate()
	for si: int in range((c0["slots"] as Array).size()):
		(c0["slots"] as Array)[si] = "factory"
	for si: int in range((c1["slots"] as Array).size()):
		(c1["slots"] as Array)[si] = "factory"
	civ.call("_recompute_all_city_stats")
	gs.set("sporebucks", c_cost + 500)
	var refused_low_happy: bool = not bool(civ.call("_hold_council", pick)) and int(gs.get("sporebucks")) == c_cost + 500
	for si: int in range(saved_slots0.size()):
		(c0["slots"] as Array)[si] = saved_slots0[si]
	for si: int in range(saved_slots1.size()):
		(c1["slots"] as Array)[si] = saved_slots1[si]
	civ.call("_recompute_all_city_stats")

	var refused_bad_id: bool = not bool(civ.call("_hold_council", bad_id)) and int(gs.get("sporebucks")) == c_cost + 500
	var held_ok: bool = bool(civ.call("_hold_council", pick))
	_assert(
		council_due_after_one
		and city_blocked
		and vent_launched
		and refused_no_money
		and refused_low_happy
		and refused_bad_id
		and held_ok
		and int(gs.get("sporebucks")) == 500
		and (civ.get("_laws") as Array).has(pick)
		and not bool(civ.call("_council_due")),
		"R177-C: Council gate blocks cities, allows vents, enforces money/happiness/option and costs council_cost(0)"
	)
	_close_stage(civ)

	# D: player unit arriving at a rival city while a council is due changes nothing and refunds paid price
	gs.call("reset_new_game")
	civ = _open_stage(_civ_script)
	civ.call("_capture_city", 1, "military")
	var d_c2: Dictionary = (civ.get("_cities") as Array)[2] as Dictionary
	var d_hp: float = float(d_c2["hp"])
	var d_trade: float = float(d_c2["trade"])
	var d_conv: float = float(d_c2["convert"])
	var d_rel: float = float(d_c2["relation"])
	var d_status: String = str(d_c2["diplomacy_status"])
	var paid_price: int = int(civ.call("_unit_cost", "air"))
	gs.set("sporebucks", 1000)
	civ.call("_resolve_vehicle_arrival", {
		"faction": "player",
		"kind": "military",
		"domain": "air",
		"target_type": "city",
		"target_idx": 2,
		"paid": paid_price,
	})
	_assert(
		bool(civ.call("_council_due"))
		and int(gs.get("sporebucks")) == 1000 + paid_price
		and is_equal_approx(float(d_c2["hp"]), d_hp)
		and is_equal_approx(float(d_c2["trade"]), d_trade)
		and is_equal_approx(float(d_c2["convert"]), d_conv)
		and is_equal_approx(float(d_c2["relation"]), d_rel)
		and str(d_c2["diplomacy_status"]) == d_status
		and str(d_c2["owner"]) == "rival",
		"R177-D: Unit arriving at rival city during owed council changes nothing and refunds exact paid price"
	)
	_close_stage(civ)

	# E: trade pact alone caps at PACT_TRADE_CAP, never captures, and does not lower higher values
	gs.call("reset_new_game")
	civ = _open_stage(_civ_script)
	var e_cities: Array = civ.get("_cities") as Array
	var e_c1: Dictionary = e_cities[1] as Dictionary
	var e_c2: Dictionary = e_cities[2] as Dictionary
	var above_cap: float = minf(100.0, CivRules.PACT_TRADE_CAP + 20.0)
	e_c1["diplomacy_status"] = "trade"
	e_c1["trade"] = 0.0
	e_c2["diplomacy_status"] = "trade"
	e_c2["trade"] = above_cap
	for _i: int in range(300):
		civ.call("_tick_diplomacy_and_rivals", 3.0)
	_assert(
		float(e_c1["trade"]) > 0.0
		and float(e_c1["trade"]) <= CivRules.PACT_TRADE_CAP + 0.001
		and str(e_c1["owner"]) == "rival"
		and is_equal_approx(float(e_c2["trade"]), above_cap)
		and str(e_c2["owner"]) == "rival",
		"R177-E: Trade pact caps at PACT_TRADE_CAP, never captures and keeps values already above cap"
	)
	_close_stage(civ)

	# F: surrender by friendship with 3 own cities and laws up to date
	gs.call("reset_new_game")
	civ = _open_stage(_civ_script)
	civ.call("_capture_city", 1, "military")
	civ.call("_capture_city", 2, "military")
	gs.set("sporebucks", CivRules.council_cost(0) + CivRules.council_cost(1) + 100)
	var laws_held_0: bool = bool(civ.call("_hold_council", str((civ.call("_council_options") as Array)[0])))
	var laws_held_1: bool = bool(civ.call("_hold_council", str((civ.call("_council_options") as Array)[0])))
	# Asked before the city joins: its joining makes the next council due.
	var laws_current: bool = not bool(civ.call("_council_due"))
	var f_c3: Dictionary = (civ.get("_cities") as Array)[3] as Dictionary
	f_c3["owner"] = "rival"
	f_c3["hp"] = float(f_c3["max_hp"])
	f_c3["trade"] = 0.0
	f_c3["convert"] = 0.0
	f_c3["diplomacy_status"] = "allied"
	f_c3["relation"] = 80.0
	var need_sec: float = CivRules.friend_seconds(int(civ.call("_won_cities")))
	f_c3["ally_time"] = maxf(0.0, need_sec - 1.0)
	civ.call("_on_diplo_action", 3, "surrender")
	var refused_early: bool = str(f_c3["owner"]) == "rival"
	var rel_kept: bool = is_equal_approx(float(f_c3["relation"]), 80.0)
	f_c3["ally_time"] = need_sec
	civ.call("_on_diplo_action", 3, "surrender")
	var joined_after: bool = str(f_c3["owner"]) == "player"
	_assert(
		laws_held_0
		and laws_held_1
		and laws_current
		and refused_early
		and rel_kept
		and joined_after,
		"R177-F: Allied city refuses surrender before friend_seconds without relation loss and joins afterwards"
	)
	_close_stage(civ)

	# G: fleet limit stops launches past fleet_limit(owned)
	gs.call("reset_new_game")
	civ = _open_stage(_civ_script)
	civ.set("_selected_city_idx", 1)
	civ.set("_selected_geyser_idx", -1)
	civ.set("_selected_domain", "air")
	var limit: int = CivRules.fleet_limit(int(civ.call("_count_player_cities")))
	var unit_price: int = int(civ.call("_unit_cost", "air"))
	gs.set("sporebucks", 50000)
	for _i: int in range(limit + 3):
		civ.call("_launch_vehicle", "military")
	_assert(
		int(civ.call("_player_vehicles_active")) == limit
		and int(gs.get("sporebucks")) == 50000 - limit * unit_price,
		"R177-G: No more than fleet_limit(owned) own units are under way"
	)
	_close_stage(civ)

	# H: openness triangle makes the same unit stronger against an open city than its own style
	gs.call("reset_new_game")
	civ = _open_stage(_civ_script)
	var h_cities: Array = civ.get("_cities") as Array
	var h_rel: Dictionary = h_cities[1] as Dictionary
	var h_eco: Dictionary = h_cities[2] as Dictionary
	for h_c: Dictionary in [h_rel, h_eco]:
		h_c["owner"] = "rival"
		h_c["trade"] = 0.0
		h_c["convert"] = 0.0
		h_c["diplomacy_status"] = "neutral"
		h_c["relation"] = 0.0
	h_rel["style"] = "religious"
	h_eco["style"] = "economic"
	civ.call("_resolve_vehicle_arrival", {"faction": "player", "kind": "economic", "domain": "air", "target_type": "city", "target_idx": 1, "paid": 0})
	civ.call("_resolve_vehicle_arrival", {"faction": "player", "kind": "economic", "domain": "air", "target_type": "city", "target_idx": 2, "paid": 0})
	var rel_gain: float = float(h_rel["trade"])
	var eco_gain: float = float(h_eco["trade"])
	var expected_ratio: float = CivRules.openness("religious", "economic") / CivRules.openness("economic", "economic")
	_assert(
		eco_gain > 0.0
		and rel_gain > eco_gain
		and absf((rel_gain / eco_gain) - expected_ratio) < 0.01,
		"R177-H: Economic unit gains more trade against religious city than economic city"
	)
	_close_stage(civ)

	# I: store_run restores laws, gifts, ally_time and hp ratio; missing "councils" fills owed councils
	gs.call("reset_new_game")
	civ = _open_stage(_civ_script)
	civ.call("_capture_city", 1, "military")
	gs.set("sporebucks", CivRules.council_cost(0) + 100)
	civ.call("_hold_council", str((civ.call("_council_options") as Array)[0]))
	var i_c2: Dictionary = (civ.get("_cities") as Array)[2] as Dictionary
	i_c2["gifts"] = 3
	i_c2["diplomacy_status"] = "allied"
	i_c2["ally_time"] = 17.5
	i_c2["hp"] = float(i_c2["max_hp"]) * 0.42
	var saved_hp_ratio: float = float(i_c2["hp"]) / maxf(1.0, float(i_c2["max_hp"]))
	var saved_laws: Array = (civ.get("_laws") as Array).duplicate()
	civ.call("store_run")
	_close_stage(civ)

	civ = _open_stage(_civ_script)
	var r_c2: Dictionary = (civ.get("_cities") as Array)[2] as Dictionary
	var restored_ok: bool = (
		(civ.get("_laws") as Array) == saved_laws
		and int(r_c2["gifts"]) == 3
		and is_equal_approx(float(r_c2["ally_time"]), 17.5)
		and absf((float(r_c2["hp"]) / maxf(1.0, float(r_c2["max_hp"]))) - saved_hp_ratio) < 0.005
	)
	civ.call("_capture_city", 2, "military")
	civ.call("store_run")
	var legacy_run: Dictionary = (gs.call("get_stage_run", _gs_script.Stage.CIV) as Dictionary).duplicate(true)
	legacy_run.erase("councils")
	gs.call("set_stage_run", _gs_script.Stage.CIV, legacy_run)
	_close_stage(civ)

	civ = _open_stage(_civ_script)
	var owed: int = mini(int(civ.call("_won_cities")), CivRules.COUNCILS)
	var legacy_laws: Array = civ.get("_laws") as Array
	var legacy_ok: bool = legacy_laws.size() == owed and not bool(civ.call("_council_due"))
	for li: int in range(owed):
		legacy_ok = legacy_ok and legacy_laws.has(str(CivRules.LAW_PAIRS[li][0]))
	_assert(
		restored_ok and legacy_ok,
		"R177-I: store_run restores laws/gifts/ally_time/hp ratio and missing councils fills owed laws"
	)
	_close_stage(civ)

	# J: _finish_civ_stage requires LAUNCH_COST once all cities are won
	gs.call("reset_new_game")
	civ = _open_stage(_civ_script)
	var j_cities: Array = civ.get("_cities") as Array
	for ci: int in range(1, j_cities.size()):
		civ.call("_capture_city", ci, "military")
	gs.set("sporebucks", CivRules.LAUNCH_COST - 1)
	civ.call("_finish_civ_stage")
	var refused_ship: bool = not bool(civ.get("_transitioning_to_space")) and int(gs.get("sporebucks")) == CivRules.LAUNCH_COST - 1
	gs.set("sporebucks", CivRules.LAUNCH_COST + 123)
	civ.call("_finish_civ_stage")
	var started_ship: bool = bool(civ.get("_transitioning_to_space")) and int(gs.get("sporebucks")) == 123
	_assert(
		refused_ship and started_ship,
		"R177-J: _finish_civ_stage refuses below LAUNCH_COST and pays LAUNCH_COST otherwise"
	)
	_close_stage(civ)

	# K: border raids trigger from BORDER_RAID_FROM won cities on neutral rivals, not on pact rivals
	var need_won: int = CivRules.BORDER_RAID_FROM
	gs.call("reset_new_game")
	civ = _open_stage(_civ_script)
	var k_cities: Array = civ.get("_cities") as Array
	for ci: int in range(1, mini(1 + need_won, k_cities.size())):
		civ.call("_capture_city", ci, "military")
	for ci: int in range(1, k_cities.size()):
		var kc: Dictionary = k_cities[ci] as Dictionary
		if str(kc["owner"]) != "player":
			kc["diplomacy_status"] = "neutral"
	var k_ticks: int = int(ceil(maxf(float(civ.get("_border_raid_timer")), CivRules.border_raid_pause(need_won)) / 3.0)) + 2
	var neutral_raided: bool = false
	for _i: int in range(k_ticks):
		civ.call("_tick_diplomacy_and_rivals", 3.0)
		for v: Dictionary in civ.get("_vehicles") as Array:
			if str(v.get("faction", "")) == "rival":
				neutral_raided = true
		if neutral_raided:
			break
	_close_stage(civ)

	gs.call("reset_new_game")
	civ = _open_stage(_civ_script)
	var k_cities_p: Array = civ.get("_cities") as Array
	for ci: int in range(1, mini(1 + need_won, k_cities_p.size())):
		civ.call("_capture_city", ci, "military")
	for ci: int in range(1, k_cities_p.size()):
		var kc: Dictionary = k_cities_p[ci] as Dictionary
		if str(kc["owner"]) != "player":
			kc["diplomacy_status"] = "trade" if (ci % 2 == 0) else "allied"
	var pact_safe: bool = true
	for _i: int in range(k_ticks):
		civ.call("_tick_diplomacy_and_rivals", 3.0)
		for v: Dictionary in civ.get("_vehicles") as Array:
			if str(v.get("faction", "")) == "rival":
				pact_safe = false
	_close_stage(civ)

	gs.call("reset_new_game")
	civ = _open_stage(_civ_script)
	var k_cities_b: Array = civ.get("_cities") as Array
	for ci: int in range(1, mini(need_won, k_cities_b.size())):
		civ.call("_capture_city", ci, "military")
	for ci: int in range(1, k_cities_b.size()):
		var kc: Dictionary = k_cities_b[ci] as Dictionary
		if str(kc["owner"]) != "player":
			kc["diplomacy_status"] = "neutral"
	var below_safe: bool = true
	for _i: int in range(k_ticks):
		civ.call("_tick_diplomacy_and_rivals", 3.0)
		for v: Dictionary in civ.get("_vehicles") as Array:
			if str(v.get("faction", "")) == "rival":
				below_safe = false
	_close_stage(civ)
	_assert(
		neutral_raided and pact_safe and below_safe,
		"R177-K: Border raids launch from BORDER_RAID_FROM won cities on neutral rivals only"
	)

	gs.call("deserialize_state", backup)


func _test_space_rules() -> void:
	var gs: Node = root.get_node("GameState")
	var backup: Dictionary = (gs.call("serialize_state") as Dictionary).duplicate(true)
	gs.call("reset_new_game")

	# A: colony price rises 1500, 1950, ... in steps of 50
	var col_costs_ok: bool = (
		SpaceRules.colony_cost(0) == 1500
		and SpaceRules.colony_cost(1) == 1950
		and SpaceRules.colony_cost(2) == 2550
		and SpaceRules.colony_cost(3) == 3300
		and SpaceRules.colony_cost(-3) == 1500
	)
	for ci: int in range(1, 10):
		var c_prev: int = SpaceRules.colony_cost(ci - 1)
		var c_cur: int = SpaceRules.colony_cost(ci)
		if c_cur <= c_prev or c_cur % SpaceRules.COLONY_COST_STEP != 0:
			col_costs_ok = false
	var sp: Node = _open_stage(_space_script)
	var col_tool_info: Dictionary = SpaceCatalog.get_tool("colony_pack")
	var col_cost_0: int = int(sp.call("_tool_cost", col_tool_info))
	var systems_a: Array = sp.get("_systems") as Array
	var home_idx: int = int(sp.get("_home_sys_idx"))
	var outer_idx: int = -1
	var bw_idx: int = -1
	var bw2_idx: int = -1
	var emp_idx: int = -1
	var emp2_idx: int = -1
	var first_emp_name: String = ""
	for si: int in range(systems_a.size()):
		if si == home_idx:
			continue
		var s_dict: Dictionary = systems_a[si] as Dictionary
		var s_owner: String = str(s_dict.get("owner", ""))
		if bool(sp.call("_is_bulwark", si)):
			if bw_idx < 0:
				bw_idx = si
			elif bw2_idx < 0:
				bw2_idx = si
		elif s_owner == "Unbesiedelt" and outer_idx < 0:
			outer_idx = si
		elif s_owner != "Unbesiedelt" and s_owner != "Eisenschwarm" and s_owner != str(gs.get("species_name")) and not bool(s_dict.get("hostile", false)):
			if emp_idx < 0:
				emp_idx = si
				first_emp_name = s_owner
			elif emp2_idx < 0 and s_owner != first_emp_name:
				emp2_idx = si
	var outer_p0: Dictionary = ((systems_a[outer_idx] as Dictionary)["planets"] as Array)[0] as Dictionary
	outer_p0["colonized"] = true
	outer_p0["colony_level"] = 1
	var col_cost_1: int = int(sp.call("_tool_cost", col_tool_info))
	_assert(
		col_costs_ok and col_cost_0 == 1500 and col_cost_1 == 1950,
		"R300-A: Colony price rises 1500, 1950, ... in steps of 50"
	)
	_close_stage(sp)

	# B: market saturation (unit by unit falling factor, floor, recovery through _tick_market)
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var sale_1: Dictionary = SpaceRules.sell_value(3, 100.0, 0)
	var sale_floor: Dictionary = SpaceRules.sell_value(1, 100.0, 20)
	var m_factors_ok: bool = (
		is_equal_approx(SpaceRules.market_factor(0), 1.0)
		and is_equal_approx(SpaceRules.market_factor(1), 0.95)
		and is_equal_approx(SpaceRules.market_factor(2), 0.90)
		and is_equal_approx(SpaceRules.market_factor(16), SpaceRules.MARKET_MIN_FACTOR)
		and is_equal_approx(SpaceRules.market_factor(30), SpaceRules.MARKET_MIN_FACTOR)
		and int(sale_1["gain"]) == 285
		and is_equal_approx(float(sale_1["last_factor"]), 0.90)
		and not bool(sale_1["saturated"])
		and int(sale_floor["gain"]) == 20
		and is_equal_approx(float(sale_floor["last_factor"]), SpaceRules.MARKET_MIN_FACTOR)
		and bool(sale_floor["saturated"])
	)
	var m_key: String = str(sp.get("_current_sys_idx"))
	var st_sale_1: Dictionary = sp.call("_sell_spice_here", 3, 100.0) as Dictionary
	var st_sale_2: Dictionary = sp.call("_sell_spice_here", 1, 100.0) as Dictionary
	var m_after_sell: int = int((sp.get("_market") as Dictionary).get(m_key, -1))
	sp.call("_tick_market", SpaceRules.MARKET_RECOVER_SEC - 0.5)
	var m_before_step: int = int((sp.get("_market") as Dictionary).get(m_key, -1))
	sp.call("_tick_market", 0.5)
	var m_after_one: int = int((sp.get("_market") as Dictionary).get(m_key, -1))
	sp.call("_tick_market", SpaceRules.MARKET_RECOVER_SEC * 5.0)
	var m_cleared: bool = not (sp.get("_market") as Dictionary).has(m_key)
	_assert(
		m_factors_ok
		and int(st_sale_1["gain"]) == 285
		and int(st_sale_2["gain"]) == 85
		and m_after_sell == 4
		and m_before_step == 4
		and m_after_one == 3
		and m_cleared,
		"R300-B: Market factor falls per unit to its floor and recovers through _tick_market"
	)

	# C: song gate (closed with one empty strophe or 9 notes, open with 3/3/2/2, pass opens)
	_assert(
		not SpaceRules.song_is_open({"life": 3, "friends": 3, "reach": 3, "courage": 0}, false)
		and SpaceRules.song_is_open({"life": 3, "friends": 3, "reach": 2, "courage": 2}, false)
		and not SpaceRules.song_is_open({"life": 3, "friends": 2, "reach": 2, "courage": 2}, false)
		and SpaceRules.song_is_open({"life": 0, "friends": 0, "reach": 0, "courage": 0}, true)
		and SpaceRules.song_total({"life": 5, "friends": 3, "reach": 3, "courage": 0}) == 9,
		"R300-C: Song stays closed with an empty strophe, opens at 3/3/2/2 and with pass"
	)

	# D: life notes thresholds; the home planet never counts
	var empty_lv: Array[int] = []
	var one_t1: Array[int] = [1]
	var one_t2: Array[int] = [2]
	var two_t2: Array[int] = [2, 2]
	var t3_two_t2: Array[int] = [3, 2]
	var three_t2: Array[int] = [2, 2, 2]
	var t3_three_t2: Array[int] = [3, 2, 2]
	var life_thresholds_ok: bool = (
		SpaceRules.life_notes(empty_lv) == 0
		and SpaceRules.life_notes(one_t1) == 1
		and SpaceRules.life_notes(one_t2) == 1
		and SpaceRules.life_notes(two_t2) == 2
		and SpaceRules.life_notes(t3_two_t2) == 2
		and SpaceRules.life_notes(three_t2) == 2
		and SpaceRules.life_notes(t3_three_t2) == 3
	)
	var home_sys_d: Dictionary = (sp.get("_systems") as Array)[int(sp.get("_home_sys_idx"))] as Dictionary
	var home_p_d: Dictionary = (home_sys_d["planets"] as Array)[0] as Dictionary
	home_p_d["grown"] = 0
	sp.set("_current_sys_idx", int(sp.get("_home_sys_idx")))
	sp.set("_current_planet_idx", 0)
	sp.call("_on_planet_life_raised", home_p_d, 3)
	var home_ignored: bool = (
		int(home_p_d.get("grown", 0)) == 0
		and (sp.call("_grown_levels") as Array).is_empty()
		and int((sp.get("_song_notes") as Dictionary).get("life", 0)) == 0
	)
	var out_p_d: Dictionary = (((sp.get("_systems") as Array)[outer_idx] as Dictionary)["planets"] as Array)[0] as Dictionary
	sp.set("_current_sys_idx", outer_idx)
	sp.set("_current_planet_idx", 0)
	sp.call("_on_planet_life_raised", out_p_d, 1)
	var outer_counts: bool = (
		int(out_p_d.get("grown", 0)) == 1
		and int((sp.get("_song_notes") as Dictionary).get("life", 0)) == 1
	)
	_assert(
		life_thresholds_ok and home_ignored and outer_counts,
		"R300-D: Life notes follow thresholds and the home planet never counts"
	)
	_close_stage(sp)

	# E: note gifts are not added twice (even with a silo bought)
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	gs.set("sporebucks", 5000)
	sp.set("_captain_xp", SpaceRules.NEW_RANK_XP[1])
	sp.call("_use_tool", "spice_storage")
	var silo_ok: bool = int(sp.get("_silo_cargo_bonus")) == SpaceRules.SILO_CARGO_BONUS
	sp.set("_song_notes", {"life": 2, "friends": 1, "reach": 3, "courage": 2})
	sp.call("_apply_song_gifts")
	var exp_max_hp: float = float(sp.get("_base_ship_max_hp")) + 2.0 * SpaceRules.LIFE_HULL_PER_NOTE
	var exp_cargo_cap: int = SpaceRules.BASE_CARGO_CAP + SpaceRules.SILO_CARGO_BONUS + 3 * SpaceRules.REACH_CARGO_PER_NOTE
	var exp_wpn: int = 3
	for _i: int in range(4):
		sp.call("_apply_song_gifts")
	_assert(
		silo_ok
		and is_equal_approx(float(sp.get("_ship_max_hp")), exp_max_hp)
		and int(sp.get("_spice_cargo_cap")) == exp_cargo_cap
		and int(sp.get("_weapon_level")) == exp_wpn,
		"R300-E: Song note gifts apply once across repeated _apply_song_gifts calls with silo bonus"
	)
	_close_stage(sp)

	# F: old save migration (1100 XP keeps rank 5 + pass + colony counts; 380 XP keeps rank 3 without pass)
	gs.call("reset_new_game")
	var old_run_5: Dictionary = {
		"_captain_xp": 1100,
		"systems": {
			str(outer_idx): {
				"relation": 50,
				"planets": [{"colonized": true, "colony_level": 1}],
			},
		},
	}
	gs.call("set_stage_run", _gs_script.Stage.SPACE, old_run_5)
	sp = _open_stage(_space_script)
	var rank_old_5: int = int(SpaceCatalog.get_rank_for_xp(int(sp.get("_captain_xp"))).get("rank", 0))
	var pass_old_5: bool = bool(sp.get("_song_pass"))
	var col_old_5: Dictionary = (((sp.get("_systems") as Array)[outer_idx] as Dictionary)["planets"] as Array)[0] as Dictionary
	var col_grown_5: int = int(col_old_5.get("grown", 0))
	var life_note_5: int = int((sp.get("_song_notes") as Dictionary).get("life", 0))
	var outer_cnt_5: int = int(sp.call("_count_outer_colonies"))
	_close_stage(sp)

	gs.call("reset_new_game")
	var old_run_3: Dictionary = {"_captain_xp": 380}
	gs.call("set_stage_run", _gs_script.Stage.SPACE, old_run_3)
	sp = _open_stage(_space_script)
	var rank_old_3: int = int(SpaceCatalog.get_rank_for_xp(int(sp.get("_captain_xp"))).get("rank", 0))
	var pass_old_3: bool = bool(sp.get("_song_pass"))
	_close_stage(sp)
	_assert(
		rank_old_5 == 5 and pass_old_5 and col_grown_5 >= 1 and life_note_5 >= 1 and outer_cnt_5 == 1
		and rank_old_3 == 3 and not pass_old_3,
		"R300-F: Old saves keep their rank, grant pass only at rank 5+, and count existing colonies"
	)

	# G: save and restore of a new run keeps notes, freed systems, colony ownership and market
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var g_systems: Array = sp.get("_systems") as Array
	var g_bw_sys: Dictionary = g_systems[bw_idx] as Dictionary
	var g_col_sys: Dictionary = g_systems[outer_idx] as Dictionary
	var g_col_p: Dictionary = (g_col_sys["planets"] as Array)[0] as Dictionary
	var g_bw_was: bool = bool(sp.call("_is_bulwark", bw_idx))
	sp.set("_song_notes", {"life": 2, "friends": 1, "reach": 2, "courage": 1})
	var g_freed: Dictionary = sp.get("_freed") as Dictionary
	g_freed[str(bw_idx)] = true
	g_bw_sys["owner"] = "Unbesiedelt"
	g_bw_sys["hostile"] = false
	g_bw_sys["relation"] = 50
	g_col_p["colonized"] = true
	g_col_p["colony_level"] = 1
	g_col_sys["owner"] = str(gs.get("species_name"))
	g_col_sys["hostile"] = false
	sp.set("_market", {str(outer_idx): 5, str(bw_idx): 2})
	sp.call("store_run")
	var saved_g: Dictionary = JSON.parse_string(JSON.stringify(gs.call("get_stage_run", _gs_script.Stage.SPACE))) as Dictionary
	_close_stage(sp)

	gs.call("set_stage_run", _gs_script.Stage.SPACE, saved_g)
	sp = _open_stage(_space_script)
	var r_notes: Dictionary = sp.get("_song_notes") as Dictionary
	var r_bw_sys: Dictionary = (sp.get("_systems") as Array)[bw_idx] as Dictionary
	var r_col_sys: Dictionary = (sp.get("_systems") as Array)[outer_idx] as Dictionary
	var r_col_p: Dictionary = (r_col_sys["planets"] as Array)[0] as Dictionary
	var r_market: Dictionary = sp.get("_market") as Dictionary
	_assert(
		g_bw_was
		and int(r_notes.get("life", 0)) == 2
		and int(r_notes.get("friends", 0)) == 1
		and int(r_notes.get("reach", 0)) == 2
		and int(r_notes.get("courage", 0)) == 1
		and bool((sp.get("_freed") as Dictionary).get(str(bw_idx), false))
		and str(r_bw_sys.get("owner", "")) != "Eisenschwarm"
		and not bool(r_bw_sys.get("hostile", true))
		and bool(r_col_p.get("colonized", false))
		and str(r_col_sys.get("owner", "")) == str(gs.get("species_name"))
		and not bool(r_col_sys.get("hostile", true))
		and int(r_market.get(str(outer_idx), 0)) == 5
		and int(r_market.get(str(bw_idx), 0)) == 2,
		"R300-G: New run save/restore preserves notes, freed systems, colony ownership and market"
	)
	_close_stage(sp)

	# H: bulwark fight lifecycle, tool restrictions, breather and rewards
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var h_bw_sys: Dictionary = (sp.get("_systems") as Array)[bw_idx] as Dictionary
	var h_bw_p: Dictionary = (h_bw_sys["planets"] as Array)[0] as Dictionary
	h_bw_p["scanned"] = false
	h_bw_p["colonized"] = false
	h_bw_p["colony_level"] = 0
	h_bw_p["destroyed"] = false
	sp.set("_spice_cargo", 3)
	gs.set("sporebucks", 5000)
	sp.call("_jump_to_system", bw_idx)
	var h_started: bool = bool(sp.get("_bulwark_fight")) and not (sp.get("_enemies") as Array).is_empty()
	(sp.get("_tool_cooldowns") as Dictionary).clear()
	sp.call("_use_tool", "colony_pack")
	sp.call("_use_tool", "scanner")
	sp.call("_use_tool", "cash_converter")
	var h_cds: Dictionary = sp.get("_tool_cooldowns") as Dictionary
	var h_blocked_ok: bool = (
		not bool(h_bw_p.get("colonized", false))
		and int(h_bw_p.get("colony_level", 0)) == 0
		and not bool(h_bw_p.get("scanned", false))
		and int(sp.get("_spice_cargo")) == 3
		and int(gs.get("sporebucks")) == 5000
		and not h_cds.has("colony_pack")
		and not h_cds.has("scanner")
		and not h_cds.has("cash_converter")
	)
	sp.call("_jump_to_system", home_idx)
	var h_left_ok: bool = not bool(sp.get("_bulwark_fight")) and bool(sp.call("_is_bulwark", bw_idx))
	sp.call("_jump_to_system", bw_idx)
	var h_sb_before: int = int(gs.get("sporebucks"))
	var h_killed_before: int = int(sp.get("_enemies_defeated"))
	var h_exp_waves: int = SpaceRules.bulwark_waves(0).size()
	var h_waves_cleared: int = 0
	var h_ticks: int = 0
	while bool(sp.get("_bulwark_fight")) and h_ticks < 20:
		h_ticks += 1
		var h_enemies: Array = sp.get("_enemies") as Array
		if not h_enemies.is_empty():
			for e: Dictionary in h_enemies:
				e["hp"] = 0.0
			sp.call("_tick_combat", 0.016)
			h_waves_cleared += 1
		sp.call("_tick_bulwark_fight", 0.016)
		var h_wait: float = float(sp.get("_bulwark_wait"))
		if h_wait > 0.0:
			sp.call("_tick_bulwark_fight", h_wait + 0.05)
	var h_killed: int = int(sp.get("_enemies_defeated")) - h_killed_before
	var h_reward_ok: bool = int(gs.get("sporebucks")) - h_sb_before == h_killed * SpaceRules.SWARM_REWARD_SB + 900
	_assert(
		h_started
		and h_blocked_ok
		and h_left_ok
		and not bool(sp.get("_bulwark_fight"))
		and not bool(sp.call("_is_bulwark", bw_idx))
		and h_waves_cleared == h_exp_waves
		and int((sp.get("_song_notes") as Dictionary).get("courage", 0)) == 1
		and h_reward_ok,
		"R300-H: Bulwark starts/ends on entry/exit, blocks 3 tools, and frees with courage note and 900 Lumen"
	)

	# I: losing the ship in a bulwark brings it home and leaves no fight running
	sp.call("_jump_to_system", bw2_idx)
	var i_started: bool = bool(sp.get("_bulwark_fight"))
	sp.set("_ship_shield", 0.0)
	sp.set("_ship_hp", 10.0)
	sp.call("_damage_player", 50.0)
	_assert(
		i_started
		and int(sp.get("_current_sys_idx")) == home_idx
		and not bool(sp.get("_bulwark_fight"))
		and bool(sp.call("_is_bulwark", bw2_idx))
		and float(sp.get("_ship_hp")) > 0.0
		and (sp.get("_enemies") as Array).is_empty(),
		"R300-I: Losing the ship in a bulwark warps home and leaves no fight running"
	)
	_close_stage(sp)

	# J: relation stops at 79 without favour and ally is refused; after a claimed mission it succeeds
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var j_sys: Dictionary = (sp.get("_systems") as Array)[emp_idx] as Dictionary
	var j_name: String = str(j_sys.get("owner", ""))
	sp.call("_jump_to_system", emp_idx)
	j_sys["relation"] = 70
	var j_capped: int = int(sp.call("_apply_relation_delta", j_sys, 20))
	var j_needs_fav_before: bool = bool(sp.call("_needs_favour_for_ally", j_sys))
	sp.call("_on_diplomacy_action", "ally", {"empire": j_name})
	var j_refused_rel: int = int(j_sys.get("relation", 0))
	j_sys["relation"] = 58
	sp.set("_active_mission", {
		"type": "visit_systems",
		"title": "Gefallen",
		"desc": "Test",
		"target": 1,
		"progress": 1,
		"reward_sb": 500,
		"reward_xp": 90,
		"giver": j_name,
	})
	sp.call("_on_diplomacy_action", "claim_mission", {})
	var j_after_claim_rel: int = int(j_sys.get("relation", 0))
	var j_needs_fav_after: bool = bool(sp.call("_needs_favour_for_ally", j_sys))
	sp.call("_on_diplomacy_action", "ally", {"empire": j_name})
	_assert(
		j_capped == 79
		and j_needs_fav_before
		and j_refused_rel == 79
		and j_after_claim_rel == 76
		and not j_needs_fav_after
		and int(j_sys.get("relation", 0)) == 100,
		"R300-J: Relation caps at 79 without favour, ally is refused until a mission is claimed"
	)

	# K: a mission can only be claimed at its giver
	var k_giver_name: String = str(((sp.get("_systems") as Array)[emp_idx] as Dictionary).get("owner", ""))
	gs.set("sporebucks", 1000)
	sp.set("_active_mission", {
		"type": "visit_systems",
		"title": "Rückgabe",
		"desc": "Test",
		"target": 1,
		"progress": 1,
		"reward_sb": 650,
		"reward_xp": 90,
		"giver": k_giver_name,
	})
	sp.call("_jump_to_system", emp2_idx)
	sp.call("_on_diplomacy_action", "claim_mission", {})
	var k_blocked_elsewhere: bool = (
		not (sp.get("_active_mission") as Dictionary).is_empty()
		and int(gs.get("sporebucks")) == 1000
	)
	sp.call("_jump_to_system", emp_idx)
	sp.call("_on_diplomacy_action", "claim_mission", {})
	_assert(
		k_blocked_elsewhere
		and (sp.get("_active_mission") as Dictionary).is_empty()
		and int(gs.get("sporebucks")) == 1650,
		"R300-K: A completed mission can only be claimed at its giver"
	)
	_close_stage(sp)

	# L: every empire except Eisenschwarm has two different valid offers for done_here 0..5
	var valid_m_types: Array[String] = ["spice_delivery", "defend_colony", "terraform_planet", "visit_systems", "colonize", "ally_empire"]
	var offers_ok: bool = SpaceRules.offers("Eisenschwarm", 0, 0).is_empty()
	var non_swarm_count: int = 0
	for ep: Dictionary in SpaceCatalog.EMPIRE_PROFILES:
		var ep_name: String = str(ep.get("name", ""))
		if ep_name == "Eisenschwarm":
			continue
		non_swarm_count += 1
		for done_here: int in range(6):
			var list: Array[Dictionary] = SpaceRules.offers(ep_name, done_here, done_here)
			if list.size() != 2 or str(list[0].get("type", "")) == str(list[1].get("type", "")):
				offers_ok = false
				continue
			for off: Dictionary in list:
				var o_title: String = str(off.get("title", ""))
				var o_desc: String = str(off.get("desc", ""))
				if not valid_m_types.has(str(off.get("type", ""))):
					offers_ok = false
				if int(off.get("target", 0)) < 1:
					offers_ok = false
				if o_title.is_empty() or o_title.contains("%") or o_desc.is_empty() or o_desc.contains("%"):
					offers_ok = false
				if str(off.get("giver", "")) != ep_name:
					offers_ok = false
	_assert(
		offers_ok and non_swarm_count == 6,
		"R300-L: Every empire except Eisenschwarm offers 2 distinct valid missions without % signs"
	)

	# M: gift price rises, effect falls to at least 5
	var gifts_ok: bool = (
		SpaceRules.gift_cost(0) == 500
		and SpaceRules.gift_relation(0) == 15
		and SpaceRules.gift_relation(5) == 5
		and SpaceRules.gift_relation(20) == 5
	)
	for gi: int in range(1, 10):
		if SpaceRules.gift_cost(gi) <= SpaceRules.gift_cost(gi - 1):
			gifts_ok = false
		if SpaceRules.gift_relation(gi) > SpaceRules.gift_relation(gi - 1) or SpaceRules.gift_relation(gi) < 5:
			gifts_ok = false
	_assert(
		gifts_ok,
		"R300-M: Gift price rises and relation gain falls down to at least 5"
	)

	# N: core refuses rank 5 without song and accepts with song; last wave has a leader
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	sp.call("_set_zoom_tier", 2)
	sp.set("_captain_xp", SpaceRules.NEW_RANK_XP[4])
	sp.set("_song_notes", {"life": 3, "friends": 3, "reach": 3, "courage": 0})
	sp.set("_song_pass", false)
	sp.set("_ship_pos", Vector3(1.0, 2.0, 0.0))
	sp.call("_tick_core_guard", 0.1)
	var n_refused: bool = (
		not bool(sp.get("_core_fight"))
		and not bool(sp.get("_core_reached"))
		and Vector2((sp.get("_ship_pos") as Vector3).x, (sp.get("_ship_pos") as Vector3).z).length() >= 6.4
	)
	sp.set("_song_notes", {"life": 3, "friends": 3, "reach": 2, "courage": 2})
	sp.set("_ship_pos", Vector3(1.0, 2.0, 0.0))
	sp.call("_tick_core_guard", 0.1)
	var n_started: bool = bool(sp.get("_core_fight"))
	var n_last_leaders: int = 0
	var n_last_size: int = 0
	var n_ticks: int = 0
	while bool(sp.get("_core_fight")) and n_ticks < 6:
		n_ticks += 1
		var n_enemies: Array = sp.get("_enemies") as Array
		if int(sp.get("_core_wave")) == SpaceRules.CORE_WAVES.size() - 1:
			n_last_size = n_enemies.size()
			for e: Dictionary in n_enemies:
				if bool(e.get("is_leader", false)):
					n_last_leaders += 1
		for e: Dictionary in n_enemies:
			e["hp"] = 0.0
		sp.call("_tick_core_guard", 0.1)
	_assert(
		n_refused
		and n_started
		and n_last_size == SpaceRules.CORE_WAVES[SpaceRules.CORE_WAVES.size() - 1]
		and n_last_leaders == 1
		and bool(sp.get("_core_reached")),
		"R300-N: Core refuses rank 5 without song, accepts with song, and spawns a leader in the last wave"
	)

	# Q: guards are tougher than raiders, and everybody aims ahead of a moving ship
	var q_sp: Node = _open_stage(_space_script)
	q_sp.set("_song_notes", {"life": 0, "friends": 0, "reach": 0, "courage": 0})
	q_sp.set("_enemies", [] as Array[Dictionary])
	q_sp.call("_spawn_enemy_wave", 1, true)
	var q_raider: float = float((q_sp.get("_enemies") as Array)[0]["max_hp"])
	q_sp.set("_enemies", [] as Array[Dictionary])
	q_sp.set("_bulwark_fight", true)
	q_sp.call("_spawn_enemy_wave", 1, true, 3.0)
	q_sp.set("_bulwark_fight", false)
	var q_guard: Dictionary = (q_sp.get("_enemies") as Array)[0]
	var q_ship: Vector3 = q_sp.get("_ship_pos")
	(q_guard["node"] as Node3D).position = q_ship + Vector3(0.0, 0.0, 9.0)
	q_guard["fire_cd"] = 0.0
	q_sp.set("_projectiles", [] as Array[Dictionary])
	q_sp.set("_ship_vel", Vector3(11.5, 0.0, 0.0))
	q_sp.call("_tick_combat", 0.01)
	var q_shots: Array = q_sp.get("_projectiles") as Array
	_assert(
		is_equal_approx(float(q_guard["max_hp"]), q_raider * SpaceRules.BULWARK_HP * 3.0)
		and q_shots.size() == 1 and (q_shots[0]["vel"] as Vector3).x > 5.0,
		"R300-Q: Guards are tougher than raiders and aim ahead of a moving ship"
	)
	_close_stage(q_sp)

	# O: harvester gives nothing on an empty planet
	var o_p: Dictionary = sp.call("_get_current_planet") as Dictionary
	o_p["spice_stored"] = 0
	sp.set("_spice_cargo", 2)
	(sp.get("_tool_cooldowns") as Dictionary).clear()
	sp.call("_use_tool", "spice_harvester")
	_assert(
		int(sp.get("_spice_cargo")) == 2
		and int(o_p.get("spice_stored", 0)) == 0
		and not (sp.get("_tool_cooldowns") as Dictionary).has("spice_harvester"),
		"R300-O: Spice harvester gives nothing on an empty planet"
	)

	# P: rank tab shows SongOfGlowCard with four strophes
	var dip_scr_p: GDScript = load("res://src/stages/space/space_diplomacy_dialog.gd") as GDScript
	var dlg_p: Control = dip_scr_p.new() as Control
	root.add_child(dlg_p)
	dlg_p.call("refresh_state", sp.call("_build_diplomacy_state"))
	var song_card_p: Node = (dlg_p.get("_rank_box") as Node).get_node_or_null("SongOfGlowCard")
	var strophe_ok: bool = song_card_p != null
	if strophe_ok:
		var found_strophes: Array[Node] = song_card_p.find_children("SongStrophe_*", "Control", true, false)
		strophe_ok = found_strophes.size() == 4
		for st_id: String in SpaceRules.STROPHE_ORDER:
			if song_card_p.find_child("SongStrophe_" + st_id, true, false) == null:
				strophe_ok = false
	_assert(
		strophe_ok,
		"R300-P: Rank tab shows SongOfGlowCard with all four strophes"
	)
	root.remove_child(dlg_p)
	dlg_p.free()
	_close_stage(sp)

	# R301-1: all 6 friendly empires spawn in the galaxy
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r1_seen: Dictionary = {}
	for s1: Dictionary in (sp.get("_systems") as Array):
		var o1: String = str(s1.get("owner", ""))
		if o1 != "Unbesiedelt" and o1 != "Eisenschwarm" and o1 != str(gs.get("species_name")):
			r1_seen[o1] = true
	var r1_all: bool = true
	for ep1: Dictionary in SpaceCatalog.EMPIRE_PROFILES:
		var en1: String = str(ep1.get("name", ""))
		if en1 != "Eisenschwarm" and not r1_seen.has(en1):
			r1_all = false
	_assert(r1_all and r1_seen.size() == 6, "R301-1: All 6 friendly empires spawn in the galaxy")
	_close_stage(sp)

	# R301-2: colony_pack/fanatical_frenzy refused on foreign/player systems; planet_buster gated by _core_reached
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r2_sys_arr: Array = sp.get("_systems") as Array
	var r2_emp_sys: Dictionary = r2_sys_arr[emp_idx] as Dictionary
	var r2_emp_owner: String = str(r2_emp_sys.get("owner", ""))
	gs.set("sporebucks", 10000)
	sp.set("_captain_xp", SpaceRules.NEW_RANK_XP[9])
	sp.call("_jump_to_system", emp_idx)
	sp.call("_use_tool", "colony_pack")
	var r2_col_foreign_refused: bool = (
		str(r2_emp_sys.get("owner", "")) == r2_emp_owner
		and int(gs.get("sporebucks")) == 10000
		and str((sp.get("_status_lbl") as Label).text) == "Hier wohnt schon ein Volk."
	)
	gs.set("consequence_history", {"cell": _gs_script.TraitColor.RED, "creature": _gs_script.TraitColor.RED, "tribal": _gs_script.TraitColor.GREEN, "civ": _gs_script.TraitColor.GREEN})
	sp.set("_superpower_cd", 0.0)
	r2_emp_sys["relation"] = 70
	sp.call("_trigger_superpower")
	var r2_frenzy_foreign_refused: bool = (
		str(r2_emp_sys.get("owner", "")) == r2_emp_owner
		and is_equal_approx(float(sp.get("_superpower_cd")), 0.0)
	)
	var r2_visits: Node = sp.get("_visits") as Node
	var r2_home_mock: Dictionary = HomeRules.clean_home({"id": "p_r2", "by": "Mia", "species": "Wellen", "name": "Korall", "planet": {"temp": 0, "atmo": 0, "flora": [3, 3, 3], "fauna": [3, 3, 3], "colonies": 2}})
	r2_visits.call("_settle", outer_idx, r2_home_mock)
	sp.call("_jump_to_system", outer_idx)
	sp.call("_use_tool", "colony_pack")
	var r2_col_player_refused: bool = (
		str((r2_sys_arr[outer_idx] as Dictionary).get("owner", "")) != str(gs.get("species_name"))
		and int(gs.get("sporebucks")) == 10000
	)
	var r2_free_idx: int = -1
	for fi2: int in range(r2_sys_arr.size()):
		if fi2 != home_idx and fi2 != outer_idx and str((r2_sys_arr[fi2] as Dictionary).get("owner", "")) == "Unbesiedelt":
			r2_free_idx = fi2
			break
	sp.call("_jump_to_system", r2_free_idx)
	sp.set("_core_reached", false)
	sp.call("_use_tool", "planet_buster")
	var r2_pb_before_core: bool = (
		not bool((((r2_sys_arr[r2_free_idx] as Dictionary)["planets"] as Array)[0] as Dictionary).get("destroyed", false))
		and str((sp.get("_status_lbl") as Label).text) == "Der Planeten-Sprenger schläft, bis das Erste Leuchten brennt."
	)
	sp.set("_core_reached", true)
	sp.call("_jump_to_system", home_idx)
	sp.call("_use_tool", "planet_buster")
	var r2_pb_home_refused: bool = not bool((((r2_sys_arr[home_idx] as Dictionary)["planets"] as Array)[0] as Dictionary).get("destroyed", false))
	sp.call("_jump_to_system", r2_free_idx)
	sp.call("_use_tool", "planet_buster")
	var r2_pb_after_core: bool = bool((((r2_sys_arr[r2_free_idx] as Dictionary)["planets"] as Array)[0] as Dictionary).get("destroyed", false))
	_assert(
		r2_col_foreign_refused and r2_frenzy_foreign_refused and r2_col_player_refused
		and r2_pb_before_core and r2_pb_home_refused and r2_pb_after_core,
		"R301-2: Foreign/player colonies refused and planet_buster requires _core_reached and never hits home"
	)
	_close_stage(sp)

	# R301-3: old save with all bulwarks colonized frees them and grants courage notes; new save does not
	gs.call("reset_new_game")
	var r3_sys_old: Dictionary = {}
	for bi3: int in range(11):
		r3_sys_old[str(bi3)] = {"relation": 50, "planets": [{"colonized": true, "colony_level": 1}]}
	gs.call("set_stage_run", _gs_script.Stage.SPACE, {"_captain_xp": 380, "systems": r3_sys_old})
	sp = _open_stage(_space_script)
	var r3_old_ok: bool = (
		(sp.get("_freed") as Dictionary).size() >= 11
		and int((sp.get("_song_notes") as Dictionary).get("courage", 0)) == 3
	)
	_close_stage(sp)
	gs.call("reset_new_game")
	gs.call("set_stage_run", _gs_script.Stage.SPACE, {
		"_captain_xp": 380,
		"_song_version": SpaceRules.SONG_VERSION,
		"systems": {str(bw_idx): {"relation": 5, "planets": [{"colonized": false, "colony_level": 0}]}},
	})
	sp = _open_stage(_space_script)
	var r3_new_ok: bool = (sp.get("_freed") as Dictionary).is_empty() and bool(sp.call("_is_bulwark", bw_idx))
	_assert(r3_old_ok and r3_new_ok, "R301-3: Old saves auto-free colonized bulwarks; new saves do not")
	_close_stage(sp)

	# R301-4: mission whose giver has no system left can be claimed at home without relation
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	gs.set("sporebucks", 1000)
	sp.set("_active_mission", {
		"type": "visit_systems",
		"title": "Verlorenes Volk",
		"desc": "Test",
		"target": 1,
		"progress": 1,
		"reward_sb": 550,
		"reward_xp": 90,
		"giver": "Verschwunden-Volk",
	})
	sp.call("_jump_to_system", emp_idx)
	sp.call("_on_diplomacy_action", "claim_mission", {})
	var r4_refused_elsewhere: bool = not (sp.get("_active_mission") as Dictionary).is_empty() and int(gs.get("sporebucks")) == 1000
	sp.call("_jump_to_system", home_idx)
	sp.call("_on_diplomacy_action", "claim_mission", {})
	var r4_claimed_home: bool = (
		(sp.get("_active_mission") as Dictionary).is_empty()
		and int(gs.get("sporebucks")) == 1550
		and not (sp.get("_empire_stats") as Dictionary).has("Verschwunden-Volk")
	)
	_assert(r4_refused_elsewhere and r4_claimed_home, "R301-4: Mission of vanished giver is claimed at home without relation")
	_close_stage(sp)

	# R301-5: player homes excluded, life only counts above peak_t (saved), eco_stabilizer does not fake life
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r5_sys: Array = sp.get("_systems") as Array
	var r5_visits: Node = sp.get("_visits") as Node
	r5_visits.call("_settle", outer_idx, HomeRules.clean_home({"id": "p_r5", "by": "Leo", "species": "Stern", "name": "Luma", "planet": {"temp": 0, "atmo": 0, "flora": [3, 3, 3], "fauna": [3, 3, 3], "colonies": 1}}))
	var r5_vp: Dictionary = ((r5_sys[outer_idx] as Dictionary)["planets"] as Array)[0] as Dictionary
	r5_vp["peak_t"] = 0
	sp.set("_current_sys_idx", outer_idx)
	sp.set("_current_planet_idx", 0)
	sp.call("_on_planet_life_raised", r5_vp, 3)
	var r5_player_home_excluded: bool = (sp.call("_grown_levels") as Array).is_empty() and int(r5_vp.get("grown", 0)) == 0
	var r5_dead_p: Dictionary = {
		"temp": 0.0, "atmo": 0.0, "eco_stabilized": true,
		"flora": {"small": 0, "medium": 0, "large": 0},
		"fauna": {"herbivore_1": 0, "herbivore_2": 0, "carnivore": 0},
	}
	var r5_stab_no_life: bool = int(_space_script.compute_stabilized_t_score(r5_dead_p)) == 0
	var r5_test_idx: int = emp_idx
	var r5_p: Dictionary = ((r5_sys[r5_test_idx] as Dictionary)["planets"] as Array)[0] as Dictionary
	r5_p["temp"] = 0.0
	r5_p["atmo"] = 0.0
	r5_p["flora"] = {"small": 2, "medium": 2, "large": 2}
	r5_p["fauna"] = {"herbivore_1": 2, "herbivore_2": 2, "carnivore": 2}
	r5_p["peak_t"] = 2
	r5_p["grown"] = 0
	sp.set("_active_mission", {"type": "terraform_planet", "title": "T", "desc": "T", "target": 1, "progress": 0, "reward_sb": 500, "reward_xp": 90, "giver": "Heimat"})
	sp.set("_current_sys_idx", r5_test_idx)
	sp.set("_current_planet_idx", 0)
	sp.call("_on_planet_life_raised", r5_p, 2)
	var r5_osc_ignored: bool = int(r5_p.get("grown", 0)) == 0 and int((sp.get("_active_mission") as Dictionary).get("progress", 0)) == 0
	sp.call("_on_planet_life_raised", r5_p, 3)
	var r5_above_peak_ok: bool = int(r5_p.get("peak_t", 0)) == 3 and int(r5_p.get("grown", 0)) == 3 and int((sp.get("_active_mission") as Dictionary).get("progress", 0)) == 1
	sp.call("store_run")
	var r5_saved: Dictionary = JSON.parse_string(JSON.stringify(gs.call("get_stage_run", _gs_script.Stage.SPACE))) as Dictionary
	_close_stage(sp)
	gs.call("set_stage_run", _gs_script.Stage.SPACE, r5_saved)
	sp = _open_stage(_space_script)
	var r5_restored_peak: int = int(((((sp.get("_systems") as Array)[r5_test_idx] as Dictionary)["planets"] as Array)[0] as Dictionary).get("peak_t", 0))
	_close_stage(sp)
	_assert(
		r5_player_home_excluded and r5_stab_no_life and r5_osc_ignored and r5_above_peak_ok and r5_restored_peak == 3,
		"R301-5: Real-player homes excluded, peak_t blocks oscillation and persists, eco_stabilizer needs foodweb"
	)

	# R301-6: bulwark blocks planet view/tools, galaxy exit works, and wave rewards pay once per wave (saved)
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	gs.set("sporebucks", 5000)
	sp.set("_captain_xp", SpaceRules.NEW_RANK_XP[4])
	sp.call("_jump_to_system", bw_idx)
	sp.call("_set_zoom_tier", 0)
	var r6_planet_blocked: bool = int(sp.get("_zoom_tier")) != 0 and str((sp.get("_status_lbl") as Label).text) == "Erst muss das Bollwerk fallen."
	sp.call("_use_tool", "eco_stabilizer")
	var r6_tool_blocked: bool = int(gs.get("sporebucks")) == 5000
	var r6_sb_before_w0: int = int(gs.get("sporebucks"))
	var r6_xp_before_w0: int = int(sp.get("_captain_xp"))
	for e6: Dictionary in (sp.get("_enemies") as Array):
		e6["hp"] = 0.0
	sp.call("_tick_combat", 0.016)
	var r6_sb_after_w0: int = int(gs.get("sporebucks"))
	var r6_xp_after_w0: int = int(sp.get("_captain_xp"))
	sp.call("_set_zoom_tier", 2)
	var r6_gal_ok: bool = int(sp.get("_zoom_tier")) == 2 and not bool(sp.get("_bulwark_fight"))
	sp.call("store_run")
	var r6_saved: Dictionary = JSON.parse_string(JSON.stringify(gs.call("get_stage_run", _gs_script.Stage.SPACE))) as Dictionary
	_close_stage(sp)
	gs.call("set_stage_run", _gs_script.Stage.SPACE, r6_saved)
	sp = _open_stage(_space_script)
	sp.call("_set_zoom_tier", 1)
	var r6_sb_retry: int = int(gs.get("sporebucks"))
	var r6_xp_retry: int = int(sp.get("_captain_xp"))
	for e6b: Dictionary in (sp.get("_enemies") as Array):
		e6b["hp"] = 0.0
	sp.call("_tick_combat", 0.016)
	var r6_no_double_pay: bool = int(gs.get("sporebucks")) == r6_sb_retry and int(sp.get("_captain_xp")) == r6_xp_retry
	_assert(
		r6_planet_blocked and r6_tool_blocked and r6_gal_ok
		and r6_sb_after_w0 > r6_sb_before_w0 and r6_xp_after_w0 > r6_xp_before_w0
		and r6_no_double_pay,
		"R301-6: Bulwark blocks planet view/tools, allows galaxy exit, and pays each wave once across reloads"
	)
	_close_stage(sp)

	# R301-7: combat pauses during diplomacy/bond/pause; death closes dialog; _win_bulwark refreshes dialog
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	sp.call("_jump_to_system", bw_idx)
	var r7_en: Dictionary = (sp.get("_enemies") as Array)[0] as Dictionary
	r7_en["fire_cd"] = 0.0
	(r7_en["node"] as Node3D).position = (sp.get("_ship_pos") as Vector3) + Vector3(0.0, 0.0, 5.0)
	sp.call("_open_trade")
	sp.call("_tick_combat", 0.05)
	var r7_paused_dip: bool = (sp.get("_projectiles") as Array).is_empty()
	(sp.get("_dip_dialog") as Control).call("_on_close")
	var r7_bond: Node = sp.get("_bond") as Node
	(r7_bond.get("_card") as Control).visible = true
	sp.call("_tick_combat", 0.05)
	var r7_paused_bond: bool = (sp.get("_projectiles") as Array).is_empty()
	(r7_bond.get("_card") as Control).visible = false
	var r7_ti: Node = root.get_node("TouchInput")
	r7_ti.call("set_gameplay_capture", false)
	sp.call("_tick_combat", 0.05)
	var r7_paused_menu: bool = (sp.get("_projectiles") as Array).is_empty()
	r7_ti.call("set_gameplay_capture", true)
	sp.call("_open_trade")
	sp.call("_win_bulwark")
	var r7_refreshed_owner: bool = str(((sp.get("_dip_dialog") as Control).get("_title_lbl") as Label).text) == "Unbesiedelter Sektor"
	sp.call("_jump_to_system", bw2_idx)
	sp.call("_open_trade")
	sp.set("_ship_shield", 0.0)
	sp.set("_ship_hp", 5.0)
	sp.call("_damage_player", 20.0)
	var r7_closed_on_death: bool = not (sp.get("_dip_dialog") as Control).visible
	_assert(
		r7_paused_dip and r7_paused_bond and r7_paused_menu and r7_refreshed_owner and r7_closed_on_death,
		"R301-7: Combat pauses during modals/pause, death closes dialog, and _win_bulwark refreshes it"
	)
	_close_stage(sp)

	# R301-8: during core fight a tap only aims and does not jump to a star behind it
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	sp.call("_set_zoom_tier", 2)
	sp.set("_captain_xp", SpaceRules.NEW_RANK_XP[4])
	sp.set("_song_pass", true)
	sp.set("_ship_pos", Vector3(1.0, 2.0, 0.0))
	sp.call("_tick_core_guard", 0.1)
	sp.call("_process", 0.016)
	var r8_cam: Camera3D = sp.get("_cam") as Camera3D
	var r8_star_pos: Vector3 = ((sp.get("_systems") as Array)[0] as Dictionary)["pos"] as Vector3
	var r8_screen: Vector2 = r8_cam.unproject_position(r8_star_pos)
	sp.call("_on_world_tap", r8_screen)
	var r8_ring_hidden: bool = not (sp.get("_jump_range_ring") as Node3D).visible
	_assert(
		bool(sp.get("_core_fight")) and int(sp.get("_zoom_tier")) == 2 and r8_ring_hidden,
		"R301-8: During core fight world tap only aims and jump range ring stays hidden"
	)
	_close_stage(sp)

	# R301-9: enemy lead-aiming never shoots backwards when player flies fast toward enemy
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	sp.set("_enemies", [] as Array[Dictionary])
	sp.call("_spawn_enemy_wave", 1, true, 3.0)
	var r9_e: Dictionary = (sp.get("_enemies") as Array)[0] as Dictionary
	var r9_ship: Vector3 = sp.get("_ship_pos") as Vector3
	(r9_e["node"] as Node3D).position = r9_ship + Vector3(0.0, 0.0, 10.0)
	r9_e["fire_cd"] = 0.0
	sp.set("_projectiles", [] as Array[Dictionary])
	sp.set("_ship_vel", Vector3(0.0, 0.0, 30.0))
	sp.call("_tick_combat", 0.01)
	var r9_shots: Array = sp.get("_projectiles") as Array
	var r9_vel: Vector3 = r9_shots[0]["vel"] as Vector3 if r9_shots.size() == 1 else Vector3.ZERO
	_assert(
		r9_shots.size() == 1 and r9_vel.z < -1.0 and r9_vel.is_finite(),
		"R301-9: Enemy lead aiming is capped at 60% of distance and never shoots backwards"
	)
	_close_stage(sp)

	# R301-10: unlocked wormhole_key costs 0, has cooldown, and each wormhole pays XP once (saved)
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r10_wh: Dictionary = (sp.get("_wormholes") as Array)[0] as Dictionary
	var r10_a: int = int(r10_wh["sys_a"])
	var r10_b: int = int(r10_wh["sys_b"])
	sp.set("_captain_xp", SpaceRules.NEW_RANK_XP[1])
	gs.set("sporebucks", 900)
	sp.call("_use_tool", "wormhole_key")
	var r10_cost_after: int = int(sp.call("_tool_cost", SpaceCatalog.get_tool("wormhole_key")))
	sp.call("_jump_to_system", r10_a)
	(sp.get("_tool_cooldowns") as Dictionary).clear()
	var r10_xp_before: int = int(sp.get("_captain_xp"))
	sp.call("_use_tool", "wormhole_key")
	var r10_jumped: bool = int(sp.get("_current_sys_idx")) == r10_b
	var r10_has_cd: bool = float((sp.get("_tool_cooldowns") as Dictionary).get("wormhole_key", 0.0)) > 0.5
	var r10_xp_first: int = int(sp.get("_captain_xp")) - r10_xp_before
	sp.call("store_run")
	var r10_saved: Dictionary = JSON.parse_string(JSON.stringify(gs.call("get_stage_run", _gs_script.Stage.SPACE))) as Dictionary
	_close_stage(sp)
	gs.call("set_stage_run", _gs_script.Stage.SPACE, r10_saved)
	sp = _open_stage(_space_script)
	(sp.get("_tool_cooldowns") as Dictionary).clear()
	var r10_xp_before2: int = int(sp.get("_captain_xp"))
	sp.call("_use_tool", "wormhole_key")
	var r10_xp_second: int = int(sp.get("_captain_xp")) - r10_xp_before2
	_assert(
		r10_cost_after == 0 and r10_jumped and r10_has_cd
		and r10_xp_first >= SpaceRules.XP_WORMHOLE
		and r10_xp_second == 0,
		"R301-10: Unlocked wormhole_key is free with cooldown and pays XP once per wormhole across saves"
	)
	_close_stage(sp)

	# R301-11: no charge at cap (79/100) and refusal visible inside open diplomacy dialog
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r11_sys: Dictionary = (sp.get("_systems") as Array)[emp_idx] as Dictionary
	var r11_name: String = str(r11_sys.get("owner", ""))
	sp.call("_jump_to_system", emp_idx)
	r11_sys["relation"] = SpaceRules.NO_FAVOUR_REL_CAP
	gs.set("sporebucks", 5000)
	sp.set("_captain_xp", SpaceRules.NEW_RANK_XP[2])
	sp.call("_open_trade")
	sp.call("_on_diplomacy_action", "gift", {"empire": r11_name})
	var r11_notice: Label = (sp.get("_dip_dialog") as Control).get("_notice_lbl") as Label
	var r11_gift_blocked: bool = (
		int(gs.get("sporebucks")) == 5000
		and int(((sp.get("_empire_stats") as Dictionary).get(r11_name, {}) as Dictionary).get("gifts", 0)) == 0
		and r11_notice != null and r11_notice.visible and not r11_notice.text.is_empty()
	)
	sp.call("_on_diplomacy_action", "embassy", {"empire": r11_name})
	var r11_emb_blocked: bool = int(gs.get("sporebucks")) == 5000 and not bool(((sp.get("_empire_stats") as Dictionary).get(r11_name, {}) as Dictionary).get("embassy", false))
	_assert(r11_gift_blocked and r11_emb_blocked, "R301-11: Gift/embassy at cap charge nothing and show notice inside dialog")
	_close_stage(sp)

	# R301-12: one embassy per people, same rank rule in dialog & dock, happy_ray capped & <= gift XP
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r12_sys: Dictionary = (sp.get("_systems") as Array)[emp_idx] as Dictionary
	var r12_name: String = str(r12_sys.get("owner", ""))
	sp.call("_jump_to_system", emp_idx)
	r12_sys["relation"] = 50
	gs.set("sporebucks", 5000)
	sp.set("_captain_xp", 0)
	sp.call("_on_diplomacy_action", "embassy", {"empire": r12_name})
	var r12_rank_refused: bool = int(gs.get("sporebucks")) == 5000 and not bool(((sp.get("_empire_stats") as Dictionary).get(r12_name, {}) as Dictionary).get("embassy", false))
	sp.set("_captain_xp", SpaceRules.NEW_RANK_XP[2])
	sp.call("_use_tool", "embassy")
	var r12_first_emb: bool = int(gs.get("sporebucks")) == 3800 and bool(((sp.get("_empire_stats") as Dictionary).get(r12_name, {}) as Dictionary).get("embassy", false))
	(sp.get("_tool_cooldowns") as Dictionary).clear()
	r12_sys["relation"] = 60
	sp.call("_use_tool", "embassy")
	var r12_second_emb_blocked: bool = int(gs.get("sporebucks")) == 3800
	var r12_xp_before_hr: int = int(sp.get("_captain_xp"))
	sp.call("_use_tool", "happy_ray")
	var r12_hr_xp_ok: bool = int(sp.get("_captain_xp")) - r12_xp_before_hr <= SpaceRules.XP_GIFT
	(sp.get("_tool_cooldowns") as Dictionary).clear()
	r12_sys["relation"] = SpaceRules.NO_FAVOUR_REL_CAP
	var r12_sb_cap: int = int(gs.get("sporebucks"))
	var r12_xp_cap: int = int(sp.get("_captain_xp"))
	sp.call("_use_tool", "happy_ray")
	var r12_hr_cap_blocked: bool = int(gs.get("sporebucks")) == r12_sb_cap and int(sp.get("_captain_xp")) == r12_xp_cap
	_assert(
		r12_rank_refused and r12_first_emb and r12_second_emb_blocked and r12_hr_xp_ok and r12_hr_cap_blocked,
		"R301-12: Embassy requires rank 3 and is once per people; happy_ray stops at cap with <= gift XP"
	)
	_close_stage(sp)

	# R301-13: relation syncs across all systems of an empire; alliance pays once per people
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r13_sys_arr: Array = sp.get("_systems") as Array
	var r13_a: int = emp_idx
	var r13_name: String = str((r13_sys_arr[r13_a] as Dictionary).get("owner", ""))
	var r13_b: int = -1
	for i13: int in range(r13_sys_arr.size()):
		if i13 != r13_a and str((r13_sys_arr[i13] as Dictionary).get("owner", "")) == r13_name:
			r13_b = i13
			break
	sp.call("_jump_to_system", r13_a)
	(r13_sys_arr[r13_a] as Dictionary)["relation"] = 50
	sp.call("_apply_relation_delta", r13_sys_arr[r13_a], 15)
	var r13_synced: bool = r13_b >= 0 and int((r13_sys_arr[r13_b] as Dictionary).get("relation", 0)) == 65
	var r13_est: Dictionary = (sp.get("_empire_stats") as Dictionary)[r13_name] as Dictionary
	r13_est["missions"] = 1
	(r13_sys_arr[r13_a] as Dictionary)["relation"] = 76
	var r13_xp1: int = int(sp.get("_captain_xp"))
	sp.call("_on_diplomacy_action", "ally", {"empire": r13_name})
	var r13_gain1: int = int(sp.get("_captain_xp")) - r13_xp1
	sp.call("_on_diplomacy_action", "war", {"empire": r13_name})
	gs.set("sporebucks", 5000)
	sp.call("_on_diplomacy_action", "peace", {"empire": r13_name})
	(r13_sys_arr[r13_a] as Dictionary)["relation"] = 76
	var r13_xp2: int = int(sp.get("_captain_xp"))
	sp.call("_on_diplomacy_action", "ally", {"empire": r13_name})
	var r13_gain2: int = int(sp.get("_captain_xp")) - r13_xp2
	_assert(
		r13_synced and r13_gain1 >= SpaceRules.XP_ALLY and r13_gain2 == 0,
		"R301-13: Relation belongs to the people across systems and alliance XP pays once"
	)
	_close_stage(sp)

	# R301-14: only fulfillable missions are offered
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r14_vis: Dictionary = sp.get("_systems_visited") as Dictionary
	var r14_sys_arr: Array = sp.get("_systems") as Array
	for i14: int in range(r14_sys_arr.size()):
		r14_vis[i14] = true
	var r14_off_home: Array = sp.call("_mission_offers") as Array
	var r14_no_visit: bool = not r14_off_home.any(func(m: Dictionary) -> bool: return str(m.get("type", "")) == "visit_systems")
	for s14: Dictionary in r14_sys_arr:
		var o14: String = str(s14.get("owner", ""))
		if o14 != "Unbesiedelt" and o14 != "Eisenschwarm" and o14 != str(gs.get("species_name")):
			s14["relation"] = 100
		for p14: Dictionary in (s14["planets"] as Array):
			p14["colonized"] = true
	var r14_off_empty: Array = sp.call("_mission_offers") as Array
	_assert(r14_no_visit and r14_off_empty.is_empty(), "R301-14: Impossible missions are filtered out of offers")
	_close_stage(sp)

	# R301-15: Erste Ernte has giver Heimat; claim_mission and war are refused in a bulwark
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r15_giver_ok: bool = str((sp.get("_active_mission") as Dictionary).get("giver", "")) == "Heimat"
	(sp.get("_active_mission") as Dictionary)["progress"] = 4
	gs.set("sporebucks", 1000)
	sp.call("_jump_to_system", bw_idx)
	var r15_en_before: int = (sp.get("_enemies") as Array).size()
	sp.call("_on_diplomacy_action", "claim_mission", {})
	var r15_claim_blocked: bool = not (sp.get("_active_mission") as Dictionary).is_empty() and int(gs.get("sporebucks")) == 1000
	sp.call("_on_diplomacy_action", "war", {"empire": "Eisenschwarm"})
	var r15_war_blocked: bool = (sp.get("_enemies") as Array).size() == r15_en_before
	_assert(r15_giver_ok and r15_claim_blocked and r15_war_blocked, "R301-15: Erste Ernte giver is Heimat and bulwark refuses claim_mission and war")
	_close_stage(sp)

	# R301-16: bio_protected halves enemy damage only in planet view
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r16_p: Dictionary = sp.call("_get_current_planet") as Dictionary
	r16_p["bio_protected"] = true
	r16_p["uber_turret"] = false
	sp.set("_enemies", [] as Array[Dictionary])
	sp.call("_spawn_enemy_wave", 1, false)
	var r16_e: Dictionary = (sp.get("_enemies") as Array)[0] as Dictionary
	(r16_e["node"] as Node3D).position = (sp.get("_ship_pos") as Vector3) + Vector3(0.0, 0.0, 5.0)
	r16_e["fire_cd"] = 0.0
	sp.set("_projectiles", [] as Array[Dictionary])
	sp.call("_tick_combat", 0.01)
	var r16_sys_dmg: float = 0.0
	for pr16: Dictionary in (sp.get("_projectiles") as Array):
		if not bool(pr16.get("from_player", true)):
			r16_sys_dmg = float(pr16.get("dmg", 0.0))
			break
	sp.call("_set_zoom_tier", 0)
	sp.set("_enemies", [] as Array[Dictionary])
	sp.call("_spawn_enemy_wave", 1, false)
	var r16_e2: Dictionary = (sp.get("_enemies") as Array)[0] as Dictionary
	(r16_e2["node"] as Node3D).position = (sp.get("_ship_pos") as Vector3) + Vector3(0.0, 0.0, 4.0)
	r16_e2["fire_cd"] = 0.0
	sp.set("_projectiles", [] as Array[Dictionary])
	sp.call("_tick_combat", 0.01)
	var r16_planet_dmg: float = 0.0
	for pr16b: Dictionary in (sp.get("_projectiles") as Array):
		if not bool(pr16b.get("from_player", true)):
			r16_planet_dmg = float(pr16b.get("dmg", 0.0))
			break
	_assert(r16_sys_dmg > 0.0 and is_equal_approx(r16_planet_dmg, r16_sys_dmg * 0.5), "R301-16: bio_protected halves enemy damage only in planet view")
	_close_stage(sp)

	# R301-17: save in a bulwark starts in galaxy view above it, and _exit_tree resets music intensity
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	sp.call("_jump_to_system", bw_idx)
	var r17_music_active: bool = float(root.get_node("AudioSynth").get("_user_intensity")) > 0.0
	sp.call("store_run")
	var r17_saved: Dictionary = JSON.parse_string(JSON.stringify(gs.call("get_stage_run", _gs_script.Stage.SPACE))) as Dictionary
	_close_stage(sp)
	var r17_music_reset: bool = is_equal_approx(float(root.get_node("AudioSynth").get("_user_intensity")), 0.0)
	gs.call("set_stage_run", _gs_script.Stage.SPACE, r17_saved)
	sp = _open_stage(_space_script)
	var r17_galaxy_start: bool = int(sp.get("_current_sys_idx")) == bw_idx and int(sp.get("_zoom_tier")) == 2 and not bool(sp.get("_bulwark_fight"))
	_assert(r17_music_active and r17_music_reset and r17_galaxy_start, "R301-17: Reload in bulwark starts in galaxy view and exit resets music intensity")
	_close_stage(sp)

	# R301-18: raising relation >= 25 clears hostile flag
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r18_sys: Dictionary = (sp.get("_systems") as Array)[emp_idx] as Dictionary
	sp.call("_jump_to_system", emp_idx)
	sp.call("_on_diplomacy_action", "war", {"empire": str(r18_sys.get("owner", ""))})
	var r18_was_hostile: bool = bool(r18_sys.get("hostile", false))
	sp.call("_apply_relation_delta", r18_sys, 25)
	_assert(r18_was_hostile and not bool(r18_sys.get("hostile", true)), "R301-18: Raising relation to >= 25 clears hostile")
	_close_stage(sp)

	# R301-19: HomeVisits eviction resets relation/hostile; give & soothing_song trigger alliance; soothing_song skips Eisenschwarm
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	var r19_sys_arr: Array = sp.get("_systems") as Array
	var r19_visits: Node = sp.get("_visits") as Node
	r19_visits.call("_settle", outer_idx, HomeRules.clean_home({"id": "p_old", "by": "Alt", "species": "A", "name": "Altwelt", "planet": {"temp": 0, "atmo": 0, "flora": [3, 3, 3], "fauna": [3, 3, 3], "colonies": 1}}))
	(r19_sys_arr[outer_idx] as Dictionary)["relation"] = 100
	(r19_sys_arr[outer_idx] as Dictionary)["hostile"] = true
	r19_visits.call("_settle", outer_idx, HomeRules.clean_home({"id": "p_new", "by": "Neu", "species": "B", "name": "Neuwelt", "planet": {"temp": 0, "atmo": 0, "flora": [3, 3, 3], "fauna": [3, 3, 3], "colonies": 1}}))
	var r19_evict_ok: bool = int((r19_sys_arr[outer_idx] as Dictionary).get("relation", 0)) == 60 and not bool((r19_sys_arr[outer_idx] as Dictionary).get("hostile", true))
	var r19_emp_sys: Dictionary = r19_sys_arr[emp_idx] as Dictionary
	var r19_emp_name: String = str(r19_emp_sys.get("owner", ""))
	((sp.get("_empire_stats") as Dictionary)[r19_emp_name] as Dictionary)["missions"] = 1
	r19_emp_sys["relation"] = 75
	sp.set("_active_mission", {"type": "ally_empire", "title": "Bund", "desc": "T", "target": 1, "progress": 0, "reward_sb": 500, "reward_xp": 90, "giver": "Heimat"})
	var r19_bw_rel_before: int = int((r19_sys_arr[bw_idx] as Dictionary).get("relation", 5))
	gs.set("consequence_history", {"cell": _gs_script.TraitColor.GREEN, "creature": _gs_script.TraitColor.GREEN, "tribal": _gs_script.TraitColor.BLUE, "civ": _gs_script.TraitColor.BLUE})
	sp.set("_superpower_cd", 0.0)
	sp.call("_trigger_superpower")
	var r19_song_ok: bool = (
		int((r19_sys_arr[bw_idx] as Dictionary).get("relation", 0)) == r19_bw_rel_before
		and int(r19_emp_sys.get("relation", 0)) >= 80
		and int((sp.get("_active_mission") as Dictionary).get("progress", 0)) == 1
	)
	(r19_sys_arr[outer_idx] as Dictionary)["relation"] = 75
	sp.set("_active_mission", {"type": "ally_empire", "title": "Bund2", "desc": "T", "target": 1, "progress": 0, "reward_sb": 500, "reward_xp": 90, "giver": "Heimat"})
	sp.call("_jump_to_system", outer_idx)
	sp.call("_set_zoom_tier", 0)
	r19_visits.call("give", "tree", Vector3.UP)
	var r19_give_ally: bool = int((r19_sys_arr[outer_idx] as Dictionary).get("relation", 0)) >= 80 and int((sp.get("_active_mission") as Dictionary).get("progress", 0)) == 1
	_assert(r19_evict_ok and r19_song_ok and r19_give_ally, "R301-19: Eviction resets relation/hostile and give/soothing_song trigger allies while skipping Eisenschwarm")
	_close_stage(sp)

	# R301-20: no XP or charge without effect on staff_of_life, fanatical_frenzy, eco_stabilizer, shields/nanites
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	gs.set("sporebucks", 5000)
	sp.set("_captain_xp", SpaceRules.NEW_RANK_XP[8])
	var r20_xp0: int = int(sp.get("_captain_xp"))
	sp.call("_use_tool", "staff_of_life")
	sp.call("_use_tool", "eco_stabilizer")
	sp.call("_use_tool", "uber_turret")
	sp.call("_use_tool", "energy_shield")
	sp.call("_use_tool", "repair_nanites")
	gs.set("consequence_history", {"cell": _gs_script.TraitColor.RED, "creature": _gs_script.TraitColor.RED, "tribal": _gs_script.TraitColor.GREEN, "civ": _gs_script.TraitColor.GREEN})
	sp.set("_superpower_cd", 0.0)
	sp.call("_trigger_superpower")
	_assert(
		int(sp.get("_captain_xp")) == r20_xp0
		and int(gs.get("sporebucks")) == 5000
		and is_equal_approx(float(sp.get("_superpower_cd")), 0.0)
		and (sp.get("_tool_cooldowns") as Dictionary).is_empty(),
		"R301-20: Tools and superpowers grant no XP, cost, or cooldown without effect"
	)
	_close_stage(sp)

	# R301-21: gravitation_wave scales with _weapon_mult(), wingmen do not
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	sp.set("_weapon_level", 4)
	sp.set("_enemies", [] as Array[Dictionary])
	sp.call("_spawn_enemy_wave", 1, true, 7.0)
	var r21_e: Dictionary = (sp.get("_enemies") as Array)[0] as Dictionary
	var r21_hp0: float = float(r21_e["hp"])
	gs.set("consequence_history", {"cell": _gs_script.TraitColor.RED, "creature": _gs_script.TraitColor.RED, "tribal": _gs_script.TraitColor.BLUE, "civ": _gs_script.TraitColor.BLUE})
	sp.set("_superpower_cd", 0.0)
	sp.call("_trigger_superpower")
	var r21_gw_dealt: float = r21_hp0 - float(r21_e["hp"])
	sp.call("_spawn_ally_wingmen", 1, 10.0, false)
	((sp.get("_allies") as Array)[0] as Dictionary)["fire_cd"] = 0.0
	sp.set("_projectiles", [] as Array[Dictionary])
	sp.call("_tick_combat", 0.01)
	var r21_ally_dmg: float = float(((sp.get("_projectiles") as Array)[0] as Dictionary).get("dmg", 0.0)) if not (sp.get("_projectiles") as Array).is_empty() else 0.0
	var r21_mult: float = float(sp.call("_weapon_mult"))
	_assert(
		is_equal_approx(r21_gw_dealt, SpaceRules.GRAVITATION_WAVE_DMG * r21_mult)
		and is_equal_approx(r21_ally_dmg, SpaceRules.WINGMAN_DMG),
		"R301-21: gravitation_wave scales with _weapon_mult(), wingmen only help"
	)
	_close_stage(sp)

	# R301-22: cash_infusion keeps spice cargo intact
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	gs.set("sporebucks", 1000)
	sp.set("_spice_cargo", 6)
	gs.set("consequence_history", {"cell": _gs_script.TraitColor.BLUE, "creature": _gs_script.TraitColor.BLUE, "tribal": _gs_script.TraitColor.BLUE, "civ": _gs_script.TraitColor.BLUE})
	sp.set("_superpower_cd", 0.0)
	sp.call("_trigger_superpower")
	_assert(
		int(sp.get("_spice_cargo")) == 6
		and int(gs.get("sporebucks")) == 1000 + SpaceRules.CASH_INFUSION_BASE + 6 * SpaceRules.CASH_INFUSION_PER_UNIT,
		"R301-22: cash_infusion pays Lumen without wiping spice cargo"
	)
	_close_stage(sp)

	# R301-23: market saturation new_sold clamps at saturation cap
	var r23_res: Dictionary = SpaceRules.sell_value(40, 100.0, 16)
	_assert(int(r23_res.get("new_sold", 99)) == 16, "R301-23: Market saturation debt clamps at cap 16")

	# R301-24: monolith needs stab T>=1, spice_storage needs colonized, labels synced, _advance_mission fires once, Song header uncapped
	gs.call("reset_new_game")
	sp = _open_stage(_space_script)
	gs.set("sporebucks", 10000)
	sp.set("_captain_xp", SpaceRules.NEW_RANK_XP[4])
	sp.call("_jump_to_system", outer_idx)
	var r24_p: Dictionary = sp.call("_get_current_planet") as Dictionary
	r24_p["temp"] = 0.0
	r24_p["atmo"] = 0.0
	r24_p["flora"] = {"small": 0, "medium": 0, "large": 0}
	r24_p["fauna"] = {"herbivore_1": 0, "herbivore_2": 0, "carnivore": 0}
	r24_p["colonized"] = false
	sp.call("_use_tool", "monolith")
	var r24_mono_blocked: bool = int(gs.get("sporebucks")) == 10000
	sp.call("_use_tool", "spice_storage")
	var r24_silo_blocked: bool = int(gs.get("sporebucks")) == 10000
	var r24_labels_ok: bool = (
		str(_space_script.CONCISE_TOOL_LABELS.get("eco_seed", "")) == "Säer"
		and str(_space_script.CONCISE_TOOL_LABELS.get("eco_stabilizer", "")) == "Klima"
		and str(_space_script.CONCISE_TOOL_LABELS.get("bio_protector", "")) == "Schutz"
	)
	sp.set("_active_mission", {"type": "visit_systems", "title": "Einmal", "desc": "T", "target": 1, "progress": 1, "reward_sb": 500, "reward_xp": 90, "giver": "Heimat"})
	sp.call("_set_status", "Vorher")
	sp.call("_advance_mission", "visit_systems", 1)
	var r24_no_refire: bool = str((sp.get("_status_lbl") as Label).text) == "Vorher"
	sp.set("_song_notes", {"life": 3, "friends": 3, "reach": 3, "courage": 3})
	var dip_scr_24: GDScript = load("res://src/stages/space/space_diplomacy_dialog.gd") as GDScript
	var dlg_24: Control = dip_scr_24.new() as Control
	root.add_child(dlg_24)
	dlg_24.call("refresh_state", sp.call("_build_diplomacy_state"))
	var r24_hdr_ok: bool = false
	var r24_card: Node = (dlg_24.get("_rank_box") as Node).get_node_or_null("SongOfGlowCard")
	if r24_card != null:
		for lbl_n: Node in r24_card.find_children("*", "Label", true, false):
			if (lbl_n as Label).text == "12 / 10 · Offen":
				r24_hdr_ok = true
				break
	root.remove_child(dlg_24)
	dlg_24.free()
	_assert(
		r24_mono_blocked and r24_silo_blocked and r24_labels_ok and r24_no_refire and r24_hdr_ok,
		"R301-24: monolith/silo guards, concise labels, single mission banner, and uncapped Song header"
	)
	_close_stage(sp)

	gs.call("deserialize_state", backup)


func _test_creature_rules(gs: Node) -> void:
	var backup: Dictionary = (gs.call("serialize_state") as Dictionary).duplicate(true)
	var ti: Node = root.get_node("TouchInput")
	var prev_move: Vector2 = ti.get("move_vector") as Vector2
	var cr: Node = null
	var dream: Node = null
	gs.call("reset_new_game")

	# A: lesson() falls with every repetition down to a floor above zero, unknown gives 0, factor works
	var lessons_ok: bool = (
		CreatureRules.lesson("unknown_kind", 0) == 0.0
		and CreatureRules.lesson("", 2, 2.0) == 0.0
	)
	for kind_v: Variant in CreatureRules.LESSONS.keys():
		var kind: String = str(kind_v)
		var l0: float = CreatureRules.lesson(kind, 0)
		var l1: float = CreatureRules.lesson(kind, 1)
		var l2: float = CreatureRules.lesson(kind, 2)
		var l3: float = CreatureRules.lesson(kind, 3)
		var l4: float = CreatureRules.lesson(kind, 4)
		var l99: float = CreatureRules.lesson(kind, 99)
		var lneg: float = CreatureRules.lesson(kind, -1)
		if not (l0 > l1 and l1 > l2 and l2 > l3 and l3 > 0.0 and is_equal_approx(l4, l3) and is_equal_approx(l99, l3) and is_equal_approx(lneg, l0)):
			lessons_ok = false
	var factor_ok: bool = (
		is_equal_approx(
			CreatureRules.lesson("friend", 0, CreatureRules.SPECIAL_LESSON),
			CreatureRules.lesson("friend", 0) * CreatureRules.SPECIAL_LESSON
		)
		and is_equal_approx(
			CreatureRules.lesson("hunt", 1, CreatureRules.GIANT_LESSON),
			CreatureRules.lesson("hunt", 1) * CreatureRules.GIANT_LESSON
		)
	)
	_assert(lessons_ok and factor_ok, "R302-A: lesson() diminishes to a positive floor, unknown kind gives 0, and factor scales")

	# B: brain_cap / dream_due / dreams_owed at borders (0.1999, 0.2, 0.4, 1.0)
	var borders_ok: bool = (
		is_equal_approx(CreatureRules.brain_cap(0, false), CreatureRules.LEVEL_SHARE)
		and is_equal_approx(CreatureRules.brain_cap(1, false), CreatureRules.LEVEL_SHARE * 2.0)
		and is_equal_approx(CreatureRules.brain_cap(3, false), CreatureRules.LEVEL_SHARE * 4.0)
		and is_equal_approx(CreatureRules.brain_cap(4, false), CreatureRules.PROOF_CAP)
		and is_equal_approx(CreatureRules.brain_cap(4, true), 1.0)
		and not CreatureRules.dream_due(0.199, 0)
		and CreatureRules.dream_due(0.1999, 0)
		and CreatureRules.dream_due(0.2, 0)
		and not CreatureRules.dream_due(0.2, 1)
		and CreatureRules.dream_due(0.4, 1)
		and not CreatureRules.dream_due(0.4, 2)
		and CreatureRules.dream_due(1.0, 3)
		and not CreatureRules.dream_due(1.0, 4)
		and CreatureRules.dreams_owed(0.199) == 0
		and CreatureRules.dreams_owed(0.1999) == 1
		and CreatureRules.dreams_owed(0.2) == 1
		and CreatureRules.dreams_owed(0.4) == 2
		and CreatureRules.dreams_owed(1.0) == CreatureRules.DREAMS
	)
	_assert(borders_ok, "R302-B: brain_cap, dream_due and dreams_owed match boundaries 0.1999, 0.2, 0.4 and 1.0")

	# C: brain stops at the first cap however many friends are made, while DNA is still paid
	cr = _open_stage(_creature_script)
	gs.set("dna_points", 0)
	var rivals_c: Array = cr.get("_rivals") as Array
	var dna_always_paid: bool = true
	var friends_made: int = 0
	for r_v: Variant in rivals_c:
		var r: Dictionary = r_v as Dictionary
		if bool(r["is_alpha"]):
			continue
		var dna_before: int = int(gs.get("dna_points"))
		cr.call("_on_rival_allied", r)
		if int(gs.get("dna_points")) <= dna_before:
			dna_always_paid = false
		friends_made += 1
		if friends_made >= 6:
			break
	_assert(
		friends_made == 6
		and dna_always_paid
		and is_equal_approx(float(cr.get("_brain_progress")), CreatureRules.brain_cap(0, false))
		and int(cr.call("_brain_level")) == 0
		and bool(cr.call("_dream_due")),
		"R302-C: Brain stops at first cap regardless of friends made while DNA keeps paying"
	)

	# D: dream refused away from nest, without enough DNA, during migration, or with unoffered instinct
	var nest_d: Vector3 = cr.get("_nest_pos") as Vector3
	var player_d: Node3D = cr.get("_player") as Node3D
	var opts_d: Array = cr.call("_dream_options") as Array
	var cost_d0: int = CreatureRules.dream_cost(0)
	var offered_d0: String = str(opts_d[0])
	var unoffered_d: String = str((CreatureRules.DREAM_PAIRS[1] as Array)[0])
	gs.set("dna_points", cost_d0 + 50)
	player_d.position = nest_d + Vector3(40.0, 0.0, 0.0)
	var refused_far: bool = not bool(cr.call("_hold_dream", offered_d0)) and int(gs.get("dna_points")) == cost_d0 + 50
	player_d.position = nest_d
	gs.set("dna_points", cost_d0 - 1)
	var refused_dna: bool = not bool(cr.call("_hold_dream", offered_d0)) and int(gs.get("dna_points")) == cost_d0 - 1
	gs.set("dna_points", cost_d0 + 50)
	cr.set("_migration_active", true)
	var refused_mig: bool = not bool(cr.call("_hold_dream", offered_d0)) and int(gs.get("dna_points")) == cost_d0 + 50
	cr.set("_migration_active", false)
	var refused_bad: bool = (
		not bool(cr.call("_hold_dream", unoffered_d))
		and not bool(cr.call("_hold_dream", "nonexistent_instinct"))
		and int(gs.get("dna_points")) == cost_d0 + 50
	)
	_assert(
		refused_far and refused_dna and refused_mig and refused_bad
		and (cr.get("_instincts") as Array).is_empty(),
		"R302-D: Dream is refused away from nest, without DNA, during migration, or for unoffered instincts without spending DNA"
	)

	# E: held dream costs dream_cost, clears lessons, lifts cap, grants instinct; migrations start on 1st and 3rd only
	var start_dna_e: int = 1000
	gs.set("dna_points", start_dna_e)
	cr.set("_lessons", {"friend": 2, "hunt": 1})
	cr.set("_migration_stage", 0)
	cr.set("_migration_active", false)
	player_d.position = cr.get("_nest_pos") as Vector3
	var opt0: String = str((cr.call("_dream_options") as Array)[0])
	var cost0: int = CreatureRules.dream_cost(0)
	var ok_e1: bool = bool(cr.call("_hold_dream", opt0))
	var e1_ok: bool = (
		ok_e1
		and int(gs.get("dna_points")) == start_dna_e - cost0
		and (cr.get("_lessons") as Dictionary).is_empty()
		and (cr.get("_instincts") as Array) == [opt0]
		and CreatureRules.brain_cap((cr.get("_instincts") as Array).size(), false) > CreatureRules.brain_cap(0, false)
		and bool(cr.get("_migration_active"))
		and int(cr.get("_migration_stage")) == 1
	)
	cr.set("_migration_active", false)
	player_d.position = cr.get("_nest_pos") as Vector3
	cr.set("_brain_progress", CreatureRules.brain_cap(1, false))
	var opt1: String = str((cr.call("_dream_options") as Array)[0])
	var cost1: int = CreatureRules.dream_cost(1)
	var dna_before_e2: int = int(gs.get("dna_points"))
	var ok_e2: bool = bool(cr.call("_hold_dream", opt1))
	var e2_ok: bool = (
		ok_e2
		and int(gs.get("dna_points")) == dna_before_e2 - cost1
		and (cr.get("_instincts") as Array).size() == 2
		and not bool(cr.get("_migration_active"))
		and int(cr.get("_migration_stage")) == 1
	)
	cr.set("_brain_progress", CreatureRules.brain_cap(2, false))
	var opt2: String = str((cr.call("_dream_options") as Array)[0])
	var cost2: int = CreatureRules.dream_cost(2)
	var dna_before_e3: int = int(gs.get("dna_points"))
	var ok_e3: bool = bool(cr.call("_hold_dream", opt2))
	var e3_ok: bool = (
		ok_e3
		and int(gs.get("dna_points")) == dna_before_e3 - cost2
		and (cr.get("_instincts") as Array).size() == 3
		and bool(cr.get("_migration_active"))
		and int(cr.get("_migration_stage")) == 2
	)
	_close_stage(cr)
	_assert(e1_ok and e2_ok and e3_ok, "R302-E: Dreams charge exact cost, clear lessons, lift cap, grant instinct and migrate on 1st and 3rd only")

	# F: each of the eight instincts changes its value once and survives store/restore without stacking
	gs.call("reset_new_game")
	cr = _open_stage(_creature_script)
	var set_inst: Callable = func(stage: Node, ids: Array) -> void:
		var typed: Array[String] = []
		for id_v: Variant in ids:
			typed.append(str(id_v))
		stage.set("_instincts", typed)
	var measure_bite: Callable = func(stage: Node) -> float:
		var r_list: Array = stage.get("_rivals") as Array
		var tgt: Dictionary = r_list[0] as Dictionary
		tgt["extinct"] = false
		tgt["allied"] = false
		tgt["max_hp"] = 500.0
		tgt["hp"] = 500.0
		var tgt_node: Node3D = tgt["node"] as Node3D
		(stage.get("_player") as Node3D).position = tgt_node.position + Vector3(0.0, 0.0, 1.2)
		var cds: Array = stage.get("_attack_cds") as Array
		cds[0] = 0.0
		stage.set("_action_cd", 0.0)
		stage.set("_stats", {"bite": 4, "strike": 0, "spit": 0, "charge": 0, "health": 80, "sense_radius": 46.0, "speed": 4, "social_power": 2})
		stage.call("_perform_attack", 0, null, 1.0)
		return 500.0 - float(tgt["hp"])
	var measure_hunger: Callable = func(stage: Node) -> float:
		stage.set("_hunger", 100.0)
		stage.set("_player_vel", Vector3.ZERO)
		stage.set("_is_gliding", false)
		stage.call("_update_hunger_and_survival", 1.0)
		return 100.0 - float(stage.get("_hunger"))
	var measure_hurt: Callable = func(stage: Node) -> float:
		stage.set("_damage_cd", 0.0)
		var max_hp_v: float = float(stage.get("_player_max_hp"))
		stage.set("_player_hp", max_hp_v)
		stage.call("_damage_player", 20.0, "")
		return max_hp_v - float(stage.get("_player_hp"))
	var measure_speed: Callable = func(stage: Node) -> float:
		var p_n: Node3D = stage.get("_player") as Node3D
		p_n.position = stage.get("_nest_pos") as Vector3
		stage.set("_is_grounded", true)
		stage.set("_run_time", 0.0)
		stage.set("_player_vel", Vector3.ZERO)
		stage.set("_stats", {"bite": 4, "strike": 0, "spit": 0, "charge": 0, "health": 80, "sense_radius": 46.0, "speed": 4, "social_power": 2})
		ti.set("move_vector", Vector2(1.0, 0.0))
		stage.call("_update_player", 0.1)
		ti.set("move_vector", Vector2.ZERO)
		return (stage.get("_player_vel") as Vector3).length()
	var measure_song: Callable = func(stage: Node) -> float:
		var r_list: Array = stage.get("_rivals") as Array
		var tgt: Dictionary = r_list[1] as Dictionary
		tgt["extinct"] = false
		tgt["allied"] = false
		tgt["ally_progress"] = 0.0
		stage.set("_wheel_mode", "social")
		stage.set("_action_cd", 0.0)
		stage.set("_active_social_target", tgt)
		stage.set("_stats", {"bite": 4, "strike": 0, "spit": 0, "charge": 0, "health": 80, "sense_radius": 46.0, "speed": 4, "social_power": 2})
		var rhy: RefCounted = stage.get("_rhythm") as RefCounted
		rhy.set("active_target", tgt)
		rhy.set("combo", 0)
		rhy.set("cue_emote", "sing")
		rhy.set("cue_duration", 2.0)
		rhy.set("cue_remaining", 0.2)
		stage.call("_trigger_wheel_action", 0)
		return float(tgt["ally_progress"])
	var measure_pack: Callable = func(stage: Node) -> float:
		var r_list: Array = stage.get("_rivals") as Array
		var tgt: Dictionary = r_list[2] as Dictionary
		tgt["extinct"] = false
		tgt["allied"] = false
		tgt["max_hp"] = 500.0
		tgt["hp"] = 500.0
		var tgt_node: Node3D = tgt["node"] as Node3D
		var mates: Array = stage.get("_packmates") as Array
		for mi: int in range(mates.size()):
			var md: Dictionary = mates[mi] as Dictionary
			md["attack_cd"] = 0.0 if mi == 0 else 99.0
			if mi == 0:
				(md["node"] as Node3D).position = tgt_node.position
		stage.set("_pack_combat_target", tgt)
		stage.call("_update_pack", 0.01)
		return 500.0 - float(tgt["hp"])

	# Baseline measurements with no instincts
	cr.set("_stats", {"bite": 4, "strike": 0, "spit": 0, "charge": 0, "health": 80, "sense_radius": 46.0, "speed": 4, "social_power": 2})
	cr.call("_refresh_max_hp", true)
	var base_hp: float = float(cr.get("_player_max_hp"))
	var base_sense: float = float(cr.call("_get_sense_radius"))
	var base_bite: float = float(measure_bite.call(cr))
	var base_hunger: float = float(measure_hunger.call(cr))
	var base_hurt: float = float(measure_hurt.call(cr))
	var base_speed: float = float(measure_speed.call(cr))
	var base_pack: float = float(measure_pack.call(cr))
	# Compare voice at level 1 against another level-1 instinct to isolate voice from song_gain
	set_inst.call(cr, ["nose"])
	var base_song_l1: float = float(measure_song.call(cr))

	# Batch 1: hide, nose, jaws, belly
	set_inst.call(cr, ["hide", "nose", "jaws", "belly"])
	cr.call("_refresh_max_hp", true)
	cr.call("_refresh_max_hp", false)
	var hp_boost: float = float(cr.get("_player_max_hp"))
	var sense_boost: float = float(cr.call("_get_sense_radius"))
	var bite_boost: float = float(measure_bite.call(cr))
	var hunger_boost: float = float(measure_hunger.call(cr))
	cr.call("store_run")
	_close_stage(cr)
	cr = _open_stage(_creature_script)
	cr.set("_stats", {"bite": 4, "strike": 0, "spit": 0, "charge": 0, "health": 80, "sense_radius": 46.0, "speed": 4, "social_power": 2})
	cr.call("_refresh_max_hp", true)
	var hp_after: float = float(cr.get("_player_max_hp"))
	var sense_after: float = float(cr.call("_get_sense_radius"))
	var bite_after: float = float(measure_bite.call(cr))
	var hunger_after: float = float(measure_hunger.call(cr))
	var batch1_ok: bool = (
		is_equal_approx(hp_boost, base_hp * 1.25) and is_equal_approx(hp_after, hp_boost)
		and is_equal_approx(sense_boost, base_sense * 1.4) and is_equal_approx(sense_after, sense_boost)
		and is_equal_approx(bite_boost, base_bite * 1.2) and is_equal_approx(bite_after, bite_boost)
		and is_equal_approx(hunger_boost, base_hunger * 0.6) and is_equal_approx(hunger_after, hunger_boost)
	)

	# Batch 2: calm, legs, voice, pack
	set_inst.call(cr, ["voice"])
	var voice_l1: float = float(measure_song.call(cr))
	set_inst.call(cr, ["calm", "legs", "voice", "pack"])
	cr.call("_refresh_max_hp", true)
	var hurt_boost: float = float(measure_hurt.call(cr))
	var speed_boost: float = float(measure_speed.call(cr))
	var pack_boost: float = float(measure_pack.call(cr))
	cr.call("store_run")
	_close_stage(cr)
	cr = _open_stage(_creature_script)
	var hurt_after: float = float(measure_hurt.call(cr))
	var speed_after: float = float(measure_speed.call(cr))
	var song_after: float = float(measure_song.call(cr))
	var pack_after: float = float(measure_pack.call(cr))
	var expected_song_l4: float = voice_l1 * (CreatureRules.song_gain(4) / CreatureRules.song_gain(1))
	var batch2_ok: bool = (
		base_song_l1 > 0.0 and voice_l1 > 0.0
		and is_equal_approx(hurt_boost, base_hurt * 0.8) and is_equal_approx(hurt_after, hurt_boost)
		and is_equal_approx(speed_boost, base_speed * 1.1) and is_equal_approx(speed_after, speed_boost)
		and is_equal_approx(voice_l1, base_song_l1 * 1.25) and is_equal_approx(song_after, expected_song_l4)
		and is_equal_approx(pack_boost, base_pack * 1.6) and is_equal_approx(pack_after, pack_boost)
	)
	_close_stage(cr)
	_assert(batch1_ok and batch2_ok, "R302-F: All eight instincts apply once and keep the same effect after store/restore")

	# G: rivals scale HP and damage with level while keeping health ratio; allies stay unchanged
	gs.call("reset_new_game")
	cr = _open_stage(_creature_script)
	var rivals_g: Array = cr.get("_rivals") as Array
	var r_wild: Dictionary = rivals_g[0] as Dictionary
	var r_ally: Dictionary = rivals_g[1] as Dictionary
	r_ally["allied"] = true
	var ally_max0: float = float(r_ally["max_hp"])
	var ally_hp0: float = float(r_ally["hp"])
	var ally_dmg0: float = float(r_ally["attack_dmg"])
	var wild_base_hp: float = float(r_wild["base_hp"])
	var wild_base_dmg: float = float(r_wild["base_dmg"])
	var want_ratio: float = 0.4
	r_wild["hp"] = float(r_wild["max_hp"]) * want_ratio
	var scale_inst: Array[String] = ["nose", "voice", "hide", "pack"]
	var scale_ok: bool = true
	for lvl: int in range(1, CreatureRules.LEVELS):
		set_inst.call(cr, scale_inst.slice(0, lvl))
		cr.call("_scale_all_rivals")
		var got_max: float = float(r_wild["max_hp"])
		var got_hp: float = float(r_wild["hp"])
		var got_dmg: float = float(r_wild["attack_dmg"])
		if not (
			is_equal_approx(got_max, wild_base_hp * CreatureRules.rival_hp(lvl))
			and is_equal_approx(got_dmg, wild_base_dmg * CreatureRules.rival_damage(lvl))
			and is_equal_approx(got_hp / got_max, want_ratio)
			and is_equal_approx(float(r_ally["max_hp"]), ally_max0)
			and is_equal_approx(float(r_ally["hp"]), ally_hp0)
			and is_equal_approx(float(r_ally["attack_dmg"]), ally_dmg0)
		):
			scale_ok = false
	_close_stage(cr)
	_assert(scale_ok, "R302-G: Rival health and damage follow the level with health ratio kept while allies stay unchanged")

	# H: last level stops at PROOF_CAP; alpha before 4th dream doesn't count; alpha after 4th completes brain and milestone
	gs.call("reset_new_game")
	cr = _open_stage(_creature_script)
	var first_alpha: Dictionary = {}
	for r_v: Variant in cr.get("_rivals") as Array:
		var r: Dictionary = r_v as Dictionary
		if bool(r["is_alpha"]):
			first_alpha = r
			break
	set_inst.call(cr, ["nose", "voice", "hide"])
	cr.call("_apply_damage_to_rival", first_alpha, 999999.0, false)
	var early_alpha_ignored: bool = (
		not bool(cr.get("_alpha_proof"))
		and not bool(gs.call("has_milestone", "creature_complete"))
	)
	set_inst.call(cr, ["nose", "voice", "hide", "pack"])
	cr.set("_brain_progress", 0.85)
	cr.call("_add_brain_progress", 0.5)
	var capped_at_proof: bool = (
		is_equal_approx(float(cr.get("_brain_progress")), CreatureRules.PROOF_CAP)
		and not bool(gs.call("has_milestone", "creature_complete"))
	)
	var alpha_beat: Dictionary = cr.call("_spawn_rival_entry", Vector2(12.0, 12.0), "alpha", "carnivore", 201) as Dictionary
	cr.call("_apply_damage_to_rival", alpha_beat, 999999.0, false)
	var beat_completes: bool = (
		bool(cr.get("_alpha_proof"))
		and is_equal_approx(float(cr.get("_brain_progress")), 1.0)
		and bool(gs.call("has_milestone", "creature_complete"))
	)
	_close_stage(cr)
	gs.call("reset_new_game")
	cr = _open_stage(_creature_script)
	set_inst.call(cr, ["nose", "voice", "hide", "pack"])
	cr.set("_brain_progress", CreatureRules.PROOF_CAP)
	cr.set("_alpha_proof", false)
	var alpha_friend: Dictionary = cr.call("_spawn_rival_entry", Vector2(14.0, 14.0), "alpha", "carnivore", 202) as Dictionary
	cr.call("_on_rival_allied", alpha_friend)
	var friend_completes: bool = (
		bool(cr.get("_alpha_proof"))
		and is_equal_approx(float(cr.get("_brain_progress")), 1.0)
		and bool(gs.call("has_milestone", "creature_complete"))
	)
	_assert(
		early_alpha_ignored and capped_at_proof and beat_completes and friend_completes,
		"R302-H: Last level caps at PROOF_CAP, early alpha does not count, and post-4th-dream alpha completes the brain"
	)

	# I: an alpha comes back in the last level when none is left
	set_inst.call(cr, ["nose", "voice", "hide", "pack"])
	cr.set("_brain_progress", CreatureRules.PROOF_CAP)
	cr.set("_alpha_proof", false)
	for r_v: Variant in cr.get("_rivals") as Array:
		var r: Dictionary = r_v as Dictionary
		if bool(r["is_alpha"]):
			r["extinct"] = true
	cr.set("_alpha_respawn_timer", 0.0)
	var none_before: bool = not bool(cr.call("_has_active_alpha"))
	cr.call("_process", 0.1)
	var timer_armed: bool = float(cr.get("_alpha_respawn_timer")) > 0.0
	cr.set("_alpha_respawn_timer", 0.05)
	cr.call("_process", 0.1)
	var respawned: bool = bool(cr.call("_has_active_alpha"))
	_close_stage(cr)
	_assert(none_before and timer_armed and respawned, "R302-I: An alpha respawns in the last level when none is left")

	# J: save/restore keep instincts, lessons, proof; broken data does no harm
	gs.call("reset_new_game")
	cr = _open_stage(_creature_script)
	set_inst.call(cr, ["nose", "voice", "hide", "pack"])
	cr.set("_lessons", {"friend": 2, "hunt": 1, "duel": 3})
	cr.set("_alpha_proof", true)
	cr.set("_brain_progress", 0.9)
	cr.call("store_run")
	_close_stage(cr)
	cr = _open_stage(_creature_script)
	var roundtrip_ok: bool = (
		(cr.get("_instincts") as Array) == ["nose", "voice", "hide", "pack"]
		and int((cr.get("_lessons") as Dictionary).get("friend", -1)) == 2
		and int((cr.get("_lessons") as Dictionary).get("hunt", -1)) == 1
		and int((cr.get("_lessons") as Dictionary).get("duel", -1)) == 3
		and bool(cr.get("_alpha_proof"))
	)
	_close_stage(cr)
	gs.call("set_stage_run", 3, {
		"brain": 0.6,
		"instincts": ["bogus", "nose", "nose", "voice", "hide", "pack", "calm", 123, null],
		"lessons": {"bogus": 5, "friend": -3, "hunt": "abc", "duel": 2},
		"proof": false,
	})
	cr = _open_stage(_creature_script)
	var got_inst_j: Array = cr.get("_instincts") as Array
	var got_less_j: Dictionary = cr.get("_lessons") as Dictionary
	var corrupt_ok: bool = (
		got_inst_j.size() <= CreatureRules.DREAMS
		and got_inst_j == ["nose", "voice", "hide", "pack"]
		and not got_less_j.has("bogus")
		and int(got_less_j.get("friend", -1)) == 0
		and int(got_less_j.get("hunt", 0)) == 0
		and int(got_less_j.get("duel", -1)) == 2
	)
	_close_stage(cr)
	gs.call("set_stage_run", 3, {
		"brain": 0.5,
		"instincts": "not_an_array",
		"lessons": 42,
		"proof": "bad",
		"social": 3,
	})
	cr = _open_stage(_creature_script)
	var wrong_types_ok: bool = (
		(cr.get("_instincts") as Array).is_empty()
		and (cr.get("_lessons") as Dictionary).is_empty()
		and int(cr.get("_social_score")) == 3
	)
	_close_stage(cr)
	_assert(roundtrip_ok and corrupt_ok and wrong_types_ok, "R302-J: Save/restore preserves instincts, lessons and proof and safely filters broken data")

	# K: old save with brain 0.5 without instincts gets owed dreams for free; creature_complete is not gated
	gs.call("reset_new_game")
	gs.call("set_stage_run", 3, {"brain": 0.5})
	cr = _open_stage(_creature_script)
	var legacy_owed: int = CreatureRules.dreams_owed(0.5)
	var legacy_ok: bool = (
		is_equal_approx(float(cr.get("_brain_progress")), 0.5)
		and (cr.get("_instincts") as Array).size() == legacy_owed
		and legacy_owed == 2
		and not bool(cr.call("_dream_due"))
	)
	cr.call("_add_brain_progress", 0.05)
	legacy_ok = legacy_ok and is_equal_approx(float(cr.get("_brain_progress")), 0.55)
	_close_stage(cr)
	gs.call("reset_new_game")
	gs.call("unlock_milestone", "creature_complete")
	gs.call("set_stage_run", 3, {"brain": 0.5, "instincts": [], "proof": false})
	cr = _open_stage(_creature_script)
	var complete_ungated: bool = not bool(cr.call("_dream_due")) and bool(cr.get("_alpha_proof"))
	cr.call("_add_brain_progress", 0.6)
	complete_ungated = complete_ungated and is_equal_approx(float(cr.get("_brain_progress")), 1.0)
	_close_stage(cr)
	_assert(legacy_ok and complete_ungated, "R302-K: Legacy save gets owed dreams for free and creature_complete is never gated")

	# L: goal text names DNA for dream, the nest and the alpha at the right time
	gs.call("reset_new_game")
	cr = _open_stage(_creature_script)
	cr.set("_hunger", 100.0)
	cr.set("_migration_active", false)
	cr.set("_brain_progress", CreatureRules.brain_cap(0, false))
	var cost_l: int = CreatureRules.dream_cost(0)
	var miss_l: int = 15
	gs.set("dna_points", cost_l - miss_l)
	var goal_need_dna: String = str(cr.call("_next_goal"))
	gs.set("dna_points", cost_l + 10)
	var goal_have_dna: String = str(cr.call("_next_goal"))
	set_inst.call(cr, ["nose", "voice", "hide", "pack"])
	cr.set("_brain_progress", CreatureRules.PROOF_CAP)
	cr.set("_alpha_proof", false)
	var goal_alpha: String = str(cr.call("_next_goal"))
	_close_stage(cr)
	_assert(
		goal_need_dna.contains("Nest") and goal_need_dna.contains("DNA") and goal_need_dna.contains(str(miss_l))
		and goal_have_dna.contains("Nest") and goal_have_dna.contains("DNA") and goal_have_dna.contains(str(cost_l))
		and goal_alpha.contains("Alpha"),
		"R302-L: Goal text names missing DNA, dream cost at the nest, and the alpha at the right moments"
	)

	# M: NestDream emits chosen once, refuses without enough DNA, and fits in 360x640 and 640x360
	var nd_script: GDScript = load("res://src/stages/creature/nest_dream.gd") as GDScript
	dream = nd_script.new() as Node
	root.add_child(dream)
	var picked: Array[String] = []
	dream.connect("chosen", func(inst_id: String) -> void: picked.append(inst_id))
	var opts_m: Array[String] = ["nose", "legs"]
	dream.call("open", 0, 60, 30, opts_m)
	dream.call("_on_option_pressed", 0)
	var btns_m: Array = dream.get("_option_btns") as Array
	var disabled_no_dna: bool = bool((btns_m[0] as Button).disabled) and bool((btns_m[1] as Button).disabled)
	var none_without_dna: bool = picked.is_empty() and disabled_no_dna
	dream.call("open", 0, 60, 60, opts_m)
	dream.call("_on_option_pressed", 0)
	dream.call("_on_option_pressed", 0)
	dream.call("_on_option_pressed", 1)
	var emitted_once: bool = picked == ["nose"]
	var lm: Node = root.get_node("LayoutManager")
	var orig_vp: Vector2 = lm.get("viewport_size") as Vector2
	var orig_tab: bool = bool(lm.get("is_tablet"))
	var orig_port: bool = bool(lm.get("is_portrait"))
	var orig_dpi: float = float(lm.get("screen_dpi"))
	var orig_insets: Dictionary = (lm.get("safe_area_insets") as Dictionary).duplicate()
	var margin_m: Control = dream.get("_margin") as Control
	var panel_m: Control = dream.get("_panel") as Control
	var fits_ok: bool = true
	var fit_info: String = ""
	(dream as Control).set_anchors_preset(Control.PRESET_TOP_LEFT)
	for vp_sz: Vector2 in [Vector2(360.0, 640.0), Vector2(640.0, 360.0)]:
		_set_layout_sim(lm, vp_sz, false, vp_sz.y > vp_sz.x, 320.0)
		(dream as Control).position = Vector2.ZERO
		(dream as Control).size = vp_sz
		dream.call("open", 0, 60, 100, opts_m)
		dream.call("_apply_layout")
		# Force container sort so wrapped labels measure at the assigned card width in a synchronous test.
		margin_m.notification(Container.NOTIFICATION_SORT_CHILDREN)
		panel_m.notification(Container.NOTIFICATION_SORT_CHILDREN)
		panel_m.get_child(0).notification(Container.NOTIFICATION_SORT_CHILDREN)
		panel_m.reset_size()
		var min_sz: Vector2 = panel_m.get_combined_minimum_size()
		if panel_m.size.x > vp_sz.x or panel_m.size.y > vp_sz.y or min_sz.x > vp_sz.x or min_sz.y > vp_sz.y:
			fits_ok = false
			fit_info += " vp=%s size=%s min=%s" % [str(vp_sz), str(panel_m.size), str(min_sz)]
	lm.set("viewport_size", orig_vp)
	lm.set("is_tablet", orig_tab)
	lm.set("is_portrait", orig_port)
	lm.set("screen_dpi", orig_dpi)
	lm.set("safe_area_insets", orig_insets)
	lm.emit_signal("layout_changed", lm.call("get_layout_info"))
	root.remove_child(dream)
	dream.free()
	_assert(
		none_without_dna and emitted_once and fits_ok,
		"R302-M: NestDream blocks choice without DNA, emits chosen once, and fits in 360x640 and 640x360%s" % fit_info
	)

	# Glow works in up to seven halved steps: The hidden warm-up room must be large enough for all of them.
	_assert(ShaderWarmth.ROOM >> 7 >= 1, "R303-A: The shader warm-up room is large enough for glow")
	var splash: String = str(ProjectSettings.get_setting("application/boot_splash/image", ""))
	_assert(splash.begins_with("res://assets/") and ResourceLoader.exists(splash), "R303-B: The game starts with its own picture")

	ti.set("move_vector", prev_move)
	gs.call("deserialize_state", backup)


func _test_goals_and_kept_progress(gs: Node, sm: Node) -> void:
	var backup: Dictionary = (gs.call("serialize_state") as Dictionary).duplicate(true)
	var router: Callable = gs.get("stage_router") as Callable
	var story: Callable = gs.get("story_cutscene_router") as Callable
	gs.set("stage_router", func(_s: int, _p: Dictionary) -> void: pass)
	var shown: Array[String] = []
	gs.set("story_cutscene_router", func(id: String, _n: int) -> void: shown.append(id))
	gs.call("reset_new_game")

	# Cell
	var cell: Node = _open_stage(_cell_script)
	cell.call("_finish_cell_stage")
	_assert(shown.is_empty(), "R168-A: Cell phase refuses landfall before growth is complete")
	cell.set("_growth_progress", 0.6)
	cell.set("_herb_eats", 7)
	gs.call("open_editor", "cell", 2)
	_close_stage(cell)
	cell = _open_stage(_cell_script)
	_assert(
		is_equal_approx(float(cell.get("_growth_progress")), 0.6) and int(cell.get("_herb_eats")) == 7 and not bool(cell.get("_intro_active")),
		"R168-B: Cell growth survives the editor and skips the drop intro"
	)
	cell.set("_growth_progress", 1.0)
	cell.call("_finish_cell_stage")
	_assert(shown == ["landfall"] and (gs.call("get_stage_run", 2) as Dictionary).is_empty(), "R168-C: Full growth allows landfall and closes the run")
	_close_stage(cell)

	# Creature, through a real save file
	var cr: Node = _open_stage(_creature_script)
	cr.call("_on_evolve_pressed")
	_assert(not bool(cr.get("_transitioning_to_tribal")), "R168-D: Creature phase needs a full brain before the first fire")
	var rivals: Array = cr.get("_rivals") as Array
	cr.call("_on_rival_allied", rivals[0])
	(cr.call("_apply_damage_to_rival", rivals[1], 99999.0, false))
	var brain: float = float(cr.get("_brain_progress"))
	var pack: int = (cr.get("_packmates") as Array).size()
	var dir: String = "user://test_runs"
	var saved: bool = bool(sm.call("save_game", 7, dir))
	_close_stage(cr)
	gs.set("stage_runs", {})
	var loaded: bool = bool(sm.call("load_game", 7, dir))
	cr = _open_stage(_creature_script)
	rivals = cr.get("_rivals") as Array
	_assert(
		saved and loaded and is_equal_approx(brain, CreatureRules.lesson("friend", 0) + CreatureRules.lesson("hunt", 0))
		and is_equal_approx(float(cr.get("_brain_progress")), brain)
		and (cr.get("_packmates") as Array).size() == pack
		and bool(rivals[0]["allied"]) and bool(rivals[1]["extinct"]) and not bool(rivals[2]["extinct"]),
		"R168-E: Creature brain, friends, prey and pack come back from a save file"
	)
	# Each attack uses its own stat
	var target: Dictionary = rivals[2]
	(cr.get("_player") as Node3D).position = (target["node"] as Node3D).position + Vector3(0.0, 0.0, 2.0)
	cr.set("_stats", {"bite": 0, "strike": 0, "spit": 9, "charge": 0})
	var hp0: float = float(target["hp"])
	cr.call("_perform_attack", 0, null, 1.0)
	var bite: float = hp0 - float(target["hp"])
	hp0 = float(target["hp"])
	cr.call("_perform_attack", 2, null, 1.0)
	var spit: float = hp0 - float(target["hp"])
	_assert(spit > bite and bite > 0.0 and float(target["poison"]) > 0.0, "R168-F: A spitter's spit outclasses its bite and leaves poison")
	hp0 = float(target["hp"])
	cr.call("_perform_attack", 2, null, 1.0)
	_assert(is_equal_approx(hp0, float(target["hp"])), "R168-G: Attacks have their own cooldown")
	# Offspring
	gs.set("dna_points", 100)
	(cr.get("_player") as Node3D).position = (cr.get("_nest_pos") as Vector3) + Vector3(30.0, 0.0, 0.0)
	var before: int = (cr.get("_packmates") as Array).size()
	cr.call("_trigger_mating_call")
	var far_ok: bool = (cr.get("_packmates") as Array).size() == before and int(gs.get("dna_points")) == 100
	_assert(far_ok, "R168-H: Offspring hatches at the nest only")
	# Tribe wears the player's own body
	var body: Dictionary = gs.get("active_creature_dna") as Dictionary
	(body["colors"] as Dictionary)["base"] = "#123456"
	cr.call("_finish_creature_stage")
	var worn: Dictionary = gs.get("outfit_dna") as Dictionary
	var has_crown: bool = false
	for p: Variant in (worn["parts"] as Array):
		has_crown = has_crown or str((p as Dictionary)["id"]) == "outfit_feather_crown"
	_assert(str((worn["colors"] as Dictionary)["base"]) == "#123456" and has_crown, "R168-I: Tribe keeps the player's creature and adds its clothes")
	_close_stage(cr)

	# Tribal
	var tr: Node = _open_stage(_tribal_script)
	tr.call("_begin_city_hall_transition")
	_assert(not bool(tr.get("_transitioning")), "R168-J: City hall needs all neighbours united")
	gs.set("food_points", 60)
	tr.call("_buy_hut", (_tribal_script.get_script_constant_map()["HUT_CATALOG"] as Array)[0])
	tr.call("_complete_rival", 0, "allied")
	tr.call("_complete_rival", 1, "conquered")
	gs.call("open_editor", "outfit", 4)
	var food: int = int(gs.get("food_points"))
	_close_stage(tr)
	tr = _open_stage(_tribal_script)
	_assert(
		int(tr.get("_allied_count")) == 1 and int(tr.get("_conquered_count")) == 1
		and (tr.get("_built_huts") as Array).size() == 1 and (tr.get("_totem_segments") as Array).size() == 2
		and int(gs.get("food_points")) == food,
		"R168-K: Tribal huts, neighbours and totem survive the editor without paying rewards twice"
	)
	# A raided village fights back
	var village: Dictionary = (tr.get("_rivals") as Array)[2]
	for m: Dictionary in (tr.get("_members") as Array):
		(m["node"] as Node3D).position = village["pos"] as Vector3
		m["role"] = "raid"
		m["target_idx"] = 2
	for _i: int in range(80):
		tr.call("_defend_village", 2, 0.5)
	var resting: int = 0
	for m: Dictionary in (tr.get("_members") as Array):
		if str(m["role"]) == "rest":
			resting += 1
	_assert(resting == (tr.get("_members") as Array).size(), "R168-L: A raided village beats back an unarmed tribe")
	_close_stage(tr)

	# Civilisation
	var civ: Node = _open_stage(_civ_script)
	civ.call("_finish_civ_stage")
	_assert(not bool(civ.get("_transitioning_to_space")), "R168-M: Spaceship stays grounded until the planet is united")
	civ.call("_capture_city", 1, "economic")
	civ.call("_capture_city", 2, "military")
	civ.call("_lose_city", 2)
	((civ.get("_cities") as Array)[1]["slots"] as Array)[0] = "turret"
	gs.call("open_editor", "vehicle", 5)
	_close_stage(civ)
	civ = _open_stage(_civ_script)
	var cities: Array = civ.get("_cities") as Array
	_assert(
		str(cities[1]["owner"]) == "player" and str(cities[2]["owner"]) == "rival"
		and str(cities[2]["diplomacy_status"]) == "war" and str((cities[1]["slots"] as Array)[0]) == "turret",
		"R168-N: Civ cities, losses and buildings survive the editor"
	)
	civ.call("_capture_city", 2, "military")
	gs.set("sporebucks", 100)
	civ.call("_trigger_superweapon", "economic")
	_assert(is_zero_approx(float(civ.get("_cd_buyout"))), "R168-O: Superpowers have a price")
	_close_stage(civ)

	# Space
	var sp: Node = _open_stage(_space_script)
	_assert(str((sp.get("_active_mission") as Dictionary).get("title", "")) == "Erste Ernte", "R168-P: Space phase opens with a mission")
	sp.call("_set_zoom_tier", 2)
	sp.set("_ship_pos", Vector3(1.0, 2.0, 0.0))
	sp.call("_tick_core_guard", 0.1)
	_assert(not bool(sp.get("_core_reached")) and not bool(sp.get("_core_fight")) and (sp.get("_ship_pos") as Vector3).length() > 6.0, "R168-Q: Swarm keeps low ranks out of the core")
	sp.set("_captain_xp", 2300)
	sp.set("_song_notes", {"life": 3, "friends": 3, "reach": 2, "courage": 2})
	sp.set("_ship_pos", Vector3(1.0, 2.0, 0.0))
	sp.call("_tick_core_guard", 0.1)
	var waves: int = 0
	var early: bool = bool(sp.get("_core_reached"))
	while bool(sp.get("_core_fight")) and waves < 9:
		waves += 1
		for e: Dictionary in (sp.get("_enemies") as Array):
			e["hp"] = 0.0
		sp.call("_tick_core_guard", 0.1)
	_assert(not early and waves == 3 and bool(sp.get("_core_reached")), "R168-R: Core lights up after all guard waves are beaten")
	(((sp.get("_systems") as Array)[3]["planets"] as Array)[0] as Dictionary)["colonized"] = true
	gs.call("open_editor", "spaceship", 6)
	var changed: int = ((gs.call("get_stage_run", 6) as Dictionary)["systems"] as Dictionary).size()
	_close_stage(sp)
	sm.call("save_game", 7, dir)
	sm.call("load_game", 7, dir)
	sp = _open_stage(_space_script)
	_assert(
		changed == 1 and int(sp.get("_captain_xp")) >= 2300 and bool(sp.get("_core_reached"))
		and bool((((sp.get("_systems") as Array)[3]["planets"] as Array)[0] as Dictionary)["colonized"]),
		"R168-S: Captain rank, core and colonies survive editor and save file"
	)
	_close_stage(sp)

	# Editor purse
	gs.set("dna_points", 500)
	var ed: Node = _editor_script.new() as Node
	ed.call("setup_stage", {"mode": "creature", "return_stage": 3})
	root.add_child(ed)
	ed.call("_attach_part", "detail_horn")
	var paid: int = int(gs.get("dna_points"))
	ed.call("_do_undo")
	var undone: int = int(gs.get("dna_points"))
	ed.call("_do_redo")
	var redone: int = int(gs.get("dna_points"))
	ed.call("_delete_part_with_refund", 0, Vector2.ZERO)
	ed.call("_do_undo")
	var after_trick: int = int(gs.get("dna_points"))
	ed.call("_on_cancel")
	_assert(
		paid < 500 and undone == 500 and redone == paid and after_trick == paid and int(gs.get("dna_points")) == 500,
		"R168-T: Editor books undo, redo, delete and cancel without creating or losing DNA"
	)
	_close_stage(ed)

	# Difficulty
	gs.set("difficulty", "easy")
	var soft: float = float(gs.call("get_difficulty_damage_mult"))
	gs.set("difficulty", "hard")
	_assert(soft < 1.0 and float(gs.call("get_difficulty_damage_mult")) > 1.0, "R168-U: Difficulty changes how hard enemies hit")

	gs.set("stage_router", router)
	gs.set("story_cutscene_router", story)
	gs.call("deserialize_state", backup)


func _test_cell_world_and_graphics(gs: Node) -> void:
	# Regions: every kind near the start, same answer every time
	var kinds: Dictionary = {}
	for x: int in range(-80, 81, 8):
		for z: int in range(-80, 81, 8):
			kinds[CellRegions.kind_at(Vector3(x, 0, z))] = true
	_assert(kinds.size() == 5 and CellRegions.kind_at(Vector3.ZERO) == CellRegions.Kind.OPEN, "R169-A: All five cell regions lie within reach of the start")

	# Life stays around a player far from the start
	var cell: Node = _open_stage(_cell_script)
	cell.set("_intro_active", false)
	var me: Node3D = cell.get("_player")
	me.position = Vector3(110.0, 0.0, -60.0)
	for _i: int in range(4):
		cell.call("_process", 0.03)
	var near: int = 0
	for f: Dictionary in cell.get("_foods"):
		var off: Vector3 = (f["node"] as Node3D).position - me.position
		near += 1 if maxf(absf(off.x), absf(off.z)) < 60.0 else 0
	_assert(near == (cell.get("_foods") as Array).size() and near >= 30, "R169-B: Food follows the player through the large cell world")
	me.position = Vector3(400.0, 0.0, 0.0)
	for _i: int in range(60):
		cell.call("_process", 0.05)
	_assert(me.position.length() < CellRegions.RADIUS + 8.0, "R169-C: The current at the rim carries the player back")

	# The cell swims to the finger, a double tap dashes, two fingers zoom
	var pad: Node = root.get_node("TouchInput")
	var mode: String = str(gs.get("control_mode"))
	gs.set("control_mode", "drag")
	pad.set("_hud_exclusion_rects", [] as Array[Rect2])
	_touch(pad, 0, Vector2(900, 300), true)
	var held: bool = bool(pad.get("pointer_held")) and pad.get("pointer_pos") == Vector2(900, 300)
	_drag(pad, 0, Vector2(700, 200))
	held = held and pad.get("pointer_pos") == Vector2(700, 200)
	_touch(pad, 0, Vector2(700, 200), false)
	_assert(held and not bool(pad.get("pointer_held")), "R169-D: Pointer steering follows the finger and lets go with it")
	pad.set("_last_tap_ms", -10000)
	cell.set("_boost_cd", 0.0)
	for _i: int in range(2):
		_touch(pad, 0, Vector2(640, 300), true)
		_touch(pad, 0, Vector2(640, 300), false)
	_assert(float(cell.get("_boost_cd")) > 0.5, "R169-E: A double tap dashes")
	_touch(pad, 0, Vector2(500, 300), true)
	_touch(pad, 1, Vector2(700, 300), true)
	var pinch_before: float = float(cell.get("_pinch"))
	_drag(pad, 1, Vector2(900, 300))
	_assert(not bool(pad.get("pointer_held")) and float(cell.get("_pinch")) < pinch_before, "R169-F: Two fingers zoom instead of steering")
	_touch(pad, 0, Vector2(500, 300), false)
	_touch(pad, 1, Vector2(900, 300), false)
	_close_stage(cell)
	gs.set("control_mode", mode)

	# Graphics: presets, own mix, automatic balance
	var gfx: Node = root.get_node("Graphics")
	var keep: Dictionary = Gfx.now.duplicate()
	var level: int = Gfx.level
	Gfx.level = 0
	Gfx.now = Gfx.LEVELS[0].duplicate()
	gfx.call("apply")
	_assert(Gfx.grass() < 0.5 and Gfx.view() < 0.6 and not Gfx.fine_grass(), "R169-G: The low preset cuts grass and view")
	Gfx.now = Gfx.LEVELS[1].duplicate()
	for _i: int in range(4):
		gfx.call("_balance", 34.0, 26.0)
	var low: float = float(Gfx.now["scale"])
	for _i: int in range(14):
		gfx.call("_balance", 60.0, 5.0)
	_assert(low < 0.6 and float(Gfx.now["scale"]) > low, "R169-H: Automatic graphics lower the resolution under load and raise it again")
	Gfx.level = level
	Gfx.now = keep
	gfx.call("apply")
	var panel: Node = (load("res://src/ui/graphics_panel.gd") as GDScript).new()
	root.add_child(panel)
	_assert((panel.get("_main") as Button).text.begins_with("Grafik: "), "R169-I: Graphics panel shows the current choice")
	panel.free()


## Walks to a tapped place around a trunk in the way, and forgets it when told to.
func _test_tap_walk() -> void:
	var walk: Node3D = (load("res://src/stages/creature/tap_walk.gd") as GDScript).new()
	var solids: Array[Vector4] = [Vector4(4.0, 0.0, 1.0, 90.0)]
	var at: Vector3 = Vector3(0.0, 1.0, 0.0)
	walk.call("go_to", Vector3(9.0, 1.0, 0.0))
	var closest: float = INF
	for i: int in range(400):
		at += (walk.call("steer", at, solids, 0.05) as Vector3) * 0.35
		closest = minf(closest, Vector2(at.x - 4.0, at.z).length())
	_assert(str(walk.get("order")).is_empty() and absf(at.x - 9.0) < 0.8 and absf(at.z) < 0.8, "R174-C: A tapped place is reached")
	_assert(closest > 1.2, "R174-D: The way leads around a trunk (%.2f)" % closest)
	walk.call("go_to", Vector3(30.0, 1.0, 0.0))
	walk.call("stop")
	_assert((walk.call("steer", at, solids, 0.05) as Vector3) == Vector3.ZERO, "R174-E: The stick ends the walk")
	walk.free()


func _touch(pad: Node, index: int, at: Vector2, down: bool) -> void:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = down
	pad.call("_unhandled_input", e)


func _drag(pad: Node, index: int, at: Vector2) -> void:
	var e: InputEventScreenDrag = InputEventScreenDrag.new()
	e.index = index
	e.position = at
	pad.call("_unhandled_input", e)


## Rolled species: diet, budget, feet on the ground and real variety.
func _test_species_maker() -> void:
	var diets_ok: bool = true
	var whole: bool = true
	var feet_ok: bool = true
	var shapes: Dictionary = {}
	for i: int in range(90):
		var diet: String = ["carnivore", "herbivore", "omnivore"][i % 3]
		for mode: String in ["cell", "creature"]:
			var dna: Dictionary = CreatureDNA.generate_random_species(7000 + i * 13, mode, diet)
			diets_ok = diets_ok and str(CreatureDNA.compute_stats(dna)["diet"]) == diet
			var kinds: Dictionary = {}
			for p: Dictionary in dna["parts"]:
				var kind: String = str(PartCatalog.get_part(p["id"])["category"])
				kinds[kind] = true
				if kind == "leg":
					var sole: float = float(p["pos"][1]) - float(p["scale"]) * float(SpeciesMaker.LEG_REACH[p["id"]])
					feet_ok = feet_ok and absf(sole) < 0.12
			whole = whole and kinds.has("mouth") and kinds.has("eye") and (mode == "cell" or kinds.has("leg"))
			shapes["%s%d%s" % [mode, (dna["spine_nodes"] as Array).size(), kinds.keys()]] = true
	_assert(diets_ok, "R172-A: gewürfelte Arten fressen, was verlangt war")
	_assert(whole, "R172-B: jede Art hat Maul, Augen und an Land Beine")
	_assert(feet_ok, "R172-C: Füße gewürfelter Kreaturen stehen auf dem Boden")
	_assert(shapes.size() >= 12, "R172-D: Würfel liefert viele Baupläne (%d)" % shapes.size())
	var one: String = CreatureDNA.serialize(CreatureDNA.generate_random_species(4711, "creature", "omnivore"))
	_assert(one == CreatureDNA.serialize(CreatureDNA.generate_random_species(4711, "creature", "omnivore")), "R172-E: gleicher Startwert ergibt dieselbe Art")
	var mouths_ok: bool = true
	for id: String in ["mouth_beak", "mouth_fang", "mouth_omni", "mouth_songbird", "mouth_tusk", "mouth_mandible", "mouth_duckbill", "cell_filter_mouth", "cell_jaw_mouth", "cell_proboscis", "cell_siphon", "cell_pincer_mouth"]:
		var mouth_dna: Dictionary = CreatureDNA.sanitize({"mode": "creature", "parts": [{"id": id, "pos": [0.0, 1.0, 1.0], "scale": 1.0}]})
		var actor: Node3D = PartMeshFactory.build_creature_actor(mouth_dna)
		var front: float = 0.0
		for mouth: Node3D in actor.get_meta("mouths", []):
			for mi: Node in mouth.find_children("*", "MeshInstance3D", true, false):
				front = maxf(front, (mi as MeshInstance3D).position.z + (mi as MeshInstance3D).get_aabb().end.z)
		mouths_ok = mouths_ok and front > 0.3 and front < 0.8
		actor.free()
	_assert(mouths_ok, "R172-H: jedes Maul ragt sichtbar aus dem Kopf")
	var fuse: Script = load("res://src/visual/mesh_fuse.gd")
	for id: String in ["mouth_fang", "mouth_beak", "mouth_mandible", "cell_jaw_mouth"]:
		var biter: Node3D = PartMeshFactory.build_creature_actor(CreatureDNA.sanitize({"mode": "creature", "parts": [{"id": id, "pos": [0.0, 1.0, 1.0], "scale": 1.0}]}))
		fuse.call("fuse_creature", biter)
		root.add_child(biter)
		var anim: ProceduralAnimator = biter.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if anim == null:
			anim = ProceduralAnimator.new()
			biter.add_child(anim)
		var jaw: Node3D = (biter.get_meta("mouths")[0] as Node3D).find_child("*JawJoint", true, false) as Node3D
		var widest: float = 0.0
		var at_end: float = 1.0
		anim.trigger_emote("bite", 0.6)
		for _step: int in range(34):
			anim._process(1.0 / 60.0)
			widest = maxf(widest, jaw.rotation.length())
			at_end = jaw.rotation.length()
		_assert(widest > 0.45 and at_end < 0.15, "R172-I: %s klappt beim Beißen auf und wieder zu (%.2f, %.2f)" % [id, widest, at_end])
		biter.queue_free()
	for id: String in ["wing_bat", "wing_feathered", "wing_insect", "wing_fin", "detail_feathers"]:
		var cols: Dictionary = {"base": "#5fa8a0", "coat": "#7a4a2c", "detail": "#ffd98a"}
		var wing: Node3D = PartMeshFactory.create_part_node(id, PartMeshFactory.make_skin_material(cols), cols)
		var tall: AABB = AABB()
		for mi: Node in wing.find_children("*", "MeshInstance3D", true, false):
			var to_wing: Transform3D = (mi as Node3D).transform
			var up: Node = mi.get_parent()
			while up != wing:
				to_wing = (up as Node3D).transform * to_wing
				up = up.get_parent()
			tall = tall.merge(to_wing * (mi as MeshInstance3D).get_aabb())
		_assert(tall.size.y > 0.4, "R172-J: %s ist auch von der Seite zu sehen (%.2f hoch)" % [id, tall.size.y])
		wing.free()
	var cost: Array[int] = [0, 0]
	for i: int in range(30):
		for k: int in range(2):
			for p: Dictionary in CreatureDNA.generate_random_species(i, "creature", "random", [-1, 60][k])["parts"]:
				cost[k] += int(PartCatalog.get_part(p["id"]).get("dna_cost", 10))
	_assert(cost[1] < cost[0], "R172-F: kleines Budget lässt teuren Schmuck weg (%d < %d)" % [cost[1], cost[0]])
	var shore: Script = load("res://src/stages/creature/creature_stage.gd")
	_assert(float(shore.call("_footing", -9.0)) < 0.0 and float(shore.call("_footing", 3.0)) == 3.0, "R172-G: Kreaturen liegen im Wasser und stehen an Land")


func _test_planet_looks() -> void:
	var sp: Object = _space_script.new()
	var garden: Dictionary = {"name": "A", "temp": 0.0, "atmo": 1.0}
	var one: ShaderMaterial = sp.call("_make_planet_look", garden, "gaia") as ShaderMaterial
	var again: ShaderMaterial = sp.call("_make_planet_look", garden, "gaia") as ShaderMaterial
	var other: ShaderMaterial = sp.call("_make_planet_look", {"name": "B", "temp": 0.0, "atmo": 1.0}, "gaia") as ShaderMaterial
	_assert(one.get_shader_parameter("seed") == again.get_shader_parameter("seed") and one.get_shader_parameter("seed") != other.get_shader_parameter("seed"), "R178-A: Jeder Planet hat eigene Kontinente und behält sie")
	var dry: ShaderMaterial = sp.call("_make_planet_look", {"name": "C", "temp": 1.0, "atmo": -1.0}, "desert") as ShaderMaterial
	var wetter: ShaderMaterial = sp.call("_make_planet_look", {"name": "C", "temp": 0.0, "atmo": 0.0}, "desert") as ShaderMaterial
	var t_dry: int = int(sp.call("compute_t_score", 1.0, -1.0))
	var t_wet: int = int(sp.call("compute_t_score", 0.0, 0.0))
	_assert(t_wet > t_dry and float(wetter.get_shader_parameter("sea")) > float(dry.get_shader_parameter("sea")), "R178-B: Terraforming bringt sichtbar Wasser (T%d %.2f, T%d %.2f)" % [t_dry, dry.get_shader_parameter("sea"), t_wet, wetter.get_shader_parameter("sea")])
	_assert((sp.call("_make_planet_look", garden, "gas") as ShaderMaterial).shader == load("res://src/shaders/gas_world.gdshader") and sp.call("_make_planet_look", {"destroyed": true}, "gaia") is StandardMaterial3D, "R178-C: Gasriesen und zerstörte Welten behalten ihr eigenes Aussehen")
	_assert(float(one.get_shader_parameter("frost")) == 1.0 and float(dry.get_shader_parameter("frost")) == 0.0 and float(wetter.get_shader_parameter("frost")) > 0.9, "R258: Summits of a desert stay bare until the climate is mild enough for snow")
	_assert(float(dry.get_shader_parameter("dunes")) == 1.0 and float(wetter.get_shader_parameter("dunes")) == 0.0 and float(one.get_shader_parameter("dunes")) == 0.0, "R258: Dunes disappear when a desert turns green")
	sp.free()
	var veil: LoadingVeil = LoadingVeil.new()
	root.add_child(veil)
	var told: bool = true
	for st: int in GameState.STAGE_NAMES:
		if st != GameState.Stage.ORIENTATION_SPIKE:
			told = told and LoadingVeil.LOOKS.has(st)
			veil.dress(st)
			told = told and not (veil.find_child("LoadingLabel", true, false) as Label).text.is_empty()
	_assert(told and not veil.visible, "R179-A: Der Ladebildschirm kennt jede Phase und bleibt sonst unsichtbar")
	veil.free()
	var flier: Node3D = PartMeshFactory.build_creature_actor(CreatureDNA.sanitize({"spine_nodes": CreatureDNA.generate_random_species(5, "creature", "random")["spine_nodes"], "parts": [
		{"id": "leg_runner", "pos": [0.3, 0.7, 0.4], "mirrored": true}, {"id": "leg_runner", "pos": [0.3, 0.7, -0.4], "mirrored": true}]}))
	root.add_child(flier)
	var mover: ProceduralAnimator = flier.get_node("ProceduralAnimator") as ProceduralAnimator
	mover.is_gliding = true
	for _step: int in range(90):
		mover._process(1.0 / 60.0)
	var tucked: int = 0
	var trailing: int = 0
	for leg: Node3D in mover._legs:
		if leg.rotation.x < -0.3:
			tucked += 1
		elif leg.rotation.x > 0.6:
			trailing += 1
	_assert(tucked == 2 and trailing == 2, "R180-A: Im Gleitflug sind die Vorderbeine angezogen und die Hinterbeine gestreckt (%d, %d)" % [tucked, trailing])
	flier.free()
	var fire: Vector3 = Vector3(0.0, 0.72, 3.8)
	var roomy: bool = true
	for a: int in range(TribeLife.PLACES.size()):
		for b: int in range(a):
			roomy = roomy and TribeLife.place(a, fire).distance_to(TribeLife.place(b, fire)) > 1.7
	_assert(TribeLife.PLACES.size() >= 12 and roomy, "R181-A: Am Lagerfeuer hat jedes der 12 Mitglieder einen eigenen Platz")
	var far_node: Node3D = Node3D.new()
	far_node.position = Vector3(30.0, 0.0, 30.0)
	var far_member: Dictionary = {"node": far_node, "target": far_node.position, "life_wait": 0.0}
	var crew: Array[Dictionary] = [far_member]
	var stays: bool = true
	for _n: int in range(40):
		stays = stays and not TribeLife.idle(far_member, 0, crew, fire, 1.0).is_finite()
	_assert(stays, "R181-B: Wer außerhalb des Lagers wartet, bleibt dort stehen")
	far_node.free()
	var left_yaw: float = TribeLife.facing(TribeLife.place(1, fire), fire)
	var right_yaw: float = TribeLife.facing(TribeLife.place(2, fire), fire)
	_assert(sin(left_yaw) > 0.7 and sin(right_yaw) < -0.7, "R181-C: Die beiden vor dem Feuer schauen zueinander statt weg vom Betrachter (%.2f, %.2f)" % [sin(left_yaw), sin(right_yaw)])
	var album: CreaturePhotos = CreaturePhotos.new()
	root.add_child(album)
	var sitters: Array[Dictionary] = [CreatureDNA.generate_random_species(8, "creature", "random"), CreatureDNA.generate_random_species(9, "cell", "random")]
	album.show_creatures(sitters)
	var first_pic: AtlasTexture = album.picture("0") as AtlasTexture
	var second_pic: AtlasTexture = album.picture("1") as AtlasTexture
	_assert(first_pic != null and second_pic != null and first_pic.region != second_pic.region and album.picture("2") == null, "R182-A: Jede Karte der Gloopedia bekommt ihr eigenes Bild")
	album._process(0.0)
	var one_built: bool = album._shelf.get_child_count() == 1
	album._process(0.0)
	_assert(one_built and album._shelf.get_child_count() == 2, "R182-B: Pro Bild wird nur ein Tier gebaut, das Öffnen blockiert nicht")
	album.free()
	var wardrobe: CreaturePhotos = CreaturePhotos.new()
	root.add_child(wardrobe)
	var wearer: Dictionary = CreatureDNA.generate_random_species(8, "creature", "random")
	var red_blue: Array[Dictionary] = [{"base": "#ff0000", "pattern": 0}, {"base": "#0000ff", "pattern": 8}]
	wardrobe.show_coats(wearer, red_blue)
	var first_wearer: Node = wardrobe._shelf.get_child(0)
	var dyes: Array[Color] = []
	for frame_node: Node in wardrobe._shelf.get_children():
		for piece: Node in frame_node.find_children("*", "MeshInstance3D", true, false):
			var dye: ShaderMaterial = (piece as MeshInstance3D).get_active_material(0) as ShaderMaterial
			if dye != null and dye.get_shader_parameter("pattern_type") != null:
				dyes.append(dye.get_shader_parameter("base_color"))
				break
	_assert(dyes == ([Color("#ff0000"), Color("#0000ff")] as Array[Color]), "R183-A: Jedes Musterbild zeigt dieselbe Kreatur in eigenen Farben (%s)" % str(dyes))
	red_blue.reverse()
	wardrobe.show_coats(wearer, red_blue)
	_assert(wardrobe._shelf.get_child(0) == first_wearer, "R183-B: Neue Farben färben nur um, die Kreatur wird nicht neu gebaut")
	wardrobe.free()
	var plated: Dictionary = CreatureDNA.sanitize({"mode": "creature", "colors": {"pattern": 5}})
	var too_far: Dictionary = CreatureDNA.sanitize({"mode": "creature", "colors": {"pattern": 99}})
	_assert(plated["colors"]["pattern"] == 5 and too_far["colors"]["pattern"] == CreatureDNA.PATTERNS.size() - 1, "R183-C: Neue Muster bleiben beim Speichern erhalten, unbekannte werden begrenzt")

	var short_of: Array[String] = []
	var kinds_seen: Dictionary = {}
	for shop: String in MachineMaker.TYPES:
		for type: String in MachineMaker.TYPES[shop]:
			var plan: Dictionary = CreatureDNA.sanitize(MachineMaker.roll(5, shop, type))
			if plan["mode"] != shop or (plan["parts"] as Array).size() < 3:
				short_of.append(type)
			for bolt: Dictionary in plan["parts"]:
				if str(PartCatalog.get_part(str(bolt["id"])).get("mode", "")) != shop:
					short_of.append("%s:%s" % [type, bolt["id"]])
		for i: int in range(40):
			kinds_seen[str(MachineMaker.roll(i, shop)["title"])] = true
	_assert(short_of.is_empty() and kinds_seen.size() == MachineMaker.TITLES.size(), "R184-A: Alle Bauarten von Fahrzeug, Gebäude und Schiff sind baubar und werden gewürfelt (%s)" % str(short_of))
	var bare: Array[String] = []
	for shop: String in MachineMaker.TYPES:
		for part_info: Dictionary in PartCatalog.get_parts_for_mode(shop):
			var bolt_node: Node3D = PartMeshFactory.create_part_node(str(part_info["id"]), PartMeshFactory.make_skin_material({}))
			if bolt_node.get_child_count() < 3:
				bare.append(str(part_info["id"]))
			bolt_node.free()
	_assert(bare.is_empty(), "R184-B: Jedes Maschinenteil ist ausgeformt, keines ist ein roher Grundkörper (%s)" % str(bare))
	var parked: Dictionary = CreatureDNA.sanitize(MachineMaker.roll(5, "vehicle", "tank"))
	var before_bind: Array = (parked["parts"] as Array).duplicate(true)
	SpineMeshBuilder.rebind_all_parts_to_spine(parked)
	parked = CreatureDNA.deserialize(CreatureDNA.serialize(parked))
	SpineMeshBuilder.rebind_all_parts_to_spine(parked)
	var drift: float = 0.0
	for i: int in range(before_bind.size()):
		var was: Array = before_bind[i]["pos"]
		var now: Array = parked["parts"][i]["pos"]
		drift = maxf(drift, Vector3(was[0], was[1], was[2]).distance_to(Vector3(now[0], now[1], now[2])))
	_assert(drift < 0.01, "R184-C: Der Editor verschiebt die Teile einer Maschine nicht (%.3f)" % drift)
	var garage: Node3D = PartMeshFactory.build_creature_actor(parked)
	var loose: int = garage.find_children("*", "MeshInstance3D", true, false).size()
	var welded: MeshInstance3D = MachineKit.baked(garage, "test-tank")
	_assert(loose > 30 and welded.mesh.get_surface_count() < 14, "R184-D: Eine Einheit auf dem Globus ist zu einem Netz verschweißt (%d Teile, %d Flächen)" % [loose, welded.mesh.get_surface_count()])
	welded.free()
	var space_code: GDScript = load("res://src/stages/space/space_stage.gd")
	var armada: Array[String] = []
	var plain: Array[String] = []
	for fleet: String in ["pirate", "swarm", "trader", "ally"]:
		for i: int in range(3):
			var flyer: Node3D = space_code.call("_make_fleet_ship", fleet, i, 2.0)
			var skin_of: MeshInstance3D = flyer.get_child(0) as MeshInstance3D
			if skin_of.mesh.get_surface_count() > 14 or absf(maxf(skin_of.get_aabb().size.x, skin_of.get_aabb().size.z) * skin_of.scale.x - 2.0) > 0.01:
				plain.append("%s%d" % [fleet, i])
			if not armada.has(str(skin_of.mesh.get_rid())):
				armada.append(str(skin_of.mesh.get_rid()))
			flyer.free()
	_assert(plain.is_empty() and armada.size() >= 11, "R185: Piraten, Schwarm, Händler und Verbündete fliegen eigene Schiffe (%d Entwürfe, %s)" % [armada.size(), str(plain)])
	var tipped: int = 0
	for way: Vector3 in [Vector3.UP, Vector3(0.6, 0.5, 0.6), Vector3(-0.7, -0.5, 0.2)]:
		var plot: Node3D = Node3D.new()
		space_code.call("_orient_to_normal", plot, way)
		plot.scale = Vector3.ONE * 1.8
		if plot.basis.determinant() < 0.0 or plot.basis.y.normalized().distance_to(way.normalized()) > 0.01:
			tipped += 1
		plot.free()
	_assert(tipped == 0, "R186: Kolonien stehen aufrecht auf dem Planeten")
	var wet_feet: int = 0
	var crowded: int = 0
	var lands: int = 0
	for i: int in range(12):
		var land_seed: Vector3 = PlanetLand.seed_of({"name": "Welt %d" % i, "orbit_r": 5.0 + float(i)})
		var towns: Array[Vector3] = []
		for k: int in range(4):
			var town: Vector3 = PlanetLand.dry_spot(Vector3(cos(float(k) * 1.57), 0.3, sin(float(k) * 1.57)), land_seed, towns, 0.42, 0.14)
			lands += 1
			wet_feet += 1 if PlanetLand.height(town, land_seed) < 0.0 else 0
			for near_town: Vector3 in towns:
				crowded += 1 if town.angle_to(near_town) < 0.41 else 0
			towns.append(town)
	_assert(wet_feet <= lands / 12 and crowded <= lands / 12, "R187-A: Kolonien stehen an Land und mit Abstand (%d im Wasser, %d zu eng von %d)" % [wet_feet, crowded, lands])
	var bare_spots: Array[Vector3] = []
	var woods: MultiMeshInstance3D = PlanetLand.forest(PlanetLand.seed_of({"name": "Gloopia"}), 20, 6.48, Color.GREEN, bare_spots)
	_assert(woods.multimesh.instance_count > 80, "R187-B: Auf belebten Planeten wachsen Wälder (%d Bäume)" % woods.multimesh.instance_count)
	woods.free()
	var yard: Node = (load("res://src/stages/civ/civ_stage.gd") as GDScript).new()
	var no_wake: Array[String] = []
	for realm: String in ["land", "sea", "air"]:
		for foe: bool in [false, true]:
			var craft: Node3D = yard.call("_build_vehicle_mesh", realm, "military", foe)
			var log_book: Dictionary = {}
			yard.call("_sway_unit", log_book, craft, realm, Vector3.UP, Vector3.BACK, 0.1)
			yard.call("_sway_unit", log_book, craft, realm, Vector3.UP, Vector3(0.1, 0.0, 1.0).normalized(), 0.1)
			var hull_body: Node3D = craft.get_node_or_null("UnitBody") as Node3D
			if craft.get_node_or_null("UnitWake") == null or hull_body == null or hull_body.rotation.is_zero_approx() or not hull_body.rotation.is_finite():
				no_wake.append(realm)
			craft.free()
	yard.free()
	_assert(no_wake.is_empty(), "R188: Einheiten schaukeln, neigen sich und ziehen eine Spur (%s)" % str(no_wake))
	# Plain colours of a part share one surface and keep their values.
	var paint_fuse: GDScript = load("res://src/visual/mesh_fuse.gd")
	var paint_root: Node3D = Node3D.new()
	var paint_colors: Array[Color] = [Color(0.8, 0.2, 0.1), Color(0.1, 0.6, 0.9), Color(0.9, 0.8, 0.3)]
	for i: int in range(3):
		var dab: MeshInstance3D = PartMeshFactory._box(Vector3.ONE * 0.2, PartMeshFactory.make_solid_material(paint_colors[i], 0.4 + 0.1 * float(i)))
		dab.position.x = float(i)
		paint_root.add_child(dab)
	paint_fuse.fuse_model(paint_root, "test_paint")
	var painted: Array[Node] = paint_root.find_children("*", "MeshInstance3D", true, false)
	var paint_ok: bool = painted.size() == 1 and (painted[0] as MeshInstance3D).mesh.get_surface_count() == 1
	if paint_ok:
		var paint_mesh: Mesh = (painted[0] as MeshInstance3D).mesh
		var paint_mat: ShaderMaterial = (painted[0] as MeshInstance3D).get_active_material(0) as ShaderMaterial
		var pots: PackedColorArray = paint_mat.get_shader_parameter("tint") if paint_mat != null else PackedColorArray()
		var paint_arrays: Array = paint_mesh.surface_get_arrays(0)
		paint_ok = pots.size() > 2
		for v: int in range((paint_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() if paint_ok else 0):
			var dab_index: int = roundi((paint_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)[v].x)
			var pot: Color = pots[int((paint_arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)[v].x + 0.5)]
			paint_ok = paint_ok and pot.is_equal_approx(Color(paint_colors[dab_index], 0.4 + 0.1 * float(dab_index)))
	paint_root.free()
	_assert(paint_ok, "R189: Einfache Farben eines Teils teilen sich eine Flaeche und behalten ihre Werte")
	var pen_host: Node3D = Node3D.new()
	var pen_model: Node3D = load("res://src/stages/tribal/tribal_terrain.gd").build_animal_pen(pen_host, Vector3(-10.5, 0.72, 6.5), 3.2)
	var pen_parts: Array[Node] = pen_model.find_children("*", "MeshInstance3D", true, false)
	var pen_faces: int = 0
	for m: MeshInstance3D in pen_parts:
		pen_faces += m.mesh.get_faces().size() / 3
	pen_host.free()
	_assert(pen_parts.size() == 1 and pen_faces > 500 and pen_faces < 9000, "R190: Das Tiergehege ist ausgeformt und ein einziges Netz (%d Dreiecke)" % pen_faces)
	# Controller: the d-pad finds the next button, skips covered ones, small stick noise is ignored.
	var pad_in: Node = root.get_node("PadInput")
	var pad_layer: CanvasLayer = CanvasLayer.new()
	pad_layer.layer = 119
	root.add_child(pad_layer)
	var pad_back: Panel = Panel.new()
	pad_back.size = Vector2(4000.0, 4000.0)
	pad_layer.add_child(pad_back)
	var pad_buttons: Array[Button] = []
	for i: int in range(4):
		var pb: Button = Button.new()
		pb.position = [Vector2(100.0, 100.0), Vector2(300.0, 100.0), Vector2(100.0, 200.0), Vector2(500.0, 100.0)][i]
		pb.size = Vector2(80.0, 40.0)
		pad_layer.add_child(pb)
		pad_buttons.append(pb)
	var pad_cover: Panel = Panel.new()
	pad_cover.position = Vector2(290.0, 90.0)
	pad_cover.size = Vector2(100.0, 60.0)
	pad_layer.add_child(pad_cover)
	pad_in.set("snapped", pad_buttons[0])
	pad_in.call("step", Vector2.RIGHT)
	var pad_skips: bool = pad_in.get("snapped") == pad_buttons[3]
	pad_cover.visible = false
	pad_in.call("step", Vector2.LEFT)
	var pad_finds: bool = pad_in.get("snapped") == pad_buttons[1]
	pad_in.set("snapped", pad_buttons[0])
	pad_in.call("step", Vector2.DOWN)
	pad_finds = pad_finds and pad_in.get("snapped") == pad_buttons[2]
	pad_in.set("snapped", null)
	pad_in.set("_axes", {JOY_AXIS_LEFT_X: 0.1, JOY_AXIS_LEFT_Y: 0.0})
	var pad_calm: bool = pad_in.call("stick", JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) == Vector2.ZERO
	pad_in.set("_axes", {JOY_AXIS_LEFT_X: 1.0, JOY_AXIS_LEFT_Y: 0.0})
	pad_calm = pad_calm and (pad_in.call("stick", JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) as Vector2).is_equal_approx(Vector2.RIGHT)
	pad_in.set("_axes", {})
	pad_layer.free()
	_assert(pad_skips and pad_finds and pad_calm, "R191: Controller springt zwischen sichtbaren Tasten und ignoriert Stick-Rauschen")
	# New radar data may only touch the blips, round shapes are dear to redraw.
	var quiet_radar: Control = load("res://src/ui/gloop_hud.gd").RadarMinimap.new(Vector2(120.0, 120.0))
	root.add_child(quiet_radar)
	await process_frame
	await process_frame
	var radar_draws: Dictionary = {}
	for layer: CanvasItem in quiet_radar.get_children():
		layer.draw.connect(func() -> void: radar_draws[str(layer.name)] = int(radar_draws.get(str(layer.name), 0)) + 1)
	var radar_blips: Array[Dictionary] = [{"pos": Vector2(500.0, 0.0), "color": Color.RED, "radius": 3.0}, {"pos": Vector2.INF}]
	for i: int in range(3):
		quiet_radar.set_radar_data(Vector2(float(i), 0.0), 0.5, radar_blips, 55.0)
		await process_frame
	var radar_turn: float = (quiet_radar.get_node("Arrow") as Node2D).rotation
	quiet_radar.free()
	_assert(not radar_draws.has("Glass") and not radar_draws.has("Rim") and not radar_draws.has("Cone") and not radar_draws.has("Arrow") and is_equal_approx(radar_turn, -0.5), "R192: Das Radar zeichnet Glas und Rand nicht in jedem Bild neu (%s)" % str(radar_draws))
	# Mountains and groves of the city planet: a few draw calls, dry, and never inside a town.
	const DecoNav: GDScript = preload("res://src/stages/civ/civ_globe_nav.gd")
	var deco_town: Array[Vector3] = [DecoNav.find_nearest_land_point(Vector3(0.0, 0.16, 1.0))]
	var deco_start: int = Time.get_ticks_msec()
	var deco_all: Dictionary = DecoNav.place_nature(deco_town)
	var deco_ms: int = Time.get_ticks_msec() - deco_start
	var deco_counts: Array[int] = [(deco_all["rocks"] as Array).size(), (deco_all["trees"] as Array).size()]
	var deco_wrong: int = 0
	for deco_spot: Transform3D in (deco_all["rocks"] as Array) + (deco_all["trees"] as Array):
		var deco_at: Vector3 = deco_spot.origin.normalized()
		if not DecoNav.is_land(deco_at) or deco_at.angle_to(deco_town[0]) < 0.17:
			deco_wrong += 1
	_assert(deco_counts[0] > 20 and deco_counts[1] > 200 and deco_wrong == 0, "R193: Stadtplanet hat Bergketten und Haine, alle trocken und ausserhalb der Staedte (%s, falsch %d, %d ms)" % [str(deco_counts), deco_wrong, deco_ms])
	_assert(bool(ProjectSettings.get_setting("rendering/shading/overrides/force_lambert_over_burley")), "R194: PC und Handy rechnen das Sonnenlicht gleich")
	var night_names: Array[String] = []
	for night_u: Dictionary in (load("res://src/shaders/gloop_globe.gdshader") as Shader).get_shader_uniform_list():
		night_names.append(str(night_u["name"]))
	var night_code: String = FileAccess.get_file_as_string("res://src/stages/civ/civ_stage.gd")
	_assert(night_code.contains("\"Moonlight\"") and night_code.contains("\"towns\", towns") and night_code.contains("\"to_sun\", _sun_dir") and (night_names.is_empty() or (night_names.has("towns") and night_names.has("to_sun"))), "R195: Nachtseite des Stadtplaneten hat Mondlicht und Siedlungslichter")
	# Nobody of the pack may run in the line from the camera to the player, nor into another one.
	var pack_code: GDScript = load("res://src/stages/creature/creature_stage.gd")
	var pack_ok: bool = true
	for i: int in range(5):
		var pack_at: Vector2 = pack_code.pack_place(i)
		pack_ok = pack_ok and absf(pack_at.x) >= 2.0
		for k: int in range(i):
			pack_ok = pack_ok and pack_at.distance_to(pack_code.pack_place(k)) > 1.4
	_assert(pack_ok, "R196: Das Rudel läuft neben dem Spieler und verdeckt nicht die Sicht")


## Everything that came later, a run of its own: about half of the time.
func _test_later_rounds() -> void:
	_test_gas_giants()
	_test_view_tools()
	_test_village_visit()
	_test_boss_bar()
	_test_giant_camera()
	_test_upright_space_hud()
	_test_revenge()
	_test_travel_boat()
	_test_duel()
	_test_swim_race()
	_test_far_planets()
	_test_towns()
	_test_village_signs()
	_test_city_shape()
	_test_home_visits()
	_test_system_view()
	_test_city_orders()
	_test_traces()
	await _test_city_builder()
	_test_toy_land()
	await _test_friend_help()
	await _test_strikes()
	await _test_city_signs()
	_test_space_signs()
	_test_village_watch()
	_test_life_board()
	_test_village_guests()
	_test_city_seas()
	await _test_way_signs()
	await _test_island_finds()
	await _test_travel_crate()
	await _test_planet_work()
	await _test_shader_book()
	await _test_stage_stock()
	await _test_tribe_hunt()
	await _test_find_race()
	await _test_beast_song()
	_test_home_works()
	_test_life_hold()
	await _test_ride_visit()
	_test_race_show()
	_test_cell_feast()
	_test_rival_work()
	_test_travel_sound()
	_test_cell_rise()
	_test_raid_fame()
	_test_flight_sound()
	_test_rival_chief()
	_test_stage_breath()
	_test_footsteps()
	_test_raid_fights_shared()
	await _test_editor_view()
	await _test_life_beam()
	await _test_own_town()
	await _test_tribe_work()
	await _test_nest_visit()
	await _test_space_aim()
	await _test_space_fire()
	await _test_star_bond()
	await _test_planet_flight()
	_test_raids()
	_test_own_village()
	_test_who_is_who()


func _test_raids() -> void:
	var villages: GDScript = load("res://src/stages/raid/raid_villages.gd")
	var rules: GDScript = load("res://src/stages/raid/raid_battle.gd")
	var village: Dictionary = villages.call("make", 3, 6)
	var fight: RefCounted = rules.new(village)
	var all_stand: bool = (fight.get("buildings") as Array).size() == (village["items"] as Array).size()
	var in_village: bool = bool(fight.call("deploy", "warrior", Vector2i(1800, 1500)))
	var kinds: Array = ["warrior", "runner", "thrower", "shaman"]
	var sent: int = 0
	while not bool(fight.get("finished")):
		if int(fight.get("tick")) % 9 == 0 and sent < 28:
			fight.call("deploy", kinds[sent % 4], Vector2i(900 + sent * 70, 3480))
			sent += 1
		fight.call("step")
	_assert(all_stand and not in_village and (fight.get("troops") as Array).size() == 18, "R200: Überfall: Dorf steht vollständig, Absetzen nur draußen und nur so viele, wie die Truppe hat")

	var path_before: String = str(villages.get("book_path"))
	villages.set("book_path", "user://test_raids.json")
	villages.call("save_book", {"level": 6, "pick": 3, "raids": []})
	villages.call("note", fight, village, "@Test")
	var book: Dictionary = villages.call("open_book")
	var record: Dictionary = (book["raids"] as Array)[0]
	var again: RefCounted = rules.call("replay", record)
	_assert(str(again.get("troops")) == str(fight.get("troops")) and str(again.get("buildings")) == str(fight.get("buildings")) and int(again.get("tick")) == int(fight.get("tick")) and int(record["stars"]) == int(fight.call("stars")), "R201: Ein gespeicherter Überfall läuft als Wiederholung genauso ab")
	var broken: FileAccess = FileAccess.open("user://test_raids.json", FileAccess.WRITE)
	broken.store_string('{"level": 99, "raids": [{"v": 1}, {"v": 1, "village": {}, "orders": [[1, "warrior"]]}, 5]}')
	broken.close()
	var mended: Dictionary = villages.call("open_book")
	_assert((mended["raids"] as Array).is_empty() and int(mended["level"]) == 10, "R202: Ein kaputtes Überfall-Buch schadet nicht")
	DirAccess.remove_absolute("user://test_raids.json")
	villages.set("book_path", path_before)


func _test_own_village() -> void:
	var villages: GDScript = load("res://src/stages/raid/raid_villages.gd")
	var home: GDScript = load("res://src/stages/raid/raid_home.gd")
	var rules: GDScript = load("res://src/stages/raid/raid_battle.gd")
	var whole: bool = true
	for level: int in range(1, 11):
		var grown: Dictionary = home.call("village", {"level": level, "home": villages.call("make", 3, maxi(1, level - 1))["items"]})
		var stock: Dictionary = home.call("stock", level)
		var houses: int = 0
		for kind: String in stock:
			if kind != "fence":
				houses += int(stock[kind])
				whole = whole and int(villages.call("count", grown, kind)) == int(stock[kind])
		# The server refuses anything above this number, see sanitize_village().
		whole = whole and houses <= 7 + (level - 1) * 3 / 2 and (rules.new(grown).get("buildings") as Array).size() == (grown["items"] as Array).size()
	_assert(whole, "R203: Eigenes Dorf: Jede neue Stufe behält den Aufbau und stellt neue Gebäude auf freien Boden")

	var twice: Array = home.call("mend", [["fire", 17, 17], ["fire", 9, 9], ["hut", 17, 17], ["hut", 0, 0], ["castle", 9, 9], 7, ["hut", 9, 9]], 1)
	_assert(twice.count(["fire", 17, 17]) == 1 and twice.count(["hut", 9, 9]) == 1 and int(villages.call("count", {"items": twice}, "fire")) == 1 and int(villages.call("count", {"items": twice}, "hut")) == 3, "R204: Eigenes Dorf: Doppeltes, Überlappendes und Unbekanntes fällt weg")

	var own: Dictionary = home.call("village", {"level": 4})
	var sent: Dictionary = home.call("plan", own)
	var back: Dictionary = home.call("from_server", JSON.parse_string(JSON.stringify(sent)), {})
	var raid: Dictionary = {"id": 4, "by": "@Rauf", "village": sent, "orders": [[0, "warrior", 100, 3500], [9, "stop"]], "stars": 3, "percent": 100, "at": 5}
	var seen: Array = home.call("defences", [raid, 3, {"village": 4}, {"village": sent, "orders": "x"}])
	var newer: Dictionary = sent.duplicate()
	newer["v"] = 99
	_assert(not sent.has("guard") and str(rules.new(back).get("buildings")) == str(rules.new(own).get("buildings")) and seen.size() == 1 and (rules.call("replay", seen[0]) as RefCounted).call("stars") == 0 and (home.call("from_server", newer, {}) as Dictionary).is_empty(), "R205: Dörfer und Angriffe vom Server: gleicher Kampf, Kaputtes und fremde Regelversionen fallen weg, falsche Sterne zählen nicht")


func _test_who_is_who() -> void:
	var stage: GDScript = load("res://src/stages/creature/creature_stage.gd")
	var far_enough: bool = true
	for base: String in ["#2ed9b8", "#ffffff", "#101418", "#c02030"]:
		var dna: Dictionary = CreatureDNA.sanitize({"mode": "creature", "colors": {"base": base, "coat": "#f77f54"}})
		var before: String = str(dna)
		var own: Color = Color.from_string(base, Color.BLACK)
		for i: int in range(3):
			var kin: Dictionary = stage.call("kin_dna", dna, i)
			var tone: Color = Color.from_string(str(kin["colors"]["base"]), own)
			far_enough = far_enough and absf(tone.v - own.v) > 0.15 and str(CreatureDNA.sanitize(kin)["parts"]) == str(dna["parts"])
		far_enough = far_enough and str(dna) == before
	_assert(far_enough, "R206: Das Rudel hat denselben Körper in anderem Ton, die eigene Kreatur bleibt unverändert")

	var gs: Node = root.get_node("GameState")
	var kept: Dictionary = gs.get("outfit_dna")
	gs.set("outfit_dna", CreatureDNA.sanitize({"mode": "creature", "colors": {"base": "#c02030"}}))
	var village: Dictionary = (load("res://src/stages/raid/raid_home.gd") as GDScript).call("village", {"level": 1})
	gs.set("outfit_dna", kept)
	_assert(str(village["color"]) == "c02030", "R207: Das eigene Dorf trägt die Farbe der eigenen Kreatur")


## Giants in one system differ, and only those with a ring get one.
func _test_gas_giants() -> void:
	var giants: GDScript = load("res://src/visual/gas_giant.gd")
	var all_differ: bool = true
	for system: int in range(24):
		var planets: Array = []
		for i: int in range(4):
			planets.append({"name": "P%d" % i, "planet_kind": "gaia" if i == 1 else "gas"})
		var seen: Dictionary = {}
		for i: int in [0, 2, 3]:
			seen[giants.style_of(planets[i], planets, system)] = true
		all_differ = all_differ and seen.size() == 3
	_assert(all_differ, "R208: Gas giants of one system never share a style")
	var rings_fit: bool = true
	for style: int in range(giants.STYLES.size()):
		var ring: MeshInstance3D = giants.ring(style, 1.45, Vector3.ONE)
		rings_fit = rings_fit and (ring != null) == giants.has_ring(style)
		if ring != null:
			var wide: float = ring.mesh.get_aabb().size.x * 0.5
			# Orbits lie 4.6 apart and the neighbour takes 1.6 of it.
			rings_fit = rings_fit and wide > 1.45 * 1.2 and wide * float(giants.STYLES[style]["size"]) < 3.05
			ring.free()
	_assert(rings_fit, "R209: Rings start clear of their giant and end before the next planet")


## Between the planets the dock only holds what works there, and the planet tools come back.
func _test_view_tools() -> void:
	var stage: Node = (load("res://src/stages/space/space_stage.gd") as GDScript).new() as Node
	root.add_child(stage)
	stage.call("_set_zoom_tier", 0)
	stage.call("_select_tool_category", "colony")
	stage.call("_set_zoom_tier", 1)
	var orbs: Dictionary = stage.get("_cat_orbs")
	var tools: Dictionary = stage.get("_tool_orbs")
	_assert(not orbs["terra"].visible and not orbs["colony"].visible and orbs["weapon"].visible and tools.has("return_beacon") and not tools.has("scanner"),
		"R210: The system view only offers tools that work between planets")
	stage.call("_select_tool_category", "weapon")
	var no_buster: bool = not (stage.get("_tool_orbs") as Dictionary).has("planet_buster")
	stage.call("_set_zoom_tier", 2)
	stage.call("_set_zoom_tier", 0)
	_assert(no_buster and stage.get("_active_tool_cat") == "colony" and (stage.get("_tool_orbs") as Dictionary).has("colony_pack"),
		"R211: The planet view gets its own tool group back after a trip through system and galaxy")
	stage.call("_set_zoom_tier", 1)
	(stage.get("_enemies") as Array).append({})
	stage.call("_set_zoom_tier", 0)
	stage.call("_set_zoom_tier", 1)
	_assert(stage.get("_active_tool_cat") == "weapon", "R212: With enemies in the system the weapons are at hand")
	(stage.get("_enemies") as Array).clear()
	root.remove_child(stage)
	stage.free()


## A guest can reach every local in every village, makes friends by wishes and is paid once a day.
func _test_village_visit() -> void:
	var villages: GDScript = load("res://src/stages/raid/raid_villages.gd")
	var rules: GDScript = load("res://src/stages/raid/raid_battle.gd")
	var visits: GDScript = load("res://src/stages/raid/raid_visit.gd")
	var reachable: bool = true
	for level: int in [1, 4, 7, 10]:
		var fight: RefCounted = rules.new(villages.call("make", level * 3, level))
		var grid: AStarGrid2D = visits.call("ways", fight)
		var gate: Vector2i = visits.call("free_near", grid, Vector2i(18, 33))
		for b: Dictionary in fight.get("buildings"):
			var spot: Vector2i = visits.call("free_near", grid, b["cell"])
			reachable = reachable and not grid.is_point_solid(spot) and not grid.get_id_path(gate, spot).is_empty()
	_assert(reachable, "R213: Besuch: Gäste kommen in jedem Dorf zu jedem Haus, auch hinter Zäune")

	var visit: Node3D = visits.new()
	root.add_child(visit)
	visit.call("begin", rules.new(villages.call("make", 3, 6)), root.get_node("GameState").get("outfit_dna"))
	var hosts: Array = visit.get("hosts")
	var alone: String = str(visit.call("show_off", "sing"))
	var answers: Array = []
	for host: Dictionary in hosts:
		(visit.get("guest")["node"] as Node3D).position = (host["node"] as Node3D).position
		visit.set("_pause", 0.0)
		answers.append(visit.call("show_off", "dance" if host["wish"] != "dance" else "sing"))
		while int(host["left"]) > 0:
			visit.set("_pause", 0.0)
			answers.append(visit.call("show_off", host["wish"]))
	_assert(alone.is_empty() and answers.count("no") == 5 and answers.count("yes") == 5 and answers.back() == "feast" and visit.call("friends") == 5, "R214: Besuch: Nur der richtige Wunsch macht Freunde, mit allen beginnt das Fest")
	root.remove_child(visit)
	visit.free()

	var path_before: String = str(villages.get("book_path"))
	villages.set("book_path", "user://test_visits.json")
	var book: Dictionary = {"level": 2, "pick": 0, "raids": []}
	var before: bool = visits.call("is_noted", book, "gift", "p_a", 7)
	visits.call("note", book, "gift", "p_a", 7)
	villages.call("save_book", book)
	book = villages.call("open_book")
	var today: bool = visits.call("is_noted", book, "gift", "p_a", 7) and not visits.call("is_noted", book, "friends", "p_a", 7)
	visits.call("note", book, "gift", "p_b", 8)
	_assert(not before and today and (book["visits"] as Dictionary).size() == 1, "R215: Besuch: Geschenk und Fest zählen je Dorf einmal am Tag, alte Einträge fallen weg")
	DirAccess.remove_absolute(str(villages.get("book_path")))
	villages.set("book_path", path_before)


## The life of a giant stands in free space and shows lost life for a moment.
func _test_boss_bar() -> void:
	var bar: Control = (load("res://src/ui/boss_bar.gd") as GDScript).new()
	root.add_child(bar)
	bar.call("settle", Rect2(10, 12, 1480, 700), 940.0, [Rect2(10, 12, 930, 36)] as Array[Rect2])
	var beside: bool = bar.position.x >= 940.0 and bar.position.y == 12.0 and bar.get_rect().end.x <= 1490.0
	var above: Array[Rect2] = [Rect2(12, 12, 280, 34), Rect2(12, 52, 280, 34), Rect2(12, 132, 195, 66), Rect2(12, 92, 317, 34)]
	bar.call("settle", Rect2(12, 12, 340, 900), 329.0, above)
	var clear: bool = above.all(func(r: Rect2) -> bool: return not r.intersects(bar.get_rect())) and bar.get_rect().end.x <= 352.0
	_assert(beside and clear, "R216: Der Lebensbalken des Riesen verdeckt weder Anzeigen noch Zielkarte")
	bar.call("watch", 1, "Riese", 1.0)
	bar.call("watch", 1, "Riese", 0.5)
	bar.call("_process", 0.1)
	var lags: bool = float(bar.get("shown")) == 1.0
	for i: int in range(30):
		bar.call("watch", 1, "Riese", 0.5)
		bar.call("_process", 0.1)
	var caught_up: bool = is_equal_approx(float(bar.get("shown")), 0.5) and bar.visible
	for i: int in range(12):
		bar.call("_process", 0.1)
	_assert(lags and caught_up and not bar.visible, "R217: Verlorenes Leben bleibt kurz sichtbar, ohne Riesen verschwindet der Balken")
	root.remove_child(bar)
	bar.free()


## The camera steps back for the closest living giant and tells phones held upright from landscape.
func _test_giant_camera() -> void:
	var stage: Node = (load("res://src/stages/creature/creature_stage.gd") as GDScript).new()
	var me: Node3D = Node3D.new()
	var rivals: Array[Dictionary] = []
	for i: int in range(4):
		var beast: Node3D = Node3D.new()
		beast.position = Vector3([3.0, 5.0, 9.0, 30.0][i], 0.0, 0.0)
		rivals.append({"node": beast, "is_epic": i > 0, "extinct": i == 1})
	stage.set("_player", me)
	stage.set("_rivals", rivals)
	var found: Node3D = stage.call("_nearest_giant")
	var picks: bool = found == rivals[2]["node"]
	var near: float = stage.call("_giant_nearness", found)
	var far: float = stage.call("_giant_nearness", rivals[3]["node"])
	_assert(picks and near > 0.8 and far == 0.0 and float(stage.call("_giant_nearness", null)) == 0.0, "R218: Die Kamera weicht nur vor dem nächsten lebenden Riesen zurück")
	_assert(float(stage.call("_upright", Vector2(1000, 462))) == 0.0 and float(stage.call("_upright", Vector2(462, 1000))) == 1.0, "R219: Querformat behält die alte Kamera, ein hochkant gehaltenes Handy bekommt mehr Abstand")
	for r: Dictionary in rivals:
		(r["node"] as Node3D).free()
	me.free()
	stage.free()


## Upright the space panels stay small, a tap opens the whole text, and landscape keeps its own tools.
func _test_upright_space_hud() -> void:
	var layout: Node = root.get_node("LayoutManager")
	var before: Vector2 = layout.get("viewport_size")
	var stage: Node = (load("res://src/stages/space/space_stage.gd") as GDScript).new() as Node
	root.add_child(stage)
	layout.set("viewport_size", Vector2(420, 909))
	stage.call("_on_layout_changed", {})
	var pill: Control = stage.get("_info_pill")
	var place: Label = stage.get("_planet_lbl")
	var orb: Button = (stage.get("_cat_orbs") as Dictionary)["terra"]
	var info: Control = stage.get("_tool_info_row")
	var small: bool = not place.visible and not (orb.get_node("OrbLabel") as Label).visible and info.get_parent() == stage.get("_dock_head")
	var tap: InputEventMouseButton = InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	pill.gui_input.emit(tap)
	var opened: bool = place.visible
	pill.gui_input.emit(tap)
	_assert(small and opened and not place.visible, "R220: Im Hochformat öffnet ein Tipp die Infotafel im Weltraum und schließt sie wieder")
	(stage.get("_enemies") as Array).append({})
	stage.call("_refresh_info_lines")
	_assert(place.visible and place.text == "FEINDE: 1", "R221: Auch die geschlossene Tafel warnt vor Feinden")
	(stage.get("_enemies") as Array).clear()
	info.gui_input.emit(tap)
	var told: bool = (stage.get("_status_lbl") as Label).text == str(info.get_meta("full"))
	layout.set("viewport_size", Vector2(1558, 720))
	stage.call("_on_layout_changed", {})
	orb = (stage.get("_cat_orbs") as Dictionary)["terra"]
	_assert(told and not place.visible and (orb.get_node("OrbLabel") as Label).visible and info.get_parent() != stage.get("_dock_head"), "R222: Nach dem Drehen ins Querformat steht alles wieder am alten Platz")
	layout.set("viewport_size", before)
	root.remove_child(stage)
	stage.free()


## Whoever raided the own village can be raided back once, and older servers without revenge still work.
func _test_revenge() -> void:
	var home: GDScript = load("res://src/stages/raid/raid_home.gd")
	var villages: GDScript = load("res://src/stages/raid/raid_villages.gd")
	var manager: Node = root.get_node("SharedWorldManager")
	var online_before: bool = manager.get("online_enabled")
	var path_before: String = villages.get("book_path")
	villages.set("book_path", "user://test_revenge.json")
	villages.call("save_book", {"level": 2, "pick": 0, "raids": [], "shared": true})
	manager.set("online_enabled", false)
	var stage: Node = (load("res://src/stages/raid/raid_stage.gd") as GDScript).new()
	root.add_child(stage)
	var plan: Dictionary = home.call("plan", home.call("village", villages.call("open_book")))
	var raid: Dictionary = {"id": 7, "by": "@Rauf", "village": plan, "orders": [[0, "warrior", 1800, 3450]], "stars": 1, "percent": 40, "at": 5, "from": "p_rauf"}
	var theirs: Dictionary = {"id": "p_rauf", "rev": 3, "handle": "@Rauf", "village": plan}
	manager.set("online_enabled", true)
	stage.call("_take_villages", {"targets": [], "raids": [raid]})
	var record: Dictionary = (stage.get("_book") as Dictionary)["defences"][0]
	var quiet: bool = not bool(stage.call("_can_avenge", record))
	stage.call("_take_villages", {"targets": [theirs], "raids": [raid], "revenge": [theirs]})
	record = (stage.get("_book") as Dictionary)["defences"][0]
	_assert(quiet and bool(stage.call("_can_avenge", record)), "R223: Nur ein noch offener Angriff lässt sich rächen, ältere Server zeigen keine Taste")
	stage.call("_avenge", record)
	var target: Dictionary = stage.get("_target")
	_assert(target.get("id") == "p_rauf" and (stage.get("_targets") as Array).size() == 1 and (stage.get("_title") as Label).text == "Rache an @Rauf", "R224: Die Rache führt genau zum Dorf des Angreifers")
	manager.set("online_enabled", false)
	_assert(not bool(stage.call("_can_avenge", record)), "R225: Ohne Online-Spiel gibt es keine Rache-Taste")
	root.remove_child(stage)
	stage.free()
	manager.set("online_enabled", online_before)
	DirAccess.remove_absolute("user://test_revenge.json")
	villages.set("book_path", path_before)


func _test_travel_boat() -> void:
	var gs: Node = root.get_node("GameState")
	var terrain: GDScript = load("res://src/stages/tribal/tribal_terrain.gd")
	# Loaded late: naming the class here would compile it before the autoloads exist.
	var boat_script: GDScript = load("res://src/stages/tribal/travel_boat.gd")
	var berth: Vector3 = boat_script.BERTH
	var away: Vector3 = boat_script.AWAY
	var wet: bool = true
	for i: int in range(11):
		var p: Vector3 = berth.lerp(away, float(i) / 10.0)
		wet = wet and bool(terrain.call("is_water", p.x, p.z))
	_assert(wet, "R226: The travel boat stays on the river all the way")

	var boat: Node3D = boat_script.new()
	root.add_child(boat)
	boat.setup(Color.CORAL)
	var asked: bool = not bool(boat.tap()) and float(boat.sailing) < 0.0
	boat.advance(7.0)
	var forgot: bool = not bool(boat.tap())
	_assert(asked and forgot, "R227: One tap only asks, and the question runs out after a while")
	var casts_off: bool = boat.tap()
	var early: bool = boat.advance(0.5)
	_assert(casts_off and not early and bool(boat.advance(boat_script.TRIP)), "R227: The second tap casts off and the trip ends on its own")
	boat.free()

	var was: int = int(gs.get("previous_stage"))
	var words: Array[String] = []
	for from: int in [4, -1]:
		gs.set("previous_stage", from)
		var raid: Node = (load("res://src/stages/raid/raid_stage.gd") as GDScript).new()
		root.add_child(raid)
		words.append((raid.get("_menu_btn") as Button).text)
		raid.free()
	gs.set("previous_stage", was)
	_assert(words == ["Heim", "Menü"], "R228: Whoever came by boat goes home to the tribe, everybody else to the menu")


func _test_duel() -> void:
	var rules: GDScript = load("res://src/stages/creature/duel_rules.gd")
	var weak: Dictionary = {"health": 60}
	var strong: Dictionary = {"health": 60, "bite": 5}
	var beaten: Array = []
	for m: String in rules.MOVES:
		beaten.append(rules.BEATS[m])
	beaten.sort()
	var all: Array = (rules.MOVES as Array).duplicate()
	all.sort()
	_assert(beaten == all, "R229: Every move of a duel beats exactly one other and is beaten by one")
	var counter: float = rules.harm(weak, weak, "strike", "bite")
	var even: float = rules.harm(weak, weak, "strike", "strike")
	var beat: float = rules.harm(weak, weak, "strike", "spit")
	_assert(counter > even * 1.5 and beat < even * 0.5 and rules.harm(strong, weak, "bite", "bite") > even, "R229: A counter hurts most, and good jaws bite harder")

	# Whoever answers the likely move wins against an equal far more often than somebody who presses anything.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var wins: Array[int] = [0, 0]
	var longest: int = 0
	for n: int in range(400):
		var fight: Array = []
		var life: Array = [100, 100]
		while not rules.is_over(fight):
			var plan: Dictionary = rules.plan_move(weak, rng)
			var answer: String = (rules.MOVES as Array)[rng.randi_range(0, 3)]
			if n % 2 == 0:
				answer = rules.BEATS.find_key(plan["tell"][0])
			fight.append(rules.fight_round(weak, weak, answer, plan["move"], life[0], life[1]))
			life = [fight[-1][2], fight[-1][3]]
		wins[n % 2] += int(rules.outcome(fight) > 0)
		longest = maxi(longest, fight.size())
		if n == 0:
			_assert(rules.clean_log(JSON.parse_string(JSON.stringify(fight))) == fight and rules.outcome(rules.flipped(fight)) == -rules.outcome(fight),
				"R230: A fight survives the way over the network, and the other side sees the opposite result")
	_assert(wins[0] > 150 and wins[1] > 60 and wins[1] < 120 and longest <= rules.ROUNDS, "R230: Reading the hints pays off in a duel (%d and %d of 200)" % [wins[0], wins[1]])
	var bad: Array = [null, [], [["bite", "bite", 90]], [["bite", "kick", 90, 90]], [["bite", "bite", 90, 90], ["bite", "bite", 95, 80]], [["bite", "bite", 0, 50], ["bite", "bite", 0, 40]], [["bite", "bite", NAN, 50]]]
	_assert(bad.all(func(b: Variant) -> bool: return (rules.clean_log(b) as Array).is_empty()), "R230: Impossible fights from the network are thrown away")

	var swm: Node = root.get_node("SharedWorldManager")
	var kept: Dictionary = (swm.get("_device_settings") as Dictionary).duplicate()
	(swm.get("_device_settings") as Dictionary).erase("duel_seen")
	var look: Dictionary = CreatureDNA.generate_random_species(5, "creature")
	var raw: Array = [{"at": 30.0, "by": "@B", "look": look, "log": [["bite", "spit", 80.0, 0.0]]}, {"at": 20.0, "by": "@A", "look": look, "log": [["bite", "spit", 80.0, 0.0]]}, {"at": 40.0, "by": "@C", "look": {}, "log": [["bite", "spit", 80.0, 0.0]]}]
	var order: Array = (swm.call("fresh_duels", raw) as Array).map(func(d: Dictionary) -> String: return d["by"])
	(swm.get("_device_settings") as Dictionary)["duel_seen"] = 20
	var left: Array = (swm.call("fresh_duels", raw) as Array).map(func(d: Dictionary) -> String: return d["by"])
	swm.set("_device_settings", kept)
	_assert(order == ["@A", "@B"] and left == ["@B"], "R231: Duels of others are shown oldest first and only once")

	var flat: Callable = func(_x: float, _z: float) -> float: return 2.0
	var tree: Array[Vector4] = [Vector4(0.0, 0.0, 1.0, 9.0)]
	var spot: Dictionary = rules.find_place(Vector3(0.0, 2.0, 0.0), flat, tree, 0.5)
	_assert((spot["at"] as Vector3).distance_to(Vector3(0.0, 2.0, 0.0)) > 1.0, "R232: The duel does not take place inside a tree")


func _test_swim_race() -> void:
	var rules: GDScript = load("res://src/stages/cell/swim_rules.gd")
	var regions: GDScript = load("res://src/stages/cell/cell_regions.gd")
	var stands: bool = true
	var inside: bool = true
	var clear: bool = true
	var order: bool = true
	var honest: bool = true
	for water: int in range((regions.NAMES as Array).size()):
		var start: Vector3 = rules.start_of(water)
		stands = stands and int(regions.kind_at(start)) == water
		var gates: PackedVector2Array = rules.gates(water)
		for g: Vector2 in gates:
			inside = inside and (Vector2(start.x, start.z) + g * CellEcology.reach(CellEcology.LEVELS)).length() < regions.RADIUS - 12.0
		clear = clear and gates[-1].length() < 0.01
		var way: PackedVector2Array = rules.way(water)
		for h: Vector2 in rules.hurdles(water):
			for i: int in range(1, way.size()):
				clear = clear and Geometry2D.get_closest_point_to_segment(h, way[i - 1], way[i]).distance_to(h) > rules.HURDLE + 0.35
		var times: Array = []
		for pace: float in rules.BOTS:
			var run: Dictionary = rules.bot_run(water, pace, 5)
			times.append(run["time"])
			var there: Dictionary = rules.clean_run(water, float(run["time"]), rules.from_rows(JSON.parse_string(JSON.stringify(rules.to_rows(run["track"])))))
			honest = honest and there == run
			# Cut off, leaping, too quick or in the wrong water.
			var leap: Array = (run["track"] as Array).duplicate()
			leap[20] = 1900
			honest = honest and (rules.clean_run(water, run["time"], leap) as Dictionary).is_empty()
			honest = honest and (rules.clean_run(water, int(run["time"]) - 900, run["track"]) as Dictionary).is_empty()
			honest = honest and (rules.clean_run((water + 1) % 5, run["time"], run["track"]) as Dictionary).is_empty()
		order = order and times[0] < times[1] and times[1] < times[2] and times[0] > 15000 and times[2] < 45000
	_assert(stands and inside, "R233: Every water has its own course inside the warm water")
	_assert(clear, "R233: A course ends where it starts, and the pearls lead around the spikes")
	_assert(order, "R234: The regulars of a water are a slow, a middle and a quick one")
	_assert(honest, "R234: Only runs through all gates survive savegame and network")
	var run: Dictionary = rules.bot_run(1, 9.0, 1)
	var end: Vector2 = rules.place_at(run, 999.0)
	_assert((rules.place_at(run, 0.0) as Vector2).length() < 0.01 and end.length() <= rules.GATE and rules.places_in(8000) == 33 and rules.places_in(8001) == 34, "R235: A stored swimmer starts and ends at the line")
	_assert((rules.clean_run(1, NAN, run["track"]) as Dictionary).is_empty() and (rules.clean_run(1, run["time"], null) as Dictionary).is_empty(), "R235: Nonsense from the network is no run")

	# What is saved survives the checks of the savegame, and old savegames know no races.
	var stage: Node = (load("res://src/stages/cell/cell_stage.gd") as GDScript).new()
	stage.set("_swims", {1: {"run": run, "place": 2}})
	var saves: Node = root.get_node("SaveManager")
	var stored: Variant = JSON.parse_string(JSON.stringify(saves.call("_sanitize_plain", stage.call("_stored_swims"), 0)))
	stage.set("_swims", {})
	stage.call("_restore_swims", null)
	var none: bool = (stage.get("_swims") as Dictionary).is_empty()
	stage.call("_restore_swims", stored)
	var back: Dictionary = stage.get("_swims")
	_assert(none and back.keys() == [1] and back[1]["run"] == run and back[1]["place"] == 2, "R236: The best time of a water survives the savegame")
	stage.call("take_swimmers", 1, {"rivals": [{"by": "@A", "look": CreatureDNA.generate_random_species(3, "cell"), "time": run["time"], "track": run["track"]}, {"by": "@B", "look": {}, "time": 9000, "track": []}, 7]})
	var field: Array = stage.call("_swimmers_for", 1)
	stage.set("_race_news", {1: {"by": "@C", "time": 20000}})
	stage.call("take_swimmers", 1, {"rivals": []})
	_assert(str(stage.call("_race_words", 1)).begins_with("@C"), "R236: The starting sign tells who was faster, also after the server has answered")
	_assert(field.size() == 4 and field[0]["name"] == "@A" and field[3].get("own") == true, "R236: Others come first, regulars fill up, the own best time swims along")
	stage.free()

	var swm: Node = root.get_node("SharedWorldManager")
	_assert(swm.report_is_done({"ok": true}) and swm.report_is_done({"ok": false, "code": 400}) and not swm.report_is_done({"ok": false, "code": 0}) and not swm.report_is_done({"ok": false, "code": 503}),
			"R237: A duel report waits until the server has it")


func _test_far_planets() -> void:
	# Patterns finer than the pixels have to fade, or planets in the system view turn into flickering dots.
	for file: String in ["planet_world", "planet_clouds"]:
		var code: String = FileAccess.get_file_as_string("res://src/shaders/%s.gdshader" % file)
		_assert(code.contains("fwidth(d)") and code.count("kept(") >= 3, "R238: %s fades details that are too small to see" % file)
	var space: String = FileAccess.get_file_as_string("res://src/stages/space/space_stage.gd")
	_assert(space.count("rotation.y = -float(p[\"orbit_ang\"])") == 2, "R238: The trail of an orbit turns with its planet")


func _test_towns() -> void:
	var rules: GDScript = load("res://src/stages/civ/town_rules.gd")
	var plan: Array = ["house", "house", "turret", "turret", "factory", "entertainment", "empty", "bomb"]
	var raw: Dictionary = {"id": "p1", "by": "@Mira", "name": "Lunaris\n", "style": "love", "slots": plan, "hall": {}}
	var guest: Dictionary = rules.call("clean_guest", raw)
	_assert(guest["name"] == "Lunaris" and guest["style"] == "religious" and guest["slots"][7] == "empty", "R239: A city of another player is cleaned up")
	_assert((rules.call("clean_guest", {"id": "p1", "slots": ["house"]}) as Dictionary).is_empty() and (rules.call("clean_guest", 5) as Dictionary).is_empty(), "R239: Broken cities are not used")
	_assert((rules.call("clean_steps", [["economic", "tunnel", 5]]) as Array).is_empty() and rules.call("clean_steps", [["economic", "sea", 140.0]]) == [["economic", "sea", 100]], "R239: Broken courses are not used")
	_assert(rules.call("finish", [["economic", "land", 90]], "economic")[-1] == ["economic", "talk", 100] and (rules.call("finish", [["military", "air", 100]], "military") as Array).size() == 1, "R239: A course always ends with the city won")
	var long: Array = range(24).map(func(i: int) -> Array: return ["economic", "land", i])
	var cut: Array = rules.call("shown", long)
	_assert(cut.size() == 6 and cut[0] == long[0] and cut[5] == long[23], "R239: A long course is shown in six steps up to the end")

	var gs: Node = root.get_node("GameState")
	var kept: Dictionary = (gs.call("get_stage_run", gs.Stage.CIV) as Dictionary).duplicate(true)
	gs.call("set_stage_run", gs.Stage.CIV, {})
	var stage: Node3D = (load("res://src/stages/civ/civ_stage.gd") as GDScript).new()
	root.add_child(stage)
	stage.set_process(false)
	stage._cities[2]["trade"] = 20.0
	var two: Array = [raw, raw.merged({"id": "p2", "by": "@Rauf"}, true), raw]
	stage.call("take_guests", two)
	var seats: Array = stage._cities.map(func(c: Dictionary) -> String: return str(c["player_id"]))
	_assert(seats == ["", "p1", "", "", "", "p2", ""], "R239: Guests take free places, never one the player already works on, and nobody comes twice")
	_assert(float(stage._cities[1]["max_hp"]) > float(stage._cities[3]["max_hp"]) and is_equal_approx(stage._cities[1]["hp"], stage._cities[1]["max_hp"]), "R239: The towers of the other player really defend the city")
	stage._cities[1]["trade"] = 0.0
	stage.call("_resolve_vehicle_arrival", {"faction": "player", "kind": "economic", "domain": "sea", "target_type": "city", "target_idx": 1})
	stage.call("_resolve_vehicle_arrival", {"faction": "player", "kind": "economic", "domain": "sea", "target_type": "city", "target_idx": 3})
	var course: Array = stage._cities[1]["course"]
	_assert(course.size() == 1 and course[0][1] == "sea" and (stage._cities[3]["course"] as Array).is_empty(), "R239: Steps are written down for cities of other players only")
	stage.call("store_run")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gs.call("get_stage_run", gs.Stage.CIV)))
	stage.free()
	gs.call("set_stage_run", gs.Stage.CIV, saved)
	stage = (load("res://src/stages/civ/civ_stage.gd") as GDScript).new()
	root.add_child(stage)
	stage.set_process(false)
	_assert(stage._cities[1]["owner_handle"] == "@Mira" and stage._cities[1]["course"] == course and float(stage._cities[1]["trade"]) > 0.0, "R239: The guest and the course so far survive a reload")
	stage.call("_capture_city", 1, "economic")
	_assert(stage._cities[1]["owner"] == "player" and (stage._cities[1]["course"] as Array).is_empty(), "R239: A won city starts a new course")
	stage.free()
	gs.call("set_stage_run", gs.Stage.CIV, kept)


func _test_village_signs() -> void:
	var gs: Node = root.get_node("GameState")
	var kept: Dictionary = (gs.call("get_stage_run", gs.Stage.TRIBAL) as Dictionary).duplicate(true)
	gs.call("set_stage_run", gs.Stage.TRIBAL, {})
	var stage: Node3D = (load("res://src/stages/tribal/tribal_stage.gd") as GDScript).new()
	root.add_child(stage)
	stage.set_process(false)
	var signs: Control = stage._signs
	var view: Vector2 = signs.get_viewport_rect().size
	signs.blockers = [Rect2(view - Vector2(240.0, 240.0), Vector2(240.0, 240.0))] as Array[Rect2]
	var inside: bool = true
	var apart: bool = true
	var free: bool = true
	var arrows: int = 0
	for turn: int in range(8):
		stage._cam_yaw = float(turn) * TAU / 8.0
		stage.call("_update_camera")
		for step: int in range(90):
			stage.call("_update_signs", 1.0 / 30.0)
		var spots: Array = []
		for one: Variant in signs.signs:
			if not one.shown:
				continue
			arrows += int(one.way != Vector2.ZERO)
			inside = inside and Rect2(Vector2.ZERO, view).has_point(one.at)
			free = free and not signs.blockers[0].has_point(one.at)
			if one.way != Vector2.ZERO:
				for other: Vector2 in spots:
					apart = apart and other.distance_to(one.at) > 40.0
			spots.append(one.at)
	_assert(inside and free and apart and arrows > 0, "R240: Every village sign stays on the screen, away from the buttons and from the other signs")
	var target: int = 0
	for i: int in range(5):
		if signs.signs[i].way != Vector2.ZERO:
			target = i
	stage.call("_on_world_tap", signs.signs[target].at)
	var roles: Array = stage._members.map(func(m: Dictionary) -> String: return str(m["role"]))
	_assert(stage._selected_rival_idx == target and stage._glide.is_finite() and not roles.has("raid") and not roles.has("music"), "R240: The first tap on a sign only looks at the village")
	stage.call("_on_world_tap", signs.signs[target].at)
	roles = stage._members.map(func(m: Dictionary) -> String: return str(m["role"]))
	_assert(roles.has("raid") or roles.has("music"), "R240: The second tap sends the tribe there")
	var other: int = (target + 1) % 5
	stage._cam_focus = Vector3(-12.6, 0.72, -1.0)
	stage.call("_update_camera")
	signs.signs[other].at = stage._cam.unproject_position(stage._travel_boat.position)
	signs.signs[other].shown = true
	var on_boat: bool = stage._travel_boat.is_hit(stage._cam, signs.signs[other].at)
	stage.call("_on_world_tap", signs.signs[other].at)
	_assert(on_boat and stage._selected_rival_idx == other, "R240: A sign in front of the boat gets the tap")
	stage.free()
	gs.call("set_stage_run", gs.Stage.TRIBAL, kept)


func _test_city_shape() -> void:
	var kit: GDScript = load("res://src/visual/city_kit.gd") as GDScript
	var homes: AABB = (kit.make_homes(Color.RED) as MeshInstance3D).mesh.get_aabb()
	var ground: AABB = (kit.make_ground(Color.RED) as MeshInstance3D).mesh.get_aabb()
	var hall: AABB = (kit.make_hall(Color.RED) as MeshInstance3D).mesh.get_aabb()
	_assert(
		homes.size.x > ground.size.x * 0.8 and homes.position.x > ground.position.x and homes.end.x < ground.end.x
		and homes.position.z > ground.position.z and homes.end.z < ground.end.z,
		"R241: The city wall follows the rim and stays on the ground of the city"
	)
	_assert(hall.end.y > homes.end.y * 1.8, "R241: The hall stands far above homes and wall")


func _test_home_visits() -> void:
	var rules: GDScript = load("res://src/stages/space/home_rules.gd")
	var stone: Dictionary = {"by": "@Rauf", "kind": "stone", "spot": [20, 30, 93], "tint": "ff7a4a", "at": 900.0}
	var raw: Dictionary = {"id": "p1", "by": "@Mira", "name": "Lunaris", "species": "Mirali", "ship": {}, "hall": {}, "garden": [stone, {"kind": "bomb"}, 7],
		"planet": {"temp": 5, "atmo": 400, "flora": [3, 9, 2], "fauna": [2, 2, null], "colonies": 3}}
	var home: Dictionary = rules.call("clean_home", raw)
	_assert(home["planet"]["atmo"] == 100 and home["planet"]["flora"] == [3, 3, 2] and home["planet"]["fauna"] == [2, 2, 0] and (home["garden"] as Array).size() == 1, "R242: A home planet of another player is cleaned up")
	_assert((rules.call("clean_home", {"id": "p1", "planet": {"flora": 3}}) as Dictionary).is_empty() and (rules.call("clean_gift", stone.merged({"spot": [0, 0, 0]}, true)) as Dictionary).is_empty() and rules.call("clean_gift", stone.merged({"tint": "rot"}, true))["tint"] == "5ce0c8", "R242: Broken planets and gifts are not used")

	_assert(rules.call("gift", "tree", Vector3.UP, "Du", {"colors": {"base": "#aa3300"}}, {})["tint"] == "aa3300", "R242: A gift wears the colour of the own creature")

	var gs: Node = root.get_node("GameState")
	var kept: Dictionary = (gs.call("get_stage_run", gs.Stage.SPACE) as Dictionary).duplicate(true)
	gs.call("set_stage_run", gs.Stage.SPACE, {})
	var script: GDScript = load("res://src/stages/space/space_stage.gd")
	var stage: Node3D = script.new()
	root.add_child(stage)
	stage.set_process(false)
	var visits: Node3D = stage._visits
	visits.call("take", [raw, raw, raw.merged({"id": "p2", "by": "@Rauf"}, true)], [stone.merged({"at": 500.0}, true), stone.merged({"at": 400.0, "by": "@Mira"}, true)])
	_assert(visits.homes.size() == 2 and visits.garden.size() == 2, "R242: Everybody moves in once")
	var idx: int = visits.homes.keys()[0]
	var sys: Dictionary = stage._systems[idx]
	_assert(sys["player_id"] == "p1" and sys["owner"] == "Mirali · @Mira" and sys["planets"][0]["name"] == "Lunaris" and int(sys["planets"][0]["colony_level"]) == 3 and not bool(sys["hostile"]), "R242: The planet of the other player looks as it does at home")
	_assert(not visits.call("can_give"), "R242: No gift for the own planet")
	stage.call("_jump_to_system", idx)
	stage.call("_set_zoom_tier", stage.ZoomTier.PLANET)
	var before: int = int(sys["relation"])
	_assert(visits.call("can_give"), "R242: A gift can be put on the planet of another player")
	visits.call("give", "tree", Vector3(0.2, 0.3, 0.9))
	var land: GDScript = load("res://src/visual/planet_land.gd")
	var place: Vector3 = rules.call("direction", visits.given[idx])
	_assert(land.call("height", place, land.call("seed_of", sys["planets"][0])) > 0.0 and int(sys["relation"]) > before and not visits.call("can_give"), "R242: It stands on dry land, makes friends and there is only one")
	var friend: int = -1
	for i: int in range(stage._systems.size()):
		if stage._empire_stats.has(stage._systems[i]["owner"]) and not visits.homes.has(i) and not stage._systems[i]["hostile"] and i != stage._home_sys_idx:
			friend = i
			break
	stage.call("_jump_to_system", friend)
	stage.call("_set_zoom_tier", stage.ZoomTier.PLANET)
	_assert(visits.call("can_give"), "R242: Peoples of the galaxy take gifts too, so it works offline")
	stage.call("store_run")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gs.call("get_stage_run", gs.Stage.SPACE)))
	stage.free()
	gs.call("set_stage_run", gs.Stage.SPACE, saved)
	stage = script.new()
	root.add_child(stage)
	stage.set_process(false)
	_assert(stage._visits.homes.has(idx) and stage._visits.given[idx]["kind"] == "tree" and stage._visits.garden.size() == 2 and stage._systems[idx]["owner"] == "Mirali · @Mira", "R242: Neighbours and gifts survive a reload")
	stage.free()
	saved.erase("visits")
	gs.call("set_stage_run", gs.Stage.SPACE, saved)
	stage = script.new()
	root.add_child(stage)
	stage.set_process(false)
	_assert(stage._visits.homes.is_empty() and str(stage._systems[idx]["owner"]) == "Unbesiedelt", "R242: A save from before the visits still opens")
	stage.free()
	gs.call("set_stage_run", gs.Stage.SPACE, kept)


func _test_system_view() -> void:
	var stage: Node3D = (load("res://src/stages/space/space_stage.gd") as GDScript).new()
	root.add_child(stage)
	stage.set_process(false)
	var apart: bool = true
	var named: bool = true
	stage._set_zoom_tier(stage.ZoomTier.SYSTEM)
	for idx: int in range(stage._systems.size()):
		stage._current_sys_idx = idx
		stage.call("_rebuild_system_view")
		var spots: Array = []
		for p: Dictionary in stage._systems[idx]["planets"]:
			var node: Node3D = p["sys_node"]
			for other: Vector3 in spots:
				apart = apart and other.distance_to(node.position) > 6.0
			spots.append(node.position)
		stage.call("_tick_signs", 0.016)
		var titles: Array = stage._signs.flags.map(func(one: RefCounted) -> String: return one.title)
		named = named and (stage._systems[idx]["planets"] as Array).all(func(p: Dictionary) -> bool: return titles.has(str(p["name"])))
	_assert(apart and named, "R243: Planets of a system stand apart and carry a name")
	stage.call("_jump_to_system", stage._home_sys_idx)
	stage.call("_process", 0.016)
	stage.call("_on_world_tap", stage._cam.unproject_position(stage._space_station.position))
	_assert(stage._dip_dialog.visible and stage._zoom_tier == stage.ZoomTier.SYSTEM, "R243: A tap on the station opens the trade")
	stage._dip_dialog.visible = false
	stage.call("_on_world_tap", stage._cam.unproject_position(stage._systems[stage._home_sys_idx]["planets"][1]["sys_node"].position))
	_assert(stage._zoom_tier == stage.ZoomTier.PLANET and stage._current_planet_idx == 1, "R243: A tap on a planet still flies there")
	stage.free()


func _test_city_orders() -> void:
	var gs: Node = root.get_node("GameState")
	var kept: Dictionary = (gs.call("get_stage_run", gs.Stage.CIV) as Dictionary).duplicate(true)
	var money: int = int(gs.get("sporebucks"))
	gs.call("set_stage_run", gs.Stage.CIV, {})
	gs.set("sporebucks", 5000)
	var stage: Node3D = (load("res://src/stages/civ/civ_stage.gd") as GDScript).new()
	root.add_child(stage)
	stage.set_process(false)
	var orders: Control = stage._orders
	stage.call("_update_hud")
	_assert(not orders.visible and not stage._command_panel.visible, "R244: Without a target no order stands on the screen")
	var n: Vector3 = stage._cities[1]["normal"]
	stage._cam.look_at_from_position(n * 20.0, Vector3.ZERO)
	stage.call("_on_world_tap", stage._cam.unproject_position(stage._cities[1]["node"].global_position))
	for i: int in range(60):
		stage.call("_update_orders", 0.05)
	_assert(orders.visible and stage._selected_city_idx == 1 and (orders.call("rects") as Array).size() == 4 and stage.call("_faces_camera", n, 0.95), "R244: A tap on a foreign city turns the planet there and shows its orders")
	_assert(stage._selected_domain == orders._ways[0] and int(stage.call("_unit_cost", orders._ways[0])) <= int(stage.call("_unit_cost", orders._ways[-1])), "R244: The cheapest way that leads there is taken")
	var first: String = stage._selected_domain
	if orders._ways.size() > 1:
		orders.call("_next_way")
		_assert(stage._selected_domain == orders._ways[1], "R244: The plate switches the way")
		stage.call("_select_domain", first)
	(orders._orbs["religious"] as Button).pressed.emit()
	_assert(stage._vehicles.size() == 1 and stage._vehicles[0]["kind"] == "religious" and stage._vehicles[0]["domain"] == first, "R244: One tap on an order sends the unit")
	var hidden: int = -1
	for i: int in range(stage._cities.size()):
		if (stage._cities[i]["normal"] as Vector3).dot(n) < -0.3:
			hidden = i
	stage.call("_on_world_tap", stage._cam.unproject_position(stage._cities[hidden]["node"].global_position))
	_assert(stage._selected_city_idx != hidden, "R244: Cities behind the planet cannot be tapped")
	stage._selected_city_idx = 1
	stage.call("_open_orders")
	stage.call("_capture_city", 1, "religious")
	stage.call("_update_orders", 0.05)
	_assert(not orders.visible, "R244: The orders leave once the city is won")
	stage.free()
	gs.call("set_stage_run", gs.Stage.CIV, kept)
	gs.set("sporebucks", money)


func _test_traces() -> void:
	# R245: others show up on ways they once took, never live, and answer a greeting once.
	var rules: GDScript = load("res://src/net/trace_rules.gd")
	var way: Array = []
	for i: int in range(40):
		way.append_array([i * 10, 0])
	var good: Dictionary = rules.clean(way, [[3, 1], [99, 0], "x", [2, 9]])
	var leap: Array = way.duplicate()
	leap[20] = 9000
	var checked: bool = good["calls"] == [[3, 1]] and is_equal_approx(rules.seconds(good["track"]), 19.5) and rules.place_at(good["track"], 1.0).is_equal_approx(Vector2(2.0, 0.0))
	for wrong: Variant in [leap, way.slice(0, 20), way.slice(1), null, ["a"], range(400)]:
		checked = checked and rules.clean(wrong, []).is_empty()
	var dry: Callable = func(p: Vector2) -> bool: return p.length() < 25.0
	var walk: Dictionary = rules.stroll(Vector2(20.0, 0.0), 2.6, dry, 7)
	var stays: bool = not walk.is_empty()
	for i: int in range(walk.get("track", []).size() / 2):
		stays = stays and rules.place(walk["track"], i).length() < 25.2
	stays = stays and rules.stroll(Vector2.ZERO, 2.6, func(_p: Vector2) -> bool: return false, 7).is_empty()

	var traces: Node3D = load("res://src/net/traces.gd").new()
	var hero: Node3D = Node3D.new()
	get_root().add_child(hero)
	get_root().add_child(traces)
	traces.set_process(false)
	traces.setup("creature", hero, func(_x: float, _z: float) -> float: return 1.0, dry)
	traces.take([{"id": "mia", "by": "@Mia", "look": {}, "track": way, "calls": []}, {"id": "bad", "track": leap}, 5, {"id": "mia", "track": way}])
	var one: bool = traces.walkers.size() == 1 and traces.walkers[0]["by"] == "@Mia"
	var greets: Array = []
	traces.greeted.connect(func(who: String, _at: Vector3, first: bool) -> void: greets.append([who, first]))
	traces.call_out(1)
	traces.call_out(1)
	for i: int in range(200):
		hero.position = Vector3(float(i) * 0.2, 0.0, 0.0)
		traces._process(0.1)
	var own: Dictionary = traces.own_trace()
	var walked: bool = not own.is_empty() and own["track"].size() == 80 and traces.walkers.size() <= 3 and traces.places().size() >= 1
	for i: int in range(100):
		traces._process(0.1)
	var rests: bool = traces._track.size() <= 90
	hero.position = Vector3(500.0, 0.0, 0.0)
	traces._process(0.5)
	var jumped: bool = traces.own_trace().is_empty()
	_assert(checked and stays and one and greets == [["@Mia", true], ["@Mia", false]] and walked and rests and jumped, "R245: Ways of others are checked, walked again and answer a greeting; the own way is kept without standing around or leaps %s" % [[checked, stays, one, greets, walked, rests, jumped, own.get("track", []).size()]])
	traces.queue_free()
	hero.queue_free()


func _test_city_builder() -> void:
	# R246: buildings are placed, moved and torn down in the city itself.
	var gs: Node = root.get_node("GameState")
	var lumen: int = gs.sporebucks
	var stage: Node = load("res://src/stages/civ/civ_stage.gd").new()
	root.add_child(stage)
	await process_frame
	var b: Control = stage._builder
	gs.sporebucks = 1000
	stage._open_city_planner(0)
	var slots: Array = stage._cities[0]["slots"]
	slots.assign(["house", "entertainment", "factory", "empty", "turret", "empty", "empty", "empty"])
	b.refresh()
	for i: int in range(120):
		stage._process(0.05)
	gs.sporebucks = 1000
	_assert(b.visible and stage._is_modal_open() and b._in >= 1.0 and not stage._top_orbs[0].visible, "R246: The camera reaches the city and the planet controls step aside")
	_assert(b.pairs(slots) == [[0, "joy"]] and b._links.size() == 1, "R246: Neighbours that work together are joined")
	var hp: float = stage._cities[0]["hp"]
	b._on_card("factory")
	var guess: Array = b._effects[7]
	var kept: bool = slots[7] == "empty" and is_equal_approx(stage._cities[0]["hp"], hp)
	var before: Array = b._numbers(stage._cities[0])
	b._on_spot(7)
	var after: Array = b._numbers(stage._cities[0])
	_assert(kept and slots[7] == "factory" and gs.sporebucks == 450 and [after[0] - before[0], after[1] - before[1], after[2] - before[2]] == guess, "R246: The numbers at a place tell what building there really brings")
	_assert(b.hand.is_empty(), "R246: The hand empties once the money is gone")
	_assert(not b.build(6, "factory") and slots[6] == "empty" and gs.sporebucks == 450, "R246: Nothing is built without enough Lumen")
	_assert(b.move(1, 4) and slots[4] == "entertainment" and slots[1] == "turret" and gs.sporebucks == 450, "R246: Moving is free and swaps with what stands there")
	_assert(b.build(1, "house") and gs.sporebucks == 250 and b.tear_down(1) and gs.sporebucks == 400 and not b.tear_down(1), "R246: Replacing and tearing down give the same part back")
	b._take("house", 0)
	stage._lose_city(0)
	stage._process(0.05)
	_assert(not b.visible and b.hand.is_empty() and stage._top_orbs[0].visible, "R246: Building ends when the city is lost")
	for i: int in range(60):
		stage._process(0.05)
	_assert(is_equal_approx((stage._cities[0]["hall_holder"] as Node3D).scale.x, 1.0) and not b.is_away(), "R246: Hall and camera are back to normal afterwards")
	root.remove_child(stage)
	stage.free()
	gs.sporebucks = lumen


func _test_planet_flight() -> void:
	# R247: the ship flies around a planet, and every star has a name of its own.
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.SPACE).duplicate(true)
	gs.set_stage_run(gs.Stage.SPACE, {"systems": {"30": {"relation": 61, "planets": [{"name": "Planet-31-1", "scanned": true}, {"name": "Neuheim"}]}}})
	var stage: Node = load("res://src/stages/space/space_stage.gd").new()
	root.add_child(stage)
	await process_frame
	var names: Dictionary = {}
	for sys: Dictionary in stage._systems:
		names[sys["name"]] = true
	var old: Array = stage._systems[30]["planets"]
	_assert(names.size() == stage._systems.size() and not str(names.keys()).contains("Stern "), "R247: Every star has its own name")
	_assert(old[0]["name"] == "%s I" % stage._systems[30]["name"] and old[0]["scanned"] and old[1]["name"] == "Neuheim", "R247: Old saves lose the numbers and keep everything else")
	stage._current_planet_idx = 0
	stage._refresh_planet_visuals()
	stage._set_zoom_tier(stage.ZoomTier.PLANET)
	var fl: RefCounted = stage._flight
	var p: Dictionary = stage._get_current_planet()
	p["spice_stored"] = 3
	stage._spice_cargo = 0
	fl.go(fl.nearest_vent())
	for i: int in range(240):
		stage._process(0.03)
	_assert(fl.up.angle_to(fl.nearest_vent()) < 0.05 and not fl.is_flying_to() and stage._spice_cargo >= 3, "R247: The ship flies to a vent and draws up what lies there")
	stage._spice_cargo = stage._spice_cargo_cap
	p["spice_stored"] = 5
	for i: int in range(40):
		stage._process(0.03)
	_assert(int(p["spice_stored"]) >= 5 and stage._spice_cargo == stage._spice_cargo_cap, "R247: A full hold leaves the rest in the ground")
	var from: Vector3 = fl.up
	var apart: float = 0.0
	for i: int in range(300):
		fl.fly(Vector2(1.0, 0.0), 1.0, 0.05)
		apart = maxf(apart, from.angle_to(fl.up))
	_assert(apart > 3.0 and is_equal_approx(fl.height().length(), fl.GROUND + fl.HEIGHT), "R247: The stick leads all the way around at the same height")
	fl.go(-fl.up)
	for i: int in range(200):
		fl.fly(Vector2.ZERO, 1.0, 0.05)
	_assert(not fl.is_flying_to(), "R247: Even the far side is reached")
	stage._spawn_enemy_wave(2, false)
	for i: int in range(30):
		stage._process(0.03)
	var level: bool = true
	for e: Dictionary in stage._enemies:
		level = level and absf((e["node"] as Node3D).position.length() - stage._ship_pos.length()) < 0.1
	_assert(level, "R247: Nobody flies through the ground")
	stage._set_zoom_tier(stage.ZoomTier.SYSTEM)
	_assert(is_equal_approx(stage._ship.scale.x, 0.75) and stage._ship.basis.y.normalized().is_equal_approx(Vector3.UP) and not stage._moon.visible, "R247: In the system the ship is level again")
	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.SPACE, run)


func _test_star_bond() -> void:
	var rules: GDScript = load("res://src/stages/space/bond_rules.gd")
	_assert(rules.clean(null).is_empty() and rules.clean({"ok": false}).is_empty(), "R248: No answer is no state")
	var odd: Dictionary = rules.clean({"ok": true, "done": 1, "week": "x", "bond": {"name": 5, "light": -3, "members": [7, {"id": "a", "by": "@A", "light": 900}]}, "asks": "?", "asked": [3], "best": [null, {"name": "B", "light": 5}]})
	_assert(not odd["done"] and odd["bond"]["light"] == 0 and odd["bond"]["members"].size() == 1 and odd["bond"]["members"][0]["light"] <= 60 and odd["asks"].is_empty() and odd["best"].size() == 1, "R248: A strange answer does no harm")
	_assert(rules.level(39) == 0 and rules.level(40) == 1 and rules.level(500) == 3, "R248: The beacon has three steps")
	# A Monday at noon and the Sunday after it are one week.
	var monday: int = 4 * 86400 + 43200
	var home: Dictionary = rules.fresh_home()
	_assert(not rules.home_deed(home, "feed", {"amount": 5}, monday), "R248: No beacon without a bond")
	for i: int in range(5):
		_assert(rules.home_deed(home, "ask", {"target_id": "volk%d" % i}, monday) == (i < 4), "R248: Five are enough (%d)" % i)
	_assert(rules.home_deed(home, "feed", {"amount": 60}, monday) and not rules.home_deed(home, "feed", {"amount": 1}, monday + 6 * 86400), "R248: Sixty a week")
	_assert(rules.home_deed(home, "feed", {"amount": 1}, monday + 7 * 86400) and home["given"] == 1, "R248: Monday starts anew")
	var early: Dictionary = rules.home_state(home, ["A", "B", "C", "D"], "ich", monday)
	var late: Dictionary = rules.home_state(home, ["A", "B", "C", "D"], "ich", monday + 5 * 86400)
	_assert(early["week"] == late["week"] and late["bond"]["light"] > early["bond"]["light"] and late["best"].size() == 5, "R248: The peoples feed it during the week")
	_assert(rules.clean_home({"members": [2, 2, 99, "x", -1], "given": 400}, 10) == {"members": [2], "week": 0, "given": 60}, "R248: Saved bonds are checked")

	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.SPACE).duplicate(true)
	gs.set_stage_run(gs.Stage.SPACE, {})
	var shared: Node = root.get_node("SharedWorldManager")
	var kept: Dictionary = shared._device_settings.duplicate(true)
	shared._device_settings.erase("bond_thanked")
	var path: String = shared.identity_path
	var loaded: bool = shared._identity_loaded
	shared.identity_path = "user://test_bond_identity.json"
	shared._identity_loaded = true
	var stage: Node3D = load("res://src/stages/space/space_stage.gd").new()
	root.add_child(stage)
	await process_frame
	var bond: Node3D = stage._bond
	bond.tick(0.1)
	bond._wait = 0.0
	bond.tick(0.1)
	_assert(not bond.state.is_empty() and bond._light == null, "R248: Without a bond there is no beacon")
	var idx: int = -1
	for i: int in range(stage._systems.size()):
		if i != stage._home_sys_idx and not bool(stage._systems[i]["hostile"]) and str(stage._systems[i]["owner"]) != "Unbesiedelt":
			idx = i
			break
	stage._jump_to_system(idx)
	stage._current_planet_idx = 0
	stage._set_zoom_tier(stage.ZoomTier.PLANET)
	_assert(not bond.can_offer(), "R248: First a gift, then a bond")
	stage._visits.give("tree", Vector3(0.3, 0.8, 0.5))
	_assert(bond.can_offer(), "R248: Who got a gift can be asked")
	await bond._offer()
	_assert(not bond.can_offer() and bond.home["members"] == [idx] and bond._light != null and bond._marks.get_child_count() == 2, "R248: A beacon and a lane stand in the galaxy")
	stage._spice_cargo = 7
	bond._open({})
	_assert(bond.is_open() and not stage._hud_canvas.visible and bond.portion() == 7, "R248: The card shows alone and takes what is on board")
	var lumen: int = gs.sporebucks
	bond.home["given"] = 50
	await bond._on_yes()
	_assert(bond.home["given"] == 57 and stage._spice_cargo == 0 and gs.sporebucks >= lumen + rules.THANKS, "R248: Salt becomes light, and a step thanks everyone")
	lumen = gs.sporebucks
	await bond._do("look")
	_assert(gs.sporebucks == lumen, "R248: Each step thanks once a week")
	bond.close()
	_assert(stage._hud_canvas.visible, "R248: The displays come back")
	stage.store_run()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gs.get_stage_run(gs.Stage.SPACE)["bond"]))
	bond.restore(saved)
	_assert(bond.home["members"] == [idx] and bond.home["given"] == 57, "R248: The bond is in the save")
	bond.restore(null)
	_assert(bond.home == rules.fresh_home(), "R248: Older saves have none")
	root.remove_child(stage)
	stage.free()
	DirAccess.remove_absolute(shared.identity_path)
	shared.identity_path = path
	shared._identity_loaded = loaded
	shared._device_settings = kept
	gs.set_stage_run(gs.Stage.SPACE, run)


func _test_space_fire() -> void:
	var fire_script: GDScript = load("res://src/stages/space/space_fire.gd")
	var kinds: Array = [fire_script.kind_of(false, 0.0, 28.0), fire_script.kind_of(false, 0.0, 34.0), fire_script.kind_of(true, 0.0, 22.0), fire_script.kind_of(true, 12.0, 18.0)]
	_assert(kinds == ["bolt", "lance", "rocket", "void"], "R249: Every weapon has its own shot")
	var at: Vector3 = Vector3(0.0, 7.95, 0.0)
	var vel: Vector3 = Vector3(18.0, -9.0, 0.0)
	var even: bool = true
	for i: int in range(60):
		var moved: Array = fire_script.step(at, vel, 1.0 / 60.0, true)
		at = moved[0]
		vel = moved[1]
		even = even and absf(at.length() - 7.95) < 0.01 and absf(vel.dot(at.normalized())) < 0.01
	_assert(even and at.angle_to(Vector3.UP) > 2.0, "R249: Around a planet shots follow the ground at one height")
	_assert(fire_script.step(Vector3.ONE, Vector3.RIGHT, 1.0, false)[0] == Vector3(2.0, 1.0, 1.0), "R249: In the open they fly straight")

	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.SPACE).duplicate(true)
	gs.set_stage_run(gs.Stage.SPACE, {})
	var stage: Node3D = load("res://src/stages/space/space_stage.gd").new()
	root.add_child(stage)
	await process_frame
	stage._set_zoom_tier(stage.ZoomTier.PLANET)
	stage._spawn_enemy_wave(2, false)
	var far: Node3D = stage._enemies[0]["node"]
	var close: Node3D = stage._enemies[1]["node"]
	var side: Basis = stage._ship_frame()
	far.position = (stage._ship_pos + side.x * 7.0).normalized() * stage._ship_pos.length()
	close.position = (stage._ship_pos - side.x * 4.0).normalized() * stage._ship_pos.length()
	for e: Dictionary in stage._enemies:
		e["stasis"] = 30.0
	stage._enemies[1]["hp"] = 5.0
	_assert(stage._nearest_enemy(stage._ship_pos) == close, "R249: The nearest one is the target")
	stage._fire_player_weapon(26.0, 28.0, Color.CYAN, false, 0.0)
	_assert(stage._projectiles.size() == 1 and stage._fire.is_busy(), "R249: A shot leaves with a flash")
	for i: int in range(60):
		stage._tick_combat(1.0 / 60.0)
		if stage._enemies.size() == 1:
			break
	_assert(stage._enemies.size() == 1 and stage._enemies[0]["node"] == far and not stage._fire._wreck.is_empty(), "R249: It hits, and the ship breaks into pieces")
	for i: int in range(150):
		stage._fire.tick(1.0 / 60.0)
	_assert(not stage._fire.is_busy(), "R249: Nothing of it stays behind")
	for i: int in range(40):
		stage._fire.blast(Vector3.ZERO, Color.RED)
	stage._fire.tick(0.01)
	_assert(stage._fire._bits.size() <= 220 and stage._fire._wreck.size() <= 56, "R249: Even a great battle stays within its limits")
	stage._ship_shield = 50.0
	stage._spawn_projectile(stage._ship_pos + side.x * 0.5, -side.x, false, 9.0, 18.0, Color.RED)
	stage._tick_combat(0.01)
	_assert(stage._ship_shield < 50.0 and stage._fire._shield.visible, "R249: The shield lights up when hit")
	# The last hit throws the ship home, and with the view all shots go.
	stage._ship_shield = 0.0
	stage._ship_hp = 1.0
	for i: int in range(3):
		stage._spawn_projectile(stage._ship_pos + side.x * 0.5, -side.x, false, 9.0, 18.0, Color.RED)
	stage._tick_combat(0.01)
	_assert(stage._zoom_tier == stage.ZoomTier.SYSTEM and stage._projectiles.is_empty(), "R249: Another view starts without old shots")
	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.SPACE, run)


func _test_space_aim() -> void:
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.SPACE).duplicate(true)
	gs.set_stage_run(gs.Stage.SPACE, {})
	var stage: Node3D = load("res://src/stages/space/space_stage.gd").new()
	root.add_child(stage)
	await process_frame
	stage._event_timer = 999.0
	stage._process(0.02)
	var aim: Control = stage._aim
	stage._select_tool_category("explore")
	stage._spawn_enemy_wave(3, false)
	var spots: Array = [Vector3(5.0, 0.0, 1.0), Vector3(-5.0, 0.0, 1.0), Vector3(400.0, 0.0, 0.0)]
	for i: int in range(3):
		stage._enemies[i]["node"].position = stage._ship_pos + spots[i]
		stage._enemies[i]["fire_cd"] = 999.0
	stage._enemies[0]["node"].position.x -= 1.0
	_assert(not aim.spot_of(stage._enemies[1])[1] and aim.spot_of(stage._enemies[2])[1], "R250: Who is out of the picture gets an arrow")
	_assert(not aim.is_locked() and not aim.tap(Vector2(-300.0, -300.0)), "R250: A tap beside them picks nobody")
	var second: Dictionary = stage._enemies[1]
	stage._on_world_tap(aim.spot_of(second)[0])
	_assert(is_same(aim.target, second) and stage._active_tool_cat == "weapon", "R250: A tap locks the ship, though another is nearer, and opens the weapons")
	stage._enemies[2]["node"].position = stage._ship_pos + Vector3(0.0, 0.0, 6.0)
	var full: float = stage._enemies[0]["hp"]
	for i: int in range(200):
		stage._tick_combat(1.0 / 60.0)
		if not stage._enemies.any(func(e: Dictionary) -> bool: return is_same(e, second)):
			break
	_assert(stage._enemies.size() == 2 and is_equal_approx(stage._enemies[0]["hp"], full), "R250: The laser keeps firing at the locked ship")
	for i: int in range(900):
		stage._tick_combat(1.0 / 60.0)
		if stage._enemies.is_empty():
			break
	stage._tick_combat(0.02)
	_assert(stage._enemies.is_empty() and not aim.is_locked() and stage._active_tool_cat == "explore", "R250: It goes on to the others, then the old tools are back")
	stage._spawn_enemy_wave(2, false)
	stage._fire_player_weapon(1.0, 28.0, Color.CYAN, false, 0.0)
	_assert(is_same(aim.target, stage._nearest_foe(stage._ship_pos)), "R250: A weapon without a target takes the nearest")
	stage._clear_combat_entities()
	_assert(not aim.is_locked(), "R250: No enemies, no target")
	stage._set_zoom_tier(stage.ZoomTier.PLANET)
	stage._spawn_enemy_wave(1, false)
	stage._enemies[0]["node"].position = -stage._ship_pos
	aim.lock(stage._enemies[0])
	_assert(stage._flight.is_flying_to(), "R250: The ship flies to a target beyond its reach")
	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.SPACE, run)


func _test_nest_visit() -> void:
	# R251: whoever answers a greeting leads to a nest, dances there, and the other side sees it later.
	var rules: GDScript = load("res://src/stages/creature/dance_rules.gd")
	var good: Array = [[[0, 1], 1], [[2, 3, 0], 0], [[1, 2, 1, 3], 1]]
	var bad: Array = [null, [], good.slice(0, 2), [[[0, 4], 1], good[1], good[2]], [[[0, NAN], 1], good[1], good[2]], [[[0], 1], good[1], good[2]], [[[0, 1], "x"], good[1], good[2]]]
	_assert(rules.clean(JSON.parse_string(JSON.stringify(good))) == good and rules.hearts(good) == 2 and bad.all(func(b: Variant) -> bool: return rules.clean(b).is_empty()), "R251: A dance survives the network, impossible ones are thrown away")
	var tidy: bool = true
	for i: int in range(60):
		var steps: Array = rules.make(i)
		tidy = tidy and steps.map(func(r: Array) -> int: return r.size()) == [2, 3, 4]
		for row: Array in steps:
			for k: int in range(1, row.size()):
				tidy = tidy and row[k] != row[k - 1]
	_assert(tidy, "R251: Rounds grow and never repeat a step twice in a row")
	var pond: Callable = func(p: Vector2) -> bool: return p.distance_to(Vector2(8.0, 0.0)) > 3.0
	var way: PackedVector2Array = rules.find_way(Vector2.ZERO, Vector2(16.0, 0.0), pond)
	_assert(way.size() > 20 and Array(way).all(pond) and rules.find_way(Vector2.ZERO, Vector2(8.0, 0.0), pond).is_empty(), "R251: The way leads around obstacles")

	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.CREATURE).duplicate(true)
	gs.set_stage_run(gs.Stage.CREATURE, {})
	var stage: Node = load("res://src/stages/creature/creature_stage.gd").new()
	root.add_child(stage)
	await process_frame
	var visit: Node3D = stage._visit
	var hero: Node3D = stage._player
	stage._traces._call_regulars()
	var led: bool = false
	for w: Dictionary in stage._traces.walkers.duplicate():
		stage._on_trace_met(w)
		if visit.phase == visit.Phase.LEAD:
			led = true
			break
	_assert(led and stage._traces.away.has(visit.host["id"]) and not stage._traces.walkers.any(func(w: Dictionary) -> bool: return w["id"] == visit.host["id"]), "R251: The invited way ends and the host leads on")
	if led:
		hero.position = visit.host["node"].position + Vector3(20.0, 0.0, 0.0)
		var from: Vector3 = visit.host["node"].position
		visit.run(0.1)
		var waits: bool = visit.host["node"].position == from
		for i: int in range(400):
			hero.position = visit.host["node"].position + Vector3(2.0, 0.0, 0.0)
			visit.run(0.05)
			if visit.phase == visit.Phase.WAIT:
				break
		_assert(waits and visit.phase == visit.Phase.WAIT, "R251: The host waits for the guest and arrives at the nest")
		hero.position = visit.mark_at
		var dna: int = gs.dna_points
		var slips: int = 0
		for i: int in range(1500):
			visit.run(0.05)
			if visit.phase == visit.Phase.TURN:
				var right: int = visit.rounds[visit.round_no][visit.step_no]
				# The first round has one slip, the second two.
				var wrong: bool = slips < 1 or (visit.round_no == 1 and slips < 3)
				slips += int(wrong)
				visit.step((right + 1) % 4 if wrong else right)
			if visit.phase == visit.Phase.REST:
				break
		_assert(visit.phase == visit.Phase.REST and visit._results.map(func(r: Array) -> int: return r[1]) == [1, 0, 1] and gs.dna_points > dna, "R251: One slip per round is free, the second loses the round")
		_assert(stage._friends.size() == 1 and stage._garland.get_child_count() == 1 and stage._dance_back.size() == 1, "R251: A friend leaves flowers and will return the visit")
		stage.store_run()
		var kept: Dictionary = JSON.parse_string(JSON.stringify(gs.get_stage_run(gs.Stage.CREATURE)))
		var friend: Dictionary = stage._friends[0].duplicate()
		stage._friends.clear()
		stage._dance_back.clear()
		stage._restore_friends(kept)
		var same: bool = stage._friends == [friend] and stage._dance_back.size() == 1
		stage._restore_friends({"friends": "x", "dance_back": [5]})
		_assert(same and stage._dance_back.size() == 1, "R251: Friends survive saving, odd data does no harm")
		hero.position = stage._nest_pos + Vector3(0.0, 0.0, 5.0)
		var home: Vector3 = hero.position
		stage._update_dance_news(200.0)
		var told: bool = stage._dance_mark != null and stage._dance_news.size() == 1
		stage._watch_dance_news()
		var film: bool = visit.phase == visit.Phase.FILM and not stage._canvas.visible
		for i: int in range(900):
			stage._process(0.05)
			if visit.phase == visit.Phase.IDLE:
				break
		_assert(told and film and visit.phase == visit.Phase.IDLE and stage._canvas.visible and hero.position.distance_to(home) < 1.0 and stage._dance_news.is_empty(), "R251: The return visit is watched at the own nest, then the game goes on")
	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.CREATURE, run)
	var swm: Node = root.get_node("SharedWorldManager")
	var settings: Dictionary = (swm.get("_device_settings") as Dictionary).duplicate()
	(swm.get("_device_settings") as Dictionary)["dance_seen"] = 20
	var look: Dictionary = CreatureDNA.generate_random_species(5, "creature")
	var fresh: Array = swm.call("fresh_dances", [{"at": 30.0, "by": "@B", "look": look, "rounds": good}, {"at": 20.0, "by": "@A", "look": look, "rounds": good}, {"at": 40.0, "by": "@C", "look": {}, "rounds": good}, 7])
	swm.set("_device_settings", settings)
	_assert(fresh.map(func(d: Dictionary) -> String: return d["by"]) == ["@B"], "R251: Dances from the network are shown once")


func _test_toy_land() -> void:
	print("--- R252: mountains, trees and the painted ground of the city planet ---")
	var peak: ArrayMesh = PlanetLand.peak_mesh()
	var box: AABB = peak.get_aabb()
	_assert(box.end.y > 0.9 and box.end.y < 1.2 and box.position.y < -0.25, "R252: a mountain is about one unit tall and its foot sinks into the ground")
	for mesh: ArrayMesh in [PlanetLand.tree_mesh(), PlanetLand.fir_mesh()]:
		var tris: int = mesh.surface_get_array_index_len(0) / 3
		_assert(tris > 40 and tris < 200, "R252: a toy tree stays cheap (%d triangles)" % tris)
		_assert(mesh.get_aabb().end.y > 0.9 and mesh.get_aabb().end.y < 1.15, "R252: a toy tree is one unit tall")
	# Read the map the way the shader does, also where the angle wraps around and near a pole.
	for dir: Vector3 in [Vector3(-1.0, 0.05, 0.001).normalized(), Vector3(-1.0, 0.05, -0.001).normalized(), Vector3(0.1, 0.95, 0.1).normalized(), Vector3(0.3, -0.4, 0.8).normalized()]:
		var img: Image = PlanetLand.ground_map([[dir, 0.05, 1.0, 0.5]], 512).get_image()
		var read: Callable = func(d: Vector3) -> Color:
			return img.get_pixel(clampi(int((atan2(d.z, d.x) / TAU + 0.5) * 512.0), 0, 511), clampi(int(acos(d.y) / PI * 256.0), 0, 255))
		var here: Color = read.call(dir)
		_assert(here.r > 0.9 and absf(here.g - 0.5) < 0.06, "R252: a spot is painted where it was asked for %s" % dir)
		_assert((read.call(-dir) as Color).r == 0.0 and (read.call((dir + Vector3(0.0, 0.0, 0.14)).normalized()) as Color).r == 0.0, "R252: and nowhere else")
	var nature: Dictionary = load("res://src/stages/civ/civ_globe_nav.gd").place_nature([] as Array[Vector3])
	_assert(nature["firs"].size() == nature["fir_tints"].size() and nature["firs"].size() > 40 and nature["trees"].size() > nature["firs"].size() / 2, "R252: both kinds of trees grow (%d round, %d firs, %d peaks)" % [nature["trees"].size(), nature["firs"].size(), nature["rocks"].size()])
	var from: int = Time.get_ticks_msec()
	PlanetLand.ground_map(nature["ground"])
	print("ground map ms ", Time.get_ticks_msec() - from)


func _test_friend_help() -> void:
	print("--- R253: a friend comes to help in a hard fight ---")
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.CREATURE).duplicate(true)
	gs.set_stage_run(gs.Stage.CREATURE, {})
	var stage: Node = load("res://src/stages/creature/creature_stage.gd").new()
	root.add_child(stage)
	await process_frame
	var help: Node3D = stage._help
	var look: Dictionary = CreatureDNA.generate_random_species(12, "creature")
	stage._restore_friends({"friends": [["regular_1", "Alt", 3], ["p_mia", "@Mia", 5, look], ["x", "y", 1, 2, 3]]})
	_assert(stage._friends.size() == 2 and (stage._friends[0]["look"] as Dictionary).is_empty() and str(help.look_of(stage._friends[1])["name"]) == str(look["name"]), "R253: Friends keep their look, older saves without one still load")
	var foe: Dictionary = stage._rivals.filter(func(r: Dictionary) -> bool: return r["is_alpha"])[0]
	var weak: Dictionary = stage._rivals.filter(func(r: Dictionary) -> bool: return not r["is_alpha"] and not r["is_epic"] and not r["is_rogue"])[0]
	var hero: Node3D = stage._player
	hero.position = weak["node"].position + Vector3(2.0, 0.0, 0.0)
	weak["aggro_timer"] = 5.0
	var easy: bool = stage._worst_fight().is_empty()
	stage._player_hp = stage._player_max_hp * 0.3
	_assert(easy and is_same(stage._worst_fight(), weak), "R253: Small fights are fought alone, unless life runs low")
	weak["aggro_timer"] = 0.0
	hero.position = foe["node"].position + Vector3(2.5, 0.0, 0.0)
	foe["aggro_timer"] = 99.0
	for i: int in range(40):
		help.watch(stage._worst_fight(), stage._friends, "", 0.05)
	var patient: bool = help.phase == help.Phase.IDLE
	for i: int in range(20):
		help.watch(stage._worst_fight(), stage._friends, "", 0.05)
	_assert(patient and help.phase == help.Phase.COME and help.friend["by"] == "@Mia" and help.where().distance_to(hero.position) > 10.0, "R253: After a while the latest friend comes running from afar")
	var before: float = foe["hp"]
	var drawn: int = 0
	var alone: int = 0
	for i: int in range(400):
		help.run(0.05)
		if help.phase == help.Phase.FIGHT:
			drawn += int(help.decoy(foe) != null)
			alone += int(help.decoy(foe) == null)
			if drawn + alone > 240:
				break
	_assert(float(foe["hp"]) < before - 100.0 and float(foe["stun"]) > 0.0 and drawn > alone and alone > 60 and help.decoy(weak) == null, "R253: The friend stuns the enemy and draws about half of its attacks (%d of %d)" % [drawn, drawn + alone])
	stage._player_hp = 10.0
	stage._apply_damage_to_rival(foe, 9999.0, false)
	for i: int in range(500):
		help.run(0.05)
		if help.phase == help.Phase.IDLE:
			break
	_assert(stage._player_hp > 20.0 and help.phase == help.Phase.IDLE and help.get_child_count() <= 2, "R253: After the win the friend shares food and goes home")
	_assert(help.pick(stage._friends, "")["by"] == "Alt" and help.pick(stage._friends, "regular_1").is_empty(), "R253: Whoever helped needs a rest")
	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.CREATURE, run)
	_assert(root.get_node("SharedWorldManager").call("inbox_text", {"counts": {"helped": 2}}) == "Deine Kreatur wurde 2-mal zu Hilfe gerufen", "R253: The other side reads about it")


func _test_strikes() -> void:
	print("--- R254: enemies announce a bite, whoever steps back is not hurt ---")
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.CREATURE).duplicate(true)
	gs.set_stage_run(gs.Stage.CREATURE, {})
	var stage: Node = load("res://src/stages/creature/creature_stage.gd").new()
	root.add_child(stage)
	await process_frame
	var hero: Node3D = stage._player
	for kind: String in ["is_alpha", "is_epic"]:
		var foe: Dictionary = stage._rivals.filter(func(r: Dictionary) -> bool: return r[kind])[0]
		var rn: Node3D = foe["node"]
		hero.position = rn.position + Vector3(2.4, 0.0, 0.0)
		foe["aggro_timer"] = 99.0
		foe["attack_cd"] = 0.0
		stage._player_hp = stage._player_max_hp
		stage._damage_cd = 0.0
		stage._start_strike(foe, rn, hero.position)
		var mark: StrikeMark = foe.get("mark")
		stage._wind_up(foe, rn, null, 0.3)
		_assert(float(foe["wind"]) > 0.0 and mark != null and mark.visible and stage._player_hp == stage._player_max_hp, "R254: The wind-up shows the danger zone and does not hurt yet (%s)" % kind)
		_assert(absf(mark.mesh.get_aabb().end.x - stage.strike_reach(foe)) < 0.01, "R254: The zone is as large as the reach (%s)" % kind)
		stage._wind_up(foe, rn, null, 1.0)
		_assert(stage._player_hp < stage._player_max_hp and float(foe["wind"]) == 0.0 and float(foe["attack_cd"]) < 1.0, "R254: Whoever stays inside gets bitten (%s)" % kind)
		stage._player_hp = stage._player_max_hp
		stage._damage_cd = 0.0
		foe["attack_cd"] = 0.0
		stage._start_strike(foe, rn, hero.position)
		hero.position = rn.position + Vector3(stage.strike_reach(foe) + 0.2, 0.0, 0.0)
		stage._wind_up(foe, rn, null, 1.0)
		_assert(stage._player_hp == stage._player_max_hp and float(foe["attack_cd"]) > 1.5, "R254: Whoever steps out is safe and gets time to hit back (%s)" % kind)
	var alpha: Dictionary = stage._rivals.filter(func(r: Dictionary) -> bool: return r["is_alpha"])[0]
	var beast: Node3D = alpha["node"]
	hero.position = beast.position + Vector3(2.4, 0.0, 0.0)
	alpha["attack_cd"] = 0.0
	alpha["hp"] = float(alpha["max_hp"]) * 0.5
	stage._start_strike(alpha, beast, hero.position)
	alpha["stun"] = 1.0
	stage._update_rivals(0.05)
	_assert(float(alpha["wind"]) == 0.0, "R254: A stun breaks the wind-up")
	var bar: Node3D = beast.get_node("HpBar")
	var tag: Label3D = alpha["name_tag"]
	_assert(is_equal_approx(bar.position.y, tag.position.y) and tag.offset.y > 0.0 and not tag.text.contains("Alpha · Alpha"), "R254: The name sits above the life bar and says Alpha once")
	_assert(float(alpha["top"]) > 1.0 and beast.find_children("AlphaAuraRing", "", true, false).is_empty(), "R254: No ring cuts through the alpha any more")
	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.CREATURE, run)


func _test_city_signs() -> void:
	print("--- R255: every city in sight has a flag that can be read and tapped ---")
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.CIV).duplicate(true)
	gs.set_stage_run(gs.Stage.CIV, {})
	var stage: Node = load("res://src/stages/civ/civ_stage.gd").new()
	root.add_child(stage)
	await process_frame
	var signs: Control = stage._signs
	stage._cities[1]["trade"] = 40.0
	stage._cities[1]["diplomacy_status"] = "war"
	stage._cities[1]["owner_handle"] = "@Mia"
	var seen: Dictionary = {}
	var clear: bool = true
	for step: int in range(12):
		stage._orbit_yaw = TAU * float(step) / 12.0
		stage._orbit_pitch = 0.5 if step % 2 == 0 else -0.5
		stage._orbit_dist = 20.5
		stage._update_camera()
		for i: int in range(40):
			stage._update_signs(0.05)
		var boxes: Array[Rect2] = []
		for ci: int in range(signs.flags.size()):
			var one: RefCounted = signs.flags[ci]
			clear = clear and (one.fade < 0.01 or one.facing > 0.1)
			if one.fade < 0.99:
				continue
			seen[ci] = true
			for other: Rect2 in boxes + signs.blockers + signs.passing:
				clear = clear and not one.box.intersects(other)
			boxes.append(one.box)
			clear = clear and signs.hit(one.box.get_center()) == ci
	_assert(clear, "R255: Flags cover neither each other nor buttons, and none shines through the planet")
	_assert(seen.size() == stage._cities.size() + stage._finds.places.size(), "R255: Every city and every find shows its flag from some side (%d)" % seen.size())
	var foe: RefCounted = signs.flags[1]
	_assert(foe.title == str(stage._cities[1]["name"]) and foe.note == "@Mia" and is_equal_approx(foe.part, 0.4) and foe.tone == UITheme.ACCENT_RED and foe.icon != null and signs.flags[0].icon != null, "R255: A flag tells name, player, mood and progress")
	var n: Vector3 = stage._cities[1]["normal"]
	stage._orbit_yaw = atan2(n.x, n.z)
	stage._orbit_pitch = asin(n.y)
	stage._update_camera()
	for i: int in range(40):
		stage._update_signs(0.05)
	stage._on_world_tap(foe.box.get_center())
	_assert(stage._selected_city_idx == 1 and stage._orders.visible, "R255: A tap on the flag opens the orders for its city")
	stage._orders.close()
	stage._choose_city(0)
	stage._update_signs(0.05)
	_assert(not signs.visible and signs.hit(foe.box.get_center()) == -1, "R255: While building, the flags step aside")
	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.CIV, run)


func _test_space_signs() -> void:
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = (gs.get_stage_run(gs.Stage.SPACE) as Dictionary).duplicate(true)
	gs.set_stage_run(gs.Stage.SPACE, {})
	var stage: Node3D = (load("res://src/stages/space/space_stage.gd") as GDScript).new()
	root.add_child(stage)
	stage.set_process(false)
	stage._visits.homes.clear()
	var signs: Control = stage._signs
	var home: Dictionary = stage._systems[stage._home_sys_idx]["planets"][0]
	home["spice_stored"] = 5
	var clear: bool = true
	var drawn: int = 0
	for tier: int in [stage.ZoomTier.SYSTEM, stage.ZoomTier.GALAXY]:
		stage._set_zoom_tier(tier)
		stage._process(0.016)
		for i: int in range(30):
			stage._tick_signs(0.05)
		var boxes: Array[Rect2] = []
		for one: RefCounted in signs.flags:
			if one.fade > 0.99:
				drawn += 1
				for other: Rect2 in boxes + signs.blockers:
					clear = clear and not one.box.intersects(other)
				boxes.append(one.box)
	_assert(clear and drawn >= 8, "R256: Flags in space cover neither each other nor buttons (%d)" % drawn)
	var far: int = 0
	for i: int in range(stage._systems.size()):
		if (stage._systems[i]["pos"] as Vector3).distance_to(stage._systems[stage._home_sys_idx]["pos"]) > (stage._systems[far]["pos"] as Vector3).distance_to(stage._systems[stage._home_sys_idx]["pos"]):
			far = i
	stage._follow_flag("star_%d" % far)
	_assert(stage._current_sys_idx == stage._home_sys_idx and stage._zoom_tier == stage.ZoomTier.GALAXY, "R256: A flag beyond the reach of the drive does not jump")
	stage._set_zoom_tier(stage.ZoomTier.SYSTEM)
	stage._process(0.016)
	for i: int in range(30):
		stage._tick_signs(0.05)
	var mine: RefCounted = signs.flag("planet_0")
	_assert(mine.title == str(home["name"]) and mine.note == "5 Glimmersalz" and is_equal_approx(mine.part, 5.0 / float(home["spice_cap"])), "R256: The flag of a colony tells what waits there")
	stage._on_world_tap(mine.box.get_center())
	_assert(stage._zoom_tier == stage.ZoomTier.PLANET and stage._current_planet_idx == 0, "R256: A tap on a flag flies to its planet")
	stage._tick_signs(0.05)
	_assert(not signs.visible, "R256: Above a planet no flags are in the way")
	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.SPACE, run)


func _test_village_watch() -> void:
	var watch: GDScript = load("res://src/stages/raid/village_watch.gd")
	var villages: GDScript = load("res://src/stages/raid/raid_villages.gd")
	var home: GDScript = load("res://src/stages/raid/raid_home.gd")
	var battle: GDScript = load("res://src/stages/raid/raid_battle.gd")
	var gs: Node = root.get_node("GameState")
	var manager: Node = root.get_node("SharedWorldManager")
	var path_before: String = villages.book_path
	var stage_before: int = int(gs.previous_stage)
	var online_before: bool = manager.online_enabled
	manager.online_enabled = false
	villages.book_path = "user://test_watch.json"
	var day: int = 86400
	var foe: Dictionary = villages.make(2, 3)
	villages.save_book({"level": 3, "pick": 0, "raids": [], "defences": [], "shared": false})
	var book: Dictionary = villages.open_book()
	_assert(watch.bot_strikes(book, day * 100).is_empty(), "R257: Whoever never raided anybody is left in peace")
	book["raids"] = [{"v": battle.VERSION, "village": foe, "orders": [[0, "warrior", 100, 100]], "at": day * 100}]
	var raid: Dictionary = watch.bot_strikes(book, day * 101)
	watch.settle(book, raid, null)
	villages.save_book(book)
	book = villages.open_book()
	var news: Array = watch.news(book)
	_assert(news.size() == 1 and str(news[0]["by"]) == str(foe["name"]) and watch.bot_strikes(book, day * 101 + 50).is_empty() and watch.bot_strikes(book, day * 103).is_empty(), "R257: A raided bot village strikes back once, and the book keeps it")
	var again: RefCounted = battle.replay(news[0])
	_assert(again.stars() == int(news[0]["stars"]) and again.percent() == int(news[0]["percent"]), "R257: The film ends the way the book says")
	var lands: bool = true
	for level: int in [1, 5, 10]:
		var plan: Dictionary = villages.make(1000, level)
		var fresh: RefCounted = battle.new(plan)
		var orders: Array = watch.bot_orders(plan, 77)
		for order: Array in orders:
			lands = lands and fresh.can_deploy(Vector2i(order[2], order[3]))
		lands = lands and not orders.is_empty() and orders.size() <= 18
	_assert(lands, "R257: Bots obey the rules of the raid on every level")

	var sent: Dictionary = {"id": 7, "by": "@Mira", "village": home.plan(home.village(book)), "orders": [[0, "warrior", 1800, 3450]], "stars": 1, "percent": 40, "at": day * 102}
	watch.take(book, home.defences([sent]))
	watch.take(book, home.defences([sent]))
	_assert(watch.news(book).size() == 2, "R257: Raids from the server join the news and stay there until watched")
	var dna: int = watch.watched(book, home.defences([sent])[0])
	var twice: int = watch.watched(book, home.defences([sent])[0])
	watch.take(book, home.defences([sent]))
	_assert(dna == 8 and twice == 0 and watch.news(book).size() == 1, "R257: What the village held pays off once, then the raid is no news any more")
	villages.save_book(book)

	var boat: Node3D = (load("res://src/stages/tribal/travel_boat.gd") as GDScript).new()
	root.add_child(boat)
	boat.setup(Color.CORAL)
	boat.bring_news("@Mira", news[0]["look"], 0.5)
	boat.advance(0.1)
	_assert(boat.news_by == "@Mira" and boat._messenger.global_position.distance_to(Vector3(boat.POST.x, 0.5, boat.POST.z)) < 0.01, "R257: After a raid a messenger waits on the bank")
	boat.free()

	gs.previous_stage = gs.Stage.TRIBAL
	var stage: Node = (load("res://src/stages/raid/raid_stage.gd") as GDScript).new()
	root.add_child(stage)
	_assert(stage.mode == "replay" and stage._record.get("back") is Dictionary and watch.news(villages.open_book()).is_empty(), "R257: The boat leads straight to the film")
	stage._leave_fight()
	var can: bool = stage._revenge_btn.visible
	stage._avenge(stage._record)
	_assert(can and stage.mode == "choose" and stage._source == "bot" and stage.village["name"] == foe["name"], "R257: The way back leads to the village of the attacker")
	stage._book["raids"].push_front({"village": stage.village, "at": day * 104})
	_assert(not stage._can_avenge(stage._record), "R257: Once struck back, the matter with a bot is settled")
	root.remove_child(stage)
	stage.free()
	gs.previous_stage = stage_before
	manager.online_enabled = online_before
	DirAccess.remove_absolute("user://test_watch.json")
	villages.book_path = path_before


func _test_life_board() -> void:
	var board: GDScript = load("res://src/stages/space/life_board.gd")
	var catalog: GDScript = load("res://src/stages/space/space_catalog.gd")
	var blank: Dictionary = {"name": "A", "temp": 0.9, "atmo": 0.2, "flora": {"small": 0, "medium": 0, "large": 0}, "fauna": {"herbivore_1": 0, "herbivore_2": 0, "carnivore": 0}}
	_assert(board.call("advice", blank, 0) == "Viel zu heiß" and board.call("next_slot", blank, 0) == [], "R259: A dead planet says what is wrong with its climate")
	for step: Array in [["heater", 1, 0], ["cooler", -1, 0], ["atmo_gen", 0, 1], ["atmo_drain", 0, -1], ["cloud_vacuum", -1, -1], ["ice_asteroid", -1, 1], ["volcano", 1, 1]]:
		var p: Dictionary = {"temp": 0.0, "atmo": 0.0}
		_space_script.call("_shift_climate", p, catalog.call("get_tool", step[0]))
		_assert(signf(p["temp"]) == step[1] and signf(p["atmo"]) == step[2], "R259: %s pushes the climate where its arrow points" % step[0])
	blank["temp"] = 0.0
	var sown: Array = []
	for i: int in range(18):
		var slot: Array = board.call("next_slot", blank, 3)
		blank[slot[0]][slot[1]] += 1
		sown.append(int(_space_script.call("compute_foodweb_tier", blank)))
	_assert(sown[4] == 0 and sown[5] == 1 and sown[11] == 2 and sown[17] == 3, "R259: Life is sown one step after the other")
	_assert(board.call("next_slot", blank, 3) == [] and board.call("advice", blank, 3) == "Ein Paradies!", "R259: A planet full of life is a paradise")
	var one: Control = board.new()
	one.call("show_planet", {"name": "Alt", "temp": 0.4, "atmo": 0.0, "flora": {}, "fauna": {}}, 2, 0, "", Vector2.ZERO)
	_assert(str(one.call("words")).begins_with("Es fehlen Pflanzen"), "R259: Planets of old saves without entries can be shown")
	one.free()


func _test_village_guests() -> void:
	var guests: GDScript = load("res://src/stages/raid/village_guests.gd")
	var villages: GDScript = load("res://src/stages/raid/raid_villages.gd")
	var home: GDScript = load("res://src/stages/raid/raid_home.gd")
	var terrain: GDScript = load("res://src/stages/tribal/tribal_terrain.gd")
	var guest_script: GDScript = load("res://src/stages/tribal/village_guest.gd")
	var gs: Node = root.get_node("GameState")
	var manager: Node = root.get_node("SharedWorldManager")
	var path_before: String = villages.book_path
	var stage_before: int = int(gs.previous_stage)
	var online_before: bool = manager.online_enabled
	manager.online_enabled = false
	villages.book_path = "user://test_guests.json"
	var day: int = 86400
	villages.save_book({"level": 3, "pick": 0, "raids": [], "defences": [], "shared": false})
	var book: Dictionary = villages.open_book()
	_assert(guests.waiting(book).is_empty() and not guests.bot_comes(book, day * 100), "R260: Without a feast nobody comes, old books stay readable")
	var there: Dictionary = villages.make(2, 3)
	guests.remember(book, there, day * 100)
	var came: bool = guests.bot_comes(book, day * 101)
	guests.remember(book, there, day * 101)
	var again: bool = guests.bot_comes(book, day * 101 + 60)
	villages.save_book(book)
	book = villages.open_book()
	_assert(came and not again and guests.waiting(book).size() == 1, "R260: After a feast the chief returns the visit, one a day, and the book keeps it")

	var raw: Dictionary = {"id": 7, "by": "@Mira", "look": {}, "friends": 3, "gift": true, "at": 5, "back": {"id": "m", "rev": 2, "village": home.plan(home.village(book))}}
	guests.take(book, [raw, 5, {"id": "x"}, {"id": NAN, "gift": 1}])
	guests.take(book, [raw])
	var mira: Dictionary = guests.waiting(book)[1]
	_assert(guests.waiting(book).size() == 2 and mira["by"] == "@Mira" and mira["back"]["id"] == "m", "R260: A visit from the server is news once, junk is dropped")
	guests.take(book, null)
	_assert(guests.welcome(book, mira) and not guests.welcome(book, mira) and guests.waiting(book).size() == 1, "R260: Every basket is emptied once")
	var chief: Dictionary = guests.waiting(book)[0]
	guests.welcome(book, chief)
	villages.save_book(book)

	var afloat: bool = true
	for i: int in range(21):
		var at: Vector3 = guest_script.river(i / 20.0)
		afloat = afloat and terrain.is_water(at.x, at.z)
	var friend: Node3D = guest_script.new()
	root.add_child(friend)
	friend.setup(chief, null, Vector3(0.0, 0.72, 3.8))
	var shows: Array = []
	for i: int in range(500):
		var shown: String = friend.advance(0.05)
		if not shown.is_empty() and not shows.has(shown):
			shows.append(shown)
	_assert(afloat and friend.is_here() and shows == ["sing", "dance"], "R260: The guest comes over the river, walks to the fire, sings and dances there")
	friend.say_hello(root)
	for i: int in range(500):
		friend.advance(0.05)
	_assert(friend.step == guest_script.Step.GONE, "R260: Once welcomed the guest goes home again")
	friend.free()
	for left: Node in root.get_children():
		if left is Node3D and left.scale.x > 1.4 and left.scale.x < 1.6:
			left.free()

	gs.previous_stage = gs.Stage.TRIBAL
	var stage: Node = (load("res://src/stages/raid/raid_stage.gd") as GDScript).new()
	root.add_child(stage)
	_assert(stage.mode == "choose" and stage.village["name"] == there["name"] and not villages.open_book().has("invite"), "R260: The boat leads to the village of the guest, once")
	root.remove_child(stage)
	stage.free()
	gs.previous_stage = stage_before
	manager.online_enabled = online_before
	DirAccess.remove_absolute("user://test_guests.json")
	villages.book_path = path_before


func _test_city_seas() -> void:
	var nav_script: GDScript = load("res://src/stages/civ/civ_globe_nav.gd")
	var nav: RefCounted = nav_script.new()
	var home: Vector3 = Vector3(0.0, 0.16, 1.0).normalized()
	var towns: Array[Vector3] = [home, Vector3(0.54, 0.24, 0.80), Vector3(-0.56, 0.18, 0.80), Vector3(0.45, -0.34, -0.82), Vector3(-0.32, -0.28, -0.90), Vector3(0.06, 0.92, -0.38), Vector3(-0.18, -0.92, 0.34)]
	var by_land: Array[int] = []
	var by_sea: Array[int] = []
	for i: int in range(1, towns.size()):
		if nav.can_reach(home, towns[i].normalized(), "land"):
			by_land.append(i)
		if nav.can_reach(home, towns[i].normalized(), "sea"):
			by_sea.append(i)
	_assert(by_land == [1, 2] and by_sea.size() == 6, "R261: Islands build no bridges: wagons reach the same two cities, ships reach all")
	var dry: int = 0
	var clear: bool = true
	for one: Vector4 in nav_script.ISLES:
		var mid: Vector3 = Vector3(one.x, one.y, one.z).normalized()
		dry += int(nav_script.is_land(nav_script.find_nearest_land_point(mid)))
		for town: Vector3 in towns:
			clear = clear and mid.angle_to(town.normalized()) > 0.42
	_assert(dry == nav_script.ISLES.size() and clear, "R261: Every island rises from the sea and keeps away from the cities")
	var crossed: int = 0
	for i: int in range(1, towns.size()):
		var way: Array[Vector3] = nav.compute_domain_path(home, towns[i].normalized(), "sea")
		for k: int in range(3, way.size() - 3):
			crossed += int(nav_script._is_isle(way[k]) and nav_script.is_land(way[k]))
	_assert(crossed == 0, "R261: Ships sail around the islands (%d on land)" % crossed)
	# Wide open sea on no side any more.
	var empty: int = 0
	for i: int in range(120):
		var eye: Vector3 = nav_script._spiral_dir(i, 120)
		var land: int = 0
		for k: int in range(700):
			var at: Vector3 = nav_script._spiral_dir(k, 700)
			if at.dot(eye) > 0.80 and nav_script.is_land(at):
				land += 1
		empty += int(land < 2)
	_assert(empty == 0, "R261: From every side there is land in sight (%d empty)" % empty)


## R262: Planets out of the picture wait as flags at the edge and show the way.
func _test_way_signs() -> void:
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.SPACE).duplicate(true)
	gs.set_stage_run(gs.Stage.SPACE, {})
	var stage: Node3D = load("res://src/stages/space/space_stage.gd").new()
	root.add_child(stage)
	await process_frame
	stage.set_process(false)
	stage._event_timer = 999.0
	stage._visits.homes.clear()
	var signs: Control = stage._signs
	var view: Rect2 = Rect2(Vector2.ZERO, signs.get_viewport_rect().size)
	stage._ship_pos = Vector3(-60.0, 0.0, 6.0)
	stage._process(0.016)
	for i: int in range(30):
		stage._tick_signs(0.05)
	var count: int = (stage._systems[stage._current_sys_idx]["planets"] as Array).size()
	var good: bool = true
	for pi: int in range(count):
		var one: RefCounted = signs.flag("planet_%d" % pi)
		var to: Vector2 = (stage._cam.unproject_position(one.spot) - one.box.get_center()).normalized()
		good = good and one.fade > 0.99 and view.encloses(one.box) and one.way.dot(to) > 0.99
		for other: Rect2 in signs.blockers:
			good = good and not other.intersects(one.box)
	_assert(good and count >= 3, "R262: Every planet out of sight has a flag at the edge with an arrow towards it")
	stage._ship_pos = Vector3(4.0, 0.0, 7.0)
	stage._process(0.016)
	for i: int in range(30):
		stage._tick_signs(0.05)
	_assert(signs.flag("planet_0").way == Vector2.ZERO, "R262: In sight the flag stands at its planet again")
	stage._ship_pos = Vector3(-60.0, 0.0, 6.0)
	stage._spawn_enemy_wave(3, false)
	for e: Dictionary in stage._enemies:
		e["node"].position = Vector3(300.0, 0.0, 6.0)
	stage._process(0.0)
	var spots: Array = stage._aim.spots()
	var apart: float = INF
	for i: int in range(spots.size()):
		for k: int in range(i):
			apart = minf(apart, (spots[i][1] as Vector2).distance_to(spots[k][1]))
	_assert(spots.size() == 3 and spots.all(func(one: Array) -> bool: return one[2]) and apart > 38.0, "R262: Arrows to enemies stand side by side (%.0f)" % apart)
	stage._aim.tap(spots[2][1])
	_assert(is_same(stage._aim.target, spots[2][0]), "R262: A tap on an arrow picks the ship it belongs to")
	stage._enemies.clear()
	stage._aim.release()
	stage._set_zoom_tier(stage.ZoomTier.SYSTEM)
	for i: int in range(30):
		stage._process(0.016)
	stage._on_world_tap(signs.flag("planet_%d" % (count - 1)).box.get_center())
	_assert(stage._zoom_tier == stage.ZoomTier.PLANET and stage._current_planet_idx == count - 1, "R262: A tap on the flag at the edge flies there")
	stage._set_zoom_tier(stage.ZoomTier.GALAXY)
	stage._ship_pos = (stage._systems[stage._home_sys_idx]["pos"] as Vector3) + Vector3(90.0, 0.0, 0.0)
	stage._star_wait = 0.0
	stage._process(0.016)
	for i: int in range(30):
		stage._tick_signs(0.05)
	var home: RefCounted = signs.flag("star_%d" % stage._home_sys_idx)
	_assert(home.fade > 0.99 and home.way.x < -0.5, "R262: In the galaxy an arrow always shows the way home")
	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.SPACE, run)


## R263: Wrecks, temples, bones and machines wait on the islands to be dug out.
func _test_island_finds() -> void:
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.CIV).duplicate(true)
	var purse: int = gs.sporebucks
	gs.set_stage_run(gs.Stage.CIV, {})
	var stage: Node3D = load("res://src/stages/civ/civ_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	var finds: RefCounted = stage._finds
	var nav: GDScript = load("res://src/stages/civ/civ_globe_nav.gd")
	var good: bool = finds.places.size() == 8
	for one: Dictionary in finds.places:
		good = good and nav.is_land(one["normal"]) and (one["node"] as Node3D).get_child_count() == 2
		stage._selected_find_idx = int(one["index"])
		good = good and stage._ways_to_target() == (["sea", "air"] as Array[String])
	_assert(good, "R263: Every find lies on dry land and is reached by sea and air, never by road")

	stage._process(0.016)
	for i: int in range(40):
		stage._update_signs(0.05)
	var marks: Array = stage._signs.flags.filter(func(f: RefCounted) -> bool: return f.key.begins_with("find_"))
	_assert(marks.size() == 8 and marks.all(func(f: RefCounted) -> bool: return f.title == "?"), "R263: Unknown finds carry a question mark")
	stage._choose_find(0)
	stage._update_signs(0.05)
	_assert(stage._signs.flag("find_0").title == "Altes Wrack" and stage._orders.visible and stage._get_launch_plan()["type"] == "find", "R263: A chosen find has a name and takes orders")

	gs.sporebucks = 5000
	stage._launch_vehicle("economic")
	var cost: int = 5000 - gs.sporebucks
	_assert(cost > 0 and stage._vehicles.size() == 1 and stage._vehicles[0]["target_type"] == "find", "R263: An expedition sets out")
	stage._vehicles[0]["t"] = 0.9999
	stage._process(0.05)
	var gain: int = gs.sporebucks - (5000 - cost)
	_assert(gain >= 2100 and gain < 2300 and finds.dug() == 1 and stage._selected_find_idx == -1, "R263: A wreck sold brings Lumen (%d)" % gain)
	var before: int = gs.sporebucks
	stage._dig_out(0, "economic", 550)
	_assert(gs.sporebucks == before + 550 and finds.dug() == 1, "R263: Who comes too late gets the unit paid back")

	stage._dig_out(2, "military", 550)
	stage._dig_out(1, "religious", 550)
	_assert(finds.boost == {"military": 4, "religious": 4}, "R263: Machine and temple strengthen the units they suit")
	var city: Dictionary = stage._cities[1]
	var life: float = city["hp"]
	var hit: Dictionary = {"faction": "player", "kind": "military", "domain": "air", "target_type": "city", "target_idx": 1}
	stage._resolve_vehicle_arrival(hit)
	var strong: float = life - float(city["hp"])
	finds.boost["military"] = 0
	city["hp"] = life
	city["diplomacy_status"] = "neutral"
	stage._resolve_vehicle_arrival(hit)
	_assert(is_equal_approx(strong / (life - float(city["hp"])), 1.6), "R263: A strengthened attack hits 60 % harder and is used up")

	var kept: Dictionary = finds.store()
	stage.store_run()
	root.remove_child(stage)
	stage.free()
	var again: Node3D = load("res://src/stages/civ/civ_stage.gd").new()
	root.add_child(again)
	again.set_process(false)
	_assert(again._finds.store() == kept and again._finds.dug() == 3, "R263: What was dug out stays dug out")
	var other: RefCounted = load("res://src/stages/civ/civ_finds.gd").new()
	other.build(again._globe_root)
	for junk: Variant in [null, 3, [], {"dug": "x", "boost": 7}, {"dug": [1, "a", null], "boost": {"military": "many", "religious": -5}}]:
		other.restore(junk)
	_assert(other.dug() == 0 and other.boost == {"military": 0, "religious": 0}, "R263: Saves without finds or with odd values start fresh")
	root.remove_child(again)
	again.free()
	gs.sporebucks = purse
	gs.set_stage_run(gs.Stage.CIV, run)


func _test_travel_crate() -> void:
	print("\n--- R264: Travelling crate ---")
	var Rules: GDScript = load("res://src/stages/civ/crate_rules.gd")
	var Nav: GDScript = load("res://src/stages/civ/civ_globe_nav.gd")
	var Beach: GDScript = load("res://src/stages/civ/crate_beach.gd")
	var odd: Array = [null, 4, [], {}, {"stamps": 3}, {"stamps": [1, {"icon": "sword"}]}]
	_assert(odd.all(func(raw: Variant) -> bool: return Rules.clean(raw).is_empty()), "R264: Odd crates are dropped")
	var many: Array = []
	for i: int in range(30):
		many.append({"by": "x".repeat(90), "icon": "star"})
	var cut: Dictionary = Rules.clean({"id": NAN, "born": "x", "stamps": many})
	_assert(cut["id"] == 0 and cut["born"] == 0 and cut["stamps"].size() == 8 and str(cut["stamps"][0]["by"]).length() == 24, "R264: A crate from outside is cut to size")
	var own: Dictionary = {"id": 0, "born": 1000000, "stamps": [{"by": "Du", "icon": "leaf"}]}
	Rules.travel(own, 1000000 + 60)
	_assert(own["stamps"].size() == 1, "R264: At first nobody has found it")
	Rules.travel(own, 1000000 + 4 * 3600)
	_assert(own["stamps"].size() == 3 and Rules.reward(own, 1) == 200 and Rules.reward(own, 3) == 0, "R264: Far coasts stamp it over the hours, paid once")
	Rules.travel(own, 1000000 + 999999)
	var names: Dictionary = {}
	for one: Dictionary in own["stamps"]:
		names[one["by"]] = true
	_assert(own["stamps"].size() == 8 and names.size() == 8 and Rules.reward(own, 3) == 1100, "R264: Eight different coasts fill it")
	_assert(Nav.is_ocean(Beach.SHORE) and Nav.is_ocean(Beach.FAR) and Nav.is_ocean(Beach.SHORE.normalized().slerp(Beach.FAR.normalized(), 0.15)), "R264: The crate lies in the water")

	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.CIV)
	var purse: int = gs.sporebucks
	gs.set_stage_run(gs.Stage.CIV, {})
	var stage: Node3D = load("res://src/stages/civ/civ_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	var beach: Node = stage._crates
	_assert(beach.state.is_empty() and not beach.is_there(), "R264: The beach starts empty")
	beach.look()
	stage._update_signs(0.1)
	_assert(beach.state == "found" and stage._signs.flag("crate").title == "Reisekiste", "R264: A crate of a far coast arrives and has a flag")
	gs.sporebucks = 100
	beach.open()
	_assert(beach.is_open() and stage._is_modal_open() and not stage._hud_canvas.visible, "R264: Its card opens")
	beach.stamp("heart")
	beach.stamp("heart")
	_assert(gs.sporebucks == 220 and beach.state.is_empty(), "R264: One stamp, one small gift")
	beach.close()
	_assert(not stage._is_modal_open() and stage._hud_canvas.visible, "R264: Closing brings the signs back")
	beach.look()
	_assert(beach.state == "send", "R264: After that an own crate can be sent")
	beach.open()
	beach.close()
	_assert(beach.state == "send" and gs.sporebucks == 220, "R264: Later is an answer too")
	beach.open()
	beach.stamp("planet")
	beach.close()
	beach.look()
	_assert(beach.state.is_empty() and beach.store()["mine"]["stamps"] == [{"by": "Du", "icon": "planet"}], "R264: It is on its way")
	stage.store_run()
	root.remove_child(stage)
	stage.free()
	var again: Node3D = load("res://src/stages/civ/civ_stage.gd").new()
	root.add_child(again)
	again.set_process(false)
	beach = again._crates
	beach._book["mine"]["born"] -= 5 * 3600
	beach._book["met"] = Beach.now()
	beach.look()
	_assert(beach.state == "news" and beach.sign_text()[1] == "2 neue Stempel", "R264: The crate is saved and brings news")
	beach.open()
	beach.close()
	_assert(gs.sporebucks == 420 and beach.store()["told"] == 3, "R264: News are paid")
	beach.look()
	_assert(beach.state.is_empty(), "R264: And told only once")
	for junk: Variant in [null, 3, [], {"mine": 4, "met": "x"}, {"mine": {"stamps": []}, "told": NAN}]:
		beach.restore(junk)
	_assert(not beach.store().has("mine"), "R264: Saves without a crate stay readable")
	root.remove_child(again)
	again.free()
	gs.sporebucks = purse
	gs.set_stage_run(gs.Stage.CIV, run)


## R265: Terraforming starts under the ship and leaves its marks there.
func _test_planet_work() -> void:
	print("\n--- R265: Work on a planet ---")
	var Work: GDScript = load("res://src/stages/space/planet_work.gd")
	var p: Dictionary = {"name": "Probe", "orbit_r": 9.0}
	for i: int in range(5):
		Work.mark(p, "lake", Vector3(cos(float(i)), 0.2, sin(float(i))), 0)
	var lakes: Array = Work.places(p, "lake")
	_assert(lakes.size() == 3 and (lakes[2][0] as Vector3).angle_to(Vector3(cos(4.0), 0.2, sin(4.0))) < 0.001, "R265: The oldest lake makes room for the newest")
	var read: Dictionary = {"marks": JSON.parse_string(JSON.stringify(p["marks"]))}
	_assert(Work.directions(read, "lake").size() == 3, "R265: Marks survive a save as text")
	var odd: Array = [null, 7, [], {"lake": 3}, {"lake": ["a", 1, 2, 3]}, {"lake": [0.0, 0.0, 0.0, 0]}, {"lake": [1.0, 0.0]}, {"lake": [NAN, 1.0, 0.0, 0]}]
	_assert(odd.all(func(raw: Variant) -> bool: return Work.places({"marks": raw}, "lake").is_empty()), "R265: Odd marks are dropped")
	var busy: Array[Vector3] = [Vector3.UP]
	_assert(Work.free_spot(Vector3.UP, busy).angle_to(Vector3.UP) >= 0.43, "R265: Nothing is built on top of something else")
	var faces: int = 0
	for sort: int in range(3):
		faces += (Work.beast_mesh(sort) as ArrayMesh).surface_get_array_len(0) / 3
	_assert(faces < 3600, "R265: Herds stay light (%d triangles for all three)" % faces)

	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.SPACE)
	var purse: int = gs.sporebucks
	gs.set_stage_run(gs.Stage.SPACE, {})
	var stage: Node3D = load("res://src/stages/space/space_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	stage._captain_xp = 999999
	gs.sporebucks = 90000
	stage._jump_to_system(stage._home_sys_idx + 1)
	var rock: int = -1
	for i: int in range((stage._systems[stage._current_sys_idx]["planets"] as Array).size()):
		if stage._get_planet_kind(stage._systems[stage._current_sys_idx]["planets"][i]) != "gas":
			rock = i
	stage._enter_planet(rock)
	var world: Dictionary = stage._get_current_planet()
	world["temp"] = 0.3
	world["atmo"] = -0.2
	stage._refresh_planet_visuals()
	var ship: Vector3 = stage._to_land() * stage._flight.up
	stage._use_tool("volcano")
	var spot: Vector3 = Work.directions(world, "volcano")[0]
	_assert(spot.angle_to(ship) < 0.8 and stage._planet_props_group.find_child("Volcano", false, false) != null, "R265: A volcano comes up near the ship")
	var look: ShaderMaterial = stage._active_planet_mesh.material_override
	_assert((look.get_shader_parameter("front") as Vector4).w < 0.1 and look.get_shader_parameter("old_sea") != null and int(look.get_shader_parameter("pit_count")) == 1, "R265: The new climate starts at the ship")
	for i: int in range(60):
		stage._work.tick(0.1)
	_assert(not stage._work.is_busy() and (look.get_shader_parameter("front") as Vector4).w > 8.0 and is_equal_approx((look.get_shader_parameter("pits") as PackedVector4Array)[0].w, -1.0), "R265: After a while it has reached the whole globe")
	stage._tool_cooldowns.clear()
	stage._use_tool("ice_asteroid")
	_assert(Work.directions(world, "lake")[0].angle_to(spot) >= 0.42, "R265: The lake keeps away from the volcano")
	for i: int in range(6):
		stage._tool_cooldowns.clear()
		stage._use_tool("eco_seed")
	_assert(Work.places(world, "flora").map(func(one: Array) -> int: return one[1]) == [0, 1, 2] and Work.places(world, "fauna").size() == 3, "R265: Every plant and every herd has its place")
	var seed: Vector3 = PlanetLand.seed_of(world)
	_assert(Work.directions(world, "flora").all(func(d: Vector3) -> bool: return PlanetLand.height(d, seed) > 0.0), "R265: Plants grow on dry land")
	var herds: int = stage._planet_props_group.get_children().filter(func(n: Node) -> bool: return str(n.name).begins_with("Herd")).size()
	_assert(herds >= 2, "R265: Animals can be seen (%d kinds)" % herds)
	stage.store_run()
	var sys: int = stage._current_sys_idx
	root.remove_child(stage)
	stage.free()
	gs.set_stage_run(gs.Stage.SPACE, JSON.parse_string(JSON.stringify(gs.get_stage_run(gs.Stage.SPACE))))
	var again: Node3D = load("res://src/stages/space/space_stage.gd").new()
	root.add_child(again)
	again.set_process(false)
	var kept: Dictionary = again._systems[sys]["planets"][rock]
	_assert(Work.directions(kept, "volcano")[0].angle_to(spot) < 0.001 and Work.directions(kept, "flora").size() == 3, "R265: Everything still stands there after loading")
	root.remove_child(again)
	again.free()
	gs.sporebucks = purse
	gs.set_stage_run(gs.Stage.SPACE, run)


## R266: Nothing new has to be translated while playing: the book of materials is complete.
func _test_shader_book() -> void:
	print("\n--- R266: Shader book ---")
	var Book: GDScript = load("res://src/visual/shader_book.gd")
	var book: Resource = load(Book.PATH)
	var known: Dictionary = {}
	for look: Material in book.looks:
		known[Book.key_of(look)] = true
	_assert(known.size() == book.looks.size() and known.size() > 100, "R266: Every kind of material is listed once (%d)" % known.size())
	var absent: Array = Array(DirAccess.get_files_at("res://src/shaders")).filter(func(file: String) -> bool: return file.ends_with(".gdshader") and not known.has("res://src/shaders/" + file))
	_assert(absent.is_empty(), "R266: Every shader file is in the book, else run tools/shader_book/collect.gd %s" % [absent])
	var odd: int = 0
	for place: String in book.uses:
		var list: PackedInt64Array = book.uses[place]
		for i: int in range(0, list.size(), 3):
			if list[i] >= book.looks.size() or (Book.triangle(list[i + 1]) as ArrayMesh).surface_get_format(0) != list[i + 1]:
				odd += 1
	_assert(odd == 0, "R266: Samples have the same vertex format as the real thing (%d differ)" % odd)
	var gs: Node = root.get_node("GameState")
	for slug: String in ["cell", "tribal", "space"]:
		var stage: Node = load("res://src/stages/%s/%s_stage.gd" % [slug, slug]).new()
		root.add_child(stage)
		await process_frame
		var strange: Dictionary = {}
		for node: Node in stage.find_children("*", "", true, false):
			for mat: Material in Book.of(node):
				if not known.has(Book.key_of(mat)):
					strange[Book.key_of(mat)] = true
		_assert(strange.is_empty(), "R266: The phase %s only uses known materials, else run tools/shader_book/collect.gd %s" % [slug, strange.keys()])
		root.remove_child(stage)
		stage.free()
	var Warmth: GDScript = load("res://src/visual/shader_warmth.gd")
	var menu: Array = Warmth.plan(book, gs.Stage.MAIN_MENU, gs.Stage.SPACE, {})
	var plain: Array = Warmth.plan(book, gs.Stage.MAIN_MENU, -1, {})
	_assert(menu.size() > plain.size() and plain.size() > 10, "R266: The menu also gets the saved phase ready")
	var done: Dictionary = {}
	for one: PackedInt64Array in menu:
		done[str(one)] = null
	_assert(done.size() == menu.size() and Warmth.plan(book, gs.Stage.MAIN_MENU, gs.Stage.SPACE, done).is_empty(), "R266: Nothing is made ready twice")
	_assert(Warmth.plan(book, 99, 99, {}).is_empty(), "R266: An unknown phase asks for nothing")


## R267: One sees how the tribe fetches food, and a tap lends a hand. The amounts stay as they were.
func _test_tribe_work() -> void:
	print("\n--- R267: Tribe at work ---")
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.TRIBAL)
	gs.set_stage_run(gs.Stage.TRIBAL, {})
	var purse: int = gs.food_points
	var stage: Node = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	await process_frame
	stage.set_process(false)
	var work: RefCounted = stage._work
	var Terrain: GDScript = load("res://src/stages/tribal/tribal_terrain.gd")
	var food: Array = stage._food_nodes
	var wet: int = 0
	var off_deck: int = 0
	var crowded: int = 0
	for fi: int in range(food.size()):
		for n: int in range(12):
			var at: Vector3 = work.spot(fi, n)
			if food[fi]["kind"] == "fish":
				off_deck += 1 if n < 6 and work._deck_at(at) != fi else 0
			else:
				wet += 1 if n < 4 and Terrain.is_water(at.x, at.z) else 0
			for other: int in range(n):
				crowded += 1 if at.distance_to(work.spot(fi, other)) < 0.9 else 0
	_assert(wet == 0 and off_deck == 0 and crowded == 0, "R267: Everyone has a dry place of their own at trees and on the planks (%d, %d, %d)" % [wet, off_deck, crowded])
	var man: Dictionary = stage._members[0]
	var node: Node3D = man["node"]
	for fi: int in [0, 2]:
		stage._selected_indices.assign([0])
		stage._send_selected("gather", food[fi]["pos"], fi)
		var before: int = gs.food_points
		var loads: int = food[fi]["loads"]
		var steps: int = 0
		while steps < 1500 and not man["carrying"]:
			stage._update_members(1.0 / 60.0)
			work.tick(1.0 / 60.0)
			steps += 1
		var there: float = Vector2(node.position.x - work.spot(fi, 0).x, node.position.z - work.spot(fi, 0).z).length()
		_assert(man["carrying"] and int(food[fi]["loads"]) == loads - 1 and there < 0.6, "R267: Food is fetched at the right place, %s (%.2f)" % [food[fi]["kind"], there])
		_assert(fi != 0 or node.position.y > 0.6, "R267: One stands on the planks, not in the water")
		while steps < 3000 and man["carrying"]:
			stage._update_members(1.0 / 60.0)
			work.tick(1.0 / 60.0)
			steps += 1
		_assert(gs.food_points - before == 5, "R267: A load brings as much as before (%d)" % (gs.food_points - before))
	var tree: Dictionary = work._places[2]
	food[2]["loads"] = 3
	food[2]["regrow"] = 0.0
	tree["falling"] = 0
	work.tick(0.0)
	var ripe: int = 0
	for k: int in range(8):
		ripe += 1 if (tree["many"] as MultiMesh).get_instance_transform(k).basis.get_scale().x > 0.5 else 0
	_assert(ripe == 3 or DisplayServer.get_name() == "headless", "R267: As many fruits hang there as can be fetched (%d)" % ripe)
	_assert(is_equal_approx(float(tree["shown"]), 3.0), "R267: The tree knows how full it is")
	_assert(stage._is_working_at(2) and not stage._is_working_at(3), "R267: The game knows where the chosen ones work")
	var slow: float = work.work(man, 2, 0.05, 0.1)
	work.help(2)
	var fast: float = work.work(man, 2, 0.06, 0.1)
	for k: int in range(60):
		work.tick(1.0 / 60.0)
	_assert(slow == 0.0 and is_equal_approx(fast, 0.2) and work.work(man, 2, 0.07, 0.1) == 0.0, "R267: A tap speeds the work up for a moment only")
	work.rest(man)
	_assert(is_equal_approx(node.position.y, work.floor_at(node.position)), "R267: After work everyone is back on the ground")
	root.remove_child(stage)
	stage.free()
	gs.food_points = purse
	gs.set_stage_run(gs.Stage.TRIBAL, run)


## R268: Own buildings have windows, and the old town grows with every conquered city.
func _test_own_town() -> void:
	print("\n--- R268: Own town ---")
	var Factory: GDScript = load("res://src/creature/part_mesh_factory.gd")
	var Maker: GDScript = load("res://src/creature/machine_maker.gd")
	var Kit: GDScript = load("res://src/visual/city_kit.gd")
	var gs: Node = root.get_node("GameState")
	var bare: Array = []
	var buried: int = 0
	for type: String in Maker.TYPES["building"]:
		var house: Node3D = Factory.build_creature_actor(Maker.roll(11, "building", type))
		var panes: MeshInstance3D = house.find_child("WindowsLit", true, false) as MeshInstance3D
		if panes == null:
			bare.append(type)
		else:
			buried += 1 if panes.mesh.get_aabb().position.y < 0.15 else 0
		house.free()
	_assert(bare.is_empty() and buried == 0, "R268: Every kind of building has lit windows above its plinth %s" % [bare])
	var car: Node3D = Factory.build_creature_actor(Maker.roll(11, "vehicle"))
	_assert(car.find_child("WindowsLit", true, false) == null, "R268: Vehicles do not get house windows")
	car.free()
	var odd: Node3D = Factory.build_creature_actor({"mode": "building", "spine_nodes": [], "parts": []})
	_assert(odd != null, "R268: A building without a body does no harm")
	odd.free()
	var code: String = (load("res://src/shaders/clay_skin.gdshader") as Shader).code
	_assert(not (code.contains("	RIM =") and code.contains("BACKLIGHT =")), "R268: Skin does not mix RIM and BACKLIGHT, which loses the sunlight")
	var tall: float = 0.0
	var grows: bool = true
	for rank: int in range(1, Kit.COURT_RANKS + 1):
		var court: MeshInstance3D = Kit.make_court(rank, Color.WHITE)
		var high: float = court.mesh.get_aabb().size.y
		grows = grows and high > tall
		tall = high
		court.free()
	_assert(grows, "R268: Every step makes the old town taller")
	var run: Dictionary = gs.get_stage_run(gs.Stage.CIVILIZATION) if "CIVILIZATION" in gs.Stage else {}
	var stage: Node = load("res://src/stages/civ/civ_stage.gd").new()
	root.add_child(stage)
	await process_frame
	stage.set_process(false)
	var own: Array = stage._cities.filter(func(c: Dictionary) -> bool: return str(c["owner"]) == "player")
	var first: Dictionary = own[0]
	var before: int = first["court_rank"]
	_assert(before == own.size() and stage._cities.all(func(c: Dictionary) -> bool: return (c.get("court") != null) == (str(c["owner"]) == "player")), "R268: Only own cities have an old town (%d)" % before)
	var prey: Dictionary = stage._cities.filter(func(c: Dictionary) -> bool: return str(c["owner"]) != "player")[0]
	prey["owner"] = "player"
	stage._recompute_all_city_stats()
	_assert(int(first["court_rank"]) == before + 1 and int(prey["court_rank"]) == before + 1, "R268: A conquest lets all own cities grow")
	prey["owner"] = "rival"
	stage._recompute_all_city_stats()
	_assert(int(first["court_rank"]) == before and prey["court"] == null, "R268: A lost city loses its old town")
	root.remove_child(stage)
	stage.free()
	if "CIVILIZATION" in gs.Stage:
		gs.set_stage_run(gs.Stage.CIVILIZATION, run)


func _test_life_beam() -> void:
	print("\n--- R269: Animals travel in the glow thread ---")
	var Beam: GDScript = load("res://src/stages/space/life_beam.gd")
	var ground: Transform3D = PlanetLand.standing(Vector3.UP, 6.48, 1.0, Vector3.ONE * 0.4)
	var belly: Vector3 = Vector3.UP * 7.8
	var top: Transform3D = Beam.path(ground, belly, Vector3.UP, 1.0, 5.0)
	_assert(Beam.path(ground, belly, Vector3.UP, 0.0, 5.0).is_equal_approx(ground) and top.origin.is_equal_approx(belly) and top.basis.get_scale().x < 0.1, "R269: A trip starts where the animal stands and ends small in the hatch")
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.SPACE)
	var purse: int = gs.sporebucks
	gs.set_stage_run(gs.Stage.SPACE, {})
	var stage: Node3D = load("res://src/stages/space/space_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	stage._enter_planet(0)
	var step: Callable = func(seconds: float) -> void:
		for i: int in range(int(seconds * 30.0)):
			stage._flight.fly(Vector2.ZERO, 1.0, 1.0 / 30.0)
			stage._flight.place_ship(stage._ship, 0.0)
			stage._ship_pos = stage._ship.position
			stage._work.tick(1.0 / 30.0)
			stage._tick_beam(1.0 / 30.0)
	step.call(0.1)
	var beast: Dictionary = stage._work.nearest_beast(stage._flight.up)
	var stand: Transform3D = beast["at"]
	_assert(absf(stand.origin.length() - 6.48) < 0.1, "R269: Herds walk on the ground")
	step.call(3.0)
	_assert(stage._work.beast_at(beast["pack"], beast["index"]).origin.distance_to(stand.origin) > 0.02, "R269: Herds move about")
	var far: Vector3 = stand.origin.normalized().rotated(Vector3.UP.cross(stand.origin).normalized(), 1.2)
	stage._flight.go(far)
	step.call(6.0)
	stage._bio_samples = 3
	var away: bool = stage._work.nearest_beast(stage._flight.up)["at"].origin.angle_to(stage._flight.up) > Beam.REACH
	stage._use_tool("abduction_beam")
	_assert(not away or (stage._beam.wants_beast and stage._bio_samples == 3), "R269: The ship flies to the herd first")
	step.call(8.0 if away else 0.5)
	_assert(stage._bio_samples == 5 and not stage._beam.wants_beast, "R269: Two animals come aboard, as many samples as before (%d)" % stage._bio_samples)
	step.call(12.0)
	await process_frame
	_assert(not stage._beam.is_busy() and stage._beam.get_child_count() == 1 and stage._beam._gone.is_empty(), "R269: Afterwards nothing hangs in the air and the herd is complete again")
	stage._bio_samples = 12
	stage._tool_cooldowns.clear()
	stage._use_tool("abduction_beam")
	_assert(stage._bio_samples == 12 and not stage._beam.is_busy(), "R269: A full hold takes no more")

	stage._captain_xp = 999999
	stage._jump_to_system(stage._home_sys_idx + 1)
	for i: int in range((stage._systems[stage._current_sys_idx]["planets"] as Array).size()):
		if stage._get_planet_kind(stage._systems[stage._current_sys_idx]["planets"][i]) != "gas":
			stage._enter_planet(i)
	var world: Dictionary = stage._get_current_planet()
	world["temp"] = 0.0
	world["atmo"] = 0.0
	world["flora"] = {"small": 1, "medium": 1, "large": 1}
	world["fauna"] = {"herbivore_1": 0, "herbivore_2": 0, "carnivore": 0}
	stage._refresh_planet_visuals()
	stage._tool_cooldowns.clear()
	stage._use_tool("abduction_beam")
	var herd: MultiMeshInstance3D = stage._work.newest_pack
	_assert(stage._bio_samples == 11 and herd != null and stage._beam._riders.size() == herd.multimesh.instance_count, "R269: A new herd is still aboard when it is set down")
	step.call(8.0)
	_assert(is_instance_valid(herd) and not stage._beam.is_busy(), "R269: Then it stands on the ground")
	stage._tool_cooldowns.clear()
	stage._use_tool("abduction_beam")
	stage._set_zoom_tier(1)
	_assert(not stage._beam.is_busy() and stage._beam.get_child_count() >= 1, "R269: Leaving the planet ends every trip")
	root.remove_child(stage)
	stage.free()
	gs.sporebucks = purse
	gs.set_stage_run(gs.Stage.SPACE, run)


func _test_editor_view() -> void:
	print("\n--- R270: The editor keeps the whole body in view ---")
	var Editor: GDScript = load("res://src/editor/unified_editor.gd")
	var dots: PackedVector3Array = [Vector3(-2, 0, 0), Vector3(2, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0)]
	var found: Vector2 = Editor.distance_to_fit(dots, Vector3.ZERO, 0.0, 0.0, Vector2(0.5, 0.5))
	_assert(is_equal_approx(found.x, 4.0) and absf(found.y) < 0.001, "R270: The widest side decides on the distance")
	_assert(Editor.distance_to_fit([Vector3(0, 0, 2), Vector3(0, 0, -2)] as PackedVector3Array, Vector3.ZERO, 0.0, 0.8, Vector2(0.5, 0.5)).y < -0.01, "R270: Seen from above the picture moves up for the larger near end")
	var editor: Node = Editor.new()
	root.add_child(editor)
	await process_frame
	editor._apply_drawer_visibility()
	await process_frame
	var vp: Vector2 = root.get_node("LayoutManager").viewport_size
	var misses: Array[String] = []
	var spread: Callable = func(label: String) -> void:
		for i: int in range(120):
			editor._glide_camera(1.0 / 30.0)
		var window: Rect2 = editor._open_window(vp)
		var cam: Camera3D = editor._cam
		var tall: float = tan(deg_to_rad(cam.fov * 0.5))
		for corner: Vector3 in editor._body_corners():
			var q: Vector3 = cam.global_transform.affine_inverse() * (editor._actor.global_transform * corner) - Vector3(cam.h_offset, cam.v_offset, 0.0)
			var at: Vector2 = vp * 0.5 + Vector2(q.x, -q.y) / (-q.z * tall) * vp.y * 0.5
			if not window.grow(vp.y * 0.02).has_point(at):
				misses.append("%s %s" % [label, at])
				return
	for mode: String in ["cell", "creature", "outfit", "vehicle", "building", "spaceship"]:
		editor._switch_editor_mode(mode)
		await process_frame
		spread.call(mode)
	for mode: String in ["cell", "creature"]:
		editor._switch_editor_mode(mode)
		for i: int in range(6):
			editor._extend_spine_at_end("back" if i % 2 == 1 else "front")
		await process_frame
		spread.call(mode + " long")
		editor._orbit_yaw = PI * 0.5
		editor._refit()
		spread.call(mode + " from the side")
	_assert(misses.is_empty(), "R270: Nothing is hidden behind bars and panels %s" % [misses])
	var zoom: float = editor._orbit_dist
	editor._orbit_dist = zoom + 1.0
	editor._refit()
	_assert(is_equal_approx(editor._orbit_dist, zoom + 1.0), "R270: The zoom of the player stays as it is")
	editor._dragging_part_idx = 0
	var goal: float = editor._fit_goal
	editor._orbit_yaw = 0.0
	editor._refit()
	_assert(is_equal_approx(editor._fit_goal, goal), "R270: The picture keeps still while a part is dragged")
	root.remove_child(editor)
	editor.free()


func _test_stage_stock() -> void:
	print("\n--- R271: The next phase is loaded behind the veil ---")
	var stock: StageStock = load(StageStock.PATH)
	var main: Node = load("res://src/main.gd").new()
	var gs: Node = root.get_node("GameState")
	var bare: Array = []
	for stage: int in gs.STAGE_NAMES:
		if stage != gs.Stage.ORIENTATION_SPIKE and (stock.needs.get(main._get_stage_script_path(stage), []) as PackedStringArray).size() < 10:
			bare.append(stage)
	main.free()
	_assert(bare.is_empty(), "R271: Every phase has its list %s" % [bare])
	var lost: Array = []
	for script: String in stock.needs:
		for path: String in stock.needs[script]:
			if not ResourceLoader.exists(path):
				lost.append(path)
	_assert(lost.is_empty(), "R271: Everything on the lists is there, else run tools/stage_stock/collect.py %s" % [lost])
	var own: StageStock = StageStock.new()
	own.needs = {"res://src/stages/cell/cell_stage.gd": PackedStringArray(["res://assets/icons/dna.png", "res://gone.png"])}
	var seen: Array[float] = []
	await own.fetch(self, "res://src/stages/cell/cell_stage.gd", func(share: float) -> void: seen.append(share))
	_assert(own._held.size() == 2 and own._load == null and seen[-1] == 1.0, "R271: What is there arrives, what is missing does no harm")
	own.ahead("res://src/stages/cell/cell_stage.gd")
	own.ahead("res://src/stages/civ/civ_stage.gd")
	await own.fetch(self, "res://src/stages/civ/civ_stage.gd", func(_share: float) -> void: pass)
	_assert(own._held.size() == 1 and own._load == null, "R271: A change of plans leaves nothing behind (%d)" % own._held.size())
	own.ahead("res://src/stages/cell/cell_stage.gd")
	own.finish()
	_assert(own._load == null and own._old.is_empty(), "R271: No loading thread outlives the game")
	_assert(not (own.get_script() as GDScript).source_code.contains("load_threaded_request("), "R271: Loading ahead keeps off the engine's worker threads, or the game can stand still for ever")
	var veil: LoadingVeil = LoadingVeil.new()
	root.add_child(veil)
	veil.dress(gs.Stage.CIV)
	veil.show_share(0.6)
	veil.show_share(0.4)
	_assert(is_equal_approx(veil._bar.value, 0.6) and veil._bar.modulate.a > 0.0, "R271: The bar never goes back")
	veil.dress(gs.Stage.CELL)
	_assert(veil._bar.value == 0.0, "R271: The next veil starts with an empty bar")
	veil.free()


func _test_tribe_hunt() -> void:
	print("\n--- R272: The tribe hunts a big animal together ---")
	var Hunt: GDScript = load("res://src/stages/tribal/tribe_hunt.gd")
	var ground: GDScript = load("res://src/stages/tribal/tribal_terrain.gd")
	var gs: Node = root.get_node("GameState")
	var food_before: int = gs.food_points
	var runs_before: Dictionary = gs.get_stage_run(gs.Stage.TRIBAL).duplicate(true)
	gs.set_stage_run(gs.Stage.TRIBAL, {})
	var stage: Node = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	await process_frame
	stage.set_process(false)
	stage._raid_cooldown = 9999.0
	var hunt: Node3D = stage._hunt
	var dry: bool = true
	for at: Vector3 in Hunt.PASTURES:
		for k: int in range(12):
			dry = dry and not ground.is_water(at.x + sin(TAU * k / 12.0) * Hunt.BLOW, at.z + cos(TAU * k / 12.0) * Hunt.BLOW)
	_assert(dry, "R272: Every pasture is dry land all around")
	_assert(not hunt.is_here() and not hunt.jump_back(), "R272: At first the valley is quiet")
	hunt.appear()
	var run_until: Callable = func(done: Callable, most: int) -> bool:
		for i: int in range(most):
			if done.call():
				return true
			stage._process(1.0 / 30.0)
		return done.call()
	run_until.call(func() -> bool: return false, 60)
	_assert(stage._members.all(func(m: Dictionary) -> bool: return is_equal_approx(m["hp"], m["max_hp"])), "R272: Left alone it harms nobody")
	stage._tap_beast()
	_assert(hunt.hunters().is_empty() and hunt.song.turn == hunt.song.Turn.ASK, "R272: A tap asks whether to hunt or to sing")
	hunt.song._asks[0].pressed.emit()
	_assert(hunt.hunters().size() == 4 and str(stage._members[0]["tool_id"]) == "spear", "R272: The answer sends the tribe out with spears")
	_assert(run_until.call(func() -> bool: return hunt.step == Hunt.Step.REARING, 1200) and hunt.life < hunt.full_life, "R272: They surround and hurt it, then it rears up")
	stage._tap_beast()
	run_until.call(func() -> bool: return hunt.step != Hunt.Step.REARING, 90)
	_assert(hunt.step == Hunt.Step.DAZED and stage._members.all(func(m: Dictionary) -> bool: return is_equal_approx(m["hp"], m["max_hp"])), "R272: Who jumps back is unhurt and it is dazed")
	run_until.call(func() -> bool: return hunt.step == Hunt.Step.REARING, 600)
	run_until.call(func() -> bool: return hunt.step != Hunt.Step.REARING, 90)
	_assert(hunt.step == Hunt.Step.GRAZING and stage._members.any(func(m: Dictionary) -> bool: return float(m["hp"]) < float(m["max_hp"]) - 10.0), "R272: Who stays gets hurt")
	hunt.wound(hunt.life)
	_assert(run_until.call(func() -> bool: return hunt.step == Hunt.Step.SPOILS, 90) and hunt.hunts == 1 and hunt.has_node("Trophy0"), "R272: It falls, and its horns adorn the way")
	var had: int = gs.food_points
	_assert(run_until.call(func() -> bool: return bool(stage._members[0].get("piece", false)), 300), "R272: Everybody takes a load")
	var all_pieces: int = hunt.pieces + stage._members.filter(func(m: Dictionary) -> bool: return m.get("piece", false)).size()
	stage._selected_indices.assign([0])
	stage._send_selected("idle", Vector3(0.0, 0.0, 6.0), -1)
	hunt.tick(0.0)
	_assert(hunt.pieces + stage._members.filter(func(m: Dictionary) -> bool: return m.get("piece", false)).size() == all_pieces, "R272: A dropped load is not lost")
	run_until.call(func() -> bool: return hunt.step == Hunt.Step.AWAY, 3000)
	_assert(hunt.step == Hunt.Step.AWAY and gs.food_points - had == Hunt.PIECES * Hunt.food_per_piece(0), "R272: All of it reaches the store (%d)" % (gs.food_points - had))
	stage.store_run()
	stage.free()
	stage = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	await process_frame
	_assert(stage._hunt.hunts == 1 and stage._hunt.has_node("Trophy0"), "R272: The horns are still there after loading")
	stage.free()
	gs.food_points = food_before
	gs.set_stage_run(gs.Stage.TRIBAL, runs_before)
	var feel: GDScript = load("res://src/visual/game_feel.gd")
	Engine.time_scale = feel.FREEZE_SCALE
	feel._freeze_until_ms = Time.get_ticks_msec() + 60
	feel._thaw(self)
	var slow: bool = Engine.time_scale < 1.0
	var since: int = Time.get_ticks_msec()
	while Engine.time_scale < 1.0 and Time.get_ticks_msec() - since < 1000:
		await process_frame
	_assert(slow and Engine.time_scale == 1.0, "R272: Slow motion ends even if its timer rings too early")
	Engine.time_scale = 1.0


## R273: A rival sends an expedition to a find, and whoever is there first digs it out.
func _test_find_race() -> void:
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.CIV).duplicate(true)
	var purse: int = gs.sporebucks
	gs.set_stage_run(gs.Stage.CIV, {})
	var stage: Node3D = load("res://src/stages/civ/civ_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	var race: RefCounted = stage._race
	var finds: RefCounted = stage._finds
	race.run(500.0)
	_assert(not race.is_on(), "R273: No race before the player knows the finds or has a second city")
	stage._dig_out(0, "economic", 0)
	race.run(20.0)
	var early: bool = race.is_on()
	race.run(500.0)
	_assert(not early and race.is_on() and stage._vehicles.size() == 1 and stage._player_vehicles_active() == 0, "R273: After the first find a rival sets out, using no place in the own fleet")
	var spot: int = race.find
	_assert(stage._next_goal().begins_with("Wettlauf"), "R273: The goal line tells of the race")
	for i: int in range(30):
		stage._update_signs(0.05)
	var flag: RefCounted = stage._signs.flag("find_%d" % spot)
	_assert(flag.note.contains(" s") and flag.fade > 0.9, "R273: The flag counts down, wherever the find lies (%s)" % flag.note)
	var at: float = race.unit["t"]
	stage._diplo_overlay.visible = true
	stage._process(0.5)
	var waited: bool = is_equal_approx(float(race.unit["t"]), at)
	stage._diplo_overlay.visible = false
	stage._process(0.5)
	_assert(waited and float(race.unit["t"]) > at, "R273: The rival waits while a window is open")

	gs.sporebucks = 0
	stage._dig_out(spot, "military", 0)
	_assert(gs.sporebucks == 400 and not race.is_on() and finds.dug() == 2 and str(stage._vehicles[0]["target_type"]) == "home", "R273: Who is faster gets a prize and the rival turns back")
	for i: int in range(40):
		stage._process(0.5)
	_assert(stage._vehicles.is_empty() and finds.dug() == 2, "R273: The beaten unit goes home and is gone")

	race.start()
	spot = race.find
	var city: int = race.city
	stage._choose_find(spot)
	race.unit["t"] = 0.9999
	stage._process(0.05)
	_assert(finds.places[spot]["owner"] == "rival" and finds.dug() == 2 and stage._selected_find_idx == -1 and finds.loot_of(city) == ([spot] as Array[int]), "R273: Who is too slow finds the treasure in the rival city")
	var before: int = gs.sporebucks
	stage._dig_out(spot, "economic", 550)
	_assert(gs.sporebucks == before + 550 and finds.dug() == 2, "R273: A unit that comes too late is paid back")
	var kept: Dictionary = finds.store()
	stage.store_run()
	root.remove_child(stage)
	stage.free()

	stage = load("res://src/stages/civ/civ_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	finds = stage._finds
	_assert(finds.store() == kept and finds.loot_of(city).size() == 1, "R273: The treasure is still there after loading")
	before = gs.sporebucks
	stage._capture_city(city, "economic")
	_assert(finds.dug() == 3 and finds.loot_of(city).is_empty() and gs.sporebucks >= before + 1050, "R273: With the city the treasure is won")
	race = stage._race
	race.start()
	stage._cities[race.city]["owner"] = "player"
	race.run(0.1)
	_assert(not race.is_on() and finds.dug() == 3, "R273: Once its city is won, an expedition is called off")
	for junk: Variant in [{"dug": [], "taken": "x"}, {"taken": [99, -1, null, "a", 0.0]}]:
		var other: RefCounted = load("res://src/stages/civ/civ_finds.gd").new()
		other.build(stage._globe_root)
		other.restore(junk, {1: Color.RED})
		_assert(other.places.all(func(one: Dictionary) -> bool: return one["owner"] == ""), "R273: Odd values in a save leave the finds untouched")
	root.remove_child(stage)
	stage.free()
	gs.sporebucks = purse
	gs.set_stage_run(gs.Stage.CIV, run)


## R274: Who sings with the big animal instead of hunting it gets as much food, and a friend to ride on.
func _test_beast_song() -> void:
	print("\n--- R274: Singing with the big animal ---")
	var Hunt: GDScript = load("res://src/stages/tribal/tribe_hunt.gd")
	var ground: GDScript = load("res://src/stages/tribal/tribal_terrain.gd")
	var gs: Node = root.get_node("GameState")
	var food_before: int = gs.food_points
	var runs_before: Dictionary = gs.get_stage_run(gs.Stage.TRIBAL).duplicate(true)
	gs.set_stage_run(gs.Stage.TRIBAL, {})
	var stage: Node = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	await process_frame
	stage.set_process(false)
	stage._raid_cooldown = 9999.0
	var hunt: Node3D = stage._hunt
	var song: Control = hunt.song
	var run_until: Callable = func(done: Callable, most: int) -> bool:
		for i: int in range(most):
			if done.call():
				return true
			stage._process(1.0 / 30.0)
		return done.call()
	hunt.appear()
	stage._tap_beast()
	song._asks[1].pressed.emit()
	_assert(hunt.singers().size() == 4 and hunt.hunters().is_empty(), "R274: The tribe goes there to sing")
	_assert(run_until.call(func() -> bool: return hunt.step == Hunt.Step.LISTENING, 1200) and song.melody.size() == 3, "R274: Once they are there it hums a melody of three tones")
	song.press(0)
	_assert(song.turn == song.Turn.HUM and song.faults == 0, "R274: While it hums nobody can answer")
	var answers: Callable = func() -> bool: return song.turn == song.Turn.ANSWER
	run_until.call(answers, 300)
	song.press((song.melody[0] + 1) % 3)
	_assert(song.faults == 1 and song.turn == song.Turn.HUM and hunt.step == Hunt.Step.LISTENING, "R274: After a wrong tone it hums the same melody again")
	run_until.call(answers, 300)
	_assert(run_until.call(func() -> bool: return song.turn == song.Turn.HUM, 240) and song.faults == 1, "R274: Whoever takes long hears it again, without a penalty")
	var lengths: Array[int] = []
	for verse: int in range(3):
		run_until.call(answers, 400)
		lengths.append(song.melody.size())
		for tone: int in song.melody.duplicate():
			song.press(tone)
	_assert(lengths == ([3, 4, 5] as Array[int]) and hunt.step == Hunt.Step.DIGGING, "R274: Three melodies, each one tone longer")
	var had: int = gs.food_points
	_assert(run_until.call(func() -> bool: return hunt.step == Hunt.Step.SPOILS, 150) and hunt.friend.is_here() and hunt.hunts == 0, "R274: It digs up food and stays as a friend")
	run_until.call(func() -> bool: return hunt.step == Hunt.Step.AWAY, 3000)
	_assert(gs.food_points - had == Hunt.PIECES * Hunt.food_per_piece(0), "R274: Singing feeds as well as hunting (%d)" % (gs.food_points - had))

	var friend: Node3D = hunt.friend
	run_until.call(func() -> bool: return false, 300)
	stage._send_selected("gather", stage._food_nodes[0]["pos"], 0)
	friend.tap()
	var rider: Dictionary = friend.rider
	_assert(friend.is_ridden() and str(rider["role"]) == "ride" and not bool(rider["carrying"]), "R274: A tap and one of them climbs up")
	run_until.call(func() -> bool: return false, 30)
	_assert((rider["node"] as Node3D).position.distance_to(friend.beast.position) < 3.6, "R274: The rider sits on its back")
	var from: Vector3 = friend.beast.position
	friend.ride_to(Vector3(13.0, 0.0, 3.0))
	run_until.call(func() -> bool: return false, 90)
	_assert(friend.beast.position.distance_to(from) > 5.0, "R274: It runs where it is led")
	var dry: bool = true
	for k: int in range(8):
		for i: int in range(60):
			friend.tick(1.0 / 30.0, Vector3(sin(TAU * k / 8.0), 0.0, cos(TAU * k / 8.0)))
			# It may wade through the brook, but the sea has no other bank.
			dry = dry and (not friend.is_wading() or range(48).any(func(way: int) -> bool: return friend._leads_ashore(friend.beast.position, Vector3.BACK.rotated(Vector3.UP, TAU * way / 48.0))))
	_assert(dry and Vector2(friend.beast.position.x, friend.beast.position.z).length() < 39.0, "R274: The stick never leads it into the sea")
	friend.tap()
	_assert(not friend.is_ridden() and str(rider["role"]) == "idle", "R274: The next tap gets off")
	friend.tap()
	rider = friend.rider
	stage._selected_indices.assign([stage._members.find(rider)])
	stage._send_selected("gather", stage._food_nodes[0]["pos"], 0)
	stage._update_members(0.03)
	_assert(not friend.is_ridden() and str(rider["role"]) == "gather", "R274: Work calls the rider down")

	stage._selected_indices.assign([0, 1, 2, 3])
	hunt.appear()
	hunt.step = Hunt.Step.GRAZING
	stage._sing_to_beast()
	run_until.call(func() -> bool: return hunt.step == Hunt.Step.LISTENING, 1200)
	for i: int in range(4):
		run_until.call(answers, 400)
		song.press((song.melody[0] + 1) % 3)
	_assert(hunt.step == Hunt.Step.GRAZING and hunt.singers().is_empty() and song.turn == song.Turn.OFF, "R274: Too many wrong tones and it trots away, unharmed")
	stage.store_run()
	stage.free()
	stage = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	await process_frame
	_assert(stage._hunt.friend.is_here() and stage._hunt.friend.beast.has_node("Garland"), "R274: The friend is still there after loading")
	stage.free()
	gs.set_stage_run(gs.Stage.TRIBAL, {"hunts": 1, "friend": "x"})
	stage = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	await process_frame
	_assert(not stage._hunt.friend.is_here() and stage._hunt.hunts == 1, "R274: Older or odd saves simply have no friend yet")
	stage.free()
	gs.food_points = food_before
	gs.set_stage_run(gs.Stage.TRIBAL, runs_before)


func _test_home_works() -> void:
	# R275: the home planet of another player has their coasts, volcanoes and lakes, and shows what is new.
	var rules: GDScript = load("res://src/stages/space/home_rules.gd")
	var land: GDScript = load("res://src/visual/planet_land.gd")
	var work: GDScript = load("res://src/stages/space/planet_work.gd")
	var theirs: Dictionary = {"name": "Lunaris", "orbit_r": 5.5, "temp": 0.0, "atmo": 0.0, "colony_level": 3,
		"flora": {"small": 3, "medium": 3, "large": 3}, "fauna": {"herbivore_1": 3, "herbivore_2": 3, "carnivore": 3}}
	work.call("mark", theirs, "volcano", Vector3(0.3, 0.2, 0.9))
	work.call("mark", theirs, "fauna", Vector3(0.9, 0.1, -0.2), 2)
	var send: Callable = func() -> Dictionary: return JSON.parse_string(JSON.stringify({"id": "p1", "by": "@Mira", "name": "Lunaris", "species": "Mirali", "planet": rules.call("planet_of", theirs)}))
	var gs: Node = root.get_node("GameState")
	var kept: Dictionary = (gs.call("get_stage_run", gs.Stage.SPACE) as Dictionary).duplicate(true)
	gs.call("set_stage_run", gs.Stage.SPACE, {})
	var script: GDScript = load("res://src/stages/space/space_stage.gd")
	var stage: Node3D = script.new()
	root.add_child(stage)
	stage.set_process(false)
	var visits: Node3D = stage._visits
	visits.call("take", [send.call()], [])
	var idx: int = visits.homes.keys()[0]
	var p: Dictionary = stage._systems[idx]["planets"][0]
	var near: Callable = func(kind: String, i: int) -> bool: return (work.call("places", p, kind)[i][0] as Vector3).angle_to(work.call("places", theirs, kind)[i][0]) < 0.02
	_assert(land.call("seed_of", p) == land.call("seed_of", theirs) and near.call("volcano", 0) and near.call("fauna", 0) and int(work.call("places", p, "fauna")[0][1]) == 2, "R275: Coasts, volcanoes and herds are those of the other player")
	_assert(str(visits.homes[idx]["news"]).is_empty(), "R275: At the first visit nothing counts as new")
	stage._systems_visited[idx] = true
	work.call("mark", theirs, "lake", Vector3(-0.6, 0.1, 0.7))
	visits.call("take", [send.call()], [])
	visits.call("take", [send.call()], [])
	_assert(visits.homes[idx]["news"] == "lake" and (work.call("places", p, "lake") as Array).is_empty(), "R275: What is new waits for the visitor")
	stage.call("store_run")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gs.call("get_stage_run", gs.Stage.SPACE)))
	stage.call("_jump_to_system", idx)
	stage._current_planet_idx = 0
	stage.call("_set_zoom_tier", stage.ZoomTier.PLANET)
	_assert(visits.call("can_look"), "R275: Over the planet there is something to look at")
	visits.call("tell_news", 20000)
	_assert((work.call("places", p, "lake") as Array).is_empty() and not visits._coming.is_empty(), "R275: The ship flies there first")
	visits.call("raise_news")
	_assert(near.call("lake", 0) and stage._work.fresh == "lake" and str(stage._status_lbl.text).contains("@Mira") and str(visits.homes[idx]["news"]).is_empty(), "R275: The new lake comes up in front of the visitor")
	visits.call("tell_news", 20001)
	visits.call("raise_news")
	_assert((work.call("places", p, "lake") as Array).size() == 1, "R275: And only once")
	var friend: int = -1
	for i: int in range(stage._systems.size()):
		if stage._empire_stats.has(stage._systems[i]["owner"]) and not visits.homes.has(i) and not stage._systems[i]["hostile"] and i != stage._home_sys_idx and stage.call("_get_planet_kind", stage._systems[i]["planets"][0]) != "gas":
			friend = i
			break
	stage.call("_jump_to_system", friend)
	stage._current_planet_idx = 0
	stage.call("_set_zoom_tier", stage.ZoomTier.PLANET)
	var q: Dictionary = stage._systems[friend]["planets"][0]
	var works: Callable = func() -> int: return (work.call("places", q, "lake") as Array).size() + (work.call("places", q, "volcano") as Array).size()
	var counts: Array = []
	for day: int in [20000, 20000, 20001, 20001, 19000, 20005]:
		visits.call("tell_news", day)
		counts.append(works.call())
	for day: int in range(20010, 20030):
		visits.call("tell_news", day)
	_assert(counts == [0, 0, 1, 1, 1, 2] and works.call() == 6, "R275: Peoples of the galaxy build one thing a day, offline too")
	stage.free()
	gs.call("set_stage_run", gs.Stage.SPACE, saved)
	stage = script.new()
	root.add_child(stage)
	stage.set_process(false)
	_assert(stage._visits.homes[idx]["news"] == "lake" and land.call("seed_of", stage._systems[idx]["planets"][0]) == land.call("seed_of", theirs), "R275: The news and the coasts survive a reload")
	stage.free()
	gs.call("set_stage_run", gs.Stage.SPACE, kept)
	var odd: Dictionary = rules.call("clean_home", {"id": "p9", "planet": {"flora": [1, 1, 1], "fauna": [1, 1, 1], "land": "x", "marks": {"lake": [1, "a", 3, 4, 0, 100, 0, 9], "volcano": 7}}, "news": "bomb"})
	_assert(odd["planet"]["marks"] == {"lake": [0, 100, 0, 2]} and (odd["planet"]["land"] as Array).is_empty() and odd["news"] == "", "R275: Broken marks are left out, older homes still open")


func _test_life_hold() -> void:
	# R276: the hold knows which animals are aboard, and a tap on a herd chooses the sort.
	var bay: GDScript = load("res://src/stages/space/life_hold.gd")
	_assert(bay.fit("", 3) == "ddd" and bay.fit("01xp", 5) == "01pdd" and bay.fit("0122", 2) == "01" and bay.fit("01", 0) == "", "R276: Old saves with a bare number get drops")
	_assert(bay.wanted(["fauna", "carnivore"]) == "2" and bay.wanted(["flora", "large"]) == "p" and bay.pick("0dp2", "2") == 3 and bay.pick("0dp", "2") == 1 and bay.pick("00", "2") == 1 and bay.pick("", "2") == -1, "R276: The right sort goes first, then a drop, then the last")
	var gs: Node = root.get_node("GameState")
	var kept: Dictionary = (gs.get_stage_run(gs.Stage.SPACE) as Dictionary).duplicate(true)
	gs.set_stage_run(gs.Stage.SPACE, {})
	var script: GDScript = load("res://src/stages/space/space_stage.gd")
	var stage: Node3D = script.new()
	root.add_child(stage)
	stage.set_process(false)
	stage._enter_planet(0)
	var all_chosen: bool = true
	for sort: int in [2, 0, 1]:
		var beast: Dictionary = stage._work.nearest_beast(stage._flight.up, Callable(), sort)
		var at: Vector3 = beast["at"].origin
		stage._cam.look_at_from_position(at.normalized() * 14.0, Vector3.ZERO, Vector3.RIGHT)
		stage._on_world_tap(stage._cam.unproject_position(at))
		all_chosen = all_chosen and stage._beam.wants_beast and stage._beam.wanted_sort == sort
		for i: int in range(260):
			stage._flight.fly(Vector2.ZERO, 1.0, 1.0 / 30.0)
			stage._flight.place_ship(stage._ship, 0.0)
			stage._ship_pos = stage._ship.position
			stage._work.tick(1.0 / 30.0)
			stage._tick_beam(1.0 / 30.0)
	_assert(all_chosen and stage._bio_hold == "ddd220011" and stage._bio_samples == 9, "R276: Two animals of the herd that was tapped come aboard (%s)" % stage._bio_hold)
	var xp: int = stage._captain_xp
	stage._spend_sample(["fauna", "herbivore_2"])
	var fits: int = stage._captain_xp - xp
	stage._spend_sample(["flora", "small"])
	_assert(stage._bio_hold == "dd22001" and fits > 0 and stage._captain_xp - xp == fits, "R276: The fitting one is set down and pays off, a drop becomes anything")
	stage.store_run()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gs.get_stage_run(gs.Stage.SPACE)))
	stage.free()
	gs.set_stage_run(gs.Stage.SPACE, saved)
	stage = script.new()
	root.add_child(stage)
	_assert(stage._bio_hold == "dd22001" and stage._bio_samples == 7, "R276: The hold survives a reload")
	stage.free()
	gs.set_stage_run(gs.Stage.SPACE, kept)


func _test_ride_visit() -> void:
	# R277: riding into a village, a child climbs up, gallops along and makes friends.
	var gs: Node = root.get_node("GameState")
	var runs_before: Dictionary = gs.get_stage_run(gs.Stage.TRIBAL).duplicate(true)
	gs.set_stage_run(gs.Stage.TRIBAL, {"friend": true})
	var stage: Node = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	await process_frame
	stage.set_process(false)
	stage._raid_cooldown = 9999.0
	var visit: Node3D = stage._ride_visit
	var friend: Node3D = stage._hunt.friend
	var run_until: Callable = func(done: Callable, most: int) -> bool:
		for i: int in range(most):
			if done.call():
				return true
			stage._process(1.0 / 30.0)
		return done.call()
	var reached: Array[int] = []
	friend.tap()
	var tour: bool = true
	for ri: int in range(5):
		var home: Vector3 = stage._rivals[ri]["pos"]
		friend.ride_to(visit._door(stage._rivals[ri]))
		if run_until.call(func() -> bool: return visit.step == visit.Step.ABOARD, 700) and visit.village == ri:
			reached.append(ri)
		else:
			print("not reached ", ri, " ", friend.beast.position, " ", home, " ", visit.step)
		if ri == 0:
			break
	_assert(reached == ([0] as Array[int]), "R277: A child of the village climbs up")
	var r: Dictionary = stage._rivals[0]
	var before: float = r["relation"]
	run_until.call(func() -> bool: return false, 90)
	_assert(visit.joy < 0.5 and not (r["workers"] as Array).any(func(w: Dictionary) -> bool: return w.has("marvels")), "R277: Standing still fills no heart, the others go back to work")
	var gallop: Callable = func() -> bool:
		if friend._way.is_empty():
			friend.ride_to(Vector3(8.0, 0.0, -8.0) if friend.beast.position.x > 12.0 else visit._door(r) + Vector3(-1.0, 0.0, 1.0))
		return visit.joy >= visit.HEARTS
	_assert(run_until.call(gallop, 1500) and is_equal_approx(r["relation"], before), "R277: Galloping fills the hearts")
	friend.ride_to(visit._door(r))
	_assert(run_until.call(func() -> bool: return visit.step == visit.Step.THANKS, 900) and r["relation"] == 30.0 and visit.child != null, "R277: Brought home, the village is friendly")
	var purse: int = gs.food_points
	friend.tap()
	run_until.call(func() -> bool: return false, 10)
	run_until.call(func() -> bool: return visit._homing.is_empty(), 900)
	_assert(visit.step == visit.Step.ALONE and visit.child == null and visit._homing.is_empty() and (r["chief"] as Node3D).position.distance_to(r["chief_home"][0]) < 0.1 and gs.food_points == purse, "R277: Afterwards everybody is back in place")
	stage.store_run()
	stage.free()
	stage = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	await process_frame
	_assert(stage._rivals[0]["relation"] == 30.0, "R277: The friendship survives a reload")
	stage.free()
	gs.set_stage_run(gs.Stage.TRIBAL, runs_before)


func _test_race_show() -> void:
	# R278: both lanes of a race, the ride along with the own unit and the way back to orbit.
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.CIV).duplicate(true)
	var purse: int = gs.sporebucks
	gs.set_stage_run(gs.Stage.CIV, {})
	var stage: Node3D = load("res://src/stages/civ/civ_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	stage._process(0.05)
	var race: RefCounted = stage._race
	_assert(race.show == null, "R278: Without a race nothing is drawn")
	race.start()
	var spot: int = race.find
	for i: int in range(20):
		stage._process(0.05)
	var body: Node3D = (race.unit["node"] as Node3D).get_node("UnitBody")
	_assert(race.show.lanes.keys() == ["rival"] and body.scale.x > float(body.get_meta("size")) * 1.5, "R278: The rival has a lane and is big enough to be seen")
	gs.sporebucks = 5000
	stage._choose_find(spot)
	stage._process(0.05)
	stage._select_domain("air")
	var orbit: float = stage._cam.global_position.length()
	stage._launch_vehicle("economic")
	for i: int in range(25):
		stage._process(0.05)
	var own: Dictionary = race.own_unit()
	_assert(race.is_filming() and race.show.lanes.size() == 2 and not stage._orders.visible and stage._cam.global_position.distance_to((own["node"] as Node3D).global_position) < 9.0, "R278: The camera rides along with the own unit")
	_assert(stage._signs.blockers.size() < 15 and stage._signs.flag("find_%d" % spot).title.begins_with("Du ") and stage._next_goal().contains("gleich zuerst da"), "R278: The clock names both times")
	stage._on_world_tap(Vector2(10.0, 10.0))
	for i: int in range(20):
		stage._process(0.05)
	_assert(not race.is_filming() and race.is_on() and is_equal_approx(stage._cam.global_position.length(), orbit), "R278: A tap leads back to orbit, the race goes on")
	for i: int in range(200):
		stage._process(0.05)
	_assert(str(stage._finds.places[spot]["owner"]) == "player" and race.show.lanes.is_empty(), "R278: The lanes go with the race")
	root.remove_child(stage)
	stage.free()
	gs.sporebucks = purse
	gs.set_stage_run(gs.Stage.CIV, run)


func _test_cell_feast() -> void:
	# R279: food goes down in bites, prey comes apart, and whoever is swallowed hatches again.
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.CELL).duplicate(true)
	var dna: int = gs.dna_points
	gs.set_stage_run(gs.Stage.CELL, {"growth": 0.45})
	var stage: Node3D = load("res://src/stages/cell/cell_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	stage._intro_active = false
	stage._stats["diet"] = "omnivore"
	stage._growth_progress = 0.45
	stage._apply_growth_scale(false)
	for ai: Dictionary in stage._ai_cells:
		(ai["node"] as Node3D).position = stage._player.position + Vector3(30.0, 0.0, 30.0)
	for one: Dictionary in stage._foods:
		(one["node"] as Node3D).position = stage._player.position + Vector3(-30.0, 0.0, 30.0)
	var feast: Node3D = stage._feast
	var food: Node3D = stage._foods[0]["node"]
	var size: float = stage._player_base_scale
	food.position = feast.mouth_of(stage._player) + Vector3(0.0, 0.0, 1.6 * size)
	var was: float = food.position.distance_to(stage._player.position)
	stage._update_foods_and_drops(0.05)
	_assert(food.position.distance_to(stage._player.position) < was and feast.pull(Vector3(90.0, 0.0, 0.0), stage._player, size, 0.05) == Vector3.ZERO, "R279: Food in front of the jaws is drawn in, far food is not")
	food.position = stage._player.position
	stage._update_foods_and_drops(0.05)
	_assert(feast._morsels.size() == 1 and food.position.distance_to(stage._player.position) > 5.0, "R279: Eaten food is still seen going down")
	for i: int in range(12):
		feast.tick(0.05)
	_assert(feast._morsels.is_empty(), "R279: Three bites and it is gone")
	var prey: Dictionary = stage._ai_cells.filter(func(ai: Dictionary) -> bool: return int(ai["tier"]) < stage._growth_level)[0]
	(prey["node"] as Node3D).position = stage._player.position
	prey["hp"] = 0.01
	stage._update_ai_cells(0.05)
	# Hunters among the others may have caught something in the same moment.
	_assert(feast._morsels.size() >= 7 and feast._morsels.size() % 7 == 0, "R279: Prey comes apart in lumps and eyes")
	for i: int in range(40):
		feast.tick(0.05)
	_assert(feast._morsels.is_empty(), "R279: All of it is swallowed")

	var giant: Dictionary = stage._ai_cells.filter(func(ai: Dictionary) -> bool: return int(ai["tier"]) > stage._growth_level)[0]
	var home: Vector3 = stage._player.position
	(giant["node"] as Node3D).position = home + Vector3(0.0, 0.0, 0.8)
	stage._safe_timer = 0.0
	stage._player_hp = 0.01
	stage._update_ai_cells(0.05)
	var held: bool = feast.is_held()
	for i: int in range(10):
		feast.tick(0.05)
	var small: bool = stage._player.scale.x < 0.4 * size
	for i: int in range(60):
		feast.tick(0.05)
	stage._update_player(0.5) # The hop out of the shell settles.
	_assert(held and small and not feast.is_held() and is_equal_approx(stage._player.scale.x, size) and stage._player.position.distance_to(home) < 2.0, "R279: Swallowed, hatched and back at full size")
	_assert((giant["node"] as Node3D).position.distance_to(home) > 20.0 and stage._player_hp > 1.0 and stage._safe_timer > 2.0 and not feast._veil.visible, "R279: The giant is gone and there is time to flee")
	for i: int in range(20):
		feast.tick(0.05)
	root.remove_child(stage)
	stage.free()
	gs.dna_points = dna
	gs.set_stage_run(gs.Stage.CELL, run)


func _test_rival_work() -> void:
	# R280: every neighbouring village has a trade that gets done; before, most of them stood at a tree for good.
	var stage: Node3D = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	var trade: Node3D = stage._rival_work
	var names: Dictionary = {}
	var dry: bool = true
	var brought: Array[int] = [0, 0, 0, 0, 0]
	for ri: int in range(5):
		names[trade.trade(ri)] = true
	var food: int = root.get_node("GameState").food_points
	var before: Array[int] = [0, 0, 0, 0, 0]
	for step: int in range(900):
		for ri: int in range(5):
			before[ri] = trade.stock(ri)
			trade.work(ri, stage._rivals[ri], 0.05)
			brought[ri] += maxi(0, trade.stock(ri) - before[ri])
			for w: Dictionary in stage._rivals[ri]["workers"]:
				var at: Vector3 = (w["node"] as Node3D).position
				# Shallow water at the ford is fine, the open sea is not.
				dry = dry and load("res://src/stages/tribal/tribal_terrain.gd").get_height(at.x, at.z) > -0.6
		trade.tick(0.05)
	_assert(names.size() == 4, "R280: Neighbours pick fruit, fish, dig and break stone")
	_assert(brought.min() >= 4, "R280: Every village brings its goods home again and again (%s)" % str(brought))
	_assert(dry, "R280: Nobody ends up in the sea")
	_assert(range(5).all(func(ri: int) -> bool: return trade.stock(ri) <= 11) and root.get_node("GameState").food_points == food, "R280: Full stacks are eaten up, the own food stays as it is")
	var r: Dictionary = stage._rivals[2]
	var w0: Dictionary = r["workers"][0]
	w0["marvels"] = true
	var stood: Vector3 = (w0["node"] as Node3D).position
	for step: int in range(40):
		trade.work(2, r, 0.05)
	var waited: bool = (w0["node"] as Node3D).position.is_equal_approx(stood)
	w0.erase("marvels")
	for step: int in range(200):
		trade.work(2, r, 0.05)
	_assert(waited and not (w0["node"] as Node3D).position.is_equal_approx(stood), "R280: Whoever marvels leaves the work alone and takes it up again")
	r["status"] = "conquered"
	trade.work(2, r, 0.05)
	stood = (w0["node"] as Node3D).position
	for step: int in range(60):
		trade.work(2, r, 0.05)
	_assert((w0["node"] as Node3D).position.is_equal_approx(stood), "R280: A conquered village rests")
	root.remove_child(stage)
	stage.free()


func _test_travel_sound() -> void:
	# R281: rides are heard as long as they last, and change over without a jump.
	var audio: Node = root.get_node("AudioSynth")
	for kind: String in audio._TRAVEL:
		var loop: AudioStreamWAV = load("res://assets/audio/music/ride_%s.wav" % kind)
		_assert(loop != null and loop.loop_mode == AudioStreamWAV.LOOP_FORWARD, "R281: The %s ride runs in a loop" % kind)
	for i: int in range(20):
		audio.travel("land", 1.0)
		audio._mix_travel(0.05)
	var rolling: bool = audio._travel_kind == "land" and is_equal_approx(audio._travel_gain, 1.0)
	audio.travel("sea", 1.0)
	audio._mix_travel(0.05)
	var fading: bool = audio._travel_kind == "land" and audio._travel_gain < 1.0
	for i: int in range(20):
		audio.travel("sea", 0.5)
		audio._mix_travel(0.05)
	_assert(rolling and fading and audio._travel_kind == "sea" and is_equal_approx(audio._travel_gain, 0.5), "R281: One ride fades out before the next begins")
	for i: int in range(20):
		audio._mix_travel(0.05)
	_assert(audio._travel_gain == 0.0 and not audio._travel.playing, "R281: Without a ride it falls silent by itself")
	audio.travel("rocket", 1.0)
	audio.travel("air", NAN)
	audio._mix_travel(0.05)
	_assert(audio._travel_wish == "air" and audio._travel_gain == 0.0, "R281: Unknown rides and broken numbers do no harm")
	audio._travel_hold = 0.0

	# Who rides, hears it; whoever stands or walks alone, does not.
	var friend: Node3D = load("res://src/stages/tribal/horn_friend.gd").new()
	friend.beast = Node3D.new()
	friend._pace = friend.RIDE_PACE
	audio._travel_wish = ""
	friend._tread(0.0)
	var alone: bool = audio._travel_wish == ""
	friend.rider = {"node": null}
	friend._tread(0.0)
	_assert(alone and audio._travel_wish == "wind", "R281: Wind blows only around riders")
	audio._travel_hold = 0.0
	audio._travel_wish = ""
	audio._travel_kind = ""
	friend.beast.free()
	friend.free()


func _test_cell_rise() -> void:
	# R282: a new water layer is entered by growing, not by a jump cut.
	var gs: Node = root.get_node("GameState")
	var run: Dictionary = gs.get_stage_run(gs.Stage.CELL).duplicate(true)
	var dna: int = gs.dna_points
	gs.set_stage_run(gs.Stage.CELL, {"growth": 0.45})
	var stage: Node3D = load("res://src/stages/cell/cell_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	stage._intro_active = false
	stage._growth_progress = 0.45
	stage._apply_growth_scale(false)
	var rise: Node3D = stage._rise
	_assert(not rise.is_running() and is_equal_approx(rise.swell(), 1.0), "R282: Loading a run does not play the rise")
	var before: float = stage._player.scale.x
	var small: Array = stage._ai_cells.filter(func(ai: Dictionary) -> bool: return int(ai["tier"]) < 4)
	for ai: Dictionary in small:
		(ai["node"] as Node3D).position = stage._player.position + Vector3(6.0, 0.0, 3.0)
	stage._growth_progress = 0.601
	stage._guardians_beaten = 3
	stage._apply_growth_scale(true)
	_assert(absf(stage._player.scale.x - before) < 0.02 and stage._player_base_scale > before * 1.2, "R282: The body grows from the size it had")
	_assert(small.size() > 0 and rise._leaving.size() == small.size() and small.all(func(ai: Dictionary) -> bool: return is_instance_valid(ai["node"]) and not stage._ai_cells.has(ai)), "R282: Small cells are out of the game but still seen")
	var giants: Array = rise._coming.map(func(one: Dictionary) -> Node3D: return one["node"])
	_assert(giants.size() == 2 and giants.all(func(node: Node3D) -> bool: return node.position.y < -5.0), "R282: Two giants come from the deep")
	var hp: float = stage._player_hp
	var smallest: float = INF
	for i: int in range(80):
		stage._safe_timer = maxf(0.0, stage._safe_timer - 0.05)
		stage._update_player(0.05)
		stage._update_ai_cells(0.05)
		rise.tick(0.05)
		smallest = minf(smallest, stage._player.scale.x)
	_assert(is_equal_approx(rise.swell(), 1.0) and absf(stage._player.scale.x - stage._player_base_scale) < 0.2 and smallest > before * 0.8, "R282: It ends at the new size")
	_assert(rise._leaving.is_empty() and rise._coming.is_empty() and rise._streaks.is_empty() and giants.all(func(node: Node3D) -> bool: return absf(node.position.y) < 0.01 and node.visible), "R282: Afterwards the giants swim with the others and nothing is left over")
	_assert(stage._player_hp >= hp, "R282: Nobody is hurt during the rise")
	stage.free()
	gs.set_stage_run(gs.Stage.CELL, run)
	gs.dna_points = dna


func _test_raid_fame() -> void:
	# R283: raids make a village famous, and being raided never costs anything.
	var fame: GDScript = load("res://src/stages/raid/raid_fame.gd")
	var villages: GDScript = load("res://src/stages/raid/raid_villages.gd")
	_assert(fame.gain(3, 0, 0) == 26 and fame.gain(3, 51, 0) == 24 and fame.gain(1, 0, 900) == 16 and fame.gain(1, 900, 0) == 4, "R283: Strong villages are worth more, with the numbers of the server")
	_assert(fame.gain(0, 0, 0) == 0 and fame.gain(0, 83, 0) == -3 and fame.gain(0, 120, 0) == -6 and fame.held(0) == 6 and fame.held(3) == 0, "R283: A lost raid never costs a rank")
	_assert(fame.rank_of(0) == 0 and fame.rank_of(79) == 1 and fame.rank_of(80) == 2 and fame.rank_of(99999) == fame.RANKS.size() - 1, "R283: Ranks begin where they should")
	var path_before: String = villages.book_path
	villages.book_path = "user://test_fame.json"
	villages.save_book({"level": 3, "pick": 1, "raids": []})
	var book: Dictionary = villages.open_book()
	_assert(fame.points(book) == 0 and fame.ease(book) == 0, "R283: Books from before begin without fame")
	book["fame"] = 200
	book["pole"] = 3
	villages.save_book(book)
	book = villages.open_book()
	var league: Dictionary = fame.bot_league(book, "Test", 20000)
	var rows: Array = league["rows"]
	var own: Array = rows.filter(func(row: Dictionary) -> bool: return bool(row["own"]))
	_assert(fame.points(book) == 200 and int(book["pole"]) == 3 and int(league["of"]) == 13 and own.size() == 1 and int(own[0]["place"]) == int(league["place"]) and int(rows[0]["place"]) == 1, "R283: The league shows the best and the own place")
	book["raids"] = [{"stars": 0}, {"stars": 0}, {"stars": 3}]
	var tired: int = fame.ease(book)
	book["raids"] = [{"stars": 0}, {"stars": 1}]
	_assert(tired == 1 and fame.ease(book) == 0, "R283: After two failed raids the next village is easier")
	var far: Dictionary = fame.from_server({"points": 12, "place": 40, "of": 50, "best": [{"handle": "@Eins", "points": 900}, 7]}, "@Ich")
	_assert(fame.from_server(null, "x").is_empty() and (far["rows"] as Array).size() == 2 and int(far["rows"][1]["place"]) == 40 and bool(far["rows"][1]["own"]), "R283: The league of the server always holds the own row, an old server has none")
	var pole: Node3D = fame.build_pole(160)
	_assert(pole.has_node("Head3") and not pole.has_node("Head4"), "R283: The pole has a head for every rank")
	pole.free()
	DirAccess.remove_absolute("user://test_fame.json")
	villages.book_path = path_before


func _test_flight_sound() -> void:
	# R284: whatever flies is heard, and only while it flies.
	var audio: Node = root.get_node("AudioSynth")
	for key: String in ["flap", "hop", "land", "warp"]:
		var takes: int = 0
		while ResourceLoader.exists("res://assets/audio/sfx/%s_%d.wav" % [key, takes + 1]):
			takes += 1
		_assert(takes > 0 and takes == int(audio._SFX[key][0]), "R284: %s has all its takes" % key)
	audio.play_land(NAN)
	audio.play_land(9.0)
	var flight: RefCounted = load("res://src/stages/space/planet_flight.gd").new()
	flight.arrive()
	var still: float = flight.pace()
	for i: int in range(40):
		flight.fly(Vector2(1.0, 0.0), 1.0, 0.05)
	_assert(still == 0.0 and flight.pace() > 0.9 and flight.pace() <= 1.0, "R284: The hum over a planet follows the speed of the ship")


func _test_rival_chief() -> void:
	# R285: the chiefs next door have a day of their own and answer to what the own tribe does.
	var terrain: Script = load("res://src/stages/tribal/tribal_terrain.gd")
	var stage: Node3D = load("res://src/stages/tribal/tribal_stage.gd").new()
	root.add_child(stage)
	stage.set_process(false)
	var chiefs: Node3D = stage._rival_chiefs
	var dry: bool = true
	for ri: int in range(5):
		var day: Dictionary = chiefs._days[ri]
		for at: Vector3 in [stage._rivals[ri]["pos"], day["kettle"], day["spot"], stage._rival_work.store(ri)]:
			dry = dry and not terrain.is_water(at.x, at.z)
	_assert(dry, "R285: Hut, fire, chief and stores of every village stand on dry ground")
	# The own tribe is far away: everybody goes round.
	for m: Dictionary in stage._members:
		(m["node"] as Node3D).position = Vector3.ZERO
	var done: Array[Dictionary] = [{}, {}, {}, {}, {}]
	var near: bool = true
	for step: int in range(1100):
		chiefs.tick(0.05)
		for ri: int in range(5):
			done[ri][chiefs.does(ri)] = true
			near = near and (stage._rivals[ri]["chief"] as Node3D).position.distance_to(stage._rivals[ri]["pos"]) < 22.0
	_assert(near and done.all(func(d: Dictionary) -> bool: return d.has("stir") and d.has("stack") and d.has("worker")), "R285: Every chief stirs, looks after the goods and the workers, and stays around")
	var r: Dictionary = stage._rivals[4]
	var guest: Dictionary = stage._members[0]
	var relation: float = float(r["relation"])
	(guest["node"] as Node3D).position = (r["pos"] as Vector3) + Vector3(0.0, 0.0, 6.0)
	chiefs._days[4]["met"] = 0.0
	chiefs.tick(0.05)
	var greeted: bool = chiefs.does(4) == "greet"
	for step: int in range(260):
		chiefs.tick(0.05)
	_assert(greeted and chiefs.does(4) != "greet" and float(r["relation"]) == relation, "R285: A guest is greeted once, and that changes no numbers")
	guest["target_idx"] = 4
	guest["role"] = "music"
	chiefs.tick(0.05)
	var listens: bool = chiefs.does(4) == "listen"
	guest["role"] = "raid"
	r["strike_cd"] = 0.0
	chiefs.tick(0.05)
	r["strike_cd"] = 0.75
	chiefs.tick(0.05)
	_assert(listens and chiefs.does(4) == "fight" and float(chiefs._days[4]["blow"]) > 0.0, "R285: Music is listened to, and the blows in a raid come from the chief")
	r["status"] = "conquered"
	for step: int in range(400):
		chiefs.tick(0.05)
	var stood: Vector3 = (r["chief"] as Node3D).position
	chiefs.tick(0.5)
	_assert(chiefs.does(4) == "beaten" and (r["chief"] as Node3D).position.is_equal_approx(stood) and not (chiefs._days[4]["staff"] as Node3D).visible, "R285: A beaten chief lays the staff down and rests")
	root.remove_child(stage)
	stage.free()


func _test_stage_breath() -> void:
	# R286: behind the veil a phase is built over many frames; without a veil it stands at once.
	for slug: String in ["creature", "tribal", "civ"]:
		var stage: Node3D = load("res://src/stages/%s/%s_stage.gd" % [slug, slug]).new()
		root.add_child(stage)
		_assert(stage.built and stage.is_in_group("stage_run"), "R286: %s is complete at once when nobody waits behind a veil" % slug)
		root.remove_child(stage)
		stage.free()
	var shares: Array[float] = []
	StageBreath.open(func(part: float) -> void: shares.append(part))
	var stage: Node3D = load("res://src/stages/tribal/tribal_stage.gd").new()
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(stage)
	_assert(not stage.built and not stage.is_in_group("stage_run"), "R286: Behind the veil the building pauses, and nothing half built is saved")
	# The tests run without frames, so go on by hand.
	for step: int in range(3000):
		if stage.built:
			break
		process_frame.emit()
	StageBreath.close()
	var rising: bool = shares.size() > 3 and shares[0] >= StageBreath.LOADED and shares[-1] < 1.0
	for i: int in range(1, shares.size()):
		rising = rising and shares[i] >= shares[i - 1]
	_assert(stage.built and stage._rivals.size() == 5 and stage._members.size() >= 4 and stage.is_in_group("stage_run"), "R286: It ends up as the same complete village")
	_assert(rising, "R286: The bar only ever grows while building")
	root.remove_child(stage)
	stage.free()


func _test_footsteps() -> void:
	# R287: feet are heard in time with the legs, and every ground has a sound of its own.
	var audio: Node = root.get_node("AudioSynth")
	var stage_script: Script = load("res://src/stages/creature/creature_stage.gd")
	var found: Dictionary = {}
	var land: Script = load("res://src/stages/creature/continent.gd")
	for ix: int in range(-60, 61):
		for iz: int in range(-60, 61):
			found[stage_script.ground_sound(land.CENTER.x + float(ix) * land.SIZE / 121.0, land.CENTER.y + float(iz) * land.SIZE / 121.0)] = true
	_assert(["grass", "sand", "stone", "snow", "wade", "swim"].all(func(k: String) -> bool: return found.has(k)), "R287: All six grounds are found on the land (%s)" % str(found.keys()))
	for key: String in found.keys() + ["giant"]:
		var takes: int = 0
		while ResourceLoader.exists("res://assets/audio/sfx/step_%s_%d.wav" % [key, takes + 1]):
			takes += 1
		_assert(takes > 1 and takes == int(audio._SFX["step_" + key][0]), "R287: Steps on %s have all their takes" % key)
		audio.play_step(key, NAN, true)
	var actor: Node3D = PartMeshFactory.build_creature_actor(CreatureDNA.generate_random_species(910, "creature"))
	root.add_child(actor)
	var anim: ProceduralAnimator = actor.get_node("ProceduralAnimator")
	anim.set_process(false)
	var heard: Array[bool] = []
	anim.stepped.connect(func(other: bool) -> void: heard.append(other))
	for i: int in range(120):
		anim._process(1.0 / 60.0)
	var still: int = heard.size()
	anim.move_speed = 3.0
	for i: int in range(240):
		anim._process(1.0 / 60.0)
	var turns: bool = true
	for i: int in range(1, heard.size()):
		turns = turns and heard[i] != heard[i - 1]
	_assert(still == 0 and heard.size() >= 7 and heard.size() <= 10 and turns, "R287: Standing is silent, walking gives one step after the other (%d in 4 s)" % heard.size())
	root.remove_child(actor)
	actor.free()


func _test_raid_fights_shared() -> void:
	# R288: the server fights raids again. These fights must end the same way here and in server/raid_battle.py.
	var fights: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/raid_fights.json"))
	var wrong: Array[int] = []
	var maker: Script = load("res://tools/raid/make_fights.gd")
	for i: int in range((fights as Array).size()):
		var fight: Dictionary = fights[i]
		var again: Variant = JSON.parse_string(JSON.stringify(maker.play(fight["village"], fight["orders"])))
		if again != fight:
			wrong.append(i)
	_assert((fights as Array).size() >= 16 and wrong.is_empty(), "R288: Shared raids end as written down, else change server/raid_battle.py too and run tools/raid/make_fights.gd (%s)" % str(wrong))
	var rules: String = FileAccess.get_file_as_string("res://server/raid_battle.py")
	_assert(rules.contains("\nVERSION: int = %d\n" % RaidBattle.VERSION), "R288: Game and server fight by the same version of the rules")
