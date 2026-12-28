class_name MachineKit
extends RefCounted

## Builds the parts of vehicles, buildings and ships from three kinds of workpiece: turned on a
## lathe, rounded blocks, and plates cut from an outline.

var _root: Node3D
## skin, coat, accent, metal, dark, glass, cyan, amber, flame_cyan, flame_amber, leaf
var _m: Dictionary


static func build(recipe: String, root: Node3D, mats: Dictionary) -> bool:
	var kit: MachineKit = MachineKit.new()
	kit._root = root
	kit._m = mats
	if not kit.has_method("_" + recipe):
		return false
	kit.call("_" + recipe)
	return true


# --- Workpieces -----------------------------------------------------------------------------

## A body turned around the y axis. The profile holds (radius, height) from bottom to top.
## Up to eight sides stay flat like a cut crystal. `lobes` swells it like a pumpkin, `knobs`
## notches the outermost edge like a tyre, `sweep` leaves it open.
static func turned(profile: Array[Vector2], mat: Material, sides: int = 22, lobes: int = 0, knobs: bool = false, sweep: float = TAU) -> MeshInstance3D:
	var key: Array = ["turned", profile.duplicate(), sides, lobes, knobs, sweep]
	var known: MeshInstance3D = Sculpt._known(key, mat)
	if known != null:
		return known
	var st: SurfaceTool = _begin()
	var bends: Array[Vector2] = []
	var widest: float = 0.0
	for i: int in range(profile.size() - 1):
		var way: Vector2 = profile[i + 1] - profile[i]
		bends.append(Vector2(way.y, -way.x).normalized())
		widest = maxf(widest, maxf(profile[i].x, profile[i + 1].x))
	for i: int in range(profile.size() - 1):
		var low: Vector2 = _soft(bends, i, i - 1)
		var high: Vector2 = _soft(bends, i, i + 1)
		for s: int in range(sides):
			var p: Array[Vector3] = []
			var n: Array[Vector3] = []
			for c: Array in [[s, false], [s + 1, false], [s + 1, true], [s, true]]:
				var a: float = float(c[0]) / float(sides) * sweep
				var at: Vector2 = profile[i + 1] if c[1] else profile[i]
				var slope: Vector2 = high if c[1] else low
				var wide: float = at.x
				var lean: float = 0.0
				if lobes > 0:
					wide *= 0.90 + 0.10 * absf(sin(a * float(lobes) * 0.5))
					lean = -0.10 * float(lobes) * 0.5 * cos(a * float(lobes) * 0.5) * signf(sin(a * float(lobes) * 0.5) + 0.0001)
				if knobs and at.x > widest * 0.97 and (s / 2) % 2 == 0:
					wide *= 0.92
				var face: float = (float(s) + 0.5) / float(sides) * sweep if sides <= 8 else a
				var out: Vector3 = Vector3(sin(face), 0.0, cos(face)) + Vector3(cos(face), 0.0, -sin(face)) * lean
				p.append(Vector3(sin(a) * wide, at.y, cos(a) * wide))
				n.append((out.normalized() * slope.x + Vector3.UP * slope.y).normalized())
			_quad(st, p, n)
	return _finish(st, key, mat)


## A block with rounded edges. `top` narrows its upper side.
static func block(size: Vector3, soft: float, mat: Material, top: Vector2 = Vector2.ONE) -> MeshInstance3D:
	var key: Array = ["block", size, soft, top]
	var known: MeshInstance3D = Sculpt._known(key, mat)
	if known != null:
		return known
	var st: SurfaceTool = _begin()
	var r: float = minf(soft, minf(size.x, minf(size.y, size.z)) * 0.499)
	var core: Vector3 = size * 0.5 - Vector3.ONE * r
	var steps: int = 3
	# A ball cut into eight, its pieces pushed to the corners.
	var around: Array[Vector2] = []
	for q: int in range(4):
		for k: int in range(steps + 1):
			var a: float = (float(q) + float(k) / float(steps)) * PI * 0.5
			around.append(Vector2(cos(a), sin(a)))
	var levels: Array[Vector3] = []
	for half: float in [-1.0, 1.0]:
		for k: int in range(steps + 1):
			var b: float = (float(k) / float(steps) - (1.0 if half < 0.0 else 0.0)) * PI * 0.5
			levels.append(Vector3(cos(b), sin(b), half))
	var lean: Vector2 = Vector2(size.x * (1.0 - top.x), size.z * (1.0 - top.y)) * 0.5 / size.y
	var spot: Callable = func(li: int, ai: int) -> Array:
		var level: Vector3 = levels[li]
		var dir: Vector2 = around[ai]
		var q: int = ai / (steps + 1)
		var n: Vector3 = Vector3(dir.x * level.x, level.y, dir.y * level.x)
		var corner: Vector3 = Vector3(1.0 if q == 0 or q == 3 else -1.0, level.z, 1.0 if q < 2 else -1.0)
		var at: Vector3 = n * r + corner * core
		var up: float = at.y / size.y + 0.5
		at *= Vector3(lerpf(1.0, top.x, up), 1.0, lerpf(1.0, top.y, up))
		return [at, (n + Vector3.UP * (absf(n.x) * lean.x + absf(n.z) * lean.y)).normalized()]
	for li: int in range(levels.size() - 1):
		for ai: int in range(around.size()):
			var next: int = (ai + 1) % around.size()
			var c: Array = [spot.call(li, ai), spot.call(li, next), spot.call(li + 1, next), spot.call(li + 1, ai)]
			_quad(st, [c[0][0], c[1][0], c[2][0], c[3][0]] as Array[Vector3], [c[0][1], c[1][1], c[2][1], c[3][1]] as Array[Vector3])
	for li: int in [0, levels.size() - 1]:
		var lid: Vector3 = Vector3.DOWN if li == 0 else Vector3.UP
		var c: Array[Vector3] = []
		for q: int in range(4):
			c.append(spot.call(li, q * (steps + 1))[0])
		_quad(st, c, [lid, lid, lid, lid] as Array[Vector3])
	return _finish(st, key, mat)


## A plate cut from an outline in the xy plane, with broken edges.
static func plate(outline: Array[Vector2], depth: float, bevel: float, mat: Material) -> MeshInstance3D:
	var key: Array = ["plate", outline.duplicate(), depth, bevel]
	var known: MeshInstance3D = Sculpt._known(key, mat)
	if known != null:
		return known
	var rim: PackedVector2Array = PackedVector2Array(outline)
	if Geometry2D.is_polygon_clockwise(rim) == false:
		rim.reverse()
	var count: int = rim.size()
	var bends: Array[Vector2] = []
	for i: int in range(count):
		var way: Vector2 = rim[(i + 1) % count] - rim[i]
		var side: Vector2 = Vector2(way.y, -way.x).normalized()
		# Whatever way the outline runs, the normal has to leave the plate.
		if Geometry2D.is_point_in_polygon((rim[i] + rim[(i + 1) % count]) * 0.5 + side * 0.002, rim):
			side = -side
		bends.append(side)
	var inner: PackedVector2Array = PackedVector2Array()
	for i: int in range(count):
		inner.append(rim[i] - (bends[i] + bends[(i - 1 + count) % count]).normalized() * bevel)
	var st: SurfaceTool = _begin()
	var z: float = depth * 0.5
	for i: int in range(count):
		var j: int = (i + 1) % count
		var na: Vector2 = _soft(bends, i, (i - 1 + count) % count)
		var nb: Vector2 = _soft(bends, i, j)
		var a: Vector3 = Vector3(na.x, na.y, 0.0)
		var b: Vector3 = Vector3(nb.x, nb.y, 0.0)
		_quad(st, [_deep(rim[i], bevel - z), _deep(rim[j], bevel - z), _deep(rim[j], z - bevel), _deep(rim[i], z - bevel)] as Array[Vector3], [a, b, b, a] as Array[Vector3])
		for face: float in [-1.0, 1.0]:
			var tip: Vector3 = Vector3(0.0, 0.0, face)
			var sa: Vector3 = (a + tip).normalized()
			var sb: Vector3 = (b + tip).normalized()
			_quad(st, [_deep(rim[i], (z - bevel) * face), _deep(rim[j], (z - bevel) * face), _deep(inner[j], z * face), _deep(inner[i], z * face)] as Array[Vector3], [sa, sb, sb, sa] as Array[Vector3])
	var cut: PackedInt32Array = Geometry2D.triangulate_polygon(inner)
	for t: int in range(0, cut.size(), 3):
		for face: float in [-1.0, 1.0]:
			var tip: Vector3 = Vector3(0.0, 0.0, face)
			_tri(st, [_deep(inner[cut[t]], z * face), _deep(inner[cut[t + 1]], z * face), _deep(inner[cut[t + 2]], z * face)] as Array[Vector3], [tip, tip, tip] as Array[Vector3])
	return _finish(st, key, mat)


static func ring(inner: float, outer: float, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = inner
	torus.outer_radius = outer
	torus.rings = 32
	torus.ring_segments = 10
	mi.mesh = torus
	mi.material_override = mat
	return mi


static func _deep(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x, p.y, z)


## The normal at the joint of two stretches: shared on a curve, its own on an edge.
static func _soft(bends: Array[Vector2], own: int, other: int) -> Vector2:
	if other < 0 or other >= bends.size() or bends[own].dot(bends[other]) < 0.72:
		return bends[own]
	return (bends[own] + bends[other]).normalized()


static func _begin() -> SurfaceTool:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _finish(st: SurfaceTool, key: Array, mat: Material) -> MeshInstance3D:
	st.index()
	Sculpt._shapes[key] = st.commit()
	return Sculpt._known(key, mat)


static func _quad(st: SurfaceTool, p: Array[Vector3], n: Array[Vector3]) -> void:
	_tri(st, [p[0], p[1], p[2]] as Array[Vector3], [n[0], n[1], n[2]] as Array[Vector3])
	_tri(st, [p[0], p[2], p[3]] as Array[Vector3], [n[0], n[2], n[3]] as Array[Vector3])


static func _tri(st: SurfaceTool, p: Array[Vector3], n: Array[Vector3]) -> void:
	var face: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
	if face.length_squared() < 1e-14:
		return
	var order: Array = [0, 1, 2] if face.dot(n[0] + n[1] + n[2]) >= 0.0 else [0, 2, 1]
	for i: int in order:
		st.set_normal(n[i])
		st.add_vertex(p[i])


## Cuts a building's body off at the ground and sets it on a plinth.
static func found(body: MeshInstance3D, trim: Material) -> void:
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# The body's width just above the ground, between the rings below and above that height.
	var under: Vector2 = Vector2(0.0, -INF)
	var over: Vector2 = Vector2(0.0, INF)
	for p: Vector3 in points:
		var at: Vector2 = Vector2(Vector2(p.x, p.z).length(), p.y)
		if at.y <= 0.1 and (at.y > under.y + 0.01 or (at.y > under.y - 0.01 and at.x > under.x)):
			under = at
		elif at.y > 0.1 and (at.y < over.y - 0.01 or (at.y < over.y + 0.01 and at.x > over.x)):
			over = at
	if not under.is_finite() or not over.is_finite():
		return
	var foot: float = lerpf(under.x, over.x, clampf((0.1 - under.y) / maxf(0.01, over.y - under.y), 0.0, 1.0))
	for i: int in range(points.size()):
		points[i].y = maxf(points[i].y, 0.0)
	arrays[Mesh.ARRAY_VERTEX] = points
	var cut: ArrayMesh = ArrayMesh.new()
	cut.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	body.mesh = cut
	var r: float = snappedf(foot, 0.02)
	var plinth: MeshInstance3D = turned([Vector2(0.0, -0.06), Vector2(r + 0.14, -0.06), Vector2(r + 0.15, 0.03), Vector2(r + 0.12, 0.06), Vector2(r + 0.06, 0.07), Vector2(r + 0.05, 0.14), Vector2(r + 0.02, 0.16), Vector2(0.0, 0.16)], trim, 32)
	plinth.name = "BuildingPlinth"
	body.add_child(plinth)
	_glaze(body, trim)


const FLOOR_HIGH: float = 0.40
const WINDOW_GAP: float = 0.42


## Rows of arched windows around a building's body, framed in the trim colour, two of three lit.
## Without them a tower is a bare cone, and black on its shady side.
static func _glaze(body: MeshInstance3D, trim: Material) -> void:
	var shape: TriangleMesh = body.mesh.generate_triangle_mesh()
	if shape == null:
		return
	var box: AABB = body.mesh.get_aabb()
	var far: float = box.size.length() + 1.0
	var frames: Array[Transform3D] = []
	var lit: Array[Transform3D] = []
	var dark: Array[Transform3D] = []
	var y: float = 0.36
	var row: int = 0
	while y < box.end.y - 0.22 and row < 12:
		var core: Vector3 = Vector3(box.get_center().x, y, box.get_center().z)
		var probe: Dictionary = shape.intersect_ray(core + Vector3(far, 0.0, 0.0), Vector3.LEFT)
		var wide: float = ((probe["position"] as Vector3) - core).length() if not probe.is_empty() else 0.0
		var count: int = clampi(roundi(TAU * wide / WINDOW_GAP), 0, 18)
		for i: int in range(count):
			# Rows are staggered; none sits right in the front, where doors go.
			var a: float = (float(i) + (0.5 if row % 2 == 0 else 0.0)) / float(count) * TAU
			var way: Vector3 = Vector3(sin(a), 0.0, cos(a))
			var hit: Dictionary = shape.intersect_ray(core + way * far, -way)
			if hit.is_empty():
				continue
			var out: Vector3 = hit["normal"]
			if out.dot(way) < 0.0:
				out = -out
			if absf(out.y) > 0.62:
				continue
			var side: Vector3 = Vector3.UP.cross(out).normalized()
			var at: Transform3D = Transform3D(Basis(side, out.cross(side), out), (hit["position"] as Vector3))
			frames.append(at)
			if (i * 7 + row * 5) % 3 == 0:
				dark.append(at)
			else:
				lit.append(at)
		y += FLOOR_HIGH
		row += 1
	var amber: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(1.0, 0.74, 0.32), 0.35, 0.0, Color(1.0, 0.62, 0.22))
	amber.emission_energy_multiplier = 0.9
	_hang(body, "WindowFrames", frames, 0.088, 0.250, 0.016, trim)
	_hang(body, "WindowsLit", lit, 0.062, 0.200, 0.024, amber)
	_hang(body, "WindowsDark", dark, 0.062, 0.200, 0.024, PartMeshFactory.make_solid_material(Color(0.10, 0.20, 0.27), 0.18, 0.1))


## One mesh of flat arched panes, each `lift` in front of its place.
static func _hang(body: MeshInstance3D, title: String, places: Array[Transform3D], half: float, high: float, lift: float, mat: Material) -> void:
	if places.is_empty():
		return
	var rim: Array[Vector2] = [Vector2(-half, -high * 0.5), Vector2(half, -high * 0.5)]
	for k: int in range(7):
		var a: float = float(k) / 6.0 * PI
		rim.append(Vector2(cos(a) * half, high * 0.5 - half + sin(a) * half))
	var points: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var order: PackedInt32Array = PackedInt32Array()
	for at: Transform3D in places:
		var first: int = points.size()
		for p: Vector2 in rim:
			points.append(at * Vector3(p.x, p.y, lift))
			normals.append(at.basis.z)
		for k: int in range(1, rim.size() - 1):
			order.append_array(PackedInt32Array([first, first + k + 1, first + k]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = title
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)


## Baked machines by design, so a fleet of the same car shares one mesh.
static var _baked: Dictionary = {}


## Welds all pieces of a finished machine into one mesh with a surface per material. The pieces
## no longer move, but dozens of draw calls become a handful. Frees the original.
## A glow colour recolours lamps, glass and drives, so friend and foe differ at a glance.
static func baked(machine: Node3D, design: String, glow: Color = Color.TRANSPARENT) -> MeshInstance3D:
	design += str(glow)
	if not _baked.has(design):
		if _baked.size() > 24:
			_baked.clear()
		var heaps: Dictionary = {}
		_collect(machine, Transform3D.IDENTITY, heaps)
		var whole: ArrayMesh = ArrayMesh.new()
		for heap: Dictionary in heaps.values():
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = heap["points"]
			arrays[Mesh.ARRAY_NORMAL] = heap["normals"]
			arrays[Mesh.ARRAY_INDEX] = heap["order"]
			whole.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			whole.surface_set_material(whole.get_surface_count() - 1, _tuned(heap["material"], glow))
		_baked[design] = whole
	machine.free()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "BakedMachine"
	mi.mesh = _baked[design]
	return mi


static func _collect(node: Node, at: Transform3D, heaps: Dictionary) -> void:
	var here: Transform3D = at * (node as Node3D).transform if node is Node3D else at
	var piece: MeshInstance3D = node as MeshInstance3D
	if piece != null and piece.mesh != null and piece.visible:
		for s: int in range(piece.mesh.get_surface_count()):
			var mat: Material = piece.get_active_material(s)
			# Every part brings its own copies of the same paints; equal looks go on one heap.
			var look: String = str(mat.get_instance_id()) if mat is ShaderMaterial else _look(mat as StandardMaterial3D)
			if not heaps.has(look):
				heaps[look] = {"material": mat, "points": PackedVector3Array(), "normals": PackedVector3Array(), "order": PackedInt32Array()}
			var heap: Dictionary = heaps[look]
			var arrays: Array = piece.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = heap["points"]
			var normals: PackedVector3Array = heap["normals"]
			var order: PackedInt32Array = heap["order"]
			var first: int = points.size()
			var steep: Basis = here.basis.inverse().transposed()
			for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				points.append(here * p)
			for n: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
				normals.append((steep * n).normalized())
			var corners: PackedInt32Array = PackedInt32Array(range(points.size() - first))
			if arrays[Mesh.ARRAY_INDEX] != null:
				corners = arrays[Mesh.ARRAY_INDEX]
			# A mirrored piece turns its triangles inside out.
			var flip: int = 1 if here.basis.determinant() < 0.0 else 0
			for t: int in range(0, corners.size(), 3):
				order.append(first + corners[t])
				order.append(first + corners[t + 1 + flip])
				order.append(first + corners[t + 2 - flip])
			heap["points"] = points
			heap["normals"] = normals
			heap["order"] = order
	for child: Node in node.get_children():
		_collect(child, here, heaps)


static func _tuned(mat: Material, glow: Color) -> Material:
	var lamp: StandardMaterial3D = mat as StandardMaterial3D
	if glow.a <= 0.0 or lamp == null or not lamp.emission_enabled or absf(lamp.albedo_color.h - 0.52) > 0.08 or lamp.albedo_color.s < 0.45:
		return mat
	lamp = lamp.duplicate() as StandardMaterial3D
	lamp.albedo_color = Color(Color.from_hsv(glow.h, glow.s, maxf(0.7, lamp.albedo_color.v)), lamp.albedo_color.a)
	if lamp.emission_enabled:
		lamp.emission = Color.from_hsv(glow.h, glow.s, lamp.emission.v)
	return lamp


static func _look(mat: StandardMaterial3D) -> String:
	if mat == null:
		return ""
	return "%s|%s|%.2f|%.2f|%d" % [mat.albedo_color, mat.emission, mat.roughness, mat.metallic, mat.transparency]


# --- Shorthands -----------------------------------------------------------------------------

func _put(piece: MeshInstance3D, at: Vector3 = Vector3.ZERO, turn: Vector3 = Vector3.ZERO, title: String = "", size: Vector3 = Vector3.ONE) -> MeshInstance3D:
	piece.position = at
	piece.rotation_degrees = turn
	piece.scale = size
	if not title.is_empty():
		piece.name = title
	_root.add_child(piece)
	return piece


func _ball(at: Vector3, size: Vector3, mat: String, title: String = "") -> MeshInstance3D:
	return _put(PartMeshFactory._sphere(1.0, _m[mat]), at, Vector3.ZERO, title, size)


func _bar(from: Vector3, to: Vector3, thick: float, mat: String) -> MeshInstance3D:
	return _put(Sculpt.tube([from, to], [thick, thick], _m[mat], 8, 2))


static func _oval(wide: float, high: float, count: int = 20) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i: int in range(count):
		var a: float = float(i) / float(count) * TAU
		out.append(Vector2(cos(a) * wide, sin(a) * high))
	return out


## An opening with a round top, standing on y = 0.
static func _gate(wide: float, high: float) -> Array[Vector2]:
	var out: Array[Vector2] = [Vector2(-wide, 0.0)]
	for i: int in range(11):
		var a: float = PI - float(i) / 10.0 * PI
		out.append(Vector2(cos(a) * wide, high - wide + sin(a) * wide))
	out.append(Vector2(wide, 0.0))
	return out


func _lamp(at: Vector3, r: float, title: String = "") -> void:
	_put(turned([Vector2(0.0, -r), Vector2(r * 0.9, -r * 0.7), Vector2(r * 1.35, r * 0.3), Vector2(r * 1.35, r * 0.6), Vector2(r, r * 0.6), Vector2(r * 0.9, 0.0)], _m.metal, 14), at, Vector3(90.0, 0.0, 0.0))
	_ball(at + Vector3(0.0, 0.0, r * 0.35), Vector3(r, r, r * 0.6), "cyan", title)


# --- Vehicles -------------------------------------------------------------------------------

func _veh_hull() -> void:
	_put(block(Vector3(0.88, 0.30, 1.42), 0.12, _m.skin, Vector2(0.84, 0.90)), Vector3(0.0, 0.0, 0.10), Vector3.ZERO, "VehHullBody")
	_put(block(Vector3(0.96, 0.10, 1.34), 0.045, _m.coat), Vector3(0.0, -0.10, 0.10), Vector3.ZERO, "VehHullTrim")
	_put(block(Vector3(0.62, 0.12, 0.46), 0.055, _m.skin, Vector2(0.80, 0.75)), Vector3(0.0, 0.15, 0.56), Vector3(7.0, 0.0, 0.0), "VehHullNose")
	_put(ring(0.27, 0.35, _m.coat), Vector3(0.0, 0.145, 0.08), Vector3.ZERO, "", Vector3(1.0, 0.7, 1.30))
	_ball(Vector3(0.0, 0.14, 0.08), Vector3(0.29, 0.23, 0.39), "glass", "VehHullCanopy")
	_put(Sculpt.tube([Vector3(0.0, 0.14, 0.48), Vector3(0.0, 0.34, 0.26), Vector3(0.0, 0.375, 0.02), Vector3(0.0, 0.32, -0.18), Vector3(0.0, 0.14, -0.32)], [0.022, 0.022, 0.022, 0.022, 0.022], _m.coat, 8, 14))
	for side: float in [-1.0, 1.0]:
		_lamp(Vector3(0.29 * side, 0.03, 0.80), 0.058, "VehHullLightL" if side < 0.0 else "VehHullLightR")
		_put(turned([Vector2(0.0, 0.0), Vector2(0.045, 0.0), Vector2(0.055, 0.14), Vector2(0.075, 0.26), Vector2(0.055, 0.26), Vector2(0.045, 0.16), Vector2(0.0, 0.16)], _m.metal, 12), Vector3(0.24 * side, 0.02, -0.52), Vector3(-72.0, 0.0, 0.0))
	_put(Sculpt.tube([Vector3(-0.43, -0.09, 0.66), Vector3(-0.32, -0.09, 0.86), Vector3(0.0, -0.09, 0.93), Vector3(0.32, -0.09, 0.86), Vector3(0.43, -0.09, 0.66)], [0.045, 0.05, 0.05, 0.05, 0.045], _m.metal, 10, 16))
	for i: int in range(3):
		_put(block(Vector3(0.26, 0.022, 0.028), 0.010, _m.dark), Vector3(0.0, 0.01 + float(i) * 0.036, 0.812))


func _veh_hull_speeder() -> void:
	var shell: MeshInstance3D = _put(Sculpt.tube([Vector3(0.0, 0.0, -0.66), Vector3(0.0, 0.03, -0.48), Vector3(0.0, 0.03, -0.12), Vector3(0.0, 0.0, 0.32), Vector3(0.0, -0.05, 0.72)], [0.14, 0.31, 0.35, 0.24, 0.05], _m.skin, 18, 20))
	shell.scale = Vector3(1.0, 0.60, 1.0)
	_put(plate([Vector2(-0.40, 0.0), Vector2(0.34, 0.0), Vector2(0.42, 0.05), Vector2(0.10, 0.07), Vector2(-0.40, 0.06)], 0.74, 0.02, _m.coat), Vector3(0.0, -0.12, -0.04), Vector3(0.0, -90.0, 0.0))
	_ball(Vector3(0.0, 0.17, -0.06), Vector3(0.19, 0.15, 0.32), "glass")
	_put(plate([Vector2(-0.16, 0.0), Vector2(0.18, 0.0), Vector2(-0.10, 0.28), Vector2(-0.24, 0.30)], 0.04, 0.012, _m.accent), Vector3(0.0, 0.18, -0.46), Vector3(0.0, -90.0, 0.0))
	for side: float in [-1.0, 1.0]:
		_put(turned([Vector2(0.0, 0.05), Vector2(0.07, 0.05), Vector2(0.085, 0.0), Vector2(0.105, 0.02), Vector2(0.11, 0.18), Vector2(0.07, 0.46), Vector2(0.0, 0.50)], _m.coat, 16), Vector3(0.30 * side, 0.02, 0.10), Vector3(-90.0, 0.0, 0.0))
		_put(ring(0.075, 0.10, _m.cyan), Vector3(0.30 * side, 0.02, 0.10), Vector3(90.0, 0.0, 0.0))
		_lamp(Vector3(0.13 * side, -0.01, 0.47), 0.038)


func _veh_hull_ship() -> void:
	# Cross sections from stern to bow: a round bottom that narrows and rises.
	var rings: Array[PackedVector3Array] = []
	var stations: Array[Vector4] = [Vector4(-0.62, 0.32, -0.12, 0.17), Vector4(-0.50, 0.38, -0.18, 0.16), Vector4(-0.10, 0.44, -0.22, 0.15), Vector4(0.36, 0.38, -0.20, 0.18), Vector4(0.72, 0.21, -0.10, 0.25), Vector4(0.96, 0.03, 0.12, 0.33)]
	for s: Vector4 in stations:
		var cut: PackedVector3Array = PackedVector3Array()
		for k: int in range(13):
			var a: float = PI + float(k) / 12.0 * PI
			var out: float = signf(cos(a)) * pow(absf(cos(a)), 0.62)
			cut.append(Vector3(out * s.y, lerpf(s.w, s.z, pow(absf(sin(a)), 0.8)), s.x))
		rings.append(cut)
	var hull: MeshInstance3D = Sculpt.loft(rings, _m.skin)
	_put(hull)
	for side: float in [-1.0, 1.0]:
		var edge: Array[Vector3] = []
		for s: Vector4 in stations:
			edge.append(Vector3(s.y * side, s.w + 0.01, s.x))
		_put(Sculpt.tube(edge, [0.035, 0.035, 0.035, 0.035, 0.035, 0.035], _m.coat, 8, 18))
		for z: float in [-0.28, 0.0, 0.28]:
			_put(turned([Vector2(0.0, 0.0), Vector2(0.036, 0.0), Vector2(0.030, 0.02), Vector2(0.0, 0.026)], _m.cyan, 12), Vector3(0.425 * side, 0.03, z), Vector3(0.0, 0.0, -90.0 * side))
	_put(block(Vector3(0.74, 0.03, 1.0), 0.012, _m.accent), Vector3(0.0, 0.15, -0.08))
	_put(block(Vector3(0.40, 0.24, 0.40), 0.07, _m.coat, Vector2(0.86, 0.80)), Vector3(0.0, 0.27, -0.26))
	_put(block(Vector3(0.33, 0.11, 0.43), 0.04, _m.glass), Vector3(0.0, 0.31, -0.25))
	_put(block(Vector3(0.44, 0.045, 0.44), 0.02, _m.skin), Vector3(0.0, 0.405, -0.26))


func _veh_wheel() -> void:
	# Everything on the axle turns with the wheel, the mudguard does not.
	var axle: Node3D = Node3D.new()
	axle.name = "VehWheelAxle"
	_root.add_child(axle)
	var outer: Node3D = _root
	_root = axle
	_put(turned([Vector2(0.14, -0.10), Vector2(0.20, -0.115), Vector2(0.245, -0.10), Vector2(0.262, -0.065), Vector2(0.262, 0.065), Vector2(0.245, 0.10), Vector2(0.20, 0.115), Vector2(0.14, 0.10)], _m.dark, 48, 0, true), Vector3.ZERO, Vector3(0.0, 0.0, -90.0), "VehWheelTire")
	_put(turned([Vector2(0.0, -0.09), Vector2(0.155, -0.09), Vector2(0.155, 0.095), Vector2(0.140, 0.105), Vector2(0.125, 0.06), Vector2(0.0, 0.05)], _m.metal, 24), Vector3.ZERO, Vector3(0.0, 0.0, -90.0), "VehWheelHub")
	_put(ring(0.142, 0.166, _m.cyan), Vector3(0.104, 0.0, 0.0), Vector3(0.0, 0.0, 90.0), "VehWheelRim", Vector3(1.0, 0.6, 1.0))
	for i: int in range(5):
		var a: float = float(i) / 5.0 * TAU
		_put(block(Vector3(0.03, 0.12, 0.042), 0.012, _m.coat), Vector3(0.078, cos(a) * 0.075, sin(a) * 0.075), Vector3(rad_to_deg(a), 0.0, 0.0))
	_put(turned([Vector2(0.0, -0.02), Vector2(0.046, -0.02), Vector2(0.040, 0.02), Vector2(0.0, 0.032)], _m.accent, 14), Vector3(0.09, 0.0, 0.0), Vector3(0.0, 0.0, -90.0))
	_root = outer
	_put(turned([Vector2(0.285, -0.12), Vector2(0.318, -0.14), Vector2(0.335, -0.10), Vector2(0.335, 0.12), Vector2(0.318, 0.15), Vector2(0.285, 0.13), Vector2(0.300, 0.0), Vector2(0.285, -0.12)], _m.coat, 18, 0, false, PI * 0.86), Vector3.ZERO, Vector3(-12.0, 0.0, -90.0), "VehWheelFender")
	(_root.get_node("VehWheelFender") as Node3D).basis = Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK) * Basis(Vector3.UP, -PI * 0.5 - PI * 0.43)
	_bar(Vector3(-0.30, 0.0, 0.0), Vector3(-0.05, 0.0, 0.0), 0.045, "metal")


func _veh_treads() -> void:
	var belt: Array[Vector2] = []
	var links: int = 44
	for i: int in range(links * 2):
		var way: float = float(i) / float(links * 2) * (1.12 + TAU * 0.5 * 0.30)
		var r: float = 0.165 if (i / 2) % 2 == 0 else 0.150
		var half: float = 0.28
		var arc: float = PI * 0.15
		if way < half * 2.0:
			belt.append(Vector2(-half + way, -r))
		elif way < half * 2.0 + arc:
			var a: float = -PI * 0.5 + (way - half * 2.0) / 0.15
			belt.append(Vector2(half + cos(a) * r, sin(a) * r))
		elif way < half * 4.0 + arc:
			belt.append(Vector2(half - (way - half * 2.0 - arc), r))
		else:
			var a: float = PI * 0.5 + (way - half * 4.0 - arc) / 0.15
			belt.append(Vector2(-half + cos(a) * r, sin(a) * r))
	_put(plate(belt, 0.24, 0.012, _m.dark), Vector3.ZERO, Vector3(0.0, 90.0, 0.0))
	for z: float in [-0.28, 0.0, 0.28]:
		var r: float = 0.115 if z != 0.0 else 0.095
		_put(turned([Vector2(0.0, 0.0), Vector2(r, 0.0), Vector2(r, 0.13), Vector2(r * 0.86, 0.14), Vector2(r * 0.75, 0.115), Vector2(r * 0.35, 0.115), Vector2(r * 0.30, 0.15), Vector2(0.0, 0.155)], _m.metal, 18), Vector3(0.0, 0.0, z), Vector3(0.0, 0.0, -90.0))
		_put(ring(r * 0.52, r * 0.68, _m.accent), Vector3(0.118, 0.0, z), Vector3(0.0, 0.0, 90.0))
	_put(block(Vector3(0.30, 0.06, 0.98), 0.028, _m.coat), Vector3(0.0, 0.20, 0.0))
	_put(block(Vector3(0.05, 0.11, 0.62), 0.02, _m.coat), Vector3(0.13, 0.155, 0.0))


func _veh_hover() -> void:
	_put(turned([Vector2(0.10, -0.10), Vector2(0.17, -0.13), Vector2(0.235, -0.08), Vector2(0.25, 0.01), Vector2(0.21, 0.08), Vector2(0.15, 0.09), Vector2(0.13, 0.04), Vector2(0.10, -0.10)], _m.coat, 26))
	_put(ring(0.115, 0.165, _m.cyan), Vector3(0.0, -0.115, 0.0), Vector3.ZERO, "", Vector3(1.0, 0.7, 1.0))
	_put(turned([Vector2(0.0, -0.06), Vector2(0.05, -0.05), Vector2(0.055, 0.06), Vector2(0.0, 0.10)], _m.metal, 14))
	for i: int in range(5):
		_put(block(Vector3(0.13, 0.010, 0.055), 0.004, _m.metal), Vector3.ZERO, Vector3(24.0, float(i) * 72.0, 0.0)).translate_object_local(Vector3(0.09, 0.0, 0.0))
	_put(turned([Vector2(0.0, -0.36), Vector2(0.03, -0.30), Vector2(0.09, -0.18), Vector2(0.11, -0.11), Vector2(0.0, -0.10)], _m.flame_cyan, 16))
	_bar(Vector3(-0.32, 0.03, 0.0), Vector3(-0.18, 0.0, 0.0), 0.045, "metal")


func _veh_sail() -> void:
	_put(turned([Vector2(0.0, -0.04), Vector2(0.09, -0.04), Vector2(0.07, 0.03), Vector2(0.034, 0.06), Vector2(0.022, 1.06), Vector2(0.0, 1.08)], _m.metal, 12))
	# The cloth bulges in the wind: rows of a shallow shell between mast and leech.
	var rings: Array[PackedVector3Array] = []
	for i: int in range(9):
		var t: float = float(i) / 8.0
		var long: float = lerpf(0.66, 0.05, pow(t, 1.35))
		var row: PackedVector3Array = PackedVector3Array()
		for k: int in range(9):
			var u: float = float(k) / 8.0
			row.append(Vector3(sin(u * PI) * 0.13 * (1.0 - t * 0.7) + 0.006, 0.17 + t * 0.86, -0.03 - u * long))
		for k: int in range(8, -1, -1):
			var u: float = float(k) / 8.0
			row.append(Vector3(sin(u * PI) * 0.13 * (1.0 - t * 0.7) - 0.006, 0.17 + t * 0.86, -0.03 - u * long))
		rings.append(row)
	_put(Sculpt.loft(rings, _m.accent))
	_bar(Vector3(0.0, 0.15, 0.03), Vector3(0.0, 0.15, -0.72), 0.022, "metal")
	_put(plate([Vector2(0.0, 0.0), Vector2(0.20, 0.05), Vector2(0.0, 0.10)], 0.015, 0.004, _m.coat), Vector3(0.0, 0.97, 0.0), Vector3(0.0, 90.0, 0.0))
	_ball(Vector3(0.0, 1.09, 0.0), Vector3.ONE * 0.035, "cyan")


func _veh_turret() -> void:
	_gun(1.0, 0.052, 0.56)


func _veh_cannon_heavy() -> void:
	_gun(1.14, 0.084, 0.76)
	_put(block(Vector3(0.30, 0.14, 0.20), 0.05, _m.metal), Vector3(0.0, 0.20, -0.26))


func _gun(k: float, bore: float, long: float) -> void:
	_put(turned([Vector2(0.0, -0.04), Vector2(0.26 * k, -0.04), Vector2(0.27 * k, 0.0), Vector2(0.24 * k, 0.06), Vector2(0.0, 0.06)], _m.metal, 24), Vector3.ZERO, Vector3.ZERO, "VehTurretBase")
	_put(turned([Vector2(0.0, 0.05), Vector2(0.215 * k, 0.05), Vector2(0.235 * k, 0.10), Vector2(0.22 * k, 0.18), Vector2(0.17 * k, 0.26), Vector2(0.09 * k, 0.31), Vector2(0.0, 0.325)], _m.coat, 24), Vector3.ZERO, Vector3.ZERO, "VehTurretDome")
	_put(block(Vector3(0.20, 0.08, 0.12), 0.03, _m.glass), Vector3(0.0, 0.255, 0.12 * k), Vector3(18.0, 0.0, 0.0), "VehTurretOptic")
	_ball(Vector3(0.0, 0.16, 0.20 * k), Vector3.ONE * bore * 1.9, "metal")
	_put(turned([Vector2(bore * 1.35, 0.0), Vector2(bore * 1.25, long * 0.30), Vector2(bore * 0.95, long * 0.34), Vector2(bore * 0.85, long * 0.80), Vector2(bore * 1.35, long * 0.82), Vector2(bore * 1.40, long * 0.98), Vector2(bore * 0.85, long), Vector2(bore * 0.70, long * 0.9), Vector2(0.0, long * 0.9)], _m.dark, 16), Vector3(0.0, 0.16, 0.18 * k), Vector3(90.0, 0.0, 0.0), "VehTurretBarrel")
	_put(ring(bore * 1.25, bore * 1.60, _m.cyan), Vector3(0.0, 0.16, 0.18 * k + long * 0.90), Vector3(90.0, 0.0, 0.0), "VehTurretMuzzle")
	_put(turned([Vector2(0.0, 0.0), Vector2(0.05, 0.0), Vector2(0.045, 0.03), Vector2(0.0, 0.04)], _m.metal, 12), Vector3(-0.08 * k, 0.30, -0.05))


func _veh_speaker() -> void:
	_put(turned([Vector2(0.0, -0.08), Vector2(0.10, -0.08), Vector2(0.05, -0.03), Vector2(0.04, 0.10), Vector2(0.0, 0.10)], _m.metal, 14))
	_put(turned([Vector2(0.0, -0.16), Vector2(0.07, -0.16), Vector2(0.09, -0.06), Vector2(0.13, 0.05), Vector2(0.21, 0.14), Vector2(0.32, 0.20), Vector2(0.325, 0.225), Vector2(0.30, 0.225), Vector2(0.19, 0.16), Vector2(0.11, 0.08), Vector2(0.0, 0.06)], _m.accent, 26), Vector3(0.0, 0.18, 0.0), Vector3(80.0, 0.0, 0.0))
	_put(ring(0.29, 0.335, _m.coat), Vector3(0.0, 0.218, 0.215), Vector3(80.0, 0.0, 0.0))
	_ball(Vector3(0.0, 0.20, 0.10), Vector3(0.09, 0.09, 0.07), "amber")


func _veh_holo_projector() -> void:
	_put(turned([Vector2(0.0, -0.05), Vector2(0.23, -0.05), Vector2(0.24, 0.0), Vector2(0.19, 0.05), Vector2(0.15, 0.06), Vector2(0.12, 0.03), Vector2(0.0, 0.03)], _m.metal, 24))
	_put(ring(0.125, 0.16, _m.cyan), Vector3(0.0, 0.055, 0.0))
	_put(turned([Vector2(0.05, 0.04), Vector2(0.20, 0.30)], _m.holo, 20))
	_ball(Vector3(0.0, 0.42, 0.0), Vector3.ONE * 0.16, "cyan")
	var halo: MeshInstance3D = _put(ring(0.21, 0.24, _m.cyan), Vector3(0.0, 0.42, 0.0), Vector3(18.0, 0.0, 14.0))
	halo.scale = Vector3(1.0, 0.4, 1.0)


func _veh_cargo() -> void:
	for z: float in [-0.29, 0.29]:
		var tall: float = 0.36 if z < 0.0 else 0.28
		_put(block(Vector3(0.66, tall, 0.50), 0.045, _m.accent), Vector3(0.0, tall * 0.5 - 0.10, z))
		for x: float in [-0.20, 0.20]:
			_put(block(Vector3(0.055, tall + 0.03, 0.53), 0.02, _m.coat), Vector3(x, tall * 0.5 - 0.10, z))
		_put(block(Vector3(0.14, 0.05, 0.54), 0.02, _m.metal), Vector3(0.0, tall * 0.62 - 0.10, z))
	_put(block(Vector3(0.74, 0.06, 1.16), 0.025, _m.metal), Vector3(0.0, -0.11, 0.0))


func _veh_booster() -> void:
	_nozzle(0.12, "flame_amber")
	_put(ring(0.105, 0.145, _m.accent), Vector3(0.0, 0.0, 0.06), Vector3(90.0, 0.0, 0.0))


## A jet pointing to the back.
func _nozzle(r: float, flame: String) -> void:
	_put(turned([Vector2(0.0, -0.24), Vector2(r * 0.55, -0.22), Vector2(r * 1.05, -0.10), Vector2(r * 1.10, 0.04), Vector2(r * 0.80, 0.10), Vector2(r * 0.78, 0.13), Vector2(r * 1.15, 0.24), Vector2(r * 1.02, 0.25), Vector2(r * 0.60, 0.14), Vector2(0.0, 0.13)], _m.metal, 22), Vector3.ZERO, Vector3(-90.0, 0.0, 0.0))
	_put(turned([Vector2(0.0, 0.15), Vector2(r * 0.62, 0.16), Vector2(r * 0.80, 0.24), Vector2(r * 0.55, 0.36), Vector2(r * 0.22, 0.48), Vector2(0.0, 0.54)], _m[flame], 16), Vector3.ZERO, Vector3(-90.0, 0.0, 0.0))


# --- Buildings ------------------------------------------------------------------------------

func _bld_dome() -> void:
	_put(turned([Vector2(0.60, -0.10), Vector2(0.60, 0.04), Vector2(0.575, 0.18), Vector2(0.50, 0.33), Vector2(0.37, 0.46), Vector2(0.20, 0.55), Vector2(0.08, 0.60), Vector2(0.0, 0.61)], _m.accent, 48, 12), Vector3.ZERO, Vector3.ZERO, "BldDomeShell")
	_put(turned([Vector2(0.0, -0.32), Vector2(0.58, -0.32), Vector2(0.64, -0.29), Vector2(0.64, -0.25), Vector2(0.585, -0.23), Vector2(0.585, -0.13), Vector2(0.65, -0.10), Vector2(0.65, -0.05), Vector2(0.58, -0.03), Vector2(0.0, -0.03)], _m.metal, 32), Vector3.ZERO, Vector3.ZERO, "BldDomeCollar")
	_put(ring(0.60, 0.645, _m.cyan), Vector3(0.0, -0.035, 0.0), Vector3.ZERO, "BldDomeRing", Vector3(1.0, 0.6, 1.0))
	_put(turned([Vector2(0.0, 0.56), Vector2(0.11, 0.57), Vector2(0.12, 0.61), Vector2(0.06, 0.65), Vector2(0.035, 0.72), Vector2(0.018, 0.86), Vector2(0.0, 0.88)], _m.metal, 14), Vector3.ZERO, Vector3.ZERO, "BldDomeFinial")
	_ball(Vector3(0.0, 0.90, 0.0), Vector3.ONE * 0.065, "cyan", "BldDomeBeacon")
	_dome_trim()
	for i: int in range(8):
		var a: float = float(i) / 8.0 * TAU
		_put(block(Vector3(0.17, 0.085, 0.05), 0.02, _m.glass), Vector3(sin(a) * 0.585, -0.18, cos(a) * 0.585), Vector3(0.0, rad_to_deg(a), 0.0), "BldDomeWin_%d" % i)


## Ribs and lit dormers, so that a dome also has something to look at from above.
func _dome_trim() -> void:
	var shell: Array[Vector2] = [Vector2(0.60, 0.0), Vector2(0.575, 0.18), Vector2(0.50, 0.33), Vector2(0.37, 0.46), Vector2(0.20, 0.55), Vector2(0.07, 0.60)]
	for i: int in range(6):
		var a: float = float(i) / 6.0 * TAU
		var rib: Array[Vector3] = []
		for p: Vector2 in shell:
			rib.append(Vector3(sin(a) * p.x, p.y, cos(a) * p.x) * 1.015)
		_put(Sculpt.tube(rib, [0.040, 0.040, 0.038, 0.034, 0.028, 0.022], _m.amber, 6, 12))
		var b: float = a + TAU / 12.0
		var out: Vector3 = Vector3(sin(b), 0.0, cos(b))
		var turn: Vector3 = Vector3(0.0, rad_to_deg(b), 0.0)
		_put(plate(_gate(0.105, 0.25), 0.26, 0.014, _m.skin), out * 0.50 + Vector3.UP * 0.12, turn)
		_put(plate(_gate(0.066, 0.18), 0.02, 0.004, _m.amber), out * 0.635 + Vector3.UP * 0.140, turn)


func _bld_spire() -> void:
	_put(turned([Vector2(0.0, -0.30), Vector2(0.17, -0.28), Vector2(0.23, -0.16), Vector2(0.28, -0.12), Vector2(0.28, -0.02), Vector2(0.22, 0.02), Vector2(0.0, 0.02)], _m.coat, 22), Vector3.ZERO, Vector3.ZERO, "BldSpireCollar")
	_put(turned([Vector2(0.21, 0.0), Vector2(0.19, 0.06), Vector2(0.18, 0.40), Vector2(0.24, 0.46), Vector2(0.24, 0.49), Vector2(0.0, 0.49)], _m.skin, 22))
	_put(turned([Vector2(0.0, 0.47), Vector2(0.27, 0.47), Vector2(0.265, 0.50), Vector2(0.15, 0.64), Vector2(0.075, 0.82), Vector2(0.03, 1.02), Vector2(0.0, 1.04)], _m.accent, 22), Vector3.ZERO, Vector3.ZERO, "BldSpireShaft")
	_put(ring(0.235, 0.275, _m.cyan), Vector3(0.0, 0.465, 0.0), Vector3.ZERO, "BldSpireRing", Vector3(1.0, 0.6, 1.0))
	for i: int in range(5):
		var a: float = (float(i) + 0.25) / 5.0 * TAU
		_put(plate(_gate(0.038, 0.17), 0.03, 0.006, _m.glass), Vector3(sin(a) * 0.182, 0.16, cos(a) * 0.182), Vector3(0.0, rad_to_deg(a), 0.0))
	_ball(Vector3(0.0, 1.06, 0.0), Vector3.ONE * 0.05, "cyan", "BldSpireTip")


func _bld_pipe() -> void:
	_put(turned([Vector2(0.0, -0.10), Vector2(0.23, -0.10), Vector2(0.24, 0.02), Vector2(0.19, 0.08), Vector2(0.14, 0.66), Vector2(0.19, 0.76), Vector2(0.20, 0.82), Vector2(0.16, 0.83), Vector2(0.12, 0.72), Vector2(0.0, 0.70)], _m.coat, 22))
	for y: float in [0.24, 0.44]:
		_put(turned([Vector2(0.15, y - 0.035), Vector2(0.195 - y * 0.08, y - 0.03), Vector2(0.195 - y * 0.08, y + 0.03), Vector2(0.15, y + 0.035)], _m.accent, 22))
	_put(ring(0.10, 0.155, _m.amber), Vector3(0.0, 0.79, 0.0))
	# Three puffs, set in clay like everything else here.
	for puff: Vector4 in [Vector4(0.02, 0.92, 0.0, 0.10), Vector4(0.10, 1.05, -0.03, 0.13), Vector4(0.23, 1.21, -0.02, 0.09)]:
		_ball(Vector3(puff.x, puff.y, puff.z), Vector3(1.0, 0.85, 1.0) * puff.w, "smoke")


func _bld_arch() -> void:
	var wall: Array[Vector2] = [Vector2(-0.40, 0.0), Vector2(-0.38, 0.64), Vector2(0.38, 0.64), Vector2(0.40, 0.0)]
	var hole: Array[Vector2] = _gate(0.22, 0.54)
	hole.reverse()
	wall.append_array(hole)
	_put(plate(wall, 0.26, 0.018, _m.accent))
	_put(block(Vector3(0.90, 0.07, 0.34), 0.03, _m.coat), Vector3(0.0, 0.665, 0.0))
	_put(plate([Vector2(-0.40, 0.0), Vector2(0.40, 0.0), Vector2(0.20, 0.12), Vector2(0.0, 0.17), Vector2(-0.20, 0.12)], 0.26, 0.02, _m.coat), Vector3(0.0, 0.69, 0.0))
	_put(plate(_gate(0.22, 0.54), 0.05, 0.008, _m.glass), Vector3(0.0, 0.0, 0.085), Vector3.ZERO, "BldArchPortal")
	_put(turned([Vector2(0.0, 0.0), Vector2(0.10, 0.0), Vector2(0.105, 0.03), Vector2(0.07, 0.04), Vector2(0.0, 0.05)], _m.amber, 20), Vector3(0.0, 0.76, 0.12), Vector3(90.0, 0.0, 0.0), "BldArchCrest")
	for side: float in [-1.0, 1.0]:
		_put(turned([Vector2(0.0, 0.0), Vector2(0.075, 0.0), Vector2(0.075, 0.05), Vector2(0.05, 0.07), Vector2(0.045, 0.54), Vector2(0.075, 0.60), Vector2(0.075, 0.64), Vector2(0.0, 0.64)], _m.skin, 16), Vector3(0.31 * side, 0.0, 0.16))
	for i: int in range(3):
		_put(block(Vector3(0.70 + float(i) * 0.12, 0.05, 0.16 + float(i) * 0.09), 0.015, _m.metal), Vector3(0.0, 0.02 - float(i) * 0.045, 0.14 + float(i) * 0.045))


func _bld_wind_turbine() -> void:
	_put(turned([Vector2(0.0, -0.08), Vector2(0.15, -0.08), Vector2(0.13, 0.0), Vector2(0.075, 0.06), Vector2(0.040, 1.0), Vector2(0.0, 1.02)], _m.metal, 16))
	_put(turned([Vector2(0.0, -0.16), Vector2(0.06, -0.12), Vector2(0.085, 0.0), Vector2(0.075, 0.10), Vector2(0.05, 0.12), Vector2(0.05, 0.13), Vector2(0.065, 0.14), Vector2(0.05, 0.19), Vector2(0.0, 0.225)], _m.coat, 18), Vector3(0.0, 1.03, 0.0), Vector3(90.0, 0.0, 0.0))
	for i: int in range(3):
		var a: float = float(i) / 3.0 * 360.0 + 15.0
		var blade: MeshInstance3D = _put(plate([Vector2(-0.02, 0.03), Vector2(0.03, 0.03), Vector2(0.085, 0.14), Vector2(0.055, 0.36), Vector2(0.012, 0.62), Vector2(-0.012, 0.62), Vector2(-0.028, 0.30)], 0.022, 0.007, _m.accent), Vector3(0.0, 1.03, 0.16))
		blade.basis = Basis(Vector3.BACK, deg_to_rad(a)) * Basis(Vector3.UP, 0.35)


func _bld_solar_wing() -> void:
	var tilt: Vector3 = Vector3(26.0, 0.0, 0.0)
	_bar(Vector3(-0.06, 0.0, 0.0), Vector3(0.14, 0.05, 0.0), 0.04, "metal")
	_put(block(Vector3(0.72, 0.035, 0.44), 0.015, _m.metal), Vector3(0.42, 0.06, 0.0), tilt)
	for i: int in range(4):
		for z: float in [-0.103, 0.103]:
			var cell: MeshInstance3D = _put(block(Vector3(0.155, 0.02, 0.185), 0.008, _m.solar), Vector3(0.42, 0.06, 0.0), tilt)
			cell.translate_object_local(Vector3((float(i) - 1.5) * 0.17, 0.018, z))


func _bld_balcony() -> void:
	_put(turned([Vector2(0.0, -0.20), Vector2(0.06, -0.20), Vector2(0.12, -0.12), Vector2(0.27, -0.05), Vector2(0.31, -0.03), Vector2(0.31, 0.02), Vector2(0.0, 0.02)], _m.accent, 28))
	_put(ring(0.27, 0.305, _m.metal), Vector3(0.0, 0.17, 0.0))
	for i: int in range(9):
		var a: float = (float(i) / 8.0 - 0.5) * PI * 1.1
		_bar(Vector3(sin(a) * 0.288, 0.02, cos(a) * 0.288), Vector3(sin(a) * 0.288, 0.16, cos(a) * 0.288), 0.014, "metal")
	_ball(Vector3(-0.17, 0.08, 0.14), Vector3(0.08, 0.075, 0.08), "leaf")
	_ball(Vector3(0.17, 0.08, 0.14), Vector3(0.08, 0.075, 0.08), "leaf")


func _bld_clock_tower() -> void:
	_put(block(Vector3(0.50, 0.12, 0.50), 0.035, _m.coat), Vector3(0.0, 0.0, 0.0))
	_put(block(Vector3(0.42, 0.62, 0.42), 0.05, _m.skin, Vector2(0.88, 0.88)), Vector3(0.0, 0.32, 0.0))
	_put(block(Vector3(0.52, 0.06, 0.52), 0.025, _m.coat), Vector3(0.0, 0.62, 0.0))
	_put(block(Vector3(0.44, 0.40, 0.44), 0.05, _m.skin), Vector3(0.0, 0.82, 0.0))
	_put(turned([Vector2(0.0, 1.0), Vector2(0.39, 1.0), Vector2(0.38, 1.05), Vector2(0.21, 1.18), Vector2(0.10, 1.36), Vector2(0.03, 1.54), Vector2(0.0, 1.56)], _m.accent, 4), Vector3.ZERO, Vector3(0.0, 45.0 + 45.0, 0.0)).rotation_degrees.y = 0.0
	_ball(Vector3(0.0, 1.57, 0.0), Vector3.ONE * 0.045, "cyan")
	for side: float in [-1.0, 1.0]:
		var turn: Vector3 = Vector3(90.0 * side, 0.0, 0.0)
		_put(turned([Vector2(0.0, 0.0), Vector2(0.155, 0.0), Vector2(0.155, 0.02), Vector2(0.0, 0.022)], _m.amber, 24), Vector3(0.0, 0.82, 0.215 * side), turn)
		_put(ring(0.145, 0.185, _m.metal), Vector3(0.0, 0.82, 0.225 * side), turn)
		_put(block(Vector3(0.022, 0.11, 0.012), 0.005, _m.dark), Vector3(0.0, 0.865, 0.242 * side))
		_put(block(Vector3(0.080, 0.022, 0.012), 0.005, _m.dark), Vector3(0.034 * side, 0.82, 0.242 * side))
		_put(plate(_gate(0.055, 0.22), 0.03, 0.006, _m.glass), Vector3(0.0, 0.22, 0.20 * side))


func _bld_greenhouse() -> void:
	_put(turned([Vector2(0.0, -0.22), Vector2(0.44, -0.22), Vector2(0.50, -0.16), Vector2(0.50, -0.08), Vector2(0.45, -0.05), Vector2(0.42, -0.08), Vector2(0.0, -0.08)], _m.accent, 28))
	for bush: Vector4 in [Vector4(-0.19, 0.02, 0.10, 0.14), Vector4(0.18, 0.0, 0.14, 0.12), Vector4(0.06, 0.0, -0.20, 0.15)]:
		_ball(Vector3(bush.x, bush.y, bush.z), Vector3.ONE * bush.w, "leaf")
	_bar(Vector3(0.0, -0.08, 0.0), Vector3(0.0, 0.18, 0.0), 0.028, "coat")
	_ball(Vector3(0.0, 0.22, 0.0), Vector3(0.17, 0.12, 0.17), "leaf")
	for i: int in range(4):
		var a: float = float(i) / 4.0 * PI
		var dir: Vector3 = Vector3(sin(a), 0.0, cos(a))
		var rib: Array[Vector3] = []
		for k: int in range(9):
			var b: float = float(k) / 8.0 * PI
			rib.append(dir * cos(b) * 0.445 + Vector3.UP * (sin(b) * 0.44 - 0.05))
		_put(Sculpt.tube(rib, [0.016, 0.016, 0.016, 0.016, 0.016, 0.016, 0.016, 0.016, 0.016], _m.metal, 6, 20))
	_put(turned([Vector2(0.43, -0.06), Vector2(0.43, 0.04), Vector2(0.39, 0.17), Vector2(0.30, 0.29), Vector2(0.16, 0.37), Vector2(0.0, 0.39)], _m.pane, 26))
	_ball(Vector3(0.0, 0.41, 0.0), Vector3(0.07, 0.05, 0.07), "coat")


func _bld_monolith() -> void:
	_put(turned([Vector2(0.0, -0.08), Vector2(0.34, -0.08), Vector2(0.30, 0.03), Vector2(0.18, 0.07), Vector2(0.0, 0.07)], _m.coat, 7))
	var gem: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.13, 0.02), Vector2(0.17, 0.62), Vector2(0.0, 1.0)]
	_put(turned(gem, _m.gem, 6), Vector3.ZERO, Vector3.ZERO, "", Vector3(1.0, 1.15, 1.0))
	for s: Vector4 in [Vector4(16.0, 24.0, 0.62, 0.62), Vector4(140.0, 30.0, 0.50, 0.50), Vector4(250.0, 22.0, 0.70, 0.46)]:
		var piece: MeshInstance3D = _put(turned(gem, _m.gem, 6))
		piece.basis = Basis(Vector3.UP, deg_to_rad(s.x)) * Basis(Vector3.RIGHT, deg_to_rad(s.y)) * Basis.from_scale(Vector3(s.z, s.w, s.z))


# --- Ships ----------------------------------------------------------------------------------

func _ship_cockpit() -> void:
	_put(turned([Vector2(0.24, -0.16), Vector2(0.33, -0.13), Vector2(0.365, -0.06), Vector2(0.345, 0.0), Vector2(0.30, 0.01), Vector2(0.24, -0.16)], _m.metal, 28), Vector3.ZERO, Vector3.ZERO, "", Vector3(1.0, 1.0, 1.22))
	_ball(Vector3(0.0, -0.02, -0.02), Vector3(0.10, 0.13, 0.10), "dark")
	_ball(Vector3(0.0, -0.02, 0.0), Vector3(0.315, 0.26, 0.40), "glass")
	_put(Sculpt.tube([Vector3(-0.32, 0.0, -0.05), Vector3(-0.22, 0.19, -0.05), Vector3(0.0, 0.252, -0.05), Vector3(0.22, 0.19, -0.05), Vector3(0.32, 0.0, -0.05)], [0.020, 0.020, 0.020, 0.020, 0.020], _m.metal, 8, 14))


func _ship_hull_saucer() -> void:
	_put(turned([Vector2(0.0, -0.17), Vector2(0.28, -0.16), Vector2(0.60, -0.09), Vector2(0.84, -0.015), Vector2(0.84, 0.015), Vector2(0.62, 0.085), Vector2(0.38, 0.14), Vector2(0.0, 0.15)], _m.skin, 40), Vector3.ZERO, Vector3.ZERO, "ShipSaucerDisc")
	_put(turned([Vector2(0.80, -0.055), Vector2(0.88, -0.045), Vector2(0.905, 0.0), Vector2(0.88, 0.045), Vector2(0.80, 0.055)], _m.coat, 40), Vector3.ZERO, Vector3.ZERO, "ShipSaucerTrim")
	_put(ring(0.875, 0.92, _m.cyan), Vector3.ZERO, Vector3.ZERO, "ShipSaucerRim", Vector3(1.0, 0.5, 1.0))
	_put(ring(0.36, 0.43, _m.metal), Vector3(0.0, 0.135, 0.0))
	_ball(Vector3(0.0, 0.12, 0.0), Vector3(0.37, 0.25, 0.37), "glass", "ShipSaucerDome")
	for i: int in range(10):
		var a: float = float(i) / 10.0 * TAU
		_ball(Vector3(sin(a) * 0.66, 0.075, cos(a) * 0.66), Vector3(0.042, 0.022, 0.042), "amber")
	_put(ring(0.20, 0.27, _m.cyan), Vector3(0.0, -0.165, 0.0), Vector3.ZERO, "", Vector3(1.0, 0.5, 1.0))


func _ship_hull_needle() -> void:
	_put(turned([Vector2(0.0, -0.34), Vector2(0.26, -0.33), Vector2(0.285, -0.24), Vector2(0.26, 0.02), Vector2(0.19, 0.30), Vector2(0.10, 0.56), Vector2(0.035, 0.74), Vector2(0.0, 0.76)], _m.skin, 26), Vector3.ZERO, Vector3(90.0, 0.0, 0.0))
	_put(turned([Vector2(0.27, -0.16), Vector2(0.298, -0.15), Vector2(0.285, -0.04), Vector2(0.25, -0.03)], _m.coat, 26), Vector3.ZERO, Vector3(90.0, 0.0, 0.0))
	_put(turned([Vector2(0.09, 0.56), Vector2(0.108, 0.555), Vector2(0.040, 0.745), Vector2(0.0, 0.77)], _m.accent, 20), Vector3.ZERO, Vector3(90.0, 0.0, 0.0))
	_bar(Vector3(0.0, 0.0, 0.74), Vector3(0.0, 0.0, 1.0), 0.012, "metal")
	_ball(Vector3(0.0, 0.0, 1.0), Vector3.ONE * 0.026, "cyan")
	_ball(Vector3(0.0, 0.17, 0.10), Vector3(0.10, 0.09, 0.22), "glass")


func _ship_wings_ring() -> void:
	_put(ring(0.56, 0.68, _m.metal), Vector3.ZERO, Vector3(90.0, 0.0, 0.0))
	for z: float in [-0.045, 0.045]:
		_put(ring(0.60, 0.635, _m.cyan), Vector3(0.0, 0.0, z), Vector3(90.0, 0.0, 0.0))
	for i: int in range(6):
		var a: float = float(i) / 6.0 * TAU + 0.26
		_put(block(Vector3(0.16, 0.17, 0.17), 0.035, _m.coat), Vector3(cos(a) * 0.62, sin(a) * 0.62, 0.0), Vector3(0.0, 0.0, rad_to_deg(a)))
	_bar(Vector3(-0.60, 0.0, 0.0), Vector3(-0.30, 0.0, 0.0), 0.05, "metal")


func _ship_thruster() -> void:
	_nozzle(0.165, "flame_cyan")
	_put(turned([Vector2(0.17, -0.14), Vector2(0.200, -0.12), Vector2(0.200, -0.01), Vector2(0.175, 0.01)], _m.coat, 24), Vector3.ZERO, Vector3(-90.0, 0.0, 0.0))


func _ship_thruster_ion() -> void:
	_put(turned([Vector2(0.0, -0.22), Vector2(0.11, -0.20), Vector2(0.15, -0.10), Vector2(0.13, 0.02), Vector2(0.07, 0.05), Vector2(0.05, 0.24), Vector2(0.0, 0.26)], _m.metal, 20), Vector3.ZERO, Vector3(-90.0, 0.0, 0.0))
	for i: int in range(3):
		var r: float = 0.15 + float(i) * 0.022
		_put(ring(r - 0.022, r + 0.022, _m.coat if i < 2 else _m.amber), Vector3(0.0, 0.0, -0.06 - float(i) * 0.075), Vector3(90.0, 0.0, 0.0))
	for i: int in range(3):
		var a: float = float(i) / 3.0 * TAU
		var out: Vector3 = Vector3(sin(a), cos(a), 0.0)
		_bar(out * 0.13 + Vector3(0.0, 0.0, 0.04), out * 0.20 + Vector3(0.0, 0.0, -0.21), 0.014, "metal")
	_put(turned([Vector2(0.0, 0.18), Vector2(0.10, 0.20), Vector2(0.12, 0.28), Vector2(0.06, 0.42), Vector2(0.0, 0.56)], _m.flame_amber, 16), Vector3.ZERO, Vector3(-90.0, 0.0, 0.0))


func _ship_beam() -> void:
	_put(turned([Vector2(0.0, 0.06), Vector2(0.20, 0.06), Vector2(0.21, -0.02), Vector2(0.24, -0.05), Vector2(0.32, -0.04), Vector2(0.34, 0.03), Vector2(0.28, 0.09), Vector2(0.0, 0.10)], _m.metal, 28))
	_put(ring(0.22, 0.29, _m.cyan), Vector3(0.0, -0.045, 0.0), Vector3.ZERO, "", Vector3(1.0, 0.7, 1.0))
	_ball(Vector3(0.0, 0.03, 0.0), Vector3(0.10, 0.09, 0.10), "cyan")


func _ship_radar_dish() -> void:
	_put(turned([Vector2(0.0, -0.10), Vector2(0.10, -0.10), Vector2(0.08, -0.04), Vector2(0.035, 0.0), Vector2(0.030, 0.16), Vector2(0.0, 0.17)], _m.metal, 14))
	var tilt: Vector3 = Vector3(48.0, 0.0, 0.0)
	_put(turned([Vector2(0.0, 0.0), Vector2(0.10, 0.012), Vector2(0.21, 0.055), Vector2(0.31, 0.125), Vector2(0.315, 0.145), Vector2(0.29, 0.14), Vector2(0.20, 0.085), Vector2(0.10, 0.045), Vector2(0.0, 0.035)], _m.accent, 28), Vector3(0.0, 0.16, 0.0), tilt)
	var way: Basis = Basis.from_euler(Vector3(deg_to_rad(48.0), 0.0, 0.0))
	for i: int in range(3):
		var a: float = float(i) / 3.0 * TAU
		_bar(Vector3(0.0, 0.16, 0.0) + way * Vector3(sin(a) * 0.20, 0.08, cos(a) * 0.20), Vector3(0.0, 0.16, 0.0) + way * Vector3(0.0, 0.29, 0.0), 0.010, "metal")
	_ball(Vector3(0.0, 0.16, 0.0) + way * Vector3(0.0, 0.29, 0.0), Vector3.ONE * 0.042, "amber")


func _ship_laser_turret() -> void:
	_put(turned([Vector2(0.0, -0.12), Vector2(0.16, -0.12), Vector2(0.19, -0.06), Vector2(0.185, 0.04), Vector2(0.13, 0.13), Vector2(0.0, 0.17)], _m.coat, 22))
	_put(ring(0.165, 0.205, _m.metal), Vector3(0.0, -0.06, 0.0))
	for side: float in [-1.0, 1.0]:
		_put(turned([Vector2(0.0, 0.0), Vector2(0.045, 0.0), Vector2(0.045, 0.16), Vector2(0.026, 0.18), Vector2(0.026, 0.38), Vector2(0.040, 0.39), Vector2(0.040, 0.44), Vector2(0.0, 0.44)], _m.dark, 12), Vector3(0.08 * side, 0.01, 0.08), Vector3(90.0, 0.0, 0.0))
		_ball(Vector3(0.08 * side, 0.01, 0.525), Vector3(0.030, 0.030, 0.045), "cyan")


func _ship_shield_gen() -> void:
	_put(turned([Vector2(0.0, -0.20), Vector2(0.14, -0.20), Vector2(0.11, -0.13), Vector2(0.0, -0.10)], _m.metal, 18))
	_ball(Vector3.ZERO, Vector3.ONE * 0.13, "cyan")
	for turn: Vector3 in [Vector3(90.0, 0.0, 0.0), Vector3(20.0, 0.0, 62.0), Vector3(20.0, 0.0, -62.0)]:
		_put(ring(0.195, 0.23, _m.metal), Vector3.ZERO, turn)
	_ball(Vector3.ZERO, Vector3.ONE * 0.27, "holo")
