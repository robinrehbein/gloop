class_name GasGiant
extends RefCounted
## Gas giants with their own belts, storms and rings. Two in one system never share a style.

## dark, mid, light, storm; belts, contrast, storm size; body size;
## ring: inner and outer edge, gap, density (0 is none), tilt in degrees, two colours.
const STYLES: Array[Dictionary] = [
	{"colors": [Color(0.45, 0.25, 0.14), Color(0.80, 0.56, 0.32), Color(0.95, 0.86, 0.68), Color(0.80, 0.30, 0.15)],
		"belts": 9.0, "contrast": 0.95, "storm": 0.22, "size": 0.98,
		"reach": Vector2(1.32, 2.12), "gap": 1.84, "density": 0.95, "tilt": Vector3(22.0, 0.0, 14.0), "ring": [Color(0.62, 0.44, 0.30), Color(0.94, 0.83, 0.66)]},
	{"colors": [Color(0.12, 0.32, 0.50), Color(0.26, 0.56, 0.72), Color(0.62, 0.88, 0.94), Color(0.05, 0.14, 0.38)],
		"belts": 5.0, "contrast": 0.55, "storm": 0.17, "size": 0.90,
		"reach": Vector2(1.62, 1.86), "gap": 1.74, "density": 0.62, "tilt": Vector3(8.0, 0.0, 72.0), "ring": [Color(0.52, 0.74, 0.86), Color(0.86, 0.96, 1.0)]},
	{"colors": [Color(0.36, 0.17, 0.32), Color(0.70, 0.40, 0.48), Color(0.97, 0.76, 0.68), Color(0.98, 0.90, 0.78)],
		"belts": 12.0, "contrast": 1.0, "storm": 0.36, "size": 1.24,
		"reach": Vector2.ZERO, "gap": 0.0, "density": 0.0, "tilt": Vector3(0.0, 0.0, 10.0), "ring": [Color.WHITE, Color.WHITE]},
	{"colors": [Color(0.10, 0.30, 0.24), Color(0.36, 0.60, 0.38), Color(0.88, 0.90, 0.62), Color(0.16, 0.44, 0.42)],
		"belts": 7.0, "contrast": 0.85, "storm": 0.20, "size": 0.98,
		"reach": Vector2(1.42, 1.98), "gap": 1.70, "density": 0.40, "tilt": Vector3(-26.0, 0.0, -18.0), "ring": [Color(0.44, 0.60, 0.46), Color(0.90, 0.90, 0.70)]},
	{"colors": [Color(0.20, 0.05, 0.07), Color(0.58, 0.16, 0.10), Color(0.96, 0.56, 0.26), Color(1.0, 0.80, 0.42)],
		"belts": 15.0, "contrast": 1.0, "storm": 0.26, "size": 1.14,
		"reach": Vector2.ZERO, "gap": 0.0, "density": 0.0, "tilt": Vector3(0.0, 0.0, -14.0), "ring": [Color.WHITE, Color.WHITE]},
	{"colors": [Color(0.20, 0.20, 0.36), Color(0.46, 0.44, 0.66), Color(0.84, 0.82, 0.92), Color(0.95, 0.70, 0.36)],
		"belts": 8.0, "contrast": 0.8, "storm": 0.19, "size": 1.02,
		"reach": Vector2(1.24, 2.02), "gap": 1.52, "density": 0.80, "tilt": Vector3(30.0, 0.0, -24.0), "ring": [Color(0.50, 0.52, 0.78), Color(0.95, 0.94, 1.0)]},
]


## Counts the giants before this one, so neighbours always differ.
static func style_of(p: Dictionary, planets: Array, system: int) -> int:
	var before: int = 0
	for other: Dictionary in planets:
		if is_same(other, p):
			break
		before += int(str(other.get("planet_kind", "")) == "gas")
	return posmod(system * 5 + 4 + before, STYLES.size())


static func has_ring(style: int) -> bool:
	return float(STYLES[style]["density"]) > 0.0


static func axis(style: int) -> Vector3:
	return Basis.from_euler((STYLES[style]["tilt"] as Vector3) * (PI / 180.0)).y


static func look(style: int, seed: Vector3, sun_way: Vector3 = Vector3.ZERO) -> ShaderMaterial:
	var rule: Dictionary = STYLES[style]
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gas_world.gdshader")
	var names: Array[String] = ["dark_color", "mid_color", "light_color", "storm_color"]
	for i: int in range(names.size()):
		mat.set_shader_parameter(names[i], rule["colors"][i])
	for key: String in ["belts", "contrast", "storm"]:
		mat.set_shader_parameter(key, rule[key])
	mat.set_shader_parameter("seed", seed)
	mat.set_shader_parameter("sun_way", sun_way)
	mat.set_shader_parameter("ring_axis", axis(style))
	mat.set_shader_parameter("ring_reach", rule["reach"])
	return mat


## A flat, level ring for a planet of this radius; whoever adds it leans it. Or null for a giant without one.
static func ring(style: int, radius: float, seed: Vector3, sun_way: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	if not has_ring(style):
		return null
	var rule: Dictionary = STYLES[style]
	var reach: Vector2 = rule["reach"]
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES: int = 96
	# The outer corners stand out a little, so the round edge fits between them.
	var out: float = reach.y / cos(PI / float(SIDES)) * radius
	for i: int in range(SIDES + 1):
		var way: Vector3 = Vector3(cos(TAU * float(i) / float(SIDES)), 0.0, sin(TAU * float(i) / float(SIDES)))
		st.add_vertex(way * reach.x * radius)
		st.add_vertex(way * out)
	for i: int in range(SIDES):
		for k: int in [0, 1, 2, 2, 1, 3]:
			st.add_index(i * 2 + k)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "GasRing"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gas_ring.gdshader")
	mat.set_shader_parameter("seed", seed)
	mat.set_shader_parameter("inner_color", rule["ring"][0])
	mat.set_shader_parameter("outer_color", rule["ring"][1])
	mat.set_shader_parameter("reach", reach)
	mat.set_shader_parameter("gap", rule["gap"])
	mat.set_shader_parameter("density", rule["density"])
	mat.set_shader_parameter("body", radius)
	mat.set_shader_parameter("sun_way", sun_way)
	mi.material_override = mat
	return mi
