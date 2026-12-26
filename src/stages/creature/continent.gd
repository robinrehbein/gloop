class_name Continent
extends RefCounted

## The land of the creature stage as baked by tools/world_art/make_continent.py: one truth for
## heights, biomes, shaders and everything that is planted. Reading is safe from any thread
## once prepare() has run.

const SIZE: float = 3200.0
const CENTER: Vector2 = Vector2(0.0, -1060.0)
const WATER_LEVEL: float = 0.25
const FINE: int = 2048
const CELL: float = SIZE / 2048.0
const KINDS: int = 1024
const H_MIN: float = -24.0
const H_STEP: float = 256.0 / 65535.0
const DIR: String = "res://assets/world/continent_%s.res"

static var _heights: PackedByteArray = PackedByteArray()
static var _kinds: PackedByteArray = PackedByteArray()
static var _maps: Dictionary = {}


static func prepare() -> void:
	if _kinds.is_empty():
		_heights = (load(DIR % "height") as Image).get_data()
		_kinds = (load(DIR % "biome") as Image).get_data()


## Same keys as ShoreKit.bake(), plus light and biome weights.
static func maps() -> Dictionary:
	if _maps.is_empty():
		_maps = {"half": SIZE * 0.5, "center": CENTER, "water_level": WATER_LEVEL}
		for key: String in ["shore", "ground", "light", "kinds"]:
			_maps[key] = ImageTexture.create_from_image(load(DIR % key) as Image)
	return _maps


## Large textures are only worth their memory while the stage is open.
static func release_maps() -> void:
	_maps = {}


static func height(x: float, z: float) -> float:
	if _heights.is_empty():
		prepare()
	var u: float = clampf((x - CENTER.x + SIZE * 0.5) / CELL - 0.5, 0.0, 2046.999)
	var v: float = clampf((z - CENTER.y + SIZE * 0.5) / CELL - 0.5, 0.0, 2046.999)
	var ix: int = int(u)
	var iz: int = int(v)
	var fx: float = u - float(ix)
	var i: int = (iz * FINE + ix) * 2
	var j: int = i + FINE * 2
	var a: float = float(_heights.decode_u16(i)) * (1.0 - fx) + float(_heights.decode_u16(i + 2)) * fx
	var b: float = float(_heights.decode_u16(j)) * (1.0 - fx) + float(_heights.decode_u16(j + 2)) * fx
	return H_MIN + H_STEP * lerpf(a, b, v - float(iz))


static func biome(x: float, z: float) -> int:
	if _kinds.is_empty():
		prepare()
	var ix: int = clampi(int((x - CENTER.x + SIZE * 0.5) / (SIZE / KINDS)), 0, KINDS - 1)
	var iz: int = clampi(int((z - CENTER.y + SIZE * 0.5) / (SIZE / KINDS)), 0, KINDS - 1)
	return _kinds[iz * KINDS + ix]
