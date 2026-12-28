class_name ProceduralAnimator
extends Node

## A foot has just come down, seen in the picture. `other` changes from step to step.
signal stepped(other: bool)

var move_speed: float = 0.0
var is_swimming: bool = false

## Closer than this a creature always moves; beyond the second distance every other frame.
const NEAR_SQ: float = 20.0 * 20.0
const FAR_SQ: float = 55.0 * 55.0
var _owed: float = 0.0
var _skip: bool = false
var is_gliding: bool = false
var is_jumping: bool = false
var is_diving: bool = false
var vertical_vel: float = 0.0
var turn_rate: float = 0.0
var terrain_height_fn: Callable = Callable()

const META_DNA: StringName = &"dna"
const META_BODY_ROOT: StringName = &"body_root"
const META_SIDE: StringName = &"side"
const META_PART_ID: StringName = &"part_id"
const META_REST_POS: StringName = &"rest_pos"
const META_REST_ROT: StringName = &"rest_rot"

const PHASE_WRAP_LIMIT: float = TAU * 100.0
const TIME_RESET_LIMIT: float = 1.0e6
const EMOTE_EPSILON: float = 0.0005
const MIN_WHEEL_RADIUS: float = 0.05
const WHEEL_BASE_RADIUS: float = 0.24
const WHEEL_PART_ID: String = "veh_wheels"
const RIGID_LEG_IDS: Array[String] = ["veh_treads", "veh_hover", "veh_sail"]
const RIGID_WING_IDS: Array[String] = ["ship_wings", "ship_wings_ring"]

var _time: float = 0.0
var _mode: String = "creature"
var _is_building: bool = false
var _is_vehicle: bool = false
var _is_spaceship: bool = false
var _is_rigid: bool = false

var _emote_name: String = ""
var _is_strike_emote: bool = false
var _emote_timer: float = 0.0
var _emote_duration: float = 0.75
var _emote_blend: float = 0.0

var _legs: Array[Node3D] = []
var _leg_knees: Array[Node3D] = []
var _leg_sides: Array[float] = []
var _leg_phase_offsets: Array[float] = []
var _leg_is_wheel: Array[bool] = []
var _leg_is_rigid: Array[bool] = []
var _leg_wheel_phases: Array[float] = []
var _leg_count: int = 0
var _has_legs: bool = false
var _legs_middle_z: float = 0.0

var _arms: Array[Node3D] = []
var _arm_elbows: Array[Node3D] = []
var _arm_sides: Array[float] = []
var _arm_count: int = 0

var _wings: Array[Node3D] = []
var _wing_sides: Array[float] = []
var _wing_is_rigid: Array[bool] = []
var _wing_count: int = 0

var _mouths: Array[Node3D] = []
var _mouth_base_scales: Array[Vector3] = []
var _mouth_count: int = 0
var _jaws: Array[Node3D] = []

var _tails: Array[Node3D] = []
var _tail_count: int = 0

var _eyes: Array[Node3D] = []
var _eye_base_scales: Array[Vector3] = []
var _eye_count: int = 0

var _spine_body: Node3D = null
var _spine_base_scale: Vector3 = Vector3.ONE
var _body_root: Node3D = null
var _actor_node: Node3D = null

var _blink_cooldown: float = 3.2
var _blink_elapsed: float = -1.0
var _blink_duration: float = 0.16
var _blink_double_pending: bool = false
var _is_second_blink: bool = false

var _phase_seed: float = 0.0
var _smooth_speed: float = 0.0
var _walk_blend: float = 0.0
var _swim_blend: float = 0.0
var _fly_blend: float = 0.0
var _glide_blend: float = 0.0
var _dive_blend: float = 0.0
var _gait_phase: float = 0.0
var _breath_phase: float = 0.0
var _wing_phase: float = 0.0
var _tail_phase: float = 0.0


static func _finite_f(val: float, fallback: float = 0.0) -> float:
	return val if is_finite(val) else fallback


static func _finite_v3(val: Vector3, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	return val if val.is_finite() else fallback


static func _damp_f(current: float, target: float, weight: float) -> float:
	if not is_finite(target):
		return current if is_finite(current) else 0.0
	if not is_finite(current):
		return target
	return lerpf(current, target, weight)


static func _damp_v3(current: Vector3, target: Vector3, weight: float, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if not target.is_finite():
		return current if current.is_finite() else fallback
	if not current.is_finite():
		return target
	return current.lerp(target, weight)


static func _wrap_phase(phase: float) -> float:
	if not is_finite(phase):
		return 0.0
	if phase > PHASE_WRAP_LIMIT or phase < -PHASE_WRAP_LIMIT:
		return fmod(phase, TAU)
	return phase


static func _read_rest_vec3(node: Node3D, key: StringName, fallback: Vector3) -> Vector3:
	if node.has_meta(key):
		var v: Variant = node.get_meta(key)
		if v is Vector3:
			var vec: Vector3 = v as Vector3
			if vec.is_finite():
				return vec
	return _finite_v3(fallback, Vector3.ZERO)


func _ready() -> void:
	_phase_seed = randf() * TAU
	_gait_phase = _phase_seed
	_breath_phase = _phase_seed
	_wing_phase = _phase_seed
	_tail_phase = _phase_seed
	_blink_cooldown = randf_range(2.5, 5.5)

	var p: Node = get_parent()
	if p == null or not is_instance_valid(p):
		return
	if p is Node3D:
		_actor_node = p as Node3D

	_mode = "creature"
	if p.has_meta(META_DNA):
		var dna_var: Variant = p.get_meta(META_DNA)
		if dna_var is Dictionary:
			var m_val: String = str((dna_var as Dictionary).get("mode", "creature")).to_lower()
			if not m_val.is_empty():
				_mode = m_val
	_is_building = (_mode == "building")
	_is_vehicle = (_mode == "vehicle")
	_is_spaceship = (_mode == "spaceship")
	_is_rigid = _is_building or _is_vehicle or _is_spaceship

	var raw_legs: Array = _read_meta_array(p, "legs")
	var raw_arms: Array = _read_meta_array(p, "arms")
	var raw_wings: Array = _read_meta_array(p, "wings")
	var raw_mouths: Array = _read_meta_array(p, "mouths")
	var raw_tails: Array = _read_meta_array(p, "tails")
	var raw_eyes: Array = _read_meta_array(p, "eyes")

	_legs.clear()
	_leg_knees.clear()
	_leg_sides.clear()
	_leg_is_wheel.clear()
	_leg_is_rigid.clear()
	_leg_wheel_phases.clear()
	for leg_var: Variant in raw_legs:
		var leg_node: Node3D = leg_var as Node3D
		if leg_node == null or not is_instance_valid(leg_node):
			continue
		var side_val: float = _finite_f(float(leg_node.get_meta(META_SIDE, 1.0)), 1.0)
		var part_id: String = str(leg_node.get_meta(META_PART_ID, ""))
		var is_wheel: bool = (part_id == WHEEL_PART_ID)
		var is_rigid_leg: bool = (not is_wheel) and (_is_rigid or RIGID_LEG_IDS.has(part_id))
		_legs.append(leg_node)
		_leg_knees.append(leg_node.get_node_or_null("KneeJoint") as Node3D)
		_leg_sides.append(side_val)
		_leg_is_wheel.append(is_wheel)
		_leg_is_rigid.append(is_rigid_leg)
		_leg_wheel_phases.append(0.0)
	_leg_count = _legs.size()
	_has_legs = _leg_count > 0
	_legs_middle_z = 0.0
	for leg: Node3D in _legs:
		_legs_middle_z += _read_rest_vec3(leg, META_REST_POS, leg.position).z / float(_leg_count)

	_leg_phase_offsets.clear()
	for i: int in range(_leg_count):
		var phase_offset: float = 0.0
		if _leg_count == 2:
			phase_offset = float(i) * PI
		else:
			var pair_idx: int = i / 2
			phase_offset = (PI if _leg_sides[i] < 0.0 else 0.0) + float(pair_idx) * (PI * 0.85)
		_leg_phase_offsets.append(phase_offset)

	_arms.clear()
	_arm_elbows.clear()
	_arm_sides.clear()
	for arm_var: Variant in raw_arms:
		var arm_node: Node3D = arm_var as Node3D
		if arm_node == null or not is_instance_valid(arm_node):
			continue
		_arms.append(arm_node)
		_arm_elbows.append(arm_node.get_node_or_null("ElbowJoint") as Node3D)
		_arm_sides.append(_finite_f(float(arm_node.get_meta(META_SIDE, 1.0)), 1.0))
	_arm_count = _arms.size()

	_wings.clear()
	_wing_sides.clear()
	_wing_is_rigid.clear()
	for wing_var: Variant in raw_wings:
		var wing_node: Node3D = wing_var as Node3D
		if wing_node == null or not is_instance_valid(wing_node):
			continue
		var wing_id: String = str(wing_node.get_meta(META_PART_ID, ""))
		_wings.append(wing_node)
		_wing_sides.append(_finite_f(float(wing_node.get_meta(META_SIDE, 1.0)), 1.0))
		_wing_is_rigid.append(_is_rigid or RIGID_WING_IDS.has(wing_id))
	_wing_count = _wings.size()

	_eye_base_scales.clear()
	_eyes.clear()
	for eye_var: Variant in raw_eyes:
		var eye_node: Node3D = eye_var as Node3D
		if eye_node == null or not is_instance_valid(eye_node):
			continue
		_eyes.append(eye_node)
		_eye_base_scales.append(_finite_v3(eye_node.scale, Vector3.ONE))
	_eye_count = _eyes.size()

	_mouth_base_scales.clear()
	_mouths.clear()
	for mouth_var: Variant in raw_mouths:
		var mouth_node: Node3D = mouth_var as Node3D
		if mouth_node == null or not is_instance_valid(mouth_node):
			continue
		_mouths.append(mouth_node)
		_mouth_base_scales.append(_finite_v3(mouth_node.scale, Vector3.ONE))
	_mouth_count = _mouths.size()
	_jaws.clear()
	for mouth: Node3D in _mouths:
		for child: Node in mouth.get_children():
			if child is Node3D and child.has_meta("jaw_wide"):
				_jaws.append(child as Node3D)

	_tails.clear()
	for tail_var: Variant in raw_tails:
		var tail_node: Node3D = tail_var as Node3D
		if tail_node == null or not is_instance_valid(tail_node):
			continue
		_tails.append(tail_node)
	_tail_count = _tails.size()

	if p.has_meta(META_BODY_ROOT):
		var br: Variant = p.get_meta(META_BODY_ROOT)
		if br is Node3D and is_instance_valid(br):
			_body_root = br as Node3D
			var sb: Node = _body_root.get_node_or_null("SpineBody")
			if sb is Node3D and is_instance_valid(sb):
				_spine_body = sb as Node3D
				_spine_base_scale = _finite_v3(_spine_body.scale, Vector3.ONE)


func _read_meta_array(owner_node: Node, key: String) -> Array:
	if owner_node == null or not is_instance_valid(owner_node) or not owner_node.has_meta(key):
		return []
	var val: Variant = owner_node.get_meta(key)
	if val is Array:
		return val as Array
	return []


func trigger_emote(emote: String, duration: float = 0.75) -> void:
	_emote_name = emote.to_lower()
	_is_strike_emote = (_emote_name == "strike")
	var safe_dur: float = _finite_f(duration, 0.75)
	_emote_duration = maxf(0.15, safe_dur)
	_emote_timer = _emote_duration


## Where food goes in, in the space the creature stands in. Infinite without a mouth.
func mouth_point() -> Vector3:
	if _mouths.is_empty() or not is_instance_valid(_mouths[0]) or not _mouths[0].is_inside_tree():
		return Vector3.INF
	return _mouths[0].global_position


## How far the jaw is open, 0 shut to 1 wide. Below zero it hangs at rest. Follows the emote
## directly, because a bite can be over in a quarter of a second.
func _jaw_opening(prog: float) -> float:
	if _emote_timer <= 0.0:
		return -1.0
	match _emote_name:
		"bite":
			# Opens on the way forward and snaps shut on the prey.
			return smoothstep(0.0, 0.30, prog) * (1.0 - smoothstep(0.46, 0.58, prog))
		"eat":
			# Whole chews, so that it always ends shut.
			var chews: float = maxf(1.0, roundf(_emote_duration / 0.26))
			return 0.75 * absf(sin(prog * chews * PI))
		"strike":
			return 0.45 * sin(prog * PI)
		"spit":
			return smoothstep(0.12, 0.32, prog) * (1.0 - smoothstep(0.60, 0.90, prog))
		"charge":
			return 0.70
		"sing":
			return 0.25 + 0.55 * absf(sin(_time * 10.5))
		"charm", "celebrate":
			return 0.30 + 0.25 * absf(sin(_time * 8.5))
	return -1.0


func _move_jaws(dt: float, prog: float) -> void:
	if _jaws.is_empty():
		return
	var open: float = _jaw_opening(prog)
	var follow: float = 1.0 - exp((-38.0 if open >= 0.0 else -9.0) * dt)
	for jaw: Node3D in _jaws:
		if jaw == null or not is_instance_valid(jaw):
			continue
		var goal: Vector3 = jaw.get_meta("jaw_rest")
		if open >= 0.0:
			goal = (jaw.get_meta("jaw_shut") as Vector3).lerp(jaw.get_meta("jaw_wide"), open)
		jaw.rotation = jaw.rotation.lerp(goal, follow)


func _worth_moving() -> bool:
	var body: Node3D = _body_root as Node3D
	if body == null or not body.is_inside_tree():
		return true
	var cam: Camera3D = body.get_viewport().get_camera_3d()
	if cam == null:
		return true
	var at: Vector3 = body.global_position
	var away: float = cam.global_position.distance_squared_to(at)
	if away < NEAR_SQ:
		return true
	if not cam.is_position_in_frustum(at):
		_owed = minf(_owed, 0.1)
		return false
	if away < FAR_SQ:
		return true
	_skip = not _skip
	return _skip


func _process(delta: float) -> void:
	if _body_root == null or not is_instance_valid(_body_root):
		return
	if not is_finite(delta) or delta <= 0.0:
		return
	# Nobody sees a creature behind the camera breathe, and far away every other frame will do.
	_owed += delta
	if not _worth_moving():
		return
	delta = _owed
	_owed = 0.0

	var dt: float = minf(delta, 0.1)
	if not is_finite(_time) or absf(_time) > TIME_RESET_LIMIT:
		_time = 0.0
	_time += dt
	var t: float = _time + _finite_f(_phase_seed, 0.0)

	# Sanitize external input channels so NaN/Inf can never corrupt rig state
	var safe_move_speed: float = maxf(0.0, _finite_f(move_speed, 0.0))
	var safe_vert_vel: float = _finite_f(vertical_vel, 0.0)
	var safe_turn_rate: float = _finite_f(turn_rate, 0.0)

	# Frame-rate-independent damping weights (no allocations, smooth at 30/60/120 Hz)
	var k_walk: float = 1.0 - exp(-8.5 * dt)
	var k_state: float = 1.0 - exp(-10.0 * dt)
	var k_fly: float = 1.0 - exp(-12.0 * dt)
	var k_pose: float = 1.0 - exp(-14.0 * dt)
	var k_soft: float = 1.0 - exp(-11.0 * dt)

	# Smooth locomotion blend weights (eliminates harsh snaps between idle/walk/swim/fly/dive)
	_smooth_speed = _damp_f(_smooth_speed, safe_move_speed, k_state)
	var target_walk: float = clampf((_smooth_speed - 0.12) / 0.85, 0.0, 1.0)
	_walk_blend = _damp_f(_walk_blend, target_walk, k_walk)
	_swim_blend = _damp_f(_swim_blend, 1.0 if is_swimming else 0.0, k_state)
	_fly_blend = _damp_f(_fly_blend, 1.0 if (is_jumping or is_gliding) else 0.0, k_fly)
	_glide_blend = _damp_f(_glide_blend, 1.0 if is_gliding else 0.0, k_state)
	_dive_blend = _damp_f(_dive_blend, 1.0 if is_diving else 0.0, k_state)

	# 0. Smooth emote blend with softer exponential return damping & smoothstep envelope
	if not is_finite(_emote_timer):
		_emote_timer = 0.0
	if not is_finite(_emote_blend):
		_emote_blend = 0.0
	if _emote_timer > 0.0:
		_emote_timer = maxf(0.0, _emote_timer - dt)
		_emote_blend = lerpf(_emote_blend, 1.0, 1.0 - exp(-12.0 * dt))
	elif _emote_blend > 0.0:
		_emote_blend = lerpf(_emote_blend, 0.0, 1.0 - exp(-6.5 * dt))
		if _emote_blend < EMOTE_EPSILON:
			_emote_blend = 0.0
	var b_clamped: float = clampf(_emote_blend, 0.0, 1.0)
	var emote_w: float = b_clamped * b_clamped * (3.0 - 2.0 * b_clamped)

	var safe_emote_dur: float = maxf(0.01, _finite_f(_emote_duration, 0.75))
	var emote_prog: float = 1.0 - clampf(_emote_timer / safe_emote_dur, 0.0, 1.0)
	var emote_scale: Vector3 = Vector3.ONE
	var emote_rx: float = 0.0
	var emote_ry: float = 0.0
	var emote_rz: float = 0.0
	var emote_y: float = 0.0
	var emote_z: float = 0.0
	var mouth_scale_mult: Vector3 = Vector3.ONE
	var eye_emote_y_mult: float = 1.0
	var emote_arm_x: float = 0.0
	var emote_elbow_x: float = 0.0
	var emote_wing_lift: float = 0.0
	var emote_wing_boost: float = 1.0
	var emote_tail_boost: float = 1.0
	var emote_breath_boost: float = 1.0

	if emote_w > 0.0:
		var pulse: float = sin(_time * 22.0)
		var groove: float = sin(_time * 12.0)
		match _emote_name:
			"sing":
				var sing_wave: float = sin(_time * 10.5)
				emote_scale = Vector3(1.0 - sing_wave * 0.06, 1.06 + sing_wave * 0.12, 1.0 - sing_wave * 0.05)
				emote_rx = -0.14 + sing_wave * 0.08
				emote_rz = sin(_time * 4.5) * 0.14
				emote_y = maxf(0.0, sing_wave) * 0.06
				mouth_scale_mult = Vector3(1.12 + absf(sing_wave) * 0.14, 1.24 + absf(sing_wave) * 0.34, 1.16)
				eye_emote_y_mult = 0.86
				emote_arm_x = -0.45 + sing_wave * 0.18
				emote_elbow_x = -0.42
				emote_wing_lift = 0.22
				emote_wing_boost = 1.8
				emote_breath_boost = 1.75
			"charm":
				var charm_wave: float = sin(_time * 8.5)
				emote_scale = Vector3(1.04 - charm_wave * 0.05, 1.03 + charm_wave * 0.10, 1.04 - charm_wave * 0.05)
				emote_rx = -0.08 + charm_wave * 0.06
				emote_ry = sin(_time * 5.0) * 0.20
				emote_rz = sin(_time * 6.0) * 0.18
				emote_y = absf(sin(_time * 6.0)) * 0.10
				mouth_scale_mult = Vector3(1.16 + absf(charm_wave) * 0.18, 1.12 + absf(charm_wave) * 0.16, 1.12)
				eye_emote_y_mult = 0.82
				emote_arm_x = -0.35 + sin(_time * 9.0) * 0.28
				emote_elbow_x = -0.50
				emote_wing_boost = 1.6
				emote_tail_boost = 1.8
				emote_breath_boost = 1.5
			"dance":
				var s16: float = sin(_time * 16.0)
				var hop_d: float = absf(groove)
				emote_ry = sin(_time * 8.0) * 0.28
				emote_rz = s16 * 0.32
				emote_y = hop_d * 0.26
				emote_scale = Vector3(1.05 - hop_d * 0.04, 0.96 + hop_d * 0.14, 1.05 - hop_d * 0.04)
				emote_arm_x = -0.62 + s16 * 0.42
				emote_elbow_x = -0.45 - absf(pulse) * 0.20
				emote_wing_lift = 0.18
				emote_wing_boost = 2.2
				emote_tail_boost = 2.1
				eye_emote_y_mult = 0.88
			"celebrate":
				var hop_c: float = absf(sin(_time * 14.0))
				var s18: float = sin(_time * 18.0)
				emote_ry = sin(_time * 10.0) * 0.34
				emote_rz = s18 * 0.26
				emote_y = hop_c * 0.30
				emote_scale = Vector3(1.06, 0.98 + hop_c * 0.16, 1.06)
				emote_arm_x = -0.95 + s18 * 0.22
				emote_elbow_x = -0.28
				emote_wing_lift = 0.32
				emote_wing_boost = 2.4
				emote_tail_boost = 2.2
			"pose":
				emote_scale = Vector3(1.14, 1.20, 1.12)
				emote_rx = -0.24
				emote_ry = 0.18 * sin(_time * 2.8)
				emote_rz = -0.10
				emote_y = 0.06
				emote_arm_x = -0.78
				emote_elbow_x = -0.58
				emote_wing_lift = 0.42
				emote_tail_boost = 1.4
				eye_emote_y_mult = 0.92
			"bite":
				# Pull back briefly then snap forward in a snappy jaw strike
				var bite_env: float = sin(clampf((emote_prog - 0.18) / 0.55, 0.0, 1.0) * PI) if emote_prog > 0.18 else -sin((emote_prog / 0.18) * PI * 0.5) * 0.38
				emote_rx = 0.34 * bite_env
				emote_z = 0.32 * bite_env
				var bite_pos: float = maxf(0.0, bite_env)
				emote_scale = Vector3(1.0 - bite_pos * 0.06, 1.0 - bite_pos * 0.05, 1.0 + bite_pos * 0.12)
				mouth_scale_mult = Vector3.ONE * (1.05 + bite_pos * 0.10) if not _jaws.is_empty() else Vector3(1.12 + bite_pos * 0.26, 1.18 + bite_pos * 0.42, 1.15)
				eye_emote_y_mult = 0.72
				emote_arm_x = -0.25 + bite_env * 0.55
				emote_elbow_x = -0.35
			"strike":
				var strike_env: float = sin(clampf((emote_prog - 0.15) / 0.55, 0.0, 1.0) * PI) if emote_prog > 0.15 else -sin((emote_prog / 0.15) * PI * 0.5) * 0.45
				emote_rx = 0.24 * strike_env
				emote_ry = 0.36 * strike_env
				emote_rz = -0.18 * strike_env
				emote_z = 0.26 * strike_env
				mouth_scale_mult = Vector3.ONE * (1.08 + maxf(0.0, strike_env) * 0.18)
				eye_emote_y_mult = 0.76
				emote_arm_x = -0.75 * maxf(0.0, -strike_env) + 0.65 * maxf(0.0, strike_env)
				emote_elbow_x = -0.25
			"charge":
				var stomp: float = absf(sin(_time * 18.0))
				emote_rx = 0.34 + stomp * 0.06
				emote_y = -0.05 + stomp * 0.05
				emote_z = 0.28 + stomp * 0.08
				emote_scale = Vector3(1.08, 0.90, 1.12)
				mouth_scale_mult = Vector3(1.18, 1.10 + stomp * 0.15, 1.15)
				eye_emote_y_mult = 0.68
				emote_arm_x = 0.35
				emote_elbow_x = -0.65
				emote_tail_boost = 1.8
				emote_breath_boost = 1.85
			"spit":
				var spit_kick: float = sin(clampf((emote_prog - 0.25) / 0.45, 0.0, 1.0) * PI) if emote_prog > 0.25 else -sin((emote_prog / 0.25) * PI * 0.5) * 0.65
				emote_rx = 0.28 * spit_kick
				emote_z = 0.18 * spit_kick
				if spit_kick < 0.0:
					mouth_scale_mult = Vector3(1.32, 0.92, 1.18)
				else:
					mouth_scale_mult = Vector3(0.86, 0.84, 1.42)
				eye_emote_y_mult = 0.78
			"eat":
				var eat_pos: float = maxf(0.0, pulse)
				emote_scale = Vector3(1.0 + eat_pos * 0.12, 1.0 - eat_pos * 0.06, 1.0 + eat_pos * 0.12)
				emote_rx = 0.10 + eat_pos * 0.08
				mouth_scale_mult = Vector3.ONE * (1.06 if not _jaws.is_empty() else 1.15 + eat_pos * 0.24)
				eye_emote_y_mult = 0.88

	# Rigid mechanical modes (building / vehicle / spaceship): no organic breathing or wing flapping
	if _is_rigid:
		_process_rigid(dt, t, k_pose, k_soft, safe_turn_rate, safe_vert_vel, emote_w, emote_rx, emote_ry, emote_rz, emote_y, emote_z)
		return

	var cycle_speed: float = lerpf(2.2, clampf(_smooth_speed * 2.4, 2.0, 14.0), _walk_blend)
	# Feet come down where the lift wave of one of the two pairs ends.
	var tread: int = floori((_gait_phase - PI * 0.5) / PI)
	_gait_phase += dt * cycle_speed
	var tread_now: int = floori((_gait_phase - PI * 0.5) / PI)
	_gait_phase = _wrap_phase(_gait_phase)
	if tread_now != tread and _walk_blend > 0.45 and _fly_blend < 0.5:
		stepped.emit(tread_now % 2 != 0)

	# Asymmetric organic breathing phase (rounder inhale, gentler linger on exhale)
	var breath_freq: float = lerpf(2.0, 4.1, _walk_blend) * (1.0 + 0.25 * clampf(emote_w * 2.0, 0.0, 1.0))
	breath_freq = lerpf(breath_freq, 3.2, _swim_blend)
	_breath_phase = _wrap_phase(_breath_phase + dt * breath_freq)
	var breath_amp: float = lerpf(0.032, 0.040, _walk_blend) * lerpf(1.0, emote_breath_boost, emote_w)
	var breath: float = sin(_breath_phase) + 0.16 * sin(_breath_phase * 2.0 - 0.6)

	# 1. Smoothly blended body motion: idle -> walk -> jump/glide -> swim -> dive
	var shift_wave: float = sin(t * 0.85) * 0.68 + sin(t * 0.37 + 1.35) * 0.32
	var micro_tilt: float = sin(t * 1.15 + 0.4) * 0.55 + sin(t * 0.53 + 2.1) * 0.45
	var idle_x: float = shift_wave * (0.016 if _has_legs else 0.012)
	var idle_y: float = breath * (0.022 if _has_legs else 0.034) + absf(shift_wave) * 0.008
	var idle_rx: float = sin(_breath_phase - 0.55) * (0.018 if _has_legs else 0.024)
	var idle_ry: float = sin(t * 0.62 + 0.8) * 0.026 + sin(t * 0.29) * 0.014
	var idle_rz: float = shift_wave * 0.028 + micro_tilt * 0.010
	var idle_sq: float = breath * 0.016
	var idle_scale: Vector3 = Vector3(1.0 + idle_sq * 0.55, 1.0 + idle_sq * 0.85, 1.0 - idle_sq * 0.45)

	# Walk cycle bob + playful squash-and-stretch (continuous _gait_phase)
	var step_hop: float = absf(sin(_gait_phase))
	var step_sq: float = (step_hop - 0.5) * (0.030 if _has_legs else 0.052)
	var walk_y: float = step_hop * (0.09 if _has_legs else 0.24)
	var walk_rx: float = 0.035 * _walk_blend
	var walk_ry: float = 0.0 if _has_legs else sin(_gait_phase * 0.5) * 0.06
	var walk_rz: float = clampf(-safe_turn_rate * 0.18, -0.22, 0.22) if _has_legs else sin(_gait_phase * 0.5) * 0.10
	var walk_scale: Vector3 = Vector3(1.0 - step_sq * 0.6, 1.0 + step_sq, 1.0 - step_sq * 0.4)

	# Sequential normalized blend (total weight is always 1.0, zero harsh snaps)
	var target_body_x: float = lerpf(idle_x, 0.0, _walk_blend)
	var target_body_y: float = lerpf(idle_y, walk_y, _walk_blend)
	var target_body_rx: float = lerpf(idle_rx, walk_rx, _walk_blend)
	var target_body_ry: float = lerpf(idle_ry, walk_ry, _walk_blend)
	var target_body_rz: float = lerpf(idle_rz, walk_rz, _walk_blend)
	var target_body_z: float = 0.0
	var target_body_scale: Vector3 = idle_scale.lerp(walk_scale, _walk_blend)

	# Jump / Glide blend
	if _fly_blend > 0.001:
		var jump_rx: float = clampf(-safe_vert_vel * 0.05, -0.28, 0.28)
		var jump_scale: Vector3 = Vector3(0.94, 1.08, 0.96)
		var glide_rx: float = clampf(-safe_vert_vel * 0.06, -0.25, 0.30)
		var glide_rz: float = clampf(-safe_turn_rate * 0.30, -0.35, 0.35)
		var glide_y: float = sin(t * 3.2) * 0.06
		var fly_rx: float = lerpf(jump_rx, glide_rx, _glide_blend)
		var fly_rz: float = lerpf(0.0, glide_rz, _glide_blend)
		var fly_y: float = lerpf(0.0, glide_y, _glide_blend)
		var fly_scale: Vector3 = jump_scale.lerp(Vector3.ONE, _glide_blend)
		target_body_x = lerpf(target_body_x, 0.0, _fly_blend)
		target_body_y = lerpf(target_body_y, fly_y, _fly_blend)
		target_body_rx = lerpf(target_body_rx, fly_rx, _fly_blend)
		target_body_ry = lerpf(target_body_ry, 0.0, _fly_blend)
		target_body_rz = lerpf(target_body_rz, fly_rz, _fly_blend)
		target_body_scale = target_body_scale.lerp(fly_scale, _fly_blend)

	# Swim blend
	if _swim_blend > 0.001:
		var swim_freq: float = lerpf(2.6, 6.0, _walk_blend)
		var swim_amp: float = lerpf(0.06, 0.16, _walk_blend)
		var swim_ry: float = sin(t * swim_freq) * swim_amp
		var swim_y: float = sin(t * 2.6) * 0.055
		var swim_rz: float = clampf(-safe_turn_rate * 0.24, -0.28, 0.28)
		target_body_x = lerpf(target_body_x, 0.0, _swim_blend)
		target_body_y = lerpf(target_body_y, swim_y, _swim_blend)
		target_body_rx = lerpf(target_body_rx, 0.0, _swim_blend)
		target_body_ry = lerpf(target_body_ry, swim_ry, _swim_blend)
		target_body_rz = lerpf(target_body_rz, swim_rz, _swim_blend)
		target_body_scale = target_body_scale.lerp(Vector3.ONE, _swim_blend)

	# Dive blend
	if _dive_blend > 0.001:
		var dive_ry: float = sin(t * 6.5) * 0.12
		var dive_y: float = sin(t * 3.0) * 0.05
		target_body_x = lerpf(target_body_x, 0.0, _dive_blend)
		target_body_y = lerpf(target_body_y, dive_y, _dive_blend)
		target_body_rx = lerpf(target_body_rx, 0.42, _dive_blend)
		target_body_ry = lerpf(target_body_ry, dive_ry, _dive_blend)
		target_body_rz = lerpf(target_body_rz, 0.0, _dive_blend)
		target_body_scale = target_body_scale.lerp(Vector3(0.96, 1.0, 1.05), _dive_blend)

	# 1b. Subtle rhythmic chest breathing on SpineBody mesh (keeps limbs/eyes seated cleanly)
	if _spine_body != null and is_instance_valid(_spine_body):
		var breath_scale: Vector3 = Vector3(
			_spine_base_scale.x * (1.0 + breath * breath_amp * 0.85),
			_spine_base_scale.y * (1.0 + breath * breath_amp),
			_spine_base_scale.z * (1.0 - breath * breath_amp * 0.42)
		)
		_spine_body.scale = _damp_v3(_spine_body.scale, breath_scale, k_soft, _spine_base_scale)

	# 2. Procedural articulated leg gait + smooth state blend + optional ground-IK height clamping
	var water_blend: float = maxf(_swim_blend, _dive_blend)
	if _leg_count > 0:
		var ground_ik_weight: float = clampf(1.0 - maxf(_swim_blend, maxf(_fly_blend, _dive_blend)), 0.0, 1.0)
		var actor_valid_for_ik: bool = _actor_node != null and is_instance_valid(_actor_node) and _actor_node.is_inside_tree()
		var use_ik: bool = terrain_height_fn.is_valid() and actor_valid_for_ik and ground_ik_weight > 0.05
		var actor_y: float = _finite_f(_actor_node.global_position.y, 0.0) if use_ik else 0.0
		for i: int in range(_leg_count):
			var leg: Node3D = _legs[i]
			if leg == null or not is_instance_valid(leg):
				continue
			var rest_rot: Vector3 = _read_rest_vec3(leg, META_REST_ROT, Vector3.ZERO)
			var rest_pos: Vector3 = _read_rest_vec3(leg, META_REST_POS, leg.position)

			if _leg_is_wheel[i]:
				var w_radius: float = maxf(MIN_WHEEL_RADIUS, WHEEL_BASE_RADIUS * absf(_finite_f(leg.scale.y, 1.0)))
				_leg_wheel_phases[i] = _wrap_phase(_leg_wheel_phases[i] + dt * (_smooth_speed / w_radius))
				_roll_wheel(leg, _leg_wheel_phases[i], rest_rot.x)
				leg.position.y = _damp_f(leg.position.y, rest_pos.y, k_pose)
				continue
			if _leg_is_rigid[i]:
				leg.rotation.x = _damp_f(leg.rotation.x, rest_rot.x, k_pose)
				leg.position.y = _damp_f(leg.position.y, rest_pos.y, k_pose)
				continue

			var knee: Node3D = _leg_knees[i]
			var phase_offset: float = _leg_phase_offsets[i]
			var swing: float = sin(_gait_phase + phase_offset)
			var lift_wave: float = maxf(0.0, cos(_gait_phase + phase_offset))

			var hip_x: float = lerpf(rest_rot.x, rest_rot.x + swing * 0.48, _walk_blend)
			var knee_x: float = lerpf(0.0, -lift_wave * 0.62, _walk_blend)
			var pos_y: float = lerpf(rest_pos.y, rest_pos.y + lift_wave * 0.12, _walk_blend)

			if _fly_blend > 0.001:
				# Front legs fold under the chest, hind legs trail behind; both reach further in a glide.
				var dangle: float = sin(t * 3.1 + phase_offset) * 0.06
				var fold: float = lerpf(0.72, 1.0, _glide_blend)
				var ahead: bool = _leg_count > 2 and rest_pos.z > _legs_middle_z
				hip_x = lerpf(hip_x, rest_rot.x + (-0.62 if ahead else 1.05) * fold + dangle, _fly_blend)
				knee_x = lerpf(knee_x, (1.75 if ahead else 0.38) * fold - dangle, _fly_blend)
				pos_y = lerpf(pos_y, rest_pos.y + 0.08, _fly_blend)

			if water_blend > 0.001:
				var kick: float = sin(t * 8.5 + float(i) * PI)
				hip_x = lerpf(hip_x, rest_rot.x + 0.48 + kick * 0.28, water_blend)
				knee_x = lerpf(knee_x, -0.35 + kick * 0.25, water_blend)
				pos_y = lerpf(pos_y, rest_pos.y, water_blend)

			# Ground-IK foot height clamping when terrain_height_fn is supplied
			if use_ik and leg.is_inside_tree():
				var world_foot: Vector3 = leg.global_position
				if world_foot.is_finite():
					var raw_ground: Variant = terrain_height_fn.call(world_foot.x, world_foot.z)
					if raw_ground is float or raw_ground is int:
						var ground_y: float = float(raw_ground)
						if is_finite(ground_y):
							var height_diff: float = clampf(ground_y - actor_y, -0.35, 0.35) * ground_ik_weight
							pos_y += height_diff * 0.55
							if height_diff > 0.02:
								knee_x -= height_diff * 1.15

			leg.rotation.x = _damp_f(leg.rotation.x, hip_x, k_pose)
			leg.position.y = _damp_f(leg.position.y, pos_y, k_pose)
			if knee != null and is_instance_valid(knee):
				knee.rotation.x = _damp_f(knee.rotation.x, knee_x, k_pose)

	# 3. Articulated opposite arm swing + elbow bend + gentle breath sway + emote expression
	for i: int in range(_arm_count):
		var arm: Node3D = _arms[i]
		if arm == null or not is_instance_valid(arm):
			continue
		var rest_rot: Vector3 = _read_rest_vec3(arm, META_REST_ROT, Vector3.ZERO)
		var side_sign: float = _arm_sides[i]
		var elbow: Node3D = _arm_elbows[i]
		var idle_ax: float = rest_rot.x + sin(_breath_phase + float(i) * 0.9) * 0.065
		var idle_ex: float = -0.14 + sin(_breath_phase + float(i) * 0.8 - 0.4) * 0.065
		var sw: float = sin(_gait_phase + (0.0 if side_sign > 0.0 else PI))
		var walk_ax: float = rest_rot.x + sw * 0.36
		var walk_ex: float = -0.22 - maxf(0.0, sw) * 0.32
		var arm_x: float = lerpf(idle_ax, walk_ax, _walk_blend)
		var elbow_x: float = lerpf(idle_ex, walk_ex, _walk_blend)
		if _glide_blend > 0.001:
			arm_x = lerpf(arm_x, rest_rot.x - 0.35, _glide_blend)
			elbow_x = lerpf(elbow_x, -0.25, _glide_blend)
		if emote_w > 0.0:
			var strike_mult: float = -0.6 if (_is_strike_emote and side_sign < 0.0) else 1.0
			arm_x = lerpf(arm_x, rest_rot.x + emote_arm_x * strike_mult, emote_w)
			elbow_x = lerpf(elbow_x, emote_elbow_x, emote_w)
		arm.rotation.x = _damp_f(arm.rotation.x, arm_x, k_soft)
		if elbow != null and is_instance_valid(elbow):
			elbow.rotation.x = _damp_f(elbow.rotation.x, elbow_x, k_soft)

	# 4. Wing flapping / gliding spread / gentle idle flutter (smooth continuous phase)
	if _wing_count > 0:
		var flap_speed: float = lerpf(3.4, 11.5, _walk_blend)
		var flap_amp: float = lerpf(0.13, 0.45, _walk_blend)
		if _fly_blend > 0.001:
			var fly_spd: float = lerpf(15.0, 7.5, _glide_blend)
			var fly_amp: float = lerpf(0.62, 0.28, _glide_blend)
			flap_speed = lerpf(flap_speed, fly_spd, _fly_blend)
			flap_amp = lerpf(flap_amp, fly_amp, _fly_blend)
		if water_blend > 0.001:
			flap_speed = lerpf(flap_speed, 5.2, water_blend)
			flap_amp = lerpf(flap_amp, 0.22, water_blend)
		flap_speed *= lerpf(1.0, emote_wing_boost, emote_w)
		_wing_phase = _wrap_phase(_wing_phase + dt * flap_speed)
		var pitch_amp: float = lerpf(0.055, 0.10, maxf(_walk_blend, _fly_blend))
		for i: int in range(_wing_count):
			var wing: Node3D = _wings[i]
			if wing == null or not is_instance_valid(wing):
				continue
			var rest_rot: Vector3 = _read_rest_vec3(wing, META_REST_ROT, Vector3.ZERO)
			if _wing_is_rigid[i]:
				wing.rotation.z = _damp_f(wing.rotation.z, rest_rot.z, k_pose)
				wing.rotation.x = _damp_f(wing.rotation.x, rest_rot.x, k_soft)
				continue
			var side_sign: float = _wing_sides[i]
			var target_wz: float = rest_rot.z + (emote_wing_lift * emote_w + sin(_wing_phase + float(i) * 0.25) * flap_amp) * side_sign
			var target_wx: float = rest_rot.x + cos(_wing_phase + float(i) * 0.5) * pitch_amp
			wing.rotation.z = _damp_f(wing.rotation.z, target_wz, k_pose)
			wing.rotation.x = _damp_f(wing.rotation.x, target_wx, k_soft)

	# 5. Continuous tail / flagellum wagging with subtle harmonic whip and pitch wave
	if _tail_count > 0:
		var wag_speed: float = lerpf(3.4, 13.5, maxf(_walk_blend, water_blend))
		wag_speed *= lerpf(1.0, emote_tail_boost, emote_w)
		_tail_phase = _wrap_phase(_tail_phase + dt * wag_speed)
		var wag_amp: float = lerpf(0.22, 0.30, _walk_blend)
		wag_amp = lerpf(wag_amp, 0.42, water_blend)
		wag_amp *= lerpf(1.0, 1.25, emote_w)
		var wag_pitch_amp: float = lerpf(0.055, 0.10, water_blend)
		for i: int in range(_tail_count):
			var tail: Node3D = _tails[i]
			if tail == null or not is_instance_valid(tail):
				continue
			var rest_rot: Vector3 = _read_rest_vec3(tail, META_REST_ROT, Vector3.ZERO)
			var tp: float = _tail_phase + float(i) * 0.85
			var whip: float = sin(tp) + 0.14 * sin(tp * 2.0 - 0.5)
			var target_ty: float = rest_rot.y + whip * wag_amp
			var target_tx: float = rest_rot.x + cos(tp * 0.5) * wag_pitch_amp
			tail.rotation.y = _damp_f(tail.rotation.y, target_ty, k_soft)
			tail.rotation.x = _damp_f(tail.rotation.x, target_tx, k_soft)

	# 6. Blend body transform with emote offsets (smoothly damped back to idle/locomotion)
	var final_scale: Vector3 = target_body_scale.lerp(emote_scale, emote_w)
	var final_rx: float = lerpf(target_body_rx, emote_rx, emote_w)
	var final_ry: float = lerpf(target_body_ry, emote_ry, emote_w)
	var final_rz: float = lerpf(target_body_rz, emote_rz, emote_w)
	var final_x: float = target_body_x * (1.0 - emote_w)
	var final_y: float = target_body_y + emote_y * emote_w
	var final_z: float = target_body_z + emote_z * emote_w

	_body_root.scale = _damp_v3(_body_root.scale, final_scale, k_pose, Vector3.ONE)
	_body_root.rotation.x = _damp_f(_body_root.rotation.x, final_rx, k_pose)
	_body_root.rotation.y = _damp_f(_body_root.rotation.y, final_ry, k_soft)
	_body_root.rotation.z = _damp_f(_body_root.rotation.z, final_rz, k_pose)
	_body_root.position.x = _damp_f(_body_root.position.x, final_x, k_soft)
	_body_root.position.y = _damp_f(_body_root.position.y, final_y, k_pose)
	_body_root.position.z = _damp_f(_body_root.position.z, final_z, k_pose)

	# 7. Mouth emote scaling (preserving original per-mouth scale & mirroring)
	if _mouth_count > 0:
		var mx_mult: float = lerpf(1.0, mouth_scale_mult.x, emote_w)
		var my_mult: float = lerpf(1.0, mouth_scale_mult.y, emote_w)
		var mz_mult: float = lerpf(1.0, mouth_scale_mult.z, emote_w)
		for i: int in range(_mouth_count):
			var mn: Node3D = _mouths[i]
			if mn == null or not is_instance_valid(mn):
				continue
			var base_ms: Vector3 = _mouth_base_scales[i]
			var target_ms: Vector3 = Vector3(base_ms.x * mx_mult, base_ms.y * my_mult, base_ms.z * mz_mult)
			mn.scale = _damp_v3(mn.scale, target_ms, k_pose, base_ms)
	_move_jaws(dt, emote_prog)

	# 8. Autonomous eye blinking with ~15% double-blink personality
	if _eye_count > 0:
		var blink_mult: float = 1.0
		if not is_finite(_blink_elapsed):
			_blink_elapsed = -1.0
		if not is_finite(_blink_cooldown):
			_blink_cooldown = randf_range(2.5, 5.5)
		if _blink_elapsed < 0.0:
			_blink_cooldown -= dt
			if _blink_cooldown <= 0.0:
				_blink_elapsed = 0.0
				if _is_second_blink:
					_blink_duration = randf_range(0.13, 0.16)
				else:
					_blink_duration = randf_range(0.14, 0.18)
					_blink_double_pending = randf() < 0.15
		if _blink_elapsed >= 0.0:
			_blink_elapsed += dt
			var u: float = clampf(_blink_elapsed / maxf(0.01, _finite_f(_blink_duration, 0.16)), 0.0, 1.0)
			var close_t: float = pow(maxf(0.0, sin(u * PI)), 0.72)
			blink_mult = lerpf(1.0, 0.10, close_t)
			if _blink_elapsed >= _blink_duration:
				_blink_elapsed = -1.0
				if _blink_double_pending:
					_blink_double_pending = false
					_is_second_blink = true
					_blink_cooldown = randf_range(0.08, 0.13)
				else:
					_is_second_blink = false
					_blink_cooldown = randf_range(2.5, 5.5)

		var eye_y_mult: float = _finite_f(blink_mult * lerpf(1.0, eye_emote_y_mult, emote_w), 1.0)
		for i: int in range(_eye_count):
			var en: Node3D = _eyes[i]
			if en == null or not is_instance_valid(en):
				continue
			var base_es: Vector3 = _eye_base_scales[i]
			en.scale = Vector3(base_es.x, base_es.y * eye_y_mult, base_es.z)


func _process_rigid(
	dt: float,
	t: float,
	k_pose: float,
	k_soft: float,
	safe_turn_rate: float,
	safe_vert_vel: float,
	emote_w: float,
	emote_rx: float,
	emote_ry: float,
	emote_rz: float,
	emote_y: float,
	emote_z: float
) -> void:
	var target_x: float = 0.0
	var target_y: float = 0.0
	var target_z: float = 0.0
	var target_rx: float = 0.0
	var target_ry: float = 0.0
	var target_rz: float = 0.0

	if _is_building:
		# Architectural structures remain strictly grounded, level, and rigid (no tilt/squash)
		if emote_w > 0.0:
			target_y = maxf(0.0, emote_y * 0.25) * emote_w
	elif _is_vehicle:
		var veh_cycle: float = lerpf(0.0, clampf(_smooth_speed * 2.2, 2.0, 12.0), _walk_blend)
		_gait_phase = _wrap_phase(_gait_phase + dt * veh_cycle)
		# Level idle pose; subtle rigid suspension rumble & roll only while moving
		if _walk_blend > 0.001:
			var rumble: float = absf(sin(_gait_phase))
			target_y = rumble * 0.012 * _walk_blend
			target_rx = 0.012 * _walk_blend
			target_rz = clampf(-safe_turn_rate * 0.10, -0.14, 0.14) * _walk_blend
		if _fly_blend > 0.001:
			target_rx = lerpf(target_rx, clampf(-safe_vert_vel * 0.03, -0.18, 0.18), _fly_blend)
		if emote_w > 0.0:
			target_y += maxf(0.0, emote_y * 0.45) * emote_w
			target_z += emote_z * 0.35 * emote_w
			target_rx = lerpf(target_rx, emote_rx * 0.35, emote_w)
			target_ry = lerpf(target_ry, emote_ry * 0.35, emote_w)
			target_rz = lerpf(target_rz, emote_rz * 0.35, emote_w)
	elif _is_spaceship:
		# Weightless vertical hover at idle with zero unwanted roll/pitch twist; bank/pitch on flight input
		target_y = sin(t * 1.4) * 0.03
		target_rx = clampf(-safe_vert_vel * 0.04, -0.25, 0.25) + 0.025 * _walk_blend
		target_rz = clampf(-safe_turn_rate * 0.25, -0.35, 0.35)
		if emote_w > 0.0:
			target_y += emote_y * 0.50 * emote_w
			target_z += emote_z * 0.40 * emote_w
			target_rx = lerpf(target_rx, emote_rx * 0.45, emote_w)
			target_ry = lerpf(target_ry, emote_ry * 0.45, emote_w)
			target_rz = lerpf(target_rz, emote_rz * 0.45, emote_w)

	_body_root.scale = _damp_v3(_body_root.scale, Vector3.ONE, k_pose, Vector3.ONE)
	_body_root.rotation.x = _damp_f(_body_root.rotation.x, target_rx, k_pose)
	_body_root.rotation.y = _damp_f(_body_root.rotation.y, target_ry, k_soft)
	_body_root.rotation.z = _damp_f(_body_root.rotation.z, target_rz, k_pose)
	_body_root.position.x = _damp_f(_body_root.position.x, target_x, k_soft)
	_body_root.position.y = _damp_f(_body_root.position.y, target_y, k_pose)
	_body_root.position.z = _damp_f(_body_root.position.z, target_z, k_soft)

	if _spine_body != null and is_instance_valid(_spine_body):
		_spine_body.scale = _damp_v3(_spine_body.scale, _spine_base_scale, k_soft, _spine_base_scale)

	# Roll true vehicle wheels smoothly around X axle; hold treads/sails/wings/tails strictly rigid at rest
	for i: int in range(_leg_count):
		var leg: Node3D = _legs[i]
		if leg == null or not is_instance_valid(leg):
			continue
		var rest_rot: Vector3 = _read_rest_vec3(leg, META_REST_ROT, Vector3.ZERO)
		var rest_pos: Vector3 = _read_rest_vec3(leg, META_REST_POS, leg.position)
		if _leg_is_wheel[i] and _is_vehicle:
			var w_radius: float = maxf(MIN_WHEEL_RADIUS, WHEEL_BASE_RADIUS * absf(_finite_f(leg.scale.y, 1.0)))
			_leg_wheel_phases[i] = _wrap_phase(_leg_wheel_phases[i] + dt * (_smooth_speed / w_radius))
			_roll_wheel(leg, _leg_wheel_phases[i], rest_rot.x)
		else:
			leg.rotation.x = _damp_f(leg.rotation.x, rest_rot.x, k_pose)
			leg.rotation.y = _damp_f(leg.rotation.y, rest_rot.y, k_pose)
			leg.rotation.z = _damp_f(leg.rotation.z, rest_rot.z, k_pose)
		leg.position.y = _damp_f(leg.position.y, rest_pos.y, k_pose)

	for i: int in range(_wing_count):
		var wing: Node3D = _wings[i]
		if wing == null or not is_instance_valid(wing):
			continue
		var rest_rot: Vector3 = _read_rest_vec3(wing, META_REST_ROT, Vector3.ZERO)
		wing.rotation.x = _damp_f(wing.rotation.x, rest_rot.x, k_pose)
		wing.rotation.y = _damp_f(wing.rotation.y, rest_rot.y, k_pose)
		wing.rotation.z = _damp_f(wing.rotation.z, rest_rot.z, k_pose)

	for i: int in range(_tail_count):
		var tail: Node3D = _tails[i]
		if tail == null or not is_instance_valid(tail):
			continue
		var rest_rot: Vector3 = _read_rest_vec3(tail, META_REST_ROT, Vector3.ZERO)
		tail.rotation.x = _damp_f(tail.rotation.x, rest_rot.x, k_soft)
		tail.rotation.y = _damp_f(tail.rotation.y, rest_rot.y, k_soft)
		tail.rotation.z = _damp_f(tail.rotation.z, rest_rot.z, k_soft)

	for i: int in range(_arm_count):
		var arm: Node3D = _arms[i]
		if arm == null or not is_instance_valid(arm):
			continue
		var rest_rot: Vector3 = _read_rest_vec3(arm, META_REST_ROT, Vector3.ZERO)
		arm.rotation.x = _damp_f(arm.rotation.x, rest_rot.x, k_soft)
		var elbow: Node3D = _arm_elbows[i]
		if elbow != null and is_instance_valid(elbow):
			elbow.rotation.x = _damp_f(elbow.rotation.x, 0.0, k_soft)


## Turns the wheel on its axle, so that the mudguard stays where it is.
func _roll_wheel(leg: Node3D, phase: float, rest: float) -> void:
	var axle: Node3D = leg.get_node_or_null("VehWheelAxle") as Node3D
	if axle != null:
		axle.rotation.x = _finite_f(phase, 0.0)
	else:
		leg.rotation.x = _finite_f(rest + phase, rest)
