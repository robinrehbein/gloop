class_name CityBuilder
extends Control

## Builds in the city itself: the camera flies down, buildings are dragged from the tray onto
## glowing places, or from place to place. While one is in the hand every place tells what it would
## change there, and arches of light join neighbours that work together.

const CityKit = preload("res://src/visual/city_kit.gd")
const Planner = preload("res://src/stages/civ/civ_city_planner.gd")
const Nav = preload("res://src/stages/civ/civ_globe_nav.gd")
const KINDS: Array[String] = ["house", "entertainment", "factory", "turret"]
const REFUND: int = 150
const RING_R: float = 0.84
const SLOT_PX: float = 84.0
const DRAG_FROM: float = 12.0
const LOOK_DOWN: float = 1.02
## The town hall ducks while building, so it hides no place.
const HALL_DUCKS: float = 0.42
const HINT: String = "Zieh ein Gebäude auf einen leuchtenden Platz. Parks tun Häusern gut, Fabriken neben Häusern bringen Lumen."
const JOY: Color = Color(0.48, 1.0, 0.76)
const COIN: Color = Color(1.0, 0.80, 0.34)
const WARN: Color = Color(1.0, 0.56, 0.52)

var city_idx: int = -1
## What is in the hand, and the place it was taken from; -1 means it is new.
var hand: String = ""
var hand_from: int = -1
var chosen: int = -1

var _stage: Node = null
var _in: float = 0.0
var _turn: float = 0.0
var _turn_goal: float = 0.0
var _time: float = 0.0
var _spots: Array[Button] = []
var _spot_at: Array[Vector2] = []
var _cards: Dictionary = {}
var _tray: PanelContainer = null
var _side: HBoxContainer = null
var _tear: Button = null
var _rings: Array[MeshInstance3D] = []
var _lines: Node3D = null
var _links: Array[Dictionary] = []
var _ghost: Node3D = null
var _effects: Array = []
var _press_at: Vector2 = Vector2.INF
var _pointer: Vector2 = Vector2.INF
var _dragging: bool = false
var _hover: int = -1
var _spinning: bool = false


func _init(stage: Node) -> void:
	_stage = stage
	name = "CityBuilder"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	for i: int in range(Planner.SLOT_COUNT):
		var spot: Button = Button.new()
		spot.name = "Slot_%d" % i
		spot.size = Vector2.ONE * SLOT_PX
		for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			spot.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		spot.pressed.connect(_on_spot.bind(i))
		spot.gui_input.connect(_on_drag_input.bind(spot, i))
		add_child(spot)
		_spots.append(spot)
		_spot_at.append(Vector2.ZERO)
	_tear = UITheme.make_action_orb("close", "+%d" % REFUND, UITheme.ACCENT_RED, 50.0)
	_tear.name = "TearDown"
	_tear.tooltip_text = "Abreißen"
	_tear.pressed.connect(func() -> void: tear_down(chosen))
	_tear.visible = false
	add_child(_tear)
	_build_tray()


func _build_tray() -> void:
	_tray = PanelContainer.new()
	_tray.name = "BuildTray"
	var glass: StyleBoxFlat = UITheme.make_panel_style(Color(0.024, 0.088, 0.106, 0.82), Color(0.36, 0.95, 0.88, 0.44), 24, 1)
	glass.set_content_margin_all(8.0)
	_tray.add_theme_stylebox_override("panel", glass)
	add_child(_tray)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_tray.add_child(row)
	for kind: String in KINDS:
		var card: Button = Button.new()
		card.name = "Card_" + kind
		card.tooltip_text = TownRules.guard_hint(kind)
		UITheme._set_bare_styles(card, 2.0, 2.0)
		UITheme.set_gel(card, Planner.BUILDING_COLORS[kind], 0.42, 18.0)
		card.pressed.connect(_on_card.bind(kind))
		card.gui_input.connect(_on_drag_input.bind(card, -1, kind))
		row.add_child(card)
		var guard_target: String = str(TownRules.GUARD_TARGETS.get(kind, ""))
		var photo: TextureRect = TextureRect.new()
		photo.texture = _photograph(kind)
		photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		photo.set_anchors_preset(Control.PRESET_FULL_RECT)
		photo.offset_bottom = -34.0
		photo.offset_top = 15.0 if not guard_target.is_empty() else 2.0
		card.add_child(photo)
		if not guard_target.is_empty():
			var badge: HBoxContainer = HBoxContainer.new()
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.alignment = BoxContainer.ALIGNMENT_CENTER
			badge.add_theme_constant_override("separation", 2)
			badge.set_anchors_preset(Control.PRESET_TOP_WIDE)
			badge.offset_top = 3.0
			badge.offset_bottom = 17.0
			var shield: TextureRect = TextureRect.new()
			shield.texture = AssetLib.icon("shield", 24)
			shield.custom_minimum_size = Vector2(11.0, 11.0)
			shield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			shield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			shield.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.add_child(shield)
			var g_lbl: Label = Label.new()
			g_lbl.text = guard_target
			g_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			g_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
			g_lbl.add_theme_font_size_override("font_size", 10)
			g_lbl.add_theme_color_override("font_color", Color(0.76, 0.94, 1.0))
			g_lbl.add_theme_color_override("font_outline_color", UITheme.INK)
			g_lbl.add_theme_constant_override("outline_size", 4)
			badge.add_child(g_lbl)
			card.add_child(badge)
		var title: Label = _make_label(str(Planner.BUILDING_LABELS[kind]), 14, -37.0)
		var cost: Label = _make_label("%d" % int(Planner.BUILDING_COSTS[kind]), 13, -20.0)
		cost.add_theme_color_override("font_color", COIN)
		card.add_child(title)
		card.add_child(cost)
		_cards[kind] = card
	_side = HBoxContainer.new()
	_side.name = "BuildActions"
	_side.add_theme_constant_override("separation", 14)
	add_child(_side)
	var hall: Button = UITheme.make_action_orb("build", "Rathaus", UITheme.ACCENT_BLUE, 54.0)
	hall.pressed.connect(func() -> void: GameState.open_editor("building", GameState.Stage.CIV))
	_side.add_child(hall)
	var done: Button = UITheme.make_action_orb("check", "Fertig", UITheme.ACCENT_GREEN, 54.0)
	done.name = "BuildDone"
	done.pressed.connect(func() -> void: _stage._close_city_planner())
	_side.add_child(done)


func _make_label(text: String, font_size: int, top: float) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = top
	l.offset_bottom = top + 17.0
	l.add_theme_font_override("font", UITheme.get_ui_font(700))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", UITheme.INK)
	l.add_theme_constant_override("outline_size", 5)
	return l


## A picture of the building as it will stand in the city.
func _photograph(kind: String) -> Texture2D:
	var view: SubViewport = SubViewport.new()
	view.size = Vector2i(192, 192)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	view.add_child(CityKit.make_building(kind, Planner.AQUA_MINT))
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 38.0, 0.0)
	sun.light_energy = 1.5
	view.add_child(sun)
	var cam: Camera3D = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.98
	var env: Environment = Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.66, 0.78, 0.94)
	env.ambient_light_energy = 0.7
	cam.environment = env
	view.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.55, 2.2), Vector3(0.0, 0.24, 0.0))
	return view.get_texture()


# --- Opening and closing --------------------------------------------------------------------------

func open(idx: int) -> void:
	_duck_hall(0.0)
	_clear_scene()
	city_idx = idx
	visible = true
	_turn = 0.0
	_turn_goal = 0.0
	chosen = -1
	_drop_hand()
	var root: Node3D = _root()
	if root != null:
		_lines = Node3D.new()
		_lines.name = "CityBuildLight"
		root.add_child(_lines)
		for i: int in range(Planner.SLOT_COUNT):
			var ring: MeshInstance3D = _stage._make_collar("BuildPlace", 0.225, 0.262, _glow(JOY, 0.8))
			ring.position = _place(i) + Vector3(0.0, 0.03, 0.0)
			_lines.add_child(ring)
			_rings.append(ring)
	layout()
	refresh()


func close() -> void:
	visible = false
	_drop_hand()
	chosen = -1
	_clear_scene()


func _clear_scene() -> void:
	if is_instance_valid(_lines):
		_lines.queue_free()
	_lines = null
	_rings.clear()
	_links.clear()


func is_away() -> bool:
	return _in > 0.0


func city() -> Dictionary:
	return _stage._cities[city_idx] if city_idx >= 0 and city_idx < _stage._cities.size() else {}


func _slots() -> Array:
	return city().get("slots", [])


## The city node, whose own axes the places are laid out in.
func _root() -> Node3D:
	var ring: Node3D = city().get("slot_ring_node") as Node3D
	return ring.get_parent() as Node3D if ring != null and is_instance_valid(ring) else null


func _place(i: int) -> Vector3:
	var ang: float = float(i) * TAU / float(Planner.SLOT_COUNT)
	return Vector3(cos(ang) * RING_R, CityKit.GROUND_TOP, sin(ang) * RING_R)


static func _glow(col: Color, alpha: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col, alpha)
	return mat


func layout() -> void:
	var view: Vector2 = LayoutManager.viewport_size
	var safe: Dictionary = LayoutManager.safe_area_insets
	var left: float = float(safe.get("left", 0.0)) + 10.0
	var right: float = float(safe.get("right", 0.0)) + 10.0
	var bottom: float = float(safe.get("bottom", 0.0)) + 10.0
	var card_w: float = clampf((view.x - left - right - 40.0) / 4.0, 60.0, 100.0)
	for kind: String in _cards:
		(_cards[kind] as Button).custom_minimum_size = Vector2(card_w, card_w + 18.0)
	var tray: Vector2 = Vector2(card_w * 4.0 + 40.0, card_w + 34.0)
	_tray.size = tray
	_tray.position = Vector2(left + (view.x - left - right - tray.x) * 0.5, view.y - bottom - tray.y)
	var side: Vector2 = Vector2(122.0, 54.0)
	_side.size = side
	# Beside the tray if there is room, otherwise above it.
	var beside: bool = view.x - right - side.x - 20.0 > _tray.position.x + tray.x
	_side.position = Vector2(view.x - right - side.x - 6.0, view.y - bottom - 28.0 - side.y if beside else _tray.position.y - side.y - 32.0)


# --- Building -------------------------------------------------------------------------------------

func cost_at(i: int, kind: String) -> int:
	return maxi(0, int(Planner.BUILDING_COSTS[kind]) - (REFUND if str(_slots()[i]) != "empty" else 0))


func build(i: int, kind: String) -> bool:
	var slots: Array = _slots()
	if i < 0 or i >= slots.size() or not KINDS.has(kind) or str(slots[i]) == kind:
		return false
	var cost: int = cost_at(i, kind)
	if GameState.sporebucks < cost:
		_stage._set_status("Es fehlen %d Lumen." % (cost - GameState.sporebucks))
		AudioSynth.play_undo()
		return false
	GameState.add_sporebucks(-cost)
	slots[i] = kind
	AudioSynth.play_build()
	_changed(i)
	return true


## Moving is free; a building that already stands there trades places.
func move(from: int, to: int) -> bool:
	var slots: Array = _slots()
	if from == to or mini(from, to) < 0 or maxi(from, to) >= slots.size() or slots[from] == slots[to]:
		return false
	var kind: String = slots[from]
	slots[from] = slots[to]
	slots[to] = kind
	AudioSynth.play_build()
	_changed(to)
	return true


func tear_down(i: int) -> bool:
	var slots: Array = _slots()
	if i < 0 or i >= slots.size() or str(slots[i]) == "empty":
		return false
	slots[i] = "empty"
	GameState.add_sporebucks(REFUND)
	AudioSynth.play_delete_whoosh()
	chosen = -1
	_changed(i)
	return true


func _changed(i: int) -> void:
	var c: Dictionary = city()
	Planner.rebuild_city_slot_meshes(c, i)
	var root: Node3D = _root()
	if root != null and _stage._vfx != null:
		_stage._vfx.spawn_spark_burst(_stage._globe_root, c["normal"], Planner.BUILDING_COLORS.get(_slots()[i], JOY), 8)
	refresh()


## What the city would be like with another plan: [income, happiness, defence] compared to now.
func effect(slots: Array) -> Array:
	var c: Dictionary = city()
	var own: Array = c["slots"]
	var hp: float = float(c["hp"])
	var before: Array = _numbers(c)
	c["slots"] = slots
	_stage._recompute_all_city_stats()
	var after: Array = _numbers(c)
	c["slots"] = own
	_stage._recompute_all_city_stats()
	c["hp"] = minf(hp, float(c["max_hp"]))
	return [after[0] - before[0], after[1] - before[1], after[2] - before[2]]


static func _numbers(c: Dictionary) -> Array:
	return [roundi(float(c["income_per_sec"])), roundi(float(c["happiness"]) * 100.0), roundi(float(c["max_hp"]))]


func _plan_with(i: int) -> Array:
	var plan: Array = _slots().duplicate()
	if hand_from >= 0:
		plan[hand_from] = plan[i]
	plan[i] = hand
	return plan


## Neighbours that work together: [place, "joy" or "coin"].
static func pairs(slots: Array) -> Array:
	var out: Array = []
	for i: int in range(slots.size()):
		var two: Array = [str(slots[i]), str(slots[(i + 1) % slots.size()])]
		if two.has("house") and two.has("entertainment"):
			out.append([i, "joy"])
		elif two.has("house") and two.has("factory"):
			out.append([i, "coin"])
	return out


func refresh() -> void:
	if city().is_empty():
		return
	_stage._recompute_all_city_stats()
	var slots: Array = _slots()
	_effects.clear()
	for i: int in range(slots.size()):
		_effects.append(effect(_plan_with(i)) if not hand.is_empty() and str(slots[i]) != hand and i != hand_from else [])
	for kind: String in _cards:
		var card: Button = _cards[kind]
		var affordable: bool = GameState.sporebucks >= int(Planner.BUILDING_COSTS[kind]) - REFUND
		card.modulate = Color.WHITE if affordable else Color(0.60, 0.66, 0.68, 0.80)
		UITheme.set_gel(card, Planner.BUILDING_COLORS[kind], 0.92 if hand == kind and hand_from < 0 else 0.42, 18.0)
	_tear.visible = visible and chosen >= 0
	_draw_links()
	queue_redraw()


func _draw_links() -> void:
	for link: Dictionary in _links:
		(link["node"] as Node).queue_free()
	_links.clear()
	if _lines == null:
		return
	for pair: Array in pairs(_slots()):
		var from: Vector3 = _place(pair[0]) + Vector3(0.0, 0.34, 0.0)
		var to: Vector3 = _place((int(pair[0]) + 1) % Planner.SLOT_COUNT) + Vector3(0.0, 0.34, 0.0)
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = _arch(from, to)
		node.material_override = _glow(JOY if pair[1] == "joy" else COIN, 0.85)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lines.add_child(node)
		_links.append({"node": node, "kind": pair[1], "top": from.lerp(to, 0.5) + Vector3(0.0, 0.46, 0.0)})


static func _arch(from: Vector3, to: Vector3) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side: Vector3 = (to - from).normalized().cross(Vector3.UP)
	var steps: int = 18
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var at: Vector3 = from.lerp(to, t) + Vector3(0.0, sin(t * PI) * 0.42, 0.0)
		var along: Vector3 = (to - from + Vector3(0.0, cos(t * PI) * PI * 0.42, 0.0)).normalized()
		var up: Vector3 = side.cross(along)
		for k: int in range(6):
			var a: float = float(k) * TAU / 6.0
			st.add_vertex(at + (side * cos(a) + up * sin(a)) * lerpf(0.008, 0.020, sin(t * PI)))
	for i: int in range(steps):
		for k: int in range(6):
			var a: int = i * 6 + k
			var b: int = i * 6 + (k + 1) % 6
			for v: int in [a, a + 6, b, b, a + 6, b + 6]:
				st.add_index(v)
	return st.commit()


# --- Hand -----------------------------------------------------------------------------------------

func _take(kind: String, from: int) -> void:
	_drop_hand()
	hand = kind
	hand_from = from
	chosen = -1
	_ghost = CityKit.make_building(kind, city().get("accent", JOY))
	(_ghost as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false
	if _lines != null:
		_lines.add_child(_ghost)
	_show_building(from, false)
	refresh()


func _drop_hand() -> void:
	_show_building(hand_from, true)
	hand = ""
	hand_from = -1
	_hover = -1
	_dragging = false
	_effects.clear()
	if is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null


func _show_building(i: int, shown: bool) -> void:
	var ring: Node3D = city().get("slot_ring_node") as Node3D
	if i < 0 or ring == null or not is_instance_valid(ring):
		return
	# Buildings that were just replaced still hang in the tree until the frame is over.
	var live: Array[Node] = ring.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	if i < live.size():
		(live[i] as Node3D).visible = shown


func _on_card(kind: String) -> void:
	if _dragging:
		return
	AudioSynth.play_click()
	if hand == kind and hand_from < 0:
		_drop_hand()
		refresh()
	else:
		_take(kind, -1)
		var guard: String = TownRules.guard_hint(kind)
		var tail: String = " %s." % guard if not guard.is_empty() else ""
		_stage._set_status("%s: Tipp auf einen Platz. Die Zahlen zeigen, was es dort bringt.%s" % [Planner.BUILDING_LABELS[kind], tail])


func _on_spot(i: int) -> void:
	if _dragging:
		return
	if not hand.is_empty():
		_put_down(i)
		return
	AudioSynth.play_click()
	chosen = i if chosen != i and str(_slots()[i]) != "empty" else -1
	if chosen >= 0:
		var kind: String = str(_slots()[i])
		var guard: String = TownRules.guard_hint(kind)
		var tail: String = " %s." % guard if not guard.is_empty() else ""
		_stage._set_status("%s: Zieh das Gebäude auf einen anderen Platz oder reiß es ab.%s" % [Planner.BUILDING_LABELS[kind], tail])
	elif str(_slots()[i]) == "empty":
		_stage._set_status(HINT)
	refresh()


func _put_down(i: int) -> void:
	var kind: String = hand
	var from: int = hand_from
	var dragged: bool = _dragging
	if from >= 0 or dragged:
		_drop_hand()
	var worked: bool = move(from, i) if from >= 0 else build(i, kind)
	# Tapping goes on with the same building as long as the money lasts.
	if worked and from < 0 and not dragged and GameState.sporebucks < int(Planner.BUILDING_COSTS[kind]):
		_drop_hand()
	refresh()


func _on_drag_input(event: InputEvent, source: Button, from: int, kind: String = "") -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var at: Vector2 = source.position + (event as InputEventMouseButton).position if from >= 0 else source.global_position + (event as InputEventMouseButton).position
		if (event as InputEventMouseButton).pressed:
			_press_at = at
			_pointer = at
		else:
			_press_at = Vector2.INF
			if _dragging:
				var target: int = _nearest(at)
				if target >= 0:
					_put_down(target)
				_drop_hand()
				# The button still reports a tap after this event.
				_dragging = true
				_end_drag.call_deferred()
	elif event is InputEventMouseMotion and _press_at.is_finite():
		_pointer = (source.position if from >= 0 else source.global_position) + (event as InputEventMouseMotion).position
		if not _dragging and _pointer.distance_to(_press_at) > DRAG_FROM:
			var what: String = kind if from < 0 else str(_slots()[from])
			if what != "empty":
				_take(what, from)
				AudioSynth.play_snap()
				_dragging = true


func _end_drag() -> void:
	_dragging = false
	refresh()


func _nearest(at: Vector2) -> int:
	if _tray.get_global_rect().has_point(at):
		return -1
	var best: int = -1
	var best_d: float = 78.0
	for i: int in range(_spot_at.size()):
		var d: float = _spot_at[i].distance_to(at)
		if d < best_d:
			best_d = d
			best = i
	return best


## Dragging the ground turns the city, a tap on it lets go of everything.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if (event as InputEventMouseButton).pressed:
			_spinning = false
			_press_at = (event as InputEventMouseButton).position
		else:
			_press_at = Vector2.INF
			if not _spinning:
				chosen = -1
				_drop_hand()
				refresh()
	elif event is InputEventMouseMotion and _press_at.is_finite():
		var motion: InputEventMouseMotion = event
		_spinning = _spinning or motion.position.distance_to(_press_at) > DRAG_FROM
		if _spinning:
			_turn_goal -= motion.relative.x * 0.007


# --- Every frame ----------------------------------------------------------------------------------

func run(delta: float) -> void:
	_time += delta
	var c: Dictionary = city()
	if visible and str(c.get("owner", "")) != "player":
		_stage._close_city_planner()
	if c.is_empty() or (not visible and _in <= 0.0):
		return
	var n: Vector3 = (c["normal"] as Vector3).normalized()
	var cam: Camera3D = _stage._cam
	_stage._update_camera()
	if not visible:
		_in = maxf(0.0, _in - delta * 1.7)
	elif cam.position.normalized().dot(n) > 0.9 or _in > 0.0:
		_in = minf(1.0, _in + delta * 1.25)
	_turn = lerp_angle(_turn, _turn_goal, 1.0 - exp(-delta * 12.0))
	var near: float = smoothstep(0.0, 1.0, _in)
	cam.transform = cam.transform.interpolate_with(_close_view(n, cam), near)
	_duck_hall(near)
	if not visible:
		return
	_track(cam, near)
	if hand.is_empty():
		_hover = -1
	elif _dragging:
		_hover = _nearest(_pointer)
	else:
		_hover = _nearest(get_local_mouse_position())
	_light_places()
	_move_ghost(cam)
	queue_redraw()


func _duck_hall(near: float) -> void:
	var hall: Node3D = city().get("hall_holder") as Node3D
	if hall != null and is_instance_valid(hall):
		hall.scale = Vector3.ONE * lerpf(1.0, HALL_DUCKS, near)


func _close_view(n: Vector3, cam: Camera3D) -> Transform3D:
	var view: Vector2 = LayoutManager.viewport_size
	var tall: float = tan(deg_to_rad(cam.fov) * 0.5)
	var wide: float = tall * view.x / maxf(1.0, view.y)
	var upright: bool = view.x <= view.y
	var far: float = maxf(1.70 / wide, 1.78 / tall)
	var south: Vector3 = (Vector3.DOWN - n * Vector3.DOWN.dot(n)).normalized() if absf(n.y) < 0.98 else Vector3.BACK
	south = south.rotated(n, _turn)
	var middle: Vector3 = n * (Nav.surface_radius_at(n) + 0.2) + south * (0.36 if not upright else 0.24)
	var eye: Vector3 = middle + (n * sin(LOOK_DOWN) + south * cos(LOOK_DOWN)) * far
	return Transform3D(Basis.IDENTITY, eye).looking_at(middle, n)


func _track(cam: Camera3D, near: float) -> void:
	var root: Node3D = _root()
	if root == null:
		return
	for i: int in range(_spots.size()):
		_spot_at[i] = cam.unproject_position(root.to_global(_place(i) + Vector3(0.0, 0.10, 0.0)))
		var spot: Button = _spots[i]
		spot.visible = near > 0.9
		spot.position = (_spot_at[i] - spot.size * 0.5).clamp(Vector2.ZERO, (size - spot.size).max(Vector2.ZERO))
	if chosen >= 0:
		_tear.position = (_spot_at[chosen] + Vector2(34.0, -78.0)).clamp(Vector2.ONE * 6.0, (size - Vector2(60.0, 80.0)).max(Vector2.ONE * 6.0))


func _light_places() -> void:
	var slots: Array = _slots()
	var beat: float = 0.5 + 0.5 * sin(_time * 4.0)
	for i: int in range(mini(_rings.size(), slots.size())):
		var free: bool = str(slots[i]) == "empty" or i == hand_from
		var col: Color = JOY
		var alpha: float = 0.42 + 0.20 * beat if free else 0.0
		var grown: float = 1.0
		if i == chosen:
			col = COIN
			alpha = 0.95
			grown = 1.1
		elif not hand.is_empty():
			alpha = 0.60 + 0.35 * beat if free else 0.28
			if i == _hover:
				alpha = 1.0
				grown = 1.22
		var ring: MeshInstance3D = _rings[i]
		(ring.material_override as StandardMaterial3D).albedo_color = Color(col, alpha)
		ring.visible = alpha > 0.01
		ring.scale = Vector3(grown, 1.0, grown)


func _move_ghost(cam: Camera3D) -> void:
	if not is_instance_valid(_ghost):
		return
	_ghost.visible = _hover >= 0 or _dragging
	if _hover >= 0:
		var taken: bool = str(_slots()[_hover]) != "empty" and _hover != hand_from
		_ghost.position = _ghost.position.lerp(_place(_hover) + Vector3(0.0, (0.62 if taken else 0.10) + 0.03 * sin(_time * 5.0), 0.0), 0.4)
	elif _dragging:
		var root: Node3D = _root()
		var ground: Plane = Plane(root.global_basis.y.normalized(), root.to_global(Vector3(0.0, 0.34, 0.0)))
		var hit: Variant = ground.intersects_ray(cam.project_ray_origin(_pointer), cam.project_ray_normal(_pointer))
		if hit is Vector3:
			_ghost.position = root.to_local(hit)


func _draw() -> void:
	if _in < 0.9 or city().is_empty():
		return
	var cam: Camera3D = _stage._cam
	var root: Node3D = _root()
	for link: Dictionary in _links:
		var joy: bool = link["kind"] == "joy"
		var at: Vector2 = cam.unproject_position(root.to_global(link["top"]))
		draw_circle(at, 15.0, Color(0.03, 0.12, 0.14, 0.86), true, -1.0, true)
		draw_circle(at, 15.0, JOY if joy else COIN, false, 1.6, true)
		draw_texture_rect(AssetLib.icon("heart" if joy else "gold", 40), Rect2(at - Vector2.ONE * 10.0, Vector2.ONE * 20.0), false)
	if hand.is_empty():
		return
	for i: int in range(_effects.size()):
		var change: Array = _effects[i]
		if change.is_empty() or (str(_slots()[i]) != "empty" and i != _hover):
			continue
		var lines: Array = []
		if change[0] != 0:
			lines.append(["%+d/s" % change[0], COIN if change[0] > 0 else WARN])
		if change[1] != 0:
			lines.append(["%+d %% Glück" % change[1], JOY if change[1] > 0 else WARN])
		if change[2] != 0:
			lines.append(["%+d Abwehr" % change[2], Color(0.62, 0.90, 1.0) if change[2] > 0 else WARN])
		var cur_slots: Array = _slots()
		var next_slots: Array = _plan_with(i)
		for path: String in ["economic", "religious"]:
			var delta_g: int = TownRules.guard_count(next_slots, path) - TownRules.guard_count(cur_slots, path)
			if delta_g != 0:
				var target_lbl: String = str(TownRules.GUARD_TARGETS.get(TownRules.GUARDS[path], ""))
				lines.append(["%sSchutz %s" % ["+" if delta_g > 0 else "-", target_lbl], Color(0.62, 0.90, 1.0) if delta_g > 0 else WARN])
		if lines.is_empty():
			lines.append(["bleibt gleich", Color(0.84, 0.94, 0.96)])
		_draw_plate(i, lines, i == _hover)


## The plate stands outside the ring of places, so neighbours do not cover each other.
func _draw_plate(i: int, lines: Array, strong: bool) -> void:
	var font: Font = UITheme.get_ui_font(800)
	var px: int = 15 if strong else 13
	var wide: float = 0.0
	for line: Array in lines:
		wide = maxf(wide, font.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	var row: float = float(px) + 3.0
	var out: Vector2 = _spot_at[i] - (_spot_at[0] + _spot_at[4]) * 0.5
	var high: float = row * float(lines.size()) + 7.0
	var top: Vector2 = _spot_at[i] + Vector2(clampf(out.x * 0.45, -58.0, 58.0), 30.0 if out.y > -20.0 else -34.0 - high)
	var box: Rect2 = Rect2(top.x - wide * 0.5 - 8.0, top.y, wide + 16.0, high)
	var back: StyleBoxFlat = StyleBoxFlat.new()
	back.bg_color = Color(0.02, 0.09, 0.11, 0.90 if strong else 0.72)
	back.set_corner_radius_all(10)
	draw_style_box(back, box)
	for k: int in range(lines.size()):
		draw_string(font, Vector2(box.position.x, top.y + row * float(k + 1) - 1.0), lines[k][0], HORIZONTAL_ALIGNMENT_CENTER, box.size.x, px, lines[k][1])
