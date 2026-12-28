class_name FriendHelp
extends Node3D

## A friend from an earlier dance runs in when a fight gets serious: knocks the enemy off its feet,
## draws half of its attacks, shares food after a win and goes home again. Nobody has to be online for it.

const MeshFuse = preload("res://src/visual/mesh_fuse.gd")

signal said(text: String)
## The friend hurts the enemy; `stun` is above zero for the leap at the start.
signal struck(foe: Dictionary, damage: float, stun: float)
## The fight is won and the friend stands beside the player.
signal cheered(friend: Dictionary, at: Vector3)

enum Phase { IDLE, COME, FIGHT, CHEER, LEAVE }

## How long a hard fight must last before anybody comes.
const PATIENCE: float = 2.5
const REST_TIME: float = 240.0
const PAUSE: float = 60.0
const START: float = 19.0
const SPEED: float = 10.5
const BITE: float = 16.0
const LEAP: float = 42.0
## The enemy looks at the friend for this part of every round.
const ROUND: float = 6.0
const DRAWN: float = 3.4
const LOST: float = 24.0

var phase: int = Phase.IDLE
var friend: Dictionary = {}
var foe: Dictionary = {}

var _player: Node3D
var _ground: Callable
var _free: Callable
var _body: Node3D = null
var _anim: ProceduralAnimator = null
var _tag: Label3D = null
var _need: float = 0.0
var _pause: float = 0.0
var _clock: float = 0.0
var _bite: float = 0.0
var _cheered: bool = false
var _flank: float = 1.25
var _way_out: Vector3 = Vector3.ZERO
var _tired: Dictionary = {} # Friend id -> seconds until rested.


func setup(player: Node3D, ground: Callable, free: Callable) -> void:
	name = "FriendHelp"
	_player = player
	_ground = ground
	_free = free


static func look_of(f: Dictionary) -> Dictionary:
	var id: String = str(f["id"])
	if id.begins_with("regular_"):
		return Traces.regular_look(int(id.get_slice("_", 1)), "creature")
	if f.get("look") is Dictionary and not (f["look"] as Dictionary).is_empty():
		return CreatureDNA.sanitize((f["look"] as Dictionary).duplicate(true))
	return CreatureDNA.generate_random_species(absi(hash(id)) % 100000, "creature", "omnivore")


## Who is up for it: the friend made last who is rested. `busy` stands somewhere else right now.
func pick(friends: Array[Dictionary], busy: String) -> Dictionary:
	for i: int in range(friends.size() - 1, -1, -1):
		if not _tired.has(friends[i]["id"]) and friends[i]["id"] != busy:
			return friends[i]
	return {}


## Called every frame with the enemy at the throat of the player, or an empty one.
func watch(danger: Dictionary, friends: Array[Dictionary], busy: String, delta: float) -> void:
	_pause = maxf(0.0, _pause - delta)
	for id: String in _tired.keys():
		_tired[id] = float(_tired[id]) - delta
		if float(_tired[id]) <= 0.0:
			_tired.erase(id)
	if phase != Phase.IDLE or _pause > 0.0:
		return
	_need = _need + delta if not danger.is_empty() else maxf(0.0, _need - delta)
	if _need < PATIENCE:
		return
	var who: Dictionary = pick(friends, busy)
	if not who.is_empty():
		come(who, danger)


func come(who: Dictionary, danger: Dictionary) -> void:
	friend = who
	foe = danger
	_need = 0.0
	_clock = 0.0
	_bite = 0.0
	_cheered = false
	phase = Phase.COME
	_tired[friend["id"]] = REST_TIME
	_body = PartMeshFactory.build_creature_actor(look_of(friend))
	MeshFuse.fuse_creature(_body)
	add_child(_body)
	_anim = _body.get_node("ProceduralAnimator")
	_tag = Traces.make_tag(str(friend["by"]))
	add_child(_tag)
	_body.position = _place(START)
	_way_out = _body.position
	said.emit("%s hat dich gehört und kommt dir zu Hilfe!" % friend["by"])


## Dry ground at the side of the player, so that the run can be seen.
func _place(far: float) -> Vector3:
	var to_foe: Vector3 = _node_of(foe).position - _player.position if _node_of(foe) != null else Vector3.FORWARD
	var ahead: float = atan2(to_foe.z, to_foe.x)
	for turn: float in [1.0, -1.0, 1.5, -1.5, 0.5, -0.5, 2.2, -2.2, PI]:
		var at: Vector2 = Vector2(_player.position.x, _player.position.z) + Vector2.from_angle(ahead + turn) * far
		if bool(_free.call(at)):
			return Vector3(at.x, float(_ground.call(at.x, at.y)), at.y)
	return Vector3(_player.position.x + 3.0, _player.position.y, _player.position.z + 3.0)


static func _node_of(r: Dictionary) -> Node3D:
	var n: Variant = r.get("node")
	return n as Node3D if n != null and is_instance_valid(n) else null


static func _is_beaten(r: Dictionary) -> bool:
	return _node_of(r) == null or bool(r.get("extinct", false)) or bool(r.get("allied", false))


## Where the enemy looks for its prey while the friend draws it away, else null.
func decoy(r: Dictionary) -> Node3D:
	return _body if phase == Phase.FIGHT and is_same(r, foe) and fposmod(_clock, ROUND) < DRAWN else null


## The enemy has hit the friend. Friends duck away, they never fall.
func take_hit() -> void:
	_anim.trigger_emote("strike", 0.4)
	var away: Vector3 = _body.position - _node_of(foe).position
	away.y = 0.0
	_stand(_body.position + away.normalized() * 0.9)


func where() -> Vector3:
	return _body.position if _body != null else Vector3.INF


func run(delta: float) -> void:
	if phase == Phase.IDLE:
		return
	_clock += delta
	_bite = maxf(0.0, _bite - delta)
	var at_foe: Node3D = _node_of(foe)
	match phase:
		Phase.COME, Phase.FIGHT:
			if _is_beaten(foe):
				phase = Phase.CHEER
				_clock = 0.0
			elif at_foe.position.distance_to(_player.position) > LOST or _clock > 60.0:
				_go_home("%s sieht, dass du in Sicherheit bist, und zieht weiter." % friend["by"])
			elif phase == Phase.COME:
				if _run_to(at_foe.position, 2.6, delta):
					phase = Phase.FIGHT
					var line: Vector3 = at_foe.position - _player.position
					_flank = 1.25 if line.cross(_body.position - at_foe.position).y > 0.0 else -1.25
					_clock = 0.0
					_bite = 1.2
					_anim.trigger_emote("charge", 0.7)
					struck.emit(foe, LEAP, 1.8)
			else:
				# At the flank where the friend came from, straight behind the enemy nobody would see it.
				var side: Vector3 = at_foe.position - _player.position
				side.y = 0.0
				side = side.rotated(Vector3.UP, _flank)
				var spot: Vector3 = at_foe.position + (side.normalized() if side.length() > 0.1 else Vector3.RIGHT) * 2.5
				if _run_to(spot, 0.7, delta):
					_turn_to(at_foe.position, delta)
				if _bite <= 0.0 and _body.position.distance_to(at_foe.position) < 3.6:
					_bite = 1.0
					_anim.trigger_emote("bite", 0.6)
					struck.emit(foe, BITE, 0.0)
		Phase.CHEER:
			var beside: Vector3 = _player.position + (_body.position - _player.position).normalized() * 2.7
			if not _cheered and (_run_to(beside, 0.6, delta) or _clock > 6.0):
				_cheered = true
				_clock = 0.0
				_anim.trigger_emote("celebrate", 1.8)
				cheered.emit(friend, _body.position)
			if _cheered:
				_turn_to(_player.position, delta)
				if _clock > 2.8:
					_go_home("")
		Phase.LEAVE:
			if _run_to(_way_out, 1.0, delta) or _clock > 6.0 or _body.position.distance_to(_player.position) > 32.0:
				_vanish()
	if _body != null:
		_tag.position = _body.position + Vector3.UP * 2.3


func _go_home(text: String) -> void:
	if not text.is_empty():
		said.emit(text)
	phase = Phase.LEAVE
	_clock = 0.0
	foe = {}
	_way_out = _place(30.0)


func _vanish() -> void:
	phase = Phase.IDLE
	_pause = PAUSE
	foe = {}
	friend = {}
	_body.queue_free()
	_tag.queue_free()
	_body = null
	_tag = null
	_anim = null


## True as soon as the friend is close enough.
func _run_to(goal: Vector3, near: float, delta: float) -> bool:
	var to: Vector3 = goal - _body.position
	to.y = 0.0
	if to.length() <= near:
		_anim.move_speed = 0.0
		return true
	_turn_to(goal, delta)
	_stand(_body.position + to.normalized() * minf(to.length(), SPEED * delta))
	_anim.move_speed = 5.5
	return false


func _turn_to(goal: Vector3, delta: float) -> void:
	var to: Vector3 = goal - _body.position
	if Vector2(to.x, to.z).length() > 0.05:
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(to.x, to.z), 1.0 - exp(-9.0 * delta))


func _stand(at: Vector3) -> void:
	_body.position = Vector3(at.x, float(_ground.call(at.x, at.z)), at.z)
