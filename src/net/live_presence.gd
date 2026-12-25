class_name LivePresence
extends Node3D

## Shows other online players of the same stage live: position, heading and emotes.
## Falls silent when the shared world is offline; the stage then keeps its bots.

const SEND_INTERVAL: float = 0.16
const OFFLINE_RETRY: float = 1.0
## Avatars survive short drop-outs, so one late reply does not empty the world.
const GRACE_SECONDS: float = 6.0
const SMOOTHING: float = 9.0
const SNAP_DISTANCE: float = 14.0
const EMOTE_SECONDS: float = 2.6
const MAX_AVATARS: int = 12

var stage_key: String = "creature"
var tracked: Node3D = null
## Called with (x, z) and returns the ground height; unset keeps the sent height.
var ground_height: Callable = Callable()

## Players only meet when stage and room match, e.g. the same star system.
var room: String = ""
## Droplet marker instead of a creature, for stages without a walking avatar.
var use_marker: bool = false
## Offset along the outward normal, for players around a planet.
var on_globe: bool = false

var _http: HTTPRequest = null
var _busy: bool = false
var _timer: float = 0.0
var _silence: float = 0.0
var _emote: String = ""
var _emote_seq: int = 0
var _avatars: Dictionary = {}


func setup(key: String, player: Node3D, ground: Callable = Callable()) -> void:
	stage_key = key
	tracked = player
	ground_height = ground
	name = "LivePresence"


func send_emote(text: String) -> void:
	_emote = text.left(16)
	_emote_seq += 1


func avatar_count() -> int:
	return _avatars.size()


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 2.0
	_http.body_size_limit = 65536
	_http.request_completed.connect(_on_response)
	add_child(_http)


func _process(delta: float) -> void:
	_move_avatars(delta)
	_silence += delta
	if _silence > GRACE_SECONDS and not _avatars.is_empty():
		_clear_avatars()
	_timer -= delta
	if _busy or _timer > 0.0 or tracked == null or not is_instance_valid(tracked):
		return
	if not SharedWorldManager.online_enabled or not SharedWorldManager.is_online:
		_timer = OFFLINE_RETRY
		if not SharedWorldManager.online_enabled:
			_clear_avatars()
		return
	_timer = SEND_INTERVAL
	var p: Vector3 = tracked.position if on_globe else tracked.global_position
	if not p.is_finite():
		return
	var body: Dictionary = {
		"player_id": SharedWorldManager.player_id,
		"stage": stage_key,
		"room": room,
		"pos": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)],
		"yaw": snappedf(tracked.global_rotation.y, 0.01),
		"emote": _emote,
		"emote_seq": _emote_seq,
	}
	var headers: PackedStringArray = SharedWorldManager.auth_headers()
	_busy = _http.request(SharedWorldManager.server_url + "/v1/live", headers, HTTPClient.METHOD_POST, JSON.stringify(body)) == OK
	if not _busy:
		_timer = OFFLINE_RETRY


func _on_response(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_timer = SharedWorldManager.retry_delay(code, headers, OFFLINE_RETRY)
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if parsed is Dictionary and (parsed as Dictionary).get("players") is Array:
		_silence = 0.0
		apply_players((parsed as Dictionary)["players"] as Array)


func apply_players(players: Array) -> void:
	var seen: Dictionary = {}
	for raw: Variant in players:
		if not (raw is Dictionary) or seen.size() >= MAX_AVATARS:
			continue
		var d: Dictionary = raw
		var pid: String = str(d.get("player_id", ""))
		var pos: Variant = _read_pos(d.get("pos"))
		if pid.is_empty() or pid == SharedWorldManager.player_id or pos == null:
			continue
		seen[pid] = true
		if not _avatars.has(pid):
			_avatars[pid] = _spawn_avatar(pid, str(d.get("handle", "@Gloop")), pos as Vector3)
		var av: Dictionary = _avatars[pid]
		av["target"] = pos
		var yaw: Variant = d.get("yaw", 0.0)
		av["yaw"] = float(yaw) if (yaw is float or yaw is int) and is_finite(float(yaw)) else 0.0
		var seq: int = int(d.get("emote_seq", 0)) if d.get("emote_seq", 0) is float else 0
		if seq != int(av["emote_seq"]):
			av["emote_seq"] = seq
			(av["bubble"] as Label3D).text = str(d.get("emote", "")).left(16)
			av["emote_left"] = EMOTE_SECONDS
	for pid: String in _avatars.keys():
		if not seen.has(pid):
			(_avatars[pid]["node"] as Node3D).queue_free()
			_avatars.erase(pid)


func _read_pos(raw: Variant) -> Variant:
	if not (raw is Array) or (raw as Array).size() != 3:
		return null
	for c: Variant in raw as Array:
		if not (c is float or c is int) or not is_finite(float(c)):
			return null
	var v: Vector3 = Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	if ground_height.is_valid():
		v.y = maxf(v.y, float(ground_height.call(v.x, v.z)))
	return v


func _spawn_avatar(pid: String, handle: String, pos: Vector3) -> Dictionary:
	var node: Node3D = Node3D.new()
	add_child(node)
	node.position = pos
	node.add_child(_make_droplet(pid) if use_marker else PartMeshFactory.build_creature_actor(_dna_for(pid)))
	var tag: Label3D = _make_label(handle, 1.95, Color(0.56, 1.0, 0.88))
	node.add_child(tag)
	var bubble: Label3D = _make_label("", 2.55, Color(1.0, 0.86, 0.46))
	bubble.visible = false
	node.add_child(bubble)
	return {"node": node, "bubble": bubble, "target": pos, "yaw": 0.0, "emote_seq": 0, "emote_left": 0.0}


func _make_droplet(pid: String) -> Node3D:
	var col: Color = Color.from_hsv(float(absi(hash(pid)) % 360) / 360.0, 0.55, 1.0)
	var mat: StandardMaterial3D = PartMeshFactory.make_solid_material(col, 0.25, 0.0, col)
	var root: Node3D = Node3D.new()
	var body: MeshInstance3D = MeshInstance3D.new()
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 0.34
	ball.height = 0.68
	body.mesh = ball
	body.material_override = mat
	body.position.y = 1.15
	root.add_child(body)
	var tip: MeshInstance3D = MeshInstance3D.new()
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = 0.30
	cone.bottom_radius = 0.0
	cone.height = 0.72
	tip.mesh = cone
	tip.material_override = mat
	tip.position.y = 0.66
	root.add_child(tip)
	return root


func _dna_for(pid: String) -> Dictionary:
	for peer: Dictionary in SharedWorldManager.peers:
		if str(peer.get("player_id", "")) == pid:
			var bundle: Variant = peer.get("dna_bundle", {})
			if bundle is Dictionary and (bundle as Dictionary).get(stage_key) is Dictionary:
				return ((bundle as Dictionary)[stage_key] as Dictionary).duplicate(true)
	return CreatureDNA.generate_random_species(absi(hash(pid)) % 100000, stage_key, "omnivore")


func _make_label(text: String, height: float, color: Color) -> Label3D:
	var l: Label3D = Label3D.new()
	l.text = text
	l.position = Vector3(0.0, height, 0.0)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.font = UITheme.get_ui_font(700)
	l.font_size = 30
	l.outline_size = 9
	l.modulate = color
	l.outline_modulate = Color(0.02, 0.07, 0.09, 0.92)
	return l


func _move_avatars(delta: float) -> void:
	var k: float = 1.0 - exp(-SMOOTHING * maxf(0.0, delta))
	for av: Dictionary in _avatars.values():
		var node: Node3D = av["node"]
		var target: Vector3 = av["target"]
		if node.position.distance_to(target) > SNAP_DISTANCE:
			node.position = target
		else:
			node.position = node.position.lerp(target, k)
		if on_globe and node.position.length_squared() > 0.01:
			node.quaternion = Quaternion(Vector3.UP, node.position.normalized())
		else:
			node.rotation.y = lerp_angle(node.rotation.y, float(av["yaw"]), k)
		av["emote_left"] = maxf(0.0, float(av["emote_left"]) - delta)
		(av["bubble"] as Label3D).visible = float(av["emote_left"]) > 0.0


func _clear_avatars() -> void:
	for av: Dictionary in _avatars.values():
		(av["node"] as Node3D).queue_free()
	_avatars.clear()
