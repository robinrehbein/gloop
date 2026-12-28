class_name LifeBoard
extends Control

## How alive a planet is, told in pictures: on the left a target for warmth and air, on the right one row of
## plants and animals for each step of life. An arrow shows where the chosen tool would push the climate.

const PLANTS: Array[String] = ["small", "medium", "large"]
const ANIMALS: Array[String] = ["herbivore_1", "herbivore_2", "carnivore"]
## How far from the middle of the target a climate still carries three, two or one step of life.
const RINGS: Array[float] = [0.25, 0.52, 0.85]
const REACH: float = 1.16 # The rim of the target, in the same measure.
const SIZE: Vector2 = Vector2(300.0, 82.0)
const DISK: float = 40.0
const CELL: Vector2 = Vector2(19.0, 19.0)
## The hold: twelve places in rows of four.
const BAY: Vector2 = Vector2(15.5, 14.5)
const BAY_ROW: int = 4
const BAY_PLACES: int = 12
const HOT: Color = Color(1.0, 0.56, 0.24)
const COLD: Color = Color(0.42, 0.78, 1.0)
const GOOD: Color = Color(0.40, 0.90, 0.46)
const PLANT_TONES: Array[Color] = [Color(0.66, 0.92, 0.40), Color(0.36, 0.84, 0.42), Color(0.20, 0.70, 0.42)]
const ANIMAL_TONES: Array[Color] = [Color(1.0, 0.84, 0.46), Color(1.0, 0.68, 0.32), Color(0.98, 0.42, 0.36)]

var big: float = 1.0:
	set(value):
		big = value
		custom_minimum_size = (SIZE * big).ceil()
		queue_redraw()

var _climate: Vector2 = Vector2.ZERO
var _shown: Vector2 = Vector2.ZERO
var _push: Vector2 = Vector2.ZERO
var _web: Array[int] = [0, 0, 0, 0, 0, 0]
var _carries: int = 0
var _alive: int = 0
var _homes: Vector2i = Vector2i.ZERO
var _hold: String = ""
var _want: String = ""
var _hint: String = ""
var _sign: int = 0
var _who: String = ""


func _init() -> void:
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(false)


## Which plant or animal the planet needs next: one step of life after the other.
static func next_slot(p: Dictionary, carries: int) -> Array:
	for step: int in range(carries):
		for group: String in ["flora", "fauna"]:
			for kind: String in (PLANTS if group == "flora" else ANIMALS):
				if int((p[group] as Dictionary).get(kind, 0)) <= step:
					return [group, kind]
	return []


## What keeps this planet from being a paradise, in a few words.
static func advice(p: Dictionary, carries: int) -> String:
	if bool(p.get("destroyed", false)):
		return "Zerstört"
	var temp: float = float(p.get("temp", 0.0))
	var atmo: float = float(p.get("atmo", 0.0))
	var much: String = "Viel zu" if carries == 0 else "Etwas zu"
	var wrong: String = ""
	if absf(temp) >= absf(atmo):
		wrong = "%s %s" % [much, "heiß" if temp > 0.0 else "kalt"]
	else:
		wrong = "%s %s Luft" % [much, "dichte" if atmo > 0.0 else "dünne"]
	if carries == 0:
		return wrong
	var missing: Array = next_slot(p, carries)
	if not missing.is_empty() and not bool(p.get("eco_stabilized", false)):
		return "Es fehlen Pflanzen" if missing[0] == "flora" else "Es fehlen Tiere"
	return "Ein Paradies!" if carries == 3 else wrong


func show_planet(p: Dictionary, carries: int, alive: int, hold: String, push: Vector2) -> void:
	var web: Array[int] = []
	for kind: String in PLANTS:
		web.append(int((p["flora"] as Dictionary).get(kind, 0)))
	for kind: String in ANIMALS:
		web.append(int((p["fauna"] as Dictionary).get(kind, 0)))
	var climate: Vector2 = Vector2(float(p["temp"]), float(p["atmo"]))
	var homes: Vector2i = Vector2i(int(p.get("colony_level", 0)), 1 + alive)
	var hint: String = advice(p, carries)
	var now: int = [climate, web, carries, alive, hold, push, homes, hint, p.get("name")].hash()
	if now == _sign:
		return
	_sign = now
	_climate = climate
	# Another planet: its dot does not travel over from the last one.
	if _who != str(p.get("name")):
		_shown = climate
	_who = str(p.get("name"))
	_web = web
	_carries = carries
	_alive = alive
	_hold = hold
	_want = LifeHold.wanted(next_slot(p, carries))
	_push = push
	_homes = homes
	_hint = hint
	set_process(true)
	queue_redraw()


## The same in whole sentences, for the message field.
func words() -> String:
	return "%s. Rück den Punkt mit Wärme, Kälte und Luft in die Mitte, dann säe. Leben: Stufe %d, möglich: %d." % [_hint.trim_suffix("!"), _alive, _carries]


func _process(delta: float) -> void:
	_shown = _shown.lerp(_climate, 1.0 - exp(-delta * 7.0))
	if _shown.distance_to(_climate) < 0.004:
		_shown = _climate
		set_process(false)
	queue_redraw()


func _on_disk(climate: Vector2) -> Vector2:
	return Vector2(climate.x, -climate.y).limit_length(REACH * 0.90) * DISK / REACH


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * big)
	_draw_climate(Vector2(DISK + 1.0, SIZE.y * 0.5))
	var font: Font = UITheme.get_ui_font(800)
	var left: float = DISK * 2.0 + 12.0
	draw_string(font, Vector2(left, 13.0), _hint, HORIZONTAL_ALIGNMENT_LEFT, SIZE.x - left, 14, GOOD.lightened(0.35) if _carries == 3 and _alive == 3 else UITheme.TEXT_PRIMARY)
	for step: int in range(3):
		_draw_step(Vector2(left, 21.0 + float(step) * (CELL.y + 1.5)), 2 - step)
	var right: float = left + 17.0 + CELL.x * 6.0 + 9.0
	_draw_count(font, Vector2(right, 14.0), "city", "%d/%d" % [_homes.x, _homes.y])
	_draw_hold(Vector2(right - 2.0, SIZE.y - 1.0 - BAY.y * 3.0))


## Everything that is aboard. A ring marks the one that would be set down here next.
func _draw_hold(at: Vector2) -> void:
	draw_style_box(_row_look(true, false), Rect2(at, Vector2(BAY.x * BAY_ROW, BAY.y * 3.0)))
	var next: int = LifeHold.pick(_hold, _want) if not _want.is_empty() else -1
	for i: int in range(BAY_PLACES):
		var mid: Vector2 = at + Vector2((float(i % BAY_ROW) + 0.5) * BAY.x, (float(i / BAY_ROW) + 0.5) * BAY.y)
		if i >= _hold.length():
			draw_circle(mid, 1.4, Color(0.80, 0.94, 1.0, 0.30), true, -1.0, true)
			continue
		if i == next:
			draw_arc(mid, 7.2, 0.0, TAU, 24, Color.WHITE, 1.2, true)
		draw_set_transform(mid * big, 0.0, Vector2.ONE * big * 0.80)
		match _hold[i]:
			LifeHold.SEEDLING:
				_draw_being(Vector2.ZERO, 1, PLANT_TONES[1])
			LifeHold.DROP:
				draw_colored_polygon(PackedVector2Array([Vector2(-3.4, 0.4), Vector2(0.0, -6.4), Vector2(3.4, 0.4)]), LifeBeam.LIFE)
				draw_circle(Vector2(0.0, 1.8), 3.9, LifeBeam.LIFE, true, -1.0, true)
				draw_circle(Vector2(-1.2, 1.2), 1.0, Color(1.0, 1.0, 1.0, 0.9), true, -1.0, true)
			var sort:
				_draw_being(Vector2.ZERO, 3 + int(sort), ANIMAL_TONES[int(sort)])
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * big)


func _draw_count(font: Font, at: Vector2, icon: String, text: String) -> void:
	var picture: Texture2D = AssetLib.icon(icon, 20)
	if picture != null:
		draw_texture_rect(picture, Rect2(at, Vector2(20.0, 20.0)), false)
	draw_string(font, at + Vector2(24.0, 15.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, UITheme.TEXT_PRIMARY)


func _draw_climate(mid: Vector2) -> void:
	# Cold blue on the left, hot orange on the right; the air grows denser upwards.
	var rim: PackedVector2Array = PackedVector2Array()
	var tones: PackedColorArray = PackedColorArray()
	for i: int in range(48):
		var way: Vector2 = Vector2.from_angle(TAU * float(i) / 48.0)
		rim.append(mid + way * DISK)
		tones.append(COLD.lerp(HOT, way.x * 0.5 + 0.5).darkened(0.34 + way.y * 0.16))
	draw_polygon(rim, tones)
	for i: int in range(2, -1, -1):
		var far: float = RINGS[i] / REACH * DISK
		var on: bool = _carries >= 3 - i
		draw_circle(mid, far, Color(GOOD.darkened(0.42 - 0.13 * float(2 - i)), 0.46 if on else 0.24), true, -1.0, true)
		draw_arc(mid, far, 0.0, TAU, 40, Color(GOOD.lightened(0.2), 0.95 if on else 0.40), 1.2, true)
	draw_arc(mid, DISK, 0.0, TAU, 56, Color(0.70, 1.0, 0.96, 0.55), 1.3, true)
	_draw_mark(mid + Vector2(DISK - 8.0, 0.0), "campfire")
	_draw_mark(mid - Vector2(DISK - 8.0, 0.0), "ice")
	_draw_air(mid - Vector2(0.0, DISK - 7.0), 3)
	_draw_air(mid + Vector2(0.0, DISK - 7.0), 1)

	var dot: Vector2 = mid + _on_disk(_shown)
	if not _push.is_zero_approx():
		var goal: Vector2 = mid + _on_disk((_climate + _push).clamp(-Vector2.ONE, Vector2.ONE))
		var way: Vector2 = (goal - dot).normalized()
		if goal.distance_to(dot) > 3.0:
			var side: Vector2 = way.orthogonal() * 3.8
			var tip: Vector2 = goal + way * 4.0
			var head: PackedVector2Array = PackedVector2Array([tip, tip - way * 6.0 + side, tip - way * 6.0 - side])
			draw_line(dot, goal, Color(0.02, 0.08, 0.10, 0.85), 4.6, true)
			draw_polyline(PackedVector2Array([head[1], head[0], head[2]]), Color(0.02, 0.08, 0.10, 0.85), 3.0, true)
			draw_line(dot, goal, Color.WHITE, 2.0, true)
			draw_colored_polygon(head, Color.WHITE)
	draw_circle(dot, 4.9, Color(0.02, 0.08, 0.10, 0.9), true, -1.0, true)
	draw_circle(dot, 3.8, Color.WHITE, true, -1.0, true)
	draw_circle(dot, 2.4, COLD.lerp(HOT, _shown.x * 0.5 + 0.5) if _carries < 3 else GOOD, true, -1.0, true)


func _draw_mark(at: Vector2, icon: String) -> void:
	var picture: Texture2D = AssetLib.icon(icon, 12)
	if picture != null:
		draw_texture_rect(picture, Rect2(at - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), false)


## Thick air is a whole puff of cloud, thin air a single wisp.
func _draw_air(at: Vector2, puffs: int) -> void:
	if puffs == 1:
		draw_line(at - Vector2(5.0, 0.0), at + Vector2(5.0, 0.0), Color(0.86, 0.95, 1.0, 0.75), 1.3, true)
		return
	for puff: Vector3 in [Vector3(-3.6, 0.8, 2.4), Vector3(0.0, -1.0, 3.3), Vector3(3.6, 0.8, 2.4)]:
		draw_circle(at + Vector2(puff.x, puff.y), puff.z, Color(0.90, 0.97, 1.0), true, -1.0, true)


## One step of life: a star for the whole row, then three plants and three animals.
func _draw_step(at: Vector2, step: int) -> void:
	var open: bool = step < _carries
	var whole: bool = step < _alive
	draw_style_box(_row_look(open, whole), Rect2(at, Vector2(17.0 + CELL.x * 6.0, CELL.y)))
	var star: PackedVector2Array = PackedVector2Array()
	for i: int in range(10):
		star.append(at + Vector2(9.0, CELL.y * 0.5 + 0.4) + Vector2.from_angle(TAU * float(i) / 10.0 - PI * 0.5) * (6.2 if i % 2 == 0 else 2.9))
	draw_colored_polygon(star, Color(1.0, 0.84, 0.36) if whole else Color(1.0, 1.0, 1.0, 0.26 if open else 0.10))
	var next: int = -1
	for i: int in range(6):
		if _web[i] <= step:
			next = i
			break
	var lower_done: bool = _web.min() >= step
	for i: int in range(6):
		var mid: Vector2 = at + Vector2(17.0 + CELL.x * (float(i) + 0.5), CELL.y * 0.5)
		var tone: Color = PLANT_TONES[i] if i < 3 else ANIMAL_TONES[i - 3]
		if _web[i] <= step:
			if open and lower_done and i == next:
				draw_arc(mid, 8.4, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, 0.9), 1.3, true)
				tone = Color(tone, 0.75)
			else:
				tone = Color(0.80, 0.94, 1.0, 0.24 if open else 0.10)
		_draw_being(mid, i, tone)


func _row_look(open: bool, whole: bool) -> StyleBoxFlat:
	var look: StyleBoxFlat = StyleBoxFlat.new()
	look.bg_color = Color(0.22, 0.62, 0.42, 0.34) if whole else Color(0.55, 0.85, 0.95, 0.13 if open else 0.05)
	look.set_corner_radius_all(8)
	return look


func _blob(points: Array[Vector3], mid: Vector2, tone: Color) -> void:
	for p: Vector3 in points:
		draw_circle(mid + Vector2(p.x, p.y), p.z, tone, true, -1.0, true)


func _draw_being(mid: Vector2, kind: int, tone: Color) -> void:
	# See-through pictures lie on one flat colour, or the overlaps would show.
	if tone.a < 1.0:
		tone = Color(0.10, 0.22, 0.26).lerp(Color(tone, 1.0), tone.a)
	match kind:
		0: # Grass
			for blade: Vector2 in [Vector2(-4.6, -3.0), Vector2(0.0, -6.0), Vector2(4.6, -3.0)]:
				draw_colored_polygon(PackedVector2Array([mid + Vector2(blade.x * 0.25 - 1.5, 5.5), mid + blade, mid + Vector2(blade.x * 0.25 + 1.5, 5.5)]), tone)
		1: # Bush
			_blob([Vector3(-3.4, 2.2, 3.3), Vector3(3.4, 2.2, 3.3), Vector3(0.0, -1.2, 4.0)], mid, tone)
		2: # Tree
			draw_rect(Rect2(mid + Vector2(-1.2, 1.0), Vector2(2.4, 5.5)), tone.darkened(0.35))
			_blob([Vector3(0.0, -3.4, 3.7), Vector3(-3.0, -0.8, 2.9), Vector3(3.0, -0.8, 2.9)], mid, tone)
		3: # A small round one with ears
			_blob([Vector3(-1.2, 1.8, 3.8), Vector3(3.2, -0.6, 2.7)], mid, tone)
			for ear: float in [2.2, 4.6]:
				draw_line(mid + Vector2(ear, -2.0), mid + Vector2(ear - 0.6, -6.2), tone, 1.7, true)
			_legs(mid, [-3.4, 1.0], tone)
			draw_circle(mid + Vector2(4.0, -1.0), 0.8, Color(0.04, 0.10, 0.12))
		4: # A long neck
			_blob([Vector3(-2.6, 1.4, 3.1), Vector3(0.4, 1.4, 2.8), Vector3(4.4, -5.0, 2.0)], mid, tone)
			draw_line(mid + Vector2(1.4, 1.0), mid + Vector2(4.0, -5.0), tone, 2.4, true)
			_legs(mid, [-4.0, 1.4], tone)
			draw_circle(mid + Vector2(4.8, -5.3), 0.7, Color(0.04, 0.10, 0.12))
		5: # Open jaws and spikes
			_blob([Vector3(-2.4, 1.4, 3.3)], mid, tone)
			draw_colored_polygon(PackedVector2Array([mid + Vector2(-1.0, -2.6), mid + Vector2(3.0, -5.2), mid + Vector2(7.4, -2.4), mid + Vector2(2.6, -0.7)]), tone)
			draw_colored_polygon(PackedVector2Array([mid + Vector2(-0.4, 3.4), mid + Vector2(1.6, -0.6), mid + Vector2(6.6, 2.2)]), tone)
			for spike: float in [-5.0, -2.2]:
				draw_colored_polygon(PackedVector2Array([mid + Vector2(spike - 1.3, -0.4), mid + Vector2(spike - 0.8, -4.6), mid + Vector2(spike + 1.7, -1.2)]), tone)
			_legs(mid, [-4.2, 0.0], tone)
			draw_circle(mid + Vector2(2.8, -3.2), 0.8, Color(0.04, 0.10, 0.12))


func _legs(mid: Vector2, at: Array[float], tone: Color) -> void:
	for x: float in at:
		draw_line(mid + Vector2(x, 3.0), mid + Vector2(x, 7.0), tone, 1.9, true)
