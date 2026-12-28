extends Node

## Loads, saves and applies the graphics choices of Gfx. In automatic mode it watches how long
## the graphics chip needs for a picture and trades resolution against smoothness.

signal changed

const FILE: String = "user://graphics.cfg"
const SCALE_LOW: float = 0.45
const STEP: float = 0.05
## Seconds between two looks, and how many calm ones come before the picture gets sharper.
const LOOK: float = 1.0
const CALM: int = 6

var _clock: float = 0.0
var _frames: int = 0
var _gpu_sum: float = 0.0
var _calm: int = 0
var _strain: int = 0
var _label: Label = null
var _measures: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(FILE) == OK:
		Gfx.level = clampi(int(cfg.get_value("graphics", "level", -1)), -2, Gfx.LEVELS.size() - 1)
		Gfx.fps = clampi(int(cfg.get_value("graphics", "fps", 60)), 0, 240)
		Gfx.show_fps = bool(cfg.get_value("graphics", "show_fps", false))
	if Gfx.level >= 0:
		Gfx.now = Gfx.LEVELS[Gfx.level].duplicate()
	else:
		Gfx.now = _automatic_start()
	if Gfx.level == -2:
		for key: String in Gfx.KEYS:
			Gfx.now[key] = clampf(float(cfg.get_value("graphics", key, Gfx.now[key])), 0.0, 3.0)
	# Tools that take pictures ask for the full look.
	if OS.get_cmdline_args().has("-s") or OS.get_cmdline_args().has("--script"):
		Gfx.level = 2
		for arg: String in OS.get_cmdline_user_args():
			if arg.begins_with("--gfx="):
				Gfx.level = clampi(int(arg.substr(6)), 0, Gfx.LEVELS.size() - 1)
		Gfx.now = Gfx.LEVELS[Gfx.level].duplicate()
		Gfx.now["scale"] = 1.0
		Gfx.fps = 0
	get_tree().node_added.connect(_on_node_added)
	apply()


static func _automatic_start() -> Dictionary:
	var out: Dictionary = Gfx.LEVELS[1 if OS.has_feature("mobile") else 2].duplicate()
	var screen: Vector2i = DisplayServer.screen_get_size()
	var short: int = mini(screen.x, screen.y)
	if short > 0:
		# About 800 lines look crisp on a phone, whatever its panel can do.
		out["scale"] = clampf((800.0 if OS.has_feature("mobile") else 1080.0) / float(short), 0.5, 1.0)
	return out


func pick_level(i: int) -> void:
	Gfx.level = i
	Gfx.now = _automatic_start() if i < 0 else Gfx.LEVELS[i].duplicate()
	apply()
	save()


## Changing a single choice turns the preset into an own mix.
func pick(key: String, value: float) -> void:
	Gfx.level = -2
	Gfx.now[key] = value
	apply()
	save()


func pick_fps(value: int) -> void:
	Gfx.fps = value
	apply()
	save()


func toggle_fps_label() -> void:
	Gfx.show_fps = not Gfx.show_fps
	apply()
	save()


func save() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("graphics", "level", Gfx.level)
	cfg.set_value("graphics", "fps", Gfx.fps)
	cfg.set_value("graphics", "show_fps", Gfx.show_fps)
	for key: String in Gfx.KEYS:
		cfg.set_value("graphics", key, Gfx.now[key])
	cfg.save(FILE)


func apply() -> void:
	Engine.max_fps = Gfx.fps
	if DisplayServer.get_name() != "headless":
		var view: Viewport = get_viewport()
		view.scaling_3d_scale = clampf(float(Gfx.now["scale"]), SCALE_LOW, 1.0)
		view.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(int(Gfx.now["aa"]), 0, 2)]
		# The engine gets materials ready ahead of time for the smoothing named here, not for the one of the
		# viewport. If the two differ, it builds everything twice, the second time while drawing.
		ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", view.msaa_3d)
		var s: int = int(Gfx.now["shadows"])
		RenderingServer.directional_shadow_atlas_set_size([512, 2048, 4096][clampi(s, 0, 2)], true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if s >= 2 else RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
		_measures = Gfx.level == -1
		RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), _measures or Gfx.show_fps)
	for sun: Node in get_tree().get_nodes_in_group("gfx_sun"):
		Gfx.tune_sun(sun as DirectionalLight3D)
	for env: Node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		_tune_env(env as WorldEnvironment)
	if Gfx.show_fps and _label == null:
		var layer: CanvasLayer = CanvasLayer.new()
		layer.layer = 120
		_label = Label.new()
		_label.position = Vector2(10.0, 4.0)
		_label.add_theme_font_size_override("font_size", 14)
		_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_label.add_theme_constant_override("outline_size", 4)
		layer.add_child(_label)
		add_child(layer)
	if _label != null:
		_label.visible = Gfx.show_fps
	_calm = 0
	_strain = 0
	changed.emit()


func _on_node_added(node: Node) -> void:
	if node is WorldEnvironment:
		# The stage still sets its environment up in this frame.
		_tune_env.call_deferred(node)


func _tune_env(node: Variant) -> void:
	if is_instance_valid(node) and (node as WorldEnvironment).environment != null:
		(node as WorldEnvironment).environment.glow_enabled = int(Gfx.now["glow"]) > 0


func _process(delta: float) -> void:
	if not _measures and not Gfx.show_fps:
		return
	_clock += delta
	_frames += 1
	var rid: RID = get_viewport().get_viewport_rid()
	_gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	if _clock < LOOK:
		return
	var rate: float = float(_frames) / _clock
	var gpu: float = _gpu_sum / float(_frames)
	_clock = 0.0
	_frames = 0
	_gpu_sum = 0.0
	if _label != null and Gfx.show_fps:
		_label.text = "%d fps · GPU %.1f ms · %d %%" % [roundi(rate), gpu, roundi(get_viewport().scaling_3d_scale * 100.0)]
	if _measures and not get_tree().paused:
		_balance(rate, gpu)


## Drops quickly, climbs slowly. Loading hitches of a single second are ignored.
func _balance(rate: float, gpu: float) -> void:
	var goal: float = float(Gfx.fps if Gfx.fps > 0 else 60)
	var budget: float = 1000.0 / goal
	var scale: float = float(Gfx.now["scale"])
	# Without a measured time only the frame rate tells.
	var slow: bool = gpu > budget * 0.88 if gpu > 0.05 else rate < goal * 0.86
	var easy: bool = gpu < budget * 0.62 if gpu > 0.05 else rate > goal * 0.97
	_strain = _strain + 1 if slow else 0
	_calm = _calm + 1 if easy and not slow else 0
	if _strain >= 2:
		_strain = 0
		if scale > SCALE_LOW + 0.01:
			_set_scale(scale - STEP * 2.0)
		elif int(Gfx.now["shadows"]) > 0:
			var lean: Dictionary = Gfx.LEVELS[0].duplicate()
			lean["scale"] = scale + STEP * 2.0
			Gfx.now = lean
			apply()
	elif _calm >= CALM and scale < 1.0:
		_calm = 0
		_set_scale(scale + STEP)


func _set_scale(value: float) -> void:
	Gfx.now["scale"] = clampf(value, SCALE_LOW, 1.0)
	get_viewport().scaling_3d_scale = float(Gfx.now["scale"])
