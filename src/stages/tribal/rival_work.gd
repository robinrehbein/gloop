class_name RivalWork
extends Node3D
## What the neighbours live on. Every village has its own trade close by: it picks fruit, spears fish, digs
## up roots or breaks stone, carries it home and stacks it. When the stack is full, the village celebrates
## and begins anew. Nothing here is counted anywhere, it only shows that these villages are alive.

const TribalTerrain: Script = preload("res://src/stages/tribal/tribal_terrain.gd")
const TribalProps: Script = preload("res://src/stages/tribal/tribal_props.gd")

const TRADES: Array[String] = ["fruit", "fish", "root", "stone", "fish"]
const PACE: float = 3.2
const STROKE: float = 1.5
const STROKES: int = 2
const FULL: int = 10
const LEFT_OVER: int = 3
const RIPEN: float = 26.0
const ROWS: int = 3
const PER_ROW: int = 5
## Longer than any way takes: whoever gets caught somewhere looks for another way.
const PATIENCE: float = 9.0
const SHADOWS: int = 4
const FRUIT_REGROW: float = 5.0

static var _meshes: Dictionary = {}

var _host: Node3D
var _nav: RefCounted
var _yards: Array[Dictionary] = []
## The trees are shaken the way the own tribe does it.
var _grove: TribeWork
var _trees: Array[Dictionary] = []
var _flying: Array[Dictionary] = []
var _time: float = 0.0


func setup(host: Node3D, nav: RefCounted) -> void:
	_host = host
	_nav = nav
	name = "RivalWork"
	var rivals: Array = host.get("_rivals")
	for i: int in range(rivals.size()):
		_yards.append(_build_yard(rivals[i], TRADES[i % TRADES.size()]))
		await StageBreath.pause()
	_grove = TribeWork.new()
	_grove.setup(self, _trees)
	for i: int in range(rivals.size()):
		var workers: Array = rivals[i]["workers"]
		for n: int in range(workers.size()):
			var w: Dictionary = workers[n]
			w["state"] = "out"
			w["way"] = PackedVector3Array()
			w["timer"] = -1.4 * float(n)
			w["stroke"] = 0
			_give_tool(w, str(_yards[i]["trade"]))


func trade(ri: int) -> String:
	return str(_yards[ri]["trade"])


func stock(ri: int) -> int:
	return int(_yards[ri]["stock"])


## The nearest place to `pos` where a hut does not stand with one side in the water.
static func dry_place(pos: Vector3) -> Vector3:
	for ring: int in range(9):
		for k: int in range(1 if ring == 0 else 16):
			var at: Vector3 = pos + Vector3.BACK.rotated(Vector3.UP, TAU * float(k) / 16.0) * 0.5 * float(ring)
			var dry: bool = true
			for q: int in range(12):
				var edge: Vector3 = at + Vector3.BACK.rotated(Vector3.UP, TAU * float(q) / 12.0) * 2.3
				dry = dry and not TribalTerrain.is_water(edge.x, edge.z)
			if dry:
				return at
	return pos


## Which way the door of a village looks: to the middle of the island, or as close to that as fire, banner
## and stores all stand on dry ground.
static func facing(pos: Vector3) -> Vector3:
	var inward: Vector3 = Vector3(-pos.x, 0.0, -pos.z)
	inward = inward.normalized() if inward.length() > 0.001 else Vector3.FORWARD
	for k: int in range(13):
		var turned: Vector3 = inward.rotated(Vector3.UP, (float((k + 1) / 2) * PI / 6.0) * (1.0 if k % 2 == 1 else -1.0))
		var side: Vector3 = Vector3(-turned.z, 0.0, turned.x)
		var dry: bool = true
		for spot: Vector2 in [Vector2(3.1, 0.65), Vector2(4.6, 0.65), Vector2(1.8, -2.4), Vector2(4.4, -0.7), Vector2(0.0, 3.1), Vector2(2.5, 3.3)]:
			var at: Vector3 = pos + turned * spot.x + side * spot.y
			dry = dry and not TribalTerrain.is_water(at.x, at.z)
		if dry:
			return turned
	return inward


## Where the goods are stacked.
func store(ri: int) -> Vector3:
	return _yards[ri]["store"]


func _build_yard(r: Dictionary, trade_name: String) -> Dictionary:
	var pos: Vector3 = r["pos"]
	var yard: Dictionary = {"trade": trade_name, "home": pos, "stock": LEFT_OVER, "pop": 0.0, "place": -1}
	var inward: Vector3 = facing(pos)
	var side: Vector3 = Vector3(-inward.z, 0.0, inward.x)
	# In front of the food pile that every village has.
	var mat_at: Vector3 = _ground(pos + side * 3.3 + inward * 2.5)
	yard["store"] = mat_at
	var rug: MeshInstance3D = MeshInstance3D.new()
	rug.mesh = _rug()
	rug.material_override = TribeWork._paint(Color.WHITE)
	rug.position = mat_at
	add_child(rug)
	var stack: MultiMesh = _many(_goods(trade_name), FULL, rug)
	yard["stack"] = stack
	if trade_name == "fish":
		var shore: Array[Vector3] = _find_shore(pos)
		if shore.is_empty():
			trade_name = "root"
			yard["trade"] = trade_name
			stack.mesh = _goods(trade_name)
		else:
			yard["at"] = shore[0]
			yard["out"] = shore[1]
			yard["shadows"] = TribeWork._swarm(TribeWork._shadow(), self, false)
	if trade_name != "fish":
		var at: Vector3 = _find_land(pos, 3.4 if trade_name == "root" else 2.6, trade_name == "fruit")
		yard["at"] = at
		match trade_name:
			"fruit":
				var rng: RandomNumberGenerator = RandomNumberGenerator.new()
				rng.seed = 77
				var tree: Node3D = TribalTerrain.build_fruit_tree(self, at, true, rng)
				yard["place"] = _trees.size()
				_trees.append({"node": tree, "pos": tree.position, "kind": "berry", "loads": TribalRules.GROVE_LOADS, "regrow": 0.0})
				_nav.add_obstacle(tree.position, 1.05)
			"stone":
				var rock: MeshInstance3D = FloraKit.make_rock(1, 1.5)
				rock.position = at - Vector3(0.0, 0.25, 0.0)
				add_child(rock)
				yard["rock"] = rock
				_nav.add_obstacle(at, 1.2)
			"root":
				_plant_field(yard, at)
	_show_stack(yard)
	return yard


func _plant_field(yard: Dictionary, at: Vector3) -> void:
	var soil: MeshInstance3D = MeshInstance3D.new()
	soil.mesh = _soil(at)
	soil.material_override = TribeWork._paint(Color.WHITE)
	(soil.material_override as StandardMaterial3D).roughness = 0.95
	add_child(soil)
	yard["plants"] = _many(_plant(), ROWS * PER_ROW, self)
	var ripe: Array[float] = []
	var spots: Array[Vector3] = []
	for k: int in range(ROWS * PER_ROW):
		# Not all of one age, so the field looks tended.
		ripe.append(0.45 + 0.55 * fposmod(float(k) * 0.618, 1.0))
		var p: Vector3 = _ground(at + _bed(k))
		spots.append(p + Vector3.UP * 0.14)
	yard["ripe"] = ripe
	yard["beds"] = spots


static func _bed(k: int) -> Vector3:
	return Vector3((float(k % PER_ROW) - float(PER_ROW - 1) * 0.5) * 0.86, 0.0, (float(k / PER_ROW) - 1.0) * 1.15)


static func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, TribalTerrain.get_surface_height(at.x, at.z), at.z)


## Free ground near the village, rather on the side one looks from. High things go beside the hut.
func _find_land(pos: Vector3, room: float, beside: bool = false) -> Vector3:
	var best: Vector3 = pos + Vector3(0.0, 0.0, 7.0)
	var least: float = INF
	for ring: float in [6.5, 7.5, 8.5, 10.0]:
		for k: int in range(24):
			var way: Vector3 = Vector3.BACK.rotated(Vector3.UP, TAU * float(k) / 24.0)
			var at: Vector3 = pos + way * ring
			var bad: float = ring * 0.35 - (absf(way.x) * 6.0 - absf(way.z - 0.2) if beside else way.z * 1.2)
			if Vector2(at.x, at.z).length() > TribalTerrain.ISLAND_RADIUS - 8.0:
				continue
			for q: int in range(8):
				var edge: Vector3 = at + Vector3.BACK.rotated(Vector3.UP, TAU * float(q) / 8.0) * room
				if TribalTerrain.is_water(edge.x, edge.z):
					bad += 20.0
				bad += absf(TribalTerrain.get_surface_height(edge.x, edge.z) - TribalTerrain.get_surface_height(at.x, at.z)) * 0.8
			bad += _crowding(at, room)
			if bad < least:
				least = bad
				best = at
	return _ground(best)


func _crowding(at: Vector3, room: float) -> float:
	var bad: float = 0.0
	for one: Dictionary in _nav.get("_obstacles"):
		var gap: float = (one["pos"] as Vector2).distance_to(Vector2(at.x, at.z)) - float(one["radius"]) - room
		if gap < 0.0:
			bad += 4.0 - gap * 4.0
	return bad


## The nearest edge of the water: where one stands and which way the water lies. Empty when there is none.
func _find_shore(pos: Vector3) -> Array[Vector3]:
	var best: Array[Vector3] = []
	var least: float = INF
	for k: int in range(24):
		var way: Vector3 = Vector3.BACK.rotated(Vector3.UP, TAU * float(k) / 24.0)
		var far: float = 4.5
		while far < 17.0:
			var at: Vector3 = pos + way * far
			far += 0.8
			if far * 0.6 > least or TribalTerrain.is_water(at.x, at.z):
				continue
			for q: int in range(12):
				var out: Vector3 = Vector3.BACK.rotated(Vector3.UP, TAU * float(q) / 12.0)
				var edge: Vector3 = at + out * 0.9
				var deep: Vector3 = at + out * 2.8
				var deeper: Vector3 = at + out * 4.8
				# No puddles.
				if not TribalTerrain.is_water(edge.x, edge.z) or maxf(TribalTerrain.get_height(deep.x, deep.z), TribalTerrain.get_height(deeper.x, deeper.z)) > -0.12:
					continue
				var bad: float = far * 0.6 + _crowding(at, 1.4) * 2.0 + 4.0 - out.z - way.z * 3.0
				if bad < least:
					least = bad
					best = [_ground(at), out]
	return best


## Where the n-th of the village works, and what it looks at.
func _spot(yard: Dictionary, n: int) -> Vector3:
	var at: Vector3 = yard["at"]
	match str(yard["trade"]):
		"fruit":
			return _grove.spot(int(yard["place"]), 1 + n)
		"fish":
			var along: Vector3 = (yard["out"] as Vector3).cross(Vector3.UP)
			var stand: Vector3 = at + along * (1.1 if n == 0 else -1.1)
			for i: int in range(8):
				if not TribalTerrain.is_water(stand.x, stand.z):
					break
				stand -= (yard["out"] as Vector3) * 0.3
			return _ground(stand)
		"root":
			return _ground((yard["beds"] as Array[Vector3])[_ripest(yard, n)] + Vector3(0.0, 0.0, 0.95))
	return _ground(at + Vector3(2.0 if n == 0 else -1.9, 0.0, 0.9))


## Each has half of the field.
func _ripest(yard: Dictionary, n: int) -> int:
	var best: int = n
	var most: float = -1.0
	var ripe: Array[float] = yard["ripe"]
	for k: int in range(ripe.size()):
		if (k % PER_ROW < 3) == (n == 0) and ripe[k] > most:
			most = ripe[k]
			best = k
	return best


func _give_tool(w: Dictionary, trade_name: String) -> void:
	var tool_name: String = {"fish": "spear", "stone": "axe"}.get(trade_name, "")
	if tool_name.is_empty():
		return
	var hand: Node3D = Node3D.new()
	hand.name = "ToolSocket"
	hand.position = Vector3(0.58, 0.72, 0.28)
	hand.add_child(TribalProps.build_tool_mesh(tool_name))
	var node: Node3D = w["node"]
	var body: Node = node.get_node_or_null("BodyRoot")
	(body if body != null else node).add_child(hand)
	w["hand"] = hand


## All of one village for one frame.
func work(ri: int, r: Dictionary, delta: float) -> void:
	var yard: Dictionary = _yards[ri]
	var workers: Array = r["workers"]
	var idle: bool = str(r["status"]) == "conquered"
	for n: int in range(workers.size()):
		var w: Dictionary = workers[n]
		var node: Node3D = w["node"]
		if not is_instance_valid(node):
			continue
		if w.has("marvels") or idle:
			if str(w["state"]) == "work":
				_grove.rest(w)
				w["state"] = "out"
			w["way"] = PackedVector3Array()
			if idle:
				_walk(node, 0.0)
			continue
		match str(w["state"]):
			"out", "home":
				_go(yard, w, n, delta)
			"work":
				_toil(yard, w, delta)
			_:
				w["timer"] = float(w["timer"]) + delta
				if float(w["timer"]) > 1.1:
					w["state"] = "out"
					w["timer"] = 0.0


func _go(yard: Dictionary, w: Dictionary, n: int, delta: float) -> void:
	var node: Node3D = w["node"]
	var home: bool = str(w["state"]) == "home"
	w["timer"] = float(w["timer"]) + delta
	if float(w["timer"]) < 0.0:
		return
	var way: PackedVector3Array = w["way"]
	if way.is_empty() or float(w["timer"]) > PATIENCE:
		var to: Vector3 = _spot(yard, n)
		if home:
			to = _ground((yard["store"] as Vector3) + ((yard["at"] as Vector3) - (yard["store"] as Vector3)).normalized().rotated(Vector3.UP, 0.7 - 1.4 * n) * 1.35)
		way = _nav.find_path(node.position, to)
		if way.is_empty():
			way = PackedVector3Array([to])
		# The nav keeps away from the water by whole cells, work does not.
		way[way.size() - 1] = to
		w["way"] = way
		w["leg"] = 0
		w["timer"] = 0.0
	var leg: int = int(w["leg"])
	var diff: Vector3 = way[leg] - node.position
	diff.y = 0.0
	var last: bool = leg == way.size() - 1
	if diff.length() < (0.22 if last else 0.9):
		if not last:
			w["leg"] = leg + 1
			return
		w["way"] = PackedVector3Array()
		w["timer"] = 0.0
		_walk(node, 0.0)
		if home:
			_put_down(yard, w)
		else:
			w["state"] = "work"
			w["stroke"] = 0
		return
	var dir: Vector3 = diff.normalized()
	if not last or diff.length() > 1.6:
		var round_it: Vector3 = _nav.steer_around_obstacles(node.position, dir, 0.45)
		round_it.y = 0.0
		if round_it.length_squared() > 0.0001:
			dir = round_it.normalized()
	node.position = _ground(node.position + dir * minf(PACE * delta, diff.length()))
	node.rotation.y = lerp_angle(node.rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 7.0))
	_walk(node, PACE)


static func _walk(node: Node3D, speed: float) -> void:
	var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.move_speed = speed


static func _emote(node: Node3D, what: String, secs: float) -> void:
	var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.trigger_emote(what, secs)


func _toil(yard: Dictionary, w: Dictionary, delta: float) -> void:
	var node: Node3D = w["node"]
	var before: float = float(w["timer"])
	var t: float = before + delta
	w["timer"] = t
	var last: bool = int(w["stroke"]) == STROKES - 1
	var kind: String = str(yard["trade"])
	if kind == "fruit":
		var place: int = int(yard["place"])
		_grove.work(w, place, t, delta)
	else:
		var goal: Vector3 = yard["at"]
		if kind == "fish":
			goal = node.position + (yard["out"] as Vector3) * 2.0
			goal.y = 0.1
		elif kind == "root":
			goal = node.position + Vector3(0.0, 0.0, -0.95)
		var to: Vector3 = goal - node.position
		node.rotation.y = lerp_angle(node.rotation.y, atan2(to.x, to.z), minf(1.0, delta * 8.0))
		if before < 0.45 and t >= 0.45:
			_emote(node, "strike", 0.55)
		if before < 0.72 and t >= 0.72:
			_hit(yard, w, kind, goal, last)
		if w.has("hand"):
			var swing: float = sin(clampf((t - 0.45) / 0.5, 0.0, 1.0) * PI)
			(w["hand"] as Node3D).rotation.x = (1.25 if kind == "stone" else 1.5) * swing - 0.35 * sin(clampf(t / 0.45, 0.0, 1.0) * PI)
	if t < STROKE:
		return
	w["timer"] = 0.0
	w["stroke"] = int(w["stroke"]) + 1
	if int(w["stroke"]) < STROKES:
		return
	if kind == "fruit":
		var tree: Dictionary = _trees[int(yard["place"])]
		tree["loads"] = maxi(3, int(tree["loads"]) - 1)
		_grove.rest(w)
	w["state"] = "home"
	_carry(w, kind)


func _hit(yard: Dictionary, w: Dictionary, kind: String, goal: Vector3, last: bool) -> void:
	var node: Node3D = w["node"]
	var hands: Vector3 = node.position + Vector3.UP * 0.8
	match kind:
		"fish":
			_host.call("_spawn_splash_ring", goal, 1.5)
			if last:
				_throw(TribalProps.build_jumping_fish(0.7), goal, hands, 0.6, 1.2)
			if _is_near(node.position):
				AudioSynth.play_splash()
		"stone":
			var rock: Node3D = yard["rock"]
			var face: Vector3 = node.position.lerp(rock.position, 0.5) + Vector3.UP * 0.7
			yard["knock"] = 1.0
			for i: int in range(3):
				var chip: MeshInstance3D = _one("stone")
				chip.scale = Vector3.ONE * randf_range(0.28, 0.45)
				_throw(chip, face, _ground(face + Vector3(randf_range(-1.3, 1.3), 0.0, randf_range(0.2, 1.3))), 0.5, 0.7)
			if _is_near(node.position):
				AudioSynth.play_knock()
		"root":
			var beds: Array[Vector3] = yard["beds"]
			var near: int = 0
			for k: int in range(beds.size()):
				if beds[k].distance_squared_to(goal) < beds[near].distance_squared_to(goal):
					near = k
			if last:
				(yard["ripe"] as Array[float])[near] = 0.0
				_throw(_one("root"), beds[near], hands, 0.45, 0.8)
				if _is_near(node.position):
					AudioSynth.play_dig()
			else:
				yard["tug"] = near
				yard["tugged"] = 1.0


func _is_near(at: Vector3, room: float = 9.0) -> bool:
	var focus: Vector3 = _host.get("_cam_focus")
	return Vector2(at.x - focus.x, at.z - focus.z).length() < room


func _carry(w: Dictionary, kind: String) -> void:
	var socket: Node3D = w["carry_socket"]
	for old: Node in socket.get_children():
		old.queue_free()
	w["carry_kind"] = kind
	if not kind.is_empty():
		var load_in_hands: MeshInstance3D = _one(kind)
		load_in_hands.scale = Vector3.ONE * 1.25
		socket.add_child(load_in_hands)


func _put_down(yard: Dictionary, w: Dictionary) -> void:
	_carry(w, "")
	w["state"] = "pause"
	yard["stock"] = int(yard["stock"]) + 1
	yard["pop"] = 1.0
	_emote(w["node"], "eat", 0.5)
	if int(yard["stock"]) >= FULL:
		yard["feast"] = 1.6


func _throw(node: Node3D, from: Vector3, to: Vector3, time: float, high: float) -> void:
	node.position = from
	add_child(node)
	_flying.append({"node": node, "from": from, "to": to, "age": 0.0, "time": time, "high": high})


func tick(delta: float) -> void:
	_time += delta
	_grove.tick(delta)
	for tree: Dictionary in _trees:
		if int(tree["loads"]) < TribalRules.GROVE_LOADS:
			tree["regrow"] = float(tree["regrow"]) + delta
			if float(tree["regrow"]) >= FRUIT_REGROW:
				tree["regrow"] = 0.0
				tree["loads"] = int(tree["loads"]) + 1
	for i: int in range(_yards.size()):
		_tend(i, delta)
	var still: Array[Dictionary] = []
	for one: Dictionary in _flying:
		one["age"] = float(one["age"]) + delta
		var part: float = float(one["age"]) / float(one["time"])
		var node: Node3D = one["node"]
		if part >= 1.0:
			node.queue_free()
			continue
		node.position = (one["from"] as Vector3).lerp(one["to"], part) + Vector3.UP * 4.0 * float(one["high"]) * part * (1.0 - part)
		node.rotation = Vector3(part * 5.0, part * 3.0, 0.0)
		still.append(one)
	_flying = still


func _tend(i: int, delta: float) -> void:
	var yard: Dictionary = _yards[i]
	if yard.has("feast"):
		yard["feast"] = float(yard["feast"]) - delta
		if float(yard["feast"]) <= 0.0:
			yard.erase("feast")
			yard["stock"] = LEFT_OVER
			yard["pop"] = 1.0
			var r: Dictionary = (_host.get("_rivals") as Array)[i]
			if is_instance_valid(r["chief"]):
				_emote(r["chief"], "celebrate", 1.8)
			for w: Dictionary in r["workers"]:
				if str(w["state"]) == "pause":
					w["timer"] = -1.2
					_emote(w["node"], "celebrate", 1.8)
	if float(yard["pop"]) > 0.0:
		yard["pop"] = maxf(0.0, float(yard["pop"]) - delta * 3.0)
		_show_stack(yard)
	if float(yard.get("knock", 0.0)) > 0.0:
		yard["knock"] = maxf(0.0, float(yard["knock"]) - delta * 5.0)
		(yard["rock"] as Node3D).scale = Vector3.ONE * (1.0 - 0.05 * float(yard["knock"]))
	# From afar nobody sees leaves sway, so these move only now and then.
	yard["owed"] = float(yard.get("owed", 0.0)) + delta
	if not _is_near(yard["at"], 22.0) and float(yard["owed"]) < 0.2:
		return
	delta = float(yard["owed"])
	yard["owed"] = 0.0
	if yard.has("shadows"):
		var out: Vector3 = yard["out"]
		var mid: Vector3 = (yard["at"] as Vector3) + out * 3.4
		for k: int in range(TribalRules.GROVE_LOADS):
			var a: float = _time * (0.45 + 0.07 * k) + TAU * float(k) / float(SHADOWS)
			var here: Vector3 = mid + Vector3(cos(a) * (1.5 + 0.25 * k), 0.0, sin(a) * (0.8 + 0.2 * k)).rotated(Vector3.UP, atan2(out.x, out.z))
			here.y = 0.085
			var size: float = 0.6 + 0.08 * k if k < SHADOWS and TribalTerrain.is_water(here.x, here.z) else 0.001
			(yard["shadows"] as MultiMesh).set_instance_transform(k, Transform3D(Basis(Vector3.UP, atan2(out.x, out.z) - a + sin(_time * 7.0 + k) * 0.2).scaled(Vector3.ONE * size), here))
	if yard.has("plants"):
		yard["tugged"] = maxf(0.0, float(yard.get("tugged", 0.0)) - delta * 2.0)
		var ripe: Array[float] = yard["ripe"]
		for k: int in range(ripe.size()):
			ripe[k] = minf(1.0, ripe[k] + delta / RIPEN)
			var lean: float = sin(_time * 1.7 + k) * 0.05
			if int(yard.get("tug", -1)) == k:
				lean += sin(_time * 38.0) * 0.4 * float(yard["tugged"])
			var full: float = maxf(0.001, ripe[k]) * 1.05
			(yard["plants"] as MultiMesh).set_instance_transform(k, Transform3D(Basis.from_euler(Vector3(lean, float(k) * 2.1, lean)).scaled(Vector3.ONE * full), (yard["beds"] as Array[Vector3])[k]))


## Six below, three on top of them, one on the peak.
func _show_stack(yard: Dictionary) -> void:
	var count: int = mini(FULL, int(yard["stock"]))
	var long: bool = str(yard["trade"]) in ["fish", "root"]
	for k: int in range(FULL):
		var layer: int = 0 if k < 6 else (1 if k < 9 else 2)
		var a: float = [float(k) * TAU / 6.0, float(k - 6) * TAU / 3.0 + 0.5, 0.0][layer]
		var out: float = [0.56, 0.30, 0.0][layer]
		var size: float = 1.0 if k < count else 0.001
		if k == count - 1:
			size += 0.45 * sin(float(yard["pop"]) * PI)
		var turn: Basis = Basis(Vector3.UP, -a + (PI * 0.5 if long else float(k) * 1.3))
		(yard["stack"] as MultiMesh).set_instance_transform(k, Transform3D(turn.scaled(Vector3.ONE * size), Vector3(cos(a) * out, 0.26 + 0.36 * layer, sin(a) * out)))


static func _many(mesh: Mesh, count: int, parent: Node3D) -> MultiMesh:
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = count
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = TribeWork._paint(Color.WHITE)
	parent.add_child(node)
	return many


static func _one(kind: String) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = _goods(kind)
	node.material_override = TribeWork._paint(Color.WHITE)
	return node


static func _goods(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			"fruit":
				_blob(st, Transform3D(Basis.from_scale(Vector3(0.29, 0.26, 0.29)), Vector3.ZERO), Color(1.0, 0.62, 0.12), Color(0.95, 0.38, 0.10))
				_blob(st, Transform3D(Basis.from_scale(Vector3(0.04, 0.10, 0.04)), Vector3(0.0, 0.28, 0.0)), Color(0.36, 0.24, 0.12), Color(0.36, 0.24, 0.12))
			"fish":
				_blob(st, Transform3D(Basis.from_scale(Vector3(0.15, 0.20, 0.40)), Vector3.ZERO), Color(0.24, 0.58, 0.78), Color(0.90, 0.95, 0.92))
				_blob(st, Transform3D(Basis.from_scale(Vector3(0.035, 0.22, 0.14)), Vector3(0.0, 0.0, -0.46)), Color(0.98, 0.62, 0.24), Color(0.98, 0.62, 0.24))
				_blob(st, Transform3D(Basis.from_scale(Vector3(0.03, 0.10, 0.16)), Vector3(0.0, 0.20, -0.02)), Color(0.98, 0.62, 0.24), Color(0.98, 0.62, 0.24))
				for x: float in [-1.0, 1.0]:
					_blob(st, Transform3D(Basis.from_scale(Vector3.ONE * 0.045), Vector3(0.115 * x, 0.06, 0.26)), Color(0.05, 0.06, 0.09), Color(0.05, 0.06, 0.09))
			"stone":
				_blob(st, Transform3D(Basis.from_scale(Vector3(0.32, 0.25, 0.27)), Vector3.ZERO), Color(0.54, 0.54, 0.53), Color(0.27, 0.28, 0.32), 0.16)
			_:
				_blob(st, Transform3D(Basis.from_scale(Vector3(0.21, 0.21, 0.32)), Vector3.ZERO), Color(0.93, 0.36, 0.56), Color(0.97, 0.88, 0.80))
				for a: float in [-0.5, 0.0, 0.5]:
					_blob(st, Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE) * Basis.from_scale(Vector3(0.05, 0.03, 0.20)), Vector3(sin(a) * 0.2, 0.05, 0.42)), Color(0.40, 0.76, 0.26), Color(0.28, 0.58, 0.20))
		_meshes[kind] = st.commit()
	return _meshes[kind]


## A head of leaves with the shoulder of the root showing.
static func _plant() -> ArrayMesh:
	if not _meshes.has("plant"):
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_blob(st, Transform3D(Basis.from_scale(Vector3(0.17, 0.12, 0.17)), Vector3(0.0, 0.02, 0.0)), Color(0.93, 0.36, 0.56), Color(0.90, 0.60, 0.66))
		for k: int in range(7):
			var turn: Basis = Basis(Vector3.UP, TAU * float(k) / 7.0) * Basis(Vector3.RIGHT, 0.55 + 0.35 * float(k % 2))
			_blob(st, Transform3D(turn * Basis.from_scale(Vector3(0.11, 0.34, 0.035)), turn * Vector3(0.0, 0.36, 0.0) + Vector3.UP * 0.06), Color(0.52, 0.86, 0.30), Color(0.20, 0.52, 0.18))
		_meshes["plant"] = st.commit()
	return _meshes["plant"]


static func _rug() -> ArrayMesh:
	if not _meshes.has("rug"):
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_blob(st, Transform3D(Basis.from_scale(Vector3(1.12, 0.10, 1.12)), Vector3(0.0, 0.02, 0.0)), Color(0.80, 0.62, 0.34), Color(0.52, 0.36, 0.19))
		for k: int in range(14):
			var a: float = TAU * float(k) / 14.0
			_blob(st, Transform3D(Basis(Vector3.UP, -a) * Basis.from_scale(Vector3(0.12, 0.13, 0.26)), Vector3(cos(a), 0.09, sin(a)) * Vector3(1.05, 1.0, 1.05)), Color(0.88, 0.70, 0.40), Color(0.56, 0.38, 0.20))
		_meshes["rug"] = st.commit()
	return _meshes["rug"]


## Three ridges that follow the ground.
static func _soil(at: Vector3) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row: int in range(ROWS):
		for k: int in range(10):
			var p: Vector3 = _ground(at + Vector3((float(k) - 4.5) * 0.46, 0.0, (float(row) - 1.0) * 1.15))
			_blob(st, Transform3D(Basis.from_scale(Vector3(0.40, 0.19 + 0.03 * float(k % 2), 0.46)), p), Color(0.34, 0.20, 0.11), Color(0.17, 0.10, 0.055))
	return st.commit()


## A ball put through `form`, light above and dark below; `rough` breaks it into facets.
static func _blob(st: SurfaceTool, form: Transform3D, top: Color, low: Color, rough: float = 0.0) -> void:
	var rings: int = 6
	var steps: int = 9
	var turn: Basis = form.basis.inverse().transposed()
	var point: Callable = func(r: int, s: int) -> Vector3:
		var v: float = PI * float(r) / float(rings)
		var a: float = TAU * float(s % steps) / float(steps)
		var p: Vector3 = Vector3(sin(v) * cos(a), cos(v), sin(v) * sin(a))
		return p * (1.0 + rough * sin(p.x * 7.0 + p.y * 5.0) * cos(p.z * 6.0 - p.y * 3.0))
	for r: int in range(rings):
		for s: int in range(steps):
			for tri: Array in [[[r, s], [r + 1, s], [r, s + 1]], [[r, s + 1], [r + 1, s], [r + 1, s + 1]]]:
				var ps: Array[Vector3] = []
				for q: Array in tri:
					ps.append(point.call(q[0], q[1]))
				var flat_n: Vector3 = (ps[1] - ps[0]).cross(ps[2] - ps[0])
				if flat_n.length_squared() < 0.0000001:
					continue
				if flat_n.dot(ps[0] + ps[1] + ps[2]) < 0.0:
					flat_n = -flat_n
				for p: Vector3 in ps:
					st.set_normal((turn * (flat_n if rough > 0.0 else p)).normalized())
					st.set_color(low.lerp(top, smoothstep(-0.7, 0.6, p.y)))
					st.add_vertex(form * p)
