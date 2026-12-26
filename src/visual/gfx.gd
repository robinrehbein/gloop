class_name Gfx
extends RefCounted

## Graphics choices as plain numbers that every builder can read. The Graphics autoload loads,
## saves and applies them.

const LEVELS: Array[Dictionary] = [
	{"name": "Niedrig", "scale": 0.55, "aa": 0, "shadows": 0, "grass": 0, "view": 0, "glow": 0},
	{"name": "Mittel", "scale": 0.70, "aa": 1, "shadows": 1, "grass": 1, "view": 1, "glow": 1},
	{"name": "Hoch", "scale": 0.85, "aa": 1, "shadows": 2, "grass": 2, "view": 2, "glow": 1},
	{"name": "Ultra", "scale": 1.0, "aa": 2, "shadows": 2, "grass": 3, "view": 3, "glow": 1},
]
const KEYS: Array[String] = ["scale", "aa", "shadows", "grass", "view", "glow"]
const GRASS: Array[float] = [0.45, 0.72, 1.0, 1.35]
const VIEW: Array[float] = [0.55, 0.78, 1.0, 1.35]

## -1 picks and adjusts by itself.
static var level: int = -1
static var fps: int = 60
static var show_fps: bool = false
static var now: Dictionary = LEVELS[2].duplicate()


## Reach of the grass and of everything that grows, as a share of the normal one.
static func grass() -> float:
	return GRASS[clampi(int(now["grass"]), 0, 3)]


static func view() -> float:
	return VIEW[clampi(int(now["view"]), 0, 3)]


## Bent blades near the camera cost most of the meadow's triangles.
static func fine_grass() -> bool:
	return int(now["grass"]) > 0


static func tune_sun(sun: DirectionalLight3D) -> void:
	var s: int = int(now["shadows"])
	sun.shadow_enabled = s > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if s < 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [0.0, 48.0, 90.0][clampi(s, 0, 2)]
