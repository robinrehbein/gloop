class_name CellFeast
extends Node3D
## Eating one can see: food is sucked in and goes down in bites, prey comes apart in lumps that follow, and
## whoever is swallowed vanishes in the jaws and hatches again. Looks only, the stage does the counting.

const PULL: float = 2.3
const FLIGHT: float = 0.34
const GULP: float = 0.55
const DARK: float = 0.30
const SHELL: float = 1.0
const HELD: float = GULP + DARK * 2.0 + SHELL
const MOST: int = 40

var _morsels: Array[Dictionary] = []
var _tones: Dictionary = {}
var _ball: SphereMesh
var _white: StandardMaterial3D
var _black: StandardMaterial3D
var _veil: ColorRect
var _egg: MeshInstance3D
## The one that is being swallowed.
var _guest: Node3D
var _eater: Node3D
var _jaws: Vector3 = Vector3.ZERO
var _home: Vector3 = Vector3.ZERO
var _from: Vector3 = Vector3.ZERO
var _size: float = 1.0
var _clock: float = -1.0
var _on_dark: Callable
var _on_hatch: Callable


func _ready() -> void:
	name = "CellFeast"
	_ball = SphereMesh.new()
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 12
	_ball.rings = 7
	_white = PartMeshFactory.make_solid_material(Color(0.96, 0.97, 0.94), 0.25, 0.0, Color(0.5, 0.5, 0.5))
	_black = PartMeshFactory.make_solid_material(Color(0.03, 0.03, 0.05), 0.2, 0.0, Color.BLACK)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 0
	_veil = ColorRect.new()
	_veil.color = Color(0.005, 0.05, 0.07)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.visible = false
	layer.add_child(_veil)
	add_child(layer)
	_egg = MeshInstance3D.new()
	var shell: SphereMesh = SphereMesh.new()
	shell.radius = 1.0
	shell.height = 2.0
	shell.radial_segments = 40
	shell.rings = 18
	_egg.mesh = shell
	_egg.material_override = PartMeshFactory.make_solid_material(Color(0.80, 0.97, 0.98, 0.40), 0.12, 0.0, Color(0.25, 0.62, 0.66))
	_egg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_egg.visible = false
	add_child(_egg)


static func mouth_of(eater: Node3D) -> Vector3:
	var anim: ProceduralAnimator = eater.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	var at: Vector3 = anim.mouth_point() if anim != null else Vector3.INF
	return at if at.is_finite() else eater.position + eater.basis * Vector3(0.0, 0.1, 0.9)


## Food in front of the jaws drifts in. Returns the step to take.
static func pull(food: Vector3, eater: Node3D, reach: float, delta: float) -> Vector3:
	var way: Vector3 = mouth_of(eater) - food
	way.y = 0.0
	var near: float = 1.0 - way.length() / (PULL * reach)
	return way.normalized() * minf(way.length(), near * 7.5 * reach * delta) if near > 0.0 else Vector3.ZERO


## Down the throat in three bites.
func bite(food: MeshInstance3D, eater: Node3D) -> void:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = food.mesh
	node.material_override = food.material_override
	_add(node, food.position, food.scale.x, Vector3.ZERO, eater, 0.0)


## The body comes apart: lumps in its colour and two startled eyes drift off, then the jaws get them.
func tear(prey: Node3D, tone: Color, eater: Node3D) -> void:
	if not _tones.has(tone):
		if _tones.size() > 24:
			_tones.clear()
		_tones[tone] = PartMeshFactory.make_solid_material(tone, 0.30, 0.0, tone.darkened(0.55))
	var big: float = prey.scale.x
	var turn: float = randf() * TAU
	for i: int in range(7):
		var node: MeshInstance3D = MeshInstance3D.new()
		var eye: bool = i > 4
		node.mesh = _ball
		node.material_override = _white if eye else _tones[tone]
		if eye:
			var pupil: MeshInstance3D = MeshInstance3D.new()
			pupil.mesh = _ball
			pupil.material_override = _black
			pupil.position = Vector3(0.0, 0.62, 0.22)
			pupil.scale = Vector3.ONE * 0.52
			node.add_child(pupil)
		var out: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, turn + TAU * i / 7.0 + randf_range(-0.3, 0.3))
		var size: float = big * (0.19 if eye else randf_range(0.27, 0.43))
		_add(node, prey.position + out * big * 0.35 + Vector3.UP * (0.3 if eye else 0.0) * big, size, out * big * randf_range(3.4, 5.0), eater, 0.34 + 0.085 * i)


func _add(node: MeshInstance3D, at: Vector3, size: float, push: Vector3, eater: Node3D, wait: float) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = at
	node.scale = Vector3.ONE * size
	node.rotation.y = randf() * TAU
	add_child(node)
	_morsels.append({"node": node, "size": size, "push": push, "eater": eater, "wait": wait, "t": 0.0, "from": at, "form": Vector3.ONE if push == Vector3.ZERO else Vector3(1.0, 0.82, randf_range(1.0, 1.45))})
	node.scale = size * (_morsels[-1]["form"] as Vector3)
	if _morsels.size() > MOST:
		(_morsels.pop_front()["node"] as Node3D).queue_free()


## How close the camera comes, 1 is the usual height.
func closeness() -> float:
	return 0.56 if is_held() and _clock < HELD - 0.25 else 1.0


func is_held() -> bool:
	return _clock >= 0.0


## `on_dark` runs while nothing can be seen, `on_hatch` once the shell breaks.
func swallow(guest: Node3D, size: float, eater: Node3D, on_dark: Callable, on_hatch: Callable) -> void:
	_guest = guest
	_eater = eater
	_size = size
	_home = guest.position
	_from = guest.position
	_jaws = mouth_of(eater) if eater != null else guest.position
	_clock = 0.0
	_on_dark = on_dark
	_on_hatch = on_hatch
	_snap(eater, "bite", 0.55)


static func _snap(eater: Node3D, what: String, secs: float) -> void:
	if eater == null or not is_instance_valid(eater):
		return
	var anim: ProceduralAnimator = eater.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.trigger_emote(what, secs)


func tick(delta: float) -> void:
	_move_morsels(delta)
	if _clock >= 0.0:
		_move_guest(delta)


func _move_morsels(delta: float) -> void:
	var left: Array[Dictionary] = []
	for m: Dictionary in _morsels:
		var node: MeshInstance3D = m["node"]
		var eater: Variant = m["eater"]
		m["wait"] = float(m["wait"]) - delta
		if float(m["wait"]) > 0.0:
			node.position += (m["push"] as Vector3) * delta
			m["push"] = (m["push"] as Vector3) * exp(-4.5 * delta)
			node.rotation += Vector3(1.6, 2.4, 0.9) * delta
			m["from"] = node.position
			left.append(m)
			continue
		m["t"] = float(m["t"]) + delta / FLIGHT
		var t: float = m["t"]
		if t >= 1.0 or not is_instance_valid(eater):
			node.queue_free()
			continue
		var there: Vector3 = mouth_of(eater as Node3D)
		node.position = (m["from"] as Vector3).lerp(there, t * t * (3.0 - 2.0 * t)) + Vector3.UP * 0.25 * sin(t * PI)
		# Bite by bite, not one smooth shrink.
		node.scale = (m["form"] as Vector3) * float(m["size"]) * (1.0 if t < 0.45 else (0.72 if t < 0.72 else 0.42))
		node.rotation.y += 7.0 * delta
		left.append(m)
	_morsels = left


func _move_guest(delta: float) -> void:
	var before: float = _clock
	_clock += delta
	if not is_instance_valid(_guest):
		_clock = -1.0
		return
	if _clock < GULP:
		if is_instance_valid(_eater):
			_jaws = mouth_of(_eater)
		var t: float = _clock / GULP
		# In front of the giant for the camera, or its back would hide it all.
		_guest.position = _from.lerp(_jaws, smoothstep(0.0, 0.75, t)) + Vector3.UP * 1.3 * _size * smoothstep(0.0, 0.25, t)
		_guest.scale = Vector3.ONE * _size * lerpf(1.0, 0.12, smoothstep(0.35, 1.0, t))
		_guest.rotation.z = sin(t * 34.0) * 0.35 * (1.0 - t)
		return
	_guest.rotation.z = 0.0
	var dark: float = _clock - GULP
	_veil.visible = dark < DARK * 2.0
	_veil.modulate.a = 1.0 - absf(dark / DARK - 1.0)
	if before - GULP < DARK and dark >= DARK:
		_guest.position = _home
		_guest.rotation.y = 0.0
		_egg.position = _home
		_egg.visible = true
		_on_dark.call()
	if dark < DARK:
		_guest.scale = Vector3.ONE * 0.01
		return
	# Curled up in the shell, which rocks harder and harder.
	var ripe: float = clampf((dark - DARK * 2.0) / SHELL, 0.0, 1.0)
	var rock: float = sin(_clock * 26.0) * 0.16 * ripe * ripe
	_guest.scale = Vector3.ONE * _size * (0.52 + 0.10 * ripe)
	_guest.rotation.z = rock * 1.6
	_egg.scale = Vector3(1.0 + rock * 0.3, 0.9, 1.22 - rock * 0.3) * _size * 0.98
	_egg.rotation = Vector3(0.0, rock * 1.2, 0.0)
	if ripe < 1.0:
		return
	_clock = -1.0
	_veil.visible = false
	_egg.visible = false
	_guest.rotation.z = 0.0
	_guest.scale = Vector3.ONE * _size
	for i: int in range(7):
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = _ball
		node.material_override = _egg.material_override
		var out: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 7.0)
		_add(node, _home + out * _size * 0.7, _size * 0.22, out * _size * 3.4, null, 0.7)
	_on_hatch.call()
