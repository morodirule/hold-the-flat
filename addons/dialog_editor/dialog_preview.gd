@tool
class_name DialogPreview
extends PanelContainer
## Podgląd dialogu w edytorze — symuluje DialogManager bez uruchamiania gry.

signal close_requested

const CHARS_PER_SECOND := 45.0

var _speaker: Label
var _text: RichTextLabel
var _choices: VBoxContainer
var _hint: Label
var _log: Label

var _lines: Dictionary = {}
var _start_line: String = ""
var _current_id: String = ""
var _full_text: String = ""
var _visible_chars: float = 0.0
var _typing := false
var _choice_buttons: Array = []
var _is_if_current := false


func _ready() -> void:
	_build_ui()
	visible = false


func _process(delta: float) -> void:
	if not _typing:
		return
	_visible_chars += CHARS_PER_SECOND * delta
	_text.visible_characters = int(_visible_chars)
	if int(_visible_chars) >= _full_text.length():
		_complete_typing()


func start_with(data: DialogData) -> void:
	_lines = data.lines
	_start_line = data.start_line
	_is_if_current = false
	_log.text = ""
	if _lines.is_empty() or _start_line == "" or not _lines.has(_start_line):
		_current_id = ""
		_speaker.text = ""
		_full_text = "Brak poprawnej linii startowej."
		_text.text = _full_text
		_text.visible_characters = -1
		_typing = false
		_clear_choices()
		_hint.text = "Połącz węzeł START z linią dialogową."
		return
	_show_line(_start_line)


func advance() -> void:
	if _typing:
		_complete_typing()
		return
	if _is_if_current:
		return
	if not _choice_buttons.is_empty():
		return
	var line: Dictionary = _lines.get(_current_id, {})
	if bool(line.get("end", false)):
		_end()
		return
	var next_id := str(line.get("next", ""))
	if next_id == "" or not _lines.has(next_id):
		_end()
		return
	_show_line(next_id)


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)

	var title := Label.new()
	title.text = "Test dialogu"
	title.add_theme_font_size_override("font_size", 15)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var restart_btn := Button.new()
	restart_btn.text = "Od nowa"
	restart_btn.pressed.connect(_on_restart_pressed)
	header.add_child(restart_btn)

	var close_btn := Button.new()
	close_btn.text = "Zamknij"
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close_btn)

	_speaker = Label.new()
	_speaker.add_theme_font_size_override("font_size", 15)
	_speaker.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	box.add_child(_speaker)

	_text = RichTextLabel.new()
	_text.custom_minimum_size = Vector2(0, 80)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_STOP
	_text.add_theme_font_size_override("normal_font_size", 15)
	_text.gui_input.connect(_on_text_gui_input)
	box.add_child(_text)

	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 4)
	box.add_child(_choices)

	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	box.add_child(_hint)

	_log = Label.new()
	_log.add_theme_font_size_override("font_size", 12)
	_log.add_theme_color_override("font_color", Color(0.55, 0.9, 0.7))
	box.add_child(_log)


func _show_line(line_id: String) -> void:
	# Ciche linie (bez mówcy i tekstu) pomijamy tak samo jak gra,
	# a węzły IF pokazujemy jako ręczny wybór gałęzi w podglądzie.
	var target := line_id
	var visited := {}
	while true:
		if not _lines.has(target):
			_end()
			return
		var line: Dictionary = _lines.get(target, {})
		if str(line.get("type", "line")).to_lower() == "if":
			_show_if(target, line)
			return
		if not _is_silent(line):
			break
		var skip_emit := str(line.get("emit", line.get("signal", "")))
		if skip_emit != "":
			_log.text = "→ sygnał: %s" % skip_emit
		if visited.has(target):
			_end()
			return
		visited[target] = true
		if bool(line.get("end", false)):
			_end()
			return
		var skip_next := str(line.get("next", ""))
		if skip_next == "" or not _lines.has(skip_next):
			_end()
			return
		target = skip_next

	_is_if_current = false
	_current_id = target
	var line: Dictionary = _lines.get(target, {})
	_speaker.text = str(line.get("speaker", ""))
	_full_text = str(line.get("text", ""))
	_text.text = _full_text
	_visible_chars = 0.0
	if _full_text.length() > 0:
		_typing = true
		_text.visible_characters = 0
	else:
		_typing = false
		_text.visible_characters = -1

	_clear_choices()
	var raw_choices: Variant = line.get("choices", [])
	if raw_choices is Array and not (raw_choices as Array).is_empty():
		var i := 0
		for c in raw_choices:
			if typeof(c) != TYPE_DICTIONARY:
				continue
			var btn := Button.new()
			btn.text = "%d. %s" % [i + 1, str(c.get("text", "..."))]
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.pressed.connect(_on_choice_pressed.bind(i))
			_choices.add_child(btn)
			_choice_buttons.append(btn)
			i += 1
		_hint.text = "Wybierz odpowiedź (klik) — to podgląd, gra użyje klawiszy 1-4."
	elif bool(line.get("end", false)):
		_hint.text = "Linia końcowa — kliknij «Od nowa», aby powtórzyć."
	else:
		_hint.text = "Kliknij tekst, aby przejść dalej."


func _on_choice_pressed(index: int) -> void:
	var line: Dictionary = _lines.get(_current_id, {})
	var raw_choices: Array = line.get("choices", [])
	if index < 0 or index >= raw_choices.size():
		return
	var choice: Dictionary = raw_choices[index]
	var emit_name := str(choice.get("emit", ""))
	if emit_name != "":
		_log.text = "→ sygnał: %s" % emit_name
	var next_id := str(choice.get("next", ""))
	if next_id == "" or not _lines.has(next_id):
		_end()
		return
	_show_line(next_id)


## Podgląd węzła IF: edytor nie zna flag gry, więc tester wybiera gałąź ręcznie.
func _show_if(line_id: String, line: Dictionary) -> void:
	_current_id = line_id
	_is_if_current = true
	_typing = false
	_visible_chars = 0.0
	_speaker.text = "IF"
	_full_text = "Warunek: %s" % str(line.get("condition", "(brak)"))
	_text.text = _full_text
	_text.visible_characters = -1
	_clear_choices()

	var true_id := str(line.get("next_true", ""))
	var false_id := str(line.get("next_false", ""))
	var btn_true := Button.new()
	btn_true.text = "✓ Prawda → %s" % (true_id if true_id != "" else "(brak)")
	btn_true.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn_true.disabled = true_id == ""
	btn_true.pressed.connect(_on_if_branch.bind(true_id))
	_choices.add_child(btn_true)
	_choice_buttons.append(btn_true)

	var btn_false := Button.new()
	btn_false.text = "✗ Fałsz → %s" % (false_id if false_id != "" else "(brak)")
	btn_false.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn_false.disabled = false_id == ""
	btn_false.pressed.connect(_on_if_branch.bind(false_id))
	_choices.add_child(btn_false)
	_choice_buttons.append(btn_false)

	_hint.text = "Podgląd: wybierz gałąź ręcznie. W grze zdecyduje DialogManager.flags."


func _on_if_branch(target: String) -> void:
	_is_if_current = false
	if target == "" or not _lines.has(target):
		_end()
		return
	_show_line(target)


func _complete_typing() -> void:
	_typing = false
	_text.visible_characters = -1


func _clear_choices() -> void:
	for btn in _choice_buttons:
		if is_instance_valid(btn):
			btn.queue_free()
	_choice_buttons.clear()


## Cicha linia: brak mówcy, brak tekstu i brak wyborów — nie ma czego pokazać.
static func _is_silent(line: Dictionary) -> bool:
	if str(line.get("speaker", "")).strip_edges() != "":
		return false
	if str(line.get("text", "")).strip_edges() != "":
		return false
	for c in line.get("choices", []):
		if typeof(c) == TYPE_DICTIONARY:
			return false
	return true


func _end() -> void:
	_current_id = ""
	_is_if_current = false
	_speaker.text = ""
	_full_text = "— Koniec dialogu —"
	_text.text = _full_text
	_text.visible_characters = -1
	_typing = false
	_clear_choices()
	_hint.text = "Kliknij «Od nowa», aby powtórzyć test."


func _on_restart_pressed() -> void:
	_log.text = ""
	if _start_line == "" or not _lines.has(_start_line):
		return
	_show_line(_start_line)


func _on_text_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			advance()
			accept_event()
