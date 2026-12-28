class_name LoadingVeil
extends ColorRect
## Covers the change between two phases: fades in, stays while the next world is built, fades out.

const FADE_IN: float = 0.22
const FADE_OUT: float = 0.45

const STORY: int = -1

## Per phase: title, tip, dark and bright colour.
const LOOKS: Dictionary = {
	STORY: ["Es geht weiter …", "", Color(0.03, 0.05, 0.14), Color(0.30, 0.46, 0.78)],
	GameState.Stage.MAIN_MENU: ["Gloop", "", Color(0.02, 0.09, 0.16), Color(0.14, 0.62, 0.72)],
	GameState.Stage.CELL: ["Im Urmeer", "Friss, wachse und weiche den Großen aus.", Color(0.01, 0.08, 0.20), Color(0.08, 0.58, 0.78)],
	GameState.Stage.CREATURE: ["An Land", "Tippe auf Boden, Futter oder Tiere, um hinzulaufen.", Color(0.03, 0.12, 0.10), Color(0.32, 0.68, 0.36)],
	GameState.Stage.TRIBAL: ["Am Lagerfeuer", "Freunde gewinnst du mit Musik, Feinde mit Waffen.", Color(0.13, 0.05, 0.05), Color(0.88, 0.48, 0.18)],
	GameState.Stage.CIV: ["Eine Welt voller Städte", "Erobern, bekehren oder kaufen: Du hast die Wahl.", Color(0.05, 0.07, 0.16), Color(0.80, 0.62, 0.30)],
	GameState.Stage.SPACE: ["Zu den Sternen", "Wärme, Luft und Leben machen aus Wüsten grüne Welten.", Color(0.03, 0.02, 0.10), Color(0.42, 0.34, 0.86)],
	GameState.Stage.EDITOR: ["In die Werkstatt", "Zieh an den goldenen Tropfen, um den Körper zu verlängern.", Color(0.02, 0.10, 0.14), Color(0.16, 0.70, 0.62)],
	GameState.Stage.RAID: ["Zu fremden Dörfern", "Als Gast oder mit Kriegern: Du entscheidest.", Color(0.14, 0.05, 0.04), Color(0.90, 0.40, 0.22)],
}

var _title: Label
var _tip: Label
var _bar: ProgressBar
var _tween: Tween = null
var _run: int = 0


func _init() -> void:
	name = "StageTransitionFade"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modulate.a = 0.0
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/loading_veil.gdshader")
	material = mat

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	_title = _make_label(UITheme.get_display_font(), 38, Color(0.96, 1.0, 0.98))
	_title.name = "LoadingLabel"
	box.add_child(_title)
	_tip = _make_label(UITheme.get_ui_font(), 16, Color(0.88, 0.96, 0.98, 0.92))
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_tip)
	# Its room is always there, so that the title does not jump.
	_bar = ProgressBar.new()
	_bar.name = "LoadingBar"
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.custom_minimum_size = Vector2(190.0, 8.0)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.modulate.a = 0.0
	box.add_child(_bar)


func _make_label(font: Font, font_size: int, color: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.03, 0.08, 0.55))
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func dress(stage: int) -> void:
	var look: Array = LOOKS.get(stage, LOOKS[GameState.Stage.MAIN_MENU])
	_title.text = look[0]
	_tip.text = look[1]
	_tip.visible = not _tip.text.is_empty()
	_bar.value = 0.0
	_bar.modulate.a = 0.0
	for part: Array in [["background", Color((look[2] as Color).lerp(Color.WHITE, 0.12), 0.7)], ["fill", (look[3] as Color).lerp(Color.WHITE, 0.45)]]:
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.bg_color = part[1]
		box.set_corner_radius_all(4)
		_bar.add_theme_stylebox_override(part[0], box)
	var mat: ShaderMaterial = material as ShaderMaterial
	mat.set_shader_parameter("dark", look[2])
	mat.set_shader_parameter("bright", look[3])
	var vp: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(2.0, 1.0)
	mat.set_shader_parameter("aspect", vp.x / maxf(vp.y, 1.0))
	_tip.custom_minimum_size.x = clampf(vp.x - 48.0, 120.0, 460.0)


## How much of the next world is there. The bar only comes up if there is something to wait for.
func show_share(share: float) -> void:
	_bar.value = maxf(_bar.value, clampf(share, 0.0, 1.0))
	if share < 1.0:
		_bar.modulate.a = minf(1.0, _bar.modulate.a + 0.08)


## Returns once the veil covers everything and has been drawn.
func cover(stage: int) -> void:
	_stop()
	var run: int = _run
	dress(stage)
	visible = true
	# Nobody presses buttons of a world that is no longer there.
	mouse_filter = Control.MOUSE_FILTER_STOP
	var from: float = modulate.a
	var start: int = Time.get_ticks_msec()
	while modulate.a < 1.0:
		await get_tree().process_frame
		if run != _run or not is_inside_tree():
			return
		modulate.a = minf(1.0, from + float(Time.get_ticks_msec() - start) / (FADE_IN * 1000.0))
	for _i: int in range(2):
		await get_tree().process_frame
		if not is_inside_tree():
			return


## The first frames of a new world are long; the fade starts after them, or nobody would see it.
func lift() -> void:
	_stop()
	if not is_inside_tree() or not visible:
		return
	var run: int = _run
	for _i: int in range(3):
		await get_tree().process_frame
		if run != _run or not is_inside_tree():
			return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, FADE_OUT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(hide)


func _stop() -> void:
	_run += 1
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
