class_name StoryCutscene
extends Node3D

const VALID_CUTSCENES: PackedStringArray = ["meteor_intro", "landfall", "first_fire", "first_city", "space_launch"]

var _cutscene_id: String = "meteor_intro"
var _next_stage: int = GameState.Stage.CELL
var _time: float = 0.0
var _duration: float = 6.0
var _finished: bool = false

var _cam: Camera3D
var _prop_a: Node3D
var _prop_b: Node3D
var _prop_c: Node3D
var _dancers: Array[Node3D] = []
var _fire_light: OmniLight3D
var _accent_light: OmniLight3D
var _ambient_particles: CPUParticles3D
var _particle_tex: ImageTexture
var _card_tween: Tween

var _sway_items: Array[Dictionary] = []
var _drift_items: Array[Dictionary] = []
var _orbit_items: Array[Dictionary] = []
var _jump_items: Array[Dictionary] = []
var _spin_items: Array[Dictionary] = []

var _margin: MarginContainer
var _card: PanelContainer
var _card_style: StyleBoxFlat
var _title_lbl: Label
var _narration_lbl: Label
var _badge_lbl: Label
var _progress_bar: ProgressBar
var _skip_btn: Button
var _bot_row: HBoxContainer
var _last_orb_diam: float = 0.0


func _resolve_cutscene_id(cutscene_id: String) -> String:
	var clean: String = cutscene_id.strip_edges()
	if clean in VALID_CUTSCENES:
		return clean
	return "meteor_intro"


static func _landfall_ground_y(x: float, z: float) -> float:
	var sx: float = x if is_finite(x) else 0.0
	var sz: float = z if is_finite(z) else 0.0
	var y_max: float = -0.05
	# Beach ellipsoid: center (9.0, -1.65, 0.0), radii (14.0*1.15, 14.0*0.14, 14.0*1.05) = (16.1, 1.96, 14.7)
	var bdx: float = (sx - 9.0) / 16.1
	var bdz: float = sz / 14.7
	var b_rad_sq: float = 1.0 - (bdx * bdx + bdz * bdz)
	if b_rad_sq > 0.0:
		y_max = maxf(y_max, -1.65 + 1.96 * sqrt(b_rad_sq))
	# Grass hill ellipsoid: center (7.2, -0.55, -4.2), radii (7.5*1.4, 7.5*0.35, 7.5*1.2) = (10.5, 2.625, 9.0)
	var hdx: float = (sx - 7.2) / 10.5
	var hdz: float = (sz + 4.2) / 9.0
	var h_rad_sq: float = 1.0 - (hdx * hdx + hdz * hdz)
	if h_rad_sq > 0.0:
		y_max = maxf(y_max, -0.55 + 2.625 * sqrt(h_rad_sq))
	return y_max


func setup_cutscene(cutscene_id: String, next_stage: int) -> void:
	_cutscene_id = _resolve_cutscene_id(cutscene_id)
	_next_stage = next_stage if GameState.STAGE_NAMES.has(next_stage) else GameState.Stage.CELL


func _ready() -> void:
	_cutscene_id = _resolve_cutscene_id(_cutscene_id)
	if not is_finite(_duration) or _duration <= 0.0:
		_duration = 6.0
	TouchInput.set_gameplay_capture(false)
	_build_3d_scene()
	_build_ui()
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_relayout_ui()
	_play_card_entrance()
	AudioSynth.play_evolve()


func _exit_tree() -> void:
	if LayoutManager.layout_changed.is_connected(_on_layout_changed):
		LayoutManager.layout_changed.disconnect(_on_layout_changed)
	if _card_tween != null and is_instance_valid(_card_tween):
		_card_tween.kill()
		_card_tween = null
	if _ambient_particles != null and is_instance_valid(_ambient_particles):
		_ambient_particles.emitting = false
	_sway_items.clear()
	_drift_items.clear()
	_orbit_items.clear()
	_jump_items.clear()
	_spin_items.clear()
	_dancers.clear()
	_particle_tex = null


func _make_soft_dot_texture(size_px: int = 24) -> ImageTexture:
	var img: Image = Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var center: float = (float(size_px) - 1.0) * 0.5
	var inv_r: float = 1.0 / maxf(1.0, center)
	for y: int in range(size_px):
		for x: int in range(size_px):
			var dx: float = (float(x) - center) * inv_r
			var dy: float = (float(y) - center) * inv_r
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = pow(clampf(1.0 - d, 0.0, 1.0), 2.4)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _add_ambient_particles(pos: Vector3, extents: Vector3, dir: Vector3, color_a: Color, color_b: Color, amount: int = 34, quad_size: float = 0.16, speed_min: float = 0.25, speed_max: float = 0.85) -> void:
	_particle_tex = _make_soft_dot_texture(24)
	_ambient_particles = CPUParticles3D.new()
	_ambient_particles.position = pos
	_ambient_particles.amount = amount
	_ambient_particles.lifetime = 5.0
	_ambient_particles.preprocess = 3.0
	_ambient_particles.randomness = 0.65
	_ambient_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_ambient_particles.emission_box_extents = extents
	_ambient_particles.direction = dir
	_ambient_particles.spread = 42.0
	_ambient_particles.gravity = Vector3.ZERO
	_ambient_particles.initial_velocity_min = speed_min
	_ambient_particles.initial_velocity_max = speed_max
	_ambient_particles.scale_amount_min = 0.55
	_ambient_particles.scale_amount_max = 1.35

	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(quad_size, quad_size)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _particle_tex
	qm.material = mat
	_ambient_particles.mesh = qm

	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(color_a.r, color_a.g, color_a.b, 0.0))
	grad.add_point(0.25, Color(color_a.r, color_a.g, color_a.b, 0.78))
	grad.add_point(0.65, Color(color_b.r, color_b.g, color_b.b, 0.65))
	grad.set_color(grad.get_point_count() - 1, Color(color_b.r, color_b.g, color_b.b, 0.0))
	_ambient_particles.color_ramp = grad
	add_child(_ambient_particles)


func _register_sway(node: Node3D, speed: float = 1.4, amp_z: float = 0.08, amp_x: float = 0.04, phase: float = 0.0) -> void:
	if node == null or not is_instance_valid(node):
		return
	_sway_items.append({
		"node": node,
		"base_rot": node.rotation,
		"speed": speed,
		"amp_z": amp_z,
		"amp_x": amp_x,
		"phase": phase,
	})


func _register_drift(node: Node3D, amp: Vector3, speed: float = 0.8, phase: float = 0.0, rot_bob: float = 0.08) -> void:
	if node == null or not is_instance_valid(node):
		return
	_drift_items.append({
		"node": node,
		"base_pos": node.position,
		"base_rot": node.rotation,
		"amp": amp,
		"speed": speed,
		"phase": phase,
		"rot_bob": rot_bob,
	})


func _register_orbit(node: Node3D, center: Vector3, radius_x: float, radius_z: float, speed: float, phase: float, bob_y: float = 0.3, yaw_offset: float = 0.0) -> void:
	if node == null or not is_instance_valid(node):
		return
	_orbit_items.append({
		"node": node,
		"center": center,
		"rx": radius_x,
		"rz": radius_z,
		"speed": speed,
		"phase": phase,
		"bob_y": bob_y,
		"yaw_offset": yaw_offset,
	})


func _register_jump(node: Node3D, base_pos: Vector3, height: float, span_x: float, speed: float, phase: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	_jump_items.append({
		"node": node,
		"base_pos": base_pos,
		"height": height,
		"span_x": span_x,
		"speed": speed,
		"phase": phase,
	})


func _register_spin(node: Node3D, axis_speed: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	_spin_items.append({
		"node": node,
		"speed": axis_speed,
	})


func _add_starfield(count: int, spread_xy: float, z_min: float, z_max: float, min_r: float = 0.04, max_r: float = 0.11) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4041 + _cutscene_id.hash()
	var smat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.95, 0.98, 1.0), 0.1, 0.0, Color(0.95, 0.98, 1.0))
	for i: int in range(count):
		var star: MeshInstance3D = PartMeshFactory._sphere(rng.randf_range(min_r, max_r), smat)
		star.position = Vector3(
			rng.randf_range(-spread_xy, spread_xy),
			rng.randf_range(-spread_xy * 0.35, spread_xy * 0.75),
			rng.randf_range(z_min, z_max)
		)
		add_child(star)


func _make_comet_tail_material(color_head: Color, color_tip: Color, peak_alpha: float, cone_height: float) -> ShaderMaterial:
	var sh: Shader = Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, cull_back;

uniform vec4 color_head : source_color = vec4(1.0, 0.72, 0.30, 1.0);
uniform vec4 color_tip : source_color = vec4(0.95, 0.30, 0.14, 1.0);
uniform float peak_alpha : hint_range(0.0, 1.0) = 0.72;
uniform float cone_height = 4.4;

varying float v_t;
varying float v_ang;

void vertex() {
	// 0.0 at cone bottom/base (comet head), 1.0 at sharp trailing tip
	v_t = clamp((VERTEX.y + cone_height * 0.5) / cone_height, 0.0, 1.0);
	v_ang = UV.x;
}

void fragment() {
	// Soft grazing-angle fade so the cone never shows hard triangle silhouette edges
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float radial_soft = pow(clamp(ndotv, 0.0, 1.0), 1.5);

	// Bright core near the comet head fading smoothly to 0.0 at the sharp trailing tip
	float head_blend = smoothstep(0.0, 0.07, v_t);
	float tail_fade = pow(clamp(1.0 - v_t, 0.0, 1.0), 2.15);
	float shimmer = 0.86 + 0.14 * sin(v_t * 14.0 - TIME * 11.0 + v_ang * 18.84955);

	vec3 col = mix(color_head.rgb, color_tip.rgb, smoothstep(0.0, 0.82, v_t));
	ALBEDO = col * (1.15 + (1.0 - v_t) * 0.75);
	ALPHA = clamp(head_blend * tail_fade * radial_soft * peak_alpha * shimmer, 0.0, 1.0);
}
"""
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("color_head", color_head)
	mat.set_shader_parameter("color_tip", color_tip)
	mat.set_shader_parameter("peak_alpha", peak_alpha)
	mat.set_shader_parameter("cone_height", cone_height)
	return mat


func _make_comet_tail_cone(bottom_r: float, top_r: float, height: float, mat: ShaderMaterial) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var cm: CylinderMesh = CylinderMesh.new()
	cm.bottom_radius = bottom_r
	cm.top_radius = top_r
	cm.height = height
	cm.radial_segments = 28
	cm.rings = 8
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _add_nebula_backdrop() -> void:
	var nebula: MeshInstance3D = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(90.0, 52.0)
	nebula.mesh = quad
	nebula.position = Vector3(0.0, 2.0, -24.0)
	nebula.material_override = AssetLib.make_galaxy_material()
	add_child(nebula)


func _make_stylized_water(w: float, d: float) -> MeshInstance3D:
	var sea: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(w, d)
	pm.subdivide_width = 28
	pm.subdivide_depth = 28
	sea.mesh = pm
	var wm: ShaderMaterial = ShaderMaterial.new()
	wm.shader = load("res://src/shaders/stylized_water.gdshader")
	sea.material_override = wm
	return sea


func _apply_rim_to_model(node: Node, rim_val: float = 0.55, rim_tint_val: float = 0.72) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var surf_count: int = mi.mesh.get_surface_count()
			for s: int in range(surf_count):
				var base_mat: Material = mi.get_surface_override_material(s)
				if base_mat == null:
					base_mat = mi.mesh.surface_get_material(s)
				if base_mat is StandardMaterial3D:
					var dup: StandardMaterial3D = (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.rim_enabled = true
					dup.rim = rim_val
					dup.rim_tint = rim_tint_val
					mi.set_surface_override_material(s, dup)
	for child: Node in node.get_children():
		_apply_rim_to_model(child, rim_val, rim_tint_val)


static func _clamp_model_emission(root_node: Node, max_energy: float) -> void:
	if root_node == null or not is_instance_valid(root_node):
		return
	var safe_max: float = maxf(0.0, max_energy) if is_finite(max_energy) else 0.75
	if root_node is MeshInstance3D:
		var mi: MeshInstance3D = root_node as MeshInstance3D
		if mi.material_override is BaseMaterial3D:
			var ov_mat: BaseMaterial3D = mi.material_override as BaseMaterial3D
			if ov_mat.emission_enabled and ov_mat.emission_energy_multiplier > safe_max:
				var dup_ov: BaseMaterial3D = ov_mat.duplicate() as BaseMaterial3D
				dup_ov.emission_energy_multiplier = safe_max
				mi.material_override = dup_ov
		if mi.mesh != null:
			var surf_count: int = mi.mesh.get_surface_count()
			for s: int in range(surf_count):
				var surf_mat: Material = mi.get_surface_override_material(s)
				if surf_mat == null:
					surf_mat = mi.mesh.surface_get_material(s)
				if surf_mat is BaseMaterial3D:
					var bm: BaseMaterial3D = surf_mat as BaseMaterial3D
					if bm.emission_enabled and bm.emission_energy_multiplier > safe_max:
						var dup_bm: BaseMaterial3D = bm.duplicate() as BaseMaterial3D
						dup_bm.emission_energy_multiplier = safe_max
						mi.set_surface_override_material(s, dup_bm)
	for child: Node in root_node.get_children():
		_clamp_model_emission(child, safe_max)


func _spawn_prop(model_name: String, pos: Vector3, scale_val: float = 1.0, yaw: float = 0.0, tint: Color = Color(1.0, 1.0, 1.0)) -> Node3D:
	var inst: Node3D = AssetLib.spawn_model(model_name, scale_val, tint)
	if inst != null:
		inst.position = pos
		inst.rotation.y = yaw
		add_child(inst)
	return inst


func _build_3d_scene() -> void:
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.05, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.74, 0.88)
	env.ambient_light_energy = 0.48
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.glow_enabled = true
	env.glow_intensity = 0.14
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.38
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.14
	env.adjustment_brightness = 0.97
	env_node.environment = env
	add_child(env_node)

	_cam = Camera3D.new()
	add_child(_cam)
	_cam.look_at_from_position(Vector3(0.0, 2.8, 9.8), Vector3(0.0, 0.9, 0.0))
	_cam.current = true

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34.0, 28.0, 0.0)
	sun.light_energy = 0.92
	sun.light_color = Color(1.0, 0.95, 0.86)
	add_child(sun)

	match _resolve_cutscene_id(_cutscene_id):
		"meteor_intro":
			_add_nebula_backdrop()
			_add_starfield(65, 22.0, -20.0, -8.0)
			sun.light_energy = 0.42
			sun.light_color = Color(0.76, 0.88, 1.0)

			# Curved high-res primordial ocean planet horizon + cloud layer + glowing atmosphere
			var psph: SphereMesh = SphereMesh.new()
			psph.radius = 14.0
			psph.height = 28.0
			psph.radial_segments = 48
			psph.rings = 28
			var planet_ocean: MeshInstance3D = MeshInstance3D.new()
			planet_ocean.mesh = psph
			planet_ocean.material_override = AssetLib.make_planet_material(Color(0.84, 0.94, 1.0))
			planet_ocean.position = Vector3(0.0, -14.2, -1.5)
			planet_ocean.rotation_degrees = Vector3(68.0, 25.0, 0.0)
			add_child(planet_ocean)

			var csph: SphereMesh = SphereMesh.new()
			csph.radius = 14.22
			csph.height = 28.44
			csph.radial_segments = 40
			csph.rings = 22
			var clouds: MeshInstance3D = MeshInstance3D.new()
			clouds.mesh = csph
			clouds.material_override = AssetLib.make_clouds_material()
			clouds.position = planet_ocean.position
			clouds.rotation_degrees = Vector3(68.0, 25.0, 0.0)
			add_child(clouds)
			_register_spin(clouds, Vector3(0.0, 0.035, 0.0))

			var asph: SphereMesh = SphereMesh.new()
			asph.radius = 14.62
			asph.height = 29.24
			asph.radial_segments = 48
			asph.rings = 28
			var atmo: MeshInstance3D = MeshInstance3D.new()
			atmo.mesh = asph
			var am: ShaderMaterial = ShaderMaterial.new()
			am.shader = load("res://src/shaders/planet_atmosphere.gdshader")
			am.set_shader_parameter("intensity", 0.62)
			am.set_shader_parameter("atmosphere_color", Color(0.24, 0.68, 0.96, 0.72))
			atmo.material_override = am
			atmo.position = planet_ocean.position
			add_child(atmo)

			# Wave 1 Deep-Sea PBR silhouette framing (do NOT override PBR materials on deep_jellyfish / deep_leviathan)
			var jelly_a: Node3D = _spawn_prop("deep_jellyfish", Vector3(-3.8, 1.5, -3.2), 0.78, 0.4)
			_clamp_model_emission(jelly_a, 0.52)
			_register_drift(jelly_a, Vector3(0.35, 0.55, 0.15), 0.9, 0.0, 0.12)
			var jelly_b: Node3D = _spawn_prop("deep_jellyfish", Vector3(4.1, 2.2, -4.6), 0.62, -0.6)
			_clamp_model_emission(jelly_b, 0.52)
			_register_drift(jelly_b, Vector3(-0.3, 0.48, 0.12), 0.75, 2.1, 0.10)
			var jelly_c: Node3D = _spawn_prop("deep_jellyfish", Vector3(2.5, 0.25, -2.4), 0.42, 1.2)
			_clamp_model_emission(jelly_c, 0.52)
			_register_drift(jelly_c, Vector3(0.22, 0.36, 0.1), 1.1, 4.2, 0.14)

			var leviathan: Node3D = _spawn_prop("deep_leviathan", Vector3(-6.2, 0.45, -8.8), 1.35, 1.15)
			_register_drift(leviathan, Vector3(1.6, 0.28, 0.35), 0.32, 0.8, 0.05)

			for kp: Array in [
				[Vector3(-4.9, -1.25, -0.6), 1.05, 0.3, 0.0],
				[Vector3(-3.4, -1.35, -1.8), 0.88, 1.5, 1.4],
				[Vector3(4.6, -1.25, -0.8), 1.08, -0.7, 2.6],
				[Vector3(3.3, -1.4, -2.0), 0.82, 2.1, 3.8],
			]:
				var kelp: Node3D = _spawn_prop("kelp_cluster", kp[0] as Vector3, float(kp[1]), float(kp[2]))
				_register_sway(kelp, 1.35, 0.12, 0.05, float(kp[3]))

			_spawn_prop("thermal_vent", Vector3(-2.6, -0.95, -2.2), 0.82, 0.6)
			_spawn_prop("thermal_vent", Vector3(2.9, -0.95, -2.5), 0.74, -0.9)
			_spawn_prop("coral_fan", Vector3(-5.6, -1.1, 0.2), 0.95, 0.4)
			_spawn_prop("coral_fan", Vector3(5.5, -1.05, 0.1), 0.90, -0.5)

			var plankton_a: Node3D = _spawn_prop("micro_plankton", Vector3(-1.8, 1.2, -1.1), 0.75, 0.0)
			_clamp_model_emission(plankton_a, 0.55)
			_register_drift(plankton_a, Vector3(0.32, 0.26, 0.18), 1.25, 0.3, 0.22)
			var plankton_b: Node3D = _spawn_prop("micro_plankton", Vector3(1.9, 1.6, -1.5), 0.68, 1.7)
			_clamp_model_emission(plankton_b, 0.55)
			_register_drift(plankton_b, Vector3(-0.28, 0.30, 0.14), 1.05, 2.7, 0.20)

			_accent_light = OmniLight3D.new()
			_accent_light.light_color = Color(0.28, 0.90, 1.0)
			_accent_light.light_energy = 0.72
			_accent_light.omni_range = 12.0
			_accent_light.position = Vector3(0.0, 1.6, 1.2)
			add_child(_accent_light)

			_add_ambient_particles(Vector3(0.0, 0.4, -2.0), Vector3(7.0, 3.8, 4.0), Vector3(0.0, 1.0, 0.0), Color(0.45, 0.96, 1.0), Color(1.0, 0.92, 0.68), 42, 0.16, 0.22, 0.65)

			# Crystalline ice-fire comet + sculpted mineral core + glowing tail
			_prop_a = Node3D.new()
			_prop_a.position = Vector3(-7.0, 7.2, -3.5)
			add_child(_prop_a)
			var comet_rock: Node3D = AssetLib.spawn_model("sculpted_rock", 0.58, Color(0.65, 0.92, 1.0))
			if comet_rock != null:
				_apply_rim_to_model(comet_rock, 0.55, 0.72)
				_prop_a.add_child(comet_rock)
			var core: MeshInstance3D = PartMeshFactory._sphere(0.64, PartMeshFactory.make_solid_material(Color(0.62, 0.88, 1.0), 0.24, 0.18, Color(0.24, 0.68, 0.88)))
			_prop_a.add_child(core)
			var tail_outer: MeshInstance3D = _make_comet_tail_cone(
				0.84,
				0.02,
				4.4,
				_make_comet_tail_material(Color(1.0, 0.72, 0.30, 1.0), Color(0.96, 0.28, 0.12, 1.0), 0.72, 4.4)
			)
			tail_outer.position = Vector3(-1.38, 1.38, -0.35)
			tail_outer.rotation_degrees = Vector3(0.0, 0.0, 45.0)
			_prop_a.add_child(tail_outer)
			var tail_inner: MeshInstance3D = _make_comet_tail_cone(
				0.48,
				0.01,
				3.1,
				_make_comet_tail_material(Color(0.86, 0.99, 1.0, 1.0), Color(0.28, 0.84, 1.0, 1.0), 0.92, 3.1)
			)
			tail_inner.position = Vector3(-0.95, 0.95, -0.22)
			tail_inner.rotation_degrees = Vector3(0.0, 0.0, 45.0)
			_prop_a.add_child(tail_inner)

			var coma_mesh: SphereMesh = SphereMesh.new()
			coma_mesh.radius = 1.04
			coma_mesh.height = 2.08
			coma_mesh.radial_segments = 24
			coma_mesh.rings = 14
			var coma_mat: StandardMaterial3D = StandardMaterial3D.new()
			coma_mat.albedo_color = Color(0.42, 0.94, 1.0, 0.22)
			coma_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			coma_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			coma_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			coma_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			coma_mat.cull_mode = BaseMaterial3D.CULL_BACK
			var comet_halo: MeshInstance3D = MeshInstance3D.new()
			comet_halo.name = "MeteorCometHalo"
			comet_halo.mesh = coma_mesh
			comet_halo.material_override = coma_mat
			comet_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_prop_a.add_child(comet_halo)

			var sp_radii: Array[float] = [0.11, 0.09, 0.075, 0.06, 0.048]
			var sp_alphas: Array[float] = [0.82, 0.68, 0.54, 0.40, 0.28]
			var sp_offsets: Array[Vector2] = [
				Vector2(0.18, -0.14),
				Vector2(-0.22, 0.16),
				Vector2(0.28, 0.08),
				Vector2(-0.16, -0.22),
				Vector2(0.12, 0.20),
			]
			for si: int in range(5):
				var sp_mesh: SphereMesh = SphereMesh.new()
				sp_mesh.radius = sp_radii[si]
				sp_mesh.height = sp_radii[si] * 2.0
				sp_mesh.radial_segments = 12
				sp_mesh.rings = 8
				var sp_mat: StandardMaterial3D = StandardMaterial3D.new()
				sp_mat.albedo_color = Color(1.0, 0.78, 0.34, sp_alphas[si]) if (si % 2 == 0) else Color(0.46, 0.96, 1.0, sp_alphas[si])
				sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				sp_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
				var sp_node: MeshInstance3D = MeshInstance3D.new()
				sp_node.name = "MeteorSpark_%d" % si
				sp_node.mesh = sp_mesh
				sp_node.material_override = sp_mat
				var off: Vector2 = sp_offsets[si]
				sp_node.position = Vector3(
					-0.92 - float(si) * 0.56 + off.x,
					0.92 + float(si) * 0.56 + off.y,
					-0.22 - float(si) * 0.14
				)
				sp_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_prop_a.add_child(sp_node)
				_register_drift(sp_node, Vector3(0.10, 0.10, 0.04), 2.4 + float(si) * 0.45, float(si) * 1.1, 0.0)

			# Expanding splash shockwave ring on ocean impact
			_prop_c = MeshInstance3D.new()
			var ring_m: TorusMesh = TorusMesh.new()
			ring_m.inner_radius = 0.85
			ring_m.outer_radius = 1.15
			_prop_c.mesh = ring_m
			_prop_c.material_override = PartMeshFactory.make_solid_material(Color(0.65, 0.96, 1.0), 0.15, 0.0, Color(0.55, 0.95, 1.0))
			_prop_c.position = Vector3(0.0, -0.1, -0.5)
			_prop_c.scale = Vector3.ONE * 0.01
			add_child(_prop_c)

			# Awakening first cell
			_prop_b = PartMeshFactory.build_creature_actor(GameState.active_cell_dna)
			_prop_b.position = Vector3(0.0, 0.7, 0.5)
			_prop_b.scale = Vector3.ONE * 0.01
			add_child(_prop_b)

		"landfall":
			# Rich sunlit golden-azure sky + turquoise ocean + golden beach + Wave 1 flora & wildlife
			var l_sky: Sky = Sky.new()
			var l_sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
			l_sky_mat.sky_top_color = Color(0.14, 0.38, 0.72)
			l_sky_mat.sky_horizon_color = Color(0.58, 0.78, 0.86)
			l_sky_mat.ground_horizon_color = Color(0.22, 0.54, 0.68)
			l_sky_mat.ground_bottom_color = Color(0.06, 0.24, 0.44)
			l_sky.sky_material = l_sky_mat
			env.background_mode = Environment.BG_SKY
			env.sky = l_sky
			sun.light_energy = 0.80
			var sea: MeshInstance3D = _make_stylized_water(42.0, 32.0)
			var sea_mat: ShaderMaterial = sea.material_override as ShaderMaterial
			if sea_mat != null:
				sea_mat.set_shader_parameter("shallow_color", Color(0.10, 0.56, 0.72, 0.88))
				sea_mat.set_shader_parameter("deep_color", Color(0.03, 0.28, 0.54, 0.95))
				sea_mat.set_shader_parameter("foam_color", Color(0.72, 0.90, 0.96, 0.85))
			sea.position = Vector3(-11.0, -0.12, 0.0)
			add_child(sea)

			var beach: MeshInstance3D = PartMeshFactory._sphere(14.0, AssetLib.make_sand_material(0.28))
			beach.scale = Vector3(1.15, 0.14, 1.05)
			beach.position = Vector3(9.0, -1.65, 0.0)
			add_child(beach)

			var hill: MeshInstance3D = PartMeshFactory._sphere(7.5, AssetLib.make_grass_material(0.22))
			hill.scale = Vector3(1.4, 0.35, 1.2)
			hill.position = Vector3(7.2, -0.55, -4.2)
			add_child(hill)

			# Swaying palms framing the warm shoreline
			for pp: Array in [
				[2.8, -3.2, 1.08, 0.4, 0.0],
				[5.6, -2.1, 1.22, 1.8, 1.3],
				[0.2, -4.6, 0.98, 2.7, 2.4],
			]:
				var px: float = float(pp[0])
				var pz: float = float(pp[1])
				var palm: Node3D = _spawn_prop("palm_tree", Vector3(px, _landfall_ground_y(px, pz) - 0.12, pz), float(pp[2]), float(pp[3]))
				_register_sway(palm, 1.25, 0.05, 0.03, float(pp[4]))

			_spawn_prop("stone_arch", Vector3(2.0, _landfall_ground_y(2.0, -5.8) - 0.18, -5.8), 1.18, 0.32)
			_spawn_prop("creature_nest", Vector3(3.8, _landfall_ground_y(3.8, -0.55) - 0.02, -0.55), 0.98, -0.4)
			var nest_halo: MeshInstance3D = MeshInstance3D.new()
			nest_halo.name = "LandfallNestHalo"
			var nh_torus: TorusMesh = TorusMesh.new()
			nh_torus.inner_radius = 1.65
			nh_torus.outer_radius = 1.78
			nh_torus.rings = 36
			nh_torus.ring_segments = 10
			nest_halo.mesh = nh_torus
			var nh_mat: StandardMaterial3D = StandardMaterial3D.new()
			nh_mat.albedo_color = Color(0.32, 0.94, 0.80, 0.34)
			nh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			nh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			nh_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			nh_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			nh_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			nest_halo.material_override = nh_mat
			nest_halo.position = Vector3(3.8, _landfall_ground_y(3.8, -0.55) + 0.28, -0.55)
			nest_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(nest_halo)
			_register_spin(nest_halo, Vector3(0.0, 0.32, 0.0))
			_spawn_prop("stylized_tree", Vector3(7.4, _landfall_ground_y(7.4, -4.2) - 0.12, -4.2), 0.95, 0.9)
			_spawn_prop("berry_bush", Vector3(4.9, _landfall_ground_y(4.9, 1.3) - 0.04, 1.3), 0.95, 0.5)
			_spawn_prop("crystal_cluster", Vector3(1.6, _landfall_ground_y(1.6, 2.5) - 0.04, 2.5), 0.85, 0.6)
			_spawn_prop("sculpted_rock", Vector3(5.2, _landfall_ground_y(5.2, -4.8) - 0.12, -4.8), 1.15, 1.9)

			# Wave 1 flowers and ferns along the shore edge
			for fp: Array in [
				["flower_cluster", 2.6, 0.9, 0.92, 0.3],
				["flower_cluster", 4.7, -1.6, 0.95, 1.9],
				["flower_cluster", 1.1, -2.4, 0.88, 2.8],
				["fern_tuft", 3.2, 2.1, 1.0, 0.7],
				["fern_tuft", 6.0, -0.9, 1.05, 2.2],
				["fern_tuft", -0.3, -3.4, 0.92, 1.4],
			]:
				var fx: float = float(fp[1])
				var fz: float = float(fp[2])
				var flora: Node3D = _spawn_prop(str(fp[0]), Vector3(fx, _landfall_ground_y(fx, fz) - 0.02, fz), float(fp[3]), float(fp[4]))
				_register_sway(flora, 1.9, 0.06, 0.03, float(fp[4]))

			# Playful jumping fish arcing out of the turquoise sea
			var fish_a: Node3D = _spawn_prop("jumping_fish", Vector3(-4.2, -0.25, -1.8), 0.82, 0.4)
			_register_jump(fish_a, Vector3(-4.2, -0.25, -1.8), 1.45, 2.2, 1.25, 0.0)
			var fish_b: Node3D = _spawn_prop("jumping_fish", Vector3(-2.6, -0.25, 1.6), 0.70, 0.2)
			_register_jump(fish_b, Vector3(-2.6, -0.25, 1.6), 1.2, 1.8, 1.05, 2.4)

			# Soaring alien birds circling the coastal sky
			for bi: int in range(3):
				var bird: Node3D = _spawn_prop("alien_bird", Vector3(0.0, 4.2, -2.0), 0.85 - float(bi) * 0.08, 0.0)
				_register_orbit(bird, Vector3(0.8, 4.1 + float(bi) * 0.55, -2.5), 5.2 + float(bi) * 0.8, 3.4, 0.55 + float(bi) * 0.08, float(bi) * 2.1, 0.35, PI * 0.5)

			_add_ambient_particles(Vector3(1.5, 1.6, -1.5), Vector3(6.5, 2.2, 4.0), Vector3(0.4, 0.2, 0.0), Color(1.0, 0.98, 0.80), Color(0.75, 0.96, 1.0), 26, 0.12, 0.25, 0.6)

			_prop_a = PartMeshFactory.build_creature_actor(GameState.active_creature_dna)
			_prop_a.position = Vector3(-4.5, maxf(-0.02, _landfall_ground_y(-4.5, 0.6)), 0.6)
			_prop_a.rotation.y = PI * 0.5
			add_child(_prop_a)

			var wake_ring: MeshInstance3D = MeshInstance3D.new()
			wake_ring.name = "LandfallWakeRing"
			var wr_torus: TorusMesh = TorusMesh.new()
			wr_torus.inner_radius = 0.92
			wr_torus.outer_radius = 1.06
			wr_torus.rings = 32
			wr_torus.ring_segments = 10
			wake_ring.mesh = wr_torus
			var wr_mat: StandardMaterial3D = StandardMaterial3D.new()
			wr_mat.albedo_color = Color(0.62, 0.96, 1.0, 0.42)
			wr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			wr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			wr_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			wr_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			wr_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			wake_ring.material_override = wr_mat
			wake_ring.position = Vector3(0.0, 0.08, 0.0)
			wake_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_prop_a.add_child(wake_ring)
			_register_spin(wake_ring, Vector3(0.0, 0.55, 0.0))

			_prop_b = PartMeshFactory.build_creature_actor(GameState.active_creature_dna)
			_prop_b.position = Vector3(3.4, _landfall_ground_y(3.4, -0.5), -0.5)
			_prop_b.rotation.y = -PI * 0.55
			_prop_b.scale = Vector3.ONE * 0.9
			add_child(_prop_b)

		"first_fire":
			# Studio Ghibli-inspired deep twilight sapphire-to-teal night sky
			var f_sky: Sky = Sky.new()
			var f_sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
			f_sky_mat.sky_top_color = Color(0.03, 0.06, 0.16)
			f_sky_mat.sky_horizon_color = Color(0.14, 0.24, 0.36)
			f_sky_mat.ground_horizon_color = Color(0.08, 0.16, 0.24)
			f_sky_mat.ground_bottom_color = Color(0.03, 0.07, 0.12)
			f_sky.sky_material = f_sky_mat
			env.background_mode = Environment.BG_SKY
			env.sky = f_sky
			sun.light_energy = 0.34
			sun.light_color = Color(0.62, 0.78, 1.0)
			_add_starfield(130, 22.0, -20.0, -6.0, 0.025, 0.065)
			var ground: MeshInstance3D = PartMeshFactory._cylinder(16.0, 0.8, AssetLib.make_grass_material(0.22, Color(0.62, 0.78, 0.66)))
			ground.position.y = -0.4
			add_child(ground)

			# Ancient glowing monolith obelisk, carved totem & village huts in starlit clearing
			var mono: Node3D = _spawn_prop("monolith_obelisk", Vector3(0.0, 0.0, -6.0), 1.38, 0.0, Color(0.56, 0.78, 0.96))
			_clamp_model_emission(mono, 0.65)
			var mono_ring: MeshInstance3D = MeshInstance3D.new()
			mono_ring.name = "FirstFireMonolithRing"
			var mr_torus: TorusMesh = TorusMesh.new()
			mr_torus.inner_radius = 1.22
			mr_torus.outer_radius = 1.36
			mr_torus.rings = 32
			mr_torus.ring_segments = 12
			mono_ring.mesh = mr_torus
			mono_ring.position = Vector3(0.0, 0.14, -6.0)
			mono_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mr_mat: StandardMaterial3D = StandardMaterial3D.new()
			mr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mr_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mr_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			mr_mat.albedo_color = Color(0.30, 0.90, 1.0, 0.56)
			mono_ring.material_override = mr_mat
			add_child(mono_ring)
			_accent_light = OmniLight3D.new()
			_accent_light.light_color = Color(0.35, 0.86, 1.0)
			_accent_light.light_energy = 1.15
			_accent_light.omni_range = 10.0
			_accent_light.position = Vector3(0.0, 2.8, -4.8)
			add_child(_accent_light)

			_spawn_prop("tribal_hut", Vector3(-4.8, 0.0, -3.6), 0.95, 0.62)
			_spawn_prop("tribal_hut", Vector3(4.9, 0.0, -3.4), 0.92, -0.68)
			_spawn_prop("totem_carving", Vector3(-2.6, 0.0, -4.2), 1.08, 0.35)
			_spawn_prop("drying_rack", Vector3(3.6, 0.0, -1.6), 0.92, -0.85)
			_spawn_prop("sculpted_rock", Vector3(-4.6, 0.0, 1.2), 0.92, 0.95)
			_spawn_prop("mini_pine_cluster", Vector3(5.8, 0.0, -1.2), 0.95, 0.4)
			_spawn_prop("fern_tuft", Vector3(-3.3, 0.0, 2.1), 0.95, 1.2)
			_spawn_prop("flower_cluster", Vector3(2.8, 0.0, 2.3), 0.90, 0.5)
			_spawn_prop("crystal_cluster", Vector3(3.8, 0.0, 1.4), 0.72, 2.2)

			var banner_a: Node3D = _spawn_prop("tribal_banner", Vector3(-2.1, 0.0, -2.2), 1.05, 0.3, Color(0.86, 0.56, 0.36))
			_register_sway(banner_a, 1.8, 0.06, 0.03, 0.0)
			var banner_b: Node3D = _spawn_prop("tribal_banner", Vector3(2.2, 0.0, -2.2), 1.05, -0.3, Color(0.38, 0.80, 0.76))
			_register_sway(banner_b, 1.85, 0.06, 0.03, 1.7)
			var palm_f: Node3D = _spawn_prop("palm_tree", Vector3(-6.2, 0.0, -1.6), 1.0, 1.1)
			_register_sway(palm_f, 1.1, 0.04, 0.02, 0.6)

			# Wave 1 cauldron hearth + warm multi-layer flames + rising embers
			_spawn_prop("cauldron_hearth", Vector3(0.0, 0.0, 0.0), 1.18, 0.0)
			_prop_a = Node3D.new()
			add_child(_prop_a)
			var f1: MeshInstance3D = PartMeshFactory._cone(0.50, 1.55, PartMeshFactory.make_solid_material(Color(1.0, 0.48, 0.12), 0.15, 0.0, Color(1.0, 0.42, 0.08)))
			f1.position.y = 0.95
			_prop_a.add_child(f1)
			var f2: MeshInstance3D = PartMeshFactory._cone(0.28, 1.02, PartMeshFactory.make_solid_material(Color(1.0, 0.88, 0.32), 0.1, 0.0, Color(1.0, 0.85, 0.25)))
			f2.position.y = 0.72
			_prop_a.add_child(f2)

			_fire_light = OmniLight3D.new()
			_fire_light.light_color = Color(1.0, 0.65, 0.25)
			_fire_light.light_energy = 1.75
			_fire_light.omni_range = 14.0
			_fire_light.position = Vector3(0.0, 1.55, 0.0)
			add_child(_fire_light)

			var hearth_glow: MeshInstance3D = MeshInstance3D.new()
			hearth_glow.name = "FirstFireHearthGlow"
			var hg_plane: PlaneMesh = PlaneMesh.new()
			hg_plane.size = Vector2(5.6, 5.6)
			hearth_glow.mesh = hg_plane
			hearth_glow.position = Vector3(0.0, 0.03, 0.0)
			hearth_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var hg_grad: Gradient = Gradient.new()
			hg_grad.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
			hg_grad.colors = PackedColorArray([
				Color(1.0, 0.62, 0.18, 0.42),
				Color(1.0, 0.42, 0.10, 0.18),
				Color(0.85, 0.25, 0.05, 0.0),
			])
			var hg_tex: GradientTexture2D = GradientTexture2D.new()
			hg_tex.gradient = hg_grad
			hg_tex.width = 64
			hg_tex.height = 64
			hg_tex.fill = GradientTexture2D.FILL_RADIAL
			hg_tex.fill_from = Vector2(0.5, 0.5)
			hg_tex.fill_to = Vector2(1.0, 0.5)
			var hg_mat: StandardMaterial3D = StandardMaterial3D.new()
			hg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			hg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			hg_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			hg_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			hg_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			hg_mat.albedo_texture = hg_tex
			hg_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
			hearth_glow.material_override = hg_mat
			add_child(hearth_glow)

			_add_ambient_particles(Vector3(0.0, 1.4, 0.0), Vector3(1.1, 0.4, 1.1), Vector3(0.0, 1.0, 0.0), Color(1.0, 0.82, 0.32), Color(1.0, 0.38, 0.12), 38, 0.11, 0.45, 1.15)

			_dancers.clear()
			for i: int in range(3):
				var a: float = -0.4 + float(i) * 1.9
				var d: Node3D = PartMeshFactory.build_creature_actor(GameState.active_creature_dna)
				d.position = Vector3(cos(a) * 2.8, 0.0, sin(a) * 2.5)
				d.rotation.y = atan2(-d.position.x, -d.position.z)
				add_child(d)
				_dancers.append(d)

		"first_city":
			# Rich sunlit golden-azure sky matching landfall
			var c_sky: Sky = Sky.new()
			var c_sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
			c_sky_mat.sky_top_color = Color(0.14, 0.38, 0.72)
			c_sky_mat.sky_horizon_color = Color(0.58, 0.78, 0.86)
			c_sky_mat.ground_horizon_color = Color(0.22, 0.54, 0.68)
			c_sky_mat.ground_bottom_color = Color(0.06, 0.24, 0.44)
			c_sky.sky_material = c_sky_mat
			env.background_mode = Environment.BG_SKY
			env.sky = c_sky
			sun.light_energy = 0.78
			var ground_c: MeshInstance3D = PartMeshFactory._cylinder(18.0, 0.8, AssetLib.make_grass_material(0.22))
			ground_c.position.y = -0.4
			add_child(ground_c)
			var plaza: MeshInstance3D = MeshInstance3D.new()
			var plaza_mesh: CylinderMesh = CylinderMesh.new()
			plaza_mesh.top_radius = 5.8
			plaza_mesh.bottom_radius = 5.95
			plaza_mesh.height = 0.16
			plaza_mesh.radial_segments = 48
			plaza.mesh = plaza_mesh
			plaza.material_override = PartMeshFactory.make_solid_material(Color(0.32, 0.39, 0.46), 0.68, 0.06)
			plaza.position.y = 0.05
			add_child(plaza)
			var plaza_rim: MeshInstance3D = MeshInstance3D.new()
			var rim_mesh: TorusMesh = TorusMesh.new()
			rim_mesh.inner_radius = 5.66
			rim_mesh.outer_radius = 5.88
			rim_mesh.rings = 56
			rim_mesh.ring_segments = 12
			plaza_rim.mesh = rim_mesh
			var rim_mat: StandardMaterial3D = StandardMaterial3D.new()
			rim_mat.albedo_color = Color(0.86, 0.82, 0.56)
			rim_mat.roughness = 0.28
			rim_mat.metallic = 0.55
			rim_mat.emission_enabled = true
			rim_mat.emission = Color(0.46, 0.90, 0.84)
			rim_mat.emission_energy_multiplier = 0.42
			plaza_rim.material_override = rim_mat
			plaza_rim.position.y = 0.13
			plaza_rim.scale = Vector3(1.0, 0.35, 1.0)
			add_child(plaza_rim)

			var crest_ring: MeshInstance3D = MeshInstance3D.new()
			crest_ring.name = "FirstCityCrestRing"
			var cr_torus: TorusMesh = TorusMesh.new()
			cr_torus.inner_radius = 2.05
			cr_torus.outer_radius = 2.22
			cr_torus.rings = 48
			cr_torus.ring_segments = 12
			crest_ring.mesh = cr_torus
			crest_ring.position = Vector3(0.0, 0.135, 0.0)
			crest_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var cr_mat: StandardMaterial3D = StandardMaterial3D.new()
			cr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			cr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			cr_mat.albedo_color = Color(0.38, 0.90, 0.94, 0.56)
			cr_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			crest_ring.material_override = cr_mat
			add_child(crest_ring)

			var prom_mm: MultiMesh = MultiMesh.new()
			prom_mm.transform_format = MultiMesh.TRANSFORM_3D
			prom_mm.instance_count = 6
			var prom_box: BoxMesh = BoxMesh.new()
			prom_box.size = Vector3(0.14, 0.016, 3.2)
			var prom_mat: StandardMaterial3D = StandardMaterial3D.new()
			prom_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			prom_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			prom_mat.albedo_color = Color(0.54, 0.90, 0.88, 0.44)
			prom_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			prom_box.material = prom_mat
			prom_mm.mesh = prom_box
			for pi_p: int in range(6):
				var p_ang: float = float(pi_p) * TAU / 6.0 + PI / 6.0
				var p_pos: Vector3 = Vector3(sin(p_ang) * 3.85, 0.134, cos(p_ang) * 3.85)
				prom_mm.set_instance_transform(pi_p, Transform3D(Basis(Vector3.UP, p_ang), p_pos))
			var prom_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			prom_mmi.name = "FirstCityPromenade"
			prom_mmi.multimesh = prom_mm
			prom_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(prom_mmi)

			_prop_a = PartMeshFactory.build_creature_actor(GameState.building_dna)
			_prop_a.scale = Vector3.ONE * 1.45
			_prop_a.position = Vector3(0.0, -1.6, 0.0)
			_clamp_model_emission(_prop_a, 0.58)
			add_child(_prop_a)

			# PBR Blender city halls, civ houses, stone arch, mountain skyline & greenery
			var hall_l: Node3D = _spawn_prop("city_hall", Vector3(-3.9, 0.05, -2.0), 0.96, 0.45)
			_clamp_model_emission(hall_l, 0.55)
			var hall_r: Node3D = _spawn_prop("city_hall", Vector3(3.9, 0.05, -2.0), 0.96, -0.45)
			_clamp_model_emission(hall_r, 0.55)
			var house_1: Node3D = _spawn_prop("civ_house", Vector3(-5.8, 0.05, 0.6), 0.88, 0.72)
			_clamp_model_emission(house_1, 0.55)
			var house_2: Node3D = _spawn_prop("civ_house", Vector3(-2.8, 0.05, -4.4), 0.82, 0.25)
			_clamp_model_emission(house_2, 0.55)
			var house_3: Node3D = _spawn_prop("civ_house", Vector3(2.9, 0.05, -4.4), 0.82, -0.25)
			_clamp_model_emission(house_3, 0.55)
			var house_4: Node3D = _spawn_prop("civ_house", Vector3(5.6, 0.05, 0.8), 0.88, -0.72)
			_clamp_model_emission(house_4, 0.55)
			_spawn_prop("stone_arch", Vector3(0.0, 0.02, -5.8), 1.05, 0.0)
			_spawn_prop("mountain_peak", Vector3(-7.6, -0.2, -10.5), 1.35, 0.4)
			_spawn_prop("mountain_peak", Vector3(7.4, -0.2, -11.2), 1.50, -0.5)
			_spawn_prop("mini_pine_cluster", Vector3(-6.2, 0.02, -4.2), 0.95, 0.3)
			_spawn_prop("mini_pine_cluster", Vector3(6.2, 0.02, -4.0), 0.95, -0.4)
			_spawn_prop("flower_cluster", Vector3(-3.4, 0.06, 2.5), 0.92, 0.8)
			_spawn_prop("flower_cluster", Vector3(2.6, 0.06, 3.2), 0.86, 2.1)
			var park_l: Node3D = _spawn_prop("civ_park", Vector3(-2.6, 0.12, 2.2), 0.62, 0.4)
			_clamp_model_emission(park_l, 0.55)
			var park_r: Node3D = _spawn_prop("civ_park", Vector3(2.5, 0.12, 2.2), 0.62, -0.4)
			_clamp_model_emission(park_r, 0.55)
			var city_palm: Node3D = _spawn_prop("palm_tree", Vector3(7.45, 0.05, -0.95), 0.88, 2.45)
			_register_sway(city_palm, 1.15, 0.04, 0.02, 0.8)

			# Orbiting civ airships soaring gracefully above the rising metropolis
			var airship_a: Node3D = _spawn_prop("civ_airship", Vector3(-4.0, 4.4, -1.8), 0.92, 0.0)
			_register_orbit(airship_a, Vector3(0.0, 4.35, -1.8), 5.6, 3.2, 0.42, 0.4, 0.28, PI * 0.5)
			var airship_b: Node3D = _spawn_prop("civ_airship", Vector3(4.5, 5.1, -3.5), 0.68, 0.0)
			_register_orbit(airship_b, Vector3(0.0, 5.05, -3.2), 6.8, 3.8, -0.34, 3.1, 0.22, -PI * 0.5)

			for bi: int in range(2):
				var bird: Node3D = _spawn_prop("alien_bird", Vector3(0.0, 3.8, -1.0), 0.72, 0.0)
				_register_orbit(bird, Vector3(0.0, 3.8 + float(bi) * 0.5, -1.6), 4.6, 2.8, 0.72, float(bi) * 3.14, 0.25, PI * 0.5)

			_prop_b = PartMeshFactory.build_creature_actor(GameState.vehicle_dna)
			_prop_b.scale = Vector3.ONE * 0.55
			_prop_b.position = Vector3(4.35, 0.16, 0.0)
			add_child(_prop_b)

		"space_launch":
			# Space Launch / Galactic Core with Hero Spaceship, Orbital Station, Ringed Gas Giant & Asteroid Field
			_add_nebula_backdrop()
			_add_starfield(80, 24.0, -20.0, -6.0)
			var planet: MeshInstance3D = PartMeshFactory._sphere(5.5, AssetLib.make_planet_material())
			planet.position = Vector3(0.0, -5.6, -2.0)
			add_child(planet)
			var p_clouds: MeshInstance3D = PartMeshFactory._sphere(5.68, AssetLib.make_clouds_material())
			p_clouds.position = planet.position
			add_child(p_clouds)
			_register_spin(p_clouds, Vector3(0.0, 0.06, 0.0))
			var ams: ShaderMaterial = ShaderMaterial.new()
			ams.shader = load("res://src/shaders/planet_atmosphere.gdshader")
			var atmo_s: MeshInstance3D = PartMeshFactory._sphere(5.95, ams)
			atmo_s.material_override = ams
			atmo_s.position = planet.position
			add_child(atmo_s)

			# Wave 1 Ringed Gas Giant & Orbital Space Station framing the ascent
			var giant: Node3D = _spawn_prop("gas_giant_ring", Vector3(-6.2, 4.6, -11.5), 1.45, 0.45)
			if giant != null:
				giant.rotation.z = 0.28
				_register_spin(giant, Vector3(0.0, 0.08, 0.0))

			var station: Node3D = _spawn_prop("space_station", Vector3(4.6, 3.2, -5.4), 1.05, -0.5)
			_register_drift(station, Vector3(0.18, 0.26, 0.12), 0.65, 0.9, 0.04)
			_register_spin(station, Vector3(0.0, 0.22, 0.0))

			for ap: Array in [
				[Vector3(-4.4, 1.4, -3.8), 0.58, 0.4],
				[Vector3(-5.8, 2.8, -6.2), 0.46, 1.7],
				[Vector3(3.2, 0.9, -4.2), 0.42, 2.4],
				[Vector3(5.6, 1.9, -7.2), 0.64, 0.9],
				[Vector3(-2.6, 4.4, -7.8), 0.50, 3.1],
			]:
				var rock: Node3D = _spawn_prop("asteroid_rock", ap[0] as Vector3, float(ap[1]), float(ap[2]))
				_register_spin(rock, Vector3(0.16, 0.24, 0.10))
				_register_drift(rock, Vector3(0.10, 0.16, 0.05), 0.55, float(ap[2]), 0.0)

			_add_ambient_particles(Vector3(0.0, 2.4, -3.5), Vector3(8.5, 4.5, 4.5), Vector3(0.0, -1.0, 0.0), Color(0.55, 0.95, 1.0), Color(1.0, 0.92, 0.72), 46, 0.14, 0.35, 1.1)

			_prop_a = Node3D.new()
			_prop_a.position = Vector3(0.0, -0.4, 0.0)
			add_child(_prop_a)

			var hero_ship: Node3D = AssetLib.spawn_model("spaceship_hero", 1.15)
			if hero_ship != null:
				hero_ship.position = Vector3(0.0, 0.35, 0.0)
				_clamp_model_emission(hero_ship, 0.68)
				_prop_a.add_child(hero_ship)
			else:
				var fallback_ship: Node3D = PartMeshFactory.build_creature_actor(GameState.spaceship_dna)
				fallback_ship.scale = Vector3.ONE * 1.15
				_prop_a.add_child(fallback_ship)

			var escort_ship: Node3D = PartMeshFactory.build_creature_actor(GameState.spaceship_dna)
			escort_ship.scale = Vector3.ONE * 0.55
			escort_ship.position = Vector3(-2.65, -0.15, -1.2)
			_prop_a.add_child(escort_ship)

			var plume: MeshInstance3D = _make_comet_tail_cone(0.46, 0.04, 2.3, _make_comet_tail_material(Color(0.42, 0.96, 1.0, 0.92), Color(0.16, 0.56, 1.0, 0.85), 0.76, 2.3))
			plume.rotation_degrees.x = 180.0
			plume.position = Vector3(0.0, -1.1, 0.0)
			_prop_a.add_child(plume)

			var launch_halo: MeshInstance3D = MeshInstance3D.new()
			launch_halo.name = "SpaceLaunchDriveHalo"
			var lh_torus: TorusMesh = TorusMesh.new()
			lh_torus.inner_radius = 1.08
			lh_torus.outer_radius = 1.24
			lh_torus.rings = 36
			lh_torus.ring_segments = 12
			launch_halo.mesh = lh_torus
			launch_halo.position = Vector3(0.0, -0.05, 0.0)
			launch_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var lh_mat: StandardMaterial3D = StandardMaterial3D.new()
			lh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			lh_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			lh_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			lh_mat.albedo_color = Color(0.32, 0.95, 1.0, 0.68)
			launch_halo.material_override = lh_mat
			_prop_a.add_child(launch_halo)
			_register_spin(launch_halo, Vector3(0.0, 1.4, 0.0))

			var warp_ring: MeshInstance3D = MeshInstance3D.new()
			warp_ring.name = "SpaceLaunchWarpRing"
			var sw_torus: TorusMesh = TorusMesh.new()
			sw_torus.inner_radius = 1.68
			sw_torus.outer_radius = 1.84
			sw_torus.rings = 48
			sw_torus.ring_segments = 10
			warp_ring.mesh = sw_torus
			var sw_mat: StandardMaterial3D = StandardMaterial3D.new()
			sw_mat.albedo_color = Color(0.32, 0.96, 1.0, 0.34)
			sw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sw_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			sw_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			sw_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			warp_ring.material_override = sw_mat
			warp_ring.position = Vector3(0.0, -0.52, 0.0)
			warp_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_prop_a.add_child(warp_ring)
			_register_spin(warp_ring, Vector3(0.0, -0.9, 0.0))

			var sl_radii: Array[float] = [0.12, 0.09, 0.065]
			var sl_alphas: Array[float] = [0.78, 0.56, 0.36]
			var sl_offsets: Array[Vector2] = [Vector2(0.28, 0.16), Vector2(-0.32, -0.14), Vector2(0.18, -0.26)]
			for si: int in range(3):
				var sp_mesh: SphereMesh = SphereMesh.new()
				sp_mesh.radius = sl_radii[si]
				sp_mesh.height = sl_radii[si] * 2.0
				sp_mesh.radial_segments = 12
				sp_mesh.rings = 8
				var sp_mat: StandardMaterial3D = StandardMaterial3D.new()
				sp_mat.albedo_color = Color(0.46, 0.96, 1.0, sl_alphas[si])
				sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				sp_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
				var sp_n: MeshInstance3D = MeshInstance3D.new()
				sp_n.name = "SpaceLaunchSpark_%d" % si
				sp_n.mesh = sp_mesh
				sp_n.material_override = sp_mat
				var off: Vector2 = sl_offsets[si]
				sp_n.position = Vector3(off.x, -0.85 - float(si) * 0.48, off.y)
				sp_n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_prop_a.add_child(sp_n)
				_register_drift(sp_n, Vector3(0.08, 0.14, 0.08), 2.2 + float(si) * 0.5, float(si) * 1.4, 0.0)

			_accent_light = OmniLight3D.new()
			_accent_light.light_color = Color(0.30, 0.92, 1.0)
			_accent_light.light_energy = 1.15
			_accent_light.omni_range = 10.0
			_accent_light.position = Vector3(0.0, -1.0, 0.0)
			_prop_a.add_child(_accent_light)


func _attach_glass_sheen(panel: PanelContainer, corner_r: float, sheen_alpha: float = 0.048, rim_alpha: float = 0.24) -> void:
	if panel == null or not is_instance_valid(panel):
		return
	var sheen_sb: StyleBoxFlat = StyleBoxFlat.new()
	sheen_sb.bg_color = Color(0.68, 0.95, 1.0, sheen_alpha)
	var top_r: int = maxi(4, int(corner_r) - 2)
	sheen_sb.corner_radius_top_left = top_r
	sheen_sb.corner_radius_top_right = top_r
	sheen_sb.border_blend = true
	sheen_sb.corner_detail = 12
	sheen_sb.anti_aliasing = true
	sheen_sb.anti_aliasing_size = 1.2
	panel.draw.connect(func() -> void:
		if not is_instance_valid(panel):
			return
		var sz: Vector2 = panel.size
		if sz.x <= corner_r * 2.0 + 6.0 or sz.y < 18.0:
			return
		var band_h: float = clampf(sz.y * 0.36, 10.0, 96.0)
		var bot_r: int = maxi(4, mini(top_r, int(band_h * 0.45)))
		sheen_sb.corner_radius_bottom_left = bot_r
		sheen_sb.corner_radius_bottom_right = bot_r
		panel.draw_style_box(sheen_sb, Rect2(Vector2(2.0, 2.0), Vector2(sz.x - 4.0, band_h)))

		var x0: float = corner_r + 2.0
		var x1: float = sz.x - corner_r - 2.0
		var span: float = x1 - x0
		if span > 16.0:
			var y: float = 1.5
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(x0, y),
				Vector2(x0 + span * 0.22, y),
				Vector2(x0 + span * 0.50, y),
				Vector2(x0 + span * 0.78, y),
				Vector2(x1, y),
			])
			var cols: PackedColorArray = PackedColorArray([
				Color(0.56, 0.96, 1.0, 0.0),
				Color(0.68, 0.98, 1.0, rim_alpha * 0.72),
				Color(0.92, 1.0, 1.0, rim_alpha),
				Color(0.68, 0.98, 1.0, rim_alpha * 0.72),
				Color(0.56, 0.96, 1.0, 0.0),
			])
			panel.draw_polyline_colors(pts, cols, 1.5, true)
	)


func _build_ui() -> void:
	var canvas: CanvasLayer = CanvasLayer.new()
	canvas.layer = 30
	add_child(canvas)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(_margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_theme_constant_override("separation", 10)
	_margin.add_child(vbox)

	_card = PanelContainer.new()
	_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_card_style = UITheme.make_panel_style(Color(0.032, 0.099, 0.119, 0.90), Color(0.56, 0.84, 0.94, 0.34), 22, 1)
	_card_style.border_blend = true
	_card_style.corner_detail = 12
	_card_style.anti_aliasing = true
	_card_style.anti_aliasing_size = 1.2
	_card_style.shadow_color = Color(0.008, 0.066, 0.079, 0.56)
	_card_style.shadow_size = 16
	_card_style.shadow_offset = Vector2(0.0, 6.0)
	_card_style.content_margin_left = 18
	_card_style.content_margin_right = 18
	_card_style.content_margin_top = 14
	# Keep bottom padding tall enough to enclose the "Weiter" OrbLabel pill (19px below the orb rect)
	_card_style.content_margin_bottom = 30
	_card.add_theme_stylebox_override("panel", _card_style)
	_attach_glass_sheen(_card, 22.0, 0.048, 0.24)
	vbox.add_child(_card)

	var cv: VBoxContainer = VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	_card.add_child(cv)

	var story: Dictionary = _get_story_copy()
	var hdr_row: HFlowContainer = HFlowContainer.new()
	hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_theme_constant_override("h_separation", 10)
	hdr_row.add_theme_constant_override("v_separation", 6)
	cv.add_child(hdr_row)

	var title_group: HBoxContainer = HBoxContainer.new()
	title_group.name = "ChapterTitleGroup"
	title_group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_group.add_theme_constant_override("separation", 8)
	hdr_row.add_child(title_group)

	var ch_ic_tex: Texture2D = AssetLib.icon(str(story.get("icon", "planet")), 24)
	if ch_ic_tex != null:
		var ch_ic: TextureRect = TextureRect.new()
		ch_ic.name = "ChapterIcon"
		ch_ic.texture = ch_ic_tex
		ch_ic.custom_minimum_size = Vector2(24.0, 24.0)
		ch_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ch_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ch_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ch_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_group.add_child(ch_ic)

	_title_lbl = Label.new()
	_title_lbl.text = str(story["title"])
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.custom_minimum_size = Vector2(190.0, 0.0)
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", Color(0.96, 0.88, 0.62))
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.01, 0.04, 0.10, 0.72))
	_title_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	title_group.add_child(_title_lbl)

	var badge_color: Color = story["badge_color"] as Color
	var badge_pill: PanelContainer = PanelContainer.new()
	badge_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var badge_style: StyleBoxFlat = UITheme.make_panel_style(Color(badge_color.r * 0.22, badge_color.g * 0.22, badge_color.b * 0.22, 0.88), Color(badge_color.r, badge_color.g, badge_color.b, 0.50), 12, 1)
	badge_style.border_blend = true
	badge_style.corner_detail = 12
	badge_style.anti_aliasing = true
	badge_style.anti_aliasing_size = 1.2
	badge_style.content_margin_left = 10
	badge_style.content_margin_right = 10
	badge_style.content_margin_top = 4
	badge_style.content_margin_bottom = 4
	badge_style.shadow_color = Color(0.01, 0.06, 0.14, 0.36)
	badge_style.shadow_size = 6
	badge_style.shadow_offset = Vector2(0.0, 2.0)
	badge_pill.add_theme_stylebox_override("panel", badge_style)
	hdr_row.add_child(badge_pill)

	var badge_row: HBoxContainer = HBoxContainer.new()
	badge_row.name = "BadgeRow"
	badge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	badge_row.add_theme_constant_override("separation", 6)
	badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_pill.add_child(badge_row)

	var badge_ic_tex: Texture2D = AssetLib.icon(str(story.get("badge_icon", "star")), 16)
	if badge_ic_tex != null:
		var badge_ic: TextureRect = TextureRect.new()
		badge_ic.name = "BadgeIcon"
		badge_ic.texture = badge_ic_tex
		badge_ic.custom_minimum_size = Vector2(16.0, 16.0)
		badge_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_row.add_child(badge_ic)

	_badge_lbl = Label.new()
	_badge_lbl.text = str(story["badge"])
	_badge_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_badge_lbl.add_theme_font_override("font", UITheme.get_ui_font(650))
	_badge_lbl.add_theme_font_size_override("font_size", 13)
	_badge_lbl.add_theme_color_override("font_color", Color.WHITE)
	badge_row.add_child(_badge_lbl)

	# Luminous Aqua-Mint Ocean-Glass hairline divider (matches MainMenu, Gloopedia & Timeline)
	var hdr_div: ColorRect = ColorRect.new()
	hdr_div.custom_minimum_size = Vector2(0.0, 2.0)
	hdr_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_div.color = Color(0.36, 0.95, 0.88, 0.30)
	hdr_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(hdr_div)

	_narration_lbl = Label.new()
	_narration_lbl.text = str(story["body"])
	_narration_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_narration_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_narration_lbl.add_theme_font_override("font", UITheme.get_ui_font(650))
	_narration_lbl.add_theme_font_size_override("font_size", 15)
	_narration_lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	cv.add_child(_narration_lbl)

	_bot_row = HBoxContainer.new()
	_bot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bot_row.add_theme_constant_override("separation", 12)
	cv.add_child(_bot_row)

	_progress_bar = ProgressBar.new()
	_progress_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_progress_bar.custom_minimum_size = Vector2(0.0, 12.0)
	_progress_bar.max_value = 100.0
	_progress_bar.show_percentage = false
	var pb_bg: StyleBoxFlat = StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.024, 0.088, 0.106, 0.92)
	pb_bg.border_color = Color(0.46, 0.80, 0.96, 0.24)
	pb_bg.set_border_width_all(1)
	pb_bg.border_blend = true
	pb_bg.set_corner_radius_all(6)
	pb_bg.corner_detail = 8
	pb_bg.anti_aliasing = true
	pb_bg.anti_aliasing_size = 1.0
	var pb_fill: StyleBoxFlat = StyleBoxFlat.new()
	pb_fill.bg_color = Color(0.36, 0.95, 0.88, 0.96)
	pb_fill.border_color = Color(0.76, 1.0, 0.97, 0.55)
	pb_fill.border_width_top = 1
	pb_fill.border_blend = true
	pb_fill.set_corner_radius_all(6)
	pb_fill.corner_detail = 8
	pb_fill.anti_aliasing = true
	pb_fill.anti_aliasing_size = 1.0
	_progress_bar.add_theme_stylebox_override("background", pb_bg)
	_progress_bar.add_theme_stylebox_override("fill", pb_fill)
	_bot_row.add_child(_progress_bar)

	_rebuild_skip_orb()


func _rebuild_skip_orb() -> void:
	if _bot_row == null or not is_instance_valid(_bot_row):
		return
	var orb_d: float = UITheme.get_orb_diameter(54.0)
	if _skip_btn != null and is_instance_valid(_skip_btn) and absf(orb_d - _last_orb_diam) < 0.5:
		return
	_last_orb_diam = orb_d
	if _skip_btn != null and is_instance_valid(_skip_btn):
		if _skip_btn.get_parent() == _bot_row:
			_bot_row.remove_child(_skip_btn)
		_skip_btn.queue_free()
	_skip_btn = UITheme.make_action_orb("play", "Weiter", UITheme.ACCENT_GREEN, orb_d)
	_skip_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skip_btn.tooltip_text = "Kapitel fortsetzen"
	_skip_btn.disabled = _finished
	_skip_btn.pressed.connect(_finish_cutscene)
	_bot_row.add_child(_skip_btn)


func _play_card_entrance() -> void:
	if _card == null or not is_instance_valid(_card) or not is_inside_tree():
		return
	if _card_tween != null and is_instance_valid(_card_tween):
		_card_tween.kill()
	_card.pivot_offset = _card.size * 0.5
	_card.scale = Vector2(0.94, 0.94)
	_card.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_card_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_card_tween.tween_property(_card, "scale", Vector2.ONE, 0.26)
	_card_tween.tween_property(_card, "modulate:a", 1.0, 0.24)


func _on_layout_changed(_info: Dictionary) -> void:
	if _finished:
		return
	_relayout_ui()


func _relayout_ui() -> void:
	if _margin == null or not is_instance_valid(_margin) or _card == null or not is_instance_valid(_card):
		return
	var narrow: bool = LayoutManager.is_narrow_phone()
	var pad: int = 12 if narrow else 22
	LayoutManager.apply_safe_margins(_margin, pad)
	var safe_w: float = LayoutManager.get_safe_modal_size(Vector2(760.0, 9999.0), float(pad)).x
	var card_pad_h: float = 14.0 if narrow else 18.0
	if _card_style != null:
		_card_style.content_margin_left = card_pad_h
		_card_style.content_margin_right = card_pad_h
		_card_style.content_margin_top = 12.0 if narrow else 14.0
		_card_style.content_margin_bottom = 30.0
	_card.custom_minimum_size = Vector2(safe_w, 0.0)
	_card.size.x = safe_w
	var inner_w: float = maxf(180.0, safe_w - card_pad_h * 2.0)
	if _title_lbl != null and is_instance_valid(_title_lbl):
		_title_lbl.custom_minimum_size = Vector2(minf(250.0, maxf(140.0, inner_w - 32.0)), 0.0)
		_title_lbl.add_theme_font_size_override("font_size", 18 if narrow else 22)
	if _badge_lbl != null and is_instance_valid(_badge_lbl):
		_badge_lbl.add_theme_font_size_override("font_size", 11 if narrow else 13)
		_badge_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if narrow else TextServer.AUTOWRAP_OFF
		_badge_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_SHRINK_CENTER
		_badge_lbl.custom_minimum_size = Vector2(minf(inner_w - 50.0, 238.0), 0.0) if narrow else Vector2.ZERO
	if _narration_lbl != null and is_instance_valid(_narration_lbl):
		_narration_lbl.custom_minimum_size = Vector2(inner_w, 0.0)
		_narration_lbl.add_theme_font_size_override("font_size", 14 if narrow else 16)
	_rebuild_skip_orb()
	_card.queue_redraw()


func _trait_accent(tc: int) -> Color:
	match tc:
		GameState.TraitColor.RED:
			return UITheme.ACCENT_RED
		GameState.TraitColor.GREEN:
			return UITheme.ACCENT_GREEN
		_:
			return UITheme.ACCENT_BLUE


func _trait_icon_name(tc: int) -> String:
	match tc:
		GameState.TraitColor.RED:
			return "combat"
		GameState.TraitColor.GREEN:
			return "leaf"
		_:
			return "gold"


func _get_story_copy() -> Dictionary:
	match _resolve_cutscene_id(_cutscene_id):
		"landfall":
			var ct: int = int(GameState.consequence_history.get("cell", GameState.TraitColor.BLUE))
			return {
				"icon": "leaf",
				"badge_icon": _trait_icon_name(ct),
				"title": "KAPITEL 2: DER LANDGANG",
				"body": "Deine Spezies '%s' hat kräftige Gliedmaßen entwickelt und betritt erstmals die sonnenwarmen Küsten von %s! Eine lebendige Insel voller fremder Arten, Fossilien und Geheimnisse liegt vor dir." % [GameState.species_name, GameState.planet_name],
				"badge": "Konsequenz (Zelle): " + GameState.get_trait_label(ct),
				"badge_color": _trait_accent(ct),
			}
		"first_fire":
			var crt: int = int(GameState.consequence_history.get("creature", GameState.TraitColor.BLUE))
			return {
				"icon": "campfire",
				"badge_icon": _trait_icon_name(crt),
				"title": "KAPITEL 3: DAS ERSTE FEUER",
				"body": "Unter funkelnden Sternen entzündet '%s' das erste wärmende Lagerfeuer am alten Weckstein. Werkzeuge, Rhythmus und Zusammenhalt formen aus deiner Herde einen stolzen Stamm!" % GameState.species_name,
				"badge": "Konsequenz (Kreatur): " + GameState.get_trait_label(crt),
				"badge_color": _trait_accent(crt),
			}
		"first_city":
			var trt: int = int(GameState.consequence_history.get("tribal", GameState.TraitColor.BLUE))
			return {
				"icon": "city",
				"badge_icon": _trait_icon_name(trt),
				"title": "KAPITEL 4: DIE ERSTE STADT",
				"body": "Alle fünf Stämme blicken ehrfürchtig zu deinem Totempfahl auf. Aus Hütten erheben sich leuchtende Plätze, Rathäuser und Fabriken – das Zeitalter der Zivilisation auf %s beginnt!" % GameState.planet_name,
				"badge": "Konsequenz (Stamm): " + GameState.get_trait_label(trt),
				"badge_color": _trait_accent(trt),
			}
		"space_launch":
			var arch: Dictionary = GameState.get_archetype_info(GameState.get_current_archetype())
			return {
				"icon": "galaxy",
				"badge_icon": str(arch.get("icon", "star")),
				"title": "KAPITEL 5: AUFBRUCH ZU DEN STERNEN",
				"body": "Ganz %s ist unter einem Banner vereint! Dein Raumschiff durchstößt die Wolkendecke und steigt empor in eine unendliche Galaxie voller Imperien, Wurmlöcher und kosmischer Wunder." % GameState.planet_name,
				"badge": "Archetyp: %s – %s" % [str(arch.get("name", "Wanderer")), str(arch.get("superpower_name", "Heimkehr"))],
				"badge_color": UITheme.ACCENT_PURPLE,
			}
		"meteor_intro", _:
			var is_carn: bool = GameState.starter_diet == "carnivore"
			return {
				"icon": "planet",
				"badge_icon": "meat" if is_carn else "leaf",
				"title": "KAPITEL 1: DER METEOR",
				"body": "Ein kristalliner Komet durchbricht die Atmosphäre von %s und versinkt funkelnd im Urozean. Aus seinen Tiefen erwacht deine erste Zelle '%s' – ein kleiner Funke Leben, bereit zu wachsen und zu überleben!" % [GameState.planet_name, GameState.species_name],
				"badge": "Start-Ernährung: %s" % ("Fleischfresser (Rot)" if is_carn else "Pflanzenfresser (Grün)"),
				"badge_color": UITheme.ACCENT_RED if is_carn else UITheme.ACCENT_GREEN,
			}


func _process(delta: float) -> void:
	if _finished:
		return
	if not is_finite(delta) or delta <= 0.0:
		return
	var safe_duration: float = _duration if (is_finite(_duration) and _duration > 0.0) else 6.0
	if not is_finite(_time) or _time < 0.0:
		_time = 0.0
	var prev_time: float = _time
	_time = minf(_time + delta, safe_duration)
	var eff_delta: float = _time - prev_time
	var prog: float = clampf(_time / safe_duration, 0.0, 1.0)
	if _progress_bar != null and is_instance_valid(_progress_bar):
		_progress_bar.value = prog * 100.0

	# Gentle cinematic camera push-in
	if _cam != null and is_instance_valid(_cam):
		_cam.position = Vector3(sin(_time * 0.35) * 0.48, 2.8 - prog * 0.35, 9.8 - prog * 1.45)
		if _cam.is_inside_tree():
			_cam.look_at(Vector3(0.0, 0.9, 0.0))

	# Gentle ambient motion: swaying kelp/palms/banners/flora
	for item: Dictionary in _sway_items:
		var node: Node3D = item["node"] as Node3D
		if node != null and is_instance_valid(node):
			var br: Vector3 = item["base_rot"] as Vector3
			var sp: float = float(item["speed"])
			var ph: float = float(item["phase"])
			node.rotation = Vector3(
				br.x + cos(_time * sp * 0.8 + ph) * float(item["amp_x"]),
				br.y,
				br.z + sin(_time * sp + ph) * float(item["amp_z"])
			)

	# Drifting deep-sea jellyfish, leviathan, plankton & orbital station
	for item: Dictionary in _drift_items:
		var node: Node3D = item["node"] as Node3D
		if node != null and is_instance_valid(node):
			var bp: Vector3 = item["base_pos"] as Vector3
			var br: Vector3 = item["base_rot"] as Vector3
			var amp: Vector3 = item["amp"] as Vector3
			var sp: float = float(item["speed"])
			var ph: float = float(item["phase"])
			var rb: float = float(item["rot_bob"])
			node.position = bp + Vector3(
				sin(_time * sp * 0.72 + ph) * amp.x,
				sin(_time * sp + ph) * amp.y,
				cos(_time * sp * 0.55 + ph) * amp.z
			)
			node.rotation = Vector3(
				br.x + sin(_time * sp + ph) * rb * 0.6,
				br.y,
				br.z + cos(_time * sp * 0.85 + ph) * rb
			)

	# Orbiting alien birds & civ airships
	for item: Dictionary in _orbit_items:
		var node: Node3D = item["node"] as Node3D
		if node != null and is_instance_valid(node):
			var c: Vector3 = item["center"] as Vector3
			var rx: float = float(item["rx"])
			var rz: float = float(item["rz"])
			var sp: float = float(item["speed"])
			var a: float = _time * sp + float(item["phase"])
			node.position = Vector3(
				c.x + cos(a) * rx,
				c.y + sin(a * 2.0) * float(item["bob_y"]),
				c.z + sin(a) * rz
			)
			var dx: float = -sin(a) * rx * sp
			var dz: float = cos(a) * rz * sp
			node.rotation.y = atan2(dx, dz) + float(item["yaw_offset"])
			node.rotation.z = sin(a * 2.0) * 0.08

	# Playful jumping fish arcing out of the waves
	for item: Dictionary in _jump_items:
		var node: Node3D = item["node"] as Node3D
		if node != null and is_instance_valid(node):
			var bp: Vector3 = item["base_pos"] as Vector3
			var cyc: float = fposmod(_time * float(item["speed"]) + float(item["phase"]), 2.6)
			if cyc < 1.1:
				var u: float = cyc / 1.1
				var arc: float = 4.0 * u * (1.0 - u)
				node.visible = true
				node.position = bp + Vector3((u - 0.5) * float(item["span_x"]), arc * float(item["height"]), 0.0)
				node.rotation.z = lerpf(0.85, -0.85, u)
			else:
				node.visible = false

	# Spinning asteroids, clouds, gas giant & space station
	for item: Dictionary in _spin_items:
		var node: Node3D = item["node"] as Node3D
		if node != null and is_instance_valid(node):
			var av: Vector3 = item["speed"] as Vector3
			node.rotation += av * eff_delta

	if _accent_light != null and is_instance_valid(_accent_light):
		_accent_light.light_energy = 1.8 + sin(_time * 3.4) * 0.42

	match _resolve_cutscene_id(_cutscene_id):
		"meteor_intro":
			if _prop_a != null and is_instance_valid(_prop_a):
				var fall_t: float = clampf(prog * 2.1, 0.0, 1.0)
				_prop_a.position = Vector3(-7.0, 7.2, -3.5).lerp(Vector3(0.0, -0.4, -0.5), fall_t)
				_prop_a.visible = fall_t < 0.98
			if _prop_c != null and is_instance_valid(_prop_c) and prog > 0.44:
				var st: float = clampf((prog - 0.44) * 3.0, 0.01, 3.8)
				_prop_c.scale = Vector3(st, 0.35, st)
			if _prop_b != null and is_instance_valid(_prop_b) and prog > 0.48:
				var s: float = clampf((prog - 0.48) * 2.8, 0.01, 1.3)
				_prop_b.scale = Vector3.ONE * s
				_prop_b.rotation.y += eff_delta * 2.2
		"landfall":
			if _prop_a != null and is_instance_valid(_prop_a):
				_prop_a.position.x = lerpf(-4.5, 1.6, prog)
				_prop_a.position.y = maxf(-0.02, _landfall_ground_y(_prop_a.position.x, _prop_a.position.z))
				var anim: ProceduralAnimator = _prop_a.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
				if anim != null and is_instance_valid(anim):
					anim.move_speed = 2.6
			if _prop_b != null and is_instance_valid(_prop_b):
				_prop_b.position.y = _landfall_ground_y(_prop_b.position.x, _prop_b.position.z) + absf(sin(_time * 5.0)) * 0.25
		"first_fire":
			if _prop_a != null and is_instance_valid(_prop_a):
				_prop_a.scale = Vector3(1.0 + cos(_time * 12.0) * 0.06, 1.0 + sin(_time * 14.0) * 0.18, 1.0 + cos(_time * 12.0) * 0.06)
			if _fire_light != null and is_instance_valid(_fire_light):
				_fire_light.light_energy = 2.2 + sin(_time * 11.0) * 0.42
			for i: int in range(_dancers.size()):
				var d: Node3D = _dancers[i]
				if d != null and is_instance_valid(d):
					d.position.y = absf(sin(_time * 5.5 + float(i) * 1.4)) * 0.32
		"first_city":
			if _prop_a != null and is_instance_valid(_prop_a):
				_prop_a.position.y = lerpf(-1.6, 0.05, clampf(prog * 1.5, 0.0, 1.0))
				_prop_a.rotation.y += eff_delta * 0.55
			if _prop_b != null and is_instance_valid(_prop_b):
				var a: float = _time * 1.15
				_prop_b.position = Vector3(cos(a) * 4.35, 0.16, sin(a) * 4.35)
				_prop_b.rotation.y = -a
		"space_launch":
			if _prop_a != null and is_instance_valid(_prop_a):
				_prop_a.position.y = lerpf(-0.4, 5.2, prog)
				_prop_a.rotation.y += eff_delta * 0.75

	if _time >= safe_duration:
		_finish_cutscene()


func _finish_cutscene() -> void:
	if _finished:
		return
	_finished = true
	set_process(false)
	if _skip_btn != null and is_instance_valid(_skip_btn):
		_skip_btn.disabled = true
	if _card_tween != null and is_instance_valid(_card_tween):
		_card_tween.kill()
		_card_tween = null
	if _ambient_particles != null and is_instance_valid(_ambient_particles):
		_ambient_particles.emitting = false
	var target_stage: int = _next_stage if GameState.STAGE_NAMES.has(_next_stage) else GameState.Stage.CELL
	GameState.go_to_stage(target_stage)
