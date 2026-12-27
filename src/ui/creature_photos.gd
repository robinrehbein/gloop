class_name CreaturePhotos
extends PartPhotos
## Portraits for the cards of the Gloopedia. One creature is built per frame, so opening a page
## never blocks; each appears on its card as soon as it is drawn.

const PORTRAIT: int = 256
const PER_ROW: int = 6

var _waiting: Array[Dictionary] = []
var _next: int = 0
var _drawn_at: int = 0
var _model_of: String = ""


func _init() -> void:
	super()
	set_process(false)


## Starts a new page. Pictures are asked for by their number.
func show_creatures(dnas: Array[Dictionary]) -> void:
	_waiting = dnas
	_next = 0
	_clear_shelf(dnas.size(), PORTRAIT, PER_ROW)
	for i: int in range(dnas.size()):
		_slots[str(i)] = i
	set_process(not dnas.is_empty())


func _process(_delta: float) -> void:
	if _next < _waiting.size():
		var dna: Dictionary = _waiting[_next]
		var creature: Node3D = PartMeshFactory.build_creature_actor(dna)
		if creature != null:
			creature.process_mode = Node.PROCESS_MODE_DISABLED
			_put(_next, str(_next), creature, _pose(dna), 5)
		_next += 1
		_drawn_at = Engine.get_frames_drawn()
		render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	# The finished pictures stay; the creatures themselves are no longer needed.
	# Counted in drawn frames: while the app is in the background nothing is drawn.
	if Engine.get_frames_drawn() > _drawn_at + 3:
		for frame: Node in _shelf.get_children():
			frame.queue_free()
		_waiting = []
		set_process(false)


## Cells are seen from above, swimming to the lower right; the others stand at an angle.
static func _pose(dna: Dictionary) -> Basis:
	if str(dna.get("mode", "")) == "cell":
		return Basis(Vector3.BACK, 0.95) * Basis(Vector3.RIGHT, 1.05)
	return Basis.from_euler(Vector3(0.24, 0.78, 0.0))


## The same creature once per set of colours. It is built only when its shape changes; a new
## colour just dyes the copies, so this can follow every tap in the paint box.
func show_coats(dna: Dictionary, coats: Array[Dictionary]) -> void:
	var shape: Dictionary = dna.duplicate()
	shape.erase("colors")
	var wanted: String = "%d|%s" % [coats.size(), str(shape)]
	if wanted != _model_of:
		var creature: Node3D = PartMeshFactory.build_creature_actor(dna)
		if creature == null:
			return
		_model_of = wanted
		creature.process_mode = Node.PROCESS_MODE_DISABLED
		_clear_shelf(coats.size(), CELL, PER_ROW)
		_put(0, "0", creature, _pose(dna), 5)
		var first: Node3D = _shelf.get_child(0) as Node3D
		for i: int in range(1, coats.size()):
			_slots[str(i)] = i
			var copy: Node3D = first.duplicate(0) as Node3D
			copy.position += Vector3(float(i % PER_ROW), -float(i / PER_ROW), 0.0)
			_shelf.add_child(copy)
		for frame: Node in _shelf.get_children():
			_own_dyes(frame, {})
	for i: int in range(coats.size()):
		_dye(_shelf.get_child(i), coats[i])
	render_target_update_mode = SubViewport.UPDATE_ONCE


## Gives a copy its own materials, so that it can be dyed without touching the others.
static func _own_dyes(node: Node, done: Dictionary) -> void:
	var piece: MeshInstance3D = node as MeshInstance3D
	if piece != null and piece.mesh != null:
		if piece.material_override is ShaderMaterial:
			piece.material_override = _own(piece.material_override, done)
		else:
			for s: int in range(piece.mesh.get_surface_count()):
				var mat: Material = piece.get_active_material(s)
				if mat is ShaderMaterial:
					piece.set_surface_override_material(s, _own(mat, done))
	for child: Node in node.get_children():
		_own_dyes(child, done)


static func _own(mat: Material, done: Dictionary) -> Material:
	if not done.has(mat):
		done[mat] = mat.duplicate()
	return done[mat]


static func _dye(node: Node, colors: Dictionary) -> void:
	var piece: MeshInstance3D = node as MeshInstance3D
	if piece != null and piece.mesh != null:
		var mats: Array[Material] = [piece.material_override]
		for s: int in range(piece.get_surface_override_material_count()):
			mats.append(piece.get_surface_override_material(s))
		for mat: Material in mats:
			if mat is ShaderMaterial and (mat as ShaderMaterial).get_shader_parameter("pattern_type") != null:
				PartMeshFactory.dye_skin(mat as ShaderMaterial, colors)
	for child: Node in node.get_children():
		_dye(child, colors)
