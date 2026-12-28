class_name TribeLife
extends RefCounted
## What the tribe does while it waits for orders: sits around the fire, chats, dances, changes places.
## Only for the eye; it never touches food, orders or fights.

const CAMP_RADIUS: float = 7.0
const STEP_HEAR_RANGE: float = 24.0
const STEP_NEAR_DB: float = -4.0
const STEP_FAR_DB: float = -20.0
## Angle from the viewer's side of the fire and distance to it. The hut and the food pile stay free.
const PLACES: Array[Vector2] = [
	Vector2(-1.42, 3.15), Vector2(-0.52, 3.15), Vector2(0.52, 3.15), Vector2(1.42, 3.15),
	Vector2(-1.05, 4.9), Vector2(1.05, 4.9), Vector2(0.0, 4.7), Vector2(-1.60, 5.2),
	Vector2(1.60, 5.4), Vector2(-0.58, 5.6), Vector2(0.58, 5.6), Vector2(0.0, 6.6),
]
const MOODS: Array[String] = ["sing", "dance", "charm", "pose", "dance"]

## Own dice, so idling never shifts the rolls of raids and food.
static var _dice: RandomNumberGenerator = RandomNumberGenerator.new()


## A guest stands here, INF if there is none.
static var kept_free: Vector3 = Vector3.INF


static func place(index: int, fire: Vector3) -> Vector3:
	var p: Vector2 = PLACES[posmod(index, PLACES.size())]
	return fire + Vector3(sin(p.x) * p.y, 0.0, cos(p.x) * p.y)


## Towards the fire, but those between the fire and the viewer turn sideways to a neighbour,
## so their faces stay visible.
static func facing(pos: Vector3, fire: Vector3) -> float:
	var to_fire: Vector3 = fire - pos
	var yaw: float = atan2(to_fire.x, to_fire.z)
	var in_front: float = clampf(-to_fire.z / maxf(to_fire.length(), 0.1), 0.0, 1.0)
	return yaw + in_front * (-1.0 if pos.x < fire.x else 1.0)


## One idle member, standing still. Returns the place to walk to, or INF to stay.
static func idle(m: Dictionary, index: int, members: Array[Dictionary], fire: Vector3, delta: float) -> Vector3:
	var node: Node3D = m["node"] as Node3D
	var away: Vector3 = node.position - fire
	away.y = 0.0
	if away.length() > CAMP_RADIUS:
		return Vector3.INF
	node.rotation.y = lerp_angle(node.rotation.y, facing(node.position, fire), clampf(delta * 3.0, 0.0, 1.0))
	var wait: float = float(m.get("life_wait", 1.5 + float(index) * 1.1)) - delta
	if wait > 0.0:
		m["life_wait"] = wait
		return Vector3.INF
	m["life_wait"] = _dice.randf_range(3.5, 8.0)
	if _dice.randf() < 0.4:
		var free: Vector3 = _free_place(members, fire)
		if free.is_finite():
			m["stroll_time"] = 5.0
			return free
	var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.trigger_emote(MOODS[int(_dice.randi() % 1000) % MOODS.size()], _dice.randf_range(1.2, 2.2))
	return Vector3.INF


## How close counts as arrived. Strolling goes right up to the place, but not for ever.
static func reach(m: Dictionary, delta: float) -> float:
	if str(m["role"]) == "gather" and not bool(m["carrying"]):
		# Workers have a place of their own; whoever cannot get there stops close by after a while.
		var node: Node3D = m["node"] as Node3D
		var goal: Vector3 = m["target"] as Vector3
		var near: bool = Vector2(goal.x - node.position.x, goal.z - node.position.z).length() < 2.6
		m["near_time"] = float(m.get("near_time", 0.0)) + delta if near else 0.0
		return 0.42 + maxf(0.0, float(m["near_time"]) - 1.0)
	var left: float = float(m.get("stroll_time", 0.0))
	if left <= 0.0 or str(m["role"]) != "idle":
		m["stroll_time"] = 0.0
		return 1.25
	m["stroll_time"] = left - delta
	return 0.4


static func _free_place(members: Array[Dictionary], fire: Vector3) -> Vector3:
	var first: int = int(_dice.randi() % 1000) % PLACES.size()
	for k: int in range(PLACES.size()):
		var spot: Vector3 = place(first + k, fire)
		var taken: bool = kept_free.is_finite() and Vector2(kept_free.x - spot.x, kept_free.z - spot.z).length() < 2.8
		for m: Dictionary in members:
			var goal: Vector3 = m["target"] as Vector3
			taken = taken or Vector2(goal.x - spot.x, goal.z - spot.z).length() < 2.8
		if not taken:
			return spot
	return Vector3.INF


## What a foot meets in the valley: wood on planks, grass, sand or wading in water.
static func ground_sound(x: float, z: float, wood_fn: Callable = Callable()) -> String:
	if wood_fn.is_valid() and bool(wood_fn.call(Vector3(x, 0.0, z))):
		return "wood"
	var terrain: Script = load("res://src/stages/tribal/tribal_terrain.gd")
	if bool(terrain.call("is_water", x, z)):
		return "wade"
	if float(terrain.call("get_height", x, z)) < float(terrain.get("SAND_TOP")):
		return "sand"
	return "grass"


## Volume offset in dB for a valley step at `dist` metres from the listener, or -INF beyond hearing range.
static func step_db(dist: float) -> float:
	if not is_finite(dist) or dist < 0.0 or dist >= STEP_HEAR_RANGE:
		return -INF
	return lerpf(STEP_NEAR_DB, STEP_FAR_DB, dist / STEP_HEAR_RANGE)


## Connects only figures near enough to be heard and feeds their footsteps into one per-phase budget.
class StepEar:
	extends Node

	var budget: RefCounted = null
	var _connected: Dictionary = {}
	var _listener: Vector3 = Vector3.ZERO
	var _floor_fn: Callable = Callable()
	var _wood_fn: Callable = Callable()

	func setup(step_budget: RefCounted, floor_fn: Callable = Callable(), wood_fn: Callable = Callable()) -> void:
		name = "StepEar"
		_floor_fn = floor_fn
		_wood_fn = wood_fn
		budget = step_budget

	func _exit_tree() -> void:
		clear()

	func connected_count() -> int:
		return _connected.size()

	func sync(listener: Vector3, actors: Array[Node3D]) -> void:
		_listener = listener
		var keep: Dictionary = {}
		var max_sq: float = STEP_HEAR_RANGE * STEP_HEAR_RANGE
		if listener.is_finite():
			for actor: Node3D in actors:
				if actor == null or not is_instance_valid(actor):
					continue
				if listener.distance_squared_to(actor.position) >= max_sq:
					continue
				var id: int = actor.get_instance_id()
				keep[id] = true
				if _connected.has(id):
					continue
				var anim: ProceduralAnimator = actor.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
				if anim == null:
					continue
				var cb: Callable = _on_step.bind(actor)
				anim.stepped.connect(cb)
				_connected[id] = {"anim": anim, "cb": cb}
		for id_var: Variant in _connected.keys():
			var id: int = int(id_var)
			if keep.has(id):
				continue
			var entry: Dictionary = _connected[id]
			var anim_var: Variant = entry["anim"]
			var cb: Callable = entry["cb"] as Callable
			if is_instance_valid(anim_var):
				var anim: ProceduralAnimator = anim_var as ProceduralAnimator
				if anim.stepped.is_connected(cb):
					anim.stepped.disconnect(cb)
			_connected.erase(id)

	func flush(delta: float) -> void:
		if budget != null:
			budget.call("flush", delta)

	func clear() -> void:
		for id_var: Variant in _connected.keys():
			var entry: Dictionary = _connected[id_var]
			var anim_var: Variant = entry["anim"]
			var cb: Callable = entry["cb"] as Callable
			if is_instance_valid(anim_var):
				var anim: ProceduralAnimator = anim_var as ProceduralAnimator
				if anim.stepped.is_connected(cb):
					anim.stepped.disconnect(cb)
		_connected.clear()
		if budget != null:
			budget.call("clear")

	func _on_step(other: bool, actor: Node3D) -> void:
		if budget == null or not is_instance_valid(actor) or not _listener.is_finite():
			return
		var anim: ProceduralAnimator = actor.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if anim == null or anim.move_speed < 0.85:
			return
		var ground_y: float = float(_floor_fn.call(actor.position)) if _floor_fn.is_valid() else float((load("res://src/stages/tribal/tribal_terrain.gd") as Script).call("get_surface_height", actor.position.x, actor.position.z))
		if actor.position.y > ground_y + 0.40:
			return
		var dist: float = _listener.distance_to(actor.position)
		var gain_db: float = TribeLife.step_db(dist)
		if not is_finite(gain_db):
			return
		var ground: String = TribeLife.ground_sound(actor.position.x, actor.position.z, _wood_fn)
		var force: float = clampf((anim.move_speed - 1.5) / 8.5, 0.15, 0.65)
		budget.call("offer", dist, ground, force, other, gain_db, false)
