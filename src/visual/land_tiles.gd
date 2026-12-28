class_name LandTiles
extends Node3D

## Ground of a large land as a tree of square tiles: fine where the camera is, coarse at the
## horizon. Tiles are built on worker threads; a parent stays visible until all four children
## are ready, so nothing ever flashes or leaves a hole.

const CELLS: int = 32
const LEVELS: int = 6
## A tile splits when the camera is closer than its edge length times this.
const DETAIL: float = 0.95
const KEEP_FRAMES: int = 240

var _height: Callable
var _corner: Vector2
var _size: float
var _mat: Material
var _tiles: Dictionary = {}
var _frame: int = 0
var _last_eye: Vector3 = Vector3.INF
var _waiting: int = 0
var _fine: float = 1.0
var _indices: PackedInt32Array = PackedInt32Array()


class Tile:
	extends RefCounted
	var key: Vector3i
	var node: MeshInstance3D = null
	var mesh: ArrayMesh = null
	var task: int = -1
	var used: int = 0


func setup(height: Callable, center: Vector2, size: float, mat: Material) -> void:
	_height = height
	_corner = center - Vector2.ONE * size * 0.5
	_size = size
	_mat = mat
	_indices = _make_indices()


## Loads everything around a place at once, for the start of a stage and long jumps.
func settle(eye: Vector3) -> void:
	for _pass: int in range(LEVELS + 2):
		_update(eye, 1000)
		if _waiting == 0:
			break
		for key: Vector3i in _tiles:
			var t: Tile = _tiles[key]
			if t.task >= 0:
				WorkerThreadPool.wait_for_task_completion(t.task)
				_adopt(t)
	_update(eye, 1000)


## Like settle, but lets the veil move in between.
func arrive(eye: Vector3) -> void:
	for _pass: int in range(LEVELS + 2):
		_update(eye, 1000)
		if _waiting == 0:
			break
		for key: Vector3i in _tiles.keys():
			var t: Tile = _tiles[key]
			if t.task >= 0:
				await StageBreath.job(t.task)
				_adopt(t)
				await StageBreath.pause()
	_update(eye, 1000)


func follow(eye: Vector3) -> void:
	_frame += 1
	var adopted: int = 0
	if _waiting > 0:
		for key: Vector3i in _tiles:
			var t: Tile = _tiles[key]
			if t.task >= 0 and adopted < 3 and WorkerThreadPool.is_task_completed(t.task):
				WorkerThreadPool.wait_for_task_completion(t.task)
				_adopt(t)
				adopted += 1
	if adopted > 0 or not _last_eye.is_finite() or _last_eye.distance_squared_to(eye) > 16.0:
		_last_eye = eye
		_update(eye, 10)


func _exit_tree() -> void:
	for key: Vector3i in _tiles:
		var t: Tile = _tiles[key]
		if t.task >= 0:
			WorkerThreadPool.wait_for_task_completion(t.task)
			t.task = -1


func _update(eye: Vector3, budget: int) -> void:
	_fine = clampf(Gfx.view(), 0.7, 1.2)
	var shown: Dictionary = {}
	var wanted: Array[Tile] = []
	_visit(Vector3i.ZERO, eye, shown, wanted)
	# The nearest and coarsest gaps close first.
	wanted.sort_custom(func(a: Tile, b: Tile) -> bool: return a.key.z < b.key.z)
	for t: Tile in wanted:
		if _waiting >= budget:
			break
		t.task = WorkerThreadPool.add_task(_build.bind(t), false, "land tile")
		_waiting += 1
	var old: Array[Vector3i] = []
	for key: Vector3i in _tiles:
		var t: Tile = _tiles[key]
		if t.node != null:
			t.node.visible = shown.has(key)
		if t.task < 0 and _frame - t.used > KEEP_FRAMES:
			old.append(key)
	for key: Vector3i in old:
		var t: Tile = _tiles[key]
		if t.node != null:
			t.node.queue_free()
		_tiles.erase(key)


## Marks what to draw. Returns true when the whole square of this tile is covered.
func _visit(key: Vector3i, eye: Vector3, shown: Dictionary, wanted: Array[Tile]) -> bool:
	var edge: float = _size / float(1 << key.z)
	var at: Vector2 = _corner + Vector2(key.x, key.y) * edge
	var t: Tile = _tiles.get(key, null)
	if t == null:
		t = Tile.new()
		t.key = key
		_tiles[key] = t
	t.used = _frame
	if t.node == null and t.task < 0:
		wanted.append(t)
	var dx: float = maxf(maxf(at.x - eye.x, eye.x - at.x - edge), 0.0)
	var dz: float = maxf(maxf(at.y - eye.z, eye.z - at.y - edge), 0.0)
	if key.z < LEVELS and dx * dx + dz * dz < edge * edge * DETAIL * DETAIL * _fine:
		var part: Dictionary = {}
		var whole: bool = true
		for i: int in range(4):
			var child: Vector3i = Vector3i(key.x * 2 + (i & 1), key.y * 2 + (i >> 1), key.z + 1)
			whole = _visit(child, eye, part, wanted) and whole
		if whole:
			shown.merge(part)
			return true
	if t.node == null:
		return false
	shown[key] = true
	return true


func _adopt(t: Tile) -> void:
	t.task = -1
	_waiting -= 1
	t.node = MeshInstance3D.new()
	t.node.mesh = t.mesh
	t.node.material_override = _mat
	var edge: float = _size / float(1 << t.key.z)
	t.node.position = Vector3(_corner.x + float(t.key.x) * edge, 0.0, _corner.y + float(t.key.y) * edge)
	t.node.visible = false
	if t.key.z < LEVELS - 1:
		t.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(t.node)


## Runs on a worker thread.
func _build(t: Tile) -> void:
	var edge: float = _size / float(1 << t.key.z)
	var cell: float = edge / float(CELLS)
	var x0: float = _corner.x + float(t.key.x) * edge
	var z0: float = _corner.y + float(t.key.y) * edge
	var n: int = CELLS + 3
	var h: PackedFloat32Array = PackedFloat32Array()
	h.resize(n * n)
	for iz: int in range(n):
		var z: float = z0 + float(iz - 1) * cell
		for ix: int in range(n):
			h[iz * n + ix] = _height.call(x0 + float(ix - 1) * cell, z)
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	for iz: int in range(CELLS + 1):
		for ix: int in range(CELLS + 1):
			var i: int = (iz + 1) * n + ix + 1
			verts.append(Vector3(float(ix) * cell, h[i], float(iz) * cell))
			normals.append(Vector3(h[i - 1] - h[i + 1], 2.0 * cell, h[i - n] - h[i + n]).normalized())
	# A skirt hides the cracks between tiles of different detail.
	var drop: Vector3 = Vector3.DOWN * (cell * 1.6 + 0.2)
	for side: int in range(4):
		for k: int in range(CELLS + 1):
			var from: int = _rim(side, k)
			verts.append(verts[from] + drop)
			normals.append(normals[from])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	t.mesh = mesh


static func _rim(side: int, k: int) -> int:
	match side:
		0:
			return k
		1:
			return CELLS * (CELLS + 1) + CELLS - k
		2:
			return (CELLS - k) * (CELLS + 1)
		_:
			return k * (CELLS + 1) + CELLS


static func _make_indices() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var row: int = CELLS + 1
	for iz: int in range(CELLS):
		for ix: int in range(CELLS):
			var i: int = iz * row + ix
			out.append_array(PackedInt32Array([i, i + 1, i + row + 1, i, i + row + 1, i + row]))
	for side: int in range(4):
		var low: int = row * row + side * row
		for k: int in range(CELLS):
			var a: int = _rim(side, k)
			var b: int = _rim(side, k + 1)
			out.append_array(PackedInt32Array([a, low + k, low + k + 1, a, low + k + 1, b]))
	return out
