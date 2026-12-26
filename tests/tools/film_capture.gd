extends SceneTree

## Renders the scenes of the world film as numbered PNG frames, 30 per second.
##
##   godot --path . --fixed-fps 30 --resolution 1920x1080 -s tests/tools/film_capture.gd -- \
##     --out=/tmp/film --shots=beach,forest
##
## All shots of one call have to share a stage. --step=N saves only every Nth frame as a preview,
## --from/--count pick a run of frames.

const FPS: int = 30
## path: pairs of eye and target, "~1.6" heights count from the ground. keys: [key, from, to] in seconds.
const SHOTS: Dictionary = {
	"beach": {"stage": "creature", "tod": 0.40, "sec": 4.5, "fov": 58.0,
		"path": ["83,~1.1,56:97,~0.7,30", "86,~1.6,47:98,~1.2,20", "87,~3.4,38:96,~3.0,8"]},
	"lagoon": {"stage": "creature", "tod": 0.42, "sec": 4.0, "fov": 55.0,
		"path": ["13,~1.3,35:32,~0.6,22", "18,~1.7,35:38,~1.0,16", "24,~3.0,36:43,~1.6,8"]},
	"play": {"stage": "creature", "tod": 0.43, "sec": 6.0, "keys": [[KEY_W, 0.3, 6.0], [KEY_A, 1.2, 2.6], [KEY_SPACE, 3.6, 3.9]]},
	"ridge": {"stage": "creature", "tod": 0.46, "sec": 3.5, "fov": 55.0,
		"path": ["-4,~1.6,22:-24,~3.0,38", "-6,~2.4,29:-28,~3.0,40", "-9,~4.6,37:-32,~2.6,40"]},
	"sunset": {"stage": "creature", "tod": 0.742, "sec": 4.5, "fov": 60.0,
		"path": ["-12,~2.6,-65:2,3.6,-134", "-8,~2.0,-72:5,3.3,-134", "-2,~1.4,-79:9,3.0,-134"]},
	"moon": {"stage": "creature", "tod": 0.03, "sec": 3.0, "fov": 62.0,
		"path": ["-58,~1.3,-86:-100,8.0,-128", "-63,~1.6,-82:-104,8.4,-126", "-68,~2.4,-78:-108,9.0,-124"]},
	"grove": {"stage": "creature", "tod": 0.02, "sec": 4.5, "fov": 58.0,
		"path": ["-21.5,~1.5,-14.5:-36,~2.6,-30", "-25,~1.5,-18:-39,~2.8,-34", "-29,~2.2,-22:-44,~3.2,-38"]},
	"village": {"stage": "tribal", "tod": -1.0, "sec": 4.0, "fov": 52.0,
		"path": ["-22,12,22:0,1.5,2", "-13,9,20:0,1.8,2", "-5,5.5,17:0,2.2,1"]},
}


func _initialize() -> void:
	_run()


func _opt(key: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % key):
			return arg.substr(key.length() + 3)
	return fallback


func _run() -> void:
	await process_frame
	var names: PackedStringArray = _opt("shots", "beach").split(",")
	var out: String = _opt("out", "user://film")
	DirAccess.make_dir_recursive_absolute(out)
	root.get_node("GameState").set("pending_launch_stage", SHOTS[names[0]]["stage"])
	var main: Node = (load("res://src/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	# Nothing is drawn while the stage warms up; the game logic runs on. Needs --fixed-fps.
	RenderingServer.render_loop_enabled = false
	for _i: int in range(20):
		await process_frame
	RenderingServer.render_loop_enabled = true
	var stage: Node = main.get("_current_scene")
	_hide_layers(main)
	var game_cam: Camera3D = stage.get("_cam") as Camera3D
	var cam: Camera3D = Camera3D.new()
	cam.far = 1500.0
	stage.add_child(cam)
	for shot_name: String in names:
		await _shoot(shot_name, SHOTS[shot_name], stage, cam, game_cam, out)
	quit()


func _shoot(shot_name: String, shot: Dictionary, stage: Node, cam: Camera3D, game_cam: Camera3D, out: String) -> void:
	var eyes: PackedVector3Array = PackedVector3Array()
	var targets: PackedVector3Array = PackedVector3Array()
	for key: String in shot.get("path", []):
		eyes.append(_vec(key.get_slice(":", 0), stage))
		targets.append(_vec(key.get_slice(":", 1), stage))
	var total: int = int(float(shot["sec"]) * FPS)
	var from: int = int(_opt("from", "0"))
	var last: int = mini(total, from + int(_opt("count", "100000")))
	var step: int = int(_opt("step", "1"))
	if eyes.is_empty():
		game_cam.make_current()
	else:
		cam.fov = float(shot["fov"])
		cam.make_current()
	for f: int in range(-3, last):
		var t: float = clampf(float(f) / float(total - 1), 0.0, 1.0)
		if float(shot["tod"]) >= 0.0:
			stage.set("_time_of_day", shot["tod"])
		if not eyes.is_empty():
			# Even speed with a soft start and stop.
			var s: float = lerpf(t, smoothstep(0.0, 1.0, t), 0.5) * float(eyes.size() - 1)
			var i: int = mini(int(s), eyes.size() - 2)
			cam.look_at_from_position(_curve(eyes, i, s - float(i)), _curve(targets, i, s - float(i)))
		for key: Array in shot.get("keys", []):
			var sec: float = float(f) / float(FPS)
			var down: bool = sec >= float(key[1]) and sec < float(key[2])
			if down != Input.is_physical_key_pressed(key[0]):
				var ev: InputEventKey = InputEventKey.new()
				ev.keycode = key[0]
				ev.physical_keycode = key[0]
				ev.pressed = down
				Input.parse_input_event(ev)
		var wanted: bool = f >= from and f % step == 0
		# Skipped frames still run the game, only nobody draws them.
		RenderingServer.render_loop_enabled = wanted or f < 0
		if wanted:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%04d.png" % [out, shot_name, f])
		await process_frame
	print("%s done %d ms" % [shot_name, Time.get_ticks_msec()])


func _curve(pts: PackedVector3Array, i: int, t: float) -> Vector3:
	return pts[i].cubic_interpolate(pts[i + 1], pts[maxi(i - 1, 0)], pts[mini(i + 2, pts.size() - 1)], t)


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
