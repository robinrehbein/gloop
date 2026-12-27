extends Node

## Game controller. The left stick moves, the right stick looks around, the d-pad jumps from button
## to button and A presses. Pressing is a real touch, so everything a finger can do works here too,
## even dragging parts in the editor. In menus and the editor the left stick moves a free pointer.

## Buttons a stage gives its own meaning: "x", "y", "b", "lb", "rb", "r3".
signal pad_button(id: String)

const FINGER: int = 9
const DEADZONE: float = 0.18
const POINTER_SPEED: float = 880.0
const LOOK_SPEED: float = 460.0
const ZOOM_SPEED: float = 6.0
const HINT_SECS: float = 8.0
const NAMES: Dictionary = {
	JOY_BUTTON_X: "x", JOY_BUTTON_Y: "y", JOY_BUTTON_B: "b",
	JOY_BUTTON_LEFT_SHOULDER: "lb", JOY_BUTTON_RIGHT_SHOULDER: "rb", JOY_BUTTON_RIGHT_STICK: "r3",
}
const STEPS: Dictionary = {
	JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN,
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT,
}

## True from the first controller input until a finger or the mouse takes over.
var active: bool = false
var device: int = 0
var pointer: Vector2 = Vector2(640.0, 360.0)
## The button the d-pad stands on.
var snapped: Control = null

var _axes: Dictionary = {}
var _held: String = ""
var _dpad: Vector2 = Vector2.ZERO
var _repeat: float = 0.0
var _scroll: float = 0.0
var _stage: int = -1
var _hint_left: float = 0.0
var _layer: CanvasLayer
var _mark: PadMark


## Pointer, frame around the chosen button and the short list of controls.
class PadMark extends Control:
	var frame: Rect2 = Rect2()
	var at: Vector2 = Vector2.ZERO
	var show_pointer: bool = false
	var pressed: bool = false
	var hint: Array = []
	var hint_alpha: float = 0.0

	func _draw() -> void:
		if frame.size.x > 0.0:
			var box: StyleBoxFlat = StyleBoxFlat.new()
			box.draw_center = false
			box.set_corner_radius_all(int(minf(22.0, minf(frame.size.x, frame.size.y) * 0.5) + 5.0))
			box.set_border_width_all(7)
			box.border_color = Color(0.01, 0.07, 0.09, 0.75)
			draw_style_box(box, frame.grow(7.0))
			box.set_border_width_all(4)
			box.border_color = UITheme.ACCENT_AMBER
			draw_style_box(box, frame.grow(5.5))
		if show_pointer:
			var r: float = 9.0 if pressed else 12.0
			draw_arc(at, r, 0.0, TAU, 32, Color(0.01, 0.07, 0.09, 0.8), 6.0, true)
			draw_arc(at, r, 0.0, TAU, 32, UITheme.ACCENT_AMBER if pressed else Color.WHITE, 3.0, true)
			draw_circle(at, 2.4, Color.WHITE, true, -1.0, true)
		if hint_alpha > 0.01 and not hint.is_empty():
			_draw_hint()

	func _draw_hint() -> void:
		var font: Font = UITheme.get_ui_font(700)
		var wide: float = 24.0
		for pair: Array in hint:
			wide += _key_width(font, pair[0]) + font.get_string_size(pair[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 26.0
		var fit: float = minf(1.0, (size.x - 24.0) / wide)
		draw_set_transform(Vector2((size.x - wide * fit) * 0.5, size.y * 0.24), 0.0, Vector2.ONE * fit)
		var card: StyleBoxFlat = StyleBoxFlat.new()
		card.bg_color = Color(0.012, 0.07, 0.09, 0.90 * hint_alpha)
		card.set_corner_radius_all(20)
		draw_style_box(card, Rect2(0.0, 0.0, wide, 42.0))
		var x: float = 20.0
		for pair: Array in hint:
			var key_w: float = _key_width(font, pair[0])
			var key: StyleBoxFlat = StyleBoxFlat.new()
			key.bg_color = Color(UITheme.ACCENT_AMBER, hint_alpha)
			key.set_corner_radius_all(13)
			draw_style_box(key, Rect2(x, 8.0, key_w, 26.0))
			draw_string(font, Vector2(x, 26.5), pair[0], HORIZONTAL_ALIGNMENT_CENTER, key_w, 14, Color(0.03, 0.09, 0.1, hint_alpha))
			x += key_w + 7.0
			draw_string(font, Vector2(x, 26.5), pair[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.93, 1.0, 0.98, hint_alpha))
			x += font.get_string_size(pair[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 19.0
		draw_set_transform(Vector2.ZERO)

	func _key_width(font: Font, text: String) -> float:
		return maxf(26.0, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 16.0)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 120
	add_child(_layer)
	_mark = PadMark.new()
	_mark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_mark)
	_layer.visible = false
	Input.joy_connection_changed.connect(_on_joy_connection)


func _on_joy_connection(id: int, connected: bool) -> void:
	if connected:
		device = id
		_wake()
	elif id == device:
		_sleep()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_axes.clear()
		_dpad = Vector2.ZERO
		_let_go()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event
		_axes[motion.axis] = motion.axis_value
		if absf(motion.axis_value) > 0.35:
			device = motion.device
			_wake()
		# Otherwise the engine would move its own focus as well.
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		var button: InputEventJoypadButton = event
		device = button.device
		_wake()
		_on_button(button.button_index, button.pressed)
		get_viewport().set_input_as_handled()
	elif active:
		var finger: InputEventScreenTouch = event as InputEventScreenTouch
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if (finger != null and finger.index != FINGER) or (mouse != null and mouse.device != InputEvent.DEVICE_ID_EMULATION):
			_sleep()


func _wake() -> void:
	if active:
		return
	active = true
	pointer = _screen() * 0.5
	_layer.visible = true
	_stage = -1
	TouchInput.pad_active = true
	TouchInput.refresh_mode()


func _sleep() -> void:
	if not active:
		return
	_let_go()
	active = false
	snapped = null
	_axes.clear()
	_dpad = Vector2.ZERO
	_layer.visible = false
	TouchInput.pad_active = false
	TouchInput.refresh_mode()


func _screen() -> Vector2:
	return get_viewport().get_visible_rect().size


func stick(x_axis: int, y_axis: int) -> Vector2:
	var raw: Vector2 = Vector2(float(_axes.get(x_axis, 0.0)), float(_axes.get(y_axis, 0.0)))
	var push: float = raw.length()
	if push < DEADZONE:
		return Vector2.ZERO
	return raw / push * minf(1.0, (push - DEADZONE) / (0.95 - DEADZONE))


func _playing() -> bool:
	return TouchInput.is_gameplay_capture_enabled()


## Stages seen from above, where A picks what is under the pointer.
func _picks() -> bool:
	return GameState.current_stage in [GameState.Stage.TRIBAL, GameState.Stage.CIV, GameState.Stage.SPACE]


func _process(delta: float) -> void:
	if not active:
		return
	if GameState.current_stage != _stage:
		_stage = GameState.current_stage
		_let_go()
		snapped = null
		pointer = _screen() * 0.5
		_hint_left = HINT_SECS
	var left: Vector2 = stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	var right: Vector2 = stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	var playing: bool = _playing()
	if snapped != null and (not is_instance_valid(snapped) or not snapped.is_visible_in_tree()):
		snapped = null
	# Holding A and pushing the stick drags what the d-pad stands on, for parts in the editor.
	var drags: bool = GameState.current_stage == GameState.Stage.EDITOR and _held == "touch"
	if snapped != null and left.length() > 0.3 and (_held.is_empty() or drags):
		snapped = null
		if playing:
			pointer = _screen() * 0.5
	if snapped != null:
		pointer = snapped.get_global_rect().get_center()

	var before: Vector2 = pointer
	if playing:
		TouchInput.move_vector = left
		if GameState.current_stage == GameState.Stage.SPACE:
			# The view follows the ship, so the right stick aims.
			if right != Vector2.ZERO:
				snapped = null
				pointer += right * POINTER_SPEED * delta
		elif right != Vector2.ZERO:
			TouchInput.orbit_drag.emit(right * LOOK_SPEED * delta)
	else:
		pointer += left * left.length() * POINTER_SPEED * delta
		if right != Vector2.ZERO:
			_look_or_scroll(right, delta)
	pointer = pointer.clamp(Vector2.ZERO, _screen() - Vector2.ONE)
	if _held == "touch" and pointer != before:
		_send_drag(pointer - before)

	var zoom: float = maxf(0.0, float(_axes.get(JOY_AXIS_TRIGGER_RIGHT, 0.0)) - 0.1) - maxf(0.0, float(_axes.get(JOY_AXIS_TRIGGER_LEFT, 0.0)) - 0.1)
	if absf(zoom) > 0.01:
		if playing:
			TouchInput.pinch_zoom.emit(zoom * ZOOM_SPEED * delta)
		else:
			_wheel(zoom * delta * 8.0)

	if _dpad != Vector2.ZERO:
		_repeat -= delta
		if _repeat <= 0.0:
			_repeat = 0.13
			step(_dpad)
	_hint_left = maxf(0.0, _hint_left - delta)
	_refresh_mark(playing)


func _refresh_mark(playing: bool) -> void:
	var before: Array = [_mark.frame, _mark.at, _mark.show_pointer, _mark.pressed, _mark.hint_alpha]
	_mark.frame = snapped.get_global_rect() if snapped != null else Rect2()
	_mark.at = pointer
	_mark.show_pointer = snapped == null and (not playing or _picks())
	_mark.pressed = not _held.is_empty()
	_mark.hint = _hints(playing)
	# The pause window needs the room itself.
	var fits: bool = playing or GameState.current_stage in [GameState.Stage.MAIN_MENU, GameState.Stage.EDITOR, GameState.Stage.RAID]
	_mark.hint_alpha = clampf(_hint_left * 1.5, 0.0, 1.0) if fits else 0.0
	if before != [_mark.frame, _mark.at, _mark.show_pointer, _mark.pressed, _mark.hint_alpha]:
		_mark.queue_redraw()


func _hints(playing: bool) -> Array:
	if not playing:
		var menu: Array = [["Stick", "Zeiger"], ["Kreuz", "Tasten"], ["A", "Drücken"]]
		if GameState.current_stage == GameState.Stage.EDITOR:
			menu.append_array([["R-Stick", "Drehen"], ["LT RT", "Zoom"], ["LB", "Rückgängig"], ["RB", "Wiederholen"]])
		else:
			menu.append(["B", "Zurück"])
		return menu
	match GameState.current_stage:
		GameState.Stage.CELL:
			return [["Stick", "Schwimmen"], ["A", "Schub"], ["LT RT", "Zoom"], ["Kreuz", "Tasten"], ["Start", "Pause"]]
		GameState.Stage.CREATURE:
			return [["A", "Springen"], ["B", "Fressen"], ["X Y LB RB", "Aktionen"], ["R3", "Kampf/Sozial"], ["Kreuz", "Tasten"], ["Start", "Pause"]]
		GameState.Stage.SPACE:
			return [["Stick", "Fliegen"], ["R-Stick", "Zielen"], ["A", "Auswählen"], ["LT RT", "Zoom"], ["Kreuz", "Tasten"], ["Start", "Pause"]]
	return [["Stick", "Bewegen"], ["R-Stick", "Drehen"], ["A", "Auswählen"], ["LT RT", "Zoom"], ["Kreuz", "Tasten"], ["Start", "Pause"]]


func _on_button(index: int, down: bool) -> void:
	if STEPS.has(index):
		_dpad = STEPS[index] if down else Vector2.ZERO
		if down:
			_repeat = 0.38
			step(_dpad)
		return
	if index == JOY_BUTTON_A:
		if down:
			_press()
		else:
			_let_go()
		return
	if not down:
		return
	if index == JOY_BUTTON_START or (index == JOY_BUTTON_B and not _playing()):
		_let_go()
		snapped = null
		_key(KEY_ESCAPE, true)
		_key(KEY_ESCAPE, false)
	elif index == JOY_BUTTON_B and snapped != null:
		snapped = null
		pointer = _screen() * 0.5
	elif GameState.current_stage == GameState.Stage.EDITOR and index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_key(KEY_Z if index == JOY_BUTTON_LEFT_SHOULDER else KEY_Y, true, true)
	elif NAMES.has(index) and _playing():
		pad_button.emit(NAMES[index])


func _press() -> void:
	_let_go()
	if snapped == null and _playing() and top_control(pointer) == null and _picks():
		TouchInput.world_tap.emit(pointer)
	elif snapped == null and _playing() and GameState.current_stage == GameState.Stage.CELL:
		TouchInput.double_tap.emit()
	elif snapped == null and _playing() and GameState.current_stage == GameState.Stage.CREATURE:
		_held = "jump"
		_key(KEY_SPACE, true)
	else:
		_held = "touch"
		_send_touch(true)


func _let_go() -> void:
	var was: String = _held
	_held = ""
	if was == "jump":
		_key(KEY_SPACE, false)
	elif was == "touch":
		_send_touch(false)


func _key(code: Key, down: bool, ctrl: bool = false) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = code
	key.pressed = down
	key.ctrl_pressed = ctrl
	Input.parse_input_event(key)


func _send_touch(down: bool) -> void:
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = FINGER
	touch.position = get_tree().root.get_final_transform() * pointer
	touch.pressed = down
	Input.parse_input_event(touch)


func _send_drag(by: Vector2) -> void:
	var to_window: Transform2D = get_tree().root.get_final_transform()
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = FINGER
	drag.position = to_window * pointer
	drag.relative = to_window.basis_xform(by)
	Input.parse_input_event(drag)


func _look_or_scroll(push: Vector2, delta: float) -> void:
	var under: Node = snapped if snapped != null else top_control(pointer)
	while under != null and not under is ScrollContainer:
		under = under.get_parent()
	if under != null:
		var box: ScrollContainer = under
		box.scroll_vertical += roundi(push.y * 900.0 * delta)
		box.scroll_horizontal += roundi(push.x * 900.0 * delta)
	elif GameState.current_stage == GameState.Stage.EDITOR:
		TouchInput.orbit_drag.emit(push * LOOK_SPEED * delta)


func _wheel(amount: float) -> void:
	_scroll += amount
	while absf(_scroll) >= 1.0:
		var turn: InputEventMouseButton = InputEventMouseButton.new()
		turn.device = InputEvent.DEVICE_ID_EMULATION
		turn.button_index = MOUSE_BUTTON_WHEEL_UP if _scroll > 0.0 else MOUSE_BUTTON_WHEEL_DOWN
		turn.position = get_tree().root.get_final_transform() * pointer
		turn.pressed = true
		Input.parse_input_event(turn)
		_scroll -= signf(_scroll)


## Moves on to the next button in this direction. On a slider left and right change its value.
func step(dir: Vector2) -> void:
	var slider: Slider = snapped as Slider
	if slider != null and dir.y == 0.0 and slider is HSlider:
		slider.value += dir.x * maxf(slider.step, (slider.max_value - slider.min_value) * 0.05)
		return
	var from: Vector2 = snapped.get_global_rect().get_center() if snapped != null and is_instance_valid(snapped) else pointer
	var best: Control = null
	var best_cost: float = INF
	var nearest: Control = null
	var nearest_dist: float = INF
	var all: Array[Control] = _controls()
	for c: Control in all:
		if c == snapped or not _is_target(c) or not _reachable(c, all):
			continue
		var to: Vector2 = c.get_global_rect().get_center() - from
		if to.length() < nearest_dist:
			nearest_dist = to.length()
			nearest = c
		var along: float = to.dot(dir)
		if along < 4.0:
			continue
		var aside: float = absf(to.dot(dir.orthogonal()))
		# Far off to the side is not "in this direction" any more.
		if aside > along * 3.0 + 40.0:
			continue
		var cost: float = along + aside * 2.4
		if cost < best_cost:
			best_cost = cost
			best = c
	if best == null and (snapped == null or not is_instance_valid(snapped)):
		best = nearest
	if best == null:
		return
	_let_go()
	snapped = best
	var box: ScrollContainer = _scroll_of(best)
	if box != null:
		box.ensure_control_visible(best)
	pointer = best.get_global_rect().get_center()


func _is_target(c: Control) -> bool:
	if c is BaseButton:
		return not (c as BaseButton).disabled
	return c is Slider or c is LineEdit


## The topmost control at this place that would catch a finger.
func top_control(at: Vector2) -> Control:
	var all: Array[Control] = _controls()
	for i: int in range(all.size() - 1, -1, -1):
		if all[i].get_global_rect().has_point(at):
			return all[i]
	return null


## Everything visible that catches fingers, from back to front.
func _controls() -> Array[Control]:
	var found: Array = []
	_collect(get_tree().root, 0, found)
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array[Control] = []
	for entry: Array in found:
		out.append(entry[2])
	return out


func _collect(node: Node, layer: int, found: Array) -> void:
	for child: Node in node.get_children():
		if child == self or child is SubViewport:
			continue
		var deeper: int = layer
		if child is CanvasLayer:
			if not (child as CanvasLayer).visible:
				continue
			deeper = (child as CanvasLayer).layer
		elif child is CanvasItem and not (child as CanvasItem).visible:
			continue
		if child is Control and (child as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			found.append([deeper, found.size(), child])
		_collect(child, deeper, found)


func _scroll_of(c: Control) -> ScrollContainer:
	var up: Node = c.get_parent()
	while up != null and not up is ScrollContainer:
		up = up.get_parent()
	return up as ScrollContainer


## Not hidden behind an open window. Buttons further down a list count, the list scrolls to them.
func _reachable(c: Control, all: Array[Control]) -> bool:
	var at: Vector2 = c.get_global_rect().get_center()
	var box: ScrollContainer = _scroll_of(c)
	if box != null:
		var view: Rect2 = box.get_global_rect()
		at = at.clamp(view.position + Vector2.ONE, view.end - Vector2.ONE)
	elif not Rect2(Vector2.ZERO, _screen()).has_point(at):
		return false
	for i: int in range(all.size() - 1, -1, -1):
		var other: Control = all[i]
		if other == c:
			return true
		if other.get_global_rect().has_point(at) and not c.is_ancestor_of(other):
			# Neighbours in the same list may lie under the clamped place.
			if box == null or not box.is_ancestor_of(other):
				return false
	return true
