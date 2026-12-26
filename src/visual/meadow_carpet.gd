class_name MeadowCarpet
extends Node3D

## Grass around the camera on a land of any size. A fixed set of patches is laid out on a world
## grid; patches left behind are set down again in front. The shader does the planting.

const REACH: int = 5

var _spots: Dictionary = {}
var _height: Callable
var _grows: Callable
var _here: Vector2i = Vector2i(99999, 99999)


## grows: func(x, z) -> bool tells whether a patch is worth drawing.
func setup(mat: ShaderMaterial, height: Callable, grows: Callable) -> void:
	_height = height
	_grows = grows
	for dz: int in range(-REACH, REACH + 1):
		for dx: int in range(-REACH, REACH + 1):
			if Vector2(dx, dz).length() * ShoreKit.PATCH > ShoreKit.MEADOW_RANGE + ShoreKit.PATCH:
				continue
			# Bent blades close by, single triangles in the same places further out.
			var pair: Array[MultiMeshInstance3D] = []
			for plain: bool in [false, true]:
				if not plain and Vector2(dx, dz).length() * ShoreKit.PATCH > ShoreKit.MEADOW_DETAIL + ShoreKit.PATCH * 1.5:
					continue
				var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
				inst.material_override = mat
				inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				inst.visibility_range_begin = ShoreKit.MEADOW_DETAIL if plain else 0.0
				inst.visibility_range_end = ShoreKit.MEADOW_RANGE + ShoreKit.PATCH if plain else ShoreKit.MEADOW_DETAIL
				inst.set_meta("plain", plain)
				add_child(inst)
				pair.append(inst)
			_spots[Vector2i(dx, dz)] = pair


func follow(eye: Vector3) -> void:
	var now: Vector2i = Vector2i(floori(eye.x / ShoreKit.PATCH), floori(eye.z / ShoreKit.PATCH))
	if now == _here:
		return
	_here = now
	for off: Vector2i in _spots:
		var tile: Vector2i = now + off
		var x: float = (float(tile.x) + 0.5) * ShoreKit.PATCH
		var z: float = (float(tile.y) + 0.5) * ShoreKit.PATCH
		var green: bool = bool(_grows.call(x, z))
		var low: float = INF
		var high: float = -INF
		for c: Vector2 in [Vector2.ZERO, Vector2(-6, -6), Vector2(6, -6), Vector2(-6, 6), Vector2(6, 6)]:
			var h: float = float(_height.call(x + c.x, z + c.y))
			low = minf(low, h)
			high = maxf(high, h)
		for inst: MultiMeshInstance3D in _spots[off]:
			inst.visible = green
			if not green:
				continue
			inst.multimesh = ShoreKit._layout(posmod(tile.x * 7 + tile.y * 13, 4), bool(inst.get_meta("plain")))
			# The shader works in world heights, only distance and culling use this one.
			inst.position = Vector3(x, (low + high) * 0.5, z)
			var tall: float = high - low + 8.0
			inst.custom_aabb = AABB(Vector3(-ShoreKit.PATCH * 0.55, -tall * 0.5, -ShoreKit.PATCH * 0.55), Vector3(ShoreKit.PATCH * 1.1, tall, ShoreKit.PATCH * 1.1))
