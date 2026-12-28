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

## Uninhabited islands in the wide seas: direction and reach in radians. A negative reach is an atoll.
## Only for the eye: no road leads there, and ships sail around them.
const ISLES: Array[Vector4] = [
	# East
	Vector4(0.98, -0.02, 0.10, 0.27), Vector4(0.93, 0.32, 0.02, 0.17), Vector4(0.90, 0.05, -0.36, 0.15), Vector4(0.78, 0.56, 0.18, 0.15),
	Vector4(0.92, -0.34, 0.24, -0.20), Vector4(0.72, -0.62, 0.30, 0.18), Vector4(0.76, 0.42, -0.46, -0.21),
	# West
	Vector4(-0.97, -0.16, -0.10, 0.28), Vector4(-0.88, -0.44, 0.10, 0.16), Vector4(-0.90, 0.28, -0.30, 0.17), Vector4(-0.72, 0.62, -0.14, 0.19),
	Vector4(-0.72, -0.62, -0.20, -0.21), Vector4(-0.78, 0.22, -0.60, 0.14),
	# Behind
	Vector4(-0.08, 0.30, -0.95, 0.24), Vector4(0.24, 0.24, -0.94, 0.15), Vector4(-0.38, 0.36, -0.85, 0.14), Vector4(0.50, 0.16, -0.85, 0.16),
	Vector4(-0.50, 0.66, -0.56, -0.20),
	# Around the south
	Vector4(0.36, -0.86, -0.32, 0.24), Vector4(0.10, -0.84, -0.54, 0.14), Vector4(0.60, -0.78, -0.10, 0.14), Vector4(-0.44, -0.80, -0.38, 0.15),
	# In front
	Vector4(0.30, -0.50, 0.81, 0.17), Vector4(0.10, -0.62, 0.78, 0.13), Vector4(0.50, -0.60, 0.62, -0.18), Vector4(0.18, 0.74, 0.64, 0.17),
	Vector4(0.42, 0.72, 0.52, 0.13), Vector4(-0.36, 0.76, 0.52, -0.18),
]
const SEA_BED: float = -0.34

static var _lobe_dirs: PackedVector3Array = PackedVector3Array()
## Depth of the sea, written along with the land.
static var _sea_bed: ImageTexture = null
static var _isle_dirs: PackedVector3Array = PackedVector3Array()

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
	if _lobe_dirs.is_empty():
		for one: Dictionary in CONTINENT_LOBES:
			_lobe_dirs.append((one["dir"] as Vector3).normalized())
	var h: float = SEA_BED
	for i: int in range(_lobe_dirs.size()):
		var lobe: Dictionary = CONTINENT_LOBES[i]
		var c: Vector3 = _lobe_dirs[i]
		var rad: float = float(lobe["rad"])
		var peak: float = float(lobe["peak"])
		if not is_finite(rad) or rad <= 0.0 or not is_finite(peak):
			continue
		var ang: float = acos(clampf(bent.dot(c), -1.0, 1.0))
		if ang < rad:
			var f: float = 1.0 - (ang / rad)
			var smooth_f: float = f * f * (3.0 - 2.0 * f)
			var lift: float = -0.34 + smooth_f * peak
			# Where two lobes meet, a soft fillet instead of a sharp notch in the coast.
			var gap: float = maxf(0.0, 0.16 - absf(h - lift)) / 0.16
			h = maxf(h, lift) + gap * gap * 0.04 * smoothstep(0.0, 0.2, smooth_f)
	h = maxf(h, _isle_height(n + (bent - n) * 0.3 + _isle_bend(n)))
	# Deterministic multi-frequency coastline detail
	var n1: float = sin(n.x * 5.2 + n.z * 4.1) * cos(n.y * 5.7 - n.x * 2.3) * 0.10
	var n2: float = sin(n.z * 10.3 - n.y * 8.4) * 0.045
	var n3: float = sin(n.x * 21.0 + n.y * 13.0) * sin(n.z * 19.0 - n.y * 15.0) * 0.040
	var total: float = h + n1 + n2 + n3
	return total if is_finite(total) else -0.34


## Small waves in the lookup give every island its own bays and capes.
static func _isle_bend(n: Vector3) -> Vector3:
	return Vector3(
		sin(n.y * 17.0 + n.z * 9.0) * 0.045 + sin(n.z * 31.0 - n.y * 23.0) * 0.018,
		sin(n.z * 15.0 - n.x * 12.0 + 1.7) * 0.045 + sin(n.x * 29.0 + n.z * 25.0) * 0.018,
		sin(n.x * 18.0 + n.y * 11.0 + 0.8) * 0.045 + sin(n.y * 33.0 - n.x * 21.0) * 0.018)


## How far the islands lift the sea bed here, SEA_BED where there are none.
static func _isle_height(at: Vector3) -> float:
	if _isle_dirs.is_empty():
		for one: Vector4 in ISLES:
			_isle_dirs.append(Vector3(one.x, one.y, one.z).normalized())
	var top: float = SEA_BED
	for i: int in range(_isle_dirs.size()):
		var away: float = at.distance_squared_to(_isle_dirs[i])
		if away > 0.21:
			continue
		var reach: float = ISLES[i].w
		var part: float = sqrt(away) / absf(reach)
		if part >= 1.6:
			continue
		# Shallow water all around, wider than the island itself.
		top = maxf(top, SEA_BED + smoothstep(1.6, 0.7, part) * 0.20)
		if reach > 0.0:
			top = maxf(top, SEA_BED + smoothstep(1.0, 0.0, part) * (0.42 + reach * 1.9))
		else:
			# A ring of sand, broken by the noise of the coast, around a shallow lagoon.
			top = maxf(top, SEA_BED + maxf(smoothstep(0.34, 0.0, absf(part - 0.62)) * 0.46, smoothstep(0.9, 0.5, part) * 0.27))
	return top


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
	# Nodes at an island have no neighbours, so it is no bridge for wagons and no way for ships.
	var wild: Array[bool] = []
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
		wild.append(_isle_height(pt + _isle_bend(pt)) > -0.10)

	# Connect each node to nearby neighbors on the sphere
	var max_chord: float = 0.34
	for i: int in range(count):
		var ni: Vector3 = _nodes[i]
		var nb_list: Array = _neighbors[i]
		for j: int in range(i + 1, count):
			if not wild[i] and not wild[j] and ni.distance_to(_nodes[j]) <= max_chord and not _is_isle((ni + _nodes[j]).normalized()):
				nb_list.append(j)
				var nb_j: Array = _neighbors[j]
				nb_j.append(i)


static func _is_isle(n: Vector3) -> bool:
	return _isle_height(n + _isle_bend(n)) > -0.05


func _nearest_graph_node(dir_n: Vector3, want_land: bool) -> int:
	var target: Vector3 = _safe_unit_dir(dir_n, Vector3.UP)
	var best_idx: int = -1
	var best_dot: float = -2.0
	for i: int in range(_nodes.size()):
		if _node_is_land[i] != want_land or (_neighbors[i] as Array).is_empty():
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
	var terrain_mesh: ArrayMesh = await _build_displaced_terrain_mesh(216, 120)
	await StageBreath.pause()
	var terrain_mi: MeshInstance3D = MeshInstance3D.new()
	terrain_mi.name = "ContinentTerrain"
	terrain_mi.mesh = terrain_mesh
	terrain_mi.material_override = LookKit.make_globe_material(GLOBE_RADIUS, LAND_HEIGHT_SCALE)
	globe_root.add_child(terrain_mi)
	if ocean_mat is ShaderMaterial:
		(ocean_mat as ShaderMaterial).set_shader_parameter("sea_bed", _sea_bed)
		(ocean_mat as ShaderMaterial).set_shader_parameter("has_bed", 1.0)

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

	var bed: PackedFloat32Array = PackedFloat32Array()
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
			if lon < safe_lon:
				# 0 is the deep sea, 0.8 the waterline.
				bed.append(clampf((h + 0.40) * 2.0, 0.0, 1.0))
			row_p.append(dir * r)
			row_c.append(col)
		grid_pos.append(row_p)
		grid_col.append(row_c)
		await StageBreath.pause()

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
		await StageBreath.pause()

	_sea_bed = _paint_sea_bed(bed, safe_lon)
	await StageBreath.pause()
	st.generate_normals()
	return st.commit()


## Red is the height of the sea bed, green how steep it is: waves break on a slope, not on a sandbank.
static func _paint_sea_bed(bed: PackedFloat32Array, wide: int) -> ImageTexture:
	var tall: int = bed.size() / wide
	var image: Image = Image.create_empty(wide, tall, false, Image.FORMAT_RGH)
	for y: int in range(tall):
		var up: int = maxi(0, y - 1)
		var down: int = mini(tall - 1, y + 1)
		var step_down: float = PI / float(tall - 1) * float(down - up)
		var step_right: float = 2.0 * TAU / float(wide) * maxf(0.1, sin(PI * float(y) / float(tall - 1)))
		for x: int in range(wide):
			var south: float = (bed[down * wide + x] - bed[up * wide + x]) / step_down
			var east: float = (bed[y * wide + (x + 1) % wide] - bed[y * wide + posmod(x - 1, wide)]) / step_right
			image.set_pixel(x, y, Color(bed[y * wide + x], smoothstep(0.8, 2.4, sqrt(south * south + east * east)), 0.0))
	return ImageTexture.create_from_image(image)


## Mountain chains on the high ground and groves on the green, one draw call each.
static func decorate_continents(globe_root: Node3D, avoid_normals: Array[Vector3]) -> void:
	if globe_root == null or not is_instance_valid(globe_root):
		return
	var existing: Node = globe_root.get_node_or_null("ContinentProps")
	if existing != null and is_instance_valid(existing):
		existing.free()
	var props_root: Node3D = Node3D.new()
	props_root.name = "ContinentProps"
	globe_root.add_child(props_root)
	var nature: Dictionary = place_nature(avoid_normals)
	props_root.add_child(PlanetLand.crowd("Mountains", PlanetLand.peak_mesh(), nature["rocks"], nature["rock_tints"]))
	await StageBreath.pause()
	props_root.add_child(PlanetLand.crowd("Groves", PlanetLand.tree_mesh(), nature["trees"], nature["tree_tints"]))
	await StageBreath.pause()
	props_root.add_child(PlanetLand.crowd("Firs", PlanetLand.fir_mesh(), nature["firs"], nature["fir_tints"]))
	await StageBreath.pause()
	var land: MeshInstance3D = globe_root.get_node_or_null("ContinentTerrain") as MeshInstance3D
	if land != null and land.material_override is ShaderMaterial:
		(land.material_override as ShaderMaterial).set_shader_parameter("ground_map", PlanetLand.ground_map(nature["ground"]))


static func place_nature(avoid_normals: Array[Vector3]) -> Dictionary:
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = 7731
	var peaks: Array[Vector3] = []
	var hearts: Array[Vector3] = []
	var rocks: Array[Transform3D] = []
	var rock_tints: Array[Color] = []
	var trees: Array[Transform3D] = []
	var tree_tints: Array[Color] = []
	var firs: Array[Transform3D] = []
	var fir_tints: Array[Color] = []
	# Shade under trees and scree around rocks, painted onto the land.
	var ground: Array = []
	var count: int = 2600
	for i: int in range(count):
		var dir: Vector3 = _spiral_dir(i, count)
		var h: float = sample_height(dir)
		if h < 0.40 or _is_too_close_to_list(dir, avoid_normals, 0.185) or _is_too_close_to_list(dir, peaks, 0.052):
			continue
		peaks.append(dir)
		var size: float = lerpf(0.42, 0.92, smoothstep(0.40, 0.68, h)) * dice.randf_range(0.75, 1.2)
		var wide: float = size * dice.randf_range(0.95, 1.25)
		ground.append([dir, wide * 1.35 / GLOBE_RADIUS, 0.0, 1.0])
		rocks.append(PlanetLand.standing(dir, surface_radius_at(dir) - 0.06, dice.randf() * TAU, Vector3(wide, size * 0.82, wide)))
		rock_tints.append(Color.WHITE.darkened(dice.randf() * 0.14))
	for i: int in range(count):
		var dir: Vector3 = _spiral_dir((i * 7 + 13) % count, count)
		var h: float = sample_height(dir)
		if hearts.size() >= 110 or h < 0.12 or h > 0.46 or _is_too_close_to_list(dir, avoid_normals, 0.21) or _is_too_close_to_list(dir, hearts, 0.10):
			continue
		hearts.append(dir)
		var leaf: Color = Color(0.20, 0.52, 0.20).lerp(Color(0.46, 0.68, 0.22), dice.randf())
		if hearts.size() % 7 == 3:
			leaf = Color(0.80, 0.44, 0.18)
		for t: int in range(26):
			var at: Vector3 = (dir + Vector3(dice.randfn(), dice.randfn(), dice.randfn()) * 0.030).normalized()
			if sample_height(at) < 0.09 or _is_too_close_to_list(at, avoid_normals, 0.18) or _is_too_close_to_list(at, peaks, 0.055):
				continue
			# Tall in the middle of a grove, bushes at its edge.
			var tall: float = lerpf(0.36, 0.17, smoothstep(0.0, 0.07, at.distance_to(dir))) * dice.randf_range(0.8, 1.2)
			var stand: Transform3D = PlanetLand.standing(at, surface_radius_at(at) - 0.02, dice.randf() * TAU, Vector3(1.0, dice.randf_range(0.9, 1.2), 1.0) * tall)
			ground.append([at, tall * 0.75 / GLOBE_RADIUS, 0.85, 0.0])
			if h > 0.30:
				firs.append(stand)
				fir_tints.append(Color(0.22, 0.56, 0.40).lerp(Color(0.38, 0.68, 0.40), dice.randf()))
			else:
				trees.append(stand)
				tree_tints.append(leaf.lerp(Color(0.72, 0.78, 0.30), dice.randf() * 0.25))
	return {"rocks": rocks, "rock_tints": rock_tints, "trees": trees, "tree_tints": tree_tints, "firs": firs, "fir_tints": fir_tints, "ground": ground}


static func _spiral_dir(i: int, count: int) -> Vector3:
	var y: float = 1.0 - 2.0 * (float(i) + 0.5) / float(count)
	var turn: float = float(i) * 2.39996
	return Vector3(cos(turn) * sqrt(1.0 - y * y), y, sin(turn) * sqrt(1.0 - y * y))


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
