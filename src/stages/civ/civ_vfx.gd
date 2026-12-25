extends RefCounted

const CivGlobeNav = preload("res://src/stages/civ/civ_globe_nav.gd")

# Bloom-safety envelope tuned for ACES (exposure 0.88-0.90, glow_hdr_threshold 1.30-1.35).
const _PEAK_EMIT_MAX: float = 1.55

# Ocean-Glass Civ palette accents.
const _COL_AQUA_MINT: Color = Color(0.24, 0.92, 0.72)
const _COL_CYAN: Color = Color(0.34, 0.86, 1.0)
const _COL_SEAFOAM: Color = Color(0.70, 0.98, 0.92)
const _COL_GOLD: Color = Color(1.0, 0.80, 0.28)
const _COL_GOLD_PALE: Color = Color(1.0, 0.91, 0.62)
const _COL_CORAL: Color = Color(1.0, 0.36, 0.28)
const _COL_CORAL_AMBER: Color = Color(1.0, 0.56, 0.28)
const _COL_CORAL_SOFT: Color = Color(1.0, 0.80, 0.60)

var _effects: Array[Dictionary] = []


func update(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var keep: Array[Dictionary] = []
	for fx: Dictionary in _effects:
		var raw_node: Variant = fx.get("node")
		if raw_node == null or not is_instance_valid(raw_node) or not (raw_node is Node3D):
			fx.erase("mat")
			fx.erase("node")
			continue
		var node: Node3D = raw_node as Node3D
		if node.is_queued_for_deletion():
			fx.erase("mat")
			fx.erase("node")
			continue
		var prev_age: float = float(fx.get("age", 0.0))
		var raw_delay: float = float(fx.get("delay", 0.0))
		var dur: float = float(fx.get("dur", 0.0))
		if not is_finite(prev_age) or not is_finite(raw_delay) or not is_finite(dur) or dur <= 0.0:
			_dispose_node(node)
			fx.erase("mat")
			fx.erase("node")
			continue
		var age: float = prev_age + delta
		if not is_finite(age):
			_dispose_node(node)
			fx.erase("mat")
			fx.erase("node")
			continue
		var delay: float = maxf(0.0, raw_delay)
		fx["age"] = age
		var local_age: float = age - delay
		if local_age < 0.0:
			node.visible = false
			keep.append(fx)
			continue
		if local_age >= dur:
			_dispose_node(node)
			fx.erase("mat")
			fx.erase("node")
			continue
		if not node.visible:
			node.visible = true

		var p: float = clampf(local_age / maxf(0.01, dur), 0.0, 1.0)
		var inv_p: float = clampf(1.0 - p, 0.0, 1.0)
		var ease_out: float = 1.0 - inv_p * inv_p * inv_p
		var fade_in: float = clampf(p / 0.12, 0.0, 1.0)
		var phase: float = _safe_finite(float(fx.get("phase", 0.0)), 0.0)
		var mode: String = str(fx.get("mode", ""))
		var fade: float = 1.0

		if mode == "beam":
			var pulse: float = fade_in * (1.0 - p * p) * (0.86 + 0.14 * sin(local_age * 26.0 + phase))
			var bs: float = maxf(0.03, _safe_finite(pulse, 0.03))
			node.scale = Vector3(bs, 1.0, bs)
			fade = fade_in * inv_p * (1.0 - p * 0.32)
		elif mode == "ring":
			var start_s: float = maxf(0.01, _safe_finite(float(fx.get("start_scale", 1.0)), 1.0))
			var end_s: float = maxf(0.01, _safe_finite(float(fx.get("end_scale", 1.0)), 1.0))
			var base_thick: float = maxf(0.06, _safe_finite(float(fx.get("thickness", 0.90)), 0.90))
			var s: float = maxf(0.01, _safe_finite(lerpf(start_s, end_s, ease_out), 1.0))
			var thick: float = maxf(0.06, _safe_finite(lerpf(base_thick, base_thick * 0.28, p), base_thick))
			node.scale = Vector3(s, thick, s)
			var rise_speed: float = _safe_finite(float(fx.get("rise_speed", 0.0)), 0.0)
			if rise_speed != 0.0:
				var raw_rise_dir: Variant = fx.get("rise_dir")
				var rise_dir: Vector3 = _safe_unit_dir(raw_rise_dir as Vector3, Vector3.UP) if raw_rise_dir is Vector3 else Vector3.UP
				var next_ring_pos: Vector3 = node.position + rise_dir * (rise_speed * (1.0 - p * 0.55) * delta)
				if next_ring_pos.is_finite():
					node.position = next_ring_pos
			fade = fade_in * pow(inv_p, 1.35)
		elif mode == "dome":
			var d_start: float = maxf(0.01, _safe_finite(float(fx.get("start_scale", 1.0)), 1.0))
			var d_end: float = maxf(0.01, _safe_finite(float(fx.get("end_scale", 1.0)), 1.0))
			var ds: float = maxf(0.01, _safe_finite(lerpf(d_start, d_end, ease_out), 1.0))
			node.scale = Vector3.ONE * ds
			fade = fade_in * pow(inv_p, 1.55)
		elif mode == "orbital":
			var snap: float = lerpf(1.22, 1.0, clampf(p / 0.18, 0.0, 1.0))
			var w: float = maxf(0.03, _safe_finite(snap * (1.0 - p * p) * (0.90 + 0.10 * sin(local_age * 32.0 + phase)), 0.03))
			node.scale = Vector3(w, 1.0, w)
			fade = fade_in * pow(inv_p, 1.25)
		elif mode == "trail":
			var t_start: float = maxf(0.02, _safe_finite(float(fx.get("start_scale", 1.0)), 1.0))
			var breathe: float = 0.92 + 0.10 * sin(local_age * 5.2 + phase)
			var ts: float = maxf(0.02, _safe_finite(t_start * fade_in * (1.0 - p * p) * breathe, 0.02))
			node.scale = Vector3.ONE * ts
			fade = fade_in * inv_p * (1.0 - p * 0.25)
		elif mode == "mote":
			var raw_vel: Variant = fx.get("vel")
			var vel: Vector3 = _safe_vec3(raw_vel as Vector3, Vector3.ZERO) if raw_vel is Vector3 else Vector3.ZERO
			var drag: float = maxf(0.0, _safe_finite(float(fx.get("drag", 1.75)), 1.75))
			var grav: float = maxf(0.0, _safe_finite(float(fx.get("gravity", 0.0)), 0.0))
			if grav > 0.0:
				var raw_grav_dir: Variant = fx.get("gravity_dir")
				var grav_dir: Vector3 = _safe_unit_dir(raw_grav_dir as Vector3, Vector3.DOWN) if raw_grav_dir is Vector3 else Vector3.DOWN
				vel += grav_dir * (grav * delta)
			if vel.is_finite():
				var next_pos: Vector3 = node.position + vel * delta
				if next_pos.is_finite():
					node.position = next_pos
				var next_vel: Vector3 = vel * maxf(0.0, 1.0 - delta * drag)
				fx["vel"] = next_vel if next_vel.is_finite() else Vector3.ZERO
			else:
				fx["vel"] = Vector3.ZERO
			var m_start: float = maxf(0.02, _safe_finite(float(fx.get("start_scale", 1.0)), 1.0))
			var ms: float = maxf(0.02, _safe_finite(m_start * fade_in * (1.0 - p * p), 0.02))
			node.scale = Vector3.ONE * ms
			fade = fade_in * pow(inv_p, 1.40)
		elif mode == "pillar":
			var pw: float = maxf(0.03, _safe_finite(fade_in * (1.0 - p * 0.88) * (0.92 + 0.08 * sin(local_age * 18.0 + phase)), 0.03))
			var ph: float = maxf(0.01, _safe_finite(lerpf(0.45, 1.72, ease_out), 1.0))
			node.scale = Vector3(pw, ph, pw)
			fade = fade_in * pow(inv_p, 1.35)

		var raw_mat: Variant = fx.get("mat")
		if raw_mat != null and is_instance_valid(raw_mat) and raw_mat is StandardMaterial3D:
			var mat: StandardMaterial3D = raw_mat as StandardMaterial3D
			var base_alpha: float = clampf(_safe_finite(float(fx.get("base_alpha", 1.0)), 1.0), 0.0, 1.0)
			var base_emit: float = clampf(_safe_finite(float(fx.get("base_emit", 1.25)), 1.25), 0.0, _PEAK_EMIT_MAX)
			var cf: float = clampf(_safe_finite(fade, 0.0), 0.0, 1.0)
			var c: Color = _safe_color(mat.albedo_color, Color.WHITE)
			c.a = base_alpha * cf
			mat.albedo_color = c
			mat.emission_energy_multiplier = base_emit * cf

		keep.append(fx)
	_effects = keep


func clear() -> void:
	for fx: Dictionary in _effects:
		var raw_node: Variant = fx.get("node")
		if raw_node != null and is_instance_valid(raw_node) and raw_node is Node3D:
			_dispose_node(raw_node as Node3D)
		fx.erase("mat")
		fx.erase("node")
	_effects.clear()


func spawn_beam(globe_root: Node3D, from_pos: Vector3, to_pos: Vector3, kind: String, duration: float = 0.72) -> void:
	if not _is_valid_parent(globe_root):
		return
	if not from_pos.is_finite() or not to_pos.is_finite():
		return
	if not is_finite(duration) or duration <= 0.0:
		return
	var col: Color = _COL_CORAL
	var core_col: Color = _COL_CORAL_SOFT
	if kind == "economic":
		col = _COL_GOLD
		core_col = _COL_GOLD_PALE
	elif kind == "religious":
		col = _COL_AQUA_MINT
		core_col = _COL_SEAFOAM
	elif kind == "turret":
		col = _COL_CORAL_AMBER
		core_col = _COL_GOLD_PALE

	var diff: Vector3 = to_pos - from_pos
	if not diff.is_finite():
		return
	var dist: float = diff.length()
	if not is_finite(dist) or dist < 0.05:
		return

	var mid: Vector3 = (from_pos + to_pos) * 0.5
	if not mid.is_finite():
		return
	var up_dir: Vector3 = _safe_unit_dir(diff, Vector3.UP)
	var impact_n: Vector3 = _safe_unit_dir(to_pos, up_dir)

	var core_mat: StandardMaterial3D = _make_vfx_material(core_col, core_col, 1.48, 0.94, false, true)
	core_mat.render_priority = 2
	var beam: MeshInstance3D = _make_cylinder(0.075, 0.10, dist, 16, core_mat)
	beam.position = mid
	_align_y_to(beam, up_dir)
	globe_root.add_child(beam)
	_effects.append({
		"node": beam,
		"age": 0.0,
		"dur": duration,
		"mode": "beam",
		"phase": 0.0,
		"mat": core_mat,
		"base_alpha": 0.94,
		"base_emit": 1.48,
	})

	var halo_mat: StandardMaterial3D = _make_vfx_material(col, col, 1.24, 0.34, true, true)
	halo_mat.render_priority = 0
	var halo: MeshInstance3D = _make_cylinder(0.18, 0.23, dist, 16, halo_mat)
	halo.position = mid
	_align_y_to(halo, up_dir)
	globe_root.add_child(halo)
	_effects.append({
		"node": halo,
		"age": 0.0,
		"dur": duration * 1.12,
		"mode": "beam",
		"phase": 0.8,
		"mat": halo_mat,
		"base_alpha": 0.34,
		"base_emit": 1.24,
	})

	# Translucent glassy impact burst dome at target
	var burst_mat: StandardMaterial3D = _make_vfx_material(col, col, 1.28, 0.42, false, true, true)
	burst_mat.render_priority = 1
	var burst: MeshInstance3D = _make_sphere(0.32, 22, 12, burst_mat)
	burst.position = to_pos
	globe_root.add_child(burst)
	_effects.append({
		"node": burst,
		"age": 0.0,
		"dur": duration * 0.85,
		"mode": "dome",
		"start_scale": 0.38,
		"end_scale": 2.35,
		"mat": burst_mat,
		"base_alpha": 0.42,
		"base_emit": 1.28,
	})

	# Hollow impact shockwave torus ring oriented to beam axis
	var ring_mat: StandardMaterial3D = _make_vfx_material(col, core_col, 1.32, 0.72, false, true)
	ring_mat.render_priority = 1
	var ring: MeshInstance3D = _make_ring(0.56, 0.042, 32, 10, ring_mat)
	ring.position = to_pos
	_align_y_to(ring, up_dir)
	globe_root.add_child(ring)
	_effects.append({
		"node": ring,
		"age": 0.0,
		"dur": duration * 0.96,
		"mode": "ring",
		"start_scale": 0.35,
		"end_scale": 2.55,
		"thickness": 0.95,
		"mat": ring_mat,
		"base_alpha": 0.72,
		"base_emit": 1.32,
	})

	# Radial impact sparks
	_spawn_burst_motes(globe_root, to_pos, impact_n, col, core_col, 7, 3.1, 0.68)


func spawn_orbital_strike(globe_root: Node3D, target_n: Vector3) -> void:
	if not _is_valid_parent(globe_root) or not _safe_has_dir(target_n):
		return
	var n: Vector3 = _safe_unit_dir(target_n, Vector3.UP)
	var surf_r: float = _safe_surface_radius(n)
	var start_pos: Vector3 = n * (surf_r + 16.5)
	var end_pos: Vector3 = n * surf_r
	var mid_pos: Vector3 = (start_pos + end_pos) * 0.5

	# Outer Coral-Crimson energy sheath (tapered, soft additive)
	var mat: StandardMaterial3D = _make_vfx_material(_COL_CORAL, _COL_CORAL_AMBER, 1.32, 0.56, true, true)
	mat.render_priority = 0
	var col_mesh: MeshInstance3D = _make_cylinder(0.42, 0.68, 16.5, 24, mat)
	col_mesh.position = mid_pos
	_align_y_to(col_mesh, n)
	globe_root.add_child(col_mesh)
	_effects.append({
		"node": col_mesh,
		"age": 0.0,
		"dur": 1.65,
		"mode": "orbital",
		"phase": 0.0,
		"mat": mat,
		"base_alpha": 0.56,
		"base_emit": 1.32,
	})

	# Crisp Warm-Gold inner beam core
	var core_mat: StandardMaterial3D = _make_vfx_material(_COL_GOLD_PALE, _COL_GOLD_PALE, 1.52, 0.94, false, true)
	core_mat.render_priority = 2
	var inner_col: MeshInstance3D = _make_cylinder(0.14, 0.25, 16.5, 20, core_mat)
	inner_col.position = mid_pos
	_align_y_to(inner_col, n)
	globe_root.add_child(inner_col)
	_effects.append({
		"node": inner_col,
		"age": 0.0,
		"dur": 1.35,
		"mode": "orbital",
		"phase": 1.2,
		"mat": core_mat,
		"base_alpha": 0.94,
		"base_emit": 1.52,
	})

	# Impact plasma glass dome flash
	var flash_mat: StandardMaterial3D = _make_vfx_material(_COL_CORAL_AMBER, _COL_CORAL_AMBER, 1.28, 0.36, false, true, true)
	flash_mat.render_priority = 1
	var flash: MeshInstance3D = _make_sphere(0.68, 28, 16, flash_mat)
	flash.position = end_pos + n * 0.22
	globe_root.add_child(flash)
	_effects.append({
		"node": flash,
		"age": 0.0,
		"dur": 0.98,
		"mode": "dome",
		"start_scale": 0.52,
		"end_scale": 4.2,
		"mat": flash_mat,
		"base_alpha": 0.36,
		"base_emit": 1.28,
	})

	# Primary expanding surface shockwave torus ring (Gold-Amber)
	var ring_mat: StandardMaterial3D = _make_vfx_material(_COL_GOLD, _COL_GOLD_PALE, 1.40, 0.82, false, true)
	ring_mat.render_priority = 1
	var ring: MeshInstance3D = _make_ring(1.0, 0.048, 40, 12, ring_mat)
	ring.position = n * (surf_r + 0.20)
	_align_y_to(ring, n)
	globe_root.add_child(ring)
	_effects.append({
		"node": ring,
		"age": 0.0,
		"dur": 1.50,
		"mode": "ring",
		"start_scale": 0.65,
		"end_scale": 5.4,
		"thickness": 0.95,
		"mat": ring_mat,
		"base_alpha": 0.82,
		"base_emit": 1.40,
	})

	# Secondary outer Coral ember wave (staggered)
	var ring2_mat: StandardMaterial3D = _make_vfx_material(_COL_CORAL, _COL_CORAL, 1.26, 0.70, false, true)
	ring2_mat.render_priority = 0
	var ring2: MeshInstance3D = _make_ring(1.0, 0.032, 44, 12, ring2_mat)
	ring2.position = n * (surf_r + 0.28)
	ring2.visible = false
	_align_y_to(ring2, n)
	globe_root.add_child(ring2)
	_effects.append({
		"node": ring2,
		"age": 0.0,
		"delay": 0.09,
		"dur": 1.80,
		"mode": "ring",
		"start_scale": 0.82,
		"end_scale": 7.2,
		"thickness": 0.88,
		"mat": ring2_mat,
		"base_alpha": 0.70,
		"base_emit": 1.26,
	})

	# Rising thermal crown ring
	var crown_mat: StandardMaterial3D = _make_vfx_material(_COL_CORAL_SOFT, _COL_GOLD, 1.22, 0.62, true, true)
	var crown: MeshInstance3D = _make_ring(0.95, 0.034, 36, 10, crown_mat)
	crown.position = n * (surf_r + 0.45)
	crown.visible = false
	_align_y_to(crown, n)
	globe_root.add_child(crown)
	_effects.append({
		"node": crown,
		"age": 0.0,
		"delay": 0.04,
		"dur": 1.35,
		"mode": "ring",
		"start_scale": 0.75,
		"end_scale": 2.9,
		"thickness": 0.85,
		"rise_dir": n,
		"rise_speed": 2.4,
		"mat": crown_mat,
		"base_alpha": 0.62,
		"base_emit": 1.22,
	})

	# Fiery outward spark motes
	_spawn_burst_motes(globe_root, end_pos + n * 0.35, n, _COL_CORAL_AMBER, _COL_GOLD_PALE, 14, 5.1, 1.28)


func spawn_global_buyout(globe_root: Node3D, origin_n: Vector3, rival_normals: Array[Vector3]) -> void:
	if not _is_valid_parent(globe_root) or not _safe_has_dir(origin_n):
		return
	var n: Vector3 = _safe_unit_dir(origin_n, Vector3.UP)
	var o_pos: Vector3 = n * (CivGlobeNav.GLOBE_RADIUS + 2.8)

	# Twin sleek golden planetary orbital halos
	var gold_mat1: StandardMaterial3D = _make_vfx_material(_COL_GOLD, _COL_GOLD, 1.36, 0.82, false, true)
	var halo: MeshInstance3D = _make_ring(1.0, 0.014, 52, 12, gold_mat1)
	halo.position = Vector3.ZERO
	_align_y_to(halo, n)
	globe_root.add_child(halo)
	_effects.append({
		"node": halo,
		"age": 0.0,
		"dur": 1.85,
		"mode": "ring",
		"start_scale": 10.6,
		"end_scale": 14.2,
		"thickness": 1.0,
		"mat": gold_mat1,
		"base_alpha": 0.82,
		"base_emit": 1.36,
	})

	var tilt_axis: Vector3 = _safe_unit_dir(n + Vector3(0.45, 0.32, -0.22), n)
	var gold_mat2: StandardMaterial3D = _make_vfx_material(_COL_GOLD_PALE, _COL_GOLD, 1.24, 0.68, false, true)
	var halo2: MeshInstance3D = _make_ring(1.0, 0.011, 52, 12, gold_mat2)
	halo2.position = Vector3.ZERO
	halo2.visible = false
	_align_y_to(halo2, tilt_axis)
	globe_root.add_child(halo2)
	_effects.append({
		"node": halo2,
		"age": 0.0,
		"delay": 0.06,
		"dur": 2.05,
		"mode": "ring",
		"start_scale": 10.9,
		"end_scale": 14.9,
		"thickness": 0.90,
		"mat": gold_mat2,
		"base_alpha": 0.68,
		"base_emit": 1.24,
	})

	# Ocean-Glass Aqua-Cyan meridian counter-ring
	var cyan_axis: Vector3 = _safe_unit_dir(n + Vector3(-0.38, 0.18, 0.44), n)
	var cyan_mat: StandardMaterial3D = _make_vfx_material(_COL_CYAN, _COL_AQUA_MINT, 1.18, 0.44, true, true)
	var halo3: MeshInstance3D = _make_ring(1.0, 0.010, 48, 10, cyan_mat)
	halo3.position = Vector3.ZERO
	halo3.visible = false
	_align_y_to(halo3, cyan_axis)
	globe_root.add_child(halo3)
	_effects.append({
		"node": halo3,
		"age": 0.0,
		"delay": 0.12,
		"dur": 2.15,
		"mode": "ring",
		"start_scale": 10.3,
		"end_scale": 15.2,
		"thickness": 0.85,
		"mat": cyan_mat,
		"base_alpha": 0.44,
		"base_emit": 1.18,
	})

	_spawn_burst_motes(globe_root, o_pos, n, _COL_GOLD, _COL_GOLD_PALE, 12, 4.3, 1.35)

	for rn: Vector3 in rival_normals:
		if not _safe_has_dir(rn):
			continue
		var rnn: Vector3 = _safe_unit_dir(rn, n)
		var r_pos: Vector3 = rnn * (_safe_surface_radius(rnn) + 0.7)
		spawn_beam(globe_root, o_pos, r_pos, "economic", 1.35)
		_spawn_burst_motes(globe_root, r_pos, rnn, _COL_GOLD, _COL_GOLD_PALE, 5, 2.7, 0.95)


func spawn_fanatical_wave(globe_root: Node3D, origin_n: Vector3) -> void:
	if not _is_valid_parent(globe_root) or not _safe_has_dir(origin_n):
		return
	var n: Vector3 = _safe_unit_dir(origin_n, Vector3.UP)
	var surf_r: float = _safe_surface_radius(n)

	# Pearlescent Aqua-Mint glass wave dome
	var dome_mat: StandardMaterial3D = _make_vfx_material(_COL_AQUA_MINT, _COL_SEAFOAM, 1.22, 0.24, false, true, true)
	dome_mat.render_priority = 0
	var dome: MeshInstance3D = _make_sphere(1.0, 32, 18, dome_mat)
	dome.position = n * surf_r
	globe_root.add_child(dome)
	_effects.append({
		"node": dome,
		"age": 0.0,
		"dur": 2.05,
		"mode": "dome",
		"start_scale": 1.0,
		"end_scale": 17.5,
		"mat": dome_mat,
		"base_alpha": 0.24,
		"base_emit": 1.22,
	})

	# Staggered concentric Aqua-Mint -> Cyan -> Seafoam torus waves
	var wave_specs: Array[Dictionary] = [
		{"col": _COL_AQUA_MINT, "emit_col": _COL_SEAFOAM, "emit": 1.38, "alpha": 0.80, "delay": 0.0, "dur": 1.55, "s0": 0.85, "s1": 10.6, "tube": 0.032},
		{"col": _COL_CYAN, "emit_col": _COL_CYAN, "emit": 1.28, "alpha": 0.66, "delay": 0.14, "dur": 1.95, "s0": 1.15, "s1": 13.8, "tube": 0.026},
		{"col": _COL_SEAFOAM, "emit_col": _COL_AQUA_MINT, "emit": 1.20, "alpha": 0.56, "delay": 0.28, "dur": 2.15, "s0": 1.40, "s1": 16.4, "tube": 0.022},
	]
	for idx: int in range(wave_specs.size()):
		var spec: Dictionary = wave_specs[idx]
		var w_col: Color = spec["col"] as Color
		var w_emit_col: Color = spec["emit_col"] as Color
		var w_emit: float = float(spec["emit"])
		var w_alpha: float = float(spec["alpha"])
		var w_mat: StandardMaterial3D = _make_vfx_material(w_col, w_emit_col, w_emit, w_alpha, false, true)
		var w_delay: float = float(spec["delay"])
		var ring: MeshInstance3D = _make_ring(1.0, float(spec["tube"]), 44, 12, w_mat)
		ring.position = n * (surf_r + 0.20 + float(idx) * 0.09)
		ring.visible = (w_delay <= 0.0)
		_align_y_to(ring, n)
		globe_root.add_child(ring)
		_effects.append({
			"node": ring,
			"age": 0.0,
			"delay": w_delay,
			"dur": float(spec["dur"]),
			"mode": "ring",
			"start_scale": float(spec["s0"]),
			"end_scale": float(spec["s1"]),
			"thickness": 0.92,
			"mat": w_mat,
			"base_alpha": w_alpha,
			"base_emit": w_emit,
		})

	_spawn_burst_motes(globe_root, n * (surf_r + 0.5), n, _COL_AQUA_MINT, _COL_SEAFOAM, 12, 4.1, 1.38)


func spawn_path_trail(globe_root: Node3D, path: Array[Vector3], domain: String, col: Color) -> void:
	if not _is_valid_parent(globe_root) or path.is_empty():
		return
	var clean_path: Array[Vector3] = []
	for p_raw: Vector3 in path:
		if _safe_has_dir(p_raw):
			clean_path.append(_safe_unit_dir(p_raw, Vector3.UP))
	if clean_path.is_empty():
		return
	var safe_col: Color = _safe_color(col, _COL_CYAN)
	var lead_col: Color = safe_col.lerp(_COL_SEAFOAM, 0.32)
	var step_count: int = mini(clean_path.size(), 16)
	var end_pos: Vector3 = Vector3.ZERO
	var end_n: Vector3 = Vector3.UP
	var has_valid_dot: bool = false

	for i: int in range(step_count):
		var t: float = float(i) / float(maxi(1, step_count - 1))
		var st: Dictionary = CivGlobeNav.sample_path_state(clean_path, t, domain)
		var raw_pos: Variant = st.get("pos")
		if not (raw_pos is Vector3):
			continue
		var dot_pos: Vector3 = raw_pos as Vector3
		if not dot_pos.is_finite():
			continue
		var dot_col: Color = safe_col.lerp(lead_col, t)
		var emit_e: float = lerpf(1.16, 1.34, t)
		var alpha_e: float = lerpf(0.68, 0.90, t)
		var dot_mat: StandardMaterial3D = _make_vfx_material(dot_col, dot_col, emit_e, alpha_e, false, true)
		var dot_delay: float = t * 0.22
		var dot: MeshInstance3D = _make_sphere(0.135, 14, 10, dot_mat)
		dot.position = dot_pos
		dot.visible = (dot_delay <= 0.0)
		globe_root.add_child(dot)
		_effects.append({
			"node": dot,
			"age": 0.0,
			"delay": dot_delay,
			"dur": 2.25,
			"mode": "trail",
			"start_scale": lerpf(0.72, 1.14, t),
			"phase": t * 5.0,
			"mat": dot_mat,
			"base_alpha": alpha_e,
			"base_emit": emit_e,
		})
		end_pos = dot_pos
		end_n = _safe_unit_dir(dot_pos, end_n)
		has_valid_dot = true

	if not has_valid_dot:
		return

	# Crisp hollow destination waypoint ring
	var dest_mat: StandardMaterial3D = _make_vfx_material(lead_col, lead_col, 1.36, 0.80, false, true)
	var dest_ring: MeshInstance3D = _make_ring(0.62, 0.028, 32, 10, dest_mat)
	dest_ring.position = end_pos
	dest_ring.visible = false
	_align_y_to(dest_ring, end_n)
	globe_root.add_child(dest_ring)
	_effects.append({
		"node": dest_ring,
		"age": 0.0,
		"delay": 0.18,
		"dur": 1.65,
		"mode": "ring",
		"start_scale": 0.45,
		"end_scale": 1.65,
		"thickness": 0.85,
		"mat": dest_mat,
		"base_alpha": 0.80,
		"base_emit": 1.36,
	})


func spawn_trade_route_fx(globe_root: Node3D, from_n: Vector3, to_n: Vector3) -> void:
	if not _is_valid_parent(globe_root):
		return
	if not _safe_has_dir(from_n) or not _safe_has_dir(to_n):
		return
	var a: Vector3 = _safe_unit_dir(from_n, Vector3.UP)
	var b: Vector3 = _safe_unit_dir(to_n, a)
	var steps: int = 16
	for i: int in range(steps):
		var t: float = float(i) / float(steps - 1)
		var n: Vector3 = _safe_slerp_dir(a, b, t)
		var arc_h: float = sin(t * PI)
		var alt: float = CivGlobeNav.GLOBE_RADIUS + 1.15 + arc_h * 1.55
		var is_accent: bool = (i % 4 == 2)
		var bead_col: Color = _COL_AQUA_MINT.lerp(_COL_GOLD, 0.42) if is_accent else _COL_GOLD
		var emit_e: float = 1.24 if is_accent else 1.34
		var bead_mat: StandardMaterial3D = _make_vfx_material(bead_col, _COL_GOLD_PALE if not is_accent else _COL_SEAFOAM, emit_e, 0.88, false, true)
		var dot_delay: float = t * 0.28
		var dot: MeshInstance3D = _make_sphere(0.145, 14, 10, bead_mat)
		dot.position = n * alt
		dot.visible = (dot_delay <= 0.0)
		globe_root.add_child(dot)
		_effects.append({
			"node": dot,
			"age": 0.0,
			"delay": dot_delay,
			"dur": 2.05,
			"mode": "trail",
			"start_scale": lerpf(0.82, 1.18, arc_h),
			"phase": t * 6.0,
			"mat": bead_mat,
			"base_alpha": 0.88,
			"base_emit": emit_e,
		})

	var port_normals: Array[Vector3] = [a, b]
	for port_idx: int in range(port_normals.size()):
		var pn: Vector3 = port_normals[port_idx]
		var port_r: float = _safe_surface_radius(pn)
		var pr_mat: StandardMaterial3D = _make_vfx_material(_COL_GOLD, _COL_GOLD_PALE, 1.32, 0.78, false, true)
		var pr_delay: float = 0.0 if port_idx == 0 else 0.24
		var pr_ring: MeshInstance3D = _make_ring(0.72, 0.030, 32, 10, pr_mat)
		pr_ring.position = pn * (port_r + 0.24)
		pr_ring.visible = (pr_delay <= 0.0)
		_align_y_to(pr_ring, pn)
		globe_root.add_child(pr_ring)
		_effects.append({
			"node": pr_ring,
			"age": 0.0,
			"delay": pr_delay,
			"dur": 1.35,
			"mode": "ring",
			"start_scale": 0.45,
			"end_scale": 1.85,
			"thickness": 0.88,
			"mat": pr_mat,
			"base_alpha": 0.78,
			"base_emit": 1.32,
		})
		_spawn_burst_motes(globe_root, pn * (port_r + 0.6), pn, _COL_GOLD, _COL_GOLD_PALE, 6, 2.7, 0.95)


func spawn_spark_burst(globe_root: Node3D, target_n: Vector3, col: Color, count: int = 8) -> void:
	if not _is_valid_parent(globe_root) or not _safe_has_dir(target_n) or count <= 0:
		return
	var n: Vector3 = _safe_unit_dir(target_n, Vector3.UP)
	var safe_col: Color = _safe_color(col, _COL_GOLD)
	var pos: Vector3 = n * (_safe_surface_radius(n) + 0.48)
	_spawn_burst_motes(globe_root, pos, n, safe_col, safe_col.lerp(Color(0.95, 0.98, 0.94), 0.45), count, 2.9, 0.88)


func spawn_capture_burst(globe_root: Node3D, target_n: Vector3, col: Color) -> void:
	if not _is_valid_parent(globe_root) or not _safe_has_dir(target_n):
		return
	var n: Vector3 = _safe_unit_dir(target_n, Vector3.UP)
	var safe_col: Color = _safe_color(col, _COL_AQUA_MINT)
	var surf_r: float = _safe_surface_radius(n)

	# Primary caller-colored hollow shockwave torus ring
	var ring_mat: StandardMaterial3D = _make_vfx_material(safe_col, safe_col, 1.34, 0.84, false, true)
	var ring: MeshInstance3D = _make_ring(1.0, 0.048, 36, 12, ring_mat)
	ring.position = n * (surf_r + 0.18)
	_align_y_to(ring, n)
	globe_root.add_child(ring)
	_effects.append({
		"node": ring,
		"age": 0.0,
		"dur": 1.18,
		"mode": "ring",
		"start_scale": 0.50,
		"end_scale": 3.55,
		"thickness": 0.95,
		"mat": ring_mat,
		"base_alpha": 0.84,
		"base_emit": 1.34,
	})

	# Bright inner accent ring harmonized toward Seafoam
	var inner_col: Color = safe_col.lerp(_COL_SEAFOAM, 0.42)
	var inner_mat: StandardMaterial3D = _make_vfx_material(inner_col, inner_col, 1.46, 0.86, false, true)
	var ring2: MeshInstance3D = _make_ring(0.85, 0.036, 36, 10, inner_mat)
	ring2.position = n * (surf_r + 0.28)
	ring2.visible = false
	_align_y_to(ring2, n)
	globe_root.add_child(ring2)
	_effects.append({
		"node": ring2,
		"age": 0.0,
		"delay": 0.06,
		"dur": 0.90,
		"mode": "ring",
		"start_scale": 0.35,
		"end_scale": 2.45,
		"thickness": 0.90,
		"mat": inner_mat,
		"base_alpha": 0.86,
		"base_emit": 1.46,
	})

	# Tapered rising celebratory glass pillar
	var pillar_mat: StandardMaterial3D = _make_vfx_material(safe_col, safe_col, 1.22, 0.42, true, true)
	pillar_mat.render_priority = 0
	var pillar: MeshInstance3D = _make_cylinder(0.24, 0.44, 4.2, 20, pillar_mat)
	pillar.position = n * (surf_r + 2.0)
	_align_y_to(pillar, n)
	globe_root.add_child(pillar)
	_effects.append({
		"node": pillar,
		"age": 0.0,
		"dur": 1.28,
		"mode": "pillar",
		"phase": 0.4,
		"mat": pillar_mat,
		"base_alpha": 0.42,
		"base_emit": 1.22,
	})

	# Rising Sovereign-Gold crown halo ring
	var crown_mat: StandardMaterial3D = _make_vfx_material(_COL_GOLD, _COL_GOLD_PALE, 1.30, 0.72, false, true)
	var crown: MeshInstance3D = _make_ring(0.85, 0.032, 32, 10, crown_mat)
	crown.position = n * (surf_r + 0.65)
	crown.visible = false
	_align_y_to(crown, n)
	globe_root.add_child(crown)
	_effects.append({
		"node": crown,
		"age": 0.0,
		"delay": 0.10,
		"dur": 1.22,
		"mode": "ring",
		"start_scale": 0.72,
		"end_scale": 1.92,
		"thickness": 0.85,
		"rise_dir": n,
		"rise_speed": 1.65,
		"mat": crown_mat,
		"base_alpha": 0.72,
		"base_emit": 1.30,
	})

	# Outward celebratory burst motes
	_spawn_burst_motes(globe_root, n * (surf_r + 0.55), n, safe_col, _COL_GOLD_PALE, 14, 3.8, 1.18)


func _spawn_burst_motes(globe_root: Node3D, origin_pos: Vector3, normal_dir: Vector3, col_a: Color, col_b: Color, count: int, speed: float, duration: float) -> void:
	if not _is_valid_parent(globe_root) or count <= 0:
		return
	if not origin_pos.is_finite() or not is_finite(speed) or not is_finite(duration) or duration <= 0.0:
		return
	var safe_speed: float = maxf(0.0, speed)
	var safe_col_a: Color = _safe_color(col_a, Color.WHITE)
	var safe_col_b: Color = _safe_color(col_b, Color.WHITE)
	var n: Vector3 = _safe_unit_dir(normal_dir, Vector3.UP)
	var ref: Vector3 = Vector3.RIGHT if absf(n.dot(Vector3.UP)) > 0.92 else Vector3.UP
	var t1: Vector3 = _safe_unit_dir(ref.cross(n), Vector3.RIGHT)
	var t2: Vector3 = _safe_unit_dir(n.cross(t1), Vector3.FORWARD)
	for i: int in range(count):
		var fi: float = float(i)
		var is_alt: bool = (i % 2 != 0)
		var m_col: Color = safe_col_b if is_alt else safe_col_a
		var emit_e: float = 1.44 if is_alt else 1.28
		var m_alpha: float = 0.92 if is_alt else 0.84
		var m_mat: StandardMaterial3D = _make_vfx_material(m_col, m_col, emit_e, m_alpha, false, true)
		m_mat.render_priority = 2 if is_alt else 1

		var ang: float = fi * TAU / float(maxi(1, count)) + 0.17 * sin(fi * 1.91)
		var spread: float = 0.52 + 0.42 * sin(fi * 2.13)
		var lift: float = 0.48 + 0.46 * cos(fi * 1.70)
		var out_dir: Vector3 = _safe_unit_dir((t1 * cos(ang) + t2 * sin(ang)) * spread + n * lift, n)

		var m: MeshInstance3D = _make_sphere(0.125, 14, 10, m_mat)
		m.position = origin_pos
		globe_root.add_child(m)
		var spd: float = safe_speed * (0.72 + 0.36 * sin(fi * 3.17))
		var mote_dur: float = maxf(0.05, duration * (0.76 + 0.28 * cos(fi * 2.50)))
		_effects.append({
			"node": m,
			"age": 0.0,
			"dur": mote_dur,
			"mode": "mote",
			"vel": out_dir * spd,
			"drag": 1.68,
			"gravity_dir": -n,
			"gravity": 1.85,
			"start_scale": 0.82 + 0.36 * float(i % 2),
			"mat": m_mat,
			"base_alpha": m_alpha,
			"base_emit": emit_e,
		})


static func _make_vfx_material(
	col: Color,
	emit_col: Color,
	emit_energy: float,
	alpha: float = 1.0,
	additive: bool = false,
	soft_depth: bool = true,
	glass_rim: bool = false
) -> StandardMaterial3D:
	var safe_col: Color = _safe_color(col, Color.WHITE)
	var safe_emit_col: Color = _safe_color(emit_col, Color.WHITE)
	var clamped_alpha: float = clampf(_safe_finite(alpha, 1.0), 0.0, 1.0)
	var clamped_emit: float = clampf(_safe_finite(emit_energy, 0.0), 0.0, _PEAK_EMIT_MAX)
	# Keep diffuse albedo subdued and disable specular/ambient so sunlit areas never blow out VFX to white.
	var base_albedo: Color = Color(safe_col.r * 0.28, safe_col.g * 0.28, safe_col.b * 0.28, clamped_alpha)
	var mat: StandardMaterial3D = PartMeshFactory.make_solid_material(base_albedo, 1.0, 0.0, safe_emit_col)
	mat.emission_enabled = true
	mat.emission = safe_emit_col
	mat.emission_energy_multiplier = clamped_emit
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.disable_ambient_light = true
	mat.disable_receive_shadows = true
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	elif soft_depth:
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if glass_rim:
		mat.rim_enabled = true
		mat.rim = 0.45
		mat.rim_tint = 0.35
	return mat


static func _make_ring(outer_radius: float, tube_radius: float, rings: int, ring_segments: int, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	var safe_outer: float = maxf(0.05, _safe_finite(outer_radius, 0.5))
	var safe_tube: float = clampf(_safe_finite(tube_radius, 0.03), 0.004, safe_outer * 0.42)
	tm.outer_radius = safe_outer
	tm.inner_radius = maxf(0.001, safe_outer - safe_tube * 2.0)
	tm.rings = maxi(3, rings)
	tm.ring_segments = maxi(3, ring_segments)
	mi.mesh = tm
	if mat != null and is_instance_valid(mat):
		mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _make_sphere(radius: float, radial_segments: int, rings: int, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	var safe_r: float = maxf(0.01, _safe_finite(radius, 0.1))
	sm.radius = safe_r
	sm.height = safe_r * 2.0
	sm.radial_segments = maxi(4, radial_segments)
	sm.rings = maxi(2, rings)
	mi.mesh = sm
	if mat != null and is_instance_valid(mat):
		mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _make_cylinder(top_r: float, bottom_r: float, height: float, radial_segments: int, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = maxf(0.005, _safe_finite(top_r, 0.05))
	cm.bottom_radius = maxf(0.005, _safe_finite(bottom_r, 0.05))
	cm.height = maxf(0.01, _safe_finite(height, 1.0))
	cm.radial_segments = maxi(3, radial_segments)
	mi.mesh = cm
	if mat != null and is_instance_valid(mat):
		mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _align_y_to(node: Node3D, up_dir: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var up: Vector3 = _safe_unit_dir(up_dir, Vector3.UP)
	var ref: Vector3 = Vector3.RIGHT if absf(up.dot(Vector3.UP)) > 0.92 else Vector3.UP
	var x_ax: Vector3 = _safe_unit_dir(ref.cross(up), Vector3.RIGHT)
	var z_ax: Vector3 = _safe_unit_dir(x_ax.cross(up), Vector3.FORWARD)
	if x_ax.is_finite() and up.is_finite() and z_ax.is_finite():
		node.basis = Basis(x_ax, up, z_ax).orthonormalized()


static func _is_valid_parent(node: Node3D) -> bool:
	return node != null and is_instance_valid(node) and not node.is_queued_for_deletion()


static func _dispose_node(node: Node3D) -> void:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if node.is_inside_tree() or node.get_parent() != null:
		node.queue_free()
	else:
		node.free()


static func _safe_finite(v: float, fallback: float) -> float:
	return v if is_finite(v) else fallback


static func _safe_vec3(v: Vector3, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	return v if v.is_finite() else fallback


static func _safe_has_dir(v: Vector3) -> bool:
	if not v.is_finite():
		return false
	var len_sq: float = v.length_squared()
	return is_finite(len_sq) and len_sq >= 0.0001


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
		var ref: Vector3 = Vector3.RIGHT if absf(a.dot(Vector3.UP)) > 0.92 else Vector3.UP
		var axis_t: Vector3 = _safe_unit_dir(ref.cross(a), Vector3.RIGHT)
		var ang: float = safe_t * PI
		return _safe_unit_dir(a * cos(ang) + axis_t * sin(ang), a)
	return _safe_unit_dir(a.slerp(b, safe_t), a)


static func _safe_color(c: Color, fallback: Color = Color.WHITE) -> Color:
	return Color(
		clampf(c.r, 0.0, 1.0) if is_finite(c.r) else fallback.r,
		clampf(c.g, 0.0, 1.0) if is_finite(c.g) else fallback.g,
		clampf(c.b, 0.0, 1.0) if is_finite(c.b) else fallback.b,
		clampf(c.a, 0.0, 1.0) if is_finite(c.a) else fallback.a
	)


static func _safe_surface_radius(n: Vector3) -> float:
	var r: float = CivGlobeNav.surface_radius_at(n)
	if not is_finite(r) or r <= 0.0:
		return CivGlobeNav.GLOBE_RADIUS
	return r
