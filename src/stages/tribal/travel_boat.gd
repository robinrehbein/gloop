class_name TravelBoat
extends Node3D
## The boat on the river bank that takes the chief to the villages of others.

const TribalProps: GDScript = preload("res://src/stages/tribal/tribal_props.gd")
const BERTH: Vector3 = Vector3(-12.6, 0.02, -1.0)
const AWAY: Vector3 = Vector3(-20.0, 0.02, 5.5)
const TRIP: float = 2.2
const REACH: float = 52.0

var sailing: float = -1.0
var _asked: float = 0.0
var _time: float = 0.0
var _bubble: Node3D = null


func setup(color: Color) -> void:
	name = "TravelBoat"
	position = BERTH
	rotation.y = atan2(AWAY.x - BERTH.x, AWAY.z - BERTH.z)
	add_child(TribalProps.build_wood_boat(1.25))
	var flag: Node3D = TribalProps.build_tribal_banner(color, 0.62)
	flag.position = Vector3(0.0, 0.18, -1.25)
	add_child(flag)
	_bubble = RaidVisit.bubble("tribe", 0)
	_bubble.position.y = 2.7
	add_child(_bubble)


## Boat and bubble are both easy to hit, however far away the camera is.
func is_hit(cam: Camera3D, screen: Vector2) -> bool:
	if sailing >= 0.0:
		return false
	for up: float in [0.4, 1.5, 2.7]:
		var spot: Vector3 = position + Vector3.UP * up
		if not cam.is_position_behind(spot) and cam.unproject_position(spot).distance_to(screen) < REACH:
			return true
	return false


## The first tap asks, a second one shortly after casts off.
func tap() -> bool:
	if _asked > 0.0:
		sailing = 0.0
		_bubble.visible = false
		return true
	_asked = 6.0
	return false


func seat() -> Vector3:
	return to_global(Vector3(0.0, 0.34, 0.25))


## True once the boat is far enough out on the river.
func advance(delta: float) -> bool:
	_time += delta
	_asked = maxf(0.0, _asked - delta)
	var size: float = (1.28 + 0.12 * sin(_time * 7.0)) if _asked > 0.0 else 1.0 + 0.04 * sin(_time * 2.0)
	_bubble.scale = _bubble.scale.lerp(Vector3.ONE * size, 1.0 - exp(-9.0 * delta))
	var way: float = 0.0
	if sailing >= 0.0:
		sailing += delta
		way = pow(clampf(sailing / TRIP, 0.0, 1.0), 1.6)
	position = BERTH.lerp(AWAY, way) + Vector3.UP * 0.05 * sin(_time * 1.7)
	rotation.z = 0.05 * sin(_time * 1.3)
	return sailing >= TRIP
