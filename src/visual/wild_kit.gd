class_name WildKit
extends RefCounted

## Plants of the far land, made from the same drops, tubes and leaf cards as FloraKit.
## Every species has three levels: 0 close by, 1 middle distance, 2 a few triangles far away.

const Kit: Script = preload("res://src/visual/flora_kit.gd")

enum Kind { LEAF, PALM, GIANT, ACACIA, FIR, SUCCULENT, EMBER, STILT, CRYSTAL, LIGHTCAP, ROCK, FERN, SHRUB, BLOOM, REED }

const VARIANTS: Dictionary = {
	Kind.LEAF: 6, Kind.PALM: 3, Kind.GIANT: 2, Kind.ACACIA: 3, Kind.FIR: 3, Kind.SUCCULENT: 3,
	Kind.EMBER: 3, Kind.STILT: 2, Kind.CRYSTAL: 4, Kind.LIGHTCAP: 4, Kind.ROCK: 4, Kind.FERN: 3,
	Kind.SHRUB: 3, Kind.BLOOM: 4, Kind.REED: 3,
}

## Dark inside, body, lit tip, single ripe clusters.
const GIANT_PAL: Array = [Color(0.04, 0.17, 0.11), Color(0.10, 0.34, 0.17), Color(0.30, 0.56, 0.22), Color(0.86, 0.46, 0.40)]
const GOLD_PAL: Array = [Color(0.30, 0.22, 0.09), Color(0.62, 0.45, 0.13), Color(0.90, 0.70, 0.26), Color(0.96, 0.52, 0.24)]
const SWAMP_PAL: Array = [Color(0.05, 0.15, 0.15), Color(0.13, 0.30, 0.25), Color(0.36, 0.52, 0.33), Color(0.55, 0.42, 0.62)]

static var _meshes: Dictionary = {}


static func mesh(kind: int, variant: int, level: int) -> ArrayMesh:
	var v: int = posmod(variant, int(VARIANTS[kind]))
	var key: Vector3i = Vector3i(kind, v, level)
	if not _meshes.has(key):
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = hash("wild_%d_%d" % [kind, v])
		_meshes[key] = _make(kind, v, level, rng)
	return _meshes[key] as ArrayMesh


static func material(kind: int) -> Material:
	return FloraKit.rock_material() if kind == Kind.ROCK else FloraKit.foliage_material()


static func _make(kind: int, v: int, level: int, rng: RandomNumberGenerator) -> ArrayMesh:
	match kind:
		Kind.LEAF:
			if level == 0:
				return FloraKit.tree_mesh(v)
			if level == 1:
				rng.seed = hash("tree_%d" % v)
				return Kit._build_tree(v, rng, 1)
			return _blob_tree(rng, FloraKit.TREE_PALETTES[v], [Vector3(2.5, 1.55, 2.5), Vector3(1.75, 2.1, 1.75), Vector3(3.0, 1.05, 3.0)][[0, 1, 2, 1, 0, 2][v]], [3.2, 4.2, 2.5][[0, 1, 2, 1, 0, 2][v]], 0.22)
		Kind.PALM:
			if level == 0:
				return FloraKit.palm_mesh(v)
			rng.seed = hash("palm_%d" % v)
			return Kit._build_palm(v, rng, 1)
		Kind.GIANT:
			return _giant(rng, level)
		Kind.ACACIA:
			return _acacia(rng, level)
		Kind.FIR:
			return _fir(rng, v, level)
		Kind.SUCCULENT:
			return _succulent(rng, v, level)
		Kind.EMBER:
			return _ember(rng, level)
		Kind.STILT:
			return _stilt(rng, level)
		Kind.CRYSTAL:
			return _spire(rng, v, level)
		Kind.LIGHTCAP:
			if level == 0:
				return FloraKit.make_mushroom(v).mesh as ArrayMesh
			return _cap(rng, v)
		Kind.ROCK:
			return Kit._cached("rock", v, FloraKit.ROCK_VARIANTS, Kit._build_rock)
		Kind.FERN:
			return FloraKit.fern_mesh(v)
		Kind.SHRUB:
			return FloraKit.shrub_mesh(v)
		Kind.BLOOM:
			return Kit._cached("flowers", v, FloraKit.FLOWER_VARIANTS, Kit._build_flowers)
		_:
			return Kit._cached("reeds", v, FloraKit.REED_VARIANTS, Kit._build_reeds)


## Crown as one lumpy dome on a stick, only ever a few pixels tall.
static func _blob_tree(rng: RandomNumberGenerator, pal: Array, half: Vector3, middle_y: float, trunk_r: float) -> ArrayMesh:
	var b: FloraKit.Builder = FloraKit.Builder.new()
	Kit._add_tube(b, PackedVector3Array([Vector3(0.0, -0.4, 0.0), Vector3(0.0, middle_y, 0.0)]), PackedFloat32Array([trunk_r, trunk_r * 0.7]), 3, Color(0.42, 0.35, 0.28, 0.0), Color(0.42, 0.35, 0.28, 0.0), 0.0, 0.0)
	_add_dome(b, rng, Vector3(0.0, middle_y, 0.0), half, pal)
	return b.commit()


static func _add_dome(b: FloraKit.Builder, rng: RandomNumberGenerator, c: Vector3, half: Vector3, pal: Array) -> void:
	var first: int = b.verts.size()
	var segs: int = 7
	var ys: Array[float] = [-0.95, -0.35, 0.45, 1.0]
	for ri: int in range(4):
		var ring: float = sqrt(maxf(0.0, 1.0 - ys[ri] * ys[ri])) if ri < 3 else 0.05
		for si: int in range(segs + 1):
			var a: float = float(si % segs) / float(segs) * TAU + float(ri) * 0.4
			var lump: float = 1.0 + 0.16 * sin(a * 3.0 + float(ri) * 2.0 + float(rng.seed % 7))
			var out: Vector3 = Vector3(cos(a) * ring * lump, ys[ri], sin(a) * ring * lump)
			var col: Color = (pal[0] as Color).lerp(pal[1] as Color, clampf(float(ri) * 0.8, 0.0, 1.0)).lerp(pal[2] as Color, 0.35 * float(ri) / 3.0)
			# Leaves have gaps and shade; a closed dome would look too bright without this.
			b.add(c + out * half, (out + Vector3.UP * 0.25).normalized(), Kit._shade(col, 0.86), Vector2(0.55, 0.72), 0.5, FloraKit.KIND_LEAF)
	b.grid(first, 3, segs)


static func _bark(level: int) -> int:
	return [11, 5, 3][level]


static func _curve(from: Vector3, to: Vector3, bow: Vector3, steps: int) -> PackedVector3Array:
	var pts: PackedVector3Array = PackedVector3Array()
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		pts.append(from.lerp(to, t) + bow * sin(t * PI))
	return pts


static func _taper(r0: float, r1: float, steps: int, foot: float = 0.0) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		out.append(lerpf(r0, r1, t) + foot * pow(1.0 - t, 5.0))
	return out


## A crown of several billows, or domes far away.
static func _crown(b: FloraKit.Builder, rng: RandomNumberGenerator, lobes: Array, pal: Array, level: int, card: float) -> void:
	var low: float = INF
	var high: float = -INF
	var middle: Vector3 = Vector3.ZERO
	for l: Array in lobes:
		low = minf(low, (l[0] as Vector3).y - (l[1] as Vector3).y)
		high = maxf(high, (l[0] as Vector3).y + (l[1] as Vector3).y)
		middle += (l[0] as Vector3) / float(lobes.size())
	for l: Array in lobes:
		if level == 2:
			_add_dome(b, rng, l[0], l[1], pal)
		else:
			Kit._add_billow(b, rng, l[0], l[1], middle, low, high, pal, card * (1.0 if level == 0 else 1.75), level > 0)


# --- Sky tree of the mist jungle: buttress roots, bare stem, crown in storeys ----------------------

static func _giant(rng: RandomNumberGenerator, level: int) -> ArrayMesh:
	var b: FloraKit.Builder = FloraKit.Builder.new()
	var low: Color = Color(0.40, 0.36, 0.30, 0.9)
	var high: Color = Color(0.52, 0.47, 0.38, 0.1)
	var top: Vector3 = Vector3(rng.randf_range(-0.8, 0.8), 13.0, rng.randf_range(-0.8, 0.8))
	var bow: Vector3 = Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5))
	var steps: int = [12, 4, 2][level]
	Kit._add_tube(b, _curve(Vector3(0.0, -0.6, 0.0), top, bow, steps), _taper(0.62, 0.30, steps, 0.55), _bark(level), low, high, 0.0, 0.15, FloraKit.KIND_BARK, 0.22 if level == 0 else 0.0)
	if level < 2:
		for i: int in range(6 if level == 0 else 3):
			var a: float = float(i) * TAU / 6.0 + rng.randf_range(-0.2, 0.2)
			var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
			var foot: Vector3 = out * rng.randf_range(1.9, 2.8) + Vector3(0.0, -0.5, 0.0)
			Kit._add_tube(b, _curve(foot, out * 0.25 + Vector3(0.0, rng.randf_range(2.2, 3.4), 0.0), -out * 0.45 + Vector3(0.0, -0.25, 0.0), 5), _taper(0.16, 0.24, 5), 5, low, low, 0.0, 0.0)
	var lobes: Array = [[top + Vector3(0.0, 1.3, 0.0), Vector3(3.0, 1.3, 3.0)]]
	for i: int in range(5):
		var a: float = float(i) * TAU / 5.0 + rng.randf_range(-0.25, 0.25)
		lobes.append([top + Vector3(cos(a) * 3.3, rng.randf_range(-0.9, 0.6), sin(a) * 3.3), Vector3(2.2, 0.95, 2.2)])
	for i: int in range(2):
		var a: float = rng.randf_range(0.0, TAU)
		lobes.append([top.lerp(Vector3.ZERO, 0.28 + 0.16 * float(i)) + Vector3(cos(a) * 2.1, 0.0, sin(a) * 2.1), Vector3(1.6, 0.7, 1.6)])
	if level == 0:
		for l: Array in lobes:
			var c: Vector3 = l[0]
			var root: Vector3 = Vector3(top.x, minf(top.y, c.y - 1.2), top.z).lerp(Vector3(0.0, c.y - 1.2, 0.0), 0.15)
			Kit._add_tube(b, _curve(root, c, Vector3(0.0, -0.4, 0.0), 5), _taper(0.22, 0.04, 5), 6, high, high, 0.1, 0.3)
	_crown(b, rng, lobes, GIANT_PAL, level, 1.75)
	if level == 0:
		# Vines with a lit drop at the end.
		for i: int in range(9):
			var l: Array = lobes[1 + i % 7]
			var from: Vector3 = (l[0] as Vector3) + Vector3(rng.randf_range(-1.4, 1.4), -0.5, rng.randf_range(-1.4, 1.4))
			var end: Vector3 = from + Vector3(rng.randf_range(-0.3, 0.3), -rng.randf_range(2.5, 6.5), rng.randf_range(-0.3, 0.3))
			Kit._add_tube(b, _curve(from, end, Vector3(0.2, 0.0, 0.1), 4), _taper(0.035, 0.020, 4), 3, GIANT_PAL[1], GIANT_PAL[2], 0.4, 1.6)
			Kit._add_drop(b, end, Vector3.UP, 0.10, 0.34, Vector3.ZERO, 8, 6, Color(0.16, 0.86, 0.74, 1.0), Color(0.50, 1.0, 0.86, 0.6), 1.6, FloraKit.KIND_DROP)
	return b.commit()


# --- Parasol tree of the golden steppe -------------------------------------------------------------

static func _acacia(rng: RandomNumberGenerator, level: int) -> ArrayMesh:
	var b: FloraKit.Builder = FloraKit.Builder.new()
	var bark: Color = Color(0.46, 0.34, 0.25, 0.0)
	var fork: Vector3 = Vector3(rng.randf_range(-0.3, 0.3), 1.7, rng.randf_range(-0.3, 0.3))
	Kit._add_tube(b, _curve(Vector3(0.0, -0.3, 0.0), fork, Vector3(0.15, 0.0, 0.1), 4), _taper(0.20, 0.15, 4, 0.16), _bark(level), bark, bark, 0.0, 0.1)
	var lobes: Array = []
	var turn: float = rng.randf_range(0.0, TAU)
	for i: int in range(5):
		var a: float = turn + float(i) * TAU / 5.0 + rng.randf_range(-0.3, 0.3)
		var c: Vector3 = Vector3(cos(a) * rng.randf_range(1.5, 2.2), rng.randf_range(3.5, 4.2), sin(a) * rng.randf_range(1.5, 2.2))
		if level < 2:
			Kit._add_tube(b, _curve(fork, c + Vector3(0.0, -0.05, 0.0), Vector3(c.x, -0.8, c.z) * 0.13, 5 if level == 0 else 2), _taper(0.11, 0.03, 5 if level == 0 else 2), 6 if level == 0 else 3, bark, bark, 0.1, 0.35)
		lobes.append([c, Vector3(1.45, 0.36, 1.45)])
	lobes.append([Vector3(0.0, 4.35, 0.0), Vector3(1.6, 0.40, 1.6)])
	_crown(b, rng, lobes, GOLD_PAL, level, 0.95)
	return b.commit()


# --- Bell fir of the ice peaks: hanging fronds in tiers, snow on their backs -----------------------

static func _fir(rng: RandomNumberGenerator, v: int, level: int) -> ArrayMesh:
	var b: FloraKit.Builder = FloraKit.Builder.new()
	var tall: float = [6.4, 8.2, 4.8][v]
	var bark: Color = Color(0.36, 0.29, 0.26, 0.0)
	Kit._add_tube(b, PackedVector3Array([Vector3(0.0, -0.4, 0.0), Vector3(0.0, tall * 0.5, 0.0), Vector3(0.0, tall, 0.0)]), PackedFloat32Array([0.24, 0.13, 0.02]), _bark(level), bark, bark, 0.0, 0.2)
	var deep: Color = [Color(0.06, 0.22, 0.24), Color(0.05, 0.20, 0.19), Color(0.08, 0.25, 0.28)][v]
	var snow: Color = Color(0.84, 0.92, 0.98)
	var tiers: int = [9, 6, 3][level]
	for ti: int in range(tiers):
		var t: float = float(ti) / float(tiers)
		var y: float = lerpf(0.9, tall * 0.96, pow(t, 0.9))
		var reach: float = lerpf(2.15, 0.45, t) * (tall / 6.4)
		if level == 2:
			# Plain tent rings.
			var first: int = b.verts.size()
			for ri: int in range(2):
				for si: int in range(7):
					var a: float = float(si % 6) / 6.0 * TAU + t * 3.0
					var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
					var at: Vector3 = Vector3(0.0, y - 0.45 * reach, 0.0) + out * reach * 0.80 if ri == 0 else Vector3(0.0, y + reach * 0.95, 0.0) + out * 0.04
					b.add(at, (out + Vector3.UP * 0.7).normalized(), deep.lerp(snow, 0.30 if ri == 0 else 0.55), Vector2(0.55, 0.72), 0.2, FloraKit.KIND_LEAF)
			b.grid(first, 1, 6)
			continue
		var count: int = (9 if level == 0 else 6) - (3 if t > 0.7 and level == 0 else 0)
		for i: int in range(count):
			var yaw: float = float(i) / float(count) * TAU + float(ti) * 1.3 + rng.randf_range(-0.2, 0.2)
			var c_tip: Color = deep.lerp(snow, rng.randf_range(0.45, 0.85))
			Kit._add_palm_frond(b, rng, Vector3(0.0, y, 0.0), yaw, reach * rng.randf_range(0.9, 1.1), 0.05 + 0.35 * t, 0.95, deep.lerp(snow, 0.12), c_tip, FloraKit.UV_FERN, 0.36 if level == 0 else 0.55, 4 if level == 0 else 2)
	if level == 0:
		for i: int in range(5):
			var a: float = float(i) * 2.4
			var y: float = lerpf(1.2, tall * 0.7, float(i) / 5.0)
			var r: float = lerpf(1.6, 0.6, float(i) / 5.0) * (tall / 6.4)
			Kit._add_drop(b, Vector3(cos(a) * r, y - 0.55, sin(a) * r), Vector3.UP, 0.07, 0.24, Vector3.ZERO, 8, 6, Color(0.55, 0.86, 1.0, 1.0), Color(0.85, 0.97, 1.0, 0.6), 0.4, FloraKit.KIND_DROP)
	return b.commit()


# --- Water drops of the canyons: swollen ribbed bodies with a blossom on top -----------------------

static func _succulent(rng: RandomNumberGenerator, v: int, level: int) -> ArrayMesh:
	var b: FloraKit.Builder = FloraKit.Builder.new()
	var low: Color = [Color(0.12, 0.34, 0.30), Color(0.20, 0.38, 0.24), Color(0.30, 0.26, 0.36)][v]
	var high: Color = [Color(0.38, 0.66, 0.52), Color(0.56, 0.68, 0.34), Color(0.66, 0.50, 0.62)][v]
	var segs: int = [16, 8, 5][level]
	var rings: int = [12, 5, 3][level]
	var main: float = [3.6, 2.2, 2.9][v]
	Kit._add_drop(b, Vector3(0.0, main * 0.24, 0.0), Vector3.UP, main * 0.17, main, Vector3(0.12, 0.0, 0.08) * main, segs, rings, low, high, 0.06, FloraKit.KIND_CAP)
	for i: int in range([3, 5, 2][v] if level < 2 else 2):
		var a: float = float(i) * 2.2 + rng.randf_range(-0.3, 0.3)
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
		var k: float = main * rng.randf_range(0.34, 0.58)
		Kit._add_drop(b, out * main * 0.20 + Vector3(0.0, k * 0.22, 0.0), (Vector3.UP + out * 0.42).normalized(), k * 0.19, k, Vector3(0.0, k * 0.12, 0.0), segs, rings, low, high, 0.08, FloraKit.KIND_CAP)
	if level == 0:
		var tip: Vector3 = Vector3(0.12, 0.0, 0.08) * main + Vector3(0.0, main * 0.95, 0.0)
		for i: int in range(7):
			var a: float = float(i) / 7.0 * TAU
			var out: Vector3 = Vector3(cos(a), 0.55, sin(a)).normalized()
			Kit._add_leaf(b, tip, out, Vector3.UP, 0.34, 0.20, Color(0.90, 0.30, 0.36), Color(1.0, 0.72, 0.46), 0.3, 0.1, 0.1)
		Kit._add_drop(b, tip + Vector3(0.0, 0.05, 0.0), Vector3.UP, 0.08, 0.20, Vector3.ZERO, 8, 6, Color(1.0, 0.72, 0.24, 1.0), Color(1.0, 0.90, 0.55, 0.8), 0.1, FloraKit.KIND_DROP)
	return b.commit()


# --- Ember tree of the ash fields: charred limbs that hold glowing sap ------------------------------

static func _ember(rng: RandomNumberGenerator, level: int) -> ArrayMesh:
	var b: FloraKit.Builder = FloraKit.Builder.new()
	var coal: Color = Color(0.17, 0.14, 0.14, 0.0)
	var top: Vector3 = Vector3(rng.randf_range(-0.7, 0.7), 3.0, rng.randf_range(-0.7, 0.7))
	var bow: Vector3 = Vector3(rng.randf_range(-0.7, 0.7), 0.0, rng.randf_range(-0.7, 0.7))
	var steps: int = [8, 3, 2][level]
	var stem: PackedVector3Array = _curve(Vector3(0.0, -0.3, 0.0), top, bow, steps)
	Kit._add_tube(b, stem, _taper(0.24, 0.10, steps, 0.22), _bark(level), coal, coal, 0.0, 0.1, FloraKit.KIND_BARK, 0.25 if level == 0 else 0.0)
	for i: int in range([8, 6, 4][level]):
		var a: float = float(i) * 2.39996 + rng.randf_range(-0.3, 0.3)
		var from: Vector3 = stem[steps].lerp(stem[maxi(0, steps - 3)], float(i % 4) / 4.0)
		var end: Vector3 = from + Vector3(cos(a) * rng.randf_range(1.0, 1.9), rng.randf_range(0.6, 1.9), sin(a) * rng.randf_range(1.0, 1.9))
		var parts: int = [5, 2, 1][level]
		Kit._add_tube(b, _curve(from, end, Vector3(cos(a), -0.7, sin(a)) * 0.30, parts), _taper(0.10, 0.018, parts), [6, 3, 3][level], coal, coal, 0.1, 0.3)
		if level < 2:
			Kit._add_drop(b, end + Vector3(0.0, -0.10, 0.0), Vector3.UP, 0.13, 0.42, Vector3.ZERO, 9 if level == 0 else 5, 7 if level == 0 else 3, Color(1.0, 0.34, 0.08, 1.0), Color(1.0, 0.72, 0.26, 0.8), 0.3, FloraKit.KIND_DROP)
	return b.commit()


# --- Stilt tree of the glimmer swamp ---------------------------------------------------------------

static func _stilt(rng: RandomNumberGenerator, level: int) -> ArrayMesh:
	var b: FloraKit.Builder = FloraKit.Builder.new()
	var bark: Color = Color(0.38, 0.34, 0.32, 0.6)
	var knee: Vector3 = Vector3(0.0, 1.9, 0.0)
	var top: Vector3 = Vector3(rng.randf_range(-0.6, 0.6), 4.2, rng.randf_range(-0.6, 0.6))
	Kit._add_tube(b, _curve(knee, top, Vector3(0.2, 0.0, 0.2), 4 if level == 0 else 1), _taper(0.24, 0.13, 4 if level == 0 else 1), _bark(level), bark, bark, 0.0, 0.1)
	for i: int in range([7, 5, 3][level]):
		var a: float = float(i) / float([7, 5, 3][level]) * TAU + rng.randf_range(-0.2, 0.2)
		var foot: Vector3 = Vector3(cos(a) * rng.randf_range(1.2, 1.8), -1.0, sin(a) * rng.randf_range(1.2, 1.8))
		var parts: int = [6, 3, 1][level]
		Kit._add_tube(b, _curve(foot, knee + Vector3(0.0, rng.randf_range(-0.3, 0.3), 0.0), Vector3(foot.x, 1.1, foot.z) * 0.32, parts), _taper(0.05, 0.12, parts), [6, 3, 3][level], bark, bark, 0.0, 0.0)
	var lobes: Array = [[top + Vector3(0.0, 0.6, 0.0), Vector3(1.6, 0.85, 1.6)]]
	for i: int in range(4):
		var a: float = float(i) * TAU / 4.0 + 0.5
		lobes.append([top + Vector3(cos(a) * 1.6, rng.randf_range(-0.4, 0.3), sin(a) * 1.6), Vector3(1.15, 0.65, 1.15)])
	_crown(b, rng, lobes, SWAMP_PAL, level, 1.1)
	if level == 0:
		for i: int in range(10):
			var l: Array = lobes[i % 5]
			var from: Vector3 = (l[0] as Vector3) + Vector3(rng.randf_range(-0.9, 0.9), -0.4, rng.randf_range(-0.9, 0.9))
			var end: Vector3 = from + Vector3(0.0, -rng.randf_range(0.8, 2.2), 0.0)
			Kit._add_tube(b, PackedVector3Array([from, end]), PackedFloat32Array([0.02, 0.012]), 3, SWAMP_PAL[1], SWAMP_PAL[2], 0.4, 1.0)
			Kit._add_drop(b, end, Vector3.UP, 0.07, 0.26, Vector3.ZERO, 8, 6, Color(0.40, 0.95, 0.62, 1.0), Color(0.80, 1.0, 0.70, 0.7), 1.0, FloraKit.KIND_DROP)
	return b.commit()


# --- Spires of the crystal highland ----------------------------------------------------------------

static func _spire(rng: RandomNumberGenerator, v: int, level: int) -> ArrayMesh:
	if level == 0:
		return Kit._cached("crystal_drops", v, FloraKit.CRYSTAL_VARIANTS, Kit._build_crystal_drops)
	var b: FloraKit.Builder = FloraKit.Builder.new()
	var high: Color = Color(1.0, 0.68, 0.28, 0.5) if v == 3 else Color(0.32, 0.90, 0.78, 0.5)
	var low: Color = Color(0.50, 0.20, 0.10, 0.4) if v == 3 else Color(0.04, 0.27, 0.36, 0.4)
	Kit._add_drop(b, Vector3(0.0, 0.42, 0.0), Vector3.UP, 0.27, 1.55, Vector3.ZERO, 5, 3, low, high, 0.0, FloraKit.KIND_DROP)
	for i: int in range(3 if level == 1 else 1):
		var a: float = float(i) * 2.1 + rng.randf_range(-0.3, 0.3)
		var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
		Kit._add_drop(b, out * 0.35 + Vector3(0.0, 0.3, 0.0), (Vector3.UP + out * 0.6).normalized(), 0.18, 0.95, Vector3.ZERO, 4, 3, low, high, 0.0, FloraKit.KIND_DROP)
	return b.commit()


static func _cap(rng: RandomNumberGenerator, v: int) -> ArrayMesh:
	var b: FloraKit.Builder = FloraKit.Builder.new()
	var warm: bool = v % 2 == 1
	var body: Color = Color(0.78, 0.32, 0.34, 0.1) if warm else Color(0.10, 0.52, 0.52, 0.1)
	var rim: Color = Color(1.0, 0.70, 0.38, 0.25) if warm else Color(0.62, 0.90, 0.66, 0.25)
	Kit._add_tube(b, PackedVector3Array([Vector3(0.0, -0.1, 0.0), Vector3(0.2, 2.1, 0.0)]), PackedFloat32Array([0.20, 0.13]), 4, Color(0.6, 0.55, 0.5, 0.5), Color(0.9, 0.8, 0.7, 0.5), 0.0, 0.2)
	var first: int = b.verts.size()
	for ri: int in range(4):
		var t: float = float(ri) / 3.0
		for si: int in range(9):
			var a: float = float(si % 8) / 8.0 * TAU
			var out: Vector3 = Vector3(cos(a), 0.0, sin(a))
			var r: float = 1.08 * pow(1.0 - t, 0.8)
			b.add(Vector3(0.2, 1.95 + 1.25 * t * t + 0.25 * t, 0.0) + out * r, (out + Vector3.UP * (0.4 + t)).normalized(), rim.lerp(body, smoothstep(0.0, 0.5, t)), Vector2(float(si) / 8.0 * 5.0, t), 0.3, FloraKit.KIND_CAP)
	b.grid(first, 3, 8)
	return b.commit()
