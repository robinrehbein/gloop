extends "res://tests/run_tests.gd"
## Rebuilds src/visual/shader_book.tres. The test run builds nearly everything the game can show,
## so this script runs it and writes down every kind of material on the way:
##   godot --headless --path . -s res://tools/shader_book/collect.gd

var _found: Dictionary[String, Material] = {}
## Place -> "key|format|swarm".
var _drawn: Dictionary = {}


func _init() -> void:
	super()
	node_added.connect(func(node: Node) -> void: _look.call_deferred(node.get_instance_id()))
	node_removed.connect(_look_at)


func _look(id: int) -> void:
	if is_instance_id_valid(id):
		_look_at(instance_from_id(id) as Node)


func _look_at(node: Node) -> void:
	for mat: Material in ShaderBook.of(node):
		while mat != null:
			var key: String = ShaderBook.key_of(mat)
			if not key.is_empty() and not _found.has(key):
				_found[key] = _plain(mat)
			mat = mat.next_pass
	var place: String = _place_of(node) if node is GeometryInstance3D else ""
	if place.is_empty():
		return
	for pair: Array in ShaderBook.drawn_by(node):
		var line: String = "%s|%d|%d" % [ShaderBook.key_of(pair[0]), int(pair[1]), int(node is MultiMeshInstance3D)]
		(_drawn.get_or_add(place, {}) as Dictionary)[line] = true


## The phase a node belongs to is named by the folder of the script above it.
func _place_of(node: Node) -> String:
	var up: Node = node
	while up != null:
		var script: Script = up.get_script()
		if script != null:
			var path: String = script.resource_path
			if path.begins_with("res://src/stages/"):
				return path.get_slice("/", 4)
			if path.ends_with("unified_editor.gd"):
				return "editor"
			if path.ends_with("main_menu.gd"):
				return "menu"
		up = up.get_parent()
	return ""


func _finalize() -> void:
	for file: String in DirAccess.get_files_at("res://src/shaders"):
		if file.ends_with(".gdshader"):
			var mat: ShaderMaterial = ShaderMaterial.new()
			mat.shader = load("res://src/shaders/" + file)
			_found[ShaderBook.key_of(mat)] = mat
	var book: ShaderBook = ShaderBook.new()
	var order: Array = _found.keys()
	order.sort()
	for key: String in order:
		book.looks.append(_found[key])
	for place: String in _drawn:
		var list: PackedInt64Array = []
		var lines: Array = _drawn[place].keys()
		lines.sort()
		for line: String in lines:
			var parts: PackedStringArray = line.split("|")
			var at: int = order.find(parts[0])
			var mat: ShaderMaterial = book.looks[at] as ShaderMaterial
			# Shaders written inside a script are new objects each time, warming them is useless.
			if at >= 0 and (mat == null or not mat.shader.resource_path.is_empty()):
				list.append_array([at, int(parts[1]), int(parts[2])])
		book.uses[place] = list
		print("  %s: %d" % [place, list.size() / 3])
	print("ShaderBook: %d kinds, error %d" % [book.looks.size(), ResourceSaver.save(book, ShaderBook.PATH)])


## Keeps only what decides which shader is used.
func _plain(mat: Material) -> Material:
	if mat is ShaderMaterial:
		var out: ShaderMaterial = ShaderMaterial.new()
		out.shader = (mat as ShaderMaterial).shader
		return out
	var copy: Material = ClassDB.instantiate(mat.get_class())
	for id: String in ShaderBook.switches_of(mat):
		copy.set(id, mat.get(id))
	return copy
