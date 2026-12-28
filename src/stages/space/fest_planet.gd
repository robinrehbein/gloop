class_name FestPlanet
extends Node3D

## The lasting festival planet of a bond, placed near the beacon in the galaxy.
## Reuses HomeVisits beams, tags and growing motion, plus existing CityKit/FloraKit/creature makers.

const CityKit = preload("res://src/visual/city_kit.gd")
const GALAXY_OFFSET: Vector3 = Vector3(-2.6, 0.0, 2.2)
const GROUND: float = HomeVisits.GROUND
const SEED: Vector3 = Vector3(17.3, 41.7, 29.1)
const TURN_SECONDS: float = 0.72
const RISE_WAIT: float = 1.05
const MIN_BTN: float = 46.0

var active: bool = false
var _stage: Node = null
var _bond: Node = null
var _world: Node3D = null
var _planet: MeshInstance3D = null
var _props: Node3D = null
var _beam: MeshInstance3D = null
var _beam_left: float = 0.0
var _beam_from: Vector3 = Vector3.ZERO
var _beam_to: Vector3 = Vector3.ZERO
var _things: Array[Dictionary] = []
var _chosen: String = ""
var _queue: Array = []
var _current: Dictionary = {}
var _rise_clock: float = 0.0
var _popped: bool = false
var _turn_from: Quaternion = Quaternion.IDENTITY
var _turn_to: Quaternion = Quaternion.IDENTITY
var _saved_vis: Dictionary = {}
var _dragging: bool = false
var _drag_moved: float = 0.0
var _ui: CanvasLayer = null
var _top_card: PanelContainer = null
var _title: Label = null
var _info: Label = null
var _back_btn: Button = null
var _next_btn: Button = null
var _row_panel: PanelContainer = null
var _row: HBoxContainer = null
var _orbs: Dictionary = {}
var _marker: Node3D = null
var _marker_pos: Vector3 = Vector3.ZERO
var _marker_tall: float = 1.4


func _init(stage: Node, bond: Node) -> void:
	_stage = stage
	_bond = bond


func begin() -> void:
	_build_world()
	_build_ui()


## Places the small festival planet marker next to the beacon in the galaxy view.
func mark_galaxy(parent: Node3D, beacon_pos: Vector3) -> void:
	clear_marker()
	_marker = Node3D.new()
	_marker.name = "FestPlanetMark"
	_marker_pos = beacon_pos + GALAXY_OFFSET
	_marker.position = _marker_pos
	parent.add_child(_marker)

	var orb: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.72
	sm.height = 1.44
	sm.radial_segments = 24
	sm.rings = 12
	orb.mesh = sm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.28, 0.84, 0.76)
	mat.emission_enabled = true
	mat.emission = Color(0.22, 0.72, 0.62)
	mat.emission_energy_multiplier = 0.65
	mat.roughness = 0.45
	orb.material_override = mat
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.add_child(orb)

	var ring: MeshInstance3D = _stage._make_halo_ring(1.12, 0.06, Color(1.0, 0.84, 0.42, 0.9), 32)
	ring.rotation_degrees = Vector3(18.0, 0.0, 12.0)
	_marker.add_child(ring)

	var tag: Label3D = HomeVisits.make_tag("Festplanet", 0.022)
	tag.modulate = Color(1.0, 0.90, 0.56)
	tag.position = Vector3(0.0, 1.35, 0.0)
	_marker.add_child(tag)


func clear_marker() -> void:
	if _marker != null and is_instance_valid(_marker):
		_marker.queue_free()
	_marker = null


func tap_galaxy(screen: Vector2) -> bool:
	if _marker == null or not is_instance_valid(_marker) or _stage._zoom_tier != _stage.ZoomTier.GALAXY:
		return false
	var at: Vector2 = _stage._cam.unproject_position(_marker.global_position)
	if at.distance_to(screen) > 40.0:
		return false
	open()
	return true


## Up to which thing the player has seen the planet. At home this belongs to the savegame:
## a new game counts its things from one again.
func seen_id() -> int:
	if SharedWorldManager.online_enabled:
		return SharedWorldManager.fest_seen(_bond_name())
	return int(_bond.fest_home.get("seen", 0))


func mark_seen(id: int) -> void:
	if SharedWorldManager.online_enabled:
		SharedWorldManager.mark_fest_seen(id, _bond_name())
	else:
		_bond.fest_home["seen"] = maxi(id, seen_id())


func _bond_name() -> String:
	return str(_bond.state.get("bond", {}).get("name", ""))


func fest_data() -> Dictionary:
	if _bond == null or _bond.state.is_empty():
		return FestRules.fresh()
	return _bond.state.get("fest", FestRules.fresh())


func open() -> void:
	if active or _bond == null or _bond.state.get("bond", {}).is_empty():
		return
	if _bond.is_card_open():
		_bond.close_card()
	AudioSynth.play_click()
	active = true
	_chosen = ""
	_dragging = false
	_queue.clear()
	_current = {}
	_beam_left = 0.0
	_saved_vis = {
		"galaxy": _stage._galaxy_group.visible,
		"system": _stage._system_group.visible,
		"planet": _stage._planet_group.visible,
		"combat": _stage._combat_group.visible,
		"ship": _stage._ship.visible,
		"hud": _stage._hud_canvas.visible,
		"signs": _stage._signs.visible if _stage._signs != null else false,
	}
	_stage._galaxy_group.visible = false
	_stage._system_group.visible = false
	_stage._planet_group.visible = false
	_stage._combat_group.visible = false
	_stage._ship.visible = false
	_stage._hud_canvas.visible = false
	if _stage._signs != null:
		_stage._signs.visible = false
	TouchInput.set_gameplay_capture(false)
	_world.visible = true
	_ui.visible = true
	_planet.quaternion = Quaternion.IDENTITY
	_populate(true)
	_sync_ui()


func close() -> void:
	if not active:
		return
	AudioSynth.play_click()
	_finish_rising()
	active = false
	_chosen = ""
	_dragging = false
	_beam_left = 0.0
	_beam.visible = false
	_world.visible = false
	_ui.visible = false
	_stage._galaxy_group.visible = bool(_saved_vis.get("galaxy", false))
	_stage._system_group.visible = bool(_saved_vis.get("system", false))
	_stage._planet_group.visible = bool(_saved_vis.get("planet", false))
	_stage._combat_group.visible = bool(_saved_vis.get("combat", false))
	_stage._ship.visible = bool(_saved_vis.get("ship", true))
	_stage._hud_canvas.visible = bool(_saved_vis.get("hud", true))
	if _stage._signs != null:
		_stage._signs.visible = bool(_saved_vis.get("signs", false))
	TouchInput.set_gameplay_capture(true)
	_stage._sync_hud_geometry()


## Rebuilds displayed props. When `animate_new` is true, items added since last visit rise one by one.
func _populate(animate_new: bool) -> void:
	for old: Node in _props.get_children():
		_props.remove_child(old)
		old.queue_free()
	_things.clear()
	var data: Dictionary = fest_data()
	var items: Array = data.get("items", [])
	var seen: int = seen_id() if animate_new else FestRules.max_id(items)
	var fresh: Array = FestRules.new_since(items, seen) if animate_new else []
	var fresh_ids: Dictionary = {}
	for one: Dictionary in fresh:
		fresh_ids[int(one["id"])] = true
	for one: Dictionary in items:
		if not fresh_ids.has(int(one["id"])):
			_put(one, true)
	if not fresh.is_empty():
		_queue = fresh.duplicate()
		_start_next_rise()
	elif animate_new:
		var max_i: int = FestRules.max_id(items)
		if max_i > seen:
			mark_seen(max_i)
	_update_status()


func refresh() -> void:
	if not active:
		return
	if not _current.is_empty() or not _queue.is_empty():
		_update_status()
		return
	_populate(false)
	_sync_ui()


func _start_next_rise() -> void:
	if _queue.is_empty():
		_current = {}
		var data: Dictionary = fest_data()
		mark_seen(FestRules.max_id(data.get("items", [])))
		AudioSynth.play_evolve()
		_update_status()
		_sync_ui()
		return
	_current = _queue.pop_front()
	_rise_clock = 0.0
	_popped = false
	var thing: Dictionary = _put(_current, false)
	(thing["body"] as Node3D).scale = Vector3.ONE * 0.01
	thing["named"] = false
	_current["_thing"] = thing
	_turn_from = _planet.quaternion
	var dir: Vector3 = FestRules.direction(_current)
	var now_dir: Vector3 = (_turn_from * dir).normalized()
	_turn_to = (Quaternion(now_dir, HomeVisits.STAGE_SPOT.normalized()) * _turn_from).normalized()
	_update_status()
	_sync_ui()


func _finish_rising() -> void:
	if not _current.is_empty():
		var thing: Dictionary = _current.get("_thing", {})
		if not thing.is_empty():
			var body: Node3D = thing["body"]
			if is_instance_valid(body):
				body.scale = Vector3.ONE
			thing["named"] = true
	for one: Dictionary in _queue:
		_put(one, true)
	_queue.clear()
	_current = {}
	_beam_left = 0.0
	var data: Dictionary = fest_data()
	var max_i: int = FestRules.max_id(data.get("items", []))
	if max_i > 0:
		mark_seen(max_i)
	_update_status()
	_sync_ui()


func _put(one: Dictionary, visible_now: bool) -> Dictionary:
	var holder: Node3D = Node3D.new()
	holder.name = "FestItem_%d" % int(one.get("id", 0))
	var dir: Vector3 = FestRules.direction(one)
	holder.position = dir * GROUND
	_orient_to_normal(holder, dir)
	var body: Node3D = make_thing(one)
	body.scale = Vector3.ONE if visible_now else Vector3.ONE * 0.01
	holder.add_child(body)
	var tag: Label3D = HomeVisits.make_tag(str(one["by"]), 0.009)
	tag.position.y = 2.05 if str(one["kind"]) == "statue" else 2.25
	holder.add_child(tag)
	_props.add_child(holder)
	var thing: Dictionary = {
		"node": holder,
		"body": body,
		"tag": tag,
		"named": visible_now,
		"phase": float(_things.size()) * 1.3,
	}
	_things.append(thing)
	return thing


static func _orient_to_normal(node: Node3D, normal: Vector3) -> void:
	var up: Vector3 = normal.normalized()
	var ref: Vector3 = Vector3.RIGHT if absf(up.y) > 0.92 else Vector3.UP
	var x_axis: Vector3 = ref.cross(up).normalized()
	var z_axis: Vector3 = x_axis.cross(up).normalized()
	node.basis = Basis(x_axis, up, z_axis)


## Builds one of the six festival items using only existing makers and geometry kits.
static func make_thing(one: Dictionary) -> Node3D:
	var root: Node3D = Node3D.new()
	var kind: String = str(one.get("kind", "grove"))
	var tint: Color = Color.from_string(str(one.get("tint", "5ce0c8")), Color("5ce0c8"))
	match kind:
		"grove":
			var offsets: Array[Array] = [
				[Vector3(0.0, 0.0, 0.0), 0.72],
				[Vector3(-0.55, 0.0, 0.32), 0.50],
				[Vector3(0.52, 0.0, -0.26), 0.46],
			]
			for pair: Array in offsets:
				var tree: Node3D = HomeVisits.make_thing({"kind": "tree", "tint": tint.to_html(false), "look": {}})
				tree.position = pair[0] as Vector3
				tree.scale = Vector3.ONE * float(pair[1])
				root.add_child(tree)
		"fountain":
			var b: CityKit.Builder = CityKit.Builder.new()
			b.revolve(CityKit.PROFILE_BASIN, Vector3(0.0, -0.06, 0.0), 0.92, 0.24, Vector2.ZERO, CityKit.PEARL, 0.0, false, Vector2.ONE, 16)
			b.revolve(CityKit.PROFILE_POOL, Vector3(0.0, -0.03, 0.0), 0.86, 0.24, Vector2.ZERO, Color(0.28, 0.86, 0.92), 0.0, true, Vector2.ONE, 16)
			b.revolve(CityKit.PROFILE_CHIMNEY, Vector3(0.0, 0.06, 0.0), 0.18, 0.88, Vector2.ZERO, CityKit.PEARL, 0.0, false, Vector2.ONE, 12)
			b.revolve(CityKit.PROFILE_POD, Vector3(0.0, 0.82, 0.0), 0.28, 0.36, Vector2.ZERO, Color(0.52, 0.94, 1.0), 0.0, true, Vector2.ONE, 12)
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = b.commit()
			mi.material_override = CityKit.make_tower_material(tint)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
		"lantern":
			var bl: CityKit.Builder = CityKit.Builder.new()
			bl.revolve(CityKit.PROFILE_BASIN, Vector3(0.0, -0.06, 0.0), 0.36, 0.14, Vector2.ZERO, CityKit.PLUM, 0.0, false, Vector2.ONE, 10)
			bl.revolve(CityKit.PROFILE_TOWER, Vector3(0.0, 0.04, 0.0), 0.14, 1.38, Vector2.ZERO, CityKit.INK, 0.0, false, Vector2.ONE, 10)
			bl.revolve(CityKit.PROFILE_POD, Vector3(0.0, 1.24, 0.0), 0.28, 0.44, Vector2.ZERO, CityKit.LAMP_WARM, 0.0, true, Vector2.ONE, 12)
			var mil: MeshInstance3D = MeshInstance3D.new()
			mil.mesh = bl.commit()
			mil.material_override = CityKit.make_tower_material(tint.lerp(CityKit.LAMP_WARM, 0.45))
			mil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mil)
		"statue":
			var ped_b: CityKit.Builder = CityKit.Builder.new()
			ped_b.revolve(CityKit.PROFILE_BASIN, Vector3(0.0, -0.06, 0.0), 0.64, 0.30, Vector2.ZERO, CityKit.PEARL, 0.0, false, Vector2.ONE, 12)
			var ped: MeshInstance3D = MeshInstance3D.new()
			ped.mesh = ped_b.commit()
			ped.material_override = CityKit.make_tower_material(tint)
			ped.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(ped)
			var look: Dictionary = one.get("look", {})
			if not look.is_empty():
				var beast: Node3D = HomeVisits.make_thing({"kind": "animal", "tint": tint.to_html(false), "look": look})
				beast.position.y = 0.22
				beast.scale = Vector3.ONE * 0.85
				root.add_child(beast)
			else:
				var sort_idx: int = absi(int(one.get("id", 0))) % 3
				var mini_beast: MeshInstance3D = MeshInstance3D.new()
				mini_beast.mesh = PlanetWork.beast_mesh(sort_idx)
				mini_beast.position.y = 0.22
				mini_beast.scale = Vector3.ONE * 1.1
				mini_beast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(mini_beast)
		"stage":
			var deck_b: CityKit.Builder = CityKit.Builder.new()
			deck_b.revolve(CityKit.PROFILE_BASIN, Vector3(0.0, -0.06, 0.0), 1.05, 0.22, Vector2.ZERO, CityKit.PEARL, 0.0, false, Vector2.ONE, 16)
			var deck: MeshInstance3D = MeshInstance3D.new()
			deck.mesh = deck_b.commit()
			deck.material_override = CityKit.make_tower_material(tint)
			deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(deck)
			var pav: MeshInstance3D = CityKit.make_building("entertainment", tint)
			pav.position.y = 0.14
			pav.scale = Vector3.ONE * 2.4
			pav.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(pav)
		"arch":
			var variant: int = absi(int(one.get("id", 0))) % FloraKit.ARCH_VARIANTS
			var arch: MeshInstance3D = FloraKit.make_arch(variant, 0.34)
			arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(arch)
	return root


func can_place_now() -> bool:
	var data: Dictionary = fest_data()
	var day: int = FestRules.utc_day(int(Time.get_unix_time_from_system()))
	if int(data.get("sites", 0)) <= 0:
		return false
	if SharedWorldManager.online_enabled:
		if bool(data.get("placed_today", false)):
			return false
		return not FestRules.has_placed_on_day(data.get("items", []), SharedWorldManager.player_id, day)
	return FestRules.can_place(data, SharedWorldManager.player_id, day)


func _choose(kind: String) -> void:
	AudioSynth.play_click()
	if not _current.is_empty():
		_finish_rising()
	if not can_place_now():
		_chosen = ""
		_sync_ui()
		_update_status()
		return
	_chosen = "" if _chosen == kind else kind
	_sync_ui()
	_update_status()


func _input(event: InputEvent) -> void:
	if not active:
		return
	# A mouse arrives here as touch as well (project setting), so touch alone counts each move once.
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.index != 0:
			return
		if st.pressed:
			_dragging = true
			_drag_moved = 0.0
		else:
			if _dragging and _drag_moved < 12.0:
				_handle_tap(st.position)
			_dragging = false
	elif event is InputEventScreenDrag and _dragging and (event as InputEventScreenDrag).index == 0:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		_drag_moved += sd.relative.length()
		_spin(sd.relative)


func _spin(rel: Vector2) -> void:
	if not _current.is_empty():
		return
	var q_y: Quaternion = Quaternion(Vector3.UP, rel.x * 0.0075)
	var q_x: Quaternion = Quaternion(Vector3.RIGHT, rel.y * 0.0075)
	_planet.quaternion = (q_y * q_x * _planet.quaternion).normalized()


func _handle_tap(screen: Vector2) -> void:
	if _is_over_ui(screen) or _chosen.is_empty() or not _current.is_empty():
		return
	var origin: Vector3 = _stage._cam.project_ray_origin(screen)
	var ray: Vector3 = _stage._cam.project_ray_normal(screen)
	var hit: PackedVector3Array = Geometry3D.segment_intersects_sphere(origin, origin + ray * 80.0, Vector3.ZERO, GROUND)
	if hit.is_empty():
		_info.text = "Tipp auf den Festplaneten selbst."
		return
	var dir: Vector3 = _planet.to_local(hit[0]).normalized()
	_place(_chosen, dir)


func _is_over_ui(screen: Vector2) -> bool:
	for panel: Control in [_top_card, _row_panel]:
		if panel != null and panel.visible and panel.get_global_rect().has_point(screen):
			return true
	return false


func _place(kind: String, dir: Vector3) -> void:
	_chosen = ""
	_sync_ui()
	var look: Dictionary = GameState.active_creature_dna if kind == "statue" else {}
	var tint: String = FestRules.tint_of_dna(GameState.active_creature_dna)
	var spot: Array = FestRules.spot_array(dir)
	var ok: bool = await _bond.do_fest(kind, spot, tint, look)
	if not is_inside_tree() or not active:
		return
	if not ok:
		_info.text = "Das geht gerade nicht. Prüfe Bauplatz und Tageslimit."
		return
	# The new thing rises like those of the others: seen from the side, with light from above.
	_populate(true)
	_sync_ui()


func tick(delta: float, cam: Camera3D) -> void:
	if not active:
		return
	if not _current.is_empty():
		HomeVisits.place_camera_view(cam)
	else:
		var dist: float = 27.0 if LayoutManager.is_portrait else 20.5
		cam.fov = 58.0
		cam.look_at_from_position(Vector3(0.0, 2.2, dist), Vector3(0.0, -0.3 if LayoutManager.is_portrait else -0.4, 0.0))
	for thing: Dictionary in _things:
		var node: Node3D = thing["node"]
		if is_instance_valid(node):
			(thing["tag"] as Label3D).visible = bool(thing["named"]) and node.global_position.normalized().dot(cam.global_position.normalized()) > 0.35
	_tick_beam(delta)
	if not _current.is_empty():
		_rise_clock += delta
		_planet.quaternion = _turn_from.slerp(_turn_to, smoothstep(0.0, TURN_SECONDS, _rise_clock)).normalized()
		if _rise_clock >= TURN_SECONDS and not _popped:
			_popped = true
			var thing: Dictionary = _current["_thing"]
			HomeVisits.grow_body(thing["body"])
			thing["named"] = true
			var at: Vector3 = (thing["node"] as Node3D).global_position
			_shine(at + Vector3.UP * 3.2, at, 1.0)
			AudioSynth.play_sing(1.1)
		if _rise_clock >= TURN_SECONDS + RISE_WAIT:
			_start_next_rise()
	_place_ui()


func _shine(from: Vector3, to: Vector3, seconds: float) -> void:
	_beam_from = from
	_beam_to = to
	_beam_left = seconds


func _tick_beam(delta: float) -> void:
	_beam.visible = _beam_left > 0.0
	if not _beam.visible:
		return
	_beam_left -= delta
	var line: Vector3 = _beam_from - _beam_to
	if line.length() < 0.1:
		return
	var wide: float = clampf(_beam_left * 4.0, 0.0, 1.0)
	_beam.quaternion = Quaternion(Vector3.UP, line.normalized())
	_beam.scale = Vector3(wide, line.length(), wide)
	_beam.position = (_beam_from + _beam_to) * 0.5


func _update_status() -> void:
	var bond: Dictionary = _bond.state.get("bond", {}) if _bond != null else {}
	var called: String = str(bond.get("name", "Bund"))
	_title.text = "Festplanet der " + called.trim_prefix("Bund der ") if called.begins_with("Bund der ") else called
	if not _current.is_empty():
		_info.text = "%s setzt %s." % [str(_current["by"]), FestRules.WHAT[str(_current["kind"])]]
		return
	var data: Dictionary = fest_data()
	var sites: int = int(data.get("sites", 0))
	var count: int = (data.get("items", []) as Array).size()
	if not _chosen.is_empty():
		_info.text = "Tipp auf den Planeten: Wo soll %s stehen?" % FestRules.WHAT[_chosen]
	elif sites <= 0:
		_info.text = "Kein Bauplatz frei (%d/%d). Speist das Leuchtfeuer." % [count, FestRules.MAX_THINGS]
	elif not can_place_now():
		_info.text = "Heute schon gebaut · %d Bauplätze · %d/%d" % [sites, count, FestRules.MAX_THINGS]
	else:
		_info.text = "%d Bauplätze frei · %d/%d Dinge" % [sites, count, FestRules.MAX_THINGS]


func _sync_ui() -> void:
	var rising: bool = not _current.is_empty()
	_next_btn.visible = rising
	_row_panel.visible = not rising
	var allowed: bool = can_place_now()
	for kind: String in _orbs:
		var orb: Button = _orbs[kind]
		orb.disabled = not allowed
		UITheme.set_orb_active(orb, kind == _chosen, UITheme.ACCENT_AMBER)


func _build_world() -> void:
	_world = Node3D.new()
	_world.name = "FestPlanetWorld"
	_world.visible = false
	add_child(_world)

	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 6.5
	sm.height = 13.0
	sm.radial_segments = 64
	sm.rings = 32
	_planet = MeshInstance3D.new()
	_planet.mesh = sm
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/planet_world.gdshader")
	mat.set_shader_parameter("deep_color", Color(0.08, 0.34, 0.48))
	mat.set_shader_parameter("shallow_color", Color(0.16, 0.62, 0.64))
	mat.set_shader_parameter("shore_color", Color(0.88, 0.80, 0.54))
	mat.set_shader_parameter("low_color", Color(0.28, 0.68, 0.42))
	mat.set_shader_parameter("high_color", Color(0.44, 0.72, 0.36))
	mat.set_shader_parameter("rock_color", Color(0.56, 0.52, 0.46))
	mat.set_shader_parameter("peak_color", Color(0.94, 0.90, 0.82))
	mat.set_shader_parameter("seed", SEED)
	mat.set_shader_parameter("sea", 0.36)
	mat.set_shader_parameter("cap", 0.96)
	mat.set_shader_parameter("sea_glow", 0.0)
	mat.set_shader_parameter("sea_rough", 0.32)
	mat.set_shader_parameter("dunes", 0.0)
	mat.set_shader_parameter("frost", 0.2)
	mat.set_shader_parameter("moving", 1.0)
	_planet.material_override = mat
	_world.add_child(_planet)

	var cloud_sm: SphereMesh = SphereMesh.new()
	cloud_sm.radius = 6.72
	cloud_sm.height = 13.44
	cloud_sm.radial_segments = 48
	cloud_sm.rings = 24
	var clouds: MeshInstance3D = MeshInstance3D.new()
	clouds.mesh = cloud_sm
	var cmat: ShaderMaterial = AssetLib.make_clouds_material()
	cmat.set_shader_parameter("cloud_color", Color(0.96, 0.98, 1.0))
	cmat.set_shader_parameter("scatter", Color(0.46, 0.52, 0.58))
	clouds.material_override = cmat
	_planet.add_child(clouds)

	var atmo_sm: SphereMesh = SphereMesh.new()
	atmo_sm.radius = 7.35
	atmo_sm.height = 14.70
	atmo_sm.radial_segments = 48
	atmo_sm.rings = 24
	var atmo: MeshInstance3D = MeshInstance3D.new()
	atmo.mesh = atmo_sm
	var amat: ShaderMaterial = ShaderMaterial.new()
	amat.shader = load("res://src/shaders/planet_atmosphere.gdshader")
	amat.set_shader_parameter("body_share", 6.5 / 7.35)
	amat.set_shader_parameter("atmosphere_color", Color(0.46, 0.92, 0.84, 1.0))
	amat.set_shader_parameter("intensity", 1.2)
	atmo.material_override = amat
	_world.add_child(atmo)

	_props = Node3D.new()
	_props.name = "FestProps"
	_planet.add_child(_props)

	_beam = HomeVisits.make_beam()
	_world.add_child(_beam)


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 13
	_ui.visible = false
	add_child(_ui)

	_top_card = PanelContainer.new()
	_top_card.name = "FestTopCard"
	_top_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.BG_PANEL, UITheme.GLASS_RIM, 16, 1))
	_ui.add_child(_top_card)
	var top_box: HBoxContainer = HBoxContainer.new()
	top_box.add_theme_constant_override("separation", 8)
	_top_card.add_child(top_box)
	var text_col: VBoxContainer = VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)
	top_box.add_child(text_col)
	_title = _stage._visits._make_label(16)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.add_theme_color_override("font_color", StarBond.GOLD)
	_info = _stage._visits._make_label(12)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text_col.add_child(_title)
	text_col.add_child(_info)
	_next_btn = UITheme.make_primary_button("Weiter", Vector2(88.0, 44.0))
	_next_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_next_btn.visible = false
	_next_btn.pressed.connect(_finish_rising)
	top_box.add_child(_next_btn)
	_back_btn = UITheme.make_secondary_button("Zurück", Vector2(88.0, 44.0))
	_back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_btn.pressed.connect(close)
	top_box.add_child(_back_btn)

	var row_sb: StyleBoxFlat = UITheme.make_panel_style(UITheme.BG_PANEL, UITheme.GLASS_RIM, 18, 1)
	row_sb.content_margin_left = 8.0
	row_sb.content_margin_right = 8.0
	row_sb.content_margin_top = 6.0
	row_sb.content_margin_bottom = 6.0
	_row_panel = PanelContainer.new()
	_row_panel.name = "FestRow"
	_row_panel.add_theme_stylebox_override("panel", row_sb)
	_ui.add_child(_row_panel)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 6)
	_row_panel.add_child(_row)
	for kind: String in FestRules.KINDS:
		var slot: VBoxContainer = VBoxContainer.new()
		slot.alignment = BoxContainer.ALIGNMENT_CENTER
		slot.add_theme_constant_override("separation", 2)
		var orb: Button = UITheme.make_action_orb(FestRules.ICONS[kind], "", UITheme.ACCENT_AMBER, MIN_BTN)
		orb.tooltip_text = FestRules.NAMES[kind]
		orb.pressed.connect(_choose.bind(kind))
		slot.add_child(orb)
		var cap: Label = Label.new()
		cap.text = FestRules.NAMES[kind]
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.add_theme_font_override("font", UITheme.get_ui_font(700))
		cap.add_theme_font_size_override("font_size", 10)
		cap.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(cap)
		_orbs[kind] = orb
		_row.add_child(slot)


func _place_ui() -> void:
	var view: Vector2 = LayoutManager.viewport_size
	var pad_x: float = 8.0
	var top_y: float = 8.0 + float(LayoutManager.safe_area_insets.get("top", 0.0))
	var bot_pad: float = 8.0 + float(LayoutManager.safe_area_insets.get("bottom", 0.0))
	# The pause button of the game stays in the corner on the right.
	var gear: float = float(LayoutManager.get_top_right_gear_clearance())
	_top_card.custom_minimum_size.x = minf(560.0, view.x - pad_x - gear)
	_top_card.reset_size()
	_top_card.position = Vector2(maxf(pad_x, minf((view.x - _top_card.size.x) * 0.5, view.x - gear - _top_card.size.x)), top_y)
	_row_panel.reset_size()
	_row_panel.position = Vector2(
		clampf((view.x - _row_panel.size.x) * 0.5, pad_x, maxf(pad_x, view.x - _row_panel.size.x - pad_x)),
		view.y - _row_panel.size.y - bot_pad
	)
