extends Node3D
## Attack on a stored village: look at it, choose it, send the party in, see the result, watch it again.
## All rules are in RaidBattle, this file only shows them.

const TribalProps: GDScript = preload("res://src/stages/tribal/tribal_props.gd")
const MeshFuse: GDScript = preload("res://src/visual/mesh_fuse.gd")
const GameFeel: GDScript = preload("res://src/visual/game_feel.gd")
const TOOLS: Dictionary = {"warrior": "axe", "thrower": "torch", "runner": "", "shaman": "horn"}
const SHOW: Dictionary = {
	"warrior": ["combat", "Kämpfer", Color(0.96, 0.42, 0.36)],
	"thrower": ["campfire", "Werfer", Color(0.95, 0.72, 0.22)],
	"runner": ["boost", "Flitzer", Color(0.22, 0.82, 0.94)],
	"shaman": ["heart", "Heiler", Color(0.20, 0.84, 0.74)],
}
const HINTS: Dictionary = {
	"warrior": "Kämpfer halten viel aus und brechen Zäune.",
	"thrower": "Werfer zünden aus der Ferne an. Schick Kämpfer voraus.",
	"runner": "Flitzer springen über Zäune und plündern Vorräte.",
	"shaman": "Heiler machen alle in der Nähe gesund.",
}
const STEP: float = 1.0 / float(RaidBattle.TICKS_PER_SEC)
const VIEW: Vector3 = Vector3(0.0, 0.7, 1.6)

var battle: RaidBattle = null
var village: Dictionary = {}
var mode: String = "choose" # choose, fight, replay, over
var chosen: String = "warrior"

var _book: Dictionary = {}
var _record: Dictionary = {}
var _next_order: int = 0
var _owed: float = 0.0
var _speed: float = 1.0
var _shown_dna: int = 0

var _land: Node3D = null
var _houses: Array[Dictionary] = []
var _fighters: Array[Dictionary] = []
var _flying: Array[Node3D] = []
var _effects: Node3D = null
var _border: MeshInstance3D = null

var _cam: Camera3D = null
var _focus: Vector3 = VIEW
var _dist: float = 31.0
var _quake: float = 0.0
var _press_at: Vector2 = Vector2.INF
var _press_for: float = 0.0
var _dragged: bool = false
var _rain: float = 0.0
var _fingers: Dictionary = {}
var _pinch: float = 0.0

var _hud: CanvasLayer = null
var _margin: MarginContainer = null
var _choose_box: PanelContainer = null
var _title: Label = null
var _facts: Label = null
var _past: VBoxContainer = null
var _party: HBoxContainer = null
var _orbs: Dictionary = {}
var _hint: Label = null
var _top: HBoxContainer = null
var _time_chip: Dictionary = {}
var _share_chip: Dictionary = {}
var _stars_chip: Dictionary = {}
var _leave_btn: Button = null
var _speed_btn: Button = null
var _over_box: PanelContainer = null
var _over_title: Label = null
var _over_stars: HBoxContainer = null
var _over_text: Label = null


func _ready() -> void:
	GameState.current_stage = GameState.Stage.RAID
	_build_world()
	_build_ui()
	_book = RaidVillages.open_book()
	_choose(int(_book["pick"]))
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_on_layout_changed({})


func _exit_tree() -> void:
	GameFeel.set_view_line(Vector3.ZERO, Vector3.ZERO, 0.0)


# --- World -------------------------------------------------------------------

func _build_world() -> void:
	var holder: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.72, 0.88)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.adjustment_enabled = true
	env.fog_enabled = true
	LookKit.apply_environment(env, "valley")
	holder.environment = env
	add_child(holder)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, 38.0, 0.0)
	LookKit.apply_sun(sun, "valley")
	add_child(sun)
	LookKit.add_rim_light(self, sun, Color(0.46, 0.60, 1.0), 0.30)
	WorldSky.build(self)
	var light: Dictionary = WorldSky.set_light(0.8, sun.transform.basis.z, Vector3.UP)
	env.ambient_light_color = light["ambient"] as Color
	env.ambient_light_energy = float(light["ambient_energy"])
	_cam = Camera3D.new()
	_cam.fov = 42.0
	add_child(_cam)
	_effects = Node3D.new()
	add_child(_effects)
	_place_camera(1.0)


## Clears the field and puts up the village as it was before the fight.
func _set_up(new_village: Dictionary) -> void:
	if new_village != village:
		if _land != null:
			_land.queue_free()
		_land = RaidProps.build_ground(new_village)
		add_child(_land)
	village = new_village
	battle = RaidBattle.new(village)
	_owed = 0.0
	_next_order = 0
	for list: Array in [_houses, _fighters]:
		for entry: Dictionary in list:
			(entry["node"] as Node3D).queue_free()
		list.clear()
	for node: Node3D in _flying:
		node.queue_free()
	_flying.clear()
	for fx: Node in _effects.get_children():
		fx.queue_free()
	var color: Color = Color.from_string(str(village.get("color", "")), Color(0.9, 0.4, 0.3))
	var guard_dna: Dictionary = CreatureDNA.generate_random_species(int(village.get("looks", 1)), "creature", "random")
	for b: Dictionary in battle.buildings:
		var along: bool = false
		if b["kind"] == "fence":
			var c: Vector2i = b["cell"]
			along = battle._standing(c + Vector2i(0, 1)) >= 0 and battle.buildings[battle._standing(c + Vector2i(0, 1))]["kind"] == "fence" \
				or battle._standing(c - Vector2i(0, 1)) >= 0 and battle.buildings[battle._standing(c - Vector2i(0, 1))]["kind"] == "fence"
		var node: Node3D = RaidProps.build(str(b["kind"]), color, along)
		node.position = RaidProps.world(battle._middle(b))
		if b["kind"] == "hut" or b["kind"] == "sling":
			# Doors look at the fire, slings look outward.
			var turn: float = atan2(-node.position.x, -node.position.z)
			node.rotation.y = turn if b["kind"] == "hut" else turn + PI
		add_child(node)
		var guard: Node3D = null
		var place: Vector3 = RaidProps.guard_place(str(b["kind"]))
		if place.is_finite():
			guard = PartMeshFactory.build_creature_actor(guard_dna)
			MeshFuse.fuse_creature(guard)
			guard.position = place
			guard.scale = Vector3.ONE * 0.75
			node.add_child(guard)
			_give_tool(guard, "drum" if b["kind"] == "drum" else "spear" if b["kind"] == "tower" else "")
		_houses.append({"node": node, "guard": guard, "hp": int(b["hp"]), "shake": 0.0})
	_make_border()


static func _give_tool(actor: Node3D, tool_id: String) -> void:
	if tool_id.is_empty():
		return
	var tool_node: Node3D = TribalProps.build_tool_mesh(tool_id)
	tool_node.position = Vector3(0.58, 0.72, 0.28)
	(actor.get_node("BodyRoot") if actor.has_node("BodyRoot") else actor).add_child(tool_node)


## The line that nobody may land behind.
func _make_border() -> void:
	if _border == null:
		_border = MeshInstance3D.new()
		_border.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.95, 0.75, 0.5)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_border.material_override = mat
		add_child(_border)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: int = RaidBattle.CELL / 2
	for z: int in range(RaidBattle.GRID):
		for x: int in range(RaidBattle.GRID):
			var pos: Vector2i = Vector2i(x, z) * RaidBattle.CELL + Vector2i(half, half)
			if battle.can_deploy(pos):
				continue
			for way: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if not battle.can_deploy(pos + way * RaidBattle.CELL):
					continue
				var side: Vector2i = Vector2i(way.y, way.x)
				# Dashes with a gap at both ends.
				var a: Vector3 = RaidProps.world(pos + way * half - side * 32) + Vector3.UP * 0.09
				var b: Vector3 = RaidProps.world(pos + way * half + side * 32) + Vector3.UP * 0.09
				var wide: Vector3 = Vector3(way.x, 0.0, way.y) * 0.06
				for p: Vector3 in [a - wide, b - wide, b + wide, a - wide, b + wide, a + wide]:
					st.add_vertex(p)
	_border.mesh = st.commit()


# --- Course of a raid --------------------------------------------------------

func _choose(pick: int) -> void:
	_book["pick"] = pick
	# Every third village is one step easier, the others test the highest open level.
	var level: int = maxi(1, int(_book["level"]) - int(pick % 3 == 2))
	_set_up(RaidVillages.make(pick, level))
	_go("choose")


func _attack() -> void:
	_set_up(village)
	_go("fight")


func _watch(record: Dictionary) -> void:
	_record = record
	_set_up(record["village"] as Dictionary)
	_go("replay")


func _go(new_mode: String) -> void:
	mode = new_mode
	_speed = 1.0
	_choose_box.visible = mode == "choose"
	_over_box.visible = mode == "over"
	_top.visible = mode == "fight" or mode == "replay"
	_party.visible = mode == "fight"
	_hint.visible = _top.visible
	_border.visible = mode == "fight"
	_speed_btn.visible = mode == "replay"
	_leave_btn.text = "Rückzug" if mode == "fight" else "Beenden"
	# While fighting, the ground in front of the village stays clear of the buttons.
	_focus = VIEW if mode == "choose" or mode == "over" or LayoutManager.is_portrait else VIEW + Vector3(0.0, 0.0, 2.0)
	_dist = 31.0 if _focus == VIEW else 34.0
	if mode == "choose":
		_fill_choose()
	elif mode == "fight":
		_select("warrior")
	elif mode == "replay":
		_hint.text = "Wiederholung: %s gegen %s" % [str(_record.get("by", "Du")), str(village.get("name", "Dorf"))]
	_refresh_chips()


func _leave_fight() -> void:
	if mode == "replay":
		_finish()
	elif not battle.started():
		_go("choose")
	else:
		battle.give_up()
		_finish()


func _finish() -> void:
	if mode == "fight":
		_record = RaidVillages.note(battle, village, str(GameState.player_handle))
		_book = RaidVillages.open_book()
		_shown_dna = RaidVillages.reward(battle.stars(), battle.percent()) if SharedWorldManager.is_game_live() else 0
		if _shown_dna > 0:
			GameState.add_dna(_shown_dna)
			SaveManager.save_game(GameState.active_save_slot)
		if battle.stars() > 0:
			AudioSynth.play_milestone()
		else:
			AudioSynth.play_player_down()
		for f: Dictionary in _fighters:
			(f["anim"] as ProceduralAnimator).move_speed = 0.0
			if battle.stars() > 0:
				(f["anim"] as ProceduralAnimator).trigger_emote("dance", 4.0)
	else:
		_shown_dna = 0
	_go("over")
	_fill_over(int(_record.get("stars", 0)), int(_record.get("percent", 0)))


func _process(delta: float) -> void:
	if mode == "fight" or mode == "replay":
		_rain_troops(delta)
		if mode == "replay" or battle.started():
			_owed += delta * _speed
		var guard: int = 0
		while _owed >= STEP and not battle.finished and guard < 6:
			_owed -= STEP
			guard += 1
			if mode == "replay":
				_next_order = battle.follow(_record["orders"] as Array, _next_order)
			_show_events()
			battle.step()
			_show_events()
		_owed = minf(_owed, STEP)
		_refresh_chips()
		if battle.finished:
			_show_all(1.0, delta)
			_finish()
	if battle != null:
		_show_all(clampf(_owed / STEP, 0.0, 1.0), delta)
	_place_camera(1.0 - exp(-8.0 * delta))
	_quake = GameFeel.shake(_cam, _quake, delta)


func _rain_troops(delta: float) -> void:
	if mode != "fight" or not _press_at.is_finite() or _dragged or not _fingers.is_empty() and _fingers.size() > 1:
		return
	_press_for += delta
	if _press_for < 0.32:
		return
	_rain -= delta
	if _rain <= 0.0:
		_rain = 0.16
		_drop_troop(_press_at)


func _drop_troop(screen: Vector2) -> void:
	var at: Vector2i = _field_pos(screen)
	if int(battle.left.get(chosen, 0)) <= 0:
		for kind: String in RaidBattle.PARTY:
			if int(battle.left[kind]) > 0:
				_select(kind)
				break
		return
	# Landing in the same spot again puts them side by side.
	at += Vector2i((battle.troops.size() * 37) % 90 - 45, (battle.troops.size() * 53) % 90 - 45) if battle.can_deploy(at) else Vector2i.ZERO
	if battle.deploy(chosen, at):
		_show_events()
		_select(chosen)
	elif not battle.can_deploy(at):
		_hint.text = "Setz deine Leute außerhalb der Linie ab."
		TouchInput.vibrate(12)


func _field_pos(screen: Vector2) -> Vector2i:
	var from: Vector3 = _cam.project_ray_origin(screen)
	var way: Vector3 = _cam.project_ray_normal(screen)
	if way.y > -0.01:
		return Vector2i(-1, -1)
	var hit: Vector3 = from + way * ((RaidProps.GROUND - from.y) / way.y)
	return Vector2i(((Vector2(hit.x, hit.z) + Vector2.ONE * RaidProps.HALF) * float(RaidBattle.CELL)).floor())


# --- Showing the fight -------------------------------------------------------

func _show_all(part: float, delta: float) -> void:
	while _fighters.size() < battle.troops.size():
		_add_fighter(battle.troops[_fighters.size()])
	for i: int in range(_fighters.size()):
		_show_fighter(_fighters[i], battle.troops[i], part, delta)
	for i: int in range(_houses.size()):
		_show_house(_houses[i], battle.buildings[i], delta)
	while _flying.size() > battle.shots.size():
		(_flying.pop_back() as Node3D).queue_free()
	for i: int in range(battle.shots.size()):
		var s: Dictionary = battle.shots[i]
		if i >= _flying.size() or _flying[i].get_meta("kind") != s["kind"]:
			var fresh: Node3D = RaidProps.missile(str(s["kind"]))
			fresh.set_meta("kind", s["kind"])
			add_child(fresh)
			if i < _flying.size():
				_flying[i].queue_free()
				_flying[i] = fresh
			else:
				_flying.append(fresh)
		var t: float = clampf((float(int(s["total"]) - int(s["left"])) + part) / float(s["total"]), 0.0, 1.0)
		var from: Vector3 = RaidProps.world(s["from"]) + Vector3.UP * (2.9 if s["kind"] == "spear" else 1.3)
		var to: Vector3 = RaidProps.world(s["to"]) + Vector3.UP * 0.7
		var arc: float = from.distance_to(to) * (0.42 if s["kind"] == "stone" else 0.2)
		var at: Vector3 = from.lerp(to, t) + Vector3.UP * (arc * 4.0 * t * (1.0 - t))
		var ahead: Vector3 = from.lerp(to, t + 0.04) + Vector3.UP * (arc * 4.0 * (t + 0.04) * (0.96 - t))
		_flying[i].position = at
		if at.distance_to(ahead) > 0.01:
			_flying[i].look_at(ahead, Vector3.UP if absf((ahead - at).normalized().y) < 0.98 else Vector3.RIGHT, true)


func _add_fighter(t: Dictionary) -> void:
	var node: Node3D = PartMeshFactory.build_creature_actor(GameState.outfit_dna)
	MeshFuse.fuse_creature(node)
	_give_tool(node, str(TOOLS[t["kind"]]))
	node.position = RaidProps.world(t["pos"])
	node.rotation.y = atan2(-node.position.x, -node.position.z)
	add_child(node)
	var color: Color = (SHOW[t["kind"]] as Array)[2]
	var ring: MeshInstance3D = TribalProps.build_effect_ring(Color(color, 0.75), 0.46, 0.56, 0.4)
	ring.scale.y = 0.2
	ring.position.y = 0.05
	node.add_child(ring)
	_fighters.append({"node": node, "anim": node.get_node("ProceduralAnimator"), "kind": t["kind"], "drop": 1.0, "gone": 0.0, "at": node.position})


func _show_fighter(f: Dictionary, t: Dictionary, part: float, delta: float) -> void:
	var node: Node3D = f["node"]
	if not node.visible:
		return
	if int(t["hp"]) <= 0:
		# Knocked over, then gone in a puff. Nobody dies in front of the player.
		f["gone"] = float(f["gone"]) + delta * _speed
		node.rotation.x = -minf(1.5, float(f["gone"]) * 5.0)
		if float(f["gone"]) > 0.55:
			node.visible = false
			_puff(node.position + Vector3.UP * 0.4, Color(0.95, 0.95, 1.0, 0.8), 5, 0.6)
		return
	var size: float = 0.80 if f["kind"] == "warrior" else 0.60 if f["kind"] == "runner" else 0.68
	f["drop"] = maxf(0.0, float(f["drop"]) - delta * 3.4)
	var fall: float = float(f["drop"])
	var goal: Vector3 = RaidProps.world(t["was"]).lerp(RaidProps.world(t["pos"]), part)
	var before: Vector3 = f["at"]
	f["at"] = before.lerp(goal, 1.0 - exp(-16.0 * delta))
	var moved: Vector3 = (f["at"] as Vector3) - before
	var hop: float = 0.0
	if f["kind"] == "runner" and _over_fence(t["pos"]):
		hop = 1.35
	f["hop"] = lerpf(float(f.get("hop", 0.0)), hop, 1.0 - exp(-12.0 * delta))
	node.position = (f["at"] as Vector3) + Vector3.UP * (fall * fall * 5.0 + float(f["hop"]))
	node.scale = Vector3.ONE * size * (1.0 - 0.25 * fall)
	var look: Vector3 = moved
	if bool(t["busy"]) and int(t["aim"]) >= 0:
		var prey: int = int(t["block"]) if int(t["block"]) >= 0 else int(t["aim"])
		look = RaidProps.world(battle._middle(battle.buildings[prey])) - node.position
	if Vector2(look.x, look.z).length() > 0.004:
		node.rotation.y = lerp_angle(node.rotation.y, atan2(look.x, look.z), 1.0 - exp(-9.0 * delta))
	var walking: bool = not battle.finished and not bool(t["busy"]) and moved.length() > 0.002
	(f["anim"] as ProceduralAnimator).move_speed = float(RaidBattle.TROOPS[f["kind"]]["speed"]) * 0.16 if walking else 0.0
	GameFeel.update_hp_bar(node, float(t["hp"]) / float(t["max_hp"]), 2.0, 1.2, Color(0.36, 0.92, 0.50))


func _over_fence(pos: Vector2i) -> bool:
	var index: int = battle._standing(battle._cell(pos))
	return index >= 0 and battle.buildings[index]["kind"] == "fence"


func _show_house(h: Dictionary, b: Dictionary, delta: float) -> void:
	var node: Node3D = h["node"]
	if bool(h.get("ruin", false)):
		return
	if int(b["hp"]) <= 0:
		h["ruin"] = true
		_collapse(h, b)
		return
	if int(b["hp"]) < int(h["hp"]):
		h["hp"] = int(b["hp"])
		h["shake"] = 1.0
	if float(h["shake"]) > 0.0:
		h["shake"] = maxf(0.0, float(h["shake"]) - delta * 5.0)
		node.rotation.z = sin(float(h["shake"]) * 14.0) * 0.045 * float(h["shake"])
	var tall: float = {"hut": 3.4, "tower": 3.9, "fire": 3.0, "fence": 1.8}.get(b["kind"], 2.2)
	GameFeel.update_hp_bar(node, float(b["hp"]) / float(b["max_hp"]), tall, 0.9 if b["kind"] == "fence" else 1.7)
	if h["guard"] != null and int(b["aim"]) >= 0 and int(b["aim"]) < battle.troops.size():
		var foe: Vector3 = RaidProps.world(battle.troops[int(b["aim"])]["pos"]) - node.position
		var guard: Node3D = h["guard"]
		guard.rotation.y = lerp_angle(guard.rotation.y, atan2(foe.x, foe.z) - node.rotation.y, 1.0 - exp(-7.0 * delta))


func _collapse(h: Dictionary, b: Dictionary) -> void:
	var node: Node3D = h["node"]
	GameFeel.update_hp_bar(node, 0.0, 2.0)
	var big: bool = b["kind"] != "fence"
	_puff(node.position + Vector3.UP * 0.5, Color(0.86, 0.76, 0.62, 0.85), 10 if big else 4, 1.5 if big else 0.7)
	if big:
		_quake = maxf(_quake, 0.34 if b["kind"] == "fire" else 0.2)
		TouchInput.vibrate(22)
	var fall: Tween = create_tween().set_parallel()
	fall.tween_property(node, "scale", Vector3(node.scale.x * 1.08, 0.02, node.scale.z * 1.08), 0.38 if big else 0.22).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.tween_property(node, "rotation:z", 0.16, 0.36)
	fall.chain().tween_callback(node.hide)
	if big:
		var rest: Node3D = RaidProps.rubble()
		rest.position = node.position
		rest.rotation.y = float(int(b["cell"].x) * 7 % 6)
		rest.scale = Vector3.ONE * 0.62 * float(b["size"])
		_effects.add_child(rest)


func _show_events() -> void:
	for e: Array in battle.events:
		match str(e[0]):
			"land":
				var t: Dictionary = battle.troops[int(e[1])]
				_puff(RaidProps.world(t["pos"]) + Vector3.UP * 0.15, Color(0.90, 0.84, 0.66, 0.7), 5, 0.7)
				AudioSynth.play_snap()
			"strike":
				if int(e[1]) < _fighters.size():
					var f: Dictionary = _fighters[int(e[1])]
					(f["anim"] as ProceduralAnimator).trigger_emote("strike", 0.45)
				if int(e[1]) % 3 == 0:
					AudioSynth.play_bite()
			"shot":
				if e[1] == "stone":
					AudioSynth.play_dodge()
			"land_shot":
				var at: Vector3 = RaidProps.world(e[2]) + Vector3.UP * 0.5
				if e[1] == "stone":
					_wave(at, Color(0.86, 0.80, 0.70, 0.8), float(RaidBattle.BUILDINGS["sling"]["splash"]) * 0.01)
					_puff(at, Color(0.80, 0.72, 0.60, 0.8), 6, 0.9)
					_quake = maxf(_quake, 0.08)
				elif e[1] == "torch":
					_puff(at + Vector3.UP * 0.4, Color(1.0, 0.56, 0.16, 0.9), 4, 0.7)
			"boom":
				var drum: Dictionary = battle.buildings[int(e[1])]
				_wave(RaidProps.world(battle._middle(drum)) + Vector3.UP * 0.4, Color(1.0, 0.80, 0.36, 0.8), float(RaidBattle.BUILDINGS["drum"]["reach"]) * 0.01)
			"heal":
				var healer: Dictionary = battle.troops[int(e[1])]
				_wave(RaidProps.world(healer["pos"]) + Vector3.UP * 0.2, Color(0.36, 1.0, 0.72, 0.55), float(RaidBattle.TROOPS["shaman"]["heals"]) * 0.01)
				if int(e[1]) < _fighters.size():
					(_fighters[int(e[1])]["anim"] as ProceduralAnimator).trigger_emote("sing", 0.8)
			"down":
				AudioSynth.play_hurt()
			"ruin":
				if battle.buildings[int(e[1])]["kind"] == "fence":
					AudioSynth.play_snap()
				else:
					AudioSynth.play_build()
	battle.events.clear()


func _wave(at: Vector3, color: Color, reach: float) -> void:
	var ring: MeshInstance3D = TribalProps.build_effect_ring(color, 0.86, 1.0, 0.6)
	ring.position = at
	ring.scale = Vector3(0.2, 0.3, 0.2)
	_effects.add_child(ring)
	var grow: Tween = ring.create_tween().set_parallel()
	grow.tween_property(ring, "scale", Vector3(reach, 0.3, reach), 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	grow.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.5).set_ease(Tween.EASE_IN)
	grow.chain().tween_callback(ring.queue_free)


func _puff(at: Vector3, color: Color, count: int, spread: float) -> void:
	for i: int in range(count):
		var ball: MeshInstance3D = MeshInstance3D.new()
		var quad: QuadMesh = QuadMesh.new()
		ball.mesh = quad
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ball.material_override = LookKit.make_glow_sprite(color, false)
		ball.position = at
		var size: float = spread * randf_range(0.7, 1.2)
		ball.scale = Vector3.ONE * size * 0.4
		_effects.add_child(ball)
		var ang: float = float(i) * TAU / float(count) + randf() * 0.7
		var life: float = randf_range(0.45, 0.8)
		var move: Tween = ball.create_tween().set_parallel()
		move.tween_property(ball, "position", at + Vector3(cos(ang) * spread, randf_range(0.3, 1.0) * spread, sin(ang) * spread), life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		move.tween_property(ball, "scale", Vector3.ONE * size * 1.3, life)
		move.tween_property(ball.material_override, "albedo_color:a", 0.0, life).set_ease(Tween.EASE_IN)
		move.chain().tween_callback(ball.queue_free)


# --- Camera and fingers ------------------------------------------------------

func _place_camera(ease_by: float) -> void:
	var tilt: float = deg_to_rad(52.0)
	var far: float = _dist
	var vp: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16.0, 9.0)
	# Upright screens show the whole width of the field from further away.
	far *= clampf(1.55 / maxf(0.2, vp.x / vp.y), 1.0, 2.15)
	var goal: Vector3 = _focus + Vector3(0.0, sin(tilt), cos(tilt)) * far
	if mode == "choose":
		# Room for the card with the village on it.
		goal += Vector3(-5.0, 0.0, 0.0) if vp.x > vp.y else Vector3(0.0, 0.0, 9.0)
	_cam.position = goal if ease_by >= 1.0 else _cam.position.lerp(goal, ease_by)
	_cam.rotation = Vector3(-tilt, 0.0, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if mode == "choose" or mode == "over":
		return
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			_fingers[touch.index] = touch.position
		else:
			_fingers.erase(touch.index)
		if _fingers.size() >= 2:
			_press_at = Vector2.INF
			_pinch = _finger_gap()
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if _fingers.has(drag.index):
			_fingers[drag.index] = drag.position
		if _fingers.size() >= 2 and _pinch > 1.0:
			var gap: float = _finger_gap()
			_zoom(_pinch / maxf(1.0, gap))
			_pinch = gap
	elif event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.button_index == MOUSE_BUTTON_WHEEL_UP and click.pressed:
			_zoom(0.92)
		elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN and click.pressed:
			_zoom(1.08)
		elif click.button_index == MOUSE_BUTTON_LEFT:
			if click.pressed:
				_press_at = click.position
				_press_for = 0.0
				_rain = 0.0
				_dragged = false
			else:
				if _press_at.is_finite() and not _dragged and _press_for < 0.32 and mode == "fight":
					_drop_troop(click.position)
				_press_at = Vector2.INF
	elif event is InputEventMouseMotion and _press_at.is_finite():
		var move: InputEventMouseMotion = event
		if _press_for >= 0.32 and not _dragged:
			# Already dropping troops: the finger draws the line they land on.
			_press_at = move.position
		elif _dragged or move.position.distance_to(_press_at) > 14.0:
			_dragged = true
			var scale_by: float = _dist * 0.0016
			_focus.x = clampf(_focus.x - move.relative.x * scale_by, -12.0, 12.0)
			_focus.z = clampf(_focus.z - move.relative.y * scale_by * 1.2, -11.0, 13.0)


func _finger_gap() -> float:
	var at: Array = _fingers.values()
	return (at[0] as Vector2).distance_to(at[1] as Vector2)


func _zoom(factor: float) -> void:
	_dist = clampf(_dist * factor, 14.0, 38.0)


# --- Surface -----------------------------------------------------------------

func _build_ui() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 10
	add_child(_hud)
	_margin = MarginContainer.new()
	_margin.theme = UITheme.build_global_theme()
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_margin)

	_choose_box = _panel()
	_choose_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_choose_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_margin.add_child(_choose_box)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.custom_minimum_size.x = 268.0
	rows.add_theme_constant_override("separation", 8)
	_choose_box.add_child(rows)
	_title = _label("", 23, UITheme.TEXT_PRIMARY, true)
	rows.add_child(_title)
	_facts = _label("", 14, UITheme.TEXT_MUTED)
	rows.add_child(_facts)
	var go: Button = UITheme.make_primary_button("Angreifen", Vector2(0.0, 52.0), "combat")
	go.pressed.connect(_attack)
	rows.add_child(go)
	var pair: HBoxContainer = HBoxContainer.new()
	pair.add_theme_constant_override("separation", 8)
	rows.add_child(pair)
	var other: Button = UITheme.make_secondary_button("Anderes Dorf", Vector2(0.0, 46.0))
	other.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	other.pressed.connect(func() -> void: _choose(int(_book["pick"]) + 1))
	pair.add_child(other)
	var home: Button = UITheme.make_secondary_button("Menü", Vector2(84.0, 46.0))
	home.pressed.connect(func() -> void: GameState.go_to_stage(GameState.Stage.MAIN_MENU))
	pair.add_child(home)
	_past = VBoxContainer.new()
	_past.add_theme_constant_override("separation", 6)
	rows.add_child(_past)

	_top = HBoxContainer.new()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_top.add_theme_constant_override("separation", 6)
	_margin.add_child(_top)
	_time_chip = GloopHUD.make_compact_stat_chip("timeline", "2:00", UITheme.ACCENT_AMBER)
	_share_chip = GloopHUD.make_compact_stat_chip("campfire", "0 %", UITheme.ACCENT_RED)
	_stars_chip = GloopHUD.make_compact_stat_chip("star", "0/3", UITheme.ACCENT_AMBER)
	for chip: Dictionary in [_time_chip, _share_chip, _stars_chip]:
		_top.add_child(chip["panel"] as Control)
	_leave_btn = UITheme.make_secondary_button("Rückzug", Vector2(96.0, 42.0))
	_leave_btn.pressed.connect(_leave_fight)
	_top.add_child(_leave_btn)
	_speed_btn = UITheme.make_secondary_button("Tempo 1×", Vector2(104.0, 42.0))
	_speed_btn.pressed.connect(func() -> void:
		_speed = 1.0 if _speed >= 4.0 else _speed * 2.0
		_speed_btn.text = "Tempo %d×" % int(_speed)
	)
	_top.add_child(_speed_btn)

	var foot: VBoxContainer = VBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.size_flags_vertical = Control.SIZE_SHRINK_END
	foot.add_theme_constant_override("separation", 6)
	_margin.add_child(foot)
	_hint = _label("", 14, UITheme.TEXT_PRIMARY)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_color_override("font_outline_color", Color(0.01, 0.05, 0.09, 0.8))
	_hint.add_theme_constant_override("outline_size", 6)
	foot.add_child(_hint)
	_party = HBoxContainer.new()
	_party.alignment = BoxContainer.ALIGNMENT_CENTER
	_party.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party.add_theme_constant_override("separation", 14)
	foot.add_child(_party)
	for kind: String in RaidBattle.PARTY:
		var look: Array = SHOW[kind]
		var cell: VBoxContainer = VBoxContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_theme_constant_override("separation", 0)
		var orb: Button = UITheme.make_action_orb(str(look[0]), "", look[2] as Color, 60.0)
		orb.pressed.connect(_select.bind(kind))
		cell.add_child(orb)
		var count: Label = _label("", 13, UITheme.TEXT_PRIMARY)
		count.autowrap_mode = TextServer.AUTOWRAP_OFF
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.add_theme_color_override("font_outline_color", Color(0.01, 0.05, 0.09, 0.8))
		count.add_theme_constant_override("outline_size", 5)
		cell.add_child(count)
		_party.add_child(cell)
		_orbs[kind] = {"orb": orb, "count": count}

	_over_box = _panel()
	_over_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_over_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_margin.add_child(_over_box)
	var over: VBoxContainer = VBoxContainer.new()
	over.custom_minimum_size.x = 300.0
	over.add_theme_constant_override("separation", 10)
	_over_box.add_child(over)
	_over_title = _label("", 25, UITheme.TEXT_PRIMARY, true)
	_over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over.add_child(_over_title)
	_over_stars = HBoxContainer.new()
	_over_stars.alignment = BoxContainer.ALIGNMENT_CENTER
	_over_stars.add_theme_constant_override("separation", 10)
	over.add_child(_over_stars)
	for i: int in range(3):
		var star: TextureRect = TextureRect.new()
		star.texture = AssetLib.icon("star", 96)
		star.custom_minimum_size = Vector2(48.0, 48.0)
		star.pivot_offset = Vector2(24.0, 24.0)
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_over_stars.add_child(star)
	_over_text = _label("", 14, UITheme.TEXT_MUTED)
	_over_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over.add_child(_over_text)
	var again: Button = UITheme.make_primary_button("Weiter", Vector2(0.0, 50.0), "play")
	again.pressed.connect(func() -> void: _choose(int(_book["pick"])))
	over.add_child(again)
	var both: HBoxContainer = HBoxContainer.new()
	both.add_theme_constant_override("separation", 8)
	over.add_child(both)
	var repeat: Button = UITheme.make_secondary_button("Wiederholung", Vector2(0.0, 46.0))
	repeat.pressed.connect(func() -> void: _watch(_record))
	var retry: Button = UITheme.make_secondary_button("Nochmal", Vector2(0.0, 46.0))
	retry.pressed.connect(_attack)
	for b: Button in [repeat, retry]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		both.add_child(b)


func _panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var glass: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.90), Color(0.34, 0.88, 0.94, 0.36), 22, 1)
	glass.set_content_margin_all(14.0)
	panel.add_theme_stylebox_override("panel", glass)
	return panel


static func _label(line: String, font_size: int, tone: Color, display: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = line
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", UITheme.get_display_font(650) if display else UITheme.get_ui_font(650))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tone)
	return label


func _fill_choose() -> void:
	_title.text = str(village["name"])
	var parts: PackedStringArray = PackedStringArray()
	for entry: Array in [["tower", "Turm", "Türme"], ["sling", "Schleuder", "Schleudern"], ["drum", "Trommel", "Trommeln"], ["store", "Vorrat", "Vorräte"]]:
		var n: int = RaidVillages.count(village, str(entry[0]))
		if n > 0:
			parts.append("%d %s" % [n, entry[1] if n == 1 else entry[2]])
	_facts.text = "Stufe %d · Häuptling %s\n%s\nBeute: bis zu %d DNA. Niemand verliert dabei etwas." % [int(village["level"]), str(village["chief"]), ", ".join(parts), RaidVillages.reward(3, 100)]
	for old: Node in _past.get_children():
		old.queue_free()
	var raids: Array = _book["raids"]
	var room: int = 1 if get_viewport().get_visible_rect().size.y < 420.0 else 2
	for record: Dictionary in raids.slice(0, room):
		var line: String = "%s · %d★ · %d %%" % [str((record["village"] as Dictionary).get("name", "Dorf")), int(record.get("stars", 0)), int(record.get("percent", 0))]
		var btn: Button = UITheme.make_secondary_button(line, Vector2(0.0, 42.0), "play")
		btn.pressed.connect(_watch.bind(record))
		_past.add_child(btn)


func _fill_over(stars: int, percent: int) -> void:
	_over_title.text = ["Abgewehrt!", "Guter Überfall", "Starker Überfall", "Volltreffer!"][clampi(stars, 0, 3)]
	_over_text.text = "%d %% von %s zerstört." % [percent, str(village["name"])]
	if _shown_dna > 0:
		_over_text.text += " +%d DNA" % _shown_dna
	for i: int in range(3):
		var star: TextureRect = _over_stars.get_child(i) as TextureRect
		star.modulate = Color.WHITE if i < stars else Color(0.35, 0.45, 0.55, 0.45)
		star.scale = Vector2.ONE
		if i < stars:
			star.scale = Vector2.ZERO
			star.create_tween().tween_property(star, "scale", Vector2.ONE, 0.45).set_delay(0.2 + 0.22 * float(i)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


func _select(kind: String) -> void:
	chosen = kind
	_hint.text = str(HINTS[kind])
	for k: String in _orbs:
		var orb: Button = _orbs[k]["orb"]
		var n: int = int(battle.left.get(k, 0)) if battle != null else 0
		(_orbs[k]["count"] as Label).text = "%s %d" % [str((SHOW[k] as Array)[1]), n]
		orb.disabled = n <= 0
		(orb.get_parent() as Control).modulate.a = 1.0 if n > 0 else 0.4
	var waiting: bool = battle != null and battle.left.values().any(func(n: int) -> bool: return n > 0)
	_party.visible = mode == "fight" and waiting
	_border.visible = _party.visible
	_hint.visible = _party.visible or mode == "replay"
	for k: String in _orbs:
		var orb: Button = _orbs[k]["orb"]
		var n: int = int(battle.left.get(k, 0)) if battle != null else 0
		UITheme.set_orb_active(orb, k == kind and n > 0, (SHOW[k] as Array)[2] as Color)


func _refresh_chips() -> void:
	if battle == null or _time_chip.is_empty():
		return
	var secs: int = battle.seconds_left()
	GloopHUD.update_stat_chip(_time_chip, "%d:%02d" % [secs / 60, secs % 60])
	GloopHUD.update_stat_chip(_share_chip, "%d %%" % battle.percent())
	GloopHUD.update_stat_chip(_stars_chip, "%d/3" % battle.stars())


func _on_layout_changed(_info: Dictionary) -> void:
	LayoutManager.apply_safe_margins(_margin, 14)
	var upright: bool = LayoutManager.is_portrait
	_choose_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if upright else Control.SIZE_SHRINK_BEGIN
	_choose_box.size_flags_vertical = Control.SIZE_SHRINK_END if upright else Control.SIZE_SHRINK_CENTER
