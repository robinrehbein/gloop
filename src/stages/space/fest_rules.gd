class_name FestRules
extends RefCounted

## Rules for the festival planet of a bond: one lasting place built together.
## Every new step of the weekly beacon unlocks one building site. Each member may
## place at most one thing per UTC day from the six choices; at most 40 stay.

const KINDS: Array[String] = ["grove", "fountain", "lantern", "statue", "stage", "arch"]
const NAMES: Dictionary = {
	"grove": "Hain",
	"fountain": "Brunnen",
	"lantern": "Laterne",
	"statue": "Statue",
	"stage": "Bühne",
	"arch": "Bogen",
}
const WHAT: Dictionary = {
	"grove": "einen Hain",
	"fountain": "einen Brunnen",
	"lantern": "eine Laterne",
	"statue": "eine Statue",
	"stage": "eine Bühne",
	"arch": "einen Bogen",
}
const ICONS: Dictionary = {
	"grove": "leaf",
	"fountain": "spit",
	"lantern": "campfire",
	"statue": "egg",
	"stage": "sing",
	"arch": "city",
}
const PALETTE: Array[String] = ["5ce0c8", "ffca58", "f28466", "7ec8ff", "b4e66c", "e89be0"]
const MAX_THINGS: int = 40
const MAX_SITES: int = 999
const MAX_STEPS_KEPT: int = 128
const DAY_SEC: int = 86400


static func utc_day(now: int) -> int:
	return maxi(0, now / DAY_SEC)


static func fresh() -> Dictionary:
	return {
		"sites": 0,
		"today": 0,
		"placed_today": false,
		"items": [],
		"next_id": 1,
		"steps": [],
		"last_day": 0,
		"seen": 0,
	}


static func clean(raw: Variant) -> Dictionary:
	var out: Dictionary = fresh()
	if not (raw is Dictionary):
		return out
	var d: Dictionary = raw as Dictionary
	out["sites"] = HomeRules._whole(d.get("sites"), 0, MAX_SITES)
	out["today"] = HomeRules._whole(d.get("today"), 0, 1000000)
	out["placed_today"] = is_same(d.get("placed_today"), true)
	out["items"] = clean_items(d.get("items"))
	out["last_day"] = HomeRules._whole(d.get("last_day"), 0, 1000000)
	out["seen"] = HomeRules._whole(d.get("seen"), 0, 9007199254740991)
	var max_id: int = 0
	for item: Dictionary in out["items"]:
		max_id = maxi(max_id, int(item["id"]))
	var next_id: int = HomeRules._whole(d.get("next_id"), 1, 9007199254740991)
	out["next_id"] = maxi(max_id + 1, next_id)
	var raw_steps: Variant = d.get("steps")
	if raw_steps is Array:
		var steps: Array = []
		for v: Variant in (raw_steps as Array).slice(-MAX_STEPS_KEPT):
			var s: String = str(v).left(24)
			if not s.is_empty() and not steps.has(s):
				steps.append(s)
		out["steps"] = steps
	return out


## Cleans and caps placed things at MAX_THINGS, oldest first.
static func clean_items(raw: Variant) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	for entry: Variant in raw:
		var item: Dictionary = clean_item(entry)
		if not item.is_empty():
			out.append(item)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["id"]) < int(b["id"]))
	if out.size() > MAX_THINGS:
		out = out.slice(out.size() - MAX_THINGS)
	return out


static func clean_item(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d: Dictionary = raw as Dictionary
	var kind: String = str(d.get("kind", ""))
	if not KINDS.has(kind):
		return {}
	var raw_spot: Variant = d.get("spot")
	if not (raw_spot is Array) or (raw_spot as Array).size() != 3:
		return {}
	var spot: Array = []
	for v: Variant in raw_spot:
		if not (v is int or v is float) or not is_finite(float(v)):
			return {}
		spot.append(clampi(int(v), -100, 100))
	var length: float = Vector3(float(spot[0]), float(spot[1]), float(spot[2])).length()
	if length < 90.0 or length > 110.0:
		return {}
	var tint: String = str(d.get("tint", "")).to_lower()
	if tint.length() != 6 or not tint.is_valid_hex_number():
		tint = "5ce0c8"
	return {
		"id": HomeRules._whole(d.get("id"), 0, 9007199254740991),
		"author": str(d.get("author", "")).left(64),
		"by": TownRules.label(d.get("by"), "@Gloop"),
		"kind": kind,
		"spot": spot,
		"tint": tint,
		"look": HomeRules._dna(d.get("look")) if kind == "statue" else {},
		"day": HomeRules._whole(d.get("day"), 0, 1000000),
		"at": HomeRules._whole(d.get("at"), 0, 9007199254740991),
	}


static func make_item(id: int, author: String, by: String, kind: String, dir: Vector3, look: Dictionary, tint_hex: String, day: int, at: int) -> Dictionary:
	var n: Vector3 = (dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP) * 100.0
	var tint: String = tint_hex.to_lower().trim_prefix("#")
	if tint.length() != 6 or not tint.is_valid_hex_number():
		tint = "5ce0c8"
	return {
		"id": maxi(1, id),
		"author": author.left(64),
		"by": TownRules.label(by, "@Gloop"),
		"kind": kind,
		"spot": [roundi(n.x), roundi(n.y), roundi(n.z)],
		"tint": tint,
		"look": HomeRules._dna(look) if kind == "statue" else {},
		"day": maxi(0, day),
		"at": maxi(0, at),
	}


static func direction(one: Dictionary) -> Vector3:
	var s: Array = one["spot"]
	return Vector3(float(s[0]), float(s[1]), float(s[2])).normalized()


static func spot_array(dir: Vector3) -> Array:
	var n: Vector3 = (dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP) * 100.0
	return [roundi(n.x), roundi(n.y), roundi(n.z)]


static func tint_of_dna(look: Dictionary) -> String:
	var raw: String = str(look.get("colors", {}).get("base", ""))
	return Color.from_string(raw, Color("5ce0c8")).to_html(false).to_lower()


## Items added since `seen_id`, oldest first.
static func new_since(items: Array, seen_id: int) -> Array:
	var out: Array = []
	for item: Variant in items:
		if item is Dictionary and int((item as Dictionary).get("id", 0)) > seen_id:
			out.append(item)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["id"]) < int(b["id"]))
	return out


static func max_id(items: Array) -> int:
	var best: int = 0
	for item: Variant in items:
		if item is Dictionary:
			best = maxi(best, int((item as Dictionary).get("id", 0)))
	return best


static func append_item(items: Array, item: Dictionary) -> Array:
	var out: Array = items.duplicate()
	out.append(item)
	if out.size() > MAX_THINGS:
		out = out.slice(out.size() - MAX_THINGS)
	return out


## Grants one building site for each newly reached beacon step in `week`.
static func award_steps(fest: Dictionary, week: int, light: int) -> int:
	var steps: Array = fest["steps"]
	var gained: int = 0
	for i: int in range(BondRules.STEPS.size()):
		if light >= BondRules.STEPS[i]:
			var key: String = "%d:%d" % [week, i + 1]
			if not steps.has(key):
				steps.append(key)
				gained += 1
	if gained > 0:
		if steps.size() > MAX_STEPS_KEPT:
			fest["steps"] = steps.slice(steps.size() - MAX_STEPS_KEPT)
		fest["sites"] = mini(MAX_SITES, int(fest["sites"]) + gained)
	return gained


static func has_placed_on_day(items: Array, author: String, day: int) -> bool:
	for item: Variant in items:
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			if str(d.get("author", "")) == author and int(d.get("day", -1)) == day:
				return true
	return false


static func can_place(fest: Dictionary, author: String, day: int) -> bool:
	if int(fest.get("sites", 0)) <= 0:
		return false
	return not has_placed_on_day(fest.get("items", []), author, day)


## Places one thing into `fest` if all rules pass. Mutates `fest` only on success.
static func place_item(fest: Dictionary, author: String, by: String, kind: String, dir: Vector3, look: Dictionary, tint_hex: String, now: int) -> bool:
	if not KINDS.has(kind) or dir.length_squared() < 0.01:
		return false
	var day: int = utc_day(now)
	if not can_place(fest, author, day):
		return false
	var nid: int = maxi(1, int(fest.get("next_id", 1)))
	var item: Dictionary = make_item(nid, author, by, kind, dir, look, tint_hex, day, now * 1000)
	fest["items"] = append_item(fest["items"], item)
	fest["next_id"] = nid + 1
	fest["sites"] = maxi(0, int(fest["sites"]) - 1)
	fest["today"] = day
	return true


## Picks a deterministic spot on the festival sphere away from existing items.
static func pick_spot(items: Array, seed_val: int) -> Vector3:
	var used: Array[Vector3] = []
	for item: Variant in items:
		if item is Dictionary:
			used.append(direction(item as Dictionary))
	var start: int = absi(seed_val) % 120
	var best: Vector3 = Vector3.UP
	var best_gap: float = -1.0
	for k: int in range(120):
		var i: int = (start + k) % 120
		var y: float = 0.84 - 1.68 * (float(i) / 119.0)
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var ang: float = float(i) * 2.39996 + float(absi(seed_val) % 31) * 0.21
		var cand: Vector3 = Vector3(cos(ang) * r, y, sin(ang) * r).normalized()
		var min_gap: float = PI
		for u: Vector3 in used:
			min_gap = minf(min_gap, cand.angle_to(u))
		if min_gap >= 0.42:
			return cand
		if min_gap > best_gap:
			best_gap = min_gap
			best = cand
	return best


## Offline simulation: awards beacon steps and lets galaxy peoples place deterministically
## (at most one thing per people and UTC day). Leaves one site for the player if requested.
static func sync_offline(
	fest: Dictionary,
	member_indices: Array,
	names: Array,
	week: int,
	total_light: int,
	now: int,
	world_seed: int,
	player_id: String = "",
	reserve_for_player: bool = true
) -> int:
	var day: int = utc_day(now)
	award_steps(fest, week, total_light)
	fest["today"] = day
	var player_done: bool = player_id.is_empty() or has_placed_on_day(fest["items"], player_id, day)
	fest["placed_today"] = not player_id.is_empty() and player_done
	if member_indices.is_empty():
		return 0
	var sorted: Array = member_indices.duplicate()
	sorted.sort()
	var placed: int = 0
	var reserve: int = 1 if (reserve_for_player and not player_done) else 0
	for raw_idx: Variant in sorted:
		var idx: int = int(raw_idx)
		if idx < 0 or idx >= names.size():
			continue
		if int(fest["sites"]) <= reserve:
			break
		var author: String = "volk%d" % idx
		if has_placed_on_day(fest["items"], author, day):
			continue
		var h: int = absi(hash([world_seed, day, idx, "fest"]))
		var kind: String = KINDS[h % KINDS.size()]
		var tint: String = PALETTE[(h / 7) % PALETTE.size()]
		var dir: Vector3 = pick_spot(fest["items"], h)
		if place_item(fest, author, str(names[idx]), kind, dir, {}, tint, now):
			placed += 1
	fest["last_day"] = maxi(int(fest.get("last_day", 0)), day)
	return placed
