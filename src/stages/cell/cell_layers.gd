class_name CellLayers
extends Node3D

## Colours of the water for the five growth stages, from the dim drop to the bright surf. The
## region the player swims through leans them towards its own tone.

const LEVEL_COUNT: int = 5
const TRANSITION_DURATION: float = 2.5
const LAYER_NAMES: Array[String] = [
	"Schimmertropfen",
	"Algengarten",
	"Laternenriff",
	"Glutschlote",
	"Brandungslicht",
]
const PALETTES: Array[Dictionary] = [
	{
		"deep": Color(0.012, 0.115, 0.175), "shallow": Color(0.060, 0.380, 0.430), "caustic": Color(0.34, 0.76, 0.74),
		"bokeh": Color(0.62, 0.92, 0.80), "fog": Color(0.045, 0.285, 0.345), "sun": Color(0.96, 0.98, 0.86),
	},
	{
		"deep": Color(0.022, 0.120, 0.115), "shallow": Color(0.150, 0.400, 0.300), "caustic": Color(0.56, 0.80, 0.56),
		"bokeh": Color(0.82, 0.92, 0.62), "fog": Color(0.085, 0.290, 0.240), "sun": Color(0.98, 1.0, 0.80),
	},
	{
		"deep": Color(0.045, 0.060, 0.170), "shallow": Color(0.190, 0.275, 0.470), "caustic": Color(0.58, 0.66, 0.92),
		"bokeh": Color(0.78, 0.74, 0.96), "fog": Color(0.120, 0.185, 0.350), "sun": Color(0.90, 0.92, 1.0),
	},
	{
		"deep": Color(0.105, 0.062, 0.085), "shallow": Color(0.370, 0.250, 0.220), "caustic": Color(0.92, 0.66, 0.46),
		"bokeh": Color(0.96, 0.78, 0.56), "fog": Color(0.245, 0.165, 0.165), "sun": Color(1.0, 0.88, 0.74),
	},
	{
		"deep": Color(0.040, 0.230, 0.320), "shallow": Color(0.260, 0.600, 0.640), "caustic": Color(0.80, 0.96, 0.92),
		"bokeh": Color(1.00, 0.97, 0.84), "fog": Color(0.170, 0.450, 0.510), "sun": Color(1.0, 0.98, 0.88),
	},
]

var _env: Environment = null
var _floor_mat: ShaderMaterial = null
var _sun: DirectionalLight3D = null
var _level: int = 1
var _now: Dictionary = PALETTES[0].duplicate()
var _from: Dictionary = PALETTES[0].duplicate()
var _t: float = 1.0
var _tint: Color = Color.WHITE
var _tint_goal: Color = Color.WHITE


static func layer_name(level: int) -> String:
	return LAYER_NAMES[clampi(level, 1, LEVEL_COUNT) - 1]


func setup(env: Environment, floor_mat: ShaderMaterial, sun: DirectionalLight3D) -> void:
	_env = env
	_floor_mat = floor_mat
	_sun = sun


func set_level(level: int, animate: bool = true) -> void:
	_level = clampi(level, 1, LEVEL_COUNT)
	_from = _now.duplicate()
	_t = 0.0 if animate else 1.0
	_apply()


func set_region(kind: int, animate: bool = true) -> void:
	_tint_goal = CellRegions.TINTS[kind]
	if not animate:
		_tint = _tint_goal
		_apply()


func update(delta: float) -> void:
	var dt: float = maxf(0.0, delta) if is_finite(delta) else 0.0
	if _t >= 1.0 and _tint.is_equal_approx(_tint_goal):
		return
	_t = minf(1.0, _t + dt / TRANSITION_DURATION)
	_tint = _tint.lerp(_tint_goal, 1.0 - exp(-dt * 0.9))
	_apply()


func _apply() -> void:
	var goal: Dictionary = PALETTES[_level - 1]
	var share: float = smoothstep(0.0, 1.0, _t)
	for key: String in goal:
		_now[key] = (_from[key] as Color).lerp(goal[key], share)
	if _floor_mat != null:
		for key: String in ["deep", "shallow", "caustic", "bokeh"]:
			_floor_mat.set_shader_parameter(key + "_color", _toned(key))
	if _env != null:
		_env.background_color = _toned("deep")
		_env.fog_light_color = _toned("fog")
	if _sun != null and is_instance_valid(_sun):
		_sun.light_color = _now["sun"]


func _toned(key: String) -> Color:
	var c: Color = _now[key]
	return Color(minf(1.0, c.r * _tint.r), minf(1.0, c.g * _tint.g), minf(1.0, c.b * _tint.b))
