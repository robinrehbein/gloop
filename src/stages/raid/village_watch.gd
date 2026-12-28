class_name VillageWatch
extends RefCounted
## What happened at the own village while the player was away: who raided it and what nobody has
## watched here yet. Without a server the bots strike back, so building the village well pays off.

## For every star the attacker did not get, once per raid.
const HELD_DNA: int = 4
const DAY: int = 86400
## Part of the full party that bots bring, by level of the village.
const BOT_PARTY: Array[float] = [0.14, 0.18, 0.30, 0.48, 0.66, 0.84, 1.0]
## Steps of a fight worked out in one frame, so the game does not stutter.
const STEPS: int = 10


## Puts raids from the server into the book. Everything that was not known before is news.
static func take(book: Dictionary, attacks: Array) -> void:
	var known: int = int(book.get("known", 0))
	var waiting: Dictionary = {}
	var bots: Array = []
	for old: Dictionary in book["defences"] as Array:
		known = maxi(known, int(old.get("id", 0)))
		if old.get("back") is Dictionary:
			bots.append(old)
		elif old.get("new") == true:
			waiting[int(old.get("id", 0))] = true
	for one: Dictionary in attacks:
		if int(one["id"]) > known or waiting.has(int(one["id"])):
			one["new"] = true
	for one: Dictionary in attacks:
		known = maxi(known, int(one["id"]))
	book["known"] = known
	_keep(book, attacks + bots)


static func _keep(book: Dictionary, all: Array) -> void:
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("at", 0)) > int(b.get("at", 0)))
	book["defences"] = all.slice(0, RaidVillages.KEEP)


## Raids nobody has watched yet, newest first.
static func news(book: Dictionary) -> Array:
	return (book["defences"] as Array).filter(func(one: Dictionary) -> bool: return one.get("new") == true)


## Marks a raid as watched. Returns the DNA for what the village held, the first time only.
static func watched(book: Dictionary, record: Dictionary) -> int:
	for one: Dictionary in book["defences"] as Array:
		if one.get("new") == true and int(one.get("id", 0)) == int(record.get("id", 0)) and int(one.get("at", 0)) == int(record.get("at", 0)):
			one.erase("new")
			return (3 - clampi(int(one.get("stars", 0)), 0, 3)) * HELD_DNA
	return 0


## Once a day the bot village that was raided last strikes back: the raid to work out, or {}.
static func bot_strikes(book: Dictionary, now: int) -> Dictionary:
	if now / DAY == int(book.get("struck", 0)) / DAY:
		return {}
	var back: Dictionary = {}
	for raid: Dictionary in book["raids"] as Array:
		# Villages of other players carry their guard along, bots never do.
		if not (raid["village"] as Dictionary).has("guard") and int(raid.get("at", 0)) > int(book.get("struck", 0)):
			back = raid["village"]
			break
	if back.is_empty():
		return {}
	book["struck"] = now
	return bot_raid(RaidHome.plan(RaidHome.village(book)), back, now)


## Fights the raid to its end, a little in every frame, and writes it into the book.
static func settle(book: Dictionary, record: Dictionary, tree: SceneTree) -> void:
	var battle: RaidBattle = RaidBattle.new(record["village"] as Dictionary)
	var next: int = 0
	while not battle.finished:
		for i: int in range(STEPS):
			if not battle.finished:
				next = battle.follow(record["orders"] as Array, next)
				battle.step()
		if tree != null:
			await tree.process_frame
	record["stars"] = battle.stars()
	record["percent"] = battle.percent()
	_keep(book, [record] + (book["defences"] as Array))


## A bot can be raided back until the player did so since then, just like other players.
static func is_open(book: Dictionary, record: Dictionary) -> bool:
	return not (book["raids"] as Array).any(func(raid: Dictionary) -> bool:
		return int(raid.get("at", 0)) >= int(record.get("at", 0)) and is_same(raid["village"], record["back"]))


static func is_same(a: Dictionary, b: Dictionary) -> bool:
	return str(a.get("name", "")) == str(b.get("name", "")) and int(a.get("looks", 0)) == int(b.get("looks", 0))


static func bot_raid(home: Dictionary, back: Dictionary, now: int) -> Dictionary:
	return {"v": RaidBattle.VERSION, "village": home, "orders": bot_orders(home, now), "by": str(back.get("name", "Dorf")), "back": back,
		"at": now, "id": 0, "defence": true, "from": "", "new": true,
		"look": CreatureDNA.generate_random_species(int(back.get("looks", 1)), "creature", "random")}


## Bots come from one or two sides, in waves, with a party that grows with the village.
static func bot_orders(home: Dictionary, luck: int) -> Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = luck
	var battle: RaidBattle = RaidBattle.new(home)
	var level: int = int(home.get("level", 1))
	var side: float = rng.randf() * TAU
	var other: float = side + rng.randf_range(1.2, 2.6)
	var part: float = BOT_PARTY[clampi(level, 1, BOT_PARTY.size()) - 1]
	var orders: Array = []
	var when: int = 12
	for wave: Array in [["warrior", 1.0], ["runner", 1.0], ["thrower", 1.0], ["shaman", 1.0]]:
		var kind: String = wave[0]
		var n: int = maxi(int(kind == "warrior"), roundi(float(RaidBattle.PARTY[kind]) * part))
		for i: int in range(n):
			var way: float = (other if level >= 4 and i % 3 == 2 else side) + rng.randf_range(-0.22, 0.22)
			var at: Vector2i = _landing(battle, way)
			if at.x >= 0:
				orders.append([when, kind, at.x, at.y])
				when += rng.randi_range(2, 5)
		when += rng.randi_range(8, 22)
	return orders


## The free spot closest to the village in this direction.
static func _landing(battle: RaidBattle, way: float) -> Vector2i:
	var mid: Vector2 = Vector2.ONE * float(RaidBattle.GRID * RaidBattle.CELL) * 0.5
	var out: Vector2i = Vector2i(-1, -1)
	for step: int in range(17, 5, -1):
		var at: Vector2i = Vector2i(mid + Vector2.from_angle(way) * float(step * RaidBattle.CELL))
		if not battle.can_deploy(at):
			break
		out = at
	return out
