class_name CellMorsels
extends RefCounted

## Shapes of the food: leafy tufts of algae and torn lumps of flesh.

const VARIANTS: int = 3

static var _meshes: Dictionary = {}


static func mesh(plant: bool, variant: int) -> ArrayMesh:
	var key: Vector2i = Vector2i(1 if plant else 0, variant)
	if not _meshes.has(key):
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 40 + variant * 7 + (100 if plant else 0)
		var b: FloraKit.Builder = FloraKit.Builder.new()
		if plant:
			_tuft(b, rng)
		else:
			_lump(b, rng)
		_meshes[key] = b.commit()
	return _meshes[key]


static func _tuft(b: FloraKit.Builder, rng: RandomNumberGenerator) -> void:
	var leaves: int = 6
	for i: int in range(leaves):
		var a: float = float(i) * TAU / float(leaves) + rng.randf_range(-0.25, 0.25)
		var out: Vector3 = Vector3(cos(a), rng.randf_range(0.1, 0.9), sin(a)).normalized()
		var tone: float = rng.randf_range(0.72, 1.12)
		FloraKit._add_drop(b, out * 0.15, out, 0.17, rng.randf_range(0.40, 0.58), Vector3(0.0, 0.10, 0.0), 7, 7,
			Color(0.10, 0.34, 0.10) * tone, Color(0.60, 0.92, 0.26) * tone, 0.0, 0.0)
	CellGarden._ball(b, Vector3.ZERO, Vector3(0.17, 0.15, 0.17), Color(0.10, 0.30, 0.10), Color(0.34, 0.66, 0.20), 0.0, 9, 6)


static func _lump(b: FloraKit.Builder, rng: RandomNumberGenerator) -> void:
	for i: int in range(4):
		var a: float = float(i) * 2.1 + rng.randf_range(-0.4, 0.4)
		var at: Vector3 = Vector3(cos(a), rng.randf_range(-0.3, 0.4), sin(a)) * (0.0 if i == 0 else 0.20)
		var r: float = 0.25 if i == 0 else rng.randf_range(0.11, 0.18)
		var tone: float = rng.randf_range(0.8, 1.15)
		CellGarden._ball(b, at, Vector3(r * rng.randf_range(0.9, 1.2), r * 0.85, r), Color(0.46, 0.08, 0.08) * tone, Color(0.96, 0.36, 0.26) * tone, 0.0, 10, 7)
	CellGarden._ball(b, Vector3(0.05, 0.17, 0.03), Vector3(0.12, 0.09, 0.10), Color(0.95, 0.72, 0.58), Color(1.0, 0.88, 0.76), 0.0, 8, 5)
