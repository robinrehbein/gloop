class_name LifeBeam
extends Node3D

## The glow thread between ship and ground, and whatever travels in it: animals and plants that come
## aboard, animals that are set down one by one, drops of Glimmersalz.

const TRIP_SECONDS: float = 1.5
const GAP_SECONDS: float = 0.24
## Angle between ship and animal up to which the thread can get hold of it.
const REACH: float = 0.16
## The thread itself only shows while it need not cut through the ground.
const FAR: float = 0.5
const PATIENCE: float = 4.0
const YOUNG_AFTER: float = 7.0
const LIFE: Color = Color(0.30, 1.0, 0.84)
const SALT: Color = Color(1.0, 0.62, 0.94)

## True while the ship is on its way to a herd in order to take animals aboard.
var wants_beast: bool = false
## Which sort the captain has pointed at, or -1 if any will do.
var wanted_sort: int = -1

var _cone: MeshInstance3D
var _mat: ShaderMaterial
var _power: float = 0.0
var _run: float = 0.0
var _riders: Array[Dictionary] = []
## Places in a herd that are empty for now: whoever was taken is replaced by offspring.
var _gone: Array[Dictionary] = []
var _hold: float = 0.0
var _watch: float = 0.0

static var _still: ShaderMaterial = null


func _init() -> void:
	name = "LifeBeam"
	_cone = MeshInstance3D.new()
	var tube: CylinderMesh = CylinderMesh.new()
	tube.top_radius = 0.10
	tube.bottom_radius = 0.40
	tube.height = 1.0
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 24
	tube.rings = 1
	_cone.mesh = tube
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://src/shaders/life_beam.gdshader")
	_cone.material_override = _mat
	_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cone.visible = false
	add_child(_cone)


func is_busy() -> bool:
	return not _riders.is_empty() or _hold > 0.0


## Whether there is something to see down there. Stays true for a moment, so the eye can follow.
func is_worth_a_look() -> bool:
	return _watch > 0.0 or wants_beast


## Nothing is left in the air when the ship leaves the planet. Whoever was on the way down has landed.
func clear() -> void:
	for one: Dictionary in _riders:
		_land(one)
		(one["node"] as Node3D).queue_free()
	_riders.clear()
	for one: Dictionary in _gone:
		_place(one, one["stand"])
	_gone.clear()
	_hold = 0.0
	_power = 0.0
	_watch = 0.0
	_cone.visible = false
	if _cone.has_meta("foot"):
		_cone.remove_meta("foot")
	wants_beast = false
	wanted_sort = -1


## World points that should stay visible while the beam shines or approaches a herd.
func focus_points(work: PlanetWork, ship: Vector3, up: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if is_busy() or _power > 0.05 or _watch > 0.0:
		var foot: Vector3 = _cone.get_meta("foot", up * PlanetFlight.GROUND) as Vector3
		out.append(foot)
		out.append(foot.lerp(ship - up * 0.12, 0.45))
	if wants_beast and work != null:
		var beast: Dictionary = work.nearest_beast(up, is_taken, wanted_sort)
		if not beast.is_empty():
			out.append((beast["at"] as Transform3D).origin)
	return out


## An animal of a herd comes up. `beast` is what PlanetWork.nearest_beast() found.
func take_beast(beast: Dictionary, wait: float, work: PlanetWork) -> void:
	var pack: MultiMeshInstance3D = beast["pack"]
	var at: Transform3D = beast["at"]
	var stand: Transform3D = pack.get_meta("stands")[beast["index"]]
	var spot: Dictionary = {"pack": pack, "index": beast["index"], "stand": stand, "age": -wait, "work": work}
	_gone.append(spot)
	var node: Node3D = _toy(pack.multimesh.mesh, pack.get_meta("tints")[beast["index"]], true)
	_ride(node, at, wait, false, spot)


## A small thing without a herd comes up: a plant or a drop.
func take_thing(at: Transform3D, mesh: Mesh, col: Color, wait: float, soft: bool) -> void:
	_ride(_toy(mesh, col, soft), at, wait, false, {})


## All animals of a new herd float down, one after the other.
func set_down(pack: MultiMeshInstance3D, work: PlanetWork) -> void:
	for i: int in range(pack.multimesh.instance_count):
		var spot: Dictionary = {"pack": pack, "index": i, "stand": pack.get_meta("stands")[i], "work": work}
		var node: Node3D = _toy(pack.multimesh.mesh, pack.get_meta("tints")[i], true)
		_ride(node, work.beast_at(pack, i), float(i) * GAP_SECONDS, true, spot)
		_place(spot, _nothing(spot["stand"]))


func _toy(mesh: Mesh, col: Color, soft: bool) -> Node3D:
	var node: MultiMeshInstance3D = PlanetLand.crowd("Rider", mesh, [Transform3D.IDENTITY] as Array[Transform3D], [Color(col, 1.0)] as Array[Color])
	if soft:
		if _still == null:
			_still = ShaderMaterial.new()
			_still.shader = load("res://src/shaders/tiny_beast.gdshader")
			_still.set_shader_parameter("roam", 0.0)
			_still.set_shader_parameter("shine", 0.45)
		node.material_override = _still
	add_child(node)
	return node


func _ride(node: Node3D, at: Transform3D, wait: float, down: bool, spot: Dictionary) -> void:
	node.visible = false
	if spot.has("work"):
		_watch = 1.2
	_riders.append({"node": node, "at": at, "age": -wait, "down": down, "spot": spot, "late": 0.0, "turn": randf_range(4.0, 7.0) * (1.0 if randf() < 0.5 else -1.0)})


## The thread shines for a moment even if nothing travels in it.
func shine(seconds: float, col: Color = LIFE) -> void:
	_hold = maxf(_hold, seconds)
	_mat.set_shader_parameter("tint", col)


func tick(delta: float, ship: Vector3, up: Vector3) -> void:
	_hold = maxf(0.0, _hold - delta)
	_watch = maxf(0.0, _watch - delta) if _riders.is_empty() else _watch
	var foot: Vector3 = Vector3.ZERO
	var feet: float = 0.0
	var way: float = 1.0
	var belly: Vector3 = ship - up * 0.12
	for one: Dictionary in _riders.duplicate():
		var at: Transform3D = one["at"]
		var spot: Dictionary = one["spot"]
		# The herd walks on until the thread has got hold of the animal.
		if spot.has("work") and is_instance_valid(spot["pack"]) and (one["down"] or float(one["age"]) <= 0.0):
			at = (spot["work"] as PlanetWork).beast_at(spot["pack"], spot["index"])
			one["at"] = at
		var near: bool = at.origin.normalized().angle_to(up) < FAR
		# The ship may still be on its way to the place, but not for ever.
		if one["down"] and float(one["age"]) <= 0.0 and not near:
			one["late"] = float(one["late"]) + delta
			if float(one["late"]) < PATIENCE:
				continue
			one["age"] = TRIP_SECONDS
		one["age"] = float(one["age"]) + delta
		var part: float = float(one["age"]) / TRIP_SECONDS
		var node: Node3D = one["node"]
		if part >= 1.0:
			_riders.erase(one)
			node.queue_free()
			_land(one)
			continue
		if part < 0.0:
			continue
		if near:
			foot += at.origin
			feet += 1.0
		way = -1.0 if one["down"] else 1.0
		var up_part: float = 1.0 - part if one["down"] else part
		if not one["down"] and part < 0.02:
			_leave(spot)
		node.visible = true
		node.transform = path(at, belly, up, up_part, float(one["turn"]))
	if feet > 0.0:
		_aim(belly, foot / feet, delta)
	elif is_busy():
		_aim(belly, up * PlanetFlight.GROUND, delta)
	var lit: bool = feet > 0.0 or _hold > 0.0
	_power = move_toward(_power, 1.0 if lit else 0.0, delta * 5.0)
	_run = fposmod(_run + delta * 2.4 * way, 1.0)
	_cone.visible = _power > 0.01
	_mat.set_shader_parameter("power", _power)
	_mat.set_shader_parameter("run", _run)
	_grow_back(delta)


## Where a rider is: 0 on the ground, 1 aboard. It lifts off slowly, tumbles and shrinks into the hatch.
static func path(at: Transform3D, belly: Vector3, up: Vector3, part: float, turn: float) -> Transform3D:
	var high: float = part * part * (3.0 - 2.0 * part)
	var size: float = at.basis.get_scale().x * (1.0 + 0.55 * sin(minf(part * 1.4, 1.0) * PI)) * (1.0 - 0.85 * smoothstep(0.72, 1.0, part))
	var own: Basis = at.basis.orthonormalized()
	var tumble: Basis = Basis(up, turn * high) * Basis(own.x, sin(part * 9.0) * 0.5 * smoothstep(0.0, 0.25, part)) * own
	return Transform3D(tumble.scaled_local(Vector3.ONE * size), at.origin.lerp(belly, high))


func _aim(belly: Vector3, foot: Vector3, delta: float) -> void:
	var from: Vector3 = _cone.get_meta("foot", foot) if _power > 0.05 else foot
	foot = from.lerp(foot, 1.0 - exp(-delta * 8.0))
	_cone.set_meta("foot", foot)
	var line: Vector3 = belly - foot
	var y: Vector3 = line.normalized()
	var x: Vector3 = y.cross(Vector3.RIGHT if absf(y.x) < 0.8 else Vector3.BACK).normalized()
	_cone.transform = Transform3D(Basis(x, y, x.cross(y)).scaled_local(Vector3(1.0, line.length(), 1.0)), foot + line * 0.5)


static func _nothing(stand: Transform3D) -> Transform3D:
	return Transform3D(stand.basis.scaled_local(Vector3.ONE * 0.001), stand.origin)


func _place(spot: Dictionary, stand: Transform3D) -> void:
	if not spot.is_empty() and is_instance_valid(spot["pack"]):
		(spot["pack"] as MultiMeshInstance3D).multimesh.set_instance_transform(spot["index"], stand)


func _leave(spot: Dictionary) -> void:
	if not spot.is_empty():
		_place(spot, _nothing(spot["stand"]))


func _land(one: Dictionary) -> void:
	if one["down"]:
		_place(one["spot"], one["spot"]["stand"])


func _grow_back(delta: float) -> void:
	for spot: Dictionary in _gone.duplicate():
		spot["age"] = float(spot["age"]) + delta
		var part: float = float(spot["age"]) - YOUNG_AFTER
		if not is_instance_valid(spot["pack"]) or part >= 1.0:
			_place(spot, spot["stand"])
			_gone.erase(spot)
		elif part > 0.0:
			var stand: Transform3D = spot["stand"]
			_place(spot, Transform3D(stand.basis.scaled_local(Vector3.ONE * smoothstep(0.0, 1.0, part)), stand.origin))


## Whether this place in a herd is empty at the moment or about to be.
func is_taken(pack: MultiMeshInstance3D, index: int) -> bool:
	return _gone.any(func(spot: Dictionary) -> bool: return spot["pack"] == pack and spot["index"] == index)
