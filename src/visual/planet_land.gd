class_name PlanetLand
extends RefCounted
## Knows where the land is on a planet drawn by planet_world.gdshader, so that things can stand on it.
## height() repeats the shader's noise step by step; change both together.

## The highest sea any kind of world has. Judging by it keeps a spot dry through all terraforming.
const HIGH_SEA: float = 0.50

static var _tree: ArrayMesh = null
static var _peak: ArrayMesh = null


static func seed_of(p: Dictionary) -> Vector3:
	var roll: int = absi(hash(str(p.get("name", "")) + str(p.get("orbit_r", 0.0))))
	return Vector3(roll % 97, (roll / 97) % 89, (roll / 8633) % 83) * 0.73


## Height above the highest sea, below zero is water. `dir` is in the planet's own space.
static func height(dir: Vector3, seed: Vector3) -> float:
	var p: Vector3 = dir.normalized() * 1.45 + seed + Vector3.ONE * 20.0
	var bend: float = _noise(p * 1.4 + Vector3.ONE * 7.0)
	var ridge: float = 1.0 - absf(_noise(p * 2.7 + Vector3.ONE * bend) * 2.0 - 1.0)
	var h: float = _noise(p + Vector3.ONE * bend * 0.9) * 0.62 + ridge * 0.17 + _noise(p * 6.5) * 0.15 + _noise(p * 15.0) * 0.06
	return h - lerpf(0.22, 0.74, HIGH_SEA)


## The nearest dry, ice-free place to `want` that keeps `gap` (radians) from all in `taken`.
static func dry_spot(want: Vector3, seed: Vector3, taken: Array[Vector3], gap: float, reach: float = 0.07) -> Vector3:
	want = want.normalized()
	var side: Vector3 = want.cross(Vector3.RIGHT if absf(want.y) > 0.9 else Vector3.UP).normalized()
	var front: Vector3 = want.cross(side)
	for i: int in range(420):
		var away: float = acos(1.0 - 2.0 * float(i) / 420.0)
		var turn: float = float(i) * 2.39996
		var dir: Vector3 = want * cos(away) + (side * cos(turn) + front * sin(turn)) * sin(away)
		if absf(dir.y) > 0.56 or height(dir, seed) < 0.03:
			continue
		var free: bool = true
		for other: Vector3 in taken:
			free = free and dir.angle_to(other) >= gap
		# The ground around it must be dry too, or half the house stands in the sea.
		for step: Vector3 in [side, -side, front, -front]:
			free = free and height(dir + step * reach, seed) > 0.008
		if free:
			return dir
	return want


## Trees in groves on the green parts of the land, one draw call for all of them.
static func forest(seed: Vector3, groves: int, radius: float, leaf: Color, taken: Array[Vector3]) -> MultiMeshInstance3D:
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = hash(seed)
	var spots: Array[Transform3D] = []
	var tints: Array[Color] = []
	var hearts: Array[Vector3] = taken.duplicate()
	for g: int in range(groves):
		# Golden spiral from pole to pole, so few groves already show from every side.
		var y: float = 0.55 - 1.10 * fposmod(float(g) * 0.618, 1.0)
		var turn: float = float(g) * 2.39996
		var heart: Vector3 = dry_spot(Vector3(cos(turn) * sqrt(1.0 - y * y), y, sin(turn) * sqrt(1.0 - y * y)), seed, hearts, 0.17, 0.03)
		if height(heart, seed) < 0.0:
			continue
		hearts.append(heart)
		var shade: Color = leaf.lerp(Color(0.86, 0.36, 0.20) if g % 5 == 3 else leaf.darkened(0.25), dice.randf_range(0.1, 0.7))
		for t: int in range(12):
			var off: Vector3 = Vector3(dice.randfn(), dice.randfn(), dice.randfn()) * 0.055
			var at: Vector3 = (heart + off).normalized()
			if height(at, seed) < 0.02:
				continue
			spots.append(standing(at, radius, dice.randf() * TAU, Vector3.ONE * dice.randf_range(0.30, 0.52)))
			tints.append(shade.lerp(Color.WHITE, dice.randf() * 0.12))
	return crowd("PlanetForest", tree_mesh(), spots, tints)


## Upright on the ball at `dir`, turned by `yaw` around its own axis.
static func standing(dir: Vector3, radius: float, yaw: float, size: Vector3) -> Transform3D:
	var side: Vector3 = (Vector3.RIGHT if absf(dir.y) > 0.92 else Vector3.UP).cross(dir).normalized()
	return Transform3D(Basis(side, dir, side.cross(dir)).rotated(dir, yaw).scaled_local(size), dir * radius)


static func crowd(title: String, mesh: Mesh, spots: Array[Transform3D], tints: Array[Color]) -> MultiMeshInstance3D:
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	many.instance_count = spots.size()
	for i: int in range(spots.size()):
		many.set_instance_transform(i, spots[i])
		many.set_instance_color(i, tints[i])
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## A craggy toy peak, one unit tall: ribs run down from the tip, snow on top, grass at the foot.
static func peak_mesh() -> ArrayMesh:
	if _peak != null:
		return _peak
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES: int = 14
	const RINGS: int = 7
	for ring: int in range(RINGS):
		for side: int in range(SIDES):
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var p: Vector3 = _peak_point((side + corner.x) % SIDES, SIDES, float(ring + corner.y) / float(RINGS))
				var rib: float = 0.5 + 0.5 * cos(float((side + corner.x) % SIDES) * PI)
				var tone: Color = Color(0.33, 0.29, 0.27).lerp(Color(0.47, 0.41, 0.36), rib)
				tone = tone.lerp(Color(0.30, 0.46, 0.20), 1.0 - smoothstep(0.04, 0.30, p.y + rib * 0.06))
				tone = tone.lerp(Color(0.90, 0.94, 0.97), smoothstep(0.66, 0.78, p.y + rib * 0.10))
				tool.set_color(tone)
				tool.set_smooth_group(0)
				tool.add_vertex(p)
	tool.index()
	tool.generate_normals()
	tool.set_material(_toy_material())
	_peak = tool.commit()
	return _peak


static func _peak_point(side: int, sides: int, up: float) -> Vector3:
	var turn: float = float(side) / float(sides) * TAU
	var rib: float = 1.0 if side % 2 == 0 else 0.80
	# A lower shoulder beside the summit keeps it from looking like a tent.
	var shoulder: float = maxf(0.0, cos(turn - 0.9)) * smoothstep(0.75, 0.35, up) * 0.24
	var wide: float = 0.60 * (pow(1.0 - up, 0.85) * lerpf(rib, 1.0, up * up) + shoulder) + 0.035 * (1.0 - up)
	wide *= 1.0 + 0.10 * sin(turn * 3.0 + up * 9.0) * (1.0 - up)
	return Vector3(cos(turn) * wide, up + 0.05 * sin(turn * 5.0) * sin(up * PI), sin(turn) * wide)


## A round toy tree, one unit tall: trunk and three leaf balls, light on top and dark below.
static func tree_mesh() -> ArrayMesh:
	if _tree != null:
		return _tree
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var balls: Array = [
		[Vector3(0.0, 0.22, 0.0), Vector3(0.07, 0.26, 0.07), Color(0.62, 0.42, 0.30)],
		[Vector3(0.16, 0.52, 0.06), Vector3(0.25, 0.21, 0.25), Color(0.72, 0.72, 0.72)],
		[Vector3(-0.15, 0.56, -0.06), Vector3(0.26, 0.23, 0.26), Color(0.84, 0.84, 0.84)],
		[Vector3(0.0, 0.76, 0.02), Vector3(0.24, 0.24, 0.24), Color.WHITE],
	]
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 8
	ball.rings = 4
	var shape: Array = ball.get_mesh_arrays()
	for info: Array in balls:
		for i: int in shape[Mesh.ARRAY_INDEX]:
			var p: Vector3 = shape[Mesh.ARRAY_VERTEX][i]
			tool.set_color((info[2] as Color) * lerpf(0.62, 1.0, p.y * 0.5 + 0.5))
			tool.set_normal((p / (info[1] as Vector3)).normalized())
			tool.add_vertex((info[0] as Vector3) + p * (info[1] as Vector3))
	tool.index()
	tool.set_material(_toy_material())
	_tree = tool.commit()
	return _tree


static func _toy_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.85
	return mat


static func _hash31(p: Vector3) -> float:
	p = _fract(p * 0.1031)
	p += Vector3.ONE * p.dot(Vector3(p.z, p.y, p.x) + Vector3.ONE * 31.32)
	return fposmod((p.x + p.y) * p.z, 1.0)


static func _fract(p: Vector3) -> Vector3:
	return p - p.floor()


static func _noise(p: Vector3) -> float:
	var i: Vector3 = p.floor()
	var f: Vector3 = p - i
	f = f * f * (Vector3.ONE * 3.0 - f * 2.0)
	var low: float = lerpf(
		lerpf(_hash31(i), _hash31(i + Vector3(1, 0, 0)), f.x),
		lerpf(_hash31(i + Vector3(0, 1, 0)), _hash31(i + Vector3(1, 1, 0)), f.x), f.y)
	var high: float = lerpf(
		lerpf(_hash31(i + Vector3(0, 0, 1)), _hash31(i + Vector3(1, 0, 1)), f.x),
		lerpf(_hash31(i + Vector3(0, 1, 1)), _hash31(i + Vector3(1, 1, 1)), f.x), f.y)
	return lerpf(low, high, f.z)
