class_name StageStock
extends Resource
## What every phase loads while it is being built, and how it gets into memory beforehand: on a thread of
## its own, while the veil keeps moving. The phase then finds everything ready.
## Never on the engine's worker threads: One that waits for a shader takes up the next file meanwhile,
## that file needs the renderer, the renderer waits for the shader, and the game stands still for ever.
## The list comes from tools/stage_stock/collect.py.

const PATH: String = "res://src/visual/stage_stock.tres"
## Whoever still has nothing after this time goes on without; the phase then loads what is missing itself.
const PATIENCE_MS: int = 30000

## Script of the phase -> paths.
@export var needs: Dictionary = {}

## Kept until the next phase has its own, or the first one to need a shader would build it again and again.
var _held: Array[Resource] = []
var _for: String = ""
var _load: Load = null
## Loads nobody waits for any more; they stop after the file they are at.
var _old: Array[Load] = []


## One phase on its way into memory. The thread writes, everybody else only reads.
class Load:
	extends RefCounted
	var paths: Array[String] = []
	var got: Array[Resource] = []
	var done: int = 0
	var stop: bool = false
	var thread: Thread = Thread.new()
	var lock: Mutex = Mutex.new()

	func run() -> void:
		for path: String in paths:
			lock.lock()
			var enough: bool = stop
			lock.unlock()
			if enough:
				return
			var one: Resource = ResourceLoader.load(path)
			lock.lock()
			if one != null:
				got.append(one)
			done += 1
			lock.unlock()

	func count() -> int:
		lock.lock()
		var so_far: int = done
		lock.unlock()
		return so_far

	func give_up() -> void:
		lock.lock()
		stop = true
		lock.unlock()


func list_for(script_path: String) -> Array[String]:
	var out: Array[String] = [script_path]
	out.append_array(Array(needs.get(script_path, PackedStringArray())))
	return out.filter(func(path: String) -> bool: return not path.is_empty() and ResourceLoader.exists(path))


## Starts loading and returns at once.
func ahead(script_path: String) -> void:
	if script_path == _for:
		return
	_drop()
	_for = script_path
	_load = Load.new()
	_load.paths = list_for(script_path)
	_load.thread.start(_load.run)


## How much has arrived, 0 to 1.
func share() -> float:
	if _load == null or _load.paths.is_empty():
		return 1.0
	return float(_load.count()) / float(_load.paths.size())


## Returns once everything has arrived. `show` gets the share, for the bar.
func fetch(tree: SceneTree, script_path: String, show: Callable) -> void:
	ahead(script_path)
	var start: int = Time.get_ticks_msec()
	while _load.thread.is_alive() and Time.get_ticks_msec() - start < PATIENCE_MS:
		show.call(share())
		await tree.process_frame
	_held.clear()
	if not _load.thread.is_alive():
		_load.thread.wait_to_finish()
		_held.assign(_load.got)
		_load = null
	_drop()
	_for = ""
	show.call(1.0)


## Whoever is still loading is told to stop; threads that have ended are put away.
func _drop() -> void:
	if _load != null:
		_load.give_up()
		_old.append(_load)
		_load = null
	for i: int in range(_old.size() - 1, -1, -1):
		if not _old[i].thread.is_alive():
			_old[i].thread.wait_to_finish()
			_old.remove_at(i)


## Before the game ends: No thread may outlive it.
func finish() -> void:
	_drop()
	for one: Load in _old:
		one.thread.wait_to_finish()
	_old.clear()
