class_name DialogTrigger
extends Area3D
## Strefa proximity: wejdź + naciśnij E, aby zacząć dialog z pliku JSON.
## Podłącz sygnał `triggered_signal(name, dialog_id, line_id)` do drzwi / questów.
##
## Trzy etapy dialogu:
##   <base>_before.json     — przed dostaniem zadania,
##   <base>_active.json     — gdy gracz ma zadanie,
##   <base>_completed.json  — po ukończeniu zadania.
## Etap wybiera TaskManager.get_dialog_stage(dialog_id). Jeśli plik etapu nie
## istnieje, używany jest dialog_json_path.

signal triggered_signal(signal_name: String, dialog_id: String, line_id: String)

const STAGE_SUFFIXES := ["_before", "_active", "_completed"]

@export_file("*.json") var dialog_json_path: String = "res://assets/dialogs/sasiad_demo.json"
## Id dialogu (pole "id" w JSON). Puste = nazwa pliku bez sufiksu etapu.
@export var dialog_id: String = ""
@export var prompt_text: String = "[E] Rozmawiaj"
@export var one_shot: bool = false
## Akcja z InputMap otwierająca dialog (domyślnie "context", czyli E).
@export var action_name: String = "context"
## Opcjonalna blokada: wymagaj ukończenia zadania.
@export var requires_task_completed: String = ""
@export var locked_prompt: String = ""

var _player_in_range: bool = false
var _used: bool = false
var _manager: Node = null


func _ready() -> void:
	_manager = get_node_or_null("/root/DialogManager")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	# Jeśli Manager emituje sygnały z dialogu — przekaż dalej jako triggered_signal.
	if _manager != null:
		if not _manager.is_connected("signal_requested", _on_manager_signal):
			_manager.connect("signal_requested", _on_manager_signal)
		if not _manager.is_connected("dialog_finished", _on_dialog_finished):
			_manager.connect("dialog_finished", _on_dialog_finished)


func _unhandled_input(event: InputEvent) -> void:
	if not _player_in_range or _used and one_shot:
		return
	if _manager != null and bool(_manager.get("is_active")):
		return
	if event.is_action_pressed(action_name):
		var block_reason := _block_reason()
		if block_reason != "":
			if _manager != null and _manager.has_method("set_prompt"):
				_manager.call("set_prompt", block_reason, self)
			var am := get_node_or_null("/root/AudioManager")
			if am != null and am.has_method("play_blocked"):
				am.call("play_blocked")
			return
		if _manager != null and _manager.has_method("start_dialog"):
			var ok: bool = bool(_manager.call("start_dialog", _resolve_dialog_path()))
			if ok and one_shot:
				_used = true


func _on_body_entered(body: Node3D) -> void:
	if not _is_player(body):
		return
	_player_in_range = true
	if _used and one_shot:
		return
	if _manager != null and bool(_manager.get("is_active")):
		return
	if _manager != null and _manager.has_method("set_prompt"):
		_manager.call("set_prompt", _display_prompt(), self)


func _on_body_exited(body: Node3D) -> void:
	if not _is_player(body):
		return
	_player_in_range = false
	if _manager != null and _manager.has_method("clear_prompt"):
		# Nie czyść promptu w trakcie aktywnego dialogu (Manager i tak go ukrył).
		if not bool(_manager.get("is_active")):
			_manager.call("clear_prompt", self)


func _physics_process(_delta: float) -> void:
	# Bezpiecznik: dopóki gracz stoi w strefie i nie ma dialogu, prompt
	# ma być widoczny — odtwarza go, gdyby zgasł (np. wyczyszczony
	# przez sąsiednią strefę przed poprawką własności).
	if not _player_in_range or (_used and one_shot):
		return
	if _manager == null or bool(_manager.get("is_active")):
		return
	if _manager.has_method("refresh_prompt_for"):
		_manager.call("refresh_prompt_for", self, _display_prompt())


func _on_manager_signal(signal_name: String, dialog_id: String, line_id: String) -> void:
	# Przekazuj tylko sygnały z własnego dialogu (porównanie po id).
	if _effective_dialog_id() == dialog_id:
		triggered_signal.emit(signal_name, dialog_id, line_id)


func _on_dialog_finished(_dialog_id: String) -> void:
	# Po końcu dialogu pokaż prompt ponownie, jeśli gracz dalej stoi w strefie.
	if _player_in_range and not (_used and one_shot):
		if _manager != null and _manager.has_method("set_prompt"):
			_manager.call("set_prompt", _display_prompt(), self)


func _display_prompt() -> String:
	if _block_reason() != "":
		if locked_prompt.strip_edges() != "":
			return locked_prompt.strip_edges()
		return _block_reason()
	return _quest_marker() + prompt_text


func _block_reason() -> String:
	if requires_task_completed.strip_edges() == "":
		return ""
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null and tm.has_method("has_completed"):
		var ok := bool(tm.call("has_completed", requires_task_completed.strip_edges()))
		if ok:
			return ""
	if locked_prompt.strip_edges() != "":
		return locked_prompt.strip_edges()
	return "Najpierw wywieś regulamin."


func _quest_marker() -> String:
	# Znacznik dostępności: * gdy dialog da nowe zadanie / ma gotowe do oddania.
	# (ASCII: font Video.otf nie ma glyfów ★/✓/▶.)
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return ""
	var eff := _effective_dialog_id()
	if tm.has_method("get_dialog_stage") and tm.has_method("get_definition_by_dialog"):
		var stage := str(tm.call("get_dialog_stage", eff))
		var def: Dictionary = tm.call("get_definition_by_dialog", eff)
		if not def.is_empty() and stage == "before":
			return "* "
		if not def.is_empty() and stage == "active":
			var tid := str(def.get("id", ""))
			if tm.has_method("is_task_ready_to_complete") and bool(tm.call("is_task_ready_to_complete", tid)):
				return ">> "
	return ""


func _effective_dialog_id() -> String:
	var explicit_id := dialog_id.strip_edges()
	if explicit_id != "":
		return explicit_id
	return _strip_stage_suffix(dialog_json_path.get_file().get_basename())


func _strip_stage_suffix(base_name: String) -> String:
	for suffix in STAGE_SUFFIXES:
		if base_name.ends_with(suffix):
			return base_name.substr(0, base_name.length() - suffix.length())
	return base_name


## Wybiera plik etapu na podstawie stanu zadania; fallback to dialog_json_path.
func _resolve_dialog_path() -> String:
	var stage := "before"
	if is_inside_tree():
		var task_manager := get_node_or_null("/root/TaskManager")
		if task_manager != null and task_manager.has_method("get_dialog_stage"):
			stage = str(task_manager.call("get_dialog_stage", _effective_dialog_id()))

	var base := _strip_stage_suffix(dialog_json_path.get_file().get_basename())
	var candidate := dialog_json_path.get_base_dir().path_join("%s_%s.json" % [base, stage])
	if FileAccess.file_exists(candidate):
		return candidate
	return dialog_json_path


func _is_player(body: Node) -> bool:
	if body == null:
		return false
	if body.is_in_group("player"):
		return true
	# Fallback dla sceny bez grupy: Player to CharacterBody3D z kamerą.
	return body is CharacterBody3D and body.get_node_or_null("Camera3D") != null
