class_name VillageSigns
extends Control
## Every village shows the face of its chief above its hut. A village out of sight sends its sign
## to the edge of the screen, with an arrow that shows the way.

const FACE: float = 23.0
const REACH: float = 34.0
## Heights above the ground; the sign comes down when buttons or the edge are in the way.
const ABOVE: Array[float] = [5.6, 4.6, 3.6, 2.6, 1.6]
const EDGE: float = 38.0

## One sign: spot in the world, colours, face and what the plate below it says.
class Sign:
	extends RefCounted
	var spot: Vector3 = Vector3.ZERO
	var tint: Color = Color.WHITE
	var mood: Color = Color.WHITE
	var icon: Texture2D = null
	var face: Texture2D = null
	var title: String = ""
	var word: String = ""
	var bars: Array = [] # [part, colour]
	var chosen: bool = false
	var above: Array[float] = ABOVE # Heights over the spot.
	var hidden: bool = false
	var plate_up: bool = false # Keeps what stands below the sign in view.
	var only_away: bool = false # Shown only while its place is out of sight.
	var at: Vector2 = Vector2.INF
	var way: Vector2 = Vector2.ZERO # Towards the village, if it is out of sight.
	var shown: bool = true
	var grow: float = 0.0

var signs: Array[Sign] = []
var blockers: Array[Rect2] = []
var _photos: CreaturePhotos = null


func _init() -> void:
	name = "VillageSigns"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func add_sign(spot: Vector3, tint: Color, title: String) -> Sign:
	var one: Sign = Sign.new()
	one.spot = spot
	one.tint = tint
	one.title = title
	signs.append(one)
	return one


## Portraits in the order of the signs, or for the signs with these numbers.
func show_faces(dnas: Array[Dictionary], numbers: Array[int] = []) -> void:
	_photos = CreaturePhotos.new()
	add_child(_photos)
	_photos.show_creatures(dnas)
	for i: int in range(dnas.size()):
		signs[numbers[i] if i < numbers.size() else i].face = _photos.picture(str(i))


## Number of the sign under the finger, or -1.
func hit(screen: Vector2) -> int:
	var best: int = -1
	var near: float = REACH
	for i: int in range(signs.size()):
		if signs[i].shown and signs[i].at.is_finite() and signs[i].at.distance_to(screen) < near:
			near = signs[i].at.distance_to(screen)
			best = i
	return best


## Places all signs. The focus is where the camera looks, the yaw how it is turned.
func arrange(cam: Camera3D, focus: Vector3, yaw: float, delta: float) -> void:
	var view: Rect2 = Rect2(Vector2.ZERO, get_viewport_rect().size)
	var taken: Array[Vector2] = []
	for one: Sign in signs:
		if one.hidden:
			one.shown = false
			one.at = Vector2.INF
			continue
		var place: Dictionary = _place(cam, one, focus, yaw, view, taken)
		var away: bool = place["away"]
		one.shown = away or not one.only_away
		one.grow = move_toward(one.grow, 1.0 if one.chosen and not away else 0.0, delta * 6.0)
		if not one.shown:
			one.at = Vector2.INF
			continue
		var goal: Vector2 = place["at"]
		one.way = place["way"] if away else Vector2.ZERO
		# Over a hut the sign sticks to it; at the edge and over longer ways it glides.
		var glides: bool = one.at.is_finite() and one.at.distance_to(goal) > (1.0 if away else 20.0)
		one.at = one.at.lerp(goal, 1.0 - exp(-14.0 * delta)) if glides else goal
		taken.append(goal)
	queue_redraw()


func _place(cam: Camera3D, one: Sign, focus: Vector3, yaw: float, view: Rect2, taken: Array[Vector2]) -> Dictionary:
	var safe: Rect2 = view.grow(-EDGE)
	var mid: Vector2 = view.get_center()
	var spot: Vector3 = one.spot
	for height: float in one.above:
		var top: Vector3 = spot + Vector3.UP * height
		if cam.is_position_behind(top):
			continue
		var seen: Vector2 = cam.unproject_position(top)
		if safe.has_point(seen) and _is_free(seen, []):
			return {"at": seen, "away": false}
	# Turned like the picture: right is right, and what lies behind the camera is below.
	var flat: Vector2 = Vector2(spot.x - focus.x, spot.z - focus.z).rotated(yaw)
	var way: Vector2 = flat.normalized() if flat.length() > 0.1 else Vector2.DOWN
	var far: float = minf(safe.size.x * 0.5 / maxf(absf(way.x), 0.001), safe.size.y * 0.5 / maxf(absf(way.y), 0.001))
	var at: Vector2 = mid + way * far
	# First along the edge, then inwards, until neither buttons nor other signs are in the way.
	for inward: float in [0.0, 60.0, 120.0, 180.0]:
		for turn: int in range(42):
			var side: float = float((turn + 1) / 2) * 0.08 * (1.0 if turn % 2 == 0 else -1.0)
			var dir: Vector2 = way.rotated(side)
			var reach: float = minf(safe.size.x * 0.5 / maxf(absf(dir.x), 0.001), safe.size.y * 0.5 / maxf(absf(dir.y), 0.001))
			var spot_2d: Vector2 = mid + dir * maxf(60.0, reach - inward)
			if _is_free(spot_2d, taken):
				return {"at": spot_2d, "away": true, "way": way}
	return {"at": at, "away": true, "way": way}


func _is_free(at: Vector2, taken: Array[Vector2]) -> bool:
	for rect: Rect2 in blockers:
		if rect.grow(FACE + 5.0).has_point(at):
			return false
	for other: Vector2 in taken:
		if other.distance_to(at) < FACE * 2.0 + 18.0:
			return false
	return true


func _draw() -> void:
	# The chosen one lies on top.
	for pass_chosen: bool in [false, true]:
		for one: Sign in signs:
			if one.chosen == pass_chosen and one.shown and one.at.is_finite():
				_draw_sign(one)


func _draw_sign(one: Sign) -> void:
	var r: float = FACE * (1.0 + 0.12 * one.grow)
	if one.way != Vector2.ZERO:
		var side: Vector2 = one.way.orthogonal() * 9.0
		draw_colored_polygon(PackedVector2Array([one.at + one.way * (r + 14.0), one.at + one.way * (r - 1.0) + side, one.at + one.way * (r - 1.0) - side]), one.mood)
	else:
		var tail: Vector2 = one.at + Vector2.DOWN * (r + 10.0)
		if one.grow <= 0.0:
			draw_colored_polygon(PackedVector2Array([tail, one.at + Vector2(-8.0, r - 2.0), one.at + Vector2(8.0, r - 2.0)]), one.mood)
	draw_circle(one.at, r + 3.5, Color(0.02, 0.08, 0.11, 0.55), true, -1.0, true)
	draw_circle(one.at, r, one.tint.darkened(0.55), true, -1.0, true)
	if one.face != null:
		var size_f: Vector2 = Vector2.ONE * r * 2.1
		draw_texture_rect(one.face, Rect2(one.at - size_f * 0.5, size_f), false)
	elif one.icon != null:
		draw_texture_rect(one.icon, Rect2(one.at - Vector2.ONE * 14.0, Vector2.ONE * 28.0), false)
	draw_arc(one.at, r + 1.0, 0.0, TAU, 40, one.mood, 3.0, true)
	if one.chosen:
		draw_arc(one.at, r + 4.5, 0.0, TAU, 40, Color.WHITE, 1.8, true)
	if one.face != null and one.icon != null:
		var pin: Vector2 = one.at + Vector2(0.74, -0.74) * r
		draw_circle(pin, 9.5, Color(0.02, 0.08, 0.11, 0.95), true, -1.0, true)
		draw_texture_rect(one.icon, Rect2(pin - Vector2.ONE * 7.5, Vector2.ONE * 15.0), false)
	if one.grow > 0.02:
		_draw_plate(one, r)


func _draw_plate(one: Sign, r: float) -> void:
	var fade: float = one.grow
	var font: Font = UITheme.get_ui_font(700)
	var wide: float = maxf(font.get_string_size(one.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, font.get_string_size(one.word, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) + 24.0
	wide = maxf(wide, 96.0)
	var box: Rect2 = Rect2(one.at.x - wide * 0.5, one.at.y + r + 7.0, wide, 40.0 + 8.0 * float(one.bars.size()))
	if one.plate_up:
		box.position.y = one.at.y - r - 7.0 - box.size.y
	draw_style_box(_plate(one.mood, fade), box)
	draw_string(font, box.position + Vector2(0.0, 17.0), one.title, HORIZONTAL_ALIGNMENT_CENTER, wide, 14, Color(1.0, 1.0, 1.0, fade))
	draw_string(font, box.position + Vector2(0.0, 32.0), one.word, HORIZONTAL_ALIGNMENT_CENTER, wide, 12, Color(one.mood.lightened(0.3), fade))
	for i: int in range(one.bars.size()):
		var track: Rect2 = Rect2(box.position + Vector2(12.0, 38.0 + 8.0 * float(i)), Vector2(wide - 24.0, 4.0))
		draw_rect(track, Color(0.0, 0.0, 0.0, 0.55 * fade))
		track.size.x *= clampf(float(one.bars[i][0]), 0.0, 1.0)
		draw_rect(track, Color(one.bars[i][1] as Color, fade))


static func _plate(rim: Color, fade: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(0.024, 0.10, 0.13, 0.86 * fade)
	box.border_color = Color(rim, 0.7 * fade)
	box.set_border_width_all(1)
	box.set_corner_radius_all(11)
	return box
