class_name GraphicsPanel
extends VBoxContainer

## Graphics choices for the settings of the main menu and the pause menu. Each button steps
## through its values.

const AA: Array[String] = ["Aus", "2×", "4×"]
const SHADOWS: Array[String] = ["Aus", "Einfach", "Weich"]
const AMOUNT: Array[String] = ["Wenig", "Mittel", "Viel", "Sehr viel"]
const REACH: Array[String] = ["Nah", "Mittel", "Weit", "Sehr weit"]
const SCALES: Array[float] = [0.5, 0.6, 0.7, 0.85, 1.0]
const RATES: Array[int] = [30, 60, 90, 120]

var _main: Button
var _more: Button
var _grid: GridContainer
var _buttons: Dictionary = {}


func _init() -> void:
	name = "GraphicsPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_main = _button(self, _next_level)
	_more = _button(self, _toggle_more)
	_more.text = "Grafik im Einzelnen …"
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.visible = false
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	add_child(_grid)
	_buttons["scale"] = _button(_grid, _next_scale)
	_buttons["fps"] = _button(_grid, _next_rate)
	_buttons["shadows"] = _button(_grid, _step.bind("shadows", 3))
	_buttons["aa"] = _button(_grid, _step.bind("aa", 3))
	_buttons["grass"] = _button(_grid, _step.bind("grass", 4))
	_buttons["view"] = _button(_grid, _step.bind("view", 4))
	_buttons["glow"] = _button(_grid, _step.bind("glow", 2))
	_buttons["show"] = _button(_grid, func() -> void: Graphics.toggle_fps_label())


func _ready() -> void:
	Graphics.changed.connect(_refresh)
	_refresh()


func _button(parent: Control, what: Callable) -> Button:
	var b: Button = UITheme.make_secondary_button("", Vector2(0.0, 46.0))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.pressed.connect(what)
	parent.add_child(b)
	return b


func _refresh() -> void:
	var title: String = "Automatisch"
	if Gfx.level == -2:
		title = "Eigene"
	elif Gfx.level >= 0:
		title = str(Gfx.LEVELS[Gfx.level]["name"])
	_main.text = "Grafik: %s" % title
	(_buttons["scale"] as Button).text = "Auflösung: %d %%" % roundi(float(Gfx.now["scale"]) * 100.0)
	(_buttons["fps"] as Button).text = "Bildrate: %s" % (str(Gfx.fps) if Gfx.fps > 0 else "frei")
	(_buttons["shadows"] as Button).text = "Schatten: %s" % SHADOWS[clampi(int(Gfx.now["shadows"]), 0, 2)]
	(_buttons["aa"] as Button).text = "Kanten: %s" % AA[clampi(int(Gfx.now["aa"]), 0, 2)]
	(_buttons["grass"] as Button).text = "Gras: %s" % AMOUNT[clampi(int(Gfx.now["grass"]), 0, 3)]
	(_buttons["view"] as Button).text = "Sichtweite: %s" % REACH[clampi(int(Gfx.now["view"]), 0, 3)]
	(_buttons["glow"] as Button).text = "Leuchten: %s" % ("An" if int(Gfx.now["glow"]) > 0 else "Aus")
	(_buttons["show"] as Button).text = "FPS-Anzeige: %s" % ("An" if Gfx.show_fps else "Aus")


func _toggle_more() -> void:
	_grid.visible = not _grid.visible


func _next_level() -> void:
	Graphics.pick_level(-1 if Gfx.level >= Gfx.LEVELS.size() - 1 else maxi(Gfx.level, -1) + 1)


func _step(key: String, count: int) -> void:
	Graphics.pick(key, float((int(Gfx.now[key]) + 1) % count))


func _next_scale() -> void:
	for s: float in SCALES:
		if s > float(Gfx.now["scale"]) + 0.01:
			Graphics.pick("scale", s)
			return
	Graphics.pick("scale", SCALES[0])


func _next_rate() -> void:
	Graphics.pick_fps(RATES[(RATES.find(Gfx.fps) + 1) % RATES.size()])
