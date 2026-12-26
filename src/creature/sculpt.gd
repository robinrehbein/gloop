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
	var right: Vector3 = Vector3.RIGHT
	for si: int in range(steps + 1):
		var f: float = float(si) / float(steps) * float(last)
		var i: int = mini(int(f), last - 1)
		var k: float = f - float(i)
		var a: Vector3 = points[maxi(i - 1, 0)]
		var d: Vector3 = points[mini(i + 2, last)]
		# Timed by distance, so the curve does not overshoot where a short stretch follows a long one.
		var t_b: float = maxf(0.001, points[i].distance_to(points[i + 1]))
		var t_a: float = -a.distance_to(points[i])
		var t_d: float = t_b + points[i + 1].distance_to(d)
		var at: Vector3 = points[i].cubic_interpolate_in_time(points[i + 1], a, d, k, t_b, t_a, t_d)
		var way: Vector3 = (points[i].cubic_interpolate_in_time(points[i + 1], a, d, k + 0.02, t_b, t_a, t_d) - points[i].cubic_interpolate_in_time(points[i + 1], a, d, k - 0.02, t_b, t_a, t_d)).normalized()
		# The ring frame travels along; choosing it anew for each ring would twist the tube.
		if si == 0:
			right = (Vector3.UP if absf(way.y) < 0.9 else Vector3.BACK).cross(way).normalized()
		else:
			right = (right - way * right.dot(way)).normalized()
		var up: Vector3 = way.cross(right)
		var r: float = maxf(0.002, cubic_interpolate_in_time(radii[i], radii[i + 1], radii[maxi(i - 1, 0)], radii[mini(i + 2, last)], k, t_b, t_a, t_d))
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


## Marks a piece as part of an arm or leg: the skin shader then leaves out belly, back and
## flank marks, which would paint a ring on every single piece.
static func limb(piece: MeshInstance3D) -> MeshInstance3D:
	var key: Array = ["limb", piece.mesh]
	if not _shapes.has(key):
		var arrays: Array = piece.mesh.surface_get_arrays(0)
		var tint: PackedColorArray = PackedColorArray()
		tint.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		tint.fill(Color(0.0, 0.0, 0.0, 1.0))
		arrays[Mesh.ARRAY_COLOR] = tint
		var marked: ArrayMesh = ArrayMesh.new()
		marked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_shapes[key] = marked
	piece.mesh = _shapes[key]
	return piece
