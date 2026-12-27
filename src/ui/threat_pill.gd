class_name ThreatPill
extends PanelContainer
## Warning in the middle below the own creature, where neither goals nor buttons are, with an arrow towards the danger.

class Arrow:
	extends Control
	var way: Vector2 = Vector2.UP
	var tone: Color = Color.WHITE

	func _draw() -> void:
		var mid: Vector2 = size * 0.5
		var tip: Vector2 = way * 9.0
		var side: Vector2 = way.orthogonal() * 7.0
		draw_colored_polygon(PackedVector2Array([mid + tip, mid - tip * 0.75 + side, mid - tip * 0.3, mid - tip * 0.75 - side]), tone)


var _arrow: Arrow = Arrow.new()
var _line: Label = Label.new()
var _box: StyleBoxFlat
var _hold: float = 0.0
var _beat: float = 0.0


func _init() -> void:
	name = "ThreatPill"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_box = UITheme.make_panel_style(Color(0.13, 0.03, 0.05, 0.88), UITheme.ACCENT_RED, 16, 2)
	_box.content_margin_left = 10.0
	_box.content_margin_right = 14.0
	_box.content_margin_top = 5.0
	_box.content_margin_bottom = 5.0
	add_theme_stylebox_override("panel", _box)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	_arrow.custom_minimum_size = Vector2(24.0, 24.0)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_arrow)
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.add_theme_font_override("font", UITheme.get_display_font(650))
	_line.add_theme_font_size_override("font_size", 17)
	row.add_child(_line)


## way: direction on the screen from the player to the danger, y down.
func warn(text: String, tone: Color, way: Vector2) -> void:
	_line.text = text
	_line.add_theme_color_override("font_color", tone.lightened(0.45))
	_box.border_color = tone
	_arrow.tone = tone.lightened(0.2)
	if way.length() > 0.1:
		_arrow.way = way.normalized()
	_arrow.queue_redraw()
	_hold = 0.8
	if not visible:
		_beat = 0.0
		visible = true
	reset_size()
	var room: Vector2 = get_viewport_rect().size
	position = Vector2((room.x - size.x) * 0.5, room.y * (0.76 if room.x > room.y else 0.60))


## Stays a moment, so it does not flicker at the edge of the range.
func calm_down() -> void:
	_hold = minf(_hold, 0.8)


func _process(delta: float) -> void:
	if not visible:
		return
	_hold -= delta
	if _hold <= 0.0:
		visible = false
		return
	_beat += delta
	modulate.a = clampf(minf(_beat * 6.0, _hold * 2.5), 0.0, 1.0) * (0.88 + 0.12 * cos(_beat * 7.0))
