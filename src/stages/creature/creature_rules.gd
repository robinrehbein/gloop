class_name CreatureRules
extends RefCounted

## Rules of the creature stage. The brain grows through five levels. Doing the same thing again
## teaches less, every level ends with a dream at the home nest, and the last one asks for an alpha.

const LEVELS: int = 5
const LEVEL_SHARE: float = 0.2
const DREAMS: int = 4
## Where the brain waits until an alpha is befriended or beaten in the last level.
const PROOF_CAP: float = 0.97

## What a first experience of its kind is worth within a level.
const LESSONS: Dictionary = {
	"friend": 0.065,
	"hunt": 0.065,
	"duel": 0.040,
	"fossil": 0.030,
	"wonder": 0.050,
	"biome": 0.015,
	"dance": 0.030,
}
const SPECIAL_LESSON: float = 1.4
const GIANT_LESSON: float = 2.0
const DANCE_HEART: float = 0.008

const _FRESH: Array[float] = [1.0, 0.75, 0.55, 0.40]
const _DREAM_DNA: Array[int] = [60, 110, 165, 230]
const _RIVAL_HP: Array[float] = [1.15, 1.7, 2.5, 3.5, 4.6]
const _RIVAL_DMG: Array[float] = [1.0, 1.3, 1.65, 2.05, 2.5]
const _SONG_GAIN: Array[float] = [1.0, 0.8, 0.64, 0.52, 0.44]

const INSTINCTS: Dictionary = {
	"nose": {"name": "Feine Nase", "text": "Du witterst 40 % weiter", "icon": "search"},
	"legs": {"name": "Schnelle Läufe", "text": "10 % schneller", "icon": "boost"},
	"voice": {"name": "Warme Stimme", "text": "Singen wirkt 25 % stärker", "icon": "sing"},
	"jaws": {"name": "Kräftiger Biss", "text": "20 % mehr Schaden", "icon": "bite"},
	"hide": {"name": "Dickes Fell", "text": "25 % mehr Leben", "icon": "shield"},
	"belly": {"name": "Genügsamer Bauch", "text": "Hunger kommt 40 % langsamer", "icon": "leaf"},
	"pack": {"name": "Treues Rudel", "text": "Dein Rudel beißt 60 % stärker", "icon": "tribe"},
	"calm": {"name": "Ruhiges Herz", "text": "Treffer schaden dir 20 % weniger", "icon": "charm"},
}

const DREAM_PAIRS: Array[Array] = [
	["nose", "legs"],
	["voice", "jaws"],
	["hide", "belly"],
	["pack", "calm"],
]


## 0 to 4. The level only rises after the dream that ends the one before.
static func level(dreams_held: int) -> int:
	return clampi(dreams_held, 0, LEVELS - 1)


## The brain cannot grow past this before the next dream or the proof with an alpha.
static func brain_cap(dreams_held: int, proof: bool) -> float:
	if dreams_held < DREAMS:
		return LEVEL_SHARE * float(clampi(dreams_held, 0, DREAMS) + 1)
	return 1.0 if proof else PROOF_CAP


static func dream_due(brain: float, dreams_held: int) -> bool:
	return dreams_held < DREAMS and brain >= brain_cap(dreams_held, false) - 0.0005


static func dream_cost(dreams_held: int) -> int:
	return _DREAM_DNA[clampi(dreams_held, 0, _DREAM_DNA.size() - 1)]


## Dreams that count as held in a save from before there were any.
static func dreams_owed(brain: float) -> int:
	return clampi(floori(brain / LEVEL_SHARE + 0.001), 0, DREAMS)


## times: how often this kind was already learned from in the current level.
static func lesson(kind: String, times: int, factor: float = 1.0) -> float:
	return float(LESSONS.get(kind, 0.0)) * factor * _FRESH[clampi(times, 0, _FRESH.size() - 1)]


static func rival_hp(level_idx: int) -> float:
	return _RIVAL_HP[clampi(level_idx, 0, LEVELS - 1)]


static func rival_damage(level_idx: int) -> float:
	return _RIVAL_DMG[clampi(level_idx, 0, LEVELS - 1)]


static func song_gain(level_idx: int) -> float:
	return _SONG_GAIN[clampi(level_idx, 0, LEVELS - 1)]
