class_name CivFinds
extends RefCounted

## Wrecks, temples, bones and fallen machines on the islands. A unit digs them out, and the order it
## was given decides what they bring: weapons for coming attacks, Lumen, or awe for coming missionaries.

const CivGlobeNav = preload("res://src/stages/civ/civ_globe_nav.gd")
const MeshFuse = preload("res://src/visual/mesh_fuse.gd")

## Each kind suits one order best. "tone" colours the find, "told" is read once it is dug out.
const KINDS: Dictionary = {
	"wreck": {"name": "Altes Wrack", "good": "economic", "icon": "gold", "hint": "Der Laderaum ist noch verschlossen.", "told": "Unter Deck lagen Amphoren voller Perlen."},
	"temple": {"name": "Stiller Tempel", "good": "religious", "icon": "charm", "hint": "Aus dem Stein klingt ein leises Summen.", "told": "Die Zeichen erzählen vom ersten Gloop."},
	"bones": {"name": "Riesenknochen", "good": "", "icon": "fossil", "hint": "Was hier lag, war größer als jede Hütte.", "told": "Die Rippen gehören einem Tier, das niemand kennt."},
	"machine": {"name": "Himmelsmaschine", "good": "military", "icon": "ufo", "hint": "Sie ist vom Himmel gefallen und noch warm.", "told": "Ihr Antrieb surrt noch. Woher kam sie?"},
}
## Dry, level spots on islands all around the globe, two of them in sight from the capital.
const PLACES: Array[Array] = [
	["wreck", Vector3(0.318, -0.467, 0.825)],
	["temple", Vector3(0.247, 0.711, 0.658)],
	["machine", Vector3(0.928, 0.373, -0.009)],
	["bones", Vector3(-0.936, 0.210, -0.283)],
	["wreck", Vector3(0.818, 0.333, -0.470)],
	["temple", Vector3(-0.498, 0.704, -0.506)],
	["machine", Vector3(-0.039, 0.156, -0.987)],
	["bones", Vector3(0.320, -0.865, -0.388)],
]
const SIZE: float = 1.45
const LUMEN: int = 1500
const STRONGER: float = 1.6
## How many units a find strengthens, by how well the order suits it.
const USES: Array[int] = [2, 3, 4]
const REST: Color = Color(1.0, 0.82, 0.36)

var places: Array[Dictionary] = []
var boost: Dictionary = {"military": 0, "religious": 0}


func build(globe: Node3D) -> void:
	for i: int in range(PLACES.size()):
		var kind: String = PLACES[i][0]
		var n: Vector3 = (PLACES[i][1] as Vector3).normalized()
		var holder: Node3D = Node3D.new()
		holder.name = "Find%d" % i
		globe.add_child(holder)
		holder.position = n * CivGlobeNav.surface_radius_at(n)
		var side: Vector3 = (Vector3.RIGHT if absf(n.y) > 0.92 else Vector3.UP).cross(n).normalized()
		holder.basis = Basis(side, n, side.cross(n)).scaled_local(Vector3.ONE * SIZE)
		holder.add_child(_model(kind))
		var glow: MeshInstance3D = _glint()
		holder.add_child(glow)
		places.append({"index": i, "kind": kind, "name": KINDS[kind]["name"], "normal": n, "node": holder, "glow": glow, "owner": "", "seen": false})


static func _model(kind: String) -> Node3D:
	var root: Node3D = Node3D.new()
	match kind:
		"wreck":
			var boat: Node3D = _piece("wood_boat", 0.36, Color(1.6, 1.45, 1.3))
			boat.position = Vector3(0.0, 0.02, 0.0)
			boat.rotation = Vector3(-0.16, 0.5, 0.42)
			root.add_child(boat)
			# The broken mast with a rest of its sail.
			var wood: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.40, 0.27, 0.18), 0.9, 0.0)
			var mast: MeshInstance3D = _shape(CylinderMesh.new(), wood)
			(mast.mesh as CylinderMesh).top_radius = 0.016
			(mast.mesh as CylinderMesh).bottom_radius = 0.026
			(mast.mesh as CylinderMesh).height = 0.62
			(mast.mesh as CylinderMesh).radial_segments = 8
			mast.position = Vector3(-0.08, 0.34, 0.02)
			mast.rotation = Vector3(-0.10, 0.0, 0.34)
			root.add_child(mast)
			var cloth: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.86, 0.80, 0.66), 0.95, 0.0)
			cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
			var sail: MeshInstance3D = _shape(PrismMesh.new(), cloth)
			(sail.mesh as PrismMesh).size = Vector3(0.34, 0.36, 0.02)
			(sail.mesh as PrismMesh).left_to_right = 0.1
			sail.position = Vector3(0.02, 0.42, 0.03)
			sail.rotation = Vector3(-0.10, 0.25, 0.34)
			root.add_child(sail)
		"temple":
			var stone: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.70, 0.65, 0.53), 0.95, 0.0)
			var steps: Array[Vector3] = [Vector3(0.48, 0.10, -0.01), Vector3(0.41, 0.06, 0.07), Vector3(0.17, 0.08, 0.12)]
			for one: Vector3 in steps:
				root.add_child(_drum(one.x, one.y, 24, Vector3(0.0, one.z, 0.0), stone))
			for i: int in range(8):
				var turn: float = TAU * float(i) / 8.0
				var tall: float = [0.42, 0.42, 0.20, 0.42, 0.10, 0.42, 0.42, 0.28][i]
				var foot: Vector3 = Vector3(cos(turn), 0.0, sin(turn)) * 0.34
				root.add_child(_drum(0.040, tall, 10, foot + Vector3(0.0, 0.12 + tall * 0.5, 0.0), stone))
				if tall > 0.4:
					root.add_child(_drum(0.056, 0.04, 10, foot + Vector3(0.0, 0.13 + tall, 0.0), stone))
			# Two columns still carry their beam, another one lies on the steps.
			for start: float in [0.0, 5.0]:
				var beam: MeshInstance3D = _shape(BoxMesh.new(), stone)
				(beam.mesh as BoxMesh).size = Vector3(0.075, 0.055, 0.34)
				var middle: float = TAU * (start + 0.5) / 8.0
				beam.position = Vector3(cos(middle) * 0.315, 0.595, sin(middle) * 0.315)
				beam.rotation.y = -middle
				root.add_child(beam)
			var fallen: MeshInstance3D = _drum(0.040, 0.34, 10, Vector3(-0.30, 0.14, 0.36), stone)
			fallen.rotation = Vector3(PI * 0.5, 0.9, 0.0)
			root.add_child(fallen)
			var core: MeshInstance3D = _shape(SphereMesh.new(), PartMeshFactory.make_solid_material(Color(0.20, 0.72, 0.60), 0.25, 0.0, Color(0.14, 0.62, 0.48)))
			(core.mesh as SphereMesh).radius = 0.10
			(core.mesh as SphereMesh).height = 0.30
			core.position.y = 0.33
			root.add_child(core)
			MeshFuse.fuse_model(root, "find_temple")
		"bones":
			var ribs: Node3D = _piece("fossil_ribcage", 0.25)
			ribs.position.y = -0.03
			ribs.rotation = Vector3(0.0, 0.7, 0.12)
			root.add_child(ribs)
		_:
			# Half stuck in the ground, with the furrow it ploughed behind it.
			var earth: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.36, 0.25, 0.16), 1.0, 0.0)
			root.add_child(_blob(Vector3(0.40, 0.050, 0.34), Vector3(0.02, 0.0, 0.0), earth))
			root.add_child(_blob(Vector3(0.36, 0.030, 0.15), Vector3(0.40, 0.0, 0.0), earth))
			var hull: Node3D = Node3D.new()
			hull.position = Vector3(-0.04, 0.16, 0.0)
			hull.rotation = Vector3(0.30, 0.0, 0.50)
			root.add_child(hull)
			var copper: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.86, 0.50, 0.28), 0.38, 0.35)
			var dark: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.32, 0.26, 0.34), 0.5, 0.3)
			hull.add_child(_blob(Vector3(0.36, 0.13, 0.36), Vector3.ZERO, copper))
			hull.add_child(_drum(0.37, 0.035, 28, Vector3.ZERO, dark))
			hull.add_child(_blob(Vector3(0.16, 0.17, 0.16), Vector3(0.0, 0.08, 0.0), PartMeshFactory.make_solid_material(Color(0.36, 0.86, 0.88), 0.12, 0.0, Color(0.10, 0.46, 0.50))))
			for i: int in range(3):
				var turn: float = TAU * float(i) / 3.0 + 0.4
				var fin: MeshInstance3D = _shape(PrismMesh.new(), copper if i > 0 else dark)
				(fin.mesh as PrismMesh).size = Vector3(0.24, 0.26, 0.035)
				(fin.mesh as PrismMesh).left_to_right = 0.9
				if i < 2:
					fin.position = Vector3(cos(turn) * 0.32, 0.12, sin(turn) * 0.32)
					fin.rotation.y = -turn
					hull.add_child(fin)
				else: # This one broke off.
					fin.position = Vector3(0.46, 0.05, -0.24)
					fin.rotation = Vector3(-1.35, 0.6, 0.0)
					root.add_child(fin)
			MeshFuse.fuse_model(root, "find_machine")
	return root


static func _drum(radius: float, height: float, sides: int, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 1.08
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	var out: MeshInstance3D = _shape(mesh, mat)
	out.position = at
	return out


static func _blob(half: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 24
	ball.rings = 12
	var out: MeshInstance3D = _shape(ball, mat)
	out.scale = half
	out.position = at
	return out


static func _piece(model: String, size: float, tint: Color = Color.WHITE) -> Node3D:
	var node: Node3D = AssetLib.spawn_model(model, size, tint)
	MeshFuse.fuse_model(node, "find_" + model)
	return node


static func _shape(mesh: PrimitiveMesh, mat: Material) -> MeshInstance3D:
	var out: MeshInstance3D = MeshInstance3D.new()
	out.mesh = mesh
	out.material_override = mat
	return out


## A four-pointed sparkle above everything still waiting to be dug out.
static func _glint() -> MeshInstance3D:
	var img: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y: int in range(64):
		for x: int in range(64):
			var at: Vector2 = Vector2(float(x) - 31.5, float(y) - 31.5) / 31.5
			var star: float = clampf(1.0 - pow(absf(at.x), 0.55) - pow(absf(at.y), 0.55), 0.0, 1.0) * 2.4
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(star + maxf(0.0, 0.5 - at.length()) * 0.6, 0.0, 1.0)))
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.albedo_color = Color(1.0, 0.90, 0.55)
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * 0.62
	var out: MeshInstance3D = _shape(quad, mat)
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## `up` is the upper side of the screen, there the sparkle does not hide what it stands for.
func twinkle(time: float, up: Vector3, chosen: int = -1) -> void:
	for one: Dictionary in places:
		if one["owner"] == "":
			var beat: float = sin(time * 2.6 + float(one["index"]) * 1.7)
			var glow: Node3D = one["glow"]
			glow.visible = int(one["index"]) != chosen
			glow.scale = Vector3.ONE * (0.80 + 0.28 * beat)
			glow.global_position = (one["node"] as Node3D).to_global(Vector3.UP * 0.45) + up * 0.62


## What the player has dug out, finds taken by rivals do not count.
func dug() -> int:
	return places.filter(func(one: Dictionary) -> bool: return one["owner"] == "player").size()


## 0 weak, 1 normal, 2 suits well.
static func suits(kind: String, order: String) -> int:
	var good: String = str(KINDS[kind]["good"])
	return 1 if good.is_empty() else (2 if good == order else 0)


static func lumen(kind: String, won: int) -> int:
	return int(round(float(LUMEN) * [0.7, 1.0, 1.4][suits(kind, "economic")] * (1.0 + 0.2 * float(won)) / 50.0)) * 50


## What the chosen order would bring, in a few words.
static func gain_text(kind: String, order: String, won: int) -> String:
	return "+%d" % lumen(kind, won) if order == "economic" else "%d× +60 %%" % USES[suits(kind, order)]


## A rival was there first. What it took lies in its city from now on.
func claim(i: int, city: int, tone: Color) -> void:
	_mark_dug(i, "rival", tone)
	places[i]["by"] = city


## Numbers of the finds that lie in a rival city.
func loot_of(city: int) -> Array[int]:
	var out: Array[int] = []
	for one: Dictionary in places:
		if one["owner"] == "rival" and int(one["by"]) == city:
			out.append(int(one["index"]))
	return out


## Digs the find out and returns the Lumen it brings.
func take(i: int, order: String, won: int) -> int:
	_mark_dug(i, "player", UITheme.ACCENT_CYAN)
	var kind: String = places[i]["kind"]
	if order == "economic":
		return lumen(kind, won)
	boost[order] = int(boost.get(order, 0)) + USES[suits(kind, order)]
	return 0


## The flag of whoever dug it out stays behind. With its city a find changes hands, and so does the flag.
func _mark_dug(i: int, owner: String, tone: Color) -> void:
	var one: Dictionary = places[i]
	if one["owner"] == "player" or one["owner"] == owner:
		return
	one["owner"] = owner
	one["seen"] = true
	(one["glow"] as Node3D).visible = false
	if one.has("flag"):
		(one["flag"] as Node3D).free()
	var pole: MeshInstance3D = _shape(CylinderMesh.new(), PartMeshFactory.make_solid_material(Color(0.90, 0.88, 0.80), 0.7, 0.0))
	(pole.mesh as CylinderMesh).top_radius = 0.012
	(pole.mesh as CylinderMesh).bottom_radius = 0.016
	(pole.mesh as CylinderMesh).height = 0.66
	(pole.mesh as CylinderMesh).radial_segments = 6
	pole.position = Vector3(0.32, 0.30, 0.10)
	var cloth: StandardMaterial3D = PartMeshFactory.make_solid_material(tone, 0.6, 0.0, tone * 0.4)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var flag: MeshInstance3D = _shape(PrismMesh.new(), cloth)
	(flag.mesh as PrismMesh).size = Vector3(0.20, 0.28, 0.012)
	flag.position = Vector3(0.14, 0.22, 0.0)
	flag.rotation.z = -PI * 0.5
	pole.add_child(flag)
	(one["node"] as Node3D).add_child(pole)
	one["flag"] = pole


## How much harder the arriving unit works. Uses up one of the strengthened ones.
func spend(order: String) -> float:
	if int(boost.get(order, 0)) <= 0:
		return 1.0
	boost[order] = int(boost[order]) - 1
	return STRONGER


func store() -> Dictionary:
	return {
		"dug": places.map(func(one: Dictionary) -> bool: return one["owner"] == "player"),
		"taken": places.map(func(one: Dictionary) -> int: return int(one["by"]) if one["owner"] == "rival" else 0),
		"boost": boost.duplicate(),
	}


## `tones` are the colours of the rival cities by their number, own cities are left out.
func restore(raw: Variant, tones: Dictionary = {}) -> void:
	if not (raw is Dictionary):
		return
	var was: Variant = (raw as Dictionary).get("dug", [])
	if was is Array:
		for i: int in range(mini((was as Array).size(), places.size())):
			if was[i] is bool and was[i]:
				_mark_dug(i, "player", UITheme.ACCENT_CYAN)
	var taken: Variant = (raw as Dictionary).get("taken", [])
	if taken is Array:
		for i: int in range(mini((taken as Array).size(), places.size())):
			if (taken[i] is int or taken[i] is float) and tones.has(int(taken[i])):
				claim(i, int(taken[i]), tones[int(taken[i])])
	var kept: Variant = (raw as Dictionary).get("boost", {})
	if kept is Dictionary:
		for order: String in boost:
			var left: Variant = (kept as Dictionary).get(order, 0)
			if left is int or left is float:
				boost[order] = clampi(int(left), 0, 40)
