@tool
extends VBoxContainer
## Mały panel w prawym docku. Otwiera pełny edytor w osobnym oknie,
## bo graf dialogów potrzebuje dużo miejsca.

var _window: Window = null
var _panel: DialogEditorPanel = null


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var title := Label.new()
	title.text = "Edytor Dialogów"
	title.add_theme_font_size_override("font_size", 15)
	add_child(title)

	var info := Label.new()
	info.text = "Twórz dialogi graficznie — bez pisania JSON-a. Edytor otwiera się w osobnym oknie."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	add_child(info)

	var open_btn := Button.new()
	open_btn.text = "Otwórz edytor dialogów"
	open_btn.pressed.connect(_open_editor)
	add_child(open_btn)

	var hint := Label.new()
	hint.text = "Pliki zapisują się do: res://assets/dialogs/"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
	add_child(hint)


func _open_editor() -> void:
	if _window == null:
		_window = Window.new()
		_window.title = "Edytor Dialogów"
		_window.size = Vector2i(1280, 820)
		_window.min_size = Vector2i(900, 600)
		_window.close_requested.connect(_on_window_close)
		_panel = DialogEditorPanel.new()
		# Window NIE jest kontenerem: bez FULL_RECT panel zostaje w rozmiarze
		# minimalnym w lewym górnym rogu (puste szare tło, ściśnięty graf).
		_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		_window.add_child(_panel)
		add_child(_window)
	_window.popup_centered()


func _on_window_close() -> void:
	if _window != null:
		_window.hide()
