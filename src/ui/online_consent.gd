class_name OnlineConsent
extends ColorRect
## Asks before anything leaves the device. Online play stays off until the player agrees here.

signal answered(agreed: bool)

const SHARED: Array = [
	["tribe", "Dein Spielername und die Namen von Art und Planet"],
	["dna", "Aussehen deiner Kreaturen, Gebäude und Schiffe, deine Phase und dein Spielstil"],
	["radar", "Deine letzte Minute Weg als Zelle und Kreatur, samt Gesang und Tanz. Andere sehen sie später"],
	["heart", "Begegnungen, Tänze, Geschenke und Bünde zwischen dir und anderen, samt Rangliste der Bünde"],
	["combat", "Dein Dorf, deine Überfälle und dein Platz in deren Rangliste, aber erst, wenn du dort auf „Mitmachen“ tippst"],
]
const PRIVATE: String = "Nicht dabei: E-Mail, Kontakte, Standort und dein Spielstand. Ohne Online-Spiel bleibt alles spielbar. Du kannst jederzeit abschalten und deine Daten in den Einstellungen löschen."

var card: PanelContainer
var _server: Label


func _init() -> void:
	name = "OnlineConsent"
	theme = UITheme.build_global_theme()
	color = Color(0.02, 0.04, 0.09, 0.88)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	card = PanelContainer.new()
	var glass: StyleBoxFlat = UITheme.make_panel_style(Color(0.032, 0.110, 0.132, 0.96), Color(0.34, 0.88, 0.94, 0.42), 22, 1)
	glass.set_content_margin_all(16.0)
	card.add_theme_stylebox_override("panel", glass)
	center.add_child(card)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 7)
	card.add_child(rows)

	var title: Label = _text("Mit anderen spielen?", 23, Color(0.88, 0.99, 1.0))
	title.add_theme_font_override("font", UITheme.get_display_font(650))
	rows.add_child(title)
	rows.add_child(_text("Kreaturen anderer leben dann in deiner Welt und deine in ihrer. Dafür schickt Gloop an den Server:", 16, UITheme.TEXT_MUTED))
	for item: Array in SHARED:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var icon: TextureRect = TextureRect.new()
		icon.texture = AssetLib.icon(item[0], 22)
		icon.custom_minimum_size = Vector2(22.0, 22.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		row.add_child(_text(item[1], 16, Color(0.90, 0.98, 1.0)))
		rows.add_child(row)
	rows.add_child(_text(PRIVATE, 15, Color(0.55, 0.95, 0.80)))
	_server = _text("", 13, UITheme.TEXT_MUTED)
	rows.add_child(_server)

	var choice: HBoxContainer = HBoxContainer.new()
	choice.add_theme_constant_override("separation", 10)
	rows.add_child(choice)
	var stay: Button = UITheme.make_secondary_button("Offline bleiben", Vector2(0.0, 48.0))
	stay.name = "Stay"
	stay.pressed.connect(_answer.bind(false))
	var join: Button = UITheme.make_primary_button("Online spielen", Vector2(0.0, 48.0), "galaxy")
	join.name = "Join"
	join.pressed.connect(_answer.bind(true))
	for button: Button in [stay, join]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.add_child(button)


func ask(server_url: String) -> void:
	_server.text = "Server: " + server_url
	var room: Vector2 = get_viewport_rect().size
	card.custom_minimum_size.x = minf(660.0, room.x - 24.0)
	visible = true


func _answer(agreed: bool) -> void:
	visible = false
	answered.emit(agreed)


static func _text(line: String, font_size: int, tone: Color) -> Label:
	var label: Label = Label.new()
	label.text = line
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_override("font", UITheme.get_ui_font(600))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tone)
	return label
