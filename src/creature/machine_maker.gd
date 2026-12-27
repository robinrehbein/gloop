class_name MachineMaker
extends RefCounted

## Rolls vehicles, buildings and ships. Each belongs to one type of construction that decides
## body and parts; the dice only vary measures, extras and paint within it.

const TYPES: Dictionary = {
	"vehicle": ["racer", "tank", "truck", "hover", "show", "sailer"],
	"building": ["hall", "clock", "factory", "garden", "observatory", "wind", "temple", "palace"],
	"spaceship": ["fighter", "saucer", "cruiser", "scout", "manta", "freighter"],
}
const TITLES: Dictionary = {
	"racer": "-Flitzer", "tank": "-Panzer", "truck": "-Laster", "hover": "-Gleiter", "show": "-Bühne", "sailer": "-Segler",
	"hall": "-Halle", "clock": "-Turm", "factory": "-Werk", "garden": "-Garten", "observatory": "-Warte", "wind": "-Mühle", "temple": "-Tempel", "palace": "-Palast",
	"fighter": "-Jäger", "saucer": "-Scheibe", "cruiser": "-Kreuzer", "scout": "-Späher", "manta": "-Rochen", "freighter": "-Frachter",
}
## Main colour, second colour, trim. Lacquer and plaster, no animal coats.
const PAINTS: Array[Array] = [
	["#f4f1e6", "#d9483b", "#ffc93c"], ["#2ec4b6", "#1f4e79", "#ffe8b0"], ["#ff8a3d", "#5a2a55", "#ffe3b8"],
	["#5b8def", "#22325c", "#ffd166"], ["#e2574c", "#3d3a4b", "#f7e9d0"], ["#7bc86c", "#2f5d50", "#ffe59a"],
	["#f2c14e", "#7a4a2b", "#fff4d6"], ["#a98be8", "#43307a", "#ffd9ec"], ["#8fd3e8", "#e07a5f", "#fff3d9"],
	["#d8a48f", "#5b7c7d", "#fdf0d5"], ["#4a5568", "#f6ad55", "#e2f3f5"], ["#f28fb1", "#7d3c6b", "#fff0c9"],
]

var _dice: RandomNumberGenerator = RandomNumberGenerator.new()
var _spine: Array[Dictionary] = []
var _parts: Array[Dictionary] = []


static func roll(seed_val: int, mode: String, type: String = "") -> Dictionary:
	var maker: MachineMaker = MachineMaker.new()
	maker._dice.seed = seed_val
	var types: Array = TYPES[mode]
	# Neighbouring seeds are often close; hashing keeps the types well mixed.
	var chosen: String = type if types.has(type) else str(types[absi(hash(seed_val * 7919 + 13)) % types.size()])
	maker.call("_" + chosen)
	var paint: Array = maker._pick(PAINTS)
	return {
		"mode": mode, "title": TITLES[chosen], "spine_nodes": maker._spine, "parts": maker._parts,
		"colors": {"base": paint[0], "coat": paint[1], "detail": paint[2], "pattern": maker._pick([0, 0, 0, 6, 7, 3])},
	}


func _r(low: float, high: float) -> float:
	return _dice.randf_range(low, high)


func _chance(p: float) -> bool:
	return _dice.randf() < p


func _pick(from: Array) -> Variant:
	return from[_dice.randi_range(0, from.size() - 1)]


func _node(at: Vector3, radius: float) -> void:
	_spine.append({"pos": [at.x, at.y, at.z], "radius": radius})


func _add(id: String, at: Vector3, size: float = 1.0, pair: bool = false, turn: Vector3 = Vector3.ZERO) -> void:
	_parts.append({"id": id, "pos": [at.x, at.y, at.z], "rot": [turn.x, turn.y, turn.z], "scale": size, "mirrored": pair})


# --- Vehicles. The hull is a part; the body inside only fills it. -----------------------------

func _frame(y: float, long: float) -> void:
	_node(Vector3(0.0, y, long), 0.14)
	_node(Vector3(0.0, y, -long), 0.14)


func _racer() -> void:
	_frame(0.34, 0.30)
	_add("veh_hull_speeder", Vector3(0.0, 0.36, 0.0), _r(1.25, 1.45))
	_add("veh_wheels", Vector3(_r(0.54, 0.60), 0.26, 0.52), 0.95, true)
	_add("veh_wheels", Vector3(_r(0.58, 0.66), 0.32, -0.52), _r(1.15, 1.35), true)
	if _chance(0.6):
		_add("veh_booster", Vector3(0.20, 0.44, -0.88), 1.0, true)
	else:
		_add("veh_booster", Vector3(0.0, 0.46, -0.94), 1.45)


func _tank() -> void:
	_frame(0.40, 0.35)
	_add("veh_hull_buggy", Vector3(0.0, 0.46, 0.0), 1.15)
	_add("veh_treads", Vector3(0.62, 0.25, 0.08), _r(1.4, 1.55), true)
	_add("veh_cannon_heavy" if _chance(0.6) else "veh_turret", Vector3(0.0, 0.66, -0.34), _r(1.1, 1.3))
	if _chance(0.5):
		_add("veh_turret", Vector3(0.36, 0.60, 0.42), 0.45, true)


func _truck() -> void:
	_frame(0.38, 0.75)
	_add("veh_hull_buggy", Vector3(0.0, 0.48, 0.62), 0.95)
	_add("veh_cargo", Vector3(0.0, 0.52, -0.58), _r(1.05, 1.2))
	if _chance(0.4):
		_add("veh_cargo", Vector3(0.0, 0.98, -0.62), 0.8)
	for z: float in [0.86, -0.28, -0.92]:
		_add("veh_wheels", Vector3(0.52, 0.28, z), 1.08, true)
	if _chance(0.5):
		_add("veh_speaker", Vector3(0.0, 0.86, 0.30), 0.55)


func _hover() -> void:
	_frame(0.58, 0.32)
	var fast: bool = _chance(0.5)
	_add("veh_hull_speeder" if fast else "veh_hull_buggy", Vector3(0.0, 0.62, 0.0), 1.3 if fast else 1.05)
	_add("veh_hover", Vector3(0.72, 0.46, 0.50), _r(0.95, 1.2), true)
	_add("veh_hover", Vector3(0.72, 0.46, -0.50), _r(1.0, 1.35), true)
	if _chance(0.5):
		_add("veh_turret", Vector3(0.0, 0.86, -0.30), 0.75)
	else:
		_add("veh_booster", Vector3(0.0, 0.66, -0.88), 1.2)


func _show() -> void:
	_frame(0.38, 0.45)
	_add("veh_hull_buggy", Vector3(0.0, 0.46, 0.18), 1.08)
	for z: float in [0.62, -0.36]:
		_add("veh_wheels", Vector3(0.58, 0.27, z), 1.05, true)
	if _chance(0.5):
		_add("veh_holo_projector", Vector3(0.0, 0.66, -0.36), 1.15)
		_add("veh_speaker", Vector3(0.36, 0.68, -0.30), 0.75, true, Vector3(0.0, 0.45, 0.0))
	else:
		_add("veh_speaker", Vector3(0.0, 0.70, -0.32), _r(1.4, 1.6))
		_add("veh_speaker", Vector3(0.40, 0.62, -0.10), 0.7, true, Vector3(0.0, 0.8, 0.0))


func _sailer() -> void:
	_frame(0.44, 0.35)
	_add("veh_hull_ship", Vector3(0.0, 0.50, 0.0), _r(1.15, 1.3))
	_add("veh_sail", Vector3(0.0, 0.66, 0.30), _r(1.25, 1.5))
	if _chance(0.55):
		_add("veh_sail", Vector3(0.0, 0.66, 0.92), 0.85)
	if _chance(0.6):
		_add("veh_wheels", Vector3(0.58, 0.28, 0.42), 1.1, true)
		_add("veh_wheels", Vector3(0.58, 0.28, -0.46), 1.1, true)
	else:
		_add("veh_hover", Vector3(0.66, 0.36, 0.0), 1.2, true)


# --- Buildings. The body carries the walls, parts stand on it or against it. -------------------

func _tower(rings: Array[Vector2]) -> void:
	for ring: Vector2 in rings:
		_node(Vector3(0.0, ring.x, 0.0), ring.y)


func _door(reach: float, size: float) -> void:
	_add("bld_arch", Vector3(0.0, 0.10, reach + 0.10), size)


func _hall() -> void:
	_tower([Vector2(0.36, 0.98), Vector2(0.92, 0.80), Vector2(1.20, 0.56)])
	_add("bld_dome", Vector3(0.0, 1.52, 0.0), _r(1.05, 1.25))
	_add("bld_spire", Vector3(_r(0.84, 0.94), 0.52, 0.05), _r(1.0, 1.25), true)
	_door(0.90, 1.2)
	if _chance(0.6):
		_add("bld_balcony", Vector3(0.0, 1.06, 0.62), 1.0)


func _clock() -> void:
	_tower([Vector2(0.34, 0.76), Vector2(0.95, 0.52), Vector2(1.75, 0.40), Vector2(2.05, 0.36)])
	_add("bld_clock_tower", Vector3(0.0, 2.10, 0.0), _r(1.45, 1.7))
	_add("bld_balcony", Vector3(0.0, 1.38, 0.34), 1.0)
	_door(0.70, 1.05)
	if _chance(0.5):
		_add("bld_spire", Vector3(0.62, 0.46, 0.0), 0.9, true)


func _factory() -> void:
	_tower([Vector2(0.36, 1.08), Vector2(0.80, 1.00), Vector2(1.00, 0.70)])
	var stacks: int = _dice.randi_range(1, 2)
	_add("bld_factory_pipe", Vector3(0.0, 1.10, -0.42), _r(1.7, 2.1))
	for i: int in range(stacks):
		_add("bld_factory_pipe", Vector3(0.46 + 0.32 * float(i), 1.10 - 0.26 * float(i), -0.20 - 0.10 * float(i)), 1.4 - 0.3 * float(i), true)
	_add("bld_solar_wing", Vector3(0.92, 0.74, 0.25), 1.15, true)
	_door(1.00, 1.25)


func _garden() -> void:
	_tower([Vector2(0.32, 1.02), Vector2(0.66, 0.92), Vector2(0.86, 0.66)])
	_add("bld_greenhouse", Vector3(0.0, 1.32, 0.0), _r(1.6, 1.85))
	_add("bld_greenhouse", Vector3(1.02, 0.42, 0.0), _r(0.85, 1.05), true)
	_door(0.96, 1.1)
	if _chance(0.5):
		_add("bld_wind_turbine", Vector3(0.62, 0.86, -0.56), 1.0, true)


func _observatory() -> void:
	_tower([Vector2(0.36, 0.72), Vector2(0.85, 0.52), Vector2(1.40, 0.46), Vector2(1.70, 0.62)])
	_add("bld_dome", Vector3(0.0, 2.20, 0.0), _r(1.25, 1.45))
	_add("bld_solar_wing", Vector3(0.48, 1.26, 0.0), 1.3, true)
	_add("bld_balcony", Vector3(0.0, 1.30, 0.40), 0.9)
	_door(0.66, 1.05)


func _wind() -> void:
	_tower([Vector2(0.34, 0.80), Vector2(0.95, 0.58), Vector2(1.45, 0.44)])
	_add("bld_spire", Vector3(0.0, 1.82, -0.05), 1.45)
	_add("bld_wind_turbine", Vector3(0.0, 1.30, 0.44), _r(1.3, 1.55))
	if _chance(0.6):
		_add("bld_wind_turbine", Vector3(0.88, 0.34, -0.20), 1.2, true)
	else:
		_add("bld_greenhouse", Vector3(0.86, 0.32, 0.0), 0.8, true)
	_door(0.74, 1.0)


func _temple() -> void:
	_tower([Vector2(0.30, 1.00), Vector2(0.62, 0.84), Vector2(0.82, 0.60)])
	_add("bld_monolith", Vector3(0.0, 1.10, 0.0), _r(1.7, 2.1))
	_add("bld_monolith", Vector3(0.96, 0.24, 0.30), _r(0.9, 1.1), true)
	_add("bld_monolith", Vector3(0.68, 0.30, -0.72), 0.8, true)
	_door(0.94, 1.35)


func _palace() -> void:
	_tower([Vector2(0.38, 0.92), Vector2(1.00, 0.72), Vector2(1.45, 0.48)])
	_add("bld_dome", Vector3(0.0, 1.82, 0.0), 1.0)
	_add("bld_spire", Vector3(0.0, 2.52, 0.0), 0.95)
	_add("bld_dome", Vector3(0.78, 0.98, 0.0), 0.62, true)
	for z: float in [0.62, -0.62]:
		_add("bld_spire", Vector3(0.66, 0.44, z), _r(1.0, 1.15), true)
	_door(0.86, 1.1)


# --- Ships ----------------------------------------------------------------------------------

func _hull(stations: Array[Vector2], y: float = 0.8) -> void:
	for s: Vector2 in stations:
		_node(Vector3(0.0, y, s.x), s.y)


func _fighter() -> void:
	_hull([Vector2(0.62, 0.20), Vector2(0.10, 0.30), Vector2(-0.62, 0.34), Vector2(-0.86, 0.26)])
	_add("ship_hull_needle", Vector3(0.0, 0.80, 0.86), 0.95)
	_add("ship_cockpit", Vector3(0.0, 1.02, 0.12), 0.72)
	_add("ship_wings", Vector3(0.28, 0.80, -0.28), _r(1.2, 1.45), true, Vector3(0.0, 0.0, _pick([0.0, 0.28, -0.22])))
	_add("ship_thruster", Vector3(0.22, 0.80, -1.02), 1.05, true)
	_add("ship_laser_turret", Vector3(0.74, 0.74, -0.18), 0.75, true)


func _saucer() -> void:
	_hull([Vector2(0.24, 0.30), Vector2(-0.24, 0.30)], 0.86)
	_add("ship_hull_saucer", Vector3(0.0, 0.90, 0.0), _r(1.35, 1.6))
	_add("ship_beam", Vector3(0.0, 0.58, 0.0), 1.15)
	if _chance(0.5):
		_add("ship_thruster_ion", Vector3(0.52, 0.80, -1.02), 0.9, true)
	else:
		_add("ship_radar_dish", Vector3(0.0, 1.24, -0.10), 0.8)
	if _chance(0.5):
		_add("ship_laser_turret", Vector3(0.80, 1.02, 0.55), 0.6, true)


func _cruiser() -> void:
	_hull([Vector2(1.35, 0.14), Vector2(0.80, 0.28), Vector2(0.0, 0.36), Vector2(-0.80, 0.34), Vector2(-1.15, 0.24)])
	_add("ship_wings_ring", Vector3(0.0, 0.80, -0.62), _r(1.15, 1.4))
	if _chance(0.6):
		_add("ship_wings_ring", Vector3(0.0, 0.80, 0.18), 1.0)
	_add("ship_cockpit", Vector3(0.0, 1.05, 0.66), 0.7)
	_add("ship_thruster_ion", Vector3(0.0, 0.80, -1.36), 1.35)
	_add("ship_radar_dish", Vector3(0.0, 1.20, -0.22), 0.6)


func _scout() -> void:
	_hull([Vector2(0.40, 0.42), Vector2(0.0, 0.52), Vector2(-0.52, 0.30)])
	_add("ship_cockpit", Vector3(0.0, 1.06, 0.34), 1.15, false, Vector3(0.45, 0.0, 0.0))
	_add("ship_thruster", Vector3(0.0, 0.80, -0.86), 1.4)
	_add("ship_wings", Vector3(0.40, 0.72, -0.20), 0.72, true, Vector3(0.0, 0.0, 0.35))
	_add("ship_radar_dish", Vector3(0.0, 1.36, -0.20), 0.62)
	_add("ship_beam", Vector3(0.0, 0.30, 0.0), 0.9)


func _manta() -> void:
	_hull([Vector2(0.72, 0.16), Vector2(0.20, 0.32), Vector2(-0.40, 0.28), Vector2(-1.05, 0.14)])
	_add("ship_wings", Vector3(0.22, 0.82, 0.05), _r(1.8, 2.1), true, Vector3(0.0, 0.0, _r(0.08, 0.22)))
	_add("ship_cockpit", Vector3(0.0, 0.98, 0.28), 0.85)
	_add("ship_thruster_ion", Vector3(0.40, 0.84, -0.86), 0.95, true)
	_add("ship_beam", Vector3(0.0, 0.52, 0.0), 0.8)


func _freighter() -> void:
	_hull([Vector2(0.92, 0.34), Vector2(0.50, 0.54), Vector2(-0.55, 0.56), Vector2(-0.95, 0.44)])
	_add("ship_cockpit", Vector3(0.0, 1.16, 0.74), 0.85, false, Vector3(0.35, 0.0, 0.0))
	_add("ship_thruster", Vector3(0.56, 1.08, -0.72), 1.25, true)
	_add("ship_thruster", Vector3(0.56, 0.52, -0.72), 1.25, true)
	_add("ship_shield_gen", Vector3(0.0, 1.50, -0.28), 1.0)
	if _chance(0.5):
		_add("ship_laser_turret", Vector3(0.52, 0.86, 0.52), 0.8, true)
