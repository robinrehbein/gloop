extends RefCounted

## Gloop architecture for the civilization stage: cities grow as clusters of droplet towers
## with one drawn-out tip, resource vents are glowing mineral chimneys.
## Every building is one mesh, so a whole city stays at about a dozen draw calls.

const TOWER_SHADER: String = "res://src/shaders/gloop_city_tower.gdshader"
const GROUND_SHADER: String = "res://src/shaders/gloop_city_ground.gdshader"
const VENT_SHADER: String = "res://src/shaders/gloop_city_vent.gdshader"

## Walls stay pale and close to each other; the roofs carry the colour of the owner.
const PETROL: Color = Color(0.70, 0.76, 0.74)
const INK: Color = Color(0.66, 0.70, 0.76)
const PEARL: Color = Color(0.84, 0.80, 0.72)
const PLUM: Color = Color(0.46, 0.42, 0.46)
const MOSS: Color = Color(0.22, 0.44, 0.36)
const LAMP_WARM: Color = Color(1.0, 0.66, 0.26)
const LAMP_CORAL: Color = Color(1.0, 0.36, 0.28)
const LAMP_LEAF: Color = Color(0.30, 0.86, 0.56)

## All tips are drawn towards the planet's north, so silhouettes stay readable from above.
const LEAN: Vector2 = Vector2(0.0, 0.42)
const GROUND_TOP: float = 0.13
## Where the wall stands, as a share of the way to the rim.
const WALL_AT: float = 0.90
const COURT_RANKS: int = 7
## Golden roofs set the old town apart from the quarters around it, also from high above.
const COURT_ROOF: Color = Color(1.0, 0.68, 0.20)
## Mouth of the tallest chimney, where steam starts.
const VENT_MOUTH: Vector3 = Vector3(0.0, 0.64, 0.08)

# Profiles run from the foot upwards as (radius, height), both relative.
const PROFILE_TOWER: Array[Vector2] = [
	Vector2(0.80, 0.0), Vector2(0.94, 0.12), Vector2(1.0, 0.26), Vector2(0.95, 0.42),
	Vector2(0.78, 0.58), Vector2(0.54, 0.72), Vector2(0.31, 0.84), Vector2(0.13, 0.94), Vector2(0.0, 1.0),
]
const PROFILE_POD: Array[Vector2] = [
	Vector2(0.45, 0.0), Vector2(0.84, 0.14), Vector2(1.0, 0.34), Vector2(0.92, 0.54),
	Vector2(0.64, 0.74), Vector2(0.28, 0.90), Vector2(0.0, 1.0),
]
const PROFILE_CHIMNEY: Array[Vector2] = [
	Vector2(1.0, 0.0), Vector2(0.74, 0.16), Vector2(0.58, 0.36), Vector2(0.48, 0.60),
	Vector2(0.46, 0.80), Vector2(0.54, 0.93), Vector2(0.50, 1.0), Vector2(0.38, 0.98),
]
const PROFILE_THROAT: Array[Vector2] = [Vector2(0.38, 0.98), Vector2(0.30, 0.90), Vector2(0.0, 0.84)]
const PROFILE_BASIN: Array[Vector2] = [
	Vector2(1.0, 0.0), Vector2(1.0, 0.70), Vector2(0.92, 1.0), Vector2(0.80, 0.90), Vector2(0.0, 0.80),
]

const PROFILE_POOL: Array[Vector2] = [Vector2(0.84, 0.92), Vector2(0.0, 0.96)]
const PROFILE_MOUND: Array[Vector2] = [
	Vector2(1.0, 0.0), Vector2(0.95, 0.22), Vector2(0.80, 0.30), Vector2(0.76, 0.52),
	Vector2(0.60, 0.60), Vector2(0.55, 0.82), Vector2(0.36, 0.92), Vector2(0.0, 1.0),
]

static var _mesh_cache: Dictionary = {}


class Builder:
	extends RefCounted

	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	var idx: PackedInt32Array = PackedInt32Array()

	## Sweeps a profile around the vertical axis. `bend` pulls the top sideways, which gives
	## towers their drawn-in tip and keeps them readable from straight above.
	func revolve(profile: Array[Vector2], origin: Vector3, radius: float, height: float, bend: Vector2, tint: Color, lit: float = 0.0, lamp: bool = false, grid: Vector2 = Vector2(6.0, 7.0), segs: int = 14) -> void:
		var base: int = verts.size()
		var lin: Color = tint.srgb_to_linear()
		lin.a = lit
		var seed_v: float = fposmod(origin.x * 7.31 + origin.z * 3.77 + height * 5.13, 1.0)
		var n: int = profile.size()
		# Only closed droplets have a roof; basins and chimneys stay bare stone.
		var tip_scale: float = 1.0 if profile[n - 1] == Vector2(0.0, 1.0) else 0.42
		for j: int in range(n):
			var p: Vector2 = profile[j]
			var prev: Vector2 = profile[maxi(0, j - 1)]
			var next: Vector2 = profile[mini(n - 1, j + 1)]
			var tangent: Vector2 = Vector2((next.x - prev.x) * radius, (next.y - prev.y) * height)
			var side: Vector2 = Vector2(tangent.y, -tangent.x).normalized()
			var shift: Vector2 = bend * height * p.y * p.y
			var slope: Vector2 = bend * 2.0 * p.y
			for i: int in range(segs + 1):
				var u: float = float(i) / float(segs)
				var dir: Vector2 = Vector2.from_angle(u * TAU)
				verts.append(origin + Vector3(dir.x * p.x * radius + shift.x, p.y * height, dir.y * p.x * radius + shift.y))
				var flat: Vector2 = dir * side.x
				norms.append(Vector3(flat.x, side.y - flat.dot(slope), flat.y).normalized())
				cols.append(lin)
				uvs.append(Vector2(u * grid.x, p.y * grid.y))
				uv2s.append(Vector2(seed_v, 2.0 if lamp else p.y * tip_scale))
		var row: int = segs + 1
		for j: int in range(n - 1):
			for i: int in range(segs):
				var a: int = base + j * row + i
				idx.append_array(PackedInt32Array([a, a + 1, a + row + 1, a, a + row + 1, a + row]))

	func commit() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_INDEX] = idx
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return Slim.mesh(mesh)


static func make_tower_material(accent: Color) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(TOWER_SHADER) as Shader
	mat.set_shader_parameter("accent", accent)
	return mat


static func make_ground(accent: Color) -> MeshInstance3D:
	var mi: MeshInstance3D = _instance("ground", make_ground_material(accent))
	mi.name = "CityGround"
	return mi


static func make_ground_material(accent: Color) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(GROUND_SHADER) as Shader
	mat.set_shader_parameter("accent", accent)
	return mat


## Central landmark for cities without a player-designed hall.
static func make_hall(accent: Color) -> MeshInstance3D:
	var mi: MeshInstance3D = _instance("hall", make_tower_material(accent))
	mi.name = "CityHallTowers"
	return mi


static func make_homes(accent: Color) -> MeshInstance3D:
	var mi: MeshInstance3D = _instance("homes", make_tower_material(accent))
	mi.name = "CityHomes"
	return mi


## Old town around the hall of an own city. It grows with the realm: `rank` is the number of own cities.
static func make_court(rank: int, accent: Color = COURT_ROOF) -> MeshInstance3D:
	var mi: MeshInstance3D = _instance("court_%d" % clampi(rank, 1, COURT_RANKS), make_tower_material(accent))
	mi.name = "CityCourt"
	return mi


## One building for a planner slot. Unknown kinds become an empty foundation stone.
static func make_building(kind: String, accent: Color) -> MeshInstance3D:
	return _instance("slot_" + kind, make_tower_material(accent))


static func make_vent() -> MeshInstance3D:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(VENT_SHADER) as Shader
	var mi: MeshInstance3D = _instance("vent", mat)
	mi.name = "VentChimneys"
	return mi


static func make_droplet(radius: float, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = _instance("droplet", mat)
	mi.scale = Vector3.ONE * radius
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _instance(key: String, mat: Material) -> MeshInstance3D:
	if not _mesh_cache.has(key):
		var built: ArrayMesh = null
		match key:
			"ground":
				built = _build_ground_mesh()
			"homes":
				built = _build_homes_mesh()
			"hall":
				built = _build_hall_mesh()
			"vent":
				built = _build_vent_mesh()
			"droplet":
				var b: Builder = Builder.new()
				b.revolve(PROFILE_POD, Vector3(0.0, -1.0, 0.0), 1.0, 2.4, Vector2.ZERO, Color.WHITE, 0.0, true, Vector2.ONE, 10)
				built = b.commit()
			_ when key.begins_with("court_"):
				built = _build_court_mesh(int(key.trim_prefix("court_")))
			_:
				built = _build_slot_mesh(key.trim_prefix("slot_"))
		_mesh_cache[key] = built
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _mesh_cache[key] as ArrayMesh
	mi.material_override = mat
	return mi


static func _build_hall_mesh() -> ArrayMesh:
	var b: Builder = Builder.new()
	var lean: Vector2 = LEAN
	b.revolve(PROFILE_TOWER, Vector3(0.0, -0.05, -0.04), 0.36, 1.34, lean, PEARL, 0.60, false, Vector2(13.0, 12.0), 22)
	b.revolve(PROFILE_TOWER, Vector3(-0.30, -0.05, 0.05), 0.20, 0.74, lean + Vector2(-0.14, 0.0), INK, 0.60, false, Vector2(9.0, 8.0))
	b.revolve(PROFILE_TOWER, Vector3(0.31, -0.05, 0.02), 0.19, 0.86, lean + Vector2(0.16, 0.0), PETROL, 0.60, false, Vector2(9.0, 9.0))
	b.revolve(PROFILE_TOWER, Vector3(0.05, -0.05, -0.33), 0.17, 0.48, lean, PETROL, 0.65, false, Vector2(8.0, 6.0))
	return b.commit()


## A home in every gap between the planner slots, four towards the tip, and the wall around them.
static func _build_homes_mesh() -> ArrayMesh:
	var b: Builder = Builder.new()
	var tints: Array[Color] = [PETROL, INK, PEARL, PLUM]
	_add_wall(b)
	for i: int in range(12):
		var ang: float = (float(i) + 0.5) * TAU / 8.0
		var r: float = 0.86
		if i >= 8:
			ang = -PI * 0.5 + 0.19 * (float(i) - 9.5)
			r = 1.12
		var h: float = 0.30 + 0.06 * float((i * 5) % 4)
		b.revolve(PROFILE_TOWER, Vector3(cos(ang) * r, GROUND_TOP - 0.05, sin(ang) * r), 0.095 + 0.012 * float(i % 3), h, LEAN * 0.6, tints[(i * 3) % 4], 0.55, false, Vector2(5.0, 4.0), 10)
	return b.commit()


## Towers in the gaps between the planner slots, close to the hall, with gardens at their feet.
static func _build_court_mesh(rank: int) -> ArrayMesh:
	var b: Builder = Builder.new()
	var tints: Array[Color] = [PEARL, PETROL, INK]
	for k: int in range(8):
		var ang: float = (float([1, 5, 3, 7, 0, 4, 2, 6][k]) + 0.5) * TAU / 8.0
		var out: Vector2 = Vector2.from_angle(ang)
		if k < 4 + rank:
			var high: float = 0.44 + 0.045 * float(rank) + 0.10 * float(k % 3)
			b.revolve(PROFILE_TOWER, Vector3(out.x * 0.64, GROUND_TOP - 0.05, out.y * 0.64), 0.100 + 0.003 * float(rank), high, LEAN * 0.5, tints[k % 3], 0.70, false, Vector2(6.0, 8.0), 12)
			if rank >= 3:
				var next: Vector2 = Vector2.from_angle(ang + 0.21) * 0.63
				b.revolve(PROFILE_TOWER, Vector3(next.x, GROUND_TOP - 0.05, next.y), 0.060, high * 0.62, LEAN * 0.5, tints[(k + 1) % 3], 0.70, false, Vector2(5.0, 5.0), 10)
		else:
			b.revolve(PROFILE_BASIN, Vector3(out.x * 0.64, GROUND_TOP - 0.05, out.y * 0.64), 0.075, 0.08, Vector2.ZERO, MOSS, 0.0, false, Vector2.ONE, 10)
			b.revolve(PROFILE_POD, Vector3(out.x * 0.64, GROUND_TOP, out.y * 0.64), 0.055, 0.14, Vector2.ZERO, LAMP_LEAF.darkened(0.25), 0.0, true, Vector2.ONE, 8)
	return b.commit()


## Wall along the rim with a watchtower at every bend. Its walk wears the colour of the owner.
static func _add_wall(b: Builder) -> void:
	var segs: int = 72
	# Across the wall: distance from its middle, height, height for the shader.
	var cut: Array[Vector3] = [Vector3(0.045, -0.10, 0.0), Vector3(0.035, 0.13, 0.42), Vector3(0.030, 0.14, 0.95), Vector3(-0.030, 0.14, 0.95), Vector3(-0.035, 0.13, 0.42), Vector3(-0.045, -0.10, 0.0)]
	var side: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(1.0, 0.2), Vector2(0.3, 1.0), Vector2(-0.3, 1.0), Vector2(-1.0, 0.2), Vector2(-1.0, 0.0)]
	var tint: Color = PEARL.srgb_to_linear()
	tint.a = 0.0
	var first: int = b.verts.size()
	for i: int in range(segs + 1):
		var ang: float = float(i) * TAU / float(segs)
		var out: Vector2 = Vector2.from_angle(ang)
		for j: int in range(cut.size()):
			var r: float = _reach(ang) * WALL_AT + cut[j].x
			b.verts.append(Vector3(out.x * r, GROUND_TOP + cut[j].y, out.y * r))
			b.norms.append(Vector3(out.x * side[j].x, side[j].y, out.y * side[j].x).normalized())
			b.cols.append(tint)
			b.uvs.append(Vector2.ZERO)
			b.uv2s.append(Vector2(0.0, cut[j].z))
	for i: int in range(segs):
		for j: int in range(cut.size() - 1):
			var a: int = first + i * cut.size() + j
			b.idx.append_array(PackedInt32Array([a, a + 1, a + cut.size() + 1, a, a + cut.size() + 1, a + cut.size()]))
	for i: int in range(9):
		var ang: float = -PI * 0.5 + float(i) * TAU / 9.0
		var r: float = _reach(ang) * WALL_AT
		b.revolve(PROFILE_TOWER, Vector3(cos(ang) * r, GROUND_TOP - 0.08, sin(ang) * r), 0.085, 0.42, Vector2.ZERO, PEARL, 0.0, false, Vector2.ONE, 10)


static func _build_slot_mesh(kind: String) -> ArrayMesh:
	var b: Builder = Builder.new()
	var lean: Vector2 = LEAN
	var side: Vector2 = Vector2(0.05, 0.0)
	match kind:
		"house":
			b.revolve(PROFILE_TOWER, Vector3(-0.02, -0.06, -0.05), 0.19, 0.74, lean, INK, 0.62, false, Vector2(9.0, 8.0))
			b.revolve(PROFILE_TOWER, Vector3(-0.21, -0.06, 0.07), 0.13, 0.46, lean - side, PETROL, 0.65, false, Vector2(7.0, 6.0))
			b.revolve(PROFILE_TOWER, Vector3(0.19, -0.06, 0.08), 0.14, 0.54, lean + side, PEARL, 0.60, false, Vector2(7.0, 6.0))
		"factory":
			b.revolve(PROFILE_POD, Vector3(-0.05, -0.08, 0.0), 0.25, 0.44, lean * 0.4, PLUM, 0.5, false, Vector2(8.0, 5.0))
			b.revolve(PROFILE_CHIMNEY, Vector3(0.18, -0.06, -0.05), 0.17, 0.60, lean * 0.8, PEARL)
			b.revolve(PROFILE_THROAT, Vector3(0.18, -0.06, -0.05), 0.17, 0.60, lean * 0.8, LAMP_WARM, 0.0, true)
			b.revolve(PROFILE_CHIMNEY, Vector3(0.12, -0.06, 0.19), 0.14, 0.42, lean * 0.8, PLUM)
			b.revolve(PROFILE_THROAT, Vector3(0.12, -0.06, 0.19), 0.14, 0.42, lean * 0.8, LAMP_WARM, 0.0, true)
		"entertainment":
			b.revolve(PROFILE_BASIN, Vector3(0.0, -0.06, 0.0), 0.27, 0.14, Vector2.ZERO, MOSS)
			for i: int in range(5):
				var d: Vector2 = Vector2.from_angle(float(i) * TAU / 5.0 + 0.4) * 0.16
				var h: float = 0.24 + 0.07 * float(i % 3)
				b.revolve(PROFILE_POD, Vector3(d.x, 0.03, d.y), 0.075, h, lean + d * 0.8, LAMP_LEAF.darkened(0.12 * float(i % 3)), 0.0, true, Vector2.ONE, 10)
			b.revolve(PROFILE_POD, Vector3(0.0, 0.03, 0.0), 0.06, 0.46, lean, LAMP_WARM, 0.0, true, Vector2.ONE, 10)
		"turret":
			b.revolve(PROFILE_CHIMNEY, Vector3(0.0, -0.06, 0.0), 0.25, 0.48, lean * 0.5, PLUM.lerp(PEARL, 0.3))
			b.revolve(PROFILE_POD, Vector3(0.0, 0.36, 0.09), 0.12, 0.30, lean, LAMP_CORAL, 0.0, true, Vector2.ONE, 12)
		_:
			b.revolve(PROFILE_BASIN, Vector3(0.0, -0.05, 0.0), 0.12, 0.08, Vector2.ZERO, Color(0.48, 0.58, 0.36), 0.0, false, Vector2.ONE, 10)
	return b.commit()


static func _build_vent_mesh() -> ArrayMesh:
	var b: Builder = Builder.new()
	# Position, radius and height of each chimney; the first one carries the steam.
	var stacks: Array[Array] = [
		[Vector3(0.0, 0.10, -0.04), 0.25, 0.55, Vector2(0.0, 0.22)],
		[Vector3(-0.20, 0.08, 0.02), 0.17, 0.34, Vector2(-0.22, 0.16)],
		[Vector3(0.18, 0.08, 0.01), 0.16, 0.42, Vector2(0.20, 0.16)],
		[Vector3(0.05, 0.08, -0.21), 0.15, 0.26, Vector2(0.06, -0.10)],
	]
	# Sinter terraces around the chimneys, each holding a pool of glowing brine.
	b.revolve(PROFILE_MOUND, Vector3(0.0, -0.06, 0.0), 0.53, 0.26, Vector2.ZERO, Color.WHITE, 0.0, false, Vector2(6.0, 7.0), 26)
	for i: int in range(6):
		var way: Vector2 = Vector2.from_angle(float(i) * TAU / 6.0 + 0.35 * sin(float(i) * 2.3))
		var far: float = 0.35 + 0.04 * float(i % 2)
		var pool: Vector3 = Vector3(way.x * far, 0.08 - 0.02 * float(i % 2), way.y * far)
		b.revolve(PROFILE_BASIN, pool, 0.078 + 0.020 * float(i % 3), 0.07, Vector2.ZERO, Color.WHITE, 1.0, false, Vector2(6.0, 7.0), 12)
		b.revolve(PROFILE_POOL, pool, 0.078 + 0.020 * float(i % 3), 0.07, Vector2.ZERO, Color.WHITE, 1.0, true, Vector2.ONE, 12)
	for s: Array in stacks:
		b.revolve(PROFILE_CHIMNEY, s[0], s[1], s[2], s[3], Color.WHITE)
		b.revolve(PROFILE_THROAT, s[0], s[1], s[2], s[3], Color.WHITE, 0.0, true)
	return b.commit()


## How far the droplet-shaped outline reaches in this direction.
static func _reach(ang: float) -> float:
	var off: float = angle_difference(ang, -PI * 0.5)
	return 1.22 + 0.03 * sin(ang * 3.0 + 0.7) + 0.34 * exp(-off * off * 9.0)


## Low mound with an uneven, droplet-shaped outline whose tip points south.
static func _build_ground_mesh() -> ArrayMesh:
	var b: Builder = Builder.new()
	var segs: int = 56
	var rings: Array[Vector2] = [
		Vector2(0.0, 1.0), Vector2(0.45, 1.0), Vector2(0.78, 0.96), Vector2(0.92, 0.66), Vector2(1.0, 0.10), Vector2(1.05, -1.0),
	]
	for j: int in range(rings.size()):
		for i: int in range(segs + 1):
			var u: float = float(i) / float(segs)
			var ang: float = u * TAU
			var r: float = rings[j].x * _reach(ang)
			b.verts.append(Vector3(cos(ang) * r, rings[j].y * GROUND_TOP, sin(ang) * r))
			var tilt: float = [0.0, 0.0, 0.25, 0.9, 1.6, 3.0][j]
			b.norms.append(Vector3(cos(ang) * tilt, 1.0, sin(ang) * tilt).normalized())
			b.cols.append(Color.WHITE)
			b.uvs.append(Vector2(u, rings[j].x))
			b.uv2s.append(Vector2.ZERO)
	var row: int = segs + 1
	for j: int in range(rings.size() - 1):
		for i: int in range(segs):
			var a: int = j * row + i
			b.idx.append_array(PackedInt32Array([a, a + row + 1, a + 1, a, a + row, a + row + 1]))
	return b.commit()
