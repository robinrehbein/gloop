class_name WorldMapView
extends Control

## Full-screen map of the archipelago. Found landmarks and the nest can be tapped to travel there.

signal closed
signal travel(to: Vector3)

const TAP: float = 26.0

var nest: Vector3 = Vector3.ZERO
var player: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var found: Dictionary = {}
var marks: Array[Dictionary] = []

var _tex: Texture2D
var _picked: int = -99
var _title: Label
var _go: Button


func _init() -> void:
	name = "WorldMapView"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tex = ImageTexture.create_from_image(load("res://assets/world/continent_map.res") as Image)
	_title = Label.new()
	_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 14.0
	_title.offset_bottom = 44.0
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 20)
	_title.add_theme_color_override("font_outline_color", Color(0.01, 0.05, 0.09, 0.9))
	_title.add_theme_constant_override("outline_size", 6)
	add_child(_title)
	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -66.0
	row.offset_bottom = -16.0
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	_go = Button.new()
	_go.custom_minimum_size = Vector2(170.0, 48.0)
	_go.visible = false
	_go.pressed.connect(_on_go)
	row.add_child(_go)
	var back: Button = Button.new()
	back.text = "Schließen"
	back.custom_minimum_size = Vector2(130.0, 48.0)
	back.pressed.connect(func() -> void: closed.emit())
	row.add_child(back)


func _ready() -> void:
	_title.text = "Wunder entdeckt: %d von %d" % [found.size(), Wonders.LIST.size()]


func _frame() -> Rect2:
	var room: Rect2 = Rect2(Vector2(10.0, 52.0), size - Vector2(20.0, 130.0))
	var edge: float = maxf(40.0, minf(room.size.x, room.size.y))
	return Rect2(room.get_center() - Vector2.ONE * edge * 0.5, Vector2.ONE * edge)


func _place(at: Vector3) -> Vector2:
	var f: Rect2 = _frame()
	return f.position + ((Vector2(at.x, at.z) - Continent.CENTER) / Continent.SIZE + Vector2(0.5, 0.5)) * f.size


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.10, 0.18, 0.93))
	var f: Rect2 = _frame()
	draw_texture_rect(_tex, f, false)
	draw_rect(f, Color(0.45, 0.95, 0.88, 0.5), false, 2.0)
	var font: Font = get_theme_default_font()
	for m: Dictionary in marks:
		draw_circle(_place(m["at"] as Vector3), 3.0, m["color"] as Color)
	for i: int in range(Wonders.LIST.size()):
		var p: Vector2 = _place(Wonders.spots()[i])
		var known: bool = found.has(str(Wonders.LIST[i]["id"]))
		var c: Color = Color(1.0, 0.80, 0.34) if known else Color(0.86, 0.95, 1.0, 0.75)
		draw_circle(p, 9.0 if i == _picked else 7.0, Color(0.02, 0.08, 0.13, 0.85))
		draw_circle(p, 5.5 if i == _picked else 4.2, c)
		if not known:
			draw_string(font, p + Vector2(-3.5, 5.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.02, 0.08, 0.13))
	var n: Vector2 = _place(nest)
	draw_circle(n, 8.0, Color(0.02, 0.08, 0.13, 0.85))
	draw_circle(n, 5.5, Color(0.30, 0.95, 0.85))
	var here: Vector2 = _place(player)
	var fwd: Vector2 = Vector2(sin(yaw), cos(yaw))
	var side: Vector2 = Vector2(-fwd.y, fwd.x)
	draw_circle(here, 11.0, Color(1.0, 1.0, 1.0, 0.22))
	draw_colored_polygon(PackedVector2Array([here + fwd * 10.0, here - fwd * 6.0 + side * 6.0, here - fwd * 6.0 - side * 6.0]), Color.WHITE)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and (event as InputEventMouseButton).pressed):
		return
	accept_event()
	var at: Vector2 = (event as InputEventMouseButton).position
	var best: float = TAP
	_picked = -99
	if _place(nest).distance_to(at) < best:
		best = _place(nest).distance_to(at)
		_picked = -1
	for i: int in range(Wonders.LIST.size()):
		var d: float = _place(Wonders.spots()[i]).distance_to(at)
		if d < best:
			best = d
			_picked = i
	var known: bool = _picked == -1 or (_picked >= 0 and found.has(str(Wonders.LIST[_picked]["id"])))
	_go.visible = known
	if _picked == -1:
		_title.text = "Dein Nest"
		_go.text = "Zum Nest"
	elif _picked >= 0:
		_title.text = str(Wonders.LIST[_picked]["name"]) if known else "Etwas Unbekanntes. Geh hin und finde es heraus!"
		_go.text = "Hinreisen"
	queue_redraw()


func _on_go() -> void:
	travel.emit(nest if _picked == -1 else Wonders.spots()[_picked])
