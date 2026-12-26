class_name Slim
extends RefCounted

## Gives meshes that are built in code the same levels of detail that imported files get. The
## renderer picks a coarser one as soon as the difference is smaller than a pixel, so the
## picture stays the same while far things cost a fraction.

## Below this many triangles a coarser level saves nothing.
const WORTH: int = 180

static var spent_usec: int = 0


static func mesh(full: ArrayMesh) -> ArrayMesh:
	var count: int = 0
	for s: int in range(full.get_surface_count()):
		if full.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return full
		count = maxi(count, full.surface_get_array_index_len(s) / 3 if full.surface_get_array_index_len(s) > 0 else 0)
	if count < WORTH:
		return full
	var began: int = Time.get_ticks_usec()
	var importer: ImporterMesh = ImporterMesh.from_mesh(full)
	importer.generate_lods(60.0, 25.0, [])
	var out: ArrayMesh = importer.get_mesh()
	spent_usec += Time.get_ticks_usec() - began
	return out
