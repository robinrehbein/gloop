extends Node

var is_headless: bool = false
var muted: bool = false:
	set(value):
		if muted == value:
			return
		muted = value
		if muted:
			if is_headless or _playback == null:
				_clear_voices()
				_drone_env = 0.0
				_reset_drone_phases()
				_master_gain = 0.0
				_needs_flush = false
		else:
			_resume_playback()
var ambient_enabled: bool = false:
	set(value):
		if ambient_enabled == value:
			return
		ambient_enabled = value
		if ambient_enabled and _drone_env <= 0.0:
			_drone_base_freq = _drone_target_freq
			_drone_amp = _drone_target_amp
			_reset_drone_phases()


class _Voice:
	var f0: float = 440.0
	var f1: float = 440.0
	var dur: float = 0.1
	var amp: float = 0.2
	var wave_kind: int = 0
	var delay: float = 0.0
	var vib_rate: float = 0.0
	var vib_depth: float = 0.0
	var pan_l: float = 1.0
	var pan_r: float = 1.0
	var atk: float = 0.006
	var inv_dur: float = 10.0
	var inv_atk: float = 166.6667
	var inv_rel: float = 10.6383
	var curve: float = 0.55
	var glide: int = 0
	var t: float = 0.0
	var phase: float = 0.0
	var lp: float = 0.0
	var nstate: int = 1
	var seq: int = 0


var _player: AudioStreamPlayer = null
var _playback: AudioStreamGeneratorPlayback = null
var _sample_rate: float = 22050.0
var _voice_pool: Array[_Voice] = []
var _active_count: int = 0
var _voice_seq: int = 0
var _drone_phase_a: float = 0.0
var _drone_phase_b: float = 0.0
var _drone_lfo_phase: float = 0.0
var _drone_base_freq: float = 98.0
var _drone_target_freq: float = 98.0
var _drone_amp: float = 0.045
var _drone_target_amp: float = 0.045
var _drone_env: float = 0.0
var _master_gain: float = 1.0
var _app_paused: bool = false
var _focus_lost: bool = false
var _needs_flush: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _noise_seed: int = 133791
var _clock: float = 0.0
var _last_eat_time: float = -10.0
var _eat_combo: int = 0

const _DEFAULT_SAMPLE_RATE: float = 22050.0
const _MIN_SAMPLE_RATE: float = 8000.0
const _MAX_SAMPLE_RATE: float = 96000.0
const _MIN_FREQ: float = 20.0
const _MAX_VOICES: int = 20
const _MAX_FRAMES_PER_TICK: int = 512
const _FLUSH_ZERO_FRAMES: int = 16
const _MUTE_FADE_SEC: float = 0.008
const _DRONE_FADE_SEC: float = 0.042
const _DRONE_SMOOTH_SEC: float = 0.045
const _LIMIT_KNEE: float = 0.65
const _OUTPUT_CLAMP: float = 0.98
const _LIMIT_HEADROOM: float = 0.33
const _DENORMAL_EPS: float = 1e-12
const _LCG_TO_UNIT: float = 2.0 / 2147483647.0

const _WAVE_SINE: int = 0
const _WAVE_TRI: int = 1
const _WAVE_WARM: int = 2
const _WAVE_SQUARE: int = 3
const _WAVE_NOISE: int = 4

const _EAT_SCALE: Array[float] = [1.0, 1.0595, 1.1225, 1.1892, 1.2599]


static func _safe_finite(v: float, fallback: float = 0.0) -> float:
	return v if is_finite(v) else fallback


static func _wave_to_id(wave: String) -> int:
	match wave:
		"sine":
			return _WAVE_SINE
		"tri":
			return _WAVE_TRI
		"warm":
			return _WAVE_WARM
		"noise":
			return _WAVE_NOISE
		_:
			return _WAVE_SQUARE


static func _soft_limit(x: float) -> float:
	if not is_finite(x):
		return 0.0
	var ax: float = absf(x)
	if ax < _DENORMAL_EPS:
		return 0.0
	if ax <= _LIMIT_KNEE:
		return x
	var over: float = ax - _LIMIT_KNEE
	var limited: float = _LIMIT_KNEE + _LIMIT_HEADROOM * (over / (_LIMIT_HEADROOM + over))
	if limited > _OUTPUT_CLAMP:
		limited = _OUTPUT_CLAMP
	return limited if x >= 0.0 else -limited


func _ensure_voice_pool() -> void:
	if _voice_pool.size() == _MAX_VOICES:
		return
	_voice_pool.clear()
	_voice_pool.resize(_MAX_VOICES)
	for i: int in range(_MAX_VOICES):
		_voice_pool[i] = _Voice.new()
	_active_count = 0


func _clear_voices() -> void:
	_active_count = 0


func _reset_drone_phases() -> void:
	_drone_phase_a = 0.0
	_drone_phase_b = 0.0
	_drone_lfo_phase = 0.0


func _valid_sample_rate() -> float:
	if not is_finite(_sample_rate) or _sample_rate <= 0.0:
		_sample_rate = _DEFAULT_SAMPLE_RATE
	else:
		_sample_rate = clampf(_sample_rate, _MIN_SAMPLE_RATE, _MAX_SAMPLE_RATE)
	return _sample_rate


func _can_play() -> bool:
	return not is_headless and not muted and not _app_paused and not _focus_lost and _playback != null


func _suspend_playback() -> void:
	_clear_voices()
	_drone_env = 0.0
	_reset_drone_phases()
	_master_gain = 0.0
	_needs_flush = false
	if _player != null and is_instance_valid(_player):
		_player.stream_paused = true


func _resume_playback() -> void:
	if is_headless or muted or _app_paused or _focus_lost:
		return
	if _player == null or not is_instance_valid(_player):
		return
	_player.stream_paused = false
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback


func _ready() -> void:
	_rng.randomize()
	_ensure_voice_pool()
	var sr: float = _valid_sample_rate()
	is_headless = DisplayServer.get_name() == "headless"
	if is_headless or AudioServer.get_driver_name() == "Dummy":
		return
	if _player != null:
		return
	_player = AudioStreamPlayer.new()
	var gen: AudioStreamGenerator = AudioStreamGenerator.new()
	gen.mix_rate = sr
	gen.buffer_length = 0.12
	_player.stream = gen
	_player.volume_db = -8.0
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
	if muted or _app_paused or _focus_lost:
		_master_gain = 0.0
		_player.stream_paused = true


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
			if not _app_paused:
				_resume_playback()


func _exit_tree() -> void:
	_clear_voices()
	_drone_env = 0.0
	_reset_drone_phases()
	_master_gain = 0.0
	_needs_flush = false
	_playback = null
	if _player != null:
		if is_instance_valid(_player):
			_player.stop()
			_player.stream = null
			if _player.get_parent() == self:
				remove_child(_player)
			_player.queue_free()
		_player = null
	_voice_pool.clear()


func set_ambient_drone(enabled: bool, base_freq: float = 98.0, amp: float = 0.045) -> void:
	if enabled:
		var safe_freq: float = base_freq if (is_finite(base_freq) and base_freq > 0.0) else 98.0
		var safe_amp: float = amp if (is_finite(amp) and amp >= 0.0) else 0.0
		_drone_target_freq = clampf(safe_freq, 55.0, 220.0)
		_drone_target_amp = clampf(safe_amp, 0.0, 0.12)
		if _drone_env <= 0.0:
			_drone_base_freq = _drone_target_freq
			_drone_amp = _drone_target_amp
			_reset_drone_phases()
	ambient_enabled = enabled


func _detune(spread: float = 0.055) -> float:
	return 1.0 + _rng.randf_range(-spread, spread)


func _process(delta: float) -> void:
	if is_finite(delta) and delta > 0.0:
		_clock += minf(delta, 0.25)
	if is_headless or _playback == null or _app_paused or _focus_lost:
		return

	var has_drone: bool = ambient_enabled or _drone_env > 0.0
	var has_audio: bool = _active_count > 0 or has_drone
	if muted:
		if _master_gain <= 0.0 or not has_audio:
			_clear_voices()
			_drone_env = 0.0
			_reset_drone_phases()
			_master_gain = 0.0
			if _needs_flush:
				var flush_avail: int = mini(_playback.get_frames_available(), _FLUSH_ZERO_FRAMES)
				for _fi: int in range(flush_avail):
					_playback.push_frame(Vector2.ZERO)
				_needs_flush = false
			if _player != null and is_instance_valid(_player) and not _player.stream_paused:
				_player.stream_paused = true
			return
	elif not has_audio:
		if _needs_flush:
			var idle_avail: int = mini(_playback.get_frames_available(), _FLUSH_ZERO_FRAMES)
			for _fi: int in range(idle_avail):
				_playback.push_frame(Vector2.ZERO)
			_needs_flush = false
		return

	var frames_avail: int = _playback.get_frames_available()
	if frames_avail <= 0:
		return

	var sr: float = _valid_sample_rate()
	var step: float = 1.0 / sr
	var two_pi_step: float = TAU * step
	var max_freq: float = sr * 0.45
	var nyquist_lp: float = sr * 0.35
	var master_step: float = step / _MUTE_FADE_SEC
	var drone_env_step: float = step / _DRONE_FADE_SEC
	var drone_smooth: float = 1.0 - exp(-step / _DRONE_SMOOTH_SEC)
	var target_master: float = 0.0 if muted else 1.0
	var to_push: int = mini(frames_avail, _MAX_FRAMES_PER_TICK)
	var stopped_mid_chunk: bool = false

	for _i: int in range(to_push):
		if _master_gain != target_master:
			if _master_gain < target_master:
				_master_gain = minf(target_master, _master_gain + master_step)
			else:
				_master_gain = maxf(target_master, _master_gain - master_step)
				if _master_gain < _DENORMAL_EPS:
					_master_gain = 0.0

		var sample_l: float = 0.0
		var sample_r: float = 0.0

		if ambient_enabled:
			if _drone_env < 1.0:
				_drone_env = minf(1.0, _drone_env + drone_env_step)
		elif _drone_env > 0.0:
			_drone_env = maxf(0.0, _drone_env - drone_env_step)
			if _drone_env < _DENORMAL_EPS:
				_drone_env = 0.0
				_reset_drone_phases()

		if _drone_env > 0.0:
			_drone_base_freq += (_drone_target_freq - _drone_base_freq) * drone_smooth
			_drone_amp += (_drone_target_amp - _drone_amp) * drone_smooth
			_drone_lfo_phase += 0.16 * two_pi_step
			if not is_finite(_drone_lfo_phase) or _drone_lfo_phase < 0.0:
				_drone_lfo_phase = 0.0
			elif _drone_lfo_phase >= TAU:
				_drone_lfo_phase = fmod(_drone_lfo_phase, TAU)
			var lfo: float = 0.5 + 0.5 * sin(_drone_lfo_phase)
			_drone_phase_a += _drone_base_freq * two_pi_step
			if not is_finite(_drone_phase_a) or _drone_phase_a < 0.0:
				_drone_phase_a = 0.0
			elif _drone_phase_a >= TAU:
				_drone_phase_a = fmod(_drone_phase_a, TAU)
			_drone_phase_b += (_drone_base_freq * 1.4983) * two_pi_step
			if not is_finite(_drone_phase_b) or _drone_phase_b < 0.0:
				_drone_phase_b = 0.0
			elif _drone_phase_b >= TAU:
				_drone_phase_b = fmod(_drone_phase_b, TAU)
			var sa: float = sin(_drone_phase_a)
			var sb: float = sin(_drone_phase_b)
			var sa2: float = sa * cos(_drone_phase_a) * 2.0
			var swell: float = (0.62 + 0.38 * lfo) * _drone_amp * _drone_env
			sample_l += (sa * 0.62 + sa2 * 0.08 + sb * 0.30) * swell
			sample_r += (sa * 0.60 + sa2 * 0.06 + sb * 0.34) * swell * (0.94 + 0.06 * lfo)

		var vi: int = _active_count - 1
		while vi >= 0:
			var v: _Voice = _voice_pool[vi]
			if v.delay > 0.0:
				v.delay -= step
				vi -= 1
				continue

			var t: float = v.t
			if not is_finite(t) or not is_finite(v.dur) or v.dur <= 0.0 or t >= v.dur:
				_active_count -= 1
				if vi < _active_count:
					_voice_pool[vi] = _voice_pool[_active_count]
					_voice_pool[_active_count] = v
				vi -= 1
				continue

			var prog: float = t * v.inv_dur
			var g: float = prog
			if v.glide == 1:
				g = prog * (2.0 - prog)
			elif v.glide == 2:
				g = prog * prog

			var freq: float = lerpf(v.f0, v.f1, g)
			if v.vib_rate > 0.0:
				freq += sin(t * v.vib_rate * TAU) * v.vib_depth
			if not is_finite(freq):
				freq = v.f0
			freq = clampf(freq, _MIN_FREQ, max_freq)

			var env_shape: float = 0.0
			if t < v.atk:
				var u: float = clampf(t * v.inv_atk, 0.0, 1.0)
				env_shape = u * u * (3.0 - 2.0 * u)
			else:
				var rem: float = clampf(1.0 - (t - v.atk) * v.inv_rel, 0.0, 1.0)
				env_shape = lerpf(rem, rem * rem, v.curve)
			var env: float = env_shape * v.amp

			var phase: float = v.phase + freq * two_pi_step
			if not is_finite(phase) or phase < 0.0:
				phase = 0.0
			elif phase >= TAU:
				phase = fmod(phase, TAU)
			v.phase = phase

			var wave: float = 0.0
			var wk: int = v.wave_kind
			if wk == _WAVE_NOISE:
				var nstate: int = (v.nstate * 1664525 + 1013904223) & 0x7FFFFFFF
				v.nstate = nstate
				var white: float = float(nstate) * _LCG_TO_UNIT - 1.0
				var lp: float = lerpf(v.lp, white, clampf(freq / nyquist_lp, 0.04, 0.65))
				if not is_finite(lp) or absf(lp) < _DENORMAL_EPS:
					lp = 0.0
				v.lp = lp
				wave = lp * 1.45
			else:
				var s: float = sin(phase)
				if wk == _WAVE_SINE:
					wave = s
				else:
					var c: float = cos(phase)
					var s2: float = 2.0 * s * c
					var s3: float = s * (3.0 - 4.0 * s * s)
					var bright: float = 1.0 - prog * 0.65
					if wk == _WAVE_TRI:
						wave = s * 0.80 + s2 * 0.09 * bright - s3 * 0.11 * bright
					elif wk == _WAVE_WARM:
						wave = s * 0.66 + s2 * 0.24 * bright + s3 * 0.10 * bright * bright
					else:
						var raw: float = s * 1.55 + s2 * 0.16 * bright - s3 * 0.34 * bright
						wave = raw / (1.0 + absf(raw) * 0.35)

			var val: float = wave * env
			sample_l += val * v.pan_l
			sample_r += val * v.pan_r
			v.t = t + step
			vi -= 1

		sample_l = _soft_limit(sample_l * _master_gain)
		sample_r = _soft_limit(sample_r * _master_gain)
		_playback.push_frame(Vector2(sample_l, sample_r))
		_needs_flush = sample_l != 0.0 or sample_r != 0.0

		if muted and _master_gain <= 0.0:
			_clear_voices()
			_drone_env = 0.0
			_reset_drone_phases()
			_needs_flush = false
			stopped_mid_chunk = true
			break

	if stopped_mid_chunk and _player != null and is_instance_valid(_player) and not _player.stream_paused:
		_player.stream_paused = true


func _add_voice(
	f0: float,
	f1: float,
	dur: float,
	amp: float = 0.26,
	wave: String = "sine",
	delay: float = 0.0,
	vib_rate: float = 0.0,
	vib_depth: float = 0.0,
	pan: float = 0.0,
	atk: float = 0.006,
	curve: float = 0.55,
	glide: int = 0
) -> void:
	if not _can_play():
		return
	if not is_finite(dur) or dur <= 0.0:
		return
	if not is_finite(amp) or amp <= 0.0:
		return

	var sr: float = _valid_sample_rate()
	var max_freq: float = sr * 0.45
	var f0_valid: bool = is_finite(f0) and f0 > 0.0
	var f1_valid: bool = is_finite(f1) and f1 > 0.0
	if not f0_valid and not f1_valid:
		return
	var safe_f0: float = clampf(f0 if f0_valid else f1, _MIN_FREQ, max_freq)
	var safe_f1: float = clampf(f1 if f1_valid else f0, _MIN_FREQ, max_freq)
	var safe_dur: float = clampf(dur, 0.012, 10.0)
	var safe_atk: float = clampf(_safe_finite(atk, 0.006), 0.003, safe_dur * 0.45)
	var safe_pan: float = clampf(_safe_finite(pan, 0.0), -1.0, 1.0)

	_ensure_voice_pool()
	var v: _Voice = null
	if _active_count < _MAX_VOICES:
		v = _voice_pool[_active_count]
		_active_count += 1
	else:
		var oldest_idx: int = 0
		var oldest_seq: int = _voice_pool[0].seq
		for idx: int in range(1, _MAX_VOICES):
			if _voice_pool[idx].seq < oldest_seq:
				oldest_seq = _voice_pool[idx].seq
				oldest_idx = idx
		v = _voice_pool[oldest_idx]

	_noise_seed = (_noise_seed * 1664525 + 1013904223) & 0x7FFFFFFF
	_voice_seq += 1
	v.f0 = safe_f0
	v.f1 = safe_f1
	v.dur = safe_dur
	v.amp = clampf(amp, 0.0, 1.0)
	v.wave_kind = _wave_to_id(wave)
	v.delay = maxf(0.0, _safe_finite(delay, 0.0))
	v.vib_rate = maxf(0.0, _safe_finite(vib_rate, 0.0))
	v.vib_depth = clampf(_safe_finite(vib_depth, 0.0), 0.0, max_freq * 0.5)
	v.pan_l = 1.0 - maxf(0.0, safe_pan) * 0.45
	v.pan_r = 1.0 + minf(0.0, safe_pan) * 0.45
	v.atk = safe_atk
	v.inv_dur = 1.0 / safe_dur
	v.inv_atk = 1.0 / safe_atk
	v.inv_rel = 1.0 / maxf(0.001, safe_dur - safe_atk)
	v.curve = clampf(_safe_finite(curve, 0.55), 0.0, 1.0)
	v.glide = glide
	v.t = 0.0
	v.phase = 0.0
	v.lp = 0.0
	v.nstate = _noise_seed
	v.seq = _voice_seq


func play_chord(freqs: Array, dur: float = 0.32, amp: float = 0.16, wave: String = "warm", arpeggio_step: float = 0.04) -> void:
	if not _can_play() or freqs.is_empty():
		return
	if not is_finite(dur) or dur <= 0.0 or not is_finite(amp) or amp <= 0.0:
		return
	var safe_step: float = maxf(0.0, _safe_finite(arpeggio_step, 0.04))
	var denom: float = maxf(1.0, float(freqs.size() - 1))
	for idx: int in range(freqs.size()):
		var raw_f: Variant = freqs[idx]
		var t_id: int = typeof(raw_f)
		if t_id != TYPE_FLOAT and t_id != TYPE_INT:
			continue
		var f: float = float(raw_f)
		if not is_finite(f) or f <= 0.0:
			continue
		var pan: float = lerpf(-0.38, 0.38, float(idx) / denom)
		_add_voice(f * 0.985, f * 1.003, dur, amp, wave, float(idx) * safe_step, 4.2, f * 0.010, pan, 0.012, 0.62, 1)


func play_vocal(mood: String = "happy", pitch_mult: float = 1.0) -> void:
	if not _can_play():
		return
	var safe_pm: float = pitch_mult if (is_finite(pitch_mult) and pitch_mult > 0.0) else 1.0
	var pm: float = clampf(safe_pm, 0.5, 2.2) * _detune(0.045)
	match mood:
		"happy", "charm":
			_add_voice(340.0 * pm, 540.0 * pm, 0.15, 0.22, "warm", 0.0, 8.0, 16.0, -0.15, 0.009, 0.5, 1)
			_add_voice(460.0 * pm, 680.0 * pm, 0.19, 0.19, "tri", 0.105, 7.0, 20.0, 0.15, 0.010, 0.55, 1)
		"angry", "growl":
			_add_voice(170.0 * pm, 105.0 * pm, 0.23, 0.26, "square", 0.0, 16.0, 13.0, 0.0, 0.010, 0.45, 2)
			_add_voice(125.0 * pm, 82.0 * pm, 0.25, 0.20, "tri", 0.03, 12.0, 9.0, 0.0, 0.012, 0.5, 2)
		"curious":
			_add_voice(310.0 * pm, 590.0 * pm, 0.20, 0.22, "warm", 0.0, 6.0, 14.0, 0.0, 0.010, 0.45, 1)
		"celebrate":
			play_chord([392.0 * pm, 493.88 * pm, 587.33 * pm, 783.99 * pm], 0.38, 0.15, "warm", 0.052)
			_add_voice(783.99 * pm, 1046.5 * pm, 0.28, 0.09, "tri", 0.21, 5.5, 12.0, 0.12, 0.016, 0.6, 1)
		_:
			_add_voice(360.0 * pm, 480.0 * pm, 0.18, 0.21, "warm", 0.0, 6.0, 13.0, 0.0, 0.009, 0.5, 1)


func play_click() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.05)
	_add_voice(520.0 * pm, 700.0 * pm, 0.055, 0.19, "tri", 0.0, 0.0, 0.0, 0.0, 0.004, 0.8, 1)
	_add_voice(260.0 * pm, 190.0 * pm, 0.032, 0.08, "sine", 0.0, 0.0, 0.0, 0.0, 0.004, 0.85, 2)


func play_undo() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.04)
	_add_voice(520.0 * pm, 340.0 * pm, 0.095, 0.19, "tri", 0.0, 0.0, 0.0, 0.0, 0.005, 0.7, 2)
	_add_voice(260.0 * pm, 170.0 * pm, 0.08, 0.08, "sine", 0.015, 0.0, 0.0, 0.0, 0.006, 0.7, 2)


func play_eat(is_meat: bool = false) -> void:
	if not _can_play():
		return
	if is_meat:
		var pm: float = _detune(0.07)
		_add_voice(250.0 * pm, 125.0 * pm, 0.095, 0.26, "square", 0.0, 0.0, 0.0, 0.0, 0.004, 0.7, 2)
		_add_voice(580.0 * pm, 210.0 * pm, 0.085, 0.16, "noise", 0.018, 0.0, 0.0, 0.0, 0.004, 0.85, 2)
		_add_voice(145.0 * pm, 95.0 * pm, 0.075, 0.14, "sine", 0.045, 0.0, 0.0, 0.0, 0.008, 0.65, 2)
	else:
		if _clock - _last_eat_time < 1.15:
			_eat_combo = mini(_eat_combo + 1, _EAT_SCALE.size() - 1)
		else:
			_eat_combo = 0
		_last_eat_time = _clock
		var pm: float = _EAT_SCALE[_eat_combo] * _detune(0.045)
		_add_voice(320.0 * pm, 660.0 * pm, 0.11, 0.22, "warm", 0.0, 0.0, 0.0, 0.0, 0.005, 0.65, 1)
		_add_voice(540.0 * pm, 880.0 * pm, 0.10, 0.14, "tri", 0.04, 0.0, 0.0, 0.08, 0.005, 0.75, 1)


func play_dodge() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.065)
	_add_voice(440.0 * pm, 900.0 * pm, 0.10, 0.19, "tri", 0.0, 10.0, 20.0, 0.0, 0.007, 0.55, 1)
	_add_voice(880.0 * pm, 300.0 * pm, 0.12, 0.13, "noise", 0.012, 0.0, 0.0, 0.0, 0.010, 0.6, 2)


func play_snap(is_centerline: bool = false) -> void:
	if not _can_play():
		return
	if is_centerline:
		var pm: float = _detune(0.04)
		_add_voice(587.33 * pm, 880.0 * pm, 0.09, 0.20, "warm", 0.0, 0.0, 0.0, 0.0, 0.004, 0.75, 1)
		_add_voice(880.0 * pm, 1174.66 * pm, 0.08, 0.13, "tri", 0.025, 0.0, 0.0, 0.0, 0.004, 0.8, 1)
	else:
		var pm: float = _detune(0.06)
		_add_voice(420.0 * pm, 640.0 * pm, 0.065, 0.18, "tri", 0.0, 0.0, 0.0, 0.0, 0.004, 0.8, 1)
		_add_voice(190.0 * pm, 260.0 * pm, 0.045, 0.11, "sine", 0.0, 0.0, 0.0, 0.0, 0.004, 0.85, 1)


func play_delete_whoosh() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.06)
	_add_voice(740.0 * pm, 140.0 * pm, 0.17, 0.20, "noise", 0.0, 6.0, 18.0, 0.0, 0.012, 0.6, 2)
	_add_voice(350.0 * pm, 115.0 * pm, 0.13, 0.13, "warm", 0.018, 0.0, 0.0, 0.0, 0.008, 0.65, 2)


func play_alpha_warning() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.02)
	_add_voice(196.0 * pm, 130.81 * pm, 0.26, 0.25, "square", 0.0, 7.0, 9.0, 0.0, 0.022, 0.45, 2)
	_add_voice(146.83 * pm, 103.83 * pm, 0.32, 0.23, "square", 0.19, 6.0, 7.5, 0.0, 0.025, 0.5, 2)
	_add_voice(293.66 * pm, 196.0 * pm, 0.22, 0.12, "warm", 0.19, 5.0, 8.0, 0.0, 0.018, 0.55, 2)


func play_milestone() -> void:
	if not _can_play():
		return
	play_chord([392.0, 493.88, 587.33, 783.99, 987.77], 0.48, 0.15, "warm", 0.055)
	_add_voice(1174.66, 1179.0, 0.36, 0.08, "tri", 0.24, 5.0, 10.0, 0.22, 0.018, 0.65, 1)


func play_idle_claim() -> void:
	if not _can_play():
		return
	play_chord([523.25, 659.25, 783.99, 1046.5], 0.38, 0.15, "warm", 0.048)


func play_dna() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.045)
	play_chord([440.0 * pm, 554.37 * pm, 659.25 * pm, 880.0 * pm], 0.26, 0.13, "tri", 0.038)


func play_sing(pitch_mult: float = 1.0) -> void:
	if not _can_play():
		return
	var safe_pm: float = pitch_mult if (is_finite(pitch_mult) and pitch_mult > 0.0) else 1.0
	var pm: float = clampf(safe_pm, 0.5, 2.2) * _detune(0.03)
	_add_voice(380.0 * pm, 540.0 * pm, 0.24, 0.21, "warm", 0.0, 6.2, 15.0, -0.2, 0.016, 0.4, 1)
	_add_voice(570.0 * pm, 720.0 * pm, 0.28, 0.15, "tri", 0.075, 5.5, 16.0, 0.2, 0.018, 0.45, 1)


func play_bite() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.075)
	_add_voice(225.0 * pm, 76.0 * pm, 0.125, 0.28, "square", 0.0, 0.0, 0.0, 0.0, 0.003, 0.72, 2)
	_add_voice(640.0 * pm, 140.0 * pm, 0.095, 0.19, "noise", 0.012, 0.0, 0.0, 0.0, 0.003, 0.85, 2)


func play_build() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.045)
	play_chord([293.66 * pm, 440.0 * pm, 587.33 * pm], 0.22, 0.14, "warm", 0.032)


func play_laser() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.06)
	_add_voice(960.0 * pm, 210.0 * pm, 0.16, 0.20, "square", 0.0, 22.0, 32.0, 0.0, 0.004, 0.6, 2)
	_add_voice(640.0 * pm, 175.0 * pm, 0.13, 0.14, "warm", 0.018, 0.0, 0.0, 0.0, 0.005, 0.65, 2)


func play_electric() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.07)
	_add_voice(1140.0 * pm, 410.0 * pm, 0.18, 0.19, "square", 0.0, 38.0, 85.0, -0.3, 0.004, 0.55, 2)
	_add_voice(1300.0 * pm, 340.0 * pm, 0.21, 0.17, "noise", 0.03, 28.0, 65.0, 0.3, 0.006, 0.6, 2)


func play_poison() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.06)
	_add_voice(440.0 * pm, 130.0 * pm, 0.28, 0.19, "noise", 0.0, 8.0, 45.0, 0.0, 0.018, 0.5, 2)
	_add_voice(320.0 * pm, 185.0 * pm, 0.24, 0.14, "warm", 0.04, 11.0, 26.0, 0.0, 0.014, 0.55, 2)


func play_splash() -> void:
	if not _can_play():
		return
	var pm: float = _detune(0.065)
	_add_voice(950.0 * pm, 120.0 * pm, 0.34, 0.24, "noise", 0.0, 12.0, 48.0, 0.0, 0.010, 0.55, 2)
	_add_voice(230.0 * pm, 510.0 * pm, 0.22, 0.17, "warm", 0.07, 7.0, 22.0, 0.0, 0.008, 0.6, 1)


func play_evolve() -> void:
	if not _can_play():
		return
	play_chord([261.63, 329.63, 392.0, 523.25, 659.25], 0.48, 0.15, "warm", 0.058)
	_add_voice(783.99, 1046.5, 0.42, 0.09, "tri", 0.29, 5.0, 11.0, 0.18, 0.025, 0.6, 1)


func play_superpower() -> void:
	if not _can_play():
		return
	play_chord([220.0, 329.63, 440.0, 659.25, 880.0], 0.52, 0.15, "warm", 0.048)
	_add_voice(110.0, 111.5, 0.56, 0.16, "sine", 0.0, 3.0, 2.0, 0.0, 0.030, 0.4, 1)
