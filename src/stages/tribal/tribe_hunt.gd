class_name TribeHunt
extends Node3D
## One big animal, too strong for anyone alone. It grazes in the valley and leaves everybody in peace
## until the tribe comes for it. Then it rears up again and again, and a tap in that moment makes all
## jump back: The blow hits nothing and the animal stands there dazed. Afterwards everyone carries
## something home, and a pair of horns stays at the way to the fire.
## The other way is to sing with it (TribeSong): It digs up just as much food and becomes a friend.

enum Step { AWAY, GRAZING, REARING, DAZED, FALLING, SPOILS, LISTENING, DIGGING }

const TribalTerrain: Script = preload("res://src/stages/tribal/tribal_terrain.gd")
const TribalProps: Script = preload("res://src/stages/tribal/tribal_props.gd")
const GameFeel: Script = preload("res://src/visual/game_feel.gd")
const MeshFuse: Script = preload("res://src/visual/mesh_fuse.gd")

const TITLE: String = "Grummhorn"
const SIZE: float = 2.0
## Where it grazes, one place after the other.
const PASTURES: Array[Vector3] = [Vector3(-2.0, 0.0, 18.0), Vector3(14.0, 0.0, 3.0), Vector3(19.0, 0.0, -2.0)]
const FIRST_WAIT: float = 20.0
const WAIT: float = 110.0
const GRAZE_TIME: float = 26.0
const PACE: float = 1.7

const RING: float = 3.5 # Where the hunters stand.
const BLOW: float = 5.2 # How far the blow reaches.
const SAFE: float = 6.7
const REST: Vector2 = Vector2(3.2, 4.6) # Between two blows.
const REAR_TIME: float = 1.35
const DAZE_TIME: float = 2.8
const HIT_TIME: float = 1.0
const DIG_TIME: float = 2.4
const PIECES: int = 10
const TROPHIES: int = 4

const _LIFE: Array[float] = [1300.0, 1800.0, 2500.0, 3300.0, 4200.0, 5000.0]

static var _horn: ArrayMesh = null

var step: Step = Step.AWAY
var beast: Node3D = null
var life: float = 0.0
var full_life: float = 1.0
var hunts: int = 0
var pieces: int = 0

var friend: HornFriend = null
var song: TribeSong = null

var _goods: String = "meat" # What lies on the heap.
var _host: Node3D
var _nav: RefCounted
var _left: float = FIRST_WAIT # Of the current step.
var _way: PackedVector3Array = PackedVector3Array()
var _pasture: int = -1
var _next_blow: float = 2.0
var _dodged: bool = false
var _anim: ProceduralAnimator = null
var _warn: MeshInstance3D = null
var _heap: Node3D = null
var _heap_at: Vector3 = Vector3.ZERO


func setup(host: Node3D, nav: RefCounted) -> void:
	name = "TribeHunt"
	_host = host
	_nav = nav
	_warn = TribalProps.build_swing_arc(Color(1.0, 0.16, 0.05, 0.62))
	_warn.mesh = null
	_warn.visible = false
	add_child(_warn)
	friend = HornFriend.new()
	friend.setup(host, nav)
	add_child(friend)
	song = TribeSong.new()
	song.hunt_chosen.connect(func() -> void: _host.call("_hunt_beast"))
	song.song_chosen.connect(func() -> void: _host.call("_sing_to_beast"))
	song.hummed.connect(_on_hummed)
	song.sung.connect(_on_sung)
	song.verse_done.connect(_on_verse_done)
	song.won.connect(_on_won)
	song.lost.connect(_on_lost)


static func life_for(united: int) -> float:
	return _LIFE[clampi(united, 0, _LIFE.size() - 1)]


## What one load is worth. A hunt feeds about as well as fetching fruit in the same time.
static func food_per_piece(united: int) -> int:
	return 6 + clampi(united, 0, 5)


## Humped shoulders, a low head with tusks, columns for legs.
static func look() -> Dictionary:
	var maker: SpeciesMaker = SpeciesMaker.new()
	maker._rng.seed = 41
	maker._node(0.10, 1.12, 0.34)
	maker._node(0.30, 0.78, 0.36)
	maker._node(0.44, 0.30, 0.60)
	maker._node(0.26, -0.28, 0.54)
	maker._node(0.10, -0.80, 0.40)
	maker._node(0.02, -1.18, 0.16)
	maker._stand("leg_stubby", [0.34, 0.70], 1.05, 0.80)
	maker._face("mouth_tusk", "eye_button", 0.8)
	maker._add("detail_horn", 0.07, Vector3(0.80, 0.60, 0.0).normalized(), 2.1, true, Vector3(-0.35, 0.0, -0.75), SpeciesMaker.BONE)
	maker._ridge("detail_crest", 0.26, 0.72, 5, 0.95)
	return CreatureDNA.sanitize({
		"mode": "creature", "name": TITLE, "spine_nodes": maker._nodes, "parts": maker._parts,
		"colors": {"base": "#a8643a", "coat": "#4a2618", "detail": "#f0b45c", "pattern": 6},
	})


static func build_beast() -> Node3D:
	var pivot: Node3D = Node3D.new()
	pivot.name = "Beast"
	var actor: Node3D = PartMeshFactory.build_creature_actor(look())
	MeshFuse.fuse_creature(actor)
	actor.name = "Actor"
	actor.scale = Vector3.ONE * SIZE
	pivot.add_child(actor)
	return pivot


# --- What the stage asks ----------------------------------------------------------------------

func is_here() -> bool:
	return step != Step.AWAY


func can_be_hunted() -> bool:
	return step == Step.GRAZING or step == Step.REARING or step == Step.DAZED


func spot() -> Vector3:
	return _heap_at if step == Step.SPOILS else (beast.position if beast != null else Vector3.INF)


func is_hit(cam: Camera3D, screen: Vector2, ground: Vector3) -> bool:
	if not can_be_hunted() and step != Step.SPOILS and step != Step.LISTENING:
		return false
	var at: Vector3 = spot()
	# While it rears up there is no time to aim.
	var near: float = BLOW if step == Step.REARING else 2.6
	if ground.is_finite() and Vector2(ground.x - at.x, ground.z - at.z).length() < near:
		return true
	var mid: Vector3 = at + Vector3.UP * (0.5 if step == Step.SPOILS else 2.0)
	if cam.is_position_behind(mid):
		return false
	var size: float = cam.unproject_position(mid).distance_to(cam.unproject_position(mid + cam.global_basis.x * 2.4))
	return cam.unproject_position(mid).distance_to(screen) < maxf(44.0, size)


func hunters() -> Array[Dictionary]:
	return _with_role("hunt")


func singers() -> Array[Dictionary]:
	return _with_role("serenade")


func _with_role(role: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in _host.get("_members"):
		if str(m["role"]) == role and is_instance_valid(m["node"]):
			out.append(m)
	return out


## All jump out of reach. Only counts while the animal rears up.
func jump_back() -> bool:
	if step != Step.REARING or _dodged:
		return false
	var all: Array[Dictionary] = _close()
	if all.is_empty():
		return false
	_dodged = true
	for m: Dictionary in all:
		var node: Node3D = m["node"]
		var out: Vector3 = node.position - beast.position
		out.y = 0.0
		out = out.normalized() if out.length() > 0.1 else Vector3.BACK
		_throw(m, beast.position + out * SAFE, 0.42, 1.3)
	AudioSynth.play_dodge()
	return true


## Moves whoever is in the air. True as long as walking and hitting have to wait.
func holds(m: Dictionary, delta: float) -> bool:
	if friend.holds(m, delta):
		return true
	if not m.has("jump"):
		return false
	var jump: Dictionary = m["jump"]
	jump["age"] = float(jump["age"]) + delta
	var t: float = clampf(float(jump["age"]) / float(jump["time"]), 0.0, 1.0)
	var node: Node3D = m["node"]
	var at: Vector3 = (jump["from"] as Vector3).lerp(jump["to"], 1.0 - pow(1.0 - t, 2.0))
	at.y = TribalTerrain.get_surface_height(at.x, at.z) + sin(t * PI) * float(jump["high"])
	node.position = at
	# Those who jumped wait until the blow is over.
	if t < 1.0 or (step == Step.REARING and _dodged):
		return true
	m.erase("jump")
	return false


## One hunter in place, called for as long as they stand there.
func strike(m: Dictionary) -> void:
	if not can_be_hunted():
		return
	var node: Node3D = m["node"]
	var to: Vector3 = beast.position - node.position
	node.rotation.y = lerp_angle(node.rotation.y, atan2(to.x, to.z), 0.2)
	if to.length() > BLOW or float(m["timer"]) < HIT_TIME:
		return
	m["timer"] = randf_range(-0.12, 0.12)
	var anim: ProceduralAnimator = node.get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.trigger_emote("strike")
	_host.call("_spawn_swing_arc", node, Color(1.0, 0.88, 0.36, 0.9))
	var harm: float = 10.0 + float(_host.get("_weapon_bonus")) * 0.6
	if bool(_host.call("_has_talent", "arms")):
		harm *= 1.2
	if step == Step.DAZED:
		harm *= 2.0
	wound(harm)


## One of the singers in place: looks at the animal and sways along.
func sway(m: Dictionary) -> void:
	if step != Step.GRAZING and step != Step.LISTENING:
		if step != Step.DIGGING:
			m["role"] = "idle"
			_host.call("_refresh_member_tool", m)
		return
	var node: Node3D = m["node"]
	var to: Vector3 = beast.position - node.position
	node.rotation.y = lerp_angle(node.rotation.y, atan2(to.x, to.z), 0.2)


func wound(harm: float) -> void:
	if not can_be_hunted() or not is_finite(harm) or harm <= 0.0:
		return
	life = maxf(0.0, life - harm)
	AudioSynth.play_bite()
	if life <= 0.0:
		_fall()


## One of the tribe has reached the heap or, loaded, the store at home.
func haul(m: Dictionary) -> void:
	if bool(m.get("piece", false)):
		m.erase("piece")
		_host.call("_set_carry_bundle", m, "")
		var food: int = food_per_piece(int(_host.call("_united_count")))
		GameState.add_food(food)
		AudioSynth.play_eat(_goods == "meat")
		_host.call("_spawn_world_text", (m["node"] as Node3D).position + Vector3.UP * 2.0, "+%d Nahrung" % food, UITheme.ACCENT_AMBER, 17)
		if pieces > 0:
			_send(m, _heap_at)
		else:
			m["role"] = "idle"
		return
	if step != Step.SPOILS or pieces <= 0:
		m["role"] = "idle"
		return
	if float(m["timer"]) < 0.45:
		return
	pieces -= 1
	_show_pieces()
	m["piece"] = true
	m["timer"] = 0.0
	_host.call("_set_carry_bundle", m, _goods)
	_send(m, _host.get("FOOD_PILE_POS"))


# --- Course of things ---------------------------------------------------------------------------

func tick(delta: float) -> void:
	_left -= delta
	if song.turn == TribeSong.Turn.ASK:
		song.tick(delta)
	match step:
		Step.AWAY:
			if _left <= 0.0:
				appear()
		Step.GRAZING:
			_graze(delta)
		Step.REARING:
			_rear(delta)
		Step.DAZED:
			beast.rotation.z = sin(_left * 9.0) * 0.07 * clampf(_left, 0.0, 1.0)
			_place_hunters()
			if _left <= 0.0:
				beast.rotation.z = 0.0
				_graze_on()
		Step.FALLING:
			var t: float = clampf(1.0 - _left / 1.3, 0.0, 1.0)
			beast.rotation.z = minf(1.0, t * 1.9) * minf(1.0, t * 1.9) * 1.45
			beast.position.y = TribalTerrain.get_surface_height(beast.position.x, beast.position.z) + sin(minf(1.0, t * 1.9) * PI * 0.5) * 0.9
			if _left <= 0.0:
				_lay_out()
		Step.SPOILS:
			_look_after_pieces()
		Step.LISTENING:
			_listen(delta)
		Step.DIGGING:
			_dig()


## Comes up on the pasture farthest from where the player is looking.
func appear() -> void:
	var focus: Vector3 = _host.get("_cam_focus")
	_pasture = 0
	for i: int in range(1, PASTURES.size()):
		if PASTURES[i].distance_to(focus) > PASTURES[_pasture].distance_to(focus):
			_pasture = i
	beast = build_beast()
	add_child(beast)
	beast.position = _on_ground(PASTURES[_pasture])
	beast.rotation.y = PI * 0.8
	_anim = beast.find_child("ProceduralAnimator", true, false) as ProceduralAnimator
	full_life = life_for(int(_host.call("_united_count"))) * GameState.get_difficulty_health_mult()
	life = full_life
	_graze_on()
	beast.scale = Vector3.ONE * 0.05
	beast.create_tween().tween_property(beast, "scale", Vector3.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_host.call("_set_status", "Ein %s grast im Tal. Allein ist es zu stark, gemeinsam könnt ihr es jagen oder mit ihm singen!" % TITLE)


func _graze_on() -> void:
	step = Step.GRAZING
	_left = GRAZE_TIME
	_way = PackedVector3Array()
	_next_blow = randf_range(REST.x, REST.y)


func _graze(delta: float) -> void:
	var close: Array[Dictionary] = _close()
	if not close.is_empty():
		_place_hunters()
		_stand_still()
		var middle: Vector3 = _middle(close)
		# Surrounded on all sides it looks towards the player, or one would see only its back.
		if Vector2(middle.x - beast.position.x, middle.z - beast.position.z).length() < 1.8:
			var yaw: float = float(_host.get("_cam_yaw")) + 0.65
			middle = beast.position + Vector3(sin(yaw), 0.0, cos(yaw)) * 4.0
		_turn_to(middle, delta * 2.2)
		_left = GRAZE_TIME
		_next_blow -= delta
		if _next_blow <= 0.0:
			step = Step.REARING
			_left = REAR_TIME
			_dodged = false
			_way = PackedVector3Array()
			GameFeel.sound(["play_alpha_warning"])
		return
	if not singers().is_empty():
		_place_hunters()
		_stand_still()
		_left = maxf(_left, 3.0)
		if _close_ones(singers()).size() * 2 >= singers().size():
			step = Step.LISTENING
			song.begin()
			_host.call("_set_status", "Hör gut zu, dann sing dieselben Töne nach. Drei Lieder, und es ist euer Freund.")
		return
	_place_hunters()
	life = minf(full_life, life + full_life * 0.03 * delta)
	if _way.is_empty():
		_stand_still()
		# Head down now and then.
		if _anim != null and int(_left) % 6 == 0 and int(_left + delta) != int(_left):
			_anim.trigger_emote("eat", 1.8)
		if _left <= 0.0 and hunters().is_empty():
			_pasture = (_pasture + 1) % PASTURES.size()
			_way = _nav.find_path(beast.position, _on_ground(PASTURES[_pasture]))
			_left = GRAZE_TIME
		return
	var to: Vector3 = _way[0] - beast.position
	to.y = 0.0
	if to.length() < 0.8:
		_way.remove_at(0)
		return
	_turn_to(_way[0], delta * 2.0)
	if _anim != null:
		_anim.move_speed = PACE
	beast.position = _on_ground(beast.position + to.normalized() * PACE * delta)


func _rear(_delta: float) -> void:
	var t: float = clampf(1.0 - _left / REAR_TIME, 0.0, 1.0)
	# Slowly up, a moment at the top, down at once.
	var up: float = smoothstep(0.0, 0.55, t) * (1.0 - smoothstep(0.90, 1.0, t))
	beast.rotation.x = -0.62 * up
	beast.position.y = TribalTerrain.get_surface_height(beast.position.x, beast.position.z) + 0.95 * up
	_paint_warning(t)
	if not _dodged:
		_place_hunters()
	if _left <= 0.0:
		_strike_down()


func _strike_down() -> void:
	beast.rotation.x = 0.0
	beast.position = _on_ground(beast.position)
	_warn.visible = false
	var hit: Array[Dictionary] = _close().filter(func(m: Dictionary) -> bool: return not m.has("jump") and _flat(m) < BLOW)
	for k: int in range(3):
		_host.call("_spawn_splash_ring", beast.position + Vector3.UP * (0.15 + 0.1 * float(k)), 7.0 + 3.0 * float(k))
	GameFeel.sound(["play_build"])
	_host.set("_shake", maxf(float(_host.get("_shake")), 0.32))
	if hit.is_empty():
		if _dodged:
			step = Step.DAZED
			_left = DAZE_TIME
			_host.call("_spawn_world_text", beast.position + Vector3.UP * 3.4, "Daneben! Jetzt drauf!", UITheme.ACCENT_GREEN, 22)
		else:
			_graze_on()
		return
	var harm: float = (24.0 + 6.0 * float(int(_host.call("_united_count")))) * GameState.get_difficulty_damage_mult()
	GameFeel.sound(["play_hurt", "play_bite"])
	for m: Dictionary in hit:
		var node: Node3D = m["node"]
		m["hp"] = maxf(0.0, float(m["hp"]) - harm)
		_host.call("_spawn_world_text", node.position + Vector3.UP * 2.0, "-%d" % roundi(harm), UITheme.ACCENT_RED, 18)
		if float(m["hp"]) <= 0.0:
			_host.call("_send_home", m)
		var out: Vector3 = node.position - beast.position
		out.y = 0.0
		_throw(m, node.position + out.normalized() * 2.2, 0.5, 0.9)
	_graze_on()
	if hunters().is_empty():
		_host.call("_set_status", "Das %s hat euch vertrieben. Erholt euch am Feuer und tippt beim nächsten Mal, wenn es sich aufbäumt!" % TITLE)
	else:
		_host.call("_set_status", "Autsch! Tippt, sobald sich das %s aufbäumt, dann springen alle zurück." % TITLE)


func _fall() -> void:
	step = Step.FALLING
	_left = 1.3
	beast.rotation.x = 0.0
	_warn.visible = false
	_stand_still()
	GameFeel.hit_stop(self, 0.12)
	for m: Dictionary in hunters():
		var anim: ProceduralAnimator = (m["node"] as Node3D).get_node_or_null("ProceduralAnimator") as ProceduralAnimator
		if anim != null:
			anim.trigger_emote("celebrate", 1.4)
	AudioSynth.play_vocal("happy")


## The animal turns into what the tribe can carry.
func _lay_out() -> void:
	_heap_up(beast.position, "meat")
	beast.queue_free()
	beast = null
	_anim = null
	hunts += 1
	for side: float in [-1.0, 1.0]:
		var horn: MeshInstance3D = build_horn()
		horn.position = Vector3(side * 1.7, 0.1, 0.5)
		horn.rotation = Vector3(PI * 0.5, side * 0.5, 0.0)
		_heap.add_child(horn)
	put_up_trophies()
	_host.call("_set_status", "Geschafft! Alle tragen die Beute heim, und die Hörner schmücken euren Weg.")
	_fetch(hunters())


## Ten loads in a pile, ready to be carried home.
func _heap_up(at: Vector3, goods: String) -> void:
	step = Step.SPOILS
	_goods = goods
	_heap_at = _on_ground(at)
	for k: int in range(3):
		_host.call("_spawn_concert_wave", _heap_at + Vector3.UP * 0.4 * float(k))
	pieces = PIECES
	_heap = Node3D.new()
	add_child(_heap)
	_heap.position = _heap_at
	for i: int in range(PIECES):
		var piece: Node3D = TribalProps.build_food_bundle(goods)
		_heap.add_child(piece)
		# Six around, three on them, one on top.
		var tier: int = 0 if i < 6 else (1 if i < 9 else 2)
		var turn: float = float(i) * TAU / [6.0, 3.0, 1.0][tier] + 0.4 * float(tier)
		var wide: float = [0.95, 0.48, 0.0][tier]
		piece.position = Vector3(cos(turn) * wide, 0.36 + 0.42 * float(tier), sin(turn) * wide)
		piece.rotation = Vector3(0.0, -turn, 0.25)
		piece.scale = Vector3.ONE * 1.9
	AudioSynth.play_milestone()


func _fetch(some: Array[Dictionary]) -> void:
	for m: Dictionary in some:
		m["role"] = "haul"
		m["timer"] = 0.0
		_host.call("_refresh_member_tool", m)
		_send(m, _heap_at)


## Loads dropped on the way lie on the heap again; when all are home the place is empty.
func _look_after_pieces() -> void:
	var under_way: int = 0
	for m: Dictionary in _host.get("_members"):
		if not bool(m.get("piece", false)):
			continue
		if str(m["role"]) == "haul":
			under_way += 1
		else:
			m.erase("piece")
			pieces += 1
			_show_pieces()
	if pieces > 0 or under_way > 0:
		return
	_heap.queue_free()
	_heap = null
	step = Step.AWAY
	_left = WAIT


func _show_pieces() -> void:
	for i: int in range(PIECES):
		(_heap.get_child(i) as Node3D).visible = i < pieces


## A gate of horns for every hunt, up to four, on the way to the fire.
func put_up_trophies() -> void:
	for i: int in range(mini(hunts, TROPHIES)):
		var title: String = "Trophy%d" % i
		if has_node(title):
			continue
		var gate: Node3D = Node3D.new()
		gate.name = title
		add_child(gate)
		var fire: Vector3 = _host.get("CAMPFIRE_POS")
		gate.position = Vector3(fire.x, 0.0, fire.z + 4.6 + 2.3 * float(i))
		for side: float in [-1.0, 1.0]:
			var horn: MeshInstance3D = build_horn()
			gate.add_child(horn)
			horn.position = Vector3(side * 1.9, TribalTerrain.get_surface_height(side * 1.9, gate.position.z) - 0.1, 0.0)
			horn.scale = Vector3(-side, 1.0, 1.0) * 1.25
			if step == Step.SPOILS:
				horn.create_tween().tween_property(horn, "scale", horn.scale, 0.8).from(horn.scale * 0.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Singing ----------------------------------------------------------------------------------------

func _listen(delta: float) -> void:
	if singers().is_empty():
		song.close()
		beast.rotation.z = 0.0
		_graze_on()
		return
	_place_hunters()
	var yaw: float = float(_host.get("_cam_yaw")) + 0.45
	_turn_to(beast.position + Vector3(sin(yaw), 0.0, cos(yaw)) * 4.0, delta * 2.2)
	beast.rotation.z = lerpf(beast.rotation.z, sin(song.clock * TAU / (TribeSong.BEAT * 4.0)) * 0.035 * float(1 + song.verses), minf(1.0, delta * 6.0))
	song.tick(delta)


func _on_hummed(tone: int) -> void:
	var kind: Dictionary = TribeSong.TONES[tone]
	AudioSynth.play_sing(float(kind["pitch"]))
	if _anim != null:
		_anim.trigger_emote("sing", TribeSong.BEAT)
	_host.call("_spawn_tone_wave", beast.position + Vector3.UP * (1.0 + 0.7 * float(tone)), kind["tone"], 5.2)


func _on_sung(tone: int, right: bool) -> void:
	var kind: Dictionary = TribeSong.TONES[tone]
	var all: Array[Dictionary] = _close_ones(singers())
	if right:
		AudioSynth.play_sing(float(kind["pitch"]))
		for m: Dictionary in all:
			_emote(m, "sing")
			_host.call("_spawn_tone_wave", (m["node"] as Node3D).position + Vector3.UP * 1.2, kind["tone"], 2.6)
		return
	AudioSynth.play_undo()
	if _anim != null:
		_anim.trigger_emote("strike", 0.5)
	_host.call("_spawn_world_text", beast.position + Vector3.UP * 3.6, "Schief! Noch einmal", UITheme.ACCENT_RED, 19)


func _on_verse_done(verses: int) -> void:
	AudioSynth.play_vocal("happy")
	if _anim != null:
		_anim.trigger_emote("celebrate", 1.0)
	for m: Dictionary in _close_ones(singers()):
		_emote(m, "dance")
	_host.call("_spawn_world_text", beast.position + Vector3.UP * 3.8, ["Es spitzt die Ohren!", "Es wiegt sich mit!", "Freunde!"][clampi(verses - 1, 0, 2)], UITheme.ACCENT_GREEN, 21)


func _on_won() -> void:
	step = Step.DIGGING
	_left = DIG_TIME
	beast.rotation.z = 0.0


## Too many wrong tones: It leaves in a huff, but harms nobody and can be asked again.
func _on_lost() -> void:
	beast.rotation.z = 0.0
	for m: Dictionary in singers():
		m["role"] = "idle"
		_host.call("_refresh_member_tool", m)
	_graze_on()
	_pasture = (_pasture + 1) % PASTURES.size()
	_way = _nav.find_path(beast.position, _on_ground(PASTURES[_pasture]))
	_host.call("_set_status", "Das klang zu schief, das %s trottet davon. Versucht es später noch einmal." % TITLE)


## Four stamps with its feet, and roots and fruit come out of the ground.
func _dig() -> void:
	var t: float = clampf(1.0 - _left / DIG_TIME, 0.0, 1.0) * 4.0
	var before: int = int(beast.get_meta("stamps", 0))
	beast.position = _on_ground(beast.position) + Vector3.UP * absf(sin(t * PI)) * 0.55
	beast.rotation.x = -0.16 * absf(sin(t * PI))
	if int(t) > before:
		beast.set_meta("stamps", int(t))
		_host.call("_spawn_splash_ring", _on_ground(beast.position) + Vector3.UP * 0.15, 6.0)
		GameFeel.sound(["play_build"])
		_host.set("_shake", maxf(float(_host.get("_shake")), 0.14))
	if _left > 0.0:
		return
	var ahead: Vector3 = beast.position + Vector3(sin(beast.rotation.y), 0.0, cos(beast.rotation.y)) * 3.4
	_heap_up(ahead if not TribalTerrain.is_water(ahead.x, ahead.z) else beast.position, "berry")
	beast.position = _on_ground(beast.position)
	beast.rotation.x = 0.0
	if friend.is_here():
		var gone: Node3D = beast
		gone.create_tween().tween_property(gone, "scale", Vector3.ONE * 0.05, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		gone.get_tree().create_timer(0.85).timeout.connect(gone.queue_free)
		_host.call("_set_status", "Es bedankt sich mit Wurzeln und Früchten. Alle tragen sie heim.")
	else:
		friend.move_in(beast)
		_host.call("_set_status", "Das %s gräbt euch Futter aus und zieht mit ins Dorf. Tipp es dort an und reite!" % TITLE)
	beast = null
	_anim = null
	_fetch(singers())


func _emote(m: Dictionary, what: String) -> void:
	var anim: ProceduralAnimator = (m["node"] as Node3D).get_node_or_null("ProceduralAnimator") as ProceduralAnimator
	if anim != null:
		anim.trigger_emote(what)


# --- Small helpers --------------------------------------------------------------------------------

## Hunters who have come up to it.
func _close() -> Array[Dictionary]:
	return _close_ones(hunters())


func _close_ones(some: Array[Dictionary]) -> Array[Dictionary]:
	return some.filter(func(m: Dictionary) -> bool: return _flat(m) < SAFE + 0.6)


func _flat(m: Dictionary) -> float:
	var at: Vector3 = (m["node"] as Node3D).position
	return Vector2(at.x - beast.position.x, at.z - beast.position.z).length()


## Everybody gets the free place around it that is nearest, so that they surround it.
func _place_hunters() -> void:
	var turns: Array[Dictionary] = hunters()
	if turns.is_empty():
		turns = singers()
	if turns.is_empty():
		return
	turns.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _turn_of(a) < _turn_of(b))
	var first: float = _turn_of(turns[0])
	for i: int in range(turns.size()):
		var turn: float = first + TAU * float(i) / float(turns.size())
		turns[i]["target"] = _on_ground(beast.position + Vector3(sin(turn), 0.0, cos(turn)) * RING)


func _turn_of(m: Dictionary) -> float:
	var at: Vector3 = (m["node"] as Node3D).position - beast.position
	return atan2(at.x, at.z)


func _middle(some: Array[Dictionary]) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	for m: Dictionary in some:
		sum += (m["node"] as Node3D).position
	return sum / float(some.size())


func _turn_to(at: Vector3, amount: float) -> void:
	var to: Vector3 = at - beast.position
	if Vector2(to.x, to.z).length() > 0.5:
		beast.rotation.y = lerp_angle(beast.rotation.y, atan2(to.x, to.z), clampf(amount, 0.0, 1.0))


func _stand_still() -> void:
	if _anim != null:
		_anim.move_speed = 0.0


func _throw(m: Dictionary, to: Vector3, time: float, high: float) -> void:
	if TribalTerrain.is_water(to.x, to.z):
		to = (m["node"] as Node3D).position
	m["jump"] = {"from": (m["node"] as Node3D).position, "to": to, "age": 0.0, "time": time, "high": high}


func _send(m: Dictionary, to: Vector3) -> void:
	# Around the heap or the store, not all on one spot.
	var turn: float = float((_host.get("_members") as Array).find(m)) * 2.4
	m["target"] = _on_ground(to + Vector3(sin(turn), 0.0, cos(turn)) * 1.5)
	m["path"] = _nav.find_path((m["node"] as Node3D).position, m["target"])
	m["path_idx"] = 0


static func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, TribalTerrain.get_surface_height(at.x, at.z), at.z)


## The reach of the blow on the ground: a rim, and an area that fills up until it comes down.
func _paint_warning(t: float) -> void:
	_warn.visible = true
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[Vector2] = [Vector2(BLOW - 0.22, BLOW)]
	var full: float = (BLOW - 0.3) * t
	for k: int in range(4):
		rings.append(Vector2(full * float(k) / 4.0, full * float(k + 1) / 4.0))
	for ring: Vector2 in rings:
		for i: int in range(40):
			var a: Vector3 = Vector3(sin(TAU * float(i) / 40.0), 0.0, cos(TAU * float(i) / 40.0))
			var b: Vector3 = Vector3(sin(TAU * float(i + 1) / 40.0), 0.0, cos(TAU * float(i + 1) / 40.0))
			for corner: Vector3 in [a * ring.x, a * ring.y, b * ring.y, a * ring.x, b * ring.y, b * ring.x]:
				st.add_vertex(_on_ground(beast.position + corner) + Vector3.UP * 0.14)
	st.generate_normals()
	_warn.mesh = st.commit()


## Stands on its thick end and bends over towards +X.
static func build_horn() -> MeshInstance3D:
	if _horn == null:
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var steps: int = 14
		var round_steps: int = 10
		for i: int in range(steps + 1):
			var t: float = float(i) / float(steps)
			var bend: float = t * 1.75
			var mid: Vector3 = Vector3(1.0 - cos(bend), sin(bend) * 1.25, 0.0) * 1.35
			var side: Vector3 = Vector3(cos(bend), -sin(bend), 0.0)
			# Grooves near the thick end.
			var thick: float = 0.24 * pow(1.0 - t, 0.75) + 0.012 + 0.018 * sin(t * 44.0) * (1.0 - t)
			for k: int in range(round_steps + 1):
				var turn: float = TAU * float(k) / float(round_steps)
				st.set_smooth_group(0)
				st.add_vertex(mid + (side * cos(turn) + Vector3.BACK * sin(turn)) * thick)
		for i: int in range(steps):
			for k: int in range(round_steps):
				var a: int = i * (round_steps + 1) + k
				var b: int = a + round_steps + 1
				for index: int in [a, b, a + 1, a + 1, b, b + 1]:
					st.add_index(index)
		st.generate_normals()
		_horn = st.commit()
	var out: MeshInstance3D = MeshInstance3D.new()
	out.mesh = _horn
	out.material_override = TribalProps._make_clay_mat(Color(0.94, 0.87, 0.72), 0.52, 0.0, Color.BLACK, 0.0, 0.26, 0.34)
	return out
