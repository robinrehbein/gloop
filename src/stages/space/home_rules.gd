class_name HomeRules
extends RefCounted

## Home planets of other players in the own galaxy, and the gifts that visitors leave on them.

const KINDS: Array[String] = ["tree", "stone", "animal"]
const ICONS: Dictionary = {"tree": "leaf", "stone": "star", "animal": "egg"}
const NAMES: Dictionary = {"tree": "Baum", "stone": "Leuchtstein", "animal": "Tier"}
## As the object of a sentence.
const WHAT: Dictionary = {"tree": "einen Wunderbaum", "stone": "einen Leuchtstein", "animal": "ein Tier von zu Hause"}
## What others can have built with their ship since the last visit.
const WORKS: Dictionary = {"volcano": "ein Vulkan", "lake": "ein Kratersee"}
const MAX_HOMES: int = 4
const MAX_GARDEN: int = 8
const THANKS: int = 250


## The own home planet as others will see it.
static func planet_of(p: Dictionary) -> Dictionary:
	var land: Vector3i = PlanetLand.rolls_of(p)
	return {
		"land": [land.x, land.y, land.z],
		"marks": marks_of(p),
		"temp": clampi(roundi(float(p["temp"]) * 100.0), -100, 100),
		"atmo": clampi(roundi(float(p["atmo"]) * 100.0), -100, 100),
		"flora": ["small", "medium", "large"].map(func(k: String) -> int: return clampi(int(p["flora"].get(k, 0)), 0, 3)),
		"fauna": ["herbivore_1", "herbivore_2", "carnivore"].map(func(k: String) -> int: return clampi(int(p["fauna"].get(k, 0)), 0, 3)),
		"colonies": clampi(int(p["colony_level"]), 0, 4),
	}


static func clean_home(raw: Variant) -> Dictionary:
	if not (raw is Dictionary) or not (raw.get("planet") is Dictionary):
		return {}
	var id: String = str(raw.get("id", "")).left(64)
	var planet: Dictionary = raw["planet"]
	if id.is_empty() or not (planet.get("flora") is Array) or not (planet.get("fauna") is Array) or planet["flora"].size() != 3 or planet["fauna"].size() != 3:
		return {}
	return {
		"id": id,
		"by": TownRules.label(raw.get("by"), "@Gloop"),
		"name": TownRules.label(raw.get("name"), "Gloopia"),
		"species": TownRules.label(raw.get("species"), "Gloop"),
		"ship": _dna(raw.get("ship")),
		"hall": _dna(raw.get("hall")),
		"planet": {
			"temp": _whole(planet.get("temp"), -100, 100),
			"atmo": _whole(planet.get("atmo"), -100, 100),
			"flora": planet["flora"].map(func(v: Variant) -> int: return _whole(v, 0, 3)),
			"fauna": planet["fauna"].map(func(v: Variant) -> int: return _whole(v, 0, 3)),
			"colonies": _whole(planet.get("colonies"), 0, 4),
			"land": clean_land(planet.get("land")),
			"marks": marks_of({"marks": spread_marks(planet.get("marks"))}),
		},
		"news": str(raw.get("news", "")) if WORKS.has(str(raw.get("news", ""))) else "",
		"garden": clean_gifts(raw.get("garden")),
	}


## Everything the captain's tools have left on a planet, as short whole numbers: x, y, z in hundredths and the sort.
static func marks_of(p: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for kind: String in PlanetWork.MOST:
		var flat: Array = []
		for one: Array in PlanetWork.places(p, kind):
			var at: Vector3 = (one[0] as Vector3) * 100.0
			flat.append_array([roundi(at.x), roundi(at.y), roundi(at.z), int(one[1])])
		if not flat.is_empty():
			out[kind] = flat
	return out


## The way back, for PlanetWork. Whatever is wrong in there is sorted out by PlanetWork.places().
static func spread_marks(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	for kind: String in PlanetWork.MOST:
		var flat: Variant = (raw as Dictionary).get(kind) if raw is Dictionary else null
		if not (flat is Array):
			continue
		var wide: Array = []
		for i: int in range(mini((flat as Array).size(), int(PlanetWork.MOST[kind]) * 4)):
			var v: Variant = flat[i]
			wide.append(float(v) * 0.01 if i % 4 < 3 and (v is int or v is float) else v)
		out[kind] = wide
	return out


## Empty for homes from before the coasts were sent.
static func clean_land(raw: Variant) -> Array:
	if not (raw is Array) or (raw as Array).size() != 3:
		return []
	return [_whole(raw[0], 0, 96), _whole(raw[1], 0, 88), _whole(raw[2], 0, 82)]


## Volcano or lake that was not there at the last visit, or empty. The newest of a kind comes last.
static func news_between(old: Dictionary, now: Dictionary) -> String:
	for kind: String in WORKS:
		var before: Array[Vector3] = PlanetWork.directions({"marks": spread_marks(old["planet"]["marks"])}, kind)
		var here: Array[Vector3] = PlanetWork.directions({"marks": spread_marks(now["planet"]["marks"])}, kind)
		if here.is_empty():
			continue
		if before.all(func(at: Vector3) -> bool: return at.angle_to(here[-1]) > 0.1) or str(old["news"]) == kind:
			return kind
	return ""


## Newest first, as the server sends them.
static func clean_gifts(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for item: Variant in (raw as Array).slice(0, MAX_GARDEN):
			var gift: Dictionary = clean_gift(item)
			if not gift.is_empty():
				out.append(gift)
	return out


static func clean_gift(raw: Variant) -> Dictionary:
	if not (raw is Dictionary) or not KINDS.has(str(raw.get("kind"))) or not (raw.get("spot") is Array) or (raw["spot"] as Array).size() != 3:
		return {}
	var spot: Array = (raw["spot"] as Array).map(func(v: Variant) -> int: return _whole(v, -100, 100))
	if Vector3(spot[0], spot[1], spot[2]).length() < 50.0:
		return {}
	var tint: String = str(raw.get("tint", ""))
	return {
		"by": TownRules.label(raw.get("by"), "@Gloop"),
		"kind": str(raw["kind"]),
		"spot": spot,
		"tint": tint if tint.length() == 6 and tint.is_valid_hex_number() else "5ce0c8",
		"look": _dna(raw.get("look")),
		"ship": _dna(raw.get("ship")),
		"at": _whole(raw.get("at"), 0, 9007199254740991),
	}


static func gift(kind: String, dir: Vector3, by: String, look: Dictionary, ship: Dictionary) -> Dictionary:
	var spot: Vector3 = dir.normalized() * 100.0
	var tint: String = str(look.get("colors", {}).get("base", ""))
	return {
		"by": by, "kind": kind, "spot": [roundi(spot.x), roundi(spot.y), roundi(spot.z)],
		"tint": Color.from_string(tint, Color("5ce0c8")).to_html(false),
		"look": look.duplicate(true) if kind == "animal" else {}, "ship": ship, "at": 0,
	}


static func direction(one: Dictionary) -> Vector3:
	return Vector3(one["spot"][0], one["spot"][1], one["spot"][2]).normalized()


static func _whole(raw: Variant, low: int, high: int) -> int:
	return clampi(int(raw), low, high) if (raw is int or raw is float) and is_finite(float(raw)) else maxi(low, 0)


static func _dna(raw: Variant) -> Dictionary:
	return CreatureDNA.sanitize((raw as Dictionary).duplicate(true)) if raw is Dictionary and not (raw as Dictionary).is_empty() else {}
