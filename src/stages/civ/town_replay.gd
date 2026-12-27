class_name TownReplay
extends Node

## Shows at the own capital how another player won it on their planet.

signal finished

const CivGlobeNav = preload("res://src/stages/civ/civ_globe_nav.gd")
const RIDE: float = 2.3
const REST: float = 0.75
const DISTANCE: float = 18.5

var course: Dictionary = {}
var over: bool = false
var _stage: Node = null
var _steps: Array = []
var _step: int = -1
var _clock: float = 0.0
var _unit: Node3D = null
var _ride: Dictionary = {}
var _from: Vector3 = Vector3.ZERO
var _view: Vector3 = Vector3.ZERO # Turn, height and distance of the camera.
var _look: float = 0.0
var _landed: bool = false
var _filled: float = 0.0
var _goal: float = 0.0
var _ui: CanvasLayer = null
var _card: PanelContainer = null
var _title: Label = null
var _text: Label = null
var _bar: ProgressBar = null
var _again: Button = null
var _on: Button = null


func begin(stage: Node, one: Dictionary) -> void:
	_stage = stage
	course = one
	_steps = TownRules.shown(one["steps"])
	_from = Vector3(_stage._orbit_yaw, _stage._orbit_pitch, _stage._orbit_dist)
	# Looking up at the capital a little keeps it above the card at the lower edge.
	var home: Vector3 = _stage._cities[0]["normal"]
	_view = Vector3(atan2(home.x, home.z), asin(clampf(home.y, -1.0, 1.0)) - 0.13, DISTANCE * (1.3 if LayoutManager.is_portrait else 1.0))
	_from.x = _view.x + wrapf(_from.x - _view.x, -PI, PI)
	_build_ui()
	watch_again()


func _exit_tree() -> void:
	_drop_unit()


func _drop_unit() -> void:
	if _unit != null and is_instance_valid(_unit):
		_unit.queue_free()
	_unit = null


func watch_again() -> void:
	over = false
	_step = -1
	_filled = 0.0
	_goal = 0.0
	_again.visible = false
	_on.text = "Überspringen"
	_title.text = "%s vor %s" % [course["by"], _stage._cities[0]["name"]]
	_text.text = "So lief es auf dem anderen Planeten …"
	_clock = -0.9


func run(delta: float) -> void:
	_look = minf(1.0, _look + delta * 0.9)
	var at: Vector3 = _from.lerp(_view, smoothstep(0.0, 1.0, _look))
	_stage._orbit_yaw = at.x
	_stage._orbit_pitch = at.y
	_stage._orbit_dist = at.z
	_stage._update_camera()
	_filled = move_toward(_filled, _goal, delta * 70.0)
	_bar.value = _filled
	_layout()
	if over:
		return
	_clock += delta
	if _step < 0:
		if _clock >= 0.0:
			_next()
		return
	if _unit != null and not _landed:
		_drive(clampf(_clock / RIDE, 0.0, 1.0), delta)
	if not _landed and _clock >= RIDE:
		_arrive()
	if _clock >= RIDE + REST:
		_next()


func _next() -> void:
	_drop_unit()
	_step += 1
	_clock = 0.0
	_landed = false
	if _step >= _steps.size():
		_show_end()
		return
	var step: Array = _steps[_step]
	var path: String = step[0]
	var route: String = step[1]
	_text.text = "%d von %d: %s" % [_step + 1, _steps.size(), {"power": "Superkraft", "talk": "Gesandtschaft"}.get(route, TownRules.VISITORS[path])]
	if route == "power":
		_clock = RIDE * 0.55
		return
	var domain: String = "air" if route == "talk" else route
	_ride = _find_way(domain)
	_unit = _stage._build_vehicle_mesh(_ride["domain"], path, false, course["look"])
	_stage._globe_root.add_child(_unit)
	_drive(0.0, 0.0)


## Units come from the neighbours, in turn from the left and the right.
func _find_way(domain: String) -> Dictionary:
	var home: Vector3 = _stage._cities[0]["normal"]
	for way: String in [domain, "air"]:
		for i: int in range(2):
			var path: Array[Vector3] = _stage._nav.compute_domain_path(_stage._cities[1 + (_step + i) % 2]["normal"], home, way)
			if path.size() >= 2:
				return {"path": path, "domain": way}
	return {"path": [_stage._cities[1]["normal"], home] as Array[Vector3], "domain": "air"}


func _drive(t: float, delta: float) -> void:
	# The unit stops at the wall instead of driving into the town hall.
	var state: Dictionary = CivGlobeNav.sample_path_state(_ride["path"], lerpf(0.12, 0.90, t), _ride["domain"])
	_unit.position = state["pos"]
	_stage._orient_vehicle(_unit, state["normal"], state["forward"])
	_stage._sway_unit(_ride, _unit, _ride["domain"], state["normal"], state["forward"], delta)


func _arrive() -> void:
	_landed = true
	var step: Array = _steps[_step]
	var path: String = step[0]
	_goal = float(step[2])
	var home: Vector3 = _stage._cities[0]["normal"]
	if step[1] == "power":
		AudioSynth.play_superpower()
		match path:
			"military":
				_stage._vfx.spawn_orbital_strike(_stage._globe_root, home)
			"economic":
				_stage._vfx.spawn_global_buyout(_stage._globe_root, home, [_stage._cities[1]["normal"], _stage._cities[2]["normal"]] as Array[Vector3])
			_:
				_stage._vfx.spawn_fanatical_wave(_stage._globe_root, home)
	else:
		_stage._vfx.spawn_beam(_stage._globe_root, _unit.position, home * (CivGlobeNav.surface_radius_at(home) + 0.75), path, 0.7)
		_stage._vfx.spawn_spark_burst(_stage._globe_root, home, tone(path), 10)
		match path:
			"military":
				AudioSynth.play_bite()
			"economic":
				AudioSynth.play_dna()
			_:
				AudioSynth.play_sing(1.2)
	_text.text = "%s %d %%" % [TownRules.MEASURES[path], int(step[2])]
	var fill: StyleBoxFlat = _bar.get_theme_stylebox("fill") as StyleBoxFlat
	fill.bg_color = tone(path)


static func tone(path: String) -> Color:
	return UITheme.ACCENT_RED if path == "military" else (UITheme.ACCENT_AMBER if path == "economic" else UITheme.ACCENT_GREEN)


func _show_end() -> void:
	over = true
	_goal = 100.0
	var path: String = str(_steps[-1][0])
	_stage._vfx.spawn_capture_burst(_stage._globe_root, _stage._cities[0]["normal"], tone(path))
	AudioSynth.play_evolve()
	_title.text = "%s hat deine Stadt %s gewonnen" % [course["by"], TownRules.WAYS[path]]
	_text.text = "Das war nur auf dem anderen Planeten. Hier bleibt sie deine, und die Gäste lassen %d Lumen da." % TownRules.THANKS
	_again.visible = true
	_on.text = "Weiter"


func close() -> void:
	AudioSynth.play_click()
	finished.emit()


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 12
	add_child(_ui)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.BG_PANEL, UITheme.GLASS_RIM, 20, 1))
	_ui.add_child(_card)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	_card.add_child(rows)
	_title = _make_label(18)
	_text = _make_label(14)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0.0, 10.0)
	for part: String in ["background", "fill"]:
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.set_corner_radius_all(5)
		box.bg_color = Color(0.02, 0.08, 0.11, 0.9) if part == "background" else tone(str(_steps[0][0]))
		_bar.add_theme_stylebox_override(part, box)
	var line: HBoxContainer = HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 8)
	for part: Control in [_title, _bar, _text, line]:
		rows.add_child(part)
	_again = UITheme.make_secondary_button("Wiederholung", Vector2(130.0, 48.0), "play")
	_again.pressed.connect(watch_again)
	line.add_child(_again)
	_on = UITheme.make_primary_button("Weiter", Vector2(130.0, 48.0))
	_on.pressed.connect(close)
	line.add_child(_on)


func _make_label(font_size: int) -> Label:
	var l: Label = Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", UITheme.get_ui_font(700))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	return l


func _layout() -> void:
	var view: Vector2 = LayoutManager.viewport_size
	_card.custom_minimum_size.x = minf(480.0, view.x - 24.0)
	_card.reset_size()
	var low: float = 14.0 + float(LayoutManager.safe_area_insets.get("bottom", 0.0)) + (view.y * 0.08 if view.y > view.x else 0.0)
	_card.position = Vector2((view.x - _card.size.x) * 0.5, view.y - _card.size.y - low)
