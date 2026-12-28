class_name WildWorld
extends Node3D

## Everything that travels with the camera: ground, sea, grass, plants and the air of a region.

## Fog density and a tint for the haze, by biome id. The rest is open country.
const AIR_OPEN: Array = [0.00042, Color(1.0, 1.0, 1.0)]
const AIR: Dictionary = {
	6: [0.0016, Color(0.84, 1.0, 0.94)],
	7: [0.00055, Color(1.10, 0.96, 0.86)],
	8: [0.0010, Color(1.02, 1.04, 1.08)],
	9: [0.0017, Color(0.86, 0.74, 0.70)],
	10: [0.0028, Color(0.84, 1.0, 0.92)],
	11: [0.0007, Color(0.92, 1.0, 1.10)],
	3: [0.0011, Color(0.90, 1.0, 1.02)],
}

var flora: WildFlora = WildFlora.new()
var density: float = 0.00042
var tint: Color = Color.WHITE

var _land: LandTiles = LandTiles.new()
var _carpet: MeadowCarpet = MeadowCarpet.new()
var _sea: MeshInstance3D
var _eye: Vector3 = Vector3.INF


func setup(land_mat: Material, meadow_mat: ShaderMaterial, sea: MeshInstance3D, clear: Array[Vector3]) -> void:
	name = "WildWorld"
	_sea = sea
	add_child(_sea)
	_land.name = "IslandTerrain"
	_land.setup(Continent.height, Continent.CENTER, Continent.SIZE, land_mat)
	add_child(_land)
	await StageBreath.pause()
	_carpet.name = "Meadow"
	_carpet.setup(meadow_mat, Continent.height, _grows)
	add_child(_carpet)
	await StageBreath.pause()
	flora.name = "WildFlora"
	await flora.setup(clear)
	add_child(flora)
	await StageBreath.pause()
	_eye = Vector3(0.0, 8.0, 12.0)
	await _land.arrive(_eye)
	await flora.arrive(_eye)
	_carpet.follow(_eye)
	await StageBreath.pause()
	Graphics.changed.connect(_on_graphics)


func _on_graphics() -> void:
	_carpet.rebuild()
	flora.clear()
	settle(_eye)


## Loads a new place completely before the next picture is drawn.
func settle(eye: Vector3) -> void:
	_eye = eye
	_land.settle(eye)
	flora.settle(eye)
	_carpet.follow(eye)


func _process(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye: Vector3 = cam.global_position
	if not eye.is_finite():
		return
	if eye.distance_to(_eye) > 90.0:
		settle(eye)
	_eye = eye
	_land.follow(eye)
	flora.follow(eye)
	_carpet.follow(eye)
	_sea.position.x = snappedf(eye.x, 4.0)
	_sea.position.z = snappedf(eye.z, 4.0)
	var air: Array = AIR.get(Continent.biome(eye.x, eye.z), AIR_OPEN) if Continent.height(eye.x, eye.z) > 0.0 else AIR_OPEN
	var k: float = 1.0 - exp(-delta * 0.7)
	density = lerpf(density, float(air[0]), k)
	tint = tint.lerp(air[1] as Color, k)


static func _grows(x: float, z: float) -> bool:
	for c: Vector2 in [Vector2.ZERO, Vector2(-5, -5), Vector2(5, 5), Vector2(5, -5), Vector2(-5, 5)]:
		var b: int = Continent.biome(x + c.x, z + c.y)
		if b != 0 and b != 1 and b != 7 and b != 8 and b != 9 and Continent.height(x + c.x, z + c.y) > 0.6:
			return true
	return false
