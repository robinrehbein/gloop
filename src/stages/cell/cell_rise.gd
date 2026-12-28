class_name CellRise
extends Node3D
## Growing into the next water layer: the cell holds its breath, swells in three pushes and shoots up. What
## was small sinks back into the dark, and shadows from the deep come up as the new giants. Looks only.

const HOLD: float = 0.42
const GROW: float = 0.85
const SINK: float = 2.3
const CLIMB: float = 2.4
const DEEP: float = 13.0
## Nobody gets hurt while the camera is still moving.
const SAFE: float = 4.0
const STREAKS: int = 44

var _clock: float = -1.0
var _from: float = 1.0
var _leaving: Array[Dictionary] = []
var _coming: Array[Dictionary] = []
var _streaks: Array[MeshInstance3D] = []
var _mote: StandardMaterial3D
var _drop: SphereMesh


func _ready() -> void:
	name = "CellRise"
	_drop = SphereMesh.new()
	_drop.radius = 1.0
	_drop.height = 2.0
	_drop.radial_segments = 8
	_drop.rings = 5
	_mote = PartMeshFactory.make_solid_material(Color(0.86, 1.0, 1.0, 0.55), 0.12, 0.0, Color(0.45, 0.85, 0.88))


## `share` is the size before, measured against the size from now on.
func start(at: Vector3, share: float, reach: float) -> void:
	_clock = 0.0
	_from = clampf(share, 0.1, 1.0)
	for old: MeshInstance3D in _streaks:
		old.queue_free()
	_streaks.clear()
	for i: int in range(STREAKS):
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = _drop
		node.material_override = _mote
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var out: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * i / STREAKS + randf_range(-0.08, 0.08))
		node.position = at + out * randf_range(2.6, 8.5) * reach
		node.set_meta(&"wait", randf_range(0.0, 0.5))
		node.set_meta(&"fat", randf_range(0.07, 0.17) * reach)
		node.visible = false
		add_child(node)
		_streaks.append(node)


func is_running() -> bool:
	return _clock >= 0.0


func is_holding() -> bool:
	return is_running() and _clock < HOLD


## Factor on the size of the player, 1 when nothing goes on.
func swell() -> float:
	if not is_running():
		return 1.0
	if _clock < HOLD:
		return _from * (1.0 - 0.10 * sin(_clock / HOLD * PI * 0.5))
	var t: float = clampf((_clock - HOLD) / GROW, 0.0, 1.0) * 3.0
	var step: float = minf(2.0, floorf(t))
	var push: float = t - step
	# Every push shoots a little past its goal.
	var part: float = (step + smoothstep(0.0, 0.55, push) + 0.22 * sin(clampf(push, 0.0, 1.0) * PI)) / 3.0
	return lerpf(_from * 0.90, 1.0, part)


## Factor on the view, below 1 is close.
func closeness() -> float:
	if not is_running():
		return 1.0
	if _clock < HOLD:
		return 0.74
	return lerpf(1.10, 1.0, smoothstep(HOLD + 0.7, HOLD + 1.9, _clock))


## A cell that is too small for the new layer sinks away. It is freed at the bottom.
func leave(node: Node3D, home: Vector3) -> void:
	node.reparent(self)
	var out: Vector3 = node.position - home
	out.y = 0.0
	_leaving.append({"node": node, "t": randf_range(-0.25, 0.0) - HOLD * 0.6, "size": node.scale, "out": out.normalized() if out.length() > 0.01 else Vector3.RIGHT})


## A giant of the new layer comes up at `to`.
func arrive(node: Node3D, to: Vector3, wait: float) -> void:
	node.position = to + Vector3.DOWN * DEEP
	node.visible = false
	_coming.append({"node": node, "t": -wait, "size": node.scale.x, "to": to})


func is_any_coming() -> bool:
	return not _coming.is_empty()


func tick(delta: float) -> void:
	if is_running():
		_clock += delta
		if _clock > HOLD + 2.0:
			_clock = -1.0
	_move_streaks()
	var left: Array[Dictionary] = []
	for one: Dictionary in _leaving:
		var node: Node3D = one["node"]
		one["t"] = float(one["t"]) + delta
		var t: float = clampf(float(one["t"]) / SINK, 0.0, 1.0)
		if t >= 1.0:
			node.queue_free()
			continue
		var out: Vector3 = one["out"]
		node.position += (out * 1.5 * (1.0 - t) + Vector3.DOWN * DEEP * 1.25 * t) * delta
		node.rotation.y = lerp_angle(node.rotation.y, atan2(out.x, out.z), 1.0 - exp(-3.0 * delta))
		node.rotation.x = 0.55 * smoothstep(0.0, 0.5, t)
		node.scale = (one["size"] as Vector3) * (1.0 - 0.6 * smoothstep(0.35, 1.0, t))
		left.append(one)
	_leaving = left
	var under: Array[Dictionary] = []
	for one: Dictionary in _coming:
		if not is_instance_valid(one["node"]):
			continue
		var node: Node3D = one["node"]
		one["t"] = float(one["t"]) + delta
		var t: float = clampf(float(one["t"]) / CLIMB, 0.0, 1.0)
		# On the spot, or it would have swum out of the picture before anyone sees it.
		node.position = (one["to"] as Vector3) + Vector3.DOWN * DEEP * (1.0 - smoothstep(0.0, 1.0, t))
		node.rotation.x = -0.45 * sin(t * PI)
		# A speck in the dark first, then a shadow, then a mouth.
		node.visible = t > 0.0
		node.scale = Vector3.ONE * float(one["size"]) * lerpf(0.12, 1.0, smoothstep(0.0, 0.85, t))
		if t < 1.0:
			under.append(one)
	_coming = under


## Water rushing past, from the camera down into the deep.
func _move_streaks() -> void:
	if _streaks.is_empty():
		return
	var over: bool = true
	for node: MeshInstance3D in _streaks:
		var t: float = (_clock - HOLD * 0.8 - float(node.get_meta(&"wait"))) / 0.75
		node.visible = is_running() and t > 0.0 and t < 1.0
		over = over and (t >= 1.0 or not is_running())
		if node.visible:
			var fat: float = float(node.get_meta(&"fat")) * sin(t * PI)
			node.position.y = lerpf(6.0, -DEEP, t)
			node.scale = Vector3(fat, fat * 14.0, fat)
	if over:
		for node: MeshInstance3D in _streaks:
			node.queue_free()
		_streaks.clear()
