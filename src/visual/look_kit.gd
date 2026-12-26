class_name LookKit
extends RefCounted

## Shared cinematic look for every stage: grading, glow, fog, key and rim light.
## Tuned for the mobile renderer, so it only uses effects that renderer supports.

static var _soft_dot: GradientTexture2D = null

const PRESETS: Dictionary = {
	"cell": {
		"exposure": 0.94, "glow": 0.38, "bloom": 0.03, "threshold": 1.25,
		"ambient": Color(0.20, 0.52, 0.66), "ambient_energy": 0.50,
		"contrast": 1.08, "saturation": 0.98,
		"sun": Color(1.0, 0.92, 0.78), "sun_energy": 0.92,
	},
	"island": {
		"exposure": 0.74, "glow": 0.34, "bloom": 0.02, "threshold": 1.25,
		"ambient": Color(0.46, 0.58, 0.78), "ambient_energy": 0.46,
		"contrast": 1.05, "saturation": 1.08,
		"sun": Color(1.0, 0.88, 0.70), "sun_energy": 1.35,
		"fog": Color(0.60, 0.79, 0.92), "fog_density": 0.0015, "fog_sun": 0.10,
	},
	"valley": {
		"exposure": 0.74, "glow": 0.34, "bloom": 0.02, "threshold": 1.25,
		"ambient": Color(0.68, 0.78, 0.88), "ambient_energy": 0.92,
		"contrast": 1.05, "saturation": 1.08,
		"sun": Color(1.0, 0.92, 0.78), "sun_energy": 1.40,
		"fog": Color(0.60, 0.79, 0.92), "fog_density": 0.0015, "fog_sun": 0.10,
	},
	"globe": {
		"exposure": 1.0, "glow": 0.55, "bloom": 0.05, "threshold": 1.08,
		"ambient": Color(0.26, 0.34, 0.58), "ambient_energy": 0.40,
		"contrast": 1.14, "saturation": 1.08,
		"sun": Color(1.0, 0.92, 0.78), "sun_energy": 1.45,
	},
	"space": {
		"exposure": 1.0, "glow": 0.70, "bloom": 0.06, "threshold": 1.05,
		"ambient": Color(0.24, 0.30, 0.52), "ambient_energy": 0.36,
		"contrast": 1.16, "saturation": 1.08,
		"sun": Color(1.0, 0.90, 0.74), "sun_energy": 1.35,
	},
}


static func apply_environment(env: Environment, preset_name: String) -> void:
	if env == null or not PRESETS.has(preset_name):
		return
	var p: Dictionary = PRESETS[preset_name]
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(p["exposure"])
	env.glow_enabled = true
	env.glow_intensity = float(p["glow"])
	env.glow_bloom = float(p["bloom"])
	env.glow_hdr_threshold = float(p["threshold"])
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = p["ambient"] as Color
	env.ambient_light_energy = float(p["ambient_energy"])
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = float(p["contrast"])
	env.adjustment_saturation = float(p["saturation"])
	if p.has("fog"):
		env.fog_enabled = true
		env.fog_light_color = p["fog"] as Color
		env.fog_density = float(p["fog_density"])
		env.fog_sun_scatter = float(p["fog_sun"])
		env.fog_sky_affect = 1.0


static func apply_sun(sun: DirectionalLight3D, preset_name: String, shadows: bool = true) -> void:
	if sun == null or not PRESETS.has(preset_name):
		return
	var p: Dictionary = PRESETS[preset_name]
	sun.light_color = p["sun"] as Color
	sun.light_energy = float(p["sun_energy"])
	sun.shadow_enabled = shadows
	if shadows:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 90.0
		sun.shadow_blur = 1.6
		sun.shadow_opacity = 0.86
		Gfx.tune_sun(sun)
		sun.add_to_group("gfx_sun")


## Cool back light that separates creatures and props from the ground.
static func add_rim_light(parent: Node3D, sun: DirectionalLight3D, color: Color, energy: float) -> DirectionalLight3D:
	var rim: DirectionalLight3D = DirectionalLight3D.new()
	rim.name = "LookRimLight"
	rim.rotation_degrees = Vector3(-18.0, sun.rotation_degrees.y + 165.0, 0.0)
	rim.light_color = color
	rim.light_energy = energy
	rim.shadow_enabled = false
	parent.add_child(rim)
	return rim


## Blended grass, sand and rock ground. Expects biome tint in vertex colours.
## maps from ShoreKit.bake() add shared meadow colour, wet sand and the sea bed.
static func make_terrain_material(water_level: float, sand_top: float, maps: Dictionary = {}) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_terrain.gdshader") as Shader
	mat.set_shader_parameter("grass_tex", AssetLib.texture("res://assets/textures/grass_albedo.png"))
	mat.set_shader_parameter("caustics", AssetLib.texture(ShoreKit.CAUSTICS))
	ShoreKit.apply_maps(mat, maps)
	mat.set_shader_parameter("water_level", water_level)
	mat.set_shader_parameter("sand_top", sand_top)
	return mat


## Camera-facing round sprite that fades to its edge: halos (additive) and smoke puffs.
static func make_glow_sprite(col: Color, additive: bool) -> StandardMaterial3D:
	if _soft_dot == null:
		var ramp: Gradient = Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
		_soft_dot = GradientTexture2D.new()
		_soft_dot.gradient = ramp
		_soft_dot.fill = GradientTexture2D.FILL_RADIAL
		_soft_dot.fill_from = Vector2(0.5, 0.5)
		_soft_dot.fill_to = Vector2(1.0, 0.5)
		_soft_dot.width = 64
		_soft_dot.height = 64
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.albedo_texture = _soft_dot
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.disable_fog = additive
	return mat


static func make_globe_material(radius: float, height_scale: float) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_globe.gdshader") as Shader
	mat.set_shader_parameter("grass_tex", AssetLib.texture("res://assets/textures/grass_albedo.png"))
	mat.set_shader_parameter("globe_radius", radius)
	mat.set_shader_parameter("height_scale", height_scale)
	return mat


static func make_galaxy_material(plane_size: Vector2, brightness: float = 1.0) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_galaxy.gdshader") as Shader
	mat.set_shader_parameter("plane_size", plane_size)
	mat.set_shader_parameter("brightness", brightness)
	# After the star dome, before every halo and ring.
	mat.render_priority = -90
	return mat


static func make_starfield_material(nebula: float = 1.0) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_starfield.gdshader") as Shader
	mat.set_shader_parameter("nebula_strength", nebula)
	# Draw first, otherwise the dome covers transparent halos that share its origin.
	mat.render_priority = -100
	return mat
