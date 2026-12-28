class_name RideVisit
extends Node3D
## Riding the Grummhorn into a neighbour village: everybody comes running to marvel at it, and a child wants
## to climb up. Gallop with it until all three hearts are full, bring it home, and the village is a friend.

const TribalTerrain: Script = preload("res://src/stages/tribal/tribal_terrain.gd")
const MeshFuse: Script = preload("res://src/visual/mesh_fuse.gd")

enum Step { ALONE, MARVEL, ABOARD, THANKS }

const NEAR: float = 9.5
const FAR: float = 14.0
const PACE: float = 4.6
## Seconds of gallop that fill one heart.
const HEART: float = 3.0
const HEARTS: int = 3
const FRIENDLY: float = 30.0
const SEAT: Vector3 = Vector3(0.0, 2.75, 1.75)

var step: Step = Step.ALONE
var village: int = -1
var joy: float = 0.0
var child: Node3D = null

var _host: Node3D
var _nav: RefCounted
var _friend: HornFriend
var _time: float = 0.0
var _leap: float = 0.0
var _leap_from: Vector3 = Vector3.ZERO
var _sulk: float = 0.0 # Until the next child may ask.
var _cheer: float = 0.0
var _there: int = 0 # How many already stand around the animal.
var _marks: Array[Sprite3D] = []
## Children on their way back into their hut: {node, home}.
var _homing: Array[Dictionary] = []


func setup(host: Node3D, nav: RefCounted, friend: HornFriend) -> void:
	name = "RideVisit"
	_host = host
	_nav = nav
	_friend = friend
	for i: int in range(HEARTS):
		var mark: Sprite3D = Sprite3D.new()
		mark.texture = AssetLib.icon("heart", 96)
		mark.pixel_size = 0.0075
		mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		mark.no_depth_test = true
		mark.shaded = false
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.visible = false
		add_child(mark)
		_marks.append(mark)


func _rival() -> Dictionary:
	return (_host.get("_rivals") as Array)[village]


## The goal line while somebody rides, empty if there is nothing special to do.
func words() -> String:
	match step:
		Step.MARVEL:
			return "Bleib kurz stehen: Ein Kind der %s möchte mitreiten." % _rival()["name"]
		Step.ABOARD:
			if joy < HEARTS:
				return "Galoppiere mit dem Kind herum, bis alle drei Herzen voll sind."
			return "Bring das glückliche Kind nach Hause zu %s." % _rival()["name"]
	if _friend.is_ridden():
		return "Reite in ein Nachbardorf! So ein Tier haben sie dort noch nie von Nahem gesehen."
	return ""


## Is this one marvelling at the animal, or on the way back from it?
func has_called(chief: Node3D) -> bool:
	if step in [Step.MARVEL, Step.THANKS] and _rival()["chief"] == chief:
		return true
	return _homing.any(func(one: Dictionary) -> bool: return is_same(one["node"], chief))


func tick(delta: float) -> void:
	_time += delta
	_sulk = maxf(0.0, _sulk - delta)
	_send_children_home(delta)
	if not _friend.is_ridden():
		if step != Step.ALONE:
			_end()
		return
	var at: Vector3 = _friend.beast.position
	match step:
		Step.ALONE:
			var ri: int = _village_near(at, NEAR)
			if ri >= 0 and _sulk <= 0.0:
				_begin(ri)
		Step.MARVEL:
			_gather(delta)
			if _flat(at, _rival()["pos"]) > FAR:
				_end()
			elif _friend.pace() < 3.0 and _flat(at, child.position) < 5.0 and ((_there >= 3 and _time > 3.0) or _time > 5.5):
				_climb_up()
		Step.ABOARD:
			_ride(delta)
		Step.THANKS:
			_gather(delta)
			if _flat(at, _rival()["pos"]) > FAR or _time > 7.0:
				_end()
	_show_hearts()


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _village_near(at: Vector3, room: float) -> int:
	var best: int = -1
	var all: Array = _host.get("_rivals")
	for i: int in range(all.size()):
		var far: float = _flat(at, all[i]["pos"])
		# Nobody marvels in a village that is being raided, or has been.
		if far < room and str(all[i]["status"]) != "conquered" and not _is_busy(i):
			room = far
			best = i
	return best


func _is_busy(ri: int) -> bool:
	return (_host.get("_members") as Array).any(func(m: Dictionary) -> bool: return str(m["role"]) in ["raid", "music"] and int(m["target_idx"]) == ri)


func _begin(ri: int) -> void:
	village = ri
	step = Step.MARVEL
	_time = 0.0
	joy = 0.0
	var r: Dictionary = _rival()
	for w: Dictionary in r["workers"]:
		w["marvels"] = true
	if not r.has("chief_home"):
		r["chief_home"] = [(r["chief"] as Node3D).position, (r["chief"] as Node3D).rotation.y]
	child = PartMeshFactory.build_creature_actor(r["dna"])
	MeshFuse.fuse_creature(child)
	child.scale = Vector3.ONE * 0.52
	add_child(child)
	child.position = _ground(_door(r))
	AudioSynth.play_vocal("curious", 1.3)
	_host.call("_set_status", "%s staunen: Ein Grummhorn, und jemand reitet darauf!" % r["name"])


static func _door(r: Dictionary) -> Vector3:
	var pos: Vector3 = r["pos"]
	return pos + RivalWork.facing(pos) * 2.6


static func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, TribalTerrain.get_surface_height(at.x, at.z), at.z)


## Everybody comes close, in a half circle on the side one looks from, and cheers.
func _gather(delta: float) -> void:
	var r: Dictionary = _rival()
	var beast: Vector3 = _friend.beast.position
	var out: Vector3 = Vector3.BACK.rotated(Vector3.UP, float(_host.get("_cam_yaw")))
	var crowd: Array[Node3D] = [r["chief"] as Node3D]
	for w: Dictionary in r["workers"]:
		crowd.append(w["node"] as Node3D)
	if child != null:
		crowd.append(child)
	_cheer -= delta
	_there = 0
	var who: int = randi() % crowd.size() if _cheer <= 0.0 else -1
	if _cheer <= 0.0:
		_cheer = 0.45
	for i: int in range(crowd.size()):
		if not is_instance_valid(crowd[i]):
			continue
		var to: Vector3 = Vector3.INF
		# Whoever would stand in the water moves up along the circle.
		for more: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.7, -1.7]:
			var at: Vector3 = beast + out.rotated(Vector3.UP, float([1.25, -1.35, -0.62, 0.45][i]) + more) * (3.7 if crowd[i] != child else 3.1)
			if not TribalTerrain.is_water(at.x, at.z):
				to = at
				break
		if not to.is_finite():
			to = crowd[i].position
		var there: bool = _walk(crowd[i], to, delta, 0.5)
		if there:
			_there += 1
			_look_at(crowd[i], beast, delta)
			if i == who:
				_emote(crowd[i], ["celebrate", "dance", "charm"][randi() % 3], 1.0)
				_host.call("_spawn_world_text", crowd[i].position + Vector3.UP * 2.0, ["Ooh!", "Oh!", "Juhu!", "Aah!"][randi() % 4], Color(1.0, 0.92, 0.55), 18)


## Walks a step towards `to`. True once it is there.
func _walk(node: Node3D, to: Vector3, delta: float, near: float) -> bool:
	var way: Vector3 = Vector3(to.x - node.position.x, 0.0, to.z - node.position.z)
	var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if way.length() <= near:
		if anim != null:
			anim.move_speed = 0.0
		return true
	var dir: Vector3 = _nav.steer_around_obstacles(node.position, way.normalized(), 0.5)
	dir.y = 0.0
	dir = dir.normalized()
	var next: Vector3 = node.position + dir * minf(PACE * delta, way.length())
	if TribalTerrain.is_water(next.x, next.z):
		next = node.position
	node.position = _ground(next)
	node.rotation.y = lerp_angle(node.rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 8.0))
	if anim != null:
		anim.move_speed = PACE
	return false


func _look_at(node: Node3D, at: Vector3, delta: float) -> void:
	node.rotation.y = lerp_angle(node.rotation.y, atan2(at.x - node.position.x, at.z - node.position.z), minf(1.0, delta * 6.0))


func _emote(node: Node3D, what: String, seconds: float) -> void:
	var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.trigger_emote(what, seconds)


func _climb_up() -> void:
	step = Step.ABOARD
	_leap = 0.0
	_leap_from = child.position
	_dismiss()
	AudioSynth.play_vocal("happy", 1.5)
	_host.call("_set_status", "Ein Kind der %s ist aufgestiegen. Es will galoppieren!" % _rival()["name"])


func _ride(delta: float) -> void:
	var beast: Node3D = _friend.beast
	_leap = minf(1.0, _leap + delta * 1.7)
	var fast: float = clampf(_friend.pace() / HornFriend.RIDE_PACE, 0.0, 1.0)
	var bounce: float = absf(sin(_time * 9.0 + 0.7)) * 0.20 * fast
	child.position = _leap_from.lerp(beast.to_global(SEAT + Vector3.UP * bounce), _leap) + Vector3.UP * sin(_leap * PI) * 1.8
	child.rotation = Vector3(beast.rotation.x - 0.12, lerp_angle(child.rotation.y, beast.rotation.y, minf(1.0, delta * 12.0)), 0.0)
	var anim: ProceduralAnimator = child.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.move_speed = 0.0
	if _leap < 1.0:
		return
	if joy < HEARTS:
		var before: int = int(joy)
		if fast > 0.6:
			joy = minf(HEARTS, joy + delta / HEART)
		if int(joy) > before:
			AudioSynth.play_vocal("happy", 1.35 + 0.15 * float(before))
			_emote(child, "celebrate", 0.9)
			_host.call("_spawn_world_text", child.position + Vector3.UP * 1.6, ["Hui!", "Schneller!", "Juhuuu!"][before], Color(1.0, 0.62, 0.72), 22)
			if joy >= HEARTS:
				_host.call("_set_status", "Das Kind strahlt. Bring es zurück zu %s!" % _rival()["name"])
	elif _flat(beast.position, _rival()["pos"]) < NEAR - 1.0:
		_bring_home()


func _bring_home() -> void:
	var r: Dictionary = _rival()
	step = Step.THANKS
	_time = 0.0
	for w: Dictionary in r["workers"]:
		w["marvels"] = true
	child.position = _ground(_friend.beast.position + _friend.beast.basis.x * 1.9)
	child.rotation = Vector3(0.0, child.rotation.y, 0.0)
	_emote(child, "dance", 1.6)
	var first: bool = str(r["status"]) == "neutral" and float(r["relation"]) < FRIENDLY
	if first:
		r["relation"] = FRIENDLY
		SharedWorldManager.report_encounter(str(r.get("player_id", "")), "visited")
	AudioSynth.play_dna()
	_host.call("_spawn_tone_wave", child.position + Vector3.UP * 0.4, Color(1.0, 0.55, 0.68), 4.5)
	_host.call("_spawn_world_text", child.position + Vector3.UP * 2.2, "Freundschaft!" if first else "Danke!", UITheme.ACCENT_GREEN, 24)
	_host.call("_set_status", ("%s sind jetzt freundlich und überfallen euch nicht mehr." if first else "%s winken euch zu. Kommt bald wieder!") % r["name"])


## The grown-ups go back to work.
func _dismiss() -> void:
	var r: Dictionary = _rival()
	for w: Dictionary in r["workers"]:
		w.erase("marvels")
	var chief: Node3D = r["chief"] as Node3D
	if is_instance_valid(chief):
		_homing.append({"node": chief, "home": r["chief_home"][0], "turn": r["chief_home"][1]})


func _end() -> void:
	if step != Step.ABOARD:
		_dismiss()
	if child != null:
		child.position = _ground(child.position)
		child.rotation = Vector3(0.0, child.rotation.y, 0.0)
		_homing.append({"node": child, "home": _door(_rival()), "way": _nav.find_path(child.position, _door(_rival()))})
		child = null
	step = Step.ALONE
	_sulk = 6.0
	_show_hearts()


func _send_children_home(delta: float) -> void:
	for one: Dictionary in _homing.duplicate():
		var node: Node3D = one["node"]
		if not is_instance_valid(node):
			_homing.erase(one)
			continue
		var chief: bool = one.has("turn")
		# Called out again before it was back.
		if chief and step in [Step.MARVEL, Step.THANKS] and node == _rival()["chief"]:
			_homing.erase(one)
			continue
		var way: PackedVector3Array = one.get("way", PackedVector3Array())
		if not way.is_empty():
			if _walk(node, way[0], delta, 0.7):
				way.remove_at(0)
				one["way"] = way
			continue
		one["late"] = float(one.get("late", 0.0)) + delta
		if _walk(node, one["home"], delta, 0.4) or float(one["late"]) > 12.0:
			_homing.erase(one)
			if chief:
				node.position = one["home"]
				node.rotation.y = one["turn"]
			else:
				node.queue_free()


func _show_hearts() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	for i: int in range(HEARTS):
		var mark: Sprite3D = _marks[i]
		mark.visible = step == Step.ABOARD and _leap >= 1.0
		if not mark.visible or cam == null:
			continue
		var full: float = clampf(joy - float(i), 0.0, 1.0)
		mark.position = _friend.beast.position + Vector3.UP * 5.4 + cam.global_basis.x * (float(i) - 1.0) * 0.72
		mark.modulate = Color(0.10, 0.16, 0.20, 0.75).lerp(Color.WHITE, full)
		mark.scale = Vector3.ONE * (0.82 + 0.18 * full + (0.10 * sin(_time * 7.0 + float(i)) if joy >= HEARTS else 0.0))
