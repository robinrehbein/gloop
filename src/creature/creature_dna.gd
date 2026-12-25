class_name CreatureDNA
extends RefCounted

const VALID_MODES: Array[String] = ["cell", "creature", "outfit", "vehicle", "building", "spaceship"]
const _ADDITIVE_STAT_KEYS: Array[String] = [
	"health",
	"speed",
	"glide",
	"bite",
	"strike",
	"charge",
	"spit",
	"sing",
	"dance",
	"charm",
	"pose",
	"economic_power",
]

const MAX_JSON_LENGTH: int = 131072
const MAX_NAME_LENGTH: int = 64
const MAX_PART_ID_LENGTH: int = 64
const MAX_SPINE_NODES: int = 12
const MAX_SPINE_SCAN: int = 64
const MAX_PARTS: int = 48
const MAX_PART_SCAN: int = 256
const MAX_STAT_VALUE: int = 1000000
const MAX_ROT_ABS: float = 100.0 * PI

const MIN_SPINE_RADIUS: float = 0.14
const MAX_SPINE_RADIUS: float = 1.35
const MIN_PART_SCALE: float = 0.35
const MAX_PART_SCALE: float = 2.5
const MIN_SPINE_T: float = -0.2
const MAX_SPINE_T: float = 1.2
const MIN_EMBED: float = 0.0
const MAX_EMBED: float = 0.25

const SPINE_POS_MIN: Vector3 = Vector3(-6.0, -3.0, -6.0)
const SPINE_POS_MAX: Vector3 = Vector3(6.0, 8.0, 6.0)
const PART_POS_MIN: Vector3 = Vector3(-8.0, -4.0, -8.0)
const PART_POS_MAX: Vector3 = Vector3(8.0, 10.0, 8.0)


static func sanitize(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var mode: String = _sanitize_mode(raw.get("mode", "creature"))
	out["mode"] = mode
	out["name"] = _sanitize_name(raw.get("name", "Gloopito"))
	var default_y: float = 0.0 if mode == "cell" else 0.8

	var spine_out: Array[Dictionary] = []
	var spine_in: Variant = raw.get("spine_nodes", [])
	if spine_in is Array:
		var spine_arr: Array = spine_in
		var spine_limit: int = mini(spine_arr.size(), MAX_SPINE_SCAN)
		for i: int in range(spine_limit):
			if spine_out.size() >= MAX_SPINE_NODES:
				break
			var item: Variant = spine_arr[i]
			if not (item is Dictionary):
				continue
			var d: Dictionary = item
			var pos_v: Vector3 = _clamp_vec3(_to_vec3_default(d.get("pos", null), Vector3(0.0, default_y, 0.0)), SPINE_POS_MIN, SPINE_POS_MAX)
			var rad: float = clampf(_safe_float(d.get("radius", 0.45), 0.45), MIN_SPINE_RADIUS, MAX_SPINE_RADIUS)
			spine_out.append({"pos": [pos_v.x, pos_v.y, pos_v.z], "radius": rad})
	if spine_out.size() < 2:
		spine_out = [
			{"pos": [0.0, default_y, 0.6], "radius": 0.42},
			{"pos": [0.0, default_y, -0.6], "radius": 0.42},
		]
	out["spine_nodes"] = spine_out

	var parts_out: Array[Dictionary] = []
	var parts_in: Variant = raw.get("parts", [])
	if parts_in is Array:
		var parts_arr: Array = parts_in
		var part_limit: int = mini(parts_arr.size(), MAX_PART_SCAN)
		for i: int in range(part_limit):
			if parts_out.size() >= MAX_PARTS:
				break
			var p_item: Variant = parts_arr[i]
			if not (p_item is Dictionary):
				continue
			var pd: Dictionary = p_item
			var pid_raw: Variant = pd.get("id", null)
			if typeof(pid_raw) != TYPE_STRING:
				continue
			var pid: String = (pid_raw as String).strip_edges()
			if pid.is_empty() or pid.length() > MAX_PART_ID_LENGTH or PartCatalog.get_part(pid).is_empty():
				continue
			var pos_p: Vector3 = _clamp_vec3(_to_vec3_default(pd.get("pos", null), Vector3(0.0, default_y, 0.0)), PART_POS_MIN, PART_POS_MAX)
			var rot_p: Vector3 = _wrap_rot(_to_vec3_default(pd.get("rot", null), Vector3.ZERO))
			var scale_p: float = clampf(_safe_float(pd.get("scale", 1.0), 1.0), MIN_PART_SCALE, MAX_PART_SCALE)
			var part_entry: Dictionary = {
				"id": pid,
				"pos": [pos_p.x, pos_p.y, pos_p.z],
				"rot": [rot_p.x, rot_p.y, rot_p.z],
				"scale": scale_p,
				"mirrored": _safe_bool(pd.get("mirrored", false), false),
			}
			var pcol_raw: Variant = pd.get("color", "")
			var pcol_hex: String = _to_hex_default(pcol_raw, "", false)
			if not pcol_hex.is_empty():
				part_entry["color"] = pcol_hex
			if pd.has("spine_t"):
				var st_raw: Variant = pd["spine_t"]
				if _is_finite_number(st_raw):
					part_entry["spine_t"] = clampf(float(st_raw), MIN_SPINE_T, MAX_SPINE_T)
			if pd.has("local_dir"):
				var ld: Vector3 = _to_vec3_default(pd["local_dir"], Vector3.ZERO)
				var len_sq: float = ld.length_squared()
				if is_finite(len_sq) and len_sq > 0.0001:
					var ld_norm: Vector3 = ld.normalized()
					if is_finite(ld_norm.x) and is_finite(ld_norm.y) and is_finite(ld_norm.z):
						part_entry["local_dir"] = [ld_norm.x, ld_norm.y, ld_norm.z]
			if pd.has("embed"):
				var emb_raw: Variant = pd["embed"]
				if _is_finite_number(emb_raw):
					part_entry["embed"] = clampf(float(emb_raw), MIN_EMBED, MAX_EMBED)
			parts_out.append(part_entry)
	out["parts"] = parts_out

	var cols_in: Variant = raw.get("colors", {})
	var cols: Dictionary = cols_in if cols_in is Dictionary else {}
	out["colors"] = {
		"base": _to_hex_default(cols.get("base", "#2ed9b8"), "#2ed9b8", true),
		"coat": _to_hex_default(cols.get("coat", "#f77f54"), "#f77f54", true),
		"detail": _to_hex_default(cols.get("detail", "#ffe680"), "#ffe680", true),
		"pattern": clampi(_safe_int(cols.get("pattern", 1), 1), 0, 3),
	}
	return out


static func serialize(dna: Dictionary) -> String:
	return JSON.stringify(sanitize(dna))


static func deserialize(json_str: String) -> Dictionary:
	if json_str.is_empty() or json_str.length() > MAX_JSON_LENGTH:
		return sanitize({})
	var parser: JSON = JSON.new()
	if parser.parse(json_str) != OK:
		return sanitize({})
	var parsed: Variant = parser.data
	if parsed is Dictionary:
		return sanitize(parsed as Dictionary)
	return sanitize({})


static func compute_stats(dna: Dictionary) -> Dictionary:
	var clean: Dictionary = sanitize(dna)
	var stats: Dictionary = {
		"dna_cost": 0,
		"diet": "omnivore",
		"health": 60,
		"speed": 2,
		"glide": 0,
		"bite": 1,
		"strike": 0,
		"charge": 0,
		"spit": 0,
		"sing": 1,
		"dance": 0,
		"charm": 0,
		"pose": 0,
		"combat_power": 1,
		"social_power": 1,
		"economic_power": 0,
		"leg_count": 0,
		"has_wings": false,
		"sense_radius": 14.0,
		"vision_tier": 0,
		"thorns_damage": 0,
		"jump_power": 1.0,
		"swim_speed": 1.0,
		"dash_cooldown_mult": 1.0,
	}

	var eye_score: float = 0.0
	var eye_tier: int = 0
	var thorns_damage: int = 0
	var jump_bonus: float = 0.0
	var swim_bonus: float = 0.0
	var dash_reduction: float = 0.0

	var diet_votes: Dictionary = {"herbivore": 0, "carnivore": 0, "omnivore": 0}
	var parts_raw: Variant = clean.get("parts", [])
	var parts: Array = parts_raw if parts_raw is Array else []
	for p_var: Variant in parts:
		if not (p_var is Dictionary):
			continue
		var p: Dictionary = p_var
		var pid: String = str(p.get("id", ""))
		if pid.is_empty():
			continue
		var info: Dictionary = PartCatalog.get_part(pid)
		if info.is_empty():
			continue
		var mult: int = 2 if _safe_bool(p.get("mirrored", false), false) and absf(_to_vec3(p.get("pos", [0.0, 0.0, 0.0])).x) > 0.04 else 1
		var part_cost: int = maxi(0, _safe_int(info.get("dna_cost", 10), 10))
		stats["dna_cost"] = clampi(int(stats["dna_cost"]) + part_cost, 0, MAX_STAT_VALUE)
		var cat: String = str(info.get("category", ""))
		var recipe: String = str(info.get("mesh_recipe", ""))
		if cat == "leg":
			stats["leg_count"] = clampi(int(stats["leg_count"]) + mult, 0, MAX_STAT_VALUE)
		elif cat == "wing":
			stats["has_wings"] = true

		# Eye / sense radius & vision tier
		if cat == "eye" or pid.contains("eye"):
			if pid == "cell_eyespot":
				eye_score += 0.6 * float(mult)
				eye_tier = maxi(eye_tier, 1)
			elif pid == "eye_button" or pid == "cell_bulb_eye":
				eye_score += 1.0 * float(mult)
				eye_tier = maxi(eye_tier, 2)
			elif pid == "eye_stalk" or pid == "eye_fierce":
				eye_score += 1.35 * float(mult)
				eye_tier = maxi(eye_tier, 3)
			elif pid == "eye_compound" or pid == "eye_tri":
				eye_score += 1.8 * float(mult)
				eye_tier = maxi(eye_tier, 4)
			elif pid == "eye_cyclops":
				eye_score += 2.2 * float(mult)
				eye_tier = maxi(eye_tier, 5)
			else:
				eye_score += 1.0 * float(mult)
				eye_tier = maxi(eye_tier, 2)

		# Thorns / reactive defense damage
		if pid == "cell_spike" or recipe == "spike" or pid == "detail_spike":
			thorns_damage += 5 * mult
		elif recipe == "horn" or pid == "detail_horn" or pid == "outfit_horn_crown":
			thorns_damage += 4 * mult
		elif recipe == "poison_gland" or pid == "cell_poison" or pid == "detail_spitter":
			thorns_damage += 6 * mult
		elif recipe == "electric_node" or pid == "cell_electric":
			thorns_damage += 8 * mult
		elif recipe == "tail_club" or pid == "detail_tailclub":
			thorns_damage += 5 * mult
		elif cat == "weapon" and not pid.contains("ship_") and not pid.contains("veh_"):
			thorns_damage += 4 * mult

		# Jump power
		if pid == "leg_hopper":
			jump_bonus += 0.30 * float(mult)
		elif pid == "leg_runner":
			jump_bonus += 0.14 * float(mult)
		elif pid == "leg_insect":
			jump_bonus += 0.12 * float(mult)
		elif cat == "wing":
			jump_bonus += 0.18 * float(mult)

		# Swim speed
		if pid == "cell_flagellum":
			swim_bonus += 0.24 * float(mult)
		elif pid == "cell_cilia":
			swim_bonus += 0.14 * float(mult)
		elif pid == "cell_jet":
			swim_bonus += 0.32 * float(mult)
		elif pid == "cell_fin" or pid == "wing_fin":
			swim_bonus += 0.20 * float(mult)
		elif pid == "leg_webbed":
			swim_bonus += 0.22 * float(mult)

		# Dash cooldown reduction
		if pid == "cell_jet":
			dash_reduction += 0.18 * float(mult)
		elif pid == "cell_flagellum":
			dash_reduction += 0.10 * float(mult)
		elif pid == "leg_runner":
			dash_reduction += 0.12 * float(mult)
		elif pid == "leg_hopper":
			dash_reduction += 0.14 * float(mult)

		var ps_raw: Variant = info.get("stats", {})
		if ps_raw is Dictionary:
			var ps: Dictionary = ps_raw
			for key_var: Variant in ps.keys():
				var key: String = str(key_var)
				if key == "diet":
					var d_raw: Variant = ps[key_var]
					if typeof(d_raw) == TYPE_STRING:
						var dname: String = (d_raw as String).strip_edges().to_lower()
						if diet_votes.has(dname):
							diet_votes[dname] = int(diet_votes[dname]) + 1
				elif _ADDITIVE_STAT_KEYS.has(key):
					var delta: int = _safe_int(ps[key_var], 0)
					var next_val: int = clampi(int(stats[key]) + delta, -MAX_STAT_VALUE, MAX_STAT_VALUE)
					stats[key] = next_val

	if int(diet_votes["omnivore"]) > 0 or (int(diet_votes["herbivore"]) > 0 and int(diet_votes["carnivore"]) > 0):
		stats["diet"] = "omnivore"
	elif int(diet_votes["carnivore"]) > 0:
		stats["diet"] = "carnivore"
	elif int(diet_votes["herbivore"]) > 0:
		stats["diet"] = "herbivore"
	else:
		stats["diet"] = "omnivore"

	stats["health"] = clampi(int(stats["health"]), 1, MAX_STAT_VALUE)
	stats["speed"] = clampi(int(stats["speed"]), 0, MAX_STAT_VALUE)
	for non_neg_key: String in ["glide", "bite", "strike", "charge", "spit", "sing", "dance", "charm", "pose", "economic_power"]:
		stats[non_neg_key] = clampi(int(stats[non_neg_key]), 0, MAX_STAT_VALUE)

	stats["combat_power"] = clampi(int(stats["bite"]) + int(stats["strike"]) + int(stats["charge"]) + int(stats["spit"]), 0, MAX_STAT_VALUE)
	stats["social_power"] = clampi(int(stats["sing"]) + int(stats["dance"]) + int(stats["charm"]) + int(stats["pose"]), 0, MAX_STAT_VALUE)
	stats["sense_radius"] = clampf(14.0 + eye_score * 5.0, 14.0, 44.0) if is_finite(eye_score) else 14.0
	stats["vision_tier"] = clampi(eye_tier, 0, 5)
	stats["thorns_damage"] = clampi(thorns_damage, 0, MAX_STAT_VALUE)
	stats["jump_power"] = clampf(1.0 + jump_bonus, 1.0, 1.85) if is_finite(jump_bonus) else 1.0
	stats["swim_speed"] = clampf(1.0 + swim_bonus, 1.0, 1.9) if is_finite(swim_bonus) else 1.0
	stats["dash_cooldown_mult"] = clampf(1.0 - dash_reduction, 0.55, 1.0) if is_finite(dash_reduction) else 1.0
	return stats


static func generate_random_species(seed_val: int, mode: String = "creature", diet_hint: String = "random") -> Dictionary:
	var clean_mode: String = _sanitize_mode(mode)
	var clean_diet: String = diet_hint.strip_edges().to_lower()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	var palette: Array[Array] = [
		["#38d9a9", "#1971c2", "#ffe066"],
		["#ff6b6b", "#845ef7", "#ffd43b"],
		["#ffa94d", "#d9480f", "#fff3bf"],
		["#74c0fc", "#2b8a3e", "#d8f5a2"],
		["#e599f7", "#5f3dc4", "#ffdeeb"],
		["#69db7c", "#087f5b", "#fff9db"],
		["#4dabf7", "#f06595", "#ffe066"],
		["#ff922b", "#20c997", "#fff4e6"],
	]
	var pal: Array = palette[rng.randi_range(0, palette.size() - 1)]

	if clean_mode == "cell":
		var mouth_id: String = "cell_filter_mouth"
		if clean_diet == "carnivore" or (clean_diet == "random" and rng.randf() < 0.45):
			mouth_id = "cell_jaw_mouth" if rng.randf() < 0.65 else "cell_pincer_mouth"
		elif clean_diet == "omnivore":
			mouth_id = "cell_proboscis"
		elif rng.randf() < 0.35:
			mouth_id = "cell_siphon"

		var tail_choices: Array[String] = ["cell_flagellum", "cell_jet", "cell_fin"]
		var tail_id: String = tail_choices[rng.randi_range(0, tail_choices.size() - 1)]
		var parts: Array[Dictionary] = [
			{"id": mouth_id, "pos": [0.0, 0.0, 0.98], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "cell_bulb_eye" if rng.randf() > 0.4 else "cell_eyespot", "pos": [0.26, 0.28, 0.46], "rot": [0.0, 0.25, 0.0], "scale": 1.0, "mirrored": true},
			{"id": tail_id, "pos": [0.0, 0.0, -0.95], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
		]
		if rng.randf() > 0.45:
			var weap_choices: Array[String] = ["cell_spike", "cell_poison", "cell_electric", "cell_cilia"]
			var weap_id: String = weap_choices[rng.randi_range(0, weap_choices.size() - 1)]
			parts.append({"id": weap_id, "pos": [0.42, 0.0, 0.16], "rot": [0.0, 0.0, -1.1], "scale": 0.9, "mirrored": true})
		return sanitize({
			"mode": "cell",
			"name": _random_name(rng),
			"spine_nodes": [
				{"pos": [0.0, 0.0, 0.68], "radius": rng.randf_range(0.35, 0.48)},
				{"pos": [0.0, 0.0, 0.15], "radius": rng.randf_range(0.45, 0.62)},
				{"pos": [0.0, 0.0, -0.45], "radius": rng.randf_range(0.32, 0.48)},
			],
			"parts": parts,
			"colors": {"base": pal[0], "coat": pal[1], "detail": pal[2], "pattern": rng.randi_range(0, 3)},
		})

	if clean_mode == "vehicle":
		var hull_choices: Array[String] = ["veh_hull_buggy", "veh_hull_speeder", "veh_hull_ship"]
		var wheel_choices: Array[String] = ["veh_wheels", "veh_treads", "veh_hover"]
		var top_choices: Array[String] = ["veh_turret", "veh_cannon_heavy", "veh_speaker", "veh_holo_projector", "veh_cargo"]
		return sanitize({
			"mode": "vehicle",
			"name": _random_name(rng) + "-Mobil",
			"spine_nodes": [
				{"pos": [0.0, 0.52, 0.72], "radius": 0.42},
				{"pos": [0.0, 0.52, -0.72], "radius": 0.46},
			],
			"parts": [
				{"id": hull_choices[rng.randi_range(0, hull_choices.size() - 1)], "pos": [0.0, 0.52, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 1.1, "mirrored": false},
				{"id": wheel_choices[rng.randi_range(0, wheel_choices.size() - 1)], "pos": [0.46, 0.24, 0.45], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
				{"id": wheel_choices[rng.randi_range(0, wheel_choices.size() - 1)], "pos": [0.46, 0.24, -0.45], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
				{"id": top_choices[rng.randi_range(0, top_choices.size() - 1)], "pos": [0.0, 0.88, 0.05], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			],
			"colors": {"base": pal[0], "coat": pal[1], "detail": pal[2], "pattern": rng.randi_range(0, 3)},
		})

	if clean_mode == "building":
		var b_choices: Array[String] = ["bld_dome", "bld_spire", "bld_arch", "bld_clock_tower", "bld_greenhouse", "bld_monolith"]
		var b_top: String = b_choices[rng.randi_range(0, b_choices.size() - 1)]
		return sanitize({
			"mode": "building",
			"name": _random_name(rng) + "-Halle",
			"spine_nodes": [
				{"pos": [0.0, 0.45, 0.0], "radius": 0.65},
				{"pos": [0.0, 1.35, 0.0], "radius": 0.48},
			],
			"parts": [
				{"id": "bld_dome", "pos": [0.0, 1.45, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
				{"id": b_top, "pos": [0.0, 1.85, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 0.9, "mirrored": false},
				{"id": "bld_solar_wing", "pos": [0.55, 0.95, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 0.9, "mirrored": true},
			],
			"colors": {"base": pal[0], "coat": pal[1], "detail": pal[2], "pattern": rng.randi_range(0, 3)},
		})

	if clean_mode == "spaceship":
		var sc_choices: Array[String] = ["ship_cockpit", "ship_hull_saucer", "ship_hull_needle"]
		var sw_choices: Array[String] = ["ship_wings", "ship_wings_ring"]
		var se_choices: Array[String] = ["ship_thruster", "ship_thruster_ion"]
		return sanitize({
			"mode": "spaceship",
			"name": "USS " + _random_name(rng),
			"spine_nodes": [
				{"pos": [0.0, 0.85, 0.85], "radius": 0.36},
				{"pos": [0.0, 0.85, 0.0], "radius": 0.52},
				{"pos": [0.0, 0.85, -0.82], "radius": 0.34},
			],
			"parts": [
				{"id": sc_choices[rng.randi_range(0, sc_choices.size() - 1)], "pos": [0.0, 1.05, 0.35], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
				{"id": sw_choices[rng.randi_range(0, sw_choices.size() - 1)], "pos": [0.48, 0.82, -0.08], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
				{"id": se_choices[rng.randi_range(0, se_choices.size() - 1)], "pos": [0.22, 0.82, -0.95], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": true},
				{"id": "ship_beam", "pos": [0.0, 0.42, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			],
			"colors": {"base": pal[0], "coat": pal[1], "detail": pal[2], "pattern": rng.randi_range(0, 3)},
		})

	# Creature / Outfit mode
	var m_choices: Array[String] = ["mouth_beak", "mouth_fang", "mouth_omni", "mouth_songbird", "mouth_tusk", "mouth_mandible", "mouth_duckbill"]
	var mouth: String = m_choices[rng.randi_range(0, m_choices.size() - 1)]
	if clean_diet == "carnivore":
		var cm: Array[String] = ["mouth_fang", "mouth_tusk", "mouth_mandible"]
		mouth = cm[rng.randi_range(0, cm.size() - 1)]
	elif clean_diet == "herbivore":
		var hm: Array[String] = ["mouth_beak", "mouth_songbird", "mouth_duckbill"]
		mouth = hm[rng.randi_range(0, hm.size() - 1)]

	var leg_choices: Array[String] = ["leg_stubby", "leg_runner", "leg_hopper", "leg_insect", "leg_hoof", "leg_webbed"]
	var leg_id: String = leg_choices[rng.randi_range(0, leg_choices.size() - 1)]
	var eye_choices: Array[String] = ["eye_button", "eye_stalk", "eye_tri", "eye_fierce", "eye_compound", "eye_cyclops"]
	var eye_id: String = eye_choices[rng.randi_range(0, eye_choices.size() - 1)]

	var c_parts: Array[Dictionary] = [
		{"id": mouth, "pos": [0.0, 0.96, 1.18], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
		{"id": eye_id, "pos": [0.22, 1.16, 0.92], "rot": [0.0, 0.22, 0.0], "scale": 1.0, "mirrored": eye_id != "eye_cyclops"},
		{"id": leg_id, "pos": [0.35, 0.56, 0.25], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
	]
	if rng.randf() > 0.35:
		c_parts.append({"id": leg_id, "pos": [0.34, 0.54, -0.42], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true})
	if rng.randf() > 0.5:
		var arm_choices: Array[String] = ["arm_grasper", "arm_claw", "arm_percussion", "arm_pincer", "arm_hammer"]
		c_parts.append({"id": arm_choices[rng.randi_range(0, arm_choices.size() - 1)], "pos": [0.36, 0.92, 0.42], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": true})
	if rng.randf() > 0.45:
		var det_choices: Array[String] = ["detail_horn", "detail_spike", "detail_crest", "wing_bat", "wing_feathered", "detail_antler", "detail_frill", "detail_shell"]
		var det_id: String = det_choices[rng.randi_range(0, det_choices.size() - 1)]
		c_parts.append({"id": det_id, "pos": [0.26, 1.22, 0.20], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": det_id != "detail_shell"})

	return sanitize({
		"mode": clean_mode,
		"name": _random_name(rng),
		"spine_nodes": [
			{"pos": [0.0, 0.98, 0.85], "radius": rng.randf_range(0.34, 0.46)},
			{"pos": [0.0, 0.84, 0.25], "radius": rng.randf_range(0.45, 0.58)},
			{"pos": [0.0, 0.78, -0.35], "radius": rng.randf_range(0.38, 0.50)},
			{"pos": [0.0, 0.68, -0.92], "radius": rng.randf_range(0.18, 0.30)},
		],
		"parts": c_parts,
		"colors": {"base": pal[0], "coat": pal[1], "detail": pal[2], "pattern": rng.randi_range(0, 3)},
	})


static func _random_name(rng: RandomNumberGenerator) -> String:
	var pre: Array[String] = ["Glub", "Zor", "Bip", "Krak", "Mimi", "Plop", "Tika", "Vex", "Snor", "Lumi", "Nori", "Fip"]
	var suf: Array[String] = ["ling", "don", "ix", "ar", "puf", "za", "oid", "nix", "mu", "rax", "elo", "kin"]
	return pre[rng.randi_range(0, pre.size() - 1)] + suf[rng.randi_range(0, suf.size() - 1)]


static func _to_vec3(v: Variant) -> Vector3:
	return _to_vec3_default(v, Vector3.ZERO)


static func _to_vec3_default(v: Variant, fallback: Vector3) -> Vector3:
	if v is Vector3:
		var vec: Vector3 = v as Vector3
		return Vector3(
			vec.x if is_finite(vec.x) else fallback.x,
			vec.y if is_finite(vec.y) else fallback.y,
			vec.z if is_finite(vec.z) else fallback.z
		)
	if v is Array:
		var arr: Array = v
		if arr.size() >= 3:
			return Vector3(
				_safe_float(arr[0], fallback.x),
				_safe_float(arr[1], fallback.y),
				_safe_float(arr[2], fallback.z)
			)
	return fallback


static func _clamp_vec3(v: Vector3, min_v: Vector3, max_v: Vector3) -> Vector3:
	return Vector3(
		clampf(v.x if is_finite(v.x) else 0.0, min_v.x, max_v.x),
		clampf(v.y if is_finite(v.y) else 0.0, min_v.y, max_v.y),
		clampf(v.z if is_finite(v.z) else 0.0, min_v.z, max_v.z)
	)


static func _wrap_rot(r: Vector3) -> Vector3:
	return Vector3(
		_wrap_angle(r.x),
		_wrap_angle(r.y),
		_wrap_angle(r.z)
	)


static func _wrap_angle(a: float) -> float:
	if not is_finite(a) or absf(a) > MAX_ROT_ABS:
		return 0.0
	if a >= -PI and a <= PI:
		return a
	return wrapf(a, -PI, PI)


static func _to_hex(c: Variant) -> String:
	return _to_hex_default(c, "#2ed9b8", true)


static func _to_hex_default(c: Variant, fallback: String, allow_short: bool) -> String:
	if c is Color:
		var col: Color = c as Color
		if is_finite(col.r) and is_finite(col.g) and is_finite(col.b):
			var safe_col: Color = Color(
				clampf(col.r, 0.0, 1.0),
				clampf(col.g, 0.0, 1.0),
				clampf(col.b, 0.0, 1.0),
				1.0
			)
			return "#" + safe_col.to_html(false)
		return fallback
	if typeof(c) != TYPE_STRING:
		return fallback
	var s: String = (c as String).strip_edges()
	if _is_valid_hex(s, allow_short):
		return s
	return fallback


static func _is_valid_hex(s: String, allow_short: bool) -> bool:
	if not s.begins_with("#"):
		return false
	var slen: int = s.length()
	var valid_len: bool = (slen == 7 or slen == 9) or (allow_short and (slen == 4 or slen == 5))
	if not valid_len:
		return false
	for i: int in range(1, slen):
		var code: int = s.unicode_at(i)
		var is_digit: bool = code >= 48 and code <= 57
		var is_upper: bool = code >= 65 and code <= 70
		var is_lower: bool = code >= 97 and code <= 102
		if not (is_digit or is_upper or is_lower):
			return false
	return true


static func _sanitize_mode(v: Variant) -> String:
	if typeof(v) == TYPE_STRING:
		var m: String = (v as String).strip_edges().to_lower()
		if VALID_MODES.has(m):
			return m
	return "creature"


static func _sanitize_name(v: Variant) -> String:
	if typeof(v) == TYPE_STRING:
		var s: String = (v as String).strip_edges()
		if s.length() > MAX_NAME_LENGTH:
			s = s.substr(0, MAX_NAME_LENGTH).strip_edges()
		if not s.is_empty():
			return s
	return "Gloopito"


static func _is_finite_number(v: Variant) -> bool:
	var vt: int = typeof(v)
	if vt == TYPE_INT:
		return true
	if vt == TYPE_FLOAT:
		return is_finite(v as float)
	return false


static func _safe_float(v: Variant, fallback: float) -> float:
	var vt: int = typeof(v)
	if vt == TYPE_FLOAT:
		var f: float = v as float
		return f if is_finite(f) else fallback
	if vt == TYPE_INT:
		return float(v as int)
	if vt == TYPE_STRING:
		var s: String = (v as String).strip_edges()
		if s.is_valid_float():
			var pf: float = s.to_float()
			if is_finite(pf):
				return pf
	return fallback


static func _safe_int(v: Variant, fallback: int) -> int:
	var vt: int = typeof(v)
	if vt == TYPE_INT:
		return v as int
	if vt == TYPE_FLOAT:
		var f: float = v as float
		if is_finite(f):
			return int(clampf(f, -1000000000.0, 1000000000.0))
		return fallback
	if vt == TYPE_STRING:
		var s: String = (v as String).strip_edges()
		if s.is_valid_int():
			return s.to_int()
	return fallback


static func _safe_bool(v: Variant, fallback: bool = false) -> bool:
	if typeof(v) == TYPE_BOOL:
		return v as bool
	return fallback
