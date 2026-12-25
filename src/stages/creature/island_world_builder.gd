extends RefCounted

const ISLAND_RADIUS: float = 58.0
const WATER_LEVEL: float = 0.25
const LAGOON_CENTER: Vector2 = Vector2(18.0, 14.0)
const LAGOON_RADIUS: float = 10.5
const GROVE_CENTER: Vector2 = Vector2(-18.0, -14.0)
const GROVE_RADIUS: float = 15.0
const RIDGE_CENTER: Vector2 = Vector2(-14.0, 20.0)
const RIDGE_RADIUS: float = 18.0

enum Biome {
	BEACH,
	LAGOON,
	FOREST,
	MUSHROOM_GROVE,
	ROCKY_RIDGE,
}


static func sample_height(x: float, z: float) -> float:
	if not is_finite(x) or not is_finite(z):
		return 0.0
	var r: float = sqrt(x * x + z * z)
	if not is_finite(r):
		return 0.0
	var falloff: float = clampf(1.0 - (r / ISLAND_RADIUS), -0.45, 1.0)
	var base_elev: float = falloff * 3.85

	# Gentle rolling hills
	var hills: float = sin(x * 0.085) * cos(z * 0.075) * 1.9 + sin((x + z) * 0.055) * 1.15
	var h: float = base_elev + hills * clampf(falloff + 0.18, 0.0, 1.0)

	# Rocky ridge highland uplift (SW/S sector)
	var d_ridge: float = Vector2(x, z).distance_to(RIDGE_CENTER)
	if d_ridge < RIDGE_RADIUS:
		var rt: float = 1.0 - (d_ridge / RIDGE_RADIUS)
		var ridge_shape: float = rt * rt * (3.6 + 0.85 * absf(sin(x * 0.22 - z * 0.18)))
		h += ridge_shape * clampf(falloff + 0.1, 0.0, 1.0)

	# Glowing mushroom grove soft terraced basin (NW sector)
	var d_grove: float = Vector2(x, z).distance_to(GROVE_CENTER)
	if d_grove < GROVE_RADIUS:
		var gt: float = 1.0 - (d_grove / GROVE_RADIUS)
		h = lerpf(h, 2.35 + sin(x * 0.16) * cos(z * 0.16) * 0.55, gt * 0.55)

	# Inland lagoon depression (SE sector)
	var d_lagoon: float = Vector2(x, z).distance_to(LAGOON_CENTER)
	if d_lagoon < LAGOON_RADIUS:
		var lt: float = 1.0 - (d_lagoon / LAGOON_RADIUS)
		h -= lt * lt * 3.8

	# Keep center nest plateau welcoming and clearly above 2.0 (backward-compatible)
	var d_center: float = r
	if d_center < 6.5:
		var ct: float = 1.0 - (d_center / 6.5)
		h = lerpf(h, 3.6, ct * 0.65)

	return h if is_finite(h) else 0.0


static func sample_normal(x: float, z: float) -> Vector3:
	if not is_finite(x) or not is_finite(z):
		return Vector3.UP
	var eps: float = 0.65
	var h_l: float = sample_height(x - eps, z)
	var h_r: float = sample_height(x + eps, z)
	var h_d: float = sample_height(x, z - eps)
	var h_u: float = sample_height(x, z + eps)
	var n: Vector3 = Vector3(h_l - h_r, 2.0 * eps, h_d - h_u)
	if not n.is_finite() or n.length_squared() <= 1e-12:
		return Vector3.UP
	return n.normalized()


static func sample_biome(x: float, z: float, h: float) -> int:
	if not is_finite(x) or not is_finite(z) or not is_finite(h):
		return Biome.BEACH
	var d_lagoon: float = Vector2(x, z).distance_to(LAGOON_CENTER)
	if d_lagoon < LAGOON_RADIUS * 0.86 and h < 0.78:
		return Biome.LAGOON
	if h < 0.78:
		return Biome.BEACH
	var d_grove: float = Vector2(x, z).distance_to(GROVE_CENTER)
	if d_grove < GROVE_RADIUS * 0.92:
		return Biome.MUSHROOM_GROVE
	var d_ridge: float = Vector2(x, z).distance_to(RIDGE_CENTER)
	if h > 4.25 or (d_ridge < RIDGE_RADIUS * 0.78 and h > 3.1):
		return Biome.ROCKY_RIDGE
	return Biome.FOREST


static func get_biome_name(biome: int) -> String:
	match biome:
		Biome.BEACH:
			return "Sonnenstrand"
		Biome.LAGOON:
			return "Lagune"
		Biome.MUSHROOM_GROVE:
			return "Leuchtpilz-Hain"
		Biome.ROCKY_RIDGE:
			return "Felsgrat"
		_:
			return "Urwald"


static func build_world(parent: Node3D) -> Dictionary:
	var result: Dictionary = {}
	if not is_instance_valid(parent):
		return result

	# Environment & Procedural Sky with calibrated ACES Filmic Tonemapping & Soft Bloom
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	var sky: Sky = Sky.new()
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.14, 0.36, 0.68)
	sky_mat.sky_horizon_color = Color(0.56, 0.78, 0.88)
	sky_mat.ground_horizon_color = Color(0.30, 0.60, 0.70)
	sky_mat.ground_bottom_color = Color(0.08, 0.28, 0.46)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.35
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.14
	env.adjustment_brightness = 0.97
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.70, 0.82)
	env.ambient_light_energy = 0.48
	env.fog_enabled = true
	env.fog_light_color = Color(0.54, 0.76, 0.84)
	env.fog_density = 0.0032
	env_node.environment = env
	parent.add_child(env_node)
	result["env"] = env

	# Primary Sun / Moon directional light
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 35.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.06
	sun.shadow_enabled = true
	parent.add_child(sun)
	result["sun"] = sun

	# Soft fill / moonlight
	var moon: DirectionalLight3D = DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-35.0, -140.0, 0.0)
	moon.light_color = Color(0.45, 0.62, 0.98)
	moon.light_energy = 0.0
	moon.shadow_enabled = false
	parent.add_child(moon)
	result["moon"] = moon

	# Terrain mesh via SurfaceTool (split inland grass/rock and sandy shores for true PBR Sand vs Grass)
	var grid_n: int = 58
	var span: float = ISLAND_RADIUS * 2.25
	var step: float = span / float(grid_n)
	var st_land: SurfaceTool = SurfaceTool.new()
	st_land.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_sand: SurfaceTool = SurfaceTool.new()
	st_sand.begin(Mesh.PRIMITIVE_TRIANGLES)

	for gz: int in range(grid_n):
		for gx: int in range(grid_n):
			var x0: float = -span * 0.5 + float(gx) * step
			var z0: float = -span * 0.5 + float(gz) * step
			var x1: float = x0 + step
			var z1: float = z0 + step

			var p00: Vector3 = Vector3(x0, sample_height(x0, z0), z0)
			var p10: Vector3 = Vector3(x1, sample_height(x1, z0), z0)
			var p01: Vector3 = Vector3(x0, sample_height(x0, z1), z1)
			var p11: Vector3 = Vector3(x1, sample_height(x1, z1), z1)

			_route_terrain_tri(st_land, st_sand, p00, p10, p11)
			_route_terrain_tri(st_land, st_sand, p00, p11, p01)

	st_land.generate_normals()
	var terrain: MeshInstance3D = MeshInstance3D.new()
	terrain.name = "IslandTerrain"
	terrain.mesh = st_land.commit()
	var tmat: StandardMaterial3D = AssetLib.make_grass_material(0.14, Color(1.0, 1.0, 1.0))
	tmat.vertex_color_use_as_albedo = true
	tmat.roughness = 0.86
	terrain.material_override = tmat
	parent.add_child(terrain)

	st_sand.generate_normals()
	var sand_terrain: MeshInstance3D = MeshInstance3D.new()
	sand_terrain.name = "IslandSandShores"
	sand_terrain.mesh = st_sand.commit()
	var smat: StandardMaterial3D = AssetLib.make_sand_material(0.18)
	smat.vertex_color_use_as_albedo = true
	sand_terrain.material_override = smat
	parent.add_child(sand_terrain)

	# High-fidelity animated stylized ocean + lagoon water shader
	var water: MeshInstance3D = MeshInstance3D.new()
	water.name = "OceanWater"
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(260.0, 260.0)
	pm.subdivide_width = 48
	pm.subdivide_depth = 48
	water.mesh = pm
	water.position = Vector3(0.0, WATER_LEVEL, 0.0)
	var wmat: ShaderMaterial = ShaderMaterial.new()
	var water_shader: Shader = load("res://src/shaders/stylized_water.gdshader") as Shader
	if is_instance_valid(water_shader):
		wmat.shader = water_shader
	water.material_override = wmat
	parent.add_child(water)
	result["water_mat"] = wmat

	# Lovingly placed instanced 3D wildflowers & grass tufts across sunlit meadow (MultiMeshInstance3D)
	var mm_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mm_inst.name = "MeadowWildflowers"
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var tuft_mesh: SphereMesh = SphereMesh.new()
	tuft_mesh.radius = 0.085
	tuft_mesh.height = 0.14
	tuft_mesh.radial_segments = 8
	tuft_mesh.rings = 5
	mm.mesh = tuft_mesh
	var f_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	f_rng.seed = 31415
	var t_transforms: Array[Transform3D] = []
	var t_colors: Array[Color] = []
	var f_pal: Array[Color] = [
		Color(0.32, 0.82, 0.36), Color(0.42, 0.88, 0.38),
		Color(1.0, 0.88, 0.28), Color(1.0, 0.54, 0.68), Color(0.62, 0.88, 1.0),
	]
	for ti: int in range(360):
		var a: float = f_rng.randf_range(0.0, TAU)
		var d: float = f_rng.randf_range(3.5, ISLAND_RADIUS * 0.78)
		var fx: float = cos(a) * d
		var fz: float = sin(a) * d
		var fy: float = sample_height(fx, fz)
		if fy < WATER_LEVEL + 0.35 or sample_biome(fx, fz, fy) != Biome.FOREST:
			continue
		var xf: Transform3D = Transform3D(Basis().rotated(Vector3.UP, f_rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * f_rng.randf_range(0.7, 1.35)), Vector3(fx, fy + 0.14, fz))
		t_transforms.append(xf)
		t_colors.append(f_pal[ti % f_pal.size()])
	mm.instance_count = t_transforms.size()
	for idx: int in range(t_transforms.size()):
		mm.set_instance_transform(idx, t_transforms[idx])
		mm.set_instance_color(idx, t_colors[idx])
	var fmat: StandardMaterial3D = StandardMaterial3D.new()
	fmat.vertex_color_use_as_albedo = true
	fmat.roughness = 0.75
	mm_inst.multimesh = mm
	mm_inst.material_override = fmat
	parent.add_child(mm_inst)

	# Living-world tactile clay polish: shoreline foam, grass tufts & coastal pebbles
	_build_shoreline_foam(parent)
	_build_grass_tufts(parent)
	_build_coastal_pebbles(parent)

	# Biome flora & props
	var glow_mats: Array[StandardMaterial3D] = []
	var berries: Array[Dictionary] = []
	_populate_biomes(parent, glow_mats, berries)
	result["glow_mats"] = glow_mats
	result["berries"] = berries

	return result


static func _build_shoreline_foam(parent: Node3D) -> void:
	if not is_instance_valid(parent):
		return
	var segments: int = 112
	var coast_r: Array[float] = []
	coast_r.resize(segments)

	# Find the outermost island coastline crossing (h == WATER_LEVEL) for each angle
	for i: int in range(segments):
		var ang: float = (float(i) / float(segments)) * TAU
		var cx: float = cos(ang)
		var cz: float = sin(ang)
		var r_hi: float = 64.0
		var r_lo: float = 30.0
		var scan_r: float = r_hi
		var found_cross: bool = false
		while scan_r >= 30.0:
			var cur_h: float = sample_height(cx * scan_r, cz * scan_r)
			if cur_h > WATER_LEVEL:
				r_lo = scan_r
				r_hi = minf(64.0, scan_r + 0.8)
				found_cross = true
				break
			scan_r -= 0.8
		if found_cross:
			for _bs: int in range(12):
				var mid: float = (r_lo + r_hi) * 0.5
				if sample_height(cx * mid, cz * mid) > WATER_LEVEL:
					r_lo = mid
				else:
					r_hi = mid
			coast_r[i] = (r_lo + r_hi) * 0.5
		else:
			coast_r[i] = 48.0

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var col_outer: Color = Color(0.70, 0.95, 1.0, 0.0)
	var col_mid: Color = Color(0.82, 0.97, 1.0, 0.44)
	var col_crest: Color = Color(0.95, 0.99, 1.0, 0.78)
	var col_inner: Color = Color(0.88, 0.97, 0.99, 0.0)

	var ring0: PackedVector3Array = PackedVector3Array()
	var ring1: PackedVector3Array = PackedVector3Array()
	var ring2: PackedVector3Array = PackedVector3Array()
	var ring3: PackedVector3Array = PackedVector3Array()
	ring0.resize(segments)
	ring1.resize(segments)
	ring2.resize(segments)
	ring3.resize(segments)
	for i: int in range(segments):
		var ang: float = (float(i) / float(segments)) * TAU
		var cx: float = cos(ang)
		var cz: float = sin(ang)
		var cr: float = coast_r[i]

		var r0: float = cr + 2.35 + sin(ang * 5.0) * 0.45 + cos(ang * 11.0 + 0.7) * 0.28
		var r1: float = cr + 1.05 + sin(ang * 6.0 + 0.5) * 0.26
		var r2: float = cr + 0.22 + sin(ang * 7.0 + 1.2) * 0.18
		var r3: float = cr - 0.95 - sin(ang * 6.0 - 0.4) * 0.22

		var inner_x: float = cx * r3
		var inner_z: float = cz * r3
		var inner_y: float = maxf(WATER_LEVEL + 0.042, sample_height(inner_x, inner_z) + 0.030)

		ring0[i] = Vector3(cx * r0, WATER_LEVEL + 0.032, cz * r0)
		ring1[i] = Vector3(cx * r1, WATER_LEVEL + 0.044, cz * r1)
		ring2[i] = Vector3(cx * r2, WATER_LEVEL + 0.058, cz * r2)
		ring3[i] = Vector3(inner_x, inner_y, inner_z)

	var ring_cols: Array[Color] = [col_outer, col_mid, col_crest, col_inner]
	var all_rings: Array[PackedVector3Array] = [ring0, ring1, ring2, ring3]
	for band: int in range(3):
		var outer_ring: PackedVector3Array = all_rings[band]
		var inner_ring: PackedVector3Array = all_rings[band + 1]
		var c_out: Color = ring_cols[band]
		var c_in: Color = ring_cols[band + 1]
		for i: int in range(segments):
			var next_i: int = (i + 1) % segments
			var o0: Vector3 = outer_ring[i]
			var o1: Vector3 = outer_ring[next_i]
			var i0: Vector3 = inner_ring[i]
			var i1: Vector3 = inner_ring[next_i]

			st.set_normal(Vector3.UP)
			st.set_color(c_out)
			st.add_vertex(o0)
			st.set_normal(Vector3.UP)
			st.set_color(c_out)
			st.add_vertex(o1)
			st.set_normal(Vector3.UP)
			st.set_color(c_in)
			st.add_vertex(i1)

			st.set_normal(Vector3.UP)
			st.set_color(c_out)
			st.add_vertex(o0)
			st.set_normal(Vector3.UP)
			st.set_color(c_in)
			st.add_vertex(i1)
			st.set_normal(Vector3.UP)
			st.set_color(c_in)
			st.add_vertex(i0)

	var foam_mesh: ArrayMesh = st.commit()
	var foam_inst: MeshInstance3D = MeshInstance3D.new()
	foam_inst.name = "ShorelineFoam"
	foam_inst.mesh = foam_mesh
	foam_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var foam_mat: StandardMaterial3D = StandardMaterial3D.new()
	foam_mat.vertex_color_use_as_albedo = true
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	foam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	foam_mat.roughness = 0.26
	foam_mat.metallic = 0.04
	foam_mat.render_priority = 1
	foam_inst.material_override = foam_mat
	parent.add_child(foam_inst)


static func _build_grass_tuft_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var blade_angles: Array[float] = [0.0, 2.12, 4.18]
	var blade_heights: Array[float] = [0.38, 0.31, 0.43]
	var blade_leans: Array[float] = [0.16, 0.19, 0.14]
	var blade_radii: Array[float] = [0.056, 0.050, 0.058]

	var col_base: Color = Color(0.72, 0.78, 0.68)
	var col_mid: Color = Color(0.90, 0.96, 0.86)
	var col_tip: Color = Color(1.0, 1.0, 0.96)

	for bi: int in range(3):
		var ang: float = blade_angles[bi]
		var dir: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
		var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
		var h: float = blade_heights[bi]
		var lean: float = blade_leans[bi]
		var r0: float = blade_radii[bi]
		var r1: float = r0 * 0.62

		var base_c: Vector3 = dir * 0.04 + Vector3(0.0, -0.02, 0.0)
		var mid_c: Vector3 = dir * (0.04 + lean * 0.42) + Vector3(0.0, h * 0.56, 0.0)
		var tip: Vector3 = dir * (0.04 + lean) + Vector3(0.0, h, 0.0)

		# 3-sided plump clay prism ring helper
		var b_ring: Array[Vector3] = [
			base_c + dir * r0,
			base_c - dir * (r0 * 0.55) + side * (r0 * 0.86),
			base_c - dir * (r0 * 0.55) - side * (r0 * 0.86),
		]
		var m_ring: Array[Vector3] = [
			mid_c + dir * r1,
			mid_c - dir * (r1 * 0.55) + side * (r1 * 0.86),
			mid_c - dir * (r1 * 0.55) - side * (r1 * 0.86),
		]

		for si: int in range(3):
			var ns: int = (si + 1) % 3
			var v0: Vector3 = b_ring[si]
			var v1: Vector3 = b_ring[ns]
			var v2: Vector3 = m_ring[ns]
			var v3: Vector3 = m_ring[si]

			# Lower quad (CW outward winding for Godot 4)
			st.set_color(col_base)
			st.add_vertex(v0)
			st.set_color(col_base)
			st.add_vertex(v1)
			st.set_color(col_mid)
			st.add_vertex(v2)

			st.set_color(col_base)
			st.add_vertex(v0)
			st.set_color(col_mid)
			st.add_vertex(v2)
			st.set_color(col_mid)
			st.add_vertex(v3)

			# Upper tapered tip triangle (CW outward winding)
			st.set_color(col_mid)
			st.add_vertex(v3)
			st.set_color(col_mid)
			st.add_vertex(v2)
			st.set_color(col_tip)
			st.add_vertex(tip)

	st.generate_normals()
	return st.commit()


static func _build_grass_tufts(parent: Node3D) -> void:
	if not is_instance_valid(parent):
		return
	var target_count: int = 140
	var g_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	g_rng.seed = 27182

	var g_pal: Array[Color] = [
		Color(0.28, 0.72, 0.30),
		Color(0.36, 0.80, 0.34),
		Color(0.44, 0.84, 0.32),
		Color(0.24, 0.64, 0.30),
		Color(0.50, 0.86, 0.38),
	]

	var g_transforms: Array[Transform3D] = []
	var g_colors: Array[Color] = []
	var attempts: int = 0
	while g_transforms.size() < target_count and attempts < 1400:
		attempts += 1
		var ang: float = g_rng.randf_range(0.0, TAU)
		var dist: float = sqrt(g_rng.randf()) * (ISLAND_RADIUS * 0.82)
		if dist < 3.6:
			continue
		var gx: float = cos(ang) * dist
		var gz: float = sin(ang) * dist
		var gy: float = sample_height(gx, gz)
		if gy < WATER_LEVEL + 0.45:
			continue
		if sample_biome(gx, gz, gy) != Biome.FOREST:
			continue
		var gn: Vector3 = sample_normal(gx, gz)
		if gn.y < 0.88:
			continue
		var up_raw: Vector3 = Vector3.UP.lerp(gn, 0.35)
		var up_dir: Vector3 = up_raw.normalized() if (up_raw.is_finite() and up_raw.length_squared() > 1e-12) else Vector3.UP
		var yaw_basis: Basis = Basis(Vector3.UP, g_rng.randf_range(0.0, TAU))
		var tilt_basis: Basis = Basis(Quaternion(Vector3.UP, up_dir))
		var sc: float = g_rng.randf_range(0.78, 1.28)
		var sy: float = sc * g_rng.randf_range(0.88, 1.22)
		var xf: Transform3D = Transform3D(tilt_basis * yaw_basis * Basis.from_scale(Vector3(sc, sy, sc)), Vector3(gx, gy - 0.03, gz))
		g_transforms.append(xf)
		g_colors.append(g_pal[g_transforms.size() % g_pal.size()])

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _build_grass_tuft_mesh()
	mm.instance_count = g_transforms.size()
	for idx: int in range(g_transforms.size()):
		mm.set_instance_transform(idx, g_transforms[idx])
		mm.set_instance_color(idx, g_colors[idx])

	var gmat: StandardMaterial3D = StandardMaterial3D.new()
	gmat.vertex_color_use_as_albedo = true
	gmat.roughness = 0.78

	var mm_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mm_inst.name = "MeadowGrassTufts"
	mm_inst.multimesh = mm
	mm_inst.material_override = gmat
	mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mm_inst)


static func _build_coastal_pebbles(parent: Node3D) -> void:
	if not is_instance_valid(parent):
		return
	var target_count: int = 55
	var p_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	p_rng.seed = 16180

	var p_pal: Array[Color] = [
		Color(0.84, 0.79, 0.70),
		Color(0.72, 0.68, 0.63),
		Color(0.58, 0.63, 0.68),
		Color(0.86, 0.76, 0.68),
		Color(0.48, 0.52, 0.55),
	]

	var p_transforms: Array[Transform3D] = []
	var p_colors: Array[Color] = []
	var attempts: int = 0
	while p_transforms.size() < target_count and attempts < 1400:
		attempts += 1
		var ang: float = p_rng.randf_range(0.0, TAU)
		var dist: float = p_rng.randf_range(30.0, ISLAND_RADIUS * 1.04)
		var px: float = cos(ang) * dist
		var pz: float = sin(ang) * dist
		var py: float = sample_height(px, pz)
		if py < WATER_LEVEL + 0.04 or py >= 0.78:
			continue
		if sample_biome(px, pz, py) != Biome.BEACH:
			continue
		var pn: Vector3 = sample_normal(px, pz)
		if pn.y < 0.88:
			continue
		var up_raw: Vector3 = Vector3.UP.lerp(pn, 0.65)
		var up_dir: Vector3 = up_raw.normalized() if (up_raw.is_finite() and up_raw.length_squared() > 1e-12) else Vector3.UP
		var yaw_basis: Basis = Basis(Vector3.UP, p_rng.randf_range(0.0, TAU))
		var tilt_basis: Basis = Basis(Quaternion(Vector3.UP, up_dir))
		var sx: float = p_rng.randf_range(0.85, 1.65)
		var sy: float = p_rng.randf_range(0.38, 0.62)
		var sz: float = p_rng.randf_range(0.72, 1.45)
		var xf: Transform3D = Transform3D(tilt_basis * yaw_basis * Basis.from_scale(Vector3(sx, sy, sz)), Vector3(px, py + 0.04 * sy, pz))
		p_transforms.append(xf)
		p_colors.append(p_pal[p_transforms.size() % p_pal.size()])

	var pebble_mesh: SphereMesh = SphereMesh.new()
	pebble_mesh.radius = 0.16
	pebble_mesh.height = 0.24
	pebble_mesh.radial_segments = 8
	pebble_mesh.rings = 5

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pebble_mesh
	mm.instance_count = p_transforms.size()
	for idx: int in range(p_transforms.size()):
		mm.set_instance_transform(idx, p_transforms[idx])
		mm.set_instance_color(idx, p_colors[idx])

	var pmat: StandardMaterial3D = StandardMaterial3D.new()
	pmat.vertex_color_use_as_albedo = true
	pmat.roughness = 0.68

	var pm_inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	pm_inst.name = "CoastalPebbles"
	pm_inst.multimesh = mm
	pm_inst.material_override = pmat
	pm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(pm_inst)


static func _route_terrain_tri(st_land: SurfaceTool, st_sand: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var cen: Vector3 = (a + b + c) / 3.0
	var cen_biome: int = sample_biome(cen.x, cen.z, cen.y)
	var is_shore: bool = (cen_biome == Biome.BEACH or cen_biome == Biome.LAGOON or cen.y < 0.88)
	var st: SurfaceTool = st_sand if is_shore else st_land
	for v: Vector3 in [a, b, c]:
		var biome: int = sample_biome(v.x, v.z, v.y)
		var col: Color
		if is_shore:
			if biome == Biome.LAGOON and v.y <= WATER_LEVEL:
				col = Color(0.44, 0.72, 0.76)
			elif biome == Biome.LAGOON:
				col = Color(0.76, 0.86, 0.78)
			else:
				col = Color(0.92, 0.85, 0.72)
		else:
			match biome:
				Biome.LAGOON:
					col = Color(0.68, 0.86, 0.78) if v.y > WATER_LEVEL else Color(0.24, 0.56, 0.62)
				Biome.BEACH:
					col = Color(0.94, 0.85, 0.58)
				Biome.MUSHROOM_GROVE:
					col = Color(0.20, 0.44, 0.50)
				Biome.ROCKY_RIDGE:
					col = Color(0.54, 0.55, 0.58) if v.y < 5.2 else Color(0.74, 0.76, 0.80)
				_:
					var tint: float = clampf((v.y - 0.8) / 3.2, 0.0, 1.0)
					col = Color(0.28, 0.74, 0.36).lerp(Color(0.20, 0.56, 0.32), tint)
		st.set_color(col)
		st.add_vertex(v)


static func _populate_biomes(parent: Node3D, glow_mats: Array[StandardMaterial3D], berries: Array[Dictionary]) -> void:
	if not is_instance_valid(parent):
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9027

	var reed_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.26, 0.72, 0.54), 0.58)
	var mush_cap_cyan: StandardMaterial3D = PartMeshFactory.make_solid_material(
		Color(0.25, 0.92, 0.95), 0.28, 0.05, Color(0.18, 0.88, 0.95)
	)
	var mush_cap_violet: StandardMaterial3D = PartMeshFactory.make_solid_material(
		Color(0.74, 0.38, 0.98), 0.28, 0.05, Color(0.68, 0.28, 0.98)
	)
	glow_mats.append(mush_cap_cyan)
	glow_mats.append(mush_cap_violet)

	# 1. Forest trees, rocky boulders, coastal palms, lagoon reeds
	for i: int in range(62):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(6.8, ISLAND_RADIUS * 0.84)
		var tx: float = cos(ang) * dist
		var tz: float = sin(ang) * dist
		var ty: float = sample_height(tx, tz)
		if ty < WATER_LEVEL + 0.18:
			continue
		# Keep immediate camera-behind-spawn corridor clear for cinematic framing
		if tz > 3.0 and tz < 16.0 and absf(tx) < 7.5:
			continue
		var biome: int = sample_biome(tx, tz, ty)
		if biome != Biome.FOREST and biome != Biome.ROCKY_RIDGE and biome != Biome.BEACH and biome != Biome.LAGOON:
			continue
		var prop: Node3D = Node3D.new()
		prop.position = Vector3(tx, ty, tz)
		prop.rotation.y = rng.randf_range(0.0, TAU)

		if biome == Biome.FOREST:
			var h_scale: float = rng.randf_range(0.85, 1.35)
			var tree_tints: Array[Color] = [Color(1.0, 1.0, 1.0), Color(1.0, 0.86, 0.68), Color(0.82, 1.0, 0.96)]
			var tree_m: Node3D = AssetLib.spawn_model("stylized_tree", h_scale, tree_tints[i % tree_tints.size()])
			if is_instance_valid(tree_m):
				prop.add_child(tree_m)
			# Add cozy fern tuft nestling near tree roots
			if i % 2 == 0:
				var root_fern: Node3D = AssetLib.spawn_model("fern_tuft", rng.randf_range(0.70, 1.08), Color(0.88, 1.0, 0.88))
				if is_instance_valid(root_fern):
					root_fern.position = Vector3(rng.randf_range(0.65, 1.15), -0.04, rng.randf_range(-0.6, 0.6))
					root_fern.rotation.y = rng.randf_range(0.0, TAU)
					prop.add_child(root_fern)
		elif biome == Biome.ROCKY_RIDGE:
			var r_sc: float = rng.randf_range(0.85, 1.65)
			var rock_m: Node3D = AssetLib.spawn_model("sculpted_rock", r_sc)
			if is_instance_valid(rock_m):
				rock_m.position.y = r_sc * 0.25
				prop.add_child(rock_m)
		elif biome == Biome.BEACH:
			var palm_sc: float = rng.randf_range(0.84, 1.22)
			var palm_m: Node3D = AssetLib.spawn_model("palm_tree", palm_sc)
			if is_instance_valid(palm_m):
				prop.add_child(palm_m)
		elif biome == Biome.LAGOON:
			for ri: int in range(3):
				var reed: MeshInstance3D = PartMeshFactory._capsule(0.06, rng.randf_range(0.9, 1.5), reed_mat)
				if is_instance_valid(reed):
					reed.position = Vector3(float(ri - 1) * 0.18, 0.55, rng.randf_range(-0.15, 0.15))
					prop.add_child(reed)
		else:
			prop.free()
			continue

		if prop.get_child_count() == 0:
			prop.free()
			continue
		parent.add_child(prop)

	# 2. Dedicated Glowing Mushroom Grove props
	for mi: int in range(18):
		var mang: float = rng.randf_range(0.0, TAU)
		var mdist: float = rng.randf_range(1.5, GROVE_RADIUS * 0.85)
		var mx: float = GROVE_CENTER.x + cos(mang) * mdist
		var mz: float = GROVE_CENTER.y + sin(mang) * mdist
		var my: float = sample_height(mx, mz)
		if my < WATER_LEVEL + 0.35:
			continue
		var mush: Node3D = Node3D.new()
		mush.position = Vector3(mx, my, mz)
		mush.rotation.y = rng.randf_range(0.0, TAU)
		var sc: float = rng.randf_range(0.75, 1.45)
		var is_teal: bool = (mi % 2 == 0)
		var m_glb: Node3D = AssetLib.spawn_model("alien_mushroom", sc, Color(1.0, 1.0, 1.0))
		if is_instance_valid(m_glb):
			_style_alien_mushroom(m_glb, is_teal)
			mush.add_child(m_glb)
			parent.add_child(mush)
		else:
			mush.free()

	# 3. Sweeping stone_arch vista framing key island landmarks
	var arch_specs: Array[Dictionary] = [
		{"pos": Vector2(10.5, 8.2), "look": LAGOON_CENTER, "scale": 1.15},
		{"pos": Vector2(-10.2, -7.8), "look": GROVE_CENTER, "scale": 1.08},
		{"pos": Vector2(-7.8, 12.2), "look": RIDGE_CENTER, "scale": 1.22},
	]
	for ai: int in range(arch_specs.size()):
		var asp: Dictionary = arch_specs[ai]
		var ap2: Vector2 = asp["pos"] as Vector2
		var look2: Vector2 = asp["look"] as Vector2
		var asc: float = float(asp["scale"])
		var ay: float = sample_height(ap2.x, ap2.y)
		if ay < WATER_LEVEL + 0.35:
			continue
		var arch_root: Node3D = Node3D.new()
		arch_root.position = Vector3(ap2.x, ay - 0.30, ap2.y)
		var look_delta: Vector2 = look2 - ap2
		var to_look: Vector2 = look_delta.normalized() if (look_delta.is_finite() and look_delta.length_squared() > 1e-12) else Vector2(0.0, 1.0)
		# Span faces along perpendicular axis so player walks smoothly through the archway
		arch_root.rotation.y = atan2(to_look.x, to_look.y)
		var arch_m: Node3D = AssetLib.spawn_model("stone_arch", asc, Color(0.96, 0.94, 0.90))
		if is_instance_valid(arch_m):
			arch_root.add_child(arch_m)
		# Frame arch bases with lush ferns and wildflowers
		for side_i: int in range(2):
			var side_sign: float = -1.0 if side_i == 0 else 1.0
			var f_off: Vector3 = Vector3(side_sign * 2.75 * asc, 0.16, rng.randf_range(-0.5, 0.5))
			var af: Node3D = AssetLib.spawn_model("fern_tuft", rng.randf_range(0.95, 1.28))
			if is_instance_valid(af):
				af.position = f_off
				af.rotation.y = rng.randf_range(0.0, TAU)
				arch_root.add_child(af)
			var afl: Node3D = AssetLib.spawn_model("flower_cluster", rng.randf_range(0.85, 1.15))
			if is_instance_valid(afl):
				afl.position = f_off + Vector3(side_sign * 0.45, 0.0, 0.72)
				afl.rotation.y = rng.randf_range(0.0, TAU)
				arch_root.add_child(afl)
		if arch_root.get_child_count() == 0:
			arch_root.free()
			continue
		parent.add_child(arch_root)

	# 4. Glowing crystal_cluster landmarks (Mushroom Grove, Rocky Ridge & Lagoon cove)
	var crystal_spots: Array[Dictionary] = [
		{"pos": Vector2(-17.0, -13.0), "scale": 1.38, "tint": Color(0.78, 0.96, 0.92), "gold": false},
		{"pos": Vector2(-22.5, -18.5), "scale": 1.15, "tint": Color(0.70, 0.94, 0.90), "gold": false},
		{"pos": Vector2(-13.5, -19.5), "scale": 0.96, "tint": Color(0.84, 0.74, 0.96), "gold": false},
		{"pos": Vector2(-20.0, -7.5), "scale": 1.05, "tint": Color(0.72, 0.92, 0.94), "gold": true},
		{"pos": Vector2(-13.0, 18.0), "scale": 1.48, "tint": Color(0.82, 0.72, 0.96), "gold": false},
		{"pos": Vector2(-19.5, 22.0), "scale": 1.18, "tint": Color(0.74, 0.94, 0.90), "gold": true},
		{"pos": Vector2(-8.5, 24.0), "scale": 1.02, "tint": Color(0.86, 0.94, 0.92), "gold": false},
		{"pos": Vector2(22.5, 10.5), "scale": 1.10, "tint": Color(0.68, 0.96, 0.90), "gold": false},
		{"pos": Vector2(14.0, 21.5), "scale": 0.94, "tint": Color(0.86, 0.76, 0.96), "gold": true},
		{"pos": Vector2(28.0, -9.5), "scale": 1.24, "tint": Color(0.74, 0.95, 0.92), "gold": false},
	]
	for ci: int in range(crystal_spots.size()):
		var csp: Dictionary = crystal_spots[ci]
		var cp2: Vector2 = csp["pos"] as Vector2
		var cy: float = sample_height(cp2.x, cp2.y)
		if cy < WATER_LEVEL + 0.15:
			cy = WATER_LEVEL + 0.10
		var c_node: Node3D = Node3D.new()
		c_node.position = Vector3(cp2.x, cy - 0.08, cp2.y)
		c_node.rotation.y = rng.randf_range(0.0, TAU)
		var c_sc: float = float(csp["scale"])
		var c_tint: Color = csp["tint"] as Color
		var c_gold: bool = bool(csp["gold"])
		var c_glb: Node3D = AssetLib.spawn_model("crystal_cluster", c_sc, Color(1.0, 1.0, 1.0))
		if is_instance_valid(c_glb):
			_style_crystal_cluster(c_glb, c_tint, c_gold)
			_collect_glow_mats(c_glb, glow_mats)
			c_node.add_child(c_glb)
			parent.add_child(c_node)
		else:
			c_node.free()

	# 5. Lush flower_cluster bouquets across sunlit meadow & grove clearings
	var flower_tints: Array[Color] = [
		Color(1.0, 1.0, 1.0),
		Color(1.0, 0.90, 0.86),
		Color(0.92, 0.96, 1.0),
		Color(1.0, 0.98, 0.80),
	]
	for fli: int in range(32):
		var fa: float = rng.randf_range(0.0, TAU)
		var fd: float = rng.randf_range(4.2, ISLAND_RADIUS * 0.78)
		var flx: float = cos(fa) * fd
		var flz: float = sin(fa) * fd
		var fly: float = sample_height(flx, flz)
		if fly < WATER_LEVEL + 0.35:
			continue
		if flz > 3.0 and flz < 12.0 and absf(flx) < 4.5:
			continue
		var f_biome: int = sample_biome(flx, flz, fly)
		if f_biome != Biome.FOREST and f_biome != Biome.MUSHROOM_GROVE:
			continue
		var f_root: Node3D = Node3D.new()
		f_root.position = Vector3(flx, fly - 0.02, flz)
		f_root.rotation.y = rng.randf_range(0.0, TAU)
		var f_sc: float = rng.randf_range(0.78, 1.32)
		var fl_glb: Node3D = AssetLib.spawn_model("flower_cluster", f_sc, flower_tints[fli % flower_tints.size()])
		if is_instance_valid(fl_glb):
			f_root.add_child(fl_glb)
		# Pair some flowers into fuller meadow bouquets
		if fli % 3 == 0:
			var fl2: Node3D = AssetLib.spawn_model("flower_cluster", f_sc * 0.76, flower_tints[(fli + 1) % flower_tints.size()])
			if is_instance_valid(fl2):
				fl2.position = Vector3(rng.randf_range(0.42, 0.78), 0.0, rng.randf_range(-0.4, 0.4))
				fl2.rotation.y = rng.randf_range(0.0, TAU)
				f_root.add_child(fl2)
		if f_root.get_child_count() == 0:
			f_root.free()
			continue
		parent.add_child(f_root)

	# 6. Lush fern_tuft undergrowth around forest, grove & lagoon edges
	for fni: int in range(34):
		var na: float = rng.randf_range(0.0, TAU)
		var nd: float = rng.randf_range(4.8, ISLAND_RADIUS * 0.80)
		var fnx: float = cos(na) * nd
		var fnz: float = sin(na) * nd
		var fny: float = sample_height(fnx, fnz)
		if fny < WATER_LEVEL + 0.25:
			continue
		var fn_biome: int = sample_biome(fnx, fnz, fny)
		if fn_biome == Biome.BEACH:
			continue
		var fn_root: Node3D = Node3D.new()
		fn_root.position = Vector3(fnx, fny - 0.04, fnz)
		fn_root.rotation.y = rng.randf_range(0.0, TAU)
		var fn_tint: Color = Color(0.84, 1.0, 0.96) if fn_biome == Biome.MUSHROOM_GROVE else Color(1.0, 1.0, 1.0)
		var fn_glb: Node3D = AssetLib.spawn_model("fern_tuft", rng.randf_range(0.75, 1.35), fn_tint)
		if is_instance_valid(fn_glb):
			fn_root.add_child(fn_glb)
			parent.add_child(fn_root)
		else:
			fn_root.free()

	# 7. Scenic ancient fossil_ribcage landmark sites (distinct from golden-beam collectibles)
	var scenic_bones: Array[Dictionary] = [
		{"pos": Vector2(27.0, 16.5), "yaw": 0.65, "scale": 1.08},
		{"pos": Vector2(-17.5, 25.0), "yaw": -1.15, "scale": 1.18},
		{"pos": Vector2(31.5, -13.5), "yaw": 2.25, "scale": 0.96},
	]
	for sbi: int in range(scenic_bones.size()):
		var sb: Dictionary = scenic_bones[sbi]
		var sp2: Vector2 = sb["pos"] as Vector2
		var sy: float = sample_height(sp2.x, sp2.y)
		if sy < WATER_LEVEL + 0.15:
			continue
		var sb_root: Node3D = Node3D.new()
		sb_root.position = Vector3(sp2.x, sy - 0.14, sp2.y)
		sb_root.rotation = Vector3(0.06, float(sb["yaw"]), -0.05)
		var sb_glb: Node3D = AssetLib.spawn_model("fossil_ribcage", float(sb["scale"]), Color(0.90, 0.86, 0.76))
		if is_instance_valid(sb_glb):
			sb_root.add_child(sb_glb)
		var sbf: Node3D = AssetLib.spawn_model("fern_tuft", 0.92)
		if is_instance_valid(sbf):
			sbf.position = Vector3(0.9, 0.08, 0.5)
			sb_root.add_child(sbf)
		if sb_root.get_child_count() == 0:
			sb_root.free()
			continue
		parent.add_child(sb_root)

	# 8. Berry & Fruit bush groves (herbivore/omnivore food) via Blender GLB
	var grove_centers: Array[Vector2] = [
		Vector2(6.5, 5.5),
		Vector2(-8.0, 6.2),
		Vector2(14.0, -5.0),
		Vector2(-12.5, -4.5),
		Vector2(4.0, -14.0),
		Vector2(24.0, 6.5),
	]
	var bush_idx: int = 0
	for gc: Vector2 in grove_centers:
		var count_in_grove: int = 2 if (bush_idx % 2 == 0) else 3
		for bi_off: int in range(count_in_grove):
			var b_ang: float = float(bi_off) * (TAU / float(count_in_grove)) + rng.randf_range(-0.3, 0.3)
			var b_rad: float = rng.randf_range(1.4, 2.8)
			var bx: float = gc.x + cos(b_ang) * b_rad
			var bz: float = gc.y + sin(b_ang) * b_rad
			var by: float = sample_height(bx, bz)
			if by < WATER_LEVEL + 0.40:
				continue
			var bush_root: Node3D = Node3D.new()
			bush_root.position = Vector3(bx, by - 0.04, bz)
			bush_root.rotation.y = rng.randf_range(0.0, TAU)
			var b_sc: float = rng.randf_range(0.84, 1.12)
			var bush_m: Node3D = AssetLib.spawn_model("berry_bush", b_sc)
			if is_instance_valid(bush_m):
				bush_root.add_child(bush_m)
			parent.add_child(bush_root)
			berries.append({"node": bush_root, "pos": bush_root.position, "cooldown": 0.0})
		bush_idx += 1

	# Additional scattered berry bushes for exploration
	for b_sc_i: int in range(6):
		var sx: float = rng.randf_range(-36.0, 36.0)
		var sz: float = rng.randf_range(-36.0, 36.0)
		var sy2: float = sample_height(sx, sz)
		if sy2 < WATER_LEVEL + 0.45:
			continue
		var s_bush_root: Node3D = Node3D.new()
		s_bush_root.position = Vector3(sx, sy2 - 0.04, sz)
		s_bush_root.rotation.y = rng.randf_range(0.0, TAU)
		var s_bush_m: Node3D = AssetLib.spawn_model("berry_bush", rng.randf_range(0.80, 1.05))
		if is_instance_valid(s_bush_m):
			s_bush_root.add_child(s_bush_m)
		parent.add_child(s_bush_root)
		berries.append({"node": s_bush_root, "pos": s_bush_root.position, "cooldown": 0.0})


static func _style_alien_mushroom(m_glb: Node, is_teal: bool) -> void:
	var stalk_mat: StandardMaterial3D = StandardMaterial3D.new()
	stalk_mat.albedo_color = Color(0.84, 0.78, 0.68)
	stalk_mat.albedo_texture = null
	stalk_mat.emission_texture = null
	stalk_mat.emission_enabled = false
	stalk_mat.vertex_color_use_as_albedo = false
	stalk_mat.roughness = 0.72
	stalk_mat.metallic = 0.0
	stalk_mat.rim_enabled = true
	stalk_mat.rim = 0.32
	stalk_mat.rim_tint = 0.35
	stalk_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var cap_mat: StandardMaterial3D = StandardMaterial3D.new()
	if is_teal:
		cap_mat.albedo_color = Color(0.18, 0.66, 0.68)
		cap_mat.emission = Color(0.16, 0.78, 0.76)
		cap_mat.emission_energy_multiplier = 0.38
	else:
		cap_mat.albedo_color = Color(0.76, 0.44, 0.68)
		cap_mat.emission = Color(0.82, 0.42, 0.66)
		cap_mat.emission_energy_multiplier = 0.36
	cap_mat.albedo_texture = null
	cap_mat.emission_texture = null
	cap_mat.emission_enabled = true
	cap_mat.vertex_color_use_as_albedo = false
	cap_mat.roughness = 0.46
	cap_mat.metallic = 0.0
	cap_mat.rim_enabled = true
	cap_mat.rim = 0.55
	cap_mat.rim_tint = 0.22
	cap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var gill_mat: StandardMaterial3D = StandardMaterial3D.new()
	if is_teal:
		gill_mat.albedo_color = Color(0.14, 0.48, 0.52)
		gill_mat.emission = Color(0.20, 0.80, 0.74)
		gill_mat.emission_energy_multiplier = 0.42
	else:
		gill_mat.albedo_color = Color(0.54, 0.28, 0.48)
		gill_mat.emission = Color(0.84, 0.46, 0.62)
		gill_mat.emission_energy_multiplier = 0.40
	gill_mat.albedo_texture = null
	gill_mat.emission_texture = null
	gill_mat.emission_enabled = true
	gill_mat.vertex_color_use_as_albedo = false
	gill_mat.roughness = 0.64
	gill_mat.metallic = 0.0
	gill_mat.rim_enabled = true
	gill_mat.rim = 0.28
	gill_mat.rim_tint = 0.30
	gill_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var spot_mat: StandardMaterial3D = StandardMaterial3D.new()
	if is_teal:
		spot_mat.albedo_color = Color(0.74, 0.96, 0.88)
		spot_mat.emission = Color(0.52, 0.92, 0.82)
		spot_mat.emission_energy_multiplier = 0.46
	else:
		spot_mat.albedo_color = Color(0.98, 0.84, 0.78)
		spot_mat.emission = Color(0.94, 0.72, 0.64)
		spot_mat.emission_energy_multiplier = 0.44
	spot_mat.albedo_texture = null
	spot_mat.emission_texture = null
	spot_mat.emission_enabled = true
	spot_mat.vertex_color_use_as_albedo = false
	spot_mat.roughness = 0.40
	spot_mat.metallic = 0.0
	spot_mat.rim_enabled = true
	spot_mat.rim = 0.38
	spot_mat.rim_tint = 0.24
	spot_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_apply_alien_mushroom_mats(m_glb, stalk_mat, cap_mat, gill_mat, spot_mat)


static func _apply_alien_mushroom_mats(
	node: Node,
	stalk_mat: StandardMaterial3D,
	cap_mat: StandardMaterial3D,
	gill_mat: StandardMaterial3D,
	spot_mat: StandardMaterial3D
) -> void:
	if not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if is_instance_valid(mi.mesh):
			var node_key: String = mi.name.to_lower()
			var mesh_key: String = mi.mesh.resource_name.to_lower()
			for s: int in range(mi.mesh.get_surface_count()):
				var active_mat: Material = mi.get_surface_override_material(s)
				if not is_instance_valid(active_mat):
					active_mat = mi.mesh.surface_get_material(s)
				var mat_key: String = ""
				if is_instance_valid(active_mat) and active_mat is StandardMaterial3D:
					mat_key = (active_mat as StandardMaterial3D).resource_name.to_lower()
				var key: String = "%s %s %s" % [mat_key, node_key, mesh_key]
				# Check cap/icosphere before sphere so Icosphere caps never match Spot spheres
				if key.contains("cap") or key.contains("icosphere"):
					mi.set_surface_override_material(s, cap_mat)
				elif key.contains("gill") or key.contains("cylinder"):
					mi.set_surface_override_material(s, gill_mat)
				elif key.contains("spot") or key.contains("sphere"):
					mi.set_surface_override_material(s, spot_mat)
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif key.contains("stalk") or key.contains("stem"):
					mi.set_surface_override_material(s, stalk_mat)
				else:
					mi.set_surface_override_material(s, cap_mat)
	for ch: Node in node.get_children():
		_apply_alien_mushroom_mats(ch, stalk_mat, cap_mat, gill_mat, spot_mat)


static func _style_crystal_cluster(c_glb: Node, accent_tint: Color, is_gold: bool) -> void:
	if not is_instance_valid(c_glb):
		return
	if c_glb is MeshInstance3D:
		var mi: MeshInstance3D = c_glb as MeshInstance3D
		if is_instance_valid(mi.mesh):
			var node_key: String = mi.name.to_lower()
			var mesh_key: String = mi.mesh.resource_name.to_lower()
			for s: int in range(mi.mesh.get_surface_count()):
				var active_mat: Material = mi.get_surface_override_material(s)
				if not is_instance_valid(active_mat):
					active_mat = mi.mesh.surface_get_material(s)
				var mat_key: String = ""
				var dup: StandardMaterial3D = null
				if is_instance_valid(active_mat) and active_mat is StandardMaterial3D:
					var base_sm: StandardMaterial3D = active_mat as StandardMaterial3D
					mat_key = base_sm.resource_name.to_lower()
					dup = base_sm.duplicate() as StandardMaterial3D
				if not is_instance_valid(dup):
					dup = StandardMaterial3D.new()
				var key: String = "%s %s %s" % [mat_key, node_key, mesh_key]
				dup.cull_mode = BaseMaterial3D.CULL_DISABLED
				if key.contains("cyan"):
					dup.albedo_color = Color(0.52, 0.94, 0.90).lerp(accent_tint, 0.35)
					dup.emission_enabled = true
					dup.emission = Color(0.32, 0.88, 0.84)
					if dup.emission_texture != null:
						dup.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
					else:
						dup.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
					dup.emission_energy_multiplier = 0.62
					dup.roughness = 0.24
					dup.metallic = 0.08
					dup.rim_enabled = true
					dup.rim = 0.46
					dup.rim_tint = 0.22
				elif key.contains("magenta"):
					if is_gold:
						dup.albedo_texture = null
						dup.emission_texture = null
						dup.albedo_color = Color(0.95, 0.76, 0.42)
						dup.emission_enabled = true
						dup.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
						dup.emission = Color(0.92, 0.68, 0.32)
						dup.emission_energy_multiplier = 0.56
					else:
						dup.albedo_color = Color(0.74, 0.56, 0.92).lerp(accent_tint, 0.30)
						dup.emission_enabled = true
						dup.emission = Color(0.68, 0.46, 0.90)
						if dup.emission_texture != null:
							dup.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
						else:
							dup.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
						dup.emission_energy_multiplier = 0.58
					dup.roughness = 0.26
					dup.metallic = 0.08
					dup.rim_enabled = true
					dup.rim = 0.46
					dup.rim_tint = 0.22
				elif key.contains("moss"):
					dup.albedo_texture = null
					dup.emission_texture = null
					dup.emission_enabled = false
					dup.albedo_color = Color(0.20, 0.40, 0.26)
					dup.roughness = 0.86
					dup.metallic = 0.0
					dup.rim_enabled = true
					dup.rim = 0.20
					dup.rim_tint = 0.35
				elif key.contains("slate"):
					dup.albedo_texture = null
					dup.emission_texture = null
					dup.emission_enabled = false
					dup.albedo_color = Color(0.24, 0.29, 0.35)
					dup.roughness = 0.82
					dup.metallic = 0.0
					dup.rim_enabled = true
					dup.rim = 0.22
					dup.rim_tint = 0.35
				mi.set_surface_override_material(s, dup)
	for ch: Node in c_glb.get_children():
		_style_crystal_cluster(ch, accent_tint, is_gold)


static func _collect_glow_mats(node: Node, glow_mats: Array[StandardMaterial3D]) -> void:
	if not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if is_instance_valid(mi.mesh):
			for s: int in range(mi.mesh.get_surface_count()):
				var active_mat: Material = mi.get_surface_override_material(s)
				if not is_instance_valid(active_mat):
					active_mat = mi.mesh.surface_get_material(s)
				if is_instance_valid(active_mat) and active_mat is StandardMaterial3D:
					var sm: StandardMaterial3D = active_mat as StandardMaterial3D
					if sm.emission_enabled or sm.emission_texture != null:
						var dup: StandardMaterial3D = sm.duplicate() as StandardMaterial3D
						if is_instance_valid(dup):
							dup.emission_enabled = true
							mi.set_surface_override_material(s, dup)
							glow_mats.append(dup)
	for ch: Node in node.get_children():
		_collect_glow_mats(ch, glow_mats)


static func update_day_night(
	time_of_day: float,
	env: Environment,
	sun: DirectionalLight3D,
	moon: DirectionalLight3D,
	water_mat: Material,
	glow_mats: Array[StandardMaterial3D]
) -> String:
	# time_of_day in [0.0, 1.0): 0.0 = midnight, 0.25 = sunrise, 0.5 = noon, 0.75 = sunset
	var safe_tod: float = time_of_day if is_finite(time_of_day) else 0.5
	var sun_ang: float = (safe_tod - 0.25) * TAU
	var sun_elev: float = sin(sun_ang) # -1..+1
	var day_factor: float = clampf((sun_elev + 0.18) / 0.72, 0.0, 1.0)
	var sunset_factor: float = clampf(1.0 - absf(sun_elev - 0.06) * 4.2, 0.0, 1.0)

	if is_instance_valid(sun):
		var pitch_deg: float = clampf(-sun_elev * 72.0, -82.0, 18.0)
		var yaw_deg: float = 35.0 + safe_tod * 180.0
		sun.rotation_degrees = Vector3(pitch_deg, yaw_deg, 0.0)
		var day_col: Color = Color(1.0, 0.94, 0.84)
		var dusk_col: Color = Color(1.0, 0.54, 0.26)
		sun.light_color = day_col.lerp(dusk_col, sunset_factor * 0.85)
		sun.light_energy = lerpf(0.06, 1.10, day_factor)

	if is_instance_valid(moon):
		moon.light_energy = lerpf(0.42, 0.0, day_factor)

	if is_instance_valid(env):
		var night_sky: Color = Color(0.04, 0.08, 0.19)
		var dusk_sky: Color = Color(0.80, 0.42, 0.24)
		var day_sky: Color = Color(0.14, 0.36, 0.68)
		var sky_col: Color = night_sky.lerp(day_sky, day_factor).lerp(dusk_sky, sunset_factor * 0.62)
		env.background_color = sky_col
		if is_instance_valid(env.sky) and env.sky.sky_material is ProceduralSkyMaterial:
			var psm: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial
			psm.sky_top_color = sky_col
			var night_horizon: Color = Color(0.10, 0.16, 0.30)
			var day_horizon: Color = Color(0.56, 0.78, 0.88)
			var warm_horizon: Color = Color(0.68, 0.80, 0.78)
			var dusk_horizon: Color = Color(0.94, 0.66, 0.40)
			var day_blend: Color = day_horizon.lerp(warm_horizon, 0.24)
			psm.sky_horizon_color = night_horizon.lerp(day_blend, day_factor).lerp(dusk_horizon, sunset_factor * 0.78)
			psm.ground_horizon_color = sky_col.lerp(Color(0.28, 0.60, 0.70), 0.48)
		env.fog_light_color = sky_col.lerp(Color(0.84, 0.88, 0.78), 0.28)
		env.ambient_light_color = Color(0.18, 0.26, 0.46).lerp(Color(0.58, 0.70, 0.82), day_factor)
		env.ambient_light_energy = lerpf(0.28, 0.54, day_factor)

	if is_instance_valid(water_mat):
		if water_mat is StandardMaterial3D:
			(water_mat as StandardMaterial3D).albedo_color = Color(0.06, 0.24, 0.42, 0.84).lerp(Color(0.11, 0.60, 0.82, 0.80), day_factor)
		elif water_mat is ShaderMaterial:
			var sw: ShaderMaterial = water_mat as ShaderMaterial
			sw.set_shader_parameter("shallow_color", Color(0.06, 0.28, 0.44, 0.86).lerp(Color(0.14, 0.72, 0.84, 0.84), day_factor))
			sw.set_shader_parameter("deep_color", Color(0.02, 0.12, 0.28, 0.95).lerp(Color(0.04, 0.34, 0.62, 0.94), day_factor))

	var night_glow: float = lerpf(0.74, 0.36, day_factor)
	for gm: StandardMaterial3D in glow_mats:
		if is_instance_valid(gm):
			gm.emission_energy_multiplier = night_glow

	if safe_tod < 0.20 or safe_tod >= 0.84:
		return "Nacht"
	elif safe_tod < 0.34:
		return "Morgen"
	elif safe_tod < 0.68:
		return "Tag"
	return "Abend"


static func make_nest_ring(pos: Vector3, col: Color, inner_r: float = 1.6, outer_r: float = 2.4) -> MeshInstance3D:
	var ring: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = inner_r
	tm.outer_radius = outer_r
	ring.mesh = tm
	ring.position = pos + Vector3(0.0, 0.15, 0.0)
	ring.material_override = PartMeshFactory.make_solid_material(col, 0.55)
	return ring


static func make_creature_nest(
	pos: Vector3,
	scale_val: float = 1.0,
	ring_col: Color = Color(0.55, 0.38, 0.20),
	add_status_ring: bool = false,
	glow_mats: Array[StandardMaterial3D] = []
) -> Node3D:
	var root: Node3D = Node3D.new()
	root.position = pos + Vector3(0.0, -0.02, 0.0)
	var nest_model: Node3D = AssetLib.spawn_model("creature_nest", scale_val)
	if is_instance_valid(nest_model):
		_collect_glow_mats(nest_model, glow_mats)
		root.add_child(nest_model)
	else:
		# Fallback only if model failed to load
		var fallback: MeshInstance3D = make_nest_ring(Vector3.ZERO, ring_col, 1.45 * scale_val, 2.05 * scale_val)
		root.add_child(fallback)

	if add_status_ring:
		var halo: MeshInstance3D = MeshInstance3D.new()
		halo.name = "StatusRing"
		var tm: TorusMesh = TorusMesh.new()
		tm.inner_radius = 1.98 * scale_val
		tm.outer_radius = 2.22 * scale_val
		tm.rings = 32
		tm.ring_segments = 12
		halo.mesh = tm
		halo.position = Vector3(0.0, 0.08, 0.0)
		var hmat: StandardMaterial3D = PartMeshFactory.make_solid_material(ring_col, 0.32, 0.0, ring_col * 0.72)
		hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hmat.albedo_color = Color(ring_col.r, ring_col.g, ring_col.b, 0.78)
		halo.material_override = hmat
		root.add_child(halo)
	else:
		# Soft warm glow over home nest speckled eggs
		var egg_light: OmniLight3D = OmniLight3D.new()
		egg_light.light_color = Color(1.0, 0.88, 0.56)
		egg_light.light_energy = 1.15
		egg_light.omni_range = 6.5
		egg_light.position = Vector3(0.0, 0.95 * scale_val, 0.0)
		root.add_child(egg_light)
	return root


static func spawn_bird_flock(parent: Node3D, count: int = 7) -> Array[Dictionary]:
	var birds: Array[Dictionary] = []
	if not is_instance_valid(parent) or count <= 0:
		return birds
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242
	var orbit_centers: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(14.0, 10.0),
		Vector2(-14.0, -10.0),
		Vector2(-8.0, 16.0),
	]
	var tints: Array[Color] = [
		Color(1.0, 1.0, 1.0),
		Color(1.0, 0.92, 0.80),
		Color(0.84, 0.98, 1.0),
		Color(1.0, 0.86, 0.92),
	]
	for i: int in range(count):
		var sc: float = rng.randf_range(0.88, 1.32)
		var bird: Node3D = AssetLib.spawn_model("alien_bird", sc, tints[i % tints.size()])
		if not is_instance_valid(bird):
			bird = Node3D.new()
			var bmat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.95, 0.72, 0.34), 0.45)
			var body: MeshInstance3D = PartMeshFactory._cone(0.28 * sc, 1.1 * sc, bmat)
			body.rotation.x = PI * 0.5
			var wing: MeshInstance3D = PartMeshFactory._box(Vector3(1.8 * sc, 0.08 * sc, 0.45 * sc), bmat)
			bird.add_child(body)
			bird.add_child(wing)
		var c: Vector2 = orbit_centers[i % orbit_centers.size()]
		var radius: float = rng.randf_range(12.0, 24.0)
		var phase: float = (float(i) / maxf(1.0, float(count))) * TAU + rng.randf_range(-0.25, 0.25)
		var base_alt: float = rng.randf_range(13.5, 21.0)
		var dir_val: float = 1.0 if (i % 2 == 0) else -1.0
		bird.position = Vector3(c.x + cos(phase) * radius, base_alt, c.y + sin(phase) * radius)
		parent.add_child(bird)
		birds.append({
			"node": bird,
			"center": c,
			"radius": radius,
			"radius_z": radius * rng.randf_range(0.76, 1.15),
			"speed": rng.randf_range(0.20, 0.32),
			"phase": phase,
			"base_alt": base_alt,
			"bob_amp": rng.randf_range(0.9, 2.2),
			"bob_freq": rng.randf_range(0.75, 1.35),
			"dir": dir_val,
			"tilt_seed": rng.randf_range(0.0, TAU),
		})
	return birds


static func build_ambient_motes(parent: Node3D) -> Dictionary:
	if not is_instance_valid(parent):
		return {}
	var root: Node3D = Node3D.new()
	root.name = "AmbientMotes"
	parent.add_child(root)

	var scale_curve: Curve = Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.0))
	scale_curve.add_point(Vector2(0.22, 1.0))
	scale_curve.add_point(Vector2(0.78, 0.95))
	scale_curve.add_point(Vector2(1.0, 0.0))

	# 1. Sunlit golden pollen motes (Day / Morning)
	var pollen: CPUParticles3D = CPUParticles3D.new()
	pollen.name = "SunPollen"
	pollen.amount = 44
	pollen.lifetime = 5.5
	pollen.preprocess = 2.0
	pollen.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	pollen.emission_box_extents = Vector3(16.0, 4.5, 16.0)
	pollen.direction = Vector3(1.0, 0.25, 0.4)
	pollen.spread = 180.0
	pollen.initial_velocity_min = 0.28
	pollen.initial_velocity_max = 0.72
	pollen.gravity = Vector3(0.0, 0.04, 0.0)
	pollen.damping_min = 0.15
	pollen.damping_max = 0.35
	pollen.scale_amount_min = 0.65
	pollen.scale_amount_max = 1.35
	pollen.scale_amount_curve = scale_curve

	var p_mesh: SphereMesh = SphereMesh.new()
	p_mesh.radius = 0.055
	p_mesh.height = 0.11
	p_mesh.radial_segments = 6
	p_mesh.rings = 4
	var p_mat: StandardMaterial3D = StandardMaterial3D.new()
	p_mat.albedo_color = Color(1.0, 0.95, 0.58, 0.72)
	p_mat.emission_enabled = true
	p_mat.emission = Color(1.0, 0.92, 0.46)
	p_mat.emission_energy_multiplier = 1.35
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mesh.material = p_mat
	pollen.mesh = p_mesh
	root.add_child(pollen)

	# 2. Glowing fireflies (Dusk / Night)
	var fireflies: CPUParticles3D = CPUParticles3D.new()
	fireflies.name = "NightFireflies"
	fireflies.amount = 38
	fireflies.lifetime = 4.6
	fireflies.preprocess = 1.5
	fireflies.emitting = false
	fireflies.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fireflies.emission_box_extents = Vector3(16.0, 3.8, 16.0)
	fireflies.direction = Vector3(0.0, 1.0, 0.0)
	fireflies.spread = 180.0
	fireflies.initial_velocity_min = 0.35
	fireflies.initial_velocity_max = 0.85
	fireflies.gravity = Vector3(0.0, 0.06, 0.0)
	fireflies.damping_min = 0.25
	fireflies.damping_max = 0.45
	fireflies.scale_amount_min = 0.7
	fireflies.scale_amount_max = 1.45
	fireflies.scale_amount_curve = scale_curve

	var f_mesh: SphereMesh = SphereMesh.new()
	f_mesh.radius = 0.072
	f_mesh.height = 0.144
	f_mesh.radial_segments = 6
	f_mesh.rings = 4
	var f_mat: StandardMaterial3D = StandardMaterial3D.new()
	f_mat.albedo_color = Color(0.62, 1.0, 0.74, 0.90)
	f_mat.emission_enabled = true
	f_mat.emission = Color(0.48, 1.0, 0.65)
	f_mat.emission_energy_multiplier = 2.4
	f_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	f_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f_mesh.material = f_mat
	fireflies.mesh = f_mesh
	root.add_child(fireflies)

	return {
		"root": root,
		"pollen": pollen,
		"fireflies": fireflies,
	}


static func make_migration_beacon(pos: Vector3) -> Node3D:
	var root: Node3D = Node3D.new()
	root.position = pos
	var beam_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(
		Color(0.32, 0.95, 0.78, 0.55), 0.15, 0.0, Color(0.25, 0.95, 0.75)
	)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var beam: MeshInstance3D = PartMeshFactory._cylinder(0.45, 18.0, beam_mat)
	beam.position.y = 9.0
	root.add_child(beam)

	var ring: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = 1.8
	tm.outer_radius = 2.4
	ring.mesh = tm
	ring.position.y = 0.22
	ring.material_override = PartMeshFactory.make_solid_material(
		Color(0.98, 0.84, 0.32), 0.3, 0.0, Color(0.85, 0.65, 0.15)
	)
	root.add_child(ring)
	return root


static func make_campfire(pos: Vector3) -> Node3D:
	var root: Node3D = Node3D.new()
	root.position = pos
	var pit: Node3D = AssetLib.spawn_model("campfire_pit", 0.85)
	if is_instance_valid(pit):
		root.add_child(pit)
	else:
		var log_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.38, 0.22, 0.12), 0.85)
		for i: int in range(3):
			var log_m: MeshInstance3D = PartMeshFactory._cylinder(0.12, 1.35, log_mat)
			log_m.rotation = Vector3(0.0, float(i) * PI / 3.0, PI * 0.5)
			log_m.position.y = 0.14
			root.add_child(log_m)

	var flame_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(
		Color(1.0, 0.58, 0.14), 0.2, 0.0, Color(1.0, 0.45, 0.08)
	)
	var flame: MeshInstance3D = PartMeshFactory._cone(0.42, 1.15, flame_mat)
	flame.position.y = 0.62
	flame.name = "Flame"
	root.add_child(flame)

	var light: OmniLight3D = OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.24)
	light.light_energy = 2.4
	light.omni_range = 10.5
	light.position.y = 1.1
	root.add_child(light)
	return root


static func make_meat_chunk(pos: Vector3) -> Node3D:
	var root: Node3D = Node3D.new()
	root.position = pos
	var meat_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(
		Color(0.88, 0.24, 0.22), 0.35, 0.0, Color(0.35, 0.06, 0.06)
	)
	var bone_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.96, 0.92, 0.84), 0.45)
	var body: MeshInstance3D = PartMeshFactory._sphere(0.36, meat_mat)
	body.scale = Vector3(1.25, 0.85, 0.95)
	var bone: MeshInstance3D = PartMeshFactory._cylinder(0.08, 0.95, bone_mat)
	bone.rotation.z = PI * 0.5
	root.add_child(body)
	root.add_child(bone)
	return root


static func make_alpha_crown() -> Node3D:
	var crown: Node3D = Node3D.new()
	crown.name = "AlphaCrown"
	var gold_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(
		Color(1.0, 0.78, 0.18), 0.22, 0.65, Color(0.95, 0.62, 0.10)
	)
	var band: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = 0.26
	tm.outer_radius = 0.36
	tm.rings = 18
	tm.ring_segments = 8
	band.mesh = tm
	band.material_override = gold_mat
	crown.add_child(band)

	var gem_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(
		Color(1.0, 0.28, 0.22), 0.15, 0.1, Color(1.0, 0.22, 0.16)
	)
	for i: int in range(5):
		var ang: float = float(i) * (TAU / 5.0)
		var spike: MeshInstance3D = PartMeshFactory._cone(0.09, 0.30, gold_mat)
		spike.position = Vector3(cos(ang) * 0.30, 0.17, sin(ang) * 0.30)
		crown.add_child(spike)
		if i == 0:
			var gem: MeshInstance3D = PartMeshFactory._sphere(0.075, gem_mat)
			gem.position = Vector3(cos(ang) * 0.38, 0.04, sin(ang) * 0.38)
			crown.add_child(gem)

	var halo: MeshInstance3D = MeshInstance3D.new()
	halo.name = "AlphaAuraRing"
	var hm: TorusMesh = TorusMesh.new()
	hm.inner_radius = 1.05
	hm.outer_radius = 1.22
	hm.rings = 24
	hm.ring_segments = 8
	halo.mesh = hm
	halo.position = Vector3(0.0, -1.65, 0.0)
	var hmat: StandardMaterial3D = PartMeshFactory.make_solid_material(
		Color(1.0, 0.42, 0.14), 0.25, 0.0, Color(1.0, 0.34, 0.10)
	)
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.albedo_color = Color(1.0, 0.42, 0.14, 0.62)
	halo.material_override = hmat
	crown.add_child(halo)
	return crown


static func make_world_name_tag(text: String, accent: Color = Color(0.82, 0.94, 1.0)) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.name = "SpeciesTag"
	lbl.text = text
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 24
	lbl.outline_size = 6
	lbl.pixel_size = 0.008
	lbl.modulate = accent
	lbl.outline_modulate = Color(0.04, 0.08, 0.14, 0.92)
	lbl.no_depth_test = false
	return lbl
