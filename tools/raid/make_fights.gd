extends SceneTree
## Writes fights with their ends, which the game and the server have to agree on. After a change of the rules:
## godot --headless --path . -s res://tools/raid/make_fights.gd
## Another file and more fights: -- <file> <count>

const OUT: String = "res://tests/data/raid_fights.json"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = int(args[1]) if args.size() > 1 else 19
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 288
	var fights: Array = []
	for i: int in range(count):
		var full: Dictionary = RaidVillages.make(rng.randi_range(1, 99999), 1 + i % RaidVillages.MAX_LEVEL)
		var village: Dictionary = {"level": full["level"], "items": full["items"]}
		fights.append(play(village, _orders(village, rng, i)))
	var file: FileAccess = FileAccess.open(args[0] if args.size() > 0 else OUT, FileAccess.WRITE)
	file.store_string("[\n" + ",\n".join(fights.map(func(fight: Dictionary) -> String: return JSON.stringify(fight))) + "\n]\n")
	quit()


static func play(village: Dictionary, orders: Array) -> Dictionary:
	var battle: RaidBattle = RaidBattle.replay({"village": village, "orders": orders})
	return {"village": village, "orders": orders, "stars": battle.stars(), "percent": battle.percent(), "tick": battle.tick,
		"houses": battle.buildings.map(func(b: Dictionary) -> int: return int(b["hp"])),
		"party": battle.troops.map(func(t: Dictionary) -> Array: return [int(t["pos"].x), int(t["pos"].y), int(t["hp"])])}


## Everyone lands at one or two sides, sometimes on top of each other, sometimes where nobody may.
func _orders(village: Dictionary, rng: RandomNumberGenerator, i: int) -> Array:
	var map: RaidBattle = RaidBattle.new(village)
	var kinds: Array = []
	for kind: String in RaidBattle.PARTY:
		for k: int in range(int(RaidBattle.PARTY[kind])):
			kinds.append(kind)
	var places: Array[Vector2i] = []
	for k: int in range(1 + i % 3):
		var spot: Vector2i = Vector2i(-1, -1)
		while not map.can_deploy(spot):
			spot = Vector2i(rng.randi_range(0, 3599), rng.randi_range(0, 3599))
		places.append(spot)
	var out: Array = []
	var tick: int = rng.randi_range(0, 20)
	for k: int in range(kinds.size() - (rng.randi_range(0, 9) if i % 4 == 3 else 0)):
		var at: Vector2i = places[k % places.size()] + Vector2i(rng.randi_range(-150, 150), rng.randi_range(-150, 150)) * int(i % 5 != 0)
		out.append([tick, kinds[k], clampi(at.x, 0, 3599), clampi(at.y, 0, 3599)])
		tick += rng.randi_range(0, 12)
	if i % 8 == 7:
		out.append([tick + rng.randi_range(0, 200), "stop"])
	return out
