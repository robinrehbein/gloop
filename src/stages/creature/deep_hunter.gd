class_name DeepHunter
extends Node3D

## What lives where the sea turns dark. It circles below whoever swims out there, gives them
## time to turn back, and then comes up.

const DEEP: float = -5.5
const WARN_AT: float = 1.2
const STRIKE_AT: float = 8.5
const RISE: float = 1.1

var danger: float = 0.0
var _strike: float = -1.0
var _angle: float = 0.0
var _body: MeshInstance3D
var _shade: MeshInstance3D
var _shade_mat: StandardMaterial3D
var _last_prey: Vector3 = Vector3.INF


func _init() -> void:
	name = "DeepHunter"
	visible = false
	_body = MeshInstance3D.new()
	_body.mesh = _make_body()
	var skin: ShaderMaterial = FloraKit.foliage_material().duplicate()
	skin.set_shader_parameter("animal", 1.0)
	_body.material_override = skin
	_body.scale = Vector3.ONE * 3.4
	add_child(_body)
	# The water hides what swims below, so its shadow lies on the surface.
	_shade = MeshInstance3D.new()
	var card: PlaneMesh = PlaneMesh.new()
	card.size = Vector2(11.0, 34.0)
	_shade.mesh = card
	var blot: GradientTexture2D = GradientTexture2D.new()
	blot.fill = GradientTexture2D.FILL_RADIAL
	blot.fill_from = Vector2(0.5, 0.5)
	blot.fill_to = Vector2(1.0, 0.5)
	blot.gradient = Gradient.new()
	blot.gradient.set_color(0, Color.WHITE)
	blot.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	_shade_mat = StandardMaterial3D.new()
	_shade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shade_mat.albedo_texture = blot
	_shade_mat.render_priority = 5
	_shade.material_override = _shade_mat
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shade)


## Returns "" or what just happened: "warn", "strike" (it breaks the surface) or "eaten".
func update(delta: float, prey: Vector3, swims: bool, ground: float) -> String:
	_shade.visible = _strike < 0.0
	if _strike >= 0.0:
		_strike += delta
		var t: float = _strike / RISE
		position = Vector3(prey.x, lerpf(-13.0, 3.2, sin(minf(t, 1.0) * PI * 0.5)), prey.z)
		_body.rotation = Vector3(-PI * 0.5, _angle, 0.0)
		if t >= 1.0:
			_strike = -1.0
			danger = 0.0
			visible = false
			return "eaten"
		return ""
	var heading: Vector3 = prey - _last_prey if _last_prey.is_finite() else Vector3.ZERO
	_last_prey = prey
	if not visible and heading.length_squared() > 1e-5:
		# It crosses ahead of the swimmer first, where it is seen.
		_angle = atan2(heading.z, heading.x) - 0.5
	var before: float = danger
	danger = danger + delta if swims and ground < DEEP else maxf(0.0, danger - delta * 2.5)
	visible = danger > WARN_AT * 0.6
	if visible:
		var near: float = smoothstep(WARN_AT, STRIKE_AT, danger)
		_angle += delta * lerpf(0.45, 1.5, near)
		var r: float = lerpf(17.0, 8.5, near)
		position = Vector3(prey.x + cos(_angle) * r, lerpf(-4.4, -2.5, near), prey.z + sin(_angle) * r)
		_body.rotation = Vector3(0.0, -_angle, 0.0)
		_shade.position.y = 0.55 - position.y
		_shade.rotation.y = -_angle
		_shade_mat.albedo_color = Color(0.01, 0.04, 0.09, 0.80 * smoothstep(WARN_AT * 0.6, WARN_AT * 1.5, danger))
	if before < WARN_AT and danger >= WARN_AT:
		return "warn"
	if danger >= STRIKE_AT:
		_strike = 0.0
		return "strike"
	return ""


## One long drop with fins, a lantern and a mouth full of light. Looks along +z.
static func _make_body() -> ArrayMesh:
	var kit: Script = FloraKit
	var b: FloraKit.Builder = FloraKit.Builder.new()
	var dark: Color = Color(0.05, 0.12, 0.20, 0.0)
	var belly: Color = Color(0.16, 0.40, 0.46, 0.0)
	kit._add_drop(b, Vector3(0.0, 0.0, 0.9), Vector3.FORWARD, 1.0, 5.6, Vector3(0.0, 0.25, 0.0), 22, 18, belly, dark, 0.0, FloraKit.KIND_CAP)
	for side: float in [-1.0, 1.0]:
		kit._add_leaf(b, Vector3(0.7 * side, -0.1, 0.5), Vector3(side, -0.15, -0.5).normalized(), Vector3.UP, 2.0, 0.9, dark, belly, 0.3, 0.2, 0.4)
		kit._add_leaf(b, Vector3(0.0, 0.05, -4.0), Vector3(side, 0.0, -0.7).normalized(), Vector3.UP, 1.7, 0.7, dark, belly, 0.3, 0.2, 0.5)
		for k: int in range(4):
			var at: Vector3 = Vector3(side * (0.92 - 0.10 * float(k)), 0.12, 0.5 - float(k) * 0.75)
			kit._add_drop(b, at, Vector3.UP, 0.09, 0.2, Vector3.ZERO, 8, 6, Color(0.20, 0.95, 0.82, 1.0), Color(0.60, 1.0, 0.90, 1.0), 0.0, FloraKit.KIND_DROP)
	kit._add_leaf(b, Vector3(0.0, 0.7, -0.4), Vector3(0.0, 0.9, -0.6).normalized(), Vector3.RIGHT, 1.8, 1.0, dark, belly, 0.3, 0.1, 0.3)
	for k: int in range(9):
		var a: float = float(k) / 9.0 * TAU
		var ring: Vector3 = Vector3(cos(a) * 0.62, sin(a) * 0.42, 1.55)
		kit._add_drop(b, ring, Vector3(-cos(a) * 0.5, -sin(a) * 0.5, 1.0).normalized(), 0.08, 0.42, Vector3.ZERO, 7, 5, Color(0.95, 0.90, 0.78, 0.2), Color(1.0, 0.97, 0.88, 0.2), 0.0, FloraKit.KIND_DROP)
	return b.commit()
