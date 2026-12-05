@tool
class_name DialogIfNode
extends DialogGraphNode
## Węzeł warunku. Sprawdza warunek (flagę/porównanie) i idzie gałęzią
## "Prawda ✓" albo "Fałsz ✗". Sam w sobie nic nie wyświetla w grze.
##
## Format w JSON:
##   "if_1": {"type": "if", "condition": "ma_klucze",
##            "next_true": "linia_a", "next_false": "linia_b"}
##
## Obsługiwane warunki (patrz DialogManager.eval_condition):
##   ma_klucze            -> flaga prawdziwa
##   !ma_klucze           -> flaga fałszywa
##   liczba >= 3
##   imie == Ala
##   Puste pole = zawsze Prawda.

const KIND := "if"

var condition: String = ""
var true_target: String = ""
var false_target: String = ""

var _condition_edit: LineEdit
var _summary: Label
var _updating := false


func setup(id: String, data: Dictionary, pos: Vector2) -> void:
	line_id = id
	name = id
	title = "IF"
	position_offset = pos
	custom_minimum_size = Vector2(300, 0)
	resizable = true
	add_theme_color_override("title_color", Color(0.6, 0.82, 1.0))
	_build_ui()
	apply_data(data)


func output_count() -> int:
	return 2


func get_output_target(port: int) -> String:
	if port == 0:
		return true_target
	if port == 1:
		return false_target
	return ""


func set_output_target(port: int, target: String) -> void:
	if port == 0:
		true_target = target
	elif port == 1:
		false_target = target


func output_label(port: int) -> String:
	return "Prawda ✓" if port == 0 else "Fałsz ✗"


func get_data() -> Dictionary:
	var cond := condition
	if is_instance_valid(_condition_edit):
		cond = _condition_edit.text
	return {
		"type": KIND,
		"condition": cond,
		"next_true": true_target,
		"next_false": false_target,
	}


func apply_data(data: Dictionary) -> void:
	_updating = true
	condition = str(data.get("condition", ""))
	if is_instance_valid(_condition_edit):
		_condition_edit.text = condition
	true_target = str(data.get("next_true", data.get("true", "")))
	false_target = str(data.get("next_false", data.get("false", "")))
	_updating = false
	update_slots()
	set_summary("")


func update_slots() -> void:
	for i in get_child_count():
		var child := get_child(i)
		match str(child.get_meta("slot_kind", "")):
			"cond":
				# Wejście (lewa strona) na wierszu warunku.
				set_slot(i, true, 0, Color(0.65, 0.8, 1.0), false, 0, Color.TRANSPARENT)
			"true":
				set_slot(i, false, 0, Color.TRANSPARENT, true, 0, Color(0.45, 1.0, 0.55))
			"false":
				set_slot(i, false, 0, Color.TRANSPARENT, true, 0, Color(1.0, 0.5, 0.5))
			_:
				set_slot(i, false, 0, Color.TRANSPARENT, false, 0, Color.TRANSPARENT)


func set_summary(text: String) -> void:
	if _summary == null:
		return
	_summary.text = text
	_summary.visible = text != ""


func _build_ui() -> void:
	var cond_row := HBoxContainer.new()
	cond_row.set_meta("slot_kind", "cond")
	cond_row.add_theme_constant_override("separation", 6)
	var cond_label := Label.new()
	cond_label.text = "Jeżeli"
	cond_label.add_theme_font_size_override("font_size", 12)
	cond_label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
	cond_label.custom_minimum_size = Vector2(52, 0)
	cond_row.add_child(cond_label)
	_condition_edit = LineEdit.new()
	_condition_edit.placeholder_text = "np. ma_klucze / liczba > 2"
	_condition_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_condition_edit.text_changed.connect(_on_condition_changed)
	cond_row.add_child(_condition_edit)
	add_child(cond_row)

	var true_row := HBoxContainer.new()
	true_row.set_meta("slot_kind", "true")
	true_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var true_label := Label.new()
	true_label.text = "Prawda ✓"
	true_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	true_label.add_theme_font_size_override("font_size", 12)
	true_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.55))
	true_label.tooltip_text = "Port wyjścia: warunek prawdziwy (przeciągnij, aby połączyć)"
	true_row.add_child(true_label)
	add_child(true_row)

	var false_row := HBoxContainer.new()
	false_row.set_meta("slot_kind", "false")
	false_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var false_label := Label.new()
	false_label.text = "Fałsz ✗"
	false_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	false_label.add_theme_font_size_override("font_size", 12)
	false_label.add_theme_color_override("font_color", Color(1.0, 0.5, 0.5))
	false_label.tooltip_text = "Port wyjścia: warunek fałszywy (przeciągnij, aby połączyć)"
	false_row.add_child(false_label)
	add_child(false_row)

	_summary = Label.new()
	_summary.set_meta("slot_kind", "summary")
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.add_theme_font_size_override("font_size", 12)
	_summary.add_theme_color_override("font_color", Color(0.65, 0.75, 0.7))
	_summary.visible = false
	add_child(_summary)


func _on_condition_changed(new_text: String) -> void:
	if _updating:
		return
	condition = new_text
	changed.emit()
