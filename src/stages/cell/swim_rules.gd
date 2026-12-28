class_name SwimRules
extends RefCounted

## The swim races of the cell phase: one course for every kind of water. Places on a course are
## stored in units that stretch with the cell, so a time counts the same at every size.
## A track is a flat list of whole tenths, x and z in turn, one place every STEP seconds.

const STEP: float = 0.25
const MIN_TIME: int = 5000 # milliseconds
const MAX_TIME: int = 90000
const GATE: float = 3.1
const HURDLE: float = 0.95
## Tenths a cell may cover between two places of a track.
const MAX_LEAP: int = 220
const MAX_BOOK_BYTES: int = 262144
const BOTS: Array[float] = [11.4, 9.8, 8.2]
const REWARD: Array[int] = [30, 18, 10, 5]
## Gates, radius, strength and number of the waves in the ring.
const SHAPES: Array[Array] = [
	[12, 39.0, 0.14, 2.0], [20, 38.0, 0.22, 5.0], [15, 39.0, 0.34, 3.0], [16, 38.0, 0.0, 0.0], [16, 33.0, 0.24, 4.0],
]

static var book_path: String = "user://swims.json"


## Where the starting line of a water lies in the world, in the patch next to the first one.
static func start_of(water: int) -> Vector3:
	if water == CellRegions.Kind.OPEN:
		return Vector3(15.0, 0.0, -13.0)
	for key: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if CellRegions._kind_of(key.x, key.y) == water:
			var site: Vector2 = CellRegions._site(key.x, key.y)
			return Vector3(site.x, 0.0, site.y)
	return Vector3.ZERO


## The gates in the order they are swum, seen from the start. The last one is the start again.
static func gates(water: int) -> PackedVector2Array:
	var shape: Array = SHAPES[clampi(water, 0, SHAPES.size() - 1)]
	var count: int = shape[0]
	var raw: PackedVector2Array = PackedVector2Array()
	for i: int in range(count):
		var a: float = TAU * float(i) / float(count)
		if water == CellRegions.Kind.VENTS:
			# A figure of eight.
			raw.append(Vector2(cos(a), sin(a * 2.0) * 0.72) * float(shape[1]))
		else:
			raw.append(Vector2(cos(a), sin(a)) * float(shape[1]) * (1.0 + float(shape[2]) * sin(a * float(shape[3]) + 0.6)))
	# The course lies towards the middle of the world, so it never leaves the warm water.
	var start: Vector3 = start_of(water)
	var turn: float = Vector2(-start.x, -start.z).angle() - PI
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in range(1, count + 1):
		out.append((raw[i % count] - raw[0]).rotated(turn))
	return out


## Something to swim around on every third leg.
static func hurdles(water: int) -> PackedVector2Array:
	var g: PackedVector2Array = gates(water)
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in range(1, g.size() - 1, 3):
		out.append(g[i - 1].lerp(g[i], 0.5))
	return out


## The good way around: all gates, and beside the hurdles.
static func way(water: int) -> PackedVector2Array:
	var g: PackedVector2Array = gates(water)
	var out: PackedVector2Array = PackedVector2Array([Vector2.ZERO])
	for i: int in range(g.size()):
		if i % 3 == 1 and i < g.size() - 1:
			var leg: Vector2 = g[i] - g[i - 1]
			out.append(g[i - 1] + leg * 0.5 + leg.normalized().orthogonal() * (HURDLE + 1.5))
		out.append(g[i])
	return out


static func way_length(water: int) -> float:
	var w: PackedVector2Array = way(water)
	var sum: float = 0.0
	for i: int in range(1, w.size()):
		sum += w[i].distance_to(w[i - 1])
	return sum


static func places_in(time: int) -> int:
	return int(ceilf(float(time) / 1000.0 / STEP - 0.0001)) + 1


## Where a stored swimmer is at a moment.
static func place_at(run: Dictionary, seconds: float) -> Vector2:
	var track: Array = run["track"]
	var last: int = track.size() / 2 - 1
	var total: float = float(run["time"]) / 1000.0
	if seconds >= total:
		return _place(track, last)
	var i: int = clampi(int(seconds / STEP), 0, last - 1)
	# The last piece is shorter than the others.
	var span: float = STEP if i < last - 1 else maxf(0.001, total - float(i) * STEP)
	return _place(track, i).cubic_interpolate(_place(track, i + 1), _place(track, maxi(0, i - 1)), _place(track, mini(last, i + 2)), clampf((seconds - float(i) * STEP) / span, 0.0, 1.0))


static func _place(track: Array, i: int) -> Vector2:
	return Vector2(float(track[i * 2]), float(track[i * 2 + 1])) * 0.1


static func passes(from: Vector2, to: Vector2, gate: Vector2, radius: float) -> bool:
	return Geometry2D.get_closest_point_to_segment(gate, from, to).distance_to(gate) <= radius


## Checks a run from a savegame or the network. Empty unless it swims the whole course.
static func clean_run(water: int, time_v: Variant, track_v: Variant) -> Dictionary:
	if not (time_v is int or time_v is float) or not is_finite(float(time_v)) or not (track_v is Array):
		return {}
	var time: int = int(time_v)
	var raw: Array = track_v
	if time < MIN_TIME or time > MAX_TIME or raw.size() != places_in(time) * 2:
		return {}
	var track: Array[int] = []
	for v: Variant in raw:
		if not (v is int or v is float) or not (absf(float(v)) < 2000.0):
			return {}
		track.append(int(v))
	var g: PackedVector2Array = gates(water)
	var next: int = 0
	if _place(track, 0).length() > GATE:
		return {}
	for i: int in range(1, track.size() / 2):
		var a: Vector2 = _place(track, i - 1)
		var b: Vector2 = _place(track, i)
		if a.distance_to(b) * 10.0 > float(MAX_LEAP) + 1.0:
			return {}
		# Two gates can lie within one step. The straight line cuts corners a little.
		while next < g.size() and passes(a, b, g[next], GATE + 0.6):
			next += 1
	return {"time": time, "track": track} if next == g.size() else {}


## Swimmers for playing alone. They steer like a player: a wish, water that gives way, wide turns.
static func bot_run(water: int, pace: float, seed_val: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val * 31 + water
	var w: PackedVector2Array = way(water)
	var at: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var goal: int = 1
	var aim: Vector2 = w[1]
	var track: Array[int] = [0, 0]
	var dt: float = 0.05
	var ticks: int = 0
	var mood: float = rng.randf() * TAU
	while goal < w.size() and ticks < 1700:
		ticks += 1
		var speed: float = pace * (1.0 + 0.09 * sin(float(ticks) * dt * 0.9 + mood))
		vel = vel.lerp((aim - at).normalized() * speed, 1.0 - exp(-dt * 7.5))
		var before: Vector2 = at
		at += vel * dt
		if passes(before, at, w[goal], 1.5):
			goal += 1
			if goal < w.size():
				aim = w[goal] + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * 0.6
		if ticks % 5 == 0 or goal >= w.size():
			track.append_array([roundi(at.x * 10.0), roundi(at.y * 10.0)])
	return {"time": ticks * 50, "track": track}


## The savegame cuts long lists, so a track is stored in rows.
static func to_rows(track: Array) -> Array:
	var rows: Array = []
	for i: int in range(0, track.size(), 40):
		rows.append(track.slice(i, i + 40))
	return rows


static func from_rows(rows: Variant) -> Array:
	var out: Array = []
	if rows is Array:
		for row: Variant in rows:
			if row is Array:
				out.append_array(row)
	return out


static func clock(time: int) -> String:
	return "%d:%02d,%d" % [time / 60000, time / 1000 % 60, time / 100 % 10]


## Validates a dictionary of runs keyed by water (as string or int). Ignores foreign or broken entries.
static func clean_book(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var data: Dictionary = raw as Dictionary
	for water: int in range(SHAPES.size()):
		for key: Variant in [str(water), water]:
			var saved: Variant = data.get(key)
			if not (saved is Dictionary):
				continue
			var track_v: Variant = (saved as Dictionary).get("track")
			var flat: Variant = from_rows(track_v) if (track_v is Array and not (track_v as Array).is_empty() and (track_v as Array)[0] is Array) else track_v
			var run: Dictionary = clean_run(water, (saved as Dictionary).get("time"), flat)
			if not run.is_empty() and (not out.has(water) or int(run["time"]) < int((out[water] as Dictionary)["time"])):
				out[water] = run
	return out


## Reads the device book of best swim times. Damaged or foreign content returns only valid runs.
static func open_book() -> Dictionary:
	var path: String = book_path.strip_edges()
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var size: int = file.get_length()
	if size <= 0 or size > MAX_BOOK_BYTES:
		file.close()
		return {}
	var text: String = file.get_as_text()
	var read_err: Error = file.get_error()
	file.close()
	if read_err != OK and read_err != ERR_FILE_EOF:
		return {}
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK:
		return {}
	return clean_book(parser.data)


## Merges valid runs into the device book without ever replacing a better time with a worse one.
static func merge_book(runs: Dictionary) -> Dictionary:
	var merged: Dictionary = open_book()
	var incoming: Dictionary = clean_book(runs)
	var changed: bool = false
	for water: int in incoming:
		var run: Dictionary = incoming[water]
		if not merged.has(water) or int(run["time"]) < int((merged[water] as Dictionary)["time"]):
			merged[water] = run
			changed = true
	if changed:
		_write_book(merged)
	return merged


## Saves a single run if it beats the stored best time for that water.
static func note_best(water: int, run: Dictionary) -> bool:
	if water < 0 or water >= SHAPES.size():
		return false
	var clean: Dictionary = clean_run(water, run.get("time"), run.get("track"))
	if clean.is_empty():
		return false
	var merged: Dictionary = open_book()
	if merged.has(water) and int((merged[water] as Dictionary)["time"]) <= int(clean["time"]):
		return false
	merged[water] = clean
	return _write_book(merged)


## Merges with existing times on disk and writes the book safely.
static func save_book(runs: Dictionary) -> bool:
	var merged: Dictionary = open_book()
	var incoming: Dictionary = clean_book(runs)
	for water: int in incoming:
		var run: Dictionary = incoming[water]
		if not merged.has(water) or int(run["time"]) < int((merged[water] as Dictionary)["time"]):
			merged[water] = run
	return _write_book(merged)


static func _write_book(runs: Dictionary) -> bool:
	var path: String = book_path.strip_edges()
	if path.is_empty():
		return false
	var payload: Dictionary = {}
	for water: int in range(SHAPES.size()):
		if runs.has(water):
			var run: Dictionary = runs[water]
			payload[str(water)] = {"time": int(run["time"]), "track": run["track"]}
	var text: String = JSON.stringify(payload)
	var expected: int = text.to_utf8_buffer().size()
	if expected <= 0 or expected > MAX_BOOK_BYTES:
		return false
	var dir: String = path.get_base_dir()
	if not dir.is_empty() and dir != "user://" and dir != "res://":
		DirAccess.make_dir_recursive_absolute(dir)
	var tmp: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	var write_err: Error = file.get_error()
	file.flush()
	var flush_err: Error = file.get_error()
	var written: int = file.get_length()
	file.close()
	if write_err != OK or flush_err != OK or written < expected:
		DirAccess.remove_absolute(tmp)
		return false
	var verify: JSON = JSON.new()
	if verify.parse(FileAccess.get_file_as_string(tmp)) != OK or not (verify.data is Dictionary):
		DirAccess.remove_absolute(tmp)
		return false
	var rename_err: Error = DirAccess.rename_absolute(tmp, path)
	if rename_err != OK:
		if FileAccess.file_exists(path):
			var bak: String = path + ".bak"
			DirAccess.copy_absolute(path, bak)
			if DirAccess.remove_absolute(path) == OK:
				rename_err = DirAccess.rename_absolute(tmp, path)
				if rename_err != OK and FileAccess.file_exists(bak):
					DirAccess.copy_absolute(bak, path)
			if FileAccess.file_exists(bak):
				DirAccess.remove_absolute(bak)
		if rename_err != OK:
			if FileAccess.file_exists(tmp):
				DirAccess.remove_absolute(tmp)
			return false
	return true
