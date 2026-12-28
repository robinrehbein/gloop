class_name BondRules
extends RefCounted

## A bond of players feeds one beacon together; it burns down every Monday.

const SIZE: int = 5
const A_WEEK: int = 60
const PORTION: int = 10
const STEPS: Array[int] = [40, 100, 200]
const THANKS: int = 300


static func clean(raw: Variant) -> Dictionary:
	if not (raw is Dictionary) or not is_same(raw.get("ok"), true):
		return {}
	var out: Dictionary = {
		"done": is_same(raw.get("done"), true),
		"week": HomeRules._whole(raw.get("week"), 0, 1000000),
		"left": HomeRules._whole(raw.get("left"), 0, 7 * 86400),
		"bond": {},
		"fest": FestRules.clean(raw.get("fest")),
		"asks": _people(raw.get("asks")),
		"asked": [],
		"best": [],
	}
	if raw.get("asked") is Array:
		out["asked"] = (raw["asked"] as Array).slice(0, 64).map(func(v: Variant) -> String: return str(v).left(64))
	if raw.get("best") is Array:
		for item: Variant in (raw["best"] as Array).slice(0, 5):
			if item is Dictionary:
				out["best"].append({"name": TownRules.label(item.get("name"), "Bund"), "light": HomeRules._whole(item.get("light"), 0, 9999), "own": is_same(item.get("own"), true)})
	if raw.get("bond") is Dictionary:
		var bond: Dictionary = raw["bond"]
		out["bond"] = {
			"name": TownRules.label(bond.get("name"), "Bund"),
			"light": HomeRules._whole(bond.get("light"), 0, 9999),
			"place": HomeRules._whole(bond.get("place"), 1, 999999),
			"members": _people(bond.get("members")),
		}
	return out


static func _people(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for item: Variant in (raw as Array).slice(0, 6):
			if item is Dictionary and not str(item.get("id", "")).is_empty():
				out.append({
					"id": str(item["id"]).left(64), "by": TownRules.label(item.get("by"), "@Gloop"),
					"species": TownRules.label(item.get("species"), "Gloop"), "light": HomeRules._whole(item.get("light"), 0, A_WEEK),
				})
	return out


static func level(light: int) -> int:
	return STEPS.filter(func(s: int) -> bool: return light >= s).size()


## How much of a full column of light this is.
static func share(light: int) -> float:
	return sqrt(clampf(float(light) / float(SIZE * A_WEEK), 0.0, 1.0))


static func time_left(seconds: int) -> String:
	var days: int = seconds / 86400
	if days >= 2:
		return "noch %d Tage" % days
	return "noch 1 Tag" if days == 1 else "noch %d Std." % maxi(1, seconds / 3600)


# ------------------------------------------------------------------------------
# WITHOUT A CONNECTION
# ------------------------------------------------------------------------------
## Peoples of the own galaxy take the place of other players. They feed their beacons in the course of
## the week, and the same week always goes the same way.
static func fresh_home() -> Dictionary:
	return {"members": [], "week": 0, "given": 0}


static func clean_home(raw: Variant, systems: int) -> Dictionary:
	var out: Dictionary = fresh_home()
	if raw is Dictionary:
		if raw.get("members") is Array:
			for v: Variant in raw["members"]:
				var idx: int = HomeRules._whole(v, -1, systems) if v is int or v is float else -1
				if idx >= 0 and idx < systems and not out["members"].has(idx) and out["members"].size() < SIZE - 1:
					out["members"].append(idx)
		out["week"] = HomeRules._whole(raw.get("week"), 0, 1000000)
		out["given"] = HomeRules._whole(raw.get("given"), 0, A_WEEK)
	return out


static func home_deed(home: Dictionary, deed: String, more: Dictionary, now: int, fest: Dictionary = {}) -> bool:
	var week: int = _week(now)
	if home["week"] != week:
		home["week"] = week
		home["given"] = 0
	var members: Array = home["members"]
	match deed:
		"look":
			return true
		"ask":
			var idx: int = str(more["target_id"]).trim_prefix("volk").to_int()
			if members.has(idx) or members.size() >= SIZE - 1:
				return false
			members.append(idx)
			return true
		"feed":
			if members.is_empty() or int(home["given"]) + int(more["amount"]) > A_WEEK:
				return false
			home["given"] += int(more["amount"])
			return true
		"fest":
			if members.is_empty() or fest.is_empty():
				return false
			var raw_spot: Variant = more.get("spot")
			if not (raw_spot is Array) or (raw_spot as Array).size() != 3:
				return false
			var dir: Vector3 = Vector3(float(raw_spot[0]), float(raw_spot[1]), float(raw_spot[2]))
			return FestRules.place_item(
				fest,
				str(more.get("author", "")),
				str(more.get("by", "Du")),
				str(more.get("kind", "")),
				dir,
				more.get("look", {}) if more.get("look") is Dictionary else {},
				str(more.get("tint", "5ce0c8")),
				now
			)
		"leave":
			members.clear()
			home["given"] = 0
			# Leaving leaves festival planet items in place.
			return true
	return false


static func home_state(home: Dictionary, names: Array, own_id: String, now: int, world_seed: int = 0, fest_in: Dictionary = {}) -> Dictionary:
	var week: int = _week(now)
	var gone: int = (now + 3 * 86400) % (7 * 86400)
	# They start the week with a little, so Monday is no dark day.
	var part: float = 0.15 + 0.85 * float(gone) / float(7 * 86400)
	var best: Array = []
	for i: int in range(4):
		best.append({"name": "Bund der " + ["Sternhüter", "Nebelsegler", "Mondweber", "Glutfinder"][i], "light": int(part * float(60 + absi(hash([week, i])) % 170)), "own": false})
	var bond: Dictionary = {}
	var fest: Dictionary = fest_in if not fest_in.is_empty() else FestRules.fresh()
	if not (home["members"] as Array).is_empty():
		var members: Array = [{"id": own_id, "by": "Du", "species": "", "light": home["given"]}]
		var light: int = home["given"]
		for idx: int in home["members"]:
			var some: int = int(part * float(20 + absi(hash([week, idx, "volk"])) % (A_WEEK - 19)))
			light += some
			members.append({"id": "volk%d" % idx, "by": names[idx], "species": names[idx], "light": some})
		bond = {"name": "Bund der Nachbarn", "light": light, "place": 1 + best.filter(func(b: Dictionary) -> bool: return b["light"] > light).size(), "members": members}
		best.append({"name": bond["name"], "light": light, "own": true})
		FestRules.sync_offline(fest, home["members"], names, week, light, now, world_seed, own_id, true)
	best.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["light"] > b["light"])
	return {"done": true, "week": week, "left": 7 * 86400 - gone, "bond": bond, "fest": fest.duplicate(true), "asks": [], "asked": [], "best": best}


static func _week(now: int) -> int:
	return (now + 3 * 86400) / (7 * 86400)


## The bonds to show side by side: the brightest, and the own one even if it is not among them.
static func columns(state: Dictionary) -> Array:
	var out: Array = []
	var best: Array = state["best"]
	for one: Dictionary in best:
		out.append({"name": one["name"], "light": one["light"], "own": one["own"], "place": 1 + best.filter(func(b: Dictionary) -> bool: return b["light"] > one["light"]).size()})
	var bond: Dictionary = state["bond"]
	if not bond.is_empty() and not out.any(func(c: Dictionary) -> bool: return c["own"]):
		out = out.slice(0, 4)
		out.append({"name": bond["name"], "light": bond["light"], "own": true, "place": bond["place"]})
	return out
