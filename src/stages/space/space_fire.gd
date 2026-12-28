class_name SpaceFire
extends Node3D

## Shots, hits and explosions in space. Every weapon has its own look, sparks and wreckage share two
## MultiMeshes, so a whole battle costs a handful of draw calls.

const FIRE: Shader = preload("res://src/shaders/space_fire.gdshader")
const MAX_GLOW: int = 220
const MAX_CHIPS: int = 56
const SHIELD_SECONDS: float = 0.5
const SHELL_SECONDS: float = 0.6

## Size of everything: closer to the camera at a planet, so smaller there.
var size: float = 1.0
var _glow: MultiMesh = null
var _chips: MultiMesh = null
var _bits: Array[Bit] = []
var _wreck: Array[Bit] = []
var _shells: Array[Dictionary] = []
var _shield: MeshInstance3D = null
var _shield_left: float = 0.0
var _mats: Dictionary = {}
var _ball: SphereMesh = null
## Shells grow large, so they need a rounder outline.
var _round: SphereMesh = null


## One spark, puff or piece of wreckage.
class Bit:
	var at: Vector3
	var vel: Vector3
	var age: float = 0.0
	var life: float
	var from: float
	var to: float
	var color: Color
	var end: Color
	var long: float = 0.0
	var turn: Vector3
	var drag: float = 2.0


func _init() -> void:
	name = "SpaceFire"
	_ball = SphereMesh.new()
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 14
	_ball.rings = 7
	_round = SphereMesh.new()
	_round.radius = 1.0
	_round.height = 2.0
	_round.radial_segments = 40
	_round.rings = 20
	_glow = _swarm(_ball, MAX_GLOW, _light(0.0))
	var chip: BoxMesh = BoxMesh.new()
	chip.size = Vector3(1.0, 0.35, 0.7)
	var metal: StandardMaterial3D = StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.vertex_color_is_srgb = true
	metal.metallic = 0.3
	metal.roughness = 0.55
	_chips = _swarm(chip, MAX_CHIPS, metal)


func _swarm(mesh: Mesh, most: int, mat: Material) -> MultiMesh:
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	many.instance_count = most
	many.visible_instance_count = 0
	many.custom_aabb = AABB(Vector3.ONE * -300.0, Vector3.ONE * 600.0)
	var show: MultiMeshInstance3D = MultiMeshInstance3D.new()
	show.multimesh = many
	show.material_override = mat
	show.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(show)
	return many


func _light(shell: float, heat: float = 1.2) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = FIRE
	mat.set_shader_parameter("shell", shell)
	mat.set_shader_parameter("heat", heat)
	return mat


# ------------------------------------------------------------------------------
# SHOTS
# ------------------------------------------------------------------------------
static func kind_of(homing: bool, aoe: float, speed: float) -> String:
	if aoe > 0.0:
		return "void"
	if homing:
		return "rocket"
	return "lance" if speed > 30.0 else "bolt"


## The shot points along its z axis.
func make_shot(kind: String, col: Color) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Shot_" + kind
	match kind:
		"bolt":
			root.add_child(_blob(col, Vector3(0.20, 0.20, 1.05)))
			root.add_child(_blob(col.lerp(Color.WHITE, 0.6), Vector3(0.10, 0.10, 0.80)))
		"lance":
			root.add_child(_blob(col, Vector3(0.40, 0.40, 2.6)))
			root.add_child(_blob(col.lerp(Color.WHITE, 0.7), Vector3(0.18, 0.18, 2.3)))
		"rocket":
			root.add_child(_hull(_tube(0.13, 0.13, 0.62), Color(0.90, 0.93, 0.95), 0.0))
			root.add_child(_hull(_tube(0.0, 0.13, 0.30), col.darkened(0.1), 0.46))
			for i: int in range(4):
				var fin: BoxMesh = BoxMesh.new()
				fin.size = Vector3(0.03, 0.24, 0.24)
				var blade: MeshInstance3D = _hull(fin, col.darkened(0.25), 0.0)
				blade.basis = Basis(Vector3.BACK, float(i) * PI * 0.5)
				blade.position = blade.basis.y * 0.19 + Vector3(0.0, 0.0, -0.26)
				root.add_child(blade)
			var flame: MeshInstance3D = _blob(Color(1.0, 0.68, 0.28), Vector3(0.17, 0.17, 0.42))
			flame.position.z = -0.56
			root.add_child(flame)
		"void":
			var dark: MeshInstance3D = MeshInstance3D.new()
			dark.mesh = _ball
			dark.scale = Vector3.ONE * 0.30
			var black: StandardMaterial3D = StandardMaterial3D.new()
			black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			black.albedo_color = Color(0.07, 0.0, 0.13)
			dark.material_override = black
			root.add_child(dark)
			root.add_child(_blob(col, Vector3.ONE * 0.52, 1.0))
			root.add_child(_blob(Color(col, 0.55), Vector3.ONE * 0.95))
			for i: int in range(2):
				var ring: MeshInstance3D = MeshInstance3D.new()
				var tor: TorusMesh = TorusMesh.new()
				tor.inner_radius = 0.58
				tor.outer_radius = 0.66
				tor.rings = 28
				tor.ring_segments = 6
				ring.mesh = tor
				ring.material_override = _flat(col.lerp(Color.WHITE, 0.35))
				ring.name = "Spin%d" % i
				ring.rotation = Vector3(0.6 + float(i) * 1.3, float(i), 0.0)
				root.add_child(ring)
	for part: Node in root.get_children():
		(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.scale = Vector3.ONE * size
	return root


func _blob(col: Color, how_big: Vector3, shell: float = 0.0) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _tinted(col)
	mi.scale = how_big
	var key: String = "light%d" % int(shell)
	if not _mats.has(key):
		_mats[key] = _light(shell, 1.25)
	mi.material_override = _mats[key]
	return mi


## The shader takes its color from the vertices, as in the swarm.
func _tinted(col: Color, ball: SphereMesh = _ball) -> Mesh:
	var key: String = "ball%d%s" % [ball.rings, col.to_html()]
	if not _mats.has(key):
		var parts: Array = ball.get_mesh_arrays()
		var paint: PackedColorArray = PackedColorArray()
		paint.resize((parts[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		paint.fill(col)
		parts[Mesh.ARRAY_COLOR] = paint
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
		_mats[key] = mesh
	return _mats[key]


static func _tube(top: float, bottom: float, tall: float) -> CylinderMesh:
	var tube: CylinderMesh = CylinderMesh.new()
	tube.top_radius = top
	tube.bottom_radius = bottom
	tube.height = tall
	tube.radial_segments = 12
	tube.rings = 1
	return tube


func _hull(mesh: Mesh, col: Color, z: float) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	if mesh is CylinderMesh:
		mi.rotation.x = PI * 0.5
	mi.position.z = z
	var key: String = "hull" + col.to_html()
	if not _mats.has(key):
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 0.4
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 0.25
		_mats[key] = mat
	mi.material_override = _mats[key]
	return mi


func _flat(col: Color) -> StandardMaterial3D:
	var key: String = "flat" + col.to_html()
	if not _mats.has(key):
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = col
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mats[key] = mat
	return _mats[key]


## One step of a shot. Around a planet it keeps its height and follows the curve of the ground.
static func step(at: Vector3, vel: Vector3, delta: float, around: bool) -> Array:
	var next: Vector3 = at + vel * delta
	if not around or at.length_squared() < 0.01:
		return [next, vel]
	var up: Vector3 = next.normalized()
	var flat: Vector3 = vel - up * vel.dot(up)
	if flat.length_squared() < 0.0001:
		flat = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP)
	return [up * at.length(), flat.normalized() * vel.length()]


## Turns the shot into its flight and leaves the trail behind it.
func fly(shot: Node3D, kind: String, vel: Vector3, up: Vector3, col: Color, time: float) -> void:
	var way: Vector3 = vel.normalized()
	if absf(way.dot(up)) > 0.98:
		up = way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.UP).normalized()
	shot.basis = Basis.looking_at(-way, up).scaled(Vector3.ONE * size)
	match kind:
		"rocket":
			var tail: Vector3 = shot.position - way * 0.7 * size
			_add(tail, -way * 1.5 + _some(0.5), 0.55, 0.17, 0.40, Color(1.0, 0.62, 0.25, 0.75), Color(0.30, 0.34, 0.42, 0.0))
		"void":
			for i: int in range(2):
				var ring: Node3D = shot.get_node_or_null("Spin%d" % i)
				if ring != null:
					ring.rotation = Vector3(time * (2.6 + float(i)) + float(i) * 1.3, time * (3.4 - 1.5 * float(i)), 0.0)
			_add(shot.position + _some(0.5), -way * 0.8 + _some(0.9), 0.5, 0.16, 0.03, Color(col, 0.9), Color(0.35, 0.10, 0.9, 0.0))
		"lance":
			_add(shot.position - way * 1.6 * size, _some(0.6), 0.26, 0.16, 0.02, Color(col, 0.8), Color(col, 0.0))


# ------------------------------------------------------------------------------
# WHAT SHOTS DO
# ------------------------------------------------------------------------------
static func _some(much: float) -> Vector3:
	return Vector3(randf_range(-much, much), randf_range(-much, much), randf_range(-much, much))


func _add(at: Vector3, vel: Vector3, life: float, from: float, to: float, color: Color, end: Color, long: float = 0.0, drag: float = 2.0) -> void:
	if _bits.size() >= MAX_GLOW:
		return
	var bit: Bit = Bit.new()
	bit.at = at
	bit.vel = vel * size
	bit.life = life
	bit.from = from * size
	bit.to = to * size
	bit.color = color
	bit.end = end
	bit.long = long
	bit.drag = drag
	_bits.append(bit)


func muzzle(at: Vector3, way: Vector3, col: Color) -> void:
	_add(at, way * 2.0, 0.13, 0.50, 0.18, Color(col, 0.9), Color(col, 0.0))
	for i: int in range(4):
		_add(at, way * randf_range(5.0, 9.0) + _some(2.2), 0.18, 0.07, 0.02, Color(col.lerp(Color.WHITE, 0.4), 1.0), Color(col, 0.0), 0.07)


func hit(at: Vector3, way: Vector3, col: Color) -> void:
	_add(at, Vector3.ZERO, 0.20, 0.35, 0.95, Color(col.lerp(Color.WHITE, 0.4), 1.0), Color(col, 0.0))
	for i: int in range(11):
		_add(at, -way * randf_range(1.0, 6.0) + _some(6.0), randf_range(0.22, 0.45), 0.075, 0.01, Color(1.0, 0.92, 0.70, 1.0), Color(col, 0.0), 0.06)


## A ship breaks up: a flash, a cloud of fire, sparks and tumbling pieces of its hull.
func blast(at: Vector3, col: Color, big: float = 1.0) -> void:
	_add(at, Vector3.ZERO, 0.13, 1.35 * big, 0.8 * big, Color(1.0, 0.78, 0.40, 0.85), Color(1.0, 0.50, 0.12, 0.0))
	for i: int in range(13):
		var out: Vector3 = _some(1.0).normalized()
		_add(at + out * 0.3 * big * size, out * randf_range(1.2, 3.6) * big, randf_range(0.45, 0.85), 0.42 * big, 0.95 * big,
			Color(1.0, randf_range(0.36, 0.70), 0.10, 0.66), Color(0.50, 0.08, 0.10, 0.0), 0.0, 2.6)
	for i: int in range(20):
		_add(at, _some(1.0).normalized() * randf_range(5.0, 12.0) * big, randf_range(0.35, 0.8), 0.085, 0.01, Color(1.0, 0.90, 0.62, 1.0), Color(1.0, 0.35, 0.15, 0.0), 0.07, 1.6)
	for i: int in range(9):
		if _wreck.size() >= MAX_CHIPS:
			break
		var bit: Bit = Bit.new()
		bit.at = at
		bit.vel = _some(1.0).normalized() * randf_range(1.6, 5.0) * big * size
		bit.life = randf_range(0.9, 1.6)
		bit.from = randf_range(0.16, 0.42) * big * size
		bit.to = 0.0
		bit.color = [col, col.darkened(0.45), Color(0.62, 0.66, 0.70)][i % 3]
		bit.turn = _some(9.0)
		bit.drag = 0.7
		_wreck.append(bit)
	ring(at, Color(1.0, 0.62, 0.26, 0.45), 0.4 * size, 3.4 * big * size, 0.42)


## A shell of light that grows and fades.
func ring(at: Vector3, col: Color, from: float, to: float, seconds: float = SHELL_SECONDS) -> void:
	var shell: MeshInstance3D = MeshInstance3D.new()
	shell.mesh = _tinted(col, _round)
	shell.material_override = _light(1.0, 1.6)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.position = at
	shell.scale = Vector3.ONE * from
	add_child(shell)
	_shells.append({"node": shell, "age": 0.0, "life": seconds, "from": from, "to": to})


func sparkle(at: Vector3, col: Color, wide: float, count: int = 14) -> void:
	for i: int in range(count):
		var out: Vector3 = _some(1.0).normalized()
		_add(at + out * wide * 0.3, out * wide * randf_range(1.4, 2.6) / size, randf_range(0.4, 0.8), 0.11, 0.01, Color(col.lerp(Color.WHITE, 0.3), 1.0), Color(col, 0.0), 0.05)


## The shield lights up where it was hit.
func shield(ship: Node3D, from: Vector3, col: Color) -> void:
	if not is_instance_valid(_shield):
		_shield = MeshInstance3D.new()
		_shield.name = "Shield"
		_shield.mesh = _tinted(col, _round)
		_shield.material_override = _light(1.0, 1.3)
		_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ship.add_child(_shield)
		_shield.scale = Vector3.ONE * 1.55
	_shield.visible = true
	_shield_left = SHIELD_SECONDS
	var way: Vector3 = _shield.to_local(from).normalized()
	(_shield.material_override as ShaderMaterial).set_shader_parameter("struck", Vector4(way.x, way.y, way.z, 1.0))


# ------------------------------------------------------------------------------
# EVERY FRAME
# ------------------------------------------------------------------------------
func clear() -> void:
	_bits.clear()
	_wreck.clear()
	for one: Dictionary in _shells:
		(one["node"] as Node3D).queue_free()
	_shells.clear()
	_glow.visible_instance_count = 0
	_chips.visible_instance_count = 0


func is_busy() -> bool:
	return not (_bits.is_empty() and _wreck.is_empty() and _shells.is_empty())


func tick(delta: float) -> void:
	if not _bits.is_empty() or _glow.visible_instance_count > 0:
		_bits = _move(_bits, delta)
		for i: int in range(_bits.size()):
			var b: Bit = _bits[i]
			var t: float = b.age / b.life
			var wide: float = maxf(0.001, lerpf(b.from, b.to, 1.0 - (1.0 - t) * (1.0 - t)))
			var look: Basis = Basis.from_scale(Vector3.ONE * wide)
			var fast: float = b.vel.length()
			if b.long > 0.0 and fast > 0.1:
				var way: Vector3 = b.vel / fast
				look = Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT) * Basis.from_scale(Vector3(wide, wide, wide + fast * b.long * 0.5))
			_glow.set_instance_transform(i, Transform3D(look, b.at))
			_glow.set_instance_color(i, b.color.lerp(b.end, t))
		_glow.visible_instance_count = _bits.size()
	if not _wreck.is_empty() or _chips.visible_instance_count > 0:
		_wreck = _move(_wreck, delta)
		for i: int in range(_wreck.size()):
			var b: Bit = _wreck[i]
			var t: float = b.age / b.life
			var turn: Vector3 = b.turn * b.age
			_chips.set_instance_transform(i, Transform3D(Basis.from_euler(turn) * Basis.from_scale(Vector3.ONE * maxf(0.001, b.from * (1.0 - t * t * t))), b.at))
			_chips.set_instance_color(i, b.color)
		_chips.visible_instance_count = _wreck.size()
	for i: int in range(_shells.size() - 1, -1, -1):
		var one: Dictionary = _shells[i]
		one["age"] += delta
		var t: float = float(one["age"]) / float(one["life"])
		var node: MeshInstance3D = one["node"]
		if t >= 1.0:
			node.queue_free()
			_shells.remove_at(i)
			continue
		node.scale = Vector3.ONE * lerpf(one["from"], one["to"], 1.0 - (1.0 - t) * (1.0 - t))
		(node.material_override as ShaderMaterial).set_shader_parameter("strength", 1.0 - t)
	if _shield_left > 0.0 and is_instance_valid(_shield):
		_shield_left -= delta
		_shield.visible = _shield_left > 0.0
		(_shield.material_override as ShaderMaterial).set_shader_parameter("strength", maxf(0.0, _shield_left / SHIELD_SECONDS))


static func _move(bits: Array[Bit], delta: float) -> Array[Bit]:
	var keep: Array[Bit] = []
	for b: Bit in bits:
		b.age += delta
		if b.age < b.life:
			b.at += b.vel * delta
			b.vel *= exp(-b.drag * delta)
			keep.append(b)
	return keep
