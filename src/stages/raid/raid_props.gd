class_name RaidProps
extends RefCounted
## Ground and buildings of a village under attack. World metres, the field is centred on the origin.

const TribalProps: GDScript = preload("res://src/stages/tribal/tribal_props.gd")
const MeshFuse: GDScript = preload("res://src/visual/mesh_fuse.gd")
const HALF: float = float(RaidBattle.GRID) * 0.5
const WATER_LEVEL: float = 0.04
const SAND_TOP: float = 0.34
const GROUND: float = 0.72
const WOOD: Color = Color(0.56, 0.36, 0.19)
const BARK: Color = Color(0.40, 0.25, 0.14)

static var _soot: StandardMaterial3D = null


static func world(pos: Vector2i) -> Vector3:
	var at: Vector2 = Vector2(pos) / float(RaidBattle.CELL) - Vector2.ONE * HALF
	return Vector3(at.x, height(at.x, at.y), at.y)


static func height(x: float, z: float) -> float:
	# A square with round corners, flat where the fight is, then a beach.
	var r: float = pow(pow(absf(x), 5.0) + pow(absf(z), 5.0), 0.2)
	var land: float = 1.0 - smoothstep(19.5, 27.5, r + sin(x * 0.31) * 0.8 + cos(z * 0.27 + 1.0) * 0.8)
	var bumps: float = (sin(x * 0.42 + 0.7) * cos(z * 0.37) + sin((x + z) * 0.23)) * 0.09
	return lerpf(-1.8, GROUND + bumps, land)


static func build_ground(village: Dictionary) -> Node3D:
	var root: Node3D = Node3D.new()
	var spots: Array[Vector3] = []
	for item: Array in village["items"]:
		if item[0] != "fence":
			var half: float = float(RaidBattle.BUILDINGS[item[0]]["size"]) * 0.5
			spots.append(Vector3(float(item[1]) + half - HALF, float(item[2]) + half - HALF, half))
	var cover: Callable = func(x: float, z: float, h: float) -> Color:
		var col: Color = Color(0.36, 0.55, 0.20).lerp(Color(0.44, 0.53, 0.22), clampf(sin(x * 0.3) * cos(z * 0.24), 0.0, 1.0))
		var keep: float = 1.0
		var here: Vector2 = Vector2(x, z)
		for s: Vector3 in spots:
			var to: Vector2 = Vector2(s.x, s.y)
			keep *= smoothstep(s.z + 0.2, s.z + 1.5, here.distance_to(to))
			# Feet have worn a way from every door to the fire.
			keep *= smoothstep(0.3, 1.1, here.distance_to(Geometry2D.get_closest_point_to_segment(here, to, Vector2.ZERO)))
		col.a = keep if h > SAND_TOP * 0.6 else 0.0
		return col
	var maps: Dictionary = await ShoreKit.bake(height, cover, 64.0, WATER_LEVEL)
	FloraKit.set_night(0.0)
	FloraKit.set_water_level(WATER_LEVEL)

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps: int = 64
	for iz: int in range(steps + 1):
		for ix: int in range(steps + 1):
			var x: float = (float(ix) / float(steps) - 0.5) * 64.0
			var z: float = (float(iz) / float(steps) - 0.5) * 64.0
			st.set_color(Color(0.70, 0.96, 0.66))
			var y: float = height(x, z)
			# The outer row reaches far out, otherwise the sea changes colour where the ground ends.
			if ix == 0 or iz == 0 or ix == steps or iz == steps:
				x *= 12.0
				z *= 12.0
			st.add_vertex(Vector3(x, y, z))
	for iz: int in range(steps):
		for ix: int in range(steps):
			var a: int = iz * (steps + 1) + ix
			for i: int in [a, a + 1, a + steps + 2, a, a + steps + 2, a + steps + 1]:
				st.add_index(i)
	st.generate_normals()
	var land: MeshInstance3D = MeshInstance3D.new()
	land.mesh = st.commit()
	land.material_override = LookKit.make_terrain_material(WATER_LEVEL, SAND_TOP, maps)
	root.add_child(land)
	await StageBreath.pause()
	# Short grass, so that the fighters stay in sight.
	ShoreKit.build_meadow(land, maps, 28.0, SAND_TOP, 0.45)
	await StageBreath.pause()
	root.add_child(ShoreKit.build_sea(maps, 28.0))
	await StageBreath.pause()
	ShoreKit.build_islets(root, WATER_LEVEL)
	await StageBreath.pause()

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(village.get("looks", 1))
	for i: int in range(26):
		var ang: float = (float(i) + rng.randf_range(-0.35, 0.35)) * TAU / 26.0
		var out: float = rng.randf_range(20.5, 23.5)
		var at: Vector2 = Vector2(cos(ang), sin(ang)) * out
		at *= out / pow(pow(absf(at.x), 5.0) + pow(absf(at.y), 5.0), 0.2)
		var plant: MeshInstance3D
		match rng.randi_range(0, 4):
			0, 1:
				plant = FloraKit.make_palm(rng.randi_range(0, 2), rng.randf_range(0.7, 1.0))
			2:
				plant = FloraKit.make_rock(rng.randi_range(0, 2), rng.randf_range(0.8, 1.5))
			3:
				plant = FloraKit.make_berry_bush(rng.randi_range(0, 2), rng.randf_range(0.9, 1.3))
			_:
				plant = FloraKit.make_tree(rng.randi_range(0, 2), rng.randf_range(0.6, 0.85))
		# Nothing tall between the camera and the village.
		if at.y > 12.0 and absf(at.x) < 20.0:
			plant.free()
			plant = FloraKit.make_flowers(rng.randi_range(0, 2), 1.2)
		plant.position = Vector3(at.x, height(at.x, at.y) - 0.05, at.y)
		plant.rotation.y = rng.randf() * TAU
		root.add_child(plant)
		await StageBreath.pause()
	return root


static func build(kind: String, color: Color, along: bool = false) -> Node3D:
	var root: Node3D = Node3D.new()
	match kind:
		"fire":
			var fire: Dictionary = TribalProps.build_campfire(1.25, 1.75, 10.0)
			root.add_child(fire["root"] as Node3D)
			var banner: Node3D = TribalProps.build_tribal_banner(color, 0.95)
			banner.position = Vector3(1.1, 0.0, -1.1)
			root.add_child(banner)
		"hut":
			root.add_child(TribalProps.build_hut(color, 1.7, "rival"))
		"store":
			root.add_child(TribalProps.build_food_pile())
			root.scale = Vector3.ONE * 0.95
		"tower":
			_tower(root, color)
		"sling":
			_sling(root, color)
		"drum":
			_drum(root, color)
		"fence":
			_fence(root, color)
			if along:
				root.rotation.y = PI * 0.5
	return root


static func rubble() -> Node3D:
	var root: Node3D = Node3D.new()
	var beams: Node3D = Node3D.new()
	root.add_child(beams)
	var coal: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.24, 0.18, 0.15), 0.95, 0.0)
	var wood: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.44, 0.29, 0.17), 0.9, 0.0)
	var stone: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.60, 0.56, 0.50), 0.9, 0.0)
	for i: int in range(9):
		var ang: float = float(i) * 2.4
		var beam: MeshInstance3D = PartMeshFactory._cylinder(0.07, 0.6 + 0.14 * float(i % 3), wood if i % 3 != 0 else coal)
		beam.position = Vector3(cos(ang), 0.0, sin(ang)) * (0.18 + 0.045 * float(i)) + Vector3.UP * (0.12 + 0.07 * float(i % 3))
		beam.rotation = Vector3(PI * 0.5 + 0.3 * float(i % 3 - 1), ang * 1.7, 0.0)
		beams.add_child(beam)
		var lump: MeshInstance3D = PartMeshFactory._sphere(0.09 + 0.03 * float(i % 3), stone if i % 2 == 0 else coal)
		lump.scale.y = 0.65
		lump.position = Vector3(cos(ang + 1.1), 0.05, sin(ang + 1.1)) * (0.45 + 0.05 * float(i % 4))
		beams.add_child(lump)
	MeshFuse.fuse_model(beams, "raid_rubble")
	# Soot that fades out into the grass.
	if _soot == null:
		var fade: Gradient = Gradient.new()
		fade.set_color(0, Color(0.13, 0.09, 0.07, 0.85))
		fade.set_color(1, Color(0.13, 0.09, 0.07, 0.0))
		fade.add_point(0.45, Color(0.13, 0.09, 0.07, 0.62))
		var spot: GradientTexture2D = GradientTexture2D.new()
		spot.gradient = fade
		spot.fill = GradientTexture2D.FILL_RADIAL
		spot.fill_from = Vector2(0.5, 0.5)
		spot.fill_to = Vector2(1.0, 0.5)
		spot.width = 64
		spot.height = 64
		_soot = StandardMaterial3D.new()
		_soot.albedo_texture = spot
		_soot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_soot.roughness = 1.0
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(2.5, 2.5)
	ground.mesh = plane
	ground.material_override = _soot
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.position.y = 0.07
	root.add_child(ground)
	return root


static func missile(kind: String) -> Node3D:
	var root: Node3D = Node3D.new()
	match kind:
		"stone":
			var stone: MeshInstance3D = PartMeshFactory._sphere(0.24, PartMeshFactory.make_solid_material(Color(0.52, 0.50, 0.48), 0.9, 0.0))
			root.add_child(stone)
		"torch":
			var flame: MeshInstance3D = PartMeshFactory._sphere(0.16, PartMeshFactory.make_solid_material(Color(1.0, 0.62, 0.16), 0.4, 0.0, Color(1.0, 0.45, 0.08)))
			root.add_child(flame)
		_:
			var shaft: MeshInstance3D = PartMeshFactory._cylinder(0.035, 0.9, PartMeshFactory.make_solid_material(WOOD, 0.8, 0.0))
			shaft.rotation.x = PI * 0.5
			root.add_child(shaft)
			var tip: MeshInstance3D = PartMeshFactory._cone(0.08, 0.22, PartMeshFactory.make_solid_material(Color(0.86, 0.88, 0.92), 0.4, 0.2))
			tip.rotation.x = PI * 0.5
			tip.position.z = 0.55
			root.add_child(tip)
	return root


## Where the guard stands on a building, or INF for buildings without one.
static func guard_place(kind: String) -> Vector3:
	match kind:
		"tower":
			return Vector3(0.0, 2.12, 0.0)
		"sling":
			return Vector3(0.0, 0.0, -0.95)
		"drum":
			return Vector3(0.0, 0.0, -0.95)
	return Vector3.INF


static func _tower(root: Node3D, color: Color) -> void:
	var wood: StandardMaterial3D = PartMeshFactory.make_solid_material(WOOD, 0.82, 0.0)
	var bark: StandardMaterial3D = PartMeshFactory.make_solid_material(BARK, 0.88, 0.0)
	var cloth: StandardMaterial3D = PartMeshFactory.make_solid_material(color, 0.75, 0.0)
	for i: int in range(4):
		var side: Vector3 = Vector3(1.0 if i < 2 else -1.0, 0.0, 1.0 if i % 2 == 0 else -1.0)
		var leg: MeshInstance3D = PartMeshFactory._cylinder(0.10, 2.2, bark)
		leg.position = Vector3(side.x * 0.68, 1.02, side.z * 0.68)
		leg.rotation = Vector3(-side.z * 0.13, 0.0, side.x * 0.13)
		root.add_child(leg)
		var post: MeshInstance3D = PartMeshFactory._cylinder(0.055, 0.62, wood)
		post.position = Vector3(side.x * 0.62, 2.38, side.z * 0.62)
		root.add_child(post)
	var floor_disc: MeshInstance3D = PartMeshFactory._cylinder(0.92, 0.14, wood)
	floor_disc.position.y = 2.05
	root.add_child(floor_disc)
	for i: int in range(4):
		var rail: MeshInstance3D = PartMeshFactory._box(Vector3(1.32, 0.16, 0.07), cloth if i % 2 == 0 else wood)
		var ang: float = float(i) * PI * 0.5
		rail.position = Vector3(sin(ang) * 0.64, 2.48, cos(ang) * 0.64)
		rail.rotation.y = ang
		root.add_child(rail)
		var brace: MeshInstance3D = PartMeshFactory._cylinder(0.05, 1.75, wood)
		brace.position = Vector3(sin(ang) * 0.74, 1.0, cos(ang) * 0.74)
		brace.rotation = Vector3(0.0, ang, 0.9)
		root.add_child(brace)
	MeshFuse.fuse_model(root, "raid_tower_" + color.to_html())


static func _sling(root: Node3D, color: Color) -> void:
	var wood: StandardMaterial3D = PartMeshFactory.make_solid_material(WOOD, 0.82, 0.0)
	var bark: StandardMaterial3D = PartMeshFactory.make_solid_material(BARK, 0.88, 0.0)
	var cloth: StandardMaterial3D = PartMeshFactory.make_solid_material(color, 0.75, 0.0)
	var stone: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.52, 0.50, 0.48), 0.9, 0.0)
	for x: float in [-0.5, 0.5]:
		var beam: MeshInstance3D = PartMeshFactory._cylinder(0.11, 1.7, bark)
		beam.rotation.x = PI * 0.5
		beam.position = Vector3(x, 0.14, 0.1)
		root.add_child(beam)
		var post: MeshInstance3D = PartMeshFactory._cylinder(0.09, 1.15, bark)
		post.position = Vector3(x, 0.66, 0.25)
		root.add_child(post)
	var axle: MeshInstance3D = PartMeshFactory._cylinder(0.08, 1.25, cloth)
	axle.rotation.z = PI * 0.5
	axle.position = Vector3(0.0, 1.12, 0.25)
	root.add_child(axle)
	var arm: MeshInstance3D = PartMeshFactory._cylinder(0.075, 2.0, wood)
	arm.rotation.x = -0.95
	arm.position = Vector3(0.0, 1.2, -0.05)
	root.add_child(arm)
	var cup: MeshInstance3D = PartMeshFactory._sphere(0.26, cloth)
	cup.scale.y = 0.55
	cup.position = Vector3(0.0, 0.62, -0.84)
	root.add_child(cup)
	for i: int in range(4):
		var ball: MeshInstance3D = PartMeshFactory._sphere(0.2, stone)
		ball.position = Vector3(0.85 + 0.1 * float(i % 2), 0.16 + (0.28 if i == 3 else 0.0), -0.35 + 0.34 * float(i % 3))
		root.add_child(ball)
	MeshFuse.fuse_model(root, "raid_sling_" + color.to_html())


static func _drum(root: Node3D, color: Color) -> void:
	var body: StandardMaterial3D = PartMeshFactory.make_solid_material(color, 0.6, 0.0)
	var bark: StandardMaterial3D = PartMeshFactory.make_solid_material(BARK, 0.88, 0.0)
	var skin: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.96, 0.89, 0.74), 0.7, 0.0)
	var barrel: MeshInstance3D = PartMeshFactory._cylinder(0.78, 0.95, body)
	barrel.position.y = 0.6
	root.add_child(barrel)
	for y: float in [0.2, 1.02]:
		var hoop: MeshInstance3D = PartMeshFactory._cylinder(0.84, 0.13, bark)
		hoop.position.y = y
		root.add_child(hoop)
	var top: MeshInstance3D = PartMeshFactory._cylinder(0.74, 0.08, skin)
	top.position.y = 1.08
	root.add_child(top)
	for i: int in range(8):
		var ang: float = float(i) * TAU / 8.0
		var cord: MeshInstance3D = PartMeshFactory._cylinder(0.03, 0.8, skin)
		cord.position = Vector3(cos(ang) * 0.8, 0.6, sin(ang) * 0.8)
		cord.rotation.y = -ang
		cord.rotation.x = 0.25 if i % 2 == 0 else -0.25
		root.add_child(cord)
	MeshFuse.fuse_model(root, "raid_drum_" + color.to_html())


static func _fence(root: Node3D, color: Color) -> void:
	var bark: StandardMaterial3D = PartMeshFactory.make_solid_material(BARK.lightened(0.08), 0.88, 0.0)
	var cut: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.82, 0.62, 0.38), 0.8, 0.0)
	var rope: StandardMaterial3D = PartMeshFactory.make_solid_material(color, 0.8, 0.0)
	for i: int in range(3):
		var tall: float = [1.05, 1.2, 1.0][i]
		var x: float = (float(i) - 1.0) * 0.335
		var stake: MeshInstance3D = PartMeshFactory._cylinder(0.155, tall, bark)
		stake.position = Vector3(x, tall * 0.5, 0.03 * float(i % 2))
		root.add_child(stake)
		var tip: MeshInstance3D = PartMeshFactory._cone(0.155, 0.26, cut)
		tip.position = Vector3(x, tall + 0.13, 0.03 * float(i % 2))
		root.add_child(tip)
	var band: MeshInstance3D = PartMeshFactory._box(Vector3(1.0, 0.11, 0.37), rope)
	band.position.y = 0.68
	root.add_child(band)
	MeshFuse.fuse_model(root, "raid_fence_" + color.to_html())
