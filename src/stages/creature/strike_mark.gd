class_name StrikeMark
extends MeshInstance3D

## The danger zone around an enemy that is about to bite. It hugs the ground, grows with the
## wind-up and shows exactly the reach of the bite, so stepping out of it is a real dodge.

const SHADER: Shader = preload("res://src/shaders/gloop_strike.gdshader")
const AROUND: int = 40
const STEPS: Array[float] = [0.0, 0.35, 0.7, 1.0]
const FADE: float = 0.22

var _mat: ShaderMaterial = ShaderMaterial.new()
var _left: float = 0.0


func _init() -> void:
	name = "StrikeMark"
	_mat.shader = SHADER
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## `ground` gives the height for x and z. The enemy stands still while it winds up, one shape is enough.
func lay(at: Vector3, reach: float, ground: Callable) -> void:
	var spots: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var tris: PackedInt32Array = PackedInt32Array()
	for k: int in range(STEPS.size()):
		for i: int in range(AROUND + 1):
			var off: Vector2 = Vector2.from_angle(TAU * float(i % AROUND) / float(AROUND)) * reach * STEPS[k]
			spots.append(Vector3(off.x, float(ground.call(at.x + off.x, at.z + off.y)) - at.y + 0.08, off.y))
			uvs.append(Vector2(STEPS[k], float(i) / float(AROUND)))
			if k > 0 and i < AROUND:
				var a: int = (k - 1) * (AROUND + 1) + i
				var b: int = a + AROUND + 1
				tris.append_array([a, b, a + 1, a + 1, b, b + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = spots
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = tris
	var shape: ArrayMesh = ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = shape
	position = at
	visible = true
	_left = FADE
	grow(0.0)


func grow(fill: float) -> void:
	_left = FADE
	_mat.set_shader_parameter("fill", clampf(fill, 0.0, 1.0))
	_mat.set_shader_parameter("fade", 1.0)


## Without `grow` the mark dies away by itself, also when the enemy was stunned or beaten.
func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	_mat.set_shader_parameter("fade", clampf(_left / FADE, 0.0, 1.0))
	visible = _left > 0.0
