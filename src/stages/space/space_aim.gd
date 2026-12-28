class_name SpaceAim
extends Control

## Picking a target by touching it: one tap on a ship locks it, and the laser keeps firing until the
## last enemy is gone. Ships outside the picture show as arrows at its edge.

const TOUCH: float = 54.0
const PAUSE: float = 0.55
const REACH: float = 26.0
const REACH_PLANET: float = 9.5
const RED: Color = Color(1.0, 0.36, 0.28)
const EDGE: float = 34.0
const APART: float = 42.0

## The entry of the locked ship in the list of enemies, empty without one.
var target: Dictionary = {}
var _stage: Node = null
var _wait: float = 0.0
var _before: String = ""
var _known: bool = false
var _grip: float = 0.0
var _drawn: bool = false


func _init(stage: Node) -> void:
	_stage = stage
	name = "SpaceAim"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func is_locked() -> bool:
	return not target.is_empty()


## Where the ship is, or where its arrow is. The second value is true for an arrow.
func spot_of(enemy: Dictionary) -> Array:
	var node: Node3D = enemy["node"]
	var cam: Camera3D = _stage._cam
	var behind: bool = cam.is_position_behind(node.position)
	var at: Vector2 = cam.unproject_position(node.position)
	var view: Rect2 = get_viewport_rect().grow(-EDGE)
	if LayoutManager.is_portrait:
		# Above and below are the displays and tools, which would cover the arrows.
		var high: float = get_viewport_rect().size.y
		view = Rect2(view.position.x, high * 0.27, view.size.x, high * 0.46)
	if view.has_point(at) and not behind and not _is_hidden(node.position):
		return [at, false]
	var mid: Vector2 = view.get_center()
	var way: Vector2 = (at - mid) * (-1.0 if behind else 1.0)
	if way.length() < 1.0:
		way = Vector2.DOWN
	if not behind and view.has_point(at):
		# Behind the planet: the arrow stands where the ship will rise.
		return [at, true]
	var fit: float = minf(view.size.x * 0.5 / maxf(0.001, absf(way.x)), view.size.y * 0.5 / maxf(0.001, absf(way.y)))
	var edge: Vector2 = mid + way * fit
	# The radar has the lower right corner.
	if LayoutManager.is_portrait and edge.x > view.end.x - 90.0:
		edge.y = minf(edge.y, get_viewport_rect().size.y * 0.62)
	return [edge, true]


## All living ships as [enemy, place on the screen, is an arrow]. Arrows stand side by side, not on each other.
func spots() -> Array:
	var out: Array = []
	var arrows: Array[Vector2] = []
	var view: Vector2 = get_viewport_rect().size
	for e: Dictionary in _stage._enemies:
		if float(e["hp"]) <= 0.0:
			continue
		var spot: Array = spot_of(e)
		var at: Vector2 = spot[0]
		if spot[1]:
			var along: Vector2 = Vector2.DOWN if minf(at.x, view.x - at.x) < EDGE + 2.0 else Vector2.RIGHT
			for k: int in range(1, 14):
				if not arrows.any(func(other: Vector2) -> bool: return other.distance_to(at) < APART):
					break
				at = (spot[0] as Vector2) + along * APART * float((k + 1) / 2) * (-1.0 if k % 2 == 1 else 1.0)
			arrows.append(at)
		out.append([e, at, spot[1]])
	return out


## At a planet a ship may be behind the globe.
func _is_hidden(at: Vector3) -> bool:
	if _stage._zoom_tier != _stage.ZoomTier.PLANET:
		return false
	var eye: Vector3 = _stage._cam.global_position
	return Geometry3D.segment_intersects_sphere(eye, at, Vector3.ZERO, PlanetFlight.GROUND * 0.98).size() > 0


func tap(screen: Vector2) -> bool:
	if not _stage._combat_group.visible:
		return false
	var best: Dictionary = {}
	var near: float = TOUCH
	for spot: Array in spots():
		var e: Dictionary = spot[0]
		var far: float = (spot[1] as Vector2).distance_to(screen)
		var at: Vector3 = (e["node"] as Node3D).position
		if spot[2] and not _stage._cam.is_position_behind(at) and not _is_hidden(at):
			far = minf(far, _stage._cam.unproject_position(at).distance_to(screen))
		if far < near:
			near = far
			best = e
	if best.is_empty():
		return false
	lock(best)
	return true


func lock(enemy: Dictionary, from_weapon: bool = false) -> void:
	if enemy.is_empty():
		return
	if not is_same(target, enemy):
		AudioSynth.play_click()
		TouchInput.vibrate(12)
		_grip = 1.0
	if not is_locked():
		_wait = PAUSE if from_weapon else 0.0
		if _stage._active_tool_cat != "weapon" and _stage._category_fits_view("weapon"):
			_before = _stage._active_tool_cat
			_stage._select_tool_category("weapon")
	target = enemy
	_known = true
	# Too far around the planet: the ship flies there by itself.
	if not from_weapon and _stage._zoom_tier == _stage.ZoomTier.PLANET and not _in_reach():
		_stage._flight.go((enemy["node"] as Node3D).position)


func _in_reach() -> bool:
	var reach: float = REACH_PLANET if _stage._zoom_tier == _stage.ZoomTier.PLANET else REACH
	return (target["node"] as Node3D).position.distance_to(_stage._ship_pos) < reach


func release() -> void:
	target = {}
	if not _before.is_empty():
		if _stage._active_tool_cat == "weapon" and _stage._category_fits_view(_before):
			_stage._select_tool_category(_before)
		_before = ""


func _process(delta: float) -> void:
	_grip = maxf(0.0, _grip - delta * 4.0)
	if not _stage._enemies.is_empty() or _drawn:
		_drawn = not _stage._enemies.is_empty()
		queue_redraw()


func tick(delta: float) -> void:
	if not is_locked():
		return
	var enemies: Array = _stage._enemies
	if float(target["hp"]) <= 0.0 or not enemies.any(func(e: Dictionary) -> bool: return is_same(e, target)):
		var next: Dictionary = _stage._nearest_foe(_stage._ship_pos)
		if next.is_empty():
			release()
			return
		target = next
		_grip = 1.0
	_wait -= delta
	if _wait <= 0.0 and _in_reach():
		_wait = PAUSE
		_stage._fire_pulse()


func _draw() -> void:
	if not _stage._combat_group.visible or _stage._enemies.is_empty():
		return
	var time: float = _stage._anim_time
	var first: Dictionary = {} if _known else _stage._nearest_foe(_stage._ship_pos)
	for spot: Array in spots():
		var e: Dictionary = spot[0]
		var at: Vector2 = spot[1]
		var mine: bool = is_same(e, target)
		if spot[2]:
			_arrow(at, mine)
		elif mine:
			_brackets(at, clampf(float(e["hp"]) / maxf(1.0, float(e["max_hp"])), 0.0, 1.0), time)
		else:
			var beat: float = 0.5 + 0.5 * sin(time * 4.0)
			draw_arc(at, 27.0 + 3.0 * beat, 0.0, TAU, 40, Color(RED, 0.30 + 0.25 * beat), 2.0, true)
			if is_same(e, first):
				_word(at + Vector2(0.0, 52.0), "Antippen: Angriff")


func _brackets(at: Vector2, life: float, time: float) -> void:
	var wide: float = 34.0 + 30.0 * _grip
	draw_arc(at, wide - 7.0, -PI * 0.5, -PI * 0.5 + TAU, 48, Color(0.0, 0.03, 0.05, 0.55), 5.0, true)
	if life > 0.01:
		draw_arc(at, wide - 7.0, -PI * 0.5, -PI * 0.5 + TAU * life, 48, RED, 3.5, true)
	for i: int in range(4):
		var turn: float = time * 0.7 + float(i) * PI * 0.5
		draw_arc(at, wide, turn - 0.36, turn + 0.36, 12, Color(0.0, 0.03, 0.05, 0.6), 7.0, true)
		draw_arc(at, wide, turn - 0.34, turn + 0.34, 12, Color(1.0, 0.86, 0.45), 4.0, true)


func _arrow(at: Vector2, mine: bool) -> void:
	var way: Vector2 = (at - _stage._cam.unproject_position(_stage._ship_pos)).normalized()
	var side: Vector2 = way.orthogonal()
	var color: Color = Color(1.0, 0.86, 0.45) if mine else RED
	draw_circle(at, 19.0, Color(0.02, 0.08, 0.11, 0.82))
	draw_arc(at, 19.0, 0.0, TAU, 32, color, 2.5, true)
	draw_colored_polygon(PackedVector2Array([at + way * 11.0, at - way * 6.0 + side * 9.0, at - way * 2.0, at - way * 6.0 - side * 9.0]), color)


func _word(at: Vector2, what: String) -> void:
	var font: Font = UITheme.get_ui_font(700)
	var from: Vector2 = Vector2(clampf(at.x - 100.0, -34.0, get_viewport_rect().size.x - 166.0), at.y)
	draw_string_outline(font, from, what, HORIZONTAL_ALIGNMENT_CENTER, 200.0, 14, 6, Color(0.02, 0.07, 0.10, 0.9))
	draw_string(font, from, what, HORIZONTAL_ALIGNMENT_CENTER, 200.0, 14, Color(1.0, 0.90, 0.82))
