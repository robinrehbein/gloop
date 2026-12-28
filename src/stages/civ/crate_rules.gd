class_name CrateRules
extends RefCounted

## A travelling crate: it drifts from beach to beach, and everybody who finds it leaves a stamp and
## pushes it back into the water. Without a server the people of far coasts take part.

const ICONS: Array[String] = ["heart", "star", "leaf", "sing", "fossil", "planet"]
const FULL: int = 8
## Days after which an own crate counts as home, even with room left. The same as on the server.
const AWAY: int = 7 * 86400
const COASTS: Array[String] = ["Perlengrund", "Moorlicht", "Bernsteinbucht", "Schilfruh", "Funkenfurt", "Kieselhall", "Glutmulde", "Nebelzahn", "Wurzelheim", "Sturmhügel"]
## Seconds until the first stamp of a far coast, and between the ones after it.
const FIRST: int = 20 * 60
const NEXT: int = 3 * 3600
## Seconds between two crates of far coasts on the own beach.
const PAUSE: int = 3 * 3600
const LUMEN_FOUND: int = 120
const LUMEN_STAMP: int = 100
const LUMEN_FULL: int = 600


static func whole(raw: Variant) -> int:
	return int(raw) if raw is int or (raw is float and is_finite(raw as float) and absf(raw as float) < 9.0e15) else 0


## A crate from the server or a save, or {} if it cannot be used. The first stamp is its owner's.
static func clean(raw: Variant) -> Dictionary:
	if not (raw is Dictionary) or not ((raw as Dictionary).get("stamps") is Array):
		return {}
	var stamps: Array = []
	for one: Variant in (raw["stamps"] as Array).slice(0, FULL):
		if one is Dictionary and ICONS.has(str((one as Dictionary).get("icon", ""))):
			stamps.append({"by": TownRules.label((one as Dictionary).get("by"), "@Gloop"), "icon": str(one["icon"])})
	if stamps.is_empty():
		return {}
	return {"id": maxi(0, whole(raw.get("id"))), "born": maxi(0, whole(raw.get("born"))), "stamps": stamps}


static func is_home(crate: Dictionary, now: int) -> bool:
	return (crate["stamps"] as Array).size() >= FULL or now - int(crate["born"]) >= AWAY


## The crate of a far coast that lies on the beach in this span of time.
static func from_far(now: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(now / PAUSE)
	var start: int = rng.randi() % COASTS.size()
	var stamps: Array = []
	for i: int in range(rng.randi_range(1, 5)):
		stamps.append({"by": COASTS[(start + i * 3) % COASTS.size()], "icon": ICONS[rng.randi() % ICONS.size()]})
	return {"id": 0, "born": now, "stamps": stamps}


## Stamps of far coasts that an own crate collects while time goes by.
static func travel(crate: Dictionary, now: int) -> void:
	var stamps: Array = crate["stamps"]
	while stamps.size() < FULL and now - int(crate["born"]) >= FIRST + (stamps.size() - 1) * NEXT:
		var pick: int = absi(hash("%d %d" % [int(crate["born"]), stamps.size()]))
		stamps.append({"by": COASTS[(absi(hash(int(crate["born"]))) + stamps.size() * 3) % COASTS.size()], "icon": ICONS[pick % ICONS.size()]})


static func reward(crate: Dictionary, told: int) -> int:
	var count: int = (crate["stamps"] as Array).size()
	var fresh: int = clampi(count - maxi(1, told), 0, FULL)
	return fresh * LUMEN_STAMP + (LUMEN_FULL if fresh > 0 and count >= FULL else 0)


## The next stamp gets a colour of its own, always the same for the same name.
static func tint(by: String) -> Color:
	return Color.from_hsv(float(absi(hash(by)) % 360) / 360.0, 0.50, 0.62)
