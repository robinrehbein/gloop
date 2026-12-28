extends Node
## Hörloser Probelauf im echten Spiel. Aufruf:
##   godot --path . --audio-driver Dummy res://tools/audio/smoke.tscn
## Prüft Schleifen, alle Aufrufe und den Summenpegel; schreibt user://audio_smoke.wav.

var _errors: int = 0


func _check(ok: bool, what: String) -> void:
	print(("[OK] " if ok else "[FEHLER] ") + what)
	if not ok:
		_errors += 1


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _peak(sec: float) -> float:
	var top: float = -200.0
	var until: float = Time.get_ticks_msec() + sec * 1000.0
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		AudioSynth._focus_lost = false  # Fenster darf im Hintergrund liegen
		top = maxf(top, AudioServer.get_bus_peak_volume_left_db(0, 0))
	return top


func _ready() -> void:
	var a: Node = AudioSynth
	a._focus_lost = false
	for track: String in a._MUSIC:
		for layer: String in ["a", "b"]:
			var s: AudioStreamWAV = load("res://assets/audio/music/%s_%s.wav" % [track, layer])
			var frames: int = roundi(s.get_length() * s.mix_rate)
			_check(
				s.loop_mode == AudioStreamWAV.LOOP_FORWARD and s.loop_begin == 5120 and s.loop_end == frames - 256 and s.format == AudioStreamWAV.FORMAT_QOA,
				"%s_%s Schleife 5120..%d von %d, QOA" % [track, layer, s.loop_end, frames]
			)
	for kind: String in a._TRAVEL:
		var ride: AudioStreamWAV = load("res://assets/audio/music/ride_%s.wav" % kind)
		_check(ride.loop_mode == AudioStreamWAV.LOOP_FORWARD and ride.loop_begin == 5120 and ride.format == AudioStreamWAV.FORMAT_QOA, "ride_%s Schleife, QOA" % kind)
	for key: String in a._SFX:
		_check(a._streams[key].size() == int(a._SFX[key][0]), "Varianten %s" % key)

	var record: AudioEffectRecord = AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, record)
	record.set_recording_active(true)
	for track: String in a._MUSIC:
		a.play_music(track)
		var calm: float = await _peak(2.6)
		a.set_music_intensity(1.0)
		var full: float = await _peak(2.5)
		_check(a._decks.size() == 1 and a._layer_level > 0.95, "%s läuft, Spitze ruhig %.1f dB, voll %.1f dB" % [track, calm, full])

	# Ebene B allein: Regelung muss am laufenden Stream wirken.
	var solo: AudioStreamSynchronized = a._decks[0].layers
	solo.set_sync_stream_volume(0, -80.0)
	a.set_music_intensity(0.0)
	await _peak(3.0)
	var low: float = await _peak(4.0)
	a.set_music_intensity(1.0)
	await _peak(1.5)
	var high: float = await _peak(4.0)
	_check(high - low > 3.5, "Ebene B allein: ruhig %.1f dB, voll %.1f dB" % [low, high])
	solo.set_sync_stream_volume(0, 0.0)

	for n: String in ["click", "undo", "eat", "dodge", "snap", "delete_whoosh", "alpha_warning", "milestone", "idle_claim", "dna", "sing", "bite", "build", "laser", "electric", "poison", "splash", "evolve", "superpower", "vocal", "hurt", "player_down", "hoof", "knock", "dig"]:
		a._last_reward_time = -10.0
		a.call("play_" + n)
		_check(a._active_count > 0, "play_%s klingt" % n)
		await _peak(0.4)
	for mood: String in ["happy", "charm", "curious", "celebrate", "angry", "growl", "?"]:
		a.play_vocal(mood, 1.1)
		await _peak(0.3)
	a.play_eat(true)
	a.play_snap(true)
	for i: int in range(10):
		a.play_eat(i % 2 == 0)
		await _peak(0.2)
	_check(a._eat_combo >= 9, "Fress-Kombo zählt")
	a.play_chord([220.0, 330.0, NAN, "x", -4.0], 0.3)
	a.play_chord([NAN], NAN, INF, "warm", INF)
	a.play_vocal("happy", NAN)
	a.play_sing(INF)
	a.play_sing(-3.0)
	a.set_music_intensity(NAN)
	a.play_music("gibt-es-nicht")
	a.set_ambient_drone(true, 86.0, 0.036)
	await _peak(1.0)
	_check(a._ambience.playing, "Wasserbett läuft")
	a.set_ambient_drone(false)
	for kind: String in a._TRAVEL:
		for i: int in range(90):
			a.travel(kind, 1.0)
			await get_tree().process_frame
		_check(a._travel.playing and a._travel_kind == kind and a._travel_gain > 0.5, "Fahrt %s klingt" % kind)
	await _peak(1.2)
	_check(not a._travel.playing, "Fahrt klingt von selbst aus")

	await _peak(1.5)
	a.play_milestone()
	a.play_evolve()
	a.play_dna()
	_check(a._last_reward == "evolve", "Nur größte Belohnung klingt")
	for i: int in range(30):
		for n: String in ["bite", "laser", "eat", "electric", "splash", "build"]:
			a.call("play_" + n)
		await _peak(0.05)
	_check(a._active_count <= a._MAX_PLAYERS and a._duck < 0.6, "Lastspitze begrenzt, Musik geduckt (%.2f)" % a._duck)

	a.muted = true
	await _peak(0.6)
	var quiet: float = await _peak(0.4)
	_check(quiet < -60.0 and a._decks[0].player.stream_paused, "Stumm ist still (%.0f dB)" % quiet)
	a.play_music("civ")
	await _peak(2.6)
	_check(a._decks.size() == 1 and a._decks[0].track == "civ", "Phasenwechsel im Stummen abgeschlossen")
	a.play_click()
	_check(a._active_count == 0, "Stumm spielt nichts")
	a.muted = false
	_check(await _peak(1.0) > -50.0, "Ton kehrt zurück")

	a.notification(NOTIFICATION_APPLICATION_PAUSED)
	_check(a._decks[0].player.stream_paused, "App-Pause hält Musik an")
	a.notification(NOTIFICATION_APPLICATION_RESUMED)
	_check(not a._decks[0].player.stream_paused, "Rückkehr setzt Musik fort")

	for stage: int in [GameState.Stage.CELL, GameState.Stage.SPACE, GameState.Stage.MAIN_MENU]:
		GameState.current_stage = stage
		await _peak(0.3)
	_check(a._music_name == "menu", "Musik folgt der Phase")
	record.set_recording_active(false)
	record.get_recording().save_to_wav("user://audio_smoke.wav")
	print("Probelauf: %d Fehler" % _errors)
	get_tree().quit(1 if _errors > 0 else 0)
