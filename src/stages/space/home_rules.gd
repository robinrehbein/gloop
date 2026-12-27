class_name HomeRules
extends RefCounted

## Home planets of other players in the own galaxy, and the gifts that visitors leave on them.

const KINDS: Array[String] = ["tree", "stone", "animal"]
const ICONS: Dictionary = {"tree": "leaf", "stone": "star", "animal": "egg"}
const NAMES: Dictionary = {"tree": "Baum", "stone": "Leuchtstein", "animal": "Tier"}
## As the object of a sentence.
const WHAT: Dictionary = {"tree": "einen Wunderbaum", "stone": "einen Leuchtstein", "animal": "ein Tier von zu Hause"}
const MAX_HOMES: int = 4
const MAX_GARDEN: int = 8
const THANKS: int = 250


## The own home planet as others will see it.
static func planet_of(p: Dictionary) -> Dictionary:
	return {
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
		},
		"garden": clean_gifts(raw.get("garden")),
	}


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
