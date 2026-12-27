class_name StarNames
extends RefCounted

## Made-up names for the stars. The same star is called the same in every game,
## and no two stars share a name. Swarm nests sound harsher than the rest.

const FIRST: Array[String] = ["Ve", "Lu", "Ora", "Mi", "Tha", "Su", "Pel", "Ny", "Bra", "Ilo", "Ze", "Quo", "Ma", "Fen", "Dro", "Ae"]
const MIDDLE: Array[String] = ["lo", "ri", "mu", "sha", "ne", "ba", "do", "li", "wa", "ti"]
const LAST: Array[String] = ["ra", "nis", "mo", "leth", "va", "dor", "ki", "sun", "bel", "na", "phe", "ros"]
const HARSH_FIRST: Array[String] = ["Krr", "Zak", "Gro", "Skar", "Vro", "Tchek", "Rax", "Dru", "Gnar", "Xor"]
const HARSH_LAST: Array[String] = ["ath", "ok", "gul", "zek", "irr", "mok", "tarr"]
const NUMERALS: Array[String] = ["I", "II", "III", "IV", "V", "VI"]


static func all(count: int, swarm: Callable) -> Array[String]:
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = 7741
	var out: Array[String] = []
	for i: int in range(count):
		var name: String = ""
		while name.is_empty() or out.has(name):
			if swarm.call(i):
				name = _one(HARSH_FIRST, dice) + _one(HARSH_LAST, dice)
			else:
				name = _one(FIRST, dice) + (_one(MIDDLE, dice) if dice.randf() < 0.55 else "") + _one(LAST, dice)
		out.append(name)
	return out


static func planet(star: String, place: int) -> String:
	return "%s %s" % [star, NUMERALS[clampi(place, 0, NUMERALS.size() - 1)]]


## Saves from before carried a bare number such as "Planet-28-1".
static func is_number(name: String) -> bool:
	return name.begins_with("Planet-")


static func _one(from: Array[String], dice: RandomNumberGenerator) -> String:
	return from[dice.randi_range(0, from.size() - 1)]
