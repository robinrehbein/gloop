class_name DuelRules
extends RefCounted
## What happens in a duel. Knows nothing about the screen, so the network can check fights with it as well.

const MOVES: Array[String] = ["bite", "strike", "spit", "charge"]
const NAMES: Dictionary = {"bite": "Biss", "strike": "Hieb", "spit": "Spucke", "charge": "Sturm"}
const ICONS: Dictionary = {"bite": "bite", "strike": "strike", "spit": "spit", "charge": "boost"}
## Every move beats exactly one other.
const BEATS: Dictionary = {"bite": "charge", "charge": "spit", "spit": "strike", "strike": "bite"}
const WHY: Dictionary = {
	"bite": "Der Biss erwischt den Stürmer von der Seite.",
	"charge": "Der Sturm überrennt den Spucker.",
	"spit": "Die Spucke trifft, bevor der Hieb ankommt.",
	"strike": "Der Hieb hält den Beißer auf Abstand.",
}
const ROUNDS: int = 8
const TELL_TRUE: float = 0.6
## Distance of each fighter from the middle.
const ROOM: float = 2.7


static func power(stats: Dictionary, move: String) -> float:
	return 13.0 + 1.6 * clampf(float(stats.get(move, 0)), 0.0, 8.0)


static func toughness(stats: Dictionary) -> float:
	return 62.0 + 0.22 * clampf(float(stats.get("health", 60)), 40.0, 260.0)


## Share of life the target loses, in percent.
static func harm(from: Dictionary, to: Dictionary, move: String, answer: String) -> float:
	var factor: float = 1.0
	if BEATS[move] == answer:
		factor = 1.7
	elif BEATS[answer] == move:
		factor = 0.4
	return 100.0 * power(from, move) * factor / toughness(to)


## One round: [my move, their move, my life, their life] with whole percents.
static func fight_round(mine: Dictionary, theirs: Dictionary, a: String, b: String, life_a: float, life_b: float) -> Array:
	return [a, b, maxi(0, roundi(life_a - harm(theirs, mine, b, a))), maxi(0, roundi(life_b - harm(mine, theirs, a, b)))]


static func is_over(rounds: Array) -> bool:
	return not rounds.is_empty() and (rounds.size() >= ROUNDS or int(rounds[-1][2]) <= 0 or int(rounds[-1][3]) <= 0)


## 1 for a win, 0 for a draw, -1 for a defeat.
static func outcome(rounds: Array) -> int:
	return 0 if rounds.is_empty() else signi(int(rounds[-1][2]) - int(rounds[-1][3]))


## The same fight as the other one saw it.
static func flipped(rounds: Array) -> Array:
	return rounds.map(func(r: Array) -> Array: return [r[1], r[0], r[3], r[2]])


## A fight from the network, or [] if it cannot have happened like that.
static func clean_log(raw: Variant) -> Array:
	if not (raw is Array) or (raw as Array).is_empty() or (raw as Array).size() > ROUNDS:
		return []
	var out: Array = []
	var last: Array[int] = [100, 100]
	for r: Variant in raw as Array:
		if not (r is Array) or (r as Array).size() != 4 or last.min() <= 0:
			return []
		var row: Array = [str(r[0]), str(r[1]), 0, 0]
		if not MOVES.has(row[0]) or not MOVES.has(row[1]):
			return []
		for i: int in range(2):
			var life: Variant = r[2 + i]
			if not (life is float or life is int) or not is_finite(float(life)) or float(life) < 0.0 or float(life) > float(last[i]):
				return []
			last[i] = int(life)
			row[2 + i] = last[i]
		out.append(row)
	return out


## Two different moves, the ones this body is good at come up more often.
static func plan_move(stats: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var likely: String = _draw_move(stats, rng, "")
	var other: String = _draw_move(stats, rng, likely)
	return {"tell": [likely, other], "move": likely if rng.randf() < TELL_TRUE else other}


static func _draw_move(stats: Dictionary, rng: RandomNumberGenerator, without: String) -> String:
	var total: float = 0.0
	for m: String in MOVES:
		total += 0.0 if m == without else 1.5 + clampf(float(stats.get(m, 0)), 0.0, 6.0)
	var roll: float = rng.randf() * total
	for m: String in MOVES:
		if m != without:
			roll -= 1.5 + clampf(float(stats.get(m, 0)), 0.0, 6.0)
			if roll <= 0.0:
				return m
	return MOVES[0] if without != MOVES[0] else MOVES[1]


## A level, dry and open spot nearby and the direction to look from: {"at", "yaw"}.
static func find_place(around: Vector3, ground: Callable, solids: Array[Vector4], water: float) -> Dictionary:
	var best: Dictionary = {"at": around, "yaw": 0.0}
	var best_cost: float = INF
	for ring: int in range(5):
		for k: int in range(1 if ring == 0 else 8):
			var a: float = TAU * float(k) / 8.0
			var x: float = around.x + cos(a) * 3.5 * float(ring)
			var z: float = around.z + sin(a) * 3.5 * float(ring)
			var h: float = float(ground.call(x, z))
			for turn: int in range(8):
				var yaw: float = TAU * float(turn) / 8.0
				var side: Vector2 = Vector2(cos(yaw), -sin(yaw))
				var front: Vector2 = Vector2(sin(yaw), cos(yaw))
				var cost: float = 0.25 * float(ring) + maxf(0.0, water + 0.25 - h) * 12.0
				for s: float in [-ROOM - 1.0, -ROOM, -1.0, 1.0, ROOM, ROOM + 1.0]:
					var g: float = float(ground.call(x + side.x * s, z + side.y * s))
					cost += absf(g - h) * 1.2 + maxf(0.0, water + 0.15 - g) * 6.0
				for s: float in [2.5, 5.0, 7.5]:
					cost += maxf(0.0, float(ground.call(x + front.x * s, z + front.y * s)) - h - 0.5) * 3.0
				for o: Vector4 in solids:
					var to: Vector2 = Vector2(o.x - x, o.y - z)
					var ahead: float = to.dot(front)
					# The view narrows towards the eye, which stands far away on a phone held upright.
					var wide: float = ROOM + 1.4 - maxf(0.0, ahead) * 0.14
					if absf(to.dot(side)) < wide + o.z and ahead > -1.6 - o.z and ahead < 20.0:
						cost += 3.0 if ahead < 9.5 + o.z else 1.0
				if cost < best_cost:
					best_cost = cost
					best = {"at": Vector3(x, h, z), "yaw": yaw}
	return best
