class_name HomeVisits
extends Node3D

## Other players in the space stage, purely asynchronous: their real home planets lie in the own galaxy,
## one gift may be put on each of them, and gifts of visitors stand on the own home planet for good.
## The first look at a new gift shows how the ship of the visitor brought it.

const CityKit = preload("res://src/visual/city_kit.gd")
const GROUND: float = 6.45
const FLIGHT: float = 2.4
const BEAM: float = 1.6
const LEAVE: float = 1.3
## How long the planet may be looked at before the news come up.
const LOOK_AFTER: float = 1.4
const TONES: Dictionary = {"volcano": UITheme.ACCENT_RED, "lake": UITheme.ACCENT_CYAN}
## Where a gift lies in the film, seen from the middle of the planet.
const STAGE_SPOT: Vector3 = Vector3(0.0, 0.94, 0.34)
const TAG_MARGIN: float = 8.0
const TAG_FEATHER: float = 28.0
const TAG_FADE_SPEED: float = 6.0

var homes: Dictionary = {} # System -> home planet of another player there.
var given: Dictionary = {} # System -> own gift there.
var garden: Array = [] # Gifts on the own home planet.
var news: Array = [] # Those nobody has watched here yet, oldest first.
var watching: bool = false
var _stage: Node = null
var _wait: float = 1.0
var _arrived: float = 0.0
var _arrived_at: int = -1
## The new thing to which the ship is on its way: {there, left}.
var _coming: Dictionary = {}
var _chosen: String = ""
var _spots: Array[Vector3] = [] # Everything that stands on this planet.
var _marks: Node3D = null
var _news_mark: Node3D = null
var _guest_ship: Node3D = null
var _guest_tag: Label3D = null
var _things: Array[Dictionary] = []
var _beam: MeshInstance3D = null
var _beam_left: float = 0.0
var _beam_from: Vector3 = Vector3.ZERO
var _beam_to: Vector3 = Vector3.ZERO
var _ui: CanvasLayer = null
var _row: VBoxContainer = null
var _orbs: Dictionary = {}
var _card: PanelContainer = null
var _title: Label = null
var _text: Label = null
var _again: Button = null
var _on: Button = null
var _clock: float = 0.0
var _film_ship: Node3D = null
var _film_thing: Dictionary = {}
var _turn_from: Quaternion = Quaternion.IDENTITY
var _turn_to: Quaternion = Quaternion.IDENTITY
var _landed: bool = false


func _init(stage: Node) -> void:
	_stage = stage


func begin() -> void:
	_marks = Node3D.new()
	_stage._galaxy_group.add_child(_marks)
	_beam = make_beam()
	add_child(_beam)
	_build_ui()
	_mark_galaxy()
	if _stage.built and (not _gifts_here().is_empty() or homes.has(_stage._current_sys_idx)):
		_stage._refresh_planet_visuals()


# ------------------------------------------------------------------------------
# KEEPING
# ------------------------------------------------------------------------------
func store() -> Dictionary:
	return {"homes": _with_text_keys(homes), "given": _with_text_keys(given), "garden": garden}


static func _with_text_keys(from: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: int in from:
		out[str(key)] = from[key]
	return out


## Called before the saved changes of all systems are put on top.
func restore(raw: Variant) -> void:
	if not (raw is Dictionary):
		return
	garden = HomeRules.clean_gifts(raw.get("garden"))
	for part: String in ["homes", "given"]:
		if not (raw.get(part) is Dictionary):
			continue
		for key: Variant in raw[part]:
			var idx: int = str(key).to_int()
			if idx < 0 or idx >= _stage._systems.size() or idx == _stage._home_sys_idx:
				continue
			var one: Dictionary = HomeRules.clean_home(raw[part][key]) if part == "homes" else HomeRules.clean_gift(raw[part][key])
			if one.is_empty():
				continue
			if part == "homes":
				_settle(idx, one)
			else:
				given[idx] = one


# ------------------------------------------------------------------------------
# HOMES OF OTHERS
# ------------------------------------------------------------------------------
func _ask() -> void:
	var own: Dictionary = _stage._systems[_stage._home_sys_idx]["planets"][0]
	var answer: Dictionary = await SharedWorldManager.ask_server("/v1/home/sync", {"planet": HomeRules.planet_of(own)})
	if not is_inside_tree() or not bool(answer.get("ok", false)):
		_wait = 12.0
		return
	take(answer.get("homes"), answer.get("gifts"))


func take(raw_homes: Variant, raw_gifts: Variant) -> void:
	if raw_gifts is Array:
		garden = HomeRules.clean_gifts(raw_gifts)
		news = garden.filter(func(g: Dictionary) -> bool: return int(g["at"]) > SharedWorldManager.gift_seen())
		news.reverse()
		if _is_own_home():
			_stage._refresh_planet_visuals()
	if raw_homes is Array:
		for item: Variant in raw_homes:
			var home: Dictionary = HomeRules.clean_home(item)
			if home.is_empty() or home["id"] == SharedWorldManager.player_id:
				continue
			var idx: int = _place_for(home["id"])
			# The planet the player is looking at does not change under their hands.
			if idx >= 0 and (idx != _stage._current_sys_idx or not homes.has(idx)):
				if homes.has(idx) and homes[idx]["id"] == home["id"] and _stage._systems_visited.has(idx):
					home["news"] = HomeRules.news_between(homes[idx], home)
				_settle(idx, home)
	_mark_galaxy()
	_stage._bond.refresh()
	if not news.is_empty():
		_stage._set_status("%s war auf deinem Heimatplaneten! Tipp auf die Blase." % news[0]["by"])
	elif homes.keys().any(func(i: int) -> bool: return not given.has(i)):
		var near: Array = homes.keys().filter(func(i: int) -> bool: return not given.has(i))
		_stage._set_status("%s wohnt ganz in der Nähe. Flieg in der Galaxie hin und lass ein Geschenk da!" % homes[near[0]]["by"])


## The system where this player already lives, else the nearest free one,
## else the one of somebody who already has a gift.
func _place_for(id: String) -> int:
	for idx: int in homes:
		if homes[idx]["id"] == id:
			return idx
	if homes.size() >= HomeRules.MAX_HOMES:
		for idx: int in homes:
			if given.has(idx) and idx != _stage._current_sys_idx and not _stage._bond.is_friend(homes[idx]["id"]):
				given.erase(idx)
				return idx
		return -1
	var best: int = -1
	var far: float = INF
	var from: Vector3 = _stage._systems[_stage._home_sys_idx]["pos"]
	for i: int in range(_stage._systems.size()):
		var sys: Dictionary = _stage._systems[i]
		var away: float = from.distance_to(sys["pos"])
		if i == _stage._current_sys_idx or str(sys["owner"]) != "Unbesiedelt" or _stage._systems_visited.has(i) or int(sys["wormhole_id"]) >= 0 or away >= far:
			continue
		best = i
		far = away
	return best


func _settle(idx: int, home: Dictionary) -> void:
	homes[idx] = home
	var sys: Dictionary = _stage._systems[idx]
	var same_player: bool = str(sys.get("player_id", "")) == str(home["id"])
	sys["name"] = "%s-System" % home["name"]
	sys["owner"] = "%s · %s" % [home["species"], home["by"]]
	sys["player_id"] = home["id"]
	if same_player:
		sys["relation"] = maxi(60, int(sys["relation"]))
	else:
		sys["relation"] = 60
		sys["hostile"] = false
	if not _stage._empire_stats.has(sys["owner"]):
		_stage._empire_stats[sys["owner"]] = {"gifts": 0, "missions": 0, "embassy": false, "conflict": 0}
	var plan: Dictionary = home["planet"]
	var p: Dictionary = sys["planets"][0]
	p["name"] = home["name"]
	p["planet_kind"] = "gaia"
	p["temp"] = float(plan["temp"]) * 0.01
	p["atmo"] = float(plan["atmo"]) * 0.01
	p["flora"] = {"small": plan["flora"][0], "medium": plan["flora"][1], "large": plan["flora"][2]}
	p["fauna"] = {"herbivore_1": plan["fauna"][0], "herbivore_2": plan["fauna"][1], "carnivore": plan["fauna"][2]}
	p["colony_level"] = plan["colonies"]
	p.erase("land")
	if not (plan["land"] as Array).is_empty():
		p["land"] = plan["land"]
	p["marks"] = HomeRules.spread_marks(plan["marks"])
	# What is new since the last visit comes up while the visitor watches.
	var fresh: String = home["news"]
	if (p["marks"] as Dictionary).has(fresh):
		p["marks"][fresh] = (p["marks"][fresh] as Array).slice(0, -4)
	p["eco_stabilized"] = true
	p["destroyed"] = false
	p["_best_t_score"] = 3
	p["peak_t"] = 3


## A heart over the stars where others live, as long as they wait for a gift. Their names are on the flags.
func _mark_galaxy() -> void:
	for old: Node in _marks.get_children():
		old.queue_free()
	for idx: int in homes:
		var at: Vector3 = _stage._systems[idx]["pos"]
		if not given.has(idx):
			var wish: Node3D = RaidVisit.bubble("heart", 1 + idx)
			wish.position = at + Vector3(0.0, 2.2, -1.4)
			_marks.add_child(wish)


static func make_tag(text: String, size: float) -> Label3D:
	var tag: Label3D = Label3D.new()
	tag.text = text
	tag.font = UITheme.get_ui_font(700)
	tag.font_size = 48
	tag.outline_size = 12
	tag.pixel_size = size
	tag.modulate = Color(1.0, 0.95, 0.75)
	tag.outline_modulate = Color(0.02, 0.08, 0.11, 0.9)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = size > 0.02
	return tag


# ------------------------------------------------------------------------------
# WHAT STANDS ON A PLANET
# ------------------------------------------------------------------------------
func _is_own_home() -> bool:
	return _stage._current_sys_idx == _stage._home_sys_idx and _stage._current_planet_idx == 0


func _gifts_here() -> Array:
	var idx: int = _stage._current_sys_idx
	if _stage._current_planet_idx != 0:
		return []
	if _is_own_home():
		return garden.filter(func(g: Dictionary) -> bool: return not news.has(g))
	var out: Array = (homes[idx]["garden"] as Array).duplicate() if homes.has(idx) else []
	if given.has(idx):
		out.append(given[idx])
	return out


## The town hall another player has designed, or the own one at home.
func hall_here() -> Dictionary:
	if _stage._current_planet_idx != 0:
		return {}
	return GameState.building_dna if _is_own_home() else homes.get(_stage._current_sys_idx, {}).get("hall", {})


func ship_here() -> Dictionary:
	var home: Dictionary = homes.get(_stage._current_sys_idx, {})
	return home["ship"] if not home.is_empty() and not (home["ship"] as Dictionary).is_empty() else GameState.spaceship_dna


## Called whenever the planet has been built anew, its old props are gone by then.
func dress_planet(taken: Array[Vector3]) -> void:
	_things.clear()
	_guest_ship = null
	_guest_tag = null
	_spots = taken
	# The place of the next film stays free as well.
	if _is_own_home() and not news.is_empty():
		taken.append(_ground_for(news[0]))
	for one: Dictionary in _gifts_here():
		_put(one)
		taken.append(_ground_for(one))
	var home: Dictionary = homes.get(_stage._current_sys_idx, {})
	if _stage._current_planet_idx == 0 and not home.is_empty() and not (home["ship"] as Dictionary).is_empty():
		_guest_ship = _stage._fit_machine(home["ship"], 1.7)
		_stage._planet_orbit_group.add_child(_guest_ship)
		_guest_tag = make_tag(home["by"], 0.011)
		_guest_tag.position.y = 1.5
		_guest_ship.add_child(_guest_tag)


## The place of a gift, on dry land whatever was sent.
func _ground_for(one: Dictionary) -> Vector3:
	return PlanetLand.dry_spot(HomeRules.direction(one), PlanetLand.seed_of(_stage._get_current_planet()), [] as Array[Vector3], 0.0)


func _put(one: Dictionary) -> Dictionary:
	var holder: Node3D = Node3D.new()
	holder.name = "Gift"
	var dir: Vector3 = _ground_for(one)
	holder.position = dir * GROUND
	_stage._orient_to_normal(holder, dir)
	var body: Node3D = make_thing(one)
	holder.add_child(body)
	var tag: Label3D = make_tag(one["by"], 0.009)
	tag.position.y = 2.0 if one["kind"] == "animal" else 2.7
	holder.add_child(tag)
	_stage._planet_props_group.add_child(holder)
	var thing: Dictionary = {"node": holder, "body": body, "tag": tag, "animal": one["kind"] == "animal", "phase": float(_things.size()) * 1.7, "named": true}
	_things.append(thing)
	return thing


static func make_thing(one: Dictionary) -> Node3D:
	var root: Node3D = Node3D.new()
	var tint: Color = Color(str(one["tint"]))
	if one["kind"] == "animal" and not (one["look"] as Dictionary).is_empty():
		var beast: MeshInstance3D = MachineKit.baked(PartMeshFactory.build_creature_actor(one["look"]), str(one["look"]))
		var box: AABB = beast.get_aabb()
		var size: float = 1.5 / maxf(0.01, maxf(box.size.y, maxf(box.size.x, box.size.z)))
		beast.scale = Vector3.ONE * size
		beast.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * size
		root.add_child(beast)
		return root
	var b: CityKit.Builder = CityKit.Builder.new()
	if one["kind"] == "stone":
		b.revolve(CityKit.PROFILE_BASIN, Vector3(0.0, -0.06, 0.0), 0.62, 0.20, Vector2.ZERO, Color(0.62, 0.60, 0.54))
		for i: int in range(6):
			var out: Vector2 = Vector2.from_angle(float(i) * TAU / 5.0) * (0.0 if i == 5 else 0.34)
			b.revolve(CityKit.PROFILE_TOWER, Vector3(out.x, 0.04, out.y), 0.21 if i == 5 else 0.13, 1.7 if i == 5 else 0.75 + 0.14 * float(i % 3), out * 0.7, tint.lerp(Color.WHITE, 0.12 * float(i % 3)), 0.0, true, Vector2.ONE, 6)
	else:
		b.revolve(CityKit.PROFILE_CHIMNEY, Vector3(0.0, -0.08, 0.0), 0.24, 1.0, Vector2(0.10, 0.0), Color(0.46, 0.32, 0.24))
		for i: int in range(7):
			var out: Vector2 = Vector2.from_angle(float(i) * TAU / 6.0) * (0.0 if i == 6 else 0.46)
			b.revolve(CityKit.PROFILE_POD, Vector3(out.x + 0.08, 0.98 if i == 6 else 0.62 + 0.10 * float(i % 2), out.y), 0.44 if i == 6 else 0.36, 0.95 if i == 6 else 0.70, out * 0.2, tint.darkened(0.35), 0.0, false, Vector2.ONE, 12)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = b.commit()
	mi.material_override = CityKit.make_tower_material(tint)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root


# ------------------------------------------------------------------------------
# GIVING
# ------------------------------------------------------------------------------
## Friendly peoples of the galaxy take gifts too, so this works without a connection.
func can_give() -> bool:
	var sys: Dictionary = _stage._systems[_stage._current_sys_idx]
	if watching or _stage._zoom_tier != _stage.ZoomTier.PLANET or _stage._current_planet_idx != 0 or _is_own_home():
		return false
	if given.has(_stage._current_sys_idx) or bool(sys["hostile"]) or str(sys["owner"]) == "Unbesiedelt":
		return false
	return not bool(sys["planets"][0].get("destroyed", false)) and _stage._enemies.is_empty()


func _choose(kind: String) -> void:
	AudioSynth.play_click()
	_chosen = "" if _chosen == kind else kind
	for key: String in _orbs:
		UITheme.set_orb_active(_orbs[key], key == _chosen, UITheme.ACCENT_AMBER)
	if not _chosen.is_empty():
		_stage._set_status("Tipp auf den Planeten: Wo soll %s stehen?" % {"tree": "der Baum", "stone": "der Leuchtstein", "animal": "das Tier"}[kind])


## True if the tap was meant for this.
func tap(screen: Vector2) -> bool:
	if watching:
		return true
	if _news_mark != null and _news_mark.visible and _stage._cam.unproject_position(_news_mark.global_position).distance_to(screen) < 46.0:
		_watch()
		return true
	if _chosen.is_empty() or not can_give():
		return false
	var origin: Vector3 = _stage._cam.project_ray_origin(screen)
	var ray: Vector3 = _stage._cam.project_ray_normal(screen)
	var hit: PackedVector3Array = Geometry3D.segment_intersects_sphere(origin, origin + ray * 80.0, Vector3.ZERO, GROUND)
	if hit.is_empty():
		_stage._set_status("Tipp auf den Planeten selbst.")
		return true
	give(_chosen, _stage._active_planet_mesh.to_local(hit[0]).normalized())
	return true


func give(kind: String, wish: Vector3) -> void:
	var idx: int = _stage._current_sys_idx
	var sys: Dictionary = _stage._systems[idx]
	var dir: Vector3 = PlanetLand.dry_spot(wish, PlanetLand.seed_of(sys["planets"][0]), _spots, 0.24)
	_spots.append(dir)
	var one: Dictionary = HomeRules.gift(kind, dir, "Du", GameState.active_creature_dna, {})
	given[idx] = one
	_chosen = ""
	var thing: Dictionary = _put(one)
	_grow(thing["body"])
	_shine(_stage._ship.global_position, thing["node"].global_position, 1.1)
	_stage._flight.go(thing["node"].global_position)
	AudioSynth.play_sing(1.1)
	var prev_rel: int = clampi(int(sys.get("relation", 50)), 0, 100)
	var next_rel: int = int(_stage._apply_relation_delta(sys, 10))
	if next_rel >= SpaceRules.ALLY_RELATION and prev_rel < SpaceRules.ALLY_RELATION:
		_stage._on_empire_allied(str(sys["owner"]), thing["node"].global_position + Vector3.UP * 2.2)
	_stage._award_xp(40)
	_stage._spawn_world_float(thing["node"].global_position + Vector3.UP * 2.2, "+10 Beziehung", UITheme.ACCENT_GREEN, 19)
	if homes.has(idx):
		SharedWorldManager.send_report("/v1/home/gift", {"target_id": homes[idx]["id"], "kind": kind, "spot": one["spot"], "tint": one["tint"]})
		_stage._set_status("%s sieht beim nächsten Mal, wie dein Schiff %s bringt." % [homes[idx]["by"], HomeRules.WHAT[kind]])
	else:
		_stage._set_status("%s freut sich über %s." % [sys["owner"], HomeRules.WHAT[kind]])
	_mark_galaxy()


func _grow(body: Node3D) -> void:
	grow_body(body)


static func grow_body(body: Node3D) -> void:
	body.scale = Vector3.ONE * 0.02
	var tw: Tween = body.create_tween()
	tw.tween_property(body, "scale", Vector3.ONE, 0.9).set_delay(0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------------------
# EVERY FRAME
# ------------------------------------------------------------------------------
func tick(delta: float) -> void:
	if _wait >= 0.0 and SharedWorldManager.online_enabled:
		_wait -= delta
		if _wait < 0.0:
			_ask()
	var time: float = _stage._anim_time
	for thing: Dictionary in _things:
		var node: Node3D = thing["node"]
		if not is_instance_valid(node):
			continue
		if thing["animal"]:
			var beat: float = fposmod(time * 0.5 + float(thing["phase"]), 1.0)
			(thing["body"] as Node3D).position.y = 0.35 * maxf(0.0, sin(beat * TAU * 2.0)) if beat < 0.5 else 0.0
			(thing["body"] as Node3D).rotation.y = sin(time * 0.35 + float(thing["phase"])) * 1.6
	if is_instance_valid(_guest_ship):
		var turn: float = time * 0.22
		_guest_ship.position = Vector3(cos(turn) * 8.6, 2.6 + sin(turn * 2.0) * 0.5, sin(turn) * 8.6)
		_guest_ship.rotation.y = -turn + PI
	_tick_beam(delta)
	_tick_news_mark(time)
	if not can_look() or _arrived_at != _stage._current_sys_idx:
		_arrived = 0.0
		_coming = {}
		_arrived_at = _stage._current_sys_idx
	else:
		_arrived += delta
	if _arrived > LOOK_AFTER and _arrived - delta <= LOOK_AFTER:
		tell_news(int(Time.get_unix_time_from_system() / 86400.0))
	if not _coming.is_empty():
		_coming["left"] -= delta
		if float(_coming["left"]) <= 0.0 or (_coming["there"] as Vector3).angle_to(_stage._flight.up) < 0.42:
			raise_news()
	var open: bool = can_give()
	if open != _row.visible:
		_row.visible = open
		if not open:
			_chosen = ""
		for key: String in _orbs:
			UITheme.set_orb_active(_orbs[key], false)
		_stage.call_deferred("_sync_hud_geometry")
	if open:
		_place_row()
	if watching:
		_run_film(delta)
	_tick_tags(delta)


func _tag_blockers() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if _card != null and is_instance_valid(_card) and _card.visible and _card.size.x > 1.0 and _card.size.y > 1.0:
		rects.append(_card.get_global_rect())
	if _stage._hud_canvas != null and is_instance_valid(_stage._hud_canvas) and _stage._hud_canvas.visible:
		for r: Rect2 in _stage._hud_rects():
			rects.append(r)
		if _row != null and is_instance_valid(_row) and _row.visible and _row.size.x > 1.0 and _row.size.y > 1.0:
			var rr: Rect2 = _row.get_global_rect()
			# Include the bottom orb's label that hangs below the row bounds.
			rects.append(Rect2(rr.position, Vector2(rr.size.x, rr.size.y + 20.0)))
		if _stage._bond != null and is_instance_valid(_stage._bond):
			var br: Control = _stage._bond.offer_row()
			if br != null and br.visible and br.size.x > 1.0 and br.size.y > 1.0:
				var brect: Rect2 = br.get_global_rect()
				rects.append(Rect2(brect.position, Vector2(brect.size.x, brect.size.y + 20.0)))
		rects.append(Rect2(LayoutManager.viewport_size.x - 76.0, 0.0, 76.0, 76.0))
	return rects


static func _rect_gap(a: Rect2, b: Rect2) -> float:
	var dx: float = maxf(0.0, maxf(b.position.x - a.end.x, a.position.x - b.end.x))
	var dy: float = maxf(0.0, maxf(b.position.y - a.end.y, a.position.y - b.end.y))
	return Vector2(dx, dy).length()


func _tag_screen_rect(tag: Label3D, cam: Camera3D) -> Rect2:
	var pos: Vector3 = tag.global_position
	var mid: Vector2 = cam.unproject_position(pos)
	var font: Font = tag.font if tag.font != null else UITheme.get_ui_font(700)
	var world_sz: Vector2 = font.get_string_size(tag.text, HORIZONTAL_ALIGNMENT_CENTER, -1, tag.font_size) * tag.pixel_size
	var half_w: float = clampf(mid.distance_to(cam.unproject_position(pos + cam.global_basis.x * (world_sz.x * 0.5))), 10.0, 140.0)
	var half_h: float = clampf(mid.distance_to(cam.unproject_position(pos + cam.global_basis.y * (world_sz.y * 0.5))), 8.0, 48.0)
	return Rect2(mid - Vector2(half_w, half_h), Vector2(half_w * 2.0, half_h * 2.0))


func _fade_tag(tag: Label3D, shown: bool, blockers: Array[Rect2], delta: float) -> void:
	if tag == null or not is_instance_valid(tag):
		return
	var cam: Camera3D = _stage._cam
	var want: float = 0.0
	if shown and cam != null and is_instance_valid(cam) and not cam.is_position_behind(tag.global_position):
		want = 1.0
		if not blockers.is_empty():
			var box: Rect2 = _tag_screen_rect(tag, cam)
			var gap: float = INF
			for rect: Rect2 in blockers:
				gap = minf(gap, _rect_gap(box, rect))
			want = smoothstep(TAG_MARGIN, TAG_MARGIN + TAG_FEATHER, gap)
	var cur: float = float(tag.get_meta("tag_fade", want))
	cur = move_toward(cur, want, delta * TAG_FADE_SPEED) if delta > 0.0 else want
	tag.set_meta("tag_fade", cur)
	tag.modulate.a = cur
	tag.outline_modulate.a = 0.9 * cur
	tag.visible = cur > 0.01


func _tick_tags(delta: float) -> void:
	var cam: Camera3D = _stage._cam
	if cam == null or not is_instance_valid(cam):
		return
	var blockers: Array[Rect2] = _tag_blockers()
	var on_planet: bool = _stage._zoom_tier == _stage.ZoomTier.PLANET
	for thing: Dictionary in _things:
		var node: Node3D = thing["node"]
		if not is_instance_valid(node):
			continue
		# On the far side the name would shine through the rim.
		var shown: bool = on_planet and bool(thing["named"]) and node.global_position.normalized().dot(cam.global_position.normalized()) > 0.35
		_fade_tag(thing["tag"] as Label3D, shown, blockers, delta)
	if is_instance_valid(_guest_tag):
		var guest_shown: bool = on_planet and not watching and is_instance_valid(_guest_ship) and _guest_ship.visible
		_fade_tag(_guest_tag, guest_shown, blockers, delta)


## Whether the ship is over the home planet of somebody else and nothing distracts from it.
func can_look() -> bool:
	var sys: Dictionary = _stage._systems[_stage._current_sys_idx]
	if watching or _stage._zoom_tier != _stage.ZoomTier.PLANET or _stage._current_planet_idx != 0 or _is_own_home():
		return false
	return not bool(sys["hostile"]) and str(sys["owner"]) != "Unbesiedelt" and not bool(sys["planets"][0].get("destroyed", false)) and _stage._enemies.is_empty()


## Shows what others have built on their planet since the last visit. Peoples of the galaxy build
## as well, at most one thing a day, so this works without a connection.
func tell_news(day: int) -> void:
	var idx: int = _stage._current_sys_idx
	var sys: Dictionary = _stage._systems[idx]
	var p: Dictionary = sys["planets"][0]
	var who: String = str(sys["owner"])
	var kind: String = ""
	if homes.has(idx):
		kind = homes[idx]["news"]
		var newest: Array = _newest(idx)
		if newest.is_empty():
			return
		who = homes[idx]["by"]
		# The ship stops a little above it on the screen, so that it does not hide what comes up.
		var there: Vector3 = _stage._to_land().inverse() * (newest[0] as Vector3)
		_stage._flight.go((there + Vector3.UP.slide(there).normalized() * 0.3).normalized() * GROUND)
		_coming = {"there": there, "left": 5.0}
	else:
		var last: int = int(p.get("built_day", 0))
		p["built_day"] = maxi(day, last)
		if last == 0 or day <= last or _stage._get_planet_kind(p) == "gas":
			return
		var lakes: int = PlanetWork.places(p, "lake").size()
		var fires: int = PlanetWork.places(p, "volcano").size()
		kind = "lake" if lakes <= fires else "volcano"
		if mini(lakes, fires) >= int(PlanetWork.MOST[kind]):
			return
		_stage._work_planet(p, TONES[kind], kind)
		AudioSynth.play_build()
	_stage._set_status("Neu bei %s seit deinem letzten Besuch: %s!" % [who, HomeRules.WORKS[kind]])


## What is new on the planet of another player as [direction, sort], or empty.
func _newest(idx: int) -> Array:
	var kind: String = homes[idx]["news"]
	var all: Array = PlanetWork.places({"marks": HomeRules.spread_marks(homes[idx]["planet"]["marks"])}, kind) if not kind.is_empty() else []
	return all[-1] if not all.is_empty() else []


## The ship is there: now it comes up out of the ground.
func raise_news() -> void:
	_coming = {}
	var idx: int = _stage._current_sys_idx
	var newest: Array = _newest(idx)
	if newest.is_empty():
		return
	var kind: String = homes[idx]["news"]
	homes[idx]["news"] = ""
	var p: Dictionary = _stage._systems[idx]["planets"][0]
	PlanetWork.mark(p, kind, newest[0], newest[1])
	_stage._show_work(p, newest[0], TONES[kind], kind)
	AudioSynth.play_build()


func _tick_news_mark(time: float) -> void:
	var show_it: bool = not news.is_empty() and not watching
	if show_it and _news_mark == null:
		_news_mark = RaidVisit.bubble(HomeRules.ICONS[news[0]["kind"]], 0)
		add_child(_news_mark)
	elif not show_it and _news_mark != null:
		_news_mark.queue_free()
		_news_mark = null
	if _news_mark != null:
		place_mark(_news_mark, time)


## A bubble over the own home, in whichever view the player is.
func place_mark(mark: Node3D, time: float) -> void:
	var at_home: bool = _stage._current_sys_idx == _stage._home_sys_idx
	var sway: float = 0.12 * sin(time * 2.4)
	mark.scale = Vector3.ONE
	match _stage._zoom_tier:
		_stage.ZoomTier.GALAXY:
			mark.visible = not _stage._core_fight
			mark.scale = Vector3.ONE * 1.8
			mark.position = (_stage._systems[_stage._home_sys_idx]["pos"] as Vector3) + Vector3(0.0, 3.0 + sway, -1.6)
		_stage.ZoomTier.SYSTEM:
			mark.visible = at_home
			var node: Node3D = _stage._systems[_stage._home_sys_idx]["planets"][0].get("sys_node") as Node3D
			if at_home and is_instance_valid(node):
				mark.position = node.position + Vector3(0.0, 3.3 + sway, 0.0)
		_:
			mark.visible = _is_own_home()
			mark.position = Vector3(0.0, 8.6 + sway, 0.0)


# ------------------------------------------------------------------------------
# THE FILM
# ------------------------------------------------------------------------------
func _watch() -> void:
	if _stage._current_sys_idx != _stage._home_sys_idx:
		_stage._jump_to_system(_stage._home_sys_idx)
	_stage._current_planet_idx = 0
	_stage._refresh_planet_visuals()
	_stage._set_zoom_tier(_stage.ZoomTier.PLANET)
	watching = true
	_stage._hud_canvas.visible = false
	_stage._ship.visible = false
	TouchInput.set_gameplay_capture(false)
	_card.visible = true
	_film_thing = _put(news[0])
	_film_ship = _stage._fit_machine(news[0]["ship"] if not (news[0]["ship"] as Dictionary).is_empty() else MachineMaker.roll(int(news[0]["at"]) % 97, "spaceship"), 2.6)
	add_child(_film_ship)
	_turn_from = _stage._active_planet_mesh.quaternion
	var now: Vector3 = _turn_from * _ground_for(news[0])
	_turn_to = Quaternion(now, STAGE_SPOT.normalized()) * _turn_from
	watch_again()


func watch_again() -> void:
	_clock = 0.0
	_landed = false
	_again.visible = false
	_on.text = "Überspringen"
	(_film_thing["body"] as Node3D).scale = Vector3.ONE * 0.01
	_film_thing["named"] = false
	_film_ship.visible = true
	_title.text = "%s fliegt deinen Planeten an" % news[0]["by"]
	_text.text = "Was ist da an Bord?"


## The camera of the film: closer than in the game and in the middle.
func place_camera(cam: Camera3D) -> void:
	place_camera_view(cam)


static func place_camera_view(cam: Camera3D) -> void:
	var back: float = 1.35 if LayoutManager.is_portrait else 1.12
	cam.fov = 58.0
	cam.look_at_from_position(Vector3(0.0, 6.4, 2.0) + Vector3(0.0, 2.3, 8.4) * back, Vector3(0.0, 6.3 if LayoutManager.is_portrait else 7.0, 2.0))


func _run_film(delta: float) -> void:
	_clock += delta
	var planet: Node3D = _stage._active_planet_mesh
	planet.quaternion = _turn_from.slerp(_turn_to, smoothstep(0.0, 1.6, _clock)).normalized()
	var spot: Vector3 = STAGE_SPOT.normalized() * GROUND
	var hover: Vector3 = spot + Vector3(0.0, 3.3, 0.0)
	var start: Vector3 = Vector3(16.0, 12.0, -12.0)
	var bend: Vector3 = Vector3(6.0, 11.0, 3.0)
	var gone: Vector3 = Vector3(-17.0, 13.0, -8.0)
	var at: Vector3 = hover
	var last: float = FLIGHT + BEAM + LEAVE
	if _clock < FLIGHT:
		var t: float = 1.0 - pow(1.0 - _clock / FLIGHT, 2.0)
		at = start.lerp(bend, t).lerp(bend.lerp(hover, t), t)
	elif _clock > FLIGHT + BEAM:
		at = hover.lerp(gone, pow(clampf((_clock - FLIGHT - BEAM) / LEAVE, 0.0, 1.0), 2.0))
	at.y += 0.10 * sin(_clock * 3.0)
	var way: Vector3 = at - _film_ship.position
	if way.length() > 0.03 and (_clock < FLIGHT * 0.85 or _clock > FLIGHT + BEAM):
		_film_ship.rotation.y = lerp_angle(_film_ship.rotation.y, atan2(way.x, way.z), minf(1.0, delta * 7.0))
	_film_ship.position = at
	if _clock >= FLIGHT and not _landed:
		_landed = true
		_grow(_film_thing["body"])
		_shine(hover, spot, BEAM)
		AudioSynth.play_sing(1.1)
		_text.text = "%s setzt %s ab." % [news[0]["by"], HomeRules.WHAT[news[0]["kind"]]]
	_film_thing["named"] = _clock > FLIGHT + BEAM
	if _clock >= last and not _again.visible:
		_film_ship.visible = false
		_title.text = "%s schenkt dir %s" % [news[0]["by"], HomeRules.WHAT[news[0]["kind"]]]
		_text.text = "Das Geschenk bleibt hier stehen. Dazu gibt es %d Lumen." % HomeRules.THANKS
		_again.visible = true
		_on.text = "Weiter"
		AudioSynth.play_evolve()
	_place_card()


func close() -> void:
	AudioSynth.play_click()
	SharedWorldManager.mark_gift_seen(int(news[0]["at"]))
	GameState.add_sporebucks(HomeRules.THANKS)
	_stage._set_status("%s hat dir %s dagelassen (+%d Lumen)." % [news[0]["by"], HomeRules.WHAT[news[0]["kind"]], HomeRules.THANKS])
	news.pop_front()
	watching = false
	_film_ship.queue_free()
	_beam_left = 0.0
	_card.visible = false
	_stage._ship.visible = true
	_stage._hud_canvas.visible = true
	_stage._active_planet_mesh.rotation_degrees = _stage.PLANET_TILT
	_stage._refresh_planet_visuals()
	TouchInput.set_gameplay_capture(true)
	_stage._sync_hud_geometry()


# ------------------------------------------------------------------------------
# LIGHT AND CARDS
# ------------------------------------------------------------------------------
static func make_beam() -> MeshInstance3D:
	var tube: CylinderMesh = CylinderMesh.new()
	tube.top_radius = 0.22
	tube.bottom_radius = 0.85
	tube.height = 1.0
	tube.radial_segments = 20
	tube.cap_top = false
	tube.cap_bottom = false
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.88, 0.50, 0.34)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = tube
	mi.material_override = mat
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _shine(from: Vector3, to: Vector3, seconds: float) -> void:
	_beam_from = from
	_beam_to = to
	_beam_left = seconds


func _tick_beam(delta: float) -> void:
	_beam.visible = _beam_left > 0.0
	if not _beam.visible:
		return
	_beam_left -= delta
	var line: Vector3 = _beam_from - _beam_to
	if line.length() < 0.1:
		return
	var wide: float = clampf(_beam_left * 4.0, 0.0, 1.0)
	_beam.quaternion = Quaternion(Vector3.UP, line.normalized())
	_beam.scale = Vector3(wide, line.length(), wide)
	_beam.position = (_beam_from + _beam_to) * 0.5


func _build_ui() -> void:
	_row = VBoxContainer.new()
	_row.name = "GiftRow"
	_row.visible = false
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 24)
	_stage._hud_canvas.add_child(_row)
	var head: Label = _make_label(13)
	head.text = "Geschenk"
	head.add_theme_color_override("font_color", UITheme.ACCENT_AMBER)
	head.add_theme_color_override("font_outline_color", Color(0.016, 0.066, 0.079, 0.90))
	head.add_theme_constant_override("outline_size", 5)
	_row.add_child(head)
	for kind: String in HomeRules.KINDS:
		var orb: Button = UITheme.make_action_orb(HomeRules.ICONS[kind], HomeRules.NAMES[kind], UITheme.ACCENT_AMBER, 54.0)
		orb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		orb.pressed.connect(_choose.bind(kind))
		_orbs[kind] = orb
		_row.add_child(orb)

	_ui = CanvasLayer.new()
	_ui.layer = 12
	add_child(_ui)
	_card = PanelContainer.new()
	_card.visible = false
	_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.BG_PANEL, UITheme.GLASS_RIM, 20, 1))
	_ui.add_child(_card)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	_card.add_child(rows)
	_title = _make_label(18)
	_text = _make_label(14)
	var line: HBoxContainer = HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 8)
	for part: Control in [_title, _text, line]:
		rows.add_child(part)
	_again = UITheme.make_secondary_button("Wiederholung", Vector2(130.0, 48.0), "play")
	_again.pressed.connect(watch_again)
	line.add_child(_again)
	_on = UITheme.make_primary_button("Weiter", Vector2(130.0, 48.0))
	_on.pressed.connect(close)
	line.add_child(_on)


func _make_label(font_size: int) -> Label:
	var l: Label = Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", UITheme.get_ui_font(700))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## At the right edge. On a wide screen the radar is there already, so the row stands beside it.
func _place_row() -> void:
	var view: Vector2 = LayoutManager.viewport_size
	_row.custom_minimum_size.x = 96.0
	_row.reset_size()
	var beside: float = 6.0 if LayoutManager.is_portrait else _stage._get_space_radar_size().x + 14.0
	_row.position = Vector2(view.x - _row.size.x - beside - float(LayoutManager.safe_area_insets.get("right", 0.0)), maxf(76.0, view.y * (0.40 if LayoutManager.is_portrait else 0.5) - _row.size.y * 0.5))


func gift_row() -> Control:
	return _row


func _place_card() -> void:
	var view: Vector2 = LayoutManager.viewport_size
	_card.custom_minimum_size.x = minf(480.0, view.x - 24.0)
	_card.reset_size()
	var low: float = 14.0 + float(LayoutManager.safe_area_insets.get("bottom", 0.0)) + (view.y * 0.08 if view.y > view.x else 0.0)
	_card.position = Vector2((view.x - _card.size.x) * 0.5, view.y - _card.size.y - low)
