class_name DialogTrigger
extends Area3D
## Strefa proximity: wejdź + naciśnij E, aby zacząć dialog z pliku JSON.
## Podłącz sygnał `triggered_signal(name, dialog_id, line_id)` do drzwi / questów.

signal triggered_signal(signal_name: String, dialog_id: String, line_id: String)

@export_file("*.json") var dialog_json_path: String = "res://assets/dialogs/sasiad_demo.json"
@export var prompt_text: String = "[E] Rozmawiaj"
@export var one_shot: bool = false
## Akcja z InputMap otwierająca dialog (domyślnie "context", czyli E).
@export var action_name: String = "context"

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
		if _manager != null and _manager.has_method("start_dialog"):
			var ok: bool = bool(_manager.call("start_dialog", dialog_json_path))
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
		_manager.call("set_prompt", prompt_text)


func _on_body_exited(body: Node3D) -> void:
	if not _is_player(body):
		return
	_player_in_range = false
	if _manager != null and _manager.has_method("clear_prompt"):
		# Nie czyść promptu w trakcie aktywnego dialogu (Manager i tak go ukrył).
		if not bool(_manager.get("is_active")):
			_manager.call("clear_prompt")


func _on_manager_signal(signal_name: String, dialog_id: String, line_id: String) -> void:
	# Przekazuj tylko sygnały z własnego pliku dialogu (porównanie po id).
	if dialog_json_path.get_file().get_basename() == dialog_id:
		triggered_signal.emit(signal_name, dialog_id, line_id)


func _on_dialog_finished(_dialog_id: String) -> void:
	# Po końcu dialogu pokaż prompt ponownie, jeśli gracz dalej stoi w strefie.
	if _player_in_range and not (_used and one_shot):
		if _manager != null and _manager.has_method("set_prompt"):
			_manager.call("set_prompt", prompt_text)


func _is_player(body: Node) -> bool:
	if body == null:
		return false
	if body.is_in_group("player"):
		return true
	# Fallback dla sceny bez grupy: Player to CharacterBody3D z kamerą.
	return body is CharacterBody3D and body.get_node_or_null("Camera3D") != null
