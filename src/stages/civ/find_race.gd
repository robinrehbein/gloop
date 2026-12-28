class_name FindRace
extends RefCounted
## A rival city sends an expedition to one of the finds, slowly and with an announcement. Whoever is there
## first digs it out. A find a rival has taken is not lost: It lies in that city and comes with it.

const CivGlobeNav: Script = preload("res://src/stages/civ/civ_globe_nav.gd")
const GameFeel: Script = preload("res://src/visual/game_feel.gd")
const FIRST_WAIT: float = 50.0
const WAIT: Vector2 = Vector2(95.0, 140.0)
## A unit of the player needs six to ten seconds.
const TIME: float = 28.0
const PRIZE: int = 400

var find: int = -1
var city: int = -1
var unit: Dictionary = {}
var show: RaceShow = null

var _stage: Node3D
var _wait: float = FIRST_WAIT


func _init(stage: Node3D) -> void:
	_stage = stage


func is_on() -> bool:
	return find >= 0


func seconds_left() -> int:
	return ceili((1.0 - float(unit.get("t", 0.0))) * TIME) if is_on() else 0


func run(delta: float) -> void:
	if is_on():
		# Conquered on the way: The crew goes home.
		if str(_stage._cities[city]["owner"]) == "player":
			_turn_back()
		return
	# Not before the player knows how things go: a second city or a first find.
	if _stage._count_player_cities() < 2 and _stage._finds.dug() == 0:
		return
	_wait -= delta
	if _wait <= 0.0 and not _stage._is_modal_open() and not _stage._council_due():
		_wait = randf_range(WAIT.x, WAIT.y)
		start()


## Once all units have moved: lanes and camera.
func watch(delta: float) -> void:
	if show == null:
		if not is_on():
			return
		show = RaceShow.new(_stage)
		_stage._globe_root.add_child(show)
	show.run(unit, own_unit(), delta)


func is_filming() -> bool:
	return is_on() and show != null and show.filming


## The player wants to look around freely. True if that ended the ride along.
func look_away() -> bool:
	if show == null or not show.filming:
		return false
	show.look_away()
	return true


func _own_seconds(own: Dictionary) -> int:
	return ceili((1.0 - float(own["t"])) / maxf(0.01, _stage._unit_speed(own)))


## The first unit of the player on its way to the same find.
func own_unit() -> Dictionary:
	if is_on():
		for v: Dictionary in _stage._vehicles:
			if str(v["faction"]) == "player" and str(v["target_type"]) == "find" and int(v["target_idx"]) == find:
				return v
	return {}


## The nearest pair of rival and find, now and then the second or third nearest.
func start() -> bool:
	var pairs: Array[Array] = []
	for one: Dictionary in _stage._finds.places:
		if one["owner"] != "" or _is_wanted(int(one["index"])):
			continue
		for ci: int in range(_stage._cities.size()):
			var c: Dictionary = _stage._cities[ci]
			if str(c["owner"]) != "player":
				pairs.append([(c["normal"] as Vector3).angle_to(one["normal"]), int(one["index"]), ci])
	if pairs.is_empty() or is_on():
		return false
	pairs.sort()
	var pick: Array = pairs[randi() % mini(3, pairs.size())]
	var from: Vector3 = _stage._cities[pick[2]]["normal"]
	var to: Vector3 = _stage._finds.places[pick[1]]["normal"]
	var domain: String = "sea"
	var path: Array[Vector3] = _stage._nav.compute_domain_path(from, to, domain)
	if path.size() < 2:
		domain = "air"
		path = _stage._nav.compute_domain_path(from, to, domain)
	if path.size() < 2:
		return false
	find = pick[1]
	city = pick[2]
	var node: Node3D = _stage._build_vehicle_mesh(domain, "economic", true)
	_stage._globe_root.add_child(node)
	unit = {
		"node": node, "faction": "rival", "kind": "economic", "domain": domain, "path": path, "t": 0.0,
		"pace": 1.0 / TIME, "target_type": "find", "target_idx": find, "beam_fired": true,
	}
	_stage._vehicles.append(unit)
	GameFeel.sound(["play_alpha_warning"])
	_stage._set_status(goal())
	return true


## What to do about it, until a unit is on its way.
func goal() -> String:
	if is_filming():
		var own: Dictionary = own_unit()
		var ahead: bool = not own.is_empty() and _own_seconds(own) <= seconds_left()
		return "%s ist gleich zuerst da! Ein Tipp, und du schaust wieder von oben." % ("Deine Expedition" if ahead else _city_name())
	if not is_on() or _is_wanted(find):
		return ""
	return "Wettlauf! %s will das Fundstück „%s“. Tipp das rote Schild an und sei schneller." % [_city_name(), _find_name()]


## The unit of the rival has arrived.
func arrive() -> void:
	if not is_on():
		return
	var one: Dictionary = _stage._finds.places[find]
	if one["owner"] == "":
		_stage._finds.claim(find, city, _stage._faction_color(false, str(_stage._cities[city]["style"])))
		var n: Vector3 = one["normal"]
		_stage._vfx.spawn_spark_burst(_stage._globe_root, n, UITheme.ACCENT_RED, 12)
		_stage._spawn_world_floating_text(n * (CivGlobeNav.surface_radius_at(n) + 1.2), "%s war schneller" % _city_name(), UITheme.ACCENT_RED.lightened(0.3), 19, true)
		_stage._drop_find(find)
		AudioSynth.play_undo()
		_stage._set_status("%s war schneller: %s. Der Schatz liegt jetzt in der Stadt. Gewinnst du sie, gehört er dir." % [_city_name(), _find_name()])
	_end()


## The player has dug something out. Returns the prize if a rival was after the same thing.
func beaten(i: int) -> int:
	if not is_on() or i != find:
		return 0
	_turn_back()
	return PRIZE


## Is a unit of the player already on its way there?
func _is_wanted(i: int) -> bool:
	return _stage._vehicles.any(func(v: Dictionary) -> bool: return str(v["faction"]) == "player" and str(v["target_type"]) == "find" and int(v["target_idx"]) == i)


func _turn_back() -> void:
	(unit["path"] as Array).reverse()
	unit["t"] = 1.0 - float(unit["t"])
	unit["pace"] = 3.0 / TIME
	unit["target_type"] = "home"
	_end()


func _end() -> void:
	find = -1
	city = -1
	unit = {}


func _city_name() -> String:
	return str(_stage._cities[city]["name"])


func _find_name() -> String:
	return str(_stage._finds.places[find]["name"])


## The find flag counts down and points there from the other side of the globe as well.
func mark(flag: PlaceSigns.Flag) -> void:
	var clock: String = "%s · %d s" % [_city_name(), seconds_left()]
	var own: Dictionary = own_unit()
	if not own.is_empty():
		clock = "Du %d s · %s" % [_own_seconds(own), clock]
	# Between the orders there is room for one line only, and the plate below already has the name.
	flag.title = clock if flag.chosen else _find_name()
	flag.note = "" if flag.chosen else clock
	flag.note_tone = UITheme.ACCENT_RED.lightened(0.45)
	flag.icon = AssetLib.icon(str(CivFinds.KINDS[_stage._finds.places[find]["kind"]]["icon"]), 24)
	flag.tone = UITheme.ACCENT_RED
	flag.part = 1.0 - float(unit["t"])
	flag.part_tone = UITheme.ACCENT_RED
	flag.points = true
