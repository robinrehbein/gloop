class_name PlaceSigns
extends Control

## A small flag with name, mood and progress at every city, planet or star in sight. It is drawn on the
## screen, not in the world, so it stays sharp on every graphics level and stands beside its place, not on it.

const TALL: float = 26.0
const FONT_SIZE: int = 14
const SMALL: int = 11
const EDGE: float = 8.0
const ARROW: float = 20.0 # Room for the arrow of a flag that shows the way.
## The sides a flag tries, as turns away from its favourite one.
const TURNS: Array[float] = [0.0, 0.45, -0.45, 0.9, -0.9, 1.5, -1.5, PI]
## A flag that had to give way goes back after its favourite side was free for so long.
const CALM: float = 0.7
## Below the first value a city lies behind the rim, from the second on its flag is fully there.
const RIM: Vector2 = Vector2(0.10, 0.24)

class Flag:
	extends RefCounted
	var key: String = ""
	var title: String = ""
	var note: String = "" # Second line, mostly the name of the player it belongs to.
	var note_tone: Color = Color(1.0, 0.86, 0.52)
	var icon: Texture2D = null
	var tone: Color = Color.WHITE
	var part: float = 0.0 # How far it is won, 0 to 1.
	var part_tone: Color = Color.WHITE
	var chosen: bool = false
	var spot: Vector3 = Vector3.ZERO
	var facing: float = 1.0
	var reach: float = 1.25 # How far the place reaches from its middle, in world units.
	var lean: Vector2 = Vector2.UP # Favourite side while it faces the camera.
	var points: bool = false # Out of sight it waits at the edge of the screen and shows the way.
	var way: Vector2 = Vector2.ZERO # Towards its place while it waits there.
	var used: bool = false
	var turn: float = 0.0
	var free_for: float = 0.0
	var shift: Vector2 = Vector2.INF # From the place to the middle of the flag.
	var box: Rect2 = Rect2()
	var foot: Vector2 = Vector2.ZERO # The city end of the pole.
	var fade: float = 0.0

var flags: Array[Flag] = []
## Things like the own ship that flags leave free as long as there is other room.
var crowd: Array[Rect2] = []
var blockers: Array[Rect2] = []
var passing: Array[Rect2] = [] # Blockers that move, given anew every frame.


func _init() -> void:
	name = "PlaceSigns"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The flag of a place, made on first use. Flags nobody asked for since the last frame go away.
func flag(key: String) -> Flag:
	for one: Flag in flags:
		if one.key == key:
			one.used = true
			return one
	var made: Flag = Flag.new()
	made.key = key
	made.used = true
	flags.append(made)
	return made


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
	if not one.note.is_empty():
		wide = maxf(wide, font.get_string_size(one.note, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x)
	return Vector2(wide + TALL + 14.0, TALL + (13.0 if not one.note.is_empty() else 0.0))


## `mid` is the middle of the globe the places stand on, `facing` of each flag says how much its place
## looks at the camera. Without a globe `facing` stays 1.
func arrange(cam: Camera3D, mid: Vector3, delta: float) -> void:
	flags = flags.filter(func(one: Flag) -> bool: return one.used)
	var view: Rect2 = Rect2(Vector2.ZERO, get_viewport_rect().size).grow(-EDGE)
	var heart: Vector2 = cam.unproject_position(mid)
	var taken: Array[Rect2] = []
	var order: Array = range(flags.size())
	# The chosen city and those in front get their place first.
	var rank: Callable = func(k: int) -> float: return flags[k].facing + float(flags[k].chosen) - 0.0001 * float(k)
	order.sort_custom(func(a: int, b: int) -> bool: return rank.call(a) > rank.call(b))
	# The places themselves, so that no flag lies on a neighbour as long as there is other room.
	var bodies: Array[Rect2] = crowd.duplicate()
	var anywhere: Array[Rect2] = []
	for one: Flag in flags:
		if one.facing > RIM.x and not cam.is_position_behind(one.spot):
			var mid_at: Vector2 = cam.unproject_position(one.spot)
			var wide: float = mid_at.distance_to(cam.unproject_position(one.spot + cam.global_basis.x * one.reach)) * 0.8
			bodies.append(Rect2(mid_at, Vector2.ZERO).grow(wide))
	var away: Array[Flag] = []
	for i: int in order:
		var one: Flag = flags[i]
		one.used = false
		if one.points and (cam.is_position_behind(one.spot) or not view.has_point(cam.unproject_position(one.spot))):
			away.append(one)
			continue
		if cam.is_position_behind(one.spot):
			one.fade = 0.0
			continue
		var seen: float = smoothstep(RIM.x, RIM.y, one.facing)
		var at: Vector2 = cam.unproject_position(one.spot)
		var reach: float = at.distance_to(cam.unproject_position(one.spot + cam.global_basis.x * one.reach))
		# In front the flag stands above the city. At the rim the towers point outwards, so it moves out as well.
		var out: Vector2 = (at - heart).normalized() if at.distance_to(heart) > 1.0 else Vector2.UP
		var dir: Vector2 = one.lean.lerp(out, 1.0 - smoothstep(0.25, 0.75, one.facing))
		dir = dir.normalized() if dir.length() > 0.2 else out
		var size_f: Vector2 = _size_of(one)
		var fits: bool = false
		# Stay on the side it has, otherwise flags would jump back and forth while things move.
		var likes: bool = _fits(_place(at, dir, reach, size_f), view, taken, bodies)
		one.free_for = one.free_for + delta if likes else 0.0
		var sides: Array[float] = TURNS.duplicate()
		if one.turn != 0.0 and one.free_for < CALM and one.fade > 0.05:
			sides.push_front(one.turn)
		var place: Rect2 = Rect2()
		for k: int in range(sides.size() * 2):
			place = _place(at, dir.rotated(sides[k % sides.size()]), reach, size_f)
			if _fits(place, view, taken, bodies if k < sides.size() else anywhere):
				one.turn = sides[k % sides.size()]
				fits = true
				break
		if one.points and not fits:
			away.append(one)
			continue
		one.way = Vector2.ZERO
		one.fade = move_toward(one.fade, seen if fits else 0.0, delta * 5.0)
		if not fits:
			continue
		taken.append(place)
		# Only a change of sides glides; with the place itself the flag moves at once.
		var goal: Vector2 = place.get_center() - at
		one.shift = one.shift.lerp(goal, 1.0 - exp(-16.0 * delta)) if one.shift.is_finite() and one.fade > 0.05 else goal
		one.box = Rect2(at + one.shift - size_f * 0.5, size_f)
		one.foot = at + (one.box.get_center() - at).normalized() * reach * 0.62
	for one: Flag in away:
		_wait_at_edge(one, cam, view, taken, bodies, delta)
	queue_redraw()


## Slides along the edge, then inwards, until neither buttons nor other flags are in the way.
func _wait_at_edge(one: Flag, cam: Camera3D, view: Rect2, taken: Array[Rect2], bodies: Array[Rect2], delta: float) -> void:
	var mid: Vector2 = view.get_center()
	var at: Vector2 = cam.unproject_position(one.spot)
	if cam.is_position_behind(one.spot):
		var there: Vector3 = cam.global_transform.affine_inverse() * one.spot
		at = mid + Vector2(there.x, -there.y).normalized() * view.size.length()
	var size_f: Vector2 = _size_of(one)
	var room: Rect2 = view.grow(-ARROW)
	room = Rect2(room.position + size_f * 0.5, room.size - size_f)
	var start: Vector2 = at.clamp(room.position, room.end)
	var sideways: bool = absf(at.x - start.x) >= absf(at.y - start.y)
	var along: Vector2 = Vector2.DOWN if sideways else Vector2.RIGHT
	var inward: Vector2 = Vector2(signf(mid.x - start.x), 0.0) if sideways else Vector2(0.0, signf(mid.y - start.y))
	var goal: Vector2 = Vector2.INF
	for around: Array[Rect2] in [bodies, [] as Array[Rect2]]:
		for step: int in range(9 * 21):
			var slide: float = float((step % 21 + 1) / 2) * 16.0 * (1.0 if step % 2 == 0 else -1.0)
			var spot: Vector2 = (start + along * slide + inward * float(step / 21) * 32.0).clamp(room.position, room.end)
			if _fits(_with_arrow(spot, at, size_f), view, taken, around):
				goal = spot
				break
		if goal.is_finite():
			break
	one.fade = move_toward(one.fade, 1.0 if goal.is_finite() else 0.0, delta * 5.0)
	if not goal.is_finite():
		return
	taken.append(_with_arrow(goal, at, size_f))
	var from: Vector2 = one.box.get_center()
	var here: Vector2 = from.lerp(goal, 1.0 - exp(-12.0 * delta)) if one.shift.is_finite() and one.fade > 0.25 else goal
	one.shift = here - at
	one.box = Rect2(here - size_f * 0.5, size_f)
	one.way = (at - here).normalized()


## Where the way out of the middle of a plate crosses its border.
static func _rim(mid: Vector2, way: Vector2, size_f: Vector2) -> Vector2:
	return mid + way * minf(size_f.x * 0.5 / maxf(absf(way.x), 0.001), size_f.y * 0.5 / maxf(absf(way.y), 0.001))


## The room a plate at `mid` takes together with its arrow to `at`.
static func _with_arrow(mid: Vector2, at: Vector2, size_f: Vector2) -> Rect2:
	var way: Vector2 = (at - mid).normalized()
	return Rect2(mid - size_f * 0.5, size_f).expand(_rim(mid, way, size_f) + way * (ARROW - 1.0))


## Pushed out until the box clears the place, whatever its shape.
static func _place(at: Vector2, way: Vector2, reach: float, size_f: Vector2) -> Rect2:
	var gap: float = reach + absf(way.x) * size_f.x * 0.5 + absf(way.y) * size_f.y * 0.5
	return Rect2(at + way * gap - size_f * 0.5, size_f)


func _fits(place: Rect2, view: Rect2, taken: Array[Rect2], bodies: Array[Rect2]) -> bool:
	return view.encloses(place) and _is_free(place, taken) and not bodies.any(func(b: Rect2) -> bool: return b.intersects(place))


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
	if one.way == Vector2.ZERO:
		var near: Vector2 = one.foot.clamp(box.position, box.end)
		if near.distance_to(one.foot) > 3.0:
			draw_line(near, one.foot, Color(one.tone, 0.9 * a), 2.0, true)
		draw_circle(one.foot, 3.0, Color(one.tone, a), true, -1.0, true)
	else:
		# Far enough out that a slanted arrow is not cut off by the plate.
		var mid: Vector2 = _rim(box.get_center(), one.way, box.size) + one.way * 11.0
		for layer: Array in [[1.45, Color(0.02, 0.08, 0.11, 0.8 * a)], [1.0, Color(Color.WHITE if one.chosen else one.tone.lightened(0.3), a)]]:
			var ahead: Vector2 = one.way * 9.0 * float(layer[0])
			var side: Vector2 = one.way.orthogonal() * 6.5 * float(layer[0])
			draw_colored_polygon(PackedVector2Array([mid + ahead, mid - ahead * 0.8 + side, mid - ahead * 0.35, mid - ahead * 0.8 - side]), layer[1])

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
	if not one.note.is_empty():
		draw_string(font, Vector2(left, box.position.y + 31.0), one.note, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL, Color(one.note_tone, a))
	if one.part > 0.005:
		var track: Rect2 = Rect2(left, box.end.y - 5.0, box.end.x - left - 10.0, 3.0)
		draw_rect(track, Color(0.0, 0.0, 0.0, 0.6 * a))
		track.size.x *= clampf(one.part, 0.0, 1.0)
		draw_rect(track, Color(one.part_tone, a))
