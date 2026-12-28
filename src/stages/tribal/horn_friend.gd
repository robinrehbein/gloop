class_name HornFriend
extends Node3D
## The Grummhorn that was won over with songs lives beside the village from then on. A tap on it, and one
## of the tribe climbs up: Stick or taps on the ground lead it through the valley, the next tap gets off.

const TribalTerrain: Script = preload("res://src/stages/tribal/tribal_terrain.gd")

const MeshFuse: Script = preload("res://src/visual/mesh_fuse.gd")

const HOME: Vector3 = Vector3(5.0, 0.0, 8.5)
const RIDE_PACE: float = 8.5
const WALK_PACE: float = 2.0
## Metres from one hoof beat to the next.
const STRIDE: float = 1.55
const DEEP: float = 0.55
const SEAT: Vector3 = Vector3(0.0, 3.05, 0.35)

var beast: Node3D = null
var rider: Dictionary = {}

var _host: Node3D
var _nav: RefCounted
var _anim: ProceduralAnimator = null
var _way: PackedVector3Array = PackedVector3Array()
var _calm: float = 4.0
var _pace: float = 0.0
var _thud: float = 0.0
var _hoof: float = 0.0
var _soft: bool = false
var _time: float = 0.0


func setup(host: Node3D, nav: RefCounted) -> void:
	name = "HornFriend"
	_host = host
	_nav = nav


func is_here() -> bool:
	return beast != null


func pace() -> float:
	return _pace


func is_ridden() -> bool:
	return not rider.is_empty()


## Takes over the animal the tribe has just sung to, or brings a new one after loading.
func move_in(animal: Node3D = null) -> void:
	if beast != null:
		return
	beast = animal
	if beast == null:
		beast = TribeHunt.build_beast()
		add_child(beast)
		beast.position = _on_ground(HOME)
		beast.rotation.y = 0.5
	else:
		beast.reparent(self)
		_walk_to(HOME)
	beast.rotation.x = 0.0
	beast.rotation.z = 0.0
	_anim = beast.find_child("ProceduralAnimator", true, false) as ProceduralAnimator
	beast.add_child(_build_garland())


func is_hit(cam: Camera3D, screen: Vector2, ground: Vector3) -> bool:
	if beast == null:
		return false
	if ground.is_finite() and Vector2(ground.x - beast.position.x, ground.z - beast.position.z).length() < 1.9:
		return true
	var mid: Vector3 = beast.position + Vector3.UP * 1.9
	if cam.is_position_behind(mid):
		return false
	var wide: float = cam.unproject_position(mid).distance_to(cam.unproject_position(mid + cam.global_basis.x * 1.9))
	return cam.unproject_position(mid).distance_to(screen) < maxf(38.0, wide)


## Up or down. Returns what to tell the player.
func tap() -> String:
	if is_ridden():
		get_off()
		return "Abgestiegen. Das %s trottet zurück zum Dorf." % TribeHunt.TITLE
	var best: Dictionary = {}
	var near: float = INF
	for m: Dictionary in _host.get("_members"):
		var far: float = (m["node"] as Node3D).position.distance_to(beast.position)
		# Whoever is free comes first.
		if str(m["role"]) != "idle":
			far += 100.0
		if far < near and not bool(m.get("piece", false)):
			near = far
			best = m
	if best.is_empty():
		return ""
	rider = best
	(_host.get("_work") as TribeWork).rest(best)
	_host.call("_set_carry_bundle", best, "")
	best["carrying"] = false
	best["role"] = "ride"
	_host.call("_refresh_member_tool", best)
	_way = PackedVector3Array()
	best["leap"] = 0.0
	best["leap_from"] = (best["node"] as Node3D).position
	AudioSynth.play_vocal("happy")
	if _anim != null:
		_anim.trigger_emote("celebrate", 0.9)
	return "Aufgesessen! Lenk mit dem Stick oder tipp, wohin es laufen soll. Ein Tipp aufs %s, und ihr steigt ab." % TribeHunt.TITLE


func get_off() -> void:
	if not is_ridden():
		return
	var node: Node3D = rider["node"]
	if is_instance_valid(node):
		node.position = _on_ground(beast.position + beast.basis.x * 2.2)
		node.rotation = Vector3(0.0, beast.rotation.y, 0.0)
		rider["target"] = node.position
		rider["path"] = PackedVector3Array()
	if str(rider["role"]) == "ride":
		rider["role"] = "idle"
	rider = {}
	_calm = 6.0


func ride_to(at: Vector3) -> void:
	_walk_to(at)


## Keeps the rider in the saddle. True as long as somebody sits there.
func holds(m: Dictionary, delta: float) -> bool:
	if not is_ridden() or not is_same(m, rider):
		return false
	if str(m["role"]) != "ride": # Sent somewhere else.
		var role: String = m["role"]
		var goal: Vector3 = m["target"]
		get_off()
		m["role"] = role
		m["target"] = goal
		m["path"] = _nav.find_path((m["node"] as Node3D).position, goal)
		m["path_idx"] = 0
		return false
	var node: Node3D = m["node"]
	m["leap"] = minf(1.0, float(m["leap"]) + delta * 1.7)
	var t: float = m["leap"]
	var seat: Vector3 = beast.to_global(SEAT + Vector3.UP * absf(sin(_time * 9.0)) * 0.10 * (_pace / RIDE_PACE))
	node.position = (m["leap_from"] as Vector3).lerp(seat, t) + Vector3.UP * sin(t * PI) * 1.8
	node.rotation = Vector3(beast.rotation.x, lerp_angle(node.rotation.y, beast.rotation.y, minf(1.0, delta * 12.0)), 0.0)
	var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.move_speed = 0.0
	return true


## `steer` is the wish of the stick on the ground, only used while somebody rides.
func tick(delta: float, steer: Vector3) -> void:
	if beast == null:
		return
	_time += delta
	var wish: Vector3 = Vector3.ZERO
	var top: float = RIDE_PACE if is_ridden() else WALK_PACE
	if is_ridden() and steer.length() > 0.05:
		_way = PackedVector3Array()
		wish = steer.limit_length(1.0)
	elif not _way.is_empty():
		wish = _way[0] - beast.position
		wish.y = 0.0
		if wish.length() < (0.9 if _way.size() > 1 else 0.4):
			_way.remove_at(0)
			wish = Vector3.ZERO if _way.is_empty() else _way[0] - beast.position
			wish.y = 0.0
		wish = wish.normalized() if wish.length() > 0.01 else Vector3.ZERO
	elif not is_ridden():
		_loiter(delta)
	_pace = move_toward(_pace, top * wish.length(), delta * 16.0)
	if wish.length() > 0.05:
		beast.rotation.y = lerp_angle(beast.rotation.y, atan2(wish.x, wish.z), 1.0 - exp(-7.0 * delta))
		_step(wish.normalized(), _pace * delta)
	if _anim != null:
		_anim.move_speed = _pace
	# In the brook the legs are under water.
	var bed: float = clampf(TribalTerrain.get_height(beast.position.x, beast.position.z), -DEEP, 100.0)
	beast.position.y = lerpf(beast.position.y, bed, 1.0 - exp(-14.0 * delta))
	_tread(delta)


## Walks on, wades through the brook, slides along the sea and around huts.
func _step(dir: Vector3, far: float) -> void:
	if is_wading():
		far *= 0.65
	var way: Vector3 = _nav.steer_around_obstacles(beast.position, dir, 1.1)
	if not _way.is_empty():
		# The paths of the valley know where one can cross.
		way = _nav.steer_around_obstacles(beast.position, dir, 0.55)
		way.y = 0.0
		beast.position += way.normalized() * far
		return
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var ahead: Vector3 = way.rotated(Vector3.UP, turn).normalized()
		if _leads_ashore(beast.position, ahead):
			beast.position += ahead * far
			return
	_pace = 0.0
	_way = PackedVector3Array()


## Water is no hindrance as long as the other bank is close.
static func _leads_ashore(from: Vector3, dir: Vector3) -> bool:
	for reach: float in [1.2, 2.5, 4.0, 5.5, 7.0]:
		var at: Vector3 = from + dir * reach
		if Vector2(at.x, at.z).length() > 38.0:
			return false
		if not TribalTerrain.is_water(at.x, at.z):
			return true
	return false


func is_wading() -> bool:
	return TribalTerrain.is_water(beast.position.x, beast.position.z)


## Every few steps of a gallop shake the ground.
func _tread(delta: float) -> void:
	if is_ridden() and _pace > 0.6:
		AudioSynth.travel("wind", 0.62 * _pace / RIDE_PACE)
		_hoof += _pace * delta
		if _hoof >= STRIDE:
			_hoof = 0.0
			_soft = not _soft
			if not is_wading():
				AudioSynth.play_hoof(_soft)
	if _pace < RIDE_PACE * 0.7:
		_thud = 0.0
		return
	_thud += delta
	if _thud >= 0.36:
		_thud = 0.0
		if is_wading():
			AudioSynth.play_splash()
		_host.call("_spawn_splash_ring", beast.position + Vector3.UP * 0.12, 2.6)
		TouchInput.vibrate(6)


func _loiter(delta: float) -> void:
	_calm -= delta
	if _calm > 0.0:
		return
	_calm = randf_range(6.0, 11.0)
	if beast.position.distance_to(HOME) > 7.0 or randf() < 0.5:
		_walk_to(HOME + Vector3(randf_range(-1.3, 1.3), 0.0, randf_range(-1.3, 1.3)))
	elif _anim != null:
		_anim.trigger_emote("eat", 1.8)


func _walk_to(at: Vector3) -> void:
	_way = _nav.find_path(beast.position, _on_ground(at))


static func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, TribalTerrain.get_surface_height(at.x, at.z), at.z)


## Flowers around its neck show whose friend it is.
static func _build_garland() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Garland"
	root.position = Vector3(0.0, 1.95, 1.05)
	root.rotation.x = -0.95
	var petals: Array[Color] = [Color(1.0, 0.52, 0.70), Color(1.0, 0.86, 0.36), Color(0.62, 0.92, 1.0), Color(0.98, 0.98, 0.94)]
	for i: int in range(16):
		var turn: float = TAU * float(i) / 16.0
		var bloom: MeshInstance3D = PartMeshFactory._sphere(0.17, PartMeshFactory.make_solid_material(petals[i % 4], 0.7, 0.0))
		bloom.position = Vector3(cos(turn) * 1.02, 0.0, sin(turn) * 1.02)
		root.add_child(bloom)
	MeshFuse.fuse_model(root, "horn_garland")
	return root
