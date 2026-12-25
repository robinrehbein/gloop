extends SceneTree
## godot --headless --path . -s tools/ui_art/rasterize_icons.gd
## Renders tools/ui_art/icons/*.svg to assets/icons/*.png (96x96).


func _initialize() -> void:
	var src: String = ProjectSettings.globalize_path("res://tools/ui_art/icons")
	for file_name: String in DirAccess.get_files_at(src):
		if not file_name.ends_with(".svg"):
			continue
		var img: Image = Image.new()
		if img.load_svg_from_string(FileAccess.get_file_as_string(src.path_join(file_name)), 1.0) != OK:
			push_error("SVG failed: " + file_name)
			continue
		img.convert(Image.FORMAT_RGBA8)
		img.save_png(ProjectSettings.globalize_path("res://assets/icons/%s.png" % file_name.get_basename()))
	quit()
