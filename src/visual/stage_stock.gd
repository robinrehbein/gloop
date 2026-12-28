class_name StageStock
extends Resource
## What every phase loads while it is being built, and how it gets into memory beforehand: on the worker
## threads, side by side, while the veil keeps moving. The phase then finds everything ready.
## The list comes from tools/stage_stock/collect.py.

const PATH: String = "res://src/visual/stage_stock.tres"
## Whoever still has nothing after this time goes on without; the phase then loads what is missing itself.
const PATIENCE_MS: int = 30000

## Script of the phase -> paths.
@export var needs: Dictionary = {}

## Kept until the next phase has its own, or the first one to need a shader would build it again and again.
var _held: Array[Resource] = []
var _asked: Array[String] = []
var _for: String = ""


func list_for(script_path: String) -> Array[String]:
	var out: Array[String] = [script_path]
	out.append_array(Array(needs.get(script_path, PackedStringArray())))
	return out.filter(func(path: String) -> bool: return not path.is_empty() and ResourceLoader.exists(path))


## Starts loading and returns at once.
func ahead(script_path: String) -> void:
	if script_path == _for:
		return
	# Whatever was asked for has to be fetched, or it stays with the loader for ever.
	_take()
	_for = script_path
	for path: String in list_for(script_path):
		if ResourceLoader.load_threaded_request(path, "", false) == OK:
			_asked.append(path)


## How much has arrived, 0 to 1.
func share() -> float:
	if _asked.is_empty():
		return 1.0
	var sum: float = 0.0
	var part: Array = []
	for path: String in _asked:
		if ResourceLoader.load_threaded_get_status(path, part) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			sum += float(part[0]) * 0.9
		else:
			sum += 1.0
	return sum / float(_asked.size())


## Returns once everything has arrived. `show` gets the share, for the bar.
func fetch(tree: SceneTree, script_path: String, show: Callable) -> void:
	ahead(script_path)
	var start: int = Time.get_ticks_msec()
	while _asked.any(_is_coming) and Time.get_ticks_msec() - start < PATIENCE_MS:
		show.call(share())
		await tree.process_frame
	_held.clear()
	_take()
	_for = ""
	show.call(1.0)


func _is_coming(path: String) -> bool:
	return ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS


func _take() -> void:
	for path: String in _asked:
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			var one: Resource = ResourceLoader.load_threaded_get(path)
			if one != null:
				_held.append(one)
	_asked.clear()
