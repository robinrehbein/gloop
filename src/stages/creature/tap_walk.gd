class_name TapWalk
extends Node3D

## Touch the world to go there. A tap on the ground or on food sets a goal the creature walks to,
## a tap on an animal selects it and offers what can be done with it right beside it.
## The stick always wins: as soon as it is pushed, the goal is forgotten.

signal bite_wanted(r: Dictionary)
signal sing_wanted()
signal duel_wanted(r: Dictionary)

const IslandBuilder = preload("res://src/stages/creature/island_world_builder.gd")

const SIGHT: float = 90.0
const GROUND_SIGHT: float = 240.0
const BITE_DIST: float = 3.3
const SING_DIST: float = 6.0
## Half the smallest target on screen, about a fingertip.
const FINGER_PX: float = 34.0
const FEELERS: Array[float] = [0.0, 0.42, -0.42, 0.85, -0.85, 1.35, -1.35, 1.9, -1.9]
const ORB: float = 52.0

## "" (nothing to do), "go" (a place), "food" (something that vanishes when eaten), "bite" or "sing".
var order: String = ""
var place: Vector3 = Vector3.ZERO
var selected: Dictionary = {}

var _food: Dictionary = {}
var _best: float = INF
var _stuck: float = 0.0
var _lean: float = 0.0
var _last_at: Vector3 = Vector3.INF
var _pulse: float = 0.0
var _goal_ring: MeshInstance3D
var _pick_ring: MeshInstance3D
var _menu: Control
var _name: Label
var _duel: Button


func setup(canvas: CanvasLayer) -> void:
	_goal_ring = _make_ring(UITheme.ACCENT_CYAN)
	_pick_ring = _make_ring(UITheme.ACCENT_AMBER)
	_menu = Control.new()
	_menu.name = "AnimalMenu"
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.size = Vector2(ORB * 2.0 + 14.0, ORB + 46.0)
	_menu.visible = false
	canvas.add_child(_menu)
	canvas.move_child(_menu, 0)
	_name = Label.new()
	_name.size = Vector2(_menu.size.x + 60.0, 18.0)
	_name.position = Vector2(-30.0, 0.0)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.add_theme_font_override("font", UITheme.get_ui_font(700))
	_name.add_theme_font_size_override("font_size", 13)
	_name.add_theme_color_override("font_outline_color", Color(0.024, 0.066, 0.079, 0.95))
	_name.add_theme_constant_override("outline_size", 5)
	_menu.add_child(_name)
	var bite: Button = UITheme.make_action_orb("bite", "Biss", UITheme.ACCENT_RED, ORB)
	bite.position = Vector2(0.0, 22.0)
	bite.pressed.connect(command.bind("bite"))
	_menu.add_child(bite)
	var sing: Button = UITheme.make_action_orb("sing", "Singen", UITheme.ACCENT_CYAN, ORB)
	sing.position = Vector2(ORB + 14.0, 22.0)
	sing.pressed.connect(command.bind("sing"))
	_menu.add_child(sing)
	_duel = UITheme.make_action_orb("combat", "Duell", UITheme.ACCENT_AMBER, ORB)
	_duel.position = Vector2((ORB + 14.0) * 2.0, 22.0)
	_duel.pressed.connect(command.bind("duel"))
	_menu.add_child(_duel)


func _exit_tree() -> void:
	TouchInput.set_popup_rect(Rect2())


## Forgets where to go. The selected animal stays selected.
func stop() -> void:
	order = ""
	_food = {}


func deselect() -> void:
	if order in ["bite", "sing", "duel"]:
		stop()
	selected = {}


func command(what: String) -> void:
	if not is_live(selected):
		return
	_set_order(what)
	if what == "sing":
		sing_wanted.emit()


func go_to(at: Vector3) -> void:
	deselect()
	place = at
	_set_order("go")


func go_eat(food: Dictionary) -> void:
	deselect()
	_set_order("food")
	_food = food


func select(r: Dictionary) -> void:
	stop()
	selected = r


func _set_order(what: String) -> void:
	order = what
	_food = {}
	_best = INF
	_stuck = 0.0
	_lean = 0.0


static func is_live(r: Dictionary) -> bool:
	return not r.is_empty() and not bool(r.get("extinct", false)) and not bool(r.get("allied", false)) and is_instance_valid(r.get("node"))


## The leaders of all nests can be challenged to a duel, only alphas and giants do not bother.
static func can_duel(r: Dictionary) -> bool:
	return not bool(r.get("is_alpha", false)) and not bool(r.get("is_epic", false))


## What lies under the finger: {"rival"}, {"food"}, {"at"} or nothing. Near things win over the ground behind.
func pick(cam: Camera3D, screen: Vector2, rivals: Array[Dictionary], foods: Array[Dictionary]) -> Dictionary:
	var from: Vector3 = cam.project_ray_origin(screen)
	var ground: Vector3 = ground_hit(from, cam.project_ray_normal(screen))
	var reach: float = SIGHT
	if ground.is_finite():
		reach = minf(reach, from.distance_to(ground) + 6.0)
	var best: Dictionary = {}
	var best_miss: float = 1.0
	for r: Dictionary in rivals:
		if is_live(r):
			var n: Node3D = r["node"] as Node3D
			var miss: float = _miss(cam, screen, n.global_position, 1.0 * n.scale.y, reach)
			if n.is_visible_in_tree() and miss < best_miss:
				best_miss = miss
				best = {"rival": r}
	for f: Dictionary in foods:
		var n: Node3D = f["node"] as Node3D
		var miss: float = _miss(cam, screen, n.global_position, 0.8, reach)
		if miss < best_miss:
			best_miss = miss
			best = {"food": f}
	if best.is_empty() and ground.is_finite():
		best = {"at": ground}
	return best


## Distance of the finger from a thing, as a share of its size on screen. Above 1 is a miss.
static func _miss(cam: Camera3D, screen: Vector2, at: Vector3, half: float, reach: float) -> float:
	var mid: Vector3 = at + Vector3.UP * half
	if cam.is_position_behind(mid) or cam.global_position.distance_to(mid) > reach:
		return INF
	var on: Vector2 = cam.unproject_position(mid)
	var size: float = on.distance_to(cam.unproject_position(mid + cam.global_basis.y * half * 1.25))
	return on.distance_to(screen) / maxf(FINGER_PX, size)


## Where a view ray meets land or water, or INF if it leaves for the sky.
static func ground_hit(from: Vector3, dir: Vector3) -> Vector3:
	var near: float = 0.0
	var far: float = 0.0
	while far < GROUND_SIGHT:
		near = far
		far += 0.6 + far * 0.03
		if _above(from + dir * far) <= 0.0:
			for i: int in range(10):
				var mid: float = (near + far) * 0.5
				if _above(from + dir * mid) > 0.0:
					near = mid
				else:
					far = mid
			var at: Vector3 = from + dir * far
			at.y = surface(at.x, at.z)
			return at
	return Vector3.INF


static func surface(x: float, z: float) -> float:
	return maxf(IslandBuilder.WATER_LEVEL, IslandBuilder.sample_height(x, z))


static func _above(p: Vector3) -> float:
	return p.y - surface(p.x, p.z)


## The way to go in this frame, up to length 1. Zero when there is nothing to do.
func steer(at: Vector3, solids: Array[Vector4], delta: float) -> Vector3:
	# Carried to another place, for example by the map or after fainting.
	if _last_at.is_finite() and _last_at.distance_to(at) > 8.0:
		deselect()
		stop()
	_last_at = at
	if order.is_empty():
		return Vector3.ZERO
	var goal: Vector3 = place
	var near: float = 0.6
	match order:
		"food":
			if not is_instance_valid(_food.get("node")) or float(_food.get("cooldown", 0.0)) > 0.0:
				stop()
				return Vector3.ZERO
			goal = (_food["node"] as Node3D).position
			near = 0.8
		"bite", "sing", "duel":
			if not is_live(selected):
				deselect()
				return Vector3.ZERO
			goal = (selected["node"] as Node3D).position
			near = BITE_DIST if order == "bite" else SING_DIST
	place = goal
	var way: Vector2 = Vector2(goal.x - at.x, goal.z - at.z)
	var left: float = way.length()
	if left <= near:
		var done: String = order
		stop()
		if done == "bite":
			bite_wanted.emit(selected)
		elif done == "duel":
			duel_wanted.emit(selected)
		return Vector3.ZERO

	# An animal may run away, but a place that never comes closer cannot be reached.
	if left < _best - 0.25:
		_best = left
		_stuck = 0.0
	else:
		_stuck += delta
		if _stuck > 4.0:
			stop()
			return Vector3.ZERO

	var dir: Vector2 = way / left
	var best_cost: float = INF
	var turn: float = 0.0
	for a: float in FEELERS:
		var cost: float = absf(a) + absf(a - _lean) * 0.35 + _blocked(at, dir.rotated(a), minf(left, 5.0), solids)
		if cost < best_cost:
			best_cost = cost
			turn = a
	_lean = turn
	dir = dir.rotated(turn)
	return Vector3(dir.x, 0.0, dir.y) * clampf((left - near) / 1.6, 0.35, 1.0)


## How bad a direction is: trunks, boulders and walls of rock.
static func _blocked(at: Vector3, dir: Vector2, ahead: float, solids: Array[Vector4]) -> float:
	var cost: float = 0.0
	for o: Vector4 in solids:
		var to: Vector2 = Vector2(o.x - at.x, o.y - at.z)
		var along: float = to.dot(dir)
		if along > 0.0 and along < ahead + o.z and at.y <= o.w and absf(to.cross(dir)) < o.z + 0.55:
			cost += 3.0 * (1.0 - 0.6 * along / (ahead + o.z))
	var here: float = surface(at.x, at.z)
	for step: float in [1.2, 2.6, 4.4]:
		if step > ahead + 0.6:
			break
		var next: float = surface(at.x + dir.x * step, at.z + dir.y * step)
		if next - here > 1.5 * minf(step, 1.8):
			cost += 2.5
		here = next
	return cost


## Rings on the ground and the menu beside the animal.
func show_state(cam: Camera3D, player_at: Vector3, delta: float) -> void:
	_pulse += delta
	_goal_ring.visible = order == "go" or order == "food"
	if _goal_ring.visible:
		_lay(_goal_ring, place, (0.55 if order == "go" else 1.0) * (1.0 + 0.10 * sin(_pulse * 6.0)))
	if not selected.is_empty() and (not is_live(selected) or (selected["node"] as Node3D).position.distance_to(player_at) > SIGHT):
		deselect()
	_pick_ring.visible = not selected.is_empty()
	_menu.visible = false
	if not selected.is_empty():
		var n: Node3D = selected["node"] as Node3D
		_lay(_pick_ring, n.position, 1.25 * n.scale.x * (1.0 + 0.04 * sin(_pulse * 4.0)))
		var view: Vector2 = LayoutManager.viewport_size
		var mid: Vector3 = n.global_position + Vector3.UP * n.scale.y
		if not cam.is_position_behind(mid):
			var on: Vector2 = cam.unproject_position(mid)
			if Rect2(Vector2.ZERO, view).has_point(on):
				var side: float = clampf(on.distance_to(cam.unproject_position(mid + cam.global_basis.x * n.scale.x * 1.4)), 30.0, view.x * 0.22)
				_name.text = str(selected.get("name", ""))
				_duel.visible = can_duel(selected)
				_menu.size.x = (ORB + 14.0) * (3.0 if _duel.visible else 2.0) - 14.0
				_name.size.x = _menu.size.x + 60.0
				var to: Vector2 = on + Vector2(side, -_menu.size.y * 0.6)
				# The right thumb has its buttons there, so the menu changes sides.
				if to.x + _menu.size.x > view.x * 0.72:
					to.x = on.x - side - _menu.size.x
				_menu.position = to.clamp(Vector2(40.0, 60.0), view - _menu.size - Vector2(40.0, 12.0))
				_menu.visible = true
	TouchInput.set_popup_rect(Rect2(_menu.position + Vector2(0.0, 20.0), _menu.size - Vector2(0.0, 20.0)).grow(6.0) if _menu.visible else Rect2())


static func _lay(ring: MeshInstance3D, at: Vector3, size: float) -> void:
	var up: Vector3 = IslandBuilder.sample_normal(at.x, at.z) if at.y > IslandBuilder.WATER_LEVEL + 0.05 else Vector3.UP
	ring.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)).scaled(Vector3.ONE * size), Vector3(at.x, surface(at.x, at.z) + 0.10, at.z))


func _make_ring(col: Color) -> MeshInstance3D:
	var mesh: TorusMesh = TorusMesh.new()
	mesh.inner_radius = 0.90
	mesh.outer_radius = 1.04
	mesh.rings = 40
	mesh.ring_segments = 6
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(col, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.mesh = mesh
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	add_child(ring)
	return ring
