extends Node3D

const CivGlobeNav = preload("res://src/stages/civ/civ_globe_nav.gd")
const CivCityPlanner = preload("res://src/stages/civ/civ_city_planner.gd")
const CivDiplomacy = preload("res://src/stages/civ/civ_diplomacy.gd")
const CivVfx = preload("res://src/stages/civ/civ_vfx.gd")

const GLOBE_RADIUS: float = 10.5
const SUPERWEAPON_UNLOCK_CITIES: int = 3
const DOMAIN_COSTS: Dictionary = {"land": 450, "sea": 550, "air": 750}
const DOMAIN_SPEEDS: Dictionary = {"land": 0.24, "sea": 0.22, "air": 0.36}

var _nav: CivGlobeNav = CivGlobeNav.new()
var _vfx: CivVfx = CivVfx.new()

var _cam: Camera3D
var _orbit_yaw: float = 0.22
var _orbit_pitch: float = 0.24
var _orbit_dist: float = 23.5
var _globe_root: Node3D
var _clouds_mesh: MeshInstance3D = null
var _selection_ring: MeshInstance3D
var _selection_ring_base_scale: float = 1.0

var _selected_city_idx: int = 0
var _selected_geyser_idx: int = -1
var _selected_domain: String = "land"

var _cities: Array[Dictionary] = []
var _geysers: Array[Dictionary] = []
var _vehicles: Array[Dictionary] = []
var _ambient_airships: Array[Dictionary] = []
var _ambient_time: float = 0.0
var _popup_accum: float = 0.0

var _military_score: int = 0
var _economic_score: int = 0
var _religious_score: int = 0
var _income_accum: float = 0.0
var _diplo_accum: float = 0.0
var _last_income_per_sec: float = 0.0

# Superweapon cooldowns
var _cd_orbital: float = 0.0
var _cd_buyout: float = 0.0
var _cd_wave: float = 0.0

# Planet Unification -> Space cinematic transition state
var _transitioning_to_space: bool = false
var _transition_t: float = 0.0
var _launch_ship: Node3D = null
var _unification_announced: bool = false

# HUD references
var _hud_canvas: CanvasLayer = null
var _root_margin: MarginContainer
var _top_margin: MarginContainer = null
var _money_chip: Dictionary = {}
var _income_chip: Dictionary = {}
var _cities_chip: Dictionary = {}
var _info_pill: PanelContainer = null
var _top_bar_box: BoxContainer = null
var _city_info_lbl: Label
var _status_lbl: Label
var _plan_orb: Button = null
var _diplo_orb: Button = null
var _veh_ed_orb: Button = null
var _bld_ed_orb: Button = null
var _space_orb: Button = null
var _top_orbs: Array[Button] = []
var _radar_wrap: MarginContainer = null
var _radar: SporeHUD.RadarMinimap = null
var _dock_wrap: MarginContainer = null
var _thumb_dock: Control = null
var _dock_orbs: Array[Button] = []
var _domain_btns: Dictionary = {}
var _sw_orbital_btn: Button
var _sw_buyout_btn: Button
var _sw_wave_btn: Button
var _was_sw_unlocked: bool = false
var _last_is_narrow: bool = false
var _last_short_land: bool = false
var _last_space_label: String = ""
var _last_cities_chip_txt: String = ""
var _last_civ_ch_tip: String = ""
var _last_income_tip: String = ""
var _last_ur_income_mult: float = 1.0

# Modal overlays
var _modal_layer: CanvasLayer
var _planner_overlay: Control = null
var _planner_card: PanelContainer = null
var _planner_grid: GridContainer = null
var _planner_hall_pill: PanelContainer = null
var _planner_city_idx: int = 0
var _planner_selected_slot: int = 0
var _planner_slot_btns: Array[Button] = []
var _planner_title_lbl: Label = null
var _planner_stats_lbl: Label = null
var _planner_metrics_flow: HFlowContainer = null
var _planner_metric_lbls: Dictionary = {}
var _planner_synergy_lbl: Label = null
var _diplo_overlay: Control = null
var _diplo_card: PanelContainer = null
var _diplo_scroll: ScrollContainer = null
var _diplo_list_box: VBoxContainer = null
var _transition_banner_wrap: CenterContainer = null
var _transition_banner: PanelContainer = null


static func _sanitize_finite(val: Variant, fallback: float = 0.0) -> float:
	if typeof(val) != TYPE_INT and typeof(val) != TYPE_FLOAT:
		return fallback
	var num: float = float(val)
	if not is_finite(num):
		return fallback
	return num


static func _safe_normalized(v: Vector3, fallback: Vector3 = Vector3.UP) -> Vector3:
	if not v.is_finite():
		return fallback
	var len_sq: float = v.length_squared()
	if not is_finite(len_sq) or len_sq <= 1e-8:
		return fallback
	return v / sqrt(len_sq)


static func _domain_label(domain: String) -> String:
	match domain:
		"land":
			return "Land"
		"sea":
			return "See"
		"air":
			return "Luft"
		_:
			return domain.capitalize()


static func _owner_label(owner_str: String) -> String:
	match owner_str:
		"player":
			return "Spieler"
		"rival":
			return "Rivale"
		_:
			return "Neutral"


static func _turret_label(count: int) -> String:
	return "1 Turm" if count == 1 else "%d Türme" % maxi(0, count)


static func compute_city_income(factories: int, geysers: int, happiness: float, trait_mult: float = 1.0) -> float:
	var safe_factories: int = maxi(0, factories)
	var safe_geysers: int = maxi(0, geysers)
	var safe_happiness: float = clampf(_sanitize_finite(happiness, 0.5), 0.0, 1.0)
	var safe_trait_mult: float = maxf(0.0, _sanitize_finite(trait_mult, 1.0))
	var base: float = 12.0 + float(safe_factories) * 28.0 + float(safe_geysers) * 35.0
	var happy_factor: float = clampf(0.5 + safe_happiness * 0.8, 0.5, 1.5)
	var total: float = base * happy_factor * safe_trait_mult
	return total if (is_finite(total) and total >= 0.0) else 0.0


static func compute_civ_trait(mil: int, eco: int, rel: int) -> int:
	if mil >= eco and mil >= rel and mil > 0:
		return GameState.TraitColor.RED
	if eco >= mil and eco >= rel and eco > 0:
		return GameState.TraitColor.BLUE
	if rel > 0:
		return GameState.TraitColor.GREEN
	return GameState.TraitColor.BLUE


func _ready() -> void:
	GameState.current_stage = GameState.Stage.CIV
	TouchInput.set_gameplay_capture(true)
	TouchInput.pinch_zoom.connect(_on_pinch)
	TouchInput.orbit_drag.connect(_on_orbit)
	TouchInput.world_tap.connect(_on_world_tap)
	_build_planet()
	_spawn_cities_and_geysers()
	var avoid_normals: Array[Vector3] = []
	for c_av: Dictionary in _cities:
		avoid_normals.append(c_av["normal"] as Vector3)
	for g_av: Dictionary in _geysers:
		avoid_normals.append(g_av["normal"] as Vector3)
	CivGlobeNav.decorate_continents(_globe_root, avoid_normals)
	_spawn_ambient_airships()
	_recompute_all_city_stats()
	_build_ui()
	_update_selection_ring()
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_on_layout_changed(LayoutManager.get_layout_info())
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and swm.has_signal("world_event_received"):
		var ev_cb: Callable = Callable(self, "_on_world_event_received")
		if not swm.is_connected("world_event_received", ev_cb):
			swm.connect("world_event_received", ev_cb)


func _exit_tree() -> void:
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and swm.has_signal("world_event_received"):
		var ev_cb: Callable = Callable(self, "_on_world_event_received")
		if swm.is_connected("world_event_received", ev_cb):
			swm.disconnect("world_event_received", ev_cb)
	TouchInput.set_hud_exclusion_rects([])
	TouchInput.set_joystick_bottom_clearance(0.0)
	TouchInput.set_gameplay_capture(false)
	_vfx.clear()
	_clouds_mesh = null


func _build_planet() -> void:
	var env_node: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.04, 0.09)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.glow_enabled = true
	env.glow_intensity = 0.22
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.35
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.64, 0.88)
	env.ambient_light_energy = 0.48
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.14
	env.adjustment_brightness = 0.97
	env_node.environment = env
	add_child(env_node)

	# Deep-space cosmic nebula sky dome behind the starfield
	var sky_dome: MeshInstance3D = MeshInstance3D.new()
	sky_dome.name = "NebulaSkyDome"
	var sky_sph: SphereMesh = SphereMesh.new()
	sky_sph.radius = 95.0
	sky_sph.height = 190.0
	sky_sph.radial_segments = 48
	sky_sph.rings = 24
	sky_dome.mesh = sky_sph
	sky_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sky_mat: StandardMaterial3D = StandardMaterial3D.new()
	sky_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sky_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	sky_mat.albedo_color = Color(0.26, 0.34, 0.50)
	var nebula_tex: Texture2D = AssetLib.texture("res://assets/textures/galaxy_bg.jpg")
	if nebula_tex != null:
		sky_mat.albedo_texture = nebula_tex
	sky_dome.material_override = sky_mat
	add_child(sky_dome)

	# Deep-space starfield around the rotating planet
	var smat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.95, 0.98, 1.0), 0.1, 0.0, Color(0.95, 0.98, 1.0))
	var rng_s: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_s.seed = 4401
	for si: int in range(110):
		var st: MeshInstance3D = PartMeshFactory._sphere(rng_s.randf_range(0.08, 0.20), smat)
		var dir_s: Vector3 = _safe_normalized(Vector3(rng_s.randf_range(-1.0, 1.0), rng_s.randf_range(-1.0, 1.0), rng_s.randf_range(-1.0, 1.0)), Vector3.UP)
		st.position = dir_s * rng_s.randf_range(42.0, 68.0)
		add_child(st)

	_cam = Camera3D.new()
	add_child(_cam)
	_update_camera()

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-24.0, 48.0, 0.0)
	sun.light_color = Color(1.0, 0.96, 0.90)
	sun.light_energy = 0.98
	add_child(sun)

	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(8.0, -96.0, 0.0)
	fill.light_color = Color(0.42, 0.66, 0.98)
	fill.light_energy = 0.34
	add_child(fill)

	_globe_root = Node3D.new()
	add_child(_globe_root)
	CivGlobeNav.build_planet_visuals(_globe_root)

	# Upgrade PlanetClouds to a seamless 3D procedural translucent wisp shader
	var clouds: MeshInstance3D = _globe_root.get_node_or_null("PlanetClouds") as MeshInstance3D
	if clouds != null:
		var csph: SphereMesh = SphereMesh.new()
		csph.radius = GLOBE_RADIUS + 0.78
		csph.height = (GLOBE_RADIUS + 0.78) * 2.0
		csph.radial_segments = 64
		csph.rings = 36
		clouds.mesh = csph
		clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cloud_shader: Shader = Shader.new()
		cloud_shader.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded, cull_back;

uniform vec3 sun_dir = vec3(0.68, 0.41, 0.61);
uniform vec4 sunlit_tint : source_color = vec4(1.0, 0.96, 0.88, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.48, 0.62, 0.82, 1.0);
uniform float max_alpha : hint_range(0.0, 0.22) = 0.22;
uniform float drift_speed = 0.008;

varying vec3 v_obj_dir;
varying vec3 v_world_n;

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(i + vec3(0.0, 0.0, 0.0)), hash3(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z
	);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.55;
	v += a * vnoise3(p); p = p * 2.06 + vec3(1.7, 9.2, 4.1); a *= 0.48;
	v += a * vnoise3(p); p = p * 2.12 + vec3(8.3, 2.8, 5.7); a *= 0.48;
	v += a * vnoise3(p);
	return v / 0.94072;
}

void vertex() {
	v_obj_dir = normalize(VERTEX);
	v_world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float t = TIME * drift_speed;
	vec3 d = normalize(v_obj_dir);
	vec3 p = vec3(d.x * 2.35, d.y * 4.4, d.z * 2.35);
	vec3 warp = vec3(
		vnoise3(p * 0.85 + vec3(t * 1.4, -t * 0.6, t * 0.9)),
		vnoise3(p * 0.85 + vec3(-t * 0.9, t * 1.1, 3.7)),
		vnoise3(p * 0.85 + vec3(2.4, t * 0.7, -t * 1.2))
	);
	float base_n = fbm3(p + (warp - 0.5) * 1.35 + vec3(t * 0.8, 0.0, -t * 0.5));
	float fine_n = vnoise3(p * 2.4 + vec3(-t * 1.3, t * 0.8, t * 1.0));
	float wisp_raw = base_n * 0.78 + fine_n * 0.22;
	float wisp = smoothstep(0.47, 0.72, wisp_raw);

	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float edge_boost = mix(0.68, 1.0, smoothstep(0.15, 0.85, 1.0 - ndotv));

	float sun_dot = dot(normalize(v_world_n), normalize(sun_dir));
	float day_mask = smoothstep(-0.22, 0.48, sun_dot);
	vec3 col = mix(shadow_tint.rgb, sunlit_tint.rgb, day_mask);
	float night_fade = mix(0.52, 1.0, day_mask);
	float pole_fade = 1.0 - smoothstep(0.84, 0.99, abs(d.y)) * 0.35;

	ALBEDO = col;
	ALPHA = clamp(wisp * edge_boost * night_fade * pole_fade * max_alpha, 0.0, 0.22);
}
"""
		var cloud_mat: ShaderMaterial = ShaderMaterial.new()
		cloud_mat.shader = cloud_shader
		cloud_mat.set_shader_parameter("sun_dir", _safe_normalized(sun.transform.basis.z, Vector3.BACK))
		clouds.material_override = cloud_mat
		_clouds_mesh = clouds

	# Replace atmosphere shell with a smooth high-subdivision Fresnel limb glow
	var atmo: MeshInstance3D = _globe_root.get_node_or_null("AtmosphereHalo") as MeshInstance3D
	if atmo != null:
		var asph: SphereMesh = SphereMesh.new()
		asph.radius = GLOBE_RADIUS + 0.92
		asph.height = (GLOBE_RADIUS + 0.92) * 2.0
		asph.radial_segments = 64
		asph.rings = 32
		atmo.mesh = asph
		atmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var atmo_mat: ShaderMaterial = ShaderMaterial.new()
		atmo_mat.shader = load("res://src/shaders/planet_atmosphere.gdshader")
		atmo_mat.set_shader_parameter("atmosphere_color", Color(0.28, 0.78, 1.0, 0.88))
		atmo_mat.set_shader_parameter("intensity", 0.72)
		atmo_mat.set_shader_parameter("power", 3.2)
		atmo.material_override = atmo_mat

	var ring_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(UITheme.ACCENT_AMBER, 0.22, 0.08, UITheme.ACCENT_AMBER)
	ring_mat.emission_energy_multiplier = 1.25
	var ring_torus: TorusMesh = TorusMesh.new()
	ring_torus.inner_radius = 1.24
	ring_torus.outer_radius = 1.38
	ring_torus.rings = 40
	ring_torus.ring_segments = 16
	_selection_ring = MeshInstance3D.new()
	_selection_ring.name = "SelectionHaloRing"
	_selection_ring.mesh = ring_torus
	_selection_ring.material_override = ring_mat
	_selection_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_globe_root.add_child(_selection_ring)


func _spawn_cities_and_geysers() -> void:
	# 1 Player Capital + 6 Rival Nations = 7 cities across 3 landmasses + ocean channels
	var city_dirs: Array[Vector3] = [
		Vector3(0.0, 0.16, 1.0),
		Vector3(0.54, 0.24, 0.80),
		Vector3(-0.56, 0.18, 0.80),
		Vector3(0.45, -0.34, -0.82),
		Vector3(-0.32, -0.28, -0.90),
		Vector3(0.06, 0.92, -0.38),
		Vector3(-0.18, -0.92, 0.34),
	]
	var city_names: Array[String] = [
		"Gloopopolis",
		"Eisengrad",
		"Goldhafen",
		"Sternenlicht",
		"Küstentor",
		"Nordwacht",
		"Südwall",
	]
	var styles: Array[String] = [
		"player",
		"military",
		"economic",
		"religious",
		"military",
		"religious",
		"economic",
	]
	var trait_b: Dictionary = GameState.get_consequence_passive_bonuses()
	var diplo_bonus: float = float(trait_b.get("diplomacy_bonus", 0.0))
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	var swm_online: bool = swm != null and bool(swm.get("is_online"))

	for i: int in range(city_dirs.size()):
		var n: Vector3 = CivGlobeNav.find_nearest_land_point(city_dirs[i].normalized())
		var surf_r: float = CivGlobeNav.surface_radius_at(n)
		var city_node: Node3D = Node3D.new()
		city_node.position = n * surf_r
		_orient_to_normal(city_node, n)
		_globe_root.add_child(city_node)

		var is_player: bool = (i == 0)
		var city_name: String = city_names[i]
		var city_style: String = styles[i]
		var owner_handle: String = ""
		var is_online_peer: bool = false
		var peer_building_dna: Dictionary = {}
		if not is_player and swm_online:
			var online_v: Variant = swm.call("pick_stage_rival", "civ", i - 1)
			if online_v is Dictionary and not (online_v as Dictionary).is_empty():
				var online_pick: Dictionary = online_v as Dictionary
				is_online_peer = true
				owner_handle = str(online_pick.get("handle", "")).strip_edges()
				var pick_style: String = str(online_pick.get("city_style", "")).strip_edges()
				if pick_style == "military" or pick_style == "economic" or pick_style == "religious":
					city_style = pick_style
				var peer_planet_name: String = str(online_pick.get("planet_name", "")).strip_edges()
				if not peer_planet_name.is_empty():
					city_name = peer_planet_name
				var bundle_v: Variant = online_pick.get("dna_bundle", null)
				if bundle_v is Dictionary:
					var b_dna_v: Variant = (bundle_v as Dictionary).get("building", null)
					if b_dna_v is Dictionary and not (b_dna_v as Dictionary).is_empty():
						peer_building_dna = (b_dna_v as Dictionary).duplicate(true)
				if peer_building_dna.is_empty():
					var op_dna_v: Variant = online_pick.get("dna", null)
					if op_dna_v is Dictionary and not (op_dna_v as Dictionary).is_empty():
						var op_dna_dict: Dictionary = op_dna_v as Dictionary
						if str(op_dna_dict.get("mode", "")) == "building":
							peer_building_dna = op_dna_dict.duplicate(true)

		var col: Color = _faction_color(is_player, city_style)
		var plaza_mesh: CylinderMesh = CylinderMesh.new()
		plaza_mesh.top_radius = 1.12
		plaza_mesh.bottom_radius = 1.22
		plaza_mesh.height = 0.28
		plaza_mesh.radial_segments = 32
		var plaza_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.58, 0.56, 0.52), 0.76, 0.04)
		plaza_mat.emission_enabled = false
		plaza_mat.rim_enabled = true
		plaza_mat.rim = 0.18
		plaza_mat.rim_tint = 0.30
		var stone_plaza: MeshInstance3D = MeshInstance3D.new()
		stone_plaza.name = "CityStonePlaza"
		stone_plaza.mesh = plaza_mesh
		stone_plaza.material_override = plaza_mat
		stone_plaza.position.y = 0.14
		city_node.add_child(stone_plaza)

		var faction_mat: StandardMaterial3D = _make_city_faction_mat(col)
		var wall_torus: TorusMesh = TorusMesh.new()
		wall_torus.inner_radius = 1.06
		wall_torus.outer_radius = 1.24
		wall_torus.rings = 32
		wall_torus.ring_segments = 14
		var base_dome: MeshInstance3D = MeshInstance3D.new()
		base_dome.name = "CityWallRim"
		base_dome.mesh = wall_torus
		base_dome.material_override = faction_mat
		base_dome.position.y = 0.24
		city_node.add_child(base_dome)

		var inner_torus: TorusMesh = TorusMesh.new()
		inner_torus.inner_radius = 0.44
		inner_torus.outer_radius = 0.54
		inner_torus.rings = 28
		inner_torus.ring_segments = 12
		var inner_ring: MeshInstance3D = MeshInstance3D.new()
		inner_ring.name = "CityInnerRing"
		inner_ring.mesh = inner_torus
		inner_ring.material_override = faction_mat
		inner_ring.position.y = 0.285
		city_node.add_child(inner_ring)

		var hall_holder: Node3D = Node3D.new()
		hall_holder.position.y = 0.28
		city_node.add_child(hall_holder)
		if is_online_peer and not peer_building_dna.is_empty():
			var peer_hall: Node3D = PartMeshFactory.build_creature_actor(CreatureDNA.sanitize(peer_building_dna))
			if peer_hall != null:
				peer_hall.scale = Vector3.ONE * 0.42
				hall_holder.add_child(peer_hall)
			else:
				_populate_city_hall(hall_holder, false, city_style)
		else:
			_populate_city_hall(hall_holder, is_player, city_style)

		var slot_ring: Node3D = Node3D.new()
		city_node.add_child(slot_ring)

		var dip: Dictionary = CivDiplomacy.init_relation(city_style, diplo_bonus)
		var slots: Array[String] = CivCityPlanner.make_default_slots(is_player)
		var city_dict: Dictionary = {
			"index": i,
			"name": city_name,
			"owner_handle": owner_handle,
			"is_online_player": is_online_peer,
			"normal": n,
			"node": city_node,
			"base_mesh": base_dome,
			"inner_ring_mesh": inner_ring,
			"hall_holder": hall_holder,
			"slot_ring_node": slot_ring,
			"owner": "player" if is_player else "rival",
			"style": city_style,
			"hp": 155.0 if is_player else 140.0,
			"max_hp": 155.0 if is_player else 140.0,
			"trade": 0.0,
			"convert": 0.0,
			"slots": slots,
			"houses": 1,
			"factories": 1,
			"entertainment": 1,
			"turrets": 1,
			"happiness": 0.8,
			"income_per_sec": 40.0,
			"synergy_text": "",
			"relation": 100.0 if is_player else float(dip["relation"]),
			"diplomacy_status": "captured" if is_player else str(dip["diplomacy_status"]),
			"raid_timer": float(dip["raid_timer"]),
		}
		CivCityPlanner.rebuild_city_slot_meshes(city_dict)
		_cities.append(city_dict)

	# 6 Spice Geysers placed on land around the globe (contestable in capture battles)
	var geyser_dirs: Array[Vector3] = [
		Vector3(0.24, 0.04, 0.97),
		Vector3(-0.28, 0.36, 0.89),
		Vector3(0.80, 0.12, 0.58),
		Vector3(0.10, -0.45, -0.88),
		Vector3(-0.52, -0.15, -0.84),
		Vector3(0.28, 0.84, -0.46),
	]
	for gi: int in range(geyser_dirs.size()):
		var gn: Vector3 = CivGlobeNav.find_nearest_land_point(geyser_dirs[gi].normalized())
		var g_owner: String = "player" if gi == 0 else ("rival" if gi >= 4 else "neutral")
		var g_col: Color = _geyser_color(g_owner)
		var g_node: Node3D = Node3D.new()
		g_node.position = gn * CivGlobeNav.surface_radius_at(gn)
		_orient_to_normal(g_node, gn)
		_globe_root.add_child(g_node)

		var g_model: Node3D = AssetLib.spawn_model("spice_geyser", 0.62, Color(1.0, 1.0, 1.0))
		if g_model != null:
			_style_spice_geyser_materials(g_model, g_col)
			g_node.add_child(g_model)
		else:
			var cone: MeshInstance3D = PartMeshFactory._cone(0.52, 1.15, PartMeshFactory.make_solid_material(Color(0.54, 0.48, 0.44), 0.72, 0.08, Color(0.46, 0.39, 0.34)))
			cone.name = "GeyserRockCone"
			cone.position.y = 0.52
			_style_spice_geyser_materials(cone, g_col)
			g_node.add_child(cone)
			g_model = cone

		var plume_col: Color = g_col.lerp(Color(1.0, 0.74, 0.24), 0.45)
		var plume_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(plume_col, 0.22, 0.0, plume_col)
		plume_mat.emission_energy_multiplier = 0.92
		var plume: MeshInstance3D = PartMeshFactory._sphere(0.24, plume_mat)
		plume.position.y = 0.92
		g_node.add_child(plume)

		# Rising golden spice plumes / glowing steam motes (ACES-safe below white-out)
		var steam_col: Color = g_col.lerp(Color(1.0, 0.80, 0.26), 0.58)
		var steam_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(
			Color(steam_col.r, steam_col.g, steam_col.b, 0.72),
			0.28,
			0.0,
			steam_col
		)
		steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		steam_mat.emission_energy_multiplier = 1.02
		var steam_motes: Array[Dictionary] = []
		for mi: int in range(6):
			var mote_r: float = 0.11 + 0.03 * float(mi % 3)
			var mote: MeshInstance3D = PartMeshFactory._sphere(mote_r, steam_mat)
			mote.position = Vector3(0.0, 0.78, 0.0)
			g_node.add_child(mote)
			steam_motes.append({
				"mesh": mote,
				"phase": float(mi) / 6.0,
				"speed": 0.40 + 0.07 * float(mi % 3),
				"drift_ang": float(mi) * TAU / 6.0,
				"drift_rad": 0.18 + 0.10 * float(mi % 2),
				"max_h": 1.65 + 0.35 * float(mi % 3),
				"base_s": 0.85 + 0.25 * float(mi % 2),
			})

		var owner_ring_mesh: TorusMesh = TorusMesh.new()
		owner_ring_mesh.inner_radius = 0.56
		owner_ring_mesh.outer_radius = 0.68
		owner_ring_mesh.rings = 28
		owner_ring_mesh.ring_segments = 10
		var owner_ring: MeshInstance3D = MeshInstance3D.new()
		owner_ring.name = "GeyserOwnerRing"
		owner_ring.mesh = owner_ring_mesh
		owner_ring.material_override = _make_city_faction_mat(g_col)
		owner_ring.position.y = 0.12
		owner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_node.add_child(owner_ring)

		var aura_ring_mesh: TorusMesh = TorusMesh.new()
		aura_ring_mesh.inner_radius = 0.70
		aura_ring_mesh.outer_radius = 0.80
		aura_ring_mesh.rings = 28
		aura_ring_mesh.ring_segments = 8
		var aura_ring: MeshInstance3D = MeshInstance3D.new()
		aura_ring.name = "GeyserAuraHalo"
		aura_ring.mesh = aura_ring_mesh
		aura_ring.material_override = _make_geyser_aura_mat(g_col)
		aura_ring.position.y = 0.16
		aura_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_node.add_child(aura_ring)

		_geysers.append({
			"index": gi,
			"name": "Gewürz-Geysir %d" % (gi + 1),
			"normal": gn,
			"node": g_node,
			"geyser_model": g_model,
			"owner_ring": owner_ring,
			"aura_ring": aura_ring,
			"plume_mesh": plume,
			"steam_mat": steam_mat,
			"steam_motes": steam_motes,
			"owner": g_owner,
			"hp": 80.0 if g_owner == "rival" else 55.0,
			"max_hp": 80.0 if g_owner == "rival" else 55.0,
		})


func _populate_city_hall(holder: Node3D, is_player: bool, style: String = "player") -> void:
	for ch: Node in holder.get_children():
		ch.queue_free()
	if is_player:
		var custom_hall: Node3D = PartMeshFactory.build_creature_actor(GameState.building_dna)
		custom_hall.scale = Vector3.ONE * 0.42
		holder.add_child(custom_hall)
	else:
		var style_accent: Color = _faction_color(false, style)
		var ch_glb: Node3D = AssetLib.spawn_model("city_hall", 0.36, Color.WHITE)
		if ch_glb != null:
			ch_glb.position.y = 1.04 * 0.36
			_style_city_hall_materials(ch_glb, style_accent)
			holder.add_child(ch_glb)
		else:
			var spire: MeshInstance3D = PartMeshFactory._cone(0.54, 1.32, PartMeshFactory.make_solid_material(Color(0.92, 0.90, 0.84), 0.35))
			spire.position.y = 0.65
			holder.add_child(spire)


func _style_city_hall_materials(node: Node, style_accent: Color) -> void:
	var wall_col: Color = Color(0.86, 0.81, 0.74).lerp(style_accent, 0.08)
	var roof_col: Color = style_accent.lerp(Color(0.92, 0.89, 0.84), 0.18)
	var spire_col: Color = Color(0.95, 0.78, 0.32).lerp(style_accent, 0.12)
	var win_col: Color = Color(0.96, 0.78, 0.44).lerp(style_accent, 0.08)
	var win_emit: Color = Color(1.0, 0.80, 0.44)
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh_name: String = mi.name.to_lower()
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var raw_mat: Material = mi.mesh.surface_get_material(s)
				if raw_mat == null:
					raw_mat = mi.get_surface_override_material(s)
				var mat_name: String = raw_mat.resource_name.to_lower().strip_edges() if raw_mat != null else ""
				var is_window: bool = (
					mat_name.find("glass") != -1
					or mat_name.find("window") != -1
					or mat_name.find("cyan") != -1
					or mat_name.find("glow") != -1
					or mat_name.find("emit") != -1
					or mesh_name.find("sphere") != -1
					or mesh_name.find("cylinder.002") != -1
					or mesh_name.find("cylinder_002") != -1
				)
				var is_spire: bool = (
					mat_name.find("gold") != -1
					or mat_name.find("spire") != -1
					or mesh_name.find("cone") != -1
				)
				var is_roof_fin: bool = (
					mat_name.find("titanium") != -1
					or mat_name.find("roof") != -1
					or mat_name.find("banner") != -1
					or mat_name.find("metal") != -1
					or mesh_name.find("cube") != -1
				)
				var dup: StandardMaterial3D = StandardMaterial3D.new()
				dup.albedo_texture = null
				dup.emission_texture = null
				dup.vertex_color_use_as_albedo = false
				dup.cull_mode = BaseMaterial3D.CULL_DISABLED
				dup.metallic_specular = 0.30
				dup.rim_enabled = true
				dup.emission_enabled = true
				if is_window:
					dup.albedo_color = win_col
					dup.metallic = 0.08
					dup.roughness = 0.56
					dup.rim = 0.42
					dup.rim_tint = 0.40
					dup.emission = win_emit
					dup.emission_energy_multiplier = 0.38
				elif is_spire:
					dup.albedo_color = spire_col
					dup.metallic = 0.22
					dup.roughness = 0.48
					dup.rim = 0.48
					dup.rim_tint = 0.42
					dup.emission = spire_col
					dup.emission_energy_multiplier = 0.11
				elif is_roof_fin:
					dup.albedo_color = roof_col
					dup.metallic = 0.12
					dup.roughness = 0.58
					dup.rim = 0.46
					dup.rim_tint = 0.30
					dup.emission = roof_col
					dup.emission_energy_multiplier = 0.09
				else:
					dup.albedo_color = wall_col
					dup.metallic = 0.06
					dup.roughness = 0.68
					dup.rim = 0.40
					dup.rim_tint = 0.38
					dup.emission = wall_col.lerp(Color(1.0, 0.92, 0.80), 0.45)
					dup.emission_energy_multiplier = 0.07
				mi.set_surface_override_material(s, dup)
	for ch: Node in node.get_children():
		_style_city_hall_materials(ch, style_accent)


func _tint_node_meshes(node: Node, tint: Color) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.material_override is StandardMaterial3D:
			var dup_ov: StandardMaterial3D = (mi.material_override as StandardMaterial3D).duplicate()
			dup_ov.albedo_color = tint
			mi.material_override = dup_ov
		elif mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var smat: Material = mi.get_active_material(s)
				if smat is StandardMaterial3D:
					var dup: StandardMaterial3D = (smat as StandardMaterial3D).duplicate()
					dup.albedo_color = tint
					mi.set_surface_override_material(s, dup)
	for ch: Node in node.get_children():
		_tint_node_meshes(ch, tint)


func _style_spice_geyser_materials(g_model: Node, owner_col: Color) -> void:
	var rock_albedo: Color = Color(0.54, 0.48, 0.44, 1.0)
	var rock_emit: Color = Color(0.46, 0.39, 0.34, 1.0)
	if g_model is MeshInstance3D:
		var mi: MeshInstance3D = g_model as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh_name: String = mi.name.to_lower()
		var is_rock_node: bool = (
			mesh_name.find("mound") != -1
			or mesh_name.find("rock") != -1
			or mesh_name.find("crater") != -1
			or mesh_name.find("base") != -1
			or mesh_name.find("cone") != -1
		)
		var is_spice_node: bool = (
			mesh_name.find("spice") != -1
			or mesh_name.find("pool") != -1
			or mesh_name.find("shard") != -1
			or mesh_name.find("fissure") != -1
			or mesh_name.find("crystal") != -1
			or mesh_name.find("glow") != -1
			or mesh_name.find("ring") != -1
			or mesh_name.find("plume") != -1
		)
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var raw_mat: Material = mi.mesh.surface_get_material(s)
				if raw_mat == null:
					raw_mat = mi.get_surface_override_material(s)
				var mat_name: String = raw_mat.resource_name.to_lower().strip_edges() if raw_mat != null else ""
				var is_rock_mat: bool = (
					mat_name.find("mound") != -1
					or mat_name.find("rock") != -1
					or mat_name.find("crater") != -1
					or mat_name.find("base") != -1
				)
				var is_spice_mat: bool = (
					mat_name.find("spice") != -1
					or mat_name.find("fissure") != -1
					or mat_name.find("crystal") != -1
					or mat_name.find("pool") != -1
					or mat_name.find("glow") != -1
					or mat_name.find("ring") != -1
					or mat_name.find("plume") != -1
				)
				var is_spice_glow: bool = (is_spice_mat or is_spice_node) and not (is_rock_mat or is_rock_node)
				var dup: StandardMaterial3D = StandardMaterial3D.new()
				dup.albedo_texture = null
				dup.emission_texture = null
				dup.vertex_color_use_as_albedo = false
				if is_spice_glow:
					dup.albedo_color = owner_col
					dup.metallic = 0.08
					dup.roughness = 0.22
					dup.emission_enabled = true
					dup.emission = owner_col
					dup.emission_energy_multiplier = 0.92
				else:
					dup.albedo_color = rock_albedo
					dup.metallic = 0.08
					dup.roughness = 0.72
					dup.rim_enabled = true
					dup.rim = 0.28
					dup.rim_tint = 0.35
					dup.emission_enabled = true
					dup.emission = rock_emit
					dup.emission_energy_multiplier = 0.16
				mi.set_surface_override_material(s, dup)
	for ch: Node in g_model.get_children():
		_style_spice_geyser_materials(ch, owner_col)


func _make_city_faction_mat(col: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = PartMeshFactory.make_solid_material(col, 0.42, 0.12, col)
	mat.rim_enabled = true
	mat.rim = 0.35
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 0.18
	return mat


func _make_geyser_aura_mat(col: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 0.36)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _faction_color(is_player: bool, style: String) -> Color:
	if is_player:
		return Color(0.24, 0.90, 0.82)
	if style == "military":
		return Color(0.95, 0.35, 0.32)
	if style == "economic":
		return Color(0.32, 0.68, 0.98)
	return Color(0.38, 0.90, 0.48)


func _geyser_color(owner_str: String) -> Color:
	if owner_str == "player":
		return Color(0.24, 0.92, 0.82)
	if owner_str == "rival":
		return Color(0.96, 0.34, 0.28)
	return Color(1.0, 0.62, 0.16)


func _orient_to_normal(node: Node3D, n: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var up: Vector3 = _safe_normalized(n, Vector3.UP)
	var ref: Vector3 = Vector3.RIGHT if absf(up.dot(Vector3.UP)) > 0.92 else Vector3.UP
	var x_ax: Vector3 = _safe_normalized(ref.cross(up), Vector3.RIGHT)
	var z_ax: Vector3 = _safe_normalized(up.cross(x_ax), Vector3.BACK)
	node.basis = Basis(x_ax, up, z_ax)


func _orient_vehicle(node: Node3D, up_n: Vector3, fwd: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var up: Vector3 = _safe_normalized(up_n, Vector3.UP)
	if not fwd.is_finite() or fwd.length_squared() < 1e-4:
		_orient_to_normal(node, up)
		return
	var f: Vector3 = _safe_normalized(fwd, Vector3.FORWARD)
	if absf(f.dot(up)) > 0.98:
		_orient_to_normal(node, up)
		return
	var right: Vector3 = _safe_normalized(up.cross(f), Vector3.RIGHT)
	var z_ax: Vector3 = _safe_normalized(right.cross(up), Vector3.BACK)
	node.basis = Basis(right, up, z_ax)


func _orient_forward_neg_z(node: Node3D, up_n: Vector3, fwd: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var up: Vector3 = _safe_normalized(up_n, Vector3.UP)
	if not fwd.is_finite() or fwd.length_squared() < 1e-4:
		_orient_to_normal(node, up)
		return
	var f: Vector3 = _safe_normalized(fwd, Vector3.FORWARD)
	if absf(f.dot(up)) > 0.98:
		_orient_to_normal(node, up)
		return
	var z_ax: Vector3 = -f
	var right: Vector3 = _safe_normalized(up.cross(z_ax), Vector3.RIGHT)
	z_ax = _safe_normalized(right.cross(up), Vector3.BACK)
	node.basis = Basis(right, up, z_ax)


func _spawn_ambient_airships() -> void:
	if _globe_root == null or _cities.size() < 2:
		return
	var fleet_root: Node3D = Node3D.new()
	fleet_root.name = "AmbientAirships"
	_globe_root.add_child(fleet_root)

	var routes: Array[Array] = [
		[0, 1],
		[1, 3],
		[3, 4],
		[2, 5],
		[4, 6],
	]
	var glow_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.32, 0.92, 1.0, 0.85), 0.1, 0.0, Color(0.28, 0.90, 1.0))
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.emission_energy_multiplier = 2.4

	for ri: int in range(routes.size()):
		var pair: Array = routes[ri]
		var idx_a: int = int(pair[0]) % _cities.size()
		var idx_b: int = int(pair[1]) % _cities.size()
		var from_n: Vector3 = _cities[idx_a]["normal"] as Vector3
		var to_n: Vector3 = _cities[idx_b]["normal"] as Vector3

		var ship_wrap: Node3D = Node3D.new()
		var model: Node3D = AssetLib.spawn_model("civ_airship", 0.48)
		if model != null:
			ship_wrap.add_child(model)
		else:
			var hull: MeshInstance3D = PartMeshFactory._box(Vector3(0.42, 0.24, 0.92), PartMeshFactory.make_solid_material(Color(0.92, 0.95, 0.98), 0.25, 0.25))
			ship_wrap.add_child(hull)

		# Subtle cyan thruster glow positioned behind the -Z nose
		var thruster: MeshInstance3D = PartMeshFactory._sphere(0.11, glow_mat)
		thruster.position = Vector3(0.0, 0.02, 0.56)
		ship_wrap.add_child(thruster)

		fleet_root.add_child(ship_wrap)
		_ambient_airships.append({
			"node": ship_wrap,
			"from_idx": idx_a,
			"to_idx": idx_b,
			"from_n": from_n,
			"to_n": to_n,
			"t": fmod(float(ri) * 0.23, 0.92),
			"speed": 0.068 + 0.014 * float(ri % 3),
			"base_alt": 2.15 + 0.24 * float(ri % 3),
			"arc_boost": 0.85 + 0.22 * float((ri + 1) % 3),
			"bob_phase": float(ri) * 1.35,
			"bob_amp": 0.14,
		})

	# Single-draw-call 3D dotted spherical trade/flight route arcs
	const BEADS_PER_ROUTE: int = 14
	var arc_mm: MultiMesh = MultiMesh.new()
	arc_mm.transform_format = MultiMesh.TRANSFORM_3D
	arc_mm.instance_count = routes.size() * BEADS_PER_ROUTE
	var bead_mesh: SphereMesh = SphereMesh.new()
	bead_mesh.radius = 0.068
	bead_mesh.height = 0.136
	bead_mesh.radial_segments = 10
	bead_mesh.rings = 6
	var bead_mat: StandardMaterial3D = StandardMaterial3D.new()
	bead_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bead_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bead_mat.albedo_color = Color(0.42, 0.92, 1.0, 0.48)
	bead_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	bead_mesh.material = bead_mat
	arc_mm.mesh = bead_mesh

	for ri_arc: int in range(routes.size()):
		var pair_arc: Array = routes[ri_arc]
		var ia: int = int(pair_arc[0]) % _cities.size()
		var ib: int = int(pair_arc[1]) % _cities.size()
		var fn_arc: Vector3 = _cities[ia]["normal"] as Vector3
		var tn_arc: Vector3 = _cities[ib]["normal"] as Vector3
		var b_alt: float = 2.15 + 0.24 * float(ri_arc % 3)
		var a_boost: float = 0.85 + 0.22 * float((ri_arc + 1) % 3)
		for bi: int in range(BEADS_PER_ROUTE):
			var t_arc: float = float(bi + 1) / 15.0
			var cur_n_arc: Vector3 = _safe_normalized(fn_arc.slerp(tn_arc, t_arc), fn_arc)
			var alt_arc: float = CivGlobeNav.GLOBE_RADIUS + b_alt + sin(t_arc * PI) * a_boost
			var s_arc: float = 0.55 + 0.55 * sin(t_arc * PI)
			arc_mm.set_instance_transform(
				ri_arc * BEADS_PER_ROUTE + bi,
				Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s_arc), cur_n_arc * alt_arc)
			)

	var arc_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	arc_mmi.name = "CivRouteArcs"
	arc_mmi.multimesh = arc_mm
	arc_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_globe_root.add_child(arc_mmi)


func _update_ambient_airships(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _cities.is_empty():
		return
	var city_count: int = _cities.size()
	for ship: Dictionary in _ambient_airships:
		var node: Node3D = ship.get("node") as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var speed: float = maxf(0.0, _sanitize_finite(ship.get("speed", 0.07), 0.07))
		var t: float = _sanitize_finite(ship.get("t", 0.0), 0.0) + delta * speed
		if t >= 1.0 or t < 0.0:
			# Arrive and smoothly depart to a new destination city (ping-pong or cycle)
			t = fposmod(t, 1.0)
			var old_to: int = clampi(int(ship.get("to_idx", 0)), 0, city_count - 1)
			var old_from: int = clampi(int(ship.get("from_idx", 0)), 0, city_count - 1)
			var next_idx: int = (old_to + 2) % city_count
			if next_idx == old_to:
				next_idx = old_from
			ship["from_idx"] = old_to
			ship["to_idx"] = next_idx
			ship["from_n"] = _cities[old_to]["normal"] as Vector3
			ship["to_n"] = _cities[next_idx]["normal"] as Vector3
		ship["t"] = t

		var from_n: Vector3 = _safe_normalized(ship.get("from_n", Vector3.FORWARD) as Vector3, Vector3.FORWARD)
		var to_n: Vector3 = _safe_normalized(ship.get("to_n", Vector3.BACK) as Vector3, Vector3.BACK)
		var cur_n: Vector3 = _safe_normalized(from_n.slerp(to_n, t), from_n)
		var fwd_raw: Vector3 = Vector3.ZERO
		if t < 0.97:
			var next_n: Vector3 = _safe_normalized(from_n.slerp(to_n, minf(1.0, t + 0.03)), cur_n)
			fwd_raw = next_n - cur_n
		else:
			var prev_n: Vector3 = _safe_normalized(from_n.slerp(to_n, maxf(0.0, t - 0.03)), cur_n)
			fwd_raw = cur_n - prev_n
		var fwd: Vector3 = _safe_normalized(fwd_raw - cur_n * fwd_raw.dot(cur_n), Vector3.ZERO)

		var base_alt: float = _sanitize_finite(ship.get("base_alt", 2.15), 2.15)
		var arc_boost: float = _sanitize_finite(ship.get("arc_boost", 0.85), 0.85)
		var bob_phase: float = _sanitize_finite(ship.get("bob_phase", 0.0), 0.0)
		var bob_amp: float = _sanitize_finite(ship.get("bob_amp", 0.14), 0.14)
		var alt: float = CivGlobeNav.GLOBE_RADIUS + base_alt + sin(t * PI) * arc_boost + sin(_ambient_time * 1.9 + bob_phase) * bob_amp
		node.position = cur_n * alt
		_orient_forward_neg_z(node, cur_n, fwd)


func _update_geyser_steam(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	for gi: int in range(_geysers.size()):
		var g: Dictionary = _geysers[gi]
		var pm: MeshInstance3D = g.get("plume_mesh") as MeshInstance3D
		if pm != null and is_instance_valid(pm):
			var p_pulse: float = 0.92 + 0.14 * sin(_ambient_time * 3.1 + float(gi) * 1.2)
			pm.scale = Vector3(p_pulse, 0.90 + 0.22 * sin(_ambient_time * 2.4 + float(gi)), p_pulse)
		var ar: MeshInstance3D = g.get("aura_ring") as MeshInstance3D
		if ar != null and is_instance_valid(ar):
			var a_pulse: float = 0.96 + 0.08 * sin(_ambient_time * 2.6 + float(gi) * 1.1)
			ar.scale = Vector3(a_pulse, 1.0, a_pulse)
		var motes_v: Variant = g.get("steam_motes")
		if not (motes_v is Array):
			continue
		var motes: Array = motes_v as Array
		for mv: Variant in motes:
			if not (mv is Dictionary):
				continue
			var md: Dictionary = mv as Dictionary
			var mesh: MeshInstance3D = md.get("mesh") as MeshInstance3D
			if mesh == null or not is_instance_valid(mesh):
				continue
			var phase_raw: float = _sanitize_finite(md.get("phase", 0.0), 0.0)
			var speed: float = maxf(0.0, _sanitize_finite(md.get("speed", 0.4), 0.4))
			var phase: float = fposmod(phase_raw + delta * speed, 1.0)
			md["phase"] = phase
			var ang: float = _sanitize_finite(md.get("drift_ang", 0.0), 0.0) + phase * 1.8
			var rad: float = _sanitize_finite(md.get("drift_rad", 0.18), 0.18) * (0.2 + phase * 0.95)
			var y_pos: float = 0.72 + phase * _sanitize_finite(md.get("max_h", 1.65), 1.65)
			mesh.position = Vector3(cos(ang) * rad, y_pos, sin(ang) * rad)
			var env_s: float = sin(phase * PI)
			var sc: float = maxf(0.05, _sanitize_finite(md.get("base_s", 0.85), 0.85) * env_s * (0.72 + 0.65 * phase))
			mesh.scale = Vector3.ONE * sc


func _spawn_world_floating_text(world_pos: Vector3, text: String, col: Color = Color(1.0, 0.94, 0.45), font_size: int = 18, fallback_center: bool = false) -> void:
	if _hud_canvas == null or not is_instance_valid(_hud_canvas) or _cam == null or not is_instance_valid(_cam) or not is_inside_tree():
		return
	if not world_pos.is_finite():
		return
	var on_far_side: bool = false
	var cam_pos: Vector3 = _cam.global_position
	if world_pos.length_squared() > 0.01 and cam_pos.is_finite() and cam_pos.length_squared() > 0.01:
		on_far_side = _safe_normalized(world_pos).dot(_safe_normalized(cam_pos)) < -0.15
	if _cam.is_position_behind(world_pos) or on_far_side:
		if not fallback_center:
			return
		var vp: Viewport = get_viewport()
		if vp == null:
			return
		var vp_sz: Vector2 = vp.get_visible_rect().size
		SporeHUD.spawn_floating_text(_hud_canvas, Vector2(vp_sz.x * 0.5, vp_sz.y * 0.28), text, col, font_size)
		return
	var screen_pos: Vector2 = SporeHUD.project_to_screen(_cam, world_pos)
	SporeHUD.spawn_floating_text(_hud_canvas, screen_pos, text, col, font_size)


func _recompute_all_city_stats() -> void:
	var trait_b: Dictionary = GameState.get_consequence_passive_bonuses()
	var ur_b: Dictionary = GameState.get_ur_mutation_bonuses()
	var ur_dna_mult: float = _sanitize_finite(ur_b.get("dna_mult", 1.0), 1.0)
	var ur_inc_mult: float = clampf(1.0 + (ur_dna_mult - 1.0) * 0.5, 1.0, 1.35)
	_last_ur_income_mult = ur_inc_mult
	var trait_mult: float = maxf(0.0, _sanitize_finite(trait_b.get("income_mult", 1.0), 1.0)) * ur_inc_mult
	var g_owned: int = _count_player_geysers()
	var total_inc: float = 0.0

	for c: Dictionary in _cities:
		var slots_v: Variant = c.get("slots", [])
		var slots: Array = slots_v as Array if slots_v is Array else []
		var is_p: bool = (str(c.get("owner", "")) == "player")
		var st: Dictionary = CivCityPlanner.compute_city_stats(
			slots,
			g_owned if is_p else 0,
			trait_mult if is_p else 1.0,
			Callable(self, "compute_city_income")
		)
		var max_hp: float = maxf(1.0, _sanitize_finite(st.get("max_hp", 140.0), 140.0))
		var cur_hp: float = clampf(_sanitize_finite(c.get("hp", max_hp), max_hp), 0.0, max_hp)
		var city_inc: float = maxf(0.0, _sanitize_finite(st.get("income_per_sec", 0.0), 0.0))
		c["houses"] = maxi(0, int(st.get("houses", 0)))
		c["factories"] = maxi(0, int(st.get("factories", 0)))
		c["entertainment"] = maxi(0, int(st.get("entertainment", 0)))
		c["turrets"] = maxi(0, int(st.get("turrets", 0)))
		c["happiness"] = clampf(_sanitize_finite(st.get("happiness", 0.5), 0.5), 0.0, 1.0)
		c["income_per_sec"] = city_inc
		c["max_hp"] = max_hp
		c["hp"] = cur_hp
		c["he_pairs"] = maxi(0, int(st.get("he_pairs", 0)))
		c["fh_pairs"] = maxi(0, int(st.get("fh_pairs", 0)))
		c["synergy_text"] = str(st.get("synergy_text", ""))
		if is_p:
			total_inc += city_inc
		else:
			var d_st: String = str(c.get("diplomacy_status", "neutral"))
			if d_st == "trade":
				total_inc += 12.0 * trait_mult
			elif d_st == "allied":
				total_inc += 18.0 * trait_mult

	_last_income_per_sec = total_inc if (is_finite(total_inc) and total_inc >= 0.0) else 0.0


func _count_player_cities() -> int:
	var owned: int = 0
	for c: Dictionary in _cities:
		if str(c["owner"]) == "player":
			owned += 1
	return owned


func _count_player_geysers() -> int:
	var owned: int = 0
	for g: Dictionary in _geysers:
		if str(g["owner"]) == "player":
			owned += 1
	return owned


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_ambient_time += delta
	if not is_finite(_ambient_time) or absf(_ambient_time) > 1e6:
		_ambient_time = 0.0
	_vfx.update(delta)
	_update_ambient_airships(delta)
	_update_geyser_steam(delta)
	if _clouds_mesh != null and is_instance_valid(_clouds_mesh):
		_clouds_mesh.rotate_y(delta * 0.018)
	if _selection_ring != null and is_instance_valid(_selection_ring):
		var pulse_s: float = _selection_ring_base_scale * (1.0 + sin(_ambient_time * 3.0) * 0.045)
		_selection_ring.scale = Vector3(pulse_s, 1.0, pulse_s)

	if _transitioning_to_space:
		_process_space_transition(delta)
		return

	# Rotate globe with virtual joystick / move vector
	var mv: Vector2 = TouchInput.move_vector
	if mv.is_finite() and mv.length() > 0.05 and not _is_modal_open():
		_orbit_yaw -= mv.x * delta * 1.8
		_orbit_pitch = clampf(_orbit_pitch + mv.y * delta * 1.4, -1.25, 1.25)
		_update_camera()

	# Superweapon cooldown timers
	_cd_orbital = maxf(0.0, _sanitize_finite(_cd_orbital, 0.0) - delta)
	_cd_buyout = maxf(0.0, _sanitize_finite(_cd_buyout, 0.0) - delta)
	_cd_wave = maxf(0.0, _sanitize_finite(_cd_wave, 0.0) - delta)

	# Economy tick (1s)
	_income_accum += delta
	if _income_accum >= 1.0:
		_income_accum = 0.0
		_recompute_all_city_stats()
		var income_add: int = maxi(0, int(round(_last_income_per_sec))) if is_finite(_last_income_per_sec) else 0
		if income_add > 0:
			GameState.add_sporebucks(income_add)
		# Gentle repair of player cities
		for c: Dictionary in _cities:
			if str(c.get("owner", "")) == "player":
				var max_hp: float = maxf(1.0, _sanitize_finite(c.get("max_hp", 140.0), 140.0))
				var cur_hp: float = clampf(_sanitize_finite(c.get("hp", max_hp), max_hp), 0.0, max_hp)
				var turrets: int = maxi(0, int(c.get("turrets", 0)))
				c["hp"] = minf(max_hp, cur_hp + 1.5 + float(turrets) * 0.5)

	# Ambient economy floating popups (gentle cadence every 4.5s)
	_popup_accum += delta
	if _popup_accum >= 4.5 and not _is_modal_open():
		_popup_accum = 0.0
		if not _cities.is_empty() and str(_cities[0].get("owner", "")) == "player":
			var cap_n: Vector3 = _cities[0]["normal"] as Vector3
			var cap_pos: Vector3 = cap_n * (CivGlobeNav.surface_radius_at(cap_n) + 1.45)
			_spawn_world_floating_text(cap_pos, "+Sporebucks", Color(1.0, 0.92, 0.36), 15)
		for g_pop: Dictionary in _geysers:
			if str(g_pop.get("owner", "")) == "player":
				var gp_n: Vector3 = g_pop["normal"] as Vector3
				var gp_pos: Vector3 = gp_n * (CivGlobeNav.surface_radius_at(gp_n) + 1.65)
				_spawn_world_floating_text(gp_pos, "+Gewürz", Color(1.0, 0.78, 0.22), 15)
				break

	# Diplomacy & Rival AI tick (every 3s)
	_diplo_accum += delta
	if _diplo_accum >= 3.0:
		_diplo_accum = 0.0
		_tick_diplomacy_and_rivals(3.0)

	# Move all active vehicles along their true Land/Sea/Air waypoint paths
	var keep_v: Array[Dictionary] = []
	for v: Dictionary in _vehicles:
		var vn: Node3D = v.get("node") as Node3D
		if vn == null or not is_instance_valid(vn):
			continue
		var path_v: Variant = v.get("path", null)
		var path: Array[Vector3] = []
		if path_v is Array:
			for wp_v: Variant in (path_v as Array):
				if wp_v is Vector3:
					var wp: Vector3 = wp_v as Vector3
					if wp.is_finite():
						path.append(wp)
		if path.is_empty():
			vn.queue_free()
			continue
		var domain: String = str(v.get("domain", "land"))
		var speed: float = maxf(0.0, _sanitize_finite(DOMAIN_SPEEDS.get(domain, 0.25), 0.25))
		var t: float = clampf(_sanitize_finite(v.get("t", 0.0), 0.0) + delta * speed, 0.0, 1.0)
		v["t"] = t
		var st: Dictionary = CivGlobeNav.sample_path_state(path, t, domain)
		var pos: Vector3 = st["pos"] as Vector3
		var up_n: Vector3 = st["normal"] as Vector3
		var fwd: Vector3 = st["forward"] as Vector3
		if pos.is_finite():
			vn.position = pos
		_orient_vehicle(vn, up_n, fwd)

		# Mid-approach animated combat/trade/conversion beam VFX
		if not bool(v.get("beam_fired", false)) and t >= 0.78 and is_instance_valid(_globe_root):
			v["beam_fired"] = true
			var target_pos: Vector3 = _get_vehicle_target_pos(v)
			_vfx.spawn_beam(_globe_root, pos, target_pos, str(v.get("kind", "military")), 0.75)
			# If this is a rival raid approaching a player city with turrets, turrets fire back!
			if str(v.get("faction", "")) == "rival" and str(v.get("target_type", "")) == "city":
				var tci: int = int(v.get("target_idx", -1))
				if tci >= 0 and tci < _cities.size() and maxi(0, int(_cities[tci].get("turrets", 0))) > 0:
					_vfx.spawn_beam(_globe_root, target_pos, pos, "turret", 0.65)
					AudioSynth.play_laser()

		if t >= 1.0:
			_resolve_vehicle_arrival(v)
			if is_instance_valid(vn):
				vn.queue_free()
		else:
			keep_v.append(v)
	_vehicles = keep_v

	# Check planet unification celebration
	if not _unification_announced and not _cities.is_empty() and _count_player_cities() >= _cities.size():
		_unification_announced = true
		if GameState.unlock_milestone("civ_complete"):
			AudioSynth.play_milestone()
		AudioSynth.play_evolve()
		_set_status("PLANET VEREINT! Alle %d Städte gehören dir – starte dein Raumschiff in Phase 5!" % _cities.size())

	_update_hud()


func _tick_diplomacy_and_rivals(dt: float) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return
	for i: int in range(1, _cities.size()):
		var c: Dictionary = _cities[i]
		if str(c.get("owner", "")) == "player":
			continue
		var st: String = str(c.get("diplomacy_status", "neutral"))
		if st == "trade":
			var new_trade: float = clampf(_sanitize_finite(c.get("trade", 0.0), 0.0) + 3.0, 0.0, 100.0)
			c["trade"] = new_trade
			if new_trade >= 100.0:
				_capture_city(i, "economic")
		elif st == "war":
			var rt: float = _sanitize_finite(c.get("raid_timer", 18.0), 18.0) - dt
			if rt <= 0.0:
				c["raid_timer"] = 18.0
				_launch_rival_raid(i)
			else:
				c["raid_timer"] = rt


func _launch_rival_raid(rival_ci: int) -> void:
	if rival_ci < 0 or rival_ci >= _cities.size() or not is_instance_valid(_globe_root):
		return
	var rival_c: Dictionary = _cities[rival_ci]
	var target_ci: int = -1
	var best_d: float = INF
	for i: int in range(_cities.size()):
		if str(_cities[i].get("owner", "")) == "player":
			var d: float = (rival_c["normal"] as Vector3).distance_to(_cities[i]["normal"] as Vector3)
			if is_finite(d) and d < best_d:
				best_d = d
				target_ci = i
	if target_ci < 0:
		return
	var from_n: Vector3 = rival_c["normal"] as Vector3
	var to_n: Vector3 = _cities[target_ci]["normal"] as Vector3
	var dom: String = "land"
	var path: Array[Vector3] = _nav.compute_domain_path(from_n, to_n, "land")
	if path.size() < 2:
		dom = "sea"
		path = _nav.compute_domain_path(from_n, to_n, "sea")
	if path.size() < 2:
		dom = "air"
		path = _nav.compute_domain_path(from_n, to_n, "air")
	if path.size() < 2:
		return

	var v_node: Node3D = _build_vehicle_mesh(dom, "military", true)
	_globe_root.add_child(v_node)
	_vehicles.append({
		"node": v_node,
		"faction": "rival",
		"kind": "military",
		"domain": dom,
		"path": path,
		"t": 0.0,
		"target_type": "city",
		"target_idx": target_ci,
		"beam_fired": false,
	})
	_set_status("Warnung: %s sendet %s-Angriff auf %s!" % [str(rival_c.get("name", "Unbekannt")), _domain_label(dom), str(_cities[target_ci].get("name", "Unbekannt"))])


func _get_vehicle_target_pos(v: Dictionary) -> Vector3:
	var tt: String = str(v.get("target_type", "city"))
	var idx: int = int(v.get("target_idx", -1))
	if tt == "geyser" and idx >= 0 and idx < _geysers.size():
		var g_node: Node3D = _geysers[idx].get("node") as Node3D
		if g_node != null and is_instance_valid(g_node):
			return g_node.position + (_geysers[idx]["normal"] as Vector3) * 0.65
		return Vector3.ZERO
	if idx >= 0 and idx < _cities.size():
		var c_node: Node3D = _cities[idx].get("node") as Node3D
		if c_node != null and is_instance_valid(c_node):
			return c_node.position + (_cities[idx]["normal"] as Vector3) * 0.75
	return Vector3.ZERO


func _resolve_vehicle_arrival(v: Dictionary) -> void:
	var faction: String = str(v.get("faction", ""))
	var kind: String = str(v.get("kind", "military"))
	var tt: String = str(v.get("target_type", "city"))
	var idx: int = int(v.get("target_idx", -1))

	if faction == "rival":
		if tt == "city" and idx >= 0 and idx < _cities.size():
			var pc: Dictionary = _cities[idx]
			if str(pc.get("owner", "")) != "player":
				return
			var turrets: int = maxi(0, int(pc.get("turrets", 0)))
			var dmg: float = maxf(6.0, 28.0 - float(turrets) * 7.5)
			var pc_max_hp: float = maxf(25.0, _sanitize_finite(pc.get("max_hp", 140.0), 140.0))
			var pc_hp: float = clampf(_sanitize_finite(pc.get("hp", pc_max_hp), pc_max_hp), 0.0, pc_max_hp)
			pc["hp"] = maxf(25.0, pc_hp - dmg)
			if is_instance_valid(_globe_root):
				_vfx.spawn_spark_burst(_globe_root, pc["normal"] as Vector3, Color(1.0, 0.52, 0.16), 8)
			AudioSynth.play_bite()
			_set_status("%s wehrt Angriff ab (-%d HP, %s aktiv)!" % [str(pc.get("name", "Stadt")), int(round(dmg)), _turret_label(turrets)])
		return

	# Player vehicle arrival
	if tt == "geyser":
		_resolve_geyser_battle(idx, kind)
		return

	if idx < 0 or idx >= _cities.size():
		return
	var c: Dictionary = _cities[idx]
	if str(c.get("owner", "")) == "player":
		return

	var trait_b: Dictionary = GameState.get_consequence_passive_bonuses()
	var w_mult: float = maxf(0.0, _sanitize_finite(trait_b.get("weapon_mult", 1.0), 1.0))
	var s_mult: float = maxf(0.0, _sanitize_finite(trait_b.get("social_mult", 1.0), 1.0))
	var war_bonus: float = 1.25 if str(c.get("diplomacy_status", "neutral")) == "war" else 1.0
	var c_n: Vector3 = c["normal"] as Vector3
	var c_top: Vector3 = c_n * (CivGlobeNav.surface_radius_at(c_n) + 1.45)

	if kind == "military":
		var dmg: float = 48.0 * w_mult * war_bonus
		var c_max_hp: float = maxf(1.0, _sanitize_finite(c.get("max_hp", 140.0), 140.0))
		var new_hp: float = maxf(0.0, _sanitize_finite(c.get("hp", c_max_hp), c_max_hp) - dmg)
		c["hp"] = new_hp
		c["relation"] = clampf(_sanitize_finite(c.get("relation", 0.0), 0.0) - 22.0, -100.0, 100.0)
		if float(c["relation"]) <= -40.0:
			c["diplomacy_status"] = "war"
		if is_instance_valid(_globe_root):
			_vfx.spawn_spark_burst(_globe_root, c_n, Color(1.0, 0.30, 0.22), 10)
		AudioSynth.play_bite()
		if new_hp <= 0.0:
			_capture_city(idx, "military")
		else:
			_set_status("Treffer auf %s! Verbleibende HP: %d" % [str(c.get("name", "Stadt")), int(round(new_hp))])
	elif kind == "economic":
		var gain: float = 42.0 * s_mult
		var new_trade: float = clampf(_sanitize_finite(c.get("trade", 0.0), 0.0) + gain, 0.0, 100.0)
		c["trade"] = new_trade
		c["relation"] = clampf(_sanitize_finite(c.get("relation", 0.0), 0.0) + 10.0, -100.0, 100.0)
		GameState.add_sporebucks(350)
		if is_instance_valid(_globe_root):
			_vfx.spawn_spark_burst(_globe_root, c_n, Color(1.0, 0.86, 0.24), 10)
		_spawn_world_floating_text(c_top, "+Sporebucks", Color(1.0, 0.94, 0.42), 20, true)
		AudioSynth.play_dna()
		if new_trade >= 100.0:
			_capture_city(idx, "economic")
		else:
			_set_status("Handelskonvoi in %s (+350 SB, Handel %d%%)" % [str(c.get("name", "Stadt")), int(round(new_trade))])
	elif kind == "religious":
		var conv: float = 46.0 * s_mult
		var new_conv: float = clampf(_sanitize_finite(c.get("convert", 0.0), 0.0) + conv, 0.0, 100.0)
		c["convert"] = new_conv
		if is_instance_valid(_globe_root):
			_vfx.spawn_spark_burst(_globe_root, c_n, Color(0.32, 0.98, 0.66), 10)
		AudioSynth.play_sing(1.2)
		if new_conv >= 100.0:
			_capture_city(idx, "religious")
		else:
			_set_status("Bekehrungswelle in %s (Bekehrung %d%%)" % [str(c.get("name", "Stadt")), int(round(new_conv))])

	if _diplo_overlay != null and is_instance_valid(_diplo_overlay) and _diplo_overlay.visible:
		_refresh_diplomacy_list()


func _resolve_geyser_battle(gi: int, kind: String) -> void:
	if gi < 0 or gi >= _geysers.size():
		return
	var g: Dictionary = _geysers[gi]
	if str(g.get("owner", "")) == "player":
		return
	var dmg: float = 45.0 if kind == "military" else 35.0
	var g_max_hp: float = maxf(1.0, _sanitize_finite(g.get("max_hp", 55.0), 55.0))
	var new_hp: float = maxf(0.0, _sanitize_finite(g.get("hp", g_max_hp), g_max_hp) - dmg)
	g["hp"] = new_hp
	AudioSynth.play_laser()
	if new_hp <= 0.0:
		g["owner"] = "player"
		g["max_hp"] = g_max_hp
		g["hp"] = g_max_hp
		var pc: Color = _geyser_color("player")
		var gm: Node3D = g.get("geyser_model") as Node3D
		if gm != null and is_instance_valid(gm):
			_style_spice_geyser_materials(gm, pc)
		var oring: MeshInstance3D = g.get("owner_ring") as MeshInstance3D
		if oring != null and is_instance_valid(oring):
			oring.material_override = _make_city_faction_mat(pc)
		var aring: MeshInstance3D = g.get("aura_ring") as MeshInstance3D
		if aring != null and is_instance_valid(aring):
			aring.material_override = _make_geyser_aura_mat(pc)
		var pm: MeshInstance3D = g.get("plume_mesh") as MeshInstance3D
		if pm != null and is_instance_valid(pm):
			var pc_plume: Color = pc.lerp(Color(1.0, 0.74, 0.24), 0.45)
			var pm_mat: StandardMaterial3D = PartMeshFactory.make_solid_material(pc_plume, 0.22, 0.0, pc_plume)
			pm_mat.emission_energy_multiplier = 0.92
			pm.material_override = pm_mat
		var sm: StandardMaterial3D = g.get("steam_mat") as StandardMaterial3D
		if sm != null:
			var sc_new: Color = pc.lerp(Color(1.0, 0.80, 0.26), 0.58)
			sm.albedo_color = Color(sc_new.r, sc_new.g, sc_new.b, 0.76)
			sm.emission = sc_new
			sm.emission_energy_multiplier = 1.02
		var gn: Vector3 = g["normal"] as Vector3
		if is_instance_valid(_globe_root):
			_vfx.spawn_capture_burst(_globe_root, gn, pc)
		_spawn_world_floating_text(gn * (CivGlobeNav.surface_radius_at(gn) + 1.65), "+Gewürz", Color(1.0, 0.82, 0.24), 21, true)
		_recompute_all_city_stats()
		AudioSynth.play_dna()
		_set_status("%s erobert! +35 SB/s pro Stadt-Basis!" % str(g.get("name", "Gewürz-Geysir")))
	else:
		_set_status("Gefecht um %s! Verteidigung: %d HP" % [str(g.get("name", "Gewürz-Geysir")), int(round(new_hp))])


func _capture_city(ci: int, path_used: String) -> void:
	if ci < 0 or ci >= _cities.size():
		return
	var c: Dictionary = _cities[ci]
	if str(c.get("owner", "")) == "player":
		return
	c["owner"] = "player"
	c["diplomacy_status"] = "captured"
	c["relation"] = 100.0
	var max_hp: float = maxf(1.0, _sanitize_finite(c.get("max_hp", 140.0), 140.0))
	c["max_hp"] = max_hp
	c["hp"] = max_hp
	var captured_mat: StandardMaterial3D = _make_city_faction_mat(Color(0.24, 0.90, 0.82))
	var bm: MeshInstance3D = c.get("base_mesh") as MeshInstance3D
	if bm != null and is_instance_valid(bm):
		bm.material_override = captured_mat
	var ir: MeshInstance3D = c.get("inner_ring_mesh") as MeshInstance3D
	if ir != null and is_instance_valid(ir):
		ir.material_override = captured_mat
	var hall_holder: Node3D = c.get("hall_holder") as Node3D
	if hall_holder != null and is_instance_valid(hall_holder):
		_populate_city_hall(hall_holder, true)
	var cn: Vector3 = c["normal"] as Vector3
	if is_instance_valid(_globe_root):
		_vfx.spawn_capture_burst(_globe_root, cn, Color(0.24, 0.90, 0.82))
	_spawn_world_floating_text(cn * (CivGlobeNav.surface_radius_at(cn) + 1.7), "Stadt eingenommen!", Color(0.32, 1.0, 0.88), 22, true)
	if path_used == "military":
		_military_score += 1
	elif path_used == "economic":
		_economic_score += 1
	else:
		_religious_score += 1
	_recompute_all_city_stats()
	var ch_done_cap: bool = GameState.record_challenge_progress("civ_trade_empire", 1)
	if ch_done_cap:
		AudioSynth.play_milestone()
		_spawn_world_floating_text(cn * (CivGlobeNav.surface_radius_at(cn) + 2.3), "Challenge!", UITheme.ACCENT_AMBER, 20, true)
	AudioSynth.play_evolve()
	var owned: int = _count_player_cities()
	var unlock_note: String = " · SUPERWAFFEN FREIGESCHALTET!" if owned == SUPERWEAPON_UNLOCK_CITIES else ""
	_set_status("Stadt %s übernommen (%s)!%s" % [str(c.get("name", "Stadt")), CivDiplomacy.style_label(path_used), unlock_note])
	if _diplo_overlay != null and is_instance_valid(_diplo_overlay) and _diplo_overlay.visible:
		_refresh_diplomacy_list()


func _launch_vehicle(kind: String) -> void:
	if not is_instance_valid(_globe_root) or _cities.is_empty():
		return
	var cost: int = maxi(0, int(DOMAIN_COSTS.get(_selected_domain, 450)))
	if GameState.sporebucks < cost:
		_set_status("%d Sporebucks für %s-Einheit benötigt!" % [cost, _domain_label(_selected_domain)])
		return

	# Determine target (either selected non-player geyser, or selected rival city, or next rival city)
	var target_type: String = "city"
	var target_idx: int = _selected_city_idx
	var target_n: Vector3 = Vector3.UP
	var target_name: String = ""

	if _selected_geyser_idx >= 0 and _selected_geyser_idx < _geysers.size() and str(_geysers[_selected_geyser_idx].get("owner", "")) != "player":
		target_type = "geyser"
		target_idx = _selected_geyser_idx
		target_n = _geysers[target_idx]["normal"] as Vector3
		target_name = str(_geysers[target_idx].get("name", "Gewürz-Geysir"))
	else:
		if target_idx < 0 or target_idx >= _cities.size() or str(_cities[target_idx].get("owner", "")) == "player":
			target_idx = _find_next_rival_city()
		if target_idx < 0:
			_set_status("Alle Städte gehören bereits dir! Starte das Raumschiff!")
			return
		target_n = _cities[target_idx]["normal"] as Vector3
		target_name = str(_cities[target_idx].get("name", "Stadt"))

	# Find best player origin city that can reach target in selected domain
	var best_path: Array[Vector3] = []
	var origin_name: String = ""
	for c: Dictionary in _cities:
		if str(c.get("owner", "")) != "player":
			continue
		var p: Array[Vector3] = _nav.compute_domain_path(c["normal"] as Vector3, target_n, _selected_domain)
		if p.size() >= 2:
			if best_path.is_empty() or p.size() < best_path.size():
				best_path = p
				origin_name = str(c.get("name", "Stadt"))

	if best_path.size() < 2:
		if _selected_domain == "land":
			_set_status("Kein Landweg nach %s (Ozean dazwischen)! Wähle See oder Luft." % target_name)
		else:
			_set_status("Keine %s-Route nach %s gefunden! Versuche Luft." % [_domain_label(_selected_domain), target_name])
		return

	GameState.add_sporebucks(-cost)
	var v_node: Node3D = _build_vehicle_mesh(_selected_domain, kind, false)
	_globe_root.add_child(v_node)
	var start_st: Dictionary = CivGlobeNav.sample_path_state(best_path, 0.0, _selected_domain)
	v_node.position = start_st["pos"] as Vector3
	_orient_vehicle(v_node, start_st["normal"] as Vector3, start_st["forward"] as Vector3)

	var trail_col: Color = UITheme.ACCENT_GREEN if _selected_domain == "land" else (UITheme.ACCENT_BLUE if _selected_domain == "sea" else UITheme.ACCENT_AMBER)
	_vfx.spawn_path_trail(_globe_root, best_path, _selected_domain, trail_col)
	if kind == "economic":
		_spawn_world_floating_text(target_n * (CivGlobeNav.surface_radius_at(target_n) + 1.5), "Handelsroute!", Color(1.0, 0.88, 0.32), 19, true)

	_vehicles.append({
		"node": v_node,
		"faction": "player",
		"kind": kind,
		"domain": _selected_domain,
		"path": best_path,
		"t": 0.0,
		"target_type": target_type,
		"target_idx": target_idx,
		"beam_fired": false,
	})
	AudioSynth.play_build()
	_set_status("%s-%s von %s unterwegs nach %s!" % [_domain_label(_selected_domain), CivDiplomacy.style_label(kind), origin_name, target_name])


func _build_vehicle_mesh(domain: String, kind: String, is_rival: bool) -> Node3D:
	var root: Node3D = Node3D.new()
	var body: Node3D
	if is_rival:
		body = PartMeshFactory._box(Vector3(0.58, 0.36, 0.85), PartMeshFactory.make_solid_material(Color(0.95, 0.28, 0.24), 0.35, 0.3))
		root.add_child(body)
	else:
		body = PartMeshFactory.build_creature_actor(GameState.vehicle_dna)
		body.scale = Vector3.ONE * 0.45
		root.add_child(body)

	var badge_col: Color = UITheme.ACCENT_RED if kind == "military" else (UITheme.ACCENT_AMBER if kind == "economic" else UITheme.ACCENT_GREEN)
	var badge: MeshInstance3D = PartMeshFactory._sphere(0.18, PartMeshFactory.make_solid_material(badge_col, 0.15, 0.1, badge_col))
	badge.position = Vector3(0.0, 0.56, 0.0)
	root.add_child(badge)

	if domain == "sea":
		var hull: MeshInstance3D = PartMeshFactory._box(Vector3(0.70, 0.18, 1.25), PartMeshFactory.make_solid_material(Color(0.18, 0.65, 0.92), 0.25, 0.2, Color(0.10, 0.45, 0.82)))
		hull.position = Vector3(0.0, -0.05, 0.0)
		root.add_child(hull)
	elif domain == "air":
		var wings: MeshInstance3D = PartMeshFactory._box(Vector3(1.55, 0.08, 0.42), PartMeshFactory.make_solid_material(Color(0.88, 0.92, 0.98), 0.22, 0.4, Color(0.35, 0.65, 0.95)))
		wings.position = Vector3(0.0, 0.22, 0.0)
		root.add_child(wings)
	return root


func _find_next_rival_city() -> int:
	for i: int in range(_cities.size()):
		if str(_cities[i]["owner"]) != "player":
			return i
	return -1


# ------------------------------------------------------------------------------
# 3 PATH SUPERWEAPONS (unlocked at >= 3 player cities)
# ------------------------------------------------------------------------------
func _trigger_superweapon(path: String) -> void:
	if _cities.is_empty() or not is_instance_valid(_globe_root):
		return
	var owned: int = _count_player_cities()
	if owned < SUPERWEAPON_UNLOCK_CITIES:
		_set_status("Superwaffen erst ab %d Städten freigeschaltet (%d/%d)!" % [SUPERWEAPON_UNLOCK_CITIES, owned, SUPERWEAPON_UNLOCK_CITIES])
		return

	if path == "military":
		if _cd_orbital > 0.0:
			_set_status("Orbital-Schlag lädt nach (%ds)..." % maxi(1, int(ceil(_cd_orbital))))
			return
		var target_ci: int = _selected_city_idx
		if target_ci < 0 or target_ci >= _cities.size() or str(_cities[target_ci].get("owner", "")) == "player":
			target_ci = _find_next_rival_city()
		if target_ci < 0:
			_set_status("Kein feindliches Ziel mehr vorhanden!")
			return
		_cd_orbital = 35.0
		var c: Dictionary = _cities[target_ci]
		_vfx.spawn_orbital_strike(_globe_root, c["normal"] as Vector3)
		AudioSynth.play_superpower()
		var c_max_hp: float = maxf(1.0, _sanitize_finite(c.get("max_hp", 140.0), 140.0))
		var new_hp: float = maxf(0.0, _sanitize_finite(c.get("hp", c_max_hp), c_max_hp) - 105.0)
		c["hp"] = new_hp
		c["relation"] = -100.0
		c["diplomacy_status"] = "war"
		if new_hp <= 0.0:
			_capture_city(target_ci, "military")
		else:
			_set_status("ORBITAL-SCHLAG auf %s! (-105 HP, Rest: %d)" % [str(c.get("name", "Stadt")), int(round(new_hp))])

	elif path == "economic":
		if _cd_buyout > 0.0:
			_set_status("Welt-Übernahme lädt nach (%ds)..." % maxi(1, int(ceil(_cd_buyout))))
			return
		_cd_buyout = 40.0
		var rival_norms: Array[Vector3] = []
		var captured_any: int = 0
		for i: int in range(_cities.size()):
			var c: Dictionary = _cities[i]
			if str(c.get("owner", "")) == "player":
				continue
			rival_norms.append(c["normal"] as Vector3)
			var new_trade: float = clampf(_sanitize_finite(c.get("trade", 0.0), 0.0) + 50.0, 0.0, 100.0)
			c["trade"] = new_trade
			if new_trade >= 100.0:
				_capture_city(i, "economic")
				captured_any += 1
		var cap_n_bo: Vector3 = _cities[0]["normal"] as Vector3
		_vfx.spawn_global_buyout(_globe_root, cap_n_bo, rival_norms)
		GameState.add_sporebucks(650)
		_spawn_world_floating_text(cap_n_bo * (CivGlobeNav.surface_radius_at(cap_n_bo) + 1.65), "+Sporebucks", Color(1.0, 0.92, 0.34), 21, true)
		AudioSynth.play_superpower()
		_set_status("WELT-ÜBERNAHME! +50%% Handel weltweit, +650 SB (%d übernommen)!" % captured_any)

	elif path == "religious":
		if _cd_wave > 0.0:
			_set_status("Fanatische Welle lädt nach (%ds)..." % maxi(1, int(ceil(_cd_wave))))
			return
		_cd_wave = 45.0
		_vfx.spawn_fanatical_wave(_globe_root, _cities[0]["normal"] as Vector3)
		AudioSynth.play_superpower()
		var captured_any: int = 0
		for i: int in range(_cities.size()):
			var c: Dictionary = _cities[i]
			if str(c.get("owner", "")) == "player":
				continue
			var new_conv: float = clampf(_sanitize_finite(c.get("convert", 0.0), 0.0) + 55.0, 0.0, 100.0)
			c["convert"] = new_conv
			if new_conv >= 100.0:
				_capture_city(i, "religious")
				captured_any += 1
		var cap_lbl: String = "1 Stadt bekehrt" if captured_any == 1 else "%d Städte bekehrt" % captured_any
		_set_status("FANATISCHE WELLE! +55%% Bekehrung weltweit (%s)!" % cap_lbl)


# ------------------------------------------------------------------------------
# INPUT & SELECTION
# ------------------------------------------------------------------------------
func _is_modal_open() -> bool:
	if _planner_overlay != null and is_instance_valid(_planner_overlay) and _planner_overlay.visible:
		return true
	if _diplo_overlay != null and is_instance_valid(_diplo_overlay) and _diplo_overlay.visible:
		return true
	return false


func _on_world_tap(screen_pos: Vector2) -> void:
	if _cam == null or not is_instance_valid(_cam) or not screen_pos.is_finite() or _is_modal_open() or _transitioning_to_space:
		return
	var origin: Vector3 = _cam.project_ray_origin(screen_pos)
	var dir: Vector3 = _cam.project_ray_normal(screen_pos)

	var best_city: int = -1
	var best_city_d: float = 2.6
	for i: int in range(_cities.size()):
		var c_node: Node3D = _cities[i].get("node") as Node3D
		if c_node == null or not is_instance_valid(c_node):
			continue
		var p: Vector3 = c_node.global_position
		var v: Vector3 = p - origin
		var proj: float = maxf(0.0, v.dot(dir))
		var d: float = p.distance_to(origin + dir * proj)
		if d < best_city_d:
			best_city_d = d
			best_city = i

	var best_geyser: int = -1
	var best_geyser_d: float = 2.1
	for gi: int in range(_geysers.size()):
		var g_node: Node3D = _geysers[gi].get("node") as Node3D
		if g_node == null or not is_instance_valid(g_node):
			continue
		var gp: Vector3 = g_node.global_position
		var gv: Vector3 = gp - origin
		var gproj: float = maxf(0.0, gv.dot(dir))
		var gd: float = gp.distance_to(origin + dir * gproj)
		if gd < best_geyser_d:
			best_geyser_d = gd
			best_geyser = gi

	if best_city >= 0 and (best_geyser < 0 or best_city_d <= best_geyser_d):
		_selected_city_idx = best_city
		_selected_geyser_idx = -1
		_update_selection_ring()
		AudioSynth.play_click()
		if str(_cities[best_city].get("owner", "")) == "player":
			_open_city_planner(best_city)
		else:
			_set_status("Ziel gewählt: %s (%s). Sende eine Land-, See- oder Luft-Einheit!" % [
				str(_cities[best_city].get("name", "Stadt")),
				CivDiplomacy.status_label(str(_cities[best_city].get("diplomacy_status", "neutral"))),
			])
	elif best_geyser >= 0:
		_selected_geyser_idx = best_geyser
		_update_selection_ring()
		AudioSynth.play_click()
		var g: Dictionary = _geysers[best_geyser]
		_set_status("Gewählt: %s (%s, HP %d). Sende eine Einheit zum Erobern!" % [
			str(g.get("name", "Gewürz-Geysir")),
			_owner_label(str(g.get("owner", "neutral"))),
			int(round(maxf(0.0, _sanitize_finite(g.get("hp", 0.0), 0.0)))),
		])


func _update_selection_ring() -> void:
	if _selection_ring == null or not is_instance_valid(_selection_ring):
		return
	if _selected_geyser_idx >= 0 and _selected_geyser_idx < _geysers.size():
		var gn: Vector3 = _geysers[_selected_geyser_idx]["normal"] as Vector3
		_selection_ring_base_scale = 0.72
		_selection_ring.position = gn * (CivGlobeNav.surface_radius_at(gn) + 0.14)
		_orient_to_normal(_selection_ring, gn)
		_selection_ring.scale = Vector3(0.72, 1.0, 0.72)
		return
	if _selected_city_idx >= 0 and _selected_city_idx < _cities.size():
		var cn: Vector3 = _cities[_selected_city_idx]["normal"] as Vector3
		_selection_ring_base_scale = 1.0
		_selection_ring.position = cn * (CivGlobeNav.surface_radius_at(cn) + 0.18)
		_orient_to_normal(_selection_ring, cn)
		_selection_ring.scale = Vector3.ONE


func _update_camera() -> void:
	if _cam == null or not is_instance_valid(_cam):
		return
	_orbit_yaw = _sanitize_finite(_orbit_yaw, 0.22)
	_orbit_pitch = clampf(_sanitize_finite(_orbit_pitch, 0.24), -1.25, 1.25)
	_orbit_dist = clampf(_sanitize_finite(_orbit_dist, 23.5), 14.5, 34.0)
	var horiz: float = cos(_orbit_pitch) * _orbit_dist
	var pos: Vector3 = Vector3(sin(_orbit_yaw) * horiz, sin(_orbit_pitch) * _orbit_dist, cos(_orbit_yaw) * horiz)
	_cam.look_at_from_position(pos, Vector3.ZERO)


func _on_pinch(d: float) -> void:
	if _is_modal_open() or _transitioning_to_space or not is_finite(d):
		return
	_orbit_dist = clampf(_orbit_dist - d * 3.5, 14.5, 34.0)
	_update_camera()


func _on_orbit(dv: Vector2) -> void:
	if _is_modal_open() or _transitioning_to_space or not dv.is_finite():
		return
	_orbit_yaw -= dv.x * 0.006
	_orbit_pitch = clampf(_orbit_pitch + dv.y * 0.006, -1.25, 1.25)
	_update_camera()


# ------------------------------------------------------------------------------
# UI CONSTRUCTION
# ------------------------------------------------------------------------------
func _style_hud_label(lbl: Label, col: Color = UITheme.TEXT_PRIMARY, font_sz: int = 13) -> void:
	lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.04, 0.10, 0.90))
	lbl.add_theme_constant_override("outline_size", 2)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.02, 0.06, 0.72))
	lbl.add_theme_constant_override("shadow_offset_x", 0)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.add_theme_font_size_override("font_size", font_sz)


func _set_orb_label_text(btn: Button, text: String) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var lbl: Label = btn.get_node_or_null("OrbLabel") as Label
	if lbl != null and is_instance_valid(lbl) and lbl.text != text:
		lbl.text = text


func _build_ui() -> void:
	_hud_canvas = CanvasLayer.new()
	_hud_canvas.layer = 12
	add_child(_hud_canvas)

	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_canvas.add_child(_root_margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	_root_margin.add_child(vbox)

	# Top Bar (clears top-right gear orb via LayoutManager.get_top_right_gear_clearance())
	_top_margin = MarginContainer.new()
	_top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	_top_margin.add_theme_constant_override("margin_bottom", 22)
	vbox.add_child(_top_margin)

	_top_bar_box = BoxContainer.new()
	_top_bar_box.vertical = LayoutManager.is_narrow_phone() or LayoutManager.is_portrait
	_top_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar_box.add_theme_constant_override("separation", 10 if _top_bar_box.vertical else 8)
	_top_margin.add_child(_top_bar_box)

	var stat_row: HBoxContainer = HBoxContainer.new()
	stat_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stat_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_row.add_theme_constant_override("separation", 6)
	_top_bar_box.add_child(stat_row)

	var top_bar: HFlowContainer = HFlowContainer.new()
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_constant_override("h_separation", 8)
	top_bar.add_theme_constant_override("v_separation", 10)
	_top_bar_box.add_child(top_bar)

	_money_chip = SporeHUD.make_compact_stat_chip("gold", "3500", UITheme.ACCENT_AMBER)
	stat_row.add_child(_money_chip["panel"] as Control)

	_income_chip = SporeHUD.make_compact_stat_chip("gear", "+0/s", UITheme.ACCENT_GREEN)
	stat_row.add_child(_income_chip["panel"] as Control)

	_cities_chip = SporeHUD.make_compact_stat_chip("city", "1/7", UITheme.ACCENT_CYAN)
	stat_row.add_child(_cities_chip["panel"] as Control)

	var top_orb_d: float = 46.0 if LayoutManager.is_narrow_phone() else 52.0
	_top_orbs.clear()

	_plan_orb = UITheme.make_action_orb("city", "Stadt", UITheme.ACCENT_CYAN, top_orb_d)
	_plan_orb.pressed.connect(func() -> void:
		if _cities.is_empty():
			return
		var idx: int = _selected_city_idx if (_selected_city_idx >= 0 and _selected_city_idx < _cities.size() and str(_cities[_selected_city_idx].get("owner", "")) == "player") else 0
		_open_city_planner(idx)
	)
	top_bar.add_child(_plan_orb)
	_top_orbs.append(_plan_orb)

	_diplo_orb = UITheme.make_action_orb("diplomacy", "Diplo", UITheme.ACCENT_BLUE, top_orb_d)
	_diplo_orb.pressed.connect(_open_diplomacy_panel)
	top_bar.add_child(_diplo_orb)
	_top_orbs.append(_diplo_orb)

	_veh_ed_orb = UITheme.make_action_orb("vehicle", "Fahrz.", UITheme.ACCENT_BLUE, top_orb_d)
	_veh_ed_orb.pressed.connect(func() -> void: GameState.open_editor("vehicle", GameState.Stage.CIV))
	top_bar.add_child(_veh_ed_orb)
	_top_orbs.append(_veh_ed_orb)

	_bld_ed_orb = UITheme.make_action_orb("build", "Gebäude", UITheme.ACCENT_CYAN, top_orb_d)
	_bld_ed_orb.pressed.connect(func() -> void: GameState.open_editor("building", GameState.Stage.CIV))
	top_bar.add_child(_bld_ed_orb)
	_top_orbs.append(_bld_ed_orb)

	_space_orb = UITheme.make_action_orb("ufo", "Start 1/7", UITheme.ACCENT_GREEN, top_orb_d)
	_space_orb.pressed.connect(_finish_civ_stage)
	top_bar.add_child(_space_orb)
	_top_orbs.append(_space_orb)
	_last_space_label = "Start 1/7"

	_info_pill = PanelContainer.new()
	_info_pill.name = "InfoPill"
	_info_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var info_sb: StyleBoxFlat = StyleBoxFlat.new()
	info_sb.bg_color = Color(0.03, 0.08, 0.16, 0.80)
	info_sb.border_color = Color(0.36, 0.95, 0.88, 0.44)
	info_sb.set_border_width_all(1)
	info_sb.border_blend = true
	info_sb.set_corner_radius_all(12)
	info_sb.corner_detail = 12
	info_sb.anti_aliasing = true
	info_sb.anti_aliasing_size = 1.2
	info_sb.content_margin_left = 10
	info_sb.content_margin_right = 10
	info_sb.content_margin_top = 5
	info_sb.content_margin_bottom = 5
	info_sb.shadow_color = Color(0.01, 0.04, 0.09, 0.44)
	info_sb.shadow_size = 6
	info_sb.shadow_offset = Vector2(0.0, 2.0)
	_info_pill.add_theme_stylebox_override("panel", info_sb)
	vbox.add_child(_info_pill)

	var info_row: HBoxContainer = HBoxContainer.new()
	info_row.name = "InfoPillRow"
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_theme_constant_override("separation", 7)
	_info_pill.add_child(info_row)

	var info_ic_tex: Texture2D = AssetLib.icon("city", 16)
	if info_ic_tex != null:
		var info_ic: TextureRect = TextureRect.new()
		info_ic.name = "InfoPillIcon"
		info_ic.texture = info_ic_tex
		info_ic.custom_minimum_size = Vector2(16.0, 16.0)
		info_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		info_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		info_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_row.add_child(info_ic)

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 2)
	info_row.add_child(info_vb)

	_status_lbl = Label.new()
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_lbl.text = "Tippe auf Stadt oder Geysir."
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_hud_label(_status_lbl, UITheme.TEXT_PRIMARY, 12 if LayoutManager.is_narrow_phone() else 13)
	info_vb.add_child(_status_lbl)

	_city_info_lbl = Label.new()
	_city_info_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_city_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_hud_label(_city_info_lbl, UITheme.ACCENT_AMBER, 12)
	info_vb.add_child(_city_info_lbl)
	_update_info_pill_layout()

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(spacer)

	# Bottom-left Planetary Radar Minimap
	_radar_wrap = MarginContainer.new()
	_radar_wrap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_radar_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_radar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_canvas.add_child(_radar_wrap)
	_radar = SporeHUD.RadarMinimap.new(LayoutManager.get_radar_size(), UITheme.ACCENT_BLUE)
	_radar_wrap.add_child(_radar)

	# Bottom-right Ergonomic Thumb-Arc Dock
	_dock_wrap = MarginContainer.new()
	_dock_wrap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_dock_wrap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_dock_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dock_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_canvas.add_child(_dock_wrap)

	_last_is_narrow = LayoutManager.is_narrow_phone()
	_last_short_land = (not LayoutManager.is_portrait) and LayoutManager.viewport_size.y < 520.0
	_rebuild_thumb_dock()

	# Modal Layer for City Slot Planner, Diplomacy Panel, and Space Transition Banner
	_modal_layer = CanvasLayer.new()
	_modal_layer.layer = 20
	add_child(_modal_layer)
	_build_city_planner_modal()
	_build_diplomacy_modal()
	_build_transition_banner()
	_sync_touch_input_layout()


func _update_info_pill_layout() -> void:
	if not is_instance_valid(_info_pill) or not is_instance_valid(_status_lbl) or not is_instance_valid(_city_info_lbl):
		return
	var vp: Vector2 = LayoutManager.viewport_size
	var safe_left: float = float(LayoutManager.safe_area_insets.get("left", 0.0))
	var safe_right: float = float(LayoutManager.safe_area_insets.get("right", 0.0))
	var is_narrow: bool = LayoutManager.is_narrow_phone()
	var is_short_land: bool = (not LayoutManager.is_portrait) and vp.y < 520.0
	# Root margins (10 left + 10 right) + pill content margins (10 left + 10 right) = 40px
	var avail_inner_w: float = maxf(180.0, vp.x - safe_left - safe_right - 66.0)
	var target_inner_w: float = minf(avail_inner_w, 400.0 if is_narrow else (540.0 if is_short_land else 580.0))
	var status_fsz: int = 12 if (is_narrow or is_short_land) else 13
	var info_fsz: int = 11 if is_narrow else 12
	_status_lbl.custom_minimum_size = Vector2(target_inner_w, 0.0)
	_city_info_lbl.custom_minimum_size = Vector2(target_inner_w, 0.0)
	_status_lbl.add_theme_font_size_override("font_size", status_fsz)
	_city_info_lbl.add_theme_font_size_override("font_size", info_fsz)


func _rect_clearance(a: Rect2, b: Rect2) -> float:
	var dx: float = maxf(a.position.x - b.end.x, b.position.x - a.end.x)
	var dy: float = maxf(a.position.y - b.end.y, b.position.y - a.end.y)
	if dx < 0.0 and dy < 0.0:
		return maxf(dx, dy)
	return Vector2(maxf(0.0, dx), maxf(0.0, dy)).length()


func _circle_rect_clearance(center: Vector2, radius: float, rect: Rect2) -> float:
	var nx: float = clampf(center.x, rect.position.x, rect.end.x)
	var ny: float = clampf(center.y, rect.position.y, rect.end.y)
	var diff: Vector2 = center - Vector2(nx, ny)
	var dist: float = diff.length()
	if dist > 0.0:
		return dist - radius
	var inside: float = minf(
		minf(center.x - rect.position.x, rect.end.x - center.x),
		minf(center.y - rect.position.y, rect.end.y - center.y)
	)
	return -(radius + inside)


func _measure_dock_orb_bounds(items: Array[Dictionary]) -> Dictionary:
	if items.is_empty():
		return {
			"min_x": 0.0,
			"max_x": 0.0,
			"min_y": 0.0,
			"max_y": 0.0,
			"min_gap": 0.0,
		}
	var min_x: float = 1e9
	var max_x: float = -1e9
	var min_y: float = 1e9
	var max_y: float = -1e9
	var min_gap: float = 1e9
	for i: int in range(items.size()):
		var a: Dictionary = items[i]
		var ca: Vector2 = a["center"] as Vector2
		var ra: float = float(a["hit_r"])
		var la: Rect2 = a["lbl_rect"] as Rect2
		min_x = minf(min_x, minf(ca.x - ra, la.position.x))
		max_x = maxf(max_x, maxf(ca.x + ra, la.end.x))
		min_y = minf(min_y, minf(ca.y - ra, la.position.y))
		max_y = maxf(max_y, maxf(ca.y + ra, la.end.y))
		for j: int in range(i + 1, items.size()):
			var b: Dictionary = items[j]
			var cb: Vector2 = b["center"] as Vector2
			var rb: float = float(b["hit_r"])
			var lb: Rect2 = b["lbl_rect"] as Rect2
			var cc: float = ca.distance_to(cb) - ra - rb
			var lc1: float = _circle_rect_clearance(ca, ra, lb)
			var lc2: float = _circle_rect_clearance(cb, rb, la)
			var ll: float = _rect_clearance(la, lb)
			min_gap = minf(min_gap, minf(minf(cc, ll), minf(lc1, lc2)))
	return {
		"min_x": min_x,
		"max_x": max_x,
		"min_y": min_y,
		"max_y": max_y,
		"min_gap": min_gap,
	}


func _rebuild_thumb_dock() -> void:
	if _dock_wrap == null:
		return
	if _thumb_dock != null and is_instance_valid(_thumb_dock):
		_thumb_dock.queue_free()
		_thumb_dock = null
	_dock_orbs.clear()
	_domain_btns.clear()

	var vp: Vector2 = LayoutManager.viewport_size
	var is_narrow: bool = LayoutManager.is_narrow_phone()
	var is_short_land: bool = (not LayoutManager.is_portrait) and vp.y < 520.0
	_last_is_narrow = is_narrow
	_last_short_land = is_short_land

	# Explicit, non-clamped sizing per viewport class (3 ergonomic curved rows of 3 orbs)
	var orb_d: float = 54.0
	var col_step: float = 84.0
	var row_gap: float = 12.0
	var arc_lift: float = 18.0
	var stagger_x: float = 14.0
	if is_narrow:
		orb_d = 46.0
		col_step = 74.0
		row_gap = 10.0
		arc_lift = 16.0
		stagger_x = 6.0
	elif is_short_land:
		orb_d = 46.0
		col_step = 74.0
		row_gap = 10.0
		arc_lift = 12.0
		stagger_x = 12.0

	# Row 0 (bottom, closest to thumb): Domains (Land, See, Luft)
	var b_land: Button = UITheme.make_action_orb("leaf", "Land", UITheme.ACCENT_GREEN, orb_d)
	b_land.pressed.connect(func() -> void: _select_domain("land"))
	_domain_btns["land"] = b_land

	var b_sea: Button = UITheme.make_action_orb("planet", "See", UITheme.ACCENT_BLUE, orb_d)
	b_sea.pressed.connect(func() -> void: _select_domain("sea"))
	_domain_btns["sea"] = b_sea

	var b_air: Button = UITheme.make_action_orb("wing", "Luft", UITheme.ACCENT_AMBER, orb_d)
	b_air.pressed.connect(func() -> void: _select_domain("air"))
	_domain_btns["air"] = b_air

	# Row 1 (middle): Vehicle dispatch (Militär, Handel, Religion)
	var b_mil: Button = UITheme.make_action_orb("combat", "Militär", UITheme.ACCENT_RED, orb_d)
	b_mil.pressed.connect(func() -> void: _launch_vehicle("military"))

	var b_eco: Button = UITheme.make_action_orb("gold", "Handel", UITheme.ACCENT_BLUE, orb_d)
	b_eco.pressed.connect(func() -> void: _launch_vehicle("economic"))

	var b_rel: Button = UITheme.make_action_orb("charm", "Religion", UITheme.ACCENT_GREEN, orb_d)
	b_rel.pressed.connect(func() -> void: _launch_vehicle("religious"))

	# Row 2 (top, outer): Superweapons (unlock at 3 cities; reserve full unlocked label widths)
	_sw_orbital_btn = UITheme.make_action_orb("laser", "Orbital", UITheme.ACCENT_RED, orb_d)
	_sw_orbital_btn.pressed.connect(func() -> void: _trigger_superweapon("military"))

	_sw_buyout_btn = UITheme.make_action_orb("star", "Übernahme", UITheme.ACCENT_AMBER, orb_d)
	_sw_buyout_btn.pressed.connect(func() -> void: _trigger_superweapon("economic"))

	_sw_wave_btn = UITheme.make_action_orb("sing", "Welle", UITheme.ACCENT_GREEN, orb_d)
	_sw_wave_btn.pressed.connect(func() -> void: _trigger_superweapon("religious"))

	_dock_orbs = [
		b_land,
		b_sea,
		b_air,
		b_mil,
		b_eco,
		b_rel,
		_sw_orbital_btn,
		_sw_buyout_btn,
		_sw_wave_btn,
	]

	var lbl_font: Font = UITheme.get_ui_font(700)
	var fsz: int = 10 if orb_d < 54.0 else 11
	var lbl_h: float = maxf(16.0, lbl_font.get_height(fsz) + 2.0) if lbl_font != null else 18.0
	var max_lbl_w: Array[float] = [
		maxf(orb_d, (lbl_font.get_string_size("Land", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 16.0) if lbl_font != null else orb_d),
		maxf(orb_d, (lbl_font.get_string_size("See", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 16.0) if lbl_font != null else orb_d),
		maxf(orb_d, (lbl_font.get_string_size("Luft", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 16.0) if lbl_font != null else orb_d),
		maxf(orb_d, (lbl_font.get_string_size("Militär", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 16.0) if lbl_font != null else orb_d),
		maxf(orb_d, (lbl_font.get_string_size("Handel", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 16.0) if lbl_font != null else orb_d),
		maxf(orb_d, (lbl_font.get_string_size("Religion", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 16.0) if lbl_font != null else orb_d),
		maxf(orb_d, (lbl_font.get_string_size("Orbital", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 16.0) if lbl_font != null else orb_d),
		maxf(orb_d, (lbl_font.get_string_size("Übernahme", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 16.0) if lbl_font != null else orb_d),
		maxf(orb_d, (lbl_font.get_string_size("Welle", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x + 16.0) if lbl_font != null else orb_d),
	]
	var min_clear_gap: float = 6.0
	var pitch_y: float = orb_d + 3.0 + lbl_h + row_gap
	var placed: Array[Dictionary] = []
	var bounds: Dictionary = {}

	# Enforce >= 6px clearance across orb rims (+ActiveRing), measured OrbLabels, and neighbors
	for _iter: int in range(8):
		placed.clear()
		var offsets: Array[Vector2] = [
			Vector2(-2.0 * col_step - stagger_x * 0.2, -arc_lift * 0.45),
			Vector2(-1.0 * col_step - stagger_x * 0.1, -arc_lift * 0.14),
			Vector2(0.0, 0.0),
			Vector2(-2.0 * col_step - stagger_x * 0.5, -pitch_y - arc_lift * 0.72),
			Vector2(-1.0 * col_step - stagger_x * 0.3, -pitch_y - arc_lift * 0.28),
			Vector2(-stagger_x * 0.15, -pitch_y),
			Vector2(-2.0 * col_step - stagger_x * 0.8, -2.0 * pitch_y - arc_lift * 0.95),
			Vector2(-1.0 * col_step - stagger_x * 0.5, -2.0 * pitch_y - arc_lift * 0.40),
			Vector2(-stagger_x * 0.25, -2.0 * pitch_y),
		]
		for oi: int in range(_dock_orbs.size()):
			var orb_btn: Button = _dock_orbs[oi]
			var c: Vector2 = offsets[oi]
			var ring_pad: float = 3.0 if oi < 3 else 0.0
			var lw: float = max_lbl_w[oi]
			var lbl_rect: Rect2 = Rect2(
				c.x - lw * 0.5,
				c.y + orb_d * 0.5 + 3.0,
				lw,
				lbl_h
			)
			placed.append({
				"orb": orb_btn,
				"center": c,
				"hit_r": orb_d * 0.5 + ring_pad,
				"lbl_rect": lbl_rect,
			})
		bounds = _measure_dock_orb_bounds(placed)
		if float(bounds["min_gap"]) >= min_clear_gap:
			break
		col_step += 4.0
		pitch_y += 4.0

	var min_x: float = float(bounds["min_x"])
	var max_x: float = float(bounds["max_x"])
	var min_y: float = float(bounds["min_y"])
	var max_y: float = float(bounds["max_y"])
	var dock_w: float = ceilf(max_x - min_x)
	var dock_h: float = ceilf(max_y - min_y)

	_thumb_dock = Control.new()
	_thumb_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumb_dock.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_thumb_dock.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_thumb_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_thumb_dock.clip_contents = false
	_thumb_dock.custom_minimum_size = Vector2(dock_w, dock_h)
	_thumb_dock.size = Vector2(dock_w, dock_h)

	for item: Dictionary in placed:
		var orb_node: Button = item["orb"] as Button
		var c: Vector2 = item["center"] as Vector2
		orb_node.mouse_filter = Control.MOUSE_FILTER_STOP
		orb_node.position = Vector2(c.x - min_x - orb_d * 0.5, c.y - min_y - orb_d * 0.5)
		_thumb_dock.add_child(orb_node)

	_dock_wrap.add_child(_thumb_dock)
	_select_domain(_selected_domain)
	_was_sw_unlocked = false
	_update_hud()


func _select_domain(did: String) -> void:
	_selected_domain = did
	var domain_accents: Dictionary = {
		"land": UITheme.ACCENT_GREEN,
		"sea": UITheme.ACCENT_BLUE,
		"air": UITheme.ACCENT_AMBER,
	}
	for k: Variant in _domain_btns.keys():
		var key: String = str(k)
		var btn: Button = _domain_btns[key] as Button
		if btn != null:
			var acc: Color = domain_accents.get(key, UITheme.ACCENT_AMBER) as Color
			UITheme.set_orb_active(btn, key == did, acc)


func _sync_touch_input_layout() -> void:
	if _is_modal_open() or _transitioning_to_space:
		return
	var radar_sz: Vector2 = LayoutManager.get_radar_size()
	var clearance: float = maxf(radar_sz.y + 28.0, 148.0 if LayoutManager.is_narrow_phone() else 124.0)
	TouchInput.set_joystick_bottom_clearance(clearance)
	call_deferred("_refresh_hud_exclusion_rects")


func _refresh_hud_exclusion_rects() -> void:
	if not is_inside_tree() or _is_modal_open() or _transitioning_to_space:
		return
	var rects: Array[Rect2] = []
	for chip: Dictionary in [_money_chip, _income_chip, _cities_chip]:
		var cp: Control = chip.get("panel", null) as Control
		if cp != null and is_instance_valid(cp) and cp.visible:
			rects.append(cp.get_global_rect().grow(4.0))
	for orb: Button in _top_orbs:
		if orb != null and is_instance_valid(orb) and orb.visible:
			rects.append(orb.get_global_rect().grow(6.0))
	if _radar != null and is_instance_valid(_radar) and _radar.visible:
		rects.append(_radar.get_global_rect().grow(6.0))
	for dorb: Button in _dock_orbs:
		if dorb != null and is_instance_valid(dorb) and dorb.visible:
			rects.append(dorb.get_global_rect().grow(6.0))
	TouchInput.set_hud_exclusion_rects(rects)


# ------------------------------------------------------------------------------
# CITY SLOT PLANNER MODAL (8-Slot Ring with Adjacency Synergies)
# ------------------------------------------------------------------------------
func _build_city_planner_modal() -> void:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.05, 0.10, 0.74)
	backdrop.visible = false
	_modal_layer.add_child(backdrop)
	_planner_overlay = backdrop

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)

	_planner_card = PanelContainer.new()
	_planner_card.add_theme_stylebox_override("panel", CivCityPlanner.make_modal_panel_style())
	UITheme.clamp_modal_card(_planner_card, Vector2(560.0, 600.0 if LayoutManager.is_portrait else 480.0), 16.0)
	center.add_child(_planner_card)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_theme_constant_override("separation", 8)
	_planner_card.add_child(root_vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	root_vb.add_child(hdr)

	var hdr_ic_tex: Texture2D = AssetLib.icon("city", 22)
	if hdr_ic_tex != null:
		var hdr_ic: TextureRect = TextureRect.new()
		hdr_ic.name = "PlannerHeaderIcon"
		hdr_ic.texture = hdr_ic_tex
		hdr_ic.custom_minimum_size = Vector2(22.0, 22.0)
		hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(hdr_ic)

	_planner_title_lbl = Label.new()
	_planner_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planner_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_planner_title_lbl.add_theme_font_override("font", UITheme.get_display_font(650))
	_planner_title_lbl.add_theme_font_size_override("font_size", 19)
	_planner_title_lbl.add_theme_color_override("font_color", Color(0.84, 0.98, 1.0))
	hdr.add_child(_planner_title_lbl)

	var hdr_close_btn: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	hdr_close_btn.tooltip_text = "Schließen"
	hdr_close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_close_btn.pressed.connect(_close_city_planner)
	hdr.add_child(hdr_close_btn)

	root_vb.add_child(CivCityPlanner.make_header_divider())

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	root_vb.add_child(scroll)

	var planner_scroll_pad: MarginContainer = MarginContainer.new()
	planner_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	planner_scroll_pad.add_theme_constant_override("margin_left", 2)
	planner_scroll_pad.add_theme_constant_override("margin_right", 8)
	planner_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(planner_scroll_pad)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	planner_scroll_pad.add_child(vb)

	_planner_stats_lbl = Label.new()
	_planner_stats_lbl.visible = false
	_planner_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_planner_stats_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
	_planner_stats_lbl.add_theme_font_size_override("font_size", 13)
	_planner_stats_lbl.add_theme_color_override("font_color", Color(0.80, 0.93, 0.99))
	vb.add_child(_planner_stats_lbl)

	var metrics_card: PanelContainer = PanelContainer.new()
	metrics_card.name = "PlannerMetricsCard"
	metrics_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mc_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.03, 0.09, 0.17, 0.74), Color(0.36, 0.88, 0.94, 0.26), 11, 1)
	mc_sb.border_blend = true
	mc_sb.corner_detail = 10
	mc_sb.anti_aliasing = true
	mc_sb.content_margin_left = 10
	mc_sb.content_margin_right = 10
	mc_sb.content_margin_top = 5
	mc_sb.content_margin_bottom = 5
	metrics_card.add_theme_stylebox_override("panel", mc_sb)
	vb.add_child(metrics_card)

	_planner_metrics_flow = HFlowContainer.new()
	_planner_metrics_flow.name = "PlannerMetricsRow"
	_planner_metrics_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planner_metrics_flow.add_theme_constant_override("h_separation", 12)
	_planner_metrics_flow.add_theme_constant_override("v_separation", 4)
	metrics_card.add_child(_planner_metrics_flow)

	_planner_metric_lbls.clear()
	var metric_specs: Array = [
		["income", "gear", "+0 SB/s"],
		["happy", "charm", "0% Glück"],
		["def", "shield", "0 HP"],
		["sb", "gold", "0 SB"],
	]
	for ms: Array in metric_specs:
		var mk: String = str(ms[0])
		var m_ic_name: String = str(ms[1])
		var m_def: String = str(ms[2])
		var m_row: HBoxContainer = HBoxContainer.new()
		m_row.name = "PlannerMetric_" + mk
		m_row.add_theme_constant_override("separation", 5)
		_planner_metrics_flow.add_child(m_row)

		var m_ic: TextureRect = TextureRect.new()
		m_ic.name = "PlannerMetricIcon_" + mk
		m_ic.texture = AssetLib.icon(m_ic_name, 14)
		m_ic.custom_minimum_size = Vector2(14.0, 14.0)
		m_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		m_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		m_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		m_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m_row.add_child(m_ic)

		var m_lbl: Label = Label.new()
		m_lbl.name = "PlannerMetricLabel_" + mk
		m_lbl.text = m_def
		m_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		m_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		m_lbl.add_theme_font_size_override("font_size", 13)
		m_lbl.add_theme_color_override("font_color", Color(0.84, 0.95, 1.0))
		m_row.add_child(m_lbl)
		_planner_metric_lbls[mk] = m_lbl

	var syn_pill: PanelContainer = PanelContainer.new()
	syn_pill.name = "PlannerSynergyPill"
	syn_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sp_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.07, 0.14, 0.21, 0.78), Color(0.95, 0.78, 0.36, 0.34), 10, 1)
	sp_sb.border_blend = true
	sp_sb.corner_detail = 10
	sp_sb.anti_aliasing = true
	sp_sb.content_margin_left = 9
	sp_sb.content_margin_right = 9
	sp_sb.content_margin_top = 4
	sp_sb.content_margin_bottom = 4
	syn_pill.add_theme_stylebox_override("panel", sp_sb)
	vb.add_child(syn_pill)

	var syn_row: HBoxContainer = HBoxContainer.new()
	syn_row.name = "PlannerSynergyRow"
	syn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	syn_row.add_theme_constant_override("separation", 6)
	syn_pill.add_child(syn_row)

	var syn_ic: TextureRect = TextureRect.new()
	syn_ic.name = "PlannerSynergyIcon"
	syn_ic.texture = AssetLib.icon("star", 14)
	syn_ic.custom_minimum_size = Vector2(14.0, 14.0)
	syn_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	syn_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	syn_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	syn_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	syn_row.add_child(syn_ic)

	_planner_synergy_lbl = Label.new()
	_planner_synergy_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planner_synergy_lbl.add_theme_font_override("font", UITheme.get_ui_font(600))
	_planner_synergy_lbl.add_theme_font_size_override("font_size", 12)
	_planner_synergy_lbl.add_theme_color_override("font_color", Color(0.46, 0.92, 0.84))
	_planner_synergy_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	syn_row.add_child(_planner_synergy_lbl)

	# 3x3 ring grid around City Hall:
	# [0] [1] [2]
	# [7] [H] [3]
	# [6] [5] [4]
	_planner_grid = GridContainer.new()
	_planner_grid.columns = 3
	_planner_grid.add_theme_constant_override("h_separation", 6)
	_planner_grid.add_theme_constant_override("v_separation", 6)
	_planner_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(_planner_grid)

	_planner_slot_btns.clear()
	for _k: int in range(CivCityPlanner.SLOT_COUNT):
		_planner_slot_btns.append(null)

	var cell_sz: Vector2 = CivCityPlanner.compute_slot_cell_size(_planner_card.custom_minimum_size.x)
	var ring_map: Array[int] = [0, 1, 2, 7, -1, 3, 6, 5, 4]
	for cell_slot: int in ring_map:
		if cell_slot == -1:
			_planner_hall_pill = PanelContainer.new()
			_planner_hall_pill.name = "PlannerHallPill"
			_planner_hall_pill.custom_minimum_size = cell_sz
			var hall_sb: StyleBoxFlat = UITheme.make_panel_style(Color(0.06, 0.14, 0.25, 0.92), Color(0.42, 0.88, 0.96, 0.50), 14, 1)
			var hall_pad_h: int = 6 if cell_sz.x < 105.0 else 8
			hall_sb.content_margin_left = hall_pad_h
			hall_sb.content_margin_right = hall_pad_h
			hall_sb.content_margin_top = 4
			hall_sb.content_margin_bottom = 4
			_planner_hall_pill.add_theme_stylebox_override("panel", hall_sb)
			var hall_vb: VBoxContainer = VBoxContainer.new()
			hall_vb.name = "PlannerHallBox"
			hall_vb.alignment = BoxContainer.ALIGNMENT_CENTER
			hall_vb.add_theme_constant_override("separation", 2)
			hall_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_planner_hall_pill.add_child(hall_vb)
			var hall_ic_tex: Texture2D = AssetLib.icon("star", 18)
			if hall_ic_tex != null:
				var hall_ic: TextureRect = TextureRect.new()
				hall_ic.name = "PlannerHallIcon"
				hall_ic.texture = hall_ic_tex
				hall_ic.custom_minimum_size = Vector2(18.0, 18.0)
				hall_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				hall_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				hall_ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				hall_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hall_vb.add_child(hall_ic)
			var h_lbl: Label = Label.new()
			h_lbl.name = "Label"
			h_lbl.text = "RATHAUS"
			h_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
			h_lbl.add_theme_font_size_override("font_size", 12 if cell_sz.x < 105.0 else 14)
			h_lbl.add_theme_color_override("font_color", Color(0.84, 0.98, 1.0))
			h_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			h_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			h_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hall_vb.add_child(h_lbl)
			_planner_grid.add_child(_planner_hall_pill)
		else:
			var sb: Button = UITheme.make_button("Slot %d" % (cell_slot + 1), UITheme.ACCENT_CYAN, cell_sz)
			sb.clip_text = true
			CivCityPlanner.apply_glass_button_style(sb, "empty", false, 8, 6)
			var captured_idx: int = cell_slot
			sb.pressed.connect(func() -> void:
				_planner_selected_slot = captured_idx
				_refresh_city_planner()
			)
			_planner_grid.add_child(sb)
			_planner_slot_btns[cell_slot] = sb

	# Building Palette Row
	var pal_row: HFlowContainer = HFlowContainer.new()
	pal_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pal_row.add_theme_constant_override("h_separation", 5)
	pal_row.add_theme_constant_override("v_separation", 6)
	vb.add_child(pal_row)

	var pal_specs: Array[Array] = [
		["Haus (350)", "house", "city", Vector2(92.0, 38.0)],
		["Fabrik (550)", "factory", "gear", Vector2(98.0, 38.0)],
		["Park (450)", "entertainment", "leaf", Vector2(90.0, 38.0)],
		["Turm (400)", "turret", "shield", Vector2(90.0, 38.0)],
		["Abriss (+150)", "empty", "close", Vector2(100.0, 38.0)],
	]
	for spec: Array in pal_specs:
		var p_txt: String = str(spec[0])
		var p_kind: String = str(spec[1])
		var p_icon: String = str(spec[2])
		var p_sz: Vector2 = spec[3] as Vector2
		var p_style_key: String = "demolish" if p_kind == "empty" else p_kind
		var pb: Button = UITheme.make_secondary_button(p_txt, p_sz, p_icon)
		pb.add_theme_font_override("font", UITheme.get_ui_font(700))
		pb.add_theme_font_size_override("font_size", 12)
		pb.add_theme_constant_override("h_separation", 4)
		CivCityPlanner.apply_glass_button_style(pb, p_style_key, false, 7, 5)
		pb.pressed.connect(func() -> void: _place_slot_building(p_kind))
		pal_row.add_child(pb)

	# Footer
	var foot: HFlowContainer = HFlowContainer.new()
	foot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_theme_constant_override("h_separation", 8)
	foot.add_theme_constant_override("v_separation", 6)
	vb.add_child(foot)

	var ed_btn: Button = UITheme.make_primary_button("Gebäude-Editor", Vector2(150.0, 40.0), "build")
	ed_btn.add_theme_font_override("font", UITheme.get_ui_font(700))
	ed_btn.add_theme_font_size_override("font_size", 14)
	ed_btn.pressed.connect(func() -> void: GameState.open_editor("building", GameState.Stage.CIV))
	foot.add_child(ed_btn)

	var close_btn: Button = UITheme.make_secondary_button("Schließen", Vector2(120.0, 40.0), "close")
	close_btn.add_theme_font_override("font", UITheme.get_ui_font(700))
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.pressed.connect(_close_city_planner)
	foot.add_child(close_btn)

	_update_planner_modal_layout()


func _update_planner_modal_layout() -> void:
	if _planner_card == null or not is_instance_valid(_planner_card):
		return
	UITheme.clamp_modal_card(_planner_card, Vector2(560.0, 600.0 if LayoutManager.is_portrait else 480.0), 16.0)
	var cell_sz: Vector2 = CivCityPlanner.compute_slot_cell_size(_planner_card.custom_minimum_size.x)
	var slot_font_sz: int = 12 if cell_sz.x < 105.0 else 14
	if _planner_hall_pill != null and is_instance_valid(_planner_hall_pill):
		_planner_hall_pill.custom_minimum_size = cell_sz
		var hall_sb: StyleBoxFlat = _planner_hall_pill.get_theme_stylebox("panel") as StyleBoxFlat
		if hall_sb != null:
			var hall_pad_h: int = 6 if cell_sz.x < 105.0 else 8
			hall_sb.content_margin_left = hall_pad_h
			hall_sb.content_margin_right = hall_pad_h
		var h_lbl: Label = _planner_hall_pill.find_child("Label", true, false) as Label
		if h_lbl != null and is_instance_valid(h_lbl):
			h_lbl.add_theme_font_size_override("font_size", slot_font_sz)
	for sb: Button in _planner_slot_btns:
		if sb != null and is_instance_valid(sb):
			sb.custom_minimum_size = cell_sz
			sb.add_theme_font_size_override("font_size", slot_font_sz)


func _open_city_planner(city_idx: int) -> void:
	if city_idx < 0 or city_idx >= _cities.size() or not is_instance_valid(_planner_overlay):
		return
	if _diplo_overlay != null and is_instance_valid(_diplo_overlay):
		_diplo_overlay.visible = false
	_planner_city_idx = city_idx
	_planner_selected_slot = 0
	_planner_overlay.visible = true
	TouchInput.set_gameplay_capture(false)
	_update_planner_modal_layout()
	_refresh_city_planner()


func _close_city_planner() -> void:
	if _planner_overlay != null and is_instance_valid(_planner_overlay):
		_planner_overlay.visible = false
	if not _is_modal_open() and not _transitioning_to_space:
		TouchInput.set_gameplay_capture(true)
		_sync_touch_input_layout()


func _refresh_city_planner() -> void:
	if _planner_city_idx < 0 or _planner_city_idx >= _cities.size():
		return
	if not is_instance_valid(_planner_title_lbl) or not is_instance_valid(_planner_stats_lbl) or not is_instance_valid(_planner_synergy_lbl):
		return
	_recompute_all_city_stats()
	var c: Dictionary = _cities[_planner_city_idx]
	var slots_v: Variant = c.get("slots", [])
	var slots: Array = slots_v as Array if slots_v is Array else []
	_planner_selected_slot = clampi(_planner_selected_slot, 0, maxi(0, CivCityPlanner.SLOT_COUNT - 1))
	var turrets: int = maxi(0, int(c.get("turrets", 0)))
	_planner_title_lbl.text = "Stadtplaner: %s (Slot %d)" % [str(c.get("name", "Stadt")), _planner_selected_slot + 1]
	var inc_i: int = int(round(maxf(0.0, _sanitize_finite(c.get("income_per_sec", 0.0), 0.0))))
	var hap_i: int = int(round(clampf(_sanitize_finite(c.get("happiness", 0.0), 0.0), 0.0, 1.0) * 100.0))
	var hp_i: int = int(round(maxf(0.0, _sanitize_finite(c.get("max_hp", 0.0), 0.0))))
	var t_lbl: String = _turret_label(turrets)
	_planner_stats_lbl.text = "Einkommen: +%d SB/s · Glück: %d%% · Abwehr: %d HP (%s) · SB: %d" % [
		inc_i, hap_i, hp_i, t_lbl, GameState.sporebucks
	]
	var is_narrow_m: bool = LayoutManager.is_narrow_phone()
	var m_vals: Dictionary = {
		"income": "+%d SB/s" % inc_i,
		"happy": "%d%% Glück" % hap_i,
		"def": "%d HP (%s)" % [hp_i, t_lbl],
		"sb": "%d SB" % GameState.sporebucks,
	}
	for mk: String in m_vals.keys():
		var ml: Label = _planner_metric_lbls.get(mk, null) as Label
		if ml != null and is_instance_valid(ml):
			ml.text = str(m_vals[mk])
			ml.add_theme_font_size_override("font_size", 12 if is_narrow_m else 13)
	_planner_synergy_lbl.text = "Synergien: %s" % str(c.get("synergy_text", ""))
	_planner_synergy_lbl.add_theme_color_override("font_color", CivCityPlanner.get_synergy_color(c))

	var slot_icons: Dictionary = {
		"house": "city",
		"factory": "gear",
		"entertainment": "leaf",
		"turret": "shield",
	}
	var is_narrow: bool = LayoutManager.is_narrow_phone()
	var ic_sz: int = 14 if is_narrow else 16
	for i: int in range(CivCityPlanner.SLOT_COUNT):
		if i >= _planner_slot_btns.size() or i >= slots.size():
			break
		var btn: Button = _planner_slot_btns[i]
		if btn == null or not is_instance_valid(btn):
			continue
		var kind: String = str(slots[i])
		var lbl: String = str(CivCityPlanner.BUILDING_LABELS.get(kind, "Frei"))
		var ic_name: String = str(slot_icons.get(kind, ""))
		btn.text = "%d: %s" % [i + 1, lbl]
		btn.icon = AssetLib.icon(ic_name, ic_sz) if not ic_name.is_empty() else null
		btn.expand_icon = false
		btn.add_theme_constant_override("h_separation", 4)
		btn.add_theme_font_size_override("font_size", 11 if is_narrow else 13)
		btn.modulate = Color.WHITE
		CivCityPlanner.apply_glass_button_style(btn, kind, i == _planner_selected_slot, 5 if is_narrow else 8, 6)


func _place_slot_building(kind: String) -> void:
	if _planner_city_idx < 0 or _planner_city_idx >= _cities.size():
		return
	var c: Dictionary = _cities[_planner_city_idx]
	var slots_v: Variant = c.get("slots", [])
	if not (slots_v is Array):
		return
	var slots: Array = slots_v as Array
	if _planner_selected_slot < 0 or _planner_selected_slot >= slots.size():
		return
	var cur: String = str(slots[_planner_selected_slot])
	if cur == kind:
		return
	if kind == "empty":
		if cur != "empty":
			slots[_planner_selected_slot] = "empty"
			GameState.add_sporebucks(150)
			AudioSynth.play_click()
	else:
		var cost: int = maxi(0, int(CivCityPlanner.BUILDING_COSTS.get(kind, 400)))
		if GameState.sporebucks < cost:
			_set_status("Nicht genug Sporebucks (%d benötigt)!" % cost)
			return
		GameState.add_sporebucks(-cost)
		slots[_planner_selected_slot] = kind
		AudioSynth.play_build()
		var b_col: Color = CivCityPlanner.BUILDING_COLORS.get(kind, UITheme.ACCENT_CYAN) as Color
		if is_instance_valid(_globe_root):
			_vfx.spawn_spark_burst(_globe_root, c["normal"] as Vector3, b_col, 8)
	CivCityPlanner.rebuild_city_slot_meshes(c, _planner_selected_slot)
	if _planner_selected_slot >= 0 and _planner_selected_slot < _planner_slot_btns.size():
		var sbtn: Button = _planner_slot_btns[_planner_selected_slot]
		if sbtn != null and is_instance_valid(sbtn) and sbtn.is_inside_tree():
			sbtn.pivot_offset = sbtn.size * 0.5
			var btw: Tween = sbtn.create_tween()
			sbtn.scale = Vector2(0.86, 0.86)
			btw.tween_property(sbtn, "scale", Vector2(1.09, 1.09), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			btw.tween_property(sbtn, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_recompute_all_city_stats()
	_refresh_city_planner()


# ------------------------------------------------------------------------------
# OCEAN-GLASS SPECULAR SHEEN HELPER
# ------------------------------------------------------------------------------
func _attach_glass_sheen(panel: PanelContainer, corner_r: float, sheen_alpha: float = 0.055, rim_alpha: float = 0.28) -> void:
	if panel == null:
		return
	var sheen_sb: StyleBoxFlat = StyleBoxFlat.new()
	sheen_sb.bg_color = Color(0.68, 0.95, 1.0, sheen_alpha)
	var top_r: int = maxi(4, int(corner_r) - 2)
	sheen_sb.corner_radius_top_left = top_r
	sheen_sb.corner_radius_top_right = top_r
	sheen_sb.anti_aliasing = true
	sheen_sb.corner_detail = 10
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


# ------------------------------------------------------------------------------
# DIPLOMACY PANEL MODAL (All 6 Rival Nations)
# ------------------------------------------------------------------------------
func _build_diplomacy_modal() -> void:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.05, 0.10, 0.76)
	backdrop.visible = false
	_modal_layer.add_child(backdrop)
	_diplo_overlay = backdrop

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)

	_diplo_card = PanelContainer.new()
	var diplo_sb: StyleBoxFlat = StyleBoxFlat.new()
	diplo_sb.bg_color = Color(0.04, 0.10, 0.19, 0.90)
	diplo_sb.border_color = Color(0.36, 0.95, 0.88, 0.55)
	diplo_sb.set_border_width_all(2)
	diplo_sb.border_blend = true
	diplo_sb.set_corner_radius_all(18)
	diplo_sb.corner_detail = 12
	diplo_sb.anti_aliasing = true
	diplo_sb.anti_aliasing_size = 1.2
	diplo_sb.shadow_color = Color(0.01, 0.06, 0.14, 0.56)
	diplo_sb.shadow_size = 16
	diplo_sb.shadow_offset = Vector2(0.0, 6.0)
	diplo_sb.content_margin_left = 14
	diplo_sb.content_margin_right = 14
	diplo_sb.content_margin_top = 10
	diplo_sb.content_margin_bottom = 10
	_diplo_card.add_theme_stylebox_override("panel", diplo_sb)
	_attach_glass_sheen(_diplo_card, 18.0, 0.055, 0.28)
	var diplo_h: float = 520.0 if LayoutManager.is_portrait else 716.0
	UITheme.clamp_modal_card(_diplo_card, Vector2(720.0, diplo_h), 16.0)
	center.add_child(_diplo_card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	_diplo_card.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vb.add_child(hdr)
	var dip_hdr_tex: Texture2D = AssetLib.icon("diplomacy", 22)
	if dip_hdr_tex != null:
		var dip_hdr_ic: TextureRect = TextureRect.new()
		dip_hdr_ic.name = "DiploHeaderIcon"
		dip_hdr_ic.texture = dip_hdr_tex
		dip_hdr_ic.custom_minimum_size = Vector2(22.0, 22.0)
		dip_hdr_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		dip_hdr_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		dip_hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dip_hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hdr.add_child(dip_hdr_ic)
	var title: Label = Label.new()
	title.text = "Diplomatie – 6 Rivalen-Nationen"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UITheme.get_display_font(650))
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color(0.84, 0.98, 1.0))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(title)

	var close_btn: Button = UITheme.make_action_orb("close", "", UITheme.ACCENT_RED, 36.0)
	close_btn.tooltip_text = "Schließen"
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(_close_diplomacy_panel)
	hdr.add_child(close_btn)

	var hdr_div: ColorRect = ColorRect.new()
	hdr_div.custom_minimum_size = Vector2(0.0, 2.0)
	hdr_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_div.color = Color(0.36, 0.95, 0.88, 0.30)
	vb.add_child(hdr_div)

	_diplo_scroll = ScrollContainer.new()
	_diplo_scroll.custom_minimum_size = Vector2(0.0, 160.0)
	_diplo_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diplo_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_diplo_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_diplo_scroll)

	var diplo_scroll_pad: MarginContainer = MarginContainer.new()
	diplo_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diplo_scroll_pad.add_theme_constant_override("margin_left", 2)
	diplo_scroll_pad.add_theme_constant_override("margin_right", 8)
	diplo_scroll_pad.add_theme_constant_override("margin_bottom", 4)
	_diplo_scroll.add_child(diplo_scroll_pad)

	_diplo_list_box = VBoxContainer.new()
	_diplo_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diplo_list_box.add_theme_constant_override("separation", 8)
	diplo_scroll_pad.add_child(_diplo_list_box)


func _update_diplo_modal_layout() -> void:
	if _diplo_card != null and is_instance_valid(_diplo_card):
		var diplo_h: float = 520.0 if LayoutManager.is_portrait else 716.0
		UITheme.clamp_modal_card(_diplo_card, Vector2(720.0, diplo_h), 16.0)


func _open_diplomacy_panel() -> void:
	if not is_instance_valid(_diplo_overlay):
		return
	if _planner_overlay != null and is_instance_valid(_planner_overlay):
		_planner_overlay.visible = false
	_diplo_overlay.visible = true
	TouchInput.set_gameplay_capture(false)
	_update_diplo_modal_layout()
	_refresh_diplomacy_list()


func _close_diplomacy_panel() -> void:
	if _diplo_overlay != null and is_instance_valid(_diplo_overlay):
		_diplo_overlay.visible = false
	if not _is_modal_open() and not _transitioning_to_space:
		TouchInput.set_gameplay_capture(true)
		_sync_touch_input_layout()


func _refresh_diplomacy_list() -> void:
	if _diplo_list_box == null or not is_instance_valid(_diplo_list_box):
		return
	for ch: Node in _diplo_list_box.get_children():
		ch.queue_free()

	for i: int in range(1, _cities.size()):
		var c: Dictionary = _cities[i]
		var row_card: PanelContainer = PanelContainer.new()
		row_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st_str: String = str(c["diplomacy_status"])
		var st_col: Color = CivDiplomacy.status_color(st_str)
		var row_border_a: float = 0.38 if st_col == UITheme.TEXT_MUTED else 0.58
		var row_sb: StyleBoxFlat = StyleBoxFlat.new()
		row_sb.bg_color = Color(0.04, 0.09, 0.17, 0.86)
		row_sb.border_color = Color(st_col.r, st_col.g, st_col.b, minf(st_col.a, row_border_a))
		row_sb.set_border_width_all(2)
		row_sb.border_blend = true
		row_sb.set_corner_radius_all(12)
		row_sb.corner_detail = 12
		row_sb.anti_aliasing = true
		row_sb.anti_aliasing_size = 1.2
		row_sb.shadow_color = Color(0.01, 0.05, 0.11, 0.36)
		row_sb.shadow_size = 8
		row_sb.shadow_offset = Vector2(0.0, 3.0)
		row_sb.content_margin_left = 12
		row_sb.content_margin_right = 12
		row_sb.content_margin_top = 8
		row_sb.content_margin_bottom = 8
		row_card.add_theme_stylebox_override("panel", row_sb)
		_diplo_list_box.add_child(row_card)

		var rvb: VBoxContainer = VBoxContainer.new()
		rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rvb.add_theme_constant_override("separation", 6)
		row_card.add_child(rvb)

		var top: HBoxContainer = HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		rvb.add_child(top)
		var style_key: String = str(c.get("style", ""))
		var style_ic: String = "combat" if style_key == "military" else ("gold" if style_key == "economic" else ("charm" if style_key == "religious" else "planet"))
		var style_tex: Texture2D = AssetLib.icon(style_ic, 16)
		if style_tex != null:
			var n_ic: TextureRect = TextureRect.new()
			n_ic.name = "NationStyleIcon"
			n_ic.texture = style_tex
			n_ic.custom_minimum_size = Vector2(16.0, 16.0)
			n_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			n_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			n_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			n_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top.add_child(n_ic)
		var name_lbl: Label = Label.new()
		var owner_handle: String = str(c.get("owner_handle", "")).strip_edges()
		var owner_badge: String = " · ● %s" % owner_handle if (bool(c.get("is_online_player", false)) and not owner_handle.is_empty()) else ""
		name_lbl.text = "%s (%s)%s" % [str(c["name"]), CivDiplomacy.style_label(str(c["style"])), owner_badge]
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name_lbl)

		var badge: PanelContainer = PanelContainer.new()
		badge.name = "DiploStatusBadge"
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge_sb: StyleBoxFlat = StyleBoxFlat.new()
		badge_sb.bg_color = Color(st_col.r * 0.22, st_col.g * 0.22, st_col.b * 0.22, 0.88)
		badge_sb.border_color = Color(st_col.r, st_col.g, st_col.b, 0.62)
		badge_sb.set_border_width_all(1)
		badge_sb.border_blend = true
		badge_sb.set_corner_radius_all(9)
		badge_sb.corner_detail = 8
		badge_sb.anti_aliasing = true
		badge_sb.content_margin_left = 8.0
		badge_sb.content_margin_right = 8.0
		badge_sb.content_margin_top = 1.0
		badge_sb.content_margin_bottom = 1.0
		badge.add_theme_stylebox_override("panel", badge_sb)
		var badge_lbl: Label = Label.new()
		badge_lbl.name = "DiploStatusLabel"
		badge_lbl.text = CivDiplomacy.status_label(st_str)
		badge_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		badge_lbl.add_theme_font_size_override("font_size", 11)
		badge_lbl.add_theme_color_override("font_color", st_col.lerp(Color.WHITE, 0.35))
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(badge_lbl)
		top.add_child(badge)

		var rel_val: float = clampf(_sanitize_finite(c.get("relation", 0.0), 0.0), -100.0, 100.0)
		var rel_lbl: Label = Label.new()
		rel_lbl.text = "%+d" % int(round(rel_val))
		rel_lbl.add_theme_font_override("font", UITheme.get_ui_font(700))
		rel_lbl.add_theme_font_size_override("font_size", 14)
		rel_lbl.add_theme_color_override("font_color", CivDiplomacy.relation_color(rel_val))
		top.add_child(rel_lbl)

		# Ocean-Glass Relation Bar (-100..+100)
		var bar: ProgressBar = ProgressBar.new()
		bar.min_value = -100.0
		bar.max_value = 100.0
		bar.value = rel_val
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0.0, 10.0)
		var bar_bg: StyleBoxFlat = StyleBoxFlat.new()
		bar_bg.bg_color = Color(0.05, 0.11, 0.20, 0.90)
		bar_bg.border_color = Color(0.46, 0.80, 0.96, 0.24)
		bar_bg.set_border_width_all(1)
		bar_bg.border_blend = true
		bar_bg.set_corner_radius_all(5)
		bar_bg.corner_detail = 8
		bar_bg.anti_aliasing = true
		bar_bg.set_content_margin_all(0.0)
		bar.add_theme_stylebox_override("background", bar_bg)
		var bar_fill: StyleBoxFlat = StyleBoxFlat.new()
		bar_fill.bg_color = Color(0.86, 0.38, 0.42, 0.92) if rel_val < 0.0 else Color(UITheme.ACCENT_GREEN.r, UITheme.ACCENT_GREEN.g, UITheme.ACCENT_GREEN.b, 0.92)
		bar_fill.set_corner_radius_all(5)
		bar_fill.corner_detail = 8
		bar_fill.anti_aliasing = true
		bar_fill.set_content_margin_all(0.0)
		bar.add_theme_stylebox_override("fill", bar_fill)
		rvb.add_child(bar)

		if str(c["owner"]) != "player":
			var act_row: HFlowContainer = HFlowContainer.new()
			act_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			act_row.add_theme_constant_override("h_separation", 6)
			act_row.add_theme_constant_override("v_separation", 6)
			rvb.add_child(act_row)

			var ci: int = i
			var c_stat: String = str(c.get("diplomacy_status", "neutral"))
			var b_gift: Button = UITheme.make_secondary_button("Geschenk (%d)" % CivDiplomacy.GIFT_COST, Vector2(0.0, 36.0), "charm")
			_style_compact_diplo_button(b_gift)
			b_gift.pressed.connect(func() -> void: _on_diplo_action(ci, "gift"))
			act_row.add_child(b_gift)

			var trade_ready: bool = c_stat == "neutral" and rel_val >= 10.0
			var trade_txt: String = "Handelspakt" if c_stat == "trade" else ("Handel" if trade_ready else "Handel (10+)")
			var b_trade: Button = UITheme.make_secondary_button(trade_txt, Vector2(0.0, 36.0), "gold")
			_style_compact_diplo_button(b_trade)
			b_trade.tooltip_text = "Aktiver Handelspakt" if c_stat == "trade" else "Benötigt Beziehung ≥ +10"
			if c_stat == "neutral" and not trade_ready:
				b_trade.modulate = Color(0.76, 0.82, 0.88, 0.85)
			b_trade.pressed.connect(func() -> void: _on_diplo_action(ci, "trade"))
			act_row.add_child(b_trade)

			var ally_ready: bool = c_stat != "allied" and rel_val >= 55.0
			var ally_txt: String = "Verbündet" if c_stat == "allied" else ("Allianz" if ally_ready else "Allianz (55+)")
			var b_ally: Button = UITheme.make_primary_button(ally_txt, Vector2(0.0, 36.0), "diplomacy") if ally_ready else UITheme.make_secondary_button(ally_txt, Vector2(0.0, 36.0), "diplomacy")
			_style_compact_diplo_button(b_ally)
			b_ally.tooltip_text = "Bereits verbündet" if c_stat == "allied" else "Benötigt Beziehung ≥ +55"
			if c_stat != "allied" and not ally_ready:
				b_ally.modulate = Color(0.76, 0.82, 0.88, 0.85)
			b_ally.pressed.connect(func() -> void: _on_diplo_action(ci, "alliance"))
			act_row.add_child(b_ally)

			var b_sur: Button = UITheme.make_secondary_button("Kapitulation", Vector2(0.0, 36.0), "shield")
			_style_compact_diplo_button(b_sur)
			b_sur.pressed.connect(func() -> void: _on_diplo_action(ci, "surrender"))
			act_row.add_child(b_sur)

			var b_war: Button = UITheme.make_danger_button("Krieg", Vector2(0.0, 36.0), "combat")
			_style_compact_diplo_button(b_war)
			b_war.pressed.connect(func() -> void: _on_diplo_action(ci, "war"))
			act_row.add_child(b_war)


func _style_compact_diplo_button(btn: Button) -> void:
	btn.add_theme_font_override("font", UITheme.get_ui_font(700))
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_constant_override("h_separation", 5)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var states: Array[String] = ["normal", "hover", "pressed", "focus", "disabled"]
	for st_name: String in states:
		var raw_sb: StyleBox = btn.get_theme_stylebox(st_name)
		if raw_sb is StyleBoxFlat:
			var sb: StyleBoxFlat = (raw_sb as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.set_corner_radius_all(12)
			sb.content_margin_left = 10
			sb.content_margin_right = 10
			sb.content_margin_top = 5
			sb.content_margin_bottom = 5
			btn.add_theme_stylebox_override(st_name, sb)


func _on_diplo_action(ci: int, action: String) -> void:
	if ci < 1 or ci >= _cities.size():
		return
	var c: Dictionary = _cities[ci]
	var res: Dictionary = {}
	if action == "gift":
		if GameState.sporebucks < CivDiplomacy.GIFT_COST:
			_set_status("%d Sporebucks für ein Geschenk benötigt!" % CivDiplomacy.GIFT_COST)
			return
		var trait_b: Dictionary = GameState.get_consequence_passive_bonuses()
		res = CivDiplomacy.apply_gift(c, _sanitize_finite(trait_b.get("diplomacy_bonus", 0.0), 0.0))
		if bool(res.get("ok", false)):
			GameState.add_sporebucks(-CivDiplomacy.GIFT_COST)
			AudioSynth.play_dna()
	elif action == "trade":
		res = CivDiplomacy.apply_trade_pact(c)
		if bool(res.get("ok", false)):
			var tn: Vector3 = c["normal"] as Vector3
			if is_instance_valid(_globe_root) and not _cities.is_empty():
				_vfx.spawn_trade_route_fx(_globe_root, _cities[0]["normal"] as Vector3, tn)
			_spawn_world_floating_text(tn * (CivGlobeNav.surface_radius_at(tn) + 1.55), "Handelsroute!", Color(1.0, 0.88, 0.34), 21, true)
			var ch_done_tr: bool = GameState.record_challenge_progress("civ_trade_empire", 1)
			if ch_done_tr:
				AudioSynth.play_milestone()
				_spawn_world_floating_text(tn * (CivGlobeNav.surface_radius_at(tn) + 2.2), "Challenge!", UITheme.ACCENT_AMBER, 20, true)
			AudioSynth.play_dna()
	elif action == "alliance":
		res = CivDiplomacy.apply_alliance(c)
		if bool(res.get("ok", false)):
			if is_instance_valid(_globe_root) and not _cities.is_empty():
				_vfx.spawn_trade_route_fx(_globe_root, _cities[0]["normal"] as Vector3, c["normal"] as Vector3)
			AudioSynth.play_evolve()
	elif action == "surrender":
		var before_owned: int = _count_player_cities()
		res = CivDiplomacy.apply_demand_surrender(c, before_owned)
		if bool(res.get("ok", false)) and bool(res.get("captured", false)):
			_capture_city(ci, str(res.get("path", "economic")))
			if before_owned < SUPERWEAPON_UNLOCK_CITIES and _count_player_cities() == SUPERWEAPON_UNLOCK_CITIES:
				res["msg"] = "%s · SUPERWAFFEN FREIGESCHALTET!" % str(res.get("msg", ""))
	elif action == "war":
		res = CivDiplomacy.apply_declare_war(c)
		if bool(res.get("ok", false)):
			AudioSynth.play_bite()

	var msg: String = str(res.get("msg", "")).strip_edges()
	if not msg.is_empty():
		_set_status(msg)
	_recompute_all_city_stats()
	_refresh_diplomacy_list()


# ------------------------------------------------------------------------------
# SMOOTH PLANET UNIFICATION -> SPACE STAGE TRANSITION
# ------------------------------------------------------------------------------
func _build_transition_banner() -> void:
	_transition_banner_wrap = CenterContainer.new()
	_transition_banner_wrap.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_transition_banner_wrap.offset_top = 152.0
	_transition_banner_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_banner_wrap.visible = false
	_modal_layer.add_child(_transition_banner_wrap)

	_transition_banner = PanelContainer.new()
	var banner_sb: StyleBoxFlat = StyleBoxFlat.new()
	banner_sb.bg_color = Color(0.04, 0.10, 0.19, 0.92)
	banner_sb.border_color = Color(0.36, 0.95, 0.88, 0.62)
	banner_sb.set_border_width_all(2)
	banner_sb.border_blend = true
	banner_sb.set_corner_radius_all(18)
	banner_sb.corner_detail = 12
	banner_sb.anti_aliasing = true
	banner_sb.anti_aliasing_size = 1.2
	banner_sb.shadow_color = Color(0.01, 0.06, 0.14, 0.56)
	banner_sb.shadow_size = 14
	banner_sb.shadow_offset = Vector2(0.0, 5.0)
	banner_sb.content_margin_left = 16
	banner_sb.content_margin_right = 16
	banner_sb.content_margin_top = 10
	banner_sb.content_margin_bottom = 10
	_transition_banner.add_theme_stylebox_override("panel", banner_sb)
	_attach_glass_sheen(_transition_banner, 18.0, 0.055, 0.28)
	_transition_banner.visible = false
	UITheme.clamp_modal_card(_transition_banner, Vector2(580.0, 56.0), 16.0)
	var is_nar_tb: bool = LayoutManager.is_narrow_phone()
	var tb_row: HBoxContainer = HBoxContainer.new()
	tb_row.name = "TransitionBannerRow"
	tb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tb_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL if is_nar_tb else Control.SIZE_SHRINK_CENTER
	tb_row.add_theme_constant_override("separation", 10)
	tb_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_banner.add_child(tb_row)
	var tb_ic_tex: Texture2D = AssetLib.icon("ufo", 24)
	if tb_ic_tex != null:
		var tb_ic: TextureRect = TextureRect.new()
		tb_ic.name = "TransitionBannerIcon"
		tb_ic.texture = tb_ic_tex
		tb_ic.custom_minimum_size = Vector2(24.0, 24.0)
		tb_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tb_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tb_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tb_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tb_row.add_child(tb_ic)
	var lbl: Label = Label.new()
	lbl.name = "BannerLabel"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if is_nar_tb else TextServer.AUTOWRAP_OFF
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL if is_nar_tb else Control.SIZE_SHRINK_CENTER
	lbl.custom_minimum_size = Vector2(120.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 18 if is_nar_tb else 21)
	lbl.add_theme_color_override("font_color", UITheme.ACCENT_GREEN)
	lbl.text = "PLANET VEREINT! Start in die Weltraumphase..."
	tb_row.add_child(lbl)
	_transition_banner_wrap.add_child(_transition_banner)


func _update_transition_banner_layout() -> void:
	if _transition_banner != null and is_instance_valid(_transition_banner):
		UITheme.clamp_modal_card(_transition_banner, Vector2(580.0, 56.0), 16.0)


func _finish_civ_stage() -> void:
	if _transitioning_to_space or _cities.is_empty() or not is_instance_valid(_globe_root):
		return
	if _planner_overlay != null and is_instance_valid(_planner_overlay):
		_planner_overlay.visible = false
	if _diplo_overlay != null and is_instance_valid(_diplo_overlay):
		_diplo_overlay.visible = false
	if _info_pill != null and is_instance_valid(_info_pill):
		_info_pill.visible = false

	_transitioning_to_space = true
	_transition_t = 0.0
	TouchInput.set_gameplay_capture(false)
	if _transition_banner_wrap != null and is_instance_valid(_transition_banner_wrap):
		_transition_banner_wrap.visible = true
	if _transition_banner != null and is_instance_valid(_transition_banner):
		_update_transition_banner_layout()
		_transition_banner.visible = true

	# Spawn hero spaceship model (with fallback to GameState.spaceship_dna) ascending from Gloopopolis
	var home_n: Vector3 = _cities[0]["normal"] as Vector3
	_launch_ship = AssetLib.spawn_model("spaceship_hero", 0.62)
	if _launch_ship == null:
		_launch_ship = PartMeshFactory.build_creature_actor(GameState.spaceship_dna)
		_launch_ship.scale = Vector3.ONE * 0.72
	_launch_ship.position = home_n * (CivGlobeNav.surface_radius_at(home_n) + 0.95)
	_orient_to_normal(_launch_ship, home_n)
	_globe_root.add_child(_launch_ship)

	var plume: MeshInstance3D = PartMeshFactory._cone(0.35, 1.4, PartMeshFactory.make_solid_material(UITheme.ACCENT_CYAN, 0.1, 0.0, UITheme.ACCENT_CYAN))
	plume.position = Vector3(0.0, -0.85, 0.0)
	plume.rotation_degrees = Vector3(180.0, 0.0, 0.0)
	_launch_ship.add_child(plume)

	_vfx.spawn_fanatical_wave(_globe_root, home_n)
	AudioSynth.play_evolve()
	AudioSynth.play_superpower()


func _process_space_transition(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _cities.is_empty():
		return
	_transition_t += delta
	var p: float = clampf(_sanitize_finite(_transition_t, 0.0) / 2.0, 0.0, 1.0)
	var home_n: Vector3 = _cities[0]["normal"] as Vector3
	if _launch_ship != null and is_instance_valid(_launch_ship):
		var alt: float = CivGlobeNav.surface_radius_at(home_n) + 0.95 + p * p * 16.0
		_launch_ship.position = home_n * alt
		_launch_ship.rotate_y(delta * 2.2)

	_orbit_yaw += delta * 0.65
	_orbit_dist = lerpf(23.5, 31.0, p)
	_update_camera()

	if _transition_t >= 2.0:
		if GameState.unlock_milestone("civ_complete"):
			AudioSynth.play_milestone()
		var tc: int = compute_civ_trait(_military_score, _economic_score, _religious_score)
		GameState.record_trait("civ", tc)
		GameState.add_sporebucks(5000)
		GameState.add_timeline_event("Planet %s vereint! Archetyp: %s" % [GameState.planet_name, str(GameState.get_archetype_info(GameState.get_current_archetype()).get("name", "Wanderer"))])
		SaveManager.save_game(0)
		GameState.play_story_cutscene("space_launch", GameState.Stage.SPACE)


func _set_status(msg: String) -> void:
	if _status_lbl != null and is_instance_valid(_status_lbl):
		_status_lbl.text = msg


func _on_world_event_received(event_text: String) -> void:
	var clean: String = event_text.strip_edges()
	if not clean.is_empty():
		_set_status("● %s" % clean)


func _get_civ_challenge_chip_info() -> Dictionary:
	var list: Array[Dictionary] = GameState.get_weekly_challenges("civ")
	for ch: Dictionary in list:
		if str(ch.get("id", "")) == "civ_trade_empire":
			var title: String = str(ch.get("title", ch.get("name", "Handelsimperium")))
			var prog: int = int(ch.get("progress", ch.get("current", 0)))
			var goal: int = maxi(1, int(ch.get("target", ch.get("goal", 1))))
			var done: bool = bool(ch.get("completed", ch.get("done", prog >= goal)))
			return {
				"done": done,
				"tooltip": "Städte · %s: %d/%d%s" % [title, mini(prog, goal), goal, " (Fertig)" if done else ""],
			}
	return {"done": false, "tooltip": "Städte"}


func _update_hud() -> void:
	var owned: int = _count_player_cities()
	var safe_inc: float = maxf(0.0, _sanitize_finite(_last_income_per_sec, 0.0))
	var safe_ur_mult: float = maxf(1.0, _sanitize_finite(_last_ur_income_mult, 1.0))
	SporeHUD.update_stat_chip(_money_chip, "%d" % GameState.sporebucks)
	SporeHUD.update_stat_chip(_income_chip, "+%d/s" % int(round(safe_inc)))
	var next_inc_tip: String = "Einkommen (+%d%% Ur-Bonus)" % int(round((safe_ur_mult - 1.0) * 100.0)) if safe_ur_mult > 1.005 else "Einkommen pro Sekunde"
	if next_inc_tip != _last_income_tip:
		_last_income_tip = next_inc_tip
		var ip: Control = _income_chip.get("panel", null) as Control
		if ip != null and is_instance_valid(ip):
			ip.tooltip_text = next_inc_tip

	var ch_info: Dictionary = _get_civ_challenge_chip_info()
	var cities_txt: String = "%d/%d · OK" % [owned, _cities.size()] if bool(ch_info["done"]) else "%d/%d" % [owned, _cities.size()]
	if cities_txt != _last_cities_chip_txt:
		_last_cities_chip_txt = cities_txt
		SporeHUD.update_stat_chip(_cities_chip, cities_txt)
	var cities_tip: String = str(ch_info["tooltip"])
	if cities_tip != _last_civ_ch_tip:
		_last_civ_ch_tip = cities_tip
		var cp: Control = _cities_chip.get("panel", null) as Control
		if cp != null and is_instance_valid(cp):
			cp.tooltip_text = cities_tip

	var next_space_lbl: String = "START!" if (not _cities.is_empty() and owned >= _cities.size()) else "Start %d/%d" % [owned, _cities.size()]
	if next_space_lbl != _last_space_label:
		_last_space_label = next_space_lbl
		if _space_orb != null and is_instance_valid(_space_orb):
			_set_orb_label_text(_space_orb, next_space_lbl)

	if _radar != null and is_instance_valid(_radar):
		var cblips: Array[Dictionary] = []
		for ci: Dictionary in _cities:
			var cn: Vector3 = ci["normal"] as Vector3
			var ccol: Color = UITheme.ACCENT_CYAN if str(ci.get("owner", "")) == "player" else UITheme.ACCENT_RED
			cblips.append({"pos": Vector2(cn.x, cn.z) * 20.0, "color": ccol, "radius": 4.2})
		for gi: Dictionary in _geysers:
			var gn: Vector3 = gi["normal"] as Vector3
			cblips.append({"pos": Vector2(gn.x, gn.z) * 20.0, "color": UITheme.ACCENT_AMBER, "radius": 2.6})
		_radar.set_radar_data(Vector2.ZERO, _orbit_yaw, cblips, 24.0)

	# Update superweapon orbs (lock state < 3 cities, else radial cooldown badge)
	var unlocked: bool = owned >= SUPERWEAPON_UNLOCK_CITIES
	var sw_entries: Array[Array] = [
		[_sw_orbital_btn, _cd_orbital, "Orbital", "Orb. %d/%d", "Orbital-Schlag (Militär-Superwaffe)"],
		[_sw_buyout_btn, _cd_buyout, "Übernahme", "Kauf %d/%d", "Globale Übernahme (Handels-Superwaffe)"],
		[_sw_wave_btn, _cd_wave, "Welle", "Welle %d/%d", "Bekehrungswelle (Religions-Superwaffe)"],
	]
	for entry: Array in sw_entries:
		var sbtn: Button = entry[0] as Button
		if sbtn == null or not is_instance_valid(sbtn):
			continue
		var cd_val: float = maxf(0.0, _sanitize_finite(entry[1], 0.0))
		var base_lbl: String = str(entry[2])
		var locked_fmt: String = str(entry[3])
		var sw_desc: String = str(entry[4])
		if not unlocked:
			UITheme.set_orb_cooldown(sbtn, 0.0)
			if not sbtn.disabled:
				sbtn.disabled = true
			_set_orb_label_text(sbtn, locked_fmt % [owned, SUPERWEAPON_UNLOCK_CITIES])
			sbtn.tooltip_text = "%s — ab %d Städten (%d/%d)" % [sw_desc, SUPERWEAPON_UNLOCK_CITIES, owned, SUPERWEAPON_UNLOCK_CITIES]
		else:
			if unlocked != _was_sw_unlocked:
				sbtn.disabled = cd_val > 0.05
			UITheme.set_orb_cooldown(sbtn, cd_val)
			_set_orb_label_text(sbtn, base_lbl)
			sbtn.tooltip_text = sw_desc
	_was_sw_unlocked = unlocked

	if _city_info_lbl != null and is_instance_valid(_city_info_lbl):
		if _selected_geyser_idx >= 0 and _selected_geyser_idx < _geysers.size():
			var g: Dictionary = _geysers[_selected_geyser_idx]
			var g_max_hp: float = maxf(1.0, _sanitize_finite(g.get("max_hp", 55.0), 55.0))
			var g_hp: float = clampf(_sanitize_finite(g.get("hp", g_max_hp), g_max_hp), 0.0, g_max_hp)
			_city_info_lbl.text = "%s (%s) · Verteidigung %d/%d HP · Domäne: %s" % [
				str(g.get("name", "Gewürz-Geysir")),
				_owner_label(str(g.get("owner", "neutral"))),
				int(round(g_hp)),
				int(round(g_max_hp)),
				_domain_label(_selected_domain),
			]
		elif _selected_city_idx >= 0 and _selected_city_idx < _cities.size():
			var sc: Dictionary = _cities[_selected_city_idx]
			var sc_max_hp: float = maxf(1.0, _sanitize_finite(sc.get("max_hp", 140.0), 140.0))
			var sc_hp: float = clampf(_sanitize_finite(sc.get("hp", sc_max_hp), sc_max_hp), 0.0, sc_max_hp)
			var sc_handle: String = str(sc.get("owner_handle", "")).strip_edges()
			var sc_online_badge: String = " · ● %s" % sc_handle if (bool(sc.get("is_online_player", false)) and not sc_handle.is_empty()) else ""
			_city_info_lbl.text = "Stadt: %s (%s)%s · HP %d/%d · Handel %d%% · Bekehrung %d%% · Glück %d%%" % [
				str(sc.get("name", "Stadt")),
				CivDiplomacy.status_label(str(sc.get("diplomacy_status", "neutral"))),
				sc_online_badge,
				int(round(sc_hp)),
				int(round(sc_max_hp)),
				int(round(clampf(_sanitize_finite(sc.get("trade", 0.0), 0.0), 0.0, 100.0))),
				int(round(clampf(_sanitize_finite(sc.get("convert", 0.0), 0.0), 0.0, 100.0))),
				int(round(clampf(_sanitize_finite(sc.get("happiness", 0.0), 0.0), 0.0, 1.0) * 100.0)),
			]


func _on_layout_changed(_info: Dictionary) -> void:
	if _root_margin != null and is_instance_valid(_root_margin):
		LayoutManager.apply_safe_margins(_root_margin, 10)
	if _top_margin != null and is_instance_valid(_top_margin):
		_top_margin.add_theme_constant_override("margin_right", LayoutManager.get_top_right_gear_clearance())
	var safe_left: int = int(round(float(LayoutManager.safe_area_insets.get("left", 0.0))))
	var safe_right: int = int(round(float(LayoutManager.safe_area_insets.get("right", 0.0))))
	var safe_bottom: int = int(round(float(LayoutManager.safe_area_insets.get("bottom", 0.0))))
	if _radar_wrap != null and is_instance_valid(_radar_wrap):
		_radar_wrap.add_theme_constant_override("margin_left", 12 + safe_left)
		_radar_wrap.add_theme_constant_override("margin_bottom", 12 + safe_bottom)
	if _radar != null and is_instance_valid(_radar):
		var rsz: Vector2 = LayoutManager.get_radar_size()
		_radar.custom_minimum_size = rsz
		_radar.size = rsz
		_radar.queue_redraw()
	if _dock_wrap != null and is_instance_valid(_dock_wrap):
		_dock_wrap.add_theme_constant_override("margin_right", 10 + safe_right)
		_dock_wrap.add_theme_constant_override("margin_bottom", 12 + safe_bottom)
	var cur_narrow: bool = LayoutManager.is_narrow_phone()
	var cur_short_land: bool = (not LayoutManager.is_portrait) and LayoutManager.viewport_size.y < 520.0
	if _top_bar_box != null and is_instance_valid(_top_bar_box):
		var stack_top: bool = cur_narrow or LayoutManager.is_portrait
		_top_bar_box.vertical = stack_top
		_top_bar_box.add_theme_constant_override("separation", 10 if stack_top else 8)
	if cur_narrow != _last_is_narrow or cur_short_land != _last_short_land:
		_rebuild_thumb_dock()
	_update_info_pill_layout()
	_update_planner_modal_layout()
	_update_diplo_modal_layout()
	_update_transition_banner_layout()
	_sync_touch_input_layout()
