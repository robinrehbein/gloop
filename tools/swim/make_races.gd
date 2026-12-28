extends SceneTree
## Writes courses and honest simulated races that the game and server must agree on.
## Run after changing SwimRules or cell swimming physics:
## godot --headless --path . -s res://tools/swim/make_races.gd

const OUT: String = "res://tests/data/swim_races.json"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var race_script: GDScript = load("res://src/stages/cell/swim_race.gd") as GDScript
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out_path: String = args[0] if args.size() > 0 else OUT
	var count: int = int(args[1]) if args.size() > 1 else 120

	var courses: Array = []
	for water: int in range(SwimRules.SHAPES.size()):
		var start: Vector3 = SwimRules.start_of(water)
		var g_list: Array = []
		for g: Vector2 in SwimRules.gates(water):
			g_list.append([snappedf(g.x, 0.0001), snappedf(g.y, 0.0001)])
		courses.append({
			"water": water,
			"start": [start.x, start.z],
			"gates": g_list,
		})

	var cam: Camera3D = Camera3D.new()
	cam.position = Vector3(0.0, 14.0, 0.0)
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	root.add_child(cam)
	var player: Node3D = Node3D.new()
	root.add_child(player)

	var styles: Array[Dictionary] = _build_styles()
	var races: Array = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 417
	var max_step_seen: float = 0.0
	var rejected: int = 0

	for i: int in range(count):
		var water: int = i % SwimRules.SHAPES.size()
		var style: Dictionary = styles[i % styles.size()]
		var level: int = 1 + (i / styles.size()) % CellEcology.LEVELS
		var sim: Dictionary = _simulate_race(race_script, cam, player, water, level, style, rng)
		var clean: Dictionary = SwimRules.clean_run(water, sim["time"], sim["track"])
		if clean.is_empty():
			rejected += 1
			push_error("Simulated race %d (%s, water %d) failed SwimRules.clean_run!" % [i, str(style["name"]), water])
			continue
		max_step_seen = maxf(max_step_seen, float(sim["max_step"]))
		races.append({
			"water": water,
			"style": style["name"],
			"level": level,
			"time": clean["time"],
			"track": clean["track"],
		})

	# Also include SwimRules.bot_run samples across all waters.
	for water: int in range(SwimRules.SHAPES.size()):
		for b_i: int in range(SwimRules.BOTS.size()):
			var bot: Dictionary = SwimRules.bot_run(water, SwimRules.BOTS[b_i], 5 + b_i)
			races.append({
				"water": water,
				"style": "bot_%d" % b_i,
				"level": 1,
				"time": bot["time"],
				"track": bot["track"],
			})

	player.queue_free()
	cam.queue_free()

	var payload: Dictionary = {
		"step": SwimRules.STEP,
		"min_time": SwimRules.MIN_TIME,
		"max_time": SwimRules.MAX_TIME,
		"gate": SwimRules.GATE,
		"max_leap": SwimRules.MAX_LEAP,
		"courses": courses,
		"races": races,
	}
	var dir: String = out_path.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(dir)
	var file: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(payload))
	file.close()
	print("Generated %d races (rejected=%d, max_step=%.2f tenths) -> %s" % [races.size(), rejected, max_step_seen, out_path])
	quit(0 if rejected == 0 else 1)


static func _cell_dna(part_ids: Array[String], mirrored: bool = false) -> Dictionary:
	var parts: Array = []
	for i: int in range(part_ids.size()):
		var x: float = 0.45 if mirrored else 0.0
		parts.append({"id": part_ids[i], "pos": [x, 0.0, -0.5], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": mirrored})
	return {
		"mode": "cell",
		"name": "Sim",
		"spine_nodes": [{"pos": [0.0, 0.0, 0.6], "radius": 0.4}, {"pos": [0.0, 0.0, -0.6], "radius": 0.4}],
		"parts": parts,
	}


static func _build_styles() -> Array[Dictionary]:
	# Different builds (bare, starter, mid, fast, maxed with all ur mutations) and driving styles.
	return [
		{"name": "bare_slow", "dna": _cell_dna([]), "ur": 1.0, "boost": 0.0, "wish": 0.78, "fps": 60.0, "jitter": 0.0, "way": true, "wobble": 0.25},
		{"name": "starter_calm", "dna": _cell_dna(["cell_flagellum"]), "ur": 1.0, "boost": 0.0, "wish": 0.92, "fps": 60.0, "jitter": 0.0, "way": true, "wobble": 0.15},
		{"name": "starter_boost", "dna": _cell_dna(["cell_flagellum"]), "ur": 1.0, "boost": 0.6, "wish": 1.0, "fps": 60.0, "jitter": 0.0, "way": true, "wobble": 0.10},
		{"name": "mid_direct_hurdles", "dna": _cell_dna(["cell_flagellum", "cell_fin", "cell_cilia"]), "ur": 1.0, "boost": 0.5, "wish": 1.0, "fps": 60.0, "jitter": 0.0, "way": false, "wobble": 0.05},
		{"name": "fast_30fps", "dna": _cell_dna(["cell_jet", "cell_flagellum", "cell_fin"], true), "ur": 1.14, "boost": 0.8, "wish": 1.0, "fps": 30.0, "jitter": 0.0, "way": true, "wobble": 0.08},
		{"name": "fast_edge_graze", "dna": _cell_dna(["cell_jet", "cell_fin"]), "ur": 1.14, "boost": 1.0, "wish": 1.0, "fps": 60.0, "jitter": 0.0, "way": false, "wobble": 0.0, "offset": 2.4},
		{"name": "fast_jitter_dt", "dna": _cell_dna(["cell_jet", "cell_flagellum", "cell_cilia"], true), "ur": 1.22, "boost": 1.0, "wish": 1.0, "fps": 45.0, "jitter": 0.015, "way": true, "wobble": 0.12},
		{"name": "max_all_parts_boost", "dna": _cell_dna(["cell_jet", "cell_flagellum", "cell_fin", "cell_cilia", "cell_siphon"], true), "ur": 1.22, "boost": 1.0, "wish": 1.0, "fps": 60.0, "jitter": 0.0, "way": true, "wobble": 0.04},
		{"name": "max_all_parts_20fps", "dna": _cell_dna(["cell_jet", "cell_flagellum", "cell_fin", "cell_cilia", "cell_siphon"], true), "ur": 1.22, "boost": 1.0, "wish": 1.0, "fps": 20.0, "jitter": 0.0, "way": true, "wobble": 0.02},
		{"name": "max_two_jets_boost", "dna": _cell_dna(["cell_jet", "cell_jet", "cell_flagellum", "cell_fin"], true), "ur": 1.22, "boost": 1.0, "wish": 1.0, "fps": 60.0, "jitter": 0.0, "way": true, "wobble": 0.0},
		{"name": "slow_pause_glide", "dna": _cell_dna(["cell_cilia"]), "ur": 1.0, "boost": 0.25, "wish": 0.85, "fps": 30.0, "jitter": 0.005, "way": true, "wobble": 0.35, "pause": true},
		{"name": "wide_turns_boost", "dna": _cell_dna(["cell_jet", "cell_flagellum"]), "ur": 1.22, "boost": 0.9, "wish": 1.0, "fps": 60.0, "jitter": 0.008, "way": true, "wobble": 0.45},
	]


func _simulate_race(race_script: GDScript, cam: Camera3D, player: Node3D, water: int, level: int, style: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var stretch: float = CellEcology.reach(level)
	var stats: Dictionary = CreatureDNA.compute_stats(style["dna"])
	var speed_stat: float = float(stats.get("speed", 6))
	var swim_mult: float = clampf(float(stats.get("swim_speed", 1.0)), 1.0, 1.9) * clampf(float(style["ur"]), 1.0, 2.0)
	var dash_cd_mult: float = clampf(float(stats.get("dash_cooldown_mult", 1.0)), 0.55, 1.0)
	var max_spd: float = (5.0 + speed_stat * 0.22) * swim_mult * stretch

	var race: Node3D = race_script.new() as Node3D
	root.add_child(race)
	var empty_others: Array[Dictionary] = []
	race.call("begin", cam, player, water, stretch, empty_others)

	var base_dt: float = 1.0 / float(style["fps"])
	while not bool(race.call("may_swim")):
		race.call("run", 0.05)

	var gates: PackedVector2Array = SwimRules.gates(water)
	var use_way: bool = bool(style["way"])
	var way: PackedVector2Array = SwimRules.way(water)
	var w_idx: int = 1
	var last_next: int = 0
	var vel: Vector3 = Vector3.ZERO
	var boost_cd: float = 0.0
	var stroke: float = rng.randf() * TAU
	var phase_wobble: float = rng.randf() * TAU
	var offset_mag: float = float(style.get("offset", 0.0))
	var gate_offset: Vector2 = Vector2.from_angle(rng.randf() * TAU) * offset_mag
	var steps: int = 0

	while str(race.get("phase")) == "swim" and steps < 10000:
		steps += 1
		var jitter: float = float(style["jitter"])
		var delta: float = clampf(base_dt + (rng.randf_range(-jitter, jitter) if jitter > 0.0 else 0.0), 0.008, 0.055)
		boost_cd = maxf(0.0, boost_cd - delta)

		var pos_c: Vector2 = Vector2(player.position.x - SwimRules.start_of(water).x, player.position.z - SwimRules.start_of(water).z) / stretch
		var next_gate: int = int(race.get("_next"))
		if next_gate != last_next:
			last_next = next_gate
			gate_offset = Vector2.from_angle(rng.randf() * TAU) * offset_mag
		var aim: Vector2 = gates[mini(next_gate, gates.size() - 1)] + gate_offset
		if use_way:
			while w_idx < way.size() - 1 and pos_c.distance_to(way[w_idx]) < 2.2:
				w_idx += 1
			# Never skip ahead past the unpassed gate in SwimRace.
			var gate_pos: Vector2 = gates[mini(next_gate, gates.size() - 1)]
			aim = way[mini(w_idx, way.size() - 1)]
			if pos_c.distance_to(gate_pos) < pos_c.distance_to(aim) or way[mini(w_idx, way.size() - 1)] == gate_pos:
				aim = gate_pos
		var dir2: Vector2 = (aim - pos_c).normalized()
		var secs: float = float(race.get("seconds"))
		var wobble: float = float(style["wobble"]) * sin(secs * 2.3 + phase_wobble)
		dir2 = dir2.rotated(wobble)
		var wish_len: float = float(style["wish"])
		if bool(style.get("pause", false)) and fmod(secs, 3.0) > 2.55:
			wish_len = 0.0
		var wish: Vector3 = Vector3(dir2.x, 0.0, dir2.y) * wish_len

		# Exact _boost() and _update_player() physics from cell_stage.gd during a race.
		if boost_cd <= 0.0 and wish_len > 0.5 and float(style["boost"]) > 0.0:
			var aligned: float = Vector3(sin(player.rotation.y), 0.0, cos(player.rotation.y)).dot(wish.normalized())
			if aligned > 0.7 and (float(style["boost"]) >= 0.99 or rng.randf() < float(style["boost"]) * delta * 6.0):
				boost_cd = 2.4 * dash_cd_mult
				var fwd: Vector3 = Vector3(sin(player.rotation.y), 0.0, cos(player.rotation.y))
				vel += fwd * (11.5 * swim_mult * stretch)

		if wish.length() > 0.05:
			stroke += delta * lerpf(5.0, 9.0, minf(1.0, wish.length()))
			var push: float = 1.0 + 0.14 * sin(stroke)
			var desired_vel: Vector3 = wish.limit_length(1.0) * max_spd * push
			var vel_norm: Vector3 = vel.normalized() if vel.length_squared() > 0.000001 else Vector3.ZERO
			var against: float = 0.5 - 0.5 * vel_norm.dot(wish.normalized())
			vel = vel.lerp(desired_vel, 1.0 - exp(-delta * lerpf(5.5, 9.5, against)))
			var target_yaw: float = atan2(wish.x, wish.z)
			player.rotation.y = lerp_angle(player.rotation.y, target_yaw, 1.0 - exp(-delta * 11.0))
		else:
			vel = vel.lerp(Vector3.ZERO, 1.0 - exp(-delta * 1.7))

		vel = vel.limit_length(max_spd * 3.2)
		player.position += vel * delta
		vel *= float(race.call("run", delta))

	var track: Array = race.get("track") as Array
	var max_step: float = 0.0
	for k: int in range(2, track.size(), 2):
		var dx: float = float(track[k] - track[k - 2])
		var dz: float = float(track[k + 1] - track[k - 1])
		max_step = maxf(max_step, sqrt(dx * dx + dz * dz))

	var out: Dictionary = {"time": int(race.get("time")), "track": track.duplicate(), "max_step": max_step}
	race.queue_free()
	return out
