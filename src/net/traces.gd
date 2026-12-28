class_name Traces
extends Node3D

## Others in the own world, without anybody having to be there at the same time: they walk the last
## minute of a way they once took, and leave prints. The own way is kept the same way for others.
## Without a server regulars stroll around.

const MeshFuse = preload("res://src/visual/mesh_fuse.gd")
const IslandBuilder = preload("res://src/stages/creature/island_world_builder.gd")

## Somebody answered a greeting; first is false if that happened before.
signal greeted(who: String, at: Vector3, first: bool)
## Somebody sings or dances on the way.
signal called(kind: String, at: Vector3)
## Somebody has greeted back and would do something together.
signal met(w: Dictionary)

const SHOWN: int = 3
const NEAR: float = 60.0
const SIGHT: float = 75.0
const TAG_SIGHT: float = 30.0
const HEARING: float = 9.0
const SYNC_EVERY: float = 60.0
const PRINTS: int = 30
const PRINT_LIFE: float = 11.0
const GREET_TIME: float = 2.8
const REGULARS: int = 2

var stage_key: String = "creature"
var player: Node3D = null
## (x, z) -> height the feet stand at.
var ground: Callable
## Vector2 -> can somebody stand there?
var free: Callable
## Grows with the own size in the cell phase.
var size: float = 1.0
## Off during races, duels and films: nothing is kept and nobody shows up.
var active: bool = true
var walkers: Array[Dictionary] = []
## Whoever is busy elsewhere or known well enough stays off the ways, by id.
var away: Dictionary = {}

var _track: Array[int] = []
var _calls: Array = []
var _still: int = 0
var _step: float = 0.0
var _sync: float = 4.0
var _fill: float = 1.0
var _greeted: Dictionary = {}
var _rolls: int = 0
var _print_mat: StandardMaterial3D = null


func setup(key: String, who: Node3D, ground_fn: Callable, free_fn: Callable) -> void:
	name = "Traces"
	stage_key = key
	player = who
	ground = ground_fn
	free = free_fn


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or not player.position.is_finite():
		return
	visible = active
	if not active:
		return
	_keep(delta)
	_fill -= delta
	if _fill <= 0.0:
		_fill = 3.0
		_call_regulars()
	_sync -= delta
	if _sync <= 0.0:
		_sync = SYNC_EVERY
		_exchange()
	for w: Dictionary in walkers:
		_walk(w, delta)


# --- The own way ----------------------------------------------------------------------------------

func _keep(delta: float) -> void:
	_step += delta
	if _step < TraceRules.STEP:
		return
	_step = minf(_step - TraceRules.STEP, TraceRules.STEP)
	var here: Vector2 = Vector2(player.position.x, player.position.z)
	if not _track.is_empty():
		var far: float = TraceRules.place(_track, _track.size() / 2 - 1).distance_to(here)
		if far * 10.0 > TraceRules.MAX_LEAP:
			_track.clear()
			_calls.clear()
		# Nobody wants to watch somebody stand around.
		_still = _still + 1 if far < 0.3 else 0
		if _still > 4:
			return
	_track.append_array([roundi(here.x * 10.0), roundi(here.y * 10.0)])
	if _track.size() > TraceRules.MAX_PLACES * 2:
		_track = _track.slice(2)
		_calls = _calls.map(func(c: Array) -> Array: return [c[0] - 1, c[1]]).filter(func(c: Array) -> bool: return c[0] >= 0)


## Where others are right now, for the radar.
func places() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for w: Dictionary in walkers:
		if active and _is_out(w):
			out.append(Vector2((w["node"] as Node3D).position.x, (w["node"] as Node3D).position.z))
	return out


## The own way so far, empty while it is too short to be worth it.
func own_trace() -> Dictionary:
	var trace: Dictionary = TraceRules.clean(_track, _calls)
	return trace if not trace.is_empty() and TraceRules.length(trace["track"]) >= TraceRules.MIN_LENGTH else {}


## The player sings or dances. Whoever is close enough answers.
func call_out(kind: int) -> void:
	if not _track.is_empty() and _calls.size() < TraceRules.MAX_CALLS:
		_calls.append([_track.size() / 2 - 1, kind])
	var best: Dictionary = {}
	for w: Dictionary in walkers:
		if _is_out(w) and _gap(w) < HEARING * size and (best.is_empty() or _gap(w) < _gap(best)):
			best = w
	if not best.is_empty():
		_answer(best, TraceRules.CALLS[kind])


## Cells cannot sing, they greet by touching.
func greet_touching(reach: float) -> void:
	for w: Dictionary in walkers:
		if _is_out(w) and not bool(w["met"]) and _gap(w) < reach:
			_answer(w, "dance")


func _answer(w: Dictionary, kind: String) -> void:
	var first: bool = not _greeted.has(w["id"])
	_greeted[w["id"]] = true
	w["met"] = true
	w["greet"] = GREET_TIME
	(w["anim"] as ProceduralAnimator).trigger_emote(kind, 1.1)
	if first and not bool(w["regular"]):
		SharedWorldManager.report_encounter(w["id"], "visited")
	greeted.emit(w["by"], (w["node"] as Node3D).position, first)
	met.emit(w)


## Takes somebody off the way, to be led by others from now on.
func hand_over(w: Dictionary) -> void:
	walkers.erase(w)
	away[w["id"]] = true
	(w["prints"] as Node).queue_free()
	remove_child(w["node"])


static func make_tag(by: String) -> Label3D:
	var tag: Label3D = Label3D.new()
	tag.text = by
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.fixed_size = true
	tag.pixel_size = 0.0011
	tag.font = UITheme.get_ui_font(700)
	tag.font_size = 28
	tag.outline_size = 9
	tag.modulate = Color(0.56, 1.0, 0.88)
	tag.outline_modulate = Color(0.02, 0.07, 0.09, 0.92)
	return tag


static func regular_look(i: int, key: String) -> Dictionary:
	return CreatureDNA.generate_random_species(910 + i * 7, key, "herbivore")


# --- The ways of others ---------------------------------------------------------------------------

func _exchange() -> void:
	var body: Dictionary = {"stage": stage_key, "at": [roundi(player.position.x * 10.0), roundi(player.position.z * 10.0)]}
	body.merge(own_trace())
	var answer: Dictionary = await SharedWorldManager.ask_server("/v1/trace/sync", body)
	if is_inside_tree() and answer.get("traces") is Array:
		take(answer["traces"])


func take(raw: Array) -> void:
	for item: Variant in raw.slice(0, SHOWN):
		if not (item is Dictionary):
			continue
		var trace: Dictionary = TraceRules.clean(item.get("track"), item.get("calls"))
		var id: String = str(item.get("id", "")).left(64)
		if trace.is_empty() or id.is_empty() or id == SharedWorldManager.player_id or away.has(id):
			continue
		if walkers.any(func(w: Dictionary) -> bool: return w["id"] == id):
			continue
		_make_room()
		var look: Variant = item.get("look")
		var dna: Dictionary = CreatureDNA.sanitize((look as Dictionary).duplicate(true)) if look is Dictionary and not (look as Dictionary).is_empty() else CreatureDNA.generate_random_species(absi(hash(id)) % 100000, stage_key, "omnivore")
		_add(id, SharedWorldManager._sanitize_handle(item.get("by")), dna, trace, false)


## A newcomer takes the place of a regular, or of whoever is farthest away.
func _make_room() -> void:
	if walkers.size() < SHOWN:
		return
	var out: Dictionary = walkers[0]
	for w: Dictionary in walkers:
		if int(w["regular"]) * 10000.0 + _gap(w) > int(out["regular"]) * 10000.0 + _gap(out):
			out = w
	_drop(out)


func _drop(w: Dictionary) -> void:
	(w["node"] as Node).queue_free()
	(w["prints"] as Node).queue_free()
	walkers.erase(w)


func _call_regulars() -> void:
	for w: Dictionary in walkers.duplicate():
		if bool(w["regular"]) and _gap(w) > SIGHT + 15.0:
			_drop(w)
	var close: int = walkers.filter(func(w: Dictionary) -> bool: return _gap(w) < NEAR).size()
	if close >= REGULARS or walkers.size() >= SHOWN:
		return
	var i: int = 0
	while away.has("regular_%d" % i) or walkers.any(func(w: Dictionary) -> bool: return w["id"] == "regular_%d" % i):
		i += 1
	var trace: Dictionary = _stroll_near()
	if not trace.is_empty():
		var look: Dictionary = regular_look(i, stage_key)
		_add("regular_%d" % i, str(look.get("name", "Gloop")), look, trace, true)


func _stroll_near() -> Dictionary:
	for _k: int in range(6):
		_rolls += 1
		var from: Vector2 = Vector2(player.position.x, player.position.z) + Vector2.from_angle(float(_rolls) * 2.4) * (12.0 + 3.0 * float(_rolls % 4)) * size
		if bool(free.call(from)):
			var trace: Dictionary = TraceRules.stroll(from, (2.6 if stage_key == "creature" else 3.2) * size, free, _rolls * 71 + 5)
			if not trace.is_empty():
				return trace
	return {}


func _add(id: String, by: String, look: Dictionary, trace: Dictionary, regular: bool) -> void:
	var node: Node3D = Node3D.new()
	add_child(node)
	var body: Node3D = PartMeshFactory.build_creature_actor(look)
	MeshFuse.fuse_creature(body)
	node.add_child(body)
	var tag: Label3D = make_tag(by)
	node.add_child(tag)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad: PlaneMesh = PlaneMesh.new()
	quad.size = Vector2.ONE
	mm.mesh = quad
	mm.instance_count = PRINTS
	for i: int in range(PRINTS):
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO))
		mm.set_instance_color(i, Color.TRANSPARENT)
	var prints: MultiMeshInstance3D = MultiMeshInstance3D.new()
	prints.multimesh = mm
	prints.material_override = _make_print_mat()
	prints.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prints.custom_aabb = AABB(Vector3.ONE * -2500.0, Vector3.ONE * 5000.0)
	add_child(prints)
	var w: Dictionary = {
		"id": id, "by": by, "regular": regular, "look": look, "track": trace["track"], "calls": trace["calls"], "t": 0.0, "wait": 0.0,
		"node": node, "body": body, "anim": body.get_node("ProceduralAnimator"), "tag": tag, "prints": prints,
		"ages": [], "next": 0, "last": Vector2.INF, "foot": 1.0, "greet": 0.0, "met": false, "yaw": INF,
	}
	for _i: int in range(PRINTS):
		(w["ages"] as Array).append(PRINT_LIFE)
	walkers.append(w)
	_stand(w, TraceRules.place(w["track"], 0))


func _make_print_mat() -> StandardMaterial3D:
	if _print_mat == null:
		var tex: ImageTexture = ImageTexture.create_from_image(_print_shape(stage_key == "creature"))
		_print_mat = StandardMaterial3D.new()
		_print_mat.albedo_texture = tex
		_print_mat.vertex_color_use_as_albedo = true
		_print_mat.vertex_color_is_srgb = true
		_print_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_print_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_print_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return _print_mat


## A paw with three toes on land, a ring in the water.
static func _print_shape(paw: bool) -> Image:
	var side: int = 48
	var img: Image = Image.create(side, side, true, Image.FORMAT_RGBA8)
	for y: int in range(side):
		for x: int in range(side):
			var p: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) / float(side) * 2.0 - Vector2.ONE
			var gap: float = absf(p.length() - 0.74) - 0.01
			if paw:
				# The front of the print points to +z, which is the lower edge.
				gap = (p - Vector2(0.0, -0.28)).length() - 0.40
				for toe: Vector2 in [Vector2(-0.52, 0.28), Vector2(0.0, 0.50), Vector2(0.52, 0.28)]:
					gap = minf(gap, (p - toe).length() - 0.20)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0 - smoothstep(-0.05, 0.16, gap)))
	img.generate_mipmaps()
	return img


func _gap(w: Dictionary) -> float:
	var p: Vector3 = (w["node"] as Node3D).position
	return Vector2(p.x - player.position.x, p.z - player.position.z).length()


func _is_out(w: Dictionary) -> bool:
	return float(w["wait"]) <= 0.0


func _stand(w: Dictionary, at: Vector2) -> void:
	(w["node"] as Node3D).position = Vector3(at.x, float(ground.call(at.x, at.y)), at.y)


func _walk(w: Dictionary, delta: float) -> void:
	_fade_prints(w, delta)
	var node: Node3D = w["node"]
	var body: Node3D = w["body"]
	var anim: ProceduralAnimator = w["anim"]
	if float(w["wait"]) > 0.0:
		w["wait"] = float(w["wait"]) - delta
		node.visible = false
		if float(w["wait"]) <= 0.0:
			_begin_again(w)
		return
	var track: Array = w["track"]
	var total: float = TraceRules.seconds(track)
	var before: float = w["t"]
	var speed: float = 0.0
	var want: float = w["yaw"]
	if float(w["greet"]) > 0.0:
		# Stands and looks at whoever said hello.
		w["greet"] = float(w["greet"]) - delta
		want = atan2(player.position.x - node.position.x, player.position.z - node.position.z)
	else:
		w["t"] = before + delta
		var from: Vector2 = Vector2(node.position.x, node.position.z)
		var to: Vector2 = TraceRules.place_at(track, w["t"])
		_stand(w, to)
		speed = from.distance_to(to) / maxf(delta, 0.001)
		if speed > 0.35:
			want = atan2(to.x - from.x, to.y - from.y)
		for c: Array in w["calls"]:
			var when: float = float(c[0]) * TraceRules.STEP
			if when > before and when <= float(w["t"]):
				anim.trigger_emote(TraceRules.CALLS[c[1]], 0.85)
				if _gap(w) < TAG_SIGHT * size:
					called.emit(TraceRules.CALLS[c[1]], node.position)
		_leave_prints(w, to, want)
		if float(w["t"]) >= total:
			w["wait"] = 5.0
	var seen: bool = _gap(w) < SIGHT * size
	node.visible = seen
	if not seen:
		return
	w["yaw"] = want if float(w["yaw"]) == INF else lerp_angle(w["yaw"], want, 1.0 - exp(-delta * 8.0))
	body.rotation.y = float(w["yaw"]) if is_finite(float(w["yaw"])) else 0.0
	# Appears from nothing and leaves the same way.
	body.scale = Vector3.ONE * size * clampf(minf(float(w["t"]), total - float(w["t"])) / 0.7, 0.02, 1.0)
	anim.move_speed = speed
	anim.is_swimming = stage_key == "cell" or float(ground.call(node.position.x, node.position.z)) < IslandBuilder.WATER_LEVEL
	var tag: Label3D = w["tag"]
	tag.visible = _gap(w) < TAG_SIGHT * size
	tag.position = Vector3(0.0, 2.25, 0.0) if stage_key == "creature" else Vector3(0.0, 0.6, -1.35 * size)


func _begin_again(w: Dictionary) -> void:
	if bool(w["regular"]):
		var trace: Dictionary = _stroll_near()
		if not trace.is_empty():
			w["track"] = trace["track"]
			w["calls"] = trace["calls"]
	w["t"] = 0.0
	w["met"] = false
	w["yaw"] = INF
	w["last"] = Vector2.INF
	_stand(w, TraceRules.place(w["track"], 0))


func _leave_prints(w: Dictionary, at: Vector2, yaw: float) -> void:
	var gap: float = 0.85 if stage_key == "creature" else 2.0 * size
	if w["last"] == Vector2.INF:
		w["last"] = at
	if (w["last"] as Vector2).distance_to(at) < gap or not is_finite(yaw):
		return
	w["last"] = at
	w["foot"] = -float(w["foot"])
	var ahead: Vector2 = Vector2(sin(yaw), cos(yaw))
	var spot: Vector2 = at + ahead.orthogonal() * float(w["foot"]) * (0.34 if stage_key == "creature" else 0.12 * size)
	var y: float = float(ground.call(spot.x, spot.y))
	if stage_key == "creature" and y < IslandBuilder.WATER_LEVEL:
		return
	var i: int = w["next"]
	w["next"] = (i + 1) % PRINTS
	w["ages"][i] = 0.0
	# Lies flat on the slope.
	var slope_x: float = float(ground.call(spot.x + 0.4, spot.y)) - y
	var slope_z: float = float(ground.call(spot.x, spot.y + 0.4)) - y
	var up: Vector3 = Vector3(-slope_x, 0.4, -slope_z).normalized()
	var front: Vector3 = Vector3(ahead.x, 0.0, ahead.y).slide(up).normalized()
	var wide: Vector3 = Vector3(0.62, 1.0, 0.74) if stage_key == "creature" else Vector3.ONE * 0.55 * size
	var lift: float = 0.20 if stage_key == "creature" else -0.5
	(w["prints"] as MultiMeshInstance3D).multimesh.set_instance_transform(i, Transform3D(Basis(up.cross(front), up, front).scaled_local(wide), Vector3(spot.x, y, spot.y) + up * lift))


func _fade_prints(w: Dictionary, delta: float) -> void:
	var mm: MultiMesh = (w["prints"] as MultiMeshInstance3D).multimesh
	var ages: Array = w["ages"]
	for i: int in range(PRINTS):
		if float(ages[i]) < PRINT_LIFE:
			ages[i] = float(ages[i]) + delta
			mm.set_instance_color(i, Color(0.30, 1.0, 0.84, (0.85 if stage_key == "creature" else 0.42) * pow(maxf(0.0, 1.0 - float(ages[i]) / PRINT_LIFE), 1.2)))
			if stage_key == "cell":
				var ring: Transform3D = mm.get_instance_transform(i)
				ring.basis = ring.basis * (1.0 + 0.16 * delta)
				mm.set_instance_transform(i, ring)
