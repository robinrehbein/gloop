class_name TribeLife
extends RefCounted
## What the tribe does while it waits for orders: sits around the fire, chats, dances, changes places.
## Only for the eye; it never touches food, orders or fights.

const CAMP_RADIUS: float = 7.0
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
