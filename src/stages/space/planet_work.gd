class_name PlanetWork
extends RefCounted

## What the captain's tools leave on a planet, and where: lakes of ice asteroids, volcanoes, groves and
## herds stay around the place over which the ship hovered. A new climate spreads from there around the globe.

const MOST: Dictionary = {"flora": 9, "fauna": 9, "lake": 3, "volcano": 3}
## Free ground around a lake or a volcano, in radians.
const ROOM: float = 0.43
const GROUND: float = 6.48
const LOOKS: Array[String] = ["deep_color", "shallow_color", "shore_color", "low_color", "high_color", "rock_color", "peak_color", "sea", "cap", "sea_glow", "sea_rough", "dunes", "frost"]
const FRONT_SPEED: float = 1.15
const GROW_SECONDS: float = 1.5
const FALL_SECONDS: float = 0.75
const WORLD: String = "res://src/shaders/planet_world.gdshader"

static var _beasts: Array[ArrayMesh] = []
static var _cone: ArrayMesh = null
static var _smoke: ArrayMesh = null
static var _drop: ArrayMesh = null
static var _beast_mats: Array[ShaderMaterial] = []

## What comes up right now: kind, or empty.
var fresh: String = ""
var _age: float = 0.0
var _front: float = 9.0
var _from: Vector3 = Vector3.UP
var _glow: Color = Color.BLACK
var _old: Dictionary = {}
var _mat: ShaderMaterial = null
var _planet: Dictionary = {}
var _risers: Array[Node3D] = []
## Time for the herds, and how frightened each sort is.
var _clock: float = 0.0
var _fright: Array[float] = [0.0, 0.0, 0.0]
var _packs: Array[MultiMeshInstance3D] = []
## The herd that has just been settled, until the next look at the planet.
var newest_pack: MultiMeshInstance3D = null


## Places of one kind as [direction, sort], the oldest first. Whatever a save holds, only usable ones come out.
static func places(p: Dictionary, kind: String) -> Array:
	var out: Array = []
	var marks: Variant = p.get("marks")
	var flat: Variant = (marks as Dictionary).get(kind) if marks is Dictionary else null
	if not (flat is Array):
		return out
	for i: int in range(0, mini((flat as Array).size(), int(MOST[kind]) * 4) - 3, 4):
		var four: Array = (flat as Array).slice(i, i + 4)
		if four.all(func(n: Variant) -> bool: return n is int or (n is float and is_finite(n as float))):
			var dir: Vector3 = Vector3(four[0], four[1], four[2])
			if dir.length() > 0.5 and dir.length() < 2.0:
				out.append([dir.normalized(), clampi(int(four[3]), 0, 2)])
	return out


## Plain numbers, so that every save can hold them. The oldest place makes room for the newest.
static func mark(p: Dictionary, kind: String, dir: Vector3, sort: int = 0) -> void:
	var flat: Array = []
	for one: Array in (places(p, kind) + [[dir.normalized(), sort]]).slice(-int(MOST[kind])):
		var at: Vector3 = one[0]
		flat.append_array([snappedf(at.x, 0.0001), snappedf(at.y, 0.0001), snappedf(at.z, 0.0001), int(one[1])])
	if not (p.get("marks") is Dictionary):
		p["marks"] = {}
	p["marks"][kind] = flat


static func directions(p: Dictionary, kind: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for one: Array in places(p, kind):
		out.append(one[0])
	return out


## The place nearest to `want` with room around it, on land or water.
static func free_spot(want: Vector3, taken: Array[Vector3], gap: float = ROOM) -> Vector3:
	want = want.normalized()
	var side: Vector3 = want.cross(Vector3.RIGHT if absf(want.y) > 0.9 else Vector3.UP).normalized()
	var front: Vector3 = want.cross(side)
	for i: int in range(420):
		var away: float = acos(1.0 - 2.0 * float(i) / 420.0)
		var dir: Vector3 = want * cos(away) + (side * cos(float(i) * 2.39996) + front * sin(float(i) * 2.39996)) * sin(away)
		if taken.all(func(other: Vector3) -> bool: return dir.angle_to(other) >= gap):
			return dir
	return want


## Starts the change at `from`, in the planet's own space. `kind` is what comes up there.
func start(p: Dictionary, from: Vector3, glow: Color, look: Material, kind: String = "") -> void:
	fresh = kind
	_planet = p
	_age = -FALL_SECONDS if kind == "lake" else 0.0
	if _front > PI:
		_old = {}
		if look is ShaderMaterial and (look as ShaderMaterial).shader != null and (look as ShaderMaterial).shader.resource_path == WORLD:
			for key: String in LOOKS:
				_old[key] = (look as ShaderMaterial).get_shader_parameter(key)
		_from = from.normalized()
		_front = 0.0 if not _old.is_empty() else 9.0
	_glow = glow


func stop() -> void:
	_front = 9.0
	fresh = ""
	_mat = null
	_risers.clear()


func is_busy() -> bool:
	return _front < PI + 0.4 or not fresh.is_empty()


## Lakes, volcanoes and green places in the ground, `grown` is how far the newest of `kind` has come.
static func paint(mat: ShaderMaterial, p: Dictionary, kind: String = "", grown: float = 1.0) -> void:
	var greens: PackedVector4Array = []
	var pits: PackedVector4Array = []
	for one: String in ["flora", "lake", "volcano"]:
		var dirs: Array[Vector3] = directions(p, one)
		for i: int in range(dirs.size()):
			var power: float = grown if one == kind and i == dirs.size() - 1 else 1.0
			var dir: Vector3 = dirs[i]
			var four: Vector4 = Vector4(dir.x, dir.y, dir.z, -power if one == "volcano" else power)
			if one == "flora":
				greens.append(four)
			else:
				pits.append(four)
	mat.set_shader_parameter("green_count", greens.size())
	mat.set_shader_parameter("pit_count", pits.size())
	greens.resize(9)
	pits.resize(6)
	mat.set_shader_parameter("greens", greens)
	mat.set_shader_parameter("pits", pits)


## Takes over the fresh look of the planet in front of the ship and lets the running change go on.
func dress(look: Material) -> void:
	_risers.clear()
	_mat = look as ShaderMaterial
	if _mat == null or _mat.shader.resource_path != WORLD:
		_mat = null
		return
	for key: String in _old:
		_mat.set_shader_parameter("old_" + key, _old[key])
	_show()


## Something that comes up out of the ground together with the change.
func add_riser(node: Node3D) -> void:
	_risers.append(node)
	_lift()


func grown() -> float:
	return smoothstep(0.0, 1.0, clampf(_age / GROW_SECONDS, 0.0, 1.0))


func tick(delta: float) -> void:
	_walk(delta)
	if not is_busy():
		return
	_age += delta
	if _age > 0.0 and _front < 9.0:
		_front += delta * FRONT_SPEED
	if _front > PI + 0.4:
		_front = 9.0
	_show()
	_lift()
	if not fresh.is_empty() and _age >= GROW_SECONDS:
		fresh = ""


func _walk(delta: float) -> void:
	_clock += delta
	for sort: int in range(_beast_mats.size()):
		_fright[sort] = maxf(0.0, _fright[sort] - delta * 0.55)
		_beast_mats[sort].set_shader_parameter("clock", _clock)
		_beast_mats[sort].set_shader_parameter("fright", minf(1.0, _fright[sort]))


func frighten(sort: int) -> void:
	_fright[clampi(sort, 0, 2)] = 1.6


## Where the animal `i` of a herd is right now, in its own space. The same sums as in tiny_beast.gdshader.
static func roam(i: int, phase: float, clock: float) -> Transform3D:
	var t: float = clock * 0.55 + phase * 40.0 + sin(float(i) * 1.7) * 0.35
	var turn: float = (t + sin(t) * 0.95) * 0.618
	var out: Vector3 = Vector3(cos(turn), 0.0, sin(turn))
	return Transform3D(Basis(out, Vector3.UP, Vector3(-out.z, 0.0, out.x)), out * 1.2)


func beast_at(pack: MultiMeshInstance3D, index: int) -> Transform3D:
	return pack.global_transform * (pack.get_meta("stands")[index] as Transform3D) * roam(index, (pack.get_meta("tints")[index] as Color).a, _clock)


## The animal nearest to `way` that is not on `skip`: {pack, index, at, sort}, or empty.
## With `sort` only animals of that sort count.
func nearest_beast(way: Vector3, skip: Callable = Callable(), sort: int = -1) -> Dictionary:
	var best: Dictionary = {}
	var least: float = INF
	for pack: MultiMeshInstance3D in _packs:
		if not is_instance_valid(pack) or pack.is_queued_for_deletion() or (sort >= 0 and int(pack.get_meta("sort", 0)) != sort):
			continue
		for i: int in range(pack.multimesh.instance_count):
			if skip.is_valid() and skip.call(pack, i):
				continue
			var at: Transform3D = beast_at(pack, i)
			var away: float = at.origin.angle_to(way)
			if away < least:
				least = away
				best = {"pack": pack, "index": i, "at": at, "sort": int(pack.get_meta("sort", 0))}
	return best


## The animal under a finger, in the same form as nearest_beast().
func touched_beast(cam: Camera3D, screen: Vector2, skip: Callable, room: float) -> Dictionary:
	var best: Dictionary = {}
	for pack: MultiMeshInstance3D in _packs:
		if not is_instance_valid(pack) or pack.is_queued_for_deletion():
			continue
		for i: int in range(pack.multimesh.instance_count):
			var at: Transform3D = beast_at(pack, i)
			if skip.call(pack, i) or (cam.global_position - at.origin).dot(at.origin) <= 0.0:
				continue
			var away: float = cam.unproject_position(at.origin).distance_to(screen)
			if away < room:
				room = away
				best = {"pack": pack, "index": i, "at": at, "sort": int(pack.get_meta("sort", 0))}
	return best


func _show() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("front", Vector4(_from.x, _from.y, _from.z, _front))
	_mat.set_shader_parameter("front_glow", _glow)
	paint(_mat, _planet, fresh, grown())


func _lift() -> void:
	for node: Node3D in _risers:
		if is_instance_valid(node):
			node.scale = Vector3.ONE * lerpf(0.84, 1.0, grown())


## Everything that stands at the marked places. Whatever is new comes as nodes of its own that can rise.
func furnish(group: Node3D, p: Dictionary, seed: Vector3, leaf: Color, taken: Array[Vector3], herds: int) -> void:
	var here: Dictionary = p if p == _planet else {}
	_packs.clear()
	newest_pack = null
	for kind: String in ["flora", "fauna"]:
		var dirs: Array = places(p, kind)
		var most: int = herds if kind == "fauna" else dirs.size()
		dirs = dirs.slice(0, most)
		if kind == "fauna":
			# Life of old saves has no place yet: it gets one of its own.
			var used: Array[Vector3] = taken.duplicate()
			used.append_array(directions(p, kind))
			for i: int in range(dirs.size(), herds):
				var y: float = 0.5 - fposmod(float(i) * 0.618, 1.0)
				var turn: float = 1.0 + float(i) * 2.39996
				var dir: Vector3 = PlanetLand.dry_spot(Vector3(cos(turn) * sqrt(1.0 - y * y), y, sin(turn) * sqrt(1.0 - y * y)), seed, used, 0.16, 0.03)
				used.append(dir)
				dirs.push_front([dir, i % 3])
		var newest: Array = [dirs.pop_back()] if kind == fresh and not here.is_empty() and not dirs.is_empty() else []
		for part: Array in [dirs, newest]:
			for node: Node3D in (_groves(part, seed, leaf, taken) if kind == "flora" else _herds(part, seed, taken)):
				group.add_child(node)
				if kind == "fauna":
					_packs.append(node)
					if part == newest:
						newest_pack = node
				elif part == newest:
					add_riser(node)
	var fires: Array[Vector3] = directions(p, "volcano")
	for i: int in range(fires.size()):
		var holder: Node3D = _volcano(fires[i])
		group.add_child(holder)
		if fresh == "volcano" and not here.is_empty() and i == fires.size() - 1:
			add_riser(holder)


static func _is_free(at: Vector3, seed: Vector3, taken: Array[Vector3], room: float) -> bool:
	return PlanetLand.height(at, seed) > 0.015 and taken.all(func(other: Vector3) -> bool: return at.angle_to(other) >= room)


static func _is_dry_round(at: Vector3, seed: Vector3) -> bool:
	var side: Vector3 = at.cross(Vector3.RIGHT if absf(at.y) > 0.9 else Vector3.UP).normalized() * 0.065
	var front: Vector3 = at.cross(side)
	return [side, -side, front, -front].all(func(step: Vector3) -> bool: return PlanetLand.height((at + step).normalized(), seed) > 0.0)


## Grass, bushes and trees around the places where they were sown.
static func _groves(list: Array, seed: Vector3, leaf: Color, taken: Array[Vector3]) -> Array[Node3D]:
	var spots: Array[Transform3D] = []
	var tints: Array[Color] = []
	for one: Array in list:
		var dice: RandomNumberGenerator = RandomNumberGenerator.new()
		dice.seed = hash(one[0])
		var sort: int = one[1]
		var size: Vector3 = [Vector3(0.26, 0.11, 0.26), Vector3(0.34, 0.24, 0.34), Vector3(0.46, 0.50, 0.46)][sort]
		var shade: Color = [leaf.lerp(Color(0.52, 0.72, 0.22), 0.45), leaf.lerp(Color(0.20, 0.56, 0.44), 0.4), leaf.darkened(0.12)][sort]
		for t: int in range([44, 34, 30][sort]):
			var off: Vector3 = Vector3(dice.randfn(), dice.randfn(), dice.randfn()) * 0.105
			var turn: float = dice.randf() * TAU
			var big: float = dice.randf_range(0.75, 1.15)
			var pale: float = dice.randf() * 0.16
			var at: Vector3 = ((one[0] as Vector3) + off).normalized()
			if _is_free(at, seed, taken, 0.13):
				spots.append(PlanetLand.standing(at, GROUND - (0.03 if sort < 2 else 0.0), turn, size * big))
				tints.append(shade.lerp(Color.WHITE, pale))
	return [PlanetLand.crowd("SownGroves", PlanetLand.tree_mesh(), spots, tints)] if not spots.is_empty() else ([] as Array[Node3D])


static func _herds(list: Array, seed: Vector3, taken: Array[Vector3]) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for sort: int in range(3):
		var spots: Array[Transform3D] = []
		var tints: Array[Color] = []
		for one: Array in list:
			if int(one[1]) != sort:
				continue
			var dice: RandomNumberGenerator = RandomNumberGenerator.new()
			dice.seed = hash(one[0]) + 5
			var way: float = dice.randf() * TAU
			for t: int in range([7, 5, 4][sort]):
				var off: Vector3 = Vector3(dice.randfn(), dice.randfn(), dice.randfn()) * 0.068
				var phase: float = fposmod(float(hash(one[0])) * 0.000137, 1.0)
				var turn: float = way + dice.randfn() * 0.5
				var big: float = [0.32, 0.42, 0.40][sort] * dice.randf_range(0.8, 1.12)
				var pale: float = dice.randf_range(0.0, 0.25)
				var at: Vector3 = ((one[0] as Vector3) + off).normalized()
				# Near a coast the herd stays closer together, so that nobody wanders into the sea.
				for closer: int in range(3):
					if not _is_dry_round(at, seed):
						off *= 0.65
						at = ((one[0] as Vector3) + off).normalized()
				if _is_free(at, seed, taken, 0.10):
					spots.append(PlanetLand.standing(at, GROUND, turn, Vector3.ONE * big))
					tints.append(Color(Color.WHITE.darkened(pale), phase))
		if not spots.is_empty():
			var pack: MultiMeshInstance3D = PlanetLand.crowd("Herd_%d" % sort, beast_mesh(sort), spots, tints)
			pack.set_meta("sort", sort)
			# Kept here as well: reading them back from the graphics card is slow.
			pack.set_meta("stands", spots)
			pack.set_meta("tints", tints)
			pack.extra_cull_margin = 0.6
			out.append(pack)
	return out


## Toy animals like the ones on the life board: a small round one, one with a long neck, one with jaws and spikes.
static func beast_mesh(sort: int) -> ArrayMesh:
	if _beasts.is_empty():
		var dark: Color = Color(0.10, 0.08, 0.10)
		for parts: Array in [
			[Color(1.0, 0.80, 0.36), [Vector3(0, 0.34, 0), Vector3(0.24, 0.22, 0.30)], [Vector3(0, 0.55, 0.30), Vector3(0.17, 0.17, 0.17)], [Vector3(-0.08, 0.80, 0.26), Vector3(0.05, 0.17, 0.04)], [Vector3(0.08, 0.80, 0.26), Vector3(0.05, 0.17, 0.04)]],
			[Color(0.94, 0.54, 0.22), [Vector3(0, 0.46, -0.06), Vector3(0.22, 0.22, 0.36)], [Vector3(0, 0.80, 0.30), Vector3(0.09, 0.36, 0.11)], [Vector3(0, 1.14, 0.42), Vector3(0.12, 0.12, 0.20)], [Vector3(0, 0.50, -0.46), Vector3(0.05, 0.05, 0.16)]],
			[Color(0.88, 0.26, 0.24), [Vector3(0, 0.42, -0.08), Vector3(0.22, 0.24, 0.34)], [Vector3(0, 0.62, 0.32), Vector3(0.18, 0.13, 0.28)], [Vector3(0, 0.44, 0.36), Vector3(0.13, 0.06, 0.22)], [Vector3(0, 0.72, -0.04), Vector3(0.04, 0.16, 0.09)], [Vector3(0, 0.66, -0.28), Vector3(0.04, 0.14, 0.08)], [Vector3(0, 0.40, -0.52), Vector3(0.07, 0.07, 0.24)]],
		]:
			var tool: SurfaceTool = SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			for part: Array in parts.slice(1):
				_lump(tool, part[0], part[1], parts[0])
			var head: Array = parts[3 if _beasts.size() == 1 else 2]
			for side: float in [-1.0, 1.0]:
				_lump(tool, (head[0] as Vector3) + (head[1] as Vector3) * Vector3(side * 0.62, 0.42, 0.62), Vector3.ONE * 0.045, dark)
				for end: float in [-0.20, 0.14]:
					_lump(tool, Vector3(side * 0.13, 0.13, end), Vector3(0.06, 0.17, 0.06), (parts[0] as Color).darkened(0.25))
			tool.generate_normals()
			var mat: ShaderMaterial = ShaderMaterial.new()
			mat.shader = load("res://src/shaders/tiny_beast.gdshader")
			tool.set_material(mat)
			_beast_mats.append(mat)
			_beasts.append(tool.commit())
	return _beasts[sort]


## A round drop, white, for whatever comes aboard without legs.
static func drop_mesh() -> ArrayMesh:
	if _drop == null:
		var tool: SurfaceTool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_lump(tool, Vector3.ZERO, Vector3(0.36, 0.46, 0.36), Color.WHITE)
		tool.generate_normals()
		_drop = tool.commit()
	return _drop


static func _lump(tool: SurfaceTool, mid: Vector3, half: Vector3, tone: Color) -> void:
	const SIDES: int = 8
	const ROWS: int = 5
	tool.set_smooth_group(0)
	for row: int in range(ROWS):
		for side: int in range(SIDES):
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var turn: float = float((side + corner.x) % SIDES) / float(SIDES) * TAU
				var down: float = float(row + corner.y) / float(ROWS) * PI
				var at: Vector3 = Vector3(cos(turn) * sin(down), cos(down), sin(turn) * sin(down))
				tool.set_color(tone.darkened(0.30 * clampf(-at.y, 0.0, 1.0)))
				tool.add_vertex(mid + at * half)


## A cone with a glowing throat and smoke above it.
static func _volcano(dir: Vector3) -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "Volcano"
	if _cone == null:
		var tool: SurfaceTool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Reach, height and how hot it is there, from the throat to the foot.
		var line: Array[Vector3] = [Vector3(0.0, 0.60, 1.0), Vector3(0.15, 0.62, 1.0), Vector3(0.22, 0.80, 0.35), Vector3(0.28, 0.80, 0.0), Vector3(0.40, 0.55, 0.0), Vector3(0.58, 0.30, 0.0), Vector3(0.84, 0.10, 0.0), Vector3(1.20, -0.14, 0.0)]
		for i: int in range(line.size() - 1):
			for side: int in range(28):
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					var here: Vector3 = line[i + corner.y]
					var turn: float = float((side + corner.x) % 28) / 28.0 * TAU
					var rough: float = 1.0 + (PlanetLand._noise(Vector3(cos(turn), here.y, sin(turn)) * 2.6 + Vector3.ONE * 40.0) - 0.5) * 0.45
					tool.set_smooth_group(0)
					tool.set_color(Color(here.z, clampf(here.y / 0.8, 0.0, 1.0), 0.0))
					tool.add_vertex(Vector3(cos(turn) * here.x * rough, here.y * lerpf(1.0, rough, 0.4), sin(turn) * here.x * rough))
		tool.index()
		tool.generate_normals()
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = load("res://src/shaders/planet_volcano.gdshader")
		tool.set_material(mat)
		_cone = tool.commit()
		tool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_lump(tool, Vector3.ZERO, Vector3.ONE, Color.WHITE)
		tool.generate_normals()
		var puff: ShaderMaterial = ShaderMaterial.new()
		puff.shader = load("res://src/shaders/planet_smoke.gdshader")
		tool.set_material(puff)
		_smoke = tool.commit()
	var stand: Transform3D = PlanetLand.standing(dir, 6.5, 0.0, Vector3.ONE)
	var body: MeshInstance3D = MeshInstance3D.new()
	body.mesh = _cone
	body.transform = stand
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(body)
	var puffs: Array[Transform3D] = []
	var tints: Array[Color] = []
	for i: int in range(7):
		puffs.append(Transform3D.IDENTITY)
		tints.append(Color(float(i) / 7.0, 0.0, 0.0))
	var smoke: MultiMeshInstance3D = PlanetLand.crowd("Smoke", _smoke, puffs, tints)
	smoke.transform = stand
	smoke.custom_aabb = AABB(Vector3(-0.8, 0.4, -0.8), Vector3(1.6, 2.2, 1.6))
	holder.add_child(smoke)
	return holder
