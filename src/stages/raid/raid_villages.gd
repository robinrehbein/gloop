class_name RaidVillages
extends RefCounted
## Villages to attack without a server, and the book of past raids on this device.

const MAX_LEVEL: int = 10
const KEEP: int = 8
const NAMES: Array[String] = ["Moorlicht", "Tropfenfels", "Glutmulde", "Schilfruh", "Nebelzahn", "Bernsteinbucht", "Wurzelheim", "Sturmhügel", "Perlengrund", "Rauchwiese", "Kieselhall", "Funkenfurt"]
const CHIEFS: Array[String] = ["Orra", "Tummel", "Quarz", "Blubba", "Ziri", "Knurps", "Mooma", "Fennek", "Wabbel", "Lumi"]
const COLORS: Array[Color] = [Color(0.90, 0.36, 0.28), Color(0.95, 0.66, 0.22), Color(0.56, 0.40, 0.86), Color(0.24, 0.62, 0.90), Color(0.92, 0.42, 0.66), Color(0.46, 0.74, 0.30)]
## Places around the fire, from the middle of the field: a close ring and a wide one.
const CLOSE: Array[Vector2i] = [Vector2i(0, -5), Vector2i(5, 0), Vector2i(0, 5), Vector2i(-5, 0), Vector2i(4, -4), Vector2i(4, 4), Vector2i(-4, 4), Vector2i(-4, -4)]
const WIDE: Array[Vector2i] = [Vector2i(0, -10), Vector2i(10, 0), Vector2i(0, 10), Vector2i(-10, 0), Vector2i(9, -9), Vector2i(9, 9), Vector2i(-9, 9), Vector2i(-9, -9), Vector2i(5, -10), Vector2i(10, 5), Vector2i(-5, 10), Vector2i(-10, -5)]

static var book_path: String = "user://raids.json"


static func make(pick: int, level: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([pick, level, "village"])
	level = clampi(level, 1, MAX_LEVEL)
	var mid: Vector2i = Vector2i.ONE * (RaidBattle.GRID / 2)
	var items: Array = [["fire", mid.x - 1, mid.y - 1]]
	var close: Array = _shuffled(CLOSE, rng)
	var wide: Array = _shuffled(WIDE, rng)
	var inside: Array[String] = ["store", "tower"]
	var outside: Array[String] = ["hut", "hut", "hut", "store"]
	var extra: Array = [["in", "store"], ["out", "tower"], ["in", "sling"], ["out", "hut"], ["in", "tower"], ["out", "tower"], ["in", "drum"], ["out", "sling"], ["out", "tower"], ["in", "sling"], ["out", "hut"], ["in", "drum"], ["out", "tower"]]
	for i: int in range(mini(extra.size(), (level - 1) * 3 / 2)):
		(inside if extra[i][0] == "in" else outside).append(extra[i][1])
	for kind: String in inside:
		_put(items, kind, mid + (close.pop_back() as Vector2i), rng)
	for kind: String in outside:
		_put(items, kind, mid + (wide.pop_back() as Vector2i), rng)
	if level >= 2:
		# The first palisades have gates, later ones are closed.
		var gate: int = 1 if level < 5 else 0
		for i: int in range(-7, 8):
			if absi(i) <= gate and gate > 0:
				continue
			for c: Vector2i in [Vector2i(i, -7), Vector2i(i, 7), Vector2i(-7, i), Vector2i(7, i)]:
				var post: Array = ["fence", mid.x + c.x, mid.y + c.y]
				if not items.has(post):
					items.append(post)
	return {
		"name": NAMES[posmod(pick, NAMES.size())],
		"chief": CHIEFS[posmod(pick * 7 + level, CHIEFS.size())],
		"color": COLORS[posmod(pick * 5 + level, COLORS.size())].to_html(false),
		"looks": rng.randi_range(1, 99999),
		"level": level,
		"items": items,
	}


static func _put(items: Array, kind: String, at: Vector2i, rng: RandomNumberGenerator) -> void:
	var half: int = int(RaidBattle.BUILDINGS[kind]["size"]) / 2
	items.append([kind, at.x - half + rng.randi_range(0, 1) * int(half == 1 and kind != "hut" and absi(at.x - RaidBattle.GRID / 2) < 5), at.y - half])


static func _shuffled(places: Array[Vector2i], rng: RandomNumberGenerator) -> Array:
	var out: Array = places.duplicate()
	for i: int in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var keep: Variant = out[i]
		out[i] = out[j]
		out[j] = keep
	return out


static func count(village: Dictionary, kind: String) -> int:
	return (village.get("items", []) as Array).filter(func(item: Variant) -> bool: return item is Array and str((item as Array)[0]) == kind).size()


## {"level": highest open level, "pick": next village, "raids": newest first}
static func open_book() -> Dictionary:
	var book: Dictionary = {"level": 1, "pick": 0, "raids": [], "defences": [], "shared": false}
	if FileAccess.file_exists(book_path):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(book_path))
		if raw is Dictionary:
			book["level"] = clampi(int((raw as Dictionary).get("level", 1)), 1, MAX_LEVEL)
			book["pick"] = maxi(0, int((raw as Dictionary).get("pick", 0)))
			if (raw as Dictionary).get("raids") is Array:
				book["raids"] = ((raw as Dictionary)["raids"] as Array).filter(is_record).slice(0, KEEP)
			if (raw as Dictionary).get("defences") is Array:
				book["defences"] = ((raw as Dictionary)["defences"] as Array).filter(is_record).slice(0, KEEP)
			if (raw as Dictionary).get("home") is Array:
				book["home"] = (raw as Dictionary)["home"]
			if (raw as Dictionary).get("visits") is Dictionary:
				book["visits"] = (raw as Dictionary)["visits"]
			if (raw as Dictionary).get("guests") is Array:
				book["guests"] = (raw as Dictionary)["guests"]
			for key: String in ["feast", "invite"]:
				if (raw as Dictionary).get(key) is Dictionary:
					book[key] = (raw as Dictionary)[key]
			for key: String in ["known", "struck", "guest_known", "hosted", "fame", "pole"]:
				if typeof((raw as Dictionary).get(key)) in [TYPE_FLOAT, TYPE_INT]:
					book[key] = int((raw as Dictionary)[key])
			book["shared"] = (raw as Dictionary).get("shared") is bool and bool((raw as Dictionary)["shared"])
	return book


static func is_record(raw: Variant) -> bool:
	if not (raw is Dictionary) or int((raw as Dictionary).get("v", 0)) != RaidBattle.VERSION:
		return false
	if not ((raw as Dictionary).get("village") is Dictionary) or not ((raw as Dictionary).get("orders") is Array):
		return false
	for order: Variant in (raw as Dictionary)["orders"] as Array:
		if not (order is Array) or (order as Array).size() < 2 or (str(order[1]) != "stop" and (order as Array).size() < 4):
			return false
	return true


## Writes a finished raid down and opens the next level after the first star on the highest one.
static func note(battle: RaidBattle, village: Dictionary, by: String) -> Dictionary:
	var record: Dictionary = {"v": RaidBattle.VERSION, "village": village, "orders": battle.orders.duplicate(true),
		"by": by, "stars": battle.stars(), "percent": battle.percent(), "at": int(Time.get_unix_time_from_system())}
	var book: Dictionary = open_book()
	(book["raids"] as Array).push_front(record)
	book["raids"] = (book["raids"] as Array).slice(0, KEEP)
	if battle.stars() > 0 and int(village.get("level", 1)) >= int(book["level"]):
		book["level"] = mini(MAX_LEVEL, int(book["level"]) + 1)
	book["pick"] = int(book["pick"]) + 1
	save_book(book)
	return record


static func save_book(book: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(book_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(book))


## Extra DNA for a raid on whoever raided the own village, from the first star on.
const REVENGE_DNA: int = 5


## Nobody loses anything in a raid, so the reward stays small.
static func reward(stars: int, percent: int) -> int:
	return stars * 5 + percent / 10
