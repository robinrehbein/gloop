class_name TraceRules
extends RefCounted

## The last minute of a way through a phase, as others will walk or swim it later.
## A track is a flat list of whole tenths, x and z in turn, one place every STEP seconds.
## Calls are [place in the track, kind].

const STEP: float = 0.5
const MIN_PLACES: int = 30
const MAX_PLACES: int = 120
const MAX_CALLS: int = 12
## Tenths between two places, and how far out a place may lie.
const MAX_LEAP: float = 260.0
const FAR: float = 20000.0
const MIN_LENGTH: float = 20.0
const CALLS: Array[String] = ["sing", "dance", "charm", "pose"]


static func clean(track_v: Variant, calls_v: Variant) -> Dictionary:
	if not (track_v is Array) or (track_v as Array).size() % 2 != 0:
		return {}
	var raw: Array = track_v
	var count: int = raw.size() / 2
	if count < MIN_PLACES or count > MAX_PLACES:
		return {}
	var track: Array[int] = []
	for v: Variant in raw:
		if not (v is int or v is float) or not (absf(float(v)) <= FAR):
			return {}
		track.append(int(v))
	for i: int in range(1, count):
		if place(track, i).distance_to(place(track, i - 1)) * 10.0 > MAX_LEAP + 1.0:
			return {}
	var calls: Array = []
	for c: Variant in (calls_v if calls_v is Array else []):
		if c is Array and c.size() == 2 and (c[0] is int or c[0] is float) and (c[1] is int or c[1] is float) and calls.size() < MAX_CALLS:
			if float(c[0]) >= 0.0 and float(c[0]) < float(count) and float(c[1]) >= 0.0 and float(c[1]) < float(CALLS.size()):
				calls.append([int(c[0]), int(c[1])])
	return {"track": track, "calls": calls}


static func place(track: Array, i: int) -> Vector2:
	return Vector2(float(track[i * 2]), float(track[i * 2 + 1])) * 0.1


static func seconds(track: Array) -> float:
	return float(track.size() / 2 - 1) * STEP


static func place_at(track: Array, t: float) -> Vector2:
	var last: int = track.size() / 2 - 1
	var i: int = clampi(int(t / STEP), 0, last - 1)
	return place(track, i).cubic_interpolate(place(track, i + 1), place(track, maxi(0, i - 1)), place(track, mini(last, i + 2)), clampf(t / STEP - float(i), 0.0, 1.0))


static func length(track: Array) -> float:
	var sum: float = 0.0
	for i: int in range(1, track.size() / 2):
		sum += place(track, i).distance_to(place(track, i - 1))
	return sum


## A stroll for playing alone. Free says whether somebody can stand at a place. Empty if there is no room.
static func stroll(from: Vector2, pace: float, free: Callable, seed_val: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var at: Vector2 = from
	var heading: float = rng.randf() * TAU
	var track: Array[int] = [roundi(at.x * 10.0), roundi(at.y * 10.0)]
	var calls: Array = []
	var bend: float = 0.0
	while track.size() < 90 * 2:
		bend = clampf(bend + rng.randf_range(-0.12, 0.12), -0.28, 0.28)
		var stands: bool = false
		# Turns away from water and trees, a little more with every try.
		for k: int in range(9):
			var turn: float = heading + bend + 0.4 * float((k + 1) / 2) * (1.0 if k % 2 == 0 else -1.0)
			var to: Vector2 = at + Vector2.from_angle(turn) * pace * STEP
			if bool(free.call(to)) and bool(free.call(at.lerp(to, 0.5))):
				at = to
				heading = turn
				stands = true
				break
		if not stands:
			break
		track.append_array([roundi(at.x * 10.0), roundi(at.y * 10.0)])
		if rng.randf() < 0.05 and calls.size() < 4:
			calls.append([track.size() / 2 - 1, rng.randi() % CALLS.size()])
	return clean(track, calls)
