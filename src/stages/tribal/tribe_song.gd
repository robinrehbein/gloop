class_name TribeSong
extends Control
## What the tribe wants from the Grummhorn is asked right beside it: hunt or sing. Who sings hears it hum
## a short melody on three tones and answers with the same ones. Three melodies, each one tone longer.

signal hunt_chosen
signal song_chosen
signal hummed(tone: int)
signal sung(tone: int, right: bool)
signal verse_done(verses: int)
signal won
signal lost

enum Turn { OFF, ASK, HUM, ANSWER, REST }

const TONES: Array[Dictionary] = [
	{"icon": "drum", "name": "Tief", "tone": Color(0.98, 0.56, 0.30), "pitch": 0.667},
	{"icon": "dance", "name": "Mittel", "tone": Color(0.98, 0.84, 0.30), "pitch": 1.0},
	{"icon": "sing", "name": "Hoch", "tone": Color(0.36, 0.88, 0.98), "pitch": 1.5},
]
const VERSES: int = 3
const FIRST_LENGTH: int = 3
const FAULTS: int = 3 # So many wrong tones are forgiven.
const BEAT: float = 0.62
const PATIENCE: float = 6.0 # Then it hums the melody once more.
const ORB: float = 66.0
const ASK_SPOTS: Array[Vector2] = [Vector2(-104.0, 20.0), Vector2(104.0, 20.0)]
const TONE_SPOTS: Array[Vector2] = [Vector2(-112.0, 92.0), Vector2(0.0, 122.0), Vector2(112.0, 92.0)]

var turn: Turn = Turn.OFF
var melody: Array[int] = []
var verses: int = 0
var faults: int = 0
var clock: float = 0.0 # Runs with the song, to sway by.

var _at: int = 0 # Next tone to hum or to answer.
var _left: float = 0.0
var _grown: float = 0.0
var _glow: Array[float] = [0.0, 0.0, 0.0]
var _asks: Array[Button] = []
var _orbs: Array[Button] = []
var _middle: Vector2 = Vector2.ZERO


func _init() -> void:
	name = "TribeSong"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	_asks.append(_orb("combat", "Jagen", UITheme.ACCENT_RED, func() -> void: _choose(hunt_chosen)))
	_asks.append(_orb("sing", "Singen", UITheme.ACCENT_GREEN, func() -> void: _choose(song_chosen)))
	for i: int in range(TONES.size()):
		_orbs.append(_orb(TONES[i]["icon"], TONES[i]["name"], TONES[i]["tone"], func() -> void: press(i)))


func _orb(icon: String, label: String, tone: Color, act: Callable) -> Button:
	var orb: Button = UITheme.make_action_orb(icon, label, tone, ORB)
	orb.pressed.connect(act)
	orb.visible = false
	add_child(orb)
	return orb


func is_on() -> bool:
	return turn >= Turn.HUM


func ask() -> void:
	turn = Turn.ASK
	_left = 9.0
	_grown = 0.0


func close() -> void:
	turn = Turn.OFF


func _choose(what: Signal) -> void:
	close()
	what.emit()


func begin() -> void:
	verses = 0
	faults = 0
	_grown = 0.0
	_new_melody()


func _new_melody() -> void:
	melody.clear()
	for i: int in range(FIRST_LENGTH + verses):
		var tone: int = randi() % 3
		# Never the same tone three times, that is hard to count.
		if i > 1 and melody[i - 1] == tone and melody[i - 2] == tone:
			tone = (tone + 1 + randi() % 2) % 3
		melody.append(tone)
	_hum(1.0)


func _hum(after: float) -> void:
	turn = Turn.HUM
	_at = 0
	_left = after


## The player sings one tone.
func press(tone: int) -> void:
	if turn != Turn.ANSWER:
		return
	_glow[tone] = 1.0
	if melody[_at] != tone:
		faults += 1
		sung.emit(tone, false)
		if faults > FAULTS:
			close()
			lost.emit()
		else:
			_hum(1.3)
		return
	_at += 1
	_left = PATIENCE
	sung.emit(tone, true)
	if _at < melody.size():
		return
	verses += 1
	verse_done.emit(verses)
	if verses >= VERSES:
		close()
		won.emit()
	else:
		turn = Turn.REST
		_left = 1.1


func tick(delta: float) -> void:
	clock += delta
	for i: int in range(3):
		_glow[i] = maxf(0.0, _glow[i] - delta * 2.4)
	_left -= delta
	if _left > 0.0:
		return
	match turn:
		Turn.ASK:
			close()
		Turn.HUM:
			if _at < melody.size():
				_glow[melody[_at]] = 1.0
				hummed.emit(melody[_at])
				_at += 1
				_left = BEAT
			else:
				turn = Turn.ANSWER
				_at = 0
				_left = PATIENCE
		Turn.ANSWER:
			_hum(0.3)
		Turn.REST:
			_new_melody()


func words() -> String:
	match turn:
		Turn.HUM:
			return "Hör zu …"
		Turn.ANSWER:
			return "Sing nach! %d/%d" % [_at, melody.size()]
		_:
			return "Es gefällt ihm!"


## How far it is won over, 0 to 1.
func trust() -> float:
	return (float(verses) + (float(_at) / float(melody.size()) if turn == Turn.ANSWER else 0.0)) / float(VERSES)


## Keeps the buttons around the animal, but always wholly on the screen.
func follow(at: Vector2, delta: float) -> void:
	visible = turn != Turn.OFF
	if not visible:
		return
	_grown = minf(1.0, _grown + delta * 5.0)
	var view: Vector2 = size
	_middle = Vector2(clampf(at.x, 160.0, maxf(160.0, view.x - 160.0)), clampf(at.y, 150.0, maxf(150.0, view.y - 178.0)))
	var out: float = 1.0 - pow(1.0 - _grown, 3.0)
	for i: int in range(_asks.size()):
		_place(_asks[i], turn == Turn.ASK, ASK_SPOTS[i] * out, 1.0, out)
	for i: int in range(_orbs.size()):
		# While it hums the buttons only listen, so they step back a little.
		_place(_orbs[i], is_on(), TONE_SPOTS[i] * out, 1.0 + 0.24 * _glow[i], out * (1.0 if turn == Turn.ANSWER or _glow[i] > 0.05 else 0.55))
	queue_redraw()


func _place(orb: Button, shown: bool, off: Vector2, big: float, clear: float) -> void:
	orb.visible = shown
	orb.scale = Vector2.ONE * big
	orb.modulate.a = clear
	orb.position = _middle + off - Vector2.ONE * ORB * 0.5


func _draw() -> void:
	if not is_on():
		return
	for i: int in range(3):
		if _glow[i] > 0.0:
			var tone: Color = TONES[i]["tone"]
			var mid: Vector2 = _middle + TONE_SPOTS[i]
			draw_circle(mid, ORB * 0.62 + 10.0 * _glow[i], Color(tone, 0.38 * _glow[i]), true, -1.0, true)
			draw_arc(mid, ORB * 0.6 + 30.0 * (1.0 - _glow[i]), 0.0, TAU, 40, Color(tone, 0.9 * _glow[i]), 3.0, true)


func rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for orb: Button in _asks + _orbs:
		if visible and orb.visible:
			out.append(Rect2(orb.position, Vector2.ONE * ORB).grow(8.0))
	return out
