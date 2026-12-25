extends Node3D

var _root_margin: MarginContainer
var _canvas: CanvasLayer
var _cam: Camera3D
var _nebula: MeshInstance3D
var _galaxy_pivot: Node3D
var _planet_nodes: Array[Node3D] = []
var _planet_surfaces: Array[Node3D] = []
var _hero_clouds: MeshInstance3D
var _gas_ring: Node3D
var _hero_orbital_halo: MeshInstance3D = null
var _planet_base_scales: Array[float] = []
var _planet_radii: Array[float] = []
var _planet_pulse: Array[float] = []
var _orbiters: Array[Dictionary] = []
var _stardust: CPUParticles3D
var _stardust_tex: ImageTexture
var _shooting_stars: Array[Dictionary] = []
var _shoot_timer: float = 1.1
var _hover_ring: MeshInstance3D
var _hovered_planet_idx: int = -1
var _ripple_rings: Array[Dictionary] = []
var _ripple_mesh: TorusMesh
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _is_portrait_view: bool = false
const PORTRAIT_PIVOT_Y: float = -2.85
var _last_tap_ms: int = -1000
var _active_modal_tweens: Dictionary = {}
var _time: float = 0.0

var _menu_card: PanelContainer
var _menu_card_style: StyleBoxFlat
var _menu_cv: VBoxContainer
var _menu_cta_v: VBoxContainer
var _menu_eyebrow_lbl: Label
var _align_v: VBoxContainer
var _title_lbl: Label
var _sub_lbl: Label
var _dock_pad: MarginContainer
var _dock_row: HFlowContainer
var _last_dock_diam: float = -1.0

var _idle_banner: PanelContainer
var _idle_title_lbl: Label
var _idle_amounts_lbl: Label
var _idle_claim_btn: Button
var _idle_toast: PanelContainer
var _idle_toast_lbl: Label
var _idle_tween: Tween
var _weekly_pill: PanelContainer
var _weekly_style: StyleBoxFlat
var _weekly_icon: TextureRect
var _weekly_lbl: Label
var _weekly_bar_track: ColorRect
var _weekly_bar_fill: ColorRect
var _sw_status_chip: Button
var _sw_status_dot: Panel
var _sw_dot_style: StyleBoxFlat
var _sw_status_lbl: Label
var _sw_chip_style: StyleBoxFlat

var _continue_btn: Button
var _new_planet_modal: ColorRect
var _new_planet_card: PanelContainer
var _phases_modal: ColorRect
var _phases_card: PanelContainer
var _settings_modal: ColorRect
var _settings_card: PanelContainer
var _gloopedia_modal: GloopediaModal
var _timeline_modal: TimelineModal

var _species_edit: LineEdit
var _planet_edit: LineEdit
var _chosen_diet: String = "herbivore"
var _chosen_diff: String = "normal"
var _chosen_start_stage: int = GameState.Stage.CELL
var _diet_herb_btn: Button
var _diet_carn_btn: Button
var _diff_btn: Button
var _control_btn: Button
var _orient_btn: Button
var _audio_btn: Button
var _world_mode_btn: Button
var _handle_edit: LineEdit
var _server_url_edit: LineEdit
var _connect_btn: Button
var _sw_url_feedback_lbl: Label


func _ready() -> void:
	_rng.seed = 20080907
	TouchInput.set_gameplay_capture(false)
	_build_3d_galaxy_backdrop()
	_build_ui()
	LayoutManager.layout_changed.connect(_on_layout_changed)
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and is_instance_valid(swm) and swm.has_signal("connection_changed"):
		if not swm.is_connected("connection_changed", _on_shared_world_connection_changed):
			swm.connect("connection_changed", _on_shared_world_connection_changed)
	_refresh_shared_world_status()
	_on_layout_changed(LayoutManager.get_layout_info())


func _exit_tree() -> void:
	if is_instance_valid(LayoutManager) and LayoutManager.layout_changed.is_connected(_on_layout_changed):
		LayoutManager.layout_changed.disconnect(_on_layout_changed)
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and is_instance_valid(swm) and swm.has_signal("connection_changed"):
		if swm.is_connected("connection_changed", _on_shared_world_connection_changed):
			swm.disconnect("connection_changed", _on_shared_world_connection_changed)
	for key: Variant in _active_modal_tweens.keys():
		var tw: Variant = _active_modal_tweens[key]
		if tw is Tween and is_instance_valid(tw):
			(tw as Tween).kill()
	_active_modal_tweens.clear()
	if _idle_tween != null and is_instance_valid(_idle_tween):
		_idle_tween.kill()
		_idle_tween = null
	if _stardust != null and is_instance_valid(_stardust):
		_stardust.emitting = false
	_hero_orbital_halo = null
	_hovered_planet_idx = -1
	_shooting_stars.clear()
	_ripple_rings.clear()
	_planet_nodes.clear()
	_planet_surfaces.clear()
	_hero_clouds = null
	_gas_ring = null
	_planet_base_scales.clear()
	_planet_radii.clear()
	_planet_pulse.clear()
	_orbiters.clear()
	_stardust_tex = null
	_ripple_mesh = null


func _make_soft_dot_texture(size_px: int = 32) -> ImageTexture:
	var img: Image = Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var center: float = (float(size_px) - 1.0) * 0.5
	var inv_r: float = 1.0 / maxf(1.0, center)
	for y: int in range(size_px):
		for x: int in range(size_px):
			var dx: float = (float(x) - center) * inv_r
			var dy: float = (float(y) - center) * inv_r
			var dist: float = sqrt(dx * dx + dy * dy)
			var core: float = pow(clampf(1.0 - dist, 0.0, 1.0), 2.2)
			var halo: float = pow(clampf(1.0 - dist * 0.92, 0.0, 1.0), 4.0)
			var a: float = clampf(core * 0.85 + halo * 0.45, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _build_cosmic_fx() -> void:
	# Gently drifting cosmic stardust motes across the backdrop
	_stardust_tex = _make_soft_dot_texture(32)
	_stardust = CPUParticles3D.new()
	_stardust.name = "CosmicStardust"
	_stardust.position = Vector3(1.2, 0.4, -7.5)
	_stardust.amount = 54
	_stardust.lifetime = 9.0
	_stardust.preprocess = 6.0
	_stardust.speed_scale = 0.65
	_stardust.randomness = 0.65
	_stardust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_stardust.emission_box_extents = Vector3(14.0, 8.5, 5.5)
	_stardust.direction = Vector3(0.35, 0.65, 0.0)
	_stardust.spread = 55.0
	_stardust.gravity = Vector3.ZERO
	_stardust.initial_velocity_min = 0.14
	_stardust.initial_velocity_max = 0.42
	_stardust.scale_amount_min = 0.45
	_stardust.scale_amount_max = 1.45

	var dust_quad: QuadMesh = QuadMesh.new()
	dust_quad.size = Vector2(0.18, 0.18)
	var dust_mat: StandardMaterial3D = StandardMaterial3D.new()
	dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dust_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dust_mat.vertex_color_use_as_albedo = true
	dust_mat.albedo_texture = _stardust_tex
	dust_mat.albedo_color = Color(0.92, 0.98, 1.0, 0.85)
	dust_quad.material = dust_mat
	_stardust.mesh = dust_quad

	var grad: Gradient = Gradient.new()
	grad.set_color(0, Color(0.65, 0.92, 1.0, 0.0))
	grad.add_point(0.22, Color(0.72, 0.96, 1.0, 0.68))
	grad.add_point(0.55, Color(1.0, 0.96, 0.84, 0.56))
	grad.set_color(grad.get_point_count() - 1, Color(0.65, 0.86, 1.0, 0.0))
	_stardust.color_ramp = grad
	add_child(_stardust)

	# Pooled diagonal shooting stars streaking cleanly across the distant backdrop
	_shooting_stars.clear()
	for i: int in range(3):
		var streak_root: Node3D = Node3D.new()
		streak_root.name = "ShootingStar_%d" % i
		streak_root.visible = false

		var core: MeshInstance3D = MeshInstance3D.new()
		var core_m: CapsuleMesh = CapsuleMesh.new()
		core_m.radius = 0.032
		core_m.height = 1.9
		core_m.radial_segments = 6
		core_m.rings = 2
		core.mesh = core_m
		core.rotation_degrees.z = 90.0
		var core_mat: StandardMaterial3D = StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		core_mat.albedo_color = Color(0.95, 0.99, 1.0, 0.0)
		core.material_override = core_mat
		streak_root.add_child(core)

		var tail: MeshInstance3D = MeshInstance3D.new()
		var tail_m: CylinderMesh = CylinderMesh.new()
		tail_m.top_radius = 0.004
		tail_m.bottom_radius = 0.048
		tail_m.height = 3.6
		tail_m.radial_segments = 6
		tail.mesh = tail_m
		tail.rotation_degrees.z = 90.0
		tail.position = Vector3(-2.1, 0.0, 0.0)
		var tail_mat: StandardMaterial3D = StandardMaterial3D.new()
		tail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		tail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		tail_mat.albedo_color = Color(0.45, 0.88, 1.0, 0.0)
		tail.material_override = tail_mat
		streak_root.add_child(tail)

		add_child(streak_root)
		_shooting_stars.append({
			"node": streak_root,
			"core_mat": core_mat,
			"tail_mat": tail_mat,
			"active": false,
			"age": 0.0,
			"life": 1.0,
			"start": Vector3.ZERO,
			"vel": Vector3.ZERO,
		})

	# Shared torus mesh + hover ring for tactile planet hover/tap ripple feedback
	_ripple_mesh = TorusMesh.new()
	_ripple_mesh.inner_radius = 0.92
	_ripple_mesh.outer_radius = 1.0
	_ripple_mesh.rings = 36
	_ripple_mesh.ring_segments = 12

	_hover_ring = MeshInstance3D.new()
	_hover_ring.name = "PlanetHoverRing"
	_hover_ring.mesh = _ripple_mesh
	var hmat: StandardMaterial3D = StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	hmat.albedo_color = Color(0.42, 0.94, 1.0, 0.42)
	_hover_ring.material_override = hmat
	_hover_ring.visible = false
	add_child(_hover_ring)


func _safe_nonneg_int(val: Variant) -> int:
	if val is float and not is_finite(float(val)):
		return 0
	if val is int or val is float:
		return maxi(0, int(val))
	return 0


func _spawn_shooting_star() -> void:
	for s: Dictionary in _shooting_stars:
		if not bool(s["active"]):
			var node: Node3D = s["node"] as Node3D
			if node == null or not is_instance_valid(node):
				continue
			var start_x: float = _rng.randf_range(-16.0, -4.0)
			var start_y: float = _rng.randf_range(4.8, 10.2)
			var start_z: float = _rng.randf_range(-18.5, -13.0)
			var vx: float = _rng.randf_range(16.0, 24.0)
			var vy: float = _rng.randf_range(-8.8, -5.0)
			var vel: Vector3 = Vector3(vx, vy, 0.0)
			node.position = Vector3(start_x, start_y, start_z)
			node.rotation = Vector3(0.0, 0.0, atan2(vy, vx))
			var sc: float = _rng.randf_range(0.75, 1.25)
			node.scale = Vector3(sc, sc, sc)
			node.visible = true
			s["active"] = true
			s["age"] = 0.0
			s["life"] = _rng.randf_range(0.85, 1.25)
			s["start"] = Vector3(start_x, start_y, start_z)
			s["vel"] = vel
			return


func _spawn_planet_ripple(planet_idx: int) -> void:
	if planet_idx < 0 or planet_idx >= _planet_nodes.size() or planet_idx >= _planet_radii.size() or planet_idx >= _planet_pulse.size() or _ripple_mesh == null:
		return
	var pn: Node3D = _planet_nodes[planet_idx]
	if pn == null or not is_instance_valid(pn):
		return
	var rad: float = _planet_radii[planet_idx]
	if not is_finite(rad) or rad <= 0.0:
		return
	_planet_pulse[planet_idx] = 1.0
	for k: int in range(2):
		var ring: MeshInstance3D = MeshInstance3D.new()
		ring.mesh = _ripple_mesh
		var rmat: StandardMaterial3D = StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		rmat.albedo_color = Color(0.50, 0.96, 1.0, 0.85) if k == 0 else Color(1.0, 0.86, 0.45, 0.72)
		ring.material_override = rmat
		add_child(ring)
		ring.global_position = pn.global_position
		if _cam != null and is_instance_valid(_cam) and ring.global_position.distance_squared_to(_cam.global_position) > 1e-6:
			ring.look_at(_cam.global_position, Vector3.UP)
			ring.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		ring.scale = Vector3.ONE * (rad * 1.05)
		ring.visible = (k == 0)
		_ripple_rings.append({
			"node": ring,
			"mat": rmat,
			"planet_idx": planet_idx,
			"base_rad": rad * (1.05 + float(k) * 0.08),
			"age": -float(k) * 0.08,
			"life": 0.62,
		})


func _make_fresnel_atmosphere(rad: float, rim_color: Color, power: float = 3.4, intensity: float = 0.85) -> MeshInstance3D:
	# Reuse the shared Round 26-C cull_front Rayleigh limb shader on a 1.11x shell
	# (aligned with civ_globe_nav/space_stage so the limb sits near nv ~= 0.43 and feathers to 0.0).
	var atmo_radius: float = rad * 1.11
	var atmo_sm: SphereMesh = SphereMesh.new()
	atmo_sm.radius = atmo_radius
	atmo_sm.height = atmo_radius * 2.0
	atmo_sm.radial_segments = 64
	atmo_sm.rings = 32
	var atmo: MeshInstance3D = MeshInstance3D.new()
	atmo.mesh = atmo_sm
	var am: ShaderMaterial = ShaderMaterial.new()
	var sh: Shader = load("res://src/shaders/planet_atmosphere.gdshader") as Shader
	if sh != null:
		am.shader = sh
	am.set_shader_parameter("atmosphere_color", rim_color)
	am.set_shader_parameter("power", power)
	am.set_shader_parameter("intensity", intensity)
	atmo.material_override = am
	return atmo


func _make_orbit_hairline(orbit_r: float, alpha: float = 0.18) -> MeshInstance3D:
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = maxf(0.05, orbit_r - 0.008)
	tm.outer_radius = orbit_r + 0.008
	tm.rings = 72
	tm.ring_segments = 8
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = tm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(0.36, 0.90, 1.0, alpha)
	mi.material_override = mat
	return mi


func _build_3d_galaxy_backdrop() -> void:
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.05, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.48, 0.68, 0.88)
	env.ambient_light_energy = 0.50
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.86
	env.glow_enabled = true
	env.glow_intensity = 0.16
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.38
	env_node.environment = env
	add_child(env_node)

	_cam = Camera3D.new()
	add_child(_cam)
	_cam.look_at_from_position(Vector3(0.0, 2.8, 8.2), Vector3(1.2, 0.0, 0.0))

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35.0, 28.0, 0.0)
	sun.light_energy = 0.88
	sun.light_color = Color(0.96, 0.94, 0.92)
	add_child(sun)

	# Fullscreen High-Res Hand-Painted Spiral Galaxy Panorama (camera-plane aligned -> zero cutoff at any aspect)
	_nebula = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(128.0, 72.0)
	_nebula.mesh = quad
	_nebula.material_override = AssetLib.make_galaxy_material()
	add_child(_nebula)
	_update_nebula_framing(false)

	_build_cosmic_fx()

	# 3 Distinct Orbiting Clickable 3D Worlds (Gaia Hero, Ringed Gas Giant, Icy World)
	_galaxy_pivot = Node3D.new()
	_galaxy_pivot.position = Vector3(2.2, 0.0, 0.0)
	add_child(_galaxy_pivot)

	var p_configs: Array[Dictionary] = [
		{
			"pos": Vector3(0.0, 0.1, 0.0),
			"rad": 1.48,
			"variant": "gaia",
			"rim": Color(0.28, 0.85, 1.0, 1.0),
			"power": 3.4,
			"intensity": 0.62,
			"clouds": true,
			"ring": false,
		},
		{
			"pos": Vector3(3.85, 0.82, -2.65),
			"rad": 0.68,
			"variant": "gas",
			"rim": Color(1.0, 0.78, 0.42, 1.0),
			"power": 3.2,
			"intensity": 0.58,
			"clouds": false,
			"ring": true,
		},
		{
			"pos": Vector3(-2.95, -0.52, -2.40),
			"rad": 0.64,
			"variant": "ice",
			"rim": Color(0.46, 0.90, 1.0, 1.0),
			"power": 3.6,
			"intensity": 0.56,
			"clouds": false,
			"ring": false,
		},
	]
	for cfg: Dictionary in p_configs:
		var p_root: Node3D = Node3D.new()
		p_root.position = cfg["pos"] as Vector3
		_galaxy_pivot.add_child(p_root)
		var rad: float = float(cfg["rad"])
		var surf_sm: SphereMesh = SphereMesh.new()
		surf_sm.radius = rad
		surf_sm.height = rad * 2.0
		surf_sm.radial_segments = 64
		surf_sm.rings = 32
		var planet_mesh: MeshInstance3D = MeshInstance3D.new()
		planet_mesh.mesh = surf_sm
		planet_mesh.material_override = AssetLib.make_planet_material_variant(str(cfg["variant"]))
		p_root.add_child(planet_mesh)

		if bool(cfg["clouds"]):
			var cloud_sm: SphereMesh = SphereMesh.new()
			cloud_sm.radius = rad * 1.028
			cloud_sm.height = rad * 2.056
			cloud_sm.radial_segments = 64
			cloud_sm.rings = 32
			var clouds: MeshInstance3D = MeshInstance3D.new()
			clouds.mesh = cloud_sm
			clouds.material_override = AssetLib.make_clouds_material()
			clouds.rotation.y = 0.8
			p_root.add_child(clouds)
			_hero_clouds = clouds

		var atmo: MeshInstance3D = _make_fresnel_atmosphere(
			rad,
			cfg["rim"] as Color,
			float(cfg["power"]),
			float(cfg["intensity"])
		)
		p_root.add_child(atmo)

		if bool(cfg["ring"]):
			# Preserve gas_giant_ring's translucent PBR bands (white tint, null override)
			var ring_glb: Node3D = AssetLib.spawn_model("gas_giant_ring", rad * 0.78)
			if ring_glb != null:
				ring_glb.rotation_degrees = Vector3(20.0, 0.0, -14.0)
				StoryCutscene._clamp_model_emission(ring_glb, 0.45)
				p_root.add_child(ring_glb)
				_gas_ring = ring_glb

		_planet_nodes.append(p_root)
		_planet_surfaces.append(planet_mesh)
		_planet_base_scales.append(1.0)
		_planet_radii.append(rad)
		_planet_pulse.append(0.0)

	# Delicate Aqua-Cyan orbital halo around the Hero Gaia planet
	if not _planet_nodes.is_empty():
		var hh_mesh: TorusMesh = TorusMesh.new()
		hh_mesh.inner_radius = 1.62
		hh_mesh.outer_radius = 1.69
		hh_mesh.rings = 48
		hh_mesh.ring_segments = 10
		var hh_mat: StandardMaterial3D = StandardMaterial3D.new()
		hh_mat.albedo_color = Color(0.32, 0.94, 1.0, 0.26)
		hh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hh_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hh_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		hh_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var hero_halo: MeshInstance3D = MeshInstance3D.new()
		hero_halo.name = "MenuHeroOrbitalHalo"
		hero_halo.mesh = hh_mesh
		hero_halo.material_override = hh_mat
		hero_halo.rotation_degrees = Vector3(18.0, 0.0, -12.0)
		hero_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_planet_nodes[0].add_child(hero_halo)
		_hero_orbital_halo = hero_halo

	# 3 Delicate Cosmic Orbiters circling the Hero Planet on hairline cyan rings
	var hero_pos: Vector3 = p_configs[0]["pos"] as Vector3
	var orb_defs: Array[Dictionary] = [
		{
			"name": "spaceship_hero",
			"scale": 0.24,
			"radius": 1.92,
			"tilt": Vector3(0.24, 0.0, -0.14),
			"speed": 0.50,
			"phase": 0.35,
			"self_spin": Vector3.ZERO,
			"mode": "ship",
		},
		{
			"name": "space_station",
			"scale": 0.16,
			"radius": 2.26,
			"tilt": Vector3(-0.34, 0.0, 0.28),
			"speed": -0.28,
			"phase": 2.45,
			"self_spin": Vector3(0.0, 0.75, 0.0),
			"mode": "station",
		},
		{
			"name": "asteroid_rock",
			"scale": 0.15,
			"radius": 2.62,
			"tilt": Vector3(0.46, 0.0, 0.40),
			"speed": 0.20,
			"phase": 4.55,
			"self_spin": Vector3(0.32, 0.54, 0.26),
			"mode": "moon",
		},
	]
	for od: Dictionary in orb_defs:
		var orbit_plane: Node3D = Node3D.new()
		orbit_plane.position = hero_pos
		orbit_plane.rotation = od["tilt"] as Vector3
		_galaxy_pivot.add_child(orbit_plane)

		var orbit_r: float = float(od["radius"])
		var ring_line: MeshInstance3D = _make_orbit_hairline(orbit_r, 0.18)
		orbit_plane.add_child(ring_line)

		var holder: Node3D = Node3D.new()
		orbit_plane.add_child(holder)

		var m_name: String = str(od["name"])
		var model_node: Node3D = AssetLib.spawn_model(m_name, float(od["scale"]))
		if model_node != null:
			holder.add_child(model_node)
			StoryCutscene._clamp_model_emission(model_node, 0.60)

		if str(od["mode"]) == "ship":
			# Subtle glowing aqua thruster bead trailing beneath/aft of the hero saucer
			var thruster: MeshInstance3D = MeshInstance3D.new()
			var th_m: SphereMesh = SphereMesh.new()
			th_m.radius = 0.042
			th_m.height = 0.084
			th_m.radial_segments = 16
			th_m.rings = 10
			thruster.mesh = th_m
			var th_mat: StandardMaterial3D = StandardMaterial3D.new()
			th_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			th_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			th_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			th_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			th_mat.albedo_color = Color(0.36, 0.96, 1.0, 0.95)
			thruster.material_override = th_mat
			thruster.position = Vector3(0.0, -0.06, 0.22)
			holder.add_child(thruster)

			var halo: MeshInstance3D = MeshInstance3D.new()
			var hl_m: SphereMesh = SphereMesh.new()
			hl_m.radius = 0.095
			hl_m.height = 0.19
			hl_m.radial_segments = 16
			hl_m.rings = 10
			halo.mesh = hl_m
			var hl_mat: StandardMaterial3D = StandardMaterial3D.new()
			hl_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			hl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			hl_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			hl_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			hl_mat.albedo_color = Color(0.24, 0.88, 1.0, 0.34)
			halo.material_override = hl_mat
			halo.position = Vector3(0.0, -0.06, 0.24)
			holder.add_child(halo)

			var ufo_halo: MeshInstance3D = MeshInstance3D.new()
			ufo_halo.name = "MenuUfoHalo"
			var uh_torus: TorusMesh = TorusMesh.new()
			uh_torus.inner_radius = 0.24
			uh_torus.outer_radius = 0.29
			uh_torus.rings = 28
			uh_torus.ring_segments = 10
			ufo_halo.mesh = uh_torus
			ufo_halo.position = Vector3(0.0, -0.09, 0.0)
			ufo_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var uh_mat: StandardMaterial3D = StandardMaterial3D.new()
			uh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			uh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			uh_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			uh_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			uh_mat.albedo_color = Color(0.28, 0.94, 1.0, 0.56)
			ufo_halo.material_override = uh_mat
			holder.add_child(ufo_halo)

			var trail_radii: Array[float] = [0.036, 0.026, 0.018]
			var trail_alphas: Array[float] = [0.62, 0.38, 0.20]
			for ti: int in range(3):
				var tr_node: MeshInstance3D = MeshInstance3D.new()
				tr_node.name = "MenuUfoTrail_%d" % ti
				var tr_m: SphereMesh = SphereMesh.new()
				tr_m.radius = trail_radii[ti]
				tr_m.height = trail_radii[ti] * 2.0
				tr_m.radial_segments = 12
				tr_m.rings = 8
				tr_node.mesh = tr_m
				var tr_mat: StandardMaterial3D = StandardMaterial3D.new()
				tr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				tr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				tr_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				tr_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
				tr_mat.albedo_color = Color(0.36, 0.96, 1.0, trail_alphas[ti])
				tr_node.material_override = tr_mat
				tr_node.position = Vector3(0.0, -0.06, 0.34 + float(ti) * 0.14)
				tr_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(tr_node)

		_orbiters.append({
			"holder": holder,
			"model": model_node,
			"radius": orbit_r,
			"speed": float(od["speed"]),
			"phase": float(od["phase"]),
			"self_spin": od["self_spin"] as Vector3,
			"mode": str(od["mode"]),
		})


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.25)
	if not is_finite(_time):
		_time = 0.0
	_time += dt
	if _hero_orbital_halo != null and is_instance_valid(_hero_orbital_halo):
		_hero_orbital_halo.rotation.y += dt * 0.22
	for i: int in range(_planet_nodes.size()):
		var pn: Node3D = _planet_nodes[i]
		if pn == null or not is_instance_valid(pn):
			continue
		if i < _planet_surfaces.size() and _planet_surfaces[i] != null and is_instance_valid(_planet_surfaces[i]):
			var surf_ry: float = _planet_surfaces[i].rotation.y
			if not is_finite(surf_ry):
				surf_ry = 0.0
			_planet_surfaces[i].rotation.y = wrapf(surf_ry + dt * (0.20 + float(i) * 0.08), -PI, PI)
		var pulse_val: float = 0.0
		if i < _planet_pulse.size():
			pulse_val = _planet_pulse[i] if is_finite(_planet_pulse[i]) else 0.0
			if pulse_val > 0.0:
				pulse_val = maxf(0.0, pulse_val - dt * 3.2)
			_planet_pulse[i] = pulse_val
		var pulse_amt: float = sin(pulse_val * PI) * 0.11
		var hover_amt: float = 0.045 if i == _hovered_planet_idx else 0.0
		var base_sc: float = _planet_base_scales[i] if i < _planet_base_scales.size() else 1.0
		if not is_finite(base_sc) or base_sc <= 0.0:
			base_sc = 1.0
		var target_sc: float = base_sc * (1.0 + pulse_amt + hover_amt)
		if is_finite(target_sc):
			pn.scale = pn.scale.lerp(Vector3.ONE * target_sc, clampf(dt * 10.0, 0.0, 1.0))

	if _hero_clouds != null and is_instance_valid(_hero_clouds):
		var cloud_ry: float = _hero_clouds.rotation.y if is_finite(_hero_clouds.rotation.y) else 0.0
		_hero_clouds.rotation.y = wrapf(cloud_ry + dt * 0.27, -PI, PI)
	if _gas_ring != null and is_instance_valid(_gas_ring):
		_gas_ring.rotate_y(dt * 0.08)

	if _galaxy_pivot != null and is_instance_valid(_galaxy_pivot):
		var base_y: float = PORTRAIT_PIVOT_Y if _is_portrait_view else 0.0
		_galaxy_pivot.position.y = base_y + sin(_time * 1.0) * 0.12
		for od: Dictionary in _orbiters:
			var holder: Node3D = od["holder"] as Node3D
			if holder == null or not is_instance_valid(holder):
				continue
			var orbit_r: float = float(od["radius"])
			var spd: float = float(od["speed"])
			var phase: float = float(od["phase"])
			if not is_finite(orbit_r) or not is_finite(spd) or not is_finite(phase):
				continue
			var a: float = _time * spd + phase
			if not is_finite(a):
				continue
			var pos: Vector3 = Vector3(cos(a) * orbit_r, 0.0, sin(a) * orbit_r)
			holder.position = pos
			var mode: String = str(od["mode"])
			if mode == "ship":
				var tangent: Vector3 = Vector3(-sin(a) * signf(spd), 0.0, cos(a) * signf(spd))
				if tangent.length_squared() > 1e-6:
					tangent = tangent.normalized()
					holder.transform = Transform3D(Basis.looking_at(tangent, Vector3.UP), pos)
					holder.rotate_object_local(Vector3.FORWARD, -0.22 if spd > 0.0 else 0.22)
			else:
				var spin: Vector3 = od["self_spin"] as Vector3
				var model_node: Node3D = od["model"] as Node3D
				if model_node != null and is_instance_valid(model_node) and spin.is_finite():
					model_node.rotation += spin * dt

	# Occasional diagonal shooting stars
	_shoot_timer = _shoot_timer - dt if is_finite(_shoot_timer) else 0.0
	if _shoot_timer <= 0.0:
		_spawn_shooting_star()
		_shoot_timer = _rng.randf_range(2.6, 5.8)

	for s: Dictionary in _shooting_stars:
		if not bool(s["active"]):
			continue
		var age: float = float(s["age"]) + dt
		var life: float = float(s["life"])
		s["age"] = age
		var node: Node3D = s["node"] as Node3D
		if not is_finite(age) or not is_finite(life) or life <= 0.0 or age >= life or node == null or not is_instance_valid(node):
			s["active"] = false
			if node != null and is_instance_valid(node):
				node.visible = false
			continue
		var t: float = clampf(age / maxf(0.01, life), 0.0, 1.0)
		var alpha: float = sin(t * PI)
		node.position = (s["start"] as Vector3) + (s["vel"] as Vector3) * age
		var cmat: StandardMaterial3D = s["core_mat"] as StandardMaterial3D
		if cmat != null:
			cmat.albedo_color.a = alpha * 0.92
		var tmat: StandardMaterial3D = s["tail_mat"] as StandardMaterial3D
		if tmat != null:
			tmat.albedo_color.a = alpha * 0.62

	# Update hover ring tracking hovered planet
	if _hover_ring != null and is_instance_valid(_hover_ring):
		if _hovered_planet_idx >= 0 and _hovered_planet_idx < _planet_nodes.size() and _hovered_planet_idx < _planet_radii.size() and _galaxy_pivot != null and is_instance_valid(_galaxy_pivot) and not _any_modal_open():
			var hp: Node3D = _planet_nodes[_hovered_planet_idx]
			if hp != null and is_instance_valid(hp):
				var hrad: float = _planet_radii[_hovered_planet_idx] * _galaxy_pivot.scale.x
				if is_finite(hrad) and hrad > 0.0:
					_hover_ring.visible = true
					_hover_ring.global_position = hp.global_position
					if _cam != null and is_instance_valid(_cam) and _hover_ring.global_position.distance_squared_to(_cam.global_position) > 1e-6:
						_hover_ring.look_at(_cam.global_position, Vector3.UP)
						_hover_ring.rotate_object_local(Vector3.RIGHT, PI * 0.5)
					var breathe: float = 1.24 + sin(_time * 4.5) * 0.05
					_hover_ring.scale = Vector3.ONE * (hrad * breathe)
					var hmat: StandardMaterial3D = _hover_ring.material_override as StandardMaterial3D
					if hmat != null:
						hmat.albedo_color.a = 0.34 + sin(_time * 4.5) * 0.12
				else:
					_hover_ring.visible = false
			else:
				_hovered_planet_idx = -1
				_hover_ring.visible = false
		else:
			_hover_ring.visible = false

	# Animate expanding planet tap ripples
	for i: int in range(_ripple_rings.size() - 1, -1, -1):
		var r: Dictionary = _ripple_rings[i]
		var age: float = float(r["age"]) + dt
		var life: float = float(r["life"])
		r["age"] = age
		var ring_node: MeshInstance3D = r["node"] as MeshInstance3D
		if not is_finite(age) or not is_finite(life) or life <= 0.0 or age >= life or ring_node == null or not is_instance_valid(ring_node):
			if ring_node != null and is_instance_valid(ring_node):
				ring_node.queue_free()
			_ripple_rings.remove_at(i)
			continue
		if age < 0.0:
			ring_node.visible = false
			continue
		ring_node.visible = true
		var t: float = clampf(age / maxf(0.01, life), 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
		var p_idx: int = int(r["planet_idx"])
		if p_idx >= 0 and p_idx < _planet_nodes.size() and _planet_nodes[p_idx] != null and is_instance_valid(_planet_nodes[p_idx]):
			ring_node.global_position = _planet_nodes[p_idx].global_position
		if _cam != null and is_instance_valid(_cam) and ring_node.global_position.distance_squared_to(_cam.global_position) > 1e-6:
			ring_node.look_at(_cam.global_position, Vector3.UP)
			ring_node.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		var piv_sc: float = _galaxy_pivot.scale.x if (_galaxy_pivot != null and is_instance_valid(_galaxy_pivot)) else 1.0
		if not is_finite(piv_sc) or piv_sc <= 0.0:
			piv_sc = 1.0
		var base_rad: float = float(r["base_rad"]) * piv_sc
		if is_finite(base_rad) and base_rad > 0.0:
			ring_node.scale = Vector3.ONE * (base_rad * (1.0 + ease_out * 1.15))
		var rmat: StandardMaterial3D = r["mat"] as StandardMaterial3D
		if rmat != null:
			rmat.albedo_color.a = (1.0 - t) * 0.85


func _any_modal_open() -> bool:
	if _new_planet_modal != null and is_instance_valid(_new_planet_modal) and _new_planet_modal.visible:
		return true
	if _phases_modal != null and is_instance_valid(_phases_modal) and _phases_modal.visible:
		return true
	if _settings_modal != null and is_instance_valid(_settings_modal) and _settings_modal.visible:
		return true
	if _gloopedia_modal != null and is_instance_valid(_gloopedia_modal) and _gloopedia_modal.visible:
		return true
	if _timeline_modal != null and is_instance_valid(_timeline_modal) and _timeline_modal.visible:
		return true
	return false


func _hit_test_planet(screen_pos: Vector2) -> int:
	if _cam == null or not is_instance_valid(_cam):
		return -1
	if not screen_pos.is_finite():
		return -1
	var o: Vector3 = _cam.project_ray_origin(screen_pos)
	var d: Vector3 = _cam.project_ray_normal(screen_pos)
	if not o.is_finite() or not d.is_finite() or d.length_squared() <= 1e-6:
		return -1
	var pivot_sc: float = _galaxy_pivot.scale.x if (_galaxy_pivot != null and is_instance_valid(_galaxy_pivot)) else 1.0
	if not is_finite(pivot_sc) or pivot_sc <= 0.0:
		pivot_sc = 1.0
	var best_idx: int = -1
	var best_dist: float = INF
	for i: int in range(_planet_nodes.size()):
		if i >= _planet_radii.size():
			break
		var pn: Node3D = _planet_nodes[i]
		if pn == null or not is_instance_valid(pn):
			continue
		var p: Vector3 = pn.global_position
		var proj: float = maxf(0.0, (p - o).dot(d))
		var hit_r: float = maxf(0.95, _planet_radii[i] * pivot_sc * 1.18)
		if not is_finite(proj) or not is_finite(hit_r):
			continue
		var ray_dist: float = p.distance_to(o + d * proj)
		if ray_dist < hit_r and proj < best_dist:
			best_dist = proj
			best_idx = i
	return best_idx


func _unhandled_input(event: InputEvent) -> void:
	if _any_modal_open():
		_hovered_planet_idx = -1
		return
	if event is InputEventMouseMotion:
		var me: InputEventMouseMotion = event
		_hovered_planet_idx = _hit_test_planet(me.position)
	elif event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event
		if te.pressed:
			_check_planet_tap(te.position)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_check_planet_tap(mb.position)


func _check_planet_tap(screen_pos: Vector2) -> void:
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_tap_ms < 220:
		return
	var hit_idx: int = _hit_test_planet(screen_pos)
	if hit_idx >= 0:
		_last_tap_ms = now_ms
		_spawn_planet_ripple(hit_idx)
		AudioSynth.play_dna()
		_open_new_planet_modal()


func _open_modal(backdrop: Control, card: Control) -> void:
	if backdrop == null or not is_instance_valid(backdrop) or card == null or not is_instance_valid(card):
		return
	_relayout_modals()
	var key: int = backdrop.get_instance_id()
	if _active_modal_tweens.has(key):
		var prev: Variant = _active_modal_tweens[key]
		if prev is Tween and is_instance_valid(prev):
			(prev as Tween).kill()
	backdrop.visible = true
	if not is_inside_tree():
		backdrop.modulate = Color.WHITE
		card.scale = Vector2.ONE
		return
	backdrop.modulate = Color(1.0, 1.0, 1.0, 0.0)
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2(0.94, 0.94)
	var tw: Tween = create_tween()
	if tw == null:
		backdrop.modulate = Color.WHITE
		card.scale = Vector2.ONE
		return
	tw.set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(backdrop, "modulate:a", 1.0, 0.18)
	tw.tween_property(card, "scale", Vector2.ONE, 0.18)
	_active_modal_tweens[key] = tw


func _close_modal(backdrop: Control) -> void:
	if backdrop == null or not is_instance_valid(backdrop):
		return
	var key: int = backdrop.get_instance_id()
	if _active_modal_tweens.has(key):
		var prev: Variant = _active_modal_tweens[key]
		if prev is Tween and is_instance_valid(prev):
			(prev as Tween).kill()
		_active_modal_tweens.erase(key)
	backdrop.modulate = Color.WHITE
	backdrop.visible = false


func _attach_glass_sheen(panel: PanelContainer, corner_r: float, sheen_alpha: float = 0.055, rim_alpha: float = 0.24) -> void:
	if panel == null:
		return
	var sheen_sb: StyleBoxFlat = StyleBoxFlat.new()
	sheen_sb.bg_color = Color(0.68, 0.95, 1.0, sheen_alpha)
	var top_r: int = maxi(4, int(corner_r) - 2)
	sheen_sb.corner_radius_top_left = top_r
	sheen_sb.corner_radius_top_right = top_r
	sheen_sb.border_blend = true
	sheen_sb.anti_aliasing = true
	sheen_sb.anti_aliasing_size = 1.2
	sheen_sb.corner_detail = 12
	panel.draw.connect(func() -> void:
		if not is_instance_valid(panel):
			return
		var sz: Vector2 = panel.size
		if sz.x <= corner_r * 2.0 + 6.0 or sz.y < 18.0:
			return
		var band_h: float = clampf(sz.y * 0.40, 10.0, 120.0)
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


func _apply_glass_finish(
	sb: StyleBoxFlat,
	shadow_col: Color = Color(0.01, 0.04, 0.10, 0.56),
	shadow_sz: int = 18,
	shadow_off: Vector2 = Vector2(0.0, 6.0)
) -> void:
	if sb == null:
		return
	sb.border_blend = true
	sb.corner_detail = 12
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.2
	sb.shadow_color = shadow_col
	sb.shadow_size = shadow_sz
	sb.shadow_offset = shadow_off


func _upgrade_option_glass(btn: Button) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		if btn.has_theme_stylebox_override(st):
			var sb: StyleBox = btn.get_theme_stylebox(st)
			if sb is StyleBoxFlat:
				var flat: StyleBoxFlat = sb as StyleBoxFlat
				flat.border_blend = true
				flat.corner_detail = 12
				flat.anti_aliasing = true
				flat.anti_aliasing_size = 1.2


func _make_modal_divider() -> ColorRect:
	var div: ColorRect = ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 2.0)
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	div.color = Color(0.36, 0.95, 0.88, 0.30)
	return div


func _build_ui() -> void:
	_canvas = CanvasLayer.new()
	add_child(_canvas)

	_root_margin = MarginContainer.new()
	_root_margin.theme = UITheme.build_global_theme()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_root_margin)

	var outer_v: VBoxContainer = VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 10)
	outer_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_margin.add_child(outer_v)

	# Scroll-safe area for Title & Play Card (prevents vertical clipping on short landscape phones)
	var mid_scroll: ScrollContainer = ScrollContainer.new()
	mid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	outer_v.add_child(mid_scroll)

	_align_v = VBoxContainer.new()
	_align_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_align_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_align_v.alignment = BoxContainer.ALIGNMENT_CENTER
	_align_v.add_theme_constant_override("separation", 12)
	_align_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_scroll.add_child(_align_v)

	_build_idle_banner(_align_v)

	_menu_card = PanelContainer.new()
	_menu_card.name = "MainMenuCard"
	_menu_card_style = UITheme.make_panel_style(Color(0.032, 0.099, 0.119, 0.82), Color(0.36, 0.88, 0.98, 0.38), 24, 1)
	_menu_card_style.content_margin_left = 20
	_menu_card_style.content_margin_right = 20
	_menu_card_style.content_margin_top = 18
	_menu_card_style.content_margin_bottom = 18
	_menu_card_style.shadow_color = Color(0.01, 0.04, 0.09, 0.54)
	_menu_card_style.shadow_size = 18
	_menu_card_style.shadow_offset = Vector2(0.0, 6.0)
	_menu_card.add_theme_stylebox_override("panel", _menu_card_style)
	_attach_glass_sheen(_menu_card, 24.0, 0.048, 0.24)
	_align_v.add_child(_menu_card)

	_menu_cv = VBoxContainer.new()
	_menu_cv.add_theme_constant_override("separation", 12)
	_menu_card.add_child(_menu_cv)

	var header_v: VBoxContainer = VBoxContainer.new()
	header_v.add_theme_constant_override("separation", 2)
	_menu_cv.add_child(header_v)

	_menu_eyebrow_lbl = Label.new()
	_menu_eyebrow_lbl.text = "KOSMISCHE EVOLUTION"
	var eb_base: Font = UITheme.get_ui_font(800)
	var eb_font: Font = eb_base
	if eb_base is FontVariation:
		var eb_var: FontVariation = (eb_base as FontVariation).duplicate() as FontVariation
		if eb_var != null:
			eb_var.spacing_glyph = 2
			eb_font = eb_var
	_menu_eyebrow_lbl.add_theme_font_override("font", eb_font)
	_menu_eyebrow_lbl.add_theme_font_size_override("font_size", 11)
	_menu_eyebrow_lbl.add_theme_color_override("font_color", Color(0.36, 0.95, 0.88, 0.94))
	_menu_eyebrow_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_menu_eyebrow_lbl.add_theme_constant_override("shadow_offset_y", 1)
	header_v.add_child(_menu_eyebrow_lbl)

	_title_lbl = Label.new()
	_title_lbl.text = "GLOOP"
	_title_lbl.add_theme_font_override("font", UITheme.get_display_font(700))
	_title_lbl.add_theme_font_size_override("font_size", 46)
	_title_lbl.add_theme_color_override("font_color", Color(0.90, 0.99, 1.0))
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.22, 0.34, 0.72))
	_title_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	_title_lbl.add_theme_constant_override("shadow_outline_size", 8)
	header_v.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.text = "Tippe auf einen Planeten"
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_sub_lbl.add_theme_font_size_override("font_size", 12)
	_sub_lbl.add_theme_color_override("font_color", Color(0.76, 0.91, 0.97, 0.88))
	header_v.add_child(_sub_lbl)

	# Luminous Aqua-Mint Ocean-Glass hairline divider (matches Gloopedia & Timeline)
	var title_div: ColorRect = ColorRect.new()
	title_div.custom_minimum_size = Vector2(0.0, 2.0)
	title_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_div.color = Color(0.36, 0.95, 0.88, 0.26)
	title_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_cv.add_child(title_div)

	_menu_cta_v = VBoxContainer.new()
	_menu_cta_v.add_theme_constant_override("separation", 9)
	_menu_cv.add_child(_menu_cta_v)

	var has_save: bool = SaveManager.has_save(0)
	if has_save:
		var summary: Dictionary = SaveManager.get_save_summary(0)
		if summary.is_empty():
			has_save = false
			_continue_btn = UITheme.make_secondary_button("Fortsetzen", Vector2(0.0, 52.0), "play")
		else:
			_continue_btn = UITheme.make_primary_button("Fortsetzen", Vector2(0.0, 52.0), "play")
			var raw_stage: int = _safe_nonneg_int(summary.get("current_stage", GameState.Stage.CELL))
			var short_stage: String
			match raw_stage:
				GameState.Stage.CELL:
					short_stage = "Zelle"
				GameState.Stage.CREATURE:
					short_stage = "Kreatur"
				GameState.Stage.TRIBAL:
					short_stage = "Stamm"
				GameState.Stage.CIV:
					short_stage = "Zivilisation"
				GameState.Stage.SPACE:
					short_stage = "Weltraum"
				_:
					short_stage = str(GameState.STAGE_NAMES.get(raw_stage, "Spiel"))
			var sp_name: String = str(summary.get("species_name", "Gloopito")).strip_edges()
			if sp_name.is_empty():
				sp_name = "Gloopito"
			_continue_btn.text = "Fortsetzen: %s · %s" % [sp_name, short_stage]
	else:
		_continue_btn = UITheme.make_secondary_button("Fortsetzen", Vector2(0.0, 52.0), "play")
	_continue_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_continue_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_continue_btn.visible = has_save
	_continue_btn.pressed.connect(func() -> void:
		if not SaveManager.has_save(0):
			if _continue_btn != null and is_instance_valid(_continue_btn):
				_continue_btn.visible = false
			return
		if SaveManager.load_game(0):
			var target: int = GameState.current_stage
			if target < GameState.Stage.CELL or target > GameState.Stage.SPACE:
				target = GameState.Stage.CELL
			GameState.go_to_stage(target)
	)
	_menu_cta_v.add_child(_continue_btn)

	var new_planet_btn: Button
	if has_save:
		new_planet_btn = UITheme.make_secondary_button("Neues Spiel (Planet wählen)", Vector2(0.0, 50.0), "planet")
	else:
		new_planet_btn = UITheme.make_primary_button("Neues Spiel (Planet wählen)", Vector2(0.0, 54.0), "play")
	new_planet_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_planet_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	new_planet_btn.pressed.connect(_open_new_planet_modal)
	_menu_cta_v.add_child(new_planet_btn)

	var editor_btn: Button = UITheme.make_secondary_button("3D-Kreaturen-Studio", Vector2(0.0, 48.0), "dna")
	editor_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	editor_btn.pressed.connect(func() -> void:
		GameState.open_editor("creature", GameState.Stage.MAIN_MENU)
	)
	_menu_cta_v.add_child(editor_btn)

	var phases_btn: Button = UITheme.make_secondary_button("Direkt in Phase 1–5 springen", Vector2(0.0, 48.0), "galaxy")
	phases_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phases_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	phases_btn.pressed.connect(func() -> void:
		_open_modal(_phases_modal, _phases_card)
	)
	_menu_cta_v.add_child(phases_btn)

	_build_weekly_challenge_pill(_menu_cv)
	_build_shared_world_chip(_menu_cv)
	_build_idle_toast(_canvas)

	# Bottom Sleek Glossy Action Orb Utility Dock (Gloopedia, Zeitleiste, Einstellungen)
	_dock_pad = MarginContainer.new()
	_dock_pad.add_theme_constant_override("margin_top", 6)
	_dock_pad.add_theme_constant_override("margin_bottom", 16)
	_dock_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_v.add_child(_dock_pad)

	_dock_row = HFlowContainer.new()
	_dock_row.add_theme_constant_override("h_separation", 26)
	_dock_row.add_theme_constant_override("v_separation", 24)
	_dock_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock_pad.add_child(_dock_row)
	_rebuild_dock_orbs()

	_build_new_planet_modal(_canvas)
	_build_phases_modal(_canvas)
	_build_settings_modal(_canvas)
	_refresh_toggles()
	refresh_idle_and_challenges()


func _format_elapsed_short(elapsed_sec: int) -> String:
	if elapsed_sec <= 0:
		return ""
	var hrs: int = int(elapsed_sec / 3600)
	var mins: int = int((elapsed_sec % 3600) / 60)
	if hrs > 0:
		return "%dh %dm" % [hrs, mins]
	if mins > 0:
		return "%dm" % mins
	return "%ds" % elapsed_sec


func _build_idle_banner(parent: Node) -> void:
	_idle_banner = PanelContainer.new()
	_idle_banner.name = "IdleRewardBanner"
	_idle_banner.visible = false
	var idle_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.040, 0.154, 0.185, 0.88), Color(0.36, 0.95, 0.88, 0.48), 20, 1)
	idle_sb.content_margin_left = 16
	idle_sb.content_margin_right = 16
	idle_sb.content_margin_top = 12
	idle_sb.content_margin_bottom = 12
	idle_sb.shadow_color = Color(0.008, 0.066, 0.079, 0.50)
	idle_sb.shadow_size = 14
	idle_sb.shadow_offset = Vector2(0.0, 4.0)
	_idle_banner.add_theme_stylebox_override("panel", idle_sb)
	_attach_glass_sheen(_idle_banner, 20.0, 0.055, 0.28)
	parent.add_child(_idle_banner)

	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_idle_banner.add_child(v)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(top_row)

	var star_ic: TextureRect = TextureRect.new()
	star_ic.texture = AssetLib.icon("star", 20)
	star_ic.modulate = Color(0.42, 0.96, 0.90, 0.98)
	star_ic.custom_minimum_size = Vector2(20.0, 20.0)
	star_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	star_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_row.add_child(star_ic)

	_idle_title_lbl = Label.new()
	_idle_title_lbl.text = "Willkommen zurück!"
	_idle_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_idle_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_idle_title_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	_idle_title_lbl.add_theme_font_size_override("font_size", 15)
	_idle_title_lbl.add_theme_color_override("font_color", Color(0.68, 0.98, 0.93))
	_idle_title_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_idle_title_lbl.add_theme_constant_override("shadow_offset_y", 1)
	top_row.add_child(_idle_title_lbl)

	var action_row: HBoxContainer = HBoxContainer.new()
	action_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 10)
	v.add_child(action_row)

	_idle_amounts_lbl = Label.new()
	_idle_amounts_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_idle_amounts_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_idle_amounts_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_idle_amounts_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_idle_amounts_lbl.add_theme_font_size_override("font_size", 13)
	_idle_amounts_lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	action_row.add_child(_idle_amounts_lbl)

	_idle_claim_btn = UITheme.make_primary_button("Einsammeln", Vector2(128.0, 42.0), "check")
	_idle_claim_btn.add_theme_font_size_override("font_size", 13)
	_idle_claim_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_idle_claim_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_idle_claim_btn.pressed.connect(_on_claim_idle_pressed)
	action_row.add_child(_idle_claim_btn)


func _build_idle_toast(canvas: CanvasLayer) -> void:
	_idle_toast = PanelContainer.new()
	_idle_toast.name = "IdleClaimToast"
	_idle_toast.visible = false
	_idle_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_idle_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_idle_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_idle_toast.offset_top = 18.0
	var toast_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.154, 0.185, 0.94), Color(0.36, 0.95, 0.88, 0.56), 18, 1)
	toast_sb.content_margin_left = 18
	toast_sb.content_margin_right = 18
	toast_sb.content_margin_top = 9
	toast_sb.content_margin_bottom = 9
	toast_sb.shadow_color = Color(0.008, 0.088, 0.106, 0.52)
	toast_sb.shadow_size = 12
	toast_sb.shadow_offset = Vector2(0.0, 4.0)
	_idle_toast.add_theme_stylebox_override("panel", toast_sb)
	_attach_glass_sheen(_idle_toast, 18.0, 0.06, 0.30)
	canvas.add_child(_idle_toast)

	var it_row: HBoxContainer = HBoxContainer.new()
	it_row.name = "IdleToastRow"
	it_row.alignment = BoxContainer.ALIGNMENT_CENTER
	it_row.add_theme_constant_override("separation", 6)
	it_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_idle_toast.add_child(it_row)

	var it_tex: Texture2D = AssetLib.icon("check", 16)
	if it_tex != null:
		var it_ic: TextureRect = TextureRect.new()
		it_ic.name = "IdleToastIcon"
		it_ic.texture = it_tex
		it_ic.custom_minimum_size = Vector2(16.0, 16.0)
		it_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		it_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		it_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		it_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		it_row.add_child(it_ic)

	_idle_toast_lbl = Label.new()
	_idle_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_idle_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_idle_toast_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_idle_toast_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_idle_toast_lbl.add_theme_font_size_override("font_size", 13)
	_idle_toast_lbl.add_theme_color_override("font_color", Color(0.86, 0.99, 0.98))
	_idle_toast_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_idle_toast_lbl.add_theme_constant_override("shadow_offset_y", 1)
	it_row.add_child(_idle_toast_lbl)


func _build_weekly_challenge_pill(parent: Node) -> void:
	_weekly_pill = PanelContainer.new()
	_weekly_pill.name = "WeeklyChallengePill"
	_weekly_pill.visible = false
	_weekly_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weekly_style = UITheme.make_panel_style(Color(0.048, 0.154, 0.185, 0.74), Color(0.46, 0.86, 0.98, 0.30), 14, 1)
	_weekly_style.content_margin_left = 12
	_weekly_style.content_margin_right = 12
	_weekly_style.content_margin_top = 8
	_weekly_style.content_margin_bottom = 8
	_weekly_style.shadow_size = 4
	_weekly_style.shadow_offset = Vector2(0.0, 2.0)
	_weekly_pill.add_theme_stylebox_override("panel", _weekly_style)
	_attach_glass_sheen(_weekly_pill, 14.0, 0.045, 0.20)
	parent.add_child(_weekly_pill)

	var wp_v: VBoxContainer = VBoxContainer.new()
	wp_v.add_theme_constant_override("separation", 5)
	_weekly_pill.add_child(wp_v)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	wp_v.add_child(row)

	_weekly_icon = TextureRect.new()
	_weekly_icon.texture = AssetLib.icon("star", 16)
	_weekly_icon.modulate = Color(0.46, 0.94, 0.90, 0.96)
	_weekly_icon.custom_minimum_size = Vector2(16.0, 16.0)
	_weekly_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_weekly_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weekly_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_weekly_icon)

	_weekly_lbl = Label.new()
	_weekly_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weekly_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weekly_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_weekly_lbl.add_theme_font_size_override("font_size", 11)
	_weekly_lbl.add_theme_color_override("font_color", Color(0.82, 0.96, 0.98, 0.96))
	_weekly_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_weekly_lbl.add_theme_constant_override("shadow_offset_y", 1)
	row.add_child(_weekly_lbl)

	var bar_holder: Control = Control.new()
	bar_holder.custom_minimum_size = Vector2(0.0, 3.0)
	bar_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wp_v.add_child(bar_holder)

	_weekly_bar_track = ColorRect.new()
	_weekly_bar_track.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weekly_bar_track.color = Color(0.36, 0.72, 0.88, 0.18)
	_weekly_bar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_holder.add_child(_weekly_bar_track)

	_weekly_bar_fill = ColorRect.new()
	_weekly_bar_fill.anchor_left = 0.0
	_weekly_bar_fill.anchor_top = 0.0
	_weekly_bar_fill.anchor_bottom = 1.0
	_weekly_bar_fill.anchor_right = 0.0
	_weekly_bar_fill.color = Color(0.36, 0.95, 0.88, 0.86)
	_weekly_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_holder.add_child(_weekly_bar_fill)


func _build_shared_world_chip(parent: Node) -> void:
	_sw_status_chip = Button.new()
	_sw_status_chip.name = "SharedWorldStatusChip"
	_sw_status_chip.custom_minimum_size = Vector2(0.0, 30.0)
	_sw_status_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sw_status_chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_sw_status_chip.tooltip_text = "Shared-World-Einstellungen öffnen"

	_sw_chip_style = StyleBoxFlat.new()
	_sw_chip_style.bg_color = Color(0.040, 0.143, 0.172, 0.72)
	_sw_chip_style.border_color = Color(0.46, 0.80, 0.96, 0.28)
	_sw_chip_style.set_border_width_all(1)
	_sw_chip_style.border_blend = true
	_sw_chip_style.set_corner_radius_all(14)
	_sw_chip_style.corner_detail = 12
	_sw_chip_style.anti_aliasing = true
	_sw_chip_style.anti_aliasing_size = 1.2
	_sw_chip_style.content_margin_left = 10
	_sw_chip_style.content_margin_right = 10
	_sw_chip_style.content_margin_top = 4
	_sw_chip_style.content_margin_bottom = 4
	_sw_chip_style.shadow_color = Color(0.01, 0.04, 0.09, 0.34)
	_sw_chip_style.shadow_size = 4
	_sw_chip_style.shadow_offset = Vector2(0.0, 2.0)

	var hover_sb: StyleBoxFlat = _sw_chip_style.duplicate()
	hover_sb.bg_color = Color(0.064, 0.209, 0.251, 0.88)
	hover_sb.border_color = Color(0.46, 0.92, 0.98, 0.56)
	var press_sb: StyleBoxFlat = _sw_chip_style.duplicate()
	press_sb.bg_color = Color(0.032, 0.110, 0.132, 0.94)
	press_sb.shadow_size = 2

	_sw_status_chip.add_theme_stylebox_override("normal", _sw_chip_style)
	_sw_status_chip.add_theme_stylebox_override("hover", hover_sb)
	_sw_status_chip.add_theme_stylebox_override("pressed", press_sb)
	_sw_status_chip.add_theme_stylebox_override("focus", hover_sb)
	_sw_status_chip.pressed.connect(func() -> void:
		_refresh_toggles()
		_open_modal(_settings_modal, _settings_card)
	)
	parent.add_child(_sw_status_chip)

	var inner: MarginContainer = MarginContainer.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("margin_left", 10)
	inner.add_theme_constant_override("margin_right", 10)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sw_status_chip.add_child(inner)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(row)

	_sw_status_dot = Panel.new()
	_sw_status_dot.name = "SwStatusDot"
	_sw_status_dot.custom_minimum_size = Vector2(8.0, 8.0)
	_sw_status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sw_status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sw_dot_style = StyleBoxFlat.new()
	_sw_dot_style.bg_color = UITheme.TEXT_MUTED
	_sw_dot_style.set_corner_radius_all(4)
	_sw_dot_style.anti_aliasing = true
	_sw_dot_style.shadow_color = Color(0.56, 0.70, 0.80, 0.35)
	_sw_dot_style.shadow_size = 3
	_sw_status_dot.add_theme_stylebox_override("panel", _sw_dot_style)
	row.add_child(_sw_status_dot)

	_sw_status_lbl = Label.new()
	_sw_status_lbl.text = "Offline · Bots"
	_sw_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sw_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sw_status_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_sw_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sw_status_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_sw_status_lbl.add_theme_font_size_override("font_size", 11)
	_sw_status_lbl.add_theme_color_override("font_color", Color(0.80, 0.92, 0.97, 0.94))
	_sw_status_lbl.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	_sw_status_lbl.add_theme_constant_override("shadow_offset_y", 1)
	row.add_child(_sw_status_lbl)

	var gear_ic: TextureRect = TextureRect.new()
	gear_ic.texture = AssetLib.icon("gear", 12)
	gear_ic.modulate = Color(0.62, 0.84, 0.94, 0.72)
	gear_ic.custom_minimum_size = Vector2(12.0, 12.0)
	gear_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gear_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gear_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gear_ic)

	_refresh_shared_world_status()


func _on_shared_world_connection_changed(_arg0: Variant = null, _arg1: Variant = null, _arg2: Variant = null) -> void:
	_refresh_shared_world_status()


func _refresh_shared_world_status() -> void:
	if _sw_status_chip == null or not is_instance_valid(_sw_status_chip):
		return
	var enabled: bool = GameState.online_enabled
	var is_online: bool = false
	var is_connecting: bool = false
	var peer_count: int = 0
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if enabled and swm != null and is_instance_valid(swm):
		if swm.has_method("get_status_badge"):
			var badge_v: Variant = swm.call("get_status_badge")
			if badge_v is Dictionary:
				var bd: Dictionary = badge_v
				is_online = bool(bd.get("online", false))
				is_connecting = bool(bd.get("connecting", false))
				peer_count = maxi(0, int(bd.get("count", 0)) + (1 if is_online else 0))
		else:
			if swm.get("is_online") != null:
				is_online = bool(swm.get("is_online"))
			if swm.has_method("get_online_count"):
				peer_count = maxi(0, int(swm.call("get_online_count")))

	var status_txt: String = "Nur Bots"
	var dot_col: Color = Color(0.56, 0.70, 0.80, 0.82)
	var border_col: Color = Color(0.46, 0.72, 0.88, 0.24)
	var bg_col: Color = Color(0.040, 0.132, 0.158, 0.70)
	var lbl_col: Color = Color(0.76, 0.88, 0.95, 0.88)

	if enabled:
		if is_online:
			status_txt = ("Online (%d)" % peer_count) if peer_count > 0 else "Online"
			dot_col = Color(0.24, 0.96, 0.72, 1.0)
			border_col = Color(0.28, 0.94, 0.78, 0.44)
			bg_col = Color(0.05, 0.19, 0.24, 0.80)
			lbl_col = Color(0.84, 0.99, 0.95, 0.98)
		elif is_connecting:
			status_txt = "Verbinde…"
			dot_col = Color(0.36, 0.90, 0.98, 0.95)
			border_col = Color(0.36, 0.88, 0.98, 0.36)
			bg_col = Color(0.040, 0.165, 0.198, 0.76)
			lbl_col = Color(0.82, 0.95, 1.0, 0.94)
		else:
			status_txt = "Offline · Bots"

	if _sw_dot_style != null:
		_sw_dot_style.bg_color = dot_col
		_sw_dot_style.shadow_color = Color(dot_col.r, dot_col.g, dot_col.b, 0.48)
		if _sw_status_dot != null and is_instance_valid(_sw_status_dot):
			_sw_status_dot.queue_redraw()
	if _sw_status_lbl != null and is_instance_valid(_sw_status_lbl):
		_sw_status_lbl.text = status_txt
		_sw_status_lbl.add_theme_color_override("font_color", lbl_col)
	if _sw_chip_style != null:
		_sw_chip_style.bg_color = bg_col
		_sw_chip_style.border_color = border_col


func refresh_idle_and_challenges() -> void:
	if _idle_banner != null and is_instance_valid(_idle_banner):
		var rew: Dictionary = GameState.pending_idle_reward
		var has_reward: bool = (not rew.is_empty()) and (not bool(rew.get("claimed", false)))
		_idle_banner.visible = has_reward
		if _idle_claim_btn != null and is_instance_valid(_idle_claim_btn):
			_idle_claim_btn.disabled = not has_reward
		if has_reward:
			var dna_r: int = _safe_nonneg_int(rew.get("dna", 0))
			var food_r: int = _safe_nonneg_int(rew.get("food", 0))
			var sb_r: int = _safe_nonneg_int(rew.get("sporebucks", 0))
			var el_s: String = _format_elapsed_short(_safe_nonneg_int(rew.get("elapsed_sec", 0)))
			if _idle_title_lbl != null and is_instance_valid(_idle_title_lbl):
				_idle_title_lbl.text = "Willkommen zurück!" + (" · " + el_s if not el_s.is_empty() else "")
			var parts: PackedStringArray = PackedStringArray()
			if dna_r > 0:
				parts.append("+%d DNA" % dna_r)
			if food_r > 0:
				parts.append("+%d Nahrung" % food_r)
			if sb_r > 0:
				parts.append("+%d LM" % sb_r)
			if parts.is_empty():
				parts.append("Evolutions-Bonus bereit")
			if _idle_amounts_lbl != null and is_instance_valid(_idle_amounts_lbl):
				_idle_amounts_lbl.text = " · ".join(parts)

	if _weekly_pill != null and is_instance_valid(_weekly_pill) and _weekly_lbl != null and is_instance_valid(_weekly_lbl):
		var chs: Array[Dictionary] = GameState.get_weekly_challenges("")
		if chs.is_empty():
			_weekly_pill.visible = false
		else:
			var done_count: int = 0
			var active_item: Dictionary = {}
			for c: Dictionary in chs:
				var is_done: bool = bool(c.get("done", c.get("completed", c.get("claimed", false))))
				if is_done:
					done_count += 1
				elif active_item.is_empty():
					active_item = c
			var all_done: bool = active_item.is_empty()
			var ratio: float = 1.0
			if all_done:
				_weekly_lbl.text = "Wochen-Challenge: Alle %d erledigt" % chs.size()
				_weekly_lbl.add_theme_color_override("font_color", Color(0.68, 0.99, 0.92, 0.98))
				if _weekly_icon != null and is_instance_valid(_weekly_icon):
					_weekly_icon.texture = AssetLib.icon("check", 16)
					_weekly_icon.modulate = Color(0.36, 0.95, 0.88, 1.0)
				if _weekly_style != null:
					_weekly_style.bg_color = Color(0.06, 0.20, 0.26, 0.82)
					_weekly_style.border_color = Color(0.36, 0.95, 0.88, 0.44)
			else:
				var c_title: String = str(active_item.get("title", active_item.get("name", active_item.get("label", "Aktive Aufgabe")))).strip_edges()
				if c_title.is_empty():
					c_title = "Aktive Aufgabe"
				var cur_p: int = _safe_nonneg_int(active_item.get("progress", active_item.get("current", 0)))
				var tgt_p: int = maxi(1, _safe_nonneg_int(active_item.get("target", active_item.get("goal", 1))))
				ratio = clampf(float(cur_p) / float(tgt_p), 0.0, 1.0)
				_weekly_lbl.text = "Woche %d/%d · %s (%d/%d)" % [done_count, chs.size(), c_title, cur_p, tgt_p]
				_weekly_lbl.add_theme_color_override("font_color", Color(0.82, 0.96, 0.98, 0.96))
				if _weekly_icon != null and is_instance_valid(_weekly_icon):
					var ch_ic_name: String = str(active_item.get("icon", "star")).strip_edges()
					var ch_tex: Texture2D = AssetLib.icon(ch_ic_name, 16)
					_weekly_icon.texture = ch_tex if ch_tex != null else AssetLib.icon("star", 16)
					_weekly_icon.modulate = Color.WHITE
				if _weekly_style != null:
					_weekly_style.bg_color = Color(0.048, 0.154, 0.185, 0.74)
					_weekly_style.border_color = Color(0.46, 0.86, 0.98, 0.30)
			if _weekly_bar_fill != null and is_instance_valid(_weekly_bar_fill):
				_weekly_bar_fill.anchor_right = ratio
				_weekly_bar_fill.color = Color(0.36, 0.95, 0.88, 0.94 if all_done else 0.78)
			_weekly_pill.visible = true


func _on_claim_idle_pressed() -> void:
	var claimed: Dictionary = GameState.claim_idle_reward()
	if claimed.is_empty():
		if _idle_banner != null and is_instance_valid(_idle_banner):
			_idle_banner.visible = false
		return
	if _idle_claim_btn != null and is_instance_valid(_idle_claim_btn):
		_idle_claim_btn.disabled = true
	AudioSynth.play_idle_claim()
	TouchInput.vibrate(18)

	var parts: PackedStringArray = PackedStringArray()
	var dna_r: int = _safe_nonneg_int(claimed.get("dna", 0))
	var food_r: int = _safe_nonneg_int(claimed.get("food", 0))
	var sb_r: int = _safe_nonneg_int(claimed.get("sporebucks", 0))
	if dna_r > 0:
		parts.append("+%d DNA" % dna_r)
	if food_r > 0:
		parts.append("+%d Nahrung" % food_r)
	if sb_r > 0:
		parts.append("+%d LM" % sb_r)
	var toast_txt: String = (" · ".join(parts)) if not parts.is_empty() else "Eingesammelt!"

	if _idle_tween != null and is_instance_valid(_idle_tween):
		_idle_tween.kill()
		_idle_tween = null

	if not is_inside_tree():
		if _idle_banner != null and is_instance_valid(_idle_banner):
			_idle_banner.visible = false
		return
	_idle_tween = create_tween()
	if _idle_tween == null:
		if _idle_banner != null and is_instance_valid(_idle_banner):
			_idle_banner.visible = false
		return
	_idle_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	if _idle_banner != null and is_instance_valid(_idle_banner) and _idle_banner.visible:
		_idle_banner.pivot_offset = _idle_banner.size * 0.5
		_idle_tween.tween_property(_idle_banner, "modulate:a", 0.0, 0.22)
		_idle_tween.parallel().tween_property(_idle_banner, "scale", Vector2(0.92, 0.92), 0.22)
		_idle_tween.tween_callback(func() -> void:
			if _idle_banner != null and is_instance_valid(_idle_banner):
				_idle_banner.visible = false
				_idle_banner.modulate = Color.WHITE
				_idle_banner.scale = Vector2.ONE
		)

	if _idle_toast != null and is_instance_valid(_idle_toast) and _idle_toast_lbl != null and is_instance_valid(_idle_toast_lbl):
		_idle_toast_lbl.text = toast_txt
		_idle_toast.visible = true
		_idle_toast.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_idle_tween.parallel().tween_property(_idle_toast, "modulate:a", 1.0, 0.16)
		_idle_tween.tween_interval(1.6)
		_idle_tween.tween_property(_idle_toast, "modulate:a", 0.0, 0.28)
		_idle_tween.tween_callback(func() -> void:
			if _idle_toast != null and is_instance_valid(_idle_toast):
				_idle_toast.visible = false
				_idle_toast.modulate = Color.WHITE
		)


func _rebuild_dock_orbs() -> void:
	if _dock_row == null or not is_instance_valid(_dock_row):
		return
	var orb_d: float = UITheme.get_orb_diameter(58.0)
	if not is_finite(orb_d) or orb_d <= 0.0:
		orb_d = 58.0
	if absf(orb_d - _last_dock_diam) < 0.5 and _dock_row.get_child_count() > 0:
		return
	_last_dock_diam = orb_d
	for ch: Node in _dock_row.get_children():
		ch.queue_free()

	var gloop_orb: Button = UITheme.make_action_orb("planet", "Gloopedia", Color(0.22, 0.80, 0.94), orb_d)
	gloop_orb.tooltip_text = "Gloopedia-Archiv öffnen"
	gloop_orb.pressed.connect(func() -> void:
		if _canvas == null or not is_instance_valid(_canvas):
			return
		if _gloopedia_modal == null or not is_instance_valid(_gloopedia_modal):
			_gloopedia_modal = GloopediaModal.new()
			_canvas.add_child(_gloopedia_modal)
		_gloopedia_modal.visible = true
	)
	_dock_row.add_child(gloop_orb)

	var time_orb: Button = UITheme.make_action_orb("timeline", "Zeitleiste", Color(0.24, 0.88, 0.80), orb_d)
	time_orb.tooltip_text = "Evolutions-Zeitleiste öffnen"
	time_orb.pressed.connect(func() -> void:
		if _canvas == null or not is_instance_valid(_canvas):
			return
		if _timeline_modal == null or not is_instance_valid(_timeline_modal):
			_timeline_modal = TimelineModal.new()
			_canvas.add_child(_timeline_modal)
		_timeline_modal.refresh()
		_timeline_modal.visible = true
	)
	_dock_row.add_child(time_orb)

	var set_orb: Button = UITheme.make_action_orb("gear", "Optionen", Color(0.36, 0.68, 0.92), orb_d)
	set_orb.tooltip_text = "Einstellungen öffnen"
	set_orb.pressed.connect(func() -> void:
		_refresh_toggles()
		_open_modal(_settings_modal, _settings_card)
	)
	_dock_row.add_child(set_orb)


func _open_new_planet_modal() -> void:
	_chosen_diet = "herbivore"
	_chosen_diff = "normal"
	_chosen_start_stage = GameState.Stage.CELL
	_refresh_new_planet_ui()
	_open_modal(_new_planet_modal, _new_planet_card)


func _make_modal_header_icon(node_name: String, icon_name: String) -> TextureRect:
	var tex: Texture2D = AssetLib.icon(icon_name, 22)
	if tex == null:
		return null
	var ic: TextureRect = TextureRect.new()
	ic.name = node_name
	ic.texture = tex
	ic.custom_minimum_size = Vector2(22.0, 22.0)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


func _make_field_label_row(row_name: String, icon_name: String, icon_node_name: String, text: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = row_name
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 5)

	var ic: TextureRect = TextureRect.new()
	ic.name = icon_node_name
	ic.texture = AssetLib.icon(icon_name, 13)
	ic.custom_minimum_size = Vector2(13.0, 13.0)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)

	var lbl: Label = Label.new()
	lbl.text = text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	row.add_child(lbl)
	return row


func _build_new_planet_modal(canvas: CanvasLayer) -> void:
	_new_planet_modal = ColorRect.new()
	_new_planet_modal.theme = UITheme.build_global_theme()
	_new_planet_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_new_planet_modal.color = Color(0.02, 0.04, 0.09, 0.84)
	_new_planet_modal.visible = false
	_new_planet_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(_new_planet_modal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_new_planet_modal.add_child(center)

	_new_planet_card = PanelContainer.new()
	var np_style: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.92), Color(0.34, 0.88, 0.94, 0.42), 22, 1)
	np_style.content_margin_left = 18
	np_style.content_margin_right = 18
	np_style.content_margin_top = 14
	np_style.content_margin_bottom = 14
	_apply_glass_finish(np_style, Color(0.01, 0.04, 0.10, 0.56), 18, Vector2(0.0, 6.0))
	_new_planet_card.add_theme_stylebox_override("panel", np_style)
	_attach_glass_sheen(_new_planet_card, 22.0, 0.055, 0.28)
	center.add_child(_new_planet_card)

	var outer_v: VBoxContainer = VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 10)
	_new_planet_card.add_child(outer_v)

	var hdr_r: HBoxContainer = HBoxContainer.new()
	hdr_r.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_r.add_theme_constant_override("separation", 8)
	outer_v.add_child(hdr_r)
	var np_ic: TextureRect = _make_modal_header_icon("NewPlanetHeaderIcon", "planet")
	if np_ic != null:
		hdr_r.add_child(np_ic)
	var hdr: Label = Label.new()
	hdr.text = "NEUEN PLANETEN BESIEDELN"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_theme_font_override("font", UITheme.get_display_font(650))
	hdr.add_theme_font_size_override("font_size", 19)
	hdr.add_theme_color_override("font_color", Color(0.88, 0.99, 1.0))
	hdr.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	hdr.add_theme_constant_override("shadow_offset_y", 1)
	hdr_r.add_child(hdr)

	var close_b: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	close_b.tooltip_text = "Schließen"
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_b.pressed.connect(func() -> void: _close_modal(_new_planet_modal))
	hdr_r.add_child(close_b)

	outer_v.add_child(_make_modal_divider())

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_v.add_child(scroll)

	var np_scroll_pad: MarginContainer = MarginContainer.new()
	np_scroll_pad.name = "NewPlanetScrollPad"
	np_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	np_scroll_pad.add_theme_constant_override("margin_left", 2)
	np_scroll_pad.add_theme_constant_override("margin_right", 10)
	np_scroll_pad.add_theme_constant_override("margin_top", 2)
	np_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(np_scroll_pad)

	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	np_scroll_pad.add_child(v)

	var name_row: HBoxContainer = HBoxContainer.new()
	name_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_theme_constant_override("separation", 10)
	v.add_child(name_row)

	var sp_col: VBoxContainer = VBoxContainer.new()
	sp_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_col.custom_minimum_size = Vector2(130.0, 0.0)
	sp_col.add_theme_constant_override("separation", 4)
	name_row.add_child(sp_col)

	sp_col.add_child(_make_field_label_row("NewPlanetSpeciesRow", "dna", "NewPlanetSpeciesIcon", "Spezies"))

	_species_edit = LineEdit.new()
	_species_edit.text = "Gloopito"
	_species_edit.placeholder_text = "Speziesname"
	_species_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_species_edit.custom_minimum_size = Vector2(0.0, 44.0)
	_species_edit.add_theme_constant_override("minimum_character_width", 0)
	_species_edit.add_theme_font_override("font", UITheme.get_ui_font(650))
	_species_edit.add_theme_font_size_override("font_size", 15)
	sp_col.add_child(_species_edit)

	var pl_col: VBoxContainer = VBoxContainer.new()
	pl_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pl_col.custom_minimum_size = Vector2(130.0, 0.0)
	pl_col.add_theme_constant_override("separation", 4)
	name_row.add_child(pl_col)

	pl_col.add_child(_make_field_label_row("NewPlanetWorldRow", "planet", "NewPlanetWorldIcon", "Planet"))

	_planet_edit = LineEdit.new()
	_planet_edit.text = "Gloopia"
	_planet_edit.placeholder_text = "Planetenname"
	_planet_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planet_edit.custom_minimum_size = Vector2(0.0, 44.0)
	_planet_edit.add_theme_constant_override("minimum_character_width", 0)
	_planet_edit.add_theme_font_override("font", UITheme.get_ui_font(650))
	_planet_edit.add_theme_font_size_override("font_size", 15)
	pl_col.add_child(_planet_edit)

	v.add_child(_make_field_label_row("NewPlanetDietRow", "leaf", "NewPlanetDietIcon", "Ernährung"))

	var diet_row: HFlowContainer = HFlowContainer.new()
	diet_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diet_row.add_theme_constant_override("h_separation", 8)
	diet_row.add_theme_constant_override("v_separation", 8)
	v.add_child(diet_row)

	_diet_herb_btn = UITheme.make_secondary_button("Pflanzenfresser (Grün)", Vector2(204.0, 46.0), "leaf")
	_diet_herb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diet_herb_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diet_herb_btn.add_theme_font_size_override("font_size", 14)
	_diet_herb_btn.tooltip_text = "Als Pflanzenfresser starten"
	_diet_herb_btn.pressed.connect(func() -> void:
		_chosen_diet = "herbivore"
		_refresh_new_planet_ui()
	)
	diet_row.add_child(_diet_herb_btn)

	_diet_carn_btn = UITheme.make_secondary_button("Fleischfresser (Rot)", Vector2(204.0, 46.0), "meat")
	_diet_carn_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diet_carn_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diet_carn_btn.add_theme_font_size_override("font_size", 14)
	_diet_carn_btn.tooltip_text = "Als Fleischfresser starten"
	_diet_carn_btn.pressed.connect(func() -> void:
		_chosen_diet = "carnivore"
		_refresh_new_planet_ui()
	)
	diet_row.add_child(_diet_carn_btn)

	_diff_btn = UITheme.make_secondary_button("Schwierigkeit: Normal", Vector2(0.0, 46.0), "star")
	_upgrade_option_glass(_diff_btn)
	_diff_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diff_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diff_btn.pressed.connect(func() -> void:
		if _chosen_diff == "easy":
			_chosen_diff = "normal"
		elif _chosen_diff == "normal":
			_chosen_diff = "hard"
		else:
			_chosen_diff = "easy"
		_refresh_new_planet_ui()
	)
	v.add_child(_diff_btn)

	var start_btn: Button = UITheme.make_primary_button("Meteor starten (Phase 1: Zelle)", Vector2(0.0, 54.0), "play")
	_upgrade_option_glass(start_btn)
	start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	start_btn.pressed.connect(func() -> void:
		_close_modal(_new_planet_modal)
		var sp_txt: String = _species_edit.text.strip_edges() if (_species_edit != null and is_instance_valid(_species_edit)) else "Gloopito"
		var pl_txt: String = _planet_edit.text.strip_edges() if (_planet_edit != null and is_instance_valid(_planet_edit)) else "Gloopia"
		if sp_txt.is_empty():
			sp_txt = "Gloopito"
		if pl_txt.is_empty():
			pl_txt = "Gloopia"
		var start_stage: int = _chosen_start_stage
		if start_stage < GameState.Stage.CELL or start_stage > GameState.Stage.SPACE:
			start_stage = GameState.Stage.CELL
		GameState.configure_new_planet_game(sp_txt, pl_txt, _chosen_diet, _chosen_diff)
		GameState.play_story_cutscene("meteor_intro", start_stage)
	)
	v.add_child(start_btn)
	_refresh_new_planet_ui()


func _apply_diet_pill_style(btn: Button, selected: bool, is_carn: bool) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var bg: Color = Color(0.072, 0.187, 0.224, 0.88)
	var border: Color = Color(0.46, 0.80, 0.96, 0.34)
	var hover_bg: Color = Color(0.13, 0.24, 0.38, 0.94)
	var hover_border: Color = Color(0.62, 0.89, 1.0, 0.68)
	var press_bg: Color = Color(0.056, 0.154, 0.185, 0.98)
	var shadow_col: Color = Color(0.01, 0.04, 0.09, 0.40)
	var shadow_sz: int = 6
	if selected:
		if is_carn:
			bg = Color(0.32, 0.13, 0.20, 0.92)
			border = Color(0.92, 0.50, 0.54, 0.82)
			hover_bg = Color(0.40, 0.17, 0.25, 0.96)
			hover_border = Color(0.98, 0.66, 0.68, 0.94)
			press_bg = Color(0.25, 0.10, 0.16, 1.0)
			shadow_col = Color(0.36, 0.08, 0.12, 0.36)
		else:
			bg = Color(0.07, 0.40, 0.44, 0.94)
			border = Color(0.36, 0.95, 0.88, 0.82)
			hover_bg = Color(0.10, 0.49, 0.53, 0.98)
			hover_border = Color(0.60, 1.0, 0.94, 0.96)
			press_bg = Color(0.05, 0.32, 0.37, 1.0)
			shadow_col = Color(0.08, 0.72, 0.72, 0.32)
		shadow_sz = 8
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = border
	normal.set_border_width_all(1 if not selected else 2)
	normal.border_blend = true
	normal.set_corner_radius_all(16)
	normal.corner_detail = 12
	normal.anti_aliasing = true
	normal.anti_aliasing_size = 1.2
	normal.shadow_color = shadow_col
	normal.shadow_size = shadow_sz
	normal.shadow_offset = Vector2(0.0, 3.0)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 7
	normal.content_margin_bottom = 7
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = hover_bg
	hover.border_color = hover_border
	hover.shadow_size = shadow_sz + 2
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = press_bg
	pressed.shadow_size = 2
	pressed.shadow_offset = Vector2(0.0, 1.0)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)


func _refresh_new_planet_ui() -> void:
	if _diet_herb_btn != null and is_instance_valid(_diet_herb_btn):
		var herb_sel: bool = _chosen_diet == "herbivore"
		_diet_herb_btn.text = "Pflanzenfresser (Grün)"
		_apply_diet_pill_style(_diet_herb_btn, herb_sel, false)
	if _diet_carn_btn != null and is_instance_valid(_diet_carn_btn):
		var carn_sel: bool = _chosen_diet == "carnivore"
		_diet_carn_btn.text = "Fleischfresser (Rot)"
		_apply_diet_pill_style(_diet_carn_btn, carn_sel, true)
	if _diff_btn != null and is_instance_valid(_diff_btn):
		var dl: String = "Leicht" if _chosen_diff == "easy" else ("Schwer" if _chosen_diff == "hard" else "Normal")
		_diff_btn.text = "Schwierigkeit: " + dl
		var diff_ic: String = "shield" if _chosen_diff == "easy" else ("combat" if _chosen_diff == "hard" else "star")
		var diff_tex: Texture2D = AssetLib.icon(diff_ic, 22)
		if diff_tex != null:
			_diff_btn.icon = diff_tex


func _build_phases_modal(canvas: CanvasLayer) -> void:
	_phases_modal = ColorRect.new()
	_phases_modal.theme = UITheme.build_global_theme()
	_phases_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_phases_modal.color = Color(0.02, 0.04, 0.09, 0.84)
	_phases_modal.visible = false
	_phases_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(_phases_modal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_phases_modal.add_child(center)

	_phases_card = PanelContainer.new()
	var ph_style: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.92), Color(0.34, 0.88, 0.94, 0.42), 22, 1)
	ph_style.content_margin_left = 18
	ph_style.content_margin_right = 18
	ph_style.content_margin_top = 14
	ph_style.content_margin_bottom = 14
	_apply_glass_finish(ph_style, Color(0.01, 0.04, 0.10, 0.56), 18, Vector2(0.0, 6.0))
	_phases_card.add_theme_stylebox_override("panel", ph_style)
	_attach_glass_sheen(_phases_card, 22.0, 0.055, 0.28)
	center.add_child(_phases_card)

	var outer_v: VBoxContainer = VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 10)
	_phases_card.add_child(outer_v)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_row.add_theme_constant_override("separation", 8)
	outer_v.add_child(hdr_row)
	var ph_ic: TextureRect = _make_modal_header_icon("PhasesHeaderIcon", "galaxy")
	if ph_ic != null:
		hdr_row.add_child(ph_ic)
	var hdr: Label = Label.new()
	hdr.text = "EVOLUTIONSPHASE WÄHLEN"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_theme_font_override("font", UITheme.get_display_font(650))
	hdr.add_theme_font_size_override("font_size", 19)
	hdr.add_theme_color_override("font_color", Color(0.88, 0.99, 1.0))
	hdr.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	hdr.add_theme_constant_override("shadow_offset_y", 1)
	hdr_row.add_child(hdr)

	var close_b: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	close_b.tooltip_text = "Schließen"
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_b.pressed.connect(func() -> void: _close_modal(_phases_modal))
	hdr_row.add_child(close_b)

	outer_v.add_child(_make_modal_divider())

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_v.add_child(scroll)

	var phases_scroll_pad: MarginContainer = MarginContainer.new()
	phases_scroll_pad.name = "PhasesScrollPad"
	phases_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phases_scroll_pad.add_theme_constant_override("margin_left", 2)
	phases_scroll_pad.add_theme_constant_override("margin_right", 10)
	phases_scroll_pad.add_theme_constant_override("margin_top", 2)
	phases_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(phases_scroll_pad)

	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	phases_scroll_pad.add_child(v)

	var stages: Array[Array] = [
		["1. Zelle", "Urozean & DNA", GameState.Stage.CELL, "dna"],
		["2. Kreatur", "Biom, Fossilien & Rudel", GameState.Stage.CREATURE, "leaf"],
		["3. Stamm", "Dorf, Konzerte & Raids", GameState.Stage.TRIBAL, "tribe"],
		["4. Zivilisation", "Globus, Städte & Diplomatie", GameState.Stage.CIV, "city"],
		["5. Weltraum", "Sterne, Terraforming & Kern", GameState.Stage.SPACE, "ufo"],
	]
	for entry: Array in stages:
		var title_t: String = str(entry[0])
		var desc_t: String = str(entry[1])
		var target_stage: int = int(entry[2])
		var ic_name: String = str(entry[3])
		var b: Button
		if GameState.current_stage == target_stage:
			b = UITheme.make_primary_button("%s — %s" % [title_t, desc_t], Vector2(0.0, 52.0), ic_name)
		else:
			b = UITheme.make_secondary_button("%s — %s" % [title_t, desc_t], Vector2(0.0, 52.0), ic_name)
		_upgrade_option_glass(b)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void:
			_close_modal(_phases_modal)
			if target_stage >= GameState.Stage.CELL and target_stage <= GameState.Stage.SPACE:
				GameState.go_to_stage(target_stage)
		)
		v.add_child(b)


func _build_settings_modal(canvas: CanvasLayer) -> void:
	_settings_modal = ColorRect.new()
	_settings_modal.theme = UITheme.build_global_theme()
	_settings_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_modal.color = Color(0.02, 0.04, 0.09, 0.84)
	_settings_modal.visible = false
	_settings_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(_settings_modal)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_modal.add_child(center)

	_settings_card = PanelContainer.new()
	var st_style: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.92), Color(0.34, 0.88, 0.94, 0.42), 22, 1)
	st_style.content_margin_left = 18
	st_style.content_margin_right = 18
	st_style.content_margin_top = 14
	st_style.content_margin_bottom = 14
	_apply_glass_finish(st_style, Color(0.01, 0.04, 0.10, 0.56), 18, Vector2(0.0, 6.0))
	_settings_card.add_theme_stylebox_override("panel", st_style)
	_attach_glass_sheen(_settings_card, 22.0, 0.055, 0.28)
	center.add_child(_settings_card)

	var outer_v: VBoxContainer = VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 10)
	_settings_card.add_child(outer_v)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_row.add_theme_constant_override("separation", 8)
	outer_v.add_child(hdr_row)
	var st_ic: TextureRect = _make_modal_header_icon("SettingsHeaderIcon", "gear")
	if st_ic != null:
		hdr_row.add_child(st_ic)
	var hdr: Label = Label.new()
	hdr.text = "EINSTELLUNGEN"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_theme_font_override("font", UITheme.get_display_font(650))
	hdr.add_theme_font_size_override("font_size", 19)
	hdr.add_theme_color_override("font_color", Color(0.88, 0.99, 1.0))
	hdr.add_theme_color_override("font_shadow_color", UITheme.TEXT_SHADOW)
	hdr.add_theme_constant_override("shadow_offset_y", 1)
	hdr_row.add_child(hdr)

	var close_b: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	close_b.tooltip_text = "Schließen"
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_b.pressed.connect(func() -> void: _close_modal(_settings_modal))
	hdr_row.add_child(close_b)

	outer_v.add_child(_make_modal_divider())

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_v.add_child(scroll)

	var settings_scroll_pad: MarginContainer = MarginContainer.new()
	settings_scroll_pad.name = "SettingsScrollPad"
	settings_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_scroll_pad.add_theme_constant_override("margin_left", 2)
	settings_scroll_pad.add_theme_constant_override("margin_right", 10)
	settings_scroll_pad.add_theme_constant_override("margin_top", 2)
	settings_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(settings_scroll_pad)

	var v: VBoxContainer = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	settings_scroll_pad.add_child(v)

	_control_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "radar")
	_upgrade_option_glass(_control_btn)
	_control_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_control_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_control_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_control_btn.pressed.connect(func() -> void:
		GameState.control_mode = "joystick" if GameState.control_mode == "drag" else "drag"
		TouchInput.refresh_mode()
		_refresh_toggles()
	)
	v.add_child(_control_btn)

	_orient_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "planet")
	_upgrade_option_glass(_orient_btn)
	_orient_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_orient_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_orient_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_orient_btn.pressed.connect(func() -> void:
		var next_mode: String = "adaptive_landscape"
		if GameState.orientation_mode == "adaptive_landscape":
			next_mode = "auto_rotate"
		elif GameState.orientation_mode == "auto_rotate":
			next_mode = "portrait"
		LayoutManager.apply_orientation_mode(next_mode)
		_refresh_toggles()
	)
	v.add_child(_orient_btn)

	_audio_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "sing")
	_upgrade_option_glass(_audio_btn)
	_audio_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_audio_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_audio_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_audio_btn.pressed.connect(func() -> void:
		AudioSynth.muted = not AudioSynth.muted
		_refresh_toggles()
	)
	v.add_child(_audio_btn)

	v.add_child(_make_modal_divider())

	var sw_hdr_row: HBoxContainer = HBoxContainer.new()
	sw_hdr_row.name = "SettingsSharedWorldRow"
	sw_hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw_hdr_row.add_theme_constant_override("separation", 6)
	v.add_child(sw_hdr_row)

	var sw_hdr_ic: TextureRect = TextureRect.new()
	sw_hdr_ic.name = "SettingsSharedWorldIcon"
	sw_hdr_ic.texture = AssetLib.icon("galaxy", 14)
	sw_hdr_ic.custom_minimum_size = Vector2(14.0, 14.0)
	sw_hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sw_hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sw_hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw_hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw_hdr_row.add_child(sw_hdr_ic)

	var sw_hdr: Label = Label.new()
	sw_hdr.text = "SHARED WORLD"
	sw_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw_hdr.add_theme_font_override("font", UITheme.get_display_font(650))
	sw_hdr.add_theme_font_size_override("font_size", 12)
	sw_hdr.add_theme_color_override("font_color", Color(0.36, 0.95, 0.88, 0.92))
	sw_hdr_row.add_child(sw_hdr)

	_world_mode_btn = UITheme.make_secondary_button("", Vector2(0.0, 48.0), "galaxy")
	_upgrade_option_glass(_world_mode_btn)
	_world_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_world_mode_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_world_mode_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_world_mode_btn.pressed.connect(func() -> void:
		var next_online: bool = not GameState.online_enabled
		GameState.online_enabled = next_online
		var swm: Node = get_node_or_null("/root/SharedWorldManager")
		if swm != null and is_instance_valid(swm) and swm.has_method("set_online_enabled"):
			swm.call("set_online_enabled", next_online)
		if SaveManager.has_save(GameState.active_save_slot):
			SaveManager.save_game(GameState.active_save_slot)
		_refresh_toggles()
		_refresh_shared_world_status()
	)
	v.add_child(_world_mode_btn)

	v.add_child(_make_field_label_row("SettingsHandleRow", "tribe", "SettingsHandleIcon", "Spielername (@Handle)"))

	_handle_edit = LineEdit.new()
	_handle_edit.text = GameState.player_handle
	_handle_edit.placeholder_text = "@Spieler"
	_handle_edit.max_length = GameState.MAX_PLAYER_HANDLE_LEN
	_handle_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_handle_edit.custom_minimum_size = Vector2(0.0, 40.0)
	_handle_edit.add_theme_constant_override("minimum_character_width", 0)
	_handle_edit.add_theme_font_override("font", UITheme.get_ui_font(650))
	_handle_edit.add_theme_font_size_override("font_size", 14)
	v.add_child(_handle_edit)

	v.add_child(_make_field_label_row("SettingsServerUrlRow", "radar", "SettingsServerUrlIcon", "Server-URL"))

	_server_url_edit = LineEdit.new()
	_server_url_edit.text = GameState.server_url
	_server_url_edit.placeholder_text = "https://..."
	_server_url_edit.max_length = GameState.MAX_SERVER_URL_LEN
	_server_url_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_server_url_edit.custom_minimum_size = Vector2(0.0, 40.0)
	_server_url_edit.add_theme_constant_override("minimum_character_width", 0)
	_server_url_edit.add_theme_font_override("font", UITheme.get_ui_font(650))
	_server_url_edit.add_theme_font_size_override("font_size", 14)
	v.add_child(_server_url_edit)

	_connect_btn = UITheme.make_primary_button("Verbinden", Vector2(0.0, 44.0), "play")
	_upgrade_option_glass(_connect_btn)
	_connect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_connect_btn.pressed.connect(_on_shared_world_connect_pressed)
	v.add_child(_connect_btn)

	_sw_url_feedback_lbl = Label.new()
	_sw_url_feedback_lbl.name = "SwUrlFeedbackLabel"
	_sw_url_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sw_url_feedback_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_sw_url_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_sw_url_feedback_lbl.visible = false
	v.add_child(_sw_url_feedback_lbl)

	v.add_child(_make_modal_divider())

	var spike_btn: Button = UITheme.make_secondary_button("Entwickler: Orientierungs-Spike", Vector2(0.0, 46.0), "build")
	_upgrade_option_glass(spike_btn)
	spike_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spike_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spike_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	spike_btn.pressed.connect(func() -> void:
		_close_modal(_settings_modal)
		GameState.go_to_stage(GameState.Stage.ORIENTATION_SPIKE)
	)
	v.add_child(spike_btn)


func _refresh_toggles() -> void:
	if _control_btn != null and is_instance_valid(_control_btn):
		_control_btn.text = "Steuerung: " + ("Fester Joystick (Links)" if GameState.control_mode == "joystick" else "Dynamischer Stick (Empfohlen)")
	if _audio_btn != null and is_instance_valid(_audio_btn):
		_audio_btn.text = "Audio: " + ("Stumm" if AudioSynth.muted else "Aktiv")
	if _orient_btn != null and is_instance_valid(_orient_btn):
		var om: String = GameState.orientation_mode
		var label: String = "Querformat (Standard)"
		if om == "auto_rotate":
			label = "Auto-Rotation"
		elif om == "portrait":
			label = "Hochformat"
		_orient_btn.text = "Ausrichtung: " + label
	if _world_mode_btn != null and is_instance_valid(_world_mode_btn):
		_world_mode_btn.text = "Welt-Modus: " + ("Online (Shared World)" if GameState.online_enabled else "Offline (Nur Bots)")
	if _handle_edit != null and is_instance_valid(_handle_edit) and not _handle_edit.has_focus():
		_handle_edit.text = GameState.player_handle
	if _server_url_edit != null and is_instance_valid(_server_url_edit) and not _server_url_edit.has_focus():
		_server_url_edit.text = GameState.server_url
	_refresh_shared_world_status()


func _on_shared_world_connect_pressed() -> void:
	var handle_txt: String = _handle_edit.text.strip_edges() if (_handle_edit != null and is_instance_valid(_handle_edit)) else GameState.player_handle
	if handle_txt.is_empty():
		handle_txt = GameState.DEFAULT_PLAYER_HANDLE
	if handle_txt.length() > GameState.MAX_PLAYER_HANDLE_LEN:
		handle_txt = handle_txt.substr(0, GameState.MAX_PLAYER_HANDLE_LEN).strip_edges()
	if handle_txt.is_empty():
		handle_txt = GameState.DEFAULT_PLAYER_HANDLE

	var url_txt: String = _server_url_edit.text.strip_edges() if (_server_url_edit != null and is_instance_valid(_server_url_edit)) else GameState.server_url
	if url_txt.length() > GameState.MAX_SERVER_URL_LEN:
		url_txt = url_txt.substr(0, GameState.MAX_SERVER_URL_LEN).strip_edges()

	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	var clean_url: String = url_txt
	if not url_txt.is_empty() and swm != null and is_instance_valid(swm) and swm.has_method("_sanitize_server_url"):
		clean_url = str(swm.call("_sanitize_server_url", url_txt))
		if clean_url.is_empty():
			if _sw_url_feedback_lbl != null and is_instance_valid(_sw_url_feedback_lbl):
				_sw_url_feedback_lbl.text = "Ungültige URL (nur http:// oder https:// ohne ? # @)."
				_sw_url_feedback_lbl.add_theme_color_override("font_color", UITheme.ACCENT_RED)
				_sw_url_feedback_lbl.visible = true
			return

	GameState.player_handle = handle_txt
	GameState.server_url = clean_url
	if swm != null and is_instance_valid(swm):
		if swm.has_method("set_player_handle"):
			swm.call("set_player_handle", handle_txt)
		if swm.has_method("set_server_url"):
			swm.call("set_server_url", clean_url)
		if swm.has_method("sync_now"):
			swm.call("sync_now")
	if _sw_url_feedback_lbl != null and is_instance_valid(_sw_url_feedback_lbl):
		_sw_url_feedback_lbl.text = "Standard-Server wird genutzt." if clean_url.is_empty() else "Verbindung wird geprüft …"
		_sw_url_feedback_lbl.add_theme_color_override("font_color", UITheme.ACCENT_CYAN)
		_sw_url_feedback_lbl.visible = true
	if SaveManager.has_save(GameState.active_save_slot):
		SaveManager.save_game(GameState.active_save_slot)
	if _handle_edit != null and is_instance_valid(_handle_edit):
		_handle_edit.text = GameState.player_handle
	if _server_url_edit != null and is_instance_valid(_server_url_edit):
		_server_url_edit.text = GameState.server_url
	_refresh_shared_world_status()


func _relayout_modals() -> void:
	var is_narrow_port: bool = LayoutManager.is_portrait or LayoutManager.is_narrow_phone()
	if _new_planet_card != null and is_instance_valid(_new_planet_card):
		UITheme.clamp_modal_card(_new_planet_card, Vector2(552.0, 434.0 if is_narrow_port else 364.0), 14.0)
	if _phases_card != null and is_instance_valid(_phases_card):
		UITheme.clamp_modal_card(_phases_card, Vector2(496.0, 430.0 if is_narrow_port else 424.0), 14.0)
	if _settings_card != null and is_instance_valid(_settings_card):
		UITheme.clamp_modal_card(_settings_card, Vector2(468.0, 684.0), 14.0)


func _update_nebula_framing(is_port: bool) -> void:
	if _nebula == null or not is_instance_valid(_nebula) or _cam == null or not is_instance_valid(_cam):
		return
	var cam_basis: Basis = _cam.transform.basis
	var cam_fwd: Vector3 = -cam_basis.z
	var cam_right: Vector3 = cam_basis.x
	var dist: float = 28.0
	var lateral_offset: float = 0.0 if is_port else 1.5
	_nebula.transform = Transform3D(cam_basis, _cam.position + cam_fwd * dist + cam_right * lateral_offset)
	var quad_scale: float = 1.24 if is_port else 1.04
	_nebula.scale = Vector3.ONE * quad_scale


func _on_layout_changed(info: Dictionary) -> void:
	var narrow: bool = bool(info.get("is_narrow_phone", LayoutManager.is_narrow_phone()))
	var is_port: bool = bool(info.get("is_portrait", LayoutManager.is_portrait))
	var is_tab: bool = bool(info.get("is_tablet", LayoutManager.is_tablet))
	var raw_vp: Variant = info.get("viewport_size", LayoutManager.viewport_size)
	var vp_size: Vector2 = raw_vp as Vector2 if raw_vp is Vector2 else LayoutManager.viewport_size
	if not vp_size.is_finite() or vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = LayoutManager.viewport_size
	_is_portrait_view = is_port
	var pad: int = 12 if narrow else (24 if is_tab else 20)
	if _root_margin != null and is_instance_valid(_root_margin):
		LayoutManager.apply_safe_margins(_root_margin, pad)

	if _align_v != null and is_instance_valid(_align_v):
		_align_v.alignment = BoxContainer.ALIGNMENT_BEGIN if is_port else BoxContainer.ALIGNMENT_CENTER

	if _menu_card != null and is_instance_valid(_menu_card):
		var max_w: float = 376.0
		if not is_port and vp_size.x < 820.0:
			max_w = clampf(vp_size.x * 0.48, 260.0, 376.0)
		elif is_tab and not is_port:
			max_w = 412.0
		var safe_card_w: float = LayoutManager.get_safe_modal_size(Vector2(max_w, 9999.0), float(pad)).x
		if not is_finite(safe_card_w) or safe_card_w <= 0.0:
			safe_card_w = max_w
		_menu_card.custom_minimum_size = Vector2(safe_card_w, 0.0)
		_menu_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if is_port else Control.SIZE_SHRINK_BEGIN
		if _menu_card_style != null:
			var pad_h: int = 16 if narrow else (22 if is_tab else 20)
			var pad_v: int = 14 if narrow else (20 if is_tab else 18)
			_menu_card_style.content_margin_left = pad_h
			_menu_card_style.content_margin_right = pad_h
			_menu_card_style.content_margin_top = pad_v
			_menu_card_style.content_margin_bottom = pad_v
		if _menu_cv != null and is_instance_valid(_menu_cv):
			_menu_cv.add_theme_constant_override("separation", 9 if narrow else (13 if is_tab else 12))
		if _menu_cta_v != null and is_instance_valid(_menu_cta_v):
			_menu_cta_v.add_theme_constant_override("separation", 7 if narrow else (10 if is_tab else 9))
		if _idle_banner != null and is_instance_valid(_idle_banner):
			_idle_banner.custom_minimum_size = Vector2(safe_card_w, 0.0)
			_idle_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if is_port else Control.SIZE_SHRINK_BEGIN

	if _menu_eyebrow_lbl != null and is_instance_valid(_menu_eyebrow_lbl):
		_menu_eyebrow_lbl.add_theme_font_size_override("font_size", 10 if narrow else 11)

	if _sub_lbl != null and is_instance_valid(_sub_lbl):
		_sub_lbl.visible = vp_size.y >= 430.0

	if _title_lbl != null and is_instance_valid(_title_lbl):
		_title_lbl.add_theme_font_size_override("font_size", 38 if narrow else (52 if is_tab else 46))

	if _idle_toast != null and is_instance_valid(_idle_toast):
		var safe_top: float = float(_root_margin.get_theme_constant("margin_top")) if (_root_margin != null and is_instance_valid(_root_margin)) else 18.0
		_idle_toast.offset_top = maxf(18.0, safe_top + 2.0)

	if _dock_pad != null and is_instance_valid(_dock_pad):
		_dock_pad.add_theme_constant_override("margin_top", 6 if not is_tab else 8)
		_dock_pad.add_theme_constant_override("margin_bottom", 18 if narrow else (14 if is_tab else 12))

	if _dock_row != null and is_instance_valid(_dock_row):
		_dock_row.alignment = FlowContainer.ALIGNMENT_CENTER if is_port else FlowContainer.ALIGNMENT_BEGIN
		_dock_row.add_theme_constant_override("h_separation", 26 if is_port else (28 if is_tab else 24))
		_rebuild_dock_orbs()

	if _cam != null and is_instance_valid(_cam):
		if is_port:
			_cam.look_at_from_position(Vector3(0.0, 3.0, 11.8), Vector3(0.0, 1.85, 0.0))
		else:
			_cam.look_at_from_position(Vector3(0.0, 2.8, 8.4), Vector3(1.25, 0.0, 0.0))

	_relayout_modals()
	_update_nebula_framing(is_port)

	if _galaxy_pivot != null and is_instance_valid(_galaxy_pivot):
		if is_port:
			_galaxy_pivot.position = Vector3(0.0, PORTRAIT_PIVOT_Y, -0.6)
			_galaxy_pivot.scale = Vector3.ONE * 0.82
		else:
			_galaxy_pivot.position = Vector3(2.45, 0.0, 0.0)
			_galaxy_pivot.scale = Vector3.ONE * (1.06 if is_tab else 1.0)
	if _stardust != null and is_instance_valid(_stardust):
		_stardust.position = Vector3(0.0, 0.0, -7.5) if is_port else Vector3(1.6, 0.4, -7.5)
