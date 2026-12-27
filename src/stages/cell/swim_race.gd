class_name SwimRace
extends Node3D

## A race through the gates of one water against stored tracks. The cell phase keeps steering the own
## cell; this node owns the course, the other swimmers and what the player sees of the race.

const MeshFuse: Script = preload("res://src/visual/mesh_fuse.gd")

signal finished(result: Dictionary)

const NEXT: Color = Color(1.0, 0.80, 0.30)
const LATER: Color = Color(0.42, 0.92, 1.0)
const COUNT_SEC: float = 3.0

var phase: String = "count" # count, swim, over
var water: int = 0
var seconds: float = 0.0
var place: int = 1
var time: int = 0
var track: Array[int] = []
var swimmers: Array[Dictionary] = []

var _cam: Camera3D
var _player: Node3D
var _origin: Vector3 = Vector3.ZERO
var _scale: float = 1.0
var _gates: PackedVector2Array
var _hurdles: PackedVector2Array
var _rings: Array[MeshInstance3D] = []
var _spikes: Array[MeshInstance3D] = []
var _next: int = 0
var _before: Vector2 = Vector2.ZERO
var _wait: float = COUNT_SEC
var _hurt: float = 0.0
var _seen_count: int = 0
var _mats: Array[StandardMaterial3D] = []
var _ui: CanvasLayer
var _top: Label
var _big: Label
var _quit: Button
var _panel: PanelContainer
var _rows: VBoxContainer
var _world_line: Label
var _arrow: Pointer


## `others` holds {"name", "look", "run", "own"}; `own` marks the best time of the player.
func begin(cam: Camera3D, player: Node3D, race_water: int, stretch: float, others: Array[Dictionary]) -> void:
	_cam = cam
	_player = player
	water = race_water
	_scale = stretch
	_origin = SwimRules.start_of(water)
	_gates = SwimRules.gates(water)
	_hurdles = SwimRules.hurdles(water)
	_build_course()
	var side: float = 1.0
	for o: Dictionary in others:
		var node: Node3D = PartMeshFactory.build_creature_actor(o["look"])
		MeshFuse.fuse_creature(node)
		add_child(node)
		var ring: MeshInstance3D = _ring(1.05, 0.045, 0 if bool(o.get("own", false)) else 1)
		ring.position.y = -0.1
		node.add_child(ring)
		var swimmer: Dictionary = o.duplicate()
		swimmer.merge({"node": node, "anim": node.get_node_or_null("ProceduralAnimator"), "next": 0, "at": Vector2.ZERO, "lane": side, "yaw": 0.0}, true)
		side = -side if side > 0.0 else 1.0 - side
		swimmers.append(swimmer)
	_build_ui()
	restart()


func restart() -> void:
	phase = "count"
	_wait = COUNT_SEC
	_seen_count = 0
	seconds = 0.0
	time = 0
	track = [0, 0]
	_next = 0
	_before = Vector2.ZERO
	_panel.visible = false
	_player.position = _origin
	_player.rotation.y = _yaw_to(Vector2.ZERO, _gates[0])
	for s: Dictionary in swimmers:
		s["next"] = 0
		s["at"] = Vector2.ZERO
		s["yaw"] = _player.rotation.y
	_paint_gates()
	_move_swimmers(0.0)


func may_swim() -> bool:
	return phase == "swim"


## Runs after the own cell has moved. Returns how much of its speed the cell keeps.
func run(delta: float) -> float:
	var keeps: float = 1.0
	_hurt = maxf(0.0, _hurt - delta)
	if phase == "count":
		_wait -= delta
		var n: int = int(ceilf(_wait))
		if n != _seen_count:
			_seen_count = n
			AudioSynth.play_snap(n <= 0)
		_big.text = str(maxi(1, n))
		_big.pivot_offset = _big.size * 0.5
		_big.scale = Vector2.ONE * (1.0 + 0.35 * (_wait - floorf(_wait)))
		if _wait <= 0.0:
			phase = "swim"
			_big.scale = Vector2.ONE
			_big.text = "Los!"
			AudioSynth.play_dodge()
			TouchInput.vibrate(24)
	elif phase == "swim":
		var old_seconds: float = seconds
		seconds += delta
		var here: Vector2 = _to_course(_player.position)
		keeps = _touch_hurdles(here)
		if _next < _gates.size() and SwimRules.passes(_before, here, _gates[_next], SwimRules.GATE):
			_pass_gate()
		# The place exactly at every step, between two pictures.
		while float(track.size() / 2) * SwimRules.STEP <= seconds and phase == "swim":
			var f: float = clampf((float(track.size() / 2) * SwimRules.STEP - old_seconds) / maxf(0.0001, delta), 0.0, 1.0)
			_note(_before.lerp(here, f))
		_before = here
		if seconds > 0.7:
			_big.text = ""
		if phase == "swim" and seconds * 1000.0 > float(SwimRules.MAX_TIME - 500):
			finished.emit({})
			return 1.0
	else:
		seconds += delta
	_move_swimmers(delta)
	_refresh_ui()
	return keeps


func _pass_gate() -> void:
	_next += 1
	TouchInput.vibrate(12)
	if _next < _gates.size():
		AudioSynth.play_chord([440.0 * pow(1.0595, float(_next) * 1.0)], 0.16, 0.10)
		_paint_gates()
		return
	time = clampi(roundi(seconds * 1000.0), SwimRules.MIN_TIME, SwimRules.MAX_TIME)
	while track.size() / 2 < SwimRules.places_in(time):
		_note(_to_course(_player.position))
	track.resize(SwimRules.places_in(time) * 2)
	place = 1
	for s: Dictionary in swimmers:
		if not bool(s.get("own", false)) and int(s["run"]["time"]) < time:
			place += 1
	phase = "over"
	_paint_gates()
	_show_result()


func _note(at: Vector2) -> void:
	track.append_array([roundi(at.x * 10.0), roundi(at.y * 10.0)])


func _touch_hurdles(here: Vector2) -> float:
	if _hurt > 0.0:
		return 1.0
	for i: int in range(_hurdles.size()):
		if here.distance_to(_hurdles[i]) < SwimRules.HURDLE + 0.35:
			_hurt = 1.0
			AudioSynth.play_hurt()
			TouchInput.vibrate(30)
			return 0.2
	return 1.0


## Everybody at a moment of the race, ranked by gates and the way left to the next one.
func _move_swimmers(delta: float) -> void:
	var mine: float = float(_next) - _before.distance_to(_gates[mini(_next, _gates.size() - 1)]) * 0.01
	var ahead: int = 0
	for s: Dictionary in swimmers:
		var node: Node3D = s["node"]
		var was: Vector2 = s["at"]
		var now: Vector2 = SwimRules.place_at(s["run"], seconds)
		s["at"] = now
		while int(s["next"]) < _gates.size() and SwimRules.passes(was, now, _gates[s["next"]], SwimRules.GATE + 0.6):
			s["next"] += 1
			was = _gates[int(s["next"]) - 1]
		var gone: Vector2 = now - _to_course(node.position) if delta > 0.0 else Vector2.ZERO
		if delta > 0.0 and gone.length() > 0.01:
			s["yaw"] = lerp_angle(float(s["yaw"]), _yaw_to(Vector2.ZERO, gone), 1.0 - exp(-delta * 9.0))
		node.rotation.y = s["yaw"]
		# Side by side at the start, on their own track soon after.
		var apart: Vector2 = (_gates[0].normalized().orthogonal() * float(s["lane"]) * 1.7 * maxf(0.0, 1.0 - seconds * 0.5))
		if seconds > float(s["run"]["time"]) * 0.001:
			apart = (now - _gates[_gates.size() - 2]).normalized().orthogonal() * float(s["lane"]) * 1.7 * minf(1.0, seconds - float(s["run"]["time"]) * 0.001)
		node.position = to_world(now + apart) + Vector3(0.0, -0.75 * _scale, 0.0)
		node.scale = _player.scale * 0.92
		var anim: ProceduralAnimator = s["anim"] as ProceduralAnimator
		if anim != null:
			anim.is_swimming = true
			anim.move_speed = 0.0 if delta <= 0.0 else minf(12.0, gone.length() * _scale / delta)
		var theirs: float = float(s["next"]) - now.distance_to(_gates[mini(int(s["next"]), _gates.size() - 1)]) * 0.01
		if not bool(s.get("own", false)) and theirs > mine:
			ahead += 1
	if phase == "swim":
		place = 1 + ahead


func to_world(p: Vector2) -> Vector3:
	return _origin + Vector3(p.x, 0.0, p.y) * _scale


func _to_course(pos: Vector3) -> Vector2:
	return Vector2(pos.x - _origin.x, pos.z - _origin.z) / _scale


func _yaw_to(from: Vector2, to: Vector2) -> float:
	return atan2(to.x - from.x, to.y - from.y)


# --- The course ---------------------------------------------------------------------------------

static func glow(color: Color, alpha: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color, alpha)
	return mat


func _ring(radius: float, thick: float, mat: int) -> MeshInstance3D:
	var mesh: TorusMesh = TorusMesh.new()
	mesh.inner_radius = radius - thick
	mesh.outer_radius = radius + thick
	mesh.rings = 48
	mesh.ring_segments = 8
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mats[mat]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build_course() -> void:
	_mats = [glow(NEXT, 0.95), glow(LATER, 0.55), glow(LATER, 0.14)]
	for i: int in range(_gates.size()):
		var ring: MeshInstance3D = _ring(SwimRules.GATE * _scale, 0.13 * _scale, 1)
		ring.position = to_world(_gates[i]) + Vector3(0.0, -0.4, 0.0)
		add_child(ring)
		_rings.append(ring)
	var spike: ArrayMesh = _spike_ball()
	var red: StandardMaterial3D = StandardMaterial3D.new()
	red.albedo_color = Color(0.86, 0.20, 0.26)
	red.roughness = 0.45
	red.emission_enabled = true
	red.emission = Color(0.55, 0.06, 0.10)
	for h: Vector2 in _hurdles:
		var ball: MeshInstance3D = MeshInstance3D.new()
		ball.mesh = spike
		ball.material_override = red
		ball.position = to_world(h)
		ball.scale = Vector3.ONE * SwimRules.HURDLE * _scale
		add_child(ball)
		_spikes.append(ball)
	# A string of pearls shows the way from gate to gate.
	var way: Curve2D = Curve2D.new()
	var points: PackedVector2Array = SwimRules.way(water)
	for i: int in range(points.size()):
		var pull: Vector2 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) * 0.16
		way.add_point(points[i], -pull, pull)
	var pearl: SphereMesh = SphereMesh.new()
	pearl.radius = 0.11 * _scale
	pearl.height = pearl.radius * 2.0
	pearl.radial_segments = 8
	pearl.rings = 4
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = pearl
	many.instance_count = int(way.get_baked_length() / 1.3)
	for i: int in range(many.instance_count):
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, to_world(way.sample_baked(float(i) * 1.3)) + Vector3(0.0, -0.6, 0.0)))
	var line: MultiMeshInstance3D = MultiMeshInstance3D.new()
	line.multimesh = many
	line.material_override = _mats[1]
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)


static func _spike_ball() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var core: SphereMesh = SphereMesh.new()
	core.radius = 0.6
	core.height = 1.2
	core.radial_segments = 16
	core.rings = 8
	st.append_from(core, 0, Transform3D.IDENTITY)
	var thorn: CylinderMesh = CylinderMesh.new()
	thorn.top_radius = 0.0
	thorn.bottom_radius = 0.13
	thorn.height = 0.55
	thorn.radial_segments = 6
	thorn.rings = 1
	for i: int in range(26):
		var y: float = 1.0 - 2.0 * (float(i) + 0.5) / 26.0
		var a: float = float(i) * 2.39996
		var up: Vector3 = Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
		st.append_from(thorn, 0, Transform3D(Basis(Quaternion(Vector3.UP, up)), up * 0.82))
	return st.commit()


func _paint_gates() -> void:
	for i: int in range(_rings.size()):
		_rings[i].visible = i >= _next
		_rings[i].material_override = _mats[0 if i == _next else (1 if i == _next + 1 else 2)]


# --- What the player reads ----------------------------------------------------------------------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 13
	add_child(_ui)
	_arrow = Pointer.new()
	_ui.add_child(_arrow)
	for s: Dictionary in swimmers:
		var tag: Label = _label(13, NEXT if bool(s.get("own", false)) else UITheme.TEXT_PRIMARY)
		tag.text = str(s["name"])
		_ui.add_child(tag)
		s["tag"] = tag
	_top = _label(24, UITheme.TEXT_PRIMARY)
	_ui.add_child(_top)
	_big = _label(76, NEXT)
	_ui.add_child(_big)
	_quit = UITheme.make_secondary_button("Aufgeben", Vector2(110.0, 44.0), "close")
	_quit.pressed.connect(func() -> void:
		AudioSynth.play_click()
		finished.emit({})
	)
	_ui.add_child(_quit)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.BG_PANEL, UITheme.GLASS_RIM, 20, 1))
	_panel.visible = false
	_ui.add_child(_panel)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 5)
	_panel.add_child(_rows)


static func _label(font_size: int, color: Color) -> Label:
	var l: Label = Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", UITheme.get_ui_font(700))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.07, 0.10, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	return l


func _refresh_ui() -> void:
	var view: Vector2 = LayoutManager.viewport_size
	var top: float = 12.0 + float(LayoutManager.safe_area_insets.get("top", 0.0))
	_top.visible = phase != "over"
	_quit.visible = phase != "over"
	_top.text = "%s\nPlatz %d von %d · Tor %d/%d" % [SwimRules.clock(int(seconds * 1000.0)), place, _others() + 1, _next, _gates.size()]
	_top.add_theme_font_size_override("font_size", 20)
	_top.reset_size()
	_top.position = Vector2((view.x - _top.size.x) * 0.5, top)
	_big.reset_size()
	_big.position = Vector2((view.x - _big.size.x) * 0.5, view.y * 0.24 - _big.size.y * 0.5)
	_quit.position = Vector2(12.0 + float(LayoutManager.safe_area_insets.get("left", 0.0)), view.y - _quit.size.y - 18.0 - float(LayoutManager.safe_area_insets.get("bottom", 0.0)))
	if _panel.visible:
		_panel.reset_size()
		_panel.position = Vector2((view.x - _panel.size.x) * 0.5, maxf(12.0, view.y - _panel.size.y - (view.y * 0.14 if view.y > view.x else 14.0)))
	for s: Dictionary in swimmers:
		var tag: Label = s["tag"]
		var above: Vector3 = (s["node"] as Node3D).position + Vector3(0.0, 0.0, -1.25 * _player.scale.x)
		tag.visible = phase != "over" and not _cam.is_position_behind(above)
		tag.reset_size()
		tag.position = _cam.unproject_position(above) - Vector2(tag.size.x * 0.5, tag.size.y)
	_arrow.visible = phase != "over"
	if _arrow.visible:
		_arrow.aim(_cam.unproject_position(_player.position), _cam.unproject_position(to_world(_gates[mini(_next, _gates.size() - 1)])), view)


func _others() -> int:
	return swimmers.filter(func(s: Dictionary) -> bool: return not bool(s.get("own", false))).size()


func _show_result() -> void:
	for c: Node in _rows.get_children():
		c.queue_free()
	var title: Label = _label(22, NEXT if place == 1 else UITheme.TEXT_PRIMARY)
	title.text = "Gewonnen!" if place == 1 else "Platz %d" % place
	_rows.add_child(title)
	var all: Array[Dictionary] = [{"name": "Du", "time": time, "me": true}]
	for s: Dictionary in swimmers:
		all.append({"name": str(s["name"]), "time": int(s["run"]["time"]), "me": false})
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["time"]) < int(b["time"]))
	for a: Dictionary in all:
		var row: HBoxContainer = HBoxContainer.new()
		row.custom_minimum_size.x = 270.0
		var who: Label = _label(15, NEXT if bool(a["me"]) else UITheme.TEXT_PRIMARY)
		who.text = str(a["name"])
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.clip_text = true
		var when: Label = _label(15, NEXT if bool(a["me"]) else UITheme.TEXT_PRIMARY)
		when.text = SwimRules.clock(int(a["time"]))
		row.add_child(who)
		row.add_child(when)
		_rows.add_child(row)
	_world_line = _label(13, LATER)
	_world_line.visible = false
	_rows.add_child(_world_line)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	_rows.add_child(line)
	var again: Button = UITheme.make_secondary_button("Nochmal", Vector2(130.0, 48.0), "redo")
	again.pressed.connect(_close.bind(true))
	line.add_child(again)
	var on: Button = UITheme.make_primary_button("Weiter", Vector2(130.0, 48.0))
	on.pressed.connect(_close.bind(false))
	line.add_child(on)
	_panel.visible = true
	if place == 1:
		AudioSynth.play_evolve()
	else:
		AudioSynth.play_milestone()


## The place among all players, which the server sends a moment later.
func add_words(text: String) -> void:
	if _world_line != null and is_instance_valid(_world_line):
		_world_line.text = text if _world_line.text.is_empty() else _world_line.text + "\n" + text
		_world_line.visible = true


func _close(again: bool) -> void:
	AudioSynth.play_click()
	finished.emit({"time": time, "track": track, "place": place, "again": again})


## Shows where the next gate lies when it is outside the picture.
class Pointer:
	extends Control
	var _at: Vector2 = Vector2.ZERO
	var _dir: Vector2 = Vector2.ZERO

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func aim(from: Vector2, to: Vector2, view: Vector2) -> void:
		var room: Rect2 = Rect2(Vector2.ZERO, view).grow(-46.0)
		_dir = Vector2.ZERO
		if not room.has_point(to):
			_dir = (to - from).normalized()
			var far: Vector2 = Vector2(INF, INF)
			if absf(_dir.x) > 0.001:
				far.x = ((room.end.x if _dir.x > 0.0 else room.position.x) - from.x) / _dir.x
			if absf(_dir.y) > 0.001:
				far.y = ((room.end.y if _dir.y > 0.0 else room.position.y) - from.y) / _dir.y
			# Close to the cell, where the eyes are, not at the far edge.
			_at = from + _dir * minf(minf(far.x, far.y), minf(view.x, view.y) * 0.36)
		queue_redraw()

	func _draw() -> void:
		if _dir == Vector2.ZERO:
			return
		var side: Vector2 = _dir.orthogonal()
		var shape: PackedVector2Array = [_at + _dir * 20.0, _at - _dir * 11.0 + side * 15.0, _at - _dir * 4.0, _at - _dir * 11.0 - side * 15.0]
		draw_colored_polygon(shape, SwimRace.NEXT)
		shape.append(shape[0])
		draw_polyline(shape, Color(0.02, 0.07, 0.10, 0.9), 2.5, true)
