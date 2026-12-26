class_name FloraKit
extends RefCounted

## Gloop's own plants and stones, built in code. Every plant is one cached mesh with one
## shared material, so a tree costs a single draw call. Vertex layout: see gloop_foliage.gdshader.

const KIND_LEAF: float = 0.0
const KIND_BARK: float = 1.0
const KIND_CAP: float = 2.0
const KIND_DROP: float = 3.0
## Alpha-cut card that shows a part of the foliage atlas.
const KIND_CARD: float = 4.0

const ATLAS: String = "res://assets/textures/world/foliage.png"
## Palm frond in the atlas, stalk at the lower edge.
const UV_FROND: Rect2 = Rect2(0.5, 0.0, 0.25, 1.0)
const UV_FERN: Rect2 = Rect2(0.75, 0.52, 0.25, 0.47)

const TREE_VARIANTS: int = 6
const MUSHROOM_VARIANTS: int = 4
const BUSH_VARIANTS: int = 3
const ROCK_VARIANTS: int = 4
const FERN_VARIANTS: int = 3
const PALM_VARIANTS: int = 3
const FLOWER_VARIANTS: int = 4
const REED_VARIANTS: int = 3
const ARCH_VARIANTS: int = 3
const CRYSTAL_VARIANTS: int = 4
const FOSSIL_VARIANTS: int = 3

const AMBER: Color = Color(1.0, 0.58, 0.14)
const TEAL_GLOW: Color = Color(0.16, 0.86, 0.74)

## Crown colours from the shaded inside to the lit tip, plus the colour of single ripe clusters.
const TREE_PALETTES: Array = [
	[Color(0.10, 0.25, 0.12), Color(0.25, 0.45, 0.15), Color(0.52, 0.65, 0.22), Color(0.78, 0.70, 0.26)],
	[Color(0.07, 0.23, 0.17), Color(0.15, 0.40, 0.25), Color(0.38, 0.62, 0.32), Color(0.66, 0.74, 0.34)],
	[Color(0.12, 0.27, 0.10), Color(0.32, 0.50, 0.14), Color(0.62, 0.70, 0.22), Color(0.88, 0.62, 0.24)],
	[Color(0.09, 0.24, 0.14), Color(0.21, 0.43, 0.19), Color(0.48, 0.66, 0.28), Color(0.74, 0.76, 0.34)],
	[Color(0.05, 0.21, 0.21), Color(0.11, 0.38, 0.35), Color(0.32, 0.64, 0.50), Color(0.60, 0.80, 0.52)],
	[Color(0.26, 0.12, 0.13), Color(0.56, 0.23, 0.18), Color(0.82, 0.46, 0.27), Color(0.92, 0.68, 0.34)],
]

static var _meshes: Dictionary = {}
static var _foliage_mat: ShaderMaterial = null
static var _rock_mat: ShaderMaterial = null


## Growing vertex buffers of one plant.
class Builder:
	extends RefCounted

	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()

	func add(p: Vector3, n: Vector3, c: Color, uv: Vector2, sway: float, kind: float) -> int:
		verts.append(p)
		normals.append(n)
		colors.append(c)
		uvs.append(uv)
		uv2s.append(Vector2(sway, kind))
		return verts.size() - 1

	func tri(a: int, b: int, c: int) -> void:
		indices.append(a)
		indices.append(b)
		indices.append(c)

	## Joins rows of (cols + 1) vertices, wound so the outside faces the viewer.
	func grid(first: int, rows: int, cols: int) -> void:
		for r: int in range(rows):
			for c: int in range(cols):
				var i0: int = first + r * (cols + 1) + c
				var i1: int = i0 + cols + 1
				tri(i0, i0 + 1, i1 + 1)
				tri(i0, i1 + 1, i1)

	func commit() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return Slim.mesh(mesh)


# --- Public API ---------------------------------------------------------------------------------

static func foliage_material() -> ShaderMaterial:
	if _foliage_mat == null:
		_foliage_mat = ShaderMaterial.new()
		_foliage_mat.shader = load("res://src/shaders/gloop_foliage.gdshader") as Shader
		_foliage_mat.set_shader_parameter("atlas", AssetLib.texture(ATLAS))
		_foliage_mat.set_shader_parameter("ground_noise", AssetLib.texture(ShoreKit.NOISE))
	return _foliage_mat


## Where stones get wet. Scenes without a sea pass nothing.
static func set_water_level(level: float = -1000.0) -> void:
	rock_material().set_shader_parameter("water_level", level)


static func rock_material() -> ShaderMaterial:
	if _rock_mat == null:
		_rock_mat = ShaderMaterial.new()
		_rock_mat.shader = load("res://src/shaders/gloop_rock.gdshader") as Shader
		_rock_mat.set_shader_parameter("ground_noise", AssetLib.texture(ShoreKit.NOISE))
	return _rock_mat


## Lets stones take the look of the region they lie in. Without maps they are plain again.
static func set_land(maps: Dictionary) -> void:
	rock_material().set_shader_parameter("land_half", float(maps.get("half", 0.0)))
	rock_material().set_shader_parameter("map_center", maps.get("center", Vector2.ZERO))
	rock_material().set_shader_parameter("kinds_map", maps.get("kinds", null))


## 0 = bright day, 1 = deep night. Plants and seams glow stronger in the dark.
static func set_night(amount: float) -> void:
	var safe: float = clampf(amount, 0.0, 1.0) if is_finite(amount) else 0.0
	foliage_material().set_shader_parameter("night", safe)
	rock_material().set_shader_parameter("night", safe)


static func make_tree(variant: int, scale_val: float = 1.0) -> MeshInstance3D:
	return _instance("GloopTree", _cached("tree", variant, TREE_VARIANTS, _build_tree), foliage_material(), scale_val)


static func tree_mesh(variant: int) -> ArrayMesh:
	return _cached("tree", variant, TREE_VARIANTS, _build_tree)


static func palm_mesh(variant: int) -> ArrayMesh:
	return _cached("palm", variant, PALM_VARIANTS, _build_palm)


static func fern_mesh(variant: int) -> ArrayMesh:
	return _cached("fern", variant, FERN_VARIANTS, _build_fern)


## Low leafy shrub without fruit, for the undergrowth.
static func shrub_mesh(variant: int) -> ArrayMesh:
	return _cached("shrub", variant, 3, _build_shrub)


static func make_mushroom(variant: int, scale_val: float = 1.0) -> MeshInstance3D:
	return _instance("GloopLightcap", _cached("cap", variant, MUSHROOM_VARIANTS, _build_mushroom), foliage_material(), scale_val)


static func make_berry_bush(variant: int, scale_val: float = 1.0) -> MeshInstance3D:
	return _instance("GloopDewBush", _cached("bush", variant, BUSH_VARIANTS, _build_bush), foliage_material(), scale_val)


static func make_rock(variant: int, scale_val: float = 1.0) -> MeshInstance3D:
	return _instance("GloopRock", _cached("rock", variant, ROCK_VARIANTS, _build_rock), rock_material(), scale_val)


static func make_fern(variant: int, scale_val: float = 1.0) -> MeshInstance3D:
	return _instance("GloopFern", _cached("fern", variant, FERN_VARIANTS, _build_fern), foliage_material(), scale_val)


static func make_palm(variant: int, scale_val: float = 1.0) -> MeshInstance3D:
	return _instance("GloopPalm", _cached("palm", variant, PALM_VARIANTS, _build_palm), foliage_material(), scale_val)


static func make_flowers(variant: int, scale_val: float = 1.0) -> MeshInstance3D:
	return _instance("GloopFlowers", _cached("flowers", variant, FLOWER_VARIANTS, _build_flowers), foliage_material(), scale_val)


static func make_reeds(variant: int, scale_val: float = 1.0) -> MeshInstance3D:
	return _instance("GloopReeds", _cached("reeds", variant, REED_VARIANTS, _build_reeds), foliage_material(), scale_val)


## Walk-through arch, spanning x with its opening along z. The leaves are a child mesh.
static func make_arch(variant: int, scale_val: float = 1.0) -> MeshInstance3D:
	var arch: MeshInstance3D = _instance("GloopArch", _cached("arch", variant, ARCH_VARIANTS, _build_arch), rock_material(), scale_val)
	arch.add_child(_instance("ArchLeaves", _cached("arch_leaves", variant, ARCH_VARIANTS, _build_arch_leaves), foliage_material(), 1.0))
	return arch


## Cut drops of hardened Gloop growing out of a mossy stone. Every fourth variant is amber.
static func make_crystals(variant: int, scale_val: float = 1.0) -> MeshInstance3D:
	var base: MeshInstance3D = _instance("GloopCrystals", _cached("crystal_base", variant, CRYSTAL_VARIANTS, _build_crystal_base), rock_material(), scale_val)
	base.add_child(_instance("CrystalDrops", _cached("crystal_drops", variant, CRYSTAL_VARIANTS, _build_crystal_drops), foliage_material(), 1.0))
	return base


## Half-buried skeleton of an old Gloop creature: curved spine, ribs and a drop-shaped skull.
static func make_fossil(variant: int, scale_val: float = 1.0) -> MeshInstance3D:
	var bones: MeshInstance3D = _instance("GloopFossil", _cached("fossil", variant, FOSSIL_VARIANTS, _build_fossil), foliage_material(), scale_val)
	bones.add_child(_instance("FossilStones", _cached("fossil_stones", variant, FOSSIL_VARIANTS, _build_fossil_stones), rock_material(), 1.0))
	return bones


## Flat worn pebble for MultiMesh use.
static func pebble_mesh() -> ArrayMesh:
	return _cached("pebble", 0, 1, _build_pebble)


## Meadow grass clump for MultiMesh use; instance colour tints it.
static func grass_mesh() -> ArrayMesh:
	return _cached("grass", 0, 1, _build_grass)


## Tuft of the grass carpet, only plain blades: gloop_meadow.gdshader does colour and place.
static func meadow_tuft_mesh(plain: bool = false) -> ArrayMesh:
	return _cached("tuft", 1 if plain else 0, 2, _build_tuft)


## Small drop-petalled meadow flower for MultiMesh use; instance colour tints the petals.
static func blossom_mesh() -> ArrayMesh:
	return _cached("blossom", 0, 1, _build_blossom)


## Stable variant from a world position, so placement random streams stay untouched.
static func variant_at(x: float, z: float, count: int) -> int:
	if count <= 0 or not (is_finite(x) and is_finite(z)):
		return 0
	return posmod(hash(Vector2i(roundi(x * 10.0), roundi(z * 10.0))), count)


static func _instance(node_name: String, mesh: ArrayMesh, mat: Material, scale_val: float) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.scale = Vector3.ONE * (scale_val if is_finite(scale_val) and scale_val > 0.0 else 1.0)
	return mi


## Tree for a place: mostly greens, teal and red ones stay rare landmarks.
static func tree_variant_at(x: float, z: float) -> int:
	return [0, 1, 2, 3, 0, 3, 1, 2, 0, 3, 1, 2, 4, 5][variant_at(x, z, 14)]


## Stops drawing a model with all its parts beyond a distance at which it is only a few pixels.
static func limit_range(model: Node, distance: float) -> void:
	if model is GeometryInstance3D:
		(model as GeometryInstance3D).visibility_range_end = distance
	for part: Node in model.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).visibility_range_end = distance


static func _cached(kind: String, variant: int, count: int, builder: Callable) -> ArrayMesh:
	var v: int = posmod(variant, count)
	var key: String = "%s_%d" % [kind, v]
	if not _meshes.has(key):
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = hash(key)
		_meshes[key] = builder.call(v, rng)
	return _meshes[key] as ArrayMesh


# --- Shape helpers ------------------------------------------------------------------------------

static func _with_alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)


static func _shade(c: Color, f: float, a: float = 0.0) -> Color:
	return Color(clampf(c.r * f, 0.0, 1.0), clampf(c.g * f, 0.0, 1.0), clampf(c.b * f, 0.0, 1.0), a)


static func _side_of(axis: Vector3) -> Vector3:
	var ref: Vector3 = Vector3.RIGHT if absf(axis.y) > 0.9 else Vector3.UP
	return ref.cross(axis).normalized()


## Gloop's signature outline: round belly, one drawn-in tip. t runs from belly to tip.
static func _drop_profile(t: float) -> float:
	return 2.9 * sqrt(maxf(t, 0.0)) * pow(maxf(1.0 - t, 0.0), 1.3)


static func _drop_point(center: Vector3, axis: Vector3, side: Vector3, r: float, length: float, curl: Vector3, t: float, ang: float) -> Vector3:
	var fwd: Vector3 = axis.cross(side)
	var radial: Vector3 = side * cos(ang) + fwd * sin(ang)
	return center + axis * ((t - 0.28) * length) + radial * (r * _drop_profile(t)) + curl * (t * t * t)


static func _add_drop(b: Builder, center: Vector3, axis: Vector3, r: float, length: float, curl: Vector3, segs: int, rings: int, low: Color, high: Color, sway: float, kind: float) -> void:
	var side: Vector3 = _side_of(axis)
	var first: int = b.verts.size()
	for ri: int in range(rings + 1):
		var t: float = float(ri) / float(rings)
		for si: int in range(segs + 1):
			var ang: float = float(si) / float(segs) * TAU
			var p: Vector3 = _drop_point(center, axis, side, r, length, curl, t, ang)
			var radial: Vector3 = side * cos(ang) + axis.cross(side) * sin(ang)
			var n: Vector3 = (radial + axis * lerpf(-1.2, 0.8, t)).normalized()
			b.add(p, n, low.lerp(high, t), Vector2(0.5, t), sway, kind)
	b.grid(first, rings, segs)


static func _add_tube(b: Builder, pts: PackedVector3Array, radii: PackedFloat32Array, sides: int, low: Color, high: Color, sway_low: float, sway_high: float, kind: float = KIND_BARK, ridge: float = 0.0) -> void:
	var first: int = b.verts.size()
	var last: int = pts.size() - 1
	var along: float = 0.0
	var side: Vector3 = Vector3.ZERO
	for i: int in range(last + 1):
		var dir: Vector3 = (pts[mini(i + 1, last)] - pts[maxi(i - 1, 0)]).normalized()
		# Carry the frame along the curve so the tube does not twist.
		side = _side_of(dir) if i == 0 else (side - dir * side.dot(dir)).normalized()
		var fwd: Vector3 = dir.cross(side)
		if i > 0:
			along += pts[i].distance_to(pts[i - 1])
		var t: float = float(i) / float(last)
		for s: int in range(sides + 1):
			var ang: float = float(s) / float(sides) * TAU
			var radial: Vector3 = side * cos(ang) + fwd * sin(ang)
			var rr: float = radii[i] * (1.0 + ridge * (1.0 - t) * (1.0 - t) * cos(ang * 5.0 + t * 2.0))
			b.add(pts[i] + radial * rr, radial, low.lerp(high, t), Vector2(float(s) / float(sides), along), lerpf(sway_low, sway_high, t * t), kind)
	b.grid(first, last, sides)


## Folded drop-shaped leaf with a drooping tip. vol is the outward normal of its crown.
static func _add_leaf(b: Builder, base: Vector3, dir: Vector3, vol: Vector3, length: float, width: float, col: Color, tip_col: Color, glow: float, sway: float, droop: float, fine: bool = false) -> void:
	var side: Vector3 = dir.cross(vol)
	side = side.normalized() if side.length_squared() > 0.0001 else _side_of(dir)
	var face: Vector3 = side.cross(dir).normalized()
	var n: Vector3 = (vol * 0.72 + face * 0.42).normalized()
	var nl: Vector3 = (n - side * 0.34).normalized()
	var nr: Vector3 = (n + side * 0.34).normalized()
	var c0: Color = _with_alpha(col, glow * 0.3)
	var c1: Color = _with_alpha(col.lerp(tip_col, 0.45), glow * 0.7)
	var c2: Color = _with_alpha(tip_col, glow)
	var sag: Vector3 = Vector3.DOWN * (droop * length)
	var i0: int = b.add(base, n, c0, Vector2(0.0, 0.0), sway, KIND_LEAF)
	if not fine:
		# Flat four-triangle leaf: same rounded outline, the fold comes from the normals.
		var ring: PackedInt32Array = PackedInt32Array()
		for row: Vector3 in [Vector3(0.28, 0.48, 0.08), Vector3(0.62, 0.35, 0.40)]:
			var at: Vector3 = base + dir * (length * row.x) + sag * row.z
			var rc: Color = c0.lerp(c2, row.x)
			ring.append(b.add(at - side * (width * row.y), nl, rc, Vector2(-1.0, row.x), sway, KIND_LEAF))
			ring.append(b.add(at + side * (width * row.y), nr, rc, Vector2(1.0, row.x), sway, KIND_LEAF))
		var end: int = b.add(base + dir * length + sag, n, c2, Vector2(0.0, 1.0), sway, KIND_LEAF)
		b.tri(i0, ring[0], ring[1])
		b.tri(ring[0], ring[2], ring[3])
		b.tri(ring[0], ring[3], ring[1])
		b.tri(ring[2], end, ring[3])
		return
	var mid: Vector3 = base + dir * (length * 0.36) - face * (width * 0.16) + sag * 0.12
	var im: int = b.add(mid, n, c1, Vector2(0.0, 0.36), sway, KIND_LEAF)
	var il: int = b.add(mid - side * (width * 0.5) + face * (width * 0.20), nl, c1, Vector2(-1.0, 0.36), sway, KIND_LEAF)
	var ir: int = b.add(mid + side * (width * 0.5) + face * (width * 0.20), nr, c1, Vector2(1.0, 0.36), sway, KIND_LEAF)
	var tip: int = b.add(base + dir * length + sag, n, c2, Vector2(0.0, 1.0), sway, KIND_LEAF)
	b.tri(i0, il, im)
	b.tri(i0, im, ir)
	var up: Vector3 = base + dir * (length * 0.70) - face * (width * 0.08) + sag * 0.48
	var jm: int = b.add(up, n, c1.lerp(c2, 0.5), Vector2(0.0, 0.70), sway, KIND_LEAF)
	var jl: int = b.add(up - side * (width * 0.27) + face * (width * 0.10), nl, c1.lerp(c2, 0.5), Vector2(-1.0, 0.70), sway, KIND_LEAF)
	var jr: int = b.add(up + side * (width * 0.27) + face * (width * 0.10), nr, c1.lerp(c2, 0.5), Vector2(1.0, 0.70), sway, KIND_LEAF)
	b.tri(il, jl, jm)
	b.tri(il, jm, im)
	b.tri(im, jm, jr)
	b.tri(im, jr, ir)
	b.tri(jl, tip, jm)
	b.tri(jm, tip, jr)


# --- Broadleaf tree: flared trunk, limbs and billows of leaf cards ---------------------------------

## level 0 is the full tree, 1 the same crown from fewer, larger cards for the middle distance.
static func _build_tree(variant: int, rng: RandomNumberGenerator, level: int = 0) -> ArrayMesh:
	var b: Builder = Builder.new()
	var pal: Array = TREE_PALETTES[variant]
	var bark_low: Color = Color(0.45, 0.37, 0.30, 0.8)
	var bark_high: Color = Color(0.56, 0.47, 0.38, 0.10)

	# Three habits: round and full, tall and stacked, low and spreading.
	var habit: int = [0, 1, 2, 1, 0, 2][variant]
	var fork_y: float = [1.55, 2.10, 1.35][habit]
	var fork: Vector3 = Vector3(rng.randf_range(-0.30, 0.30), fork_y, rng.randf_range(-0.30, 0.30))
	var bow: Vector3 = Vector3(rng.randf_range(-0.30, 0.30), 0.0, rng.randf_range(-0.30, 0.30))
	var trunk: PackedVector3Array = PackedVector3Array()
	var radii: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(8):
		var t: float = float(i) / 7.0
		trunk.append(Vector3(0.0, -0.22, 0.0).lerp(fork, t) + bow * sin(t * PI))
		radii.append(0.17 + 0.05 * (1.0 - t) + 0.40 * pow(1.0 - t, 4.2))
	_add_tube(b, trunk, radii, 12 if level == 0 else 4, bark_low, bark_high, 0.0, 0.10, KIND_BARK, 0.30 if level == 0 else 0.0)

	# Each lobe: centre, half axes.
	var lobes: Array[Array] = []
	var turn: float = rng.randf_range(0.0, TAU)
	match habit:
		0:
			lobes.append([fork + Vector3(0.0, 1.95, 0.0), Vector3(1.45, 1.10, 1.45)])
			for i: int in range(5):
				var a: float = turn + float(i) * TAU / 5.0 + rng.randf_range(-0.25, 0.25)
				var k: float = rng.randf_range(0.86, 1.10)
				lobes.append([fork + Vector3(cos(a) * 1.42, rng.randf_range(0.85, 1.40), sin(a) * 1.42), Vector3(1.02, 0.80, 1.02) * k])
		1:
			lobes.append([fork + Vector3(0.05, 2.85, 0.0), Vector3(0.95, 1.00, 0.95)])
			for i: int in range(6):
				var a: float = turn + float(i) * 2.39996
				var up: float = 0.55 + float(i) * 0.36
				var out: float = lerpf(1.25, 0.72, float(i) / 5.0)
				lobes.append([fork + Vector3(cos(a) * out, up, sin(a) * out), Vector3(0.92, 0.72, 0.92) * rng.randf_range(0.88, 1.10)])
		_:
			lobes.append([fork + Vector3(0.0, 1.45, 0.0), Vector3(1.30, 0.72, 1.30)])
			for i: int in range(6):
				var a: float = turn + float(i) * TAU / 6.0 + rng.randf_range(-0.3, 0.3)
				var out: float = rng.randf_range(1.55, 2.10)
				lobes.append([fork + Vector3(cos(a) * out, rng.randf_range(0.75, 1.20), sin(a) * out), Vector3(1.08, 0.60, 1.08) * rng.randf_range(0.85, 1.12)])

	var low: float = INF
	var high: float = -INF
	var middle: Vector3 = Vector3.ZERO
	for lobe: Array in lobes:
		var c: Vector3 = lobe[0] as Vector3
		low = minf(low, c.y - (lobe[1] as Vector3).y)
		high = maxf(high, c.y + (lobe[1] as Vector3).y)
		middle += c / float(lobes.size())
	if level > 0:
		for lobe: Array in lobes:
			_add_billow(b, rng, lobe[0] as Vector3, lobe[1] as Vector3, middle, low, high, pal, 1.9, true)
		return b.commit()
	for li: int in range(lobes.size()):
		var c: Vector3 = lobes[li][0] as Vector3
		var start: Vector3 = trunk[7].lerp(trunk[6], rng.randf())
		var elbow: Vector3 = start.lerp(c, 0.5) + Vector3(c.x - start.x, -0.30, c.z - start.z) * 0.24
		# Limbs bow outwards and thin out until they end inside the leaves.
		var limb: PackedVector3Array = PackedVector3Array()
		var thick: PackedFloat32Array = PackedFloat32Array()
		var root: Vector3 = trunk[6].lerp(trunk[5], 0.4)
		for k: int in range(7):
			var u: float = float(k) / 6.0
			limb.append(root.lerp(elbow, u).lerp(elbow.lerp(c, u), u))
			thick.append(lerpf(0.15, 0.012, pow(u, 0.75)))
		_add_tube(b, limb, thick, 7, _with_alpha(bark_high, 0.0), _with_alpha(bark_high, 0.0), 0.10, 0.45)
		_add_billow(b, rng, c, lobes[li][1] as Vector3, middle, low, high, pal)
	# A few glowing dew drops hang from the shaded underside.
	var dew: Color = TEAL_GLOW if variant == 5 else AMBER
	for i: int in range(3):
		var lobe: Array = lobes[1 + (i * 2) % (lobes.size() - 1)]
		var c: Vector3 = lobe[0] as Vector3
		var top: Vector3 = c + Vector3(rng.randf_range(-0.3, 0.3), -(lobe[1] as Vector3).y * 0.75, rng.randf_range(-0.3, 0.3))
		var end: Vector3 = top + Vector3(0.0, -rng.randf_range(0.35, 0.60), 0.0)
		_add_tube(b, PackedVector3Array([top, end]), PackedFloat32Array([0.010, 0.007]), 3, _with_alpha(pal[0] as Color, 0.0), _with_alpha(pal[1] as Color, 0.0), 0.5, 0.9)
		_add_drop(b, end + Vector3(0.0, -0.04, 0.0), Vector3.UP, 0.040, 0.15, Vector3.ZERO, 10, 8, _with_alpha(dew, 1.0), _with_alpha(dew, 0.5), 0.9, KIND_DROP)
	return b.commit()


## One billow of a crown: leaf cards on an ellipsoid, darker ones inside to close it.
static func _add_billow(b: Builder, rng: RandomNumberGenerator, c: Vector3, half: Vector3, middle: Vector3, low: float, high: float, pal: Array, card: float = 1.0, plain: bool = false) -> void:
	var count: int = int(30.0 * (half.x * half.z + half.x * half.y) / (card * card))
	var spin: float = rng.randf_range(0.0, TAU)
	for i: int in range(count):
		var y: float = 1.0 - 2.0 * (float(i) + 0.5) / float(count)
		var ang: float = spin + float(i) * 2.39996
		var ring: float = sqrt(1.0 - y * y)
		var out: Vector3 = Vector3(cos(ang) * ring, y, sin(ang) * ring)
		var inside: bool = i % 4 == 3
		var depth: float = rng.randf_range(0.35, 0.60) if inside else rng.randf_range(0.80, 1.0)
		var p: Vector3 = c + out * half * depth
		# Light follows the whole crown first and the single billow second.
		var vol: Vector3 = ((p - middle).normalized() * 0.55 + out * 0.75 + Vector3.UP * 0.18).normalized()
		var sun: float = clampf(inverse_lerp(low, high, p.y) * 0.62 + (out.y * 0.5 + 0.5) * 0.48 - 0.05, 0.0, 1.0)
		if inside:
			sun *= 0.35
		var col: Color = (pal[0] as Color).lerp(pal[1] as Color, smoothstep(0.0, 0.48, sun)).lerp(pal[2] as Color, smoothstep(0.45, 1.0, sun) * 0.80)
		if rng.randf() < 0.05 and not inside:
			col = col.lerp(pal[3] as Color, 0.55)
		col = _shade(col, rng.randf_range(0.86, 1.14))
		var tilt: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.8, 0.5), rng.randf_range(-1.0, 1.0)) * 0.55
		_add_card(b, rng, p, (out + tilt).normalized(), vol, rng.randf_range(0.92, 1.28) * (0.80 + half.x * 0.20) * card, col, lerpf(0.45, 0.95, depth), plain)


static func _build_shrub(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var pal: Array = TREE_PALETTES[[1, 3, 0][variant]]
	var middle: Vector3 = Vector3(0.0, 0.25, 0.0)
	for i: int in range(3):
		var a: float = float(i) * TAU / 3.0 + rng.randf_range(-0.4, 0.4)
		_add_billow(b, rng, Vector3(cos(a) * 0.36, 0.30, sin(a) * 0.36), Vector3(0.52, 0.42, 0.52), middle, -0.2, 0.9, pal, 0.62)
	return b.commit()


## Domed square card with one of the four leaf clusters, turned at random.
static func _add_card(b: Builder, rng: RandomNumberGenerator, center: Vector3, face: Vector3, vol: Vector3, size: float, col: Color, sway: float, plain: bool = false) -> void:
	var side: Vector3 = _side_of(face).rotated(face, rng.randf_range(0.0, TAU))
	var up: Vector3 = face.cross(side)
	var cell: Vector2 = Vector2(float(rng.randi_range(0, 1)) * 0.25, float(rng.randi_range(0, 1)) * 0.5)
	var h: float = size * 0.5
	var first: int = b.add(center + face * (size * 0.16), vol, col, cell + Vector2(0.125, 0.25), sway, KIND_CARD)
	for k: int in range(4):
		var sx: float = -1.0 if k == 0 or k == 3 else 1.0
		var sy: float = -1.0 if k < 2 else 1.0
		var edge: Vector3 = side * (sx * h) + up * (sy * h)
		var n: Vector3 = (vol + edge.normalized() * 0.30).normalized()
		b.add(center + edge, n, col, cell + Vector2(0.125 + sx * 0.122, 0.25 - sy * 0.244), sway, KIND_CARD)
	if plain:
		b.tri(first + 1, first + 2, first + 3)
		b.tri(first + 1, first + 3, first + 4)
		return
	for k: int in range(4):
		b.tri(first, first + 1 + k, first + 1 + (k + 1) % 4)


# --- Lightcap: drooping drop hood with a dripping rim and a lit underside ------------------------

static func _build_mushroom(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var warm: bool = variant % 2 == 1
	var top: Color = Color(0.30, 0.13, 0.27) if warm else Color(0.05, 0.25, 0.32)
	var body: Color = Color(0.78, 0.32, 0.34) if warm else Color(0.10, 0.52, 0.52)
	var rim: Color = Color(1.0, 0.70, 0.38) if warm else Color(0.62, 0.90, 0.66)
	var under: Color = Color(1.0, 0.56, 0.32) if warm else Color(0.26, 0.86, 0.74)
	var turn: float = rng.randf_range(0.0, TAU)
	_add_lightcap(b, rng, Vector3.ZERO, Vector3(cos(turn), 0.0, sin(turn)) * 0.34, 2.15, 1.08, 42, top, body, rim, under)
	for i: int in range(2 if variant < 2 else 3):
		var a: float = turn + 2.0 + float(i) * 1.75 + rng.randf_range(-0.2, 0.2)
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
		var k: float = rng.randf_range(0.34, 0.60)
		_add_lightcap(b, rng, out * rng.randf_range(0.34, 0.50), out * (0.55 * k + 0.12), 1.9 * k, 0.92 * k, 28, top, body, rim, under)
	return b.commit()


static func _add_lightcap(b: Builder, rng: RandomNumberGenerator, foot: Vector3, lean: Vector3, height: float, r: float, segs: int, top: Color, body: Color, rim: Color, under: Color) -> void:
	var neck: Vector3 = foot + lean + Vector3(0.0, height, 0.0)
	var pts: PackedVector3Array = PackedVector3Array()
	var radii: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(9):
		var t: float = float(i) / 8.0
		pts.append(foot + Vector3(0.0, -0.12, 0.0) + (neck - foot + Vector3(0.0, 0.12, 0.0)) * t + lean * (sin(t * PI) * -0.45))
		radii.append(r * (0.10 + 0.12 * pow(1.0 - t, 2.2) + 0.04 * t * t))
	_add_tube(b, pts, radii, 14, Color(0.46, 0.44, 0.44, 1.0), Color(0.92, 0.80, 0.68, 0.8), 0.0, 0.30, KIND_BARK, 0.14)

	# Hood. Rows run from the wavy rim up to the tip, which nods to one side.
	var tilt: Basis = Basis(Quaternion(Vector3.UP, (Vector3.UP + lean * 0.55 / maxf(height, 0.1)).normalized()))
	var nod: Vector3 = lean.normalized() * (r * 0.62)
	var tall: float = r * 1.18
	var drips: int = 5 if segs < 40 else 7
	var phase: float = rng.randf_range(0.0, TAU)
	var rows: int = 9
	var first: int = b.verts.size()
	for ri: int in range(rows + 1):
		var t: float = float(ri) / float(rows)
		var rad: float = r * pow(1.0 - smoothstep(0.0, 1.0, t), 1.08)
		var y: float = tall * (t * 0.80 + smoothstep(0.60, 1.0, t) * 0.20)
		for si: int in range(segs + 1):
			var ang: float = float(si) / float(segs) * TAU
			var wave: float = pow(0.5 + 0.5 * cos(ang * float(drips) + phase), 2.2)
			var edge: float = pow(1.0 - t, 5.0)
			var radial: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
			var p: Vector3 = radial * (rad * (1.0 - edge * wave * 0.06)) + Vector3(0.0, y - edge * (0.06 + wave * 0.26) * r, 0.0) + nod * pow(t, 2.4)
			var n: Vector3 = (radial * (1.0 - t * 0.55) + Vector3.UP * lerpf(0.30, 0.9, sqrt(t))).normalized()
			var c: Color = rim.lerp(body, smoothstep(0.0, 0.30, t)).lerp(top, smoothstep(0.35, 0.95, t))
			c.a = 0.22 * pow(1.0 - t, 4.0)
			b.add(neck + tilt * p, tilt * n, c, Vector2(float(si) / float(segs) * float(drips), t), 0.42, KIND_CAP)
	b.grid(first, rows, segs)

	# Lit underside, shallow so light spills onto the stalk.
	first = b.verts.size()
	for ri: int in range(4):
		var t: float = float(ri) / 3.0
		for si: int in range(segs + 1):
			var ang: float = float(si) / float(segs) * TAU
			var wave: float = pow(0.5 + 0.5 * cos(ang * float(drips) + phase), 2.2)
			var radial: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
			var edge: float = 1.0 - smoothstep(0.0, 0.4, t)
			var pleat: float = 0.05 * r * (1.0 if si % 2 == 0 else -1.0) * sin(t * PI)
			var p: Vector3 = radial * (r * lerpf(1.0 - wave * 0.06 * edge, 0.12, t)) + Vector3(0.0, -edge * (0.06 + wave * 0.26) * r + r * 0.22 * smoothstep(0.0, 1.0, t) + pleat, 0.0)
			var c: Color = under.lerp(_shade(top, 1.4), t * 0.55)
			c.a = lerpf(0.75, 0.30, t)
			b.add(neck + tilt * p, tilt * (Vector3.DOWN + radial * 0.25).normalized(), c, Vector2(float(si) / float(segs) * float(segs) * 0.5, 0.4), 0.42, KIND_CAP)
	b.grid(first, 3, segs)

	# Every second drip lets go of a glowing drop.
	for di: int in range(drips):
		if di % 2 == 1:
			continue
		var ang: float = (float(di) * TAU - phase) / float(drips)
		var p: Vector3 = Vector3(cos(ang) * r * 0.94, -r * rng.randf_range(0.44, 0.58), sin(ang) * r * 0.94)
		_add_drop(b, neck + tilt * p, Vector3.UP, r * 0.050, r * 0.20, Vector3.ZERO, 10, 8, _with_alpha(under, 1.0), _with_alpha(rim, 0.7), 0.42, KIND_DROP)


# --- Dew bush: arching leaves around upright stems that carry glowing berries --------------------

static func _build_bush(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var deep: Color = Color(0.09, 0.24, 0.13)
	var mid: Color = [Color(0.18, 0.42, 0.18), Color(0.14, 0.40, 0.26), Color(0.28, 0.45, 0.16)][variant] as Color
	var light: Color = [Color(0.46, 0.64, 0.26), Color(0.38, 0.62, 0.38), Color(0.62, 0.68, 0.26)][variant] as Color
	var berry: Color = [Color(1.0, 0.44, 0.08), Color(0.98, 0.56, 0.10), Color(1.0, 0.68, 0.16)][variant] as Color
	var pal: Array = [deep, mid, light, light]
	var middle: Vector3 = Vector3(0.0, 0.30, 0.0)
	_add_billow(b, rng, Vector3(0.0, 0.62, 0.0), Vector3(0.56, 0.46, 0.56), middle, 0.0, 1.15, pal, 0.62)
	for i: int in range(4):
		var a: float = float(i) * TAU / 4.0 + rng.randf_range(-0.3, 0.3)
		_add_billow(b, rng, Vector3(cos(a) * 0.46, 0.34, sin(a) * 0.46), Vector3(0.44, 0.36, 0.44), middle, 0.0, 1.15, pal, 0.60)
	# Berries nod on bowed stems above the leaves so they read as food from afar.
	for i: int in range(9):
		var ang: float = float(i) * 2.39996 + 0.4
		var reach: float = rng.randf_range(0.34, 0.80)
		var radial: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
		var h: float = lerpf(1.34, 0.86, (reach - 0.34) / 0.46) + rng.randf_range(-0.05, 0.05)
		var bow_top: Vector3 = radial * (reach * 0.72) + Vector3(0.0, h, 0.0)
		var end: Vector3 = radial * reach + Vector3(0.0, h - 0.10, 0.0)
		_add_tube(b, PackedVector3Array([Vector3(0.0, 0.4, 0.0), bow_top, end]), PackedFloat32Array([0.025, 0.018, 0.012]), 3, _with_alpha(mid, 0.0), _with_alpha(light, 0.0), 0.2, 0.9)
		_add_drop(b, end + Vector3(0.0, -0.06, 0.0), Vector3.UP, 0.070, 0.23, Vector3.ZERO, 10, 8, _with_alpha(berry, 0.85), _with_alpha(berry.lerp(Color(1.0, 0.80, 0.40), 0.5), 0.45), 0.9, KIND_DROP)
	return b.commit()


# --- Fronds: ferns and palms share one builder ---------------------------------------------------

## Arching rib with paired leaflets. elev_from/elev_to are the rib's pitch at base and end,
## curl rolls the last part inwards. Returns the end point.
static func _add_frond(b: Builder, rng: RandomNumberGenerator, base: Vector3, yaw: float, length: float, elev_from: float, elev_to: float, curl: float, pairs: int, leaf_len: float, leaf_width: float, rib: float, deep: Color, light: Color, tip_col: Color, sway: float) -> Vector3:
	var out: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw))
	var side: Vector3 = Vector3(-sin(yaw), 0.0, cos(yaw))
	var pts: PackedVector3Array = PackedVector3Array([base])
	var radii: PackedFloat32Array = PackedFloat32Array([rib])
	var p: Vector3 = base
	var shade: float = rng.randf_range(0.86, 1.12)
	for i: int in range(pairs):
		var t: float = float(i + 1) / float(pairs)
		var rolled: float = smoothstep(0.68, 1.0, t)
		var pitch: float = lerpf(elev_from, elev_to, t) - curl * rolled
		var dir: Vector3 = out * cos(pitch) + Vector3.UP * sin(pitch)
		var up: Vector3 = Vector3.UP * cos(pitch) - out * sin(pitch)
		p += dir * (length / float(pairs) * lerpf(1.0, 0.62, rolled))
		pts.append(p)
		radii.append(rib * lerpf(1.0, 0.35, t))
		var span: float = leaf_len * (0.35 + 0.65 * sin(PI * clampf(t * 0.86 + 0.10, 0.0, 1.0))) * (1.0 - rolled * 0.45)
		var col: Color = _shade(deep.lerp(light, 0.20 + 0.70 * t), shade * rng.randf_range(0.90, 1.10))
		for s: float in [-1.0, 1.0]:
			var ldir: Vector3 = (side * s * 0.86 + dir * 0.52 - up * 0.10).normalized()
			_add_leaf(b, p, ldir, (up + side * s * 0.30).normalized(), span, leaf_width, _shade(col, 0.80), col.lerp(tip_col, 0.12 + 0.45 * t * t), 0.0, sway * t, 0.20)
	_add_tube(b, pts, radii, 3, _with_alpha(deep, 0.0), _with_alpha(light, 0.0), 0.0, sway)
	return p


static func _build_fern(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var deep: Color = [Color(0.12, 0.31, 0.12), Color(0.09, 0.29, 0.17), Color(0.17, 0.33, 0.10)][variant] as Color
	var light: Color = [Color(0.42, 0.62, 0.22), Color(0.34, 0.60, 0.30), Color(0.52, 0.64, 0.20)][variant] as Color
	var tip_col: Color = [Color(0.66, 0.74, 0.30), Color(0.56, 0.76, 0.42), Color(0.78, 0.74, 0.30)][variant] as Color
	for i: int in range(11):
		var yaw: float = float(i) * 2.39996 + rng.randf_range(-0.2, 0.2)
		var root: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw)) * 0.05
		var high: float = float(i) / 10.0
		_add_palm_frond(b, rng, root, yaw, rng.randf_range(0.95, 1.20) * lerpf(1.0, 0.82, high), lerpf(0.70, 1.30, high), lerpf(1.15, 1.55, high), _shade(deep.lerp(light, 0.20 + 0.35 * high), 0.80), _shade(light.lerp(tip_col, 0.25), 0.72), UV_FERN, 0.27, 6)
	# Young shoots are still rolled up around a glowing drop.
	for i: int in range(3):
		var yaw: float = float(i) * 2.2 + rng.randf_range(0.0, 0.6)
		var end: Vector3 = _add_frond(b, rng, Vector3.ZERO, yaw, rng.randf_range(0.58, 0.78), 1.45, 1.10, 4.0, 7, 0.10, 0.06, 0.020, deep, light, tip_col, 0.40)
		_add_drop(b, end, Vector3.UP, 0.036, 0.12, Vector3.ZERO, 5, 4, _with_alpha(TEAL_GLOW, 0.9), _with_alpha(TEAL_GLOW, 0.5), 0.40, KIND_DROP)
	return b.commit()


static func _build_palm(variant: int, rng: RandomNumberGenerator, level: int = 0) -> ArrayMesh:
	var b: Builder = Builder.new()
	var deep: Color = [Color(0.12, 0.30, 0.13), Color(0.09, 0.28, 0.17), Color(0.15, 0.32, 0.11)][variant] as Color
	var light: Color = [Color(0.40, 0.58, 0.20), Color(0.32, 0.56, 0.26), Color(0.48, 0.60, 0.18)][variant] as Color
	var tip_col: Color = Color(0.72, 0.70, 0.28)
	# Slender bowed stem with leaf scars.
	var lean_yaw: float = rng.randf_range(0.0, TAU)
	var lean: Vector3 = Vector3(cos(lean_yaw), 0.0, sin(lean_yaw)) * rng.randf_range(0.7, 1.5)
	var tall: float = [5.4, 6.3, 4.7][variant]
	var pts: PackedVector3Array = PackedVector3Array()
	var radii: PackedFloat32Array = PackedFloat32Array()
	var collars: int = 20 if level == 0 else 3
	for i: int in range(collars * 2 + 1):
		var t: float = float(i) / float(collars * 2)
		pts.append(Vector3(0.0, lerpf(-0.25, tall, t), 0.0) + lean * (t * t * 0.75 + t * 0.25) - lean * 0.10 * sin(t * TAU))
		radii.append((0.095 + 0.05 * (1.0 - t) + 0.17 * pow(1.0 - t, 7.0)) * (1.05 if i % 2 == 0 else 0.95))
	_add_tube(b, pts, radii, 8 if level == 0 else 4, Color(0.50, 0.43, 0.36, 0.0), Color(0.72, 0.62, 0.50, 0.0), 0.0, 0.42)
	var top: Vector3 = pts[pts.size() - 1]
	var crown: int = 19 if level == 0 else 11
	for i: int in range(crown):
		# From young upright fronds in the middle to old hanging ones outside.
		var age: float = float(i) / float(crown - 1)
		var yaw: float = float(i) * 2.39996 + rng.randf_range(-0.2, 0.2)
		var length: float = rng.randf_range(2.5, 3.0) * lerpf(0.72, 1.0, smoothstep(0.0, 0.35, age))
		var c_low: Color = deep.lerp(light, 0.35 * (1.0 - age))
		var c_tip: Color = light.lerp(tip_col, 0.25 + 0.45 * rng.randf())
		if age > 0.96:
			c_low = Color(0.36, 0.25, 0.13)
			c_tip = Color(0.62, 0.46, 0.24)
		_add_palm_frond(b, rng, top, yaw, length, lerpf(1.30, -0.55, pow(age, 0.85)), lerpf(0.9, 1.9, age), c_low, c_tip, UV_FROND, 0.235, 9 if level == 0 else 3)
	if level > 0:
		return b.commit()
	# Amber fruit drops under the crown.
	for i: int in range(5):
		var yaw: float = float(i) / 5.0 * TAU + 0.4
		var hang: Vector3 = top + Vector3(cos(yaw) * 0.20, -rng.randf_range(0.16, 0.34), sin(yaw) * 0.20)
		_add_drop(b, hang, Vector3.UP, 0.10, 0.27, Vector3.ZERO, 8, 6, _with_alpha(AMBER, 0.35), _with_alpha(AMBER, 0.15), 0.42, KIND_DROP)
	return b.commit()


## Arching frond: a folded strip that shows the frond of the atlas. rise is the start angle,
## fall how far it bends down along its length (both in radians).
static func _add_palm_frond(b: Builder, rng: RandomNumberGenerator, base: Vector3, yaw: float, length: float, rise: float, fall: float, low: Color, tip: Color, uv: Rect2 = UV_FROND, half_width: float = 0.235, rows: int = 9) -> void:
	var out: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw))
	var side: Vector3 = Vector3(-out.z, 0.0, out.x)
	var twist: float = rng.randf_range(-0.35, 0.35)
	var p: Vector3 = base
	var first: int = b.verts.size()
	for ri: int in range(rows + 1):
		var t: float = float(ri) / float(rows)
		var pitch: float = rise - fall * pow(t, 1.35)
		var dir: Vector3 = (out * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
		if ri > 0:
			p += dir * (length / float(rows))
		var across: Vector3 = side.rotated(dir, twist * t)
		var face: Vector3 = across.cross(dir).normalized()
		if face.y < 0.0 and pitch > -PI * 0.5:
			face = -face
		var half: float = length * half_width
		# Leaflets fold up near the stalk and hang towards the tip.
		var fold: float = lerpf(0.16, -0.34, smoothstep(0.0, 0.7, t)) * half * 2.0
		var col: Color = low.lerp(tip, t * 0.75)
		var sway: float = 0.42 + 1.05 * t * t
		var v: float = uv.end.y - 0.004 - t * uv.size.y * 0.984
		var lit: Vector3 = (face * 0.75 + Vector3.UP * 0.45 + out * 0.2).normalized()
		b.add(p - across * half + face * fold, (lit - across * 0.45).normalized(), col, Vector2(uv.position.x + 0.004, v), sway * 1.1, KIND_CARD)
		b.add(p, lit, col, Vector2(uv.position.x + uv.size.x * 0.5, v), sway, KIND_CARD)
		b.add(p + across * half + face * fold, (lit + across * 0.45).normalized(), col, Vector2(uv.end.x - 0.004, v), sway * 1.1, KIND_CARD)
	b.grid(first, rows, 2)


# --- Bell flowers: cupped drop petals around a lit heart -------------------------------------------

static func _build_flowers(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var green: Color = Color(0.22, 0.42, 0.16)
	var lit: Color = Color(0.50, 0.66, 0.26)
	var inner: Color = [Color(0.86, 0.30, 0.30), Color(0.92, 0.50, 0.16), Color(0.16, 0.56, 0.60), Color(0.52, 0.22, 0.42)][variant] as Color
	var outer: Color = [Color(1.0, 0.66, 0.50), Color(1.0, 0.82, 0.44), Color(0.68, 0.94, 0.82), Color(0.94, 0.58, 0.58)][variant] as Color
	var heart: Color = AMBER if variant != 1 else TEAL_GLOW
	for i: int in range(8):
		var yaw: float = float(i) * 2.39996
		var out: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw))
		_add_leaf(b, out * 0.02, (out + Vector3.UP * rng.randf_range(0.45, 1.0)).normalized(), (Vector3.UP + out * 0.2).normalized(), rng.randf_range(0.26, 0.38), 0.10, _shade(green, 0.85), lit, 0.0, 0.25, 0.35)
	for f: int in range(6):
		var yaw: float = float(f) * 2.39996 + 0.7
		var out: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw))
		var reach: float = 0.06 + 0.036 * float(f)
		var head: Vector3 = out * reach + Vector3(0.0, 0.60 - 0.052 * float(f) + rng.randf_range(-0.03, 0.03), 0.0)
		_add_tube(b, PackedVector3Array([Vector3.ZERO, out * reach * 0.35 + Vector3(0.0, head.y * 0.6, 0.0), head]), PackedFloat32Array([0.013, 0.011, 0.009]), 3, _with_alpha(green, 0.0), _with_alpha(lit, 0.0), 0.0, 0.5)
		var axis: Vector3 = (Vector3.UP + out * 0.55).normalized()
		var side: Vector3 = _side_of(axis)
		var size: float = rng.randf_range(0.125, 0.165)
		for p: int in range(9):
			# Six open petals and three upright ones that close the cup.
			var open: bool = p < 6
			var pa: float = float(p) / (6.0 if open else 3.0) * TAU + (0.0 if open else 0.5)
			var pr: Vector3 = side * cos(pa) + axis.cross(side) * sin(pa)
			var dir: Vector3 = (pr + axis * (0.45 if open else 1.7)).normalized()
			_add_leaf(b, head, dir, (axis + pr * 0.25).normalized(), size * (1.0 if open else 0.72), size * 0.66, inner, outer, 0.0, 0.5, 0.12 if open else 0.0)
		_add_drop(b, head + axis * 0.035, axis, 0.026, 0.10, Vector3.ZERO, 5, 4, _with_alpha(heart, 0.9), _with_alpha(heart, 0.5), 0.5, KIND_DROP)
	return b.commit()


# --- Lagoon reeds: slim blades and stalks that carry a drop-shaped seed lantern --------------------

static func _build_reeds(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var deep: Color = Color(0.14, 0.31, 0.16)
	var light: Color = [Color(0.46, 0.64, 0.28), Color(0.36, 0.62, 0.36), Color(0.64, 0.68, 0.32)][variant] as Color
	for i: int in range(15):
		var yaw: float = float(i) * 2.39996 + rng.randf_range(-0.3, 0.3)
		var out: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw))
		var foot: Vector3 = out * (0.30 * sqrt(float(i) / 15.0)) + Vector3(0.0, -0.10, 0.0)
		var h: float = rng.randf_range(0.85, 1.55)
		_add_leaf(b, foot, (Vector3.UP + out * rng.randf_range(0.10, 0.34)).normalized(), (out + Vector3.UP * 0.7).normalized(), h, 0.048, _shade(deep, rng.randf_range(0.85, 1.15)), light, 0.25, 0.7, 0.10, true)
	for i: int in range(4 + variant % 2):
		var yaw: float = float(i) * 1.7 + rng.randf_range(0.0, 0.5)
		var out: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw))
		var h: float = rng.randf_range(1.15, 1.75)
		var top: Vector3 = out * (0.12 + h * 0.13) + Vector3(0.0, h, 0.0)
		_add_tube(b, PackedVector3Array([out * 0.10 + Vector3(0.0, -0.10, 0.0), out * 0.15 + Vector3(0.0, h * 0.55, 0.0), top]), PackedFloat32Array([0.022, 0.017, 0.012]), 4, _with_alpha(deep, 0.0), _with_alpha(light, 0.0), 0.0, 0.9)
		_add_drop(b, top, Vector3.UP, 0.040, 0.34, out * 0.05, 9, 9, Color(0.92, 0.46, 0.16, 0.55), Color(1.0, 0.74, 0.34, 0.8), 0.9, KIND_DROP)
	return b.commit()


# --- Meadow filler ------------------------------------------------------------------------------

static func _build_grass(_variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	for i: int in range(7):
		var ang: float = float(i) * 2.39996
		var out: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
		var h: float = rng.randf_range(0.30, 0.54)
		var dir: Vector3 = (Vector3.UP + out * rng.randf_range(0.18, 0.55)).normalized()
		var col: Color = Color(0.84, 0.88, 0.80)
		_add_leaf(b, out * rng.randf_range(0.02, 0.11), dir, (Vector3.UP + out * 0.3).normalized(), h, 0.085, _shade(col, 0.70), Color(1.0, 1.0, 0.90), 0.0, 0.5, 0.22)
	return b.commit()


static func _build_tuft(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var plain: bool = variant == 1
	rng.seed = 90210
	for i: int in range(10 if plain else 15):
		var ang: float = float(i) * 2.39996 + rng.randf_range(-0.4, 0.4)
		var out: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
		var foot: Vector3 = out * (0.36 * sqrt((float(i) + 0.3) / 15.0))
		var tall: float = rng.randf_range(0.18, 0.42)
		var wide: float = rng.randf_range(0.014, 0.024)
		var yaw: float = rng.randf_range(0.0, TAU)
		var side: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw)) * wide
		var lean: Vector3 = (out * rng.randf_range(0.1, 0.5) + Vector3(sin(yaw), 0.0, -cos(yaw)) * rng.randf_range(-0.3, 0.5)) * tall
		var n: Vector3 = side.cross(Vector3.UP).normalized()
		var shade: Color = Color(rng.randf(), 0.0, 0.0)
		# Three bends make the blade arch instead of break.
		var first: int = b.verts.size()
		for row: Vector3 in [Vector3(0.0, 0.0, 1.0), Vector3(0.40, 0.11, 0.90), Vector3(0.75, 0.48, 0.58)].slice(0, 1 if plain else 3):
			var at: Vector3 = foot + lean * row.y + Vector3(0.0, tall * row.x, 0.0)
			for s: float in [-1.0, 1.0]:
				b.add(at + side * (s * row.z), n, shade, Vector2(0.5 + 0.5 * s, row.x), 0.0, 0.0)
				# UV2 tells the shader which way this edge may widen.
				b.uv2s[b.uv2s.size() - 1] = Vector2(side.x, side.z) * (s * row.z)
		b.add(foot + lean + Vector3(0.0, tall * 0.96, 0.0), n, shade, Vector2(0.5, 1.0), 0.0, 0.0)
		b.uv2s[b.uv2s.size() - 1] = Vector2.ZERO
		if plain:
			b.tri(first, first + 1, first + 2)
			continue
		for r: int in range(2):
			var q: int = first + r * 2
			b.tri(q, q + 1, q + 3)
			b.tri(q, q + 3, q + 2)
		b.tri(first + 4, first + 5, first + 6)
	return b.commit()


static func _build_blossom(_variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var green: Color = Color(0.34, 0.52, 0.22)
	for f: int in range(3):
		var ang: float = float(f) * 2.2 + 0.3
		var out: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
		var head: Vector3 = out * rng.randf_range(0.08, 0.20) + Vector3(0.0, rng.randf_range(0.22, 0.42), 0.0)
		_add_tube(b, PackedVector3Array([Vector3(0.0, -0.05, 0.0), head]), PackedFloat32Array([0.007, 0.005]), 3, _with_alpha(green, 0.0), _with_alpha(green, 0.0), 0.0, 0.5)
		for p: int in range(8):
			var pa: float = float(p) / 8.0 * TAU + ang
			var pr: Vector3 = Vector3(cos(pa), 0.0, sin(pa))
			_add_leaf(b, head, (pr + Vector3.UP * (0.30 + 0.25 * float(p % 2))).normalized(), Vector3.UP, 0.095, 0.052, Color(0.80, 0.76, 0.76), Color(1.0, 1.0, 1.0), 0.0, 0.5, 0.10)
		_add_drop(b, head + Vector3(0.0, 0.03, 0.0), Vector3.UP, 0.026, 0.08, Vector3.ZERO, 5, 3, Color(1.0, 0.86, 0.55, 0.9), Color(1.0, 0.92, 0.70, 0.6), 0.5, KIND_DROP)
	return b.commit()


# --- Rocks: stones cut by random planes, one leaning tip each -------------------------------------

static func _build_rock(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var lean: float = rng.randf_range(0.0, TAU)
	_add_stone(b, rng, Vector3(-0.15, 0.30, 0.0), Vector3(1.22, 1.16, 1.02), Vector3(cos(lean), 0.0, sin(lean)) * 0.42, 22, 14)
	var extra: int = 2 + variant % 2
	for i: int in range(extra):
		var a: float = lean + 1.1 + float(i) * TAU / float(extra) + rng.randf_range(-0.3, 0.3)
		var k: float = rng.randf_range(0.42, 0.66)
		var at: Vector3 = Vector3(cos(a) * 1.10, -0.18 + k * 0.3, sin(a) * 0.95)
		_add_stone(b, rng, at, Vector3(k * 1.15, k, k), Vector3(cos(a), 0.0, sin(a)) * (k * 0.3), 14, 9)
	return b.commit()


static func _add_stone(b: Builder, rng: RandomNumberGenerator, center: Vector3, size: Vector3, lean: Vector3, cols: int, rows: int) -> void:
	var planes: Array[Vector4] = []
	for i: int in range(17):
		var y: float = 1.0 - 2.0 * (float(i) + 0.5) / 17.0
		var ang: float = float(i) * 2.39996 + rng.randf_range(-0.35, 0.35)
		var s: float = sqrt(1.0 - y * y)
		var d: Vector3 = (Vector3(cos(ang) * s, y, sin(ang) * s) + Vector3(0.0, rng.randf_range(-0.2, 0.2), 0.0)).normalized()
		planes.append(Vector4(d.x, d.y, d.z, rng.randf_range(0.74, 1.02)))
	var first: int = b.verts.size()
	for ri: int in range(rows + 1):
		var th: float = float(ri) / float(rows) * PI
		for ci: int in range(cols + 1):
			var ph: float = float(ci % cols) / float(cols) * TAU
			var d: Vector3 = Vector3(cos(ph) * sin(th), -cos(th), sin(ph) * sin(th))
			# Soft minimum over the cutting planes keeps worn, slightly rounded edges.
			var acc: float = 0.0
			for pl: Vector4 in planes:
				var facing: float = d.x * pl.x + d.y * pl.y + d.z * pl.z
				if facing > 0.05:
					acc += pow(facing / pl.w, 34.0)
			var rad: float = pow(maxf(acc, 0.0000001), -1.0 / 34.0)
			var p: Vector3 = d * rad
			var up: float = clampf(p.y * 0.5 + 0.5, 0.0, 1.0)
			p = Vector3(p.x * size.x, p.y * size.y, p.z * size.z) + lean * (up * up)
			var ao: float = lerpf(0.78, 1.22, smoothstep(0.10, 0.75, up))
			b.add(center + p, Vector3.UP, Color(ao, ao, ao, 1.0), Vector2.ZERO, 0.0, 0.0)
	b.grid(first, rows, cols)
	_smooth_normals(b, first, rows, cols)


## Area-weighted normals of a closed grid, welded over the seam and both poles.
static func _smooth_normals(b: Builder, first: int, rows: int, cols: int) -> void:
	var stride: int = cols + 1
	var acc: PackedVector3Array = PackedVector3Array()
	acc.resize((rows + 1) * cols)
	for r: int in range(rows):
		for c: int in range(cols):
			var c1: int = (c + 1) % cols
			var p00: Vector3 = b.verts[first + r * stride + c]
			var p01: Vector3 = b.verts[first + r * stride + c + 1]
			var p10: Vector3 = b.verts[first + (r + 1) * stride + c]
			var p11: Vector3 = b.verts[first + (r + 1) * stride + c + 1]
			var n: Vector3 = (p11 - p00).cross(p01 - p10)
			for k: int in [r * cols + c, r * cols + c1, (r + 1) * cols + c, (r + 1) * cols + c1]:
				acc[k] += n
	for r: int in range(rows + 1):
		for c: int in range(cols + 1):
			var n: Vector3 = acc[r * cols + (c % cols)]
			if r == 0:
				n = Vector3.DOWN
			elif r == rows:
				n = Vector3.UP
			b.normals[first + r * stride + c] = n.normalized()


static func _build_pebble(_variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	_add_stone(b, rng, Vector3.ZERO, Vector3(0.16, 0.085, 0.12), Vector3(0.02, 0.0, 0.01), 12, 8)
	return b.commit()


# --- Crystals: cut drops of hardened Gloop --------------------------------------------------------

static func _build_crystal_base(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	_add_stone(b, rng, Vector3(0.0, 0.02, 0.0), Vector3(0.66, 0.30, 0.58), Vector3(0.08, 0.0, 0.05), 18, 10)
	for i: int in range(3):
		var a: float = float(i) * TAU / 3.0 + float(variant) * 0.9 + rng.randf_range(-0.3, 0.3)
		var k: float = rng.randf_range(0.20, 0.32)
		_add_stone(b, rng, Vector3(cos(a) * 0.62, 0.03, sin(a) * 0.58), Vector3(k * 1.2, k * 0.8, k), Vector3(cos(a), 0.0, sin(a)) * (k * 0.25), 12, 7)
	return b.commit()


static func _build_crystal_drops(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var amber: bool = variant % 4 == 3
	var low: Color = Color(0.50, 0.20, 0.10) if amber else Color(0.04, 0.27, 0.36)
	var high: Color = AMBER.lerp(Color(1.0, 0.86, 0.50), 0.35) if amber else TEAL_GLOW.lerp(Color(0.72, 1.0, 0.86), 0.30)
	var accent_low: Color = Color(0.04, 0.27, 0.36) if amber else Color(0.50, 0.20, 0.10)
	var accent_high: Color = TEAL_GLOW if amber else AMBER
	_add_cut_drop(b, Vector3(0.0, 0.14, 0.0), Vector3(rng.randf_range(-0.12, 0.12), 1.0, rng.randf_range(-0.12, 0.12)).normalized(), 0.27, 1.55, low, high, rng)
	var ring: int = 6
	for i: int in range(ring):
		var a: float = float(i) * TAU / float(ring) + rng.randf_range(-0.25, 0.25)
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
		var tall: float = rng.randf_range(0.85, 1.12) if i % 2 == 0 else rng.randf_range(0.42, 0.62)
		var axis: Vector3 = (Vector3.UP + out * rng.randf_range(0.42, 0.75)).normalized()
		# One small drop in the other colour keeps the cluster from looking like one block.
		var accent: bool = i == 1
		_add_cut_drop(b, out * 0.27 + Vector3(0.0, 0.14, 0.0), axis, tall * 0.19, tall, accent_low if accent else low, accent_high if accent else high, rng)
	return b.commit()


## Drop outline cut into flat faces. Each face owns its corners, so its edges stay sharp.
static func _add_cut_drop(b: Builder, foot: Vector3, axis: Vector3, r: float, length: float, low: Color, high: Color, rng: RandomNumberGenerator) -> void:
	var sides: int = 6
	var steps: Array[float] = [0.02, 0.20, 0.46, 0.76, 1.0]
	var side: Vector3 = _side_of(axis)
	var curl: Vector3 = side * (length * rng.randf_range(0.05, 0.12))
	var center: Vector3 = foot + axis * (length * 0.20)
	var turn: float = rng.randf_range(0.0, TAU)
	for ri: int in range(steps.size() - 1):
		var t0: float = steps[ri]
		var t1: float = steps[ri + 1]
		for si: int in range(sides):
			var a0: float = turn + float(si) / float(sides) * TAU
			var a1: float = turn + float(si + 1) / float(sides) * TAU
			var p00: Vector3 = _drop_point(center, axis, side, r, length, curl, t0, a0)
			var p01: Vector3 = _drop_point(center, axis, side, r, length, curl, t0, a1)
			var p10: Vector3 = _drop_point(center, axis, side, r, length, curl, t1, a0)
			var p11: Vector3 = _drop_point(center, axis, side, r, length, curl, t1, a1)
			var mid: float = (a0 + a1) * 0.5
			var radial: Vector3 = side * cos(mid) + axis.cross(side) * sin(mid)
			var n: Vector3 = (p11 - p00).cross(p01 - p10).normalized()
			if n.dot(radial) < 0.0:
				n = -n
			var tone: float = 0.80 + 0.32 * float((si * 2 + ri) % 3) * 0.5
			var c0: Color = _shade(low.lerp(high, t0), tone, 0.34 + 0.30 * t0)
			var c1: Color = _shade(low.lerp(high, t1), tone, 0.34 + 0.30 * t1)
			var i0: int = b.add(p00, n, c0, Vector2(0.5, t0), 0.0, KIND_DROP)
			b.add(p01, n, c0, Vector2(0.5, t0), 0.0, KIND_DROP)
			b.add(p10, n, c1, Vector2(0.5, t1), 0.0, KIND_DROP)
			b.add(p11, n, c1, Vector2(0.5, t1), 0.0, KIND_DROP)
			b.grid(i0, 1, 1)


# --- Fossil: an old creature, half sunken ---------------------------------------------------------

## Spine from the buried tail (t = 0) over the back to the neck (t = 1).
static func _fossil_spine(t: float) -> Vector3:
	return Vector3(0.42 * sin(t * PI * 1.1), 0.02 + 1.28 * pow(sin(clampf(t, 0.0, 1.0) * PI * 0.86), 0.8), lerpf(-1.75, 1.15, t))


static func _build_fossil(_variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var old_bone: Color = Color(0.56, 0.47, 0.37)
	var bone: Color = Color(0.93, 0.87, 0.73)
	var spine: PackedVector3Array = PackedVector3Array()
	var spine_r: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(29):
		var t: float = float(i) / 28.0
		spine.append(_fossil_spine(t))
		# Swellings read as single vertebrae.
		spine_r.append(lerpf(0.035, 0.085, sin(t * PI)) * (1.35 if i % 2 == 0 else 0.85))
	_add_tube(b, spine, spine_r, 8, old_bone, bone, 0.0, 0.0)
	# Back spines, each a small drop leaning towards the tail.
	for i: int in range(7):
		var t: float = 0.26 + 0.09 * float(i)
		var h: float = 0.36 * sin((t - 0.1) * PI)
		_add_drop(b, _fossil_spine(t) + Vector3(0.0, 0.10, 0.0), Vector3(0.0, 1.0, -0.65).normalized(), 0.045, h, Vector3(0.0, 0.0, -0.08), 7, 6, old_bone, bone, 0.0, KIND_BARK)
	for i: int in range(6):
		var t: float = 0.30 + 0.095 * float(i)
		var root: Vector3 = _fossil_spine(t)
		var wide: float = 0.80 * sin((t - 0.02) * PI) * rng.randf_range(0.94, 1.06)
		for s: float in [-1.0, 1.0]:
			# A broken rib here and there tells its age.
			var reach: float = 0.55 if rng.randf() < 0.18 else 1.0
			var pts: PackedVector3Array = PackedVector3Array()
			var radii: PackedFloat32Array = PackedFloat32Array()
			for k: int in range(10):
				var u: float = float(k) / 9.0 * reach
				var a: float = u * PI * 0.80
				pts.append(Vector3(root.x + s * wide * sin(a), root.y * (0.5 + 0.5 * cos(a * 1.12)) - 0.10 * u, root.z - 0.22 * u))
				radii.append(lerpf(0.062, 0.030, u) if k < 9 else 0.010)
			_add_tube(b, pts, radii, 7, bone, old_bone.lerp(bone, 0.4), 0.0, 0.0)
	# Skull: Gloop's drop with a drawn-in snout, resting on the ground.
	var neck: Vector3 = _fossil_spine(1.0)
	var head: Vector3 = Vector3(neck.x + 0.05, 0.42, 1.62)
	var link: PackedVector3Array = PackedVector3Array([neck, neck.lerp(head, 0.5) + Vector3(0.0, 0.05, 0.0), head])
	_add_tube(b, link, PackedFloat32Array([0.07, 0.08, 0.09]), 8, bone, bone, 0.0, 0.0)
	var look: Vector3 = Vector3(0.12, -0.26, 1.0).normalized()
	_add_drop(b, head, look, 0.32, 1.05, Vector3(0.0, -0.06, 0.0), 16, 12, bone, old_bone.lerp(bone, 0.7), 0.0, KIND_BARK)
	var across: Vector3 = Vector3.UP.cross(look).normalized()
	for s: float in [-1.0, 1.0]:
		var socket: Vector3 = (across * s * 0.80 + Vector3.UP * 0.55).normalized()
		_add_drop(b, head + look * 0.10 + socket * 0.265, look, 0.095, 0.26, Vector3.ZERO, 10, 7, Color(0.10, 0.09, 0.10), Color(0.16, 0.13, 0.12), 0.0, KIND_BARK)
		_add_drop(b, head + (across * s * 0.6 + Vector3.UP * 0.75) * 0.27 - look * 0.12, (Vector3.UP * 0.7 - look + across * s * 0.45).normalized(), 0.075, 0.55, Vector3(0.0, 0.14, 0.0), 8, 8, old_bone.lerp(bone, 0.5), bone, 0.0, KIND_BARK)
	return b.commit()


static func _build_fossil_stones(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	for i: int in range(6):
		var a: float = float(i) * TAU / 6.0 + float(variant) * 0.7 + rng.randf_range(-0.3, 0.3)
		var k: float = rng.randf_range(0.20, 0.40)
		_add_stone(b, rng, Vector3(cos(a) * 1.05, 0.02, sin(a) * 1.65 - 0.2), Vector3(k * 1.3, k * 0.7, k), Vector3(cos(a), 0.0, sin(a)) * (k * 0.25), 12, 8)
	return b.commit()


# --- Stone arch: fused, plane-cut blocks with one drawn-in horn ------------------------------------

static func _arch_point(t: float) -> Vector3:
	var a: float = lerpf(-0.14, PI + 0.14, t)
	return Vector3(-2.32 * cos(a), 3.55 * signf(sin(a)) * pow(absf(sin(a)), 0.88), 0.12 * sin(a * 2.0))


static func _arch_radius(t: float) -> float:
	return lerpf(0.50, 0.78, pow(absf(t * 2.0 - 1.0), 1.7))


## Tube of cut blocks along pts, wound like the stones so the rock shader can cull back faces.
static func _add_blocks(b: Builder, rng: RandomNumberGenerator, pts: PackedVector3Array, radii: PackedFloat32Array, per_block: int, cols: int, low: float, high: float) -> void:
	var first: int = b.verts.size()
	var last: int = pts.size() - 1
	var cuts: Array[Vector2] = []
	for i: int in range(last + 1):
		if i % per_block == 0:
			cuts.clear()
			for c: int in range(6):
				cuts.append(Vector2(float(c) / 6.0 * TAU + rng.randf_range(-0.32, 0.32), rng.randf_range(0.86, 1.10)))
		var dir: Vector3 = (pts[mini(i + 1, last)] - pts[maxi(i - 1, 0)]).normalized()
		var side: Vector3 = Vector3.BACK
		var fwd: Vector3 = side.cross(dir).normalized()
		var seam: bool = i % per_block == 0 and i > 0 and i < last
		for s: int in range(cols + 1):
			var ang: float = float(s % cols) / float(cols) * TAU
			var acc: float = 0.0
			for cut: Vector2 in cuts:
				var facing: float = cos(ang - cut.x)
				if facing > 0.05:
					acc += pow(facing / cut.y, 18.0)
			var rr: float = radii[i] * minf(pow(maxf(acc, 0.000001), -1.0 / 18.0), 1.25) * (0.88 if seam else 1.0)
			var p: Vector3 = pts[i] + (side * cos(ang) + fwd * sin(ang)) * rr
			var tone: float = lerpf(low, high, smoothstep(0.0, 1.6, p.y)) * (0.66 if seam else 1.0)
			b.add(p, Vector3.UP, Color(tone, tone, tone, 1.0), Vector2.ZERO, 0.0, 0.0)
	b.grid(first, last, cols)
	_smooth_normals(b, first, last, cols)


static func _build_arch(_variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var pts: PackedVector3Array = PackedVector3Array()
	var radii: PackedFloat32Array = PackedFloat32Array()
	var rings: int = 33
	for i: int in range(rings + 1):
		var t: float = float(i) / float(rings)
		pts.append(_arch_point(t))
		radii.append(_arch_radius(t) * rng.randf_range(0.96, 1.05))
	_add_blocks(b, rng, pts, radii, 3, 14, 0.80, 1.20)
	# The horn: Gloop's drawn-in tip sweeping off the crown.
	var horn: PackedVector3Array = PackedVector3Array()
	var horn_r: PackedFloat32Array = PackedFloat32Array()
	var root: Vector3 = _arch_point(0.44)
	for i: int in range(7):
		var t: float = float(i) / 6.0
		horn.append(root + Vector3(0.95 * t + 0.35 * t * t, 0.10 + 0.95 * t - 0.12 * t * t, 0.0))
		horn_r.append(0.50 * pow(1.0 - t, 0.85) + 0.012)
	_add_blocks(b, rng, horn, horn_r, 6, 10, 1.0, 1.20)
	for foot: float in [-1.0, 1.0]:
		for i: int in range(2):
			var k: float = rng.randf_range(0.46, 0.66)
			var at: Vector3 = Vector3(foot * (2.55 + 0.25 * float(i)), 0.10, (0.62 if i == 0 else -0.60) * rng.randf_range(0.85, 1.1))
			_add_stone(b, rng, at, Vector3(k * 1.15, k, k), Vector3(foot * k * 0.3, 0.0, 0.0), 14, 9)
	return b.commit()


static func _build_arch_leaves(variant: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var b: Builder = Builder.new()
	var pal: Array = TREE_PALETTES[0 if variant != 1 else 2]
	var deep: Color = pal[0] as Color
	var mid: Color = pal[1] as Color
	var light: Color = pal[2] as Color
	var accent: Color = pal[3] as Color
	# Shingled leaves ride on the back of the arch, densest at the crown.
	for i: int in range(120):
		var t: float = clampf(0.5 + rng.randfn(0.0, 0.14), 0.24, 0.76)
		var along: Vector3 = (_arch_point(t + 0.02) - _arch_point(t - 0.02)).normalized()
		var outward: Vector3 = Vector3.BACK.cross(along).normalized()
		if outward.dot(_arch_point(t) - Vector3(0.0, 1.0, 0.0)) < 0.0:
			outward = -outward
		var around: float = rng.randf_range(-1.15, 1.15)
		var vol: Vector3 = (outward * cos(around) + Vector3.BACK * sin(around)).normalized()
		var p: Vector3 = _arch_point(t) + vol * (_arch_radius(t) * 0.80)
		var dir: Vector3 = (Vector3.DOWN * 0.55 + vol * 0.55 + Vector3(signf(t - 0.5) * 0.35, 0.0, sin(around) * 0.6)
			+ Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.1, 0.35), rng.randf_range(-0.3, 0.3))).normalized()
		var col: Color = deep.lerp(mid, rng.randf_range(0.35, 1.0)).lerp(light, maxf(vol.y, 0.0) * 0.55)
		if rng.randf() < 0.10:
			col = col.lerp(accent, 0.65)
		_add_card(b, rng, p, (vol + dir * 0.5).normalized(), vol, rng.randf_range(0.62, 0.90), _shade(col, rng.randf_range(0.86, 1.12)), 0.25)
	# Short dew vines hang from the vault, well above the heads of passers-by.
	for i: int in range(6):
		var t: float = lerpf(0.30, 0.70, (float(i) + rng.randf_range(0.2, 0.8)) / 6.0)
		var top: Vector3 = _arch_point(t) + Vector3(0.0, -_arch_radius(t) * 0.85, rng.randf_range(-0.25, 0.25))
		var end: Vector3 = top + Vector3(0.0, -rng.randf_range(0.30, 0.62), 0.0)
		_add_tube(b, PackedVector3Array([top, end]), PackedFloat32Array([0.018, 0.011]), 3, _with_alpha(mid, 0.0), _with_alpha(light, 0.0), 0.0, 0.8)
		for s: float in [-1.0, 1.0]:
			_add_leaf(b, top.lerp(end, 0.45), Vector3(s, -0.7, 0.2).normalized(), Vector3(0.0, 0.4, 1.0).normalized(), 0.17, 0.10, mid, light, 0.0, 0.4, 0.2)
		_add_drop(b, end, Vector3.UP, 0.062, 0.22, Vector3.ZERO, 5, 4, _with_alpha(TEAL_GLOW, 1.0), _with_alpha(TEAL_GLOW, 0.5), 0.8, KIND_DROP)
	return b.commit()
