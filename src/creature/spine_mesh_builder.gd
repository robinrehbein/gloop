class_name SpineMeshBuilder
extends RefCounted

const _DEFAULT_NODE_POS: Vector3 = Vector3(0.0, 0.8, 0.0)
const _DEFAULT_DIR: Vector3 = Vector3(0.0, 0.0, -1.0)
const _OBLATE_Y: float = 0.88
const _INV_OBLATE_Y: float = 1.0 / 0.88
const _CAP_AXIAL_SCALE: float = 0.85
const _MIN_CAP_RADIUS: float = 0.015
const _EPS_LEN_SQ: float = 0.000001
const _EPS_NORMAL_SQ: float = 0.00000001


static func build_spine_mesh(spine_nodes: Array, steps_per_seg: int = 8, radial_segs: int = 16) -> ArrayMesh:
	var steps: int = maxi(1, steps_per_seg)
	var rad_segs: int = maxi(3, radial_segs)

	var node_data: Dictionary = _normalized_node_arrays(spine_nodes, 0.08, 0.4, true)
	var node_pos: PackedVector3Array = node_data["pos"] as PackedVector3Array
	var node_rad: PackedFloat32Array = node_data["rad"] as PackedFloat32Array

	# Sample smooth Catmull-Rom points along spine using packed buffers
	var n_count: int = node_pos.size()
	var seg_count: int = n_count - 1
	var sample_count: int = seg_count * steps + 1
	var sample_pos: PackedVector3Array = PackedVector3Array()
	sample_pos.resize(sample_count)
	var sample_rad: PackedFloat32Array = PackedFloat32Array()
	sample_rad.resize(sample_count)

	var write_idx: int = 0
	for i: int in range(seg_count):
		var i0: int = maxi(0, i - 1)
		var i2: int = i + 1
		var i3: int = mini(n_count - 1, i + 2)
		var p0: Vector3 = node_pos[i0]
		var p1: Vector3 = node_pos[i]
		var p2: Vector3 = node_pos[i2]
		var p3: Vector3 = node_pos[i3]

		var r0: float = node_rad[i0]
		var r1: float = node_rad[i]
		var r2: float = node_rad[i2]
		var r3: float = node_rad[i3]

		var step_start: int = 0 if i == 0 else 1
		for s: int in range(step_start, steps + 1):
			var t: float = float(s) / float(steps)
			sample_pos[write_idx] = _catmull_rom_v3(p0, p1, p2, p3, t)
			sample_rad[write_idx] = _safe_radius(_catmull_rom_f(r0, r1, r2, r3, t), 0.06, r1)
			write_idx += 1

	# Prepend rounded front cap rings and append rounded back cap rings
	var front_pos: Vector3 = sample_pos[0]
	var front_rad: float = sample_rad[0]
	var front_dir: Vector3 = _find_end_direction(sample_pos, true, _DEFAULT_DIR)

	var back_pos: Vector3 = sample_pos[sample_count - 1]
	var back_rad: float = sample_rad[sample_count - 1]
	var back_dir: Vector3 = _find_end_direction(sample_pos, false, _DEFAULT_DIR)

	var num_rings: int = sample_count + 6
	var ring_pos: PackedVector3Array = PackedVector3Array()
	ring_pos.resize(num_rings)
	var ring_rad: PackedFloat32Array = PackedFloat32Array()
	ring_rad.resize(num_rings)

	var ring_idx: int = 0
	# Front hemisphere (3 rings tapering to pole)
	for c: int in range(3, 0, -1):
		var ang: float = float(c) / 3.0 * (PI * 0.48)
		ring_pos[ring_idx] = front_pos - front_dir * (sin(ang) * front_rad * _CAP_AXIAL_SCALE)
		ring_rad[ring_idx] = maxf(_MIN_CAP_RADIUS, cos(ang) * front_rad)
		ring_idx += 1
	for k: int in range(sample_count):
		ring_pos[ring_idx] = sample_pos[k]
		ring_rad[ring_idx] = sample_rad[k]
		ring_idx += 1
	# Back hemisphere (3 rings tapering to pole)
	for c: int in range(1, 4):
		var ang: float = float(c) / 3.0 * (PI * 0.48)
		ring_pos[ring_idx] = back_pos + back_dir * (sin(ang) * back_rad * _CAP_AXIAL_SCALE)
		ring_rad[ring_idx] = maxf(_MIN_CAP_RADIUS, cos(ang) * back_rad)
		ring_idx += 1

	# Precompute unit circle table once; lock seam endpoints bit-for-bit
	var stride: int = rad_segs + 1
	var cos_table: PackedFloat32Array = PackedFloat32Array()
	cos_table.resize(stride)
	var sin_table: PackedFloat32Array = PackedFloat32Array()
	sin_table.resize(stride)
	var u_table: PackedFloat32Array = PackedFloat32Array()
	u_table.resize(stride)
	var inv_rad_segs: float = 1.0 / float(rad_segs)
	for ai: int in range(rad_segs):
		var u: float = float(ai) * inv_rad_segs
		var theta: float = u * TAU
		cos_table[ai] = cos(theta)
		sin_table[ai] = sin(theta)
		u_table[ai] = u
	cos_table[rad_segs] = 1.0
	sin_table[rad_segs] = 0.0
	u_table[rad_segs] = 1.0

	var ring_verts: PackedVector3Array = PackedVector3Array()
	ring_verts.resize(num_rings * stride)

	var prev_tang: Vector3 = front_dir
	var prev_right: Vector3 = Vector3.RIGHT

	for ri: int in range(num_rings):
		var center: Vector3 = ring_pos[ri]
		var rad: float = ring_rad[ri]
		var tang: Vector3
		if ri == 0:
			tang = _find_end_direction(ring_pos, true, front_dir)
		elif ri == num_rings - 1:
			tang = _find_end_direction(ring_pos, false, back_dir)
		else:
			var chord: Vector3 = ring_pos[ri + 1] - ring_pos[ri - 1]
			if _is_finite_v3(chord) and chord.length_squared() > _EPS_NORMAL_SQ:
				tang = chord.normalized()
			else:
				var fwd: Vector3 = ring_pos[ri + 1] - center
				var bwd: Vector3 = center - ring_pos[ri - 1]
				if _is_finite_v3(fwd) and fwd.length_squared() > _EPS_NORMAL_SQ:
					tang = fwd.normalized()
				elif _is_finite_v3(bwd) and bwd.length_squared() > _EPS_NORMAL_SQ:
					tang = bwd.normalized()
				else:
					tang = prev_tang

		# Parallel-transport frame avoids sudden 90-degree flips on steep/vertical spines
		var right: Vector3
		if ri == 0:
			var up_ref: Vector3 = Vector3.UP if absf(tang.dot(Vector3.UP)) < 0.92 else Vector3.FORWARD
			var r0_raw: Vector3 = tang.cross(up_ref)
			if not _is_finite_v3(r0_raw) or r0_raw.length_squared() < _EPS_LEN_SQ:
				r0_raw = tang.cross(Vector3.RIGHT)
			right = r0_raw.normalized() if (_is_finite_v3(r0_raw) and r0_raw.length_squared() >= _EPS_LEN_SQ) else Vector3.RIGHT
		else:
			var candidate_right: Vector3 = prev_right
			var rot_dot: float = clampf(prev_tang.dot(tang), -1.0, 1.0)
			if rot_dot < 0.999999 and rot_dot > -0.9999:
				var axis: Vector3 = prev_tang.cross(tang)
				var axis_len_sq: float = axis.length_squared()
				if _is_finite_v3(axis) and axis_len_sq > _EPS_NORMAL_SQ:
					var rot_axis: Vector3 = axis / sqrt(axis_len_sq)
					candidate_right = candidate_right.rotated(rot_axis, acos(rot_dot))
			var right_proj: Vector3 = candidate_right - tang * candidate_right.dot(tang)
			if not _is_finite_v3(right_proj) or right_proj.length_squared() < _EPS_LEN_SQ:
				var up_ref_fb: Vector3 = Vector3.UP if absf(tang.dot(Vector3.UP)) < 0.92 else Vector3.FORWARD
				right_proj = tang.cross(up_ref_fb)
			if not _is_finite_v3(right_proj) or right_proj.length_squared() < _EPS_LEN_SQ:
				right_proj = Vector3.RIGHT
			right = right_proj.normalized()

		var up_raw: Vector3 = right.cross(tang)
		var up: Vector3 = up_raw.normalized() if (_is_finite_v3(up_raw) and up_raw.length_squared() >= _EPS_LEN_SQ) else Vector3.UP
		prev_tang = tang
		prev_right = right

		var row_offset: int = ri * stride
		for ai: int in range(stride):
			var offset: Vector3 = (right * cos_table[ai] + up * sin_table[ai]) * rad
			# Slight organic flattening on underside for grounded silhouette
			if offset.y < 0.0:
				offset.y *= _OBLATE_Y
			ring_verts[row_offset + ai] = center + offset

	# Compute smooth analytic grid normals with wrap-around UV seam continuity
	# and virtual pole tangents for smooth hemisphere cap rims
	var front_pole: Vector3 = front_pos - front_dir * (front_rad * _CAP_AXIAL_SCALE)
	var back_pole: Vector3 = back_pos + back_dir * (back_rad * _CAP_AXIAL_SCALE)
	var ring_norms: PackedVector3Array = PackedVector3Array()
	ring_norms.resize(num_rings * stride)

	for ri: int in range(num_rings):
		var row_offset: int = ri * stride
		var center: Vector3 = ring_pos[ri]
		for ai: int in range(rad_segs):
			var ai_prev: int = (ai - 1) if ai > 0 else (rad_segs - 1)
			var ai_next: int = (ai + 1) if (ai + 1) < rad_segs else 0
			var t_u: Vector3 = ring_verts[row_offset + ai_next] - ring_verts[row_offset + ai_prev]
			var t_v: Vector3
			if ri == 0:
				t_v = ring_verts[row_offset + stride + ai] - front_pole
			elif ri == num_rings - 1:
				t_v = back_pole - ring_verts[row_offset - stride + ai]
			else:
				t_v = ring_verts[row_offset + stride + ai] - ring_verts[row_offset - stride + ai]

			var n: Vector3 = t_v.cross(t_u)
			if not _is_finite_v3(n) or n.length_squared() < _EPS_NORMAL_SQ:
				var radial_fb: Vector3 = ring_verts[row_offset + ai] - center
				if _is_finite_v3(radial_fb) and radial_fb.length_squared() > _EPS_NORMAL_SQ:
					n = _surface_normal_for_dir(radial_fb.normalized())
				elif ri == 0:
					n = -front_dir
				elif ri == num_rings - 1:
					n = back_dir
				else:
					n = Vector3.UP
			else:
				n = n.normalized()
			ring_norms[row_offset + ai] = n
		ring_norms[row_offset + rad_segs] = ring_norms[row_offset]

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var inv_rings_denom: float = 1.0 / float(num_rings - 1)
	for ri: int in range(num_rings - 1):
		var v0_frac: float = float(ri) * inv_rings_denom
		var v1_frac: float = float(ri + 1) * inv_rings_denom
		var row_a: int = ri * stride
		var row_b: int = row_a + stride
		for ai: int in range(rad_segs):
			var u0: float = u_table[ai]
			var u1: float = u_table[ai + 1]
			var ia0: int = row_a + ai
			var ia1: int = ia0 + 1
			var ib0: int = row_b + ai
			var ib1: int = ib0 + 1

			var a0: Vector3 = ring_verts[ia0]
			var a1: Vector3 = ring_verts[ia1]
			var b0: Vector3 = ring_verts[ib0]
			var b1: Vector3 = ring_verts[ib1]
			var na0: Vector3 = ring_norms[ia0]
			var na1: Vector3 = ring_norms[ia1]
			var nb0: Vector3 = ring_norms[ib0]
			var nb1: Vector3 = ring_norms[ib1]

			# Two front-facing triangles (matches PartMeshFactory.build_closed_spine_mesh layout)
			st.set_normal(na0)
			st.set_uv(Vector2(u0, v0_frac))
			st.add_vertex(a0)
			st.set_normal(na1)
			st.set_uv(Vector2(u1, v0_frac))
			st.add_vertex(a1)
			st.set_normal(nb1)
			st.set_uv(Vector2(u1, v1_frac))
			st.add_vertex(b1)

			st.set_normal(na0)
			st.set_uv(Vector2(u0, v0_frac))
			st.add_vertex(a0)
			st.set_normal(nb1)
			st.set_uv(Vector2(u1, v1_frac))
			st.add_vertex(b1)
			st.set_normal(nb0)
			st.set_uv(Vector2(u0, v1_frac))
			st.add_vertex(b0)

	return st.commit()


static func get_closest_surface_point(spine_nodes: Array, ray_origin: Vector3, ray_dir: Vector3) -> Dictionary:
	var best_dist: float = 9999.0
	var best_pos: Vector3 = Vector3(0.0, 0.9, 0.5)
	var best_normal: Vector3 = Vector3.FORWARD
	var best_spine_idx: int = 0
	var best_t: float = 0.0
	var best_global_t: float = 0.0
	var best_center: Vector3 = _DEFAULT_NODE_POS
	var best_radius: float = 0.42
	var hit: bool = false

	var node_data: Dictionary = _normalized_node_arrays(spine_nodes, 0.06, 0.45, false)
	var valid: bool = bool(node_data["valid"])
	if (not valid) or (not _is_finite_v3(ray_origin)) or (not _is_finite_v3(ray_dir)) or ray_dir.length_squared() < _EPS_LEN_SQ:
		return {
			"hit": false,
			"pos": best_pos,
			"point": best_pos,
			"normal": best_normal,
			"spine_index": 0,
			"t": 0.0,
			"global_t": 0.0,
			"spine_center": best_center,
			"radius": best_radius,
			"local_dir": best_normal,
		}

	var node_pos: PackedVector3Array = node_data["pos"] as PackedVector3Array
	var node_rad: PackedFloat32Array = node_data["rad"] as PackedFloat32Array

	# Sample smooth Catmull-Rom spheres (24 steps/segment) plus front/back hemisphere caps
	var dir_n: Vector3 = ray_dir.normalized()
	var n_count: int = node_pos.size()
	var seg_count: int = n_count - 1
	var steps_per_seg: int = 24
	var sample_count: int = seg_count * steps_per_seg + 1
	var sample_pos: PackedVector3Array = PackedVector3Array()
	sample_pos.resize(sample_count)
	var sample_rad: PackedFloat32Array = PackedFloat32Array()
	sample_rad.resize(sample_count)
	var write_idx: int = 0

	for i: int in range(seg_count):
		var i0: int = maxi(0, i - 1)
		var i2: int = i + 1
		var i3: int = mini(n_count - 1, i + 2)
		var p0: Vector3 = node_pos[i0]
		var p1: Vector3 = node_pos[i]
		var p2: Vector3 = node_pos[i2]
		var p3: Vector3 = node_pos[i3]

		var r0: float = node_rad[i0]
		var r1: float = node_rad[i]
		var r2: float = node_rad[i2]
		var r3: float = node_rad[i3]

		for s: int in range(steps_per_seg + 1):
			var t: float = float(s) / float(steps_per_seg)
			var c: Vector3 = _catmull_rom_v3(p0, p1, p2, p3, t)
			var r: float = _safe_radius(_catmull_rom_f(r0, r1, r2, r3, t), 0.06, r1)
			var gt: float = (float(i) + t) / float(seg_count)
			if i == 0 or s > 0:
				sample_pos[write_idx] = c
				sample_rad[write_idx] = r
				write_idx += 1

			var res: Dictionary = _ray_sample_intersect(ray_origin, dir_n, c, r)
			if bool(res["hit"]):
				var dist: float = float(res["dist"])
				if is_finite(dist) and dist < best_dist:
					best_dist = dist
					best_pos = res["pos"] as Vector3
					best_normal = res["normal"] as Vector3
					best_spine_idx = i
					best_t = t
					best_global_t = gt
					best_center = c
					best_radius = r
					hit = true

	# Analytic front/back hemisphere cap spheres matching build_spine_mesh
	if sample_count >= 2:
		var front_pos: Vector3 = sample_pos[0]
		var front_rad: float = sample_rad[0]
		var front_dir: Vector3 = _find_end_direction(sample_pos, true, _DEFAULT_DIR)

		var back_pos: Vector3 = sample_pos[sample_count - 1]
		var back_rad: float = sample_rad[sample_count - 1]
		var back_dir: Vector3 = _find_end_direction(sample_pos, false, _DEFAULT_DIR)

		for c_idx: int in range(1, 4):
			var ang: float = float(c_idx) / 3.0 * (PI * 0.48)
			var sin_ang: float = sin(ang)
			var cos_ang: float = cos(ang)
			var fc: Vector3 = front_pos - front_dir * (sin_ang * front_rad * _CAP_AXIAL_SCALE)
			var fr: float = maxf(_MIN_CAP_RADIUS, cos_ang * front_rad)
			var f_res: Dictionary = _ray_sample_intersect(ray_origin, dir_n, fc, fr)
			if bool(f_res["hit"]):
				var f_dist: float = float(f_res["dist"])
				if is_finite(f_dist) and f_dist < best_dist:
					best_dist = f_dist
					best_pos = f_res["pos"] as Vector3
					best_normal = f_res["normal"] as Vector3
					best_spine_idx = 0
					best_t = 0.0
					best_global_t = 0.0
					best_center = fc
					best_radius = fr
					hit = true

			var bc: Vector3 = back_pos + back_dir * (sin_ang * back_rad * _CAP_AXIAL_SCALE)
			var br: float = maxf(_MIN_CAP_RADIUS, cos_ang * back_rad)
			var b_res: Dictionary = _ray_sample_intersect(ray_origin, dir_n, bc, br)
			if bool(b_res["hit"]):
				var b_dist: float = float(b_res["dist"])
				if is_finite(b_dist) and b_dist < best_dist:
					best_dist = b_dist
					best_pos = b_res["pos"] as Vector3
					best_normal = b_res["normal"] as Vector3
					best_spine_idx = seg_count - 1
					best_t = 1.0
					best_global_t = 1.0
					best_center = bc
					best_radius = br
					hit = true

	var best_local_dir: Vector3 = best_pos - best_center
	if not _is_finite_v3(best_local_dir) or best_local_dir.length_squared() < _EPS_LEN_SQ:
		best_local_dir = best_normal if (_is_finite_v3(best_normal) and best_normal.length_squared() >= _EPS_LEN_SQ) else Vector3.FORWARD
	else:
		best_local_dir = best_local_dir.normalized()

	return {
		"hit": hit,
		"pos": best_pos,
		"point": best_pos,
		"normal": best_normal,
		"spine_index": best_spine_idx,
		"t": best_t,
		"global_t": best_global_t,
		"spine_center": best_center,
		"radius": best_radius,
		"local_dir": best_local_dir,
	}


static func project_point_to_surface(spine_nodes: Array, world_point: Vector3, mode: String = "creature", embed: float = 0.045) -> Dictionary:
	var node_data: Dictionary = _normalized_node_arrays(spine_nodes, 0.08, 0.4, true)
	var node_pos: PackedVector3Array = node_data["pos"] as PackedVector3Array
	var node_rad: PackedFloat32Array = node_data["rad"] as PackedFloat32Array
	var n_count: int = node_pos.size()
	var seg_count: int = n_count - 1
	var steps_per_seg: int = 24

	var safe_pt: Vector3 = world_point if _is_finite_v3(world_point) else node_pos[0]
	var safe_embed: float = embed if is_finite(embed) else 0.045

	var best_dist_sq: float = INF
	var best_center: Vector3 = node_pos[0]
	var best_radius: float = maxf(0.06, node_rad[0])
	var best_gt: float = 0.0

	for i: int in range(seg_count):
		var i0: int = maxi(0, i - 1)
		var i2: int = i + 1
		var i3: int = mini(n_count - 1, i + 2)
		var p0: Vector3 = node_pos[i0]
		var p1: Vector3 = node_pos[i]
		var p2: Vector3 = node_pos[i2]
		var p3: Vector3 = node_pos[i3]

		var r0: float = node_rad[i0]
		var r1: float = node_rad[i]
		var r2: float = node_rad[i2]
		var r3: float = node_rad[i3]

		for s: int in range(steps_per_seg + 1):
			var t: float = float(s) / float(steps_per_seg)
			var c: Vector3 = _catmull_rom_v3(p0, p1, p2, p3, t)
			if not _is_finite_v3(c):
				continue
			var d_sq: float = safe_pt.distance_squared_to(c)
			if is_finite(d_sq) and d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_center = c
				best_radius = _safe_radius(_catmull_rom_f(r0, r1, r2, r3, t), 0.06, r1)
				best_gt = (float(i) + t) / float(seg_count)

	var local_dir: Vector3 = safe_pt - best_center
	if not _is_finite_v3(local_dir) or local_dir.length_squared() < 0.0001:
		local_dir = Vector3.FORWARD
	else:
		local_dir = local_dir.normalized()

	if mode == "cell":
		var clamped_y: float = clampf(local_dir.y, -0.35, 0.35)
		var horiz: Vector2 = Vector2(local_dir.x, local_dir.z)
		if horiz.length_squared() < 0.0001:
			horiz = Vector2(1.0, 0.0)
		else:
			horiz = horiz.normalized()
		var horiz_scale: float = sqrt(maxf(0.0, 1.0 - clamped_y * clamped_y))
		local_dir = Vector3(horiz.x * horiz_scale, clamped_y, horiz.y * horiz_scale).normalized()

	var surf_offset: Vector3 = local_dir * best_radius
	if surf_offset.y < 0.0:
		surf_offset.y *= _OBLATE_Y
	var surface_pos: Vector3 = best_center + surf_offset
	var surface_dist: float = safe_pt.distance_to(surface_pos)
	if not is_finite(surface_dist):
		surface_dist = 0.0

	var eff_r: float = maxf(0.05, best_radius - safe_embed)
	var emb_offset: Vector3 = local_dir * eff_r
	if emb_offset.y < 0.0:
		emb_offset.y *= _OBLATE_Y
	var emb_pos: Vector3 = best_center + emb_offset
	var normal: Vector3 = _surface_normal_for_dir(local_dir)

	return {
		"pos": emb_pos,
		"normal": normal,
		"spine_t": best_gt,
		"local_dir": local_dir,
		"embed": safe_embed,
		"radius": best_radius,
		"spine_center": best_center,
		"surface_dist": surface_dist,
	}


static func evaluate_socket(spine_nodes: Array, spine_t: float, local_dir: Vector3, embed: float = 0.045) -> Dictionary:
	var node_data: Dictionary = _normalized_node_arrays(spine_nodes, 0.08, 0.4, true)
	var node_pos: PackedVector3Array = node_data["pos"] as PackedVector3Array
	var node_rad: PackedFloat32Array = node_data["rad"] as PackedFloat32Array
	var n_count: int = node_pos.size()
	var seg_count: int = n_count - 1
	var gt: float = clampf(spine_t, 0.0, 1.0) if is_finite(spine_t) else 0.0
	var safe_embed: float = embed if is_finite(embed) else 0.045
	var f_idx: float = gt * float(seg_count)
	var seg_idx: int = clampi(int(floor(f_idx)), 0, seg_count - 1)
	var local_t: float = clampf(f_idx - float(seg_idx), 0.0, 1.0)

	var i0: int = maxi(0, seg_idx - 1)
	var i2: int = seg_idx + 1
	var i3: int = mini(n_count - 1, seg_idx + 2)
	var p0: Vector3 = node_pos[i0]
	var p1: Vector3 = node_pos[seg_idx]
	var p2: Vector3 = node_pos[i2]
	var p3: Vector3 = node_pos[i3]

	var r0: float = node_rad[i0]
	var r1: float = node_rad[seg_idx]
	var r2: float = node_rad[i2]
	var r3: float = node_rad[i3]

	var center: Vector3 = _catmull_rom_v3(p0, p1, p2, p3, local_t)
	var rad: float = _safe_radius(_catmull_rom_f(r0, r1, r2, r3, local_t), 0.06, r1)

	var ld: Vector3 = local_dir
	if not _is_finite_v3(ld) or ld.length_squared() < 0.0001:
		ld = Vector3.FORWARD
	else:
		ld = ld.normalized()

	var eff_r: float = maxf(0.05, rad - safe_embed)
	var offset: Vector3 = ld * eff_r
	if offset.y < 0.0:
		offset.y *= _OBLATE_Y
	var pos: Vector3 = center + offset
	var normal: Vector3 = _surface_normal_for_dir(ld)

	return {
		"pos": pos,
		"normal": normal,
		"spine_center": center,
		"radius": rad,
	}


static func rebind_all_parts_to_spine(dna: Dictionary) -> void:
	var spine_raw: Variant = dna.get("spine_nodes", [])
	if not (spine_raw is Array):
		return
	var spine_nodes: Array = spine_raw as Array
	var parts_raw: Variant = dna.get("parts", [])
	if not (parts_raw is Array):
		return
	var parts: Array = parts_raw as Array
	var mode: String = str(dna.get("mode", "creature"))
	for p_item: Variant in parts:
		if not (p_item is Dictionary):
			continue
		var p: Dictionary = p_item as Dictionary
		var embed_val: float = _safe_float(p.get("embed", 0.045), 0.045)
		if p.has("spine_t") and p.has("local_dir"):
			var socket: Dictionary = evaluate_socket(
				spine_nodes,
				_safe_float(p["spine_t"], 0.0),
				_to_vec3(p["local_dir"], Vector3.FORWARD),
				embed_val
			)
			var pos: Vector3 = (socket["pos"] as Vector3) + _to_vec3(p.get("offset", null), Vector3.ZERO)
			p["pos"] = [pos.x, pos.y, pos.z]
		else:
			var proj: Dictionary = project_point_to_surface(
				spine_nodes,
				_to_vec3(p.get("pos", [0.0, 0.8, 0.0]), _DEFAULT_NODE_POS),
				mode,
				embed_val
			)
			var pos: Vector3 = proj["pos"] as Vector3
			var ld: Vector3 = proj["local_dir"] as Vector3
			p["spine_t"] = float(proj["spine_t"])
			p["local_dir"] = [ld.x, ld.y, ld.z]
			p["embed"] = float(proj["embed"])
			if mode in ["vehicle", "building", "spaceship"]:
				# Parts of a machine are mounted where the design puts them, a hull even around the
				# body. They follow it, but are not pulled onto its surface.
				var seat: Dictionary = evaluate_socket(spine_nodes, float(p["spine_t"]), ld, float(p["embed"]))
				var off: Vector3 = _to_vec3(p.get("pos", null), pos) - (seat["pos"] as Vector3)
				p["offset"] = [off.x, off.y, off.z]
			else:
				p["pos"] = [pos.x, pos.y, pos.z]


static func _normalized_node_arrays(spine_nodes: Array, min_radius: float, default_radius: float, use_fallback: bool) -> Dictionary:
	var positions: PackedVector3Array = PackedVector3Array()
	var radii: PackedFloat32Array = PackedFloat32Array()
	for item: Variant in spine_nodes:
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			positions.append(_to_vec3(d.get("pos", [0.0, 0.8, 0.0]), _DEFAULT_NODE_POS))
			radii.append(_safe_radius(_safe_float(d.get("radius", default_radius), default_radius), min_radius, default_radius))
	var valid: bool = positions.size() >= 2
	if (not valid) and use_fallback:
		positions = PackedVector3Array([
			Vector3(0.0, 0.8, 0.6),
			Vector3(0.0, 0.8, -0.6),
		])
		radii = PackedFloat32Array([0.42, 0.42])
		valid = true
	return {"pos": positions, "rad": radii, "valid": valid}


static func _find_end_direction(positions: PackedVector3Array, from_start: bool, fallback: Vector3) -> Vector3:
	var count: int = positions.size()
	if count < 2:
		return fallback
	if from_start:
		var anchor: Vector3 = positions[0]
		for i: int in range(1, count):
			var delta: Vector3 = positions[i] - anchor
			if _is_finite_v3(delta) and delta.length_squared() > _EPS_LEN_SQ:
				return delta.normalized()
	else:
		var anchor_end: Vector3 = positions[count - 1]
		for i: int in range(count - 2, -1, -1):
			var delta_end: Vector3 = anchor_end - positions[i]
			if _is_finite_v3(delta_end) and delta_end.length_squared() > _EPS_LEN_SQ:
				return delta_end.normalized()
	return fallback


static func _ray_sample_intersect(ray_origin: Vector3, dir_n: Vector3, center: Vector3, radius: float) -> Dictionary:
	var best_dist: float = INF
	var best_pos: Vector3 = Vector3.ZERO
	var best_normal: Vector3 = Vector3.UP
	var hit: bool = false

	if (not _is_finite_v3(center)) or (not is_finite(radius)) or radius <= 0.0:
		return {"hit": false, "dist": best_dist, "pos": best_pos, "normal": best_normal}

	var oc: Vector3 = ray_origin - center
	# Upper hemisphere (standard sphere, valid where pos.y >= center.y)
	var b: float = oc.dot(dir_n)
	var c_term: float = oc.dot(oc) - radius * radius
	var disc: float = b * b - c_term
	if is_finite(disc) and disc >= 0.0:
		var dist: float = -b - sqrt(disc)
		if is_finite(dist) and dist > 0.05:
			var p_hit: Vector3 = ray_origin + dir_n * dist
			if p_hit.y >= center.y:
				best_dist = dist
				best_pos = p_hit
				var n_up: Vector3 = p_hit - center
				best_normal = n_up.normalized() if (_is_finite_v3(n_up) and n_up.length_squared() > _EPS_LEN_SQ) else Vector3.UP
				hit = true

	# Lower hemisphere (oblate sphere scaled by 0.88 on Y, valid where pos.y < center.y)
	var oc_s: Vector3 = Vector3(oc.x, oc.y * _INV_OBLATE_Y, oc.z)
	var dir_s: Vector3 = Vector3(dir_n.x, dir_n.y * _INV_OBLATE_Y, dir_n.z)
	var a_s: float = dir_s.dot(dir_s)
	if is_finite(a_s) and a_s > _EPS_LEN_SQ:
		var b_s: float = oc_s.dot(dir_s)
		var c_s: float = oc_s.dot(oc_s) - radius * radius
		var disc_s: float = b_s * b_s - a_s * c_s
		if is_finite(disc_s) and disc_s >= 0.0:
			var dist_s: float = (-b_s - sqrt(disc_s)) / a_s
			if is_finite(dist_s) and dist_s > 0.05 and dist_s < best_dist:
				var p_low: Vector3 = ray_origin + dir_n * dist_s
				if p_low.y < center.y:
					best_dist = dist_s
					best_pos = p_low
					var off: Vector3 = p_low - center
					var n_low: Vector3 = Vector3(off.x, off.y * _INV_OBLATE_Y * _INV_OBLATE_Y, off.z)
					best_normal = n_low.normalized() if (_is_finite_v3(n_low) and n_low.length_squared() > _EPS_LEN_SQ) else Vector3.DOWN
					hit = true

	return {"hit": hit, "dist": best_dist, "pos": best_pos, "normal": best_normal}


static func _surface_normal_for_dir(local_dir_n: Vector3) -> Vector3:
	if not _is_finite_v3(local_dir_n) or local_dir_n.length_squared() < _EPS_LEN_SQ:
		return Vector3.FORWARD
	if local_dir_n.y < 0.0:
		var adj: Vector3 = Vector3(local_dir_n.x, local_dir_n.y * _INV_OBLATE_Y, local_dir_n.z)
		if _is_finite_v3(adj) and adj.length_squared() > _EPS_LEN_SQ:
			return adj.normalized()
	return local_dir_n.normalized()


static func _catmull_rom_v3(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2: float = t * t
	var t3: float = t2 * t
	var res: Vector3 = (
		p1 * 2.0 +
		(p2 - p0) * t +
		(p0 * 2.0 - p1 * 5.0 + p2 * 4.0 - p3) * t2 +
		(-p0 + p1 * 3.0 - p2 * 3.0 + p3) * t3
	) * 0.5
	if not _is_finite_v3(res):
		return p1.lerp(p2, clampf(t, 0.0, 1.0))
	return res


static func _catmull_rom_f(v0: float, v1: float, v2: float, v3: float, t: float) -> float:
	var t2: float = t * t
	var t3: float = t2 * t
	var res: float = 0.5 * (
		(2.0 * v1) +
		(-v0 + v2) * t +
		(2.0 * v0 - 5.0 * v1 + 4.0 * v2 - v3) * t2 +
		(-v0 + 3.0 * v1 - 3.0 * v2 + v3) * t3
	)
	if not is_finite(res):
		return lerpf(v1, v2, clampf(t, 0.0, 1.0))
	return res


static func _is_finite_v3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


static func _safe_radius(val: float, min_radius: float, fallback: float) -> float:
	if not is_finite(val):
		return maxf(min_radius, fallback)
	return maxf(min_radius, val)


static func _safe_float(v: Variant, fallback: float) -> float:
	var out: float = fallback
	if v is float:
		out = v as float
	elif v is int:
		out = float(v as int)
	elif v is bool:
		out = 1.0 if (v as bool) else 0.0
	elif v is String:
		var s: String = v as String
		if s.is_valid_float():
			out = s.to_float()
	if not is_finite(out):
		return fallback
	return out


static func _to_vec3(v: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	var out: Vector3 = fallback
	if v is Vector3:
		out = v as Vector3
	elif v is Array:
		var arr: Array = v as Array
		if arr.size() >= 3:
			out = Vector3(
				_safe_float(arr[0], fallback.x),
				_safe_float(arr[1], fallback.y),
				_safe_float(arr[2], fallback.z)
			)
	if not _is_finite_v3(out):
		return fallback
	return out
