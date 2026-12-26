extends SceneTree

## Packs the raw maps of make_continent.py into compressed images the game can load anywhere.


func _initialize() -> void:
	var from: String = "res://tools/world_art/build/"
	var to: String = "res://assets/world/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to))
	for job: Array in [
		["height", 2048, Image.FORMAT_RG8, false], ["shore", 2048, Image.FORMAT_RGH, false],
		["ground", 1024, Image.FORMAT_RGBA8, false], ["light", 1024, Image.FORMAT_RGBA8, true],
		["kinds", 512, Image.FORMAT_RGBA8, false], ["biome", 1024, Image.FORMAT_R8, false],
		["map", 768, Image.FORMAT_RGB8, false],
	]:
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(from + str(job[0]) + ".bin")
		var img: Image = Image.create_from_data(job[1], job[1], false, job[2], bytes)
		if bool(job[3]):
			img.generate_mipmaps()
		var path: String = to + "continent_%s.res" % job[0]
		var err: int = ResourceSaver.save(img, path, ResourceSaver.FLAG_COMPRESS)
		print(path, " ", error_string(err), " ", FileAccess.get_file_as_bytes(path).size() / 1024, " KB")
	quit()
