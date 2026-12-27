extends Node

const POOL_PATH: String = "user://pollen_pool.json"
const POLLEN_PREFIX: String = "GLOOP1-"

const MAX_CODE_LENGTH: int = 32768
const MAX_DECODED_BYTES: int = 24576
const MAX_POOL_FILE_BYTES: int = 524288
const MAX_USER_ENTRIES: int = 256
const MAX_SPINE_NODES: int = 12
const MAX_PARTS: int = 32
const MAX_PART_SCAN: int = 128
const MAX_TAGS: int = 8
const MAX_TAG_LENGTH: int = 24
const MAX_CREATOR_LENGTH: int = 32
const MAX_NAME_LENGTH: int = 40
const MAX_PART_ID_LENGTH: int = 64

const MIN_SPINE_RADIUS: float = 0.14
const MAX_SPINE_RADIUS: float = 1.35
const MIN_PART_SCALE: float = 0.35
const MAX_PART_SCALE: float = 2.5
const MIN_SPINE_T: float = -0.2
const MAX_SPINE_T: float = 1.2
const MIN_EMBED: float = 0.0
const MAX_EMBED: float = 0.25

const SPINE_POS_MIN: Vector3 = Vector3(-3.0, -1.0, -3.5)
const SPINE_POS_MAX: Vector3 = Vector3(3.0, 4.5, 3.5)
const PART_POS_MIN: Vector3 = Vector3(-4.0, -1.5, -4.5)
const PART_POS_MAX: Vector3 = Vector3(4.0, 5.5, 4.5)

const ALLOWED_MODES: Array[String] = ["cell", "creature", "outfit", "vehicle", "building", "spaceship"]
const ALLOWED_DIETS: Array[String] = ["herbivore", "carnivore", "omnivore"]

var _entries: Array[Dictionary] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_rebuild_pool()


func _rebuild_pool() -> void:
	_entries.clear()
	var seeds: Array[Dictionary] = _build_seeded_entries()
	for entry: Dictionary in seeds:
		_upsert_entry(entry)
	_load_user_pool()


func _load_user_pool() -> void:
	if not FileAccess.file_exists(POOL_PATH):
		return
	var file: FileAccess = FileAccess.open(POOL_PATH, FileAccess.READ)
	if file == null:
		return
	var file_len: int = int(file.get_length())
	if file_len <= 0 or file_len > MAX_POOL_FILE_BYTES:
		file.close()
		return
	var text: String = file.get_as_text()
	file.close()
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK:
		return
	var parsed: Variant = parser.data
	if not (parsed is Array):
		return
	var raw_arr: Array = parsed
	var loaded_count: int = 0
	for item_var: Variant in raw_arr:
		if loaded_count >= MAX_USER_ENTRIES:
			break
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var raw_dna_var: Variant = item.get("dna", null)
		if not (raw_dna_var is Dictionary):
			continue
		var raw_dna: Dictionary = raw_dna_var
		if not _has_valid_dna_schema(raw_dna):
			continue
		var mode_hint: String = _sanitize_mode(item.get("mode", raw_dna.get("mode", "creature")), "creature")
		var clean_dna: Dictionary = _sanitize_pollen_dna(raw_dna, mode_hint)
		var stats: Dictionary = CreatureDNA.compute_stats(clean_dna)
		var creator: String = _sanitize_label(item.get("creator", "@Du"), "@Du", MAX_CREATOR_LENGTH)
		var sp_name: String = _sanitize_label(item.get("species_name", clean_dna.get("name", "Gloopito")), "Gloopito", MAX_NAME_LENGTH)
		clean_dna["name"] = sp_name
		var mode: String = _sanitize_mode(clean_dna.get("mode", mode_hint), mode_hint)
		clean_dna["mode"] = mode
		var diet: String = _sanitize_diet(stats.get("diet", "omnivore"), "omnivore")
		var raw_code: String = str(item.get("code", "")).strip_edges()
		var code: String = raw_code
		if code.is_empty() or not code.begins_with(POLLEN_PREFIX) or code.length() > MAX_CODE_LENGTH or decode_pollen(code).is_empty():
			code = encode_pollen(clean_dna, creator, sp_name)
		var tags_out: Array[String] = _sanitize_tags(item.get("tags", []), mode, diet)
		var entry: Dictionary = {
			"code": code,
			"creator": creator,
			"species_name": sp_name,
			"mode": mode,
			"diet": diet,
			"dna": clean_dna,
			"tags": tags_out,
			"is_community": bool(item.get("is_community", false)) if typeof(item.get("is_community", false)) == TYPE_BOOL else false,
			"is_player": bool(item.get("is_player", false)) if typeof(item.get("is_player", false)) == TYPE_BOOL else false,
			"is_imported": bool(item.get("is_imported", false)) if typeof(item.get("is_imported", false)) == TYPE_BOOL else false,
		}
		_upsert_entry(entry)
		loaded_count += 1


func _save_user_pool() -> bool:
	var user_items: Array[Dictionary] = []
	for e: Dictionary in _entries:
		if bool(e.get("is_player", false)) or bool(e.get("is_imported", false)):
			var e_dna_var: Variant = e.get("dna", {})
			var e_dna: Dictionary = (e_dna_var as Dictionary).duplicate(true) if e_dna_var is Dictionary else {}
			user_items.append({
				"code": str(e.get("code", "")),
				"creator": str(e.get("creator", "@Du")),
				"species_name": str(e.get("species_name", "Gloopito")),
				"mode": str(e.get("mode", "creature")),
				"diet": str(e.get("diet", "omnivore")),
				"dna": e_dna,
				"tags": _to_plain_array(e.get("tags", [])),
				"is_community": bool(e.get("is_community", false)),
				"is_player": bool(e.get("is_player", false)),
				"is_imported": bool(e.get("is_imported", false)),
			})
	var dir_path: String = POOL_PATH.get_base_dir()
	if not dir_path.is_empty():
		var dir_err: Error = DirAccess.make_dir_recursive_absolute(dir_path)
		if dir_err != OK and dir_err != ERR_ALREADY_EXISTS:
			push_warning("PollenManager: failed creating directory %s (%d)" % [dir_path, dir_err])
	var file: FileAccess = FileAccess.open(POOL_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("PollenManager: cannot open %s for writing" % POOL_PATH)
		return false
	file.store_string(JSON.stringify(user_items, "\t"))
	file.flush()
	file.close()
	return true


func encode_pollen(dna: Dictionary, creator: String = "@Du", species_name: String = "") -> String:
	var mode_hint: String = _sanitize_mode(dna.get("mode", "creature"), "creature")
	var clean_dna: Dictionary = _sanitize_pollen_dna(dna, mode_hint)
	var clean_creator: String = _sanitize_label(creator, "@Du", MAX_CREATOR_LENGTH)
	var dna_name: String = _sanitize_label(clean_dna.get("name", "Gloopito"), "Gloopito", MAX_NAME_LENGTH)
	var clean_species: String = _sanitize_label(species_name, dna_name, MAX_NAME_LENGTH)
	clean_dna["name"] = clean_species
	var mode: String = _sanitize_mode(clean_dna.get("mode", mode_hint), mode_hint)
	clean_dna["mode"] = mode
	var stats: Dictionary = CreatureDNA.compute_stats(clean_dna)
	var diet: String = _sanitize_diet(stats.get("diet", "omnivore"), "omnivore")
	var payload: Dictionary = {
		"v": 1,
		"creator": clean_creator,
		"species_name": clean_species,
		"mode": mode,
		"diet": diet,
		"dna": clean_dna,
	}
	var json_str: String = JSON.stringify(payload)
	var utf8_bytes: PackedByteArray = json_str.to_utf8_buffer()
	if utf8_bytes.is_empty() or utf8_bytes.size() > MAX_DECODED_BYTES:
		return ""
	var b64: String = Marshalls.raw_to_base64(utf8_bytes)
	var result: String = POLLEN_PREFIX + b64
	if result.length() > MAX_CODE_LENGTH:
		return ""
	return result


func decode_pollen(code: String) -> Dictionary:
	if code.length() > MAX_CODE_LENGTH + 256:
		return {}
	var trimmed: String = code.strip_edges()
	if trimmed.is_empty() or trimmed.length() > MAX_CODE_LENGTH:
		return {}
	if not trimmed.begins_with(POLLEN_PREFIX):
		return {}
	var b64: String = _strip_b64_whitespace(trimmed.substr(POLLEN_PREFIX.length()))
	if not _is_valid_base64(b64):
		return {}
	var raw_bytes: PackedByteArray = Marshalls.base64_to_raw(b64)
	if raw_bytes.is_empty() or raw_bytes.size() > MAX_DECODED_BYTES:
		return {}
	if raw_bytes.find(0) != -1:
		return {}
	var json_str: String = raw_bytes.get_string_from_utf8()
	if json_str.is_empty():
		return {}
	var parser: JSON = JSON.new()
	if parser.parse(json_str) != OK:
		return {}
	var parsed: Variant = parser.data
	if not (parsed is Dictionary):
		return {}
	var payload: Dictionary = parsed
	if not payload.has("v"):
		return {}
	var ver_var: Variant = payload.get("v", null)
	if not _is_number(ver_var):
		return {}
	var ver_f: float = float(ver_var)
	if not is_finite(ver_f) or ver_f != 1.0:
		return {}
	var raw_dna_var: Variant = payload.get("dna", null)
	if not (raw_dna_var is Dictionary):
		return {}
	var raw_dna: Dictionary = raw_dna_var
	if not _has_valid_dna_schema(raw_dna):
		return {}
	var dna_mode_raw: Variant = raw_dna.get("mode", "")
	if raw_dna.has("mode"):
		if not (dna_mode_raw is String):
			return {}
		var dm_str: String = (dna_mode_raw as String).strip_edges().to_lower()
		if not dm_str.is_empty() and not ALLOWED_MODES.has(dm_str):
			return {}
	var top_mode_raw: Variant = payload.get("mode", "")
	if payload.has("mode"):
		if not (top_mode_raw is String):
			return {}
		var tm_str: String = (top_mode_raw as String).strip_edges().to_lower()
		if not tm_str.is_empty() and not ALLOWED_MODES.has(tm_str):
			return {}
	var resolved_mode: String = _sanitize_mode(
		top_mode_raw if (top_mode_raw is String and not (top_mode_raw as String).strip_edges().is_empty()) else dna_mode_raw,
		"creature"
	)
	var clean_dna: Dictionary = _sanitize_pollen_dna(raw_dna, resolved_mode)
	var creator: String = _sanitize_label(payload.get("creator", "@Fremd"), "@Fremd", MAX_CREATOR_LENGTH)
	var dna_name: String = _sanitize_label(clean_dna.get("name", "Gloopito"), "Gloopito", MAX_NAME_LENGTH)
	var sp_name: String = _sanitize_label(payload.get("species_name", dna_name), dna_name, MAX_NAME_LENGTH)
	clean_dna["name"] = sp_name
	clean_dna["mode"] = resolved_mode
	var stats: Dictionary = CreatureDNA.compute_stats(clean_dna)
	var diet: String = _sanitize_diet(stats.get("diet", "omnivore"), "omnivore")
	var tags: Array[String] = _sanitize_tags(payload.get("tags", []), resolved_mode, diet)
	return {
		"creator": creator,
		"species_name": sp_name,
		"mode": resolved_mode,
		"diet": diet,
		"dna": clean_dna,
		"tags": _to_plain_array(tags),
	}


func publish_local_pollen(dna: Dictionary, creator: String = "@Du", species_name: String = "") -> String:
	var clean_creator: String = _sanitize_label(creator, "@Du", MAX_CREATOR_LENGTH)
	var mode_hint: String = _sanitize_mode(dna.get("mode", "creature"), "creature")
	var clean_dna: Dictionary = _sanitize_pollen_dna(dna, mode_hint)
	var dna_name: String = _sanitize_label(clean_dna.get("name", "Gloopito"), "Gloopito", MAX_NAME_LENGTH)
	var clean_species: String = _sanitize_label(species_name, dna_name, MAX_NAME_LENGTH)
	clean_dna["name"] = clean_species
	var mode: String = _sanitize_mode(clean_dna.get("mode", mode_hint), mode_hint)
	clean_dna["mode"] = mode
	var stats: Dictionary = CreatureDNA.compute_stats(clean_dna)
	var diet: String = _sanitize_diet(stats.get("diet", "omnivore"), "omnivore")
	var code: String = encode_pollen(clean_dna, clean_creator, clean_species)
	if code.is_empty():
		return ""
	var entry: Dictionary = {
		"code": code,
		"creator": clean_creator,
		"species_name": clean_species,
		"mode": mode,
		"diet": diet,
		"dna": clean_dna,
		"tags": _to_plain_array(_sanitize_tags([], mode, diet)),
		"is_community": false,
		"is_player": true,
		"is_imported": false,
	}
	_upsert_entry(entry)
	_save_user_pool()
	return code


func import_pollen_code(code: String) -> Dictionary:
	var decoded: Dictionary = decode_pollen(code)
	if decoded.is_empty():
		return {}
	var clean_dna_var: Variant = decoded.get("dna", null)
	if not (clean_dna_var is Dictionary):
		return {}
	var clean_dna: Dictionary = (clean_dna_var as Dictionary).duplicate(true)
	var creator: String = _sanitize_label(decoded.get("creator", "@Fremd"), "@Fremd", MAX_CREATOR_LENGTH)
	var sp_name: String = _sanitize_label(decoded.get("species_name", "Gloopito"), "Gloopito", MAX_NAME_LENGTH)
	var mode: String = _sanitize_mode(decoded.get("mode", clean_dna.get("mode", "creature")), "creature")
	var diet: String = _sanitize_diet(decoded.get("diet", "omnivore"), "omnivore")
	var canonical_code: String = encode_pollen(clean_dna, creator, sp_name)
	if canonical_code.is_empty():
		return {}
	var entry: Dictionary = {
		"code": canonical_code,
		"creator": creator,
		"species_name": sp_name,
		"mode": mode,
		"diet": diet,
		"dna": clean_dna,
		"tags": _to_plain_array(decoded.get("tags", [])),
		"is_community": true,
		"is_player": false,
		"is_imported": true,
	}
	_upsert_entry(entry)
	_save_user_pool()
	return entry.duplicate(true)


func get_pollen_entries(mode: String = "", include_player: bool = true) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var filter_mode: String = mode.strip_edges().to_lower()
	for e: Dictionary in _entries:
		if not include_player and bool(e.get("is_player", false)):
			continue
		if not filter_mode.is_empty() and str(e.get("mode", "")).to_lower() != filter_mode:
			continue
		result.append(e.duplicate(true))
	return result


func pick_random_rival(mode: String, rng: RandomNumberGenerator = null) -> Dictionary:
	var candidates: Array[Dictionary] = get_pollen_entries(mode, true)
	if candidates.is_empty() and mode != "creature":
		candidates = get_pollen_entries("creature", true)
	if candidates.is_empty():
		candidates = get_pollen_entries("", true)
	if candidates.is_empty():
		var fallback_dna: Dictionary = CreatureDNA.generate_random_species(42, "creature")
		return {
			"creator": "@Nova",
			"species_name": str(fallback_dna.get("name", "Glubling")),
			"diet": "omnivore",
			"dna": fallback_dna,
			"is_community": true,
		}
	var picker: RandomNumberGenerator = rng if rng != null else _rng
	var idx: int = picker.randi_range(0, candidates.size() - 1)
	var chosen: Dictionary = candidates[idx]
	var chosen_dna_var: Variant = chosen.get("dna", {})
	var chosen_dna: Dictionary = (chosen_dna_var as Dictionary).duplicate(true) if chosen_dna_var is Dictionary else {}
	return {
		"code": str(chosen.get("code", "")),
		"creator": str(chosen.get("creator", "@Nova")),
		"species_name": str(chosen.get("species_name", "Gloopito")),
		"mode": str(chosen.get("mode", mode)),
		"diet": str(chosen.get("diet", "omnivore")),
		"dna": chosen_dna,
		"tags": _to_plain_array(chosen.get("tags", [])),
		"is_community": bool(chosen.get("is_community", true)),
		"is_player": bool(chosen.get("is_player", false)),
	}


func _upsert_entry(entry: Dictionary) -> void:
	var key_species: String = str(entry.get("species_name", "")).to_lower()
	var key_creator: String = str(entry.get("creator", "")).to_lower()
	for i: int in range(_entries.size()):
		var existing: Dictionary = _entries[i]
		if str(existing.get("species_name", "")).to_lower() == key_species and str(existing.get("creator", "")).to_lower() == key_creator:
			_entries[i] = entry.duplicate(true)
			return
	_entries.append(entry.duplicate(true))


func _sanitize_tags(raw_tags: Variant, mode: String, diet: String) -> Array[String]:
	var out: Array[String] = []
	if raw_tags is Array:
		var arr: Array = raw_tags
		for t: Variant in arr:
			if out.size() >= MAX_TAGS:
				break
			if not (t is String):
				continue
			var s: String = _sanitize_label(t, "", MAX_TAG_LENGTH)
			if not s.is_empty() and not out.has(s):
				out.append(s)
	if out.is_empty():
		out.append(mode)
		out.append(diet)
	return out


func _to_plain_array(src: Variant) -> Array:
	var out: Array = []
	if src is Array:
		var arr: Array = src
		for item: Variant in arr:
			out.append(str(item))
	return out


func _strip_b64_whitespace(raw_b64: String) -> String:
	return raw_b64.replace(" ", "").replace("\t", "").replace("\r", "").replace("\n", "")


func _is_valid_base64(b64: String) -> bool:
	var b64_len: int = b64.length()
	if b64_len < 4 or (b64_len % 4) != 0:
		return false
	var pad_count: int = 0
	var seen_pad: bool = false
	for i: int in range(b64_len):
		var c: int = b64.unicode_at(i)
		if c == 61: # '='
			seen_pad = true
			pad_count += 1
			if pad_count > 2:
				return false
			continue
		if seen_pad:
			return false
		var is_upper: bool = c >= 65 and c <= 90
		var is_lower: bool = c >= 97 and c <= 122
		var is_digit: bool = c >= 48 and c <= 57
		var is_sym: bool = c == 43 or c == 47 # '+' or '/'
		if not (is_upper or is_lower or is_digit or is_sym):
			return false
	return true


func _is_number(v: Variant) -> bool:
	var t: int = typeof(v)
	return t == TYPE_INT or t == TYPE_FLOAT


func _safe_float(v: Variant, fallback: float) -> float:
	if _is_number(v):
		var f: float = float(v)
		if is_finite(f):
			return f
	return fallback


func _safe_int(v: Variant, fallback: int) -> int:
	if _is_number(v):
		var f: float = float(v)
		if is_finite(f):
			return int(clampf(f, -2147483648.0, 2147483647.0))
	return fallback


func _safe_vec3(v: Variant, fallback: Vector3) -> Vector3:
	if v is Vector3:
		var vec: Vector3 = v
		if is_finite(vec.x) and is_finite(vec.y) and is_finite(vec.z):
			return vec
		return fallback
	if v is Array:
		var arr: Array = v
		if arr.size() >= 3 and _is_number(arr[0]) and _is_number(arr[1]) and _is_number(arr[2]):
			var fx: float = float(arr[0])
			var fy: float = float(arr[1])
			var fz: float = float(arr[2])
			if is_finite(fx) and is_finite(fy) and is_finite(fz):
				return Vector3(fx, fy, fz)
	return fallback


func _clamp_vec3(v: Vector3, min_v: Vector3, max_v: Vector3) -> Vector3:
	return Vector3(
		clampf(v.x, min_v.x, max_v.x),
		clampf(v.y, min_v.y, max_v.y),
		clampf(v.z, min_v.z, max_v.z)
	)


func _wrap_rot(r: Vector3) -> Vector3:
	return Vector3(
		wrapf(r.x, -PI, PI),
		wrapf(r.y, -PI, PI),
		wrapf(r.z, -PI, PI)
	)


func _is_valid_hex_color(s: String) -> bool:
	var hex_len: int = s.length()
	if not s.begins_with("#") or (hex_len != 4 and hex_len != 7 and hex_len != 9):
		return false
	for i: int in range(1, hex_len):
		var c: int = s.unicode_at(i)
		var is_digit: bool = c >= 48 and c <= 57
		var is_upper: bool = c >= 65 and c <= 70
		var is_lower: bool = c >= 97 and c <= 102
		if not (is_digit or is_upper or is_lower):
			return false
	return true


func _safe_color_hex(raw_col: Variant, fallback_hex: String) -> String:
	if raw_col is Color:
		var col: Color = raw_col
		var cr: float = clampf(col.r, 0.0, 1.0) if is_finite(col.r) else 0.5
		var cg: float = clampf(col.g, 0.0, 1.0) if is_finite(col.g) else 0.5
		var cb: float = clampf(col.b, 0.0, 1.0) if is_finite(col.b) else 0.5
		return "#" + Color(cr, cg, cb, 1.0).to_html(false)
	if raw_col is String:
		var s: String = (raw_col as String).strip_edges()
		if _is_valid_hex_color(s):
			var parsed_col: Color = Color.html(s)
			var pr: float = clampf(parsed_col.r, 0.0, 1.0)
			var pg: float = clampf(parsed_col.g, 0.0, 1.0)
			var pb: float = clampf(parsed_col.b, 0.0, 1.0)
			return "#" + Color(pr, pg, pb, 1.0).to_html(false)
		return fallback_hex
	if raw_col is Array:
		var arr: Array = raw_col
		if arr.size() >= 3 and _is_number(arr[0]) and _is_number(arr[1]) and _is_number(arr[2]):
			var ar: float = float(arr[0])
			var ag: float = float(arr[1])
			var ab: float = float(arr[2])
			if is_finite(ar) and is_finite(ag) and is_finite(ab):
				return "#" + Color(clampf(ar, 0.0, 1.0), clampf(ag, 0.0, 1.0), clampf(ab, 0.0, 1.0), 1.0).to_html(false)
		return fallback_hex
	if raw_col is Dictionary:
		var d: Dictionary = raw_col
		if d.has("r") and d.has("g") and d.has("b"):
			var rv: Variant = d.get("r", null)
			var gv: Variant = d.get("g", null)
			var bv: Variant = d.get("b", null)
			if _is_number(rv) and _is_number(gv) and _is_number(bv):
				var dr: float = float(rv)
				var dg: float = float(gv)
				var db: float = float(bv)
				if is_finite(dr) and is_finite(dg) and is_finite(db):
					return "#" + Color(clampf(dr, 0.0, 1.0), clampf(dg, 0.0, 1.0), clampf(db, 0.0, 1.0), 1.0).to_html(false)
	return fallback_hex


func _sanitize_label(raw: Variant, fallback: String, max_len: int) -> String:
	if not (raw is String):
		return fallback
	var s: String = raw as String
	var filtered: String = ""
	var count: int = s.length()
	var scan_limit: int = mini(count, max_len * 4)
	for i: int in range(scan_limit):
		var c: int = s.unicode_at(i)
		if c < 32 or c == 127:
			continue
		filtered += s[i]
	var cleaned: String = filtered.strip_edges()
	if cleaned.length() > max_len:
		cleaned = cleaned.substr(0, max_len).strip_edges()
	if cleaned.is_empty():
		return fallback
	return cleaned


func _sanitize_mode(raw: Variant, fallback: String = "creature") -> String:
	if raw is String:
		var m: String = (raw as String).strip_edges().to_lower()
		if ALLOWED_MODES.has(m):
			return m
	return fallback if ALLOWED_MODES.has(fallback) else "creature"


func _sanitize_diet(raw: Variant, fallback: String = "omnivore") -> String:
	if raw is String:
		var d: String = (raw as String).strip_edges().to_lower()
		if ALLOWED_DIETS.has(d):
			return d
	return fallback if ALLOWED_DIETS.has(fallback) else "omnivore"


func _is_safe_part_id(pid: String) -> bool:
	if pid.is_empty() or pid.length() > MAX_PART_ID_LENGTH:
		return false
	return not PartCatalog.get_part(pid).is_empty()


func _has_valid_dna_schema(raw_dna: Dictionary) -> bool:
	if raw_dna.is_empty():
		return false
	var has_core: bool = raw_dna.has("spine_nodes") or raw_dna.has("parts") or raw_dna.has("colors")
	if not has_core:
		return false
	if raw_dna.has("spine_nodes") and not (raw_dna.get("spine_nodes", null) is Array):
		return false
	if raw_dna.has("parts") and not (raw_dna.get("parts", null) is Array):
		return false
	if raw_dna.has("colors") and not (raw_dna.get("colors", null) is Dictionary):
		return false
	return true


func _sanitize_pollen_dna(raw_dna: Dictionary, fallback_mode: String = "creature") -> Dictionary:
	var mode: String = _sanitize_mode(raw_dna.get("mode", fallback_mode), fallback_mode)
	var name_str: String = _sanitize_label(raw_dna.get("name", "Gloopito"), "Gloopito", MAX_NAME_LENGTH)
	var default_y: float = 0.0 if mode == "cell" else 0.8

	var spine_out: Array[Dictionary] = []
	var spine_in: Variant = raw_dna.get("spine_nodes", [])
	if spine_in is Array:
		var s_arr: Array = spine_in
		var s_limit: int = mini(s_arr.size(), MAX_SPINE_NODES)
		for i: int in range(s_limit):
			var item: Variant = s_arr[i]
			if not (item is Dictionary):
				continue
			var d: Dictionary = item
			var pos_raw: Vector3 = _safe_vec3(d.get("pos", null), Vector3(0.0, default_y, 0.0))
			var pos_clamped: Vector3 = _clamp_vec3(pos_raw, SPINE_POS_MIN, SPINE_POS_MAX)
			var rad: float = clampf(_safe_float(d.get("radius", 0.45), 0.45), MIN_SPINE_RADIUS, MAX_SPINE_RADIUS)
			spine_out.append({
				"pos": [pos_clamped.x, pos_clamped.y, pos_clamped.z],
				"radius": rad,
			})
	if spine_out.size() < 2:
		spine_out = [
			{"pos": [0.0, default_y, 0.6], "radius": 0.42},
			{"pos": [0.0, default_y, -0.6], "radius": 0.42},
		]

	var parts_out: Array[Dictionary] = []
	var parts_in: Variant = raw_dna.get("parts", [])
	if parts_in is Array:
		var p_arr: Array = parts_in
		var scan_limit: int = mini(p_arr.size(), MAX_PART_SCAN)
		for i: int in range(scan_limit):
			if parts_out.size() >= MAX_PARTS:
				break
			var p_item: Variant = p_arr[i]
			if not (p_item is Dictionary):
				continue
			var pd: Dictionary = p_item
			var pid_raw: Variant = pd.get("id", null)
			if not (pid_raw is String):
				continue
			var pid: String = (pid_raw as String).strip_edges()
			if not _is_safe_part_id(pid):
				continue
			var pos_p: Vector3 = _clamp_vec3(_safe_vec3(pd.get("pos", null), Vector3(0.0, default_y, 0.0)), PART_POS_MIN, PART_POS_MAX)
			var rot_p: Vector3 = _wrap_rot(_safe_vec3(pd.get("rot", null), Vector3.ZERO))
			var scale_p: float = clampf(_safe_float(pd.get("scale", 1.0), 1.0), MIN_PART_SCALE, MAX_PART_SCALE)
			var mirrored_val: Variant = pd.get("mirrored", false)
			var mirrored_p: bool = (mirrored_val as bool) if typeof(mirrored_val) == TYPE_BOOL else false
			var part_entry: Dictionary = {
				"id": pid,
				"pos": [pos_p.x, pos_p.y, pos_p.z],
				"rot": [rot_p.x, rot_p.y, rot_p.z],
				"scale": scale_p,
				"mirrored": mirrored_p,
			}
			if pd.has("color"):
				var pcol_hex: String = _safe_color_hex(pd.get("color", ""), "")
				if not pcol_hex.is_empty():
					part_entry["color"] = pcol_hex
			if pd.has("spine_t"):
				var st_raw: Variant = pd.get("spine_t", null)
				if _is_number(st_raw) and is_finite(float(st_raw)):
					part_entry["spine_t"] = clampf(float(st_raw), MIN_SPINE_T, MAX_SPINE_T)
			if pd.has("local_dir"):
				var ld_raw: Vector3 = _safe_vec3(pd.get("local_dir", null), Vector3.ZERO)
				if ld_raw.length_squared() > 0.0001:
					var ld_norm: Vector3 = ld_raw.normalized()
					if is_finite(ld_norm.x) and is_finite(ld_norm.y) and is_finite(ld_norm.z):
						part_entry["local_dir"] = [ld_norm.x, ld_norm.y, ld_norm.z]
			if pd.has("offset"):
				var off: Vector3 = _clamp_vec3(_safe_vec3(pd.get("offset", null), Vector3.ZERO), Vector3.ONE * -10.0, Vector3.ONE * 10.0)
				part_entry["offset"] = [off.x, off.y, off.z]
			if pd.has("embed"):
				var emb_raw: Variant = pd.get("embed", null)
				if _is_number(emb_raw) and is_finite(float(emb_raw)):
					part_entry["embed"] = clampf(float(emb_raw), MIN_EMBED, MAX_EMBED)
			parts_out.append(part_entry)

	var cols_in: Variant = raw_dna.get("colors", {})
	var cols: Dictionary = cols_in if cols_in is Dictionary else {}
	var colors_out: Dictionary = {
		"base": _safe_color_hex(cols.get("base", "#2ed9b8"), "#2ed9b8"),
		"coat": _safe_color_hex(cols.get("coat", "#f77f54"), "#f77f54"),
		"detail": _safe_color_hex(cols.get("detail", "#ffe680"), "#ffe680"),
		"pattern": clampi(_safe_int(cols.get("pattern", 1), 1), 0, CreatureDNA.PATTERNS.size() - 1),
	}

	return {
		"mode": mode,
		"name": name_str,
		"spine_nodes": spine_out,
		"parts": parts_out,
		"colors": colors_out,
	}


func _make_seed(creator: String, species_name: String, mode: String, spine: Array, parts: Array, colors: Dictionary, tags: Array) -> Dictionary:
	var clean_mode: String = _sanitize_mode(mode, "creature")
	var clean_creator: String = _sanitize_label(creator, "@Nova", MAX_CREATOR_LENGTH)
	var clean_name: String = _sanitize_label(species_name, "Gloopito", MAX_NAME_LENGTH)
	var dna: Dictionary = _sanitize_pollen_dna({
		"mode": clean_mode,
		"name": clean_name,
		"spine_nodes": spine,
		"parts": parts,
		"colors": colors,
	}, clean_mode)
	var stats: Dictionary = CreatureDNA.compute_stats(dna)
	var diet: String = _sanitize_diet(stats.get("diet", "omnivore"), "omnivore")
	var code: String = encode_pollen(dna, clean_creator, clean_name)
	var clean_tags: Array[String] = _sanitize_tags(tags, clean_mode, diet)
	return {
		"code": code,
		"creator": clean_creator,
		"species_name": clean_name,
		"mode": clean_mode,
		"diet": diet,
		"dna": dna,
		"tags": _to_plain_array(clean_tags),
		"is_community": true,
		"is_player": false,
		"is_imported": false,
	}


func _build_seeded_entries() -> Array[Dictionary]:
	var list: Array[Dictionary] = []

	# === CELL (6) ===
	list.append(_make_seed(
		"@Nova", "Nova-Gleiter", "cell",
		[
			{"pos": [0.0, 0.0, 0.72], "radius": 0.40},
			{"pos": [0.0, 0.0, 0.16], "radius": 0.52},
			{"pos": [0.0, 0.0, -0.48], "radius": 0.34},
		],
		[
			{"id": "cell_filter_mouth", "pos": [0.0, 0.0, 1.02], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "cell_bulb_eye", "pos": [0.24, 0.28, 0.54], "rot": [0.0, 0.25, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "cell_biolum_lure", "pos": [0.0, 0.40, 0.35], "rot": [-0.3, 0.0, 0.0], "scale": 0.95, "mirrored": false},
			{"id": "cell_flagellum", "pos": [0.0, 0.0, -0.88], "rot": [0.0, 0.0, 0.0], "scale": 1.1, "mirrored": false},
		],
		{"base": "#38d9a9", "coat": "#1971c2", "detail": "#ffe066", "pattern": 1},
		["cell", "herbivore", "leuchtend"]
	))

	list.append(_make_seed(
		"@TideWalker", "Gezeiten-Zelle", "cell",
		[
			{"pos": [0.0, 0.0, 0.68], "radius": 0.44},
			{"pos": [0.0, 0.0, 0.10], "radius": 0.56},
			{"pos": [0.0, 0.0, -0.52], "radius": 0.38},
		],
		[
			{"id": "cell_siphon", "pos": [0.0, 0.0, 1.05], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": false},
			{"id": "cell_eyespot", "pos": [0.26, 0.32, 0.46], "rot": [0.0, 0.2, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "cell_fin", "pos": [0.46, 0.0, 0.14], "rot": [0.0, 0.2, -0.2], "scale": 1.0, "mirrored": true},
			{"id": "cell_cilia", "pos": [0.36, 0.0, -0.35], "rot": [0.0, 0.0, -0.4], "scale": 0.95, "mirrored": true},
		],
		{"base": "#4dabf7", "coat": "#0b7285", "detail": "#c5f6fa", "pattern": 2},
		["cell", "herbivore", "schwimmer"]
	))

	list.append(_make_seed(
		"@BloopMaster", "Bloop-Beißer", "cell",
		[
			{"pos": [0.0, 0.0, 0.70], "radius": 0.46},
			{"pos": [0.0, 0.0, 0.18], "radius": 0.58},
			{"pos": [0.0, 0.0, -0.45], "radius": 0.36},
		],
		[
			{"id": "cell_jaw_mouth", "pos": [0.0, 0.0, 1.06], "rot": [0.0, 0.0, 0.0], "scale": 1.08, "mirrored": false},
			{"id": "cell_bulb_eye", "pos": [0.28, 0.32, 0.52], "rot": [0.0, 0.3, 0.0], "scale": 1.05, "mirrored": true},
			{"id": "cell_spike", "pos": [0.46, 0.0, 0.18], "rot": [0.0, 0.0, -1.2], "scale": 0.95, "mirrored": true},
			{"id": "cell_jet", "pos": [0.0, 0.0, -0.88], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
		],
		{"base": "#ff6b6b", "coat": "#9e2a2b", "detail": "#ffd166", "pattern": 3},
		["cell", "carnivore", "schnell"]
	))

	list.append(_make_seed(
		"@CoralFin", "Korallen-Flosse", "cell",
		[
			{"pos": [0.0, 0.0, 0.65], "radius": 0.38},
			{"pos": [0.0, 0.0, 0.12], "radius": 0.54},
			{"pos": [0.0, 0.0, -0.42], "radius": 0.40},
		],
		[
			{"id": "cell_proboscis", "pos": [0.0, 0.0, 0.98], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "cell_bulb_eye", "pos": [0.24, 0.30, 0.48], "rot": [0.0, 0.25, 0.0], "scale": 0.95, "mirrored": true},
			{"id": "cell_armor_shell", "pos": [0.0, 0.36, 0.08], "rot": [0.0, 0.0, 0.0], "scale": 0.92, "mirrored": false},
			{"id": "cell_fin", "pos": [0.44, 0.0, -0.05], "rot": [0.0, 0.15, 0.0], "scale": 1.05, "mirrored": true},
			{"id": "cell_flagellum", "pos": [0.0, 0.0, -0.86], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": false},
		],
		{"base": "#ff922b", "coat": "#e8590c", "detail": "#fff4e6", "pattern": 1},
		["cell", "omnivore", "gepanzert"]
	))

	list.append(_make_seed(
		"@VoltaCell", "Volta-Blitz", "cell",
		[
			{"pos": [0.0, 0.0, 0.75], "radius": 0.38},
			{"pos": [0.0, 0.0, 0.15], "radius": 0.50},
			{"pos": [0.0, 0.0, -0.48], "radius": 0.32},
		],
		[
			{"id": "cell_pincer_mouth", "pos": [0.0, 0.0, 1.06], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "cell_eyespot", "pos": [0.25, 0.28, 0.52], "rot": [0.0, 0.2, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "cell_electric", "pos": [0.40, 0.0, 0.16], "rot": [0.0, 0.0, -0.8], "scale": 1.0, "mirrored": true},
			{"id": "cell_jet", "pos": [0.0, 0.0, -0.90], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": false},
		],
		{"base": "#74c0fc", "coat": "#5f3dc4", "detail": "#ffec99", "pattern": 2},
		["cell", "carnivore", "elektro"]
	))

	list.append(_make_seed(
		"@TauSprosse", "Sporen-Gift", "cell",
		[
			{"pos": [0.0, 0.0, 0.64], "radius": 0.42},
			{"pos": [0.0, 0.0, 0.10], "radius": 0.52},
			{"pos": [0.0, 0.0, -0.46], "radius": 0.38},
		],
		[
			{"id": "cell_filter_mouth", "pos": [0.0, 0.0, 0.96], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "cell_bulb_eye", "pos": [0.24, 0.30, 0.42], "rot": [0.0, 0.2, 0.0], "scale": 0.95, "mirrored": true},
			{"id": "cell_poison", "pos": [0.40, 0.05, -0.25], "rot": [0.0, -0.4, -0.3], "scale": 0.95, "mirrored": true},
			{"id": "cell_cilia", "pos": [0.38, 0.0, 0.18], "rot": [0.0, 0.0, -0.3], "scale": 1.0, "mirrored": true},
		],
		{"base": "#69db7c", "coat": "#2b8a3e", "detail": "#e599f7", "pattern": 1},
		["cell", "herbivore", "giftig"]
	))

	# === CREATURE (8) ===
	list.append(_make_seed(
		"@Kora", "Kora-Läufer", "creature",
		[
			{"pos": [0.0, 1.02, 0.88], "radius": 0.36},
			{"pos": [0.0, 0.86, 0.28], "radius": 0.48},
			{"pos": [0.0, 0.80, -0.32], "radius": 0.42},
			{"pos": [0.0, 0.72, -0.92], "radius": 0.20},
		],
		[
			{"id": "mouth_songbird", "pos": [0.0, 1.02, 1.20], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "eye_stalk", "pos": [0.22, 1.26, 0.94], "rot": [0.0, 0.2, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "leg_runner", "pos": [0.34, 0.56, 0.24], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": true},
			{"id": "leg_runner", "pos": [0.32, 0.54, -0.40], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "detail_crest", "pos": [0.0, 1.38, 0.72], "rot": [-0.2, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "detail_feathers", "pos": [0.0, 0.86, -1.04], "rot": [0.25, 0.0, 0.0], "scale": 1.0, "mirrored": false},
		],
		{"base": "#38d9a9", "coat": "#f06595", "detail": "#ffe066", "pattern": 1},
		["creature", "herbivore", "schnell"]
	))

	list.append(_make_seed(
		"@MossFang", "Moos-Reißer", "creature",
		[
			{"pos": [0.0, 0.98, 0.90], "radius": 0.44},
			{"pos": [0.0, 0.84, 0.25], "radius": 0.56},
			{"pos": [0.0, 0.78, -0.38], "radius": 0.46},
			{"pos": [0.0, 0.68, -0.96], "radius": 0.24},
		],
		[
			{"id": "mouth_fang", "pos": [0.0, 0.94, 1.28], "rot": [0.0, 0.0, 0.0], "scale": 1.12, "mirrored": false},
			{"id": "eye_fierce", "pos": [0.26, 1.20, 1.02], "rot": [0.0, 0.22, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "arm_claw", "pos": [0.44, 0.86, 0.48], "rot": [0.1, 0.0, 0.0], "scale": 1.05, "mirrored": true},
			{"id": "leg_hoof", "pos": [0.38, 0.56, 0.16], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "leg_hoof", "pos": [0.36, 0.54, -0.46], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "detail_spike", "pos": [0.0, 1.32, 0.22], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": false},
		],
		{"base": "#51cf66", "coat": "#2b8a3e", "detail": "#ff922b", "pattern": 3},
		["creature", "carnivore", "jäger"]
	))

	list.append(_make_seed(
		"@SolarWing", "Sonnen-Schwinge", "creature",
		[
			{"pos": [0.0, 1.08, 0.84], "radius": 0.36},
			{"pos": [0.0, 0.92, 0.22], "radius": 0.48},
			{"pos": [0.0, 0.84, -0.38], "radius": 0.38},
			{"pos": [0.0, 0.74, -0.92], "radius": 0.20},
		],
		[
			{"id": "mouth_beak", "pos": [0.0, 1.06, 1.16], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "eye_tri", "pos": [0.22, 1.24, 0.94], "rot": [0.0, 0.25, 0.0], "scale": 0.95, "mirrored": true},
			{"id": "wing_feathered", "pos": [0.44, 1.06, 0.26], "rot": [0.0, 0.1, 0.0], "scale": 1.2, "mirrored": true},
			{"id": "leg_stubby", "pos": [0.30, 0.56, -0.05], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": true},
			{"id": "detail_biolum", "pos": [0.0, 1.28, -0.18], "rot": [0.0, 0.0, 0.0], "scale": 0.9, "mirrored": false},
		],
		{"base": "#ffd43b", "coat": "#f76707", "detail": "#fff9db", "pattern": 2},
		["creature", "herbivore", "flieger"]
	))

	list.append(_make_seed(
		"@SpikeRex", "Stachel-Rex", "creature",
		[
			{"pos": [0.0, 1.04, 0.95], "radius": 0.48},
			{"pos": [0.0, 0.88, 0.28], "radius": 0.60},
			{"pos": [0.0, 0.82, -0.40], "radius": 0.48},
			{"pos": [0.0, 0.72, -1.04], "radius": 0.26},
		],
		[
			{"id": "mouth_tusk", "pos": [0.0, 1.00, 1.38], "rot": [0.0, 0.0, 0.0], "scale": 1.15, "mirrored": false},
			{"id": "eye_fierce", "pos": [0.28, 1.28, 1.06], "rot": [0.0, 0.2, 0.0], "scale": 1.05, "mirrored": true},
			{"id": "leg_runner", "pos": [0.42, 0.58, -0.12], "rot": [0.0, 0.0, 0.0], "scale": 1.12, "mirrored": true},
			{"id": "arm_hammer", "pos": [0.44, 0.88, 0.52], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": true},
			{"id": "detail_horn", "pos": [0.22, 1.40, 0.88], "rot": [-0.35, 0.0, -0.2], "scale": 1.1, "mirrored": true},
			{"id": "detail_tailclub", "pos": [0.0, 0.78, -1.24], "rot": [0.0, 0.0, 0.0], "scale": 1.1, "mirrored": false},
		],
		{"base": "#ff6b6b", "coat": "#5c1a1b", "detail": "#ffd43b", "pattern": 3},
		["creature", "carnivore", "alpha"]
	))

	list.append(_make_seed(
		"@GlintHopper", "Glanz-Hüpfer", "creature",
		[
			{"pos": [0.0, 0.96, 0.78], "radius": 0.36},
			{"pos": [0.0, 0.84, 0.18], "radius": 0.46},
			{"pos": [0.0, 0.76, -0.36], "radius": 0.38},
		],
		[
			{"id": "mouth_omni", "pos": [0.0, 0.94, 1.10], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "eye_compound", "pos": [0.24, 1.16, 0.86], "rot": [0.0, 0.25, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "leg_hopper", "pos": [0.36, 0.56, -0.05], "rot": [0.0, 0.0, 0.0], "scale": 1.12, "mirrored": true},
			{"id": "wing_insect", "pos": [0.34, 1.12, 0.24], "rot": [0.0, 0.15, 0.1], "scale": 1.05, "mirrored": true},
			{"id": "detail_frill", "pos": [0.0, 1.24, 0.60], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": false},
		],
		{"base": "#e599f7", "coat": "#5f3dc4", "detail": "#99e9f2", "pattern": 2},
		["creature", "omnivore", "springer"]
	))

	list.append(_make_seed(
		"@AmberClaw", "Bernstein-Zange", "creature",
		[
			{"pos": [0.0, 0.92, 0.84], "radius": 0.42},
			{"pos": [0.0, 0.82, 0.22], "radius": 0.54},
			{"pos": [0.0, 0.78, -0.38], "radius": 0.46},
		],
		[
			{"id": "mouth_mandible", "pos": [0.0, 0.90, 1.20], "rot": [0.0, 0.0, 0.0], "scale": 1.08, "mirrored": false},
			{"id": "eye_stalk", "pos": [0.26, 1.18, 0.92], "rot": [0.0, 0.28, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "arm_pincer", "pos": [0.46, 0.88, 0.48], "rot": [0.0, 0.1, 0.0], "scale": 1.1, "mirrored": true},
			{"id": "leg_insect", "pos": [0.40, 0.54, 0.12], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "leg_insect", "pos": [0.38, 0.52, -0.40], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "detail_shell", "pos": [0.0, 1.18, 0.06], "rot": [0.0, 0.0, 0.0], "scale": 1.1, "mirrored": false},
		],
		{"base": "#ffa94d", "coat": "#d9480f", "detail": "#fff3bf", "pattern": 1},
		["creature", "carnivore", "panzer"]
	))

	list.append(_make_seed(
		"@TideSinger", "Gezeiten-Sänger", "creature",
		[
			{"pos": [0.0, 0.94, 0.86], "radius": 0.38},
			{"pos": [0.0, 0.84, 0.26], "radius": 0.50},
			{"pos": [0.0, 0.78, -0.34], "radius": 0.42},
			{"pos": [0.0, 0.68, -0.88], "radius": 0.22},
		],
		[
			{"id": "mouth_duckbill", "pos": [0.0, 0.94, 1.18], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "eye_button", "pos": [0.22, 1.16, 0.96], "rot": [0.0, 0.22, 0.0], "scale": 1.05, "mirrored": true},
			{"id": "leg_webbed", "pos": [0.36, 0.52, 0.20], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "leg_webbed", "pos": [0.34, 0.50, -0.40], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "wing_fin", "pos": [0.40, 0.96, 0.14], "rot": [0.0, 0.1, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "arm_percussion", "pos": [0.38, 0.88, 0.52], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": true},
		],
		{"base": "#4dabf7", "coat": "#12b886", "detail": "#ffe066", "pattern": 1},
		["creature", "herbivore", "musikalisch"]
	))

	list.append(_make_seed(
		"@PebbleHorn", "Kiesel-Horn", "creature",
		[
			{"pos": [0.0, 0.96, 0.82], "radius": 0.42},
			{"pos": [0.0, 0.86, 0.20], "radius": 0.54},
			{"pos": [0.0, 0.80, -0.42], "radius": 0.44},
		],
		[
			{"id": "mouth_beak", "pos": [0.0, 0.92, 1.16], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": false},
			{"id": "eye_cyclops", "pos": [0.0, 1.24, 1.02], "rot": [0.0, 0.0, 0.0], "scale": 1.08, "mirrored": false},
			{"id": "leg_hoof", "pos": [0.38, 0.54, 0.22], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": true},
			{"id": "leg_hoof", "pos": [0.36, 0.52, -0.44], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": true},
			{"id": "detail_antler", "pos": [0.24, 1.32, 0.68], "rot": [-0.2, 0.0, -0.15], "scale": 1.05, "mirrored": true},
			{"id": "detail_spitter", "pos": [0.36, 1.06, -0.22], "rot": [0.0, -0.3, 0.0], "scale": 0.9, "mirrored": true},
		],
		{"base": "#8ce99a", "coat": "#495057", "detail": "#ffd8a8", "pattern": 0},
		["creature", "herbivore", "robust"]
	))

	# === OUTFIT (4) ===
	list.append(_make_seed(
		"@DrumChief", "Trommel-Häuptling", "outfit",
		[
			{"pos": [0.0, 0.96, 0.86], "radius": 0.40},
			{"pos": [0.0, 0.84, 0.26], "radius": 0.52},
			{"pos": [0.0, 0.78, -0.34], "radius": 0.46},
		],
		[
			{"id": "mouth_omni", "pos": [0.0, 0.94, 1.22], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "eye_button", "pos": [0.24, 1.16, 0.98], "rot": [0.0, 0.22, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "leg_stubby", "pos": [0.34, 0.56, 0.16], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "arm_percussion", "pos": [0.40, 0.92, 0.44], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "outfit_feather_crown", "pos": [0.0, 1.38, 0.80], "rot": [0.0, 0.0, 0.0], "scale": 1.1, "mirrored": false},
			{"id": "outfit_drum_belt", "pos": [0.0, 0.76, 0.08], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": false},
			{"id": "outfit_bead_necklace", "pos": [0.0, 1.08, 0.62], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
		],
		{"base": "#ff922b", "coat": "#c92a2a", "detail": "#ffd43b", "pattern": 1},
		["outfit", "omnivore", "sozial"]
	))

	list.append(_make_seed(
		"@FeatherScout", "Feder-Späher", "outfit",
		[
			{"pos": [0.0, 1.00, 0.84], "radius": 0.36},
			{"pos": [0.0, 0.86, 0.24], "radius": 0.48},
			{"pos": [0.0, 0.80, -0.34], "radius": 0.40},
		],
		[
			{"id": "mouth_beak", "pos": [0.0, 0.98, 1.16], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "eye_stalk", "pos": [0.22, 1.22, 0.92], "rot": [0.0, 0.22, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "leg_runner", "pos": [0.34, 0.56, 0.16], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "outfit_leaf_cape", "pos": [0.0, 1.14, 0.02], "rot": [0.1, 0.0, 0.0], "scale": 1.08, "mirrored": false},
			{"id": "outfit_totem_pack", "pos": [0.0, 1.08, -0.32], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "outfit_feather_crown", "pos": [0.0, 1.38, 0.78], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": false},
		],
		{"base": "#69db7c", "coat": "#087f5b", "detail": "#ffe066", "pattern": 2},
		["outfit", "herbivore", "sammler"]
	))

	list.append(_make_seed(
		"@TuskHunter", "Hauer-Jäger", "outfit",
		[
			{"pos": [0.0, 0.98, 0.88], "radius": 0.42},
			{"pos": [0.0, 0.86, 0.24], "radius": 0.54},
			{"pos": [0.0, 0.80, -0.36], "radius": 0.44},
		],
		[
			{"id": "mouth_tusk", "pos": [0.0, 0.94, 1.26], "rot": [0.0, 0.0, 0.0], "scale": 1.08, "mirrored": false},
			{"id": "eye_fierce", "pos": [0.26, 1.20, 1.00], "rot": [0.0, 0.22, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "leg_hoof", "pos": [0.38, 0.56, 0.16], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "outfit_war_helm", "pos": [0.0, 1.38, 0.80], "rot": [0.0, 0.0, 0.0], "scale": 1.08, "mirrored": false},
			{"id": "outfit_shoulderpads", "pos": [0.46, 0.98, 0.34], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": true},
			{"id": "outfit_war_shield", "pos": [0.0, 1.18, -0.22], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": false},
			{"id": "outfit_tribal_bracers", "pos": [0.42, 0.84, 0.48], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
		],
		{"base": "#f03e3e", "coat": "#343a40", "detail": "#fcc419", "pattern": 3},
		["outfit", "carnivore", "krieger"]
	))

	list.append(_make_seed(
		"@SunBard", "Sonnen-Barde", "outfit",
		[
			{"pos": [0.0, 0.96, 0.84], "radius": 0.38},
			{"pos": [0.0, 0.84, 0.22], "radius": 0.50},
			{"pos": [0.0, 0.78, -0.34], "radius": 0.42},
		],
		[
			{"id": "mouth_songbird", "pos": [0.0, 0.96, 1.16], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": false},
			{"id": "eye_tri", "pos": [0.22, 1.18, 0.94], "rot": [0.0, 0.22, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "leg_stubby", "pos": [0.34, 0.54, 0.14], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": true},
			{"id": "outfit_shaman_staff", "pos": [0.48, 1.06, 0.42], "rot": [0.0, 0.0, -0.15], "scale": 1.05, "mirrored": false},
			{"id": "outfit_horn_crown", "pos": [0.0, 1.38, 0.78], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": false},
			{"id": "outfit_bone_mask", "pos": [0.0, 1.04, 1.08], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": false},
		],
		{"base": "#4dabf7", "coat": "#7950f2", "detail": "#ffe066", "pattern": 2},
		["outfit", "omnivore", "schamane"]
	))

	return list
