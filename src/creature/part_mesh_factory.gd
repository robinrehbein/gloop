class_name PartMeshFactory
extends RefCounted


static func make_skin_material(colors: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/clay_skin.gdshader")
	mat.set_shader_parameter("base_color", Color.from_string(str(colors.get("base", "#2ed9b8")), Color(0.18, 0.85, 0.72)))
	mat.set_shader_parameter("coat_color", Color.from_string(str(colors.get("coat", "#f77f54")), Color(0.95, 0.50, 0.33)))
	mat.set_shader_parameter("detail_color", Color.from_string(str(colors.get("detail", "#ffe680")), Color(1.0, 0.88, 0.48)))
	mat.set_shader_parameter("pattern_type", int(_safe_float(colors.get("pattern", 1), 1.0)))
	mat.set_shader_parameter("part_tint", Color(1.0, 1.0, 1.0, 1.0))
	mat.set_shader_parameter("part_tint_amount", 0.0)
	return mat


static func make_membrane_material(colors: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/cell_membrane.gdshader")
	mat.set_shader_parameter("base_color", Color.from_string(str(colors.get("base", "#2ed9b8")), Color(0.18, 0.85, 0.72)))
	mat.set_shader_parameter("coat_color", Color.from_string(str(colors.get("coat", "#f77f54")), Color(0.95, 0.50, 0.33)))
	mat.set_shader_parameter("detail_color", Color.from_string(str(colors.get("detail", "#ffe680")), Color(1.0, 0.88, 0.48)))
	mat.set_shader_parameter("pattern_type", int(_safe_float(colors.get("pattern", 1), 1.0)))
	mat.set_shader_parameter("part_tint", Color(1.0, 1.0, 1.0, 1.0))
	mat.set_shader_parameter("part_tint_amount", 0.0)
	return mat


static func make_eye_material(colors: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_eye.gdshader")
	var detail: Color = Color.from_string(str(colors.get("detail", "#ffe680")), Color(1.0, 0.88, 0.48))
	var base: Color = Color.from_string(str(colors.get("base", "#2ed9b8")), Color(0.18, 0.85, 0.72))
	mat.set_shader_parameter("iris_edge", detail)
	mat.set_shader_parameter("iris_color", Color.from_hsv(base.h, clampf(base.s, 0.45, 0.85), 1.0))
	return mat


static func make_part_material(skin_mat: Material, part_color_hex: String) -> Material:
	if part_color_hex.is_empty() or not part_color_hex.begins_with("#"):
		return skin_mat
	var tint_col: Color = Color.from_string(part_color_hex, Color.WHITE)
	if skin_mat != null and is_instance_valid(skin_mat) and skin_mat is ShaderMaterial:
		var dup: ShaderMaterial = (skin_mat as ShaderMaterial).duplicate() as ShaderMaterial
		if dup != null:
			dup.set_shader_parameter("part_tint", tint_col)
			dup.set_shader_parameter("part_tint_amount", 0.82)
			return dup
	return make_solid_material(tint_col, 0.58, 0.04)


static func make_solid_material(col: Color, rough: float = 0.35, metal: float = 0.1, emit: Color = Color.BLACK) -> StandardMaterial3D:
	var safe_col: Color = _safe_color(col, Color.WHITE)
	var safe_rough: float = clampf(rough if is_finite(rough) else 0.35, 0.0, 1.0)
	var safe_metal: float = clampf(metal if is_finite(metal) else 0.1, 0.0, 1.0)
	var safe_emit_in: Color = _safe_color(emit, Color.BLACK)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = safe_col
	m.roughness = safe_rough
	m.metallic = safe_metal
	# Harmonize specular glare & soft clay-like rim with clay_skin.gdshader (roughness ~0.62, specular 0.24)
	if safe_metal < 0.35 and safe_rough >= 0.28:
		m.metallic_specular = 0.26
		m.rim_enabled = true
		m.rim = 0.15
		m.rim_tint = 0.68
	elif safe_metal < 0.35:
		m.metallic_specular = 0.42
	else:
		m.metallic_specular = 0.46
		m.rim_enabled = true
		m.rim = 0.10
		m.rim_tint = 0.60
	if safe_col.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if safe_emit_in != Color.BLACK:
		var emit_pos: Color = Color(
			maxf(0.0, safe_emit_in.r),
			maxf(0.0, safe_emit_in.g),
			maxf(0.0, safe_emit_in.b),
			clampf(safe_emit_in.a, 0.0, 1.0)
		)
		# Cap linear emission peak so lit emissive accents stay tastefully below ACES glow_hdr_threshold (1.34)
		var emit_lin: Color = emit_pos.srgb_to_linear()
		var emit_peak: float = maxf(emit_lin.r, maxf(emit_lin.g, emit_lin.b))
		var safe_emit: Color = emit_pos
		if is_finite(emit_peak) and emit_peak > 0.90:
			var scale_f: float = 0.90 / emit_peak
			safe_emit = Color(
				maxf(0.0, emit_lin.r * scale_f),
				maxf(0.0, emit_lin.g * scale_f),
				maxf(0.0, emit_lin.b * scale_f),
				emit_pos.a
			).linear_to_srgb()
		m.emission_enabled = true
		m.emission = safe_emit
		m.emission_energy_multiplier = 0.52
	return m


static func build_creature_actor(dna_raw: Dictionary) -> Node3D:
	var dna: Dictionary = CreatureDNA.sanitize(dna_raw)
	var actor: Node3D = Node3D.new()
	actor.name = "CreatureActor"
	actor.set_meta("dna", dna)

	var body_root: Node3D = Node3D.new()
	body_root.name = "BodyRoot"
	actor.add_child(body_root)

	var mode: String = str(dna.get("mode", "creature"))
	var colors_v: Variant = dna.get("colors", {})
	var colors: Dictionary = colors_v as Dictionary if colors_v is Dictionary else {}
	var skin_mat: ShaderMaterial = make_membrane_material(colors) if mode == "cell" else make_skin_material(colors)
	if mode == "vehicle" or mode == "spaceship" or mode == "building":
		skin_mat.set_shader_parameter("roughness_val", 0.72)
		skin_mat.set_shader_parameter("metallic_val", 0.14 if mode != "building" else 0.04)
		skin_mat.set_shader_parameter("rim_strength", 0.24)

	# 1. Procedural spine mesh (with closed front/back pole caps to avoid nose/tail pinhole dots)
	var spine_nodes_v: Variant = dna.get("spine_nodes", [])
	var spine_nodes: Array = spine_nodes_v as Array if spine_nodes_v is Array else []
	var spine_mesh: ArrayMesh = build_closed_spine_mesh(spine_nodes)
	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.name = "SpineBody"
	body_mi.mesh = spine_mesh
	body_mi.material_override = skin_mat
	body_root.add_child(body_mi)

	# For cell mode, add a glowing 3D inner nucleus & organelle specks visible through translucent membrane
	if mode == "cell" and not spine_nodes.is_empty():
		var mid_idx: int = spine_nodes.size() / 2
		var mid_node_v: Variant = spine_nodes[mid_idx]
		if mid_node_v is Dictionary:
			var mid_node: Dictionary = mid_node_v as Dictionary
			var nuc_pos: Vector3 = _to_vec3(mid_node.get("pos", [0.0, 0.0, 0.0]))
			var nuc_rad: float = maxf(0.14, _safe_float(mid_node.get("radius", 0.45), 0.45) * 0.42)
			var det_col: Color = Color.from_string(str(colors.get("detail", "#ffe680")), Color(1.0, 0.88, 0.48))
			var nuc_mat: StandardMaterial3D = make_solid_material(det_col, 0.32, 0.0, det_col * 0.78)
			var nuc_mi: MeshInstance3D = _sphere(nuc_rad, nuc_mat)
			nuc_mi.name = "CellNucleus"
			nuc_mi.position = nuc_pos
			body_root.add_child(nuc_mi)

	# 2. Attached Rigblocks (supports optional custom .glb override at res://assets/parts/<id>.glb)
	var legs: Array[Node3D] = []
	var arms: Array[Node3D] = []
	var wings: Array[Node3D] = []
	var mouths: Array[Node3D] = []
	var eyes: Array[Node3D] = []
	var tails: Array[Node3D] = []

	var parts_v: Variant = dna.get("parts", [])
	var parts: Array = parts_v as Array if parts_v is Array else []
	for idx: int in range(parts.size()):
		var pd_v: Variant = parts[idx]
		if not (pd_v is Dictionary):
			continue
		var pd: Dictionary = pd_v as Dictionary
		var pid: String = str(pd.get("id", ""))
		var info: Dictionary = PartCatalog.get_part(pid)
		if info.is_empty():
			continue

		var p_pos: Vector3 = _to_vec3(pd.get("pos", [0.0, 0.8, 0.0]))
		var p_rot: Vector3 = _to_vec3(pd.get("rot", [0.0, 0.0, 0.0]))
		var p_scale: float = _safe_pos_float(_safe_float(pd.get("scale", 1.0), 1.0), 1.0, 0.05)
		var mirrored: bool = bool(pd.get("mirrored", false)) and absf(p_pos.x) > 0.04
		var p_col_hex: String = str(pd.get("color", ""))
		var part_skin: Material = make_part_material(skin_mat, p_col_hex)
		var part_colors: Dictionary = colors
		if not p_col_hex.is_empty():
			part_colors = colors.duplicate()
			part_colors["detail"] = p_col_hex

		var sides: Array[float] = [1.0]
		if mirrored:
			sides = [1.0, -1.0]
		for side: float in sides:
			var part_node: Node3D = create_part_node(pid, part_skin, part_colors)
			if part_node == null or not is_instance_valid(part_node):
				continue
			part_node.name = "%s_%d_%s" % [pid, idx, "R" if side > 0.0 else "L"]
			part_node.position = Vector3(p_pos.x * side, p_pos.y, p_pos.z)
			part_node.rotation = Vector3(p_rot.x, p_rot.y * side, p_rot.z * side)
			part_node.scale = Vector3(p_scale * side, p_scale, p_scale)
			part_node.set_meta("part_index", idx)
			part_node.set_meta("part_id", pid)
			part_node.set_meta("side", side)
			part_node.set_meta("rest_pos", part_node.position)
			part_node.set_meta("rest_rot", part_node.rotation)
			body_root.add_child(part_node)

			var cat: String = str(info.get("category", ""))
			if cat == "leg" or cat == "wheel":
				legs.append(part_node)
			elif cat == "arm":
				arms.append(part_node)
			elif cat == "wing":
				wings.append(part_node)
			elif cat == "mouth":
				mouths.append(part_node)
			elif cat == "eye":
				eyes.append(part_node)
			elif pid == "cell_flagellum" or pid == "detail_tailclub" or pid == "cell_jet" or pid == "detail_feathers":
				tails.append(part_node)

	actor.set_meta("legs", legs)
	actor.set_meta("arms", arms)
	actor.set_meta("wings", wings)
	actor.set_meta("mouths", mouths)
	actor.set_meta("eyes", eyes)
	actor.set_meta("tails", tails)
	actor.set_meta("body_root", body_root)

	# Attach procedural animator automatically
	var anim_script: Script = load("res://src/creature/procedural_animator.gd")
	if anim_script != null:
		var animator_v: Variant = anim_script.new()
		if animator_v is Node:
			var animator: Node = animator_v as Node
			animator.name = "ProceduralAnimator"
			actor.add_child(animator)

	return actor


static func attach_held_tool(actor: Node3D, tool_type: String) -> Node3D:
	if actor == null or not is_instance_valid(actor):
		return null
	# Remove any previously attached tool
	if actor.has_meta("held_tool_node"):
		var prev: Variant = actor.get_meta("held_tool_node")
		if prev is Node and is_instance_valid(prev):
			(prev as Node).queue_free()
		actor.remove_meta("held_tool_node")

	if tool_type.is_empty() or tool_type == "none":
		return null

	var parent_node: Node3D = null
	var arms: Array = actor.get_meta("arms", []) if actor.has_meta("arms") else []
	if not arms.is_empty():
		var first_arm: Node3D = arms[0] as Node3D
		if first_arm != null and is_instance_valid(first_arm):
			var hp: Node3D = first_arm.get_node_or_null("ElbowJoint/HandPivot") as Node3D
			parent_node = hp if (hp != null and is_instance_valid(hp)) else first_arm
	var body_root_node: Node3D = null
	if actor.has_meta("body_root"):
		var br: Variant = actor.get_meta("body_root")
		if br is Node3D and is_instance_valid(br):
			body_root_node = br as Node3D
	if parent_node == null or not is_instance_valid(parent_node):
		parent_node = body_root_node if body_root_node != null else actor

	var tool_root: Node3D = Node3D.new()
	tool_root.name = "HeldTool_" + tool_type
	var wood_mat: StandardMaterial3D = make_solid_material(Color(0.52, 0.34, 0.18), 0.68, 0.03)
	var stone_mat: StandardMaterial3D = make_solid_material(Color(0.62, 0.65, 0.68), 0.64, 0.12)
	var horn_mat: StandardMaterial3D = make_solid_material(Color(0.91, 0.84, 0.68), 0.54, 0.04)
	var fire_mat: StandardMaterial3D = make_solid_material(Color(1.0, 0.55, 0.12), 0.42, 0.0, Color(0.95, 0.42, 0.08))
	fire_mat.emission_energy_multiplier = 0.60
	var accent_mat: StandardMaterial3D = make_solid_material(Color(0.92, 0.72, 0.28), 0.56, 0.04)

	match tool_type:
		"spear", "fishing_spear":
			var shaft: MeshInstance3D = _cylinder(0.025, 0.95, wood_mat)
			shaft.position = Vector3(0.0, 0.22, 0.12)
			shaft.rotation_degrees = Vector3(68.0, 0.0, 0.0)
			var tip: MeshInstance3D = _cone(0.06, 0.22, stone_mat)
			tip.position = Vector3(0.0, 0.42, 0.56)
			tip.rotation_degrees = Vector3(68.0, 0.0, 0.0)
			tool_root.add_child(shaft)
			tool_root.add_child(tip)
		"axe":
			var handle: MeshInstance3D = _cylinder(0.028, 0.65, wood_mat)
			handle.position = Vector3(0.0, 0.18, 0.08)
			handle.rotation_degrees = Vector3(45.0, 0.0, 0.0)
			var head: MeshInstance3D = _box(Vector3(0.06, 0.22, 0.18), stone_mat)
			head.position = Vector3(0.0, 0.38, 0.28)
			tool_root.add_child(handle)
			tool_root.add_child(head)
		"torch":
			var stick: MeshInstance3D = _cylinder(0.028, 0.55, wood_mat)
			stick.position = Vector3(0.0, 0.20, 0.08)
			var flame: MeshInstance3D = _cone(0.09, 0.20, fire_mat)
			flame.position = Vector3(0.0, 0.52, 0.08)
			tool_root.add_child(stick)
			tool_root.add_child(flame)
		"maraca":
			var grip: MeshInstance3D = _cylinder(0.022, 0.24, wood_mat)
			grip.position = Vector3(0.0, 0.08, 0.05)
			var gourd: MeshInstance3D = _sphere(0.11, accent_mat)
			gourd.position = Vector3(0.0, 0.24, 0.05)
			tool_root.add_child(grip)
			tool_root.add_child(gourd)
		"horn", "didgeridoo":
			var tube: MeshInstance3D = _cone(0.09, 0.62, horn_mat)
			tube.rotation_degrees = Vector3(-75.0, 0.0, 0.0)
			tube.position = Vector3(0.0, 0.12, 0.28)
			tool_root.add_child(tube)
		_:
			var club: MeshInstance3D = _capsule(0.05, 0.48, wood_mat)
			club.position = Vector3(0.0, 0.18, 0.10)
			tool_root.add_child(club)

	if parent_node == body_root_node or parent_node == actor:
		tool_root.position = Vector3(0.45, 0.85, 0.35)
	parent_node.add_child(tool_root)
	actor.set_meta("held_tool_node", tool_root)
	return tool_root


static func create_part_node(part_id: String, skin_mat: Material, colors: Dictionary = {}) -> Node3D:
	# Clean override hook for future Blender .glb assets
	var glb_path: String = "res://assets/parts/%s.glb" % part_id
	if ResourceLoader.exists(glb_path):
		var packed: Variant = load(glb_path)
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			if inst is Node3D:
				return inst as Node3D

	var info: Dictionary = PartCatalog.get_part(part_id)
	var recipe: String = str(info.get("mesh_recipe", part_id))
	var root: Node3D = Node3D.new()

	var cornea_mat: StandardMaterial3D = _make_cornea_glint_material()
	var dark_mat: StandardMaterial3D = make_solid_material(Color(0.11, 0.14, 0.19), 0.56, 0.08)
	var horn_mat: StandardMaterial3D = make_solid_material(Color(0.90, 0.83, 0.67), 0.54, 0.04)
	var accent_col: Color = Color.from_string(str(colors.get("detail", "#ffe680")), Color(1.0, 0.86, 0.42))
	var coat_col: Color = Color.from_string(str(colors.get("coat", "#f77f54")), Color(0.95, 0.50, 0.33))
	var accent_mat: StandardMaterial3D = make_solid_material(accent_col, 0.56, 0.04)
	var coat_mat: StandardMaterial3D = make_solid_material(coat_col, 0.58, 0.04)
	var glow_cyan: StandardMaterial3D = make_solid_material(Color(0.28, 0.86, 0.84), 0.32, 0.06, Color(0.20, 0.72, 0.74))
	glow_cyan.emission_energy_multiplier = 0.48
	var glow_amber: StandardMaterial3D = make_solid_material(Color(0.94, 0.74, 0.28), 0.32, 0.06, Color(0.86, 0.58, 0.16))
	glow_amber.emission_energy_multiplier = 0.46
	var glow_green: StandardMaterial3D = make_solid_material(Color(0.36, 0.88, 0.30), 0.34, 0.04, Color(0.22, 0.68, 0.14))
	glow_green.emission_energy_multiplier = 0.46
	var thruster_cyan: StandardMaterial3D = make_solid_material(Color(0.32, 0.90, 0.92), 0.28, 0.0, Color(0.24, 0.78, 0.84))
	thruster_cyan.emission_energy_multiplier = 0.58
	var thruster_amber: StandardMaterial3D = make_solid_material(Color(0.98, 0.74, 0.26), 0.28, 0.0, Color(0.92, 0.56, 0.14))
	thruster_amber.emission_energy_multiplier = 0.58
	var glass_mat: StandardMaterial3D = make_solid_material(Color(0.18, 0.68, 0.78, 0.88), 0.24, 0.16, Color(0.14, 0.52, 0.62))
	glass_mat.metallic_specular = 0.36
	glass_mat.rim_enabled = true
	glass_mat.rim = 0.16
	glass_mat.rim_tint = 0.38
	glass_mat.emission_energy_multiplier = 0.22
	var metal_mat: StandardMaterial3D = make_solid_material(Color(0.64, 0.71, 0.80), 0.56, 0.28)
	metal_mat.metallic_specular = 0.28
	metal_mat.rim_enabled = true
	metal_mat.rim = 0.22
	metal_mat.rim_tint = 0.62
	var wood_mat: StandardMaterial3D = make_solid_material(Color(0.54, 0.34, 0.18), 0.68, 0.03)
	var leaf_mat: StandardMaterial3D = make_solid_material(Color(0.22, 0.72, 0.34), 0.56, 0.03)

	var eye_mat: ShaderMaterial = make_eye_material(colors)
	match recipe:
		# === EYES ===
		"eye_button", "eye_fierce":
			var eye_collar: MeshInstance3D = _make_socket_collar(0.172, Vector3(1.18, 1.12, 0.62), Vector3(0.0, 0.0, -0.048), skin_mat)
			var socket: MeshInstance3D = _sphere(0.155, skin_mat)
			socket.scale = Vector3(1.05, 1.05, 0.7)
			socket.position = Vector3(0.0, 0.0, -0.03)
			var ey: MeshInstance3D = _sphere(0.14, eye_mat)
			root.add_child(eye_collar)
			root.add_child(socket)
			root.add_child(ey)
			if recipe == "eye_fierce":
				var brow: MeshInstance3D = _box(Vector3(0.24, 0.055, 0.12), skin_mat)
				brow.position = Vector3(0.0, 0.12, 0.07)
				brow.rotation.z = -0.32
				root.add_child(brow)

		"eye_stalk":
			var stalk_collar: MeshInstance3D = _make_socket_collar(0.088, Vector3(1.25, 0.85, 1.18), Vector3(0.0, 0.0, -0.02), skin_mat)
			var stalk: MeshInstance3D = _capsule(0.045, 0.32, skin_mat)
			stalk.position = Vector3(0.0, 0.13, 0.0)
			var bulb: MeshInstance3D = _sphere(0.125, eye_mat)
			bulb.position = Vector3(0.0, 0.28, 0.02)
			root.add_child(stalk_collar)
			root.add_child(stalk)
			root.add_child(bulb)

		"eye_tri":
			var tri_collar: MeshInstance3D = _make_socket_collar(0.145, Vector3(1.45, 0.88, 0.65), Vector3(0.0, 0.015, -0.038), skin_mat)
			root.add_child(tri_collar)
			for off_x: float in [-0.09, 0.0, 0.09]:
				var e: MeshInstance3D = _sphere(0.082, eye_mat)
				e.position = Vector3(off_x, 0.045 if off_x == 0.0 else 0.0, 0.0)
				root.add_child(e)

		"eye_compound":
			var comp_collar: MeshInstance3D = _make_socket_collar(0.185, Vector3(1.22, 1.04, 0.62), Vector3(0.0, 0.0, -0.048), skin_mat)
			var comp_dome_mat: StandardMaterial3D = make_solid_material(Color(0.22, 0.14, 0.36), 0.16, 0.35, Color(0.18, 0.45, 0.65))
			comp_dome_mat.metallic_specular = 0.52
			comp_dome_mat.emission_energy_multiplier = 0.34
			var dome: MeshInstance3D = _sphere(0.16, comp_dome_mat)
			dome.scale = Vector3(1.15, 0.95, 0.85)
			var g_comp: MeshInstance3D = _sphere(0.020, cornea_mat)
			g_comp.position = Vector3(0.045, 0.052, 0.118)
			var g_comp_sm: MeshInstance3D = _sphere(0.010, cornea_mat)
			g_comp_sm.position = Vector3(0.072, 0.024, 0.112)
			root.add_child(comp_collar)
			root.add_child(dome)
			for gx: float in [-0.06, 0.0, 0.06]:
				for gy: float in [-0.05, 0.05]:
					var fac: MeshInstance3D = _sphere(0.036, glow_cyan)
					fac.position = Vector3(gx, gy, 0.11)
					root.add_child(fac)
			root.add_child(g_comp)
			root.add_child(g_comp_sm)

		"eye_cyclops":
			var cyc_collar: MeshInstance3D = _make_socket_collar(0.245, Vector3(1.18, 1.06, 0.58), Vector3(0.0, 0.0, -0.048), skin_mat)
			var rim: MeshInstance3D = _sphere(0.22, skin_mat)
			rim.scale = Vector3(1.1, 1.0, 0.65)
			var orb: MeshInstance3D = _sphere(0.19, eye_mat)
			orb.position = Vector3(0.0, 0.0, 0.03)
			root.add_child(cyc_collar)
			root.add_child(rim)
			root.add_child(orb)

		# === MOUTHS ===
		"mouth_beak", "cell_filter_mouth":
			var beak_collar: MeshInstance3D = _make_socket_collar(0.165, Vector3(1.18, 1.02, 0.72), Vector3(0.0, 0.0, -0.042), skin_mat)
			var base_b: MeshInstance3D = _sphere(0.14, skin_mat)
			var top_b: MeshInstance3D = _cone(0.14, 0.28, horn_mat)
			top_b.rotation_degrees = Vector3(84.0, 0.0, 0.0)
			top_b.position = Vector3(0.0, 0.045, 0.14)
			var bot_b: MeshInstance3D = _cone(0.11, 0.22, accent_mat)
			bot_b.rotation_degrees = Vector3(104.0, 0.0, 0.0)
			bot_b.position = Vector3(0.0, -0.05, 0.11)
			root.add_child(beak_collar)
			root.add_child(base_b)
			root.add_child(top_b)
			root.add_child(bot_b)

		"mouth_fang", "cell_jaw_mouth":
			var fang_collar: MeshInstance3D = _make_socket_collar(0.175, Vector3(1.26, 0.98, 0.72), Vector3(0.0, -0.005, -0.055), skin_mat)
			var jaw_root: MeshInstance3D = _sphere(0.14, skin_mat)
			jaw_root.scale = Vector3(1.18, 0.88, 0.92)
			jaw_root.position = Vector3(0.0, 0.0, -0.02)
			var upper_jaw: MeshInstance3D = _make_sculpted_jaw_mesh(0.17, 0.095, 0.28, true, skin_mat)
			upper_jaw.position = Vector3(0.0, 0.02, 0.02)
			var lower_jaw: MeshInstance3D = _make_sculpted_jaw_mesh(0.14, 0.072, 0.24, false, skin_mat)
			lower_jaw.position = Vector3(0.0, -0.04, 0.01)
			lower_jaw.rotation_degrees = Vector3(18.0, 0.0, 0.0)
			var inner_m: MeshInstance3D = _sphere(0.11, make_solid_material(Color(0.68, 0.17, 0.23), 0.42, 0.0))
			inner_m.scale = Vector3(1.15, 0.36, 1.35)
			inner_m.position = Vector3(0.0, -0.01, 0.10)
			root.add_child(fang_collar)
			root.add_child(jaw_root)
			root.add_child(upper_jaw)
			root.add_child(lower_jaw)
			root.add_child(inner_m)
			for fx: float in [-0.105, -0.042, 0.042, 0.105]:
				var is_canine: bool = absf(fx) > 0.06
				var fang: MeshInstance3D = _make_curved_fang_mesh(0.028 if is_canine else 0.020, 0.135 if is_canine else 0.085, horn_mat)
				fang.position = Vector3(fx, 0.01, 0.20 if not is_canine else 0.17)
				fang.rotation_degrees = Vector3(12.0, 0.0, -10.0 if fx > 0.0 else 10.0)
				root.add_child(fang)
			for lx: float in [-0.075, 0.075]:
				var lfang: MeshInstance3D = _make_curved_fang_mesh(0.018, 0.065, horn_mat)
				lfang.position = Vector3(lx, -0.055, 0.17)
				lfang.rotation_degrees = Vector3(165.0, 0.0, 0.0)
				root.add_child(lfang)

		"mouth_omni", "cell_proboscis":
			var omni_collar: MeshInstance3D = _make_socket_collar(0.16, Vector3(1.16, 1.05, 0.76), Vector3(0.0, 0.0, -0.045), skin_mat)
			var snout: MeshInstance3D = _capsule(0.12, 0.30, skin_mat)
			snout.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			snout.position = Vector3(0.0, 0.0, 0.09)
			var lip: MeshInstance3D = _sphere(0.115, accent_mat)
			lip.position = Vector3(0.0, -0.01, 0.21)
			var tip: MeshInstance3D = _cylinder(0.06, 0.10, dark_mat)
			tip.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			tip.position = Vector3(0.0, -0.01, 0.26)
			root.add_child(omni_collar)
			root.add_child(snout)
			root.add_child(lip)
			root.add_child(tip)

		"cell_siphon":
			var siphon_collar: MeshInstance3D = _make_socket_collar(0.16, Vector3(1.15, 1.15, 0.72), Vector3(0.0, 0.0, -0.042), skin_mat)
			var funnel: MeshInstance3D = _cone(0.20, 0.28, accent_mat)
			funnel.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			funnel.position = Vector3(0.0, 0.0, 0.12)
			var rim: MeshInstance3D = _cylinder(0.18, 0.04, glow_cyan)
			rim.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			rim.position = Vector3(0.0, 0.0, 0.24)
			root.add_child(siphon_collar)
			root.add_child(funnel)
			root.add_child(rim)

		"mouth_tusk":
			var tusk_collar: MeshInstance3D = _make_socket_collar(0.19, Vector3(1.25, 0.88, 0.70), Vector3(0.0, 0.0, -0.052), skin_mat)
			var jaw_t: MeshInstance3D = _box(Vector3(0.32, 0.16, 0.26), skin_mat)
			jaw_t.position = Vector3(0.0, 0.0, 0.08)
			root.add_child(tusk_collar)
			root.add_child(jaw_t)
			for tx: float in [-0.15, 0.15]:
				var tusk: MeshInstance3D = _cone(0.048, 0.30, horn_mat)
				tusk.position = Vector3(tx, 0.04, 0.22)
				tusk.rotation_degrees = Vector3(55.0, 0.0, -18.0 if tx > 0.0 else 18.0)
				root.add_child(tusk)

		"mouth_mandible":
			var mand_collar: MeshInstance3D = _make_socket_collar(0.165, Vector3(1.22, 0.96, 0.74), Vector3(0.0, 0.0, -0.042), skin_mat)
			var base_m: MeshInstance3D = _sphere(0.14, skin_mat)
			root.add_child(mand_collar)
			root.add_child(base_m)
			for mx: float in [-1.0, 1.0]:
				var pinc: MeshInstance3D = _cone(0.055, 0.30, horn_mat)
				pinc.position = Vector3(mx * 0.12, 0.0, 0.16)
				pinc.rotation_degrees = Vector3(88.0, -mx * 26.0, 0.0)
				root.add_child(pinc)

		"mouth_duckbill":
			var duck_collar: MeshInstance3D = _make_socket_collar(0.16, Vector3(1.24, 0.92, 0.72), Vector3(0.0, -0.004, -0.052), skin_mat)
			var bill_socket: MeshInstance3D = _sphere(0.13, skin_mat)
			bill_socket.scale = Vector3(1.12, 0.85, 0.82)
			bill_socket.position = Vector3(0.0, 0.0, -0.02)
			var bill_top: MeshInstance3D = _make_duckbill_mesh(0.165, 0.045, 0.34, true, accent_mat)
			bill_top.position = Vector3(0.0, 0.015, 0.01)
			var bill_bot: MeshInstance3D = _make_duckbill_mesh(0.138, 0.036, 0.30, false, coat_mat)
			bill_bot.position = Vector3(0.0, -0.028, 0.01)
			bill_bot.rotation_degrees = Vector3(6.0, 0.0, 0.0)
			root.add_child(duck_collar)
			root.add_child(bill_socket)
			root.add_child(bill_top)
			root.add_child(bill_bot)

		# === ARTICULATED 2-SEGMENT LEGS ===
		"leg_stubby", "leg_runner", "leg_hopper", "leg_insect", "leg_hoof", "leg_webbed":
			var limb_len: float = 0.48 if recipe == "leg_stubby" else (0.84 if recipe == "leg_runner" or recipe == "leg_hoof" else 0.74)
			var limb_rad: float = 0.115 if recipe == "leg_stubby" else (0.055 if recipe == "leg_insect" else 0.088)
			var upper_len: float = limb_len * 0.52
			var lower_len: float = limb_len * 0.50

			var hip_collar: MeshInstance3D = _make_socket_collar(limb_rad * 1.55, Vector3(1.18, 1.24, 1.22), Vector3(-0.035, 0.02, -0.02), skin_mat)
			root.add_child(hip_collar)
			var hip: MeshInstance3D = _sphere(limb_rad * 1.15, skin_mat)
			root.add_child(hip)

			var upper: MeshInstance3D = _capsule(limb_rad, upper_len, skin_mat)
			upper.name = "UpperSeg"
			upper.position = Vector3(0.05, -upper_len * 0.45, 0.03 if recipe == "leg_hopper" else 0.0)
			upper.rotation.z = -0.16
			upper.rotation.x = -0.22 if recipe == "leg_hopper" else 0.08
			root.add_child(upper)

			# Articulated KneeJoint pivot for ProceduralAnimator
			var knee: Node3D = Node3D.new()
			knee.name = "KneeJoint"
			knee.position = Vector3(0.08, -upper_len * 0.88, -0.04 if recipe == "leg_hopper" else 0.03)
			knee.set_meta("rest_rot", Vector3.ZERO)
			root.add_child(knee)

			var knee_cap: MeshInstance3D = _sphere(limb_rad * 0.92, coat_mat)
			knee.add_child(knee_cap)

			var lower: MeshInstance3D = _capsule(limb_rad * 0.80, lower_len, skin_mat)
			lower.name = "LowerSeg"
			lower.position = Vector3(0.0, -lower_len * 0.48, 0.02)
			knee.add_child(lower)

			var ankle_collar: MeshInstance3D = _make_socket_collar(limb_rad * 1.05, Vector3(1.10, 0.85, 1.15), Vector3(0.0, -lower_len * 0.88, 0.03), skin_mat)
			knee.add_child(ankle_collar)

			if recipe == "leg_hoof":
				var hoof: MeshInstance3D = _cylinder(limb_rad * 1.15, 0.12, dark_mat)
				hoof.position = Vector3(0.0, -lower_len * 0.95, 0.04)
				knee.add_child(hoof)
			elif recipe == "leg_webbed":
				var web: MeshInstance3D = _box(Vector3(0.24, 0.04, 0.28), accent_mat)
				web.position = Vector3(0.0, -lower_len * 0.96, 0.10)
				knee.add_child(web)
			else:
				var foot: MeshInstance3D = _sphere(limb_rad * 1.30, accent_mat)
				foot.scale = Vector3(1.15, 0.52, 1.50)
				foot.position = Vector3(0.0, -lower_len * 0.95, 0.09)
				knee.add_child(foot)

		# === ARTICULATED 2-SEGMENT ARMS ===
		"arm_grasper", "arm_claw", "arm_percussion", "arm_pincer", "arm_hammer":
			var shoulder_collar: MeshInstance3D = _make_socket_collar(0.13, Vector3(1.16, 1.18, 1.20), Vector3(-0.03, 0.02, -0.02), skin_mat)
			root.add_child(shoulder_collar)
			var shoulder: MeshInstance3D = _sphere(0.095, skin_mat)
			root.add_child(shoulder)

			var upper_a: MeshInstance3D = _capsule(0.075, 0.30, skin_mat)
			upper_a.name = "UpperArm"
			upper_a.position = Vector3(0.11, -0.08, 0.04)
			upper_a.rotation = Vector3(0.22, 0.0, 0.62)
			root.add_child(upper_a)

			var elbow: Node3D = Node3D.new()
			elbow.name = "ElbowJoint"
			elbow.position = Vector3(0.22, -0.15, 0.08)
			elbow.set_meta("rest_rot", Vector3.ZERO)
			root.add_child(elbow)

			var forearm: MeshInstance3D = _capsule(0.065, 0.28, skin_mat)
			forearm.position = Vector3(0.08, -0.05, 0.11)
			forearm.rotation = Vector3(0.75, 0.0, 0.35)
			elbow.add_child(forearm)

			var hand_pivot: Node3D = Node3D.new()
			hand_pivot.name = "HandPivot"
			hand_pivot.position = Vector3(0.14, -0.09, 0.22)
			elbow.add_child(hand_pivot)

			var wrist_collar: MeshInstance3D = _make_socket_collar(0.068, Vector3(1.05, 0.88, 1.05), Vector3(0.0, 0.0, -0.01), skin_mat)
			hand_pivot.add_child(wrist_collar)

			if recipe == "arm_claw":
				for cx: float in [-0.045, 0.0, 0.045]:
					var claw: MeshInstance3D = _cone(0.028, 0.20, horn_mat)
					claw.position = Vector3(cx, -0.02, 0.08)
					claw.rotation_degrees = Vector3(72.0, 0.0, 0.0)
					hand_pivot.add_child(claw)
			elif recipe == "arm_pincer":
				for px: float in [-1.0, 1.0]:
					var p_jaw: MeshInstance3D = _cone(0.045, 0.24, coat_mat)
					p_jaw.position = Vector3(px * 0.05, 0.0, 0.09)
					p_jaw.rotation_degrees = Vector3(82.0, -px * 22.0, 0.0)
					hand_pivot.add_child(p_jaw)
			elif recipe == "arm_hammer":
				var fist: MeshInstance3D = _sphere(0.14, horn_mat)
				fist.scale = Vector3(1.1, 1.0, 1.2)
				hand_pivot.add_child(fist)
			else:
				var hand: MeshInstance3D = _sphere(0.095, accent_mat if recipe == "arm_percussion" else skin_mat)
				hand_pivot.add_child(hand)
				for fx: float in [-0.04, 0.04]:
					var finger: MeshInstance3D = _capsule(0.022, 0.10, accent_mat)
					finger.position = Vector3(fx, -0.02, 0.07)
					finger.rotation_degrees = Vector3(75.0, 0.0, 0.0)
					hand_pivot.add_child(finger)

		# === WINGS ===
		"wing_bat":
			var bat_collar: MeshInstance3D = _make_socket_collar(0.125, Vector3(1.22, 0.96, 1.38), Vector3(-0.03, 0.02, -0.02), skin_mat)
			root.add_child(bat_collar)
			root.add_child(_make_bat_membrane(skin_mat))
			# Arm bone along the front edge, then fingers that hold the skin open.
			var wrist: Vector3 = Vector3(0.40, 0.21, 0.12)
			root.add_child(_bone_between(Vector3.ZERO, wrist, 0.038, skin_mat))
			for tip: Vector3 in [Vector3(0.90, 0.09, -0.10), Vector3(0.66, 0.10, -0.36), Vector3(0.36, 0.09, -0.40)]:
				root.add_child(_bone_between(wrist, tip, 0.018, horn_mat))
			var claw: MeshInstance3D = _cone(0.024, 0.13, horn_mat)
			claw.position = wrist + Vector3(0.0, 0.05, 0.05)
			claw.rotation_degrees = Vector3(50.0, 0.0, 0.0)
			root.add_child(claw)

		"wing_insect":
			var w_collar: MeshInstance3D = _make_socket_collar(0.095, Vector3(1.18, 0.88, 1.30), Vector3(-0.025, 0.01, -0.02), skin_mat)
			var w_joint: MeshInstance3D = _sphere(0.062, skin_mat)
			w_joint.scale = Vector3(1.1, 0.8, 1.1)
			var w_mat: StandardMaterial3D = make_solid_material(Color(0.68, 0.94, 1.0, 0.68), 0.18, 0.04, Color(0.20, 0.56, 0.76))
			w_mat.emission_energy_multiplier = 0.38
			var w_mat_hind: StandardMaterial3D = make_solid_material(Color(0.76, 0.88, 1.0, 0.62), 0.20, 0.04, Color(0.26, 0.46, 0.76))
			w_mat_hind.emission_energy_multiplier = 0.36
			var upper_w: MeshInstance3D = _make_swept_blade_mesh(0.82, 0.34, 0.020, -0.14, 0.06, w_mat)
			upper_w.position = Vector3(0.02, 0.03, 0.01)
			upper_w.rotation = Vector3(0.10, -0.08, 0.22)
			var lower_w: MeshInstance3D = _make_swept_blade_mesh(0.56, 0.25, 0.016, -0.22, 0.04, w_mat_hind)
			lower_w.position = Vector3(0.02, -0.01, -0.08)
			lower_w.rotation = Vector3(0.08, -0.26, 0.10)
			var costal_vein: MeshInstance3D = _capsule(0.016, 0.66, coat_mat)
			costal_vein.position = Vector3(0.34, 0.11, 0.06)
			costal_vein.rotation = Vector3(0.06, -0.12, 1.32)
			var mid_vein: MeshInstance3D = _capsule(0.010, 0.52, accent_mat)
			mid_vein.position = Vector3(0.30, 0.08, -0.04)
			mid_vein.rotation = Vector3(0.08, 0.10, 1.38)
			root.add_child(w_collar)
			root.add_child(w_joint)
			root.add_child(upper_w)
			root.add_child(lower_w)
			root.add_child(costal_vein)
			root.add_child(mid_vein)

		"wing_feathered":
			var fwing_collar: MeshInstance3D = _make_socket_collar(0.125, Vector3(1.22, 0.94, 1.40), Vector3(-0.03, 0.02, -0.02), skin_mat)
			var spine_w: MeshInstance3D = _capsule(0.045, 0.68, skin_mat)
			spine_w.position = Vector3(0.32, 0.10, 0.02)
			spine_w.rotation_degrees = Vector3(0.0, 0.0, 78.0)
			root.add_child(fwing_collar)
			root.add_child(spine_w)
			# Long flight feathers fan out from the arm, a shorter row covers their roots.
			for fi: int in range(7):
				var share: float = float(fi) / 6.0
				var feather: MeshInstance3D = _make_swept_blade_mesh(lerpf(0.36, 0.56, share), 0.15, 0.022, -0.05, 0.03, accent_mat if fi % 2 == 0 else coat_mat)
				feather.position = Vector3(0.08 + share * 0.50, 0.05 + share * 0.10 - 0.004 * float(fi), 0.0)
				feather.rotation = Vector3(0.0, lerpf(1.60, 0.42, share), 0.06)
				root.add_child(feather)
			for fi: int in range(5):
				var share: float = float(fi) / 4.0
				var cover: MeshInstance3D = _make_swept_blade_mesh(lerpf(0.22, 0.30, share), 0.14, 0.026, -0.02, 0.02, skin_mat)
				cover.position = Vector3(0.08 + share * 0.46, 0.085 + share * 0.10, 0.02)
				cover.rotation = Vector3(0.0, lerpf(1.50, 0.55, share), 0.05)
				root.add_child(cover)

		# === CELL LOCOMOTION & DETAILS ===
		"cell_flagellum":
			var flag_collar: MeshInstance3D = _make_socket_collar(0.098, Vector3(1.18, 1.08, 1.35), Vector3(0.0, 0.0, -0.035), skin_mat)
			var tail: MeshInstance3D = _capsule(0.052, 0.72, glow_cyan)
			tail.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			tail.position = Vector3(0.0, 0.0, -0.30)
			var tip_t: MeshInstance3D = _cone(0.045, 0.24, glow_cyan)
			tip_t.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			tip_t.position = Vector3(0.0, 0.0, -0.68)
			root.add_child(flag_collar)
			root.add_child(tail)
			root.add_child(tip_t)

		"cell_cilia":
			var cilia_collar: MeshInstance3D = _make_socket_collar(0.082, Vector3(0.95, 0.72, 2.35), Vector3(-0.02, 0.0, -0.01), skin_mat)
			root.add_child(cilia_collar)
			for ci: int in range(4):
				var cil: MeshInstance3D = _capsule(0.026, 0.26, glow_cyan)
				cil.position = Vector3(0.14, 0.0, -0.14 + float(ci) * 0.10)
				cil.rotation.z = -1.25
				root.add_child(cil)

		"cell_jet":
			var jet_collar: MeshInstance3D = _make_socket_collar(0.165, Vector3(1.12, 1.12, 0.78), Vector3(0.0, 0.0, -0.03), skin_mat)
			var nozzle: MeshInstance3D = _cylinder(0.13, 0.28, coat_mat)
			nozzle.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			nozzle.position = Vector3(0.0, 0.0, -0.12)
			var plume: MeshInstance3D = _cone(0.11, 0.30, thruster_cyan)
			plume.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			plume.position = Vector3(0.0, 0.0, -0.34)
			root.add_child(jet_collar)
			root.add_child(nozzle)
			root.add_child(plume)

		"cell_fin":
			var fin_collar: MeshInstance3D = _make_socket_collar(0.115, Vector3(1.18, 0.78, 1.55), Vector3(-0.03, 0.0, -0.02), skin_mat)
			var fin_root: MeshInstance3D = _sphere(0.085, skin_mat)
			fin_root.scale = Vector3(1.15, 0.68, 1.45)
			var fin_mat: StandardMaterial3D = make_solid_material(Color(0.32, 0.92, 0.88, 0.76), 0.22, 0.03, Color(0.14, 0.52, 0.62))
			fin_mat.emission_energy_multiplier = 0.38
			var fin: MeshInstance3D = _make_swept_blade_mesh(0.62, 0.34, 0.036, -0.24, 0.03, fin_mat)
			fin.position = Vector3(0.02, 0.0, 0.0)
			fin.rotation = Vector3(0.04, -0.16, 0.08)
			root.add_child(fin_collar)
			root.add_child(fin_root)
			root.add_child(fin)
			for ri: int in range(3):
				var ray_rib: MeshInstance3D = _capsule(0.012, 0.38 - float(ri) * 0.05, glow_cyan)
				ray_rib.position = Vector3(0.22, 0.012, 0.04 - float(ri) * 0.08)
				ray_rib.rotation = Vector3(0.0, 0.22 + float(ri) * 0.24, 1.50)
				root.add_child(ray_rib)

		# === WEAPONS & DETAILS ===
		"horn", "spike":
			var horn_collar: MeshInstance3D = _make_socket_collar(0.125, Vector3(1.18, 0.72, 1.18), Vector3(0.0, -0.015, 0.0), skin_mat)
			var h: MeshInstance3D = _cone(0.09, 0.38, horn_mat)
			h.position = Vector3(0.0, 0.16, 0.0)
			var base_ring: MeshInstance3D = _cylinder(0.10, 0.06, coat_mat)
			base_ring.position = Vector3(0.0, 0.02, 0.0)
			root.add_child(horn_collar)
			root.add_child(base_ring)
			root.add_child(h)

		"poison_gland":
			var poison_collar: MeshInstance3D = _make_socket_collar(0.145, Vector3(1.15, 0.76, 1.15), Vector3(0.0, -0.015, -0.015), skin_mat)
			var sac: MeshInstance3D = _sphere(0.15, glow_green)
			sac.position = Vector3(0.0, 0.07, 0.0)
			var nozzle_p: MeshInstance3D = _cylinder(0.045, 0.12, dark_mat)
			nozzle_p.position = Vector3(0.0, 0.18, 0.04)
			nozzle_p.rotation_degrees = Vector3(25.0, 0.0, 0.0)
			root.add_child(poison_collar)
			root.add_child(sac)
			root.add_child(nozzle_p)

		"electric_node":
			var elec_collar: MeshInstance3D = _make_socket_collar(0.13, Vector3(1.16, 0.72, 1.16), Vector3(0.0, -0.02, 0.0), skin_mat)
			var base_e: MeshInstance3D = _cylinder(0.10, 0.08, metal_mat)
			var orb: MeshInstance3D = _sphere(0.14, glow_cyan)
			orb.position = Vector3(0.0, 0.10, 0.0)
			root.add_child(elec_collar)
			root.add_child(base_e)
			root.add_child(orb)

		"crest_plume", "feather_crown":
			var crest_collar: MeshInstance3D = _make_socket_collar(0.145, Vector3(1.45, 0.65, 0.85), Vector3(0.0, -0.01, -0.025), skin_mat)
			root.add_child(crest_collar)
			var band_mi: MeshInstance3D = MeshInstance3D.new()
			band_mi.name = "CrownBand"
			var band_t: TorusMesh = TorusMesh.new()
			band_t.inner_radius = 0.14
			band_t.outer_radius = 0.19
			band_t.rings = 20
			band_t.ring_segments = 8
			band_mi.mesh = band_t
			band_mi.material_override = wood_mat
			band_mi.scale = Vector3(1.18, 0.72, 0.88)
			band_mi.position = Vector3(0.0, 0.02, -0.02)
			root.add_child(band_mi)
			var gem_mi: MeshInstance3D = _sphere(0.055, glow_amber)
			gem_mi.name = "CrownGem"
			gem_mi.position = Vector3(0.0, 0.04, 0.14)
			root.add_child(gem_mi)
			for fi: int in range(7):
				var frac: float = (float(fi) - 3.0) / 3.0
				var fan_ang: float = frac * 0.68
				var plume_h: float = 0.34 - absf(frac) * 0.11
				var plume: MeshInstance3D = _capsule(0.036, plume_h, accent_mat if fi % 2 == 0 else coat_mat)
				plume.name = "CrownPlume_%d" % fi
				plume.scale = Vector3(0.92, 1.0, 0.38)
				var base_p: Vector3 = Vector3(sin(fan_ang) * 0.14, 0.06, -0.02 - absf(frac) * 0.05)
				var up_dir: Vector3 = Vector3(sin(fan_ang), cos(fan_ang), -0.24).normalized()
				plume.position = base_p + up_dir * (plume_h * 0.48)
				plume.rotation = Vector3(-0.24, 0.0, -fan_ang)
				root.add_child(plume)
				var tip_f: MeshInstance3D = _cone(0.030, 0.09, glow_amber if fi == 3 else horn_mat)
				tip_f.name = "CrownTip_%d" % fi
				tip_f.scale = Vector3(0.92, 1.0, 0.42)
				tip_f.position = base_p + up_dir * (plume_h * 0.96)
				tip_f.rotation = Vector3(-0.24, 0.0, -fan_ang)
				root.add_child(tip_f)

		"tail_club":
			var club_collar: MeshInstance3D = _make_socket_collar(0.145, Vector3(1.12, 1.08, 1.25), Vector3(0.0, 0.0, -0.035), skin_mat)
			var club: MeshInstance3D = _sphere(0.22, horn_mat)
			club.position = Vector3(0.0, 0.0, -0.15)
			root.add_child(club_collar)
			root.add_child(club)
			for ang_i: int in range(4):
				var a: float = float(ang_i) * (PI * 0.5)
				var spk: MeshInstance3D = _cone(0.05, 0.16, accent_mat)
				spk.position = Vector3(cos(a) * 0.20, sin(a) * 0.20, -0.15)
				spk.rotation.z = a - PI * 0.5
				root.add_child(spk)

		"detail_shell":
			var shell: MeshInstance3D = _sphere(0.42, coat_mat)
			shell.scale = Vector3(1.05, 0.55, 1.25)
			shell.position = Vector3(0.0, 0.08, 0.0)
			var rim_s: MeshInstance3D = _cylinder(0.42, 0.08, horn_mat)
			rim_s.position = Vector3(0.0, -0.02, 0.0)
			root.add_child(shell)
			root.add_child(rim_s)

		"detail_antler":
			var antler_collar: MeshInstance3D = _make_socket_collar(0.095, Vector3(1.18, 0.78, 1.18), Vector3(0.0, -0.01, -0.01), skin_mat)
			var main_b: MeshInstance3D = _capsule(0.04, 0.42, horn_mat)
			main_b.position = Vector3(0.08, 0.20, 0.0)
			main_b.rotation.z = -0.45
			var prong1: MeshInstance3D = _cone(0.032, 0.22, horn_mat)
			prong1.position = Vector3(0.16, 0.36, 0.06)
			prong1.rotation.z = -0.20
			var prong2: MeshInstance3D = _cone(0.03, 0.18, horn_mat)
			prong2.position = Vector3(0.24, 0.28, -0.04)
			prong2.rotation.z = -0.78
			root.add_child(antler_collar)
			root.add_child(main_b)
			root.add_child(prong1)
			root.add_child(prong2)

		"detail_frill":
			var frill_collar: MeshInstance3D = _make_socket_collar(0.185, Vector3(1.38, 1.05, 0.58), Vector3(0.0, 0.0, -0.04), skin_mat)
			root.add_child(frill_collar)
			for fi: int in range(5):
				var ang: float = lerpf(-1.0, 1.0, float(fi) / 4.0)
				var plate: MeshInstance3D = _box(Vector3(0.16, 0.28, 0.04), accent_mat if fi % 2 == 0 else coat_mat)
				plate.position = Vector3(sin(ang) * 0.22, cos(ang) * 0.18, -0.05)
				plate.rotation.z = -ang
				root.add_child(plate)

		"detail_biolum":
			var biolum_collar: MeshInstance3D = _make_socket_collar(0.075, Vector3(1.22, 0.78, 1.22), Vector3(0.0, -0.01, -0.01), skin_mat)
			var stem: MeshInstance3D = _capsule(0.025, 0.32, skin_mat)
			stem.position = Vector3(0.0, 0.14, 0.08)
			stem.rotation.x = 0.45
			var bulb_l: MeshInstance3D = _sphere(0.10, glow_cyan)
			bulb_l.position = Vector3(0.0, 0.26, 0.20)
			root.add_child(biolum_collar)
			root.add_child(stem)
			root.add_child(bulb_l)

		"detail_feathers":
			var df_collar: MeshInstance3D = _make_socket_collar(0.13, Vector3(1.35, 0.72, 1.15), Vector3(0.0, 0.01, -0.03), skin_mat)
			root.add_child(df_collar)
			for fi: int in range(5):
				var ang: float = lerpf(-0.7, 0.7, float(fi) / 4.0)
				# A blade grows along x, the tail points back along -z.
				var pl: MeshInstance3D = _make_swept_blade_mesh(0.50 - absf(ang) * 0.12, 0.15, 0.024, 0.0, 0.05, accent_mat if fi % 2 == 0 else coat_mat)
				pl.position = Vector3(sin(ang) * 0.05, 0.05 - 0.006 * absf(float(fi) - 2.0), -0.02)
				pl.rotation = Vector3(0.0, PI * 0.5 + ang, 0.16)
				root.add_child(pl)

		# === OUTFITS ===
		"bone_mask":
			var mask: MeshInstance3D = _box(Vector3(0.38, 0.26, 0.12), horn_mat)
			mask.position = Vector3(0.0, 0.04, 0.12)
			var stripe: MeshInstance3D = _box(Vector3(0.39, 0.06, 0.13), coat_mat)
			stripe.position = Vector3(0.0, 0.06, 0.12)
			root.add_child(mask)
			root.add_child(stripe)

		"drum_belt":
			var belt: MeshInstance3D = _cylinder(0.56, 0.10, wood_mat)
			var drum: MeshInstance3D = _cylinder(0.12, 0.18, accent_mat)
			drum.position = Vector3(0.48, 0.0, 0.18)
			root.add_child(belt)
			root.add_child(drum)

		"shoulderpads":
			var strap_mi: MeshInstance3D = MeshInstance3D.new()
			strap_mi.name = "PauldronStrap"
			var st_t: TorusMesh = TorusMesh.new()
			st_t.inner_radius = 0.18
			st_t.outer_radius = 0.23
			st_t.rings = 20
			st_t.ring_segments = 8
			strap_mi.mesh = st_t
			strap_mi.material_override = wood_mat
			strap_mi.scale = Vector3(1.22, 0.45, 1.08)
			strap_mi.position = Vector3(0.0, -0.04, 0.0)
			var pad: MeshInstance3D = _sphere(0.22, horn_mat)
			pad.name = "PauldronPlateMain"
			pad.scale = Vector3(1.22, 0.62, 1.08)
			var top_p: MeshInstance3D = _sphere(0.17, coat_mat)
			top_p.name = "PauldronPlateTop"
			top_p.scale = Vector3(1.12, 0.48, 0.96)
			top_p.position = Vector3(0.0, 0.085, 0.0)
			var boss_p: MeshInstance3D = _sphere(0.055, metal_mat)
			boss_p.name = "PauldronBoss"
			boss_p.position = Vector3(0.0, 0.155, 0.05)
			var spk_a: MeshInstance3D = _cone(0.046, 0.22, accent_mat)
			spk_a.name = "PauldronSpikeA"
			spk_a.position = Vector3(-0.08, 0.19, -0.02)
			spk_a.rotation.z = 0.28
			var spk_b: MeshInstance3D = _cone(0.046, 0.22, accent_mat)
			spk_b.name = "PauldronSpikeB"
			spk_b.position = Vector3(0.08, 0.19, -0.02)
			spk_b.rotation.z = -0.28
			root.add_child(strap_mi)
			root.add_child(pad)
			root.add_child(top_p)
			root.add_child(boss_p)
			root.add_child(spk_a)
			root.add_child(spk_b)

		"outfit_war_helm":
			var helm: MeshInstance3D = _sphere(0.30, metal_mat)
			helm.scale = Vector3(1.0, 0.85, 1.1)
			var crest_h: MeshInstance3D = _box(Vector3(0.06, 0.22, 0.34), coat_mat)
			crest_h.position = Vector3(0.0, 0.24, 0.0)
			root.add_child(helm)
			root.add_child(crest_h)

		"outfit_leaf_cape":
			var cape: MeshInstance3D = _box(Vector3(0.56, 0.05, 0.68), leaf_mat)
			cape.position = Vector3(0.0, 0.02, -0.26)
			cape.rotation.x = -0.35
			root.add_child(cape)

		"outfit_shaman_staff":
			var pole: MeshInstance3D = _cylinder(0.035, 0.95, wood_mat)
			pole.position = Vector3(0.0, 0.32, 0.0)
			var orb_s: MeshInstance3D = _sphere(0.13, glow_amber)
			orb_s.position = Vector3(0.0, 0.82, 0.0)
			root.add_child(pole)
			root.add_child(orb_s)

		"outfit_bead_necklace":
			for bi: int in range(8):
				var ang: float = float(bi) / 8.0 * TAU
				var bead: MeshInstance3D = _sphere(0.065, accent_mat if bi % 2 == 0 else glow_cyan)
				bead.position = Vector3(cos(ang) * 0.34, 0.0, sin(ang) * 0.34)
				root.add_child(bead)

		"outfit_totem_pack":
			var basket: MeshInstance3D = _cylinder(0.24, 0.38, wood_mat)
			basket.position = Vector3(0.0, 0.14, -0.10)
			var rim_b: MeshInstance3D = _cylinder(0.26, 0.06, accent_mat)
			rim_b.position = Vector3(0.0, 0.32, -0.10)
			root.add_child(basket)
			root.add_child(rim_b)

		"outfit_tribal_bracers":
			var cuff: MeshInstance3D = _cylinder(0.11, 0.16, horn_mat)
			root.add_child(cuff)

		"outfit_war_shield":
			var shield: MeshInstance3D = _cylinder(0.32, 0.06, wood_mat)
			shield.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			var boss: MeshInstance3D = _sphere(0.11, metal_mat)
			boss.position = Vector3(0.0, 0.0, 0.04)
			root.add_child(shield)
			root.add_child(boss)

		# === VEHICLES ===
		"veh_hull", "veh_cargo":
			var hull: MeshInstance3D = _box(Vector3(0.86, 0.24, 1.18), accent_mat if recipe == "veh_cargo" else skin_mat)
			hull.name = "VehHullBody"
			root.add_child(hull)
			var trim: MeshInstance3D = _box(Vector3(0.92, 0.11, 1.12), coat_mat)
			trim.name = "VehHullTrim"
			trim.position = Vector3(0.0, -0.10, 0.0)
			root.add_child(trim)
			if recipe == "veh_hull":
				var nose_hood: MeshInstance3D = _cone(0.46, 0.42, skin_mat)
				nose_hood.name = "VehHullNose"
				nose_hood.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				nose_hood.scale = Vector3(0.95, 1.0, 0.46)
				nose_hood.position = Vector3(0.0, -0.02, 0.72)
				root.add_child(nose_hood)
				var canopy: MeshInstance3D = _sphere(0.34, glass_mat)
				canopy.name = "VehHullCanopy"
				canopy.scale = Vector3(0.96, 0.56, 1.32)
				canopy.position = Vector3(0.0, 0.18, 0.14)
				root.add_child(canopy)
				var light_l: MeshInstance3D = _sphere(0.052, glow_cyan)
				light_l.name = "VehHullLightL"
				light_l.position = Vector3(-0.28, -0.01, 0.62)
				root.add_child(light_l)
				var light_r: MeshInstance3D = _sphere(0.052, glow_cyan)
				light_r.name = "VehHullLightR"
				light_r.position = Vector3(0.28, -0.01, 0.62)
				root.add_child(light_r)

		"veh_hull_speeder":
			var nose: MeshInstance3D = _cone(0.36, 1.15, skin_mat)
			nose.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			var canopy: MeshInstance3D = _sphere(0.26, glass_mat)
			canopy.scale = Vector3(0.9, 0.65, 1.3)
			canopy.position = Vector3(0.0, 0.18, -0.05)
			root.add_child(nose)
			root.add_child(canopy)

		"veh_hull_ship":
			var deck: MeshInstance3D = _box(Vector3(0.84, 0.32, 1.15), skin_mat)
			var prow: MeshInstance3D = _cone(0.42, 0.55, coat_mat)
			prow.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			prow.position = Vector3(0.0, 0.0, 0.80)
			root.add_child(deck)
			root.add_child(prow)

		"veh_wheel":
			var wheel: MeshInstance3D = _cylinder(0.26, 0.20, dark_mat)
			wheel.name = "VehWheelTire"
			wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			var hub: MeshInstance3D = _cylinder(0.125, 0.22, metal_mat)
			hub.name = "VehWheelHub"
			hub.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			var rim_t: TorusMesh = TorusMesh.new()
			rim_t.inner_radius = 0.135
			rim_t.outer_radius = 0.168
			rim_t.rings = 20
			rim_t.ring_segments = 8
			var rim_out: MeshInstance3D = MeshInstance3D.new()
			rim_out.name = "VehWheelRim"
			rim_out.mesh = rim_t
			rim_out.material_override = glow_cyan
			rim_out.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			rim_out.scale = Vector3(1.0, 0.45, 1.0)
			rim_out.position = Vector3(0.105, 0.0, 0.0)
			var rim_in: MeshInstance3D = MeshInstance3D.new()
			rim_in.name = "VehWheelRimIn"
			rim_in.mesh = rim_t
			rim_in.material_override = glow_cyan
			rim_in.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			rim_in.scale = Vector3(1.0, 0.45, 1.0)
			rim_in.position = Vector3(-0.105, 0.0, 0.0)
			var fender: MeshInstance3D = _box(Vector3(0.24, 0.05, 0.42), coat_mat)
			fender.name = "VehWheelFender"
			fender.position = Vector3(0.0, 0.27, 0.0)
			root.add_child(wheel)
			root.add_child(hub)
			root.add_child(rim_out)
			root.add_child(rim_in)
			root.add_child(fender)

		"veh_treads":
			var track: MeshInstance3D = _box(Vector3(0.22, 0.28, 0.86), dark_mat)
			var guard: MeshInstance3D = _box(Vector3(0.26, 0.08, 0.90), metal_mat)
			guard.position = Vector3(0.0, 0.16, 0.0)
			root.add_child(track)
			root.add_child(guard)

		"veh_sail":
			var mast: MeshInstance3D = _cylinder(0.04, 0.95, metal_mat)
			mast.position = Vector3(0.0, 0.45, 0.0)
			var cloth: MeshInstance3D = _box(Vector3(0.04, 0.68, 0.54), accent_mat)
			cloth.position = Vector3(0.0, 0.56, -0.06)
			root.add_child(mast)
			root.add_child(cloth)

		"veh_turret", "veh_cannon_heavy":
			var is_heavy: bool = (recipe == "veh_cannon_heavy")
			var base: MeshInstance3D = _cylinder(0.28 if is_heavy else 0.24, 0.20, metal_mat)
			base.name = "VehTurretBase"
			base.position = Vector3(0.0, 0.06, 0.0)
			var dome: MeshInstance3D = _sphere(0.26 if is_heavy else 0.22, coat_mat)
			dome.name = "VehTurretDome"
			dome.scale = Vector3(1.0, 0.72, 1.08)
			dome.position = Vector3(0.0, 0.18, 0.0)
			var optic: MeshInstance3D = _box(Vector3(0.18, 0.075, 0.10), glass_mat)
			optic.name = "VehTurretOptic"
			optic.position = Vector3(0.0, 0.22, 0.20)
			var b_rad: float = 0.080 if is_heavy else 0.052
			var b_len: float = 0.76 if is_heavy else 0.56
			var barrel: MeshInstance3D = _capsule(b_rad, b_len, dark_mat)
			barrel.name = "VehTurretBarrel"
			barrel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			barrel.position = Vector3(0.0, 0.17, b_len * 0.54)
			var muzzle: MeshInstance3D = MeshInstance3D.new()
			muzzle.name = "VehTurretMuzzle"
			var mz_t: TorusMesh = TorusMesh.new()
			mz_t.inner_radius = b_rad * 0.92
			mz_t.outer_radius = b_rad * 1.38
			mz_t.rings = 16
			mz_t.ring_segments = 8
			muzzle.mesh = mz_t
			muzzle.material_override = glow_cyan
			muzzle.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			muzzle.position = Vector3(0.0, 0.17, b_len * 0.96)
			root.add_child(base)
			root.add_child(dome)
			root.add_child(optic)
			root.add_child(barrel)
			root.add_child(muzzle)

		"veh_speaker":
			var dish: MeshInstance3D = _cone(0.28, 0.30, accent_mat)
			dish.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			dish.position = Vector3(0.0, 0.08, 0.08)
			var core_s: MeshInstance3D = _sphere(0.10, glow_amber)
			core_s.position = Vector3(0.0, 0.08, 0.18)
			root.add_child(dish)
			root.add_child(core_s)

		"veh_holo_projector":
			var pad_h: MeshInstance3D = _cylinder(0.22, 0.10, metal_mat)
			var holo_mat: StandardMaterial3D = make_solid_material(Color(0.35, 0.92, 1.0, 0.55), 0.18, 0.0, Color(0.20, 0.72, 0.88))
			holo_mat.emission_energy_multiplier = 0.46
			var holo: MeshInstance3D = _sphere(0.22, holo_mat)
			holo.position = Vector3(0.0, 0.32, 0.0)
			root.add_child(pad_h)
			root.add_child(holo)

		"veh_booster":
			var pipe_b: MeshInstance3D = _cylinder(0.12, 0.42, metal_mat)
			pipe_b.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			var flame_b: MeshInstance3D = _cone(0.10, 0.24, thruster_amber)
			flame_b.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			flame_b.position = Vector3(0.0, 0.0, -0.28)
			root.add_child(pipe_b)
			root.add_child(flame_b)

		# === BUILDINGS ===
		"bld_dome":
			var dome: MeshInstance3D = _sphere(0.56, accent_mat)
			dome.name = "BldDomeShell"
			var base_d: MeshInstance3D = _cylinder(0.60, 0.20, metal_mat)
			base_d.name = "BldDomeCollar"
			base_d.position = Vector3(0.0, -0.18, 0.0)
			var ring_d: MeshInstance3D = MeshInstance3D.new()
			ring_d.name = "BldDomeRing"
			var rd_t: TorusMesh = TorusMesh.new()
			rd_t.inner_radius = 0.55
			rd_t.outer_radius = 0.61
			rd_t.rings = 28
			rd_t.ring_segments = 8
			ring_d.mesh = rd_t
			ring_d.material_override = glow_cyan
			ring_d.scale = Vector3(1.0, 0.38, 1.0)
			ring_d.position = Vector3(0.0, -0.07, 0.0)
			var finial: MeshInstance3D = _cone(0.06, 0.42, metal_mat)
			finial.name = "BldDomeFinial"
			finial.position = Vector3(0.0, 0.62, 0.0)
			var beacon: MeshInstance3D = _sphere(0.085, glow_cyan)
			beacon.name = "BldDomeBeacon"
			beacon.position = Vector3(0.0, 0.86, 0.0)
			root.add_child(dome)
			root.add_child(base_d)
			root.add_child(ring_d)
			root.add_child(finial)
			root.add_child(beacon)
			for wi: int in range(4):
				var wang: float = float(wi) * (TAU / 4.0)
				var win_m: MeshInstance3D = _box(Vector3(0.14, 0.16, 0.05), glass_mat)
				win_m.name = "BldDomeWin_%d" % wi
				win_m.position = Vector3(sin(wang) * 0.59, -0.18, cos(wang) * 0.59)
				win_m.rotation.y = wang
				root.add_child(win_m)

		"bld_spire":
			var collar_s: MeshInstance3D = _cylinder(0.28, 0.18, coat_mat)
			collar_s.name = "BldSpireCollar"
			collar_s.position = Vector3(0.0, -0.06, 0.0)
			var spire: MeshInstance3D = _cone(0.24, 1.06, metal_mat)
			spire.name = "BldSpireShaft"
			spire.position = Vector3(0.0, 0.42, 0.0)
			var sring: MeshInstance3D = MeshInstance3D.new()
			sring.name = "BldSpireRing"
			var sr_t: TorusMesh = TorusMesh.new()
			sr_t.inner_radius = 0.14
			sr_t.outer_radius = 0.18
			sr_t.rings = 20
			sr_t.ring_segments = 8
			sring.mesh = sr_t
			sring.material_override = glow_cyan
			sring.scale = Vector3(1.0, 0.40, 1.0)
			sring.position = Vector3(0.0, 0.44, 0.0)
			var tip_s: MeshInstance3D = _sphere(0.085, glow_cyan)
			tip_s.name = "BldSpireTip"
			tip_s.position = Vector3(0.0, 0.98, 0.0)
			root.add_child(collar_s)
			root.add_child(spire)
			root.add_child(sring)
			root.add_child(tip_s)

		"bld_pipe":
			var pipe: MeshInstance3D = _cylinder(0.15, 0.80, dark_mat)
			pipe.position = Vector3(0.0, 0.36, 0.0)
			var band: MeshInstance3D = _cylinder(0.17, 0.08, accent_mat)
			band.position = Vector3(0.0, 0.62, 0.0)
			root.add_child(pipe)
			root.add_child(band)

		"bld_arch":
			var left_p: MeshInstance3D = _box(Vector3(0.16, 0.72, 0.22), accent_mat)
			left_p.position = Vector3(-0.28, 0.34, 0.0)
			var right_p: MeshInstance3D = _box(Vector3(0.16, 0.72, 0.22), accent_mat)
			right_p.position = Vector3(0.28, 0.34, 0.0)
			var top_bar: MeshInstance3D = _box(Vector3(0.78, 0.18, 0.26), coat_mat)
			top_bar.position = Vector3(0.0, 0.70, 0.0)
			var portal: MeshInstance3D = _box(Vector3(0.42, 0.56, 0.08), glass_mat)
			portal.name = "BldArchPortal"
			portal.position = Vector3(0.0, 0.28, 0.02)
			var crest: MeshInstance3D = _sphere(0.11, glow_amber)
			crest.name = "BldArchCrest"
			crest.position = Vector3(0.0, 0.84, 0.06)
			root.add_child(left_p)
			root.add_child(right_p)
			root.add_child(top_bar)
			root.add_child(portal)
			root.add_child(crest)

		"bld_wind_turbine":
			var pole_w: MeshInstance3D = _cylinder(0.07, 0.95, metal_mat)
			pole_w.position = Vector3(0.0, 0.45, 0.0)
			root.add_child(pole_w)
			var blade_mat: StandardMaterial3D = make_solid_material(Color(0.90, 0.90, 0.88), 0.52, 0.06)
			for bi: int in range(3):
				var blade: MeshInstance3D = _box(Vector3(0.08, 0.42, 0.03), blade_mat)
				var ang: float = float(bi) * (TAU / 3.0)
				blade.position = Vector3(sin(ang) * 0.20, 0.90 + cos(ang) * 0.20, 0.08)
				blade.rotation.z = -ang
				root.add_child(blade)

		"bld_solar_wing":
			var solar_mat: StandardMaterial3D = make_solid_material(Color(0.12, 0.28, 0.62), 0.26, 0.48, Color(0.07, 0.20, 0.46))
			solar_mat.emission_energy_multiplier = 0.36
			var panel: MeshInstance3D = _box(Vector3(0.68, 0.05, 0.38), solar_mat)
			panel.position = Vector3(0.32, 0.06, 0.0)
			panel.rotation.x = 0.28
			root.add_child(panel)

		"bld_balcony":
			var slab: MeshInstance3D = _box(Vector3(0.56, 0.08, 0.36), accent_mat)
			var rail: MeshInstance3D = _box(Vector3(0.58, 0.14, 0.04), metal_mat)
			rail.position = Vector3(0.0, 0.10, 0.17)
			root.add_child(slab)
			root.add_child(rail)

		"bld_clock_tower":
			var tower: MeshInstance3D = _box(Vector3(0.42, 1.05, 0.42), skin_mat)
			tower.position = Vector3(0.0, 0.48, 0.0)
			var face: MeshInstance3D = _cylinder(0.16, 0.04, glow_amber)
			face.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			face.position = Vector3(0.0, 0.78, 0.22)
			root.add_child(tower)
			root.add_child(face)

		"bld_greenhouse":
			var glass_g_mat: StandardMaterial3D = make_solid_material(Color(0.45, 0.95, 0.68, 0.62), 0.18, 0.06, Color(0.15, 0.52, 0.30))
			glass_g_mat.emission_energy_multiplier = 0.34
			var glass_g: MeshInstance3D = _sphere(0.44, glass_g_mat)
			glass_g.scale = Vector3(1.1, 0.85, 1.3)
			var tree_in: MeshInstance3D = _sphere(0.20, leaf_mat)
			root.add_child(tree_in)
			root.add_child(glass_g)

		"bld_monolith":
			var obelisk_mat: StandardMaterial3D = make_solid_material(Color(0.52, 0.35, 0.95), 0.28, 0.26, Color(0.30, 0.18, 0.74))
			obelisk_mat.emission_energy_multiplier = 0.46
			var obelisk: MeshInstance3D = _cone(0.22, 1.15, obelisk_mat)
			obelisk.position = Vector3(0.0, 0.52, 0.0)
			root.add_child(obelisk)

		# === SPACESHIPS ===
		"ship_cockpit":
			var glass: MeshInstance3D = _sphere(0.34, glass_mat)
			glass.scale = Vector3(1.0, 0.72, 1.25)
			var frame: MeshInstance3D = _cylinder(0.35, 0.08, metal_mat)
			frame.position = Vector3(0.0, -0.10, 0.0)
			root.add_child(glass)
			root.add_child(frame)

		"ship_hull_saucer":
			var disc: MeshInstance3D = _cylinder(0.86, 0.16, skin_mat)
			disc.name = "ShipSaucerDisc"
			var trim_s: MeshInstance3D = _cylinder(0.90, 0.075, coat_mat)
			trim_s.name = "ShipSaucerTrim"
			var rim_s: MeshInstance3D = MeshInstance3D.new()
			rim_s.name = "ShipSaucerRim"
			var rs_t: TorusMesh = TorusMesh.new()
			rs_t.inner_radius = 0.86
			rs_t.outer_radius = 0.92
			rs_t.rings = 36
			rs_t.ring_segments = 10
			rim_s.mesh = rs_t
			rim_s.material_override = glow_cyan
			rim_s.scale = Vector3(1.0, 0.42, 1.0)
			var dome_s: MeshInstance3D = _sphere(0.38, glass_mat)
			dome_s.name = "ShipSaucerDome"
			dome_s.scale = Vector3(1.0, 0.56, 1.08)
			dome_s.position = Vector3(0.0, 0.12, 0.0)
			root.add_child(disc)
			root.add_child(trim_s)
			root.add_child(rim_s)
			root.add_child(dome_s)

		"ship_hull_needle":
			var cone_n: MeshInstance3D = _cone(0.28, 1.10, metal_mat)
			cone_n.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			cone_n.position = Vector3(0.0, 0.0, 0.22)
			root.add_child(cone_n)

		"ship_wings":
			var wing_mesh: MeshInstance3D = _make_delta_wing_mesh(metal_mat)
			wing_mesh.name = "DeltaWingBody"
			root.add_child(wing_mesh)

			# Root fairing collar seated into the fuselage side
			var collar_w: MeshInstance3D = _box(Vector3(0.24, 0.145, 0.60), coat_mat)
			collar_w.position = Vector3(-0.04, 0.0, -0.02)
			root.add_child(collar_w)

			# Raised dorsal aero panel stripe (clay-tech accent)
			var stripe_w: MeshInstance3D = _box(Vector3(0.56, 0.028, 0.14), coat_mat)
			stripe_w.position = Vector3(0.32, 0.056, -0.10)
			stripe_w.rotation.y = 0.30
			stripe_w.rotation.z = 0.03
			root.add_child(stripe_w)

			# Glowing cyan leading-edge trim strip following the swept wing edge
			var le_start: Vector3 = Vector3(-0.02, 0.008, 0.345)
			var le_end: Vector3 = Vector3(0.84, 0.028, -0.115)
			var le_vec: Vector3 = le_end - le_start
			var le_strip: MeshInstance3D = _box(Vector3(le_vec.length(), 0.038, 0.046), glow_cyan)
			le_strip.position = (le_start + le_end) * 0.5
			le_strip.rotation.y = atan2(-le_vec.z, le_vec.x)
			le_strip.rotation.z = atan2(le_vec.y, Vector2(le_vec.x, le_vec.z).length())
			root.add_child(le_strip)

			# Swept upturned winglet fin + glowing tip beacon
			var fin_w: MeshInstance3D = _make_winglet_mesh(coat_mat)
			fin_w.position = Vector3(0.82, 0.022, -0.24)
			fin_w.rotation.z = -0.22
			root.add_child(fin_w)

			var tip_w: MeshInstance3D = _capsule(0.022, 0.20, glow_cyan)
			tip_w.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			tip_w.position = Vector3(0.872, 0.256, -0.35)
			root.add_child(tip_w)

		"ship_wings_ring":
			var ring_w: MeshInstance3D = MeshInstance3D.new()
			var tm_w: TorusMesh = TorusMesh.new()
			tm_w.inner_radius = 0.56
			tm_w.outer_radius = 0.68
			ring_w.mesh = tm_w
			ring_w.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			ring_w.material_override = glow_cyan
			root.add_child(ring_w)

		"ship_thruster", "ship_thruster_ion":
			var eng: MeshInstance3D = _cylinder(0.16, 0.38, metal_mat)
			eng.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			var flame_mat: Material = thruster_amber if recipe == "ship_thruster_ion" else thruster_cyan
			var flame: MeshInstance3D = _cone(0.13, 0.32, flame_mat)
			flame.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			flame.position = Vector3(0.0, 0.0, -0.30)
			root.add_child(eng)
			root.add_child(flame)

		"ship_beam":
			var ring: MeshInstance3D = MeshInstance3D.new()
			var tm: TorusMesh = TorusMesh.new()
			tm.inner_radius = 0.22
			tm.outer_radius = 0.32
			ring.mesh = tm
			ring.material_override = glow_cyan
			root.add_child(ring)

		"ship_radar_dish":
			var dish_r: MeshInstance3D = _cone(0.30, 0.16, metal_mat)
			dish_r.rotation_degrees = Vector3(135.0, 0.0, 0.0)
			var pin: MeshInstance3D = _capsule(0.025, 0.24, glow_amber)
			pin.position = Vector3(0.0, 0.10, 0.10)
			root.add_child(dish_r)
			root.add_child(pin)

		"ship_laser_turret":
			var pod: MeshInstance3D = _sphere(0.18, metal_mat)
			var gun_l: MeshInstance3D = _cylinder(0.035, 0.42, glow_cyan)
			gun_l.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			gun_l.position = Vector3(-0.07, 0.0, 0.24)
			var gun_r: MeshInstance3D = _cylinder(0.035, 0.42, glow_cyan)
			gun_r.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			gun_r.position = Vector3(0.07, 0.0, 0.24)
			root.add_child(pod)
			root.add_child(gun_l)
			root.add_child(gun_r)

		"ship_shield_gen":
			var core_g: MeshInstance3D = _sphere(0.20, metal_mat)
			var halo_mat: StandardMaterial3D = make_solid_material(Color(0.35, 0.85, 1.0, 0.42), 0.18, 0.0, Color(0.20, 0.68, 0.88))
			halo_mat.emission_energy_multiplier = 0.44
			var halo: MeshInstance3D = _sphere(0.28, halo_mat)
			root.add_child(core_g)
			root.add_child(halo)

		_:
			root.add_child(_sphere(0.15, accent_mat))

	return root


static func build_closed_spine_mesh(spine_nodes: Array) -> ArrayMesh:
	var base_mesh: ArrayMesh = SpineMeshBuilder.build_spine_mesh(spine_nodes)
	if base_mesh == null or base_mesh.get_surface_count() == 0:
		return base_mesh
	var radial_segs: int = 16
	var arrays: Array = base_mesh.surface_get_arrays(0)
	if arrays.size() < Mesh.ARRAY_MAX:
		return base_mesh
	var verts_v: Variant = arrays[Mesh.ARRAY_VERTEX]
	var norms_v: Variant = arrays[Mesh.ARRAY_NORMAL]
	var uvs_v: Variant = arrays[Mesh.ARRAY_TEX_UV]
	if not (verts_v is PackedVector3Array) or not (norms_v is PackedVector3Array) or not (uvs_v is PackedVector2Array):
		return base_mesh
	var verts: PackedVector3Array = verts_v as PackedVector3Array
	var norms: PackedVector3Array = norms_v as PackedVector3Array
	var uvs: PackedVector2Array = uvs_v as PackedVector2Array
	var ring_vert_count: int = radial_segs * 6
	if verts.size() < ring_vert_count * 2 or norms.size() != verts.size() or uvs.size() != verts.size():
		return base_mesh
	for check_i: int in range(ring_vert_count):
		if not _is_finite_v3(verts[check_i]) or not _is_finite_v3(norms[check_i]):
			return base_mesh
	var orig_back_start: int = verts.size() - ring_vert_count
	for check_i: int in range(orig_back_start, verts.size()):
		if not _is_finite_v3(verts[check_i]) or not _is_finite_v3(norms[check_i]):
			return base_mesh

	# Compute interior centroid for guaranteed outward cap winding
	var body_center: Vector3 = Vector3.ZERO
	var sample_step: int = maxi(1, verts.size() / 64)
	var sample_count: int = 0
	for si: int in range(0, verts.size(), sample_step):
		var sv: Vector3 = verts[si]
		if _is_finite_v3(sv):
			body_center += sv
			sample_count += 1
	if sample_count > 0:
		body_center /= float(sample_count)

	# Collect front rim ring edges (first quad row: a0 at +0, a1 at +1 of each 6-vert quad)
	var front_center: Vector3 = Vector3.ZERO
	var front_edges: Array[Array] = []
	for q: int in range(radial_segs):
		var base_i: int = q * 6
		var a0: Vector3 = verts[base_i]
		var a1: Vector3 = verts[base_i + 1]
		var u0: float = uvs[base_i].x if is_finite(uvs[base_i].x) else 0.0
		var u1: float = uvs[base_i + 1].x if is_finite(uvs[base_i + 1].x) else 0.0
		front_center += a0
		front_edges.append([a0, a1, u0, u1])
	front_center /= float(radial_segs)

	var front_dir: Vector3 = _safe_norm(front_center - body_center, Vector3.BACK)

	var front_rad: float = 0.0
	for fe: Array in front_edges:
		front_rad += (fe[0] as Vector3).distance_to(front_center)
	front_rad /= float(radial_segs)
	if not is_finite(front_rad):
		front_rad = 0.0
	var front_pole: Vector3 = front_center + front_dir * maxf(0.006, front_rad * 0.35)

	# Smooth rim normal orientation along pole direction to eliminate dark seam dot
	for q: int in range(radial_segs):
		var base_i: int = q * 6
		for off: int in [0, 1, 3]:
			var vi: int = base_i + off
			norms[vi] = _safe_norm(norms[vi] + front_dir * 0.85, front_dir)

	for fe: Array in front_edges:
		var a0: Vector3 = fe[0] as Vector3
		var a1: Vector3 = fe[1] as Vector3
		var u0: float = float(fe[2])
		var u1: float = float(fe[3])
		var fn: Vector3 = (a0 - front_pole).cross(a1 - front_pole)
		if fn.dot(front_dir) < 0.0:
			var tmp_v: Vector3 = a0
			a0 = a1
			a1 = tmp_v
			var tmp_u: float = u0
			u0 = u1
			u1 = tmp_u
		var n0: Vector3 = _safe_norm(front_dir * 0.65 + _safe_norm(a0 - front_center, front_dir) * 0.35, front_dir)
		var n1: Vector3 = _safe_norm(front_dir * 0.65 + _safe_norm(a1 - front_center, front_dir) * 0.35, front_dir)
		verts.append(front_pole)
		norms.append(front_dir)
		uvs.append(Vector2((u0 + u1) * 0.5, 0.0))
		verts.append(a1)
		norms.append(n1)
		uvs.append(Vector2(u1, 0.0))
		verts.append(a0)
		norms.append(n0)
		uvs.append(Vector2(u0, 0.0))

	# Collect back rim ring edges (last quad row: b1 at +2/+4, b0 at +5 of each 6-vert quad)
	var back_start: int = verts.size() - ring_vert_count - (radial_segs * 3)
	if back_start < 0:
		return base_mesh
	var back_center: Vector3 = Vector3.ZERO
	var back_edges: Array[Array] = []
	for q: int in range(radial_segs):
		var base_i: int = back_start + q * 6
		var b1: Vector3 = verts[base_i + 2]
		var b0: Vector3 = verts[base_i + 5]
		var u0: float = uvs[base_i + 5].x if is_finite(uvs[base_i + 5].x) else 0.0
		var u1: float = uvs[base_i + 2].x if is_finite(uvs[base_i + 2].x) else 0.0
		back_center += b0
		back_edges.append([b0, b1, u0, u1])
	back_center /= float(radial_segs)

	var back_dir: Vector3 = _safe_norm(back_center - body_center, Vector3.FORWARD)

	var back_rad: float = 0.0
	for be: Array in back_edges:
		back_rad += (be[0] as Vector3).distance_to(back_center)
	back_rad /= float(radial_segs)
	if not is_finite(back_rad):
		back_rad = 0.0
	var back_pole: Vector3 = back_center + back_dir * maxf(0.006, back_rad * 0.35)

	for q: int in range(radial_segs):
		var base_i: int = back_start + q * 6
		for off: int in [2, 4, 5]:
			var vi: int = base_i + off
			norms[vi] = _safe_norm(norms[vi] + back_dir * 0.85, back_dir)

	for be: Array in back_edges:
		var b0: Vector3 = be[0] as Vector3
		var b1: Vector3 = be[1] as Vector3
		var u0: float = float(be[2])
		var u1: float = float(be[3])
		var bn: Vector3 = (b1 - back_pole).cross(b0 - back_pole)
		if bn.dot(back_dir) < 0.0:
			var tmp_v: Vector3 = b0
			b0 = b1
			b1 = tmp_v
			var tmp_u: float = u0
			u0 = u1
			u1 = tmp_u
		var n0: Vector3 = _safe_norm(back_dir * 0.65 + _safe_norm(b0 - back_center, back_dir) * 0.35, back_dir)
		var n1: Vector3 = _safe_norm(back_dir * 0.65 + _safe_norm(b1 - back_center, back_dir) * 0.35, back_dir)
		verts.append(back_pole)
		norms.append(back_dir)
		uvs.append(Vector2((u0 + u1) * 0.5, 1.0))
		verts.append(b0)
		norms.append(n0)
		uvs.append(Vector2(u0, 1.0))
		verts.append(b1)
		norms.append(n1)
		uvs.append(Vector2(u1, 1.0))

	var out_arrays: Array = []
	out_arrays.resize(Mesh.ARRAY_MAX)
	out_arrays[Mesh.ARRAY_VERTEX] = verts
	out_arrays[Mesh.ARRAY_NORMAL] = norms
	out_arrays[Mesh.ARRAY_TEX_UV] = uvs
	var out_mesh: ArrayMesh = ArrayMesh.new()
	out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
	return out_mesh


static func _make_delta_wing_mesh(mat: Material) -> MeshInstance3D:
	# Swept bevelled delta airfoil extending from root (x=-0.12) to wingtip (x=+0.86)
	var rings: Array[PackedVector3Array] = []
	var sections: Array[Array] = [
		# [x, z_lead, z_trail, half_thick, y_offset]
		[-0.12, 0.35, -0.35, 0.056, 0.0],
		[0.08, 0.33, -0.34, 0.052, 0.002],
		[0.44, 0.14, -0.31, 0.036, 0.012],
		[0.86, -0.11, -0.38, 0.018, 0.028],
	]
	for sec: Array in sections:
		var x: float = float(sec[0])
		var zl: float = float(sec[1])
		var zt: float = float(sec[2])
		var ht: float = float(sec[3])
		var yo: float = float(sec[4])
		var z_mid_f: float = lerpf(zl, zt, 0.24)
		var z_mid_b: float = lerpf(zl, zt, 0.72)
		# 8-point chamfered hexagonal airfoil cross-section (sleek bevelled low-poly clay-tech)
		var ring: PackedVector3Array = PackedVector3Array()
		ring.append(Vector3(x, yo + ht * 0.26, zl))
		ring.append(Vector3(x, yo + ht, z_mid_f))
		ring.append(Vector3(x, yo + ht * 0.86, z_mid_b))
		ring.append(Vector3(x, yo + ht * 0.20, zt))
		ring.append(Vector3(x, yo - ht * 0.20, zt))
		ring.append(Vector3(x, yo - ht * 0.72, z_mid_b))
		ring.append(Vector3(x, yo - ht * 0.82, z_mid_f))
		ring.append(Vector3(x, yo - ht * 0.26, zl))
		rings.append(ring)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _build_lofted_mesh(rings)
	mi.material_override = mat
	return mi


static func _make_winglet_mesh(mat: Material) -> MeshInstance3D:
	var rings: Array[PackedVector3Array] = []
	var sections: Array[Array] = [
		# [y, z_lead, z_trail, half_thick]
		[0.0, 0.14, -0.14, 0.020],
		[0.14, 0.05, -0.18, 0.015],
		[0.24, -0.02, -0.20, 0.010],
	]
	for sec: Array in sections:
		var y: float = float(sec[0])
		var zl: float = float(sec[1])
		var zt: float = float(sec[2])
		var ht: float = float(sec[3])
		var z_mid: float = lerpf(zl, zt, 0.35)
		var ring: PackedVector3Array = PackedVector3Array()
		ring.append(Vector3(ht, y, z_mid))
		ring.append(Vector3(0.0, y, zl))
		ring.append(Vector3(-ht, y, z_mid))
		ring.append(Vector3(-ht * 0.35, y, zt))
		ring.append(Vector3(ht * 0.35, y, zt))
		rings.append(ring)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _build_lofted_mesh(rings)
	mi.material_override = mat
	return mi


static func _make_sculpted_jaw_mesh(half_w: float, height: float, length: float, is_upper: bool, mat: Material) -> MeshInstance3D:
	var safe_w: float = _safe_pos_float(half_w, 0.14, 0.001)
	var safe_h: float = _safe_pos_float(height, 0.08, 0.001)
	var safe_l: float = _safe_pos_float(length, 0.24, 0.001)
	var rings: Array[PackedVector3Array] = []
	var ring_pts: int = 14
	var stations: int = 7
	var sign_y: float = 1.0 if is_upper else -1.0
	for si: int in range(stations):
		var t: float = float(si) / float(stations - 1)
		var z: float = t * safe_l
		var w_prof: float = sin(clampf(0.18 + t * 0.82, 0.0, 1.0) * PI * 0.82)
		var cur_w: float = maxf(0.018, safe_w * (1.0 - t * 0.58) * (0.78 + 0.28 * w_prof))
		var cur_h: float = maxf(0.014, safe_h * (1.0 - t * 0.62) * (0.85 + 0.22 * sin(t * PI)))
		var y_center: float = sign_y * cur_h * 0.32 * (1.0 - t * 0.45)
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(ring_pts):
			var ang: float = float(j) / float(ring_pts) * TAU
			var cx: float = cos(ang) * cur_w
			var sy: float = sin(ang)
			# Flatten gumline side, round outer dome side
			var y_off: float = sy * cur_h * (0.95 if (sy * sign_y) > 0.0 else 0.38)
			ring.append(Vector3(cx, y_center + y_off, z))
		rings.append(ring)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _build_lofted_mesh(rings)
	mi.material_override = mat
	return mi


static func _make_curved_fang_mesh(base_r: float, length: float, mat: Material) -> MeshInstance3D:
	var safe_r: float = _safe_pos_float(base_r, 0.02, 0.001)
	var safe_l: float = _safe_pos_float(length, 0.08, 0.001)
	var rings: Array[PackedVector3Array] = []
	var ring_pts: int = 10
	var stations: int = 5
	for si: int in range(stations):
		var t: float = float(si) / float(stations - 1)
		var rad: float = maxf(0.003, safe_r * pow(1.0 - t * 0.92, 1.15))
		var y: float = -t * safe_l
		var z_curve: float = -sin(t * PI * 0.55) * (safe_l * 0.22)
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(ring_pts):
			var ang: float = float(j) / float(ring_pts) * TAU
			ring.append(Vector3(cos(ang) * rad, y, z_curve + sin(ang) * rad))
		rings.append(ring)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _build_lofted_mesh(rings)
	mi.material_override = mat
	return mi


static func _make_duckbill_mesh(half_w: float, height: float, length: float, is_upper: bool, mat: Material) -> MeshInstance3D:
	var safe_w: float = _safe_pos_float(half_w, 0.14, 0.001)
	var safe_h: float = _safe_pos_float(height, 0.04, 0.001)
	var safe_l: float = _safe_pos_float(length, 0.30, 0.001)
	var rings: Array[PackedVector3Array] = []
	var ring_pts: int = 14
	var stations: int = 8
	var sign_y: float = 1.0 if is_upper else -1.0
	for si: int in range(stations):
		var t: float = float(si) / float(stations - 1)
		var z: float = t * safe_l
		# Spatulate duckbill contour: narrows slightly past base, flares into broad spoon, rounds to tip
		var flare: float = 1.0 - 0.14 * sin(t * PI) + 0.24 * sin(clampf((t - 0.35) / 0.55, 0.0, 1.0) * PI)
		var tip_taper: float = sqrt(maxf(0.02, 1.0 - pow(maxf(0.0, (t - 0.65) / 0.35), 2.0)))
		var cur_w: float = maxf(0.016, safe_w * flare * tip_taper)
		var cur_h: float = maxf(0.009, safe_h * (1.0 - t * 0.52) * (0.88 + 0.20 * sin(t * PI)))
		var y_arch: float = sign_y * (0.010 * sin(t * PI)) + (0.014 * pow(t, 2.0) if not is_upper else -0.008 * pow(t, 2.2))
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(ring_pts):
			var ang: float = float(j) / float(ring_pts) * TAU
			var cx: float = cos(ang) * cur_w
			var sy: float = sin(ang)
			var dome: float = 1.05 if (sy * sign_y) > 0.0 else 0.35
			ring.append(Vector3(cx, y_arch + sy * cur_h * dome, z))
		rings.append(ring)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _build_lofted_mesh(rings)
	mi.material_override = mat
	return mi


static func _make_swept_blade_mesh(span_x: float, max_chord: float, max_thick: float, sweep_z: float, arch_y: float, mat: Material) -> MeshInstance3D:
	var safe_span: float = _safe_pos_float(span_x, 0.60, 0.001)
	var safe_chord: float = _safe_pos_float(max_chord, 0.30, 0.001)
	var safe_thick: float = _safe_pos_float(max_thick, 0.02, 0.001)
	var safe_sweep: float = sweep_z if is_finite(sweep_z) else 0.0
	var safe_arch: float = arch_y if is_finite(arch_y) else 0.0
	var rings: Array[PackedVector3Array] = []
	var ring_pts: int = 14
	var stations: int = 9
	for si: int in range(stations):
		var t: float = float(si) / float(stations - 1)
		var x: float = t * safe_span
		# Organic teardrop airfoil chord along span
		var chord_env: float = sin(pow(clampf(0.10 + t * 0.90, 0.0, 1.0), 0.72) * PI * 0.94)
		var half_c: float = maxf(0.015, safe_chord * 0.5 * (0.28 + 0.85 * chord_env))
		var half_th: float = maxf(0.004, safe_thick * 0.5 * (1.0 - t * 0.72) * (0.65 + 0.35 * chord_env))
		var z_off: float = safe_sweep * pow(t, 1.35)
		var y_off: float = safe_arch * sin(t * PI)
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(ring_pts):
			var ang: float = float(j) / float(ring_pts) * TAU
			var cz: float = cos(ang)
			var sy: float = sin(ang)
			# Airfoil pinch at trailing edge (cz < 0) and smooth rounded leading edge (cz > 0)
			var airfoil_th: float = half_th * (0.72 + 0.28 * cz)
			ring.append(Vector3(x, y_off + sy * airfoil_th, z_off + cz * half_c))
		rings.append(ring)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _build_lofted_mesh(rings)
	mi.material_override = mat
	return mi


## Skin of a bat wing: straight in front, scalloped behind between the fingers.
static func _make_bat_membrane(mat: Material) -> MeshInstance3D:
	var rings: Array[PackedVector3Array] = []
	for si: int in range(19):
		var t: float = float(si) / 18.0
		var front: Vector3 = Vector3(0.0, 0.0, 0.02).lerp(Vector3(0.40, 0.21, 0.12), t / 0.45) if t < 0.45 else Vector3(0.40, 0.21, 0.12).lerp(Vector3(0.90, 0.09, -0.10), (t - 0.45) / 0.55)
		var rear: float = lerpf(-0.26, -0.44, smoothstep(0.0, 0.42, t)) if t < 0.42 else lerpf(-0.44, -0.12, pow((t - 0.42) / 0.58, 1.5))
		rear += 0.075 * absf(sin(t * PI * 3.0))
		var deep: float = maxf(0.012, front.z - rear)
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(12):
			var ang: float = float(j) / 12.0 * TAU
			var along: float = 0.5 - 0.5 * cos(ang)
			# The skin sags towards the back.
			ring.append(Vector3(front.x, front.y - along * front.y * 0.55 + sin(ang) * 0.008, front.z - along * deep))
		rings.append(ring)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _build_lofted_mesh(rings)
	mi.material_override = mat
	return mi


static func _bone_between(from: Vector3, to: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var way: Vector3 = to - from
	var bone: MeshInstance3D = _capsule(radius, way.length() + radius, mat)
	bone.position = (from + to) * 0.5
	bone.quaternion = Quaternion(Vector3.UP, way.normalized())
	return bone


static func _build_lofted_mesh(rings: Array[PackedVector3Array]) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	if rings.size() < 2 or rings[0].size() < 3:
		return mesh

	var stations: int = rings.size()
	var m: int = rings[0].size()
	for si: int in range(stations):
		var ring_chk: PackedVector3Array = rings[si]
		if ring_chk.size() < m:
			return mesh
		for j: int in range(m):
			if not _is_finite_v3(ring_chk[j]):
				return mesh

	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()

	for si: int in range(stations):
		var v_uv: float = float(si) / float(stations - 1)
		var ring: PackedVector3Array = rings[si]
		for j: int in range(m):
			verts.append(ring[j])
			uvs.append(Vector2(float(j) / float(m), v_uv))

	# Cap centers at start and end stations
	var start_center: Vector3 = Vector3.ZERO
	var end_center: Vector3 = Vector3.ZERO
	for j: int in range(m):
		start_center += rings[0][j]
		end_center += rings[stations - 1][j]
	start_center /= float(m)
	end_center /= float(m)

	var start_cap_idx: int = verts.size()
	verts.append(start_center)
	uvs.append(Vector2(0.5, 0.0))

	var end_cap_idx: int = verts.size()
	verts.append(end_center)
	uvs.append(Vector2(0.5, 1.0))

	# Side quad strips
	for si: int in range(stations - 1):
		var row0: int = si * m
		var row1: int = (si + 1) * m
		for j: int in range(m):
			var j_next: int = (j + 1) % m
			var a: int = row0 + j
			var b: int = row0 + j_next
			var c: int = row1 + j_next
			var d: int = row1 + j
			indices.append(a)
			indices.append(b)
			indices.append(c)
			indices.append(a)
			indices.append(c)
			indices.append(d)

	# End caps
	for j: int in range(m):
		var j_next: int = (j + 1) % m
		indices.append(start_cap_idx)
		indices.append(j_next)
		indices.append(j)
		var last_row: int = (stations - 1) * m
		indices.append(end_cap_idx)
		indices.append(last_row + j)
		indices.append(last_row + j_next)

	# Compute smooth vertex normals across all triangles
	var norms: PackedVector3Array = PackedVector3Array()
	norms.resize(verts.size())
	for vi: int in range(verts.size()):
		norms[vi] = Vector3.ZERO

	var tri_count: int = indices.size() / 3
	for ti: int in range(tri_count):
		var i0: int = indices[ti * 3]
		var i1: int = indices[ti * 3 + 1]
		var i2: int = indices[ti * 3 + 2]
		var p0: Vector3 = verts[i0]
		var p1: Vector3 = verts[i1]
		var p2: Vector3 = verts[i2]
		var fn: Vector3 = (p2 - p0).cross(p1 - p0)
		norms[i0] += fn
		norms[i1] += fn
		norms[i2] += fn

	for vi: int in range(norms.size()):
		norms[vi] = _safe_norm(norms[vi], Vector3.UP)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _make_socket_collar(radius: float, stretch: Vector3, offset: Vector3, skin_mat: Material) -> MeshInstance3D:
	var collar: MeshInstance3D = _sphere(radius, skin_mat)
	collar.name = "SocketCollar"
	collar.scale = Vector3(
		_safe_pos_float(stretch.x, 1.0, 0.001),
		_safe_pos_float(stretch.y, 1.0, 0.001),
		_safe_pos_float(stretch.z, 1.0, 0.001)
	)
	collar.position = _safe_vec3(offset, Vector3.ZERO)
	return collar


static func _make_cornea_glint_material() -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = Color(0.96, 0.97, 1.0, 1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.roughness = 0.04
	m.metallic = 0.0
	return m


static func _sphere(r: float, mat: Material) -> MeshInstance3D:
	var safe_r: float = _safe_pos_float(r, 0.1, 0.001)
	var mi: MeshInstance3D = MeshInstance3D.new()
	var m: SphereMesh = SphereMesh.new()
	m.radius = safe_r
	m.height = safe_r * 2.0
	m.radial_segments = 16
	m.rings = 10
	mi.mesh = m
	mi.material_override = mat
	return mi


static func _capsule(r: float, h: float, mat: Material) -> MeshInstance3D:
	var safe_r: float = _safe_pos_float(r, 0.05, 0.001)
	var safe_h: float = _safe_pos_float(h, safe_r * 2.1, safe_r * 2.1)
	var mi: MeshInstance3D = MeshInstance3D.new()
	var m: CapsuleMesh = CapsuleMesh.new()
	m.radius = safe_r
	m.height = safe_h
	m.radial_segments = 12
	m.rings = 6
	mi.mesh = m
	mi.material_override = mat
	return mi


static func _box(sz: Vector3, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var m: BoxMesh = BoxMesh.new()
	m.size = Vector3(
		_safe_pos_float(sz.x, 0.1, 0.001),
		_safe_pos_float(sz.y, 0.1, 0.001),
		_safe_pos_float(sz.z, 0.1, 0.001)
	)
	mi.mesh = m
	mi.material_override = mat
	return mi


static func _cone(r: float, h: float, mat: Material) -> MeshInstance3D:
	var safe_r: float = _safe_pos_float(r, 0.05, 0.001)
	var safe_h: float = _safe_pos_float(h, 0.1, 0.001)
	var mi: MeshInstance3D = MeshInstance3D.new()
	var m: CylinderMesh = CylinderMesh.new()
	m.top_radius = 0.005
	m.bottom_radius = safe_r
	m.height = safe_h
	m.radial_segments = 12
	mi.mesh = m
	mi.material_override = mat
	return mi


static func _cylinder(r: float, h: float, mat: Material) -> MeshInstance3D:
	var safe_r: float = _safe_pos_float(r, 0.05, 0.001)
	var safe_h: float = _safe_pos_float(h, 0.1, 0.001)
	var mi: MeshInstance3D = MeshInstance3D.new()
	var m: CylinderMesh = CylinderMesh.new()
	m.top_radius = safe_r
	m.bottom_radius = safe_r
	m.height = safe_h
	m.radial_segments = 14
	mi.mesh = m
	mi.material_override = mat
	return mi


static func _safe_float(v: Variant, fallback: float) -> float:
	if v is float or v is int:
		var f: float = float(v)
		return f if is_finite(f) else fallback
	if v is String and (v as String).is_valid_float():
		var fs: float = float(v)
		return fs if is_finite(fs) else fallback
	return fallback


static func _safe_pos_float(v: float, fallback: float, min_val: float = 0.001) -> float:
	if is_finite(v):
		return maxf(v, min_val)
	return maxf(fallback, min_val)


static func _is_finite_v3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


static func _safe_vec3(v: Vector3, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	return v if _is_finite_v3(v) else fallback


static func _safe_norm(v: Vector3, fallback: Vector3) -> Vector3:
	if _is_finite_v3(v):
		var len_sq: float = v.length_squared()
		if is_finite(len_sq) and len_sq > 0.000001:
			var n: Vector3 = v.normalized()
			if _is_finite_v3(n):
				return n
	return fallback


static func _safe_color(col: Color, fallback: Color = Color.WHITE) -> Color:
	if is_finite(col.r) and is_finite(col.g) and is_finite(col.b) and is_finite(col.a):
		return col
	return fallback


static func _to_vec3(v: Variant) -> Vector3:
	if v is Vector3:
		var vec: Vector3 = v as Vector3
		return Vector3(
			vec.x if is_finite(vec.x) else 0.0,
			vec.y if is_finite(vec.y) else 0.0,
			vec.z if is_finite(vec.z) else 0.0
		)
	if v is Array and v.size() >= 3:
		var arr: Array = v as Array
		return Vector3(
			_safe_float(arr[0], 0.0),
			_safe_float(arr[1], 0.0),
			_safe_float(arr[2], 0.0)
		)
	return Vector3.ZERO
