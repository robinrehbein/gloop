class_name TribalRules
extends RefCounted

## Rules of the tribal stage: scaling rival strength, concert gates, food costs,
## fire feasts, raids and grove depletion so all five unions form a rising arc.

const CHEER_WITHOUT_INSTRUMENTS: float = 60.0
const CHEER_BY_HUM: float = 50.0
const CHEER_BY_GIFTS: float = 45.0
const FEASTS: int = 4
const HALL_COST: int = 350
const GROVE_LOADS: int = 8
const GROVE_REGROW: float = 14.0
## A long way home is cut short after this many seconds.
const CARRY_TIME: float = 4.0

const _VILLAGE_HP: Array[float] = [600.0, 1100.0, 1900.0, 2900.0, 4200.0]
const _VILLAGE_STRIKE: Array[float] = [16.0, 26.0, 38.0, 52.0, 68.0]
const _CHEER_FACTOR: Array[float] = [0.40, 0.28, 0.21, 0.16, 0.13]
const _INSTRUMENTS_NEEDED: Array[int] = [0, 1, 2, 3, 3]
const _GIFT_CHEER: Array[float] = [18.0, 12.0, 8.0, 4.0]
const _FEAST_COST: Array[int] = [60, 120, 190, 270]
const _FEAST_MEMBERS: Array[int] = [6, 8, 10, 12]
const _RAID_PARTY: Array[int] = [2, 2, 3, 4, 5]
const _RAIDER_HP: Array[float] = [65.0, 75.0, 90.0, 105.0, 120.0]
const _RAID_THEFT: Array[int] = [6, 7, 9, 11, 14]
const _RAID_PAUSE: Array[Vector2] = [
	Vector2(45.0, 65.0),
	Vector2(42.0, 61.0),
	Vector2(40.0, 57.0),
	Vector2(37.0, 53.0),
	Vector2(35.0, 50.0),
]

const TALENTS: Dictionary = {
	"swift": {"name": "Flinke Füße", "text": "12 % schneller"},
	"baskets": {"name": "Volle Körbe", "text": "+2 Nahrung pro Gang"},
	"voice": {"name": "Weite Stimme", "text": "20 % mehr Jubel"},
	"arms": {"name": "Starke Arme", "text": "20 % mehr Schaden"},
	"herders": {"name": "Gute Hirten", "text": "+3 Nahrung pro Ei"},
	"hide": {"name": "Dicke Haut", "text": "+30 Leben"},
	"gifts": {"name": "Kluge Gaben", "text": "Gaben wirken 50 % stärker"},
	"watch": {"name": "Wache Augen", "text": "Plünderer stehlen die Hälfte"},
}

const FEAST_PAIRS: Array[Array] = [
	["swift", "baskets"],
	["voice", "arms"],
	["herders", "hide"],
	["gifts", "watch"],
]


static func village_hp(united: int) -> float:
	return _VILLAGE_HP[clampi(united, 0, _VILLAGE_HP.size() - 1)]


static func village_strike(united: int) -> float:
	return _VILLAGE_STRIKE[clampi(united, 0, _VILLAGE_STRIKE.size() - 1)]


static func cheer_factor(united: int) -> float:
	return _CHEER_FACTOR[clampi(united, 0, _CHEER_FACTOR.size() - 1)]


static func instruments_needed(united: int) -> int:
	return _INSTRUMENTS_NEEDED[clampi(united, 0, _INSTRUMENTS_NEEDED.size() - 1)]


static func gift_cost(given: int) -> int:
	return 10 + 5 * clampi(given, 0, 1000)


static func gift_cheer(given: int) -> float:
	return _GIFT_CHEER[clampi(given, 0, _GIFT_CHEER.size() - 1)]


static func member_cost(members: int) -> int:
	return 12 + 4 * clampi(members, 0, 1000)


static func feast_cost(held: int) -> int:
	return _FEAST_COST[clampi(held, 0, _FEAST_COST.size() - 1)]


static func feast_members(held: int) -> int:
	return _FEAST_MEMBERS[clampi(held, 0, _FEAST_MEMBERS.size() - 1)]


static func feast_due(united: int, held: int) -> bool:
	return clampi(held, 0, FEASTS) < mini(clampi(united, 0, 5), FEASTS)


static func raid_party(united: int) -> int:
	return _RAID_PARTY[clampi(united, 0, _RAID_PARTY.size() - 1)]


static func raider_hp(united: int) -> float:
	return _RAIDER_HP[clampi(united, 0, _RAIDER_HP.size() - 1)]


static func raid_theft(united: int) -> int:
	return _RAID_THEFT[clampi(united, 0, _RAID_THEFT.size() - 1)]


static func raid_pause(united: int) -> Vector2:
	return _RAID_PAUSE[clampi(united, 0, _RAID_PAUSE.size() - 1)]
