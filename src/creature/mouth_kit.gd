class_name MouthKit
extends RefCounted

## Builds the mouths. All of them sit on the skin at the origin and look along +z; the back
## end reaches into the head so that no seam shows. At scale 1 they fit a head of radius 0.33.

const BACK: float = -0.16

var _root: Node3D
var _skin: Material
var _coat: Material
var _accent: Material
var _horn: Material
var _dark: Material
var _gum: Material
var _jaw: Node3D = null


static func build(recipe: String, root: Node3D, skin: Material, coat: Material, accent: Material, horn: Material, dark: Material) -> void:
	var kit: MouthKit = MouthKit.new()
	kit._root = root
	kit._skin = skin
	kit._coat = coat
	kit._accent = accent
	kit._horn = horn
	kit._dark = dark
	kit._gum = PartMeshFactory.make_solid_material(Color(0.62, 0.16, 0.22), 0.45, 0.0)
	match recipe:
		"mouth_fang":
			kit._jaws(skin, 0.23, 0.17, 0.40, 0.72, 0.30, 0.05)
			kit._teeth(0.23, 0.40, 0.72, 0.05, [0.98, 0.86, 0.66, 0.50], [0.06, 0.13, 0.07, 0.06], 0.30)
			kit._nostrils_on(0.23, 0.17, 0.40, 0.72, 0.05, 0.019)
		"mouth_tusk":
			kit._jaws(skin, 0.27, 0.16, 0.36, 0.86, 0.16, 0.03)
			for side: float in [-1.0, 1.0]:
				root.add_child(Sculpt.horn([Vector3(0.19 * side, -0.06, 0.18), Vector3(0.27 * side, -0.02, 0.36), Vector3(0.29 * side, 0.14, 0.44), Vector3(0.24 * side, 0.30, 0.42)], 0.052, horn))
			kit._teeth(0.27, 0.36, 0.86, 0.03, [0.97, 0.80], [0.05, 0.05], 0.16)
			kit._nostrils_on(0.27, 0.16, 0.36, 0.86, 0.03, 0.026)
		"mouth_omni":
			kit._jaws(skin, 0.23, 0.17, 0.34, 0.74, 0.13, 0.10)
			var nose: MeshInstance3D = PartMeshFactory._sphere(0.075, accent)
			nose.scale = Vector3(1.25, 0.85, 0.80)
			nose.position = Vector3(0.0, 0.115, 0.31)
			root.add_child(nose)
			kit._teeth(0.23, 0.34, 0.74, 0.10, [0.99], [0.05], 0.13)
		"mouth_beak":
			kit._beak(0.17, 0.17, 0.44, 0.20, horn, horn, 0.14)
		"mouth_songbird":
			kit._beak(0.115, 0.105, 0.52, 0.03, accent, accent, 0.20)
		"mouth_duckbill":
			kit._bill()
		"mouth_mandible":
			kit._mandibles(skin)
		"cell_jaw_mouth":
			kit._jaws(kit._soft_coat(), 0.21, 0.13, 0.36, 0.70, 0.42, 0.02)
			kit._teeth(0.23, 0.38, 0.72, 0.02, [0.99, 0.88, 0.70, 0.52], [0.11, 0.15, 0.12, 0.09], 0.42)
		"cell_filter_mouth":
			kit._filter()
		"cell_proboscis":
			kit._trunk()
		"cell_siphon":
			kit._trumpet()


## A lighter coat, so the jaw does not weigh down the see-through body.
func _soft_coat() -> Material:
	var coat: StandardMaterial3D = _coat as StandardMaterial3D
	if coat == null:
		return _coat
	var light: StandardMaterial3D = coat.duplicate()
	light.albedo_color = coat.albedo_color.lightened(0.28)
	return light


# --- Shapes ---------------------------------------------------------------------------------

## How wide the muzzle still is at t: tip is the width in front, the end closes in an arc.
static func _taper(t: float, tip: float) -> float:
	var wide: float = lerpf(1.0, tip, smoothstep(0.0, 0.85, t))
	var arc: float = clampf((t - 0.62) / 0.38, 0.0, 1.0)
	return wide * sqrt(maxf(0.004, 1.0 - arc * arc))


static func _lip(t: float, smile: float) -> float:
	return smile * (1.0 - t) * (1.0 - t)


## One half of a muzzle, domed on one side and nearly flat along the lip.
func _half(mat: Material, wide: float, high: float, length: float, tip: float, smile: float, upper: bool) -> MeshInstance3D:
	var key: Array = ["jaw", wide, high, length, tip, smile, upper]
	var known: MeshInstance3D = Sculpt._known(key, mat)
	if known != null:
		return known
	var rings: Array[PackedVector3Array] = []
	for si: int in range(13):
		var u: float = float(si) / 12.0
		var t: float = 1.0 - pow(1.0 - u, 1.7)
		var w: float = wide * _taper(t, tip)
		var h: float = high * lerpf(1.0, 0.62, t) * sqrt(_taper(t, 1.0))
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(20):
			var ang: float = float(j) / 20.0 * TAU
			var up: float = sin(ang)
			var tall: float = h if (up > 0.0) == upper else 0.014
			ring.append(Vector3(-signf(cos(ang)) * pow(absf(cos(ang)), 0.75) * w, _lip(t, smile) + signf(up) * pow(absf(up), 0.85) * tall, lerpf(BACK, length, t)))
		rings.append(ring)
	var built: MeshInstance3D = _loft(rings, mat)
	Sculpt._shapes[key] = built.mesh
	return built


func _loft(rings: Array[PackedVector3Array], mat: Material) -> MeshInstance3D:
	return Sculpt.loft(rings, mat)


func _tube(points: Array[Vector3], radii: Array[float], mat: Material, sides: int = 10, steps: int = 12) -> void:
	_root.add_child(Sculpt.tube(points, radii, mat, sides, steps))


# --- Mouths ---------------------------------------------------------------------------------

## Upper and lower jaw, open by gape, with gums and tongue in between.
func _jaws(mat: Material, wide: float, high: float, length: float, tip: float, gape: float, smile: float) -> void:
	_root.add_child(_half(mat, wide, high, length, tip, smile, true))
	var hinge: Node3D = _hinge(gape, smile)
	hinge.add_child(_half(mat, wide * 0.93, high * 0.72, length * 0.94, tip, smile, false))
	var floor_gum: MeshInstance3D = _half(_gum, wide * 0.84, 0.03, length * 0.87, tip, smile, true)
	floor_gum.position.y = 0.006
	hinge.add_child(floor_gum)
	var roof: MeshInstance3D = _half(_gum, wide * 0.86, 0.03, length * 0.90, tip, smile, false)
	roof.position.y = -0.006
	_root.add_child(roof)
	var throat: MeshInstance3D = PartMeshFactory._sphere(0.1, _gum)
	throat.scale = Vector3(wide * 8.2, 0.40 + gape * 0.7, 1.3)
	throat.position = Vector3(0.0, smile * 0.8 - gape * 0.03, 0.0)
	_root.add_child(throat)
	var tongue: MeshInstance3D = PartMeshFactory._sphere(0.1, PartMeshFactory.make_solid_material(Color(0.93, 0.45, 0.50), 0.4, 0.0))
	tongue.scale = Vector3(wide * 4.6, 0.26, length * 4.0)
	tongue.position = Vector3(0.0, 0.034 + smile * 0.3, length * 0.40)
	hinge.add_child(tongue)


## The lower jaw turns around the corner of the mouth. Everything that belongs to it goes
## into the returned node. The animator opens and shuts it, see "_joint".
func _hinge(gape: float, smile: float) -> Node3D:
	if _jaw != null:
		return _jaw
	var at: Vector3 = Vector3(0.0, smile * 0.9, BACK * 0.6)
	var hinge: Node3D = _joint("JawJoint", at, Vector3(gape, 0.0, 0.0), Vector3(0.015, 0.0, 0.0), Vector3(maxf(gape + 0.30, 0.62), 0.0, 0.0))
	_jaw = Node3D.new()
	_jaw.position = -at
	hinge.add_child(_jaw)
	return _jaw


## A node that stays movable when the model is fused, because its name ends in "Joint".
func _joint(title: String, at: Vector3, rest: Vector3, shut: Vector3, wide: Vector3) -> Node3D:
	var joint: Node3D = Node3D.new()
	joint.name = title
	joint.position = at
	joint.rotation = rest
	joint.set_meta("jaw_rest", rest)
	joint.set_meta("jaw_shut", shut)
	joint.set_meta("jaw_wide", wide)
	_root.add_child(joint)
	return joint


## Teeth follow the lip on both sides; spots and lengths run from the front to the back.
func _teeth(wide: float, length: float, tip: float, smile: float, spots: Array, lengths: Array, gape: float) -> void:
	var hinge: Node3D = _hinge(gape, smile)
	for i: int in range(spots.size()):
		var t: float = spots[i]
		var size: float = lengths[i]
		for side: float in [-1.0, 1.0]:
			var x: float = maxf(0.035, wide * _taper(t, tip) * 0.88)
			var z: float = lerpf(BACK, length, t) - 0.022
			var upper: MeshInstance3D = PartMeshFactory._cone(size * 0.24 + 0.008, size, _horn)
			upper.position = Vector3(x * side, _lip(t, smile) - size * 0.42, z)
			upper.rotation = Vector3(PI, 0.0, 0.0)
			_root.add_child(upper)
			if i > 0 or spots.size() == 1:
				continue
			var lower: MeshInstance3D = PartMeshFactory._cone(size * 0.22 + 0.008, size * 0.8, _horn)
			lower.position = Vector3(wide * _taper(0.93, tip) * 0.80 * side, _lip(0.93, smile) + size * 0.32, lerpf(BACK, length, 0.93) * 0.94 - 0.03)
			hinge.add_child(lower)


## Nostrils on top of the muzzle, a little behind its tip.
func _nostrils_on(wide: float, high: float, length: float, tip: float, smile: float, r: float) -> void:
	var t: float = 0.84
	var h: float = high * lerpf(1.0, 0.62, t) * sqrt(_taper(t, 1.0))
	_nostrils(wide * _taper(t, tip) * 0.42, _lip(t, smile) + h * 0.93, lerpf(BACK, length, t), r)


func _nostrils(x: float, y: float, z: float, r: float) -> void:
	for side: float in [-1.0, 1.0]:
		var hole: MeshInstance3D = PartMeshFactory._sphere(r, _dark)
		hole.scale = Vector3(0.8, 1.0, 0.7)
		hole.position = Vector3(x * side, y, z)
		_root.add_child(hole)


## A beak that runs into a point; hook bends the upper tip down over the lower one.
func _beak(wide: float, high: float, length: float, hook: float, top: Material, bottom: Material, gape: float) -> void:
	_root.add_child(_beak_half(wide, high, length, hook, top, true))
	var hinge: Node3D = _hinge(gape, 0.0)
	# The lower half follows the curve of the upper one, so its tip stays below when shut.
	var part: float = 0.92 - hook * 0.9
	hinge.add_child(_beak_half(wide * 0.86, high * 0.55, length * part, hook * pow(part, 2.6) + 0.012, bottom, false))
	var inside: MeshInstance3D = PartMeshFactory._sphere(0.1, _gum)
	inside.scale = Vector3(wide * 7.6, 0.42, length * 2.6)
	inside.position = Vector3(0.0, -0.02, 0.02)
	_root.add_child(inside)
	# Soft skin where the beak grows out of the face.
	var cere: MeshInstance3D = PartMeshFactory._sphere(0.1, _skin)
	cere.scale = Vector3(wide * 11.5, high * 11.0, 1.1)
	cere.position = Vector3(0.0, high * 0.18, -0.07)
	_root.add_child(cere)
	_nostrils(wide * 0.50, high * 0.68, 0.075, 0.016)


func _beak_half(wide: float, high: float, length: float, hook: float, mat: Material, upper: bool) -> MeshInstance3D:
	var rings: Array[PackedVector3Array] = []
	for si: int in range(13):
		var t: float = float(si) / 12.0
		var w: float = maxf(0.003, wide * pow(1.0 - t, 0.72))
		var h: float = maxf(0.004, high * pow(1.0 - t, 0.62))
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(18):
			var ang: float = float(j) / 18.0 * TAU
			var up: float = sin(ang)
			var tall: float = h if (up > 0.0) == upper else minf(0.012, h)
			ring.append(Vector3(-cos(ang) * w, up * tall - hook * pow(t, 2.6), lerpf(BACK * 0.7, length, t) - hook * 0.35 * pow(t, 4.0)))
		rings.append(ring)
	return _loft(rings, mat)


## Broad and flat, widest in front, with a slight upward sweep.
func _bill() -> void:
	for upper: bool in [true, false]:
		var rings: Array[PackedVector3Array] = []
		var length: float = 0.50 if upper else 0.45
		for si: int in range(15):
			var t: float = 1.0 - pow(1.0 - float(si) / 14.0, 1.6)
			var arc: float = clampf((t - 0.66) / 0.34, 0.0, 1.0)
			var close: float = sqrt(maxf(0.004, 1.0 - arc * arc))
			var w: float = (0.17 + 0.10 * smoothstep(0.25, 0.85, t)) * close * (1.0 if upper else 0.90)
			var h: float = lerpf(0.17 if upper else 0.11, 0.045, smoothstep(0.0, 0.6, t)) * sqrt(close)
			var ring: PackedVector3Array = PackedVector3Array()
			for j: int in range(20):
				var ang: float = float(j) / 20.0 * TAU
				var up: float = sin(ang)
				var tall: float = h if (up > 0.0) == upper else 0.012
				ring.append(Vector3(-cos(ang) * w, up * tall + 0.07 * t * t - 0.02, lerpf(BACK, length, t)))
			rings.append(ring)
		var half: MeshInstance3D = _loft(rings, _accent if upper else _coat)
		if upper:
			_root.add_child(half)
		else:
			_hinge(0.16, 0.0).add_child(half)
	var inside: MeshInstance3D = PartMeshFactory._sphere(0.1, _gum)
	inside.scale = Vector3(1.65, 0.30, 2.9)
	inside.position = Vector3(0.0, -0.02, 0.08)
	_root.add_child(inside)
	_nostrils(0.055, 0.053, 0.14, 0.017)


## Insect jaws: two sickles that meet in front of a small mouth.
func _mandibles(mat: Material) -> void:
	var face: MeshInstance3D = PartMeshFactory._sphere(0.2, mat)
	face.scale = Vector3(1.10, 0.80, 0.75)
	_root.add_child(face)
	var hole: MeshInstance3D = PartMeshFactory._sphere(0.1, _gum)
	hole.scale = Vector3(1.0, 0.62, 0.55)
	hole.position = Vector3(0.0, -0.03, 0.125)
	_root.add_child(hole)
	for side: float in [-1.0, 1.0]:
		var ball: MeshInstance3D = PartMeshFactory._sphere(0.075, _coat)
		ball.position = Vector3(0.16 * side, 0.0, 0.09)
		_root.add_child(ball)
		var at: Vector3 = Vector3(0.15 * side, 0.0, 0.08)
		var hinge: Node3D = _joint("RightJawJoint" if side > 0.0 else "LeftJawJoint", at, Vector3(0.0, 0.08 * side, 0.0), Vector3(0.0, -0.05 * side, 0.0), Vector3(0.0, 0.62 * side, 0.0))
		hinge.add_child(Sculpt.horn([Vector3.ZERO, Vector3(0.14 * side, 0.01, 0.15), Vector3(0.09 * side, 0.0, 0.34), Vector3(-0.12 * side, -0.02, 0.44)], 0.068, _horn))
		for spot: Vector3 in [Vector3(0.065, 0.0, 0.21), Vector3(0.025, -0.005, 0.305)]:
			var notch: MeshInstance3D = PartMeshFactory._cone(0.026, 0.085, _horn)
			notch.position = Vector3(spot.x * side, spot.y, spot.z)
			notch.rotation = Vector3(0.0, 0.0, PI * 0.5 * side)
			hinge.add_child(notch)
		_tube([Vector3(0.05 * side, -0.09, 0.10), Vector3(0.08 * side, -0.13, 0.19), Vector3(0.05 * side, -0.12, 0.27)], [0.024, 0.020, 0.014], _coat, 8, 6)


## Round lips with a wreath of feelers that sweep food in.
func _filter() -> void:
	_cup(0.13, 0.17, 0.16, _coat)
	for i: int in range(11):
		var ang: float = float(i) / 11.0 * TAU
		var out: Vector3 = Vector3(cos(ang), sin(ang), 0.0)
		_tube([out * 0.15 + Vector3(0.0, 0.0, 0.13), out * 0.25 + Vector3(0.0, 0.0, 0.25), out * 0.24 + Vector3(0.0, 0.0, 0.40)], [0.024, 0.019, 0.008], _accent, 7, 6)


## A flexible trunk with folds and a soft round tip.
func _trunk() -> void:
	var points: Array[Vector3] = [Vector3(0.0, 0.0, BACK), Vector3(0.0, 0.01, 0.10), Vector3(0.0, 0.00, 0.30), Vector3(0.0, -0.05, 0.50), Vector3(0.0, -0.06, 0.60)]
	_tube(points, [0.21, 0.135, 0.085, 0.066, 0.085], _coat, 14, 18)
	for spot: Vector3 in [Vector3(0.0, 0.01, 0.12), Vector3(0.0, 0.005, 0.24), Vector3(0.0, -0.015, 0.36)]:
		var fold: MeshInstance3D = PartMeshFactory._sphere(0.1, _accent)
		fold.scale = Vector3(1.55 - spot.z * 1.7, 1.55 - spot.z * 1.7, 0.26)
		fold.position = spot
		_root.add_child(fold)
	var hole: MeshInstance3D = PartMeshFactory._sphere(0.058, _gum)
	hole.scale = Vector3(1.0, 1.0, 0.5)
	hole.position = Vector3(0.0, -0.062, 0.60)
	_root.add_child(hole)


func _trumpet() -> void:
	_cup(0.10, 0.25, 0.42, _accent)


## An open bell: out along the outer wall, over the lip and back inside.
func _cup(neck: float, mouth: float, length: float, mat: Material) -> void:
	var rings: Array[PackedVector3Array] = []
	for spot: Vector2 in [Vector2(neck * 1.5, BACK), Vector2(neck * 1.1, 0.0), Vector2(neck, length * 0.35), Vector2(lerpf(neck, mouth, 0.35), length * 0.65), Vector2(lerpf(neck, mouth, 0.80), length * 0.88), Vector2(mouth, length * 0.97), Vector2(mouth * 0.99, length), Vector2(mouth * 0.90, length * 0.99), Vector2(mouth * 0.66, length * 0.84), Vector2(neck * 0.7, length * 0.55)]:
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(20):
			var ang: float = float(j) / 20.0 * TAU
			ring.append(Vector3(-cos(ang) * spot.x, sin(ang) * spot.x, spot.y))
		rings.append(ring)
	_root.add_child(_loft(rings, mat))
	var hole: MeshInstance3D = PartMeshFactory._sphere(0.1, _gum)
	hole.scale = Vector3(mouth * 7.0, mouth * 7.0, 0.35)
	hole.position = Vector3(0.0, 0.0, length * 0.80)
	_root.add_child(hole)
