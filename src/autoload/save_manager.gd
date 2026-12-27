extends Node

const SAVE_DIR: String = "user://saves"
const MAX_TIMELINE_EVENTS: int = 30
const ALLOWED_CONTROL_MODES: Array[String] = ["drag", "joystick"]
const ALLOWED_ORIENTATION_MODES: Array[String] = ["adaptive_landscape", "auto_rotate", "portrait"]
const ALLOWED_DIETS: Array[String] = ["herbivore", "carnivore"]
const ALLOWED_DIFFICULTIES: Array[String] = ["easy", "normal", "hard"]
const MIN_DNA_RADIUS: float = 0.14
const MAX_DNA_RADIUS: float = 1.35
const MIN_DNA_SCALE: float = 0.35
const MAX_DNA_SCALE: float = 2.5
const MAX_IDLE_ELAPSED_SEC: int = 86400
const MAX_SLOT_ID: int = 99
const MAX_SAVE_VERSION: int = 1000
const MAX_SAVE_FILE_BYTES: int = 16 * 1024 * 1024
const MAX_STAGE_PROGRESS: float = 1000000.0
const MAX_RUN_ELAPSED_SEC: float = 86400.0 * 365.0
const MAX_VEC3_ABS: float = 1000.0
const MAX_NAME_LEN: int = 128
const MAX_EVENT_LEN: int = 512
const DEFAULT_PLAYER_HANDLE: String = "@Spieler"
const MAX_PLAYER_HANDLE_LEN: int = 24
const MAX_PLAYER_ID_LEN: int = 64
const MAX_SERVER_URL_LEN: int = 256
const MAX_LIST_ITEMS: int = 512
const MAX_DNA_SPINE_NODES: int = 32
const MAX_DNA_PARTS: int = 128
const MAX_POLLEN_TAGS: int = 64
const MAX_SAFE_FLOAT_INT: float = 9000000000000000.0


func get_slot_path(slot_id: int, base_dir: String = SAVE_DIR) -> String:
	var clean_dir: String = _normalize_base_dir(base_dir)
	if clean_dir.is_empty():
		clean_dir = SAVE_DIR
	var safe_slot: int = clampi(slot_id, 0, MAX_SLOT_ID)
	if clean_dir.ends_with("/"):
		return "%sslot_%d.json" % [clean_dir, safe_slot]
	return "%s/slot_%d.json" % [clean_dir, safe_slot]


func has_save(slot_id: int = 0, base_dir: String = SAVE_DIR) -> bool:
	if not _is_valid_slot_id(slot_id) or _normalize_base_dir(base_dir).is_empty():
		return false
	var path: String = get_slot_path(slot_id, base_dir)
	return FileAccess.file_exists(path) or FileAccess.file_exists(_get_backup_path(path))


func save_game(slot_id: int = 0, base_dir: String = SAVE_DIR) -> bool:
	if not _is_valid_slot_id(slot_id):
		push_warning("SaveManager: invalid save slot %d (allowed 0..%d)." % [slot_id, MAX_SLOT_ID])
		return false
	var clean_dir: String = _normalize_base_dir(base_dir)
	if clean_dir.is_empty():
		push_error("SaveManager: refusing to save to an empty directory path.")
		return false
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(clean_dir)
	if dir_err != OK and dir_err != ERR_ALREADY_EXISTS and not DirAccess.dir_exists_absolute(clean_dir):
		push_error("SaveManager: failed creating directory %s (%d)" % [clean_dir, dir_err])
		return false
	var now_unix: int = _to_unix(Time.get_unix_time_from_system(), 0)
	GameState.capture_stage_run()
	var raw_payload: Dictionary = GameState.serialize_state()
	if now_unix > 0:
		raw_payload["last_active_unix"] = now_unix
		raw_payload["saved_at_unix"] = now_unix
	var payload: Dictionary = _sanitize_save_data(raw_payload)
	payload["version"] = clampi(_to_int(payload.get("version", 1), 1), 1, MAX_SAVE_VERSION)
	var json_str: String = JSON.stringify(payload, "\t")
	var path: String = get_slot_path(slot_id, clean_dir)
	if not _write_json_atomic(path, json_str, true):
		return false
	if now_unix > 0:
		GameState.last_active_unix = now_unix
	return true


func load_game(slot_id: int = 0, base_dir: String = SAVE_DIR) -> bool:
	if not _is_valid_slot_id(slot_id):
		push_warning("SaveManager: invalid load slot %d (allowed 0..%d)." % [slot_id, MAX_SLOT_ID])
		return false
	var clean_dir: String = _normalize_base_dir(base_dir)
	if clean_dir.is_empty():
		push_warning("SaveManager: invalid empty save directory.")
		return false
	var load_res: Dictionary = _load_raw_slot_dict(slot_id, clean_dir, true)
	if not bool(load_res.get("ok", false)):
		if bool(load_res.get("had_files", false)):
			push_warning("SaveManager: no valid save data for slot %d; falling back to clean defaults." % slot_id)
			GameState.reset_new_game()
		return false
	var raw_data: Dictionary = load_res["data"] as Dictionary
	var clean_data: Dictionary = _sanitize_save_data(raw_data)
	GameState.deserialize_state(clean_data)
	var saved_unix: int = _to_unix(clean_data.get("saved_at_unix", 0), 0)
	if saved_unix > 0:
		GameState.last_active_unix = maxi(_to_unix(GameState.last_active_unix, 0), saved_unix)
		GameState.compute_idle_reward()
	var swm: Node = get_node_or_null("/root/SharedWorldManager")
	if swm != null and is_instance_valid(swm) and swm.has_method("apply_settings_from_gamestate"):
		swm.call("apply_settings_from_gamestate")
	return true


func get_save_summary(slot_id: int = 0, base_dir: String = SAVE_DIR) -> Dictionary:
	if not _is_valid_slot_id(slot_id):
		return {}
	var clean_dir: String = _normalize_base_dir(base_dir)
	if clean_dir.is_empty():
		return {}
	var load_res: Dictionary = _load_raw_slot_dict(slot_id, clean_dir, false)
	if not bool(load_res.get("ok", false)):
		return {}
	var d: Dictionary = load_res["data"] as Dictionary
	return {
		"species_name": _to_non_empty_string(d.get("species_name", "Gloopito"), "Gloopito", MAX_NAME_LEN),
		"current_stage": clampi(_to_int(d.get("current_stage", GameState.Stage.CELL), GameState.Stage.CELL), GameState.Stage.MAIN_MENU, GameState.Stage.EDITOR),
		"dna_points": clampi(_to_int(d.get("dna_points", 0), 0), 0, GameState.MAX_RESOURCE_VALUE),
		"sporebucks": clampi(_to_int(d.get("sporebucks", 0), 0), 0, GameState.MAX_RESOURCE_VALUE),
		"saved_at_unix": _to_unix(d.get("saved_at_unix", 0), 0),
	}


func _is_valid_slot_id(slot_id: int) -> bool:
	return slot_id >= 0 and slot_id <= MAX_SLOT_ID


func _normalize_base_dir(base_dir: String) -> String:
	var dir: String = base_dir.strip_edges()
	if dir.is_empty():
		return ""
	while dir.length() > 1 and dir.ends_with("/") and dir != "user://" and dir != "res://":
		dir = dir.substr(0, dir.length() - 1)
	return dir


func _get_temp_path(slot_path: String) -> String:
	return slot_path + ".tmp"


func _get_backup_path(slot_path: String) -> String:
	return slot_path + ".bak"


func _safe_remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		var err: Error = DirAccess.remove_absolute(path)
		if err != OK:
			push_warning("SaveManager: failed removing file %s (%d)" % [path, err])


func _read_json_dict(path: String) -> Dictionary:
	if path.strip_edges().is_empty():
		return {"ok": false, "data": {}, "text": "", "reason": "invalid_path"}
	if not FileAccess.file_exists(path):
		return {"ok": false, "data": {}, "text": "", "reason": "missing"}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "data": {}, "text": "", "reason": "open_error_%d" % FileAccess.get_open_error()}
	var file_len: int = file.get_length()
	if file_len <= 0:
		file.close()
		return {"ok": false, "data": {}, "text": "", "reason": "empty_file"}
	if file_len > MAX_SAVE_FILE_BYTES:
		file.close()
		return {"ok": false, "data": {}, "text": "", "reason": "file_too_large_%d" % file_len}
	var text: String = file.get_as_text()
	var read_err: Error = file.get_error()
	file.close()
	if read_err != OK and read_err != ERR_FILE_EOF:
		return {"ok": false, "data": {}, "text": "", "reason": "read_error_%d" % read_err}
	if text.strip_edges().is_empty():
		return {"ok": false, "data": {}, "text": "", "reason": "empty_file"}
	var parser: JSON = JSON.new()
	var parse_err: Error = parser.parse(text)
	if parse_err != OK:
		return {
			"ok": false,
			"data": {},
			"text": "",
			"reason": "json_parse_error line %d: %s" % [parser.get_error_line(), parser.get_error_message()],
		}
	var parsed: Variant = parser.data
	if not (parsed is Dictionary):
		return {"ok": false, "data": {}, "text": "", "reason": "root_not_dictionary"}
	return {"ok": true, "data": parsed as Dictionary, "text": text, "reason": ""}


func _write_json_atomic(target_path: String, json_str: String, rotate_backup: bool) -> bool:
	if target_path.strip_edges().is_empty():
		push_error("SaveManager: refusing to write to an empty target path")
		return false
	var expected_bytes: int = json_str.to_utf8_buffer().size()
	if expected_bytes <= 0 or json_str.strip_edges().is_empty():
		push_error("SaveManager: refusing to write empty payload to %s" % target_path)
		return false
	if expected_bytes > MAX_SAVE_FILE_BYTES:
		push_error("SaveManager: refusing to write oversized payload (%d bytes) to %s" % [expected_bytes, target_path])
		return false

	var tmp_path: String = _get_temp_path(target_path)
	var bak_path: String = _get_backup_path(target_path)

	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: cannot open %s for writing (%d)" % [tmp_path, FileAccess.get_open_error()])
		return false
	file.store_string(json_str)
	var write_err: Error = file.get_error()
	file.flush()
	var flush_err: Error = file.get_error()
	var written_len: int = file.get_length()
	file.close()
	if write_err != OK or flush_err != OK or written_len <= 0 or written_len < expected_bytes:
		push_error("SaveManager: incomplete write to %s (write=%d flush=%d bytes=%d/%d)" % [
			tmp_path, write_err, flush_err, written_len, expected_bytes,
		])
		_safe_remove_file(tmp_path)
		return false

	var verify_res: Dictionary = _read_json_dict(tmp_path)
	if not bool(verify_res.get("ok", false)):
		push_error("SaveManager: temp save verification failed for %s (%s)" % [
			tmp_path, str(verify_res.get("reason", "unknown")),
		])
		_safe_remove_file(tmp_path)
		return false

	var target_was_valid: bool = false
	if rotate_backup and FileAccess.file_exists(target_path):
		var cur_res: Dictionary = _read_json_dict(target_path)
		if bool(cur_res.get("ok", false)):
			target_was_valid = true
			if not _rotate_backup_safely(target_path, bak_path):
				push_warning("SaveManager: could not refresh backup %s; continuing atomic primary replace." % bak_path)
		else:
			push_warning("SaveManager: existing primary %s is invalid (%s); preserving prior backup." % [
				target_path, str(cur_res.get("reason", "unknown")),
			])

	var rename_err: Error = DirAccess.rename_absolute(tmp_path, target_path)
	if rename_err != OK:
		# Fallback for filesystems where rename refuses to overwrite an existing file.
		var can_remove_target: bool = (not target_was_valid) or FileAccess.file_exists(bak_path)
		if can_remove_target and FileAccess.file_exists(target_path):
			var rm_err: Error = DirAccess.remove_absolute(target_path)
			if rm_err == OK:
				rename_err = DirAccess.rename_absolute(tmp_path, target_path)
				if rename_err != OK:
					var copy_err: Error = DirAccess.copy_absolute(tmp_path, target_path)
					if copy_err == OK and bool(_read_json_dict(target_path).get("ok", false)):
						rename_err = OK
					elif target_was_valid and FileAccess.file_exists(bak_path):
						var restore_err: Error = DirAccess.copy_absolute(bak_path, target_path)
						if restore_err != OK:
							push_error("SaveManager: failed restoring %s from backup (%d)" % [target_path, restore_err])
		if rename_err != OK:
			push_error("SaveManager: atomic rename %s -> %s failed (%d)" % [tmp_path, target_path, rename_err])
			_safe_remove_file(tmp_path)
			return false
	_safe_remove_file(tmp_path)
	return true


func _rotate_backup_safely(target_path: String, bak_path: String) -> bool:
	var bak_tmp_path: String = _get_temp_path(bak_path)
	var copy_err: Error = DirAccess.copy_absolute(target_path, bak_tmp_path)
	if copy_err != OK:
		_safe_remove_file(bak_tmp_path)
		return false
	var verify_bak: Dictionary = _read_json_dict(bak_tmp_path)
	if not bool(verify_bak.get("ok", false)):
		_safe_remove_file(bak_tmp_path)
		return false
	var rename_err: Error = DirAccess.rename_absolute(bak_tmp_path, bak_path)
	if rename_err != OK:
		if FileAccess.file_exists(bak_path):
			var rm_err: Error = DirAccess.remove_absolute(bak_path)
			if rm_err == OK:
				rename_err = DirAccess.rename_absolute(bak_tmp_path, bak_path)
				if rename_err != OK:
					var bak_copy_err: Error = DirAccess.copy_absolute(bak_tmp_path, bak_path)
					if bak_copy_err == OK and bool(_read_json_dict(bak_path).get("ok", false)):
						rename_err = OK
					elif FileAccess.file_exists(target_path):
						var restore_bak_err: Error = DirAccess.copy_absolute(target_path, bak_path)
						if restore_bak_err != OK:
							push_warning("SaveManager: failed restoring backup %s from primary (%d)" % [bak_path, restore_bak_err])
		if rename_err != OK:
			_safe_remove_file(bak_tmp_path)
			return false
	_safe_remove_file(bak_tmp_path)
	return true


func _load_raw_slot_dict(slot_id: int, base_dir: String, repair_from_backup: bool) -> Dictionary:
	var path: String = get_slot_path(slot_id, base_dir)
	var bak_path: String = _get_backup_path(path)
	var has_primary: bool = FileAccess.file_exists(path)
	var has_backup: bool = FileAccess.file_exists(bak_path)

	if has_primary:
		var primary_res: Dictionary = _read_json_dict(path)
		if bool(primary_res.get("ok", false)):
			return {"ok": true, "data": primary_res["data"] as Dictionary, "had_files": true, "from_backup": false}
		push_warning("SaveManager: primary save %s is malformed or unreadable (%s). Trying backup." % [
			path, str(primary_res.get("reason", "unknown")),
		])

	if has_backup:
		var backup_res: Dictionary = _read_json_dict(bak_path)
		if bool(backup_res.get("ok", false)):
			push_warning("SaveManager: recovered slot %d from backup %s." % [slot_id, bak_path])
			if repair_from_backup:
				var bak_text: String = str(backup_res.get("text", ""))
				if not bak_text.is_empty() and not _write_json_atomic(path, bak_text, false):
					push_warning("SaveManager: failed repairing primary save %s from backup." % path)
			return {"ok": true, "data": backup_res["data"] as Dictionary, "had_files": true, "from_backup": true}
		push_warning("SaveManager: backup save %s is malformed or unreadable (%s)." % [
			bak_path, str(backup_res.get("reason", "unknown")),
		])

	return {"ok": false, "data": {}, "had_files": has_primary or has_backup, "from_backup": false}


func _sanitize_save_data(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	out["version"] = clampi(_to_int(raw.get("version", 1), 1), 1, MAX_SAVE_VERSION)
	out["saved_at_unix"] = _to_unix(raw.get("saved_at_unix", 0), 0)
	out["species_name"] = _to_non_empty_string(raw.get("species_name", "Gloopito"), "Gloopito", MAX_NAME_LEN)
	out["planet_name"] = _to_non_empty_string(raw.get("planet_name", "Gloopia"), "Gloopia", MAX_NAME_LEN)
	out["current_stage"] = clampi(
		_to_int(raw.get("current_stage", GameState.Stage.CELL), GameState.Stage.CELL),
		GameState.Stage.MAIN_MENU,
		GameState.Stage.EDITOR
	)
	out["dna_points"] = clampi(_to_int(raw.get("dna_points", 120), 120), 0, GameState.MAX_RESOURCE_VALUE)
	out["food_points"] = clampi(_to_int(raw.get("food_points", 40), 40), 0, GameState.MAX_RESOURCE_VALUE)
	out["sporebucks"] = clampi(_to_int(raw.get("sporebucks", 3500), 3500), 0, GameState.MAX_RESOURCE_VALUE)
	out["stage_progress"] = clampf(_to_float(raw.get("stage_progress", 0.0), 0.0), 0.0, MAX_STAGE_PROGRESS)

	if raw.has("unlocked_parts") and raw["unlocked_parts"] is Array:
		out["unlocked_parts"] = _sanitize_string_array(raw["unlocked_parts"], true, true, MAX_LIST_ITEMS, MAX_NAME_LEN)
	else:
		var fallback_parts: Array = []
		for p: String in GameState.unlocked_parts:
			fallback_parts.append(p)
		out["unlocked_parts"] = fallback_parts

	out["consequence_history"] = _sanitize_consequences(raw.get("consequence_history", null))

	out["active_cell_dna"] = _sanitize_dna(raw.get("active_cell_dna", null), GameState._make_default_cell_dna())
	out["active_creature_dna"] = _sanitize_dna(raw.get("active_creature_dna", null), GameState._make_default_creature_dna())
	out["outfit_dna"] = _sanitize_dna(raw.get("outfit_dna", null), GameState._make_default_outfit_dna())
	out["vehicle_dna"] = _sanitize_dna(raw.get("vehicle_dna", null), GameState._make_default_vehicle_dna())
	out["building_dna"] = _sanitize_dna(raw.get("building_dna", null), GameState._make_default_building_dna())
	out["spaceship_dna"] = _sanitize_dna(raw.get("spaceship_dna", null), GameState._make_default_spaceship_dna())

	out["control_mode"] = _to_enum_string(raw.get("control_mode", "drag"), ALLOWED_CONTROL_MODES, "drag")
	out["orientation_mode"] = _to_enum_string(raw.get("orientation_mode", "adaptive_landscape"), ALLOWED_ORIENTATION_MODES, "adaptive_landscape")
	out["online_enabled"] = _to_bool(raw.get("online_enabled", false), false)
	out["player_handle"] = _to_non_empty_string(raw.get("player_handle", DEFAULT_PLAYER_HANDLE), DEFAULT_PLAYER_HANDLE, MAX_PLAYER_HANDLE_LEN)
	out["player_id"] = _to_string_safe(raw.get("player_id", ""), "", MAX_PLAYER_ID_LEN).strip_edges()
	out["server_url"] = _to_string_safe(raw.get("server_url", ""), "", MAX_SERVER_URL_LEN).strip_edges()
	out["starter_diet"] = _to_enum_string(raw.get("starter_diet", "herbivore"), ALLOWED_DIETS, "herbivore")
	out["difficulty"] = _to_enum_string(raw.get("difficulty", "normal"), ALLOWED_DIFFICULTIES, "normal")

	out["timeline_events"] = _sanitize_string_array(raw.get("timeline_events", null), false, true, MAX_TIMELINE_EVENTS, MAX_EVENT_LEN)
	out["unlocked_milestones"] = _sanitize_string_array(raw.get("unlocked_milestones", null), true, true, MAX_LIST_ITEMS, MAX_NAME_LEN)
	out["ur_mutations"] = _sanitize_string_array(raw.get("ur_mutations", null), true, true, MAX_LIST_ITEMS, MAX_NAME_LEN)

	out["cell_stay_tier"] = clampi(_to_int(raw.get("cell_stay_tier", 1), 1), 1, GameState.MAX_RESOURCE_VALUE)
	out["creature_stay_tier"] = clampi(_to_int(raw.get("creature_stay_tier", 1), 1), 1, GameState.MAX_RESOURCE_VALUE)
	out["last_active_unix"] = _to_unix(raw.get("last_active_unix", 0), 0)
	out["pending_idle_reward"] = _sanitize_idle_reward(raw.get("pending_idle_reward", null))
	out["weekly_challenge_progress"] = _sanitize_weekly_challenges(raw.get("weekly_challenge_progress", null))
	out["run_stats"] = _sanitize_run_stats(raw.get("run_stats", null))
	out["stage_runs"] = _sanitize_stage_runs(raw.get("stage_runs", null))
	out["highest_stage"] = clampi(
		_to_int(raw.get("highest_stage", raw.get("current_stage", GameState.Stage.CELL)), GameState.Stage.CELL),
		GameState.Stage.CELL,
		GameState.Stage.SPACE
	)

	if raw.has("pollen_creations"):
		out["pollen_creations"] = _sanitize_pollen_creations(raw["pollen_creations"])
	if raw.has("pollen_entries"):
		out["pollen_entries"] = _sanitize_pollen_creations(raw["pollen_entries"])

	return out


func _sanitize_stage_runs(raw_var: Variant) -> Dictionary:
	var out: Dictionary = {}
	if raw_var is Dictionary:
		for st: int in range(GameState.Stage.CELL, GameState.Stage.SPACE + 1):
			var run: Variant = (raw_var as Dictionary).get(str(st), null)
			if run is Dictionary:
				out[str(st)] = _sanitize_plain(run, 0)
	return out


## Keeps only plain, finite, bounded JSON values.
func _sanitize_plain(val: Variant, depth: int) -> Variant:
	if val is bool or val is int:
		return val
	if val is float:
		return val if is_finite(val) else 0.0
	if val is String or val is StringName:
		return str(val).substr(0, MAX_EVENT_LEN)
	if depth >= 8:
		return null
	if val is Array:
		var arr: Array = []
		for item: Variant in (val as Array).slice(0, MAX_LIST_ITEMS):
			arr.append(_sanitize_plain(item, depth + 1))
		return arr
	if val is Dictionary:
		var dict: Dictionary = {}
		for key: Variant in (val as Dictionary).keys():
			if dict.size() >= MAX_LIST_ITEMS:
				break
			dict[str(key).substr(0, MAX_NAME_LEN)] = _sanitize_plain((val as Dictionary)[key], depth + 1)
		return dict
	return null


func _sanitize_dna(raw_var: Variant, fallback: Dictionary) -> Dictionary:
	if not (raw_var is Dictionary):
		return fallback.duplicate(true)
	var raw_dna: Dictionary = raw_var as Dictionary
	var default_mode: String = _to_non_empty_string(fallback.get("mode", "creature"), "creature", MAX_NAME_LEN)
	var default_name: String = _to_non_empty_string(fallback.get("name", "Gloopito"), "Gloopito", MAX_NAME_LEN)

	var spine_out: Array = []
	var spine_raw: Variant = raw_dna.get("spine_nodes", null)
	if spine_raw is Array:
		for item_var: Variant in (spine_raw as Array):
			if spine_out.size() >= MAX_DNA_SPINE_NODES:
				break
			if not (item_var is Dictionary):
				continue
			var node_d: Dictionary = item_var as Dictionary
			var pos_arr: Array = _sanitize_vec3_array(node_d.get("pos", null), [0.0, 0.8, 0.0])
			var rad: float = clampf(_to_float(node_d.get("radius", 0.45), 0.45), MIN_DNA_RADIUS, MAX_DNA_RADIUS)
			spine_out.append({"pos": pos_arr, "radius": rad})
	if spine_out.size() < 2:
		var fb_spine: Variant = fallback.get("spine_nodes", [])
		spine_out = (fb_spine as Array).duplicate(true) if fb_spine is Array else [
			{"pos": [0.0, 0.8, 0.6], "radius": 0.42},
			{"pos": [0.0, 0.8, -0.6], "radius": 0.42},
		]

	var parts_out: Array = []
	var parts_raw: Variant = raw_dna.get("parts", null)
	if parts_raw is Array:
		for p_var: Variant in (parts_raw as Array):
			if parts_out.size() >= MAX_DNA_PARTS:
				break
			if not (p_var is Dictionary):
				continue
			var pd: Dictionary = p_var as Dictionary
			var pid: String = _to_non_empty_string(pd.get("id", ""), "", MAX_NAME_LEN)
			if pid.is_empty():
				continue
			var entry: Dictionary = {
				"id": pid,
				"pos": _sanitize_vec3_array(pd.get("pos", null), [0.0, 0.8, 0.0]),
				"rot": _sanitize_vec3_array(pd.get("rot", null), [0.0, 0.0, 0.0]),
				"scale": clampf(_to_float(pd.get("scale", 1.0), 1.0), MIN_DNA_SCALE, MAX_DNA_SCALE),
				"mirrored": _to_bool(pd.get("mirrored", false), false),
			}
			if pd.has("color"):
				var pcol: String = _to_hex_color(pd.get("color", ""), "")
				if not pcol.is_empty():
					entry["color"] = pcol
			if pd.has("spine_t") and pd["spine_t"] != null:
				entry["spine_t"] = clampf(_to_float(pd["spine_t"], 0.0), -0.2, 1.2)
			if pd.has("local_dir") and pd["local_dir"] is Array:
				var ld_arr: Array = _sanitize_vec3_array(pd["local_dir"], [0.0, 0.0, 0.0])
				var ld_vec: Vector3 = Vector3(float(ld_arr[0]), float(ld_arr[1]), float(ld_arr[2]))
				if ld_vec.is_finite() and ld_vec.length_squared() > 0.0001:
					ld_vec = ld_vec.normalized()
					entry["local_dir"] = [ld_vec.x, ld_vec.y, ld_vec.z]
			if pd.get("offset", null) is Array:
				entry["offset"] = _sanitize_vec3_array(pd["offset"], [0.0, 0.0, 0.0])
			if pd.has("embed") and pd["embed"] != null:
				entry["embed"] = clampf(_to_float(pd["embed"], 0.0), 0.0, 0.25)
			parts_out.append(entry)
	elif fallback.get("parts", null) is Array:
		parts_out = (fallback["parts"] as Array).duplicate(true)

	var fb_cols_var: Variant = fallback.get("colors", {})
	var fb_cols: Dictionary = fb_cols_var as Dictionary if fb_cols_var is Dictionary else {}
	var cols_var: Variant = raw_dna.get("colors", null)
	var cols_in: Dictionary = cols_var as Dictionary if cols_var is Dictionary else {}
	var fb_pattern: int = clampi(_to_int(fb_cols.get("pattern", 1), 1), 0, CreatureDNA.PATTERNS.size() - 1)
	var clean_cols: Dictionary = {
		"base": _to_hex_color(cols_in.get("base", ""), _to_hex_color(fb_cols.get("base", "#2ed9b8"), "#2ed9b8")),
		"coat": _to_hex_color(cols_in.get("coat", ""), _to_hex_color(fb_cols.get("coat", "#167a8c"), "#167a8c")),
		"detail": _to_hex_color(cols_in.get("detail", ""), _to_hex_color(fb_cols.get("detail", "#ffd166"), "#ffd166")),
		"pattern": clampi(_to_int(cols_in.get("pattern", fb_pattern), fb_pattern), 0, CreatureDNA.PATTERNS.size() - 1),
	}

	return {
		"mode": _to_non_empty_string(raw_dna.get("mode", default_mode), default_mode, MAX_NAME_LEN),
		"name": _to_non_empty_string(raw_dna.get("name", default_name), default_name, MAX_NAME_LEN),
		"spine_nodes": spine_out,
		"parts": parts_out,
		"colors": clean_cols,
	}


func _sanitize_vec3_array(raw_var: Variant, fallback: Array, clamp_abs: float = MAX_VEC3_ABS) -> Array:
	var fb_x: float = clampf(_to_float(fallback[0], 0.0), -clamp_abs, clamp_abs) if fallback.size() > 0 else 0.0
	var fb_y: float = clampf(_to_float(fallback[1], 0.0), -clamp_abs, clamp_abs) if fallback.size() > 1 else 0.0
	var fb_z: float = clampf(_to_float(fallback[2], 0.0), -clamp_abs, clamp_abs) if fallback.size() > 2 else 0.0
	if raw_var is Array:
		var arr: Array = raw_var as Array
		if arr.size() >= 3:
			return [
				clampf(_to_float(arr[0], fb_x), -clamp_abs, clamp_abs),
				clampf(_to_float(arr[1], fb_y), -clamp_abs, clamp_abs),
				clampf(_to_float(arr[2], fb_z), -clamp_abs, clamp_abs),
			]
	return [fb_x, fb_y, fb_z]


func _sanitize_consequences(raw_var: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw_var is Dictionary):
		return out
	var raw_dict: Dictionary = raw_var as Dictionary
	for k_var: Variant in raw_dict.keys():
		if not (k_var is String):
			continue
		var key: String = _to_non_empty_string(k_var, "", MAX_NAME_LEN).to_lower()
		if key.is_empty():
			continue
		var trait_val: int = _to_int(raw_dict[k_var], -1)
		if trait_val >= GameState.TraitColor.RED and trait_val <= GameState.TraitColor.BLUE:
			out[key] = trait_val
	return out


func _sanitize_string_array(raw_var: Variant, dedupe: bool, drop_empty: bool, max_count: int, max_len: int = 0) -> Array:
	var out: Array = []
	if not (raw_var is Array):
		return out
	for item_var: Variant in (raw_var as Array):
		if not (item_var is String):
			continue
		var s: String = _to_string_safe(item_var, "", max_len).strip_edges()
		if drop_empty and s.is_empty():
			continue
		if dedupe and out.has(s):
			continue
		out.append(s)
	if max_count > 0 and out.size() > max_count:
		out = out.slice(out.size() - max_count, out.size())
	return out


func _sanitize_idle_reward(raw_var: Variant) -> Dictionary:
	if not (raw_var is Dictionary):
		return {}
	var pir: Dictionary = raw_var as Dictionary
	if pir.is_empty() or _to_bool(pir.get("claimed", false), false):
		return {}
	var dna_amt: int = clampi(_to_int(pir.get("dna", 0), 0), 0, GameState.MAX_IDLE_DNA)
	var food_amt: int = clampi(_to_int(pir.get("food", 0), 0), 0, GameState.MAX_IDLE_FOOD)
	var sb_amt: int = clampi(_to_int(pir.get("sporebucks", 0), 0), 0, GameState.MAX_IDLE_SPOREBUCKS)
	var elapsed_sec: int = clampi(_to_int(pir.get("elapsed_sec", 0), 0), 0, MAX_IDLE_ELAPSED_SEC)
	if dna_amt <= 0 and food_amt <= 0 and sb_amt <= 0:
		return {}
	return {
		"dna": dna_amt,
		"food": food_amt,
		"sporebucks": sb_amt,
		"elapsed_sec": elapsed_sec,
		"claimed": false,
	}


func _sanitize_weekly_challenges(raw_var: Variant) -> Dictionary:
	if not (raw_var is Dictionary):
		return {}
	var wcp: Dictionary = raw_var as Dictionary
	if wcp.is_empty():
		return {}
	var out: Dictionary = {}
	if wcp.has("_week"):
		out["_week"] = clampi(_to_int(wcp["_week"], 0), 0, GameState.MAX_WEEK_INDEX)
	var comp_out: Dictionary = {}
	var completed_raw: Variant = wcp.get("_completed", null)
	if completed_raw is Dictionary:
		var comp_in: Dictionary = completed_raw as Dictionary
		for ck_var: Variant in comp_in.keys():
			if ck_var is String:
				var ck: String = _to_non_empty_string(ck_var, "", MAX_NAME_LEN)
				if not ck.is_empty() and _to_bool(comp_in[ck_var], false):
					comp_out[ck] = true
	out["_completed"] = comp_out
	for k_var: Variant in wcp.keys():
		if not (k_var is String):
			continue
		var key: String = _to_non_empty_string(k_var, "", MAX_NAME_LEN)
		if key.is_empty() or key == "_week" or key == "_completed":
			continue
		out[key] = clampi(_to_int(wcp[k_var], 0), 0, GameState.MAX_RESOURCE_VALUE)
	return out


func _sanitize_run_stats(raw_var: Variant) -> Dictionary:
	if not (raw_var is Dictionary):
		return GameState._make_default_run_stats()
	var rs: Dictionary = raw_var as Dictionary
	return {
		"run_active": _to_bool(rs.get("run_active", false), false),
		"run_elapsed": clampf(_to_float(rs.get("run_elapsed", 0.0), 0.0), 0.0, MAX_RUN_ELAPSED_SEC),
		"dna_earned": clampi(_to_int(rs.get("dna_earned", 0), 0), 0, GameState.MAX_RESOURCE_VALUE),
		"alphas_defeated": clampi(_to_int(rs.get("alphas_defeated", 0), 0), 0, GameState.MAX_RESOURCE_VALUE),
		"parts_found": clampi(_to_int(rs.get("parts_found", 0), 0), 0, GameState.MAX_RESOURCE_VALUE),
		"goal_target": clampi(_to_int(rs.get("goal_target", 3), 3), 1, GameState.MAX_RESOURCE_VALUE),
		"goal_progress": clampi(_to_int(rs.get("goal_progress", 0), 0), 0, GameState.MAX_RESOURCE_VALUE),
		"goal_label": _to_string_safe(rs.get("goal_label", ""), "", MAX_EVENT_LEN),
		"ready_for_editor": _to_bool(rs.get("ready_for_editor", false), false),
	}


func _sanitize_pollen_creations(raw_var: Variant) -> Array:
	var out: Array = []
	if not (raw_var is Array):
		return out
	var fallback_dna: Dictionary = GameState._make_default_creature_dna()
	for item_var: Variant in (raw_var as Array):
		if out.size() >= MAX_LIST_ITEMS:
			break
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var as Dictionary
		var dna_var: Variant = item.get("dna", null)
		if not (dna_var is Dictionary):
			continue
		var clean_dna: Dictionary = _sanitize_dna(dna_var, fallback_dna)
		var entry: Dictionary = {
			"code": _to_string_safe(item.get("code", ""), "", MAX_EVENT_LEN),
			"creator": _to_non_empty_string(item.get("creator", "@Du"), "@Du", MAX_NAME_LEN),
			"species_name": _to_non_empty_string(item.get("species_name", clean_dna.get("name", "Gloopito")), "Gloopito", MAX_NAME_LEN),
			"mode": _to_non_empty_string(item.get("mode", clean_dna.get("mode", "creature")), "creature", MAX_NAME_LEN),
			"diet": _to_non_empty_string(item.get("diet", "omnivore"), "omnivore", MAX_NAME_LEN),
			"dna": clean_dna,
			"tags": _sanitize_string_array(item.get("tags", null), true, true, MAX_POLLEN_TAGS, MAX_NAME_LEN),
			"is_community": _to_bool(item.get("is_community", false), false),
			"is_player": _to_bool(item.get("is_player", false), false),
			"is_imported": _to_bool(item.get("is_imported", false), false),
		}
		out.append(entry)
	return out


func _to_int(val: Variant, fallback: int) -> int:
	if val is int:
		return val as int
	if val is float:
		var f: float = val as float
		if not is_finite(f):
			return fallback
		return int(clampf(f, -MAX_SAFE_FLOAT_INT, MAX_SAFE_FLOAT_INT))
	if val is String:
		var s: String = (val as String).strip_edges()
		if s.is_valid_int():
			return s.to_int()
		if s.is_valid_float():
			var sf: float = s.to_float()
			if is_finite(sf):
				return int(clampf(sf, -MAX_SAFE_FLOAT_INT, MAX_SAFE_FLOAT_INT))
	return fallback


func _to_unix(val: Variant, fallback: int) -> int:
	return clampi(_to_int(val, fallback), 0, GameState.MAX_UNIX_TIMESTAMP)


func _to_float(val: Variant, fallback: float) -> float:
	if val is float:
		var f: float = val as float
		return f if is_finite(f) else fallback
	if val is int:
		return float(val as int)
	if val is String:
		var s: String = (val as String).strip_edges()
		if s.is_valid_float():
			var sf: float = s.to_float()
			if is_finite(sf):
				return sf
	return fallback


func _to_bool(val: Variant, fallback: bool) -> bool:
	if val is bool:
		return val as bool
	if val is int:
		return (val as int) != 0
	if val is float:
		var f: float = val as float
		if not is_finite(f):
			return fallback
		return f != 0.0
	if val is String:
		var s: String = (val as String).strip_edges().to_lower()
		if s == "true" or s == "1":
			return true
		if s == "false" or s == "0":
			return false
	return fallback


func _to_string_safe(val: Variant, fallback: String, max_len: int = 0) -> String:
	if val is String:
		var s: String = val as String
		var has_nul: bool = false
		for i: int in range(s.length()):
			if s.unicode_at(i) == 0:
				has_nul = true
				break
		if has_nul:
			var cleaned: String = ""
			for i: int in range(s.length()):
				var cp: int = s.unicode_at(i)
				if cp != 0:
					cleaned += String.chr(cp)
			s = cleaned
		if max_len > 0 and s.length() > max_len:
			s = s.substr(0, max_len)
		return s
	return fallback


func _to_non_empty_string(val: Variant, fallback: String, max_len: int = 0) -> String:
	if val is String:
		var s: String = _to_string_safe(val, "", max_len).strip_edges()
		if not s.is_empty():
			return s
	return fallback


func _to_enum_string(val: Variant, allowed: Array[String], fallback: String) -> String:
	if val is String:
		var s: String = (val as String).strip_edges().to_lower()
		if allowed.has(s):
			return s
	return fallback


func _to_hex_color(val: Variant, fallback: String) -> String:
	if val is String:
		var s: String = (val as String).strip_edges()
		if s.begins_with("#") and s.length() <= 9 and Color.html_is_valid(s):
			return s
	return fallback
