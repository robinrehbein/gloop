class_name RivalChief
extends Node3D
## The chief of every neighbour village: stirs the kettle, looks after the goods and the workers, comes to
## meet the own tribe in the mood the villages are in, dances to its music and fights when it attacks.
## Only shows what is going on, the rules stay where they are.

const TribalTerrain: Script = preload("res://src/stages/tribal/tribal_terrain.gd")

const PACE: float = 2.9
const HURRY: float = 5.2
const SEES: float = 9.5
## Nobody runs after guests further than this from the own hut.
const YARD: float = 8.5
const GREET_PAUSE: float = 24.0
const PATIENCE: float = 10.0
const ROUND: Array[String] = ["stir", "stack", "stir", "worker"]
const KETTLE_RIM: float = 0.78

var _host: Node3D
var _nav: RefCounted
var _days: Array[Dictionary] = []
var _time: float = 0.0


func setup(host: Node3D, nav: RefCounted) -> void:
	name = "RivalChief"
	_host = host
	_nav = nav
	var rivals: Array = host.get("_rivals")
	for ri: int in range(rivals.size()):
		var r: Dictionary = rivals[ri]
		var chief: Node3D = r["chief"]
		var pos: Vector3 = r["pos"]
		var inward: Vector3 = RivalWork.facing(pos)
		var side: Vector3 = Vector3(-inward.z, 0.0, inward.x)
		var kettle: Vector3 = _ground(pos + inward * 3.1 + side * 0.65)
		var by_kettle: Vector3 = _place_at(kettle, pos)
		var turn: float = atan2(kettle.x - by_kettle.x, kettle.z - by_kettle.z)
		r["chief_home"] = [by_kettle, turn]
		chief.position = by_kettle
		chief.rotation.y = turn
		var ladle: Node3D = Node3D.new()
		ladle.position = kettle + Vector3.UP * KETTLE_RIM
		ladle.add_child(_mesh_node(_ladle()))
		add_child(ladle)
		var staff: Node3D = Node3D.new()
		staff.name = "Staff"
		staff.position = Vector3(0.66, 0.55, 0.24)
		staff.add_child(_mesh_node(_staff(r["color"])))
		var body: Node = chief.get_node_or_null("BodyRoot")
		(body if body != null else chief).add_child(staff)
		_days.append({"does": "stir", "round": 0, "time": 3.0 * float(ri), "way": PackedVector3Array(), "leg": 0, "late": 0.0,
			"kettle": kettle, "spot": by_kettle, "ladle": ladle, "staff": staff, "beat": 0.0, "met": 0.0, "blow": 0.0, "seen_cd": 0.0})


func does(ri: int) -> String:
	return str(_days[ri]["does"])


## Where one stands at the kettle: behind it, so that the face looks into the picture, and not in the hut.
func _place_at(kettle: Vector3, hut: Vector3) -> Vector3:
	var best: Vector3 = kettle
	var least: float = INF
	for k: int in range(16):
		var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * float(k) / 16.0)
		var at: Vector3 = kettle + way * 1.5
		var bad: float = way.z * 2.0 + absf(way.x) * 0.4 + maxf(0.0, 2.9 - _flat(at, hut)) * 8.0
		for one: Dictionary in _nav.get("_obstacles"):
			var gap: float = (one["pos"] as Vector2).distance_to(Vector2(at.x, at.z)) - float(one["radius"]) - 0.35
			if gap < 0.0 and (one["pos"] as Vector2).distance_to(Vector2(kettle.x, kettle.z)) > 0.1:
				bad -= gap * 6.0
		if bad < least:
			least = bad
			best = at
	return _ground(best)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, TribalTerrain.get_surface_height(at.x, at.z), at.z)


func tick(delta: float) -> void:
	_time += delta
	var rivals: Array = _host.get("_rivals")
	for ri: int in range(rivals.size()):
		_live(ri, rivals[ri], delta)


func _live(ri: int, r: Dictionary, delta: float) -> void:
	var day: Dictionary = _days[ri]
	var chief: Node3D = r["chief"]
	if not is_instance_valid(chief):
		return
	day["met"] = maxf(0.0, float(day["met"]) - delta)
	var stirs: bool = false
	if (_host.get("_ride_visit") as RideVisit).has_called(chief):
		# The animal is in the village, that one takes care of everybody.
		_begin(day, "stir")
	elif str(r["status"]) == "conquered":
		(day["staff"] as Node3D).visible = false
		_begin(day, "beaten")
		if _go(day, chief, day["spot"], delta, PACE):
			_look(chief, day["kettle"], delta)
	else:
		stirs = _spend(ri, r, day, chief, delta)
	_stir(day, chief, stirs, delta)


## Returns whether the chief stands at the kettle and stirs.
func _spend(ri: int, r: Dictionary, day: Dictionary, chief: Node3D, delta: float) -> bool:
	var guest: Dictionary = _nearest_guest(ri, r, chief)
	var why: String = str(guest.get("role", ""))
	if why == "raid":
		_begin(day, "fight")
		_fight(r, day, chief, guest["node"], delta)
		return false
	if why == "music":
		_begin(day, "listen")
		_listen(r, day, chief, guest["node"], delta)
		return false
	if not guest.is_empty() and str(day["does"]) != "greet" and float(day["met"]) <= 0.0:
		_begin(day, "greet")
	match str(day["does"]):
		"greet":
			day["time"] = float(day["time"]) + delta
			if guest.is_empty() or float(day["time"]) > 9.0:
				day["met"] = GREET_PAUSE
				_begin(day, "stir")
			else:
				_greet(r, day, chief, guest["node"], delta)
		"fight", "listen", "beaten":
			_begin(day, "stir")
		"stack":
			var store: Vector3 = _work().store(ri)
			if _go(day, chief, _beside(store, chief.position, 1.75), delta, PACE):
				_look(chief, store, delta)
				if _at(day, 0.5, delta):
					_emote(chief, "charm" if _work().stock(ri) > 5 else "eat", 1.5)
				if float(day["time"]) > 3.4:
					_next(day)
		"worker":
			var mate: Dictionary = (r["workers"] as Array)[int(day["round"]) / 4 % 2]
			var node: Node3D = mate["node"]
			if _go(day, chief, _beside(node.position, chief.position, 2.1), delta, PACE, 0.5):
				_look(chief, node.position, delta)
				if _at(day, 0.4, delta):
					_emote(chief, "celebrate", 1.2)
				if float(day["time"]) > 2.8:
					_next(day)
		_:
			if _go(day, chief, day["spot"], delta, PACE):
				_look(chief, day["kettle"], delta)
				var before: float = float(day["time"])
				day["time"] = before + delta
				# Now and then a taste of it, or a song while stirring.
				if floorf(before / 7.0) < floorf(float(day["time"]) / 7.0):
					_emote(chief, "sing" if int(day["round"]) % 3 == 0 else "eat", 1.4)
				if float(day["time"]) > 16.0:
					_next(day)
				return true
	return false


func _work() -> RivalWork:
	return _host.get("_rival_work")


func _begin(day: Dictionary, what: String) -> void:
	if str(day["does"]) == what:
		return
	day["does"] = what
	day["time"] = 0.0
	day["way"] = PackedVector3Array()


func _next(day: Dictionary) -> void:
	day["round"] = int(day["round"]) + 1
	_begin(day, ROUND[int(day["round"]) % ROUND.size()])


## True in the one frame in which `when` seconds have passed.
func _at(day: Dictionary, when: float, delta: float) -> bool:
	var before: float = float(day["time"])
	day["time"] = before + delta
	return before < when and before + delta >= when


## Who of the own tribe matters most here: attackers, then musicians, then whoever is close.
func _nearest_guest(ri: int, r: Dictionary, chief: Node3D) -> Dictionary:
	var best: Dictionary = {}
	var least: float = INF
	for m: Dictionary in _host.get("_members"):
		if not is_instance_valid(m["node"]):
			continue
		var role: String = str(m["role"])
		var here: bool = role in ["raid", "music"] and int(m["target_idx"]) == ri
		var far: float = _flat((m["node"] as Node3D).position, r["pos"])
		if far > SEES or role == "rest":
			continue
		var weight: float = _flat((m["node"] as Node3D).position, chief.position) - (200.0 if here and role == "raid" else (100.0 if here else 0.0))
		if weight < least:
			least = weight
			best = {"node": m["node"], "role": role if here else "near"}
	return best


func _greet(r: Dictionary, day: Dictionary, chief: Node3D, guest: Node3D, delta: float) -> void:
	var to: Vector3 = _beside(guest.position, chief.position, 2.6)
	var there: bool = _flat(to, r["pos"]) > YARD or _go(day, chief, to, delta, PACE, 0.6)
	_look(chief, guest.position, delta)
	if not there:
		return
	_rest(chief)
	day["beat"] = float(day["beat"]) - delta
	if float(day["beat"]) > 0.0:
		return
	day["beat"] = 2.6
	var warm: bool = str(r["status"]) == "allied" or float(r["relation"]) >= RideVisit.FRIENDLY
	var cold: bool = not warm and float(r["relation"]) < 0.0
	_emote(chief, "celebrate" if warm else ("charge" if cold else "charm"), 1.3)
	var words: Array = ["Freunde!", "Willkommen!"] if warm else (["Was wollt ihr?", "Haltet Abstand!"] if cold else ["Hallo!", "Wer seid ihr?"])
	_say(chief, words[int(_time) % words.size()], UITheme.ACCENT_GREEN if warm else (UITheme.ACCENT_RED if cold else Color(1.0, 0.92, 0.55)))
	if _work()._is_near(chief.position, 12.0) and float(day["time"]) < 4.0:
		AudioSynth.play_vocal("happy" if warm else ("angry" if cold else "curious"), 0.86)


## The more the music pleases, the wilder the chief dances.
func _listen(r: Dictionary, day: Dictionary, chief: Node3D, guest: Node3D, delta: float) -> void:
	if not _go(day, chief, _beside(guest.position, chief.position, 3.0), delta, PACE, 0.7):
		return
	_look(chief, guest.position, delta)
	day["beat"] = float(day["beat"]) - delta
	if float(day["beat"]) > 0.0:
		return
	var cheer: float = float(r["cheer"])
	day["beat"] = lerpf(3.2, 1.7, clampf(cheer / 70.0, 0.0, 1.0))
	_emote(chief, "charm" if cheer < 25.0 else ("dance" if cheer < 70.0 else "celebrate"), 1.6)


## The blows that the rules deal out come from here.
func _fight(r: Dictionary, day: Dictionary, chief: Node3D, foe: Node3D, delta: float) -> void:
	var cd: float = float(r.get("strike_cd", 0.0))
	if cd > float(day["seen_cd"]) + 0.2:
		day["blow"] = 0.5
		_emote(chief, "strike", 0.5)
	day["seen_cd"] = cd
	_go(day, chief, _beside(foe.position, chief.position, 1.5), delta, HURRY, 0.35)
	_look(chief, foe.position, delta)


## Leans the ladle to the chief and leads it round; without anybody it rests against the rim.
func _stir(day: Dictionary, chief: Node3D, stirs: bool, delta: float) -> void:
	var ladle: Node3D = day["ladle"]
	var kettle: Vector3 = day["kettle"]
	var way: Vector3 = (day["spot"] as Vector3) - kettle
	var base: float = atan2(way.x, way.z)
	var lean: float = 0.42
	var turn: float = base
	if stirs:
		lean = 0.40 + 0.14 * cos(_time * 2.6)
		turn = base + 0.55 * sin(_time * 2.6)
	ladle.rotation.y = lerp_angle(ladle.rotation.y, turn, minf(1.0, delta * 8.0))
	(ladle.get_child(0) as Node3D).rotation.x = lerpf((ladle.get_child(0) as Node3D).rotation.x, lean, minf(1.0, delta * 8.0))
	day["blow"] = maxf(0.0, float(day["blow"]) - delta)
	var swing: float = sin((1.0 - float(day["blow"]) / 0.5) * PI) if float(day["blow"]) > 0.0 else 0.0
	(day["staff"] as Node3D).rotation.x = 1.35 * swing


## A place `room` away from `goal`, on the side one comes from, never in the water.
func _beside(goal: Vector3, from: Vector3, room: float) -> Vector3:
	var way: Vector3 = Vector3(from.x - goal.x, 0.0, from.z - goal.z)
	way = way.normalized() if way.length() > 0.05 else Vector3.BACK
	for more: float in [0.0, 0.6, -0.6, 1.2, -1.2, 2.0, -2.0]:
		var at: Vector3 = goal + way.rotated(Vector3.UP, more) * room
		if not TribalTerrain.is_water(at.x, at.z):
			return _ground(at)
	return from


## Walks towards `to`, along paths when it is far. True once it is there.
func _go(day: Dictionary, chief: Node3D, to: Vector3, delta: float, pace: float, near: float = 0.25) -> bool:
	var left: float = _flat(chief.position, to)
	if left <= near:
		day["way"] = PackedVector3Array()
		day["late"] = 0.0
		_rest(chief)
		return true
	var way: PackedVector3Array = day["way"]
	day["late"] = float(day["late"]) + delta
	if way.is_empty() or _flat(way[way.size() - 1], to) > 1.2 or float(day["late"]) > PATIENCE:
		way = _nav.find_path(chief.position, to) if left > 2.5 else PackedVector3Array()
		if way.is_empty():
			way = PackedVector3Array([to])
		way[way.size() - 1] = to
		day["way"] = way
		day["leg"] = 0
		day["late"] = 0.0
	var leg: int = mini(int(day["leg"]), way.size() - 1)
	var last: bool = leg == way.size() - 1
	var goal: Vector3 = to if last else way[leg]
	if not last and _flat(chief.position, goal) < 0.9:
		day["leg"] = leg + 1
		return false
	var dir: Vector3 = Vector3(goal.x - chief.position.x, 0.0, goal.z - chief.position.z)
	var far: float = dir.length()
	if far < 0.001:
		return false
	dir /= far
	if not last or far > 1.6:
		var round_it: Vector3 = _nav.steer_around_obstacles(chief.position, dir, 0.5)
		round_it.y = 0.0
		if round_it.length_squared() > 0.0001:
			dir = round_it.normalized()
	chief.position = _ground(chief.position + dir * minf(pace * delta, far))
	chief.rotation.y = lerp_angle(chief.rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 7.0))
	RivalWork._walk(chief, pace)
	return false


static func _rest(chief: Node3D) -> void:
	RivalWork._walk(chief, 0.0)


static func _look(chief: Node3D, at: Vector3, delta: float) -> void:
	chief.rotation.y = lerp_angle(chief.rotation.y, atan2(at.x - chief.position.x, at.z - chief.position.z), minf(1.0, delta * 6.0))


static func _emote(chief: Node3D, what: String, secs: float) -> void:
	RivalWork._emote(chief, what, secs)


func _say(chief: Node3D, words: String, color: Color) -> void:
	if _work()._is_near(chief.position, 14.0):
		_host.call("_spawn_world_text", chief.position + Vector3.UP * 2.6, words, color, 19)


static func _mesh_node(mesh: Mesh) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = TribeWork._paint(Color.WHITE)
	return node


## Lies along y with the spoon at the origin.
static func _ladle() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	RivalWork._blob(st, Transform3D(Basis.from_scale(Vector3(0.055, 0.78, 0.055)), Vector3(0.0, 0.70, 0.0)), Color(0.86, 0.64, 0.36), Color(0.62, 0.42, 0.22))
	RivalWork._blob(st, Transform3D(Basis.from_scale(Vector3(0.10, 0.10, 0.10)), Vector3(0.0, 1.46, 0.0)), Color(0.90, 0.70, 0.42), Color(0.66, 0.46, 0.24))
	return st.commit()


## The sign of a chief: a tall staff with a disc in the colour of the village and three feathers.
static func _staff(color: Color) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood: Color = Color(0.52, 0.33, 0.17)
	RivalWork._blob(st, Transform3D(Basis.from_scale(Vector3(0.06, 1.35, 0.06)), Vector3(0.0, 0.75, 0.0)), wood.lightened(0.2), wood.darkened(0.2))
	RivalWork._blob(st, Transform3D(Basis.from_scale(Vector3(0.27, 0.27, 0.07)), Vector3(0.0, 1.98, 0.0)), color.lightened(0.15), color.darkened(0.2))
	RivalWork._blob(st, Transform3D(Basis.from_scale(Vector3(0.13, 0.13, 0.10)), Vector3(0.0, 1.98, 0.02)), Color(1.0, 0.90, 0.62), Color(0.92, 0.70, 0.34))
	for k: int in range(3):
		var turn: Basis = Basis(Vector3.BACK, 0.62 - 0.62 * float(k))
		RivalWork._blob(st, Transform3D(turn * Basis.from_scale(Vector3(0.10, 0.36, 0.03)), Vector3(0.0, 1.98, 0.0) + turn * Vector3(0.0, 0.52, 0.0)), [color, Color(0.98, 0.95, 0.88), color][k].lightened(0.2), Color(0.98, 0.95, 0.88) if k != 1 else color)
	return st.commit()
