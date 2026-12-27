class_name SpeciesMaker
extends RefCounted

## Rolls species that look as if they had grown: first a body plan (hunter, grazer, wader ...),
## then a spine for it, then parts that fit the plan. Every part sits on the skin where it
## belongs, legs are exactly as long as the hip is high, and the colours follow one harmony.

const Spine: Script = preload("res://src/creature/spine_mesh_builder.gd")

## How far each leg reaches below its hip at scale 1.
const LEG_REACH: Dictionary = {
	"leg_stubby": 0.52, "leg_runner": 0.82, "leg_hopper": 0.73, "leg_insect": 0.71, "leg_hoof": 0.82, "leg_webbed": 0.72,
}
const MOUTHS: Dictionary = {
	"carnivore": ["mouth_fang", "mouth_tusk", "mouth_mandible"],
	"herbivore": ["mouth_beak", "mouth_songbird", "mouth_duckbill"],
	"omnivore": ["mouth_omni"],
}
const CELL_MOUTHS: Dictionary = {
	"carnivore": ["cell_jaw_mouth", "cell_pincer_mouth"],
	"herbivore": ["cell_filter_mouth", "cell_siphon"],
	"omnivore": ["cell_proboscis"],
}
const BONE: String = "#efe2c4"

const LAND_PLANS: Dictionary = {
	"carnivore": ["stalker", "stalker", "raptor", "raptor", "drake", "crawler", "ape", "toad"],
	"herbivore": ["grazer", "grazer", "giant", "wader", "tank", "toad", "crawler", "hopper"],
	"omnivore": ["ape", "ape", "wader", "raptor", "tank", "hopper", "drake", "toad"],
}
const CELL_PLANS: Dictionary = {
	"carnivore": ["hunter", "hunter", "eel", "lurker", "beetle"],
	"herbivore": ["drop", "ray", "puffer", "eel", "drop"],
	"omnivore": ["ray", "drop", "beetle", "eel", "puffer"],
}

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _nodes: Array[Dictionary] = []
var _parts: Array[Dictionary] = []
var _budget: int = -1
var _spent: int = 0
## Legs, mouth and eyes are never left out, whatever the budget.
var _must: bool = false


## budget: DNA the design may cost, below zero means no limit. What does not fit is left out.
static func roll(seed_val: int, mode: String, diet: String, budget: int = -1) -> Dictionary:
	var maker: SpeciesMaker = SpeciesMaker.new()
	maker._rng.seed = seed_val
	maker._budget = budget
	var fed: String = diet if MOUTHS.has(diet) else ["carnivore", "herbivore", "omnivore"][maker._rng.randi_range(0, 2)]
	if mode == "cell":
		maker._make_cell(maker._pick(CELL_PLANS[fed]), fed)
	else:
		maker._make_land(maker._pick(LAND_PLANS[fed]), fed)
	return {"spine_nodes": maker._nodes, "parts": maker._parts, "colors": maker._colors()}


# --- Dice -----------------------------------------------------------------------------------

func _pick(list: Array) -> Variant:
	return list[_rng.randi_range(0, list.size() - 1)]


func _r(low: float, high: float) -> float:
	return _rng.randf_range(low, high)


func _chance(p: float) -> bool:
	return _rng.randf() < p


# --- Building -------------------------------------------------------------------------------

func _node(y: float, z: float, radius: float) -> void:
	_nodes.append({"pos": [0.0, y, z], "radius": radius})


func _radius(t: float) -> float:
	return float(Spine.evaluate_socket(_nodes, t, Vector3.UP)["radius"])


## Puts a part on the skin: t runs from the nose (0) to the tip of the tail (1).
func _add(id: String, t: float, dir: Vector3, size: float, both: bool = false, rot: Vector3 = Vector3.ZERO, tint: String = "", embed: float = 0.05) -> bool:
	var cost: int = int(PartCatalog.get_part(id).get("dna_cost", 10))
	if not _must and _budget >= 0 and _spent + cost > _budget:
		return false
	_spent += cost
	var at: Vector3 = Spine.evaluate_socket(_nodes, t, dir, embed)["pos"]
	var part: Dictionary = {
		"id": id, "pos": [at.x, at.y, at.z], "rot": [rot.x, rot.y, rot.z],
		"scale": clampf(size, 0.4, 2.4), "mirrored": both,
		"spine_t": t, "local_dir": [dir.x, dir.y, dir.z], "embed": embed,
	}
	if not tint.is_empty():
		part["color"] = tint
	_parts.append(part)
	return true


## Lifts the body until the hips are high enough for these legs, then gives every pair the
## size that puts its feet on the ground.
func _stand(id: String, hips: Array[float], tall: float, spread: float = 0.82) -> void:
	var dir: Vector3 = Vector3(spread, -0.55, 0.0)
	var reach: float = LEG_REACH[id]
	var lowest: float = INF
	for t: float in hips:
		lowest = minf(lowest, (Spine.evaluate_socket(_nodes, t, dir, 0.10)["pos"] as Vector3).y)
	var lift: float = reach * tall - lowest
	for n: Dictionary in _nodes:
		n["pos"][1] = float(n["pos"][1]) + lift
	_must = true
	for t: float in hips:
		var hip: float = (Spine.evaluate_socket(_nodes, t, dir, 0.10)["pos"] as Vector3).y
		_add(id, t, dir, hip / reach, true, Vector3.ZERO, "", 0.10)
	_must = false


func _face(mouth: String, eye: String, eye_size: float = 1.0) -> void:
	_must = true
	var head: float = _radius(0.0)
	_add(mouth, 0.0, Vector3(0.0, -0.10, 1.0).normalized(), head / 0.36 * _r(1.0, 1.25))
	var size: float = head / 0.38 * eye_size
	match eye:
		"eye_cyclops":
			_add(eye, 0.02, Vector3(0.0, 0.62, 0.72).normalized(), size * 0.95)
		"eye_stalk":
			_add(eye, 0.03, Vector3(0.50, 0.86, 0.10).normalized(), size * _r(0.9, 1.3), true, Vector3(0.0, 0.2, -0.25))
		_:
			_add(eye, 0.02, Vector3(0.62, 0.52, 0.56).normalized(), size * _r(0.85, 1.15), true, Vector3(0.0, 0.42, 0.0))
	_must = false


## A row along the back, highest over the shoulders.
func _ridge(id: String, from: float, to: float, count: int, size: float, tint: String = "") -> void:
	for i: int in range(count):
		var share: float = float(i) / float(maxi(1, count - 1))
		var lean: float = -0.35 - share * 0.25
		_add(id, lerpf(from, to, share), Vector3.UP, size * (0.62 + 0.38 * sin((share * 0.8 + 0.2) * PI)), false, Vector3(lean, 0.0, 0.0), tint, 0.06)


## Armour hugs the back: as wide as the body and sunk into it.
func _shell(id: String, t: float) -> void:
	_add(id, t, Vector3.UP, _radius(t) / 0.44 * _r(0.98, 1.10), false, Vector3.ZERO, "", 0.25)


func _crown_of_head(chance: float) -> void:
	if not _chance(chance):
		return
	var size: float = _radius(0.05) / 0.36
	match _rng.randi_range(0, 3):
		0:
			_add("detail_horn", 0.07, Vector3(0.52, 0.85, 0.0).normalized(), size * _r(1.0, 1.7), true, Vector3(_r(-0.5, 0.3), 0.0, -0.35), BONE)
		1:
			_add("detail_antler", 0.08, Vector3(0.42, 0.90, 0.0).normalized(), size * _r(1.1, 1.7), true, Vector3(-0.2, 0.0, 0.0), BONE)
		2:
			_add("detail_frill", 0.14, Vector3(0.0, 1.0, -0.1).normalized(), size * _r(1.2, 1.8), false, Vector3(-0.35, 0.0, 0.0))
		3:
			_add("detail_crest", 0.08, Vector3.UP, size * _r(0.9, 1.4), false, Vector3(-0.3, 0.0, 0.0))


func _tail_end(options: Array) -> void:
	var id: String = _pick(options)
	if id.is_empty():
		return
	if id == "detail_feathers":
		_add(id, 0.97, Vector3(0.0, 0.0, -1.0), _r(1.4, 2.0), false, Vector3(0.25, 0.0, 0.0), "", 0.12)
	else:
		_add(id, 1.0, Vector3(0.0, 0.0, -1.0), clampf(_radius(1.0) / 0.20, 0.7, 1.5) * _r(0.9, 1.2))


# --- Land animals ---------------------------------------------------------------------------

func _make_land(plan: String, diet: String) -> void:
	var mouth: String = _pick(MOUTHS[diet])
	# Sickle jaws belong to insects.
	if diet == "carnivore" and (mouth == "mouth_mandible") != (plan == "crawler"):
		mouth = "mouth_mandible" if plan == "crawler" else _pick(["mouth_fang", "mouth_tusk"])
	var k: float = _r(0.90, 1.12)
	match plan:
		"stalker":
			# Deep chest, narrow waist, head carried low in front.
			_node(0.30, 1.05, 0.27 * k)
			_node(0.26, 0.66, 0.26 * k)
			_node(0.10, 0.20, 0.41 * k)
			_node(0.12, -0.30, 0.28 * k)
			_node(0.10, -0.66, 0.32 * k)
			_node(0.16, -1.10, 0.15)
			_node(_r(0.25, 0.60), -1.60, 0.14)
			_stand(_pick(["leg_runner", "leg_runner", "leg_stubby", "leg_hoof"]), [0.33, 0.65], _r(0.95, 1.25))
			_face(mouth, _pick(["eye_fierce", "eye_fierce", "eye_tri", "eye_button"]))
			if _chance(0.55):
				_ridge(_pick(["detail_spike", "detail_crest"]), 0.24, 0.78, _rng.randi_range(3, 5), _r(0.6, 1.0))
			_crown_of_head(0.55)
			_tail_end(["", "", "detail_tailclub", "detail_feathers"])
		"raptor":
			# Balances on two legs, a heavy tail behind and small arms in front.
			_node(0.62, 0.94, 0.30 * k)
			_node(0.46, 0.56, 0.25 * k)
			_node(0.16, 0.16, 0.38 * k)
			_node(0.08, -0.26, 0.36 * k)
			_node(0.14, -0.86, 0.20 * k)
			_node(_r(0.18, 0.42), -1.50, 0.14)
			_stand(_pick(["leg_runner", "leg_runner", "leg_hopper"]), [0.54], _r(1.10, 1.45))
			_face(mouth, _pick(["eye_fierce", "eye_button", "eye_tri"]))
			_add(_pick(["arm_claw", "arm_pincer", "arm_grasper"]), 0.33, Vector3(0.90, -0.30, 0.25).normalized(), _r(0.6, 0.85), true)
			_crown_of_head(0.65)
			if _chance(0.45):
				_ridge("detail_spike", 0.30, 0.82, _rng.randi_range(3, 5), _r(0.5, 0.8))
			_tail_end(["", "detail_feathers", "detail_tailclub"])
		"drake":
			_node(0.72, 1.12, 0.25 * k)
			_node(0.62, 0.78, 0.19 * k)
			_node(0.20, 0.42, 0.27 * k)
			_node(0.04, -0.02, 0.38 * k)
			_node(0.08, -0.52, 0.28 * k)
			_node(0.06, -1.05, 0.17)
			_node(_r(0.2, 0.5), -1.62, 0.14)
			_stand(_pick(["leg_stubby", "leg_runner", "leg_insect"]), [0.36, 0.64], _r(1.0, 1.25))
			_face(mouth, _pick(["eye_fierce", "eye_tri", "eye_button"]))
			_add(_pick(["wing_bat", "wing_bat", "wing_feathered"]), 0.42, Vector3(0.66, 0.75, 0.0).normalized(), _r(1.4, 1.8), true, Vector3(0.0, 0.0, 0.05))
			_add("detail_horn", 0.05, Vector3(0.52, 0.85, 0.0).normalized(), _r(0.7, 1.0), true, Vector3(-0.8, 0.0, -0.3), BONE)
			_ridge("detail_spike", 0.20, 0.86, _rng.randi_range(3, 5), _r(0.45, 0.7))
			_tail_end(["", "detail_tailclub"])
		"ape":
			# Upright: head on top, broad shoulders, long arms.
			_node(1.02, 0.30, 0.33 * k)
			_node(0.70, 0.16, 0.24 * k)
			_node(0.42, 0.06, 0.38 * k)
			_node(0.06, -0.06, 0.32 * k)
			_node(-0.10, -0.34, 0.15)
			_stand(_pick(["leg_stubby", "leg_hoof", "leg_hopper", "leg_runner"]), [0.70], _r(0.85, 1.15), 0.72)
			_face(mouth, _pick(["eye_button", "eye_cyclops", "eye_stalk", "eye_tri", "eye_fierce"]), 1.05)
			_add(_pick(["arm_grasper", "arm_percussion", "arm_hammer", "arm_claw"]), 0.46, Vector3(0.98, 0.18, 0.0).normalized(), _r(1.0, 1.35), true)
			_crown_of_head(0.70)
			if _chance(0.35):
				_ridge("detail_spike", 0.40, 0.80, 3, _r(0.5, 0.8))
		"grazer":
			# Barrel on slim legs, neck up, small head.
			_node(1.02, 1.02, 0.23 * k)
			_node(0.74, 0.84, 0.18 * k)
			_node(0.26, 0.52, 0.29 * k)
			_node(0.08, 0.05, 0.42 * k)
			_node(0.10, -0.48, 0.38 * k)
			_node(0.12, -0.92, 0.15)
			_stand(_pick(["leg_hoof", "leg_hoof", "leg_runner"]), [0.45, 0.80], _r(1.05, 1.45), 0.74)
			_face(mouth, _pick(["eye_button", "eye_button", "eye_stalk"]), 1.1)
			var size: float = _r(1.0, 1.5)
			if _chance(0.75):
				_add(_pick(["detail_antler", "detail_horn"]), 0.05, Vector3(0.45, 0.89, 0.0).normalized(), size * 0.85, true, Vector3(-0.25, 0.0, -0.25), BONE)
			if _chance(0.3):
				_ridge("detail_crest", 0.14, 0.42, 3, 0.6)
			_tail_end(["", "detail_feathers"])
		"giant":
			# Long neck, long tail, legs like columns.
			_node(1.55, 1.25, 0.22 * k)
			_node(1.28, 1.02, 0.17)
			_node(0.72, 0.76, 0.20)
			_node(0.20, 0.36, 0.40 * k)
			_node(0.06, -0.14, 0.52 * k)
			_node(0.10, -0.64, 0.38 * k)
			_node(0.06, -1.20, 0.18)
			_node(_r(0.10, 0.35), -1.75, 0.14)
			_stand("leg_stubby", [0.44, 0.70], _r(1.20, 1.55), 0.72)
			_face(mouth, _pick(["eye_button", "eye_stalk"]), 1.15)
			if _chance(0.65):
				_ridge(_pick(["detail_crest", "detail_spike"]), 0.36, 0.84, _rng.randi_range(4, 6), _r(0.7, 1.05))
			_tail_end(["", "detail_tailclub", "detail_tailclub"])
		"tank":
			# Low, wide and armoured.
			_node(0.06, 0.98, 0.30 * k)
			_node(0.16, 0.56, 0.38 * k)
			_node(0.22, 0.02, 0.55 * k)
			_node(0.14, -0.52, 0.44 * k)
			_node(0.02, -1.00, 0.18)
			_stand(_pick(["leg_stubby", "leg_stubby", "leg_hoof"]), [0.30, 0.68], _r(0.80, 1.0))
			_face(mouth, _pick(["eye_button", "eye_fierce", "eye_compound"]), 0.85)
			if _chance(0.6):
				_shell("detail_shell", 0.50)
			else:
				_ridge("detail_spike", 0.28, 0.80, 5, _r(0.9, 1.3), BONE)
			if _chance(0.6):
				_add("detail_horn", 0.05, Vector3(0.0, 0.80, 0.60), _r(1.0, 1.5), false, Vector3(0.45, 0.0, 0.0), BONE)
			_tail_end(["", "detail_tailclub"])
		"toad":
			# Nearly all head and belly.
			_node(0.30, 0.62, 0.42 * k)
			_node(0.20, 0.18, 0.54 * k)
			_node(0.04, -0.34, 0.40 * k)
			_node(-0.04, -0.66, 0.22)
			_stand(_pick(["leg_hopper", "leg_webbed", "leg_stubby"]), [0.26, 0.70], _r(0.62, 0.85), 0.92)
			_face(mouth, _pick(["eye_stalk", "eye_button", "eye_cyclops"]), 1.05)
			if _chance(0.5):
				_add("detail_spitter", 0.45, Vector3(0.60, 0.80, 0.0), _r(0.8, 1.2), true, Vector3(0.0, 0.0, -0.4))
			else:
				_ridge("detail_biolum", 0.35, 0.75, 2, _r(0.7, 1.0))
		"hopper":
			_node(0.98, 0.56, 0.29 * k)
			_node(0.70, 0.40, 0.19 * k)
			_node(0.34, 0.16, 0.30 * k)
			_node(0.02, -0.20, 0.40 * k)
			_node(-0.10, -0.70, 0.17)
			_node(_r(-0.10, 0.20), -1.20, 0.14)
			_stand("leg_hopper", [0.60], _r(1.05, 1.35), 0.86)
			_face(mouth, _pick(["eye_button", "eye_button", "eye_stalk"]), 1.15)
			_add("arm_grasper", 0.40, Vector3(0.92, 0.0, 0.40).normalized(), _r(0.55, 0.75), true)
			_add(_pick(["detail_antler", "detail_frill", "detail_crest"]), 0.06, Vector3(0.0, 1.0, 0.0), _r(0.7, 1.0))
			_tail_end(["", "detail_feathers"])
		"wader":
			# A bird on stilts.
			_node(1.10, 0.62, 0.23 * k)
			_node(0.84, 0.50, 0.15)
			_node(0.38, 0.34, 0.20)
			_node(0.10, 0.00, 0.37 * k)
			_node(0.14, -0.46, 0.24 * k)
			_node(0.24, -0.80, 0.14)
			_stand(_pick(["leg_webbed", "leg_runner", "leg_insect"]), [0.60], _r(1.20, 1.65), 0.66)
			_face(mouth, _pick(["eye_button", "eye_button", "eye_fierce"]), 1.2)
			_add(_pick(["wing_feathered", "wing_feathered", "wing_insect"]), 0.52, Vector3(0.86, 0.50, 0.0).normalized(), _r(1.0, 1.35), true)
			if _chance(0.6):
				_add("detail_crest", 0.05, Vector3.UP, _r(0.6, 0.95), false, Vector3(-0.4, 0.0, 0.0))
			_tail_end(["detail_feathers", "detail_feathers", ""])
		_:
			# Crawler: segments on six legs.
			_node(0.12, 1.05, 0.28 * k)
			_node(0.14, 0.62, 0.25 * k)
			_node(0.12, 0.20, 0.33 * k)
			_node(0.12, -0.26, 0.30 * k)
			_node(0.14, -0.74, 0.36 * k)
			_node(_r(0.10, 0.45), -1.22, 0.16)
			_stand("leg_insect", [0.22, 0.44, 0.66], _r(0.80, 1.10), 0.94)
			_face(mouth, _pick(["eye_compound", "eye_compound", "eye_tri", "eye_stalk"]))
			if _chance(0.45):
				_add("wing_insect", 0.42, Vector3(0.55, 0.83, 0.0), _r(1.2, 1.6), true)
			elif _chance(0.5):
				_shell("detail_shell", 0.74)
			else:
				_ridge("detail_spike", 0.24, 0.86, 4, _r(0.5, 0.8))
			_tail_end(["", "detail_tailclub", "detail_biolum"])


# --- Cells ----------------------------------------------------------------------------------

## Points a part that grows upwards out to the side; angle 0 is right, PI/2 straight ahead.
static func _outward(angle: float) -> Vector3:
	return Vector3(0.0, -angle, -PI * 0.5)


func _side(id: String, t: float, angle: float, size: float) -> void:
	_add(id, t, Vector3(cos(angle), 0.0, sin(angle)), size, true, _outward(angle))


func _cell_eyes(id: String, size: float) -> void:
	_add(id, 0.10, Vector3(0.55, 0.76, 0.34).normalized(), size, true, Vector3(-0.35, 0.3, 0.0))
	_must = false


func _make_cell(plan: String, diet: String) -> void:
	var mouth: String = _pick(CELL_MOUTHS[diet])
	var k: float = _r(0.92, 1.10)
	var eye: String = _pick(["cell_bulb_eye", "cell_eyespot"])
	_must = true
	_cell_plan(plan, mouth, k, eye)


func _cell_plan(plan: String, mouth: String, k: float, eye: String) -> void:
	match plan:
		"hunter":
			# A torpedo with a wide jaw.
			_node(0.0, 0.72, 0.36 * k)
			_node(0.0, 0.28, 0.44 * k)
			_node(0.0, -0.24, 0.30 * k)
			_node(0.0, -0.78, 0.16)
			_add(mouth, 0.0, Vector3(0.0, 0.0, 1.0), _r(1.25, 1.6))
			_cell_eyes(eye, _r(0.9, 1.15))
			_add(_pick(["cell_flagellum", "cell_jet"]), 1.0, Vector3(0.0, 0.0, -1.0), _r(1.0, 1.3))
			_add("cell_fin", 0.45, Vector3(1.0, 0.0, 0.0), _r(0.7, 1.0), true, Vector3(0.0, 0.35, 0.0))
			if _chance(0.6):
				_side("cell_spike", 0.22, 0.35, _r(0.7, 1.0))
		"eel":
			_node(0.0, 0.98, 0.27 * k)
			_node(0.0, 0.58, 0.25 * k)
			_node(0.0, 0.14, 0.29 * k)
			_node(0.0, -0.34, 0.24 * k)
			_node(0.0, -0.80, 0.18)
			_node(0.0, -1.16, 0.14)
			_add(mouth, 0.0, Vector3(0.0, 0.0, 1.0), _r(0.95, 1.2))
			_cell_eyes(eye, _r(0.7, 0.9))
			var row: String = _pick(["cell_cilia", "cell_cilia", "cell_electric"])
			for t: float in [0.32, 0.54, 0.76]:
				if row == "cell_cilia":
					_add(row, t, Vector3(1.0, 0.0, 0.0), _r(0.8, 1.0), true)
				else:
					_side(row, t, -0.2, 0.6)
			_add("cell_flagellum", 1.0, Vector3(0.0, 0.0, -1.0), _r(0.9, 1.2))
		"ray":
			# Two pairs of broad fins.
			_node(0.0, 0.58, 0.32 * k)
			_node(0.0, 0.16, 0.46 * k)
			_node(0.0, -0.32, 0.36 * k)
			_node(0.0, -0.76, 0.16)
			_add(mouth, 0.0, Vector3(0.0, 0.0, 1.0), _r(0.95, 1.2))
			_cell_eyes(eye, _r(0.8, 1.05))
			_add("cell_fin", 0.36, Vector3(1.0, 0.0, 0.0), _r(1.25, 1.6), true, Vector3(0.0, 0.15, 0.0))
			_add("cell_fin", 0.74, Vector3(1.0, 0.0, 0.0), _r(0.7, 0.95), true, Vector3(0.0, 0.55, 0.0))
			_add("cell_flagellum", 1.0, Vector3(0.0, 0.0, -1.0), _r(1.0, 1.35))
			if _chance(0.4):
				_add("cell_biolum_lure", 0.45, Vector3.UP, 0.9)
		"puffer":
			# A ball in a ring of spikes.
			_node(0.0, 0.40, 0.44 * k)
			_node(0.0, 0.00, 0.60 * k)
			_node(0.0, -0.42, 0.42 * k)
			_add(mouth, 0.0, Vector3(0.0, 0.0, 1.0), _r(0.95, 1.2))
			_cell_eyes(eye, _r(1.0, 1.3))
			_add(_pick(["cell_fin", "cell_jet", "cell_flagellum"]), 1.0, Vector3(0.0, 0.0, -1.0), 0.95)
			var kind: String = _pick(["cell_spike", "cell_spike", "cell_poison"])
			for angle: float in [0.55, 0.0, -0.55]:
				_side(kind, 0.5 - angle * 0.45, angle, _r(0.75, 1.0))
		"beetle":
			_node(0.0, 0.62, 0.32 * k)
			_node(0.0, 0.18, 0.50 * k)
			_node(0.0, -0.38, 0.44 * k)
			_node(0.0, -0.76, 0.24)
			_add(mouth, 0.0, Vector3(0.0, 0.0, 1.0), _r(1.1, 1.45))
			_cell_eyes("cell_eyespot", _r(0.75, 0.95))
			_add(_pick(["cell_jet", "cell_flagellum"]), 1.0, Vector3(0.0, 0.0, -1.0), 1.0)
			_shell("cell_armor_shell", 0.55)
			for t: float in [0.40, 0.72]:
				_add("cell_cilia", t, Vector3(1.0, 0.0, 0.0), _r(0.9, 1.1), true)
		"lurker":
			# Big head, thin body, a light on a rod.
			_node(0.0, 0.52, 0.50 * k)
			_node(0.0, 0.06, 0.42 * k)
			_node(0.0, -0.46, 0.22 * k)
			_node(0.0, -0.90, 0.14)
			_add(mouth, 0.0, Vector3(0.0, 0.0, 1.0), _r(1.5, 1.9))
			_cell_eyes("cell_bulb_eye", _r(0.75, 0.95))
			_add("cell_fin", 0.62, Vector3(1.0, 0.0, 0.0), _r(0.6, 0.85), true, Vector3(0.0, 0.4, 0.0))
			_add("cell_flagellum", 1.0, Vector3(0.0, 0.0, -1.0), 1.0)
			_add("cell_biolum_lure", 0.12, Vector3.UP, _r(1.1, 1.4))
			if _chance(0.5):
				_side("cell_electric", 0.42, 0.0, 0.8)
		_:
			# A drop with a whip.
			_node(0.0, 0.60, 0.42 * k)
			_node(0.0, 0.16, 0.50 * k)
			_node(0.0, -0.36, 0.32 * k)
			_node(0.0, -0.80, 0.15)
			_add(mouth, 0.0, Vector3(0.0, 0.0, 1.0), _r(0.95, 1.25))
			_cell_eyes(eye, _r(1.05, 1.35))
			_add("cell_flagellum", 1.0, Vector3(0.0, 0.0, -1.0), _r(1.1, 1.5))
			if _chance(0.7):
				_add("cell_cilia", 0.42, Vector3(1.0, 0.0, 0.0), _r(0.9, 1.2), true)
			if _chance(0.4):
				_side(_pick(["cell_poison", "cell_spike", "cell_electric"]), 0.62, -0.4, 0.8)


# --- Colours --------------------------------------------------------------------------------

## One hue leads, the coat is a deeper neighbour of it, and the markings answer from across.
func _colors() -> Dictionary:
	var hue: float = _rng.randf()
	# Pure magenta looks like plastic, so most rolls that land there move on to warm tones.
	if hue > 0.79 and hue < 0.93 and _chance(0.75):
		hue = _r(0.0, 0.14)
	var bold: bool = _chance(0.45)
	var side: float = 1.0 if _chance(0.5) else -1.0
	var base: Color = Color.from_hsv(hue, _r(0.52, 0.72) if bold else _r(0.28, 0.50), _r(0.78, 0.96) if bold else _r(0.62, 0.86))
	var coat_hue: float = hue + side * _r(0.04, 0.12)
	if _chance(0.25):
		coat_hue = hue + 0.5 + _r(-0.05, 0.05)
	var coat: Color = Color.from_hsv(fposmod(coat_hue, 1.0), _r(0.60, 0.85), _r(0.26, 0.52))
	var mark_hue: float = fposmod(hue + 0.5 + side * _r(0.0, 0.10), 1.0)
	var detail: Color = Color.from_hsv(mark_hue, _r(0.25, 0.55), _r(0.88, 1.0))
	if _chance(0.3):
		detail = Color.from_hsv(_r(0.09, 0.14), _r(0.20, 0.55), 0.98)
	return {
		"base": "#" + base.to_html(false), "coat": "#" + coat.to_html(false), "detail": "#" + detail.to_html(false),
		"pattern": [1, 2, 3, 0, 4, 4, 5, 6, 6, 7, 8][_rng.randi_range(0, 10)],
	}
