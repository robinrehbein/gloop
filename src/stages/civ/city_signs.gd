class_name CitySigns
extends Control

## A small flag with name, mood and progress at every city in sight. It is drawn on the screen, not
## in the world, so it stays sharp on every graphics level and stands beside the towers, not on them.

const TALL: float = 26.0
const FONT_SIZE: int = 14
const SMALL: int = 11
const EDGE: float = 8.0
## How far a city reaches from its middle, in world units.
const CITY_SIZE: float = 1.25
## Below the first value a city lies behind the rim, from the second on its flag is fully there.
const RIM: Vector2 = Vector2(0.10, 0.24)

class Flag:
	extends RefCounted
	var title: String = ""
	var guest: String = "" # Name of the player it belongs to.
	var icon: Texture2D = null
	var tone: Color = Color.WHITE
	var part: float = 0.0 # How far it is won, 0 to 1.
	var part_tone: Color = Color.WHITE
	var chosen: bool = false
	var spot: Vector3 = Vector3.ZERO
	var facing: float = 0.0
	var box: Rect2 = Rect2()
	var foot: Vector2 = Vector2.ZERO # The city end of the pole.
	var fade: float = 0.0

var flags: Array[Flag] = []
var blockers: Array[Rect2] = []
var passing: Array[Rect2] = [] # Blockers that move, given anew every frame.


func _init() -> void:
	name = "CitySigns"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Number of the flag under the finger, or -1.
func hit(screen: Vector2) -> int:
	if is_visible_in_tree():
		for i: int in range(flags.size()):
			if flags[i].fade > 0.5 and flags[i].box.grow(9.0).has_point(screen):
				return i
	return -1


func _size_of(one: Flag) -> Vector2:
	var font: Font = UITheme.get_ui_font(700)
	var wide: float = font.get_string_size(one.title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	if not one.guest.is_empty():
		wide = maxf(wide, font.get_string_size(one.guest, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x)
	return Vector2(wide + TALL + 14.0, TALL + (13.0 if not one.guest.is_empty() else 0.0))


## `mid` is the middle of the planet, `facing` of each flag says how much the city looks at the camera.
func arrange(cam: Camera3D, mid: Vector3, delta: float) -> void:
	var view: Rect2 = Rect2(Vector2.ZERO, get_viewport_rect().size).grow(-EDGE)
	var heart: Vector2 = cam.unproject_position(mid)
	var taken: Array[Rect2] = []
	var order: Array = range(flags.size())
	# The chosen city and those in front get their place first.
	order.sort_custom(func(a: int, b: int) -> bool: return flags[a].facing + float(flags[a].chosen) > flags[b].facing + float(flags[b].chosen))
	for i: int in order:
		var one: Flag = flags[i]
		var seen: float = smoothstep(RIM.x, RIM.y, one.facing)
		var at: Vector2 = cam.unproject_position(one.spot)
		var reach: float = at.distance_to(cam.unproject_position(one.spot + cam.global_basis.x * CITY_SIZE))
		# In front the flag stands above the city. At the rim the towers point outwards, so it moves out as well.
		var out: Vector2 = (at - heart).normalized() if at.distance_to(heart) > 1.0 else Vector2.UP
		var dir: Vector2 = Vector2.UP.lerp(out, 1.0 - smoothstep(0.25, 0.75, one.facing))
		dir = dir.normalized() if dir.length() > 0.2 else out
		var size_f: Vector2 = _size_of(one)
		var place: Rect2 = Rect2()
		var fits: bool = false
		for turn: float in [0.0, 0.45, -0.45, 0.9, -0.9, 1.5, -1.5, PI]:
			var way: Vector2 = dir.rotated(turn)
			# Push out until the box clears the city, whatever its shape.
			var gap: float = reach + absf(way.x) * size_f.x * 0.5 + absf(way.y) * size_f.y * 0.5
			place = Rect2(at + way * gap - size_f * 0.5, size_f)
			if view.encloses(place) and _is_free(place, taken):
				fits = true
				break
		one.fade = move_toward(one.fade, seen if fits else 0.0, delta * 5.0)
		if not fits:
			continue
		taken.append(place)
		if one.box.size == Vector2.ZERO or one.fade < 0.05 or one.box.position.distance_to(place.position) < 1.0:
			one.box = place
		else:
			one.box = Rect2(one.box.position.lerp(place.position, 1.0 - exp(-16.0 * delta)), size_f)
		one.foot = at + (one.box.get_center() - at).normalized() * reach * 0.62
	queue_redraw()


func _is_free(place: Rect2, taken: Array[Rect2]) -> bool:
	for rect: Rect2 in blockers + passing:
		if rect.grow(4.0).intersects(place):
			return false
	for rect: Rect2 in taken:
		if rect.grow(3.0).intersects(place):
			return false
	return true


func _draw() -> void:
	for one: Flag in flags:
		if one.fade > 0.01:
			_draw_flag(one)


func _draw_flag(one: Flag) -> void:
	var a: float = one.fade
	var font: Font = UITheme.get_ui_font(700)
	var box: Rect2 = one.box
	var near: Vector2 = one.foot.clamp(box.position, box.end)
	if near.distance_to(one.foot) > 3.0:
		draw_line(near, one.foot, Color(one.tone, 0.9 * a), 2.0, true)
	draw_circle(one.foot, 3.0, Color(one.tone, a), true, -1.0, true)

	var plate: StyleBoxFlat = StyleBoxFlat.new()
	plate.bg_color = Color(0.024, 0.10, 0.13, 0.86 * a)
	plate.border_color = Color(Color.WHITE if one.chosen else one.tone, a)
	plate.set_border_width_all(2 if one.chosen else 1)
	plate.set_corner_radius_all(int(TALL * 0.5))
	draw_style_box(plate, box)

	var badge: Vector2 = box.position + Vector2(TALL * 0.5, box.size.y * 0.5)
	draw_circle(badge, TALL * 0.5 - 3.0, Color(one.tone.darkened(0.35), a), true, -1.0, true)
	if one.icon != null:
		draw_texture_rect(one.icon, Rect2(badge - Vector2.ONE * 8.0, Vector2.ONE * 16.0), false, Color(1.0, 1.0, 1.0, a))
	var left: float = box.position.x + TALL + 4.0
	draw_string(font, Vector2(left, box.position.y + 18.0), one.title, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(1.0, 1.0, 1.0, a))
	if not one.guest.is_empty():
		draw_string(font, Vector2(left, box.position.y + 31.0), one.guest, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(1.0, 0.86, 0.52, a))
	if one.part > 0.005:
		var track: Rect2 = Rect2(left, box.end.y - 5.0, box.end.x - left - 10.0, 3.0)
		draw_rect(track, Color(0.0, 0.0, 0.0, 0.6 * a))
		track.size.x *= clampf(one.part, 0.0, 1.0)
		draw_rect(track, Color(one.part_tone, a))
