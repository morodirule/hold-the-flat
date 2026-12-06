extends Node
## Autoload: DialogManager
## Prosty system dialogów liniowych z wyborami, dane z plików JSON.
##
## JSON schema:
## {
##   "id": "sasiad",
##   "start": "start",
##   "lines": {
##     "start": {"speaker": "Sąsiad", "text": "...", "next": "pytanie", "emit": "opcjonalny_sygnal"},
##     "pytanie": {"speaker": "...", "text": "...",
##       "choices": [{"text": "...", "next": "m13", "emit": "opcja_a"}]},
##     "koniec": {"speaker": "", "text": "", "end": true}
##   }
## }
## Linia kończy dialog gdy ma "end": true albo brak "next" i brak "choices".
## Linia bez mówcy i bez tekstu jest CICHA: nie otwiera okna dialogowego,
## tylko wykonuje ewentualny "emit" i przechodzi dalej (albo kończy dialog).
## Przydatne np. na cichy koniec dialogu albo czystą akcję bez okna.
## Węzeł warunku: {"type": "if", "condition": "...", "next_true": "...", "next_false": "..."}
## jest rozstrzygany automatycznie (bez okna) na podstawie flag gry.

signal dialog_started(dialog_id: String)
signal dialog_finished(dialog_id: String)
signal line_changed(line_id: String)
signal signal_requested(signal_name: String, dialog_id: String, line_id: String)

## Flagi gry czytane przez warunki IF. Ustawiaj z gry, np.:
##   DialogManager.flags["ma_klucze"] = true
##   DialogManager.flags["liczba_odwiedzin"] = 3
var flags: Dictionary = {}
## Opcjonalny własny checker warunków: func(expr: String) -> bool.
## Gdy ustawiony, zastępuje wbudowane porównania (przydatne dla złożonej logiki).
var condition_checker: Callable = Callable()

var is_active: bool = false

var _dialog_id: String = ""
var _lines: Dictionary = {}
var _current_line_id: String = ""
var _current_choices: Array = []

var ui: Control = null

## Historia dialogów do ekranu dziennika (bez TTS): [{dialog, speaker, text}].
var history: Array = []
const HISTORY_MAX := 80


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func reset() -> void:
	# Nowy run = czyste flagi/stan dialogów (warianty NPC losowane od nowa).
	is_active = false
	_dialog_id = ""
	_lines = {}
	_current_line_id = ""
	_current_choices = []
	flags.clear()
	history.clear()
	current_prompt_text = ""
	current_prompt_owner = null
	if is_instance_valid(ui) and ui.has_method("hide_dialog"):
		ui.call("hide_dialog")
	if is_instance_valid(ui) and ui.has_method("hide_prompt"):
		ui.call("hide_prompt")


func register_ui(dialog_ui: Control) -> void:
	ui = dialog_ui
	# Jeśli dialog był już aktywny (np. wystartował w trakcie zmiany sceny),
	# nowe UI musi od razu pokazać bieżącą linię — inaczej gra zostałaby
	# zablokowana na `is_active = true` bez niczego na ekranie.
	if is_active and _current_line_id != "" and is_instance_valid(ui) and ui.has_method("show_line"):
		var line: Dictionary = _lines.get(_current_line_id, {})
		if not line.is_empty():
			ui.call(
				"show_line",
				str(line.get("speaker", "")),
				str(line.get("text", "")),
				_current_choices
			)


## Zwraca zarejestrowane UI dialogów, a gdy go brak/znika — szuka w grupie.
## Bez tego `start_dialog` mógł ustawić `is_active = true` bez okna dialogowego
## i zablokować wszystkie interakcje do końca sceny.
func _resolve_ui() -> Control:
	if is_instance_valid(ui) and ui.is_inside_tree():
		return ui
	ui = null
	for node in get_tree().get_nodes_in_group("dialog_ui"):
		if node is Control and is_instance_valid(node) and node.is_inside_tree():
			ui = node
			return ui
	return null


## Prawda podczas fade-out / zmiany sceny. Wtedy nie wolno zaczynać dialogu:
## stara scena zaraz znika, a jej UI mogłoby zostać zastąpione przez nowe,
## zanim `_exit_tree` zdąży wyczyścić stan (dialog „aktywny” bez okna).
## Fade-in nowej sceny NIE blokuje dialogów (intro na dworze startuje od razu).
func is_scene_transitioning() -> bool:
	var fade := get_tree().get_first_node_in_group("fade_overlay")
	if fade == null or not fade.has_method("is_fading_out"):
		return false
	return bool(fade.call("is_fading_out"))


## Ostatnio ustawiony prompt (właściciel + tekst). Własność zapobiega
## czyszczeniu cudzego promptu przy nakładających się strefach: wyjście ze
## strefy A nie gasi promptu strefy B, w której gracz nadal stoi.
var current_prompt_text: String = ""
var current_prompt_owner: Object = null


func set_prompt(text: String, owner: Object = null) -> void:
	current_prompt_text = text
	current_prompt_owner = owner
	if is_active:
		return
	if is_instance_valid(ui) and ui.has_method("show_prompt"):
		ui.call("show_prompt", text)


func clear_prompt(owner: Object = null) -> void:
	# Cudzego promptu nie czyścimy: tylko właściciel albo globalny clear
	# (owner == null, np. start_dialog) może go zgasić.
	if owner != null and current_prompt_owner != null and owner != current_prompt_owner:
		return
	current_prompt_text = ""
	current_prompt_owner = null
	if is_instance_valid(ui) and ui.has_method("hide_prompt"):
		ui.call("hide_prompt")


## Czy prompt jest aktualnie widoczny na ekranie.
func is_prompt_visible() -> bool:
	if is_instance_valid(ui) and ui.has_method("is_prompt_visible"):
		return bool(ui.call("is_prompt_visible"))
	return false


## Ponów własny prompt, jeśli z jakiegoś powodu zgasł (bezpiecznik na klatkę).
## Nie rusza promptu należącego do innego właściciela.
func refresh_prompt_for(owner: Object, text: String) -> void:
	if is_active:
		return
	if current_prompt_owner != null and current_prompt_owner != owner:
		if is_instance_valid(current_prompt_owner):
			return
	current_prompt_text = text
	current_prompt_owner = owner
	if not is_prompt_visible():
		if is_instance_valid(ui) and ui.has_method("show_prompt"):
			ui.call("show_prompt", text)


## Wymuszona aktualizacja tekstu własnego promptu.
## W przeciwieństwie do refresh_prompt_for odświeża też widoczny label.
func update_prompt(owner: Object, text: String) -> void:
	if is_active:
		return
	if current_prompt_owner != null and current_prompt_owner != owner:
		if is_instance_valid(current_prompt_owner):
			return
	current_prompt_text = text
	current_prompt_owner = owner
	if is_instance_valid(ui) and ui.has_method("show_prompt"):
		ui.call("show_prompt", text)


## Wizualny postęp hold-E dla właściciela promptu (0.0–1.0).
func set_hold_progress(owner: Object, ratio: float) -> void:
	if is_active:
		return
	if current_prompt_owner != null and current_prompt_owner != owner:
		if is_instance_valid(current_prompt_owner):
			return
	if is_instance_valid(ui) and ui.has_method("show_hold_progress"):
		ui.call("show_hold_progress", ratio)


func clear_hold_progress(owner: Object = null) -> void:
	if owner != null and current_prompt_owner != null and owner != current_prompt_owner:
		if is_instance_valid(current_prompt_owner):
			return
	if is_instance_valid(ui) and ui.has_method("hide_hold_progress"):
		ui.call("hide_hold_progress")


func start_dialog(json_path: String) -> bool:
	if is_active:
		return false
	if is_scene_transitioning():
		return false
	if not FileAccess.file_exists(json_path):
		push_error("[DialogManager] Brak pliku dialogu: %s" % json_path)
		return false

	var file := FileAccess.open(json_path, FileAccess.READ)
	if file == null:
		push_error("[DialogManager] Nie można otworzyć: %s" % json_path)
		return false

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[DialogManager] Zły format JSON: %s" % json_path)
		return false

	var data: Dictionary = parsed
	if not data.has("lines") or not data.has("start"):
		push_error("[DialogManager] JSON musi mieć pola 'start' i 'lines': %s" % json_path)
		return false

	_lines = data["lines"]
	_dialog_id = str(data.get("id", json_path.get_file().get_basename()))
	var start_id := str(data["start"])
	if not _lines.has(start_id):
		push_error("[DialogManager] Brak linii startowej '%s' w %s" % [start_id, json_path])
		_lines = {}
		return false

	# Scena bez `dialogi.tscn` nie może otworzyć dialogu: lepiej odmówić
	# (interakcja zrobi swoje bez okna) niż zawiesić `is_active = true`.
	if _resolve_ui() == null:
		push_error("[DialogManager] Brak UI dialogów (dialogi.tscn) w scenie — dialog pominięty: %s" % json_path)
		_lines = {}
		_dialog_id = ""
		return false

	is_active = true
	clear_prompt()
	_set_player_locked(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	dialog_started.emit(_dialog_id)
	_show_line(start_id)
	# Ten sam klawisz (E) jest sprawdzany przez DialogTrigger/Interactable
	# i przez _unhandled_input Managera — bez tego `advance()` zjadałby
	# pierwszą linię (przy natychmiastowym tekście cały dialog znikał).
	if is_inside_tree():
		get_viewport().set_input_as_handled()
	return true


func advance() -> void:
	if not is_active:
		return
	# Jeśli UI jeszcze pisze na maszynie — dokończ zamiast przechodzić dalej.
	if is_instance_valid(ui) and ui.has_method("is_typing") and bool(ui.call("is_typing")):
		if ui.has_method("complete_line"):
			ui.call("complete_line")
		return
	# Gdy są wybory, advance nic nie robi (gracz musi kliknąć).
	if not _current_choices.is_empty():
		return
	var line: Dictionary = _lines.get(_current_line_id, {})
	if line.get("end", false):
		finish_dialog()
		return
	var next_id := str(line.get("next", ""))
	if next_id == "" or not _lines.has(next_id):
		finish_dialog()
		return
	_show_line(next_id)


func choose(index: int) -> void:
	if not is_active:
		return
	if index < 0 or index >= _current_choices.size():
		return
	var choice: Dictionary = _current_choices[index]
	var emit_name := str(choice.get("emit", choice.get("signal", "")))
	if emit_name != "":
		signal_requested.emit(emit_name, _dialog_id, _current_line_id)
	var next_id := str(choice.get("next", ""))
	if next_id == "" or not _lines.has(next_id):
		finish_dialog()
		return
	_show_line(next_id)


func finish_dialog() -> void:
	if not is_active:
		return
	var finished_id := _dialog_id
	_reset_state()
	_set_player_locked(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	dialog_finished.emit(finished_id)


## Wymuszone zamknięcie dialogu bez jego ukończenia (wyjście do menu/z gry,
## zmiana sceny). NIE emituje `dialog_finished`: przerwany dialog nie może
## kończyć zadań ani dawać nagród.
## Domyślnie gracz zostaje zablokowany, bo sceną najczęściej zaraz znika
## (fade / quit); `unlock_player = true` tylko gdy gra toczy się dalej.
func cancel_dialog(unlock_player: bool = false) -> void:
	if not is_active:
		return
	_reset_state()
	if unlock_player:
		_set_player_locked(false)
		if get_tree().get_nodes_in_group("player").is_empty():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _reset_state() -> void:
	is_active = false
	_dialog_id = ""
	_lines = {}
	_current_line_id = ""
	_current_choices = []
	if is_instance_valid(ui) and ui.has_method("hide_dialog"):
		ui.call("hide_dialog")
	# Prompt należy do poprzedniej sceny — nie może przeciekać do następnej.
	current_prompt_text = ""
	current_prompt_owner = null


func _show_line(line_id: String) -> void:
	# Najpierw rozwiąż węzły IF i ciche linie, aż trafimy na linię do pokazania.
	# visited chroni przed pętlą warunków/cichych linii.
	var target := line_id
	var visited := {}
	while true:
		if not _lines.has(target):
			finish_dialog()
			return
		var line: Dictionary = _lines[target]
		var kind := str(line.get("type", "line")).to_lower()

		if kind == "if":
			if visited.has(target):
				push_error("[DialogManager] Pętla węzłów IF przy '%s' — kończę dialog." % target)
				finish_dialog()
				return
			visited[target] = true
			var branch := "next_true" if _eval_condition(str(line.get("condition", ""))) else "next_false"
			var jump := str(line.get(branch, ""))
			if jump == "" or not _lines.has(jump):
				finish_dialog()
				return
			target = jump
			continue

		if not _is_silent(line):
			break

		var emit_name := str(line.get("emit", line.get("signal", "")))
		if emit_name != "":
			signal_requested.emit(emit_name, _dialog_id, target)
		line_changed.emit(target)
		if visited.has(target):
			push_error("[DialogManager] Pętla cichych linii przy '%s' — kończę dialog." % target)
			finish_dialog()
			return
		visited[target] = true
		if bool(line.get("end", false)):
			finish_dialog()
			return
		var skip_next := str(line.get("next", ""))
		if skip_next == "" or not _lines.has(skip_next):
			finish_dialog()
			return
		target = skip_next

	_current_line_id = target
	var line: Dictionary = _lines[target]
	_current_choices = []
	var raw_choices: Array = line.get("choices", [])
	for c in raw_choices:
		if typeof(c) == TYPE_DICTIONARY:
			_current_choices.append(c)

	var emit_name := str(line.get("emit", line.get("signal", "")))
	if emit_name != "":
		signal_requested.emit(emit_name, _dialog_id, target)

	if is_instance_valid(ui) and ui.has_method("show_line"):
		ui.call(
			"show_line",
			str(line.get("speaker", "")),
			str(line.get("text", "")),
			_current_choices
		)
	_push_history(str(line.get("speaker", "")), str(line.get("text", "")))
	line_changed.emit(target)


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


func _eval_condition(expr: String) -> bool:
	if condition_checker.is_valid():
		return bool(condition_checker.call(expr))
	return eval_condition(expr, flags)


## Boczna ewaluacja warunku (bez stanu) — używana przez grę i podgląd edytora.
##   ""                  -> true
##   "ma_klucze"         -> flaga prawdziwa
##   "!ma_klucze"        -> flaga fałszywa
##   "liczba >= 3"       -> porównanie liczbowe
##   "imie == Ala"       -> porównanie tekstu
static func eval_condition(expr: String, values: Dictionary = {}) -> bool:
	var e := expr.strip_edges()
	if e == "":
		return true
	for op in ["==", "!=", ">=", "<=", ">", "<"]:
		var idx := e.find(op)
		if idx > 0:
			var key := e.substr(0, idx).strip_edges()
			var rhs := e.substr(idx + op.length()).strip_edges()
			return _compare(values.get(key), rhs, op)
	if e.begins_with("!"):
		return not _truthy(values.get(e.substr(1).strip_edges()))
	return _truthy(values.get(e))


static func _compare(left: Variant, rhs: String, op: String) -> bool:
	var rl := rhs.to_lower()
	if rl == "true" or rl == "false":
		var b := rl == "true"
		if op == "==":
			return _truthy(left) == b
		if op == "!=":
			return _truthy(left) != b
		return false
	if (left is int or left is float) and (rhs.is_valid_float() or rhs.is_valid_int()):
		var a := float(left)
		var c := float(rhs)
		match op:
			"==": return is_equal_approx(a, c)
			"!=": return not is_equal_approx(a, c)
			">=": return a >= c
			"<=": return a <= c
			">": return a > c
			"<": return a < c
		return false
	var ls := str(left)
	match op:
		"==": return ls == rhs
		"!=": return ls != rhs
	return false


static func _truthy(value: Variant) -> bool:
	if value == null:
		return false
	if value is bool:
		return value
	if value is int:
		return value != 0
	if value is float:
		return not is_zero_approx(value)
	if value is String:
		return value.strip_edges() != ""
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not is_active:
		return
	# E (context) / Space / Enter przesuwa dialog. Klik myszy obsługuje UI.
	# Pad: A (joy 0) = ui_accept, więc działa bez dodatkowego kodu.
	if event.is_action_pressed("context") or event.is_action_pressed("ui_accept"):
		advance()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if k == 0:
			k = (event as InputEventKey).keycode
		if k >= KEY_1 and k <= KEY_4:
			choose(int(k - KEY_1))
			get_viewport().set_input_as_handled()


func _push_history(speaker: String, text: String) -> void:
	if text.strip_edges() == "" and speaker.strip_edges() == "":
		return
	history.append({"dialog": _dialog_id, "speaker": speaker, "text": text})
	while history.size() > HISTORY_MAX:
		history.pop_front()


func _set_player_locked(locked: bool) -> void:
	var players := get_tree().get_nodes_in_group("player")
	for p in players:
		if "input_locked" in p:
			p.set("input_locked", locked)
