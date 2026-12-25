extends RefCounted

## Joins the rigid pieces of a model that share a material, so it needs far fewer draw calls.
## Joints and everything below them stay movable.

const FUSABLE_SHADERS: Array[String] = ["res://src/shaders/clay_skin.gdshader", "res://src/shaders/cell_membrane.gdshader"]

## Shared results for models that look the same every time, by key.
static var _cache: Dictionary = {}


## Fuses a model from a file. Models with the same key must be coloured the same way.
static func fuse_model(root: Node3D, key: String) -> void:
	if root == null or not is_instance_valid(root):
		return
	var pieces: Array[Dictionary] = []
	_collect(root, Transform3D.IDENTITY, pieces, [])
	if not _cache.has(key):
		_cache[key] = _build(pieces, true)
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
		var slots: Dictionary = {}
		var layout: PackedInt32Array = PackedInt32Array()
		for piece: Dictionary in pieces:
			var mi: MeshInstance3D = piece["node"]
			for surface: int in range(mi.mesh.get_surface_count()):
				var slot: Array = [_material_of(mi, surface), int(mi.cast_shadow)]
				if not slots.has(slot):
					slots[slot] = slots.size()
				layout.append(int(slots[slot]))
		var key: Array = [part_key, layout]
		if part_key.is_empty() or not _cache.has(key):
			_cache[key] = _build(pieces, false)
		var shared: Dictionary = _cache[key]
		var materials: Dictionary = {}
		for slot: Array in slots:
			if not materials.has(slot[1]):
				materials[slot[1]] = []
			(materials[slot[1]] as Array).append(slot[0])
		_replace(frame, pieces, shared, materials)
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


## Returns one mesh for pieces with a shadow and one for those without.
static func _build(pieces: Array[Dictionary], by_value: bool) -> Dictionary:
	var groups: Dictionary = {}
	var signatures: Dictionary = {}
	for piece: Dictionary in pieces:
		var mi: MeshInstance3D = piece["node"]
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: Material = _material_of(mi, s)
			var id: Variant = mat
			if by_value and mat != null:
				if not signatures.has(mat):
					signatures[mat] = _signature(mat)
				id = signatures[mat]
			var key: Array = [id, int(mi.cast_shadow)]
			if not groups.has(key):
				var st: SurfaceTool = SurfaceTool.new()
				groups[key] = {"tool": st, "mat": mat, "shadow": int(mi.cast_shadow)}
			(groups[key]["tool"] as SurfaceTool).append_from(mi.mesh, s, piece["xform"])
	var out: Dictionary = {}
	for group: Dictionary in groups.values():
		var st: SurfaceTool = group["tool"]
		var mesh: ArrayMesh = out.get(group["shadow"], null)
		mesh = st.commit(mesh) if mesh != null else st.commit()
		mesh.surface_set_material(mesh.get_surface_count() - 1, group["mat"])
		out[group["shadow"]] = mesh
	if by_value:
		# Fusing drops the levels of detail that came with the file.
		for shadow: int in out:
			var importer: ImporterMesh = ImporterMesh.from_mesh(out[shadow])
			importer.generate_lods(60.0, 25.0, [])
			out[shadow] = importer.get_mesh()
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
