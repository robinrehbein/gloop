extends Node

signal connection_changed(is_online: bool, peer_count: int)
signal peers_updated(peers: Array)
signal world_event_received(event_text: String)
## Other players met our creature. The reward waits in claim_inbox().
signal inbox_received(summary: Dictionary)
## Answer to delete_online_data().
signal online_data_deleted(done: bool)

const DEFAULT_DESKTOP_URL: String = "http://127.0.0.1:8787"
const DEFAULT_ANDROID_URL: String = "http://10.0.2.2:8787"
const SYNC_INTERVAL_SEC: float = 12.0
const BACKOFF_INTERVAL_SEC: float = 20.0
const RETRY_INTERVALS_SEC: Array[float] = [2.5, 5.0, 10.0, 20.0]
const REQUEST_TIMEOUT_SEC: float = 3.5

const STAGE_ORDER: Dictionary = {
	"cell": 0,
	"creature": 1,
	"tribal": 2,
	"civ": 3,
	"space": 4,
}

const VALID_TRAITS: Array[String] = ["red", "green", "blue"]
const VALID_DIETS: Array[String] = ["herbivore", "carnivore", "omnivore"]
const VALID_CITY_STYLES: Array[String] = ["military", "economic", "religious"]

const MAX_HANDLE_LENGTH: int = 24
const MAX_NAME_LENGTH: int = 40
const MAX_ID_LENGTH: int = 64
const MAX_URL_LENGTH: int = 256
const MAX_EVENT_TEXT_LENGTH: int = 160
const MAX_REPORTS: int = 5
const MAX_RESPONSE_BYTES: int = 524288
const MAX_PEERS: int = 32
const MAX_PEER_SCAN: int = 64
const MAX_WORLD_EVENTS: int = 32
const MAX_EVENT_SCAN: int = 64
const MAX_SEEN_EVENT_IDS: int = 256
const MAX_ANNOUNCE_QUEUE: int = 8
const MAX_ENCOUNTER_QUEUE: int = 32
const MAX_ENCOUNTER_TRIES: int = 5
const MAX_INBOX_DNA: int = 300
const MAX_INBOX_CREDIT: int = 1000
const MAX_INBOX_WORLDS: int = 8
const MAX_STORED_SERVERS: int = 8
const MAX_ACCESS_CODE_LENGTH: int = 64
const MAX_RETRY_AFTER_SEC: float = 3600.0
const MAX_DUEL_NEWS: int = 5
const MAX_INBOX_COUNT: int = 9999
const ENCOUNTER_KINDS: Array[String] = ["befriended", "defeated", "visited", "gift", "helped"]

const _FALLBACK_STAGE_NAMES: Dictionary = {
	0: "Hauptmenü",
	1: "Orientierungs-Spike",
	2: "Phase 1: Zellphase",
	3: "Phase 2: Kreaturenphase",
	4: "Phase 3: Stammesphase",
	5: "Phase 4: Zivilisation",
	6: "Phase 5: Weltraumphase",
	7: "3D-Editor",
}

var online_enabled: bool = false
var is_online: bool = false
var server_url: String = ""
var player_id: String = ""
var player_handle: String = "@Spieler"
var peers: Array[Dictionary] = []
var world_events: Array[Dictionary] = []
var is_headless: bool = false
## Identities of this device with their secret tokens. Kept apart from savegames, because those can be shared.
var identity_path: String = "user://shared_identity.json"

var _sync_http: HTTPRequest = null
var _announce_http: HTTPRequest = null
var _sync_in_flight: bool = false
var _announce_in_flight: bool = false
var _announce_queue: Array[Dictionary] = []
var _sync_timer: float = SYNC_INTERVAL_SEC
var _next_sync_delay: float = SYNC_INTERVAL_SEC
var _retry_step: int = 0
var _ever_synced: bool = false
var _seen_event_ids: Dictionary = {}
var _seen_event_order: Array[String] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _exiting: bool = false
## Per server address: {"player_id", "token", "code"}. A token is only sent to the server that issued it.
var _accounts: Dictionary = {}
var _access_code: String = ""
var _code_needed: bool = false
var _sync_is_register: bool = false
var _request_url: String = ""
var _identity_loaded: bool = false
var _registered_again: bool = false
## Connection settings of this device, known before a savegame is loaded.
var _reports_busy: bool = false
var _device_settings: Dictionary = {}
## False until a phase was played: before that GameState only holds the default creature.
var _game_live: bool = false
## Fetched but not collected yet: {"counts": {}, "dna": 0, "from": []}.
var _inbox: Dictionary = {}
## Collected DNA that no game has received yet.
var _inbox_credit: int = 0
## Highest confirmed message per server world.
var _inbox_acks: Dictionary = {}
var _confirm_inbox: bool = false
var _sync_is_observe: bool = false
var _profile_synced: bool = false
var _encounter_http: HTTPRequest = null
var _encounter_in_flight: bool = false
var _encounter_wait_until: float = 0.0
var _encounter_queue: Array[Dictionary] = []
var _encounters_sent: Dictionary = {}


func _ready() -> void:
	is_headless = (DisplayServer.get_name() == "headless")
	_rng.randomize()
	if not is_headless:
		for arg: String in OS.get_cmdline_user_args():
			# Lets two copies of the game on one computer be two players.
			if arg.begins_with("--profile="):
				identity_path = "user://shared_identity_%s.json" % _sanitize_id(arg.substr(10))
		load_identity()
	apply_settings_from_gamestate()
	if server_url.is_empty():
		server_url = _default_server_url()
	if player_id.is_empty():
		player_id = _generate_player_id()
		_set_gamestate_prop("player_id", player_id)
	player_handle = _sanitize_handle(player_handle)
	_next_sync_delay = SYNC_INTERVAL_SEC
	_sync_timer = SYNC_INTERVAL_SEC
	if not is_headless and online_enabled:
		_ensure_http_clients()
		call_deferred("sync_now")


func _exit_tree() -> void:
	_exiting = true
	_announce_queue.clear()
	_sync_in_flight = false
	_announce_in_flight = false
	_free_http_node(_sync_http, Callable(self, "_on_sync_completed"))
	_sync_http = null
	_free_http_node(_announce_http, Callable(self, "_on_announce_completed"))
	_announce_http = null
	_free_http_node(_encounter_http, Callable(self, "_on_encounter_completed"))
	_encounter_http = null


func _process(delta: float) -> void:
	if not _game_live:
		var stage: int = _get_gamestate_int("current_stage", 0)
		if stage >= 2 and stage <= 6:
			_game_live = true
			# Now the real creature is known, so publish it right away.
			_sync_timer = 0.0
	if _exiting or is_headless or not online_enabled:
		return
	if not _announce_in_flight and not _announce_queue.is_empty() and is_online:
		_flush_announce_queue()
	if _sync_in_flight:
		return
	_sync_timer -= maxf(0.0, delta)
	if _sync_timer <= 0.0:
		_sync_timer = _next_sync_delay
		sync_now()


func apply_settings_from_gamestate() -> void:
	var gs: Node = _get_gamestate()
	if gs == null:
		return
	if _has_prop(gs, "online_enabled"):
		var en_val: Variant = gs.get("online_enabled")
		if typeof(en_val) == TYPE_BOOL:
			online_enabled = en_val as bool
	if _has_prop(gs, "player_handle"):
		var h_val: Variant = gs.get("player_handle")
		if typeof(h_val) == TYPE_STRING:
			player_handle = _sanitize_handle(h_val as String)
	if _has_prop(gs, "player_id"):
		var pid_val: Variant = gs.get("player_id")
		if typeof(pid_val) == TYPE_STRING:
			var clean_pid: String = _sanitize_id(pid_val as String)
			if not clean_pid.is_empty():
				player_id = clean_pid
	if _has_prop(gs, "server_url"):
		var url_val: Variant = gs.get("server_url")
		if typeof(url_val) == TYPE_STRING:
			var clean_url: String = _sanitize_server_url(url_val as String)
			if not clean_url.is_empty():
				server_url = clean_url
	if _identity_loaded:
		_apply_device_settings()


## True once GameState holds a real game. Saving earlier would replace the savegame with defaults.
func is_game_live() -> bool:
	return _game_live


## For places outside the stages that have loaded the savegame themselves.
func mark_game_live() -> void:
	if not _game_live:
		_game_live = true
		_sync_timer = 0.0


## Sends one request and waits for the answer. {"ok": false, "code": ...} if there is none.
func ask_server(route: String, body: Dictionary) -> Dictionary:
	if _exiting or is_headless or not online_enabled or not has_online_data() or not is_inside_tree():
		return {"ok": false, "code": 0}
	var http: HTTPRequest = HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT_SEC * 2.0
	http.body_size_limit = MAX_RESPONSE_BYTES
	add_child(http)
	var message: Dictionary = body.duplicate()
	message["player_id"] = player_id
	if http.request(server_url + route, auth_headers(), HTTPClient.METHOD_POST, JSON.stringify(message)) != OK:
		http.queue_free()
		return {"ok": false, "code": 0}
	var answer: Array = await http.request_completed
	http.queue_free()
	var data: Variant = null
	if int(answer[0]) == HTTPRequest.RESULT_SUCCESS and int(answer[1]) == 200:
		data = JSON.parse_string((answer[3] as PackedByteArray).get_string_from_utf8())
	return data if data is Dictionary else {"ok": false, "code": int(answer[1])}


## Sends something another player should learn of. It waits on this device until the server has it.
func send_report(route: String, body: Dictionary) -> void:
	if not online_enabled:
		return
	var waiting: Array = _waiting_reports()
	waiting.append({"url": server_url, "route": route, "body": body.duplicate(true)})
	_store_device_setting("reports", waiting.slice(-MAX_REPORTS))
	flush_reports()


func _waiting_reports() -> Array:
	var raw: Variant = _device_settings.get("reports")
	if not (raw is Array):
		return []
	return (raw as Array).filter(func(r: Variant) -> bool: return r is Dictionary and r.get("url") is String and r.get("route") is String and r.get("body") is Dictionary)


func flush_reports() -> void:
	if _reports_busy:
		return
	_reports_busy = true
	for report: Dictionary in _waiting_reports():
		if report["url"] != server_url:
			continue
		var answer: Dictionary = await ask_server(report["route"], report["body"])
		if report_is_done(answer):
			var left: Array = _waiting_reports()
			left.erase(report)
			_store_device_setting("reports", left)
	_reports_busy = false


## A report the server refuses for good is not sent again.
static func report_is_done(answer: Dictionary) -> bool:
	return bool(answer.get("ok", false)) or int(answer.get("code", 0)) in [400, 404, 413]


## Duels against the own creature that nobody has watched here yet, oldest first.
func fresh_duels(raw: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: int = _clamp_number(_device_settings.get("duel_seen"), 9007199254740991)
	for item: Variant in raw.slice(0, MAX_DUEL_NEWS):
		if not (item is Dictionary) or not ((item as Dictionary).get("look") is Dictionary) or ((item as Dictionary)["look"] as Dictionary).is_empty():
			continue
		var at: int = _clamp_number((item as Dictionary).get("at"), 9007199254740991)
		var rounds: Array = DuelRules.clean_log((item as Dictionary).get("log"))
		if at > seen and not rounds.is_empty():
			var look: Dictionary = CreatureDNA.sanitize(((item as Dictionary)["look"] as Dictionary).duplicate(true))
			out.append({"at": at, "by": _sanitize_handle((item as Dictionary).get("by")), "look": look, "log": rounds})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["at"]) < int(b["at"]))
	return out


func mark_duel_seen(at: int) -> void:
	_store_device_setting("duel_seen", maxi(at, _clamp_number(_device_settings.get("duel_seen"), 9007199254740991)))


## Dances others had at the nest of the own creature that nobody has watched here yet, oldest first.
func fresh_dances(raw: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: int = _clamp_number(_device_settings.get("dance_seen"), 9007199254740991)
	for item: Variant in raw.slice(0, MAX_DUEL_NEWS):
		if not (item is Dictionary) or not ((item as Dictionary).get("look") is Dictionary) or ((item as Dictionary)["look"] as Dictionary).is_empty():
			continue
		var at: int = _clamp_number((item as Dictionary).get("at"), 9007199254740991)
		var rounds: Array = DanceRules.clean((item as Dictionary).get("rounds"))
		if at > seen and not rounds.is_empty():
			var look: Dictionary = CreatureDNA.sanitize(((item as Dictionary)["look"] as Dictionary).duplicate(true))
			out.append({"at": at, "by": _sanitize_handle((item as Dictionary).get("by")), "look": look, "rounds": rounds})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["at"]) < int(b["at"]))
	return out


func mark_dance_seen(at: int) -> void:
	_store_device_setting("dance_seen", maxi(at, _clamp_number(_device_settings.get("dance_seen"), 9007199254740991)))


## Visits to the own capital that nobody has watched here yet, oldest first.
func fresh_courses(raw: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: int = _clamp_number(_device_settings.get("course_seen"), 9007199254740991)
	for item: Variant in raw.slice(0, MAX_DUEL_NEWS):
		if not (item is Dictionary):
			continue
		var at: int = _clamp_number((item as Dictionary).get("at"), 9007199254740991)
		var steps: Array = TownRules.clean_steps((item as Dictionary).get("steps"))
		if at > seen and not steps.is_empty():
			var look: Variant = (item as Dictionary).get("look")
			var car: Dictionary = CreatureDNA.sanitize((look as Dictionary).duplicate(true)) if look is Dictionary and not (look as Dictionary).is_empty() else {}
			out.append({"at": at, "by": _sanitize_handle((item as Dictionary).get("by")), "look": car, "steps": steps})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["at"]) < int(b["at"]))
	return out


func mark_course_seen(at: int) -> void:
	_store_device_setting("course_seen", maxi(at, _clamp_number(_device_settings.get("course_seen"), 9007199254740991)))


## Headers for every request; the token proves that the player ID is ours.
## Up to when gifts on the own home planet have been watched here.
func gift_seen() -> int:
	return _clamp_number(_device_settings.get("gift_seen"), 9007199254740991)


func mark_gift_seen(at: int) -> void:
	_store_device_setting("gift_seen", maxi(at, gift_seen()))


## How many stamps of the own travelling crate have been told here. The one of its owner is no news.
func crate_told(id: int) -> int:
	var both: Variant = _device_settings.get("crate_told")
	if both is Array and (both as Array).size() == 2 and _clamp_number(both[0], 9007199254740991) == id:
		return maxi(1, _clamp_number(both[1], CrateRules.FULL))
	return 1


func mark_crate_told(id: int, count: int) -> void:
	_store_device_setting("crate_told", [id, count])


## The bond the player has been told of, empty without one.
func bond_known() -> String:
	return str(_device_settings.get("bond_known", ""))


func mark_bond_known(bond_name: String) -> void:
	_store_device_setting("bond_known", bond_name)


## Up to which step of its beacon the bond has thanked here in this week.
func bond_thanked(week: int) -> int:
	var both: int = _clamp_number(_device_settings.get("bond_thanked"), 9007199254740991)
	return both % 10 if both / 10 == week else 0


func mark_bond_thanked(week: int, level: int) -> void:
	_store_device_setting("bond_thanked", week * 10 + clampi(level, 0, 9))


## Last festival planet item seen on this device, per bond by name.
func fest_seen(bond_name: String) -> int:
	var all: Variant = _device_settings.get("fest_seen")
	return _clamp_number(all.get(bond_name), 9007199254740991) if all is Dictionary else 0


func mark_fest_seen(id: int, bond_name: String) -> void:
	var raw: Variant = _device_settings.get("fest_seen")
	var all: Dictionary = (raw as Dictionary).duplicate() if raw is Dictionary else {}
	all[bond_name] = maxi(id, fest_seen(bond_name))
	_store_device_setting("fest_seen", all)


func auth_headers() -> PackedStringArray:
	var headers: PackedStringArray = PackedStringArray(["Content-Type: application/json"])
	var token: String = _current_token()
	if not token.is_empty():
		headers.append("X-Gloop-Token: " + token)
	return headers


## Seconds to wait after a 429 answer, or the fallback for anything else.
func retry_delay(code: int, headers: PackedStringArray, fallback: float) -> float:
	if code != 429:
		return fallback
	for header: String in headers:
		if header.to_lower().begins_with("retry-after:"):
			return clampf(header.get_slice(":", 1).strip_edges().to_float(), fallback, MAX_RETRY_AFTER_SEC)
	return maxf(fallback, BACKOFF_INTERVAL_SEC)


## Code for a private server. It is only needed once, for the registration.
func set_access_code(code: String) -> void:
	var clean: String = _sanitize_label(code, "", MAX_ACCESS_CODE_LENGTH)
	if clean != _access_code and _current_token().is_empty():
		# Ignore the answer to an attempt with the old code and try again.
		_request_url = ""
		_sync_timer = 0.0
	_access_code = clean
	_code_needed = false
	_store_device_setting("code", _access_code)


func get_access_code() -> String:
	return _access_code


func _current_token() -> String:
	var account: Variant = _accounts.get(server_url)
	return str((account as Dictionary).get("token", "")) if account is Dictionary else ""


## Uses the player ID that the current server gave us, if there is one.
func _use_account() -> void:
	var account: Variant = _accounts.get(server_url)
	if account is Dictionary:
		player_id = _sanitize_id(str((account as Dictionary).get("player_id", "")))
		_set_gamestate_prop("player_id", player_id)
	_profile_synced = false


## Reads what this device knows about its servers.
func load_identity() -> void:
	var data: Dictionary = {}
	if FileAccess.file_exists(identity_path):
		var parser: JSON = JSON.new()
		if parser.parse(FileAccess.get_file_as_string(identity_path)) == OK and parser.data is Dictionary:
			data = parser.data
	_accounts = {}
	var raw_accounts: Variant = data.get("accounts")
	if raw_accounts is Dictionary:
		for url: Variant in raw_accounts:
			var raw: Variant = raw_accounts[url]
			if not (raw is Dictionary):
				continue
			var pid: String = _sanitize_id(str((raw as Dictionary).get("player_id", "")))
			var token: String = _sanitize_id(str((raw as Dictionary).get("token", "")))
			if not pid.is_empty() and not token.is_empty():
				_accounts[str(url)] = {"player_id": pid, "token": token}
	var settings: Variant = data.get("settings")
	_device_settings = settings if settings is Dictionary else {}
	var acks: Variant = data.get("acks")
	_inbox_acks = acks if acks is Dictionary else {}
	_inbox = _sanitize_inbox(data.get("inbox"))
	_inbox_credit = _clamp_number(data.get("credit"), MAX_INBOX_CREDIT)
	_access_code = _sanitize_label(_device_settings.get("code", ""), "", MAX_ACCESS_CODE_LENGTH)
	_identity_loaded = true


func save_identity() -> bool:
	if not _identity_loaded:
		return false
	var tmp_path: String = identity_path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("SharedWorldManager: cannot write %s (%d)" % [tmp_path, FileAccess.get_open_error()])
		return false
	file.store_string(JSON.stringify({
		"accounts": _accounts,
		"settings": _device_settings,
		"acks": _inbox_acks,
		"inbox": _inbox,
		"credit": _inbox_credit,
	}))
	file.close()
	FileAccess.set_unix_permissions(tmp_path, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	return DirAccess.rename_absolute(tmp_path, identity_path) == OK


func _store_device_setting(key: String, value: Variant) -> void:
	if not _identity_loaded or (_device_settings.has(key) and _device_settings[key] == value):
		return
	_device_settings[key] = value
	save_identity()


## The settings of the device win over those of a savegame; missing ones are adopted from it.
func _apply_device_settings() -> void:
	# During _ready no savegame is loaded, so there is nothing to adopt yet.
	var adopt: bool = is_node_ready()
	# Only an answer given on this device counts. Savegames can come from someone else, and up to
	# version 0.1 online play was on without asking (key "online").
	online_enabled = bool(_device_settings.get("opt_in", false))
	_set_gamestate_prop("online_enabled", online_enabled)
	if _device_settings.has("handle"):
		player_handle = _sanitize_handle(_device_settings["handle"])
		_set_gamestate_prop("player_handle", player_handle)
	elif adopt:
		_store_device_setting("handle", player_handle)
	if _device_settings.has("url"):
		server_url = _sanitize_server_url(str(_device_settings["url"]))
		if server_url.is_empty():
			server_url = _default_server_url()
		_set_gamestate_prop("server_url", server_url)
	elif adopt and not server_url.is_empty():
		_store_device_setting("url", _url_for_storage())
		_sync_timer = 0.0
	_use_account()


## The default address may change with an update, so it is stored as "no choice made".
func _url_for_storage() -> String:
	return "" if server_url == _default_server_url() else server_url


func _clamp_number(raw: Variant, limit: int) -> int:
	return clampi(int(raw), 0, limit) if _is_finite_number(raw) else 0


func _sanitize_inbox(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var counts: Dictionary = {}
	var raw_counts: Variant = (raw as Dictionary).get("counts")
	if raw_counts is Dictionary:
		for kind: String in ENCOUNTER_KINDS:
			var amount: int = _clamp_number((raw_counts as Dictionary).get(kind), MAX_INBOX_COUNT)
			if amount > 0:
				counts[kind] = amount
	if counts.is_empty():
		return {}
	var handles: Array[String] = []
	var raw_from: Variant = (raw as Dictionary).get("from")
	if raw_from is Array:
		for item: Variant in (raw_from as Array).slice(0, 5):
			handles.append(_sanitize_handle(item))
	return {"counts": counts, "dna": _clamp_number((raw as Dictionary).get("dna"), MAX_INBOX_DNA), "from": handles}


## Takes over what the server collected for us. Returns false for anything invalid or already known.
func ingest_inbox(raw: Dictionary) -> bool:
	var world: String = _sanitize_id(str(raw.get("world", "")))
	var up_to: int = _clamp_number(raw.get("up_to"), 9007199254740991)
	var fresh: Dictionary = _sanitize_inbox(raw)
	if world.is_empty() or fresh.is_empty() or up_to <= _clamp_number(_inbox_acks.get(world), 9007199254740991):
		return false
	var before: Array = [_inbox, _inbox_acks]
	var merged: Dictionary = fresh.duplicate(true)
	if not _inbox.is_empty():
		for kind: String in (_inbox["counts"] as Dictionary):
			merged["counts"][kind] = int(merged["counts"].get(kind, 0)) + int(_inbox["counts"][kind])
		merged["dna"] = mini(int(merged["dna"]) + int(_inbox["dna"]), MAX_INBOX_DNA)
		for handle: String in _inbox["from"]:
			if not merged["from"].has(handle) and merged["from"].size() < 5:
				merged["from"].append(handle)
	_inbox = merged
	_inbox_acks = _inbox_acks.duplicate()
	_inbox_acks.erase(world)
	_inbox_acks[world] = up_to
	while _inbox_acks.size() > MAX_INBOX_WORLDS:
		_inbox_acks.erase(_inbox_acks.keys()[0])
	# Confirm only what is safely on disk; otherwise the server sends it again.
	if not _persist():
		_inbox = before[0]
		_inbox_acks = before[1]
		return false
	_confirm_inbox = true
	inbox_received.emit(get_inbox())
	return true


func get_inbox() -> Dictionary:
	return _inbox.duplicate(true)


## Collects the reward. The game receives it with apply_inbox_credit().
func claim_inbox() -> Dictionary:
	if _inbox.is_empty():
		return {}
	var claimed: Dictionary = _inbox
	var old_credit: int = _inbox_credit
	_inbox = {}
	_inbox_credit = mini(old_credit + int(claimed["dna"]), MAX_INBOX_CREDIT)
	if not _persist():
		_inbox = claimed
		_inbox_credit = old_credit
		return {}
	return claimed


## Books collected DNA into the loaded game. Call it after loading and before the phase starts.
func apply_inbox_credit() -> int:
	var amount: int = _inbox_credit
	if amount <= 0:
		return 0
	# Cleared first, so a crash can never pay out twice.
	_inbox_credit = 0
	if not _persist():
		_inbox_credit = amount
		return 0
	var gs: Node = _get_gamestate()
	if gs != null:
		gs.call("add_dna", amount)
		gs.call("add_timeline_event", "Post aus der Shared World: +%d DNA" % amount)
	return amount


## "Deine Kreatur wurde 3-mal befreundet und einmal besucht"
func inbox_text(summary: Dictionary) -> String:
	var words: Dictionary = {"befriended": "befreundet", "gift": "beschenkt", "visited": "besucht", "defeated": "besiegt", "helped": "zu Hilfe gerufen"}
	var counts: Dictionary = summary.get("counts", {})
	var parts: PackedStringArray = PackedStringArray()
	for kind: String in words:
		var amount: int = int(counts.get(kind, 0))
		if amount > 0:
			parts.append(("einmal " if amount == 1 else "%d-mal " % amount) + str(words[kind]))
	if parts.is_empty():
		return ""
	var last: String = parts[parts.size() - 1]
	parts.remove_at(parts.size() - 1)
	return "Deine Kreatur wurde " + (", ".join(parts) + " und " if not parts.is_empty() else "") + last


## Tells the owner of another creature what happened to it. Unknown IDs, bots and repeats are ignored.
func report_encounter(target_id: String, kind: String, gift_dna: int = 0) -> bool:
	var clean_id: String = _sanitize_id(target_id)
	if not online_enabled or clean_id.is_empty() or clean_id == player_id or clean_id.begins_with("demo_"):
		return false
	var key: String = clean_id + ":" + kind
	if not ENCOUNTER_KINDS.has(kind) or _encounters_sent.has(key) or _encounter_queue.size() >= MAX_ENCOUNTER_QUEUE:
		return false
	_encounters_sent[key] = true
	var entry: Dictionary = {"target_id": clean_id, "kind": kind}
	if kind == "gift" and gift_dna > 0:
		entry["dna"] = gift_dna
	_encounter_queue.append({"body": entry, "tries": 0})
	_flush_encounters()
	return true


func _flush_encounters() -> void:
	if _exiting or is_headless or not online_enabled or not is_online or _encounter_in_flight:
		return
	# The server only accepts reports from players it already knows.
	if _encounter_queue.is_empty() or not _profile_synced or not is_inside_tree():
		return
	if Time.get_ticks_msec() * 0.001 < _encounter_wait_until:
		return
	_ensure_http_clients()
	var body: Dictionary = (_encounter_queue[0]["body"] as Dictionary).duplicate()
	body["player_id"] = player_id
	_encounter_in_flight = _encounter_http.request(
		server_url + "/v1/encounters", auth_headers(), HTTPClient.METHOD_POST, JSON.stringify(body)
	) == OK


func _on_encounter_completed(result: int, code: int, headers: PackedStringArray, _body: PackedByteArray) -> void:
	_encounter_in_flight = false
	if _exiting or _encounter_queue.is_empty():
		return
	_encounter_wait_until = Time.get_ticks_msec() * 0.001 + retry_delay(code, headers, 0.0)
	var entry: Dictionary = _encounter_queue[0]
	entry["tries"] = int(entry["tries"]) + 1
	var retry: bool = result != HTTPRequest.RESULT_SUCCESS or code in [401, 429] or code >= 500
	if retry and int(entry["tries"]) < MAX_ENCOUNTER_TRIES:
		return # The next sync tries again.
	_encounter_queue.pop_front()
	_flush_encounters()


## The server issues player ID and token. The ID from older savegames is not used there,
## because it was public and anybody could have claimed it.
func _on_register_completed(code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	var data: Variant = JSON.parse_string(body.get_string_from_utf8()) if body.size() < 4096 else null
	var answer: Dictionary = data if data is Dictionary else {}
	var pid: String = _sanitize_id(str(answer.get("player_id", "")))
	var token: String = _sanitize_id(str(answer.get("token", "")))
	if code == 200 and not pid.is_empty() and token.length() >= 32:
		_accounts[server_url] = {"player_id": pid, "token": token}
		while _accounts.size() > MAX_STORED_SERVERS:
			_accounts.erase(_accounts.keys()[0])
		save_identity()
		_use_account()
		sync_now()
		return
	_code_needed = code == 403 and str(answer.get("code", "")) == "access_code"
	_handle_network_failure()
	if _code_needed:
		_sync_timer = BACKOFF_INTERVAL_SEC
	else:
		_sync_timer = retry_delay(code, headers, _sync_timer)


func _persist() -> bool:
	return not _identity_loaded or save_identity()


func _present_count() -> int:
	var count: int = 0
	for peer: Dictionary in peers:
		if bool(peer.get("online", true)):
			count += 1
	return count

func set_online_enabled(enabled: bool) -> void:
	online_enabled = enabled
	_set_gamestate_prop("online_enabled", enabled)
	_store_device_setting("opt_in", enabled)
	if not enabled:
		_store_device_setting("reports", [])
		_announce_queue.clear()
		_cancel_in_flight()
		_retry_step = 0
		_ever_synced = false
		clear_online_peers()
		return
	_retry_step = 0
	_next_sync_delay = SYNC_INTERVAL_SEC
	_sync_timer = SYNC_INTERVAL_SEC
	if not is_headless and not _exiting:
		_ensure_http_clients()
		sync_now()


func has_online_data() -> bool:
	return not _current_token().is_empty()


## Turns online play off and lets the server forget this player. On failure the token is kept for another try.
func delete_online_data() -> void:
	set_online_enabled(false)
	if not has_online_data() or is_headless or not is_inside_tree():
		online_data_deleted.emit(not has_online_data())
		return
	var url: String = server_url
	var http: HTTPRequest = HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT_SEC * 2.0
	http.body_size_limit = MAX_RESPONSE_BYTES
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		http.queue_free()
		_on_forget_completed(url, code if result == HTTPRequest.RESULT_SUCCESS else 0)
	)
	var body: String = JSON.stringify({"player_id": player_id})
	if http.request(url + "/v1/forget", auth_headers(), HTTPClient.METHOD_POST, body) != OK:
		http.queue_free()
		_on_forget_completed(url, 0)


func _on_forget_completed(url: String, code: int) -> void:
	# 401: the server does not know the token any more, so there is nothing left to delete.
	var done: bool = code == 200 or code == 401
	if done:
		_accounts.erase(url)
		_encounter_queue.clear()
		if url == server_url:
			player_id = _generate_player_id()
			_set_gamestate_prop("player_id", player_id)
		save_identity()
	online_data_deleted.emit(done)


func set_server_url(url: String) -> void:
	var clean_url: String = _sanitize_server_url(url)
	if clean_url.is_empty():
		clean_url = _default_server_url()
	server_url = clean_url
	_set_gamestate_prop("server_url", server_url)
	_store_device_setting("url", _url_for_storage())
	_code_needed = false
	_use_account()


func set_player_handle(handle: String) -> void:
	player_handle = _sanitize_handle(handle)
	_set_gamestate_prop("player_handle", player_handle)
	_store_device_setting("handle", player_handle)


func sync_now() -> void:
	if _exiting or is_headless or not online_enabled or _sync_in_flight:
		return
	if not is_inside_tree():
		return
	if server_url.is_empty():
		server_url = _default_server_url()
	var clean_url: String = _sanitize_server_url(server_url)
	if clean_url.is_empty():
		_handle_network_failure()
		return
	server_url = clean_url
	_ensure_http_clients()
	if _sync_http == null or not is_instance_valid(_sync_http):
		return
	_sync_is_register = _current_token().is_empty()
	if _sync_is_register:
		var wish: Dictionary = {"access_code": _access_code}
		_request_url = server_url
		_finish_sync_request(_sync_http.request(
			server_url + "/v1/register", auth_headers(), HTTPClient.METHOD_POST, JSON.stringify(wish)
		))
		return
	var payload: Dictionary = _build_presence_payload()
	payload["inbox_acks"] = _inbox_acks
	_sync_is_observe = not _game_live
	if _sync_is_observe:
		payload["observe"] = true
	var body_str: String = JSON.stringify(payload)
	_request_url = server_url
	_finish_sync_request(_sync_http.request(server_url + "/v1/presence/sync", auth_headers(), HTTPClient.METHOD_POST, body_str))


func _finish_sync_request(err: Error) -> void:
	if err == OK:
		_sync_in_flight = true
		if not is_online and not _ever_synced:
			connection_changed.emit(false, 0)
	else:
		_sync_in_flight = false
		_handle_network_failure()


func ingest_world_snapshot(payload: Dictionary) -> bool:
	if not online_enabled:
		return false
	if payload.is_empty():
		return false
	if payload.has("ok"):
		var ok_val: Variant = payload.get("ok", false)
		if typeof(ok_val) != TYPE_BOOL or not (ok_val as bool):
			return false
	if payload.has("peers") and not (payload.get("peers", null) is Array):
		return false

	var clean_peers: Array[Dictionary] = []
	var seen_pids: Dictionary = {}
	var raw_peers_var: Variant = payload.get("peers", [])
	if raw_peers_var is Array:
		var raw_peers: Array = raw_peers_var
		var scan_limit: int = mini(raw_peers.size(), MAX_PEER_SCAN)
		for i: int in range(scan_limit):
			if clean_peers.size() >= MAX_PEERS:
				break
			var item: Variant = raw_peers[i]
			if not (item is Dictionary):
				continue
			var clean_peer: Dictionary = _sanitize_peer(item as Dictionary)
			if clean_peer.is_empty():
				continue
			var pid: String = str(clean_peer.get("player_id", ""))
			if pid.is_empty() or pid == player_id or seen_pids.has(pid):
				continue
			seen_pids[pid] = true
			clean_peers.append(clean_peer)

	var new_event_texts: Array[String] = []
	var raw_events_var: Variant = payload.get("world_events", [])
	if raw_events_var is Array:
		var raw_events: Array = raw_events_var
		var ev_limit: int = mini(raw_events.size(), MAX_EVENT_SCAN)
		for i: int in range(ev_limit):
			var ev_item: Variant = raw_events[i]
			if not (ev_item is Dictionary):
				continue
			var clean_ev: Dictionary = _sanitize_world_event(ev_item as Dictionary)
			if clean_ev.is_empty():
				continue
			var ev_id: String = str(clean_ev.get("id", ""))
			if ev_id.is_empty() or _seen_event_ids.has(ev_id):
				continue
			_mark_event_seen(ev_id)
			world_events.append(clean_ev)
			while world_events.size() > MAX_WORLD_EVENTS:
				world_events.pop_front()
			new_event_texts.append(str(clean_ev.get("text", "")))

	is_online = true
	peers = clean_peers
	connection_changed.emit(is_online, _present_count())
	peers_updated.emit(peers.duplicate(true))
	for ev_text: String in new_event_texts:
		world_event_received.emit(ev_text)
	if payload.get("inbox") is Dictionary:
		ingest_inbox(payload["inbox"] as Dictionary)
	return true


func clear_online_peers() -> void:
	var changed: bool = is_online or not peers.is_empty()
	is_online = false
	peers.clear()
	if changed:
		connection_changed.emit(false, 0)
		peers_updated.emit([])


func get_online_count() -> int:
	return (_present_count() + 1) if (is_online and online_enabled) else 0


func announce_graduation(new_stage_or_key: Variant, _trait_val: Variant = null) -> void:
	if _exiting or is_headless or not online_enabled or not is_online:
		return
	var stage_int: int = -1
	var stage_key: String = "cell"
	if typeof(new_stage_or_key) == TYPE_INT:
		stage_int = int(new_stage_or_key)
		stage_key = _stage_int_to_key(stage_int)
	elif typeof(new_stage_or_key) == TYPE_STRING:
		stage_key = _sanitize_stage_key(new_stage_or_key, "cell")
		match stage_key:
			"cell":
				stage_int = 2
			"creature":
				stage_int = 3
			"tribal":
				stage_int = 4
			"civ":
				stage_int = 5
			"space":
				stage_int = 6
	var stage_label: String = _get_stage_name(stage_int) if stage_int >= 0 else stage_key.capitalize()
	var event_text: String = "%s betritt %s!" % [player_handle, stage_label]
	var payload: Dictionary = {
		"player_id": player_id,
		"handle": player_handle,
		"species_name": _get_gamestate_label("species_name", "Gloopito", MAX_NAME_LENGTH),
		"stage": stage_key,
		"text": event_text,
	}
	if _announce_queue.size() >= MAX_ANNOUNCE_QUEUE:
		_announce_queue.pop_front()
	_announce_queue.append(payload)
	_flush_announce_queue()


func get_online_peers_for_stage(stage_key: String, max_count: int = 8) -> Array[Dictionary]:
	if not is_online or not online_enabled or max_count <= 0:
		return []
	var target_key: String = _sanitize_stage_key(stage_key, "cell")
	var target_rank: int = int(STAGE_ORDER.get(target_key, 0))
	var sorted_peers: Array[Dictionary] = []
	for p: Dictionary in peers:
		sorted_peers.append(p.duplicate(true))
	sorted_peers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_rank: int = int(STAGE_ORDER.get(str(a.get("stage", "cell")), 0))
		var b_rank: int = int(STAGE_ORDER.get(str(b.get("stage", "cell")), 0))
		var a_ready: bool = a_rank >= target_rank
		var b_ready: bool = b_rank >= target_rank
		if a_ready != b_ready:
			return a_ready
		if a_ready:
			var a_exact: bool = (a_rank == target_rank)
			var b_exact: bool = (b_rank == target_rank)
			if a_exact != b_exact:
				return a_exact
		if a_rank != b_rank:
			return a_rank > b_rank
		var a_present: bool = bool(a.get("online", true))
		if a_present != bool(b.get("online", true)):
			return a_present
		return str(a.get("player_id", "")) < str(b.get("player_id", ""))
	)
	var limit: int = mini(sorted_peers.size(), maxi(0, max_count))
	var out: Array[Dictionary] = []
	for i: int in range(limit):
		out.append(sorted_peers[i])
	return out


func pick_stage_rival(stage_key: String, slot_index: int) -> Dictionary:
	if not is_online or not online_enabled or slot_index < 0:
		return {}
	var ranked: Array[Dictionary] = get_online_peers_for_stage(stage_key, MAX_PEERS)
	if slot_index >= ranked.size():
		return {}
	var peer: Dictionary = ranked[slot_index]
	var pid: String = str(peer.get("player_id", ""))
	var diet: String = str(peer.get("diet", "omnivore"))
	var sp_name: String = str(peer.get("species_name", "Gloopito"))
	var bundle_var: Variant = peer.get("dna_bundle", {})
	var bundle: Dictionary = (bundle_var as Dictionary).duplicate(true) if bundle_var is Dictionary else {}
	var picked_dna: Dictionary = _pick_dna_for_stage(bundle, stage_key, pid, diet, sp_name)
	var col_var: Variant = peer.get("color", UITheme.ACCENT_GREEN)
	var display_color: Color = col_var as Color if col_var is Color else UITheme.ACCENT_GREEN
	return {
		"is_online_player": true,
		"is_present": bool(peer.get("online", true)),
		"player_id": pid,
		"handle": str(peer.get("handle", "@Spieler")),
		"species_name": sp_name,
		"planet_name": str(peer.get("planet_name", "Gloopia")),
		"stage": str(peer.get("stage", "cell")),
		"trait": str(peer.get("trait", "green")),
		"diet": diet,
		"city_style": str(peer.get("city_style", "religious")),
		"dna": picked_dna,
		"dna_bundle": bundle,
		"color": display_color,
	}


func get_status_badge() -> Dictionary:
	if is_online and online_enabled:
		var count: int = _present_count()
		return {
			"online": true,
			"connecting": false,
			"enabled": true,
			"count": count,
			"label": "Online (%d)" % (count + 1),
			"color": UITheme.ACCENT_GREEN,
		}
	if online_enabled and _sync_in_flight and not _ever_synced:
		return {
			"online": false,
			"connecting": true,
			"enabled": true,
			"count": 0,
			"label": "Verbinde…",
			"color": UITheme.ACCENT_CYAN,
		}
	if online_enabled:
		return {
			"online": false,
			"connecting": false,
			"enabled": true,
			"count": 0,
			"label": "Zugangscode nötig" if _code_needed else "Offline · Bots",
			"code_needed": _code_needed,
			"color": UITheme.ACCENT_AMBER,
		}
	return {
		"online": false,
		"connecting": false,
		"enabled": false,
		"count": 0,
		"label": "Nur Bots",
		"color": UITheme.TEXT_MUTED,
	}


func _ensure_http_clients() -> void:
	if _exiting or is_headless or not is_inside_tree():
		return
	if _sync_http == null or not is_instance_valid(_sync_http):
		_sync_http = HTTPRequest.new()
		_sync_http.name = "SharedWorldSyncHTTP"
		_sync_http.timeout = REQUEST_TIMEOUT_SEC
		_sync_http.body_size_limit = MAX_RESPONSE_BYTES
		_sync_http.request_completed.connect(_on_sync_completed)
		add_child(_sync_http)
	if _announce_http == null or not is_instance_valid(_announce_http):
		_announce_http = HTTPRequest.new()
		_announce_http.name = "SharedWorldAnnounceHTTP"
		_announce_http.timeout = REQUEST_TIMEOUT_SEC
		_announce_http.body_size_limit = MAX_RESPONSE_BYTES
		_announce_http.request_completed.connect(_on_announce_completed)
		add_child(_announce_http)
	if _encounter_http == null or not is_instance_valid(_encounter_http):
		_encounter_http = HTTPRequest.new()
		_encounter_http.name = "SharedWorldEncounterHTTP"
		_encounter_http.timeout = REQUEST_TIMEOUT_SEC
		_encounter_http.body_size_limit = MAX_RESPONSE_BYTES
		_encounter_http.request_completed.connect(_on_encounter_completed)
		add_child(_encounter_http)


func _free_http_node(node: HTTPRequest, cb: Callable) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.request_completed.is_connected(cb):
		node.request_completed.disconnect(cb)
	node.cancel_request()
	if node.get_parent() == self:
		remove_child(node)
	node.free()


func _cancel_in_flight() -> void:
	if _sync_http != null and is_instance_valid(_sync_http):
		_sync_http.cancel_request()
	if _announce_http != null and is_instance_valid(_announce_http):
		_announce_http.cancel_request()
	if _encounter_http != null and is_instance_valid(_encounter_http):
		_encounter_http.cancel_request()
	_sync_in_flight = false
	_announce_in_flight = false
	_encounter_in_flight = false


func _flush_announce_queue() -> void:
	if _exiting or is_headless or not online_enabled or not is_online:
		return
	if _announce_in_flight or _announce_queue.is_empty():
		return
	if not is_inside_tree():
		return
	var clean_url: String = _sanitize_server_url(server_url)
	if clean_url.is_empty():
		return
	_ensure_http_clients()
	if _announce_http == null or not is_instance_valid(_announce_http):
		return
	var payload: Dictionary = _announce_queue.pop_front()
	var body_str: String = JSON.stringify(payload)
	var err: Error = _announce_http.request(clean_url + "/v1/events/announce", auth_headers(), HTTPClient.METHOD_POST, body_str)
	if err == OK:
		_announce_in_flight = true
	else:
		_announce_in_flight = false


func _on_sync_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	_sync_in_flight = false
	if _exiting or not online_enabled:
		return
	if _request_url != server_url:
		# The address changed meanwhile; this answer belongs to the old server.
		_sync_timer = 0.0
		return
	if result != HTTPRequest.RESULT_SUCCESS:
		_handle_network_failure()
		return
	if _sync_is_register:
		_on_register_completed(response_code, headers, body)
		return
	if response_code == 429:
		# The world we know stays as it is until the server wants to hear from us again.
		if not is_online:
			_handle_network_failure()
		_next_sync_delay = SYNC_INTERVAL_SEC
		_sync_timer = retry_delay(response_code, headers, RETRY_INTERVALS_SEC[0])
		return
	# A proxy may answer 401 as well, so look for the code of our server.
	if response_code == 401 and body.get_string_from_utf8().contains("unknown_token"):
		_accounts.erase(server_url)
		save_identity()
		if not _registered_again:
			_registered_again = true
			_sync_timer = 0.0
			return
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_handle_network_failure()
		return
	if body.is_empty() or body.size() > MAX_RESPONSE_BYTES:
		_handle_network_failure()
		return
	var text: String = body.get_string_from_utf8()
	if text.is_empty():
		_handle_network_failure()
		return
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		_handle_network_failure()
		return
	var ok: bool = ingest_world_snapshot(parser.data as Dictionary)
	if ok:
		_retry_step = 0
		_registered_again = false
		_ever_synced = true
		_next_sync_delay = SYNC_INTERVAL_SEC
		_sync_timer = SYNC_INTERVAL_SEC
		if _confirm_inbox:
			_confirm_inbox = false
			_sync_timer = 1.0
		if not _sync_is_observe:
			_profile_synced = true
		elif _game_live:
			# The game started while this request was on its way.
			_sync_timer = 0.0
		_flush_announce_queue()
		_flush_encounters()
		flush_reports()
	else:
		_handle_network_failure()


func _on_announce_completed(_result: int, _response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_announce_in_flight = false
	if _exiting or not online_enabled or not is_online:
		return
	if not _announce_queue.is_empty():
		_flush_announce_queue()


func _handle_network_failure() -> void:
	clear_online_peers()
	var step_idx: int = clampi(_retry_step, 0, RETRY_INTERVALS_SEC.size() - 1)
	var delay: float = RETRY_INTERVALS_SEC[step_idx]
	_retry_step = mini(_retry_step + 1, RETRY_INTERVALS_SEC.size() - 1)
	_next_sync_delay = delay
	_sync_timer = delay


func _build_presence_payload() -> Dictionary:
	var gs: Node = _get_gamestate()
	var cur_stage_int: int = _get_gamestate_int("current_stage", 2)
	var stage_key: String = _stage_int_to_key(cur_stage_int)
	if cur_stage_int == 0 or cur_stage_int == 1:
		var prev_int: int = _get_gamestate_int("previous_stage", 2)
		if prev_int >= 2 and prev_int <= 6:
			stage_key = _stage_int_to_key(prev_int)
	elif cur_stage_int == 7:
		var ret_int: int = _get_gamestate_int("editor_return_stage", 2)
		if ret_int >= 2 and ret_int <= 6:
			stage_key = _stage_int_to_key(ret_int)

	var species_name_str: String = _get_gamestate_label("species_name", "Gloopito", MAX_NAME_LENGTH)
	var planet_name_str: String = _get_gamestate_label("planet_name", "Gloopia", MAX_NAME_LENGTH)
	var starter_diet_str: String = _sanitize_diet(_get_gamestate_label("starter_diet", "herbivore", 16), "herbivore")

	var dna_bundle: Dictionary = {}
	if gs != null and gs.has_method("get_dna_for_mode"):
		for mode_key: String in CreatureDNA.VALID_MODES:
			var raw_mode_var: Variant = gs.call("get_dna_for_mode", mode_key)
			if raw_mode_var is Dictionary and not (raw_mode_var as Dictionary).is_empty():
				var copy_d: Dictionary = (raw_mode_var as Dictionary).duplicate(true)
				copy_d["mode"] = mode_key
				dna_bundle[mode_key] = CreatureDNA.sanitize(copy_d)

	var trait_str: String = _resolve_player_trait(gs, stage_key, starter_diet_str)
	var diet_str: String = starter_diet_str
	var stats_source_key: String = "cell" if stage_key == "cell" else "creature"
	if dna_bundle.has(stats_source_key):
		var st: Dictionary = CreatureDNA.compute_stats(dna_bundle[stats_source_key] as Dictionary)
		diet_str = _sanitize_diet(st.get("diet", starter_diet_str), starter_diet_str)

	var city_style_str: String = _city_style_from_trait(trait_str)
	var color_hex: String = _trait_default_hex(trait_str)
	if dna_bundle.has(stats_source_key):
		var cols_var: Variant = (dna_bundle[stats_source_key] as Dictionary).get("colors", {})
		if cols_var is Dictionary:
			var base_hex: String = _extract_hex_string((cols_var as Dictionary).get("base", ""), "")
			if not base_hex.is_empty():
				color_hex = base_hex

	return {
		"player_id": player_id,
		"handle": player_handle,
		"species_name": species_name_str,
		"planet_name": planet_name_str,
		"stage": stage_key,
		"trait": trait_str,
		"diet": diet_str,
		"city_style": city_style_str,
		"color": color_hex,
		"dna_bundle": dna_bundle,
	}


func _sanitize_peer(raw: Dictionary) -> Dictionary:
	var pid_raw: Variant = raw.get("player_id", null)
	if typeof(pid_raw) != TYPE_STRING:
		return {}
	var clean_pid: String = _sanitize_id(pid_raw as String)
	if clean_pid.is_empty():
		return {}

	var clean_handle: String = _sanitize_handle(raw.get("handle", "@Spieler"))
	var clean_species: String = _sanitize_label(raw.get("species_name", "Gloopito"), "Gloopito", MAX_NAME_LENGTH)
	var clean_planet: String = _sanitize_label(raw.get("planet_name", "Gloopia"), "Gloopia", MAX_NAME_LENGTH)
	var clean_stage: String = _sanitize_stage_key(raw.get("stage", "cell"), "cell")
	var clean_trait: String = _sanitize_trait(raw.get("trait", "green"), "green")
	var clean_diet: String = _sanitize_diet(raw.get("diet", "omnivore"), "omnivore")
	var default_city: String = _city_style_from_trait(clean_trait)
	var clean_city: String = _sanitize_city_style(raw.get("city_style", default_city), default_city)

	var clean_bundle: Dictionary = {}
	var bundle_raw: Variant = raw.get("dna_bundle", null)
	if bundle_raw is Dictionary:
		var bundle_dict: Dictionary = bundle_raw as Dictionary
		for mode_key: String in CreatureDNA.VALID_MODES:
			var entry_var: Variant = bundle_dict.get(mode_key, null)
			if not (entry_var is Dictionary):
				continue
			var entry_copy: Dictionary = (entry_var as Dictionary).duplicate(true)
			entry_copy["mode"] = mode_key
			var sanitized_dna: Dictionary = CreatureDNA.sanitize(entry_copy)
			sanitized_dna["mode"] = mode_key
			sanitized_dna["name"] = _sanitize_label(sanitized_dna.get("name", clean_species), clean_species, MAX_NAME_LENGTH)
			clean_bundle[mode_key] = sanitized_dna

	var single_dna_raw: Variant = raw.get("dna", null)
	if single_dna_raw is Dictionary:
		var s_copy: Dictionary = (single_dna_raw as Dictionary).duplicate(true)
		var s_sanitized: Dictionary = CreatureDNA.sanitize(s_copy)
		var s_mode: String = str(s_sanitized.get("mode", "creature"))
		if not clean_bundle.has(s_mode):
			s_sanitized["name"] = _sanitize_label(s_sanitized.get("name", clean_species), clean_species, MAX_NAME_LENGTH)
			clean_bundle[s_mode] = s_sanitized

	var display_color: Color = _extract_peer_color(raw.get("color", null), clean_bundle, clean_stage, clean_trait)
	return {
		"player_id": clean_pid,
		"online": not (raw.get("online") is bool) or bool(raw["online"]),
		"handle": clean_handle,
		"species_name": clean_species,
		"planet_name": clean_planet,
		"stage": clean_stage,
		"trait": clean_trait,
		"diet": clean_diet,
		"city_style": clean_city,
		"dna_bundle": clean_bundle,
		"color": display_color,
	}


func _sanitize_world_event(raw: Dictionary) -> Dictionary:
	var text_str: String = _sanitize_label(raw.get("text", ""), "", MAX_EVENT_TEXT_LENGTH)
	if text_str.is_empty():
		return {}
	var ev_id: String = _sanitize_id(str(raw.get("id", "")))
	var ts_raw: Variant = raw.get("created_at", raw.get("timestamp", 0))
	var ts_val: int = 0
	if typeof(ts_raw) == TYPE_INT:
		ts_val = clampi(ts_raw as int, 0, 4102444800)
	elif typeof(ts_raw) == TYPE_FLOAT and is_finite(ts_raw as float):
		ts_val = int(clampf(ts_raw as float, 0.0, 4102444800.0))
	if ev_id.is_empty():
		ev_id = "ev_%d_%d" % [text_str.hash(), ts_val]
	var ev_handle: String = _sanitize_handle(raw.get("handle", "@Spieler")) if raw.has("handle") else ""
	var ev_stage: String = _sanitize_stage_key(raw.get("stage", ""), "") if raw.has("stage") else ""
	return {
		"id": ev_id,
		"text": text_str,
		"handle": ev_handle,
		"stage": ev_stage,
		"created_at": ts_val,
	}


func _mark_event_seen(ev_id: String) -> void:
	_seen_event_ids[ev_id] = true
	_seen_event_order.append(ev_id)
	while _seen_event_order.size() > MAX_SEEN_EVENT_IDS:
		var oldest: String = _seen_event_order.pop_front()
		_seen_event_ids.erase(oldest)


func _pick_dna_for_stage(bundle: Dictionary, stage_key: String, pid: String, diet: String, sp_name: String) -> Dictionary:
	var norm: String = stage_key.strip_edges().to_lower()
	var candidates: Array[String] = []
	match norm:
		"cell":
			candidates = ["cell", "creature"]
		"creature":
			candidates = ["creature", "outfit", "cell"]
		"tribal":
			candidates = ["outfit", "creature", "cell"]
		"civ":
			candidates = ["vehicle", "building", "creature"]
		"space":
			candidates = ["spaceship", "vehicle", "creature"]
		"outfit":
			candidates = ["outfit", "creature", "cell"]
		"vehicle":
			candidates = ["vehicle", "spaceship", "creature"]
		"building":
			candidates = ["building", "vehicle", "creature"]
		"spaceship":
			candidates = ["spaceship", "vehicle", "creature"]
		_:
			candidates = ["creature", "cell"]

	for mode_key: String in candidates:
		if bundle.has(mode_key) and bundle[mode_key] is Dictionary:
			var picked: Dictionary = CreatureDNA.sanitize((bundle[mode_key] as Dictionary).duplicate(true))
			picked["name"] = sp_name
			return picked

	var fallback_mode: String = candidates[0] if CreatureDNA.VALID_MODES.has(candidates[0]) else "creature"
	var seed_val: int = absi((pid + ":" + fallback_mode).hash())
	var generated: Dictionary = CreatureDNA.generate_random_species(seed_val, fallback_mode, diet)
	generated["name"] = sp_name
	return CreatureDNA.sanitize(generated)


func _resolve_player_trait(gs: Node, stage_key: String, starter_diet_str: String) -> String:
	if gs != null and _has_prop(gs, "consequence_history"):
		var ch_var: Variant = gs.get("consequence_history")
		if ch_var is Dictionary:
			var ch: Dictionary = ch_var as Dictionary
			var lookup_keys: Array[String] = [stage_key, "civ", "tribal", "creature", "cell"]
			for k: String in lookup_keys:
				if ch.has(k):
					var tv: Variant = ch[k]
					if typeof(tv) == TYPE_INT:
						var ti: int = tv as int
						if ti == 0:
							return "red"
						if ti == 1:
							return "green"
						if ti == 2:
							return "blue"
					elif typeof(tv) == TYPE_FLOAT and is_finite(tv as float):
						var tf: int = int(tv as float)
						if tf == 0:
							return "red"
						if tf == 1:
							return "green"
						if tf == 2:
							return "blue"
	return "red" if starter_diet_str == "carnivore" else "green"


func _city_style_from_trait(trait_str: String) -> String:
	match trait_str:
		"red":
			return "military"
		"blue":
			return "economic"
		_:
			return "religious"


func _trait_default_hex(trait_str: String) -> String:
	match trait_str:
		"red":
			return "#f25c54"
		"blue":
			return "#44a6ff"
		_:
			return "#2ed9b8"


func _extract_peer_color(raw_col: Variant, bundle: Dictionary, stage_key: String, trait_str: String) -> Color:
	var direct_hex: String = _extract_hex_string(raw_col, "")
	if not direct_hex.is_empty():
		return _safe_color_from_hex(direct_hex, _trait_default_hex(trait_str))
	var mode_order: Array[String] = []
	match stage_key:
		"cell":
			mode_order = ["cell", "creature"]
		"tribal":
			mode_order = ["outfit", "creature", "cell"]
		"civ":
			mode_order = ["vehicle", "building", "creature"]
		"space":
			mode_order = ["spaceship", "vehicle", "creature"]
		_:
			mode_order = ["creature", "outfit", "cell"]
	for m: String in mode_order:
		if bundle.has(m) and bundle[m] is Dictionary:
			var cols_var: Variant = (bundle[m] as Dictionary).get("colors", {})
			if cols_var is Dictionary:
				var base_hex: String = _extract_hex_string((cols_var as Dictionary).get("base", ""), "")
				if not base_hex.is_empty():
					return _safe_color_from_hex(base_hex, _trait_default_hex(trait_str))
	return _safe_color_from_hex(_trait_default_hex(trait_str), "#2ed9b8")


func _extract_hex_string(raw_col: Variant, fallback: String) -> String:
	if raw_col is Color:
		var c: Color = raw_col as Color
		if is_finite(c.r) and is_finite(c.g) and is_finite(c.b):
			var clamped: Color = Color(clampf(c.r, 0.0, 1.0), clampf(c.g, 0.0, 1.0), clampf(c.b, 0.0, 1.0), 1.0)
			return "#" + clamped.to_html(false)
		return fallback
	if typeof(raw_col) == TYPE_STRING:
		var s: String = (raw_col as String).strip_edges()
		if _is_valid_hex_color(s):
			return s
		return fallback
	if raw_col is Array:
		var arr: Array = raw_col as Array
		if arr.size() >= 3 and _is_finite_number(arr[0]) and _is_finite_number(arr[1]) and _is_finite_number(arr[2]):
			var col: Color = Color(
				clampf(float(arr[0]), 0.0, 1.0),
				clampf(float(arr[1]), 0.0, 1.0),
				clampf(float(arr[2]), 0.0, 1.0),
				1.0
			)
			return "#" + col.to_html(false)
	return fallback


func _safe_color_from_hex(hex_str: String, fallback_hex: String) -> Color:
	var use_hex: String = hex_str if _is_valid_hex_color(hex_str) else fallback_hex
	var c: Color = Color.html(use_hex)
	return Color(
		clampf(c.r, 0.0, 1.0) if is_finite(c.r) else 0.18,
		clampf(c.g, 0.0, 1.0) if is_finite(c.g) else 0.85,
		clampf(c.b, 0.0, 1.0) if is_finite(c.b) else 0.72,
		1.0
	)


func _is_valid_hex_color(s: String) -> bool:
	var slen: int = s.length()
	if not s.begins_with("#") or (slen != 4 and slen != 7 and slen != 9):
		return false
	for i: int in range(1, slen):
		var c: int = s.unicode_at(i)
		var is_digit: bool = c >= 48 and c <= 57
		var is_upper: bool = c >= 65 and c <= 70
		var is_lower: bool = c >= 97 and c <= 102
		if not (is_digit or is_upper or is_lower):
			return false
	return true


func _is_finite_number(v: Variant) -> bool:
	var vt: int = typeof(v)
	if vt == TYPE_INT:
		return true
	if vt == TYPE_FLOAT:
		return is_finite(v as float)
	return false


func _sanitize_handle(raw: Variant) -> String:
	if typeof(raw) != TYPE_STRING:
		return "@Spieler"
	var src: String = raw as String
	var filtered: String = ""
	var scan_limit: int = mini(src.length(), MAX_HANDLE_LENGTH * 4)
	for i: int in range(scan_limit):
		var code: int = src.unicode_at(i)
		if code <= 32 or code == 127:
			continue
		filtered += src[i]
	while filtered.begins_with("@"):
		filtered = filtered.substr(1)
	if filtered.is_empty():
		return "@Spieler"
	var out: String = "@" + filtered
	if out.length() > MAX_HANDLE_LENGTH:
		out = out.substr(0, MAX_HANDLE_LENGTH)
	if out.length() < 2:
		return "@Spieler"
	return out


func _sanitize_id(raw: String) -> String:
	var filtered: String = ""
	var scan_limit: int = mini(raw.length(), MAX_ID_LENGTH * 2)
	for i: int in range(scan_limit):
		if filtered.length() >= MAX_ID_LENGTH:
			break
		var code: int = raw.unicode_at(i)
		var is_upper: bool = code >= 65 and code <= 90
		var is_lower: bool = code >= 97 and code <= 122
		var is_digit: bool = code >= 48 and code <= 57
		var is_sep: bool = code == 95 or code == 45 # '_' or '-'
		if is_upper or is_lower or is_digit or is_sep:
			filtered += raw[i]
	return filtered


func _sanitize_label(raw: Variant, fallback: String, max_len: int) -> String:
	if typeof(raw) != TYPE_STRING:
		return fallback
	var s: String = raw as String
	var filtered: String = ""
	var scan_limit: int = mini(s.length(), max_len * 4)
	for i: int in range(scan_limit):
		var code: int = s.unicode_at(i)
		if code < 32 or code == 127:
			continue
		filtered += s[i]
	var cleaned: String = filtered.strip_edges()
	if cleaned.length() > max_len:
		cleaned = cleaned.substr(0, max_len).strip_edges()
	return cleaned if not cleaned.is_empty() else fallback


func _sanitize_stage_key(raw: Variant, fallback: String) -> String:
	if typeof(raw) == TYPE_STRING:
		var k: String = (raw as String).strip_edges().to_lower()
		if STAGE_ORDER.has(k):
			return k
	return fallback


func _sanitize_trait(raw: Variant, fallback: String) -> String:
	if typeof(raw) == TYPE_STRING:
		var t: String = (raw as String).strip_edges().to_lower()
		if VALID_TRAITS.has(t):
			return t
	return fallback


func _sanitize_diet(raw: Variant, fallback: String) -> String:
	if typeof(raw) == TYPE_STRING:
		var d: String = (raw as String).strip_edges().to_lower()
		if VALID_DIETS.has(d):
			return d
	return fallback


func _sanitize_city_style(raw: Variant, fallback: String) -> String:
	if typeof(raw) == TYPE_STRING:
		var c: String = (raw as String).strip_edges().to_lower()
		if VALID_CITY_STYLES.has(c):
			return c
	return fallback


func _sanitize_server_url(raw_url: String) -> String:
	var filtered: String = ""
	var scan_limit: int = mini(raw_url.length(), MAX_URL_LENGTH * 2)
	for i: int in range(scan_limit):
		var code: int = raw_url.unicode_at(i)
		if code < 32 or code == 127:
			continue
		filtered += raw_url[i]
	var cleaned: String = filtered.strip_edges()
	while cleaned.ends_with("/"):
		cleaned = cleaned.substr(0, cleaned.length() - 1)
	if cleaned.is_empty() or cleaned.length() > MAX_URL_LENGTH:
		return ""
	var low: String = cleaned.to_lower()
	var scheme_len: int = 0
	if low.begins_with("http://"):
		scheme_len = 7
		cleaned = "http://" + cleaned.substr(7)
	elif low.begins_with("https://"):
		scheme_len = 8
		cleaned = "https://" + cleaned.substr(8)
	else:
		return ""
	var rest: String = cleaned.substr(scheme_len)
	if rest.is_empty() or rest.begins_with("/") or rest.contains(" ") or rest.contains("\t") or rest.contains("?") or rest.contains("#") or rest.contains("@"):
		return ""
	return cleaned


func _default_server_url() -> String:
	# The address of the public server is built in with this one project setting.
	var built_in: String = _sanitize_server_url(str(ProjectSettings.get_setting("gloop/online/server_url", "")))
	if not built_in.is_empty():
		return built_in
	return DEFAULT_ANDROID_URL if OS.get_name() == "Android" else DEFAULT_DESKTOP_URL


func _generate_player_id() -> String:
	var a: int = _rng.randi()
	var b: int = _rng.randi()
	return "glp_%08x%08x" % [a, b]


func _stage_int_to_key(stage_val: int) -> String:
	match stage_val:
		2:
			return "cell"
		3:
			return "creature"
		4:
			return "tribal"
		5:
			return "civ"
		6:
			return "space"
		_:
			return "cell"


func _get_stage_name(stage_val: int) -> String:
	var gs: Node = _get_gamestate()
	if gs != null:
		var scr: Script = gs.get_script() as Script
		if scr != null:
			var const_map: Dictionary = scr.get_script_constant_map()
			var names_var: Variant = const_map.get("STAGE_NAMES", null)
			if names_var is Dictionary and (names_var as Dictionary).has(stage_val):
				return str((names_var as Dictionary)[stage_val])
	return str(_FALLBACK_STAGE_NAMES.get(stage_val, "Phase 1: Zellphase"))


func _get_gamestate() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var root: Window = (ml as SceneTree).root
		if root != null and is_instance_valid(root):
			var gs: Node = root.get_node_or_null("GameState")
			if gs != null and is_instance_valid(gs):
				return gs
	return null


func _has_prop(obj: Object, prop_name: String) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for p: Dictionary in obj.get_property_list():
		if str(p.get("name", "")) == prop_name:
			return true
	return false


func _set_gamestate_prop(prop_name: String, val: Variant) -> void:
	var gs: Node = _get_gamestate()
	if gs != null and _has_prop(gs, prop_name):
		gs.set(prop_name, val)


func _get_gamestate_int(prop_name: String, fallback: int) -> int:
	var gs: Node = _get_gamestate()
	if gs != null and _has_prop(gs, prop_name):
		var v: Variant = gs.get(prop_name)
		if typeof(v) == TYPE_INT:
			return v as int
		if typeof(v) == TYPE_FLOAT and is_finite(v as float):
			return int(v as float)
	return fallback


func _get_gamestate_label(prop_name: String, fallback: String, max_len: int) -> String:
	var gs: Node = _get_gamestate()
	if gs != null and _has_prop(gs, prop_name):
		var v: Variant = gs.get(prop_name)
		if typeof(v) == TYPE_STRING:
			return _sanitize_label(v as String, fallback, max_len)
	return fallback
