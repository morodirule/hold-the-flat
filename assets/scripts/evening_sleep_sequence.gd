extends Node
## Odtwarza końcową rozmowę SMS dnia 1 w telefonie (zamiast w dialogu),
## a potem finalizuje sen / koniec dnia.

const PROMPT_TEXT := "[E] Dalej"
const REPLY_DELAY := 2.5

@export var messages: Array[Dictionary] = [
	{"sender": "MATEUSZ", "time": "22:41", "text": "Oby udało się dotrwać do ewakuacji bez problemów...", "outgoing": false},
	{"sender": "TY", "time": "22:42", "text": "Dokładnie. Odezwij się jakbyś czegoś potrzebował. Idę spać, miałem ciężki dzień.", "outgoing": true}
]
@export var complete_task_id: String = "d1_wieczor"
@export var set_flag_name: String = "day1_complete"
@export var trigger_signal: String = "EveningSms"

var _active: bool = false
var _advance_pressed: bool = false
var _player_ui: Node = null
var _phone_screen: Control = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_signal("signal_requested"):
		dm.signal_requested.connect(_on_dialog_signal)


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and bool(dm.get("is_active")):
		return
	if event.is_action_pressed("context") or event.is_action_pressed("ui_accept"):
		_advance_pressed = true
		get_viewport().set_input_as_handled()


func _on_dialog_signal(signal_name: String, _dialog_id: String, _line_id: String) -> void:
	if _active:
		return
	if signal_name.strip_edges() != trigger_signal:
		return
	call_deferred("_start")


func _start() -> void:
	if _active:
		return
	_active = true
	_player_ui = _find_player_ui()
	_phone_screen = _find_phone_screen()
	if _player_ui != null:
		_player_ui.set("intro_active", true)
	_lock_player(true)
	_prepare_phone()
	await _wait(0.8)
	if not _alive():
		return
	await _play_thread()
	if not _alive():
		return
	await _finish()


func _play_thread() -> void:
	# Nie czyścimy historii SMS — dopisujemy do istniejącego wątku.
	_set_prompt(PROMPT_TEXT)
	for i in messages.size():
		if not _alive():
			return
		var msg: Dictionary = messages[i]
		if _phone_screen != null and _phone_screen.has_method("add_message"):
			_phone_screen.call("add_message", msg, false)
		_notify()
		await _wait(0.25)
		if bool(msg.get("outgoing", false)) and _has_incoming_reply(i):
			_show_typing(_reply_sender(i))
			_set_prompt("[E] Dalej")
			if not await _wait_reply():
				_hide_typing()
				return
			_hide_typing()
			_set_prompt(PROMPT_TEXT)
		elif not await _wait_for_advance():
			return


func _finish() -> void:
	_clear_prompt()
	_hide_typing()
	if _player_ui != null and _player_ui.has_method("hide_phone"):
		_player_ui.call("hide_phone")
	await _wait(0.8)
	if not _alive():
		return
	_apply_rewards()
	if _player_ui != null:
		_player_ui.set("intro_active", false)
	_active = false


func _apply_rewards() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and set_flag_name.strip_edges() != "":
		var flags: Dictionary = dm.get("flags")
		flags[set_flag_name] = true
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null and complete_task_id.strip_edges() != "":
		if tm.has_method("complete_task"):
			tm.call("complete_task", complete_task_id)
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and cm.has_method("end_day"):
		cm.call("end_day")


func _prepare_phone() -> void:
	if _phone_screen != null:
		if _phone_screen.has_method("open_app"):
			_phone_screen.call("open_app", "sms")
		# Otwórz czat z Mateuszem (bez czyszczenia historii porannej).
		if _phone_screen.has_method("open_chat"):
			_phone_screen.call("open_chat", "MATEUSZ")
	if _player_ui != null and _player_ui.has_method("show_phone"):
		_player_ui.call("show_phone")


func _has_incoming_reply(index: int) -> bool:
	for j in range(index + 1, messages.size()):
		if not bool(messages[j].get("outgoing", false)):
			return true
	return false


func _reply_sender(index: int) -> String:
	for j in range(index + 1, messages.size()):
		var later: Dictionary = messages[j]
		if not bool(later.get("outgoing", false)):
			return str(later.get("sender", "?"))
	return ""


func _show_typing(sender: String) -> void:
	if sender == "" or _phone_screen == null:
		return
	if _phone_screen.has_method("show_typing"):
		_phone_screen.call("show_typing", sender)


func _hide_typing() -> void:
	if _phone_screen != null and _phone_screen.has_method("hide_typing"):
		_phone_screen.call("hide_typing")


func _wait_reply() -> bool:
	_advance_pressed = false
	var waited := 0.0
	while _alive() and not _advance_pressed and waited < REPLY_DELAY:
		await get_tree().process_frame
		waited += get_process_delta_time()
	_advance_pressed = false
	return _alive()


func _wait_for_advance() -> bool:
	_advance_pressed = false
	while _alive() and not _advance_pressed:
		await get_tree().process_frame
	return _alive()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _alive() -> bool:
	return is_inside_tree()


func _lock_player(locked: bool) -> void:
	if not is_inside_tree():
		return
	for player in get_tree().get_nodes_in_group("player"):
		if player is Node:
			player.set("input_locked", locked)


func _set_prompt(text: String) -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_method("set_prompt"):
		dm.call("set_prompt", text, self)


func _clear_prompt() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_method("clear_prompt"):
		dm.call("clear_prompt", self)


func _notify() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_notification"):
		am.call("play_notification", 0.1)


func _find_player_ui() -> Node:
	var ui := get_tree().get_first_node_in_group("player_ui")
	if ui != null:
		return ui
	for player in get_tree().get_nodes_in_group("player"):
		var candidate := player.get_node_or_null("PlayerUi")
		if candidate != null:
			return candidate
	return null


func _find_phone_screen() -> Control:
	if _player_ui == null:
		return null
	if _player_ui.has_method("get_phone_screen"):
		var screen: Node = _player_ui.call("get_phone_screen")
		if screen is Control:
			return screen as Control
	var direct := _player_ui.get_node_or_null("Phone/PhoneScreen")
	if direct is Control:
		return direct as Control
	return null
