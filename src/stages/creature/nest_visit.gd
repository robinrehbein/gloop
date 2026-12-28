class_name NestVisit
extends Node3D

## Whoever answers a greeting leads the way to a nest of their own, with a family around it.
## There the host shows a dance and the guest repeats it. The other player sees it later:
## the visitor comes to the own nest and dances again, move by move.

const IslandBuilder = preload("res://src/stages/creature/island_world_builder.gd")
const MeshFuse = preload("res://src/visual/mesh_fuse.gd")

## Somebody makes a move; strong for the big moments.
signal danced(kind: String, at: Vector3, strong: bool)
signal said(text: String)
## The dance is over: {id, by, regular, look, rounds}.
signal finished(result: Dictionary)
signal film_over(by: String, hearts: int)

enum Phase { IDLE, LEAD, WAIT, SHOW, TURN, PARTY, REST, FILM }

const SPEED: float = 4.2
const FOLLOW: float = 10.0
const LOSE: float = 75.0
const BEAT: float = 0.72
const FAMILY: Array[float] = [0.84, 0.44, 0.36, 0.40]

var player: Node3D = null
var ground: Callable
var free: Callable
## Vector2 -> is there room for a nest, away from all the others?
var roomy: Callable
var phase: Phase = Phase.IDLE
var host: Dictionary = {}
var nest_at: Vector3 = Vector3.ZERO
## Where the guest stands to dance.
var mark_at: Vector3 = Vector3.ZERO
var rounds: Array = []
var round_no: int = 0
## Steps of the round the guest already has right, or that have been shown.
var step_no: int = 0
var board: DanceBoard = null

var _way: PackedVector2Array = []
var _way_i: int = 0
var _nest: Node3D = null
var _mark: MeshInstance3D = null
var _bubble: Node3D = null
var _family: Array[Dictionary] = []
var _results: Array = []
var _again: bool = false
var _clock: float = 0.0
var _time: float = 0.0
var _wave: float = 0.0
var _said_wait: bool = false
var _film: Dictionary = {}


func setup(who: Node3D, ground_fn: Callable, free_fn: Callable, roomy_fn: Callable, canvas: CanvasLayer) -> void:
	name = "NestVisit"
	player = who
	ground = ground_fn
	free = free_fn
	roomy = roomy_fn
	board = DanceBoard.new()
	canvas.add_child(board)
	canvas.move_child(board, 0)


func is_dancing() -> bool:
	return phase == Phase.SHOW or phase == Phase.TURN or phase == Phase.PARTY


func can_invite() -> bool:
	return phase == Phase.IDLE or phase == Phase.REST


## The next thing to do on a visit, empty without one.
func goal() -> String:
	match phase:
		Phase.LEAD:
			return "Ziel: Folge %s zum Nest." % host["by"]
		Phase.WAIT:
			return "Ziel: Stell dich in den Ring und tanz mit %s." % host["by"]
		Phase.SHOW, Phase.TURN:
			return "Ziel: Merk dir die Schritte und mach sie nach."
	return ""


## The move the host is showing right now, or -1.
func shown() -> int:
	return int(rounds[round_no][step_no - 1]) if phase == Phase.SHOW and step_no > 0 and _clock > 0.12 else -1


## The nest of the host for the radar, INF without one.
func place() -> Vector2:
	return Vector2(nest_at.x, nest_at.z) if _nest != null else Vector2.INF


## Looks for a place for the nest and a way there. False if there is none, then nothing has happened.
func plan_from(from: Vector2, id: String) -> bool:
	var turn: float = float(absi(hash(id)) % 628) / 100.0
	for k: int in range(18):
		var at: Vector2 = from + Vector2.from_angle(turn + float(k) * 2.4) * (17.0 + float(k % 4) * 3.0)
		if not bool(roomy.call(at)) or not _is_flat(at):
			continue
		# The nest itself is in the way, so the way ends in front of it.
		var front: Vector2 = at + (from - at).normalized() * 3.1
		var way: PackedVector2Array = DanceRules.find_way(from, front, free)
		if way.is_empty():
			continue
		_clear()
		_way = way
		_way_i = 1
		var ahead: Vector2 = (from - at).normalized()
		nest_at = _on_ground(at)
		mark_at = _on_ground(at + ahead * 7.3)
		return true
	return false


func _is_flat(at: Vector2) -> bool:
	var low: float = INF
	var high: float = -INF
	for k: int in range(9):
		var p: Vector2 = at if k == 8 else at + Vector2.from_angle(float(k) * TAU / 8.0) * 3.6
		if not bool(free.call(p)):
			return false
		var y: float = float(ground.call(p.x, p.y))
		low = minf(low, y)
		high = maxf(high, y)
	return high - low < 1.6


func _on_ground(at: Vector2) -> Vector3:
	return Vector3(at.x, float(ground.call(at.x, at.y)), at.y)


## Takes over somebody from the trace they walked on; plan_from has found the place before.
func lead(who: Dictionary) -> void:
	host = who
	var node: Node3D = who["node"]
	add_child(node)
	node.visible = true
	(who["body"] as Node3D).scale = Vector3.ONE
	_nest = IslandBuilder.make_creature_nest(nest_at, 1.0, Color(0.56, 1.0, 0.88), true)
	add_child(_nest)
	_bubble = RaidVisit.bubble("egg", 3)
	node.add_child(_bubble)
	(who["tag"] as Node3D).visible = false
	rounds = DanceRules.make(absi(hash(str(who["id"]))) + int(Time.get_unix_time_from_system()) % 997)
	phase = Phase.LEAD
	_said_wait = false
	said.emit("%s lädt dich ein. Lauf mit zum Nest!" % who["by"])


## The guest makes a move. Nothing happens outside of a turn.
func step(kind: int) -> void:
	if phase != Phase.TURN:
		return
	_face(player, (host["node"] as Node3D).position)
	var steps: Array = rounds[round_no]
	if int(steps[step_no]) == kind:
		step_no += 1
		danced.emit(DanceRules.KINDS[kind], player.position, true)
		_family_move(DanceRules.KINDS[kind])
		if step_no >= steps.size():
			_end_round(true)
	elif _again:
		_end_round(false)
	else:
		# The first slip costs nothing, the host shows it once more.
		_again = true
		board.slip()
		AudioSynth.play_sing(0.55)
		(host["anim"] as ProceduralAnimator).trigger_emote("charm", 0.9)
		said.emit("Fast! Schau noch einmal genau hin.")
		_show(1.1)


func _end_round(right: bool) -> void:
	_results.append([(rounds[round_no] as Array).duplicate(), int(right)])
	board.hearts = DanceRules.hearts(_results)
	if right:
		AudioSynth.play_milestone()
		danced.emit("charm", (host["node"] as Node3D).position, true)
	else:
		AudioSynth.play_sing(0.55)
		board.slip()
	round_no += 1
	_again = false
	if round_no < rounds.size():
		_show(1.3)
		return
	phase = Phase.PARTY
	_clock = 0.0
	step_no = 0
	board.visible = false


func _show(pause: float) -> void:
	phase = Phase.SHOW
	step_no = 0
	_clock = -pause


func run(delta: float) -> void:
	_time += delta
	if phase == Phase.IDLE:
		return
	if phase == Phase.FILM:
		_run_film(delta)
		return
	var node: Node3D = host["node"]
	var gap: float = node.position.distance_to(player.position)
	var anim: ProceduralAnimator = host["anim"]
	anim.move_speed = 0.0
	(host["tag"] as Node3D).visible = false
	_grow_family()
	_move_family(delta)
	if _bubble != null:
		_bubble.position.y = 2.7 + 0.1 * sin(_time * 3.0)
	if gap > LOSE:
		_clear()
		return
	match phase:
		Phase.LEAD:
			_lead_on(delta, gap)
		Phase.WAIT:
			_face(node, player.position, delta)
			_pulse_mark()
			if not _said_wait:
				_said_wait = true
				said.emit("Stell dich in den Ring und tanz mit %s!" % host["by"])
			if _is_at_mark(2.0):
				_mark.visible = false
				_drop_bubble()
				_show(0.9)
		Phase.SHOW:
			_face(node, player.position, delta)
			_clock += delta
			if _clock >= BEAT or (step_no == 0 and _clock >= 0.0):
				_clock = 0.0
				if step_no >= (rounds[round_no] as Array).size():
					phase = Phase.TURN
					step_no = 0
				else:
					var kind: int = rounds[round_no][step_no]
					step_no += 1
					anim.trigger_emote(DanceRules.KINDS[kind], BEAT * 0.9)
					AudioSynth.play_sing(1.0 + float(kind) * 0.15)
					danced.emit(DanceRules.KINDS[kind], node.position, false)
			_stay_close()
		Phase.TURN:
			_face(node, player.position, delta)
			_stay_close()
		Phase.PARTY:
			_face(node, player.position, delta)
			var before: int = int(_clock / 0.8)
			_clock += delta
			if _clock > 0.8 and int(_clock / 0.8) != before:
				anim.trigger_emote("dance", 0.8)
				danced.emit("dance", node.position, true)
				_family_move("dance")
			if _clock > 3.4:
				phase = Phase.REST
				finished.emit({"id": host["id"], "by": host["by"], "regular": host["regular"], "look": host.get("look", {}), "rounds": _results.duplicate(true)})
		Phase.REST:
			(host["tag"] as Node3D).visible = gap < 30.0
	if board != null:
		board.show_state(self)


func _stay_close() -> void:
	if not _is_at_mark(7.0):
		phase = Phase.WAIT
		_mark.visible = true
		_said_wait = false
		board.visible = false


func _is_at_mark(reach: float) -> bool:
	return Vector2(player.position.x - mark_at.x, player.position.z - mark_at.z).length() < reach


func _lead_on(delta: float, gap: float) -> void:
	var node: Node3D = host["node"]
	var anim: ProceduralAnimator = host["anim"]
	if gap > FOLLOW:
		# Waits, looks back and waves.
		_face(node, player.position, delta)
		_wave -= delta
		if _wave <= 0.0:
			_wave = 2.6
			anim.trigger_emote("charm", 1.0)
		return
	var at: Vector2 = Vector2(node.position.x, node.position.z)
	var far: float = SPEED * delta
	while _way_i < _way.size() and far > 0.0:
		var hop: float = at.distance_to(_way[_way_i])
		if hop > far:
			at = at.move_toward(_way[_way_i], far)
			break
		at = _way[_way_i]
		far -= hop
		_way_i += 1
	var to: Vector3 = _on_ground(at)
	# Looks a little ahead, so bends are round.
	var aim: Vector2 = _way[mini(_way_i + 1, _way.size() - 1)]
	if aim.distance_to(at) > 0.2:
		_face(node, Vector3(aim.x, 0.0, aim.y), delta)
	node.position = to
	anim.move_speed = SPEED
	anim.is_swimming = false
	if _way_i >= _way.size():
		anim.move_speed = 0.0
		phase = Phase.WAIT
		_drop_bubble()
		_bubble = RaidVisit.bubble("dance", 3)
		node.add_child(_bubble)
		_mark = MeshInstance3D.new()
		var ring: TorusMesh = TorusMesh.new()
		ring.inner_radius = 1.15
		ring.outer_radius = 1.32
		ring.rings = 40
		ring.ring_segments = 8
		_mark.mesh = ring
		_mark.material_override = PartMeshFactory.make_solid_material(Color(1.0, 0.84, 0.36), 0.4, 0.0, Color(0.9, 0.62, 0.16))
		_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mark.position = mark_at + Vector3.UP * 0.18
		add_child(_mark)


func _pulse_mark() -> void:
	_mark.scale = Vector3.ONE * (1.0 + 0.07 * sin(_time * 4.0))


## Turns a node, or the body inside of the host, towards a place.
func _face(who: Node3D, at: Vector3, delta: float = 1.0) -> void:
	var body: Node3D = host["body"] if not host.is_empty() and is_same(who, host["node"]) else who
	var to: Vector3 = at - who.position
	if Vector2(to.x, to.z).length() > 0.05:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(to.x, to.z), 1.0 - exp(-delta * 8.0))


# --- The family ------------------------------------------------------------------------------------

## One after the other, so that nothing stutters while the guest is still on the way.
func _grow_family() -> void:
	if _family.size() >= FAMILY.size() or Engine.get_process_frames() % 9 != 0:
		return
	var i: int = _family.size()
	var body: Node3D = PartMeshFactory.build_creature_actor(host["look"])
	MeshFuse.fuse_creature(body)
	body.scale = Vector3.ONE * FAMILY[i]
	add_child(body)
	_family.append({"node": body, "anim": body.get_node("ProceduralAnimator"), "angle": float(i) * TAU / float(FAMILY.size()) + 0.4, "hop": float(i) * 2.1})
	_place_kin(_family[-1])


func _place_kin(k: Dictionary) -> void:
	var node: Node3D = k["node"]
	var at: Vector2 = Vector2(nest_at.x, nest_at.z)
	var front: float = Vector2(mark_at.x - nest_at.x, mark_at.z - nest_at.z).angle()
	if phase == Phase.LEAD or phase == Phase.REST:
		at += Vector2.from_angle(float(k["angle"])) * 2.7
	else:
		# Everybody watches from both sides of the host.
		var i: int = _family.find(k)
		at += Vector2.from_angle(front + (0.62 + 0.36 * float(i / 2)) * (1.0 if i % 2 == 0 else -1.0)) * 3.5
	var to: Vector3 = _on_ground(at)
	if node.position == Vector3.ZERO:
		node.position = to
	k["to"] = to


func _move_family(delta: float) -> void:
	for k: Dictionary in _family:
		var node: Node3D = k["node"]
		var small: bool = node.scale.x < 0.6
		if phase == Phase.LEAD or phase == Phase.REST:
			k["angle"] = float(k["angle"]) + delta * (0.5 if small else 0.18)
		_place_kin(k)
		var to: Vector3 = k["to"]
		var way: Vector2 = Vector2(to.x - node.position.x, to.z - node.position.z)
		var pace: float = minf(way.length(), delta * 2.4)
		var walks: bool = way.length() > 0.12 or phase == Phase.LEAD or phase == Phase.REST
		var at: Vector2 = Vector2(node.position.x, node.position.z) + way.normalized() * pace
		k["hop"] = float(k["hop"]) + delta * 4.2
		var hop: float = maxf(0.0, sin(float(k["hop"]))) * (0.34 if small and phase != Phase.SHOW else 0.0)
		node.position = _on_ground(at) + Vector3.UP * hop
		_face(node, to if walks and way.length() > 0.03 else player.position, delta * 0.7)
		(k["anim"] as ProceduralAnimator).move_speed = (2.0 if small else 1.1) if walks else 0.0


func _family_move(kind: String) -> void:
	for k: Dictionary in _family:
		(k["anim"] as ProceduralAnimator).trigger_emote(kind, 0.7)


func _drop_bubble() -> void:
	if _bubble != null:
		_bubble.queue_free()
		_bubble = null


func _clear() -> void:
	_drop_bubble()
	if not host.is_empty():
		(host["node"] as Node).queue_free()
	for n: Node3D in [_nest, _mark]:
		if n != null:
			n.queue_free()
	_nest = null
	_mark = null
	for k: Dictionary in _family:
		(k["node"] as Node).queue_free()
	_family.clear()
	host = {}
	_results = []
	round_no = 0
	step_no = 0
	_again = false
	phase = Phase.IDLE
	if board != null:
		board.hearts = 0
		board.visible = false


# --- The visit of somebody else, watched later -----------------------------------------------------

## The own creature leads the dance again, and the visitor follows it as well as back then.
func play(news: Dictionary, home: Vector3, cam: Camera3D) -> void:
	_clear()
	var guest: Node3D = PartMeshFactory.build_creature_actor(news["look"])
	MeshFuse.fuse_creature(guest)
	add_child(guest)
	var tag: Label3D = Traces.make_tag(news["by"])
	tag.position.y = 2.3
	guest.add_child(tag)
	var turn: Vector2 = Vector2(0.0, 1.0)
	for k: int in range(12):
		var way: Vector2 = Vector2.from_angle(PI * 0.5 + float(k) * TAU / 12.0)
		if range(4, 13).all(func(m: int) -> bool: return bool(free.call(Vector2(home.x, home.z) + way * float(m)))):
			turn = way
			break
	var at: Vector2 = Vector2(home.x, home.z)
	var script: Array = []
	var t: float = 2.6
	for row: Array in news["rounds"]:
		for kind: int in row[0]:
			script.append([t, 0, kind, true])
			t += 0.55
		t += 0.35
		for i: int in range(row[0].size()):
			var right: bool = int(row[1]) == 1 or i < row[0].size() - 1
			script.append([t, 1, row[0][i] if right else (int(row[0][i]) + 1) % 4, right])
			t += 0.55
		t += 0.55
	for i: int in range(4):
		script.append([t, 2, 1, true])
		t += 0.8
	_film = {
		"by": news["by"], "hearts": DanceRules.hearts(news["rounds"]), "guest": guest, "script": script, "next": 0, "end": t + 0.4, "t": 0.0, "cam": cam,
		"own_from": player.position, "turn_from": player.rotation.y, "stand": _on_ground(at + turn * 4.0), "come": at + turn * 14.0, "goal": at + turn * 8.4, "side": turn.orthogonal(),
	}
	player.position = _film["stand"]
	phase = Phase.FILM
	_run_film(0.0)


func _run_film(delta: float) -> void:
	var f: Dictionary = _film
	f["t"] = float(f["t"]) + delta
	var t: float = f["t"]
	var guest: Node3D = f["guest"]
	var arrive: float = clampf(t / 2.1, 0.0, 1.0)
	guest.position = _on_ground((f["come"] as Vector2).lerp(f["goal"], arrive))
	var anims: Array = [player.get_node("ProceduralAnimator"), guest.get_node("ProceduralAnimator")]
	anims[0].move_speed = 0.0
	anims[1].move_speed = 2.6 if arrive < 1.0 else 0.0
	_face(player, guest.position)
	_face(guest, player.position)
	while int(f["next"]) < (f["script"] as Array).size() and t >= float(f["script"][f["next"]][0]):
		var e: Array = f["script"][f["next"]]
		f["next"] = int(f["next"]) + 1
		for who: int in ([0, 1] if e[1] == 2 else [e[1]]):
			anims[who].trigger_emote(DanceRules.KINDS[e[2]], 0.5 if e[1] != 2 else 0.8)
			danced.emit(DanceRules.KINDS[e[2]], (player if who == 0 else guest).position, e[1] == 2)
		AudioSynth.play_sing((1.0 + float(e[2]) * 0.15) * (1.0 if e[3] else 0.6))
	var cam: Camera3D = f["cam"]
	var ratio: float = get_viewport().get_visible_rect().size.aspect()
	var mid: Vector3 = (player.position + _on_ground(f["goal"])) * 0.5
	var side: Vector2 = (f["side"] as Vector2).rotated((-0.35 if ratio > 1.0 else -1.15) + 0.6 * t / float(f["end"]))
	var far: float = 6.8 if ratio > 1.0 else 9.5
	var eye: Vector3 = mid + Vector3(side.x, 0.0, side.y) * far
	eye.y = maxf(float(ground.call(eye.x, eye.z)) + 1.0, mid.y + 2.3)
	cam.fov = 50.0
	cam.look_at_from_position(eye, mid + Vector3.UP * 0.9)
	if t >= float(f["end"]):
		stop_film()


func stop_film() -> void:
	if phase != Phase.FILM:
		return
	(_film["guest"] as Node).queue_free()
	player.position = _film["own_from"]
	player.rotation.y = _film["turn_from"]
	phase = Phase.IDLE
	var f: Dictionary = _film
	_film = {}
	film_over.emit(f["by"], f["hearts"])


## The steps of the round as a row of lights: shown one by one, then hidden until the guest finds them again.
class DanceBoard extends Control:
	const GAP: float = 58.0
	var hearts: int = 0
	var _steps: Array = []
	var _turn: bool = false
	var _done: int = 0
	var _round: int = 0
	var _time: float = 0.0
	var _slip: float = 0.0


	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		visible = false


	func slip() -> void:
		_slip = 1.0


	func show_state(visit: NestVisit) -> void:
		visible = visit.phase == Phase.SHOW or visit.phase == Phase.TURN
		if visible:
			_steps = visit.rounds[visit.round_no]
			_turn = visit.phase == Phase.TURN
			_done = visit.step_no
			_round = visit.round_no


	func _process(delta: float) -> void:
		if visible:
			_time += delta
			_slip = maxf(0.0, _slip - delta * 2.2)
			queue_redraw()


	func _draw() -> void:
		var view: Vector2 = get_viewport_rect().size
		var mid: Vector2 = Vector2(view.x * 0.5 + sin(_time * 40.0) * 9.0 * _slip, view.y * (0.36 if view.y > view.x else 0.25))
		var wide: float = maxf(float(_steps.size()) * GAP + 26.0, 196.0)
		var card: StyleBoxFlat = StyleBoxFlat.new()
		card.bg_color = Color(0.03, 0.12, 0.16, 0.80)
		card.border_color = Color(1.0, 0.52, 0.42, 0.9) if _slip > 0.0 else (Color(1.0, 0.84, 0.40, 0.95) if _turn else Color(0.36, 0.95, 0.88, 0.6))
		card.set_border_width_all(2)
		card.set_corner_radius_all(20)
		card.anti_aliasing = true
		draw_style_box(card, Rect2(mid - Vector2(wide * 0.5, 58.0), Vector2(wide, 96.0)))
		var font: Font = UITheme.get_ui_font(700)
		var left: float = mid.x - wide * 0.5 + 16.0
		draw_string(font, Vector2(left, mid.y - 34.0), "Jetzt du!" if _turn else "Schau zu", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1.0, 0.90, 0.58) if _turn else Color(0.80, 1.0, 0.97))
		for i: int in range(DanceRules.ROUNDS.size()):
			var tint: Color = Color.WHITE if i < hearts else Color(0.5, 0.75, 0.8, 0.35)
			draw_texture_rect(AssetLib.icon("heart", 48), Rect2(mid.x + wide * 0.5 - 78.0 + float(i) * 21.0, mid.y - 50.0, 19.0, 19.0), false, tint)
		for i: int in range(_steps.size()):
			var at: Vector2 = mid + Vector2((float(i) - float(_steps.size() - 1) * 0.5) * GAP, 6.0)
			var open: bool = i < _done
			var next: bool = _turn and i == _done
			var now: bool = not _turn and i == _done - 1
			var r: float = 22.0 + (2.0 * sin(_time * 5.0) if next else 0.0) + (3.0 if now else 0.0)
			draw_circle(at, r, Color(0.06, 0.24, 0.28), true, -1.0, true)
			draw_arc(at, r, 0.0, TAU, 40, Color(1.0, 0.84, 0.40) if next or now else (Color(0.42, 1.0, 0.70) if open and _turn else Color(0.4, 0.8, 0.85, 0.45)), 2.5, true)
			if open:
				var half: Vector2 = Vector2.ONE * r * 0.68
				draw_texture_rect(AssetLib.icon(["sing", "dance", "charm", "star"][_steps[i]], 64), Rect2(at - half, half * 2.0), false)
			else:
				draw_circle(at, 4.0, Color(0.7, 0.95, 0.95, 0.6), true, -1.0, true)
