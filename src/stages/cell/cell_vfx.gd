class_name CellVFX
extends Node3D

const MIN_LIFE: float = 0.001
const MIN_RADIUS: float = 0.001
const MIN_SCALE: float = 0.001

var _bursts: Array[Dictionary] = []
var _poison_clouds: Array[Dictionary] = []
var _arcs: Array[Dictionary] = []
var _rings: Array[Dictionary] = []


static func _safe_float(v: float, fallback: float = 0.0) -> float:
	return v if is_finite(v) else fallback


static func _safe_pos(v: float, fallback: float, min_v: float = MIN_RADIUS) -> float:
	if not is_finite(v) or v < min_v:
		return maxf(min_v, fallback) if is_finite(fallback) else min_v
	return v


static func _safe_dict_float(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	if v is float or v is int:
		var f: float = float(v)
		if is_finite(f):
			return f
	return fallback


static func _safe_vec3(v: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if v is Vector3:
		var vec: Vector3 = v as Vector3
		if vec.is_finite():
			return vec
	return fallback


static func _safe_scale_vec(v: Variant, fallback: Vector3 = Vector3.ONE) -> Vector3:
	var sv: Vector3 = _safe_vec3(v, fallback)
	return Vector3(
		maxf(MIN_SCALE, sv.x),
		maxf(MIN_SCALE, sv.y),
		maxf(MIN_SCALE, sv.z)
	)


static func _safe_color(c: Color, fallback: Color = Color.WHITE) -> Color:
	return Color(
		maxf(0.0, c.r) if is_finite(c.r) else fallback.r,
		maxf(0.0, c.g) if is_finite(c.g) else fallback.g,
		maxf(0.0, c.b) if is_finite(c.b) else fallback.b,
		clampf(c.a, 0.0, 1.0) if is_finite(c.a) else fallback.a
	)


static func _free_node_safe(n: Node3D) -> void:
	if n != null and is_instance_valid(n) and not n.is_queued_for_deletion():
		n.queue_free()


func _make_glow_mat(col: Color, emission_strength: float = 1.1, additive: bool = false) -> StandardMaterial3D:
	var safe_col: Color = _safe_color(col, Color.WHITE)
	var safe_emission: float = maxf(0.0, _safe_float(emission_strength, 1.1))
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = safe_col
	mat.roughness = 0.12
	mat.emission_enabled = not additive
	mat.emission = Color(safe_col.r, safe_col.g, safe_col.b)
	mat.emission_energy_multiplier = safe_emission
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	else:
		mat.rim_enabled = true
		mat.rim = 0.55
		mat.rim_tint = 0.4
	return mat


func spawn_sparkle_burst(pos: Vector3, col: Color, count: int = 8, speed: float = 3.2, life: float = 0.55) -> void:
	if is_queued_for_deletion() or not pos.is_finite() or not is_finite(life) or life <= 0.0 or count <= 0:
		return
	var safe_col: Color = _safe_color(col, Color.WHITE)
	var safe_speed: float = maxf(0.0, _safe_float(speed, 3.2))
	var safe_life: float = maxf(MIN_LIFE, life)
	for i: int in range(count):
		var ang: float = (float(i) / float(maxi(1, count))) * TAU + randf_range(-0.25, 0.25)
		var mi: MeshInstance3D = MeshInstance3D.new()
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = randf_range(0.08, 0.16)
		sm.height = sm.radius * 2.0
		mi.mesh = sm
		var mat: StandardMaterial3D = _make_glow_mat(Color(safe_col.r, safe_col.g, safe_col.b, 0.82), 1.35, true)
		mi.material_override = mat
		mi.position = pos + Vector3(0.0, randf_range(-0.1, 0.15), 0.0)
		add_child(mi)
		var vel: Vector3 = Vector3(cos(ang), randf_range(0.15, 0.65), sin(ang)) * randf_range(safe_speed * 0.6, safe_speed * 1.25)
		_bursts.append({"node": mi, "mat": mat, "base_alpha": 0.82, "vel": _safe_vec3(vel), "t": 0.0, "life": safe_life, "base_scale": 1.0})


func spawn_bubble_trail(pos: Vector3, count: int = 3) -> void:
	if is_queued_for_deletion() or not pos.is_finite() or count <= 0:
		return
	for i: int in range(count):
		var mi: MeshInstance3D = MeshInstance3D.new()
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = randf_range(0.06, 0.13)
		sm.height = sm.radius * 2.0
		mi.mesh = sm
		var mat: StandardMaterial3D = _make_glow_mat(Color(0.68, 0.96, 1.0, 0.42), 0.75, false)
		mi.material_override = mat
		mi.position = pos + Vector3(randf_range(-0.25, 0.25), randf_range(-0.1, 0.1), randf_range(-0.25, 0.25))
		add_child(mi)
		var vel: Vector3 = Vector3(randf_range(-0.6, 0.6), randf_range(0.2, 0.5), randf_range(-0.6, 0.6))
		_bursts.append({"node": mi, "mat": mat, "base_alpha": 0.42, "vel": vel, "t": 0.0, "life": 0.75, "base_scale": 1.0})


func spawn_rising_bubble(pos: Vector3, col: Color = Color(0.62, 0.96, 1.0, 0.48), radius: float = 0.14, rise_speed: float = 2.6, life: float = 2.2) -> void:
	if is_queued_for_deletion() or not pos.is_finite() or not is_finite(life) or life <= 0.0:
		return
	var safe_col: Color = _safe_color(col, Color(0.62, 0.96, 1.0, 0.48))
	var safe_radius: float = _safe_pos(radius, 0.14, MIN_RADIUS)
	var safe_rise: float = _safe_float(rise_speed, 2.6)
	var safe_life: float = maxf(MIN_LIFE, life)
	var mi: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = safe_radius
	sm.height = safe_radius * 2.0
	sm.radial_segments = 8
	sm.rings = 5
	mi.mesh = sm
	var base_a: float = clampf(safe_col.a, 0.18, 0.85)
	var mat: StandardMaterial3D = _make_glow_mat(Color(safe_col.r, safe_col.g, safe_col.b, base_a), 0.95, false)
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	var vel: Vector3 = Vector3(randf_range(-0.22, 0.22), safe_rise * randf_range(0.85, 1.2), randf_range(-0.22, 0.22))
	_bursts.append({
		"node": mi,
		"mat": mat,
		"base_alpha": base_a,
		"vel": _safe_vec3(vel),
		"t": 0.0,
		"life": safe_life,
		"base_scale_vec": Vector3.ONE * 0.72,
		"kind": "rise_bubble",
		"wobble_phase": randf_range(0.0, TAU),
		"wobble_amp": randf_range(0.32, 0.68),
	})


func spawn_panic_bubbles(pos: Vector3, flee_dir: Vector3, count: int = 4) -> void:
	if is_queued_for_deletion() or not pos.is_finite() or count <= 0:
		return
	var back_dir: Vector3 = -flee_dir if flee_dir.is_finite() else Vector3.BACK
	back_dir.y = 0.0
	if not back_dir.is_finite() or back_dir.length_squared() < 0.01:
		back_dir = Vector3.BACK
	back_dir = back_dir.normalized()
	for i: int in range(count):
		var mi: MeshInstance3D = MeshInstance3D.new()
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = randf_range(0.06, 0.12)
		sm.height = sm.radius * 2.0
		sm.radial_segments = 8
		sm.rings = 5
		mi.mesh = sm
		var mat: StandardMaterial3D = _make_glow_mat(Color(0.76, 0.98, 1.0, 0.56), 1.05, false)
		mi.material_override = mat
		var spread: Vector3 = Vector3(randf_range(-0.28, 0.28), randf_range(-0.08, 0.16), randf_range(-0.28, 0.28))
		mi.position = pos + back_dir * 0.4 + spread
		add_child(mi)
		var vel: Vector3 = back_dir * randf_range(1.2, 2.8) + Vector3(randf_range(-0.8, 0.8), randf_range(0.35, 0.95), randf_range(-0.8, 0.8))
		_bursts.append({
			"node": mi,
			"mat": mat,
			"base_alpha": 0.56,
			"vel": vel,
			"t": 0.0,
			"life": randf_range(0.45, 0.72),
			"base_scale_vec": Vector3.ONE,
			"kind": "rise_bubble",
			"wobble_phase": randf_range(0.0, TAU),
			"wobble_amp": 0.25,
		})


func spawn_starburst_eat(pos: Vector3, col: Color, count: int = 10) -> void:
	if is_queued_for_deletion() or not pos.is_finite():
		return
	var safe_col: Color = _safe_color(col, Color.WHITE)
	var ray_count: int = maxi(0, count)
	# Bright expanding halo ring
	spawn_shockwave_ring(pos, Color(minf(1.0, safe_col.r + 0.18), minf(1.0, safe_col.g + 0.18), minf(1.0, safe_col.b + 0.18)), 0.25, 1.95, 0.36)

	# Central luminous flash pop
	var flash: MeshInstance3D = MeshInstance3D.new()
	var fsm: SphereMesh = SphereMesh.new()
	fsm.radius = 0.28
	fsm.height = 0.56
	fsm.radial_segments = 10
	fsm.rings = 6
	flash.mesh = fsm
	var fmat: StandardMaterial3D = _make_glow_mat(Color(1.0, 0.96, 0.82, 0.88), 1.52, true)
	flash.material_override = fmat
	flash.position = pos
	add_child(flash)
	_bursts.append({
		"node": flash,
		"mat": fmat,
		"base_alpha": 0.88,
		"vel": Vector3.ZERO,
		"t": 0.0,
		"life": 0.24,
		"base_scale_vec": Vector3.ONE * 1.45,
		"kind": "burst",
	})

	# Radial starburst needles/rays shooting outward
	for i: int in range(ray_count):
		var ang: float = (float(i) / float(maxi(1, ray_count))) * TAU + randf_range(-0.18, 0.18)
		var ray_dir: Vector3 = Vector3(cos(ang), randf_range(0.08, 0.36), sin(ang))
		if not ray_dir.is_finite() or ray_dir.length_squared() < 0.0001:
			ray_dir = Vector3.RIGHT
		ray_dir = ray_dir.normalized()
		var ray: MeshInstance3D = MeshInstance3D.new()
		var cm: CapsuleMesh = CapsuleMesh.new()
		cm.radius = randf_range(0.032, 0.052)
		cm.height = randf_range(0.32, 0.52)
		cm.radial_segments = 6
		ray.mesh = cm
		var ray_col: Color = safe_col if i % 2 == 0 else Color(1.0, 0.96, 0.62)
		var rmat: StandardMaterial3D = _make_glow_mat(Color(ray_col.r, ray_col.g, ray_col.b, 0.92), 1.38, true)
		ray.material_override = rmat
		ray.position = pos + ray_dir * 0.18
		add_child(ray)
		var up_v: Vector3 = Vector3.FORWARD if absf(ray_dir.y) > 0.92 else Vector3.UP
		ray.look_at_from_position(ray.position, ray.position + ray_dir, up_v)
		ray.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
		_bursts.append({
			"node": ray,
			"mat": rmat,
			"base_alpha": 0.92,
			"vel": ray_dir * randf_range(3.6, 6.2),
			"t": 0.0,
			"life": randf_range(0.34, 0.52),
			"base_scale_vec": Vector3(1.0, 1.35, 1.0),
			"kind": "burst",
		})


func spawn_electric_shock_burst(pos: Vector3, col: Color = Color(0.42, 0.96, 1.0), count: int = 12) -> void:
	if is_queued_for_deletion() or not pos.is_finite():
		return
	var safe_col: Color = _safe_color(col, Color(0.42, 0.96, 1.0))
	var spark_count: int = maxi(0, count)
	spawn_shockwave_ring(pos, safe_col, 0.35, 2.5, 0.38)

	# White-cyan plasma flash core
	var core: MeshInstance3D = MeshInstance3D.new()
	var csm: SphereMesh = SphereMesh.new()
	csm.radius = 0.34
	csm.height = 0.68
	csm.radial_segments = 10
	csm.rings = 6
	core.mesh = csm
	var cmat: StandardMaterial3D = _make_glow_mat(Color(0.80, 0.98, 1.0, 0.92), 1.62, true)
	core.material_override = cmat
	core.position = pos
	add_child(core)
	_bursts.append({
		"node": core,
		"mat": cmat,
		"base_alpha": 0.92,
		"vel": Vector3.ZERO,
		"t": 0.0,
		"life": 0.22,
		"base_scale_vec": Vector3.ONE * 1.5,
		"kind": "electric_spark",
	})

	# Crackling jagged radial sparks
	for i: int in range(spark_count):
		var ang: float = (float(i) / float(maxi(1, spark_count))) * TAU + randf_range(-0.3, 0.3)
		var spark_dir: Vector3 = Vector3(cos(ang), randf_range(-0.22, 0.55), sin(ang))
		if not spark_dir.is_finite() or spark_dir.length_squared() < 0.0001:
			spark_dir = Vector3.RIGHT
		spark_dir = spark_dir.normalized()
		var spark: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(0.055, randf_range(0.30, 0.56), 0.055)
		spark.mesh = bm
		var s_col: Color = Color(0.86, 0.99, 1.0, 0.92) if i % 3 == 0 else Color(safe_col.r, safe_col.g, safe_col.b, 0.88)
		var smat: StandardMaterial3D = _make_glow_mat(s_col, 1.45, true)
		spark.material_override = smat
		spark.position = pos + spark_dir * 0.25
		add_child(spark)
		var up_v: Vector3 = Vector3.FORWARD if absf(spark_dir.y) > 0.92 else Vector3.UP
		spark.look_at_from_position(spark.position, spark.position + spark_dir, up_v)
		spark.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
		spark.rotate_object_local(Vector3.UP, randf_range(-0.6, 0.6))
		_bursts.append({
			"node": spark,
			"mat": smat,
			"base_alpha": s_col.a,
			"vel": spark_dir * randf_range(4.2, 7.6),
			"t": 0.0,
			"life": randf_range(0.24, 0.42),
			"base_scale_vec": Vector3.ONE,
			"kind": "electric_spark",
		})


func spawn_lunge_telegraph(pos: Vector3, radius: float = 1.4, col: Color = Color(1.0, 0.32, 0.22)) -> void:
	if is_queued_for_deletion() or not pos.is_finite():
		return
	var safe_radius: float = _safe_pos(radius, 1.4, MIN_RADIUS)
	var safe_col: Color = _safe_color(col, Color(1.0, 0.32, 0.22))
	spawn_shockwave_ring(pos + Vector3(0.0, 0.08, 0.0), safe_col, safe_radius * 1.15, safe_radius * 0.55, 0.44)
	spawn_sparkle_burst(pos, Color(1.0, 0.58, 0.22), 5, 2.6, 0.36)


func create_alpha_halo(radius: float = 1.18) -> Node3D:
	var safe_radius: float = _safe_pos(radius, 1.18, MIN_RADIUS)
	var halo_root: Node3D = Node3D.new()
	halo_root.name = "AlphaHalo"

	# Primary crimson-gold halo ring around the Alpha cell body
	var outer_ring: MeshInstance3D = MeshInstance3D.new()
	outer_ring.name = "OuterRing"
	var outer_tm: TorusMesh = TorusMesh.new()
	outer_tm.inner_radius = safe_radius * 0.86
	outer_tm.outer_radius = safe_radius
	outer_tm.rings = 24
	outer_tm.ring_segments = 10
	outer_ring.mesh = outer_tm
	outer_ring.position = Vector3(0.0, -0.05, 0.0)
	outer_ring.material_override = _make_glow_mat(Color(1.0, 0.24, 0.20, 0.78), 1.28, true)
	halo_root.add_child(outer_ring)

	# Elevated tilted golden crown ring
	var crown_ring: MeshInstance3D = MeshInstance3D.new()
	crown_ring.name = "CrownRing"
	var crown_tm: TorusMesh = TorusMesh.new()
	crown_tm.inner_radius = safe_radius * 0.46
	crown_tm.outer_radius = safe_radius * 0.54
	crown_tm.rings = 20
	crown_tm.ring_segments = 8
	crown_ring.mesh = crown_tm
	crown_ring.position = Vector3(0.0, safe_radius * 0.58, 0.0)
	crown_ring.rotation_degrees = Vector3(12.0, 0.0, -8.0)
	crown_ring.material_override = _make_glow_mat(Color(1.0, 0.82, 0.26, 0.90), 1.42, true)
	halo_root.add_child(crown_ring)

	# Crown jewel spikes spaced around the golden ring
	var spike_mat: StandardMaterial3D = _make_glow_mat(Color(1.0, 0.90, 0.38, 0.94), 1.48, true)
	for i: int in range(5):
		var ang: float = (float(i) / 5.0) * TAU
		var gem: MeshInstance3D = MeshInstance3D.new()
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = 0.015
		cm.bottom_radius = 0.085
		cm.height = safe_radius * 0.34
		cm.radial_segments = 6
		gem.mesh = cm
		gem.position = Vector3(cos(ang) * safe_radius * 0.50, safe_radius * 0.14, sin(ang) * safe_radius * 0.50)
		gem.material_override = spike_mat
		crown_ring.add_child(gem)

	return halo_root


func spawn_alpha_warning_pulse(pos: Vector3, radius: float = 3.6) -> void:
	if is_queued_for_deletion() or not pos.is_finite():
		return
	var safe_radius: float = _safe_pos(radius, 3.6, MIN_RADIUS)
	spawn_shockwave_ring(pos + Vector3(0.0, 0.06, 0.0), Color(1.0, 0.24, 0.20), 0.75, safe_radius * 1.45, 0.92)
	spawn_shockwave_ring(pos + Vector3(0.0, 0.16, 0.0), Color(1.0, 0.82, 0.26), 0.45, safe_radius * 1.05, 0.72)
	spawn_sparkle_burst(pos, Color(1.0, 0.78, 0.24), 12, 4.4, 0.65)


func spawn_alpha_defeat_burst(pos: Vector3) -> void:
	if is_queued_for_deletion() or not pos.is_finite():
		return
	spawn_shockwave_ring(pos, Color(1.0, 0.82, 0.26), 0.7, 7.6, 0.95)
	spawn_shockwave_ring(pos + Vector3(0.0, 0.14, 0.0), Color(1.0, 0.30, 0.26), 0.5, 5.8, 0.78)
	spawn_shockwave_ring(pos + Vector3(0.0, 0.28, 0.0), Color(0.32, 0.96, 0.88), 0.4, 4.8, 0.68)
	spawn_starburst_eat(pos, Color(1.0, 0.82, 0.28), 16)
	spawn_sparkle_burst(pos, Color(1.0, 0.42, 0.30), 14, 5.8, 0.88)


func spawn_ur_mutation_aura(pos: Vector3, col: Color = Color(0.38, 1.0, 0.84)) -> void:
	if is_queued_for_deletion() or not pos.is_finite():
		return
	var safe_col: Color = _safe_color(col, Color(0.38, 1.0, 0.84))
	spawn_shockwave_ring(pos + Vector3(0.0, 0.1, 0.0), safe_col, 0.55, 6.2, 0.95)
	spawn_shockwave_ring(pos + Vector3(0.0, 0.25, 0.0), Color(1.0, 0.88, 0.34), 0.35, 4.4, 0.72)
	for i: int in range(8):
		var ang: float = (float(i) / 8.0) * TAU
		var offset: Vector3 = Vector3(cos(ang) * 0.9, 0.0, sin(ang) * 0.9)
		spawn_rising_bubble(pos + offset, Color(safe_col.r, safe_col.g, safe_col.b, 0.68), 0.14, 2.8, 1.25)


func spawn_thorn_burst(pos: Vector3, count: int = 8) -> void:
	if is_queued_for_deletion() or not pos.is_finite():
		return
	var thorn_count: int = maxi(0, count)
	spawn_shockwave_ring(pos, Color(1.0, 0.44, 0.26), 0.25, 1.65, 0.32)
	for i: int in range(thorn_count):
		var ang: float = (float(i) / float(maxi(1, thorn_count))) * TAU + randf_range(-0.2, 0.2)
		var dir: Vector3 = Vector3(cos(ang), randf_range(0.05, 0.32), sin(ang))
		if not dir.is_finite() or dir.length_squared() < 0.0001:
			dir = Vector3.RIGHT
		dir = dir.normalized()
		var thorn: MeshInstance3D = MeshInstance3D.new()
		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = 0.01
		cm.bottom_radius = 0.055
		cm.height = 0.34
		cm.radial_segments = 5
		thorn.mesh = cm
		var col: Color = Color(1.0, 0.38, 0.22, 0.92) if i % 2 == 0 else Color(1.0, 0.80, 0.32, 0.92)
		var tmat: StandardMaterial3D = _make_glow_mat(col, 1.38, true)
		thorn.material_override = tmat
		thorn.position = pos + dir * 0.22
		add_child(thorn)
		var up_v: Vector3 = Vector3.FORWARD if absf(dir.y) > 0.92 else Vector3.UP
		thorn.look_at_from_position(thorn.position, thorn.position + dir, up_v)
		thorn.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
		_bursts.append({
			"node": thorn,
			"mat": tmat,
			"base_alpha": col.a,
			"vel": dir * randf_range(3.2, 5.4),
			"t": 0.0,
			"life": 0.34,
			"base_scale_vec": Vector3.ONE,
			"kind": "burst",
		})


func spawn_meat_burst(pos: Vector3, count: int = 5) -> void:
	if is_queued_for_deletion() or not pos.is_finite() or count <= 0:
		return
	spawn_sparkle_burst(pos, Color(0.98, 0.28, 0.34), count, 4.0, 0.72)


func spawn_shockwave_ring(pos: Vector3, col: Color, start_rad: float = 0.5, end_rad: float = 5.5, life: float = 0.75) -> void:
	if is_queued_for_deletion() or not pos.is_finite() or not is_finite(life) or life <= 0.0:
		return
	var safe_col: Color = _safe_color(col, Color.WHITE)
	var safe_start: float = maxf(MIN_SCALE, start_rad) if is_finite(start_rad) else 0.5
	var safe_end: float = maxf(MIN_SCALE, end_rad) if is_finite(end_rad) else 5.5
	var safe_life: float = maxf(MIN_LIFE, life)
	var mi: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = 0.86
	tm.outer_radius = 1.0
	mi.mesh = tm
	mi.position = pos
	mi.scale = Vector3.ONE * safe_start
	var mat: StandardMaterial3D = _make_glow_mat(Color(safe_col.r, safe_col.g, safe_col.b, 0.72), 1.4, true)
	mi.material_override = mat
	add_child(mi)
	_rings.append({
		"node": mi,
		"mat": mat,
		"base_alpha": 0.72,
		"t": 0.0,
		"life": safe_life,
		"start_rad": safe_start,
		"end_rad": safe_end,
	})


func spawn_poison_cloud(pos: Vector3, max_radius: float = 4.2, duration: float = 3.6) -> void:
	if is_queued_for_deletion() or not pos.is_finite() or not is_finite(duration) or duration <= 0.0:
		return
	var safe_max_radius: float = _safe_pos(max_radius, 4.2, MIN_RADIUS)
	var safe_duration: float = maxf(MIN_LIFE, duration)
	var cloud_root: Node3D = Node3D.new()
	cloud_root.position = pos
	var puffs: Array[Dictionary] = []
	var primary_mat: StandardMaterial3D = null
	var total_puffs: int = 7
	for i: int in range(total_puffs):
		var is_core: bool = i < 2
		var puff: MeshInstance3D = MeshInstance3D.new()
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = randf_range(0.44, 0.56) if is_core else randf_range(0.36, 0.54)
		sm.height = sm.radius * 2.0
		sm.radial_segments = 12
		sm.rings = 8
		puff.mesh = sm

		var base_alpha: float = randf_range(0.24, 0.30) if is_core else randf_range(0.18, 0.25)
		var puff_col: Color = (
			Color(randf_range(0.66, 0.78), randf_range(0.92, 0.98), randf_range(0.26, 0.36), base_alpha)
			if is_core
			else Color(randf_range(0.14, 0.26), randf_range(0.66, 0.80), randf_range(0.36, 0.48), base_alpha)
		)
		var emission_energy: float = randf_range(0.82, 0.96) if is_core else randf_range(0.44, 0.58)
		var p_mat: StandardMaterial3D = _make_glow_mat(puff_col, emission_energy, false)
		p_mat.rim_enabled = true
		p_mat.rim = 0.68 if is_core else 0.74
		p_mat.rim_tint = 0.58 if is_core else 0.45
		p_mat.roughness = 0.28 if is_core else 0.36
		puff.material_override = p_mat
		if primary_mat == null:
			primary_mat = p_mat

		var base_pos: Vector3 = Vector3.ZERO
		if i == 1:
			var ca: float = randf_range(0.0, TAU)
			base_pos = Vector3(cos(ca) * 0.22, randf_range(-0.08, 0.14), sin(ca) * 0.22)
		elif i >= 2:
			var outer_idx: int = i - 2
			var oa: float = (float(outer_idx) / float(total_puffs - 2)) * TAU + randf_range(-0.28, 0.28)
			var dist: float = randf_range(0.38, 0.58)
			base_pos = Vector3(cos(oa) * dist, randf_range(-0.14, 0.18), sin(oa) * dist)
		puff.position = base_pos

		var base_scale: Vector3 = Vector3(
			randf_range(0.92, 1.18),
			randf_range(0.72, 0.92),
			randf_range(0.92, 1.18)
		)
		puff.scale = base_scale
		cloud_root.add_child(puff)
		puffs.append({
			"node": puff,
			"mat": p_mat,
			"base_pos": base_pos,
			"base_scale": base_scale,
			"base_alpha": base_alpha,
			"is_core": is_core,
			"drift_phase": randf_range(0.0, TAU),
			"drift_freq": randf_range(1.1, 2.0),
			"drift_amp": randf_range(0.06, 0.14) if not is_core else randf_range(0.03, 0.08),
			"pulse_freq": randf_range(1.4, 2.5),
			"fade_bias": randf_range(0.58, 0.68) if not is_core else randf_range(0.68, 0.76),
		})

	add_child(cloud_root)
	_poison_clouds.append({
		"node": cloud_root,
		"mat": primary_mat,
		"puffs": puffs,
		"pos": pos,
		"t": 0.0,
		"life": safe_duration,
		"max_radius": safe_max_radius,
		"cur_radius": 0.6,
	})


func spawn_electric_arc(from_pos: Vector3, to_pos: Vector3, life: float = 0.36) -> void:
	if is_queued_for_deletion() or not from_pos.is_finite() or not to_pos.is_finite() or not is_finite(life) or life <= 0.0:
		return
	var safe_life: float = maxf(MIN_LIFE, life)
	var arc_root: Node3D = Node3D.new()
	var outer_mat: StandardMaterial3D = _make_glow_mat(Color(0.38, 0.92, 1.0, 0.62), 1.32, true)
	var core_mat: StandardMaterial3D = _make_glow_mat(Color(0.80, 0.98, 1.0, 0.94), 1.60, true)
	var segs: int = 6
	var prev: Vector3 = from_pos
	for i: int in range(1, segs + 1):
		var prev_frac: float = float(i - 1) / float(segs)
		var frac: float = float(i) / float(segs)
		var next_p: Vector3 = from_pos.lerp(to_pos, frac)
		if i < segs:
			next_p += Vector3(randf_range(-0.42, 0.42), randf_range(-0.18, 0.24), randf_range(-0.42, 0.42))
		if not next_p.is_finite() or not prev.is_finite():
			prev = next_p if next_p.is_finite() else from_pos.lerp(to_pos, frac)
			continue
		var seg_vec: Vector3 = next_p - prev
		var seg_len: float = seg_vec.length()
		if is_finite(seg_len) and seg_len > 0.05:
			var mid: Vector3 = (prev + next_p) * 0.5
			var dir: Vector3 = seg_vec / seg_len
			if not mid.is_finite() or not dir.is_finite():
				prev = next_p
				continue
			var up_v: Vector3 = Vector3.FORWARD if absf(dir.y) > 0.94 else Vector3.UP

			# Outer tapered glowing energy tendril
			var tendril: MeshInstance3D = MeshInstance3D.new()
			var cm: CylinderMesh = CylinderMesh.new()
			cm.bottom_radius = lerpf(0.095, 0.036, prev_frac)
			cm.top_radius = lerpf(0.095, 0.022, frac)
			cm.height = seg_len + 0.04
			cm.radial_segments = 10
			tendril.mesh = cm
			tendril.material_override = outer_mat
			arc_root.add_child(tendril)
			tendril.look_at_from_position(mid, next_p, up_v)
			tendril.rotate_object_local(Vector3.RIGHT, -PI * 0.5)

			# Bright inner plasma core capsule
			var core: MeshInstance3D = MeshInstance3D.new()
			var cap: CapsuleMesh = CapsuleMesh.new()
			cap.radius = lerpf(0.042, 0.016, frac)
			cap.height = maxf(cap.radius * 2.0 + 0.02, seg_len + 0.03)
			cap.radial_segments = 8
			core.mesh = cap
			core.material_override = core_mat
			arc_root.add_child(core)
			core.look_at_from_position(mid, next_p, up_v)
			core.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
		prev = next_p
	if arc_root.get_child_count() == 0:
		arc_root.queue_free()
		return
	add_child(arc_root)
	_arcs.append({"node": arc_root, "outer_mat": outer_mat, "core_mat": core_mat, "t": 0.0, "life": safe_life})


func _clear_vfx_list(entries: Array[Dictionary]) -> void:
	for entry: Dictionary in entries:
		var n: Node3D = entry.get("node", null) as Node3D
		var puffs_v: Variant = entry.get("puffs", null)
		if puffs_v is Array:
			for puff_v: Variant in (puffs_v as Array):
				if puff_v is Dictionary:
					var pf: Dictionary = puff_v as Dictionary
					var pf_node: Node3D = pf.get("node", null) as Node3D
					if pf_node != null and is_instance_valid(pf_node) and (n == null or not is_instance_valid(n) or pf_node.get_parent() != n):
						_free_node_safe(pf_node)
					pf.clear()
			(puffs_v as Array).clear()
		_free_node_safe(n)
		entry.clear()
	entries.clear()


func _exit_tree() -> void:
	_clear_vfx_list(_bursts)
	_clear_vfx_list(_rings)
	_clear_vfx_list(_poison_clouds)
	_clear_vfx_list(_arcs)


func get_active_poison_clouds() -> Array[Dictionary]:
	return _poison_clouds


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	# Update bursts
	var keep_b: Array[Dictionary] = []
	for b: Dictionary in _bursts:
		var n: Node3D = b.get("node", null) as Node3D
		var life: float = _safe_dict_float(b, "life", 0.0)
		if n == null or not is_instance_valid(n) or n.is_queued_for_deletion() or life <= 0.0:
			_free_node_safe(n)
			continue
		var t: float = _safe_dict_float(b, "t", 0.0) + delta
		if not is_finite(t) or t >= life:
			_free_node_safe(n)
			continue
		b["t"] = t
		var prog_b: float = clampf(t / maxf(MIN_LIFE, life), 0.0, 1.0)
		var remain: float = maxf(0.0, 1.0 - prog_b)
		var kind_b: String = str(b.get("kind", "burst"))
		var vel: Vector3 = _safe_vec3(b.get("vel", Vector3.ZERO), Vector3.ZERO)
		if kind_b == "rise_bubble":
			var wph: float = _safe_dict_float(b, "wobble_phase", 0.0)
			var wamp: float = _safe_dict_float(b, "wobble_amp", 0.4)
			var wobble_vec: Vector3 = Vector3(sin(t * 4.2 + wph) * wamp, 0.0, cos(t * 3.6 + wph) * wamp)
			var next_pos: Vector3 = n.position + (vel + wobble_vec) * delta
			if next_pos.is_finite():
				n.position = next_pos
			var drag_rb: float = clampf(delta * 1.4, 0.0, 1.0)
			vel.x = lerpf(vel.x, 0.0, drag_rb)
			vel.z = lerpf(vel.z, 0.0, drag_rb)
			b["vel"] = _safe_vec3(vel, Vector3.ZERO)
			var grow_sc: float = maxf(MIN_SCALE, lerpf(0.75, 1.38, prog_b))
			var base_sv: Vector3 = _safe_scale_vec(b.get("base_scale_vec", Vector3.ONE), Vector3.ONE)
			var target_sv: Vector3 = base_sv * grow_sc
			if target_sv.is_finite():
				n.scale = target_sv
			var b_mat_rb: StandardMaterial3D = b.get("mat", null) as StandardMaterial3D
			if b_mat_rb != null and is_instance_valid(b_mat_rb):
				var base_a_rb: float = clampf(_safe_dict_float(b, "base_alpha", 0.48), 0.0, 1.0)
				var fade_rb: float = 1.0 if prog_b < 0.7 else clampf(remain / 0.3, 0.0, 1.0)
				b_mat_rb.albedo_color.a = clampf(base_a_rb * fade_rb, 0.0, 1.0)
		else:
			var next_pos2: Vector3 = n.position + vel * delta
			if next_pos2.is_finite():
				n.position = next_pos2
			b["vel"] = _safe_vec3(vel.lerp(Vector3.ZERO, clampf(delta * 3.0, 0.0, 1.0)), Vector3.ZERO)
			var fallback_s: float = maxf(MIN_SCALE, _safe_dict_float(b, "base_scale", 1.0))
			var base_sv2: Vector3 = _safe_scale_vec(b.get("base_scale_vec", Vector3.ONE * fallback_s), Vector3.ONE * fallback_s)
			var sc: float = maxf(0.08, remain)
			var target_sv2: Vector3 = base_sv2 * sc
			if target_sv2.is_finite():
				n.scale = target_sv2
			if kind_b == "electric_spark":
				n.visible = (int(t * 48.0) % 2 == 0) or remain > 0.65
			var b_mat: StandardMaterial3D = b.get("mat", null) as StandardMaterial3D
			if b_mat != null and is_instance_valid(b_mat):
				var base_a_b: float = clampf(_safe_dict_float(b, "base_alpha", 0.8), 0.0, 1.0)
				b_mat.albedo_color.a = clampf(base_a_b * remain, 0.0, 1.0)
		keep_b.append(b)
	_bursts = keep_b

	# Update expanding rings
	var keep_r: Array[Dictionary] = []
	for r: Dictionary in _rings:
		var rn: Node3D = r.get("node", null) as Node3D
		var life: float = _safe_dict_float(r, "life", 0.0)
		if rn == null or not is_instance_valid(rn) or rn.is_queued_for_deletion() or life <= 0.0:
			_free_node_safe(rn)
			continue
		var t: float = _safe_dict_float(r, "t", 0.0) + delta
		if not is_finite(t) or t >= life:
			_free_node_safe(rn)
			continue
		r["t"] = t
		var prog: float = clampf(t / maxf(MIN_LIFE, life), 0.0, 1.0)
		var start_rad: float = _safe_pos(_safe_dict_float(r, "start_rad", 0.5), 0.5, MIN_SCALE)
		var end_rad: float = _safe_pos(_safe_dict_float(r, "end_rad", 5.5), 5.5, MIN_SCALE)
		var rad: float = maxf(MIN_SCALE, lerpf(start_rad, end_rad, prog))
		if is_finite(rad):
			rn.scale = Vector3(rad, maxf(0.08, (1.0 - prog) * 0.5), rad)
		var r_mat: StandardMaterial3D = r.get("mat", null) as StandardMaterial3D
		if r_mat != null and is_instance_valid(r_mat):
			var r_base_a: float = clampf(_safe_dict_float(r, "base_alpha", 0.72), 0.0, 1.0)
			r_mat.albedo_color.a = clampf(r_base_a * maxf(0.0, 1.0 - prog), 0.0, 1.0)
		keep_r.append(r)
	_rings = keep_r

	# Update poison clouds
	var keep_p: Array[Dictionary] = []
	for pc: Dictionary in _poison_clouds:
		var pn: Node3D = pc.get("node", null) as Node3D
		var life: float = _safe_dict_float(pc, "life", 0.0)
		if pn == null or not is_instance_valid(pn) or pn.is_queued_for_deletion() or life <= 0.0:
			var dead_puffs_v: Variant = pc.get("puffs", null)
			if dead_puffs_v is Array:
				for dp_v: Variant in (dead_puffs_v as Array):
					if dp_v is Dictionary:
						var dp_node: Node3D = (dp_v as Dictionary).get("node", null) as Node3D
						if dp_node != null and is_instance_valid(dp_node) and (pn == null or not is_instance_valid(pn) or dp_node.get_parent() != pn):
							_free_node_safe(dp_node)
				(dead_puffs_v as Array).clear()
			_free_node_safe(pn)
			continue
		var t: float = _safe_dict_float(pc, "t", 0.0) + delta
		if not is_finite(t) or t >= life:
			var exp_puffs_v: Variant = pc.get("puffs", null)
			if exp_puffs_v is Array:
				for ep_v: Variant in (exp_puffs_v as Array):
					if ep_v is Dictionary:
						var ep_node: Node3D = (ep_v as Dictionary).get("node", null) as Node3D
						if ep_node != null and is_instance_valid(ep_node) and ep_node.get_parent() != pn:
							_free_node_safe(ep_node)
				(exp_puffs_v as Array).clear()
			_free_node_safe(pn)
			continue
		pc["t"] = t
		var prog: float = clampf(t / maxf(MIN_LIFE, life), 0.0, 1.0)
		var grow: float = sin(minf(1.0, prog * 2.2) * PI * 0.5)
		var fade: float = 1.0 if prog < 0.65 else maxf(0.05, (1.0 - prog) / 0.35)
		var max_rad: float = _safe_pos(_safe_dict_float(pc, "max_radius", 4.2), 4.2, MIN_SCALE)
		var rad: float = maxf(MIN_SCALE, lerpf(0.6, max_rad, grow))
		pc["cur_radius"] = rad
		var cloud_sc: float = maxf(MIN_SCALE, rad * 0.55 * (0.4 + 0.6 * fade))
		if is_finite(cloud_sc):
			pn.scale = Vector3.ONE * cloud_sc
		var next_rot_y: float = pn.rotation.y + delta * 0.28
		if is_finite(next_rot_y):
			pn.rotation.y = next_rot_y
		var puffs_v: Variant = pc.get("puffs", [])
		if puffs_v is Array and not (puffs_v as Array).is_empty():
			for puff_v: Variant in (puffs_v as Array):
				if not (puff_v is Dictionary):
					continue
				var pf: Dictionary = puff_v as Dictionary
				var pf_node: Node3D = pf.get("node", null) as Node3D
				if pf_node == null or not is_instance_valid(pf_node) or pf_node.is_queued_for_deletion():
					continue
				var pf_base_pos: Vector3 = _safe_vec3(pf.get("base_pos", Vector3.ZERO), Vector3.ZERO)
				var pf_base_scale: Vector3 = _safe_scale_vec(pf.get("base_scale", Vector3.ONE), Vector3.ONE)
				var pf_phase: float = _safe_dict_float(pf, "drift_phase", 0.0)
				var pf_freq: float = _safe_dict_float(pf, "drift_freq", 1.5)
				var pf_amp: float = _safe_dict_float(pf, "drift_amp", 0.08)
				var pf_pulse: float = _safe_dict_float(pf, "pulse_freq", 1.8)
				var pf_offset: Vector3 = Vector3(
					sin(t * pf_freq + pf_phase) * pf_amp,
					sin(t * (pf_freq * 0.85) + pf_phase * 1.3) * (pf_amp * 0.55),
					cos(t * (pf_freq * 0.92) + pf_phase) * pf_amp
				)
				if pf_offset.is_finite():
					pf_node.position = pf_base_pos + pf_offset
				var breathe: float = maxf(MIN_SCALE, 1.0 + sin(t * pf_pulse + pf_phase) * 0.08)
				var pf_target_scale: Vector3 = pf_base_scale * breathe
				if pf_target_scale.is_finite():
					pf_node.scale = pf_target_scale
				var pf_mat: StandardMaterial3D = pf.get("mat", null) as StandardMaterial3D
				if pf_mat != null and is_instance_valid(pf_mat):
					var pf_base_a: float = clampf(_safe_dict_float(pf, "base_alpha", 0.24), 0.0, 1.0)
					var pf_fade_start: float = clampf(_safe_dict_float(pf, "fade_bias", 0.65), 0.0, 0.99)
					var pf_fade_span: float = maxf(0.15, 1.0 - pf_fade_start)
					var pf_fade: float = 1.0 if prog < pf_fade_start else clampf((1.0 - prog) / pf_fade_span, 0.0, 1.0)
					pf_mat.albedo_color.a = clampf(pf_base_a * pf_fade, 0.0, 1.0)
		else:
			var p_mat: StandardMaterial3D = pc.get("mat", null) as StandardMaterial3D
			if p_mat != null and is_instance_valid(p_mat):
				p_mat.albedo_color.a = clampf(0.26 * fade, 0.0, 1.0)
		keep_p.append(pc)
	_poison_clouds = keep_p

	# Update electric arcs
	var keep_a: Array[Dictionary] = []
	for a: Dictionary in _arcs:
		var an: Node3D = a.get("node", null) as Node3D
		var life: float = _safe_dict_float(a, "life", 0.0)
		if an == null or not is_instance_valid(an) or an.is_queued_for_deletion() or life <= 0.0:
			_free_node_safe(an)
			continue
		var t: float = _safe_dict_float(a, "t", 0.0) + delta
		if not is_finite(t) or t >= life:
			_free_node_safe(an)
			continue
		a["t"] = t
		var remain_a: float = clampf(1.0 - (t / maxf(MIN_LIFE, life)), 0.0, 1.0)
		an.visible = (int(t * 42.0) % 2 == 0) or remain_a > 0.72
		var o_mat: StandardMaterial3D = a.get("outer_mat", null) as StandardMaterial3D
		if o_mat != null and is_instance_valid(o_mat):
			o_mat.albedo_color.a = clampf(0.62 * remain_a, 0.0, 1.0)
		var c_mat: StandardMaterial3D = a.get("core_mat", null) as StandardMaterial3D
		if c_mat != null and is_instance_valid(c_mat):
			c_mat.albedo_color.a = clampf(0.94 * remain_a, 0.0, 1.0)
		keep_a.append(a)
	_arcs = keep_a
