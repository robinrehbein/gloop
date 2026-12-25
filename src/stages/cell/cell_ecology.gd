class_name CellEcology
extends RefCounted

## Rules of the cell phase: how much food a growth stage takes, who lives in
## which water layer and how big each rank is. A rank equals the growth level a
## player needs to eat that cell; higher ranks are dangerous.

const LEVELS: int = 5
const STEP: float = 1.0 / float(LEVELS)
## Growth points per stage. Plain food is worth one point.
const NEED: Array[float] = [24.0, 38.0, 52.0, 66.0, 80.0]
## Share of a stage after which its guardian shows up.
const GUARDIAN_AT: float = 0.6
const GUARDIAN_POINTS: float = 6.0
const EGG_POINTS: float = 2.0
## Share of a stage lost when the player is eaten. Never drops a stage.
const DEATH_LOSS: float = 0.15
## Offsets from the player's level, one entry per cell in the water.
const RANK_OFFSETS: Array[int] = [-1, -1, -1, -1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 2, 2]
const PODS: Array[Array] = [
	["cell_fin", "cell_proboscis"],
	["cell_poison", "cell_siphon"],
	["cell_electric", "cell_armor_shell"],
	["cell_jet", "cell_biolum_lure"],
	["cell_pincer_mouth"],
]


static func level_for(progress: float) -> int:
	return clampi(1 + int(progress * float(LEVELS) + 0.0005), 1, LEVELS)


static func floor_of(level: int) -> float:
	return float(clampi(level, 1, LEVELS) - 1) * STEP


static func stage_share(progress: float) -> float:
	return clampf((progress - floor_of(level_for(progress))) / STEP, 0.0, 1.0)


## New progress after eating. Without a beaten guardian it stops just short of
## the next stage; surplus never spills over.
static func grow(progress: float, points: float, guardians_beaten: int) -> float:
	if progress >= 1.0:
		return 1.0
	var level: int = level_for(progress)
	var top: float = float(level) * STEP
	if guardians_beaten < level:
		top -= 0.002
	return maxf(progress, minf(top, progress + maxf(0.0, points) / NEED[level - 1] * STEP))


static func after_death(progress: float) -> float:
	if progress >= 1.0:
		return progress
	return maxf(floor_of(level_for(progress)), progress - DEATH_LOSS * STEP)


static func guardian_due(progress: float, guardians_beaten: int) -> bool:
	return progress >= 1.0 or (guardians_beaten < level_for(progress) and stage_share(progress) >= GUARDIAN_AT - 0.0001)


static func player_scale(level: int) -> float:
	return 0.82 * pow(1.36, float(level - 1))


static func cell_scale(rank: int) -> float:
	return player_scale(rank) * 0.86


static func camera_height(level: int) -> float:
	return 11.2 * pow(1.23, float(level - 1))


## Distances and speeds stretch with the player so every stage plays alike.
static func reach(level: int) -> float:
	return 1.0 + 0.15 * float(level - 1)


static func rank_for_slot(slot: int, level: int) -> int:
	return maxi(1, level + RANK_OFFSETS[posmod(slot, RANK_OFFSETS.size())])


## A mouth made for plants gets little out of prey.
static func prey_points(rank: int, level: int, player_diet: String) -> float:
	var worth: float = 2.0 if rank >= level else 1.0
	return worth * (0.4 if player_diet == "herbivore" else 1.0)


static func cell_hp(rank: int) -> float:
	return 45.0 + 25.0 * float(rank)


static func diet_for(rank: int, level: int, roll: float) -> String:
	if rank > level:
		return "carnivore" if roll < 0.55 else ("omnivore" if roll < 0.75 else "herbivore")
	if rank == level:
		return "herbivore" if roll < 0.5 else ("omnivore" if roll < 0.8 else "carnivore")
	return "herbivore" if roll < 0.8 else "omnivore"


## Parts of this and earlier stages that are still missing.
static func missing_pods(level: int, unlocked: Array) -> Array[String]:
	var out: Array[String] = []
	for i: int in range(clampi(level, 1, LEVELS) - 1, -1, -1):
		for part_v: Variant in PODS[i]:
			if not unlocked.has(part_v):
				out.append(str(part_v))
	return out
