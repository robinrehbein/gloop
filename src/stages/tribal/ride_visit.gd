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
const _EMOTES: Array[String] = ["celebrate", "dance", "charm"]
const _CHEERS: Array[String] = ["Ooh!", "Oh!", "Juhu!", "Aah!"]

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
var _crowd: Array[Node3D] = []
var _spots: Array[Vector3] = []
var _ways: Array[PackedVector3Array] = []
var _spots_at: Vector3 = Vector3.INF
var _spots_yaw: float = 0.0
var _spots_vp: Vector2 = Vector2.ZERO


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
			elif _friend.pace() < 3.0 and _flat(at, child.position) < 6.5 and ((_there >= 3 and _time > 3.0) or _time > 5.5):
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
	_crowd.assign([r["chief"] as Node3D, (r["workers"] as Array)[0]["node"] as Node3D, (r["workers"] as Array)[1]["node"] as Node3D, child])
	_spots.clear()
	AudioSynth.play_vocal("curious", 1.3)
	_host.call("_set_status", "%s staunen: Ein Grummhorn, und jemand reitet darauf!" % r["name"])


static func _door(r: Dictionary) -> Vector3:
	var pos: Vector3 = r["pos"]
	return pos + RivalWork.facing(pos) * 2.6


static func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, TribalTerrain.get_surface_height(at.x, at.z), at.z)


## Everybody comes close, to places visible past hut and animal, and cheers.
func _gather(delta: float) -> void:
	var beast: Vector3 = _friend.beast.position
	if _friend.pace() < 3.0:
		var cam_yaw: float = float(_host.get("_cam_yaw"))
		var vp: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280.0, 720.0)
		vp = LayoutManager.viewport_size if LayoutManager.viewport_size.x > 1.0 and (LayoutManager.viewport_size.y > LayoutManager.viewport_size.x) != (vp.y > vp.x) else vp
		if _spots.size() != _crowd.size() or _flat(beast, _spots_at) > 1.5 or absf(angle_difference(cam_yaw, _spots_yaw)) > 0.7 or vp != _spots_vp:
			_choose_spots(_rival(), cam_yaw, vp)
	_cheer -= delta
	_there = 0
	var who: int = randi() % _crowd.size() if _cheer <= 0.0 and not _crowd.is_empty() else -1
	if _cheer <= 0.0:
		_cheer = 0.45
	for i: int in range(_crowd.size()):
		if not is_instance_valid(_crowd[i]) or i >= _spots.size() or not _spots[i].is_finite():
			continue
		var node: Node3D = _crowd[i]
		var there: bool = _walk(node, _spots[i], delta, 0.35) if _ways[i].is_empty() else false
		if not _ways[i].is_empty() and _walk(node, _ways[i][0], delta, 0.7):
			_ways[i].remove_at(0)
		if there:
			_there += 1
			_look_at(node, beast, delta)
			if i == who:
				_emote(node, _EMOTES[randi() % _EMOTES.size()], 1.0)
				_host.call("_spawn_world_text", node.position + Vector3.UP * 2.0, _CHEERS[randi() % _CHEERS.size()], Color(1.0, 0.92, 0.55), 18)


static func _bounds(node: Node, inv: Transform3D) -> AABB:
	var box: AABB = (inv * (node as Node3D).global_transform) * (node as MeshInstance3D).mesh.get_aabb() if node is MeshInstance3D and (node as MeshInstance3D).mesh != null else AABB()
	for ch: Node in node.get_children():
		var cb: AABB = _bounds(ch, inv)
		box = box if cb.size == Vector3.ZERO else (cb if box.size == Vector3.ZERO else box.merge(cb))
	return box


static func _hits_cylinder(a: Vector3, b: Vector3, base: Vector3, r: float, h: float) -> bool:
	var v: Vector2 = Vector2(b.x - a.x, b.z - a.z)
	var f: Vector2 = Vector2(base.x - a.x, base.z - a.z)
	var t: float = clampf(f.dot(v) / maxf(v.length_squared(), 0.00001), 0.0, 1.0)
	var d_sq: float = (f - v * t).length_squared()
	if d_sq > r * r:
		return false
	var dt: float = sqrt(r * r - d_sq) / maxf(v.length(), 0.0001)
	var y0: float = lerpf(a.y, b.y, clampf(t - dt, 0.0, 1.0))
	var y1: float = lerpf(a.y, b.y, clampf(t + dt, 0.0, 1.0))
	return maxf(y0, y1) >= base.y and minf(y0, y1) <= base.y + h


func _dry_way(from: Vector3, to: Vector3, hut_pos: Vector3, hut_r: float) -> PackedVector3Array:
	var dry: Callable = func(a: Vector3, w: PackedVector3Array, b: Vector3) -> bool:
		if w.is_empty() or _flat(w[w.size() - 1], b) > 1.35:
			return false
		for i: int in range(w.size()):
			var p: Vector3 = a if i == 0 else w[i - 1]
			if TribalTerrain.is_water((p.x + w[i].x) * 0.5, (p.z + w[i].z) * 0.5) or TribalTerrain.is_water(w[i].x, w[i].z):
				return false
		return true
	var start: Vector3 = from
	for k: int in range(8):
		if not bool(_nav.call("_is_blocked", int(_nav.call("_world_to_grid_coord", start.x)), int(_nav.call("_world_to_grid_coord", start.z)))):
			break
		var p: Vector3 = _ground(from + Vector3.BACK.rotated(Vector3.UP, float(k) * TAU / 8.0) * 2.2)
		if not TribalTerrain.is_water(p.x, p.z) and not bool(_nav.call("_is_blocked", int(_nav.call("_world_to_grid_coord", p.x)), int(_nav.call("_world_to_grid_coord", p.z)))):
			start = p
	var way: PackedVector3Array = _nav.find_path(start, to)
	if bool(dry.call(start, way, to)):
		return way
	var perp: Vector3 = Vector3(-(to.z - start.z), 0.0, to.x - start.x).normalized() if _flat(start, to) > 0.1 else Vector3.RIGHT
	for side: float in [1.0, -1.0]:
		var via: Vector3 = _ground(hut_pos + perp * (hut_r + 1.6) * side)
		var a: PackedVector3Array = _nav.find_path(start, via) if not TribalTerrain.is_water(via.x, via.z) else PackedVector3Array()
		var b: PackedVector3Array = _nav.find_path(via, to) if bool(dry.call(start, a, via)) else PackedVector3Array()
		if bool(dry.call(via, b, to)):
			a.append_array(b)
			return a
	return PackedVector3Array()


func _choose_spots(r: Dictionary, cam_yaw: float, vp: Vector2) -> void:
	var cam: Camera3D = _host.get("_cam") as Camera3D
	if cam == null:
		return
	_spots_at = _friend.beast.position
	_spots_yaw = cam_yaw
	_spots_vp = vp
	var hut_pos: Vector3 = r["pos"] as Vector3
	var hut_box: AABB = _bounds(r["hut"] as Node3D, (r["hut"] as Node3D).global_transform.affine_inverse())
	var hut_r: float = maxf(hut_box.size.x, hut_box.size.z) * 0.5 + 0.15
	var beast_inv: Transform3D = _friend.beast.global_transform.affine_inverse()
	var beast_box: AABB = _bounds(_friend.beast, beast_inv).grow(0.18)
	beast_box.size.y += 0.45
	var hearth: Vector3 = r.get("hearth_pos", _ground(hut_pos + RivalWork.facing(hut_pos) * 3.1)) as Vector3
	var out: Vector3 = Vector3.BACK.rotated(Vector3.UP, cam_yaw)
	var cam_inv: Transform3D = cam.global_transform.affine_inverse()
	var hy: float = tan(deg_to_rad(cam.fov * 0.5)) * 0.84
	var hx: float = hy * (0.90 / 0.84) * maxf(vp.x / maxf(vp.y, 1.0), 0.2)
	var is_ok: Callable = func(at: Vector3, skip: int, gap: float) -> bool:
		var lb: Vector3 = beast_inv * Vector3(at.x, _spots_at.y, at.z)
		if Vector2(at.x, at.z).length() > TribalTerrain.ISLAND_RADIUS - 2.5 or TribalTerrain.is_water(at.x, at.z) or _flat(at, hearth) < 1.65 or _flat(at, hut_pos) < hut_r + 0.45 or _nav.call("_is_inside_any_obstacle", Vector2(at.x, at.z)) or (absf(lb.x) < 1.85 and lb.z > -2.45 and lb.z < 3.10):
			return false
		for j: int in range(_spots.size()):
			if j != skip and _spots[j].is_finite() and _flat(at, _spots[j]) < gap:
				return false
		for h: float in [0.40, 0.85, 1.35]:
			var pt: Vector3 = at + Vector3.UP * h
			var lc: Vector3 = cam_inv * pt
			if lc.z >= -0.25 or absf(lc.x) > -lc.z * hx or absf(lc.y) > -lc.z * hy or _hits_cylinder(cam.global_position, pt, hut_pos, hut_r, hut_box.size.y + 0.10) or beast_box.intersects_segment(beast_inv * cam.global_position, beast_inv * pt):
				return false
		return true
	var old_n: int = _spots.size()
	_spots.resize(_crowd.size())
	_ways.resize(_crowd.size())
	for i: int in range(_crowd.size()):
		_ways[i] = PackedVector3Array()
		if not (i < old_n and _spots[i].is_finite() and is_instance_valid(_crowd[i]) and _flat(_crowd[i].position, _spots[i]) < 0.8 and bool(is_ok.call(_spots[i], i, 1.45))):
			_spots[i] = Vector3.INF
	for i: int in range(_crowd.size()):
		for gap: float in [1.85, 1.45]:
			for rad: float in [3.3, 4.5, 6.0]:
				for k: int in range(24):
					if _spots[i].is_finite() or not is_instance_valid(_crowd[i]):
						break
					var at: Vector3 = _ground(_spots_at + out.rotated(Vector3.UP, float((k + 1) / 2) * (TAU / 24.0) * (1.0 if k % 2 == 1 else -1.0)) * rad)
					var way: PackedVector3Array = _dry_way(_crowd[i].position, at, hut_pos, hut_r) if bool(is_ok.call(at, i, gap)) else PackedVector3Array()
					if not way.is_empty():
						_spots[i] = at
						_ways[i] = way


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
	dir = dir.normalized() if dir.length_squared() > 0.0001 else way.normalized()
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
	if TribalTerrain.is_water(child.position.x, child.position.z):
		child.position = _ground(_door(r))
	_crowd.assign([r["chief"] as Node3D, (r["workers"] as Array)[0]["node"] as Node3D, (r["workers"] as Array)[1]["node"] as Node3D, child])
	_spots.clear()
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
	_crowd.clear()
	_spots.clear()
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
