@tool
class_name DialogLineNode
extends DialogGraphNode
## Węzeł jednej linii dialogowej w grafie edytora.
## W Godot 4.7 porty GraphNode odpowiadają wierszom (dzieciom węzła),
## więc każdy element interfejsu jest osobnym dzieckiem:
##   wiersz "Mówca"  -> port wejściowy + port "Dalej"
##   wiersze wyborów -> po jednym porcie wyjściowym

var next_target: String = ""
var choice_targets: Array = []

var _speaker: LineEdit
var _text: TextEdit
var _emit: LineEdit
var _end_check: CheckBox
var _summary: Label
var _choice_rows: Array = []
var _updating := false


func setup(id: String, data: Dictionary, pos: Vector2) -> void:
	line_id = id
	name = id
	title = id
	position_offset = pos
	custom_minimum_size = Vector2(400, 0)
	resizable = true
	_build_ui()
	apply_data(data)


func get_choice_count() -> int:
	return _choice_rows.size()


func output_count() -> int:
	return 1 + _choice_rows.size()


func get_output_target(port: int) -> String:
	if port == 0:
		return next_target
	var idx := port - 1
	if idx >= 0 and idx < choice_targets.size():
		return str(choice_targets[idx])
	return ""


func set_output_target(port: int, target: String) -> void:
	if port == 0:
		next_target = target
		return
	var idx := port - 1
	if idx >= 0 and idx < choice_targets.size():
		choice_targets[idx] = target


func output_label(port: int) -> String:
	if port == 0:
		return "Dalej"
	return "Wybór %d" % port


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
	var is_end := bool(data.get("end", false))
	_end_check.button_pressed = is_end
	next_target = "" if is_end else str(data.get("next", ""))

	for row in _choice_rows:
		var box: HBoxContainer = row["box"]
		if is_instance_valid(box):
			remove_child(box)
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
	for i in get_child_count():
		var child := get_child(i)
		var kind := str(child.get_meta("slot_kind", ""))
		match kind:
			"speaker":
				# Port 0 wyjścia = "Dalej". Zawsze aktywny, żeby numery
				# portów wyborów nie przesuwały się po zaznaczeniu "Koniec".
				set_slot(i, true, 0, Color(0.65, 0.8, 1.0), true, 0, Color(1.0, 0.85, 0.4))
			"choice":
				set_slot(i, false, 0, Color.TRANSPARENT, true, 0, Color(0.55, 0.95, 0.65))
			_:
				set_slot(i, false, 0, Color.TRANSPARENT, false, 0, Color.TRANSPARENT)


func _build_ui() -> void:
	# Wiersz 0: mówca (port wejściowy + wyjście "Dalej").
	var speaker_row := HBoxContainer.new()
	speaker_row.set_meta("slot_kind", "speaker")
	speaker_row.add_theme_constant_override("separation", 6)
	var speaker_label := _make_label("Mówca")
	speaker_label.custom_minimum_size = Vector2(56, 0)
	speaker_row.add_child(speaker_label)
	_speaker = LineEdit.new()
	_speaker.placeholder_text = "np. Sąsiad"
	_speaker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speaker.text_changed.connect(_on_line_edit_changed)
	speaker_row.add_child(_speaker)
	var continue_hint := Label.new()
	continue_hint.text = "Dalej"
	continue_hint.tooltip_text = "Port wyjścia tej linii (przeciągnij, aby połączyć z następną linią)"
	continue_hint.add_theme_font_size_override("font_size", 11)
	continue_hint.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	speaker_row.add_child(continue_hint)
	add_child(speaker_row)

	# Wiersz 1: tekst.
	_text = TextEdit.new()
	_text.set_meta("slot_kind", "text")
	_text.custom_minimum_size = Vector2(0, 70)
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.placeholder_text = "Co mówi ta postać..."
	_text.text_changed.connect(_on_field_changed)
	add_child(_text)

	# Wiersz 2: sygnał.
	var emit_row := HBoxContainer.new()
	emit_row.set_meta("slot_kind", "emit")
	emit_row.add_theme_constant_override("separation", 6)
	var emit_label := _make_label("Sygnał")
	emit_label.custom_minimum_size = Vector2(56, 0)
	emit_row.add_child(emit_label)
	_emit = LineEdit.new()
	_emit.placeholder_text = "np. ostrzezenie_uslyszane"
	_emit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_emit.text_changed.connect(_on_line_edit_changed)
	emit_row.add_child(_emit)
	add_child(emit_row)

	# Wiersz 3: koniec dialogu.
	_end_check = CheckBox.new()
	_end_check.set_meta("slot_kind", "end")
	_end_check.text = "Koniec dialogu"
	_end_check.toggled.connect(_on_end_toggled)
	add_child(_end_check)

	# Wiersz 4: nagłówek wyborów.
	var choices_header := HBoxContainer.new()
	choices_header.set_meta("slot_kind", "header")
	var choices_label := _make_label("Wybory gracza")
	choices_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices_header.add_child(choices_label)
	var add_btn := Button.new()
	add_btn.text = "+ Wybór"
	add_btn.tooltip_text = "Dodaj wybór (maks. 4 dla klawiszy 1-4)"
	add_btn.pressed.connect(_on_add_choice_pressed)
	choices_header.add_child(add_btn)
	add_child(choices_header)

	# Wiersz ostatni: podsumowanie połączeń (zawsze na końcu).
	_summary = Label.new()
	_summary.set_meta("slot_kind", "summary")
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.add_theme_font_size_override("font_size", 12)
	_summary.add_theme_color_override("font_color", Color(0.65, 0.75, 0.7))
	_summary.visible = false
	add_child(_summary)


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
	row.set_meta("slot_kind", "choice")
	row.add_theme_constant_override("separation", 3)

	var text_edit := LineEdit.new()
	text_edit.text = text_value
	text_edit.placeholder_text = "Tekst wyboru"
	text_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_edit)

	var emit_edit := LineEdit.new()
	emit_edit.text = emit_value
	emit_edit.placeholder_text = "sygnał"
	emit_edit.custom_minimum_size = Vector2(115, 0)
	row.add_child(emit_edit)

	var remove_btn := Button.new()
	remove_btn.text = "×"
	remove_btn.tooltip_text = "Usuń ten wybór"
	var port_hint := Label.new()
	port_hint.text = "→"
	port_hint.tooltip_text = "Port wyjścia wyboru (przeciągnij, aby połączyć)"
	port_hint.add_theme_color_override("font_color", Color(0.55, 0.95, 0.65))
	row.add_child(port_hint)
	row.add_child(remove_btn)

	# Wstaw przed wierszem podsumowania (zawsze ostatni).
	add_child(row)
	if _summary != null:
		move_child(row, _summary.get_index())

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
		remove_child(box)
		box.queue_free()
	_choice_rows.remove_at(index)
	if index < choice_targets.size():
		choice_targets.remove_at(index)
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
