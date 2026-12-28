class_name VillageGuest
extends Node3D
## A friend from another village: lands on the bank, walks to the fire, sings and dances there until
## somebody says hello, then goes home again. Only for the eye, the book is kept by VillageGuests.

const TribalProps: GDScript = preload("res://src/stages/tribal/tribal_props.gd")
const TribalTerrain: GDScript = preload("res://src/stages/tribal/tribal_terrain.gd")
const MeshFuse: GDScript = preload("res://src/visual/mesh_fuse.gd")
const FAR: Vector3 = Vector3(-17.0, 0.02, -8.0)
const BEND: Vector3 = Vector3(-20.5, 0.02, 5.0) # The river turns here.
const BERTH: Vector3 = Vector3(-13.4, 0.02, 11.4)
const BANK: Vector3 = Vector3(-10.2, 0.0, 13.2)
const SAIL: float = 5.5
const HOP: float = 0.55
const SPEED: float = 3.4
const STAY_AFTER: float = 7.0
const REACH: float = 58.0
const SIZE: float = 1.15
## In view on a narrow screen too. The tribe keeps it free, see TribeLife.kept_free.
const PLACE: Vector3 = Vector3(1.7, 0.0, 5.4)


## Camera focus that keeps both boat berth and landing bank inside a portrait frame.
static func landing_focus() -> Vector3:
	var spot: Vector3 = BERTH.lerp(BANK, 0.45)
	return Vector3(spot.x, 0.72, spot.z)

enum Step { LANDING, COMING, STAYING, GOING, LEAVING, GONE }

var guest: Dictionary = {}
var step: Step = Step.LANDING
var actor: Node3D = null

var _boat: Node3D = null
var _boat_box: AABB = AABB()
var _basket: Node3D = null
var _anim: ProceduralAnimator = null
var _nav: RefCounted = null
var _path: PackedVector3Array = PackedVector3Array()
var _place: Vector3 = Vector3.ZERO
var _fire: Vector3 = Vector3.ZERO
var _time: float = 0.0
var _part: float = 0.0
var _show_in: float = 0.6
var _shows: int = 0
var _stay: float = INF


func setup(who: Dictionary, nav: RefCounted, fire: Vector3) -> void:
	name = "VillageGuest"
	guest = who
	_nav = nav
	_place = fire + PLACE
	_fire = fire
	var color: Color = Color(0.95, 0.66, 0.22)
	if who.get("back") is Dictionary:
		color = Color.from_string(str(((who["back"] as Dictionary)["village"] as Dictionary).get("color", "")), color)
	_boat = Node3D.new()
	var hull: Node3D = TribalProps.build_wood_boat(1.15)
	_boat.add_child(hull)
	_boat_box = _mesh_bounds(hull)
	var flag: Node3D = TribalProps.build_tribal_banner(color, 0.58)
	flag.position = Vector3(0.0, 0.18, -1.15)
	_boat.add_child(flag)
	add_child(_boat)
	var look: Dictionary = who["look"] if who.get("look") is Dictionary and not (who["look"] as Dictionary).is_empty() else CreatureDNA.generate_random_species(int(who.get("at", 1)), "creature", "random")
	actor = PartMeshFactory.build_creature_actor(CreatureDNA.sanitize(look.duplicate(true)))
	MeshFuse.fuse_creature(actor)
	actor.scale = Vector3.ONE * SIZE
	add_child(actor)
	_anim = actor.get_node("ProceduralAnimator") as ProceduralAnimator
	if who.get("gift") == true:
		_basket = TribalProps.build_gift_basket()
		_basket.position = Vector3(0.0, 0.75, 0.95)
		_basket.scale = Vector3.ONE * 1.5
		(actor.get_node("BodyRoot") if actor.has_node("BodyRoot") else actor).add_child(_basket)
	_float(0.0)


## True when `pos` lies on the guest's wooden boat at its landing.
func on_wood(pos: Vector3) -> bool:
	if _boat == null or not is_instance_valid(_boat) or _boat_box.size == Vector3.ZERO or _boat.scale.x < 0.5:
		return false
	var local: Vector3 = (pos - _boat.position).rotated(Vector3.UP, -_boat.rotation.y)
	return (
		local.x >= _boat_box.position.x - 0.15
		and local.x <= _boat_box.end.x + 0.15
		and local.z >= _boat_box.position.z - 0.15
		and local.z <= _boat_box.end.z + 0.15
	)


static func _mesh_bounds(node: Node3D) -> AABB:
	var box: AABB = AABB()
	var has: bool = false
	var stack: Array[Dictionary] = [{"node": node, "xf": Transform3D.IDENTITY}]
	while not stack.is_empty():
		var item: Dictionary = stack.pop_back()
		var cur: Node = item["node"] as Node
		var xf: Transform3D = item["xf"] as Transform3D
		if cur is Node3D and cur != node:
			xf = xf * (cur as Node3D).transform
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null:
				var xa: AABB = xf * mi.mesh.get_aabb()
				box = xa if not has else box.merge(xa)
				has = true
		for ch: Node in cur.get_children():
			stack.append({"node": ch, "xf": xf})
	return box


func is_here() -> bool:
	return step == Step.STAYING and _stay == INF


func is_hit(cam: Camera3D, screen: Vector2) -> bool:
	if step == Step.LEAVING or step == Step.GONE or step == Step.GOING:
		return false
	for up: float in [0.5, 1.5]:
		var spot: Vector3 = actor.global_position + Vector3.UP * up
		if not cam.is_position_behind(spot) and cam.unproject_position(spot).distance_to(screen) < REACH * 0.7:
			return true
	return false


## The tribe says hello: the basket goes down, a last dance, then the way home.
func say_hello(basket_to: Node) -> void:
	_stay = STAY_AFTER
	_show_in = 0.0
	if _basket != null:
		var at: Vector3 = actor.global_position + actor.global_basis.z.normalized() * 1.3
		at.y = TribalTerrain.get_surface_height(at.x, at.z)
		_basket.reparent(basket_to)
		_basket.global_rotation = Vector3.ZERO
		_basket.create_tween().tween_property(_basket, "global_position", at, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		var gone: Tween = _basket.create_tween()
		gone.tween_interval(STAY_AFTER + 3.0)
		gone.tween_property(_basket, "scale", Vector3.ONE * 0.01, 0.4)
		gone.tween_callback(_basket.queue_free)
		_basket = null


## Returns true when the guest has something to show right now: "sing" or "dance" in `shown`.
func advance(delta: float) -> String:
	_time += delta
	match step:
		Step.LANDING:
			_part = minf(1.0, _part + delta / SAIL)
			_float(1.0 - pow(1.0 - _part, 2.0))
			if _part >= 1.0:
				_go(Step.COMING, _place)
		Step.COMING, Step.GOING:
			_bob()
			if _walk(delta):
				_anim.move_speed = 0.0
				_part = 0.0
				step = Step.STAYING if step == Step.COMING else Step.LEAVING
		Step.STAYING:
			_bob()
			# Half to the tribe and half to the player, who wants to see a face and not a back.
			var yaw: float = atan2(_fire.x - actor.position.x, _fire.z - actor.position.z) + 1.5
			actor.rotation.y = lerp_angle(actor.rotation.y, yaw, 1.0 - exp(-6.0 * delta))
			_stay -= delta
			if _stay <= 0.0:
				_go(Step.GOING, BANK)
				return ""
			_show_in -= delta
			if _show_in <= 0.0:
				_show_in = 4.2
				_shows += 1
				var what: String = "sing" if _shows % 2 == 1 else "dance"
				_anim.trigger_emote(what, 2.4)
				return what
		Step.LEAVING:
			_part = minf(1.0, _part + delta / SAIL)
			_float(1.0 - pow(_part, 1.7))
			if _part >= 1.0:
				step = Step.GONE
	return ""


func _go(next: Step, to: Vector3) -> void:
	step = next
	var from: Vector3 = BANK if next == Step.COMING else actor.position
	_path = _nav.find_path(from, to) if _nav != null else PackedVector3Array([to])
	if next == Step.COMING:
		_path.insert(0, BANK)


## The boat rocks at its berth while the guest is ashore.
func _bob() -> void:
	_boat.position.y = BERTH.y + 0.05 * sin(_time * 1.7)
	_boat.rotation.z = 0.05 * sin(_time * 1.3)


## 0 is far out on the river, 1 at the berth; the guest stands in the boat.
func _float(way: float) -> void:
	_boat.position = river(way)
	_boat.scale = Vector3.ONE * clampf(way * 8.0, 0.01, 1.0)
	actor.visible = way > 0.1
	var along: Vector3 = river(minf(way + 0.02, 1.0)) - river(minf(way, 0.98))
	_boat.rotation.y = atan2(along.x, along.z) + (PI if step == Step.LEAVING else 0.0)
	_bob()
	actor.position = _boat.position + Vector3.UP * 0.34
	actor.rotation.y = _boat.rotation.y


static func river(way: float) -> Vector3:
	return FAR.lerp(BEND, way).lerp(BEND.lerp(BERTH, way), way)


func _walk(delta: float) -> bool:
	if _path.is_empty():
		return true
	var goal: Vector3 = _path[0]
	var way: Vector3 = Vector3(goal.x - actor.position.x, 0.0, goal.z - actor.position.z)
	if way.length() <= SPEED * delta:
		actor.position = Vector3(goal.x, TribalTerrain.get_surface_height(goal.x, goal.z), goal.z)
		_path.remove_at(0)
		return _path.is_empty()
	var move: Vector3 = way.normalized() * SPEED * delta
	actor.position += move
	# Between boat and bank the ground lies under water, there the guest hops.
	var ground: float = TribalTerrain.get_surface_height(actor.position.x, actor.position.z)
	var ashore: float = clampf((actor.position.x - BERTH.x) / (BANK.x - BERTH.x), 0.0, 1.0)
	actor.position.y = maxf(ground, lerpf(_boat.position.y + 0.34, ground, ashore)) + HOP * sin(PI * ashore)
	actor.rotation.y = lerp_angle(actor.rotation.y, atan2(way.x, way.z), 1.0 - exp(-9.0 * delta))
	_anim.move_speed = SPEED
	return false
