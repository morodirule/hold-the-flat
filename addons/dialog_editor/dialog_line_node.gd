@tool
class_name DialogLineNode
extends GraphNode
## Węzeł jednej linii dialogowej w grafie edytora.
## Port 0 (prawy) = "Dalej", porty 1..N = kolejne wybory.

signal changed
signal delete_requested(line_id: String)

var line_id: String = ""
var next_target: String = ""
var choice_targets: Array = []

var _speaker: LineEdit
var _text: TextEdit
var _emit: LineEdit
var _end_check: CheckBox
var _choices_box: VBoxContainer
var _summary: Label
var _choice_rows: Array = []
var _updating := false
var _last_choice_slots := 0


func setup(id: String, data: Dictionary, pos: Vector2) -> void:
	line_id = id
	name = id
	title = id
	position_offset = pos
	custom_minimum_size = Vector2(380, 0)
	resizable = true
	_build_ui()
	apply_data(data)


func get_choice_count() -> int:
	return _choice_rows.size()


func get_data() -> Dictionary:
	var choices := []
	for i in _choice_rows.size():
		var row: Dictionary = _choice_rows[i]
		var target := ""
		if i < choice_targets.size():
			target = str(choice_targets[i])
		choices.append({
			"text": (row["text"] as LineEdit).text,
			"emit": (row["emit"] as LineEdit).text,
			"next": target,
		})
	return {
		"speaker": _speaker.text,
		"text": _text.text,
		"emit": _emit.text,
		"end": _end_check.button_pressed,
		"next": next_target,
		"choices": choices,
	}


func apply_data(data: Dictionary) -> void:
	_updating = true
	_speaker.text = str(data.get("speaker", ""))
	_text.text = str(data.get("text", ""))
	_emit.text = str(data.get("emit", ""))
	_end_check.button_pressed = bool(data.get("end", false))
	next_target = str(data.get("next", ""))

	for row in _choice_rows:
		var box: HBoxContainer = row["box"]
		if is_instance_valid(box):
			box.queue_free()
	_choice_rows.clear()
	choice_targets.clear()

	var raw_choices: Variant = data.get("choices", [])
	if raw_choices is Array:
		for c in raw_choices:
			if typeof(c) != TYPE_DICTIONARY:
				continue
			_add_choice_row(str(c.get("text", "")), str(c.get("emit", "")))
			choice_targets.append(str(c.get("next", "")))

	_updating = false
	update_slots()
	set_summary("")


func set_summary(text: String) -> void:
	if _summary == null:
		return
	_summary.text = text
	_summary.visible = text != ""


func update_slots() -> void:
	var can_continue := not _end_check.button_pressed
	set_slot(0, true, 0, Color(0.65, 0.8, 1.0), can_continue, 0, Color(1.0, 0.85, 0.4))
	var count := _choice_rows.size()
	for i in count:
		set_slot(1 + i, false, 0, Color.TRANSPARENT, true, 0, Color(0.55, 0.95, 0.65))
	# Ukryj porty pozostałe po usuniętych wyborach.
	var max_slots := maxi(_last_choice_slots, count)
	for i in range(count, max_slots):
		set_slot(1 + i, false, 0, Color.TRANSPARENT, false, 0, Color.TRANSPARENT)
	_last_choice_slots = count


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	margin.add_child(box)

	box.add_child(_make_label("Mówca"))
	_speaker = LineEdit.new()
	_speaker.placeholder_text = "np. Sąsiad"
	_speaker.text_changed.connect(_on_line_edit_changed)
	box.add_child(_speaker)

	box.add_child(_make_label("Tekst"))
	_text = TextEdit.new()
	_text.custom_minimum_size = Vector2(0, 84)
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.placeholder_text = "Co mówi ta postać..."
	_text.text_changed.connect(_on_field_changed)
	box.add_child(_text)

	box.add_child(_make_label("Sygnał (emit) — opcjonalnie"))
	_emit = LineEdit.new()
	_emit.placeholder_text = "np. ostrzezenie_uslyszane"
	_emit.text_changed.connect(_on_line_edit_changed)
	box.add_child(_emit)

	_end_check = CheckBox.new()
	_end_check.text = "Koniec dialogu"
	_end_check.toggled.connect(_on_end_toggled)
	box.add_child(_end_check)

	var choices_header := HBoxContainer.new()
	box.add_child(choices_header)
	var choices_label := _make_label("Wybory gracza")
	choices_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices_header.add_child(choices_label)
	var add_btn := Button.new()
	add_btn.text = "+ Wybór"
	add_btn.tooltip_text = "Dodaj wybór (maks. 4 dla klawiszy 1-4)"
	add_btn.pressed.connect(_on_add_choice_pressed)
	choices_header.add_child(add_btn)

	_choices_box = VBoxContainer.new()
	_choices_box.add_theme_constant_override("separation", 3)
	box.add_child(_choices_box)

	_summary = Label.new()
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.add_theme_font_size_override("font_size", 12)
	_summary.add_theme_color_override("font_color", Color(0.65, 0.75, 0.7))
	_summary.visible = false
	box.add_child(_summary)


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
	return label


func _on_line_edit_changed(_new_text: String) -> void:
	_on_field_changed()


func _on_field_changed() -> void:
	if _updating:
		return
	changed.emit()


func _on_end_toggled(_pressed: bool) -> void:
	if _updating:
		return
	if _end_check.button_pressed:
		next_target = ""
	update_slots()
	changed.emit()


func _on_add_choice_pressed() -> void:
	if _updating:
		return
	_add_choice_row("", "")
	choice_targets.append("")
	update_slots()
	changed.emit()


func _add_choice_row(text_value: String, emit_value: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)

	var text_edit := LineEdit.new()
	text_edit.text = text_value
	text_edit.placeholder_text = "Tekst wyboru"
	text_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_edit)

	var emit_edit := LineEdit.new()
	emit_edit.text = emit_value
	emit_edit.placeholder_text = "sygnał"
	emit_edit.custom_minimum_size = Vector2(90, 0)
	row.add_child(emit_edit)

	var remove_btn := Button.new()
	remove_btn.text = "×"
	remove_btn.tooltip_text = "Usuń ten wybór"
	row.add_child(remove_btn)

	_choices_box.add_child(row)
	var entry := {"box": row, "text": text_edit, "emit": emit_edit}
	var index := _choice_rows.size()
	_choice_rows.append(entry)

	text_edit.text_changed.connect(_on_line_edit_changed)
	emit_edit.text_changed.connect(_on_line_edit_changed)
	remove_btn.pressed.connect(_on_remove_choice_pressed.bind(index))


func _on_remove_choice_pressed(index: int) -> void:
	if _updating:
		return
	if index < 0 or index >= _choice_rows.size():
		return
	var row: Dictionary = _choice_rows[index]
	var box: HBoxContainer = row["box"]
	if is_instance_valid(box):
		box.queue_free()
	_choice_rows.remove_at(index)
	if index < choice_targets.size():
		choice_targets.remove_at(index)
	# Indeksy w przyciskach "×" przesuwają się — przebuduj połączenia sygnałów.
	_rebind_remove_buttons()
	update_slots()
	changed.emit()


func _rebind_remove_buttons() -> void:
	for i in _choice_rows.size():
		var row: Dictionary = _choice_rows[i]
		var box: HBoxContainer = row["box"]
		if not is_instance_valid(box):
			continue
		var remove_btn := box.get_child(box.get_child_count() - 1) as Button
		if remove_btn == null:
			continue
		for conn in remove_btn.pressed.get_connections():
			remove_btn.pressed.disconnect(conn["callable"])
		remove_btn.pressed.connect(_on_remove_choice_pressed.bind(i))
