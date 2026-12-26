extends SceneTree

## Renders stills or frame sequences of a stage through the real renderer.
##
## Run with (one shot per ";"-separated entry):
##   godot --path . --fixed-fps 30 --resolution 1280x720 -s tests/tools/look_capture.gd -- \
##     --stage=creature --out=/tmp/look --hud=0 --tod=0.42 \
##     "--shots=name:ex,ey,ez:tx,ty,tz:fov;play:game"
##
## A height written as "~1.6" is measured from the ground, where the stage has island_height().
## "game" keeps the stage's own camera. --frames=N saves N frames in a row per shot,
## --warm=N lets the stage run before the first one.


func _initialize() -> void:
	_run()


func _opt(key: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % key):
			return arg.substr(key.length() + 3)
	return fallback


func _run() -> void:
	await process_frame
	var out: String = _opt("out", "user://look")
	DirAccess.make_dir_recursive_absolute(out)
	var gs: Node = root.get_node("GameState")
	var slug: String = _opt("stage", "creature")
	gs.set("pending_launch_stage", slug)
	var main: Node = (load("res://src/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	# Nothing is drawn while the stage warms up; the game logic runs on. Needs --fixed-fps.
	RenderingServer.render_loop_enabled = false
	for _i: int in range(int(_opt("warm", "20"))):
		await process_frame
	RenderingServer.render_loop_enabled = true
	print("warm %d ms" % Time.get_ticks_msec())
	var stage: Node = main.get("_current_scene")
	var tod: float = float(_opt("tod", "-1"))
	if tod >= 0.0:
		stage.set("_time_of_day", tod)
	if _opt("hud", "0") == "0":
		_hide_layers(main)
	var cam: Camera3D = Camera3D.new()
	stage.add_child(cam)
	var game_cam: Camera3D = stage.get("_cam") as Camera3D
	for shot: String in _opt("shots", "game:game").split(";", false):
		var part: PackedStringArray = shot.split(":")
		if part[1] == "game":
			if game_cam != null:
				game_cam.make_current()
		else:
			cam.make_current()
			cam.fov = float(part[3]) if part.size() > 3 else 60.0
			cam.far = 1200.0
			cam.look_at_from_position(_vec(part[1], stage), _vec(part[2], stage))
		for _i: int in range(int(_opt("settle", "4"))):
			await process_frame
		var frames: int = int(_opt("frames", "1"))
		for f: int in range(frames):
			await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			var suffix: String = "" if frames == 1 else "_%04d" % f
			print("%s %d ms" % [part[0], Time.get_ticks_msec()])
			img.save_png("%s/%s%s.png" % [out, part[0], suffix])
			await process_frame
	print("draw calls %d, primitives %d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
	])
	quit()


func _vec(text: String, stage: Node) -> Vector3:
	var part: PackedStringArray = text.split(",")
	var at: Vector3 = Vector3(float(part[0]), float(part[1].trim_prefix("~")), float(part[2]))
	if part[1].begins_with("~") and stage.has_method("island_height"):
		at.y += maxf(0.25, float(stage.call("island_height", at.x, at.z)))
	return at


func _hide_layers(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	elif node is Label3D:
		(node as Label3D).visible = false
	for child: Node in node.get_children():
		_hide_layers(child)
