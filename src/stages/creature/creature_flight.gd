extends RefCounted

## Short flights for winged creatures: wing strength, updrafts and the glowing pollen above them.

const FLAP_SPEED: float = 7.2
const FLAP_PAUSE: float = 0.24
const RECHARGE_PER_SEC: float = 1.6
const UPDRAFT_RECHARGE: float = 1.0
const UPDRAFT_SPEED: float = 5.6
const UPDRAFT_RADIUS: float = 3.4
const CEILING: float = 15.0
const POLLEN_HEIGHT: float = 12.0
const POLLEN_DNA: int = 8
const POLLEN_RESPAWN: float = 45.0
const UPDRAFT_SITES: Array[Vector2] = [
	Vector2(15.0, 17.0), Vector2(-20.0, 13.0), Vector2(-14.0, -25.0), Vector2(24.0, -18.0), Vector2(3.0, 38.0),
	Vector2(0.0, -40.0), Vector2(-38.0, 6.0), Vector2(39.0, 8.0), Vector2(-27.0, 32.0),
]
const IslandBuilder = preload("res://src/stages/creature/island_world_builder.gd")
const UPDRAFT_SHADER: Shader = preload("res://src/shaders/gloop_updraft.gdshader")

var energy: float = 0.0
var capacity: float = 0.0
var updrafts: Array[Dictionary] = []

var _pause: float = 0.0


## Wing beats per flight. Better wings carry further, no wings carry nowhere.
static func capacity_for(stats: Dictionary) -> float:
	var glide: float = float(stats.get("glide", 0))
	if not is_finite(glide) or (glide <= 0.0 and not bool(stats.get("has_wings", false))):
		return 0.0
	return clampf(2.0 + floorf(glide * 0.6), 3.0, 8.0)


func set_stats(stats: Dictionary) -> void:
	capacity = capacity_for(stats)
	energy = capacity


func tick(delta: float, grounded: bool, riding: bool) -> void:
	_pause = maxf(0.0, _pause - delta)
	var rate: float = RECHARGE_PER_SEC if grounded else (UPDRAFT_RECHARGE if riding else 0.0)
	energy = minf(capacity, energy + rate * delta)


## Returns the new upward speed, or the old one if the wings are too tired.
func flap(vy: float, height: float) -> float:
	if energy < 1.0 or _pause > 0.0 or height >= CEILING:
		return vy
	energy -= 1.0
	_pause = FLAP_PAUSE
	return maxf(vy, FLAP_SPEED * clampf((CEILING - height) / 4.0, 0.25, 1.0))


func updraft_at(pos: Vector3) -> bool:
	for u: Dictionary in updrafts:
		var base: Vector3 = u["pos"]
		if Vector2(pos.x - base.x, pos.z - base.z).length_squared() < UPDRAFT_RADIUS * UPDRAFT_RADIUS:
			return true
	return false


func build(parent: Node3D, ground: Callable) -> void:
	for spot: Vector2 in UPDRAFT_SITES:
		var site: Vector2 = spot * IslandBuilder.WORLD_SCALE
		var root: Node3D = Node3D.new()
		root.name = "Updraft%d" % updrafts.size()
		root.position = Vector3(site.x, float(ground.call(site.x, site.y)), site.y)
		parent.add_child(root)

		var column: MeshInstance3D = MeshInstance3D.new()
		var tube: CylinderMesh = CylinderMesh.new()
		tube.top_radius = UPDRAFT_RADIUS * 1.15
		tube.bottom_radius = UPDRAFT_RADIUS * 0.7
		tube.height = CEILING
		tube.radial_segments = 24
		tube.rings = 6
		tube.cap_top = false
		tube.cap_bottom = false
		column.mesh = tube
		column.position.y = CEILING * 0.5
		column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = UPDRAFT_SHADER
		mat.set_shader_parameter("ground_noise", AssetLib.texture(ShoreKit.NOISE))
		# Drawn after the sea, which would otherwise hide it.
		mat.render_priority = 2
		column.material_override = mat
		root.add_child(column)

		var pollen: MeshInstance3D = MeshInstance3D.new()
		var drop: SphereMesh = SphereMesh.new()
		drop.radius = 0.26
		drop.height = 0.60
		drop.radial_segments = 16
		drop.rings = 8
		pollen.mesh = drop
		pollen.position.y = POLLEN_HEIGHT
		pollen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var glow: StandardMaterial3D = StandardMaterial3D.new()
		glow.albedo_color = Color(1.0, 0.78, 0.34)
		glow.emission_enabled = true
		glow.emission = Color(1.0, 0.66, 0.22)
		glow.emission_energy_multiplier = 0.55
		glow.rim_enabled = true
		glow.rim = 0.8
		pollen.material_override = glow
		# A soft halo makes it read as light instead of a pale disc.
		var halo: MeshInstance3D = MeshInstance3D.new()
		halo.mesh = QuadMesh.new()
		(halo.mesh as QuadMesh).size = Vector2(2.6, 2.6)
		halo.material_override = LookKit.make_glow_sprite(Color(1.0, 0.72, 0.30, 0.55), true)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pollen.add_child(halo)
		root.add_child(pollen)
		updrafts.append({"pos": root.position, "pollen": pollen, "cooldown": 0.0})


## Moves the pollen and returns the place of the one that was just collected, or null.
func collect(delta: float, time: float, player_pos: Vector3) -> Variant:
	var found: Variant = null
	for u: Dictionary in updrafts:
		var pollen: MeshInstance3D = u["pollen"]
		u["cooldown"] = maxf(0.0, float(u["cooldown"]) - delta)
		pollen.visible = float(u["cooldown"]) <= 0.0
		if not pollen.visible:
			continue
		pollen.position.y = POLLEN_HEIGHT + sin(time * 1.7 + float((u["pos"] as Vector3).x)) * 0.3
		var at: Vector3 = (u["pos"] as Vector3) + pollen.position
		if at.distance_to(player_pos + Vector3(0.0, 0.8, 0.0)) < 2.3:
			u["cooldown"] = POLLEN_RESPAWN
			found = at
	return found
