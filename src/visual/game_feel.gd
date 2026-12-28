extends RefCounted

## Small shared effects that make a hit readable: a short freeze and a camera shake.

const FREEZE_SCALE: float = 0.08

const HP_BAR_SHADER: Shader = preload("res://src/shaders/gloop_hp_bar.gdshader")

static var _freeze_until_ms: int = 0


## Slows the whole game down for a few hundredths of a second. The timer runs in real
## time and belongs to the tree, so the game always gets back to full speed.
static func hit_stop(node: Node, secs: float) -> void:
	if node == null or not node.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var now: int = Time.get_ticks_msec()
	var until: int = now + int(clampf(secs, 0.02, 0.2) * 1000.0)
	if until <= _freeze_until_ms:
		return
	_freeze_until_ms = until
	Engine.time_scale = FREEZE_SCALE
	_thaw_later(node.get_tree(), until - now)


static func _thaw_later(tree: SceneTree, wait_ms: int) -> void:
	tree.create_timer(float(wait_ms) / 1000.0, true, false, true).timeout.connect(_thaw.bind(tree))


static func _thaw(tree: SceneTree) -> void:
	# After a long picture the timer rings too early; giving up then would leave the game in slow motion.
	var left: int = _freeze_until_ms - Time.get_ticks_msec()
	if left > 4:
		_thaw_later(tree, left)
	else:
		Engine.time_scale = 1.0


## Applies the remaining shake to the camera lens and returns what is left of it.
static func shake(cam: Camera3D, amount: float, delta: float) -> float:
	if cam == null or not is_instance_valid(cam):
		return 0.0
	var left: float = maxf(0.0, amount - delta * 1.6)
	cam.h_offset = randf_range(-1.0, 1.0) * left
	cam.v_offset = randf_range(-1.0, 1.0) * left
	return left


## Plays a sound by name if the synth has it, otherwise the older stand-in.
static func sound(names: Array) -> void:
	for n: Variant in names:
		if AudioSynth.has_method(str(n)):
			AudioSynth.call(str(n))
			return


## Shows a bar (life, wing strength) over a creature and hides it when full or empty.
static func update_hp_bar(host: Node3D, ratio: float, height: float, width: float = 1.7, color: Color = Color(1.0, 0.42, 0.34)) -> void:
	if host == null or not is_instance_valid(host):
		return
	var bar: MeshInstance3D = host.get_node_or_null("HpBar") as MeshInstance3D
	var wanted: bool = ratio > 0.0 and ratio < 0.995
	if bar == null:
		if not wanted:
			return
		bar = MeshInstance3D.new()
		bar.name = "HpBar"
		var quad: QuadMesh = QuadMesh.new()
		quad.size = Vector2(width, width / 7.0)
		bar.mesh = quad
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = HP_BAR_SHADER
		mat.render_priority = 20
		mat.set_shader_parameter("life_color", color)
		bar.material_override = mat
		bar.position = Vector3(0.0, height, 0.0)
		host.add_child(bar)
	bar.visible = wanted
	if wanted:
		(bar.material_override as ShaderMaterial).set_shader_parameter("fill", clampf(ratio, 0.0, 1.0))


## Leaves between the camera and the player bend aside; strength 0 switches that off.
static func set_view_line(eye: Vector3, focus: Vector3, strength: float) -> void:
	RenderingServer.global_shader_parameter_set("gloop_eye", eye)
	RenderingServer.global_shader_parameter_set("gloop_focus", Vector4(focus.x, focus.y, focus.z, strength))
