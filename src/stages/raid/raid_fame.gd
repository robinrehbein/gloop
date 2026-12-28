class_name RaidFame
extends RefCounted
## Fame of a village: what raids and a village that holds are worth, which rank that makes, and who stands
## where. Being raided never costs anything. The server counts the same way in raid_fame_gain().

const TribalProps: GDScript = preload("res://src/stages/tribal/tribal_props.gd")
const MeshFuse: GDScript = preload("res://src/visual/mesh_fuse.gd")

## Height of one head on the pole.
const TALL: float = 1.02
const RANKS: Array[String] = ["Kiesel", "Tropfen", "Muschel", "Flamme", "Horn", "Sturm", "Stern"]
const NEEDS: Array[int] = [0, 30, 80, 150, 250, 380, 550]
const COLORS: Array[Color] = [Color(0.66, 0.68, 0.66), Color(0.30, 0.72, 0.92), Color(0.96, 0.62, 0.66), Color(0.98, 0.50, 0.20), Color(0.94, 0.84, 0.56), Color(0.56, 0.46, 0.94), Color(1.0, 0.84, 0.24)]
const BY_STARS: Array[int] = [-6, 10, 18, 26]
const HELD: int = 2
const MOST: int = 99999
## Bot villages of the league on this device.
const BOTS: Array[int] = [9, 24, 41, 66, 95, 128, 170, 224, 290, 368, 455, 590]
const SHOWN: int = 5


static func points(book: Dictionary) -> int:
	return clampi(int(book.get("fame", 0)), 0, MOST)


static func rank_of(fame: int) -> int:
	var rank: int = 0
	for i: int in range(NEEDS.size()):
		if fame >= NEEDS[i]:
			rank = i
	return rank


## A strong village is worth more. Losing costs a little, but never a rank.
static func gain(stars: int, own: int, theirs: int) -> int:
	stars = clampi(stars, 0, 3)
	if stars == 0:
		return maxi(BY_STARS[0], NEEDS[rank_of(own)] - own)
	return BY_STARS[stars] + clampi((theirs - own) / 25, -6, 6)


static func held(stars: int) -> int:
	return (3 - clampi(stars, 0, 3)) * HELD


static func of_bot(level: int) -> int:
	return maxi(0, level * 45 - 30)


## After two raids without a star the next bot village is one step easier.
static func ease(book: Dictionary) -> int:
	var last: Array = (book["raids"] as Array).slice(0, 2)
	return int(last.size() == 2 and last.all(func(raid: Dictionary) -> bool: return int(raid.get("stars", 0)) == 0))


## The league without a server. The bots move a little from day to day.
static func bot_league(book: Dictionary, name: String, day: int) -> Dictionary:
	var own: int = points(book)
	var rows: Array = [{"name": name, "points": own, "own": true}]
	for i: int in range(BOTS.size()):
		rows.append({"name": RaidVillages.NAMES[i], "points": BOTS[i] + posmod(day * (i + 3), 5 + i), "own": false})
	return _ordered(rows, own)


static func _ordered(rows: Array, own: int) -> Dictionary:
	# At equal fame the player stands in front.
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["points"]) > int(b["points"]) or int(a["points"]) == int(b["points"]) and bool(a["own"]) and not bool(b["own"]))
	var place: int = 1 + rows.find_custom(func(row: Dictionary) -> bool: return bool(row["own"]))
	var out: Array = []
	for i: int in range(rows.size()):
		rows[i]["place"] = i + 1
		# The best three and whoever stands around the player.
		if i < 3 or absi(i + 1 - place) <= 1 or i < SHOWN and place <= 3:
			out.append(rows[i])
	return {"points": own, "place": place, "of": rows.size(), "rows": out}


## What the server says about the league, {} from one that knows none.
static func from_server(raw: Variant, name: String) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var own: int = clampi(int((raw as Dictionary).get("points", 0)), 0, MOST)
	var place: int = maxi(1, int((raw as Dictionary).get("place", 1)))
	var rows: Array = []
	var best: Variant = (raw as Dictionary).get("best")
	for entry: Variant in (best as Array).slice(0, SHOWN) if best is Array else []:
		if entry is Dictionary:
			var e: Dictionary = entry
			rows.append({"name": str(e.get("handle", "@Gloop")).left(32), "points": clampi(int(e.get("points", 0)), 0, MOST), "own": e.get("own") == true, "place": rows.size() + 1})
	if not rows.any(func(row: Dictionary) -> bool: return bool(row["own"])):
		rows.append({"name": name, "points": own, "own": true, "place": place})
	return {"points": own, "place": place, "of": maxi(place, int((raw as Dictionary).get("of", place))), "rows": rows}


## A painted head for every rank, the newest on top. Broad shapes, because one looks at it from high above.
static func build_pole(fame: int) -> Node3D:
	var rank: int = rank_of(fame)
	var root: Node3D = Node3D.new()
	root.name = "FamePole"
	root.add_child(TribalProps.build_totem_base())
	for i: int in range(rank + 1):
		var head: Node3D = _head(i)
		head.name = "Head%d" % i
		head.position.y = 0.50 + TALL * float(i)
		head.scale = Vector3.ONE * (1.0 - 0.03 * float(i))
		head.rotation.y = 0.0 if i == rank else 0.16 * (1.0 if i % 2 == 0 else -1.0)
		root.add_child(head)
	return root


static func _head(rank: int) -> Node3D:
	var root: Node3D = Node3D.new()
	var paint: StandardMaterial3D = PartMeshFactory.make_solid_material(COLORS[rank].darkened(0.12), 0.7, 0.0)
	var dark: StandardMaterial3D = PartMeshFactory.make_solid_material(COLORS[rank].darkened(0.55), 0.75, 0.0)
	var wood: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.46, 0.28, 0.15), 0.85, 0.0)
	var white: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.97, 0.95, 0.88), 0.5, 0.0)
	var black: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.06, 0.05, 0.06), 0.4, 0.0)
	_put(root, PartMeshFactory._cylinder(0.62, TALL * 0.94, paint), Vector3(0.0, TALL * 0.5, 0.0))
	_put(root, PartMeshFactory._cylinder(0.68, 0.14, wood), Vector3(0.0, 0.05, 0.0))
	# A heavy brow, round eyes, a snout and a grin.
	_put(root, PartMeshFactory._box(Vector3(1.02, 0.17, 0.34), dark), Vector3(0.0, 0.86, 0.50), Vector3(-0.35, 0.0, 0.0))
	_put(root, PartMeshFactory._box(Vector3(0.72, 0.13, 0.22), white), Vector3(0.0, 0.25, 0.56))
	_put(root, PartMeshFactory._sphere(0.17, dark), Vector3(0.0, 0.46, 0.66))
	for side: float in [-1.0, 1.0]:
		_put(root, PartMeshFactory._sphere(0.21, white), Vector3(0.27 * side, 0.65, 0.53))
		_put(root, PartMeshFactory._sphere(0.11, black), Vector3(0.26 * side, 0.69, 0.68))
		match rank:
			0:
				_put(root, PartMeshFactory._sphere(0.24, paint), Vector3(0.70 * side, 0.62, 0.0))
			1:
				_put(root, PartMeshFactory._cone(0.24, 0.62, paint), Vector3(0.82 * side, 0.55, 0.0), Vector3(0.0, 0.0, -1.35 * side))
			2:
				for k: int in range(3):
					_put(root, PartMeshFactory._capsule(0.12, 0.72, white if k == 1 else paint), Vector3(0.80 * side, 0.55, 0.0), Vector3(0.0, 0.0, -side * (0.75 + 0.45 * float(k))))
			3:
				for k: int in range(3):
					_put(root, PartMeshFactory._cone(0.17, 0.75 - 0.12 * float(k), [paint, PartMeshFactory.make_solid_material(Color(1.0, 0.78, 0.22), 0.6, 0.0), paint][k]), Vector3((0.66 + 0.18 * float(k)) * side, 0.75 - 0.16 * float(k), 0.0), Vector3(0.0, 0.0, -side * (0.35 + 0.4 * float(k))))
			4:
				_put(root, PartMeshFactory._capsule(0.16, 0.72, white), Vector3(0.82 * side, 0.60, 0.0), Vector3(0.0, 0.0, -1.35 * side))
				_put(root, PartMeshFactory._cone(0.15, 0.80, white), Vector3(1.17 * side, 0.98, 0.0), Vector3(0.0, 0.0, -0.22 * side))
			5:
				for k: int in range(4):
					_put(root, PartMeshFactory._capsule(0.13, 1.35 - 0.24 * float(k), dark if k % 2 == 1 else paint), Vector3((1.12 - 0.09 * float(k)) * side, 0.86 - 0.20 * float(k), -0.05), Vector3(0.0, 0.0, -side * (1.15 + 0.13 * float(k))))
			_:
				for k: int in range(3):
					_put(root, PartMeshFactory._cone(0.20, 0.95, paint), Vector3(sin(0.42 + 0.72 * float(k)) * side, cos(0.42 + 0.72 * float(k)) + 0.5, 0.0) * Vector3(0.95, 0.95, 1.0), Vector3(0.0, 0.0, -side * (0.42 + 0.72 * float(k))))
	MeshFuse.fuse_model(root, "fame_head_%d" % rank)
	return root


static func _put(root: Node3D, part: MeshInstance3D, at: Vector3, turn: Vector3 = Vector3.ZERO) -> void:
	part.position = at
	part.rotation = turn
	root.add_child(part)
