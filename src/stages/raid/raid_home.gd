class_name RaidHome
extends RefCounted
## The own village: what may stand in it, where, and how it looks to others.
## The server checks the same rules in sanitize_village().

const MARGIN: int = 4
const HOME_PICK: int = 1000


## The buildings of a level are the same for everyone, only their places differ.
static func stock(level: int) -> Dictionary:
	var out: Dictionary = {}
	var sample: Dictionary = RaidVillages.make(HOME_PICK, level)
	for kind: String in RaidBattle.BUILDINGS:
		out[kind] = RaidVillages.count(sample, kind)
	return out


static func size_of(kind: String) -> int:
	return int(RaidBattle.BUILDINGS[kind]["size"])


static func fits(items: Array, kind: String, at: Vector2i, skip: int = -1) -> bool:
	var size: int = size_of(kind)
	if mini(at.x, at.y) < MARGIN or maxi(at.x, at.y) + size > RaidBattle.GRID - MARGIN:
		return false
	var spot: Rect2i = Rect2i(at, Vector2i(size, size))
	for i: int in range(items.size()):
		if i != skip and spot.intersects(Rect2i(int(items[i][1]), int(items[i][2]), size_of(str(items[i][0])), size_of(str(items[i][0])))):
			return false
	return true


## Keeps what is allowed and puts missing buildings on free ground, so a new level never leaves gaps.
static func mend(raw: Variant, level: int) -> Array:
	var left: Dictionary = stock(level)
	var items: Array = []
	if raw is Array:
		for item: Variant in raw as Array:
			if not (item is Array) or (item as Array).size() != 3 or int(left.get(str(item[0]), 0)) <= 0:
				continue
			var at: Vector2i = Vector2i(int(item[1]), int(item[2]))
			if fits(items, str(item[0]), at):
				items.append([str(item[0]), at.x, at.y])
				left[str(item[0])] = int(left[str(item[0])]) - 1
	for kind: String in left:
		if kind == "fence":
			continue # Fences are drawn by hand.
		for i: int in range(int(left[kind])):
			var at: Vector2i = free_spot(items, kind)
			if at.x >= 0:
				items.append([kind, at.x, at.y])
	return items


static func free_spot(items: Array, kind: String) -> Vector2i:
	var mid: Vector2i = Vector2i.ONE * ((RaidBattle.GRID - size_of(kind)) / 2)
	for ring: int in range(0, RaidBattle.GRID / 2):
		for z: int in range(-ring, ring + 1):
			for x: int in range(-ring, ring + 1):
				if maxi(absi(x), absi(z)) == ring and fits(items, kind, mid + Vector2i(x, z)):
					return mid + Vector2i(x, z)
	return Vector2i(-1, -1)


static func village(book: Dictionary) -> Dictionary:
	var level: int = int(book["level"])
	var items: Array = mend(book["home"], level) if book.get("home") is Array else RaidVillages.make(HOME_PICK, level)["items"] as Array
	var colors: Variant = GameState.outfit_dna.get("colors")
	var color: Color = Color(0.24, 0.72, 0.66)
	if colors is Dictionary and (colors as Dictionary).get("primary") is Color:
		color = (colors as Dictionary)["primary"]
	elif colors is Dictionary:
		color = Color.from_string(str((colors as Dictionary).get("primary", "")), color)
	return {"name": str(GameState.planet_name), "chief": str(GameState.species_name), "color": color.to_html(false),
		"looks": 1, "level": level, "items": items, "guard": GameState.outfit_dna}


## What leaves the device: the plan, not the look of the creature.
static func plan(home: Dictionary) -> Dictionary:
	var out: Dictionary = home.duplicate(true)
	out.erase("guard")
	out["v"] = RaidBattle.VERSION
	return out


## A village from the server, or an empty dictionary if this version cannot play it.
static func from_server(raw: Variant, look: Variant) -> Dictionary:
	if not (raw is Dictionary) or not ((raw as Dictionary).get("items") is Array) or int((raw as Dictionary).get("v", 0)) != RaidBattle.VERSION:
		return {}
	var out: Dictionary = {}
	for key: String in ["name", "chief", "color"]:
		out[key] = str((raw as Dictionary).get(key, "")).left(32)
	out["looks"] = 1
	out["level"] = clampi(int((raw as Dictionary).get("level", 1)), 1, RaidVillages.MAX_LEVEL)
	out["items"] = ((raw as Dictionary)["items"] as Array).slice(0, 120).filter(func(item: Variant) -> bool:
		return item is Array and (item as Array).size() == 3 and RaidBattle.BUILDINGS.has(str(item[0])))
	if look is Dictionary and not (look as Dictionary).is_empty():
		out["guard"] = CreatureDNA.sanitize((look as Dictionary).duplicate(true))
	return out


## Raids on the own village as records for the replay, newest first.
static func defences(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for entry: Variant in raw as Array:
			if not (entry is Dictionary):
				continue
			var e: Dictionary = entry
			var record: Dictionary = {"v": RaidBattle.VERSION, "village": from_server(e.get("village"), GameState.outfit_dna), "orders": e.get("orders"),
				"by": str(e.get("by", "@Gloop")).left(32), "stars": clampi(int(e.get("stars", 0)), 0, 3), "percent": clampi(int(e.get("percent", 0)), 0, 100),
				"at": int(e.get("at", 0)), "id": int(e.get("id", 0)), "defence": true}
			if e.get("look") is Dictionary and not (e["look"] as Dictionary).is_empty():
				record["look"] = CreatureDNA.sanitize((e["look"] as Dictionary).duplicate(true))
			if not (record["village"] as Dictionary).is_empty() and RaidVillages.is_record(record):
				out.append(record)
	return out
