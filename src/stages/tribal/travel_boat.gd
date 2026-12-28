class_name TravelBoat
extends Node3D
## The boat on the river bank that takes the chief to the villages of others.

const TribalProps: GDScript = preload("res://src/stages/tribal/tribal_props.gd")
const MeshFuse: GDScript = preload("res://src/visual/mesh_fuse.gd")
const BERTH: Vector3 = Vector3(-12.6, 0.02, -1.0)
const AWAY: Vector3 = Vector3(-20.0, 0.02, 5.5)
const TRIP: float = 2.2
const REACH: float = 52.0
## Where someone who comes about a raid waits, on the bank beside the boat.
const POST: Vector3 = Vector3(-9.4, 0.0, -1.6)

var sailing: float = -1.0
var _asked: float = 0.0
var _time: float = 0.0
var _bubble: Node3D = null
## Who raided the own village, empty without news.
var news_by: String = ""
## Village that waits for a visit in return.
var invited_by: String = ""
var _messenger: Node3D = null
var _shout: float = 1.0
var _boat_box: AABB = AABB()


func setup(color: Color) -> void:
	name = "TravelBoat"
	position = BERTH
	rotation.y = atan2(AWAY.x - BERTH.x, AWAY.z - BERTH.z)
	var hull: Node3D = TribalProps.build_wood_boat(1.25)
	add_child(hull)
	_boat_box = VillageGuest._mesh_bounds(hull)
	var flag: Node3D = TribalProps.build_tribal_banner(color, 0.62)
	flag.position = Vector3(0.0, 0.18, -1.25)
	add_child(flag)
	_bubble = RaidVisit.bubble("tribe", 0)
	_bubble.position.y = 2.7
	add_child(_bubble)


## True when `pos` lies on the travel boat's wooden hull.
func on_wood(pos: Vector3) -> bool:
	if _boat_box.size == Vector3.ZERO or sailing >= 0.0:
		return false
	var local: Vector3 = (pos - position).rotated(Vector3.UP, -rotation.y)
	return (
		local.x >= _boat_box.position.x - 0.15
		and local.x <= _boat_box.end.x + 0.15
		and local.z >= _boat_box.position.z - 0.15
		and local.z <= _boat_box.end.z + 0.15
	)


## Whoever raided the village waits at the boat to show how it went.
func bring_news(by: String, look: Dictionary, ground: float) -> void:
	news_by = by
	_messenger = PartMeshFactory.build_creature_actor(look)
	MeshFuse.fuse_creature(_messenger)
	add_child(_messenger)
	_messenger.top_level = true
	_messenger.scale = Vector3.ONE * 1.05
	_messenger.global_position = Vector3(POST.x, ground, POST.z)
	_messenger.rotation.y = atan2(-POST.x, -POST.z)
	var tool_node: Node3D = TribalProps.build_tool_mesh("spear")
	tool_node.position = Vector3(0.58, 0.72, 0.28)
	(_messenger.get_node("BodyRoot") if _messenger.has_node("BodyRoot") else _messenger).add_child(tool_node)
	_bubble.queue_free()
	_bubble = RaidVisit.bubble("combat", 0)
	add_child(_bubble)
	_bubble.top_level = true
	_bubble.global_position = _messenger.global_position + Vector3.UP * 3.3


## A guest was welcomed: the next trip goes to their village.
func invite(by: String) -> void:
	invited_by = by
	if news_by.is_empty():
		((_bubble as Node3D).get_node("Icon") as Sprite3D).texture = AssetLib.icon("heart", 96)


## Boat and bubble are both easy to hit, however far away the camera is.
func is_hit(cam: Camera3D, screen: Vector2) -> bool:
	if sailing >= 0.0:
		return false
	for up: float in [0.4, 1.5, 2.7]:
		var spot: Vector3 = position + Vector3.UP * up
		if not cam.is_position_behind(spot) and cam.unproject_position(spot).distance_to(screen) < REACH:
			return true
		if _messenger != null and cam.unproject_position(_messenger.global_position + Vector3.UP * up).distance_to(screen) < REACH:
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
	if _messenger != null:
		_shout -= delta
		if _shout <= 0.0:
			_shout = 3.4
			(_messenger.get_node("ProceduralAnimator") as ProceduralAnimator).trigger_emote("dance", 1.4)
	var way: float = 0.0
	if sailing >= 0.0:
		sailing += delta
		way = pow(clampf(sailing / TRIP, 0.0, 1.0), 1.6)
	position = BERTH.lerp(AWAY, way) + Vector3.UP * 0.05 * sin(_time * 1.7)
	rotation.z = 0.05 * sin(_time * 1.3)
	return sailing >= TRIP
