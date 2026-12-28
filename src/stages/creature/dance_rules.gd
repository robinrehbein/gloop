class_name DanceRules
extends RefCounted

## A dance has three rounds. The host shows some steps, the guest repeats them from memory.
## A finished one is a list of [steps, 1 if the guest got them right], steps being places in KINDS.

const KINDS: Array[String] = ["sing", "dance", "charm", "pose"]
const ROUNDS: Array[int] = [2, 3, 4]


static func make(seed_val: int) -> Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	var out: Array = []
	for count: int in ROUNDS:
		var steps: Array = []
		while steps.size() < count:
			# Never the same twice in a row, that is hard to tell apart.
			var kind: int = rng.randi_range(0, KINDS.size() - 1)
			if steps.is_empty() or steps[-1] != kind:
				steps.append(kind)
		out.append(steps)
	return out


## Checks a dance from the network. Empty if anything is off.
static func clean(raw: Variant) -> Array:
	if not (raw is Array) or (raw as Array).size() != ROUNDS.size():
		return []
	var out: Array = []
	for i: int in range(ROUNDS.size()):
		var row: Variant = raw[i]
		if not (row is Array) or row.size() != 2 or not (row[0] is Array) or row[0].size() != ROUNDS[i]:
			return []
		var steps: Array = []
		for v: Variant in row[0]:
			if not (v is int or v is float) or not (float(v) >= 0.0 and float(v) < float(KINDS.size())):
				return []
			steps.append(int(v))
		if not (row[1] is int or row[1] is float):
			return []
		out.append([steps, int(is_equal_approx(float(row[1]), 1.0))])
	return out


static func hearts(rounds: Array) -> int:
	return rounds.reduce(func(sum: int, row: Array) -> int: return sum + int(row[1]), 0)


## Steps on dry ground from one place to another around trees and water. Empty if there is no way.
static func find_way(from: Vector2, to: Vector2, free: Callable) -> PackedVector2Array:
	var way: PackedVector2Array = [from]
	var at: Vector2 = from
	var side: float = 1.0
	for _i: int in range(90):
		if at.distance_to(to) < 0.8:
			way.append(to)
			return way
		var straight: float = (to - at).angle()
		var stands: bool = false
		for k: int in range(8):
			var turn: float = 0.35 * float((k + 1) / 2) * (side if k % 2 == 1 else -side)
			var next: Vector2 = at + Vector2.from_angle(straight + turn) * 0.7
			if bool(free.call(next)):
				# Stays on the side it has chosen, otherwise it would dither in front of a tree.
				if k > 0:
					side = signf(turn)
				at = next
				stands = true
				break
		if not stands:
			return []
		way.append(at)
	return []
