extends RefCounted

## Joins the rigid pieces of a model that share a material, so it needs far fewer draw calls.
## Joints and everything below them stay movable. Plain colours even share one surface: their
## values go into a small palette and every vertex remembers its place in it.

const FUSABLE_SHADERS: Array[String] = ["res://src/shaders/clay_skin.gdshader", "res://src/shaders/cell_membrane.gdshader"]

const PAINT_SHADER: Shader = preload("res://src/shaders/paint_box.gdshader")
## As many colours as the palette in the shader holds.
const POTS: int = 16

static var _paints: Dictionary = {}

## Shared results for models that look the same every time, by key.
static var _cache: Dictionary = {}


## Fuses a model from a file. Models with the same key must be coloured the same way.
static func fuse_model(root: Node3D, key: String) -> void:
	if root == null or not is_instance_valid(root):
		return
	var pieces: Array[Dictionary] = []
	_collect(root, Transform3D.IDENTITY, pieces, [])
	if not _cache.has(key):
		var groups: Array[Dictionary] = _group(pieces, true)
		var meshes: Dictionary = _build(groups)
		var paints: Dictionary = _materials(groups)
		for shadow: int in meshes:
			for s: int in range((paints[shadow] as Array).size()):
				(meshes[shadow] as ArrayMesh).surface_set_material(s, paints[shadow][s])
		_cache[key] = meshes
	_replace(root, pieces, _cache[key])


## Fuses every part of a creature on its own, because the animator moves whole parts.
static func fuse_creature(actor: Node3D) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var body: Node = actor.get_node_or_null("BodyRoot")
	if body == null:
		return
	for part: Node in body.get_children():
		if part is Node3D and not (part is MeshInstance3D):
			_fuse_frame(part as Node3D, str(part.get_meta("part_id", "")))


## A part has the same shape on every creature, only its materials differ. So the shape is
## fused once and shared, and each creature puts its own materials on it.
static func _fuse_frame(frame: Node3D, part_key: String) -> void:
	var pieces: Array[Dictionary] = []
	var joints: Array[Node3D] = []
	_collect(frame, Transform3D.IDENTITY, pieces, joints)
	if pieces.size() > 1:
		var groups: Array[Dictionary] = _group(pieces, false)
		var layout: Array = groups.map(func(g: Dictionary) -> Array: return [g["shadow"], g["paint"], g["plan"]])
		var key: Array = [part_key, layout]
		if part_key.is_empty() or not _cache.has(key):
			_cache[key] = _build(groups)
		_replace(frame, pieces, _cache[key], _materials(groups))
	for joint: Node3D in joints:
		_fuse_frame(joint, "%s/%s" % [part_key, joint.name])


static func _collect(node: Node3D, to_frame: Transform3D, pieces: Array[Dictionary], joints: Array) -> void:
	for child: Node in node.get_children():
		var n: Node3D = child as Node3D
		# Tools in the hand get swapped later on.
		if n == null or not n.visible or str(n.name).begins_with("HeldTool"):
			continue
		if str(n.name).ends_with("Joint"):
			joints.append(n)
			continue
		var here: Transform3D = to_frame * n.transform
		var mi: MeshInstance3D = n as MeshInstance3D
		# A mirrored piece would turn inside out, a skinned one would stop moving.
		if mi != null and mi.mesh != null and mi.skin == null and here.basis.determinant() > 0.0 and _is_plain(mi):
			pieces.append({"node": mi, "xform": here})
		_collect(n, here, pieces, joints)


static func _is_plain(mi: MeshInstance3D) -> bool:
	for s: int in range(mi.mesh.get_surface_count()):
		var mat: Material = _material_of(mi, s)
		# Eyes and similar shaders draw relative to the centre of their own mesh.
		if mat is ShaderMaterial and not FUSABLE_SHADERS.has((mat as ShaderMaterial).shader.resource_path):
			return false
	return mi.mesh.get_surface_count() > 0


static func _material_of(mi: MeshInstance3D, surface: int) -> Material:
	return mi.material_override if mi.material_override != null else mi.get_active_material(surface)


## Sorts all surfaces into those that can be drawn together. "plan" lists piece, surface and pot.
static func _group(pieces: Array[Dictionary], by_value: bool) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var open: Dictionary = {}
	var signatures: Dictionary = {}
	for i: int in range(pieces.size()):
		var mi: MeshInstance3D = pieces[i]["node"]
		var shadow: int = int(mi.cast_shadow)
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: Material = _material_of(mi, s)
			var paint: bool = _is_paint(mat)
			var id: Variant = mat
			if by_value and mat != null and not paint:
				if not signatures.has(mat):
					signatures[mat] = _signature(mat)
				id = signatures[mat]
			var key: Array = ["paint" if paint else id, shadow]
			if paint and open.has(key):
				var pots: Array = open[key]["mats"]
				if pots.size() >= POTS and not pots.has(mat):
					open.erase(key)
			if not open.has(key):
				open[key] = {"shadow": shadow, "paint": paint, "mats": [], "plan": [], "pieces": pieces}
				groups.append(open[key])
			var group: Dictionary = open[key]
			var mats: Array = group["mats"]
			if mats.is_empty() or (paint and not mats.has(mat)):
				mats.append(mat)
			(group["plan"] as Array).append_array([i, s, mats.find(mat) if paint else 0])
	return groups


## Plain opaque colour without textures or other tricks?
static func _is_paint(mat: Material) -> bool:
	var m: StandardMaterial3D = mat as StandardMaterial3D
	return (m != null and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL
		and m.cull_mode == BaseMaterial3D.CULL_BACK and m.next_pass == null and m.albedo_texture == null and m.roughness_texture == null
		and m.metallic_texture == null and m.emission_texture == null and m.blend_mode == BaseMaterial3D.BLEND_MODE_MIX
		and not (m.vertex_color_use_as_albedo or m.normal_enabled or m.clearcoat_enabled or m.subsurf_scatter_enabled or m.backlight_enabled
		or m.ao_enabled or m.grow or m.no_depth_test or m.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or m.anisotropy_enabled
		or m.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED or m.diffuse_mode != BaseMaterial3D.DIFFUSE_BURLEY
		or m.specular_mode != BaseMaterial3D.SPECULAR_SCHLICK_GGX or m.emission_operator != BaseMaterial3D.EMISSION_OP_ADD
		or m.render_priority != 0 or m.depth_draw_mode != BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY))


## The materials of the fused surfaces, by shadow setting, in the order of the groups.
static func _materials(groups: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for group: Dictionary in groups:
		if not out.has(group["shadow"]):
			out[group["shadow"]] = []
		var mats: Array = group["mats"]
		(out[group["shadow"]] as Array).append(_paint_box(mats) if group["paint"] else mats[0])
	return out


## One material for up to POTS plain colours. Creatures with the same colours share it.
static func _paint_box(mats: Array) -> Material:
	if mats.size() == 1:
		return mats[0]
	var tint: PackedColorArray = PackedColorArray()
	var glow: PackedColorArray = PackedColorArray()
	var gloss: PackedVector4Array = PackedVector4Array()
	for m: StandardMaterial3D in mats:
		tint.append(Color(m.albedo_color, m.roughness))
		glow.append(Color(m.emission, m.emission_energy_multiplier) if m.emission_enabled else Color(0.0, 0.0, 0.0, 0.0))
		gloss.append(Vector4(m.metallic, m.metallic_specular, m.rim if m.rim_enabled else 0.0, m.rim_tint if m.rim_enabled else 0.0))
	tint.resize(POTS)
	glow.resize(POTS)
	gloss.resize(POTS)
	var key: Array = [tint, glow, gloss]
	if not _paints.has(key):
		if _paints.size() > 400:
			_paints.clear()
		var box: ShaderMaterial = ShaderMaterial.new()
		box.shader = PAINT_SHADER
		box.set_shader_parameter("tint", tint)
		box.set_shader_parameter("glow", glow)
		box.set_shader_parameter("gloss", gloss)
		_paints[key] = box
	return _paints[key]


## Returns one mesh for pieces with a shadow and one for those without.
static func _build(groups: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for group: Dictionary in groups:
		var plan: Array = group["plan"]
		var mesh: ArrayMesh = out.get(group["shadow"], null)
		if group["paint"]:
			if mesh == null:
				mesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _paint_arrays(group["pieces"], plan))
		else:
			var st: SurfaceTool = SurfaceTool.new()
			for k: int in range(0, plan.size(), 3):
				var piece: Dictionary = group["pieces"][plan[k]]
				st.append_from((piece["node"] as MeshInstance3D).mesh, plan[k + 1], piece["xform"])
			mesh = st.commit(mesh) if mesh != null else st.commit()
		mesh.surface_set_material(mesh.get_surface_count() - 1, null)
		out[group["shadow"]] = mesh
	# Fusing drops the levels of detail that came with the file.
	for shadow: int in out:
		out[shadow] = Slim.mesh(out[shadow])
	return out


static func _paint_arrays(pieces: Array, plan: Array) -> Array:
	var points: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var pots: PackedVector2Array = PackedVector2Array()
	var order: PackedInt32Array = PackedInt32Array()
	for k: int in range(0, plan.size(), 3):
		var piece: Dictionary = pieces[plan[k]]
		var xform: Transform3D = piece["xform"]
		var arrays: Array = (piece["node"] as MeshInstance3D).mesh.surface_get_arrays(plan[k + 1])
		var first: int = points.size()
		var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		points.append_array(xform * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		var steep: Basis = xform.basis.inverse().transposed()
		for n: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
			normals.append((steep * n).normalized())
		var pot: PackedVector2Array = PackedVector2Array()
		pot.resize(count)
		pot.fill(Vector2(plan[k + 2], 0.0))
		pots.append_array(pot)
		if arrays[Mesh.ARRAY_INDEX] == null:
			for i: int in range(count):
				order.append(first + i)
		else:
			for i: int in arrays[Mesh.ARRAY_INDEX]:
				order.append(first + i)
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV2] = pots
	out[Mesh.ARRAY_INDEX] = order
	return out


## Copies of one material count as the same as long as all stored values match.
static func _signature(mat: Material) -> String:
	var values: PackedStringArray = PackedStringArray([mat.get_class()])
	for p: Dictionary in mat.get_property_list():
		var key: String = str(p["name"])
		if int(p["usage"]) & PROPERTY_USAGE_STORAGE == 0 or key.begins_with("resource_"):
			continue
		var value: Variant = mat.get(key)
		values.append("%s=%s" % [key, str((value as Object).get_instance_id()) if value is Object else str(value)])
	return "|".join(values)


static func _replace(frame: Node3D, pieces: Array[Dictionary], meshes: Dictionary, materials: Dictionary = {}) -> void:
	# Deepest first, so that emptied parents can go as well.
	for i: int in range(pieces.size() - 1, -1, -1):
		var mi: MeshInstance3D = pieces[i]["node"]
		mi.mesh = null
		if mi.get_child_count() == 0:
			mi.get_parent().remove_child(mi)
			mi.free()
	for shadow: int in meshes:
		var fused: MeshInstance3D = MeshInstance3D.new()
		fused.name = "Fused"
		fused.mesh = meshes[shadow]
		var own: Array = materials.get(shadow, [])
		for surface: int in range(own.size()):
			fused.set_surface_override_material(surface, own[surface])
		fused.cast_shadow = shadow as GeometryInstance3D.ShadowCastingSetting
		frame.add_child(fused)
