class_name PlanetLand
extends RefCounted
## Knows where the land is on a planet drawn by planet_world.gdshader, so that things can stand on it.
## height() repeats the shader's noise step by step; change both together.

## The highest sea any kind of world has. Judging by it keeps a spot dry through all terraforming.
const HIGH_SEA: float = 0.50

static var _tree: ArrayMesh = null
static var _fir: ArrayMesh = null
static var _peak: ArrayMesh = null


static func seed_of(p: Dictionary) -> Vector3:
	return Vector3(rolls_of(p)) * 0.73


## Three whole numbers that decide where land and sea lie. The home planet of another player brings
## its own in "land", so that it has the same coasts as in their game.
static func rolls_of(p: Dictionary) -> Vector3i:
	var own: Variant = p.get("land")
	if own is Array and (own as Array).size() == 3:
		return Vector3i(own[0], own[1], own[2])
	var roll: int = absi(hash(str(p.get("name", "")) + str(p.get("orbit_r", 0.0))))
	return Vector3i(roll % 97, (roll / 97) % 89, (roll / 8633) % 83)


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


## A toy mountain, one unit tall: ridges run down from the summit and flatten out, so neighbours grow into a range.
## Vertex colour: r = how far out of the hollows, g = height.
static func peak_mesh() -> ArrayMesh:
	if _peak != null:
		return _peak
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES: int = 40
	const RINGS: int = 11
	for ring: int in range(RINGS):
		for side: int in range(SIDES):
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				if ring == RINGS - 1 and corner == Vector2i(1, 1):
					corner = Vector2i(0, 1)
				var turn: float = float((side + corner.x) % SIDES) / float(SIDES) * TAU
				var out: float = pow(1.0 - float(ring + corner.y) / float(RINGS), 1.25)
				var info: Vector2 = _peak_height(turn, out)
				tool.set_color(Color(info.y, clampf(info.x, 0.0, 1.0), 0.0))
				tool.set_smooth_group(0)
				tool.add_vertex(Vector3(cos(turn) * out, info.x, sin(turn) * out))
	tool.index()
	tool.generate_normals()
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_peak.gdshader") as Shader
	tool.set_material(mat)
	_peak = tool.commit()
	return _peak


## Height at a place on the foot (out = 0 summit, 1 rim) and how far it lies out of the hollows.
static func _peak_height(turn: float, out: float) -> Vector2:
	var at: Vector3 = Vector3(cos(turn), 0.0, sin(turn)) * out
	var bend: float = (_noise(at * 2.6 + Vector3.ONE * 9.0) - 0.5) * 2.2
	# Five main ridges that wind on their way down, smaller ones between them.
	var ridge: float = 1.0 - absf(sin(turn * 2.5 + bend * out * 1.6))
	var small: float = 1.0 - absf(_noise(at * 7.0 + Vector3.ONE * 31.0) * 2.0 - 1.0)
	var crest: float = clampf(ridge * 0.62 + small * 0.38, 0.0, 1.0)
	# Ridges reach further out than hollows, so the foot is ragged and not a disc.
	var cone: float = pow(maxf(0.0, 1.0 - out * lerpf(1.42, 0.98, crest)), 1.35)
	var rise: float = cone + (crest - 0.5) * 0.62 * out * (1.0 - out)
	# A second, lower summit beside the first.
	rise += 0.22 * exp(-at.distance_squared_to(Vector3(0.30, 0.0, 0.14)) * 32.0)
	return Vector2(rise - 0.42 * smoothstep(0.50, 1.0, out), lerpf(0.75, crest, smoothstep(0.0, 0.2, out)))


## A round toy tree, one unit tall: trunk and a crown of a few lumps, light on top and dark below.
static func tree_mesh() -> ArrayMesh:
	if _tree == null:
		_tree = _grow([
			[Vector3(0.0, 0.62, 0.0), Vector3(0.37, 0.36, 0.37), 9, 6, Color.WHITE],
		], 0.20)
	return _tree


## A slender tree with three skirts, for cold and high ground.
static func fir_mesh() -> ArrayMesh:
	if _fir == null:
		_fir = _grow([
			[Vector3(0.0, 0.36, 0.0), Vector3(0.32, 0.22, 0.32), 8, 0, Color(0.72, 0.76, 0.78)],
			[Vector3(0.0, 0.58, 0.0), Vector3(0.25, 0.21, 0.25), 8, 0, Color(0.86, 0.88, 0.88)],
			[Vector3(0.0, 0.80, 0.0), Vector3(0.17, 0.24, 0.17), 7, 0, Color.WHITE],
		], 0.0)
	return _fir


## Builds a tree from parts: middle, half size, sides, rings (0 = cone), tone. `lumps` dents the round ones.
static func _grow(parts: Array, lumps: float) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	parts.push_front([Vector3(0.0, 0.18, 0.0), Vector3(0.06, 0.24, 0.06), 5, 0, Color(0.62, 0.40, 0.28)])
	for part: Array in parts:
		var sides: int = part[2]
		var rows: int = part[3] if part[3] > 0 else 2
		for row: int in range(rows):
			for side: int in range(sides):
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					var turn: float = float((side + corner.x) % sides) / float(sides) * TAU
					var step: int = row + corner.y
					var p: Vector3
					if part[3] > 0:
						var down: float = float(step) / float(rows) * PI
						p = Vector3(cos(turn) * sin(down), cos(down), sin(turn) * sin(down))
						p *= 1.0 + lumps * (_noise(p * 2.4 + Vector3.ONE * 17.0) - 0.5) * 2.0
					else:
						# Tip, rim, and the underside drawn in again.
						p = [Vector3.UP, Vector3(cos(turn), -0.80, sin(turn)), Vector3(cos(turn) * 0.2, -0.95, sin(turn) * 0.2)][step]
					tool.set_color((part[4] as Color) * lerpf(0.42 if part[3] > 0 else 0.52, 1.0, clampf(p.y * 0.5 + 0.5, 0.0, 1.0)))
					# The underside of a skirt keeps its own normals, or the rim turns dark.
					tool.set_smooth_group(0 if part[3] > 0 else row)
					tool.add_vertex((part[0] as Vector3) + p * (part[1] as Vector3))
	tool.index()
	tool.generate_normals()
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_toy_tree.gdshader") as Shader
	tool.set_material(mat)
	return tool.commit()


## Paints soft spots onto a map of the ball: red darkens the ground, green turns it to scree.
## Each spot: direction, reach in radians, red, green. Read it with the angle and height of a direction.
static func ground_map(spots: Array, wide: int = 1024) -> ImageTexture:
	var tall: int = wide / 2
	var data: PackedByteArray = PackedByteArray()
	data.resize(wide * tall * 2)
	for spot: Array in spots:
		var dir: Vector3 = (spot[0] as Vector3).normalized()
		var reach: float = spot[1]
		var mid: Vector2 = Vector2(atan2(dir.z, dir.x) / TAU + 0.5, acos(clampf(dir.y, -1.0, 1.0)) / PI) * Vector2(wide, tall)
		var up: int = ceili(reach / PI * tall)
		var across: int = mini(ceili(reach / PI * tall / maxf(0.05, sqrt(1.0 - dir.y * dir.y))) + 1, wide / 2)
		for y: int in range(maxi(0, int(mid.y) - up), mini(tall, int(mid.y) + up + 1)):
			var lat: float = (float(y) + 0.5) / float(tall) * PI
			for x: int in range(int(mid.x) - across, int(mid.x) + across + 1):
				var lon: float = ((float(x) + 0.5) / float(wide) - 0.5) * TAU
				var here: Vector3 = Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon))
				var near: float = 1.0 - here.distance_to(dir) / reach
				if near <= 0.0:
					continue
				near = minf(1.0, near * 1.8)
				var cell: int = (y * wide + posmod(x, wide)) * 2
				data[cell] = maxi(data[cell], int(255.0 * near * float(spot[2])))
				data[cell + 1] = maxi(data[cell + 1], int(255.0 * near * float(spot[3])))
	return ImageTexture.create_from_image(Image.create_from_data(wide, tall, false, Image.FORMAT_RG8, data))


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
