extends Node
## Spielt Effekte und Musik aus assets/audio (erzeugt von tools/audio/make_audio.py).
## Melodien und Effekte teilen den Tonvorrat D E Fis A H und passen so zu jeder Phasenmusik.
## Musik folgt GameState.current_stage von selbst; Ebene B wächst mit der Intensität.

const _SFX_DIR: String = "res://assets/audio/sfx/"
const _MUSIC_DIR: String = "res://assets/audio/music/"
const _BUS_MUSIC: StringName = &"Music"
const _BUS_SFX: StringName = &"SFX"
const _MAX_PLAYERS: int = 14
const _OUTPUT_CLAMP: float = 0.98
const _LIMIT_KNEE: float = 0.65

## Varianten, Tonhöhenstreuung, Vorrang. Gestimmte Klänge streuen nur um wenige Cent.
const _SFX: Dictionary = {
	"click": [4, 0.06, 0],
	"undo": [2, 0.03, 0],
	"eat_plant": [4, 0.003, 0],
	"eat_meat": [4, 0.003, 0],
	"bite": [4, 0.09, 0],
	"dodge": [3, 0.08, 0],
	"snap": [3, 0.05, 0],
	"snap_center": [1, 0.003, 0],
	"delete": [2, 0.06, 0],
	"alpha_warning": [2, 0.02, 2],
	"milestone": [1, 0.0, 3],
	"idle_claim": [1, 0.0, 2],
	"dna": [3, 0.003, 1],
	"evolve": [1, 0.0, 5],
	"superpower": [1, 0.0, 4],
	"build": [3, 0.003, 0],
	"laser": [3, 0.05, 0],
	"electric": [3, 0.06, 0],
	"poison": [3, 0.07, 0],
	"splash": [3, 0.08, 0],
	"voice_happy": [4, 0.05, 1],
	"voice_curious": [3, 0.05, 1],
	"voice_charm": [3, 0.05, 1],
	"voice_celebrate": [3, 0.05, 1],
	"voice_angry": [3, 0.05, 1],
	"voice_sing": [4, 0.003, 1],
	"tone": [1, 0.0, 0],
	"hurt": [4, 0.05, 1],
	"player_down": [1, 0.0, 3],
	"hoof": [4, 0.05, 0],
	"knock": [3, 0.06, 0],
	"dig": [3, 0.05, 0],
	"flap": [4, 0.05, 0],
	"hop": [3, 0.05, 0],
	"land": [3, 0.05, 0],
	"warp": [2, 0.0, 2],
	"step_grass": [4, 0.07, -1],
	"step_sand": [4, 0.07, -1],
	"step_stone": [4, 0.07, -1],
	"step_snow": [4, 0.07, -1],
	"step_wade": [4, 0.07, -1],
	"step_swim": [3, 0.06, -1],
	"step_giant": [3, 0.05, 0],
}
## Synthesised in memory at startup (no wav files in assets/audio/sfx).
const _SYNTH_SFX: Dictionary = {
	"step_wood": [4, 0.07, -1],
}

## Belohnungsklänge, die oft im selben Moment ausgelöst werden: nur der größte klingt.
const _REWARDS: Array[String] = ["milestone", "idle_claim", "dna", "evolve", "superpower"]
const _REWARD_WINDOW: float = 0.15
const _REPEAT_GAP: float = 0.04
const _HURT_GAP: float = 0.3
const STEP_MAX_PER_SEC: int = 8
const _STEP_WINDOW: float = 1.0

const _PENTATONIC: Array[int] = [0, 2, 4, 7, 9]
const _EAT_COMBO_WINDOW: float = 1.4
const _TONE_HZ: float = 293.66

## Grundintensität der zweiten Ebene und Startstufe der Fress-Kombo (Stufe im Tonvorrat, 0 = D).
const _MUSIC: Dictionary = {
	"menu": {"calm": 0.5, "root": 0, "action": false},
	"cell": {"calm": 0.3, "root": -1, "action": true},
	"creature": {"calm": 0.35, "root": 0, "action": true},
	"tribal": {"calm": 0.4, "root": 1, "action": true},
	"civ": {"calm": 0.4, "root": -2, "action": true},
	"space": {"calm": 0.3, "root": -1, "action": true},
	"editor": {"calm": 0.55, "root": 0, "action": false},
}
const _CROSSFADE_SEC: float = 2.2
const _MUTE_FADE_SEC: float = 0.12
const _TRAVEL: Array[String] = ["land", "sea", "air", "wind", "drive", "hover"]
const _TRAVEL_SUNG: Array[String] = ["air", "drive", "hover"]
const _TRAVEL_HOLD: float = 0.2
const _HEAT_HOLD_SEC: float = 3.0
const _HEAT_FADE_SEC: float = 6.0


class _Deck:
	var track: String = ""
	var player: AudioStreamPlayer = null
	var layers: AudioStreamSynchronized = null
	var fade: float = 0.0
	var target: float = 1.0
	var layer_db: float = 999.0


var is_headless: bool = false
var muted: bool = false:
	set(value):
		if muted == value:
			return
		muted = value
		if muted:
			_stop_sfx()
		else:
			_resume_playback()
var ambient_enabled: bool = false

var _players: Array[AudioStreamPlayer] = []
var _player_priority: Array[int] = []
var _player_started: Array[float] = []
var _streams: Dictionary = {}
var _last_variant: Dictionary = {}
var _last_played: Dictionary = {}
var _queue: Array[Dictionary] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _decks: Array[_Deck] = []
var _music_name: String = ""
var _seen_stage: int = -1
var _user_intensity: float = 0.0
var _heat: float = 0.0
var _heat_hold: float = 0.0
var _layer_level: float = 0.0
var _master_gain: float = 1.0
var _duck: float = 1.0
var _duck_depth: float = 1.0
var _duck_hold: float = 0.0

var _ambience: AudioStreamPlayer = null
var _ambience_gain: float = 0.0
var _drone_target_freq: float = 98.0
var _drone_target_amp: float = 0.045

## Fahrgeräusch: läuft, solange travel() jedes Bild gerufen wird.
var _travel: AudioStreamPlayer = null
var _travel_streams: Dictionary = {}
var _travel_wish: String = ""
var _travel_kind: String = ""
var _travel_goal: float = 0.0
var _travel_gain: float = 0.0
var _travel_hold: float = 0.0

var _app_paused: bool = false
var _focus_lost: bool = false
var _last_eat_time: float = -10.0
var _eat_combo: int = 0
var _last_reward: String = ""
var _last_reward_time: float = -10.0
var _last_reward_player: int = -1
var _step_times: Array[float] = []


## Per-phase step cadence: keeps crowds under STEP_MAX_PER_SEC and plays the nearest first.
class StepBudget:
	extends RefCounted

	const MAX_PER_SEC: int = 8
	const MIN_GAP: float = 1.0 / float(MAX_PER_SEC)
	const URGENT_GAP: float = 0.05
	const STALE_SEC: float = 0.09

	var _sink: Callable = Callable()
	var _clock: float = 0.0
	var _cooldown: float = 0.0
	var _urgent_cd: float = 0.0
	var _recent: Array[float] = []
	var _pending: Array[Dictionary] = []
	var played_count: int = 0
	var last_played: Dictionary = {}

	func _init(sink: Callable = Callable()) -> void:
		_sink = sink

	func offer(dist: float, ground: String, force: float, other: bool, gain_db: float = 0.0, urgent: bool = false) -> void:
		if not is_finite(dist) or dist < 0.0 or not is_finite(gain_db):
			return
		var safe_force: float = clampf(force if is_finite(force) else 0.0, 0.0, 1.0)
		_pending.append({
			"dist": dist,
			"ground": ground,
			"force": safe_force,
			"other": other,
			"gain_db": clampf(gain_db, -40.0, 6.0),
			"at": _clock,
			"urgent": urgent,
		})

	func flush(delta: float, sink: Callable = Callable()) -> Dictionary:
		var dt: float = maxf(0.0, delta if is_finite(delta) else 0.0)
		_clock += dt
		_cooldown = maxf(0.0, _cooldown - dt)
		_urgent_cd = maxf(0.0, _urgent_cd - dt)
		while not _recent.is_empty() and _clock - _recent[0] >= 1.0:
			_recent.remove_at(0)
		for i: int in range(_pending.size() - 1, -1, -1):
			if _clock - float(_pending[i]["at"]) > STALE_SEC:
				_pending.remove_at(i)
		if _pending.is_empty() or _recent.size() >= MAX_PER_SEC:
			return {}
		var best_idx: int = -1
		for i: int in range(_pending.size()):
			var cand: Dictionary = _pending[i]
			if best_idx < 0:
				best_idx = i
				continue
			var cur: Dictionary = _pending[best_idx]
			if bool(cand["urgent"]) != bool(cur["urgent"]):
				if bool(cand["urgent"]):
					best_idx = i
			elif float(cand["dist"]) < float(cur["dist"]):
				best_idx = i
		var best: Dictionary = _pending[best_idx]
		var ready: bool = (_urgent_cd <= 0.0) if bool(best["urgent"]) else (_cooldown <= 0.0)
		if not ready:
			return {}
		_pending.remove_at(best_idx)
		_recent.append(_clock)
		_cooldown = MIN_GAP
		_urgent_cd = URGENT_GAP
		played_count += 1
		var ground: String = str(best["ground"])
		var force_val: float = float(best["force"])
		var other_val: bool = bool(best["other"])
		var gain_val: float = float(best["gain_db"])
		var base_db: float = lerpf(-9.0, 5.0, force_val) if ground == "giant" else lerpf(-11.0, -3.0, force_val)
		best["volume_db"] = base_db - (1.5 if other_val else 0.0) + gain_val
		best["played_at"] = _clock
		last_played = best
		var target_sink: Callable = sink if sink.is_valid() else _sink
		if target_sink.is_valid():
			target_sink.call(ground, force_val, other_val, gain_val)
		return best

	func clear() -> void:
		_pending.clear()
		_recent.clear()
		_cooldown = 0.0
		_urgent_cd = 0.0

## Anzahl gerade klingender Effekte, höchstens _MAX_PLAYERS.
var _active_count: int:
	get:
		var n: int = 0
		for p: AudioStreamPlayer in _players:
			if p.playing:
				n += 1
		return n


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	is_headless = DisplayServer.get_name() == "headless"
	if is_headless:
		return
	_setup_buses()
	for i: int in range(_MAX_PLAYERS):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = _BUS_SFX
		add_child(p)
		_players.append(p)
		_player_priority.append(0)
		_player_started.append(0.0)
	for key: String in _SFX:
		var list: Array[AudioStream] = []
		for v: int in range(int(_SFX[key][0])):
			var stream: AudioStream = _load_stream("%s%s_%d.wav" % [_SFX_DIR, key, v + 1])
			if stream != null:
				list.append(stream)
		_streams[key] = list
	for key: String in _SYNTH_SFX:
		var list: Array[AudioStream] = []
		for v: int in range(int(_SYNTH_SFX[key][0])):
			if key == "step_wood":
				list.append(_make_wood_step(v))
		_streams[key] = list


func _exit_tree() -> void:
	_stop_sfx()
	for deck: _Deck in _decks:
		deck.player.stop()
	_decks.clear()
	if _ambience != null:
		_ambience.stop()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
			_suspend_playback()
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
			_focus_lost = false
			_resume_playback()
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_focus_lost = true
			_suspend_playback()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_focus_lost = false
			_resume_playback()


func _process(delta: float) -> void:
	if is_headless or _app_paused or _focus_lost:
		return
	var dt: float = clampf(_safe_finite(delta), 0.0, 0.1)
	_follow_stage()
	_run_queue()

	_master_gain = move_toward(_master_gain, 0.0 if muted else 1.0, dt / _MUTE_FADE_SEC)
	if muted and _master_gain <= 0.0:
		_mix_decks(dt)  # Phasenwechsel auch stumm zu Ende blenden
		_set_loops_paused(true)
		return

	_duck_hold -= dt
	if _duck_hold > 0.0:
		_duck = move_toward(_duck, _duck_depth, dt / 0.08)
	else:
		_duck = move_toward(_duck, 1.0, dt / 0.9)

	_heat_hold -= dt
	if _heat_hold <= 0.0:
		_heat = move_toward(_heat, 0.0, dt / _HEAT_FADE_SEC)
	var info: Dictionary = _MUSIC.get(_music_name, {})
	var goal: float = maxf(float(info.get("calm", 0.0)), _user_intensity)
	if bool(info.get("action", false)):
		goal = maxf(goal, _heat)
	_layer_level = move_toward(_layer_level, goal, dt / (0.9 if goal > _layer_level else 2.5))

	_mix_decks(dt)
	_mix_ambience(dt)
	_mix_travel(dt)


# --- Musik ------------------------------------------------------------------


## Startet die Schleife einer Phase (menu, cell, creature, tribal, civ, space, editor) mit
## weichem Übergang. Leerer Name blendet aus. Gilt bis zum nächsten Phasenwechsel.
func play_music(track: String) -> void:
	if track != "" and not _MUSIC.has(track):
		push_warning("AudioSynth: unbekannte Musik '%s'." % track)
		return
	if track == _music_name:
		return
	_music_name = track
	_user_intensity = 0.0
	_heat = 0.0
	if is_headless:
		return
	var found: bool = false
	for deck: _Deck in _decks:
		deck.target = 1.0 if deck.track == track else 0.0
		found = found or deck.track == track
	if found or track == "":
		return
	var layers: AudioStreamSynchronized = AudioStreamSynchronized.new()
	layers.stream_count = 2
	for i: int in range(2):
		var stream: AudioStream = _load_stream("%s%s_%s.wav" % [_MUSIC_DIR, track, "ab"[i]])
		if stream == null:
			return
		layers.set_sync_stream(i, stream)
	var fresh: _Deck = _Deck.new()
	fresh.track = track
	fresh.layers = layers
	fresh.player = AudioStreamPlayer.new()
	fresh.player.bus = _BUS_MUSIC
	fresh.player.stream = layers
	fresh.player.volume_db = -80.0
	add_child(fresh.player)
	fresh.player.play()
	_decks.append(fresh)


## 0 = ruhig, 1 = volle rhythmische Ebene. Gilt bis zum nächsten Musikwechsel.
## Kampfklänge heben die Ebene zusätzlich von selbst kurz an.
func set_music_intensity(value: float) -> void:
	_user_intensity = clampf(_safe_finite(value), 0.0, 1.0)


func _follow_stage() -> void:
	# Abfragen statt Signal: main.gd und das Laden setzen current_stage auch ohne Signal.
	if GameState.current_stage == _seen_stage:
		return
	_seen_stage = GameState.current_stage
	match _seen_stage:
		GameState.Stage.CELL:
			play_music("cell")
		GameState.Stage.CREATURE:
			play_music("creature")
		GameState.Stage.TRIBAL, GameState.Stage.RAID:
			play_music("tribal")
		GameState.Stage.CIV:
			play_music("civ")
		GameState.Stage.SPACE:
			play_music("space")
		GameState.Stage.EDITOR:
			play_music("editor")
		_:
			play_music("menu")


func _mix_decks(dt: float) -> void:
	for i: int in range(_decks.size() - 1, -1, -1):
		var deck: _Deck = _decks[i]
		deck.fade = move_toward(deck.fade, deck.target, dt / _CROSSFADE_SEC)
		if deck.fade <= 0.0 and deck.target <= 0.0:
			deck.player.stop()
			deck.player.queue_free()
			_decks.remove_at(i)
			continue
		deck.player.volume_db = _to_db(sin(deck.fade * PI * 0.5) * _duck * _master_gain)
		if deck.track == _music_name:
			var db: float = _to_db(_layer_level)
			if absf(db - deck.layer_db) > 0.05:
				deck.layer_db = db
				deck.layers.set_sync_stream_volume(1, db)


func _mix_ambience(dt: float) -> void:
	_ambience_gain = move_toward(_ambience_gain, 1.0 if ambient_enabled else 0.0, dt / 1.5)
	if _ambience_gain <= 0.0:
		if _ambience != null and _ambience.playing:
			_ambience.stop()
		return
	if _ambience == null:
		_ambience = AudioStreamPlayer.new()
		_ambience.bus = _BUS_MUSIC
		_ambience.stream = _load_stream(_MUSIC_DIR + "ambience_water.wav")
		add_child(_ambience)
	if not _ambience.playing:
		_ambience.play()
	_ambience.pitch_scale = clampf(_drone_target_freq / 98.0, 0.8, 1.25)
	_ambience.volume_db = _to_db(_ambience_gain * _duck * _master_gain * minf(_drone_target_amp / 0.045, 1.5))


## Hintergrundatmosphäre (Wasserbett). base_freq färbt sie dunkler oder heller, amp regelt die Lautstärke.
func set_ambient_drone(enabled: bool, base_freq: float = 98.0, amp: float = 0.045) -> void:
	if enabled:
		var safe_freq: float = base_freq if (is_finite(base_freq) and base_freq > 0.0) else 98.0
		_drone_target_freq = clampf(safe_freq, 55.0, 220.0)
		_drone_target_amp = clampf(_safe_finite(amp), 0.0, 0.12)
	ambient_enabled = enabled


## Fahrt, Ritt oder Flug: jedes Bild rufen, sonst klingt es von selbst aus. kind ist land, sea, air oder
## wind, pace von 0 bis 1 macht das Geräusch lauter und höher.
func travel(kind: String, pace: float) -> void:
	if not kind in _TRAVEL:
		return
	_travel_wish = kind
	_travel_goal = clampf(_safe_finite(pace), 0.0, 1.0)
	_travel_hold = _TRAVEL_HOLD


func _mix_travel(dt: float) -> void:
	_travel_hold -= dt
	if _travel_hold <= 0.0:
		_travel_goal = 0.0
	var other: bool = _travel_wish != _travel_kind
	var goal: float = 0.0 if other else _travel_goal
	_travel_gain = move_toward(_travel_gain, goal, dt / (0.25 if other else 0.6))
	if _travel_gain <= 0.0:
		if _travel != null and _travel.playing:
			_travel.stop()
		if other and _travel_goal > 0.0:
			_travel_kind = _travel_wish
		return
	if _travel == null:
		_travel = AudioStreamPlayer.new()
		_travel.bus = _BUS_SFX
		add_child(_travel)
	if not _travel.playing:
		if not _travel_streams.has(_travel_kind):
			_travel_streams[_travel_kind] = _load_stream("%sride_%s.wav" % [_MUSIC_DIR, _travel_kind])
		_travel.stream = _travel_streams[_travel_kind]
		if _travel.stream == null:
			return
		_travel.play()
	if _travel_kind in _TRAVEL_SUNG:
		# These hold notes. Sliding would rub against the music, so they rest on theirs and go up a whole tone at full speed.
		_travel.pitch_scale = lerpf(0.89, 1.0, smoothstep(0.0, 0.3, _travel_gain)) * lerpf(1.0, 1.1225, smoothstep(0.88, 1.0, _travel_gain))
	else:
		_travel.pitch_scale = 0.82 + 0.33 * _travel_gain
	_travel.volume_db = _to_db(sin(_travel_gain * PI * 0.5) * _master_gain)


func _duck_music(depth_db: float, hold: float) -> void:
	var depth: float = db_to_linear(depth_db)
	_duck_depth = minf(depth, _duck_depth) if _duck_hold > 0.0 else depth
	_duck_hold = maxf(_duck_hold, hold)


func _add_heat(amount: float) -> void:
	_heat = minf(1.0, _heat + amount)
	_heat_hold = _HEAT_HOLD_SEC


# --- Effekte ----------------------------------------------------------------


func _play(key: String, pitch: float = 1.0, volume_db: float = 0.0) -> int:
	if not _can_play():
		return -1
	var list: Array = _streams.get(key, [])
	if list.is_empty():
		return -1
	var now: float = _now()
	if key != "tone" and now - float(_last_played.get(key, -10.0)) < _REPEAT_GAP:
		return -1
	var spec: Array = _SFX.get(key, _SYNTH_SFX.get(key, []))
	if spec.is_empty():
		return -1
	var spread: float = float(spec[1])
	var prio: int = int(spec[2])
	var idx: int = _pick_player(prio)
	if idx < 0:
		return -1
	_last_played[key] = now

	var variant: int = _rng.randi_range(0, list.size() - 1)
	if list.size() > 1 and variant == int(_last_variant.get(key, -1)):
		variant = (variant + 1 + _rng.randi_range(0, list.size() - 2)) % list.size()
	_last_variant[key] = variant

	var p: AudioStreamPlayer = _players[idx]
	_player_priority[idx] = prio
	_player_started[idx] = now
	p.stream = list[variant]
	p.pitch_scale = clampf(_safe_pitch(pitch) * (1.0 + _rng.randf_range(-spread, spread)), 0.25, 4.0)
	p.volume_db = volume_db + _rng.randf_range(-1.5, 0.0)
	p.play()
	return idx


## Freier Spieler, sonst der älteste mit dem geringsten Vorrang (stiehlt nie wichtigere Klänge).
func _pick_player(priority: int = 0) -> int:
	var best: int = -1
	for i: int in range(_players.size()):
		if not _players[i].playing:
			return i
		if _player_priority[i] > priority:
			continue
		if (
			best < 0
			or _player_priority[i] < _player_priority[best]
			or (_player_priority[i] == _player_priority[best] and _player_started[i] < _player_started[best])
		):
			best = i
	return best


func _play_reward(key: String, duck_db: float, hold: float) -> void:
	if not _can_play():
		return
	var now: float = _now()
	if now - _last_reward_time < _REWARD_WINDOW and _REWARDS.has(_last_reward):
		if int(_SFX[key][2]) <= int(_SFX[_last_reward][2]):
			return
		if _last_reward_player >= 0:
			_players[_last_reward_player].stop()
	_last_reward_player = _play(key)
	if _last_reward_player < 0:
		return
	_last_reward = key
	_last_reward_time = now
	_duck_music(duck_db, hold)


func _run_queue() -> void:
	var now: float = _now()
	for i: int in range(_queue.size() - 1, -1, -1):
		if now >= float(_queue[i]["at"]):
			var item: Dictionary = _queue[i]
			_queue.remove_at(i)
			_play("tone", float(item["pitch"]), float(item["db"]))


## Freier Akkord aus Frequenzen in Hz. wave bleibt nur für alte Aufrufer erhalten.
func play_chord(freqs: Array, dur: float = 0.32, amp: float = 0.16, _wave: String = "warm", arpeggio_step: float = 0.04) -> void:
	if not _can_play() or not is_finite(dur) or dur <= 0.0 or not is_finite(amp) or amp <= 0.0:
		return
	var gap: float = clampf(_safe_finite(arpeggio_step, 0.04), 0.0, 1.0)
	var db: float = linear_to_db(_soft_limit(amp / 0.16 * 0.4))
	for i: int in range(mini(freqs.size(), 8)):
		var raw: Variant = freqs[i]
		if typeof(raw) != TYPE_FLOAT and typeof(raw) != TYPE_INT:
			continue
		var f: float = float(raw)
		if is_finite(f) and f > 0.0:
			_queue.append({"at": _now() + float(i) * gap, "pitch": f / _TONE_HZ, "db": db})


func play_vocal(mood: String = "happy", pitch_mult: float = 1.0) -> void:
	var key: String = "voice_happy"
	match mood:
		"angry", "growl":
			key = "voice_angry"
		"curious", "charm", "celebrate":
			key = "voice_" + mood
	_play(key, clampf(_safe_pitch(pitch_mult), 0.5, 2.0))


## Gesungener Ton, auf die gemeinsame Tonleiter gerundet: Tonfolgen werden zur Melodie.
func play_sing(pitch_mult: float = 1.0) -> void:
	var semis: float = 12.0 * log(clampf(_safe_pitch(pitch_mult), 0.5, 2.0)) / log(2.0)
	var best: int = 0
	for degree: int in range(-5, 6):
		if absf(float(_degree_semitones(degree)) - semis) < absf(float(best) - semis):
			best = _degree_semitones(degree)
	if _play("voice_sing", _semitones(best)) >= 0:
		_duck_music(-3.0, 0.35)


func play_eat(is_meat: bool = false) -> void:
	var now: float = _now()
	if now - _last_eat_time < _REPEAT_GAP:
		return
	_eat_combo = _eat_combo + 1 if now - _last_eat_time < _EAT_COMBO_WINDOW else 0
	_last_eat_time = now
	# Sieben Stufen hinauf ab knapp unter dem Grundton, danach pendelt die Kombo oben weiter.
	var rung: int = _eat_combo if _eat_combo <= 7 else 5 + (_eat_combo - 5) % 3
	var root: int = int(_MUSIC.get(_music_name, {}).get("root", 0))
	_play("eat_meat" if is_meat else "eat_plant", _semitones(_degree_semitones(root - 2 + rung)))


func play_click() -> void:
	_play("click")


func play_undo() -> void:
	_play("undo")


func play_dodge() -> void:
	_play("dodge")
	_add_heat(0.15)


func play_snap(is_centerline: bool = false) -> void:
	_play("snap_center" if is_centerline else "snap")


func play_delete_whoosh() -> void:
	_play("delete")


func play_alpha_warning() -> void:
	_add_heat(1.0)
	if _play("alpha_warning") >= 0:
		_duck_music(-7.0, 0.8)


func play_milestone() -> void:
	_play_reward("milestone", -8.0, 1.3)


func play_idle_claim() -> void:
	_play_reward("idle_claim", -5.0, 0.7)


func play_dna() -> void:
	_play_reward("dna", -2.5, 0.3)


func play_bite() -> void:
	_play("bite")
	_add_heat(0.3)


## Die eigene Figur wird getroffen. Dichte Trefferfolgen werden ausgedünnt.
func play_hurt() -> void:
	_add_heat(0.3)
	if _now() - float(_last_played.get("hurt", -10.0)) >= _HURT_GAP:
		_play("hurt")


## Die eigene Figur wird ohnmächtig oder gefressen.
func play_player_down() -> void:
	if _play("player_down") >= 0:
		_duck_music(-7.0, 0.9)


func play_build() -> void:
	_play("build")


func play_laser() -> void:
	_play("laser")
	_add_heat(0.3)


func play_electric() -> void:
	_play("electric")
	_add_heat(0.35)


func play_poison() -> void:
	_play("poison")
	_add_heat(0.25)


## Ein Tritt im Galopp; jeder zweite ist leiser.
func play_hoof(soft: bool = false) -> void:
	_play("hoof", 0.92 if soft else 1.0, -4.0 if soft else 0.0)


func play_knock() -> void:
	_play("knock")


func play_dig() -> void:
	_play("dig")


func play_flap() -> void:
	_play("flap")


func play_hop() -> void:
	_play("hop")


## `weight` 0 to 1: a small hop or a fall from high up.
func play_land(weight: float) -> void:
	var hard: float = clampf(_safe_finite(weight), 0.0, 1.0)
	_play("land", 1.12 - 0.2 * hard, lerpf(-7.0, 1.0, hard))


## Creates a per-phase step budget wired to play_step.
func make_step_budget() -> RefCounted:
	return StepBudget.new(play_step)


static func step_volume_db(ground: String, force: float, other: bool = false, gain_db: float = 0.0) -> float:
	var hard: float = clampf(_safe_finite(force), 0.0, 1.0)
	var base_db: float = lerpf(-9.0, 5.0, hard) if ground == "giant" else lerpf(-11.0, -3.0, hard)
	return base_db - (1.5 if other else 0.0) + clampf(_safe_finite(gain_db), -40.0, 6.0)


func _allow_step(now: float = -1.0) -> bool:
	var t: float = _now() if now < 0.0 else _safe_finite(now)
	while not _step_times.is_empty() and (t < _step_times[0] or t - _step_times[0] >= _STEP_WINDOW):
		_step_times.remove_at(0)
	if _step_times.size() >= STEP_MAX_PER_SEC:
		return false
	_step_times.append(t)
	return true


## One foot comes down. `ground` is grass, sand, stone, snow, wood, wade, swim or giant; `force` 0 to 1 is a creep
## or a run. `gain_db` lowers distant or quiet steps. The other foot sounds a little different, or it would tick like a clock.
func play_step(ground: String, force: float, other: bool = false, gain_db: float = 0.0) -> void:
	var key: String = "step_" + ground
	if not _SFX.has(key) and not _SYNTH_SFX.has(key):
		return
	if not _allow_step():
		return
	var hard: float = clampf(_safe_finite(force), 0.0, 1.0)
	_play(key, (0.94 if other else 1.0) * lerpf(1.06, 0.97, hard), step_volume_db(ground, hard, other, gain_db))


func play_warp() -> void:
	_play_reward("warp", -7.0, 1.4)


func play_splash() -> void:
	_play("splash")


func play_evolve() -> void:
	_play_reward("evolve", -9.0, 2.0)


func play_superpower() -> void:
	_play_reward("superpower", -8.0, 1.5)


# --- Helfer -----------------------------------------------------------------


func _setup_buses() -> void:
	for bus: StringName in [_BUS_MUSIC, _BUS_SFX]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, &"Master")
	for i: int in range(AudioServer.get_bus_effect_count(0)):
		if AudioServer.get_bus_effect(0, i) is AudioEffectHardLimiter:
			return
	var limiter: AudioEffectHardLimiter = AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, limiter)


## Short, dull, slightly hollow plank step synthesised in memory (no wav asset).
static func _make_wood_step(variant: int) -> AudioStreamWAV:
	var sr: int = 32000
	var dur: float = 0.086 + 0.004 * float(variant % 4)
	var n: int = int(round(dur * float(sr)))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4070 + variant * 131
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var f_low: float = 134.0 + 10.0 * float(variant)
	var f_body: float = 232.0 + 17.0 * float(variant)
	var ph_low: float = 0.0
	var ph0: float = 0.0
	var ph1: float = 0.0
	var ph2: float = 0.0
	var lp_n: float = 0.0
	var hp_y: float = 0.0
	var hp_x: float = 0.0
	var lp_y: float = 0.0
	var dt: float = 1.0 / float(sr)
	var hp_a: float = exp(-TAU * 95.0 * dt)
	var lp_a: float = exp(-TAU * 1550.0 * dt)
	var n_a: float = exp(-TAU * 900.0 * dt)
	var peak: float = 0.0001

	for i: int in range(n):
		var t: float = float(i) * dt
		# Dull low plank thump with fast downward pitch drop.
		ph_low += TAU * f_low * (1.0 + 0.52 * exp(-t / 0.011)) * dt
		var thump: float = sin(ph_low) * exp(-t / 0.022) * 0.55
		# Hollow wooden plank resonance: damped non-harmonic cavity modes.
		var hollow: float = 0.0
		if t >= 0.0018:
			var th: float = t - 0.0018
			ph0 += TAU * f_body * dt
			ph1 += TAU * (f_body * 1.84) * dt
			ph2 += TAU * (f_body * 2.86) * dt
			hollow = (
				sin(ph0) * exp(-th / 0.024)
				+ 0.44 * sin(ph1) * exp(-th / 0.014)
				+ 0.14 * sin(ph2) * exp(-th / 0.007)
			) * 0.72
		# Brief damped foot-contact grain.
		lp_n = lp_n * n_a + rng.randf_range(-1.0, 1.0) * (1.0 - n_a)
		var scuff: float = lp_n * exp(-t / 0.010) * 0.28
		var s: float = thump + hollow + scuff
		hp_y = hp_a * (hp_y + s - hp_x)
		hp_x = s
		lp_y = lp_y * lp_a + hp_y * (1.0 - lp_a)
		buf[i] = lp_y
		peak = maxf(peak, absf(lp_y))

	var atk: int = maxi(1, int(0.0018 * float(sr)))
	var rel: int = maxi(1, int(0.022 * float(sr)))
	var sum_sq: float = 0.0
	for i: int in range(n):
		var env: float = 1.0
		if i < atk:
			env = 0.5 - 0.5 * cos(PI * float(i) / float(atk))
		elif i >= n - rel:
			env = 0.5 - 0.5 * cos(PI * float(n - 1 - i) / float(rel))
		var v: float = tanh(1.3 * buf[i] / peak) * env
		buf[i] = v
		sum_sq += v * v

	var rms: float = sqrt(sum_sq / float(maxi(1, n)))
	var gain: float = 0.065 / maxf(rms, 0.0001)
	var max_peak: float = 0.0
	for i: int in range(n):
		max_peak = maxf(max_peak, absf(buf[i] * gain))
	if max_peak > 0.38:
		gain *= 0.38 / max_peak

	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(n * 2)
	for i: int in range(n):
		var sample: int = clampi(int(round(buf[i] * gain * 32767.0)), -32768, 32767)
		pcm.encode_s16(i * 2, sample)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.data = pcm
	return wav


func _load_stream(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		push_warning("AudioSynth: %s fehlt." % path)
		return null
	return load(path) as AudioStream


func _can_play() -> bool:
	return not is_headless and not muted and not _app_paused and not _focus_lost and not _players.is_empty()


func _stop_sfx() -> void:
	_queue.clear()
	_step_times.clear()
	for p: AudioStreamPlayer in _players:
		p.stop()


func _set_loops_paused(paused: bool) -> void:
	for deck: _Deck in _decks:
		deck.player.stream_paused = paused
	if _ambience != null:
		_ambience.stream_paused = paused
	if _travel != null:
		_travel.stream_paused = paused


func _suspend_playback() -> void:
	_stop_sfx()
	_master_gain = 0.0
	_set_loops_paused(true)


func _resume_playback() -> void:
	if not muted and not _app_paused and not _focus_lost:
		_set_loops_paused(false)


func _now() -> float:
	return float(Time.get_ticks_msec()) * 0.001


func _to_db(linear: float) -> float:
	return linear_to_db(maxf(linear, 0.0001))


func _semitones(count: int) -> float:
	return pow(2.0, float(count) / 12.0)


## Halbtonabstand einer Stufe im Tonvorrat zu D, auch für negative Stufen.
func _degree_semitones(degree: int) -> int:
	return 12 * floori(float(degree) / 5.0) + _PENTATONIC[posmod(degree, 5)]


static func _safe_finite(v: float, fallback: float = 0.0) -> float:
	return v if is_finite(v) else fallback


static func _safe_pitch(v: float) -> float:
	return v if (is_finite(v) and v > 0.0) else 1.0


## Begrenzt Pegel weich auf höchstens 0,98.
static func _soft_limit(x: float) -> float:
	if not is_finite(x):
		return 0.0
	var over: float = absf(x) - _LIMIT_KNEE
	if over <= 0.0:
		return x
	var room: float = _OUTPUT_CLAMP - _LIMIT_KNEE
	return signf(x) * (_LIMIT_KNEE + room * over / (room + over))
