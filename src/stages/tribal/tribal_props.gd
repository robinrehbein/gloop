extends RefCounted

const MeshFuse: Script = preload("res://src/visual/mesh_fuse.gd")


# Numeric / Color / Node sanitization helpers for safe prop construction.
static func _safe_float(val: float, fallback: float) -> float:
	return val if is_finite(val) else fallback


static func _safe_pos_float(val: float, fallback: float) -> float:
	return val if (is_finite(val) and val > 0.0) else fallback


static func _safe_non_neg_float(val: float, fallback: float) -> float:
	return val if (is_finite(val) and val >= 0.0) else fallback


static func _safe_color(col: Color, fallback: Color = Color.WHITE) -> Color:
	if is_finite(col.r) and is_finite(col.g) and is_finite(col.b) and is_finite(col.a):
		return col
	return fallback


static func _safe_add_child(parent: Node, child: Node) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	if child == null or not is_instance_valid(child):
		return
	parent.add_child(child)


# Shared clay-toon material helper: matte/satin roughness, soft grazing rim, ACES-safe emission.
static func _make_clay_mat(
	col: Color,
	rough: float = 0.58,
	metal: float = 0.04,
	emit: Color = Color.BLACK,
	emit_energy: float = 0.72,
	rim: float = 0.26,
	rim_tint: float = 0.34
) -> StandardMaterial3D:
	var safe_col: Color = _safe_color(col, Color.WHITE)
	var safe_rough: float = clampf(_safe_float(rough, 0.58), 0.0, 1.0)
	var safe_metal: float = clampf(_safe_float(metal, 0.04), 0.0, 1.0)
	var safe_emit: Color = _safe_color(emit, Color.BLACK)
	var safe_emit_energy: float = _safe_non_neg_float(emit_energy, 0.0)
	var safe_rim: float = clampf(_safe_float(rim, 0.0), 0.0, 1.0)
	var safe_rim_tint: float = clampf(_safe_float(rim_tint, 0.0), 0.0, 1.0)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = safe_col
	m.roughness = safe_rough
	m.metallic = safe_metal
	if safe_col.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if safe_rim > 0.0:
		m.rim_enabled = true
		m.rim = safe_rim
		m.rim_tint = safe_rim_tint
	if safe_emit != Color.BLACK and safe_emit_energy > 0.0:
		m.emission_enabled = true
		m.emission = safe_emit
		m.emission_energy_multiplier = safe_emit_energy
	return m


static func _no_shadow(mi: MeshInstance3D) -> MeshInstance3D:
	if mi == null or not is_instance_valid(mi):
		return mi
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# Safely enhances GLB StandardMaterial3D surfaces with soft clay-toon rim shading
# without mutating shared/cached base or override material resources across instances.
static func _apply_clay_rim_to_glb(
	node: Node,
	rim: float = 0.24,
	rim_tint: float = 0.34,
	rough_target: float = -1.0,
	mat_substr: String = ""
) -> void:
	if node == null or not is_instance_valid(node):
		return
	var safe_rim: float = clampf(_safe_float(rim, 0.24), 0.0, 1.0)
	var safe_rim_tint: float = clampf(_safe_float(rim_tint, 0.34), 0.0, 1.0)
	var safe_rough: float = _safe_float(rough_target, -1.0)
	var needle: String = mat_substr.to_lower()
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and is_instance_valid(mi.mesh):
			for s: int in range(mi.mesh.get_surface_count()):
				var existing_ov: Material = mi.get_surface_override_material(s)
				var has_valid_ov: bool = (existing_ov != null and is_instance_valid(existing_ov))
				var base_mat: Material = existing_ov if has_valid_ov else mi.mesh.surface_get_material(s)
				if base_mat != null and is_instance_valid(base_mat) and base_mat is StandardMaterial3D:
					var std: StandardMaterial3D = base_mat as StandardMaterial3D
					if not needle.is_empty() and not std.resource_name.to_lower().contains(needle):
						continue
					var target: StandardMaterial3D = std.duplicate() as StandardMaterial3D
					if target == null or not is_instance_valid(target):
						continue
					target.rim_enabled = true
					target.rim = safe_rim
					target.rim_tint = safe_rim_tint
					if safe_rough >= 0.0:
						target.roughness = clampf(safe_rough, 0.0, 1.0)
					mi.set_surface_override_material(s, target)
	for ch: Node in node.get_children():
		_apply_clay_rim_to_glb(ch, safe_rim, safe_rim_tint, safe_rough, mat_substr)


# Calibrates hearth GLB emissive warmth so coals & stew glow invitingly below ACES whiteout.
static func _calibrate_hearth_glb(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and is_instance_valid(mi.mesh):
			for s: int in range(mi.mesh.get_surface_count()):
				var existing_ov: Material = mi.get_surface_override_material(s)
				var has_valid_ov: bool = (existing_ov != null and is_instance_valid(existing_ov))
				var base_mat: Material = existing_ov if has_valid_ov else mi.mesh.surface_get_material(s)
				if base_mat != null and is_instance_valid(base_mat) and base_mat is StandardMaterial3D:
					var std: StandardMaterial3D = base_mat as StandardMaterial3D
					var mname: String = std.resource_name.to_lower()
					var target: StandardMaterial3D = std.duplicate() as StandardMaterial3D
					if target == null or not is_instance_valid(target):
						continue
					if mname.contains("ember"):
						target.emission_enabled = true
						if target.emission_texture != null:
							target.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
						target.emission = Color(1.0, 0.48, 0.18)
						target.emission_energy_multiplier = 0.78
						target.roughness = 0.74
					elif mname.contains("stew"):
						target.emission_enabled = true
						if target.emission_texture != null:
							target.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
						target.emission = Color(0.96, 0.62, 0.24)
						target.emission_energy_multiplier = 0.46
						target.roughness = 0.34
						target.rim_enabled = true
						target.rim = 0.28
						target.rim_tint = 0.22
					elif mname.contains("iron"):
						target.roughness = 0.52
						target.rim_enabled = true
						target.rim = 0.28
						target.rim_tint = 0.38
					else:
						target.rim_enabled = true
						target.rim = 0.22
						target.rim_tint = 0.38
					mi.set_surface_override_material(s, target)
	for ch: Node in node.get_children():
		_calibrate_hearth_glb(ch)


# Single-draw-call MultiMesh ring/arc of plump rounded river-stone / clay-pebble accents.
static func _build_pebble_ring(
	radius: float,
	count: int,
	seed_val: int,
	pebble_scale: float = 1.0,
	arc_start: float = 0.0,
	arc_end: float = TAU,
	col_a: Color = Color(0.56, 0.52, 0.46),
	col_b: Color = Color(0.69, 0.62, 0.53)
) -> MultiMeshInstance3D:
	if count <= 0:
		return null
	var safe_radius: float = _safe_non_neg_float(radius, 0.0)
	var safe_scale: float = _safe_pos_float(pebble_scale, 1.0)
	var safe_arc_start: float = _safe_float(arc_start, 0.0)
	var safe_arc_end: float = _safe_float(arc_end, TAU)
	var safe_col_a: Color = _safe_color(col_a, Color(0.56, 0.52, 0.46))
	var safe_col_b: Color = _safe_color(col_b, Color(0.69, 0.62, 0.53))

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var pebble_mesh: SphereMesh = SphereMesh.new()
	pebble_mesh.radius = 0.12 * safe_scale
	pebble_mesh.height = 0.24 * safe_scale
	pebble_mesh.radial_segments = 8
	pebble_mesh.rings = 5

	var pebble_mat: StandardMaterial3D = _make_clay_mat(Color(1.0, 1.0, 1.0), 0.84, 0.02, Color.BLACK, 0.0, 0.20, 0.42)
	pebble_mat.vertex_color_use_as_albedo = true
	pebble_mesh.material = pebble_mat

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = pebble_mesh
	mm.instance_count = count

	var is_full_ring: bool = absf(safe_arc_end - safe_arc_start) >= (TAU - 0.01)
	var denom: float = float(maxi(count, 1)) if is_full_ring else float(maxi(count - 1, 1))
	for i: int in range(count):
		var t: float = float(i) / denom
		var ang: float = lerpf(safe_arc_start, safe_arc_end, t) + rng.randf_range(-0.10, 0.10)
		var r: float = maxf(safe_radius + rng.randf_range(-0.07, 0.09) * safe_scale, 0.0)
		var sx: float = rng.randf_range(0.85, 1.38)
		var sy: float = rng.randf_range(0.34, 0.52)
		var sz: float = rng.randf_range(0.72, 1.24)
		var basis: Basis = Basis.IDENTITY.rotated(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sz))
		var pos: Vector3 = Vector3(cos(ang) * r, 0.022 * safe_scale * sy, sin(ang) * r)
		mm.set_instance_transform(i, Transform3D(basis, pos))
		var c: Color = safe_col_a.lerp(safe_col_b, rng.randf())
		mm.set_instance_color(i, c)

	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "ClayPebbles"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


static func build_hut(roof_col: Color, sc: float = 1.6, kind: String = "main") -> Node3D:
	var hut: Node3D = Node3D.new()
	var safe_roof_col: Color = _safe_color(roof_col, Color(0.82, 0.56, 0.30))
	var safe_sc: float = _safe_pos_float(sc, 1.6)
	var tint: Color = Color(1.0, 1.0, 1.0).lerp(safe_roof_col, 0.42)
	var glb: Node3D = AssetLib.spawn_model("tribal_hut", safe_sc * 0.44, tint)
	if glb != null and is_instance_valid(glb):
		_apply_clay_rim_to_glb(glb, 0.22, 0.36)
		MeshFuse.fuse_model(glb, "hut_" + tint.to_html())
		hut.add_child(glb)
	else:
		var wall_mat: StandardMaterial3D = _make_clay_mat(Color(0.84, 0.72, 0.52), 0.78, 0.02, Color.BLACK, 0.0, 0.22, 0.38)
		var roof_mat: StandardMaterial3D = AssetLib.make_thatch_material(2.5)
		if roof_mat != null and is_instance_valid(roof_mat):
			roof_mat.albedo_color = tint
			roof_mat.rim_enabled = true
			roof_mat.rim = 0.22
			roof_mat.rim_tint = 0.36
		var wall: MeshInstance3D = PartMeshFactory._cylinder(safe_sc * 0.76, safe_sc * 0.92, wall_mat)
		wall.position.y = safe_sc * 0.46
		hut.add_child(wall)
		var roof: MeshInstance3D = PartMeshFactory._cone(safe_sc * 1.04, safe_sc * 1.02, roof_mat)
		roof.position.y = safe_sc * 1.32
		hut.add_child(roof)

	# Welcoming rounded river-stone / clay-pebble threshold arc at hut entrance (+Z)
	var pebble_seed: int = 3100 + kind.hash() % 500
	var stone_arc: MultiMeshInstance3D = _build_pebble_ring(
		safe_sc * 0.78, 6 if safe_sc >= 1.8 else 5, pebble_seed, clampf(safe_sc * 0.62, 0.68, 1.32),
		PI * 0.24, PI * 0.76, Color(0.58, 0.53, 0.46), Color(0.72, 0.64, 0.53)
	)
	_safe_add_child(hut, stone_arc)

	# Tool rack signifier in front of specialized huts
	if kind != "main" and kind != "rival":
		var mount_mat: StandardMaterial3D = _make_clay_mat(Color(0.46, 0.29, 0.15), 0.80, 0.02, Color.BLACK, 0.0, 0.22, 0.36)
		var mount: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.28 * safe_sc * 0.65, 0.08 * safe_sc * 0.65, mount_mat))
		mount.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		mount.position = Vector3(0.0, safe_sc * 1.08, safe_sc * 0.84)
		hut.add_child(mount)
		var rim_mat: StandardMaterial3D = _make_clay_mat(Color(0.74, 0.56, 0.30).lerp(safe_roof_col, 0.28), 0.58, 0.06, Color.BLACK, 0.0, 0.28, 0.30)
		var mount_rim: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.32 * safe_sc * 0.65, 0.045 * safe_sc * 0.65, rim_mat))
		mount_rim.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		mount_rim.position = Vector3(0.0, safe_sc * 1.08, safe_sc * 0.82)
		hut.add_child(mount_rim)

		var rack: Node3D = build_tool_mesh(kind)
		if rack != null and is_instance_valid(rack):
			rack.scale = Vector3.ONE * 1.35
			rack.position = Vector3(0.0, safe_sc * 1.05, safe_sc * 0.92)
			hut.add_child(rack)

	return hut


static func build_tool_mesh(tool_id: String) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Tool_%s" % tool_id
	var wood_mat: StandardMaterial3D = _make_clay_mat(Color(0.50, 0.32, 0.16), 0.78, 0.02, Color.BLACK, 0.0, 0.26, 0.38)
	var stone_mat: StandardMaterial3D = _make_clay_mat(Color(0.72, 0.74, 0.78), 0.42, 0.22, Color.BLACK, 0.0, 0.34, 0.30)
	var gold_mat: StandardMaterial3D = _make_clay_mat(Color(0.95, 0.76, 0.26), 0.28, 0.36, Color(0.45, 0.32, 0.06), 0.24, 0.36, 0.22)
	var red_mat: StandardMaterial3D = _make_clay_mat(Color(0.90, 0.28, 0.23), 0.56, 0.02, Color.BLACK, 0.0, 0.28, 0.32)
	var teal_mat: StandardMaterial3D = _make_clay_mat(Color(0.24, 0.82, 0.74), 0.36, 0.06, Color.BLACK, 0.0, 0.34, 0.24)
	var cord_mat: StandardMaterial3D = _make_clay_mat(Color(0.88, 0.78, 0.56), 0.76, 0.0, Color.BLACK, 0.0, 0.22, 0.38)

	match tool_id:
		"axe":
			var handle: MeshInstance3D = PartMeshFactory._cylinder(0.045, 0.95, wood_mat)
			handle.position.y = 0.35
			root.add_child(handle)
			var pommel: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.062, gold_mat))
			pommel.position.y = -0.10
			root.add_child(pommel)
			var blade: MeshInstance3D = PartMeshFactory._box(Vector3(0.36, 0.22, 0.08), stone_mat)
			blade.position = Vector3(0.14, 0.72, 0.0)
			root.add_child(blade)
			var edge: MeshInstance3D = _no_shadow(PartMeshFactory._box(Vector3(0.06, 0.24, 0.09), _make_clay_mat(Color(0.86, 0.88, 0.90), 0.30, 0.32, Color.BLACK, 0.0, 0.38, 0.22)))
			edge.position = Vector3(0.31, 0.72, 0.0)
			root.add_child(edge)
			var tie: MeshInstance3D = _no_shadow(PartMeshFactory._box(Vector3(0.14, 0.14, 0.12), red_mat))
			tie.position = Vector3(0.0, 0.72, 0.0)
			root.add_child(tie)
		"spear":
			var shaft: MeshInstance3D = PartMeshFactory._cylinder(0.036, 1.45, wood_mat)
			shaft.position.y = 0.55
			root.add_child(shaft)
			var butt: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.046, 0.10, cord_mat))
			butt.position.y = -0.14
			root.add_child(butt)
			var tip: MeshInstance3D = PartMeshFactory._cone(0.11, 0.36, stone_mat)
			tip.position.y = 1.42
			root.add_child(tip)
			var collar: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.056, 0.09, cord_mat))
			collar.position.y = 1.24
			root.add_child(collar)
			var plume: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.09, red_mat))
			plume.position = Vector3(0.0, 1.15, 0.0)
			root.add_child(plume)
		"torch":
			var stick: MeshInstance3D = PartMeshFactory._cylinder(0.05, 0.95, wood_mat)
			stick.position.y = 0.35
			root.add_child(stick)
			var bowl: MeshInstance3D = PartMeshFactory._cylinder(0.12, 0.16, stone_mat)
			bowl.position.y = 0.82
			root.add_child(bowl)
			var wrap: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.135, 0.055, cord_mat))
			wrap.position.y = 0.79
			root.add_child(wrap)
			var flame_mat: StandardMaterial3D = _make_clay_mat(
				Color(1.0, 0.50, 0.12, 0.92), 0.22, 0.0, Color(1.0, 0.40, 0.08), 0.96, 0.32, 0.18
			)
			var flame: MeshInstance3D = _no_shadow(PartMeshFactory._cone(0.14, 0.36, flame_mat))
			flame.name = "TorchFlame"
			flame.position.y = 1.06
			var core_mat: StandardMaterial3D = _make_clay_mat(
				Color(1.0, 0.78, 0.26, 0.94), 0.18, 0.0, Color(1.0, 0.66, 0.20), 1.06, 0.20, 0.15
			)
			var core: MeshInstance3D = _no_shadow(PartMeshFactory._cone(0.075, 0.22, core_mat))
			core.position.y = -0.04
			flame.add_child(core)
			root.add_child(flame)
		"horn":
			var body: MeshInstance3D = PartMeshFactory._cone(0.18, 0.68, gold_mat)
			body.rotation_degrees = Vector3(0.0, 0.0, -75.0)
			body.position = Vector3(0.18, 0.32, 0.18)
			root.add_child(body)
			var band: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.12, 0.055, red_mat))
			band.rotation_degrees = Vector3(0.0, 0.0, -75.0)
			band.position = Vector3(0.24, 0.335, 0.18)
			root.add_child(band)
			var bell: MeshInstance3D = PartMeshFactory._cylinder(0.19, 0.08, teal_mat)
			bell.rotation_degrees = Vector3(0.0, 0.0, -75.0)
			bell.position = Vector3(0.46, 0.39, 0.18)
			root.add_child(bell)
			var lip: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.21, 0.04, gold_mat))
			lip.rotation_degrees = Vector3(0.0, 0.0, -75.0)
			lip.position = Vector3(0.50, 0.40, 0.18)
			root.add_child(lip)
		"maraca":
			var grip: MeshInstance3D = PartMeshFactory._cylinder(0.035, 0.36, wood_mat)
			grip.position.y = 0.18
			root.add_child(grip)
			var pommel: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.052, red_mat))
			pommel.position.y = 0.01
			root.add_child(pommel)
			var gourd: MeshInstance3D = PartMeshFactory._sphere(0.17, gold_mat)
			gourd.position.y = 0.46
			root.add_child(gourd)
			var band: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.18, 0.06, teal_mat))
			band.position.y = 0.46
			root.add_child(band)
			var finial: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.055, red_mat))
			finial.position.y = 0.63
			root.add_child(finial)
		"drum":
			var shell: MeshInstance3D = PartMeshFactory._cylinder(0.24, 0.34, wood_mat)
			shell.position = Vector3(0.0, 0.25, 0.26)
			root.add_child(shell)
			var base_rim: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.25, 0.045, cord_mat))
			base_rim.position = Vector3(0.0, 0.11, 0.26)
			root.add_child(base_rim)
			var head_mat: StandardMaterial3D = _make_clay_mat(Color(0.95, 0.89, 0.74), 0.66, 0.0, Color.BLACK, 0.0, 0.24, 0.36)
			var head: MeshInstance3D = PartMeshFactory._cylinder(0.23, 0.04, head_mat)
			head.position = Vector3(0.0, 0.43, 0.26)
			root.add_child(head)
			var rim: MeshInstance3D = PartMeshFactory._cylinder(0.25, 0.05, red_mat)
			rim.position = Vector3(0.0, 0.38, 0.26)
			root.add_child(rim)
			for li: int in range(4):
				var la: float = float(li) * TAU / 4.0 + 0.4
				var lug: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.018, 0.24, cord_mat))
				lug.position = Vector3(cos(la) * 0.245, 0.245, 0.26 + sin(la) * 0.245)
				root.add_child(lug)
		_:
			root.add_child(PartMeshFactory._sphere(0.14, gold_mat))
	return root


static func build_totem_base() -> Node3D:
	var base: Node3D = Node3D.new()
	base.name = "TotemBase"
	var glb: Node3D = AssetLib.spawn_model("totem_base", 0.84)
	if glb != null and is_instance_valid(glb):
		_apply_clay_rim_to_glb(glb, 0.25, 0.34)
		MeshFuse.fuse_model(glb, "totem_base")
		glb.position.y = -0.02
		base.add_child(glb)
	else:
		var stone_mat: StandardMaterial3D = _make_clay_mat(Color(0.46, 0.44, 0.40), 0.85, 0.02, Color.BLACK, 0.0, 0.24, 0.36)
		var ped: MeshInstance3D = PartMeshFactory._cylinder(0.88, 0.42, stone_mat)
		ped.position.y = 0.21
		base.add_child(ped)
		var ring: MeshInstance3D = PartMeshFactory._cylinder(0.68, 0.22, _make_clay_mat(Color(0.58, 0.44, 0.26), 0.75, 0.02, Color.BLACK, 0.0, 0.24, 0.36))
		ring.position.y = 0.50
		base.add_child(ring)

	# Single-draw-call rounded stone collar grounding the totem monument
	var pebbles: MultiMeshInstance3D = _build_pebble_ring(
		0.94, 9, 7711, 0.94, 0.0, TAU,
		Color(0.54, 0.51, 0.46), Color(0.68, 0.62, 0.54)
	)
	_safe_add_child(base, pebbles)
	return base


static func build_totem_segment(outcome: String, tribe_color: Color) -> Node3D:
	var seg: Node3D = Node3D.new()
	var safe_tribe_color: Color = _safe_color(tribe_color, Color.WHITE)
	var is_ally: bool = (outcome == "allied" or outcome == "ally")
	var carving: Node3D = AssetLib.spawn_model("totem_carving", 0.96)
	if carving != null and is_instance_valid(carving):
		var wood_tint: Color = Color(0.92, 0.96, 0.90).lerp(safe_tribe_color, 0.24) if is_ally else Color(0.96, 0.84, 0.80).lerp(safe_tribe_color, 0.30)
		AssetLib.tint_material_by_name(carving, "TotemCedar", wood_tint)
		_apply_clay_rim_to_glb(carving, 0.26, 0.30)
		MeshFuse.fuse_model(carving, "totem_" + wood_tint.to_html())
		seg.add_child(carving)
	else:
		var wood_col: Color = Color(0.52, 0.36, 0.22).lerp(safe_tribe_color, 0.28)
		var wood_mat: StandardMaterial3D = _make_clay_mat(wood_col, 0.68, 0.02, Color.BLACK, 0.0, 0.26, 0.32)
		var core: MeshInstance3D = PartMeshFactory._cylinder(0.46, 0.92, wood_mat)
		core.position.y = 0.46
		seg.add_child(core)

	if is_ally:
		# Peaceful carved feathered wings + layered gold crest + smiling eyes + collar ring
		var wing_mat: StandardMaterial3D = _make_clay_mat(
			Color(0.30, 0.86, 0.56).lerp(safe_tribe_color, 0.35), 0.44, 0.08, Color(0.18, 0.52, 0.32), 0.40, 0.34, 0.24
		)
		var gold_mat: StandardMaterial3D = _make_clay_mat(
			Color(0.98, 0.82, 0.30), 0.28, 0.32, Color(0.62, 0.46, 0.10), 0.42, 0.36, 0.20
		)
		var collar: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.49, 0.075, gold_mat))
		collar.position.y = 0.05
		seg.add_child(collar)
		for side: float in [-1.0, 1.0]:
			var wing: MeshInstance3D = PartMeshFactory._box(Vector3(0.68, 0.36, 0.12), wing_mat)
			wing.position = Vector3(side * 0.72, 0.50, -0.02)
			wing.rotation_degrees = Vector3(0.0, 0.0, side * 14.0)
			seg.add_child(wing)
			var feather_trim: MeshInstance3D = _no_shadow(PartMeshFactory._box(Vector3(0.62, 0.07, 0.14), gold_mat))
			feather_trim.position = Vector3(side * 0.70, 0.65, -0.02)
			feather_trim.rotation_degrees = Vector3(0.0, 0.0, side * 14.0)
			seg.add_child(feather_trim)
			var eye: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.09, gold_mat))
			eye.position = Vector3(side * 0.19, 0.59, 0.45)
			seg.add_child(eye)
			var cheek: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.052, wing_mat))
			cheek.position = Vector3(side * 0.28, 0.46, 0.43)
			seg.add_child(cheek)
		var crown: MeshInstance3D = PartMeshFactory._cylinder(0.50, 0.10, gold_mat)
		crown.position.y = 0.92
		seg.add_child(crown)
	else:
		# Fierce conquered warrior mask: curved horns + collar bands + warm ember war-paint
		var horn_mat: StandardMaterial3D = _make_clay_mat(Color(0.92, 0.86, 0.72), 0.42, 0.02, Color.BLACK, 0.0, 0.30, 0.32)
		var iron_mat: StandardMaterial3D = _make_clay_mat(Color(0.32, 0.28, 0.26), 0.52, 0.28, Color.BLACK, 0.0, 0.28, 0.36)
		var war_mat: StandardMaterial3D = _make_clay_mat(
			Color(0.94, 0.28, 0.22).lerp(safe_tribe_color, 0.30), 0.38, 0.10, Color(0.68, 0.16, 0.10), 0.58, 0.32, 0.24
		)
		var collar: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.49, 0.075, iron_mat))
		collar.position.y = 0.05
		seg.add_child(collar)
		for side: float in [-1.0, 1.0]:
			var horn: MeshInstance3D = PartMeshFactory._cone(0.14, 0.58, horn_mat)
			horn.position = Vector3(side * 0.58, 0.74, 0.04)
			horn.rotation_degrees = Vector3(0.0, 0.0, -side * 52.0)
			seg.add_child(horn)
			var h_band: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.135, 0.065, iron_mat))
			h_band.position = Vector3(side * 0.44, 0.62, 0.04)
			h_band.rotation_degrees = Vector3(0.0, 0.0, -side * 52.0)
			seg.add_child(h_band)
			var eye: MeshInstance3D = _no_shadow(PartMeshFactory._box(Vector3(0.16, 0.09, 0.12), war_mat))
			eye.position = Vector3(side * 0.19, 0.59, 0.46)
			eye.rotation_degrees = Vector3(0.0, 0.0, -side * 18.0)
			seg.add_child(eye)
			var stripe: MeshInstance3D = _no_shadow(PartMeshFactory._box(Vector3(0.12, 0.05, 0.08), war_mat))
			stripe.position = Vector3(side * 0.25, 0.44, 0.44)
			stripe.rotation_degrees = Vector3(0.0, 0.0, side * 12.0)
			seg.add_child(stripe)
		var brow: MeshInstance3D = _no_shadow(PartMeshFactory._box(Vector3(0.54, 0.11, 0.14), war_mat))
		brow.position = Vector3(0.0, 0.74, 0.45)
		seg.add_child(brow)

	return seg


static func build_campfire(sc: float = 1.08, light_energy: float = 1.65, light_range: float = 11.0) -> Dictionary:
	var safe_sc: float = _safe_pos_float(sc, 1.08)
	var safe_light_energy: float = clampf(_safe_non_neg_float(light_energy, 1.65), 0.0, 2.4)
	var safe_light_range: float = _safe_pos_float(light_range, 11.0)
	var root: Node3D = Node3D.new()
	root.name = "Campfire"
	var has_cauldron: bool = false
	var hearth_glb: Node3D = AssetLib.spawn_model("cauldron_hearth", safe_sc)
	if hearth_glb != null and is_instance_valid(hearth_glb):
		has_cauldron = true
		_calibrate_hearth_glb(hearth_glb)
		MeshFuse.fuse_model(hearth_glb, "hearth")
		root.add_child(hearth_glb)
	else:
		var pit_glb: Node3D = AssetLib.spawn_model("campfire_pit", safe_sc * 1.06)
		if pit_glb != null and is_instance_valid(pit_glb):
			_apply_clay_rim_to_glb(pit_glb, 0.24, 0.36)
			root.add_child(pit_glb)
		else:
			var stone_mat: StandardMaterial3D = _make_clay_mat(Color(0.50, 0.49, 0.46), 0.85, 0.02, Color.BLACK, 0.0, 0.22, 0.36)
			var log_mat: StandardMaterial3D = _make_clay_mat(Color(0.38, 0.22, 0.11), 0.88, 0.0, Color.BLACK, 0.0, 0.20, 0.40)
			for i: int in range(8):
				var a: float = float(i) * TAU / 8.0
				var st: MeshInstance3D = PartMeshFactory._sphere(0.22 * safe_sc, stone_mat)
				st.position = Vector3(cos(a) * 0.85 * safe_sc, 0.14 * safe_sc, sin(a) * 0.85 * safe_sc)
				root.add_child(st)
			for i: int in range(3):
				var lg: MeshInstance3D = PartMeshFactory._cylinder(0.10 * safe_sc, 1.15 * safe_sc, log_mat)
				lg.position = Vector3(0.0, 0.20 * safe_sc, 0.0)
				lg.rotation_degrees = Vector3(72.0, float(i) * 60.0, 0.0)
				root.add_child(lg)

	# Subtle rounded river-stone / clay-pebble accent ring framing the hearth footprint (1 draw call)
	var ring_r: float = (1.12 if has_cauldron else 1.02) * safe_sc
	_safe_add_child(root, _build_pebble_ring(
		ring_r, 10, 4407, safe_sc * 0.90, 0.0, TAU,
		Color(0.52, 0.48, 0.43), Color(0.67, 0.60, 0.50)
	))

	# Warm low coal bed under flame — calibrated well below ACES pure-white bloom
	var coal_mat: StandardMaterial3D = _make_clay_mat(
		Color(0.32, 0.14, 0.07), 0.86, 0.0, Color(0.95, 0.34, 0.08), 0.70, 0.18, 0.25
	)
	var coal_bed: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(
		(0.36 if has_cauldron else 0.50) * safe_sc, 0.05 * safe_sc, coal_mat
	))
	coal_bed.position.y = (0.08 if has_cauldron else 0.14) * safe_sc
	root.add_child(coal_bed)

	# Layered flame: juicy tangerine-amber outer cone + cozy golden inner core (no whiteout bloom)
	var flame_mat: StandardMaterial3D = _make_clay_mat(
		Color(1.0, 0.50, 0.12, 0.88), 0.22, 0.0, Color(1.0, 0.40, 0.08), 0.98, 0.34, 0.16
	)
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var flame_r: float = (0.34 if has_cauldron else 0.48) * safe_sc
	var flame_h: float = (0.64 if has_cauldron else 1.15) * safe_sc
	var flame: MeshInstance3D = _no_shadow(PartMeshFactory._cone(flame_r, flame_h, flame_mat))
	flame.name = "Flame"
	flame.position.y = (0.42 if has_cauldron else 0.70) * safe_sc

	var core_mat: StandardMaterial3D = _make_clay_mat(
		Color(1.0, 0.78, 0.28, 0.92), 0.18, 0.0, Color(1.0, 0.66, 0.20), 1.08, 0.22, 0.15
	)
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var flame_core: MeshInstance3D = _no_shadow(PartMeshFactory._cone(flame_r * 0.54, flame_h * 0.62, core_mat))
	flame_core.name = "FlameCore"
	flame_core.position.y = -flame_h * 0.14
	flame.add_child(flame_core)
	root.add_child(flame)

	var light: OmniLight3D = OmniLight3D.new()
	light.light_color = Color(1.0, 0.68, 0.32)
	light.light_energy = safe_light_energy
	light.omni_range = safe_light_range
	light.position.y = (0.95 if has_cauldron else 1.40) * safe_sc
	root.add_child(light)

	# Gentle rising smoke wisps above the bubbling cauldron
	var smoke_nodes: Array[Dictionary] = []
	var smoke_base_y: float = (1.58 if has_cauldron else 1.35) * safe_sc
	for si: int in range(4):
		var sm_mat: StandardMaterial3D = StandardMaterial3D.new()
		sm_mat.albedo_color = Color(0.94, 0.90, 0.84, 0.26)
		sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm_mat.roughness = 0.95
		sm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var puff: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.24 * safe_sc, sm_mat))
		puff.position = Vector3(0.0, smoke_base_y + float(si) * 0.48 * safe_sc, 0.0)
		root.add_child(puff)
		smoke_nodes.append({
			"node": puff,
			"mat": sm_mat,
			"phase": float(si) / 4.0,
			"base_y": smoke_base_y,
			"scale": safe_sc,
		})

	return {"root": root, "flame": flame, "light": light, "smoke": smoke_nodes, "base_energy": safe_light_energy}


static func build_tribal_banner(tribe_color: Color, sc: float = 1.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "TribalBanner"
	var safe_color: Color = _safe_color(tribe_color, Color.WHITE)
	var safe_sc: float = _safe_pos_float(sc, 1.0)
	var glb: Node3D = AssetLib.spawn_model("tribal_banner", safe_sc)
	if glb != null and is_instance_valid(glb):
		AssetLib.tint_material_by_name(glb, "BannerCloth", safe_color)
		_apply_clay_rim_to_glb(glb, 0.28, 0.28)
		MeshFuse.fuse_model(glb, "banner_" + safe_color.to_html())
		root.add_child(glb)
		_safe_add_child(root, _build_pebble_ring(
			0.32 * safe_sc, 5, 5103, safe_sc * 0.56, 0.0, TAU,
			Color(0.55, 0.51, 0.46), Color(0.68, 0.62, 0.54)
		))
		return root

	var wood_mat: StandardMaterial3D = _make_clay_mat(Color(0.46, 0.30, 0.16), 0.80, 0.02, Color.BLACK, 0.0, 0.24, 0.36)
	var cloth_mat: StandardMaterial3D = _make_clay_mat(safe_color, 0.72, 0.0, Color.BLACK, 0.0, 0.30, 0.26)
	var gold_mat: StandardMaterial3D = _make_clay_mat(Color(0.94, 0.76, 0.28), 0.30, 0.32, Color.BLACK, 0.0, 0.34, 0.22)
	var pole: MeshInstance3D = PartMeshFactory._cylinder(0.08 * safe_sc, 3.2 * safe_sc, wood_mat)
	pole.position.y = 1.6 * safe_sc
	root.add_child(pole)
	var finial: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.13 * safe_sc, gold_mat))
	finial.position.y = 3.24 * safe_sc
	root.add_child(finial)
	var bar: MeshInstance3D = PartMeshFactory._cylinder(0.05 * safe_sc, 1.1 * safe_sc, wood_mat)
	bar.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	bar.position = Vector3(0.0, 2.75 * safe_sc, 0.0)
	root.add_child(bar)
	var cloth: MeshInstance3D = PartMeshFactory._box(Vector3(0.92 * safe_sc, 1.55 * safe_sc, 0.05 * safe_sc), cloth_mat)
	cloth.position = Vector3(0.0, 1.95 * safe_sc, 0.05 * safe_sc)
	root.add_child(cloth)
	var trim: MeshInstance3D = _no_shadow(PartMeshFactory._box(Vector3(0.94 * safe_sc, 0.12 * safe_sc, 0.065 * safe_sc), gold_mat))
	trim.position = Vector3(0.0, 1.24 * safe_sc, 0.05 * safe_sc)
	root.add_child(trim)
	_safe_add_child(root, _build_pebble_ring(
		0.32 * safe_sc, 5, 5103, safe_sc * 0.56, 0.0, TAU,
		Color(0.55, 0.51, 0.46), Color(0.68, 0.62, 0.54)
	))
	return root


static func build_drying_rack(sc: float = 1.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "DryingRack"
	var safe_sc: float = _safe_pos_float(sc, 1.0)
	var glb: Node3D = AssetLib.spawn_model("drying_rack", safe_sc)
	if glb != null and is_instance_valid(glb):
		_apply_clay_rim_to_glb(glb, 0.25, 0.34)
		_apply_clay_rim_to_glb(glb, 0.34, 0.24, 0.40, "fish")
		MeshFuse.fuse_model(glb, "drying_rack")
		root.add_child(glb)
		return root

	var wood_mat: StandardMaterial3D = _make_clay_mat(Color(0.50, 0.33, 0.17), 0.84, 0.02, Color.BLACK, 0.0, 0.24, 0.36)
	var rope_mat: StandardMaterial3D = _make_clay_mat(Color(0.84, 0.72, 0.48), 0.86, 0.0, Color.BLACK, 0.0, 0.20, 0.40)
	var bar: MeshInstance3D = PartMeshFactory._cylinder(0.06 * safe_sc, 2.0 * safe_sc, wood_mat)
	bar.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	bar.position.y = 1.55 * safe_sc
	root.add_child(bar)
	for sx: float in [-0.9, 0.9]:
		var leg: MeshInstance3D = PartMeshFactory._cylinder(0.06 * safe_sc, 1.75 * safe_sc, wood_mat)
		leg.position = Vector3(sx * safe_sc, 0.82 * safe_sc, 0.0)
		root.add_child(leg)
		var lashing: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.085 * safe_sc, rope_mat))
		lashing.position = Vector3(sx * safe_sc, 1.55 * safe_sc, 0.0)
		root.add_child(lashing)
	return root


static func build_wood_boat(sc: float = 1.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "WoodBoat"
	var safe_sc: float = _safe_pos_float(sc, 1.0)
	var glb: Node3D = AssetLib.spawn_model("wood_boat", safe_sc)
	if glb != null and is_instance_valid(glb):
		# The two loose paint panels on the hull look like missing texture, so they go.
		for part: Node in glb.find_children("BoatBand_*", "MeshInstance3D", true, false):
			part.free()
		_apply_clay_rim_to_glb(glb, 0.26, 0.34)
		MeshFuse.fuse_model(glb, "boat")
		root.add_child(glb)
		return root

	var hull_mat: StandardMaterial3D = _make_clay_mat(Color(0.48, 0.30, 0.14), 0.78, 0.02, Color.BLACK, 0.0, 0.26, 0.34)
	var hull: MeshInstance3D = PartMeshFactory._box(Vector3(0.95 * safe_sc, 0.42 * safe_sc, 3.0 * safe_sc), hull_mat)
	hull.position.y = 0.21 * safe_sc
	root.add_child(hull)
	return root


static func build_jumping_fish(sc: float = 1.0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "JumpingFish"
	var safe_sc: float = _safe_pos_float(sc, 1.0)
	var glb: Node3D = AssetLib.spawn_model("jumping_fish", safe_sc)
	if glb != null and is_instance_valid(glb):
		_apply_clay_rim_to_glb(glb, 0.42, 0.20, 0.24)
		MeshFuse.fuse_model(glb, "fish")
		root.add_child(glb)
		return root

	var fish_mat: StandardMaterial3D = _make_clay_mat(
		Color(0.32, 0.88, 0.94), 0.22, 0.38, Color(0.10, 0.36, 0.42), 0.48, 0.42, 0.18
	)
	var body: MeshInstance3D = PartMeshFactory._sphere(0.24 * safe_sc, fish_mat)
	body.scale = Vector3(0.55, 0.75, 1.8)
	root.add_child(body)
	var tail: MeshInstance3D = PartMeshFactory._cone(0.18 * safe_sc, 0.30 * safe_sc, fish_mat)
	tail.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	tail.position = Vector3(0.0, 0.0, -0.42 * safe_sc)
	root.add_child(tail)
	return root


static func build_food_bundle(kind: String = "berry") -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "FoodBundle"
	if kind == "fish":
		var fish_mat: StandardMaterial3D = _make_clay_mat(
			Color(0.38, 0.86, 0.92), 0.24, 0.30, Color(0.10, 0.28, 0.34), 0.36, 0.38, 0.20
		)
		var fbody: MeshInstance3D = PartMeshFactory._sphere(0.20, fish_mat)
		fbody.scale = Vector3(0.55, 0.75, 1.55)
		root.add_child(fbody)
		var ftail: MeshInstance3D = PartMeshFactory._cone(0.13, 0.22, fish_mat)
		ftail.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		ftail.position = Vector3(0.0, 0.0, -0.34)
		root.add_child(ftail)
	elif kind == "meat":
		var meat_mat: StandardMaterial3D = _make_clay_mat(Color(0.84, 0.34, 0.24), 0.42, 0.02, Color.BLACK, 0.0, 0.30, 0.28)
		var bone_mat: StandardMaterial3D = _make_clay_mat(Color(0.95, 0.92, 0.84), 0.52, 0.0, Color.BLACK, 0.0, 0.26, 0.34)
		var chunk: MeshInstance3D = PartMeshFactory._sphere(0.22, meat_mat)
		chunk.scale = Vector3(1.15, 0.85, 0.85)
		root.add_child(chunk)
		var bone: MeshInstance3D = PartMeshFactory._cylinder(0.045, 0.56, bone_mat)
		bone.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		root.add_child(bone)
	else:
		var wrap_mat: StandardMaterial3D = _make_clay_mat(Color(0.42, 0.72, 0.32), 0.78, 0.0, Color.BLACK, 0.0, 0.24, 0.36)
		var wrap: MeshInstance3D = PartMeshFactory._cylinder(0.22, 0.14, wrap_mat)
		wrap.position.y = -0.04
		root.add_child(wrap)
		var b_cols: Array[Color] = [
			Color(0.96, 0.28, 0.42),
			Color(0.98, 0.74, 0.22),
			Color(0.76, 0.32, 0.92),
		]
		for bi: int in range(3):
			var ba: float = float(bi) * TAU / 3.0
			var berry: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.13, _make_clay_mat(b_cols[bi], 0.28, 0.02, Color.BLACK, 0.0, 0.36, 0.22)))
			berry.position = Vector3(cos(ba) * 0.12, 0.10, sin(ba) * 0.12)
			root.add_child(berry)
	return root


static func build_foliage_cluster(kind: String, sc: float = 1.0) -> Node3D:
	var root: Node3D = Node3D.new()
	var safe_sc: float = _safe_pos_float(sc, 1.0)
	var model_name: String = "flower_cluster" if kind == "flower" else "fern_tuft"
	var glb: Node3D = AssetLib.spawn_model(model_name, safe_sc)
	if glb != null and is_instance_valid(glb):
		_apply_clay_rim_to_glb(glb, 0.24, 0.38)
		root.add_child(glb)
		return root
	if kind == "flower":
		var stem_mat: StandardMaterial3D = _make_clay_mat(Color(0.24, 0.68, 0.28), 0.80, 0.0, Color.BLACK, 0.0, 0.22, 0.38)
		var petal_cols: Array[Color] = [Color(0.98, 0.82, 0.24), Color(0.98, 0.46, 0.62), Color(0.98, 0.98, 0.92)]
		for fi: int in range(3):
			var fa: float = float(fi) * TAU / 3.0
			var off: Vector3 = Vector3(cos(fa) * 0.22 * safe_sc, 0.0, sin(fa) * 0.22 * safe_sc)
			var st: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.03 * safe_sc, 0.32 * safe_sc, stem_mat))
			st.position = off + Vector3(0.0, 0.16 * safe_sc, 0.0)
			root.add_child(st)
			var fl: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.11 * safe_sc, _make_clay_mat(petal_cols[fi], 0.46, 0.0, Color.BLACK, 0.0, 0.32, 0.26)))
			fl.position = off + Vector3(0.0, 0.34 * safe_sc, 0.0)
			root.add_child(fl)
	else:
		var fern_mat: StandardMaterial3D = _make_clay_mat(Color(0.22, 0.64, 0.28), 0.78, 0.0, Color.BLACK, 0.0, 0.24, 0.38)
		for li: int in range(4):
			var la: float = float(li) * TAU / 4.0
			var leaf: MeshInstance3D = _no_shadow(PartMeshFactory._box(Vector3(0.16 * safe_sc, 0.04 * safe_sc, 0.62 * safe_sc), fern_mat))
			leaf.position = Vector3(cos(la) * 0.26 * safe_sc, 0.16 * safe_sc, sin(la) * 0.26 * safe_sc)
			leaf.rotation = Vector3(-0.35, -la + PI * 0.5, 0.0)
			root.add_child(leaf)
	return root


static func build_effect_ring(color: Color, inner_r: float = 0.45, outer_r: float = 0.62, emission_energy: float = 1.2) -> MeshInstance3D:
	var safe_col: Color = _safe_color(color, Color.WHITE)
	var safe_inner_r: float = _safe_pos_float(inner_r, 0.45)
	var safe_outer_r: float = _safe_pos_float(outer_r, 0.62)
	if safe_outer_r <= safe_inner_r:
		safe_outer_r = safe_inner_r + 0.05
	var safe_emit_energy: float = clampf(_safe_non_neg_float(emission_energy, 1.2), 0.0, 2.0)
	var mi: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = safe_inner_r
	tm.outer_radius = safe_outer_r
	tm.rings = 24
	tm.ring_segments = 8
	mi.mesh = tm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = safe_col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = safe_emit_energy > 0.0
	mat.emission = Color(safe_col.r, safe_col.g, safe_col.b)
	mat.emission_energy_multiplier = safe_emit_energy
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = mat
	return mi


static func build_swing_arc(color: Color) -> MeshInstance3D:
	var safe_col: Color = _safe_color(color, Color.WHITE)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 12
	var r_in: float = 0.68
	var r_out: float = 1.18
	for i: int in range(segs):
		var t0: float = float(i) / float(segs)
		var t1: float = float(i + 1) / float(segs)
		var a0: float = lerpf(-1.05, 1.05, t0)
		var a1: float = lerpf(-1.05, 1.05, t1)
		var w0: float = sin(t0 * PI)
		var w1: float = sin(t1 * PI)
		var ri0: float = lerpf(r_out, r_in, w0)
		var ri1: float = lerpf(r_out, r_in, w1)
		var p00: Vector3 = Vector3(sin(a0) * ri0, 0.0, cos(a0) * ri0)
		var p01: Vector3 = Vector3(sin(a0) * r_out, 0.0, cos(a0) * r_out)
		var p10: Vector3 = Vector3(sin(a1) * ri1, 0.0, cos(a1) * ri1)
		var p11: Vector3 = Vector3(sin(a1) * r_out, 0.0, cos(a1) * r_out)
		st.add_vertex(p00)
		st.add_vertex(p01)
		st.add_vertex(p11)
		st.add_vertex(p00)
		st.add_vertex(p11)
		st.add_vertex(p10)
	st.generate_normals()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = safe_col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = mat
	return mi


static func build_food_pile() -> Node3D:
	var pile: Node3D = Node3D.new()
	pile.name = "FoodPile"
	var mat_base: StandardMaterial3D = _make_clay_mat(Color(0.76, 0.62, 0.34), 0.85, 0.0, Color.BLACK, 0.0, 0.22, 0.38)
	var mat_rim: StandardMaterial3D = _make_clay_mat(Color(0.62, 0.46, 0.24), 0.82, 0.0, Color.BLACK, 0.0, 0.24, 0.36)
	var pad: MeshInstance3D = PartMeshFactory._cylinder(1.15, 0.12, mat_base)
	pad.position.y = 0.06
	pile.add_child(pad)
	var rim: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(1.22, 0.06, mat_rim))
	rim.position.y = 0.04
	pile.add_child(rim)

	var item_mats: Array[StandardMaterial3D] = [
		_make_clay_mat(Color(0.95, 0.30, 0.36), 0.34, 0.02, Color.BLACK, 0.0, 0.34, 0.22),
		_make_clay_mat(Color(0.98, 0.72, 0.22), 0.32, 0.02, Color.BLACK, 0.0, 0.34, 0.22),
		_make_clay_mat(Color(0.78, 0.42, 0.24), 0.56, 0.02, Color.BLACK, 0.0, 0.28, 0.30),
		_make_clay_mat(Color(0.42, 0.86, 0.42), 0.38, 0.02, Color.BLACK, 0.0, 0.32, 0.26),
	]
	var leaf_mat: StandardMaterial3D = _make_clay_mat(Color(0.32, 0.68, 0.28), 0.74, 0.0, Color.BLACK, 0.0, 0.26, 0.36)
	for li: int in range(4):
		var la: float = float(li) * TAU / 4.0 + 0.38
		var leaf: MeshInstance3D = _no_shadow(PartMeshFactory._box(Vector3(0.28, 0.04, 0.52), leaf_mat))
		leaf.position = Vector3(cos(la) * 0.94, 0.13, sin(la) * 0.94)
		leaf.rotation = Vector3(-0.18, -la + PI * 0.5, 0.0)
		pile.add_child(leaf)

	for i: int in range(7):
		var a: float = float(i) * TAU / 7.0
		var r: float = 0.45 if i < 5 else 0.15
		var y: float = 0.30 if i < 5 else 0.56
		var item: MeshInstance3D = PartMeshFactory._sphere(0.28, item_mats[i % item_mats.size()])
		item.scale = Vector3(1.06, 0.92, 1.0) if (i % 2 == 0) else Vector3(0.96, 1.04, 1.04)
		item.position = Vector3(cos(a) * r, y, sin(a) * r)
		pile.add_child(item)
	return pile


static func build_egg_mesh() -> Node3D:
	var root: Node3D = Node3D.new()
	var egg_mat: StandardMaterial3D = _make_clay_mat(
		Color(0.98, 0.94, 0.82), 0.30, 0.0, Color(0.28, 0.24, 0.12), 0.32, 0.34, 0.24
	)
	var shell: MeshInstance3D = PartMeshFactory._sphere(0.30, egg_mat)
	shell.scale = Vector3(0.85, 1.18, 0.85)
	shell.position.y = 0.32
	root.add_child(shell)
	var spot_mat: StandardMaterial3D = _make_clay_mat(Color(0.92, 0.62, 0.26), 0.42, 0.0, Color.BLACK, 0.0, 0.26, 0.30)
	var spot: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.09, spot_mat))
	spot.position = Vector3(0.18, 0.36, 0.14)
	root.add_child(spot)
	var spot2: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.065, spot_mat))
	spot2.position = Vector3(-0.17, 0.26, -0.11)
	root.add_child(spot2)
	return root


static func build_gift_basket() -> Node3D:
	var root: Node3D = Node3D.new()
	var basket_mat: StandardMaterial3D = _make_clay_mat(Color(0.74, 0.54, 0.28), 0.80, 0.0, Color.BLACK, 0.0, 0.24, 0.36)
	var rim_mat: StandardMaterial3D = _make_clay_mat(Color(0.58, 0.40, 0.18), 0.78, 0.0, Color.BLACK, 0.0, 0.24, 0.36)
	var body: MeshInstance3D = PartMeshFactory._cylinder(0.24, 0.24, basket_mat)
	body.position.y = 0.12
	root.add_child(body)
	var rim: MeshInstance3D = _no_shadow(PartMeshFactory._cylinder(0.265, 0.055, rim_mat))
	rim.position.y = 0.23
	root.add_child(rim)
	var fruit_mat: StandardMaterial3D = _make_clay_mat(
		Color(0.98, 0.78, 0.24), 0.28, 0.0, Color(0.55, 0.38, 0.08), 0.42, 0.36, 0.20
	)
	var top: MeshInstance3D = PartMeshFactory._sphere(0.20, fruit_mat)
	top.position.y = 0.28
	root.add_child(top)
	var berry_a: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.075, _make_clay_mat(Color(0.94, 0.30, 0.38), 0.28, 0.0, Color.BLACK, 0.0, 0.34, 0.22)))
	berry_a.position = Vector3(0.14, 0.30, 0.10)
	root.add_child(berry_a)
	var berry_b: MeshInstance3D = _no_shadow(PartMeshFactory._sphere(0.07, _make_clay_mat(Color(0.40, 0.84, 0.42), 0.32, 0.0, Color.BLACK, 0.0, 0.32, 0.24)))
	berry_b.position = Vector3(-0.14, 0.30, -0.09)
	root.add_child(berry_b)
	return root


static func build_mood_marker(col: Color) -> MeshInstance3D:
	var safe_col: Color = _safe_color(col, Color.WHITE)
	var mi: MeshInstance3D = PartMeshFactory._cone(
		0.42, 0.85, _make_clay_mat(safe_col, 0.26, 0.08, safe_col * 0.45, 0.52, 0.36, 0.20)
	)
	mi.rotation_degrees = Vector3(180.0, 0.0, 0.0)
	return mi


static func build_city_hall() -> Node3D:
	var hall: Node3D = Node3D.new()
	hall.name = "CityHall"
	var glb: Node3D = AssetLib.spawn_model("city_hall", 1.92)
	if glb != null and is_instance_valid(glb):
		_apply_clay_rim_to_glb(glb, 0.25, 0.28)
		hall.add_child(glb)
		return hall

	var marble: StandardMaterial3D = _make_clay_mat(Color(0.92, 0.90, 0.84), 0.46, 0.02, Color.BLACK, 0.0, 0.26, 0.34)
	var gold: StandardMaterial3D = _make_clay_mat(Color(0.98, 0.78, 0.26), 0.26, 0.42, Color(0.45, 0.32, 0.05), 0.45, 0.34, 0.20)
	var azure: StandardMaterial3D = _make_clay_mat(Color(0.24, 0.64, 0.95), 0.36, 0.12, Color(0.10, 0.32, 0.55), 0.38, 0.32, 0.22)

	# Stepped plinth
	var plinth: MeshInstance3D = PartMeshFactory._cylinder(3.4, 0.55, marble)
	plinth.position.y = 0.28
	hall.add_child(plinth)

	# Main civic rotunda
	var body: MeshInstance3D = PartMeshFactory._cylinder(2.55, 2.35, marble)
	body.position.y = 1.72
	hall.add_child(body)

	# 6 perimeter columns
	for i: int in range(6):
		var a: float = float(i) * TAU / 6.0
		var col_mesh: MeshInstance3D = PartMeshFactory._cylinder(0.22, 2.25, marble)
		col_mesh.position = Vector3(cos(a) * 2.85, 1.65, sin(a) * 2.85)
		hall.add_child(col_mesh)

	# Azure collar + Golden Dome + Spire
	var collar: MeshInstance3D = PartMeshFactory._cylinder(2.70, 0.38, azure)
	collar.position.y = 2.98
	hall.add_child(collar)

	var dome: MeshInstance3D = PartMeshFactory._sphere(2.25, gold)
	dome.scale = Vector3(1.0, 0.78, 1.0)
	dome.position.y = 3.25
	hall.add_child(dome)

	var spire: MeshInstance3D = PartMeshFactory._cone(0.32, 1.85, gold)
	spire.position.y = 5.55
	hall.add_child(spire)

	return hall
