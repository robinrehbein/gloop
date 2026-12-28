class_name ShaderBook
extends Resource
## One sample of every kind of material the game makes in code. The export bakes the shaders of all
## materials it finds in resources; without this list a phone would translate them itself at the first start.
## Rebuild with tools/shader_book/collect.gd after adding a new kind of material.

const PATH: String = "res://src/visual/shader_book.tres"

@export var looks: Array[Material] = []
## What the warm-up draws: per kind of place ("cell", "space", …) triples of look, vertex format and 1 for swarms.
@export var uses: Dictionary[String, PackedInt64Array] = {}

## Class -> switch -> value it starts with.
static var _switches: Dictionary = {}


## Same key, same shader: Two materials that share it need no second translation.
static func key_of(mat: Material) -> String:
	if mat is ShaderMaterial:
		var shader: Shader = (mat as ShaderMaterial).shader
		if shader == null:
			return ""
		return shader.resource_path if not shader.resource_path.is_empty() and not shader.resource_path.contains("::") else shader.code.sha1_text()
	var line: String = mat.get_class()
	for id: String in switches_of(mat):
		var value: Variant = mat.get(id)
		if value != _switches[mat.get_class()][id]:
			line += " %s=%d" % [id, int(value)]
	return line


## Which switches and choices of a built-in material decide its shader; colours, numbers and pictures do not.
static func switches_of(mat: Material) -> Array:
	var kind: String = mat.get_class()
	if not _switches.has(kind):
		var plain: Dictionary = {}
		for prop: Dictionary in mat.get_property_list():
			var id: String = prop["name"]
			if int(prop["usage"]) & PROPERTY_USAGE_STORAGE and int(prop["type"]) in [TYPE_BOOL, TYPE_INT] and id not in ["render_priority", "resource_local_to_scene"]:
				plain[id] = ClassDB.class_get_property_default_value(kind, id)
		_switches[kind] = plain
	return _switches[kind].keys()


## The materials one node shows by itself.
static func of(node: Node) -> Array[Material]:
	var out: Array[Material] = []
	if node is CanvasItem:
		out.append((node as CanvasItem).material)
	if node is WorldEnvironment:
		var env: Environment = (node as WorldEnvironment).environment
		if env != null and env.sky != null:
			out.append(env.sky.sky_material)
	if node is GeometryInstance3D:
		var shape: GeometryInstance3D = node as GeometryInstance3D
		out.append(shape.material_override)
		out.append(shape.material_overlay)
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = (node as MeshInstance3D).mesh
			for i: int in range((node as MeshInstance3D).get_surface_override_material_count()):
				out.append((node as MeshInstance3D).get_surface_override_material(i))
		elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
			mesh = (node as MultiMeshInstance3D).multimesh.mesh
		elif node is CPUParticles3D:
			mesh = (node as CPUParticles3D).mesh
		if mesh != null:
			for i: int in range(mesh.get_surface_count()):
				out.append(mesh.surface_get_material(i))
	return out.filter(func(mat: Material) -> bool: return mat != null)


## The same for 3D shapes, as pairs of material and vertex format.
static func drawn_by(node: Node) -> Array[Array]:
	var out: Array[Array] = []
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = (node as MeshInstance3D).mesh
	elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
		mesh = (node as MultiMeshInstance3D).multimesh.mesh
	if mesh == null:
		return out
	var over: Material = (node as GeometryInstance3D).material_override
	for i: int in range(mesh.get_surface_count()):
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var mat: Material = over
		if mat == null and node is MeshInstance3D:
			mat = (node as MeshInstance3D).get_surface_override_material(i)
		if mat == null:
			mat = mesh.surface_get_material(i)
		var format: int = RenderingServer.mesh_get_surface(mesh.get_rid(), i).get("format", 0) if not mesh is ArrayMesh else (mesh as ArrayMesh).surface_get_format(i)
		while mat != null:
			out.append([mat, format])
			mat = mat.next_pass
	return out


## A single triangle that looks to the renderer like any mesh of this vertex format.
static func triangle(format: int) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, -0.5, 0.0), Vector3(0.0, 0.5, 0.0), Vector3(0.5, -0.5, 0.0)])
	if format & Mesh.ARRAY_FORMAT_NORMAL:
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	if format & Mesh.ARRAY_FORMAT_TANGENT:
		arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	if format & Mesh.ARRAY_FORMAT_COLOR:
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	if format & Mesh.ARRAY_FORMAT_TEX_UV:
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE])
	if format & Mesh.ARRAY_FORMAT_TEX_UV2:
		arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE])
	for k: int in range(4):
		if format & (Mesh.ARRAY_FORMAT_CUSTOM0 << k):
			var kind: int = (format >> (Mesh.ARRAY_FORMAT_CUSTOM_BASE + k * Mesh.ARRAY_FORMAT_CUSTOM_BITS)) & Mesh.ARRAY_FORMAT_CUSTOM_MASK
			if kind < Mesh.ARRAY_CUSTOM_R_FLOAT:
				var bytes: PackedByteArray = PackedByteArray()
				bytes.resize(3 * (4 if kind in [Mesh.ARRAY_CUSTOM_RGBA8_UNORM, Mesh.ARRAY_CUSTOM_RGBA8_SNORM, Mesh.ARRAY_CUSTOM_RG_HALF] else 8))
				arrays[Mesh.ARRAY_CUSTOM0 + k] = bytes
			else:
				var floats: PackedFloat32Array = PackedFloat32Array()
				floats.resize(3 * (kind - Mesh.ARRAY_CUSTOM_R_FLOAT + 1))
				arrays[Mesh.ARRAY_CUSTOM0 + k] = floats
	if format & Mesh.ARRAY_FORMAT_BONES:
		var per: int = 8 if format & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
		var bones: PackedInt32Array = PackedInt32Array()
		var weights: PackedFloat32Array = PackedFloat32Array()
		bones.resize(3 * per)
		weights.resize(3 * per)
		for v: int in range(3):
			weights[v * per] = 1.0
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
	if format & Mesh.ARRAY_FORMAT_INDEX:
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var mesh: ArrayMesh = ArrayMesh.new()
	var custom: int = format & (((1 << (Mesh.ARRAY_FORMAT_CUSTOM_BITS * 4)) - 1) << Mesh.ARRAY_FORMAT_CUSTOM_BASE)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, custom | (format & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)))
	return mesh
