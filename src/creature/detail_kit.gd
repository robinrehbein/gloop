class_name DetailKit
extends RefCounted

## Builds legs, arms and ornaments. Joints and the length of every limb are fixed, because the
## animator and SpeciesMaker.LEG_REACH rely on them.

var _root: Node3D
var _skin: Material
var _coat: StandardMaterial3D
var _accent: StandardMaterial3D
var _horn: Material
var _dark: Material


static func build(recipe: String, root: Node3D, skin: Material, coat: StandardMaterial3D, accent: StandardMaterial3D, horn: Material, dark: Material, glow: Material) -> void:
	var kit: DetailKit = DetailKit.new()
	kit._root = root
	kit._skin = skin
	kit._coat = coat
	kit._accent = accent
	kit._horn = horn
	kit._dark = dark
	match recipe:
		"horn":
			kit._base(0.105)
			root.add_child(Sculpt.horn([Vector3(0.0, -0.04, 0.0), Vector3(0.0, 0.13, 0.03), Vector3(0.0, 0.29, -0.01), Vector3(0.0, 0.42, -0.13)], 0.082, horn, 0.07))
		"spike":
			kit._base(0.085)
			root.add_child(Sculpt.horn([Vector3(0.0, -0.04, 0.0), Vector3(0.0, 0.15, 0.01), Vector3(0.0, 0.37, -0.05)], 0.070, horn))
		"detail_antler":
			kit._antler()
		"crest_plume":
			kit._sail()
		"detail_frill":
			kit._frill()
		"detail_shell":
			kit._shell()
		"tail_club":
			kit._club()
		"poison_gland":
			kit._gland(glow)
		"electric_node":
			kit._sparker(glow)
		"detail_biolum":
			kit._base(0.055)
			root.add_child(Sculpt.tube([Vector3(0.0, -0.03, 0.0), Vector3(0.0, 0.14, -0.02), Vector3(0.0, 0.27, 0.05), Vector3(0.0, 0.27, 0.18)], [0.042, 0.026, 0.019, 0.015], skin, 8, 10))
			root.add_child(Sculpt.ball(Vector3(0.0, 0.255, 0.215), Vector3(0.082, 0.082, 0.090), glow))
		"wing_bat":
			kit._bat_wing()
		"wing_feathered":
			kit._feather_wing()
		"land_fin":
			kit._fin()
		"detail_feathers":
			kit._tail_fan()
		"cell_flagellum":
			root.add_child(Sculpt.tube([Vector3(0.0, 0.0, 0.08), Vector3(0.035, 0.0, -0.14), Vector3(-0.055, 0.0, -0.37), Vector3(0.05, 0.0, -0.60), Vector3(-0.02, 0.0, -0.84)], [0.085, 0.052, 0.038, 0.024, 0.003], glow, 9, 20))
		"cell_cilia":
			for i: int in range(6):
				var z: float = -0.17 + float(i) * 0.068
				var far: float = 0.30 - absf(float(i) - 2.5) * 0.022
				root.add_child(Sculpt.horn([Vector3(-0.03, 0.0, z), Vector3(far * 0.55, 0.02, z), Vector3(far, 0.0, z - 0.07)], 0.024, glow))
		"cell_jet":
			root.add_child(Sculpt.tube([Vector3(0.0, 0.0, 0.10), Vector3(0.0, 0.0, -0.04), Vector3(0.0, 0.0, -0.16), Vector3(0.0, 0.0, -0.25)], [0.17, 0.115, 0.125, 0.155], coat, 14, 12, 0.05))
			root.add_child(Sculpt.ball(Vector3(0.0, 0.0, -0.25), Vector3(0.125, 0.125, 0.012), dark))
			root.add_child(Sculpt.tube([Vector3(0.0, 0.0, -0.20), Vector3(0.0, 0.0, -0.34), Vector3(0.0, 0.0, -0.52)], [0.080, 0.065, 0.003], glow, 10, 8))
		_:
			if recipe.begins_with("leg_"):
				kit._leg(recipe)
			elif recipe.begins_with("arm_"):
				kit._arm(recipe)


## A low swelling of skin around the root of a part.
func _base(r: float) -> void:
	_root.add_child(Sculpt.ball(Vector3(0.0, -0.02, 0.0), Vector3(r, r * 0.55, r), _skin))


func _light_coat(amount: float) -> StandardMaterial3D:
	var light: StandardMaterial3D = _coat.duplicate()
	light.albedo_color = _coat.albedo_color.lightened(amount)
	return light


# --- Ornaments ------------------------------------------------------------------------------

func _antler() -> void:
	_base(0.08)
	_root.add_child(Sculpt.tube([Vector3(0.0, -0.03, 0.0), Vector3(0.06, 0.16, -0.05), Vector3(0.19, 0.32, -0.09), Vector3(0.23, 0.54, -0.02)], [0.046, 0.036, 0.028, 0.004], _horn, 9, 14))
	_root.add_child(Sculpt.horn([Vector3(0.045, 0.12, -0.04), Vector3(0.05, 0.19, 0.06), Vector3(0.05, 0.32, 0.12)], 0.027, _horn))
	_root.add_child(Sculpt.horn([Vector3(0.16, 0.28, -0.08), Vector3(0.28, 0.34, -0.06), Vector3(0.35, 0.47, -0.03)], 0.025, _horn))
	_root.add_child(Sculpt.horn([Vector3(0.21, 0.40, -0.08), Vector3(0.15, 0.48, -0.13), Vector3(0.12, 0.58, -0.13)], 0.022, _horn))


## A comb along the back: skin stretched between five rays.
func _sail() -> void:
	_root.add_child(Sculpt.ball(Vector3(0.0, -0.02, 0.0), Vector3(0.075, 0.05, 0.24), _skin))
	var rings: Array[PackedVector3Array] = []
	for i: int in range(25):
		var t: float = float(i) / 24.0
		var tall: float = _sail_height(t) * (0.84 + 0.16 * absf(cos(t * PI * 4.0)))
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(12):
			var ang: float = float(j) / 12.0 * TAU
			var up: float = 0.5 + 0.5 * sin(ang)
			# Leans back the higher it gets.
			ring.append(Vector3(-cos(ang) * 0.016, -0.03 + up * tall, 0.22 - t * 0.44 - up * tall * 0.38))
		rings.append(ring)
	_root.add_child(Sculpt.loft(rings, _accent))
	for i: int in range(5):
		var t: float = float(i) / 4.0
		var tall: float = _sail_height(t) + 0.035
		var foot: Vector3 = Vector3(0.0, -0.03, 0.22 - t * 0.44)
		_root.add_child(Sculpt.horn([foot, foot + Vector3(0.0, tall * 0.55, -tall * 0.20), foot + Vector3(0.0, tall, -tall * 0.40)], 0.026, _coat))


func _sail_height(t: float) -> float:
	return 0.10 + 0.30 * pow(sin(clampf(t * 0.86 + 0.10, 0.0, 1.0) * PI), 0.8)


## A neck shield, like a fan that stands upright behind the head.
func _frill() -> void:
	_root.add_child(Sculpt.ball(Vector3(0.0, 0.0, -0.02), Vector3(0.20, 0.17, 0.09), _skin))
	var rings: Array[PackedVector3Array] = []
	for i: int in range(29):
		var ang: float = lerpf(-1.45, 1.45, float(i) / 28.0)
		var far: float = 0.41 * (0.90 + 0.10 * absf(cos(float(i) / 28.0 * PI * 6.0))) * (1.0 - 0.16 * absf(ang) / 1.45)
		var out: Vector3 = Vector3(sin(ang), cos(ang), 0.0)
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(12):
			var a: float = float(j) / 12.0 * TAU
			var r: float = lerpf(0.08, far, 0.5 + 0.5 * sin(a))
			ring.append(out * r + Vector3(0.0, 0.0, -r * r * 0.75 - cos(a) * 0.018))
		rings.append(ring)
	_root.add_child(Sculpt.loft(rings, _accent))
	for i: int in range(7):
		var ang: float = lerpf(-1.45, 1.45, float(i) / 6.0)
		var far: float = 0.41 * (1.0 - 0.16 * absf(ang) / 1.45)
		var out: Vector3 = Vector3(sin(ang), cos(ang), 0.0)
		_root.add_child(Sculpt.tube([out * 0.08, out * far * 0.55 + Vector3(0.0, 0.0, -0.035), out * (far + 0.04) + Vector3(0.0, 0.0, -0.145)], [0.030, 0.021, 0.006], _coat, 8, 8))


## A domed shell with raised plates and a rounded brim.
func _shell() -> void:
	var half: Vector3 = Vector3(0.44, 0.27, 0.52)
	var mid: Vector3 = Vector3(0.0, 0.04, 0.0)
	_root.add_child(Sculpt.ball(mid, half, _coat))
	_root.add_child(Sculpt.ball(Vector3(0.0, 0.0, 0.0), Vector3(0.485, 0.065, 0.565), _horn))
	var plate: StandardMaterial3D = _light_coat(0.16)
	var spots: Array[Vector3] = [Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.78, 0.66), Vector3(0.0, 0.78, -0.66)]
	for side: float in [-1.0, 1.0]:
		for z: float in [0.42, -0.42]:
			spots.append(Vector3(0.66 * side, 0.72, z))
		spots.append(Vector3(0.90 * side, 0.45, 0.0))
	for spot: Vector3 in spots:
		var d: Vector3 = spot.normalized()
		var bump: MeshInstance3D = Sculpt.ball(mid + d * half, Vector3(0.150, 0.030, 0.165), plate)
		var up: Vector3 = (d / half).normalized()
		var ahead: Vector3 = (Vector3.BACK - up * up.z).normalized()
		bump.basis = Basis(up.cross(ahead), up, ahead) * Basis.from_scale(bump.scale)
		_root.add_child(bump)


## A bony mace at the end of the tail.
func _club() -> void:
	_root.add_child(Sculpt.tube([Vector3(0.0, 0.0, 0.10), Vector3(0.0, 0.0, -0.04), Vector3(0.0, 0.0, -0.16)], [0.17, 0.12, 0.10], _skin, 12, 8))
	_root.add_child(Sculpt.ball(Vector3(0.0, 0.0, -0.23), Vector3(0.15, 0.125, 0.16), _horn))
	for side: float in [-1.0, 1.0]:
		_root.add_child(Sculpt.ball(Vector3(0.115 * side, 0.0, -0.20), Vector3(0.115, 0.095, 0.125), _horn))
		_root.add_child(Sculpt.horn([Vector3(0.17 * side, 0.0, -0.20), Vector3(0.25 * side, 0.02, -0.22), Vector3(0.33 * side, 0.06, -0.28)], 0.050, _accent))
	for up: float in [-1.0, 1.0]:
		_root.add_child(Sculpt.horn([Vector3(0.0, 0.09 * up, -0.22), Vector3(0.0, 0.17 * up, -0.25), Vector3(0.0, 0.24 * up, -0.31)], 0.046, _accent))


## A swollen gland with a spout.
func _gland(glow: Material) -> void:
	_base(0.135)
	_root.add_child(Sculpt.tube([Vector3(0.0, -0.05, 0.0), Vector3(0.0, 0.06, 0.0), Vector3(0.0, 0.15, 0.01), Vector3(0.0, 0.23, 0.03), Vector3(0.0, 0.28, 0.05)], [0.10, 0.145, 0.105, 0.045, 0.062], glow, 14, 16))
	var hole: MeshInstance3D = Sculpt.ball(Vector3(0.0, 0.281, 0.051), Vector3(0.044, 0.014, 0.044), _dark)
	hole.rotation.x = 0.38
	_root.add_child(hole)


## A glowing bead held by four small claws.
func _sparker(glow: Material) -> void:
	_base(0.115)
	_root.add_child(Sculpt.ball(Vector3(0.0, 0.10, 0.0), Vector3(0.095, 0.105, 0.095), glow))
	for i: int in range(4):
		var ang: float = (float(i) + 0.5) * PI * 0.5
		var out: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
		_root.add_child(Sculpt.horn([out * 0.075 + Vector3(0.0, -0.03, 0.0), out * 0.13 + Vector3(0.0, 0.09, 0.0), out * 0.07 + Vector3(0.0, 0.23, 0.0)], 0.030, _coat))


# --- Wings ---

const WRIST: Vector3 = Vector3(0.36, 0.38, 0.12)
## Where the skin ends: at the flank, then at the tip of each finger.
const WING_EDGE: Array[Vector3] = [Vector3(-0.02, -0.04, -0.40), Vector3(0.36, 0.0, -0.58), Vector3(0.70, 0.10, -0.56), Vector3(0.93, 0.36, -0.30)]


## The arm rises to the wrist, the fingers fan out and down from there. So the skin stands
## upright and shows from the side as well as from above.
func _bat_wing() -> void:
	_root.add_child(Sculpt.ball(Vector3(-0.02, 0.0, 0.0), Vector3(0.13, 0.11, 0.15), _skin))
	_root.add_child(Sculpt.tube([Vector3(-0.04, -0.02, 0.0), Vector3(0.13, 0.14, 0.02), Vector3(0.26, 0.27, 0.08), WRIST], [0.080, 0.056, 0.040, 0.032], _skin, 10, 12))
	# Between body and wrist the skin hangs from the arm, further out from the wrist alone.
	_web([Vector3(-0.02, 0.0, 0.0), WRIST, WRIST, WRIST], WING_EDGE, 0.17, 0.055)
	for i: int in range(1, 4):
		var tip: Vector3 = WING_EDGE[i]
		var bow: Vector3 = Vector3(0.0, 0.018, 0.0)
		_root.add_child(Sculpt.tube([WRIST, WRIST.lerp(tip, 0.35) + bow, WRIST.lerp(tip, 0.7) + bow, tip + (tip - WRIST) * 0.05], [0.030, 0.021, 0.016, 0.004], _coat, 8, 10))
	_root.add_child(Sculpt.horn([WRIST, WRIST + Vector3(0.0, 0.08, 0.03), WRIST + Vector3(0.02, 0.12, 0.10)], 0.030, _horn))


## Skin stretched between rays. Ray i runs from front[i] to rear[i]; the edge is scalloped.
func _web(front: Array[Vector3], rear: Array[Vector3], scallop: float, billow: float) -> void:
	var fields: int = rear.size() - 1
	var steps: int = fields * 11
	var rings: Array[PackedVector3Array] = []
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps) * float(fields)
		var field: int = mini(int(t), fields - 1)
		var k: float = t - float(field)
		var slack: float = sin(k * PI)
		var from: Vector3 = front[field].lerp(front[field + 1], k)
		var to: Vector3 = rear[field].lerp(rear[field + 1], k).lerp(from, scallop * slack)
		var ring: PackedVector3Array = PackedVector3Array()
		for j: int in range(14):
			var ang: float = float(j) / 14.0 * TAU
			var along: float = 0.5 - 0.5 * cos(ang)
			ring.append(from.lerp(to, along) + Vector3(0.0, billow * slack * sin(along * PI) + sin(ang) * 0.007, 0.0))
		rings.append(ring)
	_root.add_child(Sculpt.loft(rings, _accent))


## A side fin, spread like a fan.
func _fin() -> void:
	_root.add_child(Sculpt.ball(Vector3(-0.02, 0.0, -0.02), Vector3(0.11, 0.10, 0.17), _skin))
	var tips: Array[Vector3] = [Vector3(0.34, 0.40, 0.06), Vector3(0.58, 0.34, -0.14), Vector3(0.62, 0.16, -0.36), Vector3(0.46, -0.02, -0.52), Vector3(0.22, -0.10, -0.50)]
	var roots: Array[Vector3] = []
	for i: int in range(5):
		roots.append(Vector3(0.02, 0.035 - 0.015 * float(i), 0.07 - 0.045 * float(i)))
		var tip: Vector3 = tips[i] * 1.06
		_root.add_child(Sculpt.tube([roots[i], roots[i].lerp(tip, 0.5) + Vector3(0.0, 0.012, 0.0), tip], [0.030, 0.019, 0.005], _coat, 8, 8))
	_web(roots, tips, 0.13, 0.02)


## Tail feathers stand like an open fan: the middle ones high, the outer ones to the side.
func _tail_fan() -> void:
	_root.add_child(Sculpt.ball(Vector3(0.0, 0.0, 0.0), Vector3(0.115, 0.10, 0.13), _skin))
	for row: int in range(2):
		var count: int = 7 - row * 2
		for i: int in range(count):
			var ang: float = lerpf(-1.05, 1.05, float(i) / float(count - 1))
			var way: Vector3 = Vector3(sin(ang), 0.12 + 0.62 * cos(ang), -cos(ang) * 0.95)
			var side: float = absf(float(i) - float(count - 1) * 0.5)
			var mat: Material = _skin if row == 1 else (_accent if i % 2 == 0 else _coat)
			_feather(Vector3(sin(ang) * 0.05, 0.03, -0.04), way, 0.27 if row == 1 else 0.56 - side * 0.03, 0.15, 20 * row + int(4.0 - side), mat, Vector3(0.0, 0.80, 0.60))


## Flight feathers fan out from the wrist and hang from the arm, shorter rows cover their roots.
func _feather_wing() -> void:
	_root.add_child(Sculpt.ball(Vector3(-0.02, 0.0, 0.0), Vector3(0.13, 0.11, 0.15), _skin))
	_root.add_child(Sculpt.tube([Vector3(-0.04, -0.02, 0.0), Vector3(0.13, 0.12, 0.03), Vector3(0.26, 0.25, 0.08), WRIST, Vector3(0.50, 0.42, 0.04)], [0.085, 0.062, 0.050, 0.042, 0.012], _skin, 10, 14))
	var hand: Vector3 = Vector3(0.50, 0.42, 0.04)
	var arm: Array[Vector3] = [Vector3(0.05, 0.04, -0.01), Vector3(0.14, 0.13, 0.02), Vector3(0.22, 0.22, 0.05), Vector3(0.30, 0.31, 0.08), Vector3(0.36, 0.37, 0.09)]
	for i: int in range(5):
		var k: float = float(i) / 4.0
		_feather(arm[i], Vector3(0.10, -0.40, -0.80).lerp(Vector3(0.30, -0.36, -0.74), k), lerpf(0.36, 0.50, k), 0.17, i, _accent if i % 2 == 0 else _coat)
	for i: int in range(6):
		var k: float = float(i) / 5.0
		_feather(WRIST.lerp(hand, k), Vector3(0.44, -0.30, -0.70).lerp(Vector3(1.0, 0.10, -0.22), k), lerpf(0.54, 0.60, k), 0.14, i + 5, _accent if i % 2 == 1 else _coat)
	for i: int in range(5):
		var k: float = float(i) / 4.0
		_feather(arm[i] + Vector3(0.0, 0.0, 0.015), Vector3(0.14, -0.40, -0.80).lerp(Vector3(0.40, -0.32, -0.70), k), lerpf(0.21, 0.27, k), 0.16, i + 21, _skin)
	for i: int in range(3):
		var k: float = float(i) / 2.0
		_feather(WRIST.lerp(hand, k * 0.8), Vector3(0.55, -0.26, -0.62).lerp(Vector3(1.0, 0.02, -0.30), k), 0.25, 0.14, i + 26, _skin)


## One feather along way. Layers lie on top of each other across the wing.
func _feather(from: Vector3, way: Vector3, length: float, wide: float, layer: int, mat: Material, face: Vector3 = Vector3(-0.55, 0.70, -0.45)) -> void:
	var x: Vector3 = way.normalized()
	var y: Vector3 = (face - x * face.dot(x)).normalized()
	var blade: MeshInstance3D = PartMeshFactory._make_swept_blade_mesh(length, wide, 0.018, -0.02, 0.03, mat)
	blade.basis = Basis(x, y, x.cross(y))
	blade.position = from + y * 0.0028 * float(layer)
	_root.add_child(blade)


# --- Limbs ----------------------------------------------------------------------------------

func _leg(recipe: String) -> void:
	var length: float = 0.48 if recipe == "leg_stubby" else (0.84 if recipe == "leg_runner" or recipe == "leg_hoof" else 0.74)
	var r: float = 0.115 if recipe == "leg_stubby" else (0.055 if recipe == "leg_insect" else 0.088)
	var hopper: bool = recipe == "leg_hopper"
	var upper: float = length * 0.52
	var lower: float = length * 0.50
	var knee_at: Vector3 = Vector3(0.08, -upper * 0.88, -0.04 if hopper else 0.03)

	# One line from hip to ankle: thigh, knee and shin have the same width where they meet, and
	# both ends run on inside the knee, so no edge shows.
	var hip: float = r * (1.16 if recipe == "leg_stubby" else 1.30)
	var mid: float = r * (1.12 if recipe == "leg_stubby" else (1.42 if hopper else 1.24))
	var bend: float = r * (0.98 if recipe == "leg_stubby" else 0.84)
	var calf: float = r * (0.94 if recipe == "leg_stubby" else 0.80)
	var thin: float = r * (0.86 if recipe == "leg_stubby" else 0.60)
	var thigh: MeshInstance3D = Sculpt.tube([Vector3(-0.05, 0.05, 0.0), Vector3(0.02, -upper * 0.25, 0.04 if hopper else 0.015), Vector3(0.07, -upper * 0.62, 0.0 if hopper else 0.03), knee_at, knee_at - Vector3(0.0, bend * 0.35, 0.0)], [hip, mid, (mid + bend) * 0.5, bend, bend * 0.93], _skin, 14, 16)
	thigh.name = "UpperSeg"
	_root.add_child(Sculpt.limb(Sculpt.ball(Vector3(-0.045, 0.045, 0.0), Vector3.ONE * hip * 1.01, _skin)))
	_root.add_child(Sculpt.limb(thigh))
	var knee: Node3D = Node3D.new()
	knee.name = "KneeJoint"
	knee.position = knee_at
	knee.set_meta("rest_rot", Vector3.ZERO)
	_root.add_child(knee)
	knee.add_child(Sculpt.limb(Sculpt.ball(Vector3.ZERO, Vector3.ONE * bend * 0.99, _skin)))
	var shin: MeshInstance3D = Sculpt.tube([Vector3(0.0, bend * 0.35, 0.0), Vector3.ZERO, Vector3(0.0, -lower * 0.38, -0.008), Vector3(0.0, -lower * 0.86, 0.02), Vector3(0.0, -lower * 0.95, 0.03)], [bend * 0.93, bend, calf, thin, thin * 1.08], _skin, 14, 16)
	shin.name = "LowerSeg"
	knee.add_child(Sculpt.limb(shin))

	match recipe:
		"leg_hoof":
			var sole: float = -lower * 0.95 - 0.06
			for side: float in [-1.0, 1.0]:
				knee.add_child(Sculpt.tube([Vector3(0.018 * side, sole + 0.14, 0.02), Vector3(0.034 * side, sole + 0.06, 0.045), Vector3(0.040 * side, sole, 0.065)], [r * 0.52, r * 0.66, r * 0.76], _dark, 10, 6))
			knee.add_child(Sculpt.ball(Vector3(0.0, sole + 0.13, 0.02), Vector3(r * 0.86, 0.045, r * 0.90), _coat))
		"leg_webbed":
			var sole: float = -lower * 0.96 - 0.02
			var rings: Array[PackedVector3Array] = []
			for i: int in range(17):
				var ang: float = lerpf(-0.72, 0.72, float(i) / 16.0)
				var far: float = 0.30 * (0.84 + 0.16 * absf(cos(float(i) / 16.0 * TAU)))
				var ring: PackedVector3Array = PackedVector3Array()
				for j: int in range(10):
					var a: float = float(j) / 10.0 * TAU
					var out: float = lerpf(-0.01, far, 0.5 + 0.5 * sin(a))
					ring.append(Vector3(sin(ang) * out, sole + 0.016 + cos(a) * 0.012 + (0.30 - out) * 0.10, cos(ang) * out))
				rings.append(ring)
			knee.add_child(Sculpt.loft(rings, _accent))
			for ang: float in [-0.70, 0.0, 0.70]:
				knee.add_child(_toe(Vector3(0.0, sole + 0.07, 0.0), ang, 0.31, 0.024, sole, _accent))
		_:
			var sole: float = -lower * 0.95 - r * 0.676
			var wide: float = 0.62 if recipe == "leg_stubby" else 0.52
			var far: float = r * (1.75 if recipe == "leg_stubby" else (3.0 if hopper else 2.4))
			var thick: float = r * (0.54 if recipe == "leg_stubby" else 0.40)
			knee.add_child(Sculpt.ball(Vector3(0.0, sole + r * 0.55, 0.03), Vector3(r * 0.95, r * 0.56, r * 1.05), _accent))
			var toes: Array[float] = [-wide, 0.0, wide]
			if recipe == "leg_insect":
				toes = [-0.45, 0.45]
			for ang: float in toes:
				knee.add_child(_toe(Vector3(0.0, sole + thick * 1.1, 0.03), ang, far, thick, sole, _accent))
				var tip: Vector3 = Vector3(sin(ang) * far, sole + thick * 0.9, 0.03 + cos(ang) * far)
				var way: Vector3 = Vector3(sin(ang), 0.0, cos(ang))
				knee.add_child(Sculpt.horn([tip - way * thick * 0.4, tip + way * thick * 0.7, tip + way * thick * 1.7 - Vector3(0.0, thick * 0.8, 0.0)], thick * 0.62, _horn))


## One toe that lies flat on the ground.
func _toe(from: Vector3, ang: float, far: float, thick: float, sole: float, mat: Material) -> MeshInstance3D:
	var way: Vector3 = Vector3(sin(ang), 0.0, cos(ang))
	var tip: Vector3 = Vector3(from.x, sole + thick, from.z) + way * far
	return Sculpt.tube([from, (from + tip) * 0.5 + Vector3(0.0, thick * 0.35, 0.0), tip - way * thick * 0.5, tip + way * thick * 0.25], [thick * 1.1, thick, thick * 0.96, thick * 0.45], mat, 9, 9)


func _arm(recipe: String) -> void:
	var elbow_at: Vector3 = Vector3(0.22, -0.15, 0.08)
	var arm: MeshInstance3D = Sculpt.tube([Vector3(-0.05, 0.03, 0.0), Vector3(0.07, -0.02, 0.01), Vector3(0.16, -0.09, 0.04), elbow_at, elbow_at + Vector3(0.01, -0.012, 0.012)], [0.115, 0.094, 0.074, 0.060, 0.048], _skin, 12, 14)
	arm.name = "UpperArm"
	_root.add_child(Sculpt.limb(Sculpt.ball(Vector3(-0.045, 0.028, 0.0), Vector3.ONE * 0.116, _skin)))
	_root.add_child(Sculpt.limb(arm))
	var elbow: Node3D = Node3D.new()
	elbow.name = "ElbowJoint"
	elbow.position = elbow_at
	elbow.set_meta("rest_rot", Vector3.ZERO)
	_root.add_child(elbow)
	var wrist: Vector3 = Vector3(0.14, -0.09, 0.22)
	elbow.add_child(Sculpt.limb(Sculpt.ball(Vector3.ZERO, Vector3.ONE * 0.060, _skin)))
	elbow.add_child(Sculpt.limb(Sculpt.tube([Vector3.ZERO, wrist * 0.35 + Vector3(0.0, -0.008, 0.0), wrist], [0.059, 0.062, 0.044], _skin, 12, 9)))
	var hand: Node3D = Node3D.new()
	hand.name = "HandPivot"
	hand.position = wrist
	elbow.add_child(hand)
	match recipe:
		"arm_claw":
			hand.add_child(Sculpt.limb(Sculpt.ball(Vector3(0.0, 0.0, 0.02), Vector3(0.072, 0.050, 0.068), _skin)))
			for x: float in [-1.0, 0.0, 1.0]:
				hand.add_child(Sculpt.horn([Vector3(0.042 * x, 0.0, 0.04), Vector3(0.062 * x, 0.022, 0.13), Vector3(0.066 * x, -0.02, 0.21), Vector3(0.050 * x, -0.09, 0.235)], 0.030, _horn))
		"arm_pincer":
			hand.add_child(Sculpt.ball(Vector3(0.0, 0.0, 0.05), Vector3(0.085, 0.065, 0.10), _coat))
			for x: float in [-1.0, 1.0]:
				hand.add_child(Sculpt.horn([Vector3(0.035 * x, 0.0, 0.08), Vector3(0.105 * x, 0.0, 0.17), Vector3(0.085 * x, 0.0, 0.27), Vector3(0.008 * x, 0.0, 0.32)], 0.050 if x < 0.0 else 0.040, _coat))
		"arm_hammer":
			hand.add_child(Sculpt.ball(Vector3(0.0, 0.0, 0.06), Vector3(0.125, 0.115, 0.135), _horn))
			for spot: Vector3 in [Vector3(0.0, 0.03, 0.175), Vector3(0.085, 0.0, 0.135), Vector3(-0.085, 0.0, 0.135), Vector3(0.0, 0.10, 0.09)]:
				hand.add_child(Sculpt.ball(spot, Vector3.ONE * 0.048, _horn))
		_:
			var broad: bool = recipe == "arm_percussion"
			hand.add_child(Sculpt.limb(Sculpt.ball(Vector3(0.0, 0.0, 0.04), Vector3(0.095, 0.060, 0.090) if broad else Vector3(0.068, 0.042, 0.070), _accent if broad else _skin)))
			for x: float in [-1.0, 0.0, 1.0]:
				hand.add_child(Sculpt.limb(Sculpt.tube([Vector3(0.045 * x, 0.0, 0.06), Vector3(0.066 * x, 0.012, 0.13), Vector3(0.070 * x, -0.025, 0.185)], [0.026, 0.023, 0.026], _accent if broad else _skin, 8, 7)))
				if not broad:
					hand.add_child(Sculpt.ball(Vector3(0.070 * x, -0.028, 0.190), Vector3.ONE * 0.027, _accent))
			hand.add_child(Sculpt.limb(Sculpt.tube([Vector3(-0.05, -0.01, 0.03), Vector3(-0.10, -0.03, 0.07), Vector3(-0.10, -0.05, 0.12)], [0.025, 0.023, 0.018], _accent if broad else _skin, 8, 6)))
