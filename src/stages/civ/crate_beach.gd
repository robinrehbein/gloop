class_name CrateBeach
extends Node

## The own beach, where travelling crates arrive: the model on the water, the card with all stamps
## and the talk with the server. Offline the crates of far coasts come and go by the clock.

const CivGlobeNav = preload("res://src/stages/civ/civ_globe_nav.gd")
const MeshFuse = preload("res://src/visual/mesh_fuse.gd")

const WAIT: float = 8.0
## The water in front of the capital, and where the crate comes from and drifts off to.
const SHORE: Vector3 = Vector3(0.13, -0.235, 0.96)
const FAR: Vector3 = Vector3(0.62, -0.46, 0.64)
const SAIL: float = 4.5

## What lies on the beach: "found", "news", "send" or nothing.
var state: String = ""
var _stage: Node = null
## Kept in the save: the crate sent without a server, the last crate of a far coast, stamps told of.
var _book: Dictionary = {}
var _mine: Dictionary = {}
var _found: Dictionary = {}
var _from_server: bool = false
var _wait: float = WAIT
var _asking: bool = false
var _raft: Node3D = null
var _way: float = 0.0 # 0 far out, 1 at the beach.
var _leaving: bool = false
var _clock: float = 0.0
var _lean: float = 0.30
var _ui: CanvasLayer = null
var _card: PanelContainer = null
var _title: Label = null
var _text: Label = null
var _stamps: GridContainer = null
var _choice: HFlowContainer = null
var _on: Button = null
var _busy: bool = false
var _wide: float = 0.0 # Opening of the camera without the card.
var _lens: Tween = null


func _init(stage: Node, globe: Node3D) -> void:
	_stage = stage
	name = "CrateBeach"
	_raft = _build_raft()
	_raft.visible = false
	globe.add_child(_raft)


func _ready() -> void:
	_build_card()
	LayoutManager.layout_changed.connect(func(_info: Dictionary) -> void: _place_card())


func store() -> Dictionary:
	return _book.duplicate(true)


func restore(raw: Variant) -> void:
	_book = {}
	if raw is Dictionary:
		var own: Dictionary = CrateRules.clean((raw as Dictionary).get("mine"))
		if not own.is_empty():
			_book["mine"] = own
			_book["told"] = clampi(CrateRules.whole(raw.get("told")), 1, CrateRules.FULL)
		_book["met"] = maxi(0, CrateRules.whole(raw.get("met")))


static func now() -> int:
	return int(Time.get_unix_time_from_system())


func is_open() -> bool:
	return _card != null and _card.visible


func run(delta: float) -> void:
	_clock += delta
	if state.is_empty() and not _leaving and not _asking:
		_wait -= delta
		if _wait <= 0.0:
			look()
	if not _raft.visible:
		return
	_lean = lerpf(_lean, 0.75 if is_open() else 0.30, minf(1.0, delta * 4.0))
	_way = clampf(_way + delta / SAIL * (-1.0 if _leaving else 1.0), 0.0, 1.0)
	_place_raft()
	if _leaving and _way <= 0.0:
		_leaving = false
		_raft.visible = false


func _is_online() -> bool:
	return SharedWorldManager.online_enabled and SharedWorldManager.has_online_data()


## Looks what the sea has brought. Asks the server if there is one, far coasts fill the gaps.
func look() -> void:
	_wait = 90.0
	_asking = true
	var answer: Dictionary = {}
	if _is_online():
		answer = await SharedWorldManager.ask_server("/v1/crate", {"deed": "look"})
		if not is_inside_tree():
			return
	_asking = false
	_take(answer)
	_choose_state()


func _take(answer: Dictionary) -> void:
	_from_server = bool(answer.get("ok", false))
	if _from_server:
		_mine = CrateRules.clean(answer.get("mine"))
		_found = CrateRules.clean(answer.get("found"))
	else:
		_mine = _book.get("mine", {})
		_found = {}
		if not _mine.is_empty():
			CrateRules.travel(_mine, now())
	if _found.is_empty() and now() / CrateRules.PAUSE > int(_book.get("met", 0)) / CrateRules.PAUSE:
		_found = CrateRules.from_far(now())


func _told() -> int:
	return SharedWorldManager.crate_told(int(_mine["id"])) if _from_server else int(_book.get("told", 1))


func _choose_state() -> void:
	state = ""
	if not _found.is_empty():
		state = "found"
	elif not _mine.is_empty() and (_mine["stamps"] as Array).size() > _told():
		state = "news"
	elif _mine.is_empty() or CrateRules.is_home(_mine, now()):
		state = "send"
	if state.is_empty():
		return
	_leaving = false
	_way = 0.35 if state == "found" or state == "news" else 1.0
	_raft.visible = true
	_place_raft()


func _place_raft() -> void:
	var t: float = smoothstep(0.0, 1.0, _way)
	var n: Vector3 = FAR.normalized().slerp(SHORE.normalized(), t)
	# The lock looks south, where the eye is, and the bow rises towards it.
	var side: Vector3 = Vector3.UP.cross(n).normalized()
	var turn: Basis = Basis(side, n, side.cross(n))
	_raft.basis = (turn * Basis.from_euler(Vector3(sin(_clock * 1.9) * 0.08 - _lean, 0.42, sin(_clock * 1.4) * 0.10))).scaled(Vector3.ONE * lerpf(0.25, 1.0, smoothstep(0.0, 0.3, _way)))
	_raft.position = n * (CivGlobeNav.surface_radius_at(n) + 0.03 + sin(_clock * 2.1) * 0.025)


## For the flag above the crate.
func sign_text() -> Array[String]:
	match state:
		"found":
			return ["Reisekiste", "von %s" % _found["stamps"][0]["by"]]
		"news":
			var fresh: int = (_mine["stamps"] as Array).size() - _told()
			return ["Deine Reisekiste", "1 neuer Stempel" if fresh == 1 else "%d neue Stempel" % fresh]
	return ["Reisekiste", "bereit zur Abfahrt"]


func is_there() -> bool:
	return not state.is_empty() and _raft.visible


func place() -> Vector3:
	return _raft.position


func is_touched(origin: Vector3, dir: Vector3) -> bool:
	if not is_there():
		return false
	var at: Vector3 = _raft.global_position
	return at.distance_to(origin + dir * maxf(0.0, (at - origin).dot(dir))) < 0.9 and _stage._faces_camera(_raft.position.normalized(), 0.2)


func open() -> void:
	if not is_there() or is_open():
		return
	AudioSynth.play_click()
	_busy = false
	_way = 1.0
	_place_raft()
	var crate: Dictionary = _found if state == "found" else _mine
	_choice.visible = state != "news"
	_on.text = "Weiter" if state == "news" else "Später"
	match state:
		"found":
			var count: int = (crate["stamps"] as Array).size()
			_title.text = "Reisekiste von %s" % crate["stamps"][0]["by"]
			_text.text = "%s Drück deinen Stempel hinein und schieb sie wieder ins Meer." % ("Frisch zu Wasser gelassen!" if count == 1 else "Sie war schon an %d Küsten." % count)
			_show_stamps(crate["stamps"], -1)
		"news":
			var gain: int = CrateRules.reward(crate, _told())
			var full: bool = (crate["stamps"] as Array).size() >= CrateRules.FULL
			_title.text = "Deine Kiste ist voll!" if full else "Deine Kiste reist weiter"
			_text.text = "%s Du bekommst %d Lumen." % ["Acht Küsten haben sie gesehen." if full else "So weit ist sie schon gekommen.", gain]
			_show_stamps(crate["stamps"], _told())
		_:
			_title.text = "Schick eine Kiste auf Reisen"
			_text.text = "Wer sie findet, stempelt sie und schiebt sie weiter. Welchen Stempel bekommt sie von dir?"
			_show_stamps([], -1)
	_card.visible = true
	_stage._on_crate_card(true)
	_place_card()


## The camera looks closer while the card is open.
func zoom(cam: Camera3D, near: bool) -> void:
	if _wide <= 0.0:
		_wide = cam.fov
	if _lens != null:
		_lens.kill()
	_lens = create_tween()
	_lens.tween_property(cam, "fov", _wide * (0.52 if near else 1.0), 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func close() -> void:
	if not is_open():
		return
	if state == "news" and not _busy:
		_collect()
	_card.visible = false
	_stage._on_crate_card(false)


func _collect() -> void:
	var gain: int = CrateRules.reward(_mine, _told())
	var count: int = (_mine["stamps"] as Array).size()
	if _from_server:
		SharedWorldManager.mark_crate_told(int(_mine["id"]), count)
	else:
		_book["told"] = count
	GameState.add_sporebucks(gain)
	AudioSynth.play_dna()
	_stage._set_status("Deine Reisekiste bringt %d Lumen." % gain)
	_go("" if not CrateRules.is_home(_mine, now()) else "send")


## The crate drifts off, or stays because it is home and can be sent again.
func _go(next: String) -> void:
	state = next
	_leaving = next.is_empty()
	_wait = 12.0


func stamp(icon: String) -> void:
	if _busy or not is_open() or state == "news":
		return
	_busy = true
	var mark: Dictionary = {"by": SharedWorldManager.player_handle if _is_online() else "Du", "icon": icon}
	var sent: bool = state == "send"
	var stamps: Array = [mark] if sent else (_found["stamps"] as Array) + [mark]
	_show_stamps(stamps, stamps.size() - 1)
	_choice.visible = false
	_on.text = "Weiter"
	AudioSynth.play_build()
	TouchInput.vibrate(22)
	var words: String = ""
	if sent:
		words = "Deine Kiste treibt davon. Schau später nach, wer sie gefunden hat."
		if _is_online():
			SharedWorldManager.send_report("/v1/crate", {"deed": "send", "icon": icon})
			_mine = {}
		else:
			_mine = {"id": 0, "born": now(), "stamps": stamps}
			_book["mine"] = _mine
			_book["told"] = 1
	else:
		words = "Unter dem Deckel lagen %d Lumen. Gute Reise!" % CrateRules.LUMEN_FOUND
		GameState.add_sporebucks(CrateRules.LUMEN_FOUND)
		if int(_found["id"]) > 0:
			SharedWorldManager.send_report("/v1/crate", {"deed": "stamp", "icon": icon, "crate": int(_found["id"])})
		else:
			_book["met"] = now()
		_found = {}
	_title.text = "Gestempelt!"
	_text.text = words
	_stage._set_status(words)
	_go("")
	_place_card()


func _show_stamps(stamps: Array, fresh_from: int) -> void:
	for old: Node in _stamps.get_children():
		_stamps.remove_child(old)
		old.queue_free()
	_stamps.visible = not stamps.is_empty()
	for i: int in range(stamps.size()):
		var one: Dictionary = stamps[i]
		var box: VBoxContainer = VBoxContainer.new()
		box.custom_minimum_size.x = 92.0
		box.add_theme_constant_override("separation", 2)
		var ring: PanelContainer = _make_stamp(str(one["icon"]), CrateRules.tint(str(one["by"])), 50.0)
		ring.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ring.pivot_offset = Vector2.ONE * 25.0
		ring.rotation = deg_to_rad(float(absi(hash(str(one["by"]))) % 25) - 12.0)
		box.add_child(ring)
		var who: Label = _make_label(12)
		who.autowrap_mode = TextServer.AUTOWRAP_OFF
		who.clip_text = true
		who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		who.text = str(one["by"])
		box.add_child(who)
		_stamps.add_child(box)
		if fresh_from >= 0 and i >= fresh_from:
			ring.scale = Vector2.ONE * 2.2
			ring.modulate.a = 0.0
			var press: Tween = ring.create_tween().set_parallel()
			var late: float = 0.16 * float(i - fresh_from)
			press.tween_property(ring, "scale", Vector2.ONE, 0.24).set_delay(late).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			press.tween_property(ring, "modulate:a", 1.0, 0.10).set_delay(late)


static func _make_stamp(icon: String, tone: Color, wide: float) -> PanelContainer:
	var ring: PanelContainer = PanelContainer.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.custom_minimum_size = Vector2.ONE * wide
	var look: StyleBoxFlat = StyleBoxFlat.new()
	look.bg_color = tone
	look.border_color = tone.lightened(0.55)
	look.set_border_width_all(3)
	look.set_corner_radius_all(int(wide * 0.5))
	look.set_content_margin_all(9.0)
	ring.add_theme_stylebox_override("panel", look)
	var pic: TextureRect = TextureRect.new()
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.texture = AssetLib.icon(icon, 48)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ring.add_child(pic)
	return ring


func _build_card() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 12
	add_child(_ui)
	_card = PanelContainer.new()
	_card.name = "CrateCard"
	_card.visible = false
	_card.add_theme_stylebox_override("panel", UITheme.make_panel_style(UITheme.BG_PANEL, UITheme.GLASS_RIM, 20, 1))
	_ui.add_child(_card)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	_card.add_child(rows)
	_title = _make_label(20)
	_text = _make_label(14)
	_stamps = GridContainer.new()
	_stamps.columns = 4
	_stamps.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_stamps.add_theme_constant_override("h_separation", 6)
	_stamps.add_theme_constant_override("v_separation", 8)
	_choice = HFlowContainer.new()
	_choice.alignment = FlowContainer.ALIGNMENT_CENTER
	_choice.add_theme_constant_override("h_separation", 5)
	_choice.add_theme_constant_override("v_separation", 10)
	for icon: String in CrateRules.ICONS:
		var orb: Button = UITheme.make_action_orb(icon, "", UITheme.ACCENT_AMBER, 54.0)
		orb.name = "Stamp_" + icon
		orb.pressed.connect(stamp.bind(icon))
		_choice.add_child(orb)
	_on = UITheme.make_secondary_button("Später", Vector2(140.0, 48.0))
	_on.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_on.pressed.connect(close)
	for part: Control in [_title, _stamps, _text, _choice, _on]:
		rows.add_child(part)


func _make_label(font_size: int) -> Label:
	var l: Label = Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", UITheme.get_ui_font(700))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _place_card() -> void:
	if not is_open():
		return
	var view: Vector2 = LayoutManager.viewport_size
	_card.custom_minimum_size.x = minf(480.0, view.x - 24.0)
	_card.reset_size()
	await get_tree().process_frame # Wrapped text knows its height only now.
	if not is_open():
		return
	_card.reset_size()
	var low: float = 14.0 + float(LayoutManager.safe_area_insets.get("bottom", 0.0)) + (view.y * 0.06 if view.y > view.x else 0.0)
	_card.position = Vector2((view.x - _card.size.x) * 0.5, view.y - _card.size.y - low)


## A chest on two logs with a small sail.
static func _build_raft() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "TravelCrate"
	var body: Node3D = Node3D.new()
	root.add_child(body)
	var wood: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.40, 0.21, 0.11), 0.85, 0.0, Color(0.07, 0.03, 0.015))
	var pale: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.80, 0.60, 0.38), 0.9, 0.0)
	var gold: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(1.0, 0.76, 0.28), 0.35, 0.4, Color(0.25, 0.16, 0.02))
	for side: float in [-1.0, 0.0, 1.0]:
		var log_: MeshInstance3D = CivFinds._drum(0.055, 0.62, 10, Vector3(side * 0.13, 0.02, 0.0), pale)
		log_.rotation.x = PI * 0.5
		body.add_child(log_)
	for band: float in [-0.10, 0.10]:
		var hoop: MeshInstance3D = CivFinds._drum(0.139, 0.05, 18, Vector3(band, 0.27, 0.05), gold)
		hoop.rotation.z = PI * 0.5
		hoop.scale = Vector3(0.76, 1.0, 1.0)
		body.add_child(hoop)
	for part: Array in [[Vector3(0.34, 0.20, 0.26), Vector3(0.0, 0.17, 0.05), wood], [Vector3(0.05, 0.215, 0.275), Vector3(-0.10, 0.17, 0.05), gold], [Vector3(0.05, 0.215, 0.275), Vector3(0.10, 0.17, 0.05), gold], [Vector3(0.07, 0.08, 0.03), Vector3(0.0, 0.24, 0.19), gold]]:
		var block: BoxMesh = BoxMesh.new()
		block.size = part[0]
		var piece: MeshInstance3D = CivFinds._shape(block, part[2])
		piece.position = part[1]
		body.add_child(piece)
	var lid: MeshInstance3D = CivFinds._drum(0.13, 0.34, 18, Vector3(0.0, 0.27, 0.05), wood)
	lid.rotation.z = PI * 0.5
	lid.scale = Vector3(0.75, 1.0, 1.0)
	body.add_child(lid)
	body.add_child(CivFinds._drum(0.014, 0.62, 8, Vector3(0.0, 0.32, -0.20), pale))
	var cloth: StandardMaterial3D = PartMeshFactory.make_solid_material(Color(0.95, 0.42, 0.34), 0.9, 0.0)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sail: PrismMesh = PrismMesh.new()
	sail.size = Vector3(0.34, 0.36, 0.02)
	sail.left_to_right = 0.0
	var sheet: MeshInstance3D = CivFinds._shape(sail, cloth)
	sheet.position = Vector3(0.18, 0.42, -0.20)
	body.add_child(sheet)
	MeshFuse.fuse_model(body, "travel_crate")
	body.scale = Vector3.ONE * 1.3
	return root
