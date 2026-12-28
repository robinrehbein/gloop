class_name CellGarden
extends Node3D

## Grows the floor of the cell world around the swimmer, square by square. All plants of one kind
## in a square share a single draw call.

const SQUARE: float = 26.0
const GROUND: float = -15.0

enum Plant { KELP, BUDS, SPONGE, STONE, VENT, EGGS, STAR }

## Per region: [plant, tries per square, smallest, largest].
const TABLE: Array = [
	[[Plant.STONE, 2, 0.9, 1.9], [Plant.KELP, 1, 0.6, 0.9], [Plant.STAR, 2, 0.8, 1.4]],
	[[Plant.KELP, 13, 0.7, 1.35], [Plant.STONE, 2, 0.8, 1.6], [Plant.BUDS, 1, 0.7, 1.0]],
	[[Plant.BUDS, 7, 0.8, 1.7], [Plant.SPONGE, 4, 0.8, 1.6], [Plant.STAR, 4, 0.9, 1.6], [Plant.STONE, 2, 0.9, 1.7]],
	[[Plant.VENT, 4, 0.9, 1.7], [Plant.STONE, 5, 0.9, 2.2], [Plant.SPONGE, 1, 0.6, 1.0]],
	[[Plant.EGGS, 7, 0.8, 1.7], [Plant.BUDS, 2, 0.7, 1.1], [Plant.STAR, 2, 0.8, 1.3], [Plant.KELP, 1, 0.5, 0.8]],
]
const VARIANTS: int = 3

static var _meshes: Dictionary = {}

var _mat: ShaderMaterial
var _whirl_mat: ShaderMaterial
var _squares: Dictionary = {}
var _here: Vector2i = Vector2i(99999, 99999)
var _span: int = 0
## Mouths of the vents nearby, for bubbles.
var mouths: Array[Vector3] = []


func _init() -> void:
	name = "CellGarden"
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://src/shaders/cell_reef.gdshader")
	_whirl_mat = ShaderMaterial.new()
	_whirl_mat.shader = load("res://src/shaders/cell_whirl.gdshader")


## Builds every square in sight across frames while StageBreath is open.
func fill(at: Vector3, reach: float) -> void:
	var here: Vector2i = Vector2i(floori(at.x / SQUARE), floori(at.z / SQUARE))
	var span: int = ceili(reach / SQUARE)
	if here != _here or span != _span:
		_here = here
		_span = span
		_prune(here, span)
	for dz: int in range(-span, span + 1):
		for dx: int in range(-span, span + 1):
			var key: Vector2i = here + Vector2i(dx, dz)
			if _squares.has(key):
				continue
			var data: Dictionary = _collect_square(key)
			await StageBreath.pause()
			if not is_inside_tree():
				return
			for slot: Vector2i in data["sorted"]:
				mesh(slot.x, slot.y)
				await StageBreath.pause()
				if not is_inside_tree():
					return
			_place_square(key, data)
			await StageBreath.pause()
			if not is_inside_tree():
				return
	_collect_mouths()


func _prune(here: Vector2i, span: int) -> void:
	for key: Vector2i in _squares.keys():
		if maxi(absi(key.x - here.x), absi(key.y - here.y)) > span + 1:
			if _squares[key]["node"] != null:
				(_squares[key]["node"] as Node).queue_free()
			_squares.erase(key)
	_collect_mouths()


## Reach is how far the picture shows, measured on the floor.
func follow(at: Vector3, reach: float, all: bool = false) -> void:
	var here: Vector2i = Vector2i(floori(at.x / SQUARE), floori(at.z / SQUARE))
	var span: int = ceili(reach / SQUARE)
	if here != _here or span != _span:
		_here = here
		_span = span
		_prune(here, span)
	# One square per frame, the nearest first, keeps the swimming smooth.
	var best: Vector2i = Vector2i.ZERO
	var best_d: float = INF
	for dz: int in range(-span, span + 1):
		for dx: int in range(-span, span + 1):
			var key: Vector2i = here + Vector2i(dx, dz)
			if _squares.has(key):
				continue
			if all:
				_grow(key)
			elif float(dx * dx + dz * dz) < best_d:
				best_d = float(dx * dx + dz * dz)
				best = key
	if best_d < INF:
		_grow(best)
	if all or best_d < INF:
		_collect_mouths()


func _collect_mouths() -> void:
	mouths.clear()
	for key: Vector2i in _squares:
		mouths.append_array(_squares[key]["mouths"])


func _grow(key: Vector2i) -> void:
	_place_square(key, _collect_square(key))


func _collect_square(key: Vector2i) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(key) + 11
	var sorted: Dictionary = {}
	var open: Array[Vector3] = []
	for ri: int in range(TABLE.size()):
		for row: Array in TABLE[ri]:
			for _i: int in range(int(row[1])):
				var x: float = (float(key.x) + rng.randf()) * SQUARE
				var z: float = (float(key.y) + rng.randf()) * SQUARE
				var size: float = rng.randf_range(float(row[2]), float(row[3]))
				var yaw: float = rng.randf_range(0.0, TAU)
				var v: int = rng.randi_range(0, VARIANTS - 1)
				var region: Vector2 = CellRegions.at(x, z)
				if int(region.x) != ri or Vector2(x, z).length() > CellRegions.RADIUS + 60.0:
					continue
				size *= lerpf(0.6, 1.0, region.y)
				var slot: Vector2i = Vector2i(int(row[0]), v)
				if not sorted.has(slot):
					sorted[slot] = []
				(sorted[slot] as Array).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), Vector3(x, GROUND, z)))
				if int(row[0]) == Plant.VENT:
					open.append(Vector3(x, GROUND + 4.6 * size, z))
	return {"sorted": sorted, "mouths": open}


func _place_square(key: Vector2i, data: Dictionary) -> void:
	var sorted: Dictionary = data["sorted"]
	var root: Node3D = Node3D.new()
	for slot: Vector2i in sorted:
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh(slot.x, slot.y)
		var list: Array = sorted[slot]
		mm.instance_count = list.size()
		for i: int in range(list.size()):
			mm.set_instance_transform(i, list[i])
		var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.material_override = _mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(inst)
	add_child(root)
	_squares[key] = {"node": root, "mouths": data["mouths"]}


## A turning spiral marks a whirlpool.
func make_whirl(w: Dictionary) -> MeshInstance3D:
	var card: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE * float(w["radius"]) * 2.0
	card.mesh = plane
	card.material_override = _whirl_mat
	card.set_instance_shader_parameter("spin", float(w["spin"]))
	card.position = (w["pos"] as Vector3) + Vector3(0.0, -1.4, 0.0)
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(card)
	return card


# --- Shapes -------------------------------------------------------------------------------------

static func mesh(plant: int, variant: int) -> ArrayMesh:
	var key: Vector2i = Vector2i(plant, variant)
	if not _meshes.has(key):
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = plant * 101 + variant * 13 + 5
		var b: FloraKit.Builder = FloraKit.Builder.new()
		match plant:
			Plant.KELP: _kelp(b, rng, variant)
			Plant.BUDS: _buds(b, rng, variant)
			Plant.SPONGE: _sponge(b, rng, variant)
			Plant.STONE: _stone(b, rng)
			Plant.VENT: _vent(b, rng)
			Plant.EGGS: _eggs(b, rng, variant)
			_: _star(b, rng, variant)
		_meshes[key] = b.commit()
	return _meshes[key]


## Glow sits in the alpha of the colour.
static func _c(r: float, g: float, bl: float, glow: float = 0.0) -> Color:
	return Color(r, g, bl, glow)


static func _ribbon(b: FloraKit.Builder, from: Vector3, up: Vector3, curl: Vector3, length: float, width: float, low: Color, high: Color, sway: float, rows: int = 9) -> void:
	var side: Vector3 = FloraKit._side_of(up)
	var first: int = b.verts.size()
	for r: int in range(rows + 1):
		var t: float = float(r) / float(rows)
		var mid: Vector3 = from + up * (length * t) + curl * (t * t) + side * sin(t * 9.0) * width * 0.35
		var half: float = width * (0.35 + 0.65 * sin(PI * clampf(t * 0.94 + 0.05, 0.0, 1.0))) * (1.0 + 0.22 * sin(t * 26.0))
		var turn: Vector3 = side.rotated(up, t * 1.6)
		var n: Vector3 = up.cross(turn)
		for c: int in range(3):
			var s: float = float(c) - 1.0
			var col: Color = low.lerp(high, t)
			if c == 1:
				col = Color(col.r * 1.25, col.g * 1.2, col.b * 1.1, col.a)
			b.add(mid + turn * (s * half) + n * absf(s) * half * 0.3, (n + Vector3.UP * 0.6).normalized(), col, Vector2(s, t), sway * t, 0.0)
	b.grid(first, rows, 2)


static func _ball(b: FloraKit.Builder, at: Vector3, r: Vector3, low: Color, high: Color, sway: float, segs: int = 10, rings: int = 7) -> void:
	var first: int = b.verts.size()
	for ri: int in range(rings + 1):
		var th: float = float(ri) / float(rings) * PI
		for si: int in range(segs + 1):
			var a: float = float(si) / float(segs) * TAU
			var d: Vector3 = Vector3(cos(a) * sin(th), -cos(th), sin(a) * sin(th))
			b.add(at + d * r, (d / r).normalized(), low.lerp(high, d.y * 0.5 + 0.5), Vector2.ZERO, sway, 0.0)
	b.grid(first, rings, segs)


static func _kelp(b: FloraKit.Builder, rng: RandomNumberGenerator, v: int) -> void:
	var low: Color = [_c(0.04, 0.20, 0.15), _c(0.06, 0.22, 0.10), _c(0.10, 0.18, 0.08)][v]
	var high: Color = [_c(0.18, 0.62, 0.42, 0.10), _c(0.38, 0.66, 0.24, 0.10), _c(0.60, 0.56, 0.20, 0.08)][v]
	for i: int in range(6):
		var a: float = float(i) * TAU / 6.0 + rng.randf_range(-0.4, 0.4)
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
		var length: float = rng.randf_range(5.0, 9.6)
		_ribbon(b, out * rng.randf_range(0.1, 0.7), (Vector3.UP + out * 0.12).normalized(), out * rng.randf_range(0.8, 2.6), length, rng.randf_range(0.30, 0.52), low, high, 0.75)
	_ball(b, Vector3(0.0, 0.1, 0.0), Vector3(0.9, 0.5, 0.9), _c(0.06, 0.12, 0.12), _c(0.14, 0.26, 0.20), 0.0)


static func _buds(b: FloraKit.Builder, rng: RandomNumberGenerator, v: int) -> void:
	var stem: Color = [_c(0.50, 0.16, 0.34), _c(0.62, 0.28, 0.12), _c(0.22, 0.20, 0.52)][v]
	var tip: Color = [_c(1.0, 0.50, 0.62, 0.30), _c(1.0, 0.74, 0.34, 0.30), _c(0.60, 0.62, 1.0, 0.30)][v]
	for i: int in range(9):
		var a: float = float(i) * 2.4
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a)) * sqrt(float(i) / 9.0)
		var high: float = rng.randf_range(1.6, 3.6) * (1.15 - out.length() * 0.5)
		var pts: PackedVector3Array = PackedVector3Array()
		for k: int in range(5):
			var t: float = float(k) / 4.0
			pts.append(out * (0.5 + t * t * 1.5) + Vector3(0.0, high * t, 0.0))
		FloraKit._add_tube(b, pts, PackedFloat32Array([0.20, 0.15, 0.13, 0.12, 0.14]), 6, FloraKit._shade(stem, 0.6), stem, 0.0, 0.16, 0.0)
		var r: float = rng.randf_range(0.30, 0.52)
		_ball(b, pts[4] + Vector3(0.0, r * 0.6, 0.0), Vector3(r, r * 1.15, r), stem, tip, 0.16)


static func _sponge(b: FloraKit.Builder, rng: RandomNumberGenerator, v: int) -> void:
	var body: Color = [_c(0.46, 0.22, 0.58), _c(0.70, 0.50, 0.16), _c(0.14, 0.46, 0.50)][v]
	var lip: Color = [_c(0.88, 0.60, 0.94, 0.12), _c(1.0, 0.86, 0.46, 0.12), _c(0.52, 0.90, 0.84, 0.12)][v]
	for i: int in range(5):
		var a: float = float(i) * TAU / 5.0 + rng.randf_range(-0.3, 0.3)
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a)) * (0.0 if i == 0 else rng.randf_range(0.7, 1.1))
		var high: float = rng.randf_range(1.4, 3.8)
		var r: float = rng.randf_range(0.34, 0.56)
		var pts: PackedVector3Array = PackedVector3Array([out, out * 1.15 + Vector3(0, high * 0.4, 0), out * 1.4 + Vector3(0, high * 0.8, 0), out * 1.5 + Vector3(0, high, 0), out * 1.5 + Vector3(0, high * 0.97, 0), out * 1.4 + Vector3(0, high * 0.6, 0)])
		FloraKit._add_tube(b, pts, PackedFloat32Array([r * 0.7, r * 0.8, r * 1.05, r * 1.25, r * 0.9, r * 0.5]), 9, FloraKit._shade(body, 0.7), lip, 0.0, 0.05, 0.0)


static func _stone(b: FloraKit.Builder, rng: RandomNumberGenerator) -> void:
	for i: int in range(3):
		var a: float = float(i) * 2.2
		var k: float = 1.6 if i == 0 else rng.randf_range(0.7, 1.1)
		FloraKit._add_stone(b, rng, Vector3(cos(a), 0.0, sin(a)) * (0.0 if i == 0 else 1.7) + Vector3(0, k * 0.4, 0), Vector3(k * 1.1, k * 0.8, k), Vector3.ZERO, 14, 9)
	for i: int in range(b.colors.size()):
		var moss: float = clampf(b.normals[i].y * 1.4 - 0.2, 0.0, 1.0)
		var f: float = b.colors[i].r
		var c: Color = _c(0.13, 0.20, 0.25).lerp(_c(0.22, 0.44, 0.34), moss)
		b.colors[i] = Color(c.r * f, c.g * f, c.b * f, 0.0)


static func _vent(b: FloraKit.Builder, rng: RandomNumberGenerator) -> void:
	for i: int in range(3):
		var a: float = float(i) * 2.1 + rng.randf()
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a)) * (0.0 if i == 0 else 1.4)
		var high: float = 4.4 if i == 0 else rng.randf_range(1.8, 3.0)
		var pts: PackedVector3Array = PackedVector3Array()
		var rad: PackedFloat32Array = PackedFloat32Array()
		for k: int in range(8):
			var t: float = float(k) / 7.0
			pts.append(out + Vector3(sin(t * 3.0 + a) * 0.22, high * t, cos(t * 2.6 + a) * 0.22))
			rad.append((1.15 - t * 0.72 + 0.10 * sin(t * 21.0)) * (1.0 if i == 0 else 0.66))
		FloraKit._add_tube(b, pts, rad, 10, _c(0.12, 0.10, 0.12), _c(0.36, 0.22, 0.18), 0.0, 0.0, 0.0, 0.10)
		var r: float = rad[7]
		_ball(b, pts[7], Vector3(r * 0.86, 0.22, r * 0.86), _c(0.9, 0.24, 0.04, 0.5), _c(1.0, 0.62, 0.18, 0.95), 0.0, 9, 5)


static func _eggs(b: FloraKit.Builder, rng: RandomNumberGenerator, v: int) -> void:
	var skin: Color = [_c(0.62, 0.78, 0.84, 0.10), _c(0.82, 0.70, 0.62, 0.10), _c(0.68, 0.66, 0.90, 0.10)][v]
	for i: int in range(8):
		var a: float = float(i) * 2.4
		var r: float = rng.randf_range(0.42, 0.80)
		var at: Vector3 = Vector3(cos(a), 0.0, sin(a)) * (sqrt(float(i)) * 0.62) + Vector3(0.0, r * 0.7 + (0.5 if i < 3 else 0.0), 0.0)
		_ball(b, at, Vector3(r, r * 1.12, r), FloraKit._shade(skin, 0.55), skin, 0.02)
		_ball(b, at + Vector3(0.0, r * 0.75, 0.0), Vector3(r * 0.42, r * 0.44, r * 0.42), _c(0.9, 0.5, 0.2, 0.2), _c(1.0, 0.76, 0.36, 0.45), 0.02, 8, 5)


static func _star(b: FloraKit.Builder, rng: RandomNumberGenerator, v: int) -> void:
	var low: Color = [_c(0.12, 0.40, 0.44), _c(0.52, 0.16, 0.30), _c(0.50, 0.34, 0.14)][v]
	var high: Color = [_c(0.50, 0.94, 0.82, 0.28), _c(1.0, 0.54, 0.60, 0.28), _c(1.0, 0.82, 0.44, 0.28)][v]
	_ball(b, Vector3(0.0, 0.3, 0.0), Vector3(0.62, 0.46, 0.62), low, high, 0.0)
	for i: int in range(14):
		var a: float = float(i) * TAU / 14.0
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
		var long: float = rng.randf_range(1.0, 1.5)
		var pts: PackedVector3Array = PackedVector3Array([out * 0.45 + Vector3(0, 0.45, 0), out * (0.45 + long * 0.4) + Vector3(0, 0.95, 0), out * (0.5 + long * 0.8) + Vector3(0, 1.1, 0), out * (0.5 + long) + Vector3(0, 0.85, 0)])
		FloraKit._add_tube(b, pts, PackedFloat32Array([0.12, 0.10, 0.08, 0.10]), 5, low, high, 0.0, 0.22, 0.0)
