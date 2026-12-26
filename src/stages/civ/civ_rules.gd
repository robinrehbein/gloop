class_name CivRules
extends RefCounted

## Rules of the civilisation stage: rising city defences, unit pricing, openness
## triangle, world councils, raids and launch price so uniting the planet forms a rising arc.

const INCOME_SCALE: float = 0.25
const PACT_INCOME: float = 6.0
const ALLY_INCOME: float = 9.0
const CONVOY_PAY: int = 120
const UNIT_DAMAGE: float = 48.0
const REPAIR_DELAY: float = 20.0
const RIVAL_REPAIR: float = 1.5
const PACT_TRADE_CAP: float = 40.0
const PACT_TRADE_STEP: float = 1.5
const BORDER_RAID_FROM: int = 2
const POWER_DAMAGE: float = 260.0
const POWER_TRADE: float = 18.0
const POWER_FAITH: float = 20.0
const LAUNCH_COST: int = 8000
const COUNCILS: int = 4

const _WALL_FACTOR: Array[float] = [1.2, 1.7, 2.3, 3.0, 3.6, 4.4]
const _TRADE_GAIN: Array[float] = [30.0, 22.0, 17.0, 13.0, 10.0, 8.0]
const _FAITH_GAIN: Array[float] = [32.0, 23.0, 18.0, 14.0, 11.0, 9.0]
const _FRIEND_SECONDS: Array[float] = [40.0, 50.0, 60.0, 70.0, 80.0, 90.0]
const _RAID_DAMAGE: Array[float] = [50.0, 58.0, 68.0, 80.0, 92.0, 105.0]
const _RAID_PAUSE: Array[float] = [34.0, 32.0, 30.0, 28.0, 26.0, 24.0]
const _BORDER_RAID_PAUSE: Array[float] = [80.0, 80.0, 75.0, 65.0, 55.0, 48.0]
const _EXTRA_TURRETS: Array[int] = [0, 0, 1, 1, 2, 2]
const _COUNCIL_COST: Array[int] = [1500, 2800, 4500, 6500]
const _COUNCIL_HAPPINESS: Array[float] = [0.60, 0.66, 0.72, 0.78]

const LAWS: Dictionary = {
	"roads": {"name": "Gute Straßen", "text": "Einheiten 25 % schneller"},
	"stores": {"name": "Volle Speicher", "text": "12 % mehr Einkommen"},
	"blades": {"name": "Scharfe Klingen", "text": "20 % mehr Schaden"},
	"markets": {"name": "Offene Märkte", "text": "Handel und Glaube 20 % stärker"},
	"walls": {"name": "Dicke Mauern", "text": "eigene Städte 40 % mehr Abwehr"},
	"envoys": {"name": "Kluge Boten", "text": "Geschenke 50 % stärker"},
	"yards": {"name": "Große Werften", "text": "Einheiten 20 % günstiger"},
	"festivals": {"name": "Volksfeste", "text": "+10 % Glück"},
}

const LAW_PAIRS: Array[Array] = [
	["roads", "stores"],
	["blades", "markets"],
	["walls", "envoys"],
	["yards", "festivals"],
]


static func wall_factor(won: int) -> float:
	return _WALL_FACTOR[clampi(won, 0, _WALL_FACTOR.size() - 1)]


static func trade_gain(won: int) -> float:
	return _TRADE_GAIN[clampi(won, 0, _TRADE_GAIN.size() - 1)]


static func faith_gain(won: int) -> float:
	return _FAITH_GAIN[clampi(won, 0, _FAITH_GAIN.size() - 1)]


static func unit_cost(base: int, won: int) -> int:
	var safe_base: int = clampi(base, 0, 1000000)
	var safe_won: int = clampi(won, 0, 6)
	return int(round(float(safe_base) * (1.0 + 0.2 * float(safe_won)) / 10.0)) * 10


static func fleet_limit(owned: int) -> int:
	var safe_owned: int = clampi(owned, 0, 100)
	return 2 + floori(float(safe_owned) * 0.5)


static func openness(style: String, approach: String) -> float:
	var s: String = style.strip_edges().to_lower()
	var a: String = approach.strip_edges().to_lower()
	if s == "military":
		if a == "religious":
			return 1.35
		if a == "military":
			return 0.75
	elif s == "economic":
		if a == "military":
			return 1.35
		if a == "economic":
			return 0.75
	elif s == "religious":
		if a == "economic":
			return 1.35
		if a == "religious":
			return 0.75
	return 1.0


static func best_approach(style: String) -> String:
	match style.strip_edges().to_lower():
		"military":
			return "religious"
		"economic":
			return "military"
		"religious":
			return "economic"
		_:
			return ""


static func gift_cost(given: int) -> int:
	return 300 + 200 * clampi(given, 0, 1000)


static func friend_seconds(won: int) -> float:
	return _FRIEND_SECONDS[clampi(won, 0, _FRIEND_SECONDS.size() - 1)]


static func raid_damage(won: int) -> float:
	return _RAID_DAMAGE[clampi(won, 0, _RAID_DAMAGE.size() - 1)]


static func raid_pause(won: int) -> float:
	return _RAID_PAUSE[clampi(won, 0, _RAID_PAUSE.size() - 1)]


static func border_raid_pause(won: int) -> float:
	return _BORDER_RAID_PAUSE[clampi(won, 0, _BORDER_RAID_PAUSE.size() - 1)]


static func extra_turrets(won: int) -> int:
	return _EXTRA_TURRETS[clampi(won, 0, _EXTRA_TURRETS.size() - 1)]


static func council_cost(held: int) -> int:
	return _COUNCIL_COST[clampi(held, 0, _COUNCIL_COST.size() - 1)]


static func council_happiness(held: int) -> float:
	return _COUNCIL_HAPPINESS[clampi(held, 0, _COUNCIL_HAPPINESS.size() - 1)]


static func council_due(won: int, held: int) -> bool:
	return clampi(held, 0, COUNCILS) < mini(clampi(won, 0, 6), COUNCILS)
