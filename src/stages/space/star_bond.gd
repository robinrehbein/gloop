class_name StarBond
extends Node3D

## A bond with other players, purely asynchronous: whoever has left a gift may offer one, the other
## answers whenever they play next. Without a connection, peoples of the galaxy join. The bond feeds a beacon beside every member's home star with
## Glimmersalz, and the brightest beacons of the week stand side by side.

const BESIDE: Vector3 = Vector3(-4.6, 0.2, 0.4)
const GOLD: Color = Color(1.0, 0.80, 0.38)
const RETRY: float = 12.0
const FRESH: float = 60.0

var state: Dictionary = {}
## The bond with peoples of the galaxy, for playing without a connection.
var home: Dictionary = BondRules.fresh_home()
var fest_home: Dictionary = FestRules.fresh()
var _online: bool = false
var _stage: Node = null
var _wait: float = 1.6
var _busy: bool = false
var _acting: bool = false
var _marks: Node3D = null
var _light: Node3D = null
var _tall: float = 0.0
var _bubble: Node3D = null
var _row: VBoxContainer = null
var _ui: CanvasLayer = null
var _shade: ColorRect = null
var _card: PanelContainer = null
var _title: Label = null
var _text: Label = null
var _bars: Bars = null
var _people: Label = null
var _yes: Button = null
var _no: Button = null
var _fest_btn: Button = null
var _leave: Button = null
var _asker: Dictionary = {}
var _sure: bool = false
var _fest: FestPlanet = null


func _init(stage: Node) -> void:
	_stage = stage


func begin() -> void:
	_marks = Node3D.new()
	_stage._galaxy_group.add_child(_marks)
	_fest = FestPlanet.new(_stage, self)
	add_child(_fest)
	_fest.begin()
	_build_ui()


func store() -> Dictionary:
	var out: Dictionary = home.duplicate(true)
	out["fest"] = fest_home.duplicate(true)
	return out


func restore(raw: Variant) -> void:
	home = BondRules.clean_home(raw, _stage._systems.size())
	fest_home = FestRules.clean(raw.get("fest") if raw is Dictionary else null)


## Who lives here, as the bond knows them: another player, or a people of the galaxy.
func _id_at(idx: int) -> String:
	if _online:
		return _stage._visits.homes[idx]["id"] if _stage._visits.homes.has(idx) else ""
	return "" if _stage._visits.homes.has(idx) or idx == _stage._home_sys_idx else "volk%d" % idx


func is_friend(id: String) -> bool:
	return not state.is_empty() and not state["bond"].is_empty() and state["bond"]["members"].any(func(m: Dictionary) -> bool: return m["id"] == id)


## New neighbours have moved in, friends among them get their lane.
func refresh() -> void:
	if not state.is_empty():
		_mark_galaxy()


func is_open() -> bool:
	return is_card_open() or fest_active()


func is_card_open() -> bool:
	return _card != null and _card.visible


func close_card() -> void:
	_card.visible = false
	_shade.visible = false
	_stage._hud_canvas.visible = true


func fest_active() -> bool:
	return _fest != null and _fest.active


func fest_tick(delta: float, cam: Camera3D) -> void:
	if _fest != null:
		_fest.tick(delta, cam)


func do_fest(kind: String, spot: Array, tint: String, look: Dictionary) -> bool:
	if _online:
		return await _do("fest", {"kind": kind, "spot": spot, "tint": tint})
	return await _do("fest", {"kind": kind, "spot": spot, "tint": tint, "look": look, "author": SharedWorldManager.player_id, "by": "Du"})


func _do(deed: String, more: Dictionary = {}) -> bool:
	if _acting:
		return false
	if not _online:
		var now: int = int(Time.get_unix_time_from_system())
		var done: bool = BondRules.home_deed(home, deed, more, now, fest_home)
		_wait = FRESH
		take(BondRules.home_state(home, _stage._systems.map(func(s: Dictionary) -> String: return str(s["name"])), SharedWorldManager.player_id, now, _world_seed(), fest_home))
		return done
	_acting = deed != "look"
	# A look may be under way already.
	while _busy:
		await get_tree().process_frame
		if not is_inside_tree():
			return false
	_busy = true
	var body: Dictionary = {"deed": deed}
	body.merge(more)
	var answer: Dictionary = await SharedWorldManager.ask_server("/v1/bond", body)
	_busy = false
	if deed != "look":
		_acting = false
	if not is_inside_tree():
		return false
	var fresh: Dictionary = BondRules.clean(answer)
	_wait = RETRY if fresh.is_empty() else FRESH
	if fresh.is_empty():
		return false
	take(fresh)
	return fresh["done"]


func take(fresh: Dictionary) -> void:
	state = fresh
	var bond: Dictionary = state["bond"]
	var name: String = bond.get("name", "")
	if name != SharedWorldManager.bond_known():
		SharedWorldManager.mark_bond_known(name)
		if not name.is_empty():
			var others: Array = bond["members"].filter(func(m: Dictionary) -> bool: return m["id"] != SharedWorldManager.player_id).map(func(m: Dictionary) -> String: return m["by"])
			_stage._set_status("Du bist im „%s“, zusammen mit %s! Euer Leuchtfeuer steht in der Galaxie neben deiner Sonne." % [name, ", ".join(others)])
			AudioSynth.play_sing(1.1)
	if not bond.is_empty():
		_thank(BondRules.level(bond["light"]))
	_mark_galaxy()
	if _fest != null:
		_fest.refresh()
	if is_card_open():
		_fill()


func _world_seed() -> int:
	if _stage._systems.is_empty() or _stage._home_sys_idx < 0 or _stage._home_sys_idx >= _stage._systems.size():
		return 0
	return str(_stage._systems[_stage._home_sys_idx].get("name", "")).hash()


## Every step of the beacon thanks each member once a week.
func _thank(level: int) -> void:
	var before: int = SharedWorldManager.bond_thanked(state["week"])
	if level <= before:
		return
	SharedWorldManager.mark_bond_thanked(state["week"], level)
	var lumen: int = (level - before) * BondRules.THANKS
	GameState.add_sporebucks(lumen)
	_stage._set_status("Euer Leuchtfeuer brennt auf Stufe %d: +%d Lumen für jeden im Bund!" % [level, lumen])
	AudioSynth.play_evolve()


# ------------------------------------------------------------------------------
# IN THE GALAXY
# ------------------------------------------------------------------------------
func _mark_galaxy() -> void:
	for old: Node in _marks.get_children():
		old.queue_free()
	_light = null
	if _fest != null:
		_fest.clear_marker()
	var bond: Dictionary = state["bond"]
	if bond.is_empty():
		return
	var at: Vector3 = _stage._systems[_stage._home_sys_idx]["pos"]
	_light = Node3D.new()
	_light.name = "Beacon"
	_light.position = at + BESIDE
	_marks.add_child(_light)
	if _fest != null:
		_fest.mark_galaxy(_stage._galaxy_group, _light.position)
	_tall = 5.0 + 13.0 * BondRules.share(bond["light"])
	_light.add_child(_column(1.5, _tall, Color(1.0, 0.72, 0.30, 0.42)))
	_light.add_child(_column(0.55, _tall * 0.94, Color(1.0, 0.95, 0.76, 0.95)))
	for i: int in range(1 + BondRules.level(bond["light"])):
		var ring: MeshInstance3D = _stage._make_halo_ring(1.9 - 0.3 * float(i), 0.12, Color(1.0, 0.82, 0.42, 0.9), 40)
		ring.position.y = 0.05 + _tall * 0.22 * float(i)
		_light.add_child(ring)
	var tag: Label3D = HomeVisits.make_tag(str(bond["name"]).trim_prefix("Bund der "), 0.026)
	tag.modulate = GOLD
	tag.position = Vector3(-0.6, _tall * 0.95 + 0.6, 0.0)
	_light.add_child(tag)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.78, 0.36, 0.62)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	for idx: int in (_stage._visits.homes.keys() if _online else self.home["members"]):
		if is_friend(_id_at(idx)):
			_marks.add_child(_stage._make_starlane_beam(at, _stage._systems[idx]["pos"], mat))


static func _column(wide: float, tall: float, color: Color) -> MeshInstance3D:
	var tube: CylinderMesh = CylinderMesh.new()
	tube.bottom_radius = wide
	tube.top_radius = wide * 0.35
	tube.height = tall
	tube.radial_segments = 20
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	var fade: Gradient = Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 1.0)])
	fade.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	var skin: GradientTexture2D = GradientTexture2D.new()
	skin.gradient = fade
	# The side of a cylinder takes the upper half of its texture.
	skin.fill_from = Vector2(0.5, 0.0)
	skin.fill_to = Vector2(0.5, 0.5)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = skin
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = tube
	mi.material_override = mat
	mi.position.y = tall * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## True if the tap was meant for this.
func tap(screen: Vector2) -> bool:
	if fest_active():
		return true
	if is_card_open():
		return true
	if _bubble != null and _bubble.visible and _stage._cam.unproject_position(_bubble.global_position).distance_to(screen) < 46.0:
		_open(state["asks"][0])
		return true
	if _fest != null and _fest.tap_galaxy(screen):
		return true
	if _light == null or _stage._zoom_tier != _stage.ZoomTier.GALAXY:
		return false
	var foot: Vector2 = _stage._cam.unproject_position(_light.global_position)
	var top: Vector2 = _stage._cam.unproject_position(_light.global_position + Vector3.UP * _tall)
	if Geometry2D.get_closest_point_to_segment(screen, foot, top).distance_to(screen) > 34.0:
		return false
	_open({})
	return true


# ------------------------------------------------------------------------------
# EVERY FRAME
# ------------------------------------------------------------------------------
func tick(delta: float) -> void:
	_wait -= delta
	if _online != SharedWorldManager.online_enabled and not _busy:
		_online = SharedWorldManager.online_enabled
		state = {}
		_wait = 0.0
		if fest_active():
			_fest.close()
		if is_card_open():
			close()
		for old: Node in _marks.get_children():
			old.queue_free()
		if _fest != null:
			_fest.clear_marker()
		_light = null
	if _wait <= 0.0 and not _busy:
		_wait = FRESH
		_do("look")
	var time: float = _stage._anim_time
	if is_instance_valid(_light):
		_light.scale = Vector3(1.0 + 0.07 * sin(time * 2.1), 1.0 + 0.03 * sin(time * 3.4), 1.0 + 0.07 * sin(time * 2.1))
	_tick_bubble(time)
	var offer: bool = can_offer()
	if offer != _row.visible:
		_row.visible = offer
		_stage.call_deferred("_sync_hud_geometry")
	if offer:
		_row.reset_size()
		var view: Vector2 = LayoutManager.viewport_size
		var beside: float = 6.0 if LayoutManager.is_portrait else _stage._get_space_radar_size().x + 14.0
		_row.position = Vector2(view.x - _row.size.x - beside - float(LayoutManager.safe_area_insets.get("right", 0.0)), view.y * (0.40 if LayoutManager.is_portrait else 0.5) - _row.size.y * 0.5)
	if is_card_open():
		_place_card()


## A question waits as a bubble at the own home, after the gifts have been looked at.
func _tick_bubble(time: float) -> void:
	var waits: bool = not state.is_empty() and not state["asks"].is_empty() and _stage._visits.news.is_empty() and not _stage._visits.watching
	if waits and _bubble == null:
		_bubble = RaidVisit.bubble("heart", 0)
		add_child(_bubble)
		_stage._set_status("%s bietet dir einen Bund an! Tipp auf das Herz." % state["asks"][0]["by"])
	elif not waits and _bubble != null:
		_bubble.queue_free()
		_bubble = null
	if _bubble != null:
		_stage._visits.place_mark(_bubble, time)


# ------------------------------------------------------------------------------
# OFFERING
# ------------------------------------------------------------------------------
func can_offer() -> bool:
	var visits: HomeVisits = _stage._visits
	var idx: int = _stage._current_sys_idx
	if state.is_empty() or _acting or visits.watching or _stage._zoom_tier != _stage.ZoomTier.PLANET or _stage._current_planet_idx != 0:
		return false
	var id: String = _id_at(idx)
	if id.is_empty() or not visits.given.has(idx):
		return false
	return not is_friend(id) and not state["asked"].has(id) and not (state["bond"].get("members", []) as Array).size() >= BondRules.SIZE


func _offer() -> void:
	if not can_offer():
		return
	var idx: int = _stage._current_sys_idx
	var by: String = _stage._visits.homes[idx]["by"] if _online else str(_stage._systems[idx]["name"])
	AudioSynth.play_click()
	var alone: bool = home["members"].is_empty()
	if await _do("ask", {"target_id": _id_at(idx)}):
		AudioSynth.play_sing(1.1)
		if _online:
			_stage._set_status("%s sieht deine Frage beim nächsten Mal." % by)
		elif not alone:
			_stage._set_status("%s ist jetzt in eurem Bund!" % by)
	else:
		_stage._set_status("Das geht gerade nicht. Vielleicht ist %s schon in einem anderen Bund." % by)


# ------------------------------------------------------------------------------
# THE CARD
# ------------------------------------------------------------------------------
func _open(asker: Dictionary) -> void:
	AudioSynth.play_click()
	_asker = asker
	_sure = false
	_card.visible = true
	_shade.visible = true
	_stage._hud_canvas.visible = false
	TouchInput.set_gameplay_capture(false)
	_fill()
	_place_card()


func close() -> void:
	AudioSynth.play_click()
	close_card()
	TouchInput.set_gameplay_capture(true)
	_stage._sync_hud_geometry()


func portion() -> int:
	return mini(BondRules.PORTION, mini(int(_stage._spice_cargo), BondRules.A_WEEK - _own_light()))


func _own_light() -> int:
	for m: Dictionary in state["bond"].get("members", []):
		if m["id"] == SharedWorldManager.player_id:
			return m["light"]
	return 0


func _fill() -> void:
	var bond: Dictionary = state["bond"]
	var question: bool = not _asker.is_empty()
	if not question and bond.is_empty():
		close()
		return
	_bars.visible = not question
	_people.visible = not question
	_fest_btn.visible = not question
	_leave.visible = not question
	_leave.text = "Wirklich verlassen?" if _sure else "Bund verlassen"
	if question:
		_title.text = "%s bietet dir einen Bund an" % _asker["by"]
		_text.text = "Volk: %s. Zusammen speist ihr ein Leuchtfeuer mit Glimmersalz. Je heller es brennt, desto mehr Lumen bekommt jeder. Ihr müsst nie gleichzeitig spielen." % _asker["species"]
		_yes.text = "Bund schließen"
		_no.text = "Nein, danke"
		_yes.disabled = _acting
		return
	_title.text = bond["name"]
	var next: Array = BondRules.STEPS.filter(func(s: int) -> bool: return s > bond["light"])
	var when: String = BondRules.time_left(state["left"])
	_text.text = ("Noch %d Glimmersalz bis Stufe %d, dann bekommt jeder %d Lumen (%s)." % [next[0] - bond["light"], BondRules.level(bond["light"]) + 1, BondRules.THANKS, when]) if not next.is_empty() else "Höchste Stufe erreicht! Montag beginnt ein neues Feuer (%s)." % when
	_bars.columns = BondRules.columns(state)
	_bars.queue_redraw()
	_people.text = "   ".join(bond["members"].map(func(m: Dictionary) -> String: return "%s  %d" % ["Du" if m["id"] == SharedWorldManager.player_id else m["by"], m["light"]]))
	var some: int = portion()
	_yes.disabled = some <= 0 or _acting
	_yes.text = "%d Glimmersalz geben" % some if some > 0 else ("Für diese Woche genug" if _own_light() >= BondRules.A_WEEK else "Kein Glimmersalz an Bord")
	_no.text = "Schließen"


func _on_yes() -> void:
	AudioSynth.play_click()
	if not _asker.is_empty():
		var by: String = _asker["by"]
		var id: String = _asker["id"]
		_asker = {}
		_yes.disabled = true
		if await _do("yes", {"target_id": id}):
			return
		close()
		_stage._set_status("Der Bund mit %s kam nicht zustande." % by)
		return
	var some: int = portion()
	if some <= 0 or _acting:
		return
	# On board until the server has it, so nothing gets lost on the way.
	_yes.disabled = true
	if await _do("feed", {"amount": some}):
		_stage._spice_cargo = maxi(0, _stage._spice_cargo - some)
		AudioSynth.play_dna()
		_bars.flash = 1.0
	else:
		_stage._set_status("Das Glimmersalz bleibt an Bord: Der Server antwortet nicht.")
	if is_open():
		_fill()


func _on_no() -> void:
	if not _asker.is_empty():
		_do("no", {"target_id": _asker["id"]})
	close()


func _on_leave() -> void:
	AudioSynth.play_click()
	if not _sure:
		_sure = true
		_leave.text = "Wirklich verlassen?"
		return
	if await _do("leave"):
		_stage._set_status("Du hast den Bund verlassen.")


func _build_ui() -> void:
	_row = VBoxContainer.new()
	_row.name = "BondRow"
	_row.visible = false
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var orb: Button = UITheme.make_action_orb("heart", "Bund", UITheme.ACCENT_AMBER, 60.0)
	orb.pressed.connect(_offer)
	_row.add_child(orb)
	_stage._hud_canvas.add_child(_row)
	_ui = CanvasLayer.new()
	_ui.layer = 12
	add_child(_ui)
	_shade = ColorRect.new()
	_shade.color = Color(0.0, 0.02, 0.05, 0.55)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	_ui.add_child(_shade)
	_card = PanelContainer.new()
	_card.name = "BondCard"
	_card.visible = false
	_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.BG_PANEL, UITheme.GLASS_RIM, 20, 1))
	_ui.add_child(_card)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	_card.add_child(rows)
	_title = _stage._visits._make_label(22)
	_title.add_theme_color_override("font_color", GOLD)
	_bars = Bars.new()
	_text = _stage._visits._make_label(15)
	_people = _stage._visits._make_label(14)
	_people.add_theme_color_override("font_color", GOLD)
	var line: BoxContainer = BoxContainer.new()
	line.name = "BondLine"
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 8)
	_leave = Button.new()
	_leave.flat = true
	_leave.custom_minimum_size = Vector2(150.0, 40.0)
	_leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_leave.add_theme_font_size_override("font_size", 13)
	_leave.add_theme_color_override("font_color", Color(0.70, 0.80, 0.84))
	_leave.pressed.connect(_on_leave)
	_fest_btn = UITheme.make_secondary_button("Festplanet besuchen", Vector2(220.0, 44.0), "planet")
	_fest_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fest_btn.pressed.connect(func() -> void:
		if _fest != null:
			_fest.open()
	)
	for part: Control in [_title, _bars, _text, _people, _fest_btn, line, _leave]:
		rows.add_child(part)
	_no = UITheme.make_secondary_button("Schließen", Vector2(104.0, 44.0))
	_no.pressed.connect(_on_no)
	line.add_child(_no)
	_yes = UITheme.make_primary_button("Geben", Vector2(168.0, 44.0))
	_yes.pressed.connect(_on_yes)
	line.add_child(_yes)


func offer_row() -> Control:
	return _row


func _place_card() -> void:
	var view: Vector2 = LayoutManager.viewport_size
	var short_h: bool = view.y <= 460.0
	var narrow: bool = view.x < 400.0
	_bars.custom_minimum_size.y = clampf(view.y * (0.20 if short_h else 0.36), 72.0 if short_h else 160.0, 310.0)
	_card.custom_minimum_size.x = minf(640.0, view.x - 24.0)
	var rows: VBoxContainer = _card.get_child(0) as VBoxContainer
	if rows != null:
		rows.add_theme_constant_override("separation", 4 if short_h else 8)
		var line: BoxContainer = rows.get_node_or_null("BondLine") as BoxContainer
		if line != null:
			line.vertical = narrow
	_card.reset_size()
	_card.position = (view - _card.size) * 0.5


## The beacons of the week side by side, as columns of light.
class Bars extends Control:
	var columns: Array = []
	var flash: float = 0.0
	var _shown: Array[float] = []

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			_shown.clear()
			return
		flash = maxf(0.0, flash - delta * 1.4)
		_shown.resize(columns.size())
		var most: float = 0.2
		for c: Dictionary in columns:
			most = maxf(most, BondRules.share(c["light"]))
		for i: int in range(columns.size()):
			_shown[i] = lerpf(_shown[i], BondRules.share(columns[i]["light"]) / most, 1.0 - exp(-delta * 4.0))
		queue_redraw()

	func _draw() -> void:
		if columns.is_empty() or _shown.size() != columns.size():
			return
		var font: Font = UITheme.get_ui_font(700)
		var room: float = minf(size.x / float(columns.size()), 170.0)
		var from: float = (size.x - room * float(columns.size())) * 0.5
		var ground: float = size.y - 52.0
		var time: float = Time.get_ticks_msec() * 0.001
		for i: int in range(columns.size()):
			var c: Dictionary = columns[i]
			var own: bool = c["own"]
			var color: Color = GOLD if own else Color(0.36, 0.84, 0.92)
			var x: float = from + room * (float(i) + 0.5)
			var tall: float = 14.0 + (ground - 46.0) * _shown[i] * (1.0 + 0.012 * sin(time * 3.0 + float(i) * 1.7))
			var wide: float = minf(room * 0.36, 42.0)
			# Bright along the middle, fading to both sides and upwards.
			for layer: Array in [[1.0, 0.50 + 0.4 * flash * float(own), color], [0.42, 0.95, color.lerp(Color.WHITE, 0.65)]]:
				var core: Color = Color(layer[2], layer[1])
				var none: Color = Color(core, 0.0)
				for side: float in [-1.0, 1.0]:
					var w: float = wide * float(layer[0]) * side
					draw_polygon(PackedVector2Array([Vector2(x, ground), Vector2(x + w, ground), Vector2(x + w * 0.5, ground - tall), Vector2(x, ground - tall)]),
						PackedColorArray([core, none, none, none]))
			draw_set_transform(Vector2(x, ground), 0.0, Vector2(1.0, 0.28))
			draw_arc(Vector2.ZERO, wide * 1.1, 0.0, TAU, 40, color, 3.0, true)
			draw_set_transform(Vector2.ZERO)
			var head: float = ground - tall - 8.0
			_write(font, Vector2(x, head), str(c["light"]), 20, color.lerp(Color.WHITE, 0.4), room)
			var who: String = str(c["name"]).trim_prefix("Bund der ")
			_write(font, Vector2(x, ground + 30.0), "%d." % c["place"], 14, Color(0.80, 0.90, 0.94), room)
			_write(font, Vector2(x, ground + 47.0), who, 14 if room > 110.0 else 12, color.lerp(Color.WHITE, 0.25), room)

	func _write(font: Font, at: Vector2, what: String, px: int, color: Color, room: float) -> void:
		draw_string_outline(font, at - Vector2(room * 0.5, 0.0), what, HORIZONTAL_ALIGNMENT_CENTER, room, px, 5, Color(0.02, 0.07, 0.10, 0.9))
		draw_string(font, at - Vector2(room * 0.5, 0.0), what, HORIZONTAL_ALIGNMENT_CENTER, room, px, color)
