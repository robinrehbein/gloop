class_name CreatureDuel
extends Node3D
## A duel in rounds between two creatures. The other one gives away what it is up to, the player answers.
## Every round is written down, so the owner of the other creature can watch exactly the same fight later.

signal finished(result: Dictionary)

const GAP: float = DuelRules.ROOM
const ACT: float = 2.1
const HIT_AT: float = 0.42
const ORB: float = 74.0

const GameFeel: GDScript = preload("res://src/visual/game_feel.gd")
const RaidVisitScript: GDScript = preload("res://src/stages/raid/raid_visit.gd")

var log: Array = []
var replay: bool = false
var phase: String = "intro"
## What the other creature hints at: the likely move first.
var tell: Array[String] = []
var _planned: String = ""
var _moves: Array[String] = ["", ""]
var _sides: Array[Dictionary] = []
var _life: Array[float] = [100.0, 100.0]
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _t: float = 0.0
var _hit: bool = false
var _step: int = 0
var _cam: Camera3D
var _ground: Callable
var _at: Vector3 = Vector3.ZERO
var _yaw: float = 0.0
var _hidden: Array[Node3D] = []
var _blob: MeshInstance3D
var _bubbles: Array[Node3D] = []
var _ui: CanvasLayer
var _bars: Bars
var _buttons: Array[Button] = []
var _pad: Control
var _hint: Label
var _panel: PanelContainer
var _panel_title: Label
var _panel_text: Label
var _seen_view: Vector2 = Vector2.ZERO
var _shake: float = 0.0


# --- The fight on screen -----------------------------------------------------------------------

## Each side is {"node", "stats", "name"}, the own one first. With `rounds` that fight is shown again.
func begin(cam: Camera3D, mine: Dictionary, theirs: Dictionary, place: Dictionary, ground: Callable, bystanders: Array[Node3D], rounds: Array = []) -> void:
	_cam = cam
	_ground = ground
	_at = place["at"]
	_yaw = float(place["yaw"])
	_rng.randomize()
	for side: Dictionary in [mine, theirs]:
		var node: Node3D = side["node"]
		_sides.append({"node": node, "stats": side["stats"], "name": side["name"], "anim": node.get_node_or_null("ProceduralAnimator"),
			"was": node.transform, "shown": node.visible, "tall": 2.2 * node.scale.y, "long": _half_length(node)})
		node.visible = true
	for other: Node3D in bystanders:
		var to: Vector3 = other.position - _at
		if other.visible and absf(to.dot(_side())) < 7.0 and to.dot(_front()) > -2.2 and to.dot(_front()) < 13.0:
			_hidden.append(other)
			other.visible = false
	log = rounds.duplicate(true)
	replay = not rounds.is_empty()
	_blob = MeshInstance3D.new()
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 0.22
	ball.height = 0.44
	_blob.mesh = ball
	_blob.material_override = PartMeshFactory.make_solid_material(Color(0.62, 0.95, 0.28), 0.2, 0.0, Color(0.25, 0.5, 0.05))
	_blob.visible = false
	add_child(_blob)
	_build_ui()
	_place_sides([0.0, 0.0], 0.0)
	_go("intro")


## From the middle of the body to its nose, so that nobody runs through the other one.
static func _half_length(node: Node3D) -> float:
	var out: float = 0.8
	var back: Transform3D = node.global_transform.affine_inverse()
	for part: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = part as MeshInstance3D
		if mesh.mesh != null and mesh.visible:
			out = maxf(out, (back * mesh.global_transform * mesh.get_aabb()).end.z)
	return clampf(out * node.scale.z, 0.8, 2.3)


func _side() -> Vector3:
	return Vector3(cos(_yaw), 0.0, -sin(_yaw))


func _front() -> Vector3:
	return Vector3(sin(_yaw), 0.0, cos(_yaw))


func _exit_tree() -> void:
	_restore()


func _restore() -> void:
	for s: Dictionary in _sides:
		if is_instance_valid(s["node"]):
			(s["node"] as Node3D).transform = s["was"]
			(s["node"] as Node3D).visible = s["shown"]
	for other: Node3D in _hidden:
		if is_instance_valid(other):
			other.visible = true
	_sides.clear()
	_hidden.clear()


func _go(next: String) -> void:
	phase = next
	_t = 0.0
	_pad.visible = next == "choose"
	_panel.visible = next == "over"
	for b: Node3D in _bubbles:
		b.queue_free()
	_bubbles.clear()
	match next:
		"intro":
			_hint.text = "%s gegen %s" % [_sides[0]["name"], _sides[1]["name"]]
			AudioSynth.play_alpha_warning()
		"choose":
			var plan: Dictionary = DuelRules.plan_move(_sides[1]["stats"], _rng)
			tell.assign(plan["tell"])
			_planned = plan["move"]
			_hint.text = "%s plant wohl %s, vielleicht %s. Was machst du?" % [_sides[1]["name"], DuelRules.NAMES[tell[0]], DuelRules.NAMES[tell[1]]]
			for i: int in range(2):
				var b: Node3D = RaidVisitScript.bubble(str(DuelRules.ICONS[tell[i]]), i)
				b.scale = Vector3.ONE * (0.62 if i == 0 else 0.42)
				add_child(b)
				_bubbles.append(b)
		"act":
			_hit = false
			_hint.text = "%s gegen %s" % [DuelRules.NAMES[_moves[0]], DuelRules.NAMES[_moves[1]]]
		"over":
			_show_result()


## The answer of the player. Only counts while the other one is waiting for it.
func choose(index: int) -> void:
	if phase != "choose" or index < 0 or index >= DuelRules.MOVES.size():
		return
	AudioSynth.play_click()
	log.append(DuelRules.fight_round(_sides[0]["stats"], _sides[1]["stats"], DuelRules.MOVES[index], _planned, _life[0], _life[1]))
	_play_round()


func _play_round() -> void:
	_moves[0] = log[_step][0]
	_moves[1] = log[_step][1]
	_go("act")


## Called every frame by the phase, which stands still meanwhile.
func run(delta: float) -> void:
	_t += delta
	match phase:
		"intro":
			_place_sides([0.0, 0.0], delta)
			if _t > 1.5:
				if replay:
					_play_round()
				else:
					_go("choose")
		"choose":
			_place_sides([0.0, 0.0], delta)
		"act":
			_run_act(delta)
		"over":
			_place_sides([0.0, 0.0], delta)
	for i: int in range(_bubbles.size()):
		var up: float = float(_sides[1]["tall"]) + (0.15 if i == 0 else 0.3) + 0.05 * sin(_t * 3.0 + float(i))
		_bubbles[i].position = (_sides[1]["node"] as Node3D).position + Vector3.UP * up + _side() * (-0.3 if i == 0 else 0.6)
	for i: int in range(2):
		_bars.life[i] = _life[i]
	_bars.queue_redraw()
	_move_camera(delta)
	_layout()


func _run_act(delta: float) -> void:
	var p: float = _t / ACT
	var lunge: Array[float] = [0.0, 0.0]
	for i: int in range(2):
		var anim: ProceduralAnimator = _sides[i]["anim"]
		var move: String = _moves[i]
		if _t - delta < 0.38 and _t >= 0.38 and anim != null:
			anim.trigger_emote(move, 0.85)
			if move == "spit":
				AudioSynth.play_poison()
		if move != "spit":
			# Out to the other one, a short stand and back again.
			lunge[i] = smoothstep(0.10, HIT_AT, p) * (1.0 - smoothstep(0.58, 0.90, p)) * (1.0 if move == "charge" else 0.86)
	if lunge[0] > 0.0 and lunge[1] > 0.0:
		lunge[0] *= 0.52
		lunge[1] *= 0.52
	if _hit:
		# Whoever was countered is thrown back.
		for i: int in range(2):
			if DuelRules.BEATS[_moves[1 - i]] == _moves[i]:
				lunge[i] -= 0.42 * sin(clampf((p - HIT_AT) / 0.40, 0.0, 1.0) * PI)
	_place_sides(lunge, delta)
	_fly_blob(p)
	if not _hit and p >= HIT_AT:
		_hit = true
		_land_blows()
	if p >= 1.0:
		_blob.visible = false
		_step += 1
		if DuelRules.is_over(log.slice(0, _step)):
			_go("over")
		elif replay:
			_play_round()
		else:
			_go("choose")


func _fly_blob(p: float) -> void:
	_blob.visible = false
	for i: int in range(2):
		if _moves[i] == "spit" and p > 0.24 and p < HIT_AT:
			var way: float = (p - 0.24) / (HIT_AT - 0.24)
			var from: Vector3 = (_sides[i]["node"] as Node3D).position + Vector3.UP * float(_sides[i]["tall"]) * 0.5
			var to: Vector3 = (_sides[1 - i]["node"] as Node3D).position + Vector3.UP * float(_sides[1 - i]["tall"]) * 0.45
			_blob.position = from.lerp(to, way) + Vector3.UP * 0.9 * sin(way * PI)
			_blob.scale = Vector3.ONE * (0.8 + 0.4 * way)
			_blob.visible = true


func _land_blows() -> void:
	var row: Array = log[_step]
	for i: int in range(2):
		var loss: int = roundi(_life[i]) - int(row[2 + i])
		_life[i] = float(row[2 + i])
		var countered: bool = DuelRules.BEATS[_moves[1 - i]] == _moves[i]
		var node: Node3D = _sides[i]["node"]
		var tone: Color = Color(1.0, 0.86, 0.36) if countered else Color(1.0, 0.55, 0.42)
		GloopHUD.spawn_floating_text(_ui, _cam.unproject_position(node.position + Vector3.UP * float(_sides[i]["tall"])),
			("Konter! -%d" if countered else "-%d") % loss, tone, 24 if countered else 17)
		if countered:
			_hint.text = str(DuelRules.WHY[_moves[1 - i]])
			_shake = 0.22
	if _moves[0] == _moves[1]:
		_hint.text = "Beide hatten dieselbe Idee."
	AudioSynth.play_bite()
	TouchInput.vibrate(22)


## Puts both on their spot. `lunge` 1 stands right in front of the other one, below 0 behind the own spot.
func _place_sides(lunge: Array, delta: float) -> void:
	for i: int in range(2):
		var node: Node3D = _sides[i]["node"]
		var sign_x: float = -1.0 if i == 0 else 1.0
		var old: Vector3 = node.position
		var reach: float = maxf(0.6, GAP * 2.0 - 0.85 * (float(_sides[0]["long"]) + float(_sides[1]["long"])))
		var spot: Vector3 = _at + _side() * sign_x * (GAP - reach * float(lunge[i]))
		spot.y = float(_ground.call(spot.x, spot.z))
		if _moves[i] == "charge" and float(lunge[i]) > 0.05 and phase == "act":
			spot.y += 0.12 * absf(sin(_t * 16.0))
		node.position = spot
		var ahead: Vector3 = _side() * -sign_x + _front() * 0.28
		node.rotation = Vector3(0.0, atan2(ahead.x, ahead.z), 0.0)
		var anim: ProceduralAnimator = _sides[i]["anim"]
		if anim != null:
			anim.is_swimming = false
			anim.is_gliding = false
			anim.is_jumping = false
			anim.move_speed = clampf(Vector2(spot.x - old.x, spot.z - old.z).length() / maxf(delta, 0.001), 0.0, 7.0) if phase == "act" and delta > 0.0 else 0.0


func _move_camera(delta: float) -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var ratio: float = view.x / maxf(1.0, view.y)
	_cam.fov = 50.0
	# Wide enough for both and their bubbles, whatever the shape of the screen.
	var tall: float = maxf(float(_sides[0]["tall"]), float(_sides[1]["tall"]))
	var far: float = maxf((GAP + 2.1) / (tan(deg_to_rad(25.0)) * ratio), (tall + 2.6) * 0.5 / tan(deg_to_rad(25.0)))
	far *= lerpf(1.18, 1.0, smoothstep(0.0, 1.4, _t)) if phase == "intro" else 1.0
	var eye: Vector3 = _at + _front() * far + Vector3.UP * (1.0 + far * 0.20)
	eye.y = maxf(eye.y, float(_ground.call(eye.x, eye.z)) + 0.8)
	_cam.look_at_from_position(eye, _at + Vector3.UP * (tall * 0.5 + (0.1 if ratio > 1.0 else -0.6)))
	_shake = GameFeel.shake(_cam, _shake, delta)
	GameFeel.set_view_line(eye, _at + Vector3.UP, 1.0)


# --- Buttons and words -------------------------------------------------------------------------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 12
	add_child(_ui)
	_bars = Bars.new()
	_bars.names = [str(_sides[0]["name"]), str(_sides[1]["name"])]
	_ui.add_child(_bars)
	_hint = _make_label(19, UITheme.TEXT_PRIMARY)
	_ui.add_child(_hint)
	_pad = Control.new()
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_pad)
	for i: int in range(DuelRules.MOVES.size()):
		var move: String = DuelRules.MOVES[i]
		var orb: Button = UITheme.make_action_orb(str(DuelRules.ICONS[move]), str(DuelRules.NAMES[move]), UITheme.ACCENT_CYAN, ORB)
		orb.pressed.connect(choose.bind(i))
		_pad.add_child(orb)
		_buttons.append(orb)
		var below: Label = _make_label(14, UITheme.ACCENT_AMBER)
		below.text = "schlägt %s" % DuelRules.NAMES[DuelRules.BEATS[move]]
		below.position = Vector2(-25.0, ORB + 17.0)
		below.size = Vector2(ORB + 50.0, 20.0)
		orb.add_child(below)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.BG_PANEL, UITheme.GLASS_RIM, 20, 1))
	_ui.add_child(_panel)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	_panel.add_child(rows)
	_panel_title = _make_label(22, UITheme.TEXT_PRIMARY)
	_panel_text = _make_label(14, UITheme.TEXT_PRIMARY)
	_panel_text.custom_minimum_size = Vector2(290.0, 0.0)
	rows.add_child(_panel_title)
	rows.add_child(_panel_text)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(line)
	var again: Button = UITheme.make_secondary_button("Wiederholung", Vector2(130.0, 48.0), "play")
	again.pressed.connect(watch_again)
	line.add_child(again)
	var on: Button = UITheme.make_primary_button("Weiter", Vector2(130.0, 48.0))
	on.pressed.connect(close)
	line.add_child(on)


func _make_label(font_size: int, color: Color) -> Label:
	var l: Label = Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", UITheme.get_ui_font(700))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.07, 0.10, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	return l


func _layout() -> void:
	var view: Vector2 = LayoutManager.viewport_size
	if view == _seen_view and not _panel.visible:
		return
	_seen_view = view
	var top: float = 14.0 + float(LayoutManager.safe_area_insets.get("top", 0.0))
	# The gear of the pause menu sits in the upper right corner.
	var wide: float = minf(620.0, view.x - 150.0)
	_bars.size = Vector2(wide, 44.0)
	_bars.position = Vector2((view.x - wide) * 0.5, top)
	var words: float = minf(560.0, view.x - 40.0)
	_hint.size = Vector2(words, 0.0)
	_hint.position = Vector2((view.x - words) * 0.5, top + 52.0)
	var step: float = minf(136.0, (view.x - 24.0 - ORB) / 3.0)
	_pad.position = Vector2(view.x * 0.5 - step * 1.5 - ORB * 0.5, view.y - ORB - 44.0 - float(LayoutManager.safe_area_insets.get("bottom", 0.0)) - (view.y * 0.10 if view.y > view.x else 0.0))
	for i: int in range(_buttons.size()):
		_buttons[i].position = Vector2(step * float(i), 0.0)
	_panel.reset_size()
	_panel.position = Vector2((view.x - _panel.size.x) * 0.5, view.y - _panel.size.y - (view.y * 0.14 if view.y > view.x else 24.0))


func _show_result() -> void:
	_hint.text = ""
	var how: int = DuelRules.outcome(log)
	_panel_title.text = ["Verloren", "Unentschieden", "Gewonnen!"][how + 1]
	_panel_text.text = "%d Runden. Niemand verliert dabei etwas." % log.size()
	for i: int in range(2):
		var anim: ProceduralAnimator = _sides[i]["anim"]
		if anim != null:
			anim.trigger_emote("celebrate" if how == (1 if i == 0 else -1) else "pose", 2.4)
	if how >= 0:
		AudioSynth.play_evolve()
	else:
		AudioSynth.play_hurt()


## Lets the phase add what the fight has brought.
func add_words(text: String) -> void:
	_panel_text.text += "\n" + text


func watch_again() -> void:
	replay = true
	_step = 0
	_life.assign([100.0, 100.0])
	_play_round()


func close() -> void:
	if phase != "over":
		return
	AudioSynth.play_click()
	_restore()
	finished.emit({"log": log, "won": DuelRules.outcome(log)})


## Both lives at the upper edge of the screen.
class Bars:
	extends Control
	var names: Array = ["", ""]
	var life: Array[float] = [100.0, 100.0]
	var _late: Array[float] = [100.0, 100.0]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		for i: int in range(2):
			_late[i] = maxf(life[i], move_toward(_late[i], life[i], delta * 40.0)) if _late[i] > life[i] else life[i]

	func _draw() -> void:
		var font: Font = UITheme.get_display_font(650)
		var half: float = size.x * 0.5 - 8.0
		for i: int in range(2):
			var x: float = 0.0 if i == 0 else size.x - half
			draw_style_box(UITheme.make_panel_style(Color(0.02, 0.09, 0.13, 0.86), UITheme.GLASS_RIM, 14, 1), Rect2(x, 0.0, half, size.y))
			var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
			draw_string(font, Vector2(x + 12.0, 18.0), str(names[i]), align, half - 24.0, 14, UITheme.TEXT_PRIMARY)
			var track: Rect2 = Rect2(x + 12.0, 26.0, half - 24.0, 9.0)
			_strip(track, 100.0, i, Color(0.02, 0.04, 0.07, 0.9))
			_strip(track, _late[i], i, Color(1.0, 0.92, 0.80))
			_strip(track, life[i], i, Color(0.36, 0.90, 0.52) if i == 0 else Color(0.98, 0.42, 0.34))

	func _strip(track: Rect2, part: float, i: int, tone: Color) -> void:
		var wide: float = track.size.x * part / 100.0
		if wide > 0.5:
			var box: StyleBoxFlat = StyleBoxFlat.new()
			box.bg_color = tone
			box.set_corner_radius_all(int(minf(4.0, wide * 0.5)))
			# Both empty from the middle towards their own edge.
			draw_style_box(box, Rect2(track.position.x if i == 0 else track.end.x - wide, track.position.y, wide, track.size.y))
