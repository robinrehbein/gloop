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

const INK_VOID: Color = Color(0.030, 0.095, 0.125)
# Chapter 1 timeline in seconds.
const ORIGIN_RELEASE: float = 1.5
const ORIGIN_IMPACT: float = 3.0
const ORIGIN_WAKE: float = 5.0
const ORIGIN_DURATION: float = 8.0
const ORIGIN_LIGHT_POS: Vector3 = Vector3(0.0, 7.2, -5.0)
const ORIGIN_LIGHT_RADIUS: float = 1.45
const ORIGIN_DROP_START: Vector3 = Vector3(0.0, 5.05, -5.0)
const ORIGIN_DROP_RADIUS: float = 0.27
const ORIGIN_CELL_POS: Vector3 = Vector3(0.0, -2.5, -4.0)
var _first_light: Node3D
var _drips: Array[MeshInstance3D] = []
var _splash_beads: Array[MeshInstance3D] = []
var _facing_quads: Array[MeshInstance3D] = []
var _cell_halo: MeshInstance3D
var _drop_mat: ShaderMaterial
var _ocean_mat: ShaderMaterial
var _abyss_mat: ShaderMaterial
var _abyss: MeshInstance3D

const CityKit: GDScript = preload("res://src/visual/city_kit.gd")
const CivGlobe: GDScript = preload("res://src/stages/civ/civ_globe_nav.gd")
# A friendly stranger for chapter 2, always the same one.
const STRANGER_SEED: int = 7
const CITY_PLAZA_Y: float = 0.13
const LAUNCH_CORE_POS: Vector3 = Vector3(8.0, 13.0, -34.0)
const LAUNCH_TRAIL_COUNT: int = 14
# Camera move of the current chapter: eye from, eye to, look from, look to.
var _shot: Array[Vector3] = []
var _shot_fov: float = 54.0
var _flame_mat: ShaderMaterial
var _city_mats: Array[ShaderMaterial] = []
var _lanterns: Array[MeshInstance3D] = []
var _cell_light: OmniLight3D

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


## Beach rising from the sea on the left to a wooded ridge at the back right.
static func _landfall_ground_y(x: float, z: float) -> float:
	var sx: float = x if is_finite(x) else 0.0
	var sz: float = z if is_finite(z) else 0.0
	var shore: float = smoothstep(-6.0, 3.0, sx + 0.7 * sin(sz * 0.42))
	var y: float = -0.95 + 2.75 * shore * (1.0 - 0.45 * smoothstep(1.5, 8.0, sz))
	y += 2.6 * exp(-(pow(sx - 10.0, 2.0) / 46.0 + pow(sz + 11.0, 2.0) / 52.0))
	y += 0.10 * shore * sin(sx * 1.1 + 0.5) * sin(sz * 0.9)
	return y * (1.0 - smoothstep(16.0, 30.0, sx)) - 1.2 * smoothstep(-16.0, -30.0, sz)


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
	_drips.clear()
	_splash_beads.clear()
	_facing_quads.clear()
	_city_mats.clear()
	_lanterns.clear()
	# Plants share one material with the stages.
	FloraKit.set_night(0.0)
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


func _make_plume_material(color_head: Color, color_tip: Color, peak_alpha: float, cone_height: float) -> ShaderMaterial:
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
	// 0.0 at cone bottom/base (nozzle), 1.0 at sharp trailing tip
	v_t = clamp((VERTEX.y + cone_height * 0.5) / cone_height, 0.0, 1.0);
	v_ang = UV.x;
}

void fragment() {
	// Soft grazing-angle fade so the cone never shows hard triangle silhouette edges
	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float radial_soft = pow(clamp(ndotv, 0.0, 1.0), 1.5);

	// Bright core near the nozzle fading smoothly to 0.0 at the sharp trailing tip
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


func _make_plume_cone(bottom_r: float, top_r: float, height: float, mat: ShaderMaterial) -> MeshInstance3D:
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


## Gloop's own night sky on a dome around the camera.
func _add_ink_sky(nebula: float, stars: float) -> MeshInstance3D:
	var dome: MeshInstance3D = MeshInstance3D.new()
	dome.name = "StoryInkSky"
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 95.0
	sm.height = 190.0
	sm.radial_segments = 48
	sm.rings = 24
	dome.mesh = sm
	var mat: ShaderMaterial = LookKit.make_starfield_material(nebula)
	mat.set_shader_parameter("star_strength", stars)
	mat.set_shader_parameter("void_color", INK_VOID)
	dome.material_override = mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)
	return dome


func _make_light_body(node_name: String, segments: int, rings: int) -> MeshInstance3D:
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = node_name
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = segments
	sm.rings = rings
	body.mesh = sm
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_story_light.gdshader") as Shader
	body.material_override = mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return body


## Glow quad that _process keeps turned towards the camera.
func _make_light_halo(node_name: String, size: float, body_radius: float, inner: Color, outer: Color, strength: float) -> MeshInstance3D:
	var halo: MeshInstance3D = MeshInstance3D.new()
	halo.name = node_name
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(size, size)
	halo.mesh = quad
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_menu_halo.gdshader") as Shader
	mat.set_shader_parameter("inner_color", inner)
	mat.set_shader_parameter("outer_color", outer)
	mat.set_shader_parameter("body_radius", body_radius)
	mat.set_shader_parameter("strength", strength)
	halo.material_override = mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_facing_quads.append(halo)
	return halo


func _make_first_light(radius: float, strength: float) -> Node3D:
	var root_node: Node3D = Node3D.new()
	root_node.name = "FirstLight"
	root_node.scale = Vector3.ONE * radius
	root_node.add_child(_make_light_body("FirstLightBody", 64, 40))
	root_node.add_child(_make_light_halo("FirstLightHalo", 9.0, 0.20, Color(1.0, 0.72, 0.34), Color(0.46, 0.20, 0.11), strength))
	return root_node


## Chapter 1: the Erstes Leuchten drips, one drop falls into the dark ocean and wakes the first cell.
func _build_origin_scene(env: Environment, sun: DirectionalLight3D) -> void:
	LookKit.apply_environment(env, "space")
	env.adjustment_contrast = 1.05
	_duration = ORIGIN_DURATION
	_cam.fov = 52.0
	# The story card covers the lower third, so the picture sits a little higher.
	_cam.v_offset = -0.75
	sun.light_energy = 0.35
	sun.light_color = Color(0.60, 0.90, 1.0)
	_add_ink_sky(0.9, 0.8)

	var abyss: MeshInstance3D = MeshInstance3D.new()
	abyss.name = "OriginAbyss"
	var ab_mesh: SphereMesh = SphereMesh.new()
	ab_mesh.radius = 80.0
	ab_mesh.height = 160.0
	ab_mesh.radial_segments = 48
	ab_mesh.rings = 24
	abyss.mesh = ab_mesh
	_abyss_mat = ShaderMaterial.new()
	_abyss_mat.shader = load("res://src/shaders/gloop_story_abyss.gdshader") as Shader
	abyss.material_override = _abyss_mat
	abyss.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(abyss)
	_abyss = abyss

	var ocean: MeshInstance3D = MeshInstance3D.new()
	ocean.name = "OriginOcean"
	var oc_mesh: PlaneMesh = PlaneMesh.new()
	oc_mesh.size = Vector2(400.0, 400.0)
	ocean.mesh = oc_mesh
	_ocean_mat = ShaderMaterial.new()
	_ocean_mat.shader = load("res://src/shaders/gloop_story_ocean.gdshader") as Shader
	_ocean_mat.set_shader_parameter("source_a", Vector4(ORIGIN_LIGHT_POS.x, ORIGIN_LIGHT_POS.y, ORIGIN_LIGHT_POS.z, 1.0))
	_ocean_mat.set_shader_parameter("impact", Vector2(ORIGIN_LIGHT_POS.x, ORIGIN_LIGHT_POS.z))
	ocean.material_override = _ocean_mat
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)

	_first_light = _make_first_light(ORIGIN_LIGHT_RADIUS, 1.0)
	_first_light.position = ORIGIN_LIGHT_POS
	add_child(_first_light)

	# Light keeps dripping from the core; most of it is lost on the way down.
	for i: int in range(5):
		var drip: MeshInstance3D = _make_light_body("FirstLightDrip_%d" % i, 20, 14)
		(drip.material_override as ShaderMaterial).set_shader_parameter("tip", 0.7)
		drip.visible = false
		add_child(drip)
		_drips.append(drip)

	# The one drop that arrives.
	_prop_a = Node3D.new()
	_prop_a.name = "OriginDrop"
	_prop_a.position = ORIGIN_DROP_START
	add_child(_prop_a)
	var core: MeshInstance3D = _make_light_body("OriginDropCore", 40, 28)
	core.scale = Vector3.ONE * ORIGIN_DROP_RADIUS
	_drop_mat = core.material_override as ShaderMaterial
	_prop_a.add_child(core)
	var drop_halo: MeshInstance3D = _make_light_halo("OriginDropHalo", 3.6, 0.10, Color(1.0, 0.74, 0.38), Color(0.40, 0.20, 0.10), 0.8)
	(drop_halo.material_override as ShaderMaterial).set_shader_parameter("wisps", 0.0)
	_prop_a.add_child(drop_halo)
	_accent_light = OmniLight3D.new()
	_accent_light.light_color = Color(1.0, 0.76, 0.42)
	_accent_light.omni_range = 9.0
	_accent_light.position = Vector3(0.0, 0.6, 1.4)
	_prop_a.add_child(_accent_light)

	for i: int in range(12):
		var bead: MeshInstance3D = _make_light_body("OriginSplash_%d" % i, 14, 10)
		bead.visible = false
		add_child(bead)
		_splash_beads.append(bead)

	_prop_b = PartMeshFactory.build_creature_actor(GameState.active_cell_dna)
	_prop_b.position = ORIGIN_CELL_POS
	_prop_b.scale = Vector3.ONE * 0.01
	_prop_b.visible = false
	add_child(_prop_b)
	_cell_halo = _make_light_halo("OriginCellHalo", 7.0, 0.14, Color(0.40, 0.95, 0.88), Color(0.10, 0.42, 0.46), 0.0)
	_cell_halo.position = ORIGIN_CELL_POS + Vector3(0.0, 0.0, -1.2)
	add_child(_cell_halo)
	_cell_light = OmniLight3D.new()
	_cell_light.light_color = Color(1.0, 0.90, 0.74)
	_cell_light.omni_range = 7.0
	_cell_light.position = ORIGIN_CELL_POS + Vector3(0.9, 1.3, 2.4)
	add_child(_cell_light)

	_add_ambient_particles(Vector3(0.0, -2.4, -4.0), Vector3(5.0, 1.7, 3.0), Vector3(0.0, 1.0, 0.0), Color(0.45, 0.96, 0.92), Color(1.0, 0.82, 0.52), 46, 0.075, 0.08, 0.30)
	_update_origin_scene()


func _update_origin_scene() -> void:
	var t: float = _time
	# The core swells, lets go and springs back.
	var sag: float = 0.62 * smoothstep(0.0, ORIGIN_RELEASE, t)
	if t > ORIGIN_RELEASE:
		var since: float = t - ORIGIN_RELEASE
		sag = 0.62 * exp(-since * 4.5) * cos(since * 9.0)
	var body: MeshInstance3D = _first_light.get_node("FirstLightBody") as MeshInstance3D
	(body.material_override as ShaderMaterial).set_shader_parameter("sag", sag)

	for i: int in range(_drips.size()):
		var drip: MeshInstance3D = _drips[i]
		var cyc: float = fposmod(t * 0.42 + float(i) * 0.37, 1.0)
		var ang: float = float(i) * 2.4
		drip.visible = cyc > 0.02
		drip.position = ORIGIN_LIGHT_POS + Vector3(cos(ang) * 0.95, -ORIGIN_LIGHT_RADIUS * 0.75 - cyc * cyc * 5.2, sin(ang) * 0.6 - 0.5)
		drip.scale = Vector3.ONE * maxf(0.001, (0.055 + 0.018 * float(i % 3)) * (1.0 - cyc) * smoothstep(0.0, 0.12, cyc))

	var fall: float = clampf((t - ORIGIN_RELEASE) / (ORIGIN_IMPACT - ORIGIN_RELEASE), 0.0, 1.0)
	var sink: float = smoothstep(0.0, 1.0, (t - ORIGIN_IMPACT) / (ORIGIN_WAKE - ORIGIN_IMPACT))
	var wake: float = clampf((t - ORIGIN_WAKE) / 1.1, 0.0, 1.0)
	if t < ORIGIN_IMPACT:
		_prop_a.position = ORIGIN_DROP_START.lerp(Vector3(ORIGIN_DROP_START.x, 0.0, ORIGIN_DROP_START.z), fall * fall)
	else:
		_prop_a.position = Vector3(ORIGIN_DROP_START.x, 0.0, ORIGIN_DROP_START.z).lerp(ORIGIN_CELL_POS, sink)
	_prop_a.visible = t >= ORIGIN_RELEASE - 0.05 and wake < 1.0
	_prop_a.scale = Vector3.ONE * maxf(0.001, 1.0 - wake)
	_drop_mat.set_shader_parameter("tip", 0.85 * smoothstep(0.0, 0.25, fall) * (1.0 - sink))
	_drop_mat.set_shader_parameter("ripple", 0.03 + 0.05 * sink)

	var under: float = smoothstep(ORIGIN_IMPACT, ORIGIN_IMPACT + 1.2, t)
	_ocean_mat.set_shader_parameter("impact_age", t - ORIGIN_IMPACT if t >= ORIGIN_IMPACT else -1.0)
	_ocean_mat.set_shader_parameter("source_b", Vector4(_prop_a.position.x, maxf(0.05, _prop_a.position.y), _prop_a.position.z, 0.75 if (_prop_a.visible and t < ORIGIN_IMPACT) else 0.0))
	_abyss_mat.set_shader_parameter("light", under)

	var splash: float = t - ORIGIN_IMPACT
	for i: int in range(_splash_beads.size()):
		var bead: MeshInstance3D = _splash_beads[i]
		var dir: float = float(i) * TAU / float(_splash_beads.size()) + float(i % 3) * 0.2
		var lift: float = 2.5 + float((i * 5) % 7) * 0.22
		var y: float = lift * splash - 3.6 * splash * splash
		bead.visible = splash > 0.0 and y > 0.0
		var reach: float = splash * (0.55 + 0.16 * float((i * 7) % 5))
		bead.position = Vector3(ORIGIN_DROP_START.x + cos(dir) * reach, y, ORIGIN_DROP_START.z + sin(dir) * reach)
		bead.scale = Vector3.ONE * (0.050 + 0.014 * float(i % 4))

	_cell_light.light_energy = 2.6 * wake
	_prop_b.visible = wake > 0.0
	# Small overshoot, as if the cell stretched while waking.
	var grown: float = 1.0 - pow(1.0 - wake, 3.0) + sin(wake * PI) * 0.12
	_prop_b.scale = Vector3.ONE * maxf(0.01, grown * 1.05)
	_prop_b.rotation.y = -0.75 + (t - ORIGIN_WAKE) * 0.28
	_prop_b.position = ORIGIN_CELL_POS + Vector3(0.0, sin(t * 1.3) * 0.06, 0.0)
	(_cell_halo.material_override as ShaderMaterial).set_shader_parameter("strength", wake * (0.75 + 0.12 * sin(t * 2.2)) + sin(wake * PI) * 0.7)

	# Look up at the core, follow the drop down, then go under with it.
	var follow: float = smoothstep(ORIGIN_RELEASE, ORIGIN_IMPACT + 0.1, t)
	var dive: float = smoothstep(ORIGIN_IMPACT + 0.45, ORIGIN_WAKE, t)
	var close_in: float = smoothstep(ORIGIN_WAKE, ORIGIN_DURATION, t)
	var eye: Vector3 = Vector3(0.0, 3.6, 8.0).lerp(Vector3(0.0, 1.9, 5.4), follow)
	eye = eye.lerp(Vector3(0.0, ORIGIN_CELL_POS.y - 0.25, 2.6), dive) + Vector3(sin(t * 0.4) * 0.22, 0.0, -0.9 * close_in)
	var target: Vector3 = Vector3(0.0, 5.0, ORIGIN_DROP_START.z).lerp(Vector3(0.0, 0.45, ORIGIN_DROP_START.z), follow)
	target = target.lerp(ORIGIN_CELL_POS + Vector3(0.0, 0.15, 0.0), dive)
	_cam.position = eye
	_abyss.visible = eye.y < 0.0
	if _cam.is_inside_tree():
		_cam.look_at(target)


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


func _set_shot(eye_from: Vector3, eye_to: Vector3, look_from: Vector3, look_to: Vector3, fov: float, v_offset: float) -> void:
	_shot = [eye_from, eye_to, look_from, look_to]
	_shot_fov = fov
	_cam.v_offset = v_offset
	_update_shot(0.0)


func _update_shot(prog: float) -> void:
	var ease_t: float = smoothstep(0.0, 1.0, prog)
	if _cam.is_inside_tree():
		# Upright phones get a wider lens, so both sides of the scene stay in frame.
		var view: Vector2 = get_viewport().get_visible_rect().size
		_cam.fov = _shot_fov + 18.0 * (1.0 - smoothstep(0.5, 1.2, view.x / maxf(view.y, 1.0)))
	_cam.position = (_shot[0] as Vector3).lerp(_shot[1], ease_t) + Vector3(sin(_time * 0.35) * 0.16, 0.0, 0.0)
	if _cam.is_inside_tree():
		_cam.look_at((_shot[2] as Vector3).lerp(_shot[3], ease_t))


func _add_painted_sky(params: Dictionary) -> void:
	var dome: MeshInstance3D = MeshInstance3D.new()
	dome.name = "StoryPaintedSky"
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 180.0
	sm.height = 360.0
	sm.radial_segments = 48
	sm.rings = 24
	dome.mesh = sm
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load("res://src/shaders/gloop_story_sky.gdshader") as Shader
	mat.render_priority = -100
	for key: String in params:
		mat.set_shader_parameter(key, params[key])
	dome.material_override = mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)


## Smooth ground from a height function, shaded like the playable islands.
func _add_story_ground(height_fn: Callable, area: Rect2, cells: Vector2i, water_level: float, sand_top: float, tint: Color) -> MeshInstance3D:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz: int in range(cells.y + 1):
		for ix: int in range(cells.x + 1):
			var x: float = area.position.x + area.size.x * float(ix) / float(cells.x)
			var z: float = area.position.y + area.size.y * float(iz) / float(cells.y)
			st.set_color(tint)
			st.add_vertex(Vector3(x, float(height_fn.call(x, z)), z))
	var row: int = cells.x + 1
	for iz: int in range(cells.y):
		for ix: int in range(cells.x):
			var a: int = iz * row + ix
			for k: int in [a, a + 1, a + row + 1, a, a + row + 1, a + row]:
				st.add_index(k)
	st.generate_normals()
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.name = "StoryGround"
	ground.mesh = st.commit()
	ground.material_override = LookKit.make_terrain_material(water_level, sand_top)
	add_child(ground)
	return ground


## Scatters grass and blossoms where the ground is above min_y and outside the clearing.
func _scatter_meadow(height_fn: Callable, area: Rect2, count: int, min_y: float, clearing: float, blossoms: bool) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5150 + _cutscene_id.hash() + int(blossoms)
	var palette: Array[Color] = [Color(0.30, 0.56, 0.30), Color(0.38, 0.64, 0.32), Color(0.22, 0.52, 0.40), Color(0.56, 0.68, 0.34)]
	if blossoms:
		palette = [Color(1.0, 0.74, 0.34), Color(1.0, 0.54, 0.44), Color(0.98, 0.90, 0.78), Color(0.54, 0.88, 0.84)]
	var spots: Array[Transform3D] = []
	for i: int in range(count):
		var x: float = rng.randf_range(area.position.x, area.end.x)
		var z: float = rng.randf_range(area.position.y, area.end.y)
		var sc: float = rng.randf_range(0.75, 1.35)
		var turn: float = rng.randf_range(0.0, TAU)
		var y: float = float(height_fn.call(x, z))
		if y < min_y or Vector2(x, z).length() < clearing:
			continue
		spots.append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * sc), Vector3(x, y - 0.03, z)))
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = FloraKit.blossom_mesh() if blossoms else FloraKit.grass_mesh()
	mm.instance_count = spots.size()
	for i: int in range(spots.size()):
		mm.set_instance_transform(i, spots[i])
		mm.set_instance_color(i, palette[i % palette.size()])
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "StoryBlossoms" if blossoms else "StoryGrass"
	mmi.multimesh = mm
	mmi.material_override = FloraKit.foliage_material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _place(node: Node3D, height_fn: Callable, x: float, z: float, yaw: float = 0.0, sink: float = 0.05) -> Node3D:
	node.position = Vector3(x, float(height_fn.call(x, z)) - sink, z)
	node.rotation.y = yaw
	add_child(node)
	return node


func _make_glow_ring(node_name: String, inner: float, outer: float, color: Color, additive: bool = true) -> MeshInstance3D:
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.name = node_name
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = inner
	torus.outer_radius = outer
	torus.rings = 48
	torus.ring_segments = 10
	ring.mesh = torus
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


## Chapter 2: first light of day, the species leaves the water and meets strangers.
func _build_landfall_scene(env: Environment, sun: DirectionalLight3D) -> void:
	LookKit.apply_environment(env, "island")
	env.fog_light_color = Color(0.74, 0.72, 0.64)
	env.fog_density = 0.007
	LookKit.apply_sun(sun, "island")
	sun.rotation_degrees = Vector3(-24.0, -38.0, 0.0)
	sun.light_energy = 1.30
	sun.light_color = Color(1.0, 0.82, 0.60)
	LookKit.add_rim_light(self, sun, Color(0.42, 0.80, 0.90), 0.45)
	_add_painted_sky({
		"sun_dir": Vector3(-0.42, 0.13, -0.90), "top_color": Color(0.10, 0.36, 0.50), "mid_color": Color(0.42, 0.66, 0.68),
		"low_color": Color(0.98, 0.74, 0.50), "cloud_shade": Color(0.52, 0.56, 0.62),
	})
	_set_shot(Vector3(-0.6, 2.5, 9.4), Vector3(0.9, 2.7, 8.0), Vector3(-0.6, 1.1, -0.5), Vector3(1.3, 1.6, -1.0), 54.0, -0.65)

	var sea: MeshInstance3D = _make_stylized_water(240.0, 240.0)
	var sea_mat: ShaderMaterial = sea.material_override as ShaderMaterial
	sea_mat.set_shader_parameter("shallow_color", Color(0.12, 0.54, 0.58, 0.80))
	sea_mat.set_shader_parameter("deep_color", Color(0.03, 0.28, 0.36, 0.96))
	sea_mat.set_shader_parameter("foam_color", Color(0.70, 0.94, 0.90, 0.60))
	sea.position.y = -0.12
	add_child(sea)

	var h: Callable = StoryCutscene._landfall_ground_y
	_add_story_ground(h, Rect2(-14.0, -30.0, 44.0, 40.0), Vector2i(110, 100), -0.12, 0.95, Color(0.70, 0.96, 0.66))
	_scatter_meadow(h, Rect2(0.0, -20.0, 18.0, 17.6), 1100, 1.15, 0.0, false)
	_scatter_meadow(h, Rect2(5.4, -2.4, 12.0, 8.0), 260, 1.15, 0.0, false)
	_scatter_meadow(h, Rect2(1.0, -14.0, 14.0, 11.4), 90, 1.2, 0.0, true)

	for p: Array in [[1.2, -4.6, 1.15, 0.4], [3.4, -7.4, 1.35, 1.9], [7.6, -1.6, 1.2, 2.8], [-0.8, -8.8, 1.05, 3.6]]:
		_register_sway(_place(FloraKit.make_palm(int(p[3]), float(p[2])), h, p[0], p[1], p[3]), 1.1, 0.025, 0.015, p[3])
	for p: Array in [[7.2, -7.0, 1.5, 0], [10.4, -9.6, 1.9, 2], [5.4, -11.4, 1.7, 4], [12.6, -5.6, 1.7, 1], [9.0, -14.0, 2.0, 3]]:
		_place(FloraKit.make_tree(int(p[3]), float(p[2])), h, p[0], p[1], float(p[3]) * 1.3)
	for p: Array in [[6.6, -0.6, 1.0], [6.2, -4.0, 1.2], [2.6, -5.6, 0.9]]:
		_place(FloraKit.make_berry_bush(int(p[0]), float(p[2])), h, p[0], p[1], p[0])
	for i: int in range(9):
		var fx: float = 1.6 + fposmod(float(i) * 2.7, 6.4)
		_place(FloraKit.make_fern(i, 0.95 + 0.1 * float(i % 3)), h, fx, -2.8 - float(i) * 0.6, float(i) * 1.7)
	for p: Array in [[-2.4, -3.8, 1.0], [-1.6, -3.0, 0.6], [-3.4, -5.4, 1.3], [7.4, 0.6, 0.8]]:
		_place(FloraKit.make_rock(absi(int(p[0] * 2.0)), float(p[2])), h, p[0], p[1], p[1], 0.15)
	for i: int in range(5):
		_place(FloraKit.make_reeds(i, 1.0), h, -2.0 + float(i % 3) * 0.5, 0.8 - float(i) * 0.9 - 1.4, float(i))
	var bones: Node3D = _spawn_prop("fossil_ribcage", Vector3(-1.0, _landfall_ground_y(-1.0, 2.6) - 0.12, 2.6), 0.55, 0.7, Color(0.90, 0.86, 0.76))
	_clamp_model_emission(bones, 0.0)
	# Neighbouring islands lost in the morning haze.
	for p: Array in [[-24.0, -46.0, 7.0], [-13.0, -58.0, 9.0], [-38.0, -40.0, 5.5]]:
		var isle: MeshInstance3D = FloraKit.make_rock(absi(int(p[0])), float(p[2]))
		isle.position = Vector3(p[0], -0.5, p[1])
		isle.rotation.y = p[0]
		isle.scale *= Vector3(1.5, 0.42, 1.0)
		add_child(isle)
		for k: int in range(3):
			var palm: MeshInstance3D = FloraKit.make_palm(k, 1.5)
			palm.position = Vector3(float(p[0]) + (float(k) - 1.0) * float(p[2]) * 0.36, float(p[2]) * 0.30 - 0.5, p[1])
			add_child(palm)

	var fish_a: Node3D = _spawn_prop("jumping_fish", Vector3(-4.6, -0.25, -2.6), 0.62, 0.4)
	_register_jump(fish_a, Vector3(-4.6, -0.25, -2.6), 1.2, 2.0, 1.25, 0.0)

	# Somebody else already lives here, and they are curious.
	var nest_pos: Vector3 = Vector3(4.6, _landfall_ground_y(4.6, -1.5), -1.5)
	_spawn_prop("creature_nest", nest_pos - Vector3(0.0, 0.04, 0.0), 0.85, -0.4)
	var nest_halo: MeshInstance3D = _make_glow_ring("LandfallNestHalo", 1.42, 1.48, Color(1.0, 0.74, 0.38, 0.10))
	nest_halo.position = nest_pos + Vector3(0.0, 0.22, 0.0)
	add_child(nest_halo)
	_register_spin(nest_halo, Vector3(0.0, 0.32, 0.0))
	_prop_b = PartMeshFactory.build_creature_actor(CreatureDNA.generate_random_species(STRANGER_SEED, "creature", "herbivore"))
	_prop_b.position = Vector3(3.5, _landfall_ground_y(3.5, 0.3), 0.3)
	_prop_b.rotation.y = -PI * 0.42
	_prop_b.scale = Vector3.ONE * 0.8
	add_child(_prop_b)

	_prop_a = PartMeshFactory.build_creature_actor(GameState.active_creature_dna)
	_prop_a.position = Vector3(-4.5, maxf(-0.30, _landfall_ground_y(-4.5, 0.6)), 0.6)
	_prop_a.rotation.y = PI * 0.5
	add_child(_prop_a)
	var wake_ring: MeshInstance3D = _make_glow_ring("LandfallWakeRing", 0.92, 1.02, Color(0.62, 0.96, 0.92, 0.20))
	wake_ring.position = Vector3(0.0, 0.10, 0.0)
	_prop_a.add_child(wake_ring)
	_register_spin(wake_ring, Vector3(0.0, 0.55, 0.0))
	# The glow it carries ashore.
	_accent_light = OmniLight3D.new()
	_accent_light.light_color = Color(0.36, 0.94, 0.86)
	_accent_light.omni_range = 3.4
	_accent_light.position = Vector3(0.0, 0.9, 0.5)
	_prop_a.add_child(_accent_light)
	_add_ambient_particles(Vector3(0.5, 1.4, -0.6), Vector3(5.5, 1.4, 3.5), Vector3(0.2, 1.0, 0.0), Color(1.0, 0.88, 0.62), Color(0.55, 0.96, 0.88), 34, 0.075, 0.10, 0.35)


static func _clearing_y(x: float, z: float) -> float:
	var r: float = Vector2(x, z * 1.1).length()
	return 1.5 * smoothstep(8.0, 20.0, r) * (1.0 - smoothstep(2.0, 9.0, z)) + 0.35 * sin(x * 0.45 + 1.0) * sin(z * 0.38) * smoothstep(5.5, 11.0, r)


## Chapter 3: a clearing at night. The fire is shaped like the drop everyone came from.
func _build_fire_scene(env: Environment, sun: DirectionalLight3D) -> void:
	LookKit.apply_environment(env, "valley")
	env.ambient_light_color = Color(0.16, 0.36, 0.46)
	env.ambient_light_energy = 0.70
	env.fog_light_color = Color(0.020, 0.075, 0.095)
	env.fog_density = 0.022
	env.glow_intensity = 0.60
	LookKit.apply_sun(sun, "valley")
	sun.rotation_degrees = Vector3(-42.0, 150.0, 0.0)
	sun.light_energy = 0.75
	sun.light_color = Color(0.44, 0.78, 0.92)
	_add_ink_sky(1.2, 1.2)
	FloraKit.set_night(1.0)
	_set_shot(Vector3(-0.9, 2.2, 9.2), Vector3(0.5, 1.9, 7.4), Vector3(0.0, 1.5, -1.0), Vector3(0.0, 1.35, -0.8), 52.0, -0.75)

	var h: Callable = StoryCutscene._clearing_y
	_add_story_ground(h, Rect2(-24.0, -26.0, 48.0, 36.0), Vector2i(96, 72), -9.0, -4.0, Color(0.52, 0.80, 0.66))
	_scatter_meadow(h, Rect2(-14.0, -14.0, 28.0, 21.0), 1300, -1.0, 4.0, false)
	_scatter_meadow(h, Rect2(-10.0, -10.0, 20.0, 16.0), 90, -1.0, 4.2, true)

	for p: Array in [[-9.4, -6.0, 1.9, 0], [-6.6, -9.4, 2.1, 3], [9.2, -6.6, 2.0, 1], [6.4, -10.2, 2.2, 4], [-12.8, -2.2, 1.9, 2], [12.6, -2.6, 2.0, 5], [1.8, -13.4, 2.4, 0], [-2.8, -13.0, 2.2, 1]]:
		_place(FloraKit.make_tree(int(p[3]), float(p[2])), h, p[0], p[1], float(p[3]) * 1.9)
	for p: Array in [[-3.9, 2.0, 0.9], [-4.6, 1.3, 0.6], [4.3, 1.9, 0.8], [-6.6, -1.2, 1.3], [6.9, -0.6, 1.4], [3.0, -6.6, 1.2], [-3.4, -7.0, 1.4], [5.0, 2.8, 0.5]]:
		_place(FloraKit.make_mushroom(absi(int(p[0])), float(p[2])), h, p[0], p[1], p[0])
	for i: int in range(8):
		var fa: float = PI + float(i) * PI / 7.0
		_place(FloraKit.make_fern(i, 1.1), h, cos(fa) * 6.0, sin(fa) * 5.2 + 1.0, fa)

	# The Weckstein answers the fire with its own light.
	var mono: Node3D = _spawn_prop("monolith_obelisk", Vector3(0.0, -0.05, -5.4), 1.5, 0.0, Color(0.56, 0.78, 0.96))
	_clamp_model_emission(mono, 0.65)
	var mono_ring: MeshInstance3D = _make_glow_ring("FirstFireMonolithRing", 1.26, 1.34, Color(0.30, 0.90, 0.86, 0.40))
	mono_ring.position = Vector3(0.0, 0.10, -5.4)
	add_child(mono_ring)
	_accent_light = OmniLight3D.new()
	_accent_light.light_color = Color(0.30, 0.90, 0.86)
	_accent_light.omni_range = 7.0
	_accent_light.position = Vector3(0.0, 2.4, -4.0)
	add_child(_accent_light)

	_spawn_prop("tribal_hut", Vector3(-5.2, 0.0, -4.0), 0.95, 0.72)
	_spawn_prop("tribal_hut", Vector3(5.3, 0.0, -4.0), 0.92, -0.76)
	_spawn_prop("totem_carving", Vector3(-2.7, 0.0, -4.6), 1.0, 0.35)
	_register_sway(_spawn_prop("tribal_banner", Vector3(-3.3, 0.0, -3.0), 0.95, 0.4, Color(0.86, 0.56, 0.36)), 1.8, 0.05, 0.03, 0.0)
	_register_sway(_spawn_prop("tribal_banner", Vector3(3.3, 0.0, -3.0), 0.95, -0.4, Color(0.38, 0.80, 0.76)), 1.85, 0.05, 0.03, 1.7)

	for i: int in range(9):
		var sa: float = float(i) * TAU / 9.0
		_place(FloraKit.make_rock(i, 0.24 + 0.05 * float(i % 3)), h, cos(sa) * 0.95, sin(sa) * 0.95, sa * 2.0, 0.08)
	for i: int in range(5):
		var wood: MeshInstance3D = PartMeshFactory._capsule(0.10, 1.25, AssetLib.make_bark_material())
		var wa: float = float(i) * TAU / 5.0 + 0.3
		wood.basis = Basis(Vector3.UP, wa) * Basis(Vector3.RIGHT, 1.02)
		wood.position = Vector3(sin(wa) * -0.28, 0.24, cos(wa) * -0.28)
		add_child(wood)

	_prop_a = Node3D.new()
	_prop_a.name = "FirstFireFlame"
	_prop_a.position = Vector3(0.0, 0.18, 0.0)
	add_child(_prop_a)
	var flame: MeshInstance3D = MeshInstance3D.new()
	flame.name = "FlameTongues"
	var flame_quad: QuadMesh = QuadMesh.new()
	flame_quad.size = Vector2(2.0, 2.5)
	flame_quad.center_offset = Vector3(0.0, 1.25, 0.0)
	flame.mesh = flame_quad
	_flame_mat = ShaderMaterial.new()
	_flame_mat.shader = load("res://src/shaders/gloop_story_flame.gdshader") as Shader
	flame.material_override = _flame_mat
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_facing_quads.append(flame)
	_prop_a.add_child(flame)
	var fire_halo: MeshInstance3D = _make_light_halo("FirstFireHalo", 6.5, 0.06, Color(1.0, 0.60, 0.24), Color(0.36, 0.14, 0.05), 0.55)
	(fire_halo.material_override as ShaderMaterial).set_shader_parameter("wisps", 0.35)
	fire_halo.position = Vector3(0.0, 0.9, -0.4)
	_prop_a.add_child(fire_halo)

	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.58, 0.24)
	_fire_light.light_energy = 1.75
	_fire_light.omni_range = 13.0
	_fire_light.position = Vector3(0.0, 1.5, 0.5)
	_fire_light.shadow_enabled = true
	add_child(_fire_light)

	var hearth_glow: MeshInstance3D = MeshInstance3D.new()
	hearth_glow.name = "FirstFireHearthGlow"
	var hg_plane: PlaneMesh = PlaneMesh.new()
	hg_plane.size = Vector2(7.0, 7.0)
	hearth_glow.mesh = hg_plane
	hearth_glow.position = Vector3(0.0, 0.05, 0.0)
	hearth_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hg_grad: Gradient = Gradient.new()
	hg_grad.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	hg_grad.colors = PackedColorArray([Color(1.0, 0.56, 0.18, 0.40), Color(1.0, 0.40, 0.10, 0.12), Color(0.85, 0.25, 0.05, 0.0)])
	var hg_tex: GradientTexture2D = GradientTexture2D.new()
	hg_tex.gradient = hg_grad
	hg_tex.fill = GradientTexture2D.FILL_RADIAL
	hg_tex.fill_from = Vector2(0.5, 0.5)
	hg_tex.fill_to = Vector2(1.0, 0.5)
	var hg_mat: StandardMaterial3D = StandardMaterial3D.new()
	hg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hg_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hg_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	hg_mat.albedo_texture = hg_tex
	hearth_glow.material_override = hg_mat
	add_child(hearth_glow)

	_add_ambient_particles(Vector3(0.0, 1.5, 0.0), Vector3(0.7, 0.4, 0.7), Vector3(0.0, 1.0, 0.0), Color(1.0, 0.82, 0.32), Color(1.0, 0.38, 0.12), 44, 0.07, 0.40, 1.20)

	# The herd gathers in an open half circle, so nobody hides the fire.
	_dancers.clear()
	for p: Vector2 in [Vector2(-2.9, 0.5), Vector2(2.9, 0.4), Vector2(-1.9, -2.2), Vector2(2.0, -2.3)]:
		var d: Node3D = PartMeshFactory.build_creature_actor(GameState.active_creature_dna)
		d.position = Vector3(p.x, 0.0, p.y)
		d.rotation.y = atan2(-p.x, -p.y)
		d.scale = Vector3.ONE * 0.82
		add_child(d)
		_dancers.append(d)


static func _city_ground_y(x: float, z: float) -> float:
	var r: float = Vector2(x, z).length()
	return -0.02 + smoothstep(9.0, 26.0, r) * (0.9 + 1.5 * sin(x * 0.17 + 0.6) * cos(z * 0.13)) * (1.0 - smoothstep(0.0, 8.0, z))


## Chapter 4: dusk. While the sun goes down, the city lights up window by window.
func _build_city_scene(env: Environment, sun: DirectionalLight3D) -> void:
	LookKit.apply_environment(env, "valley")
	env.ambient_light_color = Color(0.44, 0.44, 0.62)
	env.fog_light_color = Color(0.56, 0.36, 0.36)
	env.fog_density = 0.011
	env.glow_intensity = 0.58
	LookKit.apply_sun(sun, "valley")
	sun.rotation_degrees = Vector3(-17.0, 62.0, 0.0)
	sun.light_energy = 0.78
	sun.light_color = Color(1.0, 0.62, 0.40)
	LookKit.add_rim_light(self, sun, Color(0.36, 0.62, 0.86), 0.40)
	_add_painted_sky({
		"sun_dir": Vector3(0.55, 0.05, -0.84), "top_color": Color(0.05, 0.11, 0.24), "mid_color": Color(0.22, 0.26, 0.42),
		"low_color": Color(0.94, 0.50, 0.34), "cloud_light": Color(1.0, 0.60, 0.42), "cloud_shade": Color(0.24, 0.22, 0.36),
		"sun_color": Color(1.0, 0.62, 0.36), "star_amount": 0.9, "cloud_amount": 0.75,
	})
	FloraKit.set_night(0.65)
	_set_shot(Vector3(-1.2, 3.6, 13.0), Vector3(1.0, 4.4, 11.4), Vector3(0.0, 1.0, -1.0), Vector3(0.0, 1.5, -1.5), 54.0, -2.0)

	var h: Callable = StoryCutscene._city_ground_y
	_add_story_ground(h, Rect2(-40.0, -46.0, 80.0, 60.0), Vector2i(100, 76), -9.0, -4.0, Color(0.62, 0.86, 0.66))
	_scatter_meadow(h, Rect2(-20.0, -18.0, 40.0, 27.0), 1300, -1.0, 8.0, false)

	var accent: Color = UITheme.ACCENT_GREEN
	var plaza: MeshInstance3D = CityKit.make_ground(accent)
	plaza.scale = Vector3(5.6, 0.96, 5.6)
	add_child(plaza)
	var crest_ring: MeshInstance3D = _make_glow_ring("FirstCityCrestRing", 2.10, 2.18, Color(1.0, 0.74, 0.38, 0.55), false)
	crest_ring.position = Vector3(0.0, 0.135, 0.0)
	add_child(crest_ring)
	var prom_mm: MultiMesh = MultiMesh.new()
	prom_mm.transform_format = MultiMesh.TRANSFORM_3D
	var prom_box: BoxMesh = BoxMesh.new()
	prom_box.size = Vector3(0.09, 0.016, 3.2)
	var prom_mat: StandardMaterial3D = StandardMaterial3D.new()
	prom_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	prom_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	prom_mat.albedo_color = Color(1.0, 0.74, 0.40, 0.38)
	prom_box.material = prom_mat
	prom_mm.mesh = prom_box
	prom_mm.instance_count = 6
	for pi_p: int in range(6):
		var p_ang: float = float(pi_p) * TAU / 6.0 + PI / 6.0
		prom_mm.set_instance_transform(pi_p, Transform3D(Basis(Vector3.UP, p_ang), Vector3(sin(p_ang) * 3.85, 0.134, cos(p_ang) * 3.85)))
	var prom_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	prom_mmi.name = "FirstCityPromenade"
	prom_mmi.multimesh = prom_mm
	prom_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(prom_mmi)

	# The town hall is the player's own design; the quarters around it are Gloop towers.
	_prop_a = PartMeshFactory.build_creature_actor(GameState.building_dna)
	_prop_a.scale = Vector3.ONE * 1.45
	_prop_a.position = Vector3(0.0, -1.6, 0.0)
	_clamp_model_emission(_prop_a, 0.58)
	add_child(_prop_a)
	for q: Array in [
		["hall", -7.4, -4.4, 4.2, 0.35], ["hall", 7.8, -5.6, 4.8, -0.30],
		["house", -6.4, 0.6, 3.0, 0.7], ["house", 6.6, 0.2, 3.2, -0.6], ["house", -3.8, -6.6, 3.6, 0.2], ["house", 3.4, -7.0, 3.4, -0.2],
		["entertainment", -5.2, 3.6, 2.5, 0.5], ["entertainment", 5.6, 3.4, 2.5, -0.5],
		["factory", -11.4, -1.4, 3.6, 0.6], ["factory", 11.6, -2.0, 3.6, -0.5],
		["homes", -12.5, -12.0, 5.0, 0.4], ["homes", 1.0, -15.0, 5.6, 0.0], ["homes", 14.0, -13.0, 5.2, -0.4], ["hall", 0.0, -14.0, 6.0, 0.0],
	]:
		var block: MeshInstance3D
		match str(q[0]):
			"hall":
				block = CityKit.make_hall(accent)
			"homes":
				block = CityKit.make_homes(accent)
			_:
				block = CityKit.make_building(str(q[0]), accent)
		block.scale = Vector3.ONE * float(q[3])
		_place(block, h, q[1], q[2], q[4], 0.10)
		_city_mats.append(block.material_override as ShaderMaterial)
	for p: Array in [[-9.8, 2.8, 1.5, 0], [10.2, 2.4, 1.6, 2], [-15.5, -5.0, 2.0, 4], [16.0, -6.0, 2.0, 1], [-8.4, -9.2, 1.8, 3], [9.6, -10.0, 1.8, 5]]:
		_place(FloraKit.make_tree(int(p[3]), float(p[2])), h, p[0], p[1], float(p[3]))
	for p: Array in [[-4.4, -3.6], [4.4, -3.8], [-8.4, 1.8], [8.6, 1.6]]:
		_place(FloraKit.make_flowers(absi(int(p[0])), 1.3), h, p[0], p[1], p[0], 0.0)

	# Droplet lanterns the tribes let rise for the feast.
	var lamp: StandardMaterial3D = StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.albedo_color = Color(1.0, 0.66, 0.30)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.60, 0.24)
	lamp.emission_energy_multiplier = 0.8
	for i: int in range(18):
		var lantern: MeshInstance3D = CityKit.make_droplet(0.09 + 0.03 * float(i % 3), lamp)
		add_child(lantern)
		_lanterns.append(lantern)

	_prop_b = PartMeshFactory.build_creature_actor(GameState.vehicle_dna)
	_prop_b.scale = Vector3.ONE * 0.55
	_prop_b.position = Vector3(4.35, 0.16, 0.0)
	add_child(_prop_b)
	for p: Vector2 in [Vector2(-2.6, 1.9), Vector2(-1.7, 2.7), Vector2(2.4, 2.1), Vector2(1.5, 2.8)]:
		var guest: Node3D = PartMeshFactory.build_creature_actor(GameState.active_creature_dna)
		guest.position = Vector3(p.x, CITY_PLAZA_Y, p.y)
		guest.rotation.y = atan2(-p.x, -p.y)
		guest.scale = Vector3.ONE * 0.40
		add_child(guest)
		_dancers.append(guest)
	_accent_light = OmniLight3D.new()
	_accent_light.light_color = Color(1.0, 0.70, 0.38)
	_accent_light.omni_range = 9.0
	_accent_light.position = Vector3(0.0, 2.6, 3.4)
	add_child(_accent_light)
	_add_ambient_particles(Vector3(0.0, 2.4, 0.0), Vector3(8.0, 2.0, 5.0), Vector3(0.0, 1.0, 0.0), Color(1.0, 0.76, 0.42), Color(0.55, 0.94, 0.86), 36, 0.08, 0.10, 0.35)


## Chapter 5: the player's planet below, the fading Erstes Leuchten ahead, drops of light leading the way.
func _build_launch_scene(env: Environment, sun: DirectionalLight3D) -> void:
	LookKit.apply_environment(env, "space")
	env.adjustment_contrast = 1.06
	LookKit.apply_sun(sun, "space", false)
	sun.rotation_degrees = Vector3(-58.0, -24.0, 0.0)
	sun.light_energy = 1.7
	LookKit.add_rim_light(self, sun, Color(1.0, 0.62, 0.34), 0.60)
	_add_ink_sky(1.1, 1.0)
	_set_shot(Vector3(-0.8, 1.6, 10.5), Vector3(-0.4, 3.0, 9.4), Vector3(0.0, 1.8, -2.0), Vector3(1.4, 4.4, -6.0), 54.0, -0.8)

	_first_light = _make_first_light(2.3, 0.85)
	_first_light.position = LAUNCH_CORE_POS
	add_child(_first_light)

	# Same globe the player ruled a moment ago.
	var globe: Node3D = Node3D.new()
	globe.name = "LaunchHomeGlobe"
	globe.position = Vector3(-1.0, -13.4, -8.0)
	# Turns a stretch of coastline into view.
	globe.quaternion = Quaternion(Vector3(-0.607, 0.378, 0.700).normalized(), Vector3(0.0, 0.97, 0.24).normalized())
	globe.scale = Vector3.ONE * 1.25
	add_child(globe)
	CivGlobe.build_planet_visuals(globe)
	# This close the cloud shell would hide the continents.
	var clouds: Node3D = globe.get_node_or_null("PlanetClouds") as Node3D
	if clouds != null:
		clouds.visible = false
	_register_spin(globe, Vector3(0.0, 0.025, 0.0))

	for i: int in range(LAUNCH_TRAIL_COUNT):
		var bead: MeshInstance3D = _make_light_body("LaunchTrailDrop_%d" % i, 16, 12)
		(bead.material_override as ShaderMaterial).set_shader_parameter("tip", 0.6)
		add_child(bead)
		_drips.append(bead)

	_add_ambient_particles(Vector3(0.0, 2.4, -3.5), Vector3(8.5, 4.5, 4.5), Vector3(0.0, -1.0, 0.0), Color(0.55, 0.95, 0.92), Color(1.0, 0.84, 0.58), 40, 0.07, 0.25, 0.8)

	_prop_a = Node3D.new()
	add_child(_prop_a)
	# The ship the player designed, not a stock model.
	var hero_ship: Node3D = PartMeshFactory.build_creature_actor(GameState.spaceship_dna)
	hero_ship.scale = Vector3.ONE * 1.35
	hero_ship.position = Vector3(0.0, 0.35, 0.0)
	_clamp_model_emission(hero_ship, 0.68)
	_prop_a.add_child(hero_ship)
	var plume: MeshInstance3D = _make_plume_cone(0.34, 0.03, 2.9, _make_plume_material(Color(0.52, 0.98, 0.90, 0.92), Color(0.10, 0.52, 0.62, 0.85), 0.70, 2.9))
	plume.rotation_degrees.x = 180.0
	plume.position = Vector3(0.0, -1.35, 0.0)
	_prop_a.add_child(plume)
	var launch_halo: MeshInstance3D = _make_glow_ring("SpaceLaunchDriveHalo", 0.62, 0.70, Color(0.32, 0.95, 0.90, 0.44))
	launch_halo.position = Vector3(0.0, -0.22, 0.0)
	_prop_a.add_child(launch_halo)
	_register_spin(launch_halo, Vector3(0.0, 1.4, 0.0))
	var warp_ring: MeshInstance3D = _make_glow_ring("SpaceLaunchWarpRing", 0.94, 0.99, Color(0.32, 0.96, 0.92, 0.18))
	warp_ring.position = Vector3(0.0, -0.80, 0.0)
	_prop_a.add_child(warp_ring)
	_register_spin(warp_ring, Vector3(0.0, -0.9, 0.0))
	for si: int in range(3):
		var spark: MeshInstance3D = MeshInstance3D.new()
		spark.name = "SpaceLaunchSpark_%d" % si
		var sp_mesh: SphereMesh = SphereMesh.new()
		sp_mesh.radius = 0.075 - float(si) * 0.018
		sp_mesh.height = sp_mesh.radius * 2.0
		sp_mesh.radial_segments = 12
		sp_mesh.rings = 8
		spark.mesh = sp_mesh
		var sp_mat: StandardMaterial3D = StandardMaterial3D.new()
		sp_mat.albedo_color = Color(0.50, 0.96, 0.92, 0.78 - float(si) * 0.20)
		sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sp_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sp_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		spark.material_override = sp_mat
		spark.position = Vector3([0.20, -0.24, 0.14][si], -1.1 - float(si) * 0.55, 0.0)
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_prop_a.add_child(spark)
		_register_drift(spark, Vector3(0.08, 0.14, 0.08), 2.2 + float(si) * 0.5, float(si) * 1.4, 0.0)
	_accent_light = OmniLight3D.new()
	_accent_light.light_color = Color(0.40, 0.94, 0.88)
	_accent_light.omni_range = 7.0
	_accent_light.position = Vector3(0.6, 0.2, 2.2)
	_prop_a.add_child(_accent_light)
	_update_launch_scene(0.0)


static func _launch_path(t: float) -> Vector3:
	# Straight up at first, then bending towards the core.
	var a: Vector3 = Vector3(-0.6, -1.6, -1.0).lerp(Vector3(-0.8, 4.2, -2.0), t)
	var b: Vector3 = Vector3(-0.8, 4.2, -2.0).lerp(LAUNCH_CORE_POS, t)
	return a.lerp(b, t)


func _update_launch_scene(prog: float) -> void:
	var s: float = 0.62 * (0.35 * prog + 0.65 * prog * prog)
	var pos: Vector3 = _launch_path(s)
	var heading: Vector3 = (_launch_path(s + 0.02) - pos).normalized()
	_prop_a.position = pos
	_prop_a.quaternion = Quaternion(Vector3.UP, Vector3.UP.lerp(heading, 0.75).normalized())
	for i: int in range(_drips.size()):
		var u: float = fposmod(float(i) / float(_drips.size()) - _time * 0.018, 1.0)
		var bead: MeshInstance3D = _drips[i]
		bead.visible = u > s + 0.10 and u < 0.94
		bead.position = _launch_path(u) + Vector3(sin(float(i) * 2.3) * 0.35, cos(float(i) * 1.7) * 0.28, 0.0)
		bead.scale = Vector3.ONE * (0.06 + 0.16 * u) * (0.8 + 0.2 * sin(_time * 2.0 + float(i)))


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
			_build_origin_scene(env, sun)

		"landfall":
			_build_landfall_scene(env, sun)
		"first_fire":
			_build_fire_scene(env, sun)
		"first_city":
			_build_city_scene(env, sun)
		"space_launch":
			_build_launch_scene(env, sun)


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
				"title": "KAPITEL 2: DER ERSTE SCHRITT",
				"body": "Das Wasser ist „%s“ zu eng geworden. Auf wackligen Beinen trägt deine Spezies ihr Leuchten an die Küste von %s. Im Sand liegen alte Knochen, im Gras raschelt es, und niemand hier kennt euch." % [GameState.species_name, GameState.planet_name],
				"badge": "Konsequenz (Zelle): " + GameState.get_trait_label(ct),
				"badge_color": _trait_accent(ct),
			}
		"first_fire":
			var crt: int = int(GameState.consequence_history.get("creature", GameState.TraitColor.BLUE))
			return {
				"icon": "campfire",
				"badge_icon": _trait_icon_name(crt),
				"title": "KAPITEL 3: ERSTER FUNKE",
				"body": "Am alten Weckstein schlägt „%s“ den ersten Funken. Das Feuer glimmt wie der Tropfen, aus dem ihr kamt. Wer sich daran wärmt, bleibt. So wird aus der Herde ein Stamm." % GameState.species_name,
				"badge": "Konsequenz (Kreatur): " + GameState.get_trait_label(crt),
				"badge_color": _trait_accent(crt),
			}
		"first_city":
			var trt: int = int(GameState.consequence_history.get("tribal", GameState.TraitColor.BLUE))
			return {
				"icon": "city",
				"badge_icon": _trait_icon_name(trt),
				"title": "KAPITEL 4: STADT AUS LICHT",
				"body": "Fünf Stämme feiern zusammen, und keiner will mehr nach Hause. Aus Hütten wachsen Türme, aus Pfaden Straßen, und abends leuchtet %s zum ersten Mal von selbst. Jetzt müssen Städte lernen, Nachbarn zu sein." % GameState.planet_name,
				"badge": "Konsequenz (Stamm): " + GameState.get_trait_label(trt),
				"badge_color": _trait_accent(trt),
			}
		"space_launch":
			var arch: Dictionary = GameState.get_archetype_info(GameState.get_current_archetype())
			return {
				"icon": "galaxy",
				"badge_icon": str(arch.get("icon", "star")),
				"title": "KAPITEL 5: DEM LEUCHTEN ENTGEGEN",
				"body": "%s ist geeint und blickt nach oben. Im Kern der Galaxie wird das Erste Leuchten schwächer, aus dem einst alles Leben tropfte. Dein Schiff hebt ab, um es zu finden und neu zu entfachen." % GameState.planet_name,
				"badge": "Strömung: %s – %s" % [str(arch.get("name", "Treibgut")), str(arch.get("superpower_name", "Quellschub"))],
				"badge_color": UITheme.ACCENT_PURPLE,
			}
		"meteor_intro", _:
			var is_carn: bool = GameState.starter_diet == "carnivore"
			return {
				"icon": "planet",
				"badge_icon": "meat" if is_carn else "leaf",
				"title": "KAPITEL 1: DER ERSTE TROPFEN",
				"body": "Im Herzen der Galaxie brennt das Erste Leuchten, und manchmal tropft es. Ein einziger Tropfen fällt in den dunklen Ozean von %s. Wo er versinkt, wird es hell, und eine erste Zelle erwacht: „%s“." % [GameState.planet_name, GameState.species_name],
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
	if _cam != null and is_instance_valid(_cam) and not _shot.is_empty():
		_update_shot(prog)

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
			_update_origin_scene()
		"landfall":
			if _prop_a != null and is_instance_valid(_prop_a):
				_prop_a.position.x = lerpf(-4.5, 0.6, prog)
				_prop_a.position.y = maxf(-0.30, _landfall_ground_y(_prop_a.position.x, _prop_a.position.z))
				var anim: ProceduralAnimator = _prop_a.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
				if anim != null and is_instance_valid(anim):
					anim.move_speed = 2.6
			if _prop_b != null and is_instance_valid(_prop_b):
				_prop_b.position.y = _landfall_ground_y(_prop_b.position.x, _prop_b.position.z) + absf(sin(_time * 4.0)) * 0.10
		"first_fire":
			if _prop_a != null and is_instance_valid(_prop_a):
				# It catches slowly, then stands tall.
				var caught: float = smoothstep(0.0, 0.35, prog)
				_prop_a.scale = Vector3.ONE * (0.35 + 0.65 * caught)
				_flame_mat.set_shader_parameter("strength", 0.6 + 0.6 * caught)
			if _fire_light != null and is_instance_valid(_fire_light):
				_fire_light.light_energy = (1.2 + 2.4 * smoothstep(0.0, 0.35, prog)) * (1.0 + sin(_time * 11.0) * 0.07 + sin(_time * 17.3) * 0.05)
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
			for i: int in range(_city_mats.size()):
				var lit: float = smoothstep(0.0, 0.16, prog - 0.04 * float((i * 5) % _city_mats.size()))
				_city_mats[i].set_shader_parameter("window_glow", 0.10 + 2.0 * lit)
				_city_mats[i].set_shader_parameter("lamp_glow", 0.20 + 1.0 * lit)
			for i: int in range(_lanterns.size()):
				var rise: float = maxf(0.0, _time - 0.8 - 0.12 * float(i))
				var turn: float = float(i) * 2.4
				_lanterns[i].visible = rise > 0.0
				_lanterns[i].position = Vector3(cos(turn) * (2.6 + 0.35 * float(i % 9)) + sin(_time * 0.7 + turn) * 0.2, 0.4 + rise * (0.75 + 0.09 * float(i % 5)), sin(turn) * 3.0 - 0.8)
			for i: int in range(_dancers.size()):
				_dancers[i].position.y = CITY_PLAZA_Y + absf(sin(_time * 5.0 + float(i) * 1.3)) * 0.16
		"space_launch":
			if _prop_a != null and is_instance_valid(_prop_a):
				_update_launch_scene(prog)

	if _cam != null and is_instance_valid(_cam):
		for quad: MeshInstance3D in _facing_quads:
			var quad_scale: Vector3 = quad.scale
			quad.global_basis = _cam.global_basis * Basis.from_scale(quad.get_parent_node_3d().global_basis.get_scale() * quad_scale)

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
