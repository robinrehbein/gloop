class_name WorldSky
extends RefCounted

## The sky shared by dome, sea and haze. set_light() writes one palette into shader globals,
## so a reflection can never disagree with the sky above it.

const CLOUDS: String = "res://assets/textures/world/clouds.png"

## Keys of the day: sky from zenith to horizon, warm glow low at the sun, sunlight, cloud shade.
const NIGHT: Dictionary = {
	"top": Color(0.055, 0.115, 0.29), "low": Color(0.17, 0.33, 0.50), "warm": Color(0.0, 0.0, 0.0),
	"sun": Color(0.0, 0.0, 0.0), "shade": Color(0.25, 0.36, 0.55), "ambient": Color(0.44, 0.60, 0.88), "ambient_energy": 0.95,
}
const DUSK: Dictionary = {
	"top": Color(0.16, 0.34, 0.66), "low": Color(0.86, 0.76, 0.58), "warm": Color(0.88, 0.52, 0.16),
	"sun": Color(1.0, 0.68, 0.36), "shade": Color(0.52, 0.50, 0.64), "ambient": Color(0.80, 0.74, 0.78), "ambient_energy": 1.05,
}
const DAY: Dictionary = {
	"top": Color(0.10, 0.33, 0.72), "low": Color(0.60, 0.79, 0.92), "warm": Color(0.16, 0.13, 0.08),
	"sun": Color(1.0, 0.95, 0.86), "shade": Color(0.55, 0.68, 0.86), "ambient": Color(0.68, 0.78, 0.88), "ambient_energy": 0.92,
}


static func build(parent: Node3D) -> MeshInstance3D:
	var dome: MeshInstance3D = MeshInstance3D.new()
	dome.name = "WorldSkyDome"
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 48
	ball.rings = 24
	dome.mesh = ball
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/world_sky.gdshader") as Shader
	mat.set_shader_parameter("clouds", AssetLib.texture(CLOUDS))
	dome.material_override = mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader glues it to the camera, so it must never be culled by its real place.
	dome.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	parent.add_child(dome)
	return dome


## Blends the palette for a sun height of -1..1 and returns the colours it settled on.
static func set_light(sun_elevation: float, to_sun: Vector3, to_moon: Vector3) -> Dictionary:
	var up: float = clampf(sun_elevation, -1.0, 1.0) if is_finite(sun_elevation) else 1.0
	var day: float = smoothstep(-0.02, 0.42, up)
	var dusk: float = smoothstep(-0.24, 0.0, up) * (1.0 - smoothstep(0.10, 0.48, up))
	var out: Dictionary = {"day": day, "dusk": dusk}
	for key: String in NIGHT:
		if NIGHT[key] is Color:
			var c: Color = (NIGHT[key] as Color).lerp(DAY[key] as Color, day)
			out[key] = c.lerp(DUSK[key] as Color, dusk)
		else:
			out[key] = lerpf(lerpf(float(NIGHT[key]), float(DAY[key]), day), float(DUSK[key]), dusk)
	var night: float = 1.0 - smoothstep(-0.20, 0.06, up)
	out["night"] = night
	var power: float = smoothstep(-0.10, 0.24, up) * 2.1
	_global("gloop_sun_dir", _safe_dir(to_sun))
	_global("gloop_moon_dir", _safe_dir(to_moon))
	_global("gloop_sun_light", _linear(out["sun"] as Color) * power)
	_global("gloop_sky_top", _linear(out["top"] as Color))
	_global("gloop_sky_low", _linear(out["low"] as Color))
	_global("gloop_sky_warm", _linear(out["warm"] as Color))
	_global("gloop_cloud_shade", _linear(out["shade"] as Color))
	_global("gloop_night", night)
	return out


static func _safe_dir(v: Vector3) -> Vector3:
	return v.normalized() if v.is_finite() and v.length_squared() > 0.0001 else Vector3.UP


static func _linear(c: Color) -> Vector3:
	var l: Color = c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)


static func _global(param: String, value: Variant) -> void:
	RenderingServer.global_shader_parameter_set(param, value)
