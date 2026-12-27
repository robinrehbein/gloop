class_name RaidBattle
extends RefCounted
## The fight for a stored village, ten steps per second, without any drawing.
## It only calculates with whole numbers and without chance: the same village and the same
## orders end the same way on every device. A replay is therefore just the list of orders.

## The field has GRID x GRID cells of one metre, positions are centimetres from its corner.
const GRID: int = 36
const CELL: int = 100
const TICKS_PER_SEC: int = 10
const TIME_LIMIT: int = 120 * TICKS_PER_SEC
const VERSION: int = 1

## size in cells, life, share of the village, and for defences: reach, damage, pause in steps.
const BUILDINGS: Dictionary = {
	"fire": {"size": 3, "hp": 900, "share": 5},
	"hut": {"size": 3, "hp": 520, "share": 3},
	"store": {"size": 2, "hp": 360, "share": 3},
	"tower": {"size": 2, "hp": 460, "share": 4, "reach": 720, "damage": 26, "pause": 8},
	"sling": {"size": 2, "hp": 420, "share": 4, "reach": 900, "near": 260, "damage": 40, "pause": 24, "splash": 150},
	"drum": {"size": 2, "hp": 440, "share": 4, "reach": 330, "damage": 16, "pause": 12, "splash": 330},
	"fence": {"size": 1, "hp": 240, "share": 0},
}

## speed in centimetres per step.
const TROOPS: Dictionary = {
	"warrior": {"hp": 300, "damage": 26, "pause": 8, "reach": 80, "speed": 17},
	"thrower": {"hp": 115, "damage": 32, "pause": 11, "reach": 430, "speed": 19},
	"runner": {"hp": 160, "damage": 20, "pause": 7, "reach": 80, "speed": 32},
	"shaman": {"hp": 150, "damage": 16, "pause": 10, "reach": 480, "speed": 18, "heals": 380},
}

## Everyone attacks with the same party, nobody can buy a bigger one.
const PARTY: Dictionary = {"warrior": 7, "thrower": 5, "runner": 4, "shaman": 2}

var buildings: Array[Dictionary] = []
var troops: Array[Dictionary] = []
## Missiles in the air: from, to, left, total, target.
var shots: Array[Dictionary] = []
var left: Dictionary = {}
var orders: Array = []
var tick: int = 0
var finished: bool = false
## What happened in the last step, for sound and effects: [kind, ...].
var events: Array = []

var _cells: PackedInt32Array = PackedInt32Array()
var _open: PackedByteArray = PackedByteArray()
var _fields: Dictionary = {}
var _share_total: int = 0


func _init(village: Dictionary) -> void:
	left = PARTY.duplicate()
	_cells.resize(GRID * GRID)
	_cells.fill(-1)
	var level: int = clampi(int(village.get("level", 1)), 1, 20)
	for item: Variant in village.get("items", []) as Array:
		if not (item is Array) or (item as Array).size() < 3 or not BUILDINGS.has(str(item[0])):
			continue
		var kind: String = str(item[0])
		var rule: Dictionary = BUILDINGS[kind]
		var at: Vector2i = Vector2i(int(item[1]), int(item[2]))
		if not is_free(at, int(rule["size"])):
			continue
		var hp: int = int(rule["hp"]) * (92 + level * 8) / 100
		var index: int = buildings.size()
		buildings.append({"kind": kind, "cell": at, "size": int(rule["size"]), "hp": hp, "max_hp": hp, "wait": 0,
			"aim": -1, "damage": int(rule.get("damage", 0)) * (94 + level * 6) / 100})
		_share_total += int(rule["share"])
		for z: int in range(at.y, at.y + int(rule["size"])):
			for x: int in range(at.x, at.x + int(rule["size"])):
				_cells[z * GRID + x] = index
	_find_open_ground()


## Plays a stored raid to its end in one go.
static func replay(record: Dictionary) -> RaidBattle:
	var battle: RaidBattle = RaidBattle.new(record.get("village", {}) as Dictionary)
	var todo: Array = record.get("orders", []) as Array
	var next: int = 0
	while not battle.finished:
		next = battle.follow(todo, next)
		battle.step()
	return battle


## Gives all orders that are due in this step and returns the index of the next one.
func follow(todo: Array, next: int) -> int:
	while next < todo.size() and int(todo[next][0]) <= tick:
		if str(todo[next][1]) == "stop":
			give_up()
		else:
			deploy(str(todo[next][1]), Vector2i(int(todo[next][2]), int(todo[next][3])))
		next += 1
	return next


func is_free(at: Vector2i, size: int) -> bool:
	if at.x < 0 or at.y < 0 or at.x + size > GRID or at.y + size > GRID:
		return false
	for z: int in range(at.y, at.y + size):
		for x: int in range(at.x, at.x + size):
			if _cells[z * GRID + x] >= 0:
				return false
	return true


## Troops land around the village: two cells away from everything that is or was built, and not inside the walls.
func can_deploy(pos: Vector2i) -> bool:
	if pos.x < 0 or pos.y < 0 or pos.x >= GRID * CELL or pos.y >= GRID * CELL:
		return false
	return _open[(pos.y / CELL) * GRID + pos.x / CELL] == 1


## Marks the landing ground, starting from the edge of the field.
func _find_open_ground() -> void:
	_open.resize(GRID * GRID)
	_open.fill(0)
	var todo: Array[Vector2i] = []
	for i: int in range(GRID):
		todo.append_array([Vector2i(i, 0), Vector2i(i, GRID - 1), Vector2i(0, i), Vector2i(GRID - 1, i)])
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if c.x < 0 or c.y < 0 or c.x >= GRID or c.y >= GRID or _open[c.y * GRID + c.x] == 1:
			continue
		var near: bool = false
		for b: Dictionary in buildings:
			near = near or _gap(c * CELL + Vector2i.ONE * (CELL / 2), b) < 200
		if near:
			continue
		_open[c.y * GRID + c.x] = 1
		todo.append_array([c + Vector2i(1, 0), c + Vector2i(-1, 0), c + Vector2i(0, 1), c + Vector2i(0, -1)])


func deploy(kind: String, pos: Vector2i) -> bool:
	if finished or int(left.get(kind, 0)) <= 0 or not can_deploy(pos):
		return false
	left[kind] = int(left[kind]) - 1
	orders.append([tick, kind, pos.x, pos.y])
	var hp: int = int(TROOPS[kind]["hp"])
	troops.append({"kind": kind, "pos": pos, "was": pos, "hp": hp, "max_hp": hp, "wait": 0, "aim": -1, "block": -1, "busy": false})
	events.append(["land", troops.size() - 1])
	return true


func give_up() -> void:
	if not finished:
		orders.append([tick, "stop"])
		finished = true


func started() -> bool:
	return not orders.is_empty()


func seconds_left() -> int:
	return ceili(float(TIME_LIMIT - tick) / float(TICKS_PER_SEC))


## Destroyed share of the village in percent.
func percent() -> int:
	var gone: int = 0
	for b: Dictionary in buildings:
		if int(b["hp"]) <= 0:
			gone += int(BUILDINGS[b["kind"]]["share"])
	return gone * 100 / maxi(1, _share_total)


## One star each for half the village, the fire and the whole village.
func stars() -> int:
	var share: int = percent()
	var won: int = int(share >= 50) + int(share >= 100)
	for b: Dictionary in buildings:
		if b["kind"] == "fire" and int(b["hp"]) <= 0:
			won += 1
	return won


func step() -> void:
	events.clear()
	if finished:
		return
	tick += 1
	for i: int in troops.size():
		if int(troops[i]["hp"]) > 0:
			_move_troop(i)
	_spread_troops()
	for i: int in buildings.size():
		if int(buildings[i]["hp"]) > 0 and int(buildings[i]["damage"]) > 0:
			_defend(i)
	_fly_shots()
	var fighting: bool = false
	for t: Dictionary in troops:
		fighting = fighting or (int(t["hp"]) > 0 and t["kind"] != "shaman")
	for kind: String in left:
		fighting = fighting or (kind != "shaman" and int(left[kind]) > 0)
	if not fighting or percent() >= 100 or tick >= TIME_LIMIT:
		finished = true


func _move_troop(index: int) -> void:
	var t: Dictionary = troops[index]
	var rule: Dictionary = TROOPS[t["kind"]]
	t["was"] = t["pos"]
	t["wait"] = maxi(0, int(t["wait"]) - 1)
	t["busy"] = false
	if t["kind"] == "shaman" and int(t["wait"]) == 0 and _heal(index):
		return
	if int(t["aim"]) < 0 or int(buildings[int(t["aim"])]["hp"]) <= 0:
		t["aim"] = _pick_target(t)
		t["block"] = -1
	if int(t["aim"]) < 0:
		return
	if int(t["block"]) >= 0 and int(buildings[int(t["block"])]["hp"]) <= 0:
		t["block"] = -1
	var prey: int = int(t["block"]) if int(t["block"]) >= 0 else int(t["aim"])
	if _gap(t["pos"], buildings[prey]) <= int(rule["reach"]):
		t["busy"] = true
		if t["kind"] == "shaman":
			return
		if int(t["wait"]) == 0:
			t["wait"] = int(rule["pause"])
			var damage: int = int(rule["damage"])
			if t["kind"] == "runner" and buildings[prey]["kind"] == "store":
				damage *= 2
			if t["kind"] == "thrower":
				_shoot("torch", t["pos"], _middle(buildings[prey]), prey, damage, 0)
			else:
				events.append(["strike", index, prey])
				_hurt_building(prey, damage)
		return
	_walk(t, int(rule["speed"]))


func _walk(t: Dictionary, speed: int) -> void:
	var field: PackedInt32Array = _field(int(t["aim"]))
	var here: Vector2i = _cell(t["pos"])
	var best: Vector2i = here
	var least: int = field[here.y * GRID + here.x]
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var c: Vector2i = here + Vector2i(dx, dz)
			if c.x < 0 or c.y < 0 or c.x >= GRID or c.y >= GRID:
				continue
			# No squeezing diagonally past a corner.
			if dx != 0 and dz != 0 and (_standing(here + Vector2i(dx, 0)) >= 0 or _standing(here + Vector2i(0, dz)) >= 0):
				continue
			if field[c.y * GRID + c.x] < least:
				least = field[c.y * GRID + c.x]
				best = c
	var wall: int = _standing(best)
	if wall >= 0 and wall != int(t["aim"]) and not (t["kind"] == "runner" and buildings[wall]["kind"] == "fence"):
		if t["kind"] == "shaman":
			return
		t["block"] = wall
		return
	var goal: Vector2i = best * CELL + Vector2i(CELL / 2, CELL / 2)
	var way: Vector2i = goal - (t["pos"] as Vector2i)
	var length: int = _length(way)
	if length <= speed:
		t["pos"] = goal
	else:
		t["pos"] = (t["pos"] as Vector2i) + Vector2i(way.x * speed / length, way.y * speed / length)


## Keeps the party from walking inside each other.
func _spread_troops() -> void:
	for i: int in troops.size():
		if int(troops[i]["hp"]) <= 0:
			continue
		for j: int in range(i + 1, troops.size()):
			if int(troops[j]["hp"]) <= 0:
				continue
			var way: Vector2i = (troops[j]["pos"] as Vector2i) - (troops[i]["pos"] as Vector2i)
			if absi(way.x) >= 105 or absi(way.y) >= 105:
				continue
			var length: int = _length(way)
			if length >= 105:
				continue
			if length == 0:
				way = Vector2i(1 + j % 3, 1 + i % 3)
				length = _length(way)
			var push: Vector2i = Vector2i(way.x * 6 / maxi(1, length), way.y * 6 / maxi(1, length))
			_nudge(troops[i], -push)
			_nudge(troops[j], push)


func _nudge(t: Dictionary, push: Vector2i) -> void:
	var to: Vector2i = (t["pos"] as Vector2i) + push
	if to.x < 0 or to.y < 0 or to.x >= GRID * CELL or to.y >= GRID * CELL or _standing(_cell(to)) >= 0:
		return
	t["pos"] = to


func _heal(index: int) -> bool:
	var me: Dictionary = troops[index]
	var rule: Dictionary = TROOPS["shaman"]
	var helped: bool = false
	for t: Dictionary in troops:
		if int(t["hp"]) > 0 and int(t["hp"]) < int(t["max_hp"]) and _length((t["pos"] as Vector2i) - (me["pos"] as Vector2i)) <= int(rule["heals"]):
			t["hp"] = mini(int(t["max_hp"]), int(t["hp"]) + int(rule["damage"]))
			helped = true
	if helped:
		me["wait"] = int(rule["pause"])
		events.append(["heal", index])
	return helped


func _pick_target(t: Dictionary) -> int:
	var best: int = -1
	var nearest: int = 1 << 30
	for i: int in buildings.size():
		var b: Dictionary = buildings[i]
		if int(b["hp"]) <= 0 or b["kind"] == "fence":
			continue
		var far: int = _gap(t["pos"], b)
		if t["kind"] == "runner" and b["kind"] != "store":
			far += 100000
		if far < nearest:
			nearest = far
			best = i
	return best


func _defend(index: int) -> void:
	var b: Dictionary = buildings[index]
	var rule: Dictionary = BUILDINGS[b["kind"]]
	b["wait"] = maxi(0, int(b["wait"]) - 1)
	if int(b["wait"]) > 0:
		return
	var from: Vector2i = _middle(b)
	var nearest: int = int(rule["reach"]) + 1
	var aim: int = -1
	for i: int in troops.size():
		if int(troops[i]["hp"]) <= 0:
			continue
		var far: int = _length((troops[i]["pos"] as Vector2i) - from)
		if far < nearest and far >= int(rule.get("near", 0)):
			nearest = far
			aim = i
	b["aim"] = aim
	if aim < 0:
		return
	b["wait"] = int(rule["pause"])
	if b["kind"] == "drum":
		events.append(["boom", index])
		_hurt_around(from, int(rule["splash"]), int(b["damage"]))
	else:
		_shoot("spear" if b["kind"] == "tower" else "stone", from, troops[aim]["pos"], aim, int(b["damage"]), int(rule.get("splash", 0)))


func _shoot(kind: String, from: Vector2i, to: Vector2i, target: int, damage: int, splash: int) -> void:
	var speed: int = 45 if kind == "stone" else 80
	var time: int = maxi(2, _length(to - from) / speed)
	shots.append({"kind": kind, "from": from, "to": to, "left": time, "total": time, "target": target, "damage": damage, "splash": splash})
	events.append(["shot", kind])


func _fly_shots() -> void:
	var flying: Array[Dictionary] = []
	for s: Dictionary in shots:
		s["left"] = int(s["left"]) - 1
		if s["kind"] == "spear" and int(troops[int(s["target"])]["hp"]) > 0:
			s["to"] = troops[int(s["target"])]["pos"]
		if int(s["left"]) > 0:
			flying.append(s)
			continue
		events.append(["land_shot", s["kind"], s["to"]])
		if s["kind"] == "torch":
			_hurt_building(int(s["target"]), int(s["damage"]))
		elif s["kind"] == "stone":
			_hurt_around(s["to"], int(s["splash"]), int(s["damage"]))
		else:
			_hurt_troop(int(s["target"]), int(s["damage"]))
	shots = flying


func _hurt_around(at: Vector2i, reach: int, damage: int) -> void:
	for i: int in troops.size():
		if _length((troops[i]["pos"] as Vector2i) - at) <= reach:
			_hurt_troop(i, damage)


func _hurt_troop(index: int, damage: int) -> void:
	var t: Dictionary = troops[index]
	if int(t["hp"]) <= 0:
		return
	t["hp"] = maxi(0, int(t["hp"]) - damage)
	if int(t["hp"]) == 0:
		events.append(["down", index])


func _hurt_building(index: int, damage: int) -> void:
	var b: Dictionary = buildings[index]
	if int(b["hp"]) <= 0:
		return
	b["hp"] = maxi(0, int(b["hp"]) - damage)
	if int(b["hp"]) == 0:
		events.append(["ruin", index])
		_fields.clear()


## Cost of the way from every cell to a building. Fences and other houses can be broken, that just takes long.
func _field(target: int) -> PackedInt32Array:
	if _fields.has(target):
		return _fields[target]
	var cost: PackedInt32Array = PackedInt32Array()
	cost.resize(GRID * GRID)
	cost.fill(1 << 30)
	var b: Dictionary = buildings[target]
	var at: Vector2i = b["cell"]
	var first: PackedInt32Array = PackedInt32Array()
	for z: int in range(at.y, at.y + int(b["size"])):
		for x: int in range(at.x, at.x + int(b["size"])):
			cost[z * GRID + x] = 0
			first.append(z * GRID + x)
	var rings: Dictionary = {0: first}
	var now: int = 0
	var last: int = 0
	while now <= last:
		if rings.has(now):
			for id: int in rings[now] as PackedInt32Array:
				if cost[id] != now:
					continue
				var cx: int = id % GRID
				var cz: int = id / GRID
				# The way leads from the neighbour into this cell, so this cell sets the price.
				var price: int = 0
				var there: int = _cells[id]
				if there >= 0 and there != target and int(buildings[there]["hp"]) > 0:
					price = 90 if buildings[there]["kind"] == "fence" else 220
				for dz: int in range(-1, 2):
					for dx: int in range(-1, 2):
						var nx: int = cx + dx
						var nz: int = cz + dz
						if (dx == 0 and dz == 0) or nx < 0 or nz < 0 or nx >= GRID or nz >= GRID:
							continue
						if dx != 0 and dz != 0 and (_standing(Vector2i(nx, cz)) >= 0 or _standing(Vector2i(cx, nz)) >= 0):
							continue
						var total: int = now + price + (14 if dx != 0 and dz != 0 else 10)
						if total < cost[nz * GRID + nx]:
							cost[nz * GRID + nx] = total
							var ring: PackedInt32Array = rings.get(total, PackedInt32Array())
							ring.append(nz * GRID + nx)
							rings[total] = ring
							last = maxi(last, total)
			rings.erase(now)
		now += 1
	_fields[target] = cost
	return cost


func _standing(c: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= GRID or c.y >= GRID:
		return -1
	var index: int = _cells[c.y * GRID + c.x]
	return index if index >= 0 and int(buildings[index]["hp"]) > 0 else -1


func _cell(pos: Vector2i) -> Vector2i:
	return Vector2i(clampi(pos.x / CELL, 0, GRID - 1), clampi(pos.y / CELL, 0, GRID - 1))


func _middle(b: Dictionary) -> Vector2i:
	return (b["cell"] as Vector2i) * CELL + Vector2i.ONE * (int(b["size"]) * CELL / 2)


## Distance to the edge of a building.
func _gap(pos: Vector2i, b: Dictionary) -> int:
	var low: Vector2i = (b["cell"] as Vector2i) * CELL
	var high: Vector2i = low + Vector2i.ONE * int(b["size"]) * CELL
	return _length(Vector2i(maxi(maxi(low.x - pos.x, pos.x - high.x), 0), maxi(maxi(low.y - pos.y, pos.y - high.y), 0)))


static func _length(v: Vector2i) -> int:
	return int(sqrt(float(v.x * v.x + v.y * v.y)))
