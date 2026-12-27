class_name BossBar
extends Control
## Life of a giant beast at the upper edge of the screen. Lost life stays bright for a moment.

const TALL: float = 38.0
const WIDE: float = 330.0
const PARTS: int = 5

var shown: float = 1.0
var _life: float = 1.0
var _wait: float = 0.0
var _hold: float = 0.0
var _title: String = ""
var _who: int = 0
var _box: StyleBoxFlat = UITheme.make_panel_style(Color(0.10, 0.03, 0.06, 0.86), Color(UITheme.ACCENT_RED, 0.75), 14, 1)


func _init() -> void:
	name = "BossBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Has to be called as long as the beast is near; the bar fades shortly after the last call.
func watch(who: int, title: String, ratio: float) -> void:
	ratio = clampf(ratio, 0.0, 1.0)
	if who != _who or not visible:
		_who = who
		shown = ratio
		modulate.a = 0.0
	elif ratio < _life:
		_wait = 0.45
	_life = ratio
	_title = title
	_hold = 0.6
	visible = true
	queue_redraw()


## Takes the free place beside the top row, otherwise the middle below everything in `above`.
func settle(room: Rect2, row_end: float, above: Array[Rect2]) -> void:
	var beside: float = room.end.x - row_end
	if beside >= 220.0:
		size = Vector2(minf(WIDE, beside), TALL)
		position = Vector2(row_end + (beside - size.x) * 0.5, room.position.y)
		return
	size = Vector2(minf(WIDE, room.size.x), TALL)
	position = Vector2(room.get_center().x - size.x * 0.5, room.position.y)
	for i: int in range(above.size()):
		for other: Rect2 in above:
			if other.grow(4.0).intersects(Rect2(position, size)):
				position.y = other.end.y + 6.0


func _process(delta: float) -> void:
	if not visible:
		return
	_hold -= delta
	modulate.a = move_toward(modulate.a, 1.0 if _hold > 0.0 else 0.0, delta * 4.0)
	if _hold <= 0.0 and modulate.a <= 0.0:
		visible = false
		return
	_wait -= delta
	if shown > _life and _wait <= 0.0:
		shown = move_toward(shown, _life, delta * 0.5)
		queue_redraw()
	shown = maxf(shown, _life)


func _draw() -> void:
	draw_style_box(_box, Rect2(Vector2.ZERO, size))
	var font: Font = UITheme.get_display_font(650)
	var share: String = "%d %%" % ceili(_life * 100.0)
	draw_string(font, Vector2(12.0, 17.0), _title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 74.0, 14, UITheme.TEXT_PRIMARY)
	draw_string(font, Vector2(size.x - 62.0, 17.0), share, HORIZONTAL_ALIGNMENT_RIGHT, 50.0, 14, UITheme.TEXT_PRIMARY)
	var track: Rect2 = Rect2(12.0, 23.0, size.x - 24.0, 8.0)
	_strip(track, 1.0, Color(0.02, 0.05, 0.08, 0.9))
	_strip(track, shown, Color(1.0, 0.92, 0.80))
	_strip(track, _life, Color(0.96, 0.28, 0.30))
	if _life > 0.03:
		_strip(Rect2(track.position + Vector2(3.0, 1.5), Vector2(track.size.x - 6.0, 2.0)), _life, Color(1.0, 0.72, 0.66, 0.75))
	for i: int in range(1, PARTS):
		var x: float = track.position.x + track.size.x * float(i) / float(PARTS)
		draw_line(Vector2(x, track.position.y + 1.0), Vector2(x, track.end.y - 1.0), Color(0.05, 0.02, 0.05, 0.55), 1.5)


func _strip(track: Rect2, part: float, tone: Color) -> void:
	var wide: float = track.size.x * part
	if wide < 0.5:
		return
	var half: float = track.size.y * 0.5
	if wide < track.size.y:
		draw_rect(Rect2(track.position, Vector2(wide, track.size.y)), tone)
		return
	draw_circle(track.position + Vector2(half, half), half, tone, true, -1.0, true)
	draw_circle(track.position + Vector2(wide - half, half), half, tone, true, -1.0, true)
	draw_rect(Rect2(track.position + Vector2(half, 0.0), Vector2(wide - track.size.y, track.size.y)), tone)
