class_name CellWater
extends Node3D

## Everything that makes the cell stage look like water: haze that swallows what lies deeper,
## specks and bubbles, blurred giants below, and a lens of moving water in front of the camera.

const SPECKS: int = 420
const BUBBLES: int = 320
## Bubbles hang together in bunches of up to this many.
const BUNCH: int = 7
const GIANTS: int = 5
const WAVES: int = 14
## Distance swum between two waves of the wake.
const WAKE_STEP: float = 0.75

var _cam: Camera3D
var _env: Environment
var _floor: ShaderMaterial
var _drift: MultiMeshInstance3D
var _drift_mat: ShaderMaterial
var _lens: ColorRect
var _lens_mat: ShaderMaterial
var _giants: Array[Dictionary] = []
var _waves: Array[Dictionary] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _time: float = 0.0
var _path: float = 0.0
var _last: Vector3 = Vector3.INF


func setup(cam: Camera3D, env: Environment, floor_mat: ShaderMaterial) -> void:
	_cam = cam
	_env = env
	_floor = floor_mat
	_rng.seed = 77
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_light_energy = 1.0
	_env.fog_density = 0.74
	_env.fog_depth_curve = 1.0
	_env.fog_sun_scatter = 0.0
	_floor.set_shader_parameter("cloud", _cloud())
	await StageBreath.pause()
	if not is_inside_tree():
		return
	_build_drift()
	await StageBreath.pause()
	if not is_inside_tree():
		return
	await _build_giants()
	if not is_inside_tree():
		return
	_build_lens()
	await StageBreath.pause()


static func _cloud() -> NoiseTexture2D:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.011
	noise.fractal_octaves = 3
	var tex: NoiseTexture2D = NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = noise
	return tex


func _build_drift() -> void:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = SPECKS + BUBBLES
	var bunch: Vector3 = Vector3.ZERO
	var phase: float = 0.0
	var pace: float = 1.0
	var left: int = 0
	for i: int in range(SPECKS + BUBBLES):
		var at: Vector3 = Vector3(_rng.randf() * 60.0, _rng.randf() * 17.0, _rng.randf() * 60.0)
		if i < SPECKS:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
			mm.set_instance_custom_data(i, Color(0.035 + pow(_rng.randf(), 3.0) * 0.075, 0.0, _rng.randf(), _rng.randf_range(0.5, 1.4)))
			continue
		if left == 0:
			left = 1 + _rng.randi() % BUNCH
			bunch = at
			phase = _rng.randf()
			pace = _rng.randf_range(0.4, 1.1)
		left -= 1
		# One bunch shares phase and pace, otherwise it would drift apart.
		var off: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.4, 0.4), _rng.randf_range(-1.0, 1.0))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, bunch + off))
		mm.set_instance_custom_data(i, Color(0.12 + pow(_rng.randf(), 3.0) * 0.62, 1.0, phase, pace))
	_drift_mat = ShaderMaterial.new()
	_drift_mat.shader = load("res://src/shaders/cell_drift.gdshader")
	_drift = MultiMeshInstance3D.new()
	_drift.name = "WaterDrift"
	_drift.multimesh = mm
	_drift.material_override = _drift_mat
	_drift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drift.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
	add_child(_drift)


func _build_giants() -> void:
	var shader: Shader = load("res://src/shaders/cell_giant.gdshader")
	for i: int in range(GIANTS):
		var card: MeshInstance3D = MeshInstance3D.new()
		var quad: PlaneMesh = PlaneMesh.new()
		quad.size = Vector2(2.0, 2.0)
		card.mesh = quad
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = shader
		mat.render_priority = -10
		mat.set_shader_parameter("kind", [0, 1, 0, 2, 1][i])
		mat.set_shader_parameter("phase", float(i) * 2.1)
		card.material_override = mat
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(card)
		var a: float = float(i) * TAU / float(GIANTS)
		_giants.append({
			"node": card, "mat": mat, "at": Vector2(cos(a), sin(a)) * _rng.randf_range(9.0, 26.0),
			"yaw": _rng.randf_range(0.0, TAU), "depth": -5.5 - float(i % 3) * 2.2,
			"size": _rng.randf_range(4.6, 7.4), "speed": _rng.randf_range(0.7, 1.3), "phase": float(i) * 1.7,
		})
		await StageBreath.pause()
		if not is_inside_tree():
			return


func _build_lens() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	_lens = ColorRect.new()
	_lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens_mat = ShaderMaterial.new()
	_lens_mat.shader = load("res://src/shaders/cell_lens.gdshader")
	_lens.material = _lens_mat
	layer.add_child(_lens)


## A wave that runs out from this place.
func wave(at: Vector3, strength: float, reach: float = 5.0, life: float = 1.1) -> void:
	if _waves.size() >= WAVES:
		_waves.pop_front()
	_waves.append({"at": at, "t": 0.0, "life": life, "reach": reach, "power": strength})


## Follows the swimmer: waves behind it, giants and haze around it.
func update(delta: float, swimmer: Vector3, size: float, speed: float) -> void:
	_time += delta
	if _last == Vector3.INF or _last.distance_to(swimmer) > 6.0:
		_last = swimmer
	_path += _last.distance_to(swimmer)
	_last = swimmer
	if _path > WAKE_STEP * size:
		_path = 0.0
		if speed > 1.4:
			wave(swimmer, clampf(speed * 0.11, 0.25, 1.1), 2.6 * size, 1.15)
	var high: float = maxf(4.0, _cam.global_position.y)
	_env.fog_depth_begin = high + 1.0
	_env.fog_depth_end = high + 21.0
	var haze: Color = _env.fog_light_color
	_drift_mat.set_shader_parameter("centre", Vector3(swimmer.x, 0.0, swimmer.z))
	_drift_mat.set_shader_parameter("fine", high / 13.0)
	var across: float = maxf(60.0, high * 4.6)
	_drift_mat.set_shader_parameter("box", Vector3(across, 17.0, across))
	_move_giants(delta, swimmer, high / 13.0, haze)
	_draw_waves(delta, swimmer)


func _move_giants(delta: float, swimmer: Vector3, scale_up: float, haze: Color) -> void:
	var reach: float = 34.0 * scale_up
	for g: Dictionary in _giants:
		var yaw: float = float(g["yaw"]) + sin(_time * 0.11 + float(g["phase"])) * delta * 0.25
		g["yaw"] = yaw
		var at: Vector2 = g["at"]
		at += Vector2(sin(yaw), cos(yaw)) * float(g["speed"]) * delta
		var off: Vector2 = at - Vector2(swimmer.x, swimmer.z)
		if off.length() > reach:
			# Comes back on the far side, heading roughly across the picture.
			at = Vector2(swimmer.x, swimmer.z) - off.normalized().rotated(_rng.randf_range(-0.5, 0.5)) * reach * 0.97
			var home: Vector2 = Vector2(swimmer.x, swimmer.z) - at
			g["yaw"] = atan2(home.x, home.y) + _rng.randf_range(-0.5, 0.5)
		g["at"] = at
		var card: Node3D = g["node"]
		card.position = Vector3(at.x, float(g["depth"]), at.y)
		card.rotation.y = float(g["yaw"]) + PI
		card.scale = Vector3.ONE * float(g["size"]) * scale_up
		var deep: float = clampf(-float(g["depth"]) / 12.0, 0.0, 1.0)
		var mat: ShaderMaterial = g["mat"]
		mat.set_shader_parameter("body_color", haze.darkened(0.20).lerp(haze.lightened(0.16), deep))
		mat.set_shader_parameter("mark_color", haze.lightened(0.45))
		mat.set_shader_parameter("strength", 0.62 - deep * 0.30)
		mat.set_shader_parameter("blur", 0.05 + deep * 0.13)


func _draw_waves(delta: float, swimmer: Vector3) -> void:
	_lens.visible = int(Gfx.now["glow"]) > 0
	var frame: Vector2 = _lens.get_viewport_rect().size
	if not _lens.visible or frame.y < 1.0 or not _cam.is_inside_tree():
		return
	var pack: Array[Vector4] = []
	var keep: Array[Dictionary] = []
	var per_metre: float = 1.0 / (2.0 * _cam.global_position.y * tan(deg_to_rad(_cam.fov * 0.5)))
	for w: Dictionary in _waves:
		var t: float = float(w["t"]) + delta
		w["t"] = t
		var share: float = t / float(w["life"])
		if share >= 1.0:
			continue
		keep.append(w)
		var on: Vector2 = _cam.unproject_position(w["at"]) / frame.y
		var fade: float = (1.0 - share) * (1.0 - share) * smoothstep(0.0, 0.10, share)
		pack.append(Vector4(on.x, on.y, float(w["reach"]) * (1.0 - (1.0 - share) * (1.0 - share)) * per_metre, float(w["power"]) * fade))
	_waves = keep
	var count: int = pack.size()
	while pack.size() < WAVES:
		pack.append(Vector4.ZERO)
	_lens_mat.set_shader_parameter("waves", pack)
	_lens_mat.set_shader_parameter("wave_count", count)
	_lens_mat.set_shader_parameter("aspect", frame.x / frame.y)
	_lens_mat.set_shader_parameter("drift", Vector2(swimmer.x, swimmer.z) * per_metre * 0.55)
	_lens_mat.set_shader_parameter("dark_color", _env.background_color.darkened(0.35))
