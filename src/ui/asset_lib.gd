class_name AssetLib
extends RefCounted

static var _tex_cache: Dictionary = {}
static var _icon_cache: Dictionary = {}
static var _scene_cache: Dictionary = {}


static func _sanitize_color(c: Color, fallback: Color = Color(1.0, 1.0, 1.0)) -> Color:
	if is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a):
		return c
	return fallback


static func _sanitize_positive_float(val: float, fallback: float) -> float:
	if is_finite(val) and val > 0.0:
		return val
	return fallback


static func texture(path: String) -> Texture2D:
	var clean_path: String = path.strip_edges()
	if clean_path.is_empty():
		return null
	if _tex_cache.has(clean_path):
		var cached: Variant = _tex_cache[clean_path]
		if cached is Texture2D and is_instance_valid(cached):
			return cached as Texture2D
		_tex_cache.erase(clean_path)
	if ResourceLoader.exists(clean_path):
		var loaded: Resource = load(clean_path)
		if loaded is Texture2D and is_instance_valid(loaded):
			var t: Texture2D = loaded as Texture2D
			_tex_cache[clean_path] = t
			return t
	return null


static func icon(icon_name: String, size_px: int = 24) -> Texture2D:
	var clean_name: String = icon_name.strip_edges()
	if clean_name.is_empty() or size_px <= 0:
		return null
	var key: String = "%s_%d" % [clean_name, size_px]
	if _icon_cache.has(key):
		var cached: Variant = _icon_cache[key]
		if cached is Texture2D and is_instance_valid(cached):
			return cached as Texture2D
		_icon_cache.erase(key)
	var path: String = "res://assets/icons/%s.png" % clean_name
	var base_t: Texture2D = texture(path)
	if base_t == null or not is_instance_valid(base_t):
		return null
	var img: Image = base_t.get_image()
	if img != null and not img.is_empty() and (img.get_width() != size_px or img.get_height() != size_px):
		var work_img: Image = img.duplicate() as Image
		if work_img != null and not work_img.is_empty():
			if work_img.is_compressed():
				work_img.decompress()
			if not work_img.is_compressed():
				work_img.resize(size_px, size_px, Image.INTERPOLATE_LANCZOS)
				var scaled: ImageTexture = ImageTexture.create_from_image(work_img)
				if scaled != null and is_instance_valid(scaled):
					_icon_cache[key] = scaled
					return scaled
	_icon_cache[key] = base_t
	return base_t


static func make_grass_material(uv_scale: float = 12.0, tint: Color = Color(1.0, 1.0, 1.0)) -> StandardMaterial3D:
	var safe_uv: float = _sanitize_positive_float(uv_scale, 12.0)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = _sanitize_color(tint)
	var alb: Texture2D = texture("res://assets/textures/grass_albedo.png")
	if alb != null:
		m.albedo_texture = alb
	var nrm: Texture2D = texture("res://assets/textures/grass_normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 0.85
	m.roughness = 0.86
	m.uv1_scale = Vector3(safe_uv, safe_uv, safe_uv)
	m.uv1_triplanar = true
	return m


static func make_sand_material(uv_scale: float = 10.0) -> StandardMaterial3D:
	var safe_uv: float = _sanitize_positive_float(uv_scale, 10.0)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	var alb: Texture2D = texture("res://assets/textures/sand_albedo.png")
	if alb != null:
		m.albedo_texture = alb
	else:
		m.albedo_color = Color(0.92, 0.84, 0.62)
	var nrm: Texture2D = texture("res://assets/textures/sand_normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 0.9
	m.roughness = 0.82
	m.uv1_scale = Vector3(safe_uv, safe_uv, safe_uv)
	m.uv1_triplanar = true
	return m


static func make_thatch_material(uv_scale: float = 3.0) -> StandardMaterial3D:
	var safe_uv: float = _sanitize_positive_float(uv_scale, 3.0)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	var alb: Texture2D = texture("res://assets/textures/thatch_albedo.png")
	if alb != null:
		m.albedo_texture = alb
	else:
		m.albedo_color = Color(0.84, 0.62, 0.28)
	var nrm: Texture2D = texture("res://assets/textures/thatch_normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.0
	m.roughness = 0.88
	m.uv1_scale = Vector3(safe_uv, safe_uv, safe_uv)
	return m


static func make_planet_material(tint: Color = Color(1.0, 1.0, 1.0)) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = _sanitize_color(tint)
	var alb: Texture2D = texture("res://assets/textures/planet_albedo.png")
	if alb != null:
		m.albedo_texture = alb
	var nrm: Texture2D = texture("res://assets/textures/planet_normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.1
	var rgh: Texture2D = texture("res://assets/textures/planet_roughness.png")
	if rgh != null:
		m.roughness_texture = rgh
		m.roughness = 1.0
	else:
		m.roughness = 0.55
	return m


static func make_planet_material_variant(kind: String) -> StandardMaterial3D:
	var k: String = kind.to_lower().strip_edges()
	match k:
		"gaia":
			return make_planet_material()
		"lava":
			var m: StandardMaterial3D = StandardMaterial3D.new()
			var alb: Texture2D = texture("res://assets/textures/lava_planet_albedo.png")
			if alb != null:
				m.albedo_texture = alb
				m.emission_enabled = true
				m.emission = Color(1.0, 0.40, 0.12)
				m.emission_texture = alb
				m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				m.emission_energy_multiplier = 0.55
			else:
				m.albedo_color = Color(0.55, 0.18, 0.10)
			m.roughness = 0.78
			return m
		"ice":
			var m: StandardMaterial3D = StandardMaterial3D.new()
			var alb: Texture2D = texture("res://assets/textures/ice_planet_albedo.png")
			if alb != null:
				m.albedo_texture = alb
				m.albedo_color = Color(0.94, 0.98, 1.0)
			else:
				m.albedo_color = Color(0.76, 0.90, 1.0)
			m.roughness = 0.28
			m.metallic = 0.08
			m.rim_enabled = true
			m.rim = 0.45
			m.rim_tint = 0.25
			return m
		"desert":
			var m: StandardMaterial3D = StandardMaterial3D.new()
			var alb: Texture2D = texture("res://assets/textures/desert_planet_albedo.png")
			if alb != null:
				m.albedo_texture = alb
			else:
				m.albedo_color = Color(0.86, 0.68, 0.42)
			m.roughness = 0.88
			return m
		"gas":
			var m: StandardMaterial3D = StandardMaterial3D.new()
			var alb: Texture2D = texture("res://assets/textures/gas_giant_albedo.png")
			if alb != null:
				m.albedo_texture = alb
				m.emission_enabled = true
				m.emission = Color(0.92, 0.94, 1.0)
				m.emission_texture = alb
				m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				m.emission_energy_multiplier = 0.18
			else:
				m.albedo_color = Color(0.72, 0.62, 0.82)
			m.roughness = 0.62
			return m
		_:
			return make_planet_material()


static func make_bark_material(uv_scale: float = 2.0) -> StandardMaterial3D:
	var safe_uv: float = _sanitize_positive_float(uv_scale, 2.0)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	var alb: Texture2D = texture("res://assets/textures/bark_albedo.png")
	if alb != null:
		m.albedo_texture = alb
	else:
		m.albedo_color = Color(0.42, 0.30, 0.20)
	var nrm: Texture2D = texture("res://assets/textures/bark_normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.0
	m.roughness = 0.90
	m.uv1_scale = Vector3(safe_uv, safe_uv, safe_uv)
	m.uv1_triplanar = true
	return m


static func tint_material_by_name(node: Node, mat_substr: String, tint: Color) -> void:
	if node == null or not is_instance_valid(node):
		return
	var needle: String = mat_substr.strip_edges().to_lower()
	if needle.is_empty():
		return
	var safe_tint: Color = _sanitize_color(tint)
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and is_instance_valid(mi.mesh):
			for s: int in range(mi.mesh.get_surface_count()):
				var smat: Material = mi.get_surface_override_material(s)
				if smat == null or not is_instance_valid(smat):
					smat = mi.mesh.surface_get_material(s)
				if smat is StandardMaterial3D and is_instance_valid(smat):
					var std: StandardMaterial3D = smat as StandardMaterial3D
					if std.resource_name.to_lower().contains(needle):
						var dup: StandardMaterial3D = std.duplicate() as StandardMaterial3D
						if dup != null and is_instance_valid(dup):
							dup.albedo_color = safe_tint
							mi.set_surface_override_material(s, dup)
	for ch: Node in node.get_children():
		tint_material_by_name(ch, needle, safe_tint)


static func make_clouds_material() -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	var alb: Texture2D = texture("res://assets/textures/planet_clouds.png")
	if alb != null:
		m.albedo_texture = alb
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 1.0, 1.0, 0.38)
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_BACK
	return m


static func make_galaxy_material() -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	var alb: Texture2D = texture("res://assets/textures/galaxy_bg.jpg")
	if alb != null:
		m.albedo_texture = alb
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func clear_caches() -> void:
	_tex_cache.clear()
	_icon_cache.clear()
	_scene_cache.clear()


static func spawn_model(model_name: String, scale_val: float = 1.0, tint: Color = Color(1.0, 1.0, 1.0), material_override: Material = null) -> Node3D:
	var clean_name: String = model_name.strip_edges()
	if clean_name.is_empty():
		return null
	var path: String = "res://assets/models/%s.glb" % clean_name
	var ps: PackedScene = null
	if _scene_cache.has(path):
		var cached: Variant = _scene_cache[path]
		if cached is PackedScene and is_instance_valid(cached):
			ps = cached as PackedScene
		else:
			_scene_cache.erase(path)
	if ps == null and ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is PackedScene and is_instance_valid(loaded):
			ps = loaded as PackedScene
			_scene_cache[path] = ps
	if ps == null:
		return null
	var raw_inst: Node = ps.instantiate()
	if raw_inst == null:
		return null
	var inst: Node3D = raw_inst as Node3D
	if inst == null:
		raw_inst.free()
		return null
	var safe_scale: float = _sanitize_positive_float(scale_val, 1.0)
	var safe_tint: Color = _sanitize_color(tint)
	var safe_override: Material = material_override if (material_override != null and is_instance_valid(material_override)) else null
	inst.scale = Vector3.ONE * safe_scale
	_apply_vertex_color_material(inst, safe_tint, safe_override)
	return inst


static func _apply_vertex_color_material(node: Node, tint: Color, material_override: Material = null) -> void:
	if node == null or not is_instance_valid(node):
		return
	var safe_tint: Color = _sanitize_color(tint)
	var safe_override: Material = material_override if (material_override != null and is_instance_valid(material_override)) else null
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if safe_override != null:
			mi.material_override = safe_override
		elif mi.mesh != null and is_instance_valid(mi.mesh) and mi.mesh.get_surface_count() > 0:
			# Preserve rich Blender multi-material PBR textures if present; only apply subtle tint if non-white
			var has_pbr: bool = false
			for s: int in range(mi.mesh.get_surface_count()):
				var smat: Material = mi.get_surface_override_material(s)
				if smat == null or not is_instance_valid(smat):
					smat = mi.mesh.surface_get_material(s)
				if smat is StandardMaterial3D and is_instance_valid(smat):
					has_pbr = true
					if not safe_tint.is_equal_approx(Color(1.0, 1.0, 1.0)):
						var dup: StandardMaterial3D = (smat as StandardMaterial3D).duplicate() as StandardMaterial3D
						if dup != null and is_instance_valid(dup):
							dup.albedo_color = _sanitize_color(dup.albedo_color) * safe_tint
							mi.set_surface_override_material(s, dup)
			if not has_pbr:
				var mat: StandardMaterial3D = StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.albedo_color = safe_tint
				mat.roughness = 0.62
				mat.metallic = 0.06
				mi.material_override = mat
	for ch: Node in node.get_children():
		_apply_vertex_color_material(ch, safe_tint, safe_override)
