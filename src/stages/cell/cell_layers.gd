extends Node3D
class_name CellLayers

## Visual depth layers for the cell stage.
## Cross-fades water, fog and sunlight palettes across 5 growth levels and
## drifts 4 giant translucent silhouettes below the play plane (replaced by
## bright surface light patches at level 5).

const LEVEL_COUNT: int = 5
const TRANSITION_DURATION: float = 2.5
const SILHOUETTE_COUNT: int = 4
const PARTS_PER_SILHOUETTE: int = 5
const WRAP_DISTANCE: float = 55.0
const WRAP_DISTANCE_SQ: float = WRAP_DISTANCE * WRAP_DISTANCE
const WRAP_SPAWN_RADIUS: float = 48.0
const HALF_PI: float = PI * 0.5

const LAYER_NAMES: Array[String] = [
	"Schimmertropfen",
	"Algengarten",
	"Laternenriff",
	"Glutschlote",
	"Brandungslicht",
]

const SILHOUETTE_LEVEL_SCALES: Array[float] = [1.0, 1.24, 1.50, 1.82, 2.05]

# Palette targets per level (darker and less saturated than foreground food/cells).
# Blend weights gently lerp from the base values captured in setup().
const PALETTES: Array[Dictionary] = [
	{
		"deep": Color(0.02, 0.13, 0.27, 1.0),
		"shallow": Color(0.05, 0.31, 0.44, 1.0),
		"caustic": Color(0.20, 0.60, 0.72, 1.0),
		"bokeh": Color(0.36, 0.74, 0.78, 1.0),
		"bg": Color(0.025, 0.12, 0.22, 1.0),
		"fog": Color(0.06, 0.18, 0.28, 1.0),
		"sun": Color(0.95, 0.94, 0.86, 1.0),
		"silhouette": Color(0.03, 0.14, 0.24, 0.24),
		"floor_w": 0.15,
		"bg_w": 0.15,
		"fog_w": 0.35,
		"sun_w": 0.12,
	},
	{
		"deep": Color(0.03, 0.18, 0.20, 1.0),
		"shallow": Color(0.07, 0.29, 0.25, 1.0),
		"caustic": Color(0.26, 0.54, 0.46, 1.0),
		"bokeh": Color(0.42, 0.66, 0.54, 1.0),
		"bg": Color(0.03, 0.14, 0.14, 1.0),
		"fog": Color(0.07, 0.22, 0.20, 1.0),
		"sun": Color(0.88, 0.96, 0.84, 1.0),
		"silhouette": Color(0.04, 0.16, 0.15, 0.25),
		"floor_w": 0.72,
		"bg_w": 0.70,
		"fog_w": 0.58,
		"sun_w": 0.28,
	},
	{
		"deep": Color(0.09, 0.08, 0.26, 1.0),
		"shallow": Color(0.14, 0.16, 0.36, 1.0),
		"caustic": Color(0.34, 0.42, 0.68, 1.0),
		"bokeh": Color(0.52, 0.50, 0.76, 1.0),
		"bg": Color(0.05, 0.06, 0.17, 1.0),
		"fog": Color(0.11, 0.12, 0.26, 1.0),
		"sun": Color(0.82, 0.86, 0.98, 1.0),
		"silhouette": Color(0.07, 0.07, 0.20, 0.28),
		"floor_w": 0.76,
		"bg_w": 0.74,
		"fog_w": 0.60,
		"sun_w": 0.30,
	},
	{
		"deep": Color(0.16, 0.11, 0.14, 1.0),
		"shallow": Color(0.25, 0.18, 0.17, 1.0),
		"caustic": Color(0.50, 0.38, 0.30, 1.0),
		"bokeh": Color(0.64, 0.52, 0.40, 1.0),
		"bg": Color(0.09, 0.06, 0.07, 1.0),
		"fog": Color(0.18, 0.13, 0.13, 1.0),
		"sun": Color(1.0, 0.84, 0.70, 1.0),
		"silhouette": Color(0.13, 0.08, 0.08, 0.28),
		"floor_w": 0.78,
		"bg_w": 0.74,
		"fog_w": 0.60,
		"sun_w": 0.30,
	},
	{
		"deep": Color(0.08, 0.24, 0.34, 1.0),
		"shallow": Color(0.18, 0.42, 0.50, 1.0),
		"caustic": Color(0.46, 0.68, 0.70, 1.0),
		"bokeh": Color(0.68, 0.78, 0.74, 1.0),
		"bg": Color(0.07, 0.21, 0.30, 1.0),
		"fog": Color(0.18, 0.32, 0.40, 1.0),
		"sun": Color(1.0, 0.97, 0.88, 1.0),
		"silhouette": Color(0.52, 0.76, 0.80, 0.16),
		"floor_w": 0.72,
		"bg_w": 0.72,
		"fog_w": 0.58,
		"sun_w": 0.26,
	},
]

# External stage references (any of these may be null).
var _env: Environment = null
var _floor_mat: ShaderMaterial = null
var _sun: DirectionalLight3D = null

# Base colors read during setup().
var _base_deep: Color = Color(0.02, 0.13, 0.26, 1.0)
var _base_shallow: Color = Color(0.05, 0.32, 0.44, 1.0)
var _base_caustic: Color = Color(0.20, 0.60, 0.70, 1.0)
var _base_bokeh: Color = Color(0.36, 0.74, 0.76, 1.0)
var _base_bg: Color = Color(0.025, 0.12, 0.22, 1.0)
var _base_fog: Color = Color(0.06, 0.18, 0.28, 1.0)
var _base_sun: Color = Color(1.0, 0.92, 0.78, 1.0)

# Cross-fade state.
var _target_level: int = 1
var _applied_shape_level: int = 0
var _transition_t: float = 1.0
var _needs_shape_swap: bool = false
var _sil_fade_start: float = 1.0
var _sil_alpha_mult: float = 1.0
var _time: float = 0.0

var _from_deep: Color = Color(0.02, 0.13, 0.26, 1.0)
var _from_shallow: Color = Color(0.05, 0.32, 0.44, 1.0)
var _from_caustic: Color = Color(0.20, 0.60, 0.70, 1.0)
var _from_bokeh: Color = Color(0.36, 0.74, 0.76, 1.0)
var _from_bg: Color = Color(0.025, 0.12, 0.22, 1.0)
var _from_fog: Color = Color(0.06, 0.18, 0.28, 1.0)
var _from_sun: Color = Color(1.0, 0.92, 0.78, 1.0)
var _from_sil: Color = Color(0.03, 0.14, 0.24, 0.24)

var _cur_deep: Color = Color(0.02, 0.13, 0.26, 1.0)
var _cur_shallow: Color = Color(0.05, 0.32, 0.44, 1.0)
var _cur_caustic: Color = Color(0.20, 0.60, 0.70, 1.0)
var _cur_bokeh: Color = Color(0.36, 0.74, 0.76, 1.0)
var _cur_bg: Color = Color(0.025, 0.12, 0.22, 1.0)
var _cur_fog: Color = Color(0.06, 0.18, 0.28, 1.0)
var _cur_sun: Color = Color(1.0, 0.92, 0.78, 1.0)

var _to_deep: Color = Color(0.02, 0.13, 0.26, 1.0)
var _to_shallow: Color = Color(0.05, 0.32, 0.44, 1.0)
var _to_caustic: Color = Color(0.20, 0.60, 0.70, 1.0)
var _to_bokeh: Color = Color(0.36, 0.74, 0.76, 1.0)
var _to_bg: Color = Color(0.025, 0.12, 0.22, 1.0)
var _to_fog: Color = Color(0.06, 0.18, 0.28, 1.0)
var _to_sun: Color = Color(1.0, 0.92, 0.78, 1.0)
var _to_sil: Color = Color(0.03, 0.14, 0.24, 0.24)

# Shared procedural meshes and materials (no per-frame allocations).
var _built: bool = false
var _mesh_oval: SphereMesh = null
var _mesh_capsule: CapsuleMesh = null
var _mesh_ring: TorusMesh = null
var _mesh_patch: PlaneMesh = null
var _shadow_mat: StandardMaterial3D = null
var _light_patch_mat: StandardMaterial3D = null

# 4 giant silhouettes, 5 MeshInstance3D parts each (20 MeshInstance3D total).
var _sil_roots: Array[Node3D] = []
var _sil_parts: Array[MeshInstance3D] = []
var _sil_base_y: PackedFloat32Array = PackedFloat32Array([-7.8, -9.0, -10.2, -11.3])
var _sil_dir: PackedVector2Array = PackedVector2Array()
var _sil_speed: PackedFloat32Array = PackedFloat32Array([1.20, 1.55, 1.35, 1.72])
var _sil_phase: PackedFloat32Array = PackedFloat32Array([0.35, 1.95, 3.60, 5.10])
var _sil_size_var: PackedFloat32Array = PackedFloat32Array([0.92, 1.05, 1.12, 0.96])


static func layer_name(level: int) -> String:
	return LAYER_NAMES[clampi(level, 1, LEVEL_COUNT) - 1]


func setup(environment: Environment, floor_material: ShaderMaterial, sun: DirectionalLight3D) -> void:
	_env = environment
	_floor_mat = floor_material
	_sun = sun

	if _env != null:
		_base_bg = _env.background_color
		_base_fog = _env.fog_light_color
	if _floor_mat != null:
		_base_deep = _read_shader_color(_floor_mat, &"deep_color", _base_deep)
		_base_shallow = _read_shader_color(_floor_mat, &"shallow_color", _base_shallow)
		_base_caustic = _read_shader_color(_floor_mat, &"caustic_color", _base_caustic)
		_base_bokeh = _read_shader_color(_floor_mat, &"bokeh_color", _base_bokeh)
	if _sun != null and is_instance_valid(_sun):
		_base_sun = _sun.light_color

	_ensure_built()
	set_level(_target_level, false)


func set_level(level: int, animate: bool = true) -> void:
	_ensure_built()
	var clamped: int = clampi(level, 1, LEVEL_COUNT)
	var already_applied: bool = _applied_shape_level > 0
	_target_level = clamped

	if not animate or not already_applied:
		_compute_target_palette(clamped)
		_from_deep = _to_deep
		_from_shallow = _to_shallow
		_from_caustic = _to_caustic
		_from_bokeh = _to_bokeh
		_from_bg = _to_bg
		_from_fog = _to_fog
		_from_sun = _to_sun
		_from_sil = _to_sil
		_transition_t = 1.0
		_needs_shape_swap = false
		_sil_fade_start = 1.0
		_sil_alpha_mult = 1.0
		_apply_silhouette_shapes(clamped)
		_apply_palette(1.0)
		return

	if _applied_shape_level == clamped and _transition_t >= 1.0:
		return

	_from_deep = _cur_deep
	_from_shallow = _cur_shallow
	_from_caustic = _cur_caustic
	_from_bokeh = _cur_bokeh
	_from_bg = _cur_bg
	_from_fog = _cur_fog
	_from_sun = _cur_sun
	_from_sil = _palette_sil_color(_applied_shape_level)

	_compute_target_palette(clamped)
	_needs_shape_swap = _applied_shape_level != clamped
	_sil_fade_start = _sil_alpha_mult
	_transition_t = 0.0
	_apply_palette(0.0)


func update(delta: float, player_pos: Vector3) -> void:
	_ensure_built()
	if _applied_shape_level == 0:
		set_level(_target_level, false)

	var dt: float = maxf(0.0, delta) if is_finite(delta) else 0.0
	var p_pos: Vector3 = player_pos if player_pos.is_finite() else Vector3.ZERO
	_time += dt

	if _transition_t < 1.0:
		_transition_t = minf(1.0, _transition_t + dt / TRANSITION_DURATION)
		_apply_palette(_transition_t)
		if _transition_t >= 1.0:
			_needs_shape_swap = false
			_sil_alpha_mult = 1.0
	elif _applied_shape_level == LEVEL_COUNT:
		_apply_silhouette_material()

	_update_silhouettes(dt, p_pos)


func _ensure_built() -> void:
	if _built:
		return
	_built = true

	# Shared soft, rounded primitive meshes.
	_mesh_oval = SphereMesh.new()
	_mesh_oval.radius = 1.0
	_mesh_oval.height = 2.0
	_mesh_oval.radial_segments = 16
	_mesh_oval.rings = 10

	_mesh_capsule = CapsuleMesh.new()
	_mesh_capsule.radius = 0.5
	_mesh_capsule.height = 2.2
	_mesh_capsule.radial_segments = 12
	_mesh_capsule.rings = 6

	_mesh_ring = TorusMesh.new()
	_mesh_ring.inner_radius = 0.62
	_mesh_ring.outer_radius = 1.0
	_mesh_ring.rings = 20
	_mesh_ring.ring_segments = 10

	_mesh_patch = PlaneMesh.new()
	_mesh_patch.size = Vector2(2.0, 2.0)

	# Shared unshaded, translucent, low-contrast silhouette material.
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_shadow_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_shadow_mat.albedo_color = Color(0.03, 0.14, 0.24, 0.24)

	# Shared soft radial surface light patch material for level 5.
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.42, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.58),
		Color(1.0, 1.0, 1.0, 0.16),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var patch_tex: GradientTexture2D = GradientTexture2D.new()
	patch_tex.gradient = grad
	patch_tex.fill = GradientTexture2D.FILL_RADIAL
	patch_tex.fill_from = Vector2(0.5, 0.5)
	patch_tex.fill_to = Vector2(1.0, 0.5)
	patch_tex.width = 64
	patch_tex.height = 64

	_light_patch_mat = StandardMaterial3D.new()
	_light_patch_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_light_patch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_light_patch_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_light_patch_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_light_patch_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_light_patch_mat.albedo_texture = patch_tex
	_light_patch_mat.albedo_color = Color(0.52, 0.76, 0.80, 0.16)

	var init_positions: Array[Vector2] = [
		Vector2(-18.0, -14.0),
		Vector2(22.0, -11.0),
		Vector2(-14.0, 21.0),
		Vector2(24.0, 18.0),
	]
	var init_dirs: Array[Vector2] = [
		Vector2(0.86, 0.51).normalized(),
		Vector2(-0.78, 0.62).normalized(),
		Vector2(0.64, -0.77).normalized(),
		Vector2(-0.91, -0.41).normalized(),
	]

	_sil_roots.clear()
	_sil_parts.clear()
	_sil_dir = PackedVector2Array()
	_sil_dir.resize(SILHOUETTE_COUNT)

	for i: int in range(SILHOUETTE_COUNT):
		var root: Node3D = Node3D.new()
		root.name = "DepthSilhouette_%d" % i
		var start_xz: Vector2 = init_positions[i]
		var dir_v: Vector2 = init_dirs[i]
		_sil_dir[i] = dir_v
		root.position = Vector3(start_xz.x, _sil_base_y[i], start_xz.y)
		root.rotation.y = atan2(dir_v.x, dir_v.y)
		add_child(root)
		_sil_roots.append(root)

		for j: int in range(PARTS_PER_SILHOUETTE):
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.name = "Part_%d" % j
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.mesh = _mesh_oval
			mi.material_override = _shadow_mat
			root.add_child(mi)
			_sil_parts.append(mi)


func _compute_target_palette(level: int) -> void:
	var p: Dictionary = PALETTES[clampi(level, 1, LEVEL_COUNT) - 1]
	var fw: float = float(p["floor_w"])
	var bw: float = float(p["bg_w"])
	var fgw: float = float(p["fog_w"])
	var sw: float = float(p["sun_w"])

	_to_deep = _base_deep.lerp(p["deep"] as Color, fw)
	_to_shallow = _base_shallow.lerp(p["shallow"] as Color, fw)
	_to_caustic = _base_caustic.lerp(p["caustic"] as Color, fw)
	_to_bokeh = _base_bokeh.lerp(p["bokeh"] as Color, fw)
	_to_bg = _base_bg.lerp(p["bg"] as Color, bw)
	_to_fog = _base_fog.lerp(p["fog"] as Color, fgw)
	_to_sun = _base_sun.lerp(p["sun"] as Color, sw)
	_to_sil = p["silhouette"] as Color


func _apply_palette(t: float) -> void:
	var ease: float = _smoothstep(t)

	_cur_deep = _from_deep.lerp(_to_deep, ease)
	_cur_shallow = _from_shallow.lerp(_to_shallow, ease)
	_cur_caustic = _from_caustic.lerp(_to_caustic, ease)
	_cur_bokeh = _from_bokeh.lerp(_to_bokeh, ease)
	_cur_bg = _from_bg.lerp(_to_bg, ease)
	_cur_fog = _from_fog.lerp(_to_fog, ease)
	_cur_sun = _from_sun.lerp(_to_sun, ease)

	if _floor_mat != null:
		_floor_mat.set_shader_parameter(&"deep_color", _cur_deep)
		_floor_mat.set_shader_parameter(&"shallow_color", _cur_shallow)
		_floor_mat.set_shader_parameter(&"caustic_color", _cur_caustic)
		_floor_mat.set_shader_parameter(&"bokeh_color", _cur_bokeh)

	if _env != null:
		_env.background_color = _cur_bg
		_env.fog_light_color = _cur_fog

	if _sun != null and is_instance_valid(_sun):
		_sun.light_color = _cur_sun

	if _needs_shape_swap:
		if t < 0.5:
			_sil_alpha_mult = lerpf(_sil_fade_start, 0.0, _smoothstep(t * 2.0))
		else:
			if _applied_shape_level != _target_level:
				_apply_silhouette_shapes(_target_level)
			_sil_alpha_mult = _smoothstep((t - 0.5) * 2.0)
	else:
		_sil_alpha_mult = lerpf(_sil_fade_start, 1.0, ease)

	_apply_silhouette_material()


func _apply_silhouette_material() -> void:
	var use_target: bool = not _needs_shape_swap or _transition_t >= 0.5
	var base_col: Color = _to_sil if use_target else _from_sil
	if _applied_shape_level == LEVEL_COUNT:
		var shimmer: float = 0.90 + 0.10 * sin(_time * 1.4)
		_light_patch_mat.albedo_color = Color(
			base_col.r,
			base_col.g,
			base_col.b,
			clampf(base_col.a * _sil_alpha_mult * shimmer, 0.0, 1.0)
		)
	else:
		_shadow_mat.albedo_color = Color(
			base_col.r,
			base_col.g,
			base_col.b,
			clampf(base_col.a * _sil_alpha_mult, 0.0, 1.0)
		)


func _apply_silhouette_shapes(level: int) -> void:
	var clamped: int = clampi(level, 1, LEVEL_COUNT)
	_applied_shape_level = clamped
	var lvl_scale: float = SILHOUETTE_LEVEL_SCALES[clamped - 1]

	for i: int in range(SILHOUETTE_COUNT):
		var root: Node3D = _sil_roots[i]
		root.scale = Vector3.ONE * (lvl_scale * _sil_size_var[i])
		var base: int = i * PARTS_PER_SILHOUETTE
		var p0: MeshInstance3D = _sil_parts[base]
		var p1: MeshInstance3D = _sil_parts[base + 1]
		var p2: MeshInstance3D = _sil_parts[base + 2]
		var p3: MeshInstance3D = _sil_parts[base + 3]
		var p4: MeshInstance3D = _sil_parts[base + 4]

		match clamped:
			1:
				# Cushion-frond drifters hinting at Algengarten.
				_set_part(p0, _mesh_oval, _shadow_mat, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, Vector3(1.35, 0.30, 2.05))
				_set_part(p1, _mesh_oval, _shadow_mat, Vector3(-1.30, -0.05, -0.30), Vector3(0.0, 0.42, 0.0), Vector3(1.02, 0.22, 1.50))
				_set_part(p2, _mesh_oval, _shadow_mat, Vector3(1.30, -0.05, -0.30), Vector3(0.0, -0.42, 0.0), Vector3(1.02, 0.22, 1.50))
				_set_part(p3, _mesh_oval, _shadow_mat, Vector3(0.0, 0.02, 1.90), Vector3.ZERO, Vector3(0.80, 0.24, 0.92))
				_set_part(p4, _mesh_capsule, _shadow_mat, Vector3(0.0, -0.06, -2.20), Vector3(HALF_PI, 0.0, 0.0), Vector3(0.90, 1.30, 0.28))
			2:
				# Bell-lantern drifters hinting at Laternenriff.
				_set_part(p0, _mesh_oval, _shadow_mat, Vector3(0.0, 0.06, 0.55), Vector3.ZERO, Vector3(2.00, 0.34, 1.80))
				_set_part(p1, _mesh_ring, _shadow_mat, Vector3(0.0, 0.0, 0.55), Vector3.ZERO, Vector3(2.30, 0.26, 2.10))
				_set_part(p2, _mesh_capsule, _shadow_mat, Vector3(0.0, -0.08, -2.00), Vector3(HALF_PI, 0.0, 0.0), Vector3(0.66, 2.00, 0.24))
				_set_part(p3, _mesh_capsule, _shadow_mat, Vector3(-1.12, -0.08, -1.70), Vector3(HALF_PI, 0.24, 0.0), Vector3(0.52, 1.72, 0.22))
				_set_part(p4, _mesh_capsule, _shadow_mat, Vector3(1.12, -0.08, -1.70), Vector3(HALF_PI, -0.24, 0.0), Vector3(0.52, 1.72, 0.22))
			3:
				# Swept mantle-gliders hinting at Glutschlote.
				_set_part(p0, _mesh_oval, _shadow_mat, Vector3(0.0, 0.04, 0.20), Vector3.ZERO, Vector3(1.12, 0.28, 2.50))
				_set_part(p1, _mesh_oval, _shadow_mat, Vector3(-2.20, -0.02, -0.15), Vector3(0.0, 0.34, 0.0), Vector3(2.20, 0.18, 1.22))
				_set_part(p2, _mesh_oval, _shadow_mat, Vector3(2.20, -0.02, -0.15), Vector3(0.0, -0.34, 0.0), Vector3(2.20, 0.18, 1.22))
				_set_part(p3, _mesh_ring, _shadow_mat, Vector3(0.0, 0.08, 0.45), Vector3.ZERO, Vector3(1.32, 0.20, 1.60))
				_set_part(p4, _mesh_capsule, _shadow_mat, Vector3(0.0, -0.04, -2.90), Vector3(HALF_PI, 0.0, 0.0), Vector3(0.45, 2.10, 0.20))
			4:
				# Deep trench-baskers cruising far below the vents.
				_set_part(p0, _mesh_oval, _shadow_mat, Vector3(0.0, 0.04, 2.10), Vector3.ZERO, Vector3(1.60, 0.32, 1.42))
				_set_part(p1, _mesh_oval, _shadow_mat, Vector3(0.0, 0.06, 0.0), Vector3.ZERO, Vector3(1.82, 0.36, 2.20))
				_set_part(p2, _mesh_oval, _shadow_mat, Vector3(0.0, 0.0, -2.30), Vector3.ZERO, Vector3(1.20, 0.28, 1.60))
				_set_part(p3, _mesh_capsule, _shadow_mat, Vector3(-2.30, -0.06, 0.45), Vector3(HALF_PI, 0.78, 0.0), Vector3(0.92, 1.72, 0.20))
				_set_part(p4, _mesh_capsule, _shadow_mat, Vector3(2.30, -0.06, 0.45), Vector3(HALF_PI, -0.78, 0.0), Vector3(0.92, 1.72, 0.20))
			_:
				# Level 5: bright surface light patches dappled through breaking surf.
				_set_part(p0, _mesh_patch, _light_patch_mat, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.20, 0.0), Vector3(3.40, 1.0, 2.40))
				_set_part(p1, _mesh_patch, _light_patch_mat, Vector3(-1.80, 0.04, 1.10), Vector3(0.0, 0.55, 0.0), Vector3(2.50, 1.0, 1.30))
				_set_part(p2, _mesh_patch, _light_patch_mat, Vector3(1.90, -0.04, -0.90), Vector3(0.0, -0.45, 0.0), Vector3(2.60, 1.0, 1.40))
				_set_part(p3, _mesh_patch, _light_patch_mat, Vector3(0.70, 0.06, 1.80), Vector3(0.0, 0.85, 0.0), Vector3(1.80, 1.0, 1.50))
				_set_part(p4, _mesh_patch, _light_patch_mat, Vector3(-1.20, -0.06, -1.70), Vector3(0.0, -0.75, 0.0), Vector3(2.10, 1.0, 1.40))


func _update_silhouettes(dt: float, p_pos: Vector3) -> void:
	var lvl: int = maxi(1, _applied_shape_level)
	var lvl_scale: float = SILHOUETTE_LEVEL_SCALES[lvl - 1]
	var is_light_patch: bool = lvl == LEVEL_COUNT

	for i: int in range(SILHOUETTE_COUNT):
		var root: Node3D = _sil_roots[i]
		var phase: float = _sil_phase[i]
		var dir_v: Vector2 = _sil_dir[i]
		var heading: Vector2 = dir_v.rotated(sin(_time * 0.14 + phase) * 0.18)
		var spd: float = _sil_speed[i] * (0.72 if is_light_patch else 1.0)

		var pos: Vector3 = root.position
		pos.x += heading.x * spd * dt
		pos.z += heading.y * spd * dt
		pos.y = _sil_base_y[i] + sin(_time * 0.48 + phase) * 0.22

		var dx: float = pos.x - p_pos.x
		var dz: float = pos.z - p_pos.z
		var dist_sq: float = dx * dx + dz * dz
		if dist_sq > WRAP_DISTANCE_SQ:
			var inv_dist: float = 1.0 / sqrt(dist_sq)
			var nx: float = dx * inv_dist
			var nz: float = dz * inv_dist
			var side_jitter: float = sin(_time * 0.63 + phase * 1.7) * 0.28
			var wx: float = -nx - nz * side_jitter
			var wz: float = -nz + nx * side_jitter
			var w_len: float = sqrt(wx * wx + wz * wz)
			if w_len > 0.0001:
				wx /= w_len
				wz /= w_len
			else:
				wx = -nx
				wz = -nz
			pos.x = p_pos.x + wx * WRAP_SPAWN_RADIUS
			pos.z = p_pos.z + wz * WRAP_SPAWN_RADIUS

			# Steer wrapped silhouette gently across the player's neighborhood.
			var chord: float = sin(_time * 0.41 + phase * 2.3) * 0.30
			var ax: float = -wx - wz * chord
			var az: float = -wz + wx * chord
			var a_len: float = sqrt(ax * ax + az * az)
			if a_len > 0.0001:
				var new_dir: Vector2 = Vector2(ax / a_len, az / a_len)
				_sil_dir[i] = new_dir
				heading = new_dir

		root.position = pos

		var base_sc: float = lvl_scale * _sil_size_var[i]
		if is_light_patch:
			var wave_x: float = 1.0 + sin(_time * 0.85 + phase) * 0.07
			var wave_z: float = 1.0 + cos(_time * 0.72 + phase) * 0.07
			root.scale = Vector3(base_sc * wave_x, base_sc, base_sc * wave_z)
			root.rotation.x = 0.0
			root.rotation.y += dt * (0.06 if i % 2 == 0 else -0.05)
			root.rotation.z = 0.0
		else:
			var pulse: float = sin(_time * 0.95 + phase)
			var sway_xz: float = 1.0 + pulse * (0.055 if lvl == 2 else 0.025)
			var sway_z: float = 1.0 - pulse * (0.045 if lvl == 2 else 0.020)
			root.scale = Vector3(base_sc * sway_xz, base_sc, base_sc * sway_z)
			root.rotation.y = atan2(heading.x, heading.y)
			root.rotation.z = sin(_time * 0.55 + phase) * 0.05


static func _set_part(mi: MeshInstance3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3, sc: Vector3) -> void:
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = sc


static func _read_shader_color(mat: ShaderMaterial, param: StringName, fallback: Color) -> Color:
	var val: Variant = mat.get_shader_parameter(param)
	if val is Color:
		return val as Color
	return fallback


static func _palette_sil_color(level: int) -> Color:
	var p: Dictionary = PALETTES[clampi(level, 1, LEVEL_COUNT) - 1]
	return p["silhouette"] as Color


static func _smoothstep(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
