class_name CityOrders
extends Control

## The orders for a tapped city or vent, standing right around it: one tap sends a unit.
## The way there is picked by itself, the plate below the place switches it.

const ORB: float = 62.0
## Where the orders stand, seen from the middle of the city.
const SPOTS: Dictionary = {"military": Vector2(-126.0, -34.0), "economic": Vector2(0.0, -138.0), "religious": Vector2(126.0, -34.0)}
const NAMES: Dictionary = {"military": "Angriff", "economic": "Handel", "religious": "Glaube"}
## At a find the same orders say what it is dug out for.
const FIND_NAMES: Dictionary = {"military": "Waffen", "economic": "Verkauf", "religious": "Andacht"}
const WAY_NAMES: Dictionary = {"land": "Landweg", "sea": "Seeweg", "air": "Luftweg"}

var _stage: Node = null
var _orbs: Dictionary = {}
var _hints: Dictionary = {}
var _plate: Button = null
var _plate_icon: TextureRect = null
var _plate_title: Label = null
var _plate_text: Label = null
var _switch: Label = null
var _ways: Array[String] = []
var _key: String = ""
var _grown: float = 0.0


func _init(stage: Node) -> void:
	_stage = stage
	name = "CityOrders"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	z_index = 1 # Above the small texts that float over the planet.
	for entry: Array in _stage.APPROACHES:
		var id: String = str(entry[0])
		var orb: Button = UITheme.make_action_orb(str(entry[2]), str(NAMES[id]), entry[3] as Color, ORB)
		orb.name = "Order_" + id
		orb.pressed.connect(func() -> void: _stage._send_order(id))
		add_child(orb)
		_orbs[id] = orb
		var hint: Label = _make_label(12)
		hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
		hint.offset_top = 19.0
		hint.offset_bottom = 35.0
		hint.add_theme_color_override("font_outline_color", UITheme.INK)
		hint.add_theme_constant_override("outline_size", 6)
		orb.add_child(hint)
		_hints[id] = hint
	_plate = Button.new()
	_plate.name = "WayPlate"
	_plate.size = Vector2(212.0, 52.0)
	UITheme._set_bare_styles(_plate, 8.0, 4.0)
	UITheme.set_gel(_plate, Color(0.10, 0.28, 0.34), 0.62, 20.0)
	UITheme._attach_tactile_feedback(_plate, 0.96, 8)
	_plate.pressed.connect(_next_way)
	add_child(_plate)
	var parts: Dictionary = _stage._fill_two_line_button(_plate, 24.0, 15)
	_plate_icon = parts["icon"]
	_plate_title = parts["title"]
	_plate_text = parts["sub"]
	_switch = _make_label(24)
	_switch.text = "⇄"
	_switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	(parts["row"] as HBoxContainer).add_child(_switch)


func _make_label(font_size: int) -> Label:
	var l: Label = Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", UITheme.get_ui_font(700))
	l.add_theme_font_size_override("font_size", font_size)
	return l


## Opens for whatever is selected in the stage now.
func open() -> void:
	_ways = _stage._ways_to_target()
	_stage._select_domain(_ways[0] if not _ways.is_empty() else "air")
	_key = ""
	_grown = 0.0
	visible = true
	refresh()


func close() -> void:
	visible = false


func _next_way() -> void:
	AudioSynth.play_click()
	if _ways.size() > 1:
		_stage._select_domain(_ways[(_ways.find(_stage._selected_domain) + 1) % _ways.size()])


## Keeps the orders at the place while the planet turns below them.
func follow(at: Vector2, faces: bool, delta: float) -> void:
	_grown = minf(1.0, _grown + delta * 5.0) if faces else maxf(0.0, _grown - delta * 8.0)
	var view: Vector2 = size
	var top: float = 190.0
	if LayoutManager.is_portrait: # The card with the place reaches across the screen there.
		top += (_stage._info_pill as Control).get_global_rect().end.y
	var middle: Vector2 = Vector2(clampf(at.x, 176.0, maxf(176.0, view.x - 176.0)), clampf(at.y, top, maxf(top, view.y - 150.0)))
	var out: float = 1.0 - pow(1.0 - _grown, 3.0)
	for id: String in _orbs:
		var orb: Button = _orbs[id]
		orb.visible = _grown > 0.02
		orb.position = middle + (SPOTS[id] as Vector2) * out - Vector2.ONE * ORB * 0.5
		orb.self_modulate.a = out
	_plate.visible = orb_ready()
	_plate.position = middle + Vector2(-_plate.size.x * 0.5, 66.0)


func orb_ready() -> bool:
	return _grown > 0.6


func rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if visible and orb_ready():
		for id: String in _orbs:
			out.append((_orbs[id] as Button).get_global_rect().grow(8.0))
		out.append(_plate.get_global_rect().grow(6.0))
	return out


func refresh() -> void:
	var plan: Dictionary = _stage._get_launch_plan()
	var domain: String = _stage._selected_domain
	var cost: int = _stage._unit_cost(domain)
	var is_city: bool = str(plan["type"]) == "city"
	var stop: String = ""
	if is_city and _stage._council_due():
		stop = "Erst der Weltrat"
	elif _stage._player_vehicles_active() >= CivRules.fleet_limit(_stage._count_player_cities()):
		stop = "Alle Einheiten unterwegs"
	elif GameState.sporebucks < cost:
		stop = "Es fehlen %d Lumen" % (cost - GameState.sporebucks)
	var find: String = str(_stage._finds.places[int(plan["idx"])]["kind"]) if str(plan["type"]) == "find" else ""
	var boost: Dictionary = _stage._finds.boost
	var slots: Array = _stage._cities[int(plan["idx"])].get("slots", []) as Array if is_city and int(plan["idx"]) >= 0 and _stage._cities[int(plan["idx"])].get("slots") is Array else []
	var key: String = "%s|%d|%s|%s|%s" % [plan["key"], cost, stop, boost, slots]
	if key == _key:
		return
	_key = key
	var style: String = str(_stage._cities[int(plan["idx"])].get("style", "")) if is_city and int(plan["idx"]) >= 0 else ""
	for id: String in _orbs:
		var open_mult: float = CivRules.openness(style, id) if is_city else 1.0
		if not find.is_empty():
			open_mult = [0.7, 1.0, 1.4][CivFinds.suits(find, id)]
		_stage._set_orb_label_text(_orbs[id], str(NAMES[id] if find.is_empty() else FIND_NAMES[id]))
		var hint: Label = _hints[id]
		var effect: float = open_mult * (TownRules.guard_mult(slots, id) if is_city else 1.0)
		hint.text = "wirkt gut" if effect > 1.05 else ("wirkt schwach" if effect < 0.95 else "")
		if is_city and int(boost.get(id, 0)) > 0:
			hint.text = "+60 %% · noch %d×" % int(boost[id])
		(_orbs[id] as Button).tooltip_text = TownRules.guard_note(slots, id) if is_city else ""
		hint.add_theme_color_override("font_color", Color(0.62, 1.0, 0.70) if effect > 1.05 else Color(1.0, 0.82, 0.70))
		(_orbs[id] as Button).modulate = Color.WHITE if stop.is_empty() else Color(0.62, 0.68, 0.70, 0.85)
	_plate_title.text = str(plan["name"]).trim_prefix("Glimmersalz-")
	_plate_text.text = stop if not stop.is_empty() else "%s · %d Lumen" % [WAY_NAMES[domain], cost]
	_switch.visible = _ways.size() > 1
	_plate_text.add_theme_color_override("font_color", UITheme.ACCENT_AMBER if not stop.is_empty() else UITheme.TEXT_PRIMARY)
	for entry: Array in _stage.DOMAINS:
		if str(entry[0]) == domain:
			_plate_icon.texture = AssetLib.icon(str(entry[2]), 48)
