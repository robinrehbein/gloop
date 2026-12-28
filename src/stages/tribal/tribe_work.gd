class_name TribeWork
extends RefCounted
## Everything one sees when the tribe fetches food: ripe fruit in the trees and how it is shaken down,
## fish around the landing stage and how they are speared. Amounts and times belong to TribalRules and
## the stage; this only shows them. A tap on a place where the tribe is at work lends it a hand.

const TribalTerrain: Script = preload("res://src/stages/tribal/tribal_terrain.gd")
const TribalProps: Script = preload("res://src/stages/tribal/tribal_props.gd")

const WORK_TIME: float = 1.5
## How much faster it goes for a moment after a tap.
const HELP: float = 2.0
const HELP_TIME: float = 0.8
const DECK_WIDTH: float = 3.4
const DECK_FROM: float = -0.9
const DECK_TO: float = 7.5
const DECK_TOP: float = 0.68
const FRUIT_COLORS: Array[Color] = [Color(1.0, 0.66, 0.10), Color(0.98, 0.25, 0.36), Color(0.74, 0.34, 0.95)]
## Places on the planks: sideways, outwards, and where the spear goes.
const PLANKS: Array[Vector2] = [
	Vector2(-0.8, 6.9), Vector2(0.8, 6.9), Vector2(-0.95, 4.3), Vector2(0.95, 4.3), Vector2(-0.95, 2.2), Vector2(0.95, 2.2),
]

static var _fruit_mesh: ArrayMesh = null
static var _shadow_mesh: ArrayMesh = null
static var _crowns: Dictionary = {}

var _host: Node3D
var _food: Array[Dictionary]
var _places: Array[Dictionary] = []
## Fruit and fish on their way: node, from, to, age, time, high.
var _flying: Array[Dictionary] = []
var _time: float = 0.0


func setup(host: Node3D, food: Array[Dictionary]) -> void:
	_host = host
	_food = food
	for i: int in range(food.size()):
		var kind: String = str(food[i]["kind"])
		var place: Dictionary = {"shake": 0.0, "help": 0.0, "falling": 0, "shown": -1.0, "many": null}
		if kind == "fish":
			place["many"] = _swarm(_shadow(), host, false)
		else:
			var tree: Node3D = food[i]["node"] as Node3D
			place["many"] = _swarm(_fruit(), tree, true)
			place["lean"] = tree.rotation
			place["hang"] = _hang(tree)
			for k: int in range(TribalRules.GROVE_LOADS):
				(place["many"] as MultiMesh).set_instance_color(k, FRUIT_COLORS[i % FRUIT_COLORS.size()])
		_places.append(place)
	tick(0.0)


## Where the n-th of the tribe stands to work. At trees that is the side facing the usual view.
func spot(fi: int, n: int) -> Vector3:
	var at: Vector3 = _food[fi]["pos"]
	if str(_food[fi]["kind"]) == "fish":
		if n < PLANKS.size():
			return _on_deck(fi, Vector3(PLANKS[n].x, 0.0, PLANKS[n].y))
		# No room left on the planks: These fish from the beach.
		var side: float = -1.0 if n % 2 == 0 else 1.0
		var beach: Vector3 = _on_deck(fi, Vector3(side * (2.9 + 1.1 * float((n - PLANKS.size()) / 2)), 0.0, -0.4))
		beach.y = TribalTerrain.get_surface_height(beach.x, beach.z)
		return beach
	var ring: int = 0 if n < 7 else 1
	var turn: float = (float(n % 7) - 3.0) * 0.44 + 0.22 * float(ring)
	# From the middle outwards, so that a few stand together.
	if ring == 0:
		turn = [0.0, 0.62, -0.62, 1.22, -1.22, 1.75, -1.75][n]
	var out: Vector3 = at + Vector3(sin(turn), 0.0, cos(turn)) * (2.5 + 1.5 * float(ring))
	out.y = TribalTerrain.get_surface_height(out.x, out.z)
	return out


## The way there and back leads over the shore end of the landing stage, not through the water.
func route(nav: RefCounted, from: Vector3, to: Vector3) -> PackedVector3Array:
	var start: Vector3 = from
	var goal: Vector3 = to
	var gate_a: int = _deck_at(from)
	var gate_b: int = _deck_at(to)
	if gate_a >= 0 and gate_a == gate_b:
		return PackedVector3Array([from, to])
	if gate_a >= 0:
		start = _on_deck(gate_a, Vector3(0.0, 0.0, DECK_FROM - 0.6))
	if gate_b >= 0:
		goal = _on_deck(gate_b, Vector3(0.0, 0.0, DECK_FROM - 0.6))
	var way: PackedVector3Array = nav.find_path(start, goal)
	if gate_a >= 0:
		way.insert(0, start)
	if gate_b >= 0:
		way.append(goal)
		way.append(to)
	return way


## Straight on over the planks: The shore otherwise pushes everyone back inland.
func steer(nav: RefCounted, pos: Vector3, wish: Vector3) -> Vector3:
	return wish if _deck_at(pos) >= 0 else nav.steer_around_obstacles(pos, wish, 0.6)


## Height to walk on: planks or ground.
func floor_at(pos: Vector3) -> float:
	var ground: float = TribalTerrain.get_surface_height(pos.x, pos.z)
	return maxf(ground, DECK_TOP) if _deck_at(pos) >= 0 else ground


## True when `pos` stands on the wooden planks of a fishing pier above the terrain.
func on_planks(pos: Vector3) -> bool:
	var idx: int = _deck_at(pos)
	if idx < 0:
		return false
	var dock: Node3D = _food[idx]["node"] as Node3D
	if not is_instance_valid(dock):
		return false
	var deck_top: float = dock.position.y + (DECK_TOP - 0.35)
	return deck_top >= TribalTerrain.get_surface_height(pos.x, pos.z) - 0.02


## One of the tribe at work, `t` seconds into it. Returns the extra time a helping tap has earned.
func work(m: Dictionary, fi: int, t: float, delta: float) -> float:
	var node: Node3D = m["node"] as Node3D
	var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	var place: Dictionary = _places[fi]
	var before: float = float(m.get("work_seen", -1.0))
	if t < before:
		before = -1.0
	m["work_seen"] = t
	var fishing: bool = str(_food[fi]["kind"]) == "fish"
	var goal: Vector3 = _water_before(fi, node.position) if fishing else (_food[fi]["pos"] as Vector3)
	var to: Vector3 = goal - node.position
	node.rotation.y = lerp_angle(node.rotation.y, atan2(to.x, to.z), clampf(delta * 9.0, 0.0, 1.0))
	var ground: float = floor_at(node.position)
	if fishing:
		if before < 0.70 and t >= 0.70:
			if anim != null:
				anim.trigger_emote("strike", 0.5)
		if before < 0.90 and t >= 0.90:
			_host.call("_spawn_splash_ring", Vector3(goal.x, 0.10, goal.z), 1.7)
			_fly("fish", Vector3(goal.x, 0.0, goal.z), node.position + Vector3(0.0, 1.0, 0.0), 0.55, 1.5, -1)
			AudioSynth.play_splash()
	else:
		var hop: float = maxf(0.0, sin(clampf((t - 0.15) / 0.40, 0.0, 1.0) * PI)) + maxf(0.0, sin(clampf((t - 0.72) / 0.40, 0.0, 1.0) * PI))
		node.position.y = ground + hop * 0.55
		for hit: float in [0.32, 0.90]:
			if before < hit and t >= hit:
				place["shake"] = 1.0
				if anim != null:
					anim.trigger_emote("strike", 0.35)
				if hit < 0.5 and int(place["falling"]) < int(_food[fi]["loads"]):
					var tree: Node3D = _food[fi]["node"] as Node3D
					var top: int = clampi(int(_food[fi]["loads"]) - 1 - int(place["falling"]), 0, TribalRules.GROVE_LOADS - 1)
					var land: Vector3 = node.position.lerp(goal, 0.42)
					land.y = TribalTerrain.get_surface_height(land.x, land.z) + 0.28
					place["falling"] = int(place["falling"]) + 1
					_fly("fruit", tree.to_global((place["hang"] as Array)[top]), land, WORK_TIME - hit, 0.0, fi)
	return delta * HELP if float(place["help"]) > 0.0 else 0.0


## Back on the feet when work is done or broken off.
func rest(m: Dictionary) -> void:
	if float(m.get("work_seen", -1.0)) >= 0.0:
		m["work_seen"] = -1.0
		var node: Node3D = m["node"] as Node3D
		node.position.y = floor_at(node.position)


## The player shakes the tree or drives the fish together.
func help(fi: int) -> void:
	_places[fi]["help"] = HELP_TIME
	_places[fi]["shake"] = 1.4
	if str(_food[fi]["kind"]) == "fish":
		for k: int in range(3):
			var at: Vector3 = _on_deck(fi, Vector3([-3.0, 3.0, 0.0][k], 0.0, [4.0, 5.0, 9.2][k]))
			_host.call("_spawn_splash_ring", Vector3(at.x, 0.10, at.z), 2.6)
		AudioSynth.play_splash()
	else:
		AudioSynth.play_snap()


## The place under a tap: The planks and the crown count, not only the foot of the tree.
func hit(cam: Camera3D, screen: Vector2, ground: Vector3) -> int:
	for i: int in range(_food.size()):
		var at: Vector3 = _food[i]["pos"]
		if ground.is_finite() and Vector2(at.x - ground.x, at.z - ground.z).length() < 3.0:
			return i
		if str(_food[i]["kind"]) == "fish":
			if ground.is_finite():
				var on: Vector3 = _in_dock(i, ground)
				if absf(on.x) < 3.2 and on.z > -1.5 and on.z < 10.5:
					return i
			continue
		var crown: Vector3 = at + Vector3.UP * 2.6
		if cam != null and not cam.is_position_behind(crown):
			var mid: Vector2 = cam.unproject_position(crown)
			var edge: Vector2 = cam.unproject_position(crown + cam.global_basis.x * 2.0)
			if mid.distance_to(screen) < mid.distance_to(edge):
				return i
	return -1


func tick(delta: float) -> void:
	_time += delta
	for i: int in range(_places.size()):
		var place: Dictionary = _places[i]
		place["help"] = maxf(0.0, float(place["help"]) - delta)
		if str(_food[i]["kind"]) == "fish":
			_swim(i, delta)
			continue
		var shake: float = float(place["shake"])
		if shake > 0.0:
			shake = maxf(0.0, shake - delta * 1.7)
			place["shake"] = shake
			var lean: Vector3 = place["lean"]
			(_food[i]["node"] as Node3D).rotation = lean + Vector3(sin(_time * 31.0), 0.0, cos(_time * 27.0)) * 0.035 * shake * shake
		_ripen(i)
	var still: Array[Dictionary] = []
	for one: Dictionary in _flying:
		one["age"] = float(one["age"]) + delta
		var part: float = float(one["age"]) / float(one["time"])
		var node: Node3D = one["node"] as Node3D
		if part >= 1.0:
			node.queue_free()
			if int(one["place"]) >= 0:
				_places[int(one["place"])]["falling"] = maxi(0, int(_places[int(one["place"])]["falling"]) - 1)
			continue
		var from: Vector3 = one["from"]
		var to: Vector3 = one["to"]
		if float(one["high"]) > 0.0:
			node.position = from.lerp(to, part) + Vector3.UP * 4.0 * float(one["high"]) * part * (1.0 - part)
			node.rotation = Vector3(lerpf(-1.1, 0.9, part), atan2(to.x - from.x, to.z - from.z), sin(part * 20.0) * 0.3)
		else:
			# Falls, bounces once and lies there until it is picked up.
			var fall: float = clampf(part / 0.38, 0.0, 1.0)
			var jump: float = clampf((part - 0.38) / 0.26, 0.0, 1.0)
			node.position = from.lerp(to, clampf(part / 0.64, 0.0, 1.0))
			node.position.y = lerpf(from.y, to.y, fall * fall) + 4.0 * 0.45 * jump * (1.0 - jump)
			node.rotation = Vector3(part * 6.0, 0.0, 0.0) if part < 0.64 else node.rotation
		still.append(one)
	_flying = still


func _fly(kind: String, from: Vector3, to: Vector3, time: float, high: float, place: int) -> void:
	var node: Node3D
	if kind == "fish":
		node = TribalProps.build_jumping_fish(0.8)
	else:
		var fruit: MeshInstance3D = MeshInstance3D.new()
		fruit.mesh = _fruit()
		var tree: Node3D = _food[place]["node"] as Node3D
		fruit.scale = tree.scale
		fruit.material_override = _paint(FRUIT_COLORS[place % FRUIT_COLORS.size()])
		node = fruit
	node.position = from
	_host.add_child(node)
	_flying.append({"node": node, "from": from, "to": to, "age": 0.0, "time": time, "high": high, "place": place})


## As many fruits as there are loads; the next one swells until it is ripe.
func _ripen(i: int) -> void:
	var place: Dictionary = _places[i]
	var ripe: float = float(int(_food[i]["loads"]) - int(place["falling"])) + clampf(float(_food[i]["regrow"]) / TribalRules.GROVE_REGROW, 0.0, 0.99)
	if absf(ripe - float(place["shown"])) < 0.02:
		return
	place["shown"] = ripe
	var many: MultiMesh = place["many"]
	for k: int in range(TribalRules.GROVE_LOADS):
		var size: float = clampf(ripe - float(k), 0.0, 1.0)
		many.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * maxf(size, 0.001)), (place["hang"] as Array)[k]))


## Shadows under the surface circle around the planks, as many as there are loads.
func _swim(i: int, delta: float) -> void:
	var place: Dictionary = _places[i]
	var hurry: float = 1.0 + 2.5 * (1.0 if float(place["help"]) > 0.0 else 0.0)
	var clock: float = float(place.get("clock", 0.0)) + delta * hurry
	place["clock"] = clock
	var many: MultiMesh = place["many"]
	var loads: int = int(_food[i]["loads"])
	for k: int in range(TribalRules.GROVE_LOADS):
		var size: float = move_toward(float(place.get("size%d" % k, 0.0)), 1.0 if k < loads else 0.0, delta * 1.5)
		place["size%d" % k] = size
		var a: float = clock * (0.34 + 0.05 * float(k % 3)) + float(k) * TAU / 8.0
		var here: Vector3 = _swim_at(i, a, k)
		var ahead: Vector3 = _swim_at(i, a + 0.05, k) - here
		var yaw: float = atan2(ahead.x, ahead.z) + sin(clock * 7.0 + float(k)) * 0.18
		many.set_instance_transform(k, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * maxf(size * (0.62 + 0.10 * float(k % 4)), 0.001)), here))


## A loop around the outer end, never below the planks.
func _swim_at(i: int, a: float, k: int) -> Vector3:
	var wide: float = 1.0 + 0.22 * float(k % 3)
	var half: float = sin(a) * 0.5 + 0.5
	return _on_deck(i, Vector3(cos(a) * 3.1 * wide, 0.0, 3.6 + half * 5.6 * wide)) * Vector3(1.0, 0.0, 1.0) + Vector3(0.0, 0.085, 0.0)


func _water_before(i: int, pos: Vector3) -> Vector3:
	var on: Vector3 = _in_dock(i, pos)
	if on.z > 5.5 or absf(on.x) > DECK_WIDTH * 0.5:
		return _on_deck(i, Vector3(on.x, 0.0, on.z + (2.3 if on.z > 5.5 else 3.0)))
	return _on_deck(i, Vector3(signf(on.x) * (DECK_WIDTH * 0.5 + 1.1), 0.0, on.z + 0.8))


func _on_deck(i: int, local: Vector3) -> Vector3:
	var dock: Node3D = _food[i]["node"] as Node3D
	var out: Vector3 = dock.position + local.rotated(Vector3.UP, dock.rotation.y)
	out.y = DECK_TOP
	return out


func _in_dock(i: int, pos: Vector3) -> Vector3:
	var dock: Node3D = _food[i]["node"] as Node3D
	return (pos - dock.position).rotated(Vector3.UP, -dock.rotation.y)


func _deck_at(pos: Vector3) -> int:
	for i: int in range(_food.size()):
		if str(_food[i]["kind"]) == "fish":
			var on: Vector3 = _in_dock(i, pos)
			if absf(on.x) < DECK_WIDTH * 0.5 + 0.1 and on.z > DECK_FROM and on.z < DECK_TO + 0.1:
				return i
	return -1


## Points on the crown where fruit hangs, on the side of the usual view and a little below its middle.
static func _hang(tree: Node3D) -> Array[Vector3]:
	var crown: MeshInstance3D = tree.get_child(0) as MeshInstance3D
	var key: int = crown.mesh.get_instance_id()
	if not _crowns.has(key):
		var all: PackedVector3Array = PackedVector3Array()
		for s: int in range(crown.mesh.get_surface_count()):
			all.append_array(crown.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
		_crowns[key] = all
	var points: PackedVector3Array = _crowns[key]
	var box: AABB = crown.mesh.get_aabb()
	var mid: Vector3 = Vector3(0.0, box.position.y + box.size.y * 0.66, 0.0)
	var out: Array[Vector3] = []
	for k: int in range(TribalRules.GROVE_LOADS):
		# Loads are taken from the back of the list, so neighbours in it hang far apart.
		var turn: float = [0.15, -0.85, 0.8, -0.35, 1.35, -1.35, 0.5, -0.1][k]
		var up: float = [-0.10, -0.15, 0.15, 0.35, -0.20, 0.30, 0.55, 0.75][k]
		var look: Vector3 = Vector3(sin(turn), up, cos(turn)).normalized().rotated(Vector3.UP, -tree.rotation.y - crown.rotation.y)
		var best: Vector3 = mid
		var far: float = -INF
		for v: int in range(0, points.size(), 3):
			var reach: float = (points[v] - mid).dot(look) - 0.6 * (points[v] - mid).cross(look).length()
			if reach > far:
				far = reach
				best = points[v]
		# The outermost points are clear corners of the leaves, the visible green ends further in.
		out.append(crown.transform * best.lerp(mid, 0.15) - Vector3(0.0, 0.10, 0.0))
	return out


static func _swarm(mesh: Mesh, parent: Node3D, fruit: bool) -> MultiMesh:
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = fruit
	many.mesh = mesh
	many.instance_count = TribalRules.GROVE_LOADS
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = "Fruit" if fruit else "FishShadows"
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if fruit:
		var skin: StandardMaterial3D = _paint(Color.WHITE)
		# Right in front of the camera they step aside like the leaves around them.
		skin.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		skin.distance_fade_min_distance = 6.5
		skin.distance_fade_max_distance = 9.0
		node.material_override = skin
	else:
		var dark: StandardMaterial3D = StandardMaterial3D.new()
		dark.albedo_color = Color(0.01, 0.13, 0.24, 0.55)
		dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dark.cull_mode = BaseMaterial3D.CULL_DISABLED
		node.material_override = dark
		node.custom_aabb = AABB(Vector3(-60.0, -1.0, -60.0), Vector3(120.0, 3.0, 120.0))
	parent.add_child(node)
	return many


static func _paint(col: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_color = col
	mat.roughness = 0.32
	mat.rim_enabled = true
	mat.rim = 0.4
	return mat


## Round, dimpled at the top, with a stalk.
static func _fruit() -> ArrayMesh:
	if _fruit_mesh == null:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings: int = 7
		var steps: int = 10
		for r: int in range(rings + 1):
			var v: float = PI * float(r) / float(rings)
			var wide: float = sin(v) * 0.30
			var high: float = cos(v) * 0.27 - 0.10 * exp(-pow(v * 2.6, 2.0))
			for s: int in range(steps + 1):
				var a: float = TAU * float(s) / float(steps)
				st.set_color(Color.WHITE.darkened(0.30 * smoothstep(0.5, 1.0, float(r) / float(rings))))
				st.add_vertex(Vector3(cos(a) * wide, high, sin(a) * wide))
		for r: int in range(rings):
			for s: int in range(steps):
				var p: int = r * (steps + 1) + s
				for q: int in [p, p + steps + 1, p + 1, p + 1, p + steps + 1, p + steps + 2]:
					st.add_index(q)
		st.generate_normals()
		_fruit_mesh = st.commit()
	return _fruit_mesh


static func _shadow() -> ArrayMesh:
	if _shadow_mesh == null:
		var half: Array[Vector2] = [Vector2(0.0, 0.62), Vector2(0.13, 0.42), Vector2(0.19, 0.12), Vector2(0.13, -0.22), Vector2(0.045, -0.46), Vector2(0.20, -0.72)]
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k: int in range(half.size() - 1):
			var a: Vector2 = half[k]
			var b: Vector2 = half[k + 1]
			for p: Vector2 in [a, b, Vector2(-b.x, b.y), a, Vector2(-b.x, b.y), Vector2(-a.x, a.y)]:
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(p.x, 0.0, p.y))
		_shadow_mesh = st.commit()
	return _shadow_mesh


## Planks with gaps, each a little different, on beams and posts.
static func build_deck() -> MeshInstance3D:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = 15
	var deep: float = (DECK_TO - DECK_FROM) / float(count)
	for k: int in range(count):
		var wob: float = fposmod(sin(float(k) * 12.9898) * 43758.5, 1.0)
		var z: float = DECK_FROM + (float(k) + 0.5) * deep
		var turn: Basis = Basis(Vector3.UP, (wob - 0.5) * 0.05)
		_box(st, Transform3D(turn, Vector3((wob - 0.5) * 0.16, 0.25, z)), Vector3(DECK_WIDTH + 0.22 * wob, 0.14, deep - 0.055), Color(0.70, 0.49, 0.30).darkened(0.30 * wob))
	for x: float in [-1.2, 1.2]:
		_box(st, Transform3D(Basis(), Vector3(x, 0.10, (DECK_FROM + DECK_TO) * 0.5)), Vector3(0.20, 0.18, DECK_TO - DECK_FROM - 0.2), Color(0.36, 0.23, 0.13))
	for z: float in [-0.5, 2.4, 5.0, 7.2]:
		for x: float in [-1.72, 1.72]:
			var high: float = 1.0 if z > 6.0 else 0.62
			_box(st, Transform3D(Basis(Vector3.UP, 0.4 + z), Vector3(x, high * 0.5 - 0.6, z)), Vector3(0.26, high + 1.2, 0.26), Color(0.44, 0.29, 0.17))
			_box(st, Transform3D(Basis(Vector3.UP, 0.4 + z), Vector3(x, high - 0.14, z)), Vector3(0.31, 0.10, 0.31), Color(0.86, 0.76, 0.55))
	var deck: MeshInstance3D = MeshInstance3D.new()
	deck.name = "Deck"
	deck.mesh = st.commit()
	var mat: StandardMaterial3D = _paint(Color.WHITE)
	mat.roughness = 0.85
	deck.material_override = mat
	return deck


static func _box(st: SurfaceTool, at: Transform3D, size: Vector3, col: Color) -> void:
	for axis: int in range(3):
		for way: float in [-1.0, 1.0]:
			var n: Vector3 = Vector3.ZERO
			n[axis] = way
			var u: Vector3 = Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v: Vector3 = n.cross(u)
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				st.set_normal(at.basis * n)
				st.set_color(col)
				st.add_vertex(at * ((n + u * c.x + v * c.y) * size * 0.5))
