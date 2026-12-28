class_name WildFlora
extends Node3D

## Plants the continent around the camera, cell by cell and always the same way. A worker thread
## rolls the dice; the main thread only hands finished buffers to MultiMeshes.

const CELL: float = 64.0
const NEAR: float = 72.0
const MIDDLE: float = 200.0
const FAR: float = 520.0
const SMALL_RANGE: float = 62.0
const KEEP: float = 1.25
const K = WildKit.Kind

## Tall plants of a biome: [kind, variants, weight, smallest, largest, trunk radius, height].
## step is the planting grid in metres, wood the share of ground under trees.
const TALL: Dictionary = {
	Land.FOREST: {"step": 6.0, "wood": 0.52, "of": [[K.LEAF, [0, 1, 2, 3], 10.0, 0.95, 1.75, 0.45, 3.0], [K.LEAF, [4, 5], 0.7, 0.9, 1.5, 0.45, 3.0], [K.ROCK, [0, 1, 2, 3], 0.8, 0.5, 1.6, 1.0, 1.2]]},
	Land.RIDGE: {"step": 8.0, "wood": 0.34, "of": [[K.ROCK, [0, 1, 2, 3], 6.0, 0.7, 3.4, 1.0, 1.2], [K.FIR, [0, 2], 5.0, 0.6, 1.0, 0.30, 5.0]]},
	Land.STEPPE: {"step": 11.0, "wood": 0.36, "of": [[K.ACACIA, [0, 1, 2], 10.0, 1.0, 1.9, 0.30, 4.0], [K.ROCK, [0, 1], 1.6, 0.6, 1.9, 1.0, 1.2]]},
	Land.JUNGLE: {"step": 6.6, "wood": 0.86, "of": [[K.GIANT, [0, 1], 2.6, 0.85, 1.5, 0.85, 13.0], [K.LEAF, [1, 3, 4], 5.0, 1.1, 2.0, 0.45, 3.0], [K.PALM, [0, 1, 2], 2.0, 0.8, 1.3, 0.26, 3.5], [K.LIGHTCAP, [0, 1, 2, 3], 1.2, 0.8, 2.4, 0.32, 2.0]]},
	Land.CANYON: {"step": 8.5, "wood": 0.46, "of": [[K.SUCCULENT, [0, 1, 2], 7.0, 0.8, 2.1, 0.55, 2.6], [K.ROCK, [0, 1, 2, 3], 3.0, 0.6, 2.6, 1.0, 1.2]]},
	Land.SNOW: {"step": 7.5, "wood": 0.48, "of": [[K.FIR, [0, 1, 2], 9.0, 0.7, 1.35, 0.30, 5.0], [K.ROCK, [0, 1, 2, 3], 2.4, 0.7, 2.8, 1.0, 1.2]]},
	Land.ASH: {"step": 11.0, "wood": 0.30, "of": [[K.EMBER, [0, 1, 2], 7.0, 0.9, 1.8, 0.34, 3.5], [K.ROCK, [0, 1, 2, 3], 4.0, 0.6, 2.8, 1.0, 1.2]]},
	Land.SWAMP: {"step": 7.5, "wood": 0.60, "of": [[K.STILT, [0, 1], 6.0, 0.8, 1.5, 0.9, 4.0], [K.LIGHTCAP, [0, 2], 3.0, 0.9, 2.6, 0.32, 2.0]]},
	Land.CRYSTAL: {"step": 8.0, "wood": 0.62, "of": [[K.CRYSTAL, [0, 1, 2, 3], 7.0, 1.2, 7.5, 0.42, 1.5], [K.FIR, [2], 1.6, 0.7, 1.2, 0.30, 4.0], [K.ROCK, [0, 1, 2], 1.6, 0.6, 1.8, 1.0, 1.2]]},
	Land.GROVE: {"step": 7.0, "wood": 0.62, "of": [[K.LIGHTCAP, [0, 1, 2, 3], 8.0, 0.9, 3.6, 0.32, 2.0], [K.LEAF, [4], 1.6, 0.9, 1.5, 0.45, 3.0], [K.ROCK, [0, 1, 2], 0.8, 0.5, 1.6, 1.0, 1.2]]},
	Land.BEACH: {"step": 8.0, "wood": 0.26, "of": [[K.PALM, [0, 1, 2], 10.0, 0.6, 1.45, 0.26, 3.5], [K.ROCK, [0, 1, 2, 3], 1.0, 0.5, 1.6, 1.0, 1.2]]},
}
## Undergrowth: [kind, variants, weight, smallest, largest], share = how much of a 3.4 m grid.
const SMALL: Dictionary = {
	Land.FOREST: [0.30, [[K.FERN, [0, 1, 2], 4.0, 0.7, 1.4], [K.SHRUB, [0, 1, 2], 2.0, 0.6, 1.2], [K.BLOOM, [0, 1, 2, 3], 3.0, 0.8, 1.4]]],
	Land.RIDGE: [0.10, [[K.SHRUB, [2], 2.0, 0.4, 0.8], [K.BLOOM, [0, 2], 3.0, 0.7, 1.1]]],
	Land.STEPPE: [0.13, [[K.BLOOM, [1, 3], 4.0, 0.9, 1.6], [K.REED, [0, 1, 2], 3.0, 0.5, 0.9]]],
	Land.JUNGLE: [0.62, [[K.FERN, [0, 1, 2], 7.0, 1.0, 2.6], [K.SHRUB, [0, 1], 3.0, 0.8, 1.6], [K.BLOOM, [0, 1, 2, 3], 1.5, 1.0, 1.8]]],
	Land.CANYON: [0.14, [[K.SUCCULENT, [1, 2], 4.0, 0.18, 0.40], [K.BLOOM, [1], 1.0, 0.7, 1.0]]],
	Land.SNOW: [0.07, [[K.CRYSTAL, [0, 1], 1.0, 0.3, 0.7]]],
	Land.ASH: [0.05, [[K.CRYSTAL, [3], 1.0, 0.25, 0.7]]],
	Land.SWAMP: [0.36, [[K.REED, [0, 1, 2], 5.0, 0.8, 1.4], [K.FERN, [1, 2], 3.0, 0.8, 1.5], [K.LIGHTCAP, [0, 1, 2, 3], 1.6, 0.20, 0.50]]],
	Land.CRYSTAL: [0.30, [[K.CRYSTAL, [0, 1, 2, 3], 3.0, 0.25, 0.8], [K.BLOOM, [0, 2], 4.0, 0.8, 1.3]]],
	Land.GROVE: [0.34, [[K.LIGHTCAP, [0, 1, 2, 3], 4.0, 0.15, 0.45], [K.FERN, [0, 1, 2], 4.0, 0.7, 1.5], [K.BLOOM, [0, 2], 2.0, 0.9, 1.5]]],
	Land.BEACH: [0.02, [[K.FERN, [0], 1.0, 0.6, 1.0]]],
}


## Ids of Continent biomes, in the order of make_continent.py.
class Land:
	const BEACH: int = 0
	const LAGOON: int = 1
	const FOREST: int = 2
	const GROVE: int = 3
	const RIDGE: int = 4
	const STEPPE: int = 5
	const JUNGLE: int = 6
	const CANYON: int = 7
	const SNOW: int = 8
	const ASH: int = 9
	const SWAMP: int = 10
	const CRYSTAL: int = 11


class Plot:
	extends RefCounted
	var key: Vector2i
	var task: int = -1
	var node: Node3D = null
	var small: Node3D = null
	## Vector2i(kind, variant) -> PackedFloat32Array of 3x4 transforms
	var tall_of: Dictionary = {}
	var small_of: Dictionary = {}
	var solid: Array[Vector4] = []
	var low: float = 0.0
	var high: float = 0.0


var _plots: Dictionary = {}
var _clear: Array[Vector3] = []
var _noise: FastNoiseLite = FastNoiseLite.new()
var _last: Vector2 = Vector2.INF
var _busy: int = 0


## clear: x, z and radius of places where nothing may grow, such as nests and wonders.
func setup(clear: Array[Vector3]) -> void:
	_clear = clear
	_noise.seed = 515
	_noise.frequency = 0.011
	_noise.fractal_octaves = 3
	# Meshes are built here because threads must not race for the shared cache.
	for kind: int in WildKit.VARIANTS:
		for v: int in range(int(WildKit.VARIANTS[kind])):
			for level: int in range(3 if kind < K.ROCK else 1):
				WildKit.mesh(kind, v, level)
				await StageBreath.pause()


func settle(eye: Vector3) -> void:
	_want(eye, 10000)
	for key: Vector2i in _plots:
		var p: Plot = _plots[key]
		if p.task >= 0:
			WorkerThreadPool.wait_for_task_completion(p.task)
			_adopt(p)


## Like settle, but lets the veil move in between.
func arrive(eye: Vector3) -> void:
	_want(eye, 10000)
	for key: Vector2i in _plots.keys():
		var p: Plot = _plots[key]
		if p.task >= 0:
			await StageBreath.job(p.task)
			_adopt(p)
			await StageBreath.pause()


func follow(eye: Vector3) -> void:
	var adopted: int = 0
	if _busy > 0:
		for key: Vector2i in _plots:
			var p: Plot = _plots[key]
			if p.task >= 0 and WorkerThreadPool.is_task_completed(p.task):
				WorkerThreadPool.wait_for_task_completion(p.task)
				_adopt(p)
				adopted += 1
				if adopted >= 2:
					break
	var here: Vector2 = Vector2(eye.x, eye.z)
	if adopted > 0 or not _last.is_finite() or _last.distance_squared_to(here) > 36.0:
		_last = here
		_want(eye, 6)


## Trunks and boulders near a place, in the same form as the ones of the home island.
func solids_near(x: float, z: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var base: Vector2i = Vector2i(floori(x / CELL), floori(z / CELL))
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			# Only cells whose edge is within reach.
			if absf(x - (float(base.x + dx) + 0.5) * CELL) > CELL * 0.5 + 5.0 or absf(z - (float(base.y + dz) + 0.5) * CELL) > CELL * 0.5 + 5.0:
				continue
			var p: Plot = _plots.get(base + Vector2i(dx, dz), null)
			if p != null and p.node != null:
				out.append_array(p.solid)
	return out


## Drops everything so that the next settle() plants with the current reach.
func clear() -> void:
	_exit_tree()
	_busy = 0
	for key: Vector2i in _plots:
		var p: Plot = _plots[key]
		if p.node != null:
			p.node.queue_free()
	_plots.clear()


func _exit_tree() -> void:
	for key: Vector2i in _plots:
		var p: Plot = _plots[key]
		if p.task >= 0:
			WorkerThreadPool.wait_for_task_completion(p.task)
			p.task = -1


func _want(eye: Vector3, budget: int) -> void:
	var far: float = FAR * Gfx.view()
	var span: int = ceili(far / CELL)
	var base: Vector2i = Vector2i(floori(eye.x / CELL), floori(eye.z / CELL))
	var here: Vector2 = Vector2(eye.x, eye.z)
	var missing: Array[Vector2i] = []
	for dz: int in range(-span, span + 1):
		for dx: int in range(-span, span + 1):
			var key: Vector2i = base + Vector2i(dx, dz)
			if not _plots.has(key) and _middle(key).distance_to(here) < far and _on_land(key):
				missing.append(key)
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _middle(a).distance_squared_to(here) < _middle(b).distance_squared_to(here))
	for key: Vector2i in missing:
		if _busy >= budget:
			break
		var p: Plot = Plot.new()
		p.key = key
		_plots[key] = p
		p.task = WorkerThreadPool.add_task(_plant.bind(p), false, "wild flora")
		_busy += 1
	var gone: Array[Vector2i] = []
	for key: Vector2i in _plots:
		var p: Plot = _plots[key]
		if p.task >= 0:
			continue
		var d: float = _middle(key).distance_to(here)
		if d > far * KEEP:
			gone.append(key)
		elif d < SMALL_RANGE + CELL and p.small == null:
			_add_small(p)
		elif d > SMALL_RANGE + CELL * 1.8 and p.small != null:
			p.small.queue_free()
			p.small = null
	for key: Vector2i in gone:
		(_plots[key] as Plot).node.queue_free()
		_plots.erase(key)


static func _middle(key: Vector2i) -> Vector2:
	return (Vector2(key) + Vector2(0.5, 0.5)) * CELL


static func _on_land(key: Vector2i) -> bool:
	for c: Vector2 in [Vector2(0.5, 0.5), Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.1, 0.9), Vector2(0.9, 0.9)]:
		var at: Vector2 = (Vector2(key) + c) * CELL
		if Continent.height(at.x, at.y) > 0.4:
			return true
	return false


## Runs on a worker thread.
func _plant(p: Plot) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(p.key) + 77
	var from: Vector2 = Vector2(p.key) * CELL
	var mid: Vector2 = _middle(p.key)
	p.low = INF
	p.high = -INF
	for iz: int in range(5):
		for ix: int in range(5):
			var h: float = Continent.height(from.x + float(ix) * CELL * 0.25, from.y + float(iz) * CELL * 0.25)
			p.low = minf(p.low, h)
			p.high = maxf(p.high, h)
	var lead: int = Continent.biome(mid.x, mid.y)
	var step: float = float((TALL.get(lead, TALL[Land.FOREST]) as Dictionary)["step"])
	var side: int = int(CELL / step)
	for i: int in range(side * side):
		var at: Vector2 = from + (Vector2(i % side, i / side) + Vector2(rng.randf_range(0.05, 0.95), rng.randf_range(0.05, 0.95))) * (CELL / float(side))
		var roll: float = rng.randf()
		var pick: float = rng.randf()
		var grown: float = rng.randf()
		var turn: float = rng.randf_range(0.0, TAU)
		var which: int = rng.randi()
		var kind: int = Continent.biome(at.x, at.y)
		if not TALL.has(kind):
			continue
		var h: float = Continent.height(at.x, at.y)
		if h < (0.95 if kind == Land.BEACH else (-0.1 if kind == Land.SWAMP else 1.0)) or not _is_free(at, 1.5):
			continue
		var spec: Dictionary = TALL[kind]
		# Woods and clearings instead of an even orchard.
		var wood: float = float(spec["wood"])
		var gather: float = clampf(0.5 + _noise.get_noise_2d(at.x, at.y) * 1.9, 0.0, 1.0)
		if roll > wood * smoothstep(0.25, 0.75, gather + wood * 0.35) * 1.25:
			continue
		var row: Array = _choose(spec["of"], pick)
		var steep: float = _slope(at)
		if steep > (1.6 if int(row[0]) == K.ROCK else 0.75):
			continue
		var s: float = lerpf(float(row[3]), float(row[4]), grown * grown)
		var v: int = (row[1] as Array)[which % (row[1] as Array).size()]
		_put(p.tall_of, Vector2i(int(row[0]), v), at - mid, h - 0.12 * s - steep * 0.35 * s + (0.22 * s if int(row[0]) == K.ROCK else 0.0), turn, s)
		p.solid.append(Vector4(at.x, at.y, float(row[5]) * s, h + float(row[6]) * s))
	side = int(CELL / 3.4)
	for i: int in range(side * side):
		var at: Vector2 = from + (Vector2(i % side, i / side) + Vector2(rng.randf(), rng.randf())) * (CELL / float(side))
		var roll: float = rng.randf()
		var pick: float = rng.randf()
		var grown: float = rng.randf()
		var turn: float = rng.randf_range(0.0, TAU)
		var which: int = rng.randi()
		var kind: int = Continent.biome(at.x, at.y)
		if not SMALL.has(kind) or roll > float(SMALL[kind][0]) * (0.4 + 1.2 * clampf(0.5 + _noise.get_noise_2d(at.x * 2.3 + 400.0, at.y * 2.3) * 1.8, 0.0, 1.0)):
			continue
		var h: float = Continent.height(at.x, at.y)
		if h < (0.05 if kind == Land.SWAMP else 0.95) or not _is_free(at, 0.0) or _slope(at) > 0.8:
			continue
		var row: Array = _choose(SMALL[kind][1], pick)
		var v: int = (row[1] as Array)[which % (row[1] as Array).size()]
		_put(p.small_of, Vector2i(int(row[0]), v), at - mid, h - 0.05, turn, lerpf(float(row[3]), float(row[4]), grown))


## The cape was planted by hand and keeps its own trees.
func _is_free(at: Vector2, room: float) -> bool:
	if at.length_squared() < 112.0 * 112.0:
		return false
	for c: Vector3 in _clear:
		if Vector2(c.x, c.y).distance_squared_to(at) < (c.z + room) * (c.z + room):
			return false
	return true


static func _slope(at: Vector2) -> float:
	return Vector2(Continent.height(at.x + 1.3, at.y) - Continent.height(at.x - 1.3, at.y), Continent.height(at.x, at.y + 1.3) - Continent.height(at.x, at.y - 1.3)).length() / 2.6


static func _choose(rows: Array, pick: float) -> Array:
	var total: float = 0.0
	for row: Array in rows:
		total += float(row[2])
	var left: float = pick * total
	for row: Array in rows:
		left -= float(row[2])
		if left <= 0.0:
			return row
	return rows[rows.size() - 1]


static func _put(into: Dictionary, key: Vector2i, at: Vector2, h: float, turn: float, s: float) -> void:
	var c: float = cos(turn) * s
	var n: float = sin(turn) * s
	var row: PackedFloat32Array = into.get(key, PackedFloat32Array())
	row.append_array(PackedFloat32Array([c, 0.0, n, at.x, 0.0, s, 0.0, h, -n, 0.0, c, at.y]))
	into[key] = row


func _adopt(p: Plot) -> void:
	p.task = -1
	_busy -= 1
	p.node = Node3D.new()
	var mid: Vector2 = _middle(p.key)
	p.node.position = Vector3(mid.x, 0.0, mid.y)
	add_child(p.node)
	var near: float = NEAR * Gfx.view()
	var middle: float = MIDDLE * Gfx.view()
	var far: float = FAR * Gfx.view()
	for key: Vector2i in p.tall_of:
		var levels: Array = [[0, 0.0, near], [1, near, middle], [2, middle, far + CELL]]
		if key.x == K.ROCK:
			levels = [[0, 0.0, middle]]
		for l: Array in levels:
			_add_batch(p, p.node, key, p.tall_of[key], int(l[0]), float(l[1]), float(l[2]), int(l[0]) == 0)


func _add_small(p: Plot) -> void:
	p.small = Node3D.new()
	p.node.add_child(p.small)
	for key: Vector2i in p.small_of:
		_add_batch(p, p.small, key, p.small_of[key], 0, 0.0, SMALL_RANGE + CELL * 0.45, false)


func _add_batch(p: Plot, parent: Node3D, key: Vector2i, rows: PackedFloat32Array, level: int, from: float, to: float, shadows: bool) -> void:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = WildKit.mesh(key.x, key.y, level)
	mm.instance_count = rows.size() / 12
	mm.buffer = rows
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = WildKit.material(key.x)
	if not shadows:
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visibility_range_begin = from
	inst.visibility_range_end = to
	# Same box for all levels of a cell, so one takes over exactly where the other ends.
	inst.custom_aabb = AABB(Vector3(-CELL * 0.55, p.low - 2.0, -CELL * 0.55), Vector3(CELL * 1.1, p.high - p.low + 22.0, CELL * 1.1))
	parent.add_child(inst)
