class_name WildLife
extends RefCounted

## Nests and lone animals of the far land. Every cell of the map has one meeting that is always
## the same; it wakes up when the player comes near and sleeps again behind them.

const CELL: float = 190.0
const WAKE: float = 135.0
const SLEEP: float = 200.0
const MOST: int = 6
const KIN_WAKE: float = 75.0
const KIN_SLEEP: float = 105.0
const KIN_PER_NEST: int = 2

const FRIEND: int = 1
const GONE: int = 2

## "x,y" of a cell -> FRIEND or GONE. Goes into the save.
var fates: Dictionary = {}

var _awake: Dictionary = {}
var _tick: float = 0.0


static func meeting(cell: Vector2i) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(cell) + 9091
	for _try: int in range(9):
		var p: Vector2 = (Vector2(cell) + Vector2(rng.randf_range(0.12, 0.88), rng.randf_range(0.12, 0.88))) * CELL
		var h: float = Continent.height(p.x, p.y)
		if p.length() < 165.0 or h < 1.2 or absf(Continent.height(p.x + 4.0, p.y) - h) > 1.6 or absf(Continent.height(p.x, p.y + 4.0) - h) > 1.6:
			continue
		var roll: float = rng.randf()
		var role: String = "normal"
		if roll > 0.93:
			role = "epic"
		elif roll > 0.82:
			role = "alpha"
		elif roll > 0.72:
			role = "rogue"
		var diet: String = ["herbivore", "carnivore", "herbivore", "omnivore"][rng.randi_range(0, 3)]
		return {"at": p, "role": role, "diet": diet, "seed": rng.randi_range(200, 9000)}
	return {}


## spawn: func(at, role, diet, seed) -> Dictionary; drop: func(entry).
func update(delta: float, here: Vector2, spawn: Callable, drop: Callable) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.4
	for cell: Vector2i in _awake.keys():
		var e: Dictionary = _awake[cell]
		if bool(e.get("allied", false)):
			fates["%d,%d" % [cell.x, cell.y]] = FRIEND
		elif bool(e.get("extinct", false)):
			fates["%d,%d" % [cell.x, cell.y]] = GONE
		if (e["home"] as Vector3).distance_to(Vector3(here.x, (e["home"] as Vector3).y, here.y)) > SLEEP:
			_awake.erase(cell)
			drop.call(e)
	if _awake.size() >= MOST:
		return
	var base: Vector2i = Vector2i(floori(here.x / CELL), floori(here.y / CELL))
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var cell: Vector2i = base + Vector2i(dx, dz)
			var fate: int = int(fates.get("%d,%d" % [cell.x, cell.y], 0))
			if _awake.has(cell) or fate == GONE:
				continue
			var m: Dictionary = meeting(cell)
			if m.is_empty() or (m["at"] as Vector2).distance_to(here) > WAKE:
				continue
			var e: Dictionary = spawn.call(m["at"], m["role"], m["diet"], m["seed"])
			e["wild"] = true
			if fate == FRIEND:
				e["allied"] = true
			_awake[cell] = e
			# One per tick keeps the frame time even.
			return


## All meetings of the land that still wait, for the world map.
func forget_awake() -> void:
	_awake.clear()
