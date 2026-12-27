class_name CreaturePhotos
extends PartPhotos
## Portraits for the cards of the Gloopedia. One creature is built per frame, so opening a page
## never blocks; each appears on its card as soon as it is drawn.

const PORTRAIT: int = 256
const PER_ROW: int = 6

var _waiting: Array[Dictionary] = []
var _next: int = 0
var _drawn_at: int = 0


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
			# Cells are seen from above, swimming to the lower right; the others stand at an angle.
			var turn: Basis = Basis.from_euler(Vector3(0.24, 0.78, 0.0))
			if str(dna.get("mode", "")) == "cell":
				turn = Basis(Vector3.BACK, 0.95) * Basis(Vector3.RIGHT, 1.05)
			_put(_next, str(_next), creature, turn, 5)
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
