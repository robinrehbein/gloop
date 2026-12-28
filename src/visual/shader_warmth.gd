class_name ShaderWarmth
extends Node
## Gets the graphics driver ready for what comes next. The first time a kind of material is drawn, the
## driver has to build it, and a new phase needs a hundred at once: a long still picture. While a phase
## is being played this puts one tiny triangle at a time into a room nobody sees, with the materials that
## are missing here and those of the phase that follows. That is enough for the engine to have them built
## on its worker threads; nothing is drawn, so the game does not stutter.

## Seconds after the start of a phase, then between two samples.
const REST: float = 3.0
const PACE: float = 0.12
## Glow halves the picture again and again: A smaller room has no room for all its steps and fails.
const ROOM: int = 256
const NEXT: Dictionary[int, Array] = {
	GameState.Stage.MAIN_MENU: ["menu", "cell"],
	GameState.Stage.CELL: ["cell", "editor", "creature"],
	GameState.Stage.CREATURE: ["creature", "editor", "tribal"],
	GameState.Stage.TRIBAL: ["tribal", "raid", "civ"],
	GameState.Stage.CIV: ["civ", "space"],
	GameState.Stage.SPACE: ["space"],
	GameState.Stage.EDITOR: ["editor", "creature"],
	GameState.Stage.RAID: ["raid"],
}

var _book: ShaderBook = null
## Samples stay in memory: What nobody uses any more would be thrown away and built again later.
var _done: Dictionary[String, Mesh] = {}
var _queue: Array[PackedInt64Array] = []
var _room: SubViewport = null
var _spot: Node3D = null
var _wait: float = REST


func _ready() -> void:
	name = "ShaderWarmth"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## The phase that has just begun; `soon` names one the player is likely to open next.
func expect(stage: int, soon: int = -1) -> void:
	_queue.clear()
	_wait = REST
	if DisplayServer.get_name() == "headless" or RenderingServer.get_rendering_device() == null:
		return
	if _book == null:
		_book = load(ShaderBook.PATH) as ShaderBook
	if _book == null:
		return
	_queue = plan(_book, stage, soon, _done)
	set_process(not _queue.is_empty())


static func plan(book: ShaderBook, stage: int, soon: int, done: Dictionary) -> Array[PackedInt64Array]:
	var out: Array[PackedInt64Array] = []
	var seen: Dictionary = {}
	var places: Array = (NEXT.get(stage, []) as Array).duplicate()
	if NEXT.has(soon):
		places.insert(1, NEXT[soon][0])
	for place: String in places:
		var list: PackedInt64Array = book.uses.get(place, PackedInt64Array())
		for i: int in range(0, list.size() - 2, 3):
			var one: PackedInt64Array = list.slice(i, i + 3)
			var key: String = str(one)
			if not seen.has(key) and not done.has(key) and one[0] < book.looks.size():
				seen[key] = true
				out.append(one)
	return out


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = PACE
	if _queue.is_empty():
		set_process(false)
		if _room != null:
			_room.queue_free()
			_room = null
		return
	if _room == null:
		_build_room()
	var one: PackedInt64Array = _queue.pop_front()
	var mesh: ArrayMesh = ShaderBook.triangle(one[1])
	mesh.surface_set_material(0, _book.looks[one[0]])
	_done[str(one)] = mesh
	for old: Node in _spot.get_children():
		old.queue_free()
	var sample: GeometryInstance3D
	if one[2] == 1:
		var swarm: MultiMesh = MultiMesh.new()
		swarm.transform_format = MultiMesh.TRANSFORM_3D
		swarm.use_colors = true
		swarm.use_custom_data = true
		swarm.mesh = mesh
		swarm.instance_count = 1
		sample = MultiMeshInstance3D.new()
		(sample as MultiMeshInstance3D).multimesh = swarm
	else:
		sample = MeshInstance3D.new()
		(sample as MeshInstance3D).mesh = mesh
	sample.custom_aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)
	_spot.add_child(sample)


## Drawn a single time while empty: With glow like in the phases the engine learns which kind of picture
## is coming. The menu has no glow and would get the materials ready for the wrong one.
func _build_room() -> void:
	var game: Viewport = get_viewport()
	_room = SubViewport.new()
	_room.size = Vector2i(ROOM, ROOM)
	_room.own_world_3d = true
	_room.msaa_3d = game.msaa_3d
	_room.use_hdr_2d = game.use_hdr_2d
	_room.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_room)
	var cam: Camera3D = Camera3D.new()
	cam.position.z = 2.0
	_room.add_child(cam)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.glow_enabled = int(Gfx.now.get("glow", 1)) > 0
	var air: WorldEnvironment = WorldEnvironment.new()
	air.environment = env
	_room.add_child(air)
	_spot = Node3D.new()
	_room.add_child(_spot)
