extends RefCounted

const ISLAND_RADIUS: float = 46.0
const TERRAIN_EXTENT: float = 54.0
const GRID_STEPS: int = 108
const WATER_LEVEL_Y: float = 0.04
const GRASS_TUFT_TARGET: int = 460
const PEBBLE_TARGET: int = 40


static func _safe_pos(p: Vector3) -> Vector3:
	return Vector3(
		p.x if is_finite(p.x) else 0.0,
		p.y if is_finite(p.y) else 0.0,
		p.z if is_finite(p.z) else 0.0
	)


static func _safe_normalized_v3(v: Vector3, fallback: Vector3 = Vector3.BACK) -> Vector3:
	if not (is_finite(v.x) and is_finite(v.y) and is_finite(v.z)):
		return fallback
	var len_sq: float = v.length_squared()
	if not is_finite(len_sq) or len_sq <= 0.00000001:
		return fallback
	return v / sqrt(len_sq)


static func get_height(x: float, z: float) -> float:
	if not is_finite(x) or not is_finite(z):
		return -1.6
	var r_sq: float = x * x + z * z
	if not is_finite(r_sq):
		return -1.6
	var r: float = sqrt(r_sq)
	if not is_finite(r) or r >= 50.0:
		return -1.6
	# Smooth island envelope dropping below sea level beyond ISLAND_RADIUS
	var island_mask: float = 1.0 - smoothstep(37.0, 50.0, r)
	var base_h: float = -1.6 + island_mask * 2.25

	# Gentle rolling hills away from the center plateau
	var hill_noise: float = (
		sin(x * 0.13 + 0.4) * cos(z * 0.12 - 0.3) * 1.45
		+ sin((x + z) * 0.085) * 0.95
		+ cos((x - z) * 0.17) * 0.42
	)
	# Outer rim hills (ring around r=34..42)
	var rim_factor: float = exp(-pow((r - 36.5) / 6.5, 2.0)) * 2.1
	var h: float = base_h + (hill_noise + rim_factor) * island_mask

	# Flatten central player village plateau (radius ~11.5)
	var center_flat: float = 1.0 - smoothstep(7.5, 14.0, r)
	h = lerpf(h, 0.72, center_flat)

	# Flatten 5 rival village clearings at radius 28.0
	for ri: int in range(5):
		var ang: float = float(ri) * TAU / 5.0 - 0.5
		var rx: float = cos(ang) * 28.0
		var rz: float = sin(ang) * 28.0
		var rd: float = sqrt((x - rx) * (x - rx) + (z - rz) * (z - rz))
		var r_flat: float = 1.0 - smoothstep(4.2, 8.2, rd)
		h = lerpf(h, 0.85, r_flat)

	# Carve a gentle meandering river on the eastern/southeastern flank
	var river_x: float = 13.5 + sin(z * 0.11) * 4.2
	var dist_river: float = absf(x - river_x)
	if z > -36.0 and z < 44.0 and r > 11.5:
		var river_carve: float = (1.0 - smoothstep(1.2, 4.0, dist_river)) * island_mask
		h -= river_carve * 1.25

	# Flatten animal pen area (x ~ -10.5, z ~ 6.5)
	var pen_d: float = sqrt((x + 10.5) * (x + 10.5) + (z - 6.5) * (z - 6.5))
	var pen_flat: float = 1.0 - smoothstep(3.5, 6.2, pen_d)
	h = lerpf(h, 0.72, pen_flat)

	return h if is_finite(h) else -1.6


static func get_surface_height(x: float, z: float) -> float:
	var h: float = get_height(x, z)
	if not is_finite(h):
		return 0.05
	return maxf(0.05, h)


static func is_water(x: float, z: float) -> bool:
	var h: float = get_height(x, z)
	if not is_finite(h):
		return true
	return h < 0.08


static func _biome_color(_x: float, _z: float, h: float) -> Color:
	# Meadow tint only; the terrain shader adds sand, rock and the wet shoreline.
	if not is_finite(h):
		return Color(0.70, 0.96, 0.66)
	return Color(0.70, 0.96, 0.66).lerp(Color(0.80, 0.84, 0.62), clampf((h - 0.4) / 2.2, 0.0, 1.0))


static func build_terrain_mesh() -> MeshInstance3D:
	# The valley has no night, so undo what the island day cycle left on the shared plants.
	FloraKit.set_night(0.0)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step: float = (TERRAIN_EXTENT * 2.0) / float(GRID_STEPS)
	var verts: Array = []
	verts.resize((GRID_STEPS + 1) * (GRID_STEPS + 1))

	for iz: int in range(GRID_STEPS + 1):
		var z: float = -TERRAIN_EXTENT + float(iz) * step
		for ix: int in range(GRID_STEPS + 1):
			var x: float = -TERRAIN_EXTENT + float(ix) * step
			var h: float = get_height(x, z)
			verts[iz * (GRID_STEPS + 1) + ix] = Vector3(x, h, z)

	var stride: int = GRID_STEPS + 1
	for iz: int in range(GRID_STEPS):
		for ix: int in range(GRID_STEPS):
			var p00: Vector3 = verts[iz * stride + ix] as Vector3
			var p10: Vector3 = verts[iz * stride + ix + 1] as Vector3
			var p01: Vector3 = verts[(iz + 1) * stride + ix] as Vector3
			var p11: Vector3 = verts[(iz + 1) * stride + ix + 1] as Vector3

			# Triangle 1
			st.set_color(_biome_color(p00.x, p00.z, p00.y))
			st.add_vertex(p00)
			st.set_color(_biome_color(p10.x, p10.z, p10.y))
			st.add_vertex(p10)
			st.set_color(_biome_color(p11.x, p11.z, p11.y))
			st.add_vertex(p11)

			# Triangle 2
			st.set_color(_biome_color(p00.x, p00.z, p00.y))
			st.add_vertex(p00)
			st.set_color(_biome_color(p11.x, p11.z, p11.y))
			st.add_vertex(p11)
			st.set_color(_biome_color(p01.x, p01.z, p01.y))
			st.add_vertex(p01)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "SculptedValleyTerrain"
	mi.mesh = mesh

	mi.material_override = LookKit.make_terrain_material(WATER_LEVEL_Y, 0.34)
	mi.add_child(build_shoreline_foam())
	mi.add_child(build_grass_tufts_multimesh())
	mi.add_child(build_coastal_pebbles_multimesh())
	mi.add_child(build_reeds())
	return mi


static func _get_slope(x: float, z: float) -> float:
	if not is_finite(x) or not is_finite(z):
		return 0.0
	var eps: float = 0.45
	var denom: float = 2.0 * eps
	if denom <= 0.0:
		return 0.0
	var dx: float = (get_height(x + eps, z) - get_height(x - eps, z)) / denom
	var dz: float = (get_height(x, z + eps) - get_height(x, z - eps)) / denom
	if not is_finite(dx) or not is_finite(dz):
		return 0.0
	var slope_sq: float = dx * dx + dz * dz
	return sqrt(slope_sq) if is_finite(slope_sq) else 0.0


static func _get_terrain_normal(x: float, z: float) -> Vector3:
	if not is_finite(x) or not is_finite(z):
		return Vector3.UP
	var eps: float = 0.45
	var hx0: float = get_height(x - eps, z)
	var hx1: float = get_height(x + eps, z)
	var hz0: float = get_height(x, z - eps)
	var hz1: float = get_height(x, z + eps)
	var n: Vector3 = Vector3(hx0 - hx1, 2.0 * eps, hz0 - hz1)
	return _safe_normalized_v3(n, Vector3.UP)


static func _is_in_village_clearing(x: float, z: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return true
	var d_fire: float = Vector2(x, z - 3.8).length()
	if d_fire < 5.5:
		return true
	var d_hut: float = Vector2(x, z).length()
	if d_hut < 3.2:
		return true
	var d_pen: float = Vector2(x + 10.5, z - 6.5).length()
	if d_pen < 4.1:
		return true
	for ri: int in range(5):
		var ang: float = float(ri) * TAU / 5.0 - 0.5
		var rx: float = cos(ang) * 28.0
		var rz: float = sin(ang) * 28.0
		if Vector2(x - rx, z - rz).length() < 5.6:
			return true
		var px: float = cos(ang) * 26.6
		var pz: float = sin(ang) * 26.6
		if Vector2(x - px, z - pz).length() < 4.8:
			return true
	return false


static func _foam_vertex_color(x: float, z: float, h: float) -> Color:
	if not (is_finite(x) and is_finite(z) and is_finite(h)):
		return Color(0.50, 0.86, 0.94, 0.0)
	var wave_mod: float = sin(x * 0.55 + z * 0.42) * 0.045 + cos(x * 0.31 - z * 0.63) * 0.03
	var hm: float = h + wave_mod
	if hm >= 0.07 or hm <= -0.42:
		return Color(0.50, 0.86, 0.94, 0.0)
	if hm >= 0.0:
		var t_in: float = clampf((0.07 - hm) / 0.07, 0.0, 1.0)
		var a_in: float = t_in * t_in * 0.34
		return Color(0.66, 0.92, 0.98, a_in)
	var t_out: float = clampf((hm + 0.42) / 0.42, 0.0, 1.0)
	var a_out: float = t_out * t_out * (3.0 - 2.0 * t_out) * 0.34
	var col: Color = Color(0.24, 0.70, 0.86, a_out).lerp(Color(0.66, 0.92, 0.98, a_out), t_out * t_out)
	return col


static func build_shoreline_foam() -> MeshInstance3D:
	var foam_steps: int = 80
	var extent: float = 49.0
	var step: float = (extent * 2.0) / float(foam_steps)
	var stride: int = foam_steps + 1
	var colors: PackedColorArray = PackedColorArray()
	colors.resize(stride * stride)

	for iz: int in range(stride):
		var z: float = -extent + float(iz) * step
		for ix: int in range(stride):
			var x: float = -extent + float(ix) * step
			var h: float = get_height(x, z)
			var idx: int = iz * stride + ix
			colors[idx] = _foam_vertex_color(x, z, h)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foam_y: float = WATER_LEVEL_Y + 0.044

	for iz: int in range(foam_steps):
		var z0: float = -extent + float(iz) * step
		var z1: float = z0 + step
		for ix: int in range(foam_steps):
			var i00: int = iz * stride + ix
			var i10: int = i00 + 1
			var i01: int = i00 + stride
			var i11: int = i01 + 1
			var c00: Color = colors[i00]
			var c10: Color = colors[i10]
			var c01: Color = colors[i01]
			var c11: Color = colors[i11]
			if c00.a <= 0.004 and c10.a <= 0.004 and c01.a <= 0.004 and c11.a <= 0.004:
				continue
			var x0: float = -extent + float(ix) * step
			var x1: float = x0 + step
			var p00: Vector3 = Vector3(x0, foam_y, z0)
			var p10: Vector3 = Vector3(x1, foam_y, z0)
			var p01: Vector3 = Vector3(x0, foam_y, z1)
			var p11: Vector3 = Vector3(x1, foam_y, z1)

			st.set_normal(Vector3.UP)
			st.set_color(c00)
			st.add_vertex(p00)
			st.set_normal(Vector3.UP)
			st.set_color(c10)
			st.add_vertex(p10)
			st.set_normal(Vector3.UP)
			st.set_color(c11)
			st.add_vertex(p11)

			st.set_normal(Vector3.UP)
			st.set_color(c00)
			st.add_vertex(p00)
			st.set_normal(Vector3.UP)
			st.set_color(c11)
			st.add_vertex(p11)
			st.set_normal(Vector3.UP)
			st.set_color(c01)
			st.add_vertex(p01)

	var foam_mi: MeshInstance3D = MeshInstance3D.new()
	foam_mi.name = "ShorelineFoam"
	foam_mi.mesh = st.commit()
	var fmat: StandardMaterial3D = StandardMaterial3D.new()
	fmat.vertex_color_use_as_albedo = true
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fmat.render_priority = 1
	foam_mi.material_override = fmat
	foam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return foam_mi


static func build_grass_tufts_multimesh() -> MultiMeshInstance3D:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4417

	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var placed_pts: Array[Vector2] = []
	var palette: Array[Color] = [
		Color(0.34, 0.58, 0.30),
		Color(0.44, 0.64, 0.32),
		Color(0.24, 0.52, 0.38),
		Color(0.58, 0.68, 0.36),
	]

	var attempts: int = 0
	var max_attempts: int = GRASS_TUFT_TARGET * 14
	while transforms.size() < GRASS_TUFT_TARGET and attempts < max_attempts:
		attempts += 1
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = sqrt(rng.randf_range(0.04, 1.0)) * 40.5
		var px: float = cos(ang) * rad
		var pz: float = sin(ang) * rad
		if _is_in_village_clearing(px, pz):
			continue
		var h: float = get_height(px, pz)
		if h < 0.34 or h > 2.15:
			continue
		if _get_slope(px, pz) > 0.56:
			continue
		var p2: Vector2 = Vector2(px, pz)
		var too_close: bool = false
		for other: Vector2 in placed_pts:
			if p2.distance_squared_to(other) < 0.70:
				too_close = true
				break
		if too_close:
			continue

		placed_pts.append(p2)
		var b: Basis = Basis.IDENTITY
		b = b.rotated(Vector3.UP, rng.randf_range(0.0, TAU))
		b = b.rotated(Vector3.RIGHT, rng.randf_range(-0.10, 0.10))
		b = b.rotated(Vector3.FORWARD, rng.randf_range(-0.10, 0.10))
		var s_xz: float = rng.randf_range(0.78, 1.28)
		var s_y: float = rng.randf_range(0.74, 1.34)
		b = b.scaled_local(Vector3(s_xz, s_y, s_xz))
		transforms.append(Transform3D(b, Vector3(px, h - 0.03, pz)))

		var base_col: Color = palette[rng.randi() % palette.size()]
		var hue_j: float = rng.randf_range(-0.04, 0.04)
		var val_j: float = rng.randf_range(0.92, 1.08)
		colors.append(Color(
			clampf(base_col.r * val_j + hue_j, 0.0, 1.0),
			clampf(base_col.g * val_j, 0.0, 1.0),
			clampf(base_col.b * val_j - hue_j * 0.5, 0.0, 1.0)
		))

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = FloraKit.grass_mesh()
	mm.instance_count = transforms.size()
	for i: int in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])

	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "ClayGrassTufts"
	mmi.multimesh = mm
	mmi.material_override = FloraKit.foliage_material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


static func build_coastal_pebbles_multimesh() -> MultiMeshInstance3D:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4429

	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var placed_pts: Array[Vector2] = []
	var palette: Array[Color] = [
		Color(0.74, 0.70, 0.63),
		Color(0.60, 0.56, 0.50),
		Color(0.55, 0.60, 0.62),
		Color(0.76, 0.65, 0.54),
	]
	var dock_a: Vector2 = Vector2(4.0, 39.5)
	var dock_b: Vector2 = Vector2(-28.0, 29.0)

	var attempts: int = 0
	var max_attempts: int = PEBBLE_TARGET * 60
	while transforms.size() < PEBBLE_TARGET and attempts < max_attempts:
		attempts += 1
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = rng.randf_range(12.5, 45.2)
		var px: float = cos(ang) * rad
		var pz: float = sin(ang) * rad
		if _is_in_village_clearing(px, pz):
			continue
		var p2: Vector2 = Vector2(px, pz)
		if p2.distance_squared_to(dock_a) < 14.44 or p2.distance_squared_to(dock_b) < 14.44:
			continue
		var h: float = get_height(px, pz)
		if h < 0.08 or h > 0.30:
			continue
		if _get_slope(px, pz) > 0.65:
			continue
		var too_close: bool = false
		for other: Vector2 in placed_pts:
			if p2.distance_squared_to(other) < 0.42:
				too_close = true
				break
		if too_close:
			continue

		placed_pts.append(p2)
		var sx: float = rng.randf_range(0.24, 0.52)
		var sy: float = rng.randf_range(0.11, 0.22)
		var sz: float = rng.randf_range(0.20, 0.44)
		var b: Basis = Basis.IDENTITY
		b = b.rotated(Vector3.UP, rng.randf_range(0.0, TAU))
		b = b.rotated(Vector3.RIGHT, rng.randf_range(-0.14, 0.14))
		b = b.rotated(Vector3.FORWARD, rng.randf_range(-0.14, 0.14))
		b = b.scaled_local(Vector3(sx, sy, sz))
		transforms.append(Transform3D(b, Vector3(px, h + sy * 0.26, pz)))

		var base_col: Color = palette[rng.randi() % palette.size()]
		var val_j: float = rng.randf_range(0.92, 1.08)
		colors.append(Color(
			clampf(base_col.r * val_j, 0.0, 1.0),
			clampf(base_col.g * val_j, 0.0, 1.0),
			clampf(base_col.b * val_j, 0.0, 1.0)
		))

	var pebble_mesh: SphereMesh = SphereMesh.new()
	pebble_mesh.radius = 0.5
	pebble_mesh.height = 1.0
	pebble_mesh.radial_segments = 8
	pebble_mesh.rings = 4

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pebble_mesh
	mm.instance_count = transforms.size()
	for i: int in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])

	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "CoastalPebbles"
	mmi.multimesh = mm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.72
	mat.metallic = 0.0
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## Reeds on the banks of the valley's inland water, clear of the villages.
static func build_reeds() -> Node3D:
	var group: Node3D = Node3D.new()
	group.name = "ValleyReeds"
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4441
	var placed: Array[Vector2] = []
	for i: int in range(3000):
		if placed.size() >= 24:
			break
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = rng.randf_range(11.0, 32.0)
		var p: Vector2 = Vector2(cos(ang), sin(ang)) * rad
		var h: float = get_height(p.x, p.y)
		if h < -0.20 or h > 0.12 or _is_in_village_clearing(p.x, p.y):
			continue
		if placed.any(func(o: Vector2) -> bool: return o.distance_squared_to(p) < 1.2):
			continue
		placed.append(p)
		var reeds: MeshInstance3D = FloraKit.make_reeds(placed.size(), rng.randf_range(0.80, 1.20))
		reeds.position = Vector3(p.x, h, p.y)
		reeds.rotation.y = rng.randf_range(0.0, TAU)
		reeds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(reeds)
	return group


static func build_water_plane() -> MeshInstance3D:
	var ocean: MeshInstance3D = MeshInstance3D.new()
	ocean.name = "IslandWater"
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(220.0, 220.0)
	pm.subdivide_width = 48
	pm.subdivide_depth = 48
	ocean.mesh = pm
	ocean.position = Vector3(0.0, WATER_LEVEL_Y, 0.0)
	var mat: ShaderMaterial = ShaderMaterial.new()
	var water_shader: Resource = load("res://src/shaders/stylized_water.gdshader")
	if water_shader is Shader:
		mat.shader = water_shader as Shader
	ocean.material_override = mat
	return ocean


# Safely enhances GLB StandardMaterial3D surfaces with soft clay-toon rim shading
# and satin-clay roughness while preserving native PBR textures and AssetLib tints.
static func _tune_terrain_clay_mat(mat: StandardMaterial3D, rim_val: float, rim_tint_val: float) -> void:
	if mat == null or not is_instance_valid(mat):
		return
	mat.rim_enabled = true
	if is_finite(rim_val):
		mat.rim = rim_val
	if is_finite(rim_tint_val):
		mat.rim_tint = rim_tint_val
	if not is_finite(mat.roughness) or mat.roughness < 0.56:
		mat.roughness = 0.56
	if mat.emission_enabled and (not is_finite(mat.emission_energy_multiplier) or mat.emission_energy_multiplier > 0.25):
		mat.emission_energy_multiplier = 0.25


static func _apply_terrain_prop_rim(node: Node, rim_val: float, rim_tint_val: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var mat_ov: Material = mi.material_override
		if mat_ov is StandardMaterial3D and is_instance_valid(mat_ov):
			var ov_std: StandardMaterial3D = (mat_ov as StandardMaterial3D).duplicate() as StandardMaterial3D
			if ov_std != null and is_instance_valid(ov_std):
				_tune_terrain_clay_mat(ov_std, rim_val, rim_tint_val)
				mi.material_override = ov_std
		elif mi.mesh != null and is_instance_valid(mi.mesh):
			for s: int in range(mi.mesh.get_surface_count()):
				var existing_ov: Material = mi.get_surface_override_material(s)
				var base_mat: Material = existing_ov if (existing_ov != null and is_instance_valid(existing_ov)) else mi.mesh.surface_get_material(s)
				if base_mat is StandardMaterial3D and is_instance_valid(base_mat):
					var target: StandardMaterial3D = (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					if target != null and is_instance_valid(target):
						_tune_terrain_clay_mat(target, rim_val, rim_tint_val)
						mi.set_surface_override_material(s, target)
	for ch: Node in node.get_children():
		_apply_terrain_prop_rim(ch, rim_val, rim_tint_val)


static func build_fishing_dock(parent: Node3D, dock_origin: Vector3) -> Dictionary:
	var dock: Node3D = Node3D.new()
	dock.name = "FishingDock"
	var wood_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.52, 0.35, 0.19), 0.8)
	var dark_wood: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.36, 0.23, 0.12), 0.85)
	var lantern_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(1.0, 0.82, 0.35), 0.2, 0.0, Color(1.0, 0.72, 0.2))

	var safe_origin: Vector3 = _safe_pos(dock_origin)
	var dir_out: Vector3 = _safe_normalized_v3(Vector3(safe_origin.x, 0.0, safe_origin.z), Vector3.BACK)
	var yaw: float = atan2(dir_out.x, dir_out.z)
	dock.position = Vector3(safe_origin.x, 0.35, safe_origin.z)
	dock.rotation.y = yaw

	# Planks deck
	var deck: MeshInstance3D = PartMeshFactory._box(Vector3(2.4, 0.22, 6.2), wood_mat)
	deck.position = Vector3(0.0, 0.22, 2.2)
	dock.add_child(deck)

	# Support pilings
	for pz: float in [0.0, 2.2, 4.6]:
		for px: float in [-1.05, 1.05]:
			var post: MeshInstance3D = PartMeshFactory._cylinder(0.15, 1.5, dark_wood)
			post.position = Vector3(px, -0.25, pz)
			dock.add_child(post)

	# Lantern post at tip
	var lpost: MeshInstance3D = PartMeshFactory._cylinder(0.08, 1.6, dark_wood)
	lpost.position = Vector3(0.95, 1.0, 4.7)
	dock.add_child(lpost)
	var lantern: MeshInstance3D = PartMeshFactory._sphere(0.24, lantern_mat)
	lantern.position = Vector3(0.95, 1.82, 4.7)
	dock.add_child(lantern)

	# Fish splash ring in water beside dock (soft translucent ripple)
	var splash_ring: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = 0.68
	tm.outer_radius = 0.88
	tm.rings = 24
	tm.ring_segments = 8
	splash_ring.mesh = tm
	splash_ring.position = Vector3(0.0, -0.26, 6.2)
	var sp_mat: StandardMaterial3D = StandardMaterial3D.new()
	sp_mat.albedo_color = Color(0.58, 0.94, 1.0, 0.52)
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	splash_ring.material_override = sp_mat
	splash_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dock.add_child(splash_ring)

	# Moored bobbing wooden canoe beside the dock
	var boat: Node3D = Node3D.new()
	boat.name = "MooredBoat"
	var boat_glb: Node3D = AssetLib.spawn_model("wood_boat", 1.12)
	if boat_glb != null and is_instance_valid(boat_glb):
		_apply_terrain_prop_rim(boat_glb, 0.24, 0.34)
		boat.add_child(boat_glb)
	else:
		var hull: MeshInstance3D = PartMeshFactory._box(Vector3(1.0, 0.42, 3.0), wood_mat)
		hull.position.y = 0.21
		boat.add_child(hull)
	boat.position = Vector3(-2.35, -0.34, 3.5)
	boat.rotation.y = 0.22
	dock.add_child(boat)

	if parent != null and is_instance_valid(parent):
		parent.add_child(dock)
	var gather_pt: Vector3 = safe_origin + dir_out * 1.4
	gather_pt.y = get_surface_height(gather_pt.x, gather_pt.z)
	var splash_world: Vector3 = dock.position + Vector3(sin(yaw) * 6.2, -0.24, cos(yaw) * 6.2)
	return {
		"node": dock,
		"pos": gather_pt,
		"kind": "fish",
		"splash_pos": splash_world,
		"splash_ring": splash_ring,
		"boat": boat,
		"dock_yaw": yaw,
	}


static func build_fruit_tree(parent: Node3D, pos: Vector3, has_berries: bool, rng: RandomNumberGenerator) -> Node3D:
	var tree: Node3D = Node3D.new()
	var safe_pos: Vector3 = _safe_pos(pos)
	var y: float = get_surface_height(safe_pos.x, safe_pos.z)
	tree.position = Vector3(safe_pos.x, y, safe_pos.z)
	tree.rotation.y = rng.randf_range(0.0, TAU)
	var sc: float = rng.randf_range(0.88, 1.24)
	tree.scale = Vector3.ONE * sc

	var radial: float = Vector2(safe_pos.x, safe_pos.z).length()
	var is_coastal: bool = (not has_berries) and (y < 0.88 or radial > 31.5)
	if is_coastal:
		tree.add_child(FloraKit.make_palm(FloraKit.variant_at(safe_pos.x, safe_pos.z, FloraKit.PALM_VARIANTS), 0.95))
	else:
		tree.add_child(FloraKit.make_tree(FloraKit.variant_at(safe_pos.x, safe_pos.z, FloraKit.TREE_VARIANTS)))

	if has_berries:
		var bush_variant: int = FloraKit.variant_at(safe_pos.z, safe_pos.x, FloraKit.BUSH_VARIANTS)
		var bush_a: MeshInstance3D = FloraKit.make_berry_bush(bush_variant, 0.78)
		bush_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bush_a.position = Vector3(0.88, 0.0, 0.42)
		bush_a.rotation.y = rng.randf_range(0.0, TAU)
		tree.add_child(bush_a)
		var bush_b: MeshInstance3D = FloraKit.make_berry_bush(bush_variant, 0.68)
		bush_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bush_b.position = Vector3(-0.74, 0.0, -0.52)
		bush_b.rotation.y = rng.randf_range(0.0, TAU)
		tree.add_child(bush_b)

	if parent != null and is_instance_valid(parent):
		parent.add_child(tree)
	return tree


static func build_scenic_rock(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> Node3D:
	var rock: Node3D = Node3D.new()
	var safe_pos: Vector3 = _safe_pos(pos)
	var sc: float = rng.randf_range(0.78, 1.32)
	var y: float = get_surface_height(safe_pos.x, safe_pos.z)
	rock.position = Vector3(safe_pos.x, y - 0.14 * sc, safe_pos.z)
	rock.rotation.y = rng.randf_range(0.0, TAU)
	rock.add_child(FloraKit.make_rock(FloraKit.variant_at(safe_pos.x, safe_pos.z, FloraKit.ROCK_VARIANTS), sc))
	if parent != null and is_instance_valid(parent):
		parent.add_child(rock)
	return rock


static func build_animal_pen(parent: Node3D, center: Vector3, radius: float = 3.4) -> Node3D:
	var pen: Node3D = Node3D.new()
	pen.name = "AnimalPen"
	var safe_center: Vector3 = _safe_pos(center)
	var safe_radius: float = maxf(0.5, radius) if is_finite(radius) else 3.4
	var cy: float = get_surface_height(safe_center.x, safe_center.z)
	pen.position = Vector3(safe_center.x, cy, safe_center.z)

	# Warm straw floor disc
	var straw: MeshInstance3D = PartMeshFactory._cylinder(safe_radius - 0.25, 0.08, PartMeshFactory.make_solid_material(Color(0.82, 0.70, 0.38), 0.9))
	straw.position.y = 0.04
	pen.add_child(straw)

	var post_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.48, 0.31, 0.16), 0.85)
	var rail_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.62, 0.44, 0.24), 0.82)
	var count: int = 10
	for i: int in range(count):
		var a0: float = float(i) * TAU / float(count)
		var a1: float = float(i + 1) * TAU / float(count)
		var p0: Vector3 = Vector3(cos(a0) * safe_radius, 0.0, sin(a0) * safe_radius)
		var p1: Vector3 = Vector3(cos(a1) * safe_radius, 0.0, sin(a1) * safe_radius)

		var post: MeshInstance3D = PartMeshFactory._cylinder(0.11, 1.15, post_mat)
		post.position = p0 + Vector3(0.0, 0.55, 0.0)
		pen.add_child(post)

		# Leave one gate opening facing the village center (i == 0)
		if i == 0:
			continue
		var mid: Vector3 = (p0 + p1) * 0.5
		var seg_len: float = p0.distance_to(p1)
		var seg_yaw: float = atan2(p1.x - p0.x, p1.z - p0.z)
		for ry: float in [0.42, 0.82]:
			var rail: MeshInstance3D = PartMeshFactory._box(Vector3(0.09, 0.11, seg_len), rail_mat)
			rail.position = mid + Vector3(0.0, ry, 0.0)
			rail.rotation.y = seg_yaw
			pen.add_child(rail)

	if parent != null and is_instance_valid(parent):
		parent.add_child(pen)
	return pen


static func build_village_plaza_disc(parent: Node3D, center: Vector3, radius: float = 5.4) -> Node3D:
	var plaza: Node3D = Node3D.new()
	plaza.name = "VillagePlaza"
	var safe_center: Vector3 = _safe_pos(center)
	var safe_radius: float = maxf(0.25, radius) if is_finite(radius) else 5.4
	var cy: float = get_surface_height(safe_center.x, safe_center.z)
	plaza.position = Vector3(safe_center.x, cy + 0.025, safe_center.z)

	var dirt_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.60, 0.48, 0.31), 0.94)
	var disc: MeshInstance3D = PartMeshFactory._cylinder(safe_radius, 0.04, dirt_mat)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plaza.add_child(disc)

	# Inner worn hearth ring
	var inner_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.50, 0.39, 0.25), 0.96)
	var inner: MeshInstance3D = PartMeshFactory._cylinder(safe_radius * 0.56, 0.045, inner_mat)
	inner.position.y = 0.008
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plaza.add_child(inner)

	if parent != null and is_instance_valid(parent):
		parent.add_child(plaza)
	return plaza


static func build_dirt_path(parent: Node3D, start_pt: Vector3, end_pt: Vector3, width: float = 1.25, step_spacing: float = 1.35) -> Node3D:
	var path_root: Node3D = Node3D.new()
	path_root.name = "DirtPath"
	var safe_start: Vector3 = _safe_pos(start_pt)
	var safe_end: Vector3 = _safe_pos(end_pt)
	var safe_width: float = maxf(0.1, width) if is_finite(width) else 1.25
	var safe_spacing: float = maxf(0.1, step_spacing) if is_finite(step_spacing) else 1.35
	var flat_a: Vector2 = Vector2(safe_start.x, safe_start.z)
	var flat_b: Vector2 = Vector2(safe_end.x, safe_end.z)
	var total_len: float = flat_a.distance_to(flat_b)
	if not is_finite(total_len) or total_len < 0.8:
		if parent != null and is_instance_valid(parent):
			parent.add_child(path_root)
		return path_root

	var steps: int = maxi(2, int(ceil(total_len / safe_spacing)))
	var dir_2d: Vector2 = (flat_b - flat_a) / total_len
	var perp_2d: Vector2 = Vector2(-dir_2d.y, dir_2d.x)

	var mat_a: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.68, 0.61, 0.48), 0.88)
	mat_a.rim_enabled = true
	mat_a.rim = 0.16
	var mat_b: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.58, 0.52, 0.41), 0.90)
	mat_b.rim_enabled = true
	mat_b.rim = 0.14
	var cyl_mesh: CylinderMesh = CylinderMesh.new()
	cyl_mesh.top_radius = safe_width * 0.42
	cyl_mesh.bottom_radius = safe_width * 0.50
	cyl_mesh.height = 0.09
	cyl_mesh.radial_segments = 12

	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var sway: float = sin(t * PI * 2.0 + float(safe_start.x) * 0.2) * 0.28 * sin(t * PI)
		var p2: Vector2 = flat_a.lerp(flat_b, t) + perp_2d * sway
		if is_water(p2.x, p2.y):
			continue
		var py: float = get_surface_height(p2.x, p2.y)
		var slab: MeshInstance3D = MeshInstance3D.new()
		slab.mesh = cyl_mesh
		var s_sc: float = 0.88 + 0.18 * absf(sin(float(i) * 1.7))
		var surf_n: Vector3 = _get_terrain_normal(p2.x, p2.y)
		var ref: Vector3 = Vector3.RIGHT if absf(surf_n.dot(Vector3.UP)) > 0.92 else Vector3.UP
		var x_ax: Vector3 = _safe_normalized_v3(ref.cross(surf_n), Vector3.RIGHT)
		var z_ax: Vector3 = _safe_normalized_v3(x_ax.cross(surf_n), Vector3.BACK)
		var base_b: Basis = Basis(x_ax, surf_n, z_ax).rotated(surf_n, sin(float(i) * 2.3) * 0.55)
		slab.basis = base_b.scaled(Vector3(s_sc, 1.0, s_sc * 1.12))
		slab.position = Vector3(p2.x, py + 0.01, p2.y)
		slab.material_override = mat_a if (i % 2 == 0) else mat_b
		slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		path_root.add_child(slab)

	if parent != null and is_instance_valid(parent):
		parent.add_child(path_root)
	return path_root


static func scatter_flora_border(parent: Node3D, center: Vector3, inner_r: float, outer_r: float, count: int, rng: RandomNumberGenerator, avoid_angles: Array[float] = []) -> Node3D:
	var group: Node3D = Node3D.new()
	group.name = "FloraBorder"
	var safe_center: Vector3 = _safe_pos(center)
	var safe_count: int = maxi(0, count)
	var safe_inner: float = maxf(0.0, inner_r) if is_finite(inner_r) else 0.0
	var safe_outer: float = maxf(safe_inner, outer_r) if is_finite(outer_r) else safe_inner
	var placed: int = 0
	var attempts: int = 0
	while placed < safe_count and attempts < safe_count * 3:
		attempts += 1
		var ang: float = rng.randf_range(0.0, TAU)
		var skip: bool = false
		for av: float in avoid_angles:
			if not is_finite(av):
				continue
			var d_ang: float = absf(wrapf(ang - av, -PI, PI))
			if d_ang < 0.42:
				skip = true
				break
		if skip:
			continue
		var rad: float = rng.randf_range(safe_inner, safe_outer)
		var px: float = safe_center.x + cos(ang) * rad
		var pz: float = safe_center.z + sin(ang) * rad
		if is_water(px, pz):
			continue
		var py: float = get_surface_height(px, pz)
		var is_flower: bool = (placed % 2 == 0)
		var sc: float = rng.randf_range(0.75, 1.15) if is_flower else rng.randf_range(0.82, 1.28)
		var prop: MeshInstance3D = FloraKit.make_flowers(placed / 2, sc) if is_flower else FloraKit.make_fern(placed / 2, sc)
		prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.position = Vector3(px, py - 0.02, pz)
		prop.rotation.y = rng.randf_range(0.0, TAU)
		group.add_child(prop)
		placed += 1

	if parent != null and is_instance_valid(parent):
		parent.add_child(group)
	return group
