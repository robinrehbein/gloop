class_name RaidVisit
extends Node3D
## A friendly walk through a stored village. The locals wish for a song, a dance or a charming look;
## when all of them are friends, everybody meets at the fire. Works offline with bot villages too.

const MeshFuse: GDScript = preload("res://src/visual/mesh_fuse.gd")
const TribalProps: GDScript = preload("res://src/stages/tribal/tribal_props.gd")
const WISHES: Array[String] = ["sing", "dance", "charm"]
const HOSTS: int = 5
const NEAR: float = 3.4
const SPEED: float = 4.6
const FEAST_DNA: int = 8
const GIFT_DNA: int = 10
const MAX_NOTES: int = 60

var hosts: Array[Dictionary] = []
var guest: Dictionary = {}
var hint: String = ""
var gave: bool = false

var _grid: AStarGrid2D = AStarGrid2D.new()
var _fire: Vector2i = Vector2i.ONE * (RaidBattle.GRID / 2)
var _feast: float = -1.0
var _pause: float = 0.0
var _path_mark: MeshInstance3D = null


## Fences do not stop a guest, but a way around them is nicer.
static func ways(battle: RaidBattle) -> AStarGrid2D:
	var grid: AStarGrid2D = AStarGrid2D.new()
	grid.region = Rect2i(0, 0, RaidBattle.GRID, RaidBattle.GRID)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for b: Dictionary in battle.buildings:
		for x: int in range(int(b["size"])):
			for y: int in range(int(b["size"])):
				var cell: Vector2i = (b["cell"] as Vector2i) + Vector2i(x, y)
				if b["kind"] == "fence":
					grid.set_point_weight_scale(cell, 6.0)
				else:
					grid.set_point_solid(cell)
	return grid


## The free cell closest to the wanted one, `gap` away from the taken ones and not hidden behind a building.
static func free_near(grid: AStarGrid2D, want: Vector2i, taken: Array = [], gap: float = 1.0) -> Vector2i:
	want = want.clamp(Vector2i.ONE, Vector2i.ONE * (RaidBattle.GRID - 2))
	var best: Vector2i = want
	var best_far: float = INF
	for x: int in range(1, RaidBattle.GRID - 1):
		for y: int in range(1, RaidBattle.GRID - 1):
			var cell: Vector2i = Vector2i(x, y)
			var far: float = Vector2(cell).distance_to(Vector2(want))
			if far >= best_far or grid.is_point_solid(cell) or grid.get_point_weight_scale(cell) > 2.0:
				continue
			# The camera looks north, so whatever stands south of a cell covers it.
			for south: int in range(1, 4):
				if grid.is_in_bounds(x, y + south) and grid.is_point_solid(Vector2i(x, y + south)):
					far += 3.5 - float(south) * 0.5
					break
			if far < best_far and not taken.any(func(t: Vector2i) -> bool: return Vector2(t - cell).length() < gap):
				best = cell
				best_far = far
	return best


## Where visits and gifts of today are written down, so that nothing pays twice a day.
static func note_key(village: Dictionary, target_id: String) -> String:
	return target_id if not target_id.is_empty() else "bot:%s:%d" % [str(village.get("name", "")), int(village.get("level", 1))]


static func is_noted(book: Dictionary, what: String, key: String, day: int) -> bool:
	return book.get("visits") is Dictionary and int((book["visits"] as Dictionary).get(what + ":" + key, -1)) == day


static func note(book: Dictionary, what: String, key: String, day: int) -> void:
	var notes: Dictionary = book["visits"] if book.get("visits") is Dictionary else {}
	for old: String in notes.keys():
		if int(notes[old]) != day or notes.size() >= MAX_NOTES:
			notes.erase(old)
	notes[what + ":" + key] = day
	book["visits"] = notes


func begin(battle: RaidBattle, host_dna: Dictionary) -> void:
	_grid = ways(battle)
	var taken: Array = []
	var homes: Array = battle.buildings.filter(func(b: Dictionary) -> bool: return b["kind"] == "hut" or b["kind"] == "store")
	for b: Dictionary in battle.buildings:
		if b["kind"] == "fire":
			_fire = (b["cell"] as Vector2i) + Vector2i.ONE
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(str(battle.buildings.size()) + str(host_dna.get("name", "")))
	for i: int in range(HOSTS):
		var at: Vector2i = _fire + Vector2i(0, 3)
		if i > 0 and not homes.is_empty():
			var home: Dictionary = homes[(i - 1) % homes.size()]
			# In front of the door, which looks at the fire.
			var mid: Vector2 = Vector2(home["cell"] as Vector2i) + Vector2.ONE * float(home["size"]) * 0.5
			var out: Vector2 = (Vector2(_fire) - mid).normalized()
			if out.y < 0.2:
				out = Vector2(1.0 if out.x >= 0.0 else -1.0, 0.35).normalized()
			at = Vector2i((mid + out * (2.6 + float((i - 1) / homes.size()) * 1.6)).floor())
		at = free_near(_grid, at, taken, 3.6)
		taken.append(at)
		var host: Dictionary = _actor(host_dna, at, 0.92 if i == 0 else 0.64 + rng.randf() * 0.12)
		if i > 0 and i % 2 == 0:
			(host["node"] as Node3D).add_child(_held("spear" if i == 2 else "drum"))
		host["wish"] = WISHES[rng.randi() % 3]
		host["left"] = 2 if i == 0 else 1
		host["bubble"] = bubble(str(host["wish"]), i)
		(host["node"] as Node3D).add_child(host["bubble"] as Node3D)
		hosts.append(host)
	guest = _actor(GameState.outfit_dna, free_near(_grid, Vector2i(_fire.x, RaidBattle.GRID - 3)), 0.86)
	(guest["node"] as Node3D).rotation.y = PI
	var ring: MeshInstance3D = TribalProps.build_effect_ring(Color(0.36, 0.95, 0.80, 0.85), 0.62, 0.74, 0.6)
	ring.scale.y = 0.2
	ring.position.y = 0.06
	(guest["node"] as Node3D).add_child(ring)
	_path_mark = TribalProps.build_effect_ring(Color(1.0, 0.95, 0.70, 0.9), 0.34, 0.46, 0.7)
	_path_mark.scale.y = 0.2
	_path_mark.visible = false
	add_child(_path_mark)
	hint = "Tippe auf einen Bewohner und erfüll ihm seinen Wunsch."


func _held(tool_id: String) -> Node3D:
	var node: Node3D = TribalProps.build_tool_mesh(tool_id)
	node.position = Vector3(0.58, 0.72, 0.28)
	return node


func _actor(dna: Dictionary, cell: Vector2i, size: float) -> Dictionary:
	var node: Node3D = PartMeshFactory.build_creature_actor(dna)
	MeshFuse.fuse_creature(node)
	node.scale = Vector3.ONE * size
	node.position = _spot(cell)
	add_child(node)
	return {"node": node, "anim": node.get_node("ProceduralAnimator"), "cell": cell, "path": [] as Array[Vector2i], "hop": 0.0}


static func _spot(cell: Vector2i) -> Vector3:
	return RaidProps.world(cell * RaidBattle.CELL + Vector2i.ONE * (RaidBattle.CELL / 2))


## What somebody wishes for, over the head and always facing the camera.
static func bubble(wish: String, index: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.position.y = 2.5
	var back: Sprite3D = Sprite3D.new()
	var ramp: Gradient = Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.80, 0.84, 0.94, 0.98])
	ramp.colors = PackedColorArray([Color(0.03, 0.13, 0.17, 0.92), Color(0.03, 0.13, 0.17, 0.92), Color(1.0, 0.86, 0.45), Color(1.0, 0.86, 0.45), Color(1.0, 0.86, 0.45, 0.0)])
	var disc: GradientTexture2D = GradientTexture2D.new()
	disc.gradient = ramp
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	disc.width = 128
	disc.height = 128
	back.texture = disc
	back.pixel_size = 0.0125
	var front: Sprite3D = Sprite3D.new()
	front.name = "Icon"
	front.texture = AssetLib.icon(wish, 96)
	front.pixel_size = 0.0098
	for s: Sprite3D in [back, front]:
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.no_depth_test = true
		s.shaded = false
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Every bubble has its own two layers, so overlapping ones do not mix.
		s.render_priority = 20 + index * 2 + int(s == front)
		root.add_child(s)
	return root


func friends() -> int:
	return hosts.filter(func(h: Dictionary) -> bool: return int(h["left"]) <= 0).size()


func is_feast() -> bool:
	return _feast >= 0.0


## The local who is close enough to talk to, or -1.
func partner() -> int:
	var best: int = -1
	var best_far: float = NEAR
	for i: int in range(hosts.size()):
		var far: float = ((hosts[i]["node"] as Node3D).position - (guest["node"] as Node3D).position).length()
		if int(hosts[i]["left"]) > 0 and far < best_far:
			best = i
			best_far = far
	return best


## A tap on the field: walk there, or up to the local standing there.
func walk_to(point: Vector3) -> void:
	if is_feast():
		return
	var goal: Vector2i = Vector2i((Vector2(point.x, point.z) + Vector2.ONE * RaidProps.HALF).floor())
	var from: Vector2i = guest["cell"]
	for h: Dictionary in hosts:
		if ((h["node"] as Node3D).position - point).length() < 1.7 and int(h["left"]) > 0:
			goal = (h["cell"] as Vector2i) + Vector2i((Vector2(from - (h["cell"] as Vector2i)).normalized() * 2.0).round())
			break
	goal = free_near(_grid, goal, hosts.map(func(h: Dictionary) -> Vector2i: return h["cell"]))
	_send(guest, goal)
	_path_mark.position = _spot(goal) + Vector3.UP * 0.06
	_path_mark.visible = true


func _send(who: Dictionary, goal: Vector2i) -> void:
	who["path"] = _grid.get_id_path(who["cell"], goal, true)


## Shows the local something. Returns "" if nobody is near, "yes", "no" or "feast".
func show_off(what: String) -> String:
	if is_feast() or _pause > 0.0:
		return ""
	_pause = 0.7
	(guest["anim"] as ProceduralAnimator).trigger_emote(what, 1.2)
	var index: int = partner()
	if index < 0:
		hint = "Geh näher zu einem Bewohner mit einer Blase."
		return ""
	var host: Dictionary = hosts[index]
	(guest["path"] as Array).clear()
	if what != host["wish"]:
		hint = "Das war nicht der Wunsch. Schau auf die Blase."
		(host["anim"] as ProceduralAnimator).trigger_emote("strike", 0.4)
		return "no"
	host["left"] = int(host["left"]) - 1
	(host["anim"] as ProceduralAnimator).trigger_emote(what, 1.4)
	if int(host["left"]) > 0:
		host["wish"] = WISHES[(WISHES.find(str(host["wish"])) + 1) % 3]
		((host["bubble"] as Node3D).get_node("Icon") as Sprite3D).texture = AssetLib.icon(str(host["wish"]), 96)
		hint = "Der Häuptling will noch mehr sehen!"
		return "yes"
	(host["bubble"] as Node3D).visible = false
	var left: int = hosts.size() - friends()
	if left == 0:
		_start_feast()
		return "feast"
	hint = "Ein neuer Freund! Noch %d." % left
	return "yes"


func _start_feast() -> void:
	_feast = 0.0
	_path_mark.visible = false
	hint = "Alle sind deine Freunde. Kommt ans Feuer!"
	var taken: Array = []
	var all: Array = [guest] + hosts
	for i: int in range(all.size()):
		var ang: float = PI * 0.5 + TAU * float(i) / float(all.size())
		var goal: Vector2i = free_near(_grid, _fire + Vector2i((Vector2(cos(ang), sin(ang)) * 3.4).round()), taken, 1.9)
		taken.append(goal)
		_send(all[i], goal)


func _process(delta: float) -> void:
	if guest.is_empty():
		return
	_pause = maxf(0.0, _pause - delta)
	var me: Vector3 = (guest["node"] as Node3D).position
	_move(guest, delta)
	if (guest["path"] as Array).is_empty():
		_path_mark.visible = false
		var near: int = partner()
		if near >= 0:
			_turn(guest, (hosts[near]["node"] as Node3D).position, delta)
	for h: Dictionary in hosts:
		_move(h, delta)
		if (h["path"] as Array).is_empty() and not is_feast() and ((h["node"] as Node3D).position - me).length() < 7.0:
			_turn(h, me, delta)
		var bubble: Node3D = h["bubble"]
		if bubble.visible:
			var close: bool = ((h["node"] as Node3D).position - me).length() < NEAR
			var size: float = (1.25 if close else 0.95) + 0.05 * sin(Time.get_ticks_msec() * 0.004)
			bubble.scale = bubble.scale.lerp(Vector3.ONE * size / (h["node"] as Node3D).scale.x, 1.0 - exp(-10.0 * delta))
	if is_feast():
		var before: float = _feast
		_feast += delta
		for who: Dictionary in [guest] + hosts:
			if (who["path"] as Array).is_empty():
				_turn(who, _spot(_fire), delta)
				if int(before / 2.4) != int(_feast / 2.4) or not who.has("party"):
					who["party"] = true
					(who["anim"] as ProceduralAnimator).trigger_emote("dance" if int(_feast / 2.4) % 2 == 0 else "sing", 2.2)


func _turn(who: Dictionary, at: Vector3, delta: float) -> void:
	var node: Node3D = who["node"]
	var way: Vector3 = at - node.position
	if Vector2(way.x, way.z).length() > 0.05:
		node.rotation.y = lerp_angle(node.rotation.y, atan2(way.x, way.z), 1.0 - exp(-8.0 * delta))


func _move(who: Dictionary, delta: float) -> void:
	var node: Node3D = who["node"]
	var path: Array = who["path"]
	var flat: Vector3 = node.position - Vector3.UP * float(who["hop"])
	var walk: float = SPEED * delta
	while not path.is_empty() and walk > 0.0:
		var goal: Vector3 = _spot(path[0])
		var way: Vector3 = goal - flat
		if way.length() <= walk:
			walk -= way.length()
			flat = goal
			who["cell"] = path.pop_front()
		else:
			flat += way.normalized() * walk
			walk = 0.0
			_turn(who, goal, delta)
	(who["anim"] as ProceduralAnimator).move_speed = SPEED if not path.is_empty() else 0.0
	var cell: Vector2i = Vector2i((Vector2(flat.x, flat.z) + Vector2.ONE * RaidProps.HALF).floor())
	var over: bool = _grid.is_in_boundsv(cell) and _grid.get_point_weight_scale(cell) > 2.0
	who["hop"] = lerpf(float(who["hop"]), 1.35 if over else 0.0, 1.0 - exp(-12.0 * delta))
	node.position = flat + Vector3.UP * float(who["hop"])


## A basket for the village, put down beside the guest, where the camera sees it.
func leave_gift() -> void:
	gave = true
	var basket: Node3D = TribalProps.build_gift_basket()
	var node: Node3D = guest["node"]
	basket.position = node.position + Vector3(1.5, 0.0, 0.3)
	basket.scale = Vector3.ONE * 0.2
	add_child(basket)
	basket.create_tween().tween_property(basket, "scale", Vector3.ONE * 1.9, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	(guest["anim"] as ProceduralAnimator).trigger_emote("charm", 1.0)
	for h: Dictionary in hosts:
		(h["anim"] as ProceduralAnimator).trigger_emote("celebrate", 1.4)
