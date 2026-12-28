class_name Wonders
extends RefCounted

## Landmarks of the archipelago. Each one is seen from far away, rewards the first visit and is
## a place to rest and to travel back to afterwards.

const FIND_RANGE: float = 17.0
const DNA: int = 45

const LIST: Array[Dictionary] = [
	{"id": "urbaum", "name": "Der Urbaum", "at": Vector2(-660, -800), "make": "giant", "size": 3.0},
	{"id": "bogen", "name": "Der Himmelsbogen", "at": Vector2(300, -500), "make": "arch", "size": 7.0},
	{"id": "glutkrone", "name": "Die Glutkrone", "at": Vector2(600, -1480), "make": "ember", "size": 4.2},
	{"id": "dom", "name": "Der Kristalldom", "at": Vector2(-520, -1690), "make": "crystal", "size": 11.0},
	{"id": "gipfel", "name": "Das Dach der Welt", "at": Vector2(-70, -1290), "make": "stones", "size": 5.0},
	{"id": "skelett", "name": "Der Alte im Canyon", "at": Vector2(660, -880), "make": "fossil", "size": 8.0},
	{"id": "glimmer", "name": "Der Glimmerhut", "at": Vector2(-420, -450), "make": "cap", "size": 5.0},
	{"id": "nordkap", "name": "Die Steine am Nordkap", "at": Vector2(60, -2180), "make": "stones", "size": 4.0},
	{"id": "pilzkoenig", "name": "Der Pilzkönig", "at": Vector2(900, 190), "make": "cap", "size": 9.0},
	{"id": "atoll", "name": "Das Herz des Atolls", "at": Vector2(-945, 120), "make": "arch", "size": 4.5},
	{"id": "schirm", "name": "Der Goldschirm", "at": Vector2(1390, -780), "make": "acacia", "size": 3.6},
	{"id": "eisdorn", "name": "Der Eisdorn", "at": Vector2(1260, -2260), "make": "crystal", "size": 12.0},
	{"id": "knochen", "name": "Die Knocheninsel", "at": Vector2(-1200, -2270), "make": "fossil", "size": 12.0},
	{"id": "jade", "name": "Der Jadewächter", "at": Vector2(-1400, -1010), "make": "giant", "size": 2.4},
]

## Ground position of every landmark, on dry and fairly level ground near its place on the map.
static var _spots: Array[Vector3] = []


static func spots() -> Array[Vector3]:
	if _spots.is_empty():
		for w: Dictionary in LIST:
			_spots.append(_find(w["at"] as Vector2))
	return _spots


static func _find(near: Vector2) -> Vector3:
	var best: Vector2 = near
	var best_cost: float = INF
	for i: int in range(260):
		var p: Vector2 = near + Vector2.from_angle(float(i) * 2.39996) * sqrt(float(i)) * 5.0
		var h: float = Continent.height(p.x, p.y)
		if h < 1.4:
			continue
		var rough: float = 0.0
		for k: int in range(6):
			var q: Vector2 = p + Vector2.from_angle(float(k) * TAU / 6.0) * 7.0
			rough = maxf(rough, absf(Continent.height(q.x, q.y) - h))
		var cost: float = rough + p.distance_to(near) * 0.03
		if cost < best_cost:
			best_cost = cost
			best = p
	return Vector3(best.x, Continent.height(best.x, best.y), best.y)


## x, z and radius where the scattered plants leave room.
static func clearings() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for s: Vector3 in spots():
		out.append(Vector3(s.x, s.z, 15.0))
	return out


static func build(parent: Node3D, solids: Array[Vector4]) -> void:
	build_volcano(parent)
	await StageBreath.pause()
	for i: int in range(LIST.size()):
		await StageBreath.pause()
		var w: Dictionary = LIST[i]
		var at: Vector3 = spots()[i]
		var root: Node3D = Node3D.new()
		root.name = "Wonder_%s" % w["id"]
		root.position = at
		root.rotation.y = float(i) * 1.7
		parent.add_child(root)
		var s: float = float(w["size"])
		match str(w["make"]):
			"giant":
				_plant(root, WildKit.Kind.GIANT, i, s)
				solids.append(Vector4(at.x, at.z, 0.9 * s, at.y + 13.0 * s))
			"acacia":
				_plant(root, WildKit.Kind.ACACIA, i, s)
				solids.append(Vector4(at.x, at.z, 0.3 * s, at.y + 4.0 * s))
			"ember":
				_plant(root, WildKit.Kind.EMBER, i, s)
				solids.append(Vector4(at.x, at.z, 0.36 * s, at.y + 4.0 * s))
			"cap":
				root.add_child(FloraKit.make_mushroom(i, s))
				solids.append(Vector4(at.x, at.z, 0.30 * s, at.y + 1.8 * s))
				for k: int in range(6):
					var a: float = float(k) * 1.05
					var small: MeshInstance3D = FloraKit.make_mushroom(i + k, s * (0.18 + 0.05 * float(k % 3)))
					small.position = _on_ground(root, Vector2.from_angle(a) * s * (0.9 + 0.15 * float(k % 2)))
					root.add_child(small)
			"arch":
				root.add_child(FloraKit.make_arch(i, s))
			"crystal":
				root.add_child(FloraKit.make_crystals(i % 3, s))
				solids.append(Vector4(at.x, at.z, 0.62 * s, at.y + 1.4 * s))
				for k: int in range(5):
					var c: MeshInstance3D = FloraKit.make_crystals(k, s * 0.24)
					c.position = _on_ground(root, Vector2.from_angle(float(k) * 1.26 + 0.4) * s * 1.25)
					root.add_child(c)
			"fossil":
				var bones: MeshInstance3D = FloraKit.make_fossil(i, s)
				bones.position.y = -0.03 * s
				root.add_child(bones)
			_:
				for k: int in range(7):
					var stone: MeshInstance3D = FloraKit.make_rock(k, 1.0)
					var p: Vector2 = Vector2.from_angle(float(k) * TAU / 7.0) * s * 1.7
					stone.position = _on_ground(root, p) + Vector3(0.0, s * 0.35, 0.0)
					stone.scale = Vector3(0.26, 1.05 + 0.25 * float(k % 3), 0.30) * s
					stone.rotation.y = float(k) * TAU / 7.0
					root.add_child(stone)
					var far: Vector3 = root.transform * stone.position
					solids.append(Vector4(far.x, far.z, 0.30 * s, far.y + s))


## Lava lake and smoke of the volcano, a sign that can be read from every coast.
static func build_volcano(parent: Node3D) -> void:
	var at: Vector3 = Vector3(600.0, 0.0, -1560.0)
	at.y = Continent.height(at.x, at.z)
	var lake: MeshInstance3D = MeshInstance3D.new()
	lake.name = "LavaLake"
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = 31.0
	disc.bottom_radius = 31.0
	disc.height = 0.2
	disc.radial_segments = 40
	lake.mesh = disc
	var hot: StandardMaterial3D = StandardMaterial3D.new()
	hot.albedo_color = Color(0.02, 0.01, 0.01)
	hot.emission_enabled = true
	hot.emission = Color(1.0, 0.42, 0.05)
	hot.emission_energy_multiplier = 1.7
	hot.emission_texture = AssetLib.texture(ShoreKit.NOISE)
	hot.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	hot.uv1_triplanar = true
	hot.uv1_world_triplanar = true
	hot.uv1_scale = Vector3.ONE * 0.06
	lake.material_override = hot
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lake.position = at + Vector3(0.0, 15.0, 0.0)
	parent.add_child(lake)
	var smoke: CPUParticles3D = CPUParticles3D.new()
	smoke.name = "VolcanoSmoke"
	smoke.amount = 34
	smoke.lifetime = 26.0
	smoke.preprocess = 26.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 12.0
	smoke.direction = Vector3(0.35, 1.0, 0.1)
	smoke.spread = 9.0
	smoke.gravity = Vector3(0.28, 0.0, 0.08)
	smoke.initial_velocity_min = 6.0
	smoke.initial_velocity_max = 8.5
	smoke.angle_max = 360.0
	var grow: Curve = Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 3.0))
	smoke.scale_amount_curve = grow
	var fade: Gradient = Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.08, 0.5, 1.0])
	fade.colors = PackedColorArray([Color(0.62, 0.30, 0.18, 0.0), Color(0.42, 0.32, 0.30, 0.8), Color(0.50, 0.48, 0.50, 0.5), Color(0.72, 0.74, 0.78, 0.0)])
	smoke.color_ramp = fade
	var puff: QuadMesh = QuadMesh.new()
	puff.size = Vector2.ONE * 46.0
	var mat: StandardMaterial3D = LookKit.make_glow_sprite(Color(1.0, 1.0, 1.0, 0.9), false)
	mat.vertex_color_use_as_albedo = true
	puff.material = mat
	smoke.mesh = puff
	smoke.position = at + Vector3(0.0, 14.0, 0.0)
	parent.add_child(smoke)


static func _on_ground(root: Node3D, p: Vector2) -> Vector3:
	var far: Vector3 = root.transform * Vector3(p.x, 0.0, p.y)
	return Vector3(p.x, Continent.height(far.x, far.z) - root.position.y - 0.1, p.y)


static func _plant(root: Node3D, kind: int, variant: int, s: float) -> void:
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.mesh = WildKit.mesh(kind, variant, 0)
	inst.material_override = WildKit.material(kind)
	inst.scale = Vector3.ONE * s
	inst.position.y = -0.15 * s
	root.add_child(inst)
