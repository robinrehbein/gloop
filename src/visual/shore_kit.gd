class_name ShoreKit
extends RefCounted

## Bakes an island's height function into two small textures and builds everything that reads
## them: sea, ground material and meadow. Sea depth, surf, wet sand and grass share one truth.

const MAP_SIZE: int = 256
const NOISE: String = "res://assets/textures/world/ground_noise.png"
const WAVES: String = "res://assets/textures/world/sea_waves.png"
const CAUSTICS: String = "res://assets/textures/world/caustics.png"
const PATCH: float = 12.0
const TUFTS_PER_PATCH: int = 520
const MEADOW_RANGE: float = 46.0
## Up to here blades are bent, measured to the middle of a patch.
const MEADOW_DETAIL: float = 17.0

static var _layouts: Dictionary = {}


## height: func(x, z) -> float in world units. cover: func(x, z, h) -> Color, rgb = meadow
## colour, a = how much grows there.
static func bake(height: Callable, cover: Callable, half: float, water_level: float) -> Dictionary:
	var n: int = MAP_SIZE
	var cell: float = 2.0 * half / float(n)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(n * n)
	for iz: int in range(n):
		var z: float = -half + (float(iz) + 0.5) * cell
		for ix: int in range(n):
			heights[iz * n + ix] = float(height.call(-half + (float(ix) + 0.5) * cell, z)) - water_level
		await StageBreath.pause()
	var pair: PackedFloat32Array = PackedFloat32Array()
	pair.resize(n * n * 2)
	for iz: int in range(n):
		for ix: int in range(n):
			var i: int = iz * n + ix
			var h: float = heights[i]
			var gx: float = heights[iz * n + mini(ix + 1, n - 1)] - heights[iz * n + maxi(ix - 1, 0)]
			var gz: float = heights[mini(iz + 1, n - 1) * n + ix] - heights[maxi(iz - 1, 0) * n + ix]
			var slope: float = sqrt(gx * gx + gz * gz) / (2.0 * cell)
			pair[i * 2] = h
			pair[i * 2 + 1] = clampf(-h / maxf(slope, 0.012), -40.0, 40.0)
		await StageBreath.pause()
	var shore: Image = Image.create_from_data(n, n, false, Image.FORMAT_RGF, pair.to_byte_array())
	# Half floats can be filtered on every phone, full floats cannot.
	shore.convert(Image.FORMAT_RGH)

	var half_n: int = n / 2
	var ground: Image = Image.create(half_n, half_n, false, Image.FORMAT_RGBA8)
	for iz: int in range(half_n):
		for ix: int in range(half_n):
			var x: float = -half + (float(ix) + 0.5) * cell * 2.0
			var z: float = -half + (float(iz) + 0.5) * cell * 2.0
			ground.set_pixel(ix, iz, cover.call(x, z, heights[iz * 2 * n + ix * 2] + water_level) as Color)
		await StageBreath.pause()
	return {
		"shore": ImageTexture.create_from_image(shore),
		"ground": ImageTexture.create_from_image(ground),
		"half": half,
		"water_level": water_level,
	}


static func apply_maps(mat: ShaderMaterial, maps: Dictionary) -> void:
	mat.set_shader_parameter("ground_noise", AssetLib.texture(NOISE))
	if maps.is_empty():
		return
	mat.set_shader_parameter("shore_map", maps["shore"])
	mat.set_shader_parameter("ground_map", maps["ground"])
	mat.set_shader_parameter("map_half", maps["half"])
	mat.set_shader_parameter("map_center", maps.get("center", Vector2.ZERO))
	if maps.has("light"):
		mat.set_shader_parameter("surf_map", 1.0)
		mat.set_shader_parameter("light_map", maps["light"])
		mat.set_shader_parameter("kinds_map", maps["kinds"])


static func water_material(maps: Dictionary = {}) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/stylized_water.gdshader") as Shader
	mat.set_shader_parameter("waves", AssetLib.texture(WAVES))
	mat.set_shader_parameter("clouds", AssetLib.texture(WorldSky.CLOUDS))
	apply_maps(mat, maps)
	return mat


## Sea up to the horizon: fine rings where the shore is, wide ones far out.
static func build_sea(maps: Dictionary, shore_radius: float, reach: float = 2600.0) -> MeshInstance3D:
	var radii: PackedFloat32Array = PackedFloat32Array([0.0])
	var r: float = 0.0
	while r < reach:
		var step: float = 2.0 if r < shore_radius * 1.35 else maxf(2.0, (r - shore_radius * 1.35) * 0.22 + 2.0)
		r = minf(reach, r + step)
		radii.append(r)
	var segs: int = 144
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var index: PackedInt32Array = PackedInt32Array()
	for ri: int in range(radii.size()):
		for si: int in range(segs + 1):
			var a: float = TAU * float(si) / float(segs)
			verts.append(Vector3(cos(a) * radii[ri], 0.0, sin(a) * radii[ri]))
			normals.append(Vector3.UP)
	for ri: int in range(radii.size() - 1):
		for si: int in range(segs):
			var i0: int = ri * (segs + 1) + si
			var i1: int = i0 + segs + 1
			for k: int in [i0, i1 + 1, i1, i0, i0 + 1, i1 + 1]:
				index.append(k)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var sea: MeshInstance3D = MeshInstance3D.new()
	sea.mesh = mesh
	var mat: ShaderMaterial = water_material(maps)
	mat.set_shader_parameter("surf_from", shore_radius * 0.72)
	sea.material_override = mat
	sea.position.y = float(maps.get("water_level", 0.0))
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sea


static func meadow_material(maps: Dictionary, sand_top: float, tallness: float = 1.0) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_meadow.gdshader") as Shader
	apply_maps(mat, maps)
	mat.set_shader_parameter("base_level", float(maps["water_level"]))
	mat.set_shader_parameter("sand_top", sand_top)
	mat.set_shader_parameter("far_end", MEADOW_RANGE)
	mat.set_shader_parameter("tallness", tallness)
	return mat


## Covers a square around the origin with grass. All patches share a few layouts, the shader
## reads height, colour and density from the maps, so this costs next to nothing to build.
static func build_meadow(parent: Node3D, maps: Dictionary, reach: float, sand_top: float, tallness: float = 1.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Meadow"
	parent.add_child(root)
	var mat: ShaderMaterial = meadow_material(maps, sand_top, tallness)
	var ground: Image = (maps["ground"] as ImageTexture).get_image()
	var half: float = float(maps["half"])
	var tiles: int = ceili(reach / PATCH)
	for tz: int in range(-tiles, tiles):
		for tx: int in range(-tiles, tiles):
			var at: Vector2 = Vector2((float(tx) + 0.5) * PATCH, (float(tz) + 0.5) * PATCH)
			if at.length() > reach + PATCH or not _anything_grows(ground, at, half):
				continue
			# Bent blades close by, single triangles in the same places further out.
			for plain: bool in [false, true]:
				var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
				inst.multimesh = _layout(posmod(tx * 7 + tz * 13, 4), plain)
				inst.position = Vector3(at.x, 0.0, at.y)
				inst.material_override = mat
				inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				inst.custom_aabb = AABB(Vector3(-PATCH * 0.55, -3.0, -PATCH * 0.55), Vector3(PATCH * 1.1, 16.0, PATCH * 1.1))
				inst.visibility_range_begin = MEADOW_DETAIL if plain else 0.0
				inst.visibility_range_end = MEADOW_RANGE + PATCH if plain else MEADOW_DETAIL
				root.add_child(inst)
	return root


static func _anything_grows(ground: Image, at: Vector2, half: float) -> bool:
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var uv: Vector2 = (at + Vector2(dx, dz) * PATCH * 0.5) / (2.0 * half) + Vector2(0.5, 0.5)
			var px: Vector2i = Vector2i(uv * float(ground.get_width()))
			if px.x >= 0 and px.y >= 0 and px.x < ground.get_width() and px.y < ground.get_height() and ground.get_pixelv(px).a > 0.02:
				return true
	return false


static func _layout(variant: int, plain: bool) -> MultiMesh:
	var key: String = "%d%s" % [variant, "p" if plain else ""]
	if _layouts.has(key):
		return _layouts[key] as MultiMesh
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 6100 + variant
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = FloraKit.meadow_tuft_mesh(plain)
	var side: int = ceili(sqrt(float(TUFTS_PER_PATCH)))
	var count: int = side * side
	mm.instance_count = count
	for i: int in range(count):
		# One tuft per cell of a grid, shuffled inside it: even cover without rows.
		var cell: Vector2 = Vector2(i % side, i / side) + Vector2(rng.randf(), rng.randf())
		var at: Vector2 = (cell / float(side) - Vector2(0.5, 0.5)) * PATCH
		var basis: Basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.75, 1.25))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(at.x, 0.0, at.y)))
	_layouts[key] = mm
	return mm


## Hazy islands on the horizon. Pure backdrop: one mesh and one palm MultiMesh per island.
## around moves the ring of islands, room pushes it outwards.
static func build_islets(parent: Node3D, water_level: float, around: Vector3 = Vector3.ZERO, room: float = 0.0) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 404
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.016
	noise.fractal_octaves = 4
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_islet.gdshader") as Shader
	mat.set_shader_parameter("ground_noise", AssetLib.texture(NOISE))
	mat.set_shader_parameter("water_level", water_level)
	# bearing in degrees, distance, half length, height
	for spec: Array in [
		[-68.0, 620.0, 95.0, 34.0], [-52.0, 1080.0, 190.0, 86.0], [14.0, 760.0, 70.0, 15.0], [63.0, 1250.0, 240.0, 120.0],
		[88.0, 560.0, 58.0, 22.0], [128.0, 940.0, 150.0, 58.0], [171.0, 700.0, 85.0, 20.0], [212.0, 1150.0, 210.0, 96.0], [241.0, 590.0, 62.0, 26.0],
	]:
		var bearing: float = deg_to_rad(float(spec[0]))
		var half: float = float(spec[2])
		var tall: float = float(spec[3])
		var at: Vector3 = around + Vector3(cos(bearing), 0.0, sin(bearing)) * (float(spec[1]) + room)
		var shift: Vector2 = Vector2(rng.randf_range(-900.0, 900.0), rng.randf_range(-900.0, 900.0))
		var height: Callable = func(u: float, a: float) -> float:
			var q: Vector2 = Vector2(cos(a), sin(a) * 0.6) * u
			var n: float = noise.get_noise_2dv(q * half + shift)
			var body: float = pow(maxf(0.0, 1.0 - u), 1.25)
			var ridge: float = 1.0 - absf(noise.get_noise_2dv(q * half * 0.55 - shift)) * 2.2
			return tall * body * clampf(0.30 + 0.75 * ridge + n * 0.7, 0.10, 1.3) + 2.6 * smoothstep(1.0, 0.86, u) - 1.6 * smoothstep(0.92, 1.0, u)
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings: int = 26
		var segs: int = 72
		var basis: Basis = Basis(Vector3.UP, -bearing + PI * 0.5 + rng.randf_range(-0.5, 0.5))
		for ri: int in range(rings + 1):
			var u: float = float(ri) / float(rings)
			for si: int in range(segs + 1):
				var a: float = TAU * float(si) / float(segs)
				var coast: float = 1.0 + 0.16 * sin(a * 3.0 + shift.x) + 0.10 * sin(a * 7.0 + shift.y)
				st.add_vertex(basis * Vector3(cos(a) * u * half * coast, float(height.call(u, a)), sin(a) * u * half * 0.6 * coast))
		for ri: int in range(rings):
			for si: int in range(segs):
				var i0: int = ri * (segs + 1) + si
				var i1: int = i0 + segs + 1
				for k: int in [i0, i1 + 1, i1, i0, i0 + 1, i1 + 1]:
					st.add_index(k)
		st.generate_normals()
		var isle: MeshInstance3D = MeshInstance3D.new()
		isle.name = "Islet"
		isle.mesh = st.commit()
		isle.material_override = mat
		isle.position = at + Vector3(0.0, water_level, 0.0)
		isle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(isle)

		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = FloraKit.palm_mesh(rng.randi_range(0, 2))
		mm.instance_count = int(half * 0.40)
		for i: int in range(mm.instance_count):
			var a: float = rng.randf_range(0.0, TAU)
			var u: float = rng.randf_range(0.55, 0.90)
			var coast: float = 1.0 + 0.16 * sin(a * 3.0 + shift.x) + 0.10 * sin(a * 7.0 + shift.y)
			var foot: Vector3 = basis * Vector3(cos(a) * u * half * coast, float(height.call(u, a)) - 0.4, sin(a) * u * half * 0.6 * coast)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.9, 1.7)), foot))
		var palms: MultiMeshInstance3D = MultiMeshInstance3D.new()
		palms.multimesh = mm
		palms.material_override = FloraKit.foliage_material()
		palms.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		isle.add_child(palms)
