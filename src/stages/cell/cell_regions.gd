class_name CellRegions
extends RefCounted

## The cell world is a patchwork of regions. Which one lies where follows from the place alone.

enum Kind { OPEN, KELP, CORAL, VENTS, NURSERY }

const RADIUS: float = 170.0
const PATCH: float = 62.0
const NAMES: Array[String] = ["Offenes Blau", "Tangwald", "Knospengarten", "Glutschlote", "Laichgrund"]
const HINTS: Array[String] = [
	"Weites Wasser mit gemischter Kost.", "Hier treiben viele Pflanzen.", "Bunte Knospen und von allem etwas.",
	"Warmes Wasser voller Fleischbrocken.", "Viele Gelege treiben hier.",
]
## Leans the water of the growth stage towards the region.
const TINTS: Array[Color] = [
	Color(1.0, 1.0, 1.0), Color(0.96, 1.12, 0.84), Color(1.25, 0.94, 1.08), Color(1.28, 0.94, 0.86), Color(1.18, 1.06, 1.14),
]
const PLANT_SHARE: Array[float] = [0.66, 0.88, 0.62, 0.34, 0.60]


static func _roll(cx: int, cz: int, salt: int) -> float:
	return float(absi(hash(Vector3i(cx, cz, salt))) % 10007) / 10007.0


static func _site(cx: int, cz: int) -> Vector2:
	if cx == 0 and cz == 0:
		return Vector2.ZERO
	return (Vector2(cx, cz) + Vector2(_roll(cx, cz, 1) - 0.5, _roll(cx, cz, 2) - 0.5) * 0.62) * PATCH


static func _kind_of(cx: int, cz: int) -> int:
	# A fixed order around the start makes sure every region is close by.
	var near: Dictionary = {
		Vector2i(0, 0): Kind.OPEN, Vector2i(1, 0): Kind.KELP, Vector2i(-1, 0): Kind.CORAL,
		Vector2i(0, 1): Kind.NURSERY, Vector2i(0, -1): Kind.VENTS,
	}
	if near.has(Vector2i(cx, cz)):
		return near[Vector2i(cx, cz)]
	return int(_roll(cx, cz, 3) * 4.999)


## The region at a place and how sure it is: 0 on the border, 1 well inside.
static func at(x: float, z: float) -> Vector2:
	var p: Vector2 = Vector2(x + sin(z * 0.09) * 5.0, z + sin(x * 0.08) * 5.0)
	var mx: int = roundi(p.x / PATCH)
	var mz: int = roundi(p.y / PATCH)
	var best: float = INF
	var second: float = INF
	var kind: int = Kind.OPEN
	for cz: int in range(mz - 1, mz + 2):
		for cx: int in range(mx - 1, mx + 2):
			var d: float = p.distance_to(_site(cx, cz))
			var k: int = _kind_of(cx, cz)
			if d < best:
				if k != kind:
					second = best
				best = d
				kind = k
			elif d < second and k != kind:
				second = d
	return Vector2(float(kind), clampf((second - best) / 14.0, 0.0, 1.0))


static func kind_at(pos: Vector3) -> int:
	return int(at(pos.x, pos.z).x)


## Whirlpools: at most one in every square of this size.
const WHIRL_CELL: float = 46.0


static func whirl_in(cx: int, cz: int) -> Dictionary:
	if absi(cx) + absi(cz) == 0 or _roll(cx, cz, 7) > 0.42:
		return {}
	var rad: float = 7.0 + _roll(cx, cz, 8) * 3.5
	var room: float = WHIRL_CELL * 0.5 - rad
	return {
		"pos": Vector3(float(cx) * WHIRL_CELL + (_roll(cx, cz, 9) * 2.0 - 1.0) * room, 0.0, float(cz) * WHIRL_CELL + (_roll(cx, cz, 10) * 2.0 - 1.0) * room),
		"radius": rad, "strength": 2.8 + _roll(cx, cz, 11), "spin": 1.0 if _roll(cx, cz, 12) > 0.5 else -1.0,
	}


static func whirl_at(pos: Vector3) -> Dictionary:
	return whirl_in(roundi(pos.x / WHIRL_CELL), roundi(pos.z / WHIRL_CELL))
