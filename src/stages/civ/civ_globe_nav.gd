extends RefCounted

const GLOBE_RADIUS: float = 10.5
const LAND_HEIGHT_SCALE: float = 0.62
const AIR_ALTITUDE: float = 2.45
const LAND_ALTITUDE: float = 0.42
const SEA_ALTITUDE: float = 0.24

# Deterministic continent lobes (direction, angular radius in radians, peak elevation)
# Designed so continents form 3 distinct landmasses with clear ocean channels and coastal bays:
# - Continent A (West/Front): Gloopopolis + Eisengrad + Goldhafen (land-connected + coastal)
# - Continent B (East/Back): Sternenlicht + Küstentor (land-connected + coastal)
# - Continent C (North & South islands): Nordwacht & Südwall (across oceans -> Sea/Air required)
const CONTINENT_LOBES: Array = [
	{"dir": Vector3(0.0, 0.16, 1.0), "rad": 0.66, "peak": 1.05},
	{"dir": Vector3(0.54, 0.26, 0.80), "rad": 0.52, "peak": 0.92},
	{"dir": Vector3(-0.56, 0.18, 0.80), "rad": 0.52, "peak": 0.92},
	{"dir": Vector3(0.45, -0.34, -0.82), "rad": 0.60, "peak": 1.00},
	{"dir": Vector3(-0.32, -0.28, -0.90), "rad": 0.56, "peak": 0.95},
	{"dir": Vector3(0.06, 0.92, -0.38), "rad": 0.44, "peak": 0.90},
	{"dir": Vector3(-0.18, -0.92, 0.34), "rad": 0.44, "peak": 0.88},
]

var _nodes: Array[Vector3] = []
var _node_is_land: Array[bool] = []
var _neighbors: Array = []


func _init() -> void:
	_build_sphere_graph(300)


static func _safe_unit_dir(v: Vector3, fallback: Vector3 = Vector3.UP) -> Vector3:
	if v.is_finite():
		var len_sq: float = v.length_squared()
		if is_finite(len_sq) and len_sq > 1e-10:
			return v / sqrt(len_sq)
		var max_abs: float = maxf(absf(v.x), maxf(absf(v.y), absf(v.z)))
		if max_abs > 0.0 and is_finite(max_abs):
			var scaled: Vector3 = v / max_abs
			var slen_sq: float = scaled.length_squared()
			if is_finite(slen_sq) and slen_sq > 1e-10:
				return scaled / sqrt(slen_sq)
	if fallback.is_finite():
		var fb_sq: float = fallback.length_squared()
		if is_finite(fb_sq) and fb_sq > 1e-10:
			return fallback / sqrt(fb_sq)
	return Vector3.UP


static func _tangent_basis(n_raw: Vector3) -> Array[Vector3]:
	var n: Vector3 = _safe_unit_dir(n_raw, Vector3.UP)
	var ref: Vector3 = Vector3.RIGHT if absf(n.dot(Vector3.UP)) > 0.9 else Vector3.UP
	var t1: Vector3 = _safe_unit_dir(ref.cross(n), Vector3.RIGHT)
	var t2: Vector3 = _safe_unit_dir(n.cross(t1), Vector3.FORWARD)
	return [t1, t2]


static func _safe_slerp_dir(a_raw: Vector3, b_raw: Vector3, t: float) -> Vector3:
	var a: Vector3 = _safe_unit_dir(a_raw, Vector3.UP)
	var b: Vector3 = _safe_unit_dir(b_raw, a)
	var safe_t: float = clampf(t, 0.0, 1.0) if is_finite(t) else 0.0
	if safe_t <= 0.0:
		return a
	if safe_t >= 1.0:
		return b
	var d: float = a.dot(b)
	if not is_finite(d):
		return a
	var dot: float = clampf(d, -1.0, 1.0)
	if dot > 0.99999:
		return _safe_unit_dir(a.lerp(b, safe_t), a)
	if dot < -0.9999:
		var basis_t: Array[Vector3] = _tangent_basis(a)
		var ang: float = safe_t * PI
		return _safe_unit_dir(a * cos(ang) + basis_t[0] * sin(ang), a)
	return _safe_unit_dir(a.slerp(b, safe_t), a)


static func sample_height(dir_raw: Vector3) -> float:
	var n: Vector3 = _safe_unit_dir(dir_raw, Vector3.UP)
	# Pushing the lookup around turns the round lobes into bays, capes and peninsulas.
	var bent: Vector3 = _safe_unit_dir(n + Vector3(
		sin(n.y * 4.7 + n.z * 2.1 + 1.3) * 0.13 + sin(n.z * 11.3 - n.y * 6.1) * 0.055,
		sin(n.z * 5.3 - n.x * 3.4 + 0.6) * 0.15 + sin(n.x * 12.7 + n.z * 5.2) * 0.060,
		sin(n.x * 4.9 + n.y * 2.8 + 2.9) * 0.13 + sin(n.y * 10.9 - n.x * 7.3) * 0.055), n)
	var h: float = -0.34
	for lobe_v: Variant in CONTINENT_LOBES:
		var lobe: Dictionary = lobe_v as Dictionary
		var c: Vector3 = _safe_unit_dir(lobe["dir"] as Vector3, Vector3.UP)
		var rad: float = float(lobe["rad"])
		var peak: float = float(lobe["peak"])
		if not is_finite(rad) or rad <= 0.0 or not is_finite(peak):
			continue
		var ang: float = acos(clampf(bent.dot(c), -1.0, 1.0))
		if ang < rad:
			var f: float = 1.0 - (ang / rad)
			var smooth_f: float = f * f * (3.0 - 2.0 * f)
			h = maxf(h, -0.34 + smooth_f * peak)
	# Deterministic multi-frequency coastline detail
	var n1: float = sin(n.x * 5.2 + n.z * 4.1) * cos(n.y * 5.7 - n.x * 2.3) * 0.10
	var n2: float = sin(n.z * 10.3 - n.y * 8.4) * 0.045
	var n3: float = sin(n.x * 21.0 + n.y * 13.0) * sin(n.z * 19.0 - n.y * 15.0) * 0.040
	var total: float = h + n1 + n2 + n3
	return total if is_finite(total) else -0.34


static func is_land(dir_raw: Vector3) -> bool:
	return sample_height(dir_raw) > 0.02


static func is_ocean(dir_raw: Vector3) -> bool:
	return sample_height(dir_raw) <= 0.02


static func surface_radius_at(dir_raw: Vector3) -> float:
	var h: float = sample_height(dir_raw)
	if is_finite(h) and h > 0.0:
		return GLOBE_RADIUS + clampf(h, 0.0, 0.95) * LAND_HEIGHT_SCALE
	return GLOBE_RADIUS


static func is_coastal(dir_raw: Vector3, search_rad: float = 0.28) -> bool:
	var n: Vector3 = _safe_unit_dir(dir_raw, Vector3.UP)
	if not is_land(n):
		return false
	var safe_rad: float = maxf(0.0, search_rad) if is_finite(search_rad) else 0.28
	var basis_t: Array[Vector3] = _tangent_basis(n)
	var t1: Vector3 = basis_t[0]
	var t2: Vector3 = basis_t[1]
	for i: int in range(12):
		var a: float = float(i) * TAU / 12.0
		var offset: Vector3 = (t1 * cos(a) + t2 * sin(a)) * safe_rad
		var probe: Vector3 = _safe_unit_dir(n + offset, n)
		if is_ocean(probe):
			return true
	return false


static func find_nearest_ocean_point(dir_raw: Vector3) -> Vector3:
	var n: Vector3 = _safe_unit_dir(dir_raw, Vector3.UP)
	if is_ocean(n):
		return n
	var basis_t: Array[Vector3] = _tangent_basis(n)
	var t1: Vector3 = basis_t[0]
	var t2: Vector3 = basis_t[1]
	for ring: int in range(1, 9):
		var rad: float = float(ring) * 0.11
		for i: int in range(16):
			var a: float = float(i) * TAU / 16.0
			var probe: Vector3 = _safe_unit_dir(n + (t1 * cos(a) + t2 * sin(a)) * rad, n)
			if is_ocean(probe):
				return probe
	return n


static func find_nearest_land_point(dir_raw: Vector3) -> Vector3:
	var n: Vector3 = _safe_unit_dir(dir_raw, Vector3.UP)
	if is_land(n):
		return n
	var basis_t: Array[Vector3] = _tangent_basis(n)
	var t1: Vector3 = basis_t[0]
	var t2: Vector3 = basis_t[1]
	for ring: int in range(1, 8):
		var rad: float = float(ring) * 0.10
		for i: int in range(16):
			var a: float = float(i) * TAU / 16.0
			var probe: Vector3 = _safe_unit_dir(n + (t1 * cos(a) + t2 * sin(a)) * rad, n)
			if is_land(probe):
				return probe
	return n


func _build_sphere_graph(count: int) -> void:
	_nodes.clear()
	_node_is_land.clear()
	_neighbors.clear()
	if count <= 0:
		return
	var golden: float = PI * (3.0 - sqrt(5.0))
	var denom: float = maxf(1.0, float(count - 1))
	for i: int in range(count):
		var y: float = 1.0 - (float(i) / denom) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden * float(i)
		var pt: Vector3 = _safe_unit_dir(Vector3(cos(theta) * r, y, sin(theta) * r), Vector3.UP)
		_nodes.append(pt)
		_node_is_land.append(is_land(pt))
		_neighbors.append([])

	# Connect each node to nearby neighbors on the sphere
	var max_chord: float = 0.34
	for i: int in range(count):
		var ni: Vector3 = _nodes[i]
		var nb_list: Array = _neighbors[i]
		for j: int in range(i + 1, count):
			if ni.distance_to(_nodes[j]) <= max_chord:
				nb_list.append(j)
				var nb_j: Array = _neighbors[j]
				nb_j.append(i)


func _nearest_graph_node(dir_n: Vector3, want_land: bool) -> int:
	var target: Vector3 = _safe_unit_dir(dir_n, Vector3.UP)
	var best_idx: int = -1
	var best_dot: float = -2.0
	for i: int in range(_nodes.size()):
		if _node_is_land[i] != want_land:
			continue
		var d: float = _nodes[i].dot(target)
		if is_finite(d) and d > best_dot:
			best_dot = d
			best_idx = i
	return best_idx


func compute_domain_path(from_raw: Vector3, to_raw: Vector3, domain: String) -> Array[Vector3]:
	var from_n: Vector3 = _safe_unit_dir(from_raw, Vector3.UP)
	var to_n: Vector3 = _safe_unit_dir(to_raw, Vector3.UP)

	if domain == "air":
		var air_pts: Array[Vector3] = []
		var segs: int = 12
		for i: int in range(segs + 1):
			var t: float = float(i) / float(segs)
			air_pts.append(_safe_slerp_dir(from_n, to_n, t))
		return air_pts

	if domain == "land":
		var start_land: Vector3 = find_nearest_land_point(from_n)
		var end_land: Vector3 = find_nearest_land_point(to_n)
		# Direct short overland check
		if _is_segment_pure(start_land, end_land, true, 8):
			var direct: Array[Vector3] = []
			for i: int in range(7):
				direct.append(_safe_slerp_dir(start_land, end_land, float(i) / 6.0))
			return direct
		var raw_land: Array[Vector3] = _astar_sphere(start_land, end_land, true)
		if raw_land.is_empty():
			return []
		return _smooth_path(raw_land)

	if domain == "sea":
		var port_from: Vector3 = find_nearest_ocean_point(from_n)
		var port_to: Vector3 = find_nearest_ocean_point(to_n)
		var raw_sea: Array[Vector3] = _astar_sphere(port_from, port_to, false)
		if raw_sea.is_empty():
			return []
		var full: Array[Vector3] = [from_n]
		for p: Vector3 in raw_sea:
			full.append(p)
		full.append(to_n)
		return _smooth_path(full)

	return [from_n, to_n]


func can_reach(from_raw: Vector3, to_raw: Vector3, domain: String) -> bool:
	var p: Array[Vector3] = compute_domain_path(from_raw, to_raw, domain)
	return p.size() >= 2


func _is_segment_pure(a: Vector3, b: Vector3, want_land: bool, steps: int) -> bool:
	if steps <= 1:
		return true
	var ua: Vector3 = _safe_unit_dir(a, Vector3.UP)
	var ub: Vector3 = _safe_unit_dir(b, ua)
	for i: int in range(1, steps):
		var mid: Vector3 = _safe_slerp_dir(ua, ub, float(i) / float(steps))
		if is_land(mid) != want_land:
			return false
	return true


func _astar_sphere(start_n: Vector3, goal_n: Vector3, want_land: bool) -> Array[Vector3]:
	if _nodes.is_empty() or _neighbors.size() != _nodes.size() or _node_is_land.size() != _nodes.size():
		return []
	var safe_start: Vector3 = _safe_unit_dir(start_n, Vector3.UP)
	var safe_goal: Vector3 = _safe_unit_dir(goal_n, Vector3.UP)
	var start_id: int = _nearest_graph_node(safe_start, want_land)
	var goal_id: int = _nearest_graph_node(safe_goal, want_land)
	if start_id < 0 or goal_id < 0:
		return []

	var open_set: Array[int] = [start_id]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start_id: 0.0}
	var f_score: Dictionary = {start_id: _sphere_dist(_nodes[start_id], _nodes[goal_id])}
	var closed: Dictionary = {}

	while not open_set.is_empty():
		var best_pos: int = 0
		var best_f: float = float(f_score.get(open_set[0], 1e9))
		for k: int in range(1, open_set.size()):
			var fk: float = float(f_score.get(open_set[k], 1e9))
			if is_finite(fk) and fk < best_f:
				best_f = fk
				best_pos = k
		var current: int = open_set[best_pos]
		open_set.remove_at(best_pos)

		if current == goal_id:
			var rev: Array[Vector3] = [safe_goal]
			var cur: int = current
			var guard_steps: int = _nodes.size() + 1
			while came_from.has(cur) and guard_steps > 0:
				rev.append(_nodes[cur])
				cur = int(came_from[cur])
				guard_steps -= 1
			rev.append(_nodes[start_id])
			rev.append(safe_start)
			rev.reverse()
			return rev

		closed[current] = true
		if current < 0 or current >= _neighbors.size():
			continue
		var nbs: Array = _neighbors[current]
		var cur_g: float = float(g_score.get(current, 1e9))
		if not is_finite(cur_g):
			continue
		for nb_v: Variant in nbs:
			var nb: int = int(nb_v)
			if nb < 0 or nb >= _node_is_land.size():
				continue
			if closed.has(nb):
				continue
			if _node_is_land[nb] != want_land:
				continue
			var step_cost: float = _sphere_dist(_nodes[current], _nodes[nb])
			var tent_g: float = cur_g + step_cost
			if not is_finite(tent_g):
				continue
			if tent_g < float(g_score.get(nb, 1e9)):
				var heur: float = _sphere_dist(_nodes[nb], _nodes[goal_id])
				if not is_finite(heur):
					continue
				came_from[nb] = current
				g_score[nb] = tent_g
				f_score[nb] = tent_g + heur
				if not open_set.has(nb):
					open_set.append(nb)
	return []


static func _sphere_dist(a: Vector3, b: Vector3) -> float:
	if not a.is_finite() or not b.is_finite():
		return 0.0
	var ua: Vector3 = _safe_unit_dir(a, Vector3.UP)
	var ub: Vector3 = _safe_unit_dir(b, ua)
	var d: float = ua.dot(ub)
	if not is_finite(d):
		return 0.0
	return acos(clampf(d, -1.0, 1.0))


static func _smooth_path(pts: Array[Vector3]) -> Array[Vector3]:
	if pts.size() <= 2:
		return pts
	var out: Array[Vector3] = [_safe_unit_dir(pts[0], Vector3.UP)]
	for i: int in range(1, pts.size() - 1):
		var prev_p: Vector3 = _safe_unit_dir(pts[i - 1], Vector3.UP)
		var cur_p: Vector3 = _safe_unit_dir(pts[i], prev_p)
		var next_p: Vector3 = _safe_unit_dir(pts[i + 1], cur_p)
		var avg: Vector3 = _safe_unit_dir(prev_p * 0.25 + cur_p * 0.5 + next_p * 0.25, cur_p)
		out.append(avg)
	out.append(_safe_unit_dir(pts[pts.size() - 1], out[out.size() - 1]))
	return out


static func sample_path_state(path: Array[Vector3], t: float, domain: String) -> Dictionary:
	if path.is_empty():
		return {"pos": Vector3.UP * GLOBE_RADIUS, "normal": Vector3.UP, "forward": Vector3.FORWARD}
	if path.size() == 1:
		var n0: Vector3 = _safe_unit_dir(path[0], Vector3.UP)
		var fwd0: Vector3 = Vector3.FORWARD
		if absf(n0.dot(fwd0)) > 0.99:
			fwd0 = _tangent_basis(n0)[0]
		return {"pos": n0 * (GLOBE_RADIUS + 0.5), "normal": n0, "forward": fwd0}

	var clamped_t: float = clampf(t, 0.0, 1.0) if is_finite(t) else 0.0
	var seg_count: int = path.size() - 1
	var scaled: float = clamped_t * float(seg_count)
	var idx: int = clampi(int(floor(scaled)), 0, seg_count - 1)
	var frac: float = clampf(scaled - float(idx), 0.0, 1.0)
	var a: Vector3 = _safe_unit_dir(path[idx], Vector3.UP)
	var b: Vector3 = _safe_unit_dir(path[idx + 1], a)
	var cur_n: Vector3 = _safe_slerp_dir(a, b, frac)
	var next_n: Vector3 = _safe_slerp_dir(a, b, minf(1.0, frac + 0.08))
	var fwd: Vector3 = next_n - cur_n
	if not fwd.is_finite() or fwd.length_squared() < 1e-8:
		fwd = b - a
	var tangent_fwd: Vector3 = fwd - cur_n * fwd.dot(cur_n)
	fwd = _safe_unit_dir(tangent_fwd, _tangent_basis(cur_n)[0])

	var alt: float = GLOBE_RADIUS + LAND_ALTITUDE
	if domain == "air":
		alt = GLOBE_RADIUS + AIR_ALTITUDE + sin(clamped_t * PI) * 0.85
	elif domain == "sea":
		alt = GLOBE_RADIUS + SEA_ALTITUDE
	else:
		alt = surface_radius_at(cur_n) + LAND_ALTITUDE

	return {
		"pos": cur_n * alt,
		"normal": cur_n,
		"forward": fwd,
	}


static func build_planet_visuals(globe_root: Node3D) -> void:
	if globe_root == null or not is_instance_valid(globe_root):
		return
	# 1. High-resolution seamless spherical ocean shader (3D object-space waves + Fresnel sky sheen)
	var ocean_mat: Material = null
	var water_shader: Shader = load("res://src/shaders/spherical_water.gdshader") as Shader
	if water_shader != null:
		var sm: ShaderMaterial = ShaderMaterial.new()
		sm.shader = water_shader
		sm.set_shader_parameter("shallow_color", Color(0.02, 0.50, 0.66, 1.0))
		sm.set_shader_parameter("deep_color", Color(0.0, 0.20, 0.46, 1.0))
		sm.set_shader_parameter("foam_color", Color(0.30, 0.78, 0.86, 0.94))
		sm.set_shader_parameter("wave_speed", 0.78)
		sm.set_shader_parameter("ripple_scale", 12.0)
		ocean_mat = sm
	else:
		ocean_mat = PartMeshFactory.make_solid_material(Color(0.06, 0.36, 0.68), 0.22, 0.14)
	var osph: SphereMesh = SphereMesh.new()
	osph.radius = GLOBE_RADIUS
	osph.height = GLOBE_RADIUS * 2.0
	osph.radial_segments = 144
	osph.rings = 72
	var ocean: MeshInstance3D = MeshInstance3D.new()
	ocean.mesh = osph
	ocean.material_override = ocean_mat
	ocean.name = "OceanSphere"
	globe_root.add_child(ocean)

	# 2. Displaced procedural terrain sphere matching sample_height() 1:1 with hand-painted PBR grass detail
	var terrain_mesh: ArrayMesh = _build_displaced_terrain_mesh(216, 120)
	var terrain_mi: MeshInstance3D = MeshInstance3D.new()
	terrain_mi.name = "ContinentTerrain"
	terrain_mi.mesh = terrain_mesh
	terrain_mi.material_override = LookKit.make_globe_material(GLOBE_RADIUS, LAND_HEIGHT_SCALE)
	globe_root.add_child(terrain_mi)

	# 2b. Soft Translucent Planet Cloud Layer
	var clouds: MeshInstance3D = MeshInstance3D.new()
	clouds.name = "PlanetClouds"
	var csph: SphereMesh = SphereMesh.new()
	csph.radius = GLOBE_RADIUS + 0.55
	csph.height = (GLOBE_RADIUS + 0.55) * 2.0
	csph.radial_segments = 64
	csph.rings = 36
	clouds.mesh = csph
	var cloud_mat: ShaderMaterial = AssetLib.make_clouds_material()
	cloud_mat.set_shader_parameter("cloud_color", Color(0.90, 0.96, 1.0))
	cloud_mat.set_shader_parameter("scatter", Color(0.36, 0.42, 0.48))
	clouds.material_override = cloud_mat
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	globe_root.add_child(clouds)

	# 3. Atmospheric Fresnel halo
	var atmo_shader: Shader = load("res://src/shaders/planet_atmosphere.gdshader") as Shader
	if atmo_shader != null:
		var atmo: MeshInstance3D = MeshInstance3D.new()
		atmo.name = "AtmosphereHalo"
		var asph: SphereMesh = SphereMesh.new()
		asph.radius = GLOBE_RADIUS + 1.12
		asph.height = (GLOBE_RADIUS + 1.12) * 2.0
		atmo.mesh = asph
		var am: ShaderMaterial = ShaderMaterial.new()
		am.shader = atmo_shader
		am.set_shader_parameter("body_share", GLOBE_RADIUS / (GLOBE_RADIUS + 1.12))
		atmo.material_override = am
		globe_root.add_child(atmo)


static func _build_displaced_terrain_mesh(lon_segs: int, lat_segs: int) -> ArrayMesh:
	var safe_lon: int = maxi(lon_segs, 3)
	var safe_lat: int = maxi(lat_segs, 2)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grid_pos: Array = []
	var grid_col: Array = []
	for lat: int in range(safe_lat + 1):
		var v: float = float(lat) / float(safe_lat)
		var phi: float = v * PI
		var sin_p: float = sin(phi)
		var cos_p: float = cos(phi)
		var row_p: Array[Vector3] = []
		var row_c: Array[Color] = []
		for lon: int in range(safe_lon + 1):
			var u: float = float(lon) / float(safe_lon)
			var theta: float = u * TAU
			var dir: Vector3 = _safe_unit_dir(Vector3(sin_p * cos(theta), cos_p, sin_p * sin(theta)), Vector3.UP)
			var h: float = sample_height(dir)
			# Land slopes continuously below the sea, so the waterline is a clean cut.
			var r: float = GLOBE_RADIUS + clampf(h, -0.25, 0.95) * LAND_HEIGHT_SCALE
			var col: Color = Color.WHITE
			row_p.append(dir * r)
			row_c.append(col)
		grid_pos.append(row_p)
		grid_col.append(row_c)

	for lat: int in range(safe_lat):
		var r0: Array = grid_pos[lat]
		var r1: Array = grid_pos[lat + 1]
		var c0: Array = grid_col[lat]
		var c1: Array = grid_col[lat + 1]
		for lon: int in range(safe_lon):
			var p00: Vector3 = r0[lon]
			var p10: Vector3 = r0[lon + 1]
			var p01: Vector3 = r1[lon]
			var p11: Vector3 = r1[lon + 1]

			var col00: Color = c0[lon]
			var col10: Color = c0[lon + 1]
			var col01: Color = c1[lon]
			var col11: Color = c1[lon + 1]

			# Triangle 1 (CW when viewed from outside)
			st.set_color(col00)
			st.add_vertex(p00)
			st.set_color(col01)
			st.add_vertex(p01)
			st.set_color(col10)
			st.add_vertex(p10)

			# Triangle 2 (CW when viewed from outside)
			st.set_color(col10)
			st.add_vertex(p10)
			st.set_color(col01)
			st.add_vertex(p01)
			st.set_color(col11)
			st.add_vertex(p11)

	st.generate_normals()
	return st.commit()


static func decorate_continents(globe_root: Node3D, avoid_normals: Array[Vector3]) -> void:
	if globe_root == null or not is_instance_valid(globe_root):
		return
	var existing: Node = globe_root.get_node_or_null("ContinentProps")
	if existing != null and is_instance_valid(existing):
		existing.queue_free()

	var props_root: Node3D = Node3D.new()
	props_root.name = "ContinentProps"
	globe_root.add_child(props_root)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7731

	var placed_mountains: Array[Vector3] = []
	var placed_forests: Array[Vector3] = []
	var golden: float = PI * (3.0 - sqrt(5.0))
	var sample_count: int = 320
	var sample_denom: float = maxf(1.0, float(sample_count - 1))

	# Pass 1: Radially oriented alpine mountain_peak ridges on high continental interiors
	for i: int in range(sample_count):
		var y: float = 1.0 - (float(i) / sample_denom) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden * float(i) + rng.randf_range(-0.12, 0.12)
		var dir: Vector3 = _safe_unit_dir(Vector3(cos(theta) * r, y, sin(theta) * r), Vector3.UP)
		var h: float = sample_height(dir)
		if h < 0.38:
			continue
		if _is_too_close_to_list(dir, avoid_normals, 0.25):
			continue
		if _is_too_close_to_list(dir, placed_mountains, 0.22):
			continue

		var m_scale: float = rng.randf_range(0.58, 0.86)
		var m_tint: Color = Color(
			rng.randf_range(0.94, 1.0),
			rng.randf_range(0.95, 1.0),
			rng.randf_range(0.96, 1.0)
		)
		var peak: Node3D = AssetLib.spawn_model("mountain_peak", m_scale, m_tint)
		if peak == null or not is_instance_valid(peak):
			continue
		_apply_globe_prop_rim(peak, 0.30, 0.38, false)
		var surf_r: float = surface_radius_at(dir)
		peak.position = dir * (surf_r - 0.08)
		_orient_radial(peak, dir, rng.randf_range(0.0, TAU))
		props_root.add_child(peak)
		placed_mountains.append(dir)
		if placed_mountains.size() >= 26:
			break

	# Pass 2: Lush mini_pine_cluster forests across temperate land away from cities, geysers & peaks
	for i: int in range(sample_count):
		var idx: int = (i * 7 + 13) % sample_count
		var y: float = 1.0 - (float(idx) / sample_denom) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden * float(idx) + rng.randf_range(-0.18, 0.18)
		var dir: Vector3 = _safe_unit_dir(Vector3(cos(theta) * r, y, sin(theta) * r), Vector3.UP)
		var h: float = sample_height(dir)
		if h < 0.14 or h > 0.56:
			continue
		if _is_too_close_to_list(dir, avoid_normals, 0.21):
			continue
		if _is_too_close_to_list(dir, placed_mountains, 0.16):
			continue
		if _is_too_close_to_list(dir, placed_forests, 0.16):
			continue

		var f_scale: float = rng.randf_range(0.38, 0.58)
		var f_tint: Color = Color(
			rng.randf_range(0.86, 1.0),
			rng.randf_range(0.93, 1.0),
			rng.randf_range(0.82, 0.96)
		)
		var pine: Node3D = AssetLib.spawn_model("mini_pine_cluster", f_scale, f_tint)
		if pine == null or not is_instance_valid(pine):
			continue
		_apply_globe_prop_rim(pine, 0.26, 0.32, true)
		var surf_r: float = surface_radius_at(dir)
		pine.position = dir * (surf_r - 0.06)
		_orient_radial(pine, dir, rng.randf_range(0.0, TAU))
		props_root.add_child(pine)
		placed_forests.append(dir)
		if placed_forests.size() >= 48:
			break


static func _apply_globe_prop_rim(node: Node, rim_val: float, rim_tint_val: float, is_pine: bool) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.material_override is StandardMaterial3D:
			var ov_mat: StandardMaterial3D = _tune_globe_prop_material(
				mi.material_override as StandardMaterial3D, rim_val, rim_tint_val, is_pine
			)
			if ov_mat != null:
				mi.material_override = ov_mat
		elif mi.mesh != null:
			var surf_count: int = mi.mesh.get_surface_count()
			for s: int in range(surf_count):
				var src_mat: Material = mi.get_surface_override_material(s)
				if src_mat == null:
					src_mat = mi.mesh.surface_get_material(s)
				if src_mat is StandardMaterial3D:
					var dup: StandardMaterial3D = _tune_globe_prop_material(
						src_mat as StandardMaterial3D, rim_val, rim_tint_val, is_pine
					)
					if dup != null:
						mi.set_surface_override_material(s, dup)
	for ch: Node in node.get_children():
		_apply_globe_prop_rim(ch, rim_val, rim_tint_val, is_pine)


static func _tune_globe_prop_material(src_mat: StandardMaterial3D, rim_val: float, rim_tint_val: float, is_pine: bool) -> StandardMaterial3D:
	if src_mat == null:
		return null
	var mat: StandardMaterial3D = src_mat.duplicate() as StandardMaterial3D
	if mat == null:
		return null
	var m_name: String = mat.resource_name.to_lower()
	var col: Color = mat.albedo_color
	if not is_finite(col.r) or not is_finite(col.g) or not is_finite(col.b):
		col = Color.WHITE
	var luma: float = col.get_luminance()

	# Preserve native PBR textures while mapping roughness into satin-clay range (0.68–0.78)
	var src_rough: float = mat.roughness if is_finite(mat.roughness) else 0.72
	var src_metal: float = mat.metallic if is_finite(mat.metallic) else 0.0
	var src_spec: float = mat.metallic_specular if is_finite(mat.metallic_specular) else 0.36
	var safe_rim: float = clampf(rim_val, 0.0, 1.0) if is_finite(rim_val) else 0.28
	var safe_rim_tint: float = clampf(rim_tint_val, 0.0, 1.0) if is_finite(rim_tint_val) else 0.35
	var rough_t: float = clampf((src_rough - 0.40) / 0.52, 0.0, 1.0)
	mat.roughness = lerpf(0.68, 0.78, rough_t)
	mat.metallic = minf(src_metal, 0.08)
	mat.metallic_specular = minf(src_spec, 0.36)
	mat.rim_enabled = true
	mat.rim = safe_rim
	mat.rim_tint = safe_rim_tint

	var emit_energy: float = 0.06
	if is_pine:
		if m_name.find("bark") != -1:
			if luma < 0.36:
				col = col.lerp(Color(0.50, 0.38, 0.28), 0.25)
			mat.roughness = 0.78
			emit_energy = 0.06
		elif m_name.find("pebble") != -1:
			mat.roughness = 0.75
			emit_energy = 0.05
		else:
			if luma < 0.45:
				col = col.lerp(Color(0.24, 0.58, 0.36), 0.22)
			col = col.lerp(Color(0.28, 0.72, 0.38), 0.14)
			if luma > 0.78:
				col = col.lerp(Color(0.56, 0.78, 0.52), 0.20)
			emit_energy = 0.08
	else:
		if m_name.find("snow") != -1 or luma > 0.82:
			col = col.lerp(Color(0.84, 0.89, 0.94), 0.28)
			emit_energy = 0.05
		else:
			if luma < 0.46:
				col = col.lerp(Color(0.46, 0.52, 0.60), 0.28)
			col = col.lerp(Color(0.52, 0.56, 0.62), 0.10)
			emit_energy = 0.06

	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = minf(emit_energy, 0.25)
	return mat


static func _is_too_close_to_list(dir: Vector3, list: Array[Vector3], min_angle: float) -> bool:
	if not dir.is_finite() or not is_finite(min_angle):
		return false
	var u_dir: Vector3 = _safe_unit_dir(dir, Vector3.UP)
	var min_dot: float = cos(min_angle)
	for other: Vector3 in list:
		if not other.is_finite() or other.length_squared() <= 1e-10:
			continue
		if u_dir.dot(_safe_unit_dir(other, u_dir)) > min_dot:
			return true
	return false


static func _orient_radial(node: Node3D, n: Vector3, yaw: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	var up: Vector3 = _safe_unit_dir(n, Vector3.UP)
	var ref: Vector3 = Vector3.RIGHT if absf(up.dot(Vector3.UP)) > 0.92 else Vector3.UP
	var x_ax: Vector3 = _safe_unit_dir(ref.cross(up), Vector3.RIGHT)
	var z_ax: Vector3 = _safe_unit_dir(x_ax.cross(up), Vector3.FORWARD)
	var safe_yaw: float = yaw if is_finite(yaw) else 0.0
	var base_b: Basis = Basis(x_ax, up, z_ax)
	node.basis = base_b.rotated(up, safe_yaw)
