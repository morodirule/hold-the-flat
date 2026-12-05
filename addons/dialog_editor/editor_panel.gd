@tool
class_name DialogEditorPanel
extends VBoxContainer
## Główny panel edytora dialogów: toolbar + graf + szczegóły + walidacja + podgląd.

const START_NODE_NAME := "__start__"
const DIALOGS_DIR := "res://assets/dialogs"

var _graph: GraphEdit
var _start_node: GraphNode
var _nodes: Dictionary = {}
var _start_line_id: String = ""

var _details: VBoxContainer
var _details_hint: Label
var _details_fields: VBoxContainer
var _details_line: VBoxContainer
var _details_if: VBoxContainer
var _details_id: Label
var _d_speaker: LineEdit
var _d_text: TextEdit
var _d_emit: LineEdit
var _d_end: CheckBox
var _d_condition: LineEdit
var _d_connections: Label
var _d_delete: Button
var _details_guard := false
var _current_node: DialogGraphNode = null

var _issues_list: ItemList
var _status_label: Label
var _id_edit: LineEdit

var _preview: DialogPreview
var _file_dialog: FileDialog
var _file_mode := 0
var _confirm_new: ConfirmationDialog
var _help_dialog: AcceptDialog
var _popup: PopupMenu
var _popup_pos := Vector2.ZERO

var _path := ""
var _dirty := false
var _dialog_id := "nowy_dialog"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	_new_dialog(false)


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 4)
	add_child(toolbar)

	_add_toolbar_button(toolbar, "Nowy", _on_new_pressed)
	_add_toolbar_button(toolbar, "Otwórz", _on_open_pressed)
	_add_toolbar_button(toolbar, "Zapisz", _on_save_pressed)
	_add_toolbar_button(toolbar, "Zapisz jako…", _on_save_as_pressed)
	toolbar.add_child(VSeparator.new())
	_add_toolbar_button(toolbar, "Dodaj linię", _on_add_line_pressed)
	_add_toolbar_button(toolbar, "Dodaj IF", _on_add_if_pressed)
	_add_toolbar_button(toolbar, "Testuj ▶", _on_test_pressed)
	_add_toolbar_button(toolbar, "Pomoc", _on_help_pressed)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(spacer)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 12)
	toolbar.add_child(_status_label)

	var id_row := HBoxContainer.new()
	add_child(id_row)
	var id_label := Label.new()
	id_label.text = "ID dialogu:"
	id_row.add_child(id_label)
	_id_edit = LineEdit.new()
	_id_edit.custom_minimum_size = Vector2(220, 0)
	_id_edit.placeholder_text = "np. sasiad_demo"
	_id_edit.text_changed.connect(_on_id_changed)
	id_row.add_child(_id_edit)
	var id_hint := Label.new()
	id_hint.text = "(używane w sygnałach; bez spacji)"
	id_hint.add_theme_font_size_override("font_size", 11)
	id_hint.add_theme_color_override("font_color", Color(0.65, 0.65, 0.7))
	id_row.add_child(id_hint)

	var split := HSplitContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	_graph = GraphEdit.new()
	_graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph.size_flags_stretch_ratio = 3.0
	_graph.custom_minimum_size = Vector2(360, 260)
	_graph.show_grid = true
	_graph.snapping_enabled = false
	if "minimap_enabled" in _graph:
		_graph.set("minimap_enabled", false)
	_graph.connection_request.connect(_on_connection_request)
	_graph.disconnection_request.connect(_on_disconnection_request)
	_graph.delete_nodes_request.connect(_on_delete_nodes_request)
	_graph.node_selected.connect(_on_node_selected)
	_graph.node_deselected.connect(_on_node_deselected)
	_graph.popup_request.connect(_on_graph_popup_request)
	_graph.end_node_move.connect(_on_end_node_move)
	split.add_child(_graph)

	var details_scroll := ScrollContainer.new()
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details_scroll.custom_minimum_size = Vector2(260, 0)
	details_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(details_scroll)

	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details.add_theme_constant_override("separation", 4)
	details_scroll.add_child(_details)

	_build_details()

	_preview = DialogPreview.new()
	_preview.custom_minimum_size = Vector2(0, 240)
	_preview.size_flags_vertical = Control.SIZE_FILL
	_preview.close_requested.connect(_on_preview_close)
	add_child(_preview)

	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_RESOURCES
	_file_dialog.filters = PackedStringArray(["*.json ; Dialogi"])
	_file_dialog.current_dir = DIALOGS_DIR
	_file_dialog.file_selected.connect(_on_file_selected)
	add_child(_file_dialog)

	_confirm_new = ConfirmationDialog.new()
	_confirm_new.title = "Niezapisane zmiany"
	_confirm_new.dialog_text = "Masz niezapisane zmiany. Utworzyć nowy dialog?"
	_confirm_new.ok_button_text = "Tak, nowy"
	_confirm_new.cancel_button_text = "Anuluj"
	_confirm_new.confirmed.connect(_do_new_dialog)
	add_child(_confirm_new)

	_help_dialog = AcceptDialog.new()
	_help_dialog.title = "Jak używać edytora"
	_help_dialog.dialog_text = (
		"1. Węzeł START wskazuje pierwszą linię — przeciągnij od jego kropki do linii.\n"
		+ "2. \"Dodaj linię\" lub prawy przycisk na grafie tworzy nową linię.\n"
		+ "3. Połącz linię z następną: przeciągnij od żółtej kropki \"Dalej\" po prawej.\n"
		+ "4. Każdy wybór gracza ma własną zieloną kropkę — połącz go z docelową linią.\n"
		+ "5. Zaznacz \"Koniec dialogu\" na ostatniej linii.\n"
		+ "6. Pole \"Sygnał\" pozwala programiście zareagować w grze (np. otworzyć drzwi).\n"
		+ "7. \"Dodaj IF\" tworzy węzeł warunku (np. ma_klucze) z wyjściami Prawda/Fałsz.\n"
		+ "8. \"Testuj ▶\" uruchamia podgląd bez startowania gry.\n"
		+ "9. \"Zapisz\" tworzy plik JSON w res://assets/dialogs/ — użyj go w DialogTrigger."
	)
	add_child(_help_dialog)

	_popup = PopupMenu.new()
	_popup.add_item("Nowa linia dialogowa", 0)
	_popup.add_item("Nowy IF (warunek)", 1)
	_popup.id_pressed.connect(_on_popup_id_pressed)
	add_child(_popup)


func _build_details() -> void:
	var title := Label.new()
	title.text = "Szczegóły węzła"
	title.add_theme_font_size_override("font_size", 14)
	_details.add_child(title)

	_details_hint = Label.new()
	_details_hint.text = "Kliknij węzeł na grafie, aby edytować jego treść."
	_details_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details_hint.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	_details.add_child(_details_hint)

	_details_fields = VBoxContainer.new()
	_details_fields.add_theme_constant_override("separation", 4)
	_details.add_child(_details_fields)

	_details_id = _make_small_label("")
	_details_fields.add_child(_details_id)

	# --- Pola linii dialogowej (duża część edytora) ---
	_details_line = VBoxContainer.new()
	_details_line.add_theme_constant_override("separation", 4)
	_details_fields.add_child(_details_line)

	_details_line.add_child(_make_small_label("Mówca"))
	_d_speaker = LineEdit.new()
	_d_speaker.text_changed.connect(_on_detail_changed)
	_details_line.add_child(_d_speaker)

	_details_line.add_child(_make_small_label("Tekst"))
	_d_text = TextEdit.new()
	_d_text.custom_minimum_size = Vector2(0, 120)
	_d_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_d_text.text_changed.connect(_on_detail_changed)
	_details_line.add_child(_d_text)

	_details_line.add_child(_make_small_label("Sygnał (emit)"))
	_d_emit = LineEdit.new()
	_d_emit.placeholder_text = "np. ostrzezenie_uslyszane"
	_d_emit.text_changed.connect(_on_detail_changed)
	_details_line.add_child(_d_emit)

	_d_end = CheckBox.new()
	_d_end.text = "Koniec dialogu"
	_d_end.toggled.connect(_on_detail_toggled)
	_details_line.add_child(_d_end)

	# --- Pola węzła IF ---
	_details_if = VBoxContainer.new()
	_details_if.add_theme_constant_override("separation", 4)
	_details_if.visible = false
	_details_fields.add_child(_details_if)

	_details_if.add_child(_make_small_label("Warunek"))
	_d_condition = LineEdit.new()
	_d_condition.placeholder_text = "np. ma_klucze / liczba >= 3 / !zakonczone"
	_d_condition.text_changed.connect(_on_condition_changed)
	_details_if.add_child(_d_condition)
	var cond_hint := Label.new()
	cond_hint.text = "Puste = zawsze Prawda. Flagi ustawia gra: DialogManager.flags[\"ma_klucze\"] = true"
	cond_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cond_hint.add_theme_font_size_override("font_size", 11)
	cond_hint.add_theme_color_override("font_color", Color(0.65, 0.65, 0.7))
	_details_if.add_child(cond_hint)

	# --- Wspólne: połączenia + usuń ---
	_details_fields.add_child(_make_small_label("Połączenia"))
	_d_connections = Label.new()
	_d_connections.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_connections.add_theme_font_size_override("font_size", 12)
	_d_connections.add_theme_color_override("font_color", Color(0.65, 0.8, 0.7))
	_details_fields.add_child(_d_connections)

	_d_delete = Button.new()
	_d_delete.text = "Usuń ten węzeł"
	_d_delete.pressed.connect(_on_delete_current_pressed)
	_details_fields.add_child(_d_delete)

	var sep := HSeparator.new()
	_details.add_child(sep)

	var issues_title := Label.new()
	issues_title.text = "Walidacja"
	issues_title.add_theme_font_size_override("font_size", 14)
	_details.add_child(issues_title)

	_issues_list = ItemList.new()
	_issues_list.custom_minimum_size = Vector2(0, 140)
	_issues_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_issues_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_issues_list.auto_width = false
	_issues_list.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_issues_list.max_text_lines = 3
	_issues_list.select_mode = ItemList.SELECT_SINGLE
	_details.add_child(_issues_list)

	_set_details_visible(false)


func _add_toolbar_button(parent: Control, text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn


func _make_small_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
	return label


# ---------------------------------------------------------------- Nowy / otwieranie / zapis

func _new_dialog(ask: bool) -> void:
	if ask and _dirty:
		_confirm_new.popup_centered()
		return
	_do_new_dialog()


func _do_new_dialog() -> void:
	_path = ""
	_dirty = false
	_dialog_id = "nowy_dialog"
	_id_edit.text = _dialog_id

	var data := DialogData.new()
	data.dialog_id = _dialog_id
	data.start_line = "start"
	data.lines["start"] = {
		"speaker": "",
		"text": "",
		"emit": "",
		"end": false,
		"next": "",
		"choices": [],
	}
	data.positions["start"] = Vector2(340, 40)
	_load_data(data)
	_refresh_status()


func _load_data(data: DialogData) -> void:
	_dialog_id = data.dialog_id
	_id_edit.text = _dialog_id
	_rebuild_graph(data)
	_mark_dirty(false)
	_validate()
	_refresh_status()


func _on_new_pressed() -> void:
	_new_dialog(true)


func _on_open_pressed() -> void:
	_file_mode = 0
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.title = "Otwórz dialog"
	_file_dialog.popup_centered_ratio(0.7)


func _on_save_pressed() -> void:
	if _path == "":
		_on_save_as_pressed()
		return
	_save_to(_path)


func _on_save_as_pressed() -> void:
	_file_mode = 1
	_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.title = "Zapisz dialog jako"
	_file_dialog.current_file = _dialog_id + ".json"
	_file_dialog.popup_centered_ratio(0.7)


func _on_file_selected(path: String) -> void:
	if _file_mode == 0:
		var data := DialogData.load_from_file(path)
		if data == null:
			_set_status("Nie udało się wczytać pliku: " + path)
			return
		_path = path
		_dialog_id = data.dialog_id
		_load_data(data)
		_set_status("Wczytano: " + path)
	else:
		if not path.ends_with(".json"):
			path += ".json"
		_save_to(path)


func _save_to(path: String) -> void:
	var data := _collect_data()
	data.dialog_id = _dialog_id
	var err := data.save_to_file(path)
	if err != OK:
		_set_status("Błąd zapisu: " + error_string(err))
		return
	_path = path
	_mark_dirty(false)
	_set_status("Zapisano: " + path)
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()


# ---------------------------------------------------------------- Graf

func _rebuild_graph(data: DialogData) -> void:
	_graph.clear_connections()
	for child in _graph.get_children():
		if child is GraphNode:
			_graph.remove_child(child)
			child.queue_free()
	_nodes.clear()
	_start_node = null

	_start_line_id = data.start_line
	_start_node = _make_start_node(data.positions.get(DialogData.START_POSITION_KEY, Vector2(40, 40)))
	_graph.add_child(_start_node)
	_start_node.set_slot(0, false, 0, Color.TRANSPARENT, true, 0, Color(0.4, 1.0, 0.5))

	var index := 0
	var auto_y := 40.0
	for id in data.lines.keys():
		var line_id := str(id)
		var line_data: Dictionary = data.lines[id]
		var pos: Vector2
		var has_saved_pos := data.positions.has(line_id)
		if has_saved_pos:
			pos = data.positions[line_id]
		else:
			pos = Vector2(340.0, auto_y)
		var node: DialogGraphNode
		if _line_kind(line_data) == DialogIfNode.KIND:
			node = _create_if_node(line_id, line_data, pos)
		else:
			node = _create_line_node(line_id, line_data, pos)
		if not has_saved_pos:
			# Przybliżona wysokość wierszy, żeby nowe pliki nie nachodziły na siebie.
			auto_y += 300.0 + float(node.output_count()) * 34.0 + 40.0
		index += 1

	_sync_all_connections()
	_refresh_summaries()
	_set_details_visible(false)


func _make_start_node(pos: Vector2) -> GraphNode:
	var node := GraphNode.new()
	node.name = START_NODE_NAME
	node.title = "START"
	node.position_offset = pos
	node.custom_minimum_size = Vector2(170, 0)
	node.add_theme_color_override("title_color", Color(0.5, 1.0, 0.6))
	var label := Label.new()
	label.text = "Pierwsza linia dialogu"
	label.add_theme_font_size_override("font_size", 12)
	node.add_child(label)
	return node


func _create_line_node(line_id: String, line_data: Dictionary, pos: Vector2) -> DialogLineNode:
	var node := DialogLineNode.new()
	node.name = line_id
	_graph.add_child(node)
	node.setup(line_id, line_data, pos)
	node.changed.connect(_on_node_changed.bind(node))
	node.delete_requested.connect(_on_delete_line_requested)
	_nodes[line_id] = node
	return node


func _create_if_node(line_id: String, line_data: Dictionary, pos: Vector2) -> DialogIfNode:
	var node := DialogIfNode.new()
	node.name = line_id
	_graph.add_child(node)
	node.setup(line_id, line_data, pos)
	node.changed.connect(_on_node_changed.bind(node))
	node.delete_requested.connect(_on_delete_line_requested)
	_nodes[line_id] = node
	return node


func _line_kind(line_data: Dictionary) -> String:
	return str(line_data.get("type", "line")).to_lower()


func _unique_line_id(base: String) -> String:
	var candidate := _slugify(base)
	if candidate == "":
		candidate = "linia"
	var result := candidate
	var n := 2
	while _nodes.has(result) or result == START_NODE_NAME:
		result = "%s_%d" % [candidate, n]
		n += 1
	return result


func _slugify(text: String) -> String:
	const MAP := {
		"ą": "a", "ć": "c", "ę": "e", "ł": "l", "ń": "n",
		"ó": "o", "ś": "s", "ź": "z", "ż": "z",
		"Ą": "A", "Ć": "C", "Ę": "E", "Ł": "L", "Ń": "N",
		"Ó": "O", "Ś": "S", "Ź": "Z", "Ż": "Z",
	}
	var out := ""
	var lower := text.strip_edges().to_lower()
	for ch in lower:
		if MAP.has(ch):
			out += MAP[ch]
		elif (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			out += ch
		elif ch == " " or ch == "-":
			out += "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	out = out.strip_edges()
	if out.begins_with("_"):
		out = out.substr(1)
	if out.ends_with("_"):
		out = out.substr(0, out.length() - 1)
	return out


func _on_add_line_pressed() -> void:
	_add_line_at(_graph.scroll_offset + Vector2(240, 160))


func _on_add_if_pressed() -> void:
	_add_if_at(_graph.scroll_offset + Vector2(240, 160))


func _on_graph_popup_request(position: Vector2) -> void:
	_popup_pos = position
	_popup.popup(Rect2i(Vector2i(_graph.get_screen_position() + position), Vector2i.ZERO))


func _on_popup_id_pressed(id: int) -> void:
	if id == 1:
		_add_if_at(_graph.scroll_offset + _popup_pos)
	else:
		_add_line_at(_graph.scroll_offset + _popup_pos)


func _add_if_at(pos: Vector2) -> void:
	var if_id := _unique_line_id("if")
	var data := {
		"type": DialogIfNode.KIND,
		"condition": "",
		"next_true": "",
		"next_false": "",
	}
	var node := _create_if_node(if_id, data, pos)
	_sync_all_connections()
	_mark_dirty()
	_validate()
	_set_details_visible(true)
	_populate_details(node)


func _add_line_at(pos: Vector2) -> void:
	var line_id := _unique_line_id("linia")
	var data := {
		"speaker": "",
		"text": "",
		"emit": "",
		"end": false,
		"next": "",
		"choices": [],
	}
	var node := _create_line_node(line_id, data, pos)
	node.name = line_id
	_sync_all_connections()
	_mark_dirty()
	_validate()
	_set_details_visible(true)
	_populate_details(node)


func _on_connection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	if to_port != 0:
		return
	var target_id := str(to_node)
	if not _nodes.has(target_id):
		return
	if str(from_node) == START_NODE_NAME:
		if from_port != 0:
			return
		_start_line_id = target_id
		_sync_all_connections()
		_mark_dirty()
		_validate()
		return

	var source: DialogGraphNode = _nodes.get(str(from_node))
	if source == null:
		return
	if str(from_node) == target_id:
		return
	if from_port < 0 or from_port >= source.output_count():
		return

	source.set_output_target(from_port, target_id)
	_sync_all_connections()
	_refresh_summaries()
	_mark_dirty()
	_validate()


func _on_disconnection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	_graph.disconnect_node(from_node, from_port, to_node, to_port)
	if str(from_node) == START_NODE_NAME:
		_start_line_id = ""
	else:
		var source: DialogGraphNode = _nodes.get(str(from_node))
		if source != null and from_port >= 0 and from_port < source.output_count():
			source.set_output_target(from_port, "")
	_refresh_summaries()
	_mark_dirty()
	_validate()


func _on_delete_nodes_request(nodes: Array[StringName]) -> void:
	for node_name in nodes:
		if str(node_name) == START_NODE_NAME:
			continue
		var node: DialogGraphNode = _nodes.get(str(node_name))
		if node != null:
			_delete_line(node)


func _on_end_node_move() -> void:
	_mark_dirty()


func _on_delete_current_pressed() -> void:
	if _current_node != null:
		_delete_line(_current_node)


func _on_delete_line_requested(line_id: String) -> void:
	var node: DialogGraphNode = _nodes.get(line_id)
	if node != null:
		_delete_line(node)


func _delete_line(node: DialogGraphNode) -> void:
	var line_id := node.line_id
	if _start_line_id == line_id:
		_start_line_id = ""
	for id in _nodes.keys():
		var other: DialogGraphNode = _nodes[id]
		if other == node:
			continue
		for p in other.output_count():
			if other.get_output_target(p) == line_id:
				other.set_output_target(p, "")
	_nodes.erase(line_id)
	if is_instance_valid(node):
		_graph.remove_child(node)
		node.queue_free()
	_current_node = null
	_set_details_visible(false)
	_sync_all_connections()
	_refresh_summaries()
	_mark_dirty()
	_validate()


func _sync_all_connections() -> void:
	_graph.clear_connections()
	if _start_node != null and _nodes.has(_start_line_id):
		_graph.connect_node(START_NODE_NAME, 0, _start_line_id, 0)
	for id in _nodes.keys():
		var node: DialogGraphNode = _nodes[id]
		for p in node.output_count():
			var target := node.get_output_target(p)
			if target != "" and _nodes.has(target):
				_graph.connect_node(node.name, p, target, 0)


func _refresh_summaries() -> void:
	for id in _nodes.keys():
		var node: DialogGraphNode = _nodes[id]
		var parts: Array = []
		for p in node.output_count():
			var target := node.get_output_target(p)
			if target != "":
				parts.append("%s → %s" % [node.output_label(p), target])
		if parts.is_empty():
			node.set_summary("Brak połączeń — przeciągnij ze strzałki po prawej.")
		else:
			node.set_summary("\n".join(parts))

	if _current_node != null:
		_update_details_connections(_current_node)


func _update_details_connections(node: DialogGraphNode) -> void:
	var parts: Array = []
	for p in node.output_count():
		var target := node.get_output_target(p)
		parts.append("%s → %s" % [node.output_label(p), target if target != "" else "(brak)"])
	if parts.is_empty():
		_d_connections.text = "Brak portów."
	else:
		_d_connections.text = "\n".join(parts)


# ---------------------------------------------------------------- Szczegóły

func _on_node_selected(node: Node) -> void:
	if node is DialogGraphNode:
		_current_node = node
		_set_details_visible(true)
		_populate_details(node)
	else:
		_current_node = null
		_set_details_visible(false)
		_details_hint.visible = true
		_details_hint.text = "Węzeł START — wskaż, od której linii zaczyna się dialog."


func _on_node_deselected(_node: Node) -> void:
	_current_node = null
	_set_details_visible(false)
	_details_hint.visible = true
	_details_hint.text = "Kliknij węzeł na grafie, aby edytować jego treść."


func _set_details_visible(visible_state: bool) -> void:
	if _details_fields != null:
		_details_fields.visible = visible_state
	if _details_hint != null:
		_details_hint.visible = not visible_state


func _populate_details(node: DialogGraphNode) -> void:
	_details_guard = true
	var data := node.get_data()
	_details_id.text = "ID: " + node.line_id
	var is_if := node is DialogIfNode
	_details_line.visible = not is_if
	_details_if.visible = is_if
	if is_if:
		_d_condition.text = str(data.get("condition", ""))
	else:
		_d_speaker.text = str(data.get("speaker", ""))
		_d_text.text = str(data.get("text", ""))
		_d_emit.text = str(data.get("emit", ""))
		_d_end.button_pressed = bool(data.get("end", false))
	_update_details_connections(node)
	_details_guard = false


func _on_detail_changed(_unused: Variant = null) -> void:
	_apply_details_to_node()


func _on_detail_toggled(_pressed: bool) -> void:
	_apply_details_to_node()


func _on_condition_changed(_new_text: String) -> void:
	_apply_details_to_node()


func _apply_details_to_node() -> void:
	if _details_guard or _current_node == null or not is_instance_valid(_current_node):
		return
	var data := _current_node.get_data()
	if _current_node is DialogIfNode:
		data["condition"] = _d_condition.text
	else:
		data["speaker"] = _d_speaker.text
		data["text"] = _d_text.text
		data["emit"] = _d_emit.text
		data["end"] = _d_end.button_pressed
	_current_node.apply_data(data)
	_on_node_changed(_current_node)


func _on_node_changed(node: DialogGraphNode) -> void:
	_sync_all_connections()
	_refresh_summaries()
	if node == _current_node:
		_populate_details(node)
	_mark_dirty()
	_validate()


# ---------------------------------------------------------------- Walidacja / dane

func _collect_data() -> DialogData:
	var data := DialogData.new()
	data.dialog_id = _dialog_id
	data.start_line = _start_line_id
	if _start_node != null:
		data.positions[DialogData.START_POSITION_KEY] = _start_node.position_offset
	for id in _nodes.keys():
		var node: DialogGraphNode = _nodes[id]
		data.lines[id] = node.get_data()
		data.positions[id] = node.position_offset
	return data


func _validate() -> Array:
	var issues := DialogValidator.validate(_collect_data())
	_issues_list.clear()
	if issues.is_empty():
		_issues_list.add_item("✓ Brak błędów")
		_issues_list.set_item_custom_fg_color(0, Color(0.55, 0.9, 0.6))
		return issues
	for issue in issues:
		var severity := str(issue.get("severity", "warning"))
		var prefix := "BŁĄD: " if severity == "error" else "UWAGA: "
		_issues_list.add_item(prefix + str(issue.get("message", "")))
		var idx := _issues_list.item_count - 1
		var color := Color(1.0, 0.45, 0.45) if severity == "error" else Color(1.0, 0.85, 0.4)
		_issues_list.set_item_custom_fg_color(idx, color)
	return issues


func _on_id_changed(new_text: String) -> void:
	_dialog_id = new_text.strip_edges()
	_mark_dirty()


func _mark_dirty(value: bool = true) -> void:
	_dirty = value
	_refresh_status()


func _refresh_status() -> void:
	if _status_label == null:
		return
	var where := _path if _path != "" else "(niezapisany)"
	if _dirty:
		_status_label.text = "Zmieniono • " + where
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	else:
		_status_label.text = where
		_status_label.add_theme_color_override("font_color", Color(0.7, 0.8, 0.7))


func _set_status(text: String) -> void:
	if _status_label != null:
		_status_label.text = text


# ---------------------------------------------------------------- Podgląd

func _on_test_pressed() -> void:
	var data := _collect_data()
	var issues := DialogValidator.validate(data)
	if DialogValidator.has_errors(issues):
		_validate()
		_set_status("Popraw błędy (czerwone) przed testem.")
		_preview.visible = true
		_preview.start_with(data)
		return
	_preview.visible = true
	_preview.start_with(data)


func _on_preview_close() -> void:
	_preview.visible = false


func _on_help_pressed() -> void:
	_help_dialog.popup_centered(Vector2i(620, 320))
