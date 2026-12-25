extends RefCounted

const TribalTerrain: Script = preload("res://src/stages/tribal/tribal_terrain.gd")

const CELL_SIZE: float = 2.0
const HALF_EXTENT: float = 48.0
const GRID_N: int = 49 # -48 .. +48 inclusive

const _DIR_EPS_SQ: float = 1e-6
const _OBSTACLE_PAD: float = 0.55
const _TANGENT_FLIP_EPS: float = 0.02
const _DIAG_COST: float = 1.41421356

var _blocked: PackedByteArray = PackedByteArray()
var _obstacles: Array[Dictionary] = []


func _init() -> void:
	_blocked.resize(GRID_N * GRID_N)
	_blocked.fill(0)
	_mark_water_cells()


func _is_finite_v2(v: Vector2) -> bool:
	return is_finite(v.x) and is_finite(v.y)


func _is_finite_v3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _clamp_to_island(p: Vector2, margin: float) -> Vector2:
	if not _is_finite_v2(p):
		return Vector2.ZERO
	var max_r: float = maxf(0.0, TribalTerrain.ISLAND_RADIUS - margin)
	var len_sq: float = p.length_squared()
	if len_sq > max_r * max_r and len_sq > _DIR_EPS_SQ:
		return (p / sqrt(len_sq)) * max_r
	return p


func _safe_surface_point(p: Vector2) -> Vector3:
	var sx: float = p.x if is_finite(p.x) else 0.0
	var sz: float = p.y if is_finite(p.y) else 0.0
	var h: float = TribalTerrain.get_surface_height(sx, sz)
	if not is_finite(h):
		h = 0.05
	return Vector3(sx, h, sz)


func _is_inside_any_obstacle(p: Vector2) -> bool:
	for obs: Dictionary in _obstacles:
		var c_var: Variant = obs.get("pos", Vector2.ZERO)
		if not (c_var is Vector2):
			continue
		var c: Vector2 = c_var as Vector2
		var r_var: Variant = obs.get("radius", 0.0)
		if not (r_var is float or r_var is int):
			continue
		var obs_r: float = float(r_var)
		if not _is_finite_v2(c) or not is_finite(obs_r):
			continue
		var pad: float = maxf(0.0, obs_r) + _OBSTACLE_PAD
		if p.distance_squared_to(c) < pad * pad:
			return true
	return false


func _push_out_of_obstacles(p: Vector2, approach_from: Vector2, fallback_pt: Vector2) -> Vector2:
	var out: Vector2 = p
	for _pass: int in range(2):
		var moved: bool = false
		for obs: Dictionary in _obstacles:
			var c_var: Variant = obs.get("pos", Vector2.ZERO)
			if not (c_var is Vector2):
				continue
			var c: Vector2 = c_var as Vector2
			var r_var: Variant = obs.get("radius", 0.0)
			if not (r_var is float or r_var is int):
				continue
			var obs_r: float = float(r_var)
			if not _is_finite_v2(c) or not is_finite(obs_r):
				continue
			var pad: float = maxf(0.0, obs_r) + _OBSTACLE_PAD
			var diff: Vector2 = out - c
			var dist_sq: float = diff.length_squared()
			if dist_sq < pad * pad:
				var away: Vector2
				if dist_sq < _DIR_EPS_SQ:
					var fdiff: Vector2 = approach_from - c
					var f_sq: float = fdiff.length_squared()
					if _is_finite_v2(fdiff) and f_sq >= _DIR_EPS_SQ:
						away = fdiff / sqrt(f_sq)
					else:
						away = Vector2(1.0, 0.0)
				else:
					away = diff / sqrt(dist_sq)
				out = c + away * (pad + 0.05)
				moved = true
		if not moved:
			break
	out = _clamp_to_island(out, 2.0)
	if _is_inside_any_obstacle(out) and _is_finite_v2(fallback_pt):
		var fb_cell: Vector2i = _world_to_grid(Vector3(fallback_pt.x, 0.0, fallback_pt.y))
		if not _is_blocked(fb_cell.x, fb_cell.y):
			return fallback_pt
	return out


func _mark_water_cells() -> void:
	var max_r: float = TribalTerrain.ISLAND_RADIUS - 1.5
	for gz: int in range(GRID_N):
		for gx: int in range(GRID_N):
			var wp: Vector2 = _grid_to_world(gx, gz)
			var r: float = wp.length()
			if r > max_r:
				_blocked[gz * GRID_N + gx] = 1


func add_obstacle(pos: Vector3, radius: float) -> void:
	if not _is_finite_v3(pos) or not is_finite(radius):
		return
	var safe_r: float = maxf(0.0, radius)
	var c: Vector2 = Vector2(pos.x, pos.z)
	_obstacles.append({"pos": c, "radius": safe_r})
	var pad: float = safe_r + _OBSTACLE_PAD
	var pad_sq: float = pad * pad
	var min_x: int = clampi(_world_to_grid_coord(c.x - pad), 0, GRID_N - 1)
	var max_x: int = clampi(_world_to_grid_coord(c.x + pad), 0, GRID_N - 1)
	var min_z: int = clampi(_world_to_grid_coord(c.y - pad), 0, GRID_N - 1)
	var max_z: int = clampi(_world_to_grid_coord(c.y + pad), 0, GRID_N - 1)
	for gz: int in range(min_z, max_z + 1):
		for gx: int in range(min_x, max_x + 1):
			var wp: Vector2 = _grid_to_world(gx, gz)
			if wp.distance_squared_to(c) <= pad_sq:
				_blocked[gz * GRID_N + gx] = 1


func _world_to_grid_coord(v: float) -> int:
	if not is_finite(v):
		return GRID_N / 2
	return clampi(int(round((v + HALF_EXTENT) / CELL_SIZE)), 0, GRID_N - 1)


func _world_to_grid(pos: Vector3) -> Vector2i:
	return Vector2i(_world_to_grid_coord(pos.x), _world_to_grid_coord(pos.z))


func _grid_to_world(gx: int, gz: int) -> Vector2:
	return Vector2(-HALF_EXTENT + float(gx) * CELL_SIZE, -HALF_EXTENT + float(gz) * CELL_SIZE)


func _is_blocked(gx: int, gz: int) -> bool:
	if gx < 0 or gx >= GRID_N or gz < 0 or gz >= GRID_N:
		return true
	return _blocked[gz * GRID_N + gx] != 0


func _nearest_walkable(cell: Vector2i) -> Vector2i:
	var cx: int = clampi(cell.x, 0, GRID_N - 1)
	var cz: int = clampi(cell.y, 0, GRID_N - 1)
	var clamped_cell: Vector2i = Vector2i(cx, cz)
	if not _is_blocked(cx, cz):
		return clamped_cell
	var best_cell: Vector2i = clamped_cell
	var best_dist_sq: int = 1000000
	var found: bool = false
	for rad: int in range(1, 7):
		if found and rad * rad >= best_dist_sq:
			break
		for dz: int in range(-rad, rad + 1):
			for dx: int in range(-rad, rad + 1):
				if absi(dx) != rad and absi(dz) != rad:
					continue
				var nx: int = cx + dx
				var nz: int = cz + dz
				if not _is_blocked(nx, nz):
					var d_sq: int = dx * dx + dz * dz
					if d_sq < best_dist_sq:
						best_dist_sq = d_sq
						best_cell = Vector2i(nx, nz)
						found = true
	return best_cell


func _has_line_of_sight(a: Vector2, b: Vector2, avoid_water: bool) -> bool:
	if not _is_finite_v2(a) or not _is_finite_v2(b):
		return false
	var ab: Vector2 = b - a
	var ab_len_sq: float = ab.length_squared()
	if ab_len_sq < _DIR_EPS_SQ:
		return true
	var dist: float = sqrt(ab_len_sq)
	var steps: int = maxi(1, int(ceil(dist / 0.75)))
	var max_r: float = TribalTerrain.ISLAND_RADIUS - 1.5
	var max_r_sq: float = max_r * max_r

	for s: int in range(1, steps):
		var frac: float = float(s) / float(steps)
		var pt: Vector2 = a + ab * frac
		if pt.length_squared() > max_r_sq:
			return false
		if _is_blocked(_world_to_grid_coord(pt.x), _world_to_grid_coord(pt.y)):
			return false
		if avoid_water and TribalTerrain.is_water(pt.x, pt.y):
			return false

	for obs: Dictionary in _obstacles:
		var c_var: Variant = obs.get("pos", Vector2.ZERO)
		if not (c_var is Vector2):
			continue
		var c: Vector2 = c_var as Vector2
		var r_var: Variant = obs.get("radius", 0.0)
		if not (r_var is float or r_var is int):
			continue
		var obs_r: float = float(r_var)
		if not _is_finite_v2(c) or not is_finite(obs_r):
			continue
		var pad: float = maxf(0.0, obs_r) + _OBSTACLE_PAD
		var t: float = clampf((c - a).dot(ab) / ab_len_sq, 0.0, 1.0)
		var closest: Vector2 = a + ab * t
		if closest.distance_squared_to(c) < pad * pad:
			return false
	return true


func _smooth_path(points: Array[Vector3]) -> PackedVector3Array:
	var smoothed: PackedVector3Array = PackedVector3Array()
	var count: int = points.size()
	if count <= 2:
		for p: Vector3 in points:
			smoothed.append(p)
		return smoothed
	var anchor: int = 0
	smoothed.append(points[0])
	while anchor < count - 1:
		var farthest: int = anchor + 1
		var a2: Vector2 = Vector2(points[anchor].x, points[anchor].z)
		var anchor_dry: bool = not TribalTerrain.is_water(a2.x, a2.y)
		for j: int in range(count - 1, anchor + 1, -1):
			var b2: Vector2 = Vector2(points[j].x, points[j].z)
			var target_dry: bool = not TribalTerrain.is_water(b2.x, b2.y)
			var avoid_water: bool = anchor_dry or target_dry
			if _has_line_of_sight(a2, b2, avoid_water):
				farthest = j
				break
		smoothed.append(points[farthest])
		anchor = farthest
	return smoothed


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var result: PackedVector3Array = PackedVector3Array()
	if not _is_finite_v3(to):
		return result

	var to2: Vector2 = Vector2(to.x, to.z)
	var clamped_to: Vector2 = _clamp_to_island(to2, 2.0)

	if not _is_finite_v3(from):
		var safe_only: Vector2 = _push_out_of_obstacles(clamped_to, clamped_to, clamped_to)
		result.append(_safe_surface_point(safe_only))
		return result

	var from2: Vector2 = Vector2(from.x, from.z)
	var start: Vector2i = _nearest_walkable(_world_to_grid(from))
	var goal: Vector2i = _nearest_walkable(_world_to_grid(Vector3(clamped_to.x, 0.0, clamped_to.y)))
	var goal_wp: Vector2 = _grid_to_world(goal.x, goal.y)

	if start == goal:
		var safe_direct: Vector2 = _push_out_of_obstacles(clamped_to, from2, goal_wp)
		result.append(_safe_surface_point(safe_direct))
		return result

	var total_cells: int = GRID_N * GRID_N
	var g_score: PackedFloat32Array = PackedFloat32Array()
	g_score.resize(total_cells)
	g_score.fill(1e9)

	var came_from: PackedInt32Array = PackedInt32Array()
	came_from.resize(total_cells)
	came_from.fill(-1)

	var closed: PackedByteArray = PackedByteArray()
	closed.resize(total_cells)
	closed.fill(0)

	var start_idx: int = start.y * GRID_N + start.x
	var goal_idx: int = goal.y * GRID_N + goal.x
	g_score[start_idx] = 0.0

	var open_cells: Array[int] = [start_idx]
	var open_f: Array[float] = [_heuristic(start, goal)]

	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	]

	var iterations: int = 0
	var max_iter: int = 850
	var best_idx: int = start_idx
	var best_h: float = _heuristic(start, goal)

	while not open_cells.is_empty() and iterations < max_iter:
		iterations += 1
		# Pop lowest finite f-score
		var low_i: int = 0
		var low_f: float = open_f[0]
		for i: int in range(1, open_f.size()):
			var f_i: float = open_f[i]
			if is_finite(f_i) and (not is_finite(low_f) or f_i < low_f):
				low_f = f_i
				low_i = i
		var cur_idx: int = open_cells[low_i]
		open_cells.remove_at(low_i)
		open_f.remove_at(low_i)

		if closed[cur_idx] != 0:
			continue
		closed[cur_idx] = 1

		var cx: int = cur_idx % GRID_N
		var cz: int = cur_idx / GRID_N
		var cur_g: float = g_score[cur_idx]
		var cur_h: float = _heuristic(Vector2i(cx, cz), goal)
		if cur_h < best_h - 1e-4 or (absf(cur_h - best_h) <= 1e-4 and cur_g < g_score[best_idx]):
			best_h = cur_h
			best_idx = cur_idx

		if cur_idx == goal_idx:
			best_idx = goal_idx
			break

		for d: Vector2i in dirs:
			var nx: int = cx + d.x
			var nz: int = cz + d.y
			if _is_blocked(nx, nz):
				continue
			# Prevent diagonal corner cutting
			if d.x != 0 and d.y != 0:
				if _is_blocked(cx + d.x, cz) or _is_blocked(cx, cz + d.y):
					continue
			var n_idx: int = nz * GRID_N + nx
			if closed[n_idx] != 0:
				continue
			var step_cost: float = _DIAG_COST if (d.x != 0 and d.y != 0) else 1.0
			# Prefer dry banks and shallow crossings over wading through deep riverbed
			var wp_n: Vector2 = _grid_to_world(nx, nz)
			var h_n: float = TribalTerrain.get_height(wp_n.x, wp_n.y)
			if not is_finite(h_n):
				continue
			if h_n < -0.15:
				step_cost += 1.25
			elif h_n < 0.08:
				step_cost += 0.75
			elif h_n < 0.22:
				step_cost += 0.12
			var tent_g: float = cur_g + step_cost
			if tent_g < g_score[n_idx]:
				g_score[n_idx] = tent_g
				came_from[n_idx] = cur_idx
				var f_val: float = tent_g + _heuristic(Vector2i(nx, nz), goal)
				if is_finite(f_val):
					open_cells.append(n_idx)
					open_f.append(f_val)

	# Reconstruct path
	var raw_pts: Array[Vector3] = []
	var trace: int = best_idx
	var guard: int = 0
	while trace != -1 and trace != start_idx and guard < total_cells:
		guard += 1
		var tx: int = trace % GRID_N
		var tz: int = trace / GRID_N
		var wp: Vector2 = _grid_to_world(tx, tz)
		raw_pts.append(_safe_surface_point(wp))
		trace = came_from[trace]
	raw_pts.reverse()

	var approach_from: Vector2 = from2
	if not raw_pts.is_empty():
		var last_raw: Vector3 = raw_pts[raw_pts.size() - 1]
		approach_from = Vector2(last_raw.x, last_raw.z)
	var safe_to: Vector2 = _push_out_of_obstacles(clamped_to, approach_from, goal_wp)
	var final_pt: Vector3 = _safe_surface_point(safe_to)

	if raw_pts.is_empty() or raw_pts[raw_pts.size() - 1].distance_squared_to(final_pt) > 0.64:
		raw_pts.append(final_pt)

	result = _smooth_path(raw_pts)
	if result.is_empty():
		result.append(final_pt)
	return result


func steer_around_obstacles(pos: Vector3, desired_dir: Vector3, unit_radius: float = 0.65) -> Vector3:
	if not _is_finite_v3(desired_dir):
		return Vector3.ZERO
	var dir2: Vector2 = Vector2(desired_dir.x, desired_dir.z)
	var dir_len_sq: float = dir2.length_squared()
	if dir_len_sq < _DIR_EPS_SQ:
		return Vector3.ZERO
	dir2 = dir2 / sqrt(dir_len_sq)

	if not _is_finite_v3(pos):
		return Vector3(dir2.x, 0.0, dir2.y)

	var safe_unit_r: float = maxf(0.0, unit_radius) if is_finite(unit_radius) else 0.65
	var p2: Vector2 = Vector2(pos.x, pos.z)
	var steer: Vector2 = dir2

	for obs: Dictionary in _obstacles:
		var c_var: Variant = obs.get("pos", Vector2.ZERO)
		if not (c_var is Vector2):
			continue
		var c: Vector2 = c_var as Vector2
		var r_var: Variant = obs.get("radius", 0.0)
		if not (r_var is float or r_var is int):
			continue
		var obs_r: float = float(r_var)
		if not _is_finite_v2(c) or not is_finite(obs_r):
			continue
		var r: float = maxf(0.0, obs_r) + safe_unit_r + _OBSTACLE_PAD
		if r <= 0.0:
			continue
		var diff: Vector2 = p2 - c
		var dist_sq: float = diff.length_squared()
		if dist_sq >= r * r:
			continue
		var away: Vector2
		var t: float
		if dist_sq < _DIR_EPS_SQ:
			# Exact overlap: push deterministically opposite travel direction
			away = -dir2
			t = 1.0
		else:
			var dist: float = sqrt(dist_sq)
			away = diff / dist
			t = clampf((r - dist) / r, 0.0, 1.0)
		var smooth_t: float = t * t * (3.0 - 2.0 * t)
		var push_strength: float = lerpf(t, smooth_t, 0.35) * 2.2
		# Tangential slide with small deadzone tie-breaker to prevent head-on flip-flop
		var tangent: Vector2 = Vector2(-away.y, away.x)
		if tangent.dot(dir2) < -_TANGENT_FLIP_EPS:
			tangent = -tangent
		steer += (away * 1.15 + tangent * 0.85) * push_strength

	# Smooth shoreline boundary ramp (starts at ISLAND_RADIUS - 2.5)
	var shore_start: float = TribalTerrain.ISLAND_RADIUS - 2.5
	var p_len_sq: float = p2.length_squared()
	if p_len_sq > shore_start * shore_start and p_len_sq > _DIR_EPS_SQ:
		var p_len: float = sqrt(p_len_sq)
		var shore_t: float = clampf((p_len - shore_start) / 2.5, 0.0, 1.0)
		var shore_smooth: float = shore_t * shore_t * (3.0 - 2.0 * shore_t)
		var inward: Vector2 = -p2 / p_len
		var shore_tan: Vector2 = Vector2(-inward.y, inward.x)
		if shore_tan.dot(dir2) < -_TANGENT_FLIP_EPS:
			shore_tan = -shore_tan
		steer += (inward * 1.25 + shore_tan * 0.55) * (shore_smooth * 2.0)

	var steer_len_sq: float = steer.length_squared()
	if not _is_finite_v2(steer) or steer_len_sq < _DIR_EPS_SQ:
		return Vector3(dir2.x, 0.0, dir2.y)
	var s_norm: Vector2 = steer / sqrt(steer_len_sq)
	if not _is_finite_v2(s_norm):
		return Vector3(dir2.x, 0.0, dir2.y)
	return Vector3(s_norm.x, 0.0, s_norm.y)


func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var dx: float = float(absi(a.x - b.x))
	var dz: float = float(absi(a.y - b.y))
	var d_min: float = minf(dx, dz)
	var d_max: float = maxf(dx, dz)
	return d_max + (_DIAG_COST - 1.0) * d_min
