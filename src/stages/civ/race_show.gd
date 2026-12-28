class_name RaceShow
extends Node3D
## What one sees of a race for a find: a lane of arrows for either side that goes out behind the unit, units
## big enough to tell apart from orbit, and a ride along with the own one.

const CivGlobeNav: Script = preload("res://src/stages/civ/civ_globe_nav.gd")
const GAP: float = 0.62
const BIG: float = 1.7
const AFTERGLOW: float = 0.7
const TONES: Dictionary = {"rival": Color(1.0, 0.30, 0.24), "player": Color(0.30, 0.95, 0.86)}

## faction -> {unit, mesh: MultiMesh, at: PackedFloat32Array of path places, seen}
var lanes: Dictionary = {}
var filming: bool = false
## How far the camera has left its orbit.
var near: float = 0.0

var _stage: Node3D
var _time: float = 0.0
var _rest: float = 0.0
var _filmed: Dictionary = {}
var _spot: Array[Vector3] = [Vector3.UP, Vector3.UP, Vector3.FORWARD] # Place, up and way of the unit filmed.


func _init(stage: Node3D) -> void:
	name = "RaceShow"
	_stage = stage


## After the units have moved.
func run(rival: Dictionary, own: Dictionary, delta: float) -> void:
	_time += delta
	_lane("rival", rival, delta)
	_lane("player", own, delta)
	if not own.is_empty() and not rival.is_empty() and not own.has("filmed"):
		own["filmed"] = true
		_filmed = own
		filming = true
		_rest = AFTERGLOW
		_stage._orders.close()
	_film(delta)


## Where the clock hangs during the ride: above the own unit.
func clock_spot() -> Vector3:
	return _spot[0] + _spot[1] * 0.95


func look_away() -> void:
	filming = false


func _lane(side: String, unit: Dictionary, delta: float) -> void:
	var lane: Dictionary = lanes.get(side, {})
	if not lane.is_empty() and not is_same(lane["unit"], unit):
		(lane["node"] as Node3D).queue_free()
		_grow(lane["unit"], 1.0)
		lanes.erase(side)
		lane = {}
	if unit.is_empty():
		return
	if lane.is_empty():
		lane = _draw_lane(side, unit)
		lanes[side] = lane
	lane["seen"] = minf(1.0, float(lane["seen"]) + delta * 1.4)
	# From orbit both have to be big, next to the camera they would hide the lane.
	_grow(unit, lerpf(1.0, lerpf(BIG, 0.95, near), smoothstep(0.0, 1.0, float(lane["seen"]))))
	var tone: Color = TONES[side]
	var at: PackedFloat32Array = lane["at"]
	for i: int in range(at.size()):
		var ahead: float = at[i] - float(unit["t"])
		var wave: float = pow(0.5 + 0.5 * sin(float(i) * 0.7 - _time * 7.0), 3.0)
		# The lane rolls out from the start and goes out behind the unit.
		var glow: float = (0.42 + 0.58 * wave) if ahead > 0.0 else maxf(0.12, 0.42 + ahead * 6.0)
		glow *= clampf(float(lane["seen"]) * 3.0 - at[i] * 2.0, 0.0, 1.0)
		(lane["mesh"] as MultiMesh).set_instance_color(i, Color(tone.lightened(0.45 * wave), glow))


static func _grow(unit: Dictionary, size: float) -> void:
	# The unit may be gone already.
	var node: Variant = unit.get("node")
	if not is_instance_valid(node):
		return
	var body: Node3D = (node as Node3D).get_node_or_null("UnitBody") as Node3D
	if body == null:
		return
	if not body.has_meta("size"):
		body.set_meta("size", body.scale.x)
	body.scale = Vector3.ONE * float(body.get_meta("size")) * size
	var badge: Node3D = body.get_node_or_null("Badge") as Node3D
	if badge != null:
		badge.visible = size <= 1.0 and is_equal_approx(size, 1.0) # The lane tells who it is.


func _draw_lane(side: String, unit: Dictionary) -> Dictionary:
	var path: Array[Vector3] = unit["path"]
	var spots: Array[Transform3D] = []
	var at: PackedFloat32Array = []
	var last: Vector3 = Vector3.INF
	for k: int in range(1, 400):
		var t: float = k / 400.0
		var st: Dictionary = CivGlobeNav.sample_path_state(path, t, unit["domain"])
		var up: Vector3 = st["normal"]
		var pos: Vector3 = st["pos"]
		# Whatever swims or drives has its lane right on the ground.
		pos = pos - up * 0.35 if unit["domain"] == "air" else up * (CivGlobeNav.surface_radius_at(up) + 0.14)
		if last.is_finite() and last.distance_to(pos) < GAP:
			continue
		last = pos
		var right: Vector3 = up.cross(st["forward"]).normalized()
		spots.append(Transform3D(Basis(right, up, right.cross(up)), pos))
		at.append(t)
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = _arrow()
	many.instance_count = spots.size()
	for i: int in range(spots.size()):
		many.set_instance_transform(i, spots[i])
		many.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = "Lane_" + side
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return {"unit": unit, "node": node, "mesh": many, "at": at, "seen": 0.0}


## A flat arrow head along +Z, one unit of the ground wide.
static func _arrow() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.0, 1.0]:
		var tip: Vector3 = Vector3(0.0, 0.0, 0.20)
		var notch: Vector3 = Vector3(0.0, 0.0, 0.06)
		var wing: Vector3 = Vector3(0.21 * s, 0.0, -0.06)
		var heel: Vector3 = Vector3(0.21 * s, 0.0, -0.20)
		for p: Vector3 in [tip, wing, heel, tip, heel, notch]:
			tool.set_normal(Vector3.UP)
			tool.add_vertex(p)
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(paint)
	return tool.commit()


## Behind and above the own unit, with the way ahead in view; back to orbit once it has arrived.
func _film(delta: float) -> void:
	if filming:
		if is_instance_valid(_filmed.get("node")) and float(_filmed["t"]) < 1.0:
			var st: Dictionary = CivGlobeNav.sample_path_state(_filmed["path"], _filmed["t"], _filmed["domain"])
			var ease_in: float = 1.0 if near <= 0.0 else 1.0 - exp(-5.0 * delta)
			_spot[0] = _spot[0].lerp(st["pos"], 1.0 if near <= 0.0 else 1.0 - exp(-14.0 * delta))
			_spot[1] = _spot[1].slerp(st["normal"], ease_in).normalized()
			_spot[2] = _spot[2].lerp(st["forward"], ease_in).normalized()
		else:
			_rest -= delta
			filming = _rest > 0.0
		if _stage._is_modal_open():
			filming = false
	if near <= 0.0 and not filming:
		return
	near = move_toward(near, 1.0 if filming else 0.0, delta * 1.5)
	if filming and float(_filmed.get("t", 1.0)) < 1.0:
		AudioSynth.travel(str(_filmed["domain"]), near)
	_stage._update_camera()
	if near <= 0.0:
		return
	var cam: Camera3D = _stage._cam
	var tall: float = 1.35 if LayoutManager.is_portrait else 1.0
	var up: Vector3 = _spot[1]
	var way: Vector3 = _spot[2]
	var eye: Vector3 = _spot[0] + (up * 2.9 - way * 4.9) * tall
	var close_up: Transform3D = Transform3D(Basis.IDENTITY, eye).looking_at(_spot[0] + way * 1.9, up)
	var part: float = smoothstep(0.0, 1.0, near)
	cam.global_transform = cam.global_transform.interpolate_with(_stage._globe_root.global_transform * close_up, part)
