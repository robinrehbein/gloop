class_name Sculpt
extends RefCounted

## Shaping tools for body parts: smooth tubes, and rings joined to a skin.

## Shapes that were already built, by their measures. Only the material differs per creature.
static var _shapes: Dictionary = {}


static func _known(key: Array, mat: Material) -> MeshInstance3D:
	if not _shapes.has(key):
		return null
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _shapes[key]
	mi.material_override = mat
	return mi


static func loft(rings: Array[PackedVector3Array], mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = PartMeshFactory._build_lofted_mesh(rings)
	mi.material_override = mat
	return mi


## A tube along a smooth curve through all points. One radius per point, blended in between;
## ridge adds fine rings as on a horn.
static func tube(points: Array[Vector3], radii: Array[float], mat: Material, sides: int = 10, steps: int = 12, ridge: float = 0.0) -> MeshInstance3D:
	var key: Array = ["tube", points.duplicate(), radii.duplicate(), sides, steps, ridge]
	var known: MeshInstance3D = _known(key, mat)
	if known != null:
		return known
	var rings: Array[PackedVector3Array] = []
	var last: int = points.size() - 1
	for si: int in range(steps + 1):
		var f: float = float(si) / float(steps) * float(last)
		var i: int = mini(int(f), last - 1)
		var k: float = f - float(i)
		var a: Vector3 = points[maxi(i - 1, 0)]
		var d: Vector3 = points[mini(i + 2, last)]
		var at: Vector3 = points[i].cubic_interpolate(points[i + 1], a, d, k)
		var way: Vector3 = (points[i].cubic_interpolate(points[i + 1], a, d, k + 0.02) - points[i].cubic_interpolate(points[i + 1], a, d, k - 0.02)).normalized()
		var right: Vector3 = (Vector3.UP if absf(way.y) < 0.9 else Vector3.BACK).cross(way).normalized()
		var up: Vector3 = way.cross(right)
		var r: float = maxf(0.002, cubic_interpolate(radii[i], radii[i + 1], radii[maxi(i - 1, 0)], radii[mini(i + 2, last)], k))
		if si % 2 == 1:
			r *= 1.0 + ridge
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(sides):
			var ang: float = float(j) / float(sides) * TAU
			ring.append(at + (-right * cos(ang) + up * sin(ang)) * r)
		rings.append(ring)
	var built: MeshInstance3D = loft(rings, mat)
	_shapes[key] = built.mesh
	return built


## A tube that runs into a point.
static func horn(points: Array[Vector3], radius: float, mat: Material, ridge: float = 0.0) -> MeshInstance3D:
	var radii: Array[float] = []
	for i: int in range(points.size()):
		radii.append(radius * (1.0 - pow(float(i) / float(points.size() - 1), 1.6)))
	return tube(points, radii, mat, 10, 12, ridge)


static func ball(at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = PartMeshFactory._sphere(0.1, mat)
	mi.scale = size * 10.0
	mi.position = at
	return mi
