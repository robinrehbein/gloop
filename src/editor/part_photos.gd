class_name PartPhotos
extends SubViewport

## Pictures of all parts of a mode for the editor list, in the colours of the current creature.
## All parts stand side by side in one small world that is drawn once, so the list costs nothing
## while it is open.

const CELL: int = 128
const COLUMNS: int = 8

var _slots: Dictionary = {}
var _drawn_for: String = ""
var _shelf: Node3D
var _cam: Camera3D


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.90, 1.0)
	env.ambient_light_energy = 0.75
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	sun.light_energy = 1.15
	add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.far = 20.0
	add_child(_cam)


## Draws the parts anew if the mode or the colours have changed.
func show_parts(mode: String, colors: Dictionary) -> void:
	var wanted: String = "%s|%s" % [mode, str(colors)]
	if wanted == _drawn_for:
		return
	_drawn_for = wanted
	_slots.clear()
	if _shelf != null:
		_shelf.queue_free()
	_shelf = Node3D.new()
	add_child(_shelf)
	var parts: Array[Dictionary] = PartCatalog.get_parts_for_mode(mode)
	var rows: int = maxi(1, ceili(float(parts.size()) / float(COLUMNS)))
	size = Vector2i(COLUMNS * CELL, rows * CELL)
	_cam.size = float(rows)
	_cam.position = Vector3(float(COLUMNS) * 0.5, -float(rows) * 0.5, 10.0)
	var skin: Material = PartMeshFactory.make_membrane_material(colors) if mode == "cell" else PartMeshFactory.make_skin_material(colors)
	for i: int in range(parts.size()):
		var id: String = str(parts[i].get("id", ""))
		_slots[id] = i
		var part: Node3D = PartMeshFactory.create_part_node(id, skin, colors)
		var turned: Basis = Basis.from_euler(Vector3(0.36, -0.62, 0.0))
		var box: AABB = _bounds(part, Transform3D(turned, Vector3.ZERO))
		var fit: float = 0.90 / maxf(0.05, maxf(box.size.x, box.size.y))
		var frame: Node3D = Node3D.new()
		frame.transform = Transform3D(turned.scaled(Vector3.ONE * fit), Vector3(float(i % COLUMNS) + 0.5, -float(i / COLUMNS) - 0.5, 0.0) - box.get_center() * fit)
		frame.add_child(part)
		_shelf.add_child(frame)
	render_target_update_mode = SubViewport.UPDATE_ONCE


## The picture of one part, or null if the mode does not have it.
func picture(part_id: String) -> Texture2D:
	if not _slots.has(part_id):
		return null
	var i: int = _slots[part_id]
	var cut: AtlasTexture = AtlasTexture.new()
	cut.atlas = get_texture()
	cut.region = Rect2(float(i % COLUMNS * CELL), float(i / COLUMNS * CELL), CELL, CELL)
	return cut


## The space all visible pieces take up, seen through a transform.
static func _bounds(node: Node, at: Transform3D) -> AABB:
	var box: AABB = AABB()
	var empty: bool = true
	var here: Transform3D = at * (node as Node3D).transform if node is Node3D else at
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null and (node as MeshInstance3D).visible:
		# Turned box corners reach further out than the piece itself, so the vertices count.
		var faces: PackedVector3Array = (node as MeshInstance3D).mesh.get_faces()
		for v: Vector3 in faces:
			var p: Vector3 = here * v
			if empty:
				box = AABB(p, Vector3.ZERO)
				empty = false
			else:
				box = box.expand(p)
	for child: Node in node.get_children():
		var more: AABB = _bounds(child, here)
		if more.size != Vector3.ZERO:
			box = more if empty else box.merge(more)
			empty = false
	return box
