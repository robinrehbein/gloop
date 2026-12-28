class_name PlanetFlight
extends RefCounted

## Flying around a planet: the ship hovers over the ground wherever the stick or a tap
## sends it, and the camera follows around the globe. Over a vent it draws up what lies there.

const GROUND: float = 6.5
const HEIGHT: float = 1.45
const TURN_SPEED: float = 0.72
const CRUISE: float = 0.055
## Angle between ship and camera, seen from the centre of the planet.
const CAMERA_LEAN: float = 0.29
const VENT_REACH: float = 0.17
const VENT_PAUSE: float = 0.65
const SHIP_SIZE: float = 0.50

var up: Vector3:
	get: return _frame.y
## y points away from the planet, x to the right and z to the bottom of the screen.
var _frame: Basis = Basis.IDENTITY
## 1 while the camera has come down to watch what happens below the ship.
var closeness: float = 0.0
var _seen_from: Basis = Basis.IDENTITY
var _speed: Vector2 = Vector2.ZERO
var _heading: float = PI
var _lean: float = 0.0
var _goal: Vector3 = Vector3.ZERO
## Until the first order the ship cruises along, so the planet shows itself.
var _steered: bool = false
var _vent_wait: float = 0.0
var _vents: Array[Node3D] = []


func arrive() -> void:
	_frame = Basis(Vector3.RIGHT, 0.16)
	_seen_from = _frame
	_speed = Vector2.ZERO
	_heading = PI * 0.5
	_lean = 0.0
	_goal = Vector3.ZERO
	_steered = false
	closeness = 0.0


func height() -> Vector3:
	return _frame.y * (GROUND + HEIGHT)


## Up, right and down as the ship has them.
func beside_frame() -> Basis:
	return _frame


func go(way: Vector3) -> void:
	_goal = way.normalized()
	_steered = true


func is_flying_to() -> bool:
	return _goal != Vector3.ZERO


## How fast the ship goes, 0 to 1.
func pace() -> float:
	return clampf(_speed.length() / TURN_SPEED, 0.0, 1.0)


func fly(stick: Vector2, haste: float, delta: float) -> void:
	var wish: Vector2 = Vector2.ZERO
	if stick.length() > 0.05:
		_steered = true
		_goal = Vector3.ZERO
		wish = stick.limit_length(1.0) * TURN_SPEED * haste
	elif _goal != Vector3.ZERO:
		var left: float = _frame.y.angle_to(_goal)
		if left < 0.02:
			_goal = Vector3.ZERO
		else:
			var side: Vector3 = _goal - _frame.y * _goal.dot(_frame.y)
			# On the far side every way is as good as the other.
			if side.length() < 0.01:
				side = -_frame.z
			var flat: Vector2 = Vector2(side.dot(_frame.x), side.dot(_frame.z)).normalized()
			wish = flat * minf(TURN_SPEED * haste * 1.25, left * 3.2)
	elif not _steered:
		wish = Vector2(CRUISE, 0.0)
	_speed = _speed.lerp(wish, 1.0 - exp(-delta * 6.0))
	var pace: float = _speed.length()
	if pace > 0.002:
		var along: Vector3 = (_frame.x * _speed.x + _frame.z * _speed.y) / pace
		_frame = (Basis(_frame.y.cross(along).normalized(), pace * delta) * _frame).orthonormalized()
	var turned: float = 0.0
	if pace > 0.03:
		turned = angle_difference(_heading, atan2(_speed.x, _speed.y))
		_heading += turned * (1.0 - exp(-delta * 7.0))
	_lean = lerpf(_lean, clampf(-turned * 0.9, -0.6, 0.6), 1.0 - exp(-delta * 5.0))
	_seen_from = Basis(_seen_from.get_rotation_quaternion().slerp(_frame.get_rotation_quaternion(), 1.0 - exp(-delta * 4.5)))


func place_ship(ship: Node3D, time: float) -> void:
	var bob: float = sin(time * 1.9) * 0.06
	ship.position = _frame.y * (GROUND + HEIGHT + bob)
	var nose: float = clampf(_speed.length() * 0.34, 0.0, 0.3)
	ship.basis = _frame * Basis(Vector3.UP, _heading) * Basis(Vector3.RIGHT, nose) * Basis(Vector3.BACK, _lean) * Basis.from_scale(Vector3.ONE * SHIP_SIZE)


func place_camera(cam: Camera3D, upright: bool) -> void:
	var away: float = 20.5 if upright else 17.5
	var near: float = smoothstep(0.0, 1.0, closeness)
	var lean: float = lerpf(CAMERA_LEAN, 0.52, near)
	var eye: Vector3 = _seen_from * (Vector3(0.0, cos(lean), sin(lean)) * lerpf(away, away * 0.66, near))
	cam.look_at_from_position(eye, _seen_from.y * lerpf(0.6 if upright else 0.2, 6.5, near), -_seen_from.z)


## The camera comes down while there is something to watch, and goes back up afterwards.
func watch(something: bool, delta: float) -> void:
	closeness = move_toward(closeness, 1.0 if something else 0.0, delta * (1.6 if something else 0.8))


## Where a finger touches the globe, or zero beside it.
static func touched(cam: Camera3D, screen: Vector2) -> Vector3:
	var from: Vector3 = cam.project_ray_origin(screen)
	var hit: PackedVector3Array = Geometry3D.segment_intersects_sphere(from, from + cam.project_ray_normal(screen) * 60.0, Vector3.ZERO, GROUND)
	return hit[0].normalized() if not hit.is_empty() else Vector3.ZERO


func forget_vents() -> void:
	_vents.clear()


func add_vent(vent: Node3D) -> void:
	_vents.append(vent)


func nearest_vent() -> Vector3:
	var best: Vector3 = Vector3.ZERO
	for vent: Node3D in _vents:
		var way: Vector3 = vent.global_position.normalized()
		if best == Vector3.ZERO or way.dot(up) > best.dot(up):
			best = way
	return best


## True each time one more piece comes up from the vent below.
func draws(delta: float) -> bool:
	_vent_wait = maxf(0.0, _vent_wait - delta)
	if _vents.is_empty() or _vent_wait > 0.0 or _frame.y.angle_to(nearest_vent()) > VENT_REACH:
		return false
	_vent_wait = VENT_PAUSE
	return true


## Where something on the ground lies as seen from the ship, for the radar.
func on_radar(way: Vector3) -> Vector2:
	var side: Vector3 = way - _frame.y * way.dot(_frame.y)
	var flat: Vector2 = Vector2(side.dot(_frame.x), side.dot(_frame.z))
	return flat.normalized() * _frame.y.angle_to(way) if flat.length() > 0.001 else Vector2.ZERO


func heading() -> float:
	return _heading
