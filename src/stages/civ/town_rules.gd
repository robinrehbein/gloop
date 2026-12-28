class_name TownRules
extends RefCounted

## Cities of other players on the own planet: how they arrive, and how the way to win one is written down.

const PATHS: Array[String] = ["military", "economic", "religious"]
const ROUTES: Array[String] = ["land", "sea", "air", "power", "talk"]
const SLOTS: Array[String] = ["house", "entertainment", "factory", "turret", "empty"]
## Rival places on the globe that take in a guest, those in sight first.
const PLACES: Array[int] = [2, 1, 5, 3]
const MAX_STEPS: int = 24
## A course is shown with at most this many units.
const SHOWN: int = 6
const THANKS: int = 250

const ICONS: Dictionary = {"military": "combat", "economic": "gold", "religious": "charm"}
const MEASURES: Dictionary = {"military": "Abwehr gebrochen", "economic": "Handel", "religious": "Glaube"}
const WAYS: Dictionary = {"military": "mit der Flotte", "economic": "durch Handel", "religious": "durch Glauben"}
const VISITORS: Dictionary = {"military": "Angriff", "economic": "Konvoi", "religious": "Prediger"}
const GUARDS: Dictionary = {"military": "turret", "economic": "factory", "religious": "entertainment"}
## Eight guarding buildings slow trade or faith by 50 % (gain / 1.5); turrets slow military via HP.
const GUARD_STEP: float = 0.0625
const GUARD_TEXT: Dictionary = {
	"military": ["1 Turm bremst deinen Angriff", "%d Türme bremsen deinen Angriff"],
	"economic": ["1 Fabrik bremst deinen Handel", "%d Fabriken bremsen deinen Handel"],
	"religious": ["1 Park bremst deinen Glauben", "%d Parks bremsen deinen Glauben"],
}
const GUARD_HINTS: Dictionary = {
	"turret": "Schützt gegen Angriff",
	"factory": "Schützt gegen Handel",
	"entertainment": "Schützt gegen Glauben",
}
const GUARD_TARGETS: Dictionary = {
	"turret": "Angriff",
	"factory": "Handel",
	"entertainment": "Glauben",
}


static func clean_slots(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if raw is Array and (raw as Array).size() == 8:
		for kind: Variant in raw:
			out.append(str(kind) if SLOTS.has(str(kind)) else "empty")
	return out


static func clean_steps(raw: Variant) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	for row: Variant in (raw as Array).slice(-MAX_STEPS):
		if not (row is Array) or (row as Array).size() != 3 or not PATHS.has(str(row[0])) or not ROUTES.has(str(row[1])):
			return []
		if not (row[2] is int or row[2] is float) or not is_finite(float(row[2])):
			return []
		out.append([str(row[0]), str(row[1]), clampi(int(row[2]), 0, 100)])
	return out


## What is needed of another player's city, or nothing if it cannot be used.
static func clean_guest(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var id: String = str((raw as Dictionary).get("id", "")).left(64)
	var slots: Array[String] = clean_slots((raw as Dictionary).get("slots"))
	if id.is_empty() or slots.is_empty():
		return {}
	var style: String = str(raw.get("style", ""))
	var hall: Variant = raw.get("hall")
	return {
		"id": id,
		"by": label(raw.get("by"), "@Gloop"),
		"name": label(raw.get("name"), "Gloopia"),
		"style": style if PATHS.has(style) else "religious",
		"slots": slots,
		"hall": CreatureDNA.sanitize((hall as Dictionary).duplicate(true)) if hall is Dictionary and not (hall as Dictionary).is_empty() else {},
	}


static func label(raw: Variant, fallback: String) -> String:
	var text: String = str(raw).strip_edges().replace("\n", " ").left(24) if raw is String else ""
	return fallback if text.is_empty() else text


## How far a city is won on one way, in percent.
static func progress(city: Dictionary, path: String) -> int:
	match path:
		"economic":
			return clampi(int(round(float(city.get("trade", 0.0)))), 0, 100)
		"religious":
			return clampi(int(round(float(city.get("convert", 0.0)))), 0, 100)
	return clampi(int(round(100.0 - 100.0 * float(city.get("hp", 0.0)) / maxf(1.0, float(city.get("max_hp", 1.0))))), 0, 100)


static func note(steps: Array, path: String, route: String, percent: int) -> void:
	steps.append([path, route, clampi(percent, 0, 100)])
	while steps.size() > MAX_STEPS:
		steps.pop_front()


## The last step has to win the city; without one it was the envoy who did it.
static func finish(steps: Array, path: String) -> Array:
	var out: Array = steps.duplicate(true)
	if out.is_empty() or int(out[-1][2]) < 100 or str(out[-1][0]) != path:
		note(out, path, "talk", 100)
	return out


## A long course is cut down to steps spread evenly over it, the last one always included.
static func shown(steps: Array) -> Array:
	if steps.size() <= SHOWN:
		return steps
	var out: Array = []
	for i: int in range(SHOWN):
		out.append(steps[roundi(float(i) * float(steps.size() - 1) / float(SHOWN - 1))])
	return out


static func guard_count(slots: Array, path: String) -> int:
	var kind: String = str(GUARDS.get(path, ""))
	if kind.is_empty():
		return 0
	var count: int = 0
	for s: Variant in slots:
		if str(s) == kind:
			count += 1
	return mini(count, 8)


static func guard_mult(slots: Array, path: String) -> float:
	if path != "economic" and path != "religious":
		return 1.0
	var count: int = guard_count(slots, path)
	if count <= 0:
		return 1.0
	return 1.0 / (1.0 + float(count) * GUARD_STEP)


static func guard_note(slots: Array, path: String) -> String:
	var count: int = guard_count(slots, path)
	if count <= 0 or not GUARD_TEXT.has(path):
		return ""
	var forms: Array = GUARD_TEXT[path]
	return str(forms[0]) if count == 1 else str(forms[1]) % count


static func guard_hint(kind: String) -> String:
	return str(GUARD_HINTS.get(kind, ""))
