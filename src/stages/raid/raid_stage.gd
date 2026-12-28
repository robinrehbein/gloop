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
## Beside the field, upright phones only show what stands behind it.
const POLE: Vector3 = Vector3(15.6, 0.0, -2.8)
const POLE_UPRIGHT: Vector3 = Vector3(1.5, 0.0, -17.5)
const VIEW: Vector3 = Vector3(0.0, 0.7, 1.6)

var battle: RaidBattle = null
var village: Dictionary = {}
var mode: String = "choose" # choose, home, visit, fight, replay, over
var chosen: String = "warrior"

var _book: Dictionary = {}
var _record: Dictionary = {}
var _next_order: int = 0
var _owed: float = 0.0
var _speed: float = 1.0
var _shown_dna: int = 0
var _shown_fame: int = 0
var _new_rank: String = ""

## Where the village on show comes from: bot, online, home (a trial against the own one).
var _source: String = "bot"
var _targets: Array = []
var _target: Dictionary = {}
var _online_note: String = ""
var _asking: bool = false
var _invited: Dictionary = {} # Village of a guest that was welcomed, the first one on show.
var _revenge: Dictionary = {} # Player id -> village of somebody who raided this one

var _drawing: bool = false # The finger draws or removes fences.
var _erase: bool = false
var _held: int = -1
var _held_off: Vector2 = Vector2.ZERO
var _held_at: Vector2i = Vector2i.ZERO
var _last_cell: Vector2i = Vector2i(-1, -1)
var _plate: MeshInstance3D = null
var _home_bar: HFlowContainer = null
var _fence_btn: Button = null
var _go_btn: Button = null
var _other_btn: Button = null
var _menu_btn: Button = null
var _source_btn: Button = null
var _held_dna: int = 0 # For the raid that is being watched, paid when it is watched first.
var _by_boat: bool = false # Came from the tribal phase and goes back there.
var _retry_btn: Button = null
var _revenge_btn: Button = null
var _consent: OnlineConsent = null

var _visit: RaidVisit = null
var _visit_btn: Button = null
var _visit_top: HBoxContainer = null
var _visit_bar: HBoxContainer = null
var _friends_chip: Dictionary = {}
var _gift_btn: Button = null
var _bye_btn: Button = null

## Fame among other players as the server counts it, {} without one.
var _league: Dictionary = {}
var _rank_btn: Button = null
var _rank_box: PanelContainer = null
var _rank_rows: VBoxContainer = null
var _rank_text: Label = null
var _pole: Node3D = null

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
var _top: HFlowContainer = null
var _time_chip: Dictionary = {}
var _share_chip: Dictionary = {}
var _stars_chip: Dictionary = {}
var _leave_btn: Button = null
var _speed_btn: Button = null
var _over_box: PanelContainer = null
var _over_title: Label = null
var _over_stars: HBoxContainer = null
var _over_text: Label = null


## Everything is in place; before that nothing may run, see StageBreath.
var built: bool = false
var _setup_id: int = 0


func _ready() -> void:
	GameState.current_stage = GameState.Stage.RAID
	_by_boat = GameState.previous_stage == GameState.Stage.TRIBAL
	_build_world()
	await StageBreath.pause()
	if not is_inside_tree():
		return
	_build_ui()
	await StageBreath.pause()
	if not is_inside_tree():
		return
	_book = RaidVillages.open_book()
	await _choose(int(_book["pick"]))
	if not is_inside_tree():
		return
	var news: Array = VillageWatch.news(_book)
	if _by_boat and news.is_empty() and _book.get("invite") is Dictionary:
		_invited = VillageGuests.take_invite(_book)
		RaidVillages.save_book(_book)
	var should_ask: bool = false
	if bool(_book["shared"]) and SharedWorldManager.online_enabled:
		if _by_boat and not str(_invited.get("id", "")).is_empty():
			_targets = [_invited]
			await _show_target()
			should_ask = true
		elif _by_boat:
			# Whoever came by boat wants to see other players first.
			await _switch_source()
			should_ask = _targets.is_empty()
		else:
			should_ask = true
	if not is_inside_tree():
		return
	if not _invited.is_empty() and str(_invited["id"]).is_empty():
		_source = "bot"
		if not await _set_up(_invited["village"] as Dictionary):
			return
		_go("choose")
	if _by_boat and not news.is_empty():
		# The messenger at the boat brought the player here to see this.
		await _watch(news[0])
		if not is_inside_tree():
			return
	await StageBreath.pause()
	if not is_inside_tree():
		return
	LayoutManager.layout_changed.connect(_on_layout_changed)
	_on_layout_changed({})
	built = true
	if should_ask:
		_ask_villages()


func _exit_tree() -> void:
	_report_visit()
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
func _set_up(new_village: Dictionary) -> bool:
	_setup_id += 1
	var my_id: int = _setup_id
	if new_village != village:
		var new_land: Node3D = await RaidProps.build_ground(new_village)
		if not is_inside_tree() or my_id != _setup_id:
			if is_instance_valid(new_land):
				new_land.free()
			return false
		if _land != null:
			_land.queue_free()
		_land = new_land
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
	for b: Dictionary in battle.buildings:
		_add_house(b, color, _guard_dna())
		await StageBreath.pause()
		if not is_inside_tree() or my_id != _setup_id:
			return false
	_make_border()
	_put_up_pole()
	return true


func _guard_dna() -> Dictionary:
	if village.get("guard") is Dictionary and not (village["guard"] as Dictionary).is_empty():
		return CreatureDNA.sanitize((village["guard"] as Dictionary).duplicate(true))
	return CreatureDNA.generate_random_species(int(village.get("looks", 1)), "creature", "random")


func _add_house(b: Dictionary, color: Color, guard_dna: Dictionary) -> void:
	var node: Node3D = RaidProps.build(str(b["kind"]), color)
	add_child(node)
	_stand(node, b)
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


func _is_fence(cell: Vector2i) -> bool:
	var index: int = battle._standing(cell)
	return index >= 0 and battle.buildings[index]["kind"] == "fence"


func _stand(node: Node3D, b: Dictionary) -> void:
	node.position = RaidProps.world(battle._middle(b))
	var c: Vector2i = b["cell"]
	match str(b["kind"]):
		"fence":
			node.rotation.y = PI * 0.5 if _is_fence(c + Vector2i(0, 1)) or _is_fence(c - Vector2i(0, 1)) else 0.0
		"hut":
			# Doors look at the fire, slings look outward.
			node.rotation.y = atan2(-node.position.x, -node.position.z)
		"sling":
			node.rotation.y = atan2(-node.position.x, -node.position.z) + PI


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
	var level: int = maxi(1, int(_book["level"]) - maxi(int(pick % 3 == 2), RaidFame.ease(_book)))
	_source = "bot"
	if not await _set_up(RaidVillages.make(pick, level)):
		return
	_go("choose")


## Back to where the fight was started from.
func _next() -> void:
	if _source == "home":
		await _open_home()
	elif _source == "online":
		await _show_target()
	else:
		await _choose(int(_book["pick"]))


func _on_go() -> void:
	if _source == "online" and _target.is_empty():
		_join()
	else:
		await _attack()


func _attack() -> void:
	if not await _set_up(village):
		return
	_go("fight")


# --- Villages of others ------------------------------------------------------

func _show_target() -> void:
	_source = "online"
	_target = _targets[0] if not _targets.is_empty() and bool(_book["shared"]) and SharedWorldManager.online_enabled else {}
	if not await _set_up(_target["village"] if not _target.is_empty() else RaidHome.village(_book)):
		return
	_go("choose")


func _other_village() -> void:
	if _source == "bot":
		await _choose(int(_book["pick"]) + 1)
	elif _targets.size() > 1:
		_targets.push_back(_targets.pop_front())
		await _show_target()
	else:
		_ask_villages()


func _switch_source() -> void:
	if _source == "online":
		await _choose(int(_book["pick"]))
		return
	_online_note = ""
	await _show_target()
	if built and bool(_book["shared"]) and SharedWorldManager.online_enabled and _targets.is_empty():
		_ask_villages()


## The own village only goes to the server after this tap.
func _join() -> void:
	if not SharedWorldManager.is_game_live():
		_online_note = "Fang zuerst ein Spiel an, dann kannst du mitmachen."
		_fill_choose()
		return
	if not SharedWorldManager.online_enabled:
		if _consent == null:
			_consent = OnlineConsent.new()
			_hud.add_child(_consent)
			_consent.answered.connect(func(agreed: bool) -> void:
				if agreed:
					SharedWorldManager.set_online_enabled(true)
					_join()
			)
		_consent.ask(SharedWorldManager.server_url)
		return
	_book["shared"] = true
	RaidVillages.save_book(_book)
	_ask_villages()


func _ask_villages() -> void:
	if _asking:
		return
	_asking = true
	_online_note = "Suche Dörfer …"
	if mode == "choose":
		_fill_choose()
	# The first contact with a server needs a moment until there is an account.
	for i: int in range(40):
		if SharedWorldManager.has_online_data():
			break
		await get_tree().create_timer(0.25).timeout
		if not is_inside_tree():
			return
	var question: Dictionary = {"village": RaidHome.plan(RaidHome.village(_book))}
	var answer: Dictionary = await SharedWorldManager.ask_server("/v1/raid/sync", question)
	if int(answer.get("code", 0)) == 401 and is_inside_tree():
		# The server forgot this account: the normal sync gets a new one.
		SharedWorldManager.sync_now()
		await get_tree().create_timer(3.0).timeout
		if is_inside_tree():
			answer = await SharedWorldManager.ask_server("/v1/raid/sync", question)
	if not is_inside_tree():
		return
	_asking = false
	if answer.get("ok") != true:
		_online_note = "Der Server antwortet nicht. Bot-Dörfer gehen immer."
	else:
		_take_villages(answer)
	if mode == "choose" and _source == "online":
		await _show_target()
	elif mode == "choose":
		_fill_choose()


func _take_villages(answer: Dictionary) -> void:
	_targets = _read_targets(answer.get("targets"))
	if not str(_invited.get("id", "")).is_empty():
		_targets = _targets.filter(func(t: Dictionary) -> bool: return t["id"] != _invited["id"])
		_targets.push_front(_invited)
	_league = RaidFame.from_server(answer.get("fame"), str(GameState.player_handle))
	_revenge.clear()
	# An older server knows no revenge, then there are just no buttons for it.
	for theirs: Dictionary in _read_targets(answer.get("revenge")):
		theirs["revenge"] = true
		_revenge[theirs["id"]] = theirs
	_online_note = "Gerade ist kein anderes Dorf frei. Schau später wieder vorbei." if _targets.is_empty() else ""
	VillageWatch.take(_book, RaidHome.defences(answer.get("raids")))
	VillageGuests.take(_book, answer.get("guests"))
	RaidVillages.save_book(_book)
	if mode == "over":
		_revenge_btn.visible = _can_avenge(_record)


static func _read_targets(raw: Variant) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entry: Variant in raw as Array if raw is Array else []:
		if entry is Dictionary:
			var e: Dictionary = entry
			var theirs: Dictionary = RaidHome.from_server(e.get("village"), e.get("look"))
			if not theirs.is_empty():
				found.append({"id": str(e.get("id", "")), "rev": int(e.get("rev", 0)), "handle": str(e.get("handle", "@Gloop")).left(32), "village": theirs, "fame": clampi(int(e.get("fame", 0)), 0, RaidFame.MOST)})
	return found


func _can_avenge(record: Dictionary) -> bool:
	if record.get("back") is Dictionary:
		return VillageWatch.is_open(_book, record)
	return record.get("defence") == true and _revenge.has(str(record.get("from", ""))) and bool(_book["shared"]) and SharedWorldManager.online_enabled


## Shows the village of the attacker, ready to be raided back.
func _avenge(record: Dictionary) -> void:
	_note_watched(record)
	if record.get("back") is Dictionary:
		_source = "bot"
		if not await _set_up(record["back"] as Dictionary):
			return
		_go("choose")
		return
	var theirs: Dictionary = _revenge[str(record["from"])]
	_targets = _targets.filter(func(t: Dictionary) -> bool: return t["id"] != theirs["id"])
	_targets.push_front(theirs)
	await _show_target()


# --- As a guest --------------------------------------------------------------

func _start_visit() -> void:
	if not await _set_up(village):
		return
	_visit = RaidVisit.new()
	add_child(_visit)
	_visit.begin(battle, _guard_dna())
	_gift_btn.visible = _source == "online" and not _target.is_empty()
	_gift_btn.disabled = RaidVisit.is_noted(_book, "gift", _visit_key(), _today())
	_bye_btn.text = "Gehen"
	_go("visit")
	_cam.position = _camera_goal()
	if _source == "online" and not _target.is_empty():
		SharedWorldManager.report_encounter(str(_target["id"]), "visited")


func _visit_key() -> String:
	return RaidVisit.note_key(village, str(_target.get("id", "")) if _source == "online" else "")


static func _today() -> int:
	return int(Time.get_unix_time_from_system()) / 86400


## The other player sees the guest at the own fire, if there was more than a look around.
func _report_visit() -> void:
	if _visit == null or _source != "online" or _target.is_empty() or (_visit.friends() == 0 and not _visit.gave):
		return
	SharedWorldManager.send_report("/v1/raid/visit", {"target_id": _target["id"], "friends": _visit.friends(), "gift": _visit.gave})


func _end_visit() -> void:
	_report_visit()
	_visit.queue_free()
	_visit = null
	if _source == "online":
		await _show_target()
	else:
		_go("choose")


func _show_off(what: String) -> void:
	var before: int = _visit.partner()
	var answer: String = _visit.show_off(what)
	if what == "sing":
		AudioSynth.play_sing(1.0)
	elif not answer.is_empty():
		AudioSynth.play_vocal("happy" if answer != "no" else "sad")
	if answer == "yes" or answer == "feast":
		_puff((_visit.hosts[before]["node"] as Node3D).position + Vector3.UP * 1.6, Color(1.0, 0.55, 0.68, 0.9), 7, 1.0)
		TouchInput.vibrate(18)
	if answer == "feast":
		_feast()
	_refresh_visit()


func _feast() -> void:
	AudioSynth.play_milestone()
	_bye_btn.text = "Weiter"
	for h: Dictionary in _houses:
		if h["guard"] != null:
			((h["guard"] as Node3D).get_node("ProceduralAnimator") as ProceduralAnimator).trigger_emote("dance", 6.0)
	if RaidVisit.is_noted(_book, "friends", _visit_key(), _today()):
		return
	RaidVisit.note(_book, "friends", _visit_key(), _today())
	if _source == "bot":
		VillageGuests.remember(_book, village, int(Time.get_unix_time_from_system()))
	RaidVillages.save_book(_book)
	if _source == "online" and not _target.is_empty():
		SharedWorldManager.report_encounter(str(_target["id"]), "befriended")
	if SharedWorldManager.is_game_live():
		GameState.add_dna(RaidVisit.FEAST_DNA)
		SaveManager.save_game(GameState.active_save_slot)
		_visit.hint = "Alle sind deine Freunde: +%d DNA. Kommt ans Feuer!" % RaidVisit.FEAST_DNA


## The gift is the guest's own DNA, once a day for each village.
func _give() -> void:
	if not SharedWorldManager.is_game_live() or not GameState.spend_dna(RaidVisit.GIFT_DNA):
		_visit.hint = "Für ein Geschenk brauchst du %d DNA." % RaidVisit.GIFT_DNA
		_refresh_visit()
		return
	RaidVisit.note(_book, "gift", _visit_key(), _today())
	RaidVillages.save_book(_book)
	SaveManager.save_game(GameState.active_save_slot)
	SharedWorldManager.report_encounter(str(_target["id"]), "gift", RaidVisit.GIFT_DNA)
	_gift_btn.disabled = true
	_visit.leave_gift()
	_visit.hint = "%s findet dein Geschenk beim nächsten Spielen." % str(_target["handle"])
	AudioSynth.play_dna()
	_refresh_visit()


func _refresh_visit() -> void:
	_hint.text = _visit.hint
	GloopHUD.update_stat_chip(_friends_chip, "%d/%d" % [_visit.friends(), _visit.hosts.size()])
	_visit_bar.visible = not _visit.is_feast()


func _visit_tap(screen: Vector2) -> void:
	var from: Vector3 = _cam.project_ray_origin(screen)
	var way: Vector3 = _cam.project_ray_normal(screen)
	# A tap on a head or a bubble means the one standing below it.
	for h: Dictionary in _visit.hosts:
		var at: Vector3 = (h["node"] as Node3D).position
		for up: float in [0.8, 2.0]:
			if int(h["left"]) > 0 and _cam.unproject_position(at + Vector3.UP * up).distance_to(screen) < 34.0:
				_visit.walk_to(at)
				return
	if way.y < -0.01:
		_visit.walk_to(from + way * ((RaidProps.GROUND - from.y) / way.y))


# --- Own village -------------------------------------------------------------

func _open_home() -> void:
	_source = "home"
	_drawing = false
	if not await _set_up(RaidHome.village(_book)):
		return
	_go("home")


func _close_home() -> void:
	if bool(_book["shared"]) and SharedWorldManager.online_enabled:
		_ask_villages()
	await _choose(int(_book["pick"]))


func _keep_home() -> void:
	_book["home"] = village["items"]
	RaidVillages.save_book(_book)


func _shuffle_home() -> void:
	_book["home"] = RaidVillages.make(randi_range(1, 99999), int(_book["level"]))["items"]
	RaidVillages.save_book(_book)
	if not await _set_up(RaidHome.village(_book)):
		return
	_refresh_home()
	AudioSynth.play_build()


func _refresh_home() -> void:
	var spare: int = int(RaidHome.stock(int(village["level"]))["fence"]) - RaidVillages.count(village, "fence")
	_fence_btn.visible = int(RaidHome.stock(int(village["level"]))["fence"]) > 0
	_fence_btn.text = "Häuser rücken" if _drawing else "Zaun ziehen"
	_hint.text = "Zieh Gebäude mit dem Finger an ihren Platz."
	if _drawing:
		_hint.text = "Zieh einen Zaun. Auf einem Zaun beginnen nimmt ihn weg. Übrig: %d" % spare


func _house_at(screen: Vector2) -> int:
	var at: Vector2i = _field_pos(screen)
	var hit: int = battle._standing(battle._cell(at)) if mini(at.x, at.y) >= 0 and maxi(at.x, at.y) < RaidBattle.GRID * RaidBattle.CELL else -1
	if hit >= 0 and battle.buildings[hit]["kind"] != "fence":
		return hit
	# Tall buildings are also taken by what is seen of them.
	var best: float = 40.0
	hit = -1
	for i: int in range(battle.buildings.size()):
		if battle.buildings[i]["kind"] == "fence":
			continue
		var gap: float = _cam.unproject_position((_houses[i]["node"] as Node3D).position + Vector3.UP * 1.2).distance_to(screen)
		if gap < best:
			best = gap
			hit = i
	return hit


func _home_press(screen: Vector2) -> void:
	var at: Vector2i = _field_pos(screen)
	if _drawing:
		_last_cell = battle._cell(at)
		_erase = _is_fence_safe(_last_cell)
		_draw_fence(_last_cell)
		return
	_held = _house_at(screen)
	if _held < 0:
		return
	var b: Dictionary = battle.buildings[_held]
	_held_at = b["cell"]
	_held_off = Vector2(at) - Vector2(battle._middle(b))
	_show_plate()
	AudioSynth.play_snap()


func _is_fence_safe(cell: Vector2i) -> bool:
	return mini(cell.x, cell.y) >= 0 and maxi(cell.x, cell.y) < RaidBattle.GRID and _is_fence(cell)


func _home_drag(screen: Vector2) -> void:
	var at: Vector2i = _field_pos(screen)
	if _drawing:
		var cell: Vector2i = battle._cell(at)
		var steps: int = maxi(absi(cell.x - _last_cell.x), absi(cell.y - _last_cell.y))
		var from: Vector2i = _last_cell
		for i: int in range(1, steps + 1):
			_draw_fence(Vector2i((Vector2(from).lerp(Vector2(cell), float(i) / float(steps))).round()))
		_last_cell = cell
		return
	var kind: String = str(battle.buildings[_held]["kind"])
	var size: int = RaidHome.size_of(kind)
	var corner: Vector2 = (Vector2(at) - _held_off) / float(RaidBattle.CELL) - Vector2.ONE * float(size) * 0.5
	var limit: int = RaidBattle.GRID - RaidHome.MARGIN - size
	_held_at = Vector2i(corner.round()).clamp(Vector2i.ONE * RaidHome.MARGIN, Vector2i.ONE * limit)
	_show_plate()


func _home_release() -> void:
	if _drawing:
		_keep_home()
		return
	if _held < 0:
		return
	var item: Array = (village["items"] as Array)[_held]
	if _held_at != Vector2i(int(item[1]), int(item[2])):
		if RaidHome.fits(village["items"] as Array, str(item[0]), _held_at, _held):
			(village["items"] as Array)[_held] = [item[0], _held_at.x, _held_at.y]
			_puff(RaidProps.world((_held_at * 2 + Vector2i.ONE * RaidHome.size_of(str(item[0]))) * RaidBattle.CELL / 2) + Vector3.UP * 0.2, Color(0.90, 0.84, 0.66, 0.7), 6, 0.9)
			AudioSynth.play_build()
			_keep_home()
		else:
			_hint.text = "Dort ist kein Platz."
			TouchInput.vibrate(12)
	_rebuild_plan()
	_held = -1
	_plate.visible = false


## The items changed, the houses stay: only their places are set again.
func _rebuild_plan() -> void:
	battle = RaidBattle.new(village)
	for i: int in range(_houses.size()):
		_stand(_houses[i]["node"] as Node3D, battle.buildings[i])


func _draw_fence(cell: Vector2i) -> void:
	var items: Array = village["items"]
	if _erase:
		if not _is_fence_safe(cell):
			return
		var index: int = battle._standing(cell)
		items.remove_at(index)
		(_houses[index]["node"] as Node3D).queue_free()
		_houses.remove_at(index)
	else:
		if RaidVillages.count(village, "fence") >= int(RaidHome.stock(int(village["level"]))["fence"]) or not RaidHome.fits(items, "fence", cell):
			return
		items.append(["fence", cell.x, cell.y])
		battle = RaidBattle.new(village)
		_add_house(battle.buildings[battle.buildings.size() - 1], Color.from_string(str(village["color"]), Color.WHITE), {})
	_rebuild_plan()
	_refresh_home()
	AudioSynth.play_snap()


func _show_plate() -> void:
	if _plate == null:
		_plate = MeshInstance3D.new()
		var plane: PlaneMesh = PlaneMesh.new()
		plane.size = Vector2.ONE
		_plate.mesh = plane
		_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_plate.material_override = mat
		add_child(_plate)
	var kind: String = str(battle.buildings[_held]["kind"])
	var size: int = RaidHome.size_of(kind)
	var free: bool = RaidHome.fits(village["items"] as Array, kind, _held_at, _held)
	var middle: Vector3 = RaidProps.world((_held_at * 2 + Vector2i.ONE * size) * RaidBattle.CELL / 2)
	_plate.visible = true
	_plate.position = middle + Vector3.UP * 0.1
	_plate.scale = Vector3(size, 1.0, size) * 1.05
	(_plate.material_override as StandardMaterial3D).albedo_color = Color(0.35, 1.0, 0.55, 0.55) if free else Color(1.0, 0.30, 0.25, 0.6)
	(_houses[_held]["node"] as Node3D).position = middle + Vector3.UP * 0.35


## Seeing it once settles a raid on the own village; what it held pays off then.
func _note_watched(record: Dictionary) -> void:
	var dna: int = VillageWatch.watched(_book, record)
	if dna > 0 and record.get("back") is Dictionary:
		# Raids of other players are counted by the server.
		_book["fame"] = RaidFame.points(_book) + RaidFame.held(int(record.get("stars", 0)))
	RaidVillages.save_book(_book)
	if dna > 0 and SharedWorldManager.is_game_live():
		_held_dna = dna
		GameState.add_dna(dna)
		SaveManager.save_game(GameState.active_save_slot)


func _watch(record: Dictionary) -> void:
	_held_dna = 0
	_note_watched(record)
	_record = record
	if not await _set_up(record["village"] as Dictionary):
		return
	_go("replay")


func _go(new_mode: String) -> void:
	mode = new_mode
	_speed = 1.0
	_choose_box.visible = mode == "choose"
	_over_box.visible = mode == "over"
	_top.visible = mode == "fight" or mode == "replay"
	_home_bar.visible = mode == "home"
	_visit_top.visible = mode == "visit"
	_visit_bar.visible = mode == "visit"
	(_visit_bar.get_parent() as Control).visible = mode == "visit"
	_held = -1
	if _plate != null:
		_plate.visible = false
	_rank_box.visible = false
	_refresh_rank()
	_party.visible = mode == "fight"
	_hint.visible = _top.visible or mode == "home" or mode == "visit"
	_border.visible = mode == "fight"
	_speed_btn.visible = mode == "replay"
	_speed_btn.text = "Tempo 1×"
	_leave_btn.text = "Rückzug" if mode == "fight" else "Beenden"
	# While fighting, the ground in front of the village stays clear of the buttons.
	_focus = VIEW if mode == "choose" or mode == "over" or LayoutManager.is_portrait else VIEW + Vector3(0.0, 0.0, 2.0)
	_dist = 36.0 if mode == "home" else 31.0 if _focus == VIEW else 34.0
	if mode == "choose":
		_fill_choose()
	elif mode == "home":
		_refresh_home()
	elif mode == "visit":
		_dist = 15.0
		_focus = (_visit.guest["node"] as Node3D).position - Vector3(0.0, 0.0, 3.0)
		_refresh_visit()
	elif mode == "fight":
		_select("warrior")
	elif mode == "replay":
		_hint.text = "Wiederholung: %s gegen %s" % [str(_record.get("by", "Du")), str(village.get("name", "Dorf"))]
	_refresh_chips()


func _leave_fight() -> void:
	if mode == "replay":
		_finish()
	elif not battle.started():
		_next()
	else:
		battle.give_up()
		_finish()


func _finish() -> void:
	if mode == "fight" and _source == "home":
		# A trial against the own village counts for nothing.
		_shown_dna = 0
		_shown_fame = 0
		_record = {"v": RaidBattle.VERSION, "village": village, "orders": battle.orders.duplicate(true), "by": str(GameState.player_handle), "stars": battle.stars(), "percent": battle.percent()}
	elif mode == "fight":
		_record = RaidVillages.note(battle, village, str(GameState.player_handle))
		_book = RaidVillages.open_book()
		var counts: bool = _source == "bot" or not _target.is_empty()
		_count_fame(battle.stars(), counts)
		_shown_dna = RaidVillages.reward(battle.stars(), battle.percent()) if counts and SharedWorldManager.is_game_live() else 0
		if _source == "online" and counts:
			# The defender gets the orders and can watch the raid. Each village only counts once.
			_report({"target_id": _target["id"], "rev": _target["rev"],
				"orders": battle.orders, "stars": battle.stars(), "percent": battle.percent()})
			if _target.get("revenge") == true and battle.stars() > 0 and _shown_dna > 0:
				_shown_dna += RaidVillages.REVENGE_DNA
			_revenge.erase(_target["id"])
			_targets.erase(_target)
			_target = {}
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
		_shown_dna = _held_dna
		_shown_fame = 0
		_held_dna = 0
	_go("over")
	# What was calculated here counts, not what somebody else claims.
	_fill_over(battle.stars(), battle.percent())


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
		if mode != "home":
			_show_all(clampf(_owed / STEP, 0.0, 1.0), delta)
	if mode == "visit" and (not (_visit.guest["path"] as Array).is_empty() or _visit.is_feast()):
		# The camera walks along; standing still, the finger may look around.
		var goal: Vector3 = (_visit.guest["node"] as Node3D).position
		_focus = _focus.lerp(Vector3(goal.x, RaidProps.GROUND, goal.z - 3.0), 1.0 - exp(-4.0 * delta))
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
	var node: Node3D = PartMeshFactory.build_creature_actor(_record["look"] if mode == "replay" and _record.get("look") is Dictionary else GameState.outfit_dna)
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
	return _is_fence(battle._cell(pos))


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

func _camera_tilt() -> float:
	return deg_to_rad(40.0 if mode == "visit" else 52.0)


func _camera_goal() -> Vector3:
	var tilt: float = _camera_tilt()
	var far: float = _dist
	var vp: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16.0, 9.0)
	# Upright screens show the whole width of the field from further away.
	far *= clampf(1.55 / maxf(0.2, vp.x / vp.y), 1.0, 1.5 if mode == "visit" else 2.15)
	var goal: Vector3 = _focus + Vector3(0.0, sin(tilt), cos(tilt)) * far
	if mode == "choose":
		# Room for the card with the village on it.
		goal += Vector3(-5.0, 0.0, 0.0) if vp.x > vp.y else Vector3(0.0, 0.0, 9.0)
	return goal


func _place_camera(ease_by: float) -> void:
	var goal: Vector3 = _camera_goal()
	_cam.position = goal if ease_by >= 1.0 else _cam.position.lerp(goal, ease_by)
	_cam.rotation = Vector3(-_camera_tilt() if ease_by >= 1.0 or mode == "visit" else lerpf(_cam.rotation.x, -_camera_tilt(), ease_by), 0.0, 0.0)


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
				if mode == "home":
					_home_press(click.position)
				_press_at = click.position
				_press_for = 0.0
				_rain = 0.0
				_dragged = false
			else:
				if mode == "home":
					_home_release()
				if _press_at.is_finite() and not _dragged and _press_for < 0.32 and mode == "fight":
					_drop_troop(click.position)
				elif _press_at.is_finite() and not _dragged and mode == "visit":
					_visit_tap(click.position)
				_press_at = Vector2.INF
	elif event is InputEventMouseMotion and _press_at.is_finite():
		var move: InputEventMouseMotion = event
		if mode == "home" and (_drawing or _held >= 0):
			_home_drag(move.position)
		elif _press_for >= 0.32 and not _dragged:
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
	go.pressed.connect(_on_go)
	_go_btn = go
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var first: HBoxContainer = HBoxContainer.new()
	first.add_theme_constant_override("separation", 8)
	rows.add_child(first)
	first.add_child(go)
	_visit_btn = UITheme.make_secondary_button("Besuchen", Vector2(112.0, 52.0), "heart")
	_visit_btn.pressed.connect(_start_visit)
	first.add_child(_visit_btn)
	var pair: HBoxContainer = HBoxContainer.new()
	pair.add_theme_constant_override("separation", 8)
	rows.add_child(pair)
	var other: Button = UITheme.make_secondary_button("Anderes Dorf", Vector2(0.0, 46.0))
	other.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	other.pressed.connect(_other_village)
	_other_btn = other
	pair.add_child(other)
	var home: Button = UITheme.make_secondary_button("Heim" if _by_boat else "Menü", Vector2(84.0, 46.0))
	home.pressed.connect(func() -> void: GameState.go_to_stage(GameState.Stage.TRIBAL if _by_boat else GameState.Stage.MAIN_MENU))
	pair.add_child(home)
	_menu_btn = home
	var ways: HBoxContainer = HBoxContainer.new()
	ways.add_theme_constant_override("separation", 8)
	rows.add_child(ways)
	var mine: Button = UITheme.make_secondary_button("Mein Dorf", Vector2(0.0, 46.0))
	mine.pressed.connect(_open_home)
	_source_btn = UITheme.make_secondary_button("Dörfer anderer", Vector2(0.0, 46.0))
	_source_btn.pressed.connect(_switch_source)
	for b: Button in [mine, _source_btn]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ways.add_child(b)
	_past = VBoxContainer.new()
	_past.add_theme_constant_override("separation", 6)
	rows.add_child(_past)

	# On a narrow screen the last button moves to a second row, away from the settings.
	_top = HFlowContainer.new()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_top.add_theme_constant_override("h_separation", 6)
	_top.add_theme_constant_override("v_separation", 6)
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

	_visit_top = HBoxContainer.new()
	_visit_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visit_top.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_visit_top.add_theme_constant_override("separation", 6)
	_margin.add_child(_visit_top)
	_friends_chip = GloopHUD.make_compact_stat_chip("heart", "0/5", UITheme.ACCENT_RED)
	_visit_top.add_child(_friends_chip["panel"] as Control)
	_bye_btn = UITheme.make_secondary_button("Gehen", Vector2(96.0, 42.0))
	_bye_btn.pressed.connect(_end_visit)
	_visit_top.add_child(_bye_btn)
	_gift_btn = UITheme.make_secondary_button("Geschenk: %d DNA" % RaidVisit.GIFT_DNA, Vector2(150.0, 42.0), "dna")
	_gift_btn.pressed.connect(_give)
	_visit_top.add_child(_gift_btn)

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
	_visit_bar = HBoxContainer.new()
	_visit_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_visit_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visit_bar.add_theme_constant_override("separation", 18)
	var lift: MarginContainer = MarginContainer.new()
	lift.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The names hang below the round buttons.
	lift.add_theme_constant_override("margin_bottom", 18)
	lift.add_child(_visit_bar)
	foot.add_child(lift)
	for act: Array in [["sing", "Singen", UITheme.ACCENT_CYAN], ["dance", "Tanzen", UITheme.ACCENT_AMBER], ["charm", "Charme", UITheme.ACCENT_RED]]:
		var orb: Button = UITheme.make_action_orb(str(act[0]), str(act[1]), act[2] as Color, 60.0)
		orb.pressed.connect(_show_off.bind(str(act[0])))
		_visit_bar.add_child(orb)
	_home_bar = HFlowContainer.new()
	_home_bar.alignment = FlowContainer.ALIGNMENT_CENTER
	_home_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_bar.add_theme_constant_override("h_separation", 8)
	_home_bar.add_theme_constant_override("v_separation", 8)
	foot.add_child(_home_bar)
	_fence_btn = UITheme.make_secondary_button("Zaun ziehen", Vector2(124.0, 48.0))
	_fence_btn.pressed.connect(func() -> void:
		_drawing = not _drawing
		_refresh_home()
	)
	var mix: Button = UITheme.make_secondary_button("Neu mischen", Vector2(124.0, 48.0))
	mix.pressed.connect(_shuffle_home)
	var trial: Button = UITheme.make_secondary_button("Probe", Vector2(96.0, 48.0), "combat")
	trial.pressed.connect(_attack)
	var done: Button = UITheme.make_primary_button("Fertig", Vector2(110.0, 48.0))
	done.pressed.connect(_close_home)
	for b: Button in [_fence_btn, mix, trial, done]:
		_home_bar.add_child(b)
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

	_build_rank()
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
	again.pressed.connect(_next)
	over.add_child(again)
	var both: HBoxContainer = HBoxContainer.new()
	both.add_theme_constant_override("separation", 8)
	over.add_child(both)
	var repeat: Button = UITheme.make_secondary_button("Wiederholung", Vector2(0.0, 46.0))
	repeat.pressed.connect(func() -> void: _watch(_record))
	var retry: Button = UITheme.make_secondary_button("Nochmal", Vector2(0.0, 46.0))
	retry.pressed.connect(_attack)
	_retry_btn = retry
	_revenge_btn = UITheme.make_danger_button("Rache", Vector2(0.0, 46.0), "combat")
	_revenge_btn.pressed.connect(func() -> void: _avenge(_record))
	for b: Button in [repeat, retry, _revenge_btn]:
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
	var waits: bool = _source == "online" and _target.is_empty()
	var joined: bool = bool(_book["shared"]) and SharedWorldManager.online_enabled
	_go_btn.visible = not waits or not joined
	_go_btn.text = "Mitmachen" if waits else "Angreifen"
	_visit_btn.visible = not waits
	_other_btn.visible = not waits or joined
	_menu_btn.size_flags_horizontal = Control.SIZE_FILL if _other_btn.visible else Control.SIZE_EXPAND_FILL
	_other_btn.text = "Neu suchen" if waits else "Anderes Dorf"
	_other_btn.disabled = _asking and _source == "online"
	_source_btn.text = "Bot-Dörfer" if _source == "online" else "Dörfer anderer"
	if waits:
		_title.text = "Dörfer anderer"
		_facts.text = _online_note
		if _online_note.is_empty() and not joined:
			_facts.text = "Besuche Dörfer anderer oder greif sie an und sieh dir an, wer bei dir war. Dafür schickt Gloop dein Dorf, deine Besuche und Überfälle an den Server, und dein Name steht in der Rangliste. Niemand verliert etwas."
	else:
		var avenge: bool = _source == "online" and _target.get("revenge") == true
		_title.text = "Rache an " + str(_target["handle"]) if avenge else str(village["name"])
		var parts: PackedStringArray = PackedStringArray()
		for entry: Array in [["tower", "Turm", "Türme"], ["sling", "Schleuder", "Schleudern"], ["drum", "Trommel", "Trommeln"], ["store", "Vorrat", "Vorräte"]]:
			var n: int = RaidVillages.count(village, str(entry[0]))
			if n > 0:
				parts.append("%d %s" % [n, entry[1] if n == 1 else entry[2]])
		var chief: String = str(village["name"]) if avenge else "von " + str(_target["handle"]) if _source == "online" else "Häuptling " + str(village["chief"])
		_facts.text = "Stufe %d · %s\n%s\nBeute: bis zu %d DNA. Niemand verliert dabei etwas." % [int(village["level"]), chief, ", ".join(parts), RaidVillages.reward(3, 100) + (RaidVillages.REVENGE_DNA if avenge else 0)]
	var news: Array = VillageWatch.news(_book)
	if not news.is_empty():
		_facts.text += "\n" + ("Dein Dorf wurde angegriffen!" if news.size() == 1 else "%d neue Angriffe auf dein Dorf!" % news.size())
	for old: Node in _past.get_children():
		old.queue_free()
	# New attacks on the own village come first, then whatever happened last.
	var fights: Array = (_book["raids"] as Array) + (_book["defences"] as Array)
	fights.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("at", 0)) > int(b.get("at", 0)))
	if not news.is_empty():
		fights = news
	var room: int = 1 if get_viewport().get_visible_rect().size.y < 480.0 else 3
	for record: Dictionary in fights.slice(0, room):
		var who: String = "Angriff von " + str(record.get("by", "")) if record.get("defence") == true else str((record["village"] as Dictionary).get("name", "Dorf"))
		var btn: Button = UITheme.make_secondary_button("%s · %d★" % [who, int(record.get("stars", 0))], Vector2(0.0, 42.0), "play")
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.pressed.connect(_watch.bind(record))
		var here: bool = _source == "online" and not _target.is_empty() and _target["id"] == str(record.get("from", ""))
		here = here or _source == "bot" and record.get("back") is Dictionary and VillageWatch.is_same(record["back"], village)
		if here or not _can_avenge(record):
			_past.add_child(btn)
			continue
		var pair: HBoxContainer = HBoxContainer.new()
		pair.add_theme_constant_override("separation", 6)
		_past.add_child(pair)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%s · %d★" % [str(record.get("by", "")), int(record.get("stars", 0))]
		pair.add_child(btn)
		var strike: Button = UITheme.make_danger_button("Rache", Vector2(92.0, 42.0), "combat")
		strike.pressed.connect(_avenge.bind(record))
		pair.add_child(strike)


func _fill_over(stars: int, percent: int) -> void:
	_over_title.text = ["Abgewehrt!", "Guter Überfall", "Starker Überfall", "Volltreffer!"][clampi(stars, 0, 3)]
	_over_text.text = "%d %% von %s zerstört." % [percent, str(village["name"])]
	_retry_btn.visible = _record.get("defence") != true
	_revenge_btn.visible = _can_avenge(_record)
	if _record.get("defence") == true:
		_over_title.text = ["Dein Dorf hat gehalten!", "Knapp verteidigt", "Das tat weh", "Überrannt!"][clampi(stars, 0, 3)]
		if stars > 0:
			_over_text.text += " Stell dein Dorf um, dann hält es mehr aus."
	if _shown_dna > 0:
		_over_text.text += " +%d DNA" % _shown_dna
	if _shown_fame != 0:
		_over_text.text += " %+d Ruhm" % _shown_fame
		if not _new_rank.is_empty():
			_over_text.text += "\nNeuer Rang: %s! In deinem Dorf wächst der Ruhmespfahl." % _new_rank
			_new_rank = ""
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


# --- Fame ---------------------------------------------------------------------

func _is_abroad() -> bool:
	return _source == "online" and not _league.is_empty()


func _own_fame() -> int:
	return maxi(RaidFame.points(_book), int(_league.get("points", 0)))


func _count_fame(stars: int, counts: bool) -> void:
	_shown_fame = 0
	_new_rank = ""
	if not counts or _source == "online" and _league.is_empty():
		return
	var before: int = RaidFame.rank_of(_own_fame())
	if _source == "online":
		var mine: int = int(_league["points"])
		_shown_fame = RaidFame.gain(stars, mine, int(_target.get("fame", 0)))
		# The table comes fresh from the server with the next question.
		_league["points"] = mine + _shown_fame
	else:
		_shown_fame = RaidFame.gain(stars, RaidFame.points(_book), RaidFame.of_bot(int(village.get("level", 1))))
		_book["fame"] = RaidFame.points(_book) + _shown_fame
		RaidVillages.save_book(_book)
	var after: int = RaidFame.rank_of(_own_fame())
	if after > before:
		_new_rank = RaidFame.RANKS[after]


## The server knows better what a raid was worth, for example nothing for the second one of a day.
func _report(raid: Dictionary) -> void:
	var fought: RaidBattle = battle
	var answer: Dictionary = await SharedWorldManager.ask_server("/v1/raid/report", raid)
	if not is_inside_tree() or not answer.has("fame") or _league.is_empty():
		return
	var real: int = int(answer["fame"])
	if real == _shown_fame or battle != fought or mode != "over":
		return
	_league["points"] = maxi(0, int(_league["points"]) + real - _shown_fame)
	_shown_fame = real
	_new_rank = ""
	_fill_over(battle.stars(), battle.percent())


## The village shows how famous it is, beside the field where nothing can be built.
func _put_up_pole() -> void:
	if _pole != null:
		_pole.queue_free()
		_pole = null
	var fame: int = RaidFame.of_bot(int(village.get("level", 1)))
	var on_film: bool = _record.get("defence") == true and _record["village"] == village
	if on_film or _source == "home" or _source == "online" and _target.is_empty():
		fame = _own_fame()
	elif _source == "online":
		fame = int(_target.get("fame", 0))
	_pole = RaidFame.build_pole(fame)
	# It leans back a little, so the faces look at the camera.
	_pole.rotation = Vector3(-0.16, -0.30, 0.0)
	_pole.scale = Vector3.ONE * 1.15
	add_child(_pole)
	_place_pole()
	var rank: int = RaidFame.rank_of(fame)
	if _source == "home" and rank > int(_book.get("pole", 0)):
		_book["pole"] = rank
		RaidVillages.save_book(_book)
		var head: Node3D = _pole.get_node("Head%d" % rank)
		var size: Vector3 = head.scale
		head.scale = Vector3.ONE * 0.01
		head.create_tween().tween_property(head, "scale", size, 0.7).set_delay(0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		_wave(_pole.position, RaidFame.COLORS[rank], 5.0)
		AudioSynth.play_milestone()


func _place_pole() -> void:
	var at: Vector3 = POLE_UPRIGHT if LayoutManager.is_portrait else POLE
	_pole.position = Vector3(at.x, RaidProps.height(at.x, at.z), at.z)


func _build_rank() -> void:
	_rank_btn = UITheme.make_secondary_button("", Vector2(0.0, 44.0), "star")
	_rank_btn.pressed.connect(_show_rank)
	_margin.add_child(_rank_btn)
	_rank_box = _panel()
	_rank_box.visible = false
	_rank_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rank_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_margin.add_child(_rank_box)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.custom_minimum_size.x = 300.0
	rows.add_theme_constant_override("separation", 6)
	_rank_box.add_child(rows)
	rows.add_child(_label("Rangliste", 23, UITheme.TEXT_PRIMARY, true))
	_rank_text = _label("", 14, UITheme.TEXT_MUTED)
	rows.add_child(_rank_text)
	_rank_rows = VBoxContainer.new()
	_rank_rows.add_theme_constant_override("separation", 4)
	rows.add_child(_rank_rows)
	var back: Button = UITheme.make_primary_button("Zurück", Vector2(0.0, 46.0))
	back.pressed.connect(func() -> void: _go("choose"))
	rows.add_child(back)


func _league_here() -> Dictionary:
	if _is_abroad():
		return _league
	return RaidFame.bot_league(_book, str(GameState.planet_name), int(Time.get_unix_time_from_system()) / 86400)


func _refresh_rank() -> void:
	_rank_btn.visible = mode == "choose" and not (_source == "online" and _league.is_empty())
	if _rank_btn.visible:
		var league: Dictionary = _league_here()
		_rank_btn.text = "%s · %d Ruhm · Platz %d" % [RaidFame.RANKS[RaidFame.rank_of(int(league["points"]))], int(league["points"]), int(league["place"])]


func _show_rank() -> void:
	_choose_box.visible = false
	_rank_btn.visible = false
	_rank_box.visible = true
	var league: Dictionary = _league_here()
	var own: int = int(league["points"])
	var rank: int = RaidFame.rank_of(own)
	_rank_text.text = "%s. Platz %d von %d." % ["Dörfer anderer" if _is_abroad() else "Bot-Dörfer auf diesem Gerät", int(league["place"]), int(league["of"])]
	if rank + 1 < RaidFame.RANKS.size():
		_rank_text.text += " Noch %d Ruhm bis zum Rang %s." % [RaidFame.NEEDS[rank + 1] - own, RaidFame.RANKS[rank + 1]]
	for old: Node in _rank_rows.get_children():
		old.queue_free()
	var last: int = 0
	for row: Dictionary in league["rows"] as Array:
		if int(row["place"]) > last + 1:
			var gap: Label = _label("…", 14, UITheme.TEXT_MUTED)
			gap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_rank_rows.add_child(gap)
		last = int(row["place"])
		_rank_rows.add_child(_rank_row(row))


func _rank_row(row: Dictionary) -> Control:
	var tier: int = RaidFame.rank_of(int(row["points"]))
	var plate: PanelContainer = PanelContainer.new()
	var mine: bool = bool(row["own"])
	var look: StyleBoxFlat = UITheme.make_panel_style(Color(0.10, 0.34, 0.36, 0.95) if mine else Color(0.05, 0.16, 0.19, 0.80), UITheme.ACCENT_AMBER if mine else Color(0.34, 0.88, 0.94, 0.14), 12, 1)
	look.set_content_margin_all(6.0)
	look.content_margin_left = 12.0
	look.content_margin_right = 12.0
	plate.add_theme_stylebox_override("panel", look)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	plate.add_child(line)
	for part: Array in [["%d." % int(row["place"]), 30.0, UITheme.TEXT_MUTED], [str(row["name"]), 0.0, UITheme.TEXT_PRIMARY], [RaidFame.RANKS[tier], 62.0, RaidFame.COLORS[tier].lightened(0.25)], [str(int(row["points"])), 40.0, UITheme.TEXT_PRIMARY]]:
		var cell: Label = _label(str(part[0]), 15, part[2] as Color)
		cell.autowrap_mode = TextServer.AUTOWRAP_OFF
		cell.custom_minimum_size.x = float(part[1])
		if float(part[1]) == 0.0:
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		elif cell.text.is_valid_int():
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(cell)
	return plate


func _on_layout_changed(_info: Dictionary) -> void:
	_rank_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if LayoutManager.is_portrait else Control.SIZE_SHRINK_CENTER
	_rank_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if _pole != null:
		_place_pole()
	LayoutManager.apply_safe_margins(_margin, 14)
	var upright: bool = LayoutManager.is_portrait
	_choose_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if upright else Control.SIZE_SHRINK_BEGIN
	_choose_box.size_flags_vertical = Control.SIZE_SHRINK_END if upright else Control.SIZE_SHRINK_CENTER
