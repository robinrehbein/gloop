class_name LifeHold
extends RefCounted

## What stands in the hold for life, one letter each so that a save can keep it as a short text:
## 0, 1 and 2 are the sorts of animals, p is a seedling and d a drop of tiny life.

const SEEDLING: String = "p"
const DROP: String = "d"
const ONE: Array[String] = ["Ein kleiner Pflanzenfresser", "Ein großer Pflanzenfresser", "Ein Fleischfresser"]
const TWO: Array[String] = ["Zwei kleine Pflanzenfresser", "Zwei große Pflanzenfresser", "Zwei Fleischfresser"]
const HERD: Array[String] = ["kleinen Pflanzenfressern", "großen Pflanzenfressern", "Fleischfressern"]


## Older saves only know how many there are: whatever has no letter is a drop.
static func fit(hold: String, count: int) -> String:
	var out: String = ""
	for one: String in hold:
		if one in "012pd":
			out += one
	return out.left(maxi(0, count)).rpad(maxi(0, count), DROP)


## Which letter suits a free place on the planet, given as [group, kind].
static func wanted(slot: Array) -> String:
	if slot.is_empty():
		return ""
	return SEEDLING if slot[0] == "flora" else str(LifeBoard.ANIMALS.find(slot[1]))


## Where the best one for this place stands: the right sort, else a drop that can become anything, else the last.
static func pick(hold: String, want: String) -> int:
	for letter: String in [want, DROP]:
		var at: int = hold.find(letter) if not letter.is_empty() else -1
		if at >= 0:
			return at
	return hold.length() - 1
